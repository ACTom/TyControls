unit test.form;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, Forms, Menus, StdCtrls, LCLType, LMessages,
  BGRABitmap, BGRABitmapTypes,
  fpcunit, testregistry,
  tyControls.Types, tyControls.Painter, tyControls.Controller, tyControls.Form,
  tyControls.Base, tyControls.Menu, tyControls.ThemeRegistry, tyControls.BuiltinThemes,
  { ac2363: the control half of the same per-monitor DPI report -- see
    TControlDpiRoundTripTest. StdCtrls is here for the plain LCL TButton that rides in the
    same form as the control group. }
  tyControls.Button, tyControls.CheckBox, tyControls.TyLabel, tyControls.ToggleSwitch,
  tyControls.ButtonGroup, tyControls.Edit, tyControls.Panel,
  tyControls.WindowEffects,   // TyLastWindowEffect/TyWindowEffectApplies apply-pipe seam
  tyControls.PlatformWS, test.devicescale.support;

type
  TFormHelpersTest = class(TTestCase)
  published
    procedure TestCenterIsNone;
    procedure TestLeftEdge;
    procedure TestRightEdge;
    procedure TestTopEdge;
    procedure TestBottomEdge;
    procedure TestTopLeftCorner;
    procedure TestTopRightCorner;
    procedure TestBottomLeftCorner;
    procedure TestBottomRightCorner;
    procedure TestZeroZoneIsNone;
    procedure TestMaximizedBoundsEqualsWorkArea;
  end;

  { Pure resize gating: TyResizeHitFor returns bhNone for every point when not
    AResizable, and is identical to TyHitTestBorder when AResizable. }
  TResizeHitForTest = class(TTestCase)
  published
    procedure TestNotResizableEdgeIsNone;
    procedure TestNotResizableCornerIsNone;
    procedure TestNotResizableInteriorIsNone;
    procedure TestResizableMatchesHitTestLeftEdge;
    procedure TestResizableMatchesHitTestRightEdge;
    procedure TestResizableMatchesHitTestTopEdge;
    procedure TestResizableMatchesHitTestBottomEdge;
    procedure TestResizableMatchesHitTestTopLeftCorner;
    procedure TestResizableMatchesHitTestBottomRightCorner;
    procedure TestResizableMatchesHitTestInterior;
  end;

  { Pure Linux resize-gutter math: TyResizeGutterRect insets AClient by AZone on each
    side only when (ANeedsGutter and AResizable and not AMaximized); else unchanged.
    ANeedsGutter is True only where the widgetset does not keep the resize zone itself. }
  TResizeGutterTest = class(TTestCase)
  published
    procedure TestInsetsWhenAllConditionsMet;
    procedure TestUnchangedWhenNotResizable;
    procedure TestUnchangedWhenMaximized;
    procedure TestUnchangedWhenNoGutter;
    procedure TestTinyClientClampsNonNegativeExtent;
  end;

  { #304: the resize zone a GTK / Qt form's widgetset keeps along the window edges -- a ring
    outside the client on GTK2, the window's outer zone over the children on GTK3 and Qt. The pure parts
    (how wide, what each way of keeping it means for the form, which edges a hit names, where an
    edge drag leaves the window, what the Qt zone does with each pointer event) and the chrome
    engine's half (TTyChromeEngine.EdgeMouse, and the client no longer resizing), the engine
    driven through the test platform as a widgetset without a resize of its own. }
  TResizeEdgesTest = class(TTestCase)
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestZoneWhileResizable;
    procedure TestNoZoneWhenNotResizable;
    procedure TestNoZoneWhenMaximized;
    procedure TestNoZoneWhenRolledUp;
    procedure TestNoZoneInFullScreen;
    procedure TestHitEdgesSidesAndCorners;
    procedure TestEdgeDragMovesOnlyTheGrabbedEdges;
    procedure TestEdgeDragStopsTheDraggedEdgeAtTheMinimum;
    procedure TestEdgeHitIsAgainstTheWholeWindow;
    procedure TestZonePressDragReleaseResizes;
    procedure TestZoneIsDeadWhileMaximized;
    procedure TestClientEdgeDoesNotResizeWhenTheWidgetsetKeepsTheEdges;
    procedure TestEffectOutsideClientInsetsTheClient;
    procedure TestEffectOverClientLeavesTheClientWhole;
    procedure TestEffectNoneIsTheGutter;
    procedure TestZoneTakesHoverAndAPressThatStartsInIt;
    procedure TestZoneLeavesADragFromAChild;
    procedure TestZoneCarriesItsOwnResize;
    procedure TestAModalFormResizesItselfFromItsEdges;
    procedure TestTheWindowManagerIsToldTheFramesMinimum;
  end;

  { Pure Windows NC hit-test mapper (TyNcHitTest): window-relative point -> HT* code.
    Edge zones (within AZone of an edge) -> HTLEFT..HTBOTTOMRIGHT; the caption band
    (y < ACaptionH, not on an edge) -> HTCAPTION; interior -> HTCLIENT; and when not
    resizable, NO edge codes ever (HTCAPTION/HTCLIENT only). Coords are device px
    (PPI-independent). Compiled + tested on every platform (the mapper is pure). }
  TNcHitTestTest = class(TTestCase)
  published
    procedure TestLeftEdgeIsHtLeft;
    procedure TestRightEdgeIsHtRight;
    procedure TestTopEdgeIsHtTop;
    procedure TestBottomEdgeIsHtBottom;
    procedure TestTopLeftCornerIsHtTopLeft;
    procedure TestTopRightCornerIsHtTopRight;
    procedure TestBottomLeftCornerIsHtBottomLeft;
    procedure TestBottomRightCornerIsHtBottomRight;
    procedure TestCaptionBandIsHtCaption;
    procedure TestInteriorIsHtClient;
    procedure TestBelowCaptionIsHtClient;
    procedure TestTopEdgeWinsOverCaption;
    procedure TestNotResizableEdgeIsHtClient;
    procedure TestNotResizableCornerIsHtClient;
    procedure TestNotResizableCaptionStillHtCaption;
    procedure TestNotResizableInteriorIsHtClient;
    procedure TestZeroCaptionNeverCaption;
  end;

  { Pure NC hit-test composition (TyResolveNcHit): DefWindowProc's answer + the mapper.
    The OS keeps the sizing frame it still owns (HTLEFT..HTBOTTOMRIGHT); everything else it
    reports is remapped by TyNcHitTest — including the phantom caption / sysmenu / min / max /
    close band it infers from the WS_CAPTION the window only carries to get Aero Snap. A
    maximized (or fixed) window keeps no frame codes at all and hit-tests caption/client only. }
  TNcHitResolveTest = class(TTestCase)
  published
    procedure TestKeepsOsSizingFrame;
    procedure TestKeepsOsCorner;
    procedure TestPhantomCloseBecomesCaption;
    procedure TestPhantomMinButtonBelowCaptionBecomesClient;
    procedure TestPhantomCaptionBelowBandBecomesClient;
    procedure TestClientTopStripBecomesTopResize;
    procedure TestMaximizedDropsOsEdgeCode;
    procedure TestMaximizedTopBandStaysCaption;
    procedure TestNotResizableDropsOsEdgeCode;
  end;

  { Where a maximized window lands when a title-bar drag tears it loose (TyRestoreDragBounds):
    the saved SIZE, positioned so the pointer keeps its proportional grip along the title bar. }
  TRestoreDragBoundsTest = class(TTestCase)
  published
    procedure TestKeepsNormalSize;
    procedure TestCentreGripStaysCentred;
    procedure TestLeftGripStaysNearLeftEdge;
    procedure TestRightGripStaysNearRightEdge;
    procedure TestTopMatchesMaximizedTop;
    procedure TestDegenerateSavedRectFallsBackToHalf;
    procedure TestCursorOutsideClampsInside;
  end;

  { Pure mapping from a border-resize hit zone to the native resize cursor.
    bhNone -> crDefault; left/right -> crSizeWE; top/bottom -> crSizeNS;
    topLeft/bottomRight -> crSizeNWSE; topRight/bottomLeft -> crSizeNESW. }
  TResizeCursorTest = class(TTestCase)
  published
    procedure TestNoneIsDefault;
    procedure TestLeftIsSizeWE;
    procedure TestRightIsSizeWE;
    procedure TestTopIsSizeNS;
    procedure TestBottomIsSizeNS;
    procedure TestTopLeftIsSizeNWSE;
    procedure TestBottomRightIsSizeNWSE;
    procedure TestTopRightIsSizeNESW;
    procedure TestBottomLeftIsSizeNESW;
  end;

  TCaptionButtonTest = class(TTestCase)
  published
    procedure TestCloseVariantAndGlyph;
    procedure TestMinVariantAndGlyph;
    procedure TestMaxVariantAndGlyph;
    procedure TestRestoreVariantAndGlyph;
    procedure TestTypeKey;
  end;

  TTitleBarTest = class(TTestCase)
  published
    procedure TestTypeKey;
    procedure TestCaptionProperty;
    procedure TestDefaultAlignIsTop;
    procedure TestHasThreeButtons;
    procedure TestButtonKinds;
    procedure TestButtonsRightAlignedAfterResize;
    procedure TestRightInsetHonorsHiddenButtons;
    procedure TestAdjustClientRectLeavesMiddleStrip;
    procedure TestLayoutPacksRemainingVisibleButton;
    procedure TestButtonWidthFollowsThemeMetric;
    procedure TestExplicitButtonWidthOverridesMetric;
    procedure TestClassicCaptionButtonsGapped;
    procedure TestDefaultCaptionButtonsFlush;
    procedure TestCloseButtonSyncsCloseVariant;
  end;

  TCaptionButtonPaintTest = class(TTestCase)
  published
    procedure TestPaintSmoke;
  end;

  TTitleBarPaintTest = class(TTestCase)
  published
    procedure TestPaintSmoke;
  end;

  { #50. Which gap the caption takes when the host's own children split the bar. It took the
    WIDEST, so a left-justified caption with a strip glued right after it (the ribbon example's
    quick access toolbar) jumped over the strip as soon as the window was widened enough for the
    gap on the far side to win. }
  TTitleBarCaptionGapTest = class(TTestCase)
  private
    function NewGapBar(out AForm: TForm; AW: Integer; const ACaption: string): TTyTitleBar;
    procedure Kid(ABar: TTyTitleBar; AL, AW: Integer);
  published
    procedure TestALeftCaptionKeepsTheGapBeforeAStripGluedAfterIt;
    procedure TestARightCaptionTakesTheLastGapThatHoldsIt;
    procedure TestAMirroredLeftCaptionStartsFromTheRight;
    procedure TestACaptionThatFitsNowhereTakesTheWidestGap;
    procedure TestThePaintPutsTheCaptionWhereTheSpanSays;
    procedure TestACentredCaptionCentresOnTheWholeBar;
    procedure TestACentredCaptionWithNoChildrenCentresOnTheWholeBar;
    procedure TestACentredCaptionThatWouldTouchAChildCentresInTheWidestGap;
    procedure TestAChildAcrossTheMiddleSendsACentredCaptionToTheWidestGap;
  end;

  { ===== a6256: the cross-monitor DPI contract for the title bar ==============
    Forum report (Antek, PerMonitorV2 manifest, real hardware): dragging a window
    from a 100% monitor to a 250% one made TyTitleBar "far too tall", and dragging
    back left the layout "broken FOREVER".

    Root cause: TTyChromeEngine.HandleChangeBounds used to do

      FTitleBar.Height := TyRescaleChromeMetric(FTitleBar.Height, FInstalled, ACur)

    -- it multiplied the CURRENT height. That composes with LCL's own DPI pass
    (TControl.DoAutoAdjustLayout scales the same alTop child), so one crossing
    scaled twice; and `X := round(X*a)` is not invertible, so it never came back.

    These tests pin the cure: the height is DERIVED from PPI-independent inputs,
    which makes it (a) idempotent -- applying it twice at the same PPI cannot grow
    it -- and (b) exactly reversible across a 96 -> 240 -> 96 round trip. They are
    written against the accumulating helper too, so that if anyone re-introduces
    the multiply-the-running-value shape the difference is visible in one file. }
  TTitleBarDpiTest = class(TTestCase)
  published
    procedure TestDeviceHeightScalesWithPPI;
    procedure TestDeviceHeightIsIdempotent;
    procedure TestDeviceHeightRoundTripsExactly;
    procedure TestPinnedTitleHeightRoundTripsExactly;
    procedure TestAccumulatingRescaleSquares;
    procedure TestExplicitButtonWidthRoundTripsExactly;
    procedure TestLclScalingAfterTheEngineDoesNotDoubleTheBar;
  end;

  { ===== ac2363: the CONTROL half of the same per-monitor DPI report ==========
    a6256 fixed the chrome (the title bar was multiplying an already-scaled height).
    The controls had the same shape one layer down, and it is what the tester meant
    by "layout broken FOREVER": a control that writes a DEVICE-px Constraints floor
    recomputed that floor from the new Font.PixelsPerInch (LCL's ScaleFontsPPI runs
    first, control.inc:4224, and the font change reaches Invalidate) WHILE LCL was
    independently scaling the very same Constraints (control.inc:3232). One crossing,
    two applications.

    Measured on this harness before the fix, 96 -> 240 -> 96:

      TButton  (plain LCL)  26 ->  65 ->  26   exact       <- the control group
      TTyEdit               26 ->  65 ->  26   exact
      TTyButton             29 -> 175 ->  70   *** stuck ***
      TTyLabel              26 -> 100 ->  40   *** stuck ***
      TTyCheckBox           26 -> 150 ->  60   *** stuck ***
      TTyToggleSwitch      120 -> 488 -> 195 -> 219 (w)     *** and COMPOUNDING ***

    The plain LCL button and TTyEdit are IN THE SAME FORM on purpose: they are the
    control group that makes "this is ours, not LCL's" answerable in one run, and
    TTyToggleSwitch is the reason the trip count is three -- its width kept climbing
    on trips a single there-and-back never reached.

    These run headless. The plan for this work said verification could not be
    (citing memory/headless-tests-never-run-lcl-align), and that is true of the
    ALIGN engine but not of this: AutoAdjustLayout is a direct recursion over
    Controls[], it never asks the align engine for anything, and the whole defect
    reproduces without a handle. Confirmed identical with a shown window. }
  TControlDpiRoundTripTest = class(TTestCase)
  private
    { False = leave the LCL default ParentFont = True; see Build and
      TestRoundTripsWithTheLclDefaultParentFontToo. }
    FPinOwnFont: Boolean;
    { >= 0: shrink every control to its own floor plus this many logical px, which is what
      makes most of these tests edge probes. < 0: leave the designed bounds alone. }
    FTighten: Integer;
    FForm: TTyForm;
    FCtl: TTyStyleController;
    FCtls: array of TControl;
    FNames: array of string;
    FStart: array of TRect;
    procedure Track(const AName: string; ACtl: TControl);
    procedure Build(APPI: Integer = 96);
    procedure SitOnFloor(ASlackPx: Integer);
    procedure Cross(APPI: Integer);
    procedure SnapStart;
    function BoundsOf(AIndex: Integer): TRect;
    procedure AssertThreeTripsAreExact;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestPlainLclControlRoundTripsExactly;
    procedure TestEveryControlRoundTripsExactlyOverThreeTrips;
    procedure TestRoundTripsWithTheLclDefaultParentFontToo;
    procedure TestFloorScalesWithPPI;
    procedure TestSingleCrossingDoesNotSquareTheFactor;
    procedure TestCrossingIsIdempotentAtOnePPI;
    procedure TestFloorAfterCrossingEqualsFloorBornAtThatPPI;
  end;

  TRescaleMetricTest = class(TTestCase)
  published
    procedure TestScaleUp;
    procedure TestScaleDown;
    procedure TestIdentity;
    procedure TestRoundsHalfUp;
  end;

  TCaptionButtonHoverGlyphTest = class(TTestCase)
  published
    procedure TestGlyphRenderedByDefault;
    procedure TestNoGlyphWhenHoverOnlyAndNotHovered;
    procedure TestGlyphRenderedWhenHoverOnlyAndHovered;
  end;

  TTyFormTest = class(TTestCase)
  published
    procedure TestBorderlessFromBirth;
    procedure TestStartsWithNoTitleBar;
    procedure TestCreatingTitleBarAutoAssigns;
    procedure TestFreeingTitleBarNilsProperty;
    procedure TestApplyChromeThemeSetsColorFromToken;
    procedure TestApplyChromeThemePropagatesController;
    procedure TestControllerPropertyThemesAndPropagates;
    procedure TestFreeingControllerNilsProperty;
    procedure TestTitleBarDragArmsViaEngine;
    procedure TestTitleBarTopZoneDoesNotArmDrag;
    procedure TestTheResizeZoneFollowsTheFormsPPI;
    procedure TestDblClickMaximizeToggles;
    procedure TestResizableDefaultsTrue;
    procedure TestResizableRoundTrips;
    procedure TestResizableEdgePressStartsResize;
    procedure TestNonResizableEdgePressDoesNotStartResize;
    procedure TestNonResizableDisablesMaxButton;
    procedure TestNonResizableGatesMaximize;
    { The maximize gestures follow the button: no button, no double-click maximize. }
    procedure TestHiddenMaxButtonGatesTheDoubleClick;
    procedure TestBorderIconsWithoutMaximizeGateTheDoubleClick;
    procedure TestHiddenMaxButtonStillRestoresAMaximizedWindow;
    procedure TestCanMaximizeIsTheButtonsPresence;
  end;

  { Bugs #2 + #3 — the maximized window's chrome.
      #2 the window manager can maximize the window itself (Aero Snap to the top edge, Win+Up,
         the taskbar menu). The widgetset reports it through Resizing(), and the chrome must
         adopt that state or the window is "maximized but not restorable".
      #3 a maximized window must still be draggable: the drag tears it loose (restores it under
         the pointer) and continues, which is what every native title bar does. }
  TMaximizedChromeTest = class(TTestCase)
  private
    FShows: Integer;
    procedure CountShow(Sender: TObject);
  published
    procedure TestMaximizedPressArmsDrag;
    procedure TestMaximizedDragRestoresUnderPointer;
    procedure TestMaximizedClickBelowThresholdKeepsMaximized;
    procedure TestTheDragThresholdIsLogicalPx;
    procedure TestNativeMaximizeAdoptedByChrome;
    procedure TestNativeRestoreClearsMaximized;
    procedure TestMinimizeKeepsMaximizedState;
    procedure TestEngineMaximizeSurvivesRestoredReport;
    procedure TestNativeMaximizeRestoresThroughWindowState;
    procedure TestDesigningIgnoresWindowStateReport;
    { A designer-set WindowState = wsMaximized: adopted by the engine on first show. }
    procedure TestStreamedMaximizedStateIsAdoptedOnFirstShow;
    procedure TestAdoptionPrecedesInheritedDoShow;
    procedure TestAdoptedMaximizeRestoresToTheDesignedBounds;
    procedure TestNormalWindowStateShowsAsDesigned;
    procedure TestDesignSurfaceKeepsTheStreamedWindowState;
    procedure TestFixedWindowIsNotMaximizedByItsWindowState;
    procedure TestReshowingAMaximizedFormKeepsItsRestoreRect;
  end;

  { FIX #1: the photo backdrop must (re)build on theme-apply WITHOUT a paint cycle.
    Loads the green image-bg theme, gives the form a client size, calls RebuildBackdrop
    directly (no WM_PAINT), and asserts FSharpBackdrop exists at the client size. Also
    checks that a non-image theme leaves no stale backdrop. This is the core of FIX #1:
    a WS_CLIPCHILDREN form tiled by children never gets a WM_PAINT, so the old in-Paint-
    only snapshot left the photo missing until a min/restore. }
  TTyFormBackdropTest = class(TTestCase)
  private
    function GreenThemePath: string;
    { A 320 x 240 form under the green image theme, its backdrops built while the platform
      answers AScale for the form (as Cocoa on a Retina screen; 1 = no seam). The caller frees
      the form, then the controller. }
    function ImageForm(AScale: Integer; out ACtl: TTyStyleController): TForm;
    { AClass on an image-theme form, painted at AScale with the backdrop built at that scale,
      as the form's own paint builds it before its children's. }
    function PaintOnImageForm(AClass: TControlClass; AScale: Integer): TBGRABitmap;
    procedure CheckImageThemeControl(const AName: string; AClass: TControlClass);
  published
    procedure TestRebuildBackdropBuildsWithoutPaint;
    procedure TestRebuildBackdropMatchesClientSize;
    procedure TestNonImageThemeHasNoBackdrop;
    { #83: the backdrops hold device pixels -- controls sample them at S times their layout
      offset -- and the blur is S times as wide, so the frost is the same in layout pixels. }
    procedure TestBackdropAtScaleTwoIsRasterSized;
    procedure TestBackdropFollowsScaleChange;
    procedure TestBackdropsAtScaleTwoAreTheScaleOnePictures;
    { The whole path: a transparent panel shows the sharp photo, an edit the frosted one. }
    procedure TestImageThemePanelAtScaleTwo;
    procedure TestImageThemeGlassEditAtScaleTwo;
  end;

  { Verifies Task 6: TTyForm.MenuBar association + the non-mac shortcut dispatch
    path. On a non-DARWIN target the menu bar OWNS shortcut dispatch — the form's
    IsShortcut override forwards the key message to FMenuBar.Menu.IsShortCut, which
    matches it against the menu's items and fires the matching item's OnClick.

    NOTE (verified Win32 deviation): TMenu.IsShortcut derives the modifier set via
    KeyDataToShiftState -> MsgKeyDataToShiftState, which on Win32 reads Ctrl/Shift/
    Meta from the LIVE keyboard (GetKeyState) and ONLY reads ssAlt from KeyData
    (MK_ALT). A headless test cannot force Ctrl through KeyData, so this test uses an
    Alt-modified shortcut (deterministic via KeyData) to exercise the SAME dispatch
    path the plan's Ctrl+S sketch intends. FFired is set by the item's OnClick. }
  TTyMenuFormTest = class(TTestCase)
  private
    FFired: Boolean;
    procedure ItemClick(Sender: TObject);
  published
    procedure TestPrimaryMenuBarDispatchesShortcut;
    procedure TestMenuBarAssociationAndFreeNotification;
    procedure TestNoMenuBarLeavesShortcutToInherited;
    {$IFDEF LCLCocoa}
    procedure TestCocoaMainMenuAssignedAfterMenuBar;
    procedure TestCocoaMainMenuReplacedWhileMenuBarAssociated;
    procedure TestCocoaEmptyMenuBarKeepsExplicitFormMenu;
    {$ENDIF}
    procedure TestTheWindowNeverCarriesANativeMenu;
    procedure TestAFormWithAMenuComesUpItsDesignedSize;
    procedure TestTheDesignerDoesNotMakeANewMainMenuTheFormMenu;
  end;

  { Pure caption-button resolution: close<=biSystemMenu, min<=biMinimize,
    max<=(biMaximize and Resizable). }
  TCaptionButtonsTest = class(TTestCase)
  published
    procedure TestAllIconsResizable;
    procedure TestMaximizeNeedsResizable;
    procedure TestEmptyIconsNoButtons;
    procedure TestCloseOnly;
    procedure TestMinCloseNoMaxIcon;
  end;

  { A standalone TitleBar (no owning form): the three Show* switches toggle the
    matching caption button Visible. }
  TTitleBarSwitchesTest = class(TTestCase)
  published
    procedure TestDefaultsAllVisible;
    procedure TestHideMinimize;
    procedure TestHideMaximize;
    procedure TestHideClose;
  end;

  { The WINDOW of a TTyForm is always borderless (inherited BorderStyle bsNone). #486: the
    BorderStyle asked for is kept and read back -- it decides what the chrome offers, see
    test.form.captionstyle -- instead of being coerced back to bsNone. }
  TFormBorderStyleTest = class(TTestCase)
  published
    procedure TestDefaultIsNone;
    procedure TestAssignSizeableKeepsTheWindowBorderless;
  end;

  { An associated form drives its bar's buttons from BorderIcons + Resizable.
    Design-mode is used so SetTitleBar does not arm the runtime chrome engine. }
  TFormDrivesBarTest = class(TTestCase)
  private
    function MakeFormWithBar: TTyForm;
  published
    procedure TestBorderIconsHideMinimize;
    procedure TestCloseOnly;
    procedure TestResizableFalseHidesMaximize;
    procedure TestEmptyBorderIconsHidesAllRuntime;
    { The bar's own switches survive the form's sync: a designer-set ShowMaximize=False is
      streamed into the bar BEFORE Loaded re-syncs from BorderIcons, and used to be overwritten. }
    procedure TestBarSwitchSurvivesTheFormsSync;
    procedure TestBorderIconsStillGateAnExplicitlyShownButton;
    procedure TestSwitchReadsTheUsersValueNotTheEffectiveVisibility;
    { #105: the designer draws a control whose Visible is False unless it opts out, so a hidden
      caption button stayed on screen at its old place, over the one that moved into its slot. }
    procedure TestADesignerDoesNotDrawASwitchedOffButton;
    procedure TestADesignerDoesNotDrawAButtonTheWindowDoesNotOffer;
  end;

  { A title bar belonging to another form cannot be associated. }
  TTitleBarGuardTest = class(TTestCase)
  published
    procedure TestForeignBarRaises;
    procedure TestOwnBarSucceeds;
  end;

  { Window-shade (roll-up): CaptionAction routes caption double-click; ToggleRollUp collapses
    the form to its title bar height and restores it. }
  TRollUpTest = class(TTestCase)
  published
    procedure TestDefaultCaptionActionIsMaximize;
    procedure TestRollUpCollapsesToTitleBar;
    procedure TestRollUpRestoresFullHeight;
    procedure TestDblClickRollsUpWhenModeSet;
    procedure TestNoOpWithoutTitleBar;
  end;

  { TTyForm.StyleOverride (runtime per-window chrome override) + the window-effects apply pipe.
    Two seams under pin:
    - CurrentStyle / ResolveChromeStyle: the override merges OVER the resolved TyForm style via
      the ONE shared parser+merge (TTyStyleModel.ResolveOverride + TyMergeStyleSet), leaving
      unmentioned theme properties intact and re-binding var(--x) on a theme switch.
    - TyApplyWindowEffects' TyLastWindowEffect seam: window-shadow / border-radius — from the
      THEME and from a runtime StyleOverride assignment — reach the platform apply layer, at
      first apply, on a live flip, and across an engine maximize/restore. This is the headless
      guard for forum bug #14 ("window-shadow: false is ignored"): before the fix the value
      died between resolve and DWM; the resolve-level tests alone stayed green. }
  TFormStyleOverrideTest = class(TTestCase)
  published
    procedure TestOverrideWinsOverThemeAndKeepsUnmentioned;
    procedure TestThemeShadowOffReachesApplyPipe;
    procedure TestOverrideFlipsShadowLiveThroughApplyPipe;
    procedure TestOverrideRadiusZeroReachesApplyPipe;
    procedure TestOverrideWithoutControllerStillFlipsShadow;
    procedure TestOverrideSurvivesMaximizeRestore;
    procedure TestOverrideVarRebindsOnThemeSwitch;
  end;

