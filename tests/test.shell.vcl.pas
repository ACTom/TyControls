unit test.shell.vcl;
{ #445 -- the shell controls' VCL gaps: the file list's attribute filter (FileType), columns an
  application fills (OnGetColumnText), rename in place in the shell tree (F2 / slow click /
  OnRenaming), and the look-in combo's drive kinds and volume labels.

  Headless: controls are made without a window; the tree that edits is parented on a form
  that is never shown, so it has a layout to hit-test against. Every test that touches the
  disk works in a process-unique folder under the temp folder and removes it after. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Controls, Forms, LCLType,
  LazFileUtils, FileUtil,
  fpcunit, testregistry,
  tyControls.Columns, tyControls.FileSystem, tyControls.TreeView, tyControls.Edit,
  tyControls.ShellListView, tyControls.ShellTreeView, tyControls.ShellComboBox,
  tyControls.ShellIcons, tyControls.ShellSystem, tyControls.ImageCollection,
  BGRABitmap, BGRABitmapTypes;

type
  TVclShellListAccess = class(TTyShellListView)
  protected
    function RenameOnDisk(const AOldPath, ANewPath: string): Boolean; override;
  public
    RenameCalls: Integer;
    procedure XCommit(AIndex: Integer; const AText: string);
    function XCanRename(AIndex: Integer): Boolean;
    function XText(AIndex, AColumn: Integer): string;
    function XImage(AIndex: Integer): Integer;
    function XOrderAt(ADisplayPos: Integer): Integer;
    procedure XLayout;
  end;

  TVclShellTreeAccess = class(TTyShellTreeView)
  protected
    function RenameOnDisk(const AOldPath, ANewPath: string): Boolean; override;
  public
    RenameCalls: Integer;
    function XCanRename(ANode: PTyTreeNode): Boolean;
    function XNodePath(ANode: PTyTreeNode): string;
    function XEditor: TTyEdit;
    procedure XMouseDown(X, Y: Integer; AShift: TShiftState = []);
    procedure XMouseUp(X, Y: Integer);
    procedure XDblClick;
    procedure XSlowClickElapsed;
  end;

  { Reaches the tree's image answer (a cast of any shell tree: it adds no fields). }
  TVclShellTreeAccessGlyph = class(TTyShellTreeView)
  public
    procedure XImageIndex(ANode: PTyTreeNode; var AIndex: Integer; var AGhosted: Boolean);
    procedure XImageKind(ANode: PTyTreeNode; AKind: TTyVTImageKind; var AIndex: Integer);
  end;

  { A combo whose drives are described by the test, not by this machine. }
  TVclShellComboAccess = class(TTyShellComboBox)
  protected
    function DriveTypeOf(const ARoot: string): TTyFsDriveType; override;
    function VolumeLabelOf(const ARoot: string): string; override;
  public
    function XRowOf(const APath: string): Integer;   { model row whose Path is APath }
    function XDisplayOf(const APath: string): string;
    function XFieldCaption: string;
    function XFieldGlyph: Integer;
  end;

  { The shared temp folder. }
  TVclShellDiskTest = class(TTestCase)
  protected
    FRoot: string;
    procedure WriteFile(const AName: string; ASize: Integer = 4);
    procedure SetUp; override;
    procedure TearDown; override;
  end;

  TVclShellFileTypeTest = class(TVclShellDiskTest)
  private
    FList: TVclShellListAccess;
    function Names: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestFileTypeKeepsByAttribute;
    procedure TestFileTypeAttrMapsEachAttribute;
    procedure TestReadOnlyAloneListsTheReadOnlyFile;
    procedure TestFileTypeIsAViewOfObjectTypes;
    procedure TestDefaultFileTypeListsWhatItAlwaysListed;
  end;

  TVclShellColumnTextTest = class(TVclShellDiskTest)
  private
    FList: TVclShellListAccess;
    FSeen: string;
    procedure ColumnText(Sender: TObject; const AEntry: TTyFsEntry; AColumn: Integer;
      var AText: string);
    function RowOf(const AName: string): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestAnAddedColumnShowsWhatTheEventSays;
    procedure TestTheListsOwnColumnArriveFilledIn;
    procedure TestSortingByAnAddedColumnUsesItsText;
    procedure TestAutoSizeFitsAnAddedColumnToo;
  end;

  TVclShellTreeRenameTest = class(TVclShellDiskTest)
  private
    FForm: TForm;
    FTree: TVclShellTreeAccess;
    FNewTexts: string;
    FVeto: Boolean;
    FRewrite: string;
    FAppEditing: Integer;
    FAsked: Integer;
    procedure Renaming(Sender: TObject; const APath: string; var ANewName: string;
      var AAllow: Boolean);
    procedure AppNewText(Sender: TTyCustomTreeView; Node: PTyTreeNode; Column: Integer;
      const NewText: string);
    procedure AppEditing(Sender: TTyCustomTreeView; Node: PTyTreeNode; Column: Integer;
      var Allowed: Boolean);
    function ChildNamed(AParent: PTyTreeNode; const AName: string): PTyTreeNode;
    function LabelPoint(ANode: PTyTreeNode): TPoint;
    function Rename(ANode: PTyTreeNode; const AText: string): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestEditingTheNameRenamesTheFolderOnDisk;
    procedure TestTheNodesUnderARenamedFolderFollowIt;
    procedure TestOnRenamingCanVetoAndRewrite;
    procedure TestATopLevelNodeIsNotRenamed;
    procedure TestAReadOnlyTreeDoesNotRename;
    procedure TestASlowSecondClickRenames;
    procedure TestAFirstClickDoesNotArmARename;
    procedure TestADoubleClickOpensAndDoesNotRename;
    procedure TestTheApplicationsOnEditingStillDecides;
    procedure TestATakenNameIsNotRenamedOver;
    procedure TestACaseOnlyRenameGoesThrough;
    procedure TestOnRenamingIsNotAskedAboutANameThatCannotBe;
    procedure TestTheExplorerMenuOffersRenameOnlyWhereTheTreeCan;
  end;

  { The list's F2 rename refuses a taken name too (#445 review). }
  TVclShellListRenameTest = class(TVclShellDiskTest)
  private
    FList: TVclShellListAccess;
    function RowOf(const AName: string): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestATakenNameIsNotRenamedOver;
    procedure TestAFreeNameIsRenamed;
    procedure TestTheExplorerMenuOffersRenameOnlyWhenTheListCan;
  end;

  { #447: the Explorer menu, built and read, never shown and never run. }
  TVclShellContextMenuTest = class(TVclShellDiskTest)
  published
    procedure TestRenameIsInTheFlagsOnlyWhenAsked;
    {$IFDEF MSWINDOWS}
    procedure TestTheMenuOfAFileListsItsVerbs;
    {$ENDIF}
  end;

  { #446 -- the system's pictures. Windows only: the other platforms have no backend here
    (macOS is compiled, not run), and there the controls keep the library's pictures. }
  TVclShellSystemIconTest = class(TVclShellDiskTest)
  private
    FList: TVclShellListAccess;
    function KindGlyphCount: Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestOffByDefaultTheListKeepsItsKindGlyphs;
    procedure TestTheTreeAnswersOnlyNormalAndSelected;
    {$IFDEF MSWINDOWS}
    procedure TestTheSystemDrawsAFileTypeAtItsSmallSize;
    procedure TestOnePicturePerExtensionNotPerFile;
    procedure TestEverySizeTheSystemDrawsIsAMaster;
    procedure TestTheListShowsTheSystemsPictures;
    procedure TestTheTreeShowsTheSystemsPictures;
    procedure TestTheComboShowsTheSystemsPictures;
    {$ENDIF}
  end;

  TVclShellDriveTest = class(TTestCase)
  published
    procedure TestVolumeCaptionPutsTheLabelFirst;
    procedure TestDriveIconIndexCoversTheKindsWithAPicture;
    procedure TestADriveRowIsDrawnAsItsKind;
    procedure TestVolumeLabelsShowOnlyWhenAsked;
    procedure TestTheFieldSaysTheDriveWithItsLabel;
    {$IFDEF MSWINDOWS}
    procedure TestTheSystemDriveIsFixed;
    {$ENDIF}
  end;

implementation

var
  GDriveType: TTyFsDriveType = fdtUnknown;
  GLabel: string = '';

{ TVclShellListAccess }

function TVclShellListAccess.XText(AIndex, AColumn: Integer): string;
begin
  Result := GetItemText(AIndex, AColumn);
end;

function TVclShellListAccess.XOrderAt(ADisplayPos: Integer): Integer;
begin
  Result := DisplayToItem(ADisplayPos);
end;

function TVclShellListAccess.RenameOnDisk(const AOldPath, ANewPath: string): Boolean;
begin
  Inc(RenameCalls);
  Result := inherited RenameOnDisk(AOldPath, ANewPath);
end;

procedure TVclShellListAccess.XCommit(AIndex: Integer; const AText: string);
begin
  CommitEdit(AIndex, AText);
end;

function TVclShellListAccess.XCanRename(AIndex: Integer): Boolean;
begin
  Result := ContextMenuCanRename(AIndex);
end;

function TVclShellTreeAccess.RenameOnDisk(const AOldPath, ANewPath: string): Boolean;
begin
  Inc(RenameCalls);
  Result := inherited RenameOnDisk(AOldPath, ANewPath);
end;

function TVclShellTreeAccess.XCanRename(ANode: PTyTreeNode): Boolean;
begin
  Result := ContextMenuCanRename(ANode);
end;

function TVclShellListAccess.XImage(AIndex: Integer): Integer;
begin
  Result := GetItemImageIndex(AIndex, 0);
end;

procedure TVclShellTreeAccessGlyph.XImageIndex(ANode: PTyTreeNode; var AIndex: Integer;
  var AGhosted: Boolean);
begin
  DoGetImageIndex(ANode, ikNormal, 0, AGhosted, AIndex);
end;

procedure TVclShellTreeAccessGlyph.XImageKind(ANode: PTyTreeNode; AKind: TTyVTImageKind;
  var AIndex: Integer);
var
  ghosted: Boolean;
begin
  ghosted := False;
  DoGetImageIndex(ANode, AKind, 0, ghosted, AIndex);
end;

procedure TVclShellListAccess.XLayout;
begin
  UpdateScrollBars;
  Resize;
end;

{ TVclShellTreeAccess }

function TVclShellTreeAccess.XNodePath(ANode: PTyTreeNode): string;
begin
  Result := NodePath(ANode);
end;

function TVclShellTreeAccess.XEditor: TTyEdit;
begin
  Result := InlineEditor;
end;

procedure TVclShellTreeAccess.XMouseDown(X, Y: Integer; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift, X, Y);
end;

procedure TVclShellTreeAccess.XMouseUp(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TVclShellTreeAccess.XDblClick;
begin
  DblClick;
end;

procedure TVclShellTreeAccess.XSlowClickElapsed;
begin
  SlowClickElapsed(nil);
end;

{ TVclShellComboAccess }

function TVclShellComboAccess.DriveTypeOf(const ARoot: string): TTyFsDriveType;
begin
  Result := GDriveType;
end;

function TVclShellComboAccess.VolumeLabelOf(const ARoot: string): string;
begin
  Result := GLabel;
end;

{ The current directory's row is the one selected (BuildPlaces selects it); the tests only
  ever ask for that one, so it is read through the selection, never by moving it. }
function TVclShellComboAccess.XRowOf(const APath: string): Integer;
begin
  Result := -1;
  if (ItemIndex >= 0) and SameFileName(ChompPathDelim(SelectedPath), ChompPathDelim(APath)) then
    Result := PtrInt(Items.Objects[ItemIndex]);
end;

function TVclShellComboAccess.XDisplayOf(const APath: string): string;
begin
  Result := '';
  if (ItemIndex >= 0) and SameFileName(ChompPathDelim(SelectedPath), ChompPathDelim(APath)) then
    Result := Items[ItemIndex];
end;

function TVclShellComboAccess.XFieldCaption: string;
begin
  Result := FieldCaption;
end;

function TVclShellComboAccess.XFieldGlyph: Integer;
begin
  Result := FieldGlyph;
end;

{ TVclShellDiskTest }

procedure TVclShellDiskTest.WriteFile(const AName: string; ASize: Integer);
var
  fs: TFileStream;
  buf: array of Byte;
begin
  fs := TFileStream.Create(AppendPathDelim(FRoot) + AName, fmCreate);
  try
    SetLength(buf, ASize);
    if ASize > 0 then
    begin
      FillChar(buf[0], ASize, 65);
      fs.WriteBuffer(buf[0], ASize);
    end;
  finally
    fs.Free;
  end;
end;

procedure TVclShellDiskTest.SetUp;
begin
  FRoot := ChompPathDelim(AppendPathDelim(GetTempDir) + 'tyvclshell_' + ClassName + '_' +
    IntToStr(GetProcessID));
  if DirectoryExistsUTF8(FRoot) then DeleteDirectory(FRoot, False);
  ForceDirectoriesUTF8(FRoot);
end;

procedure TVclShellDiskTest.TearDown;
var
  sr: TSearchRec;
begin
  { A read-only file would keep the folder from going. }
  if FindFirstUTF8(AppendPathDelim(FRoot) + '*', faAnyFile, sr) = 0 then
    try
      repeat
        if (sr.Attr and faReadOnly) <> 0 then
          FileSetAttrUTF8(AppendPathDelim(FRoot) + sr.Name, sr.Attr and not faReadOnly);
      until FindNextUTF8(sr) <> 0;
    finally
      FindCloseUTF8(sr);
    end;
  if (FRoot <> '') and DirectoryExistsUTF8(FRoot) then DeleteDirectory(FRoot, False);
end;

{ ---------------------------------------------------------------------------
  FileType
  --------------------------------------------------------------------------- }

procedure TVclShellFileTypeTest.SetUp;
begin
  inherited SetUp;
  ForceDirectoriesUTF8(AppendPathDelim(FRoot) + 'sub');
  WriteFile('plain.txt');
  WriteFile('ro.txt');
  FileSetAttrUTF8(AppendPathDelim(FRoot) + 'ro.txt',
    FileGetAttrUTF8(AppendPathDelim(FRoot) + 'ro.txt') or faReadOnly);
  FList := TVclShellListAccess.Create(nil);
end;

procedure TVclShellFileTypeTest.TearDown;
begin
  FreeAndNil(FList);
  inherited TearDown;
end;

function TVclShellFileTypeTest.Names: string;
var
  i: Integer;
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Sorted := True;
    for i := 0 to High(FList.Entries) do
      sl.Add(FList.Entries[i].Name);
    sl.Delimiter := ',';
    Result := sl.DelimitedText;
  finally
    sl.Free;
  end;
end;

procedure TVclShellFileTypeTest.TestFileTypeKeepsByAttribute;
var
  e: TTyFsEntry;
begin
  e := Default(TTyFsEntry);
  e.Attr := faReadOnly;
  AssertTrue('ftNormal keeps everything', TyFsFileTypeKeeps(e, [ftNormal]));
  AssertTrue('[ftReadOnly] keeps a read-only entry', TyFsFileTypeKeeps(e, [ftReadOnly]));
  AssertFalse('[ftArchive] drops an entry that is only read-only', TyFsFileTypeKeeps(e, [ftArchive]));
  AssertFalse('[] keeps nothing', TyFsFileTypeKeeps(e, []));
  e.Attr := faDirectory;
  AssertTrue('[ftDirectory] keeps a folder', TyFsFileTypeKeeps(e, [ftDirectory]));
  AssertFalse('[ftReadOnly] drops a folder', TyFsFileTypeKeeps(e, [ftReadOnly]));
end;

procedure TVclShellFileTypeTest.TestFileTypeAttrMapsEachAttribute;
begin
  {$push}{$warn symbol_platform off}{$warn symbol_deprecated off}
  AssertEquals('ftReadOnly', faReadOnly, TyFsFileTypeAttr([ftReadOnly]));
  AssertEquals('ftHidden', faHidden, TyFsFileTypeAttr([ftHidden]));
  AssertEquals('ftSystem', faSysFile, TyFsFileTypeAttr([ftSystem]));
  AssertEquals('ftVolumeID', faVolumeId, TyFsFileTypeAttr([ftVolumeID]));
  AssertEquals('ftDirectory', faDirectory, TyFsFileTypeAttr([ftDirectory]));
  AssertEquals('ftArchive', faArchive, TyFsFileTypeAttr([ftArchive]));
  {$pop}
  AssertEquals('ftNormal has no bit', 0, TyFsFileTypeAttr([ftNormal]));
end;

procedure TVclShellFileTypeTest.TestReadOnlyAloneListsTheReadOnlyFile;
begin
  FList.LoadDirectory(FRoot);
  AssertEquals('setup: all three', 'plain.txt,ro.txt,sub', Names);
  FList.FileType := [ftReadOnly];
  AssertEquals('[ftReadOnly]: the read-only file alone', 'ro.txt', Names);
  FList.FileType := [ftReadOnly, ftDirectory];
  AssertEquals('[ftReadOnly, ftDirectory]: and the folder', 'ro.txt,sub', Names);
  FList.FileType := [ftNormal];
  AssertEquals('[ftNormal] (VCL''s default): the files', 'plain.txt,ro.txt', Names);
end;

procedure TVclShellFileTypeTest.TestFileTypeIsAViewOfObjectTypes;
begin
  AssertTrue('default', FList.FileType = [ftNormal, ftDirectory]);
  FList.FileType := [ftNormal];
  AssertTrue('no ftDirectory = no fotFolders', FList.ObjectTypes = [fotFiles]);
  FList.ShowHidden := True;
  AssertTrue('ShowHidden is ftHidden', FList.FileType = [ftNormal, ftHidden]);
  FList.ObjectTypes := [fotFolders, fotFiles];
  AssertTrue('ObjectTypes moves FileType', FList.FileType = [ftNormal, ftDirectory]);
  AssertFalse('...and ShowHidden', FList.ShowHidden);
  FList.FileType := [ftHidden, ftReadOnly];
  AssertTrue('ftHidden turns ShowHidden on', FList.ShowHidden);
  AssertTrue('the set reads back', FList.FileType = [ftHidden, ftReadOnly]);
end;

procedure TVclShellFileTypeTest.TestDefaultFileTypeListsWhatItAlwaysListed;
begin
  FList.LoadDirectory(FRoot);
  AssertEquals('folders and files', 'plain.txt,ro.txt,sub', Names);
  FList.FileType := [ftNormal, ftDirectory];   { the default, written }
  AssertEquals('unchanged', 'plain.txt,ro.txt,sub', Names);
end;

{ ---------------------------------------------------------------------------
  OnGetColumnText
  --------------------------------------------------------------------------- }

procedure TVclShellColumnTextTest.SetUp;
begin
  inherited SetUp;
  WriteFile('a.txt');
  WriteFile('b.txt');
  WriteFile('c.txt');
  ForceDirectoriesUTF8(AppendPathDelim(FRoot) + 'd');
  FList := TVclShellListAccess.Create(nil);
  FList.OnGetColumnText := @ColumnText;
end;

procedure TVclShellColumnTextTest.TearDown;
begin
  FreeAndNil(FList);
  inherited TearDown;
end;

procedure TVclShellColumnTextTest.ColumnText(Sender: TObject; const AEntry: TTyFsEntry;
  AColumn: Integer; var AText: string);
begin
  if AColumn = 0 then FSeen := AText;
  if AColumn <> 4 then Exit;
  { Opposite to the names: c first, a last. }
  if AEntry.Name = 'a.txt' then AText := '3'
  else if AEntry.Name = 'b.txt' then AText := '2'
  else if AEntry.Name = 'c.txt' then AText := '1'
  else AText := '9';
end;

function TVclShellColumnTextTest.RowOf(const AName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FList.Entries) do
    if FList.Entries[i].Name = AName then Exit(i);
  Result := -1;
end;

procedure TVclShellColumnTextTest.TestAnAddedColumnShowsWhatTheEventSays;
begin
  FList.Header.Columns.Add;
  FList.LoadDirectory(FRoot);
  AssertEquals('the added column', '3', FList.XText(RowOf('a.txt'), 4));
  AssertEquals('another row', '1', FList.XText(RowOf('c.txt'), 4));
end;

procedure TVclShellColumnTextTest.TestTheListsOwnColumnArriveFilledIn;
begin
  FList.LoadDirectory(FRoot);
  FSeen := '';
  AssertEquals('the name column still the name', 'b.txt', FList.XText(RowOf('b.txt'), 0));
  AssertEquals('the handler saw the list''s own text', 'b.txt', FSeen);
end;

procedure TVclShellColumnTextTest.TestSortingByAnAddedColumnUsesItsText;
begin
  FList.Header.Columns.Add;
  FList.LoadDirectory(FRoot);
  FList.SortColumn := 4;
  AssertEquals('the folder first', 'd', FList.Entries[FList.XOrderAt(0)].Name);
  AssertEquals('then by the column''s text: 1', 'c.txt', FList.Entries[FList.XOrderAt(1)].Name);
  AssertEquals('2', 'b.txt', FList.Entries[FList.XOrderAt(2)].Name);
  AssertEquals('3', 'a.txt', FList.Entries[FList.XOrderAt(3)].Name);
end;

procedure TVclShellColumnTextTest.TestAutoSizeFitsAnAddedColumnToo;
var
  i, sum, avail: Integer;
begin
  FList.Font.PixelsPerInch := 96;
  FList.SetBounds(0, 0, 600, 200);
  FList.LoadDirectory(FRoot);
  FList.XLayout;
  (FList.Header.Columns.Add as TTyColumn).Width := 100;
  { Not 700: the four fitted to 600 plus the new 100 would add up to that by themselves. }
  FList.SetBounds(0, 0, 900, 200);
  FList.XLayout;
  sum := 0;
  for i := 0 to FList.Header.Columns.Count - 1 do
    Inc(sum, TTyColumn(FList.Header.Columns.Items[i]).Width);
  avail := FList.ClientWidth;
  if FList.VScrollBar.Visible then Dec(avail, FList.VScrollBar.Width);
  AssertEquals('five columns, fitted to the pane', avail, sum);
end;

{ ---------------------------------------------------------------------------
  Rename in place
  --------------------------------------------------------------------------- }

procedure TVclShellTreeRenameTest.SetUp;
begin
  inherited SetUp;
  ForceDirectoriesUTF8(AppendPathDelim(FRoot) + 'alpha' + PathDelim + 'inner');
  ForceDirectoriesUTF8(AppendPathDelim(FRoot) + 'beta');
  FForm := TForm.CreateNew(nil);
  FTree := TVclShellTreeAccess.Create(FForm);
  FTree.Parent := FForm;
  FTree.Font.PixelsPerInch := 96;
  FTree.SetBounds(0, 0, 400, 300);
  FTree.Root := FRoot;
  FTree.Options := FTree.Options + [toEditable];
  FTree.OnRenaming := @Renaming;
  FTree.OnNewText := @AppNewText;
  FTree.Expanded[FTree.GetFirst] := True;
  FNewTexts := '';
  FVeto := False;
  FRewrite := '';
  FAppEditing := 0;
end;

procedure TVclShellTreeRenameTest.TearDown;
begin
  FreeAndNil(FForm);
  inherited TearDown;
end;

procedure TVclShellTreeRenameTest.Renaming(Sender: TObject; const APath: string;
  var ANewName: string; var AAllow: Boolean);
begin
  Inc(FAsked);
  if FVeto then AAllow := False;
  if FRewrite <> '' then ANewName := FRewrite;
end;

procedure TVclShellTreeRenameTest.AppNewText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Column: Integer; const NewText: string);
begin
  FNewTexts := FNewTexts + NewText + ';';
end;

procedure TVclShellTreeRenameTest.AppEditing(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Column: Integer; var Allowed: Boolean);
begin
  Inc(FAppEditing);
  Allowed := False;
end;

function TVclShellTreeRenameTest.ChildNamed(AParent: PTyTreeNode;
  const AName: string): PTyTreeNode;
begin
  Result := FTree.GetFirstChild(AParent);
  while Result <> nil do
  begin
    if ExtractFileName(FTree.XNodePath(Result)) = AName then Exit;
    Result := FTree.GetNextSibling(Result);
  end;
end;

function TVclShellTreeRenameTest.LabelPoint(ANode: PTyTreeNode): TPoint;
var
  r: TRect;
  x: Integer;
  part: TTyTreeHitPart;
begin
  AssertTrue('setup: the node has a cell', FTree.GetCellRect(ANode, FTree.Header.MainColumn, r));
  for x := r.Left to r.Right - 1 do
    if (FTree.GetNodeAtPoint(x, (r.Top + r.Bottom) div 2, part) = ANode) and (part = hpLabel) then
      Exit(Point(x + 2, (r.Top + r.Bottom) div 2));
  Fail('setup: no label point on the node');
end;

function TVclShellTreeRenameTest.Rename(ANode: PTyTreeNode; const AText: string): Boolean;
begin
  FTree.FocusedNode := ANode;
  Result := FTree.EditNode(ANode, FTree.Header.MainColumn);
  if not Result then Exit;
  FTree.XEditor.Text := AText;
  FTree.EndEditNode;
end;

procedure TVclShellTreeRenameTest.TestEditingTheNameRenamesTheFolderOnDisk;
var
  node: PTyTreeNode;
begin
  node := ChildNamed(FTree.GetFirst, 'beta');
  AssertNotNull('setup: beta', node);
  AssertTrue('the edit opens', Rename(node, 'gamma'));
  AssertTrue('gamma is on disk', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'gamma'));
  AssertFalse('beta is not', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'beta'));
  AssertEquals('the node names the new path', AppendPathDelim(FRoot) + 'gamma',
    FTree.XNodePath(node));
  AssertEquals('the selection follows', AppendPathDelim(FRoot) + 'gamma', FTree.SelectedPath);
  AssertEquals('the application heard the new name', 'gamma;', FNewTexts);
end;

procedure TVclShellTreeRenameTest.TestTheNodesUnderARenamedFolderFollowIt;
var
  alpha, inner: PTyTreeNode;
begin
  alpha := ChildNamed(FTree.GetFirst, 'alpha');
  FTree.Expanded[alpha] := True;
  inner := ChildNamed(alpha, 'inner');
  AssertNotNull('setup: inner', inner);
  AssertTrue('renamed', Rename(alpha, 'omega'));
  AssertEquals('the child moved with it',
    AppendPathDelim(FRoot) + 'omega' + PathDelim + 'inner', FTree.XNodePath(inner));
  AssertTrue('still expanded', FTree.Expanded[alpha]);
end;

procedure TVclShellTreeRenameTest.TestOnRenamingCanVetoAndRewrite;
var
  node: PTyTreeNode;
begin
  node := ChildNamed(FTree.GetFirst, 'beta');
  FVeto := True;
  Rename(node, 'gamma');
  AssertTrue('vetoed: beta stays', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'beta'));
  AssertEquals('vetoed: nothing heard', '', FNewTexts);
  FVeto := False;
  FRewrite := 'delta';
  Rename(node, 'gamma');
  AssertTrue('rewritten: delta', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'delta'));
  AssertFalse('not gamma', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'gamma'));
