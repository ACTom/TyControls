unit test.grid.groups2;
{ Row grouping in TTyStringGrid, batch 2: grouping kept in the columns (#343),
  HideGroupedColumns (#344), the grouping panel and the header menu (#345), the cursor on group
  rows (#346), footer rows by default (#349), layouts that carry the grouping (#351) and
  groups that start collapsed (#352).

  Every test names, in its comment, the change to the product code that must turn it red. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType, LCLIntf, LMessages, Menus,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.Grid.Layout, tyControls.StrConsts, tyControls.Painter, tyControls.Edit,
  test.grid.groups;

type
  { The batch-1 test grid, with the few more doors batch 2 needs. }
  TGroup2Grid = class(TGroupGrid)
  protected
    procedure CursorMoved(AOldCol, AOldRow: Integer); override;
  public
    MoveLog: string;       { 'C' per CursorMoved }
    procedure KeyWith(AKey: Word; AShift: TShiftState);
    procedure CharKey(AChar: Char);
    procedure DoubleClickAt(X, Y: Integer);
    function  ToggleRectAt(APos: Integer): TRect;
    function  SubtotalsOnRow(AGroupIndex: Integer): Boolean;
    { where no vertical grid line crosses heading row APos (RowLineGap), as (from, to) }
    function  HeadingGap(APos: Integer): TPoint;
    { #345 }
    function  ChipRect(ALevel: Integer): TRect;
    function  ChipAt(X, Y: Integer): Integer;
    function  DropIndexAt(X: Integer): Integer;
    function  MarkerX(AIndex: Integer): Integer;
    function  PanelH: Integer;
    function  FrozenH: Integer;
    function  MenuFor(ACol: Integer): TPopupMenu;
    { review fixes }
    procedure TypeInEditor(const AText: string);
    procedure LoseCapture;                 { the mouse capture taken away (CaptureChanged) }
    procedure ReleaseByMessage(X, Y: Integer);   { LM_LBUTTONUP, as a window gets it }
    function  ContextPopupHandled(X, Y: Integer): Boolean;   { DoContextPopup's answer }
    function  KeyTaken(AKey: Word; AShift: TShiftState): Boolean;   { KeyDown zeroed it }
    function  RenderAt(APPI: Integer): TBGRABitmap;
  end;

  TGroup2HostForm = class(TForm)
  published
    Grid: TTyStringGrid;
  end;

  TTyGridGroups2Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FFocusEvents: Integer;
    FFocusLog: string;
    FFormPopups: Integer;
    FInRender: Boolean;        { set around a Render: HookPaintFocus notes an event inside it }
    FPaintLog: string;
    procedure HookPaintFocus(Sender: TObject);
    procedure HookFocusChange(Sender: TObject);
    { rows 0, 2, 4 ... roots, the odd rows their children }
    procedure HookTwoLevels(Sender: TObject; ARow: Integer; var ALevel: Integer);
    { the region grid grouped by column 0: A #0 #2 #4 B #1 #3, OnFocusedGroupChange hooked }
    function  NewFocusGrid: TGroup2Grid;
    function  NewGrid: TGroup2Grid;
    { A, B, A, B, A in column 0; 10, 1, 20, 2, 30 in column 1. }
    function  NewRegionGrid: TGroup2Grid;
    { Two levels: (E, X), (E, Y), (N, X), (E, X) in columns 0 and 2, 1..4 in column 1. }
    function  NewTwoLevelGrid: TGroup2Grid;
    { Rows over three levels: (E X p) (E X q) (E Y p) (N X p) in columns 0, 2, 3. }
    function  NewThreeLevelGrid: TGroup2Grid;
    function  Col(G: TTyStringGrid; AIndex: Integer): TTyGridColumn;
    { The group headings in display order, each as level:key, and the data rows as #row. }
    function  Shown(G: TTyStringGrid): string;
    function  GroupCols(G: TTyStringGrid): string;
    { A form read from AForm's text into a host owned by the fixture's form; its Grid. }
    function  LoadFormGrid(const AForm: string): TGroup2Grid;
    { the fixture form's OnContextPopup: counted (FFormPopups), and taken (no menu shows) }
    procedure HookFormContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { --- #343: grouping in the form file --- }
    procedure TestGroupIndexAndDirectionStream;
    procedure TestAFormFragmentLoadsGrouped;
    procedure TestLevelsFollowGroupIndexWithGapsAndTies;
    procedure TestSettingGroupIndexGroupsTheRows;
    procedure TestGroupByColumnsWritesTheColumns;
    procedure TestEachLevelHasItsOwnDirection;
    procedure TestTheHeaderSortLeavesTheGroupsInOrder;
    procedure TestMovingAGroupedColumnKeepsItsLevel;
    procedure TestAnUndoneColumnDeleteRegroups;
    procedure TestColumnsClearedStraightUngroup;
    procedure TestAssignCarriesTheGrouping;
    procedure TestADirectionChangeKeepsTheCollapsedGroups;
    { --- #344: HideGroupedColumns --- }
    procedure TestHideGroupedColumnsStreams;
    procedure TestAGroupedColumnLeavesTheLayoutWhileGrouped;
    procedure TestItsVisibleIsNeverWritten;
    procedure TestTheCursorNeverLandsInAHiddenGroupedColumn;
    procedure TestTheSavedLayoutKeepsTheUsersVisible;
    procedure TestExportOfVisibleColumnsLeavesItOut;
    procedure TestAutoFillGivesItsWidthToTheOthers;
    { --- #346: the cursor on group rows --- }
    procedure TestUpAndDownStopOnGroupRows;
    procedure TestHomeEndAndPagesStopOnGroupRows;
    procedure TestFootersNeverHoldTheCursor;
    procedure TestLeftRightMinusPlusOnAGroupRow;
    procedure TestStarExpandsEverythingBelowAndEnterToggles;
    procedure TestNothingEditsOnAGroupRow;
    procedure TestSelectionLeavesGroupRowsOut;
    procedure TestTheGroupVanishingUnderTheCursor;
    procedure TestClickFocusesAndDoubleClickToggles;
    procedure TestAltArrowsOnADataRow;
    procedure TestGroupToggleStreams;
    procedure TestTheFocusedGroupRowHasTheCursorLook;
    { --- #349: footer rows by default --- }
    procedure TestGroupFootersDefaultsToWhenExpanded;
    procedure TestWhereTheSubtotalsGo;
    procedure TestAnExpandedGroupsCaptionRunsAcross;
    procedure TestTheDefaultThemeTintsAGroupRow;
    procedure TestAnExpandedHeadingDrawsNoSubtotal;
    { --- #351: layouts carry the grouping --- }
    procedure TestALayoutCarriesTheGrouping;
    procedure TestCollapsedKeysWithSeparatorsSurvive;
    procedure TestAVersionOneLayoutStillLoads;
    procedure TestAVersionTwoLayoutForOtherColumnsIsRefused;
    procedure TestALayoutLeavesTheTreeAlone;
    procedure TestTheStateStreamCarriesTheGrouping;
    procedure TestACollapsedGroupFilteredOutIsSaved;
    { --- #352: groups that start collapsed --- }
    procedure TestGroupsExpandedLevelsDecidesTheStart;
    procedure TestANewGroupFollowsTheRule;
    procedure TestTheUsersTogglesOutliveARebuild;
    procedure TestGroupsExpandedLevelsLoadsFromTheForm;
    procedure TestALayoutUnderTheRuleKeepsItsOpenGroups;
    { --- #345: the grouping panel and the header menu --- }
    procedure TestShowGroupPanelAndGroupableStream;
    procedure TestThePanelIsInTheFrozenBand;
    procedure TestChipGeometryLeftToRightAndMirrored;
    procedure TestChipGeometryAt168Ppi;
    procedure TestTheDropLandsWhereTheMarkerIs;
    procedure TestDraggingAHeaderIntoThePanelGroupsThere;
    procedure TestAChipDraggedAlongTheBandReLevels;
    procedure TestAChipDraggedOutUngroups;
    procedure TestAClickOnAChipFlipsItsDirection;
    procedure TestANonGroupableColumnIsRefused;
    procedure TestTheHeaderMenu;
    procedure TestThePanelIsPaintedFromItsKeys;
    { --- review focus --- }
    procedure TestFormGroupingHiddenColumnsAndALayoutRoundTrip;
    procedure TestDefaultFootersAreNoDataRows;
    { --- review fixes: data filled after a form grouped the rows --- }
    procedure TestDataFilledAfterTheFormLoadsIsGrouped;
    procedure TestRowsInsertedAndFilledAfterTheFormLoadAreGrouped;
    procedure TestGroupsThatComeWithTheDataFollowTheRule;
    procedure TestAnEditMovesTheRowToItsGroupAndTheCursorWithIt;
    { --- review fixes: kept-out columns --- }
    procedure TestAKeptOutColumnIsAnsweredInConstantTime;
    { --- review fixes: layouts --- }
    procedure TestALayoutLoadedBeforeTheDataKeepsItsOpenGroups;
    procedure TestAnOpenGroupFilteredOutComesBackOpen;
    procedure TestALayoutOfAGridNeverGroupedIsVersionOne;
    procedure TestAnUngroupingIsSavedAndUngroups;
    procedure TestSavingManyCollapsedGroupsIsNearLinear;
    procedure TestExpandAllForgetsGroupsFilteredOut;
    { --- review fixes: the grouping panel --- }
    procedure TestADropThatChangesNothingForgetsNothing;
    procedure TestAChipPressWhoseReleaseIsLostIsForgotten;
    procedure TestAChipReleasedThroughItsMessageStillClicks;
    procedure TestAHeaderRightClickIsNotPassedToTheForm;
    procedure TestTheGridsOwnPopupMenuStillShows;
    { --- review fixes: the cursor on group rows --- }
    procedure TestColumnMovesOnAGroupRowOpenNothing;
    procedure TestTabFromAGroupRowGoesToTheNextRow;
    procedure TestNoEventFiresWhilePainting;
    { --- review fixes: footer rows --- }
    procedure TestAnInnerFooterRowIsFilledEdgeToEdge;
  end;

implementation

{ ---- TGroup2Grid ---- }

procedure TGroup2Grid.KeyWith(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
end;

procedure TGroup2Grid.CharKey(AChar: Char);
var
  c: Char;
begin
  c := AChar;
  KeyPress(c);
end;

procedure TGroup2Grid.DoubleClickAt(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
  MouseUp(mbLeft, [], X, Y);
  MouseDown(mbLeft, [ssDouble], X, Y);
  DblClick;
  MouseUp(mbLeft, [], X, Y);
end;

function TGroup2Grid.ToggleRectAt(APos: Integer): TRect;
begin
  Result := GroupToggleRect(APos);
end;

function TGroup2Grid.HeadingGap(APos: Integer): TPoint;
var
  a, b: Integer;
begin
  if not RowLineGap(APos, GridMetrics, a, b) then Exit(Point(-1, -1));
  Result := Point(a, b);
end;

function TGroup2Grid.ChipRect(ALevel: Integer): TRect;
begin
  Result := GroupChipRect(ALevel);
end;

function TGroup2Grid.ChipAt(X, Y: Integer): Integer;
begin
  Result := GroupChipAt(X, Y);
end;

function TGroup2Grid.DropIndexAt(X: Integer): Integer;
begin
  Result := GroupPanelDropIndex(X);
end;

function TGroup2Grid.MarkerX(AIndex: Integer): Integer;
begin
  Result := GroupPanelMarkerX(AIndex);
end;

function TGroup2Grid.PanelH: Integer;
begin
  Result := HeaderTopPx;
end;

function TGroup2Grid.FrozenH: Integer;
begin
  Result := FrozenHeightPx;
end;

function TGroup2Grid.MenuFor(ACol: Integer): TPopupMenu;
begin
  Result := HeaderMenuFor(ACol) as TPopupMenu;
end;

procedure TGroup2Grid.TypeInEditor(const AText: string);
begin
  InlineEditor.Text := AText;
end;

procedure TGroup2Grid.CursorMoved(AOldCol, AOldRow: Integer);
begin
  inherited CursorMoved(AOldCol, AOldRow);
  MoveLog := MoveLog + 'C';
end;

procedure TGroup2Grid.LoseCapture;
begin
  CaptureChanged;
end;

procedure TGroup2Grid.ReleaseByMessage(X, Y: Integer);
begin
  Perform(LM_LBUTTONUP, 0, PtrInt(Word(X) or (PtrUInt(Word(Y)) shl 16)));
end;

function TGroup2Grid.ContextPopupHandled(X, Y: Integer): Boolean;
begin
  Result := False;
  DoContextPopup(Point(X, Y), Result);
end;

function TGroup2Grid.KeyTaken(AKey: Word; AShift: TShiftState): Boolean;
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
  Result := k = 0;
end;

function TGroup2Grid.RenderAt(APPI: Integer): TBGRABitmap;
var
  bmp: TBitmap;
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

function TGroup2Grid.SubtotalsOnRow(AGroupIndex: Integer): Boolean;
begin
  Result := (GroupCount >= 0) and GroupRowShowsSubtotals(AGroupIndex);   { the order built }
end;

{ ---- fixture ---- }

procedure TTyGridGroups2Test.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }' +
    'TyGridGroupFooter { background: #FFFFFF; color: #000000; }');
end;

procedure TTyGridGroups2Test.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

function TTyGridGroups2Test.NewGrid: TGroup2Grid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TGroup2Grid.Create(FForm);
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
  Result.GridLines := False;
  Result.RowCount := 10;
end;

function TTyGridGroups2Test.NewRegionGrid: TGroup2Grid;
const
  K: array[0..4] of string = ('A', 'B', 'A', 'B', 'A');
  V: array[0..4] of string = ('10', '1', '20', '2', '30');
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 5;
  for i := 0 to 4 do
  begin
    Result.Cells[0, i] := K[i];
    Result.Cells[1, i] := V[i];
  end;
end;

function TTyGridGroups2Test.NewTwoLevelGrid: TGroup2Grid;
const
  K0: array[0..3] of string = ('E', 'E', 'N', 'E');
  K2: array[0..3] of string = ('X', 'Y', 'X', 'X');
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 4;
  for i := 0 to 3 do
  begin
    Result.Cells[0, i] := K0[i];
    Result.Cells[1, i] := IntToStr(i + 1);
    Result.Cells[2, i] := K2[i];
  end;
end;

function TTyGridGroups2Test.Col(G: TTyStringGrid; AIndex: Integer): TTyGridColumn;
begin
  Result := G.Header.Columns.Items[AIndex] as TTyGridColumn;
end;

function TTyGridGroups2Test.Shown(G: TTyStringGrid): string;
var
  p, gi: Integer;
  info: TTyGridGroupInfo;
begin
  Result := '';
  for p := 0 to G.DisplayRowCount - 1 do
    case G.RowKindAt(p, gi) of
      grkGroup:
        begin
          info := G.GroupInfo(gi);
          Result := Result + IntToStr(info.Level) + ':' + info.Key + ' ';
        end;
      grkGroupFooter: Result := Result + 'F ';
    else
      Result := Result + '#' + IntToStr(G.DisplayToData(p)) + ' ';
    end;
end;

function TTyGridGroups2Test.GroupCols(G: TTyStringGrid): string;
var
  a: TTyIntArray;
  i: Integer;
begin
  a := G.GroupColumns;
  Result := '';
  for i := 0 to High(a) do Result := Result + IntToStr(a[i]) + ' ';
end;

{ ==== #343: grouping in the form file ==== }

{ Red if GroupIndex or GroupDirection is not published (nothing written, nothing read back), or
  is written at its default. }
procedure TTyGridGroups2Test.TestGroupIndexAndDirectionStream;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
  i: Integer;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group2Host1';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    for i := 0 to 2 do Src.Grid.Header.Columns.Add;
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('no GroupIndex at its default', 0, Pos('GroupIndex', Txt.DataString));
    AssertEquals('no GroupDirection at its default', 0, Pos('GroupDirection', Txt.DataString));

    Col(Src.Grid, 1).GroupIndex := 0;
    Col(Src.Grid, 1).GroupDirection := sdDescending;
    Col(Src.Grid, 2).GroupIndex := 1;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertEquals('levels read back', '1 2 ', GroupCols(Dst.FindComponent('Grid') as TTyStringGrid));
    AssertTrue('direction read back',
      Col(Dst.FindComponent('Grid') as TTyStringGrid, 1).GroupDirection = sdDescending);
    AssertTrue('the other level keeps the default',
      Col(Dst.FindComponent('Grid') as TTyStringGrid, 2).GroupDirection = sdAscending);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if Loaded does not take the columns' grouping in (a form loads ungrouped), or if the
  columns are taken in while the form is read (a level is set before its column exists). }
procedure TTyGridGroups2Test.TestAFormFragmentLoadsGrouped;
const
  Form =
    'object Group2Host2: TGroup2HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 1'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '        GroupDirection = sdDescending'#10 +
    '      end>'#10 +
    '  end'#10 +
    'end'#10;
var
  Dst: TGroup2HostForm;
  Txt: TStringStream;
  MS: TMemoryStream;
  G: TTyStringGrid;
begin
  Dst := TGroup2HostForm.CreateNew(nil);
  Txt := TStringStream.Create(Form);
  MS := TMemoryStream.Create;
  try
    ObjectTextToBinary(Txt, MS);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    G := Dst.FindComponent('Grid') as TTyStringGrid;
    AssertEquals('grouped by column 2, then column 0', '2 0 ', GroupCols(G));
    G.RowCount := 3;
    G.Cells[0, 0] := 'a'; G.Cells[2, 0] := 'x';
    G.Cells[0, 1] := 'b'; G.Cells[2, 1] := 'y';
    G.Cells[0, 2] := 'a'; G.Cells[2, 2] := 'y';
    (G as TGroup2Grid).Reorder;     { an edit regroups nothing until the order is rebuilt }
    AssertEquals('column 2 descending outside, column 0 inside',
      '0:y 1:a #2 1:b #1 0:x 1:a #0 ', Shown(G));
  finally
    MS.Free;
    Txt.Free;
    Dst.Free;
  end;
end;

{ Red if the levels are not ordered by GroupIndex (column order instead), if a gap is taken
  for an empty level, or if a tie is broken otherwise than by the column's index. }
procedure TTyGridGroups2Test.TestLevelsFollowGroupIndexWithGapsAndTies;
var
  G: TGroup2Grid;
begin
  G := NewGrid;
  Col(G, 3).GroupIndex := 5;
  Col(G, 2).GroupIndex := 2;
  Col(G, 0).GroupIndex := 2;
  Col(G, 1).GroupIndex := 0;
  AssertEquals('by GroupIndex, a tie by index, the gaps are no levels', '1 0 2 3 ', GroupCols(G));
  Col(G, 1).GroupIndex := 9;
  AssertEquals('moved to the inside', '0 2 3 1 ', GroupCols(G));
  Col(G, 2).GroupIndex := -7;
  AssertEquals('below -1 is not grouped', -1, Col(G, 2).GroupIndex);
  AssertEquals('and out of the levels', '0 3 1 ', GroupCols(G));
end;

{ Red if setting GroupIndex on a column does not regroup the rows. }
procedure TTyGridGroups2Test.TestSettingGroupIndexGroupsTheRows;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  AssertEquals('not grouped', 0, G.GroupCount);
  Col(G, 0).GroupIndex := 0;
  AssertEquals('grouped by column 0', '0:A #0 #2 #4 0:B #1 #3 ', Shown(G));
  AssertEquals('GroupColumn', 0, G.GroupColumn);
  Col(G, 0).GroupIndex := -1;
  AssertEquals('ungrouped', 0, G.GroupCount);
  AssertEquals('every row', '#0 #1 #2 #3 #4 ', Shown(G));
end;

{ Red if GroupByColumns keeps a list of its own instead of writing the columns, leaves an
  earlier grouped column's GroupIndex, or resets GroupDirection. }
procedure TTyGridGroups2Test.TestGroupByColumnsWritesTheColumns;
var
  G: TGroup2Grid;
begin
  G := NewGrid;
  Col(G, 2).GroupDirection := sdDescending;
  G.GroupByColumns([2, 0, 2, 9]);
  AssertEquals('column 2 outermost', 0, Col(G, 2).GroupIndex);
  AssertEquals('column 0 next (the repeat and the stray index passed over)', 1, Col(G, 0).GroupIndex);
  AssertEquals('column 1 not grouped', -1, Col(G, 1).GroupIndex);
  AssertEquals('the grid agrees', '2 0 ', GroupCols(G));
  G.GroupByColumns([1]);
  AssertEquals('column 2 let go', -1, Col(G, 2).GroupIndex);
  AssertEquals('column 0 let go', -1, Col(G, 0).GroupIndex);
  AssertEquals('column 1 alone', 0, Col(G, 1).GroupIndex);
  AssertTrue('the direction is left alone', Col(G, 2).GroupDirection = sdDescending);
  G.UngroupRows;
  AssertEquals('ungrouped', -1, Col(G, 1).GroupIndex);
  AssertEquals('nothing grouped', '', GroupCols(G));
  G.RowCount := 2;
  G.Cells[1, 0] := 'a';
  G.Cells[1, 1] := 'b';
  G.GroupByColumn(1);
  G.CollapseGroup(0);
  G.GroupByColumn(1);
  AssertFalse('grouping by the same column again forgets the collapsed groups, as it did',
    G.GroupInfo(0).Collapsed);
end;

{ Red if a level's groups follow the grid's sort direction (or one direction for all levels)
  instead of their column's GroupDirection. }
procedure TTyGridGroups2Test.TestEachLevelHasItsOwnDirection;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  AssertEquals('both ascending', '0:E 1:X #0 #3 1:Y #1 0:N 1:X #2 ', Shown(G));
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('outer descending, inner ascending', '0:N 1:X #2 0:E 1:X #0 #3 1:Y #1 ', Shown(G));
  Col(G, 0).GroupDirection := sdAscending;
  Col(G, 2).GroupDirection := sdDescending;
  AssertEquals('outer ascending, inner descending', '0:E 1:Y #1 1:X #0 #3 0:N 1:X #2 ', Shown(G));
end;

{ Red if the header sort's direction still orders the groups (EffectiveSortKeys or
  OrderByGroupKeys reading FSortDir for the grouped columns). }
procedure TTyGridGroups2Test.TestTheHeaderSortLeavesTheGroupsInOrder;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.SortByColumn(1, sdDescending);
  AssertEquals('groups ascending, rows descending inside', '0:A #4 #2 #0 0:B #3 #1 ', Shown(G));
  G.SortByColumn(0, sdDescending);
  AssertEquals('sorting by the grouped column turns no group over', '0:A #0 #2 #4 0:B #1 #3 ', Shown(G));
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('only GroupDirection does', '0:B #1 #3 0:A #0 #2 #4 ', Shown(G));
  { the same with the host's keys (OrderByGroupKeys' other path) }
end;

{ Red if a column move remaps the grouping by screen place (the level would follow the place),
  or if an inserted column shifts the levels off their columns. }
procedure TTyGridGroups2Test.TestMovingAGroupedColumnKeepsItsLevel;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.MoveColumn(2, 0);
  AssertEquals('still column 0 then column 2', '0 2 ', GroupCols(G));
  AssertEquals('the same groups', '0:E 1:X #0 #3 1:Y #1 0:N 1:X #2 ', Shown(G));
  G.InsertColumn(1);
  AssertEquals('the indexes follow their columns', '0 3 ', GroupCols(G));
  AssertEquals('GroupIndex stays on the column', 1, Col(G, 3).GroupIndex);
  AssertEquals('the new column is not grouped', -1, Col(G, 1).GroupIndex);
end;

{ Red if the column snapshot leaves GroupIndex or GroupDirection out (an undone delete brings
  the column back ungrouped). }
procedure TTyGridGroups2Test.TestAnUndoneColumnDeleteRegroups;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  Col(G, 2).GroupDirection := sdDescending;
  G.DeleteColumn(2);
  AssertEquals('one level left', '0 ', GroupCols(G));
  G.Undo;
  AssertEquals('back at its level', 1, Col(G, 2).GroupIndex);
  AssertTrue('in its direction', Col(G, 2).GroupDirection = sdDescending);
  AssertEquals('the grid groups by it again', '0 2 ', GroupCols(G));
end;

{ Red if the grid does not work the grouping out again when the columns change behind its back
  (Header.Columns.Clear left it grouped by columns that are gone). }
procedure TTyGridGroups2Test.TestColumnsClearedStraightUngroup;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.Header.Columns.Add;
  AssertEquals('a column added is not grouped (it is heard of before its constructor ran)',
    '0 2 ', GroupCols(G));
  Col(G, 2).Index := 0;                    { the collection reordered: the levels follow }
  AssertEquals('column 2 (level 1) is index 0 now, column 0 (level 0) index 1',
    '1 0 ', GroupCols(G));
  Col(G, 0).Index := 2;                    { and back }
  AssertEquals('back', '0 2 ', GroupCols(G));
  G.Header.Columns.Delete(0);
  AssertEquals('the remaining grouped column, now at index 1', '1 ', GroupCols(G));
  G.Header.Columns.Clear;
  AssertEquals('nothing grouped', '', GroupCols(G));
  AssertEquals('no groups', 0, G.GroupCount);
end;

{ Red if TTyGridColumn.Assign leaves GroupIndex or GroupDirection behind. }
procedure TTyGridGroups2Test.TestAssignCarriesTheGrouping;
var
  A, B: TGroup2Grid;
begin
  A := NewTwoLevelGrid;
  B := NewTwoLevelGrid;
  Col(A, 2).GroupIndex := 0;
  Col(A, 2).GroupDirection := sdDescending;
  B.Header.Columns.Assign(A.Header.Columns);
  AssertEquals('grouped like A', '2 ', GroupCols(B));
  AssertTrue('in A''s direction', Col(B, 2).GroupDirection = sdDescending);
end;

{ Red if a direction change is treated as a regrouping (which forgets the collapsed groups). }
procedure TTyGridGroups2Test.TestADirectionChangeKeepsTheCollapsedGroups;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(0);
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('B first, A still collapsed', '0:B #1 #3 0:A ', Shown(G));
end;

{ ==== #344: HideGroupedColumns ==== }

{ Red if HideGroupedColumns is written at its default, or not published (not read back). }
procedure TTyGridGroups2Test.TestHideGroupedColumnsStreams;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group2Host3';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    AssertFalse('off by default', Src.Grid.HideGroupedColumns);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('the default is not written', 0, Pos('HideGroupedColumns', Txt.DataString));
    Src.Grid.HideGroupedColumns := True;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back', (Dst.FindComponent('Grid') as TTyStringGrid).HideGroupedColumns);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if a grouped column keeps its place while HideGroupedColumns is on (width, hit), or does
  not come back when ungrouped or when the property is turned off. }
procedure TTyGridGroups2Test.TestAGroupedColumnLeavesTheLayoutWhileGrouped;
var
  G: TGroup2Grid;
  left1, y: Integer;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  left1 := G.ColLeft(1);
  AssertEquals('not grouped: shown', G.Scale(80), G.ColWidth(1));
  G.GroupByColumn(1);
  AssertEquals('grouped: no width', 0, G.ColWidth(1));
  AssertTrue('hidden', G.IsHiddenColumn(1));
  AssertEquals('column 2 stands where it stood', left1, G.ColLeft(2));
  y := G.RowRectAt(1).Top + 3;
  AssertEquals('a click there is on column 2', 2, G.HitAt(left1 + 5, y).Col);
  G.HideGroupedColumns := False;
  AssertEquals('turned off: back', G.Scale(80), G.ColWidth(1));
  AssertFalse('not hidden', G.IsHiddenColumn(1));
  G.HideGroupedColumns := True;
  AssertEquals('on again: gone', 0, G.ColWidth(1));
  G.UngroupRows;
  AssertEquals('ungrouped: back', G.Scale(80), G.ColWidth(1));
  AssertEquals('column 2 after it again', left1 + G.Scale(80), G.ColLeft(2));
end;

{ Red if hiding a grouped column writes its Visible (or coVisible), so that ungrouping, the form
  or the layout loses what the user set. }
procedure TTyGridGroups2Test.TestItsVisibleIsNeverWritten;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  G.GroupByColumn(1);
  AssertTrue('Visible stays True', Col(G, 1).Visible);
  AssertTrue('coVisible stays', coVisible in Col(G, 1).Options);
  G.HideColumn(1);                       { the user hides it as well }
  G.UngroupRows;
  AssertFalse('the user''s Visible is kept', Col(G, 1).Visible);
  AssertEquals('so it stays hidden', 0, G.ColWidth(1));
  G.ShowColumn(1);
  AssertEquals('and comes back when shown', G.Scale(80), G.ColWidth(1));
end;

{ Red if the cursor can stand in, or move into, a grouped column hidden by HideGroupedColumns. }
procedure TTyGridGroups2Test.TestTheCursorNeverLandsInAHiddenGroupedColumn;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.Col := 1;
  G.HideGroupedColumns := True;
  G.GroupByColumn(1);
  AssertFalse('moved off the column that went', G.Col = 1);
  G.Col := 0;
  G.KeyWith(VK_RIGHT, []);
  AssertEquals('Right steps over it', 2, G.Col);
  G.KeyWith(VK_LEFT, []);
  AssertEquals('Left steps over it', 0, G.Col);
  G.Col := 1;
  AssertFalse('nor can code put it there', G.Col = 1);
end;

{ Red if the saved layout records the grouped column as hidden (the user's Visible lost on the
  next load). }
procedure TTyGridGroups2Test.TestTheSavedLayoutKeepsTheUsersVisible;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  G.GroupByColumn(1);
  G.HideColumn(3);
  s := G.SaveLayoutToString;
  H := NewRegionGrid;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertTrue('the grouped column was visible for the user', Col(H, 1).Visible);
  AssertFalse('the column the user hid is hidden', Col(H, 3).Visible);
end;

{ Red if the export of the visible columns still writes a grouped column HideGroupedColumns
  hides. }
procedure TTyGridGroups2Test.TestExportOfVisibleColumnsLeavesItOut;
var
  G: TGroup2Grid;
  csv: string;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  G.GroupByColumn(0);
  csv := G.SaveToCSVText(',', -1, -1, -1, -1, False, True);
  AssertEquals('no key column in the visible export', 0, Pos('A', csv));
  csv := G.SaveToCSVText(',', -1, -1, -1, -1, False, False);
  AssertTrue('the full export still has it', Pos('A', csv) > 0);
end;

{ Red if AutoFillColumns still counts the hidden grouped column (it keeps part of the width and
  the others do not fill the view). }
procedure TTyGridGroups2Test.TestAutoFillGivesItsWidthToTheOthers;
var
  G: TGroup2Grid;
  before: Integer;
begin
  G := NewRegionGrid;
  G.AutoFillColumns := True;
  G.HideGroupedColumns := True;
  before := G.ColWidth(0);
  G.GroupByColumn(1);
  AssertTrue('the shown columns are wider', G.ColWidth(0) > before);
  AssertTrue('and fill the view', G.ColWidth(0) + G.ColWidth(2) + G.ColWidth(3) >= 4 * before - 3);
end;

{ ==== #346: the cursor on group rows ==== }

procedure TTyGridGroups2Test.HookFocusChange(Sender: TObject);
begin
  Inc(FFocusEvents);
  FFocusLog := FFocusLog + IntToStr((Sender as TTyStringGrid).FocusedGroup) + ';';
end;

{ The region grid grouped by column 0: A(0) #0 #2 #4 B(1) #1 #3 -- positions 0..7. }
function TTyGridGroups2Test.NewFocusGrid: TGroup2Grid;
begin
  Result := NewRegionGrid;
  Result.GroupByColumn(0);
  Result.OnFocusedGroupChange := @HookFocusChange;
  FFocusEvents := 0;
  FFocusLog := '';
end;

{ Red if Up / Down step over the group rows (RowStep's data rows only), or if a group row the
  cursor stands on is not FocusedGroup, or if Row is moved off its data row by it. }
procedure TTyGridGroups2Test.TestUpAndDownStopOnGroupRows;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.Row := 1;                              { B's first row, position 5 }
  AssertEquals('on a data row', -1, G.FocusedGroup);
  G.KeyWith(VK_UP, []);
  AssertEquals('Up stops on B''s heading', 1, G.FocusedGroup);
  AssertEquals('Row keeps the data row', 1, G.Row);
  G.KeyWith(VK_UP, []);
  AssertEquals('Up again: A''s last row', -1, G.FocusedGroup);
  AssertEquals('Row', 4, G.Row);
  G.KeyWith(VK_DOWN, []);
  AssertEquals('Down: B''s heading', 1, G.FocusedGroup);
  G.KeyWith(VK_DOWN, []);
  AssertEquals('Down: off it', -1, G.FocusedGroup);
  AssertEquals('onto B''s first row', 1, G.Row);
  AssertEquals('one event per change', 4, FFocusEvents);
  AssertEquals('what each event saw', '1;-1;1;-1;', FFocusLog);
  G.KeyWith(VK_UP, []);
  AssertEquals('Up: B''s heading again, Row kept', 1, G.Row);
  G.KeyWith(VK_DOWN, []);
  AssertEquals('Down onto the very row Row kept leaves the group row', -1, G.FocusedGroup);
  AssertEquals('Row', 1, G.Row);
end;

{ Red if Ctrl+Home / Ctrl+End, PgUp / PgDn or Home / End on a group row skip the group rows. }
procedure TTyGridGroups2Test.TestHomeEndAndPagesStopOnGroupRows;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.Row := 3;
  G.KeyWith(VK_HOME, [ssCtrl]);
  AssertEquals('Ctrl+Home: the first row is A''s heading', 0, G.FocusedGroup);
  G.KeyWith(VK_END, []);
  AssertEquals('End on a group row: the last row', -1, G.FocusedGroup);
  AssertEquals('which is #3', 3, G.Row);
  G.KeyWith(VK_HOME, []);
  AssertEquals('Home on a data row stays on it (first column)', -1, G.FocusedGroup);
  G.KeyWith(VK_UP, []);
  G.KeyWith(VK_UP, []);
  AssertEquals('two up: B''s heading', 1, G.FocusedGroup);
  G.KeyWith(VK_HOME, []);
  AssertEquals('Home on a group row: the first row', 0, G.FocusedGroup);
  G.KeyWith(VK_NEXT, []);
  AssertEquals('PgDn from the top of a tall view: the last row', -1, G.FocusedGroup);
  G.KeyWith(VK_PRIOR, []);
  AssertEquals('PgUp: back to the heading on top', 0, G.FocusedGroup);
end;

{ Red if a footer row can hold the cursor. }
procedure TTyGridGroups2Test.TestFootersNeverHoldTheCursor;
var
  G: TGroup2Grid;
  p, gi: Integer;
  saw: string;
begin
  G := NewFocusGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupFooters := gfWhenExpanded;      { A #0 #2 #4 F B #1 #3 F }
  G.KeyWith(VK_HOME, [ssCtrl]);
  saw := '';
  for p := 0 to 9 do
  begin
    if G.FocusedGroup >= 0 then saw := saw + 'G' else saw := saw + 'd';
    G.KeyWith(VK_DOWN, []);
  end;
  AssertEquals('headings and rows, no footer', 'GdddGddddd', saw);
  gi := -1;
  AssertTrue('the last position is a footer', G.RowKindAt(G.DisplayRowCount - 1, gi) = grkGroupFooter);
  G.KeyWith(VK_END, [ssCtrl]);
  AssertEquals('Ctrl+End stops on the last data row', 3, G.Row);
  AssertEquals('not on a group', -1, G.FocusedGroup);
end;

{ Red if Left / '-' do not collapse a group row (or on a collapsed one do not go to the parent),
  Right / '+' do not expand, or RTL does not swap Left and Right. }
procedure TTyGridGroups2Test.TestLeftRightMinusPlusOnAGroupRow;
var
  G: TGroup2Grid;
  fg: Integer;
begin
  G := NewTwoLevelGrid;                    { E: X(#0 #3) Y(#1); N: X(#2) }
  G.GroupByColumns([0, 2]);
  G.KeyWith(VK_HOME, [ssCtrl]);
  G.KeyWith(VK_DOWN, []);                  { E/X }
  fg := G.FocusedGroup;
  AssertEquals('on E/X', 'X', G.GroupInfo(fg).Key);
  G.KeyWith(VK_LEFT, []);
  AssertTrue('Left collapses', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.KeyWith(VK_LEFT, []);
  AssertEquals('Left on a collapsed group: the parent', 'E', G.GroupInfo(G.FocusedGroup).Key);
  AssertFalse('which stays open', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.KeyWith(VK_SUBTRACT, []);
  G.CharKey('-');                          { the pad key's own character: swallowed }
  AssertTrue('pad minus collapses E', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('once: still on E', 'E', G.GroupInfo(G.FocusedGroup).Key);
  G.KeyWith(VK_RIGHT, []);
  AssertFalse('Right expands', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.CharKey('-');
  AssertTrue('the - character collapses', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.CharKey('+');
  AssertFalse('the + character expands', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.BiDiMode := bdRightToLeft;
  G.KeyWith(VK_RIGHT, []);
  AssertTrue('RTL: Right collapses', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.KeyWith(VK_LEFT, []);
  AssertFalse('RTL: Left expands', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.BiDiMode := bdLeftToRight;
  G.KeyWith(VK_DOWN, []);                  { E/X, collapsed since the start }
  G.KeyWith(VK_RIGHT, []);                 { open }
  G.KeyWith(VK_SUBTRACT, []);
  G.CharKey('-');                          { the pad key's character: acted on once only }
  AssertEquals('still on E/X', 'X', G.GroupInfo(G.FocusedGroup).Key);
  AssertTrue('collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
end;

{ Red if '*' expands only the group itself, or Enter does not toggle it. }
procedure TTyGridGroups2Test.TestStarExpandsEverythingBelowAndEnterToggles;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.CollapseAllGroups;
  G.KeyWith(VK_HOME, [ssCtrl]);           { E }
  G.CharKey('*');
  AssertEquals('E and both of its groups open; N and N/X shut',
    '0:E 1:X #0 #3 1:Y #1 0:N ', Shown(G));
  G.KeyWith(VK_RETURN, []);
  AssertEquals('Enter toggles E', '0:E 0:N ', Shown(G));
  G.KeyWith(VK_RETURN, []);
  AssertEquals('and back', '0:E 1:X #0 #3 1:Y #1 0:N ', Shown(G));
end;

{ Red if nothing stops editing on a group row: F2, typing, Delete, Space and paste reach the
  data cell the cursor last had. }
procedure TTyGridGroups2Test.TestNothingEditsOnAGroupRow;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.Col := 1;
  G.Row := 0;
  G.KeyWith(VK_UP, []);                    { A's heading }
  AssertEquals('on A', 0, G.FocusedGroup);
  G.KeyWith(VK_F2, []);
  AssertFalse('F2 opens no editor', G.EditorMode);
  G.CharKey('7');
  AssertFalse('typing opens no editor', G.EditorMode);
  AssertEquals('and writes nothing', '10', G.Cells[1, 0]);
  G.KeyWith(VK_DELETE, []);
  AssertFalse('Delete opens no editor', G.EditorMode);
  AssertFalse('BeginEdit refuses', G.BeginEdit);
end;

{ Red if the selection (or SelectAll) counts a group or footer row, or the data cell the cursor
  last had stays selected while a group row has the cursor. }
procedure TTyGridGroups2Test.TestSelectionLeavesGroupRowsOut;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupFooters := gfWhenExpanded;
  G.Row := 0;
  AssertEquals('a data cell selected', 1, G.SelectedCellCount);
  G.KeyWith(VK_UP, []);
  AssertEquals('on a group row nothing is selected', 0, G.SelectedCellCount);
  G.SelectAll;
  AssertEquals('SelectAll leaves the group row', -1, G.FocusedGroup);
  AssertEquals('every data cell, no heading, no footer', 5 * 4, G.SelectedCellCount);
end;

{ Red if FocusedGroup is left naming a group that is gone, or an index out of range, after a
  filter or a regrouped edit takes the group away; it falls back to a row that is shown. }
procedure TTyGridGroups2Test.TestTheGroupVanishingUnderTheCursor;
var
  G: TGroup2Grid;
  i: Integer;
begin
  G := NewFocusGrid;
  G.Row := 1;
  G.KeyWith(VK_UP, []);                    { B }
  AssertEquals('on B', 1, G.FocusedGroup);
  G.SetColumnFilter(0, 'A');                     { B is filtered out }
  AssertTrue('a valid answer', G.FocusedGroup < G.GroupCount);
  AssertEquals('A''s heading is what is left: no group focused or A', True,
    (G.FocusedGroup = -1) or (G.GroupInfo(G.FocusedGroup).Key = 'A'));
  AssertTrue('the cursor is on something shown',
    (G.FocusedGroup >= 0) or (G.DataPos(G.Row) >= 0));
  G.ClearFilters;
  G.Row := 1;
  G.KeyWith(VK_UP, []);                    { B again }
  for i := 0 to G.RowCount - 1 do
    if G.Cells[0, i] = 'B' then G.Cells[0, i] := 'A';
  G.Reorder;                               { the edit regroups when the order is built }
  AssertTrue('no index out of range', G.FocusedGroup < G.GroupCount);
  AssertTrue('on something shown', (G.FocusedGroup >= 0) or (G.DataPos(G.Row) >= 0));

  { a group hidden under its collapsed parent hands the cursor to the parent's row }
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.Row := 2;                              { N/X's row }
  G.KeyWith(VK_UP, []);                    { N/X }
  AssertEquals('on N/X', 1, G.GroupInfo(G.FocusedGroup).Level);
  G.CollapseGroup(3);                      { N, from code }
  AssertEquals('on N now (not the first row, E)', 'N', G.GroupInfo(G.FocusedGroup).Key);
  AssertEquals('at level 0', 0, G.GroupInfo(G.FocusedGroup).Level);
end;

{ Red if a click on a group row toggles it (gtButton), if it does not focus it, if a
  double-click does not toggle it, or if gtRowClick does not bring the old toggling back. }
procedure TTyGridGroups2Test.TestClickFocusesAndDoubleClickToggles;
var
  G: TGroup2Grid;
  r, tg: TRect;
begin
  G := NewFocusGrid;
  AssertTrue('gtButton by default', G.GroupToggle = gtButton);
  r := G.RowRectAt(4);                     { B's heading }
  G.ClickAt(r.Left + 150, (r.Top + r.Bottom) div 2);
  AssertEquals('the click focuses B', 1, G.FocusedGroup);
  AssertFalse('and does not toggle it', G.GroupInfo(1).Collapsed);
  G.DoubleClickAt(r.Left + 150, (r.Top + r.Bottom) div 2);
  AssertTrue('a double-click toggles it', G.GroupInfo(1).Collapsed);
  tg := G.ToggleRectAt(4);
  G.ClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
  AssertFalse('a click on its mark toggles it', G.GroupInfo(1).Collapsed);
  G.DoubleClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
  AssertFalse('a double-click on the mark toggles twice, not three times', G.GroupInfo(1).Collapsed);
  G.GroupToggle := gtRowClick;
  G.ClickAt(r.Left + 150, (r.Top + r.Bottom) div 2);
  AssertTrue('gtRowClick: any click toggles', G.GroupInfo(1).Collapsed);
  AssertEquals('and focuses', 1, G.FocusedGroup);
end;

{ Red if Alt+Left on a data row does not collapse its innermost group and put the cursor on
  it, or Alt+Right does not expand. }
procedure TTyGridGroups2Test.TestAltArrowsOnADataRow;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.Row := 3;                              { E/X }
  G.KeyWith(VK_LEFT, [ssAlt]);
  AssertEquals('on the innermost group', 'X', G.GroupInfo(G.FocusedGroup).Key);
  AssertEquals('of E', 1, G.GroupInfo(G.FocusedGroup).Level);
  AssertTrue('collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('Row kept', 3, G.Row);
  G.KeyWith(VK_DOWN, []);
  G.KeyWith(VK_DOWN, []);                  { E/Y heading, #1 }
  AssertEquals('on #1', 1, G.Row);
  G.CollapseGroup(G.GroupCount - 1);       { anything; then Alt+Right on #1 expands its own }
  G.KeyWith(VK_RIGHT, [ssAlt]);
  AssertEquals('Alt+Right leaves the cursor on the row', -1, G.FocusedGroup);
end;

{ Red if GroupToggle is not published or is written at its default. }
procedure TTyGridGroups2Test.TestGroupToggleStreams;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group2Host4';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('the default is not written', 0, Pos('GroupToggle', Txt.DataString));
    Src.Grid.GroupToggle := gtRowClick;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back', (Dst.FindComponent('Grid') as TTyStringGrid).GroupToggle = gtRowClick);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if a focused group row is painted like any group row (no cursor look). Paint test:
  DoubleBuffered set explicitly. }
procedure TTyGridGroups2Test.TestTheFocusedGroupRowHasTheCursorLook;
var
  G: TGroup2Grid;
  B: TBGRABitmap;
  r, rd: TRect;
  px, px0, pd: TBGRAPixel;
begin
  FCtl.LoadThemeCss(
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridCell:selected { background: #0000FF; color: #FFFFFF; }' +
    'TyGridActiveCell { background: #00FF00; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }');
  G := NewFocusGrid;
  G.DoubleBuffered := False;
  r := G.RowRectAt(4);                     { B's heading }
  rd := G.RowRectAt(5);                    { #1, the row Row keeps }
  B := G.Render;
  try
    px0 := B.GetPixel(r.Left + 300, (r.Top + r.Bottom) div 2);
  finally
    B.Free;
  end;
  G.Row := 1;
  G.KeyWith(VK_UP, []);
  B := G.Render;
  try
    px := B.GetPixel(r.Left + 300, (r.Top + r.Bottom) div 2);
    pd := B.GetPixel(rd.Left + 3, (rd.Top + rd.Bottom) div 2);
  finally
    B.Free;
  end;
  AssertEquals('not blue before', 255, Integer(px0.red));
  AssertEquals('the selection''s blue on the focused row', 255, Integer(px.blue));
  AssertEquals('no red in it', 0, Integer(px.red));
  AssertEquals('the row Row keeps wears no cursor (not green)', 255, Integer(pd.red));
  AssertEquals('nor the selection (not blue)', 255, Integer(pd.green));
end;

{ ==== #349: footer rows by default ==== }

{ Red if GroupFooters still defaults to gfNone (constructor or the declared default). }
procedure TTyGridGroups2Test.TestGroupFootersDefaultsToWhenExpanded;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group2Host6';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    AssertTrue('gfWhenExpanded', Src.Grid.GroupFooters = gfWhenExpanded);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('the default is not written', 0, Pos('GroupFooters', Txt.DataString));
    Src.Grid.GroupFooters := gfNone;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('gfNone is written and read back',
      (Dst.FindComponent('Grid') as TTyStringGrid).GroupFooters = gfNone);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if a group row draws its subtotals where a footer row carries them, or leaves them off
  where none does. The matrix {gfNone, gfWhenExpanded, gfAlways} x {expanded, collapsed} x
  ShowGroupSubtotals, on the layout routine. }
procedure TTyGridGroups2Test.TestWhereTheSubtotalsGo;
const
  { [footers][collapsed][show] -> on the group row }
  Want: array[TTyGridGroupFooters, Boolean, Boolean] of Boolean = (
    { gfNone }         ((False, True), (False, True)),
    { gfWhenExpanded } ((False, False), (False, True)),
    { gfAlways }       ((False, False), (False, False)));
var
  G: TGroup2Grid;
  f: TTyGridGroupFooters;
  c, s: Boolean;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  for f := Low(TTyGridGroupFooters) to High(TTyGridGroupFooters) do
    for c := False to True do
      for s := False to True do
      begin
        G.GroupFooters := f;
        G.ShowGroupSubtotals := s;
        if c then G.CollapseGroup(0) else G.ExpandGroup(0);
        AssertEquals(Format('footers %d, collapsed %s, show %s',
          [Ord(f), BoolToStr(c, True), BoolToStr(s, True)]),
          Want[f, c, s], G.SubtotalsOnRow(0));
      end;
end;

{ Red if an expanded group's caption still carries the subtotals of the columns it covers when
  its footer row shows them (the default), or a collapsed one's lacks them. }
procedure TTyGridGroups2Test.TestAnExpandedGroupsCaptionRunsAcross;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(0, gagCount);       { under the caption }
  G.GroupByColumn(0);
  AssertTrue('precondition: a subtotal to append', G.GroupFooterText(0, 0) <> '');
  AssertEquals('expanded: no subtotal appended (the footer row has it)', 0,
    Pos(G.GroupFooterText(0, 0), G.GroupCaption(0)));
  G.CollapseGroup(0);
  AssertTrue('collapsed: the subtotal moves into the caption',
    Pos(G.GroupFooterText(0, 0), G.GroupCaption(0)) > 0);
end;

{ Red if the default theme draws a group row like a data row (no tint). Paint test,
  DoubleBuffered set explicitly, the shipped default theme (no controller). }
procedure TTyGridGroups2Test.TestTheDefaultThemeTintsAGroupRow;
var
  G: TGroup2Grid;
  B: TBGRABitmap;
  rg, rd: TRect;
  pg, pd: TBGRAPixel;
begin
  G := NewRegionGrid;
  G.Controller := nil;
  G.DoubleBuffered := False;
  G.GroupByColumn(0);
  rg := G.RowRectAt(0);
  rd := G.RowRectAt(1);
  B := G.Render;
  try
    pg := B.GetPixel(rg.Right - 20, (rg.Top + rg.Bottom) div 2);
    pd := B.GetPixel(rd.Right - 20, (rd.Top + rd.Bottom) div 2);
  finally
    B.Free;
  end;
  AssertTrue('the group row is tinted',
    (pg.red <> pd.red) or (pg.green <> pd.green) or (pg.blue <> pd.blue));
end;

{ Red if the heading row still paints its subtotals under their columns while its footer row
  carries them (the painting not asking GroupRowShowsSubtotals). Paint test, DoubleBuffered
  set explicitly. }
procedure TTyGridGroups2Test.TestAnExpandedHeadingDrawsNoSubtotal;
var
  G: TGroup2Grid;
  B: TBGRABitmap;
  r: TRect;
  ink: Integer;

  function InkUnderColumn1: Integer;
  var
    x, y: Integer;
    px: TBGRAPixel;
  begin
    Result := 0;
    B := G.Render;
    try
      for y := r.Top + 2 to r.Bottom - 3 do
        for x := G.ColLeft(1) + 2 to G.ColLeft(1) + G.ColWidth(1) - 2 do
        begin
          px := B.GetPixel(x, y);
          if px.red + px.green + px.blue < 400 then Inc(Result);
        end;
    finally
      B.Free;
    end;
  end;

begin
  G := NewRegionGrid;
  G.DoubleBuffered := False;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  r := G.RowRectAt(0);                     { A's heading, expanded: its footer has the sum }
  ink := InkUnderColumn1;
  AssertEquals('expanded: nothing under column 1 on the heading', 0, ink);
  AssertTrue('expanded: no vertical line crosses the heading anywhere',
    G.HeadingGap(0).Y >= G.ColLeft(3) + G.ColWidth(3));
  G.CollapseGroup(0);
  r := G.RowRectAt(0);
  ink := InkUnderColumn1;
  AssertTrue('collapsed: the sum is on the heading', ink > 0);
  AssertTrue('collapsed: the lines stop only under the caption',
    G.HeadingGap(0).Y < G.ColLeft(1));
end;

procedure TTyGridGroups2Test.HookTwoLevels(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  ALevel := ARow mod 2;
end;

{ ==== #351: layouts carry the grouping ==== }

{ Red if the layout leaves the grouped columns, their levels or directions, or the collapsed
  groups out, or still writes the /1 tag. }
procedure TTyGridGroups2Test.TestALayoutCarriesTheGrouping;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewTwoLevelGrid;
  Col(G, 0).GroupIndex := 0;
  Col(G, 2).GroupIndex := 3;
  Col(G, 0).GroupDirection := sdDescending;
  G.CollapseGroup(G.GroupCount - 1);       { E/Y: the last group, N first when descending }
  s := G.SaveLayoutToString;
  AssertEquals('the new tag', 1, Pos('TYGRIDLAYOUT/2|', s));
  H := NewTwoLevelGrid;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('the same columns at the same levels', '0 2 ', GroupCols(H));
  AssertEquals('the level itself', 3, Col(H, 2).GroupIndex);
  AssertTrue('the direction', Col(H, 0).GroupDirection = sdDescending);
  AssertEquals('the same groups collapsed', Shown(G), Shown(H));
end;

{ Red if a key holding |, , or : (or a quote) breaks the collapsed list. }
procedure TTyGridGroups2Test.TestCollapsedKeysWithSeparatorsSurvive;
const
  K: array[0..4] of string = ('a|b', 'c,d', 'e:f', 'g"h', 'i%2Cj');
var
  G, H: TGroup2Grid;
  i: Integer;
  s: string;
begin
  G := NewGrid;
  G.RowCount := 5;
  for i := 0 to 4 do G.Cells[0, i] := K[i];
  G.GroupByColumn(0);
  G.CollapseAllGroups;
  G.ExpandGroup(4);                        { i%2Cj stays open }
  s := G.SaveLayoutToString;
  H := NewGrid;
  H.RowCount := 5;
  for i := 0 to 4 do H.Cells[0, i] := K[i];
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('each group as it was', Shown(G), Shown(H));
  AssertEquals('all five keys are groups', 5, H.GroupCount);
end;

{ Red if a layout saved under /1 no longer loads, or if loading it touches the grouping. }
procedure TTyGridGroups2Test.TestAVersionOneLayoutStillLoads;
var
  G: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(1);
  s := G.SaveLayoutToString;
  s := 'TYGRIDLAYOUT/1' + Copy(s, Pos('|', s), Pos('|groups=', s) - Pos('|', s));
  Col(G, 1).Width := 33;
  AssertTrue('a /1 string loads', G.LoadLayoutFromString(s));
  AssertEquals('its widths apply', 80, Col(G, 1).Width);
  AssertEquals('the grouping is untouched', '0:A #0 #2 #4 0:B ', Shown(G));
end;

{ Red if a /2 string for another number of columns is applied (in part). }
procedure TTyGridGroups2Test.TestAVersionTwoLayoutForOtherColumnsIsRefused;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.GroupByColumn(1);
  s := G.SaveLayoutToString;
  H := NewRegionGrid;
  H.Header.Columns.Add;
  H.GroupByColumn(0);
  AssertFalse('refused', H.LoadLayoutFromString(s));
  AssertEquals('grouping untouched', '0 ', GroupCols(H));
  AssertFalse('a grouped column out of range is refused too',
    G.LoadLayoutFromString(StringReplace(s, '|groups=1:', '|groups=9:', [])));
  AssertEquals('and G is as it was', '1 ', GroupCols(G));
end;

{ Red if loading a layout changes a tree node's collapsed state. }
procedure TTyGridGroups2Test.TestALayoutLeavesTheTreeAlone;
var
  G: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.TreeColumn := 1;
  G.OnGetNodeLevel := @HookTwoLevels;
  G.CollapseNode(0);
  s := G.SaveLayoutToString;
  G.ExpandNode(0);
  G.CollapseNode(2);
  AssertTrue('loads', G.LoadLayoutFromString(s));
  AssertFalse('node 0 as the user left it', G.NodeCollapsed(0));
  AssertTrue('node 2 as the user left it', G.NodeCollapsed(2));
end;

{ Red if SaveToStream's state leaves the grouping behind. }
procedure TTyGridGroups2Test.TestTheStateStreamCarriesTheGrouping;
var
  G, H: TGroup2Grid;
  MS: TMemoryStream;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  Col(G, 0).GroupDirection := sdDescending;
  G.CollapseGroup(0);
  MS := TMemoryStream.Create;
  try
    G.SaveToStream(MS);
    MS.Position := 0;
    H := NewGrid;
    H.LoadFromStream(MS);
    AssertEquals('grouped and collapsed the same', Shown(G), Shown(H));
  finally
    MS.Free;
  end;
end;


{ Red if the layout keeps only the collapsed groups the grid shows now: one filtered out comes
  back expanded. }
procedure TTyGridGroups2Test.TestACollapsedGroupFilteredOutIsSaved;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(1);                      { B }
  G.SetColumnFilter(0, 'A');               { B is not there now }
  s := G.SaveLayoutToString;
  H := NewRegionGrid;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('B comes up collapsed', '0:A #0 #2 #4 0:B ', Shown(H));
end;

{ ==== #352: groups that start collapsed ==== }

{ Rows over three levels: (E X p) (E X q) (E Y p) (N X p) in columns 0, 2, 3. }
procedure FillThreeLevels(G: TTyStringGrid);
const
  K0: array[0..3] of string = ('E', 'E', 'E', 'N');
  K2: array[0..3] of string = ('X', 'X', 'Y', 'X');
  K3: array[0..3] of string = ('p', 'q', 'p', 'p');
var
  i: Integer;
begin
  G.RowCount := 4;
  for i := 0 to 3 do
  begin
    G.Cells[0, i] := K0[i];
    G.Cells[1, i] := IntToStr(i);
    G.Cells[2, i] := K2[i];
    G.Cells[3, i] := K3[i];
  end;
end;

function TTyGridGroups2Test.NewThreeLevelGrid: TGroup2Grid;
begin
  Result := NewGrid;
  FillThreeLevels(Result);
end;

{ Red if GroupsExpandedLevels does not decide which levels start collapsed (N = -1, 0, 1, 2). }
procedure TTyGridGroups2Test.TestGroupsExpandedLevelsDecidesTheStart;
var
  G: TGroup2Grid;
begin
  G := NewThreeLevelGrid;
  AssertEquals('-1 by default', -1, G.GroupsExpandedLevels);
  G.GroupByColumns([0, 2, 3]);
  AssertEquals('-1: everything open',
    '0:E 1:X 2:p #0 2:q #1 1:Y 2:p #2 0:N 1:X 2:p #3 ', Shown(G));
  G.GroupsExpandedLevels := 0;
  AssertEquals('0: everything collapsed', '0:E 0:N ', Shown(G));
  G.GroupsExpandedLevels := 1;
  AssertEquals('1: the outer level open', '0:E 1:X 1:Y 0:N 1:X ', Shown(G));
  G.GroupsExpandedLevels := 2;
  AssertEquals('2: two levels open', '0:E 1:X 2:p 2:q 1:Y 2:p 0:N 1:X 2:p ', Shown(G));
  G.UngroupRows;
  G.GroupByColumns([0, 2]);
  AssertEquals('applies when grouping is set', '0:E 1:X #0 #1 1:Y #2 0:N 1:X #3 ', Shown(G));
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([2, 0]);
  AssertEquals('and when it changes', '0:X 1:E 1:N 0:Y 1:E ', Shown(G));
end;

{ Red if a group first seen after the grouping was set (a new key) ignores the rule. }
procedure TTyGridGroups2Test.TestANewGroupFollowsTheRule;
var
  G: TGroup2Grid;
begin
  G := NewThreeLevelGrid;
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([0, 2]);
  G.RowCount := 5;
  G.Cells[0, 4] := 'S';
  G.Cells[2, 4] := 'Z';
  G.Reorder;
  AssertEquals('S open, S/Z collapsed', '0:E 1:X 1:Y 0:N 1:X 0:S 1:Z ', Shown(G));
end;

{ Red if a rebuild puts back the rule over the user's own toggles. }
procedure TTyGridGroups2Test.TestTheUsersTogglesOutliveARebuild;
var
  G: TGroup2Grid;
begin
  G := NewThreeLevelGrid;
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([0, 2]);
  G.ExpandGroup(1);                        { E/X }
  G.CollapseGroup(3);                      { N }
  G.SortByColumn(1, sdDescending);
  AssertEquals('E/X open, N shut after a sort', '0:E 1:X #1 #0 1:Y 0:N ', Shown(G));
  G.Reorder;
  AssertEquals('and after a rebuild', '0:E 1:X #1 #0 1:Y 0:N ', Shown(G));
  G.ExpandAllGroups;
  AssertEquals('ExpandAllGroups as before', '0:E 1:X #1 #0 1:Y #2 0:N 1:X #3 ', Shown(G));
  G.GroupsExpandedLevels := 2;
  G.GroupsExpandedLevels := 1;
  AssertEquals('setting it again applies the rule afresh', '0:E 1:X 1:Y 0:N 1:X ', Shown(G));
  G.ExpandGroup(1);                        { E/X }
  G.GroupByColumns([0, 2]);
  AssertEquals('grouping again starts the groups afresh', '0:E 1:X 1:Y 0:N 1:X ', Shown(G));
  { the footer band totals every row, the ones in groups the rule collapsed too }
  G.SetColumnAggregate(1, gagSum);
  AssertEquals('0+1+2+3', 6.0, G.AggregateValue(1), 0.001);
  G.CollapseGroup(0);                      { E, a level the rule leaves open }
  AssertTrue('E collapsed', G.GroupInfo(0).Collapsed);
  G.GroupsExpandedLevels := 2;
  AssertFalse('setting the levels opens it again', G.GroupInfo(0).Collapsed);
end;

{ Red if GroupsExpandedLevels is not published, is written at its default, or is not applied
  when the form loads. }
procedure TTyGridGroups2Test.TestGroupsExpandedLevelsLoadsFromTheForm;
const
  Form =
    'object Group2Host5: TGroup2HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    GroupsExpandedLevels = 0'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end>'#10 +
    '    RowCount = 3'#10 +
    '  end'#10 +
    'end'#10;
var
  Dst: TGroup2HostForm;
  Txt: TStringStream;
  MS: TMemoryStream;
  G: TGroup2Grid;
begin
  Dst := TGroup2HostForm.CreateNew(nil);
  Txt := TStringStream.Create(Form);
  MS := TMemoryStream.Create;
  try
    ObjectTextToBinary(Txt, MS);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    G := Dst.FindComponent('Grid') as TGroup2Grid;
    AssertEquals('read', 0, G.GroupsExpandedLevels);
    G.Cells[0, 0] := 'a'; G.Cells[0, 1] := 'b'; G.Cells[0, 2] := 'a';
    G.Reorder;
    AssertEquals('every group starts collapsed', '0:a 0:b ', Shown(G));
  finally
    MS.Free;
    Txt.Free;
    Dst.Free;
  end;
end;

{ Red if a layout loaded under GroupsExpandedLevels lets the rule collapse the groups the layout
  had open. }
procedure TTyGridGroups2Test.TestALayoutUnderTheRuleKeepsItsOpenGroups;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewThreeLevelGrid;
  G.GroupByColumns([0, 2]);
  G.CollapseGroup(3);                      { N }
  s := G.SaveLayoutToString;
  H := NewThreeLevelGrid;
  H.GroupsExpandedLevels := 1;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('the layout''s states, not the rule''s', Shown(G), Shown(H));
end;

{ ==== #345: the grouping panel and the header menu ==== }

{ The two-level grid with its header shown and the panel on, grouped by columns 0 and 2. }
function PanelGrid(AGrid: TGroup2Grid): TGroup2Grid;
begin
  Result := AGrid;
  Result.Header.Options := Result.Header.Options + [hoVisible, hoDrag];
  Result.ShowGroupPanel := True;
end;

{ Red if ShowGroupPanel or Groupable is not published, or is written at its default. }
procedure TTyGridGroups2Test.TestShowGroupPanelAndGroupableStream;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group2Host7';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    Src.Grid.Header.Columns.Add;
    AssertFalse('the panel is off by default', Src.Grid.ShowGroupPanel);
    AssertTrue('a column is groupable by default', Col(Src.Grid, 0).Groupable);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('ShowGroupPanel at its default is not written', 0, Pos('ShowGroupPanel', Txt.DataString));
    AssertEquals('Groupable at its default is not written', 0, Pos('Groupable', Txt.DataString));
    Src.Grid.ShowGroupPanel := True;
    Col(Src.Grid, 0).Groupable := False;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('the panel read back', (Dst.FindComponent('Grid') as TTyStringGrid).ShowGroupPanel);
    AssertFalse('Groupable read back', Col(Dst.FindComponent('Grid') as TTyStringGrid, 0).Groupable);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if the panel's height is left out of the frozen band (the rows and the header slide up
  under it), or if a press in it is taken for the header. }
procedure TTyGridGroups2Test.TestThePanelIsInTheFrozenBand;
var
  G: TGroup2Grid;
  before: Integer;
begin
  G := NewTwoLevelGrid;
  G.Header.Options := G.Header.Options + [hoVisible];
  before := G.FrozenH;
  G.ShowGroupPanel := True;
  AssertEquals('36 px at 96 PPI', G.Scale(36), G.PanelH);
  AssertEquals('the frozen band grows by it', before + G.PanelH, G.FrozenH);
  AssertEquals('the panel is no header', Ord(ghpNowhere), Ord(G.HitAt(10, G.PanelH div 2).Part));
  AssertEquals('the header starts below it', Ord(ghpHeader), Ord(G.HitAt(10, G.PanelH + 3).Part));
  AssertEquals('the first row is below the header', 0, G.DisplayRow(0));
  AssertTrue('and drawn below the frozen band', G.RowRectAt(0).Top >= G.FrozenH);
  { a fixed row sits under the header, the panel above both }
  G.ShowGroupPanel := False;
  G.FixedRows := 1;
  before := G.RowRectAt(0).Top;
  G.ShowGroupPanel := True;
  AssertEquals('the fixed row moves down by the panel', before + G.PanelH, G.RowRectAt(0).Top);
end;

{ Red if the chips are not laid out from the reading start in level order, if hit and paint
  read different rectangles, or if RTL does not mirror them. }
procedure TTyGridGroups2Test.TestChipGeometryLeftToRightAndMirrored;
var
  G: TGroup2Grid;
  r0, r1: TRect;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumns([0, 2]);
  r0 := G.ChipRect(0);
  r1 := G.ChipRect(1);
  AssertEquals('chip 0 starts at the reading start', G.Scale(8), r0.Left);
  AssertTrue('chip 1 after it', r1.Left > r0.Right);
  AssertEquals('inside the panel', G.Scale(6), r0.Top);
  AssertEquals('as tall as the panel less its margins', G.PanelH - G.Scale(6), r0.Bottom);
  AssertEquals('hit: chip 0', 0, G.ChipAt((r0.Left + r0.Right) div 2, (r0.Top + r0.Bottom) div 2));
  AssertEquals('hit: chip 1', 1, G.ChipAt((r1.Left + r1.Right) div 2, (r1.Top + r1.Bottom) div 2));
  AssertEquals('between them: none', -1, G.ChipAt(r0.Right + 1, (r0.Top + r0.Bottom) div 2));
  G.BiDiMode := bdRightToLeft;
  r0 := G.ChipRect(0);
  r1 := G.ChipRect(1);
  AssertTrue('RTL: chip 0 at the right', r0.Right > G.ClientWidth - G.Scale(20));
  AssertTrue('RTL: chip 1 to its left', r1.Right < r0.Left);
  AssertEquals('RTL hit: chip 1', 1, G.ChipAt((r1.Left + r1.Right) div 2, (r1.Top + r1.Bottom) div 2));
end;

{ Red if the panel or its chips are not scaled to the PPI. }
procedure TTyGridGroups2Test.TestChipGeometryAt168Ppi;
var
  G: TGroup2Grid;
  r0: TRect;
  i: Integer;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.Font.PixelsPerInch := 168;
  G.GroupByColumns([0, 2]);
  AssertEquals('63 px at 168 PPI', 63, G.PanelH);
  r0 := G.ChipRect(0);
  AssertEquals('scaled start', G.Scale(8), r0.Left);
  AssertEquals('scaled margin', G.Scale(6), r0.Top);
  AssertEquals('hit at 168', 0, G.ChipAt(r0.Left + 2, r0.Top + 2));
  G.BiDiMode := bdRightToLeft;
  r0 := G.ChipRect(0);
  AssertEquals('RTL 168: the drop before chip 0 lands at 0', 0, G.DropIndexAt(r0.Right - 2));
  AssertEquals('RTL 168: past it, 1', 1, G.DropIndexAt(r0.Left + 2));
  { review focus 4: where the marker is drawn is where the drop lands }
  for i := 0 to 2 do
    AssertEquals('RTL 168: a drop at marker ' + IntToStr(i), i, G.DropIndexAt(G.MarkerX(i)));
end;

{ Red if the drop index does not follow the middle of the chips in reading order, or the
  marker is drawn elsewhere than between the chips the drop lands between. }
procedure TTyGridGroups2Test.TestTheDropLandsWhereTheMarkerIs;
var
  G: TGroup2Grid;
  r0, r1: TRect;
  i, x: Integer;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumns([0, 2]);
  r0 := G.ChipRect(0);
  r1 := G.ChipRect(1);
  AssertEquals('before chip 0''s middle: 0', 0, G.DropIndexAt(r0.Left + 2));
  AssertEquals('past it: 1', 1, G.DropIndexAt(r0.Right - 2));
  AssertEquals('past chip 1''s middle: 2', 2, G.DropIndexAt(r1.Right - 2));
  AssertEquals('far along: 2', 2, G.DropIndexAt(G.ClientWidth - 5));
  AssertTrue('marker 0 before chip 0', G.MarkerX(0) <= r0.Left);
  AssertTrue('marker 1 between the chips', (G.MarkerX(1) >= r0.Right) and (G.MarkerX(1) <= r1.Left));
  AssertTrue('marker 2 after chip 1', G.MarkerX(2) >= r1.Right);
  { each marker is where a drop at it lands }
  for i := 0 to 2 do
    AssertEquals('a drop at marker ' + IntToStr(i), i, G.DropIndexAt(G.MarkerX(i)));
  G.BiDiMode := bdRightToLeft;
  for i := 0 to 2 do
  begin
    x := G.MarkerX(i);
    AssertEquals('RTL: a drop at marker ' + IntToStr(i), i, G.DropIndexAt(x));
  end;
  AssertTrue('RTL: marker 0 right of chip 0', G.MarkerX(0) >= G.ChipRect(0).Right);
end;

{ Red if a header dragged into the panel does not group by its column at the marker, or if
  the drag reorders the columns meanwhile, or sorts when let go. }
procedure TTyGridGroups2Test.TestDraggingAHeaderIntoThePanelGroupsThere;
var
  G: TGroup2Grid;
  r0: TRect;
  hy: Integer;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumn(2);
  r0 := G.ChipRect(0);
  hy := G.PanelH + 4;                      { in the header band }
  G.PressMouseWithoutRelease(G.ColLeft(1) + 20, hy);
  G.MoveMouseTo(G.ColLeft(1) + 30, hy);
  G.MoveMouseTo(r0.Left + 1, G.PanelH div 2);
  AssertEquals('the marker before chip 0', 0, G.PanelDropIndex);
  AssertEquals('no column moved', 1, G.Header.Columns.Items[1].Position);
  G.ReleaseMouse(r0.Left + 1, G.PanelH div 2);
  AssertEquals('column 1 outermost, column 2 inside', '1 2 ', GroupCols(G));
  AssertEquals('no marker after the drop', -1, G.PanelDropIndex);
  AssertEquals('not sorted by the drag', -1, G.SortColumn);
  { a header let go below the panel groups nothing }
  G.PressMouseWithoutRelease(G.ColLeft(0) + 20, hy);
  G.MoveMouseTo(G.ColLeft(0) + 20, G.PanelH div 2);
  G.MoveMouseTo(G.ColLeft(0) + 20, hy);    { back onto the very header it left }
  G.ReleaseMouse(G.ColLeft(0) + 20, hy);
  AssertEquals('dragged back out: nothing changes', '1 2 ', GroupCols(G));
  AssertEquals('and the drag was no click: not sorted', -1, G.SortColumn);
end;

{ Red if a chip dragged along the band does not move to the level where it is dropped. }
procedure TTyGridGroups2Test.TestAChipDraggedAlongTheBandReLevels;
var
  G: TGroup2Grid;
  r0, r1: TRect;
  y: Integer;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumns([0, 2]);
  r0 := G.ChipRect(0);
  r1 := G.ChipRect(1);
  y := G.PanelH div 2;
  G.PressMouseWithoutRelease((r1.Left + r1.Right) div 2, y);
  G.MoveMouseTo(r0.Left + 2, y);
  AssertEquals('the marker before chip 0', 0, G.PanelDropIndex);
  G.ReleaseMouse(r0.Left + 2, y);
  AssertEquals('column 2 is outermost now', '2 0 ', GroupCols(G));
  { three levels: the outermost dragged between the other two }
  G := PanelGrid(NewThreeLevelGrid);
  G.GroupByColumns([0, 2, 3]);
  r0 := G.ChipRect(0);
  r1 := G.ChipRect(2);
  G.PressMouseWithoutRelease(r0.Left + 4, y);
  G.MoveMouseTo(r1.Left + 2, y);
  AssertEquals('the marker before chip 2', 2, G.PanelDropIndex);
  G.ReleaseMouse(r1.Left + 2, y);
  AssertEquals('column 0 in the middle', '2 0 3 ', GroupCols(G));
end;

{ Red if a chip dropped outside the panel stays grouped. }
procedure TTyGridGroups2Test.TestAChipDraggedOutUngroups;
var
  G: TGroup2Grid;
  r0: TRect;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumns([0, 2]);
  r0 := G.ChipRect(0);
  G.PressMouseWithoutRelease(r0.Left + 4, G.PanelH div 2);
  G.MoveMouseTo(r0.Left + 4, G.PanelH + 80);
  AssertEquals('no marker outside the band', -1, G.PanelDropIndex);
  G.ReleaseMouse(r0.Left + 4, G.PanelH + 80);
  AssertEquals('only column 2 left', '2 ', GroupCols(G));
end;

{ Red if a click on a chip does not flip its column's GroupDirection, or changes the levels. }
procedure TTyGridGroups2Test.TestAClickOnAChipFlipsItsDirection;
var
  G: TGroup2Grid;
  r1: TRect;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumns([0, 2]);
  r1 := G.ChipRect(1);
  G.ClickAt(r1.Left + 4, G.PanelH div 2);
  AssertTrue('column 2 descending', Col(G, 2).GroupDirection = sdDescending);
  AssertTrue('column 0 as it was', Col(G, 0).GroupDirection = sdAscending);
  AssertEquals('the same levels', '0 2 ', GroupCols(G));
  G.ClickAt(r1.Left + 4, G.PanelH div 2);
  AssertTrue('and back', Col(G, 2).GroupDirection = sdAscending);
end;

{ Red if a column with Groupable False can still be dropped into the panel or offers "Group
  by this column", or if code can no longer group by it. }
procedure TTyGridGroups2Test.TestANonGroupableColumnIsRefused;
var
  G: TGroup2Grid;
  hy, i: Integer;
  m: TPopupMenu;
begin
  G := PanelGrid(NewTwoLevelGrid);
  Col(G, 1).Groupable := False;
  hy := G.PanelH + 4;
  G.PressMouseWithoutRelease(G.ColLeft(1) + 20, hy);
  G.MoveMouseTo(G.ColLeft(1) + 20, G.PanelH div 2);
  AssertEquals('no marker for it', -1, G.PanelDropIndex);
  G.ReleaseMouse(G.ColLeft(1) + 20, G.PanelH div 2);
  AssertEquals('not grouped', '', GroupCols(G));
  m := G.MenuFor(1);
  for i := 0 to m.Items.Count - 1 do
    AssertFalse('no "Group by" item', m.Items[i].Caption = rsGridMenuGroupBy);
  G.GroupByColumn(1);
  AssertEquals('code may still group by it', '1 ', GroupCols(G));
end;

{ Red if the header menu lacks an item, offers one that does nothing here, or an item does
  something else than it says. }
procedure TTyGridGroups2Test.TestTheHeaderMenu;
var
  G: TGroup2Grid;
  m: TPopupMenu;

  function Item(const ACaption: string): TMenuItem;
  var
    i: Integer;
  begin
    Result := nil;
    for i := 0 to m.Items.Count - 1 do
      if m.Items[i].Caption = ACaption then Exit(m.Items[i]);
  end;

begin
  G := PanelGrid(NewTwoLevelGrid);
  m := G.MenuFor(0);
  AssertEquals('four items', 4, m.Items.Count);
  AssertNotNull('Group by this column', Item(rsGridMenuGroupBy));
  AssertFalse('Ungroup: nothing to ungroup', Item(rsGridMenuUngroup).Enabled);
  AssertFalse('Expand all: no groups', Item(rsGridMenuExpandAll).Enabled);
  Item(rsGridMenuGroupBy).Click;
  AssertEquals('grouped by column 0', '0 ', GroupCols(G));
  m := G.MenuFor(2);
  Item(rsGridMenuGroupBy).Click;
  AssertEquals('column 2 goes inside', '0 2 ', GroupCols(G));
  m := G.MenuFor(0);
  AssertNull('no "Group by" on a grouped column', Item(rsGridMenuGroupBy));
  AssertTrue('Collapse all enabled', Item(rsGridMenuCollapseAll).Enabled);
  Item(rsGridMenuCollapseAll).Click;
  AssertEquals('all collapsed', '0:E 0:N ', Shown(G));
  m := G.MenuFor(0);
  Item(rsGridMenuExpandAll).Click;
  AssertEquals('all expanded', '0:E 1:X #0 #3 1:Y #1 0:N 1:X #2 ', Shown(G));
  m := G.MenuFor(0);
  Item(rsGridMenuUngroup).Click;
  AssertEquals('column 0 ungrouped', '2 ', GroupCols(G));
end;

{ Red if the band or a chip is not painted from TyGridGroupPanel / TyGridGroupChip. Paint test,
  DoubleBuffered set explicitly. }
procedure TTyGridGroups2Test.TestThePanelIsPaintedFromItsKeys;
var
  G: TGroup2Grid;
  B: TBGRABitmap;
  r0: TRect;
  px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridGroupPanel { background: #00FF00; color: #000000; }' +
    'TyGridGroupChip { background: #0000FF; color: #FFFFFF; }');
  G := PanelGrid(NewTwoLevelGrid);
  G.DoubleBuffered := False;
  G.GroupByColumns([0, 2]);
  r0 := G.ChipRect(0);
  B := G.Render;
  try
    px := B.GetPixel(G.ClientWidth - 4, 3);
    AssertTrue('the band is TyGridGroupPanel''s', (px.green = 255) and (px.red = 0) and (px.blue = 0));
    px := B.GetPixel(r0.Left + 2, r0.Bottom - 3);
    AssertTrue('a chip is TyGridGroupChip''s', (px.blue = 255) and (px.red = 0) and (px.green = 0));
  finally
    B.Free;
  end;
end;

{ ==== review focus ==== }

{ Review focus 1. Red if a form saved with GroupIndex on two columns and HideGroupedColumns on,
  then a column move and a layout round trip, loses a level or writes a hidden column's
  Visible. }
procedure TTyGridGroups2Test.TestFormGroupingHiddenColumnsAndALayoutRoundTrip;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  G: TTyStringGrid;
  H: TGroup2Grid;
  s: string;
  i: Integer;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  try
    Src.Name := 'Group2Host8';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    for i := 0 to 3 do Src.Grid.Header.Columns.Add;
    Col(Src.Grid, 0).GroupIndex := 1;
    Col(Src.Grid, 2).GroupIndex := 0;
    Src.Grid.HideGroupedColumns := True;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    G := Dst.FindComponent('Grid') as TTyStringGrid;
    AssertEquals('loaded grouped', '2 0 ', GroupCols(G));
    AssertTrue('both hidden', G.IsHiddenColumn(0) and G.IsHiddenColumn(2));
    AssertTrue('their Visible kept', Col(G, 0).Visible and Col(G, 2).Visible);
    G.MoveColumn(3, 1);
    s := G.SaveLayoutToString;
    H := NewGrid;
    H.HideGroupedColumns := True;
    AssertTrue('loads', H.LoadLayoutFromString(s));
    AssertEquals('the same columns at the same levels', '2 0 ', GroupCols(H));
    AssertTrue('still hidden', H.IsHiddenColumn(0) and H.IsHiddenColumn(2));
    AssertTrue('their Visible kept', Col(H, 0).Visible and Col(H, 2).Visible);
    AssertEquals('the move kept', G.Header.Columns.Items[3].Position,
      H.Header.Columns.Items[3].Position);
  finally
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Review focus 5. Red if, with footer rows by default, a footer or a group row is counted,
  selected, numbered or exported as a data row (frozen rows, zebra, row numbers, row
  selection). }
procedure TTyGridGroups2Test.TestDefaultFootersAreNoDataRows;
var
  G: TGroup2Grid;
  p, gi, numbered: Integer;
  sl: TStringList;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.FixedRows := 1;
  G.AlternateRows := True;
  G.ShowIndicator := True;
  G.SelectionMode := gsmRow;
  G.GroupByColumn(0);
  AssertTrue('footer rows by default', Pos('F', Shown(G)) > 0);
  G.SelectAll;
  AssertEquals('select all: 5 rows x 4 columns', 20, G.SelectedCellCount);
  numbered := 0;
  for p := 0 to G.DisplayRowCount - 1 do
    if (G.RowKindAt(p, gi) = grkGroupFooter) and G.ShowsNumber(p) then Inc(numbered);
  AssertEquals('no footer is numbered', 0, numbered);
  sl := TStringList.Create;
  try
    sl.Text := G.SaveToCSVText(',');
    while (sl.Count > 0) and (sl[sl.Count - 1] = '') do sl.Delete(sl.Count - 1);
    AssertEquals('CSV: a header and 5 rows', 6, sl.Count);
  finally
    sl.Free;
  end;
end;

{ ==== review fixes: data filled after a form grouped the rows ==== }

function TTyGridGroups2Test.LoadFormGrid(const AForm: string): TGroup2Grid;
var
  Dst: TGroup2HostForm;
  Txt: TStringStream;
  MS: TMemoryStream;
begin
  Dst := TGroup2HostForm.CreateNew(FForm);
  Txt := TStringStream.Create(AForm);
  MS := TMemoryStream.Create;
  try
    ObjectTextToBinary(Txt, MS);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    Result := Dst.FindComponent('Grid') as TGroup2Grid;
  finally
    MS.Free;
    Txt.Free;
  end;
end;

const
  { column 0 grouped in the form file; no rows }
  GroupedForm =
    'object Group2HostFill: TGroup2HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end>'#10 +
    '  end'#10 +
    'end'#10;

{ Red if a write to a grouped column leaves the order as it was (StoreCell invalidates it for the
  tree's key columns only): the rows stay in the one blank group they had while empty. }
procedure TTyGridGroups2Test.TestDataFilledAfterTheFormLoadsIsGrouped;
var
  G: TGroup2Grid;
begin
  G := LoadFormGrid(GroupedForm);
  G.RowCount := 3;
  AssertEquals('built while the cells are empty: one blank group', 1, G.GroupCount);
  G.Cells[0, 0] := 'a';
  G.Cells[0, 1] := 'b';
  G.Cells[0, 2] := 'a';
  AssertEquals('grouped by what was written', '0:a #0 #2 0:b #1 ', Shown(G));
  G.Cells[0, 1] := 'a';
  AssertEquals('a value written over moves the row', '0:a #0 #1 #2 ', Shown(G));
  { red if every write rebuilds the order: a sorted column's edit would move its row }
  G.Cells[1, 0] := '1';
  G.Cells[1, 1] := '2';
  G.Cells[1, 2] := '3';
  G.SortByColumn(1, sdAscending);
  G.Cells[1, 0] := '9';
  AssertEquals('a write to a column the rows are not grouped by leaves them where they are',
    '0:a #0 #1 #2 ', Shown(G));
end;

{ Red as above, for rows added one at a time (InsertRow asks for the order each time). }
procedure TTyGridGroups2Test.TestRowsInsertedAndFilledAfterTheFormLoadAreGrouped;
const
  K: array[0..3] of string = ('b', 'a', 'b', 'c');
var
  G: TGroup2Grid;
  i: Integer;
begin
  G := LoadFormGrid(GroupedForm);
  G.RowCount := 0;
  for i := 0 to 3 do
  begin
    G.InsertRow(i);
    AssertTrue('the order is asked for after each row', G.GroupCount > 0);
    G.Cells[0, i] := K[i];
  end;
  AssertEquals('every row in its group', '0:a #1 0:b #0 #2 0:c #3 ', Shown(G));
end;

{ Red as above, under GroupsExpandedLevels = 0: the groups that come with the data start
  collapsed, as the rule says (one blank group, collapsed, without the fix). }
procedure TTyGridGroups2Test.TestGroupsThatComeWithTheDataFollowTheRule;
const
  Form =
    'object Group2HostRule: TGroup2HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    GroupsExpandedLevels = 0'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end>'#10 +
    '  end'#10 +
    'end'#10;
var
  G: TGroup2Grid;
begin
  G := LoadFormGrid(Form);
  G.RowCount := 3;
  AssertEquals('one blank group while empty', '0: ', Shown(G));
  G.Cells[0, 0] := 'a';
  G.Cells[0, 1] := 'b';
  G.Cells[0, 2] := 'a';
  AssertEquals('two groups, both collapsed', '0:a 0:b ', Shown(G));
  G.ExpandGroup(1);
  AssertEquals('b opened', '0:a 0:b #1 ', Shown(G));
  G.Cells[0, 0] := 'b';
  AssertEquals('a row written into it is shown there', '0:a 0:b #0 #1 ', Shown(G));
end;

{ Red if the user's edit of a grouped cell leaves the row where it was until a rebuild, or if
  the cursor is left on a row hidden in a collapsed group (the commit does not reveal it). }
procedure TTyGridGroups2Test.TestAnEditMovesTheRowToItsGroupAndTheCursorWithIt;
var
  G: TGroup2Grid;
  max0: Integer;
begin
  G := NewRegionGrid;                      { A #0 #2 #4 B #1 #3 }
  G.GroupByColumn(0);
  G.CollapseGroup(1);                      { B }
  G.Col := 0;
  G.Row := 0;
  AssertTrue('editing', G.BeginEdit);
  G.TypeInEditor('B');
  G.EndEdit(True);
  AssertEquals('the row is in B, which is opened for it', '0:A #2 #4 0:B #0 #1 #3 ', Shown(G));
  AssertEquals('the cursor stays on the row', 0, G.Row);
  AssertEquals('on no group row', -1, G.FocusedGroup);
  { Tab commits and moves along the same row: the row must still be shown }
  G.CollapseGroup(1);                      { B again }
  G.Col := 0;
  G.Row := 2;
  AssertTrue('editing', G.BeginEdit);
  G.TypeInEditor('B');
  G.KeyWith(VK_TAB, []);
  AssertEquals('Tab: the row went to B, opened', '0:A #4 0:B #0 #1 #2 #3 ', Shown(G));
  AssertEquals('Tab: on the row', 2, G.Row);
  AssertEquals('Tab: the next column', 1, G.Col);
  AssertTrue('Tab: shown', G.DataPos(2) >= 0);
  { a new group: one more row to scroll over (red if the commit leaves the bars as they were) }
  G.Height := 80;
  AssertTrue('setup: a vertical bar', (G.VScrollBar <> nil) and G.VScrollBar.Visible);
  max0 := G.VScrollBar.Max;
  G.Col := 0;
  G.Row := 3;
  AssertTrue('editing', G.BeginEdit);
  G.TypeInEditor('C');
  G.EndEdit(True);
  AssertEquals('a group of its own', '0:A #4 0:B #0 #1 #2 0:C #3 ', Shown(G));
  AssertTrue('the bar reaches the new row', G.VScrollBar.Max > max0);
end;

{ Red if HideGroupedColumns asks for a column's Index (a scan of the collection) each time a
  column is asked whether it is shown -- every column of every row painted: twice the columns
  take four times as long. }
procedure TTyGridGroups2Test.TestAKeptOutColumnIsAnsweredInConstantTime;
var
  t1, t2: QWord;

  function Measure(C: Integer): QWord;
  var
    G: TGroup2Grid;
    i, rep, block, shown: Integer;
    t: QWord;
  begin
    G := NewGrid;
    G.Header.Columns.BeginUpdate;
    try
      for i := 4 to C - 1 do G.Header.Columns.Add;
    finally
      G.Header.Columns.EndUpdate;
    end;
    G.HideGroupedColumns := True;
    G.GroupByColumns([1, C - 2]);
    Result := High(QWord);                 { the best of three: a busy machine slows one }
    for block := 1 to 3 do
    begin
      t := GetTickCount64;
      for rep := 1 to 100 do
      begin
        shown := 0;
        for i := 0 to C - 1 do
          if G.Header.Columns.Shown(G.Header.Columns.Items[i]) then Inc(shown);
      end;
      t := GetTickCount64 - t;
      if t < Result then Result := t;
    end;
    AssertEquals(Format('%d: two kept out', [C]), C - 2, shown);
    G.Free;
  end;

begin
  t1 := Measure(2000);
  t2 := Measure(4000);
  WriteLn(Format('[#344] kept-out columns: 2000 %d ms, 4000 %d ms', [t1, t2]));
  AssertTrue(Format('constant per column: %d ms against %d ms', [t2, t1]), t2 <= 3 * t1 + 60);
end;

{ ==== review fixes: layouts ==== }

{ Red if the layout leaves the open groups out where groups start collapsed (or the load does
  not keep them for groups that appear later): loaded before its rows, every group at a level
  the rule collapses comes up collapsed. }
procedure TTyGridGroups2Test.TestALayoutLoadedBeforeTheDataKeepsItsOpenGroups;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewThreeLevelGrid;
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([0, 2]);
  G.ExpandGroup(1);                        { E/X }
  G.CollapseGroup(3);                      { N }
  AssertEquals('setup', '0:E 1:X #0 #1 1:Y 0:N ', Shown(G));
  s := G.SaveLayoutToString;
  AssertTrue('the open groups are written', Pos('|opened=', s) > 0);
  H := NewGrid;
  H.RowCount := 0;
  H.GroupsExpandedLevels := 1;
  AssertTrue('loads with no rows', H.LoadLayoutFromString(s));
  FillThreeLevels(H);
  AssertEquals('the rows arrive: each group as the layout had it', Shown(G), Shown(H));
  { saved under the rule, read where every group starts open: the same groups }
  H := NewGrid;
  H.RowCount := 0;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  FillThreeLevels(H);
  AssertEquals('under -1 too', Shown(G), Shown(H));
  { saved where every group starts open: no list of open groups }
  G.GroupsExpandedLevels := -1;
  AssertEquals('no open list under -1', 0, Pos('|opened=', G.SaveLayoutToString));
end;

{ Red if an open group filtered out when the layout is saved is not written (it comes back
  collapsed under GroupsExpandedLevels). }
procedure TTyGridGroups2Test.TestAnOpenGroupFilteredOutComesBackOpen;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewThreeLevelGrid;
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([0, 2]);
  G.ExpandGroup(1);                        { E/X }
  G.SetColumnFilter(0, 'N');               { E and its groups are not there now }
  AssertEquals('only N', '0:N 1:X ', Shown(G));
  s := G.SaveLayoutToString;
  G.ClearFilters;
  AssertEquals('E/X is open', '0:E 1:X #0 #1 1:Y 0:N 1:X ', Shown(G));
  H := NewGrid;
  H.RowCount := 0;
  H.GroupsExpandedLevels := 1;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  FillThreeLevels(H);
  AssertEquals('E/X comes back open', Shown(G), Shown(H));
  { the same with the rows there when it loads }
  H := NewThreeLevelGrid;
  H.GroupsExpandedLevels := 1;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('E/X open there too', Shown(G), Shown(H));
end;

{ Red if a grid that has never been grouped writes TYGRIDLAYOUT/2 (a 3.x build refuses it,
  column widths and all) or anything but what edc8aff0 wrote. }
procedure TTyGridGroups2Test.TestALayoutOfAGridNeverGroupedIsVersionOne;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  AssertEquals('the 3.x string, byte for byte',
    'TYGRIDLAYOUT/1|cols=80:1:0,80:1:1,80:1:2,80:1:3|sort=|frozen=0,0,0,0',
    G.SaveLayoutToString);
  G.SortByColumn(1, sdDescending);
  Col(G, 2).Width := 50;
  s := G.SaveLayoutToString;
  AssertEquals('sorted, a width changed',
    'TYGRIDLAYOUT/1|cols=80:1:0,80:1:1,50:1:2,80:1:3|sort=1:1|frozen=0,0,0,0', s);
  H := NewRegionGrid;
  AssertTrue('it loads', H.LoadLayoutFromString(s));
  AssertEquals('its width', 50, Col(H, 2).Width);
  G.GroupsExpandedLevels := 0;
  AssertEquals('GroupsExpandedLevels alone groups nothing', 1,
    Pos('TYGRIDLAYOUT/1|', G.SaveLayoutToString));
  G.GroupByColumn(0);
  AssertEquals('grouped: /2', 1, Pos('TYGRIDLAYOUT/2|', G.SaveLayoutToString));
end;

{ Red if a grid the user has ungrouped writes /1 (which loads without touching the grouping): a
  form grouped at design time would come back grouped. }
procedure TTyGridGroups2Test.TestAnUngroupingIsSavedAndUngroups;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.UngroupRows;
  s := G.SaveLayoutToString;
  AssertEquals('/2', 1, Pos('TYGRIDLAYOUT/2|', s));
  AssertTrue('with no groups', Pos('|groups=|', s) > 0);
  H := NewRegionGrid;
  Col(H, 0).GroupIndex := 0;               { as a form would have it }
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('ungrouped', '', GroupCols(H));
end;

{ Red if saving a layout looks every remembered collapsed path up by a scan of the groups
  (GroupIndexOfPath without a hint): twice the groups take four times as long. }
procedure TTyGridGroups2Test.TestSavingManyCollapsedGroupsIsNearLinear;
var
  t1, t2: QWord;

  function Measure(N: Integer): QWord;
  var
    G: TGroup2Grid;
    k, rep: Integer;
    s, shut: string;
    t: QWord;
  begin
    G := NewGrid;
    G.UndoLimit := 0;
    G.RowCount := N;
    for k := 0 to N - 1 do
    begin
      G.Cells[0, k] := Format('k%.6d', [k]);
      if Odd(k) then G.Cells[1, k] := 'x' else G.Cells[1, k] := 'y';
    end;
    G.GroupByColumn(0);
    G.CollapseAllGroups;
    G.SetColumnFilter(1, 'x');             { half the groups are not there: remembered only }
    AssertEquals('half the groups shown', N div 2, G.GroupCount);
    Result := High(QWord);                 { the best of three: a busy machine slows one }
    for rep := 1 to 3 do
    begin
      t := GetTickCount64;
      s := G.SaveLayoutToString;
      t := GetTickCount64 - t;
      if t < Result then Result := t;
    end;
    shut := Copy(s, Pos('|collapsed=', s) + Length('|collapsed='), MaxInt);
    AssertEquals(Format('%d: every group collapsed is written', [N]), N,
      Length(shut) - Length(StringReplace(shut, ',', '', [rfReplaceAll])) + 1);
    G.Free;
  end;

begin
  t1 := Measure(20000);
  t2 := Measure(40000);
  WriteLn(Format('[#351] layout of collapsed groups: 20000 %d ms, 40000 %d ms', [t1, t2]));
  AssertTrue(Format('near linear: %d ms against %d ms', [t2, t1]), t2 <= 3 * t1 + 60);
end;

{ Red if ExpandAllGroups keeps the collapsed path of a group the grid does not have now
  (filtered out): it comes back collapsed when the filter goes. (Its lookup is the sorted path
  set now.) }
procedure TTyGridGroups2Test.TestExpandAllForgetsGroupsFilteredOut;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(0);                      { A }
  G.CollapseGroup(1);                      { B }
  G.SetColumnFilter(0, 'A');               { B is not there now }
  G.ExpandAllGroups;
  G.ClearFilters;
  AssertEquals('both open', '0:A #0 #2 #4 0:B #1 #3 ', Shown(G));
end;

{ ==== review fixes: the grouping panel ==== }

{ Red if a drop that leaves the grouping as it is regroups all the same (GroupByColumns:
  the collapsed groups forgotten, the GroupIndex values written afresh). }
procedure TTyGridGroups2Test.TestADropThatChangesNothingForgetsNothing;
var
  G: TGroup2Grid;
  r0: TRect;
  y, hy: Integer;
  before: string;
begin
  G := PanelGrid(NewTwoLevelGrid);         { E: X(#0 #3) Y(#1); N: X(#2) }
  Col(G, 0).GroupIndex := 0;
  Col(G, 2).GroupIndex := 3;               { a gap, as a form may have it }
  G.CollapseGroup(2);                      { E/Y }
  before := Shown(G);
  AssertEquals('setup', '0:E 1:X #0 #3 1:Y 0:N 1:X #2 ', before);
  { chip 0 dragged and let go in its own slot (the marker after it) }
  r0 := G.ChipRect(0);
  y := G.PanelH div 2;
  G.PressMouseWithoutRelease(r0.Left + 4, y);
  G.MoveMouseTo(r0.Right - 2, y);
  AssertEquals('setup: the marker after chip 0', 1, G.PanelDropIndex);
  G.ReleaseMouse(r0.Right - 2, y);
  AssertEquals('the chip: the same levels', '0 2 ', GroupCols(G));
  AssertEquals('the chip: E/Y still collapsed', before, Shown(G));
  AssertEquals('the chip: GroupIndex as it was', 3, Col(G, 2).GroupIndex);
  { column 2's header dragged onto its own level }
  hy := G.PanelH + 4;
  G.PressMouseWithoutRelease(G.ColLeft(2) + 20, hy);
  G.MoveMouseTo(G.ColLeft(2) + 30, hy);
  G.MoveMouseTo(G.MarkerX(2), y);
  AssertEquals('setup: the marker after chip 1', 2, G.PanelDropIndex);
  G.ReleaseMouse(G.MarkerX(2), y);
  AssertEquals('the header: the same levels', '0 2 ', GroupCols(G));
  AssertEquals('the header: E/Y still collapsed', before, Shown(G));
  AssertEquals('the header: GroupIndex as it was', 3, Col(G, 2).GroupIndex);
  { a drop that does change the levels still regroups }
  G.PressMouseWithoutRelease(r0.Left + 4, y);
  G.MoveMouseTo(G.MarkerX(2), y);
  G.ReleaseMouse(G.MarkerX(2), y);
  AssertEquals('moved inside', '2 0 ', GroupCols(G));
end;

{ Red if a chip stays pressed after its release was lost: the next click anywhere flips that
  level's direction (no reset in MouseDown), or a release after the capture was cancelled or
  taken away still acts (no reset on LM_CANCELMODE / CaptureChanged). }
procedure TTyGridGroups2Test.TestAChipPressWhoseReleaseIsLostIsForgotten;
var
  G: TGroup2Grid;
  r1, cell: TRect;
  y: Integer;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumns([0, 2]);
  r1 := G.ChipRect(1);
  y := G.PanelH div 2;
  { pressed; its release never comes; then a click on a data cell }
  G.PressMouseWithoutRelease(r1.Left + 4, y);
  cell := G.RowRectAt(2);                  { E/X's first row }
  G.ClickAt(G.ColLeft(1) + 10, (cell.Top + cell.Bottom) div 2);
  AssertTrue('the click flips nothing', Col(G, 2).GroupDirection = sdAscending);
  AssertEquals('it is a click on the cell', 0, G.Row);
  AssertEquals('and its column', 1, G.Col);
  { cancel mode (a modal dialog opening sends it) }
  G.PressMouseWithoutRelease(r1.Left + 4, y);
  G.Perform(LM_CANCELMODE, 0, 0);
  G.ReleaseMouse(r1.Left + 4, y);
  AssertTrue('cancelled: the release flips nothing', Col(G, 2).GroupDirection = sdAscending);
  { the capture taken away }
  G.PressMouseWithoutRelease(r1.Left + 4, y);
  G.MoveMouseTo(r1.Left + 40, y);          { dragged, the marker shown }
  G.LoseCapture;
  AssertEquals('no marker left behind', -1, G.PanelDropIndex);
  G.ReleaseMouse(r1.Left + 4, y);
  AssertTrue('the capture lost: the release flips nothing', Col(G, 2).GroupDirection = sdAscending);
  AssertEquals('nor moves a level', '0 2 ', GroupCols(G));
  { and a plain click still flips }
  G.ClickAt(r1.Left + 4, y);
  AssertTrue('a click flips', Col(G, 2).GroupDirection = sdDescending);
end;

{ Red if the capture LCL lets go of on the release itself (before MouseUp) counts as a lost
  one: a click on a chip would never flip it. }
procedure TTyGridGroups2Test.TestAChipReleasedThroughItsMessageStillClicks;
var
  G: TGroup2Grid;
  r1: TRect;
  y: Integer;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumns([0, 2]);
  r1 := G.ChipRect(1);
  y := G.PanelH div 2;
  G.HandleNeeded;
  G.PressMouseWithoutRelease(r1.Left + 4, y);
  SetCaptureControl(G);
  try
    AssertTrue('setup: the grid holds the capture', GetCaptureControl = G);
    G.ReleaseByMessage(r1.Left + 4, y);
    AssertTrue('the capture is let go', GetCaptureControl <> G);
    AssertTrue('and the click flips the level', Col(G, 2).GroupDirection = sdDescending);
  finally
    SetCaptureControl(nil);
  end;
end;

procedure TTyGridGroups2Test.HookFormContextPopup(Sender: TObject; MousePos: TPoint;
  var Handled: Boolean);
begin
  Inc(FFormPopups);
  Handled := True;
end;

{ Red if the context-menu request of a right-click on a header, where the grid shows its own
  header menu, is left unhandled: Windows passes it on to the parent window, and the form's
  PopupMenu shows too. Through real windows: the passing on is the system's. }
procedure TTyGridGroups2Test.TestAHeaderRightClickIsNotPassedToTheForm;
{$IFDEF MSWINDOWS}
var
  G: TGroup2Grid;
  cell: TRect;
  p: TPoint;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumn(0);
  FForm.OnContextPopup := @HookFormContextPopup;
  FFormPopups := 0;
  G.HandleNeeded;
  cell := G.RowRectAt(1);
  p := G.ClientToScreen(Point(G.ColLeft(1) + 10, (cell.Top + cell.Bottom) div 2));
  SendMessage(G.Handle, LM_CONTEXTMENU, WPARAM(G.Handle), LPARAM(Word(p.X) or (Word(p.Y) shl 16)));
  AssertEquals('setup: on a cell (no menu of the grid''s) it goes on to the form', 1, FFormPopups);
  p := G.ClientToScreen(Point(G.ColLeft(1) + 10, G.PanelH + 4));
  SendMessage(G.Handle, LM_CONTEXTMENU, WPARAM(G.Handle), LPARAM(Word(p.X) or (Word(p.Y) shl 16)));
  AssertEquals('on a header it stops at the grid', 1, FFormPopups);
  G.ShowGroupPanel := False;               { no header menu then: it goes on as before }
  p := G.ClientToScreen(Point(G.ColLeft(1) + 10, 4));
  SendMessage(G.Handle, LM_CONTEXTMENU, WPARAM(G.Handle), LPARAM(Word(p.X) or (Word(p.Y) shl 16)));
  AssertEquals('no panel: goes on', 2, FFormPopups);
  {$ENDIF}
end;

{ Red if the grid takes the context-menu request where it shows no header menu of its own: a
  PopupMenu of its own (LCL shows that one when the request is left to it), the menu key, a
  cell. }
procedure TTyGridGroups2Test.TestTheGridsOwnPopupMenuStillShows;
var
  G: TGroup2Grid;
  hy: Integer;
begin
  G := PanelGrid(NewTwoLevelGrid);
  G.GroupByColumn(0);
  hy := G.PanelH + 4;
  AssertTrue('a header: taken', G.ContextPopupHandled(G.ColLeft(1) + 10, hy));
  AssertFalse('the menu key: left', G.ContextPopupHandled(-1, -1));
  AssertFalse('a cell: left', G.ContextPopupHandled(G.ColLeft(1) + 10, G.RowRectAt(1).Top + 2));
  G.PopupMenu := TPopupMenu.Create(FForm);
  AssertFalse('a PopupMenu of its own: left to LCL, which shows it',
    G.ContextPopupHandled(G.ColLeft(1) + 10, hy));
end;

{ ==== review fixes: the cursor on group rows ==== }

function KeyOf(G: TTyStringGrid): string;
begin
  if G.FocusedGroup < 0 then Exit('#' + IntToStr(G.Row));
  Result := IntToStr(G.GroupInfo(G.FocusedGroup).Level) + ':' + G.GroupInfo(G.FocusedGroup).Key;
end;

function GroupOf(G: TTyStringGrid; ALevel: Integer; const AKey: string): Integer;
var
  i: Integer;
begin
  for i := 0 to G.GroupCount - 1 do
    if (G.GroupInfo(i).Level = ALevel) and (G.GroupInfo(i).Key = AKey) then Exit(i);
  Result := -1;
end;

{ Red if a column move on a group row (setting Col, Ctrl+Left / Right, Shift+Home) goes to the
  data row Row keeps -- opening the group the user has just collapsed around it. }
procedure TTyGridGroups2Test.TestColumnMovesOnAGroupRowOpenNothing;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;                    { E: X(#0 #3) Y(#1); N: X(#2) }
  G.GroupByColumns([0, 2]);
  G.Col := 1;
  G.Row := 3;
  G.KeyWith(VK_LEFT, [ssAlt]);             { E/X collapsed, the cursor on it, Row kept }
  AssertEquals('setup: on E/X', '1:X', KeyOf(G));
  AssertTrue('setup: collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.Col := 2;
  AssertEquals('Col: still on the group row', '1:X', KeyOf(G));
  AssertTrue('Col: E/X still collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('Col: remembered', 2, G.Col);
  AssertEquals('Col: Row as it was', 3, G.Row);
  G.KeyWith(VK_LEFT, [ssCtrl]);
  AssertEquals('Ctrl+Left: on the group row', '1:X', KeyOf(G));
  AssertTrue('Ctrl+Left: still collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('Ctrl+Left: a column back', 1, G.Col);
  G.KeyWith(VK_END, [ssShift]);
  AssertEquals('Shift+End: on the group row', '1:X', KeyOf(G));
  AssertTrue('Shift+End: still collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('Shift+End: the last column', 3, G.Col);
  G.Col := -5;
  AssertEquals('clamped as Col always is', 0, G.Col);
  G.HideColumn(1);
  G.Col := 1;
  AssertEquals('a hidden column passed over, to the right', 2, G.Col);
  G.ShowColumn(1);
  { the remembered column is where the cursor lands on a data row }
  G.Col := 2;
  G.KeyWith(VK_DOWN, []);                  { E/Y }
  G.KeyWith(VK_DOWN, []);                  { #1 }
  AssertEquals('down onto a data row', '#1', KeyOf(G));
  AssertEquals('in the remembered column', 2, G.Col);
  AssertTrue('E/X was left collapsed all along', G.GroupInfo(GroupOf(G, 1, 'X')).Collapsed);
end;

{ Red if Tab / Shift+Tab on a group row go to the data row Row keeps (opening a collapsed
  group) instead of the next / previous row on screen, or if Tab on the last row keeps the key
  (the focus could not leave the grid). }
procedure TTyGridGroups2Test.TestTabFromAGroupRowGoesToTheNextRow;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;                    { E: X(#0 #3) Y(#1); N: X(#2) }
  G.GroupByColumns([0, 2]);
  G.Col := 2;
  G.Row := 3;
  G.KeyWith(VK_LEFT, [ssAlt]);             { E/X collapsed, the cursor on it }
  G.KeyWith(VK_TAB, []);
  AssertEquals('Tab: the next row on screen', '1:Y', KeyOf(G));
  AssertTrue('E/X left collapsed', G.GroupInfo(GroupOf(G, 1, 'X')).Collapsed);
  G.KeyWith(VK_TAB, []);
  AssertEquals('Tab onto a data row', '#1', KeyOf(G));
  AssertEquals('at the start of it', 0, G.Col);
  G.KeyWith(VK_UP, []);                    { E/Y }
  G.KeyWith(VK_TAB, [ssShift]);
  AssertEquals('Shift+Tab: the row above', '1:X', KeyOf(G));
  AssertTrue('E/X still collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.KeyWith(VK_TAB, [ssShift]);
  AssertEquals('Shift+Tab: E', '0:E', KeyOf(G));
  AssertFalse('Shift+Tab on the first row leaves the key', G.KeyTaken(VK_TAB, [ssShift]));
  AssertEquals('and the cursor where it was', '0:E', KeyOf(G));
  { the last row a group row: Tab is left alone, the focus moves on }
  G.CollapseGroup(GroupOf(G, 0, 'N'));
  G.KeyWith(VK_END, [ssCtrl]);
  AssertEquals('setup: on N, the last row', '0:N', KeyOf(G));
  AssertFalse('Tab on the last row leaves the key', G.KeyTaken(VK_TAB, []));
  AssertEquals('and the cursor where it was', '0:N', KeyOf(G));
  AssertTrue('N still collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  { without goTabs Tab is the dialog's, on a group row too }
  G.Options := G.Options - [goTabs];
  G.KeyWith(VK_HOME, [ssCtrl]);
  AssertFalse('no goTabs: left', G.KeyTaken(VK_TAB, []));
  AssertEquals('no goTabs: not moved', '0:E', KeyOf(G));
end;

procedure TTyGridGroups2Test.HookPaintFocus(Sender: TObject);
begin
  Inc(FFocusEvents);
  if FInRender then FPaintLog := FPaintLog + 'X';
  FFocusLog := FFocusLog + KeyOf(Sender as TTyStringGrid) + ';';
end;

{ Red if the order built while painting hands the cursor on from a group row that is gone and
  fires OnFocusedGroupChange right there (inside the paint), or if the change is not reported
  afterwards, once, with the cursor already where it went. }
procedure TTyGridGroups2Test.TestNoEventFiresWhilePainting;
var
  G: TGroup2Grid;
  B: TBGRABitmap;

  procedure Paint;
  begin
    FInRender := True;
    try
      B := G.Render;
      B.Free;
    finally
      FInRender := False;
    end;
  end;

begin
  G := NewTwoLevelGrid;                    { E: X(#0 #3) Y(#1); N: X(#2) }
  G.GroupByColumns([0, 2]);
  G.Row := 2;
  G.KeyWith(VK_UP, []);                    { N/X }
  AssertEquals('setup', '1:X', KeyOf(G));
  G.OnFocusedGroupChange := @HookPaintFocus;
  FFocusEvents := 0;
  FFocusLog := '';
  FPaintLog := '';
  { N/X goes: the write leaves the order to be built -- by the next paint }
  G.Cells[2, 2] := 'Z';
  Paint;
  AssertEquals('nothing fired inside the paint', '', FPaintLog);
  AssertEquals('nor yet', 0, FFocusEvents);
  Application.ProcessMessages;
  AssertEquals('afterwards, once', 1, FFocusEvents);
  AssertEquals('the cursor on N already when it fired', '0:N;', FFocusLog);
  Paint;
  Application.ProcessMessages;
  AssertEquals('a paint more reports nothing more', 1, FFocusEvents);
  { two changes before the report: one event, for where the cursor ended }
  G.KeyWith(VK_DOWN, []);                  { N/Z }
  AssertEquals('setup: on N/Z', '1:Z', KeyOf(G));
  FFocusEvents := 0;
  FFocusLog := '';
  G.Cells[2, 2] := 'W';                    { N/Z goes: the cursor to N }
  Paint;
  G.Cells[0, 2] := 'S';                    { N goes too: the cursor to Row, shown in S/W }
  Paint;
  AssertEquals('none inside either paint', '', FPaintLog);
  Application.ProcessMessages;
  AssertEquals('one event for both', 1, FFocusEvents);
  AssertEquals('it saw the cursor where it ended', '#2;', FFocusLog);
  { a question asked outside a paint before the report is due reports it there, once }
  G.KeyWith(VK_HOME, [ssCtrl]);            { E }
  FFocusEvents := 0;
  FFocusLog := '';
  G.Cells[0, 0] := 'Q';
  G.Cells[0, 1] := 'Q';
  G.Cells[0, 2] := 'Q';
  G.Cells[0, 3] := 'Q';                    { E is gone }
  Paint;
  AssertEquals('not inside the paint', 0, FFocusEvents);
  AssertTrue('asked outside it', G.GroupCount > 0);
  AssertEquals('reported there', 1, FFocusEvents);
  Application.ProcessMessages;
  AssertEquals('and not again', 1, FFocusEvents);
  { a move made before the report is due: the report first, then the move's own, each once }
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.Row := 2;
  G.KeyWith(VK_UP, []);                    { N/X }
  G.OnFocusedGroupChange := @HookPaintFocus;
  FFocusEvents := 0;
  FFocusLog := '';
  G.MoveLog := '';
  G.Cells[2, 2] := 'Z';
  Paint;                                   { N/X gone: the cursor to N, not told yet }
  G.Row := 0;
  AssertEquals('the waiting report, then the move', '0:N;#0;', FFocusLog);
  AssertEquals('the move''s CursorMoved once', 'C', G.MoveLog);
  Application.ProcessMessages;
  AssertEquals('nothing after', 2, FFocusEvents);
  { a column remembered on a group row before the report: no CursorMoved (Col only) }
  G.KeyWith(VK_UP, []);                    { E/X }
  G.KeyWith(VK_DOWN, []);                  { #0 }
  G.KeyWith(VK_UP, []);                    { E/X }
  AssertEquals('setup: on E/X', '1:X', KeyOf(G));
  G.MoveLog := '';
  FFocusLog := '';
  G.Cells[2, 0] := 'V';
  G.Cells[2, 3] := 'V';                    { E/X gone: the cursor to E, not told yet }
  Paint;
  G.Col := 3;
  AssertEquals('told before the column', '0:E;', FFocusLog);
  AssertEquals('a remembered column is no CursorMoved', '', G.MoveLog);
  AssertEquals('Col', 3, G.Col);
  { the group row left for the selection (SelectAll) while a report waits: each told once }
  G.KeyWith(VK_DOWN, []);                  { E/V }
  AssertEquals('setup: on E/V', '1:V', KeyOf(G));
  FFocusLog := '';
  G.Cells[2, 0] := 'U';
  G.Cells[2, 3] := 'U';                    { E/V gone: the cursor to E, not told yet }
  Paint;
  AssertEquals('setup: Row', 0, G.Row);
  G.SelectAll;
  AssertEquals('the report, then the leave (onto Row)', '0:E;#0;', FFocusLog);
end;

{ ==== review fixes: footer rows ==== }

{ Red if an inner level's footer row fills its background from its indent only (a strip of the
  grid's ground at the reading start -- the trailing edge in RTL), at 96 or 168 PPI; or if its
  rule leaves the indent (only the content is indented). }
procedure TTyGridGroups2Test.TestAnInnerFooterRowIsFilledEdgeToEdge;
var
  ctl: TTyStyleController;
  G: TGroup2Grid;
  B: TBGRABitmap;
  p, gi, foot, head, ppi, k, ind, y, ry: Integer;
  rtl: Boolean;
  r: TRect;

  function Px(X, AY: Integer): TBGRAPixel;
  begin
    if rtl then X := G.Width - 1 - X;     { from the reading start }
    Result := B.GetPixel(X, AY);
  end;

  function Tag: string;
  begin
    Result := Format(' (%d PPI, RTL %s)', [ppi, BoolToStr(rtl, True)]);
  end;

begin
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss(
      ':root { --grid-group-footer-rule-width: 1px; --grid-group-footer-rule-color: #0000FF; }' +
      'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
      'TyGridCell { background: none; color: #000000; }' +
      'TyGridGroupRow { background: #00FF00; color: #000000; }' +
      'TyGridGroupFooter { background: #FF0000; color: #000000; }');
    for k := 0 to 3 do
    begin
      ppi := 96 + 72 * (k div 2);
      rtl := Odd(k);
      G := NewTwoLevelGrid;                { E: X(#0 #3) Y(#1); N: X(#2) }
      G.Controller := ctl;
      G.Font.PixelsPerInch := ppi;
      if ppi > 96 then G.SetBounds(0, 0, 700, 600);    { no scroll bars at 168 either }
      G.DoubleBuffered := False;
      if rtl then G.BiDiMode := bdRightToLeft;
      G.SetColumnAggregate(1, gagSum);
      G.GroupByColumns([0, 2]);
      foot := -1;
      head := -1;
      for p := 0 to G.DisplayRowCount - 1 do
        if (G.RowKindAt(p, gi) = grkGroupFooter) and (G.GroupInfo(gi).Level = 1) then
        begin
          if foot < 0 then foot := p;
        end
        else if (G.RowKindAt(p, gi) = grkGroup) and (G.GroupInfo(gi).Level = 1) and (head < 0) then
          head := p;
      AssertTrue('setup: an inner footer row' + Tag, foot >= 0);
      ind := G.Scale(14);                  { one level's indent }
      B := G.RenderAt(ppi);
      try
        r := G.RowRectAt(foot);
        y := (r.Top + r.Bottom) div 2;
        AssertTrue('the footer''s ground at the edge' + Tag, Px(1, y) = BGRA(255, 0, 0));
        AssertTrue('and inside the indent' + Tag, Px(ind - 2, y) = BGRA(255, 0, 0));
        AssertTrue('and past the columns' + Tag, Px(G.Width - 2, y) = BGRA(255, 0, 0));
        ry := r.Top;                       { the rule, on the row's first line }
        AssertTrue('the rule starts at the indent' + Tag, Px(ind + 2, ry) = BGRA(0, 0, 255));
        AssertTrue('not before it' + Tag, Px(1, ry) <> BGRA(0, 0, 255));
        r := G.RowRectAt(head);
        AssertTrue('the heading of the same level: the edge as well' + Tag,
          Px(1, (r.Top + r.Bottom) div 2) = BGRA(0, 255, 0));
      finally
        B.Free;
      end;
    end;
  finally
    for k := FForm.ComponentCount - 1 downto 0 do
      if FForm.Components[k] is TTyStringGrid then FForm.Components[k].Free;
    ctl.Free;
  end;
end;

initialization
  RegisterClass(TGroup2HostForm);
  RegisterClass(TGroup2Grid);
  RegisterTest(TTyGridGroups2Test);
end.
