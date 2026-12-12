unit test.gridpanel.spans;
{$mode objfpc}{$H+}
{ #472: TTyGridPanel cell spans (ColSpan / RowSpan), the 'auto' track kind and the next-free-slot
  placement of a cell given no slot. The pure resolver first, then the panel, then the form file. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, ExtCtrls, StdCtrls, fpcunit, testregistry,
  tyControls.GridPanel;
type
  TTyGridSpanMathTest = class(TTestCase)
  private
    function Cells(const AData: array of Integer): TTyGridSpanCells;
  published
    procedure TestNoSpanEachCellItsOwnSlot;
    procedure TestColSpanCoversTheCellToTheRight;
    procedure TestRowSpanCoversTheCellBelow;
    procedure TestBlockSpanCoversTheRectangle;
    procedure TestSpanStopsAtTheGridEdge;
    procedure TestEarlierSpanStopsALaterOneAcross;
    procedure TestReadingOrderNotArrayOrder;
    procedure TestTwoCellsInOneSlotDoNotCoverEachOther;
    procedure TestCellOutsideTheGridIsNeitherPlacedNorCovered;
    procedure TestSpanBelowOneCountsAsOne;
    procedure TestNextFreeSlotIsInReadingOrder;
    procedure TestNextFreeSlotSkipsACoveredSlot;
    procedure TestNextFreeSlotOfAFullGrid;
    procedure TestParseAuto;
    procedure TestAutoTrackTakesItsMeasuredLength;
  end;

  TTyGridSpanPanelTest = class(TTestCase)
  private
    FForm: TForm;
    function MakeGrid(ACols, ARows, AW, AH: Integer): TTyGridPanel;
    function Child(ACell: TTyGridCell; AW, AH: Integer): TPanel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestColSpanWidensTheCell;
    procedure TestRowSpanDeepensTheCell;
    procedure TestACoveredCellKeepsWhatItHolds;
    procedure TestASmallerSpanBringsTheCoveredCellBack;
    procedure TestASlotGivenBackGetsACell;
    procedure TestACoveredSlotGetsNoNewCell;
    procedure TestAutoColumnIsAsWideAsItsContent;
    procedure TestAutoColumnFollowsTheContent;
    procedure TestAutoRowIsAsTallAsItsContent;
    procedure TestEmptyAutoTrackTakesNothing;
    procedure TestASpanningCellDoesNotSizeAnAutoColumn;
    procedure TestAutoColumnTakesTheWidestCell;
    procedure TestACellWithoutASlotTakesTheNextFreeOne;
    procedure TestACellInAFullGridAddsARow;
    procedure TestACellGivenASlotKeepsIt;
    procedure TestParentFirstThenColAndRowAddsNoRow;
    procedure TestShownGridWaitsForExplicitCoordinates;
    procedure TestWaitingCellSurvivesSettingItsSpan;
    procedure TestACoveredCellIsHiddenAndSkippedByTab;
  end;

  TTyGridSpanStreamTest = class(TTestCase)
  published
    procedure TestSpansSurviveTheFormFile;
    procedure TestStreamedCellsWithoutSlotsArePlaced;
    procedure TestStreamedCoveredSlotGetsNoExtraCell;
  end;

implementation

type
  THostForm = class(TForm)
  published
    Grid: TTyGridPanel;
  end;

  TFormCrack = class(TForm);   // FindNextControl is protected

{ ---- TTyGridSpanMathTest ---- }

{ Quadruples: Col, Row, ColSpan, RowSpan. }
function TTyGridSpanMathTest.Cells(const AData: array of Integer): TTyGridSpanCells;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, Length(AData) div 4);
  for i := 0 to High(Result) do
  begin
    Result[i].Col := AData[i * 4];
    Result[i].Row := AData[i * 4 + 1];
    Result[i].ColSpan := AData[i * 4 + 2];
    Result[i].RowSpan := AData[i * 4 + 3];
  end;
end;

procedure TTyGridSpanMathTest.TestNoSpanEachCellItsOwnSlot;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([0, 0, 1, 1, 1, 0, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1]), 2, 2);
  AssertEquals('four placements', 4, Length(p));
  AssertFalse('no cell covered (0)', p[0].Covered);
  AssertFalse('no cell covered (3)', p[3].Covered);
  AssertEquals('span 1 across', 1, p[3].ColSpan);
  AssertEquals('span 1 down', 1, p[3].RowSpan);
