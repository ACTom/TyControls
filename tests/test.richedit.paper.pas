unit test.richedit.paper;

{ TTyRichEdit's two looks (#385): the document look - white paper and black automatic text
  whatever the theme, its colours the paper tokens (--paper, --paper-ink, --paper-selection,
  --paper-link) - and the theme look (the theme's colours, as before). ColorMode and PaperColor
  are views of tokens in the control's own StyleOverride; PaperColor tints the paper for
  viewing and is never saved; a document's own page colour wins over it.

  Headless, on the control suite's probe (the test device: glyphs are solid boxes of their
  ink): no window, no focus. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, fpcunit, testregistry, Controls, Graphics, LCLType, Forms,
  ExtCtrls, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.StyleModel, tyControls.Painter, tyControls.Controller,
  tyControls.BuiltinThemes, tyControls.Css.Parser, tyControls.RichEdit.Layout,
  tyControls.RichEdit, test.richedit.control;

type
  { The probe with the column guide drawn by hand and the style it resolves now. }
  TPaperProbe = class(TRichProbe)
  public
    procedure GuideOn(ACanvas: TCanvas);
    function StyleNow: TTyStyleSet;
    procedure UseParentFont(AOn: Boolean);
  end;

  TTyRichEditPaperTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FRich: TPaperProbe;
    FMore: TList;
    function NewProbe: TPaperProbe;
    procedure LoadRtf(ARich: TPaperProbe; const S: string);
    procedure Dark;
    { The control painted into a bitmap of its size filled ABack first: RenderTo, or
      (AViaPaint) a paint as the window's - the kept frame reused while its signature is
      the same. The caller frees it. }
    function Shot(ARich: TPaperProbe; AViaPaint: Boolean = False;
      ABack: TColor = $FF00FF): TBGRABitmap;
    function CaretPx(ARich: TPaperProbe): TBGRAPixel;
    // a paint as the window's of the whole control (the kept frame reused while it may be)
    procedure PaintAll;
    // pixels of the kept surface that are AColor
    function SurfaceCount(const AColor: TBGRAPixel): Integer;
    // a point inside the character at APos
    function At(APos: Integer): TPoint;
    function GuidePx(ARich: TPaperProbe): TBGRAPixel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultIsWhitePaperAndBlackInkUnderTheDarkMode;
    procedure TestCaretAndGuideTakeTheInkOfThePaper;
    procedure TestThemeLookIsTheThemesColours;
    procedure TestAControllerTokenSwitchesControlsThatSayNothing;
    procedure TestColorModeIsAViewOfItsToken;
    procedure TestPaperColorIsAViewOfItsToken;
    procedure TestTheFormFileHoldsOnlyStyleOverride;
    procedure TestPaperColorIsNeverSaved;
    procedure TestAPageColorWinsAndDarkGroundsTurnTheInkLight;
    procedure TestPaperColorInTheThemeLook;
    procedure TestRenderToDrawsThePaperUnderTheDarkMode;
    procedure TestASkinsPaperReachesTheControl;
    procedure TestEveryBuiltinSkinKeepsTheInkReadable;
    procedure TestADisabledControlFadesItsPaper;
    procedure TestChangingTheLookRepaints;
    procedure TestTheControlsFontColourIsTheInkOnThePaper;
    procedure TestATransparentPaperIsNoPaper;
    procedure TestAnUnknownOwnWordLeavesTheLookToTheTheme;
    procedure TestAClickAndABlinkDrawNoTextOnThePaper;
    procedure TestTheSelectionIsPaintedOnThePaper;
  end;

implementation

const
  // two paragraphs of text in the automatic colour
  AutoDoc = '{\rtf1\ansi{\fonttbl{\f0 Arial;}}' +
    '\pard\f0\fs36 Automatic text here\par' +
    '\pard\f0\fs36 more automatic text\par}';
  Mint = $CCEDC7;   // RGBToColor($C7, $ED, $CC)

{ ---- helpers ---- }

procedure TPaperProbe.GuideOn(ACanvas: TCanvas);
begin
  DrawGuideLine(ACanvas);
end;

function TPaperProbe.StyleNow: TTyStyleSet;
begin
  Result := CurrentStyle;
end;

procedure TPaperProbe.UseParentFont(AOn: Boolean);
begin
  ParentFont := AOn;
end;

function SamePx(const A, B: TBGRAPixel): Boolean;
begin
  Result := (A.red = B.red) and (A.green = B.green) and (A.blue = B.blue) and
    (A.alpha = B.alpha);
end;

function PxStr(const P: TBGRAPixel): string;
begin
  Result := Format('(%d,%d,%d,%d)', [P.red, P.green, P.blue, P.alpha]);
end;

function IsWhite(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red = 255) and (P.green = 255) and (P.blue = 255);
end;

function AllBelow(const P: TBGRAPixel; ALimit: Integer): Boolean;
begin
  Result := (P.red < ALimit) and (P.green < ALimit) and (P.blue < ALimit);
end;

function AllAbove(const P: TBGRAPixel; ALimit: Integer): Boolean;
begin
  Result := (P.red > ALimit) and (P.green > ALimit) and (P.blue > ALimit);
end;

function SameRgb(const P: TBGRAPixel; AColor: TColor): Boolean;
var
  c: TColor;
begin
  c := ColorToRGB(AColor);
  Result := (P.red = Red(c)) and (P.green = Green(c)) and (P.blue = Blue(c));
end;

{ The darkest (lowest sum) and the lightest pixel of ABmp inside AR. }
function Darkest(ABmp: TBGRABitmap; const AR: TRect): TBGRAPixel;
var
  x, y, best, s: Integer;
  p: TBGRAPixel;
begin
  Result := BGRAWhite;
  best := MaxInt;
  for y := Max(0, AR.Top) to Min(ABmp.Height, AR.Bottom) - 1 do
    for x := Max(0, AR.Left) to Min(ABmp.Width, AR.Right) - 1 do
    begin
      p := ABmp.GetPixel(x, y);
      s := p.red + p.green + p.blue;
      if s < best then
      begin
        best := s;
        Result := p;
      end;
    end;
end;

function Lightest(ABmp: TBGRABitmap; const AR: TRect): TBGRAPixel;
var
  x, y, best, s: Integer;
  p: TBGRAPixel;
begin
  Result := BGRABlack;
  best := -1;
  for y := Max(0, AR.Top) to Min(ABmp.Height, AR.Bottom) - 1 do
    for x := Max(0, AR.Left) to Min(ABmp.Width, AR.Right) - 1 do
    begin
      p := ABmp.GetPixel(x, y);
      s := p.red + p.green + p.blue;
      if s > best then
      begin
        best := s;
        Result := p;
      end;
    end;
end;

{ WCAG's contrast ratio of two colours (their alpha left out). }
function Contrast(const A, B: TBGRAPixel): Double;

  function Lin(V: Byte): Double;
  begin
    Result := V / 255;
    if Result <= 0.04045 then Result := Result / 12.92
    else Result := Power((Result + 0.055) / 1.055, 2.4);
  end;

  function Lum(const C: TBGRAPixel): Double;
  begin
    Result := 0.2126 * Lin(C.red) + 0.7152 * Lin(C.green) + 0.0722 * Lin(C.blue);
  end;

var
  la, lb: Double;
begin
  la := Lum(A);
  lb := Lum(B);
  if la < lb then Result := (lb + 0.05) / (la + 0.05)
  else Result := (la + 0.05) / (lb + 0.05);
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

{ ---- the suite ---- }

procedure TTyRichEditPaperTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FMore := TList.Create;
  FRich := NewProbe;
end;

procedure TTyRichEditPaperTest.TearDown;
var
  i: Integer;
begin
  for i := 0 to FMore.Count - 1 do TObject(FMore[i]).Free;
  FreeAndNil(FMore);
  FreeAndNil(FRich);
  FreeAndNil(FCtl);
end;

function TTyRichEditPaperTest.NewProbe: TPaperProbe;
begin
  Result := TPaperProbe.Create(nil);
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 400, 200);
  if FRich <> nil then FMore.Add(Result);
end;

procedure TTyRichEditPaperTest.LoadRtf(ARich: TPaperProbe; const S: string);
var
  st: TBytesStream;
begin
  st := TBytesStream.Create(BytesOf(S));
  try
    ARich.LoadFromStream(st);
  finally
    st.Free;
  end;
  ARich.FinishLoading;
  ARich.UpdateView;
end;

procedure TTyRichEditPaperTest.Dark;
begin
  TyRegisterBuiltinThemes;
  FCtl.ThemeName := 'default';
  FCtl.Mode := 'dark';
end;

function TTyRichEditPaperTest.Shot(ARich: TPaperProbe; AViaPaint: Boolean;
  ABack: TColor): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(ARich.Width, ARich.Height);
    bmp.Canvas.Brush.Color := ABack;
    bmp.Canvas.FillRect(0, 0, ARich.Width, ARich.Height);
    if AViaPaint then ARich.PaintPart(bmp.Canvas, Rect(0, 0, ARich.Width, ARich.Height), True)
    else ARich.RenderTo(bmp.Canvas, Rect(0, 0, ARich.Width, ARich.Height), 96);
    Result := TBGRABitmap.Create(bmp);
    Result.AlphaFill(255);
  finally
    bmp.Free;
  end;
end;

function TTyRichEditPaperTest.CaretPx(ARich: TPaperProbe): TBGRAPixel;
var
  bmp: TBitmap;
  r: TRect;
begin
  r := ARich.CaretClientRect;
  AssertTrue('a caret', (r.Right > r.Left) and (r.Bottom > r.Top));
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(ARich.Width, ARich.Height);
    bmp.Canvas.Brush.Color := $FF00FF;
    bmp.Canvas.FillRect(0, 0, ARich.Width, ARich.Height);
    ARich.CaretOn(bmp.Canvas);
    Result := ColorToBGRA(ColorToRGB(bmp.Canvas.Pixels[r.Left, (r.Top + r.Bottom) div 2]));
  finally
    bmp.Free;
  end;
end;

function TTyRichEditPaperTest.GuidePx(ARich: TPaperProbe): TBGRAPixel;
var
  bmp: TBitmap;
  tw: TRect;
begin
  tw := ARich.TextWindow;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(ARich.Width, ARich.Height);
    bmp.Canvas.Brush.Color := $FF00FF;
    bmp.Canvas.FillRect(0, 0, ARich.Width, ARich.Height);
    ARich.GuideOn(bmp.Canvas);
    Result := ColorToBGRA(ColorToRGB(bmp.Canvas.Pixels[ARich.GuideLine,
      (tw.Top + tw.Bottom) div 2]));
  finally
    bmp.Free;
  end;
end;

procedure TTyRichEditPaperTest.PaintAll;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(FRich.Width, FRich.Height);
    FRich.PaintPart(bmp.Canvas, Rect(0, 0, FRich.Width, FRich.Height), True);
  finally
    bmp.Free;
  end;
end;

function TTyRichEditPaperTest.SurfaceCount(const AColor: TBGRAPixel): Integer;
var
  x, y: Integer;
  p: PBGRAPixel;
begin
  Result := 0;
  for y := 0 to FRich.Height * FRich.Scale - 1 do
  begin
    p := FRich.Surf.ScanLine[y];
    for x := 0 to FRich.Width * FRich.Scale - 1 do
    begin
      if SamePx(p^, AColor) then Inc(Result);
      Inc(p);
    end;
  end;
end;

function TTyRichEditPaperTest.At(APos: Integer): TPoint;
var
  r: TRect;
begin
  r := FRich.PositionRect(APos);
  Result := Point(r.Left + 1, (r.Top + r.Bottom) div 2);
end;

{ 1. Nothing set, the default theme's dark mode: the document look - white paper (padding
  included), black automatic text, Word's link blue, the paper's selection. }
