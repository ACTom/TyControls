unit test.popover;
{$mode objfpc}{$H+}
{$IFDEF LCLCocoa}
{$modeswitch objectivec1}
{$ENDIF}
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, LCLVersion, LMessages, fpcunit,
  testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Popover,
  tyControls.Popup,    // TyPopupWorkArea: the work area ShowAt places in
  test.danglingrefs,   // BeginPoison / EndPoison: freeing a popover mid-animation
  test.adoptwatch;     // #380: the watched content and the form that counts its layout passes

type
  { Pure-rules tests: every function here takes plain integers / enums, so they run with no
    component, no window, no screen and no theme at all. This is the popover's testable
    heart — where it lands, which way it flips, and what its frame holds. }
  TTyPopoverRulesTest = class(TTestCase)
  published
    procedure TestSidePerPlacement;
    procedure TestAlignPerPlacement;
    procedure TestPlacementOfRoundTripsEveryPlacement;
    procedure TestOppositeSideIsItsOwnInverse;
    procedure TestSideIsVertical;
    procedure TestPlaceBelowSitsAtOffsetUnderAnchor;
    procedure TestPlaceCentresOnAnchor;
    procedure TestPlaceStartAndEndAlignTheEdges;
    procedure TestPlaceKeepsPreferredSideWhenItFits;
    procedure TestPlaceFlipsWhenPreferredHasNoRoom;
    procedure TestFlipKeepsTheAlignment;
    procedure TestPlaceKeepsPreferredSideWhenNeitherFits;
    procedure TestPlaceDoesNotClampTheMainAxis;
    procedure TestPlaceClampsCrossAxisIntoWorkArea;
    procedure TestPlaceOnTheRightAndItsFlip;
    procedure TestTipAimsAtAnchorCentre;
    procedure TestTipClampedIntoFrame;
    procedure TestTipLocalIsFrameRelative;
    procedure TestLayoutCarvesTheStripOnTheAnchorSide;
    procedure TestLayoutNoArrowGivesBodyTheWholeFrame;
    procedure TestLayoutArrowBoxStraddlesTheTip;
    procedure TestLayoutClampsTheTipIntoTheFrame;
    procedure TestLayoutTitleTakesTopOfBandContentTheRest;
    procedure TestLayoutNoTitleGivesContentTheWholeBand;
    procedure TestLayoutPaddingEatsBandButNotBody;
    procedure TestLayoutStripEatsWholeFrame;
    procedure TestLayoutZeroSizeEmpty;
    procedure TestFrameSizeRoundTripsVertical;
    procedure TestFrameSizeRoundTripsWithTitle;
    procedure TestFrameSizeRoundTripsHorizontal;
    procedure TestFrameSizeSpendsNoGapWithoutContent;
    procedure TestArrowPointsPerSide;
    procedure TestArrowPointsNoneWithoutArrow;
    procedure TestTipMarginAddsTheCornerInset;
    procedure TestPlaceKeepsTheTipOffTheCorners;
    procedure TestLayoutKeepsTheArrowOffTheCorners;
    procedure TestMoveOffsetComesFromTheFarSide;
    procedure TestFlyoutLiesInsideAlongEachEdge;
    procedure TestFlyoutIsKeptOnTheWorkArea;
    procedure TestFlyoutSlidesOutOfItsEdge;
  end;

  { Headless component behaviour: typeKeys, defaults, theme-driven measurement + placement,
    the content adopt/release contract, the dismissal rules and the paint — all with no
    window on screen (a real Show needs a handle the headless runner has not got; the LOOK
    is a real-machine check). }
  TTyPopoverComponentTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FPanel: TWinControl;   // the "container the designer filled" this popover hosts
    FHidden: Integer;      // OnHide fire count
    FShown: Integer;       // OnShow fire count
    procedure HandleHide(Sender: TObject);
    procedure HandleShow(Sender: TObject);
    function NewPopover: TTyPopover;   // wired to the test controller + the test panel
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTypeKeys;
    procedure TestDefaults;
    procedure TestMeasureWrapsContentInPaddingAndStrip;
    procedure TestMeasureAddsTitleLineAndGap;
    procedure TestMeasureNoArrowDropsTheStrip;
    procedure TestMeasureHorizontalPutsTheStripOnTheWidth;
    procedure TestMeasureWithoutContentIsChromeOnly;
    procedure TestArrowSizeMetricRetunesTheFrame;
    procedure TestTitleGapMetricGrowsTheFrame;
    procedure TestOffsetMetricMovesTheFrame;
    procedure TestGeometryPlacesBelowTarget;
    procedure TestGeometryFlipsNearTheWorkAreaBottom;
    procedure TestGeometryTipAimsAtTheTarget;
    procedure TestAdoptedContentLandsInTheContentRect;
    procedure TestHideReleasesContentExactlyAsItWas;
    procedure TestReleaseNeverShowsHiddenContentOnItsForm;
    procedure TestReleaseShowsContentOnlyWhereItBelongs;
    procedure TestAdoptLaysTheFormOutOnce;
    procedure TestHideIsIdempotent;
    procedure TestShowWithoutTargetIsInert;
    procedure TestDesignTimeShowIsInert;
    procedure TestFreeingContentTakesThePopoverDown;
    procedure TestHideAfterTheContentsParentIsFreedLeavesItUnparented;
    procedure TestAParentThatIsAlsoTheTargetStaysWatched;
    procedure TestFreeingControllerFallsBackToTheDefault;
    procedure TestTitleInkFallsBackToTheBodyInk;
    procedure TestTitleInkUsesItsOwnTypeKey;
    procedure TestBodyRendersThemeBackground;
    procedure TestArrowCarriesTheBodyFillPastItsEdge;
    {$IFDEF LCLCocoa}
    procedure TestCocoaArrowStripIsTransparent;
    {$ENDIF}
    procedure TestNoBorderRunsAcrossTheArrowBase;
    procedure TestNoArrowLeavesNoStrip;
    procedure TestGradientBodyDrawsNoArrow;
    procedure TestTitleBandFillsItsThemeBackground;
    procedure TestNoThemedBackgroundDrawsNothing;
    procedure TestGeometryKeepsTheTipOnTheStraightRun;
    procedure TestBorderlessInsetIsTheRadiusAlone;
    procedure TestRoundedCornerBesideTheArrowStaysACurve;
    procedure TestArrowSidesCarryTheBorder;
    procedure TestStyleOverrideRestylesOneInstance;
    procedure TestClearingStyleOverrideReturnsToTheTheme;
    procedure TestStyleOverrideRetunesThisPopoversTokens;
    procedure TestStyleOverrideTextReachesTheTitleAndNothingElse;
    procedure TestAnimationDefaults;
    procedure TestShowFadesAndMovesIn;
    procedure TestHideFadesOutThenFiresOnHide;
    procedure TestAnimationsOffIsTheUnanimatedPopover;
    procedure TestNoEffectsOrZeroTimesIsTheUnanimatedPopover;
    procedure TestFadeOnlyAndMoveOnly;
    procedure TestTimesComeFromOptionsThenTheTheme;
    procedure TestShowDuringTheFadeOutTurnsItBack;
    procedure TestShowElsewhereDuringTheFadeOutFinishesItFirst;
    procedure TestAnimationsOffMidFadeFinishesNow;
    procedure TestFreeingMidFadeSendsTheContentHome;
    procedure TestFreeingWhileUpDoesNotStartAFade;
    procedure TestFlyoutDefaults;
    procedure TestFlyoutSpansTheTargetEdge;
    procedure TestFlyoutHasNoArrow;
    procedure TestFlyoutIgnoresPlacementAndOffBringsTheBubbleBack;
    procedure TestFlyoutStretchesTheContentAlongTheEdge;
    procedure TestFlyoutMovesInFromItsEdge;
  end;

  { How a popover goes away: the press on its Target that it lets through and settles once the
    click is over, the reason it reports, and OnHide's count. Headless: where the pointer is,
    which buttons are down and whether the window has the activation are answered by the test
    (TPopAccess), and the window's own OnDeactivate / KeyDown are what the tests call. }
  TTyPopoverDismissTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FPanel: TWinControl;    // the content
    FButton: TWinControl;   // the popover's Target
    FOther: TWinControl;    // somewhere else on the form
    FPop: TTyPopover;       // a TPopAccess
    FHidden: Integer;       // OnHide fire count
    FReasonInOnHide: TTyPopoverHideReason;   // HideReason as OnHide saw it
    procedure HandleHide(Sender: TObject);
    { The docs' toggle idiom, as the Target's OnClick. }
    procedure ToggleClick(Sender: TObject);
    procedure ShowIt;        // the headless show
    procedure Deactivate;    // the popup window loses the activation
    procedure PressEscape;   // Escape reaches the popup window
    procedure Pump(AMs: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestPressElsewhereDismissesAtOnce;
    procedure TestPressOnTheTargetIsNotAnOutsideClick;
    procedure TestTheTargetsClickClosesItAndItStaysClosed;
    procedure TestAnUntouchedPopoverDismissesWhenTheClickIsOver;
    procedure TestShownAgainByTheTargetItStays;
    procedure TestActiveAgainItStaysAndCanStillBeDismissed;
    procedure TestWithoutATargetEveryDeactivationDismisses;
    procedure TestCloseOnClickOutsideOffNothingDismisses;
    procedure TestHideReasonNamesEachWayOfHiding;
    procedure TestHideReasonIsTheOneThatStartedTheFade;
    procedure TestEscapeDismissesOnlyWhenAllowed;
    procedure TestButtonUpSettlesAfterTheClickNotInsideIt;
    procedure TestButtonUpThenTheToggleHidesOnce;
    procedure TestTicksSettleOnceTheButtonsStayUp;
    procedure TestTheTimerRunsWhileAPressWaits;
    procedure TestShowDuringTheFadeOutTakesTheActivationBack;
    procedure TestFreeingWithAPressWaitingLeavesNothingBehind;
    procedure TestTargetFreedMidPressStillSettles;
    procedure TestPointerIsOnAControlByItsScreenRect;
  end;

implementation

{$IFDEF LCLCocoa}
uses CocoaAll;
{$ENDIF}

{ What a widgetset does for every mouse and key message before the control gets it. LCL's
  own call takes the message number up to Lazarus 4.x and the message itself from 5.0. }
procedure AnnounceInput(ASender: TObject; AMsg: Cardinal);
{$IF LCL_FULLVERSION >= 4990000}
var
  m: TLMessage;
begin
  m := Default(TLMessage);
  m.Msg := AMsg;
  Application.NotifyUserInputHandler(ASender, m);
end;
{$ELSE}
begin
  Application.NotifyUserInputHandler(ASender, AMsg);
end;
{$ENDIF}

const
  { The content the component tests wrap, and a work area of round numbers so a frame rect is
    checkable by hand. }
  CContentW = 200;
  CContentH = 100;
  CPanelL   = 20;    // where the panel sits on its own form before we borrow it
  CPanelT   = 30;
  CWorkL = 0;
  CWorkT = 0;
  CWorkR = 1920;
  CWorkB = 1040;

  { The themed body. Flat values, so every expected number below is arithmetic and not a font
    measurement (the headless runner's default font measures nothing like a UI font's). }
  CPadL = 12;
  CPadT = 10;
  CPadR = 12;
  CPadB = 10;
  CBody = 'TyPopover { background: #FFFFFF; color: #111111; border-radius: 6px;'
        + ' padding: 10px 12px; font-size: 12px; }';

  { Every one of the popover's metrics, PINNED. They must be spelled out rather than left to
    the built-in fallbacks: theme :root vars ALWAYS merge under a loaded theme, so a shipped
    theme that retunes any of these would silently move every expected number below. Pinning
    them also makes each test assert the WIRING (a themed metric moves the geometry), which is
    the claim that matters — the fallback constants are only what a theme that sets none gets. }
  CRootFmt = ':root { --popover-arrow-size: %dpx; --popover-offset: %dpx;'
           + ' --popover-title-gap: %dpx; }';

{ The test theme. The defaults reproduce the built-in fallbacks, so the hand-computed geometry
  below reads the same as the shipped defaults; a test that retunes one passes it here. }
function ThemeCss(AArrow: Integer = TyPopoverArrowSize; AOffset: Integer = TyPopoverOffset;
  ATitleGap: Integer = TyPopoverTitleGap; const ABody: string = CBody;
  const AExtra: string = ''): string;
begin
  Result := Format(CRootFmt, [AArrow, AOffset, ATitleGap]) + ABody + AExtra;
end;

type
  { Reaches the protected placement / paint / style seams. BeginShowing is everything a real
    Show does EXCEPT putting the window up, which is precisely the part a headless runner
    cannot do — so the whole placement + adoption rule set is drivable from here. }
  TPopAccess = class(TTyPopover)
  public
    function BeginShowing(const AAnchorScreen, AWorkArea: TRect;
      APPI: Integer): TTyPopoverGeometry;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; ASide: TTyPopoverSide;
      ATipLocal, APPI: Integer);
    function TitleInk: TTyColor;
    function PopoverStyle: TTyStyleSet;
    function TitleStyle: TTyStyleSet;
    procedure ArmShowAnimation(const AGeometry: TTyPopoverGeometry; APPI: Integer);
    function TurnBackHide(const AAnchorScreen, AWorkArea: TRect; APPI: Integer): Boolean;
    function CanDriveAnimation: Boolean; override;
    function PointerPressedOn(AControl: TControl): Boolean; override;
    function PointerButtonHeld: Boolean; override;
    function WindowActive: Boolean; override;
    procedure ActivateWindow; override;
    procedure SettleTargetPress;
    procedure TargetPressTick;
    function PressWaiting: Boolean;
    function Win: TForm;
  public
    { The headless runner cannot put the window on screen, so it answers "the window is up"
      for the hide animation by this switch. Off (the default) = what a hidden window says. }
    Drive: Boolean;
    { Where the pointer is, for the dismissal tests: on PressOn (nil = on no control), or on
      whatever the popover asks about when PressAnywhere is set. }
    PressOn: TControl;
    PressAnywhere: Boolean;
    Held: Boolean;     // a mouse button is down
    Active: Boolean;   // the popup window has the activation
    Activations: Integer;   // how often a Show gave the window the activation
  end;

  { The seams' own answers: nothing overridden. }
  TPopDefaults = class(TTyPopover)
  public
    function BeginShowing(const AAnchorScreen, AWorkArea: TRect;
      APPI: Integer): TTyPopoverGeometry;
    function PointerPressedOn(AControl: TControl): Boolean; override;
    function Win: TForm;
  end;

  TFormAccess = class(TForm);

function TPopAccess.BeginShowing(const AAnchorScreen, AWorkArea: TRect;
  APPI: Integer): TTyPopoverGeometry;
begin
  Result := inherited BeginShowing(AAnchorScreen, AWorkArea, APPI);
end;

procedure TPopAccess.RenderTo(ACanvas: TCanvas; const ARect: TRect; ASide: TTyPopoverSide;
  ATipLocal, APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, ASide, ATipLocal, APPI);
end;

function TPopAccess.TitleInk: TTyColor;
begin
  Result := inherited TitleInk;
end;

function TPopAccess.PopoverStyle: TTyStyleSet;
begin
  Result := inherited PopoverStyle;
end;

function TPopAccess.TitleStyle: TTyStyleSet;
begin
  Result := inherited TitleStyle;
end;

procedure TPopAccess.ArmShowAnimation(const AGeometry: TTyPopoverGeometry; APPI: Integer);
begin
  inherited ArmShowAnimation(AGeometry, APPI);
end;

function TPopAccess.TurnBackHide(const AAnchorScreen, AWorkArea: TRect; APPI: Integer): Boolean;
begin
  Result := inherited TurnBackHide(AAnchorScreen, AWorkArea, APPI);
end;

function TPopAccess.CanDriveAnimation: Boolean;
begin
  Result := Drive;
end;

function TPopAccess.PointerPressedOn(AControl: TControl): Boolean;
begin
  Result := PressAnywhere or ((AControl <> nil) and (AControl = PressOn));
end;

function TPopAccess.PointerButtonHeld: Boolean;
begin
  Result := Held;
end;

function TPopAccess.WindowActive: Boolean;
begin
  Result := Active;
end;

procedure TPopAccess.ActivateWindow;
begin
  Inc(Activations);   // counted, not done: there is no window to bring to the front
end;

procedure TPopAccess.SettleTargetPress;
begin
  inherited SettleTargetPress;
end;

procedure TPopAccess.TargetPressTick;
begin
  inherited TargetPressTick;
end;

function TPopAccess.PressWaiting: Boolean;
begin
  Result := TargetPressPending;
end;

function TPopAccess.Win: TForm;
begin
  Result := PopupWindow;
end;

function TPopDefaults.BeginShowing(const AAnchorScreen, AWorkArea: TRect;
  APPI: Integer): TTyPopoverGeometry;
begin
  Result := inherited BeginShowing(AAnchorScreen, AWorkArea, APPI);
end;

function TPopDefaults.PointerPressedOn(AControl: TControl): Boolean;
begin
  Result := inherited PointerPressedOn(AControl);
end;

function TPopDefaults.Win: TForm;
begin
  Result := PopupWindow;
end;

{ ============================== TTyPopoverRulesTest ============================== }

procedure TTyPopoverRulesTest.TestSidePerPlacement;
begin
  // The side is the popup's half of a placement: all three top-ish placements are psvTop.
  AssertTrue('top', TyPopoverSide(ppTop) = psvTop);
  AssertTrue('top-left', TyPopoverSide(ppTopLeft) = psvTop);
  AssertTrue('top-right', TyPopoverSide(ppTopRight) = psvTop);
  AssertTrue('bottom', TyPopoverSide(ppBottom) = psvBottom);
  AssertTrue('bottom-left', TyPopoverSide(ppBottomLeft) = psvBottom);
  AssertTrue('bottom-right', TyPopoverSide(ppBottomRight) = psvBottom);
  AssertTrue('left', TyPopoverSide(ppLeft) = psvLeft);
  AssertTrue('left-top', TyPopoverSide(ppLeftTop) = psvLeft);
  AssertTrue('left-bottom', TyPopoverSide(ppLeftBottom) = psvLeft);
  AssertTrue('right', TyPopoverSide(ppRight) = psvRight);
  AssertTrue('right-top', TyPopoverSide(ppRightTop) = psvRight);
  AssertTrue('right-bottom', TyPopoverSide(ppRightBottom) = psvRight);
end;

procedure TTyPopoverRulesTest.TestAlignPerPlacement;
begin
  // The alignment is the other half: the bare side name means centred, and the compound
  // names say which pair of edges line up.
  AssertTrue('top is centred', TyPopoverAlign(ppTop) = palCenter);
  AssertTrue('bottom is centred', TyPopoverAlign(ppBottom) = palCenter);
  AssertTrue('left is centred', TyPopoverAlign(ppLeft) = palCenter);
  AssertTrue('right is centred', TyPopoverAlign(ppRight) = palCenter);
  AssertTrue('top-left starts', TyPopoverAlign(ppTopLeft) = palStart);
  AssertTrue('bottom-left starts', TyPopoverAlign(ppBottomLeft) = palStart);
  AssertTrue('left-top starts', TyPopoverAlign(ppLeftTop) = palStart);
  AssertTrue('right-top starts', TyPopoverAlign(ppRightTop) = palStart);
  AssertTrue('top-right ends', TyPopoverAlign(ppTopRight) = palEnd);
  AssertTrue('bottom-right ends', TyPopoverAlign(ppBottomRight) = palEnd);
  AssertTrue('left-bottom ends', TyPopoverAlign(ppLeftBottom) = palEnd);
  AssertTrue('right-bottom ends', TyPopoverAlign(ppRightBottom) = palEnd);
end;

procedure TTyPopoverRulesTest.TestPlacementOfRoundTripsEveryPlacement;
var
  p: TTyPopoverPlacement;
begin
  // Splitting a placement and re-composing it must give back the SAME placement, for all
  // twelve — this is what a flip relies on to keep the user's alignment.
  for p := Low(TTyPopoverPlacement) to High(TTyPopoverPlacement) do
    AssertTrue('round-trips ' + IntToStr(Ord(p)),
      TyPopoverPlacementOf(TyPopoverSide(p), TyPopoverAlign(p)) = p);
end;

procedure TTyPopoverRulesTest.TestOppositeSideIsItsOwnInverse;
var
  s: TTyPopoverSide;
begin
  AssertTrue('top <-> bottom', TyPopoverOppositeSide(psvTop) = psvBottom);
  AssertTrue('bottom <-> top', TyPopoverOppositeSide(psvBottom) = psvTop);
  AssertTrue('left <-> right', TyPopoverOppositeSide(psvLeft) = psvRight);
  AssertTrue('right <-> left', TyPopoverOppositeSide(psvRight) = psvLeft);
  // Flipping twice is not flipping: a side that flips must be able to flip back.
  for s := Low(TTyPopoverSide) to High(TTyPopoverSide) do
    AssertTrue('double flip is identity',
      TyPopoverOppositeSide(TyPopoverOppositeSide(s)) = s);
end;

procedure TTyPopoverRulesTest.TestSideIsVertical;
begin
  // Above/below stack along Y (so the strip eats height); beside stacks along X.
  AssertTrue('top is vertical', TyPopoverSideIsVertical(psvTop));
  AssertTrue('bottom is vertical', TyPopoverSideIsVertical(psvBottom));
  AssertFalse('left is not', TyPopoverSideIsVertical(psvLeft));
  AssertFalse('right is not', TyPopoverSideIsVertical(psvRight));
end;

procedure TTyPopoverRulesTest.TestPlaceBelowSitsAtOffsetUnderAnchor;
var
  g: TTyPopoverGeometry;
begin
  // Anchor 100..180 x 100..124, frame 224x128, offset 4: the frame's TOP edge sits the
  // offset below the anchor's bottom — the strip inside it then spans down to the tip.
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottom, 4, 8);
  AssertTrue('below the anchor', g.Side = psvBottom);
  AssertEquals('frame top = anchor bottom + offset', 128, g.Frame.Top);
  AssertEquals('frame bottom', 256, g.Frame.Bottom);
  AssertEquals('frame is the size we asked for', 224, g.Frame.Right - g.Frame.Left);
end;

procedure TTyPopoverRulesTest.TestPlaceCentresOnAnchor;
var
  g: TTyPopoverGeometry;
begin
  // Anchor centre 140, frame 224 wide -> left = 140 - 112.
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottom, 4, 8);
  AssertEquals('centred on the anchor', 28, g.Frame.Left);
  AssertEquals('and therefore ends here', 252, g.Frame.Right);
