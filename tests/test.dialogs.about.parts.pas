unit test.dialogs.about.parts;
{$mode objfpc}{$H+}

{ #332: the parts of the About dialog's rows.

  The five icons the About dialog draws in its rows -- globe, circle-help, bug,
  external-link and chevron-right, copied from the bundled Lucide font as outlines so that the
  dialog does not pull in tyControls.Icons.Lucide (and with it the whole font).

  Each is drawn black on white into a 32 x 32 box with a margin round it, and its ink is
  counted: every icon puts ink in its box and nowhere else, the globe is round and in the
  middle, the chevron points right, the external-link mark has its box and its arrow, a box
  twice as large (what a control at twice the PPI hands the painter) draws it twice as large,
  and aiNone draws nothing.

  The row: hover fills it with --surface-hover, the leading icon is at the reading start and
  the trailing mark at the end with the muted value before it, a long value is shortened in the
  middle and never runs into the label, right to left mirrors it all, Enter and Space click it
  as they click a button, its address is its hint, twice the device scale draws it twice as
  large and twice as far in, and the chevron points the way the row reads. }

interface

uses
  Classes, SysUtils, Types, Forms, Controls, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, test.devicescale.support,
  tyControls.Types, tyControls.Painter, tyControls.Panel, tyControls.Dialogs.About;

type
  TAboutIconTest = class(TTestCase)
  published
    procedure TestEveryIconHasInk;
    procedure TestGlobeIsARoundShapeInTheMiddle;
    procedure TestChevronPointsRight;
    procedure TestExternalReachesTheTopRight;
    procedure TestTwiceTheBoxIsTwiceTheIcon;
    procedure TestNoneDrawsNothing;
  end;

  TAboutRowTest = class(TTestCase)
  private
    FForm: TForm;
    FGround: TTyPanel;
    FRow: TTyAboutRow;
    FClicks: Integer;
    procedure Clicked(Sender: TObject);
    function Shot(AScale: Integer = 1): TBGRABitmap;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestHoverFillsWithSurfaceHover;
    procedure TestIconAtStartValueAndTrailingAtEnd;
    procedure TestLongValueIsShortenedInTheMiddle;
    procedure TestRightToLeftMirrors;
    procedure TestEnterAndSpaceClick;
    procedure TestUrlIsTheHint;
    procedure TestTwiceTheDeviceScale;
    procedure TestChevronPointsTheReadingWay;
    procedure TestLeadingIconIsMuted;
    procedure TestDividerAbove;
    procedure TestPreferredHeightFollowsTheFont;
  end;

implementation

const
  CMargin = 4;
  CBox = 32;

{ AIcon drawn black on white into the box (CMargin, CMargin, +CBox, +CBox), every length
  times AZoom: the painter's rectangles are the control's pixels, which a control at twice the
  PPI has twice as many of. }
function Draw(AIcon: TTyAboutIcon; AZoom: Integer = 1): TBGRABitmap;
var
  P: TTyPainter;
  side: Integer;
begin
  side := (CBox + 2 * CMargin) * AZoom;
  Result := TBGRABitmap.Create(side, side, BGRAWhite);
  P := TTyPainter.Create;
  try
    P.BeginPaintOn(nil, Rect(0, 0, side, side), 96 * AZoom, Result);
    TyDrawAboutIcon(P, AIcon, Rect(CMargin * AZoom, CMargin * AZoom,
      (CMargin + CBox) * AZoom, (CMargin + CBox) * AZoom), TyRGBA(0, 0, 0, 255));
    P.EndPaint;
  finally
    P.Free;
  end;
end;

function IsInk(const APx: TBGRAPixel): Boolean;
begin
  Result := (255 - APx.red) + (255 - APx.green) + (255 - APx.blue) > 60;
end;

function InkCount(B: TBGRABitmap; const AArea: TRect): Integer;
var
  x, y: Integer;
begin
  Result := 0;
  for y := AArea.Top to AArea.Bottom - 1 do
    for x := AArea.Left to AArea.Right - 1 do
      if IsInk(B.GetPixel(x, y)) then Inc(Result);
end;

function Whole(B: TBGRABitmap): TRect;
begin
  Result := Rect(0, 0, B.Width, B.Height);
