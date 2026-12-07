unit test.grid.groups;
{ Row grouping in TTyStringGrid, batch 1: group footer rows (#274), subtotals computed once
  (#272), the group's caption (#273, #277), aggregate formats and kinds (#275, #276), a group
  key of the host's choosing (#278), and expanding / collapsing groups from code with events
  (#279, the group half).

  Every test names, in its comment, the change to the product code that must turn it red. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.Grid.Layout, tyControls.StrConsts, tyControls.Painter;

type
  TGroupGrid = class;
  { Called by TGroupGrid.GetCellText before it reads the cell. }
  TGroupReadHook = procedure(G: TGroupGrid; ACol, ARow: Integer) of object;

  { Reaches the protected render entry and the input handlers. }
  TGroupGrid = class(TTyStringGrid)
  public
    CellTextCalls: array of Integer;   { OnGetCellText asks, per data row }
    { Every read of a cell through the virtual GetCellText, per data row (stored cells
      too), and a hook that may change the grid in the middle of a read. }
    ReadsPerRow: array of Integer;
    ReadHook: TGroupReadHook;
    { data the grid is not told about: while HasOver, cell [OverCol, OverRow] reads OverText }
    HasOver: Boolean;
    OverCol, OverRow: Integer;
    OverText: string;
    function  GetCellText(ACol, ARow: Integer): string; override;
    function  NumberAt(APos: Integer): Integer;
    function  ShowsNumber(APos: Integer): Boolean;
    procedure ClickAt(X, Y: Integer);
    function  PressKey(AKey: Word): Boolean;
    function  RowRectAt(APos: Integer): TRect;
    function  ColLeft(ACol: Integer): Integer;
    function  ColWidth(ACol: Integer): Integer;
    function  Render: TBGRABitmap;
    function  HitAt(X, Y: Integer): TTyGridHit;
    function  DisplayRow(APos: Integer): Integer;
    function  DataPos(ARow: Integer): Integer;
    procedure Reorder;     { InvalidateGridOrder, and nothing that would rebuild it }
    { GroupCaption(g) measured the way the heading row measures it. }
    function  CaptionWidth(AGroupIndex: Integer): Integer;
    function  HeadingTextWidth(const AText: string): Integer;
    procedure PressMouseWithoutRelease(X, Y: Integer);
    procedure MoveMouseTo(X, Y: Integer);
    procedure ReleaseMouse(X, Y: Integer);
    function  Scale(AValue: Integer): Integer;
    procedure ScrollBy(ADy: Integer);       { the fast path's way down }
    procedure Forget;                       { the next frame is painted whole }
    function  FastFrames: Integer;
    function  BodyHeight: Integer;          { GridMetrics.ClientH: where the footer band starts }
    function  FooterH: Integer;
  end;

  TGroupHostForm = class(TForm)
  published
    Grid: TTyStringGrid;
  end;

  TTyGridGroupsTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FMinSizingRow: Integer;
    FTextSeen: string;
    FAggLog: string;           { one line per OnAggregate call: col/group/rows }
    FAggText: string;          { what HookAggregate answers in AText ('' = only a value) }
    FKeyCalls: Integer;
    FKeyLog: string;           { 'col:row' of every OnGetGroupKey call }
    FKeyUpper: Boolean;        { HookGroupKey upper-cases column 2's key }
    FGroupLog: string;
    FRefuseKey: string;
    FEdCheck: string;
    FInsertOnExpand: Boolean;
    function  NewGrid: TGroupGrid;
    { A, B, A, B, A in column 0; 10, 1, 20, 2, 30 in column 1. }
    function  NewRegionGrid: TGroupGrid;
    { Two levels: (E, X), (E, Y), (N, X), (E, X) in columns 0 and 2, 1..4 in column 1. }
    function  NewTwoLevelGrid: TGroupGrid;
    { Five rows of 'Northern region' in column 0, 1..5 in column 3; columns 80, 80, 160, 80
      wide, so column 3 starts at 320. }
    function  NewLongKeyGrid: TGroupGrid;
    procedure HookGroupText(Sender: TObject; AGroupIndex: Integer; var AText: string);
    procedure HookGroupFooterText(Sender: TObject; ACol, AGroupIndex: Integer;
      var AText: string);
    procedure HookAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
    procedure HookNodeLevel(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure HookHasChildren(Sender: TObject; ARow: Integer; var AHas: Boolean);
    { Column 0: the month of a date (its first seven characters); column 2: the text as it
      arrives. Counts every ask in FKeyCalls. }
    procedure HookGroupKey(Sender: TObject; ACol, ARow: Integer; var AKey: string);
    { Five dates in column 0, not in date order; 1..5 in column 1. }
    function  NewDateGrid: TGroupGrid;
    function  KeysOf(G: TGroupGrid): string;
    function  DataOrder(G: TGroupGrid): string;
    { Group events, logged as E?g / C?g (asked) and E!g / C!g (done); FRefuseKey's group is
      refused. FEdCheck: in the done events, record whether the grid already shows the new
      state. FInsertOnExpand: the expanding event adds a row whose key sorts first. }
    procedure HookGroupExpanding(Sender: TObject; AGroupIndex: Integer; var AAllow: Boolean);
    procedure HookGroupCollapsing(Sender: TObject; AGroupIndex: Integer; var AAllow: Boolean);
    procedure HookGroupExpanded(Sender: TObject; AGroupIndex: Integer);
    procedure HookGroupCollapsed(Sender: TObject; AGroupIndex: Integer);
    procedure WatchGroups(G: TGroupGrid);
    function  CollapsedKeys(G: TGroupGrid): string;
    { One letter per display position: G heading, F footer, d data. }
    function  Kinds(G: TGroupGrid): string;
    function  FirstPosOf(G: TGroupGrid; AKind: TTyGridRowKind; AGroup: Integer = -1): Integer;
    procedure HookRowSizing(Sender: TObject; AIndex: Integer; var ANewSize: Integer;
      var AAllow: Boolean);
    { 200 rows from OnGetCellText: column 0 'K0'..'K3' (r mod 4), column 1 the row number;
      every ask is counted per data row in TGroupGrid.CellTextCalls. }
    procedure HookCountedText(Sender: TObject; ACol, ARow: Integer; var AText: string);
  private
    { --- review fixes --- }
    { What a host does to the grid from inside one of its events, once (FReenterDone):
      1 writes a cell, 2 adds a row, 3 regroups by column 2, 4 ungroups, 5 asks for the
      order (GroupCount), 6 writes '110' into cell [1, 0], 7 does that and then asks for
      group 0's value of column 1 (which caches the new one), 8 filters column 0 to 'A'. }
    FReenter: Integer;
    FReenterIn: string;        { the hook that acts: agg, foot, text, key, ing, ed, read }
    FReenterDone: Boolean;
    FReenterRow: Integer;      { HookReenterRead acts on a read of this row of column 1 }
    FStale: string;            { an event given a group index the grid does not have }
    FRowsSeen: string;
    procedure Reenter(AAction: Integer; const AIn: string);
    procedure DoReenter(G: TGroupGrid; const AFrom: string);
    procedure HookReenterAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
    procedure HookReenterFooterText(Sender: TObject; ACol, AGroupIndex: Integer;
      var AText: string);
    procedure HookReenterGroupText(Sender: TObject; AGroupIndex: Integer; var AText: string);
    procedure HookReenterKey(Sender: TObject; ACol, ARow: Integer; var AKey: string);
    procedure HookReenterCollapsing(Sender: TObject; AGroupIndex: Integer; var AAllow: Boolean);
    procedure HookReenterCollapsed(Sender: TObject; AGroupIndex: Integer);
    procedure HookReenterRead(G: TGroupGrid; ACol, ARow: Integer);
    procedure CheckIndex(Sender: TObject; AGroupIndex: Integer);
    procedure HookRebuildOnExpanding(Sender: TObject; AGroupIndex: Integer;
      var AAllow: Boolean);
    procedure HookDropSubtotals(Sender: TObject; AGroupIndex: Integer; var AText: string);
    { column 0's date as the name of its month }
    procedure HookMonthName(Sender: TObject; ACol, ARow: Integer; var AKey: string);
  private
    FVariant: string;          { the text HookVariant* give every group but group 0 }
    procedure HookVariantText(Sender: TObject; AGroupIndex: Integer; var AText: string);
    procedure HookVariantFooter(Sender: TObject; ACol, AGroupIndex: Integer;
      var AText: string);
    { 30 rows in groups of three ('K00'..'K09') with 1..30 in column 1 summed; ShowFooter,
      GroupFooters, FixedRows/Bottom as the caller sets them }
    function  NewTallGroupGrid: TGroupGrid;
    { the pixels of AArea in two renders that differ only in FVariant (and in AToggle's
      group being collapsed, when AToggle >= 0) }
    function  AreaDiff(G: TGroupGrid; const AArea: TRect; AToggle: Integer = -1): Integer;
  private
    FJunk: array[0..63] of string;   { strings made to take the place of freed ones }
    FVirt: array of string;      { HookVirtText's column 1 }
    FCustomValue: Double;        { what HookCustomValue answers }
    { column 0 'A' / 'B' by row parity, column 1 FVirt }
    procedure HookVirtText(Sender: TObject; ACol, ARow: Integer; var AText: string);
    procedure HookCustomValue(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
  private
    { --- ported from main's grid batch 3 review (#364-#367) --- }
    { Seven rows: 'r0'..'r6' in column 0, 1..7 in column 1 (summed), 'a' (rows 0-3) or 'b'
      (rows 4-6) in column 3; grouped by column 3, without footers: G d d d d G d d d. }
    function  NewAbGrid: TGroupGrid;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { --- G1: footer rows (#274) --- }
    procedure TestDefaultHasNoFooters;
    procedure TestFootersFollowTheirGroups;
    procedure TestNoFooterUnderACollapsedAncestor;
    procedure TestAlwaysShowsAFooterUnderACollapsedGroup;
    procedure TestNoFooterWithoutAnAggregate;
    procedure TestAColumnsAggregateBringsTheFooters;
    procedure TestAFooterShowsEachSubtotalUnderItsColumn;
    procedure TestAFooterIsNotACell;
    procedure TestAFilterThatEmptiesAGroupLeavesNoFooter;
    procedure TestEveryGroupCollapsedUnderAlways;
    procedure TestFootersWithFrozenRowsAndZebra;
    procedure TestFootersDoNotChangeTheFooterBandCount;
    procedure TestGroupFootersStreams;
    { --- G2: subtotals computed once (#272) --- }
    procedure TestASecondPaintAsksNoCellOutsideTheView;
    procedure TestAVirtualGridKeepsNoSubtotal;
    procedure TestACustomSubtotalIsNotKept;
    procedure TestCalcFooterDropsTheColumnsSubtotals;
    procedure TestSubtotalFollowsAnEdit;
    procedure TestSubtotalFollowsAFilterAndAKind;
    procedure TestAGroupValueIsAskedOfTheCurrentGroups;
    { --- G3: the group's caption (#273, #277) --- }
    procedure TestCaptionIsWholeWhenTheFirstColumnHasAnAggregate;
    procedure TestACoveredSubtotalMovesIntoTheCaption;
    procedure TestAnUncoveredSubtotalStaysUnderItsColumn;
    procedure TestAnAppendedSubtotalCanCoverTheNextColumn;
    procedure TestOldTwoArgumentFormatStillWorks;
    procedure TestFormatCanNameTheColumn;
    procedure TestFormatWithArgumentThreeAppendsNothing;
    procedure TestBlankKeyHasAName;
    procedure TestOnGetGroupTextHasTheLastWord;
    { --- G4: formats (#275) and kinds (#276) of aggregate --- }
    procedure TestAggregateFormatWritesTheFooterBand;
    procedure TestAggregateFormatWritesGroupRowsAndFooters;
    procedure TestEmptyAggregateFormatKeepsTodaysText;
    procedure TestOnGetGroupFooterTextHasTheLastWord;
    procedure TestAggregateFormatStreamsAndIsAssigned;
    procedure TestAnUndoneColumnDeleteKeepsItsAggregateFormat;
    procedure TestKindsDifferOnOneColumn;
    procedure TestDistinctAndFilledHaveTheirPrefixes;
    procedure TestCustomAggregateIsAskedForTheBandAndEachGroup;
    procedure TestCustomAggregateValueIsFormattedLikeAnyOther;
    procedure TestNewKindsAreAppendedAndStream;
    procedure TestFooterBandTotalsWithCollapsedGroupsAndNodes;
    { --- G5: a group key of the host's choosing (#278) --- }
    procedure TestRowsWithTheSameKeyFormOneGroupThoughTheirCellsDiffer;
    procedure TestGroupsAreOrderedByKey;
    procedure TestTheUsersSortStillOrdersInsideAGroup;
    procedure TestTheKeyIsAskedOncePerRow;
    procedure TestWithoutTheEventNothingChanges;
    { --- G6: expanding and collapsing groups from code, with events (#279) --- }
    procedure TestExpandGroupExpandsOnlyThatGroup;
    procedure TestCollapseGroupCollapsesOnlyThatGroup;
    procedure TestExpandGroupsToLevel;
    procedure TestExpandingCanBeRefused;
    procedure TestCollapsingCanBeRefused;
    procedure TestEventsFireOncePerChangedGroup;
    procedure TestNoEventWhenNothingChanges;
    procedure TestDoneEventsComeAfterTheRebuild;
    procedure TestAClickOnAGroupRowFiresTheEvents;
    procedure TestToggleGroupFiresTheEvents;
    procedure TestTheIndexInTheEventIsTheGroupsNewIndex;
    { --- review fixes: a host that changes the grid from inside an event (#276) --- }
    procedure TestOnAggregateMayChangeTheGrid;
    procedure TestACellReadThatChangesTheGridLeavesTheCacheAlone;
    procedure TestOnGetGroupFooterTextIsNotGivenAStaleIndex;
    procedure TestOnGetGroupTextMayChangeTheGrid;
    procedure TestOnGetGroupKeyMayChangeTheGrid;
    procedure TestAGroupEventMayChangeTheGrid;
    { --- review fixes: group identity (#289) --- }
    procedure TestRowsTheSortTreatsAsEqualFormOneGroup;
    procedure TestSortIgnoreCaseRegroupsAGridWithoutSortKeys;
    procedure TestGroupsThatDifferInCaseCollapseApart;
    procedure TestABlankOuterKeyHasAPathOfItsOwn;
    procedure TestAKeyWithTheSeparatorHasAPathOfItsOwn;
    procedure TestExpandGroupOutlivesARebuildInItsAskingEvent;
    procedure TestAnUngroupedGridHasNoGroups;
    { --- review fixes: the caption's format (#273) --- }
    procedure TestAWidthInTheFormatKeepsTheCoveredSubtotal;
    procedure TestArgumentThreeIsFoundHoweverItIsReached;
    procedure TestACoveredSubtotalTheCaptionLostIsAppended;
    procedure TestAMalformedFormatFallsBackToKeyAndCount;
    { --- review fixes: aggregates (#276, #274) --- }
    procedure TestCountDistinctCostsLikeASum;
    procedure TestACustomColumnNobodyComputesBringsNoFooters;
    procedure TestAFooterUsesUpNoRowNumber;
    { --- review fixes: the order of the host's keys (#278) --- }
    procedure TestHostKeysAreOrderedLikeTheColumnsCells;
    { --- review fixes: small things (#282) --- }
    procedure TestArgumentThreeLeavesHiddenColumnsOut;
    { --- rendered pictures: grid lines, clipping, group texts (#273, #274, #289) --- }
    procedure TestNoVerticalLineCrossesTheCaption;
    procedure TestTheCaptionGapIsMirroredAndKeepsTheFrozenEdge;
    procedure TestAScrolledFrameWithHeadingsEqualsARepaint;
    procedure TestAHeadingCutByTheFooterBandStaysOutOfIt;
    procedure TestAFooterRowCutByTheFooterBandStaysOutOfIt;
    procedure TestSyntheticRowsStayOutOfTheFrozenRows;
    procedure TestSyntheticRowsStayOutOfTheBottomFrozenRows;
    procedure TestAGroupIsTheRowsOfOneKeyText;
    { what a mutation round found unguarded }
    procedure TestARowAfterTheLastFooterIsNumberedPastIt;
    procedure TestATwoLevelBandCountsEachRowOnce;
    procedure TestAGroupedTreeBandLeavesFilteredRowsOut;
    procedure TestADeletedCollapsedNodeLeavesTheBandInDisplayOrder;
    procedure TestAColumnBeforeTheCaptionIsNotCovered;
    procedure TestASubtotalJustPastTheCaptionIsCovered;
    procedure TestJoinedSubtotalsFollowTheScreenOrder;
    procedure TestArgumentThreeCountsNeitherPercentNorAStarAmiss;
    procedure TestAKeyOfSpacesIsNamedBlank;
    procedure TestOnGetGroupTextIsNotGivenAnIndexASubtotalUnmade;
    procedure TestTiesAreOrderedByTextInTheSortDirection;
    { --- ported from main's grid batch 3 review (#364-#367) --- }
    procedure TestAPasteGoesOnPastAGroupsRows;
    procedure TestTheJsonExportParsesWhenAGroupRowIsLast;
    procedure TestGroupRowsAreDrawnAmongTheFixedRows;
    procedure TestAnIsoDateColumnSortsByDate;
    procedure TestAnIsoShapedTextThatIsNoDateIsNoDate;
    procedure TestIsoGroupKeysAreOrderedAsDates;
  end;

implementation

uses
  fpjson, jsonparser;

{ ---- TGroupGrid ---- }

function TGroupGrid.GetCellText(ACol, ARow: Integer): string;
begin
  if (ARow >= 0) and (ARow <= High(ReadsPerRow)) then Inc(ReadsPerRow[ARow]);
  if Assigned(ReadHook) then ReadHook(Self, ACol, ARow);
  if HasOver and (ACol = OverCol) and (ARow = OverRow) then Exit(OverText);
  Result := inherited GetCellText(ACol, ARow);
end;

function TGroupGrid.NumberAt(APos: Integer): Integer;
begin
  Result := RowNumberAt(APos);
end;

function TGroupGrid.ShowsNumber(APos: Integer): Boolean;
begin
  Result := ShowsRowNumber(APos);
end;

procedure TGroupGrid.ClickAt(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
  MouseUp(mbLeft, [], X, Y);
end;

function TGroupGrid.PressKey(AKey: Word): Boolean;
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
  Result := k = 0;
end;

function TGroupGrid.RowRectAt(APos: Integer): TRect;
begin
  Result := TyGridRowRect(APos, GridMetrics);
end;

function TGroupGrid.ColLeft(ACol: Integer): Integer;
begin
  Result := ColumnLeftPx(ACol);
end;

function TGroupGrid.ColWidth(ACol: Integer): Integer;
begin
  Result := ColumnWidthPx(ACol);
end;

function TGroupGrid.Render: TBGRABitmap;
var
  bmp: TBitmap;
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

function TGroupGrid.HitAt(X, Y: Integer): TTyGridHit;
begin
  Result := CellAt(X, Y);
end;

function TGroupGrid.DisplayRow(APos: Integer): Integer;
begin
  Result := DisplayToData(APos);
end;

function TGroupGrid.DataPos(ARow: Integer): Integer;
begin
  Result := DataToDisplay(ARow);
end;

procedure TGroupGrid.Reorder;
begin
  InvalidateGridOrder;
end;

function TGroupGrid.CaptionWidth(AGroupIndex: Integer): Integer;
begin
  Result := HeadingTextWidth(GroupCaption(AGroupIndex));
end;

function TGroupGrid.HeadingTextWidth(const AText: string): Integer;
var
  S: TTyStyleSet;
begin
  S := GridPart('TyGridGroupRow', []);
  Result := TyMeasureRenderedTextWidth(AText, S.FontName, ResolveFontSize(S), S.FontWeight, 96);
end;

procedure TGroupGrid.PressMouseWithoutRelease(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
end;

procedure TGroupGrid.MoveMouseTo(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure TGroupGrid.ReleaseMouse(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

function TGroupGrid.Scale(AValue: Integer): Integer;
begin
  Result := ScaleI(AValue);
end;

procedure TGroupGrid.ScrollBy(ADy: Integer);
begin
  ScrollVerticallyBy(ADy);
end;

procedure TGroupGrid.Forget;
begin
  InvalidateSurface;
end;

function TGroupGrid.FastFrames: Integer;
begin
  Result := FastScrollFrames;
end;

function TGroupGrid.BodyHeight: Integer;
begin
  Result := GridMetrics.ClientH;
end;

function TGroupGrid.FooterH: Integer;
begin
  Result := FooterHeightPx;
end;

{ ---- helpers ---- }

function InkIn(B: TBGRABitmap; const R: TRect): Integer;
var
  x, y: Integer;
  px: TBGRAPixel;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
    begin
      if (x < 0) or (y < 0) or (x >= B.Width) or (y >= B.Height) then Continue;
      px := B.GetPixel(x, y);
      if px.red + px.green + px.blue < 400 then Inc(Result);
    end;
end;

{ Pixels of exactly this colour in R. }
function ColourIn(B: TBGRABitmap; const R: TRect; AR, AG, AB: Byte): Integer;
var
  x, y: Integer;
  px: TBGRAPixel;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
    begin
      if (x < 0) or (y < 0) or (x >= B.Width) or (y >= B.Height) then Continue;
      px := B.GetPixel(x, y);
      if (px.red = AR) and (px.green = AG) and (px.blue = AB) then Inc(Result);
    end;
end;

procedure TTyGridGroupsTest.SetUp;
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

procedure TTyGridGroupsTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

function TTyGridGroupsTest.NewGrid: TGroupGrid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TGroupGrid.Create(FForm);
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

function TTyGridGroupsTest.NewRegionGrid: TGroupGrid;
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

function TTyGridGroupsTest.NewTwoLevelGrid: TGroupGrid;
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

function TTyGridGroupsTest.Kinds(G: TGroupGrid): string;
var
  p, gi: Integer;
begin
  Result := '';
  for p := 0 to G.DisplayRowCount - 1 do
    case G.RowKindAt(p, gi) of
      grkData:        Result := Result + 'd';
      grkGroup:       Result := Result + 'G';
      grkGroupFooter: Result := Result + 'F';
    end;
end;

function TTyGridGroupsTest.FirstPosOf(G: TGroupGrid; AKind: TTyGridRowKind;
  AGroup: Integer): Integer;
var
  p, gi: Integer;
begin
  for p := 0 to G.DisplayRowCount - 1 do
    if (G.RowKindAt(p, gi) = AKind) and ((AGroup < 0) or (gi = AGroup)) then Exit(p);
  Result := -1;
end;

procedure TTyGridGroupsTest.HookRowSizing(Sender: TObject; AIndex: Integer;
  var ANewSize: Integer; var AAllow: Boolean);
begin
  if AIndex < FMinSizingRow then FMinSizingRow := AIndex;
end;

procedure TTyGridGroupsTest.HookCountedText(Sender: TObject; ACol, ARow: Integer;
  var AText: string);
var
  G: TGroupGrid;
begin
  G := Sender as TGroupGrid;
  if (ARow >= 0) and (ARow <= High(G.CellTextCalls)) then Inc(G.CellTextCalls[ARow]);
  case ACol of
    0: AText := 'K' + IntToStr(ARow mod 4);
    1: AText := IntToStr(ARow);
  else AText := '';
  end;
end;

{ ==== G1: footer rows (#274) ==== }

{ Red if the footer kind is emitted whatever GroupFooters says, or if the default of
  GroupFooters is not gfNone: a grid that never sets it keeps exactly its old order. }
procedure TTyGridGroupsTest.TestDefaultHasNoFooters;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  AssertTrue('the default is gfNone', G.GroupFooters = gfNone);
  AssertEquals('headings and rows only, as before', 'GdddGdd', Kinds(G));
  AssertEquals('7 display positions, as before', 7, G.DisplayRowCount);
  G := NewTwoLevelGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumns([0, 2]);
  AssertEquals('two levels as before', 'GGddGdGGd', Kinds(G));
end;

{ Red if a footer is not emitted when its group closes, if the inner footer is not before
  the outer one, or if gfWhenExpanded and gfAlways differ while everything is expanded. }
procedure TTyGridGroupsTest.TestFootersFollowTheirGroups;
var
  G: TGroupGrid;
  gi, p: Integer;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('one level, when expanded', 'GdddFGddF', Kinds(G));
  p := FirstPosOf(G, grkGroupFooter);
  AssertTrue('IsGroupFooterRow agrees with RowKindAt', G.IsGroupFooterRow(p, gi));
  AssertEquals('the first footer is group A''s', 'A', G.GroupInfo(gi).Key);
  AssertFalse('a footer is not a heading', G.IsGroupRow(p, gi));
  AssertEquals('and IsGroupRow then gives no group', -1, gi);
  AssertTrue('a footer has no data row', G.DisplayRow(p) < 0);
  AssertTrue('the last footer is group B''s',
    G.IsGroupFooterRow(G.DisplayRowCount - 1, gi) and (G.GroupInfo(gi).Key = 'B'));
  G.GroupFooters := gfAlways;
  AssertEquals('one level, always', 'GdddFGddF', Kinds(G));
  G.GroupFooters := gfNone;
  AssertEquals('back to none', 'GdddGdd', Kinds(G));

  G := NewTwoLevelGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumns([0, 2]);
  G.GroupFooters := gfWhenExpanded;
  { E( X(0,3) Y(1) ) N( X(2) ) }
  AssertEquals('two levels: inner footers first', 'GGddFGdFFGGdFF', Kinds(G));
  G.GroupFooters := gfAlways;
  AssertEquals('two levels, always', 'GGddFGdFFGGdFF', Kinds(G));
  { The footer right after E/X's rows belongs to E/X (level 1), the one after E/Y's footer
    to E (level 0). }
  AssertTrue('E/X footer', G.IsGroupFooterRow(4, gi));
  AssertEquals('E/X footer is level 1', 1, G.GroupInfo(gi).Level);
  AssertEquals('E/X footer key', 'X', G.GroupInfo(gi).Key);
  AssertTrue('E footer', G.IsGroupFooterRow(8, gi));
  AssertEquals('E footer is level 0', 0, G.GroupInfo(gi).Level);
  AssertEquals('E footer key', 'E', G.GroupInfo(gi).Key);
end;

{ Red if a footer is emitted for a group whose ancestor is collapsed. }
procedure TTyGridGroupsTest.TestNoFooterUnderACollapsedAncestor;
var
  G: TGroupGrid;
  gi: Integer;
begin
  G := NewTwoLevelGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumns([0, 2]);
  G.GroupFooters := gfAlways;
  AssertTrue('precondition: position 0 is E', G.IsGroupRow(0, gi));
  G.ToggleGroup(gi);
  AssertEquals('always: E collapsed shows its own footer only', 'GFGGdFF', Kinds(G));
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('when expanded: E collapsed has none', 'GGGdFF', Kinds(G));
end;

{ Red if gfAlways treats a collapsed group like gfWhenExpanded (no footer under it). }
procedure TTyGridGroupsTest.TestAlwaysShowsAFooterUnderACollapsedGroup;
var
  G: TGroupGrid;
  gi: Integer;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfAlways;
  G.IsGroupRow(0, gi);
  G.ToggleGroup(gi);
  AssertEquals('always: right under the collapsed heading', 'GFGddF', Kinds(G));
  AssertTrue('and it is A''s', G.IsGroupFooterRow(1, gi) and (G.GroupInfo(gi).Key = 'A'));
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('when expanded: none under a collapsed group', 'GGddF', Kinds(G));
end;

{ Red if footers are emitted with no aggregate anywhere, or if SetColumnAggregate does not
  rebuild the order when footers depend on it. }
procedure TTyGridGroupsTest.TestNoFooterWithoutAnAggregate;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.GroupFooters := gfAlways;
  AssertEquals('no aggregate, no footer', 'GdddGdd', Kinds(G));
  G.SetColumnAggregate(1, gagSum);
  AssertEquals('an aggregate brings them', 'GdddFGddF', Kinds(G));
  G.SetColumnAggregate(1, gagNone);
  AssertEquals('and taking it away removes them', 'GdddGdd', Kinds(G));
end;

{ Red if the column's own Aggregate property does not rebuild the order. }
procedure TTyGridGroupsTest.TestAColumnsAggregateBringsTheFooters;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('precondition: none', 'GdddGdd', Kinds(G));
  (G.Header.Columns.Items[1] as TTyGridColumn).Aggregate := gagSum;
  AssertEquals('the column property brings them', 'GdddFGddF', Kinds(G));
  (G.Header.Columns.Items[1] as TTyGridColumn).Aggregate := gagNone;
  AssertEquals('and removes them', 'GdddGdd', Kinds(G));
end;

{ Red if RenderGroupFooter is not called from the cell renderer, or draws the subtotals
  elsewhere than under their own column. }
procedure TTyGridGroupsTest.TestAFooterShowsEachSubtotalUnderItsColumn;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  r: TRect;
  p, c: Integer;

  function ColRect(ACol: Integer): TRect;
  begin
    Result := Rect(G.ColLeft(ACol), r.Top, G.ColLeft(ACol) + G.ColWidth(ACol), r.Bottom);
  end;

begin
  G := NewRegionGrid;
  G.ShowGroupSubtotals := False;      { the heading draws no subtotal of its own }
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  p := FirstPosOf(G, grkGroupFooter);
  r := G.RowRectAt(p);
  B := G.Render;
  try
    AssertTrue('ink under column 1', InkIn(B, ColRect(1)) > 5);
    for c in [0, 2, 3] do
      AssertEquals('no ink under column ' + IntToStr(c), 0, InkIn(B, ColRect(c)));
  finally
    B.Free;
  end;
  { Move the aggregate: the ink moves with it. }
  G.SetColumnAggregate(1, gagNone);
  G.SetColumnAggregate(3, gagCount);
  p := FirstPosOf(G, grkGroupFooter);
  r := G.RowRectAt(p);
  B := G.Render;
  try
    AssertTrue('ink under column 3', InkIn(B, ColRect(3)) > 5);
    AssertEquals('none left under column 1', 0, InkIn(B, ColRect(1)));
  finally
    B.Free;
  end;
  { And with no footers the same row is a data row's: the ink came from the footer. }
end;

{ Red if any of the paths that skip a heading row today stops skipping a footer row:
  the click, the cursor step, select all, find, the CSV export, the row number, the resize
  gesture. }
procedure TTyGridGroupsTest.TestAFooterIsNotACell;
var
  G: TGroupGrid;
  r: TRect;
  p, gi, c, rr, before: Integer;
  hit: TTyGridHit;
  sl: TStringList;
  B: TBGRABitmap;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  p := FirstPosOf(G, grkGroupFooter);
  AssertEquals('precondition: A''s footer at 4', 4, p);
  r := G.RowRectAt(p);

  { click }
  hit := G.HitAt(100, (r.Top + r.Bottom) div 2);
  AssertEquals('a footer is not a cell', Ord(ghpNowhere), Ord(hit.Part));
  G.Row := 0;
  before := G.DisplayRowCount;
  G.ClickAt(100, (r.Top + r.Bottom) div 2);
  AssertEquals('a click on a footer moves no cursor', 0, G.Row);
  AssertEquals('and collapses nothing', before, G.DisplayRowCount);

  { cursor step: from A's last row (data row 4, position 3) down lands on B's first row,
    over the footer and B's heading }
  G.Col := 1;
  G.Row := 4;
  G.PressKey(VK_DOWN);
  AssertEquals('the cursor steps over the footer', 1, G.Row);
  { from the very last data row, down stays: the last position is B's footer }
  G.Row := 3;
  G.PressKey(VK_DOWN);
  AssertEquals('the cursor does not go onto the last footer', 3, G.Row);

  { select all }
  G.SelectAll;
  AssertEquals('select all: the 5 rows x 4 columns', 20, G.SelectedCellCount);

  { find: the footer's "60" is no cell's text }
  AssertFalse('find does not find a footer''s subtotal',
    G.FindCell('60', False, False, c, rr));

  { export }
  sl := TStringList.Create;
  try
    sl.Text := G.SaveToCSVText(',');
    while (sl.Count > 0) and (sl[sl.Count - 1] = '') do sl.Delete(sl.Count - 1);
    AssertEquals('CSV: header + 5 data rows', 6, sl.Count);
  finally
    sl.Free;
  end;

  { row number: the footer's slot stays blank, a data row's does not }
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridIndicator { background: #FFFFFF; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }' +
    'TyGridGroupFooter { background: none; color: #000000; }');
  G.ShowIndicator := True;
  G.IndicatorWidth := 40;
  G.ShowRowNumbers := True;
  r := G.RowRectAt(p);
  B := G.Render;
  try
    AssertEquals('no number on a footer row', 0,
      InkIn(B, Rect(0, r.Top, G.IndicatorWidth, r.Bottom)));
    r := G.RowRectAt(1);
    AssertTrue('a data row has its number', InkIn(B, Rect(0, r.Top, G.IndicatorWidth, r.Bottom)) > 0);
  finally
    B.Free;
  end;

  { row-resize gesture on the footer's lower edge, in the row header slot }
  r := G.RowRectAt(p);
  FMinSizingRow := MaxInt;
  G.OnRowSizing := @HookRowSizing;
  G.PressMouseWithoutRelease(4, r.Bottom - 1);
  G.MoveMouseTo(4, r.Bottom + 40);
  G.ReleaseMouse(4, r.Bottom + 40);
  AssertTrue(Format('OnRowSizing never sees a negative row (saw %d)', [FMinSizingRow]),
    FMinSizingRow >= 0);
  AssertEquals('the footer keeps its height', r.Bottom - r.Top,
    G.RowRectAt(p).Bottom - G.RowRectAt(p).Top);
  AssertTrue('still a footer', G.IsGroupFooterRow(p, gi));
end;

{ Red if a footer is emitted for a group that no row reaches (it would point at a group
  that does not exist), or if an empty display order raises. }
procedure TTyGridGroupsTest.TestAFilterThatEmptiesAGroupLeavesNoFooter;
var
  G: TGroupGrid;
  gi: Integer;
  B: TBGRABitmap;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfAlways;
  G.SetColumnFilter(0, 'A');
  AssertEquals('only A and its footer', 'GdddF', Kinds(G));
  AssertTrue('the footer is A''s', G.IsGroupFooterRow(4, gi) and (G.GroupInfo(gi).Key = 'A'));
  AssertEquals('one group', 1, G.GroupCount);
  G.SetColumnFilter(0, 'nothing matches this');
  AssertEquals('nothing at all', '', Kinds(G));
  AssertEquals('no group', 0, G.GroupCount);
  B := G.Render;     { must not raise }
  B.Free;
end;

{ Red if gfAlways with every group collapsed drops a footer, shows one for an inner group,
  or indexes outside FGroups. }
procedure TTyGridGroupsTest.TestEveryGroupCollapsedUnderAlways;
var
  G: TGroupGrid;
  gi, p: Integer;
  B: TBGRABitmap;
begin
  G := NewTwoLevelGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumns([0, 2]);
  G.GroupFooters := gfAlways;
  G.CollapseAllGroups;
  AssertEquals('two headings, two footers', 'GFGF', Kinds(G));
  for p := 0 to G.DisplayRowCount - 1 do
    if G.RowKindAt(p, gi) <> grkData then
      AssertTrue('group index in range', (gi >= 0) and (gi < G.GroupCount));
  AssertTrue('E''s footer under E',
    G.IsGroupFooterRow(1, gi) and (G.GroupInfo(gi).Key = 'E'));
  AssertTrue('N''s footer under N',
    G.IsGroupFooterRow(3, gi) and (G.GroupInfo(gi).Key = 'N'));
  AssertTrue('out of range is a data kind with no group',
    (G.RowKindAt(G.DisplayRowCount, gi) = grkData) and (gi = -1));
  AssertTrue('negative too', (G.RowKindAt(-1, gi) = grkData) and (gi = -1));
  G.SelectAll;
  AssertEquals('nothing to select', 0, G.SelectedCellCount);
  G.PressKey(VK_DOWN);
  B := G.Render;
  B.Free;
end;

{ Red if the zebra fill reaches a footer row, or if a footer is not drawn when a frozen row
  sits above it. }
procedure TTyGridGroupsTest.TestFootersWithFrozenRowsAndZebra;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  r, d: TRect;
  p, gi: Integer;
begin
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridCellAlt { background: #00FF00; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }' +
    'TyGridGroupFooter { background: none; color: #000000; }');
  G := NewRegionGrid;
  G.AlternateRows := True;
  G.FixedRows := 1;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('order', 'GdddFGddF', Kinds(G));
  { footers at 4 and 8; the zebra paints odd positions: 1, 3, 5, 7 }
  p := G.DisplayRowCount - 1;
  AssertTrue('the last position is B''s footer', G.IsGroupFooterRow(p, gi));
  B := G.Render;
  try
    d := G.RowRectAt(3);
    d := Rect(G.ColLeft(2), d.Top, G.ColLeft(2) + G.ColWidth(2), d.Bottom);
    AssertTrue('precondition: an odd data row is striped', ColourIn(B, d, 0, 255, 0) > 50);
    r := G.RowRectAt(4);
    AssertEquals('A''s footer (even) is not striped', 0,
      ColourIn(B, Rect(0, r.Top, 400, r.Bottom), 0, 255, 0));
    AssertTrue('and shows its sum', InkIn(B, Rect(G.ColLeft(1), r.Top,
      G.ColLeft(1) + G.ColWidth(1), r.Bottom)) > 5);
  finally
    B.Free;
  end;
  { Now with a footer at an odd position: collapse A under gfAlways -> G F G d d F. }
  G.GroupFooters := gfAlways;
  G.IsGroupRow(0, gi);
  G.ToggleGroup(gi);
  AssertEquals('order after collapsing A', 'GFGddF', Kinds(G));
  B := G.Render;
  try
    r := G.RowRectAt(1);
    AssertEquals('an odd footer is not striped either', 0,
      ColourIn(B, Rect(0, r.Top, 400, r.Bottom), 0, 255, 0));
    AssertTrue('and shows A''s sum', InkIn(B, Rect(G.ColLeft(1), r.Top,
      G.ColLeft(1) + G.ColWidth(1), r.Bottom)) > 5);
  finally
    B.Free;
  end;
end;

{ Red if the footer band's count adds the footer rows (it counts display positions). }
procedure TTyGridGroupsTest.TestFootersDoNotChangeTheFooterBandCount;
var
  G: TGroupGrid;
  without: Double;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagCount);
  G.GroupByColumn(0);
  without := G.AggregateValue(1);
  G.GroupFooters := gfAlways;
  AssertEquals('precondition: footers are there', 'GdddFGddF', Kinds(G));
  AssertEquals('the count is what it was without footers', without, G.AggregateValue(1), 0);
end;

{ Red if GroupFooters is not published, or its stored default is not gfNone. }
procedure TTyGridGroupsTest.TestGroupFootersStreams;
var
  Src, Dst: TGroupHostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
begin
  Src := TGroupHostForm.CreateNew(nil);
  Dst := TGroupHostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'GroupHost1';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('the default is not written', 0, Pos('GroupFooters', Txt.DataString));

    Src.Grid.GroupFooters := gfAlways;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back', (Dst.FindComponent('Grid') as TTyStringGrid).GroupFooters = gfAlways);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ ==== G2: subtotals computed once (#272) ==== }

{ Red if GroupAggregateValue adds the group's rows up again on every paint (no cache). The
  cells are stored -- a grid fed by OnGetCellText keeps no subtotal (#272) -- and the reads
  are counted through the virtual GetCellText. }
procedure TTyGridGroupsTest.TestASecondPaintAsksNoCellOutsideTheView;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  r, outside, asked: Integer;
begin
  G := NewGrid;
  G.RowCount := 200;
  for r := 0 to 199 do
  begin
    G.Cells[0, r] := 'K' + IntToStr(r mod 4);
    G.Cells[1, r] := IntToStr(r);
  end;
  SetLength(G.ReadsPerRow, 200);
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  AssertEquals('four groups', 4, G.GroupCount);
  { K0 = 0 + 4 + ... + 196 }
  AssertEquals('K0''s sum', 4900, G.GroupAggregateValue(0, 1), 0);
  B := G.Render;
  B.Free;
  for r := 0 to 199 do G.ReadsPerRow[r] := 0;
  B := G.Render;
  B.Free;
  outside := 0;
  asked := 0;
  for r := 0 to 199 do
  begin
    if G.ReadsPerRow[r] > 0 then Inc(asked);
    { 300 px of 20 px rows: positions 0..15 are in view }
    if (G.DataPos(r) > 20) and (G.ReadsPerRow[r] > 0) then Inc(outside);
  end;
  AssertTrue('precondition: the second paint asks the rows in view', asked > 0);
  AssertEquals('the second paint asks no row outside the view', 0, outside);
end;

procedure TTyGridGroupsTest.HookVirtText(Sender: TObject; ACol, ARow: Integer;
  var AText: string);
begin
  if ACol = 0 then AText := Chr(Ord('A') + ARow mod 2)
  else if (ACol = 1) and (ARow <= High(FVirt)) then AText := FVirt[ARow]
  else AText := '';
end;

procedure TTyGridGroupsTest.HookCustomValue(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
begin
  AValue := FCustomValue;
end;

{ Red if a grid fed by OnGetCellText caches a group's subtotal: its host's data changes
  without the grid being told, and the footer band (AggregateValue) never caches there. }
procedure TTyGridGroupsTest.TestAVirtualGridKeepsNoSubtotal;
var
  G: TGroupGrid;
  i: Integer;
begin
  G := NewGrid;
  G.RowCount := 4;
  SetLength(FVirt, 4);
  for i := 0 to 3 do FVirt[i] := '1';
  G.OnGetCellText := @HookVirtText;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  AssertEquals('A = rows 0 and 2', 2, G.GroupAggregateValue(0, 1), 0);
  FVirt[0] := '100';                     { the host's data changed; the grid is not told }
  AssertEquals('the band follows', 103, G.AggregateValue(1), 0);
  AssertEquals('so does the group', 101, G.GroupAggregateValue(0, 1), 0);
end;

{ Red if a gagCustom subtotal is cached: the host answers what it likes whenever it is
  asked, and the band never caches gagCustom. }
procedure TTyGridGroupsTest.TestACustomSubtotalIsNotKept;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagCustom);
  G.OnAggregate := @HookCustomValue;
  G.GroupByColumn(0);
  FCustomValue := 1;
  AssertEquals('precondition', 1, G.GroupAggregateValue(0, 1), 0);
  AssertEquals('precondition: band', FormatFloat('0.##', 1), G.FooterText(1));
  FCustomValue := 2;
  AssertEquals('the band asks again', FormatFloat('0.##', 2), G.FooterText(1));
  AssertEquals('so does the group', 2, G.GroupAggregateValue(0, 1), 0);
  AssertEquals('and its text', FormatFloat('0.##', 2), G.GroupFooterText(0, 1));
end;

{ Red if CalcFooter(ACol) drops only the band's value of that column and not the groups',
  if CalcFooter(-1) leaves the groups', or if CalcFooter of another column drops them. }
procedure TTyGridGroupsTest.TestCalcFooterDropsTheColumnsSubtotals;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;                    { A: rows 0, 2, 4 = 10, 20, 30 }
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  AssertEquals('precondition', 60, G.GroupAggregateValue(0, 1), 0);
  G.HasOver := True;                     { row 0 now reads 110, and the grid is not told }
  G.OverCol := 1;
  G.OverRow := 0;
  G.OverText := '110';
  AssertEquals('precondition: kept until told', 60, G.GroupAggregateValue(0, 1), 0);
  G.CalcFooter(2);
  AssertEquals('another column: still kept', 60, G.GroupAggregateValue(0, 1), 0);
  G.CalcFooter(1);
  AssertEquals('CalcFooter(1) drops column 1''s subtotals', 160, G.GroupAggregateValue(0, 1), 0);
  G.OverText := '210';
  AssertEquals('precondition: kept again', 160, G.GroupAggregateValue(0, 1), 0);
  G.CalcFooter(-1);
  AssertEquals('CalcFooter(-1) drops them all', 260, G.GroupAggregateValue(0, 1), 0);
end;

{ Red if the cache outlives an edit of a member cell (InvalidateAggregates does not drop
  the group values). }
procedure TTyGridGroupsTest.TestSubtotalFollowsAnEdit;
var
  G: TGroupGrid;
  B1, B2: TBGRABitmap;
  r: TRect;
  x, y, diff: Integer;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  AssertEquals('A = 60', 60, G.GroupAggregateValue(0, 1), 0);
  B1 := G.Render;
  try
    G.Cells[1, 0] := '110';
    AssertEquals('A = 160 after the edit', 160, G.GroupAggregateValue(0, 1), 0);
    AssertTrue('and the text says so', Pos('160', G.GroupFooterText(0, 1)) > 0);
    B2 := G.Render;
    try
      r := G.RowRectAt(0);
      diff := 0;
      for y := r.Top to r.Bottom - 1 do
        for x := G.ColLeft(1) to G.ColLeft(1) + G.ColWidth(1) - 1 do
          if B1.GetPixel(x, y) <> B2.GetPixel(x, y) then Inc(diff);
      AssertTrue('the next render shows the new sum', diff > 0);
    finally
      B2.Free;
    end;
  finally
    B1.Free;
  end;
end;

{ Red if the cache is kept across a rebuild of the groups (a hidden row) or a change of the
  aggregate's kind, or if it is kept per group only (not per column). }
procedure TTyGridGroupsTest.TestSubtotalFollowsAFilterAndAKind;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  AssertEquals('A = 60', 60, G.GroupAggregateValue(0, 1), 0);
  G.HideRow(2);                         { A's 20 }
  AssertEquals('A without its 20', 40, G.GroupAggregateValue(0, 1), 0);
  G.SetColumnAggregate(1, gagMax);
  AssertEquals('A''s max', 30, G.GroupAggregateValue(0, 1), 0);
  (G.Header.Columns.Items[2] as TTyGridColumn).Aggregate := gagSum;
  G.Cells[2, 0] := '5';
  AssertEquals('a second column has its own value', 5, G.GroupAggregateValue(0, 2), 0);
  AssertEquals('the first is still its max', 30, G.GroupAggregateValue(0, 1), 0);
end;

{ Red if GroupAggregateValue answers from the groups of an order that is no longer valid
  (it did not call EnsureOrder): an edit keeps the groups as they are -- the order is not
  rebuilt under the user's eyes -- but once the order is dropped the next value is asked of
  the new groups. }
procedure TTyGridGroupsTest.TestAGroupValueIsAskedOfTheCurrentGroups;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  AssertEquals('A = 60', 60, G.GroupAggregateValue(0, 1), 0);
  G.Cells[0, 1] := 'A';       { B's 1 now says A }
  AssertEquals('an edit does not regroup', 60, G.GroupAggregateValue(0, 1), 0);
  G.Reorder;
  AssertEquals('the rebuilt A holds the 1', 61, G.GroupAggregateValue(0, 1), 0);
  { Fewer rows, the same two groups: red if a change of RowCount stops dropping the values
    (today both InvalidateOrder and BuildGroups drop them). }
  G.RowCount := 4;            { drops A's 30 }
  AssertEquals('after the row count shrinks', 31, G.GroupAggregateValue(0, 1), 0);
end;

{ ==== G3: the group's caption (#273, #277) ==== }

function TTyGridGroupsTest.NewLongKeyGrid: TGroupGrid;
var
  i: Integer;
begin
  Result := NewGrid;
  Result.Header.Columns.Items[2].Width := 160;
  Result.RowCount := 5;
  for i := 0 to 4 do
  begin
    Result.Cells[0, i] := 'Northern region';
    Result.Cells[3, i] := IntToStr(i + 1);
  end;
end;

procedure TTyGridGroupsTest.HookGroupText(Sender: TObject; AGroupIndex: Integer;
  var AText: string);
begin
  FTextSeen := AText;
  AText := 'X' + IntToStr(AGroupIndex);
end;

{ Red if the heading still stops its caption where the first subtotal column begins (with a
  count on column 0 that is before the caption even starts: no caption at all). }
procedure TTyGridGroupsTest.TestCaptionIsWholeWhenTheFirstColumnHasAnAggregate;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  r, box: TRect;
  x, y, right, start, w: Integer;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);
  G.GroupByColumn(0);
  r := G.RowRectAt(0);
  start := 4 + 12 + 6;          { the mark's indent, the mark, the gap: reading space }
  w := G.CaptionWidth(0);
  AssertTrue(Format('precondition: the caption (%d px) is wider than column 0', [w]),
    start + w > G.ColLeft(1));
  B := G.Render;
  try
    right := -1;
    for y := r.Top to r.Bottom - 1 do
      for x := start to G.ColLeft(3) - 1 do
        if B.GetPixel(x, y).red + B.GetPixel(x, y).green + B.GetPixel(x, y).blue < 400 then
          if x > right then right := x;
    box := Rect(start, r.Top, right + 1, r.Bottom);
    AssertTrue(Format('the caption''s ink goes past column 0 (to %d)', [box.Right]),
      box.Right > G.ColLeft(1));
    AssertTrue(Format('and ends where its measured width %d says (%d .. %d)',
      [w, box.Right, start + w]), Abs(box.Right - (start + w)) <= 3);
  finally
    B.Free;
  end;
end;

{ Red if a subtotal the caption lies over is still drawn under its column (it piles up on
  the caption) or is not added to the caption. }
procedure TTyGridGroupsTest.TestACoveredSubtotalMovesIntoTheCaption;
var
  G, Ref: TGroupGrid;
  BG, BR: TBGRABitmap;
  r: TRect;
  x, y, diff: Integer;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);
  G.SetColumnAggregate(3, gagSum);
  G.GroupByColumn(0);
  AssertEquals('the covered count is in the caption, the sum is not',
    'Northern region  (5) (' + rsGridCountPrefix + '5)', G.GroupCaption(0));
  { The same heading drawn from a grid whose column 0 has no aggregate and whose format
    writes that text itself: pixel for pixel the same row, or something piled up. }
  Ref := NewLongKeyGrid;
  Ref.SetColumnAggregate(3, gagSum);
  Ref.GroupRowFormat := '%s  (%d) (' + rsGridCountPrefix + '5)';
  Ref.GroupByColumn(0);
  AssertEquals('precondition: the same caption', G.GroupCaption(0), Ref.GroupCaption(0));
  BG := G.Render;
  BR := Ref.Render;
  try
    r := G.RowRectAt(0);
    diff := 0;
    for y := r.Top to r.Bottom - 1 do
      for x := 0 to 399 do
        if BG.GetPixel(x, y) <> BR.GetPixel(x, y) then Inc(diff);
    AssertEquals('nothing drawn under the caption but the caption', 0, diff);
    AssertTrue('the uncovered sum is still under column 3',
      InkIn(BG, Rect(G.ColLeft(3), r.Top, G.ColLeft(3) + G.ColWidth(3), r.Bottom)) > 5);
  finally
    BG.Free;
    BR.Free;
  end;
end;

{ Red if a subtotal clear of the caption is moved into it, or not drawn under its column. }
procedure TTyGridGroupsTest.TestAnUncoveredSubtotalStaysUnderItsColumn;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  r: TRect;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(2, gagSum);
  G.Cells[2, 0] := '7';
  G.GroupByColumn(0);
  AssertEquals('nothing added', 'A  (3)', G.GroupCaption(0));
  r := G.RowRectAt(0);
  B := G.Render;
  try
    AssertTrue('the sum is under column 2',
      InkIn(B, Rect(G.ColLeft(2), r.Top, G.ColLeft(2) + G.ColWidth(2), r.Bottom)) > 5);
  finally
    B.Free;
  end;
end;

{ Red if the layout is not worked out again after appending: the appended count makes the
  caption reach column 2, whose count must then join it (not be dropped, not be drawn). }
procedure TTyGridGroupsTest.TestAnAppendedSubtotalCanCoverTheNextColumn;
var
  G: TGroupGrid;
  start, wBase, wOne: Integer;
  one: string;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);
  G.SetColumnAggregate(2, gagCount);
  G.GroupByColumn(0);
  start := 4 + 12 + 6;
  one := 'Northern region  (5) (' + rsGridCountPrefix + '5)';
  wBase := G.HeadingTextWidth('Northern region  (5)');
  wOne := G.HeadingTextWidth(one);
  AssertTrue(Format('precondition: the bare caption (%d) stops short of column 2', [wBase]),
    start + wBase + 6 <= G.ColLeft(2));
  AssertTrue(Format('precondition: with one count appended (%d) it reaches column 2', [wOne]),
    start + wOne + 6 > G.ColLeft(2));
  AssertEquals('both counts end up in the caption',
    'Northern region  (5) (' + rsGridCountPrefix + '5, ' + rsGridCountPrefix + '5)',
    G.GroupCaption(0));
end;

{ Red if GroupRowFormat stops taking the two arguments it always took. }
procedure TTyGridGroupsTest.TestOldTwoArgumentFormatStillWorks;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  AssertEquals('the default', Format(rsGridGroupRow, ['A', 3]), G.GroupCaption(0));
  G.GroupRowFormat := '%s has %d';
  AssertEquals('a format of today', 'A has 3', G.GroupCaption(0));
  AssertEquals('and B', 'B has 2', G.GroupCaption(1));
  AssertEquals('GroupRowText says the same', 'A has 3', G.GroupRowText('A', 3));
end;

{ Red if argument 2 is not the grouped column's caption -- at each level its own column. }
procedure TTyGridGroupsTest.TestFormatCanNameTheColumn;
var
  G: TGroupGrid;
  gi: Integer;
begin
  G := NewTwoLevelGrid;
  (G.Header.Columns.Items[0] as TTyColumn).Text := 'Region';
  (G.Header.Columns.Items[2] as TTyColumn).Text := 'City';
  G.GroupRowFormat := '%2:s: %0:s (%1:d)';
  G.GroupByColumns([0, 2]);
  AssertEquals('outer', 'Region: E (3)', G.GroupCaption(0));
  AssertTrue('position 1 is E/X', G.IsGroupRow(1, gi));
  AssertEquals('inner', 'City: X (2)', G.GroupCaption(gi));
end;

{ Red if argument 3 is not every aggregated column's subtotal joined with ', ', or if a
  format that writes them itself still gets the covered ones appended. }
procedure TTyGridGroupsTest.TestFormatWithArgumentThreeAppendsNothing;
var
  G: TGroupGrid;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);
  G.SetColumnAggregate(3, gagSum);
  G.GroupRowFormat := '%0:s [%3:s]';
  G.GroupByColumn(0);
  AssertEquals('all subtotals, nothing appended',
    'Northern region [' + rsGridCountPrefix + '5, ' + rsGridSumPrefix + '15]',
    G.GroupCaption(0));
end;

{ Red if the group of empty values keeps an empty caption. }
procedure TTyGridGroupsTest.TestBlankKeyHasAName;
var
  G: TGroupGrid;
  i, blank: Integer;
begin
  G := NewRegionGrid;
  G.Cells[0, 1] := '';
  G.Cells[0, 3] := '';
  G.GroupByColumn(0);
  blank := -1;
  for i := 0 to G.GroupCount - 1 do
    if G.GroupInfo(i).Key = '' then blank := i;
  AssertTrue('there is a group of empty values', blank >= 0);
  AssertEquals('its caption names it', Format(rsGridGroupRow, [rsGridGroupBlank, 2]),
    G.GroupCaption(blank));
  AssertTrue('the name is not empty', rsGridGroupBlank <> '');
end;

{ Red if OnGetGroupText is not called, is called before the format, or does not decide. }
procedure TTyGridGroupsTest.TestOnGetGroupTextHasTheLastWord;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.OnGetGroupText := @HookGroupText;
  FTextSeen := '';
  AssertEquals('the event decides', 'X1', G.GroupCaption(1));
  AssertEquals('and it saw the formatted text', 'B  (2)', FTextSeen);
end;

{ ==== G4: formats (#275) and kinds (#276) of aggregate ==== }

procedure TTyGridGroupsTest.HookGroupFooterText(Sender: TObject; ACol, AGroupIndex: Integer;
  var AText: string);
begin
  if AText = '' then Exit;
  FTextSeen := FTextSeen + Format('%d/%d=%s;', [ACol, AGroupIndex, AText]);
  AText := '<' + AText + '>';
end;

procedure TTyGridGroupsTest.HookAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
  s: string;
begin
  s := '';
  for i := 0 to High(ARows) do s := s + IntToStr(ARows[i]) + ',';
  FAggLog := FAggLog + Format('%d/%d:%s;', [ACol, AGroupIndex, s]);
  AValue := 1000 + Length(ARows) + 0.5;      { says which rows it was given }
  AText := FAggText;
end;

procedure TTyGridGroupsTest.HookNodeLevel(Sender: TObject; ARow: Integer; var ALevel: Integer);
begin
  { 0: root, 1, 2: its children, 3: root, 4: its child }
  case ARow of
    1, 2, 4: ALevel := 1;
  else ALevel := 0;
  end;
end;

procedure TTyGridGroupsTest.HookHasChildren(Sender: TObject; ARow: Integer; var AHas: Boolean);
begin
  AHas := ARow in [0, 3];
end;

{ Red if FooterText ignores the column's AggregateFormat, or keeps the prefix with it. }
procedure TTyGridGroupsTest.TestAggregateFormatWritesTheFooterBand;
var
  G: TGroupGrid;
  c: TTyGridColumn;
begin
  G := NewRegionGrid;
  G.Cells[1, 0] := '1000.5';
  c := G.Header.Columns.Items[1] as TTyGridColumn;
  c.Aggregate := gagSum;
  AssertEquals('precondition: today''s text', rsGridSumPrefix + FormatFloat('0.##', 1053.5),
    G.FooterText(1));
  c.AggregateFormat := 'Total: #,##0.00';
  AssertEquals('the format writes it, without the prefix',
    FormatFloat('Total: #,##0.00', 1053.5), G.FooterText(1));
  c.Aggregate := gagCount;
  c.AggregateFormat := '0 "rows"';
  AssertEquals('a count too', FormatFloat('0 "rows"', 5), G.FooterText(1));
end;

{ Red if GroupFooterText ignores AggregateFormat (on the heading and on footer rows). }
procedure TTyGridGroupsTest.TestAggregateFormatWritesGroupRowsAndFooters;
var
  G: TGroupGrid;
  c: TTyGridColumn;
  B: TBGRABitmap;
  r: TRect;
  plain, formatted: Integer;
begin
  G := NewRegionGrid;
  c := G.Header.Columns.Items[1] as TTyGridColumn;
  c.Aggregate := gagSum;
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('precondition', rsGridSumPrefix + '60', G.GroupFooterText(0, 1));
  r := G.RowRectAt(FirstPosOf(G, grkGroupFooter, 0));
  B := G.Render;
  try
    plain := InkIn(B, Rect(G.ColLeft(1), r.Top, G.ColLeft(1) + G.ColWidth(1), r.Bottom));
  finally
    B.Free;
  end;
  c.AggregateFormat := '0.000';
  AssertEquals('formatted', FormatFloat('0.000', 60), G.GroupFooterText(0, 1));
  B := G.Render;
  try
    formatted := InkIn(B, Rect(G.ColLeft(1), r.Top, G.ColLeft(1) + G.ColWidth(1), r.Bottom));
  finally
    B.Free;
  end;
  AssertTrue(Format('the footer row draws the new text (%d vs %d)', [plain, formatted]),
    plain <> formatted);
end;

{ Red if an empty AggregateFormat changes the text of today. }
procedure TTyGridGroupsTest.TestEmptyAggregateFormatKeepsTodaysText;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.Cells[1, 0] := '10.256';
  G.SetColumnAggregate(1, gagAvg);
  G.SetColumnAggregate(2, gagCount);
  G.GroupByColumn(0);
  AssertEquals('band: prefix and 0.##', rsGridAvgPrefix + FormatFloat('0.##', 63.256 / 5),
    G.FooterText(1));
  AssertEquals('band count', rsGridCountPrefix + IntToStr(Round(G.AggregateValue(2))),
    G.FooterText(2));
  AssertEquals('group: prefix and 0.##', rsGridAvgPrefix + FormatFloat('0.##', 60.256 / 3),
    G.GroupFooterText(0, 1));
  AssertEquals('group count', rsGridCountPrefix + '3', G.GroupFooterText(0, 2));
end;

{ Red if OnGetGroupFooterText is not called with the computed text, the column and the
  group, or is not the last word -- on the heading, in the caption's argument 3. }
procedure TTyGridGroupsTest.TestOnGetGroupFooterTextHasTheLastWord;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.OnGetGroupFooterText := @HookGroupFooterText;
  FTextSeen := '';
  AssertEquals('the event decides', '<' + rsGridSumPrefix + '3>', G.GroupFooterText(1, 1));
  AssertEquals('it saw column, group and the computed text',
    '1/1=' + rsGridSumPrefix + '3;', FTextSeen);
  G.GroupRowFormat := '%0:s %3:s';
  AssertEquals('the caption''s subtotals are the event''s', 'A <' + rsGridSumPrefix + '60>',
    G.GroupCaption(0));
  AssertEquals('the footer band is not its business', rsGridSumPrefix + '63', G.FooterText(1));
end;

{ Red if AggregateFormat is not published, is written when empty, or is not copied by
  Assign. }
procedure TTyGridGroupsTest.TestAggregateFormatStreamsAndIsAssigned;
var
  Src, Dst: TGroupHostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
  c, d: TTyGridColumn;
begin
  Src := TGroupHostForm.CreateNew(nil);
  Dst := TGroupHostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'GroupHost2';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    Src.Grid.Header.Columns.Add;
    c := Src.Grid.Header.Columns.Add as TTyGridColumn;
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('empty is not written', 0, Pos('AggregateFormat', Txt.DataString));

    c.AggregateFormat := '#,##0.00';
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    d := (Dst.FindComponent('Grid') as TTyStringGrid).Header.Columns.Items[1] as TTyGridColumn;
    AssertEquals('read back', '#,##0.00', d.AggregateFormat);

    d := TTyGridColumn.Create(nil);
    try
      d.Assign(c);
      AssertEquals('Assign copies it', '#,##0.00', d.AggregateFormat);
    finally
      d.Free;
    end;
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if the column snapshot a delete keeps for its undo leaves AggregateFormat out. }
procedure TTyGridGroupsTest.TestAnUndoneColumnDeleteKeepsItsAggregateFormat;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  (G.Header.Columns.Items[1] as TTyGridColumn).AggregateFormat := '#,##0.0';
  G.DeleteColumn(1);
  AssertEquals('precondition: three columns', 3, G.Header.Columns.Count);
  G.Undo;
  AssertEquals('the column is back', 4, G.Header.Columns.Count);
  AssertEquals('with its format', '#,##0.0',
    (G.Header.Columns.Items[1] as TTyGridColumn).AggregateFormat);
end;

{ Red if gagCountDistinct or gagCountFilled count anything else than different trimmed
  non-empty texts / non-empty cells -- in the band and in a group. }
procedure TTyGridGroupsTest.TestKindsDifferOnOneColumn;
const
  V: array[0..5] of string = ('5', '5', 'x', '', '7', ' 5 ');
var
  G: TGroupGrid;
  i: Integer;
begin
  G := NewGrid;
  G.RowCount := 6;
  for i := 0 to 5 do
  begin
    G.Cells[0, i] := 'A';
    G.Cells[1, i] := V[i];
  end;
  G.Cells[0, 5] := 'B';
  G.SetColumnAggregate(1, gagSum);
  AssertEquals('sum', 22, G.AggregateValue(1), 0);
  G.SetColumnAggregate(1, gagCount);
  AssertEquals('count (rows)', 6, G.AggregateValue(1), 0);
  G.SetColumnAggregate(1, gagCountDistinct);
  AssertEquals('distinct: 5, x, 7', 3, G.AggregateValue(1), 0);
  G.SetColumnAggregate(1, gagCountFilled);
  AssertEquals('filled: all but the empty one', 5, G.AggregateValue(1), 0);

  G.GroupByColumn(0);                    { A: 5 5 x '' 7    B: ' 5 ' }
  G.SetColumnAggregate(1, gagCountDistinct);
  AssertEquals('A distinct', 3, G.GroupAggregateValue(0, 1), 0);
  AssertEquals('B distinct', 1, G.GroupAggregateValue(1, 1), 0);
  G.SetColumnAggregate(1, gagCountFilled);
  AssertEquals('A filled', 4, G.GroupAggregateValue(0, 1), 0);
  AssertEquals('B filled', 1, G.GroupAggregateValue(1, 1), 0);
  G.SetColumnAggregate(1, gagSum);
  AssertEquals('A sum', 17, G.GroupAggregateValue(0, 1), 0);
end;

{ Red if the two counts have no prefix of their own, or format like a sum (0.##). }
procedure TTyGridGroupsTest.TestDistinctAndFilledHaveTheirPrefixes;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(0, gagCountDistinct);
  G.SetColumnAggregate(1, gagCountFilled);
  AssertEquals('distinct', rsGridCountDistinctPrefix + '2', G.FooterText(0));
  AssertEquals('filled', rsGridCountFilledPrefix + '5', G.FooterText(1));
  AssertTrue('the prefixes differ', rsGridCountDistinctPrefix <> rsGridCountFilledPrefix);
  G.GroupByColumn(0);
  AssertEquals('group distinct', rsGridCountDistinctPrefix + '1', G.GroupFooterText(0, 0));
  AssertEquals('group filled', rsGridCountFilledPrefix + '3', G.GroupFooterText(0, 1));
end;

{ Red if OnAggregate is not called once for the band (group -1, the rows the band totals)
  and once per group with that group's rows, or if a non-empty AText is not shown as is. }
procedure TTyGridGroupsTest.TestCustomAggregateIsAskedForTheBandAndEachGroup;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagCustom);
  G.OnAggregate := @HookAggregate;
  FAggLog := '';
  FAggText := 'band!';
  AssertEquals('the band shows AText as is', 'band!', G.FooterText(1));
  AssertEquals('asked once, for -1, with every row', '1/-1:0,1,2,3,4,;', FAggLog);
  FAggLog := '';
  AssertEquals('AggregateValue is the value it answered', 1005.5, G.AggregateValue(1), 0);
  AssertEquals('from the same rows', '1/-1:0,1,2,3,4,;', FAggLog);
  G.GroupByColumn(0);
  FAggLog := '';
  FAggText := 'grp';
  AssertEquals('a group shows AText as is', 'grp', G.GroupFooterText(0, 1));
  AssertEquals('asked for group 0 with its rows', '1/0:0,2,4,;', FAggLog);
  FAggLog := '';
  G.GroupFooterText(1, 1);
  AssertEquals('and for group 1 with its rows', '1/1:1,3,;', FAggLog);
  AssertEquals('the value is what it answered', 1002.5, G.GroupAggregateValue(1, 1), 0);
end;

{ Red if an empty AText does not fall back to formatting AValue (no prefix of its own;
  AggregateFormat applies). }
procedure TTyGridGroupsTest.TestCustomAggregateValueIsFormattedLikeAnyOther;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagCustom);
  G.OnAggregate := @HookAggregate;
  FAggText := '';
  AssertEquals('band, default format', FormatFloat('0.##', 1005.5), G.FooterText(1));
  G.GroupByColumn(0);
  AssertEquals('group, default format', FormatFloat('0.##', 1003.5), G.GroupFooterText(0, 1));
  (G.Header.Columns.Items[1] as TTyGridColumn).AggregateFormat := '#,##0.000';
  AssertEquals('band, the column''s format', FormatFloat('#,##0.000', 1005.5), G.FooterText(1));
  AssertEquals('group, the column''s format', FormatFloat('#,##0.000', 1003.5),
    G.GroupFooterText(0, 1));
  G.OnAggregate := nil;
  AssertEquals('no event: nothing to show', '', G.GroupFooterText(0, 1));
end;

{ Red if the new values are not at the end of the enum (an ordinal stored by number would
  move), or a column's new kind does not survive streaming. }
procedure TTyGridGroupsTest.TestNewKindsAreAppendedAndStream;
var
  Src, Dst: TGroupHostForm;
  MS: TMemoryStream;
  k: TTyGridAggregate;
  c: TTyGridColumn;
begin
  AssertEquals('gagCount stays 5', 5, Ord(gagCount));
  AssertEquals('distinct', 6, Ord(gagCountDistinct));
  AssertEquals('filled', 7, Ord(gagCountFilled));
  AssertEquals('custom', 8, Ord(gagCustom));
  for k in [gagCountDistinct, gagCountFilled, gagCustom] do
  begin
    Src := TGroupHostForm.CreateNew(nil);
    Dst := TGroupHostForm.CreateNew(nil);
    MS := TMemoryStream.Create;
    try
      Src.Name := 'GroupHost3';
      Src.Grid := TTyStringGrid.Create(Src);
      Src.Grid.Name := 'Grid';
      Src.Grid.Parent := Src;
      c := Src.Grid.Header.Columns.Add as TTyGridColumn;
      c.Aggregate := k;
      MS.WriteComponent(Src);
      MS.Position := 0;
      MS.ReadComponent(Dst);
      c := (Dst.FindComponent('Grid') as TTyStringGrid).Header.Columns.Items[0] as TTyGridColumn;
      AssertTrue('read back ' + IntToStr(Ord(k)), c.Aggregate = k);
    finally
      MS.Free;
      Dst.Free;
      Src.Free;
    end;
  end;
end;

{ #288: the footer band totals every data row that passes the filter, whether a collapsed
  group or node hides it or not, and counts data rows only; OnAggregate's ARows for the band
  is that same set. Red if the band goes back to the rows on screen (FooterBandRows or
  AggregateValue walking the display order), or if its count counts heading rows. }
procedure TTyGridGroupsTest.TestFooterBandTotalsWithCollapsedGroupsAndNodes;
var
  G: TGroupGrid;
  gi, i: Integer;
begin
  G := NewRegionGrid;                     { A: 10 20 30   B: 1 2 }
  G.SetColumnAggregate(1, gagSum);
  G.SetColumnAggregate(2, gagCount);
  G.GroupByColumn(0);
  AssertEquals('expanded: every row', 63, G.AggregateValue(1), 0);
  AssertEquals('expanded: the five data rows, no heading', 5, G.AggregateValue(2), 0);
  G.IsGroupRow(0, gi);
  G.ToggleGroup(gi);                      { collapse A }
  AssertEquals('precondition: A is collapsed', 'GGdd', Kinds(G));
  AssertEquals('A collapsed: its rows are summed all the same', 63, G.AggregateValue(1), 0);
  AssertEquals('A collapsed: still five data rows', 5, G.AggregateValue(2), 0);
  G.GroupFooters := gfAlways;
  AssertEquals('footers do not count either', 5, G.AggregateValue(2), 0);
  G.SetColumnAggregate(3, gagCustom);
  G.OnAggregate := @HookAggregate;
  FAggLog := '';
  G.AggregateValue(3);
  AssertEquals('OnAggregate is given the same rows', '3/-1:0,2,4,1,3,;', FAggLog);
  G.HideRow(4);
  AssertEquals('a hidden row stays out, as before', 33, G.AggregateValue(1), 0);
  G.SetColumnFilter(0, 'B');
  AssertEquals('so does a filtered one', 3, G.AggregateValue(1), 0);

  G := NewGrid;
  G.RowCount := 5;
  for i := 0 to 4 do G.Cells[1, i] := IntToStr((i + 1) * 10);    { 10 20 30 40 50 }
  G.OnGetNodeLevel := @HookNodeLevel;
  G.OnGetHasChildren := @HookHasChildren;
  G.TreeColumn := 0;
  G.SetColumnAggregate(1, gagSum);
  G.SetColumnAggregate(2, gagCount);
  AssertEquals('tree expanded: every row', 150, G.AggregateValue(1), 0);
  G.ToggleNode(0);                        { hides rows 1 and 2 }
  AssertEquals('precondition: rows 1 and 2 are hidden', 3, G.DisplayRowCount);
  AssertEquals('node 0 collapsed: its children are summed all the same', 150,
    G.AggregateValue(1), 0);
  AssertEquals('and counted', 5, G.AggregateValue(2), 0);
  AssertEquals('the display order is left as it was', 3, G.DisplayRowCount);
  AssertEquals('row 3 still at position 1', 1, G.DataPos(3));

  { grouped and a tree column: grouping orders the rows, a collapsed node still hides }
  G.GroupByColumn(3);
  AssertEquals('grouped, node 0 collapsed: every row', 150, G.AggregateValue(1), 0);
  AssertEquals('grouped: five data rows', 5, G.AggregateValue(2), 0);
end;

{ ==== G5: a group key of the host's choosing (#278) ==== }

procedure TTyGridGroupsTest.HookGroupKey(Sender: TObject; ACol, ARow: Integer;
  var AKey: string);
begin
  Inc(FKeyCalls);
  FKeyLog := FKeyLog + Format('%d:%d,', [ACol, ARow]);
  if ACol = 0 then AKey := Copy(AKey, 1, 7)
  else if FKeyUpper then AKey := UpperCase(AKey);
end;

function TTyGridGroupsTest.NewDateGrid: TGroupGrid;
const
  D: array[0..4] of string = ('2026-03-05', '2026-01-31', '2026-03-01', '2026-02-20',
    '2026-01-10');
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 5;
  for i := 0 to 4 do
  begin
    Result.Cells[0, i] := D[i];
    Result.Cells[1, i] := IntToStr(i + 1);
  end;
end;

function TTyGridGroupsTest.KeysOf(G: TGroupGrid): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to G.GroupCount - 1 do
    Result := Result + G.GroupInfo(i).Key + '=' + IntToStr(G.GroupInfo(i).Count) + ' ';
end;

{ The data rows in display order, one digit each, headings as '|'. }
function TTyGridGroupsTest.DataOrder(G: TGroupGrid): string;
var
  p, d: Integer;
begin
  Result := '';
  for p := 0 to G.DisplayRowCount - 1 do
  begin
    d := G.DisplayRow(p);
    if d >= 0 then Result := Result + IntToStr(d) else Result := Result + '|';
  end;
end;

{ Red if the groups are cut by the cell's text and not by the key the event answers. }
procedure TTyGridGroupsTest.TestRowsWithTheSameKeyFormOneGroupThoughTheirCellsDiffer;
var
  G: TGroupGrid;
begin
  G := NewDateGrid;
  G.OnGetGroupKey := @HookGroupKey;
  G.GroupByColumn(0);
  AssertEquals('three months', '2026-01=2 2026-02=1 2026-03=2 ', KeysOf(G));
  AssertEquals('each month''s rows together', '|14|3|02', DataOrder(G));
  AssertEquals('the caption shows the key', Format(rsGridGroupRow, ['2026-01', 2]),
    G.GroupCaption(0));
end;

{ Red if the groups are not ordered by key as text, honouring SortIgnoreCase and the
  grid's sort direction. }
procedure TTyGridGroupsTest.TestGroupsAreOrderedByKey;
var
  G: TGroupGrid;
begin
  G := NewGrid;
  G.RowCount := 4;
  G.Cells[2, 0] := 'b'; G.Cells[2, 1] := 'A'; G.Cells[2, 2] := 'a'; G.Cells[2, 3] := 'B';
  FKeyUpper := False;
  G.OnGetGroupKey := @HookGroupKey;
  { keys as they arrive: b, A, a, B -- four groups minding case. }
  G.SortIgnoreCase := False;
  G.GroupByColumn(2);
  AssertEquals('case-sensitive: capitals first', 'A=1 B=1 a=1 b=1 ', KeysOf(G));
  { #289: ignoring case, a and A are one group (the sort treats them as equal), first key
    met names it; b and B likewise, after it }
  G.SortIgnoreCase := True;
  AssertEquals('ignoring case: two groups, a before b', 'A=2 b=2 ', KeysOf(G));
  FKeyUpper := True;
  G.Reorder;
  AssertEquals('upper-cased keys: two groups', 'A=2 B=2 ', KeysOf(G));
  G.SortByColumn(1, sdDescending);
  AssertEquals('the grid''s direction orders the groups', 'B=2 A=2 ', KeysOf(G));
end;

{ Red if the user's sort keys are dropped, or if the grouped column, sorted by the user,
  stops ordering the rows inside a group by their real value. }
procedure TTyGridGroupsTest.TestTheUsersSortStillOrdersInsideAGroup;
var
  G: TGroupGrid;
begin
  G := NewDateGrid;          { rows: 0 03-05, 1 01-31, 2 03-01, 3 02-20, 4 01-10 }
  G.OnGetGroupKey := @HookGroupKey;
  G.GroupByColumn(0);
  G.SortByColumn(0, sdAscending);
  AssertEquals('ascending: by date inside each month', '|41|3|20', DataOrder(G));
  G.SortByColumn(0, sdDescending);
  AssertEquals('descending: months and dates both', '|02|3|14', DataOrder(G));
  G.SortByColumn(1, sdDescending);     { the numbers: 1 2 3 4 5 }
  AssertEquals('another column orders inside a group', '|20|3|41', DataOrder(G));
end;

{ Red if the key is asked more than once per row and level in a rebuild, or asked again
  without one. }
procedure TTyGridGroupsTest.TestTheKeyIsAskedOncePerRow;
var
  G: TGroupGrid;
begin
  G := NewDateGrid;
  G.Cells[2, 0] := 'x'; G.Cells[2, 1] := 'y'; G.Cells[2, 2] := 'x';
  G.Cells[2, 3] := 'y'; G.Cells[2, 4] := 'x';
  G.OnGetGroupKey := @HookGroupKey;
  G.GroupByColumns([0, 2]);
  FKeyCalls := 0;
  FKeyLog := '';
  G.Reorder;
  AssertEquals('display positions', 12, G.DisplayRowCount);
  AssertEquals('five rows, two levels: ten asks', 10, FKeyCalls);
  AssertTrue('each row asked for both columns',
    (Pos('0:3,', FKeyLog) > 0) and (Pos('2:3,', FKeyLog) > 0));
  FKeyCalls := 0;
  G.DisplayRowCount;
  G.GroupCaption(0);
  AssertEquals('no rebuild, no ask', 0, FKeyCalls);
end;

{ Red if a grid without the event groups or orders differently than before. }
procedure TTyGridGroupsTest.TestWithoutTheEventNothingChanges;
var
  G: TGroupGrid;
begin
  G := NewDateGrid;
  G.GroupByColumn(0);
  AssertEquals('one group per date, in date order',
    '2026-01-10=1 2026-01-31=1 2026-02-20=1 2026-03-01=1 2026-03-05=1 ', KeysOf(G));
  AssertEquals('order', '|4|1|3|2|0', DataOrder(G));
  G.SortByColumn(1, sdDescending);
  AssertEquals('the grid''s direction orders the groups', '|0|2|3|1|4', DataOrder(G));
end;

{ ==== G6: expanding and collapsing groups from code, with events (#279) ==== }

procedure TTyGridGroupsTest.HookGroupExpanding(Sender: TObject; AGroupIndex: Integer;
  var AAllow: Boolean);
var
  G: TGroupGrid;
begin
  G := Sender as TGroupGrid;
  FGroupLog := FGroupLog + 'E?' + G.GroupInfo(AGroupIndex).Key + ';';
  if G.GroupInfo(AGroupIndex).Key = FRefuseKey then AAllow := False;
  if FInsertOnExpand then
  begin
    FInsertOnExpand := False;
    G.RowCount := G.RowCount + 1;
    G.Cells[0, G.RowCount - 1] := '0';   { sorts before every other key }
  end;
end;

procedure TTyGridGroupsTest.HookGroupCollapsing(Sender: TObject; AGroupIndex: Integer;
  var AAllow: Boolean);
var
  G: TGroupGrid;
begin
  G := Sender as TGroupGrid;
  FGroupLog := FGroupLog + 'C?' + G.GroupInfo(AGroupIndex).Key + ';';
  if G.GroupInfo(AGroupIndex).Key = FRefuseKey then AAllow := False;
end;

procedure TTyGridGroupsTest.HookGroupExpanded(Sender: TObject; AGroupIndex: Integer);
var
  G: TGroupGrid;
begin
  G := Sender as TGroupGrid;
  FGroupLog := FGroupLog + 'E!' + G.GroupInfo(AGroupIndex).Key + ';';
  if G.GroupInfo(AGroupIndex).Collapsed then FEdCheck := FEdCheck + 'stale;';
  FEdCheck := FEdCheck + IntToStr(AGroupIndex) + '@' + IntToStr(G.DisplayRowCount) + ';';
end;

procedure TTyGridGroupsTest.HookGroupCollapsed(Sender: TObject; AGroupIndex: Integer);
var
  G: TGroupGrid;
begin
  G := Sender as TGroupGrid;
  FGroupLog := FGroupLog + 'C!' + G.GroupInfo(AGroupIndex).Key + ';';
  if not G.GroupInfo(AGroupIndex).Collapsed then FEdCheck := FEdCheck + 'stale;';
  FEdCheck := FEdCheck + IntToStr(AGroupIndex) + '@' + IntToStr(G.DisplayRowCount) + ';';
end;

procedure TTyGridGroupsTest.WatchGroups(G: TGroupGrid);
begin
  G.OnGroupExpanding := @HookGroupExpanding;
  G.OnGroupCollapsing := @HookGroupCollapsing;
  G.OnGroupExpanded := @HookGroupExpanded;
  G.OnGroupCollapsed := @HookGroupCollapsed;
  FGroupLog := '';
  FEdCheck := '';
  FRefuseKey := #1;
  FInsertOnExpand := False;
end;

{ The collapsed groups, in group order, each as its ancestors' keys and its own with '/'
  between levels (an outer group comes before the groups inside it). }
function TTyGridGroupsTest.CollapsedKeys(G: TGroupGrid): string;
var
  i, j, lvl: Integer;
  s: string;
begin
  Result := '';
  for i := 0 to G.GroupCount - 1 do
    if G.GroupInfo(i).Collapsed then
    begin
      s := G.GroupInfo(i).Key;
      lvl := G.GroupInfo(i).Level;
      for j := i - 1 downto 0 do
        if G.GroupInfo(j).Level = lvl - 1 then
        begin
          s := G.GroupInfo(j).Key + '/' + s;
          Dec(lvl);
          if lvl = 0 then Break;
        end;
      Result := Result + s + ' ';
    end;
end;

{ Red if ExpandGroup does nothing, or expands more than the one group. }
procedure TTyGridGroupsTest.TestExpandGroupExpandsOnlyThatGroup;
var
  G: TGroupGrid;
begin
  G := NewTwoLevelGrid;                 { groups: 0 E, 1 E/X, 2 E/Y, 3 N, 4 N/X }
  G.GroupByColumns([0, 2]);
  G.CollapseAllGroups;
  AssertEquals('precondition', 'E E/X E/Y N N/X ', CollapsedKeys(G));
  G.ExpandGroup(0);
  AssertEquals('only E', 'E/X E/Y N N/X ', CollapsedKeys(G));
  AssertEquals('E shows its two collapsed groups', 'GGGG', Kinds(G));
  G.ExpandGroup(-1);
  G.ExpandGroup(99);
  AssertEquals('out of range: nothing', 'E/X E/Y N N/X ', CollapsedKeys(G));
end;

{ Red if CollapseGroup does nothing, or collapses more than the one group. }
procedure TTyGridGroupsTest.TestCollapseGroupCollapsesOnlyThatGroup;
var
  G: TGroupGrid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.CollapseGroup(2);
  AssertEquals('only E/Y', 'E/Y ', CollapsedKeys(G));
  G.CollapseGroup(2);
  AssertEquals('again: still collapsed, not toggled', 'E/Y ', CollapsedKeys(G));
end;

{ Red if ExpandGroupsToLevel does not leave the groups below ALevel expanded and the rest
  collapsed. }
procedure TTyGridGroupsTest.TestExpandGroupsToLevel;
var
  G: TGroupGrid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.ExpandGroupsToLevel(0);
  AssertEquals('0: every group collapsed', 'E E/X E/Y N N/X ', CollapsedKeys(G));
  AssertEquals('0: two headings', 'GG', Kinds(G));
  G.ExpandGroupsToLevel(1);
  AssertEquals('1: the outer level open', 'E/X E/Y N/X ', CollapsedKeys(G));
  AssertEquals('1: every heading, no row', 'GGGGG', Kinds(G));
  G.ExpandGroupsToLevel(2);
  AssertEquals('2: everything open', '', CollapsedKeys(G));
  G.ExpandGroupsToLevel(1);
  AssertEquals('back to 1 collapses the inner level', 'E/X E/Y N/X ', CollapsedKeys(G));
end;

{ Red if a refused expansion still expands, or stops the others in the same call. }
procedure TTyGridGroupsTest.TestExpandingCanBeRefused;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseAllGroups;
  WatchGroups(G);
  FRefuseKey := 'A';
  G.ExpandAllGroups;
  AssertEquals('A refused, B expanded', 'A ', CollapsedKeys(G));
  AssertEquals('A asked, B asked and done', 'E?A;E?B;E!B;', FGroupLog);
end;

{ Red if a refused collapse still collapses, or stops the others in the same call. }
procedure TTyGridGroupsTest.TestCollapsingCanBeRefused;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  WatchGroups(G);
  FRefuseKey := 'A';
  G.CollapseAllGroups;
  AssertEquals('B collapsed, A not', 'B ', CollapsedKeys(G));
  AssertEquals('A asked, B asked and done', 'C?A;C?B;C!B;', FGroupLog);
  FGroupLog := '';
  G.CollapseGroup(0);
  AssertEquals('a single refused one stays', 'B ', CollapsedKeys(G));
  AssertEquals('asked, not done', 'C?A;', FGroupLog);
end;

{ Red if a group that does not change gets events, or a changed one gets them twice. }
procedure TTyGridGroupsTest.TestEventsFireOncePerChangedGroup;
var
  G: TGroupGrid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.CollapseGroup(1);
  G.CollapseGroup(3);
  G.CollapseGroup(4);
  WatchGroups(G);
  G.ExpandAllGroups;
  AssertEquals('three pairs', 'E?X;E?N;E?X;E!X;E!N;E!X;', FGroupLog);
  AssertEquals('all open', '', CollapsedKeys(G));
end;

{ Red if a call that changes nothing fires an event. }
procedure TTyGridGroupsTest.TestNoEventWhenNothingChanges;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  WatchGroups(G);
  G.ExpandGroup(0);
  G.ExpandAllGroups;
  G.ExpandGroupsToLevel(5);
  AssertEquals('nothing was collapsed: no event', '', FGroupLog);
  G.CollapseAllGroups;
  FGroupLog := '';
  G.CollapseGroup(1);
  G.CollapseAllGroups;
  G.ExpandGroupsToLevel(0);
  AssertEquals('everything was collapsed: no event', '', FGroupLog);
end;

{ Red if a done event fires before the order is rebuilt for the whole call (the grid would
  still show the old state), or between the asks. }
procedure TTyGridGroupsTest.TestDoneEventsComeAfterTheRebuild;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  WatchGroups(G);
  G.CollapseAllGroups;
  AssertEquals('both asked, then both done', 'C?A;C?B;C!A;C!B;', FGroupLog);
  AssertEquals('each done event sees both collapsed: 2 positions', '0@2;1@2;', FEdCheck);
end;

{ Red if a click on a heading toggles it without the events. }
procedure TTyGridGroupsTest.TestAClickOnAGroupRowFiresTheEvents;
var
  G: TGroupGrid;
  r: TRect;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  WatchGroups(G);
  r := G.RowRectAt(0);
  G.ClickAt(100, (r.Top + r.Bottom) div 2);
  AssertEquals('collapsed with its events', 'C?A;C!A;', FGroupLog);
  AssertEquals('A collapsed', 'A ', CollapsedKeys(G));
  FRefuseKey := 'A';
  FGroupLog := '';
  G.ClickAt(100, (r.Top + r.Bottom) div 2);
  AssertEquals('a refused click', 'E?A;', FGroupLog);
  AssertEquals('A still collapsed', 'A ', CollapsedKeys(G));
end;

{ Red if ToggleGroup changes the state without the events. }
procedure TTyGridGroupsTest.TestToggleGroupFiresTheEvents;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  WatchGroups(G);
  G.ToggleGroup(1);
  G.ToggleGroup(1);
  AssertEquals('collapsed then expanded', 'C?B;C!B;E?B;E!B;', FGroupLog);
end;

{ Red if the done event is given the group's index from before the rebuild: here the
  expanding event adds a row whose key sorts first, so a new group 0 comes in and B moves
  from 1 to 2. (Collapsing alone renumbers nothing in this grid -- every group keeps its
  index whatever is collapsed -- so a host's change is what moves them.) }
procedure TTyGridGroupsTest.TestTheIndexInTheEventIsTheGroupsNewIndex;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(1);
  WatchGroups(G);
  FInsertOnExpand := True;
  G.ExpandGroup(1);
  AssertEquals('three groups now', 3, G.GroupCount);
  AssertEquals('B is group 2', 'B', G.GroupInfo(2).Key);
  AssertEquals('asked for B, done for B', 'E?B;E!B;', FGroupLog);
  AssertEquals('done with B''s new index', '2@', Copy(FEdCheck, 1, 2));
  AssertFalse('and B is expanded', G.GroupInfo(2).Collapsed);
end;

{ ==== review fixes: a host that changes the grid from inside an event (#276) ==== }

procedure TTyGridGroupsTest.Reenter(AAction: Integer; const AIn: string);
begin
  FReenter := AAction;
  FReenterIn := AIn;
  FReenterDone := False;
  FStale := '';
  FRowsSeen := '';
  FGroupLog := '';
end;

procedure TTyGridGroupsTest.DoReenter(G: TGroupGrid; const AFrom: string);
begin
  if FReenterDone or (AFrom <> FReenterIn) then Exit;
  FReenterDone := True;
  case FReenter of
    1: G.Cells[3, 0] := 'x';
    2: G.RowCount := G.RowCount + 1;
    3: G.GroupByColumn(2);
    4: G.UngroupRows;
    5: G.GroupCount;
    6: G.Cells[1, 0] := '110';
    7: begin
         G.Cells[1, 0] := '110';
         G.GroupAggregateValue(0, 1);
       end;
    8: G.SetColumnFilter(0, 'A');
  end;
end;

procedure TTyGridGroupsTest.CheckIndex(Sender: TObject; AGroupIndex: Integer);
var
  G: TGroupGrid;
begin
  G := Sender as TGroupGrid;
  { an ungrouped grid has no group at all; a grouped one only 0 .. GroupCount - 1 }
  if (Length(G.GroupColumns) = 0) or (AGroupIndex < 0) or (AGroupIndex >= G.GroupCount) then
    FStale := FStale + IntToStr(AGroupIndex) + ';';
end;

procedure TTyGridGroupsTest.HookReenterAggregate(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
  first: Boolean;
begin
  first := not FReenterDone;
  DoReenter(Sender as TGroupGrid, 'agg');
  { the rows are read after the change: they must still be the ones the grid passed }
  if first then
    for i := 0 to High(ARows) do FRowsSeen := FRowsSeen + IntToStr(ARows[i]) + ',';
  AValue := 7;
end;

procedure TTyGridGroupsTest.HookReenterFooterText(Sender: TObject; ACol, AGroupIndex: Integer;
  var AText: string);
begin
  CheckIndex(Sender, AGroupIndex);
  DoReenter(Sender as TGroupGrid, 'foot');
end;

procedure TTyGridGroupsTest.HookReenterGroupText(Sender: TObject; AGroupIndex: Integer;
  var AText: string);
begin
  CheckIndex(Sender, AGroupIndex);
  DoReenter(Sender as TGroupGrid, 'text');
  AText := 'host';
end;

procedure TTyGridGroupsTest.HookReenterKey(Sender: TObject; ACol, ARow: Integer;
  var AKey: string);
begin
  Inc(FKeyCalls);
  DoReenter(Sender as TGroupGrid, 'key');
end;

procedure TTyGridGroupsTest.HookReenterCollapsing(Sender: TObject; AGroupIndex: Integer;
  var AAllow: Boolean);
begin
  FGroupLog := FGroupLog + 'C?' + IntToStr(AGroupIndex) + ';';
  CheckIndex(Sender, AGroupIndex);
  DoReenter(Sender as TGroupGrid, 'ing');
end;

procedure TTyGridGroupsTest.HookReenterCollapsed(Sender: TObject; AGroupIndex: Integer);
begin
  FGroupLog := FGroupLog + 'C!' + IntToStr(AGroupIndex) + ';';
  CheckIndex(Sender, AGroupIndex);
  DoReenter(Sender as TGroupGrid, 'ed');
end;

procedure TTyGridGroupsTest.HookReenterRead(G: TGroupGrid; ACol, ARow: Integer);
begin
  if (ACol = 1) and (ARow = FReenterRow) then DoReenter(G, 'read');
end;

{ Red if GroupAggregate writes its cache slot after OnAggregate without asking whether that
  cache still exists (a cell write empties it: an access violation), or passes the host a
  group's rows that a regrouping inside the event frees. }
procedure TTyGridGroupsTest.TestOnAggregateMayChangeTheGrid;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  a: Integer;
begin
  for a := 1 to 5 do
  begin
    G := NewRegionGrid;
    G.SetColumnAggregate(1, gagCustom);
    G.OnAggregate := @HookReenterAggregate;
    G.GroupByColumn(0);
    AssertEquals('precondition: B is group 1', 'B', G.GroupInfo(1).Key);
    Reenter(a, 'agg');
    AssertEquals(Format('action %d: the value the host answered', [a]), 7,
      G.GroupAggregateValue(1, 1), 0);
    AssertEquals(Format('action %d: ARows are still B''s rows', [a]), '1,3,', FRowsSeen);
    B := G.Render;
    B.Free;
  end;
end;

{ Red if a subtotal worked out while a read of a cell changed the grid is written into the
  cache that change emptied (an access violation), or is kept after it (the next question
  would not see the edit). }
procedure TTyGridGroupsTest.TestACellReadThatChangesTheGridLeavesTheCacheAlone;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  a: Integer;
begin
  for a := 1 to 7 do
  begin
    G := NewRegionGrid;                  { A: rows 0, 2, 4 = 10, 20, 30 }
    G.SetColumnAggregate(1, gagSum);
    G.GroupByColumn(0);
    Reenter(a, 'read');
    FReenterRow := 4;                    { A's last row: rows 0 and 2 are read already }
    G.ReadHook := @HookReenterRead;
    AssertEquals(Format('action %d: worked out over the rows it read', [a]), 60,
      G.GroupAggregateValue(0, 1), 0);
    AssertTrue(Format('action %d: precondition: the change was made', [a]), FReenterDone);
    G.ReadHook := nil;
    { 7: the value the host's own question cached is not overwritten by the older one }
    if a in [6, 7] then
      AssertEquals(Format('action %d: the next question sees the edit made during the last',
        [a]), 160, G.GroupAggregateValue(0, 1), 0);
    B := G.Render;
    B.Free;
  end;
end;

{ Red if GroupFooterText calls OnGetGroupFooterText with a group index OnAggregate's host
  has just unmade, or if a loop over the columns (joining, covering, drawing) goes on asking
  with an index OnGetGroupFooterText's host has unmade. }
procedure TTyGridGroupsTest.TestOnGetGroupFooterTextIsNotGivenAStaleIndex;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  a: Integer;
begin
  for a := 3 to 4 do
  begin
    G := NewRegionGrid;
    G.SetColumnAggregate(1, gagCustom);
    G.OnAggregate := @HookReenterAggregate;
    G.OnGetGroupFooterText := @HookReenterFooterText;
    G.GroupByColumn(0);
    G.GroupCount;
    Reenter(a, 'agg');
    G.GroupFooterText(1, 1);
    AssertEquals(Format('action %d in OnAggregate: no stale index given', [a]), '', FStale);
  end;
  for a := 3 to 4 do
  begin
    G := NewRegionGrid;
    G.SetColumnAggregate(1, gagSum);
    G.SetColumnAggregate(3, gagSum);
    G.OnGetGroupFooterText := @HookReenterFooterText;
    G.GroupByColumn(0);
    G.GroupFooters := gfWhenExpanded;
    G.GroupCount;
    Reenter(a, 'foot');
    B := G.Render;
    B.Free;
    AssertTrue('precondition: the change was made', FReenterDone);
    AssertEquals(Format('action %d in OnGetGroupFooterText: no stale index given', [a]), '',
      FStale);
  end;
end;

{ Red if the caption's layout goes on asking for the subtotals of a group index
  OnGetGroupText's host has just unmade, or raises. }
procedure TTyGridGroupsTest.TestOnGetGroupTextMayChangeTheGrid;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  a: Integer;
begin
  for a := 1 to 5 do
  begin
    G := NewRegionGrid;
    G.SetColumnAggregate(1, gagSum);
    G.SetColumnAggregate(3, gagSum);
    G.OnGetGroupText := @HookReenterGroupText;
    G.OnGetGroupFooterText := @HookReenterFooterText;
    G.GroupByColumn(0);
    G.GroupCount;
    Reenter(a, 'text');
    AssertEquals(Format('action %d: the host''s text', [a]), 'host', G.GroupCaption(1));
    AssertEquals(Format('action %d: no stale index given', [a]), '', FStale);
    B := G.Render;
    B.Free;
    AssertEquals(Format('action %d: none in a paint either', [a]), '', FStale);
  end;
end;

{ Red if OrderByGroupKeys stores the host's answer where a rebuild inside the event moved
  the arrays, reads the grouped columns after the host changed them, lets a question for the
  order inside the event start a second build, or keeps an order built before the change. }
procedure TTyGridGroupsTest.TestOnGetGroupKeyMayChangeTheGrid;
const
  Want: array[1..8] of Integer = (7, 9, 6, 5, 7, 0, 0, 4);
var
  G: TGroupGrid;
  B: TBGRABitmap;
  a: Integer;
begin
  for a := 1 to 8 do
  begin
    if a in [6, 7] then Continue;
    G := NewRegionGrid;
    G.OnGetGroupKey := @HookReenterKey;
    G.GroupByColumn(0);
    G.GroupCount;
    Reenter(a, 'key');
    FKeyCalls := 0;
    G.Reorder;
    G.DisplayRowCount;
    AssertTrue('precondition: the change was made', FReenterDone);
    { a question for the order inside the event is answered without a second build: the
      five rows are asked once, not once more by a build nested in the first }
    if a = 5 then AssertEquals('asked once per row', 5, FKeyCalls);
    AssertEquals(Format('action %d: the order the grid has after the change', [a]), Want[a],
      G.DisplayRowCount);
    B := G.Render;
    B.Free;
  end;
end;

{ Red if ChangeGroups goes on with paths of a grouping the host replaced inside an asking
  event (the new group of the same name gets collapsed, and its events), or tells a done
  event about a group after the host ungrouped. }
procedure TTyGridGroupsTest.TestAGroupEventMayChangeTheGrid;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  a, i: Integer;
begin
  for a := 1 to 5 do
  begin
    G := NewRegionGrid;
    for i := 0 to 4 do G.Cells[2, i] := 'A';    { regrouped by column 2: one group 'A' }
    G.GroupByColumn(0);
    G.OnGroupCollapsing := @HookReenterCollapsing;
    G.OnGroupCollapsed := @HookReenterCollapsed;
    G.GroupCount;
    Reenter(a, 'ing');
    G.CollapseAllGroups;
    AssertEquals(Format('action %d in the asking event: no stale index given', [a]), '',
      FStale);
    if a in [3, 4] then
      AssertEquals(Format('action %d: nothing more after the grouping changed', [a]),
        'C?0;', FGroupLog);
    if a = 3 then
      AssertFalse('the new group A was not asked about: it stays open',
        G.GroupInfo(0).Collapsed);
    B := G.Render;
    B.Free;
  end;
  for a := 3 to 4 do
  begin
    G := NewRegionGrid;
    G.GroupByColumn(0);
    G.OnGroupCollapsing := @HookReenterCollapsing;
    G.OnGroupCollapsed := @HookReenterCollapsed;
    G.GroupCount;
    Reenter(a, 'ed');
    G.CollapseAllGroups;
    AssertEquals(Format('action %d in a done event: no more done events', [a]),
      'C?0;C?1;C!0;', FGroupLog);
    AssertEquals(Format('action %d: no stale index given', [a]), '', FStale);
  end;
end;

{ ==== review fixes: group identity (#289) ==== }

{ Red if BuildGroups cuts groups by exact text while the sort treats keys that differ only in
  case as equal (rows a, A, a gave three groups, two of them named a), or if a grid that
  minds case puts a and A in one group. }
procedure TTyGridGroupsTest.TestRowsTheSortTreatsAsEqualFormOneGroup;
var
  G: TGroupGrid;
begin
  G := NewGrid;
  G.RowCount := 3;
  G.Cells[0, 0] := 'a'; G.Cells[0, 1] := 'A'; G.Cells[0, 2] := 'a';
  G.SetColumnAggregate(1, gagCount);
  G.GroupByColumn(0);                    { SortIgnoreCase is on by default }
  AssertEquals('one group, captioned with the first key met', 'a=3 ', KeysOf(G));
  AssertEquals('its subtotal counts all three', 3, G.GroupAggregateValue(0, 1), 0);

  G := NewGrid;
  G.RowCount := 3;
  G.SortIgnoreCase := False;
  G.Cells[0, 0] := 'a'; G.Cells[0, 1] := 'A'; G.Cells[0, 2] := 'a';
  G.GroupByColumn(0);
  AssertEquals('minding case: two groups', 'A=1 a=2 ', KeysOf(G));

  { with the host's keys, the same rule }
  G := NewGrid;
  G.RowCount := 3;
  G.Cells[2, 0] := 'a'; G.Cells[2, 1] := 'A'; G.Cells[2, 2] := 'a';
  FKeyUpper := False;
  G.OnGetGroupKey := @HookGroupKey;
  G.GroupByColumn(2);
  AssertEquals('host keys ignoring case: one group', 'a=3 ', KeysOf(G));
end;

{ Red if SortIgnoreCase changed on a grouped grid that has no sort key of the user's leaves
  the order (and so the groups) as they were (ReapplySort used to stop without keys). }
procedure TTyGridGroupsTest.TestSortIgnoreCaseRegroupsAGridWithoutSortKeys;
var
  G: TGroupGrid;
begin
  G := NewGrid;
  G.RowCount := 3;
  G.Cells[0, 0] := 'a'; G.Cells[0, 1] := 'A'; G.Cells[0, 2] := 'a';
  G.GroupByColumn(0);
  AssertEquals('precondition: one group', 1, G.GroupCount);
  G.SortIgnoreCase := False;
  AssertEquals('minding case now: two groups', 'A=1 a=2 ', KeysOf(G));
  G.SortIgnoreCase := True;
  AssertEquals('and back to one', 1, G.GroupCount);
end;

{ Red if the collapsed state is kept in a list that ignores case (a default TStringList)
  while the groups mind it: collapsing A collapsed a too, and only A had events. }
procedure TTyGridGroupsTest.TestGroupsThatDifferInCaseCollapseApart;
var
  G: TGroupGrid;
begin
  G := NewGrid;
  G.RowCount := 4;
  G.SortIgnoreCase := False;
  G.Cells[0, 0] := 'A'; G.Cells[0, 1] := 'A'; G.Cells[0, 2] := 'a'; G.Cells[0, 3] := 'a';
  G.GroupByColumn(0);
  AssertEquals('precondition', 'A=2 a=2 ', KeysOf(G));
  WatchGroups(G);
  G.CollapseGroup(0);
  AssertEquals('only A', 'A ', CollapsedKeys(G));
  AssertEquals('A''s events', 'C?A;C!A;', FGroupLog);
  FGroupLog := '';
  G.ExpandAllGroups;
  AssertEquals('expanding all expands A only: a was never collapsed', 'E?A;E!A;', FGroupLog);
  { ignoring case, the two are one group and one state }
  G.SortIgnoreCase := True;
  G.CollapseGroup(0);
  AssertEquals('one group', 'A=4 ', KeysOf(G));
  AssertEquals('collapsed', 'A ', CollapsedKeys(G));
end;

{ Red if the path of the inner group X under an empty outer key is the same as the outer
  group X's (path '' + X = X): collapsing either collapsed both. }
procedure TTyGridGroupsTest.TestABlankOuterKeyHasAPathOfItsOwn;
var
  G: TGroupGrid;
  i, gTop, gInner: Integer;
begin
  G := NewGrid;
  G.RowCount := 3;
  { row 0: outer '' / inner X; rows 1, 2: outer X / inner Y }
  G.Cells[2, 0] := 'X';
  G.Cells[0, 1] := 'X'; G.Cells[2, 1] := 'Y';
  G.Cells[0, 2] := 'X'; G.Cells[2, 2] := 'Y';
  G.GroupByColumns([0, 2]);
  gTop := -1;
  gInner := -1;
  for i := 0 to G.GroupCount - 1 do
  begin
    if (G.GroupInfo(i).Level = 0) and (G.GroupInfo(i).Key = 'X') then gTop := i;
    if (G.GroupInfo(i).Level = 1) and (G.GroupInfo(i).Key = 'X') then gInner := i;
  end;
  AssertTrue('precondition: both groups', (gTop >= 0) and (gInner >= 0));
  AssertTrue('their paths differ', G.GroupInfo(gTop).Path <> G.GroupInfo(gInner).Path);
  G.CollapseGroup(gTop);
  AssertTrue('the outer X is collapsed', G.GroupInfo(gTop).Collapsed);
  AssertFalse('the inner X under the blank key is not', G.GroupInfo(gInner).Collapsed);
  G.ExpandAllGroups;
  G.CollapseGroup(gInner);
  AssertFalse('and the other way round', G.GroupInfo(gTop).Collapsed);
end;

{ Red if a key holding the separator character can give two groups one path: outer 'x'#1'y'
  inner 'z' and outer 'x' inner 'y'#1'z' were both 'x'#1'y'#1'z'. }
procedure TTyGridGroupsTest.TestAKeyWithTheSeparatorHasAPathOfItsOwn;
var
  G: TGroupGrid;
  i, g1, g2: Integer;
begin
  G := NewGrid;
  G.RowCount := 2;
  G.Cells[0, 0] := 'x'#1'y'; G.Cells[2, 0] := 'z';
  G.Cells[0, 1] := 'x';      G.Cells[2, 1] := 'y'#1'z';
  G.GroupByColumns([0, 2]);
  g1 := -1;
  g2 := -1;
  for i := 0 to G.GroupCount - 1 do
    if G.GroupInfo(i).Level = 1 then
      if G.GroupInfo(i).Key = 'z' then g1 := i else g2 := i;
  AssertTrue('precondition: two inner groups', (g1 >= 0) and (g2 >= 0));
  AssertTrue('their paths differ', G.GroupInfo(g1).Path <> G.GroupInfo(g2).Path);
  G.CollapseGroup(g1);
  AssertFalse('collapsing one leaves the other', G.GroupInfo(g2).Collapsed);
end;

procedure TTyGridGroupsTest.HookRebuildOnExpanding(Sender: TObject; AGroupIndex: Integer;
  var AAllow: Boolean);
var
  G: TGroupGrid;
  i: Integer;
begin
  G := Sender as TGroupGrid;
  { a row the host loads, and a question that rebuilds the groups -- freeing the old ones'
    paths -- then strings of the same size that may take their memory }
  G.RowCount := G.RowCount + 1;
  G.Cells[0, G.RowCount - 1] := '0';
  G.GroupCount;
  for i := 0 to High(FJunk) do FJunk[i] := StringOfChar('Q', 3);
end;

{ #276: Red if ChangeGroups reads the path it was handed after a host event that rebuilt the
  groups: ExpandGroup handed it the group record's own string, which the rebuild frees. }
procedure TTyGridGroupsTest.TestExpandGroupOutlivesARebuildInItsAskingEvent;
var
  G: TGroupGrid;
  i: Integer;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(1);
  AssertEquals('precondition', 'B ', CollapsedKeys(G));
  G.OnGroupExpanding := @HookRebuildOnExpanding;
  G.OnGroupExpanded := @HookGroupExpanded;
  FGroupLog := '';
  FEdCheck := '';
  G.ExpandGroup(1);
  AssertEquals('B is expanded', '', CollapsedKeys(G));
  AssertEquals('and told so', 'E!B;', FGroupLog);
  for i := 0 to High(FJunk) do FJunk[i] := '';
end;

{ Red if UngroupRows / GroupByColumns([]) leave the old groups in FGroups: GroupCount gave the
  old number, and CollapseAllGroups, ExpandGroupsToLevel and ExpandGroup(i) walked them,
  fired their events and wrote their paths into the collapsed list. }
procedure TTyGridGroupsTest.TestAnUngroupedGridHasNoGroups;
var
  G: TGroupGrid;
  way: Integer;
begin
  for way := 0 to 2 do
  begin
    G := NewRegionGrid;
    G.SetColumnAggregate(1, gagSum);
    G.GroupFooters := gfAlways;
    G.GroupByColumn(0);
    AssertEquals('precondition: two groups', 2, G.GroupCount);
    case way of
      0: G.UngroupRows;
      1: G.GroupByColumns([]);
      2: G.GroupByColumn(99);              { no such column: ungrouped as well }
    end;
    AssertEquals(Format('way %d: no group', [way]), 0, G.GroupCount);
    AssertEquals(Format('way %d: data rows only', [way]), 'ddddd', Kinds(G));
    WatchGroups(G);
    G.CollapseAllGroups;
    G.ExpandGroupsToLevel(0);
    G.ExpandGroup(0);
    G.CollapseGroup(1);
    G.ToggleGroup(0);
    G.ExpandAllGroups;
    AssertEquals(Format('way %d: no group event', [way]), '', FGroupLog);
    AssertEquals(Format('way %d: GroupInfo has nothing', [way]), '', G.GroupInfo(0).Key);
    AssertEquals(Format('way %d: no subtotal', [way]), '', G.GroupFooterText(0, 1));
    { grouped again, nothing comes back collapsed }
    G.GroupByColumn(0);
    AssertEquals(Format('way %d: regrouped, nothing collapsed', [way]), '', CollapsedKeys(G));
  end;
end;

{ ==== review fixes: the caption's format (#273) ==== }

{ Red if a width in the format ('%3d', not argument 3) is taken for argument 3: the covered
  subtotal was then neither appended nor drawn under its column. }
procedure TTyGridGroupsTest.TestAWidthInTheFormatKeepsTheCoveredSubtotal;
var
  G: TGroupGrid;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);       { under the caption: always covered }
  G.GroupByColumn(0);
  G.GroupRowFormat := '%s (%3d)';
  AssertEquals('the width is a width; the covered count is appended',
    Format('%s (%3d)', ['Northern region', 5]) + ' (' + rsGridCountPrefix + '5)',
    G.GroupCaption(0));
end;

{ Red if argument 3 is only recognised as '%3:' -- a format reaching it in sequence
  ('%s %d %s %s') or after an index ('%2:s %s') writes the subtotals itself and gets nothing
  appended -- or if a '%%3' (a literal percent sign) is taken for it. }
procedure TTyGridGroupsTest.TestArgumentThreeIsFoundHoweverItIsReached;
var
  G: TGroupGrid;
  cnt: string;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);
  G.GroupByColumn(0);
  TTyColumn(G.Header.Columns.Items[0]).Text := 'Region';
  cnt := rsGridCountPrefix + '5';
  G.GroupRowFormat := '%s %d %s [%s]';
  AssertEquals('in sequence', 'Northern region 5 Region [' + cnt + ']', G.GroupCaption(0));
  G.GroupRowFormat := '%s %2:s [%s]';
  AssertEquals('after an index', 'Northern region Region [' + cnt + ']', G.GroupCaption(0));
  G.GroupRowFormat := '%s 100%%3';
  AssertEquals('a literal percent sign is not argument 3',
    'Northern region 100%3 (' + cnt + ')', G.GroupCaption(0));
end;

procedure TTyGridGroupsTest.HookDropSubtotals(Sender: TObject; AGroupIndex: Integer;
  var AText: string);
begin
  AText := 'only the key';
end;

{ Red if a covered subtotal is kept from being drawn because the format names argument 3
  while the caption that comes out (here OnGetGroupText's) does not hold it: it vanished. }
procedure TTyGridGroupsTest.TestACoveredSubtotalTheCaptionLostIsAppended;
var
  G: TGroupGrid;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);
  G.GroupByColumn(0);
  G.GroupRowFormat := '%0:s [%3:s]';
  G.OnGetGroupText := @HookDropSubtotals;
  AssertEquals('appended after all', 'only the key (' + rsGridCountPrefix + '5)',
    G.GroupCaption(0));
end;

{ Red if a format Format raises on is formatted inside the paint unguarded: the caption is
  the key and the count instead, and nothing raises. }
procedure TTyGridGroupsTest.TestAMalformedFormatFallsBackToKeyAndCount;
var
  G: TGroupGrid;
  B: TBGRABitmap;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.GroupRowFormat := '%d (%s)';         { the key is no number }
  AssertEquals('key and count', Format(rsGridGroupRow, ['A', 3]), G.GroupCaption(0));
  G.GroupRowFormat := '%s %d %s %s %s';  { a fifth argument there is not }
  AssertEquals('also for a missing argument', Format(rsGridGroupRow, ['A', 3]),
    G.GroupCaption(0));
  B := G.Render;                          { must not raise }
  B.Free;
end;

{ ==== review fixes: aggregates (#276, #274) ==== }

{ Red if gagCountDistinct inserts into a sorted list (the tail shifts on every insert:
  100 000 different values took some fifty times a sum's time). Measured against gagSum over
  the same rows of the same virtual grid (nothing cached), with a wide margin. }
procedure TTyGridGroupsTest.TestCountDistinctCostsLikeASum;
const
  N = 100000;
var
  G: TGroupGrid;
  i: Integer;
  t0: QWord;
  sumMs, distinctMs: Int64;
  v: Double;
begin
  G := NewGrid;
  G.RowCount := N;
  SetLength(FVirt, N);
  RandSeed := 1;
  for i := 0 to N - 1 do FVirt[i] := IntToStr(Random(1000000000));
  G.OnGetCellText := @HookVirtText;
  G.SetColumnAggregate(1, gagSum);
  G.AggregateValue(1);                    { the order is built outside the measurement }
  t0 := GetTickCount64;
  G.AggregateValue(1);
  sumMs := GetTickCount64 - t0;
  G.SetColumnAggregate(1, gagCountDistinct);
  G.DisplayRowCount;
  t0 := GetTickCount64;
  v := G.AggregateValue(1);
  distinctMs := GetTickCount64 - t0;
  AssertTrue('precondition: nearly all different', v > N * 0.99);
  AssertTrue(Format('distinct %d ms against a sum''s %d ms', [distinctMs, sumMs]),
    distinctMs <= 8 * sumMs + 100);
  SetLength(FVirt, 0);
end;

{ Red if a gagCustom column with no OnAggregate counts as an aggregate (an empty footer row
  after every group), or if assigning or clearing OnAggregate leaves the footers as they
  were. }
procedure TTyGridGroupsTest.TestACustomColumnNobodyComputesBringsNoFooters;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagCustom);     { no OnAggregate }
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('no footers', 'GdddGdd', Kinds(G));
  G.OnAggregate := @HookCustomValue;
  AssertEquals('a handler brings them', 'GdddFGddF', Kinds(G));
  G.OnAggregate := nil;
  AssertEquals('and taking it away removes them', 'GdddGdd', Kinds(G));
end;

{ Red if a footer row still uses up a number (the numbers on the rows after it skipped one),
  or if the row-number column does not draw the number RowNumberAt gives. }
procedure TTyGridGroupsTest.TestAFooterUsesUpNoRowNumber;
const
  Css = ':root { --grid-group-footer-rule-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridIndicator { background: #FFFFFF; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }' +
    'TyGridGroupFooter { background: none; color: #000000; }';
var
  G, Plain: TGroupGrid;
  B, BP: TBGRABitmap;
  r, rp: TRect;
  x, y, diff: Integer;

  function Numbers(AGrid: TGroupGrid): string;
  var p: Integer;
  begin
    Result := '';
    for p := 0 to AGrid.DisplayRowCount - 1 do
      if AGrid.ShowsNumber(p) then Result := Result + IntToStr(AGrid.NumberAt(p)) + ' '
      else Result := Result + '- ';
  end;

begin
  FCtl.LoadThemeCss(Css);
  G := NewTwoLevelGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumns([0, 2]);
  AssertEquals('without footers: the positions', '1 2 3 4 5 6 7 8 9 ', Numbers(G));
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('precondition', 'GGddFGdFFGGdFF', Kinds(G));
  AssertEquals('footers use up no number', '1 2 3 4 - 5 6 - - 7 8 9 - - ', Numbers(G));

  { the column draws that number: N/X's data row (position 11, number 9) looks like
    position 8 of a grid that has no footers -- the same row, number 9 -- across the row }
  G.ShowIndicator := True;
  G.IndicatorWidth := 40;
  G.ShowRowNumbers := True;
  Plain := NewTwoLevelGrid;
  Plain.SetColumnAggregate(1, gagSum);
  Plain.GroupByColumns([0, 2]);
  Plain.ShowIndicator := True;
  Plain.IndicatorWidth := 40;
  Plain.ShowRowNumbers := True;
  Plain.Top := 0;
  B := G.Render;
  BP := Plain.Render;
  try
    r := G.RowRectAt(11);
    rp := Plain.RowRectAt(8);
    AssertTrue('precondition: a number is drawn', InkIn(B, Rect(0, r.Top, 40, r.Bottom)) > 0);
    diff := 0;
    for y := 0 to r.Bottom - r.Top - 1 do
      for x := 0 to B.Width - 1 do
        if B.GetPixel(x, r.Top + y) <> BP.GetPixel(x, rp.Top + y) then Inc(diff);
    AssertEquals('the same digits as number 9', 0, diff);
  finally
    B.Free;
    BP.Free;
  end;
end;

procedure TTyGridGroupsTest.HookMonthName(Sender: TObject; ACol, ARow: Integer;
  var AKey: string);
const
  Names: array[1..3] of string = ('Jan', 'Feb', 'Mar');
begin
  if ACol = 0 then AKey := Names[StrToIntDef(Copy(AKey, 6, 2), 1)];
end;

{ Red if, with OnGetGroupKey assigned, every level is ordered as text: a numeric column whose
  keys the host leaves as they are went 1, 10, 2. Keys of the column's kind are ordered as
  its cells are (number, date); keys that are not are ordered as text. }
procedure TTyGridGroupsTest.TestHostKeysAreOrderedLikeTheColumnsCells;
var
  G: TGroupGrid;
begin
  G := NewGrid;
  G.RowCount := 3;
  G.Cells[1, 0] := '10'; G.Cells[1, 1] := '2'; G.Cells[1, 2] := '1';
  (G.Header.Columns.Items[1] as TTyGridColumn).SortKind := gskNumber;
  G.GroupByColumn(1);
  AssertEquals('precondition: without the event, by number', '1=1 2=1 10=1 ', KeysOf(G));
  FKeyUpper := False;
  G.OnGetGroupKey := @HookGroupKey;      { column 1's keys as they arrive }
  AssertEquals('with it, a numeric column still by number', '1=1 2=1 10=1 ', KeysOf(G));
  G.SortByColumn(3, sdDescending);
  AssertEquals('and backwards', '10=1 2=1 1=1 ', KeysOf(G));

  G := NewDateGrid;                      { 2026-03-05, -01-31, -03-01, -02-20, -01-10 }
  (G.Header.Columns.Items[0] as TTyGridColumn).SortKind := gskDate;
  G.OnGetGroupKey := @HookGroupKey;      { the month: '2026-03' }
  G.GroupByColumn(0);
  AssertEquals('keys that are no dates: by text', '2026-01=2 2026-02=1 2026-03=2 ',
    KeysOf(G));
  G.OnGetGroupKey := @HookMonthName;
  AssertEquals('month names likewise', 'Feb=1 Jan=2 Mar=2 ', KeysOf(G));
end;

{ Red if JoinedSubtotals (argument 3 of GroupRowFormat) joins the subtotal of a hidden
  column, which drawing leaves out. }
procedure TTyGridGroupsTest.TestArgumentThreeLeavesHiddenColumnsOut;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;                     { A: 10 20 30 }
  G.Cells[3, 0] := '7';
  G.SetColumnAggregate(1, gagSum);
  G.SetColumnAggregate(3, gagSum);
  G.GroupByColumn(0);
  G.GroupRowFormat := '%0:s [%3:s]';
  AssertEquals('precondition: both', 'A [' + rsGridSumPrefix + '60, ' + rsGridSumPrefix + '7]',
    G.GroupCaption(0));
  G.HideColumn(3);
  AssertEquals('the hidden one is left out', 'A [' + rsGridSumPrefix + '60]', G.GroupCaption(0));
end;

{ ==== rendered pictures: grid lines, clipping, group texts (#273, #274, #289) ==== }

const
  LineCss = '--grid-line-v-color: #ff0000; --grid-line-h-color: #0000ff; ' +
    '--grid-frozen-line-width: 0px';

{ Red pixels in the one-pixel column X across row R (its bottom line left out). }
function RedAt(B: TBGRABitmap; X: Integer; const R: TRect): Integer;
begin
  Result := ColourIn(B, Rect(X, R.Top, X + 1, R.Bottom - 1), 255, 0, 0);
end;

{ #273: Red if RenderGridLines draws the vertical lines through a heading row's caption
  (RowLineGap / HasRowLineGaps not asked, or the gap not taken from the caption's extent),
  or leaves them out of a data or footer row, or past the caption. }
procedure TTyGridGroupsTest.TestNoVerticalLineCrossesTheCaption;
var
  G: TGroupGrid;
  B, B0: TBGRABitmap;
  r: TRect;
  right, x, y, diff: Integer;
begin
  G := NewLongKeyGrid;                    { columns 80, 80, 160, 80: edges at 80, 160, 320 }
  G.SetColumnAggregate(3, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  G.StyleOverride := LineCss;
  AssertEquals('precondition', 'GdddddF', Kinds(G));
  right := G.Scale(4) + G.Scale(12) + G.Scale(6) + G.CaptionWidth(0) + G.Scale(6);
  AssertTrue('precondition: the caption ends between 80 and 320', (right > 80) and (right < 320));
  G.GridLines := False;
  B0 := G.Render;
  G.GridLines := True;
  B := G.Render;
  try
    r := G.RowRectAt(0);
    AssertTrue('precondition: a horizontal line is drawn', ColourIn(B, r, 0, 0, 255) > 0);
    AssertEquals('no line through the caption at the first column edge', 0, RedAt(B, 79, r));
    AssertTrue('a line where the caption has ended', RedAt(B, 319, r) > 0);
    { (position 1 holds the cursor, whose frame lies over its cell's edges) }
    AssertTrue('a data row keeps its line at the first edge', RedAt(B, 79, G.RowRectAt(2)) > 0);
    AssertTrue('so does a footer row', RedAt(B, 79, G.RowRectAt(6)) > 0);
    { within the caption's extent the heading looks as it does with no grid lines at all }
    diff := 0;
    for y := r.Top to r.Bottom - 2 do
      for x := 0 to right - 1 do
        if B.GetPixel(x, y) <> B0.GetPixel(x, y) then Inc(diff);
    AssertEquals('the caption''s extent is the picture without lines', 0, diff);
    AssertEquals('without lines, nothing red anywhere', 0,
      ColourIn(B0, Rect(0, 0, B0.Width, B0.Height), 255, 0, 0));
  finally
    B.Free;
    B0.Free;
  end;
  { dashed lines are drawn row by row: the same gap }
  G.StyleOverride := LineCss + '; --grid-line-v-style: dashed';
  B := G.Render;
  try
    AssertEquals('dashed: no line through the caption', 0, RedAt(B, 79, G.RowRectAt(0)));
    AssertTrue('dashed: a data row keeps it', RedAt(B, 79, G.RowRectAt(2)) > 0);
  finally
    B.Free;
  end;
end;

{ #273: Red if the gap is not mirrored right to left (it stays at the left edge), or if it
  also takes away the line at the edge of the frozen columns. }
procedure TTyGridGroupsTest.TestTheCaptionGapIsMirroredAndKeepsTheFrozenEdge;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  x: Integer;
begin
  G := NewLongKeyGrid;
  G.GroupByColumn(0);
  G.StyleOverride := LineCss;
  G.GridLines := True;
  G.BiDiMode := bdRightToLeft;
  B := G.Render;
  try
    x := G.ColLeft(0) - 1;                { column 1's edge with column 0, on the right }
    AssertTrue('precondition: right to left', G.ColLeft(0) > G.ColLeft(1));
    AssertEquals('mirrored: no line through the caption', 0, RedAt(B, x, G.RowRectAt(0)));
    AssertTrue('a data row keeps it', RedAt(B, x, G.RowRectAt(1)) > 0);
  finally
    B.Free;
  end;

  G := NewLongKeyGrid;
  G.GroupByColumn(0);
  G.StyleOverride := LineCss;
  G.GridLines := True;
  G.FixedCols := 1;                       { column 0 frozen: its edge at 80 is the band's }
  B := G.Render;
  try
    AssertTrue('the frozen band''s edge keeps its line', RedAt(B, 79, G.RowRectAt(0)) > 0);
  finally
    B.Free;
  end;
end;

{ #273: Red if the fast path of a scroll draws the heading rows' lines otherwise than a full
  repaint does (the gap asked of other rows than the ones painted). }
procedure TTyGridGroupsTest.TestAScrolledFrameWithHeadingsEqualsARepaint;
var
  G: TGroupGrid;
  a, b: TBGRABitmap;
  i, before, x, y, diff: Integer;
begin
  G := NewGrid;
  G.RowCount := 60;
  for i := 0 to 59 do
  begin
    G.Cells[0, i] := 'Group number ' + IntToStr(i div 10);
    G.Cells[1, i] := IntToStr(i);
  end;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  G.StyleOverride := LineCss;
  G.GridLines := True;
  a := G.Render;
  a.Free;
  before := G.FastFrames;
  G.ScrollBy(27);
  a := G.Render;
  G.Forget;
  b := G.Render;
  try
    AssertTrue('precondition: the scroll took the fast path', G.FastFrames > before);
    diff := 0;
    for y := 0 to a.Height - 1 do
      for x := 0 to a.Width - 1 do
        if a.GetPixel(x, y) <> b.GetPixel(x, y) then Inc(diff);
    AssertEquals('the fast frame is the full repaint', 0, diff);
  finally
    a.Free;
    b.Free;
  end;
end;

procedure TTyGridGroupsTest.HookVariantText(Sender: TObject; AGroupIndex: Integer;
  var AText: string);
begin
  if AGroupIndex > 0 then AText := FVariant;
end;

procedure TTyGridGroupsTest.HookVariantFooter(Sender: TObject; ACol, AGroupIndex: Integer;
  var AText: string);
begin
  if (AGroupIndex > 0) and (ACol = 1) then AText := FVariant;
end;

function TTyGridGroupsTest.NewTallGroupGrid: TGroupGrid;
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 30;
  for i := 0 to 29 do
  begin
    Result.Cells[0, i] := Format('K%.2d', [i div 3]);
    Result.Cells[1, i] := IntToStr(i + 1);
  end;
  Result.SetColumnAggregate(1, gagSum);
  Result.GroupByColumn(0);
  Result.OnGetGroupText := @HookVariantText;
  Result.OnGetGroupFooterText := @HookVariantFooter;
end;

function TTyGridGroupsTest.AreaDiff(G: TGroupGrid; const AArea: TRect; AToggle: Integer): Integer;
var
  a, b: TBGRABitmap;
  x, y: Integer;
begin
  FVariant := 'WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW';
  G.Forget;
  a := G.Render;
  FVariant := '|||||||||||||||||||||||||||||||||||||||';
  if AToggle >= 0 then G.ToggleGroup(AToggle);
  G.Forget;
  b := G.Render;
  try
    Result := 0;
    for y := AArea.Top to AArea.Bottom - 1 do
      for x := AArea.Left to AArea.Right - 1 do
        if a.GetPixel(x, y) <> b.GetPixel(x, y) then Inc(Result);
  finally
    a.Free;
    b.Free;
    if AToggle >= 0 then G.ToggleGroup(AToggle);
  end;
end;

{ #274: Red if a heading row cut by the footer band (ShowFooter) is drawn into the band:
  the band is compared between two renders whose only difference is the cut heading's
  caption (and then its collapse mark) -- the band's own pixels may not change. }
procedure TTyGridGroupsTest.TestAHeadingCutByTheFooterBandStaysOutOfIt;
var
  G: TGroupGrid;
  gi: Integer;
  band: TRect;
begin
  G := NewTallGroupGrid;                  { G d d d G d d d ...: headings at 0, 4, 8, 12 }
  G.ShowFooter := True;
  G.Height := G.Height + (250 - G.BodyHeight);
  AssertEquals('precondition: the band starts at 250', 250, G.BodyHeight);
  AssertTrue('precondition: position 12 (240..260) is a heading', G.IsGroupRow(12, gi));
  band := Rect(0, 250, G.Width, 250 + G.FooterH);
  AssertTrue('precondition: the caption changes the row',
    AreaDiff(G, Rect(0, 240, G.Width, 250)) > 0);
  AssertEquals('the band is not drawn into by the caption', 0, AreaDiff(G, band));
  AssertEquals('nor by the mark', 0, AreaDiff(G, band, gi));
end;

{ #274: Red if a footer row cut by the footer band is drawn into the band (compared as
  above, the footer row's subtotal text being the difference). }
procedure TTyGridGroupsTest.TestAFooterRowCutByTheFooterBandStaysOutOfIt;
var
  G: TGroupGrid;
  gi: Integer;
  band: TRect;
begin
  G := NewTallGroupGrid;
  G.GroupFooters := gfWhenExpanded;       { G d d d F ...: footers at 4, 9, 14 }
  G.ShowFooter := True;
  G.Height := G.Height + (290 - G.BodyHeight);
  AssertEquals('precondition: the band starts at 290', 290, G.BodyHeight);
  AssertTrue('precondition: position 14 (280..300) is a footer', G.IsGroupFooterRow(14, gi));
  band := Rect(0, 290, G.Width, 290 + G.FooterH);
  AssertTrue('precondition: the subtotal changes the row',
    AreaDiff(G, Rect(0, 280, G.Width, 290)) > 0);
  AssertEquals('the band is not drawn into', 0, AreaDiff(G, band));
end;

{ #274: Red if a heading row scrolled under the top frozen rows (FixedRows) is drawn over
  them: the frozen band compared as above. }
procedure TTyGridGroupsTest.TestSyntheticRowsStayOutOfTheFrozenRows;
var
  G: TGroupGrid;
  gi: Integer;
begin
  G := NewTallGroupGrid;
  G.FixedRows := 1;                       { position 0, group 0's heading, stays on top }
  G.ScrollBy(70);                         { position 4 (80..100) now at 10..30 }
  AssertTrue('precondition: position 4 is a heading', G.IsGroupRow(4, gi));
  AssertEquals('precondition: under the band''s edge', 10, G.RowRectAt(4).Top);
  AssertTrue('precondition: the caption changes the row',
    AreaDiff(G, Rect(0, 20, G.Width, 30)) > 0);
  AssertEquals('the top frozen band is not drawn into', 0, AreaDiff(G, Rect(0, 0, G.Width, 20)));
end;

{ #274: the same under the bottom frozen rows (FixedRowsBottom). }
procedure TTyGridGroupsTest.TestSyntheticRowsStayOutOfTheBottomFrozenRows;
var
  G: TGroupGrid;
  gi: Integer;
begin
  G := NewTallGroupGrid;
  G.FixedRowsBottom := 1;                 { the last data row stays at the bottom: 280..300 }
  G.Height := G.Height + (300 - G.BodyHeight);
  G.ScrollBy(50);                         { position 16 (320..340) now at 270..290 }
  AssertTrue('precondition: position 16 is a heading', G.IsGroupRow(16, gi));
  AssertEquals('precondition: across the band''s edge', 270, G.RowRectAt(16).Top);
  AssertTrue('precondition: the caption changes the row',
    AreaDiff(G, Rect(0, 270, G.Width, 280)) > 0);
  AssertEquals('the bottom frozen band is not drawn into', 0,
    AreaDiff(G, Rect(0, 280, G.Width, 300)));
end;

{ #289: Red if rows whose key texts differ form one group because the column's comparison
  ties on them (two non-numbers in a number column, '1' and '1.0'), or if one text's rows
  are split into two groups because the order did not keep them together. A group is the
  rows of one key text -- exact, or ignoring case with SortIgnoreCase. }
procedure TTyGridGroupsTest.TestAGroupIsTheRowsOfOneKeyText;
const
  K: array[0..5] of string = ('abc', '1', 'xyz', '1.0', 'abc', '1');
var
  G: TGroupGrid;
  i, g1, g10, pass: Integer;
  sl: TStringList;
begin
  for pass := 0 to 1 do
  begin
    G := NewGrid;
    G.RowCount := 6;
    for i := 0 to 5 do
    begin
      G.Cells[2, i] := K[i];
      G.Cells[1, i] := IntToStr(i);
    end;
    (G.Header.Columns.Items[2] as TTyGridColumn).SortKind := gskNumber;
    if pass = 1 then
    begin
      FKeyUpper := False;
      G.OnGetGroupKey := @HookGroupKey;    { the host's keys: the texts as they are }
    end;
    G.GroupByColumn(2);
    sl := TStringList.Create;
    try
      for i := 0 to G.GroupCount - 1 do
        sl.Add(G.GroupInfo(i).Key + '=' + IntToStr(G.GroupInfo(i).Count));
      sl.Sort;
      AssertEquals(Format('pass %d: each text once, its rows together', [pass]),
        '1.0=1,1=2,abc=2,xyz=1', StringReplace(Trim(sl.CommaText), '"', '', [rfReplaceAll]));
    finally
      sl.Free;
    end;
    g1 := -1;
    g10 := -1;
    for i := 0 to G.GroupCount - 1 do
      if G.GroupInfo(i).Key = '1' then g1 := i
      else if G.GroupInfo(i).Key = '1.0' then g10 := i;
    G.CollapseGroup(g1);
    AssertTrue(Format('pass %d: 1 collapsed', [pass]), G.GroupInfo(g1).Collapsed);
    AssertFalse(Format('pass %d: 1.0 left open', [pass]), G.GroupInfo(g10).Collapsed);
    { the numbers still before the non-numbers, as the column sorts them }
    AssertTrue(Format('pass %d: numbers first', [pass]),
      (Pos(G.GroupInfo(0).Key, '1 1.0') > 0) and (Pos(G.GroupInfo(1).Key, '1 1.0') > 0));
  end;
end;

{ ==== what a mutation round found unguarded ==== }

{ Red if RowNumberAt's search, or the footer positions BuildGroups keeps, leave out the last
  footer: a heading after it (B, collapsed, has no footer of its own) was numbered as if the
  footer used up a number. }
procedure TTyGridGroupsTest.TestARowAfterTheLastFooterIsNumberedPastIt;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  G.GroupFooters := gfWhenExpanded;
  G.CollapseGroup(1);
  AssertEquals('precondition: A''s footer, then B''s heading', 'GdddFG', Kinds(G));
  AssertEquals('B''s heading: position 6 less the footer above it', 5, G.NumberAt(5));
end;

{ Red if FooterBandRows takes the rows of the inner groups as well as the outer ones (every
  row counted twice) while a group is collapsed. }
procedure TTyGridGroupsTest.TestATwoLevelBandCountsEachRowOnce;
var
  G: TGroupGrid;
begin
  G := NewTwoLevelGrid;                   { column 1: 1 2 3 4 }
  G.SetColumnAggregate(1, gagSum);
  G.SetColumnAggregate(3, gagCount);
  G.GroupByColumns([0, 2]);
  G.CollapseGroup(0);
  AssertEquals('each row summed once', 10, G.AggregateValue(1), 0);
  AssertEquals('and counted once', 4, G.AggregateValue(3), 0);
end;

{ Red if FooterBandRows, for a grouped grid with a collapsed tree node, takes every data row
  and not only those that pass the filter. }
procedure TTyGridGroupsTest.TestAGroupedTreeBandLeavesFilteredRowsOut;
var
  G: TGroupGrid;
  i: Integer;
begin
  G := NewGrid;
  G.RowCount := 5;
  for i := 0 to 4 do G.Cells[1, i] := IntToStr((i + 1) * 10);    { 10 20 30 40 50 }
  G.OnGetNodeLevel := @HookNodeLevel;
  G.OnGetHasChildren := @HookHasChildren;
  G.TreeColumn := 0;
  G.GroupByColumn(3);
  G.ToggleNode(0);
  G.SetColumnAggregate(1, gagSum);
  G.SetColumnAggregate(2, gagCount);
  for i := 0 to 3 do G.Cells[2, i] := 'keep';
  G.SetColumnFilter(2, 'keep');
  AssertEquals('row 4 filtered out', 100, G.AggregateValue(1), 0);
  AssertEquals('four rows', 4, G.AggregateValue(2), 0);
end;

{ Red if ShiftTreeFlags does not count down a collapsed flag that goes with a deleted row:
  the grid went on believing a node was collapsed and handed OnAggregate the band's rows in
  data order instead of the order on screen. }
procedure TTyGridGroupsTest.TestADeletedCollapsedNodeLeavesTheBandInDisplayOrder;
const
  K: array[0..4] of string = ('b', 'b', 'b', 'a', 'a');
var
  G: TGroupGrid;
  i: Integer;
begin
  G := NewGrid;
  G.RowCount := 5;
  for i := 0 to 4 do
  begin
    G.Cells[1, i] := IntToStr(i + 1);
    G.Cells[3, i] := K[i];
  end;
  G.OnGetNodeLevel := @HookNodeLevel;
  G.OnGetHasChildren := @HookHasChildren;
  G.TreeColumn := 0;
  G.GroupByColumn(3);
  G.ToggleNode(0);
  G.DeleteRow(0);                         { the collapsed node goes, its flag with it }
  AssertEquals('precondition: a then b, nothing hidden', '|23|01', DataOrder(G));
  G.SetColumnAggregate(2, gagCustom);
  FAggText := '';
  G.OnAggregate := @HookAggregate;
  FAggLog := '';
  G.AggregateValue(2);
  AssertEquals('the rows in the order on screen', '2/-1:2,3,0,1,;', FAggLog);
end;

{ Red if GroupCaptionLayout counts a column that ends before the caption starts as covered:
  column 0, 20 px wide, ends before the caption's 22 px start. }
procedure TTyGridGroupsTest.TestAColumnBeforeTheCaptionIsNotCovered;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;
  G.Header.Columns.Items[0].Width := 20;
  G.SetColumnAggregate(0, gagCount);
  G.GroupByColumn(0);
  AssertEquals('its count stays under it', 'A  (3)', G.GroupCaption(0));
end;

{ Red if GroupCaptionLayout drops the 6 px gap after the caption: a subtotal column that
  starts 3 px past the caption's end is covered. }
procedure TTyGridGroupsTest.TestASubtotalJustPastTheCaptionIsCovered;
var
  G: TGroupGrid;
  i, w: Integer;
begin
  G := NewRegionGrid;
  for i := 0 to 4 do G.Cells[3, i] := '1';
  G.SetColumnAggregate(3, gagSum);
  G.GroupByColumn(0);
  AssertEquals('precondition: nothing covered', 'A  (3)', G.GroupCaption(0));
  w := G.HeadingTextWidth('A  (3)');
  G.Header.Columns.Items[1].Width := 10;
  G.Header.Columns.Items[2].Width := 10;
  G.Header.Columns.Items[0].Width := 22 + w + 3 - 20;
  AssertEquals('precondition: column 3 starts 3 px past the caption', 22 + w + 3, G.ColLeft(3));
  AssertEquals('inside the gap: covered, so in the caption',
    'A  (3) (' + rsGridSumPrefix + '3)', G.GroupCaption(0));
end;

{ Red if JoinedSubtotals joins the subtotals in column index order and not in the order the
  columns stand on screen. }
procedure TTyGridGroupsTest.TestJoinedSubtotalsFollowTheScreenOrder;
var
  G: TGroupGrid;
begin
  G := NewRegionGrid;                     { A: 10 20 30 }
  G.SetColumnAggregate(1, gagSum);
  G.SetColumnAggregate(2, gagCount);
  G.GroupRowFormat := '%s %3:s';
  TTyColumn(G.Header.Columns.Items[2]).Position := 1;
  G.GroupByColumn(0);
  AssertTrue('precondition: column 2 stands before column 1', G.ColLeft(2) < G.ColLeft(1));
  AssertEquals('A ' + rsGridCountPrefix + '3, ' + rsGridSumPrefix + '60', G.GroupCaption(0));
end;

{ Red if FormatUsesArgument takes '%%' for an argument (then '%s %d%% %s' reached argument 3
  and nothing was appended), or does not count a '*' width as one (then '%s %*s %s' did not
  reach it and the subtotal was appended a second time). }
procedure TTyGridGroupsTest.TestArgumentThreeCountsNeitherPercentNorAStarAmiss;
var
  G: TGroupGrid;
  cnt: string;
begin
  G := NewLongKeyGrid;
  G.SetColumnAggregate(0, gagCount);
  G.GroupByColumn(0);
  cnt := rsGridCountPrefix + '5';
  TTyColumn(G.Header.Columns.Items[0]).Text := 'Region';
  G.GroupRowFormat := '%s %*s %s';
  AssertEquals('a star width takes the count; the last %s is argument 3',
    'Northern region Region ' + cnt, G.GroupCaption(0));
  { the column's caption carries the subtotal's text, so only appending tells the two apart }
  TTyColumn(G.Header.Columns.Items[0]).Text := cnt;
  G.GroupRowFormat := '%s %d%% %s';
  AssertEquals('a literal percent sign takes no argument: argument 3 is not written',
    'Northern region 5% ' + cnt + ' (' + cnt + ')', G.GroupCaption(0));
end;

{ Red if GroupBaseCaption names only an empty key (rsGridGroupBlank) and not one of spaces. }
procedure TTyGridGroupsTest.TestAKeyOfSpacesIsNamedBlank;
var
  G: TGroupGrid;
  i, blank: Integer;
begin
  G := NewRegionGrid;
  G.Cells[0, 0] := '  ';
  G.Cells[0, 2] := '  ';
  G.Cells[0, 4] := '  ';
  G.GroupByColumn(0);
  blank := -1;
  for i := 0 to G.GroupCount - 1 do
    if Trim(G.GroupInfo(i).Key) = '' then blank := i;
  AssertTrue('precondition: a group of spaces', blank >= 0);
  AssertEquals(Format(rsGridGroupRow, [rsGridGroupBlank, 3]), G.GroupCaption(blank));
end;

{ Red if GroupBaseCaption hands OnGetGroupText the group index after a subtotal's host
  (OnGetGroupFooterText, reached through argument 3) regrouped or ungrouped the grid. }
procedure TTyGridGroupsTest.TestOnGetGroupTextIsNotGivenAnIndexASubtotalUnmade;
var
  G: TGroupGrid;
  a: Integer;
begin
  for a := 3 to 4 do
  begin
    G := NewRegionGrid;
    G.SetColumnAggregate(1, gagSum);
    G.GroupRowFormat := '%s %3:s';
    G.OnGetGroupFooterText := @HookReenterFooterText;
    G.OnGetGroupText := @HookReenterGroupText;
    G.GroupByColumn(0);
    G.GroupCount;
    Reenter(a, 'foot');
    G.GroupCaption(1);
    AssertTrue(Format('action %d: precondition: the change was made', [a]), FReenterDone);
    AssertEquals(Format('action %d: no stale index given', [a]), '', FStale);
  end;
end;

{ Red if OrderByGroupKeys orders the texts of a tie ('1' and '1.0' in a number column)
  ascending whatever the direction. }
procedure TTyGridGroupsTest.TestTiesAreOrderedByTextInTheSortDirection;
const
  K: array[0..3] of string = ('1', '1.0', '1', '1.0');
var
  G: TGroupGrid;
  i: Integer;
begin
  G := NewGrid;
  G.RowCount := 4;
  for i := 0 to 3 do
  begin
    G.Cells[0, i] := K[i];
    G.Cells[1, i] := IntToStr(i);
  end;
  (G.Header.Columns.Items[0] as TTyGridColumn).SortKind := gskNumber;   { 1 = 1.0: a tie }
  G.GroupByColumn(0);
  G.SortByColumn(0, sdAscending);
  AssertEquals('ascending', '1=2 1.0=2 ', KeysOf(G));
  G.SortByColumn(0, sdDescending);
  AssertEquals('descending: the texts too', '1.0=2 1=2 ', KeysOf(G));
end;

{ ==== ported from main's grid batch 3 review (#364-#367) ==== }

function TTyGridGroupsTest.NewAbGrid: TGroupGrid;
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 7;
  for i := 0 to 6 do
  begin
    Result.Cells[0, i] := 'r' + IntToStr(i);
    Result.Cells[1, i] := IntToStr(i + 1);
    if i < 4 then Result.Cells[3, i] := 'a' else Result.Cells[3, i] := 'b';
  end;
  Result.SetColumnAggregate(1, gagSum);
  Result.GroupByColumn(3);
end;

{ #364: Red if a pasted block's lines are laid on display positions, so that a line landing
  on a group's footer row or heading row is dropped and the rows after it get the lines meant
  for the rows above them, or if the rows a paste adds at the end are counted with the group
  rows as if those took lines. }
procedure TTyGridGroupsTest.TestAPasteGoesOnPastAGroupsRows;
var
  G: TGroupGrid;
begin
  G := NewAbGrid;
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('precondition: a footer and a heading after row 3', 'GddddFGdddF', Kinds(G));
  G.Col := 0;
  G.Row := 3;
  G.PasteFromText('p' + LineEnding + 'q' + LineEnding + 'r');
  AssertEquals('on rows 3, 4 and 5', 'p,q,r,r6',
    G.Cells[0, 3] + ',' + G.Cells[0, 4] + ',' + G.Cells[0, 5] + ',' + G.Cells[0, 6]);
  AssertEquals('no row added', 7, G.RowCount);
  G.Row := 6;
  G.PasteFromText('u' + LineEnding + 'v' + LineEnding + 'w');
  AssertEquals('from the last row, past b''s footer: two rows added', 9, G.RowCount);
  AssertEquals('each line on its row', 'u,v,w',
    G.Cells[0, 6] + ',' + G.Cells[0, 7] + ',' + G.Cells[0, 8]);
end;

{ #365: Red if SaveToJSONText decides the comma after an object by the display position, so
  that a group row last on screen -- the heading of a collapsed last group, or the last
  group's footer row (gfAlways) -- leaves a comma before the closing bracket and the text is
  no JSON. }
procedure TTyGridGroupsTest.TestTheJsonExportParsesWhenAGroupRowIsLast;
var
  G: TGroupGrid;

  procedure CheckParses(const AWhere: string; ACount: Integer; const ALast: string);
  var
    s: string;
    j: TJSONData;
  begin
    s := G.SaveToJSONText;
    AssertTrue(AWhere + ': no comma before '']''',
      Pos(',' + LineEnding + ']', s) = 0);
    j := GetJSON(s);
    try
      AssertTrue(AWhere + ': an array', j is TJSONArray);
      AssertEquals(AWhere + ': one object per data row shown', ACount, j.Count);
      AssertEquals(AWhere + ': the last is ' + ALast, ALast,
        TJSONObject(j.Items[ACount - 1]).Strings['col0']);
    finally
      j.Free;
    end;
  end;

begin
  G := NewAbGrid;
  G.CollapseGroup(1);
  AssertEquals('precondition: b''s heading last', 'GddddG', Kinds(G));
  CheckParses('a collapsed last group', 4, 'r3');
  G.ExpandGroup(1);
  G.GroupFooters := gfAlways;
  AssertEquals('precondition: b''s footer last', 'GddddFGdddF', Kinds(G));
  CheckParses('a footer row last', 7, 'r6');
end;

{ #366: Red if a group's heading row or footer row among the fixed rows (FixedRows) is not
  drawn: the renderers left out a row whose rectangle ends above the frozen band's bottom,
  meant for a row scrolled under the frozen rows, and every fixed row's does. }
procedure TTyGridGroupsTest.TestGroupRowsAreDrawnAmongTheFixedRows;
var
  G: TGroupGrid;
  B: TBGRABitmap;
  r: TRect;
begin
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridGroupRow { background: #00FF00; color: #000000; }' +
    'TyGridGroupFooter { background: #FF0000; color: #0000FF; }');
  G := NewAbGrid;
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('precondition', 'GddddFGdddF', Kinds(G));
  G.FixedRows := 6;                       { a's heading (0) and a's footer (5) are fixed }
  B := G.Render;
  try
    r := G.RowRectAt(0);
    AssertTrue('a''s heading among the fixed rows: its ground',
      ColourIn(B, Rect(240, r.Top + 4, 320, r.Bottom - 4), 0, 255, 0) > 100);
    r := G.RowRectAt(5);
    AssertTrue('a''s footer among the fixed rows: its ground',
      ColourIn(B, Rect(240, r.Top + 4, 320, r.Bottom - 4), 255, 0, 0) > 100);
    AssertTrue('and its subtotal', ColourIn(B, Rect(G.ColLeft(1), r.Top,
      G.ColLeft(1) + G.ColWidth(1), r.Bottom), 0, 0, 255) > 5);
    r := G.RowRectAt(6);
    AssertTrue('precondition: b''s heading, below the fixed rows, is drawn as before',
      ColourIn(B, Rect(240, r.Top + 4, 320, r.Bottom - 4), 0, 255, 0) > 100);
  finally
    B.Free;
  end;
end;

{ #367: Red if a column sorted as dates (gskDate) orders ISO 8601 texts as text ('2026-10-01'
  before '2026-9-30'), drops their time of day, or can no longer read the user's own format
  beside them; then the same for a column of gskAuto, judged to hold dates only when every
  cell it has reads as one. The user's format is set here to one with '/', so that the test
  does not hang on this machine's settings. }
procedure TTyGridGroupsTest.TestAnIsoDateColumnSortsByDate;
const
  D: array[0..5] of string = ('2026-10-01', '2026-9-30 18:00', '2026-02-15', '15/03/2026',
    'soon', '2026-09-30T08:15');
var
  G: TGroupGrid;
  saved: TFormatSettings;
  i: Integer;
begin
  saved := DefaultFormatSettings;
  try
    DefaultFormatSettings.DateSeparator := '/';
    DefaultFormatSettings.ShortDateFormat := 'd/m/yyyy';
    G := NewGrid;
    G.RowCount := 6;
    for i := 0 to 5 do G.Cells[0, i] := D[i];
    (G.Header.Columns.Items[0] as TTyGridColumn).SortKind := gskDate;
    G.SortByColumn(0, sdAscending);
    AssertEquals('gskDate: by date and time, the text that is no date last', '235104',
      DataOrder(G));
    G.Cells[0, 4] := '';                   { a blank cell has no say in what gskAuto finds }
    (G.Header.Columns.Items[0] as TTyGridColumn).SortKind := gskAuto;
    G.SortKind := gskAuto;
    G.SortByColumn(0, sdAscending);
    AssertEquals('gskAuto: found to hold dates, sorted as gskDate', '235104', DataOrder(G));
  finally
    DefaultFormatSettings := saved;
  end;
end;

{ #367: Red if a text shaped like ISO 8601 that names no day or no time (month 13, the 30th
  of February, 25 o'clock) is read some other way -- under a user format yyyy-dd-mm,
  '2026-13-01' would be the 13th of January -- or if '2026-03-02' is not the 2nd of March. }
procedure TTyGridGroupsTest.TestAnIsoShapedTextThatIsNoDateIsNoDate;
const
  D: array[0..4] of string = ('2026-13-01', '2026-03-02', '2026-02-30', '2026-01-05T25:00',
    '2026-02-10');
var
  G: TGroupGrid;
  saved: TFormatSettings;
  i: Integer;
begin
  saved := DefaultFormatSettings;
  try
    DefaultFormatSettings.DateSeparator := '-';
    DefaultFormatSettings.ShortDateFormat := 'yyyy-dd-mm';
    G := NewGrid;
    G.RowCount := 5;
    for i := 0 to 4 do G.Cells[0, i] := D[i];
    (G.Header.Columns.Items[0] as TTyGridColumn).SortKind := gskDate;
    G.SortByColumn(0, sdAscending);
    AssertEquals('ISO first; the others no dates, last', '41023', DataOrder(G));
  finally
    DefaultFormatSettings := saved;
  end;
end;

{ #367: Red if the groups of a column sorted as dates are ordered as text when its texts are
  ISO 8601 and the user's format has another separator: as text '2026-10-01' comes before
  '2026-9-30', and '2026-09-30 18:00' before '2026-09-30T08:15'. Without OnGetGroupKey the
  rows are sorted by the column's cells; with it, the host's keys are ordered as dates only
  when every one of them reads as a date. }
procedure TTyGridGroupsTest.TestIsoGroupKeysAreOrderedAsDates;
const
  D: array[0..3] of string = ('2026-10-01', '2026-9-30', '2026-09-30 18:00',
    '2026-09-30T08:15');
var
  G: TGroupGrid;
  saved: TFormatSettings;
  i: Integer;
begin
  saved := DefaultFormatSettings;
  try
    DefaultFormatSettings.DateSeparator := '/';
    DefaultFormatSettings.ShortDateFormat := 'd/m/yyyy';
    G := NewGrid;
    G.RowCount := 4;
    for i := 0 to 3 do G.Cells[2, i] := D[i];
    (G.Header.Columns.Items[2] as TTyGridColumn).SortKind := gskDate;
    G.GroupByColumn(2);
    AssertEquals('the cells: in date order',
      '2026-9-30=1 2026-09-30T08:15=1 2026-09-30 18:00=1 2026-10-01=1 ', KeysOf(G));
    G.UngroupRows;
    FKeyUpper := False;
    G.OnGetGroupKey := @HookGroupKey;      { the host's keys: the texts as they are }
    G.GroupByColumn(2);
    AssertTrue('precondition: the host was asked', FKeyCalls > 0);
    AssertEquals('the host''s keys: in date order',
      '2026-9-30=1 2026-09-30T08:15=1 2026-09-30 18:00=1 2026-10-01=1 ', KeysOf(G));
  finally
    DefaultFormatSettings := saved;
  end;
end;

initialization
  RegisterTest(TTyGridGroupsTest);
end.
