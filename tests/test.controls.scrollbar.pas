unit test.controls.scrollbar;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, TypInfo, fpcunit, testregistry,
  Forms, Controls, Graphics, LCLType, StdCtrls,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.ScrollBar,
  DateUtils, tyControls.Edit, tyControls.Button, tyControls.TrackBar, tyControls.Calendar, tyControls.LColorPicker,
  tyControls.Calculator;
type
  TTyScrollGeometryTest = class(TTestCase)
  published
    procedure TestVerticalThumbAtTop;
    procedure TestVerticalThumbAtBottom;
    procedure TestVerticalThumbMidway;
    procedure TestHorizontalThumbAtTop;
    procedure TestZeroRangeFillsTrack;
    procedure TestScrollTrackInsetGeometry;
    procedure TestHugeRangeThumbStaysGrabbable;
    procedure TestModestRangeThumbStaysProportional;
  end;

  TTyScrollBarDragTest = class(TTestCase)
  private
    FForm: TForm;
    FBar: TTyScrollBar;
    FChanges: Integer;
    procedure OnBarChange(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestSnappedPositionKillsAPendingEase;
    procedure TestEaseAdvancesByRealElapsedTime;
    procedure TestDragMovesPosition;
    procedure TestDragFiresOnChange;
    procedure TestDragClampsAtMax;
    procedure TestPaintSmoke;
  end;

  TTyScrollBarThumbColorTest = class(TTestCase)
  published
    procedure TestThumbPixelUsesThumbTypeKey;
    procedure TestThumbDefaultPixelIsBorderColor;
    procedure TestTheThumbsEdgesAreSharp;
    procedure TestThumbHoverActiveStatesDiscriminate;
  end;

  TTyScrollBarMouseTest = class(TTestCase)
  private
    FForm: TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestThumbDragMovesPosition;
    procedure TestTrackClickBelowThumbPagesDown;
    procedure TestDisabledScrollbarMouseIgnored;
    procedure TestArrowButtonsStepSmallChange;
    procedure TestScrollBarKeyboard;
  end;

  TTyScrollBarAnimationTest = class(TTestCase)
  published
    procedure TestThumbAnimatesMidwayThenSettles;
    procedure TestDragSnapsThumbImmediately;
    procedure TestAnimationsEnabledDefaultsTrue;
    procedure TestAnimationsEnabledIsPublished;
  end;

  { Task 5: OnScroll event + mouse-wheel stepping. }
  TTyScrollBarOnScrollTest = class(TTestCase)
  private
    FBar: TTyScrollBar;
    FLastCode: TScrollCode;
    FFired: Integer;
    FLastPos: Integer;
    FClampTo: Integer;     // when >= 0, the handler overrides ScrollPos with it
    FWheelEventFired: Boolean;
    procedure OnScrollHandler(Sender: TObject; ScrollCode: TScrollCode;
      var ScrollPos: Integer);
    procedure OnWheelHandler(Sender: TObject; Shift: TShiftState;
      WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestKeyDownFiresScLineDown;
    procedure TestKeyUpFiresScLineUp;
    procedure TestPageDownFiresScPageDown;
    procedure TestHomeEndFireScTopScBottom;
    procedure TestScrollByKeyAnswersWhetherItUsedTheKey;
    procedure TestTrackPagingFiresScPageDown;
    procedure TestVarScrollPosIsHonored;
    procedure TestWheelDownDecreasesPosition;
    procedure TestWheelUpIncreasesPosition;
    procedure TestWheelStepsBySmallChange;
    procedure TestWheelStillFiresInheritedOnMouseWheel;
  end;

  { The range is Integer (#323), the arithmetic on it is not: from Low(Integer) to High(Integer)
    is 2^32 - 1 units, and a position times a pixel count, a step past the end or a Single
    lerp of an endpoint all leave the Integer range on the way. }
  TTyScrollBarHugeRangeTest = class(TTestCase)
  published
    procedure TestHugeRangeThumbAtMaxIsAtBottom;
    procedure TestFullIntegerRangeThumbGeometry;
    procedure TestFullIntegerRangeDeferredDrag;
    procedure TestLargeMinClampsWhenRangeBecomesValid;
    procedure TestIntegerStepsSaturateAtBothEnds;
    procedure TestAnimationPreservesIntegerEndpoints;
    procedure TestIntegerPropertiesRoundTrip;
  end;

  { #323: a TScrollBar replaced by a TTyScrollBar needs no change -- the range properties are
    the LCL's Integer and OnScroll is the LCL's TScrollEvent, whether the handler is assigned
    in code or bound from a form file. }
  TTyScrollBarLclCompatTest = class(TTestCase)
  private
    FSetTo: Integer;
    FSeen: Integer;
    procedure Scrolled(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
  published
    procedure TestRangePropertiesHaveTheLclTypes;
    procedure TestAnLclScrollEventIsAssignedInCode;
    procedure TestAHandlerBoundFromAFormFileWritesTheWholeValue;
    procedure TestOnScrollRoundTripsThroughAFormFile;
  end;

  { LiveTracking —— goThumbTracking 所需要的那道缝。

    251db2d 把 goThumbTracking 从 TTyGrid.Options 里排除掉,理由写得很清楚:
    "needs a seam in the scroll bar, which always tracks live"。所以这一组既要钉住
    关掉之后**真的**推迟提交,也要钉住打开时的行为**一个字节都没变** —— 后者才是
    这道缝能被加进一个已经发布的控件里的前提。 }
  TTyScrollBarLiveTrackingTest = class(TTestCase)
  private
    FBar: TTyScrollBar;
    FChanges: Integer;
    FCodes: string;
    FLastTrackProposal: Integer;
    procedure OnBarChange(Sender: TObject);
    procedure OnBarScroll(Sender: TObject; ScrollCode: TScrollCode;
      var ScrollPos: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestLiveTrackingDefaultsTrueAndIsPublished;
    procedure TestLiveDragCommitsEveryMove;
    procedure TestDeferredDragLeavesPositionAlone;
    procedure TestDeferredDragMovesTheThumbAnyway;
    procedure TestDeferredDragCommitsOnRelease;
    procedure TestDeferredDragStillFiresScTrack;
    procedure TestDeferredDragFiresOneOnChange;
    procedure TestDeferredModeLeavesDiscreteStepsImmediate;
    procedure TestTrackPositionEqualsPositionOutsideADrag;
  end;

implementation
type
  TScrollAccess = class(TTyScrollBar)
  public
    procedure SmokeRender(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure CallMouseDown(Btn: TMouseButton; X, Y: Integer);
    procedure CallMouseMove(X, Y: Integer);
    procedure CallMouseUp(Btn: TMouseButton; X, Y: Integer);
    procedure DoMouseDown(Shift: TShiftState; X, Y: Integer);
    procedure DoKeyDown(Key: Word; Shift: TShiftState);
    function CallMouseWheel(WheelDelta: Integer): Boolean;
    procedure SetHoverState(AValue: Boolean);
    procedure SetPressedState(AValue: Boolean);
    procedure SetDraggingState(AValue: Boolean);
    function DisplayPos: Integer;
    function AdvanceAnimation(AMs: Integer): Boolean;
    procedure SetPositionAnimating(AValue: Integer);
    procedure SetPositionSnapped(AValue: Integer);
  end;

  { 用受控时钟驱动缓动 —— 真机上定时器被饿死时每拍的真实间隔远大于名义间隔,
    这个桩就是用来把那种情况复现出来的。 }
  TFakeClockScroll = class(TTyScrollBar)
  private
    FFakeMs: Integer;
  protected
    function TickElapsedMs: Integer; override;
  public
    procedure Tick(AMs: Integer);
    function DisplayPos: Integer;
    procedure SetPositionAnimating(AValue: Integer);
  end;
{ 喂受控时钟的滚动条:让"缓动按真实时间推进"这条能在无头环境下被验证。 }
function TFakeClockScroll.TickElapsedMs: Integer;
begin
  Result := FFakeMs;
end;

procedure TFakeClockScroll.Tick(AMs: Integer);
begin
  FFakeMs := AMs;
  HandleTimerTick;
end;

function TFakeClockScroll.DisplayPos: Integer;
begin
  Result := inherited DisplayPos;
end;

procedure TFakeClockScroll.SetPositionAnimating(AValue: Integer);
begin
  inherited SetPositionAnimating(AValue);
end;

function TScrollAccess.CallMouseWheel(WheelDelta: Integer): Boolean;
begin
  Result := DoMouseWheel([], WheelDelta, Point(0, 0));
end;
procedure TScrollAccess.SmokeRender(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;
procedure TScrollAccess.CallMouseDown(Btn: TMouseButton; X, Y: Integer);
begin
  MouseDown(Btn, [], X, Y);
end;
procedure TScrollAccess.CallMouseMove(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);   // a drag: the button is held (#147 ends a drag without it)
end;
procedure TScrollAccess.CallMouseUp(Btn: TMouseButton; X, Y: Integer);
begin
  MouseUp(Btn, [], X, Y);
end;
procedure TScrollAccess.DoMouseDown(Shift: TShiftState; X, Y: Integer);
begin
  MouseDown(mbLeft, Shift, X, Y);
end;
procedure TScrollAccess.DoKeyDown(Key: Word; Shift: TShiftState);
begin
  { The bar never takes the focus (#56), so its keys arrive through ScrollByKey, the way a host
    forwards them. }
  ScrollByKey(Key);
end;
procedure TScrollAccess.SetHoverState(AValue: Boolean);
begin
  FHover := AValue;
end;
procedure TScrollAccess.SetPressedState(AValue: Boolean);
begin
  FPressed := AValue;
end;
procedure TScrollAccess.SetDraggingState(AValue: Boolean);
begin
  FDragging := AValue;
end;
function TScrollAccess.DisplayPos: Integer;
begin
  Result := inherited DisplayPos;
end;
procedure TScrollAccess.SetPositionSnapped(AValue: Integer);
begin
  inherited SetPositionSnapped(AValue);
end;

function TScrollAccess.AdvanceAnimation(AMs: Integer): Boolean;
begin
  Result := inherited AdvanceAnimation(AMs);
end;
procedure TScrollAccess.SetPositionAnimating(AValue: Integer);
begin
  inherited SetPositionAnimating(AValue);
end;
procedure TTyScrollGeometryTest.TestVerticalThumbAtTop;
var
  R: TRect;
begin
  // track 0,0..20,200 ; range 0..100 ; page 25 ; pos 0
  R := TyScrollThumbRect(Rect(0, 0, 20, 200), sbVertical, 0, 100, 0, 25);
  AssertEquals('thumb top at position 0', 0, R.Top);
  AssertEquals('thumb left spans track', 0, R.Left);
  AssertEquals('thumb right spans track', 20, R.Right);
  // 25/(100-0+25)=25/125=0.2 of 200 = 40
  AssertEquals('thumb height = page fraction of track', 40, R.Bottom - R.Top);
end;
procedure TTyScrollGeometryTest.TestVerticalThumbAtBottom;
var
  R: TRect;
begin
  // pos 100 is max (range 0..100, page 25 -> effective max 100)
  R := TyScrollThumbRect(Rect(0, 0, 20, 200), sbVertical, 0, 100, 100, 25);
  AssertEquals('thumb bottom hugs track end', 200, R.Bottom);
  AssertEquals('thumb height stays page-sized', 40, R.Bottom - R.Top);
end;
procedure TTyScrollGeometryTest.TestVerticalThumbMidway;
var
  R: TRect;
begin
  // pos 50 of travel 100 -> 0.5 of free space (200-40=160) -> top 80
  R := TyScrollThumbRect(Rect(0, 0, 20, 200), sbVertical, 0, 100, 50, 25);
  AssertEquals('thumb top at half travel', 80, R.Top);
  AssertEquals('thumb height stays page-sized', 40, R.Bottom - R.Top);
end;
procedure TTyScrollGeometryTest.TestHorizontalThumbAtTop;
var
  R: TRect;
begin
  R := TyScrollThumbRect(Rect(0, 0, 200, 20), sbHorizontal, 0, 100, 0, 25);
  AssertEquals('horizontal thumb left at position 0', 0, R.Left);
  AssertEquals('horizontal thumb top spans track', 0, R.Top);
  AssertEquals('horizontal thumb bottom spans track', 20, R.Bottom);
  AssertEquals('horizontal thumb width = page fraction', 40, R.Right - R.Left);
end;
procedure TTyScrollGeometryTest.TestZeroRangeFillsTrack;
var
  R: TRect;
begin
  // min=max -> nothing to scroll, thumb fills whole track
  R := TyScrollThumbRect(Rect(0, 0, 20, 200), sbVertical, 5, 5, 5, 10);
  AssertEquals('degenerate range: thumb top is track top', 0, R.Top);
  AssertEquals('degenerate range: thumb fills track', 200, R.Bottom);
end;
procedure TTyScrollGeometryTest.TestScrollTrackInsetGeometry;
begin
  AssertEquals('vertical button size = width', 16, TyScrollButtonSize(Rect(0,0,16,160), sbVertical));
  AssertEquals('horizontal button size = height', 12, TyScrollButtonSize(Rect(0,0,200,12), sbHorizontal));
  // vertical: track insets top+bottom by button size
  AssertEquals('v track top', 16, TyScrollTrackRect(Rect(0,0,16,160), sbVertical, 16).Top);
  AssertEquals('v track bottom', 144, TyScrollTrackRect(Rect(0,0,16,160), sbVertical, 16).Bottom);
  // degenerate: too short -> whole client (no buttons)
  AssertEquals('degenerate keeps full', 0, TyScrollTrackRect(Rect(0,0,16,20), sbVertical, 16).Top);
  AssertEquals('degenerate keeps full2', 20, TyScrollTrackRect(Rect(0,0,16,20), sbVertical, 16).Bottom);
end;
procedure TTyScrollGeometryTest.TestHugeRangeThumbStaysGrabbable;
var
  R: TRect;
  Len: Integer;
begin
  // Regression: a huge content range (e.g. a 100k-node tree, ~1.8M px tall)
  // used to floor the thumb at 1px, making it impossible to grab. The minimum
  // thumb length must now be tied to the bar's cross-axis thickness so the
  // thumb is always at least a few px tall and never exceeds the track.
  // Track ~ a 12px-wide vertical bar, 380px tall; Min=0 Max=1.8M Page=380.
  R := TyScrollThumbRect(Rect(0, 0, 12, 380), sbVertical, 0, 1800000, 0, 380);
  Len := R.Bottom - R.Top;
  AssertTrue(Format('huge-range thumb is grabbable (>=6, actual %d)', [Len]),
    Len >= 6);
  AssertTrue(Format('huge-range thumb never exceeds track (<=380, actual %d)', [Len]),
    Len <= 380);
end;

procedure TTyScrollGeometryTest.TestModestRangeThumbStaysProportional;
var
  R: TRect;
  Len, Cross, Proportional: Integer;
begin
  // Regression guard: the new minimum must not distort modest ranges. With a
  // 12x200 vertical track, Max=100, Page=10 -> Span=110, proportional thumb is
  // 10*200 div 110 = 18px. That is well above the MinThumb (=Cross=12), so the
  // result must stay the proportional value, not be clamped up.
  R := TyScrollThumbRect(Rect(0, 0, 12, 200), sbVertical, 0, 100, 0, 10);
  Len := R.Bottom - R.Top;
  Cross := 12;
  Proportional := (10 * 200) div ((100 - 0) + 10);   // = 18
  AssertTrue(Format('modest-range thumb stays proportional (~%d, actual %d)',
    [Proportional, Len]), Len = Proportional);
  AssertTrue(Format('modest-range thumb exceeds MinThumb cross=%d (actual %d)',
    [Cross, Len]), Len > Cross);
end;

procedure TTyScrollBarDragTest.OnBarChange(Sender: TObject);
begin
  Inc(FChanges);
end;
procedure TTyScrollBarDragTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FBar := TTyScrollBar.Create(FForm);
  FBar.Parent := FForm;
  FBar.Kind := sbVertical;
  FBar.SetBounds(0, 0, 16, 200);
  FBar.Min := 0;
  FBar.Max := 100;
  FBar.PageSize := 25;
  FBar.Position := 0;
  FChanges := 0;
  FBar.OnChange := @OnBarChange;
end;
procedure TTyScrollBarDragTest.TearDown;
begin
  FForm.Free;
end;
procedure TTyScrollBarDragTest.TestDragMovesPosition;
begin
  // Coords account for the inset track (16px buttons at each end on a 16x200
  // vertical bar -> track y in [16,184), len 168, thumb ~33, FreeSpace ~135,
  // TrackStart=16). Grab at thumb top (y=16, pos 0) and drag down into the
  // track to land at the mid position: ((84-16)*100) div 135 = 50.
  FBar.BeginThumbDrag(16);
  FBar.DragThumbTo(84);
  AssertEquals('drag of free-space moves to mid position', 50, FBar.Position);
end;
procedure TTyScrollBarDragTest.TestDragFiresOnChange;
begin
  // Grab the thumb at its top (y=16, the inset-track start) and drag down.
  FBar.BeginThumbDrag(16);
  FBar.DragThumbTo(84);
  AssertTrue('OnChange fired at least once during drag', FChanges >= 1);
end;
procedure TTyScrollBarDragTest.TestDragClampsAtMax;
begin
  // Grab the thumb at its top (y=16, inset-track start) and drag far past the
  // track end; clamping to TrackStart+FreeSpace still pins Position at Max.
  FBar.BeginThumbDrag(16);
  FBar.DragThumbTo(10000);
  AssertEquals('drag past end clamps at Max', 100, FBar.Position);
end;
procedure TTyScrollBarDragTest.TestPaintSmoke;
var
  Acc: TScrollAccess;
  Bmp: TBitmap;
begin
  Acc := TScrollAccess.Create(FForm);
  Acc.Parent := FForm;
  Acc.SetBounds(0, 0, 16, 160);
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(16, 160);
    Acc.SmokeRender(Bmp.Canvas, Rect(0, 0, 16, 160), 96);
    AssertTrue('scrollbar RenderTo executed without exception', True);
  finally
    Bmp.Free;
  end;
end;
{ TTyScrollBarThumbColorTest }

procedure TTyScrollBarThumbColorTest.TestThumbPixelUsesThumbTypeKey;
{ Batch4 Task 9: the thumb fill is sourced from the dedicated TyScrollThumb
  typeKey (no longer the parent's TyScrollBar.color).
  Stylesheet: track is near-black (#202020), thumb color is red (#FF0000) via
  TyScrollThumb.background.
  Vertical scrollbar Min=0 Max=100 Page=25 Pos=0 in a 16x200 bitmap.
  Track is inset by a 16px button-size at each end (Task 4), so the track is
  y in [16,184), len 168, and the thumb (25/125 of 168 ~= 33px) occupies the
  top of the track, roughly y in [16,49).
  - Pixel at (8, 30) must be inside the thumb => red-dominant (R>200, G<80).
  - Pixel at (8, 150) is in the track below the thumb => NOT red-dominant.
}
var
  Ctl: TTyStyleController;
  Bar: TScrollAccess;
  Form: TForm;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  PxThumb, PxTrack: TBGRAPixel;
begin
  Ctl := TTyStyleController.Create(nil);
  Form := TForm.CreateNew(nil);
  Bmp := TBitmap.Create;
  try
    Ctl.LoadThemeCss(
      'TyScrollBar { background: #202020; border-radius: 0px; }' +
      'TyScrollThumb { background: #FF0000; border-radius: 0px; }');
    Bar := TScrollAccess.Create(Form);
    Bar.Parent := Form;
    Bar.Controller := Ctl;
    Bar.Kind := sbVertical;
    Bar.SetBounds(0, 0, 16, 200);
    Bar.Min := 0;
    Bar.Max := 100;
    Bar.PageSize := 25;
    Bar.Position := 0;

    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(16, 200);
    Bar.SmokeRender(Bmp.Canvas, Rect(0, 0, 16, 200), 96);

    Reread := TBGRABitmap.Create(Bmp);
    try
      PxThumb := Reread.GetPixel(8, 30);   // inside thumb (inset track ~[16,49))
      PxTrack := Reread.GetPixel(8, 150);  // in track below thumb

      AssertTrue('thumb pixel R > 200 (red-dominant)',  PxThumb.red > 200);
      AssertTrue('thumb pixel G < 80 (not greenish)',   PxThumb.green < 80);

      AssertTrue('track pixel not red-dominant (R <= G+80)', PxTrack.red <= PxTrack.green + 80);
    finally
      Reread.Free;
    end;
  finally
    Bmp.Free;
    Form.Free;
    Ctl.Free;
  end;
end;

procedure TTyScrollBarThumbColorTest.TestThumbDefaultPixelIsBorderColor;
{ Batch4 Task 9: default zero visual change. With the built-in theme loaded,
  the thumb fill defaults to TyScrollThumb.background = var(--border) = #D1D5DB
  (= the old borrowed TyScrollBar.color = S.TextColor). Same vertical bar.
  Thumb pixel at (8,30) must be light gray (R,G,B all ~ 0xD1..0xDB > 180 and
  nearly equal), proving the migration kept the look. }
var
  Ctl: TTyStyleController;
  Bar: TScrollAccess;
  Form: TForm;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  PxThumb: TBGRAPixel;
begin
  Ctl := TTyStyleController.Create(nil); // NO LoadTheme -> built-in skin
  Form := TForm.CreateNew(nil);
  Bmp := TBitmap.Create;
  try
    Bar := TScrollAccess.Create(Form);
    Bar.Parent := Form;
    Bar.Controller := Ctl;
    Bar.Kind := sbVertical;
    Bar.SetBounds(0, 0, 16, 200);
    Bar.Min := 0;
    Bar.Max := 100;
    Bar.PageSize := 25;
    Bar.Position := 0;

    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(16, 200);
    Bar.SmokeRender(Bmp.Canvas, Rect(0, 0, 16, 200), 96);

    Reread := TBGRABitmap.Create(Bmp);
    try
      PxThumb := Reread.GetPixel(8, 30);   // inside thumb (inset track ~[16,49))
      // var(--border) #D1D5DB: light gray, all channels high and close together.
      AssertTrue('default thumb R ~ border $D1 (>180)', PxThumb.red > 180);
      AssertTrue('default thumb G ~ border $D5 (>180)', PxThumb.green > 180);
      AssertTrue('default thumb B ~ border $DB (>180)', PxThumb.blue > 180);
      AssertTrue('default thumb is gray (|R-B| small)',
        Abs(Integer(PxThumb.red) - Integer(PxThumb.blue)) < 30);
    finally
      Reread.Free;
    end;
  finally
    Bmp.Free;
    Form.Free;
    Ctl.Free;
  end;
end;

procedure TTyScrollBarThumbColorTest.TestTheThumbsEdgesAreSharp;
{ #196, what the eye noticed first: every edge of a rounded thumb lay half on a pixel, so a thumb on
  a pale track had a soft ring all round it. Away from its corners the thumb is two colours: going
  across or along it, nothing lies between the track's colour and the thumb's. }
var
  Ctl: TTyStyleController;
  Bar: TScrollAccess;
  Form: TForm;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  thumb, track, c: TBGRAPixel;
  i, firstThumb: Integer;
begin
  Ctl := TTyStyleController.Create(nil);
  Form := TForm.CreateNew(nil);
  Bmp := TBitmap.Create;
  try
    Bar := TScrollAccess.Create(Form);
    Bar.Parent := Form;
    Bar.Controller := Ctl;
    Bar.Kind := sbVertical;
    Bar.SetBounds(0, 0, 12, 200);
    Bar.Min := 0;
    Bar.Max := 100;
    Bar.PageSize := 25;
    Bar.Position := 30;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(12, 200);
    Bar.SmokeRender(Bmp.Canvas, Rect(0, 0, 12, 200), 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      track := Reread.GetPixel(6, 195 - 16);
      { Down the middle: track, then thumb, nothing in between. }
      firstThumb := -1;
      for i := 16 to 199 - 16 do
      begin
        c := Reread.GetPixel(6, i);
        if c.red = track.red then Continue;
        firstThumb := i;
        Break;
      end;
      AssertTrue('there is a thumb', firstThumb > 0);
      thumb := Reread.GetPixel(6, firstThumb + 6);
      AssertTrue('it differs from the track', thumb.red <> track.red);
      AssertEquals('its first row is its own colour', thumb.red, Reread.GetPixel(6, firstThumb).red);
      { Across the middle of it: thumb from edge to edge. }
      i := firstThumb + 6;
      AssertEquals('its left column is its own colour', thumb.red, Reread.GetPixel(0, i).red);
      AssertEquals('its right column is its own colour', thumb.red, Reread.GetPixel(11, i).red);
    finally
      Reread.Free;
    end;
  finally
    Bmp.Free;
    Form.Free;
    Ctl.Free;
  end;
end;

procedure TTyScrollBarThumbColorTest.TestThumbHoverActiveStatesDiscriminate;
{ Batch4 follow-up: the thumb fill must react to the control's hover/press state
  via the TyScrollThumb:hover / :active rules. With distinct known colors for
  normal / hover / active, the thumb pixel must match the state-appropriate color:
    normal #00FF00 (green), hover #0000FF (blue), active #FF0000 (red).
  Same vertical bar (16x200, Min=0 Max=100 Page=25 Pos=0); the inset track is
  y in [16,184) and the thumb (25/125 of 168 ~= 33px) sits at ~y in [16,49),
  so sample at (8,30). Active takes precedence over hover (cascade).
  This fails with the old empty-state resolve (all three would be green). }
var
  Ctl: TTyStyleController;
  Bar: TScrollAccess;
  Form: TForm;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;

  procedure RenderThumb;
  begin
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(16, 200);
    Bar.SmokeRender(Bmp.Canvas, Rect(0, 0, 16, 200), 96);
  end;

  function ThumbPixel: TBGRAPixel;
  begin
    Reread := TBGRABitmap.Create(Bmp);
    try
      Result := Reread.GetPixel(8, 30);
    finally
      Reread.Free;
    end;
  end;

begin
  Ctl := TTyStyleController.Create(nil);
  Form := TForm.CreateNew(nil);
  Bmp := TBitmap.Create;
  try
    Ctl.LoadThemeCss(
      'TyScrollBar { background: #202020; border-radius: 0px; }' +
      'TyScrollThumb { background: #00FF00; border-radius: 0px; }' +
      'TyScrollThumb:hover { background: #0000FF; border-radius: 0px; }' +
      'TyScrollThumb:active { background: #FF0000; border-radius: 0px; }');
    Bar := TScrollAccess.Create(Form);
    Bar.Parent := Form;
    Bar.Controller := Ctl;
    Bar.Kind := sbVertical;
    Bar.SetBounds(0, 0, 16, 200);
    Bar.Min := 0;
    Bar.Max := 100;
    Bar.PageSize := 25;
    Bar.Position := 0;

    // idle: no hover, no press -> normal (green)
    Bar.SetHoverState(False);
    Bar.SetPressedState(False);
    RenderThumb;
    Px := ThumbPixel;
    AssertTrue('idle thumb green-dominant (G>200)', Px.green > 200);
    AssertTrue('idle thumb not red (R<80)',          Px.red < 80);
    AssertTrue('idle thumb not blue (B<80)',         Px.blue < 80);

    // hover: FHover=True -> :hover (blue)
    Bar.SetHoverState(True);
    Bar.SetPressedState(False);
    RenderThumb;
    Px := ThumbPixel;
    AssertTrue('hover thumb blue-dominant (B>200)', Px.blue > 200);
    AssertTrue('hover thumb not red (R<80)',         Px.red < 80);
    AssertTrue('hover thumb not green (G<80)',       Px.green < 80);

    // pressed: FPressed=True -> :active (red), takes precedence over hover
    Bar.SetHoverState(True);
    Bar.SetPressedState(True);
    RenderThumb;
    Px := ThumbPixel;
    AssertTrue('pressed thumb red-dominant (R>200)', Px.red > 200);
    AssertTrue('pressed thumb not green (G<80)',      Px.green < 80);
    AssertTrue('pressed thumb not blue (B<80)',       Px.blue < 80);
  finally
    Bmp.Free;
    Form.Free;
    Ctl.Free;
  end;
end;

{ TTyScrollBarMouseTest }

procedure TTyScrollBarMouseTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TTyScrollBarMouseTest.TearDown;
begin
  FForm.Free;
end;

procedure TTyScrollBarMouseTest.TestThumbDragMovesPosition;
var
  Bar: TScrollAccess;
  Track, ThumbR: TRect;
  CenterY: Integer;
begin
  Bar := TScrollAccess.Create(FForm);
  Bar.Parent := FForm;
  Bar.Font.PixelsPerInch := 96;
  Bar.Kind := sbVertical;
  Bar.SetBounds(0, 0, 16, 160);
  Bar.Min := 0;
  Bar.Max := 100;
  Bar.PageSize := 10;
  Bar.Position := 0;

  // The control now hit-tests/positions the thumb against the INSET track
  // (16px buttons at each end -> track y in [16,144)), so compute the thumb
  // against that same inset track to land the grab on it.
  Track := TyScrollTrackRect(Rect(0, 0, 16, 160), sbVertical,
    TyScrollButtonSize(Rect(0, 0, 16, 160), sbVertical));
  ThumbR := TyScrollThumbRect(Track, sbVertical, 0, 100, 0, 10);
  CenterY := (ThumbR.Top + ThumbR.Bottom) div 2;

  Bar.CallMouseDown(mbLeft, 8, CenterY);
  Bar.CallMouseMove(8, 140);   // toward bottom of the inset track
  Bar.CallMouseUp(mbLeft, 8, 140);

  AssertTrue(Format('thumb drag toward bottom moves Position substantially (actual %d)',
    [Bar.Position]), Bar.Position > 50);
end;

procedure TTyScrollBarMouseTest.TestTrackClickBelowThumbPagesDown;
var
  Bar: TScrollAccess;
begin
  Bar := TScrollAccess.Create(FForm);
  Bar.Parent := FForm;
  Bar.Font.PixelsPerInch := 96;
  Bar.Kind := sbVertical;
  Bar.SetBounds(0, 0, 16, 160);
  Bar.Min := 0;
  Bar.Max := 100;
  Bar.PageSize := 10;
  Bar.Position := 0;

  // Track is inset by 16px buttons at each end -> track y in [16,144); the
  // thumb at pos 0 sits at the top of it (~[16,27)). Click at y=100, which is
  // in the inset track below the thumb, to page down by one PageSize.
  Bar.CallMouseDown(mbLeft, 8, 100);

  AssertTrue(Format('track click below thumb pages down by ~PageSize (actual %d)',
    [Bar.Position]), Abs(Bar.Position - 10) <= 2);
end;

procedure TTyScrollBarMouseTest.TestDisabledScrollbarMouseIgnored;
var
  Bar: TScrollAccess;
  Track, ThumbR: TRect;
  CenterY: Integer;
begin
  Bar := TScrollAccess.Create(FForm);
  Bar.Parent := FForm;
  Bar.Font.PixelsPerInch := 96;
  Bar.Kind := sbVertical;
  Bar.SetBounds(0, 0, 16, 160);
  Bar.Min := 0;
  Bar.Max := 100;
  Bar.PageSize := 10;
  Bar.Position := 0;
  Bar.Enabled := False;

  // Thumb computed against the inset track (16px buttons each end); a disabled
  // bar must ignore the mouse regardless, so Position stays 0.
  Track := TyScrollTrackRect(Rect(0, 0, 16, 160), sbVertical,
    TyScrollButtonSize(Rect(0, 0, 16, 160), sbVertical));
  ThumbR := TyScrollThumbRect(Track, sbVertical, 0, 100, 0, 10);
  CenterY := (ThumbR.Top + ThumbR.Bottom) div 2;

  Bar.CallMouseDown(mbLeft, 8, CenterY);
  Bar.CallMouseMove(8, 140);
  Bar.CallMouseUp(mbLeft, 8, 140);

  AssertEquals('disabled scrollbar ignores mouse: Position unchanged', 0, Bar.Position);
end;

procedure TTyScrollBarMouseTest.TestArrowButtonsStepSmallChange;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(FForm);
  SA.Parent := FForm;
  SA.Kind := sbVertical;
  SA.SetBounds(0, 0, 16, 160);
  SA.Min := 0;
  SA.Max := 100;
  SA.PageSize := 10;
  SA.SmallChange := 5;
  SA.Position := 50;
  SA.DoMouseDown([], 8, 4);          // top arrow button (y in [0,16))
  AssertEquals('top arrow -SmallChange', 45, SA.Position);
  SA.DoMouseDown([], 8, 156);        // bottom arrow button (y in [144,160))
  AssertEquals('bottom arrow +SmallChange', 50, SA.Position);
end;

procedure TTyScrollBarMouseTest.TestScrollBarKeyboard;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(FForm);
  SA.Parent := FForm;
  SA.Kind := sbVertical;
  SA.Min := 0;
  SA.Max := 100;
  SA.PageSize := 10;
  SA.SmallChange := 1;
  SA.Position := 50;
  SA.DoKeyDown(VK_DOWN, []);  AssertEquals('down +small', 51, SA.Position);
  SA.DoKeyDown(VK_UP, []);    AssertEquals('up -small', 50, SA.Position);
  SA.DoKeyDown(VK_NEXT, []);  AssertEquals('pgdn +page', 60, SA.Position);
  SA.DoKeyDown(VK_PRIOR, []); AssertEquals('pgup -page', 50, SA.Position);
  SA.DoKeyDown(VK_HOME, []);  AssertEquals('home min', 0, SA.Position);
  SA.DoKeyDown(VK_END, []);   AssertEquals('end max', 100, SA.Position);
end;

{ TTyScrollBarAnimationTest }

procedure TTyScrollBarAnimationTest.TestThumbAnimatesMidwayThenSettles;
{ Arm the animating path 0->100 (headless seam, no handle needed), step the
  ease ~half of 120ms -> the displayed thumb position is strictly between old
  and new; another 120ms -> it settles exactly at the target. }
var
  Bar: TScrollAccess;
begin
  Bar := TScrollAccess.Create(nil);
  try
    Bar.Min := 0; Bar.Max := 100; Bar.PageSize := 10; Bar.Position := 0;
    Bar.SetPositionAnimating(100);   // arm animation 0->100
    Bar.AdvanceAnimation(60);         // ~half of 120ms
    AssertTrue('midway', (Bar.DisplayPos > 10) and (Bar.DisplayPos < 90));
    Bar.AdvanceAnimation(120);
    AssertTrue('settled', Abs(Bar.DisplayPos - 100) < 0.5);
  finally
    Bar.Free;
  end;
end;

procedure TTyScrollBarAnimationTest.TestDragSnapsThumbImmediately;
{ While dragging, the thumb must track the mouse instantly: a Position change
  with FDragging=True snaps DisplayPos to the new value with no animation. }
var
  Bar: TScrollAccess;
begin
  Bar := TScrollAccess.Create(nil);
  try
    Bar.Min := 0; Bar.Max := 100; Bar.PageSize := 10; Bar.Position := 0;
    Bar.SetDraggingState(True);
    Bar.Position := 70;
    AssertTrue('drag snaps thumb to new position immediately',
      Abs(Bar.DisplayPos - 70) < 0.5);
  finally
    Bar.Free;
  end;
end;

procedure TTyScrollBarAnimationTest.TestAnimationsEnabledDefaultsTrue;
var
  Bar: TTyScrollBar;
begin
  Bar := TTyScrollBar.Create(nil);
  try
    AssertTrue('AnimationsEnabled defaults True', Bar.AnimationsEnabled);
  finally
    Bar.Free;
  end;
end;

procedure TTyScrollBarAnimationTest.TestAnimationsEnabledIsPublished;
var
  Bar: TTyScrollBar;
begin
  Bar := TTyScrollBar.Create(nil);
  try
    AssertTrue('AnimationsEnabled is a published property (designer/streaming access)',
      IsPublishedProp(Bar, 'AnimationsEnabled'));
  finally
    Bar.Free;
  end;
end;

{ TTyScrollBarOnScrollTest }

procedure TTyScrollBarOnScrollTest.OnScrollHandler(Sender: TObject;
  ScrollCode: TScrollCode; var ScrollPos: Integer);
begin
  Inc(FFired);
  FLastCode := ScrollCode;
  FLastPos := ScrollPos;
  if FClampTo >= 0 then
    ScrollPos := FClampTo;   // prove the var parameter is honored
end;

procedure TTyScrollBarOnScrollTest.OnWheelHandler(Sender: TObject;
  Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
begin
  FWheelEventFired := True;
end;

procedure TTyScrollBarOnScrollTest.SetUp;
begin
  FBar := TTyScrollBar.Create(nil);
  FBar.Kind := sbVertical;
  FBar.Min := 0;
  FBar.Max := 100;
  FBar.PageSize := 10;
  FBar.SmallChange := 1;
  FBar.Position := 50;
  FFired := 0;
  FClampTo := -1;
  FBar.OnScroll := @OnScrollHandler;
end;

procedure TTyScrollBarOnScrollTest.TearDown;
begin
  FBar.Free;
end;

procedure TTyScrollBarOnScrollTest.TestKeyDownFiresScLineDown;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Kind := sbVertical; SA.Min := 0; SA.Max := 100; SA.SmallChange := 1;
    SA.Position := 50;
    SA.OnScroll := @OnScrollHandler;
    SA.DoKeyDown(VK_DOWN, []);
    AssertEquals('OnScroll fired once on VK_DOWN', 1, FFired);
    AssertTrue('code is scLineDown', FLastCode = scLineDown);
    AssertEquals('position increased by SmallChange', 51, SA.Position);
  finally
    SA.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestKeyUpFiresScLineUp;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Kind := sbVertical; SA.Min := 0; SA.Max := 100; SA.SmallChange := 1;
    SA.Position := 50;
    SA.OnScroll := @OnScrollHandler;
    SA.DoKeyDown(VK_UP, []);
    AssertTrue('code is scLineUp', FLastCode = scLineUp);
    AssertEquals('position decreased by SmallChange', 49, SA.Position);
  finally
    SA.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestPageDownFiresScPageDown;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Kind := sbVertical; SA.Min := 0; SA.Max := 100; SA.PageSize := 10;
    SA.Position := 50;
    SA.OnScroll := @OnScrollHandler;
    SA.DoKeyDown(VK_NEXT, []);
    AssertTrue('code is scPageDown', FLastCode = scPageDown);
    AssertEquals('position increased by PageSize', 60, SA.Position);
    SA.DoKeyDown(VK_PRIOR, []);
    AssertTrue('code is scPageUp', FLastCode = scPageUp);
    AssertEquals('position decreased by PageSize', 50, SA.Position);
  finally
    SA.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestHomeEndFireScTopScBottom;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Kind := sbVertical; SA.Min := 0; SA.Max := 100;
    SA.Position := 50;
    SA.OnScroll := @OnScrollHandler;
    SA.DoKeyDown(VK_HOME, []);
    AssertTrue('code is scTop', FLastCode = scTop);
    AssertEquals('position at Min', 0, SA.Position);
    SA.DoKeyDown(VK_END, []);
    AssertTrue('code is scBottom', FLastCode = scBottom);
    AssertEquals('position at Max', 100, SA.Position);
  finally
    SA.Free;
  end;
end;

{ #56. A host forwards the keys it gets to ScrollByKey and needs to know whether to pass a key
  on: True and Key zeroed when the bar used it, False and Key untouched when it did not. A
  disabled bar uses nothing, and a key already consumed (0) is not used twice. }
procedure TTyScrollBarOnScrollTest.TestScrollByKeyAnswersWhetherItUsedTheKey;
var
  bar: TTyScrollBar;
  k: Word;
begin
  bar := TTyScrollBar.Create(nil);
  try
    bar.Kind := sbVertical; bar.Min := 0; bar.Max := 100; bar.Position := 50;
    k := VK_NEXT;
    AssertTrue('PgDn is a bar key', bar.ScrollByKey(k));
    AssertEquals('and it is consumed', 0, k);
    AssertTrue('it moved the bar', bar.Position > 50);
    k := VK_A;
    AssertFalse('A is not', bar.ScrollByKey(k));
    AssertEquals('and is left for the host', VK_A, k);
    k := VK_LEFT;
    AssertFalse('Left is not, on a vertical bar', bar.ScrollByKey(k));
    AssertEquals('and is left too', VK_LEFT, k);
    k := 0;
    AssertFalse('a key already consumed is not used again', bar.ScrollByKey(k));
    bar.Enabled := False;
    k := VK_HOME;
    AssertFalse('a disabled bar uses nothing', bar.ScrollByKey(k));
    AssertEquals('and leaves the key', VK_HOME, k);
  finally
    bar.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestTrackPagingFiresScPageDown;
var
  Form: TForm;
  SA: TScrollAccess;
begin
  Form := TForm.CreateNew(nil);
  try
    SA := TScrollAccess.Create(Form);
    SA.Parent := Form;
    SA.Font.PixelsPerInch := 96;
    SA.Kind := sbVertical;
    SA.SetBounds(0, 0, 16, 160);
    SA.Min := 0; SA.Max := 100; SA.PageSize := 10; SA.Position := 0;
    SA.OnScroll := @OnScrollHandler;
    // Track is inset 16px each end -> track y in [16,144); thumb at pos 0 sits
    // at the top; click at y=100 (below thumb) pages down.
    SA.CallMouseDown(mbLeft, 8, 100);
    AssertTrue('track-paging-down fired OnScroll', FFired >= 1);
    AssertTrue('code is scPageDown', FLastCode = scPageDown);
  finally
    Form.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestVarScrollPosIsHonored;
var
  Key: Word;
begin
  FBar.Max := High(Integer);
  FBar.Position := FBar.Max - 1;
  FClampTo := FBar.Max - 42;
  Key := VK_DOWN;
  FBar.ScrollByKey(Key);
  AssertEquals('handler sees the full proposed position', FBar.Max, FLastPos);
  AssertEquals('var ScrollPos override is committed', FClampTo, FBar.Position);
end;

procedure TTyScrollBarOnScrollTest.TestWheelDownDecreasesPosition;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Min := 0; SA.Max := 100; SA.SmallChange := 1; SA.Position := 50;
    // wheel up (WheelDelta>0) scrolls content up -> scrollbar Position decreases.
    AssertTrue('wheel handled', SA.CallMouseWheel(120));
    AssertEquals('wheel-up decreases Position by SmallChange', 49, SA.Position);
  finally
    SA.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestWheelUpIncreasesPosition;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Min := 0; SA.Max := 100; SA.SmallChange := 1; SA.Position := 50;
    // wheel down (WheelDelta<0) -> Position increases.
    AssertTrue('wheel handled', SA.CallMouseWheel(-120));
    AssertEquals('wheel-down increases Position by SmallChange', 51, SA.Position);
  finally
    SA.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestWheelStepsBySmallChange;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Min := 0; SA.Max := 100; SA.SmallChange := 7; SA.Position := 50;
    SA.CallMouseWheel(-120);
    AssertEquals('wheel steps by SmallChange (7)', 57, SA.Position);
  finally
    SA.Free;
  end;
end;

procedure TTyScrollBarOnScrollTest.TestWheelStillFiresInheritedOnMouseWheel;
var
  SA: TScrollAccess;
begin
  SA := TScrollAccess.Create(nil);
  try
    SA.Min := 0; SA.Max := 100; SA.SmallChange := 1; SA.Position := 50;
    FWheelEventFired := False;
    SA.OnMouseWheel := @OnWheelHandler;   // published via base class (Task 1)
    SA.CallMouseWheel(-120);
    AssertTrue('inherited DoMouseWheel ran so OnMouseWheel fired', FWheelEventFired);
  finally
    SA.Free;
  end;
end;

{ A 100k-node tree can span 1.8 million pixels. On this tall track, the
  position-to-pixel product was already larger than High(Integer). }

procedure TTyScrollBarHugeRangeTest.TestHugeRangeThumbAtMaxIsAtBottom;
const
  { Scrollbar geometry: 12 px wide, 1320 px tall vertical bar at 96 DPI.
    Button size = 12 (= cross-axis width).
    Track: top = 12, bottom = 1308 → TrackLen = 1296 px. }
  TrackTop    = 12;
  TrackBottom = 1308;
var
  Track, ThumbR: TRect;
  FreeSpace, ThumbLen, TrackLen: Integer;
begin
  Track := Rect(0, TrackTop, 12, TrackBottom);

  { Position = Max (1800000): thumb must sit at the bottom of the track. }
  ThumbR := TyScrollThumbRect(Track, sbVertical, 0, 1800000, 1800000, 380);

  TrackLen  := TrackBottom - TrackTop;   { 1296 }
  ThumbLen  := ThumbR.Bottom - ThumbR.Top;
  FreeSpace := TrackLen - ThumbLen;

  AssertTrue(
    Format('huge-range thumb at Max: thumb bottom must equal track bottom ' +
           '(ThumbR.Bottom=%d, TrackBottom=%d)', [ThumbR.Bottom, TrackBottom]),
    ThumbR.Bottom = TrackBottom);
  AssertTrue(
    Format('huge-range thumb at Max: Offset must equal FreeSpace ' +
           '(ThumbR.Top - TrackTop=%d, FreeSpace=%d)',
           [ThumbR.Top - TrackTop, FreeSpace]),
    (ThumbR.Top - TrackTop) = FreeSpace);
end;

{ Max - Min is 2^32 - 1 and the span with the page 1.5 x 2^32: neither is an Integer. }
procedure TTyScrollBarHugeRangeTest.TestFullIntegerRangeThumbGeometry;
var
  Track, Thumb: TRect;
  MinPos, MaxPos: Integer;
begin
  MinPos := Low(Integer);
  MaxPos := High(Integer);
  Track := Rect(0, 0, 10, 300);
  Thumb := TyScrollThumbRect(Track, sbVertical, MinPos, MaxPos, 0, MaxPos);
  AssertEquals('page is just under a third of the total span', 99, Thumb.Height);
  AssertEquals('zero is halfway through the range', 100, Thumb.Top);
  Thumb := TyScrollThumbRect(Track, sbVertical, MinPos, MaxPos, MaxPos - 1, MaxPos);
  AssertEquals('the last unit remains distinguishable from the endpoint', 299, Thumb.Bottom);
  Thumb := TyScrollThumbRect(Track, sbVertical, MinPos, MaxPos, MaxPos, MaxPos);
  AssertEquals('Max reaches the exact end of the track', 300, Thumb.Bottom);
end;

{ Dragged back out, the distance along the range is 2^32 - 1 again: the drag must reach -1 at
  the middle and exactly Max at the end, not wrap round to the bottom. }
procedure TTyScrollBarHugeRangeTest.TestFullIntegerRangeDeferredDrag;
var
  Bar: TTyScrollBar;
  Track, Thumb: TRect;
  MinPos, MaxPos: Integer;
begin
  MinPos := Low(Integer);
  MaxPos := High(Integer);
  Bar := TTyScrollBar.Create(nil);
  try
    Bar.Kind := sbHorizontal;
    Bar.MirrorHorizontal := True;
    Bar.LiveTracking := False;
    Bar.SetBounds(0, 0, 200, 16);
    Bar.Min := MinPos;
    Bar.Max := MaxPos;
    Bar.PageSize := 1;
    Bar.Position := MinPos;
    Track := TyScrollTrackRect(Bar.ClientRect, Bar.Kind, TyScrollButtonSize(Bar.ClientRect, Bar.Kind));
    Thumb := TyScrollThumbRect(Track, Bar.Kind, MinPos, MaxPos, MinPos, Bar.PageSize, True);
    Bar.BeginThumbDrag(Thumb.Left);
    Bar.DragThumbTo(Thumb.Left - (Track.Width - Thumb.Width) div 2);
    AssertEquals('half of the full range rounded down', -1, Bar.TrackPosition);
    Bar.DragThumbTo(Track.Left);
    AssertEquals('the mirrored track ends at Max', MaxPos, Bar.TrackPosition);
    AssertEquals('the drag has not committed yet', MinPos, Bar.Position);
    Bar.EndThumbDrag;
    AssertEquals('release commits the exact endpoint', MaxPos, Bar.Position);
  finally
    Bar.Free;
  end;
end;

{ Min set first, past the default Max of 100: the range is inverted until Max follows, and the
  position must end up inside the range then. }
procedure TTyScrollBarHugeRangeTest.TestLargeMinClampsWhenRangeBecomesValid;
var
  Bar: TTyScrollBar;
  MinPos: Integer;
begin
  MinPos := 1 shl 30;
  Bar := TTyScrollBar.Create(nil);
  try
    Bar.Min := MinPos;
    Bar.Max := MinPos + 100;
    AssertEquals('the position is within the configured range', MinPos, Bar.Position);
  finally
    Bar.Free;
  end;
end;

{ Position + step taken in 32 bits wraps past High(Integer) to the far end; every step stops at
  Min or Max instead. }
procedure TTyScrollBarHugeRangeTest.TestIntegerStepsSaturateAtBothEnds;
var
  Bar: TScrollAccess;
  MinPos, MaxPos, Page: Integer;
  Key: Word;
begin
  MinPos := Low(Integer);
  MaxPos := High(Integer);
  Page := 1 shl 20;
  Bar := TScrollAccess.Create(nil);
  try
    Bar.Min := MinPos;
    Bar.Max := MaxPos;
    Bar.PageSize := Page;
    Bar.Position := 10;
    Key := VK_NEXT;
    Bar.ScrollByKey(Key);
    AssertEquals('PageDown uses the full PageSize by default', Page + 10, Bar.Position);
    Bar.LargeChange := MaxPos;
    Key := VK_NEXT;
    Bar.ScrollByKey(Key);
    AssertEquals('paging past Max stops there', MaxPos, Bar.Position);
    Bar.SmallChange := MaxPos;
    Bar.Position := MinPos + 1;
    Bar.CallMouseWheel(120);
    AssertEquals('wheeling past Min stops there', MinPos, Bar.Position);
    Bar.SmallChange := MaxPos div 2 + 1;
    Bar.Position := 1;
    Bar.CallMouseDown(mbLeft, Bar.Width div 2, Bar.Height - 2);
    AssertEquals('the arrow takes a full SmallChange step', MaxPos div 2 + 2, Bar.Position);
    Bar.RepeatStep;
    AssertEquals('the arrow repeat saturates at Max', MaxPos, Bar.Position);
    Bar.CallMouseUp(mbLeft, Bar.Width div 2, Bar.Height - 2);
  finally
    Bar.Free;
  end;
end;

{ A Single lerp turns High(Integer) into 2^31, which is no Integer: the eased thumb at Max must
  be exactly Max. }
procedure TTyScrollBarHugeRangeTest.TestAnimationPreservesIntegerEndpoints;
var
  Bar: TScrollAccess;
  MinPos, MaxPos: Integer;
begin
  MinPos := Low(Integer);
  MaxPos := High(Integer);
  Bar := TScrollAccess.Create(nil);
  try
    Bar.Min := MinPos;
    Bar.Max := MaxPos;
    Bar.Position := MinPos;
    Bar.SetPositionAnimating(MaxPos);
    AssertEquals('the animation starts exactly at Min', MinPos, Bar.DisplayPos);
    Bar.AdvanceAnimation(60);
    AssertTrue('midway through the full span', (Bar.DisplayPos > MinPos) and (Bar.DisplayPos < MaxPos));
    Bar.AdvanceAnimation(60);
    AssertEquals('settles exactly at Max', MaxPos, Bar.DisplayPos);
    Bar.SetPositionAnimating(MinPos + 1);
    Bar.AdvanceAnimation(120);
    AssertEquals('settles one unit away from Min', MinPos + 1, Bar.DisplayPos);
  finally
    Bar.Free;
  end;
end;

procedure TTyScrollBarHugeRangeTest.TestIntegerPropertiesRoundTrip;
var
  Bar, Restored: TTyScrollBar;
  Binary, FormText: TMemoryStream;
  MinPos, MaxPos, Step: Integer;
  Text: string;
begin
  MinPos := Low(Integer);
  MaxPos := High(Integer);
  Step := 1 shl 30;
  Bar := TTyScrollBar.Create(nil);
  Restored := TTyScrollBar.Create(nil);
  Binary := TMemoryStream.Create;
  FormText := TMemoryStream.Create;
  try
    Bar.Min := MinPos;
    Bar.Max := MaxPos;
    Bar.Position := MaxPos - 1;
    Bar.PageSize := Step;
    Bar.SmallChange := Step + 1;
    Bar.LargeChange := Step + 2;
    Binary.WriteComponent(Bar);
    Binary.Position := 0;
    ObjectBinaryToText(Binary, FormText);
    SetString(Text, PChar(FormText.Memory), FormText.Size);
    AssertTrue('the form text holds Low(Integer)', Pos('Min = -2147483648', Text) > 0);
    AssertTrue('and High(Integer)', Pos('Max = 2147483647', Text) > 0);
    FormText.Position := 0;
    Binary.Clear;
    ObjectTextToBinary(FormText, Binary);
    Binary.Position := 0;
    Binary.ReadComponent(Restored);
    AssertEquals('Min', MinPos, Restored.Min);
    AssertEquals('Max', MaxPos, Restored.Max);
    AssertEquals('Position', MaxPos - 1, Restored.Position);
    AssertEquals('PageSize', Step, Restored.PageSize);
    AssertEquals('SmallChange', Step + 1, Restored.SmallChange);
    AssertEquals('LargeChange', Step + 2, Restored.LargeChange);
  finally
    FormText.Free;
    Binary.Free;
    Restored.Free;
    Bar.Free;
  end;
end;

type
  { What a form is to its .lfm: the root whose published methods the file binds by name. }
  TScrollHostForm = class(TWinControl)
  private
    FSetTo: Integer;
    FSeen: Integer;
    FCalls: Integer;
  published
    Bar: TTyScrollBar;
    procedure BarScroll(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
  end;

procedure TScrollHostForm.BarScroll(Sender: TObject; ScrollCode: TScrollCode;
  var ScrollPos: Integer);
begin
  Inc(FCalls);
  FSeen := ScrollPos;
  ScrollPos := FSetTo;
end;

{ TTyScrollBarLclCompatTest }

procedure TTyScrollBarLclCompatTest.Scrolled(Sender: TObject; ScrollCode: TScrollCode;
  var ScrollPos: Integer);
begin
  FSeen := ScrollPos;
  ScrollPos := FSetTo;
end;

{ Property by property against the LCL's own TScrollBar: the very same type, not one that
  merely holds the same values. The steps are the exception the LCL makes itself: its
  SmallChange and LargeChange are TScrollBarInc (1..32767); here they are Integer, which holds
  every TScrollBarInc both ways round (LargeChange needs its 0, "page by PageSize"). }
procedure TTyScrollBarLclCompatTest.TestRangePropertiesHaveTheLclTypes;
const
  Same: array[0..5] of string = ('Min', 'Max', 'Position', 'PageSize', 'OnChange', 'OnScroll');
  Steps: array[0..1] of string = ('SmallChange', 'LargeChange');
var
  n: string;
  ty, lcl: PPropInfo;
  lclData: PTypeData;
begin
  for n in Same do
  begin
    ty := GetPropInfo(TTyScrollBar, n);
    lcl := GetPropInfo(TScrollBar, n);
    AssertTrue(n + ' is published on both', (ty <> nil) and (lcl <> nil));
    AssertEquals(n + ' has the LCL''s type', string(lcl^.PropType^.Name),
      string(ty^.PropType^.Name));
    AssertTrue(n + ' is the very same type', lcl^.PropType = ty^.PropType);
  end;
  for n in Steps do
  begin
    ty := GetPropInfo(TTyScrollBar, n);
    lcl := GetPropInfo(TScrollBar, n);
    AssertTrue(n + ' is published on both', (ty <> nil) and (lcl <> nil));
    AssertTrue(n + ' is an Integer', ty^.PropType = TypeInfo(Integer));
    lclData := GetTypeData(lcl^.PropType);
    AssertTrue(n + ': the LCL''s is a range inside it',
      (lcl^.PropType^.Kind = tkInteger) and
      (lclData^.OrdType in [otSByte, otUByte, otSWord, otUWord, otSLong]));
  end;
end;

{ Compile-time proof first: a variable of the LCL's TScrollEvent, and a TScrollBar's own
  OnScroll, go into OnScroll as they are and come back out. Then the value the handler writes
  is the position, a negative one too. }
procedure TTyScrollBarLclCompatTest.TestAnLclScrollEventIsAssignedInCode;
var
  handler: StdCtrls.TScrollEvent;
  lcl: TScrollBar;
  bar: TTyScrollBar;
  key: Word;
begin
  handler := @Scrolled;
  lcl := TScrollBar.Create(nil);
  bar := TTyScrollBar.Create(nil);
  try
    lcl.OnScroll := handler;
    bar.OnScroll := lcl.OnScroll;
    handler := nil;
    handler := bar.OnScroll;
    AssertTrue('the handler comes back out', Assigned(handler));
    bar.Min := -100;
    bar.Max := 100;
    bar.Position := 0;
    FSetTo := -5;
    key := VK_DOWN;
    bar.ScrollByKey(key);
    AssertEquals('the handler saw the proposed value', 1, FSeen);
    AssertEquals('the negative value it wrote is the position', -5, bar.Position);
  finally
    bar.Free;
    lcl.Free;
  end;
end;

{ A form file binds OnScroll by name through RTTI: nothing compares the handler's signature with
  the property's type, so the handler is called through the property's type. With a 64-bit
  ScrollPos a handler written for TScrollBar wrote only the low half: -5 came back as
  4294967291 and the bar went to Max. }
procedure TTyScrollBarLclCompatTest.TestAHandlerBoundFromAFormFileWritesTheWholeValue;
const
  Lfm =
    'object Host: TScrollHostForm' + LineEnding +
    '  object Bar: TTyScrollBar' + LineEnding +
    '    Min = -100' + LineEnding +
    '    Max = 100' + LineEnding +
    '    OnScroll = BarScroll' + LineEnding +
    '  end' + LineEnding +
    'end' + LineEnding;
var
  host: TScrollHostForm;
  txt: TStringStream;
  bin: TMemoryStream;
  key: Word;
begin
  host := TScrollHostForm.Create(nil);
  txt := TStringStream.Create(Lfm);
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(host);
    AssertNotNull('the bar was read', host.Bar);
    AssertTrue('OnScroll is bound', Assigned(host.Bar.OnScroll));
    host.FSetTo := -5;
    key := VK_DOWN;
    host.Bar.ScrollByKey(key);
    AssertEquals('the handler ran once', 1, host.FCalls);
    AssertEquals('it saw the proposed value', 1, host.FSeen);
    AssertEquals('what it wrote is the position', -5, host.Bar.Position);
  finally
    bin.Free;
    txt.Free;
    host.Free;
  end;
end;

{ Written to a form file and read into another root, OnScroll names the handler and is bound to
  the new root's method. }
procedure TTyScrollBarLclCompatTest.TestOnScrollRoundTripsThroughAFormFile;
var
  a, b: TScrollHostForm;
  bin, txt: TMemoryStream;
  s: string;
  key: Word;
begin
  a := TScrollHostForm.Create(nil);
  b := TScrollHostForm.Create(nil);
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    a.Name := 'Host';
    a.Bar := TTyScrollBar.Create(a);
    a.Bar.Name := 'Bar';
    a.Bar.Parent := a;
    a.Bar.Min := -100;
    a.Bar.OnScroll := @a.BarScroll;
    bin.WriteComponent(a);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(s, PChar(txt.Memory), txt.Size);
    AssertTrue('the form file names the handler', Pos('OnScroll = BarScroll', s) > 0);
    txt.Position := 0;
    bin.Clear;
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(b);
    AssertNotNull('the bar was read', b.Bar);
    AssertEquals('Min', -100, b.Bar.Min);
    b.FSetTo := -7;
    key := VK_UP;
    b.Bar.ScrollByKey(key);
    AssertEquals('the new root''s handler ran', 1, b.FCalls);
    AssertEquals('the old root''s did not', 0, a.FCalls);
    AssertEquals('it saw the proposed value', -1, b.FSeen);
    AssertEquals('what it wrote is the position', -7, b.Bar.Position);
  finally
    txt.Free;
    bin.Free;
    b.Free;
    a.Free;
  end;
end;

{ 镜像式赋值(宿主滚完之后把位置同步给滑块)**必须直接落位**。

  内容已经滚过去了,滑块再缓动追上去就是"不跟手" —— 用户看到的是
  表格内容在动、滑块慢半拍。缓动只在"用户点滑道让它跳过去"那种场景才有意义。 }
procedure TTyScrollBarDragTest.TestSnappedPositionKillsAPendingEase;
var
  sb: TScrollAccess;
begin
  sb := TScrollAccess.Create(nil);
  try
    sb.Min := 0;
    sb.Max := 100;
    sb.Position := 0;

    { 先武装一次缓动(这个测试缝绕过"有没有窗口句柄"的判断)。 }
    sb.SetPositionAnimating(100);
    AssertTrue('前置条件:缓动已武装,显示位置还没到终点',
      sb.DisplayPos < 100);

    { 镜像式赋值:显示位置必须**立刻**就是新值,不能还在半路。 }
    sb.SetPositionSnapped(40);
    AssertEquals('逻辑位置', 40, sb.Position);
    AssertEquals('显示位置必须立刻落位,不能还在缓动', 40.0, sb.DisplayPos, 0.01);
  finally
    sb.Free;
  end;
end;

{ 缓动必须按**真实经过的时间**推进,不能按"定时器名义间隔"累加。

  界面忙的时候(比如网格重绘一帧要 100ms)定时器会被饿死:名义 16ms 一步的话,
  120ms 的缓动要 7-8 次滴答才走完,而每次滴答实际隔了 100ms —— 于是缓动
  被拉成将近 1 秒。按真实时间推进时,一次迟到的滴答会把该走的进度一次补齐。 }
procedure TTyScrollBarDragTest.TestEaseAdvancesByRealElapsedTime;
var
  sb: TScrollAccess;
  fake: TFakeClockScroll;
begin
  sb := TScrollAccess.Create(nil);
  try
    sb.Min := 0;
    sb.Max := 100;
    sb.Position := 0;
    sb.SetPositionAnimating(100);

    { 这里**必须走 HandleTimer**,而不是直接调 AdvanceAnimation ——
      "按真实时间推进"这个决定就在 HandleTimer 里,绕过它测的是另一回事
      (第一版测试正是这么写的,变异掉 HandleTimer 也照样绿)。 }
  finally
    sb.Free;
  end;

  fake := TFakeClockScroll.Create(nil);
  try
    fake.Min := 0;
    fake.Max := 100;
    fake.Position := 0;
    fake.SetPositionAnimating(100);
    AssertTrue('前置条件:缓动已武装', fake.DisplayPos < 100);

    { 一拍迟到 1000ms(界面卡住的情形)→ 应当一次把缓动补齐,而不是只走 16ms。 }
    fake.Tick(1000);
    AssertEquals('迟到的一拍应当把缓动一次补齐', 100.0, fake.DisplayPos, 0.01);
  finally
    fake.Free;
  end;
end;

{ ── LiveTracking ──────────────────────────────────────────────────────────── }

procedure TTyScrollBarLiveTrackingTest.OnBarChange(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TTyScrollBarLiveTrackingTest.OnBarScroll(Sender: TObject;
  ScrollCode: TScrollCode; var ScrollPos: Integer);
begin
  FCodes := FCodes + GetEnumName(TypeInfo(TScrollCode), Ord(ScrollCode)) + ';';
  if ScrollCode = scTrack then FLastTrackProposal := ScrollPos;
end;

procedure TTyScrollBarLiveTrackingTest.SetUp;
begin
  FBar := TTyScrollBar.Create(nil);
  FBar.Kind := sbVertical;
  FBar.SetBounds(0, 0, 12, 200);
  FBar.Min := 0;
  FBar.Max := 100;
  FBar.PageSize := 10;
  FBar.Position := 0;
  FBar.OnChange := @OnBarChange;
  FBar.OnScroll := @OnBarScroll;
  FChanges := 0;
  FCodes := '';
  FLastTrackProposal := -1;
end;

procedure TTyScrollBarLiveTrackingTest.TearDown;
begin
  FreeAndNil(FBar);
end;

procedure TTyScrollBarLiveTrackingTest.TestLiveTrackingDefaultsTrueAndIsPublished;
var
  pi: PPropInfo;
begin
  { 出厂值必须是"照旧" —— 这道缝是加给已经发布的控件的,默认换行为就是给每一张
    现有窗体换行为。 }
  AssertTrue('LiveTracking 出厂为 True', FBar.LiveTracking);
  pi := GetPropInfo(FBar, 'LiveTracking');
  AssertTrue('LiveTracking 是 published(设计器/流式化都要够得着)', pi <> nil);
  { 只写属性会让 IDE 报 Cannot read property,而没有 default 子句的话
    TWriter 每次都会把它写进 .lfm。两条都要。 }
  AssertTrue('可读', pi^.GetProc <> nil);
  AssertTrue('可写', pi^.SetProc <> nil);
  AssertEquals('default 子句声明为 True', 1, pi^.Default);
end;

procedure TTyScrollBarLiveTrackingTest.TestLiveDragCommitsEveryMove;
begin
  { 打开时的行为必须**逐字不变**:每一步拖动都落到 Position 上。 }
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(20);
  AssertTrue('实时模式下第一步就动了 Position', FBar.Position > 0);
  AssertEquals('拖动中 TrackPosition 就是 Position', FBar.Position, FBar.TrackPosition);
  AssertTrue('实时模式下每一步都发 OnChange', FChanges >= 1);
  FBar.EndThumbDrag;
end;

procedure TTyScrollBarLiveTrackingTest.TestDeferredDragLeavesPositionAlone;
begin
  FBar.LiveTracking := False;
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(20);
  FBar.DragThumbTo(40);
  FBar.DragThumbTo(60);
  AssertEquals('关掉之后拖动过程中 Position 一动不动', 0, FBar.Position);
  AssertEquals('也一次 OnChange 都没有', 0, FChanges);
end;

procedure TTyScrollBarLiveTrackingTest.TestDeferredDragMovesTheThumbAnyway;
var
  pending: Integer;
begin
  { 推迟的是**提交**,不是拇指。拇指不动的拖动就是个死控件。 }
  FBar.LiveTracking := False;
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(60);
  pending := FBar.TrackPosition;
  AssertTrue(Format('拇指跟着走了(TrackPosition=%d)', [pending]), pending > 0);
  AssertEquals('而 Position 还留在原处', 0, FBar.Position);
  FBar.EndThumbDrag;
  AssertEquals('松手之后落到的正是拖到的那个值', pending, FBar.Position);
end;

procedure TTyScrollBarLiveTrackingTest.TestDeferredDragCommitsOnRelease;
var
  live, deferred: Integer;
begin
  { 两种模式**落点必须一样** —— 差别只在中途。 }
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(20);
  FBar.DragThumbTo(55);
  FBar.EndThumbDrag;
  live := FBar.Position;

  FBar.Position := 0;
  FBar.LiveTracking := False;
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(20);
  FBar.DragThumbTo(55);
  FBar.EndThumbDrag;
  deferred := FBar.Position;

  AssertTrue('前置条件:这一串拖动确实滚出去了', live > 0);
  AssertEquals('推迟提交与实时提交落在同一个位置', live, deferred);
end;

procedure TTyScrollBarLiveTrackingTest.TestDeferredDragStillFiresScTrack;
begin
  { 原生滚动条在关掉实时跟随时**照样**发 SB_THUMBTRACK,宿主自己决定理不理。
    宿主想在拖动中预览(行号提示之类)就靠这个,不发的话这个模式只剩"卡住"。 }
  FBar.LiveTracking := False;
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(60);
  AssertTrue('拖动中仍然发 scTrack', Pos('scTrack', FCodes) > 0);
  AssertTrue(Format('scTrack 带的是**建议值**而不是旧值(%d)', [FLastTrackProposal]),
    FLastTrackProposal > 0);
  AssertEquals('但 Position 依然没动', 0, FBar.Position);
  FBar.EndThumbDrag;
end;

procedure TTyScrollBarLiveTrackingTest.TestDeferredDragFiresOneOnChange;
begin
  { 整个手势换来一次 OnChange —— 这正是 goThumbTracking 关掉之后宿主买到的东西。 }
  FBar.LiveTracking := False;
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(20);
  FBar.DragThumbTo(40);
  FBar.DragThumbTo(60);
  FBar.DragThumbTo(80);
  AssertEquals('拖动全程 0 次 OnChange', 0, FChanges);
  FBar.EndThumbDrag;
  AssertEquals('松手一次 OnChange', 1, FChanges);
  AssertTrue('并且发了 scPosition', Pos('scPosition', FCodes) > 0);
  AssertTrue('也发了 scEndScroll', Pos('scEndScroll', FCodes) > 0);
end;

procedure TTyScrollBarLiveTrackingTest.TestDeferredModeLeavesDiscreteStepsImmediate;
begin
  { 只有拖动这一个连续手势被推迟。方向键/翻页/滚轮是离散的一步,原生也不推迟 ——
    推迟它们等于把控件按坏了。 }
  FBar.LiveTracking := False;
  TScrollAccess(FBar).DoKeyDown(VK_DOWN, []);
  AssertTrue('方向键仍然立刻改 Position', FBar.Position > 0);
  AssertTrue('并且立刻发 OnChange', FChanges >= 1);

  FChanges := 0;
  TScrollAccess(FBar).CallMouseWheel(-120);
  AssertTrue('滚轮也仍然立刻生效', FChanges >= 1);
end;

procedure TTyScrollBarLiveTrackingTest.TestTrackPositionEqualsPositionOutsideADrag;
begin
  { 手势之外这两个数必须是同一个,否则宿主会读到一个陈旧的"待提交值"。 }
  FBar.LiveTracking := False;
  FBar.Position := 37;
  AssertEquals('没在拖动时两者相等', FBar.Position, FBar.TrackPosition);
  FBar.BeginThumbDrag(0);
  FBar.DragThumbTo(70);
  FBar.EndThumbDrag;
  AssertEquals('拖完之后两者又相等', FBar.Position, FBar.TrackPosition);
end;


type
  { #180: scroll bars, track bars, the calendar, the colour bar and the calculator. }
  TInput180Test = class(TTestCase)
  private
    FForm: TForm;
    FCodes: string;
    FChanges: Integer;
    procedure Scrolled(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
    procedure Changed(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheArrowsAcrossTheBarAreNotItsOwn;
    procedure TestTheArrowsAcrossTheTrackBarMoveIt;
    procedure TestTurningTheBarTurnsItsBounds;
    procedure TestMinAndMaxMovingPositionAreTold;
    procedure TestAHeldButtonRepeats;
    procedure TestEveryScrollEndsWithEndScroll;
    procedure TestTheCalendarsArrowsWalkTheMonthsView;
    procedure TestMinDateAndMaxDateCannotCross;
    procedure TestTheColourBarKeepsHueAndSatInRange;
    procedure TestAClickOnAKeyFocusesTheCalculator;
  end;

var
  Input180WidgetSet: Boolean = False;

type
  TScroll180 = class(TTyScrollBar);
  TTrack180 = class(TTyTrackBar);
  TCal180 = class(TTyCalendar);

procedure TInput180Test.Scrolled(Sender: TObject; ScrollCode: TScrollCode; var ScrollPos: Integer);
begin
  FCodes := FCodes + IntToStr(Ord(ScrollCode)) + ',';
end;

procedure TInput180Test.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TInput180Test.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FCodes := '';
  FChanges := 0;
end;

procedure TInput180Test.TearDown;
begin
  FreeAndNil(FForm);
end;

{ On 4.0 a scroll bar never has the focus: the keys reach it through ScrollByKey, forwarded by
  whatever it scrolls. An app forwarding one key to both of its bars must find the arrows across
  each bar left for the other one. }
procedure TInput180Test.TestTheArrowsAcrossTheBarAreNotItsOwn;
var sb: TScroll180; k: Word;
begin
  sb := TScroll180.Create(FForm);
  sb.Kind := sbVertical;
  sb.Max := 100;
  sb.Position := 50;
  k := VK_RIGHT;
  AssertFalse('Right is not a vertical bar''s key', sb.ScrollByKey(k));
  AssertEquals('it is left for the horizontal one', VK_RIGHT, k);
  AssertEquals('and the bar does not move', 50, sb.Position);
  k := VK_DOWN;
  AssertTrue('setup: Down is its own', sb.ScrollByKey(k));
  AssertEquals('', 51, sb.Position);
end;

procedure TInput180Test.TestTheArrowsAcrossTheTrackBarMoveIt;
var tb: TTrack180; k: Word;
begin
  tb := TTrack180.Create(FForm);
  tb.Max := 10;
  tb.Position := 5;
  k := VK_UP;
  tb.KeyDown(k, []);
  AssertEquals('Up on a horizontal track bar is more', 6, tb.Position);
  AssertEquals('and the key is taken', 0, k);
  k := VK_DOWN;
  tb.KeyDown(k, []);
  AssertEquals('Down is less', 5, tb.Position);
  tb.Orientation := toVertical;
  k := VK_RIGHT;
  tb.KeyDown(k, []);
  AssertEquals('Right on a vertical one is more', 6, tb.Position);
  k := VK_LEFT;
  tb.KeyDown(k, []);
  AssertEquals('Left is less', 5, tb.Position);
end;

procedure TInput180Test.TestTurningTheBarTurnsItsBounds;
var sb: TTyScrollBar;
begin
  sb := TTyScrollBar.Create(FForm);
  sb.Kind := sbHorizontal;
  sb.SetBounds(0, 0, 200, 17);
  sb.Kind := sbVertical;
  AssertEquals('the thickness goes across', 17, sb.Width);
  AssertEquals('and the length along', 200, sb.Height);
end;

procedure TInput180Test.TestMinAndMaxMovingPositionAreTold;
var sb: TTyScrollBar;
begin
  sb := TTyScrollBar.Create(FForm);
  sb.Max := 100;
  sb.Position := 80;
  sb.OnChange := @Changed;
  sb.Max := 50;
  AssertEquals('a lower Max moves Position', 50, sb.Position);
  AssertEquals('and says so', 1, FChanges);
  sb.Position := 10;
  FChanges := 0;
  sb.Min := 20;
  AssertEquals('a higher Min too', 20, sb.Position);
  AssertEquals('told', 1, FChanges);
end;

procedure TInput180Test.TestAHeldButtonRepeats;
var sb: TScroll180;
begin
  sb := TScroll180.Create(FForm);
  sb.Kind := sbVertical;
  sb.SetBounds(0, 0, 17, 200);
  sb.Max := 100;
  sb.Position := 50;
  sb.MouseDown(mbLeft, [], 8, sb.Height - 3);   // the down button
  AssertEquals('the press steps once', 51, sb.Position);
  sb.RepeatStep;
  sb.RepeatStep;
  AssertEquals('held, it goes on', 53, sb.Position);
  sb.MouseUp(mbLeft, [], 8, sb.Height - 3);
  sb.RepeatStep;
  AssertEquals('released, it stops', 53, sb.Position);
  sb.Position := 0;
  sb.MouseDown(mbLeft, [], 8, 120);   // the track below the thumb, mid-way
  AssertTrue('the track pages', sb.Position > 0);
  sb.RepeatStep; sb.RepeatStep; sb.RepeatStep; sb.RepeatStep; sb.RepeatStep;
  sb.RepeatStep; sb.RepeatStep; sb.RepeatStep; sb.RepeatStep; sb.RepeatStep;
  AssertTrue(Format('and stops when the thumb reaches the press (%d)', [sb.Position]),
    sb.Position < 100);
  sb.MouseUp(mbLeft, [], 8, 120);
end;

procedure TInput180Test.TestEveryScrollEndsWithEndScroll;
var sb: TScroll180; e: string;
begin
  sb := TScroll180.Create(FForm);
  sb.Kind := sbVertical;
  sb.SetBounds(0, 0, 17, 200);
  sb.Max := 100;
  sb.Position := 50;
  sb.OnScroll := @Scrolled;
  e := IntToStr(Ord(scEndScroll)) + ',';
  sb.MouseDown(mbLeft, [], 8, sb.Height - 3);
  sb.MouseUp(mbLeft, [], 8, sb.Height - 3);
  AssertEquals('a button press: a line, then its end',
    IntToStr(Ord(scLineDown)) + ',' + e, FCodes);
  FCodes := '';
  AssertTrue('setup: the wheel is taken', sb.DoMouseWheel([], -120, Point(5, 5)));
  AssertEquals('the wheel goes through OnScroll too',
    IntToStr(Ord(scLineDown)) + ',' + e, FCodes);
end;

procedure TInput180Test.TestTheCalendarsArrowsWalkTheMonthsView;
var c: TCal180; k: Word;
begin
  c := TCal180.Create(FForm);
  c.SetBounds(0, 0, 260, 240);
  c.DateTime := EncodeDate(2026, 5, 15);
  c.MouseDown(mbLeft, [], c.Width div 2, 4);   // the title zooms out
  AssertTrue('setup: the months view', c.ViewMode = cvmMonths);
  k := VK_RIGHT;
  c.KeyDown(k, []);
  AssertEquals('Right in the months view is the next month', 6, MonthOf(c.DateTime));
  AssertEquals('the day stays', 15, DayOf(c.DateTime));
  k := VK_DOWN;
  c.KeyDown(k, []);
  AssertEquals('Down is four months on', 10, MonthOf(c.DateTime));
  c.MouseDown(mbLeft, [], c.Width div 2, 4);
  AssertTrue('setup: the years view', c.ViewMode = cvmYears);
  k := VK_LEFT;
  c.KeyDown(k, []);
  AssertEquals('Left in the years view is a year back', 2025, YearOf(c.DateTime));
  c.MouseDown(mbLeft, [], c.Width div 2, 4);
  AssertTrue('setup: the decades view', c.ViewMode = cvmDecades);
  k := VK_RIGHT;
  c.KeyDown(k, []);
  AssertEquals('Right in the decades view is a decade on', 2035, YearOf(c.DateTime));
end;

procedure TInput180Test.TestMinDateAndMaxDateCannotCross;
var c: TTyCalendar;
begin
  c := TTyCalendar.Create(FForm);
  c.MaxDate := EncodeDate(2026, 1, 1);
  c.MinDate := EncodeDate(2026, 6, 1);
  AssertTrue('a MinDate past MaxDate takes MaxDate with it',
    c.MaxDate >= c.MinDate);
  c.MinDate := EncodeDate(2026, 6, 1);
  c.MaxDate := EncodeDate(2025, 1, 1);
  AssertTrue('a MaxDate before MinDate takes MinDate with it', c.MinDate <= c.MaxDate);
end;

procedure TInput180Test.TestAClickOnAKeyFocusesTheCalculator;
var calc: TTyCalculator; ed: TTyEdit; i: Integer; key: TTyButton;
begin
  if not Input180WidgetSet then
  begin
    Forms.Application.Initialize;
    Input180WidgetSet := True;
  end;
  FForm.SetBounds(-4000, -4000, 500, 400);
  FForm.Visible := True;
  ed := TTyEdit.Create(FForm);
  ed.Parent := FForm;
  ed.SetBounds(300, 10, 100, 24);
  calc := TTyCalculator.Create(FForm);
  calc.Parent := FForm;
  calc.SetBounds(0, 0, 224, 320);
  FForm.HandleNeeded;
  Forms.Application.ProcessMessages;
  ed.SetFocus;
  Forms.Application.ProcessMessages;
  key := nil;
  for i := 0 to calc.ControlCount - 1 do
    if calc.Controls[i] is TTyButton then
    begin
      key := TTyButton(calc.Controls[i]);
      Break;
    end;
  AssertNotNull('setup: a key', key);
  key.Click;
  Forms.Application.ProcessMessages;
  AssertSame('a click on a key focuses the calculator', TWinControl(calc), FForm.ActiveControl);
end;

procedure TInput180Test.TestTheColourBarKeepsHueAndSatInRange;
var cp: TTyLColorPicker;
begin
  cp := TTyLColorPicker.Create(FForm);
  cp.Hue := 500;
  AssertEquals('Hue at most 360', 360, cp.Hue, 0.001);
  cp.Hue := -5;
  AssertEquals('at least 0', 0, cp.Hue, 0.001);
  cp.Sat := 3;
  AssertEquals('Sat at most 1', 1, cp.Sat, 0.001);
  cp.Sat := -1;
  AssertEquals('at least 0', 0, cp.Sat, 0.001);
end;

initialization
  RegisterTest(TInput180Test);
  RegisterTest(TTyScrollGeometryTest);
  RegisterTest(TTyScrollBarDragTest);
  RegisterTest(TTyScrollBarThumbColorTest);
  RegisterTest(TTyScrollBarMouseTest);
  RegisterTest(TTyScrollBarAnimationTest);
  RegisterTest(TTyScrollBarOnScrollTest);
  RegisterTest(TTyScrollBarHugeRangeTest);
  RegisterTest(TTyScrollBarLclCompatTest);
  RegisterTest(TTyScrollBarLiveTrackingTest);
end.
