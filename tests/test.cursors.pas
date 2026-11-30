unit test.cursors;

{$mode objfpc}{$H+}

{ #291: the package's own cursors (tyControls.Cursors) - the row's, the column's and the cell's
  arrows over a table. The drawing step at 100 % and 200 %: an arrow that points where it must
  (its hot spot an opaque pixel at the tip, its mass behind the tip), neither empty nor full,
  the row's white inside a dark outline, the other two dark inside a light one. Then the
  cursors themselves: made by the widgetset with the image and the hot spot, put into
  Screen.Cursors once, under the package's ids. }

interface

uses
  Classes, SysUtils, Types, Math, Controls, Forms, LCLType, LCLIntf,
  {$IFDEF LCLWin32}Windows,{$ENDIF}
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes, tyControls.Cursors;

type
  TTyCursorsTest = class(TTestCase)
  private
    procedure CheckArrow(AKind: TTyCursorKind; AScale: Single);
  protected
    procedure SetUp; override;
  published
    procedure TestTheRowArrowPointsUpAndRight;
    procedure TestTheColumnArrowPointsDown;
    procedure TestTheCellArrowPointsUpAndRight;
    procedure TestTheIdsAreTheirOwnAndRegisteredOnce;
    {$IFDEF LCLWin32}
    procedure TestTheCursorShowsTheImageAtItsHotSpot;
    {$ENDIF}
  end;

implementation

const
  KindName: array[TTyCursorKind] of string = ('row', 'column', 'cell');

procedure TTyCursorsTest.SetUp;
begin
  inherited SetUp;
  // the widgetset makes the cursors (an LCL program's start does this)
  Forms.Application.Initialize;
end;

function Lum(const P: TBGRAPixel): Integer;
begin
  Result := (P.red * 30 + P.green * 59 + P.blue * 11) div 100;
end;

procedure TTyCursorsTest.CheckArrow(AKind: TTyCursorKind; AScale: Single);
var
  b: TBGRABitmap;
  hot: TPoint;
  x, y, n, opaque, edgeN, innerN: Integer;
  sx, sy, sw, edgeL, innerL: Double;
  p: TBGRAPixel;
  msg: string;
  isEdge: Boolean;

  function AlphaAt(AX, AY: Integer): Integer;
  begin
    if (AX < 0) or (AY < 0) or (AX >= b.Width) or (AY >= b.Height) then Exit(0);
    Result := b.GetPixel(AX, AY).alpha;
  end;

  function ClearWithin(AX, AY, AR: Integer): Boolean;
  var
    i, j: Integer;
  begin
    Result := True;
    for j := AY - AR to AY + AR do
      for i := AX - AR to AX + AR do
        if AlphaAt(i, j) < 128 then Exit;
    Result := False;
  end;

begin
  msg := Format('%s at %g', [KindName[AKind], AScale]);
  b := TyDrawCursor(AKind, AScale, hot);
  try
    AssertTrue(msg + ': the image is the cursor''s size',
      (b.Width >= Round(32 * AScale)) and (b.Height = b.Width));
    // the hot spot: an opaque pixel, the arrow's tip - nothing of the arrow lies beyond it
    AssertTrue(Format('%s: the hot spot %d,%d is opaque (alpha %d)', [msg, hot.X, hot.Y,
      AlphaAt(hot.X, hot.Y)]), AlphaAt(hot.X, hot.Y) >= 160);
    n := b.Width * b.Height;
    opaque := 0;
    sx := 0;
    sy := 0;
    sw := 0;
    edgeL := 0;
    innerL := 0;
    edgeN := 0;
    innerN := 0;
    for y := 0 to b.Height - 1 do
      for x := 0 to b.Width - 1 do
      begin
        p := b.GetPixel(x, y);
        if p.alpha = 0 then Continue;
        sx := sx + x * p.alpha;
        sy := sy + y * p.alpha;
        sw := sw + p.alpha;
        if p.alpha < 250 then Continue;
        Inc(opaque);
        case AKind of
          tckSelectRow:
            AssertTrue(Format('%s: nothing right of or above the tip (%d,%d)', [msg, x, y]),
              (x <= hot.X + 1) and (y >= hot.Y - 1));
          tckSelectColumn:
            AssertTrue(Format('%s: nothing below the tip (%d,%d)', [msg, x, y]),
              y <= hot.Y + 1 + Round(AScale));
          tckSelectCell:
            AssertTrue(Format('%s: nothing right of or above the tip (%d,%d)', [msg, x, y]),
              (x <= hot.X + 1 + Round(AScale)) and (y >= hot.Y - 1 - Round(AScale)));
        end;
        { A pixel of the rim: next to one that is (nearly) clear. Of the inside: none within
          the outline's width and one more (the outline is Round(scale) pixels). }
        isEdge := (AlphaAt(x - 1, y) < 128) or (AlphaAt(x + 1, y) < 128) or
          (AlphaAt(x, y - 1) < 128) or (AlphaAt(x, y + 1) < 128);
        if isEdge then
        begin
          edgeL := edgeL + Lum(p);
          Inc(edgeN);
        end
        else if ClearWithin(x, y, Max(1, Round(AScale)) + 1) then
          // (between the two: the outline's inner pixels, or the anti-aliased seam)
        else
        begin
          innerL := innerL + Lum(p);
          Inc(innerN);
        end;
      end;
    // not empty, not full
    AssertTrue(Format('%s: something is drawn (%d opaque pixels)', [msg, opaque]),
      opaque >= Round(40 * AScale * AScale));
    AssertTrue(Format('%s: not the whole square (%d of %d)', [msg, opaque, n]), opaque < n div 3);
    // the mass: behind the tip
    sx := sx / sw;
    sy := sy / sw;
    case AKind of
      tckSelectRow, tckSelectCell:
      begin
        AssertTrue(Format('%s: the arrow lies left of its tip (%.1f < %d)', [msg, sx, hot.X]),
          sx < hot.X - 2 * AScale);
        AssertTrue(Format('%s: the arrow lies below its tip (%.1f > %d)', [msg, sy, hot.Y]),
          sy > hot.Y + 2 * AScale);
      end;
      tckSelectColumn:
      begin
        AssertTrue(Format('%s: the arrow lies above its tip (%.1f < %d)', [msg, sy, hot.Y]),
          sy < hot.Y - 2 * AScale);
        AssertTrue(Format('%s: straight above it (%.1f ~ %d)', [msg, sx, hot.X]),
          Abs(sx - (hot.X + 0.5)) <= 1);
      end;
    end;
    // the colours: inside and around
    AssertTrue(msg + ': a rim', edgeN > 0);
    AssertTrue(msg + ': an inside', innerN > 0);
    edgeL := edgeL / edgeN;
    innerL := innerL / innerN;
    if AKind = tckSelectRow then
    begin
      AssertTrue(Format('%s: light inside (%.0f)', [msg, innerL]), innerL > 200);
      AssertTrue(Format('%s: dark around (%.0f)', [msg, edgeL]), edgeL < 60);
    end
    else
    begin
      AssertTrue(Format('%s: dark inside (%.0f)', [msg, innerL]), innerL < 60);
      AssertTrue(Format('%s: light around (%.0f)', [msg, edgeL]), edgeL > 200);
    end;
  finally
    b.Free;
  end;
end;

procedure TTyCursorsTest.TestTheRowArrowPointsUpAndRight;
begin
  CheckArrow(tckSelectRow, 1);
  CheckArrow(tckSelectRow, 2);
end;

procedure TTyCursorsTest.TestTheColumnArrowPointsDown;
begin
  CheckArrow(tckSelectColumn, 1);
  CheckArrow(tckSelectColumn, 2);
end;

procedure TTyCursorsTest.TestTheCellArrowPointsUpAndRight;
begin
  CheckArrow(tckSelectCell, 1);
  CheckArrow(tckSelectCell, 2);
end;

procedure TTyCursorsTest.TestTheIdsAreTheirOwnAndRegisteredOnce;
var
  k: TTyCursorKind;
  h: array[TTyCursorKind] of HCURSOR;
begin
  for k := Low(TTyCursorKind) to High(TTyCursorKind) do
  begin
    // the package's id, outside the LCL's own (crLow..crHigh) and an application's (> 0)
    AssertEquals(KindName[k] + ': its id', Ord(CTyCursorIds[k]), Ord(TyCursor(k)));
    AssertTrue(KindName[k] + ': below the LCL''s', CTyCursorIds[k] < crLow);
    h[k] := Screen.Cursors[CTyCursorIds[k]];
    AssertTrue(KindName[k] + ': a cursor is there', h[k] <> 0);
    AssertTrue(KindName[k] + ': not the default one', h[k] <> Screen.Cursors[crDefault]);
  end;
  AssertTrue('three cursors', (h[tckSelectRow] <> h[tckSelectColumn]) and
    (h[tckSelectRow] <> h[tckSelectCell]) and (h[tckSelectColumn] <> h[tckSelectCell]));
  // asked again: the same cursor - none made and put there again
  for k := Low(TTyCursorKind) to High(TTyCursorKind) do
  begin
    AssertEquals(KindName[k] + ': the same id', Ord(CTyCursorIds[k]), Ord(TyCursor(k)));
    AssertTrue(KindName[k] + ': the same cursor', h[k] = Screen.Cursors[CTyCursorIds[k]]);
  end;
end;

{$IFDEF LCLWin32}
function IsInside(B: TBGRABitmap; AKind: TTyCursorKind; AX, AY: Integer): Boolean;
var
  l: Integer;
begin
  Result := False;
  if (B.GetPixel(AX, AY).alpha < 255) or (B.GetPixel(AX - 1, AY).alpha < 255) or
     (B.GetPixel(AX + 1, AY).alpha < 255) or (B.GetPixel(AX, AY - 1).alpha < 255) or
     (B.GetPixel(AX, AY + 1).alpha < 255) then
    Exit;
  l := Lum(B.GetPixel(AX, AY));
  if AKind = tckSelectRow then Result := l > 215 else Result := l < 40;
end;

{ The cursor Windows got: its hot spot is the drawn one, and drawn by Windows over white and
  over black it shows the image - the alpha kept (the tip's pixel the image's colour, a pixel
  far from the arrow the ground's). }
procedure TTyCursorsTest.TestTheCursorShowsTheImageAtItsHotSpot;
var
  k: TTyCursorKind;
  b: TBGRABitmap;
  hot: TPoint;
  h: HCURSOR;
  info: Windows.TICONINFO;
  dc, mem: Windows.HDC;
  bm, old: Windows.HBITMAP;
  ground: Integer;
  c: COLORREF;
  want: TBGRAPixel;
  br: Windows.HBRUSH;
  r: Windows.TRect;
  inner: TPoint;
begin
  for k := Low(TTyCursorKind) to High(TTyCursorKind) do
  begin
    b := TyDrawCursor(k, 1, hot);
    try
      h := TyMakeCursor(b, hot);
      AssertTrue(KindName[k] + ': made', h <> 0);
      try
        FillChar(info, SizeOf(info), 0);
        AssertTrue(KindName[k] + ': its info', Windows.GetIconInfo(h, @info));
        if info.hbmColor <> 0 then Windows.DeleteObject(info.hbmColor);
        if info.hbmMask <> 0 then Windows.DeleteObject(info.hbmMask);
        AssertFalse(KindName[k] + ': a cursor, not an icon', info.fIcon);
        AssertEquals(KindName[k] + ': hot spot x', hot.X, Integer(info.xHotspot));
        AssertEquals(KindName[k] + ': hot spot y', hot.Y, Integer(info.yHotspot));
        // a pixel inside the arrow: opaque with opaque neighbours, the inside's colour
        inner := Types.Point(-1, -1);
        for ground := 0 to b.Width * b.Height - 1 do
          if (inner.X < 0) and IsInside(b, k, ground mod b.Width, ground div b.Width) then
            inner := Types.Point(ground mod b.Width, ground div b.Width);
        AssertTrue(KindName[k] + ': an inside pixel', inner.X >= 0);
        want := b.GetPixel(inner.X, inner.Y);
        dc := Windows.GetDC(0);
        mem := Windows.CreateCompatibleDC(dc);
        bm := Windows.CreateCompatibleBitmap(dc, b.Width, b.Height);
        Windows.ReleaseDC(0, dc);
        old := Windows.SelectObject(mem, bm);
        try
          for ground := 0 to 1 do
          begin
            r := Classes.Rect(0, 0, b.Width, b.Height);
            if ground = 0 then br := Windows.CreateSolidBrush(RGB(255, 255, 255))
            else br := Windows.CreateSolidBrush(RGB(0, 0, 0));
            Windows.FillRect(mem, r, br);
            Windows.DeleteObject(br);
            AssertTrue(KindName[k] + ': drawn', Windows.DrawIconEx(mem, 0, 0, h, b.Width, b.Height,
              0, 0, DI_NORMAL));
            c := Windows.GetPixel(mem, inner.X, inner.Y);
            AssertTrue(Format('%s on %d: inside, the image''s colour (%d vs %d)',
              [KindName[k], ground, GetRValue(c), want.red]), Abs(GetRValue(c) - want.red) <= 8);
            // the corner opposite the arrow: the ground shows through
            c := Windows.GetPixel(mem, 0, b.Height - 1);
            AssertEquals(Format('%s on %d: clear around', [KindName[k], ground]),
              255 * (1 - ground), Integer(GetRValue(c)));
          end;
        finally
          Windows.SelectObject(mem, old);
          Windows.DeleteObject(bm);
          Windows.DeleteDC(mem);
        end;
      finally
        Windows.DestroyCursor(h);
      end;
    finally
      b.Free;
    end;
  end;
end;
{$ENDIF}

initialization
  RegisterTest(TTyCursorsTest);
end.