end;

procedure TVclShellTreeRenameTest.TestATopLevelNodeIsNotRenamed;
begin
  FTree.FocusedNode := FTree.GetFirst;
  AssertFalse('the scoped root does not open an editor',
    FTree.EditNode(FTree.GetFirst, FTree.Header.MainColumn));
end;

procedure TVclShellTreeRenameTest.TestAReadOnlyTreeDoesNotRename;
var
  node: PTyTreeNode;
begin
  FTree.Options := FTree.Options - [toEditable];
  node := ChildNamed(FTree.GetFirst, 'beta');
  AssertFalse('no editor', Rename(node, 'gamma'));
  AssertTrue('beta stays', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'beta'));
end;

procedure TVclShellTreeRenameTest.TestASlowSecondClickRenames;
var
  node: PTyTreeNode;
  pt: TPoint;
begin
  node := ChildNamed(FTree.GetFirst, 'beta');
  FTree.FocusedNode := node;
  pt := LabelPoint(node);
  FTree.XMouseDown(pt.X, pt.Y);
  FTree.XMouseUp(pt.X, pt.Y);
  AssertFalse('not yet: the double-click time has not passed', FTree.IsEditing);
  FTree.XSlowClickElapsed;
  AssertTrue('the slow click opened the editor', FTree.IsEditing);
  FTree.CancelEdit;
