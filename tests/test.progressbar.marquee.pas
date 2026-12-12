unit test.progressbar.marquee;
{ #492: TTyProgressBar's Style (pbstMarquee) with MarqueeInterval, and State (pbsError,
  pbsPaused). Rendered headless through RenderTo against a controller whose theme states every
  colour, so a pixel says which colour the fill took and where the marquee block is. }
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, TypInfo, Graphics, Forms, Controls, ComCtrls, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.ProgressBar;
type
  TMarqueeAccess = class(TTyProgressBar)
  public
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure UpdateMarquee;
    procedure AdvanceMarquee(ATicks: Integer);
    function MarqueeRunning: Boolean;
    function TimerInterval: Integer;
    procedure Tick;
    procedure Designing(AOn: Boolean);
    procedure PaintNow;
  end;

  TProgressBarMarqueeStateTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FBar: TMarqueeAccess;
    { The pixel at (X, Y) of the bar rendered 200 x 20. }
    function Pixel(X, Y: Integer): TBGRAPixel;
    function IsColor(const APx: TBGRAPixel; R, G, B: Byte): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheDefaultsAreVcls;
    procedure TestTheTypesAreLcls;
    procedure TestANormalBarIsUnchanged;
    procedure TestErrorIsTheProgressErrorToken;
    procedure TestErrorFallsBackToDanger;
    procedure TestPausedIsTheProgressPausedTokenElseWarning;
    procedure TestTheBarsOwnStyleOverrideWins;
    procedure TestAMarqueeBlockStandsInTheMiddleAndIgnoresPosition;
    procedure TestTheMarqueeRunsAlongTheTrack;
    procedure TestAVerticalMarqueeRunsUp;
    procedure TestTheMarqueeMovesOnlyWhenItCanBeSeen;
    procedure TestMarqueeIntervalIsTheTimersInterval;
    procedure TestTheTickStopsAHiddenMarqueeAndStepsAShownOne;
    procedure TestTheMarqueeStandsStillInTheDesigner;
    procedure TestPaintStartsAMarqueeSetBeforeTheWindow;
  end;

implementation

procedure TMarqueeAccess.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

procedure TMarqueeAccess.UpdateMarquee;
begin
  inherited UpdateMarquee;
end;

procedure TMarqueeAccess.AdvanceMarquee(ATicks: Integer);
begin
  inherited AdvanceMarquee(ATicks);
end;

function TMarqueeAccess.MarqueeRunning: Boolean;
begin
  Result := inherited MarqueeRunning;
end;

function TMarqueeAccess.TimerInterval: Integer;
begin
  Result := MarqueeTimerInterval;
end;

procedure TMarqueeAccess.Tick;
begin
  MarqueeTick(nil);
end;

procedure TMarqueeAccess.Designing(AOn: Boolean);
begin
  SetDesigning(AOn, False);
end;

procedure TMarqueeAccess.PaintNow;
begin
  Paint;
end;

const
  Theme =
    ':root { --danger: #FF0000; --warning: #00FF00; }' +
    'TyProgressBar { background: #202020; border-width: 0px; border-radius: 0px; }' +
    'TyProgressFill { background: #3B82F6; border-radius: 0px; }';

procedure TProgressBarMarqueeStateTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(Theme);
  FForm := TForm.CreateNew(nil);
  FBar := TMarqueeAccess.Create(FForm);
  FBar.Parent := FForm;
  FBar.Controller := FCtl;
  FBar.SetBounds(0, 0, 200, 20);
  FBar.Position := 50;
end;

procedure TProgressBarMarqueeStateTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

function TProgressBarMarqueeStateTest.Pixel(X, Y: Integer): TBGRAPixel;
var
  bmp: TBitmap;
  b: TBGRABitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(200, 20);
    FBar.RenderTo(bmp.Canvas, Rect(0, 0, 200, 20), 96);
    b := TBGRABitmap.Create(bmp);
    try
      Result := b.GetPixel(X, Y);
    finally
      b.Free;
    end;
  finally
    bmp.Free;
  end;
end;

function TProgressBarMarqueeStateTest.IsColor(const APx: TBGRAPixel; R, G, B: Byte): Boolean;
begin
  Result := (Abs(APx.red - R) <= 8) and (Abs(APx.green - G) <= 8) and (Abs(APx.blue - B) <= 8);
end;

procedure TProgressBarMarqueeStateTest.TestTheDefaultsAreVcls;
var
  b: TTyProgressBar;
