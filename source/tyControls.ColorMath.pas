unit tyControls.ColorMath;
{$mode objfpc}{$H+}
interface
uses SysUtils, Types, Graphics, tyControls.Types;

procedure TyRGBToHSV(AColor: TTyColor; out H, S, V: Single);
function  TyHSVToRGB(H, S, V: Single; AAlpha: Byte = 255): TTyColor;
procedure TyRGBToCMYK(AColor: TTyColor; out C, M, Y, K: Single);
function  TyCMYKToRGB(C, M, Y, K: Single; AAlpha: Byte = 255): TTyColor;
function  TyColorToHex(AColor: TTyColor; AIncludeAlpha: Boolean = True): string;
function  TyColorFromLCL(AColor: TColor; AAlpha: Byte = 255): TTyColor;
function  TyHSVAreaToSV(const APoint: TPoint; const ARect: TRect): TPointF;
function  TyHueBarToH(AY: Integer; const ARect: TRect): Single;

{ The colour in row ARow (1..5) under a base colour in an Office-style theme block: hue and
  saturation kept, HSL lightness moved toward white ("lighter p%": L + (1 - L) * p) or toward
  black ("darker p%": L * (1 - p)). Which rows are lighter and which darker depends on the
  base's lightness L:
    L = 0 (black)          lighter 50, 35, 25, 15, 5
    0 < L < 0.2            lighter 90, 75, 50, 25, 10
    0.2 <= L <= 0.8        lighter 80, 60, 40; darker 25, 50
    0.8 < L < 1            darker 10, 25, 50, 75, 90
    L = 1 (white)          darker 5, 15, 25, 35, 50
  Row 0, a row outside 1..5, clDefault, clNone and system colours come back unchanged. }
function TyColorVariant(ABase: TColor; ARow: Integer): TColor;
{ What that row is called, for a hint: 'Lighter 40%', 'Darker 25%' (resource strings). '' for
  row 0, a row outside 1..5, and a colour TyColorVariant leaves unchanged. }
function TyColorVariantName(ABase: TColor; ARow: Integer): string;

implementation
uses Math, tyControls.StrConsts;

function ClampF(X, Lo, Hi: Single): Single;
begin
  if X < Lo then Result := Lo
  else if X > Hi then Result := Hi
  else Result := X;
end;

procedure TyRGBToHSV(AColor: TTyColor; out H, S, V: Single);
var
  r, g, b, mx, mn, d: Single;
begin
  r := TyRedOf(AColor) / 255;
  g := TyGreenOf(AColor) / 255;
  b := TyBlueOf(AColor) / 255;
  mx := Max(r, Max(g, b));
  mn := Min(r, Min(g, b));
  d := mx - mn;
  V := mx;
  if mx = 0 then
    S := 0
  else
    S := d / mx;
  if d = 0 then
    H := 0
  else begin
    if mx = r then
      H := 60 * ((g - b) / d)
    else if mx = g then
      H := 60 * (((b - r) / d) + 2)
    else
      H := 60 * (((r - g) / d) + 4);
    if H < 0 then
      H := H + 360;
  end;
end;

function TyHSVToRGB(H, S, V: Single; AAlpha: Byte): TTyColor;
var
  c, x, m, r1, g1, b1, hp: Single;
  seg: Integer;
begin
  H := H - Floor(H / 360) * 360;          // normalize to [0,360)
  S := ClampF(S, 0, 1);
  V := ClampF(V, 0, 1);
  c := V * S;
  hp := H / 60;
  hp := hp - 2 * Floor(hp / 2);           // hp = (H/60) mod 2, in [0,2)
  x := c * (1 - Abs(hp - 1));
  m := V - c;
  seg := Trunc(H / 60) mod 6;
  case seg of
    0: begin r1 := c; g1 := x; b1 := 0; end;
    1: begin r1 := x; g1 := c; b1 := 0; end;
    2: begin r1 := 0; g1 := c; b1 := x; end;
    3: begin r1 := 0; g1 := x; b1 := c; end;
    4: begin r1 := x; g1 := 0; b1 := c; end;
  else
    begin r1 := c; g1 := 0; b1 := x; end;
  end;
  Result := TyRGBA(Round((r1 + m) * 255), Round((g1 + m) * 255), Round((b1 + m) * 255), AAlpha);
end;

procedure TyRGBToCMYK(AColor: TTyColor; out C, M, Y, K: Single);
var
  r, g, b: Single;
begin
  r := TyRedOf(AColor) / 255;
  g := TyGreenOf(AColor) / 255;
  b := TyBlueOf(AColor) / 255;
  K := 1 - Max(r, Max(g, b));
  if K >= 1 then begin
    C := 0; M := 0; Y := 0;
  end else begin
    C := (1 - r - K) / (1 - K);
    M := (1 - g - K) / (1 - K);
    Y := (1 - b - K) / (1 - K);
  end;
end;

function TyCMYKToRGB(C, M, Y, K: Single; AAlpha: Byte): TTyColor;
var
  kk: Single;
begin
  kk := ClampF(K, 0, 1);
  Result := TyRGBA(
    Round(255 * (1 - ClampF(C, 0, 1)) * (1 - kk)),
    Round(255 * (1 - ClampF(M, 0, 1)) * (1 - kk)),
    Round(255 * (1 - ClampF(Y, 0, 1)) * (1 - kk)),
    AAlpha);
end;

