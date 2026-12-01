unit test.toolbar.arrowwidth;
{$mode objfpc}{$H+}

{ #299: the arrow part of a split tool button (tbsDropDown, tbsButtonDrop).

  It was '--drop-arrow-width', the 18 px every drop arrow of the library reserves, and it lay
  INSIDE the button's right padding, so from the button's edge the arrow part was 18 + 6 = 24
  of a 44 px icon button against 20 for the button itself: the arrow looked like half the
  control and took nearly half the clicks. The rule now: the arrow part is the trailing W px
  measured from the button's EDGE (the trailing padding is inside W), W = the bar's
  DropDownWidth when > 0, else '--toolbar-drop-arrow-width', 14 by default. The main part is
  everything else and keeps the padding on both its sides, so an icon is centred in it. One
  routine (SplitParts) decides, mirrored right to left; the paint, the hit test and the
  preferred width read it. }

interface

uses
  Classes, SysUtils, Types, Math, Controls, Forms, Graphics, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Button, tyControls.ImageCollection,
  tyControls.DropButtons, tyControls.GlyphButtons, tyControls.ToolBar;

type
  TToolArrowWidthTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FBar: TTyToolBar;
    FIcons: TTyVirtualImageList;
    function MakeButton(AOnBar: Boolean): TTyToolButton;
    { An icon-only split button off the bar in the pixel theme, at APPI, 44 x 24 logical. }
    function MakeIconButton(APPI: Integer; ARightToLeft: Boolean): TTyToolButton;
    { The first x, counted from the left, that PointInArrow answers True for (-1: none). }
    function ArrowStart(AButton: TTyToolButton): Integer;
    { The last x that PointInArrow answers True for (-1: none). }
    function ArrowEnd(AButton: TTyToolButton): Integer;
    function Shot(AButton: TTyToolButton): TBGRABitmap;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheArrowIsFourteenPixelsFromTheEdgeByDefault;
    procedure TestTheButtonKeepsMoreThanTwiceTheArrow;
    procedure TestTheTokenSetsIt;
    procedure TestOneButtonsStyleOverrideSetsIt;
    procedure TestTheBarsDropDownWidthStillPinsIt;
    procedure TestTheLibrarysDropArrowWidthNoLongerMovesIt;
    procedure TestAButtonOffABarHasTheSameZone;
    procedure TestThePaddingIsInsideTheArrowPartNotAddedToIt;
    procedure TestRightToLeftTheArrowIsTheLeadingPart;
    procedure TestTheIconIsCentredInTheMainPart;
    procedure TestTheDividerIsTheFirstPixelPointInArrowAnswers;
    procedure TestTheChevronIsCentredInTheArrowPartInsideTheBorder;
    procedure TestThePreferredWidthIsPaddingContentPaddingAndTheArrowPart;
  end;

implementation

