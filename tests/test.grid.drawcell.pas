unit test.grid.drawcell;
{$mode objfpc}{$H+}

{ #266: a draw grid asks its host to paint a cell.

  OnDrawCell was TTyStringGrid's alone. The draw grid, which holds no data and asks its host for
  everything it shows, could be given a text and a style for a cell and could not be given the
  cell: the hook the event hangs on, DoDrawCell, was there in the draw grid and asked nobody.

  What is asked of the event here is what the string grid's has always done:

    the host is asked once about each cell being painted, and about no other;
    it is handed the part of the cell that is in view, after the cell's ground is laid;
    a cell it takes gets nothing more from the grid, and what it drew there is in the picture;
    a cell it leaves is painted as if nobody had been asked.

  And two things about where the event is declared. On the string grid it is published, as it
  was, so a form that names a handler still loads. On the draw grid it is not, on the 3.0 line:
  that line adds no published member, so that a form saved with it loads with an earlier 3.0. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Forms, Controls, Graphics, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, test.devicescale.support,
  tyControls.Types, tyControls.Painter, tyControls.Controller, tyControls.Base,
  tyControls.Columns, tyControls.Grid;

type
  TDrawGridDrawCellTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FSender: TObject;           { the grid a call should name }
    FTextsAsked: Integer;       { texts asked for since it was last set to 0 }
    FEmptyCol: Integer;         { GiveText gives this column no text; -1 = none }
    FCalls: Integer;            { cells the host was asked about since it was last set to 0 }
    FAsked: string;             { ' col,row' for each of them, in the order asked }
    FTakeCol: Integer;          { the column the host takes; -1 = none }
    FTakeRow: Integer;          { and the row of it; -1 = every row }
    FFillTaken: Boolean;        { the host fills what it takes with HostInk }
    FWrong: string;             { what a call was given that it should not have been }
    FClipped: Integer;          { calls about a cell partly out of view }
    FGroundSeen: TBGRAPixel;    { the middle of the first cell taken, as the host found it }
    FGroundTaken: Boolean;
    procedure GiveText(Sender: TObject; ACol, ARow: Integer; var AText: string);
    procedure DrawCell(Sender: TObject; ACol, ARow: Integer; const ARect: TRect;
      APainter: TTyPainter; var AHandled: Boolean);
    function NewDrawGrid(ARows: Integer): TTyDrawGrid;
    function NewStringGrid(ARows: Integer): TTyStringGrid;
    { What the grid has waiting to paint, painted. }
    function Paint(G: TTyCustomGrid): TBGRABitmap;
    { A whole repaint of G as it is now. }
    function Whole(G: TTyCustomGrid): TBGRABitmap;
    function Differ(A, B: TBGRABitmap; const ARect: TRect): Integer;
    function DifferOutside(A, B: TBGRABitmap; const ARect: TRect): Integer;
    { Cells of the first ARows rows that have a part in view. }
    function CellsInView(G: TTyCustomGrid; ARows: Integer): Integer;
    { Cells in FAsked more than once. }
    function AskedTwice: Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TheHostIsAskedOnceAboutEachCellInView;
    procedure ACellItTakesGetsNoTextFromTheGrid;
    procedure ACellItLeavesIsPaintedAsIfNobodyWasAsked;
    procedure WhatItDrawsIsInThePictureOverTheCellsGround;
    procedure ACellPartlyOutOfViewIsHandedThePartInView;
    procedure APaintOfOneCellAsksAboutThatCell;
    procedure AStringGridsHostIsAskedTheSameWay;
    procedure OnTheStringGridItIsStillPublished;
    procedure OnTheDrawGridItIsNotPublishedOnThe30Line;
  end;

implementation

type
  TGridAcc = class(TTyCustomGrid);

const
  CCols = 10;
  CColW = 80;
  CGridW = 500;
  CGridH = 300;

function HostInk: TBGRAPixel;
begin
  Result := BGRA(200, 20, 20, 255);
end;

function SameRect(const A, B: TRect): Boolean;
begin
  Result := (A.Left = B.Left) and (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom);
end;

procedure TDrawGridDrawCellTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, CGridW + 40, CGridH + 40);
  FCtl := TTyStyleController.Create(nil);
  FSender := nil;
  FTextsAsked := 0;
  FEmptyCol := -1;
  FCalls := 0;
  FAsked := '';
  FTakeCol := -1;
  FTakeRow := -1;
  FFillTaken := False;
  FWrong := '';
  FClipped := 0;
  FGroundTaken := False;
end;

procedure TDrawGridDrawCellTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

procedure TDrawGridDrawCellTest.GiveText(Sender: TObject; ACol, ARow: Integer; var AText: string);
begin
  Inc(FTextsAsked);
  if ACol = FEmptyCol then AText := ''
  else AText := Format('r%d c%d', [ARow, ACol]);