procedure TTyRichEditPaperTest.TestDefaultIsWhitePaperAndBlackInkUnderTheDarkMode;
var
  st: TTyRichPaintStyle;
  bg: TBGRABitmap;
  a, line: TRect;
  mid: Integer;
  p: TBGRAPixel;
begin
  Dark;
  AssertEquals('the theme says document', 'document',
    LowerCase(Trim(FCtl.Model.ResolveToken('--richedit-colors'))));
  AssertTrue('the theme has the paper''s selection',
    TyAlphaOf(FCtl.Model.ResolveColorToken('--paper-selection', 0)) > 0);
  LoadRtf(FRich, AutoDoc);
  AssertEquals('nothing set here', Ord(rcmDefault), Ord(FRich.ColorMode));
  AssertEquals('the document look', Ord(rcmDocument), Ord(FRich.ColorModeInForce));
  st := FRich.Style;
  AssertTrue('a ground', st.HasGround);
  AssertEquals('white paper', $FFFFFF, ColorToRGB(st.Ground));
  AssertTrue('black ink ' + PxStr(st.TextColor), SamePx(BGRA(0, 0, 0, 255), st.TextColor));
  AssertTrue('black table lines ' + PxStr(st.TableBorder),
    SamePx(BGRA(0, 0, 0, 255), st.TableBorder));
  AssertTrue('Word''s link blue ' + PxStr(st.LinkColor),
    SamePx(BGRA($05, $63, $C1, 255), st.LinkColor));
  AssertFalse('selected text keeps its ink', st.SelectionTextSet);
  AssertTrue('the paper''s selection ' + PxStr(st.SelectionBack), SamePx(
    TyColorToBGRA(FCtl.Model.ResolveColorToken('--paper-selection', 0)), st.SelectionBack));
  AssertEquals('the composition in its text''s colour', 0, st.CompositionLine.alpha);
  AssertTrue('the handles filled with the paper ' + PxStr(st.ObjectHandleFill),
    IsWhite(st.ObjectHandleFill));
  bg := Shot(FRich);
  try
    a := FRich.Area;
    mid := (a.Left + a.Right) div 2;
    p := bg.GetPixel(mid, a.Bottom - 3);
    AssertTrue('the text area away from the text is white ' + PxStr(p), IsWhite(p));
    // the top padding: inside the border, outside the text clip - drawn with the frame
    p := bg.GetPixel(mid, a.Top - 2);
    AssertTrue('the padding is white ' + PxStr(p), IsWhite(p));
    p := bg.GetPixel(mid, a.Top - 1);
    AssertTrue('the padding is white next to the text ' + PxStr(p), IsWhite(p));
    line := FRich.ParagraphRect(0);
    p := Darkest(bg, line);
    AssertTrue('the automatic text is black ' + PxStr(p), AllBelow(p, 40));
  finally
    bg.Free;
  end;