end;

procedure TVclShellTreeRenameTest.TestAFirstClickDoesNotArmARename;
var
  beta, alpha: PTyTreeNode;
  pt: TPoint;
begin
  alpha := ChildNamed(FTree.GetFirst, 'alpha');
  beta := ChildNamed(FTree.GetFirst, 'beta');
  FTree.FocusedNode := alpha;
  pt := LabelPoint(beta);
  FTree.XMouseDown(pt.X, pt.Y);   { selects beta: a first click }
  FTree.XMouseUp(pt.X, pt.Y);
  FTree.XSlowClickElapsed;
  AssertFalse('a click that selects does not rename', FTree.IsEditing);
end;

procedure TVclShellTreeRenameTest.TestADoubleClickOpensAndDoesNotRename;
var
  alpha: PTyTreeNode;
  pt: TPoint;
begin
  alpha := ChildNamed(FTree.GetFirst, 'alpha');
  FTree.Expanded[alpha] := False;
  FTree.FocusedNode := alpha;
  pt := LabelPoint(alpha);
  FTree.XMouseDown(pt.X, pt.Y);
  FTree.XMouseUp(pt.X, pt.Y);
  FTree.XMouseDown(pt.X, pt.Y, [ssDouble]);
  FTree.XDblClick;
  FTree.XMouseUp(pt.X, pt.Y);
  FTree.XSlowClickElapsed;
  AssertFalse('no editor', FTree.IsEditing);
  AssertTrue('the double-click opened the folder', FTree.Expanded[alpha]);