end;

procedure TDrawGridDrawCellTest.DrawCell(Sender: TObject; ACol, ARow: Integer; const ARect: TRect;
  APainter: TTyPainter; var AHandled: Boolean);
var
  vis, dev: TRect;
begin
  Inc(FCalls);
  FAsked := FAsked + Format(' %d,%d', [ACol, ARow]);
  if Sender <> FSender then FWrong := FWrong + ' sender';
  if AHandled then FWrong := FWrong + Format(' taken-already(%d,%d)', [ACol, ARow]);
  if APainter = nil then
  begin
    FWrong := FWrong + ' no-painter';
    Exit;
  end;
  vis := TTyCustomGrid(Sender).CellVisibleRect(ACol, ARow);
  if not SameRect(ARect, vis) then
    FWrong := FWrong + Format(' rect(%d,%d: %d,%d-%d,%d, in view %d,%d-%d,%d)',
      [ACol, ARow, ARect.Left, ARect.Top, ARect.Right, ARect.Bottom,
       vis.Left, vis.Top, vis.Right, vis.Bottom]);
  if not SameRect(vis, TGridAcc(Sender).CellRect(ACol, ARow)) then Inc(FClipped);

  if ACol <> FTakeCol then Exit;
  if (FTakeRow >= 0) and (ARow <> FTakeRow) then Exit;
  AHandled := True;
  dev := APainter.Dev(ARect);
  if not FGroundTaken then
  begin
    FGroundSeen := APainter.Bitmap.GetPixel((dev.Left + dev.Right) div 2, (dev.Top + dev.Bottom) div 2);
    FGroundTaken := True;
  end;
  if FFillTaken then APainter.Bitmap.FillRect(dev, HostInk, dmSet);
end;

function TDrawGridDrawCellTest.NewDrawGrid(ARows: Integer): TTyDrawGrid;
var
  c: Integer;
  col: TTyColumn;
begin
  Result := TTyDrawGrid.Create(FForm);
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
  FSender := Result;
end;

function TDrawGridDrawCellTest.NewStringGrid(ARows: Integer): TTyStringGrid;
var
  r, c: Integer;
  col: TTyColumn;
begin
  Result := TTyStringGrid.Create(FForm);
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
        Result.Cells[c, r] := Format('r%d c%d', [r, c]);
  finally
    Result.EndUpdate;
  end;
  FSender := Result;
end;

function TDrawGridDrawCellTest.Paint(G: TTyCustomGrid): TBGRABitmap;
begin
  Result := TyPaintOwnSurface(G, 1);
end;

function TDrawGridDrawCellTest.Whole(G: TTyCustomGrid): TBGRABitmap;
begin
  G.Invalidate;
  Result := TyPaintOwnSurface(G, 1);
end;

function TDrawGridDrawCellTest.Differ(A, B: TBGRABitmap; const ARect: TRect): Integer;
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

function TDrawGridDrawCellTest.DifferOutside(A, B: TBGRABitmap; const ARect: TRect): Integer;
var
  x, y: Integer;
  p, q: PBGRAPixel;
begin
  Result := 0;
  for y := 0 to A.Height - 1 do
  begin
    p := A.ScanLine[y];
    q := B.ScanLine[y];
    for x := 0 to A.Width - 1 do
    begin
      if (p[x].red = q[x].red) and (p[x].green = q[x].green) and (p[x].blue = q[x].blue) then Continue;
      if (x >= ARect.Left) and (x < ARect.Right) and (y >= ARect.Top) and (y < ARect.Bottom) then Continue;
      Inc(Result);
    end;
  end;
end;

function TDrawGridDrawCellTest.CellsInView(G: TTyCustomGrid; ARows: Integer): Integer;
var
  r, c: Integer;
begin
  Result := 0;
  for r := 0 to ARows - 1 do
    for c := 0 to CCols - 1 do
      if not IsRectEmpty(G.CellVisibleRect(c, r)) then Inc(Result);
end;

function TDrawGridDrawCellTest.AskedTwice: Integer;
var
  l: TStringList;
  i: Integer;
begin
  Result := 0;
  l := TStringList.Create;
  try
    l.Delimiter := ' ';
    l.StrictDelimiter := True;
    l.DelimitedText := Trim(FAsked);
    l.Sort;
    for i := 1 to l.Count - 1 do
      if l[i] = l[i - 1] then Inc(Result);
  finally
    l.Free;
  end;
end;

procedure TDrawGridDrawCellTest.TheHostIsAskedOnceAboutEachCellInView;
var
  g: TTyDrawGrid;
  inView: Integer;