end;

{ 2. The caret and a column's guide line: the ink automatic text has on the ground - black on
  the white paper, light on a dark paper. }
procedure TTyRichEditPaperTest.TestCaretAndGuideTakeTheInkOfThePaper;
var
  p: TBGRAPixel;
begin
  Dark;
  LoadRtf(FRich, AutoDoc);
  FRich.ForceFocus := True;
  FRich.SelStart := 3;
  p := CaretPx(FRich);
  AssertTrue('the caret is black on the paper ' + PxStr(p), AllBelow(p, 40));
  FRich.GuideLine := 100;
  p := GuidePx(FRich);
  AssertTrue('the guide is black on the paper ' + PxStr(p), AllBelow(p, 40));
  FRich.PaperColor := $202020;
  p := CaretPx(FRich);
  AssertTrue('the caret is light on a dark paper ' + PxStr(p), AllAbove(p, 200));
  p := GuidePx(FRich);
  AssertTrue('the guide is light on a dark paper ' + PxStr(p), AllAbove(p, 200));
end;

{ 3. The theme look: the theme's colours, as before - no ground of its own, the Memo's text
  colour, the link label's link colour, the frame's ground under the text. }
procedure TTyRichEditPaperTest.TestThemeLookIsTheThemesColours;
var
  m: Integer;
  mode: string;
  st: TTyRichPaintStyle;
  want, link: TBGRAPixel;
  bg: TBGRABitmap;
  a: TRect;
  p, ground: TBGRAPixel;
