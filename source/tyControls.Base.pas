unit tyControls.Base;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LMessages, LCLType, LCLVersion,
  BGRABitmap, BGRABitmapTypes, BGRAGradientScanner,
  tyControls.Types, tyControls.Controller, tyControls.StyleModel,
  tyControls.Css.Values, tyControls.Painter, tyControls.IconFont;
const
  { The PPI every size in this library is WRITTEN at: a theme metric, the Width and Height
    a constructor gives its control, the numbers a designer stores in a form file. It is
    also the PPI a control is born at -- see SetParent on TTyGraphicControl. }
  TyDesignPPI = 96;
{$IF LCL_FULLVERSION < 4000000}
  { Same value as LCL 4.0, which added it. Older designers never send it, so a handler
    for it just stays idle there. }
  CM_MASKHITTEST = CM_BASE + 89;
{$ENDIF}
type
  { A host outside the two control bases (forms and frames). }
  ITyControllerHost = interface
    ['{A2B71F16-A881-4D59-88E5-B7C82D73F530}']
    function LocalController: TTyCustomStyleController;
    procedure ParentControllerChanged;
  end;

  ITyStyleable = interface
    ['{A1B2C3D4-0001-0002-0003-000000000001}']
    function GetStyleTypeKey: string;
  end;

  { Implemented by TTyForm: lets a glass control sample the form's pre-blurred
    background. Declared here (not in Form) so Base never `uses` the Form unit. }
  ITyGlassHost = interface
    ['{A1B2C3D4-0001-0002-0003-000000000002}']
    function GlassBackdrop: TBGRABitmap;       // blurred backdrop (nil if no glass)
    function GlassSharpBackdrop: TBGRABitmap;  // unblurred — fills glass corners
    function GlassClientOrigin: TPoint;        // screen coords of the form client (0,0)
    function GlassUnderTitlebar: Boolean;
  end;

  { Marker implemented by TTyTitleBar so the glass gate can detect a control that
    is (or sits inside) the title bar without Base depending on the Form unit. }
  ITyTitleBarTag = interface
    ['{A1B2C3D4-0001-0002-0003-000000000003}']
  end;

  { A container whose chrome -- its frame, its focus ring, the separators between its bands --
    stays whole on top of its children. A windowed child owns its pixels and a
    graphic child is painted after its parent, so either one placed on the frame or across a
    separator used to cut the line. A host hands out its chrome, and:
      * a TTy windowed child paints every ancestor's chrome that passes over it, last
        (TTyCustomControl, after its paint message -- TyPaintAncestorChrome);
      * the host paints its chrome again over its graphic children that reach into it
        (TyPaintChromeOverGraphicChildren);
      * when the chrome changes (ChromeSignature) or a child moves on or off it, the children
        on it repaint.
    A child wholly inside ChromeFreeRect is never touched, and one that declares
    --over-parent-chrome in its StyleOverride opts out (in :root, every control does).
    TyChromeOverlayEnabled turns the whole thing off. }
  ITyChromeHost = interface
    ['{7D2B6A1E-4C3F-4E8A-9B15-2F6E0C9A4D31}']
    { The part of this control no chrome reaches, in its client coordinates. Conservative:
      a child wholly inside it has nothing drawn over it. }
    function ChromeFreeRect: TRect;
    { This control's chrome, painted onto APainter with this control's (0,0) at AOrigin: its
      parent's background in the corners outside its shape, its frame and focus ring, its
      separators -- and nothing else, so the rest of the layer stays transparent. }
    procedure PaintChromeLayer(APainter: TTyPainter; const AOrigin: TPoint);
    { The chrome's look now, as a string that changes whenever one of its pixels would. }
    function ChromeSignature: string;
  end;

  { #172: a control whose Checked (a speed button's Down) and GroupIndex an action drives --
    TTyCheckBox, TTyRadioButton, TTyToggleSwitch and TTySpeedButton, of different lineages, so
    the link asks through this. LCL does the same with TButtonActionLink and
    TSpeedButtonActionLink. }
  ITyActionCheckable = interface
    ['{3C8E5B2A-7F14-4D6B-A0E9-5B71C2D84F36}']
    { Whether its Checked follows the action at all: a speed button only when it can stay
      down and come up again (GroupIndex <> 0 and AllowAllUp), as LCL's. }
    function ActionCheckable: Boolean;
    function GetActionChecked: Boolean;
    { Sets it as the action says, without a click: the action is not run again by the state it
      pushed itself. }
    procedure SetActionChecked(AValue: Boolean);
    { False for a control with no GroupIndex. }
    function HasActionGroupIndex: Boolean;
    function GetActionGroupIndex: Integer;
    procedure SetActionGroupIndex(AValue: Integer);
  end;

  { #172: the action link of an ITyActionCheckable. The action's Checked reaches the control while
    the control still agrees with the action, as LCL's; its GroupIndex always does -- LCL's
    TCustomAction.SetGroupIndex stores the new value before it tells the links, so the agreeing
    test LCL's TSpeedButtonActionLink makes can never pass. }
  TTyCheckActionLink = class(TWinControlActionLink)
  protected
    procedure SetChecked(Value: Boolean); override;
    procedure SetGroupIndex(Value: Integer); override;
  public
    function IsCheckedLinked: Boolean; override;
    function IsGroupIndexLinked: Boolean; override;
  end;

{ #172: what ActionChange does for an ITyActionCheckable -- takes the action's GroupIndex and then
  its Checked; while the form is read (ACheckDefaults) only into a control still at its default. }
procedure TyApplyActionChecked(AControl: TControl; AAction: TObject; ACheckDefaults: Boolean);

type

  { Implemented by TTyForm: lets a child resolve the form's THEMED background colour
    (the TyForm token) instead of the un-themed LCL Color. ApplyChromeTheme only sets
    the LCL Color at RUNTIME, so without this a child's corner-gaps / transparent body
    paint the dark default Color in the DESIGNER. Declared here so Base needn't `uses`
    the Form unit (same decoupling as ITyGlassHost). True + a solid colour, or False. }
  ITyThemedBackground = interface
    ['{A1B2C3D4-0001-0002-0003-000000000004}']
    function ThemedBgColor(out AColor: TTyColor): Boolean;
  end;

  { Implemented by a themed container that cannot be a TTyCustomControl -- TTyFrame, which
    has to descend from TFrame -- so that TyResolveParentBgFill treats it as one. True and
    the background its own style gives it (any kind, alpha as the theme wrote it), laid out
    over its client rect; False when it has none: it shows what is behind it, and the
    resolution goes on to its parent with the rectangle translated. Declared here so Base
    need not use the Frame unit. }
  ITyBackgroundHost = interface
    ['{5E0C7B42-9A1D-4F63-8B2E-6D4A1C3F7E90}']
    function OwnBackground(out AFill: TTyFill): Boolean;
  end;

  { A container's own look does not change between the frames a moving CHILD forces out of it.
    A graphic control's Invalidate damages its PARENT (that is how it gets a background), and
    the parent's Paint then renders its WHOLE client area -- measured at ~23 ns/px once warm,
    so 14.9 ms for a 900x700 page. Three 60 fps instruments on one page therefore ask for
    ~190 full-page re-renders a second, or 282% of a core: unachievable, so frames are dropped
    and the page visibly stutters.

    This caches the rendered result in a DEVICE bitmap. A repaint that FOLLOWS an Invalidate
    re-renders; a repaint that does not -- which is exactly the child-damage case -- blits the
    cache instead, and the blit is clipped by the DC to the damaged rectangle, so it costs the
    child's area rather than the page's.

    The invalidation rule is the whole design: everything that can change a container's look
    (theme, state, caption, font, enabled) already goes through Invalidate, and child damage by
    construction does not. There is no key to enumerate and get wrong. }
  TTyPaintCache = class
  private
    FBmp: TBitmap;
    FValid: Boolean;
    FScale: Integer;               // device pixels per layout pixel the bitmap holds (#83)
    FLayoutW, FLayoutH: Integer;   // the layout size it was rendered for
  public
    destructor Destroy; override;
    procedure Drop;   // mark stale; the bitmap itself is kept for reuse
    { True when the caller must render into Canvas at AW x AH; False when Blit alone will do.
      This one is the device scale 1. }
    function NeedsRender(AW, AH: Integer): Boolean; overload;
    { At the device scale AScale.Scale (of the canvas the cache is blitted to) the bitmap holds
      S times the pixels, and its canvas is registered as a raster canvas: a painter rendering
      into it draws at S and lands 1:1. A change of S is a change of size (#83). }
    function NeedsRender(AW, AH: Integer; const AScale: TTyCanvasScale): Boolean; overload;
    procedure Blit(ACanvas: TCanvas);
    { Blit, transferring only the canvas's clip box (the update box during a paint) rather than
      leaving it to the DC to clip a whole-bitmap copy. The same bytes land. }
    procedure BlitClipBox(ACanvas: TCanvas);
    function Canvas: TCanvas;
    { The bitmap's size in device pixels: S times the layout size; 0 before the first render. }
    function RasterWidth: Integer;
    function RasterHeight: Integer;
  end;

  TTyGraphicControl = class(TGraphicControl, ITyStyleable)
  private
    FStyleClass: string;
    FController, FStyleSource: TTyCustomStyleController;
    FNativeParentPath: Boolean;
    { A9 per-instance StyleOverride: a bare CSS decl block layered on top of the resolved
      theme style. FOvrCache holds the parsed+evaluated set; recomputed only when the text
      or the model's ThemeVersion changes (so var(--...) re-binds on a theme switch). }
    FStyleOverride: string;
    FOvrCache: TTyStyleSet;
    FOvrCacheText: string;
    FOvrCacheVer: Cardinal;
    FOvrCacheValid: Boolean;
    { #98/#99: what StyleMetric read -- 'name|default' -> px in Objects -- for this override
      text, model and theme version }
    FOvrMetrics: TStringList;
    FOvrMetricText: string;
    FOvrMetricModel: TObject;
    FOvrMetricVer: Cardinal;
    { #224: what StyleToken and StyleColor read from the override -- a TTyOverrideReads, see
      the implementation }
    FOvrReads: TObject;
    procedure SetStyleClass(const AValue: string);
    procedure SetStyleOverride(const AValue: string);
    procedure UpdateController;
    procedure SetController(AValue: TTyCustomStyleController);
  private
    FFitThemeVer: Cardinal;    // theme version the AutoSize answer was last fitted for (#114)
    FRefittingStyle: Boolean;
  protected
    FHover, FPressed: Boolean;
    { Set by a control whose AutoSize answer comes from its style (#114): it re-fits when the
      theme changes, which reaches it only as a bare Invalidate. }
    FFitsToStyle: Boolean;
    FDpiAdjusting: Boolean;
    procedure RefitToStyle;
    { Swallows the one silent write TyBornAtDesignPPI makes (#207); every other change goes on. }
    procedure FontChanged(Sender: TObject); override;
    function _AddRef: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
    function _Release: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
    function GetStyleTypeKey: string; virtual; abstract;
    function ActiveController: TTyCustomStyleController;
    function CurrentStates: TTyStateSet; virtual;
    function CurrentStyle: TTyStyleSet;
    { CurrentStyle as it would be in AStates: the theme, this control's font, StyleOverride
      (#113). For a control whose parts are drawn with its OWN type key in states of their own
      -- a segment, a button in a group -- so that the font and every StyleOverride
      declaration reach each part as they reach the control. }
    function StyleInState(const AStates: TTyStateSet): TTyStyleSet;
    { The style a PART of this control draws its text with (#113): AKey's own theme rule -- a
      list row, a cell, a tab, a header section -- with this control's font and StyleOverride's
      text declarations (font-family, font-size, font-weight, color) laid over it, by
      CurrentStyle's rule. Without it a part read the theme alone, so the control's Font and
      StyleOverride never reached the text inside it. AInk False keeps the theme's colour, for
      an accent part (a primary button, a step's marker), and for a row or tab that is drawn
      highlighted, as a native list keeps its highlight ink. A part resolved with
      tysSelected keeps it without being asked; one that marks its current item with
      tysActive passes AInk itself, since the control's own tysActive means pressed. Measure with the same call you draw with. }
    function PartStyle(const AKey, AClass: string; const AStates: TTyStateSet;
      AInk: Boolean = True): TTyStyleSet;
    { FOvrCache, parsed again only when the override text or the theme changed. }
    procedure RefreshOverride(AModel: TTyStyleModel);
    { #225. What this control's OWN StyleOverride says for a token, the theme left out: False
      when the override does not declare it, or declares a value that leads nowhere
      (OwnStyleToken), is no colour (OwnStyleColor) or no length (OwnStyleMetric). For a
      control that lays its own tokens over a part's style, where the theme's value has
      already been taken through the part's rule. Answered from what the control keeps
      (#224): asked again, it parses nothing. }
    function OwnStyleToken(const AName: string; out AText: string): Boolean;
    function OwnStyleColor(const AName: string; out AColor: TTyColor): Boolean;
    function OwnStyleMetric(const AName: string; out AValue: Integer): Boolean;
    { ===== PER-MONITOR DPI: the size floor (see the twin on TTyCustomControl, and
      plans/2026-08-08-permonitor-dpi.md) =====================================

      A control that clamps itself with Constraints computes that clamp in DEVICE px from
      the live Font.PixelsPerInch. LCL's per-monitor pass ALSO scales Constraints
      (TControl.DoAutoAdjustLayout -> TSizeConstraints.AutoAdjustLayout, control.inc:3232),
      and LCL's pass RE-DERIVES the floor for us on the way: ScaleFontsPPI runs first
      (control.inc:4224), the font change reaches TControl.FontChanged -> Invalidate
      (control.inc:623), and every one of these controls recomputes its floor from that
      Invalidate. So one monitor crossing applied the factor TWICE -- exactly the shape
      that made the title bar "far too tall" (tyControls.Form.pas, TyTitleBarDeviceHeight),
      here on the controls instead of the chrome. Measured 96->240->96 on a TTyButton:
      29 -> 175 -> 70 px, and it never comes back, because the inflated floor re-clamps
      the height on the way down. A plain LCL TButton in the same form is exact.

      The cure is the invariant the chrome now obeys: PPI-derived state is a pure function
      of (PPI-independent input, current PPI), never X := f(X). UpdateSizeConstraints
      ALREADY is such a function -- it measures the caption at the current PPI and reads
      the theme, it never reads the old Constraints -- so the fix is not to change how the
      floor is computed but to make sure it is applied ONCE per crossing:

        - during the pass the recompute is suppressed (InDpiAdjust), leaving LCL's own
          proportional scaling of Constraints as the single application, which keeps the
          bounds clamp inside DoAutoAdjustLayout meaningful;
        - after the pass the floor is re-derived exactly at the settled PPI, so what
          finally sits in Constraints is F(PPI) and not a product of round-off factors.

      Call UpdateSizeConstraints (guarded); override DoUpdateSizeConstraints (the work). }
    function InDpiAdjust: Boolean;
    { Re-derive the Constraints floor at the CURRENT PPI. Empty here: most controls have no
      floor and pay nothing. Overridden by every control that writes Constraints. }
    procedure DoUpdateSizeConstraints; virtual;
    { The guarded entry point every call site uses. A no-op while LCL's DPI pass is running
      on this control; see InDpiAdjust's comment for why that is the whole fix. }
    procedure UpdateSizeConstraints;
    procedure AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
      const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer); override;
    { ===== PER-MONITOR DPI: the SECOND latch -- an unset font SIZE =============
      (plans/2026-08-08-permonitor-dpi.md section 5. Twin on TTyCustomControl.)

      Font.Height = 0 means "the widgetset default", i.e. THE AUTHOR NEVER SET A SIZE, and
      that is the representation this library reads: TyResolveFontSize consults the control's
      Font.Size only when it is > 0 (and ParentFont is False), otherwise the THEME decides.
      Font.Size is -Round(Height*72/PixelsPerInch), so Height = 0 IS Size = 0 IS "not set".

      LCL destroys that representation on the first monitor crossing, deliberately and
      irreversibly (TControl.DoScaleFontPPI, control.inc:1972-1973):

        if (AFont.Height = 0) and not (csDesigning in ComponentState) then
          AFont.Height := MulDiv(GetFontData(AFont.Reference.Handle).Height,
                                 AFont.PixelsPerInch, Screen.PixelsPerInch);

      It has to: with Height = 0 a plain LCL control's text would not follow the monitor at
      all. But GetFontData of a realized font is NEVER 0, so this fires on every host and
      every crossing, and afterwards nothing can tell "the author chose 12 pt" from "LCL
      wrote 12 pt on the way past". A ty control then stops being theme-locked -- its caption
      is measured and drawn at whatever height LCL happened to write, forever, and the
      reference in that MulDiv is Screen.PixelsPerInch (the PRIMARY monitor), which agrees
      with the form only on the machine that drew it. On a 144-DPI primary the written size
      is out by 96/144 permanently. Measured in this repo's own console runner, which reports
      Screen.PixelsPerInch = 72: TTyCheckBox's floor went 70x17 -> 78x20 and
      TTyToggleSwitch's width floor 108 -> 126 across ONE 96->240->96 trip, neither coming
      back.

      DoScaleFontPPI is not virtual, so it cannot be replaced; ScaleFontsPPI (its only
      caller, control.inc:872/4224) is, and that is the boundary this guard sits on. Remember
      whether the size was unset, let LCL do its pass, then put "unset" back.

      Three reasons this costs nothing and is not a font-stack rewrite:

        - Font.Height = 0 is PPI-INVARIANT by construction: TFont.SetPixelsPerInch rescales
          Height only `if Height<>0` (font.inc:860), so restoring 0 survives every later
          crossing without any bookkeeping.
        - Font.PixelsPerInch is still set to AToPPI by `inherited`, and that is the number ty
          controls actually scale with -- they draw at MulDiv(ResolveFontSize(style),
          Font.PixelsPerInch, 96). Restoring the height does not stop anything scaling.
        - the blast radius inside this library is one argument: source/ reads Font.Height
          NOWHERE, and reads Font.Size ONLY as TyResolveFontSize's AControlFontSize. So
          "unset" has exactly one meaning to defend.

      What is deliberately NOT done: hardening TyResolveFontSize to distrust a height it did
      not author. That was the other candidate in section 5 and it is strictly worse -- it
      cannot tell an authored 14 pt from a latched one either, so it would have to demote
      BOTH, breaking the explicit-Font.Size contract that TFontCascadeTest pins. Guarding the
      representation keeps the contract intact.

      NOT covered: TTyForm's own font (a different unit, and out of scope for the change that
      added this). It is harmless today -- a latched height reaches ParentFont = True children
      through CM_PARENTFONTCHANGED, and TyResolveFontSize ignores Font.Size entirely while
      ParentFont is True -- but see the plan before assuming that stays true. }
    procedure ScaleFontsPPI(const AToPPI: Integer; const AProportion: Double); override;
    { ===== HiDPI: THE PPI A CONTROL IS BORN AT, AND WHEN IT LEARNS BETTER =========
      (ACTom/TyControls#2, the second half. Twin on TTyCustomControl.)

      This library scales with Font.PixelsPerInch, and LCL creates every TFont carrying the
      SCREEN's PPI (font.inc, TFont.Create). Whatever a control works out from that font
      before somebody corrects it is worked out at the screen's scale -- while the numbers
      it is applied to are still 96-PPI numbers: the Width and Height its own constructor
      wrote, the bounds a caller is about to give it, the form it is about to join (a
      scaled form stays in its design space until TCustomForm.AfterConstruction runs the
      DPI pass).

      At 96 PPI the two agree and nothing shows. At 175% a button's constructor worked out
      a 42 px height floor for a box it had just made 30 px tall, LCL clamped the box to
      42, and the DPI pass then multiplied the CLAMPED box by 1.75: 74 px where 53 was
      meant. A scroll bar multiplied its 12 px thickness by 1.75 in the constructor and the
      pass multiplied it again. A form read from a file escaped -- LCL does not clamp while
      reading and puts every font back at the design PPI when the read is complete
      (TCustomForm.Loaded, FixDesignFontsPPIWithChildren) -- but whatever CODE created did
      not, and that includes every internal child a composite builds in its constructor.

      Two rules, and both are what LCL itself does for a form's own font:
        - a control is BORN in the design space: its font starts at 96, silently
          (TCustomDesignControl.Create does the same for a scaled form's);
        - it takes its PARENT's PPI when it is parented. LCL already does that for a
          ParentFont child (CM_PARENTFONTCHANGED, "PixelsPerInch isn't assigned");
          SetParent covers the child whose font was touched, which would otherwise sit at
          96 on a form that was scaled long ago.
      From there on LCL's DPI pass is the only thing that moves it. }
    procedure SetParent(AParent: TWinControl); override;
    { ===== HiDPI: WHICH AXES THE DPI PASS SCALES ON AN AUTO-SIZED CONTROL ========
      (Twin on TTyCustomControl.)

      LCL's pass leaves an AutoSize control's Width and Height alone, on the grounds that
      the control is about to re-fit itself at the new PPI (TControl.ShouldAutoAdjust). That
      is true of an axis AutoSize decides -- and most controls here decide only ONE. A push
      button, a check box, a toggle switch propose a width and answer 0 for the height,
      because the height belongs to whoever lays the row out; a wrapping label takes its
      width as given and works out only how tall that makes it. The axis nobody re-fits was
      simply never scaled: at 175% an auto-sized button stayed 30 px tall beside 53 px
      neighbours, and an auto-sized wrapping label kept its 96-PPI width, broke its text
      into twice the lines and ran into whatever stood below it.

      So the question is put to the control: an axis it has no preferred size on is an
      axis the pass has to scale. LCL makes the same split by hand for the controls it
      knows (TCustomEdit and TCustomComboBox scale their width whatever AutoSize says). }
    procedure ShouldAutoAdjust(var AWidth, AHeight: Boolean); override;
    procedure DrawFrame(APainter: TTyPainter; const ARect: TRect; const AStyle: TTyStyleSet);
    { THE POINTER MOVED -- not the model, not the theme, not the layout.

      Hover, press, release and focus all end here, and the default answer is
      the same full Invalidate they used to call directly. It is a separate
      method so a control that CACHES what it drew can tell the two apart:
      Invalidate is "everything you knew may be wrong", and a pointer crossing
      the border is not that. TTyCustomAdvanceChart overrides it to keep a static
      layer that costs a rebuild and a relayout to redraw.

      Overriding it does not make a control interactive; it only chooses which
      repaint a state change asks for. }
    procedure PointerStateChanged; virtual;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The post-draw hook's entry point on the GRAPHIC side. See the body: it is here, one
      level ABOVE Paint, because every control's Paint ends in a composite that would
      overwrite anything an OnPaint handler drew. }
    procedure WndProc(var TheMessage: TLMessage); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Invalidate; override;
    function GetVersion: string;
    { #98/#99. A theme length token, in logical px, as this control reads it: a '--'
      declaration in its own StyleOverride wins (e.g. '--listview-text-margin: 8px'), then
      the theme's value, then ADefault. A control that reads its layout tokens through this
      can be adjusted on its own in CSS, without a property and without touching the
      theme; see docs/tycss-reference.md 3.4. Without a StyleOverride it is exactly
      ActiveController.Metric. }
    function StyleMetric(const AName: string; ADefault: Integer): Integer;
    { #101. A theme token's TEXT as this control reads it, for a token chosen by a word or a
      list ('--treeview-lines: classic', '--treeview-lines-style: 6px 3px'): a '--'
      declaration in its own StyleOverride wins, then the theme's value, then ADefault. A
      value that is nothing but a reference -- var(--x) or a bare --x -- is followed; one that
      leads nowhere is no answer. The theme's answer is kept until the theme changes (#203),
      and the StyleOverride's until its text, the theme or the controller changes (#224). }
    function StyleToken(const AName: string; const ADefault: string = ''): string;
    { #101. A colour token as this control reads it, the same way round; a value that is not
      a colour is no answer. }
    function StyleColor(const AName: string; ADefault: TTyColor): TTyColor;
    { 4.0: published by every final class, not here (LCL TControl publishes none of these).
      The universal properties (Enabled, Font, OnClick, ...) stay at their LCL visibility;
      these four are the library's own and live in public. }
    { Read-only library version (TyVersion); the design-time editor for this property opens
      the About dialog. }
    property Version: string read GetVersion;
    property StyleClass: string read FStyleClass write SetStyleClass;
    { A9: a per-instance CSS declaration block (e.g. 'border-color: var(--accent);')
      applied on top of the theme for THIS control only. May reference var(--...) tokens,
      which resolve against the active theme. A malformed value is skipped, never fatal. }
    property StyleOverride: string read FStyleOverride write SetStyleOverride;
    property Controller: TTyCustomStyleController read FController write SetController;
  end;

  TTyCustomControl = class(TCustomControl, ITyStyleable)
  private
    {$IFDEF LCLGTK3}
    FEraseThemeVer: Cardinal;   // theme version the erase Colour was derived from; 0 = never
    FInEraseRefresh: Boolean;
    {$ENDIF}
    FStyleClass: string;
    FController, FStyleSource: TTyCustomStyleController;
    FNativeParentPath: Boolean;
    { A9 per-instance StyleOverride (mirrors the TTyGraphicControl twin — the two base
      classes share no ancestor, so the field + setter + cache are duplicated). }
    FStyleOverride: string;
    FOvrCache: TTyStyleSet;
    FOvrCacheText: string;
    FOvrCacheVer: Cardinal;
    FOvrCacheValid: Boolean;
    { #98/#99: what StyleMetric read -- 'name|default' -> px in Objects -- for this override
      text, model and theme version }
    FOvrMetrics: TStringList;
    FOvrMetricText: string;
    FOvrMetricModel: TObject;
    FOvrMetricVer: Cardinal;
    { #224: what StyleToken and StyleColor read from the override -- a TTyOverrideReads, see
      the implementation }
    FOvrReads: TObject;
    { ITyChromeHost: the chrome as this host last painted it -- its ChromeSignature
      (the one the windowed children were last repainted for) and its ChromeFreeRect. The
      children's bands read these instead of asking the host again; FChromeKnown says they
      have been taken. }
    FChromeSig: string;
    FChromeFree: TRect;
    FChromeSize: TSize;
    FChromeKnown: Boolean;
    {$IFDEF LCLWin32}
    FChromeInvalidationGeneration: QWord;
    FChromeInvalidatedWindow: HWND;
    {$ENDIF}
    // ITyChromeHost: this host's kept chrome layer (TyChromeKeepLayers), and what it was drawn for
    FChromeCache: TBGRABitmap;
    FChromeCacheKey: string;
    procedure SetStyleClass(const AValue: string);
    procedure SetStyleOverride(const AValue: string);
  private
    FFitThemeVer: Cardinal;    // theme version the AutoSize answer was last fitted for (#114)
    FRefittingStyle: Boolean;
    FStyleLayoutVer: Cardinal; // #146: theme version StyleLayoutChanged last ran for
    FStyleLayoutDirty: Boolean;// #146: StyleClass, StyleOverride, Controller or Font changed
    FInStyleLayout: Boolean;
    procedure CheckStyleLayout;
  private
    { The LCL Color this control last gave itself (KeepColorThemed). A Color that is no
      longer this one was set by somebody else, and is theirs. }
    FThemedColor: TColor;
    FThemedColorSet: Boolean;
    FInThemedColor: Boolean;
    function ColorIsThemed: Boolean;
    function ParentColorIsStored: Boolean;
    { A CONTAINER'S LCL COLOR IS WHAT IS BEHIND ITS CHILDREN. At run time, never in the
      designer. A plain LCL control with ParentColor paints its parent's LCL Color, and a
      TyControls control on such a plain control fills the corners outside its shape with
      that colour (TyResolveParentBgFill, GetColorResolvingParent). On a themed container
      that was the widgetset's default -- clBtnFace under a dark panel -- because the theme
      paints the container and never told LCL. So a control that takes children carries the
      colour: its own background when solid, composited over what is behind it when
      translucent, what is behind it when it has none, the centre of a gradient (the exact
      slice is what TTyFrame is for). Read in the REST state, so a hover does not move it.

      Called where the answer can change and nowhere else: from CheckStyleLayout (the theme,
      StyleClass, StyleOverride, Controller -- once per change, never from a paint), when
      the parent's colour changes or the control gets a parent (CM_PARENTCOLORCHANGED, which
      LCL sends for both and which carries a change down a chain of containers), and once
      the form file is read. It assigns only a colour that differs, and only over a colour
      that is not somebody else's: a Color the application set stays until it is set back
      to clDefault. }
    procedure KeepColorThemed;
  protected
    FHover, FPressed: Boolean;
    { Set by a control whose AutoSize answer comes from its style (#114): it re-fits when the
      theme changes, which reaches it only as a bare Invalidate. }
    FFitsToStyle: Boolean;
    FDpiAdjusting: Boolean;
    procedure RefitToStyle;
    { Whether this control keeps its LCL Color themed for the controls on it
      (KeepColorThemed): by default, a control that accepts child controls. One that gives
      itself a Color for its own reasons answers False. }
    function ThemesChildBackdrop: Boolean; virtual;
    { The colour KeepColorThemed assigned is derived, not set: it is not written to a form
      file, nor is the ParentColor = False that comes with assigning one -- in a descendant
      that publishes them, at run time, the only place the colour exists. }
    function ColorIsStored: Boolean; override;
    property ParentColor stored ParentColorIsStored;
    procedure Loaded; override;
    { #146: the theme, StyleClass, StyleOverride, Controller or Font changed, so what the style
      decides about the layout -- padding, a border, a caption band, a row pitch -- may have
      moved. Once per change, from Invalidate (a theme switch reaches a control only as that).
      Default: realign the children. A control that places its own parts overrides it. }
    procedure StyleLayoutChanged; virtual;
    { #146: after the children have the new font too (TWinControl tells them last). }
    procedure FontChanged(Sender: TObject); override;
    procedure UpdateController;
    procedure SetController(AValue: TTyCustomStyleController); virtual;
    function _AddRef: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
    function _Release: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
    function GetStyleTypeKey: string; virtual; abstract;
    function ActiveController: TTyCustomStyleController;
    function CurrentStates: TTyStateSet; virtual;
    function CurrentStyle: TTyStyleSet;
    { CurrentStyle as it would be in AStates: the theme, this control's font, StyleOverride
      (#113). For a control whose parts are drawn with its OWN type key in states of their own
      -- a segment, a button in a group -- so that the font and every StyleOverride
      declaration reach each part as they reach the control. AExtraClass is a class the
      control is in for the moment, after StyleClass and any on-titlebar: a theme rule
      written for it (`TyKey.class:state`) applies on top of the plain ones (#324). }
    function StyleInState(const AStates: TTyStateSet;
      const AExtraClass: string = ''): TTyStyleSet;
    { The style a PART of this control draws its text with (#113): AKey's own theme rule -- a
      list row, a cell, a tab, a header section -- with this control's font and StyleOverride's
      text declarations (font-family, font-size, font-weight, color) laid over it, by
      CurrentStyle's rule. Without it a part read the theme alone, so the control's Font and
      StyleOverride never reached the text inside it. AInk False keeps the theme's colour, for
      an accent part (a primary button, a step's marker), and for a row or tab that is drawn
      highlighted, as a native list keeps its highlight ink. A part resolved with
      tysSelected keeps it without being asked; one that marks its current item with
      tysActive passes AInk itself, since the control's own tysActive means pressed. Measure with the same call you draw with. }
    function PartStyle(const AKey, AClass: string; const AStates: TTyStateSet;
      AInk: Boolean = True): TTyStyleSet;
    { FOvrCache, parsed again only when the override text or the theme changed. }
    procedure RefreshOverride(AModel: TTyStyleModel);
    { #225. What this control's OWN StyleOverride says for a token, the theme left out: False
      when the override does not declare it, or declares a value that leads nowhere
      (OwnStyleToken), is no colour (OwnStyleColor) or no length (OwnStyleMetric). For a
      control that lays its own tokens over a part's style, where the theme's value has
      already been taken through the part's rule. Answered from what the control keeps
      (#224): asked again, it parses nothing. }
    function OwnStyleToken(const AName: string; out AText: string): Boolean;
    function OwnStyleColor(const AName: string; out AColor: TTyColor): Boolean;
    function OwnStyleMetric(const AName: string; out AValue: Integer): Boolean;
    { ===== PER-MONITOR DPI: the size floor ===================================
      The twin of the block on TTyGraphicControl -- read it there. Duplicated, not shared,
      because the two bases descend from TGraphicControl and TCustomControl and have no
      common ancestor below TControl; five of the six controls that own a floor
      (TTyButton, TTyCheckBox, TTyRadioButton, TTyToggleSwitch, TTyButtonGroup) are on
      this side and TTyLabel is on the other. }
    function InDpiAdjust: Boolean;
    procedure DoUpdateSizeConstraints; virtual;
    procedure UpdateSizeConstraints;
    procedure AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
      const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer); override;
    { The SECOND latch. Twin of the one on TTyGraphicControl -- read it there. }
    procedure ScaleFontsPPI(const AToPPI: Integer; const AProportion: Double); override;
    { Born in the design space, the parent's PPI on parenting. Twin of the one on
      TTyGraphicControl -- read it there. }
    procedure SetParent(AParent: TWinControl); override;
    { The axes AutoSize does not decide are scaled by the DPI pass. Twin of the one on
      TTyGraphicControl -- read it there. }
    procedure ShouldAutoAdjust(var AWidth, AHeight: Boolean); override;
    {$IFDEF LCLGTK3}
    { LCL-GTK3 is the only widgetset that never clears a damaged region -- see the body. This
      hands its remaining clear a colour to work with, ONCE per theme change. }
    procedure RefreshGtk3EraseColor;
    {$ENDIF}
    { 这个子控件在自己的矩形上**替父控件画了一截框**(边框、焦点环、父控件的底色)。
      答 True 的子控件在父控件 Invalidate 时跟着重画 —— 父控件的框变了(获得焦点出了焦点环、
      悬停换了边框色、禁用、换 StyleClass),而窗口化子控件那块矩形父控件自己画不进去,
      不跟着重画就会留着上一帧的框。默认 False。今天只有贴边的内嵌滚动条答 True。 }
    function PaintsParentFrame: Boolean; virtual;
  public
    { 见 PaintsParentFrame:父控件的框一变,替它画框的子控件一起重画。GTK3 下还要先给
      擦除色一次机会(见 RefreshGtk3EraseColor)。 }
    procedure Invalidate; override;
  protected
    function ResolveFontSize(const AStyle: TTyStyleSet): Integer;
    procedure DrawFrame(APainter: TTyPainter; const ARect: TRect; const AStyle: TTyStyleSet);
    { For a control whose content runs to its edges -- a table's header band, a row's fill -- and
      so over its own frame. Together they are DrawFrame with the content in the middle:
      DrawFrameUnderContent draws what lies under the content and keeps what lies under the rounded
      corners; DrawFrameOverContent gives those corners back outside the arc, draws the border and
      focus ring, and frees AGround. }
    function DrawFrameUnderContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet): TBGRABitmap;
    procedure DrawFrameOverContent(APainter: TTyPainter; const ARect: TRect;
      const AStyle: TTyStyleSet; AGround: TBGRABitmap);
    { The mark on a sorted header section, in the middle of AZone: one for the grid, the list view
      and the tree. --sort-glyph: chevron | arrow | triangle | none; --sort-glyph-size;
      --sort-glyph-color, by default AInk. AHint: the faint one on a column that is not sorted but
      could be; --sort-glyph-unsorted-color. }
    procedure DrawSortMark(APainter: TTyPainter; const AZone: TRect; AAscending: Boolean; AInk: TTyColor;
      AHint: Boolean = False);
    { Paint ARect with the form's sharp photo slice ONLY when an image-backed glass
      host is reachable; returns whether it painted. For control regions OUTSIDE the
      styled frame (a group-box caption band, the empty part of a tab header strip)
      so they read as the form's photo on image themes. A no-op (False) off-image and
      headless, so the caller's existing opaque/transparent path is left untouched. }
    function FillSharpBackdrop(APainter: TTyPainter; const ARect: TRect): Boolean;
    { FillSharpBackdrop with this control's (0,0) at AOrigin on APainter: ARect is still the
      control's own slice, drawn AOrigin further on -- for a chrome layer laid over a child. }
    function FillSharpBackdropAt(APainter: TTyPainter; const ARect: TRect;
      const AOrigin: TPoint): Boolean;
    { See TTyGraphicControl.PointerStateChanged -- the same seam, on the
      windowed twin, and the one this library actually needed: the chart is a
      windowed control with a cached static layer. }
    procedure PointerStateChanged; virtual;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The post-draw hook's entry point on the WINDOWED side -- TWinControl.PaintHandler's
      single funnel into Paint. See the body for why it cannot live in Paint itself. }
    procedure PaintWindow(DC: HDC); override;
    { BORDERWIDTH IS EXTRA INNER PADDING (#115), in logical px like every other length here:
      the themed frame stays at the edge and what sits inside moves in. Children move in
      here, for every control; a control that draws its own content (BorderWidthIsPadding)
      also has it added to CurrentStyle's padding, so its paint, hit-testing, caret and
      preferred size all move in together. LCL publishes BorderWidth on its containers and
      views and insets the same way (TCustomPanel.Paint, TCustomTreeView). }
    procedure AdjustClientRect(var ARect: TRect); override;
    { True for a control that draws its content itself rather than hosting children: the
      default, unless it accepts controls. A container that also adds its own padding in
      AdjustClientRect keeps the answer False, so the width is not counted twice. }
    function BorderWidthIsPadding: Boolean; virtual;
    { Repaints on a font change up the parent chain (TyParentChainFontChanged, #112). And
      ITyChromeHost: after the paint message -- the control and its graphic children drawn --
      the chrome overlay: a host takes its chrome as it is now (CheckChromeChanged) and paints
      it over its graphic children; every control paints its ancestors' chrome over itself. }
    procedure WndProc(var TheMessage: TLMessage); override;
    { The window is told to cancel its modes (Windows sends it to a window being disabled - a
      tool button whose action an idle update turns off): the mouse capture is let go when this
      control or one inside it holds it. LCL's TControl.WMCancelMode lets go of whoever holds
      it, which ended another control's drag in the middle (#256: a drag that selects text in a
      rich edit's table stopped when Insert Table's button was disabled). Themed controls
      only: a plain LCL windowed control (a TButton, a TEdit with an action) disabled during
      another control's drag still ends it through LCL's own handler. On GTK, Qt and Cocoa the
      message comes only from LCL itself (ShowModal, HandleException), sent to the capture's
      holder, so nothing changes there. }
    procedure LMCancelMode(var Message: TLMessage); message LM_CANCELMODE;
    { ITyChromeHost. A move or a resize on or off an ancestor's chrome repaints this control, whose
      pixels the OS may otherwise carry along with the old chrome on them. }
    procedure DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    { For an ITyChromeHost: take its ChromeSignature and ChromeFreeRect, once per paint,
      for the bands to read; when the signature changed since the last call, repaint the
      windowed children on the chrome -- as it is now and as it was. Called as each paint's
      overlay starts. }
    procedure CheckChromeChanged;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function GetVersion: string;
    { BorderWidth in device px (#115). }
    function BorderInsetPx: Integer;
    { #98/#99. A theme length token, in logical px, as this control reads it: a '--'
      declaration in its own StyleOverride wins (e.g. '--listview-text-margin: 8px'), then
      the theme's value, then ADefault. A control that reads its layout tokens through this
      can be adjusted on its own in CSS, without a property and without touching the
      theme; see docs/tycss-reference.md 3.4. Without a StyleOverride it is exactly
      ActiveController.Metric. }
    function StyleMetric(const AName: string; ADefault: Integer): Integer;
    { #101. A theme token's TEXT as this control reads it, for a token chosen by a word or a
      list ('--treeview-lines: classic', '--treeview-lines-style: 6px 3px'): a '--'
      declaration in its own StyleOverride wins, then the theme's value, then ADefault. A
      value that is nothing but a reference -- var(--x) or a bare --x -- is followed; one that
      leads nowhere is no answer. The theme's answer is kept until the theme changes (#203),
      and the StyleOverride's until its text, the theme or the controller changes (#224). }
    function StyleToken(const AName: string; const ADefault: string = ''): string;
    { #101. A colour token as this control reads it, the same way round; a value that is not
      a colour is no answer. }
    function StyleColor(const AName: string; ADefault: TTyColor): TTyColor;
    { 4.0: published by every final class, not here (LCL TControl publishes none of these).
      The universal properties (Enabled, Font, OnClick, ...) stay at their LCL visibility;
      these four are the library's own and live in public. }
    { Read-only library version (TyVersion); the design-time editor for this property opens
      the About dialog. }
    property Version: string read GetVersion;
    property StyleClass: string read FStyleClass write SetStyleClass;
    { A9: per-instance CSS declaration block applied on top of the theme for THIS control
      only. May reference var(--...) tokens (resolved against the active theme); a
      malformed value is skipped, never fatal. }
    property StyleOverride: string read FStyleOverride write SetStyleOverride;
    property Controller: TTyCustomStyleController read FController write SetController;
  end;

{ THE CONTROL'S OWN FONT OVER THE THEME (#92). With ParentFont False -- the author set
  something on this control's Font -- what they set is laid over the theme's style: the name
  unless it is LCL's 'default'; bold, italic, underline and strikeout (TyFontWeightWithStyle;
  a font with none of them leaves the theme's weight alone, since "not bold" and "never set"
  look the same); the colour unless it is clDefault, in every state but disabled, where the
  theme's disabled colour stays, as a native control greys out. The size has its own rule
  (TyResolveFontSize). With ParentFont True the theme decides, as it always has. CurrentStyle
  calls this between the theme and StyleOverride, so a per-control override still wins and
  measuring and drawing read the same style. }
procedure TyApplyControlFont(var AStyle: TTyStyleSet; AFont: TFont; AParentFont: Boolean;
  const AStates: TTyStateSet); overload;
{ The same for AControl's font, which is what CurrentStyle calls (#112), with two changes.
  An attribute counts when it was SET below the form, on the control or on a container it
  inherits from: walking up from AControl, the attribute differs from the parent's at some
  step before the walk reaches the top-level window. Equal all the way up, it is the form's,
  and the form-wide font is the theme's (--font-family, --font-size-base): a form is always
  ParentFont = False, so whether its font was set cannot be told, and a form converted from
  Delphi carries Tahoma and clWindowText. ParentFont needs no test -- a ParentFont child holds
  a copy of its parent's font, so the walk goes on through it -- and an unparented control
  counts its own values unless ParentFont is True. And the size counts too: it goes into AStyle.FontSize, so the theme's
  size for the control's type no longer wins over it, while StyleOverride, merged after,
  still does. A value set equal to the container's is the container's. }
procedure TyApplyControlFont(var AStyle: TTyStyleSet; AControl: TControl;
  const AStates: TTyStateSet); overload;
{ The Font.Size that counts for AControl by that rule, or 0 when the theme decides. For a
  control that sizes some text of its own -- a dial's figure, a gauge's value -- and keeps its
  own default unless the author set a size (#113). }
function TyControlFontSize(AControl: TControl): Integer;
{ A shortcut chord: Ctrl, or Cmd on macOS, but not Alt (#150). Windows reports AltGr as
  Ctrl+Alt, and AltGr with A, C, X, V, Y or Z types a letter on Polish, Czech, Hungarian and
  other keyboards -- taken for Ctrl, it selected all, copied, cut, pasted or undid instead.
  LCL's native edits take Ctrl+Alt for no shortcut either. }
function TyIsShortcutShift(AShift: TShiftState): Boolean;
{ AControl and every parent up to its form are Visible (#142): what an accelerator asks, as
  LCL's buttons ask CanFocus. A control on a hidden page or in a hidden panel cannot be what
  the user meant, and took the key from the visible control with the same one. The form's own
  visibility is not asked, so the answer is the same before the form shows. }
function TyShownInForm(AControl: TControl): Boolean;
{ AStates, or [tysDisabled] when AControl -- or one of its parents -- is disabled (#118): for a
  part a control resolves with states of its own, which would otherwise never look disabled. }
function TyStatesUnlessDisabled(AControl: TControl; const AStates: TTyStateSet): TTyStateSet;

type
  { #154: a cursor a control shows for a while over part of itself -- a divider, a resize
    edge -- is lent: what Cursor held before is kept here and given back, so a Cursor the
    application or the designer set is not lost on the next mouse move. }
  TTyCursorLoan = record
    Saved: TCursor;
    Lent: Boolean;
  end;

{ AOn: AControl shows AWith, its own cursor kept in ALoan. Not AOn: it gets its own back. }
procedure TyLendCursor(AControl: TControl; var ALoan: TTyCursorLoan; AOn: Boolean;
  AWith: TCursor);

{ #150: for a control that puts typed characters in itself, in UTF8KeyPress. LCL calls that
  first and KeyPress after, so OnKeyPress came too late to stop a character (Key := #0) or
  change it. Asked here first, the way LCL's DoKeyPress asks -- a form's key preview, then
  OnKeyPress. False: stopped, and AUTF8Key is ''. Only a printable ASCII character is asked,
  as LCL sends KeyPress for those; once the control has taken it, it clears AUTF8Key
  (TyKeyPressAsked says when), so LCL does not ask again. }
function TyAskKeyPress(AControl: TWinControl; var AUTF8Key: TUTF8Char): Boolean;
function TyKeyPressAsked(const AUTF8Key: TUTF8Char): Boolean;

const
  { Keys typed closer together than this, in milliseconds, run into one type-ahead search (the
    list box's, the combo box's, a pick-list cell's); a longer pause starts it over. }
  TyTypeAheadPauseMs = 600;

var
  { The clock that pause is measured by, in milliseconds; nil is GetTickCount64. A test sets it
    to hold the clock still or move it on, so the keys it types run together -- or do not --
    however busy the machine is (#342). }
  TyTypeAheadClock: function: QWord = nil;

{ TyTypeAheadClock's reading, or GetTickCount64 when it is nil. }
function TyTypeAheadTicks: QWord;

{ Shared font-size resolution for every ty control (windowed AND graphic — the label family
  each carried its own copy). Priority:
    1. the typeKey's own theme font-size (AStyle.FontSize);
    2. an EXPLICITLY-set control Font.Size (AParentFont=False — an OI/code override to honour);
    3. the theme's --font-size-base var, via AController;
    4. an inherited control Font.Size / a readable 9px default.
  Step 3 is the fix for "file-skins render font-enlarged": a skin's own `TyButton {}` (etc.) rule
  suppresses the built-in typeKey layer under the all-or-nothing cascade — INCLUDING its
  `font-size: var(--font-size-base)` — so AStyle.FontSize=0 and the control would otherwise fall
  through to its INHERITED OS/system font (larger at real DPI). The --font-size-base var survives
  the skin load (vars merge separately), and ty controls are theme-locked, so their size follows
  the theme, not the inherited system font. (Headless masks the bug: rootless Font.Size is 0.) }
function TyResolveFontSize(const AStyle: TTyStyleSet; AParentFont: Boolean;
  AControlFontSize: Integer; AController: TTyCustomStyleController): Integer;

{ The height a one-line field asks for under AutoSize (#114): one line of AStyle's font at
  AFontSize, plus its vertical padding and border, at APPI -- what TTySpinEdit has always
  answered, now shared by the edits, the combo boxes and the other one-line controls. LCL's
  TEdit answers the same way: height from the font, width left to the form. }
function TyFieldPreferredHeight(const AStyle: TTyStyleSet; AFontSize, APPI: Integer): Integer;

{ Resolve the background a windowed child should composite onto (it does not inherit its
  parent's painted bg, so corner-gaps / transparent fills would otherwise show the child's
  own window colour), as a FILL and at the child's own position. Styleable parent -> its
  themed CurrentStyle; a TTyForm parent -> its themed TyForm bg (via ITyThemedBackground,
  correct at design time too); otherwise the parent's raw LCL Color. False only when there
  is no parent.

  ARect is in the CHILD's paint space (what TyFillParentBg is handed), and the fill comes
  back in that same space: hand it straight to APainter.FillBackground(ARect, ...) and the
  result is the parent's backdrop where the child covers it. That is what a gradient parent
  needs -- a windowed child gets its own SLICE of the sweep instead of one flat colour, so
  it stops reading as a rectangular hole punched in the ramp. The returned fill is always
  OPAQUE (see the alpha notes in the body).

  ARest asks for the backdrop as it is at REST: every styled parent on the way up is read in
  its normal state, not the hover or focus it happens to be in. For an answer that is kept
  (the LCL Color a container carries for its plain children), not painted now.
  Exposed for tests. }
function TyResolveParentBgFill(AChild: TControl; const ARect: TRect;
  out AFill: TTyFill; ARest: Boolean = False): Boolean;
{ The styled-parent half of the above, for a container asking about itself: the opaque
  backdrop AContainer shows over ARect (in its own client space) when it is drawn in AStyle.
  No background, or a fully transparent one, is what is behind the container; a partly
  transparent one is composited over that; a gradient is the slice ARect covers. False when
  nothing can be said (an image background, or no background and no parent). }
function TyStyledBackdropFill(AContainer: TControl; const AStyle: TTyStyleSet;
  const ARect: TRect; out AFill: TTyFill; ARest: Boolean = False): Boolean;

{ The one-colour form of the above, for callers that can only take a TTyColor: an erase
  brush, an opacity floor, the corner gaps outside a rounded silhouette. Samples the fill
  at the child's own CENTRE -- see TyFillCentreColor for why that point and no other.
  Exposed for tests. }
function TyResolveParentBg(AChild: TControl; out AColor: TTyColor): Boolean;
{ The one colour that stands for AFill over ARect: its value at the rect's centre (see the
  implementation for why that point). Public so the samplers can be checked against the
  painter; a solid fill answers its own colour. }
function TyFillCentreColor(const AFill: TTyFill; const ARect: TRect): TTyColor;

{ Fill ARect with AControl's backdrop: the form's photo/glass on an image theme, else
  the OPAQUE resolved parent background (solid); a no-op only when there is no parent
  and no image host. Exposed so controls with regions DrawFrame does not cover (e.g. a
  group box caption band) can fill them opaque instead of leaving transparent pixels. }
procedure TyFillParentBg(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
{ Push AStyle's opacity onto APainter so EndPaint dims the whole control when it carries
  one — chiefly ':disabled { opacity }'. DrawFrame already does this; controls that PAINT
  THEIR OWN frame (the instruments: Dial, Rating, Meter, clocks, colour pickers…) must call
  this from their Paint with the state-resolved style, or their disabled opacity is dead.
  Dims TOWARD the opaque parent background (not toward transparency) — see TTyPainter.EndPaint
  and DrawFrame's note. A no-op when AStyle has no opacity. }
procedure TyApplyStyleOpacity(AControl: TControl; APainter: TTyPainter;
  const AStyle: TTyStyleSet);
{ v3/C5. Draw a control glyph: if the active theme sets ATokenName (e.g. '--glyph-check')
  to a valid override '"Family" "\cp"', render that icon-font glyph; otherwise draw the
  built-in vector AVectorKind. A valid override is honoured even if it yields no ink (the
  theme asked for it); only an unset/malformed token falls back to the vector. The second
  overload derives the token from the kind (--glyph-<kind>) — the 1-line form for the many
  P.DrawGlyph(rect, kind, ...) call sites. }
{ APadLogical is forwarded to TTyPainter.DrawGlyph and defaults to ITS default (4 logical px
  PER SIDE). That default suits a glyph drawn inside a control's whole rect (a caption button),
  where the pad IS the air around the mark. It is wrong for a caller that already measured a
  DEDICATED slot from a size token: 4+4 (+1 for the inclusive right edge) eats 9 logical px, so
  a 12px slot leaves a 3px mark — an unreadable smudge, not an arrow. Such callers pass a small
  pad so the slot's token size means the MARK's size. ~12px is otherwise the practical floor. }
procedure TyDrawGlyph(APainter: TTyPainter; AController: TTyCustomStyleController;
  const ARect: TRect; const ATokenName: string; AVectorKind: TTyGlyphKind;
  AColor: TTyColor; AThickness: Integer; APadLogical: Integer = 4); overload;
procedure TyDrawGlyph(APainter: TTyPainter; AController: TTyCustomStyleController;
  const ARect: TRect; AVectorKind: TTyGlyphKind; AColor: TTyColor; AThickness: Integer;
  APadLogical: Integer = 4); overload;
{ A part drawn inside a control -- a tab, a scroll or track thumb -- filled and framed the way a
  control's own frame is (DrawFrame): the render-style preset expanded, the fill, then a two-tone
  bevel or a plain border when the style resolves one. These parts used to take only the fill, so
  a skin could not give a tab or a thumb an edge at all; a style that declares no border is still
  only filled, exactly as before. }
procedure TyFillSubElement(APainter: TTyPainter; const ARect: TRect; const AStyle: TTyStyleSet;
  const ACorners: TTyCorners);
{ v3/C5. Try to draw a theme glyph override into ARect; True = drawn (icon path), False =
  unset/malformed so the CALLER draws its own default (used where the default isn't a plain
  vector kind, e.g. the drop chevron). And the canonical token for a vector kind. }
function TyTryDrawGlyphOverride(APainter: TTyPainter; AController: TTyCustomStyleController;
  const ARect: TRect; const ATokenName: string; AColor: TTyColor): Boolean;
{ #223. The same for a glyph token's TEXT ('"Family" "\e5ca"') that the caller has read
  itself -- a control that takes the token from its own StyleOverride, through StyleToken --
  where TyTryDrawGlyphOverride looks a name up in the theme. False for '' and for a text that
  is no glyph token. }
function TyTryDrawGlyphText(APainter: TTyPainter; const ARect: TRect; const AToken: string;
  AColor: TTyColor): Boolean;
function TyGlyphKindToken(AKind: TTyGlyphKind): string;
{ The largest CENTRED SQUARE inside ARect. A spinner's button half is wide and short (18 x 14
  on a 28px field), and DrawGlyph derives its mark from min(width, height) AFTER the pad comes
  off both axes -- so on the raw half the pad is measured against 18 while the mark is limited
  by 14, and the arrow comes out a couple of pixels tall. Squaring first makes the pad and the
  mark agree. TTyFloatSpinEdit worked this out first and kept it to itself; the other five
  spinner/scroller sites were in the hole it had climbed out of. }
function TySquareGlyphBox(const ARect: TRect): TRect;
{ The drop chevron, sized from the theme. Every drop field draws the same mark, so the size is
  read from --glyph-chevron-size in ONE place rather than at nine call sites; it was a literal
  default on TTyPainter.DrawDropChevron that no caller overrode, which made it the only visual
  value in this path a skin or a density axis could not reach. The theme's '--glyph-dropdown'
  replaces it HERE as well: only three of the nine drop fields used to ask for it themselves,
  so a skin that swapped the mark changed a combo box and left a date picker beside it alone. }
procedure TyDrawDropChevron(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AZoneRect: TRect; AColor: TTyColor);
{ A drop field's button zone, logical px: the spin buttons' column (--field-button-width) plus
  --field-drop-pad on EACH side, so the V has room around it as every desktop gives it --
  centred in the bare 18px column it sat 5px from the border. One function, because the
  combo box, the combo edit, the date picker and the tree select each measured the zone for
  their paint, their hit test and their inline editor; a cascader adds the same pad to its
  own --cascader-button-width (TyDropZonePad). }
function TyDropZoneWidth(AController: TTyCustomStyleController): Integer;
function TyDropZonePad(AController: TTyCustomStyleController): Integer;
{ v3/D. Expand a render-style family preset (bevel3d / inset3d) into the border style, width
  and colour and the square corners it stands for -- only what the theme did not set itself.
  What DrawFrame draws from; exported (#334) so a widget inside a field measures the same frame
  the field drew. }
procedure TyApplyRenderStyle(var AStyle: TTyStyleSet; var ACorners: TTyCorners);
{ Every OTHER disclosure chevron -- a tree node's, a submenu's, a list group's, an expander's,
  a cascader branch's -- through one routine, so they are one mark: TTyPainter.DrawChevron at
  --glyph-chevron-size, centred in AZoneRect (the slot places it, it does not size it), in the
  same ink as the drop chevron. AKind = tgChevronDown / Right / Left / Up. The theme's
  --glyph-chevron-<direction> replaces it, as it does wherever that kind is drawn. }
procedure TyDrawChevron(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor);
{ The navigation arrow -- Back, Forward, Up (#264) -- through one routine, as the chevrons go
  through TyDrawChevron: TTyPainter.DrawNavArrow at --glyph-arrow-size (default
  TyNavArrowSize), centred in AZoneRect, in the chevrons' ink (TyChevronInk), so the marks of
  a row of fields and buttons are one weight. AKind = tgArrowLeft / Right / Up / Down. The
  theme's --glyph-arrow-<direction> replaces it, as it does wherever that kind is drawn. }
procedure TyDrawNavArrow(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor);
{ A chevron's ink: AColor with its alpha scaled by --glyph-chevron-alpha (0..255, default
  TyChevronAlpha). Every desktop draws these marks lighter than the text beside them. Pure. }
function TyChevronInk(AController: TTyCustomStyleController; AColor: TTyColor): TTyColor;

{ Contextual styling for a control hosted ON a title bar. A title bar is a container, and
  several skins paint it in a strong colour -- xp and classic use a blue gradient, office the
  accent, showcase an accent gradient. A control dropped on such a bar resolves the ordinary
  ink for its type, which is tuned for the SURFACE, and its caption then sits nearly
  invisible. The bar's own caption stays readable because TyTitleBar carries its own
  contrasting ink; a child has no way to reach it. So the child appends an 'on-titlebar'
  variant and the theme says, once, what ink belongs on its own bar. }
function TyOnTitleBar(AControl: TControl): Boolean;
{ The control's own StyleClass, plus 'on-titlebar' when it is hosted on one. Appended LAST so
  it wins on the properties it sets, and COMPOSED rather than replacing, so a ghost button on
  a title bar stays a ghost button and only its ink moves. A theme that says nothing about
  .on-titlebar is unaffected: the variant matches no rule. }
function TyStyleClassFor(AControl: TControl; const AStyleClass: string): string;

{$IFDEF LCLWin32}
procedure TyBeginChromeLayout;
procedure TyEndChromeLayout;
{$ENDIF}

var
  { ITyChromeHost for the whole application: True (the default) keeps every container's
    chrome on top of the children over it; False draws every control as before, children
    cutting the line. A single child opts out with --over-parent-chrome in its StyleOverride,
    and the same token in a theme's or the controller's :root opts every control out. }
  TyChromeOverlayEnabled: Boolean = True;
  { How the chrome goes over a child. True (the default): each host keeps its chrome layer,
    drawn once and drawn again when its ChromeSignature changes, and every band takes its part
    from it. False: every band draws the host's chrome afresh. The pixels are the same either
    way; False is there to compare against. }
  TyChromeKeepLayers: Boolean = True;

{ Paint, over AControl's own surface on ACanvas (AControl's (0,0) at the canvas's (0,0)),
  every ancestor ITyChromeHost's chrome that passes over it. }
procedure TyPaintAncestorChrome(AControl: TControl; ACanvas: TCanvas; APPI: Integer);
{ Paint AHost's chrome (an ITyChromeHost) again over its graphic children that reach into it;
  ACanvas is AHost's own surface. }
procedure TyPaintChromeOverGraphicChildren(AHost: TWinControl; ACanvas: TCanvas; APPI: Integer);

{ 边框 + 焦点环占掉的那一圈有多宽,单位是逻辑像素(还没按 DPI 缩放),没有 chrome 时是 0。

  DrawFrame 把边框和焦点环都画在控件矩形的**最外**一圈:边框占 [Left, Left+BorderWidth],
  焦点环占 [Left+OutlineOffset, +OutlineWidth],所以这条带的内沿是两者中较大的那个(取全宽,
  两者都画在边内侧)。再 +1 是抗锯齿留量:实测 1px 的边会把墨落到**两列**上(160 宽的控件
  里 x=158 和 159 都变了色),只让开 1 列照样会被压掉一层。

  用它的是内容(行/格):内容不许画到这条带上 —— 否则悬停或选中的填充会染到边框抗锯齿的
  内沿,那一段边框跟着变色。

  它**不再**决定内嵌滚动条摆在哪。那条路走过两回(先按这条带内缩、再为圆角把两端各截掉
  几像素),真机的结论是「条飘着的,感觉不够紧凑」:只要前提是「把条的窗口缩小去躲边框」,
  圆角上就一定得截短条。现在条贴边摆,由条自己把宿主的边框画回它盖住的那几个像素上 ——
  见 TyDrawFrameChrome 和 TTyScrollBar.RenderTo。

  传进来的是**状态解析后**的样式,所以宿主获得焦点时这个数会大一档(焦点环比边框宽):让开
  的正好是当下真画出来的那一圈。 }
function TyChromeInsetLogical(const AStyle: TTyStyleSet): Integer;
{ How many logical pixels the border or the focus ring really covers, whichever reaches further:
  TyChromeInsetLogical without its column to spare. Straight edges land on whole pixels (#196). }
function TyChromeWidthLogical(const AStyle: TTyStyleSet): Integer;

{ ======================= DrawFrame,拆成可以「替别人画」的三段 =======================
  TTyCustomControl.DrawFrame 就是这三段按顺序调一遍(再加一句 TyApplyStyleOpacity),
  所以它们与 DrawFrame 不会各长各的。

  拆开是为了**贴边的内嵌滚动条**:条是窗口化子控件,它那块矩形上宿主一个像素都画不进去,
  于是条要自己把「宿主在这几个像素上本来是什么样」画出来 —— 底下是宿主背后的背景和宿主
  自己的底色,中间是条身,最上面是宿主的边框和焦点环。条的坐标系里,宿主的矩形是
  Rect(-Left, -Top, 宿主宽 - Left, 宿主高 - Top),大半落在条的位图外面,画的时候自然被裁掉。

  三段都**只拿样式和矩形说话**,不读 Self 的 RTL/DPI/半径:DPI 在画笔上,半径在样式上。
  唯一需要一个控件的地方是「宿主背后是什么」,由调用方显式传进来。 }

{ TyFillParentBg 的一般形式:ARect 在 AControl 自己的坐标系里,画到画笔坐标系的
  ARect + AOrigin 上。AOrigin = (0,0) 时与 TyFillParentBg 一字不差(后者就是这么调的)。
  子控件替宿主铺背景时,AControl 是**宿主**、AOrigin 是宿主原点在子控件画笔里的位置
  (-子.Left, -子.Top)—— 这样渐变父背景给出的是宿主那一片的切片,图片主题取样的是宿主
  在窗体上的偏移,都不会因为「是子控件在画」而错位。 }
procedure TyFillParentBgAt(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const AStyle: TTyStyleSet);
{ #394. Whether graphic controls of AControl's parent (a TImage, a TShape, a TTyGraphicControl)
  lie under ARect, in AControl's paint space. The parent paints them on its own surface, under
  every windowed child, so where a windowed control is not opaque they are part of what it shows.
  AArea: the part of ARect they cover. False for a graphic AControl: what lies under one is on the
  canvas it paints on already. }
function TyGraphicSiblingsUnder(AControl: TControl; const ARect: TRect; out AArea: TRect): Boolean;
{ #394. Paint the graphic controls under ARect (AControl's paint space) on APainter, AOrigin
  further on, as the parent paints them: in their order, each at its place, clipped to its own
  bounds. TyFillParentBg and TyFillParentBgAt do it over the parent's background. }
procedure TyPaintGraphicSiblings(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint);
{ #394. The corner gaps outside ARect's rounded shape -- ARect on APainter, AOrigin where AOwner's
  (0,0) is on it -- filled with what lies under AOwner there: its parent's background and the
  graphic controls under it. With no graphic control there, FillCornerGaps with AColor. }
procedure TyFillCornerGapsUnder(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const ACorners: TTyCorners; AColor: TTyColor);
{ DrawFrame 铺在内容**下面**的那一段:阴影 + 背景填充(render-style 展开之后的)。
  不含父背景、不含 opacity。 }
procedure TyDrawFrameUnderlay(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
{ DrawFrame 盖在内容**上面**的那一段:边框(含 3D 斜面)、有阴影时补四个角外的缺口、
  焦点环。AOwner 只用来回答「角外缺口铺什么色」—— 传框的主人(宿主),不是替它画的子控件。 }
procedure TyDrawFrameChrome(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
{ #394. TyDrawFrameChrome for a frame drawn AOrigin further on APainter than AOwner's (0,0): a
  host's frame on a child (ITyChromeHost.PaintChromeLayer, an embedded scroll bar). What lies
  under the host is looked up in the host's own space. TyDrawFrameChrome is this with
  AOrigin = (0,0). }
procedure TyDrawFrameChromeAt(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const AStyle: TTyStyleSet);
{ ITyChromeHost. The frame part of a host's chrome layer: the host's parent's
  background in the corners outside its shape (render-style expanded) -- so a child's square
  corner never shows past the host's rounded one -- then TyDrawFrameChrome. AOwner is the
  host. On an image or glass parent the corners are left alone for now. }
procedure TyDrawChromeFrame(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
{ #394. TyDrawChromeFrame for a host's frame drawn AOrigin further on APainter than the host's
  (0,0), as PaintChromeLayer draws it; TyDrawChromeFrame is this with AOrigin = (0,0). }
procedure TyDrawChromeFrameAt(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const AStyle: TTyStyleSet);
{ ITyChromeHost. Whether a frame drawn in AStyle has a line to keep whole: a
  visible border or a focus ring. Without one the frame is no chrome at all -- a borderless
  panel's rounded shape cannot be seen, and its children's corners are left square. }
function TyFrameHasChrome(const AStyle: TTyStyleSet): Boolean;
{ ITyChromeHost. How far a frame drawn in AStyle reaches in from its rect's edges, at
  APPI: the frame's band -- the border or the focus ring, whichever is wider, and a column of
  anti-aliasing -- and, for a rounded corner, how far its arc reaches in from the corner of
  the rect: r(1 - 1/sqrt 2), a little under 0.3 r. Conservative along the straight edges,
  which only means a child near one is checked and finds nothing to draw. 0 when the frame
  has no chrome (TyFrameHasChrome). }
function TyFrameChromeBand(const AStyle: TTyStyleSet; APPI: Integer): Integer;
{ ITyChromeHost. The frame's part of a host's ChromeFreeRect, in its client
  coordinates: the whole control in by TyFrameChromeBand. A host with separators takes its
  strips out of this as well. }
function TyFrameChromeFreeRect(AControl: TControl; const AStyle: TTyStyleSet;
  APPI: Integer): TRect;
{ ITyChromeHost. The frame's part of a host's ChromeSignature: its size and PPI,
  border, corners, focus ring, the parent background its corners show, its opacity. A host
  with separators adds theirs. }
function TyFrameChromeSignature(AControl: TControl; const AStyle: TTyStyleSet;
  APPI: Integer): string;

{ Shared by the control bases, forms and frames. ASource is a runtime subscription,
  independent of the published Controller. }
function TyParentController(AControl: TControl): TTyCustomStyleController;
procedure TyReleaseController(AControl: TControl; var ASource: TTyCustomStyleController);
function TyBindController(AControl: TControl;
  var ALocal, ASource: TTyCustomStyleController; var ANativePath: Boolean): Boolean;
procedure TyUpdateChildControllers(AParent: TWinControl);
procedure TyControllerHostMessage(const AMessage: TLMessage);

implementation

uses
  ActnList, LCLIntf;

{$IFDEF LCLWin32}
threadvar
  ChromeLayoutDepth: Integer;
  ChromeLayoutGeneration: QWord;

procedure TyBeginChromeLayout;
begin
  if ChromeLayoutDepth = 0 then Inc(ChromeLayoutGeneration);
  Inc(ChromeLayoutDepth);
end;

procedure TyEndChromeLayout;
begin
  Dec(ChromeLayoutDepth);
end;
{$ENDIF}

procedure TyParentChainFontChanged(AControl: TControl); forward;

{ TTyCheckActionLink }

function TTyCheckActionLink.IsCheckedLinked: Boolean;
var
  c: ITyActionCheckable;
begin
  Result := inherited IsCheckedLinked and Supports(FClient, ITyActionCheckable, c)
    and c.ActionCheckable and (c.GetActionChecked = TCustomAction(Action).Checked);
end;

function TTyCheckActionLink.IsGroupIndexLinked: Boolean;
var
  c: ITyActionCheckable;
begin
  Result := inherited IsGroupIndexLinked and Supports(FClient, ITyActionCheckable, c)
    and c.HasActionGroupIndex;
end;

procedure TTyCheckActionLink.SetChecked(Value: Boolean);
var
  c: ITyActionCheckable;
begin
  if IsCheckedLinked and Supports(FClient, ITyActionCheckable, c) then
    c.SetActionChecked(Value);
end;

procedure TTyCheckActionLink.SetGroupIndex(Value: Integer);
var
  c: ITyActionCheckable;
begin
  if IsGroupIndexLinked and Supports(FClient, ITyActionCheckable, c) then
    c.SetActionGroupIndex(Value);
end;

procedure TyApplyActionChecked(AControl: TControl; AAction: TObject; ACheckDefaults: Boolean);
var
  c: ITyActionCheckable;
  a: TCustomAction;
begin
  if not (AAction is TCustomAction) then Exit;
  if not Supports(AControl, ITyActionCheckable, c) then Exit;
  a := TCustomAction(AAction);
  { GroupIndex first: a speed button follows Checked only once it is in a group. }
  if c.HasActionGroupIndex and (not ACheckDefaults or (c.GetActionGroupIndex = 0)) then
    c.SetActionGroupIndex(a.GroupIndex);
  if c.ActionCheckable and (not ACheckDefaults or not c.GetActionChecked) then
    c.SetActionChecked(a.Checked);
end;
procedure TyApplyControlFontInk(var AStyle: TTyStyleSet; AControl: TControl;
  const AStates: TTyStateSet; AInk: Boolean); forward;

{ StyleOverride's text declarations over a part's style (#113): the font, and the colour
  unless AInk is False. The rest of the override -- background, border, padding -- is the
  control's box, not the part's. }
procedure TyMergeTextDecls(var AStyle: TTyStyleSet; const AOver: TTyStyleSet; AInk: Boolean);
begin
  if tpFontName in AOver.Present then
  begin
    AStyle.FontName := AOver.FontName;
    Include(AStyle.Present, tpFontName);
  end;
  if tpFontSize in AOver.Present then
  begin
    AStyle.FontSize := AOver.FontSize;
    Include(AStyle.Present, tpFontSize);
  end;
  if tpFontWeight in AOver.Present then
  begin
    AStyle.FontWeight := AOver.FontWeight;
    Include(AStyle.Present, tpFontWeight);
  end;
  if AInk and (tpTextColor in AOver.Present) then
  begin
    AStyle.TextColor := AOver.TextColor;
    Include(AStyle.Present, tpTextColor);
  end;
end;

function TyOnTitleBar(AControl: TControl): Boolean;
var
  p: TControl;
  tag: ITyTitleBarTag;
begin
  Result := False;
  if AControl = nil then Exit;
  p := AControl.Parent;
  while p <> nil do
  begin
    if Supports(p, ITyTitleBarTag, tag) then Exit(True);
    p := p.Parent;
  end;
end;

function TyStyleClassFor(AControl: TControl; const AStyleClass: string): string;
begin
  Result := AStyleClass;
  if not TyOnTitleBar(AControl) then Exit;
  if Result = '' then Result := 'on-titlebar'
  else Result := Result + ' on-titlebar';
end;

function TyChromeWidthLogical(const AStyle: TTyStyleSet): Integer;
begin
  Result := AStyle.BorderWidth;
  if Result < 0 then Result := 0;
  if (tpOutline in AStyle.Present) and (AStyle.OutlineWidth > 0) then
    if AStyle.OutlineOffset + AStyle.OutlineWidth > Result then
      Result := AStyle.OutlineOffset + AStyle.OutlineWidth;
end;

function TyChromeInsetLogical(const AStyle: TTyStyleSet): Integer;
begin
  Result := TyChromeWidthLogical(AStyle);
  if Result > 0 then Inc(Result);   { 抗锯齿留量;完全没有 chrome 就一寸都不让 }
end;

function TyFrameHasChrome(const AStyle: TTyStyleSet): Boolean;
begin
  Result := TyBorderVisible(AStyle)
    or ((tpOutline in AStyle.Present) and (AStyle.OutlineWidth > 0));
end;

function TyFrameChromeBand(const AStyle: TTyStyleSet; APPI: Integer): Integer;
var
  c: TTyCorners;
  r: Integer;
begin
  if not TyFrameHasChrome(AStyle) then Exit(0);
  c := TyEffectiveCorners(AStyle);
  r := c.TL;
  if c.TR > r then r := c.TR;
  if c.BR > r then r := c.BR;
  if c.BL > r then r := c.BL;
  Result := MulDiv(TyChromeInsetLogical(AStyle) + (r * 3 + 9) div 10, APPI, 96);
end;

function TyFrameChromeFreeRect(AControl: TControl; const AStyle: TTyStyleSet;
  APPI: Integer): TRect;
var
  band: Integer;
begin
  band := TyFrameChromeBand(AStyle, APPI);
  Result := Rect(band, band, AControl.Width - band, AControl.Height - band);
end;

function TyFrameChromeSignature(AControl: TControl; const AStyle: TTyStyleSet;
  APPI: Integer): string;
var
  c: TTyCorners;
  pc: TTyColor;
begin
  c := TyEffectiveCorners(AStyle);
  if not TyResolveParentBg(AControl, pc) then pc := 0;
  Result := IntToStr(AControl.Width) + ',' + IntToStr(AControl.Height) + ',' + IntToStr(APPI)
    + '|' + IntToHex(AStyle.BorderColor, 8) + ',' + IntToStr(AStyle.BorderWidth)
    + ',' + IntToStr(Ord(AStyle.BorderStyle)) + ',' + BoolToStr(TyBorderVisible(AStyle), '1', '0')
    + '|' + IntToStr(c.TL) + ',' + IntToStr(c.TR) + ',' + IntToStr(c.BR) + ',' + IntToStr(c.BL)
    + '|' + BoolToStr(tpOutline in AStyle.Present, '1', '0') + ',' + IntToHex(AStyle.OutlineColor, 8)
    + ',' + IntToStr(AStyle.OutlineWidth) + ',' + IntToStr(AStyle.OutlineOffset)
    + '|' + IntToHex(pc, 8);
  if tpOpacity in AStyle.Present then
    Result := Result + '|o' + FloatToStr(AStyle.Opacity);
end;


{ #224. What one control's own StyleOverride answered for the word and colour tokens it read:
  for one override text, under one theme version of one model. Answering parses the override
  and, for a token it declares, lays it over a copy of the theme's whole variable table --
  about a millisecond -- and a paint reads the same few tokens every time. StyleMetric keeps
  lengths the same way (FOvrMetrics). Only the override's own answer is kept, so it does not
  depend on the default a reader passes; the theme's answer is the model's to keep (#203). }
type
  TTyOverrideRead = record
    Found: Boolean;
    Text: string;
    Color: TTyColor;
    Metric: Integer;
  end;

  TTyOverrideReads = class
  private
    FText: string;
    FModel: TTyStyleModel;
    FVer: Cardinal;
    FItems: array of TTyOverrideRead;
    FCount: Integer;
    { 't' + name for a word, 'c' + name for a colour, 'm' + name for a length -> its place in
      FItems. Sorted: a grid asks for some two hundred part tokens on every paint (#225). }
    FKeys: TStringList;
    function Slot(const AKey: string; out AIsNew: Boolean): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Freshen(const AText: string; AModel: TTyStyleModel);
    function Token(const AName: string; out AText: string): Boolean;
    function Color(const AName: string; out AColor: TTyColor): Boolean;
    function Metric(const AName: string; out AValue: Integer): Boolean;
  end;

constructor TTyOverrideReads.Create;
begin
  inherited Create;
  FKeys := TStringList.Create;
  FKeys.CaseSensitive := True;
  FKeys.UseLocale := False;
  FKeys.Sorted := True;
end;

destructor TTyOverrideReads.Destroy;
begin
  FKeys.Free;
  inherited Destroy;
end;

procedure TTyOverrideReads.Freshen(const AText: string; AModel: TTyStyleModel);
begin
  if (FModel = AModel) and (FVer = AModel.ThemeVersion) and (FText = AText) then Exit;
  FText := AText;
  FModel := AModel;
  FVer := AModel.ThemeVersion;
  FCount := 0;
  FKeys.Clear;
end;

function TTyOverrideReads.Slot(const AKey: string; out AIsNew: Boolean): Integer;
var
  i: Integer;
begin
  AIsNew := not FKeys.Find(AKey, i);
  if not AIsNew then
    Exit(Integer(PtrInt(FKeys.Objects[i])));
  Result := FCount;
  if FCount = Length(FItems) then SetLength(FItems, FCount * 2 + 8);
  FKeys.AddObject(AKey, TObject(PtrInt(Result)));
  Inc(FCount);
end;

function TTyOverrideReads.Token(const AName: string; out AText: string): Boolean;
var
  i: Integer;
  isNew: Boolean;
begin
  i := Slot('t' + AName, isNew);
  if isNew then
    FItems[i].Text := FModel.ResolveOverrideToken(FText, AName, FItems[i].Found);
  AText := FItems[i].Text;
  Result := FItems[i].Found;
end;

function TTyOverrideReads.Color(const AName: string; out AColor: TTyColor): Boolean;
var
  i: Integer;
  isNew: Boolean;
begin
  i := Slot('c' + AName, isNew);
  if isNew then
    FItems[i].Color := FModel.ResolveOverrideColor(FText, AName, 0, FItems[i].Found);
  AColor := FItems[i].Color;
  Result := FItems[i].Found;
end;

function TTyOverrideReads.Metric(const AName: string; out AValue: Integer): Boolean;
var
  i: Integer;
  isNew: Boolean;
begin
  i := Slot('m' + AName, isNew);
  if isNew then
    FItems[i].Metric := FModel.ResolveOverrideMetric(FText, AName, 0, FItems[i].Found);
  AValue := FItems[i].Metric;
  Result := FItems[i].Found;
end;

{ The keeper behind a control's FOvrReads, made on first use and brought up to date. }
function TyOverrideReads(var AHolder: TObject; const AOverride: string;
  AModel: TTyStyleModel): TTyOverrideReads;
begin
  if AHolder = nil then AHolder := TTyOverrideReads.Create;
  Result := TTyOverrideReads(AHolder);
  Result.Freshen(AOverride, AModel);
end;

{ TTyGraphicControl }

{ The font TyBornAtDesignPPI is writing, while it writes: both bases' FontChanged pass over it. }
var
  GTySilentFont: TFont = nil;

{ Put a just-created control's font in the design space WITHOUT telling anyone: there is no
  FontChanged, so ParentFont keeps its default and nothing is invalidated or measured on the
  way. The height is still 0 ("no size chosen") this early, so there is nothing for the PPI
  change to rescale either. Two ways in, both shut: up to Lazarus 4.x the font tells its
  control through OnChange; from 5.0 it is a TControlFont that calls the control's
  FontChanged itself and leaves OnChange unassigned (#207), so the bases' FontChanged ignore
  GTySilentFont too. }
procedure TyBornAtDesignPPI(AFont: TFont);
var
  saved: TNotifyEvent;
begin
  if AFont.PixelsPerInch = TyDesignPPI then Exit;
  saved := AFont.OnChange;
  AFont.OnChange := nil;
  GTySilentFont := AFont;
  try
    AFont.PixelsPerInch := TyDesignPPI;
  finally
    GTySilentFont := nil;
    AFont.OnChange := saved;
  end;
end;

{ The PPI a child should take from AParent on being parented, or 0 for "leave it".
  Not while reading: a form file's controls are all put at the design PPI by
  TCustomForm.Loaded, in one go, and a parent met half-way through the read may not have
  been yet. }
function TyParentPPIToAdopt(AChild: TControl; AParent: TWinControl): Integer;
begin
  Result := 0;
  if AParent = nil then Exit;
  if AChild.ComponentState * [csLoading, csReading, csDestroying] <> [] then Exit;
  if AParent.Font.PixelsPerInch <= 0 then Exit;
  if AParent.Font.PixelsPerInch = AChild.Font.PixelsPerInch then Exit;
  Result := AParent.Font.PixelsPerInch;
end;

{ #487. Controller is the local, streamable choice. The notification and
  invalidation contracts belong to the effective controller. Walk Parent (never
  Owner) when a binding changes, not for each metric or pixel. Plain LCL hosts
  can stand between two Ty controls. During opRemove the children can be told
  before their parent clears its field, so skip a controller being destroyed. }
function ResolveParentController(AControl: TControl; out ANativePath: Boolean): TTyCustomStyleController;
var
  p: TWinControl;
  host: ITyControllerHost;
begin
  ANativePath := False;
  p := AControl.Parent;
  while (p <> nil) and not (csDestroying in p.ComponentState) do
  begin
    if p is TTyCustomControl then
      Result := TTyCustomControl(p).Controller
    else if Supports(p, ITyControllerHost, host) then
      Result := host.LocalController
    else
    begin
      { Moving one LCL container between two others sends no message to any
        Ty host. Only these paths need rechecking when the style is read. }
      ANativePath := True;
      Result := nil;
    end;
    if (Result <> nil) and not (csDestroying in Result.ComponentState) then Exit;
    p := p.Parent;
  end;
  Result := TyDefaultController;
end;

function TyParentController(AControl: TControl): TTyCustomStyleController;
var
  native: Boolean;
begin
  Result := ResolveParentController(AControl, native);
end;

procedure TyReleaseController(AControl: TControl; var ASource: TTyCustomStyleController);
begin
  if (ASource <> nil) and not (csDestroying in ASource.ComponentState) then
  begin
    ASource.UnregisterStyleable(AControl);
    if ASource <> TyDefaultController then ASource.RemoveFreeNotification(AControl);
  end;
  ASource := nil;
end;

function TyBindController(AControl: TControl;
  var ALocal, ASource: TTyCustomStyleController; var ANativePath: Boolean): Boolean;
var
  target: TTyCustomStyleController;
  native: Boolean;
begin
  Result := False;
  if csDestroying in AControl.ComponentState then Exit;
  { An ancestor can tell us before our own opRemove arrives. Drop an explicit
    reference to the dying controller even when the inherited one is ready. }
  if (ALocal <> nil) and (csDestroying in ALocal.ComponentState) then ALocal := nil;
  target := ALocal;
  native := False;
  if target = nil then target := ResolveParentController(AControl, native);
  if target = ASource then
  begin
    { A bridge can appear without changing the theme. Its descendants must
      track the new path too, but invalidating here would size freshly
      constructed labels before the designer has loaded their bounds. }
    if ANativePath = native then Exit;
    ANativePath := native;
    if AControl is TWinControl then TyUpdateChildControllers(TWinControl(AControl));
    Exit;
  end;
  ANativePath := native;
  TyReleaseController(AControl, ASource);
  ASource := target;
  if target <> TyDefaultController then target.FreeNotification(AControl);
  target.RegisterStyleable(AControl);
  Result := True;
end;

procedure TyUpdateChildControllers(AParent: TWinControl);
var
  i: Integer;
  c: TControl;
  host: ITyControllerHost;
begin
  { Also called before TWinControl.Destroy detaches children it does not own.
    That path removes the child without going through its SetParent. }
  for i := AParent.ControlCount - 1 downto 0 do
  begin
    if i >= AParent.ControlCount then Continue;
    c := AParent.Controls[i];
    if csDestroying in c.ComponentState then Continue;
    if c is TTyCustomControl then
      TTyCustomControl(c).UpdateController
    else if c is TTyGraphicControl then
      TTyGraphicControl(c).UpdateController
    else if Supports(c, ITyControllerHost, host) then
      host.ParentControllerChanged
    else if c is TWinControl then
      TyUpdateChildControllers(TWinControl(c));
  end;
end;

{ LCL containers have no Ty SetParent. When a whole native subtree moves, LCL
  announces the insertion in CM_CONTROLCHANGE and the completed removal in
  CM_CONTROLLISTCHANGE. Touch only such a bridge, never a constructing Ty child. }
procedure TyControllerHostMessage(const AMessage: TLMessage);
var
  child: TControl;
  host: ITyControllerHost;
begin
  if not (((AMessage.Msg = CM_CONTROLCHANGE) and (AMessage.LParam <> 0)) or
          ((AMessage.Msg = CM_CONTROLLISTCHANGE) and (AMessage.LParam = 0))) then Exit;
  child := TControl(AMessage.WParam);
  if (child is TWinControl) and not (child is TTyCustomControl)
     and not (csDestroying in child.ComponentState) and (TWinControl(child).ControlCount > 0)
     and not Supports(child, ITyControllerHost, host) then
    TyUpdateChildControllers(TWinControl(child));
end;

constructor TTyGraphicControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyBornAtDesignPPI(Font);     // see SetParent's declaration
  TyBindController(Self, FController, FStyleSource, FNativeParentPath);
end;

procedure TTyGraphicControl.FontChanged(Sender: TObject);
begin
  if Sender = GTySilentFont then Exit;   // #207: being born, see TyBornAtDesignPPI
  inherited FontChanged(Sender);
end;

procedure TTyGraphicControl.SetParent(AParent: TWinControl);
var
  ppi: Integer;
begin
  inherited SetParent(AParent);
  if FStyleSource <> nil then UpdateController;
  { A ParentFont child has its parent's PPI already -- TWinControl.InsertControl sent it
    CM_PARENTFONTCHANGED -- so this only ever acts on a child whose font was touched. }
  ppi := TyParentPPIToAdopt(Self, AParent);
  if ppi > 0 then
    Font.PixelsPerInch := ppi;
end;

procedure TTyGraphicControl.ShouldAutoAdjust(var AWidth, AHeight: Boolean);
var
  pw, ph: Integer;
begin
  inherited ShouldAutoAdjust(AWidth, AHeight);     // both: not AutoSize
  if not AutoSize then Exit;
  { Only whether there IS an opinion is read, never what it says, so it does not matter
    that the font is half-way through the pass when this is asked. }
  pw := 0;
  ph := 0;
  CalculatePreferredSize(pw, ph, True);
  if pw <= 0 then AWidth := True;
  if ph <= 0 then AHeight := True;
end;

function TTyGraphicControl.GetVersion: string;
begin
  Result := TyVersion;
end;

function TTyGraphicControl._AddRef: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
begin
  Result := -1;
end;

function TTyGraphicControl._Release: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
begin
  Result := -1;
end;

destructor TTyGraphicControl.Destroy;
begin
  TyReleaseController(Self, FStyleSource);
  FreeAndNil(FOvrMetrics);
  FreeAndNil(FOvrReads);
  inherited Destroy;
end;

procedure TTyGraphicControl.SetStyleClass(const AValue: string);
begin
  if FStyleClass = AValue then Exit;
  FStyleClass := AValue;
  Invalidate;
end;

procedure TTyGraphicControl.SetStyleOverride(const AValue: string);
begin
  if FStyleOverride = AValue then Exit;
  FStyleOverride := AValue;
  FOvrCacheValid := False;   // force a re-parse on the next CurrentStyle
  Invalidate;
end;

procedure TTyGraphicControl.SetController(AValue: TTyCustomStyleController);
begin
  if FController = AValue then Exit;
  FController := AValue;
  UpdateController;
end;

procedure TTyGraphicControl.UpdateController;
begin
  if not TyBindController(Self, FController, FStyleSource, FNativeParentPath) then Exit;
  { Two different models can have the same version. }
  FOvrCacheValid := False;
  FFitThemeVer := not FStyleSource.Model.ThemeVersion;
  Invalidate;
end;

procedure TTyGraphicControl.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FStyleSource) then
  begin
    if AComponent = FController then FController := nil;
    TyReleaseController(Self, FStyleSource);
    UpdateController;
  end;
end;

function TTyGraphicControl.ActiveController: TTyCustomStyleController;
begin
  { opRemove is delivered one listener at a time. Refitting a label can resize
    its sibling edit before that edit hears about the old controller's death. }
  Result := FStyleSource;
  if Result = nil then Result := TyDefaultController
  else if csDestroying in Result.ComponentState then
    Result := TyParentController(Self)
  else if FNativeParentPath and not (csDestroying in ComponentState)
          and (TyParentController(Self) <> Result) then
  begin
    UpdateController;
    Result := FStyleSource;
  end;
end;

function TTyGraphicControl.InDpiAdjust: Boolean;
begin
  Result := FDpiAdjusting;
end;

procedure TTyGraphicControl.DoUpdateSizeConstraints;
begin
  // Most controls own no size floor. Overridden where one exists.
end;

procedure TTyGraphicControl.UpdateSizeConstraints;
begin
  { The one guard, in the one place every call site already goes through. See the
    declaration: while LCL's DPI pass is running it is LCL that scales this control's
    Constraints, and a recompute here would compose with it into a squared factor. }
  if InDpiAdjust then Exit;
  DoUpdateSizeConstraints;
end;

procedure TTyGraphicControl.AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
  const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer);
begin
  { Overridden NOWHERE in this library before a6256/ac2363 -- no control took part in LCL's
    DPI protocol at all, which is why every control that scaled did so by mutating its own
    state and the trip was one-way. }
  FDpiAdjusting := True;
  try
    inherited AutoAdjustLayout(AMode, AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth);
  finally
    FDpiAdjusting := False;
  end;
  { The flag is clear again, so THIS call runs: one exact re-derivation at the settled PPI.
    It is what keeps the floor a function of the current PPI rather than of however many
    proportional steps the control has been dragged through.

    ...but ONLY once this control's font has actually arrived at the new PPI, and for the
    LCL default (ParentFont = True) it has NOT yet. TControl.AutoAdjustLayout brackets the
    pass with `savedParentFont := ParentFont ... finally ParentFont := savedParentFont`
    (control.inc:4221/4228), and restoring ParentFont RE-COPIES the parent's font -- which
    is still at the old PPI, because TWinControl.AutoAdjustLayout walks the children BEFORE
    itself (wincontrol.inc:3932). So on exit from `inherited` a ParentFont child's
    Font.PixelsPerInch is back where it started, and re-deriving here would measure the
    caption at the OLD PPI and then clamp the bounds to that -- undoing the scaling LCL had
    just done correctly. Measured without this test: TTyButton 100x29 -> 250x72 -> 175x70,
    i.e. still "broken forever", just by a different route.

    Skipping is safe and is not a hole: the parent's own pass pushes the new font down
    through CM_PARENTFONTCHANGED, that reaches TControl.FontChanged -> Invalidate
    (control.inc:623), the guard above is down by then, and the control re-derives its floor
    at the correct PPI in the ordinary way. The explicit call here exists for the OTHER
    case -- ParentFont = False -- where nothing arrives later and this is the only chance. }
  if (AMode in [lapAutoAdjustWithoutHorizontalScrolling, lapAutoAdjustForDPI])
     and (AToPPI > 0) and (Font.PixelsPerInch = AToPPI) then
    UpdateSizeConstraints;
end;

procedure TTyGraphicControl.ScaleFontsPPI(const AToPPI: Integer; const AProportion: Double);
var
  sizeWasUnset: Boolean;
begin
  { See the declaration for the whole story. Read the marker BEFORE the pass, because the
    pass is what destroys it. }
  sizeWasUnset := Font.Height = 0;
  inherited ScaleFontsPPI(AToPPI, AProportion);
  { Put "not set" back. Guarded on sizeWasUnset so an AUTHORED size is never touched -- LCL
    does not touch one either, and demoting it would break the explicit-Font.Size contract.

    No ParentFont bookkeeping here, and none is wanted. In the branch that runs, `inherited`
    has ALREADY cleared ParentFont: DoScaleFontPPI writes a non-zero Height into a font whose
    Height was 0, and that write fires TFont.Changed -> TControl.FontChanged, which clears
    FParentFont (control.inc:621) whether or not the PPI itself moved. So this line adds no
    side effect that was not already there, and TControl.AutoAdjustLayout puts ParentFont
    back in its own finally (control.inc:4228). Restoring it HERE would re-copy the parent's
    font -- still at the OLD PPI, because TWinControl.AutoAdjustLayout walks children before
    itself (wincontrol.inc:3932) -- and undo the scaling LCL just did correctly. }
  if sizeWasUnset then
    Font.Height := 0;
end;

function TTyGraphicControl.CurrentStates: TTyStateSet;
begin
  Result := [];
  if not IsEnabled then
  begin
    Include(Result, tysDisabled);
    Exit;
  end;
  if FHover then Include(Result, tysHover);
  if FPressed then Include(Result, tysActive);
  if Result = [] then
    Include(Result, tysNormal);
end;

function TTyGraphicControl.StyleToken(const AName: string; const ADefault: string): string;
var
  model: TTyStyleModel;
begin
  model := ActiveController.Model;
  Result := '';
  if (FStyleOverride = '')
     or not TyOverrideReads(FOvrReads, FStyleOverride, model).Token(AName, Result) then
    Result := model.ResolveToken(AName);
  if Result = '' then
    Result := ADefault;
end;

function TTyGraphicControl.StyleColor(const AName: string; ADefault: TTyColor): TTyColor;
var
  model: TTyStyleModel;
begin
  model := ActiveController.Model;
  if (FStyleOverride = '')
     or not TyOverrideReads(FOvrReads, FStyleOverride, model).Color(AName, Result) then
    Result := model.ResolveColorToken(AName, ADefault);
end;

function TTyGraphicControl.OwnStyleToken(const AName: string; out AText: string): Boolean;
begin
  AText := '';
  Result := (FStyleOverride <> '')
    and TyOverrideReads(FOvrReads, FStyleOverride, ActiveController.Model).Token(AName, AText);
end;

function TTyGraphicControl.OwnStyleColor(const AName: string; out AColor: TTyColor): Boolean;
begin
  AColor := 0;
  Result := (FStyleOverride <> '')
    and TyOverrideReads(FOvrReads, FStyleOverride, ActiveController.Model).Color(AName, AColor);
end;

function TTyGraphicControl.OwnStyleMetric(const AName: string; out AValue: Integer): Boolean;
begin
  AValue := 0;
  Result := (FStyleOverride <> '')
    and TyOverrideReads(FOvrReads, FStyleOverride, ActiveController.Model).Metric(AName, AValue);
end;

function TTyGraphicControl.StyleMetric(const AName: string; ADefault: Integer): Integer;
var
  model: TTyStyleModel;
  key: string;
  idx: Integer;
  found: Boolean;
begin
  if FStyleOverride = '' then
    Exit(ActiveController.Metric(AName, ADefault));
  model := ActiveController.Model;
  { what was read, for this text, under this theme version of this model }
  if (FOvrMetrics = nil) or (FOvrMetricText <> FStyleOverride)
     or (FOvrMetricModel <> model) or (FOvrMetricVer <> model.ThemeVersion) then
  begin
    if FOvrMetrics = nil then FOvrMetrics := TStringList.Create else FOvrMetrics.Clear;
    FOvrMetricText := FStyleOverride;
    FOvrMetricModel := model;
    FOvrMetricVer := model.ThemeVersion;
  end;
  key := AName + '|' + IntToStr(ADefault);
  idx := FOvrMetrics.IndexOf(key);
  if idx >= 0 then
    Exit(Integer(PtrInt(FOvrMetrics.Objects[idx])));
  Result := model.ResolveOverrideMetric(FStyleOverride, AName, ADefault, found);
  if not found then
    Result := ActiveController.Metric(AName, ADefault);
  FOvrMetrics.AddObject(key, TObject(PtrInt(Result)));
end;

procedure TTyGraphicControl.Invalidate;
begin
  inherited Invalidate;
  if FFitsToStyle and AutoSize then RefitToStyle;
end;

{ #114: an AutoSize answer that comes from the style moves with the theme, and a theme switch
  reaches a control only as a bare Invalidate -- so re-fit here, once per theme version (a hover
  repaint finds nothing to do), guarded against AdjustSize -> SetBounds -> Invalidate. A font
  change needs none of this: LCL re-fits on it itself. }
procedure TTyGraphicControl.RefitToStyle;
var
  ver: Cardinal;
begin
  if FRefittingStyle or ([csLoading, csDestroying] * ComponentState <> []) then Exit;
  ver := ActiveController.Model.ThemeVersion;
  if ver = FFitThemeVer then Exit;
  FRefittingStyle := True;
  try
    FFitThemeVer := ver;
    InvalidatePreferredSize;
    AdjustSize;
  finally
    FRefittingStyle := False;
  end;
end;

function TTyGraphicControl.CurrentStyle: TTyStyleSet;
begin
  Result := StyleInState(CurrentStates);
end;

function TTyGraphicControl.StyleInState(const AStates: TTyStateSet): TTyStyleSet;
var
  model: TTyStyleModel;
begin
  model := ActiveController.Model;
  Result := model.ResolveStyle(GetStyleTypeKey, TyStyleClassFor(Self, FStyleClass), AStates);
  TyApplyControlFont(Result, Self, AStates);   // #92, #112
  // A9 layer 2: overlay the per-instance override last. Recompute only when stale —
  // the override text changed or the theme version bumped (so var(--...) re-binds).
  if FStyleOverride <> '' then
  begin
    RefreshOverride(model);
    TyMergeStyleSet(Result, FOvrCache);   // override wins per Present flag (§3.3)
  end;
end;

procedure TTyGraphicControl.RefreshOverride(AModel: TTyStyleModel);
begin
  if (not FOvrCacheValid) or (FOvrCacheText <> FStyleOverride)
     or (FOvrCacheVer <> AModel.ThemeVersion) then
  begin
    FOvrCache := AModel.ResolveOverride(FStyleOverride);
    FOvrCacheText := FStyleOverride;
    FOvrCacheVer := AModel.ThemeVersion;
    FOvrCacheValid := True;
  end;
end;

function TTyGraphicControl.PartStyle(const AKey, AClass: string; const AStates: TTyStateSet;
  AInk: Boolean): TTyStyleSet;
var
  model: TTyStyleModel;
begin
  model := ActiveController.Model;
  Result := model.ResolveStyle(AKey, AClass, AStates);
  if tysSelected in AStates then AInk := False;   // the highlight keeps its ink
  TyApplyControlFontInk(Result, Self, AStates, AInk);
  if FStyleOverride <> '' then
  begin
    RefreshOverride(model);
    TyMergeTextDecls(Result, FOvrCache, AInk);
  end;
end;

{ Resolve the background a child should composite onto. A windowed child does NOT
  inherit its parent's painted/erased background, so a transparent background or the
  triangles OUTSIDE rounded corners would show the child's own window colour (a
  stray patch / haloed AA edge) rather than what's behind it. When the parent is a
  styleable tyControl, use its resolved style background; otherwise (a plain form or
  panel) use the parent's window colour. Returns False only with no parent (e.g. a
  control rendered offscreen in isolation), leaving that path untouched. }
destructor TTyPaintCache.Destroy;
begin
  { The registry holds the canvas by address: left there, it would answer for the next object
    allocated at it. }
  if FBmp <> nil then TyUnregisterRasterCanvas(FBmp.Canvas);
  FBmp.Free;
  inherited Destroy;
end;

procedure TTyPaintCache.Drop;
begin
  FValid := False;
end;

function TTyPaintCache.NeedsRender(AW, AH: Integer): Boolean;
var
  one: TTyCanvasScale;
begin
  one.Scale := 1;
  one.DeviceUnits := False;
  Result := NeedsRender(AW, AH, one);
end;

function TTyPaintCache.NeedsRender(AW, AH: Integer; const AScale: TTyCanvasScale): Boolean;
var
  s: Integer;
begin
  Result := False;
  if (AW <= 0) or (AH <= 0) then Exit;
  s := AScale.Scale;
  if s < 1 then s := 1;
  if FBmp = nil then
  begin
    FBmp := TBitmap.Create;
    { pf24bit, NOT pf32bit -- the cache is an OPAQUE snapshot that Blit transfers with a plain,
      non-compositing Canvas.Draw, so it must not carry an alpha channel. A pf32bit cache went
      FULLY BLACK on LCL-GTK2: the painter's EndPaint reaches the cache through
      TBGRAGtkBitmap.DrawTransparent -> gdk_pixbuf_render_to_drawable, which writes RGB and NEVER
      populates the cache's alpha plane, leaving it all-zero; the final window Draw of a 32-bit
      bitmap then composites against that alpha=0 -> black. Win32's GDI Draw ignores the alpha
      byte, which is why the bug was Win32-invisible and GTK2-only. Dropping the alpha plane makes
      the final blit a straight RGB copy on every widgetset. (Only TTyPanel/TTyTabSheet -- the
      cache users -- were affected; every other container paints straight to its window Canvas.) }
    FBmp.PixelFormat := pf24bit;
  end;
  if (FBmp.Width <> AW * s) or (FBmp.Height <> AH * s) or (s <> FScale) then
  begin
    FBmp.SetSize(AW * s, AH * s);
    FValid := False;   // a resized surface holds nothing usable
  end;
  if s <> FScale then
  begin
    if s > 1 then TyRegisterRasterCanvas(FBmp.Canvas, s)
    else TyUnregisterRasterCanvas(FBmp.Canvas);
    FScale := s;
  end;
  FLayoutW := AW;
  FLayoutH := AH;
  Result := not FValid;
  FValid := True;
end;

procedure TTyPaintCache.Blit(ACanvas: TCanvas);
begin
  { The destination DC is clipped to the invalid region, so this transfers the damaged
    rectangle only -- which is the entire point. }
  if FBmp = nil then Exit;
  if (FScale <= 1) or TyCanvasDeviceScale(ACanvas).DeviceUnits then
    ACanvas.Draw(0, 0, FBmp)
  else
    { A canvas in layout units -- a window on a Retina screen: the S-times bitmap goes into the
      layout rectangle, and the system puts each layout pixel back on S device pixels. }
    ACanvas.StretchDraw(Rect(0, 0, FLayoutW, FLayoutH), FBmp);
end;

procedure TTyPaintCache.BlitClipBox(ACanvas: TCanvas);
{$IFDEF LCLWin32}
var
  r: TRect;
{$ENDIF}
begin
  if FBmp = nil then Exit;
  {$IFDEF LCLWin32}
  if (FScale <= 1) or TyCanvasDeviceScale(ACanvas).DeviceUnits then
  begin
    r := ACanvas.ClipRect;
    if not IntersectRect(r, r, Rect(0, 0, FBmp.Width, FBmp.Height)) then Exit;
    ACanvas.CopyMode := cmSrcCopy;
    ACanvas.CopyRect(r, FBmp.Canvas, r);
  end
  else
  {$ENDIF}
    { A layout-unit canvas: the stretch maps the whole bitmap, clipped by the DC. And every
      widgetset but Win32: what a window's canvas reports as its clip box has not been checked
      there, so the whole bitmap goes down, as it always did. }
    Blit(ACanvas);
end;

function TTyPaintCache.Canvas: TCanvas;
begin
  if FBmp <> nil then Result := FBmp.Canvas else Result := nil;
end;

function TTyPaintCache.RasterWidth: Integer;
begin
  if FBmp <> nil then Result := FBmp.Width else Result := 0;
end;

function TTyPaintCache.RasterHeight: Integer;
begin
  if FBmp <> nil then Result := FBmp.Height else Result := 0;
end;

{ The painter's linear-gradient geometry, mirrored. TTyPainter.GradientEndpoints
  (tyControls.Painter.pas:571) is private, so a child that has to work out WHERE IN its
  parent's ramp it sits must recompute the same two endpoints; the two are a pair and have
  to move together.

  The convention they encode is worth spelling out, because the name does not and guessing
  it costs a whole fixture: the angle is a plain MATH angle in screen space — dx = cos, dy
  = sin, y growing DOWN — so 0deg runs left->right and 90deg runs top->bottom. 180deg is
  therefore HORIZONTAL again (right->left), NOT the CSS reading where 180deg means "to
  bottom". The endpoints are the rect's centre pushed out along that direction by the
  half-diagonal's projection, so the ramp always spans the rect exactly. }
procedure TyGradientEndpoints(const ARect: TRect; AAngleDeg: Single; out P1, P2: TPointF);
var
  rad, dx, dy, cx, cy, hw, hh, t: Single;
begin
  rad := AAngleDeg * Pi / 180;
  dx := Cos(rad);
  dy := Sin(rad);
  cx := (ARect.Left + ARect.Right) / 2;
  cy := (ARect.Top + ARect.Bottom) / 2;
  hw := (ARect.Right - ARect.Left) / 2;
  hh := (ARect.Bottom - ARect.Top) / 2;
  t := Abs(dx) * hw + Abs(dy) * hh;
  P1.x := cx - dx * t;
  P1.y := cy - dy * t;
  P2.x := cx + dx * t;
  P2.y := cy + dy * t;
end;

function TyColorFromBGRA(const APx: TBGRAPixel): TTyColor;
begin
  Result := TyRGBA(APx.red, APx.green, APx.blue, APx.alpha);
end;

{ Build the very scanner TTyPainter.FillBackground would build for AFill over ARect
  (tyControls.Painter.pas:642-679), so a sample taken from it IS the pixel the parent
  painted rather than an approximation of it.

  It mirrors the painter's choice of path rather than picking one: >2 stops go through a
  multi-gradient, 2 stops at 0/1 through the simple scanner, BOTH with gamma correction OFF
  as the painter builds them (plain sRGB, as CSS). The simple scanner's gammaColorCorrection
  argument DEFAULTS to ON, so it is spelled out: read a black->white ramp gamma-corrected and
  the middle is out by ~40 levels from what the painter drew — which is exactly the seam
  this whole function exists to remove. AOwned is the multi-gradient (nil on the fast path);
  the scanner does not own it, so the caller frees both. }
function TyGradientScannerFor(const AFill: TTyFill; const ARect: TRect;
  out AOwned: TBGRACustomGradient): TBGRAGradientScanner;
var
  p1, p2: TPointF;
  cols: array of TBGRAPixel;
  poss: array of Single;
  i: Integer;
begin
  AOwned := nil;
  TyGradientEndpoints(ARect, AFill.GradAngleDeg, p1, p2);
  if TyGradientNeedsStops(AFill) then   { the painter's own rule (#49) }
  begin
    SetLength(cols, Length(AFill.GradStops));
    SetLength(poss, Length(AFill.GradStops));
    for i := 0 to High(AFill.GradStops) do
    begin
      cols[i] := TyColorToBGRA(AFill.GradStops[i].Color);
      poss[i] := AFill.GradStops[i].Pos;
    end;
    AOwned := TBGRAMultiGradient.Create(cols, poss, False, False);
    Result := TBGRAGradientScanner.Create(AOwned, gtLinear, p1, p2);
  end
  else
    Result := TBGRAGradientScanner.Create(TyColorToBGRA(AFill.GradFrom),
      TyColorToBGRA(AFill.GradTo), gtLinear, p1, p2, False);
end;

{ The ONE colour that stands for AFill over ARect: its value at the rect's CENTRE.

  The centre is not an arbitrary pick, it is the minimax point. Every caller reduced to a
  single colour is one whose error shows up as a SEAM around the control's outline — the
  window erase brush, the gaps outside a rounded shape, the colour opacity dims toward —
  and for a ramp the largest distance from the sample to any point of the rect is smallest
  at the centre: half the sweep instead of all of it. Sampling an edge would put the whole
  error on the opposite edge, which is the defect this file just removed. }
function TyFillCentreColor(const AFill: TTyFill; const ARect: TRect): TTyColor;
var
  scan: TBGRAGradientScanner;
  owned: TBGRACustomGradient;
begin
  if AFill.Kind <> tfkLinearGradient then Exit(AFill.Color);
  scan := TyGradientScannerFor(AFill, ARect, owned);
  try
    Result := TyColorFromBGRA(scan.ScanAt((ARect.Left + ARect.Right) / 2,
                                          (ARect.Top + ARect.Bottom) / 2));
  finally
    scan.Free;
    owned.Free;
  end;
end;

{ Re-express AFill — a gradient laid out over APR — as the gradient a painter must lay over
  a rect of ACR's SIZE for the two to be the same ramp where they overlap. This is the fix:
  the child does not get a representative colour, it gets its own slice of the parent's sweep.

  The reparametrisation is exact, not a fit. The painter's endpoints depend only on a rect's
  centre and half-extents, so both rects project onto the SAME axis; within one stop segment
  the colour is an affine function of that projection; and a sub-interval of an affine ramp
  is an affine ramp. So the endpoint colours are SAMPLED from the parent's own scanner —
  which settles the gamma question for free, whichever space it interpolates in — and every
  parent stop falling inside the child's span is carried across at its remapped position.

  The path is preserved on purpose either side of the painter's rule (TyGradientNeedsStops):
  both paths blend in plain sRGB, but they round differently (the simple scanner rounds,
  the multi-gradient truncates), so a two-stop child of a multi-stop parent would switch
  scanners and could sit a level off the ramp it is supposed to continue. When no parent
  stop lands inside the span, a midpoint
  sampled from the parent keeps the count above two — collinear, so it changes nothing but
  the path. A two-stop parent off 0 and 1 is a multi-stop parent here too: its stops are
  where the ramp bends, so they are carried across like any other (#49). }
function TyRebaseGradient(const AFill: TTyFill; const APR, ACR: TRect): TTyFill;
var
  p1, p2, q1, q2: TPointF;
  scan: TBGRAGradientScanner;
  owned: TBGRACustomGradient;
  u0, u1, den: Single;
  i, n: Integer;

  procedure AddStop(AColor: TTyColor; APos: Single);
  begin
    SetLength(Result.GradStops, n + 1);
    Result.GradStops[n].Color := AColor;
    Result.GradStops[n].Pos := APos;
    Inc(n);
  end;

begin
  Result := AFill;
  Result.GradStops := nil;   // rebuilt below; never share the parent's array
  n := 0;
  TyGradientEndpoints(APR, AFill.GradAngleDeg, p1, p2);
  TyGradientEndpoints(ACR, AFill.GradAngleDeg, q1, q2);
  den := Sqr(p2.x - p1.x) + Sqr(p2.y - p1.y);
  scan := TyGradientScannerFor(AFill, APR, owned);
  try
    { A parent with no extent along the axis has no ramp to slice. }
    if den <= 0 then
    begin
      Result.Kind := tfkSolid;
      Result.Color := TyColorFromBGRA(scan.ScanAt(p1.x, p1.y));
      Exit;
    end;
    { The BGRA linear scanner's parameter is the projection onto P1->P2 normalised by its
      squared length (TBGRAGradientScanner.ScanAtLinear + InitTransform). }
    u0 := ((q1.x - p1.x) * (p2.x - p1.x) + (q1.y - p1.y) * (p2.y - p1.y)) / den;
    u1 := ((q2.x - p1.x) * (p2.x - p1.x) + (q2.y - p1.y) * (p2.y - p1.y)) / den;
    Result.GradFrom := TyColorFromBGRA(scan.ScanAt(q1.x, q1.y));
    Result.GradTo := TyColorFromBGRA(scan.ScanAt(q2.x, q2.y));
    { A child that is a sliver ACROSS the axis (or has no size at all) covers a single
      point of the ramp: one colour really is the whole truth there. }
    if u1 - u0 <= 1E-6 then
    begin
      Result.Kind := tfkSolid;
      Result.Color := Result.GradFrom;
      Exit;
    end;
    AddStop(Result.GradFrom, 0);
    if TyGradientNeedsStops(AFill) then
    begin
      for i := 0 to High(AFill.GradStops) do
        if (AFill.GradStops[i].Pos > u0) and (AFill.GradStops[i].Pos < u1) then
          AddStop(AFill.GradStops[i].Color, (AFill.GradStops[i].Pos - u0) / (u1 - u0));
      if n = 1 then
        AddStop(TyColorFromBGRA(scan.ScanAt((q1.x + q2.x) / 2, (q1.y + q2.y) / 2)), 0.5);
    end;
    AddStop(Result.GradTo, 1);
  finally
    scan.Free;
    owned.Free;
  end;
end;

{ Alpha-composite ATop over the OPAQUE AUnder. }
function TyCompositeOver(ATop, AUnder: TTyColor): TTyColor;
var a: Integer;
begin
  a := TyAlphaOf(ATop);
  if a >= 255 then Exit(ATop);
  Result := TyRGB(
    (TyRedOf(ATop)   * a + TyRedOf(AUnder)   * (255 - a)) div 255,
    (TyGreenOf(ATop) * a + TyGreenOf(AUnder) * (255 - a)) div 255,
    (TyBlueOf(ATop)  * a + TyBlueOf(AUnder)  * (255 - a)) div 255);
end;

{ Composite AFill and the opaque AOther against each other, colour by colour: the solid
  face, both gradient ends and every stop. AFillOnTop says which side AFill is — the TOP
  layer when it is a partly transparent background being flattened onto a resolved backdrop,
  the BOTTOM layer when a translucent container is being laid over the backdrop AFill
  describes. Over a gradient the result is still a gradient: a constant layer over an affine
  ramp stays affine, so a translucent panel on a gradient form keeps the sweep. }
procedure TyCompositeFill(var AFill: TTyFill; AOther: TTyColor; AFillOnTop: Boolean);

  function Mix(c: TTyColor): TTyColor;
  begin
    if AFillOnTop then Result := TyCompositeOver(c, AOther)
    else Result := TyCompositeOver(AOther, c);
  end;

var i: Integer;
begin
  if AFill.Kind = tfkLinearGradient then
  begin
    AFill.GradFrom := Mix(AFill.GradFrom);
    AFill.GradTo := Mix(AFill.GradTo);
    for i := 0 to High(AFill.GradStops) do
      AFill.GradStops[i].Color := Mix(AFill.GradStops[i].Color);
  end
  else
    AFill.Color := Mix(AFill.Color);
end;

function TyFillHasAlpha(const AFill: TTyFill): Boolean;
var i: Integer;
begin
  if AFill.Kind <> tfkLinearGradient then
    Exit(TyAlphaOf(AFill.Color) < 255);
  Result := (TyAlphaOf(AFill.GradFrom) < 255) or (TyAlphaOf(AFill.GradTo) < 255);
  for i := 0 to High(AFill.GradStops) do
    if TyAlphaOf(AFill.GradStops[i].Color) < 255 then Result := True;
end;

{ The gradient counterpart of ITyThemedBackground.ThemedBgColor: reconstruct a themed
  form's LINEAR-GRADIENT background as the slice a child at ACR (in the form's client
  space, laid out over APR) must paint. ThemedBgColor answers solid backgrounds only —
  its out-param cannot carry a ramp, and widening the interface means changing its
  implementor (tyControls.Form) — so before this the gradient case fell through to the
  raw LCL Color fallback. ApplyChromeTheme never themes Color for a non-solid background
  either, so that read clDefault, and ColorToRGB(clDefault) masks $20000000 to $000000:
  on aero (the one built-in whose TyForm bg is a gradient, and whose controls carry
  shadows) every windowed control painted OPAQUE BLACK corner notches, on every repaint.
  Measured 2026-08-06/07; guarded by test.formgradientbg.

  The style is resolved through the CHILD's ActiveController — ApplyChromeTheme hands
  the same controller to the surface and (in every stock layout) to the controls, and
  headless/designer fall back to TyDefaultController exactly as ThemedBgColor does. A
  child given a DIFFERENT controller than its form would reconstruct its own theme's
  form ramp; accepted, matching how such a child already resolves everything else.

  APR is the FORM's client rect. A surface/title-bar layout paints the same sweep over
  a rect shortened by the bar, so a vertical ramp's reconstruction can sit tbH early —
  bounded by tbH/formH of the sweep (~1 RGB step on aero's 19-step wash). Knowing the
  true layout rect would take the surface telling us it paints a delegated background;
  not worth an interface for a sub-tolerance error. }
function TyThemedFormGradient(AChild: TControl; const APR, ACR: TRect;
  out AFill: TTyFill): Boolean;
var
  ctrl: TTyCustomStyleController;
  st: TTyStyleSet;
begin
  Result := False;
  if AChild is TTyCustomControl then
    ctrl := TTyCustomControl(AChild).ActiveController
  else if AChild is TTyGraphicControl then
    ctrl := TTyGraphicControl(AChild).ActiveController
  else
    ctrl := TyDefaultController;
  if ctrl = nil then Exit;
  st := ctrl.Model.ResolveStyle('TyForm', '', []);
  if not ((tpBackground in st.Present) and (st.Background.Kind = tfkLinearGradient)) then
    Exit;
  AFill := TyRebaseGradient(st.Background, APR, ACR);
  { The same opaque promise as every other branch: alpha stops are flattened. A top-level
    form has nothing themed behind it, so the backdrop is white, matching the gradient
    branch's own fallback for an unresolvable underlay. }
  if TyFillHasAlpha(AFill) then
    TyCompositeFill(AFill, TyRGB(255, 255, 255), True);
  Result := True;
end;

function TyStyledBackdropFill(AContainer: TControl; const AStyle: TTyStyleSet;
  const ARect: TRect; out AFill: TTyFill; ARest: Boolean): Boolean;
var
  back: TTyFill;
  under: TTyColor;
  pr: TRect;
  pw, ph: Integer;
begin
  Result := False;
  AFill := Default(TTyFill);
  AFill.Kind := tfkSolid;
  if AContainer = nil then Exit;
  { A container with NO background, or a fully TRANSPARENT one (e.g. TyGroupBox
    bg = alpha(#FFFFFF,0)), shows whatever is behind IT — so walk up to the next
    opaque backdrop. Otherwise a child's corner-gap / parent fill would resolve to
    a transparent color and the Win10 DWM glass would show through (an Edit inside
    a group box had system-colored corners). The rect goes up translated, so the
    grandparent's own gradient is still sampled where the CHILD sits. }
  if not (tpBackground in AStyle.Present) then
    Exit(TyResolveParentBgFill(AContainer, ARect, AFill, ARest));
  case AStyle.Background.Kind of
    tfkSolid:
      if TyAlphaOf(AStyle.Background.Color) = 0 then
        Exit(TyResolveParentBgFill(AContainer, ARect, AFill, ARest))
      else if TyAlphaOf(AStyle.Background.Color) < 255 then
      begin
        { A PARTLY transparent container shows the backdrop through itself, so the opaque
          background this function promises is that container COMPOSITED OVER what is behind
          it. Returning its raw value instead breaks the promise in a way that only shows
          up on a widgetset which never clears a damaged region: the child fills with a
          non-opaque "background", its finished bitmap is therefore non-opaque, and every
          repaint composites onto the previous one instead of replacing it. That is the
          GTK3 smearing on exactly the controls that DO call TyFillParentBg. Throwing the
          alpha away instead would keep it opaque but at the wrong hue. }
        if not TyResolveParentBgFill(AContainer, ARect, AFill, ARest) then
        begin
          AFill := Default(TTyFill);
          AFill.Kind := tfkSolid;
          AFill.Color := TyRGB(255, 255, 255);
        end;
        TyCompositeFill(AFill, AStyle.Background.Color, False);
        Result := True;
      end
      else
      begin
        AFill.Kind := tfkSolid;
        AFill.Color := AStyle.Background.Color;
        Result := True;
      end;
    tfkLinearGradient:
      begin
        { The ramp is laid over the container's client rect. Headless, and before a handle
          exists, ClientWidth is the bounds width; the fallback is for the reverse case of a
          control asked about before it has been sized at all. }
        pw := AContainer.ClientWidth;  if pw <= 0 then pw := AContainer.Width;
        ph := AContainer.ClientHeight; if ph <= 0 then ph := AContainer.Height;
        pr := Rect(0, 0, pw, ph);
        AFill := TyRebaseGradient(AStyle.Background, pr, ARect);
        { A gradient may carry alpha stops, and the opaque promise above is the same one
          here for the same reason. Flatten onto the backdrop behind the parent, sampled
          where the child sits so a translucent ramp over a ramp still tracks position. }
        if TyFillHasAlpha(AFill) then
        begin
          if TyResolveParentBgFill(AContainer, ARect, back, ARest) then
            under := TyFillCentreColor(back, ARect)
          else
            under := TyRGB(255, 255, 255);
          TyCompositeFill(AFill, under, True);
        end;
        Result := True;
      end;
  end;
end;

function TyResolveParentBgFill(AChild: TControl; const ARect: TRect;
  out AFill: TTyFill; ARest: Boolean): Boolean;
var
  st: TTyStyleSet;
  r, g, b: Byte;
  tb: ITyThemedBackground;
  bh: ITyBackgroundHost;
  par: TControl;
  pr, cr: TRect;
  pw, ph: Integer;
begin
  Result := False;
  AFill := Default(TTyFill);
  AFill.Kind := tfkSolid;
  if (AChild = nil) or (AChild.Parent = nil) then Exit;
  par := AChild.Parent;
  { ARect arrives in the CHILD's paint space; everything below reasons in the PARENT's,
    because that is the space the parent's background was laid out in. A child's Left/Top
    are already relative to the parent's CLIENT origin, and the client origin is also where
    the parent starts painting (RenderTo fills Rect(0,0,ClientWidth,ClientHeight)), so the
    shift between the two spaces is just the child's bounds. Carrying ARect through rather
    than the child's whole rect is what keeps the SUB-rect callers honest — a group box
    caption band, a tab strip header — since those ask for a slice of themselves. }
  cr := Rect(ARect.Left + AChild.Left, ARect.Top + AChild.Top,
             ARect.Right + AChild.Left, ARect.Bottom + AChild.Top);
  { Headless, and before a handle exists, ClientWidth is the bounds width; the fallback is
    for the reverse case of a control asked about before it has been sized at all. }
  pw := par.ClientWidth;  if pw <= 0 then pw := par.Width;
  ph := par.ClientHeight; if ph <= 0 then ph := par.Height;
  pr := Rect(0, 0, pw, ph);
  if par is TTyCustomControl then
  begin
    if ARest then
      st := TTyCustomControl(par).StyleInState([tysNormal])
    else
      st := TTyCustomControl(par).CurrentStyle;
    Result := TyStyledBackdropFill(par, st, cr, AFill, ARest);
  end
  { A themed container of another lineage (TTyFrame): the same rules, on the background it
    says is its own. Asked before ITyThemedBackground, which such a container may answer
    too and which carries one colour only. }
  else if Supports(par, ITyBackgroundHost, bh) then
  begin
    st := Default(TTyStyleSet);
    if bh.OwnBackground(st.Background) then Include(st.Present, tpBackground);
    Result := TyStyledBackdropFill(par, st, cr, AFill, ARest);
  end
  // A TTyForm parent: use its THEMED TyForm bg (correct at design time too — the LCL
  // Color is only themed by ApplyChromeTheme at runtime). Same value as Color at runtime.
  // Solid via the interface; a GRADIENT via TyThemedFormGradient (the interface's out-param
  // is one colour — see that function for why, and for the aero black-corner history).
  else if Supports(par, ITyThemedBackground, tb) then
  begin
    if tb.ThemedBgColor(AFill.Color) then
      Result := True
    else if TyThemedFormGradient(AChild, pr, cr, AFill) then
      Result := True
    else
    begin
      { An image bg with no live backdrop (headless), or no bg token at all: the LCL
        colour — RESOLVED, never raw. ColorToRGB(clDefault) masks to $000000, and that
        black is exactly what the aero corner notches were made of. }
      RedGreenBlue(ColorToRGB(par.GetColorResolvingParent), r, g, b);
      AFill.Color := TyRGB(r, g, b);
      Result := True;
    end;
  end
  else
  begin
    RedGreenBlue(ColorToRGB(par.GetColorResolvingParent), r, g, b);
    AFill.Color := TyRGB(r, g, b);
    Result := True;
  end;
end;

function TyResolveParentBg(AChild: TControl; out AColor: TTyColor): Boolean;
var
  f: TTyFill;
  r: TRect;
  w, h: Integer;
begin
  Result := False;
  if AChild = nil then Exit;
  { The child's own rect is the space the resolved fill comes back in, so it is also the
    rect the single colour has to be sampled over. }
  w := AChild.ClientWidth;  if w <= 0 then w := AChild.Width;
  h := AChild.ClientHeight; if h <= 0 then h := AChild.Height;
  r := Rect(0, 0, w, h);
  Result := TyResolveParentBgFill(AChild, r, f);
  if Result then AColor := TyFillCentreColor(f, r);
end;

{ True when AControl sits on an image-backed TTyForm (a glass host with a live
  backdrop) AND passes the title-bar gate; then AOffset is the control's top-left in
  the form's backdrop space. False -> caller uses the plain solid parent fill:
  off-form, headless/no-backdrop, an unrealized window, or under-titlebar gated. }
function TyResolveGlassHost(AControl: TControl; out AHost: ITyGlassHost;
  out AOffset: TPoint): Boolean;
var
  p: TControl;
  tag: ITyTitleBarTag;
  co, fo: TPoint;
  inTitle: Boolean;
begin
  Result := False;
  AHost := nil;
  if (AControl = nil) or (AControl.Parent = nil) then Exit;
  // A windowed control needs its handle for ClientOrigin; graphic controls resolve
  // through their parent chain, so only gate the TWinControl case.
  if (AControl is TWinControl) and not TWinControl(AControl).HandleAllocated then Exit;
  p := AControl;
  while (p <> nil) and not Supports(p, ITyGlassHost, AHost) do p := p.Parent;
  if (AHost = nil) or (AHost.GlassSharpBackdrop = nil) then
  begin
    AHost := nil;  // no image backdrop (plain form / headless) — solid fill stands
    Exit;
  end;
  // Title-bar gate: controls in the title bar only see the photo when the theme
  // extended the background under the bar.
  inTitle := False;
  p := AControl;
  while p <> nil do
  begin
    if Supports(p, ITyTitleBarTag, tag) then begin inTitle := True; Break; end;
    p := p.Parent;
  end;
  if inTitle and not AHost.GlassUnderTitlebar then begin AHost := nil; Exit; end;
  co := AControl.ClientOrigin;    // control client (0,0) in screen px
  fo := AHost.GlassClientOrigin;  // form client (0,0) in screen px
  AOffset := Point(co.X - fo.X, co.Y - fo.Y);
  Result := True;
end;

{ #394. The graphic controls of a windowed control's parent -- a TImage, a TShape, a TTyGraphicControl
  -- are painted by the parent on its own surface, under every windowed child: the ones the parent
  would paint, as TWinControl.PaintControls decides. }
function TySiblingShows(AControl: TControl): Boolean;
begin
  Result := not (AControl is TWinControl) and AControl.IsControlVisible
    and (AControl.Width > 0) and (AControl.Height > 0);
end;

function TyGraphicSiblingsUnder(AControl: TControl; const ARect: TRect; out AArea: TRect): Boolean;
var
  par: TWinControl;
  i: Integer;
  c: TControl;
  cr, hit: TRect;
begin
  Result := False;
  AArea := Rect(0, 0, 0, 0);
  if not (AControl is TWinControl) or (AControl.Parent = nil) then Exit;
  par := AControl.Parent;
  { ARect on the parent: the same shift TyResolveParentBgFill makes. }
  cr := Rect(ARect.Left + AControl.Left, ARect.Top + AControl.Top,
             ARect.Right + AControl.Left, ARect.Bottom + AControl.Top);
  for i := 0 to par.ControlCount - 1 do
  begin
    c := par.Controls[i];
    if not TySiblingShows(c) then Continue;
    if not IntersectRect(hit, c.BoundsRect, cr) then Continue;
    if Result then UnionRect(AArea, AArea, hit) else AArea := hit;
    Result := True;
  end;
  if Result then OffsetRect(AArea, -AControl.Left, -AControl.Top);
end;

procedure TyPaintGraphicSiblings(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint);
var
  area, lb: TRect;
  w, h, x, y, a, d, kb, kw: Integer;
  onBlack, onWhite, layer: TBGRABitmap;
  pb, pw, pl: PBGRAPixel;

  function Unmul(AChannel: Byte): Byte;
  var v: Integer;
  begin
    v := AChannel;
    v := (v * 255 + a div 2) div a;
    if v > 255 then v := 255;
    Result := v;
  end;

  { The graphic controls over area, on ABackdrop: what the parent paints there, the way it paints
    it -- the DC moved to each control and clipped to it, then LM_PAINT, in their order. }
  function Render(ABackdrop: TColor): TBGRABitmap;
  var
    bmp: TBitmap;
    par: TWinControl;
    i, save, ox, oy: Integer;
    c: TControl;
    dc, kept: HDC;
    cv: TCanvas;
  begin
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf24bit;
      bmp.SetSize(w, h);
      bmp.Canvas.Brush.Style := bsSolid;
      bmp.Canvas.Brush.Color := ABackdrop;
      bmp.Canvas.FillRect(0, 0, w, h);
      par := AControl.Parent;
      ox := AControl.Left + area.Left;   // the bitmap's (0,0) on the parent
      oy := AControl.Top + area.Top;
      dc := bmp.Canvas.Handle;
      for i := 0 to par.ControlCount - 1 do
      begin
        c := par.Controls[i];
        if not TySiblingShows(c) then Continue;
        if (c.Left >= ox + w) or (c.Top >= oy + h)
           or (c.Left + c.Width <= ox) or (c.Top + c.Height <= oy) then Continue;
        { A graphic control's canvas may hold a DC already -- one of its own paints is going on,
          and this control is being painted onto it. Its WMPaint lets go of the canvas's handle
          when it ends, so the one it held is given back. }
        kept := 0;
        cv := nil;
        if c is TGraphicControl then
        begin
          cv := TGraphicControl(c).Canvas;
          if (cv <> nil) and cv.HandleAllocated then kept := cv.Handle;
        end;
        save := SaveDC(dc);
        try
          MoveWindowOrgEx(dc, c.Left - ox, c.Top - oy);
          IntersectClipRect(dc, 0, 0, c.Width, c.Height);
          c.Perform(LM_PAINT, WParam(dc), 0);
        finally
          RestoreDC(dc, save);
          if kept <> 0 then cv.Handle := kept;
        end;
      end;
      Result := TBGRABitmap.Create(bmp);
    finally
      bmp.Free;
    end;
  end;

begin
  if not TyGraphicSiblingsUnder(AControl, ARect, area) then Exit;
  { Only what the layer holds: an embedded scroll bar fills its host's whole rect on a layer the
    size of the bar, and the rest would be painted for nothing. }
  lb := APainter.LayerBounds;
  OffsetRect(area, AOrigin.X, AOrigin.Y);
  if not IntersectRect(area, area, lb) then Exit;
  OffsetRect(area, -AOrigin.X, -AOrigin.Y);
  w := area.Right - area.Left;
  h := area.Bottom - area.Top;
  if (w <= 0) or (h <= 0) then Exit;
  onBlack := nil;
  onWhite := nil;
  layer := nil;
  try
    { Painted twice, on black and on white: where the two agree the controls covered the pixel,
      where they differ they let the backdrop through, and by how much is the difference. That
      is a layer with alpha -- an anti-aliased edge, a PNG's transparency -- to lay over whatever
      fill is already there, at whatever scale the painter's layer is. }
    onBlack := Render(clBlack);
    onWhite := Render(clWhite);
    layer := TBGRABitmap.Create(w, h, BGRAPixelTransparent);
    for y := 0 to h - 1 do
    begin
      pb := onBlack.ScanLine[y];
      pw := onWhite.ScanLine[y];
      pl := layer.ScanLine[y];
      for x := 0 to w - 1 do
      begin
        { Through Integer locals: Integer(p^.red) on a Byte field is a variable typecast in FPC
          and reads four bytes. }
        kw := pw^.red;  kb := pb^.red;   d := kw - kb;
        kw := pw^.green; kb := pb^.green; d := d + kw - kb;
        kw := pw^.blue; kb := pb^.blue;  d := (d + kw - kb) div 3;
        a := 255 - d;
        if a < 0 then a := 0 else if a > 255 then a := 255;
        if a > 0 then
          pl^ := BGRA(Unmul(pb^.red), Unmul(pb^.green), Unmul(pb^.blue), a)
        else
          pl^ := BGRAPixelTransparent;
        Inc(pb);
        Inc(pw);
        Inc(pl);
      end;
    end;
    layer.InvalidateBitmap;
    APainter.DrawLayer(Rect(area.Left + AOrigin.X, area.Top + AOrigin.Y,
      area.Right + AOrigin.X, area.Bottom + AOrigin.Y), layer);
  finally
    layer.Free;
    onWhite.Free;
    onBlack.Free;
  end;
end;

type
  { #394. Where the graphic controls under a control are painted with its parent's background:
    all of the rect, or only its corner gaps -- for a frame whose own body covers the rest. }
  TTySiblingScope = (sscWhole, sscCorners);

procedure TyPaintSiblingsInScope(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; AScope: TTySiblingScope; const ACorners: TTyCorners);
var
  w, h: Integer;

  procedure Corner(ARadius: Integer; ARight, ABottom: Boolean);
  var
    r: TRect;
    side: Integer;
  begin
    if ARadius <= 0 then Exit;
    { The arc's anti-aliased edge reaches one pixel further. }
    side := APainter.Scale(ARadius) + 1;
    if side > w then side := w;
    if side > h then side := h;
    if ARight then r.Left := ARect.Right - side else r.Left := ARect.Left;
    if ABottom then r.Top := ARect.Bottom - side else r.Top := ARect.Top;
    r.Right := r.Left + side;
    r.Bottom := r.Top + side;
    TyPaintGraphicSiblings(AControl, APainter, r, AOrigin);
  end;

begin
  if AScope = sscWhole then
  begin
    TyPaintGraphicSiblings(AControl, APainter, ARect, AOrigin);
    Exit;
  end;
  w := ARect.Right - ARect.Left;
  h := ARect.Bottom - ARect.Top;
  Corner(ACorners.TL, False, False);
  Corner(ACorners.TR, True, False);
  Corner(ACorners.BR, True, True);
  Corner(ACorners.BL, False, True);
end;

{ TyFillParentBgAt, with the graphic controls under AControl painted over the parent's
  background in AScope. }
procedure TyFillParentBgScoped(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const AStyle: TTyStyleSet; AScope: TTySiblingScope;
  const ACorners: TTyCorners);
var
  host: ITyGlassHost;
  off: TPoint;
  f: TTyFill;
  dst: TRect;
begin
  { ARect 说的是「AControl 的哪一片」,dst 说的是「画到画笔的哪儿」。两者从前是同一个矩形,
    只有替别人画(内嵌条替宿主铺背景)时才分开;AOrigin = (0,0) 时下面每一句都与原来一字
    不差。 }
  dst := Rect(ARect.Left + AOrigin.X, ARect.Top + AOrigin.Y,
              ARect.Right + AOrigin.X, ARect.Bottom + AOrigin.Y);
  if TyResolveGlassHost(AControl, host, off) then
  begin
    // Image-backed form: the SHARP photo slice is the opaque base for EVERY control,
    // so the corners outside its rounded shape read as the form's photo, not a flat
    // fill. Glass controls then get the round-clipped blurred pane + tint on top.
    // ARect may be a sub-rect (group-box frame below its caption, tab content frame
    // below the header), so fold its origin into the backdrop sample — the painter
    // puts ASrcOffset at FBmp(dst.Left,dst.Top), and that pixel must show
    // backdrop(off.X+ARect.Left, off.Y+ARect.Top) for the photo to stay seamless.
    APainter.FillImageSlice(dst, host.GlassSharpBackdrop,
      Point(off.X + ARect.Left, off.Y + ARect.Top));
    { #394: the graphic controls on the form lie over its photo, under the glass pane. }
    TyPaintSiblingsInScope(AControl, APainter, ARect, AOrigin, AScope, ACorners);
    if tpGlass in AStyle.Present then
      APainter.FillGlass(dst, host.GlassBackdrop,
        Point(off.X + ARect.Left, off.Y + ARect.Top),
        AStyle.Background.GlassTint, TyEffectiveCorners(AStyle));
  end
  { Not the single-colour resolver: the fill comes back already re-expressed in ARect's
    space, so a gradient parent hands down the slice of its sweep that ARect covers instead
    of one representative colour smeared flat across it. A gradient resolves against the
    rect it is FILLED into, and dst is ARect moved, not resized -- so the slice is the same. }
  else if TyResolveParentBgFill(AControl, ARect, f) then
  begin
    APainter.FillBackground(dst, f, 0);
    { #394: and over it the graphic controls the parent paints under this control (a TImage).
      A windowed control's window covers them, so it shows them itself. }
    TyPaintSiblingsInScope(AControl, APainter, ARect, AOrigin, AScope, ACorners);
  end;
end;

procedure TyFillParentBg(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
begin
  TyFillParentBgScoped(AControl, APainter, ARect, Point(0, 0), AStyle, sscWhole,
    Default(TTyCorners));
end;

procedure TyFillParentBgAt(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const AStyle: TTyStyleSet);
begin
  TyFillParentBgScoped(AControl, APainter, ARect, AOrigin, AStyle, sscWhole,
    Default(TTyCorners));
end;

{ #394. Whether a frame drawn in AEff (render style applied) covers its rect but for the corner
  gaps: an opaque solid or gradient body, no glass, no opacity. Then what lies under the control
  is seen only in those gaps. }
function TyFrameBodyCovers(const AEff: TTyStyleSet): Boolean;
begin
  Result := (tpBackground in AEff.Present)
    and (AEff.Background.Kind in [tfkSolid, tfkLinearGradient])
    and not TyFillHasAlpha(AEff.Background)
    and not (tpGlass in AEff.Present)
    and not ((tpOpacity in AEff.Present) and (AEff.Opacity < 1));
end;

{ #394. DrawFrame's ground: the parent's background, and the graphic controls under the control
  where they can be seen -- only in the corner gaps when the body covers the rest (ABodyCovers:
  content laid over all of it but those, as DrawFrameUnderContent's is). }
procedure TyFillFrameGround(AControl: TControl; APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; ABodyCovers: Boolean);
var
  corners: TTyCorners;
  eff: TTyStyleSet;
begin
  corners := TyEffectiveCorners(AStyle);
  eff := AStyle;
  TyApplyRenderStyle(eff, corners);
  if ABodyCovers or TyFrameBodyCovers(eff) then
    TyFillParentBgScoped(AControl, APainter, ARect, Point(0, 0), AStyle, sscCorners, corners)
  else
    TyFillParentBgScoped(AControl, APainter, ARect, Point(0, 0), AStyle, sscWhole, corners);
end;

procedure TyFillCornerGapsUnder(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const ACorners: TTyCorners; AColor: TTyColor);
var
  own, area: TRect;
  saved, ground: TBGRABitmap;
  op: Single;
begin
  own := Rect(ARect.Left - AOrigin.X, ARect.Top - AOrigin.Y,
              ARect.Right - AOrigin.X, ARect.Bottom - AOrigin.Y);
  if not TyGraphicSiblingsUnder(AOwner, own, area) then
  begin
    APainter.FillCornerGaps(ARect, ACorners, AColor);
    Exit;
  end;
  { The ground is painted where the frame is and taken, and the frame put back: then the gaps
    get the ground as FillCornerGaps gives them its colour. Laid as it lies, not dimmed with the
    layer, as FillCornerGaps lays its colour. }
  saved := APainter.CopyPixels(ARect);
  if saved = nil then Exit;
  ground := nil;
  op := APainter.Opacity;
  try
    APainter.Opacity := 1;
    try
      TyFillParentBgScoped(AOwner, APainter, own, AOrigin, EmptyStyleSet, sscCorners, ACorners);
      ground := APainter.CopyPixels(ARect);
    finally
      APainter.Opacity := op;
    end;
    APainter.PutPixels(ARect, saved);
    APainter.FillCornerGapsFrom(ARect, ACorners, ground);
  finally
    ground.Free;
    saved.Free;
  end;
end;

procedure TyApplyStyleOpacity(AControl: TControl; APainter: TTyPainter;
  const AStyle: TTyStyleSet);
var pc: TTyColor;
begin
  if tpOpacity in AStyle.Present then
  begin
    APainter.Opacity := AStyle.Opacity;
    // Dim TOWARD the opaque parent/surface bg, not toward transparency (see EndPaint):
    // a disabled control must not expose the Win10 DWM glass. 0 base = plain alpha-reduce.
    if TyResolveParentBg(AControl, pc) then APainter.OpacityBase := pc;
  end;
end;

{ v3/B2. Draw an outset/inset two-tone 3D bevel for the border, deriving the light/dark edge
  colours from border-color (lighten TL / darken BR for a raised outset; swapped for a sunken
  inset). Bevels are square by nature — the fill's corner radius is not applied to the edges. }
procedure TyDrawBevelBorder(APainter: TTyPainter; const ARect: TRect; const AStyle: TTyStyleSet);
var light, dark: TTyColor;
begin
  light := TyLighten(AStyle.BorderColor, 40);   // Pct is 0..100
  dark := TyDarken(AStyle.BorderColor, 40);
  if AStyle.BorderStyle = tbsInset then
    APainter.DrawEdge(ARect, AStyle.BorderWidth, dark, light)   // sunken: TL dark, BR light
  else
    APainter.DrawEdge(ARect, AStyle.BorderWidth, light, dark);  // raised (outset): TL light, BR dark
end;

function TyTryDrawGlyphOverride(APainter: TTyPainter; AController: TTyCustomStyleController;
  const ARect: TRect; const ATokenName: string; AColor: TTyColor): Boolean;
{ v3/C5 core. If the theme sets ATokenName to a valid glyph override, render that icon-font
  glyph into ARect and return True (honoured even if it renders blank — the theme asked for
  it); else return False so the caller draws its OWN default (a vector glyph, DrawDropChevron,
  …). This is the seam controls that don't use a plain vector kind (e.g. the drop chevron) hook. }
begin
  Result := (AController <> nil)
    and TyTryDrawGlyphText(APainter, ARect, AController.Model.RawVar(ATokenName), AColor);
end;

function TyTryDrawGlyphText(APainter: TTyPainter; const ARect: TRect; const AToken: string;
  AColor: TTyColor): Boolean;
var
  sz: Integer;
  bmp: TBGRABitmap;
begin
  Result := False;
  if AToken = '' then Exit;
  sz := ARect.Right - ARect.Left;
  if ARect.Bottom - ARect.Top < sz then sz := ARect.Bottom - ARect.Top;
  { Rendered for the layer: Dev(sz) raster pixels, which DrawGlyphBitmap places 1:1 (#83). }
  bmp := TyRenderGlyphToken(AToken, APainter.Dev(sz), AColor);   // nil when the token is malformed
  if bmp = nil then Exit;
  try
    APainter.DrawGlyphBitmap(ARect, bmp);
  finally
    bmp.Free;
  end;
  Result := True;
end;

function TyGlyphKindToken(AKind: TTyGlyphKind): string;
{ v3/C5. Canonical '--glyph-<kind>' override token for a vector glyph kind ('' = no token). }
begin
  case AKind of
    tgClose:              Result := '--glyph-close';
    tgMinimize:           Result := '--glyph-minimize';
    tgMaximize:           Result := '--glyph-maximize';
    tgRestore:            Result := '--glyph-restore';
    tgCheck:              Result := '--glyph-check';
    tgCheckIndeterminate: Result := '--glyph-check-indeterminate';
    tgRadioDot:           Result := '--glyph-radio';
    tgChevronDown:        Result := '--glyph-chevron-down';
    tgChevronRight:       Result := '--glyph-chevron-right';
    tgChevronLeft:        Result := '--glyph-chevron-left';
    tgArrowUp:            Result := '--glyph-arrow-up';
    tgArrowDown:          Result := '--glyph-arrow-down';
    tgArrowLeft:          Result := '--glyph-arrow-left';
    tgArrowRight:         Result := '--glyph-arrow-right';
    tgTriangleUp:         Result := '--glyph-triangle-up';
    tgTriangleDown:       Result := '--glyph-triangle-down';
    tgTriangleLeft:       Result := '--glyph-triangle-left';
    tgTriangleRight:      Result := '--glyph-triangle-right';
    tgInfo:               Result := '--glyph-info';
    tgSuccess:            Result := '--glyph-success';
    tgWarning:            Result := '--glyph-warning';
    tgError:              Result := '--glyph-error';
    tgChevronUp:          Result := '--glyph-chevron-up';
  else
    Result := '';
  end;
end;

function TyChevronInk(AController: TTyCustomStyleController; AColor: TTyColor): TTyColor;
var
  ctrl: TTyCustomStyleController;
  a: Integer;
begin
  if AController <> nil then ctrl := AController else ctrl := TyDefaultController;
  a := ctrl.Metric('--glyph-chevron-alpha', TyChevronAlpha);
  if a < 0 then a := 0;
  if a > 255 then a := 255;
  a := ((AColor shr 24) and $FF) * a div 255;
  Result := (AColor and $00FFFFFF) or (TTyColor(a) shl 24);
end;

procedure TyDrawDropChevron(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AZoneRect: TRect; AColor: TTyColor);
var
  ctrl: TTyCustomStyleController;
  ink: TTyColor;
begin
  if AController <> nil then ctrl := AController else ctrl := TyDefaultController;
  ink := TyChevronInk(ctrl, AColor);
  if TyTryDrawGlyphOverride(APainter, AController, AZoneRect, '--glyph-dropdown', ink) then Exit;
  APainter.DrawChevron(AZoneRect, tgChevronDown, ink,
    ctrl.Metric('--glyph-chevron-size', TyDropChevronSize));
end;

function TyDropZonePad(AController: TTyCustomStyleController): Integer;
var
  ctrl: TTyCustomStyleController;
begin
  if AController <> nil then ctrl := AController else ctrl := TyDefaultController;
  Result := ctrl.Metric('--field-drop-pad', TyFieldDropPad);
  if Result < 0 then Result := 0;
end;

function TyDropZoneWidth(AController: TTyCustomStyleController): Integer;
var
  ctrl: TTyCustomStyleController;
begin
  if AController <> nil then ctrl := AController else ctrl := TyDefaultController;
  Result := ctrl.Metric('--field-button-width', TyFieldButtonWidth) + 2 * TyDropZonePad(ctrl);
end;

procedure TyDrawChevron(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor);
var
  ctrl: TTyCustomStyleController;
  ink: TTyColor;
begin
  if AController <> nil then ctrl := AController else ctrl := TyDefaultController;
  ink := TyChevronInk(ctrl, AColor);
  if TyTryDrawGlyphOverride(APainter, AController, AZoneRect, TyGlyphKindToken(AKind), ink) then Exit;
  APainter.DrawChevron(AZoneRect, AKind, ink,
    ctrl.Metric('--glyph-chevron-size', TyDropChevronSize));
end;

procedure TyDrawNavArrow(APainter: TTyPainter; AController: TTyCustomStyleController;
  const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor);
var
  ctrl: TTyCustomStyleController;
  ink: TTyColor;
begin
  if AController <> nil then ctrl := AController else ctrl := TyDefaultController;
  ink := TyChevronInk(ctrl, AColor);
  if TyTryDrawGlyphOverride(APainter, AController, AZoneRect, TyGlyphKindToken(AKind), ink) then Exit;
  APainter.DrawNavArrow(AZoneRect, AKind, ink,
    ctrl.Metric('--glyph-arrow-size', TyNavArrowSize));
end;

function TySquareGlyphBox(const ARect: TRect): TRect;
var
  w, h, s, dx, dy: Integer;
begin
  w := ARect.Right - ARect.Left;
  h := ARect.Bottom - ARect.Top;
  if (w <= 0) or (h <= 0) then Exit(Rect(0, 0, 0, 0));
  s := w;
  if h < s then s := h;
  dx := (w - s) div 2;
  dy := (h - s) div 2;
  Result := Rect(ARect.Left + dx, ARect.Top + dy, ARect.Left + dx + s, ARect.Top + dy + s);
end;

procedure TyDrawGlyph(APainter: TTyPainter; AController: TTyCustomStyleController;
  const ARect: TRect; const ATokenName: string; AVectorKind: TTyGlyphKind;
  AColor: TTyColor; AThickness: Integer; APadLogical: Integer = 4);
begin
  // The icon-font override fills ARect itself — a font glyph has its own side bearings, so the
  // vector's pad does not apply to it.
  if not TyTryDrawGlyphOverride(APainter, AController, ARect, ATokenName, AColor) then
    APainter.DrawGlyph(ARect, AVectorKind, AColor, AThickness, APadLogical);
end;

procedure TyDrawGlyph(APainter: TTyPainter; AController: TTyCustomStyleController;
  const ARect: TRect; AVectorKind: TTyGlyphKind; AColor: TTyColor; AThickness: Integer;
  APadLogical: Integer = 4);
{ v3/C5. Convenience: the override token is derived from the kind (--glyph-<kind>). }
begin
  TyDrawGlyph(APainter, AController, ARect, TyGlyphKindToken(AVectorKind), AVectorKind, AColor,
    AThickness, APadLogical);
end;

{ v3/D. Expand a render-style FAMILY preset into concrete border/radius defaults — only for
  properties the theme did NOT set explicitly — so a skin writes 'render-style: bevel3d'
  instead of border-style + border-width + border-color + border-radius on every control.
  bevel3d = raised (outset), inset3d = sunken (inset); both are square and, when the theme
  gives no border-color, derive the bevel from the (solid) background face. }
procedure TyApplyRenderStyle(var AStyle: TTyStyleSet; var ACorners: TTyCorners);
begin
  if not (tpRenderStyle in AStyle.Present) then Exit;
  if AStyle.RenderStyle = trsFlat then Exit;
  if not (tpBorderStyle in AStyle.Present) then
  begin
    if AStyle.RenderStyle = trsInset3D then AStyle.BorderStyle := tbsInset
    else AStyle.BorderStyle := tbsOutset;
    Include(AStyle.Present, tpBorderStyle);
  end;
  if not (tpBorderWidth in AStyle.Present) then
  begin
    AStyle.BorderWidth := 2;   // classic 3D default
    Include(AStyle.Present, tpBorderWidth);
  end;
  if (not (tpBorderColor in AStyle.Present)) and (tpBackground in AStyle.Present) then
  begin
    AStyle.BorderColor := AStyle.Background.Color;   // derive the bevel from the face
    Include(AStyle.Present, tpBorderColor);
  end;
  ACorners := TyUniformCorners(0);   // 3D bevels are square
end;

procedure TyFillSubElement(APainter: TTyPainter; const ARect: TRect; const AStyle: TTyStyleSet;
  const ACorners: TTyCorners);
var
  eff: TTyStyleSet;
  corners: TTyCorners;
begin
  eff := AStyle;
  corners := ACorners;
  TyApplyRenderStyle(eff, corners);
  if tpBackground in eff.Present then
    APainter.FillBackground(ARect, eff.Background, corners, TyBorderVisible(eff));
  if TyBorderVisible(eff) then
    if eff.BorderStyle in [tbsOutset, tbsInset] then
      TyDrawBevelBorder(APainter, ARect, eff)
    else
      APainter.StrokeBorder(ARect, corners, eff.BorderWidth, eff.BorderColor);
end;

procedure TyDrawFrameUnderlay(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
var
  corners: TTyCorners;
  effStyle: TTyStyleSet;
begin
  if (tpShadow in AStyle.Present) and (TyAlphaOf(AStyle.ShadowColor) > 0) then
    APainter.DropShadow(ARect, AStyle.BorderRadius, AStyle.ShadowColor, AStyle.ShadowBlur, AStyle.ShadowOffset);
  corners := TyEffectiveCorners(AStyle);
  effStyle := AStyle;
  TyApplyRenderStyle(effStyle, corners);   // v3/D: expand a render-style family preset
  if tpBackground in effStyle.Present then
    APainter.FillBackground(ARect, effStyle.Background, corners, TyBorderVisible(effStyle));
end;

procedure TyDrawFrameChrome(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
begin
  TyDrawFrameChromeAt(AOwner, APainter, ARect, Point(0, 0), AStyle);
end;

procedure TyDrawFrameChromeAt(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const AStyle: TTyStyleSet);
var
  corners, ringCorners: TTyCorners;
  off: Integer;
  ringRect: TRect;
  pc: TTyColor;
  gHost: ITyGlassHost;
  gOff: TPoint;
  effStyle: TTyStyleSet;
begin
  corners := TyEffectiveCorners(AStyle);
  effStyle := AStyle;
  TyApplyRenderStyle(effStyle, corners);   // the same expansion the underlay saw
  if TyBorderVisible(effStyle) then
    if effStyle.BorderStyle in [tbsOutset, tbsInset] then
      TyDrawBevelBorder(APainter, ARect, effStyle)   // v3/B2 two-tone 3D bevel
    else
      APainter.StrokeBorder(ARect, corners, effStyle.BorderWidth, effStyle.BorderColor);
  // A windowed control paints into its own opaque bitmap, so a drop shadow's blur bleeds
  // into the corner gaps OUTSIDE the rounded background — it can't cast onto the parent, so
  // it just leaves a dirty patch there. Re-paint those gaps with the flat parent background
  // to keep the rounded silhouette clean. Only when there IS a shadow + a solid (non-glass)
  // parent — the glass path already shows the form photo through the corners. (The shadow
  // INSIDE the rounded shape, e.g. a checkbox box, is untouched.)
  if (tpShadow in AStyle.Present) and (TyAlphaOf(AStyle.ShadowColor) > 0)
     and not TyResolveGlassHost(AOwner, gHost, gOff) and TyResolveParentBg(AOwner, pc) then
    TyFillCornerGapsUnder(AOwner, APainter, ARect, AOrigin, corners, pc);   // #394: or what is under it
  // Focus ring: only present when a ':focus { outline: ... }' rule resolved.
  if (tpOutline in AStyle.Present) and (AStyle.OutlineWidth > 0) then
  begin
    off := APainter.Scale(AStyle.OutlineOffset);
    ringRect := Rect(ARect.Left + off, ARect.Top + off, ARect.Right - off, ARect.Bottom - off);
    ringCorners.TL := corners.TL - AStyle.OutlineOffset; if ringCorners.TL < 0 then ringCorners.TL := 0;
    ringCorners.TR := corners.TR - AStyle.OutlineOffset; if ringCorners.TR < 0 then ringCorners.TR := 0;
    ringCorners.BR := corners.BR - AStyle.OutlineOffset; if ringCorners.BR < 0 then ringCorners.BR := 0;
    ringCorners.BL := corners.BL - AStyle.OutlineOffset; if ringCorners.BL < 0 then ringCorners.BL := 0;
    APainter.StrokeBorder(ringRect, ringCorners, AStyle.OutlineWidth, AStyle.OutlineColor);
  end;
end;

procedure TyDrawChromeFrame(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet);
begin
  TyDrawChromeFrameAt(AOwner, APainter, ARect, Point(0, 0), AStyle);
end;

procedure TyDrawChromeFrameAt(AOwner: TControl; APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint; const AStyle: TTyStyleSet);
var
  corners: TTyCorners;
  effStyle: TTyStyleSet;
  pc: TTyColor;
  gHost: ITyGlassHost;
  gOff: TPoint;
begin
  corners := TyEffectiveCorners(AStyle);
  effStyle := AStyle;
  TyApplyRenderStyle(effStyle, corners);   // the shape the host's own fill has
  if TyFrameHasChrome(AStyle)
     and ((corners.TL > 0) or (corners.TR > 0) or (corners.BR > 0) or (corners.BL > 0))
     and not TyResolveGlassHost(AOwner, gHost, gOff) and TyResolveParentBg(AOwner, pc) then
    TyFillCornerGapsUnder(AOwner, APainter, ARect, AOrigin, corners, pc);   // #394: or what is under it
  TyDrawFrameChromeAt(AOwner, APainter, ARect, AOrigin, AStyle);
end;

procedure TTyGraphicControl.DrawFrame(APainter: TTyPainter; const ARect: TRect; const AStyle: TTyStyleSet);
var
  corners, ringCorners: TTyCorners;
  off: Integer;
  ringRect: TRect;
  effStyle: TTyStyleSet;
begin
  TyFillParentBg(Self, APainter, ARect, AStyle);
  TyApplyStyleOpacity(Self, APainter, AStyle);
  if (tpShadow in AStyle.Present) and (TyAlphaOf(AStyle.ShadowColor) > 0) then
    APainter.DropShadow(ARect, AStyle.BorderRadius, AStyle.ShadowColor, AStyle.ShadowBlur, AStyle.ShadowOffset);
  corners := TyEffectiveCorners(AStyle);
  effStyle := AStyle;
  TyApplyRenderStyle(effStyle, corners);   // v3/D: expand a render-style family preset
  if tpBackground in effStyle.Present then
    APainter.FillBackground(ARect, effStyle.Background, corners, TyBorderVisible(effStyle));
  if TyBorderVisible(effStyle) then
    if effStyle.BorderStyle in [tbsOutset, tbsInset] then
      TyDrawBevelBorder(APainter, ARect, effStyle)   // v3/B2 two-tone 3D bevel
    else
      APainter.StrokeBorder(ARect, corners, effStyle.BorderWidth, effStyle.BorderColor);
  // Focus ring: only present when a ':focus { outline: ... }' rule resolved.
  if (tpOutline in AStyle.Present) and (AStyle.OutlineWidth > 0) then
  begin
    off := APainter.Scale(AStyle.OutlineOffset);
    ringRect := Rect(ARect.Left + off, ARect.Top + off, ARect.Right - off, ARect.Bottom - off);
    ringCorners.TL := corners.TL - AStyle.OutlineOffset; if ringCorners.TL < 0 then ringCorners.TL := 0;
    ringCorners.TR := corners.TR - AStyle.OutlineOffset; if ringCorners.TR < 0 then ringCorners.TR := 0;
    ringCorners.BR := corners.BR - AStyle.OutlineOffset; if ringCorners.BR < 0 then ringCorners.BR := 0;
    ringCorners.BL := corners.BL - AStyle.OutlineOffset; if ringCorners.BL < 0 then ringCorners.BL := 0;
    APainter.StrokeBorder(ringRect, ringCorners, AStyle.OutlineWidth, AStyle.OutlineColor);
  end;
end;

procedure TTyGraphicControl.PointerStateChanged;
begin
  Invalidate;
end;

procedure TTyGraphicControl.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  PointerStateChanged;
end;

procedure TTyGraphicControl.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  PointerStateChanged;
end;

procedure TTyGraphicControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FPressed := True;
    PointerStateChanged;
  end;
end;

procedure TTyGraphicControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FPressed := False;
    PointerStateChanged;
  end;
end;

procedure TTyGraphicControl.WndProc(var TheMessage: TLMessage);
var
  dc: HDC;
begin
  { WHY the hook is here and not at the end of Paint.

    Every control in this library paints the same way: build the frame into a BGRA layer,
    then let TTyPainter.EndPaint composite that layer onto the canvas. EndPaint OVERWRITES
    the canvas rectangle it owns, so anything drawn to the canvas earlier in the same pass
    is gone -- the two-pass GDI note in tyControls.Menu and the ghosted-icon work in
    tyControls.TreeView are both scars from exactly that. A hook fired from inside Paint
    would therefore be a hook whose output silently disappears, and a property the control
    offers but ignores is the defect this pass exists to remove.

    Paint itself is not a place a BASE class can wrap: 100+ controls override it, none call
    inherited, and each one's Paint/RenderTo pair finishes its composite differently (one
    painter, several painters, or a cached blit). LM_PAINT is the one point upstream of all
    of them -- whatever shape Paint took, it has returned by the time we get control back,
    so the composite is finished by construction and there is nothing per-control to wire.

    WHY WndProc and not a WMPaint message handler: TGraphicControl.WMPaint is PRIVATE, so a
    descendant in another unit cannot call it, and a same-message handler here would REPLACE
    it -- swallowing the LCL's canvas-handle setup and, worse, whatever the LCL adds to it
    later. Post-processing after inherited WndProc keeps that layer whole. The LCL clears
    Canvas.Handle on its way out, so the handle is re-established for the handler and
    released again -- and none of that runs unless a handler exists. With OnPaint unassigned
    this override is one integer compare per message. }
  inherited WndProc(TheMessage);
  if (TheMessage.Msg = CM_PARENTFONTCHANGED) and not ParentFont then
    TyParentChainFontChanged(Self);   // #112
  if (TheMessage.Msg <> LM_PAINT) or not Assigned(OnPaint) then Exit;
  // TLMPaint.DC occupies the WParam slot (both sit directly after Msg/UnusedMsg), which is
  // also where Perform(LM_PAINT, DC, 0) puts it.
  dc := HDC(TheMessage.WParam);
  if dc = 0 then Exit;
  Canvas.Lock;
  try
    Canvas.Handle := dc;
    try
      OnPaint(Self);
    finally
      Canvas.Handle := 0;
    end;
  finally
    Canvas.Unlock;
  end;
end;

{ TTyCustomControl }

constructor TTyCustomControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyBornAtDesignPPI(Font);     // see SetParent's declaration on TTyGraphicControl
  // Render to one offscreen buffer and blit once: eliminates the background-erase
  // flash on every repaint (notably the 530ms caret-blink Invalidate). Pixel output
  // is unchanged; only the on-screen WMPaint path is affected (RenderTo bypasses it).
  DoubleBuffered := True;
  TyBindController(Self, FController, FStyleSource, FNativeParentPath);
end;

procedure TTyCustomControl.SetParent(AParent: TWinControl);
var
  ppi: Integer;
begin
  inherited SetParent(AParent);
  if FStyleSource <> nil then UpdateController;
  // See the TTyGraphicControl twin.
  ppi := TyParentPPIToAdopt(Self, AParent);
  if ppi > 0 then
    Font.PixelsPerInch := ppi;
end;

procedure TTyCustomControl.ShouldAutoAdjust(var AWidth, AHeight: Boolean);
var
  pw, ph: Integer;
begin
  // See the TTyGraphicControl twin.
  inherited ShouldAutoAdjust(AWidth, AHeight);
  if not AutoSize then Exit;
  pw := 0;
  ph := 0;
  CalculatePreferredSize(pw, ph, True);
  if pw <= 0 then AWidth := True;
  if ph <= 0 then AHeight := True;
end;

function TTyCustomControl.GetVersion: string;
begin
  Result := TyVersion;
end;

function TTyCustomControl._AddRef: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
begin
  Result := -1;
end;

function TTyCustomControl._Release: Integer; {$IFDEF WINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
begin
  Result := -1;
end;

destructor TTyCustomControl.Destroy;
begin
  TyUpdateChildControllers(Self);
  TyReleaseController(Self, FStyleSource);
  FreeAndNil(FOvrMetrics);
  FreeAndNil(FOvrReads);
  FreeAndNil(FChromeCache);
  inherited Destroy;
end;

procedure TTyCustomControl.CheckStyleLayout;
var
  ver: Cardinal;
begin
  if FInStyleLayout or ([csLoading, csDestroying] * ComponentState <> []) then Exit;
  ver := ActiveController.Model.ThemeVersion;
  if not FStyleLayoutDirty and (ver = FStyleLayoutVer) then Exit;
  FInStyleLayout := True;
  try
    FStyleLayoutDirty := False;
    FStyleLayoutVer := ver;
    KeepColorThemed;
    StyleLayoutChanged;
  finally
    FInStyleLayout := False;
  end;
end;

procedure TTyCustomControl.StyleLayoutChanged;
begin
  if ControlCount > 0 then ReAlign;
end;

function TTyCustomControl.ThemesChildBackdrop: Boolean;
begin
  Result := csAcceptsControls in ControlStyle;
end;

procedure TTyCustomControl.KeepColorThemed;
var
  f: TTyFill;
  r: TRect;
  w, h: Integer;
  c: TColor;
begin
  if FInThemedColor or ([csDesigning, csLoading, csDestroying] * ComponentState <> []) then
    Exit;
  if not ThemesChildBackdrop then Exit;
  { Ours to set while nobody else has: it still follows the parent, was never set, or is
    the colour this procedure assigned last. }
  if not (ParentColor or (Color = clDefault) or ColorIsThemed) then
  begin
    FThemedColorSet := False;
    Exit;
  end;
  w := ClientWidth;  if w <= 0 then w := Width;
  h := ClientHeight; if h <= 0 then h := Height;
  r := Rect(0, 0, w, h);
  if not TyStyledBackdropFill(Self, StyleInState([tysNormal]), r, f, True) then Exit;
  c := TyColorToLCL(TyFillCentreColor(f, r));
  if Color = c then Exit;   // already there, by ParentColor or from last time
  FInThemedColor := True;   // SetColor invalidates, which comes back through CheckStyleLayout
  try
    Color := c;
    FThemedColor := c;
    FThemedColorSet := True;
  finally
    FInThemedColor := False;
  end;
end;

function TTyCustomControl.ColorIsThemed: Boolean;
begin
  Result := FThemedColorSet and (Color = FThemedColor);
end;

function TTyCustomControl.ColorIsStored: Boolean;
begin
  Result := inherited ColorIsStored and not ColorIsThemed;
end;

function TTyCustomControl.ParentColorIsStored: Boolean;
begin
  Result := not ColorIsThemed;
end;

procedure TTyCustomControl.Loaded;
begin
  inherited Loaded;
  { LCL has just copied the parent's colour into a ParentColor control (TControl.Loaded),
    and will into this control's children, which are loaded after it. }
  KeepColorThemed;
end;

procedure TTyCustomControl.FontChanged(Sender: TObject);
begin
  if Sender = GTySilentFont then Exit;   // #207: being born, see TyBornAtDesignPPI
  inherited FontChanged(Sender);
  FStyleLayoutDirty := True;
  CheckStyleLayout;
end;

procedure TTyCustomControl.SetStyleClass(const AValue: string);
begin
  if FStyleClass = AValue then Exit;
  FStyleClass := AValue;
  FStyleLayoutDirty := True;   // #146
  Invalidate;
end;

procedure TTyCustomControl.SetStyleOverride(const AValue: string);
begin
  if FStyleOverride = AValue then Exit;
  FStyleOverride := AValue;
  FOvrCacheValid := False;   // force a re-parse on the next CurrentStyle
  FStyleLayoutDirty := True;   // #146
  Invalidate;
end;

function TTyCustomControl.PaintsParentFrame: Boolean;
begin
  Result := False;
end;

procedure TTyCustomControl.Invalidate;
var
  i: Integer;
  c: TControl;
begin
  {$IFDEF LCLGTK3}
  RefreshGtk3EraseColor;
  {$ENDIF}
  inherited Invalidate;
  if FFitsToStyle and AutoSize then RefitToStyle;
  CheckStyleLayout;   // #146
  { 替本控件画了一截框的子控件跟着重画。为什么挂在 Invalidate 上、而不是挂在「获得焦点」
    「悬停」这几个事件上:框会变的理由有一长串(焦点、悬停、按下、禁用、StyleClass、
    StyleOverride、换 controller),它们**全部**以一句 Invalidate 收尾,这是唯一不会漏掉
    其中某一个的地方。逐个事件去接,漏一个就是「焦点环在条那一段没出来」,而无头测试
    看不见窗口重画,漏了也是绿的。

    开销:没有子控件的控件(绝大多数)在 ControlCount 上就出去了;有子控件的每个只多一次
    类型判断和一次虚调用。条的重画本身很小(一条 12px 宽的位图)。 }
  if csDestroying in ComponentState then Exit;
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if c.Visible and (c is TTyCustomControl) and TTyCustomControl(c).PaintsParentFrame then
      c.Invalidate;
  end;
end;

{ #114: an AutoSize answer that comes from the style moves with the theme, and a theme switch
  reaches a control only as a bare Invalidate -- so re-fit here, once per theme version (a hover
  repaint finds nothing to do), guarded against AdjustSize -> SetBounds -> Invalidate. A font
  change needs none of this: LCL re-fits on it itself. }
procedure TTyCustomControl.RefitToStyle;
var
  ver: Cardinal;
begin
  if FRefittingStyle or ([csLoading, csDestroying] * ComponentState <> []) then Exit;
  ver := ActiveController.Model.ThemeVersion;
  if ver = FFitThemeVer then Exit;
  FRefittingStyle := True;
  try
    FFitThemeVer := ver;
    InvalidatePreferredSize;
    AdjustSize;
  finally
    FRefittingStyle := False;
  end;
end;

{$IFDEF LCLGTK3}
procedure TTyCustomControl.RefreshGtk3EraseColor;
var
  st: TTyStyleSet;
  c: TTyColor;
  ver: Cardinal;
begin
  { LCL-GTK3 clears nothing before a repaint. InvalidateRect drops bErase; the LM_ERASEBKGND it
    does send is gated on wcfEraseBackground, which it never sets and cannot (the field is
    private to TWinControl); TWinControl's own erase branch is unreachable because GTK3 always
    supplies a DC. The one clear still standing is TGtk3CustomControl.DoBeforeLCLPaint -- and it
    skips its fillRect whenever the control's Color is clDefault, which {$DEFINE UseCLDefault}
    makes the default for anything that never assigns one. That is every control here.

    So nothing writes the pixels under a GRAPHIC child, which paints only its glyphs and leaves
    the rest to whatever the host erased. On GTK3 nothing did, so the rectangle keeps the
    PREVIOUS theme's pixels: a label sits in a pale block after a switch to dark, and its ink,
    now light, vanishes into it. Giving the control a real Colour brings the backend's own clear
    back, and the value is the opaque background we paint anyway, so it can only agree.

    ONCE PER THEME CHANGE, and this is the part the first attempt got wrong. That version ran
    from CurrentStyle -- a getter, called on every paint -- and assigning Color invalidates, so
    each child's paint invalidated its parent and the parent's repaint invalidated it back: a
    repaint storm that starved the GTK main loop, and windows that cannot finish a frame cannot
    be dragged and popups cannot finish mapping. Keyed on the theme version, the assignment
    happens once and the re-entrant Invalidate it triggers finds nothing left to do. The flag
    is belt and braces. }
  if FInEraseRefresh then Exit;
  ver := ActiveController.Model.ThemeVersion;
  if (ver = FEraseThemeVer) and (ver <> 0) then Exit;
  FInEraseRefresh := True;
  try
    FEraseThemeVer := ver;
    st := CurrentStyle;
    c := 0;
    if (tpBackground in st.Present) and (st.Background.Kind = tfkSolid)
       and (TyAlphaOf(st.Background.Color) = 255) then
      c := st.Background.Color
    else if not TyResolveParentBg(Self, c) then
      Exit;
    if Color <> TyColorToLCL(c) then
    begin
      Color := TyColorToLCL(c);
      { a derived colour, like KeepColorThemed's: that one may replace it, and it is not
        written to a form file either }
      FThemedColor := Color;
      FThemedColorSet := True;
    end;
  finally
    FInEraseRefresh := False;
  end;
end;
{$ENDIF}

procedure TTyCustomControl.SetController(AValue: TTyCustomStyleController);
begin
  if FController = AValue then Exit;
  FController := AValue;
  UpdateController;
end;

procedure TTyCustomControl.UpdateController;
begin
  if not TyBindController(Self, FController, FStyleSource, FNativeParentPath) then Exit;
  { Two different models can have the same version. }
  FOvrCacheValid := False;
  FFitThemeVer := not FStyleSource.Model.ThemeVersion;
  FStyleLayoutDirty := True;
  {$IFDEF LCLGTK3}
  FEraseThemeVer := not FStyleSource.Model.ThemeVersion;
  {$ENDIF}
  TyUpdateChildControllers(Self);
  Invalidate;
end;

procedure TTyCustomControl.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FStyleSource) then
  begin
    if AComponent = FController then FController := nil;
    TyReleaseController(Self, FStyleSource);
    UpdateController;
  end;
end;

function TTyCustomControl.ActiveController: TTyCustomStyleController;
begin
  Result := FStyleSource;
  if Result = nil then Result := TyDefaultController
  else if csDestroying in Result.ComponentState then
    Result := TyParentController(Self)
  else if FNativeParentPath and not (csDestroying in ComponentState)
          and (TyParentController(Self) <> Result) then
  begin
    UpdateController;
    Result := FStyleSource;
  end;
end;

function TTyCustomControl.InDpiAdjust: Boolean;
begin
  Result := FDpiAdjusting;
end;

procedure TTyCustomControl.DoUpdateSizeConstraints;
begin
  // Most controls own no size floor. Overridden where one exists.
end;

procedure TTyCustomControl.UpdateSizeConstraints;
begin
  // See the TTyGraphicControl twin.
  if InDpiAdjust then Exit;
  DoUpdateSizeConstraints;
end;

procedure TTyCustomControl.AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
  const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer);
begin
  // See the TTyGraphicControl twin.
  FDpiAdjusting := True;
  try
    inherited AutoAdjustLayout(AMode, AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth);
  finally
    FDpiAdjusting := False;
  end;
  { See the TTyGraphicControl twin for why the font PPI is tested here -- it is the
    ParentFont default, and getting it wrong reintroduces the whole defect. }
  if (AMode in [lapAutoAdjustWithoutHorizontalScrolling, lapAutoAdjustForDPI])
     and (AToPPI > 0) and (Font.PixelsPerInch = AToPPI) then
    UpdateSizeConstraints;
end;

procedure TTyCustomControl.ScaleFontsPPI(const AToPPI: Integer; const AProportion: Double);
var
  sizeWasUnset: Boolean;
begin
  // See the TTyGraphicControl twin -- the whole rationale is on its declaration.
  sizeWasUnset := Font.Height = 0;
  inherited ScaleFontsPPI(AToPPI, AProportion);
  if sizeWasUnset then
    Font.Height := 0;
end;

function TTyCustomControl.CurrentStates: TTyStateSet;
begin
  Result := [];
  if not IsEnabled then
  begin
    Include(Result, tysDisabled);
    Exit;
  end;
  if FHover then Include(Result, tysHover);
  if FPressed then Include(Result, tysActive);
  if Focused then Include(Result, tysFocused);
  if Result = [] then
    Include(Result, tysNormal);
end;

function TTyCustomControl.StyleToken(const AName: string; const ADefault: string): string;
var
  model: TTyStyleModel;
begin
  model := ActiveController.Model;
  Result := '';
  if (FStyleOverride = '')
     or not TyOverrideReads(FOvrReads, FStyleOverride, model).Token(AName, Result) then
    Result := model.ResolveToken(AName);
  if Result = '' then
    Result := ADefault;
end;

function TTyCustomControl.StyleColor(const AName: string; ADefault: TTyColor): TTyColor;
var
  model: TTyStyleModel;
begin
  model := ActiveController.Model;
  if (FStyleOverride = '')
     or not TyOverrideReads(FOvrReads, FStyleOverride, model).Color(AName, Result) then
    Result := model.ResolveColorToken(AName, ADefault);
end;

function TTyCustomControl.OwnStyleToken(const AName: string; out AText: string): Boolean;
begin
  AText := '';
  Result := (FStyleOverride <> '')
    and TyOverrideReads(FOvrReads, FStyleOverride, ActiveController.Model).Token(AName, AText);
end;

function TTyCustomControl.OwnStyleColor(const AName: string; out AColor: TTyColor): Boolean;
begin
  AColor := 0;
  Result := (FStyleOverride <> '')
    and TyOverrideReads(FOvrReads, FStyleOverride, ActiveController.Model).Color(AName, AColor);
end;

function TTyCustomControl.OwnStyleMetric(const AName: string; out AValue: Integer): Boolean;
begin
  AValue := 0;
  Result := (FStyleOverride <> '')
    and TyOverrideReads(FOvrReads, FStyleOverride, ActiveController.Model).Metric(AName, AValue);
end;

function TTyCustomControl.StyleMetric(const AName: string; ADefault: Integer): Integer;
var
  model: TTyStyleModel;
  key: string;
  idx: Integer;
  found: Boolean;
begin
  if FStyleOverride = '' then
    Exit(ActiveController.Metric(AName, ADefault));
  model := ActiveController.Model;
  { what was read, for this text, under this theme version of this model }
  if (FOvrMetrics = nil) or (FOvrMetricText <> FStyleOverride)
     or (FOvrMetricModel <> model) or (FOvrMetricVer <> model.ThemeVersion) then
  begin
    if FOvrMetrics = nil then FOvrMetrics := TStringList.Create else FOvrMetrics.Clear;
    FOvrMetricText := FStyleOverride;
    FOvrMetricModel := model;
    FOvrMetricVer := model.ThemeVersion;
  end;
  key := AName + '|' + IntToStr(ADefault);
  idx := FOvrMetrics.IndexOf(key);
  if idx >= 0 then
    Exit(Integer(PtrInt(FOvrMetrics.Objects[idx])));
  Result := model.ResolveOverrideMetric(FStyleOverride, AName, ADefault, found);
  if not found then
    Result := ActiveController.Metric(AName, ADefault);
  FOvrMetrics.AddObject(key, TObject(PtrInt(Result)));
end;

function TTyCustomControl.CurrentStyle: TTyStyleSet;
begin
  Result := StyleInState(CurrentStates);
end;

function TTyCustomControl.StyleInState(const AStates: TTyStateSet;
  const AExtraClass: string): TTyStyleSet;
var
  model: TTyStyleModel;
  cls: string;
begin
  model := ActiveController.Model;
  cls := TyStyleClassFor(Self, FStyleClass);
  if AExtraClass <> '' then
    if cls = '' then cls := AExtraClass else cls := cls + ' ' + AExtraClass;
  Result := model.ResolveStyle(GetStyleTypeKey, cls, AStates);
  TyApplyControlFont(Result, Self, AStates);   // #92, #112
  // A9 layer 2: overlay the per-instance override last. Recompute only when stale —
  // the override text changed or the theme version bumped (so var(--...) re-binds).
  if FStyleOverride <> '' then
  begin
    RefreshOverride(model);
    TyMergeStyleSet(Result, FOvrCache);   // override wins per Present flag (§3.3)
  end;
  if (BorderWidth > 0) and BorderWidthIsPadding then   // #115: on top of whatever padding won
  begin
    Inc(Result.Padding.Left, BorderWidth);
    Inc(Result.Padding.Top, BorderWidth);
    Inc(Result.Padding.Right, BorderWidth);
    Inc(Result.Padding.Bottom, BorderWidth);
    Include(Result.Present, tpPadding);
  end;
end;

procedure TTyCustomControl.RefreshOverride(AModel: TTyStyleModel);
begin
  if (not FOvrCacheValid) or (FOvrCacheText <> FStyleOverride)
     or (FOvrCacheVer <> AModel.ThemeVersion) then
  begin
    FOvrCache := AModel.ResolveOverride(FStyleOverride);
    FOvrCacheText := FStyleOverride;
    FOvrCacheVer := AModel.ThemeVersion;
    FOvrCacheValid := True;
  end;
end;

function TTyCustomControl.PartStyle(const AKey, AClass: string; const AStates: TTyStateSet;
  AInk: Boolean): TTyStyleSet;
var
  model: TTyStyleModel;
begin
  model := ActiveController.Model;
  Result := model.ResolveStyle(AKey, AClass, AStates);
  if tysSelected in AStates then AInk := False;   // the highlight keeps its ink
  TyApplyControlFontInk(Result, Self, AStates, AInk);
  if FStyleOverride <> '' then
  begin
    RefreshOverride(model);
    TyMergeTextDecls(Result, FOvrCache, AInk);
  end;
end;

procedure TyApplyControlFont(var AStyle: TTyStyleSet; AFont: TFont; AParentFont: Boolean;
  const AStates: TTyStateSet);
var
  c: TColor;
begin
  if AParentFont or (AFont = nil) then Exit;
  if (AFont.Name <> '') and not SameText(AFont.Name, 'default') then
  begin
    AStyle.FontName := AFont.Name;
    Include(AStyle.Present, tpFontName);
  end;
  if AFont.Style <> [] then
  begin
    AStyle.FontWeight := TyFontWeightWithStyle(AStyle.FontWeight, AFont.Style);
    Include(AStyle.Present, tpFontWeight);
  end;
  if (AFont.Color <> clDefault) and not (tysDisabled in AStates) then
  begin
    c := ColorToRGB(AFont.Color);
    AStyle.TextColor := TyRGBA(Red(c), Green(c), Blue(c), 255);
    Include(AStyle.Present, tpTextColor);
  end;
end;

type
  TTyFontAttr = (tfaName, tfaStyle, tfaColor, tfaSize);
  TTyFontControl = class(TControl);   // ParentFont is protected

{ A font up AControl's parent chain changed (#112). A ParentFont child repaints through the
  copy of the new font LCL hands it; a control that keeps its own font (ParentFont False) is
  told nothing, yet whether its attributes count depends on that font -- one equal to the
  container's is the container's -- so it repaints, and so does everything under it, whose
  walk goes through it. }
procedure TyParentChainFontChanged(AControl: TControl);
var
  i: Integer;
begin
  if csLoading in AControl.ComponentState then Exit;
  AControl.Invalidate;
  if AControl is TWinControl then
    for i := 0 to TWinControl(AControl).ControlCount - 1 do
      TyParentChainFontChanged(TWinControl(AControl).Controls[i]);
end;

function TyFontAttrEqual(A, B: TFont; AAttr: TTyFontAttr): Boolean;
begin
  case AAttr of
    tfaName: Result := SameText(A.Name, B.Name);
    tfaStyle: Result := A.Style = B.Style;
    tfaColor: Result := A.Color = B.Color;
  else
    Result := A.Size = B.Size;
  end;
end;

{ Was this attribute of AControl's font set below the form? See TyApplyControlFont. }
function TyFontAttrSetBelowForm(AControl: TControl; AAttr: TTyFontAttr): Boolean;
var
  c: TControl;
begin
  c := AControl;
  if c.Parent = nil then Exit(not TTyFontControl(c).ParentFont);   // nothing to inherit from
  repeat
    if not TyFontAttrEqual(c.Font, c.Parent.Font, AAttr) then Exit(True);
    c := c.Parent;
  until c.Parent = nil;   // c is the top-level window: equal to its font, the value is the form's
  Result := False;
end;

procedure TyApplyControlFont(var AStyle: TTyStyleSet; AControl: TControl;
  const AStates: TTyStateSet);
begin
  TyApplyControlFontInk(AStyle, AControl, AStates, True);
end;

function TyStatesUnlessDisabled(AControl: TControl; const AStates: TTyStateSet): TTyStateSet;
begin
  if (AControl = nil) or AControl.IsEnabled then Result := AStates else Result := [tysDisabled];
end;

type
  TTyKeyPressAccess = class(TWinControl);

function TyKeyPressAsked(const AUTF8Key: TUTF8Char): Boolean;
begin
  Result := (Length(AUTF8Key) = 1) and (AUTF8Key[1] >= #32) and (AUTF8Key[1] <= #126);
end;

function TyTypeAheadTicks: QWord;
begin
  if Assigned(TyTypeAheadClock) then
    Result := TyTypeAheadClock()
  else
    Result := GetTickCount64;
end;

function TyAskKeyPress(AControl: TWinControl; var AUTF8Key: TUTF8Char): Boolean;
var
  m: TLMKey;
begin
  Result := True;
  if not TyKeyPressAsked(AUTF8Key) then Exit;
  FillChar(m, SizeOf(m), 0);
  m.Msg := CN_CHAR;
  m.CharCode := Ord(AUTF8Key[1]);
  if TTyKeyPressAccess(AControl).DoKeyPress(m) or (m.CharCode = 0) then
  begin
    AUTF8Key := '';
    Exit(False);
  end;
  AUTF8Key := Char(m.CharCode);
end;

procedure TyLendCursor(AControl: TControl; var ALoan: TTyCursorLoan; AOn: Boolean;
  AWith: TCursor);
begin
  if AOn then
  begin
    if not ALoan.Lent then
    begin
      ALoan.Saved := AControl.Cursor;
      ALoan.Lent := True;
    end;
    if AControl.Cursor <> AWith then AControl.Cursor := AWith;
  end
  else if ALoan.Lent then
  begin
    ALoan.Lent := False;
    AControl.Cursor := ALoan.Saved;
  end;
end;

function TyShownInForm(AControl: TControl): Boolean;
var
  c: TControl;
begin
  Result := False;
  c := AControl;
  { Up to the top-level parent -- the form -- whose own Visible is not asked. }
  while (c <> nil) and (c.Parent <> nil) do
  begin
    if not c.Visible then Exit;
    c := c.Parent;
  end;
  Result := True;
end;

function TyIsShortcutShift(AShift: TShiftState): Boolean;
begin
  Result := ((ssCtrl in AShift) or (ssMeta in AShift)) and not (ssAlt in AShift);
end;

function TyControlFontSize(AControl: TControl): Integer;
begin
  Result := 0;
  if (AControl <> nil) and (AControl.Font.Size > 0)
     and TyFontAttrSetBelowForm(AControl, tfaSize) then
    Result := AControl.Font.Size;
end;

procedure TyApplyControlFontInk(var AStyle: TTyStyleSet; AControl: TControl;
  const AStates: TTyStateSet; AInk: Boolean);
var
  f: TFont;
  c: TColor;
begin
  if AControl = nil then Exit;
  f := AControl.Font;
  if (f.Name <> '') and not SameText(f.Name, 'default')
     and TyFontAttrSetBelowForm(AControl, tfaName) then
  begin
    AStyle.FontName := f.Name;
    Include(AStyle.Present, tpFontName);
  end;
  if (f.Style <> []) and TyFontAttrSetBelowForm(AControl, tfaStyle) then
  begin
    AStyle.FontWeight := TyFontWeightWithStyle(AStyle.FontWeight, f.Style);
    Include(AStyle.Present, tpFontWeight);
  end;
  if AInk and (f.Color <> clDefault) and not (tysDisabled in AStates)
     and TyFontAttrSetBelowForm(AControl, tfaColor) then
  begin
    c := ColorToRGB(f.Color);
    AStyle.TextColor := TyRGBA(Red(c), Green(c), Blue(c), 255);
    Include(AStyle.Present, tpTextColor);
  end;
  if (f.Size > 0) and TyFontAttrSetBelowForm(AControl, tfaSize) then
  begin
    AStyle.FontSize := f.Size;
    Include(AStyle.Present, tpFontSize);
  end;
end;

function TyResolveFontSize(const AStyle: TTyStyleSet; AParentFont: Boolean;
  AControlFontSize: Integer; AController: TTyCustomStyleController): Integer;
var
  base: Integer;
begin
  if AStyle.FontSize > 0 then
    Exit(AStyle.FontSize);
  if (not AParentFont) and (AControlFontSize > 0) then
    Exit(AControlFontSize);
  base := 0;
  if AController <> nil then
    base := AController.Metric('--font-size-base', 0);
  if base > 0 then
    Result := base
  else if AControlFontSize > 0 then
    Result := AControlFontSize
  else
    Result := 9;
end;

var
  GFieldMeasure: TBGRABitmap = nil;   // TyFieldPreferredHeight's 1x1 measuring surface

function TyFieldPreferredHeight(const AStyle: TTyStyleSet; AFontSize, APPI: Integer): Integer;
begin
  if APPI <= 0 then APPI := 96;
  if GFieldMeasure = nil then GFieldMeasure := TBGRABitmap.Create(1, 1);
  TyConfigureTextFont(GFieldMeasure, AStyle.FontName, AFontSize, AStyle.FontWeight, APPI);
  Result := GFieldMeasure.TextSize('0').cy
    + MulDiv(AStyle.Padding.Top + AStyle.Padding.Bottom, APPI, 96)
    + 2 * MulDiv(AStyle.BorderWidth, APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomControl.ResolveFontSize(const AStyle: TTyStyleSet): Integer;
begin
  Result := TyResolveFontSize(AStyle, ParentFont, Font.Size, ActiveController);
end;

procedure TTyCustomControl.DrawFrame(APainter: TTyPainter; const ARect: TRect; const AStyle: TTyStyleSet);
begin
  { 与拆开之前一步不差:父背景 -> opacity -> 阴影+底色 -> 边框 -> 角外缺口 -> 焦点环。
    拆成三段是为了让贴边的内嵌滚动条能把**同一份**框画在自己那块矩形上(见声明处)。 }
  { #394: and the graphic controls under it, where they can be seen. }
  TyFillFrameGround(Self, APainter, ARect, AStyle, False);
  TyApplyStyleOpacity(Self, APainter, AStyle);
  TyDrawFrameUnderlay(APainter, ARect, AStyle);
  TyDrawFrameChrome(Self, APainter, ARect, AStyle);
end;

function TTyCustomControl.DrawFrameUnderContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet): TBGRABitmap;
var
  corners: TTyCorners;
  eff: TTyStyleSet;
begin
  { #394: the content covers all of it but the corners, so the graphic controls under it are
    painted only there. }
  TyFillFrameGround(Self, APainter, ARect, AStyle, True);
  TyApplyStyleOpacity(Self, APainter, AStyle);
  if (tpShadow in AStyle.Present) and (TyAlphaOf(AStyle.ShadowColor) > 0) then
    APainter.DropShadow(ARect, AStyle.BorderRadius, AStyle.ShadowColor, AStyle.ShadowBlur, AStyle.ShadowOffset);
  corners := TyEffectiveCorners(AStyle);
  eff := AStyle;
  TyApplyRenderStyle(eff, corners);
  Result := APainter.KeepCornerGround(ARect, corners);
  { Square, and no border yet. The arc is cut once, when the ground goes back over the corners, so
    the edge is the one a rounded fill has; and the border is stroked once, on top. Twice would
    darken its antialiased pixels, where nothing covers them in between. }
  if tpBackground in eff.Present then
    APainter.FillBackground(ARect, eff.Background, 0);
end;

procedure TTyCustomControl.DrawFrameOverContent(APainter: TTyPainter; const ARect: TRect;
  const AStyle: TTyStyleSet; AGround: TBGRABitmap);
var
  corners: TTyCorners;
  eff: TTyStyleSet;
begin
  corners := TyEffectiveCorners(AStyle);
  eff := AStyle;
  TyApplyRenderStyle(eff, corners);
  try
    APainter.LayCornerGround(ARect, corners, AGround, TyBorderVisible(eff));
  finally
    AGround.Free;
  end;
  TyDrawFrameChrome(Self, APainter, ARect, AStyle);
end;

procedure TTyCustomControl.DrawSortMark(APainter: TTyPainter; const AZone: TRect; AAscending: Boolean;
  AInk: TTyColor; AHint: Boolean);
var
  kind: string;
  ink: TTyColor;
  sz, cx, cy, half: Integer;
  ctrl: TTyCustomStyleController;
  px: TBGRAPixel;
begin
  kind := LowerCase(Trim(StyleToken('--sort-glyph', 'chevron')));
  if kind = 'none' then Exit;
  if AHint then
  begin
    px := TyColorToBGRA(AInk);
    ink := StyleColor('--sort-glyph-unsorted-color', TyRGBA(px.red, px.green, px.blue, 110));
  end
  else
    ink := StyleColor('--sort-glyph-color', AInk);
  ctrl := ActiveController;
  if (kind = 'arrow') or (kind = 'triangle') then
  begin
    sz := APainter.Scale(StyleMetric('--sort-glyph-size', 10));
    half := sz div 2;
    cx := (AZone.Left + AZone.Right) div 2;
    cy := (AZone.Top + AZone.Bottom) div 2;
    if kind = 'arrow' then
    begin
      if AAscending then
        TyDrawGlyph(APainter, ctrl, Rect(cx - half, cy - half, cx - half + sz, cy - half + sz), tgArrowUp, ink, 1, 1)
      else
        TyDrawGlyph(APainter, ctrl, Rect(cx - half, cy - half, cx - half + sz, cy - half + sz), tgArrowDown, ink, 1, 1);
    end
    else if AAscending then
      TyDrawGlyph(APainter, ctrl, Rect(cx - half, cy - half, cx - half + sz, cy - half + sz), tgTriangleUp, ink, 1, 1)
    else
      TyDrawGlyph(APainter, ctrl, Rect(cx - half, cy - half, cx - half + sz, cy - half + sz), tgTriangleDown, ink, 1, 1);
    Exit;
  end;
  ink := TyChevronInk(ctrl, ink);
  if AAscending then
  begin
    if not TyTryDrawGlyphOverride(APainter, ctrl, AZone, TyGlyphKindToken(tgChevronUp), ink) then
      APainter.DrawChevron(AZone, tgChevronUp, ink,
        StyleMetric('--sort-glyph-size', ctrl.Metric('--glyph-chevron-size', TyDropChevronSize)));
  end
  else if not TyTryDrawGlyphOverride(APainter, ctrl, AZone, TyGlyphKindToken(tgChevronDown), ink) then
    APainter.DrawChevron(AZone, tgChevronDown, ink,
      StyleMetric('--sort-glyph-size', ctrl.Metric('--glyph-chevron-size', TyDropChevronSize)));
end;

function TTyCustomControl.FillSharpBackdrop(APainter: TTyPainter; const ARect: TRect): Boolean;
var
  host: ITyGlassHost;
  off: TPoint;
begin
  Result := TyResolveGlassHost(Self, host, off);
  if Result then
    // ARect is control-local; shift the backdrop sample by the sub-rect's origin.
    APainter.FillImageSlice(ARect, host.GlassSharpBackdrop,
      Point(off.X + ARect.Left, off.Y + ARect.Top));
end;

function TTyCustomControl.FillSharpBackdropAt(APainter: TTyPainter; const ARect: TRect;
  const AOrigin: TPoint): Boolean;
var
  host: ITyGlassHost;
  off: TPoint;
begin
  Result := TyResolveGlassHost(Self, host, off);
  if Result then
    APainter.FillImageSlice(Rect(ARect.Left + AOrigin.X, ARect.Top + AOrigin.Y,
      ARect.Right + AOrigin.X, ARect.Bottom + AOrigin.Y), host.GlassSharpBackdrop,
      Point(off.X + ARect.Left, off.Y + ARect.Top));
end;

procedure TTyCustomControl.PointerStateChanged;
begin
  Invalidate;
end;

procedure TTyCustomControl.MouseEnter;
begin
  inherited MouseEnter;
  FHover := True;
  PointerStateChanged;
end;

procedure TTyCustomControl.MouseLeave;
begin
  inherited MouseLeave;
  FHover := False;
  PointerStateChanged;
end;

procedure TTyCustomControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FPressed := True;
    PointerStateChanged;
    { LCL does NOT auto-focus a custom-drawn TCustomControl on click -- only native
      widgets do -- so without this a click never moves focus (it lingers on whatever
      had it, e.g. the Edit you clicked away from). Focus a click on a focusable control
      so a plain click behaves like Tab. Gated on TabStop (the "participates in focus"
      signal, so panels/labels/non-activating popups with TabStop=False never steal it)
      and guarded for the headless test runner (CanFocus is False there anyway). }
    if TabStop and CanFocus and not Focused then
      try SetFocus except end;
  end;
end;

procedure TTyCustomControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FPressed := False;
    PointerStateChanged;
  end;
end;

procedure TTyCustomControl.DoEnter;
begin
  inherited DoEnter;
  PointerStateChanged;
end;

procedure TTyCustomControl.DoExit;
begin
  inherited DoExit;
  PointerStateChanged;
end;

procedure TTyCustomControl.AdjustClientRect(var ARect: TRect);
var
  d: Integer;
begin
  inherited AdjustClientRect(ARect);
  if BorderWidth <= 0 then Exit;
  d := BorderInsetPx;
  InflateRect(ARect, -d, -d);
  if ARect.Right < ARect.Left then ARect.Right := ARect.Left;
  if ARect.Bottom < ARect.Top then ARect.Bottom := ARect.Top;
end;

function TTyCustomControl.BorderWidthIsPadding: Boolean;
begin
  Result := not (csAcceptsControls in ControlStyle);
end;

function TTyCustomControl.BorderInsetPx: Integer;
var
  ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(BorderWidth, ppi, 96);
end;

{ ---- The chrome overlay (ITyChromeHost) ---- }

type
  TTyChromeBands = array[0..3] of TRect;

{ Whether AControl asks to stay on top of its ancestors' chrome: --over-parent-chrome in its
  StyleOverride (or its theme), any value but 0 / false / none. }
function TyOverParentChrome(AControl: TControl): Boolean;
var
  tok: string;
begin
  if AControl is TTyCustomControl then
    tok := TTyCustomControl(AControl).StyleToken('--over-parent-chrome', '')
  else if AControl is TTyGraphicControl then
    tok := TTyGraphicControl(AControl).StyleToken('--over-parent-chrome', '')
  else
    Exit(False);
  Result := (tok <> '') and (tok <> '0') and not SameText(tok, 'false')
    and not SameText(tok, 'none');
end;

{ The parts of AArea that reach into the chrome of a host whose (0,0) is at AHostOrigin, in
  AArea's coordinates: AArea clipped to the host, less the host's chrome-free rect, as up to
  four bands (top, bottom, then the two sides between them). }
function TyChromeBands(const AArea: TRect; const AHostOrigin: TPoint; AHostW, AHostH: Integer;
  AFree: TRect; out ABands: TTyChromeBands): Integer;
var
  r: TRect;
  mt, mb: Integer;

  procedure Add(ALeft, ATop, ARight, ABottom: Integer);
  begin
    if (ARight > ALeft) and (ABottom > ATop) then
    begin
      ABands[Result] := Rect(ALeft, ATop, ARight, ABottom);
      Inc(Result);
    end;
  end;

begin
  Result := 0;
  if not IntersectRect(r, AArea, Rect(AHostOrigin.X, AHostOrigin.Y,
    AHostOrigin.X + AHostW, AHostOrigin.Y + AHostH)) then Exit;
  OffsetRect(AFree, AHostOrigin.X, AHostOrigin.Y);
  if AFree.Right < AFree.Left then AFree.Right := AFree.Left;
  if AFree.Bottom < AFree.Top then AFree.Bottom := AFree.Top;
  if (r.Left >= AFree.Left) and (r.Top >= AFree.Top) and (r.Right <= AFree.Right)
     and (r.Bottom <= AFree.Bottom) then Exit;   // wholly in the clear
  if r.Bottom < AFree.Top then mb := r.Bottom else mb := AFree.Top;
  Add(r.Left, r.Top, r.Right, mb);
  if r.Top > AFree.Bottom then mt := r.Top else mt := AFree.Bottom;
  Add(r.Left, mt, r.Right, r.Bottom);
  if r.Top > AFree.Top then mt := r.Top else mt := AFree.Top;
  if r.Bottom < AFree.Bottom then mb := r.Bottom else mb := AFree.Bottom;
  if mt < mb then
  begin
    if r.Right < AFree.Left then Add(r.Left, mt, r.Right, mb)
    else Add(r.Left, mt, AFree.Left, mb);
    if r.Left > AFree.Right then Add(r.Left, mt, r.Right, mb)
    else Add(AFree.Right, mt, r.Right, mb);
  end;
end;

{ AHost's ChromeFreeRect as it was when it last painted, or asked afresh of a host that has
  not painted yet. An answer gone stale is put right: when the host paints next and finds its
  chrome changed, it repaints the children on it. }
function TyChromeFreeOf(const AHost: ITyChromeHost; AHostCtl: TControl): TRect;
var
  cached: TTyCustomControl;
begin
  if (AHostCtl is TTyCustomControl) and TTyCustomControl(AHostCtl).FChromeKnown then
  begin
    cached := TTyCustomControl(AHostCtl);
    // A host without chrome remains clear when its bounds grow before its next paint.
    if EqualRect(cached.FChromeFree, Rect(0, 0, cached.FChromeSize.cx, cached.FChromeSize.cy)) then
      Exit(Rect(0, 0, AHostCtl.Width, AHostCtl.Height));
    Exit(cached.FChromeFree);
  end;
  Result := AHost.ChromeFreeRect;
end;

{ Whether the area (in AHostCtl's client coordinates) reaches into a chrome whose free rect is
  AFree. }
function TyReachesChromeOf(const AArea, AFree: TRect; const AHostSize: TSize): Boolean;
var
  bands: TTyChromeBands;
begin
  Result := TyChromeBands(AArea, Point(0, 0), AHostSize.cx, AHostSize.cy, AFree, bands) > 0;
end;

{ Whether the area (in AHostCtl's client coordinates) reaches into AHost's chrome. }
function TyReachesChrome(const AHost: ITyChromeHost; AHostCtl: TControl;
  const AArea: TRect): Boolean;
begin
  Result := TyReachesChromeOf(AArea, TyChromeFreeOf(AHost, AHostCtl),
    Types.Size(AHostCtl.Width, AHostCtl.Height));
end;

{ Whether any ancestor of AControl is a chrome host -- the cheap first question. }
function TyHasChromeAncestor(AControl: TControl): Boolean;
var
  p: TWinControl;
begin
  p := AControl.Parent;
  while p <> nil do
  begin
    if Supports(p, ITyChromeHost) then Exit(True);
    p := p.Parent;
  end;
  Result := False;
end;

{ A strip that paints its parent's frame over itself already -- an embedded scroll bar
  (PaintsParentFrame) -- is left to it by that parent; hosts further out still draw over it. }
function TyPaintsOwnHostFrame(AControl: TControl): Boolean;
begin
  Result := (AControl is TTyCustomControl) and TTyCustomControl(AControl).PaintsParentFrame;
end;

{ Whether ARect -- AControl's bounds, now or before a move, in its parent's coordinates --
  reaches into an ancestor's chrome. }
function TyReachesAncestorChrome(AControl: TControl; ARect: TRect): Boolean;
var
  p: TWinControl;
  host: ITyChromeHost;
  first: Boolean;
begin
  p := AControl.Parent;
  first := True;
  while p <> nil do
  begin
    if Supports(p, ITyChromeHost, host) and not (first and TyPaintsOwnHostFrame(AControl))
       and TyReachesChrome(host, p, ARect) then
      Exit(True);
    first := False;
    OffsetRect(ARect, p.Left, p.Top);
    p := p.Parent;
  end;
  Result := False;
end;

{ A windowed control and every windowed control in it repaint: their pixels carry the chrome
  laid over them, and each window repaints only its own. }
{$IFDEF LCLWin32}
function TyChromeInvalidationPending(AControl: TWinControl): Boolean;
var
  ctrl: TTyCustomControl;
  wnd: HWND;
begin
  Result := False;
  if (ChromeLayoutDepth = 0) or not (AControl is TTyCustomControl) or
     not AControl.HandleAllocated then Exit;
  ctrl := TTyCustomControl(AControl);
  wnd := ctrl.Handle;
  Result := (ctrl.FChromeInvalidationGeneration = ChromeLayoutGeneration) and
    (ctrl.FChromeInvalidatedWindow = wnd);
  ctrl.FChromeInvalidationGeneration := ChromeLayoutGeneration;
  ctrl.FChromeInvalidatedWindow := wnd;
end;
{$ENDIF}

procedure TyInvalidateTree(AControl: TWinControl);
var
  i: Integer;
begin
  {$IFDEF LCLWin32}
  if not TyChromeInvalidationPending(AControl) then
  {$ENDIF}
    AControl.Invalidate;
  // A child may have been added after its parent was first invalidated.
  for i := 0 to AControl.ControlCount - 1 do
    if AControl.Controls[i] is TWinControl then
      TyInvalidateTree(TWinControl(AControl.Controls[i]));
end;

{$IFDEF MSWINDOWS}
{ ABlend is a BLENDFUNCTION packed into its four bytes: AC_SRC_OVER, no flags, a constant
  alpha of 255 and AC_SRC_ALPHA -- $01FF0000. }
function TyAlphaBlend(ADest: HDC; AX, AY, AW, AH: Integer; ASrc: HDC; ASrcX, ASrcY, ASrcW,
  ASrcH: Integer; ABlend: LongWord): LongBool; stdcall; external 'msimg32.dll' name 'AlphaBlend';

const
  TY_BLEND_PREMULTIPLIED = $01FF0000;

{ A kept chrome layer made ready for AlphaBlend, in place: premultiplied the way LCL
  premultiplies a band it is handed (a clear pixel to black, x * a div 255), so the layer
  lands exactly as a band drawn afresh would. A TBGRABitmap on Windows is a DIB section
  already: GDI reads these very pixels, and nothing is copied. }
procedure TyPremultiplyForGdi(ABmp: TBGRABitmap);
var
  p: PBGRAPixel;
  i, a, c: Integer;
begin
  p := ABmp.Data;
  for i := 0 to ABmp.NbPixels - 1 do
  begin
    a := p^.alpha;
    if a = 0 then
    begin
      p^.red := 0;
      p^.green := 0;
      p^.blue := 0;
    end
    else if a < 255 then
    begin
      c := p^.red;   // through an Integer: a Byte field cast wider reads past it
      p^.red := c * a div 255;
      c := p^.green;
      p^.green := c * a div 255;
      c := p^.blue;
      p^.blue := c * a div 255;
    end;
    Inc(p);
  end;
  ABmp.InvalidateBitmap;
end;
{$ENDIF}

{ TyChromeKeepLayers: AHostCtl's chrome layer at AScale device px per layout px, drawn once and
  kept until what it shows changes (ChromeSignature) or the PPI or the scale does. The whole
  host, transparent where there is no chrome: a band copies its part. Built only for a host
  that has a child on its chrome, so a host without one holds nothing.
  A layer is only ever drawn from the chrome as it is now, and kept under that signature.
  The cheap way in is the signature the host took when it last painted: a layer kept for it
  is what the host is showing. Anything else -- the host changed and has not painted since --
  asks the host afresh. }
function TyChromeCacheFor(AHostCtl: TTyCustomControl; const AHost: ITyChromeHost;
  APPI, AScale: Integer): TBGRABitmap;
var
  key, suffix: string;
  P: TTyPainter;
  sc: TTyCanvasScale;
  op: Single;
begin
  suffix := '|' + IntToStr(APPI) + '|' + IntToStr(AScale);
  if (AHostCtl.FChromeCache <> nil) and AHostCtl.FChromeKnown
     and (AHostCtl.FChromeCacheKey = AHostCtl.FChromeSig + suffix) then
    Exit(AHostCtl.FChromeCache);
  key := AHost.ChromeSignature + suffix;
  if (AHostCtl.FChromeCache <> nil) and (AHostCtl.FChromeCacheKey = key) then
    Exit(AHostCtl.FChromeCache);
  FreeAndNil(AHostCtl.FChromeCache);
  Result := TBGRABitmap.Create(AHostCtl.Width * AScale, AHostCtl.Height * AScale,
    BGRAPixelTransparent);
  sc.Scale := AScale;
  sc.DeviceUnits := False;
  op := 1.0;
  P := TTyPainter.Create;
  try
    P.BeginPaintOnScaled(nil, Rect(0, 0, AHostCtl.Width, AHostCtl.Height), APPI, Result, sc);
    AHost.PaintChromeLayer(P, Point(0, 0));
    op := P.Opacity;   // a painter with no canvas leaves its opacity to the caller
    P.EndPaint;
  finally
    P.Free;
  end;
  if op < 1.0 then
    Result.ApplyGlobalOpacity(Round(op * 255));
  {$IFDEF MSWINDOWS}
  if AScale = 1 then
    TyPremultiplyForGdi(Result);   // it goes straight onto the window: see TyPaintHostChrome
  {$ENDIF}
  AHostCtl.FChromeCache := Result;
  AHostCtl.FChromeCacheKey := key;
end;

{ AHost's chrome painted over AArea (in ACanvas's coordinates; the host's (0,0) is at
  AHostOrigin there): one transparent layer per band that reaches into the chrome, composited
  over what ACanvas already holds. Bands, not the whole area: a large child that touches the
  frame along one edge pays for that edge only.
  On Windows a kept layer skips the band's own layer altogether: the layer is premultiplied
  once, when it is built, and each band is one AlphaBlend from it straight onto ACanvas --
  no band bitmap, no copy into one, and no premultiplied copy of it made by LCL on the way. }
procedure TyPaintHostChrome(const AHost: ITyChromeHost; AHostCtl: TControl; ACanvas: TCanvas;
  APPI: Integer; const AHostOrigin: TPoint; const AArea: TRect);
var
  bands: TTyChromeBands;
  i, n, s: Integer;
  P: TTyPainter;
  cache: TBGRABitmap;
begin
  n := TyChromeBands(AArea, AHostOrigin, AHostCtl.Width, AHostCtl.Height,
    TyChromeFreeOf(AHost, AHostCtl), bands);
  if n = 0 then Exit;
  for i := 0 to n - 1 do
  begin
    {$IFDEF MSWINDOWS}
    if TyChromeKeepLayers and (AHostCtl is TTyCustomControl)
       and (TyCanvasDeviceScale(ACanvas).Scale <= 1) then
    begin
      cache := TyChromeCacheFor(TTyCustomControl(AHostCtl), AHost, APPI, 1);
      { straight onto the handle, so the canvas is told, as its own drawing would tell it: a
        bitmap behind it otherwise keeps what it held before }
      ACanvas.Changing;
      TyAlphaBlend(ACanvas.Handle, bands[i].Left, bands[i].Top,
        bands[i].Right - bands[i].Left, bands[i].Bottom - bands[i].Top,
        cache.Bitmap.Canvas.Handle, bands[i].Left - AHostOrigin.X, bands[i].Top - AHostOrigin.Y,
        bands[i].Right - bands[i].Left, bands[i].Bottom - bands[i].Top, TY_BLEND_PREMULTIPLIED);
      ACanvas.Changed;
      Continue;
    end;
    {$ENDIF}
    P := TTyPainter.Create;
    try
      P.BeginPaint(ACanvas, bands[i], APPI);
      if TyChromeKeepLayers and (AHostCtl is TTyCustomControl) then
      begin
        s := P.DeviceScale;
        if s < 1 then s := 1;
        cache := TyChromeCacheFor(TTyCustomControl(AHostCtl), AHost, APPI, s);
        P.Bitmap.PutImage((AHostOrigin.X - bands[i].Left) * s,
          (AHostOrigin.Y - bands[i].Top) * s, cache, dmSet);
      end
      else
        AHost.PaintChromeLayer(P, Point(AHostOrigin.X - bands[i].Left,
          AHostOrigin.Y - bands[i].Top));
      P.EndPaint;
    finally
      P.Free;
    end;
  end;
end;

procedure TyPaintAncestorChrome(AControl: TControl; ACanvas: TCanvas; APPI: Integer);
var
  c: TControl;
  p: TWinControl;
  ox, oy, optOut: Integer;
  host: ITyChromeHost;
  area: TRect;
  bands: TTyChromeBands;
begin
  if not TyChromeOverlayEnabled or (AControl = nil) or not TyHasChromeAncestor(AControl) then
    Exit;
  area := Rect(0, 0, AControl.Width, AControl.Height);
  { The opt-out token is read only once some chrome reaches the control: most controls in a
    host sit clear of it, and reading a token is not free. }
  optOut := -1;
  { Inner hosts first, so an outer frame that passes over an inner one stays on top of it. }
  ox := 0;
  oy := 0;
  c := AControl;
  p := AControl.Parent;
  while p <> nil do
  begin
    Inc(ox, c.Left);
    Inc(oy, c.Top);
    if Supports(p, ITyChromeHost, host)
       and not ((c = AControl) and TyPaintsOwnHostFrame(AControl))
       and (TyChromeBands(area, Point(-ox, -oy), p.Width, p.Height,
         TyChromeFreeOf(host, p), bands) > 0) then
    begin
      if optOut < 0 then
        optOut := Ord(TyOverParentChrome(AControl));
      if optOut = 1 then Exit;
      TyPaintHostChrome(host, p, ACanvas, APPI, Point(-ox, -oy), area);
    end;
    c := p;
    p := p.Parent;
  end;
end;

procedure TyPaintChromeOverGraphicChildren(AHost: TWinControl; ACanvas: TCanvas; APPI: Integer);
var
  host: ITyChromeHost;
  i: Integer;
  c: TControl;
begin
  if not TyChromeOverlayEnabled or not Supports(AHost, ITyChromeHost, host) then Exit;
  for i := 0 to AHost.ControlCount - 1 do
  begin
    c := AHost.Controls[i];
    if (c is TGraphicControl) and (c.Visible or (csDesigning in c.ComponentState))
       and TyReachesChrome(host, AHost, c.BoundsRect) and not TyOverParentChrome(c) then
      TyPaintHostChrome(host, AHost, ACanvas, APPI, Point(0, 0), c.BoundsRect);
  end;
end;

procedure TTyCustomControl.LMCancelMode(var Message: TLMessage);
var
  c: TControl;
begin
  c := GetCaptureControl;
  if (c <> nil) and ((c = Self) or IsParentOf(c)) then inherited;
end;

procedure TTyCustomControl.WndProc(var TheMessage: TLMessage);
var
  i: Integer;
  dc: HDC;
  host: ITyChromeHost;
  isHost, dcChanged: Boolean;
begin
  inherited WndProc(TheMessage);
  if (TheMessage.Msg = CM_CONTROLCHANGE) or (TheMessage.Msg = CM_CONTROLLISTCHANGE) then
    TyControllerHostMessage(TheMessage);
  if (TheMessage.Msg = CM_PARENTFONTCHANGED) and not ParentFont then
    TyParentChainFontChanged(Self);   // #112
  { The parent's colour changed, or this control was put on a parent: what is behind it may
    be another colour now. After LCL's own handling, which copies the parent's colour into a
    ParentColor control. }
  if TheMessage.Msg = CM_PARENTCOLORCHANGED then
    KeepColorThemed;
  { Color := clDefault hands back a colour the application had set. }
  if (TheMessage.Msg = CM_COLORCHANGED) and (Color = clDefault) then
    KeepColorThemed;
  { #118: a control looks disabled when it OR a parent is (IsEnabled), and LCL repaints only
    the control whose Enabled changed -- so its windowed children are told too. Its graphic
    children repaint with it. }
  if TheMessage.Msg = CM_ENABLEDCHANGED then
    for i := 0 to ControlCount - 1 do
      if Controls[i] is TWinControl then
        TWinControl(Controls[i]).Perform(CM_ENABLEDCHANGED, 0, 0);
  { After the paint message the control AND its graphic children are on the DC, and on a
    double-buffered control the DC is still the back buffer: the overlay lands before the
    blit, so it never flashes. Nothing below runs for a control that is neither a host nor
    inside one. }
  if (TheMessage.Msg <> LM_PAINT) or not TyChromeOverlayEnabled then Exit;
  dc := HDC(TheMessage.WParam);
  if dc = 0 then Exit;
  isHost := Supports(Self, ITyChromeHost, host);
  { a host takes its chrome as it is now first, once for this paint: the bands over its
    graphic children below read it, and so do those over its windowed children when they
    paint next }
  if isHost then
    CheckChromeChanged;
  if isHost or TyHasChromeAncestor(Self) then
  begin
    Canvas.Lock;
    try
      dcChanged := (not Canvas.HandleAllocated) or (Canvas.Handle <> dc);
      if dcChanged then Canvas.Handle := dc;
      try
        if isHost then
          TyPaintChromeOverGraphicChildren(Self, Canvas, Font.PixelsPerInch);
        TyPaintAncestorChrome(Self, Canvas, Font.PixelsPerInch);
      finally
        if dcChanged then Canvas.Handle := 0;
      end;
    finally
      Canvas.Unlock;
    end;
  end;
end;

procedure TTyCustomControl.DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer);
var
  old: TRect;
begin
  old := BoundsRect;
  inherited DoSetBounds(ALeft, ATop, AWidth, AHeight);
  if TyChromeOverlayEnabled and (Parent <> nil) and not EqualRect(old, BoundsRect)
     and not (csDestroying in ComponentState)
     and (TyReachesAncestorChrome(Self, old) or TyReachesAncestorChrome(Self, BoundsRect))
     and not TyOverParentChrome(Self) then
    TyInvalidateTree(Self);
end;

procedure TTyCustomControl.CheckChromeChanged;
var
  host: ITyChromeHost;
  sig: string;
  oldFree: TRect;
  oldSize: TSize;
  wasKnown, any: Boolean;
  i: Integer;
  c: TControl;

  { on the chrome as it is now, or as it was: a frame that moved off a child left its old
    stroke on the child's pixels }
  function OnChrome(AChild: TControl): Boolean;
  begin
    Result := not TyPaintsOwnHostFrame(AChild)
      and (TyReachesChromeOf(AChild.BoundsRect, FChromeFree, FChromeSize)
        or (wasKnown and TyReachesChromeOf(AChild.BoundsRect, oldFree, oldSize)));
  end;

begin
  if not Supports(Self, ITyChromeHost, host) then Exit;
  oldFree := FChromeFree;
  oldSize := FChromeSize;
  wasKnown := FChromeKnown;
  FChromeFree := host.ChromeFreeRect;
  FChromeSize := Types.Size(Width, Height);
  FChromeKnown := True;
  { Nothing on the chrome: nothing to repaint and no signature to take -- the commonest case
    once every panel is a host. The empty signature left behind matches no kept layer, so a
    child that comes onto the chrome before the next paint asks the host afresh, and the next
    paint repaints it. }
  any := False;
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if (c.Visible or (csDesigning in c.ComponentState)) and OnChrome(c) then
    begin
      any := True;
      Break;
    end;
  end;
  if not any then
  begin
    FChromeSig := '';
    Exit;
  end;
  sig := host.ChromeSignature;
  if sig = FChromeSig then Exit;
  FChromeSig := sig;
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if (c is TWinControl) and OnChrome(c) and not TyOverParentChrome(c) then
      TyInvalidateTree(TWinControl(c));
  end;
end;

procedure TTyCustomControl.PaintWindow(DC: HDC);
var
  dcChanged: Boolean;
begin
  {$IFDEF LCLWin32}
  // A synchronous paint during layout can consume this window's pending damage.
  if ChromeLayoutDepth > 0 then FChromeInvalidatedWindow := 0;
  {$ENDIF}
  { The windowed twin of TTyGraphicControl.WMPaint -- the same reasoning, one level higher.
    TWinControl.PaintHandler reaches a windowed control's own surface through PaintWindow
    and nowhere else, so this is where Paint has provably returned and every painter in it
    has composited. Firing from inside Paint would put the handler's ink UNDER the very
    composite it is meant to sit on; on a cached container it would also be baked into the
    cache and then repeated, frozen, on every child-damage blit.

    TCustomControl.PaintWindow puts the DC on the canvas for Paint and takes it off again,
    so the handler needs it back. Mirror the LCL's own condition rather than assuming: it
    only restores the handle it actually replaced, and a caller that had already parked this
    DC on the canvas must keep it. Nothing here runs without a handler -- an unassigned
    OnPaint costs one pointer test per paint and not a single DC call. }
  inherited PaintWindow(DC);
  if (DC = 0) or not Assigned(OnPaint) then Exit;
  dcChanged := (not Canvas.HandleAllocated) or (Canvas.Handle <> DC);
  if dcChanged then Canvas.Handle := DC;
  try
    OnPaint(Self);
  finally
    if dcChanged then Canvas.Handle := 0;
  end;
end;

finalization
  FreeAndNil(GFieldMeasure);
end.