begin
  g := NewDrawGrid(200);
  FTextsAsked := 0;
  Whole(g).Free;
  inView := CellsInView(g, 200);
  AssertTrue(Format('precondition: the grid shows a good many cells (%d)', [inView]), inView >= 40);
  AssertEquals('precondition: a paint asks for the text of each of them', inView, FTextsAsked);

  g.OnDrawCell := @DrawCell;
  Whole(g).Free;
  AssertEquals('cells the host was asked about', inView, FCalls);
  AssertEquals('cells it was asked about twice', 0, AskedTwice);
  AssertEquals('what a call was given that it should not have been', '', Trim(FWrong));
  AssertTrue('the first cell is one of them', Pos(' 0,0 ', FAsked + ' ') > 0);
end;

procedure TDrawGridDrawCellTest.ACellItTakesGetsNoTextFromTheGrid;
var
  g: TTyDrawGrid;
  base, empty, taken: TBGRABitmap;
  cell, strip: TRect;
begin
  g := NewDrawGrid(200);
  base := Whole(g);                       { every cell with its text }
  empty := nil;
  taken := nil;
  try
    FEmptyCol := 2;
    empty := Whole(g);                    { column 2 given no text: cells nobody drew in }
    FEmptyCol := -1;
    cell := g.CellVisibleRect(2, 0);
    strip := Rect(cell.Left, cell.Top, cell.Right, base.Height);
    AssertTrue('precondition: the column shows its texts when nobody takes it',
      Differ(base, empty, strip) > 0);

    FTakeCol := 2;                        { the host takes the column, and draws nothing }
    g.OnDrawCell := @DrawCell;
    taken := Whole(g);
    AssertTrue('precondition: the host was asked', FCalls > 0);
    AssertEquals('pixels that differ from the picture with that column empty', 0,
      Differ(taken, empty, Rect(0, 0, taken.Width, taken.Height)));
  finally
    base.Free;
    empty.Free;
    taken.Free;
  end;
end;

procedure TDrawGridDrawCellTest.ACellItLeavesIsPaintedAsIfNobodyWasAsked;
var
  g: TTyDrawGrid;
  base, asked: TBGRABitmap;
begin
  g := NewDrawGrid(200);
  base := Whole(g);
  asked := nil;
  try
    g.OnDrawCell := @DrawCell;            { asked about every cell, and takes none }
    asked := Whole(g);
    AssertTrue('precondition: the host was asked', FCalls > 0);
    AssertEquals('pixels that differ from the picture with nobody to ask', 0,
      Differ(asked, base, Rect(0, 0, asked.Width, asked.Height)));
  finally
    base.Free;
    asked.Free;
  end;
end;

procedure TDrawGridDrawCellTest.WhatItDrawsIsInThePictureOverTheCellsGround;
var
  g: TTyDrawGrid;
  base, pic: TBGRABitmap;
  cell: TRect;
  cx, cy: Integer;
  ground, px: TBGRAPixel;