end;

{ The smallest rectangle holding every ink pixel; empty when there is none. }
function InkBox(B: TBGRABitmap): TRect;
var
  x, y: Integer;
begin
  Result := Rect(MaxInt, MaxInt, -1, -1);
  for y := 0 to B.Height - 1 do
    for x := 0 to B.Width - 1 do
      if IsInk(B.GetPixel(x, y)) then
      begin
        if x < Result.Left then Result.Left := x;
        if y < Result.Top then Result.Top := y;
        if x + 1 > Result.Right then Result.Right := x + 1;
        if y + 1 > Result.Bottom then Result.Bottom := y + 1;
      end;
  if Result.Right < 0 then Result := Rect(0, 0, 0, 0);
end;

function IconName(AIcon: TTyAboutIcon): string;
begin
  WriteStr(Result, AIcon);
end;

procedure TAboutIconTest.TestEveryIconHasInk;
var
  icon: TTyAboutIcon;
  b: TBGRABitmap;
  box: TRect;
  all, inside: Integer;
begin
  box := Rect(CMargin, CMargin, CMargin + CBox, CMargin + CBox);
  for icon := aiGlobe to aiChevron do
  begin
    b := Draw(icon);
    try
      all := InkCount(b, Whole(b));
      inside := InkCount(b, box);
      AssertTrue(Format('%s: ink in its box (%d px, more than 4%% of %d)',
        [IconName(icon), inside, CBox * CBox]), inside > CBox * CBox * 4 div 100);
      AssertEquals(IconName(icon) + ': ink outside its box', 0, all - inside);
    finally
      b.Free;
    end;
  end;
end;

procedure TAboutIconTest.TestGlobeIsARoundShapeInTheMiddle;
var
  b: TBGRABitmap;
  r: TRect;
  cx, cy, ratio: Double;
begin
  b := Draw(aiGlobe);
  try
    r := InkBox(b);
    cx := (r.Left + r.Right) / 2;
    cy := (r.Top + r.Bottom) / 2;
    AssertTrue(Format('in the middle: centre (%.1f, %.1f), the box''s (%.1f, %.1f)',
      [cx, cy, CMargin + CBox / 2, CMargin + CBox / 2]),
      (Abs(cx - (CMargin + CBox / 2)) <= 1.5) and (Abs(cy - (CMargin + CBox / 2)) <= 1.5));
    ratio := (r.Right - r.Left) / (r.Bottom - r.Top);
    AssertTrue(Format('round: %d x %d', [r.Right - r.Left, r.Bottom - r.Top]),
      (ratio >= 0.9) and (ratio <= 1.1));
  finally
    b.Free;
  end;
end;

procedure TAboutIconTest.TestChevronPointsRight;
var
  b: TBGRABitmap;
  r: TRect;
  mid: Integer;
begin
  b := Draw(aiChevron);
  try
    r := InkBox(b);
    AssertTrue('there is ink', r.Right > r.Left);
    AssertTrue(Format('narrower than tall: %d x %d', [r.Right - r.Left, r.Bottom - r.Top]),
      r.Right - r.Left < r.Bottom - r.Top);
    { The two strokes meet at the tip. Pointing right, the tip is the ink's right edge at its
      middle height, and the strokes' open ends are its left edge at the top and the bottom:
      the right edge has ink around the middle, the left edge none there. }
    mid := (r.Top + r.Bottom) div 2;
    AssertTrue('ink at the right edge, around the middle',
      InkCount(b, Rect(r.Right - 3, mid - 3, r.Right, mid + 3)) > 0);
    AssertEquals('no ink at the left edge around the middle', 0,
      InkCount(b, Rect(r.Left, mid - 3, r.Left + 3, mid + 3)));
  finally
    b.Free;
  end;
end;

procedure TAboutIconTest.TestExternalReachesTheTopRight;
var
  b: TBGRABitmap;
  half: Integer;
begin
  b := Draw(aiExternal);
  try
    half := CBox div 2;
    AssertTrue('the arrow, in the top right quarter',
      InkCount(b, Rect(CMargin + half, CMargin, CMargin + CBox, CMargin + half)) > 0);
    AssertTrue('the box, in the bottom left quarter',
      InkCount(b, Rect(CMargin, CMargin + half, CMargin + half, CMargin + CBox)) > 0);
  finally
    b.Free;
  end;