end;

procedure TVclShellTreeRenameTest.TestTheApplicationsOnEditingStillDecides;
var
  node: PTyTreeNode;
begin
  FTree.OnEditing := @AppEditing;
  node := ChildNamed(FTree.GetFirst, 'beta');
  AssertFalse('the application said no', Rename(node, 'gamma'));
  AssertEquals('asked once', 1, FAppEditing);
  AssertTrue('beta stays', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'beta'));
end;

{ ---------------------------------------------------------------------------
  System pictures
  --------------------------------------------------------------------------- }

procedure TVclShellSystemIconTest.SetUp;
begin
  inherited SetUp;
  WriteFile('one.txt');
  WriteFile('two.txt');
  WriteFile('pic.bmp');
  ForceDirectoriesUTF8(AppendPathDelim(FRoot) + 'folder');
  FList := TVclShellListAccess.Create(nil);
end;

procedure TVclShellSystemIconTest.TearDown;
begin
  FreeAndNil(FList);
  inherited TearDown;
end;

function TVclShellSystemIconTest.KindGlyphCount: Integer;
begin
  Result := Ord(High(TTyShellKind)) + 1;
end;

function EntryRow(AList: TTyShellListView; const AName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(AList.Entries) do
    if AList.Entries[i].Name = AName then Exit(i);
  Result := -1;
end;

procedure TVclShellSystemIconTest.TestOffByDefaultTheListKeepsItsKindGlyphs;
begin
  AssertFalse('off by default', FList.UseSystemIcons);
  FList.LoadDirectory(FRoot);
  AssertEquals('a .txt is the text glyph', Ord(skText),
    FList.XImage(EntryRow(FList, 'one.txt')));
  AssertEquals('a folder is the folder glyph', Ord(skFolder),
    FList.XImage(EntryRow(FList, 'folder')));
end;

{ The tree asks for an overlay and (with state images) a state picture too, seeded -1. A shell
  tree has neither: answering them with its glyph drew the glyph twice. }
procedure TVclShellSystemIconTest.TestTheTreeAnswersOnlyNormalAndSelected;
var
  tree: TTyShellTreeView;
  idx: Integer;
begin
  tree := TTyShellTreeView.Create(nil);
  try
    tree.Root := FRoot;
    idx := -1;
    TVclShellTreeAccessGlyph(tree).XImageKind(tree.GetFirst, ikNormal, idx);
    AssertEquals('normal: the folder', TyShellTreeFolderGlyph, idx);
    idx := TyShellTreeFolderGlyph;
    TVclShellTreeAccessGlyph(tree).XImageKind(tree.GetFirst, ikSelected, idx);
    AssertEquals('selected: the same folder', TyShellTreeFolderGlyph, idx);
    idx := -1;
    TVclShellTreeAccessGlyph(tree).XImageKind(tree.GetFirst, ikOverlay, idx);
    AssertEquals('no overlay', -1, idx);
    idx := -1;
    TVclShellTreeAccessGlyph(tree).XImageKind(tree.GetFirst, ikState, idx);
    AssertEquals('no state picture', -1, idx);
  finally
    tree.Free;
  end;
end;

{$IFDEF MSWINDOWS}
procedure TVclShellSystemIconTest.TestTheSystemDrawsAFileTypeAtItsSmallSize;
var
  bmp: TBGRABitmap;
  small, x, y, opaque: Integer;
begin
  small := TyShellSystemIconSizes[0];
  bmp := TyShellSystemIcon('x.txt', sikFileType, small);
  AssertNotNull('the system has a picture of a .txt', bmp);
  try
    AssertEquals('at the system''s small size', small, bmp.Width);
    opaque := 0;
    for y := 0 to bmp.Height - 1 do
      for x := 0 to bmp.Width - 1 do
        if bmp.GetPixel(x, y).alpha > 128 then Inc(opaque);
    AssertTrue('it has something drawn in it', opaque > small);
    AssertTrue('and is not a solid square', opaque < small * small);
  finally
    bmp.Free;
  end;
end;

procedure TVclShellSystemIconTest.TestOnePicturePerExtensionNotPerFile;
var
  coll: TTyImageCollection;
  names: TStringList;
  pics: TTyShellSystemPictures;
  a, b, d: Integer;
begin
  coll := TTyImageCollection.Create(nil);
  names := TStringList.Create;
  pics := TTyShellSystemPictures.Create(coll, names);
  try
    a := pics.IndexFor('one.txt', False);
    b := pics.IndexFor('two.TXT', False);
    d := pics.IndexFor('folder', True);
    AssertTrue('a picture', a >= 0);
    AssertEquals('one per extension', a, b);
    AssertTrue('a folder is another', d <> a);
    AssertEquals('two names, not three', 2, names.Count);
    AssertEquals('asked again: the same', a, pics.IndexFor('three.txt', False));
  finally
    pics.Free;
    names.Free;
    coll.Free;
  end;
end;

procedure TVclShellSystemIconTest.TestEverySizeTheSystemDrawsIsAMaster;
var
  coll: TTyImageCollection;
  names: TStringList;
  pics: TTyShellSystemPictures;
  sizes: TIntegerDynArray;
  key: string;
begin
  sizes := TyShellSystemIconSizes;
  coll := TTyImageCollection.Create(nil);
  names := TStringList.Create;
  pics := TTyShellSystemPictures.Create(coll, names);
  try
    pics.IndexFor('one.txt', False);
    key := TyShellSystemIconKey('one.txt', False, False);
    AssertEquals('a master per size', Length(sizes), coll.MasterCount(key));
    AssertEquals('the small row takes the small picture', sizes[0],
      coll.PickedMasterSize(key, sizes[0]));
    AssertEquals('a scaled row takes the large one', sizes[1],
      coll.PickedMasterSize(key, sizes[1]));
  finally
    pics.Free;
    names.Free;
    coll.Free;
  end;
end;

procedure TVclShellSystemIconTest.TestTheListShowsTheSystemsPictures;
var
  one, two, bmp, dir: Integer;
begin
  FList.UseSystemIcons := True;
  FList.LoadDirectory(FRoot);
  one := FList.XImage(EntryRow(FList, 'one.txt'));
  two := FList.XImage(EntryRow(FList, 'two.txt'));
  bmp := FList.XImage(EntryRow(FList, 'pic.bmp'));
  dir := FList.XImage(EntryRow(FList, 'folder'));
  AssertTrue('past the kind glyphs', one >= KindGlyphCount);
  AssertEquals('two .txt files, one picture', one, two);
  AssertTrue('a .bmp another', (bmp >= KindGlyphCount) and (bmp <> one));
  AssertTrue('a folder another', (dir >= KindGlyphCount) and (dir <> one));
  AssertTrue('in the list the rows draw from',
    TTyVirtualImageList(FList.SmallImages).Count > dir);
  FList.UseSystemIcons := False;
  AssertEquals('off again: the kind glyph', Ord(skText),
    FList.XImage(EntryRow(FList, 'one.txt')));
end;

procedure TVclShellSystemIconTest.TestTheTreeShowsTheSystemsPictures;
var
  tree: TTyShellTreeView;
  ghosted: Boolean;
  idx: Integer;
begin
  tree := TTyShellTreeView.Create(nil);
  try
    ghosted := False;
    idx := -1;
    tree.UseSystemIcons := True;   { before the nodes are made: each gets its picture as made }
    tree.Root := FRoot;
    TVclShellTreeAccessGlyph(tree).XImageIndex(tree.GetFirst, idx, ghosted);
    AssertTrue('the scoped root: the system''s picture, past the three glyphs', idx > TyShellTreeFileGlyph);
    tree.UseSystemIcons := False;
    TVclShellTreeAccessGlyph(tree).XImageIndex(tree.GetFirst, idx, ghosted);
    AssertEquals('off: the library''s folder glyph', TyShellTreeFolderGlyph, idx);
    tree.UseSystemIcons := True;
    TVclShellTreeAccessGlyph(tree).XImageIndex(tree.GetFirst, idx, ghosted);
    AssertTrue('on again: the system''s picture', idx > TyShellTreeFileGlyph);
    { Nodes made while it was off get theirs when it is turned on. }
    tree.UseSystemIcons := False;
    tree.Root := '';
    tree.Root := FRoot;
    tree.UseSystemIcons := True;
    TVclShellTreeAccessGlyph(tree).XImageIndex(tree.GetFirst, idx, ghosted);
    AssertTrue('made while off, then on: the system''s picture', idx > TyShellTreeFileGlyph);
  finally
    tree.Free;
  end;
end;

procedure TVclShellSystemIconTest.TestTheComboShowsTheSystemsPictures;
var
  c: TTyShellComboBox;
  root: string;
  glyph: Integer;
begin
  root := TyFsRoots[0].Path;
  c := TTyShellComboBox.Create(nil);
  try
    c.Directory := root;
    c.UseSystemIcons := True;
    glyph := c.GlyphOfModel(PtrInt(c.Items.Objects[c.ItemIndex]));
    AssertTrue('the drive''s own picture, past the library''s',
      glyph >= TyLookInDriveKindGlyphs + Length(TyDriveKindsWithIcon));
    c.UseSystemIcons := False;
    AssertTrue('off: the library''s',
      c.GlyphOfModel(PtrInt(c.Items.Objects[c.ItemIndex])) < TyLookInDriveKindGlyphs + Length(TyDriveKindsWithIcon));
  finally
    c.Free;
  end;
end;
{$ENDIF}

procedure TVclShellTreeRenameTest.TestATakenNameIsNotRenamedOver;
var
  node: PTyTreeNode;
begin
  ForceDirectoriesUTF8(AppendPathDelim(FRoot) + 'gamma');
  node := ChildNamed(FTree.GetFirst, 'beta');
  FTree.RenameCalls := 0;
  Rename(node, 'gamma');
  AssertEquals('the rename is not even tried', 0, FTree.RenameCalls);
  AssertTrue('beta stays', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'beta'));
  AssertTrue('gamma stays', DirectoryExistsUTF8(AppendPathDelim(FRoot) + 'gamma'));
  AssertEquals('nothing heard', '', FNewTexts);
