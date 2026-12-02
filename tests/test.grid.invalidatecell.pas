unit test.grid.invalidatecell;
{$mode objfpc}{$H+}

{ #255: a grid repaints the cells an application names, and leaves the rest of its picture.

  InvalidateCell, InvalidateRow, InvalidateCol and InvalidateRange, under LCL's names. A grid
  could only be invalidated whole, and a whole repaint paints every cell in view: some 30 ms for
  a grid of a dozen columns, however little changed.

  Every test here asks the same two things of the picture after such a paint, against two
  others of the same grid -- the one before, and a whole repaint made afterwards:

    inside the cells that were named, it is the whole repaint, pixel for pixel;
    outside them, it is the picture from before, pixel for pixel.

  The second is seen to mean something by a cell that changed and was NOT named: it still
  shows its old text. And the draw grid, which holds no data and asks its host for every text
  it paints, is counted: a paint of one cell asks for one text.

  CellPaintFrames counts the paints that went this way and PendingCellPaints what is waiting
  for the next one; both are there for these tests, as FastScrollFrames is for the scroll's. }

interface

uses
  {$IFDEF MSWINDOWS}Windows,{$ENDIF}   { first: every unit after it wins a name they share }
  Classes, SysUtils, Types, Forms, Controls, Graphics, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, test.devicescale.support,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Columns, tyControls.Grid;

type
  TGridInvalidateCellTest = class(TTestCase)
  private
    FForm: TForm;
    FTexts: TStringList;     { 'col,row' = text, for the cells given one of their own }
    FAsked: Integer;         { texts the draw grid asked for since it was last set to 0 }
    FAskedCells: string;
    FMarks: TStringList;     { data rows whose texts FormatText marks }
    FHeaderAsks: Integer;    { header sections painted since it was last set to 0 }
    FCellStyleAsks: Integer;
    procedure InkHeader(Sender: TObject; ACol: Integer; var ABackground: TTyFill;
      var ATextColor: TTyColor; var AFontName: string; var AFontSize, AFontWeight: Integer);
    procedure CountCellStyle(Sender: TObject; ACol, ARow: Integer; var ABackground: TTyFill;
      var ATextColor: TTyColor; var AFontName: string; var AFontSize, AFontWeight: Integer;
      var AHAlign: TAlignment; var AVAlign: TTextLayout);
    procedure GiveText(Sender: TObject; ACol, ARow: Integer; var AText: string);
    { OnGetFormat of a string grid: what a cell SHOWS, which the grid does not store. }
    procedure FormatText(Sender: TObject; ACol, ARow: Integer; var AText: string);
    procedure SetText(ACol, ARow: Integer; const AText: string);
    function NewDrawGrid(ARows: Integer): TTyDrawGrid;
    function NewStringGrid(ARows: Integer): TTyStringGrid;
    function Paint(G: TTyCustomGrid; AScale: Integer = 1): TBGRABitmap;
    { A whole repaint of G as it is now. }
    function Whole(G: TTyCustomGrid; AScale: Integer = 1): TBGRABitmap;
    { Pixels of A and B that differ inside ARect / outside every one of ARects. }
    function DifferInside(A, B: TBGRABitmap; const ARect: TRect): Integer;
    function DifferOutside(A, B: TBGRABitmap; const ARects: array of TRect): Integer;
    { The two questions, for a paint that should have repainted ARects and nothing else. }
    procedure CheckOnATranslucentGround(AWithAParent: Boolean);
    procedure CheckOnlyThese(const AWhat: string; ABefore, AAfter, AWhole: TBGRABitmap;
      const ARects: array of TRect);
    procedure HoverCell(G: TTyCustomGrid; ACol, ARow: Integer);
    function RowBand(G: TTyCustomGrid; ARow: Integer): TRect;
    function ColStrip(G: TTyCustomGrid; ACol: Integer): TRect;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ACellNamedIsPaintedAgainAndNothingElse;
    procedure ThePaintOfOneCellAsksForOneText;
    procedure ARowNamedIsPaintedAgainAcrossItsColumns;
    procedure AColumnNamedIsPaintedAgainDownItsRows;
    procedure ARangeNamedIsPaintedAgain;
    procedure CellsNamedOneAfterAnotherArePaintedInOnePaint;
    procedure ACellOutOfViewAsksForNoPaint;
    procedure ANameOutsideTheGridIsPassedOver;
    procedure AfterAScrollTheCellIsPaintedWhereItIsNow;
    procedure AnOrdinaryInvalidateStillPaintsEverything;
    procedure BeforeTheFirstPaintItIsAnOrdinaryInvalidate;
    procedure WhileAnUpdateIsHeldTheWholeGridIsPaintedWhenItEnds;
    procedure AtTwiceTheDeviceScaleToo;
    procedure ASortedStringGridPaintsTheRowWhereItIsShown;
    procedure ACellOfAFixedRowOrColumnIsPaintedAgain;
    procedure AMergedCellIsPaintedAgainWhole;
    procedure RightToLeftTheCellIsPaintedWhereItIs;
    procedure AStringGridCellGivenANewTextStillShowsItAtOnce;
    procedure TheWindowIsAskedToPaintTheNamedCellsAndNoMore;
    procedure AColumnOrABlockIsOneRectangleToPaint;
    procedure WithAThemeThatLetsTheGroundThroughThePixelsAreStillTheWholeRepaints;
    procedure AndWithNothingUnderSuchAGridAtAll;
    procedure TwoCellsOfAColumnLeaveTheRowsBetweenThemAlone;
    procedure ARangeWhoseRowsStandApartIsARectangleForEach;
    procedure TooManyPlacesWaitingBecomeOnePaintOfEverything;
    procedure APaintNobodyAskedForStillPaintsEverything;
    procedure TheHeaderIsPaintedOnlyByAPaintThatReachesIt;
    procedure AScrollTooFarToMoveThePictureIsAWholePaintCellsNamedOrNot;
    procedure InAWindowTheCellNamedIsWhatTheWindowPaints;
    procedure MovingBetweenCellsOnlyPaintsThoseTwoCells;
    procedure MovingWithinTheSameHotRowOrColumnAsksForNoPaint;
    procedure AHotCrossRepaintsOnlyTheAxisThatMoved;
    procedure ADisabledBodyHoverAsksForNoPaint;
    procedure MovingWithinAHotRowRepaintsTheButton;
    procedure HoverInAGridWithVerticalMergesAsksForOneWholePaint;
    procedure MovingBetweenHeadersOnlyPaintsTheHeaderBand;
  end;

implementation

type
  { A draw grid that keeps what it asked its window to paint: a grid in a test has none. }
  TAskingGrid = class(TTyDrawGrid)
  protected
    procedure AskToPaint(const ARect: TRect); override;
  public
    Asked: array of TRect;
    property RealInvalidateCount;
  end;

  TAskingStrGrid = class(TTyStringGrid)
  protected
    procedure AskToPaint(const ARect: TRect); override;
  public
    Asked: array of TRect;
    property RealInvalidateCount;
  end;

  TDrawAcc = class(TTyDrawGrid);
  TStrAcc = class(TTyStringGrid);
  TGridAcc = class(TTyCustomGrid);

const
  CCols = 6;
  CColW = 80;
  CGridW = 500;
  CGridH = 300;

procedure TAskingGrid.AskToPaint(const ARect: TRect);
begin
  SetLength(Asked, Length(Asked) + 1);
  Asked[High(Asked)] := ARect;
end;

procedure TAskingStrGrid.AskToPaint(const ARect: TRect);
begin
  SetLength(Asked, Length(Asked) + 1);
  Asked[High(Asked)] := ARect;
end;

procedure TGridInvalidateCellTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, CGridW + 40, CGridH + 40);
  FTexts := TStringList.Create;
  FMarks := TStringList.Create;
  FAsked := 0;
  FAskedCells := '';