begin
  b := TTyProgressBar.Create(nil);
  try
    AssertEquals('Style', Ord(pbstNormal), Ord(b.Style));
    AssertEquals('MarqueeInterval: VCL''s 10', 10, b.MarqueeInterval);
    AssertEquals('State', Ord(pbsNormal), Ord(b.State));
    AssertTrue('published', IsPublishedProp(b, 'Style') and IsPublishedProp(b, 'MarqueeInterval')
      and IsPublishedProp(b, 'State'));
    b.MarqueeInterval := 0;
    AssertEquals('at least 1 ms', 1, b.MarqueeInterval);
  finally b.Free; end;
end;

procedure TProgressBarMarqueeStateTest.TestTheTypesAreLcls;
var
  st: TProgressBarStyle;
begin
  st := pbstMarquee;
  FBar.Style := st;   { LCL's own TProgressBarStyle (ComCtrls) }
  AssertEquals('pbstMarquee', Ord(pbstMarquee), Ord(FBar.Style));
  { pbsError is ComCtrls' on LCL 4, this unit's own on 3.0: either way the name compiles. }
  FBar.State := pbsError;
  AssertEquals('pbsError', Ord(pbsError), Ord(FBar.State));
end;

procedure TProgressBarMarqueeStateTest.TestANormalBarIsUnchanged;
begin
  AssertTrue('the fill is the theme''s', IsColor(Pixel(50, 10), $3B, $82, $F6));
  AssertTrue('the track after it', IsColor(Pixel(150, 10), $20, $20, $20));
end;

procedure TProgressBarMarqueeStateTest.TestErrorIsTheProgressErrorToken;
begin
  FCtl.LoadThemeCss(':root { --progress-error: #0000FF; }' + Theme);
  FBar.State := pbsError;
  AssertTrue('the fill in --progress-error', IsColor(Pixel(50, 10), 0, 0, $FF));
  AssertTrue('the track as it was', IsColor(Pixel(150, 10), $20, $20, $20));
end;

procedure TProgressBarMarqueeStateTest.TestErrorFallsBackToDanger;
begin
  FBar.State := pbsError;
  AssertTrue('no --progress-error: --danger', IsColor(Pixel(50, 10), $FF, 0, 0));
end;

procedure TProgressBarMarqueeStateTest.TestPausedIsTheProgressPausedTokenElseWarning;
begin
  FBar.State := pbsPaused;
  AssertTrue('no --progress-paused: --warning', IsColor(Pixel(50, 10), 0, $FF, 0));
  FCtl.LoadThemeCss(':root { --progress-paused: #FFFF00; }' + Theme);
  FBar.Invalidate;
  AssertTrue('--progress-paused', IsColor(Pixel(50, 10), $FF, $FF, 0));
  FBar.State := pbsNormal;
  AssertTrue('normal again: the theme''s fill', IsColor(Pixel(50, 10), $3B, $82, $F6));
end;

procedure TProgressBarMarqueeStateTest.TestTheBarsOwnStyleOverrideWins;
begin
  FBar.StyleOverride := '--progress-error: #FF00FF;';
  FBar.State := pbsError;
  AssertTrue('the bar''s own --progress-error', IsColor(Pixel(50, 10), $FF, 0, $FF));
end;

procedure TProgressBarMarqueeStateTest.TestAMarqueeBlockStandsInTheMiddleAndIgnoresPosition;
begin
  FBar.Position := 0;
  FBar.Style := pbstMarquee;
  AssertEquals('standing still: the middle', 0.5, FBar.MarqueePhase, 1e-9);
  { The block is a quarter of the track: 75..125 at 0.5. }
  AssertTrue('the block in the middle', IsColor(Pixel(100, 10), $3B, $82, $F6));
  AssertTrue('the track before it', IsColor(Pixel(40, 10), $20, $20, $20));
  AssertTrue('and after it', IsColor(Pixel(160, 10), $20, $20, $20));
  AssertTrue('a quarter: it starts at 75', IsColor(Pixel(76, 10), $3B, $82, $F6)
    and IsColor(Pixel(73, 10), $20, $20, $20));
  AssertTrue('and ends at 125', IsColor(Pixel(123, 10), $3B, $82, $F6)
    and IsColor(Pixel(126, 10), $20, $20, $20));
  FBar.Position := 100;
  AssertTrue('Position does not apply', IsColor(Pixel(20, 10), $20, $20, $20));
  FBar.State := pbsError;
  AssertTrue('the state colours the block too', IsColor(Pixel(100, 10), $FF, 0, 0));
end;

procedure TProgressBarMarqueeStateTest.TestTheMarqueeRunsAlongTheTrack;
begin
  FBar.Style := pbstMarquee;
  FBar.AdvanceMarquee(30);   { 30 of 150 steps: 0.7 }
  AssertEquals('phase', 0.7, FBar.MarqueePhase, 1e-9);
  AssertTrue('the block moved right', IsColor(Pixel(160, 10), $3B, $82, $F6));
  AssertTrue('and left the middle', IsColor(Pixel(80, 10), $20, $20, $20));
  FBar.AdvanceMarquee(75);   { 1.2: round again to 0.2 }
  AssertEquals('round again', 0.2, FBar.MarqueePhase, 1e-9);
  FBar.Orientation := tpoRightToLeft;
  AssertTrue('right to left: near the right end at 0.2', IsColor(Pixel(190, 10), $3B, $82, $F6));
end;

procedure TProgressBarMarqueeStateTest.TestAVerticalMarqueeRunsUp;
var
  bmp: TBitmap;
  b: TBGRABitmap;
begin
  FBar.SetBounds(0, 0, 20, 200);
  FBar.Orientation := tpoVertical;
  FBar.Style := pbstMarquee;
  FBar.AdvanceMarquee(30);   { 0.7: three tenths from the top }
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(20, 200);
    FBar.RenderTo(bmp.Canvas, Rect(0, 0, 20, 200), 96);
    b := TBGRABitmap.Create(bmp);
    try
      AssertTrue('the block near the top', IsColor(b.GetPixel(10, 40), $3B, $82, $F6));
      AssertTrue('the bottom empty', IsColor(b.GetPixel(10, 180), $20, $20, $20));
    finally b.Free; end;
  finally bmp.Free; end;
end;

procedure TProgressBarMarqueeStateTest.TestTheMarqueeMovesOnlyWhenItCanBeSeen;
begin
  FBar.Style := pbstMarquee;
  FBar.UpdateMarquee;
  AssertFalse('the form not shown: it stands still', FBar.MarqueeRunning);
  FForm.Show;
  FBar.UpdateMarquee;
  AssertTrue('shown: it runs', FBar.MarqueeRunning);
  FBar.AnimationsEnabled := False;
  AssertFalse('AnimationsEnabled off: stops', FBar.MarqueeRunning);
  FBar.AnimationsEnabled := True;
  AssertTrue('on again: runs', FBar.MarqueeRunning);
  FBar.Enabled := False;
  FBar.UpdateMarquee;
  AssertFalse('disabled: stops', FBar.MarqueeRunning);
  FBar.Enabled := True;
  FBar.Visible := False;
  FBar.UpdateMarquee;
  AssertFalse('hidden: stops', FBar.MarqueeRunning);
  FBar.Visible := True;
  FBar.UpdateMarquee;
  AssertTrue('shown: runs', FBar.MarqueeRunning);
  FBar.Style := pbstNormal;
  AssertFalse('a normal bar: no marquee timer', FBar.MarqueeRunning);
end;

procedure TProgressBarMarqueeStateTest.TestMarqueeIntervalIsTheTimersInterval;
begin
  FForm.Show;
  FBar.MarqueeInterval := 30;
  FBar.Style := pbstMarquee;
  AssertTrue('runs', FBar.MarqueeRunning);
  AssertEquals('every 30 ms', 30, FBar.TimerInterval);
  FBar.MarqueeInterval := 12;
  AssertEquals('changed while running', 12, FBar.TimerInterval);
end;

{ The timer only ticks; the tick asks again whether the block can be seen moving. }
procedure TProgressBarMarqueeStateTest.TestTheTickStopsAHiddenMarqueeAndStepsAShownOne;
var
  ph: Double;
begin
  FForm.Show;
  FBar.Style := pbstMarquee;
  AssertTrue('runs', FBar.MarqueeRunning);
  ph := FBar.MarqueePhase;
  FBar.Tick;
  AssertEquals('a tick is one step', ph + 1 / 150, FBar.MarqueePhase, 1e-9);
  FBar.Visible := False;
  ph := FBar.MarqueePhase;
  FBar.Tick;
  AssertFalse('hidden since the last tick: stops', FBar.MarqueeRunning);
  AssertEquals('without a step', ph, FBar.MarqueePhase, 1e-9);
end;

procedure TProgressBarMarqueeStateTest.TestTheMarqueeStandsStillInTheDesigner;
begin
  FForm.Show;
  FBar.Designing(True);
  FBar.Style := pbstMarquee;
  AssertFalse('the designer: stands still', FBar.MarqueeRunning);
  FBar.Designing(False);
  FBar.UpdateMarquee;
  AssertTrue('the same bar at run time: runs', FBar.MarqueeRunning);
end;

{ A form file sets Style before the form is shown: the first paint starts it. }
procedure TProgressBarMarqueeStateTest.TestPaintStartsAMarqueeSetBeforeTheWindow;
begin
  FBar.Style := pbstMarquee;
  AssertFalse('the form not shown yet', FBar.MarqueeRunning);
  FForm.Show;
  FBar.PaintNow;
  AssertTrue('shown and painted: runs', FBar.MarqueeRunning);
end;

initialization
  RegisterTest(TProgressBarMarqueeStateTest);
end.