begin
  { A theme in which a cell's ground is not the grid's: what the host finds under its cell is
    the cell's. }
  FCtl.LoadThemeCss(
    'TyGrid { background: #ffffff; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: #d0e8ff; color: #000000; }');
  g := NewDrawGrid(200);
  g.Controller := FCtl;
  FEmptyCol := 2;                         { no text in the column: its cells are ground only }
  base := Whole(g);
  pic := nil;
  try
    cell := g.CellVisibleRect(2, 3);
    cx := (cell.Left + cell.Right) div 2;
    cy := (cell.Top + cell.Bottom) div 2;
    ground := base.GetPixel(cx, cy);
    AssertTrue(Format('precondition: the cell has the ground the theme gives cells (#%.2x%.2x%.2x)',
      [ground.red, ground.green, ground.blue]),
      (ground.red = $d0) and (ground.green = $e8) and (ground.blue = $ff));

    FTakeCol := 2;
    FTakeRow := 3;
    FFillTaken := True;
    g.OnDrawCell := @DrawCell;
    pic := Whole(g);
    AssertTrue('precondition: the host took the cell', FGroundTaken);
    AssertTrue(Format('the host found the cell''s ground laid (#%.2x%.2x%.2x, alpha %d)',
      [FGroundSeen.red, FGroundSeen.green, FGroundSeen.blue, FGroundSeen.alpha]),
      (FGroundSeen.red = $d0) and (FGroundSeen.green = $e8) and (FGroundSeen.blue = $ff)
      and (FGroundSeen.alpha = 255));

    px := pic.GetPixel(cx, cy);
    AssertTrue(Format('the middle of the cell is what the host drew (#%.2x%.2x%.2x)',
      [px.red, px.green, px.blue]), (px.red = 200) and (px.green = 20) and (px.blue = 20));
    px := pic.GetPixel(cell.Left + 3, cell.Top + 3);
    AssertTrue(Format('and so is its corner (#%.2x%.2x%.2x)', [px.red, px.green, px.blue]),
      (px.red = 200) and (px.green = 20) and (px.blue = 20));
    AssertEquals('pixels outside the cell that differ from the picture before', 0,
      DifferOutside(pic, base, cell));
    g.Controller := nil;
  finally
    base.Free;
    pic.Free;
  end;
end;

procedure TDrawGridDrawCellTest.ACellPartlyOutOfViewIsHandedThePartInView;
var
  g: TTyDrawGrid;
  vis, full: TRect;
begin
  { A column that scrolls is cut by the columns that do not. The host is handed what is left
    of its cells, and is not asked about one of which nothing is left. }
  g := NewDrawGrid(200);
  g.FixedCols := 1;
  Whole(g).Free;
  TGridAcc(g).ScrollX := 30;
  vis := g.CellVisibleRect(1, 0);
  full := TGridAcc(g).CellRect(1, 0);
  AssertTrue(Format('precondition: column 1 is partly under the fixed column (in view from %d, begins at %d)',
    [vis.Left, full.Left]), (not IsRectEmpty(vis)) and (vis.Left > full.Left));

  g.OnDrawCell := @DrawCell;
  Whole(g).Free;
  AssertTrue('precondition: the host was asked about cells partly out of view', FClipped > 0);
  AssertEquals('what a call was given that it should not have been', '', Trim(FWrong));
  AssertTrue('precondition: column 1 was asked about', Pos(' 1,0 ', FAsked + ' ') > 0);

  TGridAcc(g).ScrollX := CColW + 10;      { nothing of column 1 is left }
  AssertTrue('precondition: column 1 is out of view', IsRectEmpty(g.CellVisibleRect(1, 0)));
  FCalls := 0;
  FAsked := '';
  Whole(g).Free;
  AssertTrue('precondition: the host was asked about the cells in view', FCalls > 0);
  AssertEquals('calls about column 1 (' + Trim(FAsked) + ')', 0, Pos(' 1,', FAsked));
end;

procedure TDrawGridDrawCellTest.APaintOfOneCellAsksAboutThatCell;
var
  g: TTyDrawGrid;
begin
  { #255: a cell named is painted by itself. Its host is asked about it, and about no other. }
  g := NewDrawGrid(200);
  g.OnDrawCell := @DrawCell;
  Whole(g).Free;
  AssertTrue('precondition: a whole paint asks about every cell in view', FCalls >= 40);
  FCalls := 0;
  FAsked := '';
  g.InvalidateCell(2, 3);
  Paint(g).Free;
  AssertEquals('cells the host was asked about (' + Trim(FAsked) + ')', 1, FCalls);
  AssertEquals('and it is that cell', '2,3', Trim(FAsked));
end;

procedure TDrawGridDrawCellTest.AStringGridsHostIsAskedTheSameWay;
var
  g: TTyStringGrid;
  inView: Integer;
begin
  { The string grid's event is the draw grid's: one declaration, one place that asks. }
  g := NewStringGrid(40);
  Whole(g).Free;
  inView := CellsInView(g, 40);
  AssertTrue(Format('precondition: the grid shows a good many cells (%d)', [inView]), inView >= 40);
  g.OnDrawCell := @DrawCell;
  Whole(g).Free;
  AssertEquals('cells the host was asked about', inView, FCalls);
  AssertEquals('cells it was asked about twice', 0, AskedTwice);
  AssertEquals('what a call was given that it should not have been', '', Trim(FWrong));
end;

procedure TDrawGridDrawCellTest.OnTheStringGridItIsStillPublished;
var
  info: PPropInfo;
begin
  { A form that names a handler for a string grid's OnDrawCell reads it as a published
    property, or does not load. }
  info := GetPropInfo(TTyStringGrid, 'OnDrawCell');
  AssertTrue('TTyStringGrid.OnDrawCell is published', info <> nil);
  AssertTrue('and it is an event', info^.PropType^.Kind = tkMethod);
end;

procedure TDrawGridDrawCellTest.OnTheDrawGridItIsNotPublishedOnThe30Line;
begin
  { The 3.0 line adds no published member: a form saved with 3.0.5 that named a handler here
    would not load with 3.0.4. On this line the event is assigned from code. }
  AssertTrue('TTyDrawGrid.OnDrawCell is not published on the 3.0 line',
    GetPropInfo(TTyDrawGrid, 'OnDrawCell') = nil);
end;

initialization
  RegisterTest(TDrawGridDrawCellTest);
end.
