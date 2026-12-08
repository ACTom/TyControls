unit test.listbox.ownerdraw;
{$mode objfpc}{$H+}
{ #409: the list box's owner draw -- Style lbOwnerDrawFixed / lbOwnerDrawVariable with
  OnDrawItem and OnMeasureItem, the way the combo box has had them.

  What can only be seen in the pixels is pinned in the pixels: that the handler runs on the
  COMPOSITED canvas (a GDI draw made before EndPaint is painted over), that it cannot reach a
  neighbour's row, that every call inks with its own state, and that the canvas it gets is
  dressed as the row (VCL handlers FillRect + TextOut on a prepared canvas). The rest -- the
  gate on Style AND handler, the per-row heights reaching every geometry function -- on the
  numbers the paint and the hit test use. }
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, LCLIntf,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes, StdCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.ScrollBar,
  tyControls.ComboBox, tyControls.ListBox, tyControls.CheckListBox;

type
  { Reaches RenderTo so a render can go straight into a bitmap (Paint needs a window). }
  TODList = class(TTyListBox)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function CallItemContentRect(AIndex: Integer): TRect;
  end;

  TODCheckList = class(TTyCheckListBox)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function CallItemContentRect(AIndex: Integer): TRect;
  end;

  TListBoxOwnerDrawTest = class(TTestCase)
  private
    FForm: TForm;
    FCalls: Integer;
    FIndexSeen: array of Integer;
    FStateSeen: array of TOwnerDrawState;
    FRectSeen: array of TRect;
    FBrushSeen: array of TColor;
    FInkSeen: array of TColor;
    FHeightSeen: array of Integer;
    FStaleInkRows: Integer;
    FMeasureCalls: Integer;
    FMeasureSeed: array of Integer;
    procedure RecordCall(AIndex: Integer; const ARect: TRect; AState: TOwnerDrawState);
    procedure HandleSilent(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure HandleRecordCanvas(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure HandleSameStateEveryCall(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure HandleOverflowing(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure HandleDefaultThenMark(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure MeasureTallEven(Sender: TObject; Index: Integer; var AHeight: Integer);
    procedure MeasureZero(Sender: TObject; Index: Integer; var AHeight: Integer);
    function MakeList(AStyle: TTyListBoxStyle; AHandler: TTyDrawItemEvent): TODList;
    function Snap(AList: TODList): TBGRABitmap;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestStyleDefaultsToStandardAndOrdinalsHold;
    procedure TestHandlerIsInertAtTheStandardStyle;
    procedure TestOwnerDrawStyleWithoutAHandlerDrawsTheDefault;
    procedure TestHandlerReplacesTheRowContentOnly;
    procedure TestHandlerDrawsOnTheCompositedCanvas;
    procedure TestRowsClipToTheirOwnRow;
    procedure TestScrolledRowsClipToTheBox;
    procedure TestEveryRowInksWithItsOwnState;
    procedure TestCanvasComesDressedAsTheRow;
    procedure TestDefaultDrawItemPaintsTheRowForAHandler;
    procedure TestDefaultDrawItemPaintsTheBackgroundWhenAskedTo;
    procedure TestComboHandlerFitsTheListBoxEvent;
    procedure TestMeasureItemDrivesEveryGeometryFunction;
    procedure TestMeasureItemIsInertWithoutTheVariableStyle;
    procedure TestMeasureItemArrivesSeededAndZeroKeepsTheSeed;
    procedure TestVariableRowsScrollAndHitByTheKeys;
    procedure TestHandlerRectsAreTheMeasuredRows;
    procedure TestCheckListHandlerGetsTheTextAreaAndTheBoxStays;
    procedure TestHeaderRowHandlerGetsTheWholeRow;
  end;

implementation

const
  W = 160;
  H = 100;
  Probe = TColor($00C800);   // green

{ TODList }

procedure TODList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

function TODList.CallItemContentRect(AIndex: Integer): TRect;
begin Result := ItemContentRect(AIndex); end;

procedure TODCheckList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

function TODCheckList.CallItemContentRect(AIndex: Integer): TRect;
begin Result := ItemContentRect(AIndex); end;

function IsGreenInk(const P: TBGRAPixel): Boolean;
begin
  Result := (P.green > 150) and (P.green > P.red + 40) and (P.green > P.blue + 40);
end;

procedure RenderInto(AList: TTyCustomListBox; ABmp: TBitmap);
begin
  ABmp.PixelFormat := pf32bit;
  ABmp.SetSize(W, H);
  ABmp.Canvas.Brush.Style := bsSolid;
  ABmp.Canvas.Brush.Color := clWhite;
  ABmp.Canvas.FillRect(0, 0, W, H);
  if AList is TODList then TODList(AList).Render(ABmp.Canvas, Rect(0, 0, W, H), 96)
  else TODCheckList(AList).Render(ABmp.Canvas, Rect(0, 0, W, H), 96);
end;

function RendersDiffer(A, B: TTyCustomListBox): Boolean;
var
  BmpA, BmpB: TBitmap;
  x, y: Integer;
begin
  Result := False;
  BmpA := TBitmap.Create;
  BmpB := TBitmap.Create;
  try
    RenderInto(A, BmpA);
    RenderInto(B, BmpB);
    for y := 0 to H - 1 do
      for x := 0 to W - 1 do
        if ColorToRGB(BmpA.Canvas.Pixels[x, y]) <> ColorToRGB(BmpB.Canvas.Pixels[x, y]) then
          Exit(True);
  finally
    BmpA.Free; BmpB.Free;
  end;
end;

{ TListBoxOwnerDrawTest }

procedure TListBoxOwnerDrawTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FCalls := 0;
  FStaleInkRows := 0;
  FMeasureCalls := 0;
  SetLength(FIndexSeen, 0); SetLength(FStateSeen, 0); SetLength(FRectSeen, 0);
  SetLength(FBrushSeen, 0); SetLength(FInkSeen, 0); SetLength(FMeasureSeed, 0);
end;

procedure TListBoxOwnerDrawTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TListBoxOwnerDrawTest.RecordCall(AIndex: Integer; const ARect: TRect;
  AState: TOwnerDrawState);
begin
  Inc(FCalls);
  SetLength(FIndexSeen, FCalls); FIndexSeen[FCalls - 1] := AIndex;
  SetLength(FStateSeen, FCalls); FStateSeen[FCalls - 1] := AState;
  SetLength(FRectSeen, FCalls);  FRectSeen[FCalls - 1] := ARect;
end;

procedure TListBoxOwnerDrawTest.HandleSilent(Sender: TObject; ACanvas: TCanvas;
  Index: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  RecordCall(Index, ARect, AState);
end;

procedure TListBoxOwnerDrawTest.HandleRecordCanvas(Sender: TObject; ACanvas: TCanvas;
  Index: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  RecordCall(Index, ARect, AState);
  SetLength(FBrushSeen, FCalls); FBrushSeen[FCalls - 1] := ColorToRGB(ACanvas.Brush.Color);
  SetLength(FInkSeen, FCalls);   FInkSeen[FCalls - 1] := ColorToRGB(ACanvas.Font.Color);
  SetLength(FHeightSeen, FCalls); FHeightSeen[FCalls - 1] := ACanvas.Font.Height;
end;

procedure TListBoxOwnerDrawTest.HandleSameStateEveryCall(Sender: TObject; ACanvas: TCanvas;
  Index: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  RecordCall(Index, ARect, AState);
  ACanvas.Pen.Color := Probe;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Font.Color := Probe;
  ACanvas.MoveTo(ARect.Left, ARect.Top);
  ACanvas.LineTo(ARect.Right, ARect.Top);
  ACanvas.MoveTo(ARect.Left, ARect.Bottom - 1);
  ACanvas.LineTo(ARect.Right, ARect.Bottom - 1);
  ACanvas.TextOut(ARect.Left + 2, ARect.Top + 2, 'x');
  if LCLIntf.GetTextColor(ACanvas.Handle) <> Probe then Inc(FStaleInkRows);
end;

procedure TListBoxOwnerDrawTest.HandleOverflowing(Sender: TObject; ACanvas: TCanvas;
  Index: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  RecordCall(Index, ARect, AState);
  ACanvas.Brush.Color := Probe;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.FillRect(ARect.Left - 40, ARect.Top - 40, ARect.Right + 40, ARect.Bottom + 40);
end;

procedure TListBoxOwnerDrawTest.HandleDefaultThenMark(Sender: TObject; ACanvas: TCanvas;
  Index: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  RecordCall(Index, ARect, AState);
  (Sender as TTyCustomListBox).DefaultDrawItem(ACanvas, Index, ARect, AState);
  { ...and adds to it: a green tag at the trailing edge, clear of the text. }
  ACanvas.Brush.Color := Probe;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.FillRect(ARect.Right - 8, ARect.Top + 4, ARect.Right - 2, ARect.Bottom - 4);
end;

procedure TListBoxOwnerDrawTest.MeasureTallEven(Sender: TObject; Index: Integer;
  var AHeight: Integer);
begin
  Inc(FMeasureCalls);
  SetLength(FMeasureSeed, FMeasureCalls);
  FMeasureSeed[FMeasureCalls - 1] := AHeight;
  if Index mod 2 = 0 then AHeight := 40 else AHeight := 16;
end;

procedure TListBoxOwnerDrawTest.MeasureZero(Sender: TObject; Index: Integer;
  var AHeight: Integer);
begin
  Inc(FMeasureCalls);
  AHeight := 0;
end;

function TListBoxOwnerDrawTest.MakeList(AStyle: TTyListBoxStyle;
  AHandler: TTyDrawItemEvent): TODList;
begin
  Result := TODList.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.ItemHeight := 24;
  Result.SetBounds(0, 0, W, H);
  Result.Items.Add('Alpha');
  Result.Items.Add('Beta');
  Result.Items.Add('Gamma');
  Result.ItemIndex := 1;
  Result.Style := AStyle;
  Result.OnDrawItem := AHandler;
end;

function TListBoxOwnerDrawTest.Snap(AList: TODList): TBGRABitmap;
var
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    RenderInto(AList, Bmp);
    Result := TBGRABitmap.Create(Bmp);
  finally
    Bmp.Free;
  end;
end;

procedure TListBoxOwnerDrawTest.TestStyleDefaultsToStandardAndOrdinalsHold;
var l: TODList;
begin
  { lbStandard has to stay ordinal 0: a .lfm omits a default-valued Style, and `default` is
    stored as an ordinal. The other four are VCL's order, LCL's three first. }
  AssertEquals('lbStandard is ordinal 0', 0, Ord(lbStandard));
  AssertEquals('lbOwnerDrawFixed', 1, Ord(lbOwnerDrawFixed));
  AssertEquals('lbOwnerDrawVariable', 2, Ord(lbOwnerDrawVariable));
  AssertEquals('lbVirtual', 3, Ord(lbVirtual));
  AssertEquals('lbVirtualOwnerDraw', 4, Ord(lbVirtualOwnerDraw));
  l := TODList.Create(FForm);
  AssertTrue('a new list box is lbStandard', l.Style = lbStandard);
end;

procedure TListBoxOwnerDrawTest.TestHandlerIsInertAtTheStandardStyle;
var owned, plain: TODList;
begin
  { What protects every existing form: a handler on a lbStandard list changes nothing and is
    never called -- the gate is the Style AND the handler, not the handler alone. }
  owned := MakeList(lbStandard, @HandleSameStateEveryCall);
  plain := MakeList(lbStandard, nil);
  AssertFalse('a handler at lbStandard leaves the render byte for byte',
    RendersDiffer(owned, plain));
  AssertEquals('and is never called', 0, FCalls);
end;

procedure TListBoxOwnerDrawTest.TestOwnerDrawStyleWithoutAHandlerDrawsTheDefault;
var owned, plain: TODList;
begin
  { Style alone never blanks a list: LCL's DrawItem draws the default when there is no
    handler, and so does this box. }
  owned := MakeList(lbOwnerDrawFixed, nil);
  plain := MakeList(lbStandard, nil);
  AssertFalse('an owner-draw Style with no handler draws the themed rows',
    RendersDiffer(owned, plain));
end;

procedure TListBoxOwnerDrawTest.TestHandlerReplacesTheRowContentOnly;
var owned, plain, empty: TODList;
begin
  { A silent handler: the captions must be gone (differs from the themed rows) and NOTHING
    else (identical to the same list holding empty strings -- the frame, the row fills and
    the selection highlight are still down, which is what odBackgroundPainted promises). }
  owned := MakeList(lbOwnerDrawFixed, @HandleSilent);
  plain := MakeList(lbStandard, nil);
  empty := MakeList(lbStandard, nil);
  empty.Items[0] := ''; empty.Items[1] := ''; empty.Items[2] := '';
  AssertTrue('owner-drawn rows lose the default captions', RendersDiffer(owned, plain));
  AssertEquals('every visible row was offered', 3, FCalls);
  AssertEquals('in order, by Items index', 0, FIndexSeen[0]);
  AssertEquals('second', 1, FIndexSeen[1]);
  AssertEquals('third', 2, FIndexSeen[2]);
  AssertTrue('the selected row is odSelected', odSelected in FStateSeen[1]);
  AssertFalse('the others are not', odSelected in FStateSeen[0]);
  AssertTrue('every row carries odBackgroundPainted', odBackgroundPainted in FStateSeen[2]);
  AssertFalse('the box is not focused, so no row is odFocused', odFocused in FStateSeen[1]);
  AssertFalse('and nothing but the captions went', RendersDiffer(owned, empty));
end;

procedure TListBoxOwnerDrawTest.TestHandlerDrawsOnTheCompositedCanvas;
var
  l: TODList;
  Img: TBGRABitmap;
  r: TRect;
begin
  { The handler fills its rect green. Run before the painter's composite, the fill would be
    painted over: green surviving IS the proof of the order. }
  l := MakeList(lbOwnerDrawFixed, @HandleOverflowing);
  Img := Snap(l);
  try
    AssertEquals('three rows', 3, FCalls);
    r := FRectSeen[0];
    AssertTrue('row 0 kept the handler''s fill',
      IsGreenInk(Img.GetPixel((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2)));
  finally Img.Free; end;
end;

procedure TListBoxOwnerDrawTest.TestRowsClipToTheirOwnRow;
var
  l: TODList;
  Img: TBGRABitmap;
  y: Integer;
  r: TRect;
begin
  { The handler fills 40 px past its rect on every side. Its neighbour rows are owner-drawn
    too and fill themselves, so the probes are the places nobody else paints green: the band
    above the first row (padding, border) and below the last one. }
  l := MakeList(lbOwnerDrawFixed, @HandleOverflowing);
  Img := Snap(l);
  try
    r := FRectSeen[0];
    for y := 1 to 2 do
      if r.Top - y >= 0 then
        AssertFalse(Format('row 0 bled %d px above itself', [y]),
          IsGreenInk(Img.GetPixel(r.Left + 4, r.Top - y)));
    r := FRectSeen[2];
    for y := 0 to 5 do
      AssertFalse(Format('row 2 bled %d px below itself', [y + 1]),
        IsGreenInk(Img.GetPixel(r.Left + 4, r.Bottom + y)));
  finally Img.Free; end;
end;

procedure TListBoxOwnerDrawTest.TestScrolledRowsClipToTheBox;
var
  l: TODList;
  Img: TBGRABitmap;
  r: TRect;
  y: Integer;
begin
  { With ScrollWidth the rows run past the box on the trailing side; the handler gets that
    whole row, and the box's interior is what keeps its fill off the frame. }
  l := MakeList(lbOwnerDrawFixed, @HandleOverflowing);
  l.ScrollWidth := 400;
  Img := Snap(l);
  try
    r := FRectSeen[0];
    AssertTrue('the row runs past the box', r.Right > W);
    y := (r.Top + r.Bottom) div 2;
    AssertFalse('the right-hand frame is not painted over',
      IsGreenInk(Img.GetPixel(W - 1, y)));
    AssertTrue('the row is filled up to it', IsGreenInk(Img.GetPixel(W - 8, y)));
  finally Img.Free; end;
end;

procedure TListBoxOwnerDrawTest.TestEveryRowInksWithItsOwnState;
const
  SeedRed = TColor($0000DC);
var
  l: TODList;
  Bmp: TBitmap;
  Img: TBGRABitmap;
  k: Integer;
  r: TRect;
  P: TBGRAPixel;
begin
  { Every row assigns the SAME green; the canvas is seeded red and driven into the DC first.
    A bracket the LCL canvas does not know about (raw SaveDC / RestoreDC) leaves it believing
    its pen and font are still selected, and from the SECOND row on the green is a silent
    no-op -- the defect the combo box, the tree and the menu each shipped once. }
  l := MakeList(lbOwnerDrawFixed, @HandleSameStateEveryCall);
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(W, H);
    Bmp.Canvas.Brush.Style := bsSolid;
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, W, H);
    Bmp.Canvas.Pen.Color := SeedRed;
    Bmp.Canvas.Font.Color := SeedRed;
    Bmp.Canvas.MoveTo(-8, -8);
    Bmp.Canvas.LineTo(-4, -8);
    Bmp.Canvas.TextOut(-40, -40, 'x');
    l.Render(Bmp.Canvas, Rect(0, 0, W, H), 96);
    AssertEquals('three rows', 3, FCalls);
    Img := TBGRABitmap.Create(Bmp);
    try
      for k := 0 to FCalls - 1 do
      begin
        r := FRectSeen[k];
        P := Img.GetPixel(r.Left + 3, r.Top);
        AssertTrue(Format('row %d stroked with its own pen (R%d G%d B%d)',
          [k, P.red, P.green, P.blue]), IsGreenInk(P));
      end;
    finally Img.Free; end;
    AssertEquals('and every row''s text ink was its own', 0, FStaleInkRows);
  finally
    Bmp.Free;
  end;
end;

procedure TListBoxOwnerDrawTest.TestCanvasComesDressedAsTheRow;
var
  l: TODList;
  Bmp: TBitmap;
  sel, rest, box: TTyStyleSet;
begin
  { A VCL handler does `FillRect(Rect); TextOut(...)` on a canvas the list prepared. Here the
    preparation is the row's own look: the selected row's highlight and ink, a resting row's
    ground (the box's, since the row fill is clear) and ink. }
  l := MakeList(lbOwnerDrawFixed, @HandleRecordCanvas);
  Bmp := TBitmap.Create;
  try
    RenderInto(l, Bmp);
  finally Bmp.Free; end;
  sel  := l.ActiveController.Model.ResolveStyle('TyListItem', '', [tysActive]);
  rest := l.ActiveController.Model.ResolveStyle('TyListItem', '', [tysNormal]);
  box  := l.ActiveController.Model.ResolveStyle('TyListBox', '', [tysNormal]);
  AssertEquals('three rows', 3, FCalls);
  AssertEquals('the selected row''s brush is its highlight',
    TyColorToLCL(sel.Background.Color), FBrushSeen[1]);
  AssertEquals('and its font the highlight''s ink', TyColorToLCL(sel.TextColor), FInkSeen[1]);
  AssertEquals('a resting row''s brush is the box''s ground',
    TyColorToLCL(box.Background.Color), FBrushSeen[0]);
  AssertEquals('and its font the row ink', TyColorToLCL(rest.TextColor), FInkSeen[0]);
  AssertEquals('the font is the size the box''s own text is drawn at',
    -TyFontHeightPx(TyEffectiveFontSizeLogical(TyResolveFontSize(rest, True, 0,
      l.ActiveController)), 96), FHeightSeen[0]);
end;

procedure TListBoxOwnerDrawTest.TestDefaultDrawItemPaintsTheRowForAHandler;
var
  l, silent: TODList;
  Img: TBGRABitmap;
  r: TRect;
  x, y, ink: Integer;
  P: TBGRAPixel;
begin
  { A handler that wants the default row and something more: DefaultDrawItem, then its tag.
    The caption has to be there -- dark text pixels in the row's text area, which the silent
    handler's render has none of -- and the tag on top of it. }
  l := MakeList(lbOwnerDrawFixed, @HandleDefaultThenMark);
  silent := MakeList(lbOwnerDrawFixed, nil);
  silent.OnDrawItem := @HandleSilent;
  AssertTrue('the default row is not the empty one', RendersDiffer(l, silent));
  FCalls := 0;
  Img := Snap(l);
  try
    r := FRectSeen[0];
    ink := 0;
    for y := r.Top + 2 to r.Bottom - 3 do
      for x := r.Left + 2 to r.Left + 40 do
      begin
        P := Img.GetPixel(x, y);
        if (P.red < 110) and (P.green < 110) and (P.blue < 110) then Inc(ink);
      end;
    AssertTrue(Format('row 0''s caption was drawn (%d ink px)', [ink]), ink > 15);
    AssertTrue('and the handler''s own tag over it',
      IsGreenInk(Img.GetPixel(r.Right - 5, (r.Top + r.Bottom) div 2)));
  finally Img.Free; end;
end;

procedure TListBoxOwnerDrawTest.TestDefaultDrawItemPaintsTheBackgroundWhenAskedTo;
var
  l: TODList;
  Bmp: TBitmap;
  sel: TTyStyleSet;
  c: TColor;
begin
  { Without odBackgroundPainted the default row brings its own ground: asked for a selected
    row on a white bitmap, the highlight comes with it. With the flag, the white stays. }
  l := MakeList(lbStandard, nil);
  sel := l.ActiveController.Model.ResolveStyle('TyListItem', '', [tysActive]);
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(100, 24);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, 100, 24);
    l.DefaultDrawItem(Bmp.Canvas, 1, Rect(0, 0, 100, 24), [odSelected]);
    c := ColorToRGB(Bmp.Canvas.Pixels[96, 2]);
    AssertEquals('the selected ground is painted', TyColorToLCL(sel.Background.Color), c);
    Bmp.Canvas.FillRect(0, 0, 100, 24);
    l.DefaultDrawItem(Bmp.Canvas, 1, Rect(0, 0, 100, 24), [odSelected, odBackgroundPainted]);
    AssertEquals('...and not when the caller says it is down', clWhite,
      ColorToRGB(Bmp.Canvas.Pixels[96, 2]));
  finally Bmp.Free; end;
end;

procedure TListBoxOwnerDrawTest.TestComboHandlerFitsTheListBoxEvent;
var
  l: TODList;
  ev: tyControls.ComboBox.TTyDrawItemEvent;
  mv: tyControls.ComboBox.TTyMeasureItemEvent;
begin
  { The two event types are declared twice -- the combo box unit uses this one -- with the
    same parameters, so one handler serves both controls. Compiling this IS the test. }
  l := MakeList(lbOwnerDrawFixed, nil);
  ev := @HandleSilent;
  mv := @MeasureTallEven;
  l.OnDrawItem := ev;
  l.OnMeasureItem := mv;
  AssertTrue('the combo-typed handler is the list''s',
    TMethod(l.OnDrawItem).Code = TMethod(ev).Code);
end;

procedure TListBoxOwnerDrawTest.TestMeasureItemDrivesEveryGeometryFunction;
var
  l: TODList;
  r0, r1, r2: TRect;
begin
  { Even rows 40, odd rows 16: ItemRect, the hit test and the scroll range must all read
    them, or the list paints one row and clicks another. }
  l := MakeList(lbOwnerDrawVariable, nil);
  l.OnMeasureItem := @MeasureTallEven;
  l.Items.Add('Delta'); l.Items.Add('Epsilon'); l.Items.Add('Zeta');
  r0 := l.ItemRect(0); r1 := l.ItemRect(1); r2 := l.ItemRect(2);
  AssertEquals('row 0 is 40 tall', 40, r0.Bottom - r0.Top);
  AssertEquals('row 1 is 16 tall', 16, r1.Bottom - r1.Top);
  AssertEquals('row 1 starts where row 0 ends', r0.Bottom, r1.Top);
  AssertEquals('row 2 starts where row 1 ends', r1.Bottom, r2.Top);
  AssertEquals('a click in row 1 hits row 1', 1, l.GetIndexAtXY(20, r1.Top + 8));
  AssertEquals('a click low in row 2 hits row 2', 2, l.GetIndexAtXY(20, r2.Bottom - 1));
  AssertTrue('the handler was asked', FMeasureCalls > 0);
end;

procedure TListBoxOwnerDrawTest.TestMeasureItemIsInertWithoutTheVariableStyle;
var
  l: TODList;
  r1: TRect;
begin
  l := MakeList(lbOwnerDrawFixed, nil);
  l.OnMeasureItem := @MeasureTallEven;
  r1 := l.ItemRect(1);
  AssertEquals('lbOwnerDrawFixed keeps ItemHeight', 24, r1.Bottom - r1.Top);
  AssertEquals('and asks no one', 0, FMeasureCalls);
end;

procedure TListBoxOwnerDrawTest.TestMeasureItemArrivesSeededAndZeroKeepsTheSeed;
var
  l: TODList;
  r: TRect;
begin
  l := MakeList(lbOwnerDrawVariable, nil);
  l.ItemHeight := 30;
  l.OnMeasureItem := @MeasureTallEven;
  r := l.ItemRect(0);
  AssertTrue('the handler was asked', FMeasureCalls > 0);
  AssertEquals('seeded with ItemHeight', 30, FMeasureSeed[0]);
  l.OnMeasureItem := @MeasureZero;
  r := l.ItemRect(1);
  AssertEquals('an answer of 0 keeps the seed', 30, r.Bottom - r.Top);
end;

procedure TListBoxOwnerDrawTest.TestVariableRowsScrollAndHitByTheKeys;
var
  l: TODList;
  i: Integer;
  r: TRect;
begin
  { Twenty rows of 40 / 16 in a 100 px box: End has to bring the last row fully into view
    (counted backwards over the real heights), Home back to the top. }
  l := MakeList(lbOwnerDrawVariable, nil);
  l.OnMeasureItem := @MeasureTallEven;
  for i := 3 to 19 do l.Items.Add('Row ' + IntToStr(i));
  l.SimulateKeyDown(VK_END);
  AssertEquals('End selects the last row', 19, l.ItemIndex);
  r := l.ItemRect(19);
  AssertTrue(Format('and scrolls it fully into view (bottom %d)', [r.Bottom]),
    (r.Top >= 0) and (r.Bottom <= H));
  AssertEquals('the hit test agrees with the rect', 19, l.GetIndexAtXY(20, r.Top + 1));
  l.SimulateKeyDown(VK_HOME);
  AssertEquals('Home', 0, l.ItemIndex);
  AssertEquals('scrolled back to the top', 0, l.TopIndex);
end;

procedure TListBoxOwnerDrawTest.TestHandlerRectsAreTheMeasuredRows;
var
  l: TODList;
  Bmp: TBitmap;
  k: Integer;
  want: TRect;
begin
  l := MakeList(lbOwnerDrawVariable, @HandleSilent);
  l.OnMeasureItem := @MeasureTallEven;
  Bmp := TBitmap.Create;
  try
    RenderInto(l, Bmp);
  finally Bmp.Free; end;
  AssertTrue('rows were drawn', FCalls >= 2);
  for k := 0 to FCalls - 1 do
  begin
    want := l.CallItemContentRect(FIndexSeen[k]);
    AssertEquals(Format('row %d''s rect top', [FIndexSeen[k]]), want.Top, FRectSeen[k].Top);
    AssertEquals(Format('row %d''s rect bottom', [FIndexSeen[k]]), want.Bottom, FRectSeen[k].Bottom);
    AssertEquals(Format('row %d''s rect left', [FIndexSeen[k]]), want.Left, FRectSeen[k].Left);
  end;
end;

procedure TListBoxOwnerDrawTest.TestCheckListHandlerGetsTheTextAreaAndTheBoxStays;
var
  c: TODCheckList;
  plain: TODCheckList;
  Bmp: TBitmap;
  Img: TBGRABitmap;
  row: TRect;
  x, boxInk: Integer;
  P, G: TBGRAPixel;
begin
  { The check box is the control's to paint in owner draw too (LCL and VCL both shift the
    item rect past it): the handler's rect starts after the box, and the box is still in the
    pixels -- the click that toggles the row is tested against it. }
  c := TODCheckList.Create(FForm);
  c.Parent := FForm;
  c.Font.PixelsPerInch := 96;
  c.ItemHeight := 24;
  c.SetBounds(0, 0, W, H);
  c.Items.Add('One'); c.Items.Add('Two');
  c.Checked[0] := True;
  c.Style := lbOwnerDrawFixed;
  c.OnDrawItem := @HandleSilent;
  plain := TODCheckList.Create(FForm);
  plain.Parent := FForm;
  plain.Font.PixelsPerInch := 96;
  plain.ItemHeight := 24;
  plain.SetBounds(0, 0, W, H);
  plain.Items.Add(''); plain.Items.Add('');
  plain.Checked[0] := True;
  Bmp := TBitmap.Create;
  try
    RenderInto(c, Bmp);
    Img := TBGRABitmap.Create(Bmp);
    try
      AssertEquals('both rows went to the handler', 2, FCalls);
      row := c.CallItemContentRect(0);
      AssertTrue(Format('the handler''s rect starts past the check box (%d > %d + %d)',
        [FRectSeen[0].Left, row.Left, row.Bottom - row.Top - 8]),
        FRectSeen[0].Left >= row.Left + (row.Bottom - row.Top) - 8);
      AssertEquals('and runs to the row''s end', row.Right, FRectSeen[0].Right);
      { The checked box is accent-filled: some pixel in the slot differs from the ground. }
      G := Img.GetPixel(row.Right - 4, row.Top + 2);
      boxInk := 0;
      for x := row.Left + 4 to row.Left + 18 do
      begin
        P := Img.GetPixel(x, (row.Top + row.Bottom) div 2);
        if (Abs(P.red - G.red) + Abs(P.green - G.green) + Abs(P.blue - G.blue)) > 60 then
          Inc(boxInk);
      end;
      AssertTrue(Format('the check box is still painted (%d px)', [boxInk]), boxInk > 3);
    finally Img.Free; end;
  finally Bmp.Free; end;
  AssertFalse('nothing but the captions left the check list', RendersDiffer(c, plain));
end;

procedure TListBoxOwnerDrawTest.TestHeaderRowHandlerGetsTheWholeRow;
var
  c: TODCheckList;
  Bmp: TBitmap;
  row: TRect;
begin
  c := TODCheckList.Create(FForm);
  c.Parent := FForm;
  c.Font.PixelsPerInch := 96;
  c.ItemHeight := 24;
  c.SetBounds(0, 0, W, H);
  c.Items.Add('Group'); c.Items.Add('Item');
  c.Header[0] := True;
  c.Style := lbOwnerDrawFixed;
  c.OnDrawItem := @HandleRecordCanvas;
  Bmp := TBitmap.Create;
  try
    RenderInto(c, Bmp);
  finally Bmp.Free; end;
  AssertEquals('both rows went to the handler', 2, FCalls);
  row := c.CallItemContentRect(0);
  AssertEquals('a header has no check box: its rect is the whole row', row.Left, FRectSeen[0].Left);
  AssertTrue('an item''s is not', FRectSeen[1].Left > row.Left);
  AssertTrue('the header''s canvas comes with its band as the ground, not the list''s',
    FBrushSeen[0] <> FBrushSeen[1]);
end;

initialization
  RegisterTest(TListBoxOwnerDrawTest);
end.
