unit test.shell.notifier;
{ #448 -- TTyShellChangeNotifier and the shell views' AutoRefresh.

  Real files in a process-unique temp folder, a real watcher thread, and real waiting: each
  test changes the folder, then pumps the main thread (CheckSynchronize) until what it waits
  for has arrived or a timeout of a few seconds has passed. The waits end as soon as the
  answer is in, so a passing run is quick; a failing one says what never came.

  The backend that runs here is Windows' (ReadDirectoryChangesW); the Linux and BSD ones are
  compiled for their targets only. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Controls, Forms,
  LazFileUtils, FileUtil,
  fpcunit, testregistry,
  tyControls.FileSystem, tyControls.TreeView, tyControls.ShellChangeNotifier,
  tyControls.ShellListView, tyControls.ShellTreeView;

type
  TVclNotifierTestBase = class(TTestCase)
  protected
    FRoot: string;
    function P(const AName: string): string;
    procedure Touch(const AName: string);
    { Pump the main thread until ACount deliveries have come or AMs passed. }
    procedure Pump(AMs: Integer);
    procedure SetUp; override;
    procedure TearDown; override;
  end;

  TVclShellNotifierTest = class(TVclNotifierTestBase)
  private
    FN: TTyShellChangeNotifier;
    FCalls: Integer;
    FAll: TTyShellChanges;
    FOffMain: Boolean;
    procedure Changed(Sender: TObject; const AChanges: TTyShellChanges);
    function Seen(AKind: TTyShellChangeKind; const APath: string;
      const AOld: string = ''): Boolean;
    function WaitSeen(AKind: TTyShellChangeKind; const APath: string;
      const AOld: string = ''; AMs: Integer = 5000): Boolean;
    procedure Start(ASubTree: Boolean = False);
  protected
    procedure TearDown; override;
  published
    procedure TestAFileMadeIsAddedWithItsPath;
    procedure TestARenameIsOneRenamedChange;
    procedure TestADeleteIsRemoved;
    procedure TestAWriteIsModifiedWhenAskedFor;
    procedure TestABurstComesInFewCalls;
    procedure TestChangesArriveOnTheMainThread;
    procedure TestInactiveWatchesNothing;
    procedure TestNoFolderNoWatch;
    procedure TestTheSubTreeOnlyWhenAsked;
    procedure TestFoldersOnlyWhenOnlyFoldersAreAsked;
    procedure TestAChangeOfRootWatchesTheNewFolder;
    procedure TestRepeatsInABatchAreOne;
    procedure TestNothingIsDeliveredWhileItIsFreed;
    procedure TestARootChangeDeliversNothingOfTheOldRoot;
  end;

  TVclShellAutoRefreshTest = class(TVclNotifierTestBase)
  private
    function ListHas(AList: TTyShellListView; const AName: string): Boolean;
    function ChildNamed(ATree: TTyShellTreeView; AParent: PTyTreeNode;
      const AName: string): PTyTreeNode;
  published
    procedure TestOffByDefault;
    procedure TestTheListShowsAFileMadeOnDisk;
    procedure TestTheListKeepsTheSelectedFile;
    procedure TestTheListKeepsItsScrollPosition;
    procedure TestTheListWatchesTheFolderItIsIn;
    procedure TestTheTreeShowsAFolderMadeOnDisk;
    procedure TestTheTreeWatchesTheSelectedFolder;
    procedure TestTheTreeKeepsItsExpansion;
    procedure TestAnEmptyFolderGetsItsArrow;
    procedure TestTheTreeKeepsItsScrollPosition;
  end;

implementation

type
  TListCrack = class(TTyShellListView);

{ TVclNotifierTestBase }

function TVclNotifierTestBase.P(const AName: string): string;
begin
  Result := AppendPathDelim(FRoot) + AName;
end;

procedure TVclNotifierTestBase.Touch(const AName: string);
var
  fs: TFileStream;
begin
  fs := TFileStream.Create(P(AName), fmCreate);
  fs.Free;
end;

procedure TVclNotifierTestBase.Pump(AMs: Integer);
var
  stop: QWord;
begin
  stop := GetTickCount64 + QWord(AMs);
  repeat
    CheckSynchronize(10);
  until GetTickCount64 >= stop;
end;

procedure TVclNotifierTestBase.SetUp;
begin
  FRoot := ChompPathDelim(AppendPathDelim(GetTempDir) + 'tyvclnotify_' + ClassName + '_' +
    IntToStr(GetProcessID));
  if DirectoryExistsUTF8(FRoot) then DeleteDirectory(FRoot, False);
  ForceDirectoriesUTF8(FRoot);
end;

procedure TVclNotifierTestBase.TearDown;
begin
  if (FRoot <> '') and DirectoryExistsUTF8(FRoot) then DeleteDirectory(FRoot, False);
end;

{ TVclShellNotifierTest }

procedure TVclShellNotifierTest.Changed(Sender: TObject; const AChanges: TTyShellChanges);
var
  i, n: Integer;
begin
  if GetCurrentThreadId <> MainThreadID then FOffMain := True;
  Inc(FCalls);
  n := Length(FAll);
  SetLength(FAll, n + Length(AChanges));
  for i := 0 to High(AChanges) do FAll[n + i] := AChanges[i];
end;

function TVclShellNotifierTest.Seen(AKind: TTyShellChangeKind; const APath: string;
  const AOld: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(FAll) do
    if (FAll[i].Kind = AKind) and SameFileName(FAll[i].Path, APath)
       and ((AOld = '') or SameFileName(FAll[i].OldPath, AOld)) then Exit(True);
  Result := False;
end;

function TVclShellNotifierTest.WaitSeen(AKind: TTyShellChangeKind; const APath: string;
  const AOld: string; AMs: Integer): Boolean;
var
  stop: QWord;
begin
  stop := GetTickCount64 + QWord(AMs);
  repeat
    CheckSynchronize(10);
    if Seen(AKind, APath, AOld) then Exit(True);
  until GetTickCount64 >= stop;
  Result := False;
end;

procedure TVclShellNotifierTest.Start(ASubTree: Boolean);
begin
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Active := False;
  FN.Latency := 50;
  FN.WatchSubTree := ASubTree;
  FN.OnChange := @Changed;
  FN.Root := FRoot;
  FN.Active := True;
  AssertTrue('setup: watching', FN.Watching);
end;

procedure TVclShellNotifierTest.TearDown;
begin
  FreeAndNil(FN);
  FAll := nil;
  FCalls := 0;
  FOffMain := False;
  inherited TearDown;
end;

procedure TVclShellNotifierTest.TestAFileMadeIsAddedWithItsPath;
begin
  Start;
  Touch('made.txt');
  AssertTrue('the new file is reported as added', WaitSeen(sckAdded, P('made.txt')));
end;

procedure TVclShellNotifierTest.TestARenameIsOneRenamedChange;
begin
  Touch('before.txt');
  Start;
  AssertTrue('setup: renamed', RenameFileUTF8(P('before.txt'), P('after.txt')));
  AssertTrue('one rename, from the old name to the new',
    WaitSeen(sckRenamed, P('after.txt'), P('before.txt')));
  AssertFalse('not an add', Seen(sckAdded, P('after.txt')));
end;

procedure TVclShellNotifierTest.TestADeleteIsRemoved;
begin
  Touch('doomed.txt');
  Start;
  AssertTrue('setup: deleted', DeleteFileUTF8(P('doomed.txt')));
  AssertTrue('the file is reported as removed', WaitSeen(sckRemoved, P('doomed.txt')));
end;

procedure TVclShellNotifierTest.TestAWriteIsModifiedWhenAskedFor;
var
  fs: TFileStream;
  b: Byte;
begin
  Touch('data.bin');
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Active := False;
  FN.Latency := 50;
  FN.NotifyFilters := [nfSizeChange, nfWriteChange];
  FN.OnChange := @Changed;
  FN.Root := FRoot;
  FN.Active := True;
  AssertTrue('setup: watching', FN.Watching);
  fs := TFileStream.Create(P('data.bin'), fmOpenWrite);
  try
    b := 7;
    fs.WriteBuffer(b, 1);
  finally
    fs.Free;
  end;
  AssertTrue('the write is reported as modified', WaitSeen(sckModified, P('data.bin')));
end;

procedure TVclShellNotifierTest.TestABurstComesInFewCalls;
var
  i: Integer;
begin
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Active := False;
  FN.Latency := 400;
  FN.WatchSubTree := False;
  FN.OnChange := @Changed;
  FN.Root := FRoot;
  FN.Active := True;
  { Twenty files, one every 10 ms, the main thread pumping all the while: without the
    gathering each would be a call of its own. }
  for i := 1 to 20 do
  begin
    Touch(Format('burst%.2d.txt', [i]));
    Pump(10);
  end;
  AssertTrue('the last one arrives', WaitSeen(sckAdded, P('burst20.txt')));
  Pump(500);
  AssertTrue(Format('a burst of twenty is a few calls, not %d', [FCalls]), FCalls <= 3);
  AssertTrue('and none is lost', Seen(sckAdded, P('burst01.txt')) and Seen(sckAdded, P('burst10.txt')));
end;

procedure TVclShellNotifierTest.TestChangesArriveOnTheMainThread;
begin
  Start;
  Touch('thread.txt');
  AssertTrue('arrived', WaitSeen(sckAdded, P('thread.txt')));
  AssertFalse('OnChange runs on the main thread', FOffMain);
end;

procedure TVclShellNotifierTest.TestInactiveWatchesNothing;
begin
  FN := TTyShellChangeNotifier.Create(nil);
  FN.OnChange := @Changed;
  FN.Root := FRoot;
  AssertTrue('Active by default: watching', FN.Watching);
  FN.Active := False;
  AssertFalse('inactive: not watching', FN.Watching);
  Touch('quiet.txt');
  Pump(400);
  AssertEquals('nothing reported', 0, FCalls);
end;

procedure TVclShellNotifierTest.TestNoFolderNoWatch;
begin
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Root := P('no-such-folder');
  AssertFalse('a path that is no folder is not watched', FN.Watching);
  FN.Root := '';
  AssertFalse('no root, no watch', FN.Watching);
  FN.Root := FRoot;
  AssertTrue('a folder is', FN.Watching);
end;

procedure TVclShellNotifierTest.TestTheSubTreeOnlyWhenAsked;
begin
  ForceDirectoriesUTF8(P('sub'));
  Start(False);
  Touch('sub' + PathDelim + 'deep.txt');
  Touch('top.txt');
  AssertTrue('setup: the top one arrives', WaitSeen(sckAdded, P('top.txt')));
  Pump(200);
  AssertFalse('WatchSubTree off: nothing from below', Seen(sckAdded, P('sub' + PathDelim + 'deep.txt')));
  FreeAndNil(FN);
  FAll := nil;
  Start(True);
  Touch('sub' + PathDelim + 'deeper.txt');
  AssertTrue('WatchSubTree on: the folder below too',
    WaitSeen(sckAdded, P('sub' + PathDelim + 'deeper.txt')));
end;

procedure TVclShellNotifierTest.TestFoldersOnlyWhenOnlyFoldersAreAsked;
begin
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Active := False;
  FN.Latency := 50;
  FN.NotifyFilters := [nfDirNameChange];
  FN.OnChange := @Changed;
  FN.Root := FRoot;
  FN.Active := True;
  Touch('file.txt');
  ForceDirectoriesUTF8(P('folder'));
  AssertTrue('the folder is reported', WaitSeen(sckAdded, P('folder')));
  Pump(200);
  AssertFalse('the file is not', Seen(sckAdded, P('file.txt')));
end;

procedure TVclShellNotifierTest.TestAChangeOfRootWatchesTheNewFolder;
begin
  ForceDirectoriesUTF8(P('one'));
  ForceDirectoriesUTF8(P('two'));
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Latency := 50;
  FN.WatchSubTree := False;
  FN.OnChange := @Changed;
  FN.Root := P('one');
  FN.Root := P('two');
  Touch('one' + PathDelim + 'a.txt');
  Touch('two' + PathDelim + 'b.txt');
  AssertTrue('the new root is watched', WaitSeen(sckAdded, P('two' + PathDelim + 'b.txt')));
  Pump(200);
  AssertFalse('the old one is not', Seen(sckAdded, P('one' + PathDelim + 'a.txt')));
end;

procedure TVclShellNotifierTest.TestRepeatsInABatchAreOne;
var
  fs: TFileStream;
  i, n: Integer;
  b: Byte;
begin
  Touch('busy.bin');
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Active := False;
  { Long, so a loaded machine still writes five times inside one batch. }
  FN.Latency := 3000;
  FN.NotifyFilters := [nfSizeChange, nfWriteChange];
  FN.OnChange := @Changed;
  FN.Root := FRoot;
  FN.Active := True;
  for i := 1 to 5 do   { five writes, well inside one Latency }
  begin
    fs := TFileStream.Create(P('busy.bin'), fmOpenWrite);
    try
      fs.Seek(0, soEnd);
      b := i;
      fs.WriteBuffer(b, 1);
    finally
      fs.Free;
    end;
  end;
  AssertTrue('arrived', WaitSeen(sckModified, P('busy.bin'), '', 10000));
  Pump(600);
  n := 0;
  for i := 0 to High(FAll) do
    if (FAll[i].Kind = sckModified) and SameFileName(FAll[i].Path, P('busy.bin')) then Inc(n);
  AssertEquals('one batch, one change for the file', 1, n);
end;

{ Review p1: a change the worker has queued must not reach OnChange from inside Free --
  TThread.WaitFor runs queued calls while it waits, on Windows. Three rounds: the window is
  narrow, and one round missed it now and then. }
procedure TVclShellNotifierTest.TestNothingIsDeliveredWhileItIsFreed;
var
  round: Integer;
begin
  for round := 1 to 3 do
  begin
    FCalls := 0;
    FN := TTyShellChangeNotifier.Create(nil);
    FN.Active := False;
    FN.Latency := 0;
    FN.OnChange := @Changed;
    FN.Root := FRoot;
    FN.Active := True;
    AssertTrue('setup: watching', FN.Watching);
    Touch(Format('free%d.txt', [round]));
    Sleep(400);   { the worker has seen it and queued it; the main thread does not pump }
    FreeAndNil(FN);
    AssertEquals(Format('round %d: nothing delivered from inside Free', [round]), 0, FCalls);
  end;
  Pump(200);
  AssertEquals('nor after', 0, FCalls);
end;

procedure TVclShellNotifierTest.TestARootChangeDeliversNothingOfTheOldRoot;
begin
  ForceDirectoriesUTF8(P('other'));
  FN := TTyShellChangeNotifier.Create(nil);
  FN.Active := False;
  FN.Latency := 0;
  FN.WatchSubTree := False;
  FN.OnChange := @Changed;
  FN.Root := FRoot;
  FN.Active := True;
  Touch('old.txt');
  Sleep(400);
  FN.Root := P('other');
  AssertEquals('nothing from inside the Root write', 0, FCalls);
  Pump(300);
  AssertFalse('the old root''s change is dropped', Seen(sckAdded, P('old.txt')));
  Touch('other' + PathDelim + 'new.txt');
  AssertTrue('the new root is watched', WaitSeen(sckAdded, P('other' + PathDelim + 'new.txt')));
end;

{ TVclShellAutoRefreshTest }

function TVclShellAutoRefreshTest.ListHas(AList: TTyShellListView; const AName: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(AList.Entries) do
    if AList.Entries[i].Name = AName then Exit(True);
  Result := False;
end;

function TVclShellAutoRefreshTest.ChildNamed(ATree: TTyShellTreeView; AParent: PTyTreeNode;
  const AName: string): PTyTreeNode;
begin
  Result := ATree.GetFirstChild(AParent);
  while Result <> nil do
  begin
    if ExtractFileName(ChompPathDelim(ATree.GetPathFromNode(Result))) = AName then Exit;
    Result := ATree.GetNextSibling(Result);
  end;
end;

procedure TVclShellAutoRefreshTest.TestOffByDefault;
var
  l: TTyShellListView;
  t: TTyShellTreeView;
begin
  l := TTyShellListView.Create(nil);
  t := TTyShellTreeView.Create(nil);
  try
    l.Directory := FRoot;
    t.Root := FRoot;
    AssertFalse('list', l.AutoRefresh);
    AssertNull('list: no watcher', l.ChangeNotifier);
    AssertFalse('tree', t.AutoRefresh);
    AssertNull('tree: no watcher', t.ChangeNotifier);
  finally
    t.Free;
    l.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestTheListShowsAFileMadeOnDisk;
var
  l: TTyShellListView;
  stop: QWord;
begin
  l := TTyShellListView.Create(nil);
  try
    l.AutoRefresh := True;
    l.Directory := FRoot;
    AssertTrue('setup: watching', (l.ChangeNotifier <> nil) and l.ChangeNotifier.Watching);
    Touch('fresh.txt');
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10) until ListHas(l, 'fresh.txt') or (GetTickCount64 > stop);
    AssertTrue('the list shows it without being asked', ListHas(l, 'fresh.txt'));
    DeleteFileUTF8(P('fresh.txt'));
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10) until not ListHas(l, 'fresh.txt') or (GetTickCount64 > stop);
    AssertFalse('and lets it go', ListHas(l, 'fresh.txt'));
  finally
    l.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestTheListKeepsTheSelectedFile;
var
  l: TTyShellListView;
  stop: QWord;
begin
  Touch('keep.txt');
  l := TTyShellListView.Create(nil);
  try
    l.AutoRefresh := True;
    l.Directory := FRoot;
    l.ItemIndex := 0;
    AssertEquals('setup', P('keep.txt'), l.SelectedFile);
    Touch('aaa.txt');   { sorts above it }
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10) until ListHas(l, 'aaa.txt') or (GetTickCount64 > stop);
    AssertTrue('refreshed', ListHas(l, 'aaa.txt'));
    AssertEquals('still on the same file', P('keep.txt'), l.SelectedFile);
  finally
    l.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestTheListKeepsItsScrollPosition;
var
  l: TListCrack;
  i, pos: Integer;
  stop: QWord;
begin
  for i := 0 to 79 do Touch(Format('f%.2d.txt', [i]));
  l := TListCrack.Create(nil);
  try
    l.Font.PixelsPerInch := 96;
    l.SetBounds(0, 0, 400, 200);
    l.AutoRefresh := True;
    l.Directory := FRoot;
    l.UpdateScrollBars;
    AssertTrue('setup: the rows scroll', l.VScrollBar.Visible);
    l.ItemIndex := 0;   { the selection at the top ... }
    l.VScrollBar.Position := l.VScrollBar.Max div 2;   { ... and the view half way down }
    pos := l.VScrollBar.Position;
    AssertTrue('setup: scrolled', pos > 0);
    Touch('zz-new.txt');
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10) until ListHas(l, 'zz-new.txt') or (GetTickCount64 > stop);
    AssertTrue('refreshed', ListHas(l, 'zz-new.txt'));
    AssertEquals('the view stayed where it was', pos, l.VScrollBar.Position);
    AssertEquals('on the same file', P('f00.txt'), l.SelectedFile);
  finally
    l.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestTheListWatchesTheFolderItIsIn;
var
  l: TTyShellListView;
begin
  ForceDirectoriesUTF8(P('inner'));
  l := TTyShellListView.Create(nil);
  try
    l.AutoRefresh := True;
    l.Directory := FRoot;
    AssertTrue('watches its folder', SameFileName(FRoot, l.ChangeNotifier.Root));
    l.Directory := P('inner');
    AssertTrue('and follows it', SameFileName(P('inner'), l.ChangeNotifier.Root));
    l.AutoRefresh := False;
    AssertNull('off: no watcher', l.ChangeNotifier);
  finally
    l.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestTheTreeShowsAFolderMadeOnDisk;
