unit test.activityindicator.types;
{$mode objfpc}{$H+}
{ #455. TTyActivityIndicator's VCL indicator types, preset sizes, FrameDelay and
  IndicatorColor. }
interface
uses
  Classes, SysUtils, Types, Math, fpcunit, testregistry, Controls, Graphics, LCLType, LMessages,
  BGRABitmap, BGRABitmapTypes, tyControls.Types, tyControls.Controller,
  tyControls.ActivityIndicator;

type
  TActivityIndicatorTypesTest = class(TTestCase)
  published
    procedure TestDefaultsKeepTheOldArc;
    procedure TestFrameDelaySetsTheSpeed;
    procedure TestEachTypeHasItsOwnCycle;
    procedure TestRotatingSectorLevels;
    procedure TestSectorRingFillsThenEmpties;
    procedure TestRotatingLinesFade;
    procedure TestMomentumDotsAreSlowAtTheTop;
    procedure TestMomentumDotsGatherAndHide;
    procedure TestSteppedTypesStep;
    procedure TestEveryTickIsOneStep;
    procedure TestPresetSizeHoldsTheSquare;
    procedure TestPresetSizeFollowsTheDpi;
    procedure TestIndicatorColorIsAViewOfTheToken;
    procedure TestIndicatorColorPaintsTheLitPart;
    procedure TestTypeChangesThePicture;
  end;

implementation

procedure TActivityIndicatorTypesTest.TestDefaultsKeepTheOldArc;
var
  c: TTyActivityIndicator;
begin
  c := TTyActivityIndicator.Create(nil);
  try
    AssertTrue('arc', c.IndicatorType = aitArc);
    AssertTrue('custom size', c.IndicatorSize = aisCustom);
    AssertEquals('frame delay', 50, c.FrameDelay);
    AssertEquals('1.1 s a turn, as always', 1100, c.CycleMs);
    AssertEquals('32 wide', 32, c.Width);
    AssertEquals('colour not set', Integer(clDefault), Integer(c.IndicatorColor));
    c.AdvanceAnimation(550);
    AssertEquals('half a turn', 180.0, c.Angle, 1e-6);
  finally
    c.Free;
  end;
end;

procedure TActivityIndicatorTypesTest.TestFrameDelaySetsTheSpeed;
var
  c: TTyActivityIndicator;
begin
  c := TTyActivityIndicator.Create(nil);
  try
    c.FrameDelay := 25;
    AssertEquals('twice as fast', 550, c.CycleMs);
    c.AdvanceAnimation(275);
    AssertEquals('half a cycle', 0.5, c.Phase, 1e-9);
    c.FrameDelay := 100;
    AssertEquals('half as fast', 2200, c.CycleMs);
    c.AdvanceAnimation(1100);
    AssertEquals('wraps', 0.0, c.Phase, 1e-9);
    c.FrameDelay := 0;
    AssertEquals('0 is held at 1', 1, c.FrameDelay);
  finally
    c.Free;
  end;
end;

procedure TActivityIndicatorTypesTest.TestEachTypeHasItsOwnCycle;
var
  c: TTyActivityIndicator;
  t: TTyActivityIndicatorType;
begin
  c := TTyActivityIndicator.Create(nil);
  try
    for t := Low(TTyActivityIndicatorType) to High(TTyActivityIndicatorType) do
    begin
      c.IndicatorType := t;
      AssertEquals('cycle of type ' + IntToStr(Ord(t)), 50 * TyActivityFramesPerCycle[t], c.CycleMs);
    end;
    c.IndicatorType := aitMomentumDots;
    AssertEquals('dots: 2 s', 2000, c.CycleMs);
  finally
    c.Free;
  end;
end;

