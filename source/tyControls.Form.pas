unit tyControls.Form;

{$mode objfpc}{$H+}
{$IFDEF LCLCOCOA}
{$modeswitch objectivec1}
{$ENDIF}

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, Forms, Dialogs, ExtCtrls, LCLType, LMessages,
  Menus,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Base, tyControls.Painter, tyControls.Controller,
  tyControls.Menu, tyControls.WindowEffects, tyControls.PlatformWS,
  tyControls.FormSurface, tyControls.StrConsts;

type
  { Re-export the content-host class. A form written for 3.x declares a published
    `Surface: TTyFormSurface;` field, and a published field's class type must be DIRECTLY visible —
    not merely reachable through this unit's own `uses`. Re-exporting it here means such a form unit
    only needs `tyControls.Form`. The class is deprecated (#302), and an alias does not carry the
    hint of what it names: the alias says the same thing itself, so that a unit naming
    TTyFormSurface through this unit gets the same warning. Declaring the alias names the class,
    hence the warning switched off around it. }
  TTyCustomFormSurface = tyControls.FormSurface.TTyCustomFormSurface;
  {$PUSH}{$WARN SYMBOL_DEPRECATED OFF}
  TTyFormSurface = tyControls.FormSurface.TTyFormSurface deprecated 'TTyFormSurface is no longer needed and will be removed in TyControls 5.0. Move its controls onto the form: "Move controls out of the Surface" on the form''s context menu at design time, or scripts/remove-form-surface.py.';
  {$POP}

  TTyBorderHit = (bhNone, bhLeft, bhTop, bhRight, bhBottom,
                  bhTopLeft, bhTopRight, bhBottomLeft, bhBottomRight);

  TTyCaptionButtonKind = (cbkClose, cbkMin, cbkMax, cbkRestore);

  TTyCaptionButtonFlag  = (cbfMinimize, cbfMaximize, cbfClose);
  TTyCaptionButtonFlags = set of TTyCaptionButtonFlag;

  { Where the caption cluster sits inside a title bar, in the bar's own client px, and what is
    left over for everything else.

    ONE record because the bar used to hold TWO independent claims about which side the buttons
    are on: LayoutButtons packed them from `ClientWidth - margin` leftwards, while RightInset
    restated the same cluster as a width that AdjustClientRect and CaptionSpan then subtracted
    from the RIGHT. Mirroring either claim alone lays the caption and every host child straight
    over the buttons at one end and leaves a hole at the other -- the "drawn on the right,
    answers on the left" shape this library has shipped repeatedly. Both now come out of
    TyCaptionLayoutFor, so mirroring is one reflection applied to all of them at once.

    The buttons need no separate hit test: they are windowed children, so LCL routes a press,
    a hover and a pressed state by the very bounds LayoutButtons wrote from Min/Max/CloseBtn. }
  TTyCaptionLayout = record
    MinBtn, MaxBtn, CloseBtn: TRect;   // per-button box; empty (zero width) when that one is hidden
    Band: TRect;                       // the whole strip the cluster reserves, both margins included
    Content: TRect;                    // what is left for the caption and the host's own children
    { #9. The icon at the reading start, when the bar shows one; empty otherwise. In the same
      record for the same reason as everything above: the icon, the caption and the host's
      children must give way to each other from ONE answer, mirrored in ONE step. }
    Icon: TRect;
    { Where the SYSTEM's own caption buttons go (the macOS traffic lights), at the reading
      start; empty when the platform draws none or the bar does not use them. In this record for
      the same reason as everything above: the slot, the caption and the host's children must
      give way to each other from ONE answer, mirrored in ONE step. }
    SystemButtons: TRect;
  end;

  { #9. What the title bar's default window menu shows, from what the window offers. See
    TyWindowMenuStateFor. }
  TTyWindowMenuState = record
    RestoreVisible, RestoreEnabled: Boolean;
    MinimizeVisible, MinimizeEnabled: Boolean;
    MaximizeVisible, MaximizeEnabled: Boolean;
    CloseVisible: Boolean;
  end;

const
  { #9. The optional title-bar icon: its edge and its distance to the caption, LOGICAL px. }
  TyTitleBarIconSizeVar = '--titlebar-icon-size';
  TyTitleBarIconSizeDef = 16;
  TyTitleBarIconGapVar  = '--titlebar-icon-gap';
  TyTitleBarIconGapDef  = 6;
  { #9. Where each item sits in TTyCustomTitleBar.DefaultWindowMenu.Items. }
  TyWindowMenuRestoreIndex   = 0;
  TyWindowMenuMinimizeIndex  = 1;
  TyWindowMenuMaximizeIndex  = 2;
  TyWindowMenuSeparatorIndex = 3;
  TyWindowMenuCloseIndex     = 4;
  { Posted to a TTyForm's window when what its frame model depends on changes under it (DWM
    composition switched on / off, Vista / 7): the form chooses its model again (#313). Far above
    the LCL's own CM_ numbers. }
  CM_TYNCENVIRONMENTCHANGED = CM_BASE + $313;

type

  TTyChromeEngine = class;
  TTyForm = class;

  TTyCaptionButton = class(TTyCustomControl)
  private
    FKind: TTyCaptionButtonKind;
    FShowGlyphOnHoverOnly: Boolean;
    procedure SetKind(AValue: TTyCaptionButtonKind);
    procedure SetShowGlyphOnHoverOnly(AValue: Boolean);
  protected
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure Click; override;
  public
    function GetStyleTypeKey: string; override;
    function KindVariant: string;
    function KindGlyph: TTyGlyphKind;
    function KindGlyphToken: string;   // v3/C5: theme glyph-override token name for this kind
  published
    property Kind: TTyCaptionButtonKind read FKind write SetKind;
    property ShowGlyphOnHoverOnly: Boolean read FShowGlyphOnHoverOnly
      write SetShowGlyphOnHoverOnly default False;
    property OnClick;
  end;

  { What a double-click on the caption / title bar does:
      tcaMaximize — toggle maximize/restore (the standard Windows behaviour, default).
      tcaRollUp   — "window shade": collapse the window to just its title bar, toggling.
      tcaNone     — do nothing. }
  TTyCaptionAction = (tcaMaximize, tcaRollUp, tcaNone);

  TTyCustomTitleBar = class(TTyCustomControl, ITyTitleBarTag)
  private
    FCaption: TCaption;
    { #485. The bar shows its form's Caption (LCL's ParentFont idiom): True until a Caption of
      the bar's own is set. }
    FParentCaption: Boolean;
    FMinButton: TTyCaptionButton;
    FMaxButton: TTyCaptionButton;
    FCloseButton: TTyCaptionButton;
    FButtonWidth: Integer;
    FButtonWidthExplicit: Boolean;   // True once ButtonWidth is set in code/OI (overrides the theme metric)
    { a6256. The PPI at which ButtonWidth was pinned. ButtonWidth stays a DEVICE-px property
      (setting 50 makes the button 50 px wide right there -- test.form.pas pins that), so the
      pin alone cannot say what 50 should become on a 250% monitor. Keeping the PPI it was
      taken at turns the pair into a PPI-independent fact, and EffectiveButtonWidthPx derives
      from the pair rather than multiplying the running field. Deriving is what makes a
      monitor round trip land back on the pinned number instead of drifting away from it. }
    FButtonWidthPPI: Integer;
    FTitleAlignment: TAlignment;
    FEngine: TTyChromeEngine;
    FTopEdgeCursor: TTyCursorLoan;   // crSizeNS over the top resize zone (#154)
    { The bar's own per-button switches (published ShowMinimize/ShowMaximize/ShowClose) and the
      set of buttons the WINDOW offers (an associated TTyForm derives it from BorderIcons +
      Resizable and pushes it through OfferedButtons; a standalone bar offers all three). A
      button is visible only when both say so. Two fields rather than one because the form used
      to WRITE the switches from its side, which threw away a False the designer had streamed
      into the bar: the .lfm said hide, the form said show, and the form spoke last. }
    FShowMinimize, FShowMaximize, FShowClose: Boolean;
    FOffered: TTyCaptionButtonFlags;
    FAutoSecondary: Boolean;
    FBarHost: TTyForm;
    FPrimaryForm: TTyForm;  // inverse of TitleBar, even while the parent or engine is nil
    procedure Unbind;
    procedure UpdateBarHost;
    procedure SetAutoSecondary(AValue: Boolean);
    function GetSecondary: Boolean;
    function ActionBar: TTyCustomTitleBar;
    function ActionEngine: TTyChromeEngine;
    function InDesigner: Boolean;
    function FormOrigin: TPoint;
  private
    { #9. The optional icon at the reading start. FIcon always exists (like TCustomForm.Icon),
      so the Object Inspector's graphic editor -- which assigns INTO the object rather than
      through the setter -- has something to fill; its OnChange is what repaints the bar. }
    FShowIcon: Boolean;
    FIcon: TIcon;
    { Bumped whenever the picture EffectiveIcon gives may have changed under the same object:
      the bar's own Icon (IconChanged), the host form's or the application's (HostIconChanged). }
    FIconVersion: Cardinal;
    { The icon as DrawIcon last drew it, already at its edge length: rebuilt only when the
      source object, the edge length or FIconVersion differ from what it was built from, so a
      repaint does not convert and resample the icon again. }
    FIconCache: TBGRABitmap;
    FIconCacheSrc: TIcon;      // compared, never dereferenced
    FIconCacheSide: Integer;
    FIconCacheVer: Cardinal;
    procedure SetShowIcon(AValue: Boolean);
    procedure SetIcon(AValue: TIcon);
    procedure IconChanged(Sender: TObject);
    function IsIconStored: Boolean;
    { Device px at the bar's PPI, from --titlebar-icon-size / --titlebar-icon-gap. }
    function IconSizePx: Integer;
    function IconGapPx: Integer;
    { Paint EffectiveIcon into ARect (layout px of the painter's surface; the icon is made at
      the painter's raster size, #83). }
    procedure DrawIcon(P: TTyPainter; const ARect: TRect);
  private
    { #9. The default window menu: built on first use, NO Owner -- owned by the bar it would
      sit in the bar's Components and the streaming would have to be told to skip it -- and
      freed in the destructor. Never assigned to PopupMenu: that property reads through the
      virtual GetPopupMenu, so a default answered there would be written into the .lfm and
      shown in the Object Inspector as if the user had set it. }
    FWindowMenu: TPopupMenu;
    { The last left press landed on the icon, so the DblClick that follows it belongs to the
      icon (close) and must not reach the engine (maximize / roll up). }
    FIconPressed: Boolean;
    { When the default window menu last closed (GetTickCount64; 0 = never). }
    FWindowMenuClosedAt: QWord;
    procedure BuildWindowMenu;
    procedure WindowMenuClosed(Sender: TObject);
    { AMenu is up, or the default menu closed a moment ago. A click on the icon then is the
      click that dismisses the menu, and must not open it again. }
    function WindowMenuJustShown(AMenu: TPopupMenu): Boolean;
    { The host form's focused control sits in a windowed control the HOST placed on the bar:
      a menu-key request arriving here bubbled up from it (see HostChildAt). }
    function HostChildHasFocus: Boolean;
    procedure WindowMenuRestoreClick(Sender: TObject);
    procedure WindowMenuMinimizeClick(Sender: TObject);
    procedure WindowMenuMaximizeClick(Sender: TObject);
    procedure WindowMenuCloseClick(Sender: TObject);
    { The window is maximized: the max button has turned into the restore button (both the
      engine's work-area maximize and the OS's go through ApplyMaximizedState, which flips it;
      WindowState stays wsNormal under the engine's), or the host form says so. }
    function IsWindowMaximized: Boolean;
    function CanMinimizeNow: Boolean;
    function CanMaximizeNow: Boolean;
    function CanCloseNow: Boolean;
    { A context request over an interactive windowed child belongs to that child.
      Blank space forwarded by a hosted tab strip belongs to the title bar. }
    function HostChildAt(const APt: TPoint): Boolean;
  private
    { macOS: whether the window's own traffic lights stand in for the three buttons below. }
    FMacTrafficLights: Boolean;
    { The system's button group as last read from the window (SyncSystemButtons); all zero while
      the bar does not use it. The layout reads this copy, never the window, so one pass cannot
      see two different answers -- and the bar re-aligns its children exactly when it changes. }
    FLocalSystemSlot: TRect;
    FSystemGroup: TTySystemButtonGroup;
    { The window width MinFormWidth last reported to the form, so a layout pass that changes
      nothing does not re-apply the frame. }
    FMinWidthReported: Integer;
    { The narrowest the host window may get before the bar's aligned children would be pushed
      into the strips the bar reserves -- see the implementation. }
    function MinFormWidth: Integer;
    function WantsButton(AFlag: TTyCaptionButtonFlag): Boolean;
    function UsesSystemButtons: Boolean;
    procedure SyncSystemButtons;
    procedure SetMacTrafficLights(AValue: Boolean);
    procedure ApplyButtonVisibility;
    procedure SetOfferedButtons(AValue: TTyCaptionButtonFlags);
    procedure SetCaption(const AValue: TCaption);
    function GetCaption: TCaption;
    procedure SetParentCaption(AValue: Boolean);
    function IsCaptionStored: Boolean;
    function IsParentCaptionStored: Boolean;
    procedure SetButtonWidth(AValue: Integer);
    procedure ReadButtonWidthPinned(Reader: TReader);
    procedure WriteButtonWidthPinned(Writer: TWriter);
    procedure SetTitleAlignment(AValue: TAlignment);
    { Device-px caption-button width: an explicit ButtonWidth wins; otherwise the theme's
      --caption-button-width metric (logical, DPI-scaled); otherwise TyTitleButtonWidth. }
    function EffectiveButtonWidthPx: Integer;
    { Theme-driven spacing (device px, DPI-scaled; default 0 = flush): --caption-button-margin
      insets the buttons from the title-bar edges, --caption-button-gap separates adjacent buttons.
      Lets a skin (classic) float the caption buttons as gapped 3D squares; the title bar shows in
      the gaps (the buttons are smaller windows over it). }
    function CapMarginPx: Integer;
    function CapMarginYPx: Integer;
    function CapGapPx: Integer;
    function LeftInsetPx: Integer;
    { The layout for a bar of AWidth x AHeight -- the seam every consumer of a caption button's
      x goes through. Separate from the public no-argument CaptionLayout because RenderTo and
      AdjustClientRect are handed a rect that need not be the live ClientRect (tests render into
      an off-screen one), and a second copy of the metric gathering is exactly what this
      function exists to prevent. }
    function CaptionLayoutAt(AWidth, AHeight: Integer): TTyCaptionLayout;
    { The caption's rendered width at APPI (0 for an empty caption), and the span for a caption
      that wide -- CaptionSpan and RenderTo both go through it, each at its own PPI. }
    function CaptionTextWidth(APPI: Integer): Integer;
    procedure CaptionSpanFor(AWidth, ATextWidth: Integer; out ALeft, ARight: Integer);
    function GetShowMinimize: Boolean;
    function GetShowMaximize: Boolean;
    function GetShowClose: Boolean;
    procedure SetShowMinimize(AValue: Boolean);
    procedure SetShowMaximize(AValue: Boolean);
    procedure SetShowClose(AValue: Boolean);
  protected
    { #152: a ButtonWidth set to 46 on purpose is saved with 'ButtonWidthPinned', as a
      ButtonWidth = 46 alone is what every form 3.0.0..3.0.3 wrote and reads as no pin. }
    procedure DefineProperties(Filer: TFiler); override;
    procedure SetParent(AParent: TWinControl); override;
    procedure Loaded; override;
    procedure LayoutButtons;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Resize; override;
    procedure AdjustClientRect(var ARect: TRect); override;
    { Every layout pass: a child that grew, shrank, came or went changes how narrow the window
      may get (MinFormWidth), and the form's frame carries that to the platform. }
    procedure AlignControls(AControl: TControl; var RemainingClientRect: TRect); override;
    procedure Paint; override;
    { Whether a press in this top strip starts native resizing. A hosted tab strip
      uses the same hit test when it displays the resize cursor. }
    function OnTopEdge(Y: Integer): Boolean;
    { Window-drag / double-click-maximize are wired via these METHOD OVERRIDES
      (each calls inherited first, so a user-assigned published OnMouseDown/Move/
      Up/DblClick still fires) then delegates to the chrome engine. This frees the
      mouse-event slots for user assignment without clobbering the engine wiring. }
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
    { See TTyRadioGroup.CMBiDiModeChanged: LCL's own handling invalidates and calls AdjustSize,
      but the caption buttons are placed by SetBounds rather than redrawn from a paint, so
      without this the cluster stays on the old side until something happens to repaint the bar. }
    procedure CMBiDiModeChanged(var Message: TLMessage); message CM_BIDIMODECHANGED;
    { #9. A context request on the bar itself (or on a caption button, or a graphic child)
      opens the default window menu when the user has not set PopupMenu. OnContextPopup runs
      first and may claim it; a request that bubbled up from a windowed control the host put
      on the bar is left to keep bubbling. }
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); override;
    { The one place a window menu reaches the screen (right-click, icon, Alt+Space). Virtual
      so a headless test can record the request instead of opening a popup window. }
    procedure PopupWindowMenu(AMenu: TPopupMenu; const AScreenPt: TPoint); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function GetStyleTypeKey: string; override;
    { #9. The built-in window menu -- Restore, Minimize, Maximize, a separator, Close --
      refreshed to the window's state now (TyWindowMenuStateFor) and themed by this bar's
      controller. Items sit at the TyWindowMenu*Index positions. Each item clicks the matching
      caption button, so it does exactly what the button does. }
    function DefaultWindowMenu: TPopupMenu;
    { The menu the bar opens: PopupMenu when the user set one, else DefaultWindowMenu -- nil
      when that has nothing visible to show. Right-click, the icon and Alt+Space all open this
      one, so a replaced window menu is replaced everywhere. }
    function WindowMenu: TPopupMenu;
    { Open WindowMenu at WindowMenuAnchor. False (nothing opened) at design time or when there
      is no menu to show. TTyForm calls it for Alt+Space. }
    function ShowWindowMenu: Boolean;
    { Where a menu opened without a pointer hangs, in screen coords: under the icon's
      reading-start edge when the icon shows, else under the bar's reading-start corner. }
    function WindowMenuAnchor: TPoint;
    { The icon ShowIcon draws: Icon when set, else the host form's Icon, else
      Application.Icon; nil when none of them holds an image (the slot stays, empty). }
    function EffectiveIcon: TIcon;
    { The host form's Icon or Application.Icon changed: the bar draws EffectiveIcon afresh.
      TTyForm calls it for both (LCL tells every form of an application icon change through
      CM_ICONCHANGED); a host of another kind calls it itself when it changes its icon. }
    procedure HostIconChanged;
    { #485. The host form's Caption changed: a bar that shows it (ParentCaption) draws it afresh.
      TTyForm calls it from TextChanged. }
    procedure HostCaptionChanged;
    property MinButton: TTyCaptionButton read FMinButton;
    property MaxButton: TTyCaptionButton read FMaxButton;
    property CloseButton: TTyCaptionButton read FCloseButton;
    { Which buttons the window OFFERS. TTyForm.SyncCaptionButtons sets it from BorderIcons +
      Resizable; it gates the switches rather than replacing them (see ShowMinimize). All three
      by default, so a standalone bar shows whatever its switches say. Not published: it is the
      window's fact, not the bar's, and streaming it would let the two disagree. }
    property OfferedButtons: TTyCaptionButtonFlags read FOffered write SetOfferedButtons;
    { Where the caption cluster and the content zone are right now, for the bar's live client
      size. Public because a host that wants to place something in the bar has to be able to ask
      ONE authority which side the buttons are on -- and because that is the only way a test can
      check the paint and the routing against the same answer. }
    function CaptionLayout: TTyCaptionLayout;
    { The total width the caption buttons reserve. A WIDTH, so it does not change with the
      reading direction -- but on a mirrored bar the strip it measures is at the LEFT edge, so
      the name lies. Kept anyway: renaming a public member is a breaking change for a gain the
      documentation can give instead (see docs/controls/titlebar.md). }
    function RightInset: Integer;
    { The horizontal span the caption may use: the bar minus the caption-button inset, minus
      whatever the host's own child controls occupy. When those children leave several gaps, the
      caption keeps the side TitleAlignment puts it on (see the implementation). }
    procedure CaptionSpan(AWidth: Integer; out ALeft, ARight: Integer);
    { The title text. #485: while ParentCaption is True it is the Caption of the form whose
      TitleBar this is, and follows it -- Form.Caption := '...' at run time shows in the bar, as
      it does in a VCL or LCL form's title. Setting Caption here gives the bar a text of its own
      and turns ParentCaption off (as setting Font turns ParentFont off). A bar no form has taken
      as its TitleBar shows its own text. Stored only when the bar has its own. }
    property Caption: TCaption read GetCaption write SetCaption stored IsCaptionStored;
    { #485. True (the default): the bar shows the form's Caption. False: its own Caption, which
      may be empty -- set this to False to keep a bar with no title on a form that has one.
      Every bar saved with a Caption of its own reads back with it False, so a form designed
      before this switch looks the same; one whose bar had an empty Caption now shows the form's
      Caption. Stored only as False with an empty Caption (the one case a Caption cannot say). }
    property ParentCaption: Boolean read FParentCaption write SetParentCaption
      stored IsParentCaptionStored default True;
    { Left (default) or centered title text. Centered lays out within the content
      zone (left pad .. start of the caption buttons), so it never overlaps them. }
    property TitleAlignment: TAlignment read FTitleAlignment write SetTitleAlignment default taLeftJustify;
    { #152: saved only when set, so a bar that never was follows the skin's
      --caption-button-width. It was always saved, and the 46 a bar starts with came back as a
      pin under every skin. }
    property ButtonWidth: Integer read FButtonWidth write SetButtonWidth stored FButtonWidthExplicit;
    { Per-button switches. On a STANDALONE bar they are the whole story. Associated with a
      TTyForm, the form additionally decides which buttons the WINDOW offers (BorderIcons +
      Resizable, see OfferedButtons) and a button shows only when both agree: a designer-set
      ShowMaximize=False hides the button on a maximizable window, while BorderIcons without
      biMaximize hides it whatever the switch says. The switch keeps the user's value either
      way, so the Object Inspector and the .lfm round-trip it. }
    property ShowMinimize: Boolean read GetShowMinimize write SetShowMinimize default True;
    property ShowMaximize: Boolean read GetShowMaximize write SetShowMaximize default True;
    property ShowClose: Boolean read GetShowClose write SetShowClose default True;
    { #9. Show an icon at the reading start of the bar. Off by default, so a bar looks exactly
      as it did before the switch existed. On, the caption and the bar's ALIGNED children move
      over by the icon's slot (--titlebar-padding, then --titlebar-icon-size, then
      --titlebar-icon-gap); a control placed freely (alNone) keeps the coordinates its author
      gave it. A click on the icon opens WindowMenu, a double-click closes the window. }
    { Form.TitleBar is the only stored association. Opt out for a decorative bar. }
    property Secondary: Boolean read GetSecondary stored False;
    property AutoSecondary: Boolean read FAutoSecondary write SetAutoSecondary default True;
    property ShowIcon: Boolean read FShowIcon write SetShowIcon default False;
    { The icon ShowIcon draws. Empty (the default) means the host form's Icon, and failing that
      Application.Icon -- see EffectiveIcon. Streamed only when set. }
    property Icon: TIcon read FIcon write SetIcon stored IsIconStored;
    { macOS only, ignored elsewhere. True (the default) shows the window's own red / yellow /
      green buttons in a slot at the reading start and hides the three above; False hides the
      system's and keeps these, which then minimize into the Dock and zoom the way the system's
      would. Only on the bar a TTyForm is associated with: the buttons belong to its window. }
    property MacTrafficLights: Boolean read FMacTrafficLights write SetMacTrafficLights default True;
  end;

  { TTyTitleBar publishes TTyCustomTitleBar's properties; everything lives in TTyCustomTitleBar. }
  TTyTitleBar = class(TTyCustomTitleBar)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property AutoSize;
    property BorderWidth;
    property ChildSizing;
    property DragMode;
    property DragKind;
    property DragCursor;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnShowHint;
    property PopupMenu;
    property Constraints;
    property BorderSpacing;
    property ParentShowHint;
    property Action;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property OnEditingDone;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Caption;
    property ParentCaption;
    property TitleAlignment;
    property Align;
    property Anchors;
    property ButtonWidth;
    property ShowMinimize;
    property ShowMaximize;
    property ShowClose;
    property Secondary;
    property AutoSecondary;
    property ShowIcon;
    property Icon;
    property MacTrafficLights;
  end;

  TTyChromeEngine = class(TObject)
  private
    FForm: TCustomForm;
    FTitleBar: TTyCustomTitleBar;
    FBorderZone: Integer;
    FInstalledPPI: Integer;
    FDragging: Boolean;
    FDragStart: TPoint;        // GLOBAL cursor pos at drag start (screen coords)
    FDragFormStart: TPoint;    // form Left/Top at drag start
    FResizing: Boolean;
    FEdgeCursor: TTyCursorLoan;      // the form's resize cursor over its edges (#154)
    FResizeHit: TTyBorderHit;
    FResizeStartBounds: TRect;
    FResizeStartMouse: TPoint;
    FMaximized: Boolean;
    { True when the MAXIMIZED state belongs to the window manager (Aero Snap to the top edge,
      Win+Up, the taskbar/system menu) rather than to ToggleMaximize's own work-area resize.
      It decides who owns the way back: the OS keeps its own restore rect (and, on Win32, its
      caption-move loop restores the window under the cursor for free), whereas the engine's
      maximize must be undone from FSavedBounds. }
    FNativeMaximize: Boolean;
    FSavedBounds: TRect;
    { The widgetset owns the edges even while resizing is disabled (#304).
      The form's client mouse handlers must not start another resize. }
    FEdgesByWidgetset: Boolean;
    { The engine's own edge resize, from a press at AScreenPt on the AHit edge, and its drag. }
    procedure BeginEdgeResize(AHit: TTyBorderHit; const AScreenPt: TPoint);
    procedure UpdateEdgeResize(const AScreenPt: TPoint);
    { The form's Resizable opt-out, read off the associated TTyForm (FForm is typed
      TCustomForm for the generic engine; default True for a non-TTyForm host). The
      edge hit-test routes through this so a fixed window never starts a resize. }
    function FormResizable: Boolean;
    { Whether a user gesture may maximize the window -- TTyForm.CanMaximize, i.e. the same
      three conditions that put the maximize button on the bar. Default True for a
      non-TTyForm host. Gates the way IN only: a maximized window may always restore. }
    function FormMaximizable: Boolean;
    { #314. The form sits on another control (TyFormIsEmbedded): it is no window, so nothing here
      moves, resizes, maximizes, minimizes or rolls it up -- and above all nothing reaches past it
      to the window it sits in. FormResizable and FormMaximizable answer False for it. }
    function FormEmbedded: Boolean;
    { Whether the engine's MANUAL (BoundsRect-drag) edge resize is active. False where the system
      resizes from the edges itself (ftrNativeResize: Windows' WS_THICKFRAME + WM_NCHITTEST, see
      tyControls.Win32WS, and macOS's titled window), so the two never double-handle it;
      elsewhere it follows FormResizable.
      Distinct from FormResizable so the maximize gate (which uses FormResizable) is unaffected. }
    function ManualResizeEnabled: Boolean;
    { Push a maximize state onto the WHOLE chrome, not just the flag: the caption button's
      glyph (max <-> restore), the OS window effects (a maximized window must lose its rounded
      corners) and the native NC strategy (the WM_NCCALCSIZE inset differs when maximized).
      Every path that maximizes or restores goes through here so none of them can drift. }
    procedure ApplyMaximizedState(AMaximized, ANative: Boolean);
    { Hand the in-progress title-bar drag to the platform's own window-move loop — Win32 caption
      move, Qt startSystemMove, GTK begin_move_drag — so the drag gets Aero Snap / the snap
      preview / free monitor crossing, none of which a hand-written Left/Top move can offer.
      FDragging is cleared BEFORE the handoff because the Win32 loop is modal and blocking: any
      mouse move it delivers must not re-enter here. Widgetsets with no system move (Qt5)
      keep the manual drag, re-seeded at ACursor so it continues from the current position. }
    procedure StartPlatformDrag(const ACursor: TPoint);
  public
    constructor Create;
    procedure CaptureInstalledPPI;
    procedure TitleBarMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure TitleBarMouseMove(Shift: TShiftState; X, Y: Integer);
    procedure TitleBarMouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    { The cursor-driven half of the title-bar drag, split out of the LCL mouse handlers above
      (which just feed them Mouse.CursorPos) so the whole gesture — including the maximized
      "tear loose and keep dragging" — can be driven from an explicit screen point in tests. }
    procedure TitleBarDragBegin(const ACursor: TPoint);
    procedure TitleBarDragUpdate(const ACursor: TPoint);
    procedure TitleBarDblClick;
    { The window manager changed the maximize state behind the engine's back. See the
      implementation for why only the OS's own transitions are honoured. }
    procedure SyncNativeMaximized(AMaximized: Boolean);
    procedure FormMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure FormMouseMove(Shift: TShiftState; X, Y: Integer);
    procedure FormMouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    { #304: the pointer in the window's resize zone (see TTyEdgeMouseEvent). The zone is the
      window's own outer BorderZonePx, so the hit test runs against the whole window, as Win32's
      WM_NCHITTEST does: emHover answers the edges under AWindowPt (none while the window does
      not resize), emPress begins the engine's own resize there, emDrag / emRelease carry it on
      and end it. }
    function EdgeMouse(AKind: TTyEdgeMouse; const AWindowPt, AScreenPt: TPoint;
      const AWindowSize: TSize): TTyWindowEdges;
    { Drop the border-resize cursor back to the default. FormMouseMove sets crSizeNS/WE while
      the pointer is over the resize gutter and only clears it on the NEXT move; on GTK/Qt no
      move is delivered after a popup menu closes, so the resize cursor sticks over the whole
      form. Callers fire this from events that DO arrive after a menu closes (re-activate,
      mouse re-enter). No-op while an actual resize drag is in progress. }
    procedure ClearResizeCursor;
    procedure HandleChangeBounds;
    { Record the PPI the chrome is now installed at. TTyForm.DoAutoAdjustLayout re-derives
      the bar height after LCL's own scaling pass and has to tell the engine, or the next
      ChangeBounds would see a stale FInstalledPPI and "correct" a height that is already
      right. }
    procedure NoteInstalledPPI(APPI: Integer);
    procedure ToggleMaximize;
    { The engine's OWN maximize: fill the current monitor's work area, remembering the bounds
      to come back to. ToggleMaximize's maximize half, and what TTyForm hands a
      WindowState = wsMaximized to on first show (AdoptInitialWindowState) -- one path, so a
      designer-set maximize and a caption-button maximize cannot differ. }
    procedure MaximizeToWorkArea;
    { #193: undo that maximize -- back to the bounds it saved. ToggleMaximize's restore half for
      the engine's own maximize, and what TTyForm hands a WindowState := wsNormal to. }
    procedure RestoreFromWorkArea;
    property Form: TCustomForm read FForm write FForm;
    property TitleBar: TTyCustomTitleBar read FTitleBar write FTitleBar;
    { The resize hot zone along the window's edges, LOGICAL px. BorderZonePx is what every
      hit test and the GTK/Qt gutter use: the same zone at the form's PPI, so the edge is
      as easy to grab at 175% as it is at 100%. }
    property BorderZone: Integer read FBorderZone write FBorderZone;
    function BorderZonePx: Integer;
    { A LOGICAL length in device px at the form's PPI (96 when there is no form yet). }
    function ScalePx(ALogical: Integer): Integer;
    property Maximized: Boolean read FMaximized write FMaximized;
    { Whether the current maximize is the window manager's (see FNativeMaximize). }
    property NativeMaximized: Boolean read FNativeMaximize;
    { The rect an ENGINE maximize goes back to — captured when ToggleMaximize maximizes, and
      the size a title-bar drag restores the window to when it tears it loose. (A native
      maximize does not use it: the window manager keeps its own restore rect.) }
    property SavedBounds: TRect read FSavedBounds write FSavedBounds;
    property Dragging: Boolean read FDragging;
    property Resizing: Boolean read FResizing;
    { #304: the widgetset keeps the resize zone, not the client (see FEdgesByWidgetset). }
    property EdgesByWidgetset: Boolean read FEdgesByWidgetset write FEdgesByWidgetset;
  end;

  { A borderless form that owns a persistent chrome engine but is born EMPTY (no
    title bar). Drop a palette TTyTitleBar onto it: the bar auto-associates via the
    Notification(opInsert) hook (the LCL Form.Menu -> TMainMenu pattern), and the
    engine + caption buttons wire to it at RUNTIME. Otherwise it behaves like an
    ordinary TForm: drop your controls straight onto it and design them in place. }
  TTyForm = class(TForm, ITyGlassHost, ITyThemedBackground, ITyControllerHost)
  private
    FTitleBar: TTyCustomTitleBar;
    FBars: TFPList;
    FSyncingBars: Boolean;
    FTitleHeightExplicit: Boolean;    // True once TitleHeight is set in code/.lfm (pins it; else follows density)
    { a6256. The pinned title-bar height in LOGICAL (96-PPI) px. A pinned height must scale
      with the monitor like the theme-driven one does, and it must come BACK to the same
      number when the window returns to a 96-PPI monitor -- so what is remembered is the
      PPI-independent value, and every use derives device px from it. Storing the device
      value and re-multiplying it per crossing is what made the bar grow without bound. }
    FTitleHeightLogical: Integer;
    FSurface: TTyCustomFormSurface;   // Phase 1: runtime child content-host (covers the WS_THICKFRAME dead band)
    FMovingSurfaceControls: Boolean;  // see MovingSurfaceControls
    FMenuBar: TTyCustomMenuBar;       // the primary menu bar (shortcut dispatch / mac global bar)
    {$IFDEF LCLCocoa}
    FCocoaBarMenu: TMainMenu;         // the last Form.Menu supplied by the bar
    {$ENDIF}
    FTakenMenu: TMainMenu;            // #78: a menu taken out of Form.Menu; still serves its shortcuts
    FResizable: Boolean;              // window edge-resize opt-out (default True); see SetResizable
    FController: TTyCustomStyleController;   // set by ApplyChromeTheme; used by Paint
    FSharpBackdrop: TBGRABitmap;      // form bg snapshot, UNblurred (fills glass corners)
    FGlassBackdrop: TBGRABitmap;      // same snapshot, blurred once for the glass pane
    FGlassKey: string;                // imagepath|WxH|blurDev — rebuild when it changes
    FGlassBlurLogical: Integer;       // theme-wide glass blur radius (0 = no glass)
    FFollowTimer: TTimer;             // P4 live-follow: polls the OS scheme/accent while following (nil unless armed)
    FDidInitialClamp: Boolean;        // macOS: clamp the window onto a visible monitor on first show only
    FCaptionAction: TTyCaptionAction; // what caption double-click does (maximize / roll-up / none)
    { #452. VCL's colour key (TransparentColor / TransparentColorValue). }
    FTransparentColor: Boolean;
    FTransparentColorValue: TColor;
    { #486. The BorderStyle asked for. The window itself stays borderless (inherited BorderStyle
      is bsNone); this one decides what the chrome offers -- ResizableInForce,
      BorderIconsInForce. }
    FBorderStyleTy: TFormBorderStyle;
    FRolledUp: Boolean;               // window-shade state (rolled to the title bar)
    FFullScreen: Boolean;             // in the system's full screen, as the widgetset last reported (Resizing)
    FShowingUp: Boolean;              // #193: inside CMShowingChanged's show -- see EngineMaximizeChanged
    { #301: the background as last rendered and what it was rendered from (PaintBackgroundCached).
      One cache for the form, used by its own Paint and by a Surface's. }
    FBgCache: TTyPaintCache;
    FBgKey: string;
    FBgRenders: Integer;              // renders, not blits (read by the tests)
    FUnrolledHeight: Integer;         // full height saved while rolled up
    FSavedMinHeight: Integer;         // Constraints.MinHeight saved while rolled up
    { A9 per-instance StyleOverride for the window chrome (the TyForm typeKey), mirroring
      TTyCustomControl exactly — same parser (TTyStyleModel.ResolveOverride), same merge
      (TyMergeStyleSet), same (text, ThemeVersion)-keyed cache so var(--x) re-binds on a switch. }
    FStyleOverride: string;
    { #304: the resize zone is wanted but the widgetset does not keep it (ezmNone), so
      AdjustClientRect insets the children instead (GTK / Qt builds only). }
    FEdgeGutter: Boolean;
    { #304: how far the widgetset has inset the client inside the window for the zone, device px
      (ezmOutsideClient, GTK2); 0 = the client is the whole window. }
    FClientInset: Integer;
    FOvrCache: TTyStyleSet;
    FOvrCacheText: string;
    FOvrCacheVer: Cardinal;
    FOvrCacheValid: Boolean;
    { #314. The mode the window's chrome was last set up for: True once it was taken off for an
      embedded form, False again once a top-level window got it back (SyncEmbedding). }
    FEmbeddedChrome: Boolean;
    { #314. The controller an embedded form is registered with as a styleable, so that a theme
      change made on it reaches the form as an Invalidate (as it reaches a TTyFrame); nil while
      top-level. }
    FThemeListener: TTyCustomStyleController;
    FInEmbeddedTheme: Boolean;
    { What an embedded form's colours were last themed from: the controller, its ThemeVersion and
      the StyleOverride text -- every source of the background. }
    FEmbeddedThemeKey: string;
    { The form's and its title bar's LCL colours from before it was embedded, given back when it is
      a window again unless something else set them meanwhile (FThemedColor / FThemedBarColor are
      what KeepEmbeddedThemed last set). }
    FPreEmbedColor, FPreEmbedBarColor: TColor;
    FThemedColor, FThemedBarColor: TColor;
    FRestoringEmbedded: Boolean;   // #314: Resizing is putting an embedded window back to normal
    FEmbedCheckQueued: Boolean;    // #314: CheckEmbeddedWindow is queued
    procedure RestoreEmbeddedWindow(Data: PtrInt);
    { #314. ParentWindow set on a window that already exists only re-parents it (the LCL makes no
      new window and tells the form nothing): it is still a top-level window under another one.
      Seen from UpdateShowing, which that assignment does call; done once the message at hand is
      over -- a new window (RecreateWnd: a child one, and SyncEmbedding from CreateWnd), or just
      SyncEmbedding where the window is right but the chrome lags. }
    procedure CheckEmbeddedWindow(Data: PtrInt);
    { Queues CheckEmbeddedWindow when the window or the chrome does not match IsEmbedded. }
    procedure QueueEmbeddedCheck;
    { #314. The controller the form's background and colours are resolved from: the Controller,
      else the host controller for an embedded form -- the way every Ty control on it resolves
      its own -- else nil (a top-level form without one paints its LCL Color, as it always did). }
    function ThemeController: TTyCustomStyleController;
    procedure CMControlChange(var Msg: TLMessage); message CM_CONTROLCHANGE;
    procedure CMControlListChange(var Msg: TLMessage); message CM_CONTROLLISTCHANGE;
    function LocalController: TTyCustomStyleController;
    procedure ParentControllerChanged;
    procedure BindController(AValue: TTyCustomStyleController);
    procedure SetChromeControllers(AValue: TTyCustomStyleController);
    { #314. Bring the chrome in line with IsEmbedded after the Parent / ParentWindow / the handle
      changed: take the window chrome off an embedded form, give it back to a form that is
      top-level again, as if it had been created top-level. }
    procedure SyncEmbedding;
    { #314. Register with ThemeController while embedded, unregister otherwise. }
    procedure UpdateThemeListener;
    { #314. An embedded form keeps its LCL Color, and its title bar's, on the background it paints:
      ThemeController's TyForm / TyTitleBar style with the StyleOverride over it -- what
      ApplyChromeTheme does for a top-level form, followed here whenever any of those moves. From
      Invalidate, which is how a theme change reaches a registered styleable. }
    procedure KeepEmbeddedThemed(AForce: Boolean = False);
    { The colours and the bar height ApplyChromeTheme takes from ACtrl (runtime only). }
    procedure ThemeChromeColors(ACtrl: TTyCustomStyleController);
    procedure SetStyleOverride(const AValue: string);
    { The form's chrome style: ACtrl's resolved 'TyForm' set with the per-instance StyleOverride
      merged on top. EVERY site that used to call Model.ResolveStyle('TyForm', ...) resolves
      through here, so an override reaches the background paint, the backdrop rebuild, the
      title-bar colour fallback, ThemedBgColor AND the OS window effects alike. ACtrl <> nil. }
    function ResolveChromeStyle(ACtrl: TTyCustomStyleController): TTyStyleSet;
    procedure DoFollowTick(Sender: TObject);
    { Deferred so the dialog runs AFTER the designer's delete finishes. Showing it straight from
      Notification(opRemove) — i.e. inside a destruction notification — ran a modal loop in the middle
      of the designer's own delete/undo bookkeeping. }
    procedure DoWarnSurfaceDeleted(Data: PtrInt);
    procedure UpdateFollowWatch;      // (re)arm/disarm FFollowTimer per the controller's Follow policy
    // ITyGlassHost
    function GlassBackdrop: TBGRABitmap;
    function GlassSharpBackdrop: TBGRABitmap;
    function GlassClientOrigin: TPoint;
    function GlassUnderTitlebar: Boolean;
    // ITyThemedBackground — the form's themed TyForm bg, for children's parent-bg fill.
    function ThemedBgColor(out AColor: TTyColor): Boolean;
    procedure SetupChrome;
    procedure SetTitleBar(AValue: TTyCustomTitleBar);
    procedure SetMenuBar(AValue: TTyCustomMenuBar);
    {$IFDEF LCLCocoa}
    procedure CocoaMenuBarChanged(Sender: TObject);
    {$ENDIF}
    procedure WireTitleBarButtons;
    procedure ArmEngine;
    function GetTitleHeight: Integer;
    procedure SetTitleHeight(AValue: Integer);
    procedure SetController(AValue: TTyCustomStyleController);
    procedure SetResizable(AValue: Boolean);
    function GetBorderStyleTy: TFormBorderStyle;
    procedure SetBorderStyleTy(AValue: TFormBorderStyle);
    function GetBorderIconsTy: TBorderIcons;
    procedure SetBorderIconsTy(AValue: TBorderIcons);
    function GetWindowStateTy: TWindowState;
    procedure SetWindowStateTy(AValue: TWindowState);
    { #193: the window is maximized by the engine (the caption button, the title-bar double-click,
      a WindowState = wsMaximized at the first show), not by the system. }
    function EngineOwnsMaximize: Boolean;
    { The engine's own maximize began (True) or ended: WindowState and OnWindowStateChange say
      so, as the widgetset makes them say it of the system's maximize. }
    procedure EngineMaximizeChanged(AMaximized: Boolean);
    procedure SyncTitleBars;
    function SplitSystemSlot(out Slot: TRect): Boolean;
    procedure DetachTitleBars;
    procedure SyncCaptionButtons;   // push TyResolveCaptionButtons(BorderIcons,Resizable) onto the bar
    { Per-platform resize-strategy application (WS_THICKFRAME on Win32, styleMask on
      Cocoa, gutter re-align on GTK/Qt). Stub for Phase A — the bodies land in later
      phases; the call sites (SetResizable + post-handle-creation) are wired now. }
    procedure ApplyResizeStrategy;
    { The frame the platform draws for this window (TyApplyWindowFrame), from the window's own
      answers: Resizable (a rolled-up window does not resize), the buttons BorderIcons and the
      bar's switches offer -- one it does not offer shows greyed, as macOS shows it -- and
      whether the bar uses the system's buttons at all. }
    function WindowFrame: TTyWindowFrame;
    { Apply it, then let the bar re-read the system's buttons. ApplyResizeStrategy ends with it,
      so every path that re-asserts the Win32 frame (first show, Resizable, BorderIcons,
      maximize, roll-up, theme) re-asserts this one too. }
    procedure ApplyWindowFrame;
    procedure MinimizeWindow;
    procedure DoMinimizeClick(Sender: TObject);
    procedure DoMaxRestoreClick(Sender: TObject);
    procedure DoCloseClick(Sender: TObject);
    { #452. The colour key and the AlphaBlend views that keep it: LCL's own SetAlphaBlend sets
      the layered window's attributes to alpha alone (or drops the layered style), so every change
      of either goes through here and the key is put back after it. }
    procedure SetTransparentColor(AValue: Boolean);
    procedure SetTransparentColorValue(AValue: TColor);
    function GetAlphaBlendTy: Boolean;
    procedure SetAlphaBlendTy(AValue: Boolean);
    function GetAlphaBlendValueTy: Byte;
    procedure SetAlphaBlendValueTy(AValue: Byte);
    { #452. AEffect as this window wears it: a colour-keyed window has no shadow and square
      corners -- both are drawn round the whole rectangle, and the window is the shape the key
      leaves. ApplyWindowEffects and ApplyResizeStrategy both read it, so the frame model and the
      DWM state stay in step. }
    function KeyedWindowEffect(const AEffect: TTyWindowEffect): TTyWindowEffect;
  protected
    { The window-behavior engine. Protected so a test access subclass can read its
      drag/maximize state through it. }
    FEngine: TTyChromeEngine;
    { #485: the form's Caption changed -- the title bar that shows it follows. }
    procedure TextChanged; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    { #314: also where an embedded form's window loses the chrome and a form taken out of its
      parent gets it back (SyncEmbedding) -- the LCL makes a new window on every change of
      Parent or ParentWindow. }
    procedure CreateWnd; override;
    { #314. Placed on a control or taken off one: the chrome follows (SyncEmbedding). }
    procedure SetParent(NewParent: TWinControl); override;
    { #314: with AdjustSize, where a ParentWindow set on a live window is noticed: the LCL's
      SetParentWindow ends in UpdateControlState, which calls one of the two (QueueEmbeddedCheck). }
    procedure UpdateShowing; override;
    { TCustomForm's, plus OnPaint once the whole Paint chain is done: after the themed background
      and after whatever a descendant draws past its inherited Paint (TTyDialog's message icon, the
      About and colour forms...), so a handler draws on top of the form, as on a TForm. Not at
      design time (see Paint). }
    procedure PaintWindow(DC: HDC); override;
    procedure TakeFormMenu;
    { DESIGN-TIME hint (not a block): a control dropped straight onto the form — bypassing the content
      Surface — is allowed, but a GRAPHIC (windowless) control there renders onto the form and is
      occluded by the Surface, so we warn the user to move it into the Surface. Runtime unaffected. }
    procedure InsertControl(AControl: TControl; Index: Integer); override;
    { The form's design-time warnings (a graphic control beside the Surface, the Surface deleted)
      as a modal message. Virtual so that a test can count them without a dialog. }
    procedure ShowDesignWarning(const AText: string); virtual;
    { Non-mac: the associated menu bar owns shortcut dispatch — forward the key to
      its TMainMenu before the inherited (Form.Menu / action-list) handling. On mac
      the global Form.Menu already does this, so the override just calls inherited. }
    function IsShortcut(var Message: TLMKey): Boolean; override;
    { #9. The form's Icon changed (its OnChange is routed here, see SetupChrome) or the
      application's did (LCL sends CM_ICONCHANGED to every form): LCL's own handling, then the
      title bars, whose icon falls back to these two. }
    procedure CMIconChanged(var Message: TLMessage); message CM_ICONCHANGED;
    procedure FormIconChanged(Sender: TObject);
    { Build (or refresh) FSharpBackdrop/FGlassBackdrop — the photo snapshot every glass
      child SAMPLES — OFFSCREEN, without a paint cycle. Keyed on imagepath|WxH|blurDev so
      it rebuilds only when something changes; frees + clears the backdrop on a non-image
      theme. Called from Paint (so the in-paint path stays in sync) AND from ApplyChromeTheme
      (so a theme-apply readies the backdrop even when WS_CLIPCHILDREN starves the form of a
      WM_PAINT — the original "photo only after min/restore" bug). Never blits to the canvas. }
    procedure RebuildBackdrop;
    procedure Paint; override;   // draws an image backdrop when the TyForm token sets one
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DoOnChangeBounds; override;
    { The widgetset reports the resulting window state after every size change it originated
      (LM_SIZE -> TScrollingWinControl.WMSize -> here). This is the ONLY way a maximize the
      chrome did not perform — Aero Snap to the top edge, Win+Up, the taskbar's system menu —
      reaches the engine; see TTyChromeEngine.SyncNativeMaximized for what it does with it. }
    procedure Resizing(State: TWindowState); override;
    { The minimum size goes into the frame (TTyWindowFrame.MinSize). }
    procedure DoConstraintsChange(Sender: TObject); override;
    {$IF DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLQt5) or DEFINED(LCLQt6)}
    { The resize zone lies outside the client on GTK2 and over it on GTK3 and Qt.
      Both preserve the coordinates of placed and aligned children (#304). Refresh
      it when the handle, window state, resize policy or PPI changes. }
    procedure ApplyResizeEdges(AMaximizing: Boolean = False);
    procedure DestroyWnd; override;
    {$IFDEF LCLGtk2}
    { LCL-GTK2 under a compositing window manager answers a borderless form's own Left / Top for
      where its client is (GetWidgetClientOrigin, a workaround for compiz) -- right only while the
      client fills the window, which with the ring in it never does. }
    function GetClientOrigin: TPoint; override;
    {$ENDIF}
    { The fallback where the widgetset does not keep the zone (TySetResizeEdges answered
      ezmNone). The rect the children are aligned in is inset, so the aligned
      children stop short of the edges and the form's own edge strip receives the mouse. A
      control placed by Left / Top is not moved by this, which is what the zone kept by the
      widgetset fixes (#304).
      GTK3 was once missing from this list, which is not a style choice -- ManualResizeEnabled
      returns True for every non-Win32 widgetset, so GTK3 was running the manual resize
      hit-test on every mouse move against an edge strip that alClient children were
      covering. The hit flipped as the pointer moved, taking the cursor and the chrome's
      focus/hover rendering with it: the reported "flickers madly whenever the mouse moves,
      stops the moment it stops".
      Windows (native NC border) and Cocoa (resizable styleMask) need no gutter — the
      IFDEF leaves their build with inherited only. }
    procedure AdjustClientRect(var ARect: TRect); override;
    { #15 candidate: after a popup menu closes, GTK/Qt deliver no mouse-move, so a border-
      resize cursor set while hovering the gutter sticks over the whole form. Both events
      DO arrive on menu-close — the pointer re-enters the form, and (for a modal/native menu)
      the window re-activates — so clear the resize cursor here. Harmless: the next real move
      re-derives the correct cursor. NEEDS Qt/GTK verification. }
    procedure CMMouseEnter(var Message: TLMessage); message CM_MOUSEENTER;
    procedure Activate; override;
    {$ENDIF}
    { A WindowState = wsMaximized that reaches the first show -- streamed from the .lfm (the
      designer's setting) or assigned in code before Show -- is handed to the chrome engine's
      own work-area maximize and taken away from the widgetset. Called at the top of DoShow;
      the implementation says why neither half, nor the order, is optional. }
    procedure AdoptInitialWindowState;
    procedure DoShow; override;   // first show: apply window corners + shadow once the handle exists
    procedure ControllerChanged; virtual;
    { #193: a show runs DoShow and then the widgetset's ShowHide, which reads WindowState -- it
      must find wsNormal there (AdoptInitialWindowState). Once the window is up, WindowState says
      what the engine did. }
    procedure CMShowingChanged(var Message: TLMessage); message CM_SHOWINGCHANGED;
    { #313: the frame model depends on DWM composition, which Vista / 7 can switch at run time;
      tyControls.Win32WS posts this on WM_DWMCOMPOSITIONCHANGED (which the LCL never delivers). }
    procedure CMTyNcEnvironmentChanged(var Message: TLMessage); message CM_TYNCENVIRONMENTCHANGED;
    { #313: on Win32 the LCL works out a form's Width / Height from a frame it derives from the
      window style, which a TTyForm -- answering WM_NCCALCSIZE itself -- does not have; TTyForm
      registers its own widgetset class and reading so that its size is its visible window. }
    class procedure WSRegisterClass; override;
    { Re-derive the title bar's height AFTER LCL has scaled the form for a new monitor.

      a6256 removed the double application by DERIVING the height in HandleChangeBounds instead
      of multiplying the running value. That fixed the case where LCL scaled first -- but it is
      gated on CurPPI <> FInstalledPPI, so it only corrects ONCE per monitor change, and it does
      not care who ran first. Cross a monitor and ChangeBounds can arrive BEFORE
      WM_DPICHANGED: the engine then derives the correct height and records the new PPI, LCL's
      pass multiplies that correct height by To/From a moment later, and the next ChangeBounds
      sees CurPPI = FInstalledPPI and declines to fix it. The bar stays ~2.5x too tall until
      something else moves the window across a DPI boundary again -- which is exactly the
      reported "sometimes it works, sometimes the titlebar is 2x higher, only on the 250%
      monitor", and exactly why it would not reproduce on the next run.

      Overriding here removes the ordering from the question: this runs immediately after LCL's
      own adjustment, and TyTitleBarDeviceHeight is a pure function of (pinned logical height or
      theme metric, PPI), so re-deriving is idempotent no matter what ran before it. }
    procedure DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy;
      const AXProportion, AYProportion: Double); override;
  public
    constructor Create(AOwner: TComponent); override;
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    destructor Destroy; override;
    procedure ApplyChromeTheme(AController: TTyCustomStyleController);
    { #314: see UpdateShowing. }
    procedure AdjustSize; override;
    procedure ApplyWindowEffects;   // (re)apply OS rounded corners + native shadow from the TyForm style
    { #452. Puts TransparentColor on the window (with AlphaBlend), or takes it off. Called when
      the window is made and whenever one of the four properties changes; nothing at design time,
      without a window, or embedded. True when the platform applied it (Windows). }
    function ApplyTransparentColor: Boolean;
    { #486. Whether the window can be resized by its edges now: Resizable, unless BorderStyle
      is one VCL draws without a sizing border (bsSingle, bsDialog, bsToolWindow). Maximizing
      is a separate question (CanMaximize): VCL's bsSingle keeps its maximize box. }
    function ResizableInForce: Boolean;
    { #486. The buttons the window offers now: BorderIcons, less minimize and maximize for the
      border styles VCL draws without them (bsDialog, bsToolWindow, bsSizeToolWin). }
    function BorderIconsInForce: TBorderIcons;
    { Render the themed `form` background into ACanvas over ARect. Public so TTyFormSurface can paint
      the identical background onto its OWN (edge-reaching) canvas. Uses the form's controller (or the
      built-in default). }
    procedure RenderBackgroundTo(ACanvas: TCanvas; const ARect: TRect);
    { The themed part of RenderBackgroundTo, rendered into ABmp over its whole size (the same
      pixels RenderBackgroundTo composites onto a canvas). False, ABmp untouched, when there is
      no themed background -- RenderBackgroundTo then fills the LCL Color instead.
      ABmp holds AScale device pixels per layout pixel: it is drawn at that device scale, the
      layout size being ABmp's size divided by AScale (#83). }
    function PaintBackgroundInto(ABmp: TBGRABitmap; AScale: Integer = 1): Boolean;
    { Everything the background depends on besides the size: the controller and its theme
      version, this form's StyleOverride, PPI and Color. The surface drops its cached
      background when this changes: a change here need not Invalidate it -- one made on the
      controller's Model directly bumps the version and tells no control at all. }
    function BackgroundCacheKey: string;
    { #301. The background over (0, 0, AWidth, AHeight) of ACanvas, rendered once and kept: a
      windowless control's repaint damages its parent, and re-rendering the whole background
      for every such repaint cost ~11 ms a paint on a 1200 x 800 gradient form. The kept
      bitmap is rendered again when the size or the canvas's device scale changes, when
      BackgroundCacheKey changes (a change made on the controller's Model directly tells no
      control), and after DropBackgroundCache / Invalidate; otherwise only the canvas's clip box
      is copied from it. A background with any translucent pixel is never kept: it is composited
      onto whatever the window holds, which a snapshot cannot reproduce, so it is rendered every
      time. Used by Paint and, through the form, by a TTyFormSurface: one cache per form. }
    procedure PaintBackgroundCached(ACanvas: TCanvas; AWidth, AHeight: Integer);
    { Marks the kept background stale (a Surface's Invalidate calls this too). }
    procedure DropBackgroundCache;
    procedure Invalidate; override;
    { How many times PaintBackgroundCached has rendered (not copied) the background. }
    property BackgroundRenders: Integer read FBgRenders;
    { Public trigger for RebuildBackdrop, so the surface can keep the glass snapshot current from its
      own paint cycle (the form's own Paint no longer fires once the surface covers the client). }
    procedure EnsureBackdrop;
    { Window-shade toggle: collapse the window to just its title bar (saving the full height),
      or restore it. No-op without an associated title bar. Also driven by caption double-click
      when CaptionAction = tcaRollUp. }
    procedure ToggleRollUp;
    property RolledUp: Boolean read FRolledUp;
    { Whether a user gesture may maximize this window: Resizable, offered by BorderIcons, and
      not switched off on the bar -- the three conditions that put the maximize button on the
      title bar, so the button's presence, the title-bar double-click and the OS gestures
      (WS_MAXIMIZEBOX: Aero Snap to the top edge, Win+Up) always agree, as they do on a native
      window that has no maximize box. A window that is already maximized may always restore. }
    function CanMaximize: Boolean;
    { #314. Placed on another control (or into another window) at run time: a themed container,
      not a window -- see TyFormIsEmbedded. Derived from Parent / ParentWindow each time. }
    function IsEmbedded: Boolean;
    { The fully-resolved chrome style this window is rendered from: the active theme's TyForm
      token with StyleOverride merged on top — exactly what ApplyWindowEffects and the
      background paint consume. Falls back to the built-in default controller when no
      Controller is assigned (same policy as ApplyWindowEffects / ThemedBgColor). Public as the
      one honest query for tests and tooling. }
    function CurrentStyle: TTyStyleSet;
    function GetVersion: string;
    { True while TyDissolveFormSurface moves the Surface's controls onto the form and deletes the
      Surface (#302): what happens then is not the user placing a control beside the Surface or
      deleting it with its controls, so the design-time warnings for those stay quiet. }
    property MovingSurfaceControls: Boolean read FMovingSurfaceControls write FMovingSurfaceControls;
  published
    { Read-only library version (TyVersion); the design-time editor for this property opens
      the About dialog. }
    property Version: string read GetVersion;
    { The style controller that themes this whole window. Assigning it applies the theme
      (the same effect as calling ApplyChromeTheme) and propagates the controller to the
      title bar + caption buttons; a streamed value is applied in Loaded once the title bar
      exists. Leave it unset to use the built-in default theme (TyDefaultController), or wire
      it to the main window's controller so the whole app shares one theme. A form embedded in
      another (#314) without one is themed by the default controller, as its controls are, and
      follows a theme change made on it; one with its own Controller follows that. }
    property Controller: TTyCustomStyleController read FController write SetController;
    { Per-instance chrome override: a bare CSS declaration block merged over the resolved TyForm
      style for THIS window only — the same property every styled Ty control has, parsed by the
      same engine (var(--x) binds to the active theme and re-binds after a switch). Assigning it
      at runtime re-applies the whole chrome immediately, so e.g.
        Form.StyleOverride := 'window-shadow: false; border-radius: 0;'
      flips the native OS shadow/corners live, and 'background: #202030;' recolours the window.
      The OS corner/shadow path works with or without a Controller (built-in default controller
      fallback); the themed background paint keeps its existing rule of drawing only when a
      Controller is assigned -- except on an embedded form (#314), which without one paints
      from the default controller like every Ty control on it. }
    property StyleOverride: string read FStyleOverride write SetStyleOverride;
    property TitleBar: TTyCustomTitleBar read FTitleBar write SetTitleBar;
    { Designate the primary application menu bar. Non-mac: the bar stays visible and
      owns shortcut dispatch (IsShortcut forwards to its TMainMenu). Mac: the bar's
      TMainMenu is handed to the inherited Form.Menu (the global top-of-screen bar)
      and the in-window bar is hidden. Freeing the bar nils this (FreeNotification). }
    property MenuBar: TTyCustomMenuBar read FMenuBar write SetMenuBar;
    { Title-bar height. Unset, it follows the density axis (classic 32 / modern --control-height,
      applied by ApplyChromeTheme); an explicit value pins it. Streamed only when explicitly set
      (stored FTitleHeightExplicit) so a density-driven height is never baked into the .lfm. }
    property TitleHeight: Integer read GetTitleHeight write SetTitleHeight stored FTitleHeightExplicit;
    { Whether the window can be edge-resized. Default True (the borderless window is
      resizable — the fix for the long-standing "no TTyForm could resize" bug). Setting
      False makes a fixed-size window AND disables maximize (a fixed window can't
      maximize): the title-bar max button is disabled and double-click-maximize is gated.
      Published so it persists in the .lfm; applied at runtime (chrome paths guard
      csDesigning). }
    property Resizable: Boolean read FResizable write SetResizable default True;
    { What a caption/title-bar double-click does: maximize (default), roll-up (window shade),
      or nothing. Persists in the .lfm. }
    property CaptionAction: TTyCaptionAction read FCaptionAction write FCaptionAction default tcaMaximize;
    { #486. The window is always borderless with its own chrome; BorderStyle says what that
      chrome offers, as VCL's border styles do:
        bsNone, bsSizeable  everything Resizable and BorderIcons allow (bsNone is what every
                            TTyForm streamed so far: nothing changes for them)
        bsSingle            not resizable by its edges; minimize and maximize as BorderIcons
                            say, as VCL keeps them
        bsDialog            not resizable, no minimize, no maximize
        bsToolWindow        as bsDialog
        bsSizeToolWin       resizable, no minimize, no maximize
      It overrides Resizable and BorderIcons without writing them: set back to bsNone, the form
      has what they say again. WindowState = wsMaximized maximizes whatever the style, as VCL's
      SetWindowState does (a Resizable False form, as before, does not maximize). The title bar
      keeps its height (it has no small-caption mode). }
    property BorderStyle: TFormBorderStyle read GetBorderStyleTy write SetBorderStyleTy default bsNone;
    { Standard border icons drive the caption buttons: biSystemMenu->close,
      biMinimize->minimize, biMaximize->maximize (only when Resizable). }
    property BorderIcons: TBorderIcons read GetBorderIconsTy write SetBorderIconsTy
      default [biSystemMenu, biMinimize, biMaximize];
    { #193: wsMaximized while the window is maximized, whether the system or the chrome engine
      did it; wsNormal set in code undoes the engine's maximize, which the system cannot.
      #314: always wsNormal on an embedded form -- another value set while it is embedded is
      ignored, one streamed from the .lfm is dropped when it is shown embedded. }
    property WindowState: TWindowState read GetWindowStateTy write SetWindowStateTy default wsNormal;
    { #452. VCL's colour key: every pixel of the window painted exactly TransparentColorValue
      (its RGB; a system colour is taken as it is now) is not drawn, and a click on it goes to
      whatever is behind. Paint that colour yourself -- the form's own, e.g. StyleOverride
      'background: #FF00FF', or a panel -- as with VCL; an antialiased edge blends with the
      colour and keeps a fringe. While it is on the window has no shadow and square corners.
      Windows only (a layered window); elsewhere it does nothing -- a shaped window there is
      TCustomForm.SetShape. Not shown at design time. }
    property TransparentColor: Boolean read FTransparentColor write SetTransparentColor
      default False;
    property TransparentColorValue: TColor read FTransparentColorValue
      write SetTransparentColorValue default clBlack;
    { LCL's whole-window opacity, as on TForm; on Windows it and TransparentColor share the one
      layered window, so these keep the colour key in place when they change. }
    property AlphaBlend: Boolean read GetAlphaBlendTy write SetAlphaBlendTy default False;
    property AlphaBlendValue: Byte read GetAlphaBlendValueTy write SetAlphaBlendValueTy
      default 255;
  end;

{ The title bar's height in LOGICAL px for the density AController is on: classic returns 32
  verbatim (byte-identical -- the token is not consulted), modern reads --titlebar-height.
  WHY a token of its own rather than --control-height, which is what the bar used to follow:
  a title bar HOSTS controls, so a bar exactly one control tall leaves a full-height child
  no room -- it meets both edges, and any top offset spills past the bottom. AController may
  be nil (falls back to the default controller). }
function TyTitleBarHeightFor(AController: TTyCustomStyleController): Integer;

{ Which edge(s) of AClient the point APt is on, for a resize zone AZone px wide. AClient is
  half-open like every LCL rect (Right / Bottom are one past the last pixel), and the zone is
  exactly AZone px on all four sides: [Left, Left+AZone) and [Right-AZone, Right), the same for
  top and bottom. The ONE zone predicate -- the form's WM_NCHITTEST mapper, the chrome engine and
  the children's passthrough (TyEdgePassthrough) all go through it, so a child can never let a
  pixel through that the form then calls client (#313: they used to disagree on the right and
  bottom, which were 5 px against 6). }
function TyHitTestBorder(const AClient: TRect; const APt: TPoint; AZone: Integer): TTyBorderHit;
{ Resize-gated edge hit-test: bhNone when not AResizable, else TyHitTestBorder. A pure
  function (no window handle) so the gating is unit-testable; the chrome engine routes its
  edge hits through this so a non-resizable form never starts a resize / shows a resize cursor. }
function TyResizeHitFor(AResizable: Boolean; const AClient: TRect; const APt: TPoint; AZone: Integer): TTyBorderHit;
{ Linux resize-gutter math (pure): insets AClient by AZone on each side when
  (ANeedsGutter and AResizable and not AMaximized) — so alClient children stop short of the
  form edge and the edge strip receives the mouse — else returns AClient unchanged. }
function TyResizeGutterRect(const AClient: TRect; AZone: Integer; AResizable, AMaximized, ANeedsGutter: Boolean): TRect;
{ #304. How wide the resize zone along a GTK / Qt form's window edges is, device px: AZone
  while the window resizes from its edges, 0 when it does not -- not resizable, maximized (by
  the engine or the system), rolled up to its title bar, or in the system's full screen. Pure. }
function TyResizeEdgeZone(AZone: Integer; AResizable, AMaximized, ARolledUp, AFullScreen: Boolean): Integer;
{ #314. The same for a form that may sit on another control: 0 while AEmbedded -- an embedded
  form's edges are its host's business, and it has no window edges of its own to resize from --
  else TyResizeEdgeZone. Pure. The zone ApplyResizeEdges asks the widgetset for. }
function TyFormEdgeZone(AZone: Integer; AResizable, AMaximized, ARolledUp, AFullScreen,
  AEmbedded: Boolean): Integer;
{ #314. Whether AForm is embedded: placed on another control (Parent) or into another window
  (ParentWindow, CreateParented) at run time. Then it is a themed container, not a window: no
  frame, no resize zone, no maximize / minimize / roll-up, no window effects, and a title bar on
  it never acts on the window it sits in. A form being designed is never embedded -- the
  designer hosts the form it edits in its own way, and the chrome leaves the design surface
  alone already. Derived from the form's state each time it is asked, never stored. }
function TyFormIsEmbedded(AForm: TCustomForm): Boolean;

type
  { What a resize zone AZone px wide, kept as TySetResizeEdges answered, means for the form. }
  TTyEdgeZoneEffect = record
    Gutter: Boolean;        // the form insets its children's alignment rect itself (ezmNone)
    ClientInset: Integer;   // the widgetset insets the client by this much (ezmOutsideClient)
    ByWidgetset: Boolean;   // the widgetset keeps the edges: the client's own mouse never resizes
  end;

{ #304. Pure: the effect of a zone of AZone px (0 = none wanted now) kept in AMode. }
function TyEdgeZoneEffect(AZone: Integer; AMode: TTyEdgeZoneMode): TTyEdgeZoneEffect;
{ The window edges a border hit names: one for a side, two for a corner, none for bhNone. }
function TyBorderHitEdges(AHit: TTyBorderHit): TTyWindowEdges;
{ Where a window started at AStart lands when the pointer has moved (ADX, ADY) since it grabbed
  the AHit edge: that edge follows the pointer, the opposite one stays, and the window keeps at
  least AMinWidth x AMinHeight by stopping the edge being dragged. Pure; the chrome engine's own
  edge resize (GTK / Qt) sets the bounds it returns. }
function TyEdgeResizeBounds(const AStart: TRect; AHit: TTyBorderHit; ADX, ADY,
  AMinWidth, AMinHeight: Integer): TRect;

{ Win32's answer to the same problem the gutter solves on GTK/Qt. Wherever the WM_NCCALCSIZE gives
  the client the WHOLE window rect (#313: Windows 10 and older by default; window-shadow: false
  everywhere), a child window covering the window's outer zone takes the mouse before the form is
  ever hit-tested, and the edge cannot be dragged. Insetting the children instead would leave a
  visible band of form background around them, so every child window keeps its size and reports
  HTTRANSPARENT in the zone, handing the point down to the form (tyControls.Win32WS, EdgeWndProc).

  ASurface is the FORM's window rect; True = "in the zone: not mine, ask the window underneath".
  ASurface and APt are in the SAME space (the caller uses screen coords, because that is what
  WM_NCHITTEST's lParam carries).

  A window narrower than two zones is entirely zone. That is deliberate and matches the OS: a
  window shrunk to the sizing frame is all sizing frame. }
function TyEdgePassthrough(const ASurface: TRect; const APt: TPoint;
  AZone: Integer; AEnabled: Boolean): Boolean;
{ Which caption buttons a form's chrome shows, from the standard BorderIcons plus the
  Resizable flag: close<=biSystemMenu, minimize<=biMinimize, maximize<=(biMaximize and
  AResizable) — a fixed-size window shows no maximize. Pure (no window handle) so it is
  unit-tested directly. }
function TyResolveCaptionButtons(ABorderIcons: TBorderIcons; AResizable: Boolean): TTyCaptionButtonFlags;
{ #314. The buttons the window offers its title bar: TyResolveCaptionButtons for a window; for an
  embedded form only the close button (when BorderIcons offers it), since it has no window to
  minimize or maximize. Pure. }
function TyOfferedCaptionButtons(ABorderIcons: TBorderIcons;
  AResizable, AEmbedded: Boolean): TTyCaptionButtonFlags;

{ The whole horizontal layout of a title bar, in one pure function -- see TTyCaptionLayout for
  why it is one. Widths are device px; ALeadPadPx is the caption's pad at the reading start.

  ARightToLeft MIRRORS the finished layout about the bar's vertical centre, so the cluster moves
  to the leading edge AND reverses: Close takes the window corner, then Maximize, then Minimize.
  Read in the direction the window reads, the sequence is still minimize / maximize / close --
  unchanged. That is what Windows does for a right-to-left window (it mirrors the entire
  non-client area via WS_EX_LAYOUTRTL), and a cluster that slid across as a block without
  reversing would put Minimize in the corner and Close in the middle, an order no platform has.

  Done as a REFLECTION of the left-to-right result rather than as a reverse packing loop, for
  the reason TyStatusPanelRects records: a reflection preserves the margins, the gaps and the
  flush-to-the-edge property for free, and those are exactly what a hand-written reverse loop
  loses to an off-by-one. }
function TyCaptionLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx: Integer; ARightToLeft: Boolean = False): TTyCaptionLayout;
{ #9. The same layout with an icon slot at the reading start: AIconPx (device px, clamped to the
  bar height, square, centred vertically) sits ALeadPadPx in, and the content zone starts
  AIconGapPx after it. AIconPx = 0 is exactly TyCaptionLayoutFor -- which is how that function
  is implemented, so the two cannot drift. A separate name rather than two more parameters on
  TyCaptionLayoutFor: adding parameters changes a public signature, defaults or not. }
function TyTitleBarLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx, AIconPx, AIconGapPx: Integer; ARightToLeft: Boolean): TTyCaptionLayout;

{ #9. The title bar's default window menu, after the Windows system menu. ACanMinimize /
  ACanMaximize / ACanClose say whether the window has that caption button (its switch AND the
  window offering it). Restore, Minimize and Maximize are dropped when the window can neither
  minimize nor maximize -- as Windows drops them for a window with neither box -- except while
  it is maximized: a maximized window can always be restored, here as on the button. Restore is
  enabled only while maximized, Maximize only while not. Pure, so the rules are tested directly. }
function TyWindowMenuStateFor(ACanMinimize, ACanMaximize, ACanClose,
  AMaximized: Boolean): TTyWindowMenuState;
{ #9. Alt+Space -- with no other modifier -- the key that opens a window's menu. }
function TyIsWindowMenuKey(AKey: Word; AShift: TShiftState): Boolean;
{ The same layout with a slot for the SYSTEM's caption buttons at the reading start (the macOS
  traffic lights; macOS frame spec 2026-10-14). The group, ASystemWidthPx x ASystemHeightPx,
  sits one margin in and is centred vertically; the content zone starts one margin after it,
  then the usual lead pad. The margin is AMarginXPx (--caption-button-margin, the one the bar's
  own cluster uses) but never less than ASystemInsetPx, the inset the system's own title bar
  gives the group: the built-in themes keep that margin at 0, which suits square buttons and
  would put round ones against the window edge.
  ASystemWidthPx = 0 is exactly TyCaptionLayoutFor. A separate name rather than three more
  parameters on TyCaptionLayoutFor: adding parameters changes a public signature, defaults or
  not. It came from the 3.0 line, which has no icon slot; here it is TySystemTitleBarLayoutFor
  without the icon. }
function TySystemCaptionLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx, ASystemWidthPx, ASystemHeightPx, ASystemInsetPx: Integer;
  ARightToLeft: Boolean): TTyCaptionLayout;

{ The whole title-bar layout: the system's button slot, the icon and the caption buttons, in
  reading order slot - lead pad - icon - gap - content. Every other layout function above is
  this one with part of it switched off, so none of them can drift from the bar. }
function TySystemTitleBarLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx, AIconPx, AIconGapPx, ASystemWidthPx, ASystemHeightPx, ASystemInsetPx: Integer;
  ARightToLeft: Boolean): TTyCaptionLayout;

const
  { Win32 WM_NCHITTEST result codes, declared platform-neutrally so TyNcHitTest (a pure
    function compiled on EVERY widgetset for headless testing) needn't pull in the Windows
    unit. Values are the canonical winuser.h codes — identical to Windows.HTLEFT.., so on
    Win32 returning these is byte-for-byte the native protocol. See B1 spike note below. }
  TyHTCLIENT      = 1;
  TyHTCAPTION     = 2;
  TyHTLEFT        = 10;
  TyHTRIGHT       = 11;
  TyHTTOP         = 12;
  TyHTTOPLEFT     = 13;
  TyHTTOPRIGHT    = 14;
  TyHTBOTTOM      = 15;
  TyHTBOTTOMLEFT  = 16;
  TyHTBOTTOMRIGHT = 17;
  { Codes we never WANT but must recognise to reject: DefWindowProc derives a caption band
    (and the system-menu / min / max / close hot-spots inside it) from the window STYLES, so a
    custom-frame window that carries WS_CAPTION purely to get Aero Snap (see ApplyThickFrame in
    tyControls.Win32WS) is told its top strip is a caption it does not actually own. Clicking
    such a phantom hot-spot would minimize / maximize / close the window. TyResolveNcHit drops
    every code outside the TyHTLEFT..TyHTBOTTOMRIGHT sizing-frame range for exactly this reason. }
  TyHTSYSMENU     = 3;
  TyHTMINBUTTON   = 8;
  TyHTMAXBUTTON   = 9;
  TyHTCLOSE       = 20;

{ Pure Windows NC hit-test mapper (no window handle -> headless-testable on any platform).
  APt is in WINDOW-relative coords. Within AZone of an edge -> the matching HT* edge/corner
  code; y < ACaptionH and NOT on a resize edge -> TyHTCAPTION (the title-bar drag band); else
  TyHTCLIENT. When not AResizable, no edge code is ever returned (TyHTCAPTION/TyHTCLIENT only),
  so a fixed window keeps its drag band but cannot be resized. A resize edge WINS over the
  caption band (the top border stays grabbable on a captioned window). The Win32 WM_NCHITTEST
  bridge feeds its window-relative cursor point straight through this. }
function TyNcHitTest(const AWinRect: TRect; const APt: TPoint;
  AZone, ACaptionH: Integer; AResizable: Boolean): Integer;
{ Compose the OS's own WM_NCHITTEST answer with the mapper above — the whole hit-test policy of
  the borderless window in one pure function (ADefHit is what DefWindowProc returned).
  DefWindowProc is authoritative for ONE thing only: the real sizing frame it still owns
  (left/right/bottom + corners survive the top-only WM_NCCALCSIZE), because only it knows where
  that frame sits — it reaches into the invisible outer resize margin, which a mapper working
  from the window rect cannot see. Every other answer is ours: HTCLIENT (the whole custom-drawn
  window) and the phantom caption/sysmenu/min/max/close band DefWindowProc infers from
  WS_CAPTION. A MAXIMIZED window drops the frame codes too and hit-tests as caption/client only:
  it has no sizing border, and reporting the title band as HTCAPTION is precisely what makes the
  OS run its "drag a maximized window -> restore it under the cursor and keep dragging" loop. }
function TyResolveNcHit(ADefHit: Integer; const AWinRect: TRect; const APt: TPoint;
  AZone, ACaptionH: Integer; AResizable, AMaximized: Boolean): Integer;
function TyResizeCursor(AHit: TTyBorderHit): TCursor;
function TyMaximizedBounds(const AWorkArea: TRect): TRect;
{ Where a maximized window lands when the pointer tears it loose by its title bar. AMaxBounds is
  its current (maximized) rect, ANormalBounds the size to go back to, ACursor the pointer in
  screen coords. The restored window keeps ANormalBounds' SIZE and is placed so the pointer holds
  the same PROPORTIONAL spot along the title bar (grab a maximized window at 20% of its width and
  the restored one hangs 20% in from its left edge) at the same vertical offset — the native
  Windows/GNOME/KDE behaviour. A degenerate saved size falls back to half the maximized one so the
  window can never restore to nothing. Pure (no handle) -> unit-tested. }
function TyRestoreDragBounds(const AMaxBounds, ANormalBounds: TRect; const ACursor: TPoint): TRect;
function TyRescaleChromeMetric(AValue, AFromPPI, AToPPI: Integer): Integer;
{ a6256. The title bar's height in DEVICE px at APPI. Unlike TyRescaleChromeMetric above --
  which converts a value BETWEEN two PPIs and therefore accumulates when it is fed its own
  output -- this DERIVES the height from PPI-independent inputs, so it is idempotent and a
  monitor round trip is exact. Exported so the contract can be pinned directly; see
  TTitleBarDpiTest in tests/test.form.pas. }
function TyTitleBarDeviceHeight(AForm: TCustomForm; ABar: TTyCustomTitleBar; APPI: Integer): Integer;
{ Shows the image-list messages queued for TTyForms in the designer (tyControls.ImageDraw's
  TyImageListWarningProc, as this unit installs it) now instead of when the application is next
  idle. For the tests. }
procedure TyFlushImageListWarnings;

implementation

uses
  tyControls.Transitions, // TyFormOpacitySetter: the fade keeps a TTyForm's colour key (#452)
  tyControls.ImageDraw,   // TyImageListWarningProc: a TTyForm's design-time message about Images
  tyControls.TabStrip,   // the tab strip's context hit test
  tyControls.StyleModel   // ResolveOverride + TyMergeStyleSet: the ONE StyleOverride parse/merge
  {$IFDEF LCLCOCOA}, CocoaAll{$ENDIF}
  {$IFDEF WINDOWS}, strings{$ENDIF}   // StrComp(PAnsiChar) for the WM_SETTINGCHANGE area check
  ;

type
  TTyTabStripContextAccess = class(TTyCustomTabStrip);

{$IFDEF WINDOWS}
{ ============================================================================
  B1 SPIKE — how TTyForm intercepts WM_NCCALCSIZE / WM_NCHITTEST on LCL-Win32
  ----------------------------------------------------------------------------
  MECHANISM CHOSEN: subclass the HWND via SetWindowLongPtr(Handle, GWLP_WNDPROC, ..)
  after the handle exists, chaining the saved LCL window proc through CallWindowProc.
  Overriding TTyForm.WndProc does NOT work for either message — confirmed by reading
  C:\lazarus\lcl\interfaces\win32\win32callback.inc:

   - Every message enters WindowProc -> TWindowProcHelper.DoWindowProc, which inits
     WinProcess:=True, may DeliverMessage to the LCL control, then — unless the message
     is in a small "respect the LCL result" allow-list (keys / erasebkgnd / setcursor /
     IME / syscommand) — OVERWRITES the result with CallDefaultWindowProc while WinProcess
     stays True (line ~2679-2689).
   - WM_NCHITTEST (line ~2358) does SetLMessageAndParams(LM_NCHITTEST) but leaves
     WinProcess=True and is NOT in the allow-list -> a WndProc override's Result is
     discarded and DefWindowProc's value is returned. Override is futile.
   - WM_NCCALCSIZE is absent from DoWindowProc's case entirely -> PLMsg^.Msg stays
     LM_NULL, it is never delivered to the control (guard at line ~2620), and
     CallDefaultWindowProc returns. The LCL WndProc never even sees it.

  So we must sit IN FRONT of the LCL proc. Because pulling the Windows unit into THIS unit's
  global namespace shadows Types.Rect/Point + Classes.RegisterClass (which the rest of
  Form.pas relies on), the subclass machinery lives in a dedicated {$IFDEF WINDOWS} helper
  unit (tyControls.Win32WS) — the same isolation pattern as tyControls.WindowEffects /
  QtWS / Gtk2WS / Gtk3WS. That helper handles WM_NCCALCSIZE (collapse the non-client area so the client
  fills the whole window while the WS_THICKFRAME sizing border stays hit-testable) +
  WM_NCHITTEST (return TyNcHitTest, the pure mapper that stays HERE next to TyHitTestBorder),
  and chains CallWindowProc(savedProc, ..) for everything else. WS_THICKFRAME — stripped from
  a bsNone form — is re-asserted after the handle exists (DoShow / on Resizable change). The
  install is idempotent + per-handle; the original proc is restored on WM_NCDESTROY. This is
  the standard Chrome/VS Code/WinUI custom-frame route, and mirrors the existing "LCL-Win32
  swallows WM_SETTINGCHANGE in its callback" lesson. ApplyResizeStrategy (below) drives it.
  ============================================================================ }
{$ENDIF}

function TyTitleBarHeightFor(AController: TTyCustomStyleController): Integer;
begin
  Result := TyDensityMetric(AController, TyTitleBarClassicHeight, '--titlebar-height');
end;

function TyHitTestBorder(const AClient: TRect; const APt: TPoint; AZone: Integer): TTyBorderHit;
var
  OnLeft, OnRight, OnTop, OnBottom: Boolean;
begin
  Result := bhNone;
  if AZone <= 0 then
    Exit;
  if (APt.X < AClient.Left) or (APt.X >= AClient.Right) or
     (APt.Y < AClient.Top) or (APt.Y >= AClient.Bottom) then
    Exit;
  OnLeft := APt.X < (AClient.Left + AZone);
  OnRight := APt.X >= (AClient.Right - AZone);
  OnTop := APt.Y < (AClient.Top + AZone);
  OnBottom := APt.Y >= (AClient.Bottom - AZone);
  if OnTop and OnLeft then
    Result := bhTopLeft
  else if OnTop and OnRight then
    Result := bhTopRight
  else if OnBottom and OnLeft then
    Result := bhBottomLeft
  else if OnBottom and OnRight then
    Result := bhBottomRight
  else if OnLeft then
    Result := bhLeft
  else if OnRight then
    Result := bhRight
  else if OnTop then
    Result := bhTop
  else if OnBottom then
    Result := bhBottom
  else
    Result := bhNone;
end;

function TyResizeHitFor(AResizable: Boolean; const AClient: TRect;
  const APt: TPoint; AZone: Integer): TTyBorderHit;
begin
  if not AResizable then
    Result := bhNone
  else
    Result := TyHitTestBorder(AClient, APt, AZone);
end;

function TyResolveCaptionButtons(ABorderIcons: TBorderIcons; AResizable: Boolean): TTyCaptionButtonFlags;
begin
  Result := [];
  if biSystemMenu in ABorderIcons then Include(Result, cbfClose);
  if biMinimize in ABorderIcons then Include(Result, cbfMinimize);
  if (biMaximize in ABorderIcons) and AResizable then Include(Result, cbfMaximize);
end;

function TyOfferedCaptionButtons(ABorderIcons: TBorderIcons;
  AResizable, AEmbedded: Boolean): TTyCaptionButtonFlags;
begin
  Result := TyResolveCaptionButtons(ABorderIcons, AResizable);
  if AEmbedded then Result := Result * [cbfClose];
end;

function TyFormIsDesigning(AForm: TCustomForm): Boolean;
begin
  { Lazarus's docked designer briefly clears csDesigning on the root when parenting
    or resizing it. That form keeps csDesignInstance throughout the update. }
  Result := AForm.ComponentState * [csDesigning, csDesignInstance] <> [];
end;

function TyFormIsEmbedded(AForm: TCustomForm): Boolean;
begin
  Result := (AForm <> nil) and not TyFormIsDesigning(AForm)
    and ((AForm.Parent <> nil) or (AForm.ParentWindow <> 0));
end;

function TyCaptionLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx: Integer; ARightToLeft: Boolean): TTyCaptionLayout;
begin
  Result := TyTitleBarLayoutFor(AShowMin, AShowMax, AShowClose, ABarWidth, ABarHeight,
    AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx, ALeadPadPx, 0, 0, ARightToLeft);
end;

function TyWindowMenuStateFor(ACanMinimize, ACanMaximize, ACanClose,
  AMaximized: Boolean): TTyWindowMenuState;
var
  sizing: Boolean;
begin
  Result := Default(TTyWindowMenuState);
  sizing := ACanMinimize or ACanMaximize or AMaximized;
  Result.RestoreVisible := sizing;
  Result.MinimizeVisible := sizing;
  Result.MaximizeVisible := sizing;
  Result.RestoreEnabled := AMaximized;
  Result.MinimizeEnabled := ACanMinimize;
  Result.MaximizeEnabled := ACanMaximize and not AMaximized;
  Result.CloseVisible := ACanClose;
end;

function TyIsWindowMenuKey(AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := (AKey = VK_SPACE) and (AShift * [ssShift, ssCtrl, ssAlt, ssMeta] = [ssAlt]);
end;

function TyTitleBarLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx, AIconPx, AIconGapPx: Integer; ARightToLeft: Boolean): TTyCaptionLayout;
begin
  Result := TySystemTitleBarLayoutFor(AShowMin, AShowMax, AShowClose, ABarWidth, ABarHeight,
    AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx, ALeadPadPx, AIconPx, AIconGapPx, 0, 0, 0,
    ARightToLeft);
end;

function TySystemCaptionLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx, ASystemWidthPx, ASystemHeightPx, ASystemInsetPx: Integer;
  ARightToLeft: Boolean): TTyCaptionLayout;
begin
  Result := TySystemTitleBarLayoutFor(AShowMin, AShowMax, AShowClose, ABarWidth, ABarHeight,
    AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx, ALeadPadPx, 0, 0, ASystemWidthPx,
    ASystemHeightPx, ASystemInsetPx, ARightToLeft);
end;

function TySystemTitleBarLayoutFor(AShowMin, AShowMax, AShowClose: Boolean;
  ABarWidth, ABarHeight, AButtonWidthPx, AMarginXPx, AMarginYPx, AGapPx,
  ALeadPadPx, AIconPx, AIconGapPx, ASystemWidthPx, ASystemHeightPx, ASystemInsetPx: Integer;
  ARightToLeft: Boolean): TTyCaptionLayout;
var
  n, h, y, x, span, lead, s, m, sy: Integer;
  bar: TRect;

  { One slot, taken off the running x. The cluster PACKS: a hidden button consumes neither a
    slot nor a gap, so hiding the middle one slides the outer two together. }
  function TakeSlot(var AX: Integer): TRect;
  begin
    Dec(AX, AButtonWidthPx);
    Result := Rect(AX, y, AX + AButtonWidthPx, y + h);
    Dec(AX, AGapPx);
  end;

begin
  Result := Default(TTyCaptionLayout);
  h := ABarHeight - 2 * AMarginYPx;   // inset top+bottom by the vertical margin (0 = full height)
  if h < 1 then h := ABarHeight;
  y := AMarginYPx;
  { Always packed left-to-right first, close outermost; the mirror at the bottom turns that into
    the right-to-left picture in one step. }
  x := ABarWidth - AMarginXPx;
  if AShowClose then Result.CloseBtn := TakeSlot(x);
  if AShowMax   then Result.MaxBtn   := TakeSlot(x);
  if AShowMin   then Result.MinBtn   := TakeSlot(x);

  n := Ord(AShowMin) + Ord(AShowMax) + Ord(AShowClose);
  if n = 0 then
    span := 0                          // no buttons -> no reserved strip at all
  else
    // both margins + N buttons + (N-1) gaps: the left margin is the caption's gap before the group
    span := 2 * AMarginXPx + n * AButtonWidthPx + (n - 1) * AGapPx;
  Result.Band := Rect(ABarWidth - span, 0, ABarWidth, ABarHeight);
  { The reading start, in order: the system's button group with a margin either side (when the
    platform draws one), the lead pad, the icon and its gap, then the content zone. With neither
    slot this is the old single statement, to the pixel. }
  lead := ALeadPadPx;
  if ASystemWidthPx > 0 then
  begin
    m := AMarginXPx;
    if m < ASystemInsetPx then m := ASystemInsetPx;
    sy := (ABarHeight - ASystemHeightPx) div 2;
    if sy < 0 then sy := 0;
    Result.SystemButtons := Rect(m, sy, m + ASystemWidthPx, sy + ASystemHeightPx);
    lead := m + ASystemWidthPx + m + ALeadPadPx;
  end;
  if AIconPx > 0 then
  begin
    s := AIconPx;
    if s > ABarHeight then s := ABarHeight;   // never taller than the bar
    if s < 0 then s := 0;
    y := (ABarHeight - s) div 2;
    Result.Icon := Rect(lead, y, lead + s, y + s);
    lead := lead + s + AIconGapPx;
  end;
  Result.Content := Rect(lead, 0, ABarWidth - span, ABarHeight);
  if Result.Content.Right < Result.Content.Left then
    Result.Content.Right := Result.Content.Left;

  { MIRROR once, at the end, through LCL's own five-liner (controls.pp:2966) -- and over EVERY
    rect in the record, so the cluster, the strip it reserves and the zone left for the caption
    cannot end up on different sides of the bar. This one statement is the whole mirror: the
    side, the internal order, the margins and the gaps all follow from it. }
  if ARightToLeft then
  begin
    bar := Rect(0, 0, ABarWidth, 0);
    Result.MinBtn   := BidiFlipRect(Result.MinBtn, bar, True);
    Result.MaxBtn   := BidiFlipRect(Result.MaxBtn, bar, True);
    Result.CloseBtn := BidiFlipRect(Result.CloseBtn, bar, True);
    Result.Band     := BidiFlipRect(Result.Band, bar, True);
    Result.Content  := BidiFlipRect(Result.Content, bar, True);
    if not IsRectEmpty(Result.Icon) then
      Result.Icon   := BidiFlipRect(Result.Icon, bar, True);
    Result.SystemButtons := BidiFlipRect(Result.SystemButtons, bar, True);
  end;
end;

function TyResizeGutterRect(const AClient: TRect; AZone: Integer;
  AResizable, AMaximized, ANeedsGutter: Boolean): TRect;
begin
  Result := AClient;
  if ANeedsGutter and AResizable and not AMaximized then
  begin
    Inc(Result.Left, AZone);
    Inc(Result.Top, AZone);
    Dec(Result.Right, AZone);
    Dec(Result.Bottom, AZone);
    // A tiny client must not invert: clamp the far edges to the near ones.
    if Result.Right < Result.Left then Result.Right := Result.Left;
    if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
  end;
end;

function TyEdgeZoneEffect(AZone: Integer; AMode: TTyEdgeZoneMode): TTyEdgeZoneEffect;
begin
  Result := Default(TTyEdgeZoneEffect);
  { The edges are the widgetset's whenever it keeps a zone at all -- also while none is wanted
    (maximized, fixed): the client's own edges are never for resizing then either. }
  Result.ByWidgetset := AMode <> ezmNone;
  Result.Gutter := (AZone > 0) and (AMode = ezmNone);
  if (AZone > 0) and (AMode = ezmOutsideClient) then
    Result.ClientInset := AZone;
end;

function TyResizeEdgeZone(AZone: Integer; AResizable, AMaximized, ARolledUp, AFullScreen: Boolean): Integer;
begin
  if AResizable and not (AMaximized or ARolledUp or AFullScreen) and (AZone > 0) then
    Result := AZone
  else
    Result := 0;
end;

function TyFormEdgeZone(AZone: Integer; AResizable, AMaximized, ARolledUp, AFullScreen,
  AEmbedded: Boolean): Integer;
begin
  if AEmbedded then
    Result := 0
  else
    Result := TyResizeEdgeZone(AZone, AResizable, AMaximized, ARolledUp, AFullScreen);
end;

function TyBorderHitEdges(AHit: TTyBorderHit): TTyWindowEdges;
begin
  case AHit of
    bhLeft: Result := [tweLeft];
    bhTop: Result := [tweTop];
    bhRight: Result := [tweRight];
    bhBottom: Result := [tweBottom];
    bhTopLeft: Result := [tweTop, tweLeft];
    bhTopRight: Result := [tweTop, tweRight];
    bhBottomLeft: Result := [tweBottom, tweLeft];
    bhBottomRight: Result := [tweBottom, tweRight];
  else
    Result := [];
  end;
end;

function TyEdgeResizeBounds(const AStart: TRect; AHit: TTyBorderHit; ADX, ADY,
  AMinWidth, AMinHeight: Integer): TRect;
var
  edges: TTyWindowEdges;
begin
  Result := AStart;
  edges := TyBorderHitEdges(AHit);
  if tweLeft in edges then Inc(Result.Left, ADX);
  if tweRight in edges then Inc(Result.Right, ADX);
  if tweTop in edges then Inc(Result.Top, ADY);
  if tweBottom in edges then Inc(Result.Bottom, ADY);
  if Result.Right - Result.Left < AMinWidth then
  begin
    if tweLeft in edges then
      Result.Left := Result.Right - AMinWidth
    else
      Result.Right := Result.Left + AMinWidth;
  end;
  if Result.Bottom - Result.Top < AMinHeight then
  begin
    if tweTop in edges then
      Result.Top := Result.Bottom - AMinHeight
    else
      Result.Bottom := Result.Top + AMinHeight;
  end;
end;

function TyEdgePassthrough(const ASurface: TRect; const APt: TPoint;
  AZone: Integer; AEnabled: Boolean): Boolean;
begin
  // The form's own mapper asks the same function, so the two agree on every pixel.
  Result := AEnabled and (TyHitTestBorder(ASurface, APt, AZone) <> bhNone);
end;

function TyNcHitTest(const AWinRect: TRect; const APt: TPoint;
  AZone, ACaptionH: Integer; AResizable: Boolean): Integer;
var
  Hit: TTyBorderHit;
begin
  // Edge zones first (the top edge must win over the caption band). TyResizeHitFor folds in
  // the Resizable gate, so a fixed window never yields an edge/corner code.
  Hit := TyResizeHitFor(AResizable, AWinRect, APt, AZone);
  case Hit of
    bhLeft:        Exit(TyHTLEFT);
    bhRight:       Exit(TyHTRIGHT);
    bhTop:         Exit(TyHTTOP);
    bhBottom:      Exit(TyHTBOTTOM);
    bhTopLeft:     Exit(TyHTTOPLEFT);
    bhTopRight:    Exit(TyHTTOPRIGHT);
    bhBottomLeft:  Exit(TyHTBOTTOMLEFT);
    bhBottomRight: Exit(TyHTBOTTOMRIGHT);
  end;
  // Not on a resize edge: the title-bar drag band (when a bar is associated -> ACaptionH>0),
  // else plain client. APt is window-relative, so the band is [AWinRect.Top .. +ACaptionH).
  if (ACaptionH > 0) and (APt.Y >= AWinRect.Top) and (APt.Y < AWinRect.Top + ACaptionH) then
    Result := TyHTCAPTION
  else
    Result := TyHTCLIENT;
end;

function TyResolveNcHit(ADefHit: Integer; const AWinRect: TRect; const APt: TPoint;
  AZone, ACaptionH: Integer; AResizable, AMaximized: Boolean): Integer;
var
  Sizable: Boolean;
begin
  // A maximized window has no sizing border (and a fixed one never had any), so in both cases
  // the OS's frame codes are dropped and the mapper runs with resizing off — leaving the caption
  // band and plain client, which is exactly what a maximized/fixed window should report.
  Sizable := AResizable and not AMaximized;
  if Sizable and (ADefHit >= TyHTLEFT) and (ADefHit <= TyHTBOTTOMRIGHT) then
    Exit(ADefHit);
  Result := TyNcHitTest(AWinRect, APt, AZone, ACaptionH, Sizable);
end;

function TyResizeCursor(AHit: TTyBorderHit): TCursor;
begin
  case AHit of
    bhLeft, bhRight: Result := crSizeWE;
    bhTop, bhBottom: Result := crSizeNS;
    bhTopLeft, bhBottomRight: Result := crSizeNWSE;
    bhTopRight, bhBottomLeft: Result := crSizeNESW;
  else
    Result := crDefault;
  end;
end;

function TyMaximizedBounds(const AWorkArea: TRect): TRect;
begin
  Result.Left := AWorkArea.Left;
  Result.Top := AWorkArea.Top;
  Result.Right := AWorkArea.Right;
  Result.Bottom := AWorkArea.Bottom;
end;

function TyRestoreDragBounds(const AMaxBounds, ANormalBounds: TRect; const ACursor: TPoint): TRect;
var
  W, H, MaxW, GripX: Integer;
begin
  W := ANormalBounds.Right - ANormalBounds.Left;
  H := ANormalBounds.Bottom - ANormalBounds.Top;
  MaxW := AMaxBounds.Right - AMaxBounds.Left;
  // No usable saved size (never maximized through the engine, or a zeroed rect): half the
  // maximized window is a sane, always-visible fallback.
  if W <= 0 then W := MaxW div 2;
  if H <= 0 then H := (AMaxBounds.Bottom - AMaxBounds.Top) div 2;
  if MaxW > 0 then
    GripX := ((ACursor.X - AMaxBounds.Left) * W) div MaxW
  else
    GripX := W div 2;   // degenerate maximized rect: centre the window on the pointer
  // Keep the pointer INSIDE the restored window even if it sat outside the maximized rect.
  if GripX < 0 then GripX := 0;
  if GripX > W then GripX := W;
  Result.Left := ACursor.X - GripX;
  // Vertically the pointer keeps its offset from the top edge, so it stays on the title bar:
  // the restored top is simply the maximized top.
  Result.Top := AMaxBounds.Top;
  Result.Right := Result.Left + W;
  Result.Bottom := Result.Top + H;
end;

function TyRescaleChromeMetric(AValue, AFromPPI, AToPPI: Integer): Integer;
begin
  if AFromPPI <= 0 then
  begin
    Result := AValue;
    Exit;
  end;
  Result := (AValue * AToPPI + AFromPPI div 2) div AFromPPI;
end;

function TyTitleBarDeviceHeight(AForm: TCustomForm; ABar: TTyCustomTitleBar; APPI: Integer): Integer;
{ a6256. The title bar's height in DEVICE px at APPI, derived from PPI-independent inputs
  only: either the height the host pinned (remembered as logical px) or the active theme's
  --titlebar-height under the current density. Because the answer is a pure function of
  (pin-or-metric, APPI), applying it twice is the same as applying it once and 96->250->96
  lands back on the 96 value exactly. That is the whole cure for "the layout is broken
  forever": nothing accumulates. }
var logical: Integer;
begin
  logical := 0;
  if (AForm is TTyForm) and TTyForm(AForm).FTitleHeightExplicit then
    logical := TTyForm(AForm).FTitleHeightLogical;
  if logical <= 0 then
    logical := TyTitleBarHeightFor(ABar.ActiveController);
  if APPI <= 0 then APPI := 96;
  Result := MulDiv(logical, APPI, 96);
end;

{ TTyCaptionButton }

procedure TTyCaptionButton.SetKind(AValue: TTyCaptionButtonKind);
begin
  // NB: do NOT early-exit on FKind = AValue. cbkClose is the enum default (0), so the close
  // button (created then set to cbkClose) would otherwise never sync StyleClass to 'close' —
  // leaving `TyCaptionButton.close { }` rules (e.g. XP's red close) unmatched. StyleClass has
  // its own no-op guard, so re-assigning the same value is cheap.
  FKind := AValue;
  StyleClass := KindVariant;
  Invalidate;
end;

function TTyCaptionButton.GetStyleTypeKey: string;
begin
  Result := 'TyCaptionButton';
end;

function TTyCaptionButton.KindVariant: string;
begin
  case FKind of
    cbkClose: Result := 'close';
    cbkMin: Result := 'min';
    cbkMax: Result := 'max';
    cbkRestore: Result := 'restore';
  end;
end;

function TTyCaptionButton.KindGlyph: TTyGlyphKind;
begin
  case FKind of
    cbkClose: Result := tgClose;
    cbkMin: Result := tgMinimize;
    cbkMax: Result := tgMaximize;
    cbkRestore: Result := tgRestore;
  end;
end;

function TTyCaptionButton.KindGlyphToken: string;
begin
  case FKind of
    cbkClose: Result := '--glyph-close';
    cbkMin: Result := '--glyph-minimize';
    cbkMax: Result := '--glyph-maximize';
    cbkRestore: Result := '--glyph-restore';
  else Result := '';
  end;
end;

procedure TTyCaptionButton.SetShowGlyphOnHoverOnly(AValue: Boolean);
begin
  if FShowGlyphOnHoverOnly = AValue then
    Exit;
  FShowGlyphOnHoverOnly := AValue;
  Invalidate;
end;

procedure TTyCaptionButton.Click;
begin
  { #328: the bar may sit on another form since its last layout -- a panel holding it moved, and
    no notification of the LCL's reaches a control when one of its ancestors is given a new
    parent (only its windows are made again, and only where there are windows). The bar finds
    its form first, so the click is that form's and never the one the bar came from. }
  if Parent is TTyCustomTitleBar then TTyCustomTitleBar(Parent).UpdateBarHost;
  inherited Click;
end;

procedure TTyCaptionButton.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  R, GlyphRect: TRect;
  GlyphSize: Integer;
  CX, CY: Integer;
  DrawGlyph: Boolean;
begin
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    DrawFrame(P, R, S);
    { Determine whether glyph should be drawn }
    if FShowGlyphOnHoverOnly then
      DrawGlyph := FHover or FPressed
    else
      DrawGlyph := True;
    if DrawGlyph then
    begin
      // DrawGlyph insets ~4 logical px per side, so the glyph box must be that much
      // larger than the desired stroke extent or the icon collapses to a few pixels.
      // Density axis: classic keeps the bespoke 18 logical px (byte-identical); modern reads
      // --icon-size (20) so the caption glyphs match the roomier modern chrome. Gated on density
      // because the classic theme DEFINES --icon-size:16 -- reading the token unconditionally would
      // shrink the classic caption glyph from 18 to 16 (a drift). 20 keeps a healthy margin over
      // DrawGlyph's ~4px/side inset floor.
      if ActiveController.Density = tdModern then
        GlyphSize := P.Scale(TyDensityMetric(ActiveController, 18, '--icon-size'))
      else
        GlyphSize := P.Scale(18);
      CX := R.Left + (R.Right - R.Left - GlyphSize) div 2;
      CY := R.Top + (R.Bottom - R.Top - GlyphSize) div 2;
      GlyphRect := Rect(CX, CY, CX + GlyphSize, CY + GlyphSize);
      // v3/C5: the caption glyph is theme-overridable with an icon-font codepoint.
      TyDrawGlyph(P, ActiveController, GlyphRect, KindGlyphToken, KindGlyph, S.TextColor, 1);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCaptionButton.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

{ TTyCustomTitleBar }

constructor TTyCustomTitleBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // Act as a real container: the designer drops controls INTO the bar (a menubar,
  // a button, …) instead of as siblings, and they lay out in the content zone that
  // AdjustClientRect carves out (left pad .. start of the caption buttons).
  ControlStyle := ControlStyle + [csAcceptsControls];
  FButtonWidth := TyTitleButtonWidth;
  FButtonWidthPPI := 96;   // a6256: the un-pinned default is a LOGICAL constant
  FParentCaption := True;  // #485: the form's Caption until the bar gets one of its own
  FTitleAlignment := taLeftJustify;
  // A title bar belongs at the top of the window by default. (The streaming default stays
  // alNone, so existing .lfm files keep writing `Align = alTop` explicitly — no change for
  // them — but a freshly dropped/created bar now snaps to the top strip on its own.)
  Align := alTop;
  // Height follows the density axis: classic 32 (byte-identical); modern --titlebar-height when a
  // modern controller is already active at construction. Streamed forms associate the controller AFTER
  // this ctor, so TTyForm.ApplyChromeTheme re-derives the bar height once its controller is applied.
  { All switched on and all offered: the buttons are created visible below, so this state and
    theirs agree without a visibility pass. }
  FShowMinimize := True;
  FShowMaximize := True;
  FShowClose := True;
  FOffered := [cbfMinimize, cbfMaximize, cbfClose];
  FIcon := TIcon.Create;
  FAutoSecondary := True;
  FIcon.OnChange := @IconChanged;
  FMacTrafficLights := True;
  SetBounds(0, 0, 200, TyTitleBarHeightFor(ActiveController));
  { csNoDesignVisible on each: the designer still draws a control whose Visible is False unless
    it opts out, and a switched-off button left on screen covers the one that moved into its
    slot (#105). Set before any Visible change -- the designer re-reads it only on one. }
  FMinButton := TTyCaptionButton.Create(Self);
  FMinButton.ControlStyle := FMinButton.ControlStyle + [csNoDesignVisible];
  FMinButton.Kind := cbkMin;
  FMinButton.Parent := Self;
  FMaxButton := TTyCaptionButton.Create(Self);
  FMaxButton.ControlStyle := FMaxButton.ControlStyle + [csNoDesignVisible];
  FMaxButton.Kind := cbkMax;
  FMaxButton.Parent := Self;
  FCloseButton := TTyCaptionButton.Create(Self);
  FCloseButton.ControlStyle := FCloseButton.ControlStyle + [csNoDesignVisible];
  FCloseButton.Kind := cbkClose;
  FCloseButton.Parent := Self;
  LayoutButtons;
  { If the owner form auto-assigned this bar during InsertComponent (which fires
    BEFORE this ctor body, so the buttons were nil then), wire them now that they
    exist. The TTyForm-side method is design-time/nil guarded. }
  if (AOwner is TTyForm) and (TTyForm(AOwner).TitleBar = Self) then
    TTyForm(AOwner).WireTitleBarButtons;
end;

destructor TTyCustomTitleBar.Destroy;
begin
  UpdateBarHost;   // csDestroying unregisters this bar before the children go
  FreeAndNil(FWindowMenu);
  inherited Destroy;
  FreeAndNil(FIcon);   // after inherited: a late paint during teardown still finds it
  FreeAndNil(FIconCache);
end;

function TTyCustomTitleBar.GetStyleTypeKey: string;
begin
  Result := 'TyTitleBar';
end;

{ The engine belongs to the form. Only the primary stores a pointer to it.
  Resolve through the nearest form, including when a bar is inside a frame. }
function TTyCustomTitleBar.ActionBar: TTyCustomTitleBar;
var
  host, primaryHost: TCustomForm;
  primary: TTyCustomTitleBar;
begin
  Result := Self;
  if not FAutoSecondary or (FPrimaryForm <> nil) then Exit;
  host := GetParentForm(Self, False);
  if not (host is TTyForm) or (csDestroying in host.ComponentState) then Exit;
  primary := TTyForm(host).TitleBar;
  if (primary = nil) or (csDestroying in primary.ComponentState) then Exit;
  // A containing panel can move before its bars get their next layout pass.
  primaryHost := GetParentForm(primary, False);
  if (primaryHost = nil) or (primaryHost = host) then Result := primary;
end;

function TTyCustomTitleBar.GetSecondary: Boolean;
begin
  Result := ActionBar <> Self;
end;

function TTyCustomTitleBar.InDesigner: Boolean;
var
  host: TCustomForm;
begin
  host := GetParentForm(Self, False);
  Result := (csDesigning in ComponentState) or ((host <> nil)
    and (host.ComponentState * [csDesigning, csDesignInstance] <> []));
end;

function TTyCustomTitleBar.ActionEngine: TTyChromeEngine;
begin
  Result := ActionBar.FEngine;
  if (Result <> nil) and (InDesigner or (csDestroying in ComponentState)
    or ((Parent <> nil) and (GetParentForm(Self, False) <> Result.Form))) then
    Result := nil;
end;

procedure TTyCustomTitleBar.SetAutoSecondary(AValue: Boolean);
begin
  if FAutoSecondary = AValue then Exit;
  FAutoSecondary := AValue;
  if FBarHost <> nil then FBarHost.SyncTitleBars;
end;

procedure TTyCustomTitleBar.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  UpdateBarHost;
end;

procedure TTyCustomTitleBar.Loaded;
begin
  inherited Loaded;
  UpdateBarHost;
end;

{ Keep a list of just the caption bars to notify on association, height
  and icon changes. A parent change can also be higher up the tree. }
procedure TTyCustomTitleBar.UpdateBarHost;
var
  host: TCustomForm;
  prev, next: TTyForm;
  moved: Boolean;
begin
  next := nil;
  moved := False;
  if not (csDestroying in ComponentState) then
  begin
    host := GetParentForm(Self, False);
    // A nil host can be temporary during streaming, designer switches or a move.
    if (host <> nil) and (FPrimaryForm <> nil) and (FPrimaryForm <> host) then
    begin
      FPrimaryForm.TitleBar := nil;
      moved := True;
    end;
    if (host is TTyForm) and not (csDestroying in host.ComponentState) then
      next := TTyForm(host);
  end;
  { #328: a window's bar that moved to a form without one is that form's bar now -- its buttons
    act on the window they are in. (A form that has a bar keeps it; this one is then a secondary
    there, or independent.) Its UpdateBarHost, from SetTitleBar, moves the host. }
  if moved and (next <> nil) and (next.TitleBar = nil) and not InDesigner
     and not (csLoading in next.ComponentState) then
  begin
    next.TitleBar := Self;
    Exit;
  end;
  prev := FBarHost;
  if prev = next then Exit;
  FBarHost := next;
  if prev <> nil then prev.FBars.Remove(Self);
  if next <> nil then
  begin
    if next.FBars = nil then next.FBars := TFPList.Create;
    next.FBars.Add(Self);
  end;
  if prev <> nil then prev.SyncTitleBars;
  if next <> nil then next.SyncTitleBars
  else if not (csDestroying in ComponentState) then ApplyButtonVisibility;
end;

procedure TTyForm.DetachTitleBars;
var
  i: Integer;
begin
  if FBars = nil then Exit;
  for i := 0 to FBars.Count - 1 do
    TTyCustomTitleBar(FBars[i]).FBarHost := nil;
  FreeAndNil(FBars);
end;

procedure TTyForm.SyncTitleBars;
var
  i: Integer;
  bar: TTyCustomTitleBar;
begin
  if (FBars = nil) or FSyncingBars or (csDestroying in ComponentState) then Exit;
  FSyncingBars := True;
  try
    for i := FBars.Count - 1 downto 0 do
    begin
      bar := TTyCustomTitleBar(FBars[i]);
      if csDestroying in bar.ComponentState then Continue;
      bar.ApplyButtonVisibility;
      if (bar.FLocalSystemSlot.Width > 0) or ((FTitleBar <> nil)
        and FTitleBar.UsesSystemButtons) then bar.LayoutButtons;
      if bar.Secondary and (FTitleBar <> nil) and not bar.InDesigner
        and not (csLoading in ComponentState) then
      begin
        bar.Height := FTitleBar.Height;
        if FController <> nil then bar.Controller := FController;
      end;
    end;
  finally
    FSyncingBars := False;
  end;
end;

{ Keep the native cluster at the window's leading corner even when its
  primary bar lives in the right pane. Hidden peers still count: collapsing
  the left pane must never change the window's choice of layout. }
function TTyForm.SplitSystemSlot(out Slot: TRect): Boolean;
var
  i, x, y: Integer;
  g: TTySystemButtonGroup;
begin
  Result := False;
  if (FTitleBar = nil) or (FBars = nil) or (FBars.Count < 2)
    or (FTitleBar.FBarHost <> Self) or not FTitleBar.UsesSystemButtons then Exit;
  g := FTitleBar.FSystemGroup;
  if (g.Size.cx <= 0) or (g.Size.cy <= 0) then Exit;
  for i := 0 to FBars.Count - 1 do
    if TTyCustomTitleBar(FBars[i]).Secondary then
    begin
      x := g.Inset;
      if x < FTitleBar.CapMarginPx then x := FTitleBar.CapMarginPx;
      y := (FTitleBar.Height - g.Size.cy) div 2;
      if y < 0 then y := 0;
      Slot := Rect(x, y, x + g.Size.cx, y + g.Size.cy);
      Exit(True);
    end;
end;

function TTyCustomTitleBar.FormOrigin: TPoint;
var
  c: TControl;
begin
  Result := Point(0, 0);
  c := Self;
  while (c <> nil) and not (c is TCustomForm) do
  begin
    Inc(Result.X, c.Left);
    Inc(Result.Y, c.Top);
    c := c.Parent;
  end;
end;

function TTyCustomTitleBar.OnTopEdge(Y: Integer): Boolean;
var
  e: TTyChromeEngine;
begin
  e := ActionEngine;
  Result := (e <> nil) and e.FormResizable and not e.Maximized;
  if not Result then Exit;
  Inc(Y, FormOrigin.Y);
  Result := (Y >= 0) and (Y < e.BorderZonePx);
end;

procedure TTyCustomTitleBar.SetShowIcon(AValue: Boolean);
begin
  if FShowIcon = AValue then Exit;
  FShowIcon := AValue;
  { The content zone moved: the aligned children follow it through AdjustClientRect, which
    only runs on a realign; the caption follows it on the repaint. }
  ReAlign;
  Invalidate;
end;

procedure TTyCustomTitleBar.SetIcon(AValue: TIcon);
begin
  if AValue = nil then
    FIcon.Clear
  else
    FIcon.Assign(AValue);   // OnChange repaints
end;

procedure TTyCustomTitleBar.IconChanged(Sender: TObject);
begin
  Inc(FIconVersion);
  if FShowIcon then Invalidate;
end;

procedure TTyCustomTitleBar.HostIconChanged;
begin
  { Only the fallbacks changed; a bar with its own Icon draws the same picture, but the
    version is cheap and the next paint simply finds the cache still keyed to its own Icon. }
  Inc(FIconVersion);
  if FShowIcon and FIcon.Empty then Invalidate;
end;

function TTyCustomTitleBar.IsIconStored: Boolean;
begin
  Result := (FIcon <> nil) and not FIcon.Empty;
end;

function TTyCustomTitleBar.IconSizePx: Integer;
begin
  Result := MulDiv(ActiveController.Metric(TyTitleBarIconSizeVar, TyTitleBarIconSizeDef),
    Font.PixelsPerInch, 96);
end;

function TTyCustomTitleBar.IconGapPx: Integer;
begin
  Result := MulDiv(ActiveController.Metric(TyTitleBarIconGapVar, TyTitleBarIconGapDef),
    Font.PixelsPerInch, 96);
end;

procedure TTyCustomTitleBar.SetCaption(const AValue: TCaption);
begin
  { #485: a Caption set here is the bar's own, even an empty one or one equal to the form's --
    as a Font set on a control is its own. }
  if (FCaption = AValue) and not FParentCaption then
    Exit;
  FParentCaption := False;
  FCaption := AValue;
  Invalidate;
end;

function TTyCustomTitleBar.GetCaption: TCaption;
begin
  if FParentCaption and (FPrimaryForm <> nil) then
    Result := FPrimaryForm.Caption
  else
    Result := FCaption;
end;

procedure TTyCustomTitleBar.SetParentCaption(AValue: Boolean);
begin
  if FParentCaption = AValue then Exit;
  FParentCaption := AValue;
  Invalidate;
end;

function TTyCustomTitleBar.IsCaptionStored: Boolean;
begin
  Result := not FParentCaption;
end;

function TTyCustomTitleBar.IsParentCaptionStored: Boolean;
begin
  { A Caption of its own reads back with ParentCaption False (SetCaption), so the switch is
    written only when there is no text to say it: a form saved before the switch existed and
    saved again is byte for byte the same. }
  Result := (not FParentCaption) and (FCaption = '');
end;

procedure TTyCustomTitleBar.HostCaptionChanged;
begin
  if FParentCaption then Invalidate;
end;

procedure TTyCustomTitleBar.SetButtonWidth(AValue: Integer);
begin
  { 3.0.0..3.0.3 wrote the starting 46 into every form; read back, it is not a pin. }
  if (csLoading in ComponentState) and (AValue = TyTitleButtonWidth) and not FButtonWidthExplicit then
  begin
    FButtonWidth := AValue;
    Exit;
  end;
  FButtonWidthExplicit := True;   // an explicit set pins the width, overriding the theme metric
  { a6256: stamp the PPI the pin was taken at, so a later monitor change can derive from
    (value, PPI) instead of multiplying the field. Stamped even when the value is unchanged
    -- re-pinning the same number on a different monitor is a legitimate re-anchor. }
  FButtonWidthPPI := Font.PixelsPerInch;
  if FButtonWidthPPI <= 0 then FButtonWidthPPI := 96;
  if FButtonWidth = AValue then
    Exit;
  FButtonWidth := AValue;
  LayoutButtons;
  Invalidate;
end;

procedure TTyCustomTitleBar.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  Filer.DefineProperty('ButtonWidthPinned', @ReadButtonWidthPinned, @WriteButtonWidthPinned,
    FButtonWidthExplicit and (FButtonWidth = TyTitleButtonWidth));
end;

procedure TTyCustomTitleBar.ReadButtonWidthPinned(Reader: TReader);
begin
  if not Reader.ReadBoolean then Exit;
  FButtonWidthExplicit := True;      // read after ButtonWidth, which let the 46 through unpinned
  SetButtonWidth(FButtonWidth);      // the pin, with its PPI stamp
end;

procedure TTyCustomTitleBar.WriteButtonWidthPinned(Writer: TWriter);
begin
  Writer.WriteBoolean(True);
end;

function TTyCustomTitleBar.EffectiveButtonWidthPx: Integer;
begin
  if FButtonWidthPPI <= 0 then
    FButtonWidthPPI := 96;   // a pin taken before the stamp existed reads as logical px
  if FButtonWidthExplicit then
    { a6256: derive from the pinned (width @ PPI) pair. At the PPI it was pinned at this is
      the identity -- so ButtonWidth := 50 still measures exactly 50 -- and on another
      monitor it scales once, from the pin, never from the last scaled value. }
    Result := MulDiv(FButtonWidth, Font.PixelsPerInch, FButtonWidthPPI)
  else
    // Theme-driven default: --caption-button-width is logical px; scale to the current PPI. A skin
    // (e.g. classic's small Win9x caption buttons) sets it; unset falls back to TyTitleButtonWidth.
    Result := MulDiv(ActiveController.Metric('--caption-button-width', TyTitleButtonWidth),
                     Font.PixelsPerInch, 96);
end;

procedure TTyCustomTitleBar.SetTitleAlignment(AValue: TAlignment);
begin
  if FTitleAlignment = AValue then
    Exit;
  FTitleAlignment := AValue;
  Invalidate;
end;

{ The getters answer with the SWITCH, not with the button on screen. A button the window does
  not offer is hidden while its switch stays True; echoing the visibility instead would make the
  switch read False, the .lfm would save that False, and offering the button again later would
  find it still hidden by a switch nobody set. }
function TTyCustomTitleBar.GetShowMinimize: Boolean;
begin Result := FShowMinimize; end;

function TTyCustomTitleBar.GetShowMaximize: Boolean;
begin Result := FShowMaximize; end;

function TTyCustomTitleBar.GetShowClose: Boolean;
begin Result := FShowClose; end;

procedure TTyCustomTitleBar.SetShowMinimize(AValue: Boolean);
begin
  if FShowMinimize = AValue then Exit;
  FShowMinimize := AValue;
  ApplyButtonVisibility;
  { The window's own button greys with this switch (TTyForm.WindowFrame). }
  if (FEngine <> nil) and (FEngine.Form is TTyForm) then
    TTyForm(FEngine.Form).ApplyWindowFrame;
end;

procedure TTyCustomTitleBar.SetShowMaximize(AValue: Boolean);
begin
  if FShowMaximize = AValue then Exit;
  FShowMaximize := AValue;
  ApplyButtonVisibility;
  { This switch feeds the window's WS_MAXIMIZEBOX (TTyForm.CanMaximize), so a flip at run time
    refreshes the native NC strategy. FEngine is nil while streaming and at design time; the
    first show applies the strategy then, with the streamed value. }
  if (FEngine <> nil) and (FEngine.Form is TTyForm) then
    TTyForm(FEngine.Form).ApplyResizeStrategy;
end;

procedure TTyCustomTitleBar.SetShowClose(AValue: Boolean);
begin
  if FShowClose = AValue then Exit;
  FShowClose := AValue;
  ApplyButtonVisibility;
  { The window's own button greys with this switch (TTyForm.WindowFrame). }
  if (FEngine <> nil) and (FEngine.Form is TTyForm) then
    TTyForm(FEngine.Form).ApplyWindowFrame;
end;

procedure TTyCustomTitleBar.SetOfferedButtons(AValue: TTyCaptionButtonFlags);
begin
  if FOffered = AValue then Exit;
  FOffered := AValue;
  ApplyButtonVisibility;
end;

{ Whether the window wants this button: the bar's switch AND the window offering it. }
function TTyCustomTitleBar.WantsButton(AFlag: TTyCaptionButtonFlag): Boolean;
begin
  case AFlag of
    cbfMinimize: Result := FShowMinimize;
    cbfMaximize: Result := FShowMaximize;
  else
    Result := FShowClose;
  end;
  Result := Result and (AFlag in FOffered);
end;

{ The window's own buttons stand in for this bar's: the platform draws them, the developer has
  not switched them off, and this is the bar of a live TTyForm -- FEngine is set only while one
  is associated and armed, which never happens at design time. }
function TTyCustomTitleBar.UsesSystemButtons: Boolean;
begin
  { #314: not on an embedded form -- the window's buttons are the host's. }
  Result := FMacTrafficLights and (FEngine <> nil) and (FEngine.Form is TTyForm)
    and not FEngine.FormEmbedded and (ftrSystemButtons in TyFrameTraits);
end;

{ Re-read the window's button group and give our buttons, the slot and the host's children
  their places again. Called whenever the answer may have changed: the bar is (un)associated,
  the switch flips, or the form applies a frame. Off macOS it finds nothing to do and costs one
  visibility pass. }
procedure TTyCustomTitleBar.SyncSystemButtons;
var
  group: TTySystemButtonGroup;
  regrouped: Boolean;   { not "changed": that name is already taken up the inheritance chain }
begin
  if UsesSystemButtons then
    group := TySystemButtonGroup(FEngine.Form)
  else
    group := Default(TTySystemButtonGroup);
  ApplyButtonVisibility;
  regrouped := (group.Size.cx <> FSystemGroup.Size.cx) or (group.Size.cy <> FSystemGroup.Size.cy)
    or (group.Inset <> FSystemGroup.Inset);
  if regrouped then
  begin
    FSystemGroup := group;
    ReAlign;       // the host's children start after the slot (AdjustClientRect)
    Invalidate;    // and so does the caption
  end;
  if regrouped or UsesSystemButtons then
    LayoutButtons;   // which also puts the system's buttons into the slot
  if regrouped and (FBarHost <> nil) then FBarHost.SyncTitleBars;
end;

procedure TTyCustomTitleBar.SetMacTrafficLights(AValue: Boolean);
begin
  if FMacTrafficLights = AValue then Exit;
  FMacTrafficLights := AValue;
  { On a live TTyForm the window shows or hides its own buttons, and the form then re-syncs
    this bar; anywhere else there is only the bar. }
  if (FEngine <> nil) and (FEngine.Form is TTyForm) then
    TTyForm(FEngine.Form).ApplyWindowFrame
  else
    SyncSystemButtons;
end;

{ visible = switch AND offered, for each button; the cluster is re-laid only when something
  actually changed (a re-sync with the same answer must not cost a layout pass). }
procedure TTyCustomTitleBar.ApplyButtonVisibility;
var
  touched: Boolean;   { not "changed": that name is already taken up the inheritance chain }
  hideCluster: Boolean;

  procedure Put(ABtn: TTyCaptionButton; AWanted: Boolean);
  begin
    if ABtn = nil then Exit;
    if ABtn.Visible = AWanted then Exit;
    ABtn.Visible := AWanted;
    touched := True;
  end;

begin
  touched := False;
  { The window's own buttons stand in for all three of ours when it draws them. }
  hideCluster := Secondary or UsesSystemButtons;
  Put(FMinButton,   WantsButton(cbfMinimize) and not hideCluster);
  Put(FMaxButton,   WantsButton(cbfMaximize) and not hideCluster);
  Put(FCloseButton, WantsButton(cbfClose) and not hideCluster);
  if touched then LayoutButtons;
end;

function TTyCustomTitleBar.CapMarginPx: Integer;
begin
  Result := MulDiv(ActiveController.Metric('--caption-button-margin', 0), Font.PixelsPerInch, 96);
end;

function TTyCustomTitleBar.CapMarginYPx: Integer;
{ Vertical (top/bottom) inset. --caption-button-margin-y if set, else the uniform margin. }
var my: Integer;
begin
  my := ActiveController.Metric('--caption-button-margin-y', -1);
  if my < 0 then my := ActiveController.Metric('--caption-button-margin', 0);
  Result := MulDiv(my, Font.PixelsPerInch, 96);
end;

function TTyCustomTitleBar.CapGapPx: Integer;
begin
  Result := MulDiv(ActiveController.Metric('--caption-button-gap', 0), Font.PixelsPerInch, 96);
end;

function TTyCustomTitleBar.RightInset: Integer;
begin
  { The cluster's width, taken from the band the layout reserved -- not restated here. That
    restatement was the second, independent claim about the caption buttons' x, and it is what
    made a mirror a two-place change. }
  with CaptionLayout.Band do Result := Right - Left;
end;

function TTyCustomTitleBar.LeftInsetPx: Integer;
begin
  Result := MulDiv(ActiveController.Metric('--titlebar-padding', TyTitleBarPad), Font.PixelsPerInch, 96);
end;

function TTyCustomTitleBar.CaptionLayoutAt(AWidth, AHeight: Integer): TTyCaptionLayout;
var
  sMin, sMax, sClose: Boolean;
  iconPx, gapPx, inset: Integer;
  slot, overlap: TRect;
  org: TPoint;
begin
  { The ctor sets the bar's bounds BEFORE it builds the three buttons, so this can be reached
    with all of them still nil -- reserve nothing then, exactly as the VisibleButtonCount rule
    this replaced did. (GetShowMinimize & co. answer True for a nil button, which is right for
    the published property and wrong here.) }
  sMin := False; sMax := False; sClose := False;
  if (FMinButton <> nil) and (FMaxButton <> nil) and (FCloseButton <> nil) then
  begin
    sMin := FMinButton.Visible;
    sMax := FMaxButton.Visible;
    sClose := FCloseButton.Visible;
  end;
  { #9. No icon -> 0/0, which is TyCaptionLayoutFor exactly: ShowIcon = False lays the bar out
    as it always was. The slot is reserved whether or not an icon resolves, so the layout never
    jumps with the image. }
  iconPx := 0; gapPx := 0;
  if FShowIcon then
  begin
    iconPx := IconSizePx;
    gapPx := IconGapPx;
  end;
  if (FBarHost <> nil) and (ActionBar = FBarHost.TitleBar)
    and FBarHost.SplitSystemSlot(slot) then
  begin
    org := FormOrigin;
    inset := 0;
    overlap := Rect(0, 0, 0, 0);
    Types.OffsetRect(slot, -org.X, -org.Y);
    if IntersectRect(overlap, slot, Rect(0, 0, ClientWidth, AHeight)) then
    begin
      inset := slot.Right + FBarHost.TitleBar.FSystemGroup.Inset;
      if inset > AWidth then inset := AWidth;
    end;
    // The free rectangle may start partway across either pane. Mirror
    // the contents inside that rectangle, leaving the native buttons alone.
    Result := TySystemTitleBarLayoutFor(False, False, False,
      AWidth - inset, AHeight, EffectiveButtonWidthPx,
      CapMarginPx, CapMarginYPx, CapGapPx, LeftInsetPx, iconPx, gapPx,
      0, 0, 0, IsRightToLeft);
    Types.OffsetRect(Result.Content, inset, 0);
    if Result.Content.Left < inset then Result.Content.Left := inset;
    if Result.Content.Right < inset then Result.Content.Right := inset;
    if Result.Content.Left > AWidth then Result.Content.Left := AWidth;
    if Result.Content.Right > AWidth then Result.Content.Right := AWidth;
    if not IsRectEmpty(Result.Icon) then
    begin
      Types.OffsetRect(Result.Icon, inset, 0);
      if (Result.Icon.Left < inset) or (Result.Icon.Right > AWidth) then
        Result.Icon := Rect(0, 0, 0, 0);
    end;
    Result.SystemButtons := overlap;
    Exit;
  end;
  Result := TySystemTitleBarLayoutFor(sMin, sMax, sClose,
    AWidth, AHeight, EffectiveButtonWidthPx,
    CapMarginPx, CapMarginYPx, CapGapPx, LeftInsetPx, iconPx, gapPx,
    FSystemGroup.Size.cx, FSystemGroup.Size.cy, FSystemGroup.Inset, IsRightToLeft);
end;

function TTyCustomTitleBar.CaptionLayout: TTyCaptionLayout;
begin
  Result := CaptionLayoutAt(ClientWidth, ClientHeight);
end;

procedure TTyCustomTitleBar.LayoutButtons;
var
  lay: TTyCaptionLayout;
  org: TPoint;
  slot: TRect;

  procedure Place(ABtn: TTyCaptionButton; const R: TRect);
  begin
    if ABtn.Visible then
      ABtn.SetBounds(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  end;

begin
  if (FCloseButton = nil) or (FMaxButton = nil) or (FMinButton = nil) then
    Exit;
  { These three SetBounds are also the buttons' hit test, their hover zone and their pressed
    zone: they are windowed children, so LCL routes every one of those by the bounds written
    here. That is why the cluster's geometry only ever needs to be right in ONE place. }
  UpdateBarHost;
  lay := CaptionLayout;
  Place(FCloseButton, lay.CloseBtn);
  Place(FMaxButton, lay.MaxBtn);
  Place(FMinButton, lay.MinBtn);
  if not EqualRect(FLocalSystemSlot, lay.SystemButtons) then
  begin
    FLocalSystemSlot := lay.SystemButtons;
    ReAlign;
    Invalidate;
  end;
  // Only the primary may place native buttons, even if it reserves no space.
  if (FSystemGroup.Size.cx > 0) and UsesSystemButtons and (FBarHost <> nil)
    and (FBarHost.TitleBar = Self) then
  begin
    if not FBarHost.SplitSystemSlot(slot) then
    begin
      org := FormOrigin;
      slot := lay.SystemButtons;
      Types.OffsetRect(slot, org.X, org.Y);
    end;
    TyPlaceSystemButtons(FBarHost, slot);
  end;
end;

procedure TTyCustomTitleBar.Resize;
begin
  inherited Resize;
  LayoutButtons;
  if (FBarHost <> nil) and (FBarHost.TitleBar = Self) and (FBarHost.FBars.Count > 1) then
    FBarHost.SyncTitleBars;
end;

{ How narrow the host window may get. Shrinking it, everything on the bar that is fixed to the
  RIGHT edge (alRight, or anchored right only -- the way the examples place their pickers)
  slides left, and LCL lets it run on past whatever is on the left: the left-hand controls and,
  on macOS, the traffic lights. So the window stops where the two groups would meet: the left
  group's reach (the reserved strip at that edge, then each control fixed to the left edge, by
  its right edge) plus the right group's (the strip at that edge, then each control fixed to the
  right edge, by its distance from it). A control fixed to both edges (alClient, or anchored
  left and right) shrinks instead, down to its own Constraints.MinWidth. The strips are measured
  on a bar wide enough that nothing in the layout clamps, so this holds in either reading
  direction; whatever the window has beside the bar is added on top. }
function TTyCustomTitleBar.MinFormWidth: Integer;
const
  Wide = 100000;
var
  lay: TTyCaptionLayout;
  i, leftReach, rightReach, w, around: Integer;
  c: TControl;
  toLeft, toRight: Boolean;
begin
  { A bar owned by its form is associated and armed from the form's Notification, which runs
    inside TComponent.Create -- before TControl.Create has even made the Font this layout
    reads. Nothing to report until the constructor has built the buttons. }
  Result := 0;
  if (FMinButton = nil) or (FMaxButton = nil) or (FCloseButton = nil) then Exit;
  lay := CaptionLayoutAt(Wide, ClientHeight);
  leftReach := lay.Content.Left;
  rightReach := Wide - lay.Content.Right;
  w := ClientWidth;
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if (c = FMinButton) or (c = FMaxButton) or (c = FCloseButton) or not c.Visible then Continue;
    case c.Align of
      alLeft:  begin toLeft := True;  toRight := False; end;
      alRight: begin toLeft := False; toRight := True;  end;
      alNone, alCustom:
        begin
          toRight := akRight in c.Anchors;
          toLeft := (akLeft in c.Anchors) or not toRight;
        end;
    else
      begin toLeft := True; toRight := True; end;   // alClient, alTop, alBottom span the bar
    end;
    if c.Align = alNone then around := 0
    else around := c.BorderSpacing.Around;
    if toLeft and toRight then
    begin
      if c.Left + c.Constraints.MinWidth > leftReach then leftReach := c.Left + c.Constraints.MinWidth;
      if w - (c.Left + c.Width) > rightReach then rightReach := w - (c.Left + c.Width);
    end
    else if toRight then
    begin
      if w - c.Left + c.BorderSpacing.Left + around > rightReach then
        rightReach := w - c.Left + c.BorderSpacing.Left + around;
    end
    else if c.Left + c.Width + c.BorderSpacing.Right + around > leftReach then
      leftReach := c.Left + c.Width + c.BorderSpacing.Right + around;
  end;
  Result := leftReach + rightReach;
  if (FEngine <> nil) and (FEngine.Form <> nil) and (FEngine.Form.ClientWidth > Width) then
    Inc(Result, FEngine.Form.ClientWidth - Width);
end;

procedure TTyCustomTitleBar.AlignControls(AControl: TControl; var RemainingClientRect: TRect);
var
  w: Integer;
begin
  inherited AlignControls(AControl, RemainingClientRect);
  if (FEngine = nil) or not (FEngine.Form is TTyForm) then Exit;
  w := MinFormWidth;
  if w = FMinWidthReported then Exit;
  FMinWidthReported := w;
  TTyForm(FEngine.Form).ApplyWindowFrame;
end;

procedure TTyCustomTitleBar.AdjustClientRect(var ARect: TRect);
var
  w: Integer;
  lay: TTyCaptionLayout;
begin
  inherited AdjustClientRect(ARect);
  { Applied as INSETS rather than as absolute edges, so an ancestor that had already narrowed
    ARect keeps its narrowing. The content zone comes from the same layout that places the
    buttons, so the side this gives up can never be the side they are not on. }
  w := ARect.Right - ARect.Left;
  lay := CaptionLayoutAt(w, ARect.Bottom - ARect.Top);
  Dec(ARect.Right, w - lay.Content.Right);
  Inc(ARect.Left, lay.Content.Left);
  if ARect.Right < ARect.Left then ARect.Right := ARect.Left;
end;

{ A title bar is a CONTAINER: hosts drop theme pickers, appearance buttons and menu bars on
  it. The caption used to be drawn across the whole bar (minus only the caption-button inset)
  regardless, so with TitleAlignment = taRightJustify it ran leftwards UNDER those children
  and they painted over it -- the demo's title read "ntrols Demo" as soon as a skin with
  roomier buttons (xp) pushed the cluster further right. Clipping is not the answer either;
  the caption simply has to live in the space the children leave.

  So the caption takes one of the gaps the children leave. Which one follows TitleAlignment, read
  in reading order: a start-aligned caption takes the FIRST gap that holds it, an end-aligned one
  the LAST, a centred one the widest. It used to be the widest gap for every alignment, and that
  moved the caption whenever the window was resized: the ribbon example glues its quick access
  toolbar right after the caption, and once the window was wide enough for the gap past the
  toolbar to win, the caption jumped over it (#50). When no gap holds the whole caption it is cut
  wherever it goes, and the widest gap shows the most of it. An empty caption has nothing to fit
  and keeps the widest gap too. Scanning gaps rather than assuming children sit on the left keeps
  this correct for a host that anchors something to the right instead. }
procedure TTyCustomTitleBar.CaptionSpan(AWidth: Integer; out ALeft, ARight: Integer);
begin
  CaptionSpanFor(AWidth, CaptionTextWidth(Font.PixelsPerInch), ALeft, ARight);
end;

function TTyCustomTitleBar.CaptionTextWidth(APPI: Integer): Integer;
var
  S: TTyStyleSet;
begin
  if Caption = '' then Exit(0);
  if APPI <= 0 then APPI := 96;
  S := CurrentStyle;
  Result := TyMeasureRenderedTextWidth(Caption, S.FontName, ResolveFontSize(S), S.FontWeight,
    APPI);
end;

procedure TTyCustomTitleBar.CaptionSpanFor(AWidth, ATextWidth: Integer; out ALeft, ARight: Integer);
var
  i, bl, br, scan, g, best, k, kStep, cx, lo, hi: Integer;
  c: TControl;
  edges, gapL, gapR: array of Integer;
  n, j, tmp: Integer;
  lay: TTyCaptionLayout;
begin
  { The zone comes from the layout that places the buttons -- so on a mirrored bar the scan
    below starts AFTER the cluster instead of ending before it, and the gap-scanning logic
    itself needs no direction of its own: it takes the widest gap in whatever band it is given. }
  lay := CaptionLayoutAt(AWidth, ClientHeight);
  ALeft := lay.Content.Left;
  ARight := lay.Content.Right;
  if ARight < ALeft then ARight := ALeft;

  { Collect the children's spans, clipped to the caption band. }
  n := 0;
  SetLength(edges, ControlCount * 2);
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if (c = nil) or not c.Visible then Continue;
    bl := c.Left;
    br := c.Left + c.Width;
    if br <= ALeft then Continue;
    if bl >= ARight then Continue;
    if bl < ALeft then bl := ALeft;
    if br > ARight then br := ARight;
    edges[n] := bl; edges[n + 1] := br; Inc(n, 2);
  end;

  { A centred caption is centred on the whole bar, as macOS and GNOME centre a window title,
    when it fits there: the widest span symmetric about the middle of the bar that stays clear of
    the children, the icon and the caption buttons. Centred in a gap instead, it sat off the
    middle of the window whenever what is on either side differs in width -- the icon on one side
    and the buttons on the other already do. Only when it does not fit there (a child across the
    middle, or one too close to it) does it fall back to the gaps below. }
  if (ATextWidth > 0) and (FTitleAlignment = taCenter) then
  begin
    cx := AWidth div 2;
    lo := ALeft;
    hi := ARight;
    i := 0;
    while i < n do
    begin
      if edges[i + 1] <= cx then
      begin
        if edges[i + 1] > lo then lo := edges[i + 1];
      end
      else if edges[i] >= cx then
      begin
        if edges[i] < hi then hi := edges[i];
      end
      else
      begin
        lo := cx; hi := cx;       { a child across the middle }
      end;
      Inc(i, 2);
    end;
    if hi - cx < cx - lo then lo := cx - (hi - cx) else hi := cx + (cx - lo);
    if hi - lo >= ATextWidth then
    begin
      ALeft := lo;
      ARight := hi;
      Exit;
    end;
  end;
  if n = 0 then Exit;

  { Sort the spans by left edge (few children: an insertion sort is plenty). }
  for i := 2 to n - 2 do
    if (i mod 2) = 0 then
    begin
      j := i;
      while (j >= 2) and (edges[j - 2] > edges[j]) do
      begin
        tmp := edges[j - 2]; edges[j - 2] := edges[j]; edges[j] := tmp;
        tmp := edges[j - 1]; edges[j - 1] := edges[j + 1]; edges[j + 1] := tmp;
        Dec(j, 2);
      end;
    end;

  { The gaps between the covered spans, left to right. Spans can overlap, so a gap can come out
    negative; it then holds nothing and is never the widest. }
  SetLength(gapL, n div 2 + 1);
  SetLength(gapR, n div 2 + 1);
  g := 0;
  scan := ALeft;
  i := 0;
  while i < n do
  begin
    gapL[g] := scan;
    gapR[g] := edges[i];
    Inc(g);
    if edges[i + 1] > scan then scan := edges[i + 1];
    Inc(i, 2);
  end;
  gapL[g] := scan;
  gapR[g] := ARight;
  Inc(g);

  best := -1;
  { A start- or end-aligned caption: the first gap from its own side that holds it. Reading
    order, like the alignment itself -- on a mirrored bar taLeftJustify starts from the right. }
  if (ATextWidth > 0) and (FTitleAlignment <> taCenter) then
  begin
    if (FTitleAlignment = taLeftJustify) <> IsRightToLeft then
    begin k := 0; kStep := 1; end
    else
    begin k := g - 1; kStep := -1; end;
    while (k >= 0) and (k < g) do
    begin
      if gapR[k] - gapL[k] >= ATextWidth then begin best := k; Break; end;
      Inc(k, kStep);
    end;
  end;
  { Otherwise the widest; the leftmost of equals, and nothing at all if every gap is empty. }
  if best < 0 then
  begin
    tmp := 0;
    for k := 0 to g - 1 do
      if gapR[k] - gapL[k] > tmp then begin best := k; tmp := gapR[k] - gapL[k]; end;
  end;

  if best < 0 then
    ARight := ALeft
  else
  begin
    ALeft := gapL[best];
    ARight := gapR[best];
  end;
  if ARight < ALeft then ARight := ALeft;
end;

procedure TTyCustomTitleBar.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  R, TextRect: TRect;
  W, H, tl, tr: Integer;
begin
  W := ARect.Right - ARect.Left;
  H := ARect.Bottom - ARect.Top;
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, W, H);
    { Opt into the painter's alignment lever: TitleAlignment is a READING-ORDER alignment, so on
      a mirrored bar taLeftJustify has to resolve to the right-hand edge of the span. The span
      itself has already changed ends (CaptionSpan reads the mirrored layout), so both halves --
      which side the text box is on, and which side the text hugs inside it -- move together. }
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    S := CurrentStyle;
    DrawFrame(P, R, S);
    if FShowIcon then
      DrawIcon(P, CaptionLayoutAt(W, H).Icon);
    CaptionSpanFor(W, CaptionTextWidth(APPI), tl, tr);
    TextRect := Rect(R.Left + tl, R.Top, R.Left + tr, R.Top + H);
    P.DrawText(TextRect, Caption, S.FontName, ResolveFontSize(S), S.FontWeight,
      S.TextColor, FTitleAlignment, tlCenter, True);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

function TTyCustomTitleBar.EffectiveIcon: TIcon;
var
  f: TCustomForm;
begin
  if (FIcon <> nil) and not FIcon.Empty then Exit(FIcon);
  f := GetParentForm(Self, False);
  if (f <> nil) and (f.Icon <> nil) and not f.Icon.Empty then Exit(f.Icon);
  if (Application <> nil) and (Application.Icon <> nil) and not Application.Icon.Empty then
    Exit(Application.Icon);
  Result := nil;
end;

{ ASrc at ASide x ASide, or nil when it holds no picture. }
function TyIconBitmapAt(ASrc: TIcon; ASide: Integer): TBGRABitmap;
var
  ico: TIcon;
  tmp: TBitmap;
  bmp: TBGRABitmap;
  want: TSize;
begin
  Result := nil;
  ico := TIcon.Create;
  tmp := TBitmap.Create;
  bmp := nil;
  try
    { A COPY, because picking the size moves Current -- and the source may be
      Application.Icon or the form's, whose change notifications re-set the window icons. }
    ico.Assign(ASrc);
    if ico.Count > 1 then
    begin
      want.cx := ASide;
      want.cy := ASide;
      ico.Current := ico.GetBestIndexForSize(want);
    end;
    { BGRABitmap has no TGraphic constructor; bridge through a TBitmap as TTyImage does. }
    tmp.Assign(ico);
    if (tmp.Width <= 0) or (tmp.Height <= 0) then Exit;
    bmp := TBGRABitmap.Create(tmp);
    if (bmp.Width <> ASide) or (bmp.Height <> ASide) then
      Result := bmp.Resample(ASide, ASide, rmFineResample) as TBGRABitmap
    else
    begin
      Result := bmp;
      bmp := nil;
    end;
  finally
    bmp.Free;
    tmp.Free;
    ico.Free;
  end;
end;

procedure TTyCustomTitleBar.DrawIcon(P: TTyPainter; const ARect: TRect);
var
  src: TIcon;
  side: Integer;
begin
  { The icon is made for the raster: its side in raster pixels, so at a device scale it is
    picked and resampled at S times the layout side and lands 1:1. The cached side is that raster
    side, so a change of S makes the icon again (#83). }
  side := P.Dev(ARect.Right - ARect.Left);
  if (side <= 0) or (ARect.Bottom - ARect.Top <= 0) then Exit;
  src := EffectiveIcon;
  if src = nil then Exit;
  if (src <> FIconCacheSrc) or (side <> FIconCacheSide) or (FIconVersion <> FIconCacheVer) then
  begin
    FreeAndNil(FIconCache);
    FIconCache := TyIconBitmapAt(src, side);
    FIconCacheSrc := src;
    FIconCacheSide := side;
    FIconCacheVer := FIconVersion;
  end;
  if FIconCache <> nil then P.DrawGlyphBitmap(ARect, FIconCache);
end;

{ ---- #9: the window menu ---------------------------------------------------- }

procedure TTyCustomTitleBar.BuildWindowMenu;

  { Each item carries the glyph of the caption button it stands for, under the same theme
    token, so a theme that redraws the Close button redraws the menu's Close with it. }
  function Add(AHandler: TNotifyEvent; AGlyph: TTyGlyphKind;
    const AToken: string): TMenuItem;
  var
    it: TTyGlyphMenuItem;
  begin
    it := TTyGlyphMenuItem.Create(FWindowMenu);
    it.OnClick := AHandler;
    it.GlyphKind := AGlyph;
    it.GlyphToken := AToken;
    FWindowMenu.Items.Add(it);
    Result := it;
  end;

var
  sep, closeItem: TMenuItem;
begin
  if FWindowMenu <> nil then Exit;
  FWindowMenu := TTyPopupMenu.Create(nil);
  FWindowMenu.OnClose := @WindowMenuClosed;     // the bar's own menu: nobody else's handler
  Add(@WindowMenuRestoreClick, tgRestore, '--glyph-restore');     // TyWindowMenuRestoreIndex
  Add(@WindowMenuMinimizeClick, tgMinimize, '--glyph-minimize');  // TyWindowMenuMinimizeIndex
  Add(@WindowMenuMaximizeClick, tgMaximize, '--glyph-maximize');  // TyWindowMenuMaximizeIndex
  sep := TMenuItem.Create(FWindowMenu);                           // TyWindowMenuSeparatorIndex
  sep.Caption := cLineCaption;
  FWindowMenu.Items.Add(sep);
  closeItem := Add(@WindowMenuCloseClick, tgClose, '--glyph-close');  // TyWindowMenuCloseIndex
  {$IFNDEF DARWIN}
  closeItem.ShortCut := Menus.ShortCut(VK_F4, [ssAlt]);   // a mac window closes with Cmd+W
  {$ENDIF}
  {$IFDEF WINDOWS}
  { Bold, as in the Windows system menu: Close is what double-clicking the icon does. }
  closeItem.Default := True;
  {$ENDIF}
end;

procedure TTyCustomTitleBar.WindowMenuClosed(Sender: TObject);
begin
  FWindowMenuClosedAt := GetTickCount64;
end;

function TTyCustomTitleBar.WindowMenuJustShown(AMenu: TPopupMenu): Boolean;
const
  cReopenGuardMs = 200;   // the combo box's guard against the click that closed it reopening it
begin
  if Secondary then Exit(ActionBar.WindowMenuJustShown(AMenu));
  Result := (AMenu <> nil) and ((ActivePopupMenu = AMenu)
    or ((AMenu = FWindowMenu) and (FWindowMenuClosedAt <> 0)
        and (GetTickCount64 - FWindowMenuClosedAt < cReopenGuardMs)));
end;

function TTyCustomTitleBar.IsWindowMaximized: Boolean;
var
  f: TCustomForm;
begin
  Result := (FMaxButton <> nil) and (FMaxButton.Kind = cbkRestore);
  if not Result then
  begin
    f := GetParentForm(Self);
    Result := (f <> nil) and (f.WindowState = wsMaximized);
  end;
end;

{ The same switch-AND-offered test that decides whether each caption button is on the bar. }
function TTyCustomTitleBar.CanMinimizeNow: Boolean;
begin Result := FShowMinimize and (cbfMinimize in FOffered); end;

function TTyCustomTitleBar.CanMaximizeNow: Boolean;
begin Result := FShowMaximize and (cbfMaximize in FOffered); end;

function TTyCustomTitleBar.CanCloseNow: Boolean;
begin Result := FShowClose and (cbfClose in FOffered); end;

function TTyCustomTitleBar.DefaultWindowMenu: TPopupMenu;
var
  st: TTyWindowMenuState;

  procedure Put(AIndex: Integer; const ACaption: string; AVisible, AEnabled: Boolean);
  var it: TMenuItem;
  begin
    it := FWindowMenu.Items[AIndex];
    it.Caption := ACaption;   // re-read every time: the resourcestring may have been translated
    it.Visible := AVisible;
    it.Enabled := AEnabled;
  end;

begin
  if Secondary then Exit(ActionBar.DefaultWindowMenu);
  BuildWindowMenu;
  st := TyWindowMenuStateFor(CanMinimizeNow, CanMaximizeNow, CanCloseNow, IsWindowMaximized);
  Put(TyWindowMenuRestoreIndex, rsTyWindowMenuRestore, st.RestoreVisible, st.RestoreEnabled);
  Put(TyWindowMenuMinimizeIndex, rsTyWindowMenuMinimize, st.MinimizeVisible, st.MinimizeEnabled);
  Put(TyWindowMenuMaximizeIndex, rsTyWindowMenuMaximize, st.MaximizeVisible, st.MaximizeEnabled);
  // A separator only between two groups that are both there.
  Put(TyWindowMenuSeparatorIndex, cLineCaption, st.CloseVisible and st.RestoreVisible, True);
  Put(TyWindowMenuCloseIndex, rsTyWindowMenuClose, st.CloseVisible, True);
  { Themed like the bar it drops from: the bar's controller, not the global default. }
  TTyPopupMenu(FWindowMenu).Controller := ActiveController;
  Result := FWindowMenu;
end;

function TTyCustomTitleBar.WindowMenu: TPopupMenu;
var
  i: Integer;
begin
  Result := PopupMenu;
  if Result <> nil then Exit;
  if Secondary then Exit(ActionBar.WindowMenu);
  Result := DefaultWindowMenu;
  for i := 0 to Result.Items.Count - 1 do
    if Result.Items[i].Visible and not Result.Items[i].IsLine then Exit;
  Result := nil;   // a window that offers nothing at all: no empty menu
end;

function TTyCustomTitleBar.WindowMenuAnchor: TPoint;
var
  lay: TTyCaptionLayout;
  pt: TPoint;
begin
  lay := CaptionLayout;
  if FShowIcon and not IsRectEmpty(lay.Icon) then
  begin
    if IsRightToLeft then pt := Point(lay.Icon.Right, ClientHeight)
    else pt := Point(lay.Icon.Left, ClientHeight);
  end
  else if IsRightToLeft then
    pt := Point(ClientWidth, ClientHeight)
  else
    pt := Point(0, ClientHeight);
  Result := ClientToScreen(pt);
end;

procedure TTyCustomTitleBar.PopupWindowMenu(AMenu: TPopupMenu; const AScreenPt: TPoint);
begin
  if AMenu = nil then Exit;
  AMenu.PopupComponent := Self;   // TTyPopupMenu mirrors with the control it drops from
  AMenu.PopUp(AScreenPt.X, AScreenPt.Y);
end;

function TTyCustomTitleBar.ShowWindowMenu: Boolean;
var
  m: TPopupMenu;
begin
  Result := False;
  if InDesigner then Exit;
  m := WindowMenu;
  if m = nil then Exit;
  PopupWindowMenu(m, WindowMenuAnchor);
  Result := True;
end;

function TTyCustomTitleBar.HostChildAt(const APt: TPoint): Boolean;
var
  c: TControl;
  childPoint: TPoint;
begin
  c := ControlAtPos(APt, [capfAllowWinControls, capfOnlyWinControls, capfAllowDisabled,
    capfRecursive]);
  if (c = nil) or (c = FMinButton) or (c = FMaxButton) or (c = FCloseButton) then Exit(False);
  if c is TTyCustomTabStrip then
  begin
    childPoint := c.ScreenToClient(ClientToScreen(APt));
    if TTyTabStripContextAccess(c).TitleBarHandlesContextAt(Self, childPoint) then Exit(False);
  end;
  Result := True;
end;

function TTyCustomTitleBar.HostChildHasFocus: Boolean;
var
  f: TCustomForm;
  c: TControl;
begin
  Result := False;
  f := GetParentForm(Self);
  if f = nil then Exit;
  c := f.ActiveControl;
  while (c <> nil) and (c.Parent <> Self) do c := c.Parent;
  Result := (c <> nil) and (c <> FMinButton) and (c <> FMaxButton) and (c <> FCloseButton);
end;

procedure TTyCustomTitleBar.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
var
  m: TPopupMenu;
  keyboard: Boolean;
  pt: TPoint;
begin
  inherited DoContextPopup(MousePos, Handled);   // the user's OnContextPopup speaks first
  if Handled or InDesigner then Exit;
  if PopupMenu <> nil then Exit;                 // LCL pops the user's own menu right after this
  keyboard := (MousePos.X = -1) and (MousePos.Y = -1);   // the menu key (control.inc:2480)
  if (not keyboard) and HostChildAt(MousePos) then Exit;
  { The menu key goes to the focused control and bubbles up from there, so here it came from
    a control the host put on the bar -- the same rule as a right-click on one. }
  if keyboard and HostChildHasFocus then Exit;
  m := WindowMenu;
  if m = nil then Exit;
  if keyboard then pt := WindowMenuAnchor else pt := ClientToScreen(MousePos);
  PopupWindowMenu(m, pt);
  Handled := True;
end;

procedure TTyCustomTitleBar.WindowMenuRestoreClick(Sender: TObject);
begin
  { Only reachable while maximized (the item is disabled otherwise), when the max button IS
    the restore button. }
  if FMaxButton <> nil then FMaxButton.Click;
end;

procedure TTyCustomTitleBar.WindowMenuMinimizeClick(Sender: TObject);
begin
  if FMinButton <> nil then FMinButton.Click;
end;

procedure TTyCustomTitleBar.WindowMenuMaximizeClick(Sender: TObject);
begin
  if FMaxButton <> nil then FMaxButton.Click;
end;

procedure TTyCustomTitleBar.WindowMenuCloseClick(Sender: TObject);
begin
  if FCloseButton <> nil then FCloseButton.Click;
end;

procedure TTyCustomTitleBar.Paint;
begin
  // Re-apply the (theme-metric) button width on every repaint, so switching to a skin that sets
  // --caption-button-width resizes the caption buttons live. LayoutButtons no-ops when the bounds
  // are already correct, so a normal repaint costs a var lookup + three unchanged SetBounds.
  LayoutButtons;
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomTitleBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  {$IFDEF LCLWin32}
  // Top-edge resize hot-zone: the bar sits flush at the window top (no NC strip there — that
  // would be an ugly thick frame), so the OS can't resize from the top edge. Grab the top
  // FBorderZone px ourselves and hand a NATIVE top-resize to the OS instead of starting a drag.
  // The ENGINE's form, not GetParentForm (the topmost form): on a form embedded in another
  // (#314) that was the host window -- though FormResizable already answers False there.
  if (Button = mbLeft) and OnTopEdge(Y) then
  begin
    FIconPressed := False;   // this press is not the icon's: the DblClick after it is the bar's
    TyNcBeginTopResize(ActionEngine.Form);
    Exit;
  end;
  {$ENDIF}
  { #9. The icon is not part of the drag band: a click opens the window menu and the second
    press of a double-click closes the window, as on a native caption. Neither arms the drag. }
  FIconPressed := (Button = mbLeft) and FShowIcon and not InDesigner
    and not (ftrSystemButtons in TyFrameTraits) and (EffectiveIcon <> nil)
    and PtInRect(CaptionLayout.Icon, Point(X, Y));
  inherited MouseDown(Button, Shift, X, Y);
  if FIconPressed then
  begin
    if ssDouble in Shift then
    begin
      if ActionBar.CanCloseNow then ActionBar.WindowMenuCloseClick(Self);
    end
    else if not WindowMenuJustShown(WindowMenu) then
      ShowWindowMenu;   // with the menu up, the click on the icon only closes it
    Exit;
  end;
  if ActionEngine <> nil then
    ActionEngine.TitleBarMouseDown(Button, Shift, X, Y);
end;

procedure TTyCustomTitleBar.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  {$IFDEF LCLWin32}
  // Show the N-S resize cursor over the top hot-zone (matches the MouseDown top-resize above).
  TyLendCursor(Self, FTopEdgeCursor, OnTopEdge(Y), crSizeNS);   { #154: the bar's own Cursor given back off the zone }
  {$ENDIF}
  if ActionEngine <> nil then
    ActionEngine.TitleBarMouseMove(Shift, X, Y);
end;

procedure TTyCustomTitleBar.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if ActionEngine <> nil then
    ActionEngine.TitleBarMouseUp(Button, Shift, X, Y);
end;

procedure TTyCustomTitleBar.DblClick;
begin
  inherited DblClick;
  if FIconPressed then Exit;   // the icon's double-click closed the window in MouseDown
  if ActionEngine = nil then Exit;
  {$IFDEF LCLWin32}
  // A native maximize must release capture on the actual originating control.
  if GetCaptureControl = Self then SetCaptureControl(nil);
  {$ENDIF}
  ActionEngine.TitleBarDblClick;
end;

procedure TTyCustomTitleBar.CMBiDiModeChanged(var Message: TLMessage);
begin
  inherited;         // LCL invalidates, tells the children, and calls AdjustSize
  LayoutButtons;     // and then the caption buttons have to actually change sides
end;

{ TTyChromeEngine }

constructor TTyChromeEngine.Create;
begin
  inherited Create;
  FBorderZone := 6;
  FMaximized := False;
end;

function TTyChromeEngine.ScalePx(ALogical: Integer): Integer;
var
  ppi: Integer;
begin
  ppi := 96;
  if FForm <> nil then ppi := FForm.Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(ALogical, ppi, 96);
end;

function TTyChromeEngine.BorderZonePx: Integer;
begin
  Result := ScalePx(FBorderZone);
end;

function TTyChromeEngine.FormEmbedded: Boolean;
begin
  Result := TyFormIsEmbedded(FForm);
end;

function TTyChromeEngine.FormResizable: Boolean;
begin
  if FormEmbedded then
    Result := False   // #314: no window edges -- and no top strip on its title bar
  else if FForm is TTyForm then
    Result := TTyForm(FForm).ResizableInForce   // #486: BorderStyle too
  else
    Result := True;
end;

function TTyChromeEngine.FormMaximizable: Boolean;
begin
  if FForm is TTyForm then
    Result := TTyForm(FForm).CanMaximize   // False when embedded (#314)
  else
    Result := not FormEmbedded;
end;

function TTyChromeEngine.ManualResizeEnabled: Boolean;
begin
  { Off where the system resizes from the window edges itself -- Win32's WS_THICKFRAME +
    WM_NCHITTEST (see tyControls.Win32WS), macOS's titled window. Elsewhere (Qt, GTK) the
    engine drives it through the edge gutter + FormMouse*. }
  Result := FormResizable and not (ftrNativeResize in TyFrameTraits);
end;

procedure TTyChromeEngine.CaptureInstalledPPI;
begin
  if (FForm <> nil) and (FForm.Monitor <> nil) then
    FInstalledPPI := FForm.Monitor.PixelsPerInch
  else
    FInstalledPPI := Screen.PixelsPerInch;
end;

procedure TTyChromeEngine.StartPlatformDrag(const ACursor: TPoint);
var
  WasDragging: Boolean;
begin
  if FForm = nil then Exit;
  WasDragging := FDragging;
  FDragging := False;   // clear BEFORE the (blocking, modal) Win32 loop — see the declaration
  if TyStartSystemMove(FForm) then
  begin
    SetCaptureControl(nil);   // don't let LCL's capture fight the WM's move grab
    { A modal move has run to the button coming up by now. On macOS it can leave a zoomed window
      no longer zoomed without any resize for the chrome to hear of (a move is not a resize), so
      ask. }
    if ftrNativeZoom in TyFrameTraits then
      SyncNativeMaximized(TyIsWindowZoomed(FForm));
    Exit;
  end;
  // No system move on this widgetset: keep dragging by hand from where we are now.
  FDragging := WasDragging;
  FDragStart := ACursor;
  FDragFormStart := Point(FForm.Left, FForm.Top);
end;

procedure TTyChromeEngine.TitleBarMouseDown(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbLeft) and (FForm <> nil) then
    TitleBarDragBegin(Mouse.CursorPos);
end;

procedure TTyChromeEngine.TitleBarDragBegin(const ACursor: TPoint);
begin
  { #314: an embedded form's bar is a plain header. Every move below would reach past the form:
    Win32's caption loop and GTK2's begin_move_drag take the TOPMOST window, the manual move
    writes screen coordinates into a child's bounds. }
  if (FForm = nil) or FormEmbedded then Exit;
  { A MAXIMIZED window has no position to drag, so nothing is handed to the WM on the press —
    it only ARMS the drag. TitleBarDragUpdate tears the window loose (restore under the pointer,
    then carry on dragging) once the pointer has actually travelled, so a plain click and the
    double-click-to-restore on a maximized caption still behave. }
  if not FMaximized then
  begin
    // Linux: hand the drag to the window manager — a programmatic move() is ignored mid-grab on
    // Qt/X11, and gtk_window_move() gets clamped to the whole-screen bounds on GTK2 (so a window on
    // a non-bottom-aligned second monitor can't be dragged past mid-screen). Qt6 -> startSystemMove,
    // GTK2 -> begin_move_drag; both let the WM cross monitors freely. When a system move starts we
    // release LCL's just-set mouse capture so it doesn't fight the WM's move grab (else after one
    // drag the capture leaks -> the whole window stays in move-mode). No per-move repositioning then
    // (FDragging stays False -> TitleBarDragUpdate no-ops). Win32/Qt5 -> False -> fallback below.
    // Qt6 -> startSystemMove, GTK2 -> begin_move_drag: both are NON-BLOCKING (the WM takes the drag
    // asynchronously), so they can start on the press. Win32's caption move (WM_NCLBUTTONDOWN) is a
    // BLOCKING modal loop that would swallow a double-click's second press -> it is deferred to
    // TitleBarDragUpdate and armed only past a small drag threshold (so plain click / double-click to
    // maximize still work). Win32 therefore falls through here to the manual-drag setup below.
    if TyStartSystemMove(FForm, {AIncludeBlocking:}False) then
    begin
      SetCaptureControl(nil);
      Exit;
    end;
  end;
  FDragging := True;
  // Use the GLOBAL cursor + the form's start origin, not client-relative deltas: on Qt/X11 a
  // programmatic move during a mouse grab is flaky, so we set the ABSOLUTE target each move
  // (mathematically identical to the old delta on Win32/GTK2, so those are unaffected).
  FDragStart := ACursor;
  FDragFormStart := Point(FForm.Left, FForm.Top);
end;

procedure TTyChromeEngine.TitleBarMouseMove(Shift: TShiftState; X, Y: Integer);
begin
  TitleBarDragUpdate(Mouse.CursorPos);
end;

procedure TTyChromeEngine.TitleBarDragUpdate(const ACursor: TPoint);
const
  DragThreshold = 4;   // LOGICAL px the pointer must travel before the drag leaves the press site
var
  Moved: Boolean;
begin
  if (not FDragging) or (FForm = nil) then Exit;
  Moved := (Abs(ACursor.X - FDragStart.X) > ScalePx(DragThreshold))
        or (Abs(ACursor.Y - FDragStart.Y) > ScalePx(DragThreshold));
  if FMaximized then
  begin
    { Tearing a maximized window loose — what every native title bar does, and what this window
      could not do before (the press used to be ignored outright, leaving a maximized window
      undraggable). Gated on real pointer travel so a click / double-click still only toggles. }
    if not Moved then Exit;
    if FNativeMaximize then
    begin
      if not (ftrModalMove in TyFrameTraits) then
      begin
        // No system move loop to carry it: put the window back through the WM (which holds the
        // restore rect) first, then drag the restored window.
        FForm.WindowState := wsNormal;
        ApplyMaximizedState(False, False);
      end;
      // Otherwise the system's move loop owns this maximize AND its restore rect -- Win32
      // restores a zoomed window under the cursor and keeps dragging, macOS moves it -- so the
      // gesture is handed over untouched; the chrome hears back through TTyForm.Resizing and
      // StartPlatformDrag.
    end
    else
    begin
      // The engine's own work-area maximize: WE hold the restore rect, so place the window back
      // under the pointer ourselves (it keeps its relative grip along the title bar).
      FForm.BoundsRect := TyRestoreDragBounds(FForm.BoundsRect, FSavedBounds, ACursor);
      ApplyMaximizedState(False, False);
    end;
    StartPlatformDrag(ACursor);
    Exit;
  end;
  if ftrModalMove in TyFrameTraits then
  begin
    // Win32 / macOS: once the pointer has actually moved (so a plain click / double-click never
    // triggers it), hand the rest of the drag to the system's move loop -> snapping and tiling.
    // A sub-threshold jiggle keeps the window still (no manual move).
    if Moved then
      StartPlatformDrag(ACursor);
  end
  else
    // Qt5, and a MODAL GTK2 dialog (the WM refuses to interactively move its managed dialog),
    // reposition by hand each move. Qt6 and a NON-modal GTK2 window never reach here (they took
    // the async WM move on the press -> FDragging stayed False). TyDragMoveForm keeps the
    // widgetset detail in the facade: it moves immediately everywhere except GTK2, where it
    // rate-limits the moves so an animating compositor doesn't crawl; TyDragMoveFlush (on
    // MouseUp) lands the final position.
    TyDragMoveForm(FForm, FDragFormStart.X + (ACursor.X - FDragStart.X),
                          FDragFormStart.Y + (ACursor.Y - FDragStart.Y));
end;

procedure TTyChromeEngine.TitleBarMouseUp(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  TyDragMoveFlush(FForm);   // land the final position (GTK2 drag throttle); no-op on every other widgetset
  FDragging := False;
end;

procedure TTyChromeEngine.TitleBarDblClick;
begin
  FDragging := False;   // the double-click's press armed a drag; cancel it before we resize
  if FormEmbedded then Exit;   // #314: no maximize, roll-up or minimize for an embedded form
  if FForm is TTyForm then
    case TTyForm(FForm).CaptionAction of
      tcaRollUp: begin TTyForm(FForm).ToggleRollUp; Exit; end;
      tcaNone:   Exit;
    end;
  { tcaMaximize is "what the platform's own title bar does": Windows and Linux maximize, macOS
    follows the user's "Double-click a window's title bar to" setting. }
  case TyTitleDoubleClickAction of
    tdcMinimize:
      begin
        if FForm is TTyForm then
        begin
          { as the system's own title bar does: a window without a minimize button stays put }
          if TTyForm(FForm).WindowFrame.CanMinimize then
            TTyForm(FForm).MinimizeWindow;
        end
        else if not TyMinimizeWindow(FForm) then
          FForm.WindowState := wsMinimized;
        Exit;
      end;
    tdcNone: Exit;
  end;
  ToggleMaximize;
end;

procedure TTyChromeEngine.FormMouseDown(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  hit: TTyBorderHit;
begin
  if (Button <> mbLeft) or (FForm = nil) or FMaximized then
    Exit;
  hit := TyResizeHitFor(ManualResizeEnabled and not FEdgesByWidgetset,
    Rect(0, 0, FForm.Width, FForm.Height), Point(X, Y), BorderZonePx);
  if hit <> bhNone then
    BeginEdgeResize(hit, FForm.ClientToScreen(Point(X, Y)));
end;

procedure TTyChromeEngine.BeginEdgeResize(AHit: TTyBorderHit; const AScreenPt: TPoint);
begin
  FResizeHit := AHit;
  FResizing := True;
  FResizeStartBounds := FForm.BoundsRect;
  FResizeStartMouse := AScreenPt;
end;

procedure TTyChromeEngine.UpdateEdgeResize(const AScreenPt: TPoint);
begin
  { The smallest window a drag may leave, 80 x 60 LOGICAL px. }
  FForm.BoundsRect := TyEdgeResizeBounds(FResizeStartBounds, FResizeHit,
    AScreenPt.X - FResizeStartMouse.X, AScreenPt.Y - FResizeStartMouse.Y,
    ScalePx(80), ScalePx(60));
end;

function TTyChromeEngine.EdgeMouse(AKind: TTyEdgeMouse; const AWindowPt,
  AScreenPt: TPoint; const AWindowSize: TSize): TTyWindowEdges;
var
  hit: TTyBorderHit;
begin
  Result := [];
  if FForm = nil then Exit;
  case AKind of
    emHover, emPress:
      begin
        if FResizing then Exit(TyBorderHitEdges(FResizeHit));   // the edge being dragged keeps its cursor
        hit := bhNone;
        if not FMaximized then
          hit := TyResizeHitFor(ManualResizeEnabled, Rect(0, 0, AWindowSize.cx, AWindowSize.cy),
            AWindowPt, BorderZonePx);
        Result := TyBorderHitEdges(hit);
        if (AKind = emPress) and (hit <> bhNone) then
          BeginEdgeResize(hit, AScreenPt);
      end;
    emDrag:
      if FResizing then
      begin
        UpdateEdgeResize(AScreenPt);
        Result := TyBorderHitEdges(FResizeHit);
      end;
    emRelease:
      begin
        FResizing := False;
        FResizeHit := bhNone;
      end;
  end;
end;

procedure TTyChromeEngine.FormMouseMove(Shift: TShiftState; X, Y: Integer);
var
  hit: TTyBorderHit;
begin
  if FForm = nil then
    Exit;
  { Hover path (not actively resizing): reflect the border zone under the cursor
    so the user sees the native resize cursor before pressing. While FResizing is
    True the cursor was already set on the hit press and the form is being sized,
    so we leave it alone and fall through to the resize-drag logic below. }
  if not FResizing then
  begin
    { #154: lent, and given back off the edges -- every move wrote crDefault over the form's
      own Cursor, which on Win32 (no edge zone of ours) was every move over the form. }
    hit := TyResizeHitFor(ManualResizeEnabled and not FEdgesByWidgetset,
      Rect(0, 0, FForm.Width, FForm.Height), Point(X, Y), BorderZonePx);
    TyLendCursor(FForm, FEdgeCursor, hit <> bhNone, TyResizeCursor(hit));
    Exit;
  end;
  UpdateEdgeResize(FForm.ClientToScreen(Point(X, Y)));
end;

procedure TTyChromeEngine.FormMouseUp(Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  FResizing := False;
  FResizeHit := bhNone;
end;

procedure TTyChromeEngine.ClearResizeCursor;
begin
  if (FForm <> nil) and not FResizing then
    TyLendCursor(FForm, FEdgeCursor, False, crDefault);   { #154: the form's own back }
end;

procedure TTyChromeEngine.NoteInstalledPPI(APPI: Integer);
begin
  if APPI > 0 then FInstalledPPI := APPI;
end;

procedure TTyChromeEngine.HandleChangeBounds;
var
  CurPPI: Integer;
begin
  if FForm = nil then Exit;
  if FTitleBar = nil then Exit;
  { #314. An embedded form crosses no monitor of its own: the host is scaled for a new PPI and
    scales it with itself (TTyForm.DoAutoAdjustLayout re-derives the bar from the PPI it was
    scaled to). The monitor's PPI is no authority for it -- an embedded form scaled to its
    host's PPI while the monitor answered another had its bar set back to the monitor's height
    here, by the size change the scaling itself caused (measured: 32 px under a 48 px host bar
    at 144 PPI). }
  if FormEmbedded then Exit;
  if FForm.Monitor <> nil then
    CurPPI := FForm.Monitor.PixelsPerInch
  else
    CurPPI := Screen.PixelsPerInch;
  if (FInstalledPPI > 0) and (CurPPI <> FInstalledPPI) then
  begin
    { ===== a6256: DERIVED, not MUTATED ======================================
      This used to read

        FTitleBar.Height       := TyRescaleChromeMetric(FTitleBar.Height, From, To);
        FTitleBar.FButtonWidth := TyRescaleChromeMetric(FTitleBar.FButtonWidth, From, To);

      i.e. it multiplied the CURRENT height by To/From on every monitor crossing.

      THE DEFECT IS DOUBLE APPLICATION, not rounding. LCL already scales this bar:
      WM_DPICHANGED -> TCustomForm.WMDPIChanged -> AutoAdjustLayout ->
      TControl.DoAutoAdjustLayout multiplies the bounds of every alTop,
      AutoSize=False child by To/From (control.inc:3168). Crossing a monitor then
      fired ChangeBounds, and THIS method multiplied the already-scaled height a
      second time. Measured on the reporter's 100% -> 250% pair, a 32 px bar came
      out at 216 px instead of 83 -- 6.75x rather than 2.6x. That is exactly the
      "TyTitleBar is far too tall at high DPI" half of the report.

      Rounding was NOT a contributor, and the original suspicion that it was is
      recorded here so nobody re-derives it: TyRescaleChromeMetric rounds half-up,
      and over 16..120 px against 120/144/240/250 PPI, three there-and-back trips
      return the exact starting value for EVERY height. (scripts were run; see
      TTitleBarDpiTest.TestAccumulatingRescaleSquares for the shape that does bite.)
      The "layout broken forever" half of the report is a DIFFERENT defect, in the
      controls rather than the chrome -- see the FOLLOW-UP note at the end of this
      comment.

      Deriving the height from the theme metric at the current PPI removes the
      double application: the value is a pure function of (metric, CurPPI), so
      running it twice is the same as running it once, and it can no longer compose
      with LCL's pass into a squared factor. It is the same expression
      ApplyChromeTheme already uses, which is why the two no longer fight.

      FOLLOW-UP (measured, NOT fixed here -- the files belong to other controls):
      TTyButton/TTyCheckBox/TTyToggleSwitch/TTyButtonGroup write a DEVICE-px floor
      into Constraints.MinHeight (e.g. tyControls.Button.pas:697) that they derive
      from the live PPI, while LCL independently scales both Constraints and Height
      in its own pass. The two compose the same way this one did, and that one does
      NOT come back: a TTyButton measured 29 px at 96, 175 px at 240, and 70 px on
      return to 96. A plain LCL TButton in the same form round-tripped exactly.

      An EXPLICIT TitleHeight is honoured by scaling the LOGICAL value the user
      pinned (captured at its own PPI), not the running device value -- derived
      again, so it round-trips too.

      FButtonWidth is deliberately NOT touched any more: when the width is not
      pinned, EffectiveButtonWidthPx already derives it from --caption-button-width
      at the live Font.PixelsPerInch, so there is no state here to rescale; when it
      IS pinned, TTyTitleBar.SetButtonWidth records the logical value and
      EffectiveButtonWidthPx scales that. Rescaling the field as well was the third
      multiplication in the same chain. }
    FTitleBar.Height := TyTitleBarDeviceHeight(FForm, FTitleBar, CurPPI);
    FTitleBar.LayoutButtons;
    FInstalledPPI := CurPPI;
    FForm.Invalidate;
    // The rescaled caption height (and possibly the border zone) feed the native NC hit-test
    // on Windows, so refresh the strategy with the new metrics (no-op off Windows / no handle).
    if FForm is TTyForm then TTyForm(FForm).ApplyResizeStrategy;
  end;
end;

procedure TTyChromeEngine.ApplyMaximizedState(AMaximized, ANative: Boolean);
var
  WasOwn: Boolean;
begin
  WasOwn := FMaximized and not FNativeMaximize;
  FMaximized := AMaximized;
  FNativeMaximize := AMaximized and ANative;
  if FTitleBar <> nil then
  begin
    if AMaximized then
      FTitleBar.MaxButton.Kind := cbkRestore
    else
      FTitleBar.MaxButton.Kind := cbkMax;
  end;
  if FForm is TTyForm then
  begin
    {$IF DEFINED(LCLQt5) or DEFINED(LCLQt6)}
    // Qt's resize zone overlays the client. Update it once, after the state
    // changes, for both work-area and window-manager transitions.
    TTyForm(FForm).ApplyResizeEdges;
    {$ELSE}
    // AppKit owns the corners during Cocoa zoom. The frame, appearance and shadow
    // settings are independent of the zoom state.
    if not (ftrNativeZoom in TyFrameTraits) then
    begin
      TTyForm(FForm).ApplyWindowEffects;   // update the corners
      TTyForm(FForm).ApplyResizeStrategy;  // update the resize insets or edge zones
    end;
    {$ENDIF}
    { #193: the engine's own maximize is a SetBounds the system knows nothing of, so nothing but
      this tells WindowState: wsMaximized from the maximize to the restore, as for the system's
      own maximize -- which the system reports itself, and a restore of it too. }
    if AMaximized and not ANative and not WasOwn then
      TTyForm(FForm).EngineMaximizeChanged(True)
    else if WasOwn and not AMaximized then
      TTyForm(FForm).EngineMaximizeChanged(False);
  end;
end;

procedure TTyChromeEngine.SyncNativeMaximized(AMaximized: Boolean);
begin
  { Reconcile the chrome with a maximize/restore the ENGINE did not perform — Aero Snap to the
    top edge, Win+Up, the taskbar's system menu, a WM keybinding. Without this the window sits
    at maximized size while the chrome still believes it is normal: rounded corners on a
    full-screen window, a "maximize" glyph that maximizes AGAIN instead of restoring, and a
    saved-bounds rect that has been overwritten with the maximized rect — i.e. maximized but
    not restorable.

    Only the OS's own transitions count. A "restored" report that arrives while the ENGINE's
    work-area maximize is active means nothing: that maximize is a plain SetBounds, so every
    resize it causes is reported as restored, and honouring it would cancel the maximize the
    instant it happened. }
  if FForm = nil then Exit;
  if AMaximized then
  begin
    if FMaximized and FNativeMaximize then Exit;
    ApplyMaximizedState(True, True);
  end
  else
  begin
    if not (FMaximized and FNativeMaximize) then Exit;
    ApplyMaximizedState(False, False);
  end;
end;

procedure TTyChromeEngine.ToggleMaximize;
begin
  if (FForm = nil) or FormEmbedded then   // #314: an embedded form is never maximized
    Exit;
  // A double-click that maximizes presses the title bar first (arming a drag); cancel it so a
  // trailing MouseMove can't move the just-maximized window.
  FDragging := False;
  // A window that offers no maximize button can't be maximized by a gesture either. This gates
  // BOTH entry points (the title-bar double-click via TitleBarDblClick and the max button) on
  // TTyForm.CanMaximize -- Resizable, biMaximize, the bar's ShowMaximize -- the three
  // conditions that put the button there, so the gesture and the button never disagree (it
  // used to look at Resizable alone, and a window with its button hidden still maximized on a
  // double-click). When already maximized, still allow the restore branch so a window can't
  // get stuck maximized.
  if (not FormMaximizable) and (not FMaximized) then
    Exit;
  if ftrNativeZoom in TyFrameTraits then
  begin
    { The system's zoom (macOS). The WINDOW knows whether it is zoomed, the chrome only what it
      last heard: the system can leave the zoom without a resize report -- a move is not a
      resize, and performWindowDrag need not block until the drag is over -- and a toggle that
      went by FMaximized would then be a dead click. The chrome is reconciled first; the
      system's own resize report (TTyForm.Resizing) brings the rest. }
    if TyIsWindowZoomed(FForm) then
    begin
      ApplyMaximizedState(False, False);
      TySetWindowZoomed(FForm, False);
    end
    else
    begin
      if FMaximized then ApplyMaximizedState(False, False);   // the way out the chrome missed
      if FormMaximizable then TySetWindowZoomed(FForm, True);
    end;
    Exit;
  end;

  // Win32 can move the frame before the client layout runs. An existing work-area
  // maximize still restores from the bounds saved by the engine.
  if (FForm is TTyForm) and ((not FMaximized) or FNativeMaximize) then
  begin
    {$IFDEF LCLWin32}
    // LCL still holds capture on the second press. Windows ignores the system
    // command until the title bar releases it.
    if (FTitleBar <> nil) and (GetCaptureControl = FTitleBar) then
      SetCaptureControl(nil);
    {$ENDIF}
    if TyToggleNativeMaximize(FForm) then Exit;
  end;

  if FMaximized then
  begin
    if FNativeMaximize then
    begin
      // The window manager owns this maximize and the restore rect that goes with it, so restore
      // THROUGH it — it puts the window back exactly where it came from (with the native restore
      // animation), which no rect we could invent would match. The chrome is reconciled first so
      // the size change this triggers finds SyncNativeMaximized with nothing left to do.
      ApplyMaximizedState(False, False);
      FForm.WindowState := wsNormal;
    end
    else
      RestoreFromWorkArea;
  end
  else
    MaximizeToWorkArea;
end;

procedure TTyChromeEngine.MaximizeToWorkArea;
var
  Wa: TRect;
  Mon: TMonitor;
  Inv: TPoint;
begin
  { #314: the work area is in screen coordinates, an embedded form's bounds in its parent's. }
  if (FForm = nil) or FormEmbedded then
    Exit;
  FSavedBounds := FForm.BoundsRect;
  { Screen.MonitorFromWindow can return nil (an off-screen / not-yet-mapped handle,
    or a multi-monitor edge case); guard it so double-click-to-maximize can't AV —
    fall back to the primary monitor's work area. Asked before the handle exists
    (headless), the primary work area is all there is; asking for the Handle would
    create one as a side effect. }
  Mon := nil;
  if FForm.HandleAllocated then
    Mon := Screen.MonitorFromWindow(FForm.Handle);
  if Mon <> nil then
    Wa := Mon.WorkareaRect
  else
    Wa := Screen.WorkAreaRect;
  {$IFDEF LCLGtk2}
  { #304: the resize zone off first. LCL-GTK2 sizes the window around the client, so with its
    ring still on the window would come out 2 * zone larger than the work area -- larger than the
    screen, which a window manager may take for a full-screen window (xfwm4 did, and the restore
    after it then did nothing). }
  if FForm is TTyForm then TTyForm(FForm).ApplyResizeEdges(True);
  {$ENDIF}
  { The VISIBLE rect on the work area (#313): Left / Top are the window's, which on the top-only
    model reaches past the visible rect by the invisible frame -- at the work area's own corner
    the visible window overhung it by that frame (1927 x 1201 on a 1920 x 1200 work area). }
  Inv := TyFormInvisibleLeftTop(FForm);
  FForm.BoundsRect := Rect(Wa.Left - Inv.X, Wa.Top - Inv.Y,
    Wa.Left - Inv.X + (Wa.Right - Wa.Left), Wa.Top - Inv.Y + (Wa.Bottom - Wa.Top));
  ApplyMaximizedState(True, False);
end;

procedure TTyChromeEngine.RestoreFromWorkArea;
begin
  if FForm = nil then
    Exit;
  FForm.BoundsRect := FSavedBounds;
  ApplyMaximizedState(False, False);
end;

{ TTyForm }

procedure TTyForm.SetupChrome;
begin
  BorderStyle := bsNone;
  FResizable := True;
  // Seed the standard caption-button set so SyncCaptionButtons shows min/max/close by default.
  // A CreateNew form does not inherit the full default set, and a streamed .lfm only overrides it.
  BorderIcons := [biSystemMenu, biMinimize, biMaximize];
  FEngine := TTyChromeEngine.Create;
  FEngine.Form := Self;
  { TCustomForm points Icon.OnChange at its own (non-virtual) IconChanged; going through
    CM_ICONCHANGED instead runs that same IconChanged (TCustomForm.CMIconChanged) and lets the
    title bars hear of it too. }
  Icon.OnChange := @FormIconChanged;
  // The content host (TTyFormSurface) is NOT created here — it is streamed from the .lfm as
  // `object Surface: TTyFormSurface` with the controls nested under it, so graphic controls paint on
  // its canvas (visible) and it covers the WS_THICKFRAME dead band. Notification(opInsert) wires
  // FSurface as the reader creates it. Creating it here (a second, code-side instance) would
  // collide with the streamed one.
end;

function TTyForm.GetVersion: string;
begin
  Result := TyVersion;
end;

constructor TTyForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  if FEngine = nil then SetupChrome;
end;

constructor TTyForm.CreateNew(AOwner: TComponent; Num: Integer);
begin
  inherited CreateNew(AOwner, Num);
  if FEngine = nil then SetupChrome;
end;

destructor TTyForm.Destroy;
begin
  TyUpdateChildControllers(Self);
  {$IFDEF LCLCocoa}
  if FMenuBar <> nil then FMenuBar.RemoveHandlerOnMenuChange(@CocoaMenuBarChanged);
  {$ENDIF}
  // FSurface is owned by the form (streamed) — the inherited destructor frees it; just drop our ref.
  FSurface := nil;
  if FThemeListener <> nil then   // #314: off the controller an embedded form listened to
  begin
    FThemeListener.UnregisterStyleable(Self);
    if FThemeListener <> FController then FThemeListener.RemoveFreeNotification(Self);
    FThemeListener := nil;
  end;
  FreeAndNil(FFollowTimer);   // disarm the OS-follow poll
  FreeAndNil(FSharpBackdrop);
  FreeAndNil(FGlassBackdrop);
  FreeAndNil(FBgCache);       // nil: a Surface freed below drops it through DropBackgroundCache
  DetachTitleBars;
  if FTitleBar <> nil then FTitleBar.Unbind;
  // NIL it, don't just free it: the window is still alive until inherited Destroy, so a late
  // size message (-> Resizing -> the engine) must find no engine rather than a dangling one.
  FreeAndNil(FEngine);
  inherited Destroy;
end;

procedure TTyCustomTitleBar.Unbind;
begin
  FPrimaryForm := nil;
  FEngine := nil;
  if csDestroying in ComponentState then Exit;
  // Notification(opInsert) can precede construction of the buttons.
  if MinButton <> nil then MinButton.OnClick := nil;
  if MaxButton <> nil then MaxButton.OnClick := nil;
  if CloseButton <> nil then CloseButton.OnClick := nil;
end;

procedure TTyForm.SetTitleBar(AValue: TTyCustomTitleBar);
var
  host: TCustomForm;
begin
  if AValue = FTitleBar then Exit;
  if AValue <> nil then
  begin
    host := GetParentForm(AValue, False);
    if ((host <> nil) and (host <> Self)) or ((host = nil) and (AValue.Owner <> Self)) then
      raise EInvalidOperation.Create('TTyTitleBar can only be associated with the form it belongs to');
    // An ancestor may have moved without calling SetParent on the bar itself.
    if (AValue.FPrimaryForm <> nil) and (AValue.FPrimaryForm <> Self) then
      AValue.FPrimaryForm.TitleBar := nil;
  end;
  if FTitleBar <> nil then
  begin
    FTitleBar.Unbind;
    { The window's buttons stood in for this bar's; without an engine it shows its own again. }
    if not (csDestroying in FTitleBar.ComponentState) then
      FTitleBar.SyncSystemButtons;
  end;
  FTitleBar := AValue;
  if FEngine <> nil then FEngine.TitleBar := AValue;
  if AValue <> nil then
  begin
    AValue.FPrimaryForm := Self;
    AValue.HostCaptionChanged;   // #485: a bar that shows the form's Caption shows this form's
    AValue.UpdateBarHost;
    AValue.FreeNotification(Self);
    SyncCaptionButtons;   // reflect current BorderIcons onto the bar immediately
    // Arm the live engine ONLY at runtime — never in the designer (dragging the
    // title bar would move/maximize the window instead of selecting it), and not
    // mid-load: when the bar comes from the .lfm this setter runs at fixup time
    // while csLoading is still set, and ArmEngine touches Monitor (premature handle
    // realization). Loaded arms it once streaming has finished.
    if not (csDesigning in ComponentState) and not (csLoading in ComponentState) then
      ArmEngine;
  end;
  // An unassigned bar takes the system's buttons with it; an assigned one gets them through
  // ArmEngine -> ApplyResizeStrategy.
  if AValue = nil then ApplyWindowFrame;
  SyncTitleBars;
end;

{ Designate (or clear) the primary application menu bar. The cross-platform split:
  on macOS the bar's TMainMenu becomes the inherited Form.Menu (LCL renders it as
  the global top-of-screen bar) and the in-window bar is hidden; everywhere else the
  in-window bar stays visible and owns shortcut dispatch via IsShortcut. }
procedure TTyForm.SetMenuBar(AValue: TTyCustomMenuBar);
begin
  if AValue = FMenuBar then Exit;
  {$IFDEF DARWIN}
  // Detach the previous bar's menu from the global bar before switching.
  if (FMenuBar <> nil) and (Menu = FMenuBar.Menu) then
    Menu := nil;
  {$ENDIF}
  {$IFDEF LCLCocoa}
  if FMenuBar <> nil then FMenuBar.RemoveHandlerOnMenuChange(@CocoaMenuBarChanged);
  FCocoaBarMenu := nil;
  {$ENDIF}
  FMenuBar := AValue;
  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
    {$IFDEF DARWIN}
    // Hand the bar's TMainMenu to the inherited Form.Menu (the global bar) and hide
    // the in-window bar; the OS draws the menu at the top of the screen.
    {$IFDEF LCLCocoa}
    CocoaMenuBarChanged(AValue);
    AValue.AddHandlerOnMenuChange(@CocoaMenuBarChanged);
    {$ELSE}
    Menu := AValue.Menu;
    {$ENDIF}
    AValue.Visible := False;
    {$ENDIF}
  end;
end;

{$IFDEF LCLCocoa}
procedure TTyForm.CocoaMenuBarChanged(Sender: TObject);
var
  barMenu: TMainMenu;
begin
  if (Sender <> FMenuBar) or (csDestroying in ComponentState) then Exit;
  barMenu := FMenuBar.Menu;
  { LCL manages native menu installation and its shortcuts through Form.Menu. An empty bar
    only clears a menu that this association supplied. }
  if (barMenu <> nil) or (Menu = FCocoaBarMenu) then Menu := barMenu;
  FCocoaBarMenu := barMenu;
end;
{$ENDIF}

function TTyForm.IsShortcut(var Message: TLMKey): Boolean;
begin
  {$IFNDEF DARWIN}
  { #9. Alt+Space opens the window menu, as it opens the system menu of a native window on
    Windows and on most Linux desktops (a window manager that binds the key itself gets it
    first, and then it never arrives here). Not on macOS: Option+Space types a no-break space
    there, and a mac window has no window menu to open. }
  if TyIsWindowMenuKey(Message.CharCode, KeyDataToShiftState(Message.KeyData))
     and (FTitleBar <> nil) and FTitleBar.Visible
     and not (csDesigning in ComponentState)
     and not IsEmbedded   // #314: Alt+Space is the window's -- the host's, not a panel's
     and FTitleBar.ShowWindowMenu then
    Exit(True);
  // Non-mac: the in-window menu bar owns dispatch. Let its TMainMenu try to match
  // and fire the shortcut first; on mac the inherited path already consults the
  // global Form.Menu (assigned in SetMenuBar), so we skip straight to inherited.
  if (FMenuBar <> nil) and (FMenuBar.Menu <> nil)
     and FMenuBar.Menu.IsShortCut(Message) then
    Exit(True);
  // #78: a menu taken out of Form.Menu keeps serving the shortcuts it served from there.
  if (FTakenMenu <> nil) and FTakenMenu.IsShortCut(Message) then
    Exit(True);
  {$ENDIF}
  Result := inherited IsShortcut(Message);
end;

{ Connect the title bar to the live engine: back-reference so the bar's mouse
  events reach the engine, capture the install DPI, and wire the caption buttons.
  Safe to call repeatedly; never runs in the designer or before load completes. }
procedure TTyForm.ArmEngine;
begin
  if (FTitleBar = nil) or TyFormIsDesigning(Self) then Exit;
  FTitleBar.FEngine := FEngine;
  if FEngine <> nil then FEngine.CaptureInstalledPPI;
  WireTitleBarButtons;
  // A bar that associated AFTER the window was shown changes the caption-drag band height,
  // so refresh the native NC strategy (no-op without a handle / off Windows).
  ApplyResizeStrategy;
end;

procedure TTyForm.Loaded;
begin
  inherited Loaded;
  // The streamed content host (the .lfm's `object Surface`, which already hosts every control as
  // its child — graphic controls included) is already wired: Notification(opInsert) took it as
  // the reader created it -- by CLASS, so a renamed or third-party surface counts and a control
  // that merely has the name does not. Every component the form owns passes through that insert,
  // so there is nothing left to look up here. (Re-finding it with FindComponent('Surface') used to
  // overwrite the wiring: a surface called anything else was dropped, and another control called
  // Surface was cast to one.)
  // A title bar associated from the .lfm had its engine-arming deferred (see
  // SetTitleBar); now that streaming has finished, wire it to the live engine.
  ArmEngine;
  SyncTitleBars;
  // A Controller streamed from the .lfm: SetController deferred during csLoading; apply now
  // that the title bar + every sub-component is assigned. (ApplyChromeTheme calls
  // ApplyWindowEffects itself, so the no-controller case still gets effects just below.)
  if FController <> nil then
    ApplyChromeTheme(FController);
  ApplyWindowEffects;   // handle exists post-load -> apply corners + shadow
  SyncCaptionButtons;   // streamed BorderIcons + bar: sync after all components loaded
end;

procedure TTyForm.InsertControl(AControl: TControl; Index: Integer);
begin
  inherited InsertControl(AControl, Index);
  // A control just became a DIRECT child of the form (bypassing the Surface). We do NOT block it —
  // library users must be free to parent to the form in code — but at DESIGN time a GRAPHIC control
  // there paints onto the form's canvas and is hidden behind the alClient Surface, so warn. Gated on
  // csDesigning + not loading (don't nag while an existing .lfm streams) + FSurface present (a
  // Surface-less form has no occlusion). The fired case is "form selected + double-click" — never a
  // live drag (which lands in the Surface), so a modal hint here is safe.
  if (csDesigning in ComponentState) and not (csLoading in ComponentState)
     and not FMovingSurfaceControls
     and (FSurface <> nil) and (AControl <> nil) and (AControl <> FSurface)
     and (AControl is TGraphicControl) then
    ShowDesignWarning(Format(rsTyGraphicControlOnForm, [AControl.ClassName]));
end;

procedure TTyForm.ShowDesignWarning(const AText: string);
begin
  MessageDlg('TyControls', AText, mtWarning, [mbOK], 0);
end;

procedure TTyForm.DoWarnSurfaceDeleted(Data: PtrInt);
begin
  ShowDesignWarning(rsTySurfaceDeleted);
end;

procedure TTyForm.UpdateFollowWatch;
{ P4 (D8 / §3.7) LIVE FOLLOW. Arm a low-frequency poll timer exactly while the bound
  controller is following the OS; free it otherwise. We POLL rather than hook a window
  message because LCL-Win32 swallows WM_SETTINGCHANGE in its own callback (it calls
  Application.IntfSettingsChange and never DeliverMessage's it to a control's WndProc) and
  drops WM_DWMCOLORIZATIONCOLORCHANGED (< WM_USER) outright — so an overridden WndProc can
  never see either. The tick is cheap (PollSystemTheme no-ops until the OS scheme/accent
  actually moves), and re-evaluated on every ApplyChromeTheme so a Light/Dark button (which
  sets Follow:=tfManual) disarms it and an Auto/System button (tfFollowSystem) re-arms it. }
begin
  if (FController <> nil) and (FController.Follow = tfFollowSystem) then
  begin
    if FFollowTimer = nil then
    begin
      FFollowTimer := TTimer.Create(nil);   // no Owner: kept off the form's component list
      FFollowTimer.Enabled := False;
      FFollowTimer.Interval := 750;          // ≤0.75s latency on an OS toggle — imperceptible
      FFollowTimer.OnTimer := @DoFollowTick;
    end;
    FFollowTimer.Enabled := True;
  end
  else
    FreeAndNil(FFollowTimer);
end;

procedure TTyForm.DoFollowTick(Sender: TObject);
{ One poll tick. PollSystemTheme re-detects the OS scheme/accent and, only when it changed,
  re-applies it to the model + repaints registered controls, returning True. On True we also
  re-apply the form's OWN chrome (its solid Color / image backdrop / glass radius live in
  ApplyChromeTheme, which Changed does not touch). The whole effect is in PollSystemTheme so
  the logic stays headless-testable; this just drives it from the clock. }
begin
  if (FController <> nil) and FController.PollSystemTheme then
    ApplyChromeTheme(FController);
end;

{ Wire the caption-button click handlers. Split out so it can run both from
  SetTitleBar and from the title bar's own ctor tail — because when the bar is
  auto-assigned via Notification(opInsert) its buttons aren't created yet. }
procedure TTyForm.WireTitleBarButtons;
begin
  if FTitleBar = nil then Exit;
  SyncCaptionButtons;                               // visibility: design-time too
  { The window's own buttons, where it has them: the whole frame, not just the bar. A bar
    created in code is armed from Notification before its constructor body has set its
    switches, so the frame applied then saw every button off; this call, from the end of that
    constructor, is the first that sees them. }
  ApplyWindowFrame;
  if csDesigning in ComponentState then Exit;       // click handlers: runtime only
  if FTitleBar.MinButton <> nil then FTitleBar.MinButton.OnClick := @DoMinimizeClick;
  if FTitleBar.MaxButton <> nil then FTitleBar.MaxButton.OnClick := @DoMaxRestoreClick;
  if FTitleBar.CloseButton <> nil then FTitleBar.CloseButton.OnClick := @DoCloseClick;
end;

procedure TTyForm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FThemeListener) then
  begin
    FThemeListener := nil;   // #314: it is going; nothing to unregister from
    if FController = nil then ParentControllerChanged;
  end;
  if (Operation = opInsert) and not (csLoading in ComponentState)
     and (FTitleBar = nil) and (AComponent.Owner = Self)
     and (AComponent is TTyCustomTitleBar) then
    TitleBar := TTyCustomTitleBar(AComponent)    // routes through SetTitleBar
  else if (Operation = opRemove) and (AComponent = FTitleBar) then
  begin
    FTitleBar.Unbind;
    FTitleBar := nil;
    if FEngine <> nil then FEngine.TitleBar := nil;
    SyncTitleBars;
    // the window's own buttons go with the bar (a window without a bar shows none)
    if not (csDestroying in ComponentState) then ApplyWindowFrame;
  end
  else if (Operation = opRemove) and (AComponent = FMenuBar) then
  begin
    {$IFDEF DARWIN}
    if Menu = FMenuBar.Menu then Menu := nil;
    {$ENDIF}
    {$IFDEF LCLCocoa}
    FCocoaBarMenu := nil;
    {$ENDIF}
    FMenuBar := nil;
  end
  else if (Operation = opInsert) and (FSurface = nil) and (AComponent.Owner = Self)
     and (AComponent is TTyCustomFormSurface) then
    FSurface := TTyCustomFormSurface(AComponent)   // wire the content host (streamed or designer-added)
  else if (Operation = opRemove) and (AComponent = FSurface) then
  begin
    FSurface := nil;   // dropped ref: the one-surface guard relaxes so undo can paste it back in
    { Deleting the host takes every control it hosted with it, so say so — but NEVER from inside this
      notification (a modal loop there breaks the designer's delete/undo bookkeeping). Queue it to run
      once the delete has finished. Undo restores by PASTING, which fires opInsert, not opRemove, so
      this cannot pop spuriously on Ctrl+Z. }
    if (csDesigning in ComponentState) and not (csDestroying in ComponentState)
       and not (csLoading in ComponentState) and not FMovingSurfaceControls then
      Application.QueueAsyncCall(@DoWarnSurfaceDeleted, 0);
  end
  else if (Operation = opRemove) and (AComponent = FController) then
  begin
    FController := nil;   // the bound controller was freed: drop the dangling ref
    // #314: an embedded form goes back to the default controller, as a Ty control does
    if not (csDestroying in ComponentState) then
    begin
      UpdateThemeListener;
      KeepEmbeddedThemed(True);
    end;
  end
  else if (Operation = opInsert) and (AComponent is TMainMenu) and (Menu = AComponent) then
  begin
    { #78: LCL has just made a TMainMenu the form owns its Form.Menu -- TCustomForm.Notification
      does that for one created at run time, and for one dropped on the form in the designer,
      which then writes Menu = ... into the .lfm. Undo it in the designer; take it out at run
      time. }
    if csDesigning in ComponentState then
      Menu := nil
    else
      TakeFormMenu;
  end
  else if (Operation = opRemove) and (AComponent = FTakenMenu) then
    FTakenMenu := nil;
end;

{ #78. A TTyForm does not use Form.Menu, LCL's native menu bar -- except on macOS, where it is the
  system menu bar MenuBar hands over. On Windows the window has no native caption area to show it
  in (the title bar is a control and the client covers the top): the bar stayed hidden until LCL
  redrew it, which it does whenever a menu item changes, and Windows then painted it over the
  form. LCL also sizes a window whose Form.Menu is set a menu bar's height taller. So a menu that
  lands in Form.Menu -- streamed from the .lfm, put there by LCL for a TMainMenu the form owns, or
  set in code before the window exists -- is taken out of it before the window is made, and keeps
  serving its shortcuts (IsShortcut): a form that relied on Form.Menu for them keeps them.
  The reference is dropped in Notification when the menu is freed: TCustomForm.SetMenu asked the
  menu for that free notification when it was assigned (Lazarus 3.0 onwards), and clearing Menu
  does not take it back. }
procedure TTyForm.TakeFormMenu;
begin
  {$IFNDEF DARWIN}
  if (Menu = nil) or TyFormIsDesigning(Self) then Exit;
  FTakenMenu := Menu;
  Menu := nil;
  {$ENDIF}
end;

procedure TTyForm.CreateWnd;
begin
  TakeFormMenu;   { #78: before LCL sizes the window and attaches the menu to it }
  inherited CreateWnd;
  {$IF DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLQt5) or DEFINED(LCLQt6)}
  ApplyResizeEdges;   { #304: before the first layout in the new window, and on every recreate }
  {$ENDIF}
  SyncEmbedding;      { #314: an embedded form's new window is a plain child from the start }
  { #452: after LCL's InitializeWnd has set AlphaBlend on the new window -- which would drop the
    key -- and on every recreate. }
  if FTransparentColor then ApplyTransparentColor;
end;

{ ---- #452: the colour key ---- }

{ #452 (review): the opacity tyControls.Transitions' fade sets, through TTyForm's own AlphaBlend
  setters when it is one -- LCL's would drop the colour key (the alpha alone, then no layered
  style at all). }
procedure TyFormSetOpacity(AForm: TCustomForm; AOn: Boolean; AValue: Byte);
begin
  if AForm is TTyForm then
  begin
    if AOn then
    begin
      TTyForm(AForm).AlphaBlend := True;
      TTyForm(AForm).AlphaBlendValue := AValue;
    end
    else
    begin
      TTyForm(AForm).AlphaBlendValue := AValue;
      TTyForm(AForm).AlphaBlend := False;
    end;
  end
  else if AOn then
  begin
    AForm.AlphaBlend := True;
    AForm.AlphaBlendValue := AValue;
  end
  else
  begin
    AForm.AlphaBlendValue := AValue;
    AForm.AlphaBlend := False;
  end;
end;

function TTyForm.ApplyTransparentColor: Boolean;
begin
  Result := False;
  if TyFormIsDesigning(Self) then Exit;   // as LCL's AlphaBlend: never on the design surface
  if not HandleAllocated then Exit;
  if IsEmbedded then Exit;                 // a layered child window is a different thing
  Result := TyApplyWindowColorKey(Self, FTransparentColor, FTransparentColorValue,
    inherited AlphaBlend, inherited AlphaBlendValue);
end;

function TTyForm.KeyedWindowEffect(const AEffect: TTyWindowEffect): TTyWindowEffect;
begin
  Result := AEffect;
  if FTransparentColor then
  begin
    Result.Shadow := False;
    Result.RadiusPx := 0;
  end;
end;

procedure TTyForm.SetTransparentColor(AValue: Boolean);
begin
  if FTransparentColor = AValue then Exit;
  FTransparentColor := AValue;
  ApplyTransparentColor;
  { the shadow and the corners follow (KeyedWindowEffect), and the frame model with them }
  if HandleAllocated and not TyFormIsDesigning(Self) then
  begin
    ApplyResizeStrategy;
    ApplyWindowEffects;
  end;
end;

procedure TTyForm.SetTransparentColorValue(AValue: TColor);
begin
  if FTransparentColorValue = AValue then Exit;
  FTransparentColorValue := AValue;
  if FTransparentColor then ApplyTransparentColor;
end;

function TTyForm.GetAlphaBlendTy: Boolean;
begin
  Result := inherited AlphaBlend;
end;

procedure TTyForm.SetAlphaBlendTy(AValue: Boolean);
begin
  if inherited AlphaBlend = AValue then Exit;
  inherited AlphaBlend := AValue;
  if FTransparentColor then ApplyTransparentColor;   // LCL's set dropped the key
end;

function TTyForm.GetAlphaBlendValueTy: Byte;
begin
  Result := inherited AlphaBlendValue;
end;

procedure TTyForm.SetAlphaBlendValueTy(AValue: Byte);
begin
  if inherited AlphaBlendValue = AValue then Exit;
  inherited AlphaBlendValue := AValue;
  if FTransparentColor then ApplyTransparentColor;
end;

procedure TTyForm.SetParent(NewParent: TWinControl);
begin
  { TCustomForm.SetParent destroys the window first and, for a visible form left without a
    parent, makes a new top-level one (CreateWnd syncs that one); what has no window -- the
    offered buttons, the engine's state, the theme registration -- follows here. }
  inherited SetParent(NewParent);
  SyncEmbedding;
  ParentControllerChanged;
end;

function TTyForm.IsEmbedded: Boolean;
begin
  Result := TyFormIsEmbedded(Self);
end;

procedure TTyForm.RestoreEmbeddedWindow(Data: PtrInt);
begin
  if IsEmbedded then TyRestoreEmbeddedWindow(Self);
end;

function TTyForm.ThemeController: TTyCustomStyleController;
begin
  if (FController <> nil) and not (csDestroying in FController.ComponentState) then
    Result := FController
  else if IsEmbedded then
    Result := TyParentController(Self)
  else
    Result := nil;
end;

procedure TTyForm.CMControlChange(var Msg: TLMessage);
begin
  inherited;
  TyControllerHostMessage(Msg);
end;

procedure TTyForm.CMControlListChange(var Msg: TLMessage);
begin
  inherited;
  TyControllerHostMessage(Msg);
end;

function TTyForm.LocalController: TTyCustomStyleController;
begin
  Result := FController;
end;

procedure TTyForm.ParentControllerChanged;
begin
  if (FController <> nil) or (csDestroying in ComponentState) then Exit;
  UpdateThemeListener;
  KeepEmbeddedThemed(False);
  TyUpdateChildControllers(Self);
end;

procedure TTyForm.SyncEmbedding;
var
  emb: Boolean;
begin
  { The designer's form is never embedded; and a form being destroyed is taken off its parent by
    TControl.Destroy with half of itself already gone -- Destroy has let go of the listener. }
  if (csDestroying in ComponentState) or TyFormIsDesigning(Self) then Exit;
  emb := IsEmbedded;
  UpdateThemeListener;
  if emb <> FEmbeddedChrome then
  begin
    FEmbeddedChrome := emb;
    if emb then
    begin
      { What a top-level window may have been left in has no meaning on a control: the engine's
        maximize (its saved bounds are screen coordinates), a roll-up, a window state. A
        maximized window is put back at the bounds it had before, first: those are the bounds
        an Align on the page falls back to, and the ones it has when it is a window again --
        not the work area's. }
      if FEngine <> nil then
      begin
        if FEngine.Maximized and not FEngine.NativeMaximized then
          BoundsRect := FEngine.SavedBounds
        else if (FEngine.Maximized or (inherited WindowState = wsMaximized))
                and (RestoredWidth > 0) and (RestoredHeight > 0) then
          SetBounds(RestoredLeft, RestoredTop, RestoredWidth, RestoredHeight);   // the system's
        FEngine.Maximized := False;
        if (FTitleBar <> nil) and (FTitleBar.MaxButton <> nil) then
          FTitleBar.MaxButton.Kind := cbkMax;
      end;
      if FRolledUp then
      begin
        FRolledUp := False;
        Constraints.MinHeight := FSavedMinHeight;
      end;
      FFullScreen := False;
      if inherited WindowState <> wsNormal then inherited WindowState := wsNormal;
      FPreEmbedColor := Color;
      FThemedColor := Color;
      if FTitleBar <> nil then FPreEmbedBarColor := FTitleBar.Color else FPreEmbedBarColor := clDefault;
      FThemedBarColor := FPreEmbedBarColor;
    end
    else
    begin
      if FEngine <> nil then
        FEngine.CaptureInstalledPPI;   // a window again: the monitor's PPI is the authority again
      { Its colours as a window: the Controller's, as ApplyChromeTheme gives them; without one,
        the ones it had before it was embedded -- unless something else set them meanwhile. }
      if FController <> nil then
        ThemeChromeColors(FController)
      else
      begin
        if Color = FThemedColor then Color := FPreEmbedColor;
        if (FTitleBar <> nil) and (FTitleBar.Color = FThemedBarColor) then
          FTitleBar.Color := FPreEmbedBarColor;
      end;
      FEmbeddedThemeKey := '';
    end;
    SyncCaptionButtons;              // embedded: close only; a window: what BorderIcons offers
    if FTitleBar <> nil then FTitleBar.SyncSystemButtons;
    if not (csLoading in ComponentState) then KeepEmbeddedThemed(True);
    { A window again: its frame, zone and effects come from the show of its new window (DoShow),
      straight away for a visible form taken out of its parent, at the next Show for a hidden
      one -- the way a form created top-level gets them. }
  end;
  if emb and HandleAllocated then
    ApplyResizeStrategy;   // the embedded branch: no frame, no subclass, no zone (idempotent)
end;

procedure TTyForm.UpdateThemeListener;
var
  want: TTyCustomStyleController;
begin
  if IsEmbedded and not (csDestroying in ComponentState) then
    want := ThemeController
  else
    want := nil;
  if want <> FThemeListener then
  begin
    if FThemeListener <> nil then
    begin
      FThemeListener.UnregisterStyleable(Self);
      { the Controller's own notification stays: it is what drops FController }
      if FThemeListener <> FController then FThemeListener.RemoveFreeNotification(Self);
    end;
    FThemeListener := want;
    if want <> nil then want.RegisterStyleable(Self);
  end;
  { The free notification is what clears FThemeListener if the controller goes first (the
    default one too, at shutdown). Asked again even when nothing changed: SetController lets go
    of the notification of the Controller it replaces, which can be the one still listened to. }
  if FThemeListener <> nil then FThemeListener.FreeNotification(Self);
end;

procedure TTyForm.UpdateShowing;
begin
  inherited UpdateShowing;
  QueueEmbeddedCheck;
end;

procedure TTyForm.AdjustSize;
begin
  inherited AdjustSize;
  QueueEmbeddedCheck;
end;

procedure TTyForm.QueueEmbeddedCheck;
begin
  if FEmbedCheckQueued or TyFormIsDesigning(Self)
     or ([csDestroying, csLoading] * ComponentState <> []) then Exit;
  if (IsEmbedded <> FEmbeddedChrome)
     or (HandleAllocated and IsEmbedded and not TyEmbeddedWindowIsChild(Self)) then
  begin
    FEmbedCheckQueued := True;
    Application.QueueAsyncCall(@CheckEmbeddedWindow, 0);
  end;
end;

procedure TTyForm.CheckEmbeddedWindow(Data: PtrInt);
begin
  FEmbedCheckQueued := False;
  if (csDestroying in ComponentState) or TyFormIsDesigning(Self) then Exit;
  if HandleAllocated and IsEmbedded and not TyEmbeddedWindowIsChild(Self) then
    RecreateWnd(Self)   // CreateWnd makes a child window and syncs the chrome to it
  else
    SyncEmbedding;
end;

procedure TTyForm.PaintWindow(DC: HDC);
begin
  { TCustomForm.PaintWindow, which calls no inherited either, with OnPaint after Paint. }
  Canvas.Handle := DC;
  try
    Paint;
    if not TyFormIsDesigning(Self) and Assigned(OnPaint) then
      OnPaint(Self);
    if Designer <> nil then Designer.PaintGrid;
  finally
    Canvas.Handle := 0;
  end;
end;

procedure TTyForm.ThemeChromeColors(ACtrl: TTyCustomStyleController);
var
  bg, tbBg: TTyStyleSet;
begin
  if FTitleBar <> nil then
  begin
    { Density axis: with no explicit TitleHeight, re-derive the bar height from the active
      controller -- classic keeps 32 (byte-identical no-op), modern grows to --titlebar-height.
      Runtime only (the designer must not mutate the streamed bar's Height). DPI-scaled the same way
      EffectiveButtonWidthPx scales its metric (MulDiv by Font.PixelsPerInch), so it agrees with the
      HandleChangeBounds cross-monitor rescale instead of clobbering it. }
    if (not FTitleHeightExplicit) and not TyFormIsDesigning(Self) then
      FTitleBar.Height := MulDiv(TyTitleBarHeightFor(ACtrl), FTitleBar.Font.PixelsPerInch, 96);
    { Theme the title bar's OWN LCL Color, not just the form's. A windowed control hosted on
      the bar (a theme switcher, a light/dark toggle, a ghost button in its transparent state)
      erases its unpainted background to its PARENT's LCL Color -- if that stays the default
      clBtnFace the child shows a jarring OS-grey strip on top of the themed bar. Match it to the
      resolved title-bar surface (fall back to the form surface) so those areas read as themed. }
    tbBg := ACtrl.Model.ResolveStyle('TyTitleBar', '', []);
    if (tpBackground in tbBg.Present) and (tbBg.Background.Kind = tfkSolid) then
      FTitleBar.Color := TyColorToLCL(tbBg.Background.Color)
    else
    begin
      // TyForm fallback: the form's OWN style — StyleOverride included, so an overridden
      // window background carries into the bar's erase colour too.
      tbBg := ResolveChromeStyle(ACtrl);
      if (tpBackground in tbBg.Present) and (tbBg.Background.Kind = tfkSolid) then
        FTitleBar.Color := TyColorToLCL(tbBg.Background.Color);
    end;
  end;
  bg := ResolveChromeStyle(ACtrl);
  if (tpBackground in bg.Present) and (bg.Background.Kind = tfkSolid) then
    Color := TyColorToLCL(bg.Background.Color);
end;

procedure TTyForm.KeepEmbeddedThemed(AForce: Boolean);
var
  ctrl: TTyCustomStyleController;
  key: string;
begin
  if FInEmbeddedTheme or not IsEmbedded
     or ([csLoading, csDestroying, csDesigning] * ComponentState <> []) then Exit;
  { Only when what the background is resolved from moved (or the form was just embedded): the
    controller -- its own, or the default one -- its theme, the StyleOverride. Most Invalidates
    are none of these, and re-deriving the bar's height on each would undo a TitleBar.Height set
    in code long before the next theme switch would, as ApplyChromeTheme does for a top-level
    form. A theme change made on its own Controller reaches a top-level form only through
    ApplyChromeTheme; an embedded one follows it here, as it follows the default theme. }
  ctrl := ThemeController;
  key := Format('%p|%u|%s', [Pointer(ctrl), ctrl.Model.ThemeVersion, FStyleOverride]);
  if (key = FEmbeddedThemeKey) and not AForce then Exit;
  FEmbeddedThemeKey := key;
  FInEmbeddedTheme := True;
  try
    ThemeChromeColors(ctrl);
    FThemedColor := Color;
    if FTitleBar <> nil then FThemedBarColor := FTitleBar.Color;
  finally
    FInEmbeddedTheme := False;
  end;
end;

{ The minimize button's action, and the double-click's when the platform says minimize. }
procedure TTyForm.MinimizeWindow;
begin
  { #314: nothing to minimize on a control -- Windows made the embedded form an iconic MDI-style
    child, macOS would send the HOST window to the Dock. }
  if IsEmbedded then Exit;
  { The platform's own minimize first: macOS sends THIS window to the Dock. (LCL-Cocoa's
    Application.Minimize is NSApp.hide -- the whole application.) }
  if TyMinimizeWindow(Self) then Exit;
  // A borderless (bsNone) window minimized via WindowState shrinks to the legacy bottom-left
  // desktop box, NOT the taskbar. For the main form, minimize the whole app (LCL routes it to the
  // taskbar button); a secondary form falls back to the plain window state.
  if Application.MainForm = Self then
    Application.Minimize
  else
    WindowState := wsMinimized;
end;

procedure TTyForm.DoMinimizeClick(Sender: TObject);
begin
  MinimizeWindow;
end;

procedure TTyForm.DoMaxRestoreClick(Sender: TObject);
begin
  if not FResizable then Exit;   // a fixed window can't maximize; the engine asks CanMaximize
  if FEngine <> nil then FEngine.ToggleMaximize;
end;

procedure TTyForm.DoCloseClick(Sender: TObject);
begin Close; end;

procedure TTyForm.FormIconChanged(Sender: TObject);
begin
  Perform(CM_ICONCHANGED, 0, 0);
end;

procedure TTyForm.CMIconChanged(var Message: TLMessage);
var
  i: Integer;
begin
  inherited;
  if FBars <> nil then
    for i := 0 to FBars.Count - 1 do
      TTyCustomTitleBar(FBars[i]).HostIconChanged;
  if (FTitleBar <> nil) and (FTitleBar.FBarHost <> Self) then
    FTitleBar.HostIconChanged;
end;

procedure TTyForm.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (FEngine <> nil) and not (csDesigning in ComponentState) then
    FEngine.FormMouseDown(Button, Shift, X, Y);
end;

procedure TTyForm.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if (FEngine <> nil) and not (csDesigning in ComponentState) then
    FEngine.FormMouseMove(Shift, X, Y);
end;

procedure TTyForm.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (FEngine <> nil) and not (csDesigning in ComponentState) then
    FEngine.FormMouseUp(Button, Shift, X, Y);
end;

procedure TTyForm.DoOnChangeBounds;
begin
  inherited DoOnChangeBounds;
  FGlassKey := '';   // client size changed -> next Paint resnapshots the backdrop
  if (FEngine <> nil) and not TyFormIsDesigning(Self) then
    FEngine.HandleChangeBounds;
end;

procedure TTyForm.Resizing(State: TWindowState);
var
  reportedState: TWindowState;
  {$IFDEF LCLWin32}
  wasShowing: Boolean;
  {$ENDIF}
begin
  if IsEmbedded then
  begin
    { #314. Code that holds the form as a TForm (or TCustomForm) sets WindowState past
      SetWindowStateTy -- a property is bound to the type it is read through -- and the LCL
      shows the child maximized over its parent's client, or as an iconic MDI-style box. The
      window reports it here; it is put back to normal at once, so WindowState stays wsNormal
      and OnWindowStateChange does not fire. }
    if (State <> wsNormal) and not FRestoringEmbedded and not (csDesigning in ComponentState) then
    begin
      FRestoringEmbedded := True;
      try
        inherited WindowState := wsNormal;   // the field, and the window shown normal again
      finally
        FRestoringEmbedded := False;
      end;
      { A minimize is still under way while it reports itself, and overrides a restore asked
        for from inside it: the window is looked at again once the message is done with. }
      Application.QueueAsyncCall(@RestoreEmbeddedWindow, 0);
    end;
    inherited Resizing(wsNormal);
    Exit;   // a child's size reports say nothing of a window state (the engine is not told)
  end;
  { #193: the engine's maximize is a plain SetBounds, so the widgetset reports every size change
    of the maximized window as wsNormal; WindowState stays wsMaximized through them, as it does
    through the system's own. Nor does a show change it: the window is shown as WindowState
    says, and the wsNormal heard in it is the engine adopting a wsMaximized (its SetBounds,
    before the maximize is its own) -- it used to turn WindowState wsNormal and fire
    OnWindowStateChange at the start of every form designed maximized. The engine below hears
    the report as it came. }
  if not (FShowingUp and (State = wsNormal)) then
  begin
    {$IFDEF LCLWin32}
    wasShowing := Showing;
    {$ENDIF}
    reportedState := State;
    if (State = wsNormal) and EngineOwnsMaximize then
      reportedState := wsMaximized;
    inherited Resizing(reportedState);
    {$IFDEF LCLWin32}
    // OnWindowStateChange can synchronously restore the window. Keep the newer state.
    if wasShowing and (inherited WindowState <> reportedState) then Exit;
    {$ENDIF}
  end;
  if (FEngine = nil) or TyFormIsDesigning(Self) then Exit;
  {$IFDEF LCLGtk2}
  { LCL-GTK2 does not ask the window which state it is in: every size report carries the form's
    own WindowState back (SendSizeNotificationToLCL). A wsMaximized while the engine owns the
    maximize is that echo -- the window manager has maximized nothing -- and taking it for the
    system's maximize handed the way back to a window manager that had none to undo (#304: the
    ring taken off for the maximize resizes the window once more, and its report came back
    so). }
  if (State = wsMaximized) and EngineOwnsMaximize then Exit;
  {$ENDIF}
  { wsMinimized / wsFullScreen are deliberately NOT forwarded: minimizing a maximized window
    must not make the chrome forget it was maximized (Windows restores it straight back to
    maximized, and reports wsMaximized again when it does). }
  case State of
    wsMaximized: FEngine.SyncNativeMaximized(True);
    wsNormal:    FEngine.SyncNativeMaximized(False);
  end;
  { The system's full screen gives its own title bar its own look back (TyApplyWindowFrame).
    The widgetset reports going in and coming out here and nowhere else. }
  if (State = wsFullScreen) <> FFullScreen then
  begin
    FFullScreen := State = wsFullScreen;
    ApplyWindowFrame;
    {$IF DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLQt5) or DEFINED(LCLQt6)}
    ApplyResizeEdges;   // #304: no resize zone in full screen
    {$ENDIF}
  end;
end;

procedure TTyForm.DoConstraintsChange(Sender: TObject);
begin
  inherited DoConstraintsChange(Sender);
  if not (csLoading in ComponentState) then ApplyWindowFrame;   // Loaded applies it once streaming is done
end;

{$IF DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLQt5) or DEFINED(LCLQt6)}
procedure TTyForm.AdjustClientRect(var ARect: TRect);
var
  zone: Integer;
  maxed: Boolean;
begin
  inherited AdjustClientRect(ARect);
  // The resize gutter (zone + maximized state live on the chrome engine), only where the
  // widgetset does not keep the zone (FEdgeGutter, set by ApplyResizeEdges).
  if FEngine <> nil then
  begin
    zone := FEngine.BorderZonePx;
    maxed := FEngine.Maximized;
  end
  else
  begin
    zone := MulDiv(6, Font.PixelsPerInch, 96);
    maxed := False;
  end;
  // #314: never on an embedded form, whatever the last window's answer was
  ARect := TyResizeGutterRect(ARect, zone, ResizableInForce, maxed, FEdgeGutter and not IsEmbedded);
end;

procedure TTyForm.ApplyResizeEdges(AMaximizing: Boolean);
var
  zone: Integer;
  mode: TTyEdgeZoneMode;
  eff: TTyEdgeZoneEffect;
  wasGutter: Boolean;
begin
  { Not in the designer: the design surface is the IDE's window, and the form it shows is the
    client -- coordinates and anchors are relative to it there as they are at run time, and
    ClientWidth / ClientHeight stream as on every other platform. }
  if TyFormIsDesigning(Self) then Exit;
  if not HandleAllocated then Exit;   // CreateWnd applies it once there is a window
  { #314: none for an embedded form. Its widget is no window, so the widgetset refuses the zone
    (ezmNone) -- which used to switch the gutter on and inset the form 6 px inside its page,
    with a band that resized it there. }
  if FEngine <> nil then
    zone := TyFormEdgeZone(FEngine.BorderZonePx, ResizableInForce, FEngine.Maximized or AMaximizing,
      FRolledUp, FFullScreen, IsEmbedded)
  else
    zone := 0;
  if zone > 0 then
    mode := TySetResizeEdges(Self, zone, @FEngine.EdgeMouse)
  else
    mode := TySetResizeEdges(Self, 0, nil);
  eff := TyEdgeZoneEffect(zone, mode);
  wasGutter := FEdgeGutter;
  FEdgeGutter := eff.Gutter;
  if FEngine <> nil then FEngine.EdgesByWidgetset := eff.ByWidgetset;
  if eff.ClientInset <> FClientInset then
  begin
    { The client is a different size inside the same window: LCL hears of a window resize, not
      of this, so the cached client rect is dropped and the children aligned anew. }
    FClientInset := eff.ClientInset;
    InvalidateClientRectCache(True);
    DoAdjustClientRectChange;
  end
  else if FEdgeGutter <> wasGutter then
    ReAlign;
end;

{$IFDEF LCLGtk2}
function TTyForm.GetClientOrigin: TPoint;
begin
  Result := inherited GetClientOrigin;
  if (FClientInset > 0) and (Result.X = Left) and (Result.Y = Top) then
  begin
    Inc(Result.X, FClientInset);
    Inc(Result.Y, FClientInset);
  end;
end;
{$ENDIF}

procedure TTyForm.DestroyWnd;
begin
  { Off the window while it is still there: the widgetset's hooks are on its widgets. }
  if HandleAllocated and not (csDesigning in ComponentState) then
    TySetResizeEdges(Self, 0, nil);
  FClientInset := 0;
  FEdgeGutter := False;   // #314: the next window answers for itself (ApplyResizeEdges)
  if FEngine <> nil then FEngine.EdgesByWidgetset := False;
  inherited DestroyWnd;
end;

procedure TTyForm.CMMouseEnter(var Message: TLMessage);
begin
  inherited;
  if (FEngine <> nil) and not (csDesigning in ComponentState) then
    FEngine.ClearResizeCursor;   // #15: drop a resize cursor left stuck by a closed popup menu
end;

procedure TTyForm.Activate;
begin
  inherited Activate;
  if (FEngine <> nil) and not (csDesigning in ComponentState) then
    FEngine.ClearResizeCursor;   // #15: same, for a menu that briefly took window activation
end;
{$ENDIF}

function TTyForm.GetTitleHeight: Integer;
begin
  if FTitleBar <> nil then Result := FTitleBar.Height else Result := 0;
end;

procedure TTyForm.ToggleRollUp;
var
  th: Integer;
begin
  if IsEmbedded then Exit;   // #314: its height is its parent's to give (Align, anchors)
  th := GetTitleHeight;
  if th <= 0 then Exit;   // no title bar -> nothing to roll up to
  if FRolledUp then
  begin
    FRolledUp := False;
    ApplyResizeStrategy;                        // restore WS_THICKFRAME BEFORE growing back
    Constraints.MinHeight := FSavedMinHeight;
    if FUnrolledHeight > th then Height := FUnrolledHeight;
  end
  else
  begin
    if Height <= th then Exit;   // already at/under the title bar height -> nothing to collapse
    FUnrolledHeight := Height;
    // A shown WS_THICKFRAME window won't shrink below the OS sizing-border minimum, which leaves a
    // content sliver under the title bar (Constraints can't override it). Drop the thick frame
    // while rolled (via ApplyResizeStrategy reading FRolledUp) so it collapses to exactly the title
    // bar; also lower Constraints.MinHeight. Both restored on unroll.
    FSavedMinHeight := Constraints.MinHeight;
    Constraints.MinHeight := th;
    FRolledUp := True;
    ApplyResizeStrategy;                        // strip WS_THICKFRAME BEFORE shrinking
    Height := th;
  end;
  ApplyWindowEffects;   // OS corners follow the new height
end;

procedure TTyForm.SetTitleHeight(AValue: Integer);
var ppi: Integer;
begin
  FTitleHeightExplicit := True;   // an explicit set (code/.lfm) pins the height, overriding the density metric
  { a6256. Remember the pin in LOGICAL px so a later monitor crossing can DERIVE the device
    height from it (see TyTitleBarDeviceHeight) instead of multiplying the running value.
    At 96 PPI -- the designer, the .lfm, and every single-monitor 100% run -- this is the
    identity, so nothing about the existing behaviour moves. }
  ppi := 96;
  if FTitleBar <> nil then ppi := FTitleBar.Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  FTitleHeightLogical := MulDiv(AValue, 96, ppi);
  if (FTitleBar <> nil) and (FTitleBar.Height <> AValue) then FTitleBar.Height := AValue;
end;

procedure TTyForm.SetResizable(AValue: Boolean);
begin
  if FResizable = AValue then Exit;
  FResizable := AValue;
  SyncCaptionButtons;   // Resizable gates the maximize button (hide, not just disable)
  ApplyResizeStrategy;   // per-platform style toggle (Windows: WS_THICKFRAME + NC subclass)
end;

function TTyForm.GetBorderStyleTy: TFormBorderStyle;
begin
  Result := FBorderStyleTy;
end;

procedure TTyForm.SetBorderStyleTy(AValue: TFormBorderStyle);
begin
  // the window itself is borderless whatever is asked; the style is the chrome's (#486)
  if inherited BorderStyle <> bsNone then inherited BorderStyle := bsNone;
  if FBorderStyleTy = AValue then Exit;
  FBorderStyleTy := AValue;
  SyncCaptionButtons;    // the buttons it offers
  ApplyResizeStrategy;   // the sizing frame, as SetResizable
end;

function TTyForm.ResizableInForce: Boolean;
begin
  Result := FResizable and not (FBorderStyleTy in [bsSingle, bsDialog, bsToolWindow]);
end;

function TTyForm.BorderIconsInForce: TBorderIcons;
begin
  Result := BorderIcons;
  if FBorderStyleTy in [bsDialog, bsToolWindow, bsSizeToolWin] then
    Result := Result - [biMinimize, biMaximize];
end;

procedure TTyForm.TextChanged;
begin
  inherited TextChanged;
  if FTitleBar <> nil then FTitleBar.HostCaptionChanged;   // #485
end;

function TTyForm.GetBorderIconsTy: TBorderIcons;
begin Result := inherited BorderIcons; end;

function TTyForm.GetWindowStateTy: TWindowState;
begin
  { #314: wsNormal for an embedded form, whatever the field holds -- TCustomForm's setter, which
    a TForm reference reaches, writes it; a hidden form has no window to report it back
    through, and the field is set right only at its show (AdoptInitialWindowState). }
  if IsEmbedded then
    Result := wsNormal
  else
    Result := inherited WindowState;
end;

procedure TTyForm.SetWindowStateTy(AValue: TWindowState);
begin
  { #314: an embedded form is not a window -- Windows maximized it over its parent's client and
    minimized it into an MDI-style icon. It stays wsNormal; a value streamed from the .lfm is
    dropped at its show (AdoptInitialWindowState). }
  if (AValue <> wsNormal) and IsEmbedded then Exit;
  // Let WM_SIZE report a native restore so LCL fires OnWindowStateChange. Assigning
  // the inherited property would write the new state before the report arrives.
  if (AValue = wsNormal) and (inherited WindowState = wsMaximized) and
     not (csDesigning in ComponentState) and TyToggleNativeMaximize(Self, True) then Exit;
  { #193: the system holds no maximize of the engine's to undo -- asked to show the window
    normal, it finds it normal already and does nothing -- so the engine undoes its own. }
  if (AValue = wsNormal) and EngineOwnsMaximize then
  begin
    // a minimized window is the system's to bring back first: as the engine left it, maximized
    if inherited WindowState = wsMinimized then
      inherited WindowState := wsNormal;
    FEngine.RestoreFromWorkArea;
  end
  else
    inherited WindowState := AValue;
end;

function TTyForm.EngineOwnsMaximize: Boolean;
begin
  Result := (FEngine <> nil) and not (csDesigning in ComponentState)
    and FEngine.Maximized and not FEngine.NativeMaximized;
end;

procedure TTyForm.EngineMaximizeChanged(AMaximized: Boolean);
const
  States: array[Boolean] of TWindowState = (wsNormal, wsMaximized);
begin
  { Not while a show is under way: the widgetset is about to read WindowState and would maximize
    the window itself (AdoptInitialWindowState). CMShowingChanged says it afterwards. }
  if FShowingUp then Exit;
  if Showing then
    inherited Resizing(States[AMaximized])   // what the widgetset calls for the system's maximize
  else
    inherited WindowState := States[AMaximized];   // hidden: the field alone, as LCL keeps it
end;

procedure TTyForm.CMShowingChanged(var Message: TLMessage);
var
  h: TNotifyEvent;
begin
  FShowingUp := Showing and not TyFormIsDesigning(Self);
  try
    inherited CMShowingChanged(Message);
  finally
    FShowingUp := False;
  end;
  if Showing and EngineOwnsMaximize and (inherited WindowState = wsNormal) then
  begin
    { The window is up, maximized by the engine. WindowState was wsMaximized all along to the
      application -- it was wsNormal only for the widgetset to read -- so it changes without an
      OnWindowStateChange, as a form LCL shows maximized changes without one. }
    h := OnWindowStateChange;
    OnWindowStateChange := nil;
    try
      inherited Resizing(wsMaximized);
    finally
      OnWindowStateChange := h;
    end;
  end;
end;

class procedure TTyForm.WSRegisterClass;
begin
  inherited WSRegisterClass;
  TyRegisterFormWidgetset(TTyForm);
end;

procedure TTyForm.CMTyNcEnvironmentChanged(var Message: TLMessage);
begin
  ApplyWindowEffects;    // the shadow's frame extension asks for composition too
  ApplyResizeStrategy;
end;

procedure TTyForm.SetBorderIconsTy(AValue: TBorderIcons);
begin
  inherited BorderIcons := AValue;
  SyncCaptionButtons;
  // biMaximize also drives the window's WS_MAXIMIZEBOX — which is what lets the OS maximize it
  // (Aero Snap to the top edge, Win+Up). The inherited setter recomputes that bit from BorderIcons
  // ALONE, ignoring Resizable, so re-assert our own combination on top of it.
  ApplyResizeStrategy;
end;

procedure TTyForm.SyncCaptionButtons;
begin
  if FTitleBar = nil then Exit;
  { OFFER, do not write the switches. The bar's ShowMinimize/ShowMaximize/ShowClose are the
    user's -- a designer-set False streams into the bar before Loaded runs this -- and writing
    them from here is exactly what used to throw that False away on every start. }
  { Maximize is offered by Resizable and the icons in force, not by the edges: a bsSingle form
    keeps its maximize button (review of #486). }
  FTitleBar.OfferedButtons := TyOfferedCaptionButtons(BorderIconsInForce, FResizable,
    IsEmbedded);
end;

function TTyForm.CanMaximize: Boolean;
begin
  Result := FResizable and (biMaximize in BorderIconsInForce)
    and ((FTitleBar = nil) or FTitleBar.ShowMaximize)
    and not IsEmbedded;   // #314
end;

procedure TTyForm.ApplyResizeStrategy;
{$IFDEF LCLWin32}
var
  capH, zone: Integer;
  resiz, workAreaMaximized: Boolean;
  ctrl: TTyCustomStyleController;
  eff: TTyWindowEffect;
  frame: TTyNcFrame;
{$ENDIF}
begin
  if TyFormIsDesigning(Self) then Exit;   // never poke the window on the design surface
  if IsEmbedded then
  begin
    { #314. A form on another control is a child window like any Ty container's: no frame or
      caption styles, no NC subclass (the host's edge passthrough adopts its window as any other
      child), no resize zone or gutter on GTK / Qt, no frame of the system's (macOS: the window
      there is the host's). }
    TyNcApplyEmbedded(Self);
    {$IF DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLQt5) or DEFINED(LCLQt6)}
    ApplyResizeEdges;   // zone 0 (TyFormEdgeZone)
    {$ENDIF}
    if FTitleBar <> nil then FTitleBar.SyncSystemButtons;
    Exit;
  end;
  {$IFDEF LCLWin32}
  // Win32 widgetset native NC resize: assert/clear WS_THICKFRAME per FResizable + (re)install the HWND
  // subclass that handles WM_NCCALCSIZE/WM_NCHITTEST (see tyControls.Win32WS / the B1 note).
  // Caption-drag band height = the title bar's height when one is associated, else 0 (no caption
  // zone). Guarded by HandleAllocated (the helper also no-ops without a handle).
  if HandleAllocated then
  begin
    if FTitleBar <> nil then capH := FTitleBar.Height else capH := 0;
    if FEngine <> nil then zone := FEngine.BorderZonePx
    else zone := MulDiv(6, Font.PixelsPerInch, 96);
    // A rolled-up (window-shade) window drops WS_THICKFRAME: its sizing border enforces an OS
    // minimum window height that would otherwise leave a content sliver under the title bar, and
    // a collapsed window needs no edge-resize anyway. Restored when unrolled.
    resiz := ResizableInForce and not FRolledUp;
    { The frame model (#313) -- TyNcFrameFor holds the whole rule and why: no system frame on
      Windows 10 and older, the top-only frame on 11 or when a theme asks for it
      (window-frame: system), none and no WS_CAPTION with window-shadow: false, on XP, or with
      composition off. The shadow and window-frame come from the same resolve (chrome style incl.
      StyleOverride) and the same controller fallback as ApplyWindowEffects, so the two stay in
      lock-step across first show / theme switch / live override flip / maximize-restore. }
    if FController <> nil then ctrl := FController else ctrl := TyDefaultController;
    eff := KeyedWindowEffect(TyResolveWindowEffect(ResolveChromeStyle(ctrl), False));   // #452
    // The NC subclass reads IsZoomed for native maximize, even before WM_SIZE reaches LCL.
    workAreaMaximized := (FEngine <> nil) and FEngine.Maximized and not FEngine.NativeMaximized;
    frame := TyNcFrameFor(TyOsFrameKind, TyDwmComposition, eff.Shadow, resiz,
      workAreaMaximized, eff.FrameMode);
    TyNcApplyResize(Self, resiz, zone, capH,
      workAreaMaximized,
      CanMaximize and not FRolledUp,            // allow native maximize (WS_MAXIMIZEBOX): the button's presence
      frame.Model, frame.Caption, frame.ZoneInClient);
    { LCL sets WS_MINIMIZEBOX from the raw BorderIcons, so Windows (Win+Down, the taskbar button)
      could minimize a dialog that offers no minimize button (review of #486). }
    TyApplyMinimizeBox(Self, biMinimize in BorderIconsInForce);
  end;
  {$ENDIF}
  {$IF DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLQt5) or DEFINED(LCLQt6)}
  ApplyResizeEdges;   // #304: GTK/Qt draw no frame; the window's own zone holds the edges
  {$ENDIF}
  // Every platform: the frame the system draws, where it draws one for us -- on macOS a titled
  // window with a transparent, full-size title bar (TyApplyWindowFrame). GTK/Qt draw none.
  ApplyWindowFrame;
end;

function TTyForm.WindowFrame: TTyWindowFrame;
var
  offered: TTyCaptionButtonFlags;
begin
  Result := Default(TTyWindowFrame);
  Result.Resizable := ResizableInForce and not FRolledUp;
  if FTitleBar <> nil then
  begin
    Result.CanClose := FTitleBar.WantsButton(cbfClose);
    Result.CanMinimize := FTitleBar.WantsButton(cbfMinimize);
    Result.SystemButtons := FTitleBar.UsesSystemButtons;
  end
  else
  begin
    offered := TyResolveCaptionButtons(BorderIconsInForce, FResizable);
    Result.CanClose := cbfClose in offered;
    Result.CanMinimize := cbfMinimize in offered;
  end;
  Result.CanMaximize := CanMaximize and not FRolledUp;
  Result.FullScreen := FFullScreen;
  { No narrower than the title bar's content needs -- or than Constraints ask, if that is more. }
  Result.MinSize.cx := Constraints.MinWidth;
  Result.MinSize.cy := Constraints.MinHeight;
  if (FTitleBar <> nil) and (FTitleBar.MinFormWidth > Result.MinSize.cx) then
    Result.MinSize.cx := FTitleBar.MinFormWidth;
end;

procedure TTyForm.ApplyWindowFrame;
begin
  if TyFormIsDesigning(Self) then Exit;   // never restyle the IDE's design surface
  { #314: an embedded form's view is in the HOST's window, whose frame is the host's. }
  if not IsEmbedded then TyApplyWindowFrame(Self, WindowFrame);
  if FTitleBar <> nil then FTitleBar.SyncSystemButtons;
end;

function TTyForm.GlassBackdrop: TBGRABitmap;
begin
  Result := FGlassBackdrop;
end;

function TTyForm.GlassSharpBackdrop: TBGRABitmap;
begin
  Result := FSharpBackdrop;
end;

function TTyForm.GlassClientOrigin: TPoint;
begin
  Result := ClientOrigin;
end;

function TTyForm.GlassUnderTitlebar: Boolean;
begin
  Result := (FController <> nil)
    and ResolveChromeStyle(FController).BackgroundUnderTitlebar;
end;

procedure TTyForm.RebuildBackdrop;
var
  bg: TTyStyleSet;
  P: TTyPainter;
  blurDev: Integer;
  newKey: string;
  sc: TTyCanvasScale;
  ctrl: TTyCustomStyleController;
begin
  // Non-image (or no controller): no photo backdrop -> drop any stale snapshot and bail.
  ctrl := ThemeController;   // #314: an embedded form's background comes from the default one
  if ctrl = nil then
  begin
    FreeAndNil(FSharpBackdrop);
    FreeAndNil(FGlassBackdrop);
    FGlassKey := '';
    Exit;
  end;
  bg := ResolveChromeStyle(ctrl);
  if not ((tpBackground in bg.Present) and (bg.Background.Kind = tfkImage)) then
  begin
    FreeAndNil(FSharpBackdrop);   // non-image theme: drop any stale backdrop
    FreeAndNil(FGlassBackdrop);
    FGlassKey := '';
    Exit;
  end;
  if (ClientWidth <= 0) or (ClientHeight <= 0) then Exit;   // not laid out yet — nothing to snapshot
  // FSharpBackdrop is the photo base EVERY control samples for its corners, so build it for
  // ANY image theme; the once-blurred FGlassBackdrop is built only when the theme uses glass.
  // Keyed on image+client-size+blur so it rebuilds only when something changes (the blur
  // dev-px is in the key, so an image->image switch that drops glass rebuilds + frees the old
  // blurred backdrop). When the key is unchanged the snapshot is already current — skip.
  blurDev := MulDiv(FGlassBlurLogical, Font.PixelsPerInch, 96);
  { The controls sample the backdrops in DEVICE pixels, at S times their layout offset (#83), so
    the snapshot is taken at the device scale of the form's own canvas -- the screen it is on --
    and the blur is S times as wide, for the same frost in layout pixels. A change of S (the
    window moved to another screen) is in the key. }
  sc := TyCanvasDeviceScale(Canvas);
  if sc.Scale < 1 then sc.Scale := 1;
  newKey := bg.Background.ImagePath + '|' + IntToStr(ClientWidth) + 'x'
    + IntToStr(ClientHeight) + '|' + IntToStr(blurDev) + '|' + IntToStr(sc.Scale);
  if (FSharpBackdrop <> nil) and (newKey = FGlassKey) then Exit;
  // Build the snapshot OFFSCREEN. CRITICAL: pass a NIL canvas so EndPaint does NOT blit to
  // any DC (the form is WS_CLIPCHILDREN — drawing the photo here, outside a WM_PAINT, would
  // be erased or clobber the children); it still frees the painter's internal bitmap, which
  // TTyPainter only releases in EndPaint (no destructor), so this also avoids a leak. We
  // Duplicate the composited image BEFORE EndPaint frees P.Bitmap.
  P := TTyPainter.Create;
  try
    P.BeginPaintScaled(nil, Rect(0, 0, ClientWidth, ClientHeight), Font.PixelsPerInch, sc);
    P.FillBackground(Rect(0, 0, ClientWidth, ClientHeight), bg.Background, 0);
    FreeAndNil(FSharpBackdrop);
    FreeAndNil(FGlassBackdrop);
    FSharpBackdrop := P.Bitmap.Duplicate as TBGRABitmap;  // photo base (all controls)
    if FGlassBlurLogical > 0 then
    begin
      if blurDev > 0 then
        FGlassBackdrop := FSharpBackdrop.FilterBlurRadial(blurDev * sc.Scale, rbFast) as TBGRABitmap
      else
        FGlassBackdrop := FSharpBackdrop.Duplicate as TBGRABitmap;
    end;
    FGlassKey := newKey;
    P.EndPaint;   // nil canvas -> no blit, just frees P.Bitmap (avoids the leak)
  finally
    P.Free;
  end;
end;

procedure TTyForm.EnsureBackdrop;
begin
  RebuildBackdrop;
end;

function TTyForm.PaintBackgroundInto(ABmp: TBGRABitmap; AScale: Integer): Boolean;
var
  bg: TTyStyleSet;
  P: TTyPainter;
  r: TRect;
  sc: TTyCanvasScale;
  ctrl: TTyCustomStyleController;
begin
  Result := False;
  { #314: an embedded form without a Controller is themed by the default controller, as every
    Ty control on it is; a top-level one without one keeps its LCL Color. }
  ctrl := ThemeController;
  if (ABmp = nil) or (ctrl = nil) then Exit;
  bg := ResolveChromeStyle(ctrl);
  if not (tpBackground in bg.Present) then Exit;
  if AScale < 1 then AScale := 1;
  { no canvas to ask: the scale is the caller's, the rectangle the layout one (#83) }
  sc.Scale := AScale;
  sc.DeviceUnits := False;
  r := Rect(0, 0, ABmp.Width div AScale, ABmp.Height div AScale);
  P := TTyPainter.Create;
  try
    P.BeginPaintOnScaled(nil, r, Font.PixelsPerInch, ABmp, sc);
    P.FillBackground(r, bg.Background, 0);
    // Themed window frame (non-image themes; e.g. the XP Luna blue border). The title bar
    // covers the top run; the side + bottom runs show in the client margins.
    if (bg.Background.Kind <> tfkImage)
       and (tpBorderColor in bg.Present) and (bg.BorderWidth > 0) then
      P.StrokeBorder(r, bg.BorderRadius, bg.BorderWidth, bg.BorderColor);
    P.EndPaint;   // no canvas: nothing is drawn, the bitmap stays the caller's
  finally
    P.Free;
  end;
  Result := True;
end;

function TTyForm.BackgroundCacheKey: string;
var
  ver: Cardinal;
  ctrl: TTyCustomStyleController;
begin
  ctrl := ThemeController;   // #314: what PaintBackgroundInto renders from
  if ctrl <> nil then ver := ctrl.Model.ThemeVersion else ver := 0;
  Result := Format('%p|%u|%d|%d|%s', [Pointer(ctrl), ver, Font.PixelsPerInch,
    Integer(Color), FStyleOverride]);
end;

procedure TTyForm.RenderBackgroundTo(ACanvas: TCanvas; const ARect: TRect);
var
  bmp: TBGRABitmap;
  s: Integer;
begin
  // Paint the themed `form` background (image / solid / gradient) OPAQUELY across ARect. Called BOTH
  // by the form's own Paint and by TTyFormSurface.Paint (onto the surface's edge-reaching canvas, so
  // the WS_THICKFRAME dead band is covered). The glass backdrop snapshot is kept current separately
  // via EnsureBackdrop. App controls paint on top in their own windows.
  if (ARect.Right > ARect.Left) and (ARect.Bottom > ARect.Top) then
  begin
    { rendered at the canvas's device scale, S times the layout size (#83) }
    s := TyCanvasDeviceScale(ACanvas).Scale;
    if s < 1 then s := 1;
    bmp := TBGRABitmap.Create((ARect.Right - ARect.Left) * s, (ARect.Bottom - ARect.Top) * s,
      BGRAPixelTransparent);
    try
      if PaintBackgroundInto(bmp, s) then
      begin
        TyDrawRasterBitmap(ACanvas, ARect, bmp, False);   // as the painter's EndPaint lays it down
        Exit;
      end;
    finally
      bmp.Free;
    end;
  end;
  // No controller / no bg token: opaque LCL Color fill (still covers the band with the fallback colour).
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := Color;
  ACanvas.FillRect(ARect);
end;

procedure TTyForm.Paint;
begin
  { DESIGN SURFACE: skip the full-client fill. On the Lazarus main IDE design surface the designer
    ends up drawing the form's children into the SAME DC before this runs, and this fill is a BGRA
    blit that overwrites whatever is already on the DC — so it painted OVER every child. The symptom
    was brutal and misleading: EVERY control inside a TTyForm vanished in the designer, including
    plain LCL ones (a bare TButton), while the identical form rendered perfectly at run time and
    under a headless csDesigning render, and TTy controls dropped on a plain TForm were fine.
    (Lazarus 4.4's designer paints in an order where this was harmless, which is why it only showed
    up on main.) At run time children are separate HWNDs clipped out of the parent DC, so the fill
    can't reach them and the themed background is still painted normally. The design-time background
    then comes from the form's ordinary LCL Color erase, which participates in child clipping. }
  { OnPaint is not fired there either (PaintWindow), for the same reason: what a handler draws
    would land in the same DC over the children the designer has just drawn. }
  if TyFormIsDesigning(Self) then Exit;
  // Keep the glass snapshot current and paint the themed background on the form's own DC, from
  // the kept copy when nothing it depends on changed (#301). A TTyFormSurface, where there is one,
  // covers the client and paints the same background through the same cache.
  EnsureBackdrop;
  PaintBackgroundCached(Canvas, ClientWidth, ClientHeight);
  { No inherited: TCustomControl.Paint would fire OnPaint here, under whatever a descendant draws
    after calling this. #314: PaintWindow fires it once the whole Paint chain is done. }
end;

procedure TTyForm.DropBackgroundCache;
begin
  if FBgCache <> nil then FBgCache.Drop;
end;

procedure TTyForm.Invalidate;
begin
  DropBackgroundCache;   // as a container's own Invalidate does (TTyPanel)
  inherited Invalidate;
  { #314: a theme change reaches an embedded form only as this (it is registered with its
    controller as a styleable, as a TTyFrame is): its LCL colours follow, as ApplyChromeTheme
    makes a top-level form's follow. }
  KeepEmbeddedThemed;
end;

procedure TTyForm.PaintBackgroundCached(ACanvas: TCanvas; AWidth, AHeight: Integer);
var
  key: string;
  bmp: TBGRABitmap;
  themed: Boolean;
  sc: TTyCanvasScale;
begin
  { The designer repaints rarely and streams while it does, so the cache is for run time only. }
  if TyFormIsDesigning(Self) or (AWidth <= 0) or (AHeight <= 0) then
  begin
    RenderBackgroundTo(ACanvas, Rect(0, 0, AWidth, AHeight));
    Exit;
  end;
  {$IFDEF LCLWin32}
  { No pixel of the form is in this paint: its controls cover it, as they do on most forms at
    every step of a resize. Rendering the background at the new size would be work nobody sees
    (#303); the first paint that shows a part of the form renders it. Win32 only -- the one
    widgetset whose clip box for a window's canvas has been checked. }
  if IsRectEmpty(ACanvas.ClipRect) then Exit;
  {$ENDIF}
  key := BackgroundCacheKey;
  if FBgCache = nil then FBgCache := TTyPaintCache.Create;
  if key <> FBgKey then
  begin
    FBgCache.Drop;
    FBgKey := key;
  end;
  { At the device scale of the canvas it is copied to the cache holds S times the pixels; a
    change of S is a change of size and renders again (TTyPaintCache.NeedsRender, #83). }
  sc := TyCanvasDeviceScale(ACanvas);
  if sc.Scale < 1 then sc.Scale := 1;
  if FBgCache.NeedsRender(AWidth, AHeight, sc) then
  begin
    Inc(FBgRenders);
    bmp := TBGRABitmap.Create(AWidth * sc.Scale, AHeight * sc.Scale, BGRAPixelTransparent);
    try
      themed := PaintBackgroundInto(bmp, sc.Scale);
      if themed and TyBitmapIsOpaque(bmp) then
        bmp.Draw(FBgCache.Canvas, 0, 0, True)
      else
      begin
        FBgCache.Drop;   // nothing to keep: this paint is rendered the way every paint was
        if themed then
          TyDrawRasterBitmap(ACanvas, Rect(0, 0, AWidth, AHeight), bmp, False)
        else
          RenderBackgroundTo(ACanvas, Rect(0, 0, AWidth, AHeight));
        Exit;
      end;
    finally
      bmp.Free;
    end;
  end;
  FBgCache.BlitClipBox(ACanvas);
end;

function TTyForm.ThemedBgColor(out AColor: TTyColor): Boolean;
{ The form's themed TyForm background colour, for a child's parent-bg fill. Resolves from
  the form's own controller when themed (= the LCL Color ApplyChromeTheme set), else from
  TyDefaultController (the built-in theme) — so it is correct in the DESIGNER too, where
  ApplyChromeTheme has not run and the raw LCL Color is the dark default. }
var
  ctrl: TTyCustomStyleController;
  bg: TTyStyleSet;
begin
  Result := False;
  ctrl := ThemeController;
  if ctrl = nil then ctrl := TyDefaultController;
  bg := ResolveChromeStyle(ctrl);
  if (tpBackground in bg.Present) and (bg.Background.Kind = tfkSolid) then
  begin
    AColor := bg.Background.Color;
    Result := True;
  end;
end;

procedure TTyForm.ApplyChromeTheme(AController: TTyCustomStyleController);
var
  ChangedController: Boolean;

  { Theme-switch glass-backdrop ordering: the form (parent) paints first and rebuilds the photo/
    glass backdrop that windowed children SAMPLE for their own glass corners; force the children
    to repaint too so they re-sample the FRESH backdrop. Without this, on a switch INTO an image
    theme the children repaint against the old/empty backdrop and the image only appears after a
    later full repaint (e.g. minimize/restore). }
  procedure InvalidateKids(AParent: TWinControl);
  var i: Integer;
  begin
    for i := 0 to AParent.ControlCount - 1 do
    begin
      AParent.Controls[i].Invalidate;
      if AParent.Controls[i] is TWinControl then
        InvalidateKids(TWinControl(AParent.Controls[i]));
    end;
  end;

begin
  if AController = nil then Exit;
  ChangedController := FController <> AController;
  if ChangedController then BindController(AController);
  FGlassBlurLogical := AController.Model.MaxGlassBlur;  // theme-wide glass radius
  FGlassKey := '';             // force a backdrop rebuild for the new theme
  SetChromeControllers(AController);
  TyUpdateChildControllers(Self);
  // the bar's height and colour, the form's colour (shared with an embedded form, #314)
  ThemeChromeColors(AController);
  UpdateThemeListener;   // #314: an embedded form listens to the controller it now has
  // arm/disarm the OS-follow poll to match the controller's Follow policy. Never at design
  // time (this can now run in the IDE designer, via the Controller property / Loaded) — a
  // polling timer has no place on the design surface; ApplyWindowEffects self-guards already.
  if not (csDesigning in ComponentState) then
    UpdateFollowWatch;
  ApplyWindowEffects;  // re-apply corners + shadow (theme may have changed border-radius/window-shadow)
  SyncTitleBars;
  ApplyResizeStrategy; // refresh the NC subclass's edge-band fill colour to the new theme background
                       // (Win32 borderless-WS_THICKFRAME stripe fix); self-guards csDesigning/no-handle
  // Build the photo/glass snapshot NOW (offscreen, no paint needed) so it is ready BEFORE the
  // children repaint + re-sample it. A WS_CLIPCHILDREN form whose client is fully tiled by
  // windowed children gets an EMPTY update region from Invalidate -> no WM_PAINT -> Paint never
  // runs -> without this the backdrop would only build on a later full repaint (min/restore).
  RebuildBackdrop;
  Invalidate;
  InvalidateKids(Self);   // children re-sample the freshly-rebuilt glass/photo backdrop
  if ChangedController then ControllerChanged;
end;

procedure TTyForm.BindController(AValue: TTyCustomStyleController);
begin
  { An embedded form can still be listening to its previous controller until
    UpdateThemeListener moves its subscription. }
  if (FController <> nil) and (FController <> FThemeListener) then
    FController.RemoveFreeNotification(Self);
  FController := AValue;
  if AValue <> nil then AValue.FreeNotification(Self);
end;

procedure TTyForm.SetChromeControllers(AValue: TTyCustomStyleController);
begin
  { These explicit assignments are part of ApplyChromeTheme's existing
    contract. Clearing the form controller must release them as well. }
  if FSurface <> nil then FSurface.Controller := AValue;
  if FTitleBar <> nil then
  begin
    FTitleBar.Controller := AValue;
    FTitleBar.MinButton.Controller := AValue;
    FTitleBar.MaxButton.Controller := AValue;
    FTitleBar.CloseButton.Controller := AValue;
  end;
end;

procedure TTyForm.SetController(AValue: TTyCustomStyleController);
begin
  if FController = AValue then Exit;
  BindController(AValue);
  // During streaming the title bar / sub-components may not be assigned yet; Loaded re-applies
  // once the whole .lfm is in. ApplyChromeTheme re-sets FController (harmless) + themes everything.
  if csLoading in ComponentState then Exit;
  if AValue <> nil then
    ApplyChromeTheme(AValue)
  else
  begin
    SetChromeControllers(nil);
    TyUpdateChildControllers(Self);
    if not (csDesigning in ComponentState) then UpdateFollowWatch;   // disarm any follow timer
    UpdateThemeListener;   // #314: an embedded form goes back to the default controller
    KeepEmbeddedThemed(True);   // ... and to its colours
    Invalidate;
  end;
  ControllerChanged;
end;

procedure TTyForm.ControllerChanged;
begin
end;

procedure TTyForm.SetStyleOverride(const AValue: string);
begin
  if FStyleOverride = AValue then Exit;
  FStyleOverride := AValue;
  FOvrCacheValid := False;   // force a re-parse on the next resolve
  // Streaming: record only; Loaded runs ApplyChromeTheme/ApplyWindowEffects once the .lfm is in.
  if csLoading in ComponentState then Exit;
  // Design surface: preview via repaint only (children's parent-bg resolves through
  // ThemedBgColor -> ResolveChromeStyle); never poke DWM / the NC strategy in the IDE.
  if csDesigning in ComponentState then
  begin
    Invalidate;
    Exit;
  end;
  // Runtime: re-apply the WHOLE chrome so the override lands immediately — background + LCL
  // Color + backdrop + title-bar colour + OS corner/shadow (the forum use case is flipping
  // window-shadow / border-radius live). Without a controller there is no themed background to
  // rebuild, but the OS effects still resolve via the built-in default controller.
  if FController <> nil then
    ApplyChromeTheme(FController)
  else
  begin
    ApplyWindowEffects;
    ApplyResizeStrategy;   // window-shadow / window-frame change the NC frame model too (#313)
    Invalidate;
  end;
end;

function TTyForm.ResolveChromeStyle(ACtrl: TTyCustomStyleController): TTyStyleSet;
begin
  Result := ACtrl.Model.ResolveStyle('TyForm', '', []);
  // A9 layer 2 — the SAME layering as TTyCustomControl.CurrentStyle: overlay the per-instance
  // override LAST, re-parsing only when stale (text changed, or the theme version bumped so a
  // var(--x) re-binds). One parser (TTyStyleModel.ResolveOverride), one merge (TyMergeStyleSet);
  // the form forks nothing.
  if FStyleOverride <> '' then
  begin
    if (not FOvrCacheValid) or (FOvrCacheText <> FStyleOverride)
       or (FOvrCacheVer <> ACtrl.Model.ThemeVersion) then
    begin
      FOvrCache := ACtrl.Model.ResolveOverride(FStyleOverride);
      FOvrCacheText := FStyleOverride;
      FOvrCacheVer := ACtrl.Model.ThemeVersion;
      FOvrCacheValid := True;
    end;
    TyMergeStyleSet(Result, FOvrCache);
  end;
end;

function TTyForm.CurrentStyle: TTyStyleSet;
begin
  if FController <> nil then
    Result := ResolveChromeStyle(FController)
  else
    Result := ResolveChromeStyle(TyDefaultController);
end;

procedure TTyForm.ApplyWindowEffects;
var maximized: Boolean; ctrl: TTyCustomStyleController;
begin
  if TyFormIsDesigning(Self) then Exit;   // never poke DWM/Cocoa on the IDE design surface
  if not HandleAllocated then Exit;
  { #314: no corners, shadow or appearance for an embedded form: DWM attributes are for top-level
    windows (they fail on a child), and on macOS the window is the host's. }
  if IsEmbedded then Exit;
  // Default-on must work even when ApplyChromeTheme was never called: fall back to the
  // always-available built-in controller (mirrors ThemedBgColor). TyResolveWindowEffect
  // supplies the radius/shadow defaults regardless of which controller resolves the style.
  if FController <> nil then ctrl := FController else ctrl := TyDefaultController;
  // The chrome engine fakes maximize via BoundsRect, so read ITS flag (not WindowState).
  maximized := (FEngine <> nil) and FEngine.Maximized;
  TyApplyWindowEffects(Self,
    KeyedWindowEffect(TyResolveWindowEffect(ResolveChromeStyle(ctrl), maximized)));
end;

procedure TTyForm.DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy;
  const AXProportion, AYProportion: Double);
var
  ppi: Integer;
begin
  inherited DoAutoAdjustLayout(AMode, AXProportion, AYProportion);
  if TyFormIsDesigning(Self) then Exit;
  if (FTitleBar = nil) or (FEngine = nil) then Exit;
  if AMode <> lapAutoAdjustForDPI then Exit;
  { LCL has just multiplied every alTop child's bounds by the DPI ratio, this bar included.
    Derive the height back from (pinned logical height or theme metric, current PPI) -- see the
    declaration for why the engine's own correction is not enough on its own. }
  { Font.PixelsPerInch, NOT Monitor's: LCL has just finished its own pass and has already
    updated the font PPI (ScaleFontsPPI runs inside AutoAdjustLayout), whereas Monitor still
    answers for wherever the window physically is -- which during a WM_DPICHANGED is not
    reliably the monitor being scaled TO. Font.PixelsPerInch is what every other control in
    this library treats as the live PPI, for the same reason. }
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then
  begin
    if Monitor <> nil then ppi := Monitor.PixelsPerInch else ppi := Screen.PixelsPerInch;
  end;
  FTitleBar.Height := TyTitleBarDeviceHeight(Self, FTitleBar, ppi);
  FTitleBar.LayoutButtons;
  FEngine.NoteInstalledPPI(ppi);
  {$IF DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLQt5) or DEFINED(LCLQt6)}
  ApplyResizeEdges;   // #304: the zone is BorderZonePx wide, which follows the PPI
  {$ENDIF}
end;

procedure TTyForm.DoShow;
begin
  { Before inherited: TCustomForm.DoShow reads WindowState (it skips OnShow on a first show
    that is still maximized), and the widgetset reads it the moment this returns. }
  AdoptInitialWindowState;
  inherited DoShow;
  {$IFDEF LCLCOCOA}
  // macOS multi-monitor fix. LCL's (0,0) is the top-left of the virtual-desktop UNION (the top of
  // the TALLEST screen, via NSGlobalScreenBottom), NOT the primary screen's corner. A poDesigned
  // form (the default) is placed at its raw streamed Left/Top with NO visibility clamp — so on a
  // bottom-aligned mixed-height layout (e.g. a portrait screen beside a shorter landscape one) the
  // designed Top can land in the dead zone above the shorter monitor, off-screen. MakeFullyVisible
  // clamps the window back onto its nearest visible monitor's work area; it no-ops if already
  // visible, so single-monitor / normal setups are unaffected. First show only (DoShow can re-fire,
  // and we must not yank a window the user has since dragged). Cocoa-gated -> Windows/Linux untouched.
  { #314: not for an embedded form -- its Left / Top are its parent's, not the screen's, and the
    clamp would move it inside its page. }
  if not TyFormIsDesigning(Self) and HandleAllocated and (not FDidInitialClamp)
     and not IsEmbedded then
  begin
    FDidInitialClamp := True;
    MakeFullyVisible(nil);
  end;
  {$ENDIF}
  // After the handle exists, apply the per-platform resize strategy so the window honours
  // Resizable from first show. Windows (Phase B): WS_THICKFRAME + the WM_NCCALCSIZE/NCHITTEST
  // subclass. GTK/Qt + Cocoa bodies land in Phase C; the call site is wired now.
  if not TyFormIsDesigning(Self) and HandleAllocated then
    ApplyResizeStrategy;
  ApplyWindowEffects;
end;

procedure TTyForm.AdoptInitialWindowState;
begin
  { Design time keeps the streamed value: the Object Inspector shows it, the .lfm saves it,
    and the design surface must not be maximized. }
  if TyFormIsDesigning(Self) then Exit;
  { #314. An embedded form shows as it is placed: a streamed wsMaximized (or wsMinimized) is
    dropped, or the widgetset would maximize the child over its parent's client. Before the
    inherited DoShow, so that OnShow is not held back as for a first show that is maximized. }
  if IsEmbedded then
  begin
    if inherited WindowState <> wsNormal then inherited WindowState := wsNormal;
    Exit;
  end;
  if WindowState <> wsMaximized then Exit;
  if FEngine = nil then Exit;
  if ftrNativeZoom in TyFrameTraits then
  begin
    { macOS zooms a titled window itself. Leave wsMaximized for the widgetset's ShowHide, which
      runs right after DoShow (customform.inc:585): by then the ApplyResizeStrategy at the end
      of DoShow has made the window titled and resizable, so its zoom (cocoawinapi.inc,
      SW_MAXIMIZE) is the system's real one, heard back through Resizing like any other. A
      fixed window still cannot maximize. }
    if not FResizable then WindowState := wsNormal;   // any BorderStyle maximizes, as in VCL
    Exit;
  end;
  { WHY THE ENGINE. This is a borderless window, and the maximize the widgetset would do
    (ShowHide -> ShowWindow(SW_SHOWMAXIMIZED); TCustomForm.Show repeats it) is aimed at a
    plain WS_POPUP at this moment -- the thick frame only arrives in ApplyResizeStrategy.
    Windows then fills the whole monitor, taskbar included; GTK/Qt window managers ignore
    the request for an undecorated window altogether; and the chrome learns of it only if an
    OS size report happens to come back. The engine's maximize is the caption button's:
    work-area bounds, a rect to restore to, the restore glyph, square corners.
    WHY THIS ORDER. SetWindowState shows the window at once while Showing is True
    (customform.inc:1813), so the bounds are applied first and the window appears maximized
    rather than flashing at the designed size. And the state must be normal before DoShow
    returns: CMShowingChanged runs inherited -- the widgetset's ShowHide, which reads it --
    right after (customform.inc:585).
    A fixed (Resizable=False) window cannot maximize, the same answer the caption button and
    the double-click give; it is only put back to normal. An already-maximized engine (DoShow
    re-fires on every show) is left alone so the saved rect survives. }
  { Any BorderStyle: VCL's SetWindowState maximizes whatever the border (review of #486). }
  if FResizable and not FEngine.Maximized then
    FEngine.MaximizeToWorkArea;
  inherited WindowState := wsNormal;   // not ours: that would undo the engine's maximize (#193)
end;

type
  { The image-list messages for TTyForms in the designer, shown through ShowDesignWarning once
    the application is idle: the hook runs from a Loaded, in the middle of the form's read, and
    the message is modal. A form freed before then is forgotten (FreeNotification). }
  TTyFormImageListWarnings = class(TComponent)
  private
    FTexts: TStringList;   // Objects = the form
    FQueued: Boolean;
    procedure Flush(Data: PtrInt);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Add(AForm: TTyForm; const AText: string);
  end;

var
  GFormImageListWarnings: TTyFormImageListWarnings = nil;
  { The handler this unit's replaced: it gets every root that is not a TTyForm in the designer. }
  GPrevImageListHook: TTyImageListWarningProc = nil;

constructor TTyFormImageListWarnings.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTexts := TStringList.Create;
end;

destructor TTyFormImageListWarnings.Destroy;
begin
  if Application <> nil then Application.RemoveAsyncCalls(Self);
  FTexts.Free;
  inherited Destroy;
end;

procedure TTyFormImageListWarnings.Add(AForm: TTyForm; const AText: string);
begin
  if FTexts.IndexOfObject(AForm) < 0 then AForm.FreeNotification(Self);
  FTexts.AddObject(AText, AForm);
  if not FQueued and (Application <> nil) then
  begin
    FQueued := True;
    Application.QueueAsyncCall(@Flush, 0);
  end;
end;

procedure TTyFormImageListWarnings.Notification(AComponent: TComponent; Operation: TOperation);
var
  i: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  for i := FTexts.Count - 1 downto 0 do
    if FTexts.Objects[i] = AComponent then FTexts.Delete(i);
end;

procedure TTyFormImageListWarnings.Flush(Data: PtrInt);
var
  f: TTyForm;
  text: string;
begin
  FQueued := False;
  { Each text is taken off BEFORE its message is shown: the message is modal, and a form read
    meanwhile queues texts of its own. }
  while FTexts.Count > 0 do
  begin
    f := TTyForm(FTexts.Objects[0]);
    text := FTexts[0];
    FTexts.Delete(0);
    if FTexts.IndexOfObject(f) < 0 then f.RemoveFreeNotification(Self);
    f.ShowDesignWarning(text);
  end;
end;

procedure FormImageListWarning(ARoot: TComponent; const AText: string);
begin
  if (ARoot is TTyForm) and (csDesigning in ARoot.ComponentState) then
  begin
    if GFormImageListWarnings = nil then
      GFormImageListWarnings := TTyFormImageListWarnings.Create(nil);
    GFormImageListWarnings.Add(TTyForm(ARoot), AText);
  end
  else if Assigned(GPrevImageListHook) then
    GPrevImageListHook(ARoot, AText);
end;

procedure TyFlushImageListWarnings;
begin
  if GFormImageListWarnings <> nil then GFormImageListWarnings.Flush(0);
end;

initialization
  TyFormOpacitySetter := @TyFormSetOpacity;   // #452 (review): the fade keeps the colour key
  { A TTyForm in the designer says what to do about an Images reference of the wrong class in
    its own words; any other root goes on to whoever was there before (the design-time package
    installs one for those). Run time: tyControls.ImageDraw never calls it. }
  GPrevImageListHook := TyImageListWarningProc;
  TyImageListWarningProc := @FormImageListWarning;
  { Register for streaming so a TTyTitleBar dropped on a form persists/loads from
    the .lfm at RUNTIME. A form's own published fields resolve their class via RTTI,
    but an associated title bar may be an unnamed/owner-only object — without this,
    loading such an .lfm raises EClassNotFound: Class "TTyTitleBar" not found. }
  RegisterClass(TTyTitleBar);
  { Same streaming lesson for the associated menu bar (TTyForm.MenuBar): register it
    so an .lfm referencing it loads without EClassNotFound. }
  RegisterClass(TTyMenuBar);

finalization
  if TyImageListWarningProc = @FormImageListWarning then
    TyImageListWarningProc := GPrevImageListHook;
  FreeAndNil(GFormImageListWarnings);

end.
