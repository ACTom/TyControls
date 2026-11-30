unit test.colorvariants;
{$mode objfpc}{$H+}

{ TyColorVariant / TyColorVariantName (tyControls.ColorMath): the five rows of lighter and
  darker colours an Office-style theme block shows under each base colour. The rule depends on
  the base's HSL lightness L: black, very dark (L < 0.2), the middle, very light (L > 0.8),
  white. }

interface

uses
  Classes, SysUtils, Graphics, fpcunit, testregistry,
  tyControls.ColorMath;

type
  TColorVariantsTest = class(TTestCase)
  private
    procedure CheckRows(const AWhat: string; ABase: TColor);
  published
    procedure TestEachCaseGivesFiveDistinctRowsDarkerDownwards;
    procedure TestTheMiddleRangeHasThreeLighterAndTwoDarkerRows;
    procedure TestMidRedRows;
    procedure TestWhiteAndBlackFirstRows;
    procedure TestTheBoundariesBelongToTheMiddle;
    procedure TestRowZeroAndRowsOutsideAreTheBase;
    procedure TestNamesPerCase;
    procedure TestSentinelsAndSystemColoursComeBackUnchanged;
  end;

implementation

{ RRGGBB as written in a design note, to a TColor. }
function Hex(ARGB: LongWord): TColor;
begin
  Result := RGBToColor((ARGB shr 16) and $FF, (ARGB shr 8) and $FF, ARGB and $FF);
end;