end;

procedure TTyPopoverRulesTest.TestPlaceStartAndEndAlignTheEdges;
var
  g: TTyPopoverGeometry;
begin
  // A 300-wide anchor, so both alignments have room to be told apart from centring.
  g := TyPopoverPlace(Rect(100, 100, 400, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottomLeft, 4, 8);
  AssertEquals('left-aligned: shared left edge', 100, g.Frame.Left);
  g := TyPopoverPlace(Rect(100, 100, 400, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottomRight, 4, 8);
  AssertEquals('right-aligned: shared right edge', 400, g.Frame.Right);
  g := TyPopoverPlace(Rect(100, 100, 400, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottom, 4, 8);
  AssertEquals('centred is neither', 138, g.Frame.Left);
end;

procedure TTyPopoverRulesTest.TestPlaceKeepsPreferredSideWhenItFits;
var
  g: TTyPopoverGeometry;
begin
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottom, 4, 8);
  AssertFalse('room below: no flip', g.Flipped);
  AssertTrue('side is the one asked for', g.Side = psvBottom);
end;

procedure TTyPopoverRulesTest.TestPlaceFlipsWhenPreferredHasNoRoom;
var
  g: TTyPopoverGeometry;
begin
  // 16px of work area under the anchor, but 1000 above it: the popup must go ABOVE rather
  // than off the bottom — the whole point of the flip, and why a popover never covers the
  // thing it belongs to.
  g := TyPopoverPlace(Rect(100, 1000, 180, 1024), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottom, 4, 8);
  AssertTrue('flipped', g.Flipped);
  AssertTrue('now above the anchor', g.Side = psvTop);
  AssertEquals('frame bottom = anchor top - offset', 996, g.Frame.Bottom);
  AssertEquals('frame top', 868, g.Frame.Top);
end;

procedure TTyPopoverRulesTest.TestFlipKeepsTheAlignment;
var
  g: TTyPopoverGeometry;
begin
  // A ppBottomLeft with no room below is a ppTopLeft — never a ppTop. The flip changes the
  // SIDE and nothing else; the alignment is the user's and survives it.
  g := TyPopoverPlace(Rect(100, 1000, 400, 1024), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottomLeft, 4, 8);
  AssertTrue('flipped to the top', g.Side = psvTop);
  AssertEquals('still left-aligned', 100, g.Frame.Left);
end;

procedure TTyPopoverRulesTest.TestPlaceKeepsPreferredSideWhenNeitherFits;
var
  g: TTyPopoverGeometry;
begin
  // A 200-tall work area cannot hold a 128 frame either side of an anchor in the middle of
  // it. There is no right answer left, so the caller's own request wins rather than a
  // second wrong one.
  g := TyPopoverPlace(Rect(100, 90, 180, 114), 224, 128,
    Rect(0, 0, 1920, 200), ppBottom, 4, 8);
  AssertFalse('no flip: the other side is no better', g.Flipped);
  AssertTrue('kept the requested side', g.Side = psvBottom);
end;

procedure TTyPopoverRulesTest.TestPlaceDoesNotClampTheMainAxis;
var
  g: TTyPopoverGeometry;
begin
  // Deliberate: a popup that slides along its main axis stops reading as belonging to its
  // anchor, and its arrow would point at nothing. The flip is the whole overflow strategy
  // on this axis — when it cannot help, the frame stays glued and overhangs.
  g := TyPopoverPlace(Rect(100, 90, 180, 114), 224, 128,
    Rect(0, 0, 1920, 200), ppBottom, 4, 8);
  AssertEquals('still glued to the anchor edge', 118, g.Frame.Top);
  AssertTrue('and therefore overhangs the work area', g.Frame.Bottom > 200);
end;

procedure TTyPopoverRulesTest.TestPlaceClampsCrossAxisIntoWorkArea;
var
  g: TTyPopoverGeometry;
begin
  // Cross-axis sliding IS right: the popup stays beside its anchor either way.
  // Anchor hard against a 300-wide work area's right edge.
  g := TyPopoverPlace(Rect(280, 100, 300, 124), 224, 128,
    Rect(0, 0, 300, 1040), ppBottom, 4, 8);
  AssertEquals('slid in off the right edge', 76, g.Frame.Left);
  AssertEquals('right edge on the work area', 300, g.Frame.Right);
  // A frame WIDER than the work area hugs the LEFT (reading) edge, not the right.
  g := TyPopoverPlace(Rect(80, 100, 120, 124), 224, 128,
    Rect(0, 0, 200, 1040), ppBottom, 4, 8);
  AssertEquals('oversized frame hugs the left edge', 0, g.Frame.Left);
end;

procedure TTyPopoverRulesTest.TestPlaceOnTheRightAndItsFlip;
var
  g: TTyPopoverGeometry;
begin
  // Beside the anchor: the main axis is X and the strip eats WIDTH, so the fit test is on
  // the frame's width.
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 232, 120,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppRight, 4, 8);
  AssertTrue('to the right', g.Side = psvRight);
  AssertEquals('frame left = anchor right + offset', 184, g.Frame.Left);
  AssertEquals('cross-axis centred on the anchor', 52, g.Frame.Top);
  // No room to the right, plenty to the left -> flip.
  g := TyPopoverPlace(Rect(250, 100, 280, 124), 232, 120,
    Rect(0, 0, 300, 1040), ppRight, 4, 8);
  AssertTrue('flipped', g.Flipped);
  AssertTrue('now to the left', g.Side = psvLeft);
  AssertEquals('frame right = anchor left - offset', 246, g.Frame.Right);
end;

procedure TTyPopoverRulesTest.TestTipAimsAtAnchorCentre;
var
  g: TTyPopoverGeometry;
begin
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottom, 4, 8);
  AssertEquals('tip on the anchor centre', 140, g.TipX);
  AssertEquals('tip on the frame near edge', 128, g.TipY);
  // Beside: the tip is on the frame's LEFT edge, aimed at the anchor's vertical centre.
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 232, 120,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppRight, 4, 8);
  AssertEquals('tip on the frame left edge', 184, g.TipX);
  AssertEquals('tip on the anchor centre', 112, g.TipY);
end;

procedure TTyPopoverRulesTest.TestTipClampedIntoFrame;
var
  g: TTyPopoverGeometry;
begin
  // The frame had to slide right off the anchor's centre (work area 200 wide, anchor at its
  // far left): the tip is clamped so the triangle's base still lands ON the frame, an
  // arrow-size in from its corner. It no longer points at the anchor's middle — a well-formed
  // arrow beats a correct one that spills outside the window.
  g := TyPopoverPlace(Rect(0, 100, 16, 124), 224, 128,
    Rect(0, 0, 200, 1040), ppBottom, 4, 8);
  AssertEquals('frame hugs the work area left', 0, g.Frame.Left);
  AssertEquals('tip clamped an arrow-size in', 8, g.TipX);
end;

procedure TTyPopoverRulesTest.TestTipLocalIsFrameRelative;
var
  g: TTyPopoverGeometry;
begin
  // The one number that crosses from screen space into frame space.
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 224, 128,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppBottom, 4, 8);
  AssertEquals('tipX - frame.Left', 112, TyPopoverTipLocal(g));
  g := TyPopoverPlace(Rect(100, 100, 180, 124), 232, 120,
    Rect(CWorkL, CWorkT, CWorkR, CWorkB), ppRight, 4, 8);
  AssertEquals('beside: tipY - frame.Top', 60, TyPopoverTipLocal(g));
end;

procedure TTyPopoverRulesTest.TestLayoutCarvesTheStripOnTheAnchorSide;
var
  L: TTyPopoverLayout;