var
  t: TTyShellTreeView;
  stop: QWord;
begin
  ForceDirectoriesUTF8(P('old'));   { so the root has an arrow to open }
  t := TTyShellTreeView.Create(nil);
  try
    t.AutoRefresh := True;
    t.Root := FRoot;
    t.SelectPath(FRoot);
    t.Expanded[t.GetFirst] := True;
    AssertTrue('setup: watching', (t.ChangeNotifier <> nil) and t.ChangeNotifier.Watching);
    ForceDirectoriesUTF8(P('born'));
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10)
    until (ChildNamed(t, t.GetFirst, 'born') <> nil) or (GetTickCount64 > stop);
    AssertNotNull('the new folder is in the tree', ChildNamed(t, t.GetFirst, 'born'));
    RemoveDirUTF8(P('born'));
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10)
    until (ChildNamed(t, t.GetFirst, 'born') = nil) or (GetTickCount64 > stop);
    AssertNull('and gone again', ChildNamed(t, t.GetFirst, 'born'));
  finally
    t.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestTheTreeWatchesTheSelectedFolder;
var
  t: TTyShellTreeView;
begin
  ForceDirectoriesUTF8(P('a'));
  t := TTyShellTreeView.Create(nil);
  try
    t.AutoRefresh := True;
    t.Root := FRoot;
    AssertTrue('nothing selected: the scoped root', SameFileName(FRoot, t.ChangeNotifier.Root));
    AssertTrue('setup', t.SelectPath(P('a')));
    AssertTrue('the selected folder', SameFileName(P('a'), t.ChangeNotifier.Root));
    AssertFalse('not below it', t.ChangeNotifier.WatchSubTree);
    AssertTrue('folders only while the tree shows no files',
      t.ChangeNotifier.NotifyFilters = [nfDirNameChange]);
    t.ObjectTypes := [fotFolders, fotFiles];
    AssertTrue('files too once it does', nfFileNameChange in t.ChangeNotifier.NotifyFilters);
  finally
    t.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestTheTreeKeepsItsExpansion;
var
  t: TTyShellTreeView;
  a: PTyTreeNode;
  stop: QWord;
begin
  ForceDirectoriesUTF8(P('a' + PathDelim + 'b'));
  t := TTyShellTreeView.Create(nil);
  try
    t.AutoRefresh := True;
    t.Root := FRoot;
    AssertTrue('setup', t.SelectPath(P('a' + PathDelim + 'b')));
    t.SelectPath(FRoot);   { watch the root, with a/ open below it }
    ForceDirectoriesUTF8(P('c'));
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10)
    until (ChildNamed(t, t.GetFirst, 'c') <> nil) or (GetTickCount64 > stop);
    AssertNotNull('refreshed', ChildNamed(t, t.GetFirst, 'c'));
    a := ChildNamed(t, t.GetFirst, 'a');
    AssertNotNull('a is there', a);
    AssertTrue('and still open', t.Expanded[a]);
    AssertEquals('the selection kept', FRoot, t.SelectedPath);
  finally
    t.Free;
  end;
end;

procedure TVclShellAutoRefreshTest.TestAnEmptyFolderGetsItsArrow;
var
  t: TTyShellTreeView;
  stop: QWord;
begin
  t := TTyShellTreeView.Create(nil);
  try
    t.AutoRefresh := True;
    t.Root := FRoot;
    t.SelectPath(FRoot);
    AssertFalse('setup: an empty folder has no arrow', nsHasChildren in t.GetFirst^.States);
    ForceDirectoriesUTF8(P('first'));
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10)
    until (nsHasChildren in t.GetFirst^.States) or (GetTickCount64 > stop);
    AssertTrue('its first folder gives it one', nsHasChildren in t.GetFirst^.States);
    RemoveDirUTF8(P('first'));
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10)
    until not (nsHasChildren in t.GetFirst^.States) or (GetTickCount64 > stop);
    AssertFalse('and its last one takes it away', nsHasChildren in t.GetFirst^.States);
  finally
    t.Free;
  end;