end;

procedure TAboutIconTest.TestTwiceTheBoxIsTwiceTheIcon;
var
  icon: TTyAboutIcon;
  b1, b2: TBGRABitmap;
  r1, r2: TRect;
begin
  for icon := aiGlobe to aiChevron do
  begin
    b1 := Draw(icon, 1);
    b2 := Draw(icon, 2);
    try
      r1 := InkBox(b1);
      r2 := InkBox(b2);
      AssertTrue(Format('%s: twice as wide (%d at 1x, %d at 2x)',
        [IconName(icon), r1.Right - r1.Left, r2.Right - r2.Left]),
        Abs((r2.Right - r2.Left) - 2 * (r1.Right - r1.Left)) <= 2);
      AssertTrue(Format('%s: twice as tall (%d at 1x, %d at 2x)',
        [IconName(icon), r1.Bottom - r1.Top, r2.Bottom - r2.Top]),
        Abs((r2.Bottom - r2.Top) - 2 * (r1.Bottom - r1.Top)) <= 2);
      AssertTrue(Format('%s: at the same place (left %d at 1x, %d at 2x)',
        [IconName(icon), r1.Left, r2.Left]), Abs(r2.Left - 2 * r1.Left) <= 2);
    finally
      b1.Free;
      b2.Free;
    end;
  end;
end;

procedure TAboutIconTest.TestNoneDrawsNothing;
var
  b: TBGRABitmap;
begin
  b := Draw(aiNone);
  try
    AssertEquals('ink', 0, InkCount(b, Whole(b)));
  finally
    b.Free;
  end;
end;

{ ---- the row --------------------------------------------------------------------------------- }

const
  CRowW = 320;
  CRowH = 36;
  CLead = 40;      { the leading icon lies in this much of the row's start }
  CTrail = 36;     { the trailing mark in this much of its end }
  CLabelFrom = 30; { past the leading icon }

type
  TRowAccess = class(TTyAboutRow);

procedure TAboutRowTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, CRowW + 40, CRowH + 40);
  FGround := TTyPanel.Create(FForm);
  FGround.Parent := FForm;
  FGround.StyleOverride := 'background: #ffffff; border-width: 0; padding: 0;';
  FGround.SetBounds(0, 0, CRowW + 20, CRowH + 20);
  FRow := TTyAboutRow.Create(FForm);
  FRow.Parent := FGround;
  FRow.SetBounds(0, 0, CRowW, CRowH);
  FRow.Caption := 'Website';
  FClicks := 0;
end;

procedure TAboutRowTest.TearDown;
begin
  FForm.Free;
end;

procedure TAboutRowTest.Clicked(Sender: TObject);
begin
  Inc(FClicks);
end;

function TAboutRowTest.Shot(AScale: Integer = 1): TBGRABitmap;
begin
  FRow.Invalidate;
  Result := TyPaintOwnSurface(FRow, AScale);
end;

function SameRGB(A: TBGRAPixel; B: TTyColor): Boolean;
var
  c: TBGRAPixel;
begin
  c := TyColorToBGRA(B);
  Result := (Abs(A.red - c.red) <= 2) and (Abs(A.green - c.green) <= 2) and (Abs(A.blue - c.blue) <= 2);
end;

{ The x range of the ink in the rows of AArea: (Left, Right) or (MaxInt, -1) when there is none. }
function InkSpan(B: TBGRABitmap; const AArea: TRect): TPoint;
var
  x, y: Integer;
begin
  Result := Point(MaxInt, -1);
  for y := AArea.Top to AArea.Bottom - 1 do
    for x := AArea.Left to AArea.Right - 1 do
      if IsInk(B.GetPixel(x, y)) then
      begin
        if x < Result.X then Result.X := x;
        if x + 1 > Result.Y then Result.Y := x + 1;
      end;
end;

{ The box around the ink inside AArea: empty (0, 0, 0, 0) when there is none. }
function InkBoxIn(B: TBGRABitmap; const AArea: TRect): TRect;
var
  x, y: Integer;
