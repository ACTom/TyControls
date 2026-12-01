unit test.colorbar;
{$mode objfpc}{$H+}
{ #295. The colour bar under a glyph button's icon (ShowColorBar / ColorBarColor, on
  TTyToolButton and TTySpeedButton).

  What is pinned, and how:
  - WHERE: the bar is exactly as wide as the glyph and right under it, in every layout, in a
    split tool button (centred on the glyph, not on the main area -- the rich edit example's
    hand-drawn bar sat left of its glyph), right to left, at 96 / 144 / 192 dpi. Checked on the
    PIXELS: the glyph is a solid square drawn in a colour of its own (GlyphColor), the bar is
    filled in another, so the two ink boxes can be read off the picture and compared; the public
    GlyphDrawRect / ColorBarRect must name the same boxes.
  - WHAT: automatic is the text colour of the state painted, no colour is an outline, a colour
    is that colour; the sentinels are never drawn as a colour; a disabled bar dims with the
    button.
  - NOTHING ELSE MOVES: a button that does not show the bar paints pixel for pixel as one whose
    bar was never touched, and its glyph sits where TyGlyphButtonSplit puts it.
  - SIZE: the height floor grows by the bar and its gap; the tokens are read through the
    button's StyleOverride; the two properties stream on both classes. }
interface
uses
  Classes, SysUtils, Types, Math, fpcunit, testregistry, Forms, Controls, Graphics, LCLType,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Base, tyControls.Button, tyControls.ImageCollection,
  tyControls.GlyphButtons, tyControls.ToolBar, tyControls.Controller;