implementation

const
  { ac2363: logical px of headroom TControlDpiRoundTripTest leaves above each control's own
    floor. Small enough that a DOUBLE-scaled floor (~6.25x at 240, against a box of 2.5x)
    still overflows the box -- that is what makes the class an edge probe, and a mutant
    proved it necessary. Large enough to absorb the measurement's own non-linearity in PPI.
    See TControlDpiRoundTripTest.Build. }
  TySlack = 4;

type
  { ac2363: ParentFont is PROTECTED on TControl (published only from TWinControl down), and
    TControlDpiRoundTripTest holds its controls as plain TControl so that a plain LCL
    TButton can ride in the same array as the control group. A descendant declared here
    reaches the protected member. }
  TParentFontAccess = class(TControl);

  TCaptionButtonAccess = class(TTyCaptionButton)
  public
    procedure SmokeRender(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure SetHover(AValue: Boolean);
  end;

  TTitleBarAccess = class(TTyTitleBar)
  public
    procedure SmokeRender(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { Expose protected mouse entry points for headless injection. }
    procedure InjectMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure InjectDblClick;
    procedure CallAdjustClientRect(var ARect: TRect);
    procedure CallLayoutButtons;
  end;

  TTyFormAccess = class(TTyForm)
  public
    function TB: TTyCustomTitleBar;
    function MakeTitleBar: TTyTitleBar;
    function EngineDragging: Boolean;
    function EngineMaximized: Boolean;
    function EngineResizing: Boolean;
    procedure SetEngineMaximized(AValue: Boolean);
    { The chrome engine itself, so a test can drive the cursor-parameterised drag entry points
      (TitleBarDragBegin/Update) with synthetic screen points — Mouse.CursorPos, which the LCL
      mouse handlers feed them, is whatever the real pointer happens to be doing. }
    function Engine: TTyChromeEngine;
    { Replay what the widgetset reports after an OS-driven size change (LM_SIZE ->
      TScrollingWinControl.WMSize -> Resizing), which is how Aero Snap reaches the chrome. }
    procedure InjectResizing(AState: TWindowState);
    { Run the form's own first-show entry (the protected DoShow) headlessly. Every step in it
      that needs a handle is guarded, so this exercises exactly the path CMShowingChanged
      takes before the widgetset reads WindowState. }
    procedure InjectDoShow;
    { Drive the form's own (protected) mouse entry points headlessly — exactly the path
      the widgetset uses — so the engine's resize gating can be exercised without a handle. }
    procedure InjectFormMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure InjectFormMouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    { Build a TLMKey for AKey + AShift and run it through the form's IsShortcut
      override exactly as the widgetset would, returning whether it was consumed.
      ssAlt is encoded into KeyData (MK_ALT) so the match is deterministic headless. }
    function TestIsShortCut(AKey: Word; AShift: TShiftState): Boolean;
    procedure ForceDesigning(AValue: Boolean);
    { Drive the (protected) offscreen backdrop build directly, and read the resulting
      snapshot — to prove FIX #1: an image theme builds FSharpBackdrop with NO paint cycle. }
    procedure CallRebuildBackdrop;
    function SharpBackdrop: TBGRABitmap;
    function BlurredBackdrop: TBGRABitmap;
  end;

procedure TCaptionButtonAccess.SmokeRender(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

procedure TCaptionButtonAccess.SetHover(AValue: Boolean);
begin
  FHover := AValue;
end;

procedure TTitleBarAccess.SmokeRender(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

procedure TTitleBarAccess.InjectMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  MouseDown(Button, Shift, X, Y);
end;

procedure TTitleBarAccess.InjectDblClick;
begin
  DblClick;
end;

procedure TTitleBarAccess.CallAdjustClientRect(var ARect: TRect);
begin AdjustClientRect(ARect); end;

procedure TTitleBarAccess.CallLayoutButtons;
begin LayoutButtons; end;

function TTyFormAccess.TB: TTyCustomTitleBar; begin Result := TitleBar; end;

{ Creating a TTyTitleBar owned by the form triggers auto-assign via Notification. }
function TTyFormAccess.MakeTitleBar: TTyTitleBar;
begin Result := TTyTitleBar.Create(Self); end;

function TTyFormAccess.EngineDragging: Boolean; begin Result := FEngine.Dragging; end;
function TTyFormAccess.EngineMaximized: Boolean; begin Result := FEngine.Maximized; end;
function TTyFormAccess.EngineResizing: Boolean; begin Result := FEngine.Resizing; end;
procedure TTyFormAccess.SetEngineMaximized(AValue: Boolean); begin FEngine.Maximized := AValue; end;
function TTyFormAccess.Engine: TTyChromeEngine; begin Result := FEngine; end;
procedure TTyFormAccess.InjectResizing(AState: TWindowState); begin Resizing(AState); end;
procedure TTyFormAccess.InjectDoShow; begin DoShow; end;

procedure TTyFormAccess.InjectFormMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin MouseDown(Button, Shift, X, Y); end;

procedure TTyFormAccess.InjectFormMouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin MouseUp(Button, Shift, X, Y); end;

function TTyFormAccess.TestIsShortCut(AKey: Word; AShift: TShiftState): Boolean;
var msg: TLMKey;
begin
  FillChar(msg, SizeOf(msg), 0);
  msg.CharCode := AKey;
  // Encode the modifiers that the Win32 MsgKeyDataToShiftState reads from KeyData.
  // Only ssAlt is KeyData-derived there; Ctrl/Shift/Meta come from GetKeyState and
  // cannot be forced headlessly, so deterministic tests use ssAlt.
  if ssAlt in AShift then msg.KeyData := msg.KeyData or PtrInt(MK_ALT);
  Result := IsShortcut(msg);
end;

procedure TTyFormAccess.ForceDesigning(AValue: Boolean); begin SetDesigning(AValue, False); end;

procedure TTyFormAccess.CallRebuildBackdrop; begin RebuildBackdrop; end;
function TTyFormAccess.BlurredBackdrop: TBGRABitmap;
begin
  Result := (Self as ITyGlassHost).GlassBackdrop;
end;
function TTyFormAccess.SharpBackdrop: TBGRABitmap;
begin
  // FSharpBackdrop is private; read it through the public ITyGlassHost accessor the form
  // implements (GlassSharpBackdrop returns FSharpBackdrop). Same value child controls sample.
  Result := (Self as ITyGlassHost).GlassSharpBackdrop;
end;

const
  CR: TRect = (Left: 0; Top: 0; Right: 200; Bottom: 100);
  ZONE = 6;

procedure TFormHelpersTest.TestCenterIsNone;
begin
  AssertTrue('center', TyHitTestBorder(CR, Point(100, 50), ZONE) = bhNone);
end;

procedure TFormHelpersTest.TestLeftEdge;
begin
  AssertTrue('left', TyHitTestBorder(CR, Point(2, 50), ZONE) = bhLeft);
end;

procedure TFormHelpersTest.TestRightEdge;
begin
  AssertTrue('right', TyHitTestBorder(CR, Point(198, 50), ZONE) = bhRight);
end;

procedure TFormHelpersTest.TestTopEdge;
begin
  AssertTrue('top', TyHitTestBorder(CR, Point(100, 2), ZONE) = bhTop);
end;

procedure TFormHelpersTest.TestBottomEdge;
begin
  AssertTrue('bottom', TyHitTestBorder(CR, Point(100, 98), ZONE) = bhBottom);
end;

procedure TFormHelpersTest.TestTopLeftCorner;
begin
  AssertTrue('topleft', TyHitTestBorder(CR, Point(2, 2), ZONE) = bhTopLeft);
end;

procedure TFormHelpersTest.TestTopRightCorner;
begin
  AssertTrue('topright', TyHitTestBorder(CR, Point(198, 2), ZONE) = bhTopRight);
end;

procedure TFormHelpersTest.TestBottomLeftCorner;
begin
  AssertTrue('bottomleft', TyHitTestBorder(CR, Point(2, 98), ZONE) = bhBottomLeft);
end;

procedure TFormHelpersTest.TestBottomRightCorner;
begin
  AssertTrue('bottomright', TyHitTestBorder(CR, Point(198, 98), ZONE) = bhBottomRight);
end;

procedure TFormHelpersTest.TestZeroZoneIsNone;
begin
  AssertTrue('zerozone', TyHitTestBorder(CR, Point(0, 0), 0) = bhNone);
end;

procedure TFormHelpersTest.TestMaximizedBoundsEqualsWorkArea;
var
  Wa, R: TRect;
begin
  Wa := Rect(0, 0, 1920, 1040);
  R := TyMaximizedBounds(Wa);
  AssertEquals('left', 0, R.Left);
  AssertEquals('top', 0, R.Top);
  AssertEquals('right', 1920, R.Right);
  AssertEquals('bottom', 1040, R.Bottom);
end;

{ TResizeHitForTest — pure resize gating }

procedure TResizeHitForTest.TestNotResizableEdgeIsNone;
begin
  { A genuine edge point that TyHitTestBorder would flag must be bhNone when not resizable. }
  AssertTrue('left edge gated', TyResizeHitFor(False, CR, Point(2, 50), ZONE) = bhNone);
end;

procedure TResizeHitForTest.TestNotResizableCornerIsNone;
begin
  AssertTrue('corner gated', TyResizeHitFor(False, CR, Point(2, 2), ZONE) = bhNone);
end;

procedure TResizeHitForTest.TestNotResizableInteriorIsNone;
begin
  AssertTrue('interior gated', TyResizeHitFor(False, CR, Point(100, 50), ZONE) = bhNone);
end;

procedure TResizeHitForTest.TestResizableMatchesHitTestLeftEdge;
begin
  AssertTrue('left matches', TyResizeHitFor(True, CR, Point(2, 50), ZONE)
    = TyHitTestBorder(CR, Point(2, 50), ZONE));
end;

procedure TResizeHitForTest.TestResizableMatchesHitTestRightEdge;
begin
  AssertTrue('right matches', TyResizeHitFor(True, CR, Point(198, 50), ZONE)
    = TyHitTestBorder(CR, Point(198, 50), ZONE));
end;

procedure TResizeHitForTest.TestResizableMatchesHitTestTopEdge;
begin
  AssertTrue('top matches', TyResizeHitFor(True, CR, Point(100, 2), ZONE)
    = TyHitTestBorder(CR, Point(100, 2), ZONE));
end;

procedure TResizeHitForTest.TestResizableMatchesHitTestBottomEdge;
begin
  AssertTrue('bottom matches', TyResizeHitFor(True, CR, Point(100, 98), ZONE)
    = TyHitTestBorder(CR, Point(100, 98), ZONE));
end;

procedure TResizeHitForTest.TestResizableMatchesHitTestTopLeftCorner;
begin
  AssertTrue('topleft matches', TyResizeHitFor(True, CR, Point(2, 2), ZONE)
    = TyHitTestBorder(CR, Point(2, 2), ZONE));
end;

procedure TResizeHitForTest.TestResizableMatchesHitTestBottomRightCorner;
begin
  AssertTrue('bottomright matches', TyResizeHitFor(True, CR, Point(198, 98), ZONE)
    = TyHitTestBorder(CR, Point(198, 98), ZONE));
end;

procedure TResizeHitForTest.TestResizableMatchesHitTestInterior;
begin
  { Interior must agree too (both bhNone) — gating only changes the not-resizable case. }
  AssertTrue('interior matches', TyResizeHitFor(True, CR, Point(100, 50), ZONE)
    = TyHitTestBorder(CR, Point(100, 50), ZONE));
end;

{ TResizeGutterTest — pure Linux gutter math }

procedure TResizeGutterTest.TestInsetsWhenAllConditionsMet;
var R: TRect;
begin
  R := TyResizeGutterRect(CR, ZONE, True, False, True);
  AssertEquals('left inset', CR.Left + ZONE, R.Left);
  AssertEquals('top inset', CR.Top + ZONE, R.Top);
  AssertEquals('right inset', CR.Right - ZONE, R.Right);
  AssertEquals('bottom inset', CR.Bottom - ZONE, R.Bottom);
end;

procedure TResizeGutterTest.TestUnchangedWhenNotResizable;
var R: TRect;
begin
  R := TyResizeGutterRect(CR, ZONE, False, False, True);
  AssertTrue('unchanged when not resizable',
    (R.Left = CR.Left) and (R.Top = CR.Top) and (R.Right = CR.Right) and (R.Bottom = CR.Bottom));
end;

procedure TResizeGutterTest.TestUnchangedWhenMaximized;
var R: TRect;
begin
  R := TyResizeGutterRect(CR, ZONE, True, True, True);
  AssertTrue('unchanged when maximized',
    (R.Left = CR.Left) and (R.Top = CR.Top) and (R.Right = CR.Right) and (R.Bottom = CR.Bottom));
end;

procedure TResizeGutterTest.TestUnchangedWhenNoGutter;
var R: TRect;
begin
  { Windows/Cocoa path: NeedsGutter=False -> never inset even when resizable + not maximized. }
  R := TyResizeGutterRect(CR, ZONE, True, False, False);
  AssertTrue('unchanged on no-gutter platform',
    (R.Left = CR.Left) and (R.Top = CR.Top) and (R.Right = CR.Right) and (R.Bottom = CR.Bottom));
end;

procedure TResizeGutterTest.TestTinyClientClampsNonNegativeExtent;
var R, Tiny: TRect;
begin
  { A client smaller than 2*AZone must not invert: far edges clamp to the near ones. }
  Tiny := Rect(0, 0, 4, 4);   // 4 < 2*6 -> would go negative without the clamp
  R := TyResizeGutterRect(Tiny, ZONE, True, False, True);
  AssertTrue('right not < left', R.Right >= R.Left);
  AssertTrue('bottom not < top', R.Bottom >= R.Top);
end;

{ TResizeEdgesTest }

procedure TResizeEdgesTest.SetUp;
begin
  { A widgetset that resizes nothing from the edges itself (GTK, Qt): the engine's own resize. }
  TyResetTestPlatform;
  TyTestPlatform.Active := True;
  TyTestPlatform.Traits := [];
end;

procedure TResizeEdgesTest.TearDown;
begin
  TyResetTestPlatform;
end;

procedure TResizeEdgesTest.TestZoneWhileResizable;
begin
  AssertEquals(6, TyResizeEdgeZone(6, True, False, False, False));
  AssertEquals(11, TyResizeEdgeZone(11, True, False, False, False));
end;

procedure TResizeEdgesTest.TestNoZoneWhenNotResizable;
begin
  AssertEquals(0, TyResizeEdgeZone(6, False, False, False, False));
end;

procedure TResizeEdgesTest.TestNoZoneWhenMaximized;
begin
  AssertEquals(0, TyResizeEdgeZone(6, True, True, False, False));
end;

procedure TResizeEdgesTest.TestNoZoneWhenRolledUp;
begin
  AssertEquals(0, TyResizeEdgeZone(6, True, False, True, False));
end;

procedure TResizeEdgesTest.TestNoZoneInFullScreen;
begin
  AssertEquals(0, TyResizeEdgeZone(6, True, False, False, True));
end;

procedure TResizeEdgesTest.TestHitEdgesSidesAndCorners;
begin
  AssertTrue('none', TyBorderHitEdges(bhNone) = []);
  AssertTrue('left', TyBorderHitEdges(bhLeft) = [tweLeft]);
  AssertTrue('top', TyBorderHitEdges(bhTop) = [tweTop]);
  AssertTrue('right', TyBorderHitEdges(bhRight) = [tweRight]);
  AssertTrue('bottom', TyBorderHitEdges(bhBottom) = [tweBottom]);
  AssertTrue('top-left', TyBorderHitEdges(bhTopLeft) = [tweTop, tweLeft]);
  AssertTrue('top-right', TyBorderHitEdges(bhTopRight) = [tweTop, tweRight]);
  AssertTrue('bottom-left', TyBorderHitEdges(bhBottomLeft) = [tweBottom, tweLeft]);
  AssertTrue('bottom-right', TyBorderHitEdges(bhBottomRight) = [tweBottom, tweRight]);
end;

procedure TResizeEdgesTest.TestEdgeDragMovesOnlyTheGrabbedEdges;
const
  S: TRect = (Left: 100; Top: 100; Right: 620; Bottom: 460);
var R: TRect;
begin
  R := TyEdgeResizeBounds(S, bhLeft, 30, 20, 80, 60);
  AssertTrue('left: only the left edge', R = Rect(130, 100, 620, 460));
  R := TyEdgeResizeBounds(S, bhRight, 30, 20, 80, 60);
  AssertTrue('right: only the right edge', R = Rect(100, 100, 650, 460));
  R := TyEdgeResizeBounds(S, bhTop, 30, 20, 80, 60);
  AssertTrue('top: only the top edge', R = Rect(100, 120, 620, 460));
  R := TyEdgeResizeBounds(S, bhBottomRight, 30, 20, 80, 60);
  AssertTrue('bottom-right: both far edges', R = Rect(100, 100, 650, 480));
  R := TyEdgeResizeBounds(S, bhTopLeft, -30, -20, 80, 60);
  AssertTrue('top-left: both near edges', R = Rect(70, 80, 620, 460));
  R := TyEdgeResizeBounds(S, bhNone, 30, 20, 80, 60);
  AssertTrue('none: unchanged', R = S);
end;

procedure TResizeEdgesTest.TestEdgeDragStopsTheDraggedEdgeAtTheMinimum;
const
  S: TRect = (Left: 100; Top: 100; Right: 620; Bottom: 460);
var R: TRect;
begin
  { The edge being dragged stops; the opposite one never moves. }
  R := TyEdgeResizeBounds(S, bhLeft, 1000, 0, 80, 60);
  AssertTrue('left stops 80 short of the right', R = Rect(540, 100, 620, 460));
  R := TyEdgeResizeBounds(S, bhRight, -1000, 0, 80, 60);
  AssertTrue('right stops 80 past the left', R = Rect(100, 100, 180, 460));
  R := TyEdgeResizeBounds(S, bhTopLeft, 0, 1000, 80, 60);
  AssertTrue('top stops 60 short of the bottom', R = Rect(100, 400, 620, 460));
  R := TyEdgeResizeBounds(S, bhBottomRight, 0, -1000, 80, 60);
  AssertTrue('bottom stops 60 below the top', R = Rect(100, 100, 620, 160));
end;

procedure TResizeEdgesTest.TestEdgeHitIsAgainstTheWholeWindow;
var F: TTyFormAccess;
begin
  { LCL-GTK2 keeps the ring outside Width x Height: a 200 x 100 form sits in a 212 x 112
    window. The ring's right edge is the window's, 12 px past the form's Width. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.SetBounds(0, 0, 200, 100);
    AssertTrue('right ring edge', F.Engine.EdgeMouse(emHover, Point(209, 50), Point(209, 50),
      Size(212, 112)) = [tweRight]);
    AssertTrue('bottom-right corner', F.Engine.EdgeMouse(emHover, Point(210, 110), Point(210, 110),
      Size(212, 112)) = [tweRight, tweBottom]);
    AssertTrue('inside the ring is no edge', F.Engine.EdgeMouse(emHover, Point(100, 50),
      Point(100, 50), Size(212, 112)) = []);
    AssertFalse('hover starts nothing', F.EngineResizing);
  finally
    F.Free;
  end;
end;

procedure TResizeEdgesTest.TestZonePressDragReleaseResizes;
var F: TTyFormAccess;
begin
  F := TTyFormAccess.CreateNew(nil);
  try
    F.SetBounds(100, 100, 200, 100);
    AssertTrue('press on the right edge',
      F.Engine.EdgeMouse(emPress, Point(209, 50), Point(309, 150), Size(212, 112)) = [tweRight]);
    AssertTrue('the press began the resize', F.EngineResizing);
    F.Engine.EdgeMouse(emDrag, Point(239, 50), Point(339, 150), Size(212, 112));
    AssertEquals('the right edge followed the pointer', 230, F.Width);
    AssertEquals('the left edge stayed', 100, F.Left);
    F.Engine.EdgeMouse(emRelease, Point(239, 50), Point(339, 150), Size(242, 112));
    AssertFalse('the release ended it', F.EngineResizing);
    F.Engine.EdgeMouse(emDrag, Point(269, 50), Point(369, 150), Size(242, 112));
    AssertEquals('a move after the release resizes nothing', 230, F.Width);
  finally
    F.Free;
  end;
end;

procedure TResizeEdgesTest.TestZoneIsDeadWhileMaximized;
var F: TTyFormAccess;
begin
  F := TTyFormAccess.CreateNew(nil);
  try
    F.SetBounds(0, 0, 200, 100);
    F.SetEngineMaximized(True);
    AssertTrue('no edge', F.Engine.EdgeMouse(emPress, Point(1, 50), Point(1, 50),
      Size(200, 100)) = []);
    AssertFalse('no resize', F.EngineResizing);
  finally
    F.Free;
  end;
end;

procedure TResizeEdgesTest.TestClientEdgeDoesNotResizeWhenTheWidgetsetKeepsTheEdges;
var F: TTyFormAccess;
begin
  { The same press TTyFormTest.TestResizableEdgePressStartsResize makes, (2, 50) in the client:
    with the widgetset keeping the zone (GTK2's ring outside the client, or Qt's zone taken
    before the client sees the pointer) the client's own mouse never resizes. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.SetBounds(0, 0, 200, 100);
    F.InjectFormMouseDown(mbLeft, [], 2, 50);
    AssertTrue('without the widgetset the client edge resizes (the gutter fallback)', F.EngineResizing);
    F.InjectFormMouseUp(mbLeft, [], 2, 50);
    F.Engine.EdgesByWidgetset := True;
    F.InjectFormMouseDown(mbLeft, [], 2, 50);
    AssertFalse('with the widgetset keeping the edges it does not', F.EngineResizing);
    F.InjectFormMouseUp(mbLeft, [], 2, 50);
  finally
    F.Free;
  end;
end;

procedure TResizeEdgesTest.TestEffectOutsideClientInsetsTheClient;
var E: TTyEdgeZoneEffect;
begin
  E := TyEdgeZoneEffect(6, ezmOutsideClient);
  AssertEquals('GTK2: the client is inset by the zone', 6, E.ClientInset);
  AssertFalse('no gutter', E.Gutter);
  AssertTrue('the widgetset keeps the edges', E.ByWidgetset);
  E := TyEdgeZoneEffect(0, ezmOutsideClient);
  AssertEquals('no zone wanted (maximized): no inset', 0, E.ClientInset);
  AssertTrue('still the widgetset''s edges', E.ByWidgetset);
end;

procedure TResizeEdgesTest.TestEffectOverClientLeavesTheClientWhole;
var E: TTyEdgeZoneEffect;
begin
  E := TyEdgeZoneEffect(6, ezmOverClient);
  AssertEquals('Qt: the client is the whole window', 0, E.ClientInset);
  AssertFalse('and not inset by the form either', E.Gutter);
  AssertTrue('the widgetset keeps the edges', E.ByWidgetset);
end;

procedure TResizeEdgesTest.TestEffectNoneIsTheGutter;
var E: TTyEdgeZoneEffect;
begin
  E := TyEdgeZoneEffect(6, ezmNone);
  AssertTrue('fallback alignment gutter', E.Gutter);
  AssertEquals('the widgetset insets nothing', 0, E.ClientInset);
  AssertFalse('the client edges resize', E.ByWidgetset);
  AssertFalse('no zone wanted: no gutter', TyEdgeZoneEffect(0, ezmNone).Gutter);
end;

procedure TResizeEdgesTest.TestZoneTakesHoverAndAPressThatStartsInIt;
begin
  AssertTrue('hover in the zone', TyEdgeZoneAction(epMove, False, False, False, True) = eaHover);
  AssertTrue('hover off the zone', TyEdgeZoneAction(epMove, False, False, False, False) = eaPass);
  AssertTrue('left press in the zone', TyEdgeZoneAction(epPress, True, True, False, True) = eaPress);
  AssertTrue('second press of a double click', TyEdgeZoneAction(epDoubleClick, True, True, False, True) = eaPress);
  AssertTrue('right press in the zone is kept from the child',
    TyEdgeZoneAction(epPress, False, True, False, True) = eaSwallow);
  AssertTrue('press off the zone', TyEdgeZoneAction(epPress, True, True, False, False) = eaPass);
  AssertTrue('a release the zone did not begin', TyEdgeZoneAction(epRelease, True, False, False, True) = eaPass);
end;

procedure TResizeEdgesTest.TestZoneLeavesADragFromAChild;
begin
  { A selection, a scroll-bar drag, a splitter: the button went down outside the zone. }
  AssertTrue('a held button crossing into the zone stays the child''s',
    TyEdgeZoneAction(epMove, False, True, False, True) = eaPass);
end;

procedure TResizeEdgesTest.TestZoneCarriesItsOwnResize;
begin
  AssertTrue('move during the resize', TyEdgeZoneAction(epMove, False, True, True, False) = eaDrag);
  AssertTrue('left release ends it', TyEdgeZoneAction(epRelease, True, False, True, False) = eaRelease);
  AssertTrue('another button''s release does not', TyEdgeZoneAction(epRelease, False, True, True, False) = eaSwallow);
  AssertTrue('another press during it', TyEdgeZoneAction(epPress, False, True, True, True) = eaSwallow);
end;

procedure TResizeEdgesTest.TestAModalFormResizesItselfFromItsEdges;
begin
  // #325. Red if a press in a modal form's resize zone goes to the window manager -- which on
  // GTK3 went for every form, and a window manager that manages dialogs may not resize one
  // interactively -- or if any other form's stops going there. GTK2 and GTK3 both ask this.
  AssertTrue('a modal form: its own resize', TyEdgePressResizesInForm([fsModal]));
  AssertTrue('shown modal, whatever else', TyEdgePressResizesInForm([fsVisible, fsShowing, fsModal]));
  AssertFalse('any other: the window manager''s', TyEdgePressResizesInForm([fsVisible, fsShowing]));
  AssertFalse('nothing at all', TyEdgePressResizesInForm([]));
end;

procedure TResizeEdgesTest.TestTheWindowManagerIsToldTheFramesMinimum;
var
  fr: TTyWindowFrame;
  sz: TSize;
  f: TTyForm;
  bar: TTyTitleBar;
begin
  // #325. Red if the minimum size a window manager is told is not the frame's -- Constraints and
  // the title bar's -- or is told when there is none (GTK3 gave a borderless form no hint at all,
  // so a window-manager resize went below both).
  fr := Default(TTyWindowFrame);
  AssertFalse('no minimum: no hint', TyWindowMinSizeHint(fr, sz));
  fr.MinSize.cx := 320;
  AssertTrue('a minimum width: a hint', TyWindowMinSizeHint(fr, sz));
  AssertEquals('its width', 320, sz.cx);
  AssertEquals('and no height', 0, sz.cy);
  fr.MinSize.cx := 0;
  fr.MinSize.cy := 200;
  AssertTrue('a minimum height alone: a hint too', TyWindowMinSizeHint(fr, sz));
  AssertEquals('its height', 200, sz.cy);
  // the frame a form asks for, as TyApplyWindowFrame is handed it on a change of Constraints
  // (SetUp has the test platform record it)
  f := TTyForm.CreateNew(nil);
  try
    f.SetBounds(0, 0, 800, 500);
    bar := TTyTitleBar.Create(f);
    bar.Parent := f;
    bar.Align := alTop;
    f.Constraints.MinHeight := 240;
    AssertTrue('setup: the frame went to the platform', TyTestPlatform.LastFrameForm = f);
    AssertTrue('a form with a title bar: a hint', TyWindowMinSizeHint(TyTestPlatform.LastFrame, sz));
    AssertTrue('no narrower than the title bar''s buttons', sz.cx > 0);
    AssertEquals('Constraints.MinHeight', 240, sz.cy);
    f.Constraints.MinWidth := 2000;
    AssertTrue('still a hint', TyWindowMinSizeHint(TyTestPlatform.LastFrame, sz));
    AssertEquals('a larger Constraints.MinWidth wins', 2000, sz.cx);
  finally
    f.Free;
  end;
end;

{ TNcHitTestTest — pure Windows NC hit-test mapper.
  WR is a window rect at the origin (NC hit-test works in window-relative coords);
  CAPH is a caption-band height so y<CAPH (away from an edge) maps to HTCAPTION. }
const
  WR: TRect = (Left: 0; Top: 0; Right: 300; Bottom: 200);
  CAPH = 32;

procedure TNcHitTestTest.TestLeftEdgeIsHtLeft;
begin
  { A point in the left strip, vertically clear of the top/bottom zones, is HTLEFT. }
  AssertEquals(TyHTLEFT, TyNcHitTest(WR, Point(2, 100), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestRightEdgeIsHtRight;
begin
  AssertEquals(TyHTRIGHT, TyNcHitTest(WR, Point(298, 100), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestTopEdgeIsHtTop;
begin
  AssertEquals(TyHTTOP, TyNcHitTest(WR, Point(150, 2), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestBottomEdgeIsHtBottom;
begin
  AssertEquals(TyHTBOTTOM, TyNcHitTest(WR, Point(150, 198), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestTopLeftCornerIsHtTopLeft;
begin
  AssertEquals(TyHTTOPLEFT, TyNcHitTest(WR, Point(2, 2), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestTopRightCornerIsHtTopRight;
begin
  AssertEquals(TyHTTOPRIGHT, TyNcHitTest(WR, Point(298, 2), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestBottomLeftCornerIsHtBottomLeft;
begin
  AssertEquals(TyHTBOTTOMLEFT, TyNcHitTest(WR, Point(2, 198), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestBottomRightCornerIsHtBottomRight;
begin
  AssertEquals(TyHTBOTTOMRIGHT, TyNcHitTest(WR, Point(298, 198), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestCaptionBandIsHtCaption;
begin
  { y < CAPH, x well clear of the left/right edge zones -> the title-bar drag band. }
  AssertEquals(TyHTCAPTION, TyNcHitTest(WR, Point(150, 16), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestInteriorIsHtClient;
begin
  AssertEquals(TyHTCLIENT, TyNcHitTest(WR, Point(150, 100), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestBelowCaptionIsHtClient;
begin
  { Just below the caption band but clear of every edge -> client. }
  AssertEquals(TyHTCLIENT, TyNcHitTest(WR, Point(150, CAPH + 1), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestTopEdgeWinsOverCaption;
begin
  { A point inside BOTH the caption band and the top resize zone must be the resize
    edge (top wins), so the top border stays grabbable on a captioned window. }
  AssertEquals(TyHTTOP, TyNcHitTest(WR, Point(150, 1), ZONE, CAPH, True));
end;

procedure TNcHitTestTest.TestNotResizableEdgeIsHtClient;
begin
  { Not resizable: an edge point must NOT return an edge code. Below the caption band
    (so not HTCAPTION) it is plain HTCLIENT. }
  AssertEquals(TyHTCLIENT, TyNcHitTest(WR, Point(2, 100), ZONE, CAPH, False));
end;

procedure TNcHitTestTest.TestNotResizableCornerIsHtClient;
begin
  { A bottom corner (below the caption band) when not resizable -> HTCLIENT, never a corner code. }
  AssertEquals(TyHTCLIENT, TyNcHitTest(WR, Point(298, 198), ZONE, CAPH, False));
end;

procedure TNcHitTestTest.TestNotResizableCaptionStillHtCaption;
begin
  { Not resizable still allows the caption drag band (a fixed window can be moved). }
  AssertEquals(TyHTCAPTION, TyNcHitTest(WR, Point(150, 16), ZONE, CAPH, False));
end;

procedure TNcHitTestTest.TestNotResizableInteriorIsHtClient;
begin
  AssertEquals(TyHTCLIENT, TyNcHitTest(WR, Point(150, 100), ZONE, CAPH, False));
end;

procedure TNcHitTestTest.TestZeroCaptionNeverCaption;
begin
  { ACaptionH = 0 (no associated title bar): a near-top interior point is HTCLIENT,
    never HTCAPTION — there is no drag band. (The top edge zone still resizes.) }
  AssertEquals(TyHTCLIENT, TyNcHitTest(WR, Point(150, 10), ZONE, 0, True));
end;

{ TNcHitResolveTest — TyResolveNcHit over the same WR/CAPH/ZONE window as above. The first
  argument is what DefWindowProc answered for that point. }

procedure TNcHitResolveTest.TestKeepsOsSizingFrame;
begin
  { The OS owns the left/right/bottom sizing frame (it reaches into the invisible outer resize
    margin), so its answer is passed straight through — even for a point the mapper would call
    plain client. }
  AssertEquals(TyHTLEFT,
    TyResolveNcHit(TyHTLEFT, WR, Point(150, 100), ZONE, CAPH, True, False));
end;

procedure TNcHitResolveTest.TestKeepsOsCorner;
begin
  AssertEquals(TyHTBOTTOMRIGHT,
    TyResolveNcHit(TyHTBOTTOMRIGHT, WR, Point(150, 100), ZONE, CAPH, True, False));
end;

procedure TNcHitResolveTest.TestPhantomCloseBecomesCaption;
begin
  { WS_CAPTION (carried only so the shell grants Aero Snap) makes DefWindowProc report caption
    hot-spots for a caption we never draw — a click there would CLOSE the window. Inside our
    title band the point must come back as an ordinary caption drag instead. }
  AssertEquals(TyHTCAPTION,
    TyResolveNcHit(TyHTCLOSE, WR, Point(280, 16), ZONE, CAPH, True, False));
end;

procedure TNcHitResolveTest.TestPhantomMinButtonBelowCaptionBecomesClient;
begin
  { Same phantom band, but on a form whose title bar is shorter than the OS caption it thinks
    it has (here: none at all, ACaptionH = 0) -> plain client, never a minimize hot-spot. }
  AssertEquals(TyHTCLIENT,
    TyResolveNcHit(TyHTMINBUTTON, WR, Point(240, 20), ZONE, 0, True, False));
end;

procedure TNcHitResolveTest.TestPhantomCaptionBelowBandBecomesClient;
begin
  AssertEquals(TyHTCLIENT,
    TyResolveNcHit(TyHTCAPTION, WR, Point(150, 100), ZONE, CAPH, True, False));
end;

procedure TNcHitResolveTest.TestClientTopStripBecomesTopResize;
begin
  { The flush title bar leaves the top edge inside the CLIENT (the OS says HTCLIENT there),
    so the mapper has to re-add the top resize strip. }
  AssertEquals(TyHTTOP,
    TyResolveNcHit(TyHTCLIENT, WR, Point(150, 1), ZONE, CAPH, True, False));
end;

procedure TNcHitResolveTest.TestMaximizedDropsOsEdgeCode;
begin
  { A maximized window has no sizing border: even if the OS still reports one, the point is
    client (here: well below the caption band). }
  AssertEquals(TyHTCLIENT,
    TyResolveNcHit(TyHTBOTTOM, WR, Point(150, 100), ZONE, CAPH, True, True));
end;

procedure TNcHitResolveTest.TestMaximizedTopBandStaysCaption;
begin
  { The whole title band of a maximized window is caption — including the strip that would be
    the top resize edge when normal. Reporting HTCAPTION there is what makes the OS run its
    "restore under the cursor and keep dragging" loop. }
  AssertEquals(TyHTCAPTION,
    TyResolveNcHit(TyHTCLIENT, WR, Point(150, 1), ZONE, CAPH, True, True));
end;

procedure TNcHitResolveTest.TestNotResizableDropsOsEdgeCode;
begin
  AssertEquals(TyHTCLIENT,
    TyResolveNcHit(TyHTRIGHT, WR, Point(150, 100), ZONE, CAPH, False, False));
end;

{ TRestoreDragBoundsTest }

const
  MAXR: TRect = (Left: 0; Top: 40; Right: 1000; Bottom: 840);   // a "maximized" work-area rect
  NORMR: TRect = (Left: 300; Top: 200; Right: 700; Bottom: 500); // 400 x 300 to restore to

procedure TRestoreDragBoundsTest.TestKeepsNormalSize;
var R: TRect;
begin
  R := TyRestoreDragBounds(MAXR, NORMR, Point(500, 50));
  AssertEquals('width', 400, R.Right - R.Left);
  AssertEquals('height', 300, R.Bottom - R.Top);
end;

procedure TRestoreDragBoundsTest.TestCentreGripStaysCentred;
var R: TRect;
begin
  { Grabbed at the middle of the maximized width -> the restored window hangs from its middle. }
  R := TyRestoreDragBounds(MAXR, NORMR, Point(500, 50));
  AssertEquals('left', 500 - 200, R.Left);
end;

procedure TRestoreDragBoundsTest.TestLeftGripStaysNearLeftEdge;
var R: TRect;
begin
  { 10% in from the left of the maximized window -> 10% in from the left of the restored one
    (40px), NOT centred and NOT left-aligned with the old rect. }
  R := TyRestoreDragBounds(MAXR, NORMR, Point(100, 50));
  AssertEquals('left', 100 - 40, R.Left);
end;

procedure TRestoreDragBoundsTest.TestRightGripStaysNearRightEdge;
var R: TRect;
begin
  R := TyRestoreDragBounds(MAXR, NORMR, Point(900, 50));
  AssertEquals('left', 900 - 360, R.Left);
end;

procedure TRestoreDragBoundsTest.TestTopMatchesMaximizedTop;
var R: TRect;
begin
  { Vertically the pointer keeps its offset from the top edge, so it stays on the title bar. }
  R := TyRestoreDragBounds(MAXR, NORMR, Point(500, 50));
  AssertEquals('top', MAXR.Top, R.Top);
end;

procedure TRestoreDragBoundsTest.TestDegenerateSavedRectFallsBackToHalf;
var R: TRect;
begin
  { Never maximized through the engine (no saved rect): half the maximized window, still under
    the pointer — a zero-size restore would make the window vanish. }
  R := TyRestoreDragBounds(MAXR, Rect(0, 0, 0, 0), Point(500, 50));
  AssertEquals('width', 500, R.Right - R.Left);
  AssertEquals('height', 400, R.Bottom - R.Top);
  AssertTrue('pointer inside', (R.Left <= 500) and (R.Right >= 500));
end;

procedure TRestoreDragBoundsTest.TestCursorOutsideClampsInside;
var R: TRect;
begin
  { A pointer beyond the maximized rect (multi-monitor drag) must still end up ON the restored
    window, not past its edge. }
  R := TyRestoreDragBounds(MAXR, NORMR, Point(1400, 50));
  AssertTrue('pointer not left of the window', R.Left <= 1400);
  AssertTrue('pointer not right of the window', R.Right >= 1400);
end;

{ TResizeCursorTest }

procedure TResizeCursorTest.TestNoneIsDefault;
begin
  AssertEquals(crDefault, TyResizeCursor(bhNone));
end;

procedure TResizeCursorTest.TestLeftIsSizeWE;
begin
  AssertEquals(crSizeWE, TyResizeCursor(bhLeft));
end;

procedure TResizeCursorTest.TestRightIsSizeWE;
begin
  AssertEquals(crSizeWE, TyResizeCursor(bhRight));
end;

procedure TResizeCursorTest.TestTopIsSizeNS;
begin
  AssertEquals(crSizeNS, TyResizeCursor(bhTop));
end;

procedure TResizeCursorTest.TestBottomIsSizeNS;
begin
  AssertEquals(crSizeNS, TyResizeCursor(bhBottom));
end;

procedure TResizeCursorTest.TestTopLeftIsSizeNWSE;
begin
  AssertEquals(crSizeNWSE, TyResizeCursor(bhTopLeft));
end;

procedure TResizeCursorTest.TestBottomRightIsSizeNWSE;
begin
  AssertEquals(crSizeNWSE, TyResizeCursor(bhBottomRight));
end;

procedure TResizeCursorTest.TestTopRightIsSizeNESW;
begin
  AssertEquals(crSizeNESW, TyResizeCursor(bhTopRight));
end;

procedure TResizeCursorTest.TestBottomLeftIsSizeNESW;
begin
  AssertEquals(crSizeNESW, TyResizeCursor(bhBottomLeft));
end;

procedure TCaptionButtonTest.TestCloseVariantAndGlyph;
var
  B: TTyCaptionButton;
begin
  B := TTyCaptionButton.Create(nil);
  try
    B.Kind := cbkClose;
    AssertEquals('variant', 'close', B.KindVariant);
    AssertTrue('glyph', B.KindGlyph = tgClose);
  finally
    B.Free;
  end;
end;

procedure TCaptionButtonTest.TestMinVariantAndGlyph;
var
  B: TTyCaptionButton;
begin
  B := TTyCaptionButton.Create(nil);
  try
    B.Kind := cbkMin;
    AssertEquals('variant', 'min', B.KindVariant);
    AssertTrue('glyph', B.KindGlyph = tgMinimize);
  finally
    B.Free;
  end;
end;

procedure TCaptionButtonTest.TestMaxVariantAndGlyph;
var
  B: TTyCaptionButton;
begin
  B := TTyCaptionButton.Create(nil);
  try
    B.Kind := cbkMax;
    AssertEquals('variant', 'max', B.KindVariant);
    AssertTrue('glyph', B.KindGlyph = tgMaximize);
  finally
    B.Free;
  end;
end;

procedure TCaptionButtonTest.TestRestoreVariantAndGlyph;
var
  B: TTyCaptionButton;
begin
  B := TTyCaptionButton.Create(nil);
  try
    B.Kind := cbkRestore;
    AssertEquals('variant', 'restore', B.KindVariant);
    AssertTrue('glyph', B.KindGlyph = tgRestore);
  finally
    B.Free;
  end;
end;

procedure TCaptionButtonTest.TestTypeKey;
var
  B: TTyCaptionButton;
begin
  B := TTyCaptionButton.Create(nil);
  try
    AssertEquals('typekey', 'TyCaptionButton', B.GetStyleTypeKey);
  finally
    B.Free;
  end;
end;

procedure TTitleBarTest.TestTypeKey;
var
  T: TTyTitleBar;
begin
  T := TTyTitleBar.Create(nil);
  try
    AssertEquals('typekey', 'TyTitleBar', T.GetStyleTypeKey);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestCaptionProperty;
var
  T: TTyTitleBar;
begin
  T := TTyTitleBar.Create(nil);
  try
    T.Caption := 'Hello';
    AssertEquals('caption', 'Hello', T.Caption);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestDefaultAlignIsTop;
var
  T: TTyTitleBar;
begin
  { A title bar belongs at the top: the constructor defaults Align to alTop so a freshly
    dropped/created bar snaps to the top strip without manual alignment. }
  T := TTyTitleBar.Create(nil);
  try
    AssertTrue('default Align is alTop', T.Align = alTop);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestHasThreeButtons;
var
  T: TTyTitleBar;
begin
  T := TTyTitleBar.Create(nil);
  try
    AssertTrue('min', T.MinButton <> nil);
    AssertTrue('max', T.MaxButton <> nil);
    AssertTrue('close', T.CloseButton <> nil);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestClassicCaptionButtonsGapped;
{ classic sets --caption-button-margin/-gap, so the caption buttons float inset from the title-bar
  edges with a gap between them (Win9x 3D squares). }
var tb: TTitleBarAccess; c: TTyStyleController;
begin
  TyRegisterBuiltinThemes;
  TyRegisterThemeDir(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'themes' + PathDelim);
  tb := TTitleBarAccess.Create(nil); c := TTyStyleController.Create(nil);
  try
    c.ThemeName := 'classic';
    tb.Controller := c; tb.SetBounds(0, 0, 200, 34); tb.CallLayoutButtons;
    AssertTrue('caption buttons inset from the top (margin)', tb.CloseButton.Top > 0);
    AssertTrue('close inset from the right edge (margin)',
      tb.CloseButton.Left + tb.CloseButton.Width < tb.ClientWidth);
    AssertTrue('gap between adjacent buttons',
      tb.CloseButton.Left > tb.MaxButton.Left + tb.MaxButton.Width);
  finally tb.Free; c.Free; end;
end;

procedure TTitleBarTest.TestDefaultCaptionButtonsFlush;
{ Themes without the spacing metrics keep the flush look: top-aligned, flush-right, contiguous. }
var tb: TTitleBarAccess; c: TTyStyleController;
begin
  TyRegisterBuiltinThemes;
  tb := TTitleBarAccess.Create(nil); c := TTyStyleController.Create(nil);
  try
    c.ThemeName := 'default';
    tb.Controller := c; tb.SetBounds(0, 0, 200, 34); tb.CallLayoutButtons;
    AssertEquals('flush top', 0, tb.CloseButton.Top);
    AssertEquals('flush right', tb.ClientWidth, tb.CloseButton.Left + tb.CloseButton.Width);
    AssertEquals('contiguous (no gap)', tb.MaxButton.Left + tb.MaxButton.Width, tb.CloseButton.Left);
  finally tb.Free; c.Free; end;
end;

procedure TTitleBarTest.TestCloseButtonSyncsCloseVariant;
{ cbkClose is the enum default (0); setting Kind := cbkClose on a fresh button must STILL sync
  StyleClass to 'close' (else `TyCaptionButton.close {}` rules — XP's red close — never match). }
var b: TTyCaptionButton;
begin
  b := TTyCaptionButton.Create(nil);
  try
    b.Kind := cbkClose;
    AssertEquals('close button StyleClass synced', 'close', b.StyleClass);
  finally b.Free; end;
end;

procedure TTitleBarTest.TestButtonWidthFollowsThemeMetric;
{ A theme's --caption-button-width metric sizes the caption buttons: classic sets 32, default
  has none (falls back to 46). Assert RELATIVELY (headless PPI != 96): classic < default. }
var T: TTyTitleBar; c: TTyStyleController; wDefault, wClassic: Integer;
begin
  TyRegisterBuiltinThemes;
  TyRegisterThemeDir(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'themes' + PathDelim);
  T := TTyTitleBar.Create(nil);
  c := TTyStyleController.Create(nil);
  try
    T.SetBounds(0, 0, 300, 32);
    T.Controller := c;
    c.ThemeName := 'default';                 // no metric -> 46 default
    wDefault := T.RightInset;                 // RightInset reads the metric fresh
    c.ThemeName := 'classic';                 // --caption-button-width: 32
    wClassic := T.RightInset;
    AssertTrue('classic caption buttons narrower than default', wClassic < wDefault);
    AssertTrue('classic width still positive', wClassic > 0);
  finally
    T.Free; c.Free;
  end;
end;

procedure TTitleBarTest.TestExplicitButtonWidthOverridesMetric;
{ An explicitly-set ButtonWidth pins the width, overriding the theme metric (per-instance wins). }
var T: TTyTitleBar; c: TTyStyleController;
begin
  TyRegisterBuiltinThemes;
  TyRegisterThemeDir(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'themes' + PathDelim);
  T := TTyTitleBar.Create(nil);
  c := TTyStyleController.Create(nil);
  try
    T.SetBounds(0, 0, 300, 32);
    T.Controller := c;
    c.ThemeName := 'classic';                 // width metric would give 28
    T.ButtonWidth := 50;                      // explicit override
    // Check the button's own width (not RightInset — classic's margin metric also adds to that).
    AssertEquals('explicit ButtonWidth wins over the theme width metric', 50, T.CloseButton.Width);
  finally
    T.Free; c.Free;
  end;
end;

procedure TTitleBarTest.TestButtonKinds;
var
  T: TTyTitleBar;
begin
  T := TTyTitleBar.Create(nil);
  try
    AssertTrue('min kind', T.MinButton.Kind = cbkMin);
    AssertTrue('max kind', T.MaxButton.Kind = cbkMax);
    AssertTrue('close kind', T.CloseButton.Kind = cbkClose);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestButtonsRightAlignedAfterResize;
var
  T: TTyTitleBar;
begin
  T := TTyTitleBar.Create(nil);
  try
    T.SetBounds(0, 0, 300, 32);
    AssertEquals('close at right', 300, T.CloseButton.Left + T.CloseButton.Width);
    AssertTrue('max left of close', T.MaxButton.Left < T.CloseButton.Left);
    AssertTrue('min left of max', T.MinButton.Left < T.MaxButton.Left);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestRightInsetHonorsHiddenButtons;
var T: TTyTitleBar;
begin
  T := TTyTitleBar.Create(nil);
  try
    T.SetBounds(0, 0, 300, 32);
    T.MinButton.Visible := False;
    T.MaxButton.Visible := False;   { only close visible -> right inset = 1 button }
    AssertEquals('close still flush right', 300, T.CloseButton.Left + T.CloseButton.Width);
    // RightInset = 1 visible button's EFFECTIVE (device-px) width. Compare to the button's own
    // width, not the logical ButtonWidth property — they differ once DPI-scaled (headless PPI != 96).
    AssertEquals('right inset = one button width', T.CloseButton.Width, T.RightInset);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestAdjustClientRectLeavesMiddleStrip;
var T: TTyTitleBar; R: TRect;
begin
  T := TTyTitleBar.Create(nil);
  try
    T.SetBounds(0, 0, 300, 32);
    R := Rect(0, 0, 300, 32);
    TTitleBarAccess(T).CallAdjustClientRect(R);
    AssertTrue('left inset applied', R.Left > 0);
    AssertTrue('right inset applied', R.Right < 300);
    AssertTrue('strip non-empty', R.Right > R.Left);
  finally
    T.Free;
  end;
end;

procedure TTitleBarTest.TestLayoutPacksRemainingVisibleButton;
var T: TTitleBarAccess;
begin
  { Hiding the MIDDLE (max) button must re-pack right-to-left: min slides right to
    abut close, proving LayoutButtons packs only visible buttons (not by slot). }
  T := TTitleBarAccess.Create(nil);
  try
    T.SetBounds(0, 0, 300, 32);
    T.MaxButton.Visible := False;
    T.CallLayoutButtons;
    AssertEquals('close flush right', 300, T.CloseButton.Left + T.CloseButton.Width);
    AssertEquals('min packs into the freed middle slot (abuts close)',
      T.CloseButton.Left, T.MinButton.Left + T.MinButton.Width);
  finally
    T.Free;
  end;
end;

procedure TCaptionButtonPaintTest.TestPaintSmoke;
var
  Acc: TCaptionButtonAccess;
  Bmp: TBitmap;
begin
  Acc := TCaptionButtonAccess.Create(nil);
  try
    Acc.Kind := cbkClose;
    Bmp := TBitmap.Create;
    try
      Bmp.PixelFormat := pf32bit;
      Bmp.SetSize(46, 32);
      Acc.SmokeRender(Bmp.Canvas, Rect(0, 0, 46, 32), 96);
      AssertTrue('caption button RenderTo executed without exception', True);
    finally
      Bmp.Free;
    end;
  finally
    Acc.Free;
  end;
end;

procedure TTitleBarPaintTest.TestPaintSmoke;
var
  Acc: TTitleBarAccess;
  Bmp: TBitmap;
begin
  Acc := TTitleBarAccess.Create(nil);
  try
    Acc.Caption := 'Test';
    Bmp := TBitmap.Create;
    try
      Bmp.PixelFormat := pf32bit;
      Bmp.SetSize(300, 32);
      Acc.SmokeRender(Bmp.Canvas, Rect(0, 0, 300, 32), 96);
      AssertTrue('titlebar RenderTo executed without exception', True);
    finally
      Bmp.Free;
    end;
  finally
    Acc.Free;
  end;
end;

{ TRescaleMetricTest }

{ ===== a6256: TTitleBarDpiTest ============================================== }

procedure TTitleBarDpiTest.TestDeviceHeightScalesWithPPI;
{ The bar must actually follow the monitor: a 250% monitor gets a taller bar. Asserted as a
  RATIO against the 96 answer rather than an absolute, so a density/theme change to
  --titlebar-height cannot make this test lie about what it is checking. }
var f: TTyForm; b: TTyTitleBar; h96, h240: Integer;
begin
  f := TTyForm.CreateNew(nil);
  b := TTyTitleBar.Create(f);
  try
    b.Parent := f;
    f.TitleBar := b;
    h96  := TyTitleBarDeviceHeight(f, b, 96);
    h240 := TyTitleBarDeviceHeight(f, b, 240);
    AssertTrue('a bar height at 96 PPI is positive', h96 > 0);
    AssertEquals('96 -> 240 scales the bar by exactly 240/96',
      MulDiv(h96, 240, 96), h240);
  finally
    f.Free;
  end;
end;

procedure TTitleBarDpiTest.TestDeviceHeightIsIdempotent;
{ THE "far too tall" GUARD. The old code fed the running height back into the rescaler, so
  two passes over one monitor change squared the factor (96->240 twice = 6.25x, not 2.5x).
  A derived height cannot do that: asking for the height at 240 twice gives 240's height. }
var f: TTyForm; b: TTyTitleBar; first, second: Integer;
begin
  f := TTyForm.CreateNew(nil);
  b := TTyTitleBar.Create(f);
  try
    b.Parent := f;
    f.TitleBar := b;
    first := TyTitleBarDeviceHeight(f, b, 240);
    b.Height := first;                      // simulate the first pass having been applied
    second := TyTitleBarDeviceHeight(f, b, 240);
    AssertEquals('asking twice at the same PPI must not grow the bar', first, second);
  finally
    f.Free;
  end;
end;

procedure TTitleBarDpiTest.TestLclScalingAfterTheEngineDoesNotDoubleTheBar;
{ THE ORDERING GUARD, and the reason "sometimes" was in the report.

  a6256 made the height DERIVED, which fixes the case where LCL scales first and the engine
  corrects afterwards. It does not fix the other order. Crossing a monitor can deliver
  ChangeBounds BEFORE WM_DPICHANGED: the engine derives the right height and records the new
  PPI, LCL's own pass then multiplies that already-correct height by the DPI ratio, and the
  next ChangeBounds sees CurPPI = FInstalledPPI and declines to correct anything. The bar
  stays ~2.5x too tall -- until some later crossing happens to arrive in the other order,
  which is why a second run "could not reproduce it".

  So: run LCL's own adjustment pass on a form whose bar is ALREADY correct for the new PPI,
  and require the height to still be the derived one. }
var
  f: TTyForm;
  b: TTyTitleBar;
  want: Integer;
begin
  f := TTyForm.CreateNew(nil);
  b := TTyTitleBar.Create(f);
  try
    b.Parent := f;
    f.TitleBar := b;
    { The engine got there first: the bar is already right for 240. }
    want := TyTitleBarDeviceHeight(f, b, 240);
    b.Height := want;
    { Now LCL's pass runs, multiplying every alTop child by the ratio. Without the
      DoAutoAdjustLayout override this leaves 2.5 * want. }
    f.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 240, f.Width, f.Width);
    AssertEquals('LCL scaled a bar the engine had already sized; the height must be '
      + 're-derived, not multiplied', want, b.Height);
  finally
    f.Free;
  end;
end;

procedure TTitleBarDpiTest.TestDeviceHeightRoundTripsExactly;
{ THE "broken FOREVER" GUARD. Drag out to 250% and back: the bar must be byte-identical to
  where it started. Three crossings each way, because the reported failure was cumulative --
  one trip looked nearly right, repeated trips did not. }
var f: TTyForm; b: TTyTitleBar; start, i: Integer;
begin
  f := TTyForm.CreateNew(nil);
  b := TTyTitleBar.Create(f);
  try
    b.Parent := f;
    f.TitleBar := b;
    start := TyTitleBarDeviceHeight(f, b, 96);
    for i := 1 to 3 do
    begin
      b.Height := TyTitleBarDeviceHeight(f, b, 240);
      b.Height := TyTitleBarDeviceHeight(f, b, 96);
    end;
    AssertEquals('three 96->240->96 round trips leave the bar exactly as it started',
      start, TyTitleBarDeviceHeight(f, b, 96));
    AssertEquals('and the applied height agrees', start, b.Height);
  finally
    f.Free;
  end;
end;

procedure TTitleBarDpiTest.TestPinnedTitleHeightRoundTripsExactly;
{ A host that PINS TitleHeight must get the same treatment: the pin scales with the monitor
  and comes back unchanged, because what is remembered is the PPI-independent value, not the
  running device one.

  Deliberately stated WITHOUT any absolute pixel number. The headless suite does not run at
  96 PPI (TTitleBarTest.TestButtonWidthFollowsThemeMetric says so in as many words), so an
  `expected 40` here would be asserting the test host's DPI, not the library's contract. }
var f: TTyForm; b: TTyTitleBar; i, unpinned, h96, h240: Integer;
begin
  f := TTyForm.CreateNew(nil);
  b := TTyTitleBar.Create(f);
  try
    b.Parent := f;
    f.TitleBar := b;
    unpinned := TyTitleBarDeviceHeight(f, b, 96);
    f.TitleHeight := 200;              // far from any density metric, so "honoured" is unambiguous
    h96 := TyTitleBarDeviceHeight(f, b, 96);
    AssertTrue('an explicit TitleHeight overrides the density metric', h96 <> unpinned);

    h240 := TyTitleBarDeviceHeight(f, b, 240);
    AssertEquals('the pin scales with the monitor, exactly 240/96',
      MulDiv(h96, 240, 96), h240);

    for i := 1 to 3 do
    begin
      b.Height := TyTitleBarDeviceHeight(f, b, 240);
      b.Height := TyTitleBarDeviceHeight(f, b, 96);
    end;
    AssertEquals('a pinned height survives three 96->240->96 round trips unchanged',
      h96, TyTitleBarDeviceHeight(f, b, 96));
    AssertEquals('and the applied height agrees', h96, b.Height);
  finally
    f.Free;
  end;
end;

procedure TTitleBarDpiTest.TestAccumulatingRescaleSquares;
{ Not a test of new code -- a test of WHY the new code has the shape it has, so nobody
  "simplifies" the derived helper back into the accumulating one.

  TyRescaleChromeMetric is still correct AT WHAT IT DOES (convert one value between two
  PPIs) and is still used that way. The defect was that it ran on a value LCL had ALREADY
  scaled, so one monitor crossing applied the factor twice.

  Recorded here because the first guess about this bug was wrong: the suspicion was
  round-trip ROUNDING loss, and there is none -- over 16..120 px against 120/144/240/250
  PPI, three there-and-back trips return the exact starting value for every height. The
  companion assert below pins that, so the real mechanism stays legible. }
var one, two, i, v: Integer;
begin
  { The shape that DOES bite: two applications of one crossing. 96 -> 250 on a 32 px bar. }
  one := TyRescaleChromeMetric(32, 96, 250);
  two := TyRescaleChromeMetric(one, 96, 250);
  AssertEquals('one application scales 32 px by 250/96', 83, one);
  AssertEquals('a SECOND application squares the factor -- the "far too tall" bug', 216, two);
  AssertTrue('so double application is not a rounding nuisance, it is 2.6x too big',
    two > 2 * one);

  { And the thing it was NOT: rounding across a there-and-back trip is exact. }
  v := 32;
  for i := 1 to 3 do
  begin
    v := TyRescaleChromeMetric(v, 96, 250);
    v := TyRescaleChromeMetric(v, 250, 96);
  end;
  AssertEquals('rounding alone round-trips exactly (it was never the defect)', 32, v);
end;

procedure TTitleBarDpiTest.TestExplicitButtonWidthRoundTripsExactly;
{ The caption buttons were the third multiplication in the same chain: HandleChangeBounds
  also rescaled FButtonWidth in place. A pin now carries the PPI it was taken at, so the
  effective width is derived from that pair -- identity at the pinning PPI (which
  TTitleBarTest.TestExplicitButtonWidthOverridesMetric pins) and reversible elsewhere. }
var T: TTyTitleBar; c: TTyStyleController; i: Integer;
begin
  T := TTyTitleBar.Create(nil);
  c := TTyStyleController.Create(nil);
  try
    T.SetBounds(0, 0, 300, 32);
    T.Controller := c;
    T.ButtonWidth := 50;
    AssertEquals('at the PPI it was pinned at, the pin is the identity',
      50, T.CloseButton.Width);
    { Force three more layout passes through public API (ShowMinimize re-lays the cluster).
      Each pass re-derives the effective width; none of them may move the pin. }
    for i := 1 to 3 do
    begin
      T.ShowMinimize := False;
      T.ShowMinimize := True;
    end;
    AssertEquals('re-deriving the width three times does not drift the pin',
      50, T.CloseButton.Width);
    AssertEquals('and the published property still reads back what was set', 50, T.ButtonWidth);
  finally
    T.Free; c.Free;
  end;
end;

procedure TRescaleMetricTest.TestScaleUp;
begin
  AssertEquals('32@96->144 = 48', 48, TyRescaleChromeMetric(32, 96, 144));
end;

procedure TRescaleMetricTest.TestScaleDown;
begin
  AssertEquals('48@144->96 = 32', 32, TyRescaleChromeMetric(48, 144, 96));
end;

procedure TRescaleMetricTest.TestIdentity;
begin
  AssertEquals('40@96->96 = 40', 40, TyRescaleChromeMetric(40, 96, 96));
end;

procedure TRescaleMetricTest.TestRoundsHalfUp;
begin
  { 33 * 144 / 96 = 49.5 → should round to 50
    Formula: (33*144 + 96 div 2) div 96 = (4752 + 48) div 96 = 4800 div 96 = 50 }
  AssertEquals('33@96->144 rounds half-up to 50', 50, TyRescaleChromeMetric(33, 96, 144));
end;

{ TCaptionButtonHoverGlyphTest }

procedure TCaptionButtonHoverGlyphTest.TestGlyphRenderedByDefault;
var
  Ctl: TTyStyleController;
  Btn: TCaptionButtonAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  CX, CY: Integer;
  DarkFound: Boolean;
  X, Y: Integer;
  Px: TBGRAPixel;
begin
  Ctl := TTyStyleController.Create(nil);
  Btn := TCaptionButtonAccess.Create(nil);
  Bmp := TBitmap.Create;
  try
    Ctl.LoadThemeCss(
      'TyCaptionButton { background: #FFFFFF; color: #000000; border-width: 0px; border-radius: 0px; }');
    Btn.Controller := Ctl;
    Btn.Kind := cbkClose;
    Btn.ShowGlyphOnHoverOnly := False;

    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(24, 24);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, 24, 24);
    Btn.SmokeRender(Bmp.Canvas, Rect(0, 0, 24, 24), 96);

    Reread := TBGRABitmap.Create(Bmp);
    try
      { Glyph is centered at 12x12 area (10px). Check 5x5 center for dark px }
      CX := 12;
      CY := 12;
      DarkFound := False;
      for X := CX - 5 to CX + 5 do
        for Y := CY - 5 to CY + 5 do
        begin
          Px := Reread.GetPixel(X, Y);
          if (Px.red < 128) or (Px.green < 128) or (Px.blue < 128) then
            DarkFound := True;
        end;
      AssertTrue('Default: glyph strokes should be visible', DarkFound);
    finally
      Reread.Free;
    end;
  finally
    Bmp.Free;
    Btn.Free;
    Ctl.Free;
  end;
end;

procedure TCaptionButtonHoverGlyphTest.TestNoGlyphWhenHoverOnlyAndNotHovered;
var
  Ctl: TTyStyleController;
  Btn: TCaptionButtonAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  CX, CY: Integer;
  DarkFound: Boolean;
  X, Y: Integer;
  Px: TBGRAPixel;
begin
  Ctl := TTyStyleController.Create(nil);
  Btn := TCaptionButtonAccess.Create(nil);
  Bmp := TBitmap.Create;
  try
    Ctl.LoadThemeCss(
      'TyCaptionButton { background: #FFFFFF; color: #000000; border-width: 0px; border-radius: 0px; }');
    Btn.Controller := Ctl;
    Btn.Kind := cbkClose;
    Btn.ShowGlyphOnHoverOnly := True;
    Btn.SetHover(False);  { explicitly not hovered }

    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(24, 24);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, 24, 24);
    Btn.SmokeRender(Bmp.Canvas, Rect(0, 0, 24, 24), 96);

    Reread := TBGRABitmap.Create(Bmp);
    try
      CX := 12;
      CY := 12;
      DarkFound := False;
      for X := CX - 5 to CX + 5 do
        for Y := CY - 5 to CY + 5 do
        begin
          Px := Reread.GetPixel(X, Y);
          if (Px.red < 128) or (Px.green < 128) or (Px.blue < 128) then
            DarkFound := True;
        end;
      AssertFalse('HoverOnly+not hovered: glyph must not appear', DarkFound);
    finally
      Reread.Free;
    end;
  finally
    Bmp.Free;
    Btn.Free;
    Ctl.Free;
  end;
end;

procedure TCaptionButtonHoverGlyphTest.TestGlyphRenderedWhenHoverOnlyAndHovered;
var
  Ctl: TTyStyleController;
  Btn: TCaptionButtonAccess;
  Bmp: TBitmap;
  Reread: TBGRABitmap;
  CX, CY: Integer;
  DarkFound: Boolean;
  X, Y: Integer;
  Px: TBGRAPixel;
begin
  Ctl := TTyStyleController.Create(nil);
  Btn := TCaptionButtonAccess.Create(nil);
  Bmp := TBitmap.Create;
  try
    Ctl.LoadThemeCss(
      'TyCaptionButton { background: #FFFFFF; color: #000000; border-width: 0px; border-radius: 0px; }' +
      'TyCaptionButton:hover { background: #FFFFFF; color: #000000; border-width: 0px; }');
    Btn.Controller := Ctl;
    Btn.Kind := cbkClose;
    Btn.ShowGlyphOnHoverOnly := True;
    Btn.SetHover(True);  { simulated hover }

    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(24, 24);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, 24, 24);
    Btn.SmokeRender(Bmp.Canvas, Rect(0, 0, 24, 24), 96);

    Reread := TBGRABitmap.Create(Bmp);
    try
      CX := 12;
      CY := 12;
      DarkFound := False;
      for X := CX - 5 to CX + 5 do
        for Y := CY - 5 to CY + 5 do
        begin
          Px := Reread.GetPixel(X, Y);
          if (Px.red < 128) or (Px.green < 128) or (Px.blue < 128) then
            DarkFound := True;
        end;
      AssertTrue('HoverOnly+hovered: glyph should appear', DarkFound);
    finally
      Reread.Free;
    end;
  finally
    Bmp.Free;
    Btn.Free;
    Ctl.Free;
  end;
end;

{ TTyFormTest }

procedure TTyFormTest.TestBorderlessFromBirth;
var F: TTyForm;
begin
  F := TTyForm.CreateNew(nil);
  try
    AssertTrue('born bsNone', F.BorderStyle = bsNone);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestStartsWithNoTitleBar;
var F: TTyFormAccess;
begin
  F := TTyFormAccess.CreateNew(nil);
  try
    AssertTrue('empty by default', F.TitleBar = nil);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestCreatingTitleBarAutoAssigns;
var
  F: TTyFormAccess;
  TB: TTyTitleBar;
begin
  { Creating a title bar owned by the form fires Notification(opInsert), which
    routes through SetTitleBar and auto-assigns it (Menu pattern). The test form is
    NOT csDesigning, so it also wires at runtime. }
  F := TTyFormAccess.CreateNew(nil);
  try
    TB := TTyTitleBar.Create(F);
    AssertTrue('auto-assigned', F.TitleBar = TB);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestFreeingTitleBarNilsProperty;
var
  F: TTyFormAccess;
  TB: TTyTitleBar;
begin
  { Freeing the associated bar fires Notification(opRemove), nilling the property. }
  F := TTyFormAccess.CreateNew(nil);
  try
    TB := TTyTitleBar.Create(F);
    AssertTrue('auto-assigned', F.TitleBar = TB);
    TB.Free;
    AssertTrue('nil after free', F.TitleBar = nil);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestApplyChromeThemeSetsColorFromToken;
var
  F: TTyFormAccess;
  Ctl: TTyStyleController;
begin
  { ApplyChromeTheme must resolve the TyForm token and drive the form Color
    (window backdrop / resize-ring color), not hard-code it. }
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.MakeTitleBar;  { associate a bar so the chrome block runs }
    Ctl.LoadThemeCss('TyForm { background: #123456; }');
    F.ApplyChromeTheme(Ctl);
    AssertEquals('form Color from TyForm token',
      Integer(RGBToColor($12, $34, $56)), Integer(F.Color));
  finally
    Ctl.Free;
    F.Free;
  end;
end;

procedure TTyFormTest.TestApplyChromeThemePropagatesController;
var
  F: TTyFormAccess;
  Ctl: TTyStyleController;
begin
  { ApplyChromeTheme must assign the SAME controller to every chrome
    sub-component, so the whole window chrome themes from one controller. }
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.MakeTitleBar;  { associate a bar so the chrome propagation runs }
    Ctl.LoadThemeCss('TyForm { background: #123456; }');
    F.ApplyChromeTheme(Ctl);
    AssertTrue('titlebar uses the passed controller', F.TB.Controller = Ctl);
    AssertTrue('min button uses the passed controller', F.TB.MinButton.Controller = Ctl);
    AssertTrue('max button uses the passed controller', F.TB.MaxButton.Controller = Ctl);
    AssertTrue('close button uses the passed controller', F.TB.CloseButton.Controller = Ctl);
  finally
    Ctl.Free;
    F.Free;
  end;
end;

procedure TTyFormTest.TestControllerPropertyThemesAndPropagates;
var
  F: TTyFormAccess;
  Ctl: TTyStyleController;
begin
  { Assigning the new published Controller property applies the theme (drives the form
    Color) AND propagates the controller to the chrome — i.e. it routes through
    ApplyChromeTheme, so the association is declarative (.lfm / Object Inspector). }
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.MakeTitleBar;
    Ctl.LoadThemeCss('TyForm { background: #123456; }');
    F.Controller := Ctl;
    AssertTrue('Controller property reads back', F.Controller = Ctl);
    AssertEquals('form Color themed from the controller',
      Integer(RGBToColor($12, $34, $56)), Integer(F.Color));
    AssertTrue('titlebar got the controller', F.TB.Controller = Ctl);
  finally
    Ctl.Free;
    F.Free;
  end;
end;

procedure TTyFormTest.TestFreeingControllerNilsProperty;
var
  F: TTyFormAccess;
  Ctl: TTyStyleController;
begin
  { Freeing the bound controller fires Notification(opRemove), nilling the property so the
    form never paints through a dangling controller. }
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.Controller := Ctl;
    AssertTrue('bound', F.Controller = Ctl);
    Ctl.Free;
    Ctl := nil;
    AssertTrue('nil after free', F.Controller = nil);
  finally
    Ctl.Free;
    F.Free;
  end;
end;

procedure TTyFormTest.TestTitleBarDragArmsViaEngine;
var F: TTyFormAccess;
begin
  { Pressing the title bar arms the engine's window-drag (FForm is the form itself).
    The bar is created owned by the form, so it auto-assigns + wires at runtime. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    { Press BELOW the top resize hot-zone (the top FBorderZone=6 px is now a top-edge
      resize zone, not drag) so this exercises the window-drag path. }
    TTitleBarAccess(F.TitleBar).InjectMouseDown(mbLeft, [], 10, 16);
    AssertTrue('engine drag armed via title bar', F.EngineDragging);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestTitleBarTopZoneDoesNotArmDrag;
var F: TTyFormAccess;
begin
  { A press in the top resize hot-zone (Y < FBorderZone) is a top-edge resize gesture, NOT a
    window drag (the native OS handoff is a no-op headless; the point is the drag path is
    bypassed). Default Resizable=True + not maximized, so the hot-zone is active. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    TTitleBarAccess(F.TitleBar).InjectMouseDown(mbLeft, [], 10, 2);
    AssertFalse('top hot-zone press must not arm a window drag', F.EngineDragging);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestTheResizeZoneFollowsTheFormsPPI;
{ The zone is 6 LOGICAL px. It was used as 6 device px wherever the form was, so at 175% the
  edge to grab was a little over half as deep as the one the design asked for -- on a screen
  where the pointer is no more precise. (ACTom/TyControls#2) }
var F: TTyFormAccess;
begin
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.Font.PixelsPerInch := 96;
    AssertEquals('at 96 PPI the zone is the number itself', 6, F.Engine.BorderZonePx);
    {$IFDEF LCLWin32}
    TTitleBarAccess(F.TitleBar).InjectMouseDown(mbLeft, [], 10, 8);
    AssertTrue('precondition: 8 px down is BELOW the zone at 96 PPI, so it drags the window',
      F.EngineDragging);
    {$ENDIF}
  finally
    F.Free;
  end;
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.Font.PixelsPerInch := 168;
    AssertEquals('at 168 PPI it is 6 logical px', MulDiv(6, 168, 96), F.Engine.BorderZonePx);
    {$IFDEF LCLWin32}
    TTitleBarAccess(F.TitleBar).InjectMouseDown(mbLeft, [], 10, 8);
    AssertFalse('8 px down is still ON the resize edge at 168 PPI', F.EngineDragging);
    {$ENDIF}
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestDblClickMaximizeToggles;
var F: TTyFormAccess;
begin
  { Double-clicking the title bar toggles the engine maximize state. Start maximized
    so ToggleMaximize takes the restore branch (no window handle needed headless). }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetEngineMaximized(True);
    TTitleBarAccess(F.TitleBar).InjectDblClick;
    AssertFalse('dbl-click toggled maximize off', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestResizableDefaultsTrue;
var F: TTyForm;
begin
  { The published Resizable defaults True — the borderless window is resizable (the fix). }
  F := TTyForm.CreateNew(nil);
  try
    AssertTrue('Resizable defaults True', F.Resizable);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestResizableRoundTrips;
var F: TTyForm;
begin
  F := TTyForm.CreateNew(nil);
  try
    F.Resizable := False;
    AssertFalse('reads back False', F.Resizable);
    F.Resizable := True;
    AssertTrue('reads back True', F.Resizable);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestResizableEdgePressStartsResize;
var F: TTyFormAccess;
begin
  { Resizable (default): a left-button press in the edge zone. SetBounds gives the form a
    known size so (2,50) lands in the left border zone.
      - Non-Windows: the engine's MANUAL BoundsRect-drag resize arms (FResizing=True).
      - Windows: the manual path is DISABLED (Phase B — native WS_THICKFRAME + WM_NCHITTEST
        own resize), so the engine must NOT arm; the OS drives resize via the NC subclass
        (not observable headlessly). ManualResizeEnabled returns False there. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.SetBounds(0, 0, 200, 100);
    F.InjectFormMouseDown(mbLeft, [], 2, 50);
    {$IFDEF WINDOWS}
    AssertFalse('Windows: manual engine resize disabled (native NC owns it)', F.EngineResizing);
    {$ELSE}
    AssertTrue('edge press started a resize', F.EngineResizing);
    {$ENDIF}
    F.InjectFormMouseUp(mbLeft, [], 2, 50);   // release so nothing lingers
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestNonResizableEdgePressDoesNotStartResize;
var F: TTyFormAccess;
begin
  { Resizable=False: the SAME edge press must NOT start a resize (gating via TyResizeHitFor). }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.SetBounds(0, 0, 200, 100);
    F.Resizable := False;
    F.InjectFormMouseDown(mbLeft, [], 2, 50);
    AssertFalse('edge press gated when not resizable', F.EngineResizing);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestNonResizableDisablesMaxButton;
var F: TTyFormAccess;
begin
  { Setting Resizable=False hides the title-bar max button (a fixed window can't maximize).
    SyncCaptionButtons uses ShowMaximize (Visible), not just Enabled, so the button is hidden. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    AssertTrue('max button visible while resizable', F.TB.MaxButton.Visible);
    F.Resizable := False;
    AssertFalse('max button hidden when not resizable', F.TB.MaxButton.Visible);
    F.Resizable := True;
    AssertTrue('max button visible again when resizable', F.TB.MaxButton.Visible);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestNonResizableGatesMaximize;
var F: TTyFormAccess;
begin
  { Resizable=False gates the double-click-maximize path (engine ToggleMaximize early-exits
    from the not-maximized state). Start NOT maximized; a dbl-click must leave it not maximized. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.Resizable := False;
    AssertFalse('precondition: not maximized', F.EngineMaximized);
    TTitleBarAccess(F.TitleBar).InjectDblClick;
    AssertFalse('maximize gated when not resizable', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestHiddenMaxButtonGatesTheDoubleClick;
var F: TTyFormAccess;
begin
  { ShowMaximize=False hides the button; the title-bar double-click must be refused too. On a
    native window the two are one fact -- no maximize box, no double-click maximize -- and the
    gate used to look at Resizable alone, so a window with its button hidden still maximized. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    TTitleBarAccess(F.TitleBar).InjectDblClick;
    AssertTrue('precondition: the double-click maximizes while the button shows', F.EngineMaximized);
    F.Engine.ToggleMaximize;
    AssertFalse('precondition: restored', F.EngineMaximized);
    F.TB.ShowMaximize := False;
    TTitleBarAccess(F.TitleBar).InjectDblClick;
    AssertFalse('double-click refused once the button is hidden', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestBorderIconsWithoutMaximizeGateTheDoubleClick;
var F: TTyFormAccess;
begin
  { The same through BorderIcons: no biMaximize, no button, no double-click maximize. This gap
    predates the bar switch. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.BorderIcons := [biSystemMenu, biMinimize];
    TTitleBarAccess(F.TitleBar).InjectDblClick;
    AssertFalse('double-click refused without biMaximize', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestHiddenMaxButtonStillRestoresAMaximizedWindow;
var F: TTyFormAccess;
begin
  { Hiding the button on an already-maximized window must not trap it: the double-click still
    restores. The gate refuses the way IN only, as it always did for Resizable=False. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    TTitleBarAccess(F.TitleBar).InjectDblClick;
    AssertTrue('precondition: maximized', F.EngineMaximized);
    F.TB.ShowMaximize := False;
    TTitleBarAccess(F.TitleBar).InjectDblClick;
    AssertFalse('restored despite the hidden button', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TTyFormTest.TestCanMaximizeIsTheButtonsPresence;
var F: TTyFormAccess;
begin
  { One answer for the gestures and the button: CanMaximize flips exactly when the caption
    button appears or disappears, for each of the three conditions. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    AssertTrue('default: yes', F.CanMaximize);
    AssertTrue('and the button shows', F.TB.MaxButton.Visible);
    F.Resizable := False;
    AssertFalse('fixed window: no', F.CanMaximize);
    AssertFalse('fixed window: button gone', F.TB.MaxButton.Visible);
    F.Resizable := True;
    F.BorderIcons := [biSystemMenu, biMinimize];
    AssertFalse('no biMaximize: no', F.CanMaximize);
    AssertFalse('no biMaximize: button gone', F.TB.MaxButton.Visible);
    F.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
    F.TB.ShowMaximize := False;
    AssertFalse('switch off: no', F.CanMaximize);
    AssertFalse('switch off: button gone', F.TB.MaxButton.Visible);
    F.TB.ShowMaximize := True;
    AssertTrue('all three back: yes', F.CanMaximize);
    AssertTrue('button back', F.TB.MaxButton.Visible);
  finally
    F.Free;
  end;
end;

{ TMaximizedChromeTest }

procedure TMaximizedChromeTest.TestMaximizedPressArmsDrag;
var F: TTyFormAccess;
begin
  { Bug #3, first half: a press on a MAXIMIZED title bar must arm the drag. It used to be
    dropped on the floor ("a maximized window has no position"), which is exactly why a
    maximized window could not be dragged at all. Driven through the real mouse entry point so
    the whole bar -> engine wiring is exercised; y=16 clears the top resize hot-zone. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(0, 0, 1000, 800);
    F.SetEngineMaximized(True);
    TTitleBarAccess(F.TitleBar).InjectMouseDown(mbLeft, [], 500, 16);
    AssertTrue('press on a maximized caption must arm the drag', F.EngineDragging);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestMaximizedDragRestoresUnderPointer;
var F: TTyFormAccess; Expect: TRect;
begin
  { Bug #3, second half: once the pointer actually travels, the window is torn loose — restored
    to its saved SIZE, placed so the pointer keeps its grip on the title bar — and the drag goes
    on from there. Cursor points are passed explicitly (the LCL handlers read Mouse.CursorPos,
    which no headless test can steer). }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(0, 0, 1000, 800);                       // the maximized geometry
    F.Engine.SavedBounds := Rect(120, 90, 520, 390);    // 400 x 300 to restore to
    F.SetEngineMaximized(True);
    F.Engine.TitleBarDragBegin(Point(500, 10));
    AssertTrue('precondition: the press armed the drag', F.EngineDragging);
    F.Engine.TitleBarDragUpdate(Point(560, 30));
    AssertFalse('the drag tore the window loose', F.EngineMaximized);
    Expect := TyRestoreDragBounds(Rect(0, 0, 1000, 800), Rect(120, 90, 520, 390), Point(560, 30));
    AssertEquals('restored width', 400, F.Width);
    AssertEquals('restored height', 300, F.Height);
    AssertEquals('restored left keeps the pointer grip', Expect.Left, F.Left);
    AssertTrue('max button back to the maximize glyph', F.TB.MaxButton.Kind = cbkMax);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestMaximizedClickBelowThresholdKeepsMaximized;
var F: TTyFormAccess;
begin
  { A click (or the first half of a double-click) on a maximized caption jiggles the pointer by
    a pixel or two. That must NOT restore the window, or double-click-to-restore would fight a
    spurious tear-loose. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(0, 0, 1000, 800);
    F.Engine.SavedBounds := Rect(120, 90, 520, 390);
    F.SetEngineMaximized(True);
    F.Engine.TitleBarDragBegin(Point(500, 10));
    F.Engine.TitleBarDragUpdate(Point(502, 11));
    AssertTrue('still maximized below the drag threshold', F.EngineMaximized);
    AssertEquals('window not moved', 1000, F.Width);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestTheDragThresholdIsLogicalPx;
{ How far the pointer may wander during a click before it counts as a drag: 4 LOGICAL px.
  As 4 device px it was a little over half of that at 175%, on a screen where a hand is no
  steadier -- so a double-click on a maximized caption tore the window loose instead of
  restoring it. (ACTom/TyControls#2) }

  function TornLooseBy(APPI, ATravel: Integer): Boolean;
  var F: TTyFormAccess;
  begin
    F := TTyFormAccess.CreateNew(nil);
    try
      F.MakeTitleBar;
      F.Font.PixelsPerInch := APPI;
      F.SetBounds(0, 0, 1000, 800);
      F.Engine.SavedBounds := Rect(120, 90, 520, 390);
      F.SetEngineMaximized(True);
      F.Engine.TitleBarDragBegin(Point(500, 10));
      F.Engine.TitleBarDragUpdate(Point(500 + ATravel, 10));
      Result := not F.EngineMaximized;
    finally
      F.Free;
    end;
  end;

begin
  AssertFalse('precondition: 4 px of travel is still a click at 96 PPI', TornLooseBy(96, 4));
  AssertTrue('precondition: 6 px is a drag there', TornLooseBy(96, 6));
  AssertFalse('6 px on a 168-PPI screen is 3.4 logical px: still a click',
    TornLooseBy(168, 6));
  AssertTrue('8 px is past the 7 the threshold comes to', TornLooseBy(168, 8));
end;

procedure TMaximizedChromeTest.TestNativeMaximizeAdoptedByChrome;
var F: TTyFormAccess;
begin
  { Bug #2: the window manager maximized the window itself (Aero Snap to the top edge, Win+Up,
    the taskbar menu) and the widgetset reports it here. The chrome must adopt that state —
    otherwise the window sits maximized with a "maximize" glyph that maximizes it AGAIN. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    AssertFalse('precondition: not maximized', F.EngineMaximized);
    F.InjectResizing(wsMaximized);
    AssertTrue('chrome adopted the OS maximize', F.EngineMaximized);
    AssertTrue('recorded as the window manager''s', F.Engine.NativeMaximized);
    AssertTrue('caption button shows restore', F.TB.MaxButton.Kind = cbkRestore);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestNativeRestoreClearsMaximized;
var F: TTyFormAccess;
begin
  { ..and the matching restore (Win+Down, dragging the snapped window off the top edge) must
    put the chrome back. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.InjectResizing(wsMaximized);
    F.InjectResizing(wsNormal);
    AssertFalse('chrome followed the OS restore', F.EngineMaximized);
    AssertFalse('native flag cleared', F.Engine.NativeMaximized);
    AssertTrue('caption button back to maximize', F.TB.MaxButton.Kind = cbkMax);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestMinimizeKeepsMaximizedState;
var F: TTyFormAccess;
begin
  { Minimizing a maximized window must not make the chrome forget it was maximized: Windows
    brings it back maximized, and a chrome that reset would show rounded corners + a maximize
    glyph on a full-screen window. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.InjectResizing(wsMaximized);
    F.InjectResizing(wsMinimized);
    AssertTrue('still maximized after a minimize', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestEngineMaximizeSurvivesRestoredReport;
var F: TTyFormAccess;
begin
  { The engine's OWN maximize is a plain work-area SetBounds, so the widgetset reports every
    resize it causes as "restored". Honouring those reports would cancel the maximize the
    instant it happened — only a maximize the OS itself owns may be cleared this way. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetEngineMaximized(True);      // engine (work-area) maximize: not the OS's
    F.InjectResizing(wsNormal);
    AssertTrue('engine maximize not cancelled by a restored report', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestNativeMaximizeRestoresThroughWindowState;
var F: TTyFormAccess;
begin
  { The restore button on an OS-maximized window must go back THROUGH the OS (which holds the
    restore rect), not through the engine's saved bounds — those belong to a maximize that
    never happened. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.WindowState := wsMaximized;    // as the widgetset would have left it
    F.InjectResizing(wsMaximized);
    AssertTrue('precondition: chrome adopted the OS maximize', F.EngineMaximized);
    F.Engine.ToggleMaximize;         // the caption button / double-click path
    AssertFalse('no longer maximized', F.EngineMaximized);
    AssertFalse('native flag cleared', F.Engine.NativeMaximized);
    AssertEquals('restored through the window state', Ord(wsNormal), Ord(F.WindowState));
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestDesigningIgnoresWindowStateReport;
var F: TTyFormAccess;
begin
  { The designer must never drive the live chrome (it would square the corners of the design
    surface and poke the IDE's window). }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.SetDesigning(True, False);
    F.InjectResizing(wsMaximized);
    AssertFalse('design surface state left alone', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.CountShow(Sender: TObject);
begin
  Inc(FShows);
end;

procedure TMaximizedChromeTest.TestStreamedMaximizedStateIsAdoptedOnFirstShow;
var
  F: TTyFormAccess;
  want: TRect;
begin
  { A designer-set WindowState = wsMaximized used to reach the widgetset untouched, as
    ShowWindow(SW_SHOWMAXIMIZED) on a borderless WS_POPUP: the whole monitor, taskbar
    included, on Windows; ignored outright by GTK/Qt window managers; and the chrome never
    heard of it either way. The first show now hands it to the engine's own work-area
    maximize -- through the real entry, DoShow -- and takes it away from the widgetset. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(10, 10, 400, 300);
    F.WindowState := wsMaximized;      // what the .lfm streams, or code sets before Show
    F.InjectDoShow;
    AssertTrue('engine maximized by the first show', F.EngineMaximized);
    AssertFalse('the engine''s own maximize, not the window manager''s', F.Engine.NativeMaximized);
    AssertEquals('state handed off: the widgetset must not maximize a popup',
      Ord(wsNormal), Ord(F.WindowState));
    want := TyMaximizedBounds(Screen.WorkAreaRect);
    AssertTrue(Format('bounds fill the work area (got %d,%d %dx%d; want %d,%d %dx%d)',
      [F.Left, F.Top, F.Width, F.Height,
       want.Left, want.Top, want.Right - want.Left, want.Bottom - want.Top]),
      (F.Left = want.Left) and (F.Top = want.Top)
      and (F.Width = want.Right - want.Left) and (F.Height = want.Bottom - want.Top));
    AssertTrue('caption button shows restore', F.TB.MaxButton.Kind = cbkRestore);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestAdoptionPrecedesInheritedDoShow;
var F: TTyFormAccess;
begin
  { The hand-off happens BEFORE inherited DoShow. TCustomForm.DoShow skips OnShow on a FIRST
    show that is still maximized (customform.inc:1003) and leaves it to a later resize pass;
    normalised first, OnShow fires here, once, like any other form's, and already sees the
    maximized bounds. The "first show" flag is raised only by the streaming constructor
    (TCustomForm.Create, not CreateNew) -- which is how every designed form is built, and why
    this test builds its form that way: on a CreateNew form the flag is never set and the
    order is invisible (the first version of this assertion sat on a CreateNew form and
    stayed green with the call moved after inherited). }
  F := TTyFormAccess.Create(nil);    // no .lfm resource: RequireDerivedFormResource is off
  try
    F.MakeTitleBar;
    F.SetBounds(10, 10, 400, 300);
    F.OnShow := @CountShow;
    FShows := 0;
    F.WindowState := wsMaximized;
    F.InjectDoShow;
    AssertTrue('precondition: adopted', F.EngineMaximized);
    AssertEquals('OnShow fired once, on this show, not deferred', 1, FShows);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestAdoptedMaximizeRestoresToTheDesignedBounds;
var F: TTyFormAccess;
begin
  { The reason to go through the engine rather than the OS: it remembers where to go back to.
    A window the OS showed maximized from the start had no normal-sized rect on record. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(10, 10, 400, 300);
    F.WindowState := wsMaximized;
    F.InjectDoShow;
    F.Engine.ToggleMaximize;           // the caption button / the title-bar double-click
    AssertFalse('restored', F.EngineMaximized);
    AssertEquals('left', 10, F.Left);
    AssertEquals('top', 10, F.Top);
    AssertEquals('width', 400, F.Width);
    AssertEquals('height', 300, F.Height);
    AssertTrue('caption button back to maximize', F.TB.MaxButton.Kind = cbkMax);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestNormalWindowStateShowsAsDesigned;
var F: TTyFormAccess;
begin
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(10, 10, 400, 300);
    F.InjectDoShow;
    AssertFalse('a normal window is not maximized by its show', F.EngineMaximized);
    AssertEquals('width untouched', 400, F.Width);
    AssertEquals('height untouched', 300, F.Height);
    AssertEquals('state untouched', Ord(wsNormal), Ord(F.WindowState));
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestDesignSurfaceKeepsTheStreamedWindowState;
var F: TTyFormAccess;
begin
  { At design time the value is the user's: the Object Inspector shows it and the .lfm saves
    it. Normalising it there would drop the setting on the next save; maximizing would take
    the IDE's design surface with it. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetDesigning(True, False);
    F.WindowState := wsMaximized;
    F.InjectDoShow;
    AssertEquals('streamed value kept for the OI and the .lfm', Ord(wsMaximized), Ord(F.WindowState));
    AssertFalse('design surface not maximized', F.EngineMaximized);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestFixedWindowIsNotMaximizedByItsWindowState;
var F: TTyFormAccess;
begin
  { Resizable=False means "cannot maximize" everywhere else -- the button is hidden, the
    double-click is refused -- so a streamed wsMaximized gets the same answer. It is still
    normalised: left alone, the widgetset would maximize the fixed window behind the chrome. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.Resizable := False;
    F.SetBounds(10, 10, 400, 300);
    F.WindowState := wsMaximized;
    F.InjectDoShow;
    AssertFalse('fixed window stays unmaximized', F.EngineMaximized);
    AssertEquals('and the widgetset is not asked to either', Ord(wsNormal), Ord(F.WindowState));
    AssertEquals('width untouched', 400, F.Width);
  finally
    F.Free;
  end;
end;

procedure TMaximizedChromeTest.TestReshowingAMaximizedFormKeepsItsRestoreRect;
var
  F: TTyFormAccess;
  saved: TRect;
begin
  { DoShow re-fires on every hide/show. A form hidden while engine-maximized and shown again
    with WindowState set back to wsMaximized must not maximize again from its maximized
    bounds: that would overwrite the saved rect with the work area -- maximized but not
    restorable, the very defect SyncNativeMaximized guards against on the OS side. }
  F := TTyFormAccess.CreateNew(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(10, 10, 400, 300);
    F.WindowState := wsMaximized;
    F.InjectDoShow;
    saved := F.Engine.SavedBounds;
    F.WindowState := wsMaximized;      // set again while hidden, then shown again
    F.InjectDoShow;
    AssertTrue('still maximized', F.EngineMaximized);
    AssertEquals('restore rect not overwritten: left', saved.Left, F.Engine.SavedBounds.Left);
    AssertEquals('restore rect not overwritten: width', 400,
      F.Engine.SavedBounds.Right - F.Engine.SavedBounds.Left);
  finally
    F.Free;
  end;
end;

{ TTyFormBackdropTest }

function TTyFormBackdropTest.GreenThemePath: string;
begin
  // Same repo-relative resolution the golden tests use (test.themes.pas): the exe runs
  // from tests/, so the themes dir is one level up. Loading via the file sets the theme
  // base dir so url(assets/background.jpg) resolves to a real, loadable image.
  Result := ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'themes' + PathDelim + 'green.tycss';
end;

procedure TTyFormBackdropTest.TestRebuildBackdropBuildsWithoutPaint;
var F: TTyFormAccess; Ctl: TTyStyleController;
begin
  if not FileExists(GreenThemePath) then
  begin
    AssertTrue('green.tycss not found — skipping backdrop build test', True);
    Exit;
  end;
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.SetBounds(0, 0, 320, 240);   // a client size to snapshot (no handle / no paint)
    Ctl.ThemeFile := GreenThemePath;
    F.ApplyChromeTheme(Ctl);       // arms FController + FGlassBlurLogical; also calls RebuildBackdrop
    F.CallRebuildBackdrop;         // explicit: prove the snapshot builds with NO WM_PAINT
    AssertTrue('image theme builds FSharpBackdrop without a paint cycle',
      F.SharpBackdrop <> nil);
  finally
    Ctl.Free;
    F.Free;
  end;
end;

procedure TTyFormBackdropTest.TestRebuildBackdropMatchesClientSize;
var F: TTyFormAccess; Ctl: TTyStyleController;
begin
  if not FileExists(GreenThemePath) then
  begin
    AssertTrue('green.tycss not found — skipping backdrop size test', True);
    Exit;
  end;
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.SetBounds(0, 0, 320, 240);
    Ctl.ThemeFile := GreenThemePath;
    F.ApplyChromeTheme(Ctl);
    F.CallRebuildBackdrop;
    AssertTrue('backdrop exists', F.SharpBackdrop <> nil);
    AssertEquals('backdrop width = client width', F.ClientWidth, F.SharpBackdrop.Width);
    AssertEquals('backdrop height = client height', F.ClientHeight, F.SharpBackdrop.Height);
  finally
    Ctl.Free;
    F.Free;
  end;
end;

procedure NeedWidgetSet; forward;   { a real window: see its definition further down }

{ The screen the form is on reports AScale, through the platform facade: the form's own canvas
  answers it, a painter with no canvas does not -- as on Cocoa. 1 leaves the platform alone. }
procedure ScreenScale(AScale: Integer);
begin
  TyResetTestPlatform;
  if AScale <= 1 then Exit;
  TyTestPlatform.Active := True;
  TyTestPlatform.DeviceScale := AScale;
end;

function TTyFormBackdropTest.ImageForm(AScale: Integer; out ACtl: TTyStyleController): TForm;
var
  f: TTyFormAccess;
begin
  f := TTyFormAccess.CreateNew(nil);
  ACtl := TTyStyleController.Create(nil);
  f.SetBounds(0, 0, 320, 240);
  ACtl.ThemeFile := GreenThemePath;
  ScreenScale(AScale);
  try
    f.ApplyChromeTheme(ACtl);
    f.CallRebuildBackdrop;
  finally
    TyResetTestPlatform;
  end;
  Result := f;
end;

const
  { Mean channel distance under which a backdrop averaged down 2:1 is the S = 1 one. Measured
    (2026-10-18, green theme, 320 x 240): the sharp photo 1.77 apart (resampling); the frost 0.32,
    and 2.97 with the blur left at the layout radius on the 2x photo. }
  CSharpApart = 3.0;
  CFrostApart = 1.0;

{ Mean channel distance between A and B, of the same size. }
function MeanApart(A, B: TBGRABitmap): Double;
var
  x, y, r, g, bl: Integer;
  pa, pb: TBGRAPixel;
  sum: Int64;
begin
  if (A.Width <> B.Width) or (A.Height <> B.Height) then Exit(255);
  sum := 0;
  for y := 0 to A.Height - 1 do
    for x := 0 to A.Width - 1 do
    begin
      pa := A.GetPixel(x, y);
      pb := B.GetPixel(x, y);
      r := pa.red; r := Abs(r - pb.red);
      g := pa.green; g := Abs(g - pb.green);
      bl := pa.blue; bl := Abs(bl - pb.blue);
      Inc(sum, r + g + bl);
    end;
  Result := sum / (3.0 * A.Width * A.Height);
end;

procedure TTyFormBackdropTest.TestBackdropAtScaleTwoIsRasterSized;
var
  f: TTyFormAccess;
  ctl: TTyStyleController;
begin
  if not FileExists(GreenThemePath) then begin AssertTrue('green.tycss not found', True); Exit; end;
  f := TTyFormAccess(ImageForm(2, ctl));
  try
    AssertTrue('backdrop exists', f.SharpBackdrop <> nil);
    AssertEquals('sharp: twice the client width', 2 * f.ClientWidth, f.SharpBackdrop.Width);
    AssertEquals('sharp: twice the client height', 2 * f.ClientHeight, f.SharpBackdrop.Height);
    AssertTrue('the green theme has glass', f.BlurredBackdrop <> nil);
    AssertEquals('blurred: twice the client width', 2 * f.ClientWidth, f.BlurredBackdrop.Width);
  finally
    f.Free;
    ctl.Free;
  end;
end;

procedure TTyFormBackdropTest.TestBackdropFollowsScaleChange;
var
  f: TTyFormAccess;
  ctl: TTyStyleController;
begin
  { Review Focus 1: a window moved from a Retina screen to a plain one. }
  if not FileExists(GreenThemePath) then begin AssertTrue('green.tycss not found', True); Exit; end;
  f := TTyFormAccess(ImageForm(2, ctl));
  try
    f.CallRebuildBackdrop;   // now at S = 1
    AssertEquals('rebuilt at the layout width', f.ClientWidth, f.SharpBackdrop.Width);
    AssertEquals('the blurred one too', f.ClientWidth, f.BlurredBackdrop.Width);
    ScreenScale(2);
    try
      f.CallRebuildBackdrop;
    finally
      TyResetTestPlatform;
    end;
    AssertEquals('and back at the raster width', 2 * f.ClientWidth, f.SharpBackdrop.Width);
  finally
    f.Free;
    ctl.Free;
  end;
end;

procedure TTyFormBackdropTest.TestBackdropsAtScaleTwoAreTheScaleOnePictures;
var
  f1, f2: TTyFormAccess;
  c1, c2: TTyStyleController;
  half: TBGRABitmap;
  sharp, blurred: Double;
begin
  { Averaged down 2:1 the S = 2 backdrops are the S = 1 ones, up to resampling. A blur left at
    the layout radius on the 2x photo is half as wide: the frost shows twice the detail. }
  if not FileExists(GreenThemePath) then begin AssertTrue('green.tycss not found', True); Exit; end;
  f2 := TTyFormAccess(ImageForm(2, c2));
  f1 := TTyFormAccess(ImageForm(1, c1));
  try
    half := TyHalve(f2.SharpBackdrop);
    try
      sharp := MeanApart(half, f1.SharpBackdrop);
    finally
      half.Free;
    end;
    half := TyHalve(f2.BlurredBackdrop);
    try
      blurred := MeanApart(half, f1.BlurredBackdrop);
    finally
      half.Free;
    end;
    AssertTrue(Format('the sharp photo (mean %.2f apart)', [sharp]), sharp < CSharpApart);
    AssertTrue(Format('the frost (mean %.2f apart)', [blurred]), blurred < CFrostApart);
  finally
    f1.Free;
    c1.Free;
    f2.Free;
    c2.Free;
  end;
end;

function TTyFormBackdropTest.PaintOnImageForm(AClass: TControlClass; AScale: Integer): TBGRABitmap;
var
  f: TTyFormAccess;
  ctl: TTyStyleController;
  c: TControl;
begin
  NeedWidgetSet;
  f := TTyFormAccess.CreateNew(nil);
  ctl := TTyStyleController.Create(nil);
  try
    f.SetBounds(0, 0, 320, 240);
    ctl.ThemeFile := GreenThemePath;
    f.ApplyChromeTheme(ctl);
    c := AClass.Create(f);
    c.Parent := f;
    c.SetBounds(37, 41, 180, 70);
    TTyCustomControl(c).Controller := ctl;   // the control's own theme: the form's is chrome only
    { The backdrop is sampled at the control's place on the form: both need handles. }
    f.HandleNeeded;
    if c is TWinControl then TWinControl(c).HandleNeeded;
    ScreenScale(AScale);
    try
      f.CallRebuildBackdrop;
    finally
      TyResetTestPlatform;
    end;
    Result := TyPaintOwnSurface(c, AScale);
  finally
    f.Free;
    ctl.Free;
  end;
end;

procedure TTyFormBackdropTest.CheckImageThemeControl(const AName: string; AClass: TControlClass);
var
  a, half, b: TBGRABitmap;
  ink, blocks: Integer;
begin
  if not FileExists(GreenThemePath) then begin AssertTrue('green.tycss not found', True); Exit; end;
  a := PaintOnImageForm(AClass, 2);
  b := nil;
  half := nil;
  try
    half := TyHalve(a);
    b := PaintOnImageForm(AClass, 1);
    ink := TyInkMismatch(half, b);
    blocks := TyBlockMismatch(half, b);
    if GetEnvironmentVariable('TY_SWEEP_DIR') <> '' then
    begin
      half.SaveToFile(IncludeTrailingPathDelimiter(GetEnvironmentVariable('TY_SWEEP_DIR')) +
        AName + '-image-s2.png');
      b.SaveToFile(IncludeTrailingPathDelimiter(GetEnvironmentVariable('TY_SWEEP_DIR')) +
        AName + '-image-ref.png');
    end;
    AssertTrue(Format('%s on an image form draws at the device scale (ink %d, blocks %d)',
      [AName, ink, blocks]), ink + blocks <= CMaxMismatch);
  finally
    a.Free;
    half.Free;
    b.Free;
  end;
end;

procedure TTyFormBackdropTest.TestImageThemePanelAtScaleTwo;
begin
  CheckImageThemeControl('TTyPanel', TTyPanel);
end;

procedure TTyFormBackdropTest.TestImageThemeGlassEditAtScaleTwo;
begin
  CheckImageThemeControl('TTyEdit', TTyEdit);
end;

procedure TTyFormBackdropTest.TestNonImageThemeHasNoBackdrop;
var F: TTyFormAccess; Ctl: TTyStyleController;
begin
  // A solid (non-image) theme must leave NO backdrop — RebuildBackdrop frees + clears it.
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.SetBounds(0, 0, 320, 240);
    Ctl.LoadThemeCss('TyForm { background: #123456; }');
    F.ApplyChromeTheme(Ctl);
    F.CallRebuildBackdrop;
    AssertTrue('solid theme leaves no photo backdrop', F.SharpBackdrop = nil);
  finally
    Ctl.Free;
    F.Free;
  end;
end;

{ TTyMenuFormTest }

procedure TTyMenuFormTest.ItemClick(Sender: TObject);
begin
  FFired := True;
end;

procedure TTyMenuFormTest.TestPrimaryMenuBarDispatchesShortcut;
var
  frm: TTyFormAccess;
  bar: TTyMenuBar;
  mm: TMainMenu;
  it: TMenuItem;
begin
  FFired := False;
  { Not owned by the form: one that is would be taken out of Form.Menu and serve its shortcuts
    on its own (#78), and this would pass without the MenuBar doing anything. }
  mm := TMainMenu.Create(nil);
  frm := TTyFormAccess.CreateNew(nil);
  try
    it := TMenuItem.Create(mm);
    it.Caption := 'Save';
    it.ShortCut := ShortCut(Ord('S'), [ssAlt]);   // Alt -> deterministic via KeyData
    it.OnClick := @ItemClick;
    mm.Items.Add(it);
    bar := TTyMenuBar.Create(frm);
    bar.Parent := frm;
    bar.Menu := mm;
    AssertFalse('setup: nothing routes Alt+S before the MenuBar is set',
      frm.TestIsShortCut(Ord('S'), [ssAlt]));
    frm.MenuBar := bar;                           // designate the primary menu bar
    AssertTrue('form routes Alt+S to the menu', frm.TestIsShortCut(Ord('S'), [ssAlt]));
    AssertTrue('item OnClick fired', FFired);
  finally
    frm.Free;
    mm.Free;
  end;
end;

procedure TTyMenuFormTest.TestMenuBarAssociationAndFreeNotification;
var
  frm: TTyFormAccess;
  bar: TTyMenuBar;
begin
  { Assigning MenuBar stores the reference; freeing the bar nils it (FreeNotification). }
  frm := TTyFormAccess.CreateNew(nil);
  try
    bar := TTyMenuBar.Create(frm);
    bar.Parent := frm;
    frm.MenuBar := bar;
    AssertTrue('MenuBar stored', frm.MenuBar = bar);
    bar.Free;
    AssertTrue('MenuBar nilled after the bar is freed', frm.MenuBar = nil);
  finally
    frm.Free;
  end;
end;

procedure TTyMenuFormTest.TestNoMenuBarLeavesShortcutToInherited;
var
  frm: TTyFormAccess;
begin
  { With no MenuBar associated, the override must fall through to inherited and not
    consume the key (no menu => nothing matches). }
  frm := TTyFormAccess.CreateNew(nil);
  try
    AssertFalse('unconsumed with no menu bar', frm.TestIsShortCut(Ord('S'), [ssAlt]));
  finally
    frm.Free;
  end;
end;

{$IFDEF LCLCocoa}
procedure TTyMenuFormTest.TestCocoaMainMenuAssignedAfterMenuBar;
var
  frm: TTyFormAccess;
  bar: TTyMenuBar;
  mm: TMainMenu;
begin
  frm := TTyFormAccess.CreateNew(nil);
  mm := TMainMenu.Create(nil);  // no owner to auto-assign it to Form.Menu
  try
    bar := TTyMenuBar.Create(frm);
    bar.Parent := frm;
    frm.MenuBar := bar;
    bar.Menu := mm;
    AssertTrue('Cocoa takes the application menu from Form.Menu', frm.Menu = mm);
  finally
    frm.Free;
    mm.Free;
  end;
end;

procedure TTyMenuFormTest.TestCocoaMainMenuReplacedWhileMenuBarAssociated;
var
  frm: TTyFormAccess;
  bar: TTyMenuBar;
  first, second: TMainMenu;
begin
  frm := TTyFormAccess.CreateNew(nil);
  first := TMainMenu.Create(nil);
  second := TMainMenu.Create(nil);
  try
    bar := TTyMenuBar.Create(frm);
    bar.Parent := frm;
    bar.Menu := first;
    frm.MenuBar := bar;
    AssertTrue('setup: the first menu is linked to the form', frm.Menu = first);
    bar.Menu := second;
    AssertTrue('Cocoa follows the replacement application menu', frm.Menu = second);
    bar.Menu := nil;
    AssertTrue('clearing the associated menu clears the form menu', frm.Menu = nil);
  finally
    frm.Free;
    first.Free;
    second.Free;
  end;
end;

procedure TTyMenuFormTest.TestCocoaEmptyMenuBarKeepsExplicitFormMenu;
var
  frm: TTyFormAccess;
  bar: TTyMenuBar;
  mm: TMainMenu;
begin
  frm := TTyFormAccess.CreateNew(nil);
  mm := TMainMenu.Create(nil);
  try
    frm.Menu := mm;
    bar := TTyMenuBar.Create(frm);
    bar.Parent := frm;
    frm.MenuBar := bar;
    AssertTrue('an empty bar leaves the existing application menu installed', frm.Menu = mm);
  finally
    frm.Free;
    mm.Free;
  end;
end;
{$ENDIF}

{$IFDEF LCLWin32}
function Win32GetMenu(AWnd: THandle): THandle; stdcall; external 'user32' name 'GetMenu';
{$ENDIF}

{ #78. A TMainMenu in Form.Menu became a native Windows menu bar on the window. The window has no
  non-client strip to show it in -- the title bar is ours and the client covers the top -- so it
  was invisible until LCL redrew it (DrawMenuBar, on any menu item change, such as the ones
  opening a TTyMenuBar dropdown makes): then Windows painted it over the form's own pixels,
  below the title bar, unclickable, until the next repaint wiped it. Form.Menu is set by LCL
  itself when a TMainMenu owned by the form is created at run time, and by the designer when one
  is dropped on the form. Such a menu is now taken out of Form.Menu and still serves its
  shortcuts; one assigned in code once the window is up is kept off the window. }
procedure TTyMenuFormTest.TestTheWindowNeverCarriesANativeMenu;
var
  frm: TTyFormAccess;
  mm, later: TMainMenu;
  it: TMenuItem;
  h: Integer;
begin
  {$IFDEF LCLWin32}
  NeedWidgetSet;
  FFired := False;
  later := nil;
  frm := TTyFormAccess.CreateNew(nil);
  try
    frm.MakeTitleBar;
    frm.SetBounds(120, 120, 420, 300);
    mm := TMainMenu.Create(frm);
    it := TMenuItem.Create(mm);
    it.Caption := 'Save';
    it.ShortCut := ShortCut(Ord('S'), [ssAlt]);
    it.OnClick := @ItemClick;
    mm.Items.Add(it);
    AssertTrue('the form''s own new menu is taken out of Form.Menu', frm.Menu = nil);

    frm.Show;
    Application.ProcessMessages;
    AssertEquals('no native menu on the shown window', 0, Integer(Win32GetMenu(frm.Handle)));
    it.Enabled := False;                     { a menu item change: LCL redraws the menu bar }
    it.Enabled := True;
    Application.ProcessMessages;
    AssertEquals('nor after LCL redraws the menu bar', 0, Integer(Win32GetMenu(frm.Handle)));
    AssertTrue('the menu still serves its shortcuts, with no MenuBar set',
      frm.TestIsShortCut(Ord('S'), [ssAlt]));
    AssertTrue('item OnClick fired', FFired);

    h := frm.Height;
    later := TMainMenu.Create(nil);
    later.Items.Add(TMenuItem.Create(later));
    later.Items[0].Caption := 'Later';
    frm.Menu := later;                       { assigned in code to a window that is already up }
    Application.ProcessMessages;
    AssertEquals('nor when a menu is assigned later', 0, Integer(Win32GetMenu(frm.Handle)));
    AssertEquals('and the window keeps its height', h, frm.Height);
  finally
    frm.Free;
    later.Free;
  end;
  {$ENDIF}
end;

{ #78. LCL sizes a window whose Form.Menu is set as one with a menu bar, so a TTyForm with a menu
  in Form.Menu came up a menu bar's height (20 px at 100 %) taller than the same form without:
  whether LCL put it there (a menu owned by the form, created at run time -- the designer's
  dropped menu streams in the same way) or code did before the window existed. }
procedure TTyMenuFormTest.TestAFormWithAMenuComesUpItsDesignedSize;
var
  plain, owned, assigned: TTyFormAccess;
  mm, mm2: TMainMenu;
begin
  {$IFDEF LCLWin32}
  NeedWidgetSet;
  mm2 := nil;
  plain := TTyFormAccess.CreateNew(nil);
  owned := TTyFormAccess.CreateNew(nil);
  assigned := TTyFormAccess.CreateNew(nil);
  try
    plain.MakeTitleBar;
    owned.MakeTitleBar;
    assigned.MakeTitleBar;
    plain.SetBounds(100, 100, 420, 300);
    owned.SetBounds(560, 100, 420, 300);
    assigned.SetBounds(100, 450, 420, 300);
    mm := TMainMenu.Create(owned);
    mm.Items.Add(TMenuItem.Create(mm));
    mm.Items[0].Caption := 'File';
    mm2 := TMainMenu.Create(nil);
    mm2.Items.Add(TMenuItem.Create(mm2));
    mm2.Items[0].Caption := 'File';
    assigned.Menu := mm2;
    plain.Show;
    owned.Show;
    assigned.Show;
    Application.ProcessMessages;
    AssertEquals('owned: Height', plain.Height, owned.Height);
    AssertEquals('owned: ClientHeight', plain.ClientHeight, owned.ClientHeight);
    AssertEquals('owned: Width', plain.Width, owned.Width);
    AssertEquals('assigned: Height', plain.Height, assigned.Height);
    AssertEquals('assigned: ClientHeight', plain.ClientHeight, assigned.ClientHeight);
    AssertTrue('assigned: taken out of Form.Menu', assigned.Menu = nil);
    AssertEquals('assigned: no native menu', 0, Integer(Win32GetMenu(assigned.Handle)));
  finally
    assigned.Free;
    owned.Free;
    plain.Free;
    mm2.Free;
  end;
  {$ENDIF}
end;

{ #78. The designer made a TMainMenu dropped on a TTyForm its Form.Menu and wrote Menu = ... to
  the .lfm, which then put the menu bar on the window at run time. MenuBar is the TTyForm way. }
procedure TTyMenuFormTest.TestTheDesignerDoesNotMakeANewMainMenuTheFormMenu;
var
  frm: TTyFormAccess;
  mm, saved: TMainMenu;
begin
  NeedWidgetSet;
  saved := TMainMenu.Create(nil);
  frm := TTyFormAccess.CreateNew(nil);
  try
    frm.ForceDesigning(True);
    mm := TMainMenu.Create(frm);
    AssertTrue('setup: the menu is the form''s', mm.Owner = frm);
    AssertTrue('a dropped menu is not made the Form.Menu', frm.Menu = nil);
    { a form saved with Menu = ... keeps it in the designer: nothing rewrites the .lfm behind
      the developer's back }
    frm.Menu := saved;
    frm.HandleNeeded;
    AssertTrue('a Menu the form was saved with stays in the designer', frm.Menu = saved);
    frm.Menu := nil;
    frm.ForceDesigning(False);
  finally
    frm.Free;
    saved.Free;
  end;
end;

{ TFormBorderStyleTest }

procedure TFormBorderStyleTest.TestDefaultIsNone;
var f: TTyForm;
begin
  f := TTyForm.CreateNew(nil);
  try AssertTrue('default bsNone', f.BorderStyle = bsNone);
  finally f.Free; end;
end;

procedure TFormBorderStyleTest.TestAssignSizeableKeepsTheWindowBorderless;
var f: TTyForm;
begin
  f := TTyForm.CreateNew(nil);
  try
    f.BorderStyle := bsSizeable;
    AssertTrue('#486: the style asked for reads back', f.BorderStyle = bsSizeable);
    AssertTrue('the window itself stays bsNone', TCustomForm(f).BorderStyle = bsNone);
  finally f.Free; end;
end;

{ TTitleBarSwitchesTest }

procedure TTitleBarSwitchesTest.TestDefaultsAllVisible;
var bar: TTyTitleBar;
begin
  bar := TTyTitleBar.Create(nil);
  try
    AssertTrue('min default', bar.ShowMinimize);
    AssertTrue('max default', bar.ShowMaximize);
    AssertTrue('close default', bar.ShowClose);
  finally bar.Free; end;
end;

procedure TTitleBarSwitchesTest.TestHideMinimize;
var bar: TTyTitleBar;
begin
  bar := TTyTitleBar.Create(nil);
  try
    bar.ShowMinimize := False;
    AssertFalse('min hidden', bar.MinButton.Visible);
    AssertTrue('max still', bar.MaxButton.Visible);
  finally bar.Free; end;
end;

procedure TTitleBarSwitchesTest.TestHideMaximize;
var bar: TTyTitleBar;
begin
  bar := TTyTitleBar.Create(nil);
  try
    bar.ShowMaximize := False;
    AssertFalse('max hidden', bar.MaxButton.Visible);
  finally bar.Free; end;
end;

procedure TTitleBarSwitchesTest.TestHideClose;
var bar: TTyTitleBar;
begin
  bar := TTyTitleBar.Create(nil);
  try
    bar.ShowClose := False;
    AssertFalse('close hidden', bar.CloseButton.Visible);
  finally bar.Free; end;
end;

{ TCaptionButtonsTest }

procedure TCaptionButtonsTest.TestAllIconsResizable;
begin
  AssertTrue('all three when all icons + resizable',
    TyResolveCaptionButtons([biSystemMenu, biMinimize, biMaximize], True)
      = [cbfMinimize, cbfMaximize, cbfClose]);
end;

procedure TCaptionButtonsTest.TestMaximizeNeedsResizable;
begin
  AssertTrue('no max when not resizable, even with biMaximize',
    TyResolveCaptionButtons([biSystemMenu, biMinimize, biMaximize], False)
      = [cbfMinimize, cbfClose]);
end;

procedure TCaptionButtonsTest.TestEmptyIconsNoButtons;
begin
  AssertTrue('empty icons -> no buttons',
    TyResolveCaptionButtons([], True) = []);
end;

procedure TCaptionButtonsTest.TestCloseOnly;
begin
  AssertTrue('systemmenu only -> close only',
    TyResolveCaptionButtons([biSystemMenu], True) = [cbfClose]);
end;

procedure TCaptionButtonsTest.TestMinCloseNoMaxIcon;
begin
  AssertTrue('min+close, no maximize icon -> no max even if resizable',
    TyResolveCaptionButtons([biSystemMenu, biMinimize], True)
      = [cbfMinimize, cbfClose]);
end;

{ TFormDrivesBarTest }

function TFormDrivesBarTest.MakeFormWithBar: TTyForm;
var f: TTyFormAccess;
begin
  f := TTyFormAccess.CreateNew(nil);
  f.SetDesigning(True, False);            // avoid arming the runtime engine (no Monitor/handle)
  TTyTitleBar.Create(f);                  // Owner = the form; auto-assigns via Notification
  Result := f;
end;

procedure TFormDrivesBarTest.TestBorderIconsHideMinimize;
var f: TTyForm;
begin
  f := MakeFormWithBar;
  try
    f.BorderIcons := [biSystemMenu, biMaximize];   // no biMinimize
    AssertFalse('min hidden', f.TitleBar.MinButton.Visible);
    AssertTrue('max shown', f.TitleBar.MaxButton.Visible);
    AssertTrue('close shown', f.TitleBar.CloseButton.Visible);
  finally f.Free; end;
end;

procedure TFormDrivesBarTest.TestCloseOnly;
var f: TTyForm;
begin
  f := MakeFormWithBar;
  try
    f.BorderIcons := [biSystemMenu];
    AssertTrue('close', f.TitleBar.CloseButton.Visible);
    AssertFalse('no min', f.TitleBar.MinButton.Visible);
    AssertFalse('no max', f.TitleBar.MaxButton.Visible);
  finally f.Free; end;
end;

procedure TFormDrivesBarTest.TestResizableFalseHidesMaximize;
var f: TTyForm;
begin
  f := MakeFormWithBar;
  try
    f.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
    f.Resizable := False;
    AssertFalse('max hidden when not resizable', f.TitleBar.MaxButton.Visible);
    AssertTrue('min still', f.TitleBar.MinButton.Visible);
  finally f.Free; end;
end;

procedure TFormDrivesBarTest.TestEmptyBorderIconsHidesAllRuntime;
var f: TTyFormAccess;
begin
  f := TTyFormAccess.CreateNew(nil);   // runtime (NOT designing): exercises the live sync path
  f.MakeTitleBar;
  try
    f.BorderIcons := [];               // must reach the form: a dialog can drop all caption buttons
    AssertFalse('no close', f.TB.CloseButton.Visible);
    AssertFalse('no min', f.TB.MinButton.Visible);
    AssertFalse('no max', f.TB.MaxButton.Visible);
    f.BorderIcons := [biSystemMenu];
    AssertTrue('close restored', f.TB.CloseButton.Visible);
  finally f.Free; end;
end;

procedure TFormDrivesBarTest.TestBarSwitchSurvivesTheFormsSync;
var f: TTyForm;
begin
  { The designer streams ShowMaximize=False into the bar; then the form's Loaded -- and every
    BorderIcons / Resizable write after it -- re-syncs from BorderIcons, which still carries
    biMaximize, and used to WRITE the switch back to True. The user's False must survive every
    one of those syncs, and the switch must still read False afterwards. }
  f := MakeFormWithBar;
  try
    f.TitleBar.ShowMaximize := False;                        // what the .lfm streams into the bar
    f.TitleBar.ShowMinimize := False;
    f.BorderIcons := [biSystemMenu, biMinimize, biMaximize]; // Loaded's sync: same value, re-pushed
    f.Resizable := False;                                    // two more syncs
    f.Resizable := True;
    AssertFalse('max stays hidden through the syncs', f.TitleBar.MaxButton.Visible);
    AssertFalse('min stays hidden through the syncs', f.TitleBar.MinButton.Visible);
    AssertTrue('close untouched', f.TitleBar.CloseButton.Visible);
    AssertFalse('the switch still reads the user''s value', f.TitleBar.ShowMaximize);
    AssertFalse('so does the other', f.TitleBar.ShowMinimize);
  finally f.Free; end;
end;

procedure TFormDrivesBarTest.TestBorderIconsStillGateAnExplicitlyShownButton;
var f: TTyForm;
begin
  { The other direction: a switch left (or set) True does not conjure a button the window does
    not offer. BorderIcons without biMaximize hides it whatever the bar says. }
  f := MakeFormWithBar;
  try
    f.TitleBar.ShowMaximize := True;
    f.BorderIcons := [biSystemMenu, biMinimize];
    AssertFalse('no biMaximize -> hidden despite the switch', f.TitleBar.MaxButton.Visible);
    f.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
    AssertTrue('offered again -> shown again; the switch was True all along',
      f.TitleBar.MaxButton.Visible);
  finally f.Free; end;
end;

{ What the designer draws of the cluster: no hidden button, and no two buttons on one spot. }
procedure AssertDesignerCluster(const AWhat: string; ABar: TTyCustomTitleBar;
  AMin, AMax, AClose: Boolean);
var
  btns: array[0..2] of TControl;
  i, j: Integer;
  r: TRect;
begin
  TAssert.AssertEquals(AWhat + ': min drawn', AMin, ABar.MinButton.IsControlVisible);
  TAssert.AssertEquals(AWhat + ': max drawn', AMax, ABar.MaxButton.IsControlVisible);
  TAssert.AssertEquals(AWhat + ': close drawn', AClose, ABar.CloseButton.IsControlVisible);
  btns[0] := ABar.MinButton; btns[1] := ABar.MaxButton; btns[2] := ABar.CloseButton;
  for i := 0 to 2 do
    for j := i + 1 to 2 do
      if btns[i].IsControlVisible and btns[j].IsControlVisible then
        TAssert.AssertFalse(Format('%s: buttons %d and %d drawn on one spot', [AWhat, i, j]),
          IntersectRect(r, btns[i].BoundsRect, btns[j].BoundsRect));
end;

procedure TFormDrivesBarTest.TestADesignerDoesNotDrawASwitchedOffButton;
var f: TTyForm;
begin
  f := MakeFormWithBar;
  try
    AssertTrue('precondition: the buttons are on a design surface',
      csDesigning in f.TitleBar.CloseButton.ComponentState);
    f.TitleBar.ShowClose := False;
    AssertDesignerCluster('ShowClose off', f.TitleBar, True, True, False);
    f.TitleBar.ShowClose := True;
    f.TitleBar.ShowMaximize := False;
    AssertDesignerCluster('ShowMaximize off', f.TitleBar, True, False, True);
    f.TitleBar.ShowMaximize := True;
    f.TitleBar.ShowMinimize := False;
    AssertDesignerCluster('ShowMinimize off', f.TitleBar, False, True, True);
    f.TitleBar.ShowMinimize := True;
    AssertDesignerCluster('all on again', f.TitleBar, True, True, True);
  finally f.Free; end;
end;

procedure TFormDrivesBarTest.TestADesignerDoesNotDrawAButtonTheWindowDoesNotOffer;
var f: TTyForm;
begin
  f := MakeFormWithBar;
  try
    f.BorderIcons := [biSystemMenu, biMaximize];
    AssertDesignerCluster('no biMinimize', f.TitleBar, False, True, True);
    f.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
    f.Resizable := False;
    AssertDesignerCluster('not resizable', f.TitleBar, True, False, True);
  finally f.Free; end;
end;

procedure TFormDrivesBarTest.TestSwitchReadsTheUsersValueNotTheEffectiveVisibility;
var f: TTyForm;
begin
  { ShowMinimize must answer with the user's switch, not with what is on screen: if it echoed
    the effective visibility, a form that hides the button through BorderIcons would make the
    switch read False, the .lfm would save that False, and restoring biMinimize later would find
    the button still hidden by a switch nobody set. }
  f := MakeFormWithBar;
  try
    f.BorderIcons := [biSystemMenu];
    AssertFalse('button hidden by the window', f.TitleBar.MinButton.Visible);
    AssertTrue('switch still True: the user never touched it', f.TitleBar.ShowMinimize);
    f.BorderIcons := [biSystemMenu, biMinimize];
    AssertTrue('offered again -> visible again', f.TitleBar.MinButton.Visible);
  finally f.Free; end;
end;

procedure TTitleBarGuardTest.TestForeignBarRaises;
var f1, f2: TTyFormAccess; bar: TTyTitleBar; raised: Boolean;
begin
  f1 := TTyFormAccess.CreateNew(nil); f2 := TTyFormAccess.CreateNew(nil);
  f1.SetDesigning(True, False); f2.SetDesigning(True, False);
  bar := TTyTitleBar.Create(f2);   // belongs to f2 (auto-assigns to f2)
  raised := False;
  try
    f1.TitleBar := bar;
  except
    on E: EInvalidOperation do raised := True;
  end;
  try AssertTrue('foreign bar rejected', raised);
  finally f1.Free; f2.Free; end;
end;

procedure TTitleBarGuardTest.TestOwnBarSucceeds;
var f: TTyFormAccess; bar: TTyTitleBar;
begin
  f := TTyFormAccess.CreateNew(nil); f.SetDesigning(True, False);
  bar := TTyTitleBar.Create(f);    // auto-assigns to f
  try
    AssertTrue('own bar associated', f.TitleBar = bar);
  finally f.Free; end;
end;

{ TRollUpTest }

procedure TRollUpTest.TestDefaultCaptionActionIsMaximize;
var f: TTyFormAccess;
begin
  f := TTyFormAccess.CreateNew(nil);
  try
    AssertEquals('default caption action is maximize', Ord(tcaMaximize), Ord(f.CaptionAction));
  finally f.Free; end;
end;

procedure TRollUpTest.TestRollUpCollapsesToTitleBar;
var f: TTyFormAccess; bar: TTyTitleBar;
begin
  f := TTyFormAccess.CreateNew(nil);
  try
    bar := TTyTitleBar.Create(f);   // auto-associates at runtime
    bar.Height := 34;
    f.SetBounds(0, 0, 400, 300);
    f.CaptionAction := tcaRollUp;
    f.ToggleRollUp;
    AssertTrue('rolled up', f.RolledUp);
    AssertEquals('height collapsed to the title bar', f.TitleHeight, f.Height);
  finally f.Free; end;
end;

procedure TRollUpTest.TestRollUpRestoresFullHeight;
var f: TTyFormAccess; bar: TTyTitleBar;
begin
  f := TTyFormAccess.CreateNew(nil);
  try
    bar := TTyTitleBar.Create(f);
    bar.Height := 34;
    f.SetBounds(0, 0, 400, 300);
    f.ToggleRollUp;   // collapse
    f.ToggleRollUp;   // restore
    AssertFalse('no longer rolled', f.RolledUp);
    AssertEquals('full height restored', 300, f.Height);
  finally f.Free; end;
end;

procedure TRollUpTest.TestDblClickRollsUpWhenModeSet;
var f: TTyFormAccess; bar: TTitleBarAccess;
begin
  f := TTyFormAccess.CreateNew(nil);
  try
    bar := TTitleBarAccess.Create(f);   // auto-associates + arms the engine
    bar.Height := 34;
    f.SetBounds(0, 0, 400, 300);
    f.CaptionAction := tcaRollUp;
    bar.InjectDblClick;
    AssertTrue('caption double-click rolled up', f.RolledUp);
    AssertEquals('collapsed to the title bar', f.TitleHeight, f.Height);
  finally f.Free; end;
end;

procedure TRollUpTest.TestNoOpWithoutTitleBar;
var f: TTyFormAccess;
begin
  f := TTyFormAccess.CreateNew(nil);
  try
    f.SetBounds(0, 0, 400, 300);
    f.CaptionAction := tcaRollUp;
    f.ToggleRollUp;   // no title bar -> nothing to roll up to
    AssertFalse('not rolled without a title bar', f.RolledUp);
    AssertEquals('height unchanged', 300, f.Height);
  finally f.Free; end;
end;

{ TFormStyleOverrideTest }

{ Same lazy widgetset bootstrap as test.base's NeedWidgetSet (console runner registers no
  window classes -> CreateHandle error 1407); needed here because the apply-pipe tests pin the
  effects layer through a REAL HWND. }
var
  WidgetSetReady: Boolean = False;

procedure NeedWidgetSet;
begin
  if WidgetSetReady then Exit;
  Forms.Application.Initialize;
  WidgetSetReady := True;
end;

procedure TFormStyleOverrideTest.TestOverrideWinsOverThemeAndKeepsUnmentioned;
var F: TTyFormAccess; Ctl: TTyStyleController; S: TTyStyleSet;
begin
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    Ctl.LoadThemeCss('TyForm { window-shadow: true; border-radius: 10; }');
    F.ApplyChromeTheme(Ctl);
    F.StyleOverride := 'window-shadow: false;';
    S := F.CurrentStyle;
    AssertTrue('window-shadow present after merge', tpWindowShadow in S.Present);
    AssertFalse('override window-shadow:false WINS over the theme''s true', S.WindowShadow);
    AssertEquals('unmentioned theme border-radius survives the merge', 10, S.BorderRadius);
  finally
    Ctl.Free; F.Free;
  end;
end;

procedure TFormStyleOverrideTest.TestThemeShadowOffReachesApplyPipe;
var F: TTyFormAccess; Ctl: TTyStyleController; c0: Cardinal;
begin
  { Forum #14's exact scenario, pinned at the APPLY seam (not just resolve): a theme's
    TyForm { window-shadow: false; } must arrive at TyApplyWindowEffects with Shadow=False. }
  NeedWidgetSet;
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.HandleNeeded;
    Ctl.LoadThemeCss('TyForm { window-shadow: false; }');
    c0 := TyWindowEffectApplies;
    F.ApplyChromeTheme(Ctl);
    AssertTrue('theme apply reached the effects layer', TyWindowEffectApplies > c0);
    AssertFalse('theme window-shadow:false arrived at the apply layer', TyLastWindowEffect.Shadow);
  finally
    Ctl.Free; F.Free;
  end;
end;

procedure TFormStyleOverrideTest.TestOverrideFlipsShadowLiveThroughApplyPipe;
var F: TTyFormAccess; Ctl: TTyStyleController; c0: Cardinal;
begin
  { The forum user's ACTUAL use case for StyleOverride: flip the native shadow at runtime on
    one window. The setter must re-apply the chrome immediately — no repaint/show needed. }
  NeedWidgetSet;
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.HandleNeeded;
    Ctl.LoadThemeCss('TyForm { background: #FFFFFF; }');   // no shadow token -> default ON
    F.ApplyChromeTheme(Ctl);
    AssertTrue('default-on shadow before the flip', TyLastWindowEffect.Shadow);
    c0 := TyWindowEffectApplies;
    F.StyleOverride := 'window-shadow: false;';
    AssertTrue('assignment re-applied the chrome by itself', TyWindowEffectApplies > c0);
    AssertFalse('live flip OFF landed at the apply layer', TyLastWindowEffect.Shadow);
    F.StyleOverride := '';
    AssertTrue('clearing the override restores default-on live', TyLastWindowEffect.Shadow);
  finally
    Ctl.Free; F.Free;
  end;
end;

procedure TFormStyleOverrideTest.TestOverrideRadiusZeroReachesApplyPipe;
var F: TTyFormAccess; Ctl: TTyStyleController; c0: Cardinal;
begin
  { border-radius: 0 against a theme that HAD a radius — the "partly working" report's other
    half — at first apply and on a live override flip. }
  NeedWidgetSet;
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.HandleNeeded;
    Ctl.LoadThemeCss('TyForm { border-radius: 12; }');
    F.ApplyChromeTheme(Ctl);
    AssertEquals('theme radius at the apply layer', 12, TyLastWindowEffect.RadiusPx);
    c0 := TyWindowEffectApplies;
    F.StyleOverride := 'border-radius: 0;';
    AssertTrue('assignment re-applied the chrome', TyWindowEffectApplies > c0);
    AssertEquals('radius 0 landed at the apply layer', 0, TyLastWindowEffect.RadiusPx);
  finally
    Ctl.Free; F.Free;
  end;
end;

procedure TFormStyleOverrideTest.TestOverrideWithoutControllerStillFlipsShadow;
var F: TTyFormAccess;
begin
  { No Controller assigned: the effects path resolves via the built-in default controller, and
    StyleOverride must merge there too (the default theme sets no window-shadow -> default on). }
  NeedWidgetSet;
  F := TTyFormAccess.CreateNew(nil);
  try
    F.HandleNeeded;
    F.ApplyWindowEffects;
    AssertTrue('built-in default resolves shadow-on (default-on policy)', TyLastWindowEffect.Shadow);
    F.StyleOverride := 'window-shadow: false;';
    AssertFalse('override flips the shadow with no Controller assigned', TyLastWindowEffect.Shadow);
    F.StyleOverride := '';
    AssertTrue('cleared override returns to default-on', TyLastWindowEffect.Shadow);
  finally
    F.Free;
  end;
end;

procedure TFormStyleOverrideTest.TestOverrideSurvivesMaximizeRestore;
const
  {$IF DEFINED(LCLQt5) or DEFINED(LCLQt6) or DEFINED(LCLCocoa)}
  ReapplyEffects = False;
  {$ELSE}
  ReapplyEffects = True;
  {$ENDIF}
var
  F: TTyFormAccess;
  Ctl: TTyStyleController;
  applies: Cardinal;
begin
  { The override and theme values must survive both transitions. Qt and Cocoa
    keep the existing appearance throughout. }
  NeedWidgetSet;
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    F.MakeTitleBar;
    F.SetBounds(10, 10, 400, 300);
    F.HandleNeeded;
    Ctl.LoadThemeCss('TyForm { border-radius: 9; }');
    F.ApplyChromeTheme(Ctl);
    F.StyleOverride := 'window-shadow: false;';
    AssertFalse('precondition: shadow off before maximize', TyLastWindowEffect.Shadow);
    applies := TyWindowEffectApplies;
    F.Engine.ToggleMaximize;
    AssertEquals('effects refreshed on maximize', ReapplyEffects, TyWindowEffectApplies > applies);
    AssertEquals('maximized effects', ReapplyEffects, TyLastWindowEffect.Maximized);
    AssertFalse('shadow-off survives maximize', TyLastWindowEffect.Shadow);
    AssertEquals('theme radius still resolved while maximized', 9, TyLastWindowEffect.RadiusPx);
    applies := TyWindowEffectApplies;
    F.Engine.ToggleMaximize;
    AssertEquals('effects refreshed on restore', ReapplyEffects, TyWindowEffectApplies > applies);
    AssertFalse('normal effects after restore', TyLastWindowEffect.Maximized);
    AssertFalse('shadow-off survives restore', TyLastWindowEffect.Shadow);
  finally
    Ctl.Free; F.Free;
  end;
end;

procedure TFormStyleOverrideTest.TestOverrideVarRebindsOnThemeSwitch;
var F: TTyFormAccess; Ctl: TTyStyleController;
begin
  { var(--x) in an override binds against the ACTIVE theme and re-binds after a switch (the
    override cache is keyed on ThemeVersion — same contract as every control's StyleOverride). }
  F := TTyFormAccess.CreateNew(nil);
  Ctl := TTyStyleController.Create(nil);
  try
    Ctl.LoadThemeCss(':root { --edge: 4; } TyForm { background: #FFFFFF; }');
    F.ApplyChromeTheme(Ctl);
    F.StyleOverride := 'border-radius: var(--edge);';
    AssertEquals('override var bound against the first theme', 4, F.CurrentStyle.BorderRadius);
    Ctl.LoadThemeCss(':root { --edge: 7; } TyForm { background: #FFFFFF; }');
    AssertEquals('override var re-bound after the theme switch', 7, F.CurrentStyle.BorderRadius);
  finally
    Ctl.Free; F.Free;
  end;
end;

{ ===== ac2363: TControlDpiRoundTripTest ===================================== }

procedure TControlDpiRoundTripTest.Track(const AName: string; ACtl: TControl);
begin
  SetLength(FCtls, Length(FCtls) + 1);
  SetLength(FNames, Length(FCtls));
  SetLength(FStart, Length(FCtls));
  FCtls[High(FCtls)] := ACtl;
  FNames[High(FCtls)] := AName;
end;

procedure TControlDpiRoundTripTest.Build(APPI: Integer);
{ One form, eight controls, all of them at a genuine APPI (96 unless a caller says otherwise)
  and an explicit font size. Every design number below is written at 96 and scaled by APPI/96
  on the way in, so Build(240) produces the form a machine whose ONLY monitor is 250% would
  have built -- which is what TestFloorAfterCrossingEqualsFloorBornAtThatPPI compares against.

  Both normalising lines are load-bearing; neither is there to make the test pass.

  Font.PixelsPerInch := 96 -- TFont is born at the SCREEN's PPI (font.inc:625) and the
  console runner reports 72, so without this the "before" state would be measured at a PPI
  the trip never returns to, and the round trip would be asserted against a start that never
  existed on a 96 DPI monitor.

  TySlack is the logical px of headroom each control keeps above its own floor -- small
  enough to keep this an edge probe, large enough to absorb the measurement's own
  non-linearity in PPI. See the loop at the bottom.

  Font.Size := 9 -- pins the caption measurement so it says the same thing before and after
  the trip. Leaving it at 0 hits a SEPARATE defect, the "second latch": with Font.Height = 0
  (the default) LCL's DPI pass ASSIGNS an explicit height on the first crossing
  (DoScaleFontPPI, control.inc:1972-1973), so Font.Size goes 0 -> 12, and TyResolveFontSize
  then takes the explicit-size branch instead of the theme's. The caption is measured with a
  bigger font after the crossing than before it, permanently. Measured with Size unset:
  TTyCheckBox's floor 70x17 -> 78x20, TTyToggleSwitch's 108 -> 126, and neither comes back.

  WHY THE PIN IS STILL HERE NOW THAT THE SECOND LATCH IS GUARDED -- read this before
  deleting the line, because the obvious reading of the fix is that it can go.

  The guard lives on the two CONTROL bases (TTyGraphicControl.ScaleFontsPPI and
  TTyCustomControl.ScaleFontsPPI, tyControls.Base.pas; its own suite is
  tests/test.dpi.fontlatch.pas). TTyForm is neither of those, and it is not guarded. The
  children here inherit their font from the FORM, so what still latches is the form's
  Font.Height, and the pin is what stops it.

  MEASURED, not assumed. Deleting just this line and rebuilding leaves six of the seven
  tests in this class GREEN and fails exactly one -- TestRoundTripsWithTheLclDefaultParentFontToo,
  the only one that runs with the LCL default ParentFont = True, i.e. the only one whose
  controls take their font FROM the form -- with `TTyToggleSwitch: width after three
  96->240->96 trips expected <120> but was <126>`. That 126 is the same number section 5 of
  the plan recorded for this defect. Adding the identical six-line guard to
  TTyForm.ScaleFontsPPI and deleting this line makes all seven pass; that experiment was
  run, and reverted, because tyControls.Form.pas was out of scope for the change that added
  the control-side guard. It is the whole of the follow-up.

  So: when TTyForm gets the same guard, this line and the FCtls[i].Font.Size pin below can
  both go, and this class becomes an unpinned round-trip test. Until then the pin is load
  bearing, and it is a pin against the FORM's font, not against the controls'. }
var
  i: Integer;
  b: TButton;
  e: TTyEdit;
  tb: TTyButton;
  lb: TTyLabel;
  cb: TTyCheckBox;
  rb: TTyRadioButton;
  ts: TTyToggleSwitch;
  bg: TTyButtonGroup;
  function S(AValue: Integer): Integer;   // one design number, at APPI
  begin
    Result := MulDiv(AValue, APPI, 96);
  end;

begin
  SetLength(FCtls, 0); SetLength(FNames, 0); SetLength(FStart, 0);
  { A controller of this test's own, so the caption measurements do not depend on whichever
    theme an earlier test happened to leave on TyDefaultController. That order-dependence is
    not hypothetical: with the ambient theme the full suite leaves behind, TTyButton's width
    floor at 240 is 175 px where 2.5x the 96 answer is 165, and the extra 10 px is enough to
    ratchet a control that sits exactly on its floor. Declaring the tokens the floors are
    derived from makes the run say the same thing whatever ran before it. No type rules --
    an empty rule set for a typeKey falls through to the base layer, and writing partial
    ones is how a theme erases a control (see memory/variant-only-rule-erases-control). }
  FreeAndNil(FCtl);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(':root { --font-size-base: 9; --line-height: 14; ' +
                    '--checkbox-size: 14; --checkbox-gap: 6; }');

  FForm := TTyForm.CreateNew(nil);
  FForm.SetBounds(50, 50, S(640), S(480));
  FForm.Font.PixelsPerInch := APPI;
  { The FORM's font carries the explicit size, so that a ParentFont child inherits a
    non-zero Font.Height and LCL never has to invent one. That conversion --
    `if AFont.Height = 0 then AFont.Height := MulDiv(GetFontData(...).Height,
    AFont.PixelsPerInch, Screen.PixelsPerInch)`, DoScaleFontPPI, control.inc:1972 -- uses
    Screen.PixelsPerInch as its reference, and the console test runner reports 72 while
    these fonts claim 96, so it would silently enlarge every caption by a third on the
    FIRST crossing and never undo it.

    THIS PIN IS STILL REQUIRED, and it is now a pin against the FORM's font specifically:
    the control bases are guarded against that latch (tyControls.Base.pas ScaleFontsPPI,
    tests/test.dpi.fontlatch.pas) but TTyForm is not. Deleting this line fails exactly one
    test in this class -- the ParentFont = True one -- with TTyToggleSwitch 120 -> 126.
    Measured, both directions; the full reasoning and the follow-up are in Build's header
    comment above. Do not delete it on the strength of "the second latch is fixed now". }
  FForm.Font.Size := 9;

  b := TButton.Create(FForm);   b.Parent := FForm;  b.SetBounds(S(10), S(10), S(100), S(26));
  b.Caption := 'Plain LCL';                                Track('TButton (plain LCL)', b);
  e := TTyEdit.Create(FForm);   e.Parent := FForm;  e.SetBounds(S(10), S(50), S(120), S(26));
  e.Controller := FCtl;                                    Track('TTyEdit', e);
  tb := TTyButton.Create(FForm); tb.Parent := FForm; tb.SetBounds(S(10), S(90), S(100), S(29));
  tb.Caption := 'Ty button'; tb.Controller := FCtl;        Track('TTyButton', tb);
  lb := TTyLabel.Create(FForm);  lb.Parent := FForm; lb.SetBounds(S(10), S(130), S(120), S(26));
  lb.Caption := 'Ty label'; lb.Controller := FCtl;         Track('TTyLabel', lb);
  cb := TTyCheckBox.Create(FForm); cb.Parent := FForm; cb.SetBounds(S(10), S(170), S(120), S(26));
  cb.Caption := 'Ty check'; cb.Controller := FCtl;         Track('TTyCheckBox', cb);
  rb := TTyRadioButton.Create(FForm); rb.Parent := FForm; rb.SetBounds(S(10), S(210), S(120), S(26));
  rb.Caption := 'Ty radio'; rb.Controller := FCtl;         Track('TTyRadioButton', rb);
  ts := TTyToggleSwitch.Create(FForm); ts.Parent := FForm; ts.SetBounds(S(10), S(250), S(120), S(26));
  ts.Caption := 'Ty switch'; ts.Controller := FCtl;        Track('TTyToggleSwitch', ts);
  bg := TTyButtonGroup.Create(FForm); bg.Parent := FForm; bg.SetBounds(S(10), S(290), S(200), S(28));
  bg.Items.Text := 'One'#10'Two'#10'Three'; bg.Controller := FCtl;
                                                           Track('TTyButtonGroup', bg);

  for i := 0 to High(FCtls) do
  begin
    FCtls[i].Font.PixelsPerInch := APPI;
    if FPinOwnFont then
      FCtls[i].Font.Size := 9
    else
      { Put back what touching the font just cleared (TControl.FontChanged sets
        FParentFont := False, control.inc:621). ParentFont = True is the LCL DEFAULT and it
        takes a completely different route through the DPI pass -- see
        TestRoundTripsWithTheLclDefaultParentFontToo. Re-copies the form's font, which the
        line above has already put at APPI. }
      TParentFontAccess(FCtls[i]).ParentFont := True;
    FCtls[i].Invalidate;   // settles each control's own floor AT APPI, before anything moves
  end;

  { Now bring every control down to just above its own floor.

    Sizing the box off the FLOOR rather than off a designer's round number is what makes
    this an edge probe, and a mutant is why. With the original TTyLabel -- 26 px tall
    against a 9 px floor -- even a floor that had been scaled TWICE (57 px) still fitted
    inside the 65 px box the crossing produced, so nothing was ever clamped and the mutant
    that deleted the graphic base's guard passed all six tests. The slack has to be small
    enough that a doubled floor (~6.25x at 240, against a box of 2.5x) overflows it, which
    at these floor sizes it does by tens of pixels.

    Not ZERO slack, though, and the reason is worth stating because it is a real limit of
    the fix rather than a convenience: a MEASURED floor is not exactly proportional to PPI,
    while LCL scales bounds and Constraints proportionally. A control sitting exactly on its
    floor therefore ratchets by however much the measurement is super-proportional -- it
    grows at 240 and the proportional return cannot undo it. TySlack px of slack at 96 buys
    2.5x that at 240, which absorbs the couple of pixels the measurement actually moves
    under a pinned theme and font size. See plans/2026-08-08-permonitor-dpi.md section 4.

    The second pass matters too: TTyToggleSwitch's WIDTH floor is derived from its Height
    (the 44:24 pill), so shrinking the box moves the floor and the pair has to settle. }
  if FTighten >= 0 then SitOnFloor(S(FTighten));
  SnapStart;
end;

procedure TControlDpiRoundTripTest.SitOnFloor(ASlackPx: Integer);
{ Size every control to its own floor plus ASlackPx. Twice, because two of these floors are
  functions of the box as well as of the PPI and have to settle against each other. }
var i, pass: Integer;
begin
  for pass := 1 to 2 do
    for i := 0 to High(FCtls) do
    begin
      if FCtls[i].Constraints.MinHeight > 0 then
        FCtls[i].Height := FCtls[i].Constraints.MinHeight + ASlackPx;
      if FCtls[i].Constraints.MinWidth > 0 then
        FCtls[i].Width := FCtls[i].Constraints.MinWidth + ASlackPx;
      FCtls[i].Invalidate;
    end;
end;

procedure TControlDpiRoundTripTest.Cross(APPI: Integer);
{ Exactly what a monitor crossing does: TCustomForm.WMDPIChanged (customform.inc:2273)
  turns WM_DPICHANGED into this one call. Nothing here is simulated except the message. }
begin
  FForm.AutoAdjustLayout(lapAutoAdjustForDPI, FForm.PixelsPerInch, APPI,
    FForm.Width, MulDiv(FForm.Width, APPI, FForm.PixelsPerInch));
end;

function TControlDpiRoundTripTest.BoundsOf(AIndex: Integer): TRect;
begin
  Result := Rect(FCtls[AIndex].Left, FCtls[AIndex].Top,
                 FCtls[AIndex].Width, FCtls[AIndex].Height);  // R/B carry W/H, not edges
end;

procedure TControlDpiRoundTripTest.SnapStart;
var i: Integer;
begin
  for i := 0 to High(FCtls) do FStart[i] := BoundsOf(i);
end;

procedure TControlDpiRoundTripTest.SetUp;
begin
  inherited SetUp;
  FPinOwnFont := True;
  FTighten := TySlack;
end;

procedure TControlDpiRoundTripTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
  SetLength(FCtls, 0);
  SetLength(FNames, 0);
  SetLength(FStart, 0);
  inherited TearDown;
end;

procedure TControlDpiRoundTripTest.TestPlainLclControlRoundTripsExactly;
{ THE CONTROL GROUP, asserted first and on its own. If this one ever fails, the harness or
  LCL is at fault and nothing else in this class means anything. Stated as its own test so
  that distinction survives in the failure list rather than in someone's memory. }
var r: TRect;
begin
  Build;
  Cross(240);
  Cross(96);
  r := BoundsOf(0);
  AssertEquals('plain LCL TButton width after 96->240->96', FStart[0].Right, r.Right);
  AssertEquals('plain LCL TButton height after 96->240->96', FStart[0].Bottom, r.Bottom);
  AssertEquals('plain LCL TButton top after 96->240->96', FStart[0].Top, r.Top);
end;

procedure TControlDpiRoundTripTest.TestEveryControlRoundTripsExactlyOverThreeTrips;
{ THE "broken FOREVER" GUARD. Three trips, not one: TTyToggleSwitch's width was 195 after
  one there-and-back and 219 after three, so a single trip hides exactly the error that
  compounds -- and compounding is what "forever" means to the person dragging the window. }
begin
  Build;
  AssertThreeTripsAreExact;
end;

procedure TControlDpiRoundTripTest.AssertThreeTripsAreExact;
var i, t: Integer; r: TRect;
begin
  for t := 1 to 3 do
  begin
    Cross(240);
    Cross(96);
  end;
  for i := 0 to High(FCtls) do
  begin
    r := BoundsOf(i);
    AssertEquals(FNames[i] + ': left after three 96->240->96 trips', FStart[i].Left, r.Left);
    AssertEquals(FNames[i] + ': top after three 96->240->96 trips', FStart[i].Top, r.Top);
    AssertEquals(FNames[i] + ': width after three 96->240->96 trips', FStart[i].Right, r.Right);
    AssertEquals(FNames[i] + ': height after three 96->240->96 trips', FStart[i].Bottom, r.Bottom);
  end;
end;

procedure TControlDpiRoundTripTest.TestRoundTripsWithTheLclDefaultParentFontToo;
{ THE SECOND ROUTE, and the one the first version of this test was blind to.

  ParentFont = True is the LCL default, and it changes WHEN the control's font reaches the
  new PPI. TControl.AutoAdjustLayout saves ParentFont and restores it in a finally
  (control.inc:4221/4228), and restoring it re-copies the PARENT's font -- which is still at
  the old PPI, because TWinControl.AutoAdjustLayout walks the children before itself. So on
  exit from a ParentFont child's own pass its font is back where it started, and the new one
  only arrives later, via the parent's pass and CM_PARENTFONTCHANGED.

  A fix that re-derives the floor at the end of the child's own pass therefore measures at
  the OLD PPI in this configuration and clamps the bounds to that. Measured before the
  Font.PixelsPerInch = AToPPI test was added to tyControls.Base.pas: TTyButton went
  100x29 -> 250x72 -> 175x70 -- the crossing looked right and the return was still
  "broken forever". Every other test in this class pins the control's own font (which sets
  ParentFont = False) and all of them passed while that was broken.

  This one keeps the DESIGNED bounds rather than shrinking to the floor, because it probes
  a different edge: the route the font takes, not the margin between the box and the floor.
  Shrinking as well would stack the section-4d ratchet on top and confuse the two -- and
  with an unpinned font that ratchet is larger, because the ink is the system font's and
  further from linear in PPI. The defect this test exists for needs no tight box at all:
  with the designed bounds and no fix, TTyButton ends at 175x70 having started at 100x29. }
begin
  FPinOwnFont := False;
  FTighten := -1;
  Build;
  AssertThreeTripsAreExact;
end;

procedure TControlDpiRoundTripTest.TestFloorScalesWithPPI;
{ The other half of the contract, and the reason the fix is not "stop scaling": a control
  must actually FOLLOW the monitor. Asserted as a band around 2.5x rather than an absolute,
  because the exact device height at 240 comes from a font measurement and is not required
  to be linear -- only proportional. }
var i, h240: Integer;
begin
  Build;
  Cross(240);
  for i := 0 to High(FCtls) do
  begin
    h240 := FCtls[i].Height;
    AssertTrue(Format('%s: 96->240 must make it taller (%d -> %d)',
      [FNames[i], FStart[i].Bottom, h240]), h240 > FStart[i].Bottom);
    AssertTrue(Format('%s: 96->240 should scale by about 240/96, got %d -> %d',
      [FNames[i], FStart[i].Bottom, h240]),
      (h240 * 10 >= FStart[i].Bottom * 22) and (h240 * 10 <= FStart[i].Bottom * 29));
  end;
end;

procedure TControlDpiRoundTripTest.TestSingleCrossingDoesNotSquareTheFactor;
{ THE "far too tall" GUARD, in the form the report described. Double application squares
  the factor: 2.5 becomes 6.25, and the measured TTyButton went 29 -> 175 (6.03x, the
  shortfall being the font's own non-linearity). 4x is a floor no correct answer can reach
  and no squared one can stay under, so it separates the two cases with room to spare. }
var i: Integer;
begin
  Build;
  Cross(240);
  for i := 0 to High(FCtls) do
    AssertTrue(Format('%s: one 96->240 crossing applied the factor TWICE (%d -> %d)',
      [FNames[i], FStart[i].Bottom, FCtls[i].Height]),
      FCtls[i].Height < FStart[i].Bottom * 4);
end;

procedure TControlDpiRoundTripTest.TestCrossingIsIdempotentAtOnePPI;
{ Re-running the pass at the PPI the control is ALREADY at must not move it. LCL short-
  circuits this at the form (TCustomDesignControl.AutoAdjustLayout returns when AToPPI is
  the current one), so the call is made on each control directly -- which is also the only
  way to see whether the post-pass re-derivation is itself idempotent, i.e. whether the
  floor is a function of the PPI or of how many times it has been asked.

  Run at the class's normal slack, not on the floor: a control sitting exactly on its floor
  can end a crossing a pixel or two under it (plans/2026-08-08-permonitor-dpi.md section 4d
  says why that is a documented limit and not a bug), and a second pass would legitimately
  clamp that back, which is a different thing from the pass not being idempotent. }
var i, w, h: Integer;
begin
  Build;
  Cross(240);
  for i := 0 to High(FCtls) do
  begin
    w := FCtls[i].Width;
    h := FCtls[i].Height;
    FCtls[i].AutoAdjustLayout(lapAutoAdjustForDPI, 240, 240, FForm.Width, FForm.Width);
    AssertEquals(FNames[i] + ': a second pass at the same PPI must not change the width',
      w, FCtls[i].Width);
    AssertEquals(FNames[i] + ': a second pass at the same PPI must not change the height',
      h, FCtls[i].Height);
  end;
end;

procedure TControlDpiRoundTripTest.TestFloorAfterCrossingEqualsFloorBornAtThatPPI;
{ THE "derived, not scaled" GUARD, and the only one that fails if the post-pass
  re-derivation is deleted.

  After a crossing to 240 a control's Constraints floor must be the floor it would have
  computed had it been BORN on a 250% monitor -- not LCL's proportional rescale of the 96
  answer. The two are close but not equal, because a caption's measured width is not linear
  in PPI: measured here, TTyCheckBox is 70 px at 96 and 171 px at 240, where the rescale
  would say 175. That gap is the whole point. A floor that is a product of round-off factors
  drifts a little further every crossing; a floor that is F(current PPI) cannot.

  Crossed to 137 rather than 240 because 137/96 is not a round ratio and is therefore the
  harsher probe of the two. Stated honestly: it is not harsh ENOUGH. A mutant that deletes
  the re-derivation entirely -- leaving LCL's proportional rescale of the old floor as the
  final answer -- survives this test at 240 AND at 137, because with the pinned 9 pt font
  every floor in this harness happens to rescale to exactly the value a fresh measurement
  gives. The two answers only separate where a caption's ink is non-linear in PPI, which
  this deliberately clean font is not. So read this test as pinning the SHAPE (the floor is
  asked for, not inherited) rather than as proof that the re-derivation is load-bearing;
  plans/2026-08-08-permonitor-dpi.md section 4e records that survivor and why the code is
  kept anyway. }
const
  AwkwardPPI = 137;
var
  i: Integer;
  crossedW, crossedH: array of Integer;
  crossedBounds: array of TRect;
  names: array of string;
begin
  Build(96);
  Cross(AwkwardPPI);
  SetLength(crossedW, Length(FCtls));
  SetLength(crossedH, Length(FCtls));
  SetLength(crossedBounds, Length(FCtls));
  SetLength(names, Length(FCtls));
  for i := 0 to High(FCtls) do
  begin
    crossedW[i] := FCtls[i].Constraints.MinWidth;
    crossedH[i] := FCtls[i].Constraints.MinHeight;
    crossedBounds[i] := BoundsOf(i);
    names[i] := FNames[i];
  end;
  FreeAndNil(FForm);

  Build(AwkwardPPI);   // the same form, born on that monitor
  { Give the born-at-240 controls the crossed form's exact geometry before comparing. Two
    of these floors are functions of the box as well as the PPI (TTyToggleSwitch's width
    from its Height), so without this the comparison would be measuring the difference
    between two box sizes and calling it a difference between two floors. }
  for i := 0 to High(FCtls) do
  begin
    FCtls[i].SetBounds(crossedBounds[i].Left, crossedBounds[i].Top,
                       crossedBounds[i].Right, crossedBounds[i].Bottom);
    FCtls[i].Invalidate;
  end;
  for i := 0 to High(FCtls) do
  begin
    AssertEquals(names[i] + ': width floor after 96->240 must equal the floor born at 240',
      FCtls[i].Constraints.MinWidth, crossedW[i]);
    AssertEquals(names[i] + ': height floor after the crossing must equal the floor born there',
      FCtls[i].Constraints.MinHeight, crossedH[i]);
  end;
end;

{ ===== TTitleBarCaptionGapTest ===== }

type
  TGapBarAccess = class(TTyTitleBar)
  public
    procedure Lay;
    procedure Shoot(ACanvas: TCanvas; const ARect: TRect);
  end;

procedure TGapBarAccess.Lay;
begin
  LayoutButtons;   // the caption buttons are children too; put them in their band first
end;

procedure TGapBarAccess.Shoot(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

function TTitleBarCaptionGapTest.NewGapBar(out AForm: TForm; AW: Integer;
  const ACaption: string): TTyTitleBar;
begin
  AForm := TForm.CreateNew(nil);
  Result := TGapBarAccess.Create(AForm);
  Result.Parent := AForm;
  Result.Font.PixelsPerInch := 96;
  Result.Align := alNone;
  Result.SetBounds(0, 0, AW, 34);
  Result.Caption := ACaption;
  TGapBarAccess(Result).Lay;
end;

procedure TTitleBarCaptionGapTest.Kid(ABar: TTyTitleBar; AL, AW: Integer);
var
  c: TControl;
begin
  c := TControl.Create(ABar.Owner);
  c.Parent := ABar;
  c.SetBounds(AL, 4, AW, 26);
end;

procedure TTitleBarCaptionGapTest.TestALeftCaptionKeepsTheGapBeforeAStripGluedAfterIt;
{ The ribbon example's bar: the caption, then a strip placed right after it, and a wide window,
  so the gap on the strip's far side is much the wider. 'Title' fits before the strip easily. }
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1400, 'Title');
  try
    Kid(T, 200, 148);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertEquals('the caption starts where the content does', T.CaptionLayout.Content.Left, l);
    AssertEquals('and stops at the strip, not past it', 200, r);
  finally F.Free; end;
end;

procedure TTitleBarCaptionGapTest.TestARightCaptionTakesTheLastGapThatHoldsIt;
{ The same rule from the other end: a right-justified caption takes the last gap that holds it,
  here the one between the last child and the caption buttons, though the middle one is wider. }
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1000, 'Title');
  try
    T.TitleAlignment := taRightJustify;
    Kid(T, 100, 50);
    Kid(T, 600, 100);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertTrue('fixture: the trailing gap holds the caption but is not the widest',
      (T.CaptionLayout.Content.Right - 700 > 80) and (T.CaptionLayout.Content.Right - 700 < 450));
    AssertEquals('the caption starts after the last child', 700, l);
    AssertEquals('and runs to the end of the content', T.CaptionLayout.Content.Right, r);
  finally F.Free; end;
end;

procedure TTitleBarCaptionGapTest.TestAMirroredLeftCaptionStartsFromTheRight;
{ TitleAlignment is a reading-order alignment, so on a mirrored bar taLeftJustify starts from
  the right: the first gap that holds the caption, scanning from the right. }
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1000, 'Title');
  try
    T.BiDiMode := bdRightToLeft;
    TGapBarAccess(T).Lay;
    Kid(T, 300, 100);
    Kid(T, 800, 50);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertEquals('the caption starts after the rightmost child', 850, l);
    AssertEquals('and runs to the content''s right end', T.CaptionLayout.Content.Right, r);
  finally F.Free; end;
end;

procedure TTitleBarCaptionGapTest.TestACaptionThatFitsNowhereTakesTheWidestGap;
{ When no gap holds the whole caption it is going to be cut anyway, and the widest gap shows
  the most of it. }
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1000, StringOfChar('W', 200));
  try
    Kid(T, 100, 50);
    Kid(T, 600, 100);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertEquals('the widest gap starts after the first child', 150, l);
    AssertEquals('and ends at the second', 600, r);
  finally F.Free; end;
end;

{ A centred caption is centred on the whole bar, as macOS and GNOME centre a window title, and
  only moves when that would put it on a child, the icon or the caption buttons. It used to be
  centred in the widest gap, so controls of different widths on either side -- or just the icon
  on one and the buttons on the other -- pushed it off the middle of the window. }
procedure TTitleBarCaptionGapTest.TestACentredCaptionCentresOnTheWholeBar;
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1000, 'Title');
  try
    T.TitleAlignment := taCenter;
    { a wide group on the left (40..290) and a narrow one on the right (700..820), two controls
      each, the one nearer the middle added second on the left and first on the right: the
      bounds are the NEAREST edges, whatever order the children come in }
    Kid(T, 160, 130);
    Kid(T, 40, 100);
    Kid(T, 700, 40);
    Kid(T, 760, 60);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertEquals('the span is centred on the bar', 1000, l + r);
    AssertTrue('and clear of the left group (' + IntToStr(l) + ')', l >= 290);
    AssertTrue('and of the right one (' + IntToStr(r) + ')', r <= 700);
  finally F.Free; end;
  { the other way round: the left group reaches nearer the middle, so it is the left bound
    that sets the span's half-width }
  T := NewGapBar(F, 1000, 'Title');
  try
    T.TitleAlignment := taCenter;
    Kid(T, 200, 130);     { 200..330, the nearer, added first }
    Kid(T, 40, 100);
    Kid(T, 760, 60);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertEquals('left-bound: centred on the bar', 1000, l + r);
    AssertTrue('left-bound: clear of the left group (' + IntToStr(l) + ')', l >= 330);
    AssertTrue('left-bound: and of the right one (' + IntToStr(r) + ')', r <= 760);
  finally F.Free; end;
end;

procedure TTitleBarCaptionGapTest.TestACentredCaptionWithNoChildrenCentresOnTheWholeBar;
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1000, 'Title');
  try
    T.TitleAlignment := taCenter;
    AssertTrue('fixture: the content is not symmetric on the bar',
      T.CaptionLayout.Content.Left + T.CaptionLayout.Content.Right <> 1000);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertEquals('the span is centred on the bar, not on the content', 1000, l + r);
    AssertTrue('and stays inside the content', (l >= T.CaptionLayout.Content.Left)
      and (r <= T.CaptionLayout.Content.Right));
  finally F.Free; end;
end;

procedure TTitleBarCaptionGapTest.TestACentredCaptionThatWouldTouchAChildCentresInTheWidestGap;
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1000, 'A much longer window title');
  try
    T.TitleAlignment := taCenter;
    Kid(T, 40, 440);      { 40..480: twenty pixels short of the middle }
    Kid(T, 760, 60);
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertEquals('the widest gap starts after the left group', 480, l);
    AssertEquals('and ends at the right one', 760, r);
  finally F.Free; end;
end;

procedure TTitleBarCaptionGapTest.TestAChildAcrossTheMiddleSendsACentredCaptionToTheWidestGap;
var
  F: TForm;
  T: TTyTitleBar;
  l, r: Integer;
begin
  T := NewGapBar(F, 1000, 'Title');
  try
    T.TitleAlignment := taCenter;
    Kid(T, 450, 100);     { 450..550, across the middle }
    T.CaptionSpan(T.ClientWidth, l, r);
    AssertTrue('fixture: the gap before it is the wider',
      450 - T.CaptionLayout.Content.Left > T.CaptionLayout.Content.Right - 550);
    AssertEquals('the caption takes the gap before it', T.CaptionLayout.Content.Left, l);
    AssertEquals('up to the child', 450, r);
  finally F.Free; end;
end;

{ The span is an answer the paint has to keep. RenderTo measures the caption at the PPI it is
  handed rather than asking CaptionSpan, so it is checked on its own: the caption's ink must land
  before the strip, and none of it past the strip. The strip itself is a bare TControl, which
  RenderTo does not draw, so any ink in either range is the caption's. }
procedure TTitleBarCaptionGapTest.TestThePaintPutsTheCaptionWhereTheSpanSays;
var
  F: TForm;
  T: TTyTitleBar;
  bmp: TBitmap;
  shot: TBGRABitmap;
  bg, px: TBGRAPixel;
  x, y, before, past: Integer;

  function Ink(const A, B: TBGRAPixel): Boolean;
  begin
    Result := (Abs(A.red - B.red) > 40) or (Abs(A.green - B.green) > 40) or
      (Abs(A.blue - B.blue) > 40);
  end;

begin
  T := NewGapBar(F, 1400, 'Title');
  try
    Kid(T, 200, 148);
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf32bit;
      bmp.SetSize(1400, 34);
      TGapBarAccess(T).Shoot(bmp.Canvas, Rect(0, 0, 1400, 34));
      shot := TBGRABitmap.Create(bmp);
      try
        bg := shot.GetPixel(2, 17);   // inside the left pad: the bar's own ground
        before := 0;
        past := 0;
        for y := 4 to 29 do
        begin
          for x := 8 to 199 do
          begin
            px := shot.GetPixel(x, y);
            if Ink(px, bg) then Inc(before);
          end;
          for x := 348 to 1200 do
          begin
            px := shot.GetPixel(x, y);
            if Ink(px, bg) then Inc(past);
          end;
        end;
        AssertTrue('the caption is drawn before the strip', before > 0);
        AssertEquals('and nothing of it past the strip', 0, past);
      finally
        shot.Free;
      end;
    finally
      bmp.Free;
    end;
  finally F.Free; end;
end;

initialization
  RegisterTest(TFormHelpersTest);
  RegisterTest(TResizeHitForTest);
  RegisterTest(TResizeGutterTest);
  RegisterTest(TResizeEdgesTest);
  RegisterTest(TNcHitTestTest);
  RegisterTest(TNcHitResolveTest);
  RegisterTest(TRestoreDragBoundsTest);
  RegisterTest(TResizeCursorTest);
  RegisterTest(TCaptionButtonTest);
  RegisterTest(TTitleBarTest);
  RegisterTest(TCaptionButtonPaintTest);
  RegisterTest(TTitleBarPaintTest);
  RegisterTest(TRescaleMetricTest);
  RegisterTest(TCaptionButtonHoverGlyphTest);
  RegisterTest(TTyFormTest);
  RegisterTest(TMaximizedChromeTest);
  RegisterTest(TTyFormBackdropTest);
  RegisterTest(TTyMenuFormTest);
  RegisterTest(TCaptionButtonsTest);
  RegisterTest(TTitleBarSwitchesTest);
  RegisterTest(TFormBorderStyleTest);
  RegisterTest(TFormDrivesBarTest);
  RegisterTest(TTitleBarGuardTest);
  RegisterTest(TRollUpTest);
  RegisterTest(TFormStyleOverrideTest);
  RegisterTest(TTitleBarDpiTest);   // a6256: cross-monitor DPI contract for the title bar
  RegisterTest(TControlDpiRoundTripTest);   // ac2363: the same contract for the CONTROLS
  RegisterTest(TTitleBarCaptionGapTest);    // #50: which gap the caption takes

end.