end;

procedure TVclShellTreeRenameTest.TestACaseOnlyRenameGoesThrough;
var
  node: PTyTreeNode;
  sr: TSearchRec;
  found: string;
begin
  node := ChildNamed(FTree.GetFirst, 'beta');
  FTree.RenameCalls := 0;
  Rename(node, 'Beta');
  AssertEquals('tried', 1, FTree.RenameCalls);
  found := '';
  if FindFirstUTF8(AppendPathDelim(FRoot) + '*', faAnyFile, sr) = 0 then
    try
      repeat
        if SameText(sr.Name, 'beta') then found := sr.Name;
      until FindNextUTF8(sr) <> 0;
    finally
      FindCloseUTF8(sr);
    end;
  AssertEquals('the new case is on disk', 'Beta', found);
end;

procedure TVclShellTreeRenameTest.TestOnRenamingIsNotAskedAboutANameThatCannotBe;
var
  node: PTyTreeNode;
begin
  node := ChildNamed(FTree.GetFirst, 'beta');
  FAsked := 0;
  Rename(node, '   ');
  Rename(node, 'a' + PathDelim + 'b');
  Rename(node, 'x/y');
  Rename(node, 'beta');
  AssertEquals('blank, delimited and unchanged names are dropped first', 0, FAsked);
  Rename(node, 'delta');
  AssertEquals('a good one is asked about', 1, FAsked);