const
  BtnW = 44;
  BtnH = 24;
  { The pixel theme: a white face, blue text (the chevron, at full ink), a red border colour
    (the divider's ink), symmetric padding. The icon is green (GlyphColor). }
  CPixelTheme =
    ':root { --glyph-chevron-alpha: 255; --tool-rule-alpha: 255; }'
    + ' TyButton { background: #FFFFFF; color: #0000FF; border-color: #FF0000;'
    + ' border-width: 0; border-radius: 0; padding: 3px 4px; font-size: 12px; opacity: 1; }';

type
  TButtonCrack = class(TTyCustomButton);

procedure TToolArrowWidthTest.SetUp;
var
  m: TBGRABitmap;
  pics: TTyImageCollection;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 200);
  FCtl := TTyStyleController.Create(FForm);
  FBar := TTyToolBar.Create(FForm);
  FBar.Parent := FForm;
  FBar.Controller := FCtl;
  FBar.Align := alNone;
  FBar.SetBounds(0, 0, 300, 30);
  pics := TTyImageCollection.Create(FForm);
  { A solid square: its ink box is its slot. In the glyph's green itself: #308, an image of the
    list keeps its own colours. }
  m := TBGRABitmap.Create(64, 64, BGRA(0, 200, 0, 255));
  try
    pics.AddBitmap('sq', m);
  finally
    m.Free;
  end;
  FIcons := TTyVirtualImageList.Create(FForm);
  FIcons.Collection := pics;
  FIcons.Names.Text := 'sq';
end;

procedure TToolArrowWidthTest.TearDown;
begin
  FreeAndNil(FForm);
end;

function TToolArrowWidthTest.MakeButton(AOnBar: Boolean): TTyToolButton;
begin
  Result := TTyToolButton.Create(FForm);
  if AOnBar then Result.Parent := FBar else Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;      { logical px = device px }
  Result.Style := tbsDropDown;
  Result.SetBounds(4, 40, BtnW, BtnH);
end;

function TToolArrowWidthTest.MakeIconButton(APPI: Integer; ARightToLeft: Boolean): TTyToolButton;
begin
  FCtl.LoadThemeCss(CPixelTheme);
  Result := TTyToolButton.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := APPI;
  Result.Style := tbsDropDown;
  Result.Images := FIcons;
  Result.ImageName := 'sq';
  Result.GlyphColor := TyRGB(0, 200, 0);
  Result.GlyphSize := 16;
  Result.ShowCaption := False;
  if ARightToLeft then Result.BiDiMode := bdRightToLeft;
  Result.SetBounds(4, 40, MulDiv(BtnW, APPI, 96), MulDiv(BtnH, APPI, 96));
end;

function TToolArrowWidthTest.ArrowStart(AButton: TTyToolButton): Integer;
var
  x: Integer;
begin
  Result := -1;
  for x := 0 to AButton.Width - 1 do
    if AButton.PointInArrow(x, AButton.Height div 2) then Exit(x);
end;

function TToolArrowWidthTest.ArrowEnd(AButton: TTyToolButton): Integer;
var
  x: Integer;
begin
  Result := -1;
  for x := AButton.Width - 1 downto 0 do
    if AButton.PointInArrow(x, AButton.Height div 2) then Exit(x);
end;

function TToolArrowWidthTest.Shot(AButton: TTyToolButton): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AButton.Width, AButton.Height);
    bmp.Canvas.Brush.Color := clFuchsia;
    bmp.Canvas.FillRect(0, 0, AButton.Width, AButton.Height);
    TButtonCrack(AButton).RenderTo(bmp.Canvas, Rect(0, 0, AButton.Width, AButton.Height),
      AButton.Font.PixelsPerInch);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

{ The horizontal span [ALeft, ARight) of every pixel APred accepts; False when there is none. }
type
  TPixelPred = function(const P: TBGRAPixel): Boolean;

function InkSpanX(AImg: TBGRABitmap; APred: TPixelPred; out ALeft, ARight: Integer): Boolean;
var
  x, y: Integer;
begin
  ALeft := MaxInt;
  ARight := -1;
  for y := 0 to AImg.Height - 1 do
    for x := 0 to AImg.Width - 1 do
      if APred(AImg.GetPixel(x, y)) then
      begin
        if x < ALeft then ALeft := x;
        if x + 1 > ARight then ARight := x + 1;
      end;
  Result := ARight > 0;
end;

function IsIcon(const P: TBGRAPixel): Boolean;
begin
  Result := (P.green > 120) and (P.red < 100) and (P.blue < 100);
end;

function IsChevron(const P: TBGRAPixel): Boolean;
begin
  Result := (P.blue > 200) and (P.red < 160) and (P.green < 160);
end;

function IsRule(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 200) and (P.green < 80) and (P.blue < 80);
end;

{ ---- the width ---- }

{ Red when a tool button's arrow part goes back to '--drop-arrow-width' (18), to the old 12, or
  is measured from inside the padding again. }
procedure TToolArrowWidthTest.TestTheArrowIsFourteenPixelsFromTheEdgeByDefault;
var
  b: TTyToolButton;
begin
  b := MakeButton(True);
  AssertEquals('the default is the constant', 14, TyDefaultToolDropArrowWidth);
  AssertEquals('the part starts fourteen pixels from the far edge', b.Width - 14, ArrowStart(b));
  AssertTrue('the far edge is in it', b.PointInArrow(b.Width - 1, b.Height div 2));
end;

{ Red when the arrow part is wide enough to look like half of an icon-only button again: on a
  default 44 px icon-only button the main part is more than twice the arrow part. }
