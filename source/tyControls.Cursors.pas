unit tyControls.Cursors;

{$mode objfpc}{$H+}

{ The package's own mouse cursors: the arrows that say what a click selects, as Word shows
  them over a table - the row's (the ordinary arrow mirrored: white, a dark outline, pointing
  up and to the right), the column's (a small solid dark arrow pointing down) and the cell's
  (the same arrow pointing up and to the right). A grid or a list may show the same.

  Two steps. TyDrawCursor draws a kind at a scale into a 32-bit image with its hot spot - no
  window, no handle. TyMakeCursor makes a cursor of such an image the way the LCL makes one of
  a .cur file (TScreen.GetCursors, TCursorImage.HandleNeeded): a TCursorImage, whose handle
  every widgetset's CreateIconIndirect makes (Win32 and WinCE from a colour bitmap with alpha,
  GTK2 and GTK3 from a pixbuf, Qt from a pixmap, Cocoa an NSCursor of a 32-bit bitmap).
  TyCursor puts the cursor into Screen.Cursors on first use and answers its id. No
  conditional code.

  The ids. The LCL keeps -30..0 (crLow..crHigh) for its own cursors and has no call that hands
  out a free index; an application uses positive numbers (Delphi's convention, and the
  packages that come with Lazarus: VirtualTreeView 62..74, LazReport 11). The package takes a
  fixed block far below crLow, where neither reaches: -3001 and on.

  Who frees them: TScreen. Screen.Cursors[] owns what is put there - it destroys a handle that
  is replaced (TScreen.SetCursors -> DeleteCursor) and every one at the end
  (FreeWidgetSet -> TScreen.DestroyCursors). The package keeps no handle and frees none.

  The cursors are not themed: the solid arrows carry a light outline, so they show on a dark
  page as on a light one. They are made at the screen's scale (Screen.PixelsPerInch / 96) when
  first asked for. }

interface

uses
  Classes, SysUtils, Types, Math, Controls, Graphics, Forms, LCLType, LCLIntf, InterfaceBase,
  GraphType, IntfGraphics, FPImage, BGRABitmap, BGRABitmapTypes;

type
  TTyCursorKind = (
    tckSelectRow,     // the ordinary arrow mirrored: white, a dark outline, up and to the right
    tckSelectColumn,  // a small solid dark arrow pointing down
    tckSelectCell);   // a small solid dark arrow pointing up and to the right

const
  crTySelectRow = TCursor(-3001);
  crTySelectColumn = TCursor(-3002);
  crTySelectCell = TCursor(-3003);

  { The id of each kind in Screen.Cursors, and the stock cursor TyCursor answers where no
    cursor could be made (no widgetset yet, or the widgetset refused the image). }
  CTyCursorIds: array[TTyCursorKind] of TCursor = (crTySelectRow, crTySelectColumn, crTySelectCell);
  CTyCursorStock: array[TTyCursorKind] of TCursor = (crArrow, crUpArrow, crArrow);

