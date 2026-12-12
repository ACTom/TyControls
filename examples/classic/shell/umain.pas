unit umain;

{ TTyShellTreeView + TTyShellListView + TTyShellComboBox + TTyFilterComboBox demo
  -- a mini "file browser", also the layout prototype for the Phase 7 file dialog.

  Top is the "look-in" dropdown (TTyShellComboBox): the breadcrumb ancestors of the current
  directory + each drive; click a row to jump there.
  Left is the directory tree (TTyShellTreeView): folders only, lazy-loaded. Right is the file
  list (TTyShellListView): the current directory's contents, four columns, with view switching /
  header-click sorting / F2 rename / grouping by kind. Bottom is the "file type" dropdown
  (TTyFilterComboBox): pick a filter preset and the list's Mask follows (directories always show).

  All four stay in sync: click a directory in the tree, double-click a folder in the list, pick an
  ancestor/drive in look-in -- navigate anywhere and the other three follow. An FSyncing flag blocks
  the "tree -> list -> tree" feedback loop. The look-in dropdown is display-only sync (setting its
  Directory fires no event), so it is written directly inside the sync, outside FSyncing.

  None of the four controls introduce any new theme token; no image assets are needed (the
  folder/file glyphs are built into the controls). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls,
  tyControls.Controller, tyControls.Form, tyControls.TyLabel,
  tyControls.Button, tyControls.CheckBox, tyControls.ComboBox, tyControls.ToggleSwitch,
  tyControls.BuiltinThemes,
  tyControls.FileSystem, tyControls.ShellListView, tyControls.ShellTreeView,
  tyControls.ShellComboBox, tyControls.FilterComboBox,
  tyControls.ListView.Layout, tyControls.ListView, tyControls.PageControl,
  tyControls.TabSheet, tyControls.ShellChangeNotifier, tyControls.Memo;

type
  TMainForm = class(TTyForm)
    TitleBar1: TTyTitleBar;
    DarkSwitch: TTyToggleSwitch;
    ThemeCombo: TTyComboBox;

    Pages: TTyPageControl;
    BrowserPage: TTyTabSheet;
    ChkAuto: TTyCheckBox;
    BtnUp:     TTyButton;
    ChkHidden: TTyCheckBox;
    ChkGroup:  TTyCheckBox;
    ChkFoldersFirst: TTyCheckBox;
    ChkMulti:        TTyCheckBox;
    BtnRefresh:      TTyButton;
    LblView:   TTyLabel;
    ViewCombo: TTyComboBox;

    LblLookIn: TTyLabel;
    LookIn:    TTyShellComboBox;

    Tree1: TTyShellTreeView;
    List1: TTyShellListView;

    LblHint:    TTyLabel;
    LblFilter:  TTyLabel;
    FilterCombo: TTyFilterComboBox;
    LblSelection: TTyLabel;
    LblStatus:  TTyLabel;

    ShellPage: TTyTabSheet;
    WatchHint: TTyLabel;
    WatchStart: TTyButton;
    WatchCreate: TTyButton;
    WatchRename: TTyButton;
    WatchRemove: TTyButton;
    WatchStatus: TTyLabel;
    WatchLog: TTyMemo;
    Watch: TTyShellChangeNotifier;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure ChkAutoChange(Sender: TObject);
    procedure Tree1PathChange(Sender: TObject);
    procedure List1DirectoryChange(Sender: TObject);
    procedure List1FileActivate(Sender: TObject; AIndex: Integer);
    procedure List1SelectItem(Sender: TObject; AIndex: Integer);
    procedure LookInSelectPath(Sender: TObject);
    procedure FilterComboFilterChange(Sender: TObject);
    procedure ChkHiddenChange(Sender: TObject);
    procedure ChkGroupChange(Sender: TObject);
    procedure ChkFoldersFirstChange(Sender: TObject);
    procedure ChkMultiChange(Sender: TObject);
    procedure ViewComboChange(Sender: TObject);
    procedure BtnRefreshClick(Sender: TObject);
    procedure BtnUpClick(Sender: TObject);
    procedure ThemeComboChange(Sender: TObject);
    procedure DarkSwitchChange(Sender: TObject);
    procedure WatchStartClick(Sender: TObject);
    procedure WatchCreateClick(Sender: TObject);
    procedure WatchRenameClick(Sender: TObject);
    procedure WatchRemoveClick(Sender: TObject);
    procedure WatchChange(Sender: TObject; const AChanges: TTyShellChanges);
  private
    FWatchDir: string;
    { Guards the tree<->list two-way sync so a tree-driven list load, or a list-driven
      tree reveal, does not bounce back and re-fire forever. }
    FSyncing: Boolean;
    function SamplePath(const AName: string): string;
    procedure NavigateTo(const APath: string);
    procedure ShowCurrent(const APath: string);
    procedure ShowSelection;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

resourcestring
  { View-style names, filter captions and status texts. Patterns keep their
    dialog syntax; only the description half of each filter translates. }
  rsViewReport = 'Report';
  rsViewList   = 'List';
  rsViewSmall  = 'Small icons';
  rsViewIcons  = 'Icons';
  rsViewTile   = 'Tile';
  rsFilterAll  = 'All files (*.*)';
  rsFilterCode = 'Code (*.pas;*.lpr;*.inc)';
  rsFilterDoc  = 'Document (*.md;*.txt)';
  rsCurDirFmt  = 'Current directory:%s';
  rsSelNone    = 'SelectedFile: (none) - SelCount 0';
  rsSelFmt     = 'SelectedFile: %s - SelCount %d';
  rsOpenFmt    = 'Open file:%s';

  rsWatching = 'Watching: %s';
  rsWatchUnsupported = 'Could not watch the temporary folder.';
  rsWatchDirError = 'Could not create the temporary folder.';
  rsSamplePresent = 'Remove the existing sample before creating another one.';
  rsWatchCreateError = 'Could not create the sample: %s';
  rsWatchRenameError = 'Create the sample first, or remove the renamed sample.';
  rsWatchRemoveError = 'There is no sample to remove.';
  rsAdded = 'Added %s';
  rsRemoved = 'Removed %s';
  rsUpdated = 'Updated %s';
  rsRenamed = 'Renamed %s to %s';
  rsFolderChanged = 'The watched folder changed.';

const
  SampleName = 'sample.txt';
  RenamedSampleName = 'renamed.txt';

function ThemesDir: string;
var
  Dir: string;
  i: Integer;
begin
  Dir := ExtractFilePath(ExpandFileName(ParamStr(0)));
  for i := 1 to 8 do
  begin
    if DirectoryExists(Dir + 'themes') then Exit(Dir + 'themes' + PathDelim);
    Dir := ExtractFilePath(ExcludeTrailingPathDelimiter(Dir));
    if Dir = '' then Break;
  end;
  Result := 'themes' + PathDelim;
end;

procedure TMainForm.FormCreate(Sender: TObject);
var
  startDir: string;
  i: Integer;
begin
  { Built-in themes are compiled in, so the switcher works without locating a themes/ folder. }
  TyRegisterBuiltinThemes;
  TyDefaultController.ThemeName := 'default';
  for i := 0 to High(TyBuiltinThemeNames) do
    ThemeCombo.Items.Add(TyBuiltinThemeNames[i]);
  ThemeCombo.ItemIndex := ThemeCombo.Items.IndexOf('default');

  { The list renames on F2 (opt-in; the default is read-only so a stray F2 can't rename). }
  List1.ReadOnly := False;

  { View styles, in TTyListViewStyle order for the case in ViewComboChange. The list already
    feeds the SAME kind-glyph list to both SmallImages and LargeImages, so every mode has
    icons without any extra wiring. }
  ViewCombo.Items.Add(rsViewReport);
  ViewCombo.Items.Add(rsViewList);
  ViewCombo.Items.Add(rsViewSmall);
  ViewCombo.Items.Add(rsViewIcons);
  ViewCombo.Items.Add(rsViewTile);
  ViewCombo.ItemIndex := 0;

  { Filter presets: a segment Caption + its ';'-separated pattern list. Selecting one sets
    List1.Mask via OnFilterChange. Directories are always shown regardless of the mask. }
  FilterCombo.Filter :=
    rsFilterAll + '|*.*|' +
    rsFilterCode + '|*.pas;*.lpr;*.inc|' +
    rsFilterDoc + '|*.md;*.txt';
  FilterCombo.FilterIndex := 1;

  Tree1.PopulateRoots;

  { Start in the user's home: a normal (non-hidden) path the tree can reveal with
    ShowHidden off. Loading it fires List1.OnDirectoryChange, which reveals it everywhere. }
  startDir := ExcludeTrailingPathDelimiter(GetUserDir);
  if not DirectoryExists(startDir) then
    startDir := ExtractFileDrive(ExpandFileName(ParamStr(0))) + PathDelim;
  NavigateTo(startDir);

  ApplyChromeTheme(TyDefaultController);
end;

{ ---------------------------------------------------------------------------
  Navigation + four-way sync
  --------------------------------------------------------------------------- }

{ Display sync only -- update the path label + the look-in field. Setting LookIn.Directory
  never fires OnSelectPath, so this is safe to call outside the FSyncing guard. }
procedure TMainForm.ShowCurrent(const APath: string);
begin
  LblStatus.Caption := Format(rsCurDirFmt, [APath]);
  LookIn.Directory := APath;
end;

{ The two "what is picked right now" queries a file dialog binds to: SelectedFile is the
  FOCUSED entry's full path ('' when nothing is focused, e.g. straight after entering a
  directory), SelCount is the size of the whole Ctrl/Shift-built selection. }
procedure TMainForm.ShowSelection;
var
  cur: string;
begin
  cur := List1.SelectedFile;
  if cur = '' then
    LblSelection.Caption := rsSelNone
  else
    LblSelection.Caption := Format(rsSelFmt, [ExtractFileName(cur), List1.SelCount]);
end;

{ Drive the list; its OnDirectoryChange then reveals the path in the tree + look-in. }
procedure TMainForm.NavigateTo(const APath: string);
begin
  List1.LoadDirectory(APath);
end;

procedure TMainForm.Tree1PathChange(Sender: TObject);
begin
  ShowCurrent(Tree1.SelectedPath);
  if FSyncing then Exit;
  FSyncing := True;
  try
    List1.LoadDirectory(Tree1.SelectedPath);   { fires List1.OnDirectoryChange, guarded }
  finally
    FSyncing := False;
  end;
end;

procedure TMainForm.List1DirectoryChange(Sender: TObject);
begin
  ShowCurrent(List1.Directory);
  { LoadDirectory deliberately drops focus + selection, and that reset does not route
    through OnSelectItem -- so refresh the read-out here or it would show a stale name. }
  ShowSelection;
  if FSyncing then Exit;
  FSyncing := True;
  try
    Tree1.SelectPath(List1.Directory);   { reveal in the tree; fires Tree1.OnPathChange, guarded }
  finally
    FSyncing := False;
  end;
end;

procedure TMainForm.LookInSelectPath(Sender: TObject);
begin
  { The user picked an ancestor / drive in the look-in combo. Navigate there; the resulting
    List1.OnDirectoryChange sets LookIn.Directory back (same path -> early-exit) and reveals
    the tree. }
  NavigateTo(LookIn.SelectedPath);
end;

procedure TMainForm.FilterComboFilterChange(Sender: TObject);
begin
  List1.Mask := FilterCombo.Mask;   { directories still show; only files are filtered }
end;

procedure TMainForm.List1FileActivate(Sender: TObject; AIndex: Integer);
begin
  { Only files reach here -- a folder double-click navigates instead (handled by the control). }
  LblStatus.Caption := Format(rsOpenFmt, [List1.FileAt(AIndex)]);
end;

procedure TMainForm.List1SelectItem(Sender: TObject; AIndex: Integer);
begin
  { Fires on every focus move -- click, Ctrl/Shift-click, arrow key, type-ahead. }
  ShowSelection;
end;

procedure TMainForm.BtnUpClick(Sender: TObject);
var
  parentDir: string;
begin
  parentDir := TyFsParent(List1.Directory);
  if (parentDir <> '') and (parentDir <> List1.Directory) then
    NavigateTo(parentDir);
end;

{ ---------------------------------------------------------------------------
  Options
  --------------------------------------------------------------------------- }

procedure TMainForm.ChkHiddenChange(Sender: TObject);
begin
  { The list re-reads the current directory in place. The tree is flag-only -- the new
    setting applies on the next expand -- so re-seed its roots for an immediate refresh. }
  List1.ShowHidden := ChkHidden.Checked;
  Tree1.ShowHidden := ChkHidden.Checked;
  Tree1.PopulateRoots;
  Tree1.SelectPath(List1.Directory);
end;

procedure TMainForm.ChkGroupChange(Sender: TObject);
begin
  List1.GroupByKind := ChkGroup.Checked;
end;

procedure TMainForm.ChkFoldersFirstChange(Sender: TObject);
begin
  { On (the default), folders lead in BOTH directions -- click the Name header twice and
    they stay on top. Off, they sort as plain names and fall to the bottom descending. }
  List1.FoldersFirst := ChkFoldersFirst.Checked;
end;

procedure TMainForm.ChkMultiChange(Sender: TObject);
begin
  { Collapsing to single-select keeps the focused row and drops the rest. }
  List1.MultiSelect := ChkMulti.Checked;
  ShowSelection;
end;

procedure TMainForm.ViewComboChange(Sender: TObject);
begin
  { Only lvsReport shows the column header (and therefore the click-to-sort seam); the flow
    modes lay the same entries out as icon cells using the very same glyph list. }
  case ViewCombo.ItemIndex of
    1: List1.ViewStyle := lvsList;
    2: List1.ViewStyle := lvsSmallIcon;
    3: List1.ViewStyle := lvsIcon;
    4: List1.ViewStyle := lvsTile;
  else
    List1.ViewStyle := lvsReport;
  end;
end;

procedure TMainForm.BtnRefreshClick(Sender: TObject);
begin
  { Re-reads the current directory in place and KEEPS the selection -- the F5 of a file
    browser. LoadDirectory(same path) would clear focus + selection instead. }
  List1.UpdateView;   { was Refresh, which now means 'repaint' as it does everywhere else }
  ShowSelection;
end;

procedure TMainForm.ThemeComboChange(Sender: TObject);
begin
  if ThemeCombo.ItemIndex < 0 then Exit;
  TyDefaultController.ThemeName := ThemeCombo.Items[ThemeCombo.ItemIndex];
  ApplyChromeTheme(TyDefaultController);   // re-theme the shell on every skin change
end;

procedure TMainForm.DarkSwitchChange(Sender: TObject);
begin
  // Flip the light/dark @mode axis (independent of which theme ThemeCombo picked).
  if DarkSwitch.Checked then
    TyDefaultController.Mode := 'dark'
  else
    TyDefaultController.Mode := 'light';
  ApplyChromeTheme(TyDefaultController);
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  Watch.Active := False;
  if FWatchDir = '' then Exit;
  DeleteFile(SamplePath(SampleName));
  DeleteFile(SamplePath(RenamedSampleName));
  RemoveDir(FWatchDir);
end;

procedure TMainForm.ChkAutoChange(Sender: TObject);
begin
  Tree1.AutoRefresh := ChkAuto.Checked;
  List1.AutoRefresh := ChkAuto.Checked;
end;

{ Only the folder created by this example is writable from the notification
  page. Browsing to another directory never changes the sample paths. }
function TMainForm.SamplePath(const AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(FWatchDir) + AName;
end;

procedure TMainForm.WatchStartClick(Sender: TObject);
var
  id: TGUID;
  folder: string;
begin
  if FWatchDir = '' then
  begin
    if CreateGUID(id) <> 0 then
    begin
      WatchStatus.Caption := rsWatchDirError;
      Exit;
    end;
    folder := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tycontrols-watch-' + GUIDToString(id);
    if not CreateDir(folder) then
    begin
      WatchStatus.Caption := rsWatchDirError;
      Exit;
    end;
    FWatchDir := folder;
  end;
  Watch.Root := FWatchDir;
  Watch.Active := True;
  if Watch.Watching then
  begin
    WatchStatus.Caption := Format(rsWatching, [FWatchDir]);
    WatchStart.Enabled := False;
    WatchCreate.Enabled := True;
    WatchRename.Enabled := True;
    WatchRemove.Enabled := True;
  end
  else
    WatchStatus.Caption := rsWatchUnsupported;
end;

procedure TMainForm.WatchCreateClick(Sender: TObject);
var
  stream: TFileStream;
begin
  if FWatchDir = '' then Exit;
  if FileExists(SamplePath(SampleName)) or FileExists(SamplePath(RenamedSampleName)) then
  begin
    WatchLog.Lines.Add(rsSamplePresent);
    Exit;
  end;
  try
    stream := TFileStream.Create(SamplePath(SampleName), fmCreate);
    stream.Free;
  except
    on E: Exception do WatchLog.Lines.Add(Format(rsWatchCreateError, [E.Message]));
  end;
end;

procedure TMainForm.WatchRenameClick(Sender: TObject);
begin
  if FWatchDir = '' then Exit;
  if FileExists(SamplePath(RenamedSampleName)) or
    not RenameFile(SamplePath(SampleName), SamplePath(RenamedSampleName)) then
    WatchLog.Lines.Add(rsWatchRenameError);
end;

procedure TMainForm.WatchRemoveClick(Sender: TObject);
begin
  if FWatchDir = '' then Exit;
  if not DeleteFile(SamplePath(RenamedSampleName)) and not DeleteFile(SamplePath(SampleName)) then
    WatchLog.Lines.Add(rsWatchRemoveError);
end;

procedure TMainForm.WatchChange(Sender: TObject; const AChanges: TTyShellChanges);
var
  entry: TTyShellChange;
  leaf: string;
begin
  for entry in AChanges do
  begin
    leaf := ExtractFileName(entry.Path);
    case entry.Kind of
      sckAdded: WatchLog.Lines.Add(Format(rsAdded, [leaf]));
      sckRemoved: WatchLog.Lines.Add(Format(rsRemoved, [leaf]));
      sckModified: WatchLog.Lines.Add(Format(rsUpdated, [leaf]));
      sckRenamed: WatchLog.Lines.Add(Format(rsRenamed, [ExtractFileName(entry.OldPath), leaf]));
      sckChanged: WatchLog.Lines.Add(rsFolderChanged);
    end;
  end;
end;

end.