begin
  Result := Rect(MaxInt, MaxInt, -1, -1);
  for y := AArea.Top to AArea.Bottom - 1 do
    for x := AArea.Left to AArea.Right - 1 do
      if IsInk(B.GetPixel(x, y)) then
      begin
        if x < Result.Left then Result.Left := x;
        if y < Result.Top then Result.Top := y;
        if x + 1 > Result.Right then Result.Right := x + 1;
        if y + 1 > Result.Bottom then Result.Bottom := y + 1;
      end;
  if Result.Right < 0 then Result := Rect(0, 0, 0, 0);
end;

{ The darkest ink of AArea, as the sum of the three channels (765 = white). }
function Darkest(B: TBGRABitmap; const AArea: TRect): Integer;
var
  x, y, s: Integer;
  p: TBGRAPixel;
begin
  Result := 765;
  for y := AArea.Top to AArea.Bottom - 1 do
    for x := AArea.Left to AArea.Right - 1 do
    begin
      p := B.GetPixel(x, y);
      s := p.red + p.green + p.blue;
      if s < Result then Result := s;
    end;
end;

procedure TAboutRowTest.TestHoverFillsWithSurfaceHover;
var
  b: TBGRABitmap;
begin
  TRowAccess(FRow).MouseEnter;
  b := Shot;
  try
    AssertTrue('hovered: the row is filled with --surface-hover',
      SameRGB(b.GetPixel(CRowW div 2, 4), FRow.StyleColor('--surface-hover', TyRGBA(1, 2, 3, 255))));
  finally
    b.Free;
  end;
  TRowAccess(FRow).MouseLeave;
  b := Shot;
  try
    AssertTrue('left: the ground shows through',
      SameRGB(b.GetPixel(CRowW div 2, 4), TyRGBA(255, 255, 255, 255)));
  finally
    b.Free;
  end;
end;

procedure TAboutRowTest.TestIconAtStartValueAndTrailingAtEnd;
var
  b: TBGRABitmap;
  labelArea, valueArea: TRect;
begin
  FRow.Icon := aiGlobe;
  FRow.Value := 'github.com/x';
  FRow.Trailing := aiExternal;
  b := Shot;
  try
    AssertTrue('the leading icon, at the start', InkCount(b, Rect(0, 0, CLead, CRowH)) > 20);
    AssertTrue('the trailing mark, at the end', InkCount(b, Rect(CRowW - CTrail, 0, CRowW, CRowH)) > 10);
    labelArea := Rect(CLead, 0, CRowW div 2, CRowH);
    valueArea := Rect(CRowW div 2, 0, CRowW - CTrail, CRowH);
    AssertTrue('the label, after the icon', InkCount(b, labelArea) > 10);
    AssertTrue('the value, before the mark', InkCount(b, valueArea) > 10);
    AssertTrue(Format('the value is muted: darkest %d, the label''s %d',
      [Darkest(b, valueArea), Darkest(b, labelArea)]), Darkest(b, valueArea) > Darkest(b, labelArea) + 60);
  finally
    b.Free;
  end;
end;

procedure TAboutRowTest.TestLongValueIsShortenedInTheMiddle;
var
  b0, b: TBGRABitmap;
  s: string;
  i: Integer;
  lab, val: TPoint;
begin
  s := 'https://';
  for i := 1 to 40 do s := s + 'abcd/';
  FRow.Icon := aiGlobe;
  FRow.Trailing := aiExternal;
  { Where the label's ink is, from the row without a value: past the leading icon, before the
    trailing mark. }
  b0 := Shot;
  FRow.Value := s;
  b := Shot;
  try
    lab := InkSpan(b0, Rect(CLabelFrom, 0, CRowW - CTrail, CRowH));
    AssertTrue('the label has ink', lab.Y > lab.X);
    AssertTrue('the trailing mark is still there', InkCount(b, Rect(CRowW - CTrail, 0, CRowW, CRowH)) > 10);
    AssertEquals('the value leaves the label''s ink as it was',
      InkCount(b0, Rect(CLabelFrom, 0, lab.Y, CRowH)), InkCount(b, Rect(CLabelFrom, 0, lab.Y, CRowH)));
    val := InkSpan(b, Rect(lab.Y, 0, CRowW - CTrail, CRowH));
    AssertTrue('the value has ink', val.Y > val.X);
    AssertTrue(Format('a gap between the label (ends %d) and the value (starts %d)', [lab.Y, val.X]),
      val.X >= lab.Y + 4);
    AssertTrue('the value keeps its end: it is shortened in the middle',
      TRowAccess(FRow).ShownValue <> s);
    AssertTrue('... and ends as the address ends',
      Copy(TRowAccess(FRow).ShownValue, Length(TRowAccess(FRow).ShownValue) - 4, 5) = 'abcd/');
    AssertTrue('... and starts as it starts', Copy(TRowAccess(FRow).ShownValue, 1, 8) = 'https://');
  finally
    b0.Free;
    b.Free;
  end;
