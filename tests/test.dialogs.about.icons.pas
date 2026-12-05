unit test.dialogs.about.icons;
{$mode objfpc}{$H+}

{ #332: the five icons the About dialog draws in its rows -- globe, circle-help, bug,
  external-link and chevron-right, copied from the bundled Lucide font as outlines so that the
  dialog does not pull in tyControls.Icons.Lucide (and with it the whole font).

  Each is drawn black on white into a 32 x 32 box with a margin round it, and its ink is
  counted: every icon puts ink in its box and nowhere else, the globe is round and in the
  middle, the chevron points right, the external-link mark has its box and its arrow, a box
  twice as large (what a control at twice the PPI hands the painter) draws it twice as large,
  and aiNone draws nothing. }

interface

uses
  Classes, SysUtils, Types, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Dialogs.About;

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

initialization
  RegisterTest(TAboutIconTest);
end.