{ AKind drawn at AScale (1 = 96 PPI): a new image (the caller frees it), square, transparent
  around the arrow; AHotSpot the pixel of the arrow's tip. }
function TyDrawCursor(AKind: TTyCursorKind; AScale: Single; out AHotSpot: TPoint): TBGRABitmap;

{ A cursor of AImage with AHotSpot, or 0 when the widgetset makes none. The caller owns the
  handle (give it to Screen.Cursors, which frees it). }
function TyMakeCursor(AImage: TBGRABitmap; const AHotSpot: TPoint): HCURSOR;

{ The scale the cursors are made at: the screen's (Screen.PixelsPerInch / 96), at least 1. }
function TyCursorScale: Single;

{ The id of AKind's cursor, made and put into Screen.Cursors the first time it is asked for
  (once); the stock cursor of CTyCursorStock where none can be made. }
function TyCursor(AKind: TTyCursorKind): TCursor;

implementation

var
  // the id each kind answers once it was asked for: 0 (crDefault) until then
  GIds: array[TTyCursorKind] of TCursor;

{ The shapes are pixel art, as the system's and Word's cursors are: a pixel is in a shape when
  its centre is (a pixel spans X..X+1), no anti-aliasing - an anti-aliased one-pixel outline
  turns grey along a slant, and a cursor is seen at its own size. }

type
  TPolyF = array of TPointF;

// (AX, AY) inside APoly, or on its edge
function InPoly(const APoly: TPolyF; AX, AY: Single): Boolean;
var
  i, j: Integer;
begin
  Result := False;
  j := High(APoly);
  for i := 0 to High(APoly) do
  begin
    if ((APoly[i].Y > AY) <> (APoly[j].Y > AY)) and
       (AX < (APoly[j].X - APoly[i].X) * (AY - APoly[i].Y) / (APoly[j].Y - APoly[i].Y) + APoly[i].X) then
      Result := not Result;
    j := i;
  end;
end;

// the distance from (AX, AY) to APoly's edge
function PolyDist(const APoly: TPolyF; AX, AY: Single): Single;
var
  i, j: Integer;
  dx, dy, t, d: Single;
begin
  Result := MaxSingle;
  j := High(APoly);
  for i := 0 to High(APoly) do
  begin
    dx := APoly[i].X - APoly[j].X;
    dy := APoly[i].Y - APoly[j].Y;
    if (dx = 0) and (dy = 0) then t := 0
    else t := Math.EnsureRange(((AX - APoly[j].X) * dx + (AY - APoly[j].Y) * dy) / (dx * dx + dy * dy), 0, 1);
    d := Hypot(AX - (APoly[j].X + t * dx), AY - (APoly[j].Y + t * dy));
    if d < Result then Result := d;
    j := i;
  end;
end;

// a pixel's centre in APoly, a hair's breadth counted in (a centre on the edge is in)
function PixelIn(const APoly: TPolyF; X, Y: Integer): Boolean;
begin
  Result := InPoly(APoly, X + 0.5, Y + 0.5) or (PolyDist(APoly, X + 0.5, Y + 0.5) < 0.001);
end;

{ The ordinary arrow (the stock one's outline: a vertical edge, a 45-degree edge, a tail),
  tip at the origin, pointing up and to the left; mirrored when AMirror. Units: pixels at 96
  PPI, on the centre line of the outline. }
const
  CArrow: array[0..6] of TPoint = (
    (X: 0; Y: 0), (X: 0; Y: 16), (X: 4; Y: 12), (X: 7; Y: 18), (X: 9; Y: 17), (X: 6; Y: 11),
    (X: 11; Y: 11));

procedure DrawRowArrow(B: TBGRABitmap; AScale: Single; out AHotSpot: TPoint);
var
  pts: TPolyF;
  i, w, x, y: Integer;
  tx, ty, s, d: Single;
begin
  s := AScale;
  // the outline: a whole number of pixels, its centre line on a pixel's centre (odd) or edge
  w := Math.Max(1, Round(s));
  { The tip in the top-right corner, as Word's (whose hot spot is the image's top-right pixel):
    on a pixel's centre for an odd outline, on a pixel's corner for an even one, so the vertical
    edge's outline covers whole pixels. The hot spot: the outline's pixel at the tip. }
  if w mod 2 = 1 then
  begin
    tx := B.Width - (w - 1) div 2 - 0.5;
    ty := (w - 1) div 2 + 0.5;
    AHotSpot := Point(Floor(tx), Floor(ty));
  end
  else
  begin
    tx := B.Width - w div 2;
    ty := w div 2;
    AHotSpot := Point(Round(tx) - 1, Round(ty) - 1);
  end;
  SetLength(pts, Length(CArrow));
  for i := 0 to High(CArrow) do
    pts[i] := PointF(tx - CArrow[i].X * s, ty + CArrow[i].Y * s);
  // the outline: the pixels within half its width of the centre line; inside them, white
  for y := 0 to B.Height - 1 do
    for x := 0 to B.Width - 1 do
    begin
      d := PolyDist(pts, x + 0.5, y + 0.5);
      if d <= w / 2 + 0.001 then B.SetPixel(x, y, BGRA(0, 0, 0))
      else if InPoly(pts, x + 0.5, y + 0.5) then B.SetPixel(x, y, BGRA(255, 255, 255));
    end;
end;

{ A small solid arrow, tip at ATip, pointing along (ADX, ADY) (a unit vector): a head AHeadLen
  long and twice AHalfHead wide, a shaft twice AHalfShaft wide, ALen in all; dark, inside a
  light outline AOutline pixels wide. }
procedure DrawSolidArrow(B: TBGRABitmap; const ATip: TPointF; ADX, ADY, AHeadLen, AHalfHead,
  AHalfShaft, ALen: Single; AOutline: Integer);
var
  pts: TPolyF;
  nx, ny: Single;
  dark: array of Boolean;
  x, y, i, j: Integer;
  near: Boolean;

  function At(A, Wd: Single): TPointF;
  begin
    // A back from the tip along the arrow, Wd across it
    Result := PointF(ATip.X - A * ADX + Wd * nx, ATip.Y - A * ADY + Wd * ny);
  end;

begin
  nx := -ADY;
  ny := ADX;
  SetLength(pts, 7);
  pts[0] := At(0, 0);
  pts[1] := At(AHeadLen, AHalfHead);
  pts[2] := At(AHeadLen, AHalfShaft);
  pts[3] := At(ALen, AHalfShaft);
  pts[4] := At(ALen, -AHalfShaft);
  pts[5] := At(AHeadLen, -AHalfShaft);
  pts[6] := At(AHeadLen, -AHalfHead);
  // the arrow dark; the light outline: every pixel within AOutline (either way) of it
  SetLength(dark, B.Width * B.Height);
  for y := 0 to B.Height - 1 do
    for x := 0 to B.Width - 1 do
    begin
      dark[y * B.Width + x] := PixelIn(pts, x, y);
      if dark[y * B.Width + x] then B.SetPixel(x, y, BGRA(0, 0, 0));
    end;
  for y := 0 to B.Height - 1 do
    for x := 0 to B.Width - 1 do
      if not dark[y * B.Width + x] then
      begin
        near := False;
        for j := Math.Max(0, y - AOutline) to Math.Min(B.Height - 1, y + AOutline) do
          for i := Math.Max(0, x - AOutline) to Math.Min(B.Width - 1, x + AOutline) do
            if dark[j * B.Width + i] then near := True;
        if near then B.SetPixel(x, y, BGRA(255, 255, 255));
      end;
end;

function TyDrawCursor(AKind: TTyCursorKind; AScale: Single; out AHotSpot: TPoint): TBGRABitmap;
var
  side, o, shaft, head: Integer;
  tip: TPointF;
begin
  if not (AScale >= 1) then AScale := 1;
  if AScale > 8 then AScale := 8;
  side := Ceil(32 * AScale - 0.001);
  Result := TBGRABitmap.Create(side, side, BGRAPixelTransparent);
  o := Math.Max(1, Round(AScale));
  case AKind of
    tckSelectRow:
      DrawRowArrow(Result, AScale, AHotSpot);
    tckSelectColumn:
    begin
      { Word's: 7 pixels wide, 10 high at 96 PPI, a shaft 3 wide, a triangular head 4 high.
        Whole pixels, so the edges fall on pixel edges: the tip on a pixel row's lower edge,
        across on a pixel's centre (odd shaft) or edge (even). }
      shaft := Math.Max(3, Round(3 * AScale));
      head := shaft + 2 * Math.Max(2, Round(2 * AScale));
      tip.X := side div 2 + 0.5 * (shaft mod 2);
      tip.Y := Math.Max(10, Round(10 * AScale)) + 2 * o;
      DrawSolidArrow(Result, tip, 0, 1, Math.Max(4, Round(4 * AScale)), head / 2, shaft / 2,
        Math.Max(10, Round(10 * AScale)), o);
      // the hot spot: the arrow's lowest pixel (an even shaft's point is two pixels wide)
      AHotSpot := Point(Ceil(tip.X) - 1, Round(tip.Y) - 1);
      while (AHotSpot.Y > 0) and ((Result.GetPixel(AHotSpot.X, AHotSpot.Y).alpha = 0) or
        (Result.GetPixel(AHotSpot.X, AHotSpot.Y).red <> 0)) do
        Dec(AHotSpot.Y);
    end;
    tckSelectCell:
    begin
      { Word's: about 8 by 8 pixels at 96 PPI, a head whose sides run along the top and the
        right (a square corner at the tip, 6 pixels each way), a short diagonal shaft. The tip
        on a pixel's top-right corner, so the head's sides fall on pixel edges. }
      tip.X := side - 2 * o;
      tip.Y := 2 * o;
      DrawSolidArrow(Result, tip, Sqrt(0.5), -Sqrt(0.5), 6 * AScale * Sqrt(0.5),
        6 * AScale * Sqrt(0.5), 1.5 * AScale, 10 * AScale, o);
      AHotSpot := Point(Round(tip.X) - 1, Round(tip.Y));
    end;
  end;
end;

function TyMakeCursor(AImage: TBGRABitmap; const AHotSpot: TPoint): HCURSOR;
var
  intf: TLazIntfImage;
  bmp: TBitmap;
  cur: TCursorImage;
  x, y: Integer;
  p: TBGRAPixel;
  c: TFPColor;
begin
  Result := 0;
  if (WidgetSet = nil) or (AImage = nil) or (AImage.Width <= 0) or (AImage.Height <= 0) then
    Exit;
  intf := nil;
  bmp := nil;
  cur := nil;
  try
    try
      // a 32-bit image with alpha, as the widgetset takes one (no mask: the alpha is it)
      intf := TLazIntfImage.Create(0, 0);
      intf.DataDescription := QueryDescription([riqfRGB, riqfAlpha], AImage.Width, AImage.Height);
      for y := 0 to AImage.Height - 1 do
        for x := 0 to AImage.Width - 1 do
        begin
          p := AImage.GetPixel(x, y);
          c.Red := p.red * $101;
          c.Green := p.green * $101;
          c.Blue := p.blue * $101;
          c.Alpha := p.alpha * $101;
          intf.Colors[x, y] := c;
        end;
      bmp := TBitmap.Create;
      bmp.LoadFromIntfImage(intf);
      cur := TCursorImage.Create;
      cur.Assign(bmp);
      cur.HotSpot := AHotSpot;
      Result := cur.ReleaseHandle;
    except
      Result := 0;
    end;
  finally
    cur.Free;
    bmp.Free;
    intf.Free;
  end;
end;

function TyCursorScale: Single;
begin
  Result := 1;
  if (Screen <> nil) and (Screen.PixelsPerInch > 96) then Result := Screen.PixelsPerInch / 96;
end;

function TyCursor(AKind: TTyCursorKind): TCursor;
var
  img: TBGRABitmap;
  hot: TPoint;
  h: HCURSOR;
begin
  if GIds[AKind] <> crDefault then Exit(GIds[AKind]);
  Result := CTyCursorStock[AKind];
  // (no widgetset yet: the stock cursor now, the made one once there is)
  if (Screen = nil) or (WidgetSet = nil) then Exit;
  img := TyDrawCursor(AKind, TyCursorScale, hot);
  try
    h := TyMakeCursor(img, hot);
  finally
    img.Free;
  end;
  if h <> 0 then
  begin
    // Screen owns it from here
    Screen.Cursors[CTyCursorIds[AKind]] := h;
    Result := CTyCursorIds[AKind];
  end;
  GIds[AKind] := Result;
end;

end.
