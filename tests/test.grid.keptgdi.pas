unit test.grid.keptgdi;
{$mode objfpc}{$H+}

{ #252: the texts a grid keeps hold no GDI objects.

  A grid keeps the text of every cell it has drawn, laid out and rendered, so that scrolling
  back to it costs a copy and not a rendering. It kept each as a TBGRABitmap, and on Windows a
  TBGRABitmap is a DIB section: a GDI object, of which a process may hold 10 000. One grid may
  keep 8192 texts. Two grids scrolled for half a minute, or one grid in an application that has
  other uses for GDI, and CreateDIBSection had nothing left to give: the paint raised
  EOutOfMemory, with memory to spare.

  What is counted here is what Windows counts, GetGuiResources, before and after a grid has
  drawn and kept some hundreds of texts. Elsewhere a bitmap is not a system object and there is
  nothing to count; the second test, that a kept text is laid down as it was drawn, holds
  everywhere. }

interface

uses
  {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  Classes, SysUtils, Types, Forms, Controls, Graphics, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, test.devicescale.support,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Painter,
  tyControls.Columns, tyControls.Grid;

type
  TGridKeptTextTest = class(TTestCase)
  private
    FForm: TForm;
    function NewGrid(ARows: Integer): TTyStringGrid;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure WhatIsKeptIsEveryPixelWhereItWas;
    procedure TheTextsAGridKeepsHoldNoGdiObjects;
    procedure ScrollingOnKeepsMoreTextsAndStillNone;
    procedure AKeptTextIsLaidDownAsItWasDrawn;
    procedure DroppingTheKeptTextsGivesTheirMemoryBack;
  end;

implementation

type
  TGridAcc = class(TTyStringGrid);

const
  CCols = 12;

{$IFDEF MSWINDOWS}
function GdiObjects: Integer;
begin
  Result := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
end;
{$ENDIF}

procedure TGridKeptTextTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 940, 460);
end;

procedure TGridKeptTextTest.TearDown;
begin
  FForm.Free;
end;

function TGridKeptTextTest.NewGrid(ARows: Integer): TTyStringGrid;
var
  r, c: Integer;
  col: TTyColumn;
begin
  Result := TTyStringGrid.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 900, 400);
  for c := 0 to CCols - 1 do
  begin
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'col ' + IntToStr(c);
    col.Width := 72;
  end;
  Result.BeginUpdate;
  try
    Result.RowCount := ARows;
    for r := 0 to ARows - 1 do
      for c := 0 to CCols - 1 do
        Result.Cells[c, r] := Format('r%d c%d', [r, c]);   { no two alike: each is a text to keep }
  finally
    Result.EndUpdate;
  end;
end;

procedure TGridKeptTextTest.WhatIsKeptIsEveryPixelWhereItWas;
const
  W = 7;
  H = 5;
var
  src: TBGRABitmap;
  kept: TBGRACustomBitmap;
  x, y: Integer;
  want, got: TBGRAPixel;

  { No two pixels alike, and no row or column the mirror of another. }
  function PixelAt(AX, AY: Integer): TBGRAPixel;
  begin
    Result := BGRA(10 + AX * 30, 20 + AY * 45, AX + AY * 7, 255 - AX - AY * 8);
  end;

begin
  { The entry is asked directly: the two paints of a grid both lay down what was kept, so a
    copy that turned every text upside down would show the same picture twice. And the
    bitmap is freed before the entry is read -- the entry holds its own pixels. }
  src := TBGRABitmap.Create(W, H);
  for y := 0 to H - 1 do
    for x := 0 to W - 1 do
      src.SetPixel(x, y, PixelAt(x, y));
  kept := TyKeptTextOf(src);
  src.Free;
  try
    AssertEquals('as wide', W, kept.Width);
    AssertEquals('as tall', H, kept.Height);
    for y := 0 to H - 1 do
      for x := 0 to W - 1 do
      begin
        want := PixelAt(x, y);
        got := kept.GetPixel(x, y);
        AssertTrue(Format('the pixel at %d,%d: red %d green %d blue %d alpha %d, drawn as %d %d %d %d',
          [x, y, got.red, got.green, got.blue, got.alpha, want.red, want.green, want.blue, want.alpha]),
          (got.red = want.red) and (got.green = want.green) and (got.blue = want.blue)
          and (got.alpha = want.alpha));
      end;
  finally
    kept.Free;
  end;
end;

procedure TGridKeptTextTest.TheTextsAGridKeepsHoldNoGdiObjects;
{$IFDEF MSWINDOWS}
var
  g: TTyStringGrid;
  before, after, kept: Integer;