begin
  // Below the anchor -> the arrow hangs off the popup's TOP edge, so the strip is carved
  // from the top and the body is everything under it.
  L := TyPopoverLayout(224, 128, psvBottom, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('body starts below the strip', 8, L.BodyRect.Top);
  AssertEquals('body ends at the frame', 128, L.BodyRect.Bottom);
  // Above the anchor -> the strip is at the BOTTOM.
  L := TyPopoverLayout(224, 128, psvTop, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('body starts at the frame', 0, L.BodyRect.Top);
  AssertEquals('body ends above the strip', 120, L.BodyRect.Bottom);
  // Right of the anchor -> the strip is on the popup's LEFT.
  L := TyPopoverLayout(232, 120, psvRight, 60, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('body starts right of the strip', 8, L.BodyRect.Left);
  // Left of the anchor -> the strip is on the popup's RIGHT.
  L := TyPopoverLayout(232, 120, psvLeft, 60, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('body ends before the strip', 224, L.BodyRect.Right);
end;

procedure TTyPopoverRulesTest.TestLayoutNoArrowGivesBodyTheWholeFrame;
var
  L: TTyPopoverLayout;
begin
  L := TyPopoverLayout(224, 128, psvBottom, 112, False, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('no strip carved', 0, L.BodyRect.Top);
  AssertEquals('body is the frame', 128, L.BodyRect.Bottom);
  AssertEquals('and there is no arrow', 0, L.ArrowRect.Right - L.ArrowRect.Left);
end;

procedure TTyPopoverRulesTest.TestLayoutArrowBoxStraddlesTheTip;
var
  L: TTyPopoverLayout;
begin
  // The box is the tip plus/minus a half-base, and it is exactly the strip deep.
  L := TyPopoverLayout(224, 128, psvBottom, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('box left', 104, L.ArrowRect.Left);
  AssertEquals('box right', 120, L.ArrowRect.Right);
  AssertEquals('box top', 0, L.ArrowRect.Top);
  AssertEquals('box is the strip deep', 8, L.ArrowRect.Bottom);
  AssertEquals('apex X', 112, L.ArrowTip.X);
  AssertEquals('apex on the frame edge', 0, L.ArrowTip.Y);
end;

procedure TTyPopoverRulesTest.TestLayoutClampsTheTipIntoTheFrame;
var
  L: TTyPopoverLayout;
begin
  // A tip nearer the corner than a half-base would put the triangle's base off the frame.
  L := TyPopoverLayout(224, 128, psvBottom, 2, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('tip pushed in to an arrow-size', 8, L.ArrowTip.X);
  AssertEquals('box now starts at the frame edge', 0, L.ArrowRect.Left);
  L := TyPopoverLayout(224, 128, psvBottom, 300, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('and pulled in from the far edge', 216, L.ArrowTip.X);
  AssertEquals('box ends at the frame edge', 224, L.ArrowRect.Right);
end;

procedure TTyPopoverRulesTest.TestLayoutTitleTakesTopOfBandContentTheRest;
var
  L: TTyPopoverLayout;
begin
  // Frame 224 x 150 = strip 8 + pad 10 + title 16 + gap 6 + content 100 + pad 10.
  L := TyPopoverLayout(224, 150, psvBottom, 112, True, True, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('title starts at the padded band', 12, L.TitleRect.Left);
  AssertEquals('title top = strip + top padding', 18, L.TitleRect.Top);
  AssertEquals('title is one line tall', 34, L.TitleRect.Bottom);
  AssertEquals('content starts a gap under it', 40, L.ContentRect.Top);
  AssertEquals('content ends at the bottom padding', 140, L.ContentRect.Bottom);
  AssertEquals('content spans the padded band', 200, L.ContentRect.Right - L.ContentRect.Left);
end;

procedure TTyPopoverRulesTest.TestLayoutNoTitleGivesContentTheWholeBand;
var
  L: TTyPopoverLayout;
begin
  L := TyPopoverLayout(224, 128, psvBottom, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('no title band', 0, L.TitleRect.Bottom - L.TitleRect.Top);
  AssertEquals('content takes the band top', 18, L.ContentRect.Top);
  AssertEquals('and its whole height', 100, L.ContentRect.Bottom - L.ContentRect.Top);
end;

procedure TTyPopoverRulesTest.TestLayoutPaddingEatsBandButNotBody;
var
  L: TTyPopoverLayout;
begin
  // 20 wide, padded 12 each side: nothing is left to lay out INSIDE the body — but the body
  // itself is still there and still draws. Empty means "nothing here", never "inverted".
  L := TyPopoverLayout(20, 128, psvBottom, 10, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertTrue('the body survives', L.BodyRect.Right > L.BodyRect.Left);
  AssertEquals('but no content fits', 0, L.ContentRect.Right - L.ContentRect.Left);
  AssertEquals('nor a title', 0, L.TitleRect.Right - L.TitleRect.Left);
end;

procedure TTyPopoverRulesTest.TestLayoutStripEatsWholeFrame;
var
  L: TTyPopoverLayout;
begin
  // A frame shorter than its own arrow strip: there is no popup here at all.
  L := TyPopoverLayout(224, 6, psvBottom, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('no body', 0, L.BodyRect.Bottom - L.BodyRect.Top);
  AssertEquals('no arrow', 0, L.ArrowRect.Right - L.ArrowRect.Left);
  AssertEquals('no content', 0, L.ContentRect.Right - L.ContentRect.Left);
end;

procedure TTyPopoverRulesTest.TestLayoutZeroSizeEmpty;
var
  L: TTyPopoverLayout;
begin
  L := TyPopoverLayout(0, 128, psvBottom, 112, True, True, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('zero width: no body', 0, L.BodyRect.Right - L.BodyRect.Left);
  AssertEquals('zero width: no content', 0, L.ContentRect.Right - L.ContentRect.Left);
  L := TyPopoverLayout(224, 0, psvBottom, 112, True, True, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('zero height: no body', 0, L.BodyRect.Bottom - L.BodyRect.Top);
  AssertEquals('zero height: no content', 0, L.ContentRect.Bottom - L.ContentRect.Top);
end;

procedure TTyPopoverRulesTest.TestFrameSizeRoundTripsVertical;
var
  sz: TSize;
  L: TTyPopoverLayout;
begin
  // The contract: a frame of TyPopoverFrameSize(w, h) holds exactly w x h of content.
  sz := TyPopoverFrameSize(200, 100, psvBottom, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('pad + content + pad', 224, sz.cx);
  AssertEquals('strip + pad + content + pad', 128, sz.cy);
  L := TyPopoverLayout(sz.cx, sz.cy, psvBottom, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('content fits exactly (w)', 200, L.ContentRect.Right - L.ContentRect.Left);
  AssertEquals('content fits exactly (h)', 100, L.ContentRect.Bottom - L.ContentRect.Top);
end;

procedure TTyPopoverRulesTest.TestFrameSizeRoundTripsWithTitle;
var
  sz: TSize;
  L: TTyPopoverLayout;
begin
  sz := TyPopoverFrameSize(200, 100, psvBottom, True, True, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('width is not a function of the title', 224, sz.cx);
  AssertEquals('grew by the title line and its gap', 150, sz.cy);
  L := TyPopoverLayout(sz.cx, sz.cy, psvBottom, 112, True, True, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('content still fits exactly', 100, L.ContentRect.Bottom - L.ContentRect.Top);
  AssertEquals('and the title got its whole line', 16, L.TitleRect.Bottom - L.TitleRect.Top);
end;

procedure TTyPopoverRulesTest.TestFrameSizeRoundTripsHorizontal;
var
  sz: TSize;
  L: TTyPopoverLayout;
begin
  // Beside the anchor the strip is spent on the WIDTH, not the height.
  sz := TyPopoverFrameSize(200, 100, psvRight, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('strip + pad + content + pad', 232, sz.cx);
  AssertEquals('height carries no strip', 120, sz.cy);
  L := TyPopoverLayout(sz.cx, sz.cy, psvRight, 60, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('content fits exactly (w)', 200, L.ContentRect.Right - L.ContentRect.Left);
  AssertEquals('content fits exactly (h)', 100, L.ContentRect.Bottom - L.ContentRect.Top);
  // And with the arrow off, the strip is not spent at all.
  sz := TyPopoverFrameSize(200, 100, psvRight, False, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('no arrow: no strip', 224, sz.cx);
end;

procedure TTyPopoverRulesTest.TestFrameSizeSpendsNoGapWithoutContent;
var
  sz: TSize;
begin
  // The gap exists only BETWEEN the title and the content: with nothing under it, a titled
  // popup must not carry a gap to nowhere. (Mirrors what TyPopoverLayout does.)
  sz := TyPopoverFrameSize(200, 0, psvBottom, True, True, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('strip + pad + title + pad, no gap', 44, sz.cy);
  // Nor does an untitled one carry a title line.
  sz := TyPopoverFrameSize(200, 0, psvBottom, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('strip + pad + pad', 28, sz.cy);
end;

procedure TTyPopoverRulesTest.TestArrowPointsPerSide;
var
  L: TTyPopoverLayout;
  tip, b1, b2: TPoint;
begin
  // The two base corners are on the strip's INNER edge — the one that meets the body — so
  // the triangle's two slanted sides run from there out to the apex.
  L := TyPopoverLayout(224, 128, psvBottom, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertTrue('has an arrow', TyPopoverArrowPoints(L, psvBottom, tip, b1, b2));
  AssertEquals('apex on the top edge', 0, tip.Y);
  AssertEquals('base is on the body edge', 8, b1.Y);
  AssertEquals('base spans the box (left)', 104, b1.X);
  AssertEquals('base spans the box (right)', 120, b2.X);

  L := TyPopoverLayout(224, 128, psvTop, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertTrue('has an arrow', TyPopoverArrowPoints(L, psvTop, tip, b1, b2));
  AssertEquals('apex on the bottom edge', 128, tip.Y);
  AssertEquals('base is on the body edge', 120, b1.Y);

  L := TyPopoverLayout(232, 120, psvRight, 60, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertTrue('has an arrow', TyPopoverArrowPoints(L, psvRight, tip, b1, b2));
  AssertEquals('apex on the left edge', 0, tip.X);
  AssertEquals('base is on the body edge', 8, b1.X);
  AssertEquals('base spans the box (top)', 52, b1.Y);
  AssertEquals('base spans the box (bottom)', 68, b2.Y);

  L := TyPopoverLayout(232, 120, psvLeft, 60, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertTrue('has an arrow', TyPopoverArrowPoints(L, psvLeft, tip, b1, b2));
  AssertEquals('apex on the right edge', 232, tip.X);
  AssertEquals('base is on the body edge', 224, b1.X);
end;

procedure TTyPopoverRulesTest.TestArrowPointsNoneWithoutArrow;
var
  L: TTyPopoverLayout;
  tip, b1, b2: TPoint;
begin
  L := TyPopoverLayout(224, 128, psvBottom, 112, False, False, 12, 10, 12, 10, 16, 6, 8);
  AssertFalse('no arrow, no points', TyPopoverArrowPoints(L, psvBottom, tip, b1, b2));
  // And nothing to draw when the strip could not be carved at all.
  L := TyPopoverLayout(224, 6, psvBottom, 112, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertFalse('degenerate frame, no points', TyPopoverArrowPoints(L, psvBottom, tip, b1, b2));
end;

procedure TTyPopoverRulesTest.TestTipMarginAddsTheCornerInset;
begin
  // The base stays a half-base PLUS the corner's curve in from each end of the edge...
  AssertEquals('half-base + corner', 14, TyPopoverTipMargin(224, 8, 6));
  AssertEquals('no corner: the old rule', 8, TyPopoverTipMargin(224, 8, 0));
  // ...unless the edge cannot hold both margins: then the old rule is all that is left.
  AssertEquals('too short for both margins', 8, TyPopoverTipMargin(27, 8, 6));
  AssertEquals('exactly long enough', 14, TyPopoverTipMargin(28, 8, 6));
end;

procedure TTyPopoverRulesTest.TestPlaceKeepsTheTipOffTheCorners;
var
  g: TTyPopoverGeometry;
begin
  // TestTipClampedIntoFrame's frame, but with a 6px corner: the tip slides in past the curve
  // as well as the half-base, at both ends of the edge.
  g := TyPopoverPlace(Rect(0, 100, 16, 124), 224, 128,
    Rect(0, 0, 200, 1040), ppBottom, 4, 8, 6);
  AssertEquals('frame hugs the work area left', 0, g.Frame.Left);
  AssertEquals('tip clamped past the corner', 14, g.TipX);
  g := TyPopoverPlace(Rect(1900, 100, 1920, 124), 224, 128,
    Rect(0, 0, 1920, 1040), ppBottom, 4, 8, 6);
  AssertEquals('and at the far end', g.Frame.Right - 14, g.TipX);
  // The horizontal axis follows the same rule.
  g := TyPopoverPlace(Rect(100, 0, 180, 10), 224, 128,
    Rect(0, 0, 1920, 1040), ppRight, 4, 8, 6);
  AssertEquals('beside: tip clamped past the corner', g.Frame.Top + 14, g.TipY);
end;

procedure TTyPopoverRulesTest.TestLayoutKeepsTheArrowOffTheCorners;
var
  L: TTyPopoverLayout;
begin
  // A tip asked for at the very corner: the wedge's base starts after the 6px curve.
  L := TyPopoverLayout(224, 128, psvBottom, 0, True, False, 12, 10, 12, 10, 16, 6, 8, 6);
  AssertEquals('apex past the corner', 14, L.ArrowTip.X);
  AssertEquals('base starts where the straight run does', 6, L.ArrowRect.Left);
  L := TyPopoverLayout(224, 128, psvBottom, 224, True, False, 12, 10, 12, 10, 16, 6, 8, 6);
  AssertEquals('base ends where the straight run does', 224 - 6, L.ArrowRect.Right);
  // No inset: exactly the old clamp.
  L := TyPopoverLayout(224, 128, psvBottom, 0, True, False, 12, 10, 12, 10, 16, 6, 8);
  AssertEquals('old rule without an inset', 8, L.ArrowTip.X);
end;

procedure TTyPopoverRulesTest.TestMoveOffsetComesFromTheFarSide;
var
  dx, dy: Integer;
begin
  // The popup travels TOWARDS its anchor: it starts on the side away from it.
  TyPopoverMoveOffset(psvBottom, 8, dx, dy);
  AssertTrue('below: starts lower', (dx = 0) and (dy = 8));
  TyPopoverMoveOffset(psvTop, 8, dx, dy);
  AssertTrue('above: starts higher', (dx = 0) and (dy = -8));
  TyPopoverMoveOffset(psvRight, 8, dx, dy);
  AssertTrue('right: starts further right', (dx = 8) and (dy = 0));
  TyPopoverMoveOffset(psvLeft, 8, dx, dy);
  AssertTrue('left: starts further left', (dx = -8) and (dy = 0));
  TyPopoverMoveOffset(psvBottom, -3, dx, dy);
  AssertTrue('a negative distance is none', (dx = 0) and (dy = 0));
end;

procedure TTyPopoverRulesTest.TestFlyoutLiesInsideAlongEachEdge;
var
  T, W, R: TRect;
begin
  // Target 100..500 x 100..400 on a big work area; a 60 px thick panel inside each edge,
  // spanning that edge's whole length.
  T := Rect(100, 100, 500, 400);
  W := Rect(0, 0, 1920, 1040);
  R := TyFlyoutPlace(T, 60, fpaTop, W);
  AssertTrue('top: along the top edge, inside', EqualRect(Rect(100, 100, 500, 160), R));
  R := TyFlyoutPlace(T, 60, fpaBottom, W);
  AssertTrue('bottom: along the bottom edge, inside', EqualRect(Rect(100, 340, 500, 400), R));
  R := TyFlyoutPlace(T, 60, fpaLeft, W);
  AssertTrue('left: along the left edge, inside', EqualRect(Rect(100, 100, 160, 400), R));
  R := TyFlyoutPlace(T, 60, fpaRight, W);
  AssertTrue('right: along the right edge, inside', EqualRect(Rect(440, 100, 500, 400), R));
  AssertTrue('the side it reports: below the top edge', TyFlyoutSide(fpaTop) = psvBottom);
  AssertTrue('above the bottom edge', TyFlyoutSide(fpaBottom) = psvTop);
  AssertTrue('right of the left edge', TyFlyoutSide(fpaLeft) = psvRight);
  AssertTrue('left of the right edge', TyFlyoutSide(fpaRight) = psvLeft);
end;

procedure TTyPopoverRulesTest.TestFlyoutIsKeptOnTheWorkArea;
var
  R: TRect;
begin
  // A target hanging off the work area's right/bottom: the panel slides back on, whole; it is
  // pinned to its edge, so it never flips to another one.
  R := TyFlyoutPlace(Rect(1800, 1000, 2000, 1100), 60, fpaTop, Rect(0, 0, 1920, 1040));
  AssertTrue('slid left and up onto the work area', EqualRect(Rect(1720, 980, 1920, 1040), R));
  // Longer than the work area: it hugs the reading (left) edge.
  R := TyFlyoutPlace(Rect(-100, 10, 2100, 300), 60, fpaTop, Rect(0, 0, 1920, 1040));
  AssertEquals('wider than the work area: hugs the left', 0, R.Left);
  AssertEquals('keeps its length', 2200, R.Right - R.Left);
end;

procedure TTyPopoverRulesTest.TestFlyoutSlidesOutOfItsEdge;
var
  dx, dy: Integer;
begin
  TyFlyoutMoveOffset(fpaTop, 8, dx, dy);
  AssertTrue('top: starts higher, slides down', (dx = 0) and (dy = -8));
  TyFlyoutMoveOffset(fpaBottom, 8, dx, dy);
  AssertTrue('bottom: starts lower, slides up', (dx = 0) and (dy = 8));
  TyFlyoutMoveOffset(fpaLeft, 8, dx, dy);
  AssertTrue('left: starts further left', (dx = -8) and (dy = 0));
  TyFlyoutMoveOffset(fpaRight, 8, dx, dy);
  AssertTrue('right: starts further right', (dx = 8) and (dy = 0));
end;

{ ============================ TTyPopoverComponentTest ============================ }

procedure TTyPopoverComponentTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FForm := TForm.CreateNew(nil);
  // The container a designer would have filled with buttons and left hidden on the form.
  FPanel := TWinControl.Create(FForm);
  FPanel.Parent := FForm;
  FPanel.SetBounds(CPanelL, CPanelT, CContentW, CContentH);
  FPanel.Visible := False;
  FHidden := 0;
  FShown := 0;
end;

procedure TTyPopoverComponentTest.TearDown;
begin
  FForm.Free;   // takes the panel with it
  FCtl.Free;
end;

procedure TTyPopoverComponentTest.HandleHide(Sender: TObject);
begin
  Inc(FHidden);
end;

procedure TTyPopoverComponentTest.HandleShow(Sender: TObject);
begin
  Inc(FShown);
end;

function TTyPopoverComponentTest.NewPopover: TTyPopover;
begin
  Result := TPopAccess.Create(nil);
  Result.Controller := FCtl;
  Result.Content := FPanel;
end;

procedure TTyPopoverComponentTest.TestTypeKeys;
begin
  AssertEquals('TyPopover', TTyPopover.StyleTypeKey);
  AssertEquals('TyPopoverTitle', TTyPopover.TitleStyleTypeKey);
end;

procedure TTyPopoverComponentTest.TestDefaults;
var
  P: TTyPopover;
begin
  P := TTyPopover.Create(nil);
  try
    AssertTrue('drops below its target by default', P.Placement = ppBottom);
    AssertTrue('arrow on by default', P.ShowArrow);
    AssertTrue('a flyout dismisses on a click away', P.CloseOnClickOutside);
    AssertTrue('and on Escape', P.CloseOnEscape);
    AssertEquals('no title', '', P.Title);
    AssertNull('no target', P.Target);
    AssertNull('no content', P.Content);
    AssertFalse('not showing', P.Showing);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestMeasureWrapsContentInPaddingAndStrip;
var
  P: TTyPopover;
  sz: TSize;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    sz := P.MeasureFrameAtPPI(96);
    AssertEquals('themed padding both sides of the content',
      CPadL + CContentW + CPadR, sz.cx);
    AssertEquals('themed arrow strip + padding + the content',
      TyPopoverArrowSize + CPadT + CContentH + CPadB, sz.cy);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestMeasureAddsTitleLineAndGap;
var
  P: TPopAccess;
  plain, titled: TSize;
begin
  // The title's line is measured in the THEME's font, so it cannot be a literal here — but
  // the DIFFERENCE a title makes must be exactly that line plus the themed gap.
  FCtl.LoadThemeCss(ThemeCss);
  P := TPopAccess(NewPopover);
  try
    plain := P.MeasureFrameAtPPI(96);
    P.Title := 'Confirm';
    titled := P.MeasureFrameAtPPI(96);
    AssertEquals('grew by one measured line + the themed gap',
      plain.cy + P.TitleHeightAt(96) + TyPopoverTitleGap, titled.cy);
    AssertEquals('the width is not a function of the title', plain.cx, titled.cx);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestMeasureNoArrowDropsTheStrip;
var
  P: TTyPopover;
  sz: TSize;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    P.ShowArrow := False;
    sz := P.MeasureFrameAtPPI(96);
    AssertEquals('no strip in the height', CPadT + CContentH + CPadB, sz.cy);
    AssertEquals('width untouched', CPadL + CContentW + CPadR, sz.cx);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestMeasureHorizontalPutsTheStripOnTheWidth;
var
  P: TTyPopover;
  sz: TSize;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    P.Placement := ppRight;
    sz := P.MeasureFrameAtPPI(96);
    AssertEquals('the strip is spent on the width',
      TyPopoverArrowSize + CPadL + CContentW + CPadR, sz.cx);
    AssertEquals('and not on the height', CPadT + CContentH + CPadB, sz.cy);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestMeasureWithoutContentIsChromeOnly;
var
  P: TTyPopover;
  sz: TSize;
begin
  // A contentless popover is legal (if pointless) — never a crash, and never a guessed size.
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    P.Content := nil;
    sz := P.MeasureFrameAtPPI(96);
    AssertEquals('just the padding', CPadL + CPadR, sz.cx);
    AssertEquals('just the strip and the padding', TyPopoverArrowSize + CPadT + CPadB, sz.cy);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestArrowSizeMetricRetunesTheFrame;
var
  P: TTyPopover;
  sz: TSize;
begin
  // --popover-arrow-size is a skin-tunable metric: a theme that sets it moves the frame,
  // proving the strip is not baked into the control.
  FCtl.LoadThemeCss(ThemeCss(14));
  P := NewPopover;
  try
    sz := P.MeasureFrameAtPPI(96);
    AssertEquals('the themed strip, not the built-in one',
      14 + CPadT + CContentH + CPadB, sz.cy);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestTitleGapMetricGrowsTheFrame;
var
  P: TPopAccess;
  tight, loose: Integer;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, 6));
  P := TPopAccess(NewPopover);
  try
    P.Title := 'Confirm';
    tight := P.MeasureFrameAtPPI(96).cy;
  finally
    P.Free;
  end;
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, 20));
  P := TPopAccess(NewPopover);
  try
    P.Title := 'Confirm';
    loose := P.MeasureFrameAtPPI(96).cy;
    AssertEquals('exactly the extra themed gap', tight + 14, loose);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestOffsetMetricMovesTheFrame;
var
  P: TTyPopover;
  g: TTyPopoverGeometry;
begin
  // --popover-offset is the gap between the anchor and the frame: a theme that widens it
  // pushes the whole popup away, hit-test/paint and all.
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, 20));
  P := NewPopover;
  try
    g := P.GeometryIn(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertEquals('anchor bottom + the themed offset', 144, g.Frame.Top);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestGeometryPlacesBelowTarget;
var
  P: TTyPopover;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    g := P.GeometryIn(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('below', g.Side = psvBottom);
    AssertFalse('room to spare: no flip', g.Flipped);
    AssertEquals('anchor bottom + offset', 124 + TyPopoverOffset, g.Frame.Top);
    AssertEquals('the measured frame width',
      CPadL + CContentW + CPadR, g.Frame.Right - g.Frame.Left);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestGeometryFlipsNearTheWorkAreaBottom;
var
  P: TTyPopover;
  g: TTyPopoverGeometry;
begin
  // The whole reason the placement is a PREFERENCE: a target near the bottom gets its
  // popover above it rather than off the screen.
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    g := P.GeometryIn(Rect(100, 1000, 180, 1024), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('flipped', g.Flipped);
    AssertTrue('above the target', g.Side = psvTop);
    AssertEquals('frame bottom = target top - offset', 1000 - TyPopoverOffset, g.Frame.Bottom);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestGeometryTipAimsAtTheTarget;
var
  P: TTyPopover;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    g := P.GeometryIn(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertEquals('tip on the target centre', 140, g.TipX);
    AssertEquals('tip on the frame edge nearest the target', g.Frame.Top, g.TipY);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestAdoptedContentLandsInTheContentRect;
var
  P: TPopAccess;
begin
  // The point of the whole component: the app's own container, with its own live controls in
  // it, ends up INSIDE the popup at the frame's content rect — and at its designed size,
  // because the frame was measured from it (the round-trip is what stops it drifting).
  FCtl.LoadThemeCss(ThemeCss);
  P := TPopAccess(NewPopover);
  try
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('the popover is up', P.Showing);
    AssertTrue('the container left its own form', FPanel.Parent <> FForm);
    AssertTrue('it is visible in the popup', FPanel.Visible);
    AssertEquals('placed at the band left', CPadL, FPanel.Left);
    AssertEquals('placed under the strip + top padding',
      TyPopoverArrowSize + CPadT, FPanel.Top);
    AssertEquals('at its designed width', CContentW, FPanel.Width);
    AssertEquals('at its designed height', CContentH, FPanel.Height);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestHideReleasesContentExactlyAsItWas;
var
  P: TPopAccess;
begin
  // We only BORROW the container: its parent, bounds and visibility all come back, so the
  // form the designer built is exactly as it was between two Shows.
  FCtl.LoadThemeCss(ThemeCss);
  P := TPopAccess(NewPopover);
  try
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    P.Hide;
    AssertFalse('down', P.Showing);
    AssertSame('back on its own form', FForm, FPanel.Parent);
    AssertEquals('original left', CPanelL, FPanel.Left);
    AssertEquals('original top', CPanelT, FPanel.Top);
    AssertEquals('original width', CContentW, FPanel.Width);
    AssertEquals('original height', CContentH, FPanel.Height);
    AssertFalse('and hidden again, as it was', FPanel.Visible);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestReleaseNeverShowsHiddenContentOnItsForm;
var
  P: TPopAccess;
  F: TLayoutCountForm;
  W: TWatchedContent;
begin
  // #380. The usual content: a container left hidden on the form. Handing it back must not
  // show it there, not even for a moment -- it used to arrive still visible from the popup,
  // at the popup's coordinates, and the form re-laid itself out after every step (Parent,
  // bounds, align, visibility), which on screen is the window jumping.
  FCtl.LoadThemeCss(ThemeCss);
  F := NewWatchedHome(W, Rect(CPanelL, CPanelT, CPanelL + CContentW, CPanelT + CContentH),
    False, alNone);
  P := TPopAccess.Create(nil);
  try
    P.Controller := FCtl;
    P.Content := W;
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('shown in the popup', W.Visible and (W.Parent <> F));
    W.Watching := True;
    F.Passes := 0;
    P.Hide;
    AssertEquals('never shown on its form while it was handed back', 0, W.ShownOnHome);
    AssertEquals('the form lays itself out once, with the content home', 1, F.Passes);
    AssertSame('home', F, W.Parent);
    AssertTrue('where it was', EqualRect(W.HomeBounds, W.BoundsRect));
    AssertFalse('and hidden, as it was', W.Visible);
  finally
    P.Free;
    F.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestReleaseShowsContentOnlyWhereItBelongs;
var
  P: TPopAccess;
  F: TLayoutCountForm;
  W: TWatchedContent;
begin
  // #380, a content the form shows too: it comes back showing, but only once it is back
  // where it belongs -- never at the place it held in the popup (the user's patch, giving
  // back the visibility first, only helped a content that was hidden).
  FCtl.LoadThemeCss(ThemeCss);
  F := NewWatchedHome(W, Rect(CPanelL, CPanelT, CPanelL + CContentW, CPanelT + CContentH),
    True, alNone);
  P := TPopAccess.Create(nil);
  try
    P.Controller := FCtl;
    P.Content := W;
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertFalse('the popup holds it somewhere else', EqualRect(W.HomeBounds, W.BoundsRect));
    W.Watching := True;
    F.Passes := 0;
    P.Hide;
    AssertEquals('never shown on its form anywhere but its own place', 0, W.ShownMisplaced);
    AssertEquals('the form lays itself out once, with the content home', 1, F.Passes);
    AssertSame('home', F, W.Parent);
    AssertTrue('where it was', EqualRect(W.HomeBounds, W.BoundsRect));
    AssertTrue('and showing, as it was', W.Visible);
  finally
    P.Free;
    F.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestAdoptLaysTheFormOutOnce;
var
  P: TPopAccess;
  F: TLayoutCountForm;
  W: TWatchedContent;
begin
  // #380, the other way: a content aligned on its form, taken into the popup. Dropping its
  // align and taking it off the form are one change to the form, so one layout pass, not one
  // for each step.
  FCtl.LoadThemeCss(ThemeCss);
  F := NewWatchedHome(W, Rect(CPanelL, CPanelT, CPanelL + CContentW, CPanelT + CContentH),
    True, alTop);
  P := TPopAccess.Create(nil);
  try
    P.Controller := FCtl;
    P.Content := W;
    F.Passes := 0;
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('taken into the popup', W.Parent <> F);
    AssertEquals('the form lays itself out once', 1, F.Passes);
    P.Hide;
    AssertSame('and back home on Hide', F, W.Parent);
    AssertTrue('aligned as it was', W.Align = alTop);
  finally
    P.Free;
    F.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestHideIsIdempotent;
var
  P: TPopAccess;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := TPopAccess(NewPopover);
  try
    P.OnHide := @HandleHide;
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    P.Hide;
    AssertEquals('OnHide fired once per dismissal', 1, FHidden);
    P.Hide;
    AssertEquals('a Hide on a hidden popover fires nothing', 1, FHidden);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestShowWithoutTargetIsInert;
var
  P: TTyPopover;
begin
  // A popover is always ABOUT something: with nothing to point at there is nowhere to put it.
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    P.Show;
    AssertFalse('nothing happened', P.Showing);
    AssertSame('and the container never moved', FForm, FPanel.Parent);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestDesignTimeShowIsInert;
var
  P: TTyPopover;
begin
  // A popover is a runtime gesture, not a designer preview: the IDE must never end up with
  // the form's container re-parented into a stray popup window.
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    TPopAccess(P).SetDesigning(True, False);   // protected in TComponent; reach it via the access class
    P.ShowAt(Rect(100, 100, 180, 124));
    AssertFalse('inert', P.Showing);
    AssertSame('the container stayed put', FForm, FPanel.Parent);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestFreeingContentTakesThePopoverDown;
var
  P: TPopAccess;
begin
  // The container is being freed out from under a live popup: there is nothing left to show
  // and nothing left to hand back, so the popover goes down rather than dangle.
  FCtl.LoadThemeCss(ThemeCss);
  P := TPopAccess(NewPopover);
  try
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('up', P.Showing);
    FreeAndNil(FPanel);
    AssertNull('the reference is dropped, not dangled', P.Content);
    AssertFalse('and the popup came down', P.Showing);
  finally
    P.Free;
  end;
end;

{ #381's set-up: a content on a parent of its own (Host, owned by nobody, so the test can free
  it), with the content owned by the form so it outlives that parent. }
procedure NewHostedContent(AForm: TForm; out AHost, AContent: TWinControl);
begin
  AHost := TWinControl.Create(nil);
  AHost.Parent := AForm;
  AHost.SetBounds(0, 0, 300, 200);
  AContent := TWinControl.Create(AForm);
  AContent.Parent := AHost;
  AContent.SetBounds(CPanelL, CPanelT, CContentW, CContentH);
  AContent.Visible := False;
end;

procedure TTyPopoverComponentTest.TestHideAfterTheContentsParentIsFreedLeavesItUnparented;
var
  P: TPopAccess;
  host, W: TWinControl;
begin
  // #381. The content's own parent is freed while the popup has the content. Hide used to
  // hand the content back to it -- to freed memory. It is let go of instead, and the content
  // is left unparented: what LCL leaves of a freed control's children (it never frees them;
  // their owner does), with its own bounds, align and visibility given back.
  FCtl.LoadThemeCss(ThemeCss);
  NewHostedContent(FForm, host, W);
  P := TPopAccess.Create(nil);
  try
    P.Controller := FCtl;
    P.Content := W;
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('in the popup', W.Parent <> host);
    BeginPoison;   // a hand-back to the freed parent faults every time
    try
      host.Free;
      P.Hide;
    finally
      EndPoison;
    end;
    AssertFalse('down', P.Showing);
    AssertNull('left unparented', W.Parent);
    AssertEquals('its own left', CPanelL, W.Left);
    AssertEquals('its own top', CPanelT, W.Top);
    AssertFalse('and hidden, as it was', W.Visible);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestAParentThatIsAlsoTheTargetStaysWatched;
var
  P: TPopAccess;
  host, W: TWinControl;
begin
  // #381. The content's parent can be the Target too, and then the two share one watch:
  // letting go of the Target while the popup is up must leave the parent watched.
  FCtl.LoadThemeCss(ThemeCss);
  NewHostedContent(FForm, host, W);
  P := TPopAccess.Create(nil);
  try
    P.Controller := FCtl;
    P.Content := W;
    P.Target := host;
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    P.Target := nil;
    BeginPoison;
    try
      host.Free;
      P.Hide;
    finally
      EndPoison;
    end;
    AssertNull('left unparented, not handed to the freed parent', W.Parent);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestFreeingControllerFallsBackToTheDefault;
var
  P: TPopAccess;
  c: TTyStyleController;
begin
  // The ActiveController rule: a popover whose controller went away resolves against the
  // global default rather than dereferencing a freed one.
  c := TTyStyleController.Create(nil);
  P := TPopAccess(NewPopover);
  try
    P.Controller := c;
    AssertSame('wired', c, P.Controller);
    c.Free;
    AssertNull('dropped, not dangled', P.Controller);
    // Still resolvable — via TyDefaultController, which is what ActiveController falls to.
    P.MeasureFrameAtPPI(96);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestTitleInkFallsBackToTheBodyInk;
var
  P: TPopAccess;
begin
  // NOTE the TyPopoverTitle rule is PRESENT-but-colourless rather than simply omitted: with
  // the property cascade off (the default) the engine applies its built-in base layer to any
  // typeKey the loaded theme leaves untouched, so an omitted rule would resolve the SHIPPED
  // title and this would test the engine, not the control.
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    'TyPopoverTitle { font-weight: 700; }'));
  P := TPopAccess(NewPopover);
  try
    P.Title := 'Confirm';
    AssertEquals('no title colour -> the popup''s own ink',
      Int64(P.PopoverStyle.TextColor), Int64(P.TitleInk));
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestTitleInkUsesItsOwnTypeKey;
var
  P: TPopAccess;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    'TyPopoverTitle { color: #10B981; }'));
  P := TPopAccess(NewPopover);
  try
    P.Title := 'Confirm';
    AssertTrue('the title takes TyPopoverTitle''s colour, not the body''s',
      P.TitleInk <> P.PopoverStyle.TextColor);
    AssertEquals('and it is the one the theme named', Int64(TyRGB($10, $B9, $81)),
      Int64(P.TitleInk));
  finally
    P.Free;
  end;
end;

{ TestBodyRendersThemeBackground
  Theme: a strongly blue TyPopover fill. Probe the body's centre and assert it is the themed
  fill — i.e. the popup paints from the token, not from an LCL colour. }
procedure TTyPopoverComponentTest.TestBodyRendersThemeBackground;
var
  P: TPopAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    'TyPopover { background: #3B82F6; color: #FFFFFF; border-radius: 6px;'
    + ' padding: 10px 12px; font-size: 12px; }'));
  Bmp := TBitmap.Create;
  P := TPopAccess(NewPopover);
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(224, 128);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, 128);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, 128), psvBottom, 112, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      Px := Reread.GetPixel(112, 64);   // well inside the body, clear of its rounded corners
      AssertTrue('body painted in the themed fill',
        (Px.blue > 180) and (Px.red < 120));
    finally
      Reread.Free;
    end;
  finally
    P.Free;
    Bmp.Free;
  end;
end;

{ TestNoBorderRunsAcrossTheArrowBase
  A balloon is ONE shape. Drawn as a rounded rect plus a triangle, the body's own border ran
  straight across the wedge's base, so the arrow read as a separate sliver stuck onto a closed
  box -- reported from the real machine against TTyBalloonHint, and TTyPopover shared the code
  shape and the defect.

  The fixture is deliberate: border-radius 0 so the top edge is straight all the way (a radius
  would make "is this row border?" depend on the corner arc), a 4px border so there is an
  opaque core rather than one antialiased hairline (StrokeBorder centres on an inset line, so
  a 1px border lands as a ~50% blend and proves nothing), and colours that are neither the
  clRed sentinel nor each other: lime body, blue border.

  The claim: on the row just inside the body's top edge, the pixel under the APEX is body
  fill, not border. Away from the wedge that same row IS border -- asserted too, so the test
  cannot pass by the border having vanished everywhere. }
procedure TTyPopoverComponentTest.TestNoBorderRunsAcrossTheArrowBase;
var
  P: TPopAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    'TyPopover { background: #00FF00; color: #111111; border-radius: 0px;'
    + ' border: 4px solid #0000FF; padding: 10px 12px; font-size: 12px; }'));
  Bmp := TBitmap.Create;
  P := TPopAccess(NewPopover);
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(224, 128);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, 128);
    { psvBottom: the body hangs below the anchor, so its wedge is on TOP. Arrow size 8 =>
      the strip is rows 0..7 and the body starts at y=8; the apex is at (112,0). }
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, 128), psvBottom, 112, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      { Row 9 is inside the 4px border band (rows 8..11) of the body's top edge. Under the
        apex it must be the body's fill: the outline goes UP the wedge here, not across. }
      Px := Reread.GetPixel(112, 9);
      AssertTrue(Format('no border across the arrow base (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), (Px.green > 180) and (Px.blue < 120));
      { The same row well clear of the wedge is the border -- otherwise the assertion above
        would also pass on a popover that simply lost its border. }
      Px := Reread.GetPixel(40, 9);
      AssertTrue(Format('the body still has its top border away from the wedge (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), (Px.blue > 180) and (Px.green < 120));
      { And the wedge itself still carries the fill out past the body edge -- sampled at y=6,
        not at the apex: the two slanted sides converge there, so the tip is mostly stroke. }
      Px := Reread.GetPixel(112, 6);
      AssertTrue(Format('the wedge is still filled (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), (Px.green > 180) and (Px.blue < 120));
    finally
      Reread.Free;
    end;

    { The SAME claim on a horizontal wedge. This is not redundancy: the side the wedge leaves
      is the OPPOSITE of the side of the anchor the body sits on, so psvRight must produce a
      pointer on the body's LEFT edge. A mapping that mixed the axes up would still look
      plausible on psvBottom and be wrong here. }
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, 128);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, 128), psvRight, 64, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      { Strip is columns 0..7, body starts at x=8, border band is columns 8..11. }
      Px := Reread.GetPixel(9, 64);
      AssertTrue(Format('no border across the horizontal arrow base (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), (Px.green > 180) and (Px.blue < 120));
      Px := Reread.GetPixel(9, 110);
      AssertTrue(Format('the left border survives away from the wedge (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), (Px.blue > 180) and (Px.green < 120));
      Px := Reread.GetPixel(6, 64);
      AssertTrue(Format('the horizontal wedge is filled (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), (Px.green > 180) and (Px.blue < 120));
    finally
      Reread.Free;
    end;
  finally
    P.Free;
    Bmp.Free;
  end;
end;

{ TestArrowCarriesTheBodyFillPastItsEdge
  The arrow is the body carried out past its own edge, so it must be the body's colour — and
  only WHERE the triangle is: the rest of the strip stays untouched, which is what makes the
  window's shaped silhouette read as a wedge rather than a bar. }
procedure TTyPopoverComponentTest.TestArrowCarriesTheBodyFillPastItsEdge;
var
  P: TPopAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    'TyPopover { background: #3B82F6; color: #FFFFFF; border-radius: 6px;'
    + ' padding: 10px 12px; font-size: 12px; }'));
  Bmp := TBitmap.Create;
  P := TPopAccess(NewPopover);
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(224, 128);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, 128);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, 128), psvBottom, 112, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      // Apex (112,0), base (104,8)..(120,8): at y=4 the wedge spans x 108..116.
      Px := Reread.GetPixel(112, 4);
      AssertTrue('the wedge is the body fill', (Px.blue > 180) and (Px.red < 120));
      // Same strip, far from the wedge: nothing drawn, so the canvas shows through.
      Px := Reread.GetPixel(20, 3);
      AssertTrue('the rest of the strip is untouched',
        (Px.red > 200) and (Px.green < 60) and (Px.blue < 60));
    finally
      Reread.Free;
    end;
  finally
    P.Free;
    Bmp.Free;
  end;
end;

{$IFDEF LCLCocoa}
procedure TTyPopoverComponentTest.TestCocoaArrowStripIsTransparent;
var
  P: TPopAccess;
  Popup: TForm;
  View: NSView;
  Image: NSBitmapImageRep;
  Bounds: NSRect;
  ArrowX, BodyX: NSInteger;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := TPopAccess(NewPopover);
  try
    P.Placement := ppRight;
    P.BeginShowing(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    Popup := TForm(FPanel.Parent);
    Popup.HandleNeeded;
    View := NSView(NSScrollView(Popup.Handle).documentView);
    AssertTrue('the popup has a native document view', View <> nil);

    // Cache the actual Cocoa paint, including the LCL background pass, without showing a window.
    Bounds := View.bounds;
    Image := View.bitmapImageRepForCachingDisplayInRect(Bounds);
    AssertTrue('the captured canvas has an alpha channel', (Image <> nil) and Image.hasAlpha);
    View.cacheDisplayInRect_toBitmapImageRep(Bounds, Image);

    ArrowX := Round(Image.pixelsWide * 3 / Bounds.size.width);
    BodyX := Round(Image.pixelsWide * 12 / Bounds.size.width);
    AssertEquals('the strip away from the arrow is transparent', 0.0,
      Image.colorAtX_y(ArrowX, Image.pixelsHigh div 4).alphaComponent, 0.0);
    AssertEquals('the arrow is opaque', 1.0,
      Image.colorAtX_y(ArrowX, Image.pixelsHigh div 2).alphaComponent, 0.0);
    AssertEquals('the body is opaque', 1.0,
      Image.colorAtX_y(BodyX, Image.pixelsHigh div 2).alphaComponent, 0.0);
    AssertFalse('the window composites the captured alpha', View.window.isOpaque);
    AssertEquals('the window background is clear', 0.0, View.window.backgroundColor.alphaComponent, 0.0);
  finally
    P.Free;
  end;
end;
{$ENDIF}

{ TestNoArrowLeavesNoStrip
  ShowArrow off: the body IS the frame, so the pixels the strip would have occupied are body. }
procedure TTyPopoverComponentTest.TestNoArrowLeavesNoStrip;
var
  P: TPopAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    'TyPopover { background: #3B82F6; color: #FFFFFF; border-radius: 0px;'
    + ' padding: 10px 12px; font-size: 12px; }'));
  Bmp := TBitmap.Create;
  P := TPopAccess(NewPopover);
  try
    P.ShowArrow := False;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(224, 128);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, 128);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, 128), psvBottom, 112, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      Px := Reread.GetPixel(20, 3);   // where the strip WOULD be
      AssertTrue('the body reaches the frame edge', (Px.blue > 180) and (Px.red < 120));
    finally
      Reread.Free;
    end;
  finally
    P.Free;
    Bmp.Free;
  end;
end;

{ TestGradientBodyDrawsNoArrow
  Graceful degradation: the arrow is the body's SOLID fill carried out past its edge, so a
  gradient body has no one colour to carry — and this library never invents one. The strip is
  still reserved (nothing shifts); the popup simply reads as a floating card. }
procedure TTyPopoverComponentTest.TestGradientBodyDrawsNoArrow;
var
  P: TPopAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    'TyPopover { background: linear-gradient(90deg, #3B82F6, #1D4ED8); color: #FFFFFF;'
    + ' border-radius: 0px; padding: 10px 12px; font-size: 12px; }'));
  Bmp := TBitmap.Create;
  P := TPopAccess(NewPopover);
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(224, 128);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, 128);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, 128), psvBottom, 112, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      Px := Reread.GetPixel(112, 64);
      AssertTrue('the gradient body still paints', (Px.blue > 140) and (Px.red < 120));
      Px := Reread.GetPixel(112, 3);   // dead centre of where the wedge would be
      AssertTrue('but no wedge was invented in the strip',
        (Px.red > 200) and (Px.green < 60) and (Px.blue < 60));
    finally
      Reread.Free;
    end;
  finally
    P.Free;
    Bmp.Free;
  end;
end;

{ TestTitleBandFillsItsThemeBackground
  TyPopoverTitle sets its own background: the header strip must take THAT fill (not the
  body's), proving the band resolves from its own typeKey. }
procedure TTyPopoverComponentTest.TestTitleBandFillsItsThemeBackground;
var
  P: TPopAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;
  L: TTyPopoverLayout;
  h: Integer;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    'TyPopoverTitle { background: #10B981; color: #FFFFFF; }'));
  Bmp := TBitmap.Create;
  P := TPopAccess(NewPopover);
  try
    P.Title := 'Confirm';
    h := P.MeasureFrameAtPPI(96).cy;
    L := P.LayoutIn(224, h, psvBottom, 112, 96);
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(224, h);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, h);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, h), psvBottom, 112, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      // The band's left edge, clear of the headline's glyphs.
      Px := Reread.GetPixel(L.TitleRect.Right - 2,
        (L.TitleRect.Top + L.TitleRect.Bottom) div 2);
      AssertTrue('the band is the TyPopoverTitle fill',
        (Px.green > 120) and (Px.green > Px.red + 30) and (Px.green > Px.blue + 30));
    finally
      Reread.Free;
    end;
  finally
    P.Free;
    Bmp.Free;
  end;
end;

{ TestNoThemedBackgroundDrawsNothing
  A theme whose TyPopover rule declares no background gets NO popup — not a hard-coded one.
  NOTE the rule must be PRESENT-but-backgroundless rather than simply omitted: with the
  property cascade off (the default) the engine applies its built-in base layer to any typeKey
  the loaded theme leaves untouched, so an omitted rule would resolve the SHIPPED body and this
  would test the engine, not the control. }
procedure TTyPopoverComponentTest.TestNoThemedBackgroundDrawsNothing;
var
  P: TPopAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    'TyPopover { color: #111111; padding: 10px 12px; font-size: 12px; }'));
  Bmp := TBitmap.Create;
  P := TPopAccess(NewPopover);
  try
    P.Title := 'Confirm';
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(224, 150);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, 224, 150);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 224, 150), psvBottom, 112, 96);
    Reread := TBGRABitmap.Create(Bmp);
    try
      // Not the body, not the arrow, not the title: nothing at all.
      Px := Reread.GetPixel(112, 75);
      AssertTrue('nothing painted in the middle',
        (Px.red > 200) and (Px.green < 60) and (Px.blue < 60));
      Px := Reread.GetPixel(112, 4);
      AssertTrue('nor a wedge in the strip',
        (Px.red > 200) and (Px.green < 60) and (Px.blue < 60));
    finally
      Reread.Free;
    end;
  finally
    P.Free;
    Bmp.Free;
  end;
end;

const
  { D4 fixtures: a rounded body with an opaque 4px border (StrokeBorder centres on an inset
    line, so a 1px border is a ~50% blend that proves nothing), lime fill, blue border, on
    the clRed sentinel ground. }
  CRoundBordered = 'TyPopover { background: #00FF00; color: #111111; border-radius: 8px;'
    + ' border: 4px solid #0000FF; padding: 10px 12px; font-size: 12px; }';
  CRoundBorderless = 'TyPopover { background: #00FF00; color: #111111; border-radius: 8px;'
    + ' padding: 10px 12px; font-size: 12px; }';
  CSquareBordered = 'TyPopover { background: #00FF00; color: #111111; border-radius: 0px;'
    + ' border: 4px solid #0000FF; padding: 10px 12px; font-size: 12px; }';

function IsSentinel(const APx: TBGRAPixel): Boolean;
begin
  Result := (APx.red > 200) and (APx.green < 60) and (APx.blue < 60);
end;

function IsBorderBlue(const APx: TBGRAPixel): Boolean;
begin
  Result := (APx.blue > 150) and (APx.green < 120) and (APx.red < 120);
end;

{ Paint P into a fresh AW x AH sentinel ground and hand back a readable copy. }
function RenderOnSentinel(P: TPopAccess; AW, AH: Integer; ASide: TTyPopoverSide;
  ATipLocal: Integer): TBGRABitmap;
var
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(AW, AH);
    Bmp.Canvas.Brush.Color := clRed;
    Bmp.Canvas.FillRect(0, 0, AW, AH);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, AW, AH), ASide, ATipLocal, 96);
    Result := TBGRABitmap.Create(Bmp);
  finally
    Bmp.Free;
  end;
end;

{ TestGeometryKeepsTheTipOnTheStraightRun
  The anchor sits at the work area's far left, so the frame hugs that edge and the tip is
  clamped. With an 8px corner and a 4px border it must come to rest a half-base (8) + the
  corner (8) + the border (4) in -- the wedge's base then starts where the outline's straight
  run does. Placement and layout agree on it. }
procedure TTyPopoverComponentTest.TestGeometryKeepsTheTipOnTheStraightRun;
var
  P: TTyPopover;
  g: TTyPopoverGeometry;
  L: TTyPopoverLayout;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    CRoundBordered));
  P := NewPopover;
  try
    g := P.GeometryIn(Rect(0, 100, 10, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertEquals('frame hugs the work area', 0, g.Frame.Left);
    AssertEquals('tip = half-base + corner + border in', 8 + 8 + 4, g.TipX - g.Frame.Left);
    L := P.LayoutIn(g.Frame.Right - g.Frame.Left, g.Frame.Bottom - g.Frame.Top, g.Side, 0, 96);
    AssertEquals('the layout clamps to the same place', 20, L.ArrowTip.X);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestBorderlessInsetIsTheRadiusAlone;
var
  P: TTyPopover;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    CRoundBorderless));
  P := NewPopover;
  try
    g := P.GeometryIn(Rect(0, 100, 10, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertEquals('no border: half-base + corner', 8 + 8, g.TipX - g.Frame.Left);
  finally
    P.Free;
  end;
end;

{ TestRoundedCornerBesideTheArrowStaysACurve
  Asked for a tip at the very corner (0), a wedge whose base started inside the 8px curve
  sent the outline back along the top edge: the stroke drew a border bar straight across the
  rounded corner. Pixel (1,9) is just inside the body's top edge (y=8) and well outside the
  corner's arc, so on a correct balloon it is the sentinel ground -- neither border nor fill. }
procedure TTyPopoverComponentTest.TestRoundedCornerBesideTheArrowStaysACurve;
var
  P: TPopAccess;
  R: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    CRoundBordered));
  P := TPopAccess(NewPopover);
  try
    R := RenderOnSentinel(P, 224, 128, psvBottom, 0);
    try
      Px := R.GetPixel(1, 9);
      AssertTrue(Format('the corner outside the curve is untouched (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), IsSentinel(Px));
      // And the balloon is still there: the body's middle is the fill.
      Px := R.GetPixel(112, 64);
      AssertTrue('the body still paints', (Px.green > 180) and (Px.red < 120));
    finally
      R.Free;
    end;
  finally
    P.Free;
  end;
end;

{ TestArrowSidesCarryTheBorder
  One outline: the two slanted sides of the wedge are stroked with the border colour (which a
  wedge pasted onto a box never had), while the base under the apex stays fill. }
procedure TTyPopoverComponentTest.TestArrowSidesCarryTheBorder;
var
  P: TPopAccess;
  R: TBGRABitmap;
  Px: TBGRAPixel;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    CSquareBordered));
  P := TPopAccess(NewPopover);
  try
    R := RenderOnSentinel(P, 224, 128, psvBottom, 112);
    try
      // The stroke's centreline runs (104,10)-(112,2)-(120,10): both pixels sit on it.
      Px := R.GetPixel(106, 8);
      AssertTrue(Format('left slant is border (got %d,%d,%d)', [Px.red, Px.green, Px.blue]),
        IsBorderBlue(Px));
      Px := R.GetPixel(118, 8);
      AssertTrue(Format('right slant is border (got %d,%d,%d)', [Px.red, Px.green, Px.blue]),
        IsBorderBlue(Px));
      Px := R.GetPixel(112, 9);
      AssertTrue(Format('the base under the apex is fill (got %d,%d,%d)',
        [Px.red, Px.green, Px.blue]), (Px.green > 180) and (Px.blue < 120));
    finally
      R.Free;
    end;
  finally
    P.Free;
  end;
end;

const
  { D2: the theme's popover is a square blue card; the override makes one instance a rounded
    lime one with a 4px magenta border. All three colours are far from each other and from
    the clRed sentinel. }
  CThemeBlueSquare = 'TyPopover { background: #3B82F6; color: #111111; border-radius: 0px;'
    + ' padding: 10px 12px; font-size: 12px; }';
  COverrideLime = 'background: #00FF00; border: 4px solid #FF00FF; border-radius: 12px;';

function IsThemeBlue(const APx: TBGRAPixel): Boolean;
begin
  Result := (APx.blue > 180) and (APx.red < 120) and (APx.green < 170);
end;

function IsLime(const APx: TBGRAPixel): Boolean;
begin
  Result := (APx.green > 180) and (APx.red < 120) and (APx.blue < 120);
end;

function IsMagenta(const APx: TBGRAPixel): Boolean;
begin
  Result := (APx.red > 180) and (APx.blue > 180) and (APx.green < 100);
end;

{ TestStyleOverrideRestylesOneInstance
  cx's Color / BorderColor / Rounded / RoundRadius, the library's way: two popovers on one
  theme, one with a StyleOverride. Each paints its own fill, border and corner. }
procedure TTyPopoverComponentTest.TestStyleOverrideRestylesOneInstance;
var
  Plain, Styled: TPopAccess;
  R1, R2: TBGRABitmap;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    CThemeBlueSquare));
  Plain := TPopAccess(NewPopover);
  Styled := TPopAccess(NewPopover);
  R1 := nil;
  R2 := nil;
  try
    Styled.StyleOverride := COverrideLime;
    R1 := RenderOnSentinel(Plain, 224, 128, psvBottom, 112);
    R2 := RenderOnSentinel(Styled, 224, 128, psvBottom, 112);
    AssertTrue('the plain one keeps the theme fill', IsThemeBlue(R1.GetPixel(112, 64)));
    AssertTrue('the styled one takes its own fill', IsLime(R2.GetPixel(112, 64)));
    // Row 9 is inside the body's top edge (y=8): border on the styled one, fill on the plain.
    AssertTrue('the styled one has its own border', IsMagenta(R2.GetPixel(60, 9)));
    AssertTrue('the plain one has none', IsThemeBlue(R1.GetPixel(60, 9)));
    // (2,10) is inside a square corner but outside a 12px rounded one.
    AssertTrue('square corner on the plain one', IsThemeBlue(R1.GetPixel(2, 10)));
    AssertTrue('rounded corner on the styled one', IsSentinel(R2.GetPixel(2, 10)));
  finally
    R1.Free;
    R2.Free;
    Plain.Free;
    Styled.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestClearingStyleOverrideReturnsToTheTheme;
var
  P: TPopAccess;
  R: TBGRABitmap;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    CThemeBlueSquare));
  P := TPopAccess(NewPopover);
  try
    P.StyleOverride := COverrideLime;
    R := RenderOnSentinel(P, 224, 128, psvBottom, 112);
    try
      AssertTrue('overridden', IsLime(R.GetPixel(112, 64)));
    finally
      R.Free;
    end;
    // A new text is a new look, not the cached old one.
    P.StyleOverride := 'background: #FF00FF;';
    R := RenderOnSentinel(P, 224, 128, psvBottom, 112);
    try
      AssertTrue('the new override, not the cached one', IsMagenta(R.GetPixel(112, 64)));
    finally
      R.Free;
    end;
    P.StyleOverride := '';
    R := RenderOnSentinel(P, 224, 128, psvBottom, 112);
    try
      AssertTrue('cleared: the theme again', IsThemeBlue(R.GetPixel(112, 64)));
      AssertTrue('and its square corner', IsThemeBlue(R.GetPixel(2, 10)));
    finally
      R.Free;
    end;
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestStyleOverrideRetunesThisPopoversTokens;
var
  Plain, Tuned: TTyPopover;