{ Lightness on 0..510 (max + min of the channels), the integer form of HSL's L. }
function Light2(AColor: TColor): Integer;
var r, g, b: Byte; mx, mn: Integer;
begin
  RedGreenBlue(AColor, r, g, b);
  mx := r; if g > mx then mx := g; if b > mx then mx := b;
  mn := r; if g < mn then mn := g; if b < mn then mn := b;
  Result := mx + mn;
end;

function Near(A, B: TColor; ATol: Integer): Boolean;
begin
  Result := (Abs(Red(A) - Red(B)) <= ATol) and (Abs(Green(A) - Green(B)) <= ATol) and
    (Abs(Blue(A) - Blue(B)) <= ATol);
end;

function HexOf(AColor: TColor): string;
begin
  Result := Format('#%.2X%.2X%.2X', [Red(AColor), Green(AColor), Blue(AColor)]);
end;

procedure TColorVariantsTest.CheckRows(const AWhat: string; ABase: TColor);
var i, j: Integer; v: array[1..5] of TColor;
begin
  for i := 1 to 5 do
  begin
    v[i] := TyColorVariant(ABase, i);
    AssertTrue(Format('%s row %d (%s) differs from the base', [AWhat, i, HexOf(v[i])]), v[i] <> ABase);
  end;
  for i := 1 to 5 do
    for j := i + 1 to 5 do
      AssertTrue(Format('%s rows %d and %d differ', [AWhat, i, j]), v[i] <> v[j]);
  { Every case runs from the lightest row down to the darkest. }
  for i := 1 to 4 do
    AssertTrue(Format('%s row %d (%s) is lighter than row %d (%s)',
      [AWhat, i, HexOf(v[i]), i + 1, HexOf(v[i + 1])]), Light2(v[i]) > Light2(v[i + 1]));
end;

{ Red when TyColorVariant returns the base for some case, or a percentage is out of order. }
procedure TColorVariantsTest.TestEachCaseGivesFiveDistinctRowsDarkerDownwards;
begin
  CheckRows('black', clBlack);
  CheckRows('very dark', Hex($0E2841));
  CheckRows('middle', Hex($156082));
  CheckRows('middle red', Hex($FF0000));
  CheckRows('very light', Hex($E8E8E8));
  CheckRows('white', clWhite);
end;

{ Red when the middle range's rows lose the base between them (three lighter, two darker). }
procedure TColorVariantsTest.TestTheMiddleRangeHasThreeLighterAndTwoDarkerRows;
var base: TColor; i: Integer;
begin
  base := Hex($156082);
  for i := 1 to 3 do
    AssertTrue('row ' + IntToStr(i) + ' lighter', Light2(TyColorVariant(base, i)) > Light2(base));
  for i := 4 to 5 do
    AssertTrue('row ' + IntToStr(i) + ' darker', Light2(TyColorVariant(base, i)) < Light2(base));
  { Black and very dark: all lighter; very light and white: all darker. }
  for i := 1 to 5 do
  begin
    AssertTrue('black lighter', Light2(TyColorVariant(clBlack, i)) > 0);
    AssertTrue('very dark lighter', Light2(TyColorVariant(Hex($0E2841), i)) > Light2(Hex($0E2841)));
    AssertTrue('very light darker', Light2(TyColorVariant(Hex($E8E8E8), i)) < Light2(Hex($E8E8E8)));
    AssertTrue('white darker', Light2(TyColorVariant(clWhite, i)) < 510);
  end;
end;

{ Red when lighter/darker stop keeping hue and saturation, or the percentages change. }
procedure TColorVariantsTest.TestMidRedRows;
var red: TColor;
begin
  red := Hex($FF0000);
  AssertEquals('row 1 lighter 80%', HexOf(Hex($FFCCCC)), HexOf(TyColorVariant(red, 1)));
  AssertEquals('row 2 lighter 60%', HexOf(Hex($FF9999)), HexOf(TyColorVariant(red, 2)));
  AssertEquals('row 3 lighter 40%', HexOf(Hex($FF6666)), HexOf(TyColorVariant(red, 3)));
  AssertEquals('row 4 darker 25%', HexOf(Hex($BF0000)), HexOf(TyColorVariant(red, 4)));
  AssertTrue('row 5 darker 50% (' + HexOf(TyColorVariant(red, 5)) + ')',
    Near(TyColorVariant(red, 5), Hex($800000), 1));
end;

{ Red when white or black fall into another case than their own. }
procedure TColorVariantsTest.TestWhiteAndBlackFirstRows;
begin
  AssertEquals('white row 1 darker 5%', HexOf(Hex($F2F2F2)), HexOf(TyColorVariant(clWhite, 1)));
  AssertTrue('black row 1 lighter 50% (' + HexOf(TyColorVariant(clBlack, 1)) + ')',
    Near(TyColorVariant(clBlack, 1), Hex($7F7F7F), 1));
  AssertTrue('white row 5 darker 50%', Near(TyColorVariant(clWhite, 5), Hex($7F7F7F), 1));
  AssertTrue('black row 5 lighter 5%', Near(TyColorVariant(clBlack, 5), Hex($0D0D0D), 1));
end;

{ Red when L = 0.2 or L = 0.8 is taken for very dark / very light (the table says 0.2 <= L <= 0.8). }
procedure TColorVariantsTest.TestTheBoundariesBelongToTheMiddle;
begin
  AssertTrue('#333333 row 5 is darker (middle)', Light2(TyColorVariant(Hex($333333), 5)) < Light2(Hex($333333)));
  AssertTrue('#CCCCCC row 1 is lighter (middle)', Light2(TyColorVariant(Hex($CCCCCC), 1)) > Light2(Hex($CCCCCC)));
  AssertTrue('#323232 row 5 is lighter (very dark)', Light2(TyColorVariant(Hex($323232), 5)) > Light2(Hex($323232)));
  AssertTrue('#CDCDCD row 1 is darker (very light)', Light2(TyColorVariant(Hex($CDCDCD), 1)) < Light2(Hex($CDCDCD)));
end;

{ Red when row 0 stops being the base, or a row outside 1..5 invents a colour. }
procedure TColorVariantsTest.TestRowZeroAndRowsOutsideAreTheBase;
var base: TColor;
begin
  base := Hex($156082);
  AssertEquals('row 0', HexOf(base), HexOf(TyColorVariant(base, 0)));
  AssertEquals('row 6', HexOf(base), HexOf(TyColorVariant(base, 6)));
  AssertEquals('row -1', HexOf(base), HexOf(TyColorVariant(base, -1)));
  AssertEquals('row 0 has no name', '', TyColorVariantName(base, 0));
  AssertEquals('row 6 has no name', '', TyColorVariantName(base, 6));
end;

{ Red when a name does not follow its row's percentage, or says lighter for darker. }
procedure TColorVariantsTest.TestNamesPerCase;
begin
  AssertEquals('black 1', 'Lighter 50%', TyColorVariantName(clBlack, 1));
  AssertEquals('black 5', 'Lighter 5%', TyColorVariantName(clBlack, 5));
  AssertEquals('very dark 1', 'Lighter 90%', TyColorVariantName(Hex($0E2841), 1));
  AssertEquals('very dark 5', 'Lighter 10%', TyColorVariantName(Hex($0E2841), 5));
  AssertEquals('middle 1', 'Lighter 80%', TyColorVariantName(Hex($FF0000), 1));
  AssertEquals('middle 3', 'Lighter 40%', TyColorVariantName(Hex($FF0000), 3));
  AssertEquals('middle 4', 'Darker 25%', TyColorVariantName(Hex($FF0000), 4));
  AssertEquals('middle 5', 'Darker 50%', TyColorVariantName(Hex($FF0000), 5));
  AssertEquals('very light 1', 'Darker 10%', TyColorVariantName(Hex($E8E8E8), 1));
  AssertEquals('very light 5', 'Darker 90%', TyColorVariantName(Hex($E8E8E8), 5));
  AssertEquals('white 1', 'Darker 5%', TyColorVariantName(clWhite, 1));
  AssertEquals('white 5', 'Darker 50%', TyColorVariantName(clWhite, 5));
end;

{ Red when clDefault, clNone or a system colour is turned into an RGB colour (black, mostly). }
procedure TColorVariantsTest.TestSentinelsAndSystemColoursComeBackUnchanged;
var i: Integer;
begin
  for i := 0 to 5 do
  begin
    AssertTrue('clDefault row ' + IntToStr(i), TyColorVariant(clDefault, i) = clDefault);
    AssertTrue('clNone row ' + IntToStr(i), TyColorVariant(clNone, i) = clNone);
    AssertTrue('clBtnFace row ' + IntToStr(i), TyColorVariant(clBtnFace, i) = clBtnFace);
    AssertEquals('clDefault has no name', '', TyColorVariantName(clDefault, i));
    AssertEquals('clNone has no name', '', TyColorVariantName(clNone, i));
    AssertEquals('clBtnFace has no name', '', TyColorVariantName(clBtnFace, i));
  end;
end;

initialization
  RegisterTest(TColorVariantsTest);
end.