begin
  g := NewGrid(200);
  before := GdiObjects;
  TyPaintOwnSurface(g, 1).Free;
  kept := TGridAcc(g).TextCacheCount;
  after := GdiObjects;
  AssertTrue(Format('precondition: the first paint kept the texts of the cells in view (%d)', [kept]),
    kept >= 100);
  { The paint has a few objects of its own to make -- the grid's surface, a font. A fifth of
    the texts is far more than that and far less than one each. }
  AssertTrue(Format('%d texts kept, and %d GDI objects more than before the paint', [kept, after - before]),
    after - before < kept div 5);
end;
{$ELSE}
begin
  { A bitmap is a system object on Windows alone. }
end;
{$ENDIF}

procedure TGridKeptTextTest.ScrollingOnKeepsMoreTextsAndStillNone;
{$IFDEF MSWINDOWS}
var
  g: TTyStringGrid;
  base, kept, page: Integer;
begin
  g := NewGrid(400);
  TyPaintOwnSurface(g, 1).Free;      { the paint's own objects are made by now }
  base := GdiObjects;
  for page := 1 to 8 do
  begin
    g.TopRow := page * 15;
    TyPaintOwnSurface(g, 1).Free;
  end;
  kept := TGridAcc(g).TextCacheCount;
  AssertTrue(Format('precondition: eight pages on, the grid keeps over a thousand texts (%d)', [kept]),
    kept > 1000);
  AssertTrue(Format('and holds %d GDI objects more than after its first paint', [GdiObjects - base]),
    GdiObjects - base < 20);
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure TGridKeptTextTest.AKeptTextIsLaidDownAsItWasDrawn;
var
  g: TTyStringGrid;
  first, again: TBGRABitmap;
  x, y, differ, kept: Integer;
  p, q: PBGRAPixel;
begin
  { The first paint draws each text and keeps it; the second finds every one of them kept. The
    two pictures are the same picture. }
  g := NewGrid(60);
  first := TyPaintOwnSurface(g, 1);
  again := nil;
  try
    kept := TGridAcc(g).TextCacheCount;
    AssertTrue('precondition: the first paint kept texts', kept >= 100);
    g.Invalidate;
    again := TyPaintOwnSurface(g, 1);
    AssertEquals('precondition: nothing new was kept by the second paint',
      kept, TGridAcc(g).TextCacheCount);
    AssertEquals('the two pictures are as wide', first.Width, again.Width);
    AssertEquals('and as tall', first.Height, again.Height);
    differ := 0;
    for y := 0 to first.Height - 1 do
    begin
      p := first.ScanLine[y];
      q := again.ScanLine[y];
      for x := 0 to first.Width - 1 do
        if (p[x].red <> q[x].red) or (p[x].green <> q[x].green) or (p[x].blue <> q[x].blue)
           or (p[x].alpha <> q[x].alpha) then Inc(differ);
    end;
    AssertEquals('pixels that differ between the first paint and the one from kept texts', 0, differ);
    { and the picture has words in it: the grid's ink is not its ground }
    differ := 0;
    for y := first.Height div 2 to first.Height div 2 + 40 do
    begin
      p := first.ScanLine[y];
      for x := 1 to first.Width - 1 do
        if (p[x].red <> p[x - 1].red) or (p[x].green <> p[x - 1].green) then Inc(differ);
    end;
    AssertTrue('precondition: the picture is not blank', differ > 200);
  finally
    first.Free;
    again.Free;
  end;
end;

procedure TGridKeptTextTest.DroppingTheKeptTextsGivesTheirMemoryBack;
var
  g: TTyStringGrid;
  page, kept: Integer;
  before, held, after: PtrUInt;
begin
  { The pixels are in memory of the entry's own now, so it is the entry that has to give it
    back. One paint first, and its texts dropped, so that what is measured is the kept texts
    and not what a first paint sets up once. }
  g := NewGrid(400);
  TyPaintOwnSurface(g, 1).Free;
  TGridAcc(g).ClearTextCache;
  before := GetFPCHeapStatus.CurrHeapUsed;
  for page := 0 to 8 do
  begin
    g.TopRow := page * 15;
    TyPaintOwnSurface(g, 1).Free;
  end;
  kept := TGridAcc(g).TextCacheCount;
  held := GetFPCHeapStatus.CurrHeapUsed;
  AssertTrue(Format('precondition: over a thousand texts are kept (%d)', [kept]), kept > 1000);
  AssertTrue(Format('precondition: they take memory -- %d bytes more than before', [Int64(held) - Int64(before)]),
    Int64(held) - Int64(before) > 2000000);
  TGridAcc(g).ClearTextCache;
  after := GetFPCHeapStatus.CurrHeapUsed;
  AssertEquals('none is kept any more', 0, TGridAcc(g).TextCacheCount);
  AssertTrue(Format('and the memory is back: %d bytes more than before, where the kept texts took %d',
    [Int64(after) - Int64(before), Int64(held) - Int64(before)]),
    Int64(after) - Int64(before) < (Int64(held) - Int64(before)) div 10);
end;

initialization
  RegisterTest(TGridKeptTextTest);
end.