type
  TTyColorBarTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FIcons: TTyImageCollection;
    FList: TTyVirtualImageList;
    { A tool button wired to the test theme and the square icon, at APPI, AW x AH logical px. }
    function NewTool(APPI: Integer): TTyToolButton;
    function NewSpeed(APPI: Integer): TTySpeedButton;
    procedure UseIcon(B: TTyGlyphButtonBase);
    { Lay the button out at AW x AH (logical px, scaled to its PPI) and paint it. Caller frees. }
    function Paint(B: TTyGlyphButtonBase; AW, AH: Integer): TBGRABitmap;
    { The glyph's and the bar's ink, read off the picture, checked against the public rects. }
    procedure CheckBarUnderGlyph(const AWhat: string; B: TTyGlyphButtonBase; AW, AH: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestBarIsUnderTheGlyphInEveryLayout;
    procedure TestBarFollowsTheGlyphInASplitButton;
    procedure TestBarFollowsTheGlyphRightToLeft;
    procedure TestSpeedButtonShowsTheBarToo;
    procedure TestWithoutAGlyphTheBarIsUnderTheCaption;
    procedure TestAutomaticIsTheTextColourOfEachState;
    procedure TestNoColourIsAnOutline;
    procedure TestAColourIsDrawnAsGiven;
    procedure TestDisabledBarDimsWithTheButton;
    procedure TestDisabledBarFadesWhereTheSkinGreysItsInk;
    procedure TestSwitchedOffIsTheSameAsNeverTouched;
    procedure TestAGivenIconSizeIsKeptBesideABar;
    procedure TestNoBarLeavesTheGlyphWhereTheSplitPutsIt;
    procedure TestFloorGrowsByTheBarAndItsGap;
    procedure TestTokensComeFromTheStyleOverride;
    procedure TestATuckedBarIsStillDrawn;
    procedure TestBarStaysInsideALowButton;
    procedure TestAutoGlyphMeasuresAsItIsDrawn;
    procedure TestRectsAreEmptyWithoutABar;
    procedure TestBothPropertiesStreamOnBothClasses;
  end;

implementation

const
  { Flat values, so every expected number is arithmetic. The glyph has a colour of its own
    (GlyphColor) and the bar another, so each ink box can be found on the picture. }
  CTheme =
    ':root { --colorbar-height: 3px; --colorbar-gap: 1px; --glyph-button-gap: 6px;'
    + ' --drop-arrow-width: 18px; }'
    + ' TyButton, TySpeedButton { background: #FFFFFF; color: #2050A0; border-width: 0;'
    + ' border-radius: 0; padding: 4px 6px; font-size: 12px; opacity: 1; }'
    + ' TyButton:hover, TySpeedButton:hover { background: #FFFFFF; color: #A05020; }'
    + ' TyButton:active, TySpeedButton:active { background: #FFFFFF; color: #602080; }'
    + ' TyButton:disabled, TySpeedButton:disabled { background: #FFFFFF; color: #20A050;'
    + ' opacity: 1; }';
  GlyphR = 0; GlyphG = 200; GlyphB = 0;      // the icon's ink
  BarRed = TColor($0000FF);                  // clRed: the bar's ink in the geometry tests

type
  { RenderTo, CalculatePreferredSize and the hover / pressed fields are protected; a class
    declared here reaches them on any button. }
  TButtonCrack = class(TTyCustomButton);
  TControlCrack = class(TTyCustomControl);
  TGlyphCrack = class(TTyGlyphButtonBase);

function PaintedAt(B: TTyGlyphButtonBase): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(B.Width, B.Height);
    bmp.Canvas.Brush.Color := clFuchsia;   // a ground no theme here paints
    bmp.Canvas.FillRect(0, 0, B.Width, B.Height);
    TButtonCrack(B).RenderTo(bmp.Canvas, Rect(0, 0, B.Width, B.Height), B.Font.PixelsPerInch);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function SameRGB(const P: TBGRAPixel; R, G, B: Byte): Boolean;
begin
  Result := (P.red = R) and (P.green = G) and (P.blue = B);
end;

function SamePx(const A, B: TBGRAPixel): Boolean;
begin
  Result := (A.red = B.red) and (A.green = B.green) and (A.blue = B.blue)
    and (A.alpha = B.alpha);
end;

{ The bounding box of every pixel of exactly (R, G, B); Rect(0, 0, 0, 0) when there is none. }
function InkBox(AImg: TBGRABitmap; R, G, B: Byte): TRect;
var
  x, y: Integer;
  found: Boolean;
begin
  Result := Rect(0, 0, 0, 0);
  found := False;
  for y := 0 to AImg.Height - 1 do
    for x := 0 to AImg.Width - 1 do
      if SameRGB(AImg.GetPixel(x, y), R, G, B) then
      begin
        if not found then
        begin
          Result := Rect(x, y, x + 1, y + 1);
          found := True;
        end
        else
        begin
          if x < Result.Left then Result.Left := x;
          if y < Result.Top then Result.Top := y;
          if x + 1 > Result.Right then Result.Right := x + 1;
          if y + 1 > Result.Bottom then Result.Bottom := y + 1;
        end;
      end;
end;

function RectStr(const R: TRect): string;
begin
  Result := Format('(%d,%d,%d,%d)', [R.Left, R.Top, R.Right, R.Bottom]);
end;

procedure AssertRect(const AMsg: string; const AExpected, AActual: TRect);
begin
  if not EqualRect(AExpected, AActual) then
    raise EAssertionFailedError.Create(AMsg + ': expected ' + RectStr(AExpected)
      + ' but was ' + RectStr(AActual));
end;

function StreamText(AComp: TComponent): string;
var
  ms, ts: TMemoryStream;
  L: TStringList;
begin
  ms := TMemoryStream.Create;
  ts := TMemoryStream.Create;
  L := TStringList.Create;
  try
    ms.WriteComponent(AComp);
    ms.Position := 0;
    ObjectBinaryToText(ms, ts);
    ts.Position := 0;
    L.LoadFromStream(ts);
    Result := L.Text;
  finally
    L.Free;
    ts.Free;
    ms.Free;
  end;
end;

procedure RoundTrip(ASrc, ADst: TComponent);
var
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    ms.WriteComponent(ASrc);
    ms.Position := 0;
    ms.ReadComponent(ADst);
  finally
    ms.Free;
  end;
end;

{ ---- fixture ---- }

procedure TTyColorBarTest.SetUp;
var
  m: TBGRABitmap;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(CTheme);
  FIcons := TTyImageCollection.Create(nil);
  { A solid square: its ink box is its slot. In the glyph colour itself: #308, an image of the
    list keeps its own colours, so the glyph is found by that colour. }
  m := TBGRABitmap.Create(64, 64, BGRA(GlyphR, GlyphG, GlyphB, 255));
  try
    FIcons.AddBitmap('sq', m);
  finally
    m.Free;
  end;
  FList := TTyVirtualImageList.Create(nil);
  FList.Collection := FIcons;
  FList.Names.Text := 'sq';
end;

procedure TTyColorBarTest.TearDown;
begin
  FreeAndNil(FList);
  FreeAndNil(FIcons);
  FreeAndNil(FCtl);
end;

procedure TTyColorBarTest.UseIcon(B: TTyGlyphButtonBase);
begin
  B.Images := FList;
  B.ImageName := 'sq';
  B.GlyphColor := TyRGB(GlyphR, GlyphG, GlyphB);
  B.GlyphSize := 16;
end;

function TTyColorBarTest.NewTool(APPI: Integer): TTyToolButton;
begin
  Result := TTyToolButton.Create(nil);
  Result.Font.PixelsPerInch := APPI;
  Result.Controller := FCtl;
end;

function TTyColorBarTest.NewSpeed(APPI: Integer): TTySpeedButton;
begin
  Result := TTySpeedButton.Create(nil);
  Result.Font.PixelsPerInch := APPI;
  Result.Controller := FCtl;
end;

function TTyColorBarTest.Paint(B: TTyGlyphButtonBase; AW, AH: Integer): TBGRABitmap;
var
  ppi: Integer;
begin
  ppi := B.Font.PixelsPerInch;
  B.SetBounds(0, 0, MulDiv(AW, ppi, 96), MulDiv(AH, ppi, 96));
  Result := PaintedAt(B);
end;

procedure TTyColorBarTest.CheckBarUnderGlyph(const AWhat: string; B: TTyGlyphButtonBase;
  AW, AH: Integer);
var
  img: TBGRABitmap;
  glyphInk, barInk, gr, br: TRect;
  ppi, barH, barGap: Integer;
begin
  img := Paint(B, AW, AH);
  try
    ppi := B.Font.PixelsPerInch;
    barH := MulDiv(3, ppi, 96);
    barGap := MulDiv(1, ppi, 96);
    glyphInk := InkBox(img, GlyphR, GlyphG, GlyphB);
    barInk := InkBox(img, 255, 0, 0);
    gr := B.GlyphDrawRect;
    br := B.ColorBarRect;
    AssertFalse(AWhat + ': the glyph is painted', IsRectEmpty(glyphInk));
    AssertFalse(AWhat + ': the bar is painted', IsRectEmpty(barInk));
    AssertRect(AWhat + ': GlyphDrawRect is where the glyph is', glyphInk, gr);
    AssertRect(AWhat + ': ColorBarRect is where the bar is', barInk, br);
    AssertEquals(AWhat + ': the bar starts where the glyph does', glyphInk.Left, barInk.Left);
    AssertEquals(AWhat + ': and ends where it does', glyphInk.Right, barInk.Right);
    AssertEquals(AWhat + ': the bar is the gap under the glyph', glyphInk.Bottom + barGap, barInk.Top);
    AssertEquals(AWhat + ': and the token''s height', barH, barInk.Bottom - barInk.Top);
    AssertTrue(AWhat + ': and inside the button ' + RectStr(barInk),
      (barInk.Left >= 0) and (barInk.Top >= 0) and (barInk.Right <= B.Width)
      and (barInk.Bottom <= B.Height));
  finally
    img.Free;
  end;
end;

{ ---- where ---- }

{ Turns red when LayoutContent stops putting the bar under the glyph's ink in any layout. }
procedure TTyColorBarTest.TestBarIsUnderTheGlyphInEveryLayout;
const
  PPIS: array[0..2] of Integer = (96, 144, 192);
var
  B: TTyToolButton;
  lay: TTyGlyphLayout;
  i: Integer;
  what: string;
begin
  for i := 0 to High(PPIS) do
  begin
    for lay := Low(TTyGlyphLayout) to High(TTyGlyphLayout) do
    begin
      B := NewTool(PPIS[i]);
      try
        UseIcon(B);
        B.Caption := 'Ab';
        B.GlyphLayout := lay;
        B.ShowColorBar := True;
        B.ColorBarColor := BarRed;
        what := Format('layout %d with a caption at %d dpi', [Ord(lay), PPIS[i]]);
        if lay in [glTop, glBottom] then
          CheckBarUnderGlyph(what, B, 70, 64)
        else
          CheckBarUnderGlyph(what, B, 90, 34);
      finally
        B.Free;
      end;
    end;
    // Icon only: the glyph alone, centred.
    B := NewTool(PPIS[i]);
    try
      UseIcon(B);
      B.ShowCaption := False;
      B.ShowColorBar := True;
      B.ColorBarColor := BarRed;
      CheckBarUnderGlyph(Format('icon only at %d dpi', [PPIS[i]]), B, 30, 30);
    finally
      B.Free;
    end;
  end;
end;

{ Turns red when the bar is centred on the main area or the whole button instead of on the glyph
  of a tbsDropDown / tbsButtonDrop (the GlyphArea override, or DrawContent not using it). }
procedure TTyColorBarTest.TestBarFollowsTheGlyphInASplitButton;
const
  PPIS: array[0..2] of Integer = (96, 144, 192);
var
  B: TTyToolButton;
  st: TTyToolButtonStyle;
  i, withCaption: Integer;
  what: string;
begin
  for i := 0 to High(PPIS) do
    for st := tbsDropDown to tbsButtonDrop do
    begin
      if not (st in [tbsDropDown, tbsButtonDrop]) then Continue;
      for withCaption := 0 to 1 do
      begin
        B := NewTool(PPIS[i]);
        try
          UseIcon(B);
          B.Style := st;
          if withCaption = 1 then B.Caption := 'Ab' else B.ShowCaption := False;
          B.ShowColorBar := True;
          B.ColorBarColor := BarRed;
          what := Format('style %d, caption %d, at %d dpi', [Ord(st), withCaption, PPIS[i]]);
          CheckBarUnderGlyph(what, B, 70, 30);
        finally
          B.Free;
        end;
      end;
    end;
  // The rich edit example's fault, stated as it was seen: an icon-only split button whose bar
  // was centred on the part left of the arrow and not on the glyph.
  B := NewTool(96);
  try
    UseIcon(B);
    B.Style := tbsDropDown;
    B.ShowCaption := False;
    B.ShowColorBar := True;
    B.SetBounds(0, 0, 50, 30);
    AssertEquals('the bar''s middle is the glyph''s middle',
      (B.GlyphDrawRect.Left + B.GlyphDrawRect.Right), (B.ColorBarRect.Left + B.ColorBarRect.Right));
    // ...and the glyph is where it always was: in the main area, clear of the arrow zone.
    AssertFalse('the glyph is left of the arrow zone',
      B.PointInArrow(B.GlyphDrawRect.Right - 1, 15));
    AssertTrue('which starts right after it', B.PointInArrow(B.Width - 1, 15));
    { #299: the arrow part is the trailing 14 px from the edge, and the main part keeps its
      6 px padding on both sides: content 6..(50 - 14 - 6) = 6..30. }
    AssertEquals('centred in the main part: 6..30, beside a 14 px arrow part from the edge',
      6 + (50 - 14 - 6), B.GlyphDrawRect.Left + B.GlyphDrawRect.Right);
  finally
    B.Free;
  end;
end;

{ Turns red when the bar does not follow the glyph to the other side under right to left. }
procedure TTyColorBarTest.TestBarFollowsTheGlyphRightToLeft;
var
  B: TTyToolButton;
  ltrLeft: Integer;
begin
  B := NewTool(96);
  try
    UseIcon(B);
    B.Caption := 'Ab';
    B.ShowColorBar := True;
    B.ColorBarColor := BarRed;
    CheckBarUnderGlyph('left to right', B, 90, 34);
    ltrLeft := B.ColorBarRect.Left;
    B.BiDiMode := bdRightToLeft;
    CheckBarUnderGlyph('right to left', B, 90, 34);
    AssertTrue('right to left the glyph and its bar are on the other side',
      B.ColorBarRect.Left > ltrLeft + 30);
  finally
    B.Free;
  end;
end;

{ Turns red when TTySpeedButton stops publishing the bar or stops drawing it under its glyph. }
procedure TTyColorBarTest.TestSpeedButtonShowsTheBarToo;
var
  S: TTySpeedButton;
begin
  S := NewSpeed(96);
  try
    UseIcon(S);
    S.Caption := 'Ab';
    S.ShowColorBar := True;
    S.ColorBarColor := BarRed;
    CheckBarUnderGlyph('speed button', S, 90, 34);
    S.ShowCaption := False;
    CheckBarUnderGlyph('icon-only speed button', S, 32, 32);
  finally
    S.Free;
  end;
end;

{ Turns red when a button with no glyph puts no bar under its caption, or one not as wide as
  the caption's text. }
procedure TTyColorBarTest.TestWithoutAGlyphTheBarIsUnderTheCaption;
var
  B: TTyToolButton;
  img: TBGRABitmap;
  bar, ink: TRect;
  tw, th, x, y, captionInkBottom: Integer;
  p: TBGRAPixel;
begin
  B := NewTool(96);
  try
    B.Caption := 'Colour';
    B.ShowColorBar := True;
    B.ColorBarColor := BarRed;
    img := Paint(B, 90, 34);
    try
      TButtonCrack(B).MeasureCaption(96, tw, th);
      bar := B.ColorBarRect;
      ink := InkBox(img, 255, 0, 0);
      AssertRect('the bar is painted where ColorBarRect says', bar, ink);
      AssertEquals('as wide as the caption''s text', tw, bar.Right - bar.Left);
      AssertEquals('centred under it', (B.Width - tw) div 2, bar.Left);
      AssertTrue('GlyphDrawRect is empty: there is no glyph', IsRectEmpty(B.GlyphDrawRect));
      // The caption's ink is all above the bar.
      captionInkBottom := -1;
      for y := 0 to img.Height - 1 do
        for x := 0 to img.Width - 1 do
        begin
          p := img.GetPixel(x, y);
          if (p.blue > p.red + 40) then captionInkBottom := y;   // the caption's bluish ink
        end;
      AssertTrue('the caption is drawn', captionInkBottom >= 0);
      AssertTrue(Format('and ends above the bar (%d < %d)', [captionInkBottom, bar.Top]),
        captionInkBottom < bar.Top);
    finally
      img.Free;
    end;
  finally
    B.Free;
  end;
end;

{ ---- what ---- }

{ Turns red when automatic (clDefault) is drawn in anything but the text colour of the state
  being painted -- or is handed to a colour conversion and comes out as a system colour. }
procedure TTyColorBarTest.TestAutomaticIsTheTextColourOfEachState;

  procedure Check(B: TTyToolButton; const AState: string; R, G, Bl: Byte);
  var
    img: TBGRABitmap;
    br: TRect;
  begin
    img := PaintedAt(B);
    try
      br := B.ColorBarRect;
      AssertTrue(AState + ': the bar is there', not IsRectEmpty(br));
      AssertTrue(Format('%s: the bar is the state''s text colour (%d,%d,%d)',
        [AState, img.GetPixel((br.Left + br.Right) div 2, br.Top + 1).red,
        img.GetPixel((br.Left + br.Right) div 2, br.Top + 1).green,
        img.GetPixel((br.Left + br.Right) div 2, br.Top + 1).blue]),
        SameRGB(img.GetPixel((br.Left + br.Right) div 2, br.Top + 1), R, G, Bl));
    finally
      img.Free;
    end;
  end;

var
  B: TTyToolButton;
begin
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.ShowColorBar := True;
    AssertEquals('automatic is the default colour', clDefault, B.ColorBarColor);
    B.SetBounds(0, 0, 30, 30);
    Check(B, 'normal', $20, $50, $A0);
    TControlCrack(B).FHover := True;
    Check(B, 'hover', $A0, $50, $20);
    TControlCrack(B).FHover := False;
    TControlCrack(B).FPressed := True;
    Check(B, 'pressed', $60, $20, $80);
    TControlCrack(B).FPressed := False;
    B.Enabled := False;
    Check(B, 'disabled', $20, $A0, $50);
  finally
    B.Free;
  end;
end;

{ Turns red when no colour (clNone) is filled -- or drawn as a colour at all -- instead of an
  empty outline in the text colour. }
procedure TTyColorBarTest.TestNoColourIsAnOutline;
var
  B: TTyToolButton;
  img: TBGRABitmap;
  br: TRect;
  y, x: Integer;
begin
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.StyleOverride := '--colorbar-height: 6px;';   // tall enough to have an inside
    B.ShowColorBar := True;
    B.ColorBarColor := clNone;
    img := Paint(B, 30, 34);
    try
      br := B.ColorBarRect;
      AssertEquals('six px tall', 6, br.Bottom - br.Top);
      for x := br.Left to br.Right - 1 do
      begin
        AssertTrue('the top edge is inked', SameRGB(img.GetPixel(x, br.Top), $20, $50, $A0));
        AssertTrue('the bottom edge is inked', SameRGB(img.GetPixel(x, br.Bottom - 1), $20, $50, $A0));
      end;
      for y := br.Top to br.Bottom - 1 do
      begin
        AssertTrue('the left edge is inked', SameRGB(img.GetPixel(br.Left, y), $20, $50, $A0));
        AssertTrue('the right edge is inked', SameRGB(img.GetPixel(br.Right - 1, y), $20, $50, $A0));
      end;
      for y := br.Top + 1 to br.Bottom - 2 do
        for x := br.Left + 1 to br.Right - 2 do
          AssertTrue(Format('the inside (%d,%d) is the button''s own white', [x, y]),
            SameRGB(img.GetPixel(x, y), 255, 255, 255));
    finally
      img.Free;
    end;
  finally
    B.Free;
  end;
end;

{ Turns red when a real colour is not filled as given (system colours resolved), or when the
  sentinels and real colours are confused. }
procedure TTyColorBarTest.TestAColourIsDrawnAsGiven;
var
  B: TTyToolButton;
  img: TBGRABitmap;
  br: TRect;
  want: TColor;
begin
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.ShowColorBar := True;
    B.ColorBarColor := RGBToColor($12, $34, $56);
    img := Paint(B, 30, 30);
    try
      br := B.ColorBarRect;
      AssertTrue('a colour is filled as given', SameRGB(img.GetPixel(br.Left, br.Top), $12, $34, $56));
      AssertTrue('edge to edge', SameRGB(img.GetPixel(br.Right - 1, br.Bottom - 1), $12, $34, $56));
    finally
      img.Free;
    end;
    // Black is a colour like any other, not "automatic".
    B.ColorBarColor := clBlack;
    img := PaintedAt(B);
    try
      AssertTrue('black is black', SameRGB(img.GetPixel(br.Left + 1, br.Top + 1), 0, 0, 0));
    finally
      img.Free;
    end;
    // A system colour is the colour it stands for on this system.
    B.ColorBarColor := clHighlight;
    want := ColorToRGB(clHighlight);
    img := PaintedAt(B);
    try
      AssertTrue('a system colour is resolved', SameRGB(img.GetPixel(br.Left + 1, br.Top + 1),
        Red(want), Green(want), Blue(want)));
    finally
      img.Free;
    end;
  finally
    B.Free;
  end;
end;

{ Turns red when a disabled button's bar is not dimmed with it (the layer's :disabled opacity). }
procedure TTyColorBarTest.TestDisabledBarDimsWithTheButton;
var
  B: TTyToolButton;
  img: TBGRABitmap;
  br: TRect;
  p: TBGRAPixel;
begin
  FCtl.LoadThemeCss(CTheme + ' TyButton:disabled { opacity: 0.5; }');
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.ShowColorBar := True;
    B.ColorBarColor := BarRed;
    B.Enabled := False;
    img := Paint(B, 30, 30);
    try
      br := B.ColorBarRect;
      p := img.GetPixel(br.Left + 1, br.Top + 1);
      // Half of red over the fuchsia the button was painted on: not full red, not untouched --
      // and not faded a second time on top of the layer's opacity (green stays 0).
      AssertTrue(Format('dimmed red (%d,%d,%d)', [p.red, p.green, p.blue]),
        (p.red > 200) and (p.green < 10) and (p.blue > 100) and (p.blue < 160));
    finally
      img.Free;
    end;
  finally
    B.Free;
  end;
end;

{ Turns red when a disabled button's bar stays in full colour in a skin that greys its ink
  instead of dimming the layer (no :disabled opacity -- classic, adwaita, antdesign, breeze):
  the colour must be faded halfway toward the button's background. }
procedure TTyColorBarTest.TestDisabledBarFadesWhereTheSkinGreysItsInk;
var
  B: TTyToolButton;
  img: TBGRABitmap;
  br: TRect;
  p: TBGRAPixel;
begin
  // CTheme's :disabled greys the ink and keeps opacity 1.
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.ShowColorBar := True;
    B.ColorBarColor := BarRed;
    img := Paint(B, 30, 30);
    try
      br := B.ColorBarRect;
      p := img.GetPixel(br.Left + 1, br.Top + 1);
      AssertTrue('enabled: full red', SameRGB(p, 255, 0, 0));
    finally
      img.Free;
    end;
    B.Enabled := False;
    img := PaintedAt(B);
    try
      p := img.GetPixel(br.Left + 1, br.Top + 1);
      AssertTrue(Format('disabled: half way from red to the white background (%d,%d,%d)',
        [p.red, p.green, p.blue]),
        (p.red = 255) and (Abs(p.green - 128) <= 1) and (Abs(p.blue - 128) <= 1));
    finally
      img.Free;
    end;
    // The two sentinels follow the ink and are not faded again.
    B.ColorBarColor := clDefault;
    img := PaintedAt(B);
    try
      AssertTrue('automatic: the disabled ink itself',
        SameRGB(img.GetPixel(br.Left + 1, br.Top + 1), $20, $A0, $50));
    finally
      img.Free;
    end;
  finally
    B.Free;
  end;
end;

{ Turns red when a bar button with a GIVEN icon size (its own GlyphSize, or a tool bar's
  IconSize) draws its glyph smaller than a neighbour's without a bar: only an auto-sized glyph
  gives the bar its room (documented in toolbar.md / glyphbuttons.md). }
procedure TTyColorBarTest.TestAGivenIconSizeIsKeptBesideABar;
var
  f: TForm;
  bar: TTyToolBar;
  a, b: TTyToolButton;
  ga, gb: TRect;
  k: Integer;
begin
  for k := 0 to 1 do
  begin
    f := TForm.CreateNew(nil);
    try
      f.SetBounds(0, 0, 400, 200);
      bar := TTyToolBar.Create(f);
      bar.Parent := f;
      bar.Controller := FCtl;
      a := TTyToolButton.Create(f);
      a.Parent := bar;
      b := TTyToolButton.Create(f);
      b.Parent := bar;
      UseIcon(a);
      UseIcon(b);
      if k = 1 then
      begin
        // The bar's icon size instead of the buttons' own.
        a.GlyphSize := 0;
        b.GlyphSize := 0;
        bar.IconSize := 20;
      end;
      b.ShowColorBar := True;
      a.SetBounds(0, 0, 30, 34);
      b.SetBounds(30, 0, 30, 34);
      ga := a.GlyphDrawRect;
      gb := b.GlyphDrawRect;
      AssertEquals(Format('case %d: as wide as the neighbour''s', [k]), ga.Right - ga.Left, gb.Right - gb.Left);
      AssertEquals(Format('case %d: as tall', [k]), ga.Bottom - ga.Top, gb.Bottom - gb.Top);
      if k = 0 then
        AssertEquals('the size it was given', 16, gb.Right - gb.Left)
      else
        AssertEquals('the size the bar gave', 20, gb.Right - gb.Left);
      AssertFalse(Format('case %d: and the bar is under it', [k]), IsRectEmpty(b.ColorBarRect));
    finally
      f.Free;
    end;
  end;
end;

{ ---- nothing else moves ---- }

{ Turns red when a button whose bar was switched on and off again (and coloured meanwhile)
  paints or measures differently from one whose bar was never touched. What it guards is
  "ShowColorBar = False is the same as never touching it" within one build -- not "the same as
  before the feature": that was checked once, across commits, by the review (7776
  configurations identical); TestNoBarLeavesTheGlyphWhereTheSplitPutsIt keeps the geometry half
  of it. }
procedure TTyColorBarTest.TestSwitchedOffIsTheSameAsNeverTouched;

  procedure Configure(B: TTyGlyphButtonBase; ACase: Integer);
  begin
    case ACase of
      0: begin UseIcon(B); B.Caption := 'Ab'; end;
      1: begin UseIcon(B); B.Caption := 'Ab'; B.GlyphLayout := glTop; end;
      2: begin UseIcon(B); B.Caption := 'Ab'; B.GlyphLayout := glBottom; end;
      3: begin UseIcon(B); B.Caption := 'Ab'; B.GlyphLayout := glRight; end;
      4: begin UseIcon(B); B.ShowCaption := False; end;
      5: begin UseIcon(B); B.GlyphSize := 0; B.Caption := 'Ab'; end;            // auto glyph
      6: begin UseIcon(B); B.GlyphSize := 0; B.Caption := 'Ab'; B.GlyphLayout := glTop; end;
      7: B.Caption := 'Caption only';
    end;
    if (ACase in [0, 4]) and (B is TTyToolButton) then TTyToolButton(B).Style := tbsDropDown;
  end;

  procedure Compare(AUntouched, AToggled: TTyGlyphButtonBase; const AWhat: string);
  var
    a, b: TBGRABitmap;
    x, y, pw0, ph0, pw1, ph1: Integer;
  begin
    a := Paint(AUntouched, 90, 64);
    b := Paint(AToggled, 90, 64);
    try
      AssertEquals(AWhat + ': same width', a.Width, b.Width);
      AssertEquals(AWhat + ': same height', a.Height, b.Height);
      for y := 0 to a.Height - 1 do
        for x := 0 to a.Width - 1 do
          if not SamePx(a.GetPixel(x, y), b.GetPixel(x, y)) then
            Fail(Format('%s: pixel (%d,%d) differs', [AWhat, x, y]));
    finally
      a.Free;
      b.Free;
    end;
    pw0 := 0; ph0 := 0; pw1 := 0; ph1 := 0;
    TButtonCrack(AUntouched).CalculatePreferredSize(pw0, ph0, True);
    TButtonCrack(AToggled).CalculatePreferredSize(pw1, ph1, True);
    AssertEquals(AWhat + ': same preferred width', pw0, pw1);
    AssertEquals(AWhat + ': same height floor', AUntouched.Constraints.MinHeight,
      AToggled.Constraints.MinHeight);
    AssertEquals(AWhat + ': same width floor', AUntouched.Constraints.MinWidth,
      AToggled.Constraints.MinWidth);
  end;

var
  u, t: TTyGlyphButtonBase;
  c, k: Integer;
begin
  for k := 0 to 1 do
    for c := 0 to 7 do
    begin
      if k = 0 then
      begin
        u := NewTool(96);
        t := NewTool(96);
      end
      else
      begin
        u := NewSpeed(96);
        t := NewSpeed(96);
      end;
      try
        Configure(u, c);
        Configure(t, c);
        TGlyphCrack(t).ShowColorBar := True;
        TGlyphCrack(t).ColorBarColor := BarRed;
        TGlyphCrack(t).ShowColorBar := False;
        Compare(u, t, Format('kind %d case %d', [k, c]));
      finally
        u.Free;
        t.Free;
      end;
    end;
end;

{ Turns red when the glyph of a button without a bar moves from where TyGlyphButtonSplit and
  TyGlyphButtonIconOnlyRect put it -- the geometry every existing button was drawn with. }
procedure TTyColorBarTest.TestNoBarLeavesTheGlyphWhereTheSplitPutsIt;
var
  B: TTyToolButton;
  box, g, c: TRect;
  lay: TTyGlyphLayout;
begin
  for lay := Low(TTyGlyphLayout) to High(TTyGlyphLayout) do
  begin
    B := NewTool(96);
    try
      UseIcon(B);
      B.Caption := 'Ab';
      B.GlyphLayout := lay;
      B.SetBounds(0, 0, 90, 64);
      box := Rect(6, 4, B.Width - 6, B.Height - 4);   // the theme's padding
      TyGlyphButtonSplit(box, 16, 6, lay, g, c);
      AssertRect(Format('layout %d', [Ord(lay)]), g, B.GlyphDrawRect);
    finally
      B.Free;
    end;
  end;
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.SetBounds(0, 0, 40, 30);
    AssertRect('icon only', TyGlyphButtonIconOnlyRect(Rect(6, 4, 34, 26), 16), B.GlyphDrawRect);
  finally
    B.Free;
  end;
end;

{ ---- size ---- }

{ Turns red when the height floor leaves the bar out (MeasureContentHeight). }
procedure TTyColorBarTest.TestFloorGrowsByTheBarAndItsGap;
const
  PPIS: array[0..1] of Integer = (96, 144);
var
  B: TTyToolButton;
  h0, h1, ppi, i: Integer;
begin
  for i := 0 to High(PPIS) do
  begin
    ppi := PPIS[i];
    // Stacked: glyph, bar, gap, caption -- the bar's height and gap on top of the rest.
    B := NewTool(ppi);
    try
      UseIcon(B);
      B.Caption := 'Ab';
      B.GlyphLayout := glTop;
      h0 := B.Constraints.MinHeight;
      B.ShowColorBar := True;
      h1 := B.Constraints.MinHeight;
      AssertEquals(Format('stacked at %d: the floor grows by height + gap', [ppi]),
        MulDiv(3, ppi, 96) + MulDiv(1, ppi, 96), h1 - h0);
    finally
      B.Free;
    end;
    // No glyph: the caption's line and the bar under it.
    B := NewTool(ppi);
    try
      B.Caption := 'Ab';
      h0 := B.Constraints.MinHeight;
      B.ShowColorBar := True;
      h1 := B.Constraints.MinHeight;
      AssertEquals(Format('caption only at %d', [ppi]),
        MulDiv(3, ppi, 96) + MulDiv(1, ppi, 96), h1 - h0);
    finally
      B.Free;
    end;
    // Beside the caption: the glyph and its bar have to fit.
    B := NewTool(ppi);
    try
      UseIcon(B);
      B.Caption := 'Ab';
      B.ShowColorBar := True;
      AssertTrue(Format('beside the caption at %d the floor holds glyph + gap + bar', [ppi]),
        B.Constraints.MinHeight >= MulDiv(16, ppi, 96) + MulDiv(3, ppi, 96) + MulDiv(1, ppi, 96));
    finally
      B.Free;
    end;
  end;
end;

{ Turns red when the tokens are read past the button's StyleOverride (ActiveController.Metric
  instead of StyleMetric), or when a negative gap is refused. }
procedure TTyColorBarTest.TestTokensComeFromTheStyleOverride;
var
  B: TTyToolButton;
  g, br: TRect;
begin
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.ShowColorBar := True;
    B.SetBounds(0, 0, 40, 40);
    B.StyleOverride := '--colorbar-height: 6px; --colorbar-gap: 3px;';
    g := B.GlyphDrawRect;
    br := B.ColorBarRect;
    AssertEquals('the override''s height', 6, br.Bottom - br.Top);
    AssertEquals('the override''s gap', g.Bottom + 3, br.Top);
    B.StyleOverride := '--colorbar-gap: -2px;';
    g := B.GlyphDrawRect;
    br := B.ColorBarRect;
    AssertEquals('a negative gap tucks the bar into the icon', g.Bottom - 2, br.Top);
    AssertEquals('at the theme''s height', 3, br.Bottom - br.Top);
  finally
    B.Free;
  end;
end;

{ Turns red when a bar tucked into the icon (a negative gap as deep as the bar or deeper, so it
  reserves no room) is dropped instead of drawn: a reserve of 0 only means the glyph stays put. }
procedure TTyColorBarTest.TestATuckedBarIsStillDrawn;
const
  GAPS: array[0..2] of Integer = (-1, -3, -5);
var
  B: TTyToolButton;
  img: TBGRABitmap;
  g, br, ink: TRect;
  i: Integer;
  what: string;
begin
  for i := 0 to High(GAPS) do
  begin
    B := NewTool(96);
    try
      UseIcon(B);
      B.ShowCaption := False;
      B.ShowColorBar := True;
      B.ColorBarColor := BarRed;
      B.StyleOverride := Format('--colorbar-height: 3px; --colorbar-gap: %dpx;', [GAPS[i]]);
      what := Format('gap %d', [GAPS[i]]);
      img := Paint(B, 30, 30);
      try
        g := B.GlyphDrawRect;
        br := B.ColorBarRect;
        ink := InkBox(img, 255, 0, 0);
        AssertFalse(what + ': the bar is there', IsRectEmpty(br));
        AssertRect(what + ': and painted where ColorBarRect says', br, ink);
        AssertEquals(what + ': three px tall', 3, br.Bottom - br.Top);
        AssertEquals(what + ': its top is the gap from the glyph''s bottom', g.Bottom + GAPS[i], br.Top);
        AssertEquals(what + ': overlapping the glyph''s box by min(-gap, height) rows',
          Min(-GAPS[i], 3), g.Bottom - br.Top - Max(0, g.Bottom - br.Bottom));
        AssertEquals(what + ': as wide as the glyph', g.Right - g.Left, br.Right - br.Left);
        AssertEquals(what + ': under its middle', g.Left + g.Right, br.Left + br.Right);
        AssertTrue(what + ': inside the button', (br.Top >= 0) and (br.Bottom <= B.Height));
      finally
        img.Free;
      end;
    finally
      B.Free;
    end;
  end;
  // Under a caption the same: a bar tucked under the caption's line is still drawn.
  B := NewTool(96);
  try
    B.Caption := 'Ab';
    B.ShowColorBar := True;
    B.StyleOverride := '--colorbar-height: 3px; --colorbar-gap: -3px;';
    B.SetBounds(0, 0, 60, 30);
    AssertFalse('caption only, gap -3: the bar is there', IsRectEmpty(B.ColorBarRect));
  finally
    B.Free;
  end;
end;

{ Turns red when glyph and bar are not one unit: a bar that hangs out of the content box of a
  button only as tall as its floor. }
procedure TTyColorBarTest.TestBarStaysInsideALowButton;
var
  B: TTyToolButton;
  br: TRect;
begin
  B := NewTool(96);
  try
    UseIcon(B);
    B.ShowCaption := False;
    B.ShowColorBar := True;
    B.ColorBarColor := BarRed;
    B.SetBounds(0, 0, 30, 1);   // the floor decides
    br := B.ColorBarRect;
    AssertTrue('the bar is inside the content box ' + RectStr(br) + ' of ' + IntToStr(B.Height),
      (br.Top >= 0) and (br.Bottom <= B.Height));
    AssertEquals('glyph and bar fill the floor''s content height exactly',
      B.Constraints.MinHeight, br.Bottom - B.GlyphDrawRect.Top);
    CheckBarUnderGlyph('at the floor', B, 30, 1);
  finally
    B.Free;
  end;
end;

{ Turns red when the glyph-slot measurement (MeasureGlyphSlot) does not take the bar out of an
  auto-sized glyph the way the paint does: AutoSize would then reserve a wider icon than is drawn. }
procedure TTyColorBarTest.TestAutoGlyphMeasuresAsItIsDrawn;
var
  B: TTyToolButton;
  pw, ph, w0: Integer;
begin
  B := NewTool(96);
  try
    UseIcon(B);
    B.GlyphSize := 0;   // auto: as tall as the box leaves
    B.ShowCaption := False;
    B.SetBounds(0, 0, 60, 40);
    pw := 0; ph := 0;
    TButtonCrack(B).CalculatePreferredSize(pw, ph, True);
    w0 := pw;
    B.ShowColorBar := True;
    B.SetBounds(0, 0, 60, 40);
    pw := 0; ph := 0;
    TButtonCrack(B).CalculatePreferredSize(pw, ph, True);
    AssertEquals('the icon gives the bar its room: 4 px narrower', w0 - 4, pw);
    AssertEquals('and the preferred width is the drawn glyph plus the padding',
      (B.GlyphDrawRect.Right - B.GlyphDrawRect.Left) + 12, pw);
  finally
    B.Free;
  end;
end;

procedure TTyColorBarTest.TestRectsAreEmptyWithoutABar;
var
  B: TTyToolButton;
begin
  // Turns red when ColorBarRect reports a bar that is not shown.
  B := NewTool(96);
  try
    UseIcon(B);
    B.SetBounds(0, 0, 40, 30);
    AssertFalse('off by default', B.ShowColorBar);
    AssertTrue('no bar, no rect', IsRectEmpty(B.ColorBarRect));
    AssertFalse('but the glyph has one', IsRectEmpty(B.GlyphDrawRect));
    B.ShowColorBar := True;
    AssertFalse('shown, it has one', IsRectEmpty(B.ColorBarRect));
    B.ImageName := '';
    AssertTrue('no glyph and no caption: nothing to put a bar under', IsRectEmpty(B.ColorBarRect));
    AssertTrue('and no glyph rect', IsRectEmpty(B.GlyphDrawRect));
  finally
    B.Free;
  end;
end;

{ Turns red when either property is not published (or not readable), streams its default, or
  does not come back from a stream, on either class. }
procedure TTyColorBarTest.TestBothPropertiesStreamOnBothClasses;
var
  t1, t2: TTyToolButton;
  s1, s2: TTySpeedButton;
  txt: string;
begin
  t1 := TTyToolButton.Create(nil);
  t2 := TTyToolButton.Create(nil);
  s1 := TTySpeedButton.Create(nil);
  s2 := TTySpeedButton.Create(nil);
  try
    txt := StreamText(t1);
    AssertTrue('a tool button''s defaults are not written', Pos('ColorBar', txt) = 0);
    txt := StreamText(s1);
    AssertTrue('a speed button''s defaults are not written', Pos('ColorBar', txt) = 0);

    t1.ShowColorBar := True;
    t1.ColorBarColor := clNone;
    RoundTrip(t1, t2);
    AssertTrue('ShowColorBar comes back (tool button)', t2.ShowColorBar);
    AssertEquals('ColorBarColor comes back (tool button)', clNone, t2.ColorBarColor);

    s1.ShowColorBar := True;
    s1.ColorBarColor := RGBToColor(1, 2, 3);
    RoundTrip(s1, s2);
    AssertTrue('ShowColorBar comes back (speed button)', s2.ShowColorBar);
    AssertEquals('ColorBarColor comes back (speed button)', RGBToColor(1, 2, 3), s2.ColorBarColor);
  finally
    t1.Free;
    t2.Free;
    s1.Free;
    s2.Free;
  end;
end;

initialization
  RegisterTest(TTyColorBarTest);
end.