end;

procedure TAboutRowTest.TestRightToLeftMirrors;
var
  b: TBGRABitmap;
begin
  FRow.BiDiMode := bdRightToLeft;
  FRow.Icon := aiGlobe;
  FRow.Value := 'github.com/x';
  FRow.Trailing := aiExternal;
  b := Shot;
  try
    AssertTrue('the leading icon, at the right', InkCount(b, Rect(CRowW - CLead, 0, CRowW, CRowH)) > 20);
    AssertTrue('the trailing mark, at the left', InkCount(b, Rect(0, 0, CTrail, CRowH)) > 10);
  finally
    b.Free;
  end;
end;

procedure TAboutRowTest.TestEnterAndSpaceClick;
var
  key: Word;
begin
  FRow.OnClick := @Clicked;
  AssertTrue('a row takes the focus by Tab', FRow.TabStop);
  key := VK_RETURN;
  TRowAccess(FRow).KeyDown(key, []);
  AssertEquals('Enter is taken', 0, Integer(key));
  key := VK_RETURN;
  TRowAccess(FRow).KeyUp(key, []);
  AssertEquals('Enter clicks', 1, FClicks);
  key := VK_SPACE;
  TRowAccess(FRow).KeyDown(key, []);
  AssertEquals('Space waits for its release', 1, FClicks);
  key := VK_SPACE;
  TRowAccess(FRow).KeyUp(key, []);
  AssertEquals('Space clicks when released', 2, FClicks);
end;

procedure TAboutRowTest.TestUrlIsTheHint;
begin
  FRow.URL := 'https://example.com';
  AssertEquals('the whole address is the hint', 'https://example.com', FRow.Hint);
  AssertTrue('and the hint shows', FRow.ShowHint);
end;

procedure TAboutRowTest.TestTwiceTheDeviceScale;
var
  b1, b2: TBGRABitmap;
  s1, s2: TPoint;
begin
  FRow.Caption := '';   { the icon alone in its corner }
  FRow.Icon := aiGlobe;
  b1 := Shot(1);
  b2 := Shot(2);
  try
    s1 := InkSpan(b1, Rect(0, 0, CLead, CRowH));
    s2 := InkSpan(b2, Rect(0, 0, 2 * CLead, 2 * CRowH));
    AssertTrue('the icon at 1x', s1.Y > s1.X);
    AssertTrue(Format('twice as wide on a raster twice as fine (%d at 1x, %d at 2x)',
      [s1.Y - s1.X, s2.Y - s2.X]), Abs((s2.Y - s2.X) - 2 * (s1.Y - s1.X)) <= 2);
    AssertTrue(Format('and twice as far from the edge (%d at 1x, %d at 2x)', [s1.X, s2.X]),
      Abs(s2.X - 2 * s1.X) <= 2);
  finally
    b1.Free;
    b2.Free;
  end;
end;