end;

procedure TVclShellTreeRenameTest.TestTheExplorerMenuOffersRenameOnlyWhereTheTreeCan;
var
  node: PTyTreeNode;
begin
  node := ChildNamed(FTree.GetFirst, 'beta');
  AssertTrue('editable, a folder: yes', FTree.XCanRename(node));
  AssertFalse('the scoped root: no', FTree.XCanRename(FTree.GetFirst));
  FTree.Options := FTree.Options - [toEditable];
  AssertFalse('not editable: no', FTree.XCanRename(node));
end;

{ TVclShellListRenameTest }

procedure TVclShellListRenameTest.SetUp;
begin
  inherited SetUp;
  WriteFile('a.txt');
  WriteFile('b.txt');
  FList := TVclShellListAccess.Create(nil);
  FList.LoadDirectory(FRoot);
end;

procedure TVclShellListRenameTest.TearDown;
begin
  FreeAndNil(FList);
  inherited TearDown;
end;

function TVclShellListRenameTest.RowOf(const AName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FList.Entries) do
    if FList.Entries[i].Name = AName then Exit(i);
  Result := -1;
end;

procedure TVclShellListRenameTest.TestATakenNameIsNotRenamedOver;
begin
  FList.XCommit(RowOf('a.txt'), 'b.txt');
  AssertEquals('the rename is not even tried', 0, FList.RenameCalls);
  AssertTrue('a.txt stays', FileExistsUTF8(AppendPathDelim(FRoot) + 'a.txt'));
  AssertTrue('b.txt stays', FileExistsUTF8(AppendPathDelim(FRoot) + 'b.txt'));