end;

procedure TTyGridSpanMathTest.TestColSpanCoversTheCellToTheRight;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([0, 0, 2, 1, 1, 0, 1, 1, 2, 0, 1, 1]), 3, 1);
  AssertEquals('the spanning cell gets two columns', 2, p[0].ColSpan);
  AssertTrue('the cell under the span is covered', p[1].Covered);
  AssertEquals('a covered cell gets no span', 0, p[1].ColSpan);
  AssertFalse('the cell past the span is not', p[2].Covered);
end;

procedure TTyGridSpanMathTest.TestRowSpanCoversTheCellBelow;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([0, 0, 1, 2, 1, 0, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1]), 2, 2);
  AssertEquals('two rows', 2, p[0].RowSpan);
  AssertEquals('one column', 1, p[0].ColSpan);
  AssertTrue('(0,1) covered', p[2].Covered);
  AssertFalse('(1,0) not', p[1].Covered);
  AssertFalse('(1,1) not', p[3].Covered);
end;

procedure TTyGridSpanMathTest.TestBlockSpanCoversTheRectangle;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([0, 0, 2, 2, 1, 0, 1, 1, 0, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1, 1]), 3, 2);
  AssertEquals('2 across', 2, p[0].ColSpan);
  AssertEquals('2 down', 2, p[0].RowSpan);
  AssertTrue('(1,0)', p[1].Covered);
  AssertTrue('(0,1)', p[2].Covered);
  AssertTrue('(1,1)', p[3].Covered);
  AssertFalse('(2,1) is outside the block', p[4].Covered);
end;

procedure TTyGridSpanMathTest.TestSpanStopsAtTheGridEdge;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([1, 1, 5, 9]), 3, 2);
  AssertEquals('across to the last column', 2, p[0].ColSpan);
  AssertEquals('down to the last row', 1, p[0].RowSpan);
end;

procedure TTyGridSpanMathTest.TestEarlierSpanStopsALaterOneAcross;
var p: TTyGridPlacements;
begin
  { B at (1,0) reaches down into (1,1); A at (0,1) asks for two columns, (1,1) among them. B is
    first in reading order (row 0), so A stops short. }
  p := TyGridResolveSpans(Cells([0, 1, 2, 1, 1, 0, 1, 2]), 2, 2);
  AssertEquals('B keeps its two rows', 2, p[1].RowSpan);
  AssertEquals('A stops before B''s slot', 1, p[0].ColSpan);
  AssertFalse('A itself is not covered', p[0].Covered);
end;

procedure TTyGridSpanMathTest.TestReadingOrderNotArrayOrder;
var p: TTyGridPlacements;
begin
  { The cell at (1,0) comes first in the array; the one at (0,0) still comes first in reading
    order, so its span wins and (1,0) is covered. }
  p := TyGridResolveSpans(Cells([1, 0, 1, 1, 0, 0, 2, 1]), 2, 1);
  AssertTrue('(1,0) under (0,0)''s span', p[0].Covered);
  AssertEquals('(0,0) spans both', 2, p[1].ColSpan);
end;

procedure TTyGridSpanMathTest.TestTwoCellsInOneSlotDoNotCoverEachOther;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([1, 0, 1, 1, 1, 0, 1, 1]), 2, 1);
  AssertFalse('first', p[0].Covered);
  AssertFalse('second', p[1].Covered);
  AssertEquals('both laid out at the slot', 1, p[1].ColSpan);
end;

procedure TTyGridSpanMathTest.TestCellOutsideTheGridIsNeitherPlacedNorCovered;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([5, 0, 1, 1, -1, -1, 1, 1]), 2, 1);
  AssertFalse('outside: not covered', p[0].Covered);
  AssertEquals('outside: no span', 0, p[0].ColSpan);
  AssertFalse('no slot: not covered', p[1].Covered);
  AssertEquals('no slot: no span', 0, p[1].RowSpan);
end;