end;

procedure TGridInvalidateCellTest.TearDown;
begin
  FForm.Free;
  FTexts.Free;
  FMarks.Free;
end;

procedure TGridInvalidateCellTest.FormatText(Sender: TObject; ACol, ARow: Integer; var AText: string);
begin
  if FMarks.IndexOf(IntToStr(ARow)) >= 0 then AText := '>> ' + AText;
end;

procedure TGridInvalidateCellTest.InkHeader(Sender: TObject; ACol: Integer; var ABackground: TTyFill;
  var ATextColor: TTyColor; var AFontName: string; var AFontSize, AFontWeight: Integer);
begin
  { The grid asks this once for every section it paints: the count is the sections painted.
    The ink is one no theme gives a header, so a header left unpainted, or painted twice
    over itself, shows in the pictures. }
  Inc(FHeaderAsks);
  ATextColor := TyRGBA(200, 20, 20, 255);
end;

procedure TGridInvalidateCellTest.GiveText(Sender: TObject; ACol, ARow: Integer; var AText: string);
var
  key: string;
begin
  Inc(FAsked);
  key := Format('%d,%d', [ACol, ARow]);
  FAskedCells := FAskedCells + ' ' + key;
  if FTexts.IndexOfName(key) >= 0 then AText := FTexts.Values[key]
  else AText := Format('r%d c%d', [ARow, ACol]);
end;

procedure TGridInvalidateCellTest.CountCellStyle(Sender: TObject; ACol, ARow: Integer;
  var ABackground: TTyFill; var ATextColor: TTyColor; var AFontName: string;
  var AFontSize, AFontWeight: Integer; var AHAlign: TAlignment; var AVAlign: TTextLayout);
begin
  Inc(FCellStyleAsks);
end;

procedure TGridInvalidateCellTest.SetText(ACol, ARow: Integer; const AText: string);
begin
  FTexts.Values[Format('%d,%d', [ACol, ARow])] := AText;
end;

function TGridInvalidateCellTest.NewDrawGrid(ARows: Integer): TTyDrawGrid;
var
  c: Integer;
  col: TTyColumn;
begin
  Result := TAskingGrid.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(0, 0, CGridW, CGridH);
  for c := 0 to CCols - 1 do
  begin
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'col ' + IntToStr(c);
    col.Width := CColW;
  end;
  Result.RowCount := ARows;
  Result.OnGetCellText := @GiveText;
end;

function TGridInvalidateCellTest.NewStringGrid(ARows: Integer): TTyStringGrid;
var
  r, c: Integer;
  col: TTyColumn;
begin
  Result := TAskingStrGrid.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(0, 0, CGridW, CGridH);
  for c := 0 to CCols - 1 do
  begin
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'col ' + IntToStr(c);
    col.Width := CColW;
  end;
  Result.BeginUpdate;
  try
    Result.RowCount := ARows;
    for r := 0 to ARows - 1 do
      for c := 0 to CCols - 1 do
        Result.Cells[c, r] := Format('%.3d c%d', [r, c]);   { zero-padded: sorts as text }
  finally
    Result.EndUpdate;
  end;
end;

function TGridInvalidateCellTest.Paint(G: TTyCustomGrid; AScale: Integer): TBGRABitmap;
begin
  Result := TyPaintOwnSurface(G, AScale);
end;

function TGridInvalidateCellTest.Whole(G: TTyCustomGrid; AScale: Integer): TBGRABitmap;
begin
  G.Invalidate;
  Result := TyPaintOwnSurface(G, AScale);
end;

function TGridInvalidateCellTest.DifferInside(A, B: TBGRABitmap; const ARect: TRect): Integer;
var
  x, y: Integer;
  p, q: PBGRAPixel;
begin
  Result := 0;
  for y := ARect.Top to ARect.Bottom - 1 do
  begin
    if (y < 0) or (y >= A.Height) then Continue;
    p := A.ScanLine[y];
    q := B.ScanLine[y];
    for x := ARect.Left to ARect.Right - 1 do
      if (x >= 0) and (x < A.Width)
         and ((p[x].red <> q[x].red) or (p[x].green <> q[x].green) or (p[x].blue <> q[x].blue)) then
        Inc(Result);
  end;
end;

function TGridInvalidateCellTest.DifferOutside(A, B: TBGRABitmap; const ARects: array of TRect): Integer;
var
  x, y, i: Integer;
  p, q: PBGRAPixel;
  inside: Boolean;
begin
  Result := 0;
  for y := 0 to A.Height - 1 do
  begin
    p := A.ScanLine[y];
    q := B.ScanLine[y];
    for x := 0 to A.Width - 1 do
    begin
      if (p[x].red = q[x].red) and (p[x].green = q[x].green) and (p[x].blue = q[x].blue) then Continue;
      inside := False;
      for i := 0 to High(ARects) do
        if (x >= ARects[i].Left) and (x < ARects[i].Right)
           and (y >= ARects[i].Top) and (y < ARects[i].Bottom) then inside := True;
      if not inside then Inc(Result);
    end;
  end;
end;

procedure TGridInvalidateCellTest.CheckOnlyThese(const AWhat: string;
  ABefore, AAfter, AWhole: TBGRABitmap; const ARects: array of TRect);
var
  i, changed: Integer;