function TyColorToHex(AColor: TTyColor; AIncludeAlpha: Boolean): string;
begin
  // RGBA order (alpha LAST) to match TyParseColor
  if AIncludeAlpha then
    Result := Format('#%.2x%.2x%.2x%.2x',
      [TyRedOf(AColor), TyGreenOf(AColor), TyBlueOf(AColor), TyAlphaOf(AColor)])
  else
    Result := Format('#%.2x%.2x%.2x',
      [TyRedOf(AColor), TyGreenOf(AColor), TyBlueOf(AColor)]);
end;

function TyColorFromLCL(AColor: TColor; AAlpha: Byte): TTyColor;
var
  r, g, b: Byte;
begin
  RedGreenBlue(ColorToRGB(AColor), r, g, b);   // ColorToRGB resolves system colors
  Result := TyRGBA(r, g, b, AAlpha);
end;

function TyHSVAreaToSV(const APoint: TPoint; const ARect: TRect): TPointF;
var
  w, h: Integer;
begin
  w := ARect.Right - ARect.Left;
  h := ARect.Bottom - ARect.Top;
  if w <= 0 then Result.X := 0
  else Result.X := ClampF((APoint.X - ARect.Left) / w, 0, 1);
  if h <= 0 then Result.Y := 0
  else Result.Y := ClampF(1 - (APoint.Y - ARect.Top) / h, 0, 1);
end;

function TyHueBarToH(AY: Integer; const ARect: TRect): Single;
var
  h: Integer;
begin
  h := ARect.Bottom - ARect.Top;
  if h <= 0 then Result := 0
  else Result := ClampF((AY - ARect.Top) / h, 0, 1) * 360;
end;

{ ---- theme-colour variants ---- }

const
  { Percent per row; positive = lighter, negative = darker. }
  CVariantBlack:     array[1..5] of Integer = (50, 35, 25, 15, 5);
  CVariantVeryDark:  array[1..5] of Integer = (90, 75, 50, 25, 10);
  CVariantMiddle:    array[1..5] of Integer = (80, 60, 40, -25, -50);
  CVariantVeryLight: array[1..5] of Integer = (-10, -25, -50, -75, -90);
  CVariantWhite:     array[1..5] of Integer = (-5, -15, -25, -35, -50);

{ The row's percentage for ABase, 0 when the row has none (row 0, outside 1..5, not an RGB
  colour). The case is chosen on max + min of the channels (HSL lightness times 510), in
  integers, so 0.2 and 0.8 themselves fall in the middle exactly. }
function VariantPercent(ABase: TColor; ARow: Integer): Integer;
var
  r, g, b: Byte;
  l2: Integer;
begin
  Result := 0;
  if (ARow < 1) or (ARow > 5) then Exit;
  { clDefault, clNone, system colours: not a colour to vary. }
  if (ABase and TColor($FF000000)) <> 0 then Exit;
  RedGreenBlue(ABase, r, g, b);
  l2 := Max(r, Max(g, b)) + Min(r, Min(g, b));
  if l2 = 0 then Result := CVariantBlack[ARow]
  else if l2 = 510 then Result := CVariantWhite[ARow]
  else if l2 * 5 < 510 then Result := CVariantVeryDark[ARow]       // L < 0.2
  else if l2 * 5 > 4 * 510 then Result := CVariantVeryLight[ARow]  // L > 0.8
  else Result := CVariantMiddle[ARow];
end;

function TyColorVariant(ABase: TColor; ARow: Integer): TColor;
var
  pct: Integer;
  r, g, b: Double;
  mx, mn, d, h, s, l, c, x, m, hp: Double;
  seg: Integer;
  rb, gb, bb: Byte;
begin
  pct := VariantPercent(ABase, ARow);
  if pct = 0 then Exit(ABase);
  RedGreenBlue(ABase, rb, gb, bb);
  r := rb / 255; g := gb / 255; b := bb / 255;
  mx := Max(r, Max(g, b));
  mn := Min(r, Min(g, b));
  d := mx - mn;
  l := (mx + mn) / 2;
  if d = 0 then
  begin
    h := 0; s := 0;
  end
  else
  begin
    s := d / (1 - Abs(2 * l - 1));
    if mx = r then h := 60 * ((g - b) / d)
    else if mx = g then h := 60 * (((b - r) / d) + 2)
    else h := 60 * (((r - g) / d) + 4);
    if h < 0 then h := h + 360;
  end;
  if pct > 0 then
    l := l + (1 - l) * (pct / 100)
  else
    l := l * (1 + pct / 100);
  { HSL back to RGB. }
  c := (1 - Abs(2 * l - 1)) * s;
  hp := h / 60;
  x := c * (1 - Abs(hp - 2 * Floor(hp / 2) - 1));
  m := l - c / 2;
  seg := Trunc(hp) mod 6;
  case seg of
    0: begin r := c; g := x; b := 0; end;
    1: begin r := x; g := c; b := 0; end;
    2: begin r := 0; g := c; b := x; end;
    3: begin r := 0; g := x; b := c; end;
    4: begin r := x; g := 0; b := c; end;
  else
    begin r := c; g := 0; b := x; end;
  end;
  Result := RGBToColor(
    EnsureRange(Round((r + m) * 255), 0, 255),
    EnsureRange(Round((g + m) * 255), 0, 255),
    EnsureRange(Round((b + m) * 255), 0, 255));
end;

function TyColorVariantName(ABase: TColor; ARow: Integer): string;
var
  pct: Integer;
begin
  pct := VariantPercent(ABase, ARow);
  if pct > 0 then
    Result := Format(rsColorVariantLighter, [pct])
  else if pct < 0 then
    Result := Format(rsColorVariantDarker, [-pct])
  else
    Result := '';
end;

end.