procedure TTyGridSpanMathTest.TestSpanBelowOneCountsAsOne;
var p: TTyGridPlacements;
begin
  p := TyGridResolveSpans(Cells([0, 0, 0, -3, 1, 0, 1, 1]), 2, 1);
  AssertEquals('across 1', 1, p[0].ColSpan);
  AssertEquals('down 1', 1, p[0].RowSpan);
  AssertFalse('its neighbour is not covered', p[1].Covered);
end;

procedure TTyGridSpanMathTest.TestNextFreeSlotIsInReadingOrder;
var c, r: Integer;
begin
  AssertTrue('a slot is free', TyGridNextFreeSlot(Cells([0, 0, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1]),
    2, 2, c, r));
  AssertEquals('column of the first free slot', 0, c);
  AssertEquals('row of the first free slot', 1, r);
  AssertTrue('again', TyGridNextFreeSlot(Cells([0, 0, 1, 1]), 2, 2, c, r));
  AssertEquals('across the row first', 1, c);
  AssertEquals('then down', 0, r);
end;

procedure TTyGridSpanMathTest.TestNextFreeSlotSkipsACoveredSlot;
var c, r: Integer;
begin
  { (0,0) reaches down over (0,1); (1,0) holds its own. The first free slot is (1,1). }
  AssertTrue('a slot is free', TyGridNextFreeSlot(Cells([0, 0, 1, 2, 1, 0, 1, 1]), 2, 2, c, r));
  AssertEquals('column', 1, c);
  AssertEquals('row', 1, r);
end;

procedure TTyGridSpanMathTest.TestNextFreeSlotOfAFullGrid;
var c, r: Integer;
begin
  AssertFalse('nothing free', TyGridNextFreeSlot(Cells([0, 0, 2, 1]), 2, 1, c, r));
  AssertEquals('column -1', -1, c);
  AssertEquals('row -1', -1, r);
end;

procedure TTyGridSpanMathTest.TestParseAuto;
var t: TTyGridTracks;
begin
  t := TyParseGridTracks('auto, *, AUTO, 40', 0);
  AssertEquals('four tracks', 4, Length(t));
  AssertTrue('auto', t[0].Kind = tgtAuto);
  AssertTrue('star', t[1].Kind = tgtStar);
  AssertTrue('any case', t[2].Kind = tgtAuto);
  AssertTrue('absolute', t[3].Kind = tgtAbsolute);
  AssertEquals('absolute value', 40, t[3].Value);
end;

procedure TTyGridSpanMathTest.TestAutoTrackTakesItsMeasuredLength;
var t: TTyGridTracks; s: TTyGridIntArray;
begin
  SetLength(t, 3);
  t[0].Kind := tgtAuto;    t[0].Value := 55;
  t[1].Kind := tgtStar;    t[1].Value := 1;
  t[2].Kind := tgtPercent; t[2].Value := 10;
  s := TyGridTrackSizes(300, 0, t);
  AssertEquals('auto takes its length', 55, s[0]);
  AssertEquals('the star takes what is left', 300 - 55 - 30, s[1]);
end;

{ ---- TTyGridSpanPanelTest ---- }

procedure TTyGridSpanPanelTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TTyGridSpanPanelTest.TearDown;
begin
  FForm.Free;
end;

function TTyGridSpanPanelTest.MakeGrid(ACols, ARows, AW, AH: Integer): TTyGridPanel;
begin
  Result := TTyGridPanel.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.Spacing := 0;
  Result.SetBounds(0, 0, AW, AH);
  Result.ColumnCount := ACols;
  Result.RowCount := ARows;
end;

function TTyGridSpanPanelTest.Child(ACell: TTyGridCell; AW, AH: Integer): TPanel;
begin
  Result := TPanel.Create(FForm);
  Result.Parent := ACell;
  Result.SetBounds(0, 0, AW, AH);
end;