procedure TToolArrowWidthTest.TestTheButtonKeepsMoreThanTwiceTheArrow;
var
  b: TTyToolButton;
  zone: Integer;
begin
  b := MakeIconButton(96, False);
  b.Controller := nil;   // the library's default theme: its padding and its token
  zone := b.Width - ArrowStart(b);
  AssertEquals('a 44 px button', BtnW, b.Width);
  AssertTrue(Format('main part %d, arrow part %d', [b.Width - zone, zone]),
    (b.Width - zone) > 2 * zone);
end;

{ Red when the theme's '--toolbar-drop-arrow-width' is not read. }
procedure TToolArrowWidthTest.TestTheTokenSetsIt;
var
  b: TTyToolButton;
begin
  FCtl.LoadThemeCss(':root { --toolbar-drop-arrow-width: 20px; }');
  b := MakeButton(True);
  AssertEquals(b.Width - 20, ArrowStart(b));
end;

{ Red when the token is read from the controller only (Metric) and not through StyleMetric. }
procedure TToolArrowWidthTest.TestOneButtonsStyleOverrideSetsIt;
var
  a, b: TTyToolButton;
begin
  a := MakeButton(True);
  b := MakeButton(True);
  b.StyleOverride := '--toolbar-drop-arrow-width: 16px;';
  AssertEquals('the button that said so', b.Width - 16, ArrowStart(b));
  AssertEquals('its neighbour keeps the default', a.Width - 14, ArrowStart(a));
end;

{ Red when the bar's DropDownWidth no longer outranks the token, or is not measured from the
  button's edge. }
procedure TToolArrowWidthTest.TestTheBarsDropDownWidthStillPinsIt;
var
  b: TTyToolButton;
begin
  FCtl.LoadThemeCss(':root { --toolbar-drop-arrow-width: 20px; }'
    + ' TyButton { padding: 3px 5px; }');
  b := MakeButton(True);
  FBar.DropDownWidth := 15;
  AssertEquals('pinned, from the edge', b.Width - 15, ArrowStart(b));
  FBar.DropDownWidth := 0;
  AssertEquals('and back to the token', b.Width - 20, ArrowStart(b));
end;

{ Red when a tool button still follows the metric of menu buttons and combo boxes. }
procedure TToolArrowWidthTest.TestTheLibrarysDropArrowWidthNoLongerMovesIt;
var
  b: TTyToolButton;
begin
  FCtl.LoadThemeCss(':root { --drop-arrow-width: 40px; }');
  b := MakeButton(True);
  AssertEquals('a tool button keeps its own', b.Width - 14, ArrowStart(b));
  AssertEquals('the other metric is what it was', 18, TyDefaultDropArrowWidth);
end;

{ Red when the default is only applied to buttons that sit on a tool bar. }
procedure TToolArrowWidthTest.TestAButtonOffABarHasTheSameZone;
var
  b: TTyToolButton;
begin
  b := MakeButton(False);
  AssertEquals(b.Width - 14, ArrowStart(b));
end;

{ Red when the arrow part is placed inside the trailing padding again (it then starts a
  padding further in) or the padding is added to it. }
procedure TToolArrowWidthTest.TestThePaddingIsInsideTheArrowPartNotAddedToIt;
var
  b: TTyToolButton;
begin
  FCtl.LoadThemeCss('TyButton { padding: 3px 9px; }');
  b := MakeButton(False);
  AssertEquals('fourteen from the edge whatever the padding', b.Width - 14, ArrowStart(b));
  AssertEquals('to the edge', b.Width - 1, ArrowEnd(b));
end;

{ Red when the arrow part stays on the right of a right-to-left button (paint and hit test
  read one mirrored routine). }
procedure TToolArrowWidthTest.TestRightToLeftTheArrowIsTheLeadingPart;
var
  b: TTyToolButton;
begin
  b := MakeButton(False);
  b.BiDiMode := bdRightToLeft;
  AssertEquals('it starts at the leading edge', 0, ArrowStart(b));
  AssertEquals('and is fourteen wide', 13, ArrowEnd(b));
  AssertFalse('the trailing end is the main part', b.PointInArrow(b.Width - 1, b.Height div 2));
end;

{ ---- the picture ---- }

{ Red when the icon is centred on the content box less the arrow (the old rule) instead of on
  the main part, at 96 and 144 dpi, left to right and right to left. }
procedure TToolArrowWidthTest.TestTheIconIsCentredInTheMainPart;
const
  PPIS: array[0..1] of Integer = (96, 144);
var
  b: TTyToolButton;
  img: TBGRABitmap;
  i, rtl, l, r, aw, mainL, mainR: Integer;
  what: string;
begin
  for i := 0 to High(PPIS) do
    for rtl := 0 to 1 do
    begin
      b := MakeIconButton(PPIS[i], rtl = 1);
      img := Shot(b);
      try
        what := Format('%d dpi, rtl %d', [PPIS[i], rtl]);
        aw := MulDiv(14, PPIS[i], 96);
        if rtl = 1 then
        begin
          mainL := aw;
          mainR := b.Width;
        end
        else
        begin
          mainL := 0;
          mainR := b.Width - aw;
        end;
        AssertTrue(what + ': the icon is painted', InkSpanX(img, @IsIcon, l, r));
        AssertTrue(Format('%s: icon %d..%d centred in the main part %d..%d', [what, l, r, mainL, mainR]),
          Abs((l + r) - (mainL + mainR)) <= 1);
        AssertTrue(what + ': and clear of the arrow part',
          (l >= mainL) and (r <= mainR));
      finally
        img.Free;
        b.Free;
      end;
    end;
end;

{ Red when the drawn divider and the hit test disagree: the divider is the arrow part's inner
  edge, the first pixel PointInArrow answers True for when coming from the main part. }
procedure TToolArrowWidthTest.TestTheDividerIsTheFirstPixelPointInArrowAnswers;
var
  b: TTyToolButton;
  img: TBGRABitmap;
  rtl, l, r: Integer;
begin
  for rtl := 0 to 1 do
  begin
    b := MakeIconButton(96, rtl = 1);
    img := Shot(b);
    try
      AssertTrue('the divider is drawn', InkSpanX(img, @IsRule, l, r));
      AssertEquals('one pixel wide', 1, r - l);
      if rtl = 0 then
      begin
        AssertEquals('left to right: the first arrow pixel', ArrowStart(b), l);
        AssertFalse('the pixel before it is the main part', b.PointInArrow(l - 1, b.Height div 2));
      end
      else
      begin
        AssertEquals('right to left: the arrow pixel next to the main part', ArrowEnd(b), l);
        AssertFalse('the pixel after it is the main part', b.PointInArrow(l + 1, b.Height div 2));
      end;
    finally
      img.Free;
      b.Free;
    end;
  end;
end;

{ Red when the chevron is centred in the arrow part shifted by the padding, or reaches into
  the border. }
procedure TToolArrowWidthTest.TestTheChevronIsCentredInTheArrowPartInsideTheBorder;
var
  b: TTyToolButton;
  img: TBGRABitmap;
  l, r, a0, a1: Integer;
begin
  b := MakeIconButton(96, False);
  FCtl.LoadThemeCss(CPixelTheme + ' TyButton { border-width: 1px; border-color: #FF0000; }');
  img := Shot(b);
  try
    a0 := ArrowStart(b);
    a1 := b.Width;
    AssertTrue('the chevron is painted', InkSpanX(img, @IsChevron, l, r));
    AssertTrue(Format('centred in the arrow part %d..%d inside the border: %d..%d', [a0, a1, l, r]),
      Abs((l + r) - (a0 + a1 - 1)) <= 2);
    AssertTrue('inside the border', r <= b.Width - 1);
    AssertTrue('and right of the divider', l > a0);
  finally
    img.Free;
    b.Free;
  end;
end;

{ Red when AutoSize / the floor reserve the arrow inside the content box again, or lose the
  main part's trailing padding: padding + content + padding + the arrow part. }
procedure TToolArrowWidthTest.TestThePreferredWidthIsPaddingContentPaddingAndTheArrowPart;
var
  b: TTyToolButton;
  w, h: Integer;
begin
  b := MakeIconButton(96, False);
  try
    w := 0;
    h := 0;
    b.GetPreferredSize(w, h, True);
    AssertEquals('4 + 16 + 4 + 14', 4 + 16 + 4 + 14, w);
  finally
    b.Free;
  end;
end;

initialization
  RegisterTest(TToolArrowWidthTest);
end.