{ The chevron opens a page further on: it points the way the row reads -- right, and left when
  the row reads right to left. The tip, where its two strokes meet, is all the ink there is at
  the chevron's middle height, and it lies on the side it points to: the ink of the middle rows
  is centred on that side of the chevron's box. At twice the scale, for pixels to count. }
procedure TAboutRowTest.TestChevronPointsTheReadingWay;

  procedure Check(ARightToLeft: Boolean);
  var
    b: TBGRABitmap;
    r: TRect;
    x, y, mid, n: Integer;
    sx, centre: Double;
  begin
    if ARightToLeft then FRow.BiDiMode := bdRightToLeft else FRow.BiDiMode := bdLeftToRight;
    FRow.Caption := '';
    FRow.Trailing := aiChevron;
    b := Shot(2);
    try
      if ARightToLeft then
        r := InkBoxIn(b, Rect(0, 0, 2 * CTrail, 2 * CRowH))
      else
        r := InkBoxIn(b, Rect(2 * (CRowW - CTrail), 0, 2 * CRowW, 2 * CRowH));
      AssertTrue(Format('the chevron has ink (right to left: %s)', [BoolToStr(ARightToLeft, True)]),
        r.Right > r.Left);
      mid := (r.Top + r.Bottom) div 2;
      sx := 0;
      n := 0;
      for y := mid - 1 to mid + 1 do
        for x := r.Left to r.Right - 1 do
          if IsInk(b.GetPixel(x, y)) then
          begin
            sx := sx + x + 0.5;
            Inc(n);
          end;
      AssertTrue('ink at the middle height', n > 0);
      centre := (r.Left + r.Right) / 2;
      if ARightToLeft then
        AssertTrue(Format('right to left, the tip is on the left: %.1f, the box''s middle %.1f',
          [sx / n, centre]), sx / n < centre)
      else
        AssertTrue(Format('left to right, the tip is on the right: %.1f, the box''s middle %.1f',
          [sx / n, centre]), sx / n > centre);
    finally
      b.Free;
    end;
  end;

begin
  Check(False);
  Check(True);
end;

{ The leading icon is drawn muted, as the value and the trailing mark: the label alone is ink. }
procedure TAboutRowTest.TestLeadingIconIsMuted;
var
  b: TBGRABitmap;
begin
  FRow.Icon := aiGlobe;
  b := Shot;
  try
    AssertTrue(Format('the icon is muted: darkest %d, the label''s %d',
      [Darkest(b, Rect(0, 0, CLabelFrom, CRowH)), Darkest(b, Rect(CLabelFrom, 0, CRowW, CRowH))]),
      Darkest(b, Rect(0, 0, CLabelFrom, CRowH)) > Darkest(b, Rect(CLabelFrom, 0, CRowW, CRowH)) + 60);
  finally
    b.Free;
  end;
end;

{ A row under another in a group draws a hairline in --border across its top, the whole width;
  the first row of a group draws none. }
procedure TAboutRowTest.TestDividerAbove;
var
  b: TBGRABitmap;
  border: TTyColor;
begin
  FRow.Caption := '';
  border := FRow.StyleColor('--border', TyRGBA(1, 2, 3, 255));
  b := Shot;
  try
    AssertTrue('no divider by default', SameRGB(b.GetPixel(CRowW div 2, 0), TyRGBA(255, 255, 255, 255)));
  finally
    b.Free;
  end;
  FRow.DividerAbove := True;
  b := Shot;
  try
    AssertTrue('the divider, at the top', SameRGB(b.GetPixel(CRowW div 2, 0), border));
    AssertTrue('... from the start', SameRGB(b.GetPixel(0, 0), border));
    AssertTrue('... to the end', SameRGB(b.GetPixel(CRowW - 1, 0), border));
    AssertTrue('one pixel high', SameRGB(b.GetPixel(CRowW div 2, 1), TyRGBA(255, 255, 255, 255)));
  finally
    b.Free;
  end;
end;

{ A row is as high as its text with room above and below, and grows with its font. }
procedure TAboutRowTest.TestPreferredHeightFollowsTheFont;
var
  w, h1, h2: Integer;
begin
  w := 0;
  h1 := 0;
  FRow.GetPreferredSize(w, h1, True);
  AssertTrue(Format('room for a line and for the icon: %d', [h1]), h1 >= 16 + 8);
  FRow.Font.Size := 3 * 9;
  FRow.InvalidatePreferredSize;
  w := 0;
  h2 := 0;
  FRow.GetPreferredSize(w, h2, True);
  AssertTrue(Format('a larger font, a taller row: %d, then %d', [h1, h2]), h2 > h1 + 10);
end;

initialization
  RegisterTest(TAboutIconTest);
  RegisterTest(TAboutRowTest);
end.
