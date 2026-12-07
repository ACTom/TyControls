unit test.grid.tree2;
{$mode objfpc}{$H+}
{ The grid's tree column, batch 2: its look as published properties (#347), the tree view's
  look by default (#350), a tree from an ID column and a parent ID column (#348), and nodes
  that start collapsed (#352).

  The trees here take their levels from column 1 of the grid, as test.grid.tree's do, unless
  a test builds its tree from the key and parent columns. }
interface
uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.Css.Parser, tyControls.TreeView, tyControls.BuiltinThemes, tyControls.Painter,
  tyControls.Grid.Layout,
  test.grid.tree;

type
  { Opens the protected answers the look is drawn from. }
  TTree2Grid = class(TTreeGrid)
  public
    function LinesInForce: TTyGridTreeLines;
    function ButtonsShown: Boolean;
    function Boxed: Boolean;
    function RootFlat: Boolean;
    { the colour DrawTreeLines draws with }
    function LineColour: TBGRAPixel;
  public
    { review: how often the key tree's cells were read (TreeKeyText), two per row a build }
    KeyReads: Integer;
    { review: the width and the rows the last frame was laid out with }
    FrameW, FrameRows: Integer;
    function TreeKeyText(ARow: Integer; AParent: Boolean): string; override;
    procedure RenderBackgroundBitmap(P: TTyPainter; const M: TTyGridMetrics;
      const R: TRect); override;
  end;

  { review: a root to read form fragments into }
  TTree2HostForm = class(TForm)
  published
    Grid: TTree2Grid;
    { the four-level tree's levels, as a form's own method can give them }
    procedure LevelOfRow(Sender: TObject; ARow: Integer; var ALevel: Integer);
  end;

  { The tree view's look as it works it out, and its picture. }
  TTv2Access = class(TTyTreeView)
  public
    function LineColour: TBGRAPixel;
    function RenderBmp: TBGRABitmap;
  end;

  TTyGridTree2Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FG: TTree2Grid;
    FLevels: array of Integer;
    FEvents: Integer;             { #352: OnNodeCollapsed calls }
    procedure LevelFromCell(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure LevelFromArray(Sender: TObject; ARow: Integer; var ALevel: Integer);
    function  RedIn(ABmp: TBGRABitmap): Integer;
    function  RedInRect(ABmp: TBGRABitmap; const R: TRect): Integer;
    { #348: a grid whose tree comes from its key column 2 and parent column 3; column 0 says
      'n<row>', column 4 is free (values to sort or filter by) }
    function  MakeKeyTree(const AKeys, AParents: array of string): TTree2Grid;
    { the data rows in display order, comma separated }
    function  Shown: string;
    { every row's NodeParent / NodeLevelOf, in data order }
    function  Parents: string;
    function  Levels: string;
    procedure KeyText(Sender: TObject; ACol, ARow: Integer; var AText: string);
    { #352 }
    procedure CountCollapsed(Sender: TObject; ARow: Integer);
    function  CollapsedRows: string;
    procedure MakeFourLevels(AN: Integer);
    { A grid of ALevels.Length rows: column 0 says 'n<row>', column 1 holds the level, the
      tree is drawn in column 0 and its levels are read from column 1. }
    function  MakeTree(const ALevels: array of Integer): TTree2Grid;
    function  Declared(const AName: string): string;
    function  IsDeclared(const AName: string): Boolean;
    function  IsRed(ABmp: TBGRABitmap; X, Y: Integer): Boolean;
    function  InkIn(ABmp: TBGRABitmap; const R: TRect): Integer;
  private
    { review }
    FHasCalls: Integer;           { OnGetHasChildren calls }
    FExpanding: string;           { the rows OnNodeExpanding was asked about; the band's rows }
    procedure HasFromNextRow(Sender: TObject; ARow: Integer; var AHas: Boolean);
    procedure HasLazy(Sender: TObject; ARow: Integer; var AHas: Boolean);
    procedure NoteExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
    procedure NoteBandRows(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
    { the four-level tree under TreeExpandedLevels AN, grouped by column 2 ('x' for A's rows
      0..7, 'y' for B's 8 and 9) before the tree column is set when AGroupFirst, after it
      otherwise }
    procedure MakeGroupedFour(AN: Integer; AGroupFirst: Boolean);
    { the data rows shown, comma separated, a group row as 'g' }
    function  ShownWithGroups: string;
    { a form fragment read into a new TTree2HostForm; its grid gets the fixture's look }
    function  ReadFragment(const AText: string): TTree2HostForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { T1: the look as published properties (#347) }
    procedure TestTreeLinesIsAViewOfItsToken;
    procedure TestTreeExpanderIsAViewOfItsToken;
    procedure TestAViewSetToTheValueItShowsRewritesNothing;
    procedure TestThemeTakesOnlyItsOwnDeclarationOut;
    procedure TestShowTreeRootReadsTheValueInForce;
    procedure TestShowTreeButtonsReadsTheValueInForce;
    procedure TestTheLookInForceFollowsTheProperties;
    procedure TestASkinValueShowsThroughWhileThePropertyIsTheTheme;
    procedure TestOnlyStyleOverrideIsStored;
    procedure TestWithoutButtonsNoMarkIsDrawnOrClicked;
    procedure TestWithoutButtonsKeysAndDoubleClickStillToggle;
    procedure TestWithoutButtonsTheElbowRunsThroughTheJunction;
    { T3: the tree view's look by default (#350) }
    procedure TestTheBaseThemeGivesTheGridTheTreeViewsTokens;
    procedure TestEverySkinGivesTheGridTheTreeViewsLook;
    procedure TestAClassicGridTreeIsDrawnAsATreeViewIs;
    procedure TestARootHasNoLineOfItsOwn;
    procedure TestTheLineColourIsTheTreeViewsUnlessSet;
    procedure TestTreeLinesNoneGivesTheOldLook;
    { T2: a tree from a key column and a parent column (#348) }
    procedure TestKeysBuildTheTreeFromRowsInAnyOrder;
    procedure TestAnOrphanAndAnEmptyParentAreRoots;
    procedure TestASelfParentIsARoot;
    procedure TestRowsInALoopAreShownAsRoots;
    procedure TestTwoRowsWithOneKeyTakeChildrenOnTheFirst;
    procedure TestEditingAKeyOrAParentRebuildsTheTree;
    procedure TestAFilterShowsAncestorsAndBranchesOfAKeyTree;
    procedure TestASortKeepsAKeyTreesRowsUnderTheirParents;
    procedure TestRecursiveExpandAndCollapseReachAKeyTreesSubtree;
    procedure TestRowZeroCanBeHiddenUnderItsParent;
    procedure TestAKeyTreesCollapsedFlagFollowsItsRow;
    procedure TestTheKeyColumnsFollowTheirColumns;
    procedure TestTheKeyColumnsStream;
    procedure TestRevealAndKeysWorkInAKeyTree;
    procedure TestAHundredThousandRowsInRandomOrderBuildFast;
    procedure TestTheKeysAreTheCellsTextAsTheHostGivesIt;
    procedure TestSettingTheKeyColumnsOnAShownTreeReordersIt;
    { T4: nodes that start collapsed (#352, the tree half) }
    procedure TestExpandedLevelsDecideTheStartOfALevelTree;
    procedure TestExpandedLevelsDecideTheStartOfAKeyTree;
    procedure TestRowsAddedLaterFollowTheirLevel;
    procedure TestTogglesStayWithTheirNodesThroughASort;
    procedure TestRowsLoadedAgainStartOver;
    procedure TestExpandedLevelsStreamAndApplyAfterTheLoad;
    procedure TestSettingTheLevelsOnAShownTreeAppliesThem;
    procedure TestANodeCodeDecidedKeepsItsState;
    procedure TestTheQuestionsThatCountTheCollapsedAskTheStartFirst;
    { review of batch 2: grouping and a tree column at once (#359) }
    procedure TestAGroupedGridHidesNoRowUnderACollapsedNode;
    procedure TestAGroupedTreeColumnIsDrawnAndHitAsAPlainColumn;
    procedure TestAGroupedGridLeavesTheNodesToTheGroups;
    procedure TestUngroupingBringsTheTreeBackAsItWas;
    procedure TestAGroupedTreeLoadsTheSameWhateverTheOrder;
    procedure TestAGroupedTreesBandTakesItsRowsAsTheGroupsShowThem;
    { review of batch 2: the start states and the order (#352), a column shift (#348), the
      cost of both }
    procedure TestLevelsWrittenAfterTheRowsStartTheNodesAndTheOrderFollows;
    procedure TestAColumnShiftKeepsTheNodesTheUserToggled;
    procedure TestAWriteOutsideTheKeyColumnsKeepsTheKeyTree;
    procedure TestTheStartAsksTheHostOnlyAboutRowsItAsksAnyway;
    procedure TestALeafTheHostSaysHasChildrenStartsAsItsLevelSays;
  end;

implementation

{ ---- TTree2Grid ---- }

function TTree2Grid.LinesInForce: TTyGridTreeLines;
begin
  Result := TreeLinesInForce;
end;

function TTree2Grid.ButtonsShown: Boolean;
begin
  Result := TreeButtonsShown;
end;

function TTree2Grid.Boxed: Boolean;
begin
  Result := TreeMarkBoxed;
end;

function TTree2Grid.RootFlat: Boolean;
begin
  Result := TreeRootFlat;
end;

function TTree2Grid.LineColour: TBGRAPixel;
begin
  Result := TreeLineColor(CurrentStyle);
end;

function TTree2Grid.TreeKeyText(ARow: Integer; AParent: Boolean): string;
begin
  Inc(KeyReads);
  Result := inherited TreeKeyText(ARow, AParent);
end;

procedure TTree2Grid.RenderBackgroundBitmap(P: TTyPainter; const M: TTyGridMetrics;
  const R: TRect);
begin
  FrameW := M.ClientW;
  FrameRows := M.RowCount;
  inherited RenderBackgroundBitmap(P, M, R);
end;

{ ---- TTv2Access ---- }

function TTv2Access.LineColour: TBGRAPixel;
begin
  { as the tree view's paint reads it }
  Result := TyColorToBGRA(StyleColor('--treeview-lines-color', CurrentStyle.BorderColor));
end;

function TTv2Access.RenderBmp: TBGRABitmap;
var b: TBitmap;
begin
  b := TBitmap.Create;
  try
    b.PixelFormat := pf32bit;
    b.SetSize(Width, Height);
    b.Canvas.Brush.Color := clWhite;
    b.Canvas.FillRect(0, 0, Width, Height);
    RenderTo(b.Canvas, Rect(0, 0, Width, Height), 96);
    Result := TBGRABitmap.Create(b);
  finally
    b.Free;
  end;
end;

{ ---- fixture ---- }

const
  BaseCss = 'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
            'TyGridCell { color: #000000; }';

procedure TTyGridTree2Test.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(BaseCss);
  FG := nil;
end;

procedure TTyGridTree2Test.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

procedure TTyGridTree2Test.LevelFromCell(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  ALevel := StrToIntDef(TTyStringGrid(Sender).Cells[1, ARow], 0);
end;

function TTyGridTree2Test.MakeTree(const ALevels: array of Integer): TTree2Grid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TTree2Grid.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.DoubleBuffered := False;
  Result.SetBounds(0, 0, 400, 300);
  for i := 0 to 3 do
  begin
    c := Result.Header.Columns.Add as TTyColumn;
    c.Width := 80;
  end;
  Result.Header.Options := Result.Header.Options - [hoVisible];
  Result.DefaultRowHeight := 20;
  Result.RowCount := Length(ALevels);
  for i := 0 to High(ALevels) do
  begin
    Result.Cells[0, i] := 'n' + IntToStr(i);
    Result.Cells[1, i] := IntToStr(ALevels[i]);
  end;
  Result.OnGetNodeLevel := @LevelFromCell;
  Result.TreeColumn := 0;
  FG := Result;
end;

function TTyGridTree2Test.Declared(const AName: string): string;
begin
  if not TyOverrideDeclared(FG.StyleOverride, AName, Result) then Result := '(none)';
end;

function TTyGridTree2Test.IsDeclared(const AName: string): Boolean;
var s: string;
begin
  Result := TyOverrideDeclared(FG.StyleOverride, AName, s);
end;

function TTyGridTree2Test.IsRed(ABmp: TBGRABitmap; X, Y: Integer): Boolean;
var c: TBGRAPixel;
begin
  if (X < 0) or (Y < 0) or (X >= ABmp.Width) or (Y >= ABmp.Height) then Exit(False);
  c := ABmp.GetPixel(X, Y);
  Result := (c.red > 200) and (c.green < 90) and (c.blue < 90);
end;

procedure TTyGridTree2Test.LevelFromArray(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  if (ARow >= 0) and (ARow < Length(FLevels)) then ALevel := FLevels[ARow];
end;

function TTyGridTree2Test.RedIn(ABmp: TBGRABitmap): Integer;
begin
  Result := RedInRect(ABmp, Rect(0, 0, ABmp.Width, ABmp.Height));
end;

function TTyGridTree2Test.RedInRect(ABmp: TBGRABitmap; const R: TRect): Integer;
var x, y: Integer;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
      if IsRed(ABmp, x, y) then Inc(Result);
end;

function TTyGridTree2Test.InkIn(ABmp: TBGRABitmap; const R: TRect): Integer;
var
  x, y: Integer;
  c: TBGRAPixel;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
    begin
      c := ABmp.GetPixel(x, y);
      if (c.red < 160) and (c.green < 160) and (c.blue < 160) then Inc(Result);
    end;
end;

{ ---- T1 (#347) ---- }

{ Breaks when TreeLines stops writing --grid-tree-lines into the grid's StyleOverride
  (SetTreeLines), or reads it from anywhere but there (GetTreeLines). }
procedure TTyGridTree2Test.TestTreeLinesIsAViewOfItsToken;
const
  Words: array[TTyGridTreeLines] of string = ('', 'none', 'guides', 'classic');
var
  v: TTyGridTreeLines;
begin
  MakeTree([0, 1, 1]);
  AssertEquals('nothing set: the theme', Ord(tlTheme), Ord(FG.TreeLines));
  AssertFalse('and nothing declared', IsDeclared('--grid-tree-lines'));
  for v := tlNone to High(TTyGridTreeLines) do
  begin
    FG.TreeLines := v;
    AssertEquals('reads back ' + Words[v], Ord(v), Ord(FG.TreeLines));
    AssertEquals('StyleOverride holds it', Words[v], Declared('--grid-tree-lines'));
  end;
  FG.TreeLines := tlTheme;
  AssertFalse('tlTheme takes the declaration out', IsDeclared('--grid-tree-lines'));
  AssertEquals(Ord(tlTheme), Ord(FG.TreeLines));
  { a declaration written by hand is what the property reads }
  FG.StyleOverride := '--grid-tree-lines: guides';
  AssertEquals('written by hand', Ord(tlGuides), Ord(FG.TreeLines));
end;

{ Breaks when TreeExpander stops writing --grid-tree-expander into StyleOverride, or reads it
  from anywhere but there. }
procedure TTyGridTree2Test.TestTreeExpanderIsAViewOfItsToken;
const
  Words: array[TTyGridTreeExpander] of string = ('', 'chevron', 'plus-minus');
var
  v: TTyGridTreeExpander;
begin
  MakeTree([0, 1, 1]);
  AssertEquals('nothing set: the theme', Ord(teTheme), Ord(FG.TreeExpander));
  for v := teChevron to High(TTyGridTreeExpander) do
  begin
    FG.TreeExpander := v;
    AssertEquals('reads back ' + Words[v], Ord(v), Ord(FG.TreeExpander));
    AssertEquals('StyleOverride holds it', Words[v], Declared('--grid-tree-expander'));
  end;
  FG.TreeExpander := teTheme;
  AssertFalse('teTheme takes the declaration out', IsDeclared('--grid-tree-expander'));
  AssertEquals(Ord(teTheme), Ord(FG.TreeExpander));
end;

{ Breaks when a setter rewrites the declaration though the property already shows the value:
  the Object Inspector, a copy and Assign all set a property to the value it shows, and a
  word written by hand -- another case -- has to survive that. }
procedure TTyGridTree2Test.TestAViewSetToTheValueItShowsRewritesNothing;
begin
  MakeTree([0, 1, 1]);
  FG.StyleOverride := '--grid-tree-lines: CLASSIC; --grid-tree-expander: Plus-Minus';
  AssertEquals('another case reads the same', Ord(tlClassic), Ord(FG.TreeLines));
  AssertEquals(Ord(tePlusMinus), Ord(FG.TreeExpander));
  FG.TreeLines := tlClassic;
  FG.TreeExpander := tePlusMinus;
  AssertEquals('nothing rewritten',
    '--grid-tree-lines: CLASSIC; --grid-tree-expander: Plus-Minus', FG.StyleOverride);
end;

{ Breaks when going back to the theme drops more than the property's own declaration (the
  rest of StyleOverride is the user's), or leaves a word behind. }
procedure TTyGridTree2Test.TestThemeTakesOnlyItsOwnDeclarationOut;
begin
  MakeTree([0, 1, 1]);
  FG.StyleOverride := '--grid-line-color: #ff0000';
  FG.TreeLines := tlClassic;
  FG.TreeExpander := tePlusMinus;
  FG.ShowTreeRoot := False;
  AssertEquals('the user''s own declaration is kept', '#ff0000', Declared('--grid-line-color'));
  FG.TreeLines := tlTheme;
  FG.TreeExpander := teTheme;
  FG.ShowTreeRoot := True;
  AssertEquals('the user''s declaration is still there', '#ff0000',
    Declared('--grid-line-color'));
  AssertFalse('lines taken out', IsDeclared('--grid-tree-lines'));
  AssertFalse('expander taken out', IsDeclared('--grid-tree-expander'));
  AssertFalse('root taken out', IsDeclared('--grid-tree-root'));
  AssertEquals('and nothing else is left', '--grid-line-color: #ff0000',
    StringReplace(Trim(FG.StyleOverride), ';', '', []));
end;

{ Breaks when ShowTreeRoot reads only the grid's own StyleOverride instead of the value in
  force, when setting it does not reach the layout (TreeRootFlat, the roots' indent), or when
  setting it to the theme's value leaves a declaration behind. }
procedure TTyGridTree2Test.TestShowTreeRootReadsTheValueInForce;
begin
  MakeTree([0, 1, 1, 0]);
  AssertTrue('the default: roots have their mark', FG.ShowTreeRoot);
  AssertEquals('precondition: a root is indented one slot', 16, FG.ContentLeft(0));
  FG.ShowTreeRoot := False;
  AssertFalse(FG.ShowTreeRoot);
  AssertEquals('0', Declared('--grid-tree-root'));
  AssertTrue('the layout follows', FG.RootFlat);
  AssertEquals('a root has no indent now', 0, FG.ContentLeft(0));
  FG.ShowTreeRoot := True;
  AssertTrue(FG.ShowTreeRoot);
  AssertFalse('the theme gives 1: nothing of the grid''s own is left',
    IsDeclared('--grid-tree-root'));
  AssertEquals(16, FG.ContentLeft(0));

  { a theme that flattens the roots: the property reads that, and True is written }
  FCtl.LoadThemeCss(BaseCss + ':root { --grid-tree-root: 0; }');
  AssertFalse('the theme''s value is read', FG.ShowTreeRoot);
  AssertTrue(FG.RootFlat);
  FG.ShowTreeRoot := True;
  AssertEquals('1', Declared('--grid-tree-root'));
  AssertTrue(FG.ShowTreeRoot);
  AssertFalse(FG.RootFlat);
  FG.ShowTreeRoot := False;
  AssertFalse('the theme gives 0: taken out again', IsDeclared('--grid-tree-root'));
  AssertFalse(FG.ShowTreeRoot);
end;

{ Breaks when ShowTreeButtons reads only StyleOverride instead of the value in force, or
  when setting it to the theme's value leaves a declaration behind. }
procedure TTyGridTree2Test.TestShowTreeButtonsReadsTheValueInForce;
begin
  MakeTree([0, 1, 1]);
  AssertTrue('the default', FG.ShowTreeButtons);
  FG.ShowTreeButtons := False;
  AssertFalse(FG.ShowTreeButtons);
  AssertFalse(FG.ButtonsShown);
  AssertEquals('0', Declared('--grid-tree-buttons'));
  FG.ShowTreeButtons := True;
  AssertTrue(FG.ShowTreeButtons);
  AssertFalse(IsDeclared('--grid-tree-buttons'));
  FCtl.LoadThemeCss(BaseCss + ':root { --grid-tree-buttons: 0; }');
  AssertFalse('the theme''s value is read', FG.ShowTreeButtons);
  FG.ShowTreeButtons := True;
  AssertEquals('1', Declared('--grid-tree-buttons'));
  AssertTrue(FG.ButtonsShown);
end;

{ Breaks when what is drawn (TreeLinesInForce, TreeMarkBoxed) does not follow the properties,
  or an unknown word in the token counts as anything but none. }
procedure TTyGridTree2Test.TestTheLookInForceFollowsTheProperties;
begin
  MakeTree([0, 1, 1]);
  FG.TreeLines := tlGuides;
  AssertEquals(Ord(tlGuides), Ord(FG.LinesInForce));
  FG.TreeLines := tlClassic;
  AssertEquals(Ord(tlClassic), Ord(FG.LinesInForce));
  FG.TreeLines := tlNone;
  AssertEquals(Ord(tlNone), Ord(FG.LinesInForce));
  FG.TreeExpander := tePlusMinus;
  AssertTrue(FG.Boxed);
  FG.TreeExpander := teChevron;
  AssertFalse(FG.Boxed);
  FG.StyleOverride := '--grid-tree-lines: bogus';
  AssertEquals('an unknown word: theme', Ord(tlTheme), Ord(FG.TreeLines));
  AssertEquals('and no lines drawn', Ord(tlNone), Ord(FG.LinesInForce));
end;

{ Breaks when the theme's value does not reach a grid whose property is the theme, or a
  grid's own value does not win over it. }
procedure TTyGridTree2Test.TestASkinValueShowsThroughWhileThePropertyIsTheTheme;
begin
  MakeTree([0, 1, 1]);
  FCtl.LoadThemeCss(BaseCss +
    ':root { --grid-tree-lines: classic; --grid-tree-expander: plus-minus; }');
  AssertEquals('the property says nothing', Ord(tlTheme), Ord(FG.TreeLines));
  AssertEquals('the theme''s lines are drawn', Ord(tlClassic), Ord(FG.LinesInForce));
  AssertTrue('and its box', FG.Boxed);
  FG.TreeLines := tlNone;
  FG.TreeExpander := teChevron;
  AssertEquals('the grid''s own wins', Ord(tlNone), Ord(FG.LinesInForce));
  AssertFalse(FG.Boxed);
  FG.TreeLines := tlTheme;
  FG.TreeExpander := teTheme;
  AssertEquals('back to the theme''s', Ord(tlClassic), Ord(FG.LinesInForce));
  AssertTrue(FG.Boxed);
end;

{ Breaks when one of the four properties is written to the form file (they are views:
  `stored False`), or StyleOverride does not carry their values there and back. }
procedure TTyGridTree2Test.TestOnlyStyleOverrideIsStored;
var
  ms: TMemoryStream;
  src, dst: TTreeHostForm;
  txt: TStringStream;
  s: string;
begin
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  src := TTreeHostForm.CreateNew(nil);
  dst := TTreeHostForm.CreateNew(nil);
  try
    src.Name := 'TreeHost1';
    src.Grid := TTyStringGrid.Create(src);
    src.Grid.Name := 'Grid';
    src.Grid.Parent := src;
    src.Grid.TreeLines := tlClassic;
    src.Grid.TreeExpander := tePlusMinus;
    src.Grid.ShowTreeButtons := False;
    src.Grid.ShowTreeRoot := False;
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    s := txt.DataString;
    AssertTrue('StyleOverride is written', Pos('StyleOverride', s) > 0);
    AssertEquals('TreeLines is not', 0, Pos('TreeLines', s));
    AssertEquals('TreeExpander is not', 0, Pos('TreeExpander', s));
    AssertEquals('ShowTreeButtons is not', 0, Pos('ShowTreeButtons', s));
    AssertEquals('ShowTreeRoot is not', 0, Pos('ShowTreeRoot', s));
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertNotNull(dst.Grid);
    AssertEquals('round trip', Ord(tlClassic), Ord(dst.Grid.TreeLines));
    AssertEquals(Ord(tePlusMinus), Ord(dst.Grid.TreeExpander));
    AssertFalse(dst.Grid.ShowTreeButtons);
    AssertFalse(dst.Grid.ShowTreeRoot);
  finally
    dst.Free;
    src.Free;
    txt.Free;
    ms.Free;
  end;
end;

{ Breaks when --grid-tree-buttons: 0 still leaves a mark rectangle (TreeMarkRect), so that a
  mark is drawn and a click on it toggles. }
procedure TTyGridTree2Test.TestWithoutButtonsNoMarkIsDrawnOrClicked;
var
  r: TRect;
  bmp: TBGRABitmap;
begin
  MakeTree([0, 1, 1, 0, 1]);
  FG.TreeLines := tlNone;
  r := FG.MarkRect(0);
  AssertFalse('precondition: row 0 has a mark', IsRectEmpty(r));
  bmp := FG.Render;
  try
    AssertTrue('precondition: it is drawn', InkIn(bmp, r) > 0);
  finally
    bmp.Free;
  end;
  FG.ShowTreeButtons := False;
  AssertTrue('no mark rectangle', IsRectEmpty(FG.MarkRect(0)));
  AssertTrue('nothing to click', IsRectEmpty(FG.TreeToggleRect(0)));
  bmp := FG.Render;
  try
    AssertEquals('nothing drawn where the mark was', 0, InkIn(bmp, r));
  finally
    bmp.Free;
  end;
  FG.ClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertFalse('a click where the mark was does not toggle', FG.NodeCollapsed(0));
end;

{ Breaks when hiding the marks takes the keys or the double-click away as well. }
procedure TTyGridTree2Test.TestWithoutButtonsKeysAndDoubleClickStillToggle;
var
  r: TRect;
begin
  MakeTree([0, 1, 1, 0, 1]);
  FG.ReadOnly := True;            { a double-click on a cell that cannot be edited toggles }
  r := FG.MarkRect(0);
  FG.ShowTreeButtons := False;
  FG.DoubleClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertTrue('a double-click collapses', FG.NodeCollapsed(0));
  FG.Col := 0;
  FG.Row := 3;
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertTrue('Alt+Left collapses', FG.NodeCollapsed(3));
  FG.PressKey(VK_RIGHT, [ssAlt]);
  AssertFalse('Alt+Right expands', FG.NodeCollapsed(3));
end;

{ Breaks when the classic elbow keeps the gap for a boxed +/- that is not drawn. }
procedure TTyGridTree2Test.TestWithoutButtonsTheElbowRunsThroughTheJunction;
var
  bmp: TBGRABitmap;
  x, mid: Integer;
begin
  { row 1 (level 1) has a child: its own line runs through its slot's centre }
  MakeTree([0, 1, 2, 1]);
  FG.StyleOverride := '--grid-tree-lines-color: #ff0000';
  FG.TreeLines := tlClassic;
  FG.TreeExpander := tePlusMinus;
  x := 16 + 8;                    { slot 1's centre: one indent, then half a mark }
  mid := 20 + 10;                 { row 1's middle }
  bmp := FG.Render;
  try
    AssertFalse('precondition: the box leaves the line out above the junction',
      IsRed(bmp, x, mid - 2));
  finally
    bmp.Free;
  end;
  FG.ShowTreeButtons := False;
  bmp := FG.Render;
  try
    AssertTrue('no box: the line comes down to the junction', IsRed(bmp, x, mid - 2));
    AssertTrue('and meets the stub there', IsRed(bmp, x, mid));
  finally
    bmp.Free;
  end;
end;

{ ---- T3 (#350) ---- }

{ the lines a tree view's token names, as TyTreeLinesKind reads it (guides for anything else) }
function TvLines(const AText: string): TTyGridTreeLines;
begin
  if SameText(Trim(AText), 'classic') then Result := tlClassic
  else if SameText(Trim(AText), 'none') then Result := tlNone
  else Result := tlGuides;
end;

function SamePixel(const A, B: TBGRAPixel): Boolean;
begin
  Result := (A.red = B.red) and (A.green = B.green) and (A.blue = B.blue);
end;

{ Breaks when the base theme stops giving the grid's tree tokens the tree view's values
  (themes/light.tycss: --grid-tree-* as var(--treeview-*)), or when a theme's own value for
  the grid no longer wins over them. }
procedure TTyGridTree2Test.TestTheBaseThemeGivesTheGridTheTreeViewsTokens;
begin
  MakeTree([0, 1, 1]);
  AssertEquals('the tree view''s lines', 'guides', FG.StyleToken('--grid-tree-lines', ''));
  AssertEquals(Ord(tlGuides), Ord(FG.LinesInForce));
  AssertEquals('its style', 'solid', FG.StyleToken('--grid-tree-lines-style', ''));
  AssertEquals('its expander', 'chevron', FG.StyleToken('--grid-tree-expander', ''));
  FCtl.LoadThemeCss(BaseCss + ':root { --treeview-lines: classic; ' +
    '--treeview-lines-style: dotted; --treeview-expander: plus-minus; }');
  AssertEquals('a theme that changes the tree view changes the grid', Ord(tlClassic),
    Ord(FG.LinesInForce));
  AssertEquals('dotted', FG.StyleToken('--grid-tree-lines-style', ''));
  AssertTrue(FG.Boxed);
  FCtl.LoadThemeCss(BaseCss + ':root { --treeview-lines: classic; --grid-tree-lines: none; }');
  AssertEquals('a theme''s word for the grid itself wins', Ord(tlNone), Ord(FG.LinesInForce));
end;

{ Breaks when, under some theme or skin, the grid's tree column draws other lines, another
  dash, another expander, another root level or another colour than a tree view does there. }
procedure TTyGridTree2Test.TestEverySkinGivesTheGridTheTreeViewsLook;
var
  c: TTyStyleController;
  tv: TTv2Access;
  names: TStringArray;
  i, m: Integer;
  bad: TStringList;

  procedure Check(const AWhere: string);
  var gc, tc: TBGRAPixel;
  begin
    if Ord(FG.LinesInForce) <> Ord(TvLines(tv.StyleToken('--treeview-lines', 'guides'))) then
      bad.Add(AWhere + ': lines ' + FG.StyleToken('--grid-tree-lines', '?') + ' / ' +
        tv.StyleToken('--treeview-lines', 'guides'));
    if not SameText(Trim(FG.StyleToken('--grid-tree-lines-style', 'solid')),
                    Trim(tv.StyleToken('--treeview-lines-style', 'solid'))) then
      bad.Add(AWhere + ': style');
    if FG.Boxed <> SameText(Trim(tv.StyleToken('--treeview-expander', 'chevron')), 'plus-minus') then
      bad.Add(AWhere + ': expander');
    if FG.ShowTreeRoot <> tv.ShowRoot then bad.Add(AWhere + ': root');
    gc := FG.LineColour;
    tc := tv.LineColour;
    if not SamePixel(gc, tc) then
      bad.Add(Format('%s: colour %d,%d,%d / %d,%d,%d',
        [AWhere, gc.red, gc.green, gc.blue, tc.red, tc.green, tc.blue]));
  end;

begin
  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  AssertTrue('precondition: the skins are there', Length(names) > 2);
  c := TTyStyleController.Create(nil);
  bad := TStringList.Create;
  try
    MakeTree([0, 1, 2, 1]);
    FG.Controller := c;
    tv := TTv2Access.Create(FForm);
    tv.Controller := c;
    Check('default light');
    c.Mode := 'dark';
    Check('default dark');
    for i := 0 to High(names) do
    begin
      c.ThemeName := names[i];
      for m := 0 to 1 do
      begin
        if m = 0 then c.Mode := 'light' else c.Mode := 'dark';
        Check(names[i] + ' ' + c.Mode);
      end;
    end;
    AssertEquals('the grid differs from the tree view:' + LineEnding + bad.Text, 0, bad.Count);
    FG.Controller := FCtl;
    tv.Controller := FCtl;
  finally
    bad.Free;
    c.Free;
  end;
end;

{ Breaks when the classic skin's grid tree draws its lines, its boxes or its roots other than a
  tree view does there: every red pixel of the indent slots, row by row, measured from the
  start of the first slot (a tree view starts its slots after --treeview-margin). Batch 1's
  grid joined its roots with a line of their own; the tree view never did. }
procedure TTyGridTree2Test.TestAClassicGridTreeIsDrawnAsATreeViewIs;
const
  ROWS = 5;
  W = 3 * 16;                       { three levels of slots }
var
  tv: TTv2Access;
  a, a1: TTyTreeNodeItem;
  gb, tb: TBGRABitmap;
  tTop: array[0..ROWS - 1] of Integer;
  gx0, tx0, r, dx, dy, y, miss, gTop: Integer;
  part: TTyTreeHitPart;
  n, last: PTyTreeNode;
  first: string;
begin
  TyRegisterBuiltinThemes;
  FCtl.ThemeName := 'classic';
  MakeTree([0, 1, 2, 1, 0]);
  TTyColumn(FG.Header.Columns.Items[0]).Width := 200;
  FG.GridLineStyle := glsNone;      { a grid line on a row's last pixel row would hide the lines' }
  FG.StyleOverride := '--grid-tree-lines-color: #ff0000';
  tv := TTv2Access.Create(FForm);
  tv.Controller := FCtl;
  tv.Font.PixelsPerInch := 96;
  tv.SetBounds(0, 0, 300, 200);
  tv.DefaultNodeHeight := 20;
  tv.Indent := 16;
  tv.ShowRoot := True;
  tv.StyleOverride := '--treeview-lines-color: #ff0000';
  a := tv.Items.AddChild(nil, 'n0');
  a1 := tv.Items.AddChild(a, 'n1');
  tv.Items.AddChild(a1, 'n2');
  tv.Items.AddChild(a, 'n3');
  tv.Items.AddChild(nil, 'n4');
  a.Expanded := True;
  a1.Expanded := True;
  AssertEquals('precondition: the skin''s lines', 'classic', FG.StyleToken('--grid-tree-lines', ''));

  { the tree view's row tops, and the first slot's start: row 0's expander }
  r := -1;
  last := nil;
  for y := 0 to tv.Height - 1 do
  begin
    n := tv.GetNodeAtPoint(tv.Width div 2, y, part);
    if (n <> nil) and (n <> last) then
    begin
      Inc(r);
      last := n;
      if r < ROWS then tTop[r] := y;
    end;
  end;
  AssertTrue('precondition: the tree view shows five rows', r >= ROWS - 1);
  tx0 := -1;
  for dx := 0 to tv.Width - 1 do
    if (tv.GetNodeAtPoint(dx, tTop[0] + 4, part) <> nil) and (part = hpButton) then
    begin
      tx0 := dx;
      Break;
    end;
  AssertTrue('precondition: row 0 has an expander', tx0 >= 0);
  gx0 := FG.MarkRect(0).Left;

  gb := FG.Render;
  tb := tv.RenderBmp;
  try
    miss := 0;
    first := '';
    for r := 0 to ROWS - 1 do
    begin
      gTop := FG.CellVisibleRect(0, r).Top;
      for dy := 0 to 19 do
        for dx := 0 to W - 1 do
          if IsRed(gb, gx0 + dx, gTop + dy) <> IsRed(tb, tx0 + dx, tTop[r] + dy) then
          begin
            Inc(miss);
            if first = '' then
              first := Format('row %d, x %d, y %d: grid %s, tree view %s', [r, dx, dy,
                BoolToStr(IsRed(gb, gx0 + dx, gTop + dy), 'red', 'not'),
                BoolToStr(IsRed(tb, tx0 + dx, tTop[r] + dy), 'red', 'not')]);
          end;
    end;
    AssertTrue('precondition: there are lines to compare', RedIn(gb) > 20);
    AssertEquals('pixels that differ; the first: ' + first, 0, miss);
  finally
    tb.Free;
    gb.Free;
  end;
end;

{ Breaks when classic draws a root's own elbow again: a line from the row above, a stub to
  its content or on down to the next root, in the root's own row -- in the string grid or in a
  draw grid (the base grid's tree lines). }
procedure TTyGridTree2Test.TestARootHasNoLineOfItsOwn;
var
  bmp: TBGRABitmap;
  band: TRect;
  D: TDrawTree;
  c: TTyColumn;
begin
  MakeTree([0, 1, 1, 0, 1, 0]);
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-color: #ff0000';
  bmp := FG.Render;
  try
    AssertEquals('root row 0', 0, RedInRect(bmp, FG.CellVisibleRect(0, 0)));
    AssertEquals('root row 3', 0, RedInRect(bmp, FG.CellVisibleRect(0, 3)));
    AssertEquals('root row 5, the last', 0, RedInRect(bmp, FG.CellVisibleRect(0, 5)));
    band := FG.CellVisibleRect(0, 1);
    AssertTrue('a child keeps its elbow', IsRed(bmp, band.Left + 16 + 8,
      band.Top + (band.Bottom - band.Top) div 2));
    AssertTrue('and its root''s line, which goes on to the next root',
      IsRed(bmp, band.Left + 8, band.Top + 2));
  finally
    bmp.Free;
  end;

  D := TDrawTree.Create(FForm);
  D.Parent := FForm;
  D.Controller := FCtl;
  D.Font.PixelsPerInch := 96;
  D.SetBounds(0, 0, 300, 200);
  c := D.Header.Columns.Add as TTyColumn;
  c.Width := 200;
  D.Header.Options := D.Header.Options - [hoVisible];
  D.DefaultRowHeight := 20;
  D.RowCount := 3;
  SetLength(FLevels, 3);
  FLevels[0] := 0; FLevels[1] := 1; FLevels[2] := 0;
  D.SetLevels(@LevelFromArray);
  D.SetTree(0);
  D.SetIndent(16);
  D.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-color: #ff0000';
  bmp := D.Render;
  try
    AssertEquals('a draw grid''s first root', 0, RedInRect(bmp, D.CellVisibleRect(0, 0)));
    AssertEquals('and its second', 0, RedInRect(bmp, D.CellVisibleRect(0, 2)));
    band := D.CellVisibleRect(0, 1);
    AssertTrue('precondition: its child has its elbow', IsRed(bmp, band.Left + 16 + 8,
      band.Top + (band.Bottom - band.Top) div 2));
  finally
    bmp.Free;
  end;
end;

{ Breaks when the lines take the grid lines' colour again, or ignore --treeview-lines-color
  or the grid's own --grid-tree-lines-color. }
procedure TTyGridTree2Test.TestTheLineColourIsTheTreeViewsUnlessSet;
var
  bmp: TBGRABitmap;
  band: TRect;
  p: TBGRAPixel;
begin
  FCtl.LoadThemeCss(BaseCss + 'TyTreeView { border-color: #0000FF; } ' +
    'TyGridLine { background: #00FF00; }');
  MakeTree([0, 1, 2]);
  FG.TreeLines := tlGuides;
  band := FG.CellVisibleRect(0, 2);
  bmp := FG.Render;
  try
    p := bmp.GetPixel(band.Left + 8, band.Top + 2);
    AssertTrue(Format('a tree view''s border colour, not the grid lines'' (%d,%d,%d)',
      [p.red, p.green, p.blue]), (p.blue > 200) and (p.red < 60) and (p.green < 60));
  finally
    bmp.Free;
  end;
  FCtl.LoadThemeCss(BaseCss + ':root { --treeview-lines-color: #FF00FF; } ' +
    'TyTreeView { border-color: #0000FF; }');
  p := FG.LineColour;
  AssertTrue(Format('the tree view''s lines colour (%d,%d,%d)', [p.red, p.green, p.blue]),
    (p.red > 200) and (p.blue > 200) and (p.green < 60));
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-color: #ff0000';
  p := FG.LineColour;
  AssertTrue(Format('the grid''s own (%d,%d,%d)', [p.red, p.green, p.blue]),
    (p.red > 200) and (p.blue < 60) and (p.green < 60));
end;

{ Breaks when the default stops drawing the tree view's guides, or tlNone draws a line. }
procedure TTyGridTree2Test.TestTreeLinesNoneGivesTheOldLook;
var
  bmp: TBGRABitmap;
begin
  MakeTree([0, 1, 2, 1, 0, 1]);
  FG.StyleOverride := '--grid-tree-lines-color: #ff0000';
  bmp := FG.Render;
  try
    AssertTrue('by default the tree view''s guides', RedIn(bmp) > 20);
  finally
    bmp.Free;
  end;
  FG.TreeLines := tlNone;
  bmp := FG.Render;
  try
    AssertEquals('tlNone: none', 0, RedIn(bmp));
  finally
    bmp.Free;
  end;
end;

{ ---- T2 (#348) ---- }

function TTyGridTree2Test.MakeKeyTree(const AKeys, AParents: array of string): TTree2Grid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TTree2Grid.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.DoubleBuffered := False;
  Result.SetBounds(0, 0, 400, 300);
  for i := 0 to 4 do
  begin
    c := Result.Header.Columns.Add as TTyColumn;
    c.Width := 70;
  end;
  Result.Header.Options := Result.Header.Options - [hoVisible];
  Result.DefaultRowHeight := 20;
  Result.RowCount := Length(AKeys);
  for i := 0 to High(AKeys) do
  begin
    Result.Cells[0, i] := 'n' + IntToStr(i);
    Result.Cells[2, i] := AKeys[i];
    Result.Cells[3, i] := AParents[i];
  end;
  Result.TreeKeyColumn := 2;
  Result.TreeParentColumn := 3;
  Result.TreeColumn := 0;
  FG := Result;
end;

function TTyGridTree2Test.Shown: string;
var p: Integer;
begin
  Result := '';
  for p := 0 to FG.DisplayRowCount - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + IntToStr(FG.DisplayRow(p));
  end;
end;

function TTyGridTree2Test.Parents: string;
var r: Integer;
begin
  Result := '';
  for r := 0 to FG.RowCount - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + IntToStr(FG.NodeParent(r));
  end;
end;

function TTyGridTree2Test.Levels: string;
var r: Integer;
begin
  Result := '';
  for r := 0 to FG.RowCount - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + IntToStr(FG.NodeLevelOf(r));
  end;
end;

{ Breaks when the key and parent columns are not read (the levels still come from
  OnGetNodeLevel, here unassigned: every row a root), or the order shown is the data's
  instead of the forest's pre-order with siblings in data order. }
procedure TTyGridTree2Test.TestKeysBuildTheTreeFromRowsInAnyOrder;
begin
  { rows: 0 C (under B), 1 A (root), 2 B (under A), 3 D (under A), 4 E (under C) }
  MakeKeyTree(['C', 'A', 'B', 'D', 'E'], ['B', '', 'A', 'A', 'C']);
  AssertEquals('parents', '2,-1,1,1,0', Parents);
  AssertEquals('levels', '2,0,1,1,3', Levels);
  AssertEquals('A, its children B (with C, E under it) and D', '1,2,0,4,3', Shown);
  AssertEquals('child counts', 2, FG.NodeChildCount(1));
  AssertTrue('B has a sibling after it', FG.NodeHasNextSibling(2));
  AssertFalse('D has none', FG.NodeHasNextSibling(3));
  AssertTrue(FG.NodeHasChildren(0));
  AssertFalse(FG.NodeHasChildren(4));
end;

{ Breaks when a row whose parent is empty or names no row is not a root (lost, or hung under
  some other row). }
procedure TTyGridTree2Test.TestAnOrphanAndAnEmptyParentAreRoots;
begin
  MakeKeyTree(['A', 'B', 'C', 'D'], ['', 'nobody', 'A', '']);
  AssertEquals('-1,-1,0,-1', Parents);
  AssertEquals('every row shown', '0,2,1,3', Shown);
end;

{ Breaks when a row that names itself as its parent is not a root. }
procedure TTyGridTree2Test.TestASelfParentIsARoot;
begin
  MakeKeyTree(['A', 'B', 'C'], ['A', 'A', 'B']);
  AssertEquals('-1,0,1', Parents);
  AssertEquals('0,1,2', Levels);
end;

{ Breaks when a loop of parents hangs the build, loses its rows, or leaves one of them under
  another: each row in the loop is a root, and what hangs off the loop stays under its row. }
procedure TTyGridTree2Test.TestRowsInALoopAreShownAsRoots;
begin
  { A -> C, B -> A, C -> B: a 3-cycle; D under A; E -> E}
  MakeKeyTree(['A', 'B', 'C', 'D', 'E'], ['C', 'A', 'B', 'A', 'E']);
  AssertEquals('the loop broken at every row of it', '-1,-1,-1,0,-1', Parents);
  AssertEquals('0,0,0,1,0', Levels);
  AssertEquals('no row lost', 5, FG.DisplayRowCount);
  AssertEquals('0,3,1,2,4', Shown);
end;

{ Breaks when children of a key that two rows share attach to the second row. }
procedure TTyGridTree2Test.TestTwoRowsWithOneKeyTakeChildrenOnTheFirst;
begin
  MakeKeyTree(['X', 'Y', 'X', 'Z'], ['', '', 'Y', 'X']);
  AssertEquals('Z under the first X; the second X under Y', '-1,-1,1,0', Parents);
  AssertEquals('0,3,1,2', Shown);
end;

{ Breaks when an edit of a key or parent cell leaves the tree and its order as they were. }
procedure TTyGridTree2Test.TestEditingAKeyOrAParentRebuildsTheTree;
begin
  MakeKeyTree(['A', 'B', 'C'], ['', 'A', 'A']);
  AssertEquals('0,1,2', Shown);
  FG.Cells[3, 2] := 'B';                  { C moves under B }
  AssertEquals('C under B now', 1, FG.NodeParent(2));
  AssertEquals(2, FG.NodeLevelOf(2));
  FG.Cells[3, 0] := 'C';                  { A under C: a loop A -> C -> B -> A }
  AssertEquals('the loop shows each as a root', '-1,-1,-1', Parents);
  FG.Cells[3, 0] := '';
  FG.Cells[2, 1] := 'Q';                  { B's key changes: C's parent B names nobody }
  AssertEquals('-1,0,-1', Parents);
  AssertEquals('0,1,2', Shown);
  FG.Cells[3, 1] := '';
  FG.Cells[3, 0] := 'C';                  { A now under C, which comes after it }
  AssertEquals('the roots B and C, A under C', '1,2,0', Shown);
end;

{ Breaks when a filter forgets that a key tree's rows are not in pre-order: the ancestors of a
  match that come after it in the data are not shown (tfmWithAncestors), or the descendants of
  a match that come before it (tfmFullBranch). }
procedure TTyGridTree2Test.TestAFilterShowsAncestorsAndBranchesOfAKeyTree;
begin
  { every row before its parent in the data: 0 K (under L), 1 L (under M), 2 M (under R),
    3 R (a root), 4 S (a root) }
  MakeKeyTree(['K', 'L', 'M', 'R', 'S'], ['L', 'M', 'R', '', '']);
  FG.Cells[4, 0] := 'hit';
  FG.SetColumnFilter(4, 'hit');
  AssertEquals('the match and every ancestor, in tree order', '3,2,1,0', Shown);
  FG.TreeFilterMode := tfmMatchOnly;
  AssertEquals('0', Shown);
  FG.TreeFilterMode := tfmWithAncestors;
  FG.SetColumnFilter(4, '');
  FG.Cells[4, 0] := '';
  FG.Cells[4, 2] := 'hit';
  FG.SetColumnFilter(4, 'hit');
  AssertEquals('M and its root', '3,2', Shown);
  FG.TreeFilterMode := tfmFullBranch;
  AssertEquals('and its whole branch, which comes before it in the data', '3,2,1,0', Shown);
end;

{ Breaks when a sort of a key tree takes rows away from under their parents. }
procedure TTyGridTree2Test.TestASortKeepsAKeyTreesRowsUnderTheirParents;
var
  p, r, q: Integer;
  seen: string;
begin
  MakeKeyTree(['C', 'A', 'B', 'D', 'E', 'F'], ['B', '', 'A', 'A', 'C', '']);
  FG.Cells[4, 0] := '3'; FG.Cells[4, 1] := '9'; FG.Cells[4, 2] := '5';
  FG.Cells[4, 3] := '1'; FG.Cells[4, 4] := '7'; FG.Cells[4, 5] := '2';
  FG.SortKind := gskNumber;
  FG.SortByColumn(4, sdAscending);
  AssertEquals('F (2) before A (9); under A, D (1) before B (5)', '5,1,3,2,0,4', Shown);
  { every row's parent is shown before it }
  seen := ',';
  for p := 0 to FG.DisplayRowCount - 1 do
  begin
    r := FG.DisplayRow(p);
    q := FG.NodeParent(r);
    if q >= 0 then
      AssertTrue(Format('row %d after its parent %d', [r, q]), Pos(',' + IntToStr(q) + ',', seen) > 0);
    seen := seen + IntToStr(r) + ',';
  end;
end;

{ Breaks when ExpandNode / CollapseNode with ARecursive take the rows after the node in the
  data for its subtree -- a key tree's subtree is anywhere in the data. }
procedure TTyGridTree2Test.TestRecursiveExpandAndCollapseReachAKeyTreesSubtree;
begin
  { 0 C (under B), 1 A, 2 B (under A), 3 E (under C), 4 Z (root), 5 Y (under Z) }
  MakeKeyTree(['C', 'A', 'B', 'E', 'Z', 'Y'], ['B', '', 'A', 'C', '', 'Z']);
  FG.CollapseNode(1, True);
  AssertTrue('A', FG.NodeCollapsed(1));
  AssertTrue('B, after A in the data', FG.NodeCollapsed(2));
  AssertTrue('C, before A in the data', FG.NodeCollapsed(0));
  AssertFalse('Z is not under A', FG.NodeCollapsed(4));
  AssertEquals('1,4,5', Shown);
  FG.ExpandNode(1, True);
  AssertFalse(FG.NodeCollapsed(1));
  AssertFalse(FG.NodeCollapsed(2));
  AssertFalse(FG.NodeCollapsed(0));
  AssertEquals('1,2,0,3,4,5', Shown);
end;

{ Breaks when RowCollapsedByTree takes row 0 for a root (it is one only when the rows are in
  tree order). }
procedure TTyGridTree2Test.TestRowZeroCanBeHiddenUnderItsParent;
begin
  MakeKeyTree(['C', 'A'], ['A', '']);
  FG.ToggleNode(1);
  AssertTrue('row 0 is under the collapsed A', FG.RowCollapsedByTree(0));
  AssertEquals('1', Shown);
end;

{ Breaks when a key tree's collapsed flag stays on its row number instead of its row when
  rows come and go. }
procedure TTyGridTree2Test.TestAKeyTreesCollapsedFlagFollowsItsRow;
begin
  MakeKeyTree(['C', 'A', 'B'], ['B', '', 'A']);
  FG.ToggleNode(2);
  AssertTrue(FG.NodeCollapsed(2));
  FG.InsertRow(0);
  AssertTrue('B is row 3 now, still collapsed', FG.NodeCollapsed(3));
  AssertEquals('n2', FG.Cells[0, 3]);
  AssertEquals('the new row is a root; C stays hidden', '0,2,3', Shown);
end;

{ Breaks when a column inserted or deleted in front of the key or parent column leaves them
  naming the wrong column. }
procedure TTyGridTree2Test.TestTheKeyColumnsFollowTheirColumns;
begin
  MakeKeyTree(['C', 'A'], ['A', '']);
  { levels the other way round, for when the keys no longer make the tree }
  FG.Cells[1, 0] := '0';
  FG.Cells[1, 1] := '1';
  FG.OnGetNodeLevel := @LevelFromCell;
  AssertEquals('the keys make the tree, not OnGetNodeLevel', -1, FG.NodeParent(1));
  FG.InsertColumn(1);
  AssertEquals(3, FG.TreeKeyColumn);
  AssertEquals(4, FG.TreeParentColumn);
  AssertEquals('still a tree', 1, FG.NodeParent(0));
  FG.DeleteColumn(3);
  AssertEquals('the key column went', -1, FG.TreeKeyColumn);
  AssertEquals(3, FG.TreeParentColumn);
  FG.Cells[1, 0] := '0';
  FG.Cells[1, 1] := '1';
  AssertEquals('no tree from keys now: OnGetNodeLevel''s', 0, FG.NodeParent(1));
  AssertEquals(-1, FG.NodeParent(0));
end;

{ Breaks when TreeKeyColumn / TreeParentColumn set on a tree that is shown leave its order as
  it was. }
procedure TTyGridTree2Test.TestSettingTheKeyColumnsOnAShownTreeReordersIt;
begin
  MakeKeyTree(['C', 'A', 'B'], ['B', '', 'A']);
  FG.TreeParentColumn := -1;
  AssertEquals('no tree from keys: every row a root, in data order', '0,1,2', Shown);
  FG.TreeParentColumn := 3;
  AssertEquals('A, B under it, C under B', '1,2,0', Shown);
  FG.TreeKeyColumn := -1;
  AssertEquals('0,1,2', Shown);
end;

procedure TTyGridTree2Test.KeyText(Sender: TObject; ACol, ARow: Integer; var AText: string);
begin
  { rows 0 C (under A) and 1 A, given by the host }
  if ACol = 2 then
    if ARow = 0 then AText := 'C' else AText := 'A';
  if (ACol = 3) and (ARow = 0) then AText := 'A';
end;

{ Breaks when the keys are read from the stored cells only, not as the grid reads a cell's
  text (OnGetCellText first, as a filter and a sort read it). }
procedure TTyGridTree2Test.TestTheKeysAreTheCellsTextAsTheHostGivesIt;
begin
  MakeKeyTree(['', ''], ['', '']);
  FG.OnGetCellText := @KeyText;
  FG.TreeChanged;
  AssertEquals('C under A', 1, FG.NodeParent(0));
  AssertEquals('1,0', Shown);
end;

{ Breaks when TreeKeyColumn / TreeParentColumn do not stream, or stream their default. }
procedure TTyGridTree2Test.TestTheKeyColumnsStream;
var
  ms: TMemoryStream;
  src, dst: TTreeHostForm;
  txt: TStringStream;
begin
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  src := TTreeHostForm.CreateNew(nil);
  dst := TTreeHostForm.CreateNew(nil);
  try
    src.Name := 'TreeHost1';
    src.Grid := TTyStringGrid.Create(src);
    src.Grid.Name := 'Grid';
    src.Grid.Parent := src;
    AssertEquals(-1, src.Grid.TreeKeyColumn);
    AssertEquals(-1, src.Grid.TreeParentColumn);
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    AssertEquals('the default is not written', 0, Pos('TreeKeyColumn', txt.DataString));
    AssertEquals(0, Pos('TreeParentColumn', txt.DataString));
    src.Grid.TreeKeyColumn := 2;
    src.Grid.TreeParentColumn := 3;
    ms.Clear;
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertEquals('round trip', 2, dst.Grid.TreeKeyColumn);
    AssertEquals(3, dst.Grid.TreeParentColumn);
  finally
    dst.Free;
    src.Free;
    txt.Free;
    ms.Free;
  end;
end;

{ Breaks when the cursor set on a hidden row of a key tree does not open its ancestors, or
  Alt+Left does not go to the parent. }
procedure TTyGridTree2Test.TestRevealAndKeysWorkInAKeyTree;
begin
  MakeKeyTree(['C', 'A', 'B'], ['B', '', 'A']);
  FG.ReadOnly := True;
  FG.Row := 1;
  FG.CollapseNode(1, True);
  AssertEquals('1', Shown);
  FG.Row := 0;
  AssertEquals('C''s ancestors opened', '1,2,0', Shown);
  FG.Col := 0;
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('Alt+Left on a leaf: its parent', 2, FG.Row);
end;

{ Breaks when building a key tree is not about linear: a hundred thousand rows in random order,
  with loops, self-parents, duplicate and empty keys among them, are built and shown, every
  row, in well under a second. The time is written to the output. }
procedure TTyGridTree2Test.TestAHundredThousandRowsInRandomOrderBuildFast;
const
  N = 100000;
var
  perm, parentOf: array of Integer;
  i, j, cnt: Integer;
  t50, t100: QWord;
  c: TTyColumn;

  { ACount rows: node k in row perm[k], the rows shuffled }
  function Build(ACount: Integer): QWord;
  var k, t: Integer;
  begin
    SetLength(perm, ACount);
    for k := 0 to ACount - 1 do perm[k] := k;
    for k := ACount - 1 downto 1 do
    begin
      j := Random(k + 1);
      t := perm[k]; perm[k] := perm[j]; perm[j] := t;
    end;
    FreeAndNil(FG);
    FG := TTree2Grid.Create(FForm);
    FG.Parent := FForm;
    FG.Controller := FCtl;
    FG.SetBounds(0, 0, 400, 300);
    FG.UndoLimit := 0;
    for k := 0 to 3 do
    begin
      c := FG.Header.Columns.Add as TTyColumn;
      c.Width := 80;
    end;
    FG.RowCount := ACount;
    { row perm[i] holds node i; node i's parent is node parentOf[i] (-1 for a root) }
    for k := 0 to ACount - 1 do
    begin
      FG.Cells[0, perm[k]] := 'n' + IntToStr(k);
      FG.Cells[1, perm[k]] := 'k' + IntToStr(k);
      if parentOf[k] >= 0 then FG.Cells[2, perm[k]] := 'k' + IntToStr(parentOf[k]);
    end;
    { trouble: loops of three, self-parents, a key two rows share, empty keys }
    for k := 0 to 49 do
    begin
      j := 100 + k * 997;
      FG.Cells[2, perm[j]] := 'k' + IntToStr(j + 2);
      FG.Cells[2, perm[j + 1]] := 'k' + IntToStr(j);
      FG.Cells[2, perm[j + 2]] := 'k' + IntToStr(j + 1);
      FG.Cells[2, perm[j + 500]] := 'k' + IntToStr(j + 500);
      FG.Cells[1, perm[j + 600]] := 'k' + IntToStr(j + 601);
      FG.Cells[1, perm[j + 700]] := '';
    end;
    FG.TreeKeyColumn := 1;
    FG.TreeParentColumn := 2;
    FG.TreeColumn := 0;
    { setting them built it once already; three builds more, timed }
    Result := GetTickCount64;
    for k := 1 to 3 do
    begin
      FG.TreeChanged;
      cnt := FG.DisplayRowCount;
    end;
    Result := (GetTickCount64 - Result) div 3;
    AssertEquals(Format('%d rows: every one shown', [ACount]), ACount, cnt);
  end;

begin
  RandSeed := 348;
  SetLength(parentOf, N);
  for i := 0 to N - 1 do
    if (i = 0) or (Random(100) = 0) then parentOf[i] := -1
    else parentOf[i] := Random(i);       { an earlier node: a tree, about log n deep }
  { and a chain four thousand deep, clear of the trouble above }
  for i := 60000 to 63999 do parentOf[i] := i - 1;
  t100 := Build(N);
  AssertEquals('the chain''s last node is 4000 levels below its first''s parent', 4000,
    FG.NodeLevelOf(perm[63999]) - FG.NodeLevelOf(perm[59999]));
  t50 := Build(N div 2);
  WriteLn(Format('[#348] key tree build: 100000 rows %d ms, 50000 rows %d ms', [t100, t50]));
  AssertTrue(Format('100000 rows in %d ms', [t100]), t100 < 1000);
  AssertTrue(Format('roughly linear: %d ms against %d ms', [t100, t50]), t100 <= 5 * t50 + 100);
end;

{ ---- T4 (#352) ---- }

const
  { 0 A, 1 A1, 2 A1a, 3 A1a1, 4 A1a2, 5 A1b, 6 A2, 7 A2a, 8 B, 9 B1: nodes with children are
    0 and 8 (level 0), 1 and 6 (level 1) and 2 (level 2); the level 3 rows are leaves }
  FOURLV: array[0..9] of Integer = (0, 1, 2, 3, 3, 2, 1, 2, 0, 1);
  FOURKEY: array[0..9] of string = ('A', 'A1', 'A1a', 'A1a1', 'A1a2', 'A1b', 'A2', 'A2a', 'B', 'B1');
  FOURPAR: array[0..9] of string = ('', 'A', 'A1', 'A1a', 'A1a', 'A1', 'A', 'A2', '', 'B');

procedure TTyGridTree2Test.CountCollapsed(Sender: TObject; ARow: Integer);
begin
  Inc(FEvents);
end;

function TTyGridTree2Test.CollapsedRows: string;
var r: Integer;
begin
  Result := '';
  for r := 0 to FG.RowCount - 1 do
    if FG.NodeCollapsed(r) then
    begin
      if Result <> '' then Result := Result + ',';
      Result := Result + IntToStr(r);
    end;
end;

{ the four-level tree in data order with its levels in column 1, TreeExpandedLevels set to
  AN before the tree column (as a form file sets it) }
procedure TTyGridTree2Test.MakeFourLevels(AN: Integer);
var
  i: Integer;
  c: TTyColumn;
begin
  FG := TTree2Grid.Create(FForm);
  FG.Parent := FForm;
  FG.Controller := FCtl;
  FG.Font.PixelsPerInch := 96;
  FG.SetBounds(0, 0, 400, 300);
  for i := 0 to 4 do
  begin
    c := FG.Header.Columns.Add as TTyColumn;
    c.Width := 70;
  end;
  FG.Header.Options := FG.Header.Options - [hoVisible];
  FG.DefaultRowHeight := 20;
  FG.TreeExpandedLevels := AN;
  FG.RowCount := Length(FOURLV);
  for i := 0 to High(FOURLV) do
  begin
    FG.Cells[0, i] := FOURKEY[i];
    FG.Cells[1, i] := IntToStr(FOURLV[i]);
  end;
  FG.OnGetNodeLevel := @LevelFromCell;
  FG.OnNodeCollapsed := @CountCollapsed;
  FG.TreeColumn := 0;
end;

{ Breaks when TreeExpandedLevels does not decide which nodes of a tree from OnGetNodeLevel
  start collapsed (a node of level N or deeper, with children), or when the start state is
  told as a collapse (no event: the nodes start so). }
procedure TTyGridTree2Test.TestExpandedLevelsDecideTheStartOfALevelTree;
const
  WANT: array[-1..3] of string = ('', '0,1,2,6,8', '1,2,6', '2', '');
  SHOWNROWS: array[-1..3] of string = ('0,1,2,3,4,5,6,7,8,9', '0,8', '0,1,6,8,9',
    '0,1,2,5,6,7,8,9', '0,1,2,3,4,5,6,7,8,9');
var
  n: Integer;
begin
  for n := -1 to 3 do
  begin
    FEvents := 0;
    MakeFourLevels(n);
    AssertEquals(Format('N = %d: shown', [n]), SHOWNROWS[n], Shown);
    AssertEquals(Format('N = %d: collapsed', [n]), WANT[n], CollapsedRows);
    AssertEquals('no event for a start state', 0, FEvents);
    FreeAndNil(FG);
  end;
end;

{ Breaks when the start states are not worked out for a tree from key and parent columns,
  whose rows are in any order. }
procedure TTyGridTree2Test.TestExpandedLevelsDecideTheStartOfAKeyTree;
const
  { the four-level tree's rows backwards }
  WANT: array[-1..3] of string = ('', '1,3,7,8,9', '3,7,8', '7', '');
var
  n, i: Integer;
  keys, pars: array of string;
begin
  SetLength(keys, 10);
  SetLength(pars, 10);
  for i := 0 to 9 do
  begin
    keys[i] := FOURKEY[9 - i];
    pars[i] := FOURPAR[9 - i];
  end;
  for n := -1 to 3 do
  begin
    MakeKeyTree(keys, pars);
    FG.TreeExpandedLevels := n;
    AssertEquals(Format('N = %d: collapsed', [n]), WANT[n], CollapsedRows);
    FreeAndNil(FG);
  end;
  MakeKeyTree(keys, pars);
  FG.TreeExpandedLevels := 1;
  AssertEquals('B with B1, then A with A2 and A1 closed', '1,0,9,3,8', Shown);
  FG.ToggleNode(3);                        { the user opens A2 }
  AssertFalse(FG.NodeCollapsed(3));
  FG.TreeParentColumn := -1;
  FG.TreeParentColumn := 3;
  AssertTrue('the parent column set again: the tree starts over', FG.NodeCollapsed(3));
end;

{ Breaks when a row added later starts as the rows there were (expanded) instead of as its
  level says, or when the nodes the user opened are closed again when the tree is read again. }
procedure TTyGridTree2Test.TestRowsAddedLaterFollowTheirLevel;
begin
  MakeFourLevels(2);
  AssertEquals('precondition', '2', CollapsedRows);
  FG.ToggleNode(2);                        { the user opens A1a }
  FG.ToggleNode(8);                        { and closes B, which the rows go in front of }
  { a level 3 node with a level 4 child, under A1a; and a level 1 node with a child, under A }
  FG.InsertRows(5, 2);
  FG.Cells[0, 5] := 'X'; FG.Cells[1, 5] := '3';
  FG.Cells[0, 6] := 'X1'; FG.Cells[1, 6] := '4';
  FG.InsertRows(10, 2);
  FG.Cells[0, 10] := 'Y'; FG.Cells[1, 10] := '1';
  FG.Cells[0, 11] := 'Y1'; FG.Cells[1, 11] := '2';
  AssertTrue('X (level 3) starts collapsed', FG.NodeCollapsed(5));
  AssertFalse('Y (level 1) starts expanded', FG.NodeCollapsed(10));
  AssertFalse('A1a stays as the user left it', FG.NodeCollapsed(2));
  AssertTrue('so does B, moved down', FG.NodeCollapsed(12));
  AssertEquals('X1 is hidden, Y1 is not; B1 neither', '0,1,2,3,4,5,7,8,9,10,11,12', Shown);
  { a leaf that gets a child starts as its level says as well: A1a2 (level 3) }
  FG.InsertRow(5);
  FG.Cells[0, 5] := 'A1a2x';
  FG.Cells[1, 5] := '4';
  AssertTrue('A1a2, a leaf until now', FG.NodeCollapsed(4));
end;

{ Breaks when a sort -- of the display or of the data -- puts a node's start state or the
  user's toggle on another row. }
procedure TTyGridTree2Test.TestTogglesStayWithTheirNodesThroughASort;
var
  r, n: Integer;
begin
  MakeFourLevels(1);
  for r := 0 to 9 do
  begin
    FG.Cells[2, r] := IntToStr(100 - r);
    FG.Cells[3, r] := IntToStr(100 - r);
  end;
  FG.ToggleNode(1);                        { the user opens A1 }
  AssertEquals('precondition', '2,6', CollapsedRows);
  FG.SortByColumn(2, sdAscending);
  AssertEquals('a sort of the display moves nothing', '2,6', CollapsedRows);
  FG.SortMode := gsmData;
  FG.SortByColumn(3, sdAscending);
  AssertTrue('precondition: the data moved', FG.Cells[0, 1] <> 'A1');
  n := 0;
  for r := 0 to FG.RowCount - 1 do
  begin
    if FG.NodeCollapsed(r) then Inc(n);
    if (FG.Cells[0, r] = 'A1a') or (FG.Cells[0, r] = 'A2') then
      AssertTrue(FG.Cells[0, r] + ' still collapsed', FG.NodeCollapsed(r));
    if FG.Cells[0, r] = 'A1' then
      AssertFalse('A1 still open, where it went', FG.NodeCollapsed(r));
  end;
  AssertEquals('no other node collapsed', 2, n);
end;

{ Breaks when rows loaded again (RowCount from 0, a CSV load) keep the states of the rows
  that were there instead of starting as their levels say. }
procedure TTyGridTree2Test.TestRowsLoadedAgainStartOver;
var
  i: Integer;
  csv: string;
begin
  MakeFourLevels(1);
  FG.ToggleNode(1);
  FG.ToggleNode(2);
  AssertEquals('precondition: the user''s', '6', CollapsedRows);
  FG.RowCount := 0;
  FG.RowCount := Length(FOURLV);
  for i := 0 to High(FOURLV) do
  begin
    FG.Cells[0, i] := FOURKEY[i];
    FG.Cells[1, i] := IntToStr(FOURLV[i]);
  end;
  AssertEquals('RowCount from 0: as the levels say', '1,2,6', CollapsedRows);
  FG.ToggleNode(1);
  csv := '';
  for i := 0 to High(FOURLV) do
    csv := csv + FOURKEY[i] + ',' + IntToStr(FOURLV[i]) + LineEnding;
  FG.LoadFromCSVText(csv, ',', False, -1, 0, False, False);
  AssertEquals('a CSV load: as the levels say', '1,2,6', CollapsedRows);
end;

{ Breaks when TreeExpandedLevels does not stream, or a form that sets it loads its tree
  without the start states (they are worked out when the rows come, after the load). }
procedure TTyGridTree2Test.TestExpandedLevelsStreamAndApplyAfterTheLoad;
var
  ms: TMemoryStream;
  src, dst: TTreeHostForm;
  txt: TStringStream;
  i: Integer;
  c: TTyColumn;
begin
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  src := TTreeHostForm.CreateNew(nil);
  dst := TTreeHostForm.CreateNew(nil);
  try
    src.Name := 'TreeHost1';
    src.Grid := TTyStringGrid.Create(src);
    src.Grid.Name := 'Grid';
    src.Grid.Parent := src;
    AssertEquals(-1, src.Grid.TreeExpandedLevels);
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    AssertEquals('the default is not written', 0, Pos('TreeExpandedLevels', txt.DataString));
    src.Grid.TreeExpandedLevels := 1;
    src.Grid.TreeColumn := 0;
    ms.Clear;
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertEquals('round trip', 1, dst.Grid.TreeExpandedLevels);
    { the host fills the grid after the load }
    dst.Grid.Controller := FCtl;
    for i := 0 to 1 do
    begin
      c := dst.Grid.Header.Columns.Add as TTyColumn;
      c.Width := 80;
    end;
    dst.Grid.RowCount := Length(FOURLV);
    for i := 0 to High(FOURLV) do
    begin
      dst.Grid.Cells[0, i] := FOURKEY[i];
      dst.Grid.Cells[1, i] := IntToStr(FOURLV[i]);
    end;
    dst.Grid.OnGetNodeLevel := @LevelFromCell;
    AssertEquals('as the levels say', 5, dst.Grid.DisplayRowCount);
    AssertTrue(dst.Grid.NodeCollapsed(1));
    AssertFalse(dst.Grid.NodeCollapsed(0));
  finally
    dst.Free;
    src.Free;
    txt.Free;
    ms.Free;
  end;
end;

{ Breaks when TreeExpandedLevels set on a tree that is shown does not apply to it, -1
  included (everything expanded), or when it collapses a root that --grid-tree-root: 0 keeps
  open. }
procedure TTyGridTree2Test.TestSettingTheLevelsOnAShownTreeAppliesThem;
begin
  MakeFourLevels(-1);
  AssertEquals('', CollapsedRows);
  FG.TreeExpandedLevels := 2;
  AssertEquals('2', CollapsedRows);
  FG.ToggleNode(6);
  FG.TreeExpandedLevels := 1;
  AssertEquals('from scratch: the user''s toggle too', '1,2,6', CollapsedRows);
  FG.TreeExpandedLevels := -1;
  AssertEquals('-1: all expanded', '', CollapsedRows);
  FG.ShowTreeRoot := False;
  FG.TreeExpandedLevels := 0;
  AssertEquals('the roots stay open under --grid-tree-root: 0', '1,2,6', CollapsedRows);
  FG.ShowTreeRoot := True;
  FG.TreeExpandedLevels := 1;
  FG.ToggleNode(1);
  AssertEquals('precondition', '2,6', CollapsedRows);
  FG.TreeColumn := 1;
  AssertEquals('the tree moved to another column: the same tree', '2,6', CollapsedRows);
  FG.TreeColumn := -1;
  FG.TreeColumn := 0;
  AssertEquals('a tree again: it starts over', '1,2,6', CollapsedRows);
end;

{ Breaks when code that asks a node for the state it already has leaves it to
  TreeExpandedLevels (SetNodeState settles it either way), or when a settled mark stays on its
  row number while the rows before it go. }
procedure TTyGridTree2Test.TestANodeCodeDecidedKeepsItsState;
begin
  MakeFourLevels(1);
  FG.CollapseNode(6);                      { A2: collapsed already, by its level }
  FG.ExpandNode(0);                        { A: expanded already }
  FG.Cells[1, 6] := '0';                   { A2 a root now: its level would open it }
  AssertTrue('A2 stays as code asked', FG.NodeCollapsed(6));
  FG.Cells[1, 6] := '1';
  FG.ToggleNode(6);                        { open A2 }
  FG.DeleteRow(3);                         { a leaf in front of it goes }
  AssertEquals('A2', FG.Cells[0, 5]);
  AssertFalse('A2 still open on its new row', FG.NodeCollapsed(5));
end;

{ Breaks when RowCollapsedByTree or ExpandAllNodes trust the count of collapsed nodes before
  the start states are worked out for the tree as it is now: a node that has just got
  children starts collapsed, and the count still says none. }
procedure TTyGridTree2Test.TestTheQuestionsThatCountTheCollapsedAskTheStartFirst;
begin
  MakeFourLevels(3);
  AssertEquals('precondition: the level 3 nodes are leaves', '', CollapsedRows);
  FG.Cells[1, 5] := '4';                   { A1b under A1a2 (level 3) }
  AssertTrue('A1b is hidden under A1a2, which starts collapsed', FG.RowCollapsedByTree(5));
  FG.Cells[1, 4] := '4';                   { A1a2 under A1a1 (level 3) now }
  FG.ExpandAllNodes;
  AssertFalse('A1a1 started collapsed, and ExpandAllNodes opened it', FG.NodeCollapsed(3));
end;

{ ---- review of batch 2 ---- }

procedure TTree2HostForm.LevelOfRow(Sender: TObject; ARow: Integer; var ALevel: Integer);
begin
  if (ARow >= 0) and (ARow <= High(FOURLV)) then ALevel := FOURLV[ARow];
end;

procedure TTyGridTree2Test.HasFromNextRow(Sender: TObject; ARow: Integer; var AHas: Boolean);
var g: TTyStringGrid;
begin
  Inc(FHasCalls);
  g := TTyStringGrid(Sender);
  AHas := (ARow + 1 < g.RowCount)
    and (StrToIntDef(g.Cells[1, ARow + 1], 0) > StrToIntDef(g.Cells[1, ARow], 0));
end;

procedure TTyGridTree2Test.HasLazy(Sender: TObject; ARow: Integer; var AHas: Boolean);
var g: TTyStringGrid;
begin
  { children not loaded yet ('lazy' in column 2), or loaded below it }
  Inc(FHasCalls);
  g := TTyStringGrid(Sender);
  AHas := (g.Cells[2, ARow] = 'lazy') or ((ARow + 1 < g.RowCount)
    and (StrToIntDef(g.Cells[1, ARow + 1], 0) > StrToIntDef(g.Cells[1, ARow], 0)));
end;

procedure TTyGridTree2Test.NoteExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
var
  g: TTyStringGrid;
  lv, k: Integer;
begin
  { the doc's lazy loading: a node's two children are put in below it as it first opens }
  g := TTyStringGrid(Sender);
  FExpanding := FExpanding + IntToStr(ARow) + ' ';
  if g.Cells[2, ARow] <> 'lazy' then Exit;
  g.Cells[2, ARow] := '';
  lv := StrToIntDef(g.Cells[1, ARow], 0);
  for k := 1 to 2 do
  begin
    g.InsertRow(ARow + 1);
    g.Cells[0, ARow + 1] := g.Cells[0, ARow] + '.' + IntToStr(3 - k);
    g.Cells[1, ARow + 1] := IntToStr(lv + 1);
  end;
end;

procedure TTyGridTree2Test.NoteBandRows(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var i: Integer;
begin
  if AGroupIndex >= 0 then Exit;            { the band's only }
  FExpanding := '';
  for i := 0 to High(ARows) do
  begin
    if FExpanding <> '' then FExpanding := FExpanding + ',';
    FExpanding := FExpanding + IntToStr(ARows[i]);
  end;
  AValue := Length(ARows);
end;

procedure TTyGridTree2Test.MakeGroupedFour(AN: Integer; AGroupFirst: Boolean);
var
  i: Integer;
  c: TTyColumn;
begin
  FG := TTree2Grid.Create(FForm);
  FG.Parent := FForm;
  FG.Controller := FCtl;
  FG.Font.PixelsPerInch := 96;
  FG.DoubleBuffered := False;
  FG.SetBounds(0, 0, 400, 300);
  for i := 0 to 3 do
  begin
    c := FG.Header.Columns.Add as TTyColumn;
    c.Width := 80;
  end;
  FG.Header.Options := FG.Header.Options - [hoVisible];
  FG.DefaultRowHeight := 20;
  FG.TreeExpandedLevels := AN;
  FG.RowCount := Length(FOURLV);
  for i := 0 to High(FOURLV) do
  begin
    FG.Cells[0, i] := FOURKEY[i];
    FG.Cells[1, i] := IntToStr(FOURLV[i]);
    if i < 8 then FG.Cells[2, i] := 'x' else FG.Cells[2, i] := 'y';
    FG.Cells[3, i] := '1';
  end;
  FG.OnGetNodeLevel := @LevelFromCell;
  if AGroupFirst then FG.GroupByColumn(2);
  FG.TreeColumn := 0;
  if not AGroupFirst then FG.GroupByColumn(2);
end;

function TTyGridTree2Test.ShownWithGroups: string;
var
  p, gi: Integer;
  s: string;
begin
  Result := '';
  for p := 0 to FG.DisplayRowCount - 1 do
  begin
    case FG.RowKindAt(p, gi) of
      grkGroup:       s := 'g';
      grkGroupFooter: Continue;
    else
      s := IntToStr(FG.DisplayRow(p));
    end;
    if Result <> '' then Result := Result + ',';
    Result := Result + s;
  end;
end;

function TTyGridTree2Test.ReadFragment(const AText: string): TTree2HostForm;
var
  txt: TStringStream;
  ms: TMemoryStream;
begin
  Result := TTree2HostForm.CreateNew(nil);
  txt := TStringStream.Create(AText);
  ms := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, ms);
    ms.Position := 0;
    ms.ReadComponent(Result);
  finally
    ms.Free;
    txt.Free;
  end;
  Result.Grid.Controller := FCtl;
  Result.Grid.Font.PixelsPerInch := 96;
  Result.Grid.DoubleBuffered := False;
  Result.Grid.SetBounds(0, 0, 400, 300);
  Result.Grid.Header.Options := Result.Grid.Header.Options - [hoVisible];
  Result.Grid.DefaultRowHeight := 20;
end;

{ #359. Breaks when a collapsed tree node hides its rows from a grouped grid (the groups,
  their counts and subtotals then leave them out), or when TreeExpandedLevels starts the
  nodes of a tree column while the grid is grouped. }
procedure TTyGridTree2Test.TestAGroupedGridHidesNoRowUnderACollapsedNode;
begin
  { the tree came first: its start states are there, and hide nothing while grouped }
  MakeGroupedFour(0, False);
  FG.SetColumnAggregate(3, gagSum);
  AssertEquals('every row in its group', 'g,0,1,2,3,4,5,6,7,g,8,9', ShownWithGroups);
  AssertEquals('A''s group counts all eight', 8, FG.GroupInfo(0).Count);
  AssertEquals('B''s both', 2, FG.GroupInfo(1).Count);
  AssertEquals('the subtotal sums them all', 8, FG.GroupAggregateValue(0, 3), 0);
  AssertTrue('the nodes keep their state meanwhile', FG.NodeCollapsed(0));
  FreeAndNil(FG);
  { grouped first: no node starts any way while the grid is grouped }
  MakeGroupedFour(0, True);
  AssertEquals('g,0,1,2,3,4,5,6,7,g,8,9', ShownWithGroups);
  AssertEquals('no node started collapsed', '', CollapsedRows);
  FG.UngroupRows;
  AssertEquals('a tree again: the nodes start as their levels say', '0,1,2,6,8',
    CollapsedRows);
  AssertEquals('0,8', Shown);
end;

{ #359. Breaks when a grouped grid draws its tree column as a tree (indent, lines, marks)
  or a click where a mark would be toggles a node. }
procedure TTyGridTree2Test.TestAGroupedTreeColumnIsDrawnAndHitAsAPlainColumn;
var
  bmp: TBGRABitmap;
  cell: TRect;
begin
  MakeGroupedFour(-1, False);
  FG.UngroupRows;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-color: #ff0000';
  bmp := FG.Render;
  try
    AssertTrue('precondition: a tree draws its lines', RedIn(bmp) > 0);
  finally
    bmp.Free;
  end;
  AssertTrue('precondition: and indents', FG.ContentLeft(1) > 0);
  FG.GroupByColumn(2);
  bmp := FG.Render;
  try
    AssertEquals('grouped: no line', 0, RedIn(bmp));
  finally
    bmp.Free;
  end;
  AssertEquals('no indent', 0, FG.ContentLeft(1));
  AssertTrue('no mark', IsRectEmpty(FG.TreeToggleRect(0)));
  { where row 0's mark sits in a tree: the first indent slot of its cell }
  cell := FG.CellRect(0, 0);
  FG.ClickAt(cell.Left + 8, (cell.Top + cell.Bottom) div 2);
  AssertFalse('a click there toggles nothing', FG.NodeCollapsed(0));
end;

{ #359. Breaks when the tree's keys (numpad - + *) or a double-click act on a node of a
  grouped grid: there Alt+Left / Alt+Right are the groups', and the tree's keys are no
  one's. }
procedure TTyGridTree2Test.TestAGroupedGridLeavesTheNodesToTheGroups;
var
  cell: TRect;
begin
  MakeGroupedFour(-1, False);
  FG.ReadOnly := True;
  FG.Col := 0;
  FG.Row := 0;
  FG.PressKey(VK_SUBTRACT, []);
  AssertFalse('numpad - collapses no node', FG.NodeCollapsed(0));
  FG.CollapseNode(1);                       { code still sets a node's state }
  FG.Row := 1;
  FG.PressKey(VK_ADD, []);
  AssertTrue('numpad + expands none', FG.NodeCollapsed(1));
  FG.PressKey(VK_MULTIPLY, []);
  AssertTrue('numpad * neither', FG.NodeCollapsed(1));
  cell := FG.CellRect(0, 1);
  FG.DoubleClickAt(cell.Right - 10, (cell.Top + cell.Bottom) div 2);
  AssertTrue('a double-click neither', FG.NodeCollapsed(1));
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertTrue('Alt+Left collapsed the group', FG.GroupInfo(0).Collapsed);
  AssertTrue('and left the node as it was', FG.NodeCollapsed(1));
end;

{ #359. Breaks when what happens while the grid is grouped changes the tree's nodes: the
  cursor put on a row of a collapsed group opens a collapsed node above it, a data change
  starts the nodes the user toggled again. }
procedure TTyGridTree2Test.TestUngroupingBringsTheTreeBackAsItWas;
var
  before, shownBefore: string;
begin
  MakeGroupedFour(1, False);
  FG.UngroupRows;
  FG.ToggleNode(1);                         { the user opens A1, collapsed by its level }
  FG.ToggleNode(8);                         { and closes B }
  before := CollapsedRows;
  shownBefore := Shown;
  AssertEquals('precondition', '2,6,8', before);
  FG.GroupByColumn(2);
  FG.CollapseGroup(0);
  FG.Row := 3;                              { A1a1: under A1a (collapsed), in group x }
  AssertFalse('the group opened for the cursor', FG.GroupInfo(0).Collapsed);
  FG.Cells[3, 0] := '2';                    { data changes: the tree is read again }
  FG.UngroupRows;
  AssertEquals('the nodes as they were', before, CollapsedRows);
  AssertEquals('the rows they hide too', shownBefore, Shown);
end;

{ #359. Breaks when a grouped grid with a tree column loads one way or the other depending on
  the order its properties are read in -- for one, when the nodes start while the form is
  read, before the columns' grouping is taken in (the levels come from the form's own
  method, so they are there while it is read). }
procedure TTyGridTree2Test.TestAGroupedTreeLoadsTheSameWhateverTheOrder;
const
  Cols =
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '      end>'#10;
  Tree =
    '    TreeColumn = 0'#10 +
    '    TreeExpandedLevels = 0'#10 +
    '    OnGetNodeLevel = LevelOfRow'#10;
  Rows =
    '    RowCount = 10'#10;
var
  forms: array[0..1] of TTree2HostForm;
  results: array[0..1] of string;
  k, i: Integer;
begin
  forms[0] := ReadFragment('object TreeHost31: TTree2HostForm'#10 +
    '  object Grid: TTree2Grid'#10 + Tree + Cols + Rows + '  end'#10 + 'end'#10);
  forms[1] := ReadFragment('object TreeHost32: TTree2HostForm'#10 +
    '  object Grid: TTree2Grid'#10 + Rows + Cols + Tree + '  end'#10 + 'end'#10);
  try
    for k := 0 to 1 do
    begin
      FG := forms[k].Grid;
      { what the form's nodes are before the host touches the grid }
      results[k] := CollapsedRows;
      AssertEquals(Format('form %d: no node started while it was read', [k]), '', results[k]);
      for i := 0 to High(FOURLV) do
      begin
        FG.Cells[0, i] := FOURKEY[i];
        if i < 8 then FG.Cells[2, i] := 'x' else FG.Cells[2, i] := 'y';
      end;
      FG.TreeChanged;                       { the data is in: read again }
      results[k] := ShownWithGroups + ' / ' + CollapsedRows;
      AssertEquals(Format('form %d: grouped, every row, no node started', [k]),
        'g,0,1,2,3,4,5,6,7,g,8,9 / ', results[k]);
      (FG.Header.Columns.Items[2] as TTyGridColumn).GroupIndex := -1;
      results[k] := results[k] + ' / ' + Shown + ' / ' + CollapsedRows;
    end;
    AssertEquals('ungrouped: a tree that starts as its levels say',
      'g,0,1,2,3,4,5,6,7,g,8,9 /  / 0,8 / 0,1,2,6,8', results[0]);
    AssertEquals('the other order loads the same', results[0], results[1]);
  finally
    FG := nil;
    forms[0].Free;
    forms[1].Free;
  end;
end;

{ #359. Breaks when a grouped grid's collapsed nodes still count where the footer band takes
  its rows from: they hide nothing there, so the band takes the rows as the groups show them
  (OnAggregate gets them so), not in data order. }
procedure TTyGridTree2Test.TestAGroupedTreesBandTakesItsRowsAsTheGroupsShowThem;
var i: Integer;
begin
  MakeFourLevels(1);
  AssertEquals('precondition', '1,2,6', CollapsedRows);
  for i := 0 to 9 do
    if i < 8 then FG.Cells[2, i] := 'y' else FG.Cells[2, i] := 'x';
  FG.GroupByColumn(2);
  FG.SetColumnAggregate(3, gagCustom);
  FG.OnAggregate := @NoteBandRows;
  FExpanding := '';
  AssertEquals('every row', 10, FG.AggregateValue(3), 0);
  AssertEquals('B''s group first, then A''s, as shown', '8,9,0,1,2,3,4,5,6,7', FExpanding);
end;

{ #352, review. Breaks when TreeExpandedLevels works out a node's start state somewhere the
  order does not follow (a paint asking the node's state after the levels were written): the
  node is said to be collapsed while its rows stay shown, and a click on its mark "expands" it
  with nothing to see. Also when the scroll range stays the one of the rows before. }
procedure TTyGridTree2Test.TestLevelsWrittenAfterTheRowsStartTheNodesAndTheOrderFollows;
var
  host: TTree2HostForm;
  bmp: TBGRABitmap;
  r: Integer;
begin
  host := ReadFragment('object TreeHost33: TTree2HostForm'#10 +
    '  object Grid: TTree2Grid'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end>'#10 +
    '    TreeColumn = 0'#10 +
    '    TreeExpandedLevels = 0'#10 +
    '  end'#10 +
    'end'#10);
  try
    FG := host.Grid;
    FG.OnGetNodeLevel := @LevelFromCell;
    { the host fills the grid in code: the rows first, then their levels }
    FG.RowCount := 3;
    FG.Cells[1, 0] := '0';
    FG.Cells[1, 1] := '1';
    FG.Cells[1, 2] := '1';
    { the paint first: the frame has the rows the node's state leaves }
    bmp := FG.Render;
    bmp.Free;
    AssertEquals('the frame was laid out with one row', 1, FG.FrameRows);
    AssertTrue('row 0 starts collapsed', FG.NodeCollapsed(0));
    AssertEquals('and its rows are hidden', '0', Shown);
    FG.ToggleNode(0);
    AssertEquals('opened: its rows come', '0,1,2', Shown);
    { the node's state asked first, by code }
    FG.TreeExpandedLevels := -1;
    FG.TreeExpandedLevels := 0;
    for r := 0 to 2 do FG.Cells[1, r] := '';
    FG.RowCount := 0;
    FG.RowCount := 3;
    AssertEquals('precondition: three roots', '0,1,2', Shown);
    FG.Cells[1, 0] := '0';
    FG.Cells[1, 1] := '1';
    FG.Cells[1, 2] := '1';
    AssertTrue('row 0 starts collapsed', FG.NodeCollapsed(0));
    AssertEquals('the order follows', '0', Shown);
    { and with a scroll range to follow: the frame is laid out after it }
    FG.TreeExpandedLevels := -1;
    FG.TreeExpandedLevels := 0;
    for r := 0 to 2 do FG.Cells[1, r] := '';
    FG.RowCount := 0;
    FG.RowCount := 30;
    AssertTrue('precondition: thirty rows need a scroll bar', FG.VScrollBar.Visible);
    for r := 1 to 29 do FG.Cells[1, r] := '1';
    bmp := FG.Render;
    bmp.Free;
    AssertFalse('one row needs no scroll bar', FG.VScrollBar.Visible);
    AssertEquals('and the frame is as wide as the grid', FG.ClientWidth, FG.FrameW);
    AssertEquals('one root, collapsed', '0', Shown);
    { rows written under a node that is collapsed already go under it -- its state did not
      change, its children did }
    FG.Cells[1, 20] := '0';
    bmp := FG.Render;
    bmp.Free;
    AssertEquals('row 20 a root now, collapsed with its children', '0,20', Shown);
    FG.Cells[1, 20] := '1';
    bmp := FG.Render;
    bmp.Free;
    AssertEquals('under row 0 again', '0', Shown);
    { a node the user collapsed, without TreeExpandedLevels }
    FG.TreeExpandedLevels := -1;
    AssertEquals('precondition', 30, FG.DisplayRowCount);
    FG.ToggleNode(0);
    FG.ToggleNode(0);                       { open }
    FG.Cells[1, 20] := '0';
    FG.Cells[1, 21] := '1';
    FG.ToggleNode(20);                      { closed: 21 .. 29 under it }
    AssertEquals('precondition: 0 .. 20', 21, FG.DisplayRowCount);
    FG.Cells[1, 25] := '0';                 { 25 .. 29 under a root of their own }
    bmp := FG.Render;
    bmp.Free;
    AssertEquals('they come out from under row 20', 26, FG.DisplayRowCount);
  finally
    FG := nil;
    host.Free;
  end;
end;

{ #348, review. Breaks when a column inserted or deleted in front of the key and parent
  columns moves them through their setters, which start the tree over: the nodes the user
  opened or closed go back to their start states. }
procedure TTyGridTree2Test.TestAColumnShiftKeepsTheNodesTheUserToggled;
begin
  MakeKeyTree(FOURKEY, FOURPAR);
  FG.TreeExpandedLevels := 1;
  AssertEquals('precondition', '1,2,6', CollapsedRows);
  FG.ToggleNode(1);                         { the user opens A1 }
  FG.ToggleNode(8);                         { and closes B }
  AssertEquals('2,6,8', CollapsedRows);
  FG.InsertColumn(0);
  AssertEquals('precondition: the keys moved', 3, FG.TreeKeyColumn);
  AssertEquals('a column put in front keeps them', '2,6,8', CollapsedRows);
  FG.DeleteColumn(0);
  AssertEquals(3, FG.TreeParentColumn);
  AssertEquals('so does one taken out', '2,6,8', CollapsedRows);
  AssertEquals('the same tree', '0,1,2,5,6,8', Shown);
  { the parent column itself goes: no tree from keys now, every row a root -- a tree of
    other rows, which starts over (B's state is not kept on a row with no children) }
  FG.DeleteColumn(3);
  AssertEquals(-1, FG.TreeParentColumn);
  AssertEquals('started over', '', CollapsedRows);
  AssertEquals('0,1,2,3,4,5,6,7,8,9', Shown);
end;

{ #348, review. Breaks when a write to a column the key tree is not built from drops its
  index (every row's key and parent read again, and hashed, after each edit), or when a
  write to the key or parent column does not -- or when a tree from OnGetNodeLevel stops
  reading its levels again after a write to any cell (a host may keep them anywhere). }
procedure TTyGridTree2Test.TestAWriteOutsideTheKeyColumnsKeepsTheKeyTree;
var
  keys, pars: array of string;
  i: Integer;
  bmp: TBGRABitmap;
begin
  SetLength(keys, 200);
  SetLength(pars, 200);
  for i := 0 to 199 do
  begin
    keys[i] := 'k' + IntToStr(i);
    if i = 0 then pars[i] := '' else pars[i] := 'k' + IntToStr((i - 1) div 2);
  end;
  MakeKeyTree(keys, pars);
  bmp := FG.Render;
  bmp.Free;
  FG.KeyReads := 0;
  FG.Cells[4, 5] := 'x';
  FG.Cells[1, 7] := 'y';
  FG.Cells[0, 9] := 'z';                    { the tree column's own text }
  bmp := FG.Render;
  bmp.Free;
  AssertEquals('row 9 still under row 4', 4, FG.NodeParent(9));
  AssertEquals('no key read again', 0, FG.KeyReads);
  FG.Cells[3, 9] := 'k0';
  AssertEquals('a parent written: row 9 under row 0', 0, FG.NodeParent(9));
  AssertEquals('every key and parent read again', 400, FG.KeyReads);
  FG.KeyReads := 0;
  FG.Cells[2, 9] := 'k9b';
  AssertEquals('a key written: row 19 lost its parent', -1, FG.NodeParent(19));
  AssertEquals(400, FG.KeyReads);
  FreeAndNil(FG);
  MakeTree([0, 1, 1]);
  AssertEquals(1, FG.NodeLevelOf(1));
  FG.Cells[1, 1] := '0';
  AssertEquals('a level written to a cell is read', 0, FG.NodeLevelOf(1));
end;

{ #352, review. Breaks when working out the start states asks OnGetHasChildren about every
  row each time the tree index is built (after each edit of a tree from OnGetNodeLevel),
  instead of taking "has children" from the index and asking the host only about the rows
  the grid asks about anyway. }
procedure TTyGridTree2Test.TestTheStartAsksTheHostOnlyAboutRowsItAsksAnyway;
var
  i: Integer;
  c: TTyColumn;
  bmp: TBGRABitmap;
begin
  FG := TTree2Grid.Create(FForm);
  FG.Parent := FForm;
  FG.Controller := FCtl;
  FG.Font.PixelsPerInch := 96;
  FG.DoubleBuffered := False;
  FG.SetBounds(0, 0, 400, 300);
  for i := 0 to 3 do
  begin
    c := FG.Header.Columns.Add as TTyColumn;
    c.Width := 80;
  end;
  FG.Header.Options := FG.Header.Options - [hoVisible];
  FG.DefaultRowHeight := 20;
  FG.TreeExpandedLevels := 0;
  FG.RowCount := 1000;
  { a hundred roots of nine children each }
  for i := 0 to 999 do
    if i mod 10 = 0 then FG.Cells[1, i] := '0' else FG.Cells[1, i] := '1';
  FG.OnGetNodeLevel := @LevelFromCell;
  FG.OnGetHasChildren := @HasFromNextRow;
  FG.TreeColumn := 0;
  AssertEquals('precondition: the roots, collapsed', 100, FG.DisplayRowCount);
  FHasCalls := 0;
  FG.Cells[3, 500] := 'x';                  { the index is read again }
  AssertTrue('a node''s state asked: the start states first', FG.NodeCollapsed(500));
  AssertEquals('they asked the host nothing', 0, FHasCalls);
  FG.Cells[3, 500] := 'y';
  bmp := FG.Render;
  bmp.Free;
  AssertTrue(Format('a paint asks about the rows it shows: %d calls', [FHasCalls]),
    FHasCalls <= 3 * 15);
  AssertEquals(100, FG.DisplayRowCount);
end;

{ #352, review. Breaks when a node with no rows under it yet, whose children OnGetHasChildren
  says are to come (loaded as it opens), no longer starts as its level says -- and when
  ExpandAllNodes passes over such a node. }
procedure TTyGridTree2Test.TestALeafTheHostSaysHasChildrenStartsAsItsLevelSays;
var
  i: Integer;
  bmp: TBGRABitmap;
begin
  MakeTree([0, 0, 0, 0]);
  for i := 0 to 3 do FG.Cells[2, i] := 'lazy';
  FG.Cells[2, 3] := '';                     { row 3 has no children }
  FG.OnGetHasChildren := @HasLazy;
  FG.OnNodeExpanding := @NoteExpanding;
  FG.TreeExpandedLevels := 0;
  bmp := FG.Render;
  bmp.Free;
  AssertTrue('a node to be loaded starts collapsed', FG.NodeCollapsed(1));
  AssertFalse('a leaf has no state', FG.NodeCollapsed(3));
  FG.ToggleNode(1);
  AssertEquals('opened and loaded', '0,1,2,3,4,5', Shown);
  { nodes nothing has asked about yet: ExpandAllNodes asks, and opens each }
  FreeAndNil(FG);
  MakeTree([0, 0, 0]);
  for i := 0 to 2 do FG.Cells[2, i] := 'lazy';
  FG.OnGetHasChildren := @HasLazy;
  FG.OnNodeExpanding := @NoteExpanding;
  FG.TreeExpandedLevels := 0;
  FExpanding := '';
  FG.ExpandAllNodes;
  AssertEquals('each opened, below the ones loaded before it', '0 3 6 ', FExpanding);
  AssertEquals('0,1,2,3,4,5,6,7,8', Shown);
end;

initialization
  RegisterTest(TTyGridTree2Test);
  RegisterClass(TTree2HostForm);
  RegisterClass(TTree2Grid);
end.