begin
  // The '--popover-*' tokens are per-instance too: only the tuned popover's strip grows.
  FCtl.LoadThemeCss(ThemeCss);
  Plain := NewPopover;
  Tuned := NewPopover;
  try
    Tuned.StyleOverride := '--popover-arrow-size: 14px;';
    AssertEquals('the tuned strip', 14 + CPadT + CContentH + CPadB,
      Tuned.MeasureFrameAtPPI(96).cy);
    AssertEquals('the other keeps the theme''s', TyPopoverArrowSize + CPadT + CContentH + CPadB,
      Plain.MeasureFrameAtPPI(96).cy);
    Tuned.StyleOverride := '--popover-offset: 20px;';
    AssertEquals('the offset token too', 144,
      Tuned.GeometryIn(Rect(100, 100, 180, 124), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96).Frame.Top);
  finally
    Plain.Free;
    Tuned.Free;
  end;
end;

{ TestStyleOverrideTextReachesTheTitleAndNothingElse
  The headline is the only text a popover draws, so the override's colour reaches it even
  though the theme gives TyPopoverTitle a colour of its own; its background does NOT (laid on
  the title band too, a gradient would restart inside the band). }
procedure TTyPopoverComponentTest.TestStyleOverrideTextReachesTheTitleAndNothingElse;
var
  P: TPopAccess;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    'TyPopoverTitle { color: #10B981; }'));
  P := TPopAccess(NewPopover);
  try
    P.Title := 'Confirm';
    P.StyleOverride := 'color: #FF0000; background: #000080; font-weight: 300;';
    AssertEquals('the override colours the title', Int64(TyRGB($FF, $00, $00)),
      Int64(P.TitleInk));
    AssertEquals('and sets its weight', 300, P.TitleStyle.FontWeight);
    AssertFalse('but lays no band behind it', tpBackground in P.TitleStyle.Present);
    AssertEquals('the body takes the background', Int64(TyRGB($00, $00, $80)),
      Int64(P.PopoverStyle.Background.Color));
  finally
    P.Free;
  end;