procedure TActivityIndicatorTypesTest.TestRotatingSectorLevels;
begin
  AssertEquals('head', 1, TyActivityPartLevel(aitRotatingSector, 3, 8, 3), 1e-9);
  AssertEquals('one behind', 0.6, TyActivityPartLevel(aitRotatingSector, 2, 8, 3), 1e-9);
  AssertEquals('two behind', 0.3, TyActivityPartLevel(aitRotatingSector, 1, 8, 3), 1e-9);
  AssertEquals('three behind', 0, TyActivityPartLevel(aitRotatingSector, 0, 8, 3), 1e-9);
  AssertEquals('ahead', 0, TyActivityPartLevel(aitRotatingSector, 4, 8, 3), 1e-9);
  AssertEquals('wraps behind 0', 0.6, TyActivityPartLevel(aitRotatingSector, 7, 8, 0), 1e-9);
  AssertEquals('a later lap', 1, TyActivityPartLevel(aitRotatingSector, 1, 8, 9), 1e-9);
  AssertEquals('other type', 0, TyActivityPartLevel(aitArc, 0, 8, 0), 1e-9);
end;

procedure TActivityIndicatorTypesTest.TestSectorRingFillsThenEmpties;
var
  i: Integer;
begin
  for i := 0 to 7 do
    AssertEquals('step 2, sector ' + IntToStr(i), Ord(i <= 2),
      TyActivityPartLevel(aitSectorRing, i, 8, 2), 1e-9);
  for i := 0 to 7 do
    AssertEquals('full at step 7, sector ' + IntToStr(i), 1,
      TyActivityPartLevel(aitSectorRing, i, 8, 7), 1e-9);
  // step 9 = the second pass's second step: sectors 0 and 1 have gone out, in the same order
  for i := 0 to 7 do
    AssertEquals('step 9, sector ' + IntToStr(i), Ord(i > 1),
      TyActivityPartLevel(aitSectorRing, i, 8, 9), 1e-9);
  for i := 0 to 7 do
    AssertEquals('empty at step 15, sector ' + IntToStr(i), 0,
      TyActivityPartLevel(aitSectorRing, i, 8, 15), 1e-9);
end;

procedure TActivityIndicatorTypesTest.TestRotatingLinesFade;
begin
  AssertEquals('head', 1, TyActivityPartLevel(aitRotatingLines, 5, 12, 5), 1e-9);
  AssertEquals('one behind', 11 / 12, TyActivityPartLevel(aitRotatingLines, 4, 12, 5), 1e-9);
  AssertEquals('six behind', 0.5, TyActivityPartLevel(aitRotatingLines, 11, 12, 5), 1e-9);
  AssertEquals('floor', 0.15, TyActivityPartLevel(aitRotatingLines, 6, 12, 5), 1e-9);
end;

procedure TActivityIndicatorTypesTest.TestMomentumDotsAreSlowAtTheTop;
var
  v1, v2: array[0..0] of Boolean;
  a1, a2: array[0..0] of Double;
  top, bottom: Double;
begin
  // dot 0 over the same 2 % of a cycle, near the top and near the bottom of its lap
  TyActivityMomentumDots(0.0, v1, a1);
  TyActivityMomentumDots(0.02, v2, a2);
  top := a2[0] - a1[0];
  TyActivityMomentumDots(0.40, v1, a1);
  TyActivityMomentumDots(0.42, v2, a2);
  bottom := a2[0] - a1[0];
  AssertTrue('moves at the top', top > 0);
  AssertTrue(Format('faster at the bottom (%.2f vs %.2f)', [bottom, top]), bottom > 3 * top);
  TyActivityMomentumDots(0.0, v1, a1);
  AssertTrue('starts at 12 o''clock', v1[0] and SameValue(a1[0], 0, 1e-9));
end;

procedure TActivityIndicatorTypesTest.TestMomentumDotsGatherAndHide;
var
  vis: array[0..4] of Boolean;
  ang: array[0..4] of Double;
  i: Integer;
begin
  TyActivityMomentumDots(0.30, vis, ang);
  for i := 0 to 4 do AssertTrue('all running at 0.30, dot ' + IntToStr(i), vis[i]);
  for i := 1 to 4 do
    AssertTrue('each behind the one ahead, dot ' + IntToStr(i), ang[i] < ang[i - 1]);
  TyActivityMomentumDots(0.95, vis, ang);
  for i := 0 to 1 do AssertFalse('gathered out of sight, dot ' + IntToStr(i), vis[i]);