begin
  TyRegisterBuiltinThemes;
  LoadRtf(FRich, AutoDoc);
  FRich.ColorMode := rcmTheme;
  AssertEquals('the theme look', Ord(rcmTheme), Ord(FRich.ColorModeInForce));
  for m := 0 to 1 do
  begin
    if m = 0 then
    begin
      mode := 'light';
      want := BGRA($1F, $29, $37, 255);
    end
    else
    begin
      mode := 'dark';
      want := BGRA($E5, $E7, $EB, 255);
    end;
    FCtl.ThemeName := 'default';
    FCtl.Mode := mode;
    st := FRich.Style;
    AssertFalse(mode + ': no ground of its own', st.HasGround);
    AssertTrue(mode + ': the Memo''s text colour ' + PxStr(st.TextColor),
      SamePx(want, st.TextColor));
    AssertTrue(mode + ': as the theme resolves it', SamePx(
      TyColorToBGRA(FCtl.Model.ResolveStyle('TyMemo', '', []).TextColor), st.TextColor));
    link := TyColorToBGRA(FCtl.Model.ResolveStyle('TyLinkLabelLink', '', []).TextColor);
    AssertTrue(mode + ': the theme''s link colour ' + PxStr(st.LinkColor),
      SamePx(link, st.LinkColor));
    ground := TyColorToBGRA(FRich.StyleNow.Background.Color);
    bg := Shot(FRich);
    try
      a := FRich.Area;
      p := bg.GetPixel((a.Left + a.Right) div 2, a.Bottom - 3);
      AssertTrue(mode + ': the frame''s ground under the text ' + PxStr(p) + ' ' +
        PxStr(ground), SameRgb(p, BGRAToColor(ground)));
      p := bg.GetPixel((a.Left + a.Right) div 2, a.Top - 2);
      AssertTrue(mode + ': the frame''s ground in the padding ' + PxStr(p),
        SameRgb(p, BGRAToColor(ground)));
    finally
      bg.Free;
    end;
  end;
end;