procedure TTyGridSpanPanelTest.TestColSpanWidensTheCell;
var g: TTyGridPanel; a, b, c: TTyGridCell;
begin
  g := MakeGrid(3, 1, 300, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  b := TTyGridCell(g.Cells[1, 0]);
  c := TTyGridCell(g.Cells[2, 0]);
  a.ColSpan := 2;
  AssertEquals('the spanning cell covers two columns', 200, a.Width);
  AssertTrue('the cell under it is covered', b.Covered);
  AssertEquals('and given no room', 0, b.Width);
  AssertFalse('the third cell is not covered', c.Covered);
  AssertEquals('and keeps its column', 200, c.Left);
  AssertEquals('no cell made or dropped', 3, g.CellCount);
end;

procedure TTyGridSpanPanelTest.TestRowSpanDeepensTheCell;
var g: TTyGridPanel; a, b: TTyGridCell;
begin
  g := MakeGrid(2, 2, 200, 200);
  a := TTyGridCell(g.Cells[1, 0]);
  b := TTyGridCell(g.Cells[1, 1]);
  a.RowSpan := 2;
  AssertEquals('two rows tall', 200, a.Height);
  AssertEquals('one column wide', 100, a.Width);
  AssertTrue('(1,1) covered', b.Covered);
  AssertEquals('(1,1) given no room', 0, b.Height);
end;

procedure TTyGridSpanPanelTest.TestACoveredCellKeepsWhatItHolds;
var g: TTyGridPanel; a, b: TTyGridCell; p: TPanel;
begin
  g := MakeGrid(2, 1, 200, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  b := TTyGridCell(g.Cells[1, 0]);
  p := Child(b, 30, 20);
  a.ColSpan := 2;
  AssertSame('the covered cell still holds its control', b, p.Parent);
  AssertSame('and is still the grid''s', g, b.Parent);
end;

procedure TTyGridSpanPanelTest.TestASmallerSpanBringsTheCoveredCellBack;
var g: TTyGridPanel; a, b: TTyGridCell;
begin
  g := MakeGrid(2, 1, 200, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  b := TTyGridCell(g.Cells[1, 0]);
  a.ColSpan := 2;
  a.ColSpan := 1;
  AssertFalse('no longer covered', b.Covered);
  AssertEquals('its column again', 100, b.Width);
  AssertEquals('at its place', 100, b.Left);
  AssertEquals('the first cell is one column again', 100, a.Width);
end;

procedure TTyGridSpanPanelTest.TestASlotGivenBackGetsACell;
var g: TTyGridPanel; a: TTyGridCell;
begin
  g := MakeGrid(2, 1, 200, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  a.ColSpan := 2;
  g.Cells[1, 0].Free;      // the covered cell deleted, as in the designer
  AssertEquals('one cell left', 1, g.CellCount);
  a.ColSpan := 1;
  AssertEquals('the slot given back gets a cell', 2, g.CellCount);
  AssertNotNull('at (1,0)', g.Cells[1, 0]);
  AssertEquals('laid out in its column', 100, TTyGridCell(g.Cells[1, 0]).Left);
end;

procedure TTyGridSpanPanelTest.TestACoveredSlotGetsNoNewCell;
var g: TTyGridPanel; a: TTyGridCell;
begin
  g := MakeGrid(2, 1, 300, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  a.ColSpan := 2;
  g.Cells[1, 0].Free;
  g.ColumnCount := 3;      // EnsureCells runs over a covered slot
  AssertNull('the covered slot stays without a cell', g.Cells[1, 0]);
  AssertNotNull('the new column gets one', g.Cells[2, 0]);
  AssertEquals('two cells', 2, g.CellCount);
end;

procedure TTyGridSpanPanelTest.TestAutoColumnIsAsWideAsItsContent;
var g: TTyGridPanel; a, b: TTyGridCell;
begin
  g := MakeGrid(2, 1, 300, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  b := TTyGridCell(g.Cells[1, 0]);
  Child(a, 80, 20);
  g.ColumnSizes := 'auto, *';
  AssertEquals('the auto column is as wide as the control in it', 80, a.Width);
  AssertEquals('the star column takes the rest', 220, b.Width);
  AssertEquals('and starts after it', 80, b.Left);
end;

procedure TTyGridSpanPanelTest.TestAutoColumnFollowsTheContent;
var g: TTyGridPanel; a: TTyGridCell; p: TPanel;
begin
  g := MakeGrid(2, 1, 300, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  p := Child(a, 80, 20);
  g.ColumnSizes := 'auto, *';
  p.Width := 120;
  AssertEquals('a wider control widens the auto column at once', 120, a.Width);
  AssertEquals('the next column moves', 120, TTyGridCell(g.Cells[1, 0]).Left);
end;

procedure TTyGridSpanPanelTest.TestAutoRowIsAsTallAsItsContent;
var g: TTyGridPanel; a, b: TTyGridCell;
begin
  g := MakeGrid(1, 2, 100, 300);
  a := TTyGridCell(g.Cells[0, 0]);
  b := TTyGridCell(g.Cells[0, 1]);
  Child(a, 40, 35);
  g.RowSizes := 'auto, *';
  AssertEquals('the auto row is as tall as its content', 35, a.Height);
  AssertEquals('the star row takes the rest', 265, b.Height);
end;

procedure TTyGridSpanPanelTest.TestEmptyAutoTrackTakesNothing;
var g: TTyGridPanel;
begin
  g := MakeGrid(2, 1, 300, 100);
  g.ColumnSizes := 'auto, *';
  AssertEquals('an empty auto column takes nothing', 0, TTyGridCell(g.Cells[0, 0]).Width);
  AssertEquals('the star column takes all', 300, TTyGridCell(g.Cells[1, 0]).Width);
end;

procedure TTyGridSpanPanelTest.TestASpanningCellDoesNotSizeAnAutoColumn;
var g: TTyGridPanel; a: TTyGridCell;
begin
  g := MakeGrid(3, 1, 300, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  Child(a, 150, 20);
  a.ColSpan := 2;
  g.ColumnSizes := 'auto, auto, *';
  AssertEquals('both auto columns are empty of single-column cells', 0, a.Width);
  AssertEquals('so the star column takes all', 300, TTyGridCell(g.Cells[2, 0]).Width);
end;

procedure TTyGridSpanPanelTest.TestAutoColumnTakesTheWidestCell;
var g: TTyGridPanel;
begin
  g := MakeGrid(2, 2, 300, 100);
  Child(TTyGridCell(g.Cells[0, 0]), 90, 20);   // the widest first: the largest wins, not the last
  Child(TTyGridCell(g.Cells[0, 1]), 60, 20);
  g.ColumnSizes := 'auto, *';
  AssertEquals('the widest cell of the column', 90, TTyGridCell(g.Cells[0, 0]).Width);
  AssertEquals('both rows alike', 90, TTyGridCell(g.Cells[0, 1]).Width);
end;

procedure TTyGridSpanPanelTest.TestACellWithoutASlotTakesTheNextFreeOne;
var g: TTyGridPanel; c: TTyGridCell;
begin
  g := MakeGrid(2, 2, 200, 200);
  g.Cells[1, 0].Free;      // (1,0) free
  c := TTyGridCell.Create(FForm);
  c.Parent := g;           // no Col, no Row
  AssertEquals('not seated yet: code may still give it a slot', -1, c.Col);
  g.ReAlign;               // the grid's next layout
  AssertEquals('the free column', 1, c.Col);
  AssertEquals('the free row', 0, c.Row);
  AssertEquals('no row added', 2, g.RowCount);
  AssertEquals('laid out there', 100, c.Left);
end;

procedure TTyGridSpanPanelTest.TestACellInAFullGridAddsARow;
var g: TTyGridPanel; c: TTyGridCell;
begin
  g := MakeGrid(2, 2, 200, 300);
  c := TTyGridCell.Create(FForm);
  c.Parent := g;
  g.ReAlign;
  AssertEquals('a row is added', 3, g.RowCount);
  AssertEquals('the new cell starts it', 0, c.Col);
  AssertEquals('in the new row', 2, c.Row);
  AssertEquals('the rest of the row is filled', 6, g.CellCount);
  AssertTrue('and the new cell has room', c.Height > 0);
end;

procedure TTyGridSpanPanelTest.TestACellGivenASlotKeepsIt;
var g: TTyGridPanel; c: TTyGridCell;
begin
  g := MakeGrid(2, 2, 200, 200);
  g.Cells[0, 0].Free;      // a free slot the cell is NOT asking for
  c := TTyGridCell.Create(FForm);
  c.Col := 1;
  c.Row := 1;
  c.Parent := g;
  AssertEquals('keeps its column', 1, c.Col);
  AssertEquals('keeps its row', 1, c.Row);
  AssertEquals('no row added', 2, g.RowCount);
end;

{ Code that sets Parent first and Col / Row right after gets that slot: no row is added for a
  free slot the grid would have picked at once. }
procedure TTyGridSpanPanelTest.TestParentFirstThenColAndRowAddsNoRow;
var g: TTyGridPanel; c: TTyGridCell;
begin
  g := MakeGrid(2, 2, 200, 150);
  c := TTyGridCell.Create(FForm);
  c.Parent := g;
  c.Col := 1;
  c.Row := 1;
  g.ReAlign;
  AssertEquals('no row added', 2, g.RowCount);
  AssertEquals('one cell more, no row of them', 5, g.CellCount);
  AssertEquals('at the slot asked for', 1, c.Row);
  AssertEquals('the rows keep their height', 75, c.Height);
end;

procedure TTyGridSpanPanelTest.TestShownGridWaitsForExplicitCoordinates;
var g: TTyGridPanel; c: TTyGridCell;
begin
  g := MakeGrid(2, 2, 200, 150);
  FForm.Show;
  c := TTyGridCell.Create(FForm);
  c.Parent := g;
  c.Col := 1;
  c.Row := 1;
  Application.ProcessMessages;
  AssertEquals('no row was added to the shown grid', 2, g.RowCount);
  AssertEquals('the cell stays at the requested column', 1, c.Col);
  AssertEquals('the cell stays at the requested row', 1, c.Row);
end;

procedure TTyGridSpanPanelTest.TestWaitingCellSurvivesSettingItsSpan;
var g: TTyGridPanel; c: TTyGridCell;
begin
  g := MakeGrid(2, 2, 200, 150);
  c := TTyGridCell.Create(FForm);
  c.Name := 'WaitingCell';
  c.Parent := g;
  c.ColSpan := 2;
  AssertTrue('setting a span keeps the pending cell', FForm.FindComponent('WaitingCell') = c);
  g.ReAlign;
  AssertEquals('the cell starts a new row', 2, c.Row);
  AssertEquals('the new cell spans both columns', 200, c.Width);
end;

{ A covered cell is out of reach: its controls are not Tab stops, and its published Visible is
  left alone. }
procedure TTyGridSpanPanelTest.TestACoveredCellIsHiddenAndSkippedByTab;
var g: TTyGridPanel; a, b: TTyGridCell; e1, e2: TEdit;
begin
  FForm.SetBounds(0, 0, 300, 200);
  g := MakeGrid(2, 1, 200, 100);
  a := TTyGridCell(g.Cells[0, 0]);
  b := TTyGridCell(g.Cells[1, 0]);
  e1 := TEdit.Create(FForm);
  e1.Parent := a;
  e2 := TEdit.Create(FForm);
  e2.Parent := b;
  FForm.Show;
  AssertTrue('precondition: reachable', e2.CanFocus);
  AssertTrue('precondition: Tab goes from one edit to the other',
    TFormCrack(FForm).FindNextControl(e1, True, True, False) = e2);
  a.ColSpan := 2;
  AssertTrue('the cell keeps its Visible', b.Visible);
  AssertFalse('but is out of sight', b.IsControlVisible);
  AssertFalse('its edit cannot take the focus', e2.CanFocus);
  AssertTrue('Tab from the first edit does not land on it',
    TFormCrack(FForm).FindNextControl(e1, True, True, False) <> e2);
  a.ColSpan := 1;
  AssertTrue('uncovered, reachable again', e2.CanFocus);
end;

{ ---- TTyGridSpanStreamTest ---- }

function CellList(G: TTyGridPanel): string;
var i: Integer; c: TTyGridCell;
begin
  Result := ' [';
  for i := 0 to G.CellCount - 1 do
  begin
    c := TTyGridCell(G.CellAt(i));
    Result := Result + Format(' %s(%d,%d)', [c.Name, c.Col, c.Row]);
  end;
  Result := Result + ' ]';
end;

function ReadForm(const AText: string): THostForm;
var
  src: TStringStream;
  bin: TMemoryStream;
begin
  Result := THostForm.CreateNew(nil);
  src := TStringStream.Create(AText);
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(src, bin);
    bin.Position := 0;
    bin.ReadComponent(Result);
  finally
    bin.Free;
    src.Free;
  end;
end;

procedure TTyGridSpanStreamTest.TestSpansSurviveTheFormFile;
var
  src, dst: THostForm;
  ms: TMemoryStream;
  a: TTyGridCell;
begin
  src := THostForm.CreateNew(nil);
  dst := THostForm.CreateNew(nil);
  ms := TMemoryStream.Create;
  try
    src.Name := 'HostForm1';
    src.Grid := TTyGridPanel.Create(src);
    src.Grid.Name := 'Grid';
    src.Grid.Parent := src;
    src.Grid.Spacing := 0;
    src.Grid.SetBounds(0, 0, 300, 100);
    src.Grid.ColumnCount := 3;
    src.Grid.RowCount := 1;
    src.Grid.ColumnSizes := 'auto, *, *';
    a := TTyGridCell(src.Grid.Cells[1, 0]);
    a.Name := 'SpanCell';
    a.ColSpan := 2;
    TTyGridCell(src.Grid.Cells[0, 0]).Name := 'C0';
    TTyGridCell(src.Grid.Cells[2, 0]).Name := 'C2';
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertEquals('three cells, no doubling', 3, dst.Grid.CellCount);
    a := dst.FindComponent('SpanCell') as TTyGridCell;
    AssertEquals('ColSpan read back', 2, a.ColSpan);
    AssertEquals('RowSpan default read back', 1, a.RowSpan);
    AssertEquals('ColumnSizes read back', 'auto, *, *', dst.Grid.ColumnSizes);
    AssertTrue('the cell under the span is covered after loading',
      (dst.FindComponent('C2') as TTyGridCell).Covered);
    AssertEquals('the spanning cell covers both star columns', 300, a.Width);
  finally
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

procedure TTyGridSpanStreamTest.TestStreamedCellsWithoutSlotsArePlaced;
var f: THostForm;
begin
  f := ReadForm(
    'object HostForm1: THostForm' + LineEnding +
    '  object Grid: TTyGridPanel' + LineEnding +
    '    ColumnCount = 2' + LineEnding +
    '    RowCount = 1' + LineEnding +
    '    object A: TTyGridCell' + LineEnding +
    '    end' + LineEnding +
    '    object B: TTyGridCell' + LineEnding +
    '    end' + LineEnding +
    '  end' + LineEnding +
    'end');
  try
    AssertEquals('two cells, none dropped, none added' + CellList(f.Grid), 2, f.Grid.CellCount);
    AssertEquals('the first read takes (0,0)', 0, (f.FindComponent('A') as TTyGridCell).Col);
    AssertEquals('the second takes (1,0)', 1, (f.FindComponent('B') as TTyGridCell).Col);
    AssertEquals('in row 0', 0, (f.FindComponent('B') as TTyGridCell).Row);
    AssertEquals('no row added', 1, f.Grid.RowCount);
  finally
    f.Free;
  end;
end;

procedure TTyGridSpanStreamTest.TestStreamedCoveredSlotGetsNoExtraCell;
var f: THostForm;
begin
  { A form saved after the covered cell was deleted: (0,0) spans both columns and nothing sits at
    (1,0). Loading must not seat a cell there. }
  f := ReadForm(
    'object HostForm1: THostForm' + LineEnding +
    '  object Grid: TTyGridPanel' + LineEnding +
    '    ColumnCount = 2' + LineEnding +
    '    RowCount = 1' + LineEnding +
    '    object A: TTyGridCell' + LineEnding +
    '      Col = 0' + LineEnding +
    '      Row = 0' + LineEnding +
    '      ColSpan = 2' + LineEnding +
    '    end' + LineEnding +
    '  end' + LineEnding +
    'end');
  try
    AssertEquals('one cell', 1, f.Grid.CellCount);
    AssertNull('none under the span', f.Grid.Cells[1, 0]);
  finally
    f.Free;
  end;
end;

initialization
  RegisterClass(TTyGridPanel);
  RegisterClass(TTyGridCell);
  RegisterTest(TTyGridSpanMathTest);
  RegisterTest(TTyGridSpanPanelTest);
  RegisterTest(TTyGridSpanStreamTest);
end.
