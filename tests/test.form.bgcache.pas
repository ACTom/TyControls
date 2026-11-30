unit test.form.bgcache;

{$mode objfpc}{$H+}

{ #301: the form keeps its rendered background (TTyForm.PaintBackgroundCached).

  The Surface used to keep it (test.formsurface.cache holds that contract and still does: the
  Surface now paints through the form's cache). A form without a Surface paints its background
  itself, and every repaint of a windowless control on it damages the form: without a cache
  each such repaint rendered the whole background again (measured ~11 ms for a 24 x 24 repaint
  of a 1200 x 800 gradient form, against 0.5 ms through the Surface's cache). These are the
  Surface's thirteen tests, for the form, plus: only the clip box is copied; thirty small real
  repaints render once; a Surface and its form share the one cache. Counts, not milliseconds.
  Every paint lands on a bitmap first filled with a sentinel colour. }

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Forms,
  BGRABitmap, BGRABitmapTypes,
  fpcunit, testregistry,
  tyControls.Types, tyControls.Base, tyControls.Controller, tyControls.Painter,
  tyControls.Form, tyControls.FormSurface;

type
  TBgFormProbe = class(TTyForm)
  protected
    procedure Paint; override;
  public
    Paints: Integer;
    { What Paint does with its own canvas, on any canvas. }
    procedure PaintOn(ACanvas: TCanvas);
  end;

  TFormBgCacheTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TBgFormProbe;
    procedure MakeFixture(const ACss: string);
    procedure FreeFixture;
    function Shot(AScale: Integer = 1): TBGRABitmap;
    function DirectShot(AScale: Integer = 1; ADeviceUnits: Boolean = True): TBGRABitmap;
    function FrameShot(AScale: Integer; ADeviceUnits: Boolean = True): TBGRABitmap;
    procedure AssertSameBytes(const AMsg: string; A, B: TBGRABitmap);
    procedure AssertShotIsDirect(const AMsg: string);
    function CentreOf(ABmp: TBGRABitmap): TBGRAPixel;
    function Renders: Integer;
  protected
    procedure TearDown; override;
  published
    procedure TestTheDirectPathIsThePaintersFrame;
    procedure TestASecondPaintBlitsInsteadOfRendering;
    procedure TestTheBlitIsTheBytesTheDirectPathLaysDown;
    procedure TestInvalidateRendersAgain;
    procedure TestResizeRendersAgain;
    procedure TestTheFormsStyleOverrideRendersAgain;
    procedure TestAThemeChangeRendersAgain;
    procedure TestAModelChangeNobodyAnnouncedRendersAgain;
    procedure TestTheFormsPpiRendersAgain;
    procedure TestATranslucentBackgroundIsNeverKept;
    procedure TestAtTheDeviceScaleTheBackgroundIsThePaintersFrame;
    procedure TestADeviceScaleChangeRendersAgain;
    procedure TestOnALayoutCanvasTheDirectBackgroundIsThePaintersFrame;
    procedure TestASurfaceAndItsFormShareOneCache;
    {$IFDEF LCLWin32}
    procedure TestOnlyTheClipBoxIsCopied;
    procedure TestAPaintThatShowsNothingRendersNothing;
    procedure TestTheFirstPaintThatShowsSomethingRenders;
    procedure TestThirtySmallRepaintsOfAShownFormRenderOnce;
    {$ENDIF}
  end;

implementation

uses
  {$IFDEF LCLWin32}Windows, tyControls.Win32ClientBuffer,{$ENDIF}
  LCLType, LCLIntf;

const
  cW = 300;
  cH = 200;
  cSentinel = clFuchsia;
  cSolidCss = 'TyForm { background: #2060A0; border-color: #F0C000; border-width: 3; }';
  cGradientCss = 'TyForm { background: linear-gradient(90deg, #FF0000, #0000FF); }';

procedure TBgFormProbe.Paint;
begin
  Inc(Paints);
  inherited Paint;
end;

procedure TBgFormProbe.PaintOn(ACanvas: TCanvas);
begin
  PaintBackgroundCached(ACanvas, ClientWidth, ClientHeight);
end;

procedure TFormBgCacheTest.MakeFixture(const ACss: string);
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(ACss);
  FForm := TBgFormProbe.CreateNew(nil);
  FForm.SetBounds(0, 0, cW, cH);
  FForm.Controller := FCtl;
end;

procedure TFormBgCacheTest.FreeFixture;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

procedure TFormBgCacheTest.TearDown;
begin
  FreeFixture;
end;

function TFormBgCacheTest.Renders: Integer;
begin
  Result := FForm.BackgroundRenders;
end;

function Ground(AW, AH: Integer): Graphics.TBitmap;
begin
  Result := Graphics.TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(AW, AH);
  Result.Canvas.Brush.Color := cSentinel;
  Result.Canvas.FillRect(0, 0, AW, AH);
end;

function TFormBgCacheTest.Shot(AScale: Integer): TBGRABitmap;
var
  host: Graphics.TBitmap;
begin
  host := Ground(FForm.ClientWidth * AScale, FForm.ClientHeight * AScale);
  try
    if AScale > 1 then TyForceDeviceScaleForTest(AScale, True, False);
    try
      FForm.PaintOn(host.Canvas);
    finally
      TyForceDeviceScaleForTest(0, False);
    end;
    Result := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
end;

function TFormBgCacheTest.DirectShot(AScale: Integer; ADeviceUnits: Boolean): TBGRABitmap;
var
  host: Graphics.TBitmap;
  g: Integer;
begin
  if ADeviceUnits then g := AScale else g := 1;
  host := Ground(FForm.ClientWidth * g, FForm.ClientHeight * g);
  try
    if AScale > 1 then TyForceDeviceScaleForTest(AScale, ADeviceUnits, False);
    try
      FForm.RenderBackgroundTo(host.Canvas, FForm.ClientRect);
    finally
      TyForceDeviceScaleForTest(0, False);
    end;
    Result := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
end;

function TFormBgCacheTest.FrameShot(AScale: Integer; ADeviceUnits: Boolean): TBGRABitmap;
var
  host: Graphics.TBitmap;
  st: TTyStyleSet;
  P: TTyPainter;
  r: TRect;
  g: Integer;
begin
  r := FForm.ClientRect;
  st := FCtl.Model.ResolveStyle('TyForm', '', []);
  if ADeviceUnits then g := AScale else g := 1;
  host := Ground(r.Right * g, r.Bottom * g);
  try
    if AScale > 1 then TyForceDeviceScaleForTest(AScale, ADeviceUnits, False);
    P := TTyPainter.Create;
    try
      P.BeginPaint(host.Canvas, r, FForm.Font.PixelsPerInch);
      P.FillBackground(r, st.Background, 0);
      if (st.Background.Kind <> tfkImage) and (tpBorderColor in st.Present)
         and (st.BorderWidth > 0) then
        P.StrokeBorder(r, st.BorderRadius, st.BorderWidth, st.BorderColor);
      P.EndPaint;
    finally
      P.Free;
      TyForceDeviceScaleForTest(0, False);
    end;
    Result := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
end;

procedure TFormBgCacheTest.AssertSameBytes(const AMsg: string; A, B: TBGRABitmap);
var
  x, y, diff: Integer;
  pa, pb: TBGRAPixel;
begin
  AssertEquals(AMsg + ': width', B.Width, A.Width);
  AssertEquals(AMsg + ': height', B.Height, A.Height);
  diff := 0;
  for y := 0 to A.Height - 1 do
    for x := 0 to A.Width - 1 do
    begin
      pa := A.GetPixel(x, y);
      pb := B.GetPixel(x, y);
      if (pa.red <> pb.red) or (pa.green <> pb.green) or (pa.blue <> pb.blue) then
        Inc(diff);
    end;
  AssertEquals(AMsg + ': pixels that differ', 0, diff);
end;

procedure TFormBgCacheTest.AssertShotIsDirect(const AMsg: string);
var
  a, b: TBGRABitmap;
begin
  a := Shot;
  b := DirectShot;
  try
    AssertSameBytes(AMsg, a, b);
  finally
    a.Free;
    b.Free;
  end;
end;

function TFormBgCacheTest.CentreOf(ABmp: TBGRABitmap): TBGRAPixel;
begin
  Result := ABmp.GetPixel(ABmp.Width div 2, ABmp.Height div 2);
end;

procedure TFormBgCacheTest.TestTheDirectPathIsThePaintersFrame;

  procedure Check(const ACss: string);
  var
    frame, cur: TBGRABitmap;
  begin
    MakeFixture(ACss);
    frame := nil; cur := nil;
    try
      frame := FrameShot(1);
      cur := DirectShot;
      AssertSameBytes(ACss, cur, frame);
    finally
      cur.Free; frame.Free;
      FreeFixture;
    end;
  end;

begin
  // Red if RenderBackgroundTo stops being the painter's frame (the reference the cache is held to).
  Check(cSolidCss);
  Check(cGradientCss);
  Check('TyForm { background: #2060A080; border-color: #F0C00080; border-width: 2; }');
end;

procedure TFormBgCacheTest.TestASecondPaintBlitsInsteadOfRendering;
var
  a: TBGRABitmap;
begin
  // Red without the form's cache (every paint renders).
  MakeFixture(cSolidCss);
  a := Shot;
  a.Free;
  AssertEquals('the first paint renders', 1, Renders);
  a := Shot;
  a.Free;
  a := Shot;
  a.Free;
  AssertEquals('an unchanged form is not rendered again', 1, Renders);
end;

procedure TFormBgCacheTest.TestTheBlitIsTheBytesTheDirectPathLaysDown;
var
  a: TBGRABitmap;
begin
  // Red if what the cache copies differs from what the direct path lays down.
  MakeFixture(cSolidCss);
  a := Shot;
  a.Free;
  AssertShotIsDirect('solid background with a frame, from the cache');
  AssertEquals('precondition: that was a blit', 1, Renders);
  FreeFixture;
  MakeFixture(cGradientCss);
  a := Shot;
  a.Free;
  AssertShotIsDirect('gradient background, from the cache');
  AssertEquals('precondition: that was a blit', 1, Renders);
end;

procedure TFormBgCacheTest.TestInvalidateRendersAgain;
var
  a: TBGRABitmap;
begin
  // Red if the form's Invalidate does not drop the kept background.
  MakeFixture(cSolidCss);
  a := Shot;
  a.Free;
  FForm.Invalidate;
  a := Shot;
  a.Free;
  AssertEquals('the form''s own Invalidate drops the kept background', 2, Renders);
end;

procedure TFormBgCacheTest.TestResizeRendersAgain;
var
  a: TBGRABitmap;
begin
  // Red if a size change is copied from a cache of the old size.
  MakeFixture(cGradientCss);
  a := Shot;
  a.Free;
  FForm.SetBounds(0, 0, cW + 40, cH);
  AssertShotIsDirect('after a resize');
  AssertEquals('a new size is rendered', 2, Renders);
end;

procedure TFormBgCacheTest.TestTheFormsStyleOverrideRendersAgain;
var
  a: TBGRABitmap;
  p: TBGRAPixel;
begin
  // Red if the key leaves out the form's StyleOverride.
  MakeFixture(cSolidCss);
  a := Shot;
  a.Free;
  FForm.StyleOverride := 'background: #10C040;';
  a := Shot;
  try
    p := CentreOf(a);
    AssertTrue(Format('the form''s override shows (got #%.2x%.2x%.2x)', [p.red, p.green, p.blue]),
      (p.red = $10) and (p.green = $C0) and (p.blue = $40));
  finally
    a.Free;
  end;
  AssertShotIsDirect('after the override');
end;

procedure TFormBgCacheTest.TestAThemeChangeRendersAgain;
var
  a: TBGRABitmap;
  p: TBGRAPixel;
begin
  // Red if a theme loaded into the controller is not seen by the cache.
  MakeFixture(cSolidCss);
  a := Shot;
  a.Free;
  FCtl.LoadThemeCss('TyForm { background: #C02020; }');
  a := Shot;
  try
    p := CentreOf(a);
    AssertTrue(Format('the new theme shows (got #%.2x%.2x%.2x)', [p.red, p.green, p.blue]),
      (p.red = $C0) and (p.green = $20) and (p.blue = $20));
  finally
    a.Free;
  end;
end;

procedure TFormBgCacheTest.TestAModelChangeNobodyAnnouncedRendersAgain;
var
  a: TBGRABitmap;
  p: TBGRAPixel;
begin
  // Red if the key is not compared on every paint (a model change tells no control).
  MakeFixture(':root { --bg: #2060A0; } TyForm { background: var(--bg); }');
  a := Shot;
  a.Free;
  FCtl.Model.SetVarOverride('bg', '#C02020');
  a := Shot;
  try
    p := CentreOf(a);
    AssertTrue(Format('the changed variable shows (got #%.2x%.2x%.2x)', [p.red, p.green, p.blue]),
      (p.red = $C0) and (p.green = $20) and (p.blue = $20));
  finally
    a.Free;
  end;
  AssertEquals('it was rendered again', 2, Renders);
end;

procedure TFormBgCacheTest.TestTheFormsPpiRendersAgain;
var
  a: TBGRABitmap;
begin
  // Red if the key leaves out the form's PPI (the 3-px frame changes width).
  MakeFixture(cSolidCss);
  a := Shot;
  a.Free;
  FForm.Font.PixelsPerInch := 168;
  AssertShotIsDirect('after the form''s PPI changed');
  AssertEquals('the form''s PPI is part of what is kept', 2, Renders);
end;

procedure TFormBgCacheTest.TestATranslucentBackgroundIsNeverKept;
var
  a: TBGRABitmap;
begin
  // Red if a translucent background is kept (a snapshot cannot composite onto the window).
  MakeFixture('TyForm { background: #2060A080; }');
  AssertShotIsDirect('a translucent background, first paint');
  AssertShotIsDirect('a translucent background, second paint');
  AssertEquals('every paint renders it', 2, Renders);
  a := Shot;
  a.Free;
  AssertEquals('and so does the next', 3, Renders);
end;

procedure TFormBgCacheTest.TestAtTheDeviceScaleTheBackgroundIsThePaintersFrame;

  procedure Check(const ACss: string; AKept: Boolean);
  var
    frame, direct, kept, blit: TBGRABitmap;
  begin
    MakeFixture(ACss);
    frame := nil; direct := nil; kept := nil; blit := nil;
    try
      frame := FrameShot(2);
      direct := DirectShot(2);
      kept := Shot(2);
      blit := Shot(2);
      AssertSameBytes(ACss + ' (direct, S = 2)', direct, frame);
      AssertSameBytes(ACss + ' (the form rendering, S = 2)', kept, frame);
      AssertSameBytes(ACss + ' (the form blitting, S = 2)', blit, frame);
      if AKept then
        AssertEquals(ACss + ': at S = 2 the second paint blits', 1, Renders)
      else
        AssertEquals(ACss + ': translucent, rendered every time', 2, Renders);
    finally
      blit.Free; kept.Free; direct.Free; frame.Free;
      FreeFixture;
    end;
  end;

begin
  // Red if the cache is held at the layout size on a device-scale canvas (#83).
  Check(cSolidCss, True);
  Check(cGradientCss, True);
  Check('TyForm { background: #2060A080; border-color: #F0C00080; border-width: 2; }', False);
end;

procedure TFormBgCacheTest.TestADeviceScaleChangeRendersAgain;
var
  a: TBGRABitmap;
begin
  // Red if a change of device scale is copied from the other scale's cache.
  MakeFixture(cSolidCss);
  a := Shot(2);
  a.Free;
  AssertEquals('precondition: the S = 2 paint rendered', 1, Renders);
  AssertShotIsDirect('back at S = 1');
  AssertEquals('a new device scale is rendered', 2, Renders);
end;

procedure TFormBgCacheTest.TestOnALayoutCanvasTheDirectBackgroundIsThePaintersFrame;

  procedure Check(const ACss: string);
  var
    frame, direct, kept: TBGRABitmap;
  begin
    MakeFixture(ACss);
    frame := nil; direct := nil; kept := nil;
    try
      frame := FrameShot(2, False);
      direct := DirectShot(2, False);
      AssertSameBytes(ACss + ' (direct, S = 2, layout units)', direct, frame);
    finally
      kept.Free; direct.Free; frame.Free;
      FreeFixture;
    end;
  end;

begin
  // Red if the direct path at S = 2 on a layout canvas is not the painter's frame.
  Check('TyForm { background: #2060A0; border-color: #F0C000; border-width: 3; border-radius: 9; }');
  Check(cGradientCss);
end;

{$IFDEF LCLWin32}
procedure TFormBgCacheTest.TestOnlyTheClipBoxIsCopied;
var
  host: Graphics.TBitmap;
  a, direct: TBGRABitmap;
  rgn: HRGN;
  p: TBGRAPixel;
begin
  // Red if the copy ignores the canvas's clip box (or copies from the wrong place in it).
  MakeFixture(cGradientCss);
  a := Shot;            // renders into the cache
  a.Free;
  host := Ground(cW, cH);
  try
    rgn := CreateRectRgn(100, 50, 160, 90);
    SelectClipRgn(host.Canvas.Handle, rgn);
    DeleteObject(rgn);
    FForm.PaintOn(host.Canvas);
    SelectClipRgn(host.Canvas.Handle, 0);
    a := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
  direct := DirectShot;
  try
    AssertEquals('a copy, not a render', 1, Renders);
    p := a.GetPixel(10, 10);
    AssertTrue('outside the clip box: the sentinel',
      (p.red = $FF) and (p.green = 0) and (p.blue = $FF));
    p := a.GetPixel(130, 70);
    AssertTrue('inside: the background at that place',
      (p.red = direct.GetPixel(130, 70).red) and (p.blue = direct.GetPixel(130, 70).blue));
  finally
    a.Free;
    direct.Free;
  end;
end;

{ A canvas none of whose pixels can be drawn: what the form is handed when its controls
  cover all of it, which is every step of a resize on most forms. }
procedure ShutClip(ACanvas: TCanvas);
var
  rgn: HRGN;
begin
  rgn := CreateRectRgn(0, 0, 0, 0);
  SelectClipRgn(ACanvas.Handle, rgn);
  DeleteObject(rgn);
end;

procedure TFormBgCacheTest.TestAPaintThatShowsNothingRendersNothing;
var
  host: Graphics.TBitmap;
begin
  // Red if the background is rendered for a paint in which no pixel of the form shows (#303).
  MakeFixture(cGradientCss);
  host := Ground(cW, cH);
  try
    ShutClip(host.Canvas);
    FForm.PaintOn(host.Canvas);
    AssertEquals('nothing to show: nothing rendered', 0, Renders);
    FForm.SetBounds(0, 0, cW + 40, cH + 30);
    FForm.PaintOn(host.Canvas);
    AssertEquals('nor at the next size', 0, Renders);
  finally
    host.Free;
  end;
end;

procedure TFormBgCacheTest.TestTheFirstPaintThatShowsSomethingRenders;
var
  host: Graphics.TBitmap;
  a, direct: TBGRABitmap;
begin
  // Red if a paint that was skipped leaves the form believing its background is rendered.
  MakeFixture(cGradientCss);
  host := Ground(cW, cH);
  try
    ShutClip(host.Canvas);
    FForm.PaintOn(host.Canvas);
  finally
    host.Free;
  end;
  a := Shot;
  direct := DirectShot;
  try
    AssertEquals('the paint that shows the form renders it', 1, Renders);
    AssertSameBytes('and lays down the background', direct, a);
  finally
    a.Free;
    direct.Free;
  end;
end;
{$ENDIF}

type
  TSurfaceOn = class(TTyCustomFormSurface)
  public
    procedure PaintOn(ACanvas: TCanvas);
    function Renders: Integer;
  end;

procedure TSurfaceOn.PaintOn(ACanvas: TCanvas);
begin
  PaintFormBackground(GetParentForm(Self), ACanvas);
end;

function TSurfaceOn.Renders: Integer;
begin
  Result := BgRenders;
end;

procedure TFormBgCacheTest.TestASurfaceAndItsFormShareOneCache;
var
  s: TSurfaceOn;
  a: TBGRABitmap;
  host: Graphics.TBitmap;
begin
  // Red if the Surface keeps a cache of its own again (two renders of one background).
  MakeFixture(cSolidCss);
  s := TSurfaceOn.Create(FForm);
  s.Parent := FForm;
  s.SetBounds(0, 0, cW, cH);
  host := Ground(cW, cH);
  try
    s.PaintOn(host.Canvas);
    AssertEquals('the Surface''s paint rendered once', 1, s.Renders);
    a := Shot;           // the form's own paint at the same size
    a.Free;
    AssertEquals('the form copies what the Surface rendered', 1, Renders);
    s.Invalidate;
    s.PaintOn(host.Canvas);
    AssertEquals('the Surface''s Invalidate drops the form''s cache', 2, Renders);
  finally
    host.Free;
  end;
end;

{$IFDEF LCLWin32}
var
  GFakeDC: HDC;
  GFakeOld: HGDIOBJ;
  GFakeBmp: HBITMAP;
  GRealPS: Windows.TPaintStruct;
  GBox: Windows.RECT;

{ What BeginPaint gives on a screen for an update box GBox (an off-screen window's own DC clips
  everything away). }
function FakeBeginPaint(Wnd: HWND; var PS: Windows.TPaintStruct): HDC;
begin
  Windows.BeginPaint(Wnd, GRealPS);
  SelectClipRgn(GFakeDC, 0);
  IntersectClipRect(GFakeDC, GBox.Left, GBox.Top, GBox.Right, GBox.Bottom);
  PS := GRealPS;
  PS.hdc := GFakeDC;
  Result := GFakeDC;
end;

procedure FakeEndPaint(Wnd: HWND; var PS: Windows.TPaintStruct);
begin
  Windows.EndPaint(Wnd, GRealPS);
end;

procedure TFormBgCacheTest.TestThirtySmallRepaintsOfAShownFormRenderOnce;
var
  savedBegin: TTyWin32BeginPaintFn;
  savedEnd: TTyWin32EndPaintFn;
  cr: Windows.RECT;
  i, before, paints: Integer;
  sdc: HDC;
begin
  // Red without the cache in TTyForm.Paint: each small repaint renders the whole background.
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cGradientCss);
  FForm := TBgFormProbe.CreateNew(nil);
  FForm.DoubleBuffered := True;
  FForm.Controller := FCtl;
  FForm.SetBounds(-4000, -4000, 600, 400);
  FForm.Visible := True;
  Application.ProcessMessages;
  Application.ProcessMessages;
  savedBegin := TyWin32BufferBeginPaint;
  savedEnd := TyWin32BufferEndPaint;
  Windows.GetClientRect(FForm.Handle, @cr);
  GFakeDC := CreateCompatibleDC(0);
  sdc := GetDC(0);
  GFakeBmp := CreateCompatibleBitmap(sdc, cr.Right, cr.Bottom);
  ReleaseDC(0, sdc);
  GFakeOld := SelectObject(GFakeDC, GFakeBmp);
  TyWin32BufferBeginPaint := @FakeBeginPaint;
  TyWin32BufferEndPaint := @FakeEndPaint;
  try
    FForm.Invalidate;                     // drops the kept background
    before := FForm.BackgroundRenders;
    paints := FForm.Paints;
    GBox := cr;
    RedrawWindow(FForm.Handle, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
    for i := 1 to 30 do
    begin
      GBox.Left := 20 + i * 5;
      GBox.Top := 30 + i * 3;
      GBox.Right := GBox.Left + 24;
      GBox.Bottom := GBox.Top + 24;
      RedrawWindow(FForm.Handle, @GBox, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
    end;
    AssertEquals('setup: the form painted 31 times', paints + 31, FForm.Paints);
    AssertEquals('one render for a full paint and thirty 24 x 24 repaints', before + 1,
      FForm.BackgroundRenders);
  finally
    TyWin32BufferBeginPaint := savedBegin;
    TyWin32BufferEndPaint := savedEnd;
    SelectObject(GFakeDC, GFakeOld);
    DeleteObject(GFakeBmp);
    DeleteDC(GFakeDC);
  end;
end;
{$ENDIF}

initialization
  RegisterTest(TFormBgCacheTest);

end.
