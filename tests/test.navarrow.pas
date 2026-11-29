unit test.navarrow;
{$mode objfpc}{$H+}

{ The navigation arrow (#264): what the open dialog's Back, Forward and Up draw.

  They drew the glyph button's box-filling arrow: 17 x 10 px in the 30 px button of classic
  density, 24 x 13 in the 45 px button of modern density, a 2 px stroke in the full text colour,
  a head wider than it is deep, each in a framed button -- beside a folder box whose drop mark is
  7 px wide, 1.25 px thick and lighter than text. Windows draws these three commands as a
  12 x 12 arrow, grey, with no frame; GNOME and KDE as a chevron of one size, no frame.

  These pin the mark that replaced it:
  - the painter draws ONE size whatever the zone: a shaft 12 long, a head that goes 5 back and
    5 out on each side (a right angle), a stroke an eighth of the length;
  - the themable routine draws it in the chevrons' ink, at --glyph-arrow-size, and a theme's
    --glyph-arrow-<direction> replaces it;
  - and in the dialog the three buttons draw that mark at both densities, flat until the pointer
    is over them, and are one width before and after a navigation. }

interface

uses
  Classes, SysUtils, Types, Math, Forms, Controls, Graphics, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  test.devicescale.support,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.Button, tyControls.GlyphButtons, tyControls.ShellListView,
  tyControls.Dialogs, tyControls.Dialogs.FileDialog;

type
  TNavArrowTest = class(TTestCase)
  published
    { painter }
    procedure TestOneSizeWhateverTheZone;
    procedure TestAShaftTwelveLongAndAHeadFiveOutOnEachSide;
    procedure TestTheShaftRunsFromTheTipToTheTail;
    procedure TestTheShaftIsOneFullRowWithTheSameFringeOnBothSides;
    procedure TestTheTipIsInkedOnce;
    procedure TestDownIsUpTurnedOver;
    procedure TestTheHeadIsAtTheTipAndGoesBackAsFarAsItGoesOut;
    procedure TestRightIsLeftMirroredAndUpIsLeftTurned;
    procedure TestItSitsInTheMiddleOfItsZone;
    procedure TestTwiceTheSizeOnARasterTwiceAsFine;
    { the themable routine }
    procedure TestTheThemeSetsTheSize;
    procedure TestTheThemeReplacesTheMark;
    procedure TestTheInkIsTheChevronsInk;
  end;

  TNavButtonCrack = class(TTySpeedButton);

  TFileDialogNavButtonsTest = class(TTestCase)
  private
    FDir: string;
    FDensity: TTyDensity;
    function Buttons(D: TTyFileDialogForm): TList;
    function Shot(B: TControl): TBGRABitmap;
    function GlyphBox(B: TControl): TRect;
    function RingColours(B: TControl): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestThereAreThreeOfThemLeftOfTheFolderBox;
    procedure TestTheArrowIsTheThemesSizeAtEachDensity;
    procedure TestTheArrowDoesNotGrowWithTheButton;
    procedure TestTheArrowIsLighterThanTheTextColour;
    procedure TestTheButtonsHaveNoFrameAtRest;
    procedure TestAButtonUnderThePointerHasAFrame;
    procedure TestTheThreeAreOneWidth;
    procedure TestTheyAreAsTallAsTheFolderBoxBesideThem;
    procedure TestTheyAreStillOneWidthAfterANavigation;
  end;

implementation

{ ---- helpers ------------------------------------------------------------------------------ }

function Coverage(const px: TBGRAPixel): Double;
begin
  Result := (px.alpha / 255) * (1 - (px.red * 0.299 + px.green * 0.587 + px.blue * 0.114) / 255);
end;

{ The ink box of what was drawn in black on white, at >= 10 % coverage. Right and Bottom are
  one past the last pixel. }
function PaintedBox(ABmp: TBGRABitmap): TRect;
var
  x, y: Integer;
begin
  Result := Rect(MaxInt, MaxInt, -1, -1);
  for y := 0 to ABmp.Height - 1 do
    for x := 0 to ABmp.Width - 1 do
      if Coverage(ABmp.GetPixel(x, y)) >= 0.10 then
      begin
        if x < Result.Left then Result.Left := x;
        if y < Result.Top then Result.Top := y;
        if x + 1 > Result.Right then Result.Right := x + 1;
        if y + 1 > Result.Bottom then Result.Bottom := y + 1;
      end;
  if Result.Right < 0 then Result := Rect(0, 0, 0, 0);
end;

{ The arrow, black on white, in a zone that is the whole AW x AH bitmap. The caller frees it. }
function Arrow(AW, AH, APPI: Integer; AKind: TTyGlyphKind; ASize: Integer = TyNavArrowSize): TBGRABitmap;
var
  P: TTyPainter;
begin
  Result := TBGRABitmap.Create(AW, AH, BGRAWhite);
  P := TTyPainter.Create;
  try
    P.BeginPaintOn(nil, Rect(0, 0, AW, AH), APPI, Result);
    P.DrawNavArrow(Rect(0, 0, AW, AH), AKind, TyRGBA(0, 0, 0, 255), ASize);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

function ArrowBox(AW, AH, APPI: Integer; AKind: TTyGlyphKind; ASize: Integer = TyNavArrowSize): TRect;
var
  b: TBGRABitmap;
begin
  b := Arrow(AW, AH, APPI, AKind, ASize);
  try
    Result := PaintedBox(b);
  finally
    b.Free;
  end;
end;

{ The arrow through the themable routine, under the stock theme plus ACss. }
function ThemedArrow(const ACss: string; AKind: TTyGlyphKind; AColor: TTyColor): TBGRABitmap;
var
  ctl: TTyStyleController;
  P: TTyPainter;
begin
  Result := TBGRABitmap.Create(40, 40, BGRAWhite);
  ctl := TTyStyleController.Create(nil);
  P := TTyPainter.Create;
  try
    ctl.LoadThemeCss(ACss);
    P.BeginPaintOn(nil, Rect(0, 0, 40, 40), 96, Result);
    TyDrawNavArrow(P, ctl, Rect(0, 0, 40, 40), AKind, AColor);
    P.EndPaint;
  finally
    P.Free;
    ctl.Free;
  end;
end;

function W(const R: TRect): Integer;
begin
  Result := R.Right - R.Left;
end;

function H(const R: TRect): Integer;
begin
  Result := R.Bottom - R.Top;
end;

{ ---- painter ------------------------------------------------------------------------------ }

procedure TNavArrowTest.TestOneSizeWhateverTheZone;
const
  ZW: array[0..3] of Integer = (21, 31, 45, 61);
  ZH: array[0..3] of Integer = (21, 31, 45, 41);
var
  k: TTyGlyphKind;
  i: Integer;
  first, r: TRect;
begin
  for k in [tgArrowLeft, tgArrowRight, tgArrowUp] do
  begin
    first := ArrowBox(ZW[0], ZH[0], 96, k);
    AssertTrue('there is an arrow', W(first) > 0);
    for i := 1 to High(ZW) do
    begin
      r := ArrowBox(ZW[i], ZH[i], 96, k);
      AssertEquals(Format('kind %d, zone %dx%d: as long', [Ord(k), ZW[i], ZH[i]]), W(first), W(r));
      AssertEquals(Format('kind %d, zone %dx%d: as tall', [Ord(k), ZW[i], ZH[i]]), H(first), H(r));
    end;
  end;
end;

procedure TNavArrowTest.TestAShaftTwelveLongAndAHeadFiveOutOnEachSide;
var
  r: TRect;
begin
  { Centre lines: 12 along, 5 out on each side of the shaft. Pixels: 13 by 11, and the 1.5 px
    stroke with its round ends may put a fringe pixel on either side. }
  r := ArrowBox(31, 31, 96, tgArrowLeft);
  AssertTrue(Format('left: 13..15 long, is %d', [W(r)]), (W(r) >= 13) and (W(r) <= 15));
  AssertTrue(Format('left: 11..13 across, is %d', [H(r)]), (H(r) >= 11) and (H(r) <= 13));
  r := ArrowBox(31, 31, 96, tgArrowUp);
  AssertTrue(Format('up: 13..15 long, is %d', [H(r)]), (H(r) >= 13) and (H(r) <= 15));
  AssertTrue(Format('up: 11..13 across, is %d', [W(r)]), (W(r) >= 11) and (W(r) <= 13));
end;

procedure TNavArrowTest.TestTheShaftRunsFromTheTipToTheTail;
var
  b: TBGRABitmap;
  r: TRect;
  x, y, cy, cx: Integer;
begin
  { What makes it an arrow and not a chevron: ink all along the axis. }
  b := Arrow(31, 31, 96, tgArrowLeft);
  try
    r := PaintedBox(b);
    AssertTrue('left: there is an arrow', W(r) >= 10);
    cy := (r.Top + r.Bottom - 1) div 2;
    for x := r.Left + 1 to r.Right - 2 do
      AssertTrue(Format('left: solid at x=%d on the axis (y=%d)', [x, cy]),
        Coverage(b.GetPixel(x, cy)) > 0.9);
  finally
    b.Free;
  end;
  b := Arrow(31, 31, 96, tgArrowUp);
  try
    r := PaintedBox(b);
    AssertTrue('up: there is an arrow', H(r) >= 10);
    cx := (r.Left + r.Right - 1) div 2;
    for y := r.Top + 1 to r.Bottom - 2 do
      AssertTrue(Format('up: solid at y=%d on the axis (x=%d)', [y, cx]),
        Coverage(b.GetPixel(cx, y)) > 0.9);
  finally
    b.Free;
  end;
end;

procedure TNavArrowTest.TestTheShaftIsOneFullRowWithTheSameFringeOnBothSides;
const
  ZONE: array[0..1] of Integer = (31, 30);   { a centre on a pixel, and one between two }
var
  b: TBGRABitmap;
  r: TRect;
  z, x, cy: Integer;
  mid, above, below: Double;
begin
  { A stroke of an eighth of the length: 1.5 px at 12. On a pixel centre that is one row
    covered whole and a quarter of the row on either side. Off the centre it would be two
    rows at three quarters -- a grey smear, what #196 took out of the straight glyphs.
    The painter blends in linear light, so a quarter of black over white reads as about an
    eighth of the way to black (0.12): a stroke of 2 px, half a row on each side, reads
    0.26, and one of 1.25 px reads 0.06. }
  for z := 0 to High(ZONE) do
  begin
    b := Arrow(ZONE[z], ZONE[z], 96, tgArrowLeft);
    try
      r := PaintedBox(b);
      AssertTrue('there is an arrow', W(r) >= 10);
      x := r.Right - 3;                      { on the shaft, well behind the head }
      for cy := r.Top to r.Bottom - 1 do
        if Coverage(b.GetPixel(x, cy)) > 0.9 then Break;
      mid := Coverage(b.GetPixel(x, cy));
      above := Coverage(b.GetPixel(x, cy - 1));
      below := Coverage(b.GetPixel(x, cy + 1));
      AssertTrue(Format('zone %d: one row covered whole (%.2f)', [ZONE[z], mid]), mid > 0.9);
      AssertTrue(Format('zone %d: a quarter above (%.2f)', [ZONE[z], above]), (above > 0.08) and (above < 0.19));
      AssertTrue(Format('zone %d: a quarter below (%.2f)', [ZONE[z], below]), (below > 0.08) and (below < 0.19));
      AssertTrue(Format('zone %d: the same above as below', [ZONE[z]]), Abs(above - below) < 0.05);
      AssertTrue(Format('zone %d: and nothing beyond', [ZONE[z]]),
        (Coverage(b.GetPixel(x, cy - 2)) < 0.05) and (Coverage(b.GetPixel(x, cy + 2)) < 0.05));
    finally
      b.Free;
    end;
  end;
end;

procedure TNavArrowTest.TestTheTipIsInkedOnce;
var
  P: TTyPainter;
  b: TBGRABitmap;
  r: TRect;
  cy: Integer;
  atHead, onShaft: TBGRAPixel;
begin
  { Shaft and head are two strokes that share the tip. In an ink that is not opaque -- and
    the chevrons' ink, which this mark is drawn in, is not -- one over the other would ink
    the tip twice. On the axis, just behind the tip and far behind it, the ink is the same. }
  b := TBGRABitmap.Create(31, 31, BGRAWhite);
  P := TTyPainter.Create;
  try
    P.BeginPaintOn(nil, Rect(0, 0, 31, 31), 96, b);
    P.DrawNavArrow(Rect(0, 0, 31, 31), tgArrowLeft, TyRGBA(0, 0, 0, 128));
    P.EndPaint;
    r := PaintedBox(b);
    AssertTrue('there is an arrow', W(r) >= 10);
    cy := (r.Top + r.Bottom - 1) div 2;
    atHead := b.GetPixel(r.Left + 2, cy);
    onShaft := b.GetPixel(r.Right - 3, cy);
    AssertTrue(Format('half-transparent black is grey, not black (%d)', [onShaft.green]),
      (onShaft.green > 100) and (onShaft.green < 220));
    AssertTrue(Format('behind the tip %d, on the shaft %d', [atHead.green, onShaft.green]),
      Abs(atHead.green - onShaft.green) <= 3);
  finally
    P.Free;
    b.Free;
  end;
end;

procedure TNavArrowTest.TestDownIsUpTurnedOver;
var
  u, d: TBGRABitmap;
  bu, bd: TRect;
  x, y, worst: Integer;
begin
  u := Arrow(31, 31, 96, tgArrowUp);
  d := Arrow(31, 31, 96, tgArrowDown);
  try
    bu := PaintedBox(u); bd := PaintedBox(d);
    AssertTrue('there is an arrow', H(bu) >= 10);
    AssertEquals('as wide', W(bu), W(bd));
    AssertEquals('as tall', H(bu), H(bd));
    { Up's head is in its upper half, Down's in its lower: where the outermost column has its
      ink -- the end of an arm of the head -- tells. }
    y := bu.Top;
    while (y < bu.Bottom) and (Coverage(u.GetPixel(bu.Left, y)) < 0.10) do Inc(y);
    AssertTrue(Format('up has its head in its upper half (the arm ends at row %d of %d)',
      [y - bu.Top, H(bu)]), y - bu.Top < H(bu) div 2);
    y := bd.Top;
    while (y < bd.Bottom) and (Coverage(d.GetPixel(bd.Left, y)) < 0.10) do Inc(y);
    AssertTrue(Format('down has it in its lower half (the arm ends at row %d of %d)',
      [y - bd.Top, H(bd)]), y - bd.Top >= H(bd) div 2);
    worst := 0;
    for y := 0 to H(bu) - 1 do
      for x := 0 to W(bu) - 1 do
        if Abs(u.GetPixel(bu.Left + x, bu.Top + y).green
           - d.GetPixel(bd.Left + x, bd.Bottom - 1 - y).green) > worst then
          worst := Abs(u.GetPixel(bu.Left + x, bu.Top + y).green
            - d.GetPixel(bd.Left + x, bd.Bottom - 1 - y).green);
    AssertTrue(Format('pixel for pixel, within a shade: worst %d', [worst]), worst <= 12);
  finally
    u.Free;
    d.Free;
  end;
end;

procedure TNavArrowTest.TestTheHeadIsAtTheTipAndGoesBackAsFarAsItGoesOut;
var
  b: TBGRABitmap;
  r: TRect;
  x, lo, hi: Integer;
begin
  { The outermost row of the left arrow holds the end of one arm of the head, and nothing
    else. It lies as far behind the tip as it lies off the axis: five and five. The arrow this
    replaced had a head 6 back and 4 out in a button of 30, and more in a larger one. }
  b := Arrow(31, 31, 96, tgArrowLeft);
  try
    r := PaintedBox(b);
    lo := MaxInt; hi := -1;
    for x := r.Left to r.Right - 1 do
      if Coverage(b.GetPixel(x, r.Top)) >= 0.10 then
      begin
        if x < lo then lo := x;
        if x > hi then hi := x;
      end;
    AssertTrue('the top row has ink', hi >= 0);
    AssertTrue(Format('the arm ends 4..6 behind the tip (ink %d..%d, tip %d)', [lo, hi, r.Left]),
      (lo - r.Left >= 3) and (hi - r.Left <= 7));
    AssertTrue(Format('and the arrow is about 5 out on each side: %d across', [H(r)]),
      Abs((H(r) - 1) div 2 - 5) <= 1);
  finally
    b.Free;
  end;
end;

procedure TNavArrowTest.TestRightIsLeftMirroredAndUpIsLeftTurned;
var
  l, rr, u: TBGRABitmap;
  bl, br, bu: TRect;
  x, y, worst: Integer;
  a, c: TBGRAPixel;
begin
  l := Arrow(31, 31, 96, tgArrowLeft);
  rr := Arrow(31, 31, 96, tgArrowRight);
  u := Arrow(31, 31, 96, tgArrowUp);
  try
    bl := PaintedBox(l); br := PaintedBox(rr); bu := PaintedBox(u);
    AssertTrue('there is an arrow', W(bl) >= 10);
    AssertTrue('left points left: its tip is nearer the left edge than right''s is',
      bl.Left <= br.Left);
    AssertEquals('right is as long as left', W(bl), W(br));
    AssertEquals('and as tall', H(bl), H(br));
    AssertEquals('up is as tall as left is long', W(bl), H(bu));
    AssertEquals('and as wide as left is tall', H(bl), W(bu));
    worst := 0;
    for y := 0 to H(bl) - 1 do
      for x := 0 to W(bl) - 1 do
      begin
        a := l.GetPixel(bl.Left + x, bl.Top + y);
        c := rr.GetPixel(br.Right - 1 - x, br.Top + y);
        if Abs(a.green - c.green) > worst then worst := Abs(a.green - c.green);
        c := u.GetPixel(bu.Left + y, bu.Top + x);
        if Abs(a.green - c.green) > worst then worst := Abs(a.green - c.green);
      end;
    AssertTrue(Format('pixel for pixel, within a shade: worst %d', [worst]), worst <= 12);
  finally
    l.Free; rr.Free; u.Free;
  end;
end;

procedure TNavArrowTest.TestItSitsInTheMiddleOfItsZone;
var
  k: TTyGlyphKind;
  r: TRect;
begin
  for k in [tgArrowLeft, tgArrowRight, tgArrowUp] do
  begin
    r := ArrowBox(45, 31, 96, k);
    AssertTrue(Format('kind %d: centred across (%d..%d in 45)', [Ord(k), r.Left, r.Right]),
      Abs((r.Left + r.Right) - 45) <= 2);
    AssertTrue(Format('kind %d: centred down (%d..%d in 31)', [Ord(k), r.Top, r.Bottom]),
      Abs((r.Top + r.Bottom) - 31) <= 2);
  end;
end;

procedure TNavArrowTest.TestTwiceTheSizeOnARasterTwiceAsFine;
var
  r: TRect;
begin
  r := ArrowBox(61, 61, 192, tgArrowLeft);
  AssertTrue(Format('24 along: 25..29 px, is %d', [W(r)]), (W(r) >= 25) and (W(r) <= 29));
  AssertTrue(Format('10 out on each side: 21..25 px, is %d', [H(r)]), (H(r) >= 21) and (H(r) <= 25));
end;

{ ---- the themable routine ------------------------------------------------------------------ }

procedure TNavArrowTest.TestTheThemeSetsTheSize;
var
  b: TBGRABitmap;
  stock, big: TRect;
begin
  b := ThemedArrow(':root { --nav-arrow-test-baseline: 1px; }', tgArrowLeft, TyRGBA(0, 0, 0, 255));
  try stock := PaintedBox(b); finally b.Free; end;
  b := ThemedArrow(':root { --glyph-arrow-size: 16; }', tgArrowLeft, TyRGBA(0, 0, 0, 255));
  try big := PaintedBox(b); finally b.Free; end;
  AssertTrue(Format('the stock theme: the 12 px arrow (%d px of ink)', [W(stock)]),
    (W(stock) >= 13) and (W(stock) <= 15));
  AssertTrue(Format('--glyph-arrow-size: 16 makes it 16 (%d px of ink)', [W(big)]),
    (W(big) >= 17) and (W(big) <= 19));
end;

procedure TNavArrowTest.TestTheThemeReplacesTheMark;
const
  CBlank = '"Arial" "\20"';   { a valid replacement with no ink in any font }
var
  b: TBGRABitmap;
  k: TTyGlyphKind;
  token: string;
begin
  for k in [tgArrowLeft, tgArrowRight, tgArrowUp] do
  begin
    case k of
      tgArrowLeft: token := '--glyph-arrow-left';
      tgArrowRight: token := '--glyph-arrow-right';
    else
      token := '--glyph-arrow-up';
    end;
    b := ThemedArrow(':root { --nav-arrow-test-baseline: 1px; }', k, TyRGBA(0, 0, 0, 255));
    try
      AssertTrue(token + ': without it the arrow is drawn', W(PaintedBox(b)) >= 10);
    finally
      b.Free;
    end;
    b := ThemedArrow(':root { ' + token + ': ' + CBlank + '; }', k, TyRGBA(0, 0, 0, 255));
    try
      AssertEquals(token + ' replaces the arrow: no ink', 0, W(PaintedBox(b)));
    finally
      b.Free;
    end;
  end;
end;

procedure TNavArrowTest.TestTheInkIsTheChevronsInk;
var
  full, dimmed: TBGRABitmap;
  r: TRect;
  cy: Integer;
  a, c: TBGRAPixel;
begin
  { The same pixel of the shaft, with the chevrons' alpha at its default and at 255. }
  full := ThemedArrow(':root { --glyph-chevron-alpha: 255; }', tgArrowLeft, TyRGBA(0, 0, 0, 255));
  dimmed := ThemedArrow(':root { --nav-arrow-test-baseline: 1px; }', tgArrowLeft, TyRGBA(0, 0, 0, 255));
  try
    r := PaintedBox(full);
    cy := (r.Top + r.Bottom - 1) div 2;
    a := full.GetPixel(r.Left + 6, cy);
    c := dimmed.GetPixel(r.Left + 6, cy);
    AssertTrue(Format('alpha 255: the colour itself (%d)', [a.green]), a.green < 8);
    AssertTrue(Format('the default: lighter than that (%d)', [c.green]), c.green > 20);
    AssertTrue('and still clearly ink', c.green < 140);
  finally
    full.Free;
    dimmed.Free;
  end;
end;

{ ---- in the dialog -------------------------------------------------------------------------- }

function ByLeft(A, B: Pointer): Integer;
begin
  Result := TControl(A).Left - TControl(B).Left;
end;

procedure Collect(C: TWinControl; L: TList);
var
  i: Integer;
begin
  for i := 0 to C.ControlCount - 1 do
  begin
    if C.Controls[i] is TTySpeedButton then L.Add(C.Controls[i]);
    if C.Controls[i] is TWinControl then Collect(TWinControl(C.Controls[i]), L);
  end;
end;

procedure TFileDialogNavButtonsTest.SetUp;
begin
  FDensity := TyDefaultController.Density;
  FDir := IncludeTrailingPathDelimiter(GetTempDir)
        + Format('tyfdnav_%d_%d', [PtrUInt(Self), Random(MaxInt)]);
  ForceDirectories(FDir + PathDelim + 'inner' + PathDelim + 'deeper');
end;

procedure TFileDialogNavButtonsTest.TearDown;
begin
  TyDefaultController.Density := FDensity;
  RemoveDir(FDir + PathDelim + 'inner' + PathDelim + 'deeper');
  RemoveDir(FDir + PathDelim + 'inner');
  RemoveDir(FDir);
end;

{ The dialog's speed buttons from left to right. The caller frees the list. }
function TFileDialogNavButtonsTest.Buttons(D: TTyFileDialogForm): TList;
begin
  Result := TList.Create;
  Collect(D, Result);
  Result.Sort(@ByLeft);
end;

function TFileDialogNavButtonsTest.Shot(B: TControl): TBGRABitmap;
begin
  Result := TyPaintOwnSurface(B, 1);
end;

{ The box of everything in the button that is not its ground (the colour of its middle-left
  pixel row end, well inside any frame): the mark, when the button has no frame. }
function TFileDialogNavButtonsTest.GlyphBox(B: TControl): TRect;
var
  img: TBGRABitmap;
  g, p: TBGRAPixel;
  x, y: Integer;
begin
  Result := Rect(MaxInt, MaxInt, -1, -1);
  img := Shot(B);
  try
    g := img.GetPixel(4, 4);
    for y := 3 to img.Height - 4 do
      for x := 3 to img.Width - 4 do
      begin
        p := img.GetPixel(x, y);
        if Abs(p.red - g.red) + Abs(p.green - g.green) + Abs(p.blue - g.blue) > 40 then
        begin
          if x < Result.Left then Result.Left := x;
          if y < Result.Top then Result.Top := y;
          if x + 1 > Result.Right then Result.Right := x + 1;
          if y + 1 > Result.Bottom then Result.Bottom := y + 1;
        end;
      end;
  finally
    img.Free;
  end;
  if Result.Right < 0 then Result := Rect(0, 0, 0, 0);
end;

{ How many pixels of the button's outermost two rings differ from its ground. A frame is
  hundreds of them; a flat button has none. }
function TFileDialogNavButtonsTest.RingColours(B: TControl): Integer;
var
  img: TBGRABitmap;
  g, p: TBGRAPixel;
  x, y: Integer;
begin
  Result := 0;
  img := Shot(B);
  try
    g := img.GetPixel(img.Width div 2, 4);
    for y := 0 to img.Height - 1 do
      for x := 0 to img.Width - 1 do
        if (x < 2) or (y < 2) or (x >= img.Width - 2) or (y >= img.Height - 2) then
        begin
          p := img.GetPixel(x, y);
          if Abs(p.red - g.red) + Abs(p.green - g.green) + Abs(p.blue - g.blue) > 12 then
            Inc(Result);
        end;
  finally
    img.Free;
  end;
end;

procedure TFileDialogNavButtonsTest.TestThereAreThreeOfThemLeftOfTheFolderBox;
var
  d: TTyFileDialogForm;
  l: TList;
begin
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    AssertEquals('back, forward, up', 3, l.Count);
    AssertTrue('left of the folder box',
      TControl(l[2]).Left + TControl(l[2]).Width <= d.LookInBox.Left);
  finally
    l.Free;
    d.Free;
  end;
end;

procedure TFileDialogNavButtonsTest.TestTheArrowDoesNotGrowWithTheButton;
var
  d: TTyFileDialogForm;
  l: TList;
  i: Integer;
  before, after: TRect;
  b: TControl;
begin
  { The arrow these buttons drew before filled the box: 17 px in a button of 30, 24 in one
    of 45. }
  TyDefaultController.Density := tdClassic;
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    for i := 0 to 2 do
    begin
      b := TControl(l[i]);
      b.Enabled := True;
      before := GlyphBox(b);
      b.SetBounds(b.Left, b.Top, 64, 56);
      AssertEquals('the button took the size', 64, b.Width);
      after := GlyphBox(b);
      AssertTrue(Format('button %d: there is a mark', [i]), W(before) >= 10);
      AssertEquals(Format('button %d: as wide in a button of 64 x 56', [i]), W(before), W(after));
      AssertEquals(Format('button %d: and as tall', [i]), H(before), H(after));
    end;
  finally
    l.Free;
    d.Free;
  end;
end;

procedure TFileDialogNavButtonsTest.TestTheArrowIsTheThemesSizeAtEachDensity;
var
  d: TTyFileDialogForm;
  l: TList;
  i: Integer;
  classic: array[0..2] of TRect;
  r: TRect;
begin
  TyDefaultController.Density := tdClassic;
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    d.InitialDir := FDir;
    for i := 0 to 2 do
    begin
      TControl(l[i]).Enabled := True;
      classic[i] := GlyphBox(TControl(l[i]));
    end;
    { Back and Forward lie along, Up stands: 13..15 by 11..13 px, the painter's arrow. The one
      before was 17 x 10 here. }
    AssertTrue(Format('back is the 12 px arrow: %dx%d', [W(classic[0]), H(classic[0])]),
      (W(classic[0]) >= 13) and (W(classic[0]) <= 15) and (H(classic[0]) >= 11) and (H(classic[0]) <= 13));
    AssertTrue(Format('up is the 12 px arrow: %dx%d', [W(classic[2]), H(classic[2])]),
      (H(classic[2]) >= 13) and (H(classic[2]) <= 15) and (W(classic[2]) >= 11) and (W(classic[2]) <= 13));
  finally
    l.Free;
    d.Free;
  end;
  TyDefaultController.Density := tdModern;
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    d.InitialDir := FDir;
    AssertTrue('the modern button is the larger one', TControl(l[0]).Height > 34);
    { Modern density draws its marks a size up (the chevron 8 for 7); the arrow is 14 there:
      two pixels longer than the 12, and with a head six out on each side for five, two
      pixels more across. It was 24 x 13, the box-filling one. }
    for i := 0 to 2 do
    begin
      TControl(l[i]).Enabled := True;
      r := GlyphBox(TControl(l[i]));
      AssertEquals(Format('button %d: two longer than at classic density', [i]),
        Max(W(classic[i]), H(classic[i])) + 2, Max(W(r), H(r)));
      AssertEquals(Format('button %d: and two more across', [i]),
        Min(W(classic[i]), H(classic[i])) + 2, Min(W(r), H(r)));
    end;
  finally
    l.Free;
    d.Free;
  end;
end;

procedure TFileDialogNavButtonsTest.TestTheArrowIsLighterThanTheTextColour;
var
  d: TTyFileDialogForm;
  l: TList;
  img: TBGRABitmap;
  x, y, darkest, textLuma: Integer;
  p: TBGRAPixel;
  S: TTyStyleSet;
begin
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    TControl(l[2]).Enabled := True;
    img := Shot(TControl(l[2]));
    try
      darkest := 255;
      for y := 3 to img.Height - 4 do
        for x := 3 to img.Width - 4 do
        begin
          p := img.GetPixel(x, y);
          if (p.red + p.green + p.blue) div 3 < darkest then darkest := (p.red + p.green + p.blue) div 3;
        end;
    finally
      img.Free;
    end;
    S := TNavButtonCrack(l[2]).CurrentStyle;
    textLuma := Integer(((S.TextColor shr 16) and $FF) + ((S.TextColor shr 8) and $FF) + (S.TextColor and $FF)) div 3;
    AssertTrue(Format('the mark''s darkest pixel (%d) is lighter than the text colour (%d)',
      [darkest, textLuma]), darkest >= textLuma + 20);
    AssertTrue('and it is still a mark', darkest < 170);
  finally
    l.Free;
    d.Free;
  end;
end;

procedure TFileDialogNavButtonsTest.TestTheButtonsHaveNoFrameAtRest;
var
  d: TTyFileDialogForm;
  l: TList;
  i: Integer;
begin
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    for i := 0 to 2 do
    begin
      TControl(l[i]).Enabled := True;
      AssertEquals(Format('button %d: nothing in its outer rings but its ground', [i]),
        0, RingColours(TControl(l[i])));
    end;
  finally
    l.Free;
    d.Free;
  end;
end;

procedure TFileDialogNavButtonsTest.TestAButtonUnderThePointerHasAFrame;
var
  d: TTyFileDialogForm;
  l: TList;
begin
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    TControl(l[2]).Enabled := True;
    TNavButtonCrack(l[2]).MouseEnter;
    AssertTrue('under the pointer the button shows itself', RingColours(TControl(l[2])) > 20);
    TNavButtonCrack(l[2]).MouseLeave;
    AssertEquals('and is flat again when the pointer has left', 0, RingColours(TControl(l[2])));
  finally
    l.Free;
    d.Free;
  end;
end;

procedure TFileDialogNavButtonsTest.TestTheThreeAreOneWidth;
var
  d: TTyFileDialogForm;
  l: TList;
  dens: TTyDensity;
begin
  for dens := tdClassic to tdModern do
  begin
    TyDefaultController.Density := dens;
    d := TyBuildFileDialog(False, False, 'Open');
    l := Buttons(d);
    try
      AssertEquals(Format('density %d: forward as wide as back', [Ord(dens)]),
        TControl(l[0]).Width, TControl(l[1]).Width);
      AssertEquals(Format('density %d: up as wide as back', [Ord(dens)]),
        TControl(l[0]).Width, TControl(l[2]).Width);
      AssertEquals(Format('density %d: and square', [Ord(dens)]),
        TControl(l[0]).Height, TControl(l[0]).Width);
    finally
      l.Free;
      d.Free;
    end;
  end;
end;

procedure TFileDialogNavButtonsTest.TestTheyAreAsTallAsTheFolderBoxBesideThem;
var
  d: TTyFileDialogForm;
  l: TList;
  dens: TTyDensity;
  i: Integer;
begin
  { A button asks for a line of its caption and its padding, and these have no caption: at
    modern density that floor was more than the row, and the three stood taller than the
    folder box and reached into the tree under them. }
  for dens := tdClassic to tdModern do
  begin
    TyDefaultController.Density := dens;
    d := TyBuildFileDialog(False, False, 'Open');
    l := Buttons(d);
    try
      for i := 0 to 2 do
      begin
        AssertEquals(Format('density %d, button %d: starts level with the folder box', [Ord(dens), i]),
          d.LookInBox.Top, TControl(l[i]).Top);
        AssertEquals(Format('density %d, button %d: and is as tall', [Ord(dens), i]),
          d.LookInBox.Height, TControl(l[i]).Height);
      end;
    finally
      l.Free;
      d.Free;
    end;
  end;
end;

procedure TFileDialogNavButtonsTest.TestTheyAreStillOneWidthAfterANavigation;
var
  d: TTyFileDialogForm;
  l: TList;
  w0: Integer;
begin
  d := TyBuildFileDialog(False, False, 'Open');
  l := Buttons(d);
  try
    d.InitialDir := FDir;
    w0 := TControl(l[0]).Width;
    { Two steps in and one back: Back and Forward have both changed from disabled to enabled. }
    d.ShellList.Directory := FDir + PathDelim + 'inner';
    d.ShellList.Directory := FDir + PathDelim + 'inner' + PathDelim + 'deeper';
    TTySpeedButton(l[0]).Click;
    AssertTrue('back is enabled now', TControl(l[0]).Enabled);
    AssertTrue('and so is forward', TControl(l[1]).Enabled);
    { The dialog lays its rows out again, as a window does whenever something in it asks. }
    d.Width := d.Width + 8;
    d.Width := d.Width - 8;
    AssertEquals('back kept its width', w0, TControl(l[0]).Width);
    AssertEquals('forward kept its width', w0, TControl(l[1]).Width);
    AssertEquals('up kept its width', w0, TControl(l[2]).Width);
  finally
    l.Free;
    d.Free;
  end;
end;

initialization
  RegisterTest(TNavArrowTest);
  RegisterTest(TFileDialogNavButtonsTest);
end.