begin
  AssertEquals(AWhat + ': precondition -- the pictures are one size', ABefore.Width, AAfter.Width);
  changed := 0;
  for i := 0 to High(ARects) do
  begin
    AssertFalse(AWhat + ': precondition -- the place asked about is in view', IsRectEmpty(ARects[i]));
    Inc(changed, DifferInside(ABefore, AWhole, ARects[i]));
    AssertEquals(Format('%s: inside (%d,%d %dx%d) it is the whole repaint -- pixels that differ',
      [AWhat, ARects[i].Left, ARects[i].Top, ARects[i].Right - ARects[i].Left,
       ARects[i].Bottom - ARects[i].Top]), 0, DifferInside(AAfter, AWhole, ARects[i]));
  end;
  AssertTrue(AWhat + ': precondition -- the whole repaint differs from the picture before there',
    changed > 0);
  AssertEquals(AWhat + ': outside it is the picture from before -- pixels that differ',
    0, DifferOutside(AAfter, ABefore, ARects));
end;

procedure TGridInvalidateCellTest.HoverCell(G: TTyCustomGrid; ACol, ARow: Integer);
var
  r: TRect;
begin
  r := G.CellVisibleRect(ACol, ARow);
  AssertFalse('the cell to hover is in view', IsRectEmpty(r));
  TGridAcc(G).MouseMove([], (r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
end;

function TGridInvalidateCellTest.RowBand(G: TTyCustomGrid; ARow: Integer): TRect;
var
  a, b: TRect;
begin
  a := G.CellVisibleRect(0, ARow);
  b := G.CellVisibleRect(CCols - 1, ARow);
  Result := Rect(a.Left, a.Top, b.Right, a.Bottom);
  if b.Left < a.Left then Result := Rect(b.Left, a.Top, a.Right, a.Bottom);   { right to left }
end;

function TGridInvalidateCellTest.ColStrip(G: TTyCustomGrid; ACol: Integer): TRect;
var
  r, last: Integer;
  cell: TRect;
begin
  Result := G.CellVisibleRect(ACol, G.TopRow);
  last := G.TopRow;
  for r := G.TopRow + 1 to G.RowCount - 1 do
  begin
    cell := G.CellVisibleRect(ACol, r);
    if IsRectEmpty(cell) then Break;
    Result.Bottom := cell.Bottom;
    last := r;
  end;
  AssertTrue('precondition: the column shows several rows', last > G.TopRow + 3);
end;

procedure TGridInvalidateCellTest.ACellNamedIsPaintedAgainAndNothingElse;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  frames: Integer;
begin
  g := NewDrawGrid(200);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    SetText(2, 3, 'NEW');
    SetText(4, 5, 'ALSO NEW');        { changed, and not named: it must go on showing the old text }
    frames := TGridAcc(g).CellPaintFrames;
    g.InvalidateCell(2, 3);
    AssertEquals('one place is waiting to be painted', 1, TGridAcc(g).PendingCellPaints);
    after := Paint(g);
    AssertEquals('that paint painted the named cell only', frames + 1, TGridAcc(g).CellPaintFrames);
    AssertEquals('and nothing is waiting any more', 0, TGridAcc(g).PendingCellPaints);
    whole_ := Whole(g);
    CheckOnlyThese('the cell 2,3', before, after, whole_, [g.CellVisibleRect(2, 3)]);
    AssertTrue('precondition: the other changed cell shows its new text in a whole repaint',
      DifferInside(before, whole_, g.CellVisibleRect(4, 5)) > 0);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.ThePaintOfOneCellAsksForOneText;
var
  g: TTyDrawGrid;
  inView: Integer;
begin
  g := NewDrawGrid(200);
  FAsked := 0;
  Paint(g).Free;
  inView := FAsked;
  AssertTrue(Format('precondition: a whole paint asks for every text in view (%d)', [inView]), inView >= 40);
  SetText(2, 3, 'NEW');
  g.InvalidateCell(2, 3);
  FAsked := 0;
  FAskedCells := '';
  Paint(g).Free;
  AssertEquals('texts asked for by the paint of one cell (' + Trim(FAskedCells) + ')', 1, FAsked);
  AssertEquals('and it is that cell''s', '2,3', Trim(FAskedCells));
end;

procedure TGridInvalidateCellTest.ARowNamedIsPaintedAgainAcrossItsColumns;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  c: Integer;
begin
  g := NewDrawGrid(200);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    for c := 0 to CCols - 1 do SetText(c, 4, 'ROW' + IntToStr(c));
    SetText(1, 6, 'NOT NAMED');
    g.InvalidateRow(4);
    FAsked := 0;
    after := Paint(g);
    AssertEquals('texts asked for: the row''s, one a column', CCols, FAsked);
    whole_ := Whole(g);
    CheckOnlyThese('the row 4', before, after, whole_, [RowBand(g, 4)]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.AColumnNamedIsPaintedAgainDownItsRows;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  r, inView: Integer;
begin
  g := NewDrawGrid(200);
  FAsked := 0;
  before := Paint(g);
  inView := FAsked;
  after := nil;
  whole_ := nil;
  try
    for r := 0 to 30 do SetText(3, r, 'C' + IntToStr(r));
    SetText(1, 2, 'NOT NAMED');
    g.InvalidateCol(3);
    FAsked := 0;
    after := Paint(g);
    AssertEquals('texts asked for: the column''s, one a row in view', inView div CCols, FAsked);
    whole_ := Whole(g);
    CheckOnlyThese('the column 3', before, after, whole_, [ColStrip(g, 3)]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.ARangeNamedIsPaintedAgain;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  r, c: Integer;
  a, b: TRect;
begin
  g := NewDrawGrid(200);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    for r := 2 to 4 do
      for c := 1 to 3 do SetText(c, r, Format('R%d%d', [c, r]));
    SetText(5, 3, 'NOT NAMED');
    SetText(2, 6, 'NOT NAMED');
    g.InvalidateRange(Rect(1, 2, 3, 4));   { columns 1..3, rows 2..4, as LCL counts a range }
    FAsked := 0;
    after := Paint(g);
    AssertEquals('texts asked for: three columns by three rows', 9, FAsked);
    whole_ := Whole(g);
    a := g.CellVisibleRect(1, 2);
    b := g.CellVisibleRect(3, 4);
    CheckOnlyThese('the range', before, after, whole_, [Rect(a.Left, a.Top, b.Right, b.Bottom)]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.CellsNamedOneAfterAnotherArePaintedInOnePaint;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  frames: Integer;
begin
  g := NewDrawGrid(200);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    SetText(0, 1, 'ONE');
    SetText(5, 7, 'TWO');
    SetText(3, 4, 'NOT NAMED');
    frames := TGridAcc(g).CellPaintFrames;
    g.InvalidateCell(0, 1);
    g.InvalidateCell(5, 7);
    AssertEquals('two places are waiting', 2, TGridAcc(g).PendingCellPaints);
    FAsked := 0;
    after := Paint(g);
    AssertEquals('one paint took both', frames + 1, TGridAcc(g).CellPaintFrames);
    AssertEquals('texts asked for', 2, FAsked);
    whole_ := Whole(g);
    CheckOnlyThese('the two cells', before, after, whole_,
      [g.CellVisibleRect(0, 1), g.CellVisibleRect(5, 7)]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.ACellOutOfViewAsksForNoPaint;
var
  g: TTyDrawGrid;
begin
  g := NewDrawGrid(5000);
  Paint(g).Free;
  AssertTrue('precondition: the row is not in view', IsRectEmpty(g.CellVisibleRect(2, 4000)));
  g.InvalidateCell(2, 4000);
  g.InvalidateRow(4000);
  AssertEquals('nothing is waiting to be painted', 0, TGridAcc(g).PendingCellPaints);
  AssertTrue('and the picture is still good', TGridAcc(g).SurfaceFresh);
end;

procedure TGridInvalidateCellTest.ANameOutsideTheGridIsPassedOver;
var
  g: TTyDrawGrid;
begin
  g := NewDrawGrid(50);
  Paint(g).Free;
  g.InvalidateCell(-1, 3);
  g.InvalidateCell(CCols, 3);
  g.InvalidateCell(2, -1);
  g.InvalidateCell(2, 50);
  g.InvalidateRow(-5);
  g.InvalidateRow(50);
  g.InvalidateCol(-1);
  g.InvalidateCol(CCols);
  g.InvalidateRange(Rect(8, 60, 9, 70));
  AssertEquals('nothing is waiting to be painted', 0, TGridAcc(g).PendingCellPaints);
  AssertTrue('and the picture is still good', TGridAcc(g).SurfaceFresh);
  { a range that reaches past the edges is the part of it that is in the grid }
  g.InvalidateRange(Rect(-3, 2, 1, 3));
  AssertEquals('the part inside is waiting', 1, TGridAcc(g).PendingCellPaints);
  { and one given the wrong way round is the same range }
  g.InvalidateRange(Rect(4, 6, 2, 5));
  AssertEquals('so is a range named from its far corner', 2, TGridAcc(g).PendingCellPaints);
  { and one that begins as far out as a number goes costs what its cells in the grid cost:
    the columns asked about are the grid's own, not every number from there to here }
  g.InvalidateRange(Rect(Low(Integer), 8, 0, 8));
  g.InvalidateRange(Rect(5, 9, High(Integer), 9));
  AssertEquals('and the two that run off to the ends of the numbers', 4, TGridAcc(g).PendingCellPaints);
  FAsked := 0;
  Paint(g).Free;
  AssertEquals('texts asked for: two columns by two rows, three by two, and two cells',
    4 + 6 + 2, FAsked);
end;

procedure TGridInvalidateCellTest.AfterAScrollTheCellIsPaintedWhereItIsNow;
var
  g: TTyDrawGrid;
  after, whole_: TBGRABitmap;
  inView, fast: Integer;
begin
  g := NewDrawGrid(400);
  FAsked := 0;
  Paint(g).Free;
  inView := FAsked;
  after := nil;
  whole_ := nil;
  try
    SetText(2, 8, 'MOVED');
    g.InvalidateCell(2, 8);
    fast := TGridAcc(g).FastScrollFrames;
    g.TopRow := 3;                       { the picture moves before it is painted }
    FAsked := 0;
    after := Paint(g);
    AssertEquals('precondition: the scroll moved the picture and painted the strip that came into view',
      fast + 1, TGridAcc(g).FastScrollFrames);
    AssertTrue(Format('and the paint asked for far fewer texts (%d) than a whole one (%d)', [FAsked, inView]),
      FAsked < inView div 2);
    whole_ := Whole(g);
    AssertEquals('the picture is the whole repaint -- pixels that differ', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
    AssertTrue('precondition: the cell is in view where the scroll put it',
      not IsRectEmpty(g.CellVisibleRect(2, 8)));
  finally
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.AnOrdinaryInvalidateStillPaintsEverything;
var
  g: TTyDrawGrid;
  after, whole_: TBGRABitmap;
  inView, frames: Integer;
begin
  g := NewDrawGrid(200);
  FAsked := 0;
  Paint(g).Free;
  inView := FAsked;
  after := nil;
  whole_ := nil;
  try
    SetText(2, 3, 'NEW');
    SetText(4, 5, 'ALSO NEW');
    frames := TGridAcc(g).CellPaintFrames;
    g.InvalidateCell(2, 3);
    g.Invalidate;                        { everything, after all }
    FAsked := 0;
    after := Paint(g);
    AssertEquals('texts asked for: every one in view', inView, FAsked);
    AssertEquals('it was not a paint of named cells', frames, TGridAcc(g).CellPaintFrames);
    AssertEquals('and nothing is left waiting', 0, TGridAcc(g).PendingCellPaints);
    whole_ := Whole(g);
    AssertEquals('pixels that differ from a whole repaint', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
  finally
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.BeforeTheFirstPaintItIsAnOrdinaryInvalidate;
var
  g: TTyDrawGrid;
  inView: Integer;
begin
  g := NewDrawGrid(200);
  AssertFalse('precondition: there is no picture yet', TGridAcc(g).SurfaceFresh);
  g.InvalidateCell(2, 3);
  AssertEquals('nothing is kept waiting: the whole grid is due', 0, TGridAcc(g).PendingCellPaints);
  FAsked := 0;
  Paint(g).Free;
  inView := FAsked;
  AssertTrue(Format('the first paint asks for every text in view (%d)', [inView]), inView >= 40);
end;

procedure TGridInvalidateCellTest.WhileAnUpdateIsHeldTheWholeGridIsPaintedWhenItEnds;
var
  g: TTyDrawGrid;
  after, whole_: TBGRABitmap;
begin
  g := NewDrawGrid(200);
  Paint(g).Free;
  after := nil;
  whole_ := nil;
  try
    g.BeginUpdate;
    SetText(2, 3, 'NEW');
    SetText(4, 5, 'ALSO NEW');
    g.InvalidateCell(2, 3);
    AssertEquals('held back with everything else', 0, TGridAcc(g).PendingCellPaints);
    g.EndUpdate;
    after := Paint(g);
    whole_ := Whole(g);
    AssertEquals('pixels that differ from a whole repaint', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
  finally
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.AtTwiceTheDeviceScaleToo;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  cell: TRect;
begin
  g := NewDrawGrid(200);
  before := Paint(g, 2);
  after := nil;
  whole_ := nil;
  try
    SetText(2, 3, 'NEW');
    SetText(4, 5, 'ALSO NEW');
    g.InvalidateCell(2, 3);
    FAsked := 0;
    after := Paint(g, 2);
    AssertEquals('texts asked for', 1, FAsked);
    whole_ := Whole(g, 2);
    cell := g.CellVisibleRect(2, 3);
    CheckOnlyThese('the cell 2,3 at twice the scale', before, after, whole_,
      [Rect(cell.Left * 2, cell.Top * 2, cell.Right * 2, cell.Bottom * 2)]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.ASortedStringGridPaintsTheRowWhereItIsShown;
var
  g: TTyStringGrid;
  before, after, whole_: TBGRABitmap;
  frames: Integer;
begin
  { Sorted the other way round, the last data rows are shown first: the row named is a DATA
    row, as in Cells[], and it is painted where it stands on screen. }
  g := NewStringGrid(40);
  g.OnGetFormat := @FormatText;
  g.SortByColumn(0, sdDescending);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    AssertTrue('precondition: data row 37 is in view near the top',
      (not IsRectEmpty(g.CellVisibleRect(0, 37))) and (g.CellVisibleRect(0, 37).Top < 120));
    { What two rows show changes, by a format the grid asks for and does not keep; one of
      them is named. }
    FMarks.Add('37');
    FMarks.Add('33');
    frames := TGridAcc(g).CellPaintFrames;
    g.InvalidateRow(37);
    after := Paint(g);
    AssertEquals('the row was painted by itself', frames + 1, TGridAcc(g).CellPaintFrames);
    whole_ := Whole(g);
    CheckOnlyThese('data row 37 of a sorted grid', before, after, whole_, [RowBand(g, 37)]);
    AssertTrue('precondition: the row that was not named shows its mark in a whole repaint',
      DifferInside(before, whole_, RowBand(g, 33)) > 0);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.ACellOfAFixedRowOrColumnIsPaintedAgain;
var
  g: TTyDrawGrid;
  after, whole_: TBGRABitmap;
begin
  { Rows and columns that do not scroll: whichever way the grid paints them, what it shows
    after is the whole repaint. }
  g := NewDrawGrid(200);
  g.FixedRows := 1;
  g.FixedCols := 1;
  Paint(g).Free;
  g.TopRow := 20;
  Paint(g).Free;
  after := nil;
  whole_ := nil;
  try
    SetText(3, 0, 'FIXED ROW');
    SetText(0, 24, 'FIXED COL');
    SetText(2, 25, 'BODY');
    g.InvalidateCell(3, 0);
    g.InvalidateCell(0, 24);
    g.InvalidateCell(2, 25);
    after := Paint(g);
    whole_ := Whole(g);
    AssertEquals('pixels that differ from a whole repaint', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
  finally
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.AMergedCellIsPaintedAgainWhole;
var
  g: TTyStringGrid;
  after, whole_: TBGRABitmap;
begin
  { A cell that spans rows is painted from the row it starts in. A strip of one of its
    later rows would be emptied and painted without it. A grid that has such a cell is
    painted whole, whatever is named. }
  g := NewStringGrid(40);
  g.OnGetFormat := @FormatText;
  g.MergeCells(1, 2, 2, 3);            { columns 1..2, rows 2..4 are one cell }
  Paint(g).Free;
  after := nil;
  whole_ := nil;
  try
    FMarks.Add('2');                   { what the merged cell shows changes: its text is row 2's }
    FMarks.Add('3');
    g.InvalidateRow(3);                { a row the merged cell crosses, and does not start in }
    AssertEquals('nothing is kept waiting: the whole grid is due', 0, TGridAcc(g).PendingCellPaints);
    after := Paint(g);
    whole_ := Whole(g);
    AssertEquals('pixels that differ from a whole repaint', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
  finally
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.RightToLeftTheCellIsPaintedWhereItIs;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
begin
  g := NewDrawGrid(200);
  g.BiDiMode := bdRightToLeft;
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    SetText(1, 3, 'NEW');
    SetText(4, 5, 'ALSO NEW');
    g.InvalidateCell(1, 3);
    FAsked := 0;
    after := Paint(g);
    AssertEquals('texts asked for', 1, FAsked);
    whole_ := Whole(g);
    CheckOnlyThese('the cell 1,3, right to left', before, after, whole_, [g.CellVisibleRect(1, 3)]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.AStringGridCellGivenANewTextStillShowsItAtOnce;
var
  g: TTyStringGrid;
  before, after, whole_: TBGRABitmap;
begin
  { Nothing changes for an application that names no cell: writing Cells[] repaints, as it
    always did, and what is shown is the whole repaint. }
  g := NewStringGrid(40);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    g.Cells[2, 3] := 'WRITTEN';
    after := Paint(g);
    whole_ := Whole(g);
    AssertEquals('pixels that differ from a whole repaint', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
    AssertTrue('precondition: the new text shows', DifferInside(before, after, g.CellVisibleRect(2, 3)) > 0);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.TheWindowIsAskedToPaintTheNamedCellsAndNoMore;
var
  g: TAskingGrid;
  cell: TRect;
begin
  { Naming a cell has to bring a paint about, or nothing changes on screen until something
    else repaints the grid; and it should not bring a paint of the whole window about. }
  g := NewDrawGrid(5000) as TAskingGrid;
  Paint(g).Free;
  SetLength(g.Asked, 0);
  g.InvalidateCell(2, 3);
  cell := g.CellVisibleRect(2, 3);
  AssertEquals('one rectangle is asked for', 1, Length(g.Asked));
  AssertTrue(Format('and it is the cell''s: (%d,%d)-(%d,%d), the cell at (%d,%d)-(%d,%d)',
    [g.Asked[0].Left, g.Asked[0].Top, g.Asked[0].Right, g.Asked[0].Bottom,
     cell.Left, cell.Top, cell.Right, cell.Bottom]),
    (g.Asked[0].Left = cell.Left) and (g.Asked[0].Top = cell.Top)
    and (g.Asked[0].Right = cell.Right) and (g.Asked[0].Bottom = cell.Bottom));
  SetLength(g.Asked, 0);
  g.InvalidateCell(2, 4000);           { not in view }
  g.InvalidateCell(99, 3);             { not in the grid }
  AssertEquals('nothing is asked for a cell that is not shown', 0, Length(g.Asked));
end;

procedure TGridInvalidateCellTest.AColumnOrABlockIsOneRectangleToPaint;
var
  g: TTyDrawGrid;
  bands: Integer;
begin
  { Each rectangle is a pass over everything the grid paints, cut to that rectangle. A column
    is a dozen rows one under the other: one rectangle, not a dozen. }
  g := NewDrawGrid(200);
  Paint(g).Free;
  bands := TGridAcc(g).CellPaintBands;
  g.InvalidateCol(3);
  Paint(g).Free;
  AssertEquals('rectangles painted for a column', 1, TGridAcc(g).CellPaintBands - bands);
  bands := TGridAcc(g).CellPaintBands;
  g.InvalidateRange(Rect(1, 2, 3, 4));
  Paint(g).Free;
  AssertEquals('for a block of three rows', 1, TGridAcc(g).CellPaintBands - bands);
  bands := TGridAcc(g).CellPaintBands;
  g.InvalidateCell(0, 1);
  g.InvalidateCell(5, 7);
  Paint(g).Free;
  AssertEquals('for two cells apart', 2, TGridAcc(g).CellPaintBands - bands);
end;

procedure TGridInvalidateCellTest.WithAThemeThatLetsTheGroundThroughThePixelsAreStillTheWholeRepaints;
begin
  { In a window a grid lays its parent's ground first, opaque, and its own over that. }
  CheckOnATranslucentGround(True);
end;

procedure TGridInvalidateCellTest.AndWithNothingUnderSuchAGridAtAll;
begin
  { A grid with no parent has no ground but its own, and its picture lets through what it
    is drawn on. Translucent fills laid over what is already there come out darker each
    time: the rectangle is emptied before it is painted, as the whole picture is before a
    whole repaint. }
  CheckOnATranslucentGround(False);
end;

procedure TGridInvalidateCellTest.CheckOnATranslucentGround(AWithAParent: Boolean);
var
  ctl: TTyStyleController;
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  before := nil;
  after := nil;
  whole_ := nil;
  try
    ctl.LoadThemeCss(
      'TyGrid { background: rgba(200, 40, 40, 0.35); color: #000000; border-width: 0px; }' +
      'TyGridCell { background: rgba(40, 40, 200, 0.25); color: #000000; }');
    g := NewDrawGrid(200);
    if not AWithAParent then g.Parent := nil;
    g.Controller := ctl;
    before := Paint(g);
    SetText(2, 3, 'NEW');
    SetText(4, 5, 'ALSO NEW');
    g.InvalidateCell(2, 3);
    after := Paint(g);
    whole_ := Whole(g);
    CheckOnlyThese('the cell 2,3 on a translucent ground', before, after, whole_,
      [g.CellVisibleRect(2, 3)]);
    g.Controller := nil;
  finally
    before.Free;
    after.Free;
    whole_.Free;
    ctl.Free;
  end;
end;

procedure TGridInvalidateCellTest.TooManyPlacesWaitingBecomeOnePaintOfEverything;
var
  g: TTyDrawGrid;
  i, inView: Integer;
begin
  g := NewDrawGrid(200);
  FAsked := 0;
  Paint(g).Free;
  inView := FAsked;
  for i := 1 to 64 do
    g.InvalidateCell(i mod CCols, i mod 10);
  AssertEquals('sixty-four places are kept waiting', 64, TGridAcc(g).PendingCellPaints);
  AssertTrue('and the picture is still good', TGridAcc(g).SurfaceFresh);
  g.InvalidateCell(1, 1);
  AssertFalse('one more, and the whole grid is due', TGridAcc(g).SurfaceFresh);
  FAsked := 0;
  Paint(g).Free;
  AssertEquals('texts asked for by the paint: every one in view', inView, FAsked);
  AssertEquals('and nothing is left waiting', 0, TGridAcc(g).PendingCellPaints);
end;

procedure TGridInvalidateCellTest.APaintNobodyAskedForStillPaintsEverything;
var
  g: TTyDrawGrid;
  inView, frames: Integer;
begin
  { A paint that comes with no cell named -- the window was uncovered -- is as it was: the
    whole grid. Only a paint with cells waiting is a paint of cells. }
  g := NewDrawGrid(200);
  FAsked := 0;
  Paint(g).Free;
  inView := FAsked;
  frames := TGridAcc(g).CellPaintFrames;
  FAsked := 0;
  Paint(g).Free;
  AssertEquals('texts asked for: every one in view', inView, FAsked);
  AssertEquals('it was not a paint of named cells', frames, TGridAcc(g).CellPaintFrames);
end;

procedure TGridInvalidateCellTest.TheHeaderIsPaintedOnlyByAPaintThatReachesIt;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  sections, fast: Integer;
begin
  { A header's captions are drawn anew in every frame, and drawn where the clip cuts them
    away whole they still cost half as much: twelve of them were most of what the paint of
    one cell took. A paint of cells, and of the strip a scroll uncovers, lies under the
    header and does not paint it. }
  g := NewDrawGrid(400);
  g.OnGetHeaderStyle := @InkHeader;
  FHeaderAsks := 0;
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    sections := FHeaderAsks;
    AssertTrue('precondition: a whole paint paints the header''s sections', sections > 3);

    SetText(2, 3, 'NEW');
    g.InvalidateCell(2, 3);
    FHeaderAsks := 0;
    after := Paint(g);
    AssertEquals('header sections painted by the paint of one cell', 0, FHeaderAsks);
    whole_ := Whole(g);
    CheckOnlyThese('the cell 2,3, under a header in an ink of its own', before, after, whole_,
      [g.CellVisibleRect(2, 3)]);
    AssertEquals('precondition: the whole repaint it was compared with painted the header -- its sections',
      sections, FHeaderAsks);

    FreeAndNil(after);
    FreeAndNil(whole_);
    fast := TGridAcc(g).FastScrollFrames;
    g.TopRow := 3;
    FHeaderAsks := 0;
    after := Paint(g);
    AssertEquals('precondition: the scroll moved the picture and painted the strip that came into view',
      fast + 1, TGridAcc(g).FastScrollFrames);
    AssertEquals('header sections painted by that strip', 0, FHeaderAsks);
    whole_ := Whole(g);
    AssertEquals('and the picture is the whole repaint, header and all -- pixels that differ', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
    AssertEquals('a whole paint paints every section still', sections, FHeaderAsks);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.AScrollTooFarToMoveThePictureIsAWholePaintCellsNamedOrNot;
var
  g: TTyDrawGrid;
  after, whole_: TBGRABitmap;
  inView, frames, fast: Integer;
begin
  { A scroll further than the view is tall leaves nothing of the picture to move. The paint
    is a whole one; that cells were named before it does not make it a paint of cells, which
    would leave the rows from before the scroll on screen. }
  g := NewDrawGrid(400);
  FAsked := 0;
  Paint(g).Free;
  inView := FAsked;
  after := nil;
  whole_ := nil;
  try
    g.InvalidateCell(2, 3);
    AssertEquals('precondition: the cell is waiting', 1, TGridAcc(g).PendingCellPaints);
    frames := TGridAcc(g).CellPaintFrames;
    fast := TGridAcc(g).FastScrollFrames;
    g.TopRow := 200;
    AssertTrue('precondition: the scroll left the picture good, to be moved if it can be',
      TGridAcc(g).SurfaceFresh);
    FAsked := 0;
    after := Paint(g);
    AssertEquals('precondition: the picture could not be moved', fast, TGridAcc(g).FastScrollFrames);
    AssertEquals('paints of named cells', frames, TGridAcc(g).CellPaintFrames);
    AssertEquals('texts asked for: every one in view', inView, FAsked);
    whole_ := Whole(g);
    AssertEquals('pixels that differ from a whole repaint', 0,
      DifferInside(after, whole_, Rect(0, 0, after.Width, after.Height)));
  finally
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.InAWindowTheCellNamedIsWhatTheWindowPaints;
{$IFDEF MSWINDOWS}
var
  g: TTyDrawGrid;
  col: TTyColumn;
  c, frames: Integer;
  upd, cell: TRect;
begin
  { The grids of the other tests keep what they would have asked a window for. This one is
    in a window, and shown: naming a cell leaves that window with the cell to paint and
    nothing more, and the paint that follows is a paint of that cell. }
  g := TTyDrawGrid.Create(FForm);
  g.Parent := FForm;
  g.SetBounds(0, 0, CGridW, CGridH);
  for c := 0 to CCols - 1 do
  begin
    col := g.Header.Columns.Add as TTyColumn;
    col.Text := 'col ' + IntToStr(c);
    col.Width := CColW;
  end;
  g.RowCount := 200;
  g.OnGetCellText := @GiveText;
  FForm.Show;
  try
    Application.ProcessMessages;
    g.Update;                            { the first paint, the window's own }
    if not TGridAcc(g).SurfaceFresh then
      Ignore('no window is painted in this session, so there is none to ask');
    AssertFalse('precondition: the window has nothing left to paint',
      Windows.GetUpdateRect(g.Handle, upd, False));

    SetText(2, 3, 'NEW');
    g.InvalidateCell(2, 3);
    cell := g.CellVisibleRect(2, 3);
    AssertTrue('the window has something to paint', Windows.GetUpdateRect(g.Handle, upd, False));
    AssertTrue(Format('and it is the cell: (%d,%d)-(%d,%d), the cell at (%d,%d)-(%d,%d)',
      [upd.Left, upd.Top, upd.Right, upd.Bottom, cell.Left, cell.Top, cell.Right, cell.Bottom]),
      (upd.Left = cell.Left) and (upd.Top = cell.Top)
      and (upd.Right = cell.Right) and (upd.Bottom = cell.Bottom));
    AssertTrue('the picture is not called stale', TGridAcc(g).SurfaceFresh);

    frames := TGridAcc(g).CellPaintFrames;
    FAsked := 0;
    g.Update;
    AssertEquals('the paint that follows is a paint of named cells', frames + 1,
      TGridAcc(g).CellPaintFrames);
    AssertEquals('texts it asked for', 1, FAsked);
    AssertFalse('and the window has nothing left to paint',
      Windows.GetUpdateRect(g.Handle, upd, False));
  finally
    FForm.Hide;
  end;
end;
{$ELSE}
begin
  { What a window has been asked to paint is read back with the platform's own call; the
    other platforms' are not written here. }
end;
{$ENDIF}

procedure TGridInvalidateCellTest.TwoCellsOfAColumnLeaveTheRowsBetweenThemAlone;
var
  g: TTyDrawGrid;
  before, after, whole_: TBGRABitmap;
  bands: Integer;
begin
  { Rows one under the other are painted as one rectangle. Two cells of a column with rows
    between them are not one under the other. }
  g := NewDrawGrid(200);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    SetText(2, 1, 'UPPER');
    SetText(2, 5, 'LOWER');
    SetText(2, 3, 'BETWEEN');            { changed, and not named }
    bands := TGridAcc(g).CellPaintBands;
    g.InvalidateCell(2, 1);
    g.InvalidateCell(2, 5);
    FAsked := 0;
    after := Paint(g);
    AssertEquals('texts asked for', 2, FAsked);
    AssertEquals('rectangles painted', 2, TGridAcc(g).CellPaintBands - bands);
    whole_ := Whole(g);
    CheckOnlyThese('two cells of column 2', before, after, whole_,
      [g.CellVisibleRect(2, 1), g.CellVisibleRect(2, 5)]);
    AssertTrue('precondition: the cell between them shows its new text in a whole repaint',
      DifferInside(before, whole_, g.CellVisibleRect(2, 3)) > 0);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.ARangeWhoseRowsStandApartIsARectangleForEach;
var
  g: TAskingStrGrid;
  r0, r1: TRect;
  bands, i: Integer;

  function Across(ARow: Integer): TRect;
  begin
    Result := g.CellVisibleRect(1, ARow);
    UnionRect(Result, Result, g.CellVisibleRect(2, ARow));
  end;

  function Same(const A, B: TRect): Boolean;
  begin
    Result := (A.Left = B.Left) and (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom);
  end;

begin
  { A range is of DATA rows, and sorted they need not stand together: here data row 1 is
    shown under data rows 2 and 3. The range of rows 0 and 1 is two rectangles, the window
    is asked for both, and the rows between them are in neither. }
  g := NewStringGrid(40) as TAskingStrGrid;
  g.Cells[0, 1] := '003x';               { after '003 c0' and before '004 c0' }
  g.SortByColumn(0, sdAscending);
  Paint(g).Free;
  r0 := Across(0);
  r1 := Across(1);
  AssertTrue('precondition: both rows are in view', (not IsRectEmpty(r0)) and (not IsRectEmpty(r1)));
  AssertTrue(Format('precondition: with rows between them (row 0 ends at %d, row 1 begins at %d)',
    [r0.Bottom, r1.Top]), r1.Top >= r0.Bottom + 2 * (r0.Bottom - r0.Top));
  SetLength(g.Asked, 0);
  bands := TGridAcc(g).CellPaintBands;
  g.InvalidateRange(Rect(1, 0, 2, 1));
  AssertEquals('rectangles the window is asked for', 2, Length(g.Asked));
  for i := 0 to 1 do
    AssertTrue(Format('rectangle %d is one of the two rows: (%d,%d)-(%d,%d)',
      [i, g.Asked[i].Left, g.Asked[i].Top, g.Asked[i].Right, g.Asked[i].Bottom]),
      Same(g.Asked[i], r0) or Same(g.Asked[i], r1));
  AssertFalse('and they are not the same one twice', Same(g.Asked[0], g.Asked[1]));
  Paint(g).Free;
  AssertEquals('rectangles painted', 2, TGridAcc(g).CellPaintBands - bands);
end;

procedure TGridInvalidateCellTest.MovingBetweenCellsOnlyPaintsThoseTwoCells;
var
  g: TAskingGrid;
  oldCell, newCell: TRect;
  before, after, whole_: TBGRABitmap;
  invalidates: Integer;
begin
  g := NewDrawGrid(200) as TAskingGrid;
  g.StyleOverride := '--grid-hover: cell; --grid-hover-bg: #FF0000';
  g.FixedRows := 1;
  g.FixedCols := 1;
  g.GridLineWidth := 4;
  oldCell := g.CellVisibleRect(0, 0);
  newCell := g.CellVisibleRect(4, 5);
  HoverCell(g, 0, 0);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    invalidates := g.RealInvalidateCount;
    FAsked := 0;
    SetLength(g.Asked, 0);
    HoverCell(g, 4, 5);
    AssertEquals('no whole invalidation', invalidates, g.RealInvalidateCount);
    AssertEquals('two rectangles sent to the window', 2, Length(g.Asked));
    AssertTrue('the old cell', EqualRect(oldCell, g.Asked[0]));
    AssertTrue('the new cell', EqualRect(newCell, g.Asked[1]));
    after := Paint(g);
    AssertEquals('texts requested', 2, FAsked);
    whole_ := Whole(g);
    CheckOnlyThese('hover moved from a frozen cell to the body', before, after, whole_,
      [oldCell, newCell]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.MovingWithinTheSameHotRowOrColumnAsksForNoPaint;
var
  g: TAskingGrid;
  invalidates: Integer;
begin
  g := NewDrawGrid(200) as TAskingGrid;
  g.StyleOverride := '--grid-hover: row';
  HoverCell(g, 1, 2);
  Paint(g).Free;
  invalidates := g.RealInvalidateCount;
  SetLength(g.Asked, 0);
  HoverCell(g, 3, 2);
  AssertEquals('same row, no whole invalidation', invalidates, g.RealInvalidateCount);
  AssertEquals('same row, no paint request', 0, Length(g.Asked));

  g.StyleOverride := '--grid-hover: column';
  Paint(g).Free;
  invalidates := g.RealInvalidateCount;
  HoverCell(g, 3, 4);
  AssertEquals('same column, no whole invalidation', invalidates, g.RealInvalidateCount);
  AssertEquals('same column, no paint request', 0, Length(g.Asked));
end;

procedure TGridInvalidateCellTest.ADisabledBodyHoverAsksForNoPaint;
var
  g: TAskingStrGrid;
  before, whole_: TBGRABitmap;
  invalidates: Integer;
begin
  g := NewStringGrid(40) as TAskingStrGrid;
  g.StyleOverride := '--grid-hover: none';
  g.CellDisplays[2, 3] := gcdButton;
  before := Paint(g);
  whole_ := nil;
  try
    invalidates := g.RealInvalidateCount;
    SetLength(g.Asked, 0);
    HoverCell(g, 1, 3);
    HoverCell(g, 2, 3);
    AssertEquals('no whole invalidation', invalidates, g.RealInvalidateCount);
    AssertEquals('no paint request', 0, Length(g.Asked));
    whole_ := Whole(g);
    AssertEquals('the button cell has no hover look', 0,
      DifferInside(before, whole_, g.CellVisibleRect(2, 3)));
  finally
    before.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.AHotCrossRepaintsOnlyTheAxisThatMoved;
var
  g: TAskingGrid;
  before, after, whole_: TBGRABitmap;
begin
  g := NewDrawGrid(200) as TAskingGrid;
  g.StyleOverride := '--grid-hover: cross; --grid-hover-bg: #FF0000';
  HoverCell(g, 2, 1);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    SetLength(g.Asked, 0);
    FAsked := 0;
    HoverCell(g, 2, 4);
    AssertEquals('only the two rows are requested', 2, Length(g.Asked));
    after := Paint(g);
    AssertEquals('texts requested from the old and new rows', 2 * CCols, FAsked);
    whole_ := Whole(g);
    CheckOnlyThese('the column of the cross stayed in place', before, after, whole_,
      [RowBand(g, 1), RowBand(g, 4)]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.MovingWithinAHotRowRepaintsTheButton;
var
  g: TAskingStrGrid;
  button: TRect;
  before, after, whole_: TBGRABitmap;
begin
  g := NewStringGrid(40) as TAskingStrGrid;
  g.StyleOverride := '--grid-hover: row';
  g.CellDisplays[2, 3] := gcdButton;
  button := g.CellVisibleRect(2, 3);
  HoverCell(g, 2, 3);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    SetLength(g.Asked, 0);
    HoverCell(g, 3, 3);
    AssertEquals('one rectangle sent to the window', 1, Length(g.Asked));
    AssertTrue('the button is the only cell that changes', EqualRect(button, g.Asked[0]));
    after := Paint(g);
    whole_ := Whole(g);
    CheckOnlyThese('the button loses hover within the same row', before, after, whole_, [button]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

procedure TGridInvalidateCellTest.HoverInAGridWithVerticalMergesAsksForOneWholePaint;
var
  g: TAskingStrGrid;
  invalidates: Integer;
begin
  g := NewStringGrid(40) as TAskingStrGrid;
  g.MergeCells(1, 2, 2, 3);
  g.StyleOverride := '--grid-hover: cross';
  HoverCell(g, 1, 2);
  Paint(g).Free;
  invalidates := g.RealInvalidateCount;
  HoverCell(g, 4, 5);
  AssertEquals('one whole invalidation covers every affected region',
    invalidates + 1, g.RealInvalidateCount);
  AssertEquals('no partial paint request', 0, Length(g.Asked));
end;

procedure TGridInvalidateCellTest.MovingBetweenHeadersOnlyPaintsTheHeaderBand;
var
  g: TAskingGrid;
  before, after, whole_: TBGRABitmap;
  invalidates: Integer;
begin
  g := NewDrawGrid(200) as TAskingGrid;
  g.Header.Options := g.Header.Options + [hoHotTrack];
  g.OnGetCellStyle := @CountCellStyle;
  g.StyleOverride := '--grid-hover: none; --grid-header-hover-bg: #FF0000';
  TGridAcc(TTyCustomGrid(g)).MouseMove([], CColW div 2, 8);
  before := Paint(g);
  after := nil;
  whole_ := nil;
  try
    invalidates := g.RealInvalidateCount;
    FAsked := 0;
    FCellStyleAsks := 0;
    SetLength(g.Asked, 0);
    TGridAcc(TTyCustomGrid(g)).MouseMove([], 5 * CColW div 2, 8);
    AssertEquals('no whole invalidation', invalidates, g.RealInvalidateCount);
    AssertEquals('one rectangle sent to the window', 1, Length(g.Asked));
    AssertEquals('the rectangle ends at the first data row', g.CellRect(0, 0).Top,
      g.Asked[0].Bottom);
    after := Paint(g);
    AssertEquals('no body cells requested', 0, FAsked);
    AssertEquals('no body cell styles requested', 0, FCellStyleAsks);
    whole_ := Whole(g);
    CheckOnlyThese('hover moved between two header sections', before, after, whole_, [g.Asked[0]]);
  finally
    before.Free;
    after.Free;
    whole_.Free;
  end;
end;

initialization
  RegisterTest(TGridInvalidateCellTest);
end.