end;

{ The refresh reads the folder again and selects it again -- which scrolls a selection that
  is out of view back into it. The rows the user was looking at stay put. }
procedure TVclShellAutoRefreshTest.TestTheTreeKeepsItsScrollPosition;
var
  f: TForm;
  t: TTyShellTreeView;
  i, top: Integer;
  stop: QWord;
begin
  for i := 0 to 59 do ForceDirectoriesUTF8(P(Format('d%.2d', [i])));
  f := TForm.CreateNew(nil);
  try
    t := TTyShellTreeView.Create(f);
    t.Parent := f;
    t.Font.PixelsPerInch := 96;
    t.SetBounds(0, 0, 300, 200);
    t.AutoRefresh := True;
    t.Root := FRoot;
    t.SelectPath(FRoot);   { the root selected, at the top ... }
    t.Expanded[t.GetFirst] := True;
    t.ScrolledTop := 400;  { ... and the view well below it }
    top := t.ScrolledTop;
    AssertTrue('setup: scrolled', top > 0);
    ForceDirectoriesUTF8(P('zz-new'));
    stop := GetTickCount64 + 5000;
    repeat CheckSynchronize(10)
    until (ChildNamed(t, t.GetFirst, 'zz-new') <> nil) or (GetTickCount64 > stop);
    AssertNotNull('refreshed', ChildNamed(t, t.GetFirst, 'zz-new'));
    AssertEquals('the view stayed where it was', top, t.ScrolledTop);
  finally
    f.Free;
  end;
end;

initialization
  RegisterTest(TVclShellNotifierTest);
  RegisterTest(TVclShellAutoRefreshTest);
end.
