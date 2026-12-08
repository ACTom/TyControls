unit tyControls.FileSystem;

{ Pure, headless file-system model for the ty-controls shell/file-dialog family.

  This unit is the single source of truth every shell view (list, tree, combo,
  file dialog) reads from: a view's item index is always an index into the
  TTyFsEntryArray this unit hands back. It enumerates, filters, sorts and
  describes directory entries and computes portable "places"/parent/breadcrumb
  helpers. It has NO LCL widget dependency, so it is 100% headless-testable.

  Cross-platform contract (hard):
    * Every filesystem touch goes through a LazFileUtils *UTF8 wrapper
      (FindFirstUTF8 / FindNextUTF8 / FindCloseUTF8 / DirectoryExistsUTF8 /
      ExpandFileNameUTF8). Bare SysUtils.FindFirst corrupts non-ASCII names on
      Windows.
    * "Hidden" is one portable predicate: (Attr and faHidden), with the FPC
      not-portable hint suppressed -- a real FILE_ATTRIBUTE_HIDDEN on Windows,
      synthesised from a leading dot by the FPC RTL (LinuxToWinAttr) on Unix.
      There is deliberately no Name[1]='.' branch.
    * Masks go through Masks.MatchesWindowsMaskList (DefaultWindowsQuirks) so
      '*.*' / 'foo.*' behave file-dialog style; '*.*' and '' normalise to '*'.
    * Case rules go through CompareFilenames (OS-aware).
    * The ONLY conditional platform logic in the unit is in TyFsRoots (drive
      letters via GetLogicalDriveStrings vs a Unix '/' + home + a heuristic
      mount-point scan). There is never a 'Drive: Char' API. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LazFileUtils, FileUtil, Masks, LazUTF8
  {$IFDEF MSWINDOWS}, Windows{$ENDIF},
  tyControls.StrConsts;

type
  { One enumerated directory entry. All fields are RAW values (not display
    strings): a view formats Size/Modified for display but sorts on these. }
  TTyFsEntry = record
    Name, FullPath: string;
    IsDir, IsHidden: Boolean;
    Size: Int64;
    Modified: TDateTime;
    Attr: LongInt;
    TypeName: string;        { heuristic kind label, not an OS-registered description }
  end;
  TTyFsEntryArray = array of TTyFsEntry;

  { What kinds of entries an enumeration keeps. Absence of fotFolders drops
    directories, absence of fotFiles drops files, absence of fotHidden drops
    hidden entries. }
  TTyFsObjectType  = (fotFolders, fotFiles, fotHidden);
  TTyFsObjectTypes = set of TTyFsObjectType;

  { Which raw field a comparison/sort keys on. }
  TTyFsSortKey = (fskName, fskSize, fskType, fskModified);

  { Whether a file MASK matches case-sensitively.

    mcsPlatformDefault follows the filesystem's own rule (FileUtil's compile-time
    FilenamesCaseSensitive: False on Windows/macOS, True on Linux); the other two
    say so outright regardless of host. Mirrors LCL's TMaskCaseSensitivity
    (C:/lazarus/lcl/shellctrls.pas:46) name for name, so ported code reads the
    same -- but see TTyShellListView.MaskCaseSensitivity for why our DEFAULT
    differs from LCL's. }
  TTyMaskCaseSensitivity = (mcsPlatformDefault, mcsCaseInsensitive, mcsCaseSensitive);

  { How a directory's entries are ordered before they reach a view.
    LCL's TFileSortType (shellctrls.pas:44), value for value. fstCustom defers to
    the consumer's own comparator. }
  TTyFsFileSortType = (fstNone, fstAlphabet, fstFoldersFirst, fstCustom);

  { Per-entry veto raised while a view populates itself: set ACanAdd False to drop
    this one entry. LCL's TAddItemEvent (shellctrls.pas:77-78) hands back a raw
    TSearchRec; ours hands the already-decoded TTyFsEntry, which carries every
    field TSearchRec does plus IsDir/IsHidden/TypeName. }
  TTyFsAddItemEvent = procedure(Sender: TObject; const ABasePath: string;
    const AEntry: TTyFsEntry; var ACanAdd: Boolean) of object;

  { A consumer's own ordering over two raw entries (LCL's TFileItemCompareEvent,
    shellctrls.pas:73). Negative / zero / positive, as any comparator. }
  TTyFsCompareEvent = function(const A, B: TTyFsEntry): Integer of object;

  { A navigable "place": a Windows drive, the Unix root, the user home, a
    mounted volume, or a curated place. }
  TTyFsRootKind = (rkDrive, rkRoot, rkHome, rkVolume, rkPlace);
  { #246. The picture a place is listed with. fpiByKind is the zero value, so that a place
    nobody gave a picture is right as it stands: its Kind decides (TyFsPlaceIconOf). The
    common folders carry their own. }
  TTyFsPlaceIcon = (fpiByKind, fpiFolder, fpiDrive, fpiHome, fpiDesktop, fpiDocuments,
    fpiDownloads, fpiPictures, fpiMusic, fpiVideos);
  TTyFsRoot     = record
    Path, Display: string;
    Kind: TTyFsRootKind;
    Icon: TTyFsPlaceIcon;
  end;
  TTyFsRootArray = array of TTyFsRoot;

  { #445. One attribute a file list can be filtered by: LCL's and VCL's TFileAttr
    (filectrl.pp:40), value for value, so a ported FileType set reads the same. }
  TTyFsFileAttr = (ftReadOnly, ftHidden, ftSystem, ftVolumeID, ftDirectory, ftArchive,
    ftNormal);
  TTyFsFileType = set of TTyFsFileAttr;

  { #445. What kind of drive a root is, as far as the platform says: the picture a drive is
    listed with. fdtUnknown -- the zero value -- is every root the platform says nothing
    about (all of them off Windows), and is drawn as the plain drive. }
  TTyFsDriveType = (fdtUnknown, fdtFixed, fdtRemovable, fdtNetwork, fdtOptical, fdtRamDisk);

  { One parsed segment of an LCL filter string: a human caption and the
    associated ';'-separated pattern list. }
  TTyFsFilterSpec = record Caption, Patterns: string; end;
  TTyFsFilterSpecArray = array of TTyFsFilterSpec;

{ Enumerate ADir into a flat array (the OwnerData backing store).

  Walks AppendPathDelim(ADir)+'*' with faAnyFile via FindFirstUTF8/FindNextUTF8,
  skips '.'/'..', and for each survivor sets IsDir=(Attr and faDirectory),
  IsHidden=(Attr and faHidden). Drops hidden unless fotHidden is set, folders
  unless fotFolders, files unless fotFiles. AMask filters FILES ONLY --
  directories are always shown. Name/FullPath/Size/Modified/Attr/TypeName are
  filled from the search record; TypeName via TyFsTypeName.

  ACaseSens selects how AMask is matched. It defaults to False -- this library's
  file-dialog convention, and the behaviour every existing caller already had, so
  adding the parameter changed nothing for them. A caller that wants the host
  filesystem's own rule passes TyFsMaskCaseSensitive(mcsPlatformDefault).

  Portable primitive: FindFirstUTF8 (FindCloseUTF8 always runs in try/finally).
  A non-existent or unreadable directory never raises -- it returns an empty
  array (sentinel: Length(Result)=0). }
function TyFsReadDirectory(const ADir, AMask: string; AOptions: TTyFsObjectTypes;
  ACaseSens: Boolean = False): TTyFsEntryArray;

{ Resolve a TTyMaskCaseSensitivity to the Boolean TyFsMatchesFilter takes.
  mcsPlatformDefault reads FileUtil's compile-time FilenamesCaseSensitive, so the
  answer is the host filesystem's own rule and needs no IFDEF at the call site. }
function TyFsMaskCaseSensitive(AValue: TTyMaskCaseSensitivity): Boolean;

{ True when AName matches APatterns (a ';'-separated pattern list).

  Thin wrapper over Masks.MatchesWindowsMaskList with DefaultWindowsQuirks so
  '*.*' / 'foo.*' behave the way a file dialog expects. An empty or '*.*'
  pattern list normalises to AllFilesMask '*' (matches everything). ACaseSens
  selects case-sensitive matching. }
function TyFsMatchesFilter(const AName, APatterns: string; ACaseSens: Boolean): Boolean;

{ Parse an LCL filter string ('Desc (*.ext)|*.ext;*.e2|All files|*.*') into an
  array of (Caption, Patterns) pairs, splitting on '|' and pairing caption then
  patterns. A malformed / odd-segment string never crashes: a trailing caption
  with no patterns yields a spec whose Patterns is ''. An empty filter returns
  an empty array. }
function TyFsParseFilter(const AFilter: string): TTyFsFilterSpecArray;

{ The pattern list of the AIndex-th filter segment (AIndex is 1-based, the LCL
  FilterIndex convention). Out-of-range indices clamp to the first/last segment.
  Returns '' when the filter has no segments. }
function TyFsFilterPatterns(const AFilter: string; AIndex: Integer): string;

{ Compare two entries for a shell sort. Folders always sort before files when
  AFoldersFirst is set -- independent of AAscending. Otherwise the entries are
  ordered by AKey over their RAW values (Name via CompareFilenames, Size as
  Int64, Modified as TDateTime, TypeName case-insensitively). AAscending only
  flips the comparison between two comparable values, never the folders-first
  placement. Returns 0 when the keyed values are equal (a stable sort then
  preserves input order). }
function TyFsCompareEntries(const A, B: TTyFsEntry; AKey: TTyFsSortKey;
  AAscending, AFoldersFirst: Boolean): Integer;

{ In-place, STABLE sort of AEntries using TyFsCompareEntries (bottom-up merge
  sort). For flat consumers (file list box / tree); the ListView keeps its own
  order array and only calls TyFsCompareEntries. A length < 2 array is left
  untouched. }
procedure TyFsSortEntries(var AEntries: TTyFsEntryArray; AKey: TTyFsSortKey;
  AAscending, AFoldersFirst: Boolean);

{ The same in-place STABLE sort, ordered by a caller's own comparator instead of a
  key/direction/folders-first triple. A sibling rather than a wrapper because the
  two take genuinely different orderings: TyFsCompareEntries needs three arguments
  that no method-pointer signature carries. A nil comparator, or a length < 2
  array, leaves AEntries untouched. }
procedure TyFsSortEntriesBy(var AEntries: TTyFsEntryArray; ACompare: TTyFsCompareEvent);

{ True when APath holds at least one entry the AOptions set would keep -- the
  generalisation of TyFsHasSubdir to a tree that also shows files. Stops at the
  FIRST survivor, so it stays the cheap has-children probe a lazy tree stamps its
  expand arrow from, and it honours fotHidden (TyFsHasSubdir does not, which is why
  a folder holding only a hidden subdirectory used to show an arrow that expanded
  to nothing). A non-existent / unreadable directory returns False, never raises. }
function TyFsHasEntry(const APath: string; AOptions: TTyFsObjectTypes): Boolean;

{ The portable list of navigable "places", always with at least one element.

  Windows: one rkDrive per logical drive (GetLogicalDriveStrings); Path 'C:\',
  Display 'C:'. Unix: '/' (rkRoot), the user home (rkHome), then existing
  directories under /media/$USER, /run/media/$USER, /mnt, /Volumes (rkVolume).
  Never raises; never returns an empty array. This is the unit's only
  conditional platform branch. }
function TyFsRoots: TTyFsRootArray;

{ The name a root is shown under: the root without its trailing delimiter, 'C:' for 'C:\'.
  A root that is nothing but its delimiter is its own name: '/'. Only the name -- the path
  of drive C is 'C:\', and 'C:' used as a path is the current directory on that drive. }
function TyFsRootName(const ARoot: string): string;

{ #245. The user's COMMON FOLDERS -- Desktop, Documents, Downloads, Pictures, Music, Videos,
  always in that order -- as rkPlace entries: only those that exist, each once. Display is
  the library's own (translated) name for the folder, whatever it is called on disk; Path
  has no trailing delimiter. May be empty; never raises.

  Where they are is each platform's own business:
    Windows   the shell's special folders, so a Documents folder moved to another drive or
              into OneDrive is found where it is (Downloads through the known-folder call
              Vista added, and under the profile where that is not there);
    macOS     the fixed folders of the home directory (Videos is "Movies" there);
    else      the user-dirs.dirs file of the XDG configuration, whose folder names are
              localized (TyFsParseUserDirs), and the usual names under the home directory
              when there is no such file. }
function TyFsKnownFolders: TTyFsRootArray;

{ The known folders, then TyFsRoots: the places a file dialog offers. A stand-alone shell
  tree or look-in combo lists TyFsRoots alone unless its ShowPlaces is set. }
function TyFsPlaces: TTyFsRootArray;

{ What a user-dirs.dirs file says (xdg-user-dirs), pure: AText is the file, AHome the home
  directory $HOME stands for. One rkPlace entry per folder the file names, in the fixed
  order of TyFsKnownFolders whatever the order of the lines; nothing is looked up on disk.

  A line counts when it assigns one of the six keys a QUOTED value that is "$HOME/<path>" or
  an absolute path -- the two forms the format has. A folder pointed at the home directory
  itself ("$HOME/") is that format's way of switching the folder off, and is left out.
  Paths are joined with '/', the file's own separator, on every platform. }
function TyFsParseUserDirs(const AText, AHome: string): TTyFsRootArray;

{ ACandidates less the entries whose folder does not exist and the repeats of a folder
  already listed (compared as file names), in the same order; trailing delimiters removed. }
function TyFsExistingPlaces(const ACandidates: TTyFsRootArray): TTyFsRootArray;

{ #246. The picture APlace is listed with, never fpiByKind: its own when it has one, else
  what its Kind says -- the house for the home folder, a folder for a curated place, a drive
  for the rest (a drive, the file system's root, a mounted volume). }
function TyFsPlaceIconOf(const APlace: TTyFsRoot): TTyFsPlaceIcon;

{ #246. The folders the file dialogs were last accepted in, the latest first: ONE list for
  the process, which every file dialog shows as its recent places and adds to when it is
  accepted. Full paths, no trailing delimiter.

  The library keeps it in memory and nowhere else -- it writes no settings file. A program
  that wants the list to outlive the run reads it where it reads its other settings and
  writes it where it writes them:

    TyRecentFolders.LoadFromFile(...) / TyRecentFolders.Text := ...   at start-up
    TyRecentFolders.SaveToFile(...)   / ... := TyRecentFolders.Text   on the way out

  A folder that is no longer there stays in the list (a drive may be unplugged for now) and
  is left out of what a dialog shows. }
function TyRecentFolders: TStrings;

{ Puts AFolder at the head of TyRecentFolders -- moved there when it is already listed, as
  file names compare -- and drops what is then beyond TyRecentFoldersLimit. '' is ignored. }
procedure TyNoteRecentFolder(const AFolder: string);

var
  { How many folders TyRecentFolders keeps, and so how many recent places a dialog lists.
    0 keeps none. }
  TyRecentFoldersLimit: Integer = 5;

{ True when APath contains at least one subdirectory. Stops at the FIRST one
  found via FindFirstUTF8 with faDirectory (skipping '.'/'..') -- it never
  enumerates the whole directory, so it is the cheap has-children probe a lazy
  directory tree stamps its expand arrow from. A non-existent / unreadable
  directory returns False, never raises. }
function TyFsHasSubdir(const APath: string): Boolean;

{ The parent directory of APath, via ExtractFileDir(ChompPathDelim(APath)).
  Stable at a root: a drive/filesystem root maps to itself (or '' for ''). }
function TyFsParent(const APath: string): string;

{ The cumulative ancestor PATHS from root to leaf -- each crumb is a real navigable
  path, not a bare label, so a look-in combo can jump straight to it:
    '/home/tom'    -> ['/', '/home', '/home/tom']
    'C:\Users\Tom' -> ['C:\', 'C:\Users', 'C:\Users\Tom']
  The drive root keeps its trailing separator ('C:\'); every other crumb has none.
  The consumer derives a display label per crumb via ExtractFileName (or shows the
  root crumb verbatim). An empty path returns an empty array. }
function TyFsBreadcrumb(const APath: string): TStringArray;

{ Resolve a name typed into a Save dialog against ADir with an optional default
  extension. If ATyped has no directory part it is expanded against ADir via
  ExpandFileNameUTF8; a path that already carries a directory is kept as typed.
  ADefaultExt (a leading dot is added if missing) is appended only when the
  resolved name has no extension. An empty ATyped returns ''. }
function TyFsResolveSaveName(const ADir, ATyped, ADefaultExt: string): string;

{ #445. Whether a rename of AOldPath to ANewPath would leave everything else in place: True
  when nothing is at ANewPath, or when what is there is AOldPath itself -- a rename that only
  changes the case of the name, on a file system that does not tell case apart. The shell
  views ask this before they rename: the POSIX rename on Linux and macOS replaces an existing
  file or empty folder of the new name without a word, where Windows refuses. }
function TyFsRenameIsFree(const AOldPath, ANewPath: string): Boolean;

{ #445. A leaf name a rename in place can use: not blank and with no path delimiter in it
  (that would move the entry elsewhere). Says nothing about characters the file system
  refuses; the rename itself fails on those. }
function TyFsIsLeafName(const AName: string): Boolean;

{ #445. The file attributes AFileType names, as the faXxx bits of a search record's Attr
  (ftNormal has none). }
function TyFsFileTypeAttr(const AFileType: TTyFsFileType): LongInt;

{ #445. Whether AFileType keeps AEntry -- the attribute test of LCL's and VCL's
  TFileListBox.FileType: with ftNormal in the set every entry passes; without it only an
  entry carrying at least one of the attributes the set names (read-only, hidden, system,
  volume, directory, archive). [ftReadOnly] keeps the read-only entries alone, [] keeps none. }
function TyFsFileTypeKeeps(const AEntry: TTyFsEntry; const AFileType: TTyFsFileType): Boolean;

{ #445. The kind of drive ARoot ('D:\') is. Windows asks GetDriveType, which does not touch
  the drive; every other platform answers fdtUnknown. Never raises. }
function TyFsDriveTypeOf(const ARoot: string): TTyFsDriveType;

{ #445. The name the volume at ARoot carries ('Data'), '' when it has none or the platform
  does not say. Windows only: the volume's label, or for a network drive the share it is
  mapped to ('\\server\share'). A drive with no medium answers '' without the system's
  "insert a disk" box, and A: and B: are not asked at all (a floppy would spin up). On other
  platforms a mounted volume's folder already carries its name, so this answers ''. Touches
  the drive: call it when the label is to be shown, not on every listing. }
function TyFsVolumeLabel(const ARoot: string): string;

{ #445. A drive's caption with its volume label: 'Data (D:)' -- ALabel, then the root's name
  (TyFsRootName) in brackets, through the resource string rsTyVolumeCaption. Just the root's
  name when ALabel is ''. }
function TyFsVolumeCaption(const ARoot, ALabel: string): string;

{ A heuristic kind label for AEntry: 'Folder' for a directory, else
  UpperCase(extension-without-dot)+' File' when there is an extension, else
  'File'. Not an OS-registered type description. The three are resource strings
  (rsFdTypeFolder, rsFdTypeFileOf, rsFdTypeFile), so a translated application gets them in
  its language (#249). }
function TyFsTypeName(const AEntry: TTyFsEntry): string;

implementation

{ Split S on Sep into its (possibly empty) segments. }
function SplitOnChar(const S: string; Sep: Char): TStringArray;
var
  i, start, n: Integer;
begin
  Result := nil;
  n := 0;
  start := 1;
  for i := 1 to Length(S) do
    if S[i] = Sep then
    begin
      SetLength(Result, n + 1);
      Result[n] := Copy(S, start, i - start);
      Inc(n);
      start := i + 1;
    end;
  { the final (or only) segment }
  SetLength(Result, n + 1);
  Result[n] := Copy(S, start, Length(S) - start + 1);
end;

function TyFsTypeName(const AEntry: TTyFsEntry): string;
var
  ext: string;
begin
  if AEntry.IsDir then
    Exit(rsFdTypeFolder);
  ext := ExtractFileExt(AEntry.Name);
  if (ext <> '') and (ext <> '.') then
  begin
    Delete(ext, 1, 1);                { drop the leading dot }
    Result := Format(rsFdTypeFileOf, [UpperCase(ext)])
  end
  else
    Result := rsFdTypeFile;
end;

function TyFsMatchesFilter(const AName, APatterns: string; ACaseSens: Boolean): Boolean;
var
  pat: string;
begin
  pat := Trim(APatterns);
  if (pat = '') or (pat = '*.*') then
    pat := '*';                       { AllFilesMask }
  Result := MatchesWindowsMaskList(AName, pat, ';', ACaseSens);
end;

function TyFsMaskCaseSensitive(AValue: TTyMaskCaseSensitivity): Boolean;
begin
  case AValue of
    mcsCaseSensitive:   Result := True;
    mcsCaseInsensitive: Result := False;
  else
    { FilenamesCaseSensitive is a compile-time const in FileUtil, so this is the
      unit's second platform branch -- but a constant one, not an IFDEF. }
    Result := FilenamesCaseSensitive;
  end;
end;

function TyFsReadDirectory(const ADir, AMask: string; AOptions: TTyFsObjectTypes;
  ACaseSens: Boolean = False): TTyFsEntryArray;
var
  sr: TSearchRec;
  base: string;
  isDir, isHidden: Boolean;
  n: Integer;
  e: TTyFsEntry;
begin
  Result := nil;
  n := 0;
  base := AppendPathDelim(ADir);
  { faAnyFile enumerates everything; we filter by option/mask below. A missing
    or unreadable directory returns a non-zero code -> the empty array. }
  if FindFirstUTF8(base + '*', faAnyFile, sr) = 0 then
    try
      repeat
        if (sr.Name = '.') or (sr.Name = '..') then
          Continue;
        isDir    := (sr.Attr and faDirectory) <> 0;
        {$push}{$warn symbol_platform off}
        isHidden := (sr.Attr and faHidden) <> 0;
        {$pop}
        if isHidden and not (fotHidden in AOptions) then
          Continue;
        if isDir and not (fotFolders in AOptions) then
          Continue;
        if (not isDir) and not (fotFiles in AOptions) then
          Continue;
        { AMask applies to FILES only; directories are always shown. The case rule
          is the caller's (default False = the file-dialog convention); it used to
          be a hard-coded False, so an app that needed exact-case matching had no
          way to ask for it. }
        if (not isDir) and not TyFsMatchesFilter(sr.Name, AMask, ACaseSens) then
          Continue;

        e.Name     := sr.Name;
        e.FullPath := base + sr.Name;
        e.IsDir    := isDir;
        e.IsHidden := isHidden;
        e.Size     := sr.Size;
        { DOS-packed timestamp -> TDateTime; guard so a bogus stamp never raises. }
        try
          e.Modified := FileDateToDateTime(sr.Time);
        except
          e.Modified := 0;
        end;
        e.Attr     := sr.Attr;
        e.TypeName := TyFsTypeName(e);

        SetLength(Result, n + 1);
        Result[n] := e;
        Inc(n);
      until FindNextUTF8(sr) <> 0;
    finally
      FindCloseUTF8(sr);
    end;
end;

function TyFsParseFilter(const AFilter: string): TTyFsFilterSpecArray;
var
  parts: TStringArray;
  i, n: Integer;
  spec: TTyFsFilterSpec;
begin
  Result := nil;
  if Trim(AFilter) = '' then
    Exit;
  parts := SplitOnChar(AFilter, '|');
  n := 0;
  i := 0;
  while i < Length(parts) do
  begin
    spec.Caption := parts[i];
    if (i + 1) < Length(parts) then
      spec.Patterns := parts[i + 1]
    else
      spec.Patterns := '';            { odd trailing caption: no patterns, never crash }
    SetLength(Result, n + 1);
    Result[n] := spec;
    Inc(n);
    Inc(i, 2);
  end;
end;

function TyFsFilterPatterns(const AFilter: string; AIndex: Integer): string;
var
  specs: TTyFsFilterSpecArray;
begin
  Result := '';
  specs := TyFsParseFilter(AFilter);
  if Length(specs) = 0 then
    Exit;
  if AIndex < 1 then
    AIndex := 1;
  if AIndex > Length(specs) then
    AIndex := Length(specs);
  Result := specs[AIndex - 1].Patterns;
end;

function TyFsCompareEntries(const A, B: TTyFsEntry; AKey: TTyFsSortKey;
  AAscending, AFoldersFirst: Boolean): Integer;
var
  cmp: Integer;
begin
  { Folders before files, ALWAYS -- placement is independent of direction. }
  if AFoldersFirst and (A.IsDir <> B.IsDir) then
  begin
    if A.IsDir then
      Result := -1
    else
      Result := 1;
    Exit;
  end;

  cmp := 0;
  case AKey of
    fskName:
      cmp := CompareFilenames(A.Name, B.Name);
    fskSize:
      if A.Size < B.Size then cmp := -1
      else if A.Size > B.Size then cmp := 1
      else cmp := 0;
    fskModified:
      if A.Modified < B.Modified then cmp := -1
      else if A.Modified > B.Modified then cmp := 1
      else cmp := 0;
    fskType:
      cmp := CompareText(A.TypeName, B.TypeName);
  end;

  { Direction only flips the comparison between two comparable values. }
  if not AAscending then
    cmp := -cmp;
  Result := cmp;
end;

procedure TyFsSortEntries(var AEntries: TTyFsEntryArray; AKey: TTyFsSortKey;
  AAscending, AFoldersFirst: Boolean);
var
  tmp: TTyFsEntryArray;
  n, width, i, lo, mid, hi: Integer;

  { Stable merge of [lo,mid) and [mid,hi) into tmp, then back into AEntries. }
  procedure MergeRun(ALo, AMid, AHi: Integer);
  var
    a, b, k: Integer;
  begin
    a := ALo;
    b := AMid;
    k := ALo;
    while (a < AMid) and (b < AHi) do
    begin
      { take the left run on a tie (<= 0) to stay stable }
      if TyFsCompareEntries(AEntries[a], AEntries[b], AKey, AAscending, AFoldersFirst) <= 0 then
      begin
        tmp[k] := AEntries[a];
        Inc(a);
      end
      else
      begin
        tmp[k] := AEntries[b];
        Inc(b);
      end;
      Inc(k);
    end;
    while a < AMid do
    begin
      tmp[k] := AEntries[a];
      Inc(a);
      Inc(k);
    end;
    while b < AHi do
    begin
      tmp[k] := AEntries[b];
      Inc(b);
      Inc(k);
    end;
    for k := ALo to AHi - 1 do
      AEntries[k] := tmp[k];
  end;

begin
  n := Length(AEntries);
  if n < 2 then
    Exit;
  SetLength(tmp, n);
  width := 1;
  while width < n do
  begin
    i := 0;
    while i < n do
    begin
      lo := i;
      mid := i + width;
      if mid > n then mid := n;
      hi := i + 2 * width;
      if hi > n then hi := n;
      MergeRun(lo, mid, hi);
      Inc(i, 2 * width);
    end;
    width := width * 2;
  end;
end;

procedure TyFsSortEntriesBy(var AEntries: TTyFsEntryArray; ACompare: TTyFsCompareEvent);
var
  tmp: TTyFsEntryArray;
  n, width, i, lo, mid, hi: Integer;

  { Stable merge of [lo,mid) and [mid,hi) into tmp, then back into AEntries. }
  procedure MergeRun(ALo, AMid, AHi: Integer);
  var
    a, b, k: Integer;
  begin
    a := ALo;
    b := AMid;
    k := ALo;
    while (a < AMid) and (b < AHi) do
    begin
      { take the left run on a tie (<= 0) to stay stable }
      if ACompare(AEntries[a], AEntries[b]) <= 0 then
      begin
        tmp[k] := AEntries[a];
        Inc(a);
      end
      else
      begin
        tmp[k] := AEntries[b];
        Inc(b);
      end;
      Inc(k);
    end;
    while a < AMid do
    begin
      tmp[k] := AEntries[a];
      Inc(a);
      Inc(k);
    end;
    while b < AHi do
    begin
      tmp[k] := AEntries[b];
      Inc(b);
      Inc(k);
    end;
    for k := ALo to AHi - 1 do
      AEntries[k] := tmp[k];
  end;

begin
  if not Assigned(ACompare) then
    Exit;
  n := Length(AEntries);
  if n < 2 then
    Exit;
  SetLength(tmp, n);
  width := 1;
  while width < n do
  begin
    i := 0;
    while i < n do
    begin
      lo := i;
      mid := i + width;
      if mid > n then mid := n;
      hi := i + 2 * width;
      if hi > n then hi := n;
      MergeRun(lo, mid, hi);
      Inc(i, 2 * width);
    end;
    width := width * 2;
  end;
end;

function TyFsRootName(const ARoot: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(ARoot);
  if Result = '' then Result := ARoot;   { '/' is all there is of that root }
end;

{ ---------------------------------------------------------------------------
  #445: attributes, drive kinds, volume labels
  --------------------------------------------------------------------------- }

function TyFsFileTypeAttr(const AFileType: TTyFsFileType): LongInt;
const
  {$push}{$warn symbol_platform off}{$warn symbol_deprecated off}
  cAttr: array[TTyFsFileAttr] of LongInt = (faReadOnly, faHidden, faSysFile, faVolumeId,
    faDirectory, faArchive, 0);
  {$pop}
var
  a: TTyFsFileAttr;
begin
  Result := 0;
  for a := Low(TTyFsFileAttr) to High(TTyFsFileAttr) do
    if a in AFileType then
      Result := Result or cAttr[a];
end;

function TyFsRenameIsFree(const AOldPath, ANewPath: string): Boolean;
begin
  if SameFileName(ChompPathDelim(AOldPath), ChompPathDelim(ANewPath)) then
    Exit(True);   { the same entry under another case: nothing else is touched }
  Result := not (FileExistsUTF8(ANewPath) or DirectoryExistsUTF8(ANewPath));
end;

function TyFsIsLeafName(const AName: string): Boolean;
begin
  Result := (Trim(AName) <> '') and (Pos('/', AName) = 0) and (Pos('\', AName) = 0);
end;

function TyFsFileTypeKeeps(const AEntry: TTyFsEntry; const AFileType: TTyFsFileType): Boolean;
begin
  if ftNormal in AFileType then Exit(True);
  Result := (AEntry.Attr and TyFsFileTypeAttr(AFileType)) <> 0;
end;

{$IFDEF MSWINDOWS}
type
  TTyWNetGetConnectionW = function(lpLocalName, lpRemoteName: PWideChar;
    var lpnLength: DWORD): DWORD; stdcall;

{ The share a network drive is mapped to, '' when mpr.dll will not say. Looked up at run time:
  only a program that shows a network drive's caption pays for the library. }
function WinNetworkShare(const ADrive: UnicodeString): string;
var
  lib: HMODULE;
  get: TTyWNetGetConnectionW;
  buf: array[0..MAX_PATH] of WideChar;
  len: DWORD;
begin
  Result := '';
  lib := LoadLibrary('mpr.dll');
  if lib = 0 then Exit;
  try
    Pointer(get) := GetProcAddress(lib, 'WNetGetConnectionW');
    if not Assigned(get) then Exit;
    FillChar(buf{%H-}, SizeOf(buf), 0);
    len := Length(buf);
    if get(PWideChar(ADrive), @buf[0], len) = NO_ERROR then
      Result := UTF8Encode(UnicodeString(PWideChar(@buf[0])));
  finally
    FreeLibrary(lib);
  end;
end;
{$ENDIF}

function TyFsDriveTypeOf(const ARoot: string): TTyFsDriveType;
begin
  Result := fdtUnknown;
  {$IFDEF MSWINDOWS}
  if ARoot = '' then Exit;
  case GetDriveTypeW(PWideChar(UTF8Decode(AppendPathDelim(ARoot)))) of
    DRIVE_FIXED:     Result := fdtFixed;
    DRIVE_REMOVABLE: Result := fdtRemovable;
    DRIVE_REMOTE:    Result := fdtNetwork;
    DRIVE_CDROM:     Result := fdtOptical;
    DRIVE_RAMDISK:   Result := fdtRamDisk;
  end;
  {$ENDIF}
end;

function TyFsVolumeLabel(const ARoot: string): string;
{$IFDEF MSWINDOWS}
var
  root: UnicodeString;
  buf: array[0..MAX_PATH] of WideChar;
  serial, maxLen, flags: DWORD;
  oldMode: UINT;
  kind: TTyFsDriveType;
begin
  Result := '';
  if ARoot = '' then Exit;
  root := UTF8Decode(AppendPathDelim(ARoot));
  kind := TyFsDriveTypeOf(ARoot);
  { A: and B: are floppy drives by convention: asking one for its label spins it up, and
    VCL's drive box leaves them unlabelled for the same reason. }
  if (kind = fdtRemovable) and (Length(root) >= 2) and (root[2] = ':')
     and (UpCase(Char(root[1])) in ['A', 'B']) then Exit;
  if kind = fdtNetwork then
  begin
    Result := WinNetworkShare(Copy(root, 1, 2));
    Exit;
  end;
  FillChar(buf{%H-}, SizeOf(buf), 0);
  { No "there is no disk in the drive" box for an empty card reader or optical drive. }
  oldMode := SetErrorMode(SEM_FAILCRITICALERRORS);
  try
    serial := 0; maxLen := 0; flags := 0;
    if GetVolumeInformationW(PWideChar(root), @buf[0], Length(buf), @serial, maxLen, flags,
         nil, 0) then
      Result := UTF8Encode(UnicodeString(PWideChar(@buf[0])));
  finally
    SetErrorMode(oldMode);
  end;
end;
{$ELSE}
begin
  Result := '';
end;
{$ENDIF}

function TyFsVolumeCaption(const ARoot, ALabel: string): string;
begin
  if ALabel = '' then
    Result := TyFsRootName(ARoot)
  else
    Result := Format(rsTyVolumeCaption, [ALabel, TyFsRootName(ARoot)]);
end;

function TyFsRoots: TTyFsRootArray;
{$IFDEF MSWINDOWS}
var
  buf: array[0..255] of AnsiChar;
  p: PAnsiChar;
  drive: string;
  n: Integer;
begin
  Result := nil;
  n := 0;
  FillChar(buf{%H-}, SizeOf(buf), 0);
  { GetLogicalDriveStrings fills a double-null-terminated list: 'C:\'#0'D:\'#0#0 }
  if GetLogicalDriveStrings(Length(buf) - 1, @buf[0]) > 0 then
  begin
    p := @buf[0];
    while p^ <> #0 do
    begin
      drive := p;                     { copies up to the null: e.g. 'C:\' }
      SetLength(Result, n + 1);
      Result[n].Path    := drive;
      { #250: 'C:'. ChompPathDelim was used here and keeps the delimiter of a root, so the
        name was 'C:\' like the path, against what this unit says of it above. }
      Result[n].Display := TyFsRootName(drive);
      Result[n].Kind    := rkDrive;
      Inc(n);
      Inc(p, Length(drive) + 1);      { step past this entry and its null }
    end;
  end;
  { Guarantee at least one root even if the API returned nothing. }
  if n = 0 then
  begin
    SetLength(Result, 1);
    Result[0].Path    := 'C:\';
    Result[0].Display := 'C:';
    Result[0].Kind    := rkDrive;
  end;
end;
{$ELSE}
var
  home, user: string;
  n: Integer;

  procedure AddRoot(const APath, ADisplay: string; AKind: TTyFsRootKind);
  begin
    SetLength(Result, n + 1);
    Result[n].Path    := APath;
    Result[n].Display := ADisplay;
    Result[n].Kind    := AKind;
    Inc(n);
  end;

  { Add every immediate subdirectory of ABase as an rkVolume (mounted media). }
  procedure ScanMounts(const ABase: string);
  var
    sr: TSearchRec;
    base: string;
  begin
    if not DirectoryExistsUTF8(ABase) then
      Exit;
    base := AppendPathDelim(ABase);
    if FindFirstUTF8(base + '*', faDirectory, sr) = 0 then
      try
        repeat
          if ((sr.Attr and faDirectory) <> 0) and (sr.Name <> '.') and (sr.Name <> '..') then
            AddRoot(base + sr.Name, sr.Name, rkVolume);
        until FindNextUTF8(sr) <> 0;
      finally
        FindCloseUTF8(sr);
      end;
  end;

begin
  Result := nil;
  n := 0;
  AddRoot('/', '/', rkRoot);          { the filesystem root is always present }
  home := ChompPathDelim(GetUserDir);
  if (home <> '') and DirectoryExistsUTF8(home) then
    AddRoot(home, ExtractFileName(home), rkHome);
  user := GetEnvironmentVariable('USER');
  if user <> '' then
  begin
    ScanMounts('/media/' + user);
    ScanMounts('/run/media/' + user);
  end;
  ScanMounts('/mnt');
  ScanMounts('/Volumes');             { macOS mounts }
end;
{$ENDIF}

{ ---------------------------------------------------------------------------
  #245: the user's common folders
  --------------------------------------------------------------------------- }

type
  { The six, in the order they are always listed in. }
  TTyKnownFolder = (kfDesktop, kfDocuments, kfDownloads, kfPictures, kfMusic, kfVideos);

function KnownFolderName(AFolder: TTyKnownFolder): string;
begin
  case AFolder of
    kfDesktop:   Result := rsFdPlaceDesktop;
    kfDocuments: Result := rsFdPlaceDocuments;
    kfDownloads: Result := rsFdPlaceDownloads;
    kfPictures:  Result := rsFdPlacePictures;
    kfMusic:     Result := rsFdPlaceMusic;
  else
    Result := rsFdPlaceVideos;
  end;
end;

procedure AddKnownFolder(var AList: TTyFsRootArray; const APath: string;
  AFolder: TTyKnownFolder);
const
  cKnownFolderIcon: array[TTyKnownFolder] of TTyFsPlaceIcon = (fpiDesktop, fpiDocuments,
    fpiDownloads, fpiPictures, fpiMusic, fpiVideos);
var
  n: Integer;
begin
  if APath = '' then Exit;
  n := Length(AList);
  SetLength(AList, n + 1);
  AList[n].Path    := APath;
  AList[n].Display := KnownFolderName(AFolder);
  AList[n].Kind    := rkPlace;
  AList[n].Icon    := cKnownFolderIcon[AFolder];
end;

function TyFsParseUserDirs(const AText, AHome: string): TTyFsRootArray;
const
  cKeys: array[TTyKnownFolder] of string = ('XDG_DESKTOP_DIR', 'XDG_DOCUMENTS_DIR',
    'XDG_DOWNLOAD_DIR', 'XDG_PICTURES_DIR', 'XDG_MUSIC_DIR', 'XDG_VIDEOS_DIR');
var
  found: array[TTyKnownFolder] of string;
  home, line, key, raw, val, path: string;
  f: TTyKnownFolder;
  p, lineStart, i: Integer;
  closed, known: Boolean;

  { '/' off the end, by hand: this is the file's separator, not the platform's, and the
    platform's helpers would rewrite it on Windows. }
  function NoTrailingSlash(const S: string): string;
  begin
    Result := S;
    while (Length(Result) > 1) and (Result[Length(Result)] = '/') do
      SetLength(Result, Length(Result) - 1);
  end;

begin
  Result := nil;
  home := NoTrailingSlash(AHome);
  for f := Low(TTyKnownFolder) to High(TTyKnownFolder) do
    found[f] := '';
  lineStart := 1;
  while lineStart <= Length(AText) do
  begin
    p := lineStart;
    while (p <= Length(AText)) and (AText[p] <> #10) do Inc(p);
    line := Trim(Copy(AText, lineStart, p - lineStart));   // Trim takes a CR with it
    lineStart := p + 1;
    if (line = '') or (line[1] = '#') then Continue;
    p := Pos('=', line);
    if p < 2 then Continue;
    key := Trim(Copy(line, 1, p - 1));
    known := False;
    for f := Low(TTyKnownFolder) to High(TTyKnownFolder) do
      if key = cKeys[f] then
      begin
        known := True;
        Break;
      end;
    if not known then Continue;
    { The value: a double-quoted string in which a backslash takes the next character as it
      is. Anything else -- no quote, a quote that never closes -- is not a value. }
    raw := Trim(Copy(line, p + 1, MaxInt));
    if (raw = '') or (raw[1] <> '"') then Continue;
    val := '';
    closed := False;
    i := 2;
    while i <= Length(raw) do
    begin
      if raw[i] = '"' then
      begin
        closed := True;
        Break;
      end;
      if (raw[i] = '\') and (i < Length(raw)) then Inc(i);
      val := val + raw[i];
      Inc(i);
    end;
    if not closed then Continue;
    { "$HOME/<path>" or an absolute path; the format has no third form. }
    if Copy(val, 1, 6) = '$HOME/' then
      path := NoTrailingSlash(home + Copy(val, 6, MaxInt))
    else if (val <> '') and (val[1] = '/') then
      path := NoTrailingSlash(val)
    else
      Continue;
    if path = home then Continue;   // "$HOME/": the folder is switched off
    found[f] := path;
  end;
  for f := Low(TTyKnownFolder) to High(TTyKnownFolder) do
    AddKnownFolder(Result, found[f], f);
end;

function TyFsExistingPlaces(const ACandidates: TTyFsRootArray): TTyFsRootArray;
var
  i, j, n: Integer;
  p: string;
  repeated: Boolean;
begin
  Result := nil;
  n := 0;
  for i := 0 to High(ACandidates) do
  begin
    p := ChompPathDelim(ACandidates[i].Path);
    if (p = '') or not DirectoryExistsUTF8(p) then Continue;
    repeated := False;
    for j := 0 to n - 1 do
      if CompareFilenames(Result[j].Path, p) = 0 then
      begin
        repeated := True;
        Break;
      end;
    if repeated then Continue;
    SetLength(Result, n + 1);
    Result[n] := ACandidates[i];
    Result[n].Path := p;
    Inc(n);
  end;
end;

{$IFDEF MSWINDOWS}
const
  { shlobj.h. Declared here, with the two calls, so this unit needs nothing but Windows. }
  TyCsidlPersonal         = $0005;   // Documents
  TyCsidlMyMusic          = $000D;
  TyCsidlMyVideo          = $000E;
  TyCsidlDesktopDirectory = $0010;
  TyCsidlMyPictures       = $0027;
  TyFolderIdDownloads: TGUID = '{374DE290-123F-4565-9164-39C4925E467B}';

function TySHGetSpecialFolderPathW(hwndOwner: HWND; lpszPath: PWideChar; csidl: LongInt;
  fCreate: BOOL): BOOL; stdcall; external 'shell32.dll' name 'SHGetSpecialFolderPathW';
procedure TyCoTaskMemFree(pv: Pointer); stdcall; external 'ole32.dll' name 'CoTaskMemFree';

{ Where the shell has one of its special folders, '' when it has none. The folder is asked
  for, never created. }
function WinSpecialFolder(ACsidl: LongInt): string;
var
  buf: array[0..MAX_PATH] of WideChar;
begin
  Result := '';
  FillChar(buf{%H-}, SizeOf(buf), 0);
  if TySHGetSpecialFolderPathW(0, @buf[0], ACsidl, False) then
    Result := UTF8Encode(UnicodeString(PWideChar(@buf[0])));
end;

{ Downloads has no CSIDL: it came with the known-folder call of Windows Vista. That call is
  looked up at run time, so the library still loads where it is missing; there, and wherever
  the shell will not say, the folder of that name under the profile is the answer. }
function WinDownloadsFolder: string;
type
  TGetKnownFolderPath = function(const rfid: TGUID; dwFlags: DWORD; hToken: THandle;
    out ppszPath: PWideChar): HRESULT; stdcall;
var
  shell: HMODULE;
  get: TGetKnownFolderPath;
  p: PWideChar;
begin
  Result := '';
  shell := GetModuleHandle('shell32.dll');   // loaded: the special-folder call is its import
  if shell <> 0 then
  begin
    Pointer(get) := GetProcAddress(shell, 'SHGetKnownFolderPath');
    if Assigned(get) then
    begin
      p := nil;
      if (get(TyFolderIdDownloads, 0, 0, p) = S_OK) and (p <> nil) then
        Result := UTF8Encode(UnicodeString(p));
      if p <> nil then TyCoTaskMemFree(p);
    end;
  end;
  if Result = '' then
  begin
    Result := GetEnvironmentVariableUTF8('USERPROFILE');
    if Result <> '' then Result := AppendPathDelim(Result) + 'Downloads';
  end;
end;
{$ENDIF}

function TyFsKnownFolders: TTyFsRootArray;
var
  c: TTyFsRootArray;
{$IFNDEF MSWINDOWS}
  home: string;
  {$IFNDEF DARWIN}
  cfg: string;
  {$ENDIF}

  procedure UnderHome(const AName: string; AFolder: TTyKnownFolder);
  begin
    AddKnownFolder(c, home + '/' + AName, AFolder);
  end;
{$ENDIF}
begin
  c := nil;
  {$IFDEF MSWINDOWS}
  AddKnownFolder(c, WinSpecialFolder(TyCsidlDesktopDirectory), kfDesktop);
  AddKnownFolder(c, WinSpecialFolder(TyCsidlPersonal), kfDocuments);
  AddKnownFolder(c, WinDownloadsFolder, kfDownloads);
  AddKnownFolder(c, WinSpecialFolder(TyCsidlMyPictures), kfPictures);
  AddKnownFolder(c, WinSpecialFolder(TyCsidlMyMusic), kfMusic);
  AddKnownFolder(c, WinSpecialFolder(TyCsidlMyVideo), kfVideos);
  {$ELSE}
  home := ChompPathDelim(GetUserDir);
  if home <> '' then
  begin
    {$IFDEF DARWIN}
    { The Finder shows these under localized names; on disk they are always these. }
    UnderHome('Desktop', kfDesktop);
    UnderHome('Documents', kfDocuments);
    UnderHome('Downloads', kfDownloads);
    UnderHome('Pictures', kfPictures);
    UnderHome('Music', kfMusic);
    UnderHome('Movies', kfVideos);
    {$ELSE}
    cfg := GetEnvironmentVariableUTF8('XDG_CONFIG_HOME');
    if cfg = '' then cfg := home + '/.config';
    cfg := ChompPathDelim(cfg) + '/user-dirs.dirs';
    if FileExistsUTF8(cfg) then
      try
        c := TyFsParseUserDirs(ReadFileToString(cfg), home);
      except
        c := nil;   // unreadable: the usual names below
      end;
    if Length(c) = 0 then
    begin
      UnderHome('Desktop', kfDesktop);
      UnderHome('Documents', kfDocuments);
      UnderHome('Downloads', kfDownloads);
      UnderHome('Pictures', kfPictures);
      UnderHome('Music', kfMusic);
      UnderHome('Videos', kfVideos);
    end;
    {$ENDIF}
  end;
  {$ENDIF}
  Result := TyFsExistingPlaces(c);
end;

function TyFsPlaceIconOf(const APlace: TTyFsRoot): TTyFsPlaceIcon;
begin
  Result := APlace.Icon;
  if Result <> fpiByKind then Exit;
  case APlace.Kind of
    rkHome:  Result := fpiHome;
    rkPlace: Result := fpiFolder;
  else
    Result := fpiDrive;
  end;
end;

var
  GRecentFolders: TStringList = nil;

function TyRecentFolders: TStrings;
begin
  if GRecentFolders = nil then
    GRecentFolders := TStringList.Create;
  Result := GRecentFolders;
end;

procedure TyNoteRecentFolder(const AFolder: string);
var
  p: string;
  list: TStrings;
  i: Integer;
begin
  p := ChompPathDelim(Trim(AFolder));   // a root keeps its delimiter
  if p = '' then Exit;
  list := TyRecentFolders;
  for i := list.Count - 1 downto 0 do
    if CompareFilenames(ChompPathDelim(list[i]), p) = 0 then
      list.Delete(i);
  list.Insert(0, p);
  while (list.Count > 0) and (list.Count > TyRecentFoldersLimit) do
    list.Delete(list.Count - 1);
end;

function TyFsPlaces: TTyFsRootArray;
var
  roots: TTyFsRootArray;
  i, n: Integer;
begin
  Result := TyFsKnownFolders;
  roots := TyFsRoots;
  n := Length(Result);
  SetLength(Result, n + Length(roots));
  for i := 0 to High(roots) do
    Result[n + i] := roots[i];
end;

function TyFsHasSubdir(const APath: string): Boolean;
var
  sr: TSearchRec;
  base: string;
begin
  Result := False;
  base := AppendPathDelim(APath);
  { faDirectory is a "may include" filter, not exclusive -- FindFirst still hands
    back files, so each survivor's attr is re-checked. Break on the first real
    subdirectory: this must stay cheap (it runs once per node during lazy init). }
  if FindFirstUTF8(base + '*', faDirectory, sr) = 0 then
    try
      repeat
        if ((sr.Attr and faDirectory) <> 0) and (sr.Name <> '.') and (sr.Name <> '..') then
        begin
          Result := True;
          Break;
        end;
      until FindNextUTF8(sr) <> 0;
    finally
      FindCloseUTF8(sr);
    end;
end;

function TyFsHasEntry(const APath: string; AOptions: TTyFsObjectTypes): Boolean;
var
  sr: TSearchRec;
  base: string;
  isDir, isHidden: Boolean;
begin
  Result := False;
  if AOptions * [fotFolders, fotFiles] = [] then
    Exit;                             { nothing would be kept -- do not touch disk }
  base := AppendPathDelim(APath);
  { faAnyFile then filter, same shape as TyFsReadDirectory, but breaking at the
    first survivor: this runs once per node during lazy init and must stay cheap. }
  if FindFirstUTF8(base + '*', faAnyFile, sr) = 0 then
    try
      repeat
        if (sr.Name = '.') or (sr.Name = '..') then
          Continue;
        isDir := (sr.Attr and faDirectory) <> 0;
        {$push}{$warn symbol_platform off}
        isHidden := (sr.Attr and faHidden) <> 0;
        {$pop}
        if isHidden and not (fotHidden in AOptions) then
          Continue;
        if isDir and not (fotFolders in AOptions) then
          Continue;
        if (not isDir) and not (fotFiles in AOptions) then
          Continue;
        Result := True;
        Break;
      until FindNextUTF8(sr) <> 0;
    finally
      FindCloseUTF8(sr);
    end;
end;

function TyFsParent(const APath: string): string;
begin
  Result := ExtractFileDir(ChompPathDelim(APath));
end;

function TyFsBreadcrumb(const APath: string): TStringArray;
var
  i, n: Integer;

  procedure Emit(const APart: string);
  begin
    if APart = '' then Exit;
    { Never repeat the crumb just added (e.g. a bare root, whose prefix and whole-path
      crumbs coincide). }
    if (n > 0) and (Result[n - 1] = APart) then Exit;
    SetLength(Result, n + 1);
    Result[n] := APart;
    Inc(n);
  end;

  { Normalise a cumulative prefix into a crumb. Keep the trailing separator ONLY for a
    root -- a bare '/' or a drive root 'X:\'; otherwise drop it. The input's own
    separators are preserved (never the host PathDelim), so a '/'-path yields '/' crumbs
    and a '\'-path yields '\' crumbs regardless of which OS runs this. }
  function Crumb(const APrefix: string): string;
  var
    L: Integer;
  begin
    Result := APrefix;
    L := Length(Result);
    if L = 0 then Exit;
    if (L = 1) and (Result[1] in AllowDirectorySeparators) then Exit;   { unix root '/' }
    if (L >= 2) and (Result[L] in AllowDirectorySeparators)
       and (Result[L - 1] = DriveDelim) then Exit;                      { drive root 'C:\' }
    if Result[L] in AllowDirectorySeparators then
      SetLength(Result, L - 1);                                         { strip trailing sep }
  end;

begin
  Result := nil;
  n := 0;
  if APath = '' then Exit;
  { A crumb at every separator boundary (the cumulative prefix up to and including it),
    then the whole path -- each a real navigable path, not a bare label. Crumb() applies
    the root rules; Emit() drops the duplicate a bare root produces. }
  for i := 1 to Length(APath) do
    if APath[i] in AllowDirectorySeparators then
      Emit(Crumb(Copy(APath, 1, i)));
  Emit(Crumb(APath));
end;

function TyFsResolveSaveName(const ADir, ATyped, ADefaultExt: string): string;
var
  defExt: string;
begin
  Result := '';
  if ATyped = '' then
    Exit;
  { Against ADir whatever the name holds: a relative folder part too (#179), which was kept as
    typed and so read against the process's current folder. An absolute path comes back as
    it is. }
  Result := ExpandFileNameUTF8(ATyped, ADir);
  { Append the default extension only when none is present. }
  if (ExtractFileExt(Result) = '') and (ADefaultExt <> '') then
  begin
    defExt := ADefaultExt;
    if defExt[1] <> '.' then
      defExt := '.' + defExt;
    Result := Result + defExt;
  end;
end;

finalization
  FreeAndNil(GRecentFolders);

end.