end;

const
  { D1: the animation tokens, pinned (round numbers so every frame is arithmetic). }
  CAnimRoot = ':root { --popover-show-duration: 160; --popover-hide-duration: 80;'
    + ' --popover-move-distance: 8px; }';
  CAnchor: TRect = (Left: 100; Top: 100; Right: 180; Bottom: 124);
  CWork: TRect = (Left: CWorkL; Top: CWorkT; Right: CWorkR; Bottom: CWorkB);

procedure TTyPopoverComponentTest.TestAnimationDefaults;
var
  P: TTyPopover;
begin
  P := TTyPopover.Create(nil);
  try
    AssertTrue('animates by default', P.AnimationsEnabled);
    AssertTrue('fades by default', P.AnimationOptions.FadeEffect);
    AssertTrue('moves by default', P.AnimationOptions.MoveEffect);
    AssertEquals('show time follows the theme', -1, P.AnimationOptions.ShowingAnimationTime);
    AssertEquals('hide time follows the theme', -1, P.AnimationOptions.HidingAnimationTime);
    P.AnimationOptions.ShowingAnimationTime := -7;
    AssertEquals('any negative time means the theme''s', -1,
      P.AnimationOptions.ShowingAnimationTime);
    AssertFalse('nothing running', P.Animating);
  finally
    P.Free;
  end;