end;

procedure TActivityIndicatorTypesTest.TestSteppedTypesStep;
var
  c: TTyActivityIndicator;
begin
  c := TTyActivityIndicator.Create(nil);
  try
    c.IndicatorType := aitRotatingSector;      // 16 frames, 8 steps: 100 ms a step
    AssertEquals('step 0', 0, c.CurrentStep);
    c.AdvanceAnimation(99);
    AssertEquals('still step 0', 0, c.CurrentStep);
    c.AdvanceAnimation(2);
    AssertEquals('step 1', 1, c.CurrentStep);
    c.AdvanceAnimation(600);
    AssertEquals('step 7', 7, c.CurrentStep);
    c.IndicatorType := aitArc;
    AssertEquals('a smooth type has no steps', 0, c.CurrentStep);
  finally
    c.Free;
  end;
end;

procedure TActivityIndicatorTypesTest.TestEveryTickIsOneStep;
var
  c: TTyActivityIndicator;
  t: TTyActivityIndicatorType;
  i, n, tick: Integer;
begin
  { The timer of a stepped type ticks once a step: every tick must show the next step, not
    stutter on one and skip the next (a running float phase did: 1 2 3 4 5 5 6 8 for the
    spokes). Several speeds, three cycles each. }
  c := TTyActivityIndicator.Create(nil);
  try
    for t := Low(t) to High(t) do
    begin
      n := TyActivityStepsPerCycle[t];
      if n = 0 then Continue;
      c.IndicatorType := t;
      for tick in [1, 7, 50, 333] do
      begin
        c.FrameDelay := tick;
        c.FrameDelay := tick;
        while c.CurrentStep <> 0 do c.AdvanceAnimation(1);
        for i := 1 to 3 * n do
        begin
          c.AdvanceAnimation(c.CycleMs div n);
          AssertEquals(Format('type %d, delay %d, tick %d', [Ord(t), tick, i]), i mod n, c.CurrentStep);
        end;
      end;
    end;
  finally
    c.Free;
  end;
end;

procedure TActivityIndicatorTypesTest.TestPresetSizeHoldsTheSquare;
var
  c: TTyActivityIndicator;
begin
  c := TTyActivityIndicator.Create(nil);
  try
    c.Font.PixelsPerInch := 96;
    c.SetBounds(5, 6, 100, 20);
    AssertEquals('custom: free width', 100, c.Width);
    c.IndicatorSize := aisLarge;
    AssertEquals('large: 48 wide', 48, c.Width);
    AssertEquals('large: 48 high', 48, c.Height);
    AssertEquals('kept its place', 5, c.Left);
    c.SetBounds(5, 6, 100, 20);
    AssertEquals('a preset holds its square', 48, c.Width);
    c.IndicatorSize := aisSmall;
    AssertEquals('small', 24, c.Height);
    c.IndicatorSize := aisXLarge;
    AssertEquals('xlarge', 64, c.Width);
    c.IndicatorSize := aisCustom;
    c.SetBounds(5, 6, 100, 20);
    AssertEquals('custom again', 100, c.Width);
  finally
    c.Free;
  end;
end;

procedure TActivityIndicatorTypesTest.TestPresetSizeFollowsTheDpi;
var
  c: TTyActivityIndicator;
begin
  c := TTyActivityIndicator.Create(nil);
  try
    c.Font.PixelsPerInch := 144;
    c.IndicatorSize := aisMedium;
    AssertEquals('32 at 150 %', 48, c.Width);
    // the size comes from the preset and the DPI, never from the size it had
    c.SetBounds(0, 0, 999, 999);
    AssertEquals('again', 48, c.Width);
  finally
    c.Free;
  end;
end;

procedure TActivityIndicatorTypesTest.TestIndicatorColorIsAViewOfTheToken;
var
  c: TTyActivityIndicator;
  fill: TTyColor;
