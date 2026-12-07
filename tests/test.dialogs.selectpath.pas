unit test.dialogs.selectpath;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Controls, fpcunit, testregistry,
  tyControls.Dialogs, tyControls.TreeView, tyControls.Dialogs.SelectPath;
type
  TSelectPathFsTest = class(TTestCase)
  private
    FRoot: string;
    procedure MakeTree;
    procedure KillTree;
  published
    procedure TestSubdirectoriesSortedFilesExcluded;
    procedure TestPathHasSubdir;
    { #341 }
    procedure TestPathHasSubdirCountsWhatIsListed;
  end;

  TSelectPathBuildTest = class(TTestCase)
  published
    procedure TestBuildRootedTreeHasButtons;
    procedure TestExpandPopulatesChildren;
    procedure TestCreateSubfolderShowsAndFocuses;
    procedure TestCreateSubfolderUnderCollapsedParent;
    procedure TestDirectoryPreselectsPath;
    { #179 }
    procedure TestOkNeedsAFolderThatIsThere;
    { #341 }
    procedure TestAFolderWithOnlyAHiddenSubfolderHasAnArrow;
  end;

  TProbeSelectPath = class(TTySelectPathForm)
  protected
    procedure ReportProblem(const AMsg: string); override;
  public
    Told: string;
  end;
implementation

{ A folder hidden the way the platform hides one: a dot name everywhere (FindFirst on Unix
  reports it as faHidden), and on Windows the hidden attribute as well. }
procedure MakeHidden(const APath: string);
begin
  ForceDirectories(APath);
  {$IFDEF MSWINDOWS}
  FileSetAttr(APath, faDirectory or faHidden);
  {$ENDIF}
end;

procedure DropHidden(const APath: string);
begin
  {$IFDEF MSWINDOWS}
  FileSetAttr(APath, faDirectory);
  {$ENDIF}
  RemoveDir(APath);
end;

procedure TSelectPathFsTest.MakeTree;
begin
  FRoot := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_' + IntToStr(PtrUInt(Self));
  ForceDirectories(FRoot + PathDelim + 'beta');
  ForceDirectories(FRoot + PathDelim + 'alpha' + PathDelim + 'child');
  with TStringList.Create do try Add('x'); SaveToFile(FRoot + PathDelim + 'note.txt'); finally Free; end;
end;

procedure TSelectPathFsTest.KillTree;
begin
  RemoveDir(FRoot + PathDelim + 'alpha' + PathDelim + 'child');
  RemoveDir(FRoot + PathDelim + 'alpha');
  RemoveDir(FRoot + PathDelim + 'beta');
  DeleteFile(FRoot + PathDelim + 'note.txt');
  RemoveDir(FRoot);
end;

procedure TSelectPathFsTest.TestSubdirectoriesSortedFilesExcluded;
var a: TStringArray;
begin
  MakeTree;
  try
    a := TySubdirectories(FRoot);
    AssertEquals('two subdirs', 2, Length(a));
    AssertEquals('sorted 0', 'alpha', a[0]);
    AssertEquals('sorted 1', 'beta', a[1]);   // file 'note.txt' excluded
  finally KillTree; end;
end;

procedure TSelectPathFsTest.TestPathHasSubdir;
begin
  MakeTree;
  try
    AssertTrue('root has subdir', TyPathHasSubdir(FRoot));
    AssertTrue('alpha has child', TyPathHasSubdir(FRoot + PathDelim + 'alpha'));
    AssertFalse('beta empty', TyPathHasSubdir(FRoot + PathDelim + 'beta'));
  finally KillTree; end;
end;

{ #341: the probe the expand arrow is stamped from says what the listing says. The listing keeps
  hidden folders, so a folder whose only subfolder is hidden has one to show -- the probe asked
  FindFirst for faDirectory only, which leaves hidden entries out, and said it had none. }
procedure TSelectPathFsTest.TestPathHasSubdirCountsWhatIsListed;
var only: string;
begin
  MakeTree;
  only := FRoot + PathDelim + 'beta' + PathDelim + '.only';
  MakeHidden(only);
  try
    AssertEquals('setup: the listing of beta keeps its hidden subfolder', 1,
      Length(TySubdirectories(FRoot + PathDelim + 'beta')));
    AssertTrue('beta, holding only a hidden folder, has a subfolder',
      TyPathHasSubdir(FRoot + PathDelim + 'beta'));
  finally
    DropHidden(only);
    KillTree;
  end;
end;

{ TSelectPathBuildTest }

procedure TSelectPathBuildTest.TestBuildRootedTreeHasButtons;
var d: TTySelectPathForm; root: string;
begin
  root := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_build';
  ForceDirectories(root + PathDelim + 'sub');
  try
    d := TyBuildSelectPathDialog('Choose folder', root);
    try
      AssertTrue('tree created', d.Tree <> nil);
      AssertTrue('resizable', d.Resizable);
      AssertTrue('at least 3 buttons (New Folder + OK + Cancel)', TyDialogButtonCount(d) >= 3);
    finally d.Free; end;
  finally RemoveDir(root + PathDelim + 'sub'); RemoveDir(root); end;
end;

{ Bonus: the lazy population actually works headlessly. The imperative
  OnExpanding+AddChild model expands via Expanded[node]:=True with no window
  handle (same idiom as the treeview drag tab). Build a single-root tree, expand
  the root, and assert the materialised children match TySubdirectories(root). }
procedure TSelectPathBuildTest.TestExpandPopulatesChildren;
var
  d: TTySelectPathForm; root: string;
  rootNode, child: PTyTreeNode;
  subs: TStringArray; n: Integer;
begin
  root := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_expand';
  ForceDirectories(root + PathDelim + 'alpha');
  ForceDirectories(root + PathDelim + 'beta');
  try
    d := TyBuildSelectPathDialog('Choose folder', root);
    try
      rootNode := d.Tree.GetFirst;                 // the single root node
      AssertTrue('root node exists', rootNode <> nil);
      d.Tree.Expanded[rootNode] := True;           // lazy-populate (headless)
      AssertTrue('root is expanded', d.Tree.Expanded[rootNode]);

      subs := TySubdirectories(root);
      AssertEquals('two subdirs on disk', 2, Length(subs));

      { count materialised children }
      n := 0;
      child := d.Tree.GetFirstChild(rootNode);
      while child <> nil do
      begin
        Inc(n);
        child := d.Tree.GetNextSibling(child);
      end;
      AssertEquals('child count matches subdirs', Length(subs), n);

      { first child renders the first subdir's name via the tree's OnGetText path }
      child := d.Tree.GetFirstChild(rootNode);
      AssertEquals('first child name', subs[0], d.NodeText(child));
    finally d.Free; end;
  finally
    RemoveDir(root + PathDelim + 'alpha');
    RemoveDir(root + PathDelim + 'beta');
    RemoveDir(root);
  end;
end;

{ The refresh gate: after CreateSubfolder the new folder must exist on disk AND
  appear as a materialised child of the parent (and be focused). This FAILS
  against the old collapse+SetChildCount(0)+InitNode+expand chain (which no-ops:
  SetChildCount clears nsHasChildren, InitNode early-exits on nsInitialized, so
  the expand bails and the child never appears) and PASSES with incremental add. }
procedure TSelectPathBuildTest.TestCreateSubfolderShowsAndFocuses;
var
  d: TTySelectPathForm; root: string;
  rootNode, child, newNode: PTyTreeNode;
  ok: Boolean;
begin
  root := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_mkdir';
  ForceDirectories(root + PathDelim + 'alpha');   // one pre-existing subdir
  try
    d := TyBuildSelectPathDialog('Choose folder', root);
    try
      rootNode := d.Tree.GetFirst;
      AssertTrue('root node exists', rootNode <> nil);
      d.Tree.Expanded[rootNode] := True;          // populate (root now has 'alpha')

      ok := d.CreateSubfolder(rootNode, 'newdir');
      AssertTrue('CreateSubfolder returned True', ok);
      AssertTrue('newdir exists on disk', DirectoryExists(root + PathDelim + 'newdir'));

      { a child node named 'newdir' is now present under the root }
      newNode := nil;
      child := d.Tree.GetFirstChild(rootNode);
      while child <> nil do
      begin
        if d.NodeText(child) = 'newdir' then begin newNode := child; Break; end;
        child := d.Tree.GetNextSibling(child);
      end;
      AssertTrue('newdir node present under root', newNode <> nil);
      AssertTrue('new folder is focused', d.Tree.FocusedNode = newNode);
    finally d.Free; end;
  finally
    RemoveDir(root + PathDelim + 'newdir');
    RemoveDir(root + PathDelim + 'alpha');
    RemoveDir(root);
  end;
end;

{ Covers the COLLAPSED / first-child branch of CreateSubfolder (the seed-dance):
  the parent 'outer' has NO subdirs yet (so nsHasChildren is false) and is
  materialised-but-collapsed. Creating its first child must clear + re-assert
  nsHasChildren and force a full populate so the new folder shows + is focused.
  Guards the trickiest refresh logic against future TreeView refactors. }
procedure TSelectPathBuildTest.TestCreateSubfolderUnderCollapsedParent;
var
  d: TTySelectPathForm; root, outer: string;
  rootNode, outerNode, child, newNode: PTyTreeNode;
  ok: Boolean; n: Integer;
begin
  root  := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_collapsed';
  outer := root + PathDelim + 'outer';
  ForceDirectories(outer);   // 'outer' exists but is EMPTY (no subdirs -> no nsHasChildren)
  try
    d := TyBuildSelectPathDialog('Choose folder', root);
    try
      rootNode := d.Tree.GetFirst;
      AssertTrue('root node exists', rootNode <> nil);
      d.Tree.Expanded[rootNode] := True;          // materialise 'outer' (but do NOT expand it)

      { locate the 'outer' child of root }
      outerNode := nil;
      child := d.Tree.GetFirstChild(rootNode);
      while child <> nil do
      begin
        if d.NodeText(child) = 'outer' then begin outerNode := child; Break; end;
        child := d.Tree.GetNextSibling(child);
      end;
      AssertTrue('outer node materialised under root', outerNode <> nil);
      AssertFalse('outer starts collapsed', d.Tree.Expanded[outerNode]);
      AssertEquals('outer has no children yet', 0, Integer(outerNode^.ChildCount));

      { first-child creation under the collapsed, childless 'outer' }
      ok := d.CreateSubfolder(outerNode, 'first');
      AssertTrue('CreateSubfolder returned True', ok);
      AssertTrue('outer/first exists on disk', DirectoryExists(outer + PathDelim + 'first'));

      { outer now reports exactly one child, named 'first' }
      n := 0; newNode := nil;
      child := d.Tree.GetFirstChild(outerNode);
      while child <> nil do
      begin
        Inc(n);
        if d.NodeText(child) = 'first' then newNode := child;
        child := d.Tree.GetNextSibling(child);
      end;
      AssertEquals('outer now has one child', 1, n);
      AssertTrue('first node present under outer', newNode <> nil);
      AssertTrue('new folder is focused', d.Tree.FocusedNode = newNode);
    finally d.Free; end;
  finally
    RemoveDir(outer + PathDelim + 'first');
    RemoveDir(outer);
    RemoveDir(root);
  end;
end;

{ Assigning Directory before ShowModal pre-selects a path: reveal (expand roots->leaf) + focus the
  node, so the dialog opens ON the current value instead of at the root. Reading it back gives the
  selection — the idiomatic in/out dialog property. }
procedure TSelectPathBuildTest.TestDirectoryPreselectsPath;
var
  d: TTySelectPathForm; root, target: string;
begin
  root   := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_initial';
  target := root + PathDelim + 'alpha' + PathDelim + 'child';
  ForceDirectories(target);
  try
    d := TyBuildSelectPathDialog('Choose folder', root);
    try
      d.Directory := target;   // in
      AssertTrue('a node is focused after Directory:=', d.Tree.FocusedNode <> nil);
      AssertEquals('the initial path is pre-selected',
        ExcludeTrailingPathDelimiter(target), ExcludeTrailingPathDelimiter(d.Directory));   // out
    finally d.Free; end;
  finally
    RemoveDir(target);
    RemoveDir(root + PathDelim + 'alpha');
    RemoveDir(root);
  end;
end;

procedure TProbeSelectPath.ReportProblem(const AMsg: string);
begin
  Told := AMsg;
end;

procedure TSelectPathBuildTest.TestOkNeedsAFolderThatIsThere;
var
  d: TProbeSelectPath;
  root, target: string;
begin
  root := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_ok';
  target := root + PathDelim + 'alpha';
  ForceDirectories(target);
  try
    d := TProbeSelectPath.CreateNew(nil);
    try
      d.Root := root;
      d.PopulateRoots;
      d.ModalResult := mrOK;
      AssertFalse('OK with no folder at all does not close', d.CloseQuery);
      d.Directory := target;
      d.PathEdit.Text := root + PathDelim + 'nope';
      d.ModalResult := mrOK;
      AssertFalse('nor on a typed folder that is not there', d.CloseQuery);
      AssertTrue('and the user is told', Pos('nope', d.Told) > 0);
      d.PathEdit.Text := target;
      d.ModalResult := mrOK;
      AssertTrue('a folder that is there closes it', d.CloseQuery);
      AssertEquals('and is the answer', ExcludeTrailingPathDelimiter(target),
        ExcludeTrailingPathDelimiter(d.Directory));
    finally d.Free; end;
  finally
    RemoveDir(target);
    RemoveDir(root);
  end;
end;

{ #341: the expand arrow is there iff expanding lists something. Expanding lists hidden folders,
  so a folder whose only subfolder is hidden has the arrow, and expanding it reaches that folder;
  it had no arrow, and the hidden folder could not be reached from the tree. }
procedure TSelectPathBuildTest.TestAFolderWithOnlyAHiddenSubfolderHasAnArrow;
var
  d: TTySelectPathForm;
  root, only: string;
  rootNode, node, child: PTyTreeNode;
begin
  root := IncludeTrailingPathDelimiter(GetTempDir) + 'tyselpath_hidden';
  only := root + PathDelim + 'shown' + PathDelim + '.only';
  MakeHidden(only);
  try
    d := TyBuildSelectPathDialog('Choose folder', root);
    try
      rootNode := d.Tree.GetFirst;
      AssertTrue('root node exists', rootNode <> nil);
      d.Tree.Expanded[rootNode] := True;
      node := d.Tree.GetFirstChild(rootNode);
      while (node <> nil) and (d.NodeText(node) <> 'shown') do
        node := d.Tree.GetNextSibling(node);
      AssertTrue('the tree lists shown', node <> nil);
      AssertTrue('shown, holding only a hidden folder, has the expand arrow',
        d.Tree.HasChildren[node]);
      d.Tree.Expanded[node] := True;
      child := d.Tree.GetFirstChild(node);
      AssertTrue('expanding shown lists its hidden folder', child <> nil);
      AssertEquals('and that is the hidden folder', '.only', d.NodeText(child));
    finally d.Free; end;
  finally
    DropHidden(only);
    RemoveDir(root + PathDelim + 'shown');
    RemoveDir(root);
  end;
end;

initialization
  RegisterTest(TSelectPathFsTest);
  RegisterTest(TSelectPathBuildTest);
end.