end;

procedure TVclShellListRenameTest.TestAFreeNameIsRenamed;
begin
  FList.XCommit(RowOf('a.txt'), 'c.txt');
  AssertEquals('tried', 1, FList.RenameCalls);
  AssertTrue('c.txt is there', FileExistsUTF8(AppendPathDelim(FRoot) + 'c.txt'));
end;

procedure TVclShellListRenameTest.TestTheExplorerMenuOffersRenameOnlyWhenTheListCan;
begin
  AssertFalse('read-only by default: no', FList.XCanRename(RowOf('a.txt')));
  FList.ReadOnly := False;
  AssertTrue('editable: yes', FList.XCanRename(RowOf('a.txt')));
  AssertFalse('no entry: no', FList.XCanRename(-1));
end;

{ TVclShellContextMenuTest }

procedure TVclShellContextMenuTest.TestRenameIsInTheFlagsOnlyWhenAsked;
begin
  {$IFDEF MSWINDOWS}
  AssertTrue('asked: CMF_CANRENAME', (TyShellContextMenuFlags(True) and $10) <> 0);
  {$ENDIF}
  AssertEquals('not asked: no CMF_CANRENAME', 0, TyShellContextMenuFlags(False) and $10);
end;

{$IFDEF MSWINDOWS}
function HasVerb(const AVerbs: TStringArray; const AVerb: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(AVerbs) do
    if SameText(AVerbs[i], AVerb) then Exit(True);
  Result := False;
end;

procedure TVclShellContextMenuTest.TestTheMenuOfAFileListsItsVerbs;
var
  verbs: TStringArray;
begin
  WriteFile('menu.txt');
  verbs := TyShellContextMenuVerbs(0, [AppendPathDelim(FRoot) + 'menu.txt']);
  AssertTrue('the shell built a menu', Length(verbs) > 0);
  AssertTrue('with Properties', HasVerb(verbs, 'properties'));
  AssertFalse('no Rename unless asked', HasVerb(verbs, 'rename'));
  verbs := TyShellContextMenuVerbs(0, [AppendPathDelim(FRoot) + 'menu.txt'], True);
  AssertTrue('Rename when asked', HasVerb(verbs, 'rename'));
  verbs := TyShellContextMenuVerbs(0, [AppendPathDelim(FRoot) + 'menu.txt',
    GetEnvironmentVariable('WINDIR') + '\notepad.exe']);
  AssertEquals('entries of two folders: no menu', 0, Length(verbs));
end;
{$ENDIF}

{ ---------------------------------------------------------------------------
  Drives
  --------------------------------------------------------------------------- }

function SomeRoot: string;
var
  roots: TTyFsRootArray;
begin
  roots := TyFsRoots;
  Result := roots[0].Path;
end;

procedure TVclShellDriveTest.TestVolumeCaptionPutsTheLabelFirst;
begin
  AssertEquals('Data (D:)', TyFsVolumeCaption('D:\', 'Data'));
  AssertEquals('no label: the name', 'D:', TyFsVolumeCaption('D:\', ''));
end;

procedure TVclShellDriveTest.TestDriveIconIndexCoversTheKindsWithAPicture;
begin
  AssertEquals('removable', 20, TyDriveIconIndex(fdtRemovable, 20));
  AssertEquals('network', 21, TyDriveIconIndex(fdtNetwork, 20));
  AssertEquals('optical', 22, TyDriveIconIndex(fdtOptical, 20));
  AssertEquals('fixed: the plain drive', -1, TyDriveIconIndex(fdtFixed, 20));
  AssertEquals('unknown: the plain drive', -1, TyDriveIconIndex(fdtUnknown, 20));
  AssertEquals('names', 'drive-network', TyDriveIconName(fdtNetwork));
end;

procedure TVclShellDriveTest.TestADriveRowIsDrawnAsItsKind;
var
  c: TVclShellComboAccess;
  root: string;
begin
  root := SomeRoot;
  GDriveType := fdtOptical;
  c := TVclShellComboAccess.Create(nil);
  try
    c.Directory := root;
    AssertEquals('an optical drive''s row', TyLookInDriveKindGlyphs + 2,
      c.GlyphOfModel(c.XRowOf(root)));
    AssertEquals('...and the field', TyLookInDriveKindGlyphs + 2, c.XFieldGlyph);
    AssertEquals('the picture is in the list', 'drive-optical',
      c.LookInImages.Names[TyLookInDriveKindGlyphs + 2]);
  finally
    c.Free;
    GDriveType := fdtUnknown;
  end;
  GDriveType := fdtFixed;
  c := TVclShellComboAccess.Create(nil);
  try
    c.Directory := root;
    AssertEquals('a fixed drive is the plain drive', TyLookInDriveGlyph,
      c.GlyphOfModel(c.XRowOf(root)));
  finally
    c.Free;
    GDriveType := fdtUnknown;
  end;
end;

procedure TVclShellDriveTest.TestVolumeLabelsShowOnlyWhenAsked;
var
  c: TVclShellComboAccess;
  root: string;
begin
  root := SomeRoot;
  GLabel := 'Data';
  c := TVclShellComboAccess.Create(nil);
  try
    c.Directory := root;
    AssertEquals('off by default: the bare name', TyFsRootName(root), c.XDisplayOf(root));
    c.ShowVolumeLabels := True;
    AssertEquals('on: with the label', TyFsVolumeCaption(root, 'Data'), c.XDisplayOf(root));
  finally
    c.Free;
    GLabel := '';
  end;
end;

procedure TVclShellDriveTest.TestTheFieldSaysTheDriveWithItsLabel;
var
  c: TVclShellComboAccess;
  root: string;
begin
  root := SomeRoot;
  GLabel := 'Data';
  c := TVclShellComboAccess.Create(nil);
  try
    c.ShowVolumeLabels := True;
    c.Directory := root;
    AssertEquals(TyFsVolumeCaption(root, 'Data'), c.XFieldCaption);
  finally
    c.Free;
    GLabel := '';
  end;
end;

{$IFDEF MSWINDOWS}
procedure TVclShellDriveTest.TestTheSystemDriveIsFixed;
var
  sys: string;
begin
  sys := GetEnvironmentVariable('SystemDrive');
  if sys = '' then sys := 'C:';
  AssertTrue('the system drive is a fixed one', TyFsDriveTypeOf(sys + '\') = fdtFixed);
  AssertTrue('no root, no kind', TyFsDriveTypeOf('') = fdtUnknown);
end;
{$ENDIF}

initialization
  RegisterTest(TVclShellFileTypeTest);
  RegisterTest(TVclShellColumnTextTest);
  RegisterTest(TVclShellTreeRenameTest);
  RegisterTest(TVclShellDriveTest);
  RegisterTest(TVclShellSystemIconTest);
  RegisterTest(TVclShellListRenameTest);
  RegisterTest(TVclShellContextMenuTest);
end.
