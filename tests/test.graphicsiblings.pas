unit test.graphicsiblings;
{$mode objfpc}{$H+}

{ #394: a windowed control shows the graphic controls under it.

  A windowed control (TTyButton, TTyPanel ...) has a window of its own and paints every pixel
  of it. Where it is not opaque -- the corners outside its rounded shape, a transparent body --
  it fills from its parent's background. The parent's graphic controls (a TImage, a TShape)
  are painted by the parent on its own surface, under every windowed child, so a button laid
  over a picture showed the form's colour in its corners instead of the picture: four white
  corners on a dark picture, where a graphic button (BGRAControls' TBCButton) shows the
  picture.

  The fixture is a white plain TForm with a red TImage at its top left; the controls under
  test are blue with rounded corners. The pictures are the controls' own paint (RenderTo),
  which is what their windows show. }

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, ExtCtrls,
  LMessages, LCLType, BGRABitmap, BGRABitmapTypes, fpcunit, testregistry,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.Button, tyControls.Panel, test.devicescale.support;

type
  TSibButton = class(TTyButton)
  public
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

  TSibPanel = class(TTyPanel)
  public
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure PaintChromeLayer(APainter: TTyPainter; const AOrigin: TPoint); override;
  end;

  TGraphicSiblingsTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FImage: TImage;
    function NewButton(ALeft, ATop: Integer): TSibButton;
    function NewPanel(ALeft, ATop: Integer): TSibPanel;
    { The control's own paint, as its window shows it. }
    function Shot(AControl: TControl): TBGRABitmap;
    procedure AssertRed(const AWhat: string; const APx: TBGRAPixel);
    procedure AssertWhite(const AWhat: string; const APx: TBGRAPixel);
    procedure AssertBlue(const AWhat: string; const APx: TBGRAPixel);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestAButtonOverAnImageShowsTheImageInItsCorners;
    procedure TestAButtonOffTheImageKeepsTheFormColour;
    procedure TestAButtonAcrossTheImagesEdgeShowsEachSideAsItIs;
    procedure TestATransparentButtonShowsTheImageThroughItsBody;
    procedure TestAHiddenImageIsNotShown;
    procedure TestOverlappingGraphicControlsArePaintedInTheirOrder;
    procedure TestAShadowedButtonsCornersShowTheImage;
    procedure TestAPanelsCornersShowTheImage;
    procedure TestATransparentPanelShowsTheImageThroughItsBody;
    procedure TestATranslucentImageIsLaidOverTheFormsColour;
    procedure TestAtTwiceTheDeviceScaleTheCornersShowTheImage;
    procedure TestAGraphicControlsCanvasInUseKeepsItsDC;
    procedure TestAChromeLayerFillsItsHostsCornersFromWhatIsUnderTheHost;
  end;

implementation

const
  cTheme =
    'TyButton { background: #0000FF; color: #0000FF; border-width: 0px; border-radius: 8px; '
    + 'padding: 0px; shadow: 0 0 0 transparent; }'
    + 'TyButton:focus { outline: 0 transparent; }'
    + 'TyPanel { background: #0000FF; color: #0000FF; border: 1px solid #0000FF; '
    + 'border-radius: 8px; shadow: 0 0 0 transparent; }';

procedure TSibButton.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

procedure TSibPanel.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

procedure TSibPanel.PaintChromeLayer(APainter: TTyPainter; const AOrigin: TPoint);
begin
  inherited PaintChromeLayer(APainter, AOrigin);
end;

procedure TGraphicSiblingsTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.Color := clWhite;
  FForm.SetBounds(0, 0, 400, 300);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cTheme);
  FImage := TImage.Create(FForm);
  FImage.Parent := FForm;
  FImage.SetBounds(0, 0, 200, 100);
  FImage.Picture.Bitmap.SetSize(200, 100);
  FImage.Picture.Bitmap.Canvas.Brush.Color := clRed;
  FImage.Picture.Bitmap.Canvas.FillRect(0, 0, 200, 100);
end;

procedure TGraphicSiblingsTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

function TGraphicSiblingsTest.NewButton(ALeft, ATop: Integer): TSibButton;
begin
  Result := TSibButton.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.AutoSize := False;
  Result.Caption := '';
  Result.SetBounds(ALeft, ATop, 80, 30);
end;

function TGraphicSiblingsTest.NewPanel(ALeft, ATop: Integer): TSibPanel;
begin
  Result := TSibPanel.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.Caption := '';
  Result.SetBounds(ALeft, ATop, 100, 50);
end;

function TGraphicSiblingsTest.Shot(AControl: TControl): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AControl.Width, AControl.Height);
    bmp.Canvas.Brush.Color := clLime;   // nothing of the shot may be left unpainted
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    if AControl is TSibButton then
      TSibButton(AControl).RenderTo(bmp.Canvas, Rect(0, 0, bmp.Width, bmp.Height), 96)
    else
      TSibPanel(AControl).RenderTo(bmp.Canvas, Rect(0, 0, bmp.Width, bmp.Height), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

procedure TGraphicSiblingsTest.AssertRed(const AWhat: string; const APx: TBGRAPixel);
begin
  AssertTrue(Format('%s: the image''s red (got %d,%d,%d)', [AWhat, APx.red, APx.green, APx.blue]),
    (APx.red > 200) and (APx.green < 60) and (APx.blue < 60));
end;

procedure TGraphicSiblingsTest.AssertWhite(const AWhat: string; const APx: TBGRAPixel);
begin
  AssertTrue(Format('%s: the form''s white (got %d,%d,%d)', [AWhat, APx.red, APx.green, APx.blue]),
    (APx.red > 200) and (APx.green > 200) and (APx.blue > 200));
end;

procedure TGraphicSiblingsTest.AssertBlue(const AWhat: string; const APx: TBGRAPixel);
begin
  AssertTrue(Format('%s: the control''s blue (got %d,%d,%d)', [AWhat, APx.red, APx.green, APx.blue]),
    (APx.red < 60) and (APx.green < 60) and (APx.blue > 200));
end;

procedure TGraphicSiblingsTest.TestAButtonOverAnImageShowsTheImageInItsCorners;
var
  b: TSibButton;
  img: TBGRABitmap;
begin
  { As it was reported: a button laid on a picture. The corners outside its rounded shape show
    the picture; its body is its own. }
  b := NewButton(40, 30);
  img := Shot(b);
  try
    AssertRed('top left corner', img.GetPixel(0, 0));
    AssertRed('top right corner', img.GetPixel(img.Width - 1, 0));
    AssertRed('bottom left corner', img.GetPixel(0, img.Height - 1));
    AssertRed('bottom right corner', img.GetPixel(img.Width - 1, img.Height - 1));
    AssertBlue('the middle', img.GetPixel(img.Width div 2, img.Height div 2));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAButtonOffTheImageKeepsTheFormColour;
var
  b: TSibButton;
  img: TBGRABitmap;
begin
  { Nothing under it but the form: its corners are the form's colour, as before. }
  b := NewButton(250, 150);
  img := Shot(b);
  try
    AssertWhite('top left corner', img.GetPixel(0, 0));
    AssertWhite('bottom right corner', img.GetPixel(img.Width - 1, img.Height - 1));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAButtonAcrossTheImagesEdgeShowsEachSideAsItIs;
var
  b: TSibButton;
  img: TBGRABitmap;
begin
  { Half on the picture (it ends at x = 200), half on the form: the picture is placed where it
    is, not at the button's origin. }
  b := NewButton(160, 40);   // 160..240
  img := Shot(b);
  try
    AssertRed('top left corner, over the image', img.GetPixel(0, 0));
    AssertWhite('top right corner, past the image', img.GetPixel(img.Width - 1, 0));
    AssertRed('bottom left corner, over the image', img.GetPixel(0, img.Height - 1));
    AssertWhite('bottom right corner, past the image', img.GetPixel(img.Width - 1, img.Height - 1));
  finally
    img.Free;
  end;
  { And below it: the image ends at y = 100. }
  b.SetBounds(40, 85, 80, 30);   // 85..115
  img := Shot(b);
  try
    AssertRed('top left corner, over the image', img.GetPixel(0, 0));
    AssertWhite('bottom left corner, below the image', img.GetPixel(0, img.Height - 1));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestATransparentButtonShowsTheImageThroughItsBody;
var
  b: TSibButton;
  img: TBGRABitmap;
begin
  { A flat or ghost button has no background of its own: its whole body shows what is under it. }
  b := NewButton(40, 30);
  b.StyleOverride := 'background: transparent;';
  img := Shot(b);
  try
    AssertRed('the middle', img.GetPixel(img.Width div 2, img.Height div 2));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAHiddenImageIsNotShown;
var
  b: TSibButton;
  img: TBGRABitmap;
begin
  FImage.Visible := False;
  b := NewButton(40, 30);
  img := Shot(b);
  try
    AssertWhite('top left corner', img.GetPixel(0, 0));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestOverlappingGraphicControlsArePaintedInTheirOrder;
var
  s1, s2: TShape;
  b: TSibButton;
  img: TBGRABitmap;
  px: TBGRAPixel;
begin
  { Two shapes under the button's top left corner: the later one lies over the earlier, as the
    form paints them. }
  FImage.Visible := False;
  s1 := TShape.Create(FForm);
  s1.Parent := FForm;
  s1.Pen.Style := psClear;
  s1.Brush.Color := clRed;
  s1.SetBounds(0, 0, 100, 100);
  s2 := TShape.Create(FForm);
  s2.Parent := FForm;
  s2.Pen.Style := psClear;
  s2.Brush.Color := clLime;
  s2.SetBounds(20, 20, 40, 40);
  b := NewButton(30, 30);
  img := Shot(b);
  try
    px := img.GetPixel(0, 0);   // at (30, 30) on the form: in both shapes
    AssertTrue(Format('top left corner: the later shape''s green (got %d,%d,%d)',
      [px.red, px.green, px.blue]), (px.green > 200) and (px.red < 60) and (px.blue < 60));
    AssertRed('bottom left corner: only the first shape', img.GetPixel(0, img.Height - 1));
    AssertWhite('top right corner: no shape there', img.GetPixel(img.Width - 1, 0));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAShadowedButtonsCornersShowTheImage;
var
  b: TSibButton;
  img: TBGRABitmap;
begin
  { A drop shadow cannot leave a windowed control, so its blur is cleaned out of the corner gaps
    after the frame is drawn; what goes back there is what lies under the button, not the
    form's colour. }
  b := NewButton(40, 30);
  b.StyleOverride := 'shadow: 0 2 6 #00000080;';
  img := Shot(b);
  try
    AssertRed('top left corner', img.GetPixel(0, 0));
    AssertRed('bottom right corner', img.GetPixel(img.Width - 1, img.Height - 1));
    AssertBlue('the middle: the button, not what is under it', img.GetPixel(img.Width div 2, img.Height div 2));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAPanelsCornersShowTheImage;
var
  p: TSibPanel;
  img: TBGRABitmap;
begin
  p := NewPanel(40, 30);
  img := Shot(p);
  try
    AssertRed('top left corner', img.GetPixel(0, 0));
    AssertRed('bottom right corner', img.GetPixel(img.Width - 1, img.Height - 1));
    AssertBlue('the middle', img.GetPixel(img.Width div 2, img.Height div 2));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestATransparentPanelShowsTheImageThroughItsBody;
var
  p: TSibPanel;
  img: TBGRABitmap;
begin
  { A panel's frame with no body of its own: what is under it shows all over it, not only in
    its corners. (A button fills its parent's background once more before its frame; a panel
    has only the frame's.) }
  p := NewPanel(40, 30);
  p.StyleOverride := 'background: transparent;';
  img := Shot(p);
  try
    AssertRed('the middle', img.GetPixel(img.Width div 2, img.Height div 2));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestATranslucentImageIsLaidOverTheFormsColour;
var
  src: TBGRABitmap;
  ms: TMemoryStream;
  b: TSibButton;
  img, ref: TBGRABitmap;
  bmp: TBitmap;
  px, want: TBGRAPixel;
begin
  { A picture with alpha -- a PNG at half opacity -- blends over what the form shows under it,
    as the form draws it. The expectation is the form's own picture: the image painted on white
    the way the form paints it, read where the button's corner is. }
  src := TBGRABitmap.Create(200, 100, BGRA(255, 0, 0, 128));
  ms := TMemoryStream.Create;
  try
    src.SaveToStreamAsPng(ms);
    ms.Position := 0;
    FImage.Picture.LoadFromStream(ms);
  finally
    ms.Free;
    src.Free;
  end;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(FImage.Width, FImage.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    FImage.Perform(LM_PAINT, WParam(bmp.Canvas.Handle), 0);
    ref := TBGRABitmap.Create(bmp);
    try
      want := ref.GetPixel(40, 30);
    finally
      ref.Free;
    end;
  finally
    bmp.Free;
  end;
  AssertTrue(Format('precondition: the image is translucent on white (%d,%d,%d)',
    [want.red, want.green, want.blue]), (want.green > 40) and (want.green < 215));
  b := NewButton(40, 30);
  img := Shot(b);
  try
    px := img.GetPixel(0, 0);
    AssertTrue(Format('top left corner: the image over white as the form shows it, %d,%d,%d (got %d,%d,%d)',
      [want.red, want.green, want.blue, px.red, px.green, px.blue]),
      (Abs(px.red - want.red) <= 3) and (Abs(px.green - want.green) <= 3)
      and (Abs(px.blue - want.blue) <= 3));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAtTwiceTheDeviceScaleTheCornersShowTheImage;
var
  b: TSibButton;
  img: TBGRABitmap;
begin
  { A Retina window: the control's layer has two device pixels to a layout pixel. The image is
    painted at layout size and laid on the layer at its scale; the shadow's corner gaps are
    taken and put back at that scale too. }
  b := NewButton(40, 30);
  img := TyPaintOwnSurface(b, 2);
  try
    AssertEquals('the layer is twice the button', 2 * b.Width, img.Width);
    AssertRed('top left corner', img.GetPixel(0, 0));
    AssertRed('bottom right corner', img.GetPixel(img.Width - 1, img.Height - 1));
    AssertBlue('the middle', img.GetPixel(img.Width div 2, img.Height div 2));
  finally
    img.Free;
  end;
  b.StyleOverride := 'shadow: 0 2 6 #00000080;';
  img := TyPaintOwnSurface(b, 2);
  try
    AssertRed('with a shadow, top left corner', img.GetPixel(0, 0));
    AssertRed('with a shadow, bottom right corner', img.GetPixel(img.Width - 1, img.Height - 1));
  finally
    img.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAGraphicControlsCanvasInUseKeepsItsDC;
var
  box: TPaintBox;
  b: TSibButton;
  host: TBitmap;
  dc: HDC;
  img: TBGRABitmap;
begin
  { A graphic control under the button whose canvas holds a DC -- a paint of its own going on,
    here the button painted onto that very canvas. Painting the control under the button must
    not take the DC away from its canvas (its WMPaint lets go of the canvas's handle when it
    ends): the button's paint, after it, still goes where the canvas pointed. }
  FImage.Visible := False;
  box := TPaintBox.Create(FForm);
  box.Parent := FForm;
  box.SetBounds(40, 30, 80, 30);
  b := NewButton(40, 30);
  host := TBitmap.Create;
  try
    host.PixelFormat := pf24bit;
    host.SetSize(b.Width, b.Height);
    host.Canvas.Brush.Color := clLime;
    host.Canvas.FillRect(0, 0, host.Width, host.Height);
    dc := host.Canvas.Handle;
    host.Canvas.Changing;
    box.Canvas.Lock;
    try
      box.Canvas.Handle := dc;
      b.RenderTo(box.Canvas, Rect(0, 0, b.Width, b.Height), 96);
      AssertTrue('the canvas still holds the DC it was given', box.Canvas.Handle = dc);
      box.Canvas.Handle := 0;
    finally
      box.Canvas.Unlock;
      host.Canvas.Changed;
    end;
    img := TBGRABitmap.Create(host);
    try
      AssertBlue('the button, painted where the canvas pointed', img.GetPixel(b.Width div 2, b.Height div 2));
    finally
      img.Free;
    end;
  finally
    host.Free;
  end;
end;

procedure TGraphicSiblingsTest.TestAChromeLayerFillsItsHostsCornersFromWhatIsUnderTheHost;
const
  cOrigin: TPoint = (X: 60; Y: 6);
var
  p: TSibPanel;
  bmp: TBitmap;
  painter: TTyPainter;
  img: TBGRABitmap;
  px: TBGRAPixel;
begin
  { A panel's frame drawn over a child at its edge (the chrome layer) cleans its corner gaps on
    the child's paint, AOrigin being where the panel's (0,0) is there. They show what lies under
    the PANEL at its corners: the image. The panel straddles the image's right edge (x = 200),
    and the origin is far enough out that a ground looked up at the layer's place instead of the
    panel's (60 px further right) would show white at the left corner. }
  p := NewPanel(150, 20);   // 150..250
  bmp := TBitmap.Create;
  painter := TTyPainter.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(p.Width + cOrigin.X + 10, p.Height + 2 * cOrigin.Y);
    bmp.Canvas.Brush.Color := clLime;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    painter.BeginPaint(bmp.Canvas, Rect(0, 0, bmp.Width, bmp.Height), 96);
    p.PaintChromeLayer(painter, cOrigin);
    painter.EndPaint;
    img := TBGRABitmap.Create(bmp);
    try
      AssertRed('the panel''s top left corner', img.GetPixel(cOrigin.X, cOrigin.Y));
      AssertWhite('the panel''s top right corner',
        img.GetPixel(cOrigin.X + p.Width - 1, cOrigin.Y));
      px := img.GetPixel(cOrigin.X + p.Width div 2, cOrigin.Y + p.Height div 2);
      AssertTrue(Format('inside the frame the child is left as it was (got %d,%d,%d)',
        [px.red, px.green, px.blue]), (px.green > 200) and (px.red < 60) and (px.blue < 60));
    finally
      img.Free;
    end;
  finally
    painter.Free;
    bmp.Free;
  end;
end;

initialization
  RegisterTest(TGraphicSiblingsTest);
end.