end;

{ TestShowFadesAndMovesIn
  Armed before the window goes up: transparent, and MoveEffect's distance BELOW where it lands
  (it sits below its anchor, so it rises in). Stepped 16 ms at a time over the pinned 160 ms
  the opacity only climbs and the frame only rises, and the end is the placement, opaque, with
  the window off the layered path again. The midpoint is the ease-out curve's: 1-(1-t)^3. }
procedure TTyPopoverComponentTest.TestShowFadesAndMovesIn;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
  i, lastA, lastTop: Integer;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    AssertTrue('animating', P.Animating);
    AssertTrue('fading', P.Win.AlphaBlend);
    AssertEquals('starts transparent', 0, P.Win.AlphaBlendValue);
    AssertEquals('starts the move distance below', g.Frame.Top + 8, P.Win.Top);
    AssertEquals('no sideways move', g.Frame.Left, P.Win.Left);
    lastA := 0;
    lastTop := P.Win.Top;
    for i := 1 to 4 do
    begin
      AssertTrue('a frame changed', P.AdvanceAnimation(20));
      AssertTrue('opacity only climbs', P.Win.AlphaBlendValue >= lastA);
      AssertTrue('the frame only rises', P.Win.Top <= lastTop);
      lastA := P.Win.AlphaBlendValue;
      lastTop := P.Win.Top;
    end;
    // 80 of 160 ms: eased 1 - 0.5^3 = 0.875.
    AssertEquals('midpoint opacity', Round(255 * 0.875), P.Win.AlphaBlendValue);
    AssertEquals('midpoint position', g.Frame.Top + Round(8 * 0.125), P.Win.Top);
    for i := 1 to 4 do P.AdvanceAnimation(20);
    AssertFalse('done', P.Animating);
    AssertFalse('off the layered path again', P.Win.AlphaBlend);
    AssertEquals('opaque', 255, P.Win.AlphaBlendValue);
    AssertEquals('settled on the placement', g.Frame.Top, P.Win.Top);
    AssertEquals('settled on the placement (x)', g.Frame.Left, P.Win.Left);
    AssertTrue('still up', P.Showing);
  finally
    P.Free;
  end;
end;

{ TestHideFadesOutThenFiresOnHide
  Hide on a popup that is up: Showing drops at once, but the content stays in the window and
  fades with it; OnHide fires once, when the fade ends, with the content back home. The frame
  does not move back out (DevExpress's hide is a fade only). }
procedure TTyPopoverComponentTest.TestHideFadesOutThenFiresOnHide;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    P.Drive := True;
    P.OnHide := @HandleHide;
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    P.AdvanceAnimation(160);
    AssertFalse('shown and settled', P.Animating);
    P.Hide;
    AssertFalse('Showing drops at once', P.Showing);
    AssertTrue('fading out', P.Animating);
    AssertEquals('no OnHide yet', 0, FHidden);
    AssertTrue('the content fades with the window', FPanel.Parent <> FForm);
    AssertTrue('on the layered path', P.Win.AlphaBlend);
    P.AdvanceAnimation(40);
    // 40 of 80 ms back down: eased 0.875 of the way from 0, i.e. alpha 223.
    AssertEquals('half way out', Round(255 * 0.875), P.Win.AlphaBlendValue);
    P.Hide;
    AssertEquals('a second Hide mid-fade adds nothing', 0, FHidden);
    P.AdvanceAnimation(40);
    AssertFalse('done', P.Animating);
    AssertEquals('OnHide once, at the end', 1, FHidden);
    AssertSame('the content is home', FForm, FPanel.Parent);
    AssertFalse('and hidden again, as it was', FPanel.Visible);
    AssertFalse('opacity reset', P.Win.AlphaBlend);
    AssertEquals('it faded where it stood', g.Frame.Top, P.Win.Top);
  finally
    P.Free;
  end;
end;

{ TestAnimationsOffIsTheUnanimatedPopover
  The switch off: the window is never touched -- no AlphaBlend, bounds exactly the placement
  -- there is nothing to step, and Hide is immediate: OnHide and the content's return happen
  inside the call, as before the popover could animate. Drive is on, so it is the switch and
  not a missing window that keeps it still. }
procedure TTyPopoverComponentTest.TestAnimationsOffIsTheUnanimatedPopover;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    P.Drive := True;
    P.OnHide := @HandleHide;
    P.AnimationsEnabled := False;
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    AssertFalse('not animating', P.Animating);
    AssertFalse('never layered', P.Win.AlphaBlend);
    AssertEquals('opacity untouched', 255, P.Win.AlphaBlendValue);
    AssertTrue('exactly the placement', EqualRect(g.Frame, P.Win.BoundsRect));
    AssertFalse('nothing to step', P.AdvanceAnimation(16));
    P.Hide;
    AssertEquals('OnHide inside the call', 1, FHidden);
    AssertSame('content home inside the call', FForm, FPanel.Parent);
    AssertFalse('not animating', P.Animating);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestNoEffectsOrZeroTimesIsTheUnanimatedPopover;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
  pass: Integer;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  for pass := 0 to 1 do
  begin
    FHidden := 0;
    P := TPopAccess(NewPopover);
    try
      P.Drive := True;
      P.OnHide := @HandleHide;
      if pass = 0 then
      begin
        P.AnimationOptions.FadeEffect := False;
        P.AnimationOptions.MoveEffect := False;
      end
      else
      begin
        P.AnimationOptions.ShowingAnimationTime := 0;
        P.AnimationOptions.HidingAnimationTime := 0;
      end;
      g := P.BeginShowing(CAnchor, CWork, 96);
      P.ArmShowAnimation(g, 96);
      AssertFalse(Format('pass %d: not animating', [pass]), P.Animating);
      AssertFalse(Format('pass %d: never layered', [pass]), P.Win.AlphaBlend);
      AssertTrue(Format('pass %d: exactly the placement', [pass]),
        EqualRect(g.Frame, P.Win.BoundsRect));
      P.Hide;
      AssertEquals(Format('pass %d: OnHide inside the call', [pass]), 1, FHidden);
      AssertSame(Format('pass %d: content home', [pass]), FForm, FPanel.Parent);
    finally
      P.Free;
    end;
  end;
end;

procedure TTyPopoverComponentTest.TestFadeOnlyAndMoveOnly;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    // Move only: never layered, but it starts below and rises.
    P.Drive := True;
    P.OnHide := @HandleHide;
    P.AnimationOptions.FadeEffect := False;
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    AssertTrue('animating', P.Animating);
    AssertFalse('no fade', P.Win.AlphaBlend);
    AssertEquals('but the move', g.Frame.Top + 8, P.Win.Top);
    P.AdvanceAnimation(160);
    AssertEquals('settled', g.Frame.Top, P.Win.Top);
    // The hide is a fade; with no fade there is nothing to play: immediate.
    P.Hide;
    AssertEquals('immediate OnHide', 1, FHidden);
  finally
    P.Free;
  end;
  P := TPopAccess(NewPopover);
  try
    // Fade only: transparent at the placement itself.
    P.AnimationOptions.MoveEffect := False;
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    AssertEquals('transparent', 0, P.Win.AlphaBlendValue);
    AssertTrue('where it lands', EqualRect(g.Frame, P.Win.BoundsRect));
  finally
    P.Free;
  end;
end;

{ TestTimesComeFromOptionsThenTheTheme
  The pinned theme says 160 ms. Without an option the show is still running at 144 ms and done
  at 160; ShowingAnimationTime = 32 is done at 32; a StyleOverride token is this popover's own
  theme value. }
procedure TTyPopoverComponentTest.TestTimesComeFromOptionsThenTheTheme;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    P.AdvanceAnimation(144);
    AssertTrue('the theme''s 160 ms: still running at 144', P.Animating);
    P.AdvanceAnimation(16);
    AssertFalse('done at 160', P.Animating);
    P.AnimationOptions.ShowingAnimationTime := 32;
    P.ArmShowAnimation(g, 96);
    P.AdvanceAnimation(31);
    AssertTrue('the option''s 32 ms: running at 31', P.Animating);
    P.AdvanceAnimation(1);
    AssertFalse('done at 32', P.Animating);
    P.AnimationOptions.ShowingAnimationTime := -1;
    P.StyleOverride := '--popover-show-duration: 48; --popover-move-distance: 20px;';
    P.ArmShowAnimation(g, 96);
    AssertEquals('the override''s move distance', g.Frame.Top + 20, P.Win.Top);
    P.AdvanceAnimation(47);
    AssertTrue('the override''s 48 ms: running at 47', P.Animating);
    P.AdvanceAnimation(1);
    AssertFalse('done at 48', P.Animating);
  finally
    P.Free;
  end;
end;

{ TestShowDuringTheFadeOutTurnsItBack
  A Show for the same place while the popup is fading out: it turns round from the opacity it
  had reached -- no jump to 0, no flash to 255 -- and since it never went away there is no
  OnHide (and the content never left). }
procedure TTyPopoverComponentTest.TestShowDuringTheFadeOutTurnsItBack;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
  a: Integer;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    P.Drive := True;
    P.OnHide := @HandleHide;
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    P.AdvanceAnimation(160);
    P.Hide;
    P.AdvanceAnimation(40);
    a := P.Win.AlphaBlendValue;
    AssertTrue('part way out', (a > 0) and (a < 255));
    AssertTrue('turned back', P.TurnBackHide(CAnchor, CWork, 96));
    AssertTrue('up again', P.Showing);
    AssertEquals('from where it was: no jump', a, P.Win.AlphaBlendValue);
    P.AdvanceAnimation(16);
    AssertTrue('and climbing', P.Win.AlphaBlendValue > a);
    P.AdvanceAnimation(160);
    AssertFalse('settled', P.Animating);
    AssertFalse('opaque again', P.Win.AlphaBlend);
    AssertEquals('the dismissal never completed: no OnHide', 0, FHidden);
    AssertTrue('the content never left', FPanel.Parent <> FForm);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestShowElsewhereDuringTheFadeOutFinishesItFirst;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    P.Drive := True;
    P.OnHide := @HandleHide;
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    P.AdvanceAnimation(160);
    P.Hide;
    P.AdvanceAnimation(40);
    // Somewhere else: the old dismissal completes first (its OnHide, its content home), and
    // the caller goes on to a fresh show.
    AssertFalse('not turned back', P.TurnBackHide(Rect(600, 400, 680, 424), CWork, 96));
    AssertEquals('the old dismissal''s OnHide', 1, FHidden);
    AssertSame('its content home', FForm, FPanel.Parent);
    AssertFalse('nothing running', P.Animating);
    AssertFalse('opacity reset', P.Win.AlphaBlend);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestAnimationsOffMidFadeFinishesNow;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    P.Drive := True;
    P.OnHide := @HandleHide;
    g := P.BeginShowing(CAnchor, CWork, 96);
    P.ArmShowAnimation(g, 96);
    P.AdvanceAnimation(160);
    P.Hide;
    P.AdvanceAnimation(20);
    P.AnimationsEnabled := False;
    AssertFalse('finished at once', P.Animating);
    AssertEquals('its OnHide', 1, FHidden);
    AssertSame('content home', FForm, FPanel.Parent);
    AssertFalse('not left half transparent', P.Win.AlphaBlend);
  finally
    P.Free;
  end;
end;

{ TestFreeingMidFadeSendsTheContentHome
  The popover is freed while its fade-out runs on a REAL timer. The content goes home (it
  belongs to the form), OnHide does not fire (a component going away is not a dismissal), and
  nothing reads the freed popover afterwards: its memory is poisoned and the message queue is
  pumped past a timer tick, so a timer left running into it would fault. }
procedure TTyPopoverComponentTest.TestFreeingMidFadeSendsTheContentHome;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
  t0: QWord;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    ':root { --popover-show-duration: 160; --popover-hide-duration: 5000; }'));
  P := TPopAccess(NewPopover);
  P.Drive := True;
  P.OnHide := @HandleHide;
  g := P.BeginShowing(CAnchor, CWork, 96);
  P.ArmShowAnimation(g, 96);
  P.AdvanceAnimation(160);
  P.Hide;
  AssertTrue('fading', P.Animating);
  BeginPoison;
  try
    P.Free;
    t0 := GetTickCount64;
    repeat
      Application.ProcessMessages;
      Sleep(5);
    until GetTickCount64 - t0 > 80;
  finally
    EndPoison;
  end;
  AssertSame('the content is home', FForm, FPanel.Parent);
  AssertEquals('original bounds', CPanelL, FPanel.Left);
  AssertEquals('destroying is not a dismissal: no OnHide', 0, FHidden);
end;

{ TestFreeingWhileUpDoesNotStartAFade
  Freed while up (and with a window that could fade): the destructor's Hide must not start a
  fade-out that outlives the component -- the content goes home inside the Free. }
procedure TTyPopoverComponentTest.TestFreeingWhileUpDoesNotStartAFade;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  P.Drive := True;
  g := P.BeginShowing(CAnchor, CWork, 96);
  P.ArmShowAnimation(g, 96);
  P.AdvanceAnimation(40);
  AssertTrue('mid-show', P.Animating);
  P.Free;
  AssertSame('the content is home', FForm, FPanel.Parent);
  AssertFalse('hidden again, as it was', FPanel.Visible);
end;

const
  { D3: a target well inside the work area. }
  CTarget: TRect = (Left: 100; Top: 100; Right: 500; Bottom: 400);

procedure TTyPopoverComponentTest.TestFlyoutDefaults;
var
  P: TTyPopover;
begin
  P := TTyPopover.Create(nil);
  try
    AssertFalse('the bubble by default', P.FlyoutPanel.Active);
    AssertTrue('top edge by default, as DevExpress''s', P.FlyoutPanel.Align = fpaTop);
  finally
    P.Free;
  end;
end;

{ TestFlyoutSpansTheTargetEdge
  Each edge: the panel lies inside the target along it, as long as that edge, as thick as the
  content's designed size in its padding -- with no arrow strip in the thickness. }
procedure TTyPopoverComponentTest.TestFlyoutSpansTheTargetEdge;
var
  P: TTyPopover;
  g: TTyPopoverGeometry;
  thickV, thickH: Integer;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    P.FlyoutPanel.Active := True;
    thickV := CPadT + CContentH + CPadB;   // 120
    thickH := CPadL + CContentW + CPadR;   // 224
    P.FlyoutPanel.Align := fpaTop;
    g := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('top', EqualRect(Rect(100, 100, 500, 100 + thickV), g.Frame));
    AssertFalse('never flips', g.Flipped);
    P.FlyoutPanel.Align := fpaBottom;
    g := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('bottom', EqualRect(Rect(100, 400 - thickV, 500, 400), g.Frame));
    P.FlyoutPanel.Align := fpaLeft;
    g := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('left', EqualRect(Rect(100, 100, 100 + thickH, 400), g.Frame));
    P.FlyoutPanel.Align := fpaRight;
    g := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('right', EqualRect(Rect(500 - thickH, 100, 500, 400), g.Frame));
    // The length follows the target, not the content.
    P.FlyoutPanel.Align := fpaTop;
    g := P.GeometryIn(Rect(100, 100, 900, 400), Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertEquals('a wider target, a longer panel', 800, g.Frame.Right - g.Frame.Left);
  finally
    P.Free;
  end;
end;

{ TestFlyoutHasNoArrow
  ShowArrow stays True, yet the flyout has no arrow: no strip in the layout, and the frame's
  top rows -- where a bubble's strip would be -- are the body's fill, not the ground. }
procedure TTyPopoverComponentTest.TestFlyoutHasNoArrow;
var
  P: TPopAccess;
  L: TTyPopoverLayout;
  R: TBGRABitmap;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap,
    CThemeBlueSquare));
  P := TPopAccess(NewPopover);
  try
    P.FlyoutPanel.Active := True;
    AssertTrue('ShowArrow itself untouched', P.ShowArrow);
    L := P.LayoutIn(400, 120, TyFlyoutSide(fpaTop), 200, 96);
    AssertTrue('no arrow box', L.ArrowRect.Right <= L.ArrowRect.Left);
    AssertTrue('the body is the frame', EqualRect(Rect(0, 0, 400, 120), L.BodyRect));
    R := RenderOnSentinel(P, 400, 120, TyFlyoutSide(fpaTop), 200);
    try
      AssertTrue('body where a strip would be', IsThemeBlue(R.GetPixel(20, 3)));
      AssertTrue('and under where an apex would be', IsThemeBlue(R.GetPixel(200, 1)));
    finally
      R.Free;
    end;
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestFlyoutIgnoresPlacementAndOffBringsTheBubbleBack;
var
  P: TTyPopover;
  bubble, a, b, back: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := NewPopover;
  try
    bubble := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    P.FlyoutPanel.Active := True;
    a := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    P.Placement := ppTopRight;
    b := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('Placement does not move a flyout', EqualRect(a.Frame, b.Frame));
    P.Placement := ppBottom;
    P.FlyoutPanel.Active := False;
    back := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertTrue('off again: the bubble, exactly', EqualRect(bubble.Frame, back.Frame));
    AssertTrue('on the same side', bubble.Side = back.Side);
    AssertEquals('pointing at the same place', bubble.TipX, back.TipX);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestFlyoutStretchesTheContentAlongTheEdge;
var
  P: TPopAccess;
begin
  FCtl.LoadThemeCss(ThemeCss);
  P := TPopAccess(NewPopover);
  try
    P.FlyoutPanel.Active := True;
    P.BeginShowing(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    AssertEquals('stretched to the edge, inside the padding', 400 - CPadL - CPadR, FPanel.Width);
    AssertEquals('its designed thickness', CContentH, FPanel.Height);
    AssertEquals('no strip above it', CPadT, FPanel.Top);
    P.Hide;
    AssertEquals('and home at its own size', CContentW, FPanel.Width);
  finally
    P.Free;
  end;
end;

procedure TTyPopoverComponentTest.TestFlyoutMovesInFromItsEdge;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(NewPopover);
  try
    P.FlyoutPanel.Active := True;
    P.FlyoutPanel.Align := fpaTop;
    g := P.BeginShowing(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    P.ArmShowAnimation(g, 96);
    AssertEquals('starts out of the top edge', g.Frame.Top - 8, P.Win.Top);
    P.AdvanceAnimation(160);
    AssertEquals('lands on the edge', g.Frame.Top, P.Win.Top);
    P.FlyoutPanel.Align := fpaRight;
    g := P.GeometryIn(CTarget, Rect(CWorkL, CWorkT, CWorkR, CWorkB), 96);
    P.ArmShowAnimation(g, 96);
    AssertEquals('starts out of the right edge', g.Frame.Left + 8, P.Win.Left);
  finally
    P.Free;
  end;
end;

{ ============================== TTyPopoverDismissTest ============================== }

procedure TTyPopoverDismissTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(ThemeCss);
  FForm := TForm.CreateNew(nil);
  FPanel := TWinControl.Create(FForm);
  FPanel.Parent := FForm;
  FPanel.SetBounds(CPanelL, CPanelT, CContentW, CContentH);
  FPanel.Visible := False;
  FButton := TWinControl.Create(FForm);
  FButton.Parent := FForm;
  FButton.SetBounds(100, 100, 80, 24);
  FOther := TWinControl.Create(FForm);
  FOther.Parent := FForm;
  FOther.SetBounds(400, 300, 80, 24);
  FPop := TPopAccess.Create(nil);
  FPop.Controller := FCtl;
  FPop.Content := FPanel;
  FPop.Target := FButton;
  FPop.OnHide := @HandleHide;
  FHidden := 0;
  FReasonInOnHide := phrCode;
end;

procedure TTyPopoverDismissTest.TearDown;
begin
  FPop.Free;
  FForm.Free;
  FCtl.Free;
end;

procedure TTyPopoverDismissTest.HandleHide(Sender: TObject);
begin
  Inc(FHidden);
  FReasonInOnHide := FPop.HideReason;
end;

procedure TTyPopoverDismissTest.ToggleClick(Sender: TObject);
begin
  // BeginShowing stands in for Show: the headless runner cannot put the window up.
  if FPop.Showing then
    FPop.Hide
  else
    TPopAccess(FPop).BeginShowing(CAnchor, CWork, 96);
end;

procedure TTyPopoverDismissTest.ShowIt;
begin
  TPopAccess(FPop).BeginShowing(CAnchor, CWork, 96);
end;

procedure TTyPopoverDismissTest.Deactivate;
var
  w: TForm;
begin
  // What LCL does when another form takes the focus: the window's OnDeactivate.
  w := TPopAccess(FPop).Win;
  AssertTrue('the window listens for its deactivation', Assigned(w.OnDeactivate));
  w.OnDeactivate(w);
end;

procedure TTyPopoverDismissTest.PressEscape;
var
  k: Word;
begin
  k := VK_ESCAPE;
  TFormAccess(TPopAccess(FPop).Win).KeyDown(k, []);
end;

procedure TTyPopoverDismissTest.Pump(AMs: Integer);
var
  t0: QWord;
begin
  t0 := GetTickCount64;
  repeat
    Application.ProcessMessages;
    Sleep(5);
  until GetTickCount64 - t0 > QWord(AMs);
end;

{ TestPressElsewhereDismissesAtOnce
  The rule that was always there, and the contrast for every test below: the window loses the
  activation with the pointer somewhere else, and the popover is down before the call returns. }
procedure TTyPopoverDismissTest.TestPressElsewhereDismissesAtOnce;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FOther;
  Deactivate;
  AssertFalse('down at once', P.Showing);
  AssertEquals('its OnHide', 1, FHidden);
  AssertTrue('a click away', P.HideReason = phrClickOutside);
  AssertFalse('nothing left waiting', P.PressWaiting);
  AssertSame('the content is home', FForm, FPanel.Parent);
end;

{ TestPressOnTheTargetIsNotAnOutsideClick
  The same deactivation with the pointer pressed on Target: the press belongs to the Target,
  so the popover is still up -- and still holds its content -- when the Target sees it. }
procedure TTyPopoverDismissTest.TestPressOnTheTargetIsNotAnOutsideClick;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  AssertTrue('still up for the Target to see', P.Showing);
  AssertEquals('no OnHide', 0, FHidden);
  AssertTrue('the press waits to be settled', P.PressWaiting);
  AssertTrue('the content stays in the popup', FPanel.Parent <> FForm);
end;

{ TestTheTargetsClickClosesItAndItStaysClosed
  The toggle: the Target's OnClick finds the popover showing and hides it; settling the press
  afterwards changes nothing; and the next click opens it. One OnHide, and the reason is the
  handler's Hide, not a click away. }
procedure TTyPopoverDismissTest.TestTheTargetsClickClosesItAndItStaysClosed;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  ToggleClick(FButton);
  AssertFalse('the click on its own trigger closed it', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);
  AssertTrue('hidden by the handler', P.HideReason = phrCode);
  AssertFalse('the handler answered the press', P.PressWaiting);
  Deactivate;   // a window going down may report its deactivation once more
  AssertFalse('a hidden popover holds no press', P.PressWaiting);
  P.SettleTargetPress;
  P.TargetPressTick;
  P.TargetPressTick;
  AssertFalse('and it stays closed', P.Showing);
  AssertEquals('still one OnHide', 1, FHidden);
  AssertTrue('nor is that a second dismissal with a reason of its own', P.HideReason = phrCode);
  AssertSame('the content is home', FForm, FPanel.Parent);
  ToggleClick(FButton);
  AssertTrue('the next click opens it', P.Showing);
end;

{ TestAnUntouchedPopoverDismissesWhenTheClickIsOver
  The Target is only an anchor: its click does nothing to the popover, the window does not get
  the activation back, and so the press was a click away after all -- once it is settled. }
procedure TTyPopoverDismissTest.TestAnUntouchedPopoverDismissesWhenTheClickIsOver;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  AssertTrue('up until the click is over', P.Showing);
  P.SettleTargetPress;
  AssertFalse('then it goes, like any click away', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);
  AssertTrue('the reason OnHide saw', FReasonInOnHide = phrClickOutside);
  AssertTrue('and the one that stays', P.HideReason = phrClickOutside);
  AssertFalse('settled', P.PressWaiting);
  P.SettleTargetPress;
  AssertEquals('settling twice adds nothing', 1, FHidden);
end;

{ TestShownAgainByTheTargetItStays
  The Target's handler shows the popover again (an "open" button rather than a toggle). That
  answers the press: settling it does not take the popover down, active window or not. }
procedure TTyPopoverDismissTest.TestShownAgainByTheTargetItStays;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  ShowIt;
  AssertFalse('a Show answers the press', P.PressWaiting);
  P.Active := False;
  P.SettleTargetPress;
  P.TargetPressTick;
  P.TargetPressTick;
  AssertTrue('it stays', P.Showing);
  AssertEquals('no OnHide', 0, FHidden);
end;

{ TestActiveAgainItStaysAndCanStillBeDismissed
  Nothing hid or showed it, but its window has the activation again when the click is over
  (the handler put the focus into the content): it stays -- and, being active, the next click
  away still takes it down. The same settle with the window inactive is the previous test's
  dismissal, so it is the activation that decides. }
procedure TTyPopoverDismissTest.TestActiveAgainItStaysAndCanStillBeDismissed;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  P.Active := True;
  P.SettleTargetPress;
  AssertTrue('active again: it stays', P.Showing);
  AssertEquals('no OnHide', 0, FHidden);
  AssertFalse('settled', P.PressWaiting);
  P.Active := False;
  P.PressOn := FOther;
  Deactivate;
  AssertFalse('the next click away dismisses it', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);
end;

{ TestWithoutATargetEveryDeactivationDismisses
  No Target (a popover shown at a rect): nothing is exempt, wherever the pointer is -- exactly
  as before. With the Target set, the same pointer keeps it up. }
procedure TTyPopoverDismissTest.TestWithoutATargetEveryDeactivationDismisses;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  P.PressAnywhere := True;
  P.Target := nil;
  ShowIt;
  Deactivate;
  AssertFalse('no Target: down at once', P.Showing);
  AssertEquals('its OnHide', 1, FHidden);
  AssertFalse('nothing waiting', P.PressWaiting);
  P.Target := FButton;
  ShowIt;
  Deactivate;
  AssertTrue('with the Target the same press keeps it up', P.Showing);
end;

{ TestCloseOnClickOutsideOffNothingDismisses
  A "must answer" popover: no deactivation takes it down, on the Target or off it, and no
  press is left waiting to take it down later. Switched off while a press waits, the settle
  leaves it up too. }
procedure TTyPopoverDismissTest.TestCloseOnClickOutsideOffNothingDismisses;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  P.CloseOnClickOutside := False;
  ShowIt;
  P.PressOn := FOther;
  Deactivate;
  AssertTrue('a click away leaves it up', P.Showing);
  P.PressOn := FButton;
  Deactivate;
  AssertTrue('so does one on the Target', P.Showing);
  AssertFalse('and nothing waits', P.PressWaiting);
  P.SettleTargetPress;
  P.TargetPressTick;
  P.TargetPressTick;
  AssertTrue('still up', P.Showing);
  AssertEquals('no OnHide', 0, FHidden);

  P.CloseOnClickOutside := True;
  Deactivate;
  AssertTrue('a press waits', P.PressWaiting);
  P.CloseOnClickOutside := False;
  P.SettleTargetPress;
  AssertTrue('switched off meanwhile: it stays', P.Showing);
  AssertEquals('no OnHide', 0, FHidden);
end;

{ TestHideReasonNamesEachWayOfHiding
  Three dismissals in a row, each by a different way, each read inside OnHide and afterwards. }
procedure TTyPopoverDismissTest.TestHideReasonNamesEachWayOfHiding;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FOther;
  Deactivate;
  AssertEquals('hidden', 1, FHidden);
  AssertTrue('click away, inside OnHide', FReasonInOnHide = phrClickOutside);
  AssertTrue('click away, afterwards', P.HideReason = phrClickOutside);

  ShowIt;
  PressEscape;
  AssertEquals('hidden', 2, FHidden);
  AssertTrue('Escape, inside OnHide', FReasonInOnHide = phrEscape);
  AssertTrue('Escape, afterwards', P.HideReason = phrEscape);

  ShowIt;
  P.Hide;
  AssertEquals('hidden', 3, FHidden);
  AssertTrue('Hide, inside OnHide', FReasonInOnHide = phrCode);
  AssertTrue('Hide, afterwards', P.HideReason = phrCode);

  P.Hide;
  AssertEquals('a Hide on a hidden popover is not a dismissal', 3, FHidden);
end;

{ TestHideReasonIsTheOneThatStartedTheFade
  With a fade-out the reason is known as soon as Showing drops, and it is the one OnHide sees
  when the fade ends -- a Hide called meanwhile does not rename a dismissal already under way. }
procedure TTyPopoverDismissTest.TestHideReasonIsTheOneThatStartedTheFade;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(FPop);
  P.Drive := True;
  g := P.BeginShowing(CAnchor, CWork, 96);
  P.ArmShowAnimation(g, 96);
  P.AdvanceAnimation(160);
  P.PressOn := FOther;
  Deactivate;
  AssertFalse('Showing drops at once', P.Showing);
  AssertTrue('fading out', P.Animating);
  AssertEquals('no OnHide yet', 0, FHidden);
  AssertTrue('the reason is already there', P.HideReason = phrClickOutside);
  P.Hide;
  P.AdvanceAnimation(80);
  AssertEquals('OnHide once, at the end', 1, FHidden);
  AssertTrue('the reason that started it', FReasonInOnHide = phrClickOutside);

  // And the other way round: a Hide's fade is not renamed by Escape.
  g := P.BeginShowing(CAnchor, CWork, 96);
  P.ArmShowAnimation(g, 96);
  P.AdvanceAnimation(160);
  P.Hide;
  PressEscape;
  P.AdvanceAnimation(80);
  AssertEquals('the second dismissal', 2, FHidden);
  AssertTrue('hidden by code', FReasonInOnHide = phrCode);
end;

procedure TTyPopoverDismissTest.TestEscapeDismissesOnlyWhenAllowed;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  P.CloseOnEscape := False;
  ShowIt;
  PressEscape;
  AssertTrue('Escape switched off: it stays', P.Showing);
  AssertEquals('no OnHide', 0, FHidden);
  P.CloseOnEscape := True;
  PressEscape;
  AssertFalse('Escape takes it down', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);
  AssertTrue('by Escape', P.HideReason = phrEscape);
end;

{ TestButtonUpSettlesAfterTheClickNotInsideIt
  The wiring that settles a press in a running application: LCL announces every mouse message
  before the control gets it. A move or a button going down settles nothing; a button coming
  up -- any button, whichever control the widgetset names -- does, but only once that message
  has been handled, because the click fires inside it. Held is on throughout, so it is not
  the timer that settles. }
procedure TTyPopoverDismissTest.TestButtonUpSettlesAfterTheClickNotInsideIt;
const
  CUps: array[0..3] of Cardinal = (LM_LBUTTONUP, LM_RBUTTONUP, LM_MBUTTONUP, LM_XBUTTONUP);
  CDowns: array[0..3] of Cardinal = (LM_LBUTTONDOWN, LM_RBUTTONDOWN, LM_MBUTTONDOWN,
    LM_XBUTTONDOWN);
var
  P: TPopAccess;
  i: Integer;
  tag: string;
begin
  P := TPopAccess(FPop);
  P.Held := True;
  P.PressOn := FButton;
  for i := 0 to High(CUps) do
  begin
    tag := Format('button %d: ', [i]);
    FHidden := 0;
    ShowIt;
    Deactivate;
    AnnounceInput(FButton, LM_MOUSEMOVE);
    AnnounceInput(FButton, CDowns[i]);
    Application.ProcessMessages;
    AssertTrue(tag + 'a move and a button down settle nothing', P.Showing);
    AssertTrue(tag + 'still waiting', P.PressWaiting);
    AnnounceInput(FForm, CUps[i]);
    AssertTrue(tag + 'not inside the notification: the click is not delivered yet', P.Showing);
    AssertTrue(tag + 'still waiting', P.PressWaiting);
    Application.ProcessMessages;
    AssertFalse(tag + 'settled once the message is done', P.Showing);
    AssertEquals(tag + 'one OnHide', 1, FHidden);
    AssertTrue(tag + 'a click away', P.HideReason = phrClickOutside);
    AssertFalse(tag + 'nothing waiting', P.PressWaiting);
  end;
end;

{ TestButtonUpThenTheToggleHidesOnce
  The whole toggle in the order a running application sees it: deactivation, the button-up
  announcement, the Target's OnClick, then the queue. One OnHide, by the handler. }
procedure TTyPopoverDismissTest.TestButtonUpThenTheToggleHidesOnce;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  P.Held := True;
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  AnnounceInput(FButton, LM_LBUTTONUP);
  ToggleClick(FButton);
  Application.ProcessMessages;
  AssertFalse('closed', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);
  AssertTrue('by the handler', P.HideReason = phrCode);
  // The popover no longer listens: a later button-up is nobody's business.
  ShowIt;
  AnnounceInput(FButton, LM_LBUTTONUP);
  Application.ProcessMessages;
  AssertTrue('a click that deactivated nothing settles nothing', P.Showing);
end;

{ TestTicksSettleOnceTheButtonsStayUp
  The safety net for a press whose button-up never reaches LCL: the popover polls the buttons.
  Nothing settles while one is down, nor on the first tick that sees them up (its click may
  not be delivered yet); a button seen down again starts that over. }
procedure TTyPopoverDismissTest.TestTicksSettleOnceTheButtonsStayUp;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  // An earlier press, answered after one tick had seen the buttons up, leaves nothing over.
  Deactivate;
  P.TargetPressTick;
  ShowIt;
  Deactivate;
  P.TargetPressTick;
  AssertTrue('a new press waits its own two ticks', P.Showing);
  ShowIt;

  P.Held := True;
  Deactivate;
  P.TargetPressTick;
  P.TargetPressTick;
  P.TargetPressTick;
  AssertTrue('held: nothing settles', P.Showing);
  P.Held := False;
  P.TargetPressTick;
  AssertTrue('up for one tick: not yet', P.Showing);
  P.Held := True;
  P.TargetPressTick;
  P.Held := False;
  P.TargetPressTick;
  AssertTrue('down again in between: the wait starts over', P.Showing);
  P.TargetPressTick;
  AssertFalse('up for two ticks: settled', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);
  AssertTrue('a click away', P.HideReason = phrClickOutside);
  AssertFalse('nothing waiting', P.PressWaiting);
end;

{ TestTheTimerRunsWhileAPressWaits
  The polling is really running: with no button-up announced and the buttons up, a waiting
  press is settled by the popover's own timer. With a button held it waits however long. }
procedure TTyPopoverDismissTest.TestTheTimerRunsWhileAPressWaits;
var
  P: TPopAccess;
  t0: QWord;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  P.Held := True;
  Deactivate;
  Pump(250);
  AssertTrue('held: the timer settles nothing', P.Showing);
  P.Held := False;
  t0 := GetTickCount64;
  while P.PressWaiting and (GetTickCount64 - t0 < 3000) do
    Pump(20);
  AssertFalse('the timer settled it', P.PressWaiting);
  AssertFalse('as a click away', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);

  // And the next press gets the timer too: settling the first one stopped it.
  ShowIt;
  Deactivate;
  t0 := GetTickCount64;
  while P.PressWaiting and (GetTickCount64 - t0 < 3000) do
    Pump(20);
  AssertFalse('the timer settled the second press', P.PressWaiting);
  AssertEquals('a second OnHide', 2, FHidden);
end;

{ TestShowDuringTheFadeOutTakesTheActivationBack
  A quick second click on a toggle: the first click's Hide is still fading out when the
  second one calls Show. The popup turns round where it is -- and since the press on Target
  took the activation from its window before the fade began, the Show gives it back. Without
  that the popover would be up, inactive, and out of reach of any click away.
  This is ShowAt itself, with the work area and PPI it uses, so the turn-round is the same
  place and no window is ever put up; a Hide that finished (no fade) would be a fresh show
  instead, which the Visible check rules out. }
procedure TTyPopoverDismissTest.TestShowDuringTheFadeOutTakesTheActivationBack;
var
  P: TPopAccess;
  g: TTyPopoverGeometry;
  ppi: Integer;
begin
  FCtl.LoadThemeCss(ThemeCss(TyPopoverArrowSize, TyPopoverOffset, TyPopoverTitleGap, CBody,
    CAnimRoot));
  P := TPopAccess(FPop);
  P.Drive := True;
  ppi := Screen.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  g := P.BeginShowing(CAnchor, TyPopupWorkArea(CAnchor), ppi);
  P.ArmShowAnimation(g, ppi);
  P.AdvanceAnimation(160);
  P.PressOn := FButton;
  Deactivate;
  P.Hide;
  AssertTrue('fading out', P.Animating);
  AssertFalse('down for now', P.Showing);
  AssertEquals('a Hide activates nothing', 0, P.Activations);
  P.ShowAt(CAnchor);
  AssertTrue('turned round', P.Showing);
  AssertEquals('it never went away: no OnHide', 0, FHidden);
  AssertFalse('nor was a window put up', P.Win.Visible);
  AssertEquals('and the Show gave its window the activation back', 1, P.Activations);
end;

{ TestFreeingWithAPressWaitingLeavesNothingBehind
  Freed while a press waits: no OnHide, the content goes home, and neither the input handler,
  the queued settle nor the timer reaches the freed popover -- its memory is poisoned, so one
  that did would fault. }
procedure TTyPopoverDismissTest.TestFreeingWithAPressWaitingLeavesNothingBehind;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  P.Held := True;   // the timer settles nothing before the Free
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  Deactivate;   // the window came back and left again while the press waited
  AnnounceInput(FButton, LM_LBUTTONUP);   // a settle is queued
  AssertTrue('waiting', P.PressWaiting);
  BeginPoison;
  try
    FPop.Free;
    FPop := nil;
    AnnounceInput(FButton, LM_LBUTTONUP);
    Pump(150);
  finally
    EndPoison;
  end;
  AssertEquals('destroying is not a dismissal: no OnHide', 0, FHidden);
  AssertSame('the content is home', FForm, FPanel.Parent);
end;

procedure TTyPopoverDismissTest.TestTargetFreedMidPressStillSettles;
var
  P: TPopAccess;
begin
  P := TPopAccess(FPop);
  ShowIt;
  P.PressOn := FButton;
  Deactivate;
  FreeAndNil(FButton);
  AssertNull('the Target reference is dropped', P.Target);
  AssertTrue('still up', P.Showing);
  P.SettleTargetPress;
  AssertFalse('settled as a click away', P.Showing);
  AssertEquals('one OnHide', 1, FHidden);
end;

{ TestPointerIsOnAControlByItsScreenRect
  The popover's own answer to "is the pointer pressed on this control": the pointer is inside
  the control's screen rect, the control is visible, and the pointer is not on the popup's own
  window. The host has no handle, so its client origin is (0,0) and the child's screen rect is
  its bounds; the rects are laid around wherever the real pointer happens to be. }
procedure TTyPopoverDismissTest.TestPointerIsOnAControlByItsScreenRect;
var
  D: TPopDefaults;
  host, btn: TWinControl;
  loose: TGraphicControl;
  pos: TPoint;
begin
  host := TWinControl.Create(nil);
  D := TPopDefaults.Create(nil);
  try
    btn := TWinControl.Create(host);
    btn.Parent := host;
    D.Controller := FCtl;
    D.Target := btn;
    pos := Mouse.CursorPos;
    btn.SetBounds(pos.X - 4000, pos.Y - 4000, 8000, 8000);
    AssertTrue('the pointer is inside its rect', D.PointerPressedOn(btn));
    btn.SetBounds(pos.X + 9000, pos.Y - 4000, 8000, 8000);
    AssertFalse('the pointer is beside it', D.PointerPressedOn(btn));
    btn.SetBounds(pos.X - 4000, pos.Y - 4000, 8000, 8000);
    btn.Visible := False;
    AssertFalse('a hidden control is not under the pointer', D.PointerPressedOn(btn));
    btn.Visible := True;
    AssertTrue('visible again', D.PointerPressedOn(btn));
    // A flyout lies over its target: a pointer on the popup itself is not on the target.
    D.BeginShowing(CAnchor, CWork, 96);
    D.Win.SetBounds(pos.X - 4000, pos.Y - 4000, 8000, 8000);
    AssertFalse('the pointer is on the popup window', D.PointerPressedOn(btn));
    D.Win.SetBounds(pos.X + 9000, pos.Y - 4000, 100, 100);
    AssertTrue('the popup is elsewhere', D.PointerPressedOn(btn));
    AssertFalse('no control, no press', D.PointerPressedOn(nil));
    // A graphic control that is on no parent is nowhere on screen: no press, and no raise.
    loose := TGraphicControl.Create(nil);
    try
      loose.SetBounds(pos.X - 4000, pos.Y - 4000, 8000, 8000);
      AssertFalse('a control with no parent', D.PointerPressedOn(loose));
      loose.Parent := host;
      AssertTrue('the same control once it is on the host', D.PointerPressedOn(loose));
    finally
      loose.Free;
    end;
  finally
    D.Free;
    host.Free;
  end;
end;

initialization
  RegisterTest(TTyPopoverRulesTest);
  RegisterTest(TTyPopoverComponentTest);
  RegisterTest(TTyPopoverDismissTest);
end.
