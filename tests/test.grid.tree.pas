unit test.grid.tree;
{$mode objfpc}{$H+}
{ The grid's tree column: the tree index (#271), a collapsed state that follows its node
  (#268), sorting and filtering that know the tree (#269, #270), expanding and collapsing from
  code with events (#279), tree lines and the expand mark (#280), keys and double-click (#281).

  Most trees here take their levels from column 1 of the grid itself, so that a row's level
  travels with its data when rows are inserted, deleted, moved or sorted -- which is what a
  host that keeps its tree in its data sees. }
interface
uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.TreeView, tyControls.Painter, tyControls.TreeLines;

type
  { Opens the grid's protected gestures and painting to the tests. }
  TTreeGrid = class(TTyStringGrid)
  public
    procedure ClickAt(X, Y: Integer);
    procedure PressAt(X, Y: Integer; AShift: TShiftState);
    { Both presses of a double-click with ssDouble on the second, then DblClick: the
      sequence LCL delivers. }
    procedure DoubleClickAt(X, Y: Integer);
    function  PressKey(AKey: Word; AShift: TShiftState): Boolean;
    function  DisplayRow(APos: Integer): Integer;
    function  RankOf(ARow: Integer): Integer;
    function  ContentLeft(ARow: Integer): Integer;
    function  Render: TBGRABitmap;
    function  RenderAt(APPI: Integer): TBGRABitmap;
    procedure TypeChar(AChar: Char);
    function  EditorText: string;
    { the undo step on top of the stack: how many entries it holds }
    function  TopStepSize: Integer;
    { a scroll as the scroll bar makes it: the kept picture moves, the strip that comes
      into view is painted on the next frame }
    procedure ScrollBy(ADy: Integer);
    { the next frame is a full repaint }
    procedure Forget;
    function  FastFrames: Integer;
    procedure SetScrollXPx(AValue: Integer);
    function  Invalidates: Integer;
    { the mark's rectangle in the whole cell (TreeMarkRect) }
    function  MarkRect(ARow: Integer): TRect;
  end;

  { A draw grid with a tree column: the base grid's own tree code, without the string
    grid's overrides. }
  TDrawTree = class(TTyDrawGrid)
  public
    procedure SetTree(ACol: Integer);
    procedure SetLevels(AEvent: TTyGridNodeLevelEvent);
    procedure SetIndent(AValue: Integer);
    function  Render: TBGRABitmap;
  end;

  { The drawing routines of tyControls.TreeLines, called directly. }
  TTreeLinesTest = class(TTestCase)
  private
    FBmp: TBitmap;
    FP: TTyPainter;
    FRead: TBGRABitmap;
    procedure StartPaint(APPI: Integer);
    procedure EndPaint;
    function  IsRed(X, Y: Integer): Boolean;
    function  IsBlue(X, Y: Integer): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestADashTakesItsPhaseFromAnOriginPastTheLinesStart;
    procedure TestARuleDrawnUpwardsFillsWhatDrawRuleWould;
    procedure TestThePenScalesTheGapAsWellAsTheDash;
    procedure TestTheStubMeetsTheBoxOnEitherSide;
    procedure TestTheBoxShrinksInALowRow;
    procedure TestTheSignKeepsItsScaledMarginFromTheBox;
  end;

  TTvRenderAccess = class(TTyTreeView)
  public
    function RenderBmp: TBGRABitmap;
  end;

  { T4 (#280) moves the tree view's line and +/- drawing into tyControls.TreeLines. The tree
    view must draw pixel for pixel what it drew before: these record a hash of the indent
    area of every row (left of the caption, so no text), taken from the code before the move. }
  TTyTreeViewLinesKeptTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FTree: TTvRenderAccess;
    function IndentHash: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheDefaultLooksAsBefore;
    procedure TestClassicDottedPlusMinusLooksAsBefore;
    procedure TestInColumnsAndRightToLeftLooksAsBefore;
  end;

  { a streamable root for the round trips }
  TTreeHostForm = class(TForm)
  published
    Grid: TTyStringGrid;
  end;

  TTyGridTreeTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FG: TTreeGrid;
    FLevels: array of Integer;
    FLevelCalls: Integer;
    { T3: what the node events saw }
    FLog: string;
    FRefuse: Integer;         { the row the ...ing events refuse; -1 none }
    FLazyRow: Integer;        { the row whose OnNodeExpanding adds two children; -1 none }
    { what the first OnNodeExpanded does to the grid: 0 nothing, 1 RowCount := 1,
      2 collapses row 2 again }
    FMeddle: Integer;
    FShownAtEvent: string;    { DisplayRowCount seen by each ...ed event }
    FModel, FModelUndo, FModelRedo, FModelCollapsed: TStringList;
    { mutation round: what the hosts below do inside the events }
    FAskInside: Boolean;      { LevelAsking asks the tree from inside OnGetNodeLevel }
    FGrowOnce: Boolean;       { LevelGrowing adds a row the first time row 0 is asked }
    FNestOnce: Boolean;       { NestExpanding expands row 2 from row 0's expanding, once }
    FSelfOnce: Boolean;       { SelfExpanding expands its own node from its expanding, once }
    FStateAtEvent: string;
    procedure LevelAsking(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure LevelGrowing(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure NestExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
    procedure NestExpanded(Sender: TObject; ARow: Integer);
    procedure SelfExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
    procedure HideRowOne(Sender: TObject; ARow: Integer; var AVisible: Boolean);
    procedure NodeExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
    procedure NodeCollapsing(Sender: TObject; ARow: Integer; var AAllow: Boolean);
    procedure NodeExpanded(Sender: TObject; ARow: Integer);
    procedure NodeCollapsed(Sender: TObject; ARow: Integer);
    procedure HasChildrenLazy(Sender: TObject; ARow: Integer; var AHas: Boolean);
    procedure HookEvents;
    { T4: the FOUR tree with column 0 wide enough for its four levels }
    procedure MakeWideFour;
    { the band of display row APos in column ACol, as rendered }
    function  CellBand(ACol, APos: Integer): TRect;
    function  IsRed(ABmp: TBGRABitmap; X, Y: Integer): Boolean;
    function  RedIn(ABmp: TBGRABitmap; const R: TRect): Integer;
    { an FNV-1a hash of column 0 left of where each row's text starts, per row }
    function  TreeIndentHash: string;
    procedure LevelFromCell(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure LevelFromArray(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure LevelZero(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure HasChildrenWhenRoot(Sender: TObject; ARow: Integer; var AHas: Boolean);
    procedure HasChildrenAlways(Sender: TObject; ARow: Integer; var AHas: Boolean);
    { the next row is deeper -- what a host that has OnGetHasChildren would answer }
    procedure HasChildrenFromCells(Sender: TObject; ARow: Integer; var AHas: Boolean);
    { A grid of ALevels.Length rows: column 0 says 'n<row>', column 1 holds the level,
      the tree is drawn in column 0 and its levels are read from column 1, and
      OnGetHasChildren is HasChildrenFromCells. }
    function  MakeTree(const ALevels: array of Integer): TTreeGrid;
    function  RowOfText(const AText: string): Integer;
    function  CollapsedRows: string;
    { the data rows in display order, comma separated }
    function  Shown: string;
    { A B C with children and grandchildren; column 2 a two-digit value to sort by,
      column 3 empty (for tags to filter by):
        0 A 30 | 1 A1 20 | 2 A1a 12 | 3 A1b 11 | 4 A2 10
        5 B 10 | 6 B1 40 | 7 B2 35 | 8 B2a 22 | 9 C 20 }
    procedure MakeThreeLevelTree;
    { every shown row's parent is the nearest earlier shown row of a lower level }
    procedure AssertParentsPrecedeChildren(const AWhat: string);
    { #268, review: a model of which node is where and which node is collapsed, walked
      along with the grid through row operations, toggles, undo and redo. A node is its
      text in column 0; FModelCollapsed holds the names of the collapsed ones and only a
      toggle changes it -- an undo neither collapses nor expands anything. }
    procedure ModelStart(const ALevels: array of Integer);
    procedure ModelInsert(ARow: Integer; const AName: string; ALevel: Integer);
    procedure ModelInsertTwo(ARow: Integer; const AName1, AName2: string;
      ALevel1, ALevel2: Integer);
    procedure ModelGrowBy(const AName1, AName2: string; ALevel1, ALevel2: Integer);
    procedure ModelDelete(const AName: string);
    procedure ModelMove(const AName: string; ATo: Integer);
    procedure ModelToggle(const AName: string);
    procedure ModelUndo;
    procedure ModelRedo;
    procedure ModelCheck(const AWhat: string);
    procedure ModelSnap;
    { #280: a row of the same parent as ANode is shown after display position APos }
    function  ShownSiblingAfter(ANode, APos: Integer): Boolean;
    { #280: renders FG (classic, red) and checks every shown row: its elbow goes on down
      exactly when a sibling is shown after it, and an ancestor's line runs through it
      exactly when a sibling of that ancestor is shown after it }
    procedure AssertClassicFollowsShown(const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { T1: the tree index (#271) and a collapsed state that follows its node (#268) }
    procedure TestCollapsedStateFollowsItsNodeThroughInsert;
    procedure TestCollapsedStateFollowsItsNodeThroughInsertRows;
    procedure TestCollapsedStateFollowsItsNodeThroughDelete;
    procedure TestCollapsedStateFollowsItsNodeThroughMoveRow;
    procedure TestCollapsedStateFollowsItsNodeThroughPhysicalSort;
    procedure TestCollapsedStateComesBackWithUndo;
    procedure TestRowOperationsWithManyCollapsedNodesStayUndoable;
    procedure TestUndoAndRedoKeepEachFlagOnItsNode;
    procedure TestParentChildCountAndSiblingsOfAFourLevelTree;
    procedure TestALevelThatSkipsCountsAsOneDeeper;
    procedure TestNegativeLevelIsRoot;
    procedure TestRebuildingTheOrderAsksEachLevelOnce;
    procedure TestWithoutHasChildrenEventParentsAreFound;
    procedure TestTreeChangedRereadsTheLevels;
    procedure TestAssigningTheLevelEventRereadsTheLevels;
    procedure TestEditingALevelCellRereadsTheLevels;
    procedure TestAssigningATreeEventWithoutATreeDoesNothingElse;
    { T2: sorting (#269) and filtering (#270) that know the tree }
    procedure TestSortKeepsEveryRowUnderItsParent;
    procedure TestSortIsStableAmongEqualSiblings;
    procedure TestSortWithoutATreeIsUnchanged;
    procedure TestPhysicalSortKeepsTheTree;
    procedure TestFilterKeepsTheAncestorsOfAMatch;
    procedure TestFilterMatchOnly;
    procedure TestFilterFullBranch;
    procedure TestFilterUnderACollapsedNodeStaysHidden;
    procedure TestGroupedGridKeepsItsFlatOrder;
    procedure TestTreeFilterModeStreams;
    { T3: expanding and collapsing from code, with events (#279) }
    procedure TestExpandNodeExpandsOnlyThatNode;
    procedure TestExpandNodeRecursiveExpandsTheSubtree;
    procedure TestCollapseNodeRecursiveCollapsesTheSubtree;
    procedure TestExpandToLevel;
    procedure TestExpandingCanBeRefused;
    procedure TestCollapsingCanBeRefused;
    procedure TestEventsFireOncePerChangedNode;
    procedure TestNoEventWhenNothingChanges;
    procedure TestTheEventsComeAfterTheOrderIsRebuilt;
    procedure TestRowsInsertedWhileExpandingLandUnderTheNode;
    procedure TestAClickOnTheMarkFiresTheEvents;
    procedure TestNoEventForARowTheHostTookAwayOrTurnedBack;
    { T4: tree lines and the expand mark (#280) }
    procedure TestDefaultsDrawExactlyWhatTheyDrew;
    procedure TestGuidesInkTheAncestorsSlotsNotTheRowsOwn;
    procedure TestNoneDrawsNoLines;
    procedure TestClassicRunsFromTheLineToTheContent;
    procedure TestDottedLinesHaveGaps;
    procedure TestPlusMinusIsASquareThatTurnsFromMinusToPlus;
    procedure TestTheLineColourIsATreeViewsUnlessSet;
    procedure TestRootZeroStartsWhereAPlainCellsTextWould;
    procedure TestTheMarkIsHitWhereItIsDrawn;
    procedure TestRightToLeftMirrorsTheLines;
    procedure TestDashedLinesKeepTheirPlaceWhenTheGridScrolls;
    procedure TestAnEmptyTreeCellShowsItsMark;
    procedure TestTheBoxFitsItsSlot;
    procedure TestRootZeroKeepsTheRootsOpen;
    procedure TestClassicDrawsNothingAboveTheFirstRoot;
    procedure TestClassicLinesFollowTheRowsShown;
    { review gaps }
    procedure TestATreeInTheThirdColumn;
    procedure TestATreeInAFrozenColumnStaysPutWhenTheRestScrolls;
    procedure TestRowsOfDifferentHeights;
    procedure TestAt144DpiTheGeometryScales;
    procedure TestTheMarkKeepsItsPlaceInACellUnderTheFrozenColumns;
    procedure TestTheMarkKeepsItsPlaceInARowPartlyInView;
    { T5: keys and double-click (#281) }
    procedure TestAltRightExpandsACollapsedNode;
    procedure TestAltLeftCollapsesThenGoesToTheParent;
    procedure TestAltArrowsDoNotMoveSidewaysInATree;
    procedure TestAltArrowsMoveTheCursorWhenThereIsNoTree;
    procedure TestNumpadKeysWorkInACellThatCannotBeEdited;
    procedure TestNumpadPlusStillTypesInAnEditableCell;
    procedure TestDoubleClickOnATreeCellThatCannotBeEditedTogglesIt;
    procedure TestDoubleClickOnTheMarkTogglesNothingMore;
    procedure TestDoubleClickOnAnEditableTreeCellStillEdits;
    { what a mutation round found unguarded }
    procedure TestAnIndexBuiltWhileTheHostAddsARowIsReadAgain;
    procedure TestTheHostMayAskTheTreeFromItsLevelEvent;
    procedure TestADrawGridReadsTheLevelsAgainWhenItsTreeComesBack;
    procedure TestAssigningHasChildrenWithATreeRepaints;
    procedure TestFullBranchShowsTheGrandchildrenOfAMatch;
    procedure TestUndoingAMoveOverSeveralRowsPutsTheFlagBack;
    procedure TestUndoingAShrunkRowCountBringsTheCollapsedNodeBack;
    procedure TestMovingOpenRowsLeavesExpandAllWorking;
    procedure TestAPhysicalSortWithARowOnFilterRowHidesMovesNothing;
    procedure TestANestedCallTellsTheHostOnlyAfterTheOutermost;
    procedure TestAFlagLeftOnALeafIsDropped;
    procedure TestAHostThatExpandsTheNodeItselfIsToldOnce;
    procedure TestRootZeroOpensACollapsedRootOfAGroupedTree;
    procedure TestTheLinesMeetTheMarkWhenTheIndentIsTallerThanTheRow;
    procedure TestADrawGridDrawsNothingAboveItsFirstRoot;
    procedure TestABoxWithNoRoomIsNotThereToClick;
    procedure TestARootUnderRootZeroHasNoMarkRect;
    procedure TestAltWithAnotherModifierIsNoTreeKey;
    procedure TestAltLeftStaysWhenTheParentIsFilteredOut;
    procedure TestTreeKeysWaitWhileTheCellIsEdited;
  end;

implementation

{ ---- TTreeGrid ---- }

procedure TTreeGrid.ClickAt(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
  MouseUp(mbLeft, [], X, Y);
end;

procedure TTreeGrid.PressAt(X, Y: Integer; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift, X, Y);
  MouseUp(mbLeft, [], X, Y);
end;

procedure TTreeGrid.DoubleClickAt(X, Y: Integer);
begin
  PressAt(X, Y, []);
  PressAt(X, Y, [ssDouble]);
  DblClick;
end;

function TTreeGrid.PressKey(AKey: Word; AShift: TShiftState): Boolean;
var k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
  Result := k = 0;
end;

function TTreeGrid.DisplayRow(APos: Integer): Integer;
begin
  Result := DisplayToData(APos);
end;

function TTreeGrid.RankOf(ARow: Integer): Integer;
begin
  Result := DataToDisplay(ARow);
end;

function TTreeGrid.ContentLeft(ARow: Integer): Integer;
begin
  Result := TreeContentLeft(TreeColumn, ARow);
end;

function TTreeGrid.Render: TBGRABitmap;
var bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(Width, Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    RenderTo(bmp.Canvas, Rect(0, 0, Width, Height), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function TTreeGrid.RenderAt(APPI: Integer): TBGRABitmap;
var bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(Width, Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    RenderTo(bmp.Canvas, Rect(0, 0, Width, Height), APPI);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function TTreeGrid.TopStepSize: Integer;
begin
  Result := UndoTopStepSize;
end;

procedure TTreeGrid.ScrollBy(ADy: Integer);
begin
  ScrollVerticallyBy(ADy);
end;

procedure TTreeGrid.Forget;
begin
  InvalidateSurface;
end;

function TTreeGrid.FastFrames: Integer;
begin
  Result := FastScrollFrames;
end;

procedure TTreeGrid.SetScrollXPx(AValue: Integer);
begin
  ScrollX := AValue;
end;

function TTreeGrid.Invalidates: Integer;
begin
  Result := RealInvalidateCount;
end;

function TTreeGrid.MarkRect(ARow: Integer): TRect;
begin
  Result := TreeMarkRect(ARow);
end;

{ ---- TDrawTree ---- }

procedure TDrawTree.SetTree(ACol: Integer);
begin
  SetTreeColumn(ACol);
end;

procedure TDrawTree.SetLevels(AEvent: TTyGridNodeLevelEvent);
begin
  SetOnGetNodeLevel(AEvent);
end;

procedure TDrawTree.SetIndent(AValue: Integer);
begin
  SetTreeIndent(AValue);
end;

function TDrawTree.Render: TBGRABitmap;
var bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(Width, Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    RenderTo(bmp.Canvas, Rect(0, 0, Width, Height), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

procedure TTreeGrid.TypeChar(AChar: Char);
var c: Char;
begin
  c := AChar;
  KeyPress(c);
end;

function TTreeGrid.EditorText: string;
begin
  Result := InlineEditor.Text;
end;

{ ---- fixture ---- }

procedure TTyGridTreeTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { color: #000000; }');
  FG := nil;
  FLevelCalls := 0;
  FModel := TStringList.Create;
  FModelUndo := TStringList.Create;
  FModelRedo := TStringList.Create;
  FModelCollapsed := TStringList.Create;
end;

procedure TTyGridTreeTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
  FreeAndNil(FModel);
  FreeAndNil(FModelUndo);
  FreeAndNil(FModelRedo);
  FreeAndNil(FModelCollapsed);
end;

procedure TTyGridTreeTest.LevelFromCell(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  Inc(FLevelCalls);
  ALevel := StrToIntDef(TTyStringGrid(Sender).Cells[1, ARow], 0);
end;

procedure TTyGridTreeTest.LevelFromArray(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  Inc(FLevelCalls);
  if (ARow >= 0) and (ARow < Length(FLevels)) then ALevel := FLevels[ARow];
end;

procedure TTyGridTreeTest.LevelZero(Sender: TObject; ARow: Integer; var ALevel: Integer);
begin
  ALevel := 0;
end;

procedure TTyGridTreeTest.HasChildrenWhenRoot(Sender: TObject; ARow: Integer;
  var AHas: Boolean);
begin
  AHas := (ARow mod 51) = 0;
end;

procedure TTyGridTreeTest.HasChildrenFromCells(Sender: TObject; ARow: Integer;
  var AHas: Boolean);
var g: TTyStringGrid;
begin
  g := TTyStringGrid(Sender);
  AHas := (ARow + 1 < g.RowCount)
    and (StrToIntDef(g.Cells[1, ARow + 1], 0) > StrToIntDef(g.Cells[1, ARow], 0));
end;

procedure TTyGridTreeTest.HasChildrenAlways(Sender: TObject; ARow: Integer;
  var AHas: Boolean);
begin
  AHas := True;
end;

function TTyGridTreeTest.MakeTree(const ALevels: array of Integer): TTreeGrid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TTreeGrid.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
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
  Result.OnGetHasChildren := @HasChildrenFromCells;
  Result.TreeColumn := 0;
  FG := Result;
end;

function TTyGridTreeTest.RowOfText(const AText: string): Integer;
var r: Integer;
begin
  for r := 0 to FG.RowCount - 1 do
    if FG.Cells[0, r] = AText then Exit(r);
  Result := -1;
end;

function TTyGridTreeTest.CollapsedRows: string;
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

{ ---- T1 ---- }

{ Breaks when InsertRow stops moving the collapsed state with the rows (ShiftRowStateWithUndo). }
procedure TTyGridTreeTest.TestCollapsedStateFollowsItsNodeThroughInsert;
begin
  { 0 1 1 0 1 [0] 1 1 0 1: row 5 is a root with two children }
  MakeTree([0, 1, 1, 0, 1, 0, 1, 1, 0, 1]);
  FG.ToggleNode(5);
  AssertEquals('precondition: row 5 collapsed', '5', CollapsedRows);
  FG.InsertRow(2);
  AssertEquals('the node that was row 5 is row 6 now, and it is the one collapsed',
    '6', CollapsedRows);
  AssertEquals('and it still holds the node', 'n5', FG.Cells[0, 6]);
  AssertEquals('its two children are hidden, nothing else', 11 - 2, FG.DisplayRowCount);
  AssertEquals('row 7 (its first child) is not shown', -1, FG.RankOf(7));
end;

{ Breaks when InsertRows stops moving the collapsed state with the rows. }
procedure TTyGridTreeTest.TestCollapsedStateFollowsItsNodeThroughInsertRows;
begin
  MakeTree([0, 1, 1, 0, 1, 0, 1, 1, 0, 1]);
  FG.ToggleNode(5);
  FG.InsertRows(1, 3);
  AssertEquals('three rows in front: the node is row 8', '8', CollapsedRows);
  AssertEquals('n5', FG.Cells[0, 8]);
end;

{ Breaks when DeleteRow stops moving the collapsed state, or keeps the deleted row's. }
procedure TTyGridTreeTest.TestCollapsedStateFollowsItsNodeThroughDelete;
begin
  MakeTree([0, 1, 1, 0, 1, 0, 1, 1, 0, 1]);
  FG.ToggleNode(5);
  FG.ToggleNode(3);
  AssertEquals('precondition', '3,5', CollapsedRows);
  FG.DeleteRow(2);
  AssertEquals('both nodes moved up one', '2,4', CollapsedRows);
  AssertEquals('n5', FG.Cells[0, 4]);
  { the collapsed node itself goes: its state goes with it }
  FG.DeleteRow(2);
  AssertEquals('the deleted node takes its state along', '3', CollapsedRows);
  AssertEquals('n5', FG.Cells[0, 3]);
end;

{ Breaks when MoveRow (through SwapRows / PermuteRowState) leaves the state behind. }
procedure TTyGridTreeTest.TestCollapsedStateFollowsItsNodeThroughMoveRow;
begin
  MakeTree([0, 1, 1, 0, 1, 0, 1, 1, 0, 1]);
  FG.ToggleNode(5);
  FG.MoveRow(0, 9);
  AssertEquals('row 0 went to the end: the node is row 4', '4', CollapsedRows);
  AssertEquals('n5', FG.Cells[0, 4]);
  FG.MoveRow(4, 1);
  AssertEquals('and moved itself, the state goes with it', '1', CollapsedRows);
  AssertEquals('n5', FG.Cells[0, 1]);
end;

{ Breaks when a sort that moves the data leaves the state on its row number, or when it
  moves only the rows shown (the collapsed node's children are not shown and would be lost). }
procedure TTyGridTreeTest.TestCollapsedStateFollowsItsNodeThroughPhysicalSort;
var
  r: Integer;
begin
  MakeTree([0, 1, 1, 0, 1, 0, 1, 1, 0, 1]);
  { a key that turns the order round }
  for r := 0 to 9 do FG.Cells[2, r] := IntToStr(50 - r);
  FG.SortMode := gsmData;
  FG.ToggleNode(5);
  FG.SortByColumn(2, sdAscending);
  AssertTrue('the data really moved: n0 is not first', FG.Cells[0, 0] <> 'n0');
  r := RowOfText('n5');
  AssertTrue('n5 is still in the grid', r >= 0);
  AssertTrue('and it moved', r <> 5);
  AssertEquals('the collapsed state sits on n5''s new row', IntToStr(r), CollapsedRows);
  { no row was lost: every text is still there }
  for r := 0 to 9 do
    AssertTrue('n' + IntToStr(r) + ' is still there', RowOfText('n' + IntToStr(r)) >= 0);
  AssertEquals('row count', 10, FG.RowCount);
end;

{ Breaks when the moves of the collapsed state are not recorded for undo. }
procedure TTyGridTreeTest.TestCollapsedStateComesBackWithUndo;
begin
  MakeTree([0, 1, 1, 0, 1, 0, 1, 1, 0, 1]);
  FG.ToggleNode(5);
  FG.InsertRow(2);
  AssertEquals('precondition', '6', CollapsedRows);
  FG.Undo;
  AssertEquals('the insert is undone: n5 is row 5 again', 'n5', FG.Cells[0, 5]);
  AssertEquals('and so is its state', '5', CollapsedRows);
  FG.Redo;
  AssertEquals('redo', '6', CollapsedRows);
end;

{ Breaks when a row operation records one write per collapsed flag instead of the shift or
  the move itself (ShiftRowStateWithUndo, PermuteRowState): the step grows with the number of
  collapsed nodes, and past the undo's size limit wipes the undo and redo stacks. }
procedure TTyGridTreeTest.TestRowOperationsWithManyCollapsedNodesStayUndoable;
const N = 20000;
var
  i, cnt: Integer;
  c: TTyColumn;
begin
  FG := TTreeGrid.Create(FForm);
  FG.Parent := FForm;
  FG.Controller := FCtl;
  FG.SetBounds(0, 0, 400, 300);
  for i := 0 to 3 do
  begin
    c := FG.Header.Columns.Add as TTyColumn;
    c.Width := 80;
  end;
  FG.RowCount := N;
  SetLength(FLevels, N + 10);
  for i := 0 to High(FLevels) do FLevels[i] := i mod 2;
  FG.OnGetNodeLevel := @LevelFromArray;
  FG.TreeColumn := 0;
  FG.Cells[3, 0] := 'a';
  FG.CollapseAllNodes;
  AssertEquals('precondition: only the roots are shown', N div 2, FG.DisplayRowCount);
  FG.InsertRow(N - 1);
  AssertTrue(Format('an insert where one flag follows: %d entries', [FG.TopStepSize]),
    FG.TopStepSize <= 8);
  FG.InsertRow(10);
  AssertTrue(Format('an insert that moves ten thousand flags: %d entries', [FG.TopStepSize]),
    FG.TopStepSize <= 8);
  FG.DeleteRow(10);
  AssertTrue(Format('a delete: %d entries', [FG.TopStepSize]), FG.TopStepSize <= 8);
  FG.MoveRow(4, 14);
  { ten swaps; each swaps the four cells of two rows }
  AssertTrue(Format('a move over ten rows: %d entries', [FG.TopStepSize]),
    FG.TopStepSize <= 10 * (2 * 4 + 2));
  for i := 1 to 4 do
  begin
    AssertTrue('operation ' + IntToStr(i) + ' can be undone', FG.CanUndo);
    FG.Undo;
  end;
  AssertTrue('and so can the edit before them', FG.CanUndo);
  cnt := 0;
  for i := 0 to FG.RowCount - 1 do
    if FG.NodeCollapsed(i) then Inc(cnt);
  AssertEquals('every flag is back on its node', N div 2, cnt);
  AssertEquals('row 0 is one of them', True, FG.NodeCollapsed(0));
  FG.Undo;
  AssertEquals('the edit is undone', '', FG.Cells[3, 0]);
end;

procedure TTyGridTreeTest.ModelStart(const ALevels: array of Integer);
var i: Integer;
begin
  MakeTree(ALevels);
  FModel.Clear;
  for i := 0 to High(ALevels) do FModel.Add('n' + IntToStr(i));
  FModelUndo.Clear;
  FModelRedo.Clear;
  FModelCollapsed.Clear;
end;

procedure TTyGridTreeTest.ModelSnap;
begin
  FModelUndo.Add(FModel.CommaText);
  FModelRedo.Clear;
end;

procedure TTyGridTreeTest.ModelInsert(ARow: Integer; const AName: string; ALevel: Integer);
begin
  ModelSnap;
  FG.BeginUpdate;               { the insert and its two cells are one step }
  try
    FG.InsertRow(ARow);
    FG.Cells[0, ARow] := AName;
    FG.Cells[1, ARow] := IntToStr(ALevel);
  finally
    FG.EndUpdate;
  end;
  FModel.Insert(ARow, AName);
end;

procedure TTyGridTreeTest.ModelInsertTwo(ARow: Integer; const AName1, AName2: string;
  ALevel1, ALevel2: Integer);
begin
  ModelSnap;
  FG.BeginUpdate;
  try
    FG.InsertRows(ARow, 2);
    FG.Cells[0, ARow] := AName1;
    FG.Cells[1, ARow] := IntToStr(ALevel1);
    FG.Cells[0, ARow + 1] := AName2;
    FG.Cells[1, ARow + 1] := IntToStr(ALevel2);
  finally
    FG.EndUpdate;
  end;
  FModel.Insert(ARow, AName2);
  FModel.Insert(ARow, AName1);
end;

procedure TTyGridTreeTest.ModelGrowBy(const AName1, AName2: string; ALevel1, ALevel2: Integer);
var r: Integer;
begin
  ModelSnap;
  r := FG.RowCount;
  FG.BeginUpdate;
  try
    FG.RowCount := r + 2;
    FG.Cells[0, r] := AName1;
    FG.Cells[1, r] := IntToStr(ALevel1);
    FG.Cells[0, r + 1] := AName2;
    FG.Cells[1, r + 1] := IntToStr(ALevel2);
  finally
    FG.EndUpdate;
  end;
  FModel.Add(AName1);
  FModel.Add(AName2);
end;

procedure TTyGridTreeTest.ModelDelete(const AName: string);
var r: Integer;
begin
  r := RowOfText(AName);
  AssertTrue('precondition: ' + AName + ' is in the grid', r >= 0);
  ModelSnap;
  FG.DeleteRow(r);
  FModel.Delete(FModel.IndexOf(AName));
end;

procedure TTyGridTreeTest.ModelMove(const AName: string; ATo: Integer);
var r: Integer;
begin
  r := RowOfText(AName);
  AssertTrue('precondition: ' + AName + ' is in the grid', r >= 0);
  ModelSnap;
  FG.MoveRow(r, ATo);
  FModel.Move(r, ATo);
end;

procedure TTyGridTreeTest.ModelToggle(const AName: string);
var r, i: Integer;
begin
  r := RowOfText(AName);
  AssertTrue('precondition: ' + AName + ' is in the grid', r >= 0);
  AssertTrue('precondition: ' + AName + ' has children', FG.NodeHasChildren(r));
  FG.ToggleNode(r);
  i := FModelCollapsed.IndexOf(AName);
  if i >= 0 then FModelCollapsed.Delete(i) else FModelCollapsed.Add(AName);
  AssertEquals('the toggle took: ' + AName, FModelCollapsed.IndexOf(AName) >= 0,
    FG.NodeCollapsed(r));
end;

procedure TTyGridTreeTest.ModelUndo;
begin
  AssertTrue('precondition: something to undo', FG.CanUndo);
  FG.Undo;
  FModelRedo.Add(FModel.CommaText);
  FModel.CommaText := FModelUndo[FModelUndo.Count - 1];
  FModelUndo.Delete(FModelUndo.Count - 1);
end;

procedure TTyGridTreeTest.ModelRedo;
begin
  AssertTrue('precondition: something to redo', FG.CanRedo);
  FG.Redo;
  FModelUndo.Add(FModel.CommaText);
  FModel.CommaText := FModelRedo[FModelRedo.Count - 1];
  FModelRedo.Delete(FModelRedo.Count - 1);
end;

procedure TTyGridTreeTest.ModelCheck(const AWhat: string);
var r: Integer;
begin
  AssertEquals(AWhat + ': rows', FModel.Count, FG.RowCount);
  for r := 0 to FG.RowCount - 1 do
  begin
    AssertEquals(AWhat + ': the node on row ' + IntToStr(r), FModel[r], FG.Cells[0, r]);
    AssertEquals(AWhat + ': the flag of ' + FModel[r] + ' (row ' + IntToStr(r) + ')',
      FModelCollapsed.IndexOf(FModel[r]) >= 0, FG.NodeCollapsed(r));
  end;
  for r := FG.RowCount to FG.RowCount + 4 do
    AssertFalse(AWhat + ': no flag past the last row', FG.NodeCollapsed(r));
end;

{ Breaks when undo or redo puts a collapsed flag back by row number (ApplyUndoStep writing
  the flags each row had) instead of undoing the shift or the move on the flags as they are
  then, or when a row an undo takes away leaves its flag behind or comes back without it. }
procedure TTyGridTreeTest.TestUndoAndRedoKeepEachFlagOnItsNode;
begin
  { n0 > n1 > n2 > n3, n4 > n5 n6, n7 > n8 }
  ModelStart([0, 1, 2, 3, 0, 1, 1, 0, 1]);
  { the reviewer's case: an insert, a toggle, undo }
  ModelInsert(0, 'x0', 0);
  ModelToggle('n1');
  ModelCheck('insert, toggle');
  ModelUndo;
  ModelCheck('undo of the insert');
  ModelRedo;
  ModelCheck('redo of the insert');
  ModelUndo;
  ModelCheck('undo again');
  { a collapsed node deleted, another toggled, the delete undone }
  ModelToggle('n4');
  ModelDelete('n4');
  ModelCheck('delete of a collapsed node');
  ModelToggle('n7');
  ModelUndo;
  ModelCheck('undo of the delete: n4 comes back collapsed');
  ModelRedo;
  ModelCheck('redo of the delete');
  ModelUndo;
  ModelCheck('undo of the delete again');
  { a move, a toggle, undo and redo }
  ModelMove('n0', 6);
  ModelToggle('n4');
  ModelCheck('move, toggle');
  ModelUndo;
  ModelCheck('undo of the move');
  ModelRedo;
  ModelCheck('redo of the move');
  ModelUndo;
  { two rows in one go }
  ModelInsertTwo(2, 'y0', 'y1', 2, 3);
  ModelToggle('n1');
  ModelToggle('y0');
  ModelCheck('insert two, toggles');
  ModelUndo;
  ModelCheck('undo of the two: y0 goes with its flag');
  ModelRedo;
  ModelCheck('redo of the two: y0 comes back collapsed');
  { rows added at the end by the row count }
  ModelGrowBy('z0', 'z1', 0, 1);
  ModelToggle('z0');
  ModelUndo;
  ModelCheck('undo of the growth: z0 goes with its flag');
  ModelRedo;
  ModelCheck('redo of the growth: z0 comes back collapsed');
  { several steps back and forth }
  ModelInsert(1, 'w0', 1);
  ModelMove('n7', 0);
  ModelDelete('n2');
  ModelToggle('n4');
  ModelUndo;
  ModelUndo;
  ModelUndo;
  ModelCheck('three undone');
  ModelRedo;
  ModelRedo;
  ModelRedo;
  ModelCheck('three redone');
end;

{ Breaks when the index answers a wrong parent, child count or next sibling. }
procedure TTyGridTreeTest.TestParentChildCountAndSiblingsOfAFourLevelTree;
const
  LV:   array[0..10] of Integer = (0, 1, 2, 3, 3, 2, 1, 0, 1, 2, 0);
  PAR:  array[0..10] of Integer = (-1, 0, 1, 2, 2, 1, 0, -1, 7, 8, -1);
  KIDS: array[0..10] of Integer = (2, 2, 2, 0, 0, 0, 0, 1, 1, 0, 0);
  NEXT: array[0..10] of Boolean = (True, True, True, True, False, False, False,
                                   True, False, False, False);
var r: Integer;
begin
  MakeTree(LV);
  for r := 0 to 10 do
  begin
    AssertEquals('level of ' + IntToStr(r), LV[r], FG.NodeLevelOf(r));
    AssertEquals('parent of ' + IntToStr(r), PAR[r], FG.NodeParent(r));
    AssertEquals('children of ' + IntToStr(r), KIDS[r], FG.NodeChildCount(r));
    AssertEquals('next sibling of ' + IntToStr(r), NEXT[r], FG.NodeHasNextSibling(r));
  end;
  AssertEquals('out of range: no parent', -1, FG.NodeParent(11));
  AssertEquals('out of range: no children', 0, FG.NodeChildCount(-1));
  FG.TreeColumn := -1;
  AssertEquals('no tree: no parent', -1, FG.NodeParent(1));
  AssertEquals('no tree: no children', 0, FG.NodeChildCount(0));
end;

{ Breaks when a level that jumps (0 then 2) is taken as it is. }
procedure TTyGridTreeTest.TestALevelThatSkipsCountsAsOneDeeper;
begin
  { raw 0 2 2 1 5 3 -> 0 1 2 1 2 3 }
  MakeTree([0, 2, 2, 1, 5, 3]);
  AssertEquals(1, FG.NodeLevelOf(1));
  AssertEquals(2, FG.NodeLevelOf(2));
  AssertEquals(1, FG.NodeLevelOf(3));
  AssertEquals(2, FG.NodeLevelOf(4));
  AssertEquals(3, FG.NodeLevelOf(5));
  AssertEquals('the jump is one level under row 0', 0, FG.NodeParent(1));
  AssertEquals(1, FG.NodeParent(2));
  AssertEquals(3, FG.NodeParent(4));
  AssertEquals(4, FG.NodeParent(5));
  AssertEquals('the indent follows the counted level',
    FG.ContentLeft(3), FG.ContentLeft(1));
  { a first row deeper than 0 is a root }
  MakeTree([2, 3, 0]);
  AssertEquals(0, FG.NodeLevelOf(0));
  AssertEquals(1, FG.NodeLevelOf(1));
  AssertEquals(0, FG.NodeParent(1));
end;

{ Breaks when a negative level is not taken as a root. }
procedure TTyGridTreeTest.TestNegativeLevelIsRoot;
begin
  MakeTree([0, 1, -3, 1]);
  AssertEquals(0, FG.NodeLevelOf(2));
  AssertEquals(-1, FG.NodeParent(2));
  AssertEquals(2, FG.NodeParent(3));
  AssertEquals(1, FG.NodeChildCount(0));
  AssertFalse('row 1 is the last child of row 0', FG.NodeHasNextSibling(1));
  AssertTrue('row 2 is a root after row 0', FG.NodeHasNextSibling(0));
end;

{ Breaks when the order asks the host for levels more than once per row (the old upward
  walk asked about every row above, which on a wide tree is quadratic). }
procedure TTyGridTreeTest.TestRebuildingTheOrderAsksEachLevelOnce;
const N = 20000;
var
  i, cnt: Integer;
  lv: array of Integer;
begin
  SetLength(lv, N);
  { roots each with 50 leaf children }
  for i := 0 to N - 1 do
    if (i mod 51) = 0 then lv[i] := 0 else lv[i] := 1;
  MakeTree(lv);
  FG.OnGetHasChildren := @HasChildrenWhenRoot;
  { counted from before the collapse: CollapseAllNodes already rebuilds the order (its
    UpdateScrollBars asks for the row count) }
  FLevelCalls := 0;
  FG.CollapseAllNodes;
  cnt := FG.DisplayRowCount;
  AssertEquals('only the roots are shown', (N + 50) div 51, cnt);
  AssertTrue(Format('levels asked %d times for %d rows', [FLevelCalls, N]),
    FLevelCalls <= 2 * N + 16);
end;

{ Breaks when NodeHasChildren without OnGetHasChildren keeps answering False. }
procedure TTyGridTreeTest.TestWithoutHasChildrenEventParentsAreFound;
begin
  MakeTree([0, 1, 1, 0]);
  FG.OnGetHasChildren := nil;
  AssertTrue('row 0 has children', FG.NodeHasChildren(0));
  AssertFalse('row 1 has none', FG.NodeHasChildren(1));
  AssertFalse('row 3 has none', FG.NodeHasChildren(3));
  AssertFalse('so row 0 has a mark', IsRectEmpty(FG.TreeToggleRect(0)));
  FG.ToggleNode(0);
  AssertEquals('and collapses', 2, FG.DisplayRowCount);
  { with the event the host decides, even for a node with no rows under it yet }
  FG.OnGetHasChildren := @HasChildrenAlways;
  AssertTrue('a node loaded on demand', FG.NodeHasChildren(3));
end;

{ Breaks when TreeChanged does not drop the index. }
procedure TTyGridTreeTest.TestTreeChangedRereadsTheLevels;
begin
  MakeTree([0, 0, 0]);
  SetLength(FLevels, 3);
  FLevels[0] := 0; FLevels[1] := 1; FLevels[2] := 1;
  FG.OnGetNodeLevel := @LevelFromArray;
  FG.OnGetHasChildren := nil;
  AssertEquals('precondition', 0, FG.NodeParent(2));
  FLevels[2] := 2;      { the host's data changed behind the grid's back }
  FG.TreeChanged;
  AssertEquals('read again', 2, FG.NodeLevelOf(2));
  AssertEquals(1, FG.NodeParent(2));
  FG.ToggleNode(0);
  AssertEquals('precondition: row 0 collapsed hides its two', 1, FG.DisplayRowCount);
  FLevels[1] := 0; FLevels[2] := 0;    { a flat list now, behind the grid's back }
  FG.TreeChanged;
  AssertEquals('the order is rebuilt too: nothing is under row 0 any more',
    3, FG.DisplayRowCount);
end;

{ Breaks when assigning OnGetNodeLevel does not drop the index. }
procedure TTyGridTreeTest.TestAssigningTheLevelEventRereadsTheLevels;
begin
  MakeTree([0, 1, 1]);
  AssertEquals('precondition', 0, FG.NodeParent(1));
  FG.OnGetNodeLevel := @LevelZero;
  AssertEquals('a flat list now', -1, FG.NodeParent(1));
  AssertEquals(0, FG.NodeChildCount(0));
end;

{ Breaks when writing a cell does not drop the index (the level is read from a cell). }
{ Breaks when assigning OnGetNodeLevel or OnGetHasChildren runs TreeChanged (a rebuild of the
  order and a repaint) on a grid that has no tree column. }
procedure TTyGridTreeTest.TestAssigningATreeEventWithoutATreeDoesNothingElse;
var n: Integer;
begin
  MakeTree([0, 1, 1]);
  FG.TreeColumn := -1;
  n := FG.Invalidates;
  FG.OnGetNodeLevel := @LevelZero;
  FG.OnGetHasChildren := @HasChildrenAlways;
  AssertEquals('no repaint for a tree that is not there', n, FG.Invalidates);
  FG.TreeColumn := 0;
  AssertEquals('the handler was stored: a flat list now', -1, FG.NodeParent(1));
  AssertTrue('and so was the other', FG.NodeHasChildren(2));
  n := FG.Invalidates;
  FG.OnGetNodeLevel := @LevelFromCell;
  AssertTrue('with a tree column it is a change of the tree', FG.Invalidates > n);
  AssertEquals(0, FG.NodeParent(1));
end;

procedure TTyGridTreeTest.TestEditingALevelCellRereadsTheLevels;
begin
  MakeTree([0, 1, 1]);
  AssertEquals('precondition', 1, FG.NodeLevelOf(2));
  FG.Cells[1, 2] := '2';
  AssertEquals('the new level shows at once, as it did before the index', 2,
    FG.NodeLevelOf(2));
  AssertEquals(1, FG.NodeParent(2));
end;

{ ---- T2 ---- }

function TTyGridTreeTest.Shown: string;
var p: Integer;
begin
  Result := '';
  for p := 0 to FG.DisplayRowCount - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + IntToStr(FG.DisplayRow(p));
  end;
end;

procedure TTyGridTreeTest.MakeThreeLevelTree;
const
  VAL: array[0..9] of Integer = (30, 20, 12, 11, 10, 10, 40, 35, 22, 20);
var r: Integer;
begin
  MakeTree([0, 1, 2, 2, 1, 0, 1, 1, 2, 0]);
  for r := 0 to 9 do FG.Cells[2, r] := IntToStr(VAL[r]);
end;

procedure TTyGridTreeTest.AssertParentsPrecedeChildren(const AWhat: string);
var
  p, q, r, lv, found: Integer;
begin
  for p := 0 to FG.DisplayRowCount - 1 do
  begin
    r := FG.DisplayRow(p);
    lv := FG.NodeLevelOf(r);
    if lv = 0 then Continue;
    found := -1;
    for q := p - 1 downto 0 do
      if FG.NodeLevelOf(FG.DisplayRow(q)) < lv then
      begin
        found := FG.DisplayRow(q);
        Break;
      end;
    AssertEquals(AWhat + ': the row above row ' + IntToStr(r) + ' of a lower level is its parent',
      FG.NodeParent(r), found);
  end;
end;

{ Breaks when the tree's order is not used for a sorted tree (the flat sort scatters the
  children), or when siblings are not sorted among themselves. }
procedure TTyGridTreeTest.TestSortKeepsEveryRowUnderItsParent;
begin
  MakeThreeLevelTree;
  FG.SortByColumn(2, sdAscending);
  AssertEquals('ascending: B(10) [B2 35 [B2a], B1 40], C(20), A(30) [A2 10, A1 20 [A1b 11, A1a 12]]',
    '5,7,8,6,9,0,4,1,3,2', Shown);
  AssertParentsPrecedeChildren('ascending');
  FG.SortByColumn(2, sdDescending);
  AssertEquals('descending', '0,1,2,3,4,9,5,6,7,8', Shown);
  AssertParentsPrecedeChildren('descending');
  FG.ClearSortColumns;
  AssertEquals('no sort key: the data order, as before', '0,1,2,3,4,5,6,7,8,9', Shown);
end;

{ Breaks when equal siblings do not keep their data order (an unstable sort). }
procedure TTyGridTreeTest.TestSortIsStableAmongEqualSiblings;
begin
  { five roots, the first and last two of them equal; a child under root 0 }
  MakeTree([0, 1, 0, 0, 0, 0]);
  FG.Cells[2, 0] := '20'; FG.Cells[2, 1] := '99'; FG.Cells[2, 2] := '20';
  FG.Cells[2, 3] := '10'; FG.Cells[2, 4] := '20'; FG.Cells[2, 5] := '20';
  FG.SortByColumn(2, sdAscending);
  AssertEquals('3,0,1,2,4,5', Shown);
  FG.SortByColumn(2, sdDescending);
  AssertEquals('0,1,2,4,5,3', Shown);
end;

{ Breaks when the tree-aware order is applied to a grid without a tree column. }
procedure TTyGridTreeTest.TestSortWithoutATreeIsUnchanged;
begin
  MakeThreeLevelTree;
  FG.TreeColumn := -1;
  FG.SortByColumn(2, sdAscending);
  { one flat list, stable: 10 10 11 12 20 20 22 30 35 40 }
  AssertEquals('4,5,3,2,1,9,8,0,7,6', Shown);
end;

{ Breaks when a sort that moves the data with a tree does not move it in the tree's order. }
procedure TTyGridTreeTest.TestPhysicalSortKeepsTheTree;
begin
  MakeThreeLevelTree;
  FG.SortMode := gsmData;
  FG.SortByColumn(2, sdAscending);
  { the data is now in the order the display showed: B B2 B2a B1 C A A2 A1 A1b A1a }
  AssertEquals('n5', FG.Cells[0, 0]);
  AssertEquals('n7', FG.Cells[0, 1]);
  AssertEquals('n8', FG.Cells[0, 2]);
  AssertEquals('n2', FG.Cells[0, 9]);
  AssertEquals('shown in data order', '0,1,2,3,4,5,6,7,8,9', Shown);
  AssertEquals('n8 (B2a) is still under n7 (B2)', 1, FG.NodeParent(2));
  AssertParentsPrecedeChildren('after the move');
end;

{ Breaks when the filter shows a match without its ancestors (the default mode), or shows
  a row hidden with HideRow because it is an ancestor. }
procedure TTyGridTreeTest.TestFilterKeepsTheAncestorsOfAMatch;
begin
  MakeThreeLevelTree;
  AssertEquals('the default', Ord(tfmWithAncestors), Ord(FG.TreeFilterMode));
  FG.Cells[3, 8] := 'x';         { B2a }
  FG.SetColumnFilter(3, 'x');
  AssertEquals('B, B2 and the match B2a', '5,7,8', Shown);
  FG.Cells[3, 2] := 'x';         { and A1a }
  FG.SetColumnFilter(3, 'x');
  AssertEquals('A, A1, A1a too', '0,1,2,5,7,8', Shown);
  FG.HideRow(7);
  AssertEquals('a row hidden by HideRow stays hidden, even as an ancestor', '0,1,2,5,8', Shown);
end;

{ Breaks when tfmMatchOnly shows anything but the matches. }
procedure TTyGridTreeTest.TestFilterMatchOnly;
begin
  MakeThreeLevelTree;
  FG.TreeFilterMode := tfmMatchOnly;
  FG.Cells[3, 8] := 'x';
  FG.Cells[3, 1] := 'x';
  FG.SetColumnFilter(3, 'x');
  AssertEquals('what a filter did before', '1,8', Shown);
end;

{ Breaks when tfmFullBranch leaves out the descendants of a match or its ancestors. }
procedure TTyGridTreeTest.TestFilterFullBranch;
begin
  MakeThreeLevelTree;
  FG.TreeFilterMode := tfmFullBranch;
  FG.Cells[3, 1] := 'x';         { A1, which has two children }
  FG.SetColumnFilter(3, 'x');
  AssertEquals('A above, A1 and all below it; not its sibling A2', '0,1,2,3', Shown);
  FG.TreeFilterMode := tfmWithAncestors;
  AssertEquals('changing the mode rebuilds the order', '0,1', Shown);
end;

{ Breaks when the filter's ancestors override a collapsed node (it must still hide what is
  under it). }
procedure TTyGridTreeTest.TestFilterUnderACollapsedNodeStaysHidden;
begin
  MakeThreeLevelTree;
  FG.ToggleNode(5);              { B collapsed }
  FG.Cells[3, 8] := 'x';
  FG.SetColumnFilter(3, 'x');
  AssertEquals('B is shown for its match, which it hides', '5', Shown);
  FG.ToggleNode(5);
  AssertEquals('opened, the branch to the match shows', '5,7,8', Shown);
end;

{ Breaks when the tree-aware order is applied to a grouped grid. }
procedure TTyGridTreeTest.TestGroupedGridKeepsItsFlatOrder;
var
  withTree, withoutTree: string;
  r: Integer;
begin
  MakeThreeLevelTree;
  for r := 0 to 9 do
    if r mod 2 = 0 then FG.Cells[3, r] := 'g1' else FG.Cells[3, r] := 'g2';
  FG.GroupByColumn(3);
  FG.SortByColumn(2, sdAscending);
  withTree := '';
  for r := 0 to FG.DisplayRowCount - 1 do withTree := withTree + IntToStr(FG.DisplayRow(r)) + ',';
  FG.TreeColumn := -1;
  withoutTree := '';
  for r := 0 to FG.DisplayRowCount - 1 do withoutTree := withoutTree + IntToStr(FG.DisplayRow(r)) + ',';
  AssertTrue('there are group rows', Pos('-1,', withoutTree) > 0);
  AssertEquals('grouping wins the order', withoutTree, withTree);
end;

{ Breaks when TreeFilterMode is not published, or its default is not the constructor's. }
procedure TTyGridTreeTest.TestTreeFilterModeStreams;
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
    AssertEquals('constructor', Ord(tfmWithAncestors), Ord(src.Grid.TreeFilterMode));
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    AssertEquals('the default is not written', 0, Pos('TreeFilterMode', txt.DataString));
    src.Grid.TreeFilterMode := tfmFullBranch;
    ms.Clear;
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertNotNull(dst.Grid);
    AssertEquals('round trip', Ord(tfmFullBranch), Ord(dst.Grid.TreeFilterMode));
  finally
    dst.Free;
    src.Free;
    txt.Free;
    ms.Free;
  end;
end;

{ ---- T3 ---- }

procedure TTyGridTreeTest.NodeExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
var lv: Integer;
begin
  FLog := FLog + 'E' + IntToStr(ARow) + ' ';
  if ARow = FRefuse then AAllow := False;
  if ARow = FLazyRow then
  begin
    { a node loaded on demand: its two children are added now, below it }
    lv := FG.NodeLevelOf(ARow);
    FG.InsertRow(ARow + 1);
    FG.InsertRow(ARow + 1);
    FG.Cells[0, ARow + 1] := 'lazy1';
    FG.Cells[1, ARow + 1] := IntToStr(lv + 1);
    FG.Cells[0, ARow + 2] := 'lazy2';
    FG.Cells[1, ARow + 2] := IntToStr(lv + 1);
  end;
end;

procedure TTyGridTreeTest.NodeCollapsing(Sender: TObject; ARow: Integer; var AAllow: Boolean);
begin
  FLog := FLog + 'C' + IntToStr(ARow) + ' ';
  if ARow = FRefuse then AAllow := False;
end;

procedure TTyGridTreeTest.NodeExpanded(Sender: TObject; ARow: Integer);
var m: Integer;
begin
  FLog := FLog + 'e' + IntToStr(ARow) + ' ';
  FShownAtEvent := FShownAtEvent + IntToStr(FG.DisplayRowCount) + ' ';
  m := FMeddle;
  FMeddle := 0;            { once }
  case m of
    1: FG.RowCount := 1;
    2: FG.CollapseNode(2);
  end;
end;

procedure TTyGridTreeTest.NodeCollapsed(Sender: TObject; ARow: Integer);
begin
  FLog := FLog + 'c' + IntToStr(ARow) + ' ';
  FShownAtEvent := FShownAtEvent + IntToStr(FG.DisplayRowCount) + ' ';
end;

procedure TTyGridTreeTest.HasChildrenLazy(Sender: TObject; ARow: Integer; var AHas: Boolean);
begin
  { row FLazyRow says it has children though none are loaded yet }
  HasChildrenFromCells(Sender, ARow, AHas);
  if FG.Cells[0, ARow] = 'n2' then AHas := True;
end;

procedure TTyGridTreeTest.HookEvents;
begin
  FLog := '';
  FShownAtEvent := '';
  FRefuse := -1;
  FLazyRow := -1;
  FMeddle := 0;
  FG.OnNodeExpanding := @NodeExpanding;
  FG.OnNodeCollapsing := @NodeCollapsing;
  FG.OnNodeExpanded := @NodeExpanded;
  FG.OnNodeCollapsed := @NodeCollapsed;
end;

{ levels 0 1 2 3 2 1 0 1: nodes with children are 0 (level 0), 1 (1), 2 (2) and 6 (0) }
const FOUR: array[0..7] of Integer = (0, 1, 2, 3, 2, 1, 0, 1);

{ Breaks when ExpandNode does nothing, or opens more than the node. }
procedure TTyGridTreeTest.TestExpandNodeExpandsOnlyThatNode;
begin
  MakeTree(FOUR);
  FG.CollapseAllNodes;
  FG.ExpandNode(0);
  AssertEquals('only row 0 opened', '1,2,6', CollapsedRows);
  AssertEquals('0,1,5,6', Shown);
  FG.ExpandNode(3);      { a leaf: nothing }
  AssertEquals('1,2,6', CollapsedRows);
end;

{ Breaks when ARecursive does not reach every node under the node. }
procedure TTyGridTreeTest.TestExpandNodeRecursiveExpandsTheSubtree;
begin
  MakeTree(FOUR);
  FG.CollapseAllNodes;
  FG.ExpandNode(0, True);
  AssertEquals('row 0 and all under it; row 6 is not under it', '6', CollapsedRows);
end;

{ Breaks when CollapseNode does nothing, or ARecursive does not reach the subtree. }
procedure TTyGridTreeTest.TestCollapseNodeRecursiveCollapsesTheSubtree;
begin
  MakeTree(FOUR);
  FG.CollapseNode(1);
  AssertEquals('just row 1', '1', CollapsedRows);
  FG.ExpandAllNodes;
  FG.CollapseNode(0, True);
  AssertEquals('row 0 and its subtree, not row 6', '0,1,2', CollapsedRows);
  AssertEquals('0,6,7', Shown);
end;

{ Breaks when ExpandNodesToLevel takes the wrong side of ALevel. }
procedure TTyGridTreeTest.TestExpandToLevel;
begin
  MakeTree(FOUR);
  FG.ExpandNodesToLevel(0);
  AssertEquals('0 collapses all', '0,1,2,6', CollapsedRows);
  FG.ExpandNodesToLevel(1);
  AssertEquals('level 0 open', '1,2', CollapsedRows);
  AssertEquals('0,1,5,6,7', Shown);
  FG.ExpandNodesToLevel(2);
  AssertEquals('levels 0 and 1 open', '2', CollapsedRows);
  FG.ExpandNodesToLevel(1);
  AssertEquals('and back', '1,2', CollapsedRows);
end;

{ Breaks when OnNodeExpanding cannot refuse, or a refusal stops the other nodes. }
procedure TTyGridTreeTest.TestExpandingCanBeRefused;
begin
  MakeTree(FOUR);
  FG.CollapseAllNodes;
  HookEvents;
  FRefuse := 2;
  FG.ExpandAllNodes;
  AssertEquals('row 2 refused, the others opened', '2', CollapsedRows);
  AssertTrue('the refused one is not told it expanded: ' + FLog, Pos('e2 ', FLog) = 0);
  AssertTrue('the others are: ' + FLog, Pos('e6 ', FLog) > 0);
  FLog := '';
  FG.ToggleNode(2);
  AssertEquals('the toggle is refused too', '2', CollapsedRows);
  AssertEquals('E2 ', FLog);
end;

{ Breaks when OnNodeCollapsing cannot refuse. }
procedure TTyGridTreeTest.TestCollapsingCanBeRefused;
begin
  MakeTree(FOUR);
  HookEvents;
  FRefuse := 0;
  FG.CollapseAllNodes;
  AssertEquals('row 0 refused', '1,2,6', CollapsedRows);
  AssertTrue(FLog, Pos('c0 ', FLog) = 0);
  FG.CollapseNode(0);
  AssertEquals('still refused', '1,2,6', CollapsedRows);
end;

{ Breaks when ExpandAllNodes skips the events, or tells a node twice or one that did not change. }
procedure TTyGridTreeTest.TestEventsFireOncePerChangedNode;
begin
  MakeTree(FOUR);
  FG.CollapseNode(0);
  FG.CollapseNode(2);
  FG.CollapseNode(6);
  HookEvents;
  FG.ExpandAllNodes;
  AssertEquals('three pairs, asked before and told after', 'E0 E2 E6 e0 e2 e6 ', FLog);
  FLog := '';
  FG.CollapseAllNodes;
  AssertEquals('C0 C1 C2 C6 c0 c1 c2 c6 ', FLog);
  FLog := '';
  FG.ToggleNode(1);
  AssertEquals('a toggle is one change', 'E1 e1 ', FLog);
end;

{ Breaks when an event fires for a node whose state does not change. }
procedure TTyGridTreeTest.TestNoEventWhenNothingChanges;
begin
  MakeTree(FOUR);
  HookEvents;
  FG.ExpandNode(0);          { already open }
  FG.ExpandAllNodes;         { all open }
  FG.CollapseNode(3);        { a leaf }
  FG.ExpandNodesToLevel(9);  { all open already }
  AssertEquals('', FLog);
  FG.CollapseAllNodes;
  FLog := '';
  FG.CollapseAllNodes;
  FG.ExpandNodesToLevel(0);
  AssertEquals('', FLog);
end;

{ Breaks when the ...ed events fire before the order is rebuilt. }
procedure TTyGridTreeTest.TestTheEventsComeAfterTheOrderIsRebuilt;
begin
  MakeTree(FOUR);
  HookEvents;
  FG.CollapseAllNodes;
  AssertEquals('each collapsed event sees the final order: rows 0 and 6',
    '2 2 2 2 ', FShownAtEvent);
end;

{ Breaks when rows the host adds inside OnNodeExpanding are not read as the node's children,
  or the node that ends expanded is another one. }
procedure TTyGridTreeTest.TestRowsInsertedWhileExpandingLandUnderTheNode;
begin
  MakeTree([0, 1, 1, 0, 1]);
  FG.OnGetHasChildren := @HasChildrenLazy;
  FG.CollapseNode(2);        { 'n2' has no rows yet, but says it has children }
  AssertEquals('precondition', '2', CollapsedRows);
  HookEvents;
  FLazyRow := 2;
  FG.ExpandNode(2);
  AssertEquals('n2 is still row 2 and open', '', CollapsedRows);
  AssertEquals('n2', FG.Cells[0, 2]);
  AssertEquals('its two new rows are its children', 2, FG.NodeChildCount(2));
  AssertEquals(2, FG.NodeParent(4));
  AssertEquals('shown under it', '0,1,2,3,4,5,6', Shown);
  AssertEquals('told about row 2', 'E2 e2 ', FLog);
end;

{ Breaks when the mark's click does not go through the events. }
procedure TTyGridTreeTest.TestAClickOnTheMarkFiresTheEvents;
var r: TRect;
begin
  MakeTree(FOUR);
  HookEvents;
  r := FG.TreeToggleRect(1);
  FG.ClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertEquals('collapsed by the click', '1', CollapsedRows);
  AssertEquals('C1 c1 ', FLog);
end;

{ Breaks when EndNodeChanges tells the host about every node it remembered, without asking
  whether the row is still there and still in the state it reports. }
procedure TTyGridTreeTest.TestNoEventForARowTheHostTookAwayOrTurnedBack;
begin
  MakeTree(FOUR);
  FG.CollapseNode(0);
  FG.CollapseNode(2);
  FG.CollapseNode(6);
  HookEvents;
  FMeddle := 1;                 { the first OnNodeExpanded leaves one row }
  FG.ExpandAllNodes;
  AssertEquals('rows 2 and 6 are gone: no word of them', 'E0 E2 E6 e0 ', FLog);
  MakeTree(FOUR);
  FG.CollapseNode(0);
  FG.CollapseNode(2);
  FG.CollapseNode(6);
  HookEvents;
  FMeddle := 2;                 { the first OnNodeExpanded collapses row 2 again }
  FG.ExpandAllNodes;
  AssertEquals('row 2 is collapsed again: it is not told it expanded',
    'E0 E2 E6 e0 C2 c2 e6 ', FLog);
end;

{ ---- T4: the grid's tree lines and mark ---- }

procedure TTyGridTreeTest.MakeWideFour;
begin
  MakeTree(FOUR);
  TTyColumn(FG.Header.Columns.Items[0]).Width := 200;
end;

function TTyGridTreeTest.CellBand(ACol, APos: Integer): TRect;
begin
  Result := FG.CellVisibleRect(ACol, FG.DisplayRow(APos));
end;

function TTyGridTreeTest.IsRed(ABmp: TBGRABitmap; X, Y: Integer): Boolean;
var p: TBGRAPixel;
begin
  if (X < 0) or (Y < 0) or (X >= ABmp.Width) or (Y >= ABmp.Height) then Exit(False);
  p := ABmp.GetPixel(X, Y);
  Result := (p.red > 200) and (p.green < 60) and (p.blue < 60);
end;

function TTyGridTreeTest.RedIn(ABmp: TBGRABitmap; const R: TRect): Integer;
var x, y: Integer;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
      if IsRed(ABmp, x, y) then Inc(Result);
end;

function TTyGridTreeTest.TreeIndentHash: string;
var
  bmp: TBGRABitmap;
  p, r, x, y: Integer;
  cell: TRect;
  h: LongWord;
  px: TBGRAPixel;
begin
  Result := '';
  bmp := FG.Render;
  try
    for p := 0 to FG.DisplayRowCount - 1 do
    begin
      r := FG.DisplayRow(p);
      cell := FG.CellVisibleRect(0, r);
      h := 2166136261;
      for y := cell.Top to cell.Bottom - 1 do
        for x := cell.Left to cell.Left + FG.ContentLeft(r) - 1 do
        begin
          px := bmp.GetPixel(x, y);
          h := (h xor (LongWord(x - cell.Left) * 65599 + LongWord(y - cell.Top))) * 16777619;
          h := (h xor ((LongWord(px.red) shl 16) or (LongWord(px.green) shl 8) or px.blue))
            * 16777619;
        end;
      Result := Result + IntToHex(h, 8) + ' ';
    end;
  finally
    bmp.Free;
  end;
end;

{ Breaks when any new token changes the look of a tree column that sets none of them. The
  hashes were taken before the tokens existed. #350 gave the grid the tree view's lines by
  default; TreeLines := tlNone is the look it had before. }
procedure TTyGridTreeTest.TestDefaultsDrawExactlyWhatTheyDrew;
var
  a, b: TBGRABitmap;
  x, y, diff: Integer;
  pa, pb: TBGRAPixel;
begin
  MakeWideFour;
  FG.TreeLines := tlNone;
  FG.ToggleNode(6);
  AssertEquals('as before the tokens',
    '0B928812 7EC5FBA3 A0B7ACC3 36139545 3A9F76C5 5C5E4B85 3B4E86BF ', TreeIndentHash);
  a := FG.Render;
  FG.StyleOverride := '--grid-tree-lines: none; --grid-tree-lines-style: solid; ' +
    '--grid-tree-expander: chevron; --grid-tree-root: 1';
  b := FG.Render;
  try
    diff := 0;
    for y := 0 to a.Height - 1 do
      for x := 0 to a.Width - 1 do
      begin
        pa := a.GetPixel(x, y); pb := b.GetPixel(x, y);
        if (pa.red <> pb.red) or (pa.green <> pb.green) or (pa.blue <> pb.blue) then Inc(diff);
      end;
    AssertEquals('the tokens set to their defaults draw the same', 0, diff);
  finally
    b.Free;
    a.Free;
  end;
end;

{ Breaks when guides miss an ancestor's slot, or draw in the row's own slot. }
procedure TTyGridTreeTest.TestGuidesInkTheAncestorsSlotsNotTheRowsOwn;
var
  bmp: TBGRABitmap;
  band, own: TRect;
  lvl: Integer;
  anc: array[0..2] of Integer;
  i, n: Integer;
begin
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-color: #ff0000';
  band := CellBand(0, 3);                 { row 3, level 3: ancestors rows 2, 1, 0 }
  anc[0] := 0; anc[1] := 1; anc[2] := 2;
  bmp := FG.Render;
  try
    { the whole height of the row but the grid line along its bottom }
    for i := 0 to 2 do
    begin
      n := RedIn(bmp, Rect(FG.TreeToggleRect(anc[i]).Left, band.Top,
          FG.TreeToggleRect(anc[i]).Right, band.Bottom));
      AssertTrue(Format('a guide in ancestor row %d''s slot (%d px)', [anc[i], n]),
        n >= band.Bottom - band.Top - 1);
    end;
    lvl := FG.NodeLevelOf(3);
    own := Rect(band.Left + lvl * 16, band.Top, band.Left + (lvl + 1) * 16, band.Bottom);
    AssertEquals('nothing in the row''s own slot', 0, RedIn(bmp, own));
    AssertEquals('a root row has no line at all', 0, RedIn(bmp, CellBand(0, 0)));
    own := CellBand(0, 7);                { row 7, under row 6: the last root }
    AssertTrue('a guide runs under a last child''s parent too (classic would not)',
      IsRed(bmp, own.Left + 8, own.Top + 1));
  finally
    bmp.Free;
  end;
  FG.Cells[0, 3] := '';
  bmp := FG.Render;
  try
    AssertTrue('a cell with no text keeps its lines, or they would break',
      RedIn(bmp, Rect(FG.TreeToggleRect(0).Left, band.Top, FG.TreeToggleRect(0).Right,
        band.Bottom)) >= band.Bottom - band.Top - 1);
  finally
    bmp.Free;
  end;
end;

{ Breaks when none draws a line. (#350: the default is the tree view's lines, guides in the
  default theme -- no longer none.) }
procedure TTyGridTreeTest.TestNoneDrawsNoLines;
var bmp: TBGRABitmap;
begin
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-lines-color: #ff0000';
  bmp := FG.Render;
  try
    AssertTrue('without --grid-tree-lines of its own: the tree view''s guides',
      RedIn(bmp, Rect(0, 0, 400, 300)) > 0);
  finally
    bmp.Free;
  end;
  FG.StyleOverride := '--grid-tree-lines: none; --grid-tree-lines-color: #ff0000';
  bmp := FG.Render;
  try
    AssertEquals('none', 0, RedIn(bmp, Rect(0, 0, 400, 300)));
  finally
    bmp.Free;
  end;
end;

{ Breaks when classic draws no elbow from the node's line to its content. }
procedure TTyGridTreeTest.TestClassicRunsFromTheLineToTheContent;
var
  bmp: TBGRABitmap;
  band: TRect;
  midY, x0, x1, reds: Integer;
begin
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-color: #ff0000';
  band := CellBand(0, 4);                 { row 4: a level 2 leaf }
  midY := band.Top + (band.Bottom - band.Top) div 2;
  x0 := band.Left + 2 * 16 + 8;           { its own line }
  x1 := band.Left + FG.ContentLeft(4);    { where its content starts }
  bmp := FG.Render;
  try
    reds := RedIn(bmp, Rect(x0, midY, x1, midY + 1));
    AssertEquals('a horizontal run from its line to its content', x1 - x0, reds);
    AssertTrue('the line comes down to it from the row''s top',
      IsRed(bmp, x0, band.Top) and IsRed(bmp, x0, midY - 1));
    AssertFalse('and stops: no sibling below it', IsRed(bmp, x0, band.Bottom - 1));
    AssertTrue('row 1''s line runs on through row 4: row 5 is its sibling',
      IsRed(bmp, band.Left + 1 * 16 + 8, band.Top + 1));
    AssertTrue('row 0''s line runs on through row 4: row 6 is its sibling',
      IsRed(bmp, band.Left + 8, band.Top + 1));
    band := CellBand(0, 7);               { row 7, under row 6, the last root }
    AssertFalse('row 6 has no sibling below: classic runs no line of its through row 7',
      IsRed(bmp, band.Left + 8, band.Top + 1));
  finally
    bmp.Free;
  end;
end;

{ Breaks when --grid-tree-lines-style is not read. }
procedure TTyGridTreeTest.TestDottedLinesHaveGaps;
var
  bmp: TBGRABitmap;
  band: TRect;
  y, x, reds, gaps: Integer;
begin
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-style: dotted; ' +
    '--grid-tree-lines-color: #ff0000';
  band := CellBand(0, 3);
  x := band.Left + 8;                     { row 0's guide }
  bmp := FG.Render;
  try
    reds := 0; gaps := 0;
    for y := band.Top to band.Bottom - 1 do
      if IsRed(bmp, x, y) then Inc(reds) else Inc(gaps);
    AssertTrue(Format('dots (%d) and gaps (%d) in turn', [reds, gaps]),
      (reds > 3) and (gaps > 3));
    for y := band.Top to band.Bottom - 2 do
      AssertFalse('no two dots in a row', IsRed(bmp, x, y) and IsRed(bmp, x, y + 1));
  finally
    bmp.Free;
  end;
end;

{ Breaks when plus-minus draws a chevron, or the box does not change between - and +. }
procedure TTyGridTreeTest.TestPlusMinusIsASquareThatTurnsFromMinusToPlus;
var
  a, b: TBGRABitmap;
  tg, box: TRect;
  x, y, cx, inkA, inkB: Integer;
begin
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-expander: plus-minus; --grid-tree-lines-color: #ff0000';
  tg := FG.TreeToggleRect(1);
  a := FG.Render;
  FG.ToggleNode(1);
  b := FG.Render;
  try
    box := Rect(MaxInt, MaxInt, -1, -1);
    for y := tg.Top to tg.Bottom - 1 do
      for x := tg.Left to tg.Right - 1 do
        if IsRed(a, x, y) then
        begin
          if x < box.Left then box.Left := x;
          if x >= box.Right then box.Right := x + 1;
          if y < box.Top then box.Top := y;
          if y >= box.Bottom then box.Bottom := y + 1;
        end;
    AssertTrue('a box in the line colour inside the mark''s rectangle', box.Right > box.Left);
    AssertTrue(Format('square within 1 px (%d x %d)', [box.Right - box.Left, box.Bottom - box.Top]),
      Abs((box.Right - box.Left) - (box.Bottom - box.Top)) <= 1);
    AssertTrue('a box, not a chevron: 9 px at 96 dpi', box.Right - box.Left >= 7);
    { the sign: dark ink down the box's centre column only when collapsed (+) }
    cx := (box.Left + box.Right - 1) div 2;
    inkA := 0; inkB := 0;
    for y := box.Top + 1 to box.Bottom - 2 do
    begin
      if a.GetPixel(cx, y).red + a.GetPixel(cx, y).green + a.GetPixel(cx, y).blue < 300 then Inc(inkA);
      if b.GetPixel(cx, y).red + b.GetPixel(cx, y).green + b.GetPixel(cx, y).blue < 300 then Inc(inkB);
    end;
    AssertTrue(Format('expanded: a minus, one dark pixel down the middle (%d)', [inkA]), inkA <= 1);
    AssertTrue(Format('collapsed: a plus (%d)', [inkB]), inkB >= 3);
  finally
    b.Free;
    a.Free;
  end;
end;

{ Breaks when the lines ignore --grid-tree-lines-color, or default to anything but the
  colour a tree view's lines have (#350: it was the grid's line colour). }
procedure TTyGridTreeTest.TestTheLineColourIsATreeViewsUnlessSet;
var
  bmp: TBGRABitmap;
  band: TRect;
  p: TBGRAPixel;
begin
  FCtl.LoadThemeCss(
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { color: #000000; } TyTreeView { border-color: #0000FF; }');
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-lines: guides';
  band := CellBand(0, 3);
  bmp := FG.Render;
  try
    p := bmp.GetPixel(band.Left + 8, band.Top + 2);
    AssertTrue(Format('a tree view''s line colour (%d,%d,%d)', [p.red, p.green, p.blue]),
      (p.blue > 200) and (p.red < 60) and (p.green < 60));
  finally
    bmp.Free;
  end;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-color: #00ff00';
  bmp := FG.Render;
  try
    p := bmp.GetPixel(band.Left + 8, band.Top + 2);
    AssertTrue(Format('the token''s (%d,%d,%d)', [p.red, p.green, p.blue]),
      (p.green > 200) and (p.red < 60) and (p.blue < 60));
  finally
    bmp.Free;
  end;
end;

{ Breaks when --grid-tree-root: 0 leaves the root its mark or its indent slot. }
procedure TTyGridTreeTest.TestRootZeroStartsWhereAPlainCellsTextWould;
var
  bmp: TBGRABitmap;
  cell0, cell2: TRect;
  x, y, first0, first2: Integer;
  r: TRect;
begin
  MakeWideFour;
  TTyColumn(FG.Header.Columns.Items[2]).Width := 200;
  FG.Cells[2, 0] := FG.Cells[0, 0];       { the same text in a plain column }
  FG.StyleOverride := '--grid-tree-root: 0';
  AssertEquals('a root has no indent', 0, FG.ContentLeft(0));
  AssertTrue('nor a mark', IsRectEmpty(FG.TreeToggleRect(0)));
  AssertEquals('every level one step less', 2 * 16, FG.ContentLeft(2));
  r := FG.TreeToggleRect(1);
  AssertEquals('level 1''s mark in the first slot', FG.CellVisibleRect(0, 1).Left, r.Left);
  cell0 := FG.CellVisibleRect(0, 0);
  cell2 := FG.CellVisibleRect(2, 0);
  bmp := FG.Render;
  try
    first0 := -1; first2 := -1;
    for x := cell0.Left + 3 to cell0.Right - 1 do
    begin
      for y := cell0.Top to cell0.Bottom - 1 do
        if bmp.GetPixel(x, y).red + bmp.GetPixel(x, y).green + bmp.GetPixel(x, y).blue < 400 then
        begin first0 := x - cell0.Left; Break; end;
      if first0 >= 0 then Break;
    end;
    for x := cell2.Left + 3 to cell2.Right - 1 do
    begin
      for y := cell2.Top to cell2.Bottom - 1 do
        if bmp.GetPixel(x, y).red + bmp.GetPixel(x, y).green + bmp.GetPixel(x, y).blue < 400 then
        begin first2 := x - cell2.Left; Break; end;
      if first2 >= 0 then Break;
    end;
  finally
    bmp.Free;
  end;
  AssertTrue('precondition: text drawn', first2 > 0);
  AssertEquals('the root''s text starts where the plain cell''s does', first2, first0);
  { a click on a level 1 node's mark still toggles it }
  FG.ClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertTrue('the mark is where it is drawn', FG.NodeCollapsed(1));
end;

{ Breaks when the mark is drawn somewhere its hit rectangle is not. }
procedure TTyGridTreeTest.TestTheMarkIsHitWhereItIsDrawn;
var
  pass: Integer;
  bmp: TBGRABitmap;
  tg, cellR: TRect;
  x, y, inside, outside: Integer;
  p: TBGRAPixel;
begin
  for pass := 0 to 1 do
  begin
    MakeWideFour;
    if pass = 1 then
      FG.StyleOverride := '--grid-tree-expander: plus-minus; --grid-tree-lines-color: #ff0000';
    tg := FG.TreeToggleRect(2);
    cellR := FG.CellVisibleRect(0, 2);
    bmp := FG.Render;
    try
      inside := 0; outside := 0;
      { the mark's ink: the cell's left part up to the content, row 2 being level 2 }
      for y := cellR.Top + 1 to cellR.Bottom - 2 do
        for x := cellR.Left + 2 * 16 - 4 to cellR.Left + FG.ContentLeft(2) - 1 do
        begin
          p := bmp.GetPixel(x, y);
          if p.red + p.green + p.blue < 700 then
            if PtInRect(tg, Point(x, y)) then Inc(inside) else Inc(outside);
        end;
    finally
      bmp.Free;
    end;
    AssertTrue('pass ' + IntToStr(pass) + ': the mark has ink', inside > 3);
    AssertEquals('pass ' + IntToStr(pass) + ': and none outside its rectangle', 0, outside);
    FG.ClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
    AssertTrue('pass ' + IntToStr(pass) + ': a click there toggles it', FG.NodeCollapsed(2));
    FG.Free;
  end;
end;

{ Breaks when the lines are not mirrored with the indent in right-to-left. }
procedure TTyGridTreeTest.TestRightToLeftMirrorsTheLines;
var
  bmp: TBGRABitmap;
  band, t0, t2: TRect;
  midY: Integer;
begin
  MakeWideFour;
  FG.BiDiMode := bdRightToLeft;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-color: #ff0000';
  band := CellBand(0, 3);
  t0 := FG.TreeToggleRect(0);
  t2 := FG.TreeToggleRect(2);
  AssertTrue('precondition: mirrored, the deeper slot is left of the root''s', t2.Right <= t0.Left);
  bmp := FG.Render;
  try
    AssertTrue('row 0''s guide in its mirrored slot',
      RedIn(bmp, Rect(t0.Left, band.Top, t0.Right, band.Bottom)) >= band.Bottom - band.Top - 1);
    AssertTrue('row 2''s guide in its mirrored slot',
      RedIn(bmp, Rect(t2.Left, band.Top, t2.Right, band.Bottom)) >= band.Bottom - band.Top - 1);
    AssertEquals('nothing in the unmirrored place of row 0''s slot', 0,
      RedIn(bmp, Rect(band.Left, band.Top, band.Left + 16, band.Bottom)));
  finally
    bmp.Free;
  end;
  { classic elbows and boxed +/-: the elbow's stub runs from the node's line to its content,
    which is on the left now, and the box sits in the mirrored slot }
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-expander: plus-minus; ' +
    '--grid-tree-lines-color: #ff0000';
  band := CellBand(0, 4);                 { row 4: a level 2 leaf, its line 40 px in }
  midY := band.Top + (band.Bottom - band.Top) div 2;
  t2 := FG.TreeToggleRect(1);             { row 1's box }
  bmp := FG.Render;
  try
    AssertTrue('row 4''s stub, mirrored: left of its line, towards its content',
      RedIn(bmp, Rect(band.Right - 50, midY, band.Right - 38, midY + 1)) >= 6);
    AssertEquals('and not where it would be left to right', 0,
      RedIn(bmp, Rect(band.Left + 38, midY, band.Left + 50, midY + 1)));
    AssertTrue('row 1''s box in its mirrored slot',
      RedIn(bmp, t2) >= 4 * 7);
    t0 := CellBand(0, 1);
    AssertEquals('and nothing of it in the unmirrored slot', 0,
      RedIn(bmp, Rect(t0.Left + 16, t0.Top, t0.Left + 32, t0.Bottom)));
  finally
    bmp.Free;
  end;
end;

var
  GFirstDiff: string = '';    { where DiffShifted found its first difference, for the message }

{ Pixels of AB in ARect that differ from AA's at the same place moved by (ADx, ADy). }
function DiffShifted(AA, AB: TBGRABitmap; const ARect: TRect; ADx, ADy: Integer): Integer;
var
  x, y: Integer;
  pa, pb: TBGRAPixel;
begin
  Result := 0;
  for y := ARect.Top to ARect.Bottom - 1 do
    for x := ARect.Left to ARect.Right - 1 do
    begin
      pa := AA.GetPixel(x + ADx, y + ADy);
      pb := AB.GetPixel(x, y);
      if (pa.red <> pb.red) or (pa.green <> pb.green) or (pa.blue <> pb.blue) then
      begin
        if Result = 0 then
          GFirstDiff := Format(' first at (%d,%d): %d,%d,%d vs %d,%d,%d',
            [x, y, pb.red, pb.green, pb.blue, pa.red, pa.green, pa.blue]);
        Inc(Result);
      end;
    end;
end;

{ Breaks when the dash pattern of the tree lines takes its phase from the screen (the pen's
  origin in DrawTreeLines) rather than from the content: the grid keeps its picture when it
  scrolls and paints only the strip that comes into view, and that strip's dashes then do not
  meet the kept ones unless the scroll is a whole number of dash periods. }
procedure TTyGridTreeTest.TestDashedLinesKeepTheirPlaceWhenTheGridScrolls;
const
  STYLES: array[0..2] of string = ('dotted', '6px 3px', 'solid');
  STEPS: array[0..1] of Integer = (21, 1);
var
  lv: array of Integer;
  i, s, k, before, d, y, maxRun, maxGap: Integer;
  a, b: TBGRABitmap;
  strip: TRect;
  px: TBGRAPixel;
begin
  SetLength(lv, 100);
  for i := 0 to 99 do if i = 0 then lv[i] := 0 else lv[i] := 1;
  for s := 0 to High(STYLES) do
    for k := 0 to High(STEPS) do
    begin
      MakeTree(lv);
      FG.DefaultRowHeight := 21;            { not a whole number of either period }
      TTyColumn(FG.Header.Columns.Items[0]).Width := 200;
      FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-style: ' + STYLES[s] +
        '; --grid-tree-lines-color: #ff0000';
      a := FG.Render;                       { a full frame: the picture to keep }
      a.Free;
      before := FG.FastFrames;
      FG.ScrollBy(STEPS[k]);
      a := FG.Render;
      FG.Forget;
      b := FG.Render;                       { the same content, painted whole }
      try
        AssertTrue('precondition: the scroll took the fast path', FG.FastFrames > before);
        strip := FG.CellRect(0, 50);
        strip := Rect(strip.Left, 0, strip.Left + 16, FG.Height);   { row 0's guide's slot }
        GFirstDiff := '';
        d := DiffShifted(b, a, strip, 0, 0);
        AssertEquals(Format('%s, scrolled by %d: the fast frame is the full repaint%s',
          [STYLES[s], STEPS[k], GFirstDiff]), 0, d);
        if s = 1 then
        begin
          { and one pattern runs down through the rows, not one started again in each: every
            pixel of the guide is what the pixel one period (9 px) further down is, across
            the rows of 21 px (a grid line's pixel, neither red nor white, is passed over) }
          maxRun := 0;
          maxGap := 0;
          for y := 0 to strip.Bottom - 40 do
          begin
            px := b.GetPixel(strip.Left + 8, y);
            if not (IsRed(b, strip.Left + 8, y)
                    or ((px.red = 255) and (px.green = 255) and (px.blue = 255))) then Continue;
            px := b.GetPixel(strip.Left + 8, y + 9);
            if not (IsRed(b, strip.Left + 8, y + 9)
                    or ((px.red = 255) and (px.green = 255) and (px.blue = 255))) then Continue;
            Inc(maxGap);
            if IsRed(b, strip.Left + 8, y) <> IsRed(b, strip.Left + 8, y + 9) then Inc(maxRun);
          end;
          AssertTrue('precondition: pixels compared', maxGap > 100);
          AssertEquals('pixels unlike the one a period below', 0, maxRun);
        end;
      finally
        a.Free;
        b.Free;
      end;
      FreeAndNil(FG);
    end;
  { across too: a tree column that scrolls under a frozen one keeps its dashes on its lines }
  MakeTree(FOUR);
  FG.TreeColumn := 1;
  TTyColumn(FG.Header.Columns.Items[1]).Width := 200;
  FG.FixedCols := 1;
  FG.SetBounds(0, 0, 300, 300);
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-style: 6px 3px; ' +
    '--grid-tree-lines-color: #ff0000';
  a := FG.Render;
  FG.SetScrollXPx(30);
  b := FG.Render;
  try
    for i := 0 to 7 do
    begin
      strip := FG.CellVisibleRect(1, i);
      strip.Right := FG.CellRect(1, i).Left + FG.ContentLeft(i);
      if strip.Right <= strip.Left then Continue;
      GFirstDiff := '';
      d := DiffShifted(a, b, strip, 30, 0);
      AssertEquals('row ' + IntToStr(i) + ', scrolled across by 30' + GFirstDiff, 0, d);
    end;
  finally
    a.Free;
    b.Free;
  end;
end;

{ Breaks when the cell renderer skips the mark of a tree cell whose text is empty (the check
  for an empty cell coming before the mark in RenderCells): the lines and the hit rectangle
  stay, the mark is not drawn. }
procedure TTyGridTreeTest.TestAnEmptyTreeCellShowsItsMark;
var
  pass, d, ink, x, y: Integer;
  a, b: TBGRABitmap;
  slot, tg: TRect;
  p: TBGRAPixel;
begin
  for pass := 0 to 1 do
  begin
    MakeWideFour;
    if pass = 1 then
      FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-expander: plus-minus; ' +
        '--grid-tree-lines-color: #ff0000';
    slot := FG.CellRect(0, 1);
    slot.Right := slot.Left + FG.ContentLeft(1);   { the indent, left of the text }
    tg := FG.TreeToggleRect(1);
    a := FG.Render;
    FG.Cells[0, 1] := '';
    b := FG.Render;
    try
      ink := 0;
      for y := tg.Top to tg.Bottom - 1 do
        for x := tg.Left to tg.Right - 1 do
        begin
          p := b.GetPixel(x, y);
          if p.red + p.green + p.blue < 600 then Inc(ink);
        end;
      AssertTrue('pass ' + IntToStr(pass) + ': the empty cell''s mark has ink', ink > 3);
      GFirstDiff := '';
      d := DiffShifted(a, b, slot, 0, 0);
      AssertEquals('pass ' + IntToStr(pass) + ': the indent looks as it did with text' +
        GFirstDiff, 0, d);
    finally
      a.Free;
      b.Free;
    end;
    FreeAndNil(FG);
  end;
end;

{ Breaks when, under --grid-tree-root: 0, a root's collapsed flag still hides its children
  (RowCollapsedByTree / BuildTreeOrder), when a call, a key or a double-click still collapses a
  root (SetNodeState), or when a change of the token is not seen (StyleLayoutChanged). }
procedure TTyGridTreeTest.TestRootZeroKeepsTheRootsOpen;
var r: TRect;
begin
  MakeTree(FOUR);                       { roots 0 and 6 }
  (FG.Header.Columns.Items[0] as TTyGridColumn).ReadOnly := True;
  FG.StyleOverride := '--grid-tree-root: 0';
  HookEvents;
  FG.CollapseAllNodes;
  AssertEquals('the roots stay open, the others collapse', '1,2', CollapsedRows);
  AssertEquals('and no word of the roots', 'C1 C2 c1 c2 ', FLog);
  FG.ExpandAllNodes;
  FLog := '';
  FG.ExpandNodesToLevel(0);
  AssertEquals('to level 0: the same', '1,2', CollapsedRows);
  AssertEquals('C1 C2 c1 c2 ', FLog);
  FG.ExpandAllNodes;
  FLog := '';
  FG.CollapseNode(0, True);
  AssertEquals('a root''s subtree collapses, the root does not', '1,2', CollapsedRows);
  FG.ExpandAllNodes;
  FLog := '';
  FG.Row := 0;
  FG.Col := 0;
  FG.PressKey(VK_LEFT, [ssAlt]);
  FG.PressKey(VK_SUBTRACT, []);
  r := FG.CellVisibleRect(0, 6);
  FG.DoubleClickAt(r.Right - 5, (r.Top + r.Bottom) div 2);
  FG.ToggleNode(6);
  AssertEquals('Alt+Left, -, a double-click, ToggleNode: nothing collapses', '', CollapsedRows);
  AssertEquals('and nothing is told', '', FLog);
  AssertEquals('every row is shown', 8, FG.DisplayRowCount);
  { a root collapsed while the roots had marks: its flag is kept, and does not count while
    they have none }
  FG.StyleOverride := '';
  FG.CollapseNode(0);
  AssertEquals('precondition: with marks, row 0 hides five', 3, FG.DisplayRowCount);
  FG.StyleOverride := '--grid-tree-root: 0';
  AssertEquals('without: it shows them', 8, FG.DisplayRowCount);
  AssertTrue('its flag is kept', FG.NodeCollapsed(0));
  FG.StyleOverride := '';
  AssertEquals('with marks again: hidden again', 3, FG.DisplayRowCount);
  { from a theme as well }
  FCtl.LoadThemeCss(
    ':root { --grid-tree-root: 0; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { color: #000000; }');
  AssertEquals('a theme that sets it', 8, FG.DisplayRowCount);
end;

{ Breaks when classic draws anything of a root's own in the root's row -- a line from the
  row's top, a stub or a line on down to the next root. #350: batch 1 drew the roots' elbows
  (nothing above the first one); the tree view draws none, and the grid now draws as it does.
  The line of a root that has a sibling still runs through its descendants' rows. }
procedure TTyGridTreeTest.TestClassicDrawsNothingAboveTheFirstRoot;
var
  pass, midY, y: Integer;
  bmp: TBGRABitmap;
  band: TRect;
begin
  for pass := 0 to 1 do
  begin
    MakeWideFour;                         { roots: rows 0 and 6 }
    if pass = 0 then
      FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-color: #ff0000'
    else
      FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-expander: plus-minus; ' +
        '--grid-tree-lines-color: #ff0000';
    bmp := FG.Render;
    try
      band := CellBand(0, 0);
      midY := band.Top + (band.Bottom - band.Top) div 2;
      for y := band.Top to band.Bottom - 1 do
        if Abs(y - midY) > 6 then             { pass 1: the root's box is outlined in red }
          AssertFalse(Format('pass %d: nothing of the first root''s own (y %d)', [pass, y]),
            IsRed(bmp, band.Left + 8, y));
      AssertTrue('pass ' + IntToStr(pass) + ': its line runs through its child''s row',
        IsRed(bmp, CellBand(0, 1).Left + 8, CellBand(0, 1).Top + 1));
      band := CellBand(0, 6);
      midY := band.Top + (band.Bottom - band.Top) div 2;
      for y := band.Top to band.Bottom - 1 do
        if Abs(y - midY) > 6 then
          AssertFalse(Format('pass %d: nor of a later root''s (y %d)', [pass, y]),
            IsRed(bmp, band.Left + 8, y));
    finally
      bmp.Free;
    end;
    FreeAndNil(FG);
  end;
end;

function TTyGridTreeTest.ShownSiblingAfter(ANode, APos: Integer): Boolean;
var q: Integer;
begin
  Result := False;
  for q := APos + 1 to FG.DisplayRowCount - 1 do
    if FG.NodeParent(FG.DisplayRow(q)) = FG.NodeParent(ANode) then Exit(True);
end;

procedure TTyGridTreeTest.AssertClassicFollowsShown(const AWhat: string);
var
  bmp: TBGRABitmap;
  p, r, a, x: Integer;
  band: TRect;
begin
  bmp := FG.Render;
  try
    for p := 0 to FG.DisplayRowCount - 1 do
    begin
      r := FG.DisplayRow(p);
      band := CellBand(0, p);
      if band.Bottom > FG.Height - 20 then Break;    { above the bottom scroll bar }
      x := band.Left + FG.NodeLevelOf(r) * 16 + 8;
      { #350: a root has no elbow of its own, as the tree view's roots have none }
      AssertEquals(Format('%s: %s (shown %d) goes on down (a ├, not a └)',
        [AWhat, FG.Cells[0, r], p]), (FG.NodeParent(r) >= 0) and ShownSiblingAfter(r, p),
        IsRed(bmp, x, band.Bottom - 2));
      a := FG.NodeParent(r);
      while a >= 0 do
      begin
        x := band.Left + FG.NodeLevelOf(a) * 16 + 8;
        AssertEquals(Format('%s: the line of %s through %s (shown %d)',
          [AWhat, FG.Cells[0, a], FG.Cells[0, r], p]),
          ShownSiblingAfter(a, p), IsRed(bmp, x, band.Top + 1));
        a := FG.NodeParent(a);
      end;
    end;
  finally
    bmp.Free;
  end;
end;

{ Breaks when classic asks the data whether a sibling follows (NodeHasNextSibling in
  DrawTreeLines) instead of the rows shown (TreeLineContinues): after a sort, a filter or a
  hidden row a level's line ran on below its last shown sibling, down to the bottom of the
  grid, and that sibling had a ├ for a └. }
procedure TTyGridTreeTest.TestClassicLinesFollowTheRowsShown;
const
  { region > country > city > shop, and a value to sort by }
  LV:  array[0..13] of Integer = (0, 1, 2, 3, 3, 2, 3, 1, 2, 3, 0, 1, 2, 3);
  VAL: array[0..13] of Integer = (50, 10, 30, 5, 9, 20, 7, 40, 15, 3, 60, 25, 35, 8);
var
  before, d: Integer;
  a, b: TBGRABitmap;
  strip: TRect;

  procedure Make;
  var i: Integer;
  begin
    MakeTree(LV);
    TTyColumn(FG.Header.Columns.Items[0]).Width := 200;
    FG.SetBounds(0, 0, 400, 340);
    for i := 0 to 13 do FG.Cells[2, i] := IntToStr(VAL[i]);
    FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-color: #ff0000';
  end;

begin
  Make;
  AssertClassicFollowsShown('data order');
  FG.SortByColumn(2, sdDescending);
  AssertEquals('precondition: the sort moved the roots and the countries',
    '10,11,12,13,0,7,8,9,1,2,4,3,5,6', Shown);
  AssertClassicFollowsShown('sorted');
  { the fast frame of a scroll still equals a full repaint }
  FG.SetBounds(0, 0, 400, 150);
  a := FG.Render;
  a.Free;
  before := FG.FastFrames;
  FG.ScrollBy(27);
  a := FG.Render;
  FG.Forget;
  b := FG.Render;
  try
    AssertTrue('precondition: the fast path', FG.FastFrames > before);
    strip := Rect(0, 0, 4 * 16 + 16, FG.Height);
    GFirstDiff := '';
    d := DiffShifted(b, a, strip, 0, 0);
    AssertEquals('sorted, scrolled: the fast frame is the full repaint' + GFirstDiff, 0, d);
  finally
    a.Free;
    b.Free;
  end;
  FreeAndNil(FG);

  Make;
  FG.Cells[3, 6] := 'x';                  { shop s2 of city Ci1 }
  FG.SetColumnFilter(3, 'x');
  AssertEquals('precondition: one branch is left', '0,1,5,6', Shown);
  AssertClassicFollowsShown('filtered to one branch');
  FreeAndNil(FG);

  Make;
  FG.HideRow(7);                          { country C1, the last child of R0 }
  AssertEquals('precondition: C1 is hidden, its city and shop are not',
    '0,1,2,3,4,5,6,8,9,10,11,12,13', Shown);
  AssertClassicFollowsShown('a hidden row');
end;

{ Breaks when any of the tree's geometry assumes the tree is in column 0 (TreeMarkRect,
  DrawTreeLines, TreeContentLeft, the click on the mark). }
procedure TTyGridTreeTest.TestATreeInTheThirdColumn;
var
  bmp: TBGRABitmap;
  band, tg: TRect;
begin
  MakeTree(FOUR);
  TTyColumn(FG.Header.Columns.Items[2]).Width := 200;
  FG.TreeColumn := 2;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-expander: plus-minus; ' +
    '--grid-tree-lines-color: #ff0000';
  band := FG.CellVisibleRect(2, 3);         { row 3, level 3 }
  tg := FG.TreeToggleRect(2);
  AssertEquals('the mark is in its slot of the third column',
    FG.CellRect(2, 2).Left + 2 * 16, tg.Left);
  AssertEquals('the text makes room in that column', 4 * 16, FG.ContentLeft(3));
  bmp := FG.Render;
  try
    AssertTrue('the guides are in the third column',
      RedIn(bmp, Rect(band.Left, band.Top, band.Left + 3 * 16, band.Bottom))
        >= 3 * (band.Bottom - band.Top - 1));
    AssertEquals('and nothing of the tree is drawn in the first two', 0,
      RedIn(bmp, Rect(0, 0, band.Left, FG.Height)));
  finally
    bmp.Free;
  end;
  FG.ClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
  AssertEquals('a click on the mark toggles it', '2', CollapsedRows);
end;

{ Breaks when a tree in a frozen column takes the scrolled columns' offset (ScrollX) into its
  mark or its lines. }
procedure TTyGridTreeTest.TestATreeInAFrozenColumnStaysPutWhenTheRestScrolls;
var
  a, b: TBGRABitmap;
  tg: TRect;
  r: Integer;
  slot: TRect;
begin
  MakeWideFour;
  FG.FixedCols := 1;
  FG.SetBounds(0, 0, 300, 300);
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-style: dashed; ' +
    '--grid-tree-expander: plus-minus; --grid-tree-lines-color: #ff0000';
  tg := FG.TreeToggleRect(2);
  a := FG.Render;
  FG.SetScrollXPx(40);
  b := FG.Render;
  try
    AssertTrue('precondition: the grid scrolled', FG.CellRect(1, 0).Left < 200);
    AssertEquals('the mark did not move', tg.Left, FG.TreeToggleRect(2).Left);
    for r := 0 to 7 do
    begin
      slot := FG.CellRect(0, r);
      slot.Right := slot.Left + FG.ContentLeft(r);
      GFirstDiff := '';
      AssertEquals('row ' + IntToStr(r) + ': the indent looks the same' + GFirstDiff, 0,
        DiffShifted(a, b, slot, 0, 0));
    end;
  finally
    a.Free;
    b.Free;
  end;
end;

{ Breaks when the tree's geometry assumes every row is DefaultRowHeight tall (the mark's
  centre, the lines' extent, the box's size). }
procedure TTyGridTreeTest.TestRowsOfDifferentHeights;
var
  bmp: TBGRABitmap;
  band, tg, box: TRect;
  x, y: Integer;
begin
  MakeWideFour;
  FG.RowHeights[1] := 36;
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-expander: plus-minus; ' +
    '--grid-tree-lines-color: #ff0000';
  band := FG.CellVisibleRect(0, 1);
  AssertEquals('precondition: row 1 is 36 px tall', 36, band.Bottom - band.Top);
  tg := FG.TreeToggleRect(1);
  AssertEquals('its mark is centred in it', band.Top + (36 - 16) div 2, tg.Top);
  bmp := FG.Render;
  try
    { row 0's line runs down the whole tall row: row 6 is its sibling }
    for y := band.Top to band.Bottom - 2 do
      AssertTrue('row 0''s line at y ' + IntToStr(y), IsRed(bmp, band.Left + 8, y));
    { the box: square, 9 px, centred on the row's middle }
    box := Rect(MaxInt, MaxInt, -1, -1);
    for y := tg.Top to tg.Bottom - 1 do
      for x := tg.Left to tg.Right - 1 do
        { not the elbow's stub, not the node's own line through the box's centre }
        if IsRed(bmp, x, y) and (y <> band.Top + 18) and (x <> (tg.Left + tg.Right) div 2) then
        begin
          if x < box.Left then box.Left := x;
          if x >= box.Right then box.Right := x + 1;
          if y < box.Top then box.Top := y;
          if y >= box.Bottom then box.Bottom := y + 1;
        end;
    AssertEquals('box height', 9, box.Bottom - box.Top);
    AssertEquals('centred on the row', band.Top + 18, (box.Top + box.Bottom - 1) div 2);
  finally
    bmp.Free;
  end;
end;

{ Breaks when a pixel size of the tree is not scaled with the grid's dpi (ScaleI for the
  indent and the mark, the painter's scale for the box and the dashes). Compares ratios. }
procedure TTyGridTreeTest.TestAt144DpiTheGeometryScales;

  function BoxSide(ABmp: TBGRABitmap; const ATg: TRect): Integer;
  var x, y, l, r: Integer;
  begin
    l := MaxInt; r := -1;
    for y := ATg.Top to ATg.Bottom - 1 do
      for x := ATg.Left to ATg.Right - 1 do
        if IsRed(ABmp, x, y) then
        begin
          if x < l then l := x;
          if x > r then r := x;
        end;
    Result := r - l + 1;
  end;

  function LineX(ABmp: TBGRABitmap; const ABand: TRect; AFrom, ATo: Integer): Integer;
  var x: Integer;
  begin
    Result := -1;
    for x := ABand.Left + AFrom to ABand.Left + ATo do
      if IsRed(ABmp, x, ABand.Top + 1) then Exit(x - ABand.Left);
  end;

var
  a, b: TBGRABitmap;
  tg96, tg144, band96, band144: TRect;
  side96, side144, line96, line144, cl96, cl144: Integer;
begin
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-expander: plus-minus; ' +
    '--grid-tree-lines-color: #ff0000';
  tg96 := FG.TreeToggleRect(1);
  cl96 := FG.ContentLeft(3);
  band96 := FG.CellVisibleRect(0, 3);
  a := FG.RenderAt(96);
  FG.Font.PixelsPerInch := 144;
  tg144 := FG.TreeToggleRect(1);
  cl144 := FG.ContentLeft(3);
  band144 := FG.CellVisibleRect(0, 3);
  b := FG.RenderAt(144);
  try
    AssertEquals('the indent: one and a half times', cl96 * 3 div 2, cl144);
    AssertEquals('the mark''s width', (tg96.Right - tg96.Left) * 3 div 2,
      tg144.Right - tg144.Left);
    AssertEquals('the mark''s offset in its cell',
      (tg96.Left - band96.Left) * 3 div 2,
      tg144.Left - band144.Left);
    side96 := BoxSide(a, tg96);
    side144 := BoxSide(b, tg144);
    AssertTrue(Format('the box: %d px at 96 dpi, %d at 144', [side96, side144]),
      Abs(side144 * 2 - side96 * 3) <= 3);
    line96 := LineX(a, band96, 0, 15);
    line144 := LineX(b, band144, 0, 23);
    AssertTrue(Format('row 0''s guide: %d px in at 96 dpi, %d at 144', [line96, line144]),
      (line96 >= 0) and (Abs(line144 * 2 - line96 * 3) <= 2));
  finally
    a.Free;
    b.Free;
  end;
end;

{ Breaks when the boxed +/- keeps its fixed 9 px (TyTreeBoxHalf alone, in DrawTreeMark) where
  its slot is smaller: a TreeIndent below 9, or a slot cut short by a narrow column. }
procedure TTyGridTreeTest.TestTheBoxFitsItsSlot;
var
  pass, x, y, n: Integer;
  bmp: TBGRABitmap;
  band, tg, box: TRect;
begin
  for pass := 0 to 2 do
  begin
    MakeWideFour;
    { #350: no lines -- the default ones are red too here, and the box is measured by its red }
    FG.StyleOverride := '--grid-tree-expander: plus-minus; --grid-tree-lines-color: #ff0000; ' +
      '--grid-tree-lines: none';
    case pass of
      0: ;                                          { room: the default size }
      1: FG.TreeIndent := 7;                        { a slot of 7 px }
      2: TTyColumn(FG.Header.Columns.Items[0]).Width := 28;   { level 1's slot cut to 12 px }
    end;
    band := FG.CellVisibleRect(0, 1);             { row 1: a level 1 node }
    tg := FG.TreeToggleRect(1);
    bmp := FG.Render;
    try
      box := Rect(MaxInt, MaxInt, -1, -1);
      n := 0;
      for y := band.Top to band.Bottom - 1 do
        for x := 0 to FG.Width - 1 do
          if IsRed(bmp, x, y) then
          begin
            Inc(n);
            if x < box.Left then box.Left := x;
            if x >= box.Right then box.Right := x + 1;
            if y < box.Top then box.Top := y;
            if y >= box.Bottom then box.Bottom := y + 1;
          end;
    finally
      bmp.Free;
    end;
    AssertTrue('pass ' + IntToStr(pass) + ': a box is drawn', n > 0);
    AssertTrue(Format('pass %d: the box (%d,%d,%d,%d) is inside what is clicked (%d,%d,%d,%d)',
      [pass, box.Left, box.Top, box.Right, box.Bottom, tg.Left, tg.Top, tg.Right, tg.Bottom]),
      (box.Left >= tg.Left) and (box.Right <= tg.Right) and (box.Top >= tg.Top)
      and (box.Bottom <= tg.Bottom));
    case pass of
      0: AssertEquals('pass 0: the default 9 px', 9, box.Right - box.Left);
      1: AssertTrue('pass 1: no wider than the slot', box.Right - box.Left <= 7);
      2: AssertTrue('pass 2: inside the column', box.Right <= band.Left + 28);
    end;
    AssertEquals('pass ' + IntToStr(pass) + ': square',
      box.Right - box.Left, box.Bottom - box.Top);
    FreeAndNil(FG);
  end;
end;

{ Breaks when the mark and the lines are laid out in the part of the tree cell in view
  (CellVisibleRect in TreeMarkRect / DrawTreeLines / DrawTreeMark) instead of the whole cell. }
procedure TTyGridTreeTest.TestTheMarkKeepsItsPlaceInACellUnderTheFrozenColumns;
var
  a, b: TBGRABitmap;
  cell, vis, tg: TRect;
  before, r, d: Integer;
begin
  MakeTree(FOUR);
  FG.TreeColumn := 1;                     { not the first column, and not a frozen one }
  TTyColumn(FG.Header.Columns.Items[1]).Width := 200;
  FG.FixedCols := 1;
  FG.SetBounds(0, 0, 300, 300);
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-expander: plus-minus; ' +
    '--grid-tree-lines-color: #ff0000';
  before := FG.TreeToggleRect(2).Left - FG.CellRect(1, 2).Left;
  a := FG.Render;
  FG.SetScrollXPx(30);                    { the tree column now starts 30 px under column 0 }
  b := FG.Render;
  try
    cell := FG.CellRect(1, 2);
    AssertEquals('the level 2 mark keeps its offset from the cell''s own left edge',
      before, FG.TreeToggleRect(2).Left - cell.Left);
    { what is in view of the tree column is the unscrolled picture, 30 px along }
    for r := 0 to 7 do
    begin
      vis := FG.CellVisibleRect(1, r);
      cell := FG.CellRect(1, r);
      vis.Right := cell.Left + FG.ContentLeft(r);
      if vis.Right <= vis.Left then Continue;
      d := DiffShifted(a, b, vis, 30, 0);
      AssertEquals('row ' + IntToStr(r) + ': lines and mark moved with the cell', 0, d);
    end;
    { row 1's mark is half under column 0: only the part in view is clicked }
    cell := FG.CellRect(1, 1);
    vis := FG.CellVisibleRect(1, 1);
    tg := FG.TreeToggleRect(1);
    AssertEquals('the hit starts where the cell comes into view', vis.Left, tg.Left);
    AssertEquals('and ends where the mark does', cell.Left + 2 * 16, tg.Right);
    AssertTrue('row 0''s mark is all under column 0: nothing to hit',
      IsRectEmpty(FG.TreeToggleRect(0)));
    FG.ClickAt(tg.Left + 1, (tg.Top + tg.Bottom) div 2);
    AssertTrue('a click on the part in view toggles it', FG.NodeCollapsed(1));
  finally
    a.Free;
    b.Free;
  end;
end;

{ Breaks as the test above, for the vertical: a row half out of view centred its mark and its
  elbow on the part in view. }
procedure TTyGridTreeTest.TestTheMarkKeepsItsPlaceInARowPartlyInView;
var
  a, b: TBGRABitmap;
  cell, tg: TRect;
  d: Integer;
begin
  MakeWideFour;
  FG.SetBounds(0, 0, 400, 100);
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-expander: plus-minus; ' +
    '--grid-tree-lines-color: #ff0000';
  a := FG.Render;
  FG.ScrollBy(10);                        { row 0 is half out of view at the top }
  FG.Forget;
  b := FG.Render;
  try
    cell := FG.CellRect(0, 0);
    AssertEquals('precondition: row 0 starts above the view', -10, cell.Top);
    GFirstDiff := '';
    { down to 60: below that the unscrolled picture reaches the bottom edge's scroll bar }
    d := DiffShifted(a, b, Rect(cell.Left, 0, cell.Left + 16, 60), 0, 10);
    AssertEquals('the slot of row 0 (its box, its elbow, its line through its children) ' +
      'is the unscrolled picture 10 px up' + GFirstDiff, 0, d);
    tg := FG.TreeToggleRect(0);
    AssertEquals('the hit is the part of the mark in view', 0, tg.Top);
    AssertEquals('and ends where the mark does', cell.Top + 2 + 16, tg.Bottom);
  finally
    a.Free;
    b.Free;
  end;
end;

{ ---- T5: keys and double-click ---- }

{ Breaks when Alt+Right does not expand the cursor's node, or expands what it should not. }
procedure TTyGridTreeTest.TestAltRightExpandsACollapsedNode;
begin
  MakeTree(FOUR);
  FG.CollapseNode(1);
  FG.Row := 1;
  FG.Col := 0;
  AssertTrue('consumed', FG.PressKey(VK_RIGHT, [ssAlt]));
  AssertFalse('row 1 expanded', FG.NodeCollapsed(1));
  { the cursor first, the collapse after: a cursor SENT under a collapsed node opens it (#285) }
  FG.Row := 3;
  FG.CollapseNode(2);
  FG.PressKey(VK_RIGHT, [ssAlt]);
  AssertEquals('a leaf: nothing happens to it or its parent', '2', CollapsedRows);
  AssertEquals(3, FG.Row);
  { right to left the arrows follow the eye, as the cursor's do: Left opens }
  FG.BiDiMode := bdRightToLeft;
  FG.Row := 2;
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('mirrored: Alt+Left expands', '', CollapsedRows);
  FG.PressKey(VK_RIGHT, [ssAlt]);
  AssertEquals('and Alt+Right collapses', '2', CollapsedRows);
end;

{ Breaks when Alt+Left does not collapse an expanded node, or does not go to the parent of a
  collapsed node or a leaf. }
procedure TTyGridTreeTest.TestAltLeftCollapsesThenGoesToTheParent;
begin
  MakeTree(FOUR);
  FG.Row := 1;
  FG.Col := 0;
  AssertTrue('consumed', FG.PressKey(VK_LEFT, [ssAlt]));
  AssertEquals('collapsed', '1', CollapsedRows);
  AssertEquals('the cursor stays', 1, FG.Row);
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('already collapsed: to the parent', 0, FG.Row);
  AssertEquals('nothing else changes', '1', CollapsedRows);
  FG.Row := 4;
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('a leaf: to its parent', 1, FG.Row);
  FG.Row := 6;
  FG.CollapseNode(6);
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('a collapsed root has no parent: it stays', 6, FG.Row);
end;

{ Breaks when Alt+arrows move the cursor sideways while there is a tree. }
procedure TTyGridTreeTest.TestAltArrowsDoNotMoveSidewaysInATree;
begin
  MakeTree(FOUR);
  FG.Row := 3;
  FG.Col := 1;
  FG.PressKey(VK_RIGHT, [ssAlt]);
  AssertEquals('Alt+Right', 1, FG.Col);
  FG.Row := 5;
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('Alt+Left', 1, FG.Col);
  AssertEquals('to the parent, from any column', 0, FG.Row);
end;

{ Breaks when the tree keys take Alt+arrows from a grid without a tree. }
procedure TTyGridTreeTest.TestAltArrowsMoveTheCursorWhenThereIsNoTree;
begin
  MakeTree(FOUR);
  FG.TreeColumn := -1;
  FG.Row := 1;
  FG.Col := 1;
  FG.PressKey(VK_RIGHT, [ssAlt]);
  AssertEquals('as before', 2, FG.Col);
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('as before', 1, FG.Col);
end;

{ Breaks when numpad + - * do nothing for the tree in a cell that cannot be edited. }
procedure TTyGridTreeTest.TestNumpadKeysWorkInACellThatCannotBeEdited;
begin
  MakeTree(FOUR);
  (FG.Header.Columns.Items[0] as TTyGridColumn).ReadOnly := True;
  FG.Row := 1;
  FG.Col := 0;
  AssertTrue('- consumed', FG.PressKey(VK_SUBTRACT, []));
  AssertEquals('- collapses', '1', CollapsedRows);
  AssertTrue('+ consumed', FG.PressKey(VK_ADD, []));
  AssertEquals('+ expands', '', CollapsedRows);
  FG.PressKey(VK_SUBTRACT, []);
  FG.PressKey(VK_SUBTRACT, []);
  AssertEquals('- on a collapsed node: to the parent', 0, FG.Row);
  FG.CollapseAllNodes;
  AssertTrue('* consumed', FG.PressKey(VK_MULTIPLY, []));
  AssertEquals('* expands everything below row 0, not row 6', '6', CollapsedRows);
  FG.ReadOnly := True;
  (FG.Header.Columns.Items[0] as TTyGridColumn).ReadOnly := False;
  FG.PressKey(VK_SUBTRACT, []);
  AssertEquals('a read-only grid cannot be edited either', '0,6', CollapsedRows);
end;

{ Breaks when the numpad keys are taken from a cell that can be edited. }
procedure TTyGridTreeTest.TestNumpadPlusStillTypesInAnEditableCell;
begin
  MakeTree(FOUR);
  FG.CollapseNode(1);
  FG.Row := 1;
  FG.Col := 0;
  AssertFalse('not consumed', FG.PressKey(VK_ADD, []));
  AssertEquals('the node is left alone', '1', CollapsedRows);
  FG.TypeChar('+');
  AssertTrue('it starts typing, as it did', FG.Editing);
  AssertEquals('+', FG.EditorText);
end;

{ Breaks when a double-click on a tree cell that cannot be edited does not toggle its node. }
procedure TTyGridTreeTest.TestDoubleClickOnATreeCellThatCannotBeEditedTogglesIt;
var r: TRect;
begin
  MakeTree(FOUR);
  (FG.Header.Columns.Items[0] as TTyGridColumn).ReadOnly := True;
  r := FG.CellVisibleRect(0, 1);
  FG.DoubleClickAt(r.Right - 5, (r.Top + r.Bottom) div 2);
  AssertEquals('toggled', '1', CollapsedRows);
  FG.DoubleClickAt(r.Right - 5, (r.Top + r.Bottom) div 2);
  AssertEquals('and back', '', CollapsedRows);
  r := FG.CellVisibleRect(1, 2);
  FG.DoubleClickAt(r.Right - 5, (r.Top + r.Bottom) div 2);
  AssertEquals('only on the tree column', '', CollapsedRows);
end;

{ Breaks when the double-click toggles once more after its two presses on the mark did. }
procedure TTyGridTreeTest.TestDoubleClickOnTheMarkTogglesNothingMore;
var r: TRect;
begin
  MakeTree(FOUR);
  (FG.Header.Columns.Items[0] as TTyGridColumn).ReadOnly := True;
  HookEvents;
  r := FG.TreeToggleRect(1);
  FG.DoubleClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertEquals('one toggle per press, none for the double-click', 'C1 c1 E1 e1 ', FLog);
  AssertEquals('', CollapsedRows);
end;

{ Breaks when a double-click on an editable tree cell toggles instead of editing. }
procedure TTyGridTreeTest.TestDoubleClickOnAnEditableTreeCellStillEdits;
var r: TRect;
begin
  MakeTree(FOUR);
  r := FG.CellVisibleRect(0, 1);
  FG.DoubleClickAt(r.Right - 5, (r.Top + r.Bottom) div 2);
  AssertEquals('not toggled', '', CollapsedRows);
  AssertTrue('edits, as before', FG.Editing);
end;

{ ---- what a mutation round found unguarded ---- }

procedure TTyGridTreeTest.LevelAsking(Sender: TObject; ARow: Integer; var ALevel: Integer);
begin
  ALevel := StrToIntDef(TTyStringGrid(Sender).Cells[1, ARow], 0);
  if FAskInside and (ARow > 0) then FG.NodeParent(ARow - 1);
end;

procedure TTyGridTreeTest.LevelGrowing(Sender: TObject; ARow: Integer; var ALevel: Integer);
begin
  ALevel := StrToIntDef(FG.Cells[1, ARow], 0);
  if FGrowOnce and (ARow = 0) then
  begin
    FGrowOnce := False;
    FG.RowCount := 3;
    FG.Cells[0, 2] := 'n2';
    FG.Cells[1, 2] := '1';
  end;
end;

procedure TTyGridTreeTest.NestExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
begin
  if FNestOnce and (ARow = 0) then
  begin
    FNestOnce := False;
    FG.ExpandNode(2);
  end;
end;

procedure TTyGridTreeTest.NestExpanded(Sender: TObject; ARow: Integer);
begin
  FStateAtEvent := FStateAtEvent + 'e' + IntToStr(ARow) + ':'
    + IntToStr(Ord(FG.NodeCollapsed(0))) + ' ';
end;

procedure TTyGridTreeTest.SelfExpanding(Sender: TObject; ARow: Integer; var AAllow: Boolean);
begin
  FLog := FLog + 'E' + IntToStr(ARow) + ' ';
  if FSelfOnce then
  begin
    FSelfOnce := False;
    FG.ExpandNode(ARow);
  end;
end;

procedure TTyGridTreeTest.HideRowOne(Sender: TObject; ARow: Integer; var AVisible: Boolean);
begin
  AVisible := ARow <> 1;
end;

{ Breaks when EnsureTreeIndex trusts its valid flag without checking the index covers every
  row: a host that adds a row while its levels are read leaves an index one row short. }
procedure TTyGridTreeTest.TestAnIndexBuiltWhileTheHostAddsARowIsReadAgain;
begin
  MakeTree([0, 1]);
  FGrowOnce := False;
  FG.OnGetNodeLevel := @LevelGrowing;
  FGrowOnce := True;
  FG.TreeChanged;
  FG.NodeLevelOf(0);                 { the levels are read; row 2 comes in meanwhile }
  AssertEquals('precondition: the host added a row', 3, FG.RowCount);
  AssertEquals('the new row is read as row 0''s child', 0, FG.NodeParent(2));
  AssertEquals('row 0 has two children', 2, FG.NodeChildCount(0));
end;

{ Breaks when EnsureTreeIndex drops its guard against a host that asks the tree from inside
  OnGetNodeLevel (it recursed until the stack ran out). }
procedure TTyGridTreeTest.TestTheHostMayAskTheTreeFromItsLevelEvent;
begin
  MakeTree([0, 1, 1]);
  FAskInside := False;
  FG.OnGetNodeLevel := @LevelAsking;
  FAskInside := True;
  try
    FG.TreeChanged;
    AssertEquals('row 2 is row 0''s child', 0, FG.NodeParent(2));
    AssertEquals('0,1,2', Shown);
  finally
    FAskInside := False;
  end;
end;

{ Breaks when TTyCustomGrid.InvalidateGridOrder no longer drops the tree index: a draw grid
  whose tree column goes and comes back, with another level event assigned meanwhile (which
  then reads nothing), kept the old levels. }
procedure TTyGridTreeTest.TestADrawGridReadsTheLevelsAgainWhenItsTreeComesBack;
var
  D: TDrawTree;
begin
  D := TDrawTree.Create(FForm);
  D.Parent := FForm;
  D.Controller := FCtl;
  D.SetBounds(0, 0, 300, 200);
  D.Header.Columns.Add;
  D.RowCount := 3;
  SetLength(FLevels, 3);
  FLevels[0] := 0; FLevels[1] := 1; FLevels[2] := 1;
  D.SetLevels(@LevelFromArray);
  D.SetTree(0);
  AssertEquals('precondition: row 2 under row 0', 0, D.NodeParent(2));
  D.SetTree(-1);
  D.SetLevels(@LevelZero);
  D.SetTree(0);
  AssertEquals('the levels are read again: a flat list now', -1, D.NodeParent(2));
end;

{ Breaks when SetOnGetHasChildren stops telling a grid with a tree column (no repaint: the
  marks it decides are not redrawn). }
procedure TTyGridTreeTest.TestAssigningHasChildrenWithATreeRepaints;
var n: Integer;
begin
  MakeTree([0, 1, 1]);
  n := FG.Invalidates;
  FG.OnGetHasChildren := @HasChildrenAlways;
  AssertTrue('a change of the tree: repainted', FG.Invalidates > n);
  AssertTrue('and the handler answers', FG.NodeHasChildren(2));
end;

{ Breaks when tfmFullBranch shows only the children of a match and not their children (above[]
  taken from the parent's match alone). }
procedure TTyGridTreeTest.TestFullBranchShowsTheGrandchildrenOfAMatch;
begin
  MakeThreeLevelTree;
  FG.TreeFilterMode := tfmFullBranch;
  FG.Cells[3, 0] := 'x';         { A: its children A1, A2 and A1's children A1a, A1b }
  FG.SetColumnFilter(3, 'x');
  AssertEquals('A and every row under it', '0,1,2,3,4', Shown);
end;

{ Breaks when undoing a physical sort applies the moved flags' pairs forwards again instead
  of backwards (a swap of two rows cannot tell them apart; here B goes round a cycle of five
  rows: 5 -> 6 -> 7 -> 8 -> 9 -> 5). }
procedure TTyGridTreeTest.TestUndoingAMoveOverSeveralRowsPutsTheFlagBack;
begin
  MakeThreeLevelTree;
  FG.CollapseNode(5);
  FG.SortMode := gsmData;
  FG.SortByColumn(2, sdDescending);
  AssertEquals('precondition: B moved to row 6', 'n5', FG.Cells[0, 6]);
  AssertEquals('precondition: its flag with it', '6', CollapsedRows);
  FG.Undo;
  AssertEquals('B is back at row 5', 'n5', FG.Cells[0, 5]);
  AssertEquals('and so is its flag', '5', CollapsedRows);
end;

{ Breaks when the flag a smaller RowCount takes away is recorded with the wrong old state:
  the undo then gives the row back expanded. }
procedure TTyGridTreeTest.TestUndoingAShrunkRowCountBringsTheCollapsedNodeBack;
begin
  MakeTree([0, 0, 0, 1, 1]);
  FG.CollapseNode(2);
  FG.RowCount := 2;
  AssertEquals('the node went with its row', '', CollapsedRows);
  FG.Undo;
  AssertEquals(5, FG.RowCount);
  AssertEquals('it comes back collapsed', '2', CollapsedRows);
  FG.Redo;
  AssertEquals('redo takes it again', '', CollapsedRows);
  FG.Undo;
  AssertEquals('and undo gives it back once more', '2', CollapsedRows);
end;

{ Breaks when SetNodeCollapsedFlag counts a write that changes nothing: moving rows that are
  all expanded wrote False over False, the count of collapsed nodes went below the real one
  and ExpandAllNodes stopped before the collapsed node. }
procedure TTyGridTreeTest.TestMovingOpenRowsLeavesExpandAllWorking;
begin
  MakeTree([0, 1, 0, 0, 0, 0]);
  FG.CollapseNode(0);
  FG.MoveRow(2, 4);
  AssertEquals('precondition', '0', CollapsedRows);
  FG.ExpandAllNodes;
  AssertEquals('every node expanded', '', CollapsedRows);
end;

{ Breaks when ApplyOrderToData moves the data although the order leaves a row out (here
  OnFilterRow's, which CanSortPhysically does not see): that row was written nowhere. }
procedure TTyGridTreeTest.TestAPhysicalSortWithARowOnFilterRowHidesMovesNothing;
var
  i, r, n: Integer;
begin
  MakeTree([0, 0, 0, 0]);
  FG.TreeColumn := -1;
  FG.Cells[2, 0] := '3'; FG.Cells[2, 1] := '1'; FG.Cells[2, 2] := '2'; FG.Cells[2, 3] := '0';
  FG.OnFilterRow := @HideRowOne;
  FG.SortMode := gsmData;
  FG.SortByColumn(2, sdAscending);
  for i := 0 to 3 do
  begin
    n := 0;
    for r := 0 to FG.RowCount - 1 do
      if FG.Cells[0, r] = 'n' + IntToStr(i) then Inc(n);
    AssertEquals('n' + IntToStr(i) + ' is still in the data, once', 1, n);
  end;
end;

{ Breaks when an inner BeginNodeChanges / EndNodeChanges pair (a host that expands another
  node from OnNodeExpanding) tells the host before the outermost call has finished: node 0 was
  still collapsed when row 2's OnNodeExpanded came. }
procedure TTyGridTreeTest.TestANestedCallTellsTheHostOnlyAfterTheOutermost;
begin
  MakeTree(FOUR);
  FG.CollapseNode(0);
  FG.CollapseNode(2);
  FStateAtEvent := '';
  FNestOnce := True;
  FG.OnNodeExpanding := @NestExpanding;
  FG.OnNodeExpanded := @NestExpanded;
  FG.ExpandNode(0);
  AssertEquals('both told once node 0 is open', 'e2:0 e0:0 ', FStateAtEvent);
end;

{ Breaks when ExpandNode (SetNodeState) or CollapseAllNodes leaves a collapsed flag on a row
  that has no children any more. }
procedure TTyGridTreeTest.TestAFlagLeftOnALeafIsDropped;
begin
  MakeTree([0, 1, 0]);
  FG.CollapseNode(0);
  FG.DeleteRow(1);
  AssertEquals('precondition: the flag stayed on a row with no child now', '0', CollapsedRows);
  AssertFalse('precondition: a leaf', FG.NodeHasChildren(0));
  FG.ExpandNode(0);
  AssertEquals('ExpandNode drops it', '', CollapsedRows);
  MakeTree([0, 1, 0]);
  FG.CollapseNode(0);
  FG.DeleteRow(1);
  AssertEquals('precondition', '0', CollapsedRows);
  FG.CollapseAllNodes;
  AssertEquals('CollapseAllNodes drops it too', '', CollapsedRows);
end;

{ Breaks when SetNodeState does not ask again, after OnNodeExpanding, whether the node is
  still to change: a host that expanded it itself had it told twice. }
procedure TTyGridTreeTest.TestAHostThatExpandsTheNodeItselfIsToldOnce;
begin
  MakeTree(FOUR);
  FG.CollapseNode(0);
  FLog := '';
  FMeddle := 0;
  FSelfOnce := True;
  FG.OnNodeExpanding := @SelfExpanding;
  FG.OnNodeExpanded := @NodeExpanded;
  FG.ExpandNode(0);
  AssertEquals('asked twice (the host''s own call), told once', 'E0 E0 e0 ', FLog);
end;

{ Breaks when RowCollapsedByTree lets a root's flag hide its children under
  --grid-tree-root: 0, or when a grouped grid lets a collapsed node hide rows at all.
  #359 changed what this test pinned: it said a grouped grid's collapsed root hid its
  children until --grid-tree-root: 0. Grouping wins now: while the grid is grouped the tree
  column is a plain column and no node hides a row; the root's flag counts again once the
  grid is ungrouped, and --grid-tree-root: 0 then keeps the root open as before. }
procedure TTyGridTreeTest.TestRootZeroOpensACollapsedRootOfAGroupedTree;

  function DataRowsShown: Integer;
  var p: Integer;
  begin
    Result := 0;
    for p := 0 to FG.DisplayRowCount - 1 do
      if FG.DisplayRow(p) >= 0 then Inc(Result);
  end;

begin
  MakeTree([0, 1, 1, 0]);
  FG.CollapseNode(0);
  FG.GroupByColumn(3);
  AssertEquals('grouped: the collapsed root hides nothing', 4, DataRowsShown);
  AssertFalse('nor does RowCollapsedByTree say so', FG.RowCollapsedByTree(1));
  FG.UngroupRows;
  AssertEquals('precondition: ungrouped, rows 1 and 2 hidden', 2, DataRowsShown);
  AssertTrue(FG.RowCollapsedByTree(1));
  FG.StyleOverride := '--grid-tree-root: 0';
  AssertEquals('a root shows its children whatever its flag says', 4, DataRowsShown);
  AssertFalse(FG.RowCollapsedByTree(1));
end;

{ Breaks when DrawTreeLines does not cut the slot's width to the row's height as
  TreeMarkRect does: with an indent taller than the row the lines ran beside the marks. }
procedure TTyGridTreeTest.TestTheLinesMeetTheMarkWhenTheIndentIsTallerThanTheRow;
var
  bmp: TBGRABitmap;
  band, r: TRect;
  x: Integer;
begin
  MakeWideFour;
  FG.TreeIndent := 30;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-color: #ff0000';
  band := CellBand(0, 3);                 { row 3, level 3: row 0 is an ancestor }
  r := FG.TreeToggleRect(0);
  x := (r.Left + r.Right) div 2;
  AssertEquals('precondition: the mark is 20 px (the row), centred 10 px in', band.Left + 10, x);
  bmp := FG.Render;
  try
    AssertTrue('row 0''s guide runs through the middle of its mark', IsRed(bmp, x, band.Top + 2));
    AssertFalse('not half an indent in', IsRed(bmp, band.Left + 15, band.Top + 2));
  finally
    bmp.Free;
  end;
end;

{ Breaks when a draw grid (the base grid's DrawTreeLines) draws a line in a root's own row.
  #350: batch 1 drew a later root's line from above; neither root has one now, as in a tree
  view. }
procedure TTyGridTreeTest.TestADrawGridDrawsNothingAboveItsFirstRoot;
var
  D: TDrawTree;
  c: TTyColumn;
  bmp: TBGRABitmap;
  band0, band2: TRect;
begin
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
  band0 := D.CellVisibleRect(0, 0);
  band2 := D.CellVisibleRect(0, 2);
  bmp := D.Render;
  try
    AssertTrue('precondition: the child row has its root''s line',
      IsRed(bmp, band0.Left + 8, D.CellVisibleRect(0, 1).Top + 2));
    AssertFalse('nothing comes down to a later root', IsRed(bmp, band2.Left + 8, band2.Top + 2));
    AssertFalse('nothing comes down to the first root', IsRed(bmp, band0.Left + 8, band0.Top + 2));
  finally
    bmp.Free;
  end;
end;

{ Breaks when TreeMarkRect keeps a mark whose boxed +/- has no room at all (TreeBoxLimit 0):
  nothing is drawn there, yet a click toggled. }
procedure TTyGridTreeTest.TestABoxWithNoRoomIsNotThereToClick;
var cell: TRect;
begin
  MakeTree(FOUR);
  TTyColumn(FG.Header.Columns.Items[0]).Width := 10;
  FG.StyleOverride := '--grid-tree-expander: plus-minus';
  cell := FG.CellVisibleRect(0, 0);
  AssertEquals('precondition: a 10 px cell', 10, cell.Right - cell.Left);
  AssertTrue('no box, no mark to click', IsRectEmpty(FG.TreeToggleRect(0)));
end;

{ Breaks when TreeMarkRect gives a root under --grid-tree-root: 0 a rectangle (a slot before
  the cell); a root there has no mark. }
procedure TTyGridTreeTest.TestARootUnderRootZeroHasNoMarkRect;
begin
  MakeWideFour;
  FG.StyleOverride := '--grid-tree-root: 0';
  AssertFalse('precondition: a level 1 node has one', IsRectEmpty(FG.MarkRect(1)));
  AssertTrue('a root has none', IsRectEmpty(FG.MarkRect(0)));
end;

{ Breaks when TreeKeyDown takes Alt+arrow with Shift or Ctrl held as well. }
procedure TTyGridTreeTest.TestAltWithAnotherModifierIsNoTreeKey;
begin
  MakeTree(FOUR);
  FG.CollapseNode(1);
  FG.Row := 1;
  FG.Col := 0;
  FG.PressKey(VK_RIGHT, [ssAlt, ssShift]);
  AssertEquals('Alt+Shift+Right expands nothing', '1', CollapsedRows);
  FG.PressKey(VK_RIGHT, [ssAlt, ssCtrl]);
  AssertEquals('Ctrl+Alt+Right expands nothing', '1', CollapsedRows);
end;

{ Breaks when Alt+Left goes to a parent that is not shown (tfmMatchOnly filtered it out): the
  cursor was put on a row that is nowhere on screen. }
procedure TTyGridTreeTest.TestAltLeftStaysWhenTheParentIsFilteredOut;
begin
  MakeThreeLevelTree;
  FG.TreeFilterMode := tfmMatchOnly;
  FG.Cells[3, 8] := 'x';
  FG.SetColumnFilter(3, 'x');
  AssertEquals('precondition: B2a alone', '8', Shown);
  FG.Row := 8;
  FG.Col := 0;
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertEquals('its parent is not shown: the cursor stays', 8, FG.Row);
end;

{ Breaks when TreeKeyDown acts while the cell is being edited. }
procedure TTyGridTreeTest.TestTreeKeysWaitWhileTheCellIsEdited;
begin
  MakeTree(FOUR);
  FG.CollapseNode(1);
  FG.Row := 1;
  FG.Col := 0;
  FG.TypeChar('a');
  AssertTrue('precondition: editing', FG.Editing);
  FG.PressKey(VK_RIGHT, [ssAlt]);
  AssertTrue('the node is left alone', FG.NodeCollapsed(1));
end;

{ ---- TTreeLinesTest ---- }

procedure TTreeLinesTest.SetUp;
begin
  FBmp := TBitmap.Create;
  FBmp.PixelFormat := pf32bit;
  FBmp.SetSize(60, 60);
  FP := TTyPainter.Create;
  FRead := nil;
end;

procedure TTreeLinesTest.TearDown;
begin
  FreeAndNil(FRead);
  FreeAndNil(FP);
  FreeAndNil(FBmp);
end;

procedure TTreeLinesTest.StartPaint(APPI: Integer);
begin
  FBmp.Canvas.Brush.Color := clWhite;
  FBmp.Canvas.FillRect(0, 0, FBmp.Width, FBmp.Height);
  FP.BeginPaint(FBmp.Canvas, Rect(0, 0, FBmp.Width, FBmp.Height), APPI);
end;

procedure TTreeLinesTest.EndPaint;
begin
  FP.EndPaint;
  FreeAndNil(FRead);
  FRead := TBGRABitmap.Create(FBmp);
end;

function TTreeLinesTest.IsRed(X, Y: Integer): Boolean;
var p: TBGRAPixel;
begin
  p := FRead.GetPixel(X, Y);
  Result := (p.red > 200) and (p.green < 60) and (p.blue < 60);
end;

function TTreeLinesTest.IsBlue(X, Y: Integer): Boolean;
var p: TBGRAPixel;
begin
  p := FRead.GetPixel(X, Y);
  Result := (p.blue > 200) and (p.red < 60) and (p.green < 60);
end;

{ Breaks when TyTreeRule leaves a negative phase negative (a line that starts before the
  pen's origin): its first dash ran on over the gap. Dash 3, gap 3, origin x = 5: x 0, 4-6
  and 10-11 are inked. }
procedure TTreeLinesTest.TestADashTakesItsPhaseFromAnOriginPastTheLinesStart;
var pen: TTyTreeLinePen;
begin
  StartPaint(96);
  pen := TyTreeLinePen(FP, BGRA(255, 0, 0), 'dashed', 5, 0);
  AssertEquals('precondition: a 3 px dash', 3, pen.DashOn);
  TyTreeRule(pen, 0, 1, 12, 1);
  EndPaint;
  AssertTrue('x 0 ends a dash', IsRed(0, 1));
  AssertFalse('x 2 is in the gap', IsRed(2, 1));
  AssertTrue('x 4 starts the next dash', IsRed(4, 1));
  AssertFalse('x 8 is in the next gap', IsRed(8, 1));
end;

{ Breaks when TyTreeRule takes the pixels of a line drawn upwards other than DrawRule does
  (the far end exclusive: y 1 .. 10 for 10 -> 0). }
procedure TTreeLinesTest.TestARuleDrawnUpwardsFillsWhatDrawRuleWould;
var pen: TTyTreeLinePen;
begin
  StartPaint(96);
  pen := TyTreeLinePen(FP, BGRA(255, 0, 0), 'dashed', 2, -2);
  TyTreeRule(pen, 2, 10, 2, 0);
  EndPaint;
  AssertTrue('y 10, its start, is inked', IsRed(2, 10));
  AssertTrue('a dash in the middle', IsRed(2, 4));
  AssertFalse('y 0, its far end, is not', IsRed(2, 0));
end;

{ Breaks when TyTreeLinePen scales the dash and not the gap to the painter's dpi. }
procedure TTreeLinesTest.TestThePenScalesTheGapAsWellAsTheDash;
var pen: TTyTreeLinePen;
begin
  StartPaint(192);
  pen := TyTreeLinePen(FP, BGRA(255, 0, 0), 'dashed', 0, 0);
  EndPaint;
  AssertEquals('the dash at 192 dpi', 6, pen.DashOn);
  AssertEquals('the gap at 192 dpi', 6, pen.DashOff);
end;

{ Breaks when TyTreeOwnElbow starts a stub away from the box's edge, on either side (the
  mirrored stub runs left). Box half 4 on x 20: the edges are 16 and 24. }
procedure TTreeLinesTest.TestTheStubMeetsTheBoxOnEitherSide;
var pen: TTyTreeLinePen;
begin
  StartPaint(96);
  pen := TyTreeLinePen(FP, BGRA(255, 0, 0), 'solid', 0, 0);
  TyTreeOwnElbow(pen, 20, 0, 20, 5, False, 4, True);      { mirrored: the stub runs left }
  TyTreeOwnElbow(pen, 20, 30, 20, 40, False, 4, True);    { the stub runs right }
  EndPaint;
  AssertTrue('left: the pixel next to the box''s edge', IsRed(15, 10));
  AssertTrue('left: on to the stub''s end', IsRed(6, 10));
  AssertFalse('left: not into the box', IsRed(16, 10));
  AssertTrue('right: the pixel next to the box''s edge', IsRed(25, 40));
  AssertFalse('right: not into the box', IsRed(24, 40));
end;

{ Breaks when TyTreeBoxHalf lets a 9 px box into a row less than 11 px high. }
procedure TTreeLinesTest.TestTheBoxShrinksInALowRow;
begin
  StartPaint(96);
  AssertEquals('a row of 11 px holds the 9 px box', 4, TyTreeBoxHalf(FP, 11));
  AssertEquals('a row of 10 px does not', 3, TyTreeBoxHalf(FP, 10));
  EndPaint;
end;

{ Breaks when TyTreeExpanderBox does not scale the sign's margin from the box: at 192 dpi the
  minus of a box from x 21 to 39 runs from 25 to 35. }
procedure TTreeLinesTest.TestTheSignKeepsItsScaledMarginFromTheBox;
begin
  StartPaint(192);
  TyTreeExpanderBox(FP, 30, 30, 9, BGRA(255, 0, 0), TyRGB(0, 0, 255), True);
  EndPaint;
  AssertTrue('the minus starts 4 px in', IsBlue(25, 30));
  AssertFalse('not 3 px in', IsBlue(24, 30));
  AssertTrue('and ends 4 px in', IsBlue(35, 30));
  AssertFalse('not 3 px in', IsBlue(36, 30));
end;

{ ---- T4: the tree view keeps its look ---- }

function TTvRenderAccess.RenderBmp: TBGRABitmap;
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

procedure TTyTreeViewLinesKeptTest.SetUp;
var
  alpha, a1, a2: TTyTreeNodeItem;
begin
  FCtl := TTyStyleController.Create(nil);
  FTree := TTvRenderAccess.Create(nil);
  FTree.Controller := FCtl;
  FTree.Font.PixelsPerInch := 96;
  FTree.SetBounds(0, 0, 300, 200);
  FTree.DefaultNodeHeight := 18;
  FTree.ShowRoot := True;
  { rows: 0 Alpha, 1 A1, 2 A1a, 3 A2 (collapsed, has a child), 4 Beta, 5 B1 }
  alpha := FTree.Items.AddChild(nil, 'Alpha');
  a1 := FTree.Items.AddChild(alpha, 'A1');
  FTree.Items.AddChild(a1, 'A1a');
  a2 := FTree.Items.AddChild(alpha, 'A2');
  FTree.Items.AddChild(a2, 'A2a');
  FTree.Items.AddChild(FTree.Items.AddChild(nil, 'Beta'), 'B1');
  alpha.Expanded := True;
  a1.Expanded := True;
  FTree.Items[FTree.Items.Count - 2].Expanded := True;
end;

procedure TTyTreeViewLinesKeptTest.TearDown;
begin
  FTree.Free;
  FCtl.Free;
end;

{ Per row, an FNV-1a hash of the row's pixels outside the caption's hit part (the indent,
  the lines and the marks), joined; 'blank' for a row with no ink there. }
function TTyTreeViewLinesKeptTest.IndentHash: string;
var
  bmp: TBGRABitmap;
  y, x, rowY, hi, inked: Integer;
  h: LongWord;
  px: TBGRAPixel;
  n, last: PTyTreeNode;
  part: TTyTreeHitPart;

  procedure Mix(AValue: LongWord);
  begin
    h := (h xor AValue) * 16777619;
  end;

begin
  Result := '';
  bmp := FTree.RenderBmp;
  try
    last := nil;
    rowY := 0;
    while rowY < FTree.Height do
    begin
      n := FTree.GetNodeAtPoint(FTree.Width div 2, rowY, part);
      if (n = nil) or (n = last) then begin Inc(rowY); Continue; end;
      last := n;
      h := 2166136261;
      { the row's band: down to where the next node starts }
      hi := rowY;
      while (hi < FTree.Height) and (FTree.GetNodeAtPoint(FTree.Width div 2, hi, part) = n) do
        Inc(hi);
      inked := 0;
      for y := rowY to hi - 1 do
        for x := 0 to FTree.Width - 1 do
        begin
          { the caption's part of the row is left out: its text is the font's }
          FTree.GetNodeAtPoint(x, rowY + 3, part);
          if part = hpLabel then Continue;
          px := bmp.GetPixel(x, y);
          if px.red + px.green + px.blue < 700 then Inc(inked);
          Mix(LongWord(x) * 65599 + LongWord(y));
          Mix((LongWord(px.red) shl 16) or (LongWord(px.green) shl 8) or px.blue);
        end;
      if inked > 0 then Result := Result + IntToHex(h, 8) + ' '
      else Result := Result + 'blank ';
      rowY := hi;
    end;
  finally
    bmp.Free;
  end;
end;

{ What the recorded hashes below stand for. Each is one row's FNV-1a hash (IndentHash) of the
  pixels of that row outside its caption's hit part, so the text's font does not enter it.
  The picture: a TTyTreeView of 300 x 200 px rendered at 96 dpi (RenderBmp, white ground) with
  a TTyStyleController that loads no theme -- the built-in default theme, its colours, its
  chevron glyphs and its --treeview-* defaults -- DefaultNodeHeight 18, ShowRoot, Indent left
  at its default, and the six rows of SetUp: Alpha (expanded), A1 (expanded), A1a, A2
  (collapsed, one child), Beta (expanded), B1.
  They were recorded from the tree view's own drawing before it moved to tyControls.TreeLines
  (#280). A change to the default theme's colours or glyphs, to the tree view's indent or
  margins, or to BGRABitmap's raster turns them red without the move being at fault: look at
  the picture first (render it, read the indent and the marks), and when it is right,
  re-record by running this suite and copying the value the failure reports as "but was". }

{ Breaks when moving the drawing changes a pixel of the default look (guides, chevrons). }
procedure TTyTreeViewLinesKeptTest.TestTheDefaultLooksAsBefore;
begin
  { the default tokens: guides, solid, chevrons }
  AssertEquals('E606B044 EC6EF58F 3E4A382F BF472357 E67F939B 6F181CA3 ', IndentHash);
end;

{ Breaks when moving the drawing changes a pixel of classic elbows, dots or the boxes. }
procedure TTyTreeViewLinesKeptTest.TestClassicDottedPlusMinusLooksAsBefore;
begin
  FTree.StyleOverride := '--treeview-lines: classic; --treeview-lines-style: dotted; ' +
    '--treeview-expander: plus-minus';
  { classic elbows, dotted, boxed +/-; no columns, left to right }
  AssertEquals('2E59E278 FC88234B FD23264B 6097317B 5E8B2E1F 6E6B910F ', IndentHash);
end;

{ Breaks when the column path or the mirrored path draws differently after the move. }
procedure TTyTreeViewLinesKeptTest.TestInColumnsAndRightToLeftLooksAsBefore;
var c: TTyColumn;
begin
  FTree.StyleOverride := '--treeview-lines: classic; --treeview-lines-style: dotted; ' +
    '--treeview-expander: plus-minus';
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Text := 'Name';
  c.Width := 250;
  { classic, dotted, boxed +/-, one header column 'Name' 250 px wide (the header band is
    above the rows and not in the hash), left to right }
  AssertEquals('columns', '2A22F393 4F82630F 3A0AA53F BF26AF57 D859DFB3 917491C3 ', IndentHash);
  FTree.Header.Columns.Clear;
  FTree.BiDiMode := bdRightToLeft;
  { the same tokens, no columns, BiDiMode right to left (mirrored) }
  AssertEquals('right to left', '8793FAC3 10FDFF89 CAEFB2E1 9F790349 AF4CD269 869D8F39 ', IndentHash);
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Text := 'Name';
  c.Width := 250;
  { the same tokens, the 'Name' column, right to left }
  AssertEquals('columns, right to left',
    '5B4EA239 A0EE1749 3608FDA9 54B96AB9 418995B1 2C3FE8D1 ', IndentHash);
end;

initialization
  RegisterClass(TTyStringGrid);
  RegisterTest(TTyGridTreeTest);
  RegisterTest(TTyTreeViewLinesKeptTest);
  RegisterTest(TTreeLinesTest);
end.