{ 4. One line in the controller's StyleOverride switches every control that says nothing; a
  control's own word wins. }
procedure TTyRichEditPaperTest.TestAControllerTokenSwitchesControlsThatSayNothing;
var
  other: TPaperProbe;
begin
  FCtl.StyleOverride := ':root { --richedit-colors: theme; }';
  AssertEquals('nothing said here', Ord(rcmDefault), Ord(FRich.ColorMode));
  AssertEquals('the controller''s word', Ord(rcmTheme), Ord(FRich.ColorModeInForce));
  AssertFalse('the theme''s look: no paper', FRich.Style.HasGround);
  AssertTrue('the Memo''s text colour ' + PxStr(FRich.Style.TextColor),
    SamePx(BGRA($1F, $29, $37, 255), FRich.Style.TextColor));
  other := NewProbe;
  other.ColorMode := rcmDocument;
  AssertEquals('its own word', Ord(rcmDocument), Ord(other.ColorModeInForce));
  AssertTrue('black ink ' + PxStr(other.Style.TextColor),
    SamePx(BGRA(0, 0, 0, 255), other.Style.TextColor));
  AssertTrue('on the paper', other.Style.HasGround);
end;

{ 5. ColorMode writes and reads --richedit-colors in the control's own StyleOverride; set to
  what it shows, nothing is rewritten. }
procedure TTyRichEditPaperTest.TestColorModeIsAViewOfItsToken;
var
  v: string;
begin
  FRich.ColorMode := rcmTheme;
  AssertTrue('theme written: ' + FRich.StyleOverride,
    TyOverrideDeclared(FRich.StyleOverride, '--richedit-colors', v));
  AssertEquals('theme', v);
  AssertEquals(Ord(rcmTheme), Ord(FRich.ColorMode));
  FRich.ColorMode := rcmDocument;
  AssertTrue('document written: ' + FRich.StyleOverride,
    TyOverrideDeclared(FRich.StyleOverride, '--richedit-colors', v));
  AssertEquals('document', v);
  AssertEquals(Ord(rcmDocument), Ord(FRich.ColorMode));
  FRich.ColorMode := rcmDefault;
  AssertFalse('nothing said: no declaration: ' + FRich.StyleOverride,
    TyOverrideDeclared(FRich.StyleOverride, '--richedit-colors', v));
  AssertEquals('', FRich.StyleOverride);
  FRich.StyleOverride := '--richedit-colors: theme';
  AssertEquals('written by hand, shown', Ord(rcmTheme), Ord(FRich.ColorMode));
  AssertEquals('and in force', Ord(rcmTheme), Ord(FRich.ColorModeInForce));
  FRich.StyleOverride := '--richedit-colors: Theme ';
  AssertEquals('read as the control reads it', Ord(rcmTheme), Ord(FRich.ColorMode));
  FRich.StyleOverride := '--richedit-colors: purple';
  AssertEquals('another word: nothing said', Ord(rcmDefault), Ord(FRich.ColorMode));
  AssertEquals('and the document look', Ord(rcmDocument), Ord(FRich.ColorModeInForce));
  FRich.StyleOverride := '--richedit-colors:theme  ;';
  FRich.ColorMode := rcmTheme;
  AssertEquals('set to what it shows: byte for byte', '--richedit-colors:theme  ;',
    FRich.StyleOverride);
end;

{ 6. PaperColor writes and reads --paper in the control's own StyleOverride. }
procedure TTyRichEditPaperTest.TestPaperColorIsAViewOfItsToken;
var
  v: string;
  w: TColor;
begin
  AssertEquals('not set', clDefault, FRich.PaperColor);
  FRich.PaperColor := RGBToColor($C7, $ED, $CC);
  AssertTrue('written: ' + FRich.StyleOverride,
    TyOverrideDeclared(FRich.StyleOverride, '--paper', v));
  AssertEquals('#C7EDCC', v);
  AssertEquals('read back', RGBToColor($C7, $ED, $CC), FRich.PaperColor);
  FRich.PaperColor := clDefault;
  AssertFalse('clDefault takes it out: ' + FRich.StyleOverride,
    TyOverrideDeclared(FRich.StyleOverride, '--paper', v));
  AssertEquals(clDefault, FRich.PaperColor);
  FRich.PaperColor := RGBToColor($C7, $ED, $CC);
  FRich.PaperColor := clNone;
  AssertFalse('clNone takes it out: ' + FRich.StyleOverride,
    TyOverrideDeclared(FRich.StyleOverride, '--paper', v));
  AssertEquals(clDefault, FRich.PaperColor);
  FRich.PaperColor := clWindow;
  w := ColorToRGB(clWindow);
  AssertTrue('a system colour: ' + FRich.StyleOverride,
    TyOverrideDeclared(FRich.StyleOverride, '--paper', v));
  AssertEquals('as its RGB at that moment',
    Format('#%.2X%.2X%.2X', [Red(w), Green(w), Blue(w)]), v);
  AssertEquals(w, FRich.PaperColor);
  FRich.StyleOverride := '--paper:#c7edcc ;';
  FRich.PaperColor := RGBToColor($C7, $ED, $CC);
  AssertEquals('set to what it shows: byte for byte', '--paper:#c7edcc ;', FRich.StyleOverride);
  FRich.StyleOverride := '--paper: transparent';
  AssertEquals('a transparent paper is none', clDefault, FRich.PaperColor);
end;

{ 7. The form file holds StyleOverride and neither property. }
procedure TTyRichEditPaperTest.TestTheFormFileHoldsOnlyStyleOverride;
var
  s: string;
  other: TPaperProbe;
  ms: TMemoryStream;
begin
  FRich.ColorMode := rcmTheme;
  FRich.PaperColor := RGBToColor($C7, $ED, $CC);
  s := StreamText(FRich);
  AssertTrue('StyleOverride: ' + s, Pos('StyleOverride', s) > 0);
  AssertEquals('no ColorMode: ' + s, 0, Pos('ColorMode', s));
  AssertEquals('no PaperColor: ' + s, 0, Pos('PaperColor', s));
  other := NewProbe;
  ms := TMemoryStream.Create;
  try
    ms.WriteComponent(FRich);
    ms.Position := 0;
    ms.ReadComponent(other);
  finally
    ms.Free;
  end;
  AssertEquals('ColorMode read back', Ord(rcmTheme), Ord(other.ColorMode));
  AssertEquals('PaperColor read back', RGBToColor($C7, $ED, $CC), other.PaperColor);
end;

{ 8. The paper's tint is the view's: a file saved has no page colour, and one read back none. }
procedure TTyRichEditPaperTest.TestPaperColorIsNeverSaved;
var
  ms: TMemoryStream;
  s: RawByteString;
  other: TPaperProbe;
begin
  LoadRtf(FRich, AutoDoc);
  FRich.PaperColor := RGBToColor($C7, $ED, $CC);
  AssertEquals('the paper is tinted', Mint, ColorToRGB(FRich.Style.Ground));
  AssertEquals('the document has no page colour', clNone, FRich.DocumentColor);
  ms := TMemoryStream.Create;
  try
    FRich.SaveToStream(ms, rfRtf);
    SetLength(s, ms.Size);
    if ms.Size > 0 then Move(ms.Memory^, s[1], ms.Size);
    AssertTrue('some RTF', Pos('{\rtf1', s) = 1);
    AssertEquals('no \background', 0, Pos('\background', s));
    other := NewProbe;
    ms.Position := 0;
    other.LoadFromStream(ms);
    other.FinishLoading;
  finally
    ms.Free;
  end;
  AssertEquals('read back: no page colour', clNone, other.DocumentColor);
end;

{ 9. A document's own page colour wins over PaperColor; on a dark one automatic text and the
  caret turn light. }
procedure TTyRichEditPaperTest.TestAPageColorWinsAndDarkGroundsTurnTheInkLight;
var
  st: TTyRichPaintStyle;
  bg: TBGRABitmap;
  a: TRect;
  p: TBGRAPixel;
begin
  LoadRtf(FRich, AutoDoc);
  FRich.DocumentColor := $303030;
  FRich.PaperColor := Mint;
  st := FRich.Style;
  AssertTrue('a ground', st.HasGround);
  AssertEquals('the page colour wins', $303030, ColorToRGB(st.Ground));
  bg := Shot(FRich);
  try
    a := FRich.Area;
    p := bg.GetPixel((a.Left + a.Right) div 2, a.Bottom - 3);
    AssertTrue('the page colour under the text ' + PxStr(p), SameRgb(p, $303030));
    p := Lightest(bg, FRich.ParagraphRect(0));
    AssertTrue('automatic text is light on it ' + PxStr(p), AllAbove(p, 200));
  finally
    bg.Free;
  end;
  FRich.ForceFocus := True;
  FRich.SelStart := 3;
  p := CaretPx(FRich);
  AssertTrue('the caret is light on it ' + PxStr(p), AllAbove(p, 200));
end;

{ 10. PaperColor in the theme look: under the text as a page colour would be. The theme layer's
  --paper is the document look's only. }
procedure TTyRichEditPaperTest.TestPaperColorInTheThemeLook;
var
  st: TTyRichPaintStyle;
  other: TPaperProbe;
begin
  FRich.ColorMode := rcmTheme;
  FRich.PaperColor := Mint;
  st := FRich.Style;
  AssertTrue('a ground', st.HasGround);
  AssertEquals('the paper''s tint', Mint, ColorToRGB(st.Ground));
  FRich.PaperColor := clDefault;
  FCtl.StyleOverride := ':root { --paper: #C7EDCC; }';
  AssertFalse('the theme look: the theme''s --paper is not its', FRich.Style.HasGround);
  other := NewProbe;
  AssertEquals('the document look', Ord(rcmDocument), Ord(other.ColorModeInForce));
  st := other.Style;
  AssertTrue('a ground', st.HasGround);
  AssertEquals('the theme''s paper', Mint, ColorToRGB(st.Ground));
end;

{ 11. RenderTo under the dark mode: white paper, black text. }
procedure TTyRichEditPaperTest.TestRenderToDrawsThePaperUnderTheDarkMode;
var
  bg: TBGRABitmap;
  a: TRect;
  p: TBGRAPixel;
begin
  Dark;
  LoadRtf(FRich, AutoDoc);
  bg := Shot(FRich);
  try
    a := FRich.Area;
    p := bg.GetPixel(a.Right - 3, a.Bottom - 3);
    AssertTrue('a ground pixel is white ' + PxStr(p), IsWhite(p));
    p := Darkest(bg, FRich.ParagraphRect(1));
    AssertTrue('the text is black ' + PxStr(p), AllBelow(p, 40));
  finally
    bg.Free;
  end;
end;

{ 12. A skin's paper tokens reach the control. }
procedure TTyRichEditPaperTest.TestASkinsPaperReachesTheControl;
var
  st: TTyRichPaintStyle;
begin
  FCtl.LoadThemeCssAdditive(':root { --paper: #F5E9D3; --paper-ink: #2B2118; }');
  st := FRich.Style;
  AssertTrue('a ground', st.HasGround);
  AssertEquals('the skin''s paper', $D3E9F5, ColorToRGB(st.Ground));
  AssertTrue('the skin''s ink ' + PxStr(st.TextColor),
    SamePx(BGRA($2B, $21, $18, 255), st.TextColor));
end;

{ 13. Every built-in skin, both modes: automatic text stands out from the paper; a switch of
  the theme or the mode repaints the paper (white still) and the frame: what a paint as the
  window's shows of the border and the padding is what a full paint draws - in the default
  theme, whose border differs between its modes, the frame is drawn again at the switch. }
procedure TTyRichEditPaperTest.TestEveryBuiltinSkinKeepsTheInkReadable;
var
  names, modes: TStringArray;
  i, m, k, j: Integer;
  mode, who: string;
  st: TTyRichPaintStyle;
  ground: TBGRAPixel;
  ratio: Double;
  bg, fresh: TBGRABitmap;
  a: TRect;
  p, lightBorder: TBGRAPixel;
  has: Boolean;
  probes: array[0..2] of TPoint;
begin
  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  AssertTrue('the built-in themes', Length(names) >= 17);
  LoadRtf(FRich, AutoDoc);
  a := FRich.Area;
  // the top border, the left border, the top padding: what the frame draws
  probes[0] := Point(FRich.Width div 2, 0);
  probes[1] := Point(0, FRich.Height div 2);
  probes[2] := Point(FRich.Width div 2, a.Top - 2);
  lightBorder := BGRAPixelTransparent;
  for i := 0 to High(names) do
  begin
    FCtl.ThemeName := names[i];
    modes := FCtl.Model.ModeNames;
    for m := 0 to 1 do
    begin
      if m = 0 then mode := 'light' else mode := 'dark';
      has := Length(modes) = 0;
      for k := 0 to High(modes) do
        if SameText(modes[k], mode) then has := True;
      if (Length(modes) = 0) and (m = 1) then has := False;
      if not has then Continue;
      FCtl.Mode := mode;
      who := names[i] + '/' + mode;
      st := FRich.Style;
      AssertTrue(who + ': the paper', st.HasGround);
      ground := ColorToBGRA(ColorToRGB(st.Ground));
      ratio := Contrast(TyRichAutoInk(st), ground);
      AssertTrue(Format('%s: the ink %s on the paper %s: %.2f', [who,
        PxStr(TyRichAutoInk(st)), PxStr(ground), ratio]), ratio >= 4.5);
      // a paint as the window's: the kept frame is not the last mode's
      FRich.ResetCounts;
      bg := Shot(FRich, True);
      // (RenderTo draws everything now: the frame as it is in this theme and mode)
      fresh := Shot(FRich);
      try
        p := bg.GetPixel(a.Right - 3, a.Bottom - 3);
        AssertTrue(who + ': the paper after the switch ' + PxStr(p), SameRgb(p, st.Ground));
        for j := 0 to High(probes) do
          AssertTrue(Format('%s: the frame at (%d,%d) is this mode''s: %s, a full paint %s',
            [who, probes[j].X, probes[j].Y, PxStr(bg.GetPixel(probes[j].X, probes[j].Y)),
            PxStr(fresh.GetPixel(probes[j].X, probes[j].Y))]),
            SamePx(bg.GetPixel(probes[j].X, probes[j].Y),
            fresh.GetPixel(probes[j].X, probes[j].Y)));
        if names[i] = 'default' then
          if m = 0 then
            lightBorder := bg.GetPixel(probes[0].X, probes[0].Y)
          else
          begin
            AssertFalse(who + ': the dark border differs from the light one ' +
              PxStr(lightBorder), SamePx(lightBorder, bg.GetPixel(probes[0].X, probes[0].Y)));
            AssertTrue(who + ': the frame drawn again at the switch', FRich.FramePaints > 0);
          end;
      finally
        fresh.Free;
        bg.Free;
      end;
    end;
  end;
end;

{ 14. Disabled: the theme's opacity fades the paper with the frame - no full-strength white
  over the dark parent. }
procedure TTyRichEditPaperTest.TestADisabledControlFadesItsPaper;
const
  Back = $202020;
var
  bg: TBGRABitmap;
  a: TRect;
  p: TBGRAPixel;
  k: Integer;
begin
  Dark;
  LoadRtf(FRich, AutoDoc);
  FRich.Enabled := False;
  AssertTrue('the theme fades a disabled control', tpOpacity in FRich.StyleNow.Present);
  a := FRich.Area;
  for k := 0 to 1 do
  begin
    bg := Shot(FRich, k = 1, Back);
    try
      p := bg.GetPixel((a.Left + a.Right) div 2, a.Bottom - 3);
      AssertTrue(Format('path %d: the paper is faded %s', [k, PxStr(p)]),
        not IsWhite(p) and AllAbove(p, $40) and AllBelow(p, 250));
      p := bg.GetPixel((a.Left + a.Right) div 2, a.Top - 2);
      AssertTrue(Format('path %d: the padding too %s', [k, PxStr(p)]),
        not IsWhite(p) and AllAbove(p, $40) and AllBelow(p, 250));
    finally
      bg.Free;
    end;
  end;
end;

{ 15. A change of the look or of the paper is drawn at the next paint: the kept frame is not
  reused. }
procedure TTyRichEditPaperTest.TestChangingTheLookRepaints;
var
  bg: TBGRABitmap;
  a: TRect;
  p0, p1, p2, q0, q1: TBGRAPixel;
begin
  Dark;
  LoadRtf(FRich, AutoDoc);
  a := FRich.Area;
  bg := Shot(FRich, True);
  try
    p0 := bg.GetPixel(a.Right - 3, a.Bottom - 3);
    q0 := bg.GetPixel((a.Left + a.Right) div 2, a.Top - 2);
  finally
    bg.Free;
  end;
  AssertTrue('white paper ' + PxStr(p0), IsWhite(p0));
  FRich.ColorMode := rcmTheme;
  bg := Shot(FRich, True);
  try
    p1 := bg.GetPixel(a.Right - 3, a.Bottom - 3);
    q1 := bg.GetPixel((a.Left + a.Right) div 2, a.Top - 2);
  finally
    bg.Free;
  end;
  AssertTrue('the theme''s ground now ' + PxStr(p1),
    SameRgb(p1, TyColorToLCL(FRich.StyleNow.Background.Color)));
  AssertFalse('the padding changed too ' + PxStr(q1), SamePx(q0, q1));
  FRich.PaperColor := Mint;
  bg := Shot(FRich, True);
  try
    p2 := bg.GetPixel(a.Right - 3, a.Bottom - 3);
  finally
    bg.Free;
  end;
  AssertTrue('the paper''s tint now ' + PxStr(p2), SameRgb(p2, Mint));
  FRich.ColorMode := rcmDefault;
  FRich.PaperColor := clDefault;
  bg := Shot(FRich, True);
  try
    p2 := bg.GetPixel(a.Right - 3, a.Bottom - 3);
  finally
    bg.Free;
  end;
  AssertTrue('white again ' + PxStr(p2), IsWhite(p2));
end;

{ 16. The control's own Font colour (DefAttributes.Color) is the automatic colour on the paper
  as on the theme's ground; clWindowText is Delphi's automatic: the paper's ink. }
procedure TTyRichEditPaperTest.TestTheControlsFontColourIsTheInkOnThePaper;
var
  top, mid: TPanel;
begin
  Dark;
  // an ink of the paper's that no system colour is
  FRich.StyleOverride := '--paper-ink: #203040;';
  AssertTrue('the paper''s ink ' + PxStr(FRich.Style.TextColor),
    SamePx(BGRA($20, $30, $40, 255), FRich.Style.TextColor));
  FRich.Font.Color := clRed;
  AssertEquals('the document look', Ord(rcmDocument), Ord(FRich.ColorModeInForce));
  AssertTrue('the Font''s colour ' + PxStr(FRich.Style.TextColor),
    SamePx(BGRA(255, 0, 0, 255), FRich.Style.TextColor));
  FRich.DefAttributes.Color := clBlue;
  AssertTrue('DefAttributes.Color ' + PxStr(FRich.Style.TextColor),
    SamePx(BGRA(0, 0, 255, 255), FRich.Style.TextColor));
  FRich.Font.Color := clWindowText;
  AssertTrue('clWindowText: the paper''s ink ' + PxStr(FRich.Style.TextColor),
    SamePx(BGRA($20, $30, $40, 255), FRich.Style.TextColor));
  FRich.Font.Color := clDefault;
  AssertTrue('clDefault: the paper''s ink ' + PxStr(FRich.Style.TextColor),
    SamePx(BGRA($20, $30, $40, 255), FRich.Style.TextColor));
  { Whether the font's colour counts is the package's rule (#112), as in the theme look: set
    below the form - on the control or on a container it inherits from. }
  top := TPanel.Create(nil);
  mid := TPanel.Create(nil);
  try
    mid.Parent := top;
    FRich.Parent := mid;
    // a ParentFont rich edit inside a panel whose colour was set: the panel's colour
    FRich.UseParentFont(True);
    mid.Font.Color := clRed;
    AssertEquals('(the panel''s font, inherited)', clRed, FRich.Font.Color);
    AssertTrue('inside a coloured panel: its colour ' + PxStr(FRich.Style.TextColor),
      SamePx(BGRA(255, 0, 0, 255), FRich.Style.TextColor));
    AssertEquals('what DefAttributes reads is shown', clRed, FRich.DefAttributes.Color);
    FRich.ColorMode := rcmTheme;
    AssertTrue('the theme look takes it too ' + PxStr(FRich.Style.TextColor),
      SamePx(BGRA(255, 0, 0, 255), FRich.Style.TextColor));
    FRich.ColorMode := rcmDefault;
    // a colour of its own equal to the form's: the form's - the paper's ink
    top.Font.Color := clBlue;
    mid.Font.Color := clBlue;
    AssertEquals('(the form''s colour down to the panel)', clBlue, mid.Font.Color);
    FRich.UseParentFont(False);
    FRich.Font.Color := clBlue;
    AssertTrue('a colour equal to the form''s: the paper''s ink ' + PxStr(FRich.Style.TextColor),
      SamePx(BGRA($20, $30, $40, 255), FRich.Style.TextColor));
    FRich.ColorMode := rcmTheme;
    AssertFalse('the theme look leaves it to the theme too ' + PxStr(FRich.Style.TextColor),
      SamePx(BGRA(0, 0, 255, 255), FRich.Style.TextColor));
  finally
    FRich.Parent := nil;
    mid.Free;
    top.Free;
  end;
end;

{ A transparent --paper is no paper, wherever it is written: the control's own is passed over
  for the theme's paper; the theme's, for white. }
procedure TTyRichEditPaperTest.TestATransparentPaperIsNoPaper;
var
  bg: TBGRABitmap;
  a: TRect;
  p: TBGRAPixel;
begin
  Dark;
  LoadRtf(FRich, AutoDoc);
  FRich.StyleOverride := '--paper: transparent;';
  AssertEquals('PaperColor: not set', clDefault, FRich.PaperColor);
  AssertEquals('the paper is white', $FFFFFF, ColorToRGB(FRich.Style.Ground));
  bg := Shot(FRich);
  try
    a := FRich.Area;
    p := bg.GetPixel((a.Left + a.Right) div 2, a.Bottom - 3);
    AssertTrue('drawn white ' + PxStr(p), IsWhite(p));
    p := bg.GetPixel((a.Left + a.Right) div 2, a.Top - 2);
    AssertTrue('the padding too ' + PxStr(p), IsWhite(p));
  finally
    bg.Free;
  end;
  FCtl.StyleOverride := ':root { --paper: #C7EDCC; }';
  AssertEquals('the theme''s paper under a transparent one of its own', Mint,
    ColorToRGB(FRich.Style.Ground));
  FRich.StyleOverride := '';
  FCtl.StyleOverride := ':root { --paper: transparent; }';
  AssertEquals('a transparent paper in the theme: white', $FFFFFF,
    ColorToRGB(FRich.Style.Ground));
end;

{ The control's own --richedit-colors decides only with a word it knows; another word is
  nothing said here: the theme layer's token decides. }
procedure TTyRichEditPaperTest.TestAnUnknownOwnWordLeavesTheLookToTheTheme;
begin
  FRich.StyleOverride := '--richedit-colors: purple;';
  FCtl.StyleOverride := ':root { --richedit-colors: theme; }';
  AssertEquals('nothing said here', Ord(rcmDefault), Ord(FRich.ColorMode));
  AssertEquals('the controller''s word', Ord(rcmTheme), Ord(FRich.ColorModeInForce));
  AssertFalse('the theme look: no paper', FRich.Style.HasGround);
  FCtl.StyleOverride := '';
  AssertEquals('no layer says: the document look', Ord(rcmDocument),
    Ord(FRich.ColorModeInForce));
end;

{ On the paper as in the theme look (the control suite's TestAClickAndABlinkDrawNoText): a click
  that only places the caret and the caret's blink draw no block and no frame. }
procedure TTyRichEditPaperTest.TestAClickAndABlinkDrawNoTextOnThePaper;
var
  p: TPoint;
  px: TBGRAPixel;
begin
  Dark;
  LoadRtf(FRich, AutoDoc);
  AssertEquals('the document look', Ord(rcmDocument), Ord(FRich.ColorModeInForce));
  FRich.ForceFocus := True;
  PaintAll;
  FRich.ResetCounts;
  p := At(5);
  FRich.PressAt(p.X, p.Y);
  FRich.ReleaseAt(p.X, p.Y);
  AssertEquals('the caret placed', Int64(5), FRich.CaretIndex);
  PaintAll;
  AssertEquals('the click drew no block', 0, FRich.BlockPaints);
  AssertEquals('nor the frame', 0, FRich.FramePaints);
  px := CaretPx(FRich);
  AssertTrue('the caret in the paper''s ink ' + PxStr(px), AllBelow(px, 40));
  FRich.ResetCounts;
  FRich.Blink;
  PaintAll;
  FRich.Blink;
  PaintAll;
  AssertEquals('the blinks drew no block', 0, FRich.BlockPaints);
  AssertEquals('nor the frame', 0, FRich.FramePaints);
end;

{ On the paper as in the theme look (the control suite's TestTheSelectionIsPainted): the blocks
  paint the selection on the kept surface, in --paper-selection. }
procedure TTyRichEditPaperTest.TestTheSelectionIsPaintedOnThePaper;
var
  sel: TBGRAPixel;
  part: Integer;
begin
  Dark;
  // a solid colour of its own: the theme's is translucent (blended with the paper)
  FRich.StyleOverride := '--paper-selection: #FF0000;';
  LoadRtf(FRich, AutoDoc);
  AssertEquals('the document look', Ord(rcmDocument), Ord(FRich.ColorModeInForce));
  sel := FRich.Style.SelectionBack;
  AssertTrue('the paper''s selection ' + PxStr(sel), SamePx(BGRA(255, 0, 0, 255), sel));
  PaintAll;
  AssertEquals('nothing selected', 0, SurfaceCount(sel));
  FRich.SelStart := 4;
  FRich.SelLength := 3;
  PaintAll;
  part := SurfaceCount(sel);
  AssertTrue('a part selected', part > 0);
  FRich.SelectAll;
  PaintAll;
  AssertTrue('all selected: more', SurfaceCount(sel) > part);
  FRich.CollapseSelection;
  PaintAll;
  AssertEquals('none again', 0, SurfaceCount(sel));
end;

initialization
  RegisterTest(TTyRichEditPaperTest);

end.