begin
  c := TTyActivityIndicator.Create(nil);
  try
    fill := TyDefaultController.Model.ResolveStyle('TyActivityIndicatorFill', '', []).Background.Color;
    AssertEquals('not set: the Fill part', Integer(fill), Integer(c.IndicatorColorInForce));
    c.IndicatorColor := clRed;
    AssertEquals('written', '--activity-indicator-color: #FF0000;', Trim(c.StyleOverride));
    AssertEquals('read back', Integer(clRed), Integer(c.IndicatorColor));
    AssertEquals('in force', Integer(TyRGBA(255, 0, 0, 255)), Integer(c.IndicatorColorInForce));
    c.IndicatorColor := clDefault;
    AssertEquals('taken out', '', Trim(c.StyleOverride));
    c.StyleOverride := '--activity-indicator-color: transparent;';
    AssertEquals('transparent is not set', Integer(clDefault), Integer(c.IndicatorColor));
    AssertEquals('transparent: the Fill part', Integer(fill), Integer(c.IndicatorColorInForce));
  finally
    c.Free;
  end;
end;

const
  PW = 48;

function Shoot(AC: TTyActivityIndicator): TBGRABitmap;
var
  b: TBitmap;
begin
  b := TBitmap.Create;
  try
    b.PixelFormat := pf32bit;
    b.SetSize(PW, PW);
    b.Canvas.Brush.Color := clWhite;
    b.Canvas.FillRect(0, 0, PW, PW);
    AC.Perform(LM_PAINT, WParam(b.Canvas.Handle), 0);
    Result := TBGRABitmap.Create(b);
  finally
    b.Free;
  end;
end;

function IsRedish(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 180) and (P.green < 90) and (P.blue < 90);
end;

procedure TActivityIndicatorTypesTest.TestIndicatorColorPaintsTheLitPart;
var
  c: TTyActivityIndicator;
  img: TBGRABitmap;
begin
  c := TTyActivityIndicator.Create(nil);
  img := nil;
  try
    c.Font.PixelsPerInch := 96;
    c.SetBounds(0, 0, PW, PW);
    c.IndicatorType := aitRotatingSector;
    c.IndicatorColor := clRed;
    img := Shoot(c);
    // step 0: sector 0 (from 12 o'clock clockwise) is lit; the one opposite is track
    AssertTrue('the head sector is the colour', IsRedish(img.GetPixel(PW div 2 + 6, 3)));
    AssertFalse('the opposite sector is not', IsRedish(img.GetPixel(PW div 2 - 6, PW - 4)));
  finally
    img.Free;
    c.Free;
  end;
end;

function Differ(A, B: TBGRABitmap): Integer;
var
  x, y: Integer;
begin
  Result := 0;
  for y := 0 to PW - 1 do
    for x := 0 to PW - 1 do
      if A.GetPixel(x, y) <> B.GetPixel(x, y) then Inc(Result);
end;

procedure TActivityIndicatorTypesTest.TestTypeChangesThePicture;
var
  c: TTyActivityIndicator;
  t: TTyActivityIndicatorType;
  shots: array[TTyActivityIndicatorType] of TBGRABitmap;
  u: TTyActivityIndicatorType;
begin
  c := TTyActivityIndicator.Create(nil);
  for t := Low(t) to High(t) do shots[t] := nil;
  try
    c.Font.PixelsPerInch := 96;
    c.SetBounds(0, 0, PW, PW);
    c.IndicatorColor := clRed;
    for t := Low(t) to High(t) do
    begin
      c.IndicatorType := t;
      shots[t] := Shoot(c);
    end;
    for t := Low(t) to High(t) do
      for u := Low(u) to High(u) do
        if u > t then
          AssertTrue(Format('type %d and %d draw differently', [Ord(t), Ord(u)]),
            Differ(shots[t], shots[u]) > 20);
  finally
    for t := Low(t) to High(t) do shots[t].Free;
    c.Free;
  end;
end;

initialization
  RegisterTest(TActivityIndicatorTypesTest);
end.
