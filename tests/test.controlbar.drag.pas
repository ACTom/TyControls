unit test.controlbar.drag;
{$mode objfpc}{$H+}

{ #477: a control bar's bands are dragged by their grippers, as in VCL's TControlBar.

  Along a row (past a neighbour's middle), onto another row, below the last row onto a row of
  its own; a row started on purpose keeps a break (BandBreak) that a form gives back from its
  children's positions. BandGrippers draws a gripper before every band; RowSnap = False lets
  bands keep their heights; AutoDrag hands a band dragged out of the bar to drag-and-drop.

  The form has no handle: Lay runs the bar's alignment, and a drag lays out between moves as
  the real bar's Realign does. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms, LCLType, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Panel,
  tyControls.ControlBar;

type
  TBarDragProbe = class(TTyControlBar)
  public
    procedure Lay;
    function Content: TRect;
    function GripAt(X, Y: Integer): TControl;
    function Grip(AControl: TControl): TRect;
    procedure Down(X, Y: Integer);
    procedure MoveTo(X, Y: Integer);
    procedure Up(X, Y: Integer);
    { a whole drag of AControl's grip by (ADx, ADy), laid out after each step }
    procedure DragGrip(AControl: TControl; AToX, AToY: Integer);
  end;

  TControlBarPackExTest = class(TTestCase)
  published
    procedure WithNoExtrasItIsTheOldPacking;
    procedure ABreakStartsARow;
    procedure ABreakOnTheFirstBandIsInert;
    procedure PerBandGrippersIndentEveryBand;
    procedure WithoutRowSnapBandsKeepTheirHeights;
    procedure ABandOfItsOwnHeightGrowsItsRow;
    procedure AShortBandAloneReservesTheRowHeight;
    procedure WithoutRowSnapOwnHeightsChangeNothing;
    procedure TheRowsReadBackOffTheRects;
    procedure RowAtIsTheDivisionForEvenRows;
    procedure RowAtFollowsRowsOfTheirOwnHeight;
  end;

  TControlBarDragTest = class(TTestCase)
  private
    FForm: TForm;
    FBar: TBarDragProbe;
    A, B, C: TControl;
    FLog: string;
    FRefuse: Boolean;
    FKeepDrag: Boolean;
    procedure Three(AW: Integer = 100);
    procedure BeginMove(Sender: TObject; Control: TControl; var AllowMove: Boolean);
    procedure Moved(Sender: TObject; Control: TControl);
    procedure Ended(Sender: TObject; Control: TControl);
    procedure DragOut(Sender: TObject; Control: TControl; var Drag: Boolean);
    function Order: string;
    function LoadForm(const ABody: string): TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TheRowGripperGrabsTheRowsFirstBand;
    procedure WithBandGrippersEveryBandHasOne;
    procedure DraggingAlongTheRowReorders;
    procedure DraggingBackRestoresTheOrder;
    procedure DraggingBelowTheLastRowGivesARowOfItsOwn;
    procedure DraggingBackUpRejoinsTheRow;
    procedure DraggingToTheFrontOfALaterRowOpensIt;
    procedure DraggingTheOpenerAwayLeavesItsRowABreak;
    procedure ATwitchIsNoDrag;
    procedure OnBeginBandMoveCanRefuse;
    procedure TheMoveIsReported;
    procedure AutoDragHandsTheBandToDragAndDrop;
    procedure WithoutAutoDragTheBandStays;
    procedure RowSnapOffLetsBandsKeepTheirHeights;
    procedure AnAlignedBandKeepsItsHeightAndItsRowGrows;
    procedure AShortAlignedBandLeavesTheRowABandHigh;
    procedure AFormGivesADraggedRowItsBreakBack;
    procedure AFormWhoseRowsOnlyWrappedGetsNoBreak;
    procedure TheNewPropertiesArePublished;
  end;

implementation

{ TBarDragProbe }

procedure TBarDragProbe.Lay;
var
  r: TRect;
begin
  r := Rect(0, 0, Width, Height);
  AlignControls(nil, r);
end;

function TBarDragProbe.Content: TRect;
begin
  Result := BandContentRect;
end;

function TBarDragProbe.GripAt(X, Y: Integer): TControl;
begin
  Result := BandGripAt(X, Y);
end;

function TBarDragProbe.Grip(AControl: TControl): TRect;
begin
  Result := BandGripRect(AControl);
end;

procedure TBarDragProbe.Down(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
end;

procedure TBarDragProbe.MoveTo(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
  Lay;
end;

procedure TBarDragProbe.Up(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
  Lay;
end;

procedure TBarDragProbe.DragGrip(AControl: TControl; AToX, AToY: Integer);
var
  g: TRect;
  x0, y0: Integer;
begin
  g := BandGripRect(AControl);
  x0 := (g.Left + g.Right) div 2;
  y0 := (g.Top + g.Bottom) div 2;
  Down(x0, y0);
  MoveTo((x0 + AToX) div 2, (y0 + AToY) div 2);
  MoveTo(AToX, AToY);
  Up(AToX, AToY);
end;

{ ---- the packing ---- }

procedure TControlBarPackExTest.WithNoExtrasItIsTheOldPacking;
var
  a, b: TTyRectArray;
  i: Integer;
begin
  a := TyControlBarPack([Size(60, 20), Size(90, 20), Size(150, 20), Size(40, 20)], 300, 26, 12, 3);
  b := TyControlBarPackEx([Size(60, 20), Size(90, 20), Size(150, 20), Size(40, 20)], [],
    300, 26, 12, 3, False, False, True);
  for i := 0 to 3 do AssertTrue('rect ' + IntToStr(i), EqualRect(a[i], b[i]));
  a := TyControlBarPack([Size(60, 20), Size(290, 20)], 300, 26, 12, 3, True);
  b := TyControlBarPackEx([Size(60, 20), Size(290, 20)], [], 300, 26, 12, 3, True, False, True);
  for i := 0 to 1 do AssertTrue('mirrored ' + IntToStr(i), EqualRect(a[i], b[i]));
end;

procedure TControlBarPackExTest.ABreakStartsARow;
var
  r: TTyRectArray;
begin
  r := TyControlBarPackEx([Size(60, 20), Size(60, 20), Size(60, 20)], [False, True, False],
    300, 26, 12, 3, False, False, True);
  AssertEquals('the first row', 0, r[0].Top);
  AssertEquals('the broken band starts the next row', 29, r[1].Top);
  AssertEquals('past that row''s gripper', 12, r[1].Left);
  AssertEquals('the next band follows it there', 29, r[2].Top);
  AssertEquals(12 + 60 + 3, r[2].Left);
end;

procedure TControlBarPackExTest.ABreakOnTheFirstBandIsInert;
var
  r: TTyRectArray;
begin
  r := TyControlBarPackEx([Size(60, 20), Size(60, 20)], [True, False],
    300, 26, 12, 3, False, False, True);
  AssertEquals(0, r[0].Top);
  AssertEquals(0, r[1].Top);
end;

procedure TControlBarPackExTest.PerBandGrippersIndentEveryBand;
var
  r: TTyRectArray;
begin
  r := TyControlBarPackEx([Size(60, 20), Size(60, 20)], [], 300, 26, 12, 3, False, True, True);
  AssertEquals(12, r[0].Left);
  AssertEquals('a gripper before the second too', 12 + 60 + 3 + 12, r[1].Left);
  { ... which is in the wrap too. }
  r := TyControlBarPackEx([Size(100, 20), Size(100, 20)], [], 220, 26, 12, 3, False, True, True);
  AssertEquals('12+100+3+12+100 > 220: wraps', 29, r[1].Top);
end;

procedure TControlBarPackExTest.WithoutRowSnapBandsKeepTheirHeights;
var
  r: TTyRectArray;
begin
  r := TyControlBarPackEx([Size(60, 20), Size(60, 40), Size(250, 30)], [],
    300, 26, 12, 3, False, False, False);
  AssertEquals('its own height', 20, r[0].Bottom - r[0].Top);
  AssertEquals(40, r[1].Bottom - r[1].Top);
  AssertEquals('the next row starts below the tallest', 43, r[2].Top);
  AssertEquals(30, r[2].Bottom - r[2].Top);
end;

{ A band that sized itself (an alTop tool bar) keeps its height under RowSnap, and its row grows
  to it: forcing RowSize on it was the layout loop. }
procedure TControlBarPackExTest.ABandOfItsOwnHeightGrowsItsRow;
var
  r: TTyRectArray;
begin
  r := TyControlBarPackEx([Size(50, 20), Size(50, 20), Size(50, 20)], [False, False, True],
    [40, 0, 0], 1000, 26, 12, 3, False, False, True);
  AssertEquals('it keeps its own height', 40, r[0].Bottom - r[0].Top);
  AssertEquals('its neighbour fills the row', 40, r[1].Bottom - r[1].Top);
  AssertEquals('on the same row', r[0].Top, r[1].Top);
  AssertEquals('the next row starts below the grown one', 43, r[2].Top);
  AssertEquals('and is RowSize high', 26, r[2].Bottom - r[2].Top);
  r := TyControlBarPackEx([Size(50, 20), Size(50, 20), Size(50, 20)], [False, False, True],
    [20, 0, 0], 1000, 26, 12, 3, False, False, True);
  AssertEquals('shorter than RowSize: it keeps its height', 20, r[0].Bottom - r[0].Top);
  AssertEquals('and the row stays RowSize high', 26, r[1].Bottom - r[1].Top);
  AssertEquals('the next row where it always was', 29, r[2].Top);
end;

procedure TControlBarPackExTest.AShortBandAloneReservesTheRowHeight;
var
  r: TTyRectArray;
begin
  r := TyControlBarPackEx([Size(50, 20), Size(50, 20)], [False, True],
    [20, 0], 1000, 26, 12, 3, False, False, True);
  AssertEquals('the only band on the first row keeps its own height', 20, r[0].Height);
  AssertEquals('the next row starts after the row height and spacing', 29, r[1].Top);
end;

procedure TControlBarPackExTest.WithoutRowSnapOwnHeightsChangeNothing;
var
  r, plain: TTyRectArray;
  i: Integer;
begin
  r := TyControlBarPackEx([Size(60, 20), Size(60, 40), Size(250, 30)], [], [50, 0, 0],
    300, 26, 12, 3, False, False, False);
  plain := TyControlBarPackEx([Size(60, 20), Size(60, 40), Size(250, 30)], [],
    300, 26, 12, 3, False, False, False);
  for i := 0 to 2 do
    AssertTrue('band ' + IntToStr(i) + ' as without', EqualRect(plain[i], r[i]));
end;

procedure TControlBarPackExTest.TheRowsReadBackOffTheRects;
var
  tops, heights: TIntegerDynArray;
begin
  TyBandRowsOf([Rect(12, 0, 62, 40), Rect(74, 0, 124, 40), Rect(12, 43, 62, 69)], 26,
    tops, heights);
  AssertEquals('two rows', 2, Length(tops));
  AssertEquals(0, tops[0]);
  AssertEquals(40, heights[0]);
  AssertEquals(43, tops[1]);
  AssertEquals(26, heights[1]);
  TyBandRowsOf([Rect(12, 0, 62, 20)], 26, tops, heights);
  AssertEquals('RowSize floors a row of one short band', 26, heights[0]);
  TyBandRowsOf([Rect(12, 0, 62, 20)], 0, tops, heights);
  AssertEquals('without a floor it is the band', 20, heights[0]);
end;

procedure TControlBarPackExTest.RowAtIsTheDivisionForEvenRows;
var
  y, want: Integer;
begin
  for y := -5 to 150 do
  begin
    if y > 0 then want := y div 29 else want := 0;
    AssertEquals('y=' + IntToStr(y), want, TyBandRowAt([0, 29, 58], [26, 26, 26], 3, 29, y));
  end;
  AssertEquals('no rows: the division', 3, TyBandRowAt([], [], 3, 29, 90));
  AssertEquals('no step: 0', 0, TyBandRowAt([0], [26], 3, 0, 90));
end;

procedure TControlBarPackExTest.RowAtFollowsRowsOfTheirOwnHeight;
begin
  AssertEquals('low on the tall row', 0, TyBandRowAt([0, 43], [40, 26], 3, 29, 39));
  AssertEquals('its gap is its own', 0, TyBandRowAt([0, 43], [40, 26], 3, 29, 42));
  AssertEquals('the next row', 1, TyBandRowAt([0, 43], [40, 26], 3, 29, 43));
  AssertEquals('the last row''s gap', 1, TyBandRowAt([0, 43], [40, 26], 3, 29, 71));
  AssertEquals('past it, a new row', 2, TyBandRowAt([0, 43], [40, 26], 3, 29, 72));
  AssertEquals('a step further', 2, TyBandRowAt([0, 43], [40, 26], 3, 29, 100));
  AssertEquals('and the next', 3, TyBandRowAt([0, 43], [40, 26], 3, 29, 101));
end;

{ ---- the control ---- }

procedure TControlBarDragTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 300);
  FBar := TBarDragProbe.Create(FForm);
  FBar.Parent := FForm;
  FBar.Font.PixelsPerInch := 96;
  FBar.BandHeight := 26;
  FBar.SetBounds(0, 0, 400, 100);
  FLog := '';
  FRefuse := False;
  FKeepDrag := False;
end;

procedure TControlBarDragTest.TearDown;
begin
  FForm.Free;
end;

procedure TControlBarDragTest.Three(AW: Integer);
  function Mk(const AName: string): TControl;
  begin
    Result := TTyPanel.Create(FForm);
    Result.Name := AName;
    Result.Parent := FBar;
    Result.SetBounds(0, 0, AW, 20);
  end;
begin
  A := Mk('A');
  B := Mk('B');
  C := Mk('C');
  FBar.Lay;
end;

function TControlBarDragTest.Order: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FBar.ControlCount - 1 do
    Result := Result + FBar.Controls[i].Name + IntToStr(FBar.BandIndexOf(FBar.Controls[i]));
end;

procedure TControlBarDragTest.BeginMove(Sender: TObject; Control: TControl; var AllowMove: Boolean);
begin
  FLog := FLog + 'begin:' + Control.Name + ' ';
  AllowMove := not FRefuse;
end;

procedure TControlBarDragTest.Moved(Sender: TObject; Control: TControl);
begin
  FLog := FLog + 'move:' + Control.Name + ' ';
end;

procedure TControlBarDragTest.Ended(Sender: TObject; Control: TControl);
begin
  FLog := FLog + 'end:' + Control.Name + ' ';
end;

procedure TControlBarDragTest.DragOut(Sender: TObject; Control: TControl; var Drag: Boolean);
begin
  FLog := FLog + 'drag:' + Control.Name + ' ';
  Drag := FKeepDrag;   // no real drag-and-drop without a window
end;

function TControlBarDragTest.LoadForm(const ABody: string): TForm;
var
  txt: TStringStream;
  bin: TMemoryStream;
begin
  Result := TForm.CreateNew(nil);
  txt := TStringStream.Create('object F: TForm'#10 + ABody + 'end'#10);
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(Result);
  finally
    bin.Free;
    txt.Free;
  end;
end;

procedure TControlBarDragTest.TheRowGripperGrabsTheRowsFirstBand;
var
  g: TRect;
begin
  Three;
  FBar.BandGrippers := False;   // the 3.x look: one gripper per row
  FBar.Lay;
  g := FBar.Grip(A);
  AssertTrue('the row''s gripper', g.Right > g.Left);
  AssertEquals('before the first band', A.Left, g.Right);
  AssertTrue('grabbing it grabs that band', FBar.GripAt(g.Left + 2, g.Top + 2) = A);
  g := FBar.Grip(B);
  AssertEquals('a later band of the row has none', 0, g.Right - g.Left);
  AssertTrue('and nothing is grabbed before it', FBar.GripAt(B.Left - 2, B.Top + 2) = nil);
end;

procedure TControlBarDragTest.WithBandGrippersEveryBandHasOne;
var
  left0: Integer;
begin
  Three;
  AssertTrue('on by default (4.0, VCL''s look)', FBar.BandGrippers);
  FBar.BandGrippers := False;
  FBar.Lay;
  left0 := B.Left;
  FBar.BandGrippers := True;
  FBar.Lay;
  AssertEquals('the second band moved over by a gripper', left0 + 12, B.Left);
  AssertTrue('and has one', FBar.Grip(B).Right > FBar.Grip(B).Left);
  AssertTrue(FBar.GripAt(B.Left - 2, B.Top + 2) = B);
end;

procedure TControlBarDragTest.DraggingAlongTheRowReorders;
begin
  Three;
  AssertEquals('A0B0C0', Order);
  FBar.DragGrip(A, B.Left + B.Width div 2 + 4, A.Top + 5);
  AssertEquals('past B''s middle: after B', 'B0A0C0', Order);
  AssertTrue('laid out so', B.Left < A.Left);
end;

procedure TControlBarDragTest.DraggingBackRestoresTheOrder;
begin
  Three;
  FBar.BandGrippers := True;
  FBar.Lay;
  FBar.DragGrip(A, C.Left + C.Width div 2 + 4, A.Top + 5);
  AssertEquals('B0C0A0', Order);
  FBar.DragGrip(A, B.Left + 4, A.Top + 5);
  AssertEquals('before B''s middle: first again', 'A0B0C0', Order);
end;

procedure TControlBarDragTest.DraggingBelowTheLastRowGivesARowOfItsOwn;
begin
  Three;
  FBar.DragGrip(A, 50, 70);
  AssertEquals('at the end, on a row of its own', 'B0C0A1', Order);
  AssertTrue('a break holds it there', FBar.BandBreak(A));
  AssertTrue('below the others', A.Top > B.Top);
  FBar.Lay;
  AssertEquals('and stays there though it would fit', 'B0C0A1', Order);
end;

procedure TControlBarDragTest.DraggingBackUpRejoinsTheRow;
begin
  Three;
  FBar.DragGrip(A, 50, 70);
  AssertEquals('setup', 'B0C0A1', Order);
  FBar.DragGrip(A, 390, B.Top + 5);
  AssertEquals('back on the first row, after C', 'B0C0A0', Order);
  AssertFalse('no break any more', FBar.BandBreak(A));
end;

procedure TControlBarDragTest.DraggingToTheFrontOfALaterRowOpensIt;
begin
  Three;
  FBar.BandGrippers := True;   // C has a grip of its own
  FBar.Lay;
  FBar.DragGrip(C, 50, 70);
  AssertEquals('setup: C on a row of its own', 'A0B0C1', Order);
  FBar.DragGrip(A, C.Left + 2, C.Top + 5);
  AssertEquals('A before C on the second row', 'B0A1C1', Order);
  AssertTrue('A opens it', FBar.BandBreak(A));
  AssertFalse('C follows', FBar.BandBreak(C));
end;

procedure TControlBarDragTest.DraggingTheOpenerAwayLeavesItsRowABreak;
begin
  Three;
  FBar.SetBandBreak(B, True);
  FBar.Lay;
  AssertEquals('setup: B opens the second row, C follows', 'A0B1C1', Order);
  FBar.DragGrip(B, 390, A.Top + 5);
  AssertEquals('B joins the first row', 'A0B0C1', Order);
  AssertTrue('and C opens the second now, though it would fit', FBar.BandBreak(C));
end;

procedure TControlBarDragTest.ATwitchIsNoDrag;
var
  g: TRect;
begin
  Three;
  FBar.OnBandMove := @Moved;
  g := FBar.Grip(A);
  { From the band's bottom edge 3 px down: past the last row already, which would be a row of
    its own -- were it a drag. }
  FBar.Down(g.Left + 2, g.Bottom - 2);
  FBar.MoveTo(g.Left + 3, g.Bottom + 1);
  FBar.Up(g.Left + 3, g.Bottom + 1);
  AssertEquals('A0B0C0', Order);
  AssertEquals('no move reported', '', FLog);
end;

procedure TControlBarDragTest.OnBeginBandMoveCanRefuse;
begin
  Three;
  FBar.OnBeginBandMove := @BeginMove;
  FRefuse := True;
  FBar.DragGrip(A, 50, 70);
  AssertEquals('asked', 'begin:A ', FLog);
  AssertEquals('and refused: nothing moved', 'A0B0C0', Order);
end;

procedure TControlBarDragTest.TheMoveIsReported;
begin
  Three;
  FBar.OnBeginBandMove := @BeginMove;
  FBar.OnBandMove := @Moved;
  FBar.OnEndBandMove := @Ended;
  FBar.DragGrip(A, 50, 70);
  AssertEquals('begin:A move:A end:A ', FLog);
end;

procedure TControlBarDragTest.AutoDragHandsTheBandToDragAndDrop;
var
  g: TRect;
begin
  Three;
  FBar.OnBandDrag := @DragOut;
  FBar.OnEndBandMove := @Ended;
  g := FBar.Grip(A);
  FBar.Down(g.Left + 2, g.Top + 5);
  FBar.MoveTo(g.Left + 2, 100 + 26 + 10);   // a band's height below the bar
  AssertEquals('the move ends, then the band is offered to drag-and-drop', 'end:A drag:A ', FLog);
  AssertTrue('the bar lets go', FBar.DraggedBand = nil);
  FBar.Up(g.Left + 2, 200);
end;

procedure TControlBarDragTest.WithoutAutoDragTheBandStays;
var
  g: TRect;
begin
  Three;
  FBar.AutoDrag := False;
  FBar.OnBandDrag := @DragOut;
  g := FBar.Grip(A);
  FBar.Down(g.Left + 2, g.Top + 5);
  FBar.MoveTo(g.Left + 2, 100 + 26 + 10);
  AssertEquals('not offered', '', FLog);
  AssertTrue('still dragged', FBar.DraggedBand = A);
  FBar.Up(g.Left + 2, 200);
  AssertTrue(FBar.DraggedBand = nil);
end;

procedure TControlBarDragTest.RowSnapOffLetsBandsKeepTheirHeights;
begin
  Three;
  B.Height := 40;
  FBar.Lay;
  AssertEquals('RowSnap: RowSize high', 26, B.Height);
  B.Height := 40;
  A.Height := 20;   // RowSnap made it RowSize high
  FBar.RowSnap := False;
  FBar.Lay;
  AssertEquals('its own height', 40, B.Height);
  AssertEquals(20, A.Height);
  FBar.DragGrip(A, 50, 90);
  AssertEquals('the next row below the tallest band', B.Top + 40 + 3, A.Top);
end;

{ A band aligned alTop sizes its own height (a TTyToolBar does, to its rows): the bar keeps it,
  stretches the rest of its row to it, and grows. Before, it forced RowSize on it, which a tool
  bar answered by setting its rows' height back -- a layout loop on a shown form. }
procedure TControlBarDragTest.AnAlignedBandKeepsItsHeightAndItsRowGrows;
var
  h0: Integer;
begin
  FBar.Align := alTop;
  Three;
  FBar.SetBandBreak(C, True);
  FBar.Lay;
  h0 := FBar.Height;
  A.Align := alTop;
  A.Height := 70;   // past a row step: a divided ordinal would say row 2
  FBar.Lay;
  AssertEquals('it keeps its height', 70, A.Height);
  AssertTrue('and its alignment', A.Align = alTop);
  AssertEquals('its neighbour is stretched to the row', 70, B.Height);
  AssertEquals('on the same row', A.Top, B.Top);
  AssertEquals('the next row starts below it', A.Top + 70 + 3, C.Top);
  AssertEquals('which is RowSize high', 26, C.Height);
  AssertEquals('row ordinals are counted', 1, FBar.BandIndexOf(C));
  AssertEquals('the bar grew by what the row did', h0 + 70 - 26, FBar.Height);
  FBar.Lay;
  AssertEquals('a second pass changes nothing', 70, A.Height);
end;

procedure TControlBarDragTest.AShortAlignedBandLeavesTheRowABandHigh;
var
  h0: Integer;
begin
  FBar.Align := alTop;
  Three;
  FBar.SetBandBreak(C, True);
  FBar.Lay;
  h0 := FBar.Height;
  C.Align := alTop;
  C.Height := 20;
  FBar.Lay;
  AssertEquals('it keeps its height', 20, C.Height);
  AssertEquals('alone on the last row, which stays RowSize high', h0, FBar.Height);
  AssertEquals('the first row is untouched', 26, A.Height);
end;

procedure TControlBarDragTest.AFormGivesADraggedRowItsBreakBack;
var
  f: TForm;
  bar: TTyControlBar;
  p2: TControl;
begin
  f := LoadForm(
    '  object Bar: TTyControlBar'#10 +
    '    Left = 0'#10'    Height = 100'#10'    Top = 0'#10'    Width = 400'#10 +
    '    BandHeight = 26'#10 +
    '    object P1: TTyPanel'#10 +
    '      Left = 13'#10'      Height = 26'#10'      Top = 1'#10'      Width = 100'#10 +
    '    end'#10 +
    '    object P2: TTyPanel'#10 +
    '      Left = 13'#10'      Height = 26'#10'      Top = 30'#10'      Width = 100'#10 +
    '    end'#10 +
    '  end'#10);
  try
    bar := f.FindComponent('Bar') as TTyControlBar;
    p2 := f.FindComponent('P2') as TControl;
    AssertTrue('P2 would have fitted after P1: it was put on its own row', bar.BandBreak(p2));
  finally
    f.Free;
  end;
end;

procedure TControlBarDragTest.AFormWhoseRowsOnlyWrappedGetsNoBreak;
var
  f: TForm;
  bar: TTyControlBar;
begin
  f := LoadForm(
    '  object Bar: TTyControlBar'#10 +
    '    Left = 0'#10'    Height = 100'#10'    Top = 0'#10'    Width = 300'#10 +
    '    BandHeight = 26'#10 +
    '    object P1: TTyPanel'#10 +
    '      Left = 13'#10'      Height = 26'#10'      Top = 1'#10'      Width = 150'#10 +
    '    end'#10 +
    '    object P2: TTyPanel'#10 +
    '      Left = 13'#10'      Height = 26'#10'      Top = 30'#10'      Width = 150'#10 +
    '    end'#10 +
    '  end'#10);
  try
    bar := f.FindComponent('Bar') as TTyControlBar;
    AssertFalse('P2 wrapped for want of room: no break',
      bar.BandBreak(f.FindComponent('P2') as TControl));
  finally
    f.Free;
  end;
end;

procedure TControlBarDragTest.TheNewPropertiesArePublished;
begin
  AssertNotNull(GetPropInfo(TTyControlBar, 'AutoDrag'));
  AssertNotNull(GetPropInfo(TTyControlBar, 'RowSnap'));
  AssertNotNull(GetPropInfo(TTyControlBar, 'BandGrippers'));
  AssertNotNull(GetPropInfo(TTyControlBar, 'OnBandMove'));
  AssertNotNull(GetPropInfo(TTyControlBar, 'OnBeginBandMove'));
  AssertNotNull(GetPropInfo(TTyControlBar, 'OnEndBandMove'));
  AssertNotNull(GetPropInfo(TTyControlBar, 'OnBandDrag'));
  AssertTrue('defaults as VCL''s', FBar.AutoDrag and FBar.RowSnap and FBar.BandGrippers);
end;

initialization
  RegisterTest(TControlBarPackExTest);
  RegisterTest(TControlBarDragTest);
  RegisterClasses([TTyControlBar, TTyPanel]);
end.
