unit tyControls.TabStrip;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, ImgList, Types, Math, Controls, Graphics, LCLType, LMessages, ExtCtrls,
  Menus,                             // the tabs menu (#431)
  ComCtrls,                          // TTabPosition -- LCL's type, so a port streams
  LCLProc,                           // OwnerFormDesignerModified -- design-time switches ping the IDE
  LCLVersion,                        // LCL_FULLVERSION -- per-tab hints before LCL 4.0
  BGRABitmap, BGRABitmapTypes,       // the borrowed bitmap CachedIndex hands back
  tyControls.Types, tyControls.Controller, tyControls.Painter, tyControls.Base,
  tyControls.Animation, tyControls.Accel, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.Css.Parser;             // TyOverrideWith -- CloseButton writes StyleOverride (#226)

const
  { Assign to TabHeight to hand the band's height back to the theme, so it follows
    --control-height again (28 classic / 38 modern).

    Why a negative and not 0: LCL sizes its band from the font for EVERY value <= 0
    (C:/lazarus/lcl/include/tabcontrol.inc:404-406, `if NewHeight <= 0 then NewHeight :=
    GetMinimumTabHeight`), but OUR 0 already means "no band at all" -- a shipped,
    demoed capability that LCL only reaches through ShowTabs and that we would delete by
    re-pointing 0 at auto. So 0 keeps the meaning it has and auto takes the other half
    of LCL's `<= 0`, which makes a ported `TabHeight := -1` land on the SAME behaviour it
    had in Lazarus instead of silently hiding the band. It also gives the property the
    reverse gear it lacked: before this, a host that ever pinned a height could not get
    back to following the theme without hard-coding 28 (and thereby freezing the strip
    at classic size on a modern-density theme). }
  TyTabHeightAuto = -1;

  { Fallbacks for the two icon metrics, in logical px. They are Metric() DEFAULTS, not
    hard-coded values: a skin that defines --tab-icon-size / --tab-icon-gap overrides both,
    exactly as --tab-padding and --tab-gap already work. They live here rather than in
    tyControls.Types because they are this unit's own tokens and nothing else reads them. }
  TyTabIconSize = 16;
  TyTabIconGap  = 6;

  { Fallback for --tab-modified-dot-size, the diameter of a modified tab's dot, in logical
    px. The theme's value is the one in use; this is what a theme without the token gets. }
  TyTabModifiedDotSize = 8;

  { #430. Fallbacks for --tab-width and --tab-max-width, in logical px: 0 is "none" -- every
    tab as wide as its caption needs, and no cap on it. The theme's value is the one in use. }
  TyTabFixedWidth = 0;
  TyTabMaxWidth   = 0;

  { #431. Fallbacks for --tab-button-width (the stretch of band one strip-end button takes) and
    --tab-button-size (the side of its chip), in logical px. }
  TyTabButtonWidth = 28;
  TyTabButtonSize  = 22;

type
  { What a tab IS besides its caption and icon, as the application sees it -- the editor-tab
    states. All of it is the host's data: the strip keeps none of it and asks through
    OnGetTabState whenever it measures, paints or hit-tests a tab.

      Modified   the close slot shows a dot; under the pointer it is the close glyph again.
      Preview    the caption takes the theme's preview look (TyTab.preview; italic in the
                 built-in themes through --tab-preview-font-style).
      Pinned     the close slot shows a pin. A click on it fires OnTabPinClick and never
                 closes; a middle click does not close the tab either.
      Hint       the strip's hint while the pointer is over this tab ('' = the strip's own).
      TextColor  the caption's ink, and the dot's. Alpha 0 -- which is what an untouched
                 record holds -- means the theme's.
      Width      this tab's width in logical px, slot and icon included; 0 -- an untouched
                 record -- leaves it to the strip (TabWidth, else the caption's own width
                 between TabMinWidth and TabMaxWidth). A width of its own beats TabWidth, and
                 neither is floored by TabMinWidth: a width that was asked for is the width. }
  TTyTabState = record
    Modified: Boolean;
    Preview: Boolean;
    Pinned: Boolean;
    Hint: string;
    TextColor: TTyColor;
    Width: Integer;
  end;

  { Supplies a tab's state. AState arrives holding what the tab itself carries (nothing, for
    a strip whose tabs are strings) and the handler has the last word, as OnGetImageIndex has
    over the icon. It is called on every measure, paint and hit test, so it must be cheap and
    change nothing: read the answer off the application's own data and return. }
  TTyTabGetStateEvent = procedure(Sender: TObject; AIndex: Integer;
    var AState: TTyTabState) of object;

  { A click on a pinned tab's pin. The strip does nothing by itself -- unpinning, if that is
    what the click means, is the host's to do. }
  TTyTabPinClickEvent = procedure(Sender: TObject; AIndex: Integer) of object;

  { What a tab's slot -- the square at its trailing end where the close glyph goes -- shows. }
  TTyTabSlotMark = (tsmNone, tsmClose, tsmModified, tsmPin);

  { #223. Which closable tabs show their close button: the token --tab-close-show.
    tcsAlways: every one. tcsActive: the current tab. tcsHover: the current tab and the tab
    under the pointer. A button that is not shown keeps its slot, so no tab changes width. }
  TTyTabCloseShow = (tcsAlways, tcsActive, tcsHover);

  { #223. How one strip's close buttons look, read once for a paint. A Has... that is False
    leaves that part as the theme draws it: the mark in the tab's ink, no chip at rest, the
    TyTabClose chip under the pointer. Radius is in logical px; -1 is the TyTabClose rule's. }
  TTyTabCloseLook = record
    Show: TTyTabCloseShow;
    HasInk, HasChip, HasHoverInk, HasHoverChip: Boolean;
    Ink, Chip, HoverInk, HoverChip: TTyColor;
    Radius: Integer;
  end;

  { #226. CloseButton.Visibility. tcvTheme: the strip's own StyleOverride does not say, so
    the theme's --tab-close-show decides. The other three are that token's three words. }
  TTyTabCloseVisibility = (tcvTheme, tcvAlways, tcvActive, tcvHover);

  TTyCustomTabStrip = class;

  { #226. The close button's tokens (#223) as properties, for the Object Inspector.

    It keeps NO state. Each property reads and writes the declaration of its token in the
    strip's own StyleOverride: Visibility := tcvActive writes '--tab-close-show: active'
    there, and "the theme's" (tcvTheme, clDefault, -1) takes the declaration out. So the
    property and the tycss cannot disagree, whichever of the two was edited; nothing of it
    is streamed (the form stores StyleOverride); and what else the override holds is left
    as its author wrote it (TyOverrideWith).

    A property shows what the strip's own override resolves to -- 'var(--accent)' reads as
    that colour -- and never the theme's value: with no declaration it says "the theme's".
    Setting a property to the value it shows changes nothing, so a translucent colour or a
    reference written by hand survives a round through the Object Inspector. A TColor has no
    alpha: a translucent colour reads as its opaque one, and setting another replaces it
    with an opaque '#RRGGBB'. clNone is 'transparent' (no chip, no mark). A system colour is
    written as the RGB it is at that moment.

    The mark itself (--glyph-tab-close) has no property: write it in StyleOverride. }
  TTyTabCloseButton = class(TPersistent)
  private
    FStrip: TTyCustomTabStrip;
    procedure Put(const AName, AValue: string);
    function  GetVisibility: TTyTabCloseVisibility;
    procedure SetVisibility(AValue: TTyTabCloseVisibility);
    function  GetColorAt(AIndex: Integer): TColor;
    procedure SetColorAt(AIndex: Integer; AValue: TColor);
    function  GetMetricAt(AIndex: Integer): Integer;
    procedure SetMetricAt(AIndex: Integer; AValue: Integer);
  protected
    function GetOwner: TPersistent; override;
  public
    constructor Create(AStrip: TTyCustomTabStrip);
    { From another strip's CloseButton: its seven tokens as that strip's override writes
      them; one it does not declare is taken out of this strip's. }
    procedure Assign(Source: TPersistent); override;
  published
    { Which closable tabs show their button: --tab-close-show. }
    property Visibility: TTyTabCloseVisibility read GetVisibility write SetVisibility
      stored False default tcvTheme;
    { The mark, at rest and under the pointer: --tab-close-color, --tab-close-hover-color. }
    property Color: TColor index 0 read GetColorAt write SetColorAt
      stored False default clDefault;
    { The chip behind the mark: --tab-close-background, --tab-close-hover-background. }
    property Background: TColor index 1 read GetColorAt write SetColorAt
      stored False default clDefault;
    property HoverColor: TColor index 2 read GetColorAt write SetColorAt
      stored False default clDefault;
    property HoverBackground: TColor index 3 read GetColorAt write SetColorAt
      stored False default clDefault;
    { The chip's corner radius, logical px; 0 is square. -1: the theme's (--tab-close-radius). }
    property Radius: Integer index 0 read GetMetricAt write SetMetricAt
      stored False default -1;
    { The button's side, logical px. -1 (and 0): the theme's (--tab-close-size). }
    property Size: Integer index 1 read GetMetricAt write SetMetricAt
      stored False default -1;
  end;

  TTyTabCloseEvent = procedure(Sender: TObject; AIndex: Integer;
    var AllowClose: Boolean) of object;

  { Last-word override of a tab's icon. Fired AFTER the per-tab ImageIndex has been read,
    with AImageIndex seeded from it, so a handler sees what it is replacing and a control
    with no handler keeps the per-tab value. Same shape and same precedence rule as
    TTyTreeView.OnGetImageIndex; -1 means "no icon". }
  TTyTabGetImageIndexEvent = procedure(Sender: TObject; AIndex: Integer;
    var AImageIndex: Integer) of object;

  { Pre-switch veto. Fired before the selection moves to ANewIndex (the clamped
    proposed index); clearing AllowChange aborts the switch (no page change, no
    OnChange, no fade). NOT fired during csLoading/streaming. }
  TTyTabChangingEvent = procedure(Sender: TObject; ANewIndex: Integer;
    var AllowChange: Boolean) of object;

  { Drag-reorder notification, fired after a committed reorder gesture has moved
    the dragged tab from AFromIndex to AToIndex. }
  TTyTabReorderEvent = procedure(Sender: TObject; AFromIndex, AToIndex: Integer)
    of object;

  { #429. What a tab is at the moment it is drawn -- LCL's TOwnerDrawStateType / TOwnerDrawState
    pair, in a tab's own words, because two of a tab's states have no owner-draw flag: the
    ACTIVE tab and the multi-SELECTED ones are different things on a strip with MultiSelect.
      tdsActive    the current tab (TabIndex).
      tdsHot       the pointer is over it.
      tdsPressed   the left button went down on it and is still held (a drag carries it).
      tdsFocused   the current tab, while the strip holds the keyboard focus.
      tdsDisabled  the strip is disabled (IsEnabled: a disabled parent counts).
      tdsSelected  in the selection -- TTyTabSet.Selected[]: the current tab and, with
                   MultiSelect, every tab Ctrl+click added to it. }
  TTyTabDrawStateType = (tdsActive, tdsHot, tdsPressed, tdsFocused, tdsDisabled, tdsSelected);
  TTyTabDrawState = set of TTyTabDrawStateType;

  { #429. OnDrawTab: the handler paints the whole tab -- background, icon, caption and the slot
    mark -- in ARect, the tab's rect as drawn (TabRect). The strip has already painted the band
    under it. ACanvas is the control's canvas, clipped to the tab (and to the stretch between
    the overflow arrows); the tab's hit areas stay where the layout put them. Call
    DefaultDrawTab to paint the tab the strip would have painted, then add to it.
    The parameter shape is the library's owner-draw shape (see TTyDrawItemEvent in
    tyControls.ComboBox): Sender, the canvas, the item, its rect, its state. }
  TTyTabStripDrawTabEvent = procedure(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
    ARect: TRect; AState: TTyTabDrawState) of object;

  { #429. OnDrawTabContent: the strip has painted the tab's background and its slot mark; the
    handler paints what goes INSIDE, in ARect (TabContentRect: the tab less its padding and its
    slot). Leave DefaultDraw True and the strip then draws its icon and caption there as well,
    over what the handler drew; set it False to draw them yourself. TTabView's
    OnDrawTabContent, with VCL's custom-draw `var DefaultDraw`.
    ACanvas holds that part of the tab as drawn so far and takes the control canvas's
    coordinates, so ARect is where it says; drawing outside ARect may not show. It is not the
    control's canvas: what is drawn there goes back into the strip's layer, under the caption
    the strip then draws -- which keeps that caption as crisp as its neighbours'. }
  TTyTabStripDrawTabContentEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    AIndex: Integer; ARect: TRect; AState: TTyTabDrawState; var DefaultDraw: Boolean) of object;

  { #431. The two glyph buttons at the strip's trailing end: the new-tab button
    (ShowAddTabButton) and the all-tabs button (ShowTabsMenuButton). }
  TTyTabButtonKind = (tbkNone, tbkAdd, tbkMenu);

  { #431. OnInitTab: a tab was just added by the new-tab button (or NewTab, or Ctrl+T) at
    AIndex -- give it its caption, its page's content, its data. It becomes the current tab
    right after. TTabView's OnInitTab, with the tab's index where TTabView hands its item. }
  TTyTabInitEvent = procedure(Sender: TObject; AIndex: Integer) of object;

  { Which parts of a tab one paint call draws, and what every tab of one frame shares -- the
    seam between the strip's own paint, DefaultDrawTab and the default content an
    OnDrawTabContent handler leaves to the strip. Internal; public only because a method of
    the class takes them. }
  TTyTabPaintPart = (tppBackground, tppContent, tppSlot);
  TTyTabPaintParts = set of TTyTabPaintPart;
  TTyTabPaintCtx = record
    PPI: Integer;
    Rtl: Boolean;
    Fade: Boolean;            // the strip's own frame: the active tab may be cross-fading
    PreviewFlags: Integer;
    LookRead: Boolean;
    Look: TTyTabCloseLook;
    Pad, Gap, IconSlot, CloseSlot, LineHLog: Integer;   // device px at PPI; LineHLog logical
  end;

  { Page-agnostic tab-HEADER engine. Owns all header layout/render/hover/scroll/
    close-x/drag-reorder/cross-fade/mouse/keyboard logic but knows NOTHING about
    pages or any Tabs collection. Subclasses supply tab data via the abstract
    GetTabCount/GetTabCaption and react to user gestures via the virtual hooks
    (DoSelectTab/DoReorderTabs/RemoveTabData/GetTabClosableAt/TabsChanged). }
  TTyCustomTabStrip = class(TTyCustomControl)
  private
    FTabHeight: Integer;      // logical px, classic default 28 (fallback while not explicit)
    FTabHeightExplicit: Boolean;  // True once a host/.lfm sets TabHeight; False = follow
                                  // --control-height (density-aware: 28 classic / 38 modern)
    FHoverTab: Integer;       // -1 = none
    FHoverClose: Integer;     // tab index whose close (x) is hovered; -1 = none
    FOnChange: TNotifyEvent;
    FOnChanging: TTyTabChangingEvent;
    FOnReorder: TTyTabReorderEvent;
    FTabsClosable: Boolean;
    FImagesLink: TChangeLink;   { #173: the list's own changes re-measure the tabs }
    FDesignTabGesture: Boolean;   // a design-time press landed on a tab; see CMDesignHitTest
    FOnTabClose: TTyTabCloseEvent;
    FHeaderRects: array of TRect;
    FCloseRects:  array of TRect;
    FIconRects:   array of TRect;
    { #430. Per tab, from the last layout: the caption as it is drawn when TabWordWrap broke it
      into lines ('' = drawn on one line, as it always was), and whether the tab is narrower
      than its caption needs -- a fixed, per-tab or capped width -- so the caption keeps the
      tab's padding and ends in an ellipsis instead of running to the tab's edges. }
    FCapLines:    array of string;
    FCapSqueezed: array of Boolean;
    FTabWordWrap: Boolean;
    { #429. The owner-draw events, and the PPI of the frame being painted (0 outside a paint),
      which DefaultDrawTab draws at when a handler calls it from inside one. }
    FOnDrawTab: TTyTabStripDrawTabEvent;
    FOnDrawTabContent: TTyTabStripDrawTabContentEvent;
    FRenderPPI: Integer;
    { #431. The strip-end buttons: the two switches, their rects as RebuildLayout placed them
      (physical, mirror applied; empty when not shown), the stretch of band they take off the
      tabs' run, and which one the pointer is over / the left button went down on. The tabs
      menu is built on first use, owned by nobody (it must not stream with the form) and freed
      with the strip. }
    FShowAddTabButton: Boolean;
    FShowTabsMenuButton: Boolean;
    FAddBtnRect, FMenuBtnRect: TRect;
    FTrailReservePx: Integer;
    FHoverButton, FPressedButton: TTyTabButtonKind;
    FTabsMenu: TPopupMenu;
    FTabsMenuClosedAt: QWord;
    FOnInitTab: TTyTabInitEvent;
    { #433. Whether a press on the strip's empty part goes to the title bar the strip sits in,
      and whether the left button is down in such a press (its moves, release and double click
      go there too). }
    FBackgroundHitTestTransparent: Boolean;
    FBarGesture: Boolean;
    {$IFDEF LCLWin32}
    FBarResizeCursor: TTyCursorLoan;
    {$ENDIF}
    { The title bar this strip sits in (any depth), when a press on its empty part is handed
      there: BackgroundHitTestTransparent on, not at design time. nil otherwise. }
    function TitleBarHost: TControl;
    { Is a point on the strip's empty part -- off every tab, arrow and strip-end button? }
    function IsBackgroundAt(X, Y: Integer): Boolean;
    { A point of this strip in AAncestor's client coordinates. }
    function PointIn(AAncestor: TControl; X, Y: Integer): TPoint;
  private
    { Which edge the band sits on. The layout is built in the SAME content space for all
      four (see ToScreenRect); this only chooses how that 1-D run is embedded in the
      control's box. }
    FTabPosition: TTabPosition;
    { Device-px thickness of the band across its minor axis, recomputed by RebuildLayout.
      ONE ROW is TabHPx on a horizontal band and the widest caption box on a vertical one
      (the captions are NOT rotated -- see RebuildLayout); the band is FRowCount of those. }
    FBandThickness: Integer;

    { Wrapping. FMultiLine lets the run FOLD instead of overflowing: it fills the band's main
      extent, then starts another row. FRaggedRight = False (LCL's default, and LCL's polarity
      -- the STYLE bit is set when the property is True) stretches each row's tabs to fill it.
      FRowCount is the RESULT of that fold and is therefore read-only, exactly as LCL has it:
      a setter would create "I asked for 3 rows and only 2 fit", a state with no answer. }
    FMultiLine: Boolean;
    FRaggedRight: Boolean;
    FRowCount: Integer;

    { Tab icons: one list on the control, an index per tab, an event with the last word. }
    FImages: TCustomImageList;
    FImagesWidth: Integer;
    FOnGetImageIndex: TTyTabGetImageIndexEvent;

    { Per-tab state: nothing of it is kept here -- see TabState. FMiddleTab is the tab a
      middle press landed on (-1 = none), for the release to close. }
    FOnGetTabState: TTyTabGetStateEvent;
    FOnTabPinClick: TTyTabPinClickEvent;
    FMiddleClickClose: Boolean;
    FCloseButton: TTyTabCloseButton;   // #226; holds no state of its own
    FMiddleTab: Integer;
    FAskingTabState: Boolean;   // TabState is on the stack -- see there

    { Drag-reorder gesture state. FDragTab is the collection index of the tab a
      press armed as a drag candidate (-1 = none). FDragStartMain is the device-px
      MAIN-AXIS coordinate of that press (x on a top/bottom band, y on a left/right
      one); FDragging flips True once the pointer travels past the drag threshold,
      switching the gesture from a click into a live reorder. }
    FDragTab:    Integer;
    FDragStartMain: Integer;
    FDragging:   Boolean;
    { Collection index the dragged tab occupied when the press armed the gesture.
      FDragTab tracks the live (current) index as the tab is reseated during the
      drag; FDragOrigin is pinned so MouseUp can report the net from/to move and
      fire OnReorder exactly once for the whole gesture (-1 = no armed drag). }
    FDragOrigin: Integer;

    { Active-tab header cross-fade. FTabFade eases 0->1 when the selection moves
      to a new tab: the newly-active header blends from the inactive TyTab style
      to the active TyTab:active style. FAnimationsEnabled gates it (default True);
      with no window handle it snaps so headless pixel tests see the final style.
      FTimer is the lazy ~60fps driver. ONLY the header colour fades — the page
      child controls switch instantly (they are separate LCL controls). }
    FTabFade: TTyAnimator;
    FAnimationsEnabled: Boolean;
    FTimer: TTimer;
    procedure EnsureTimer;
    procedure HandleTimer(Sender: TObject);

    function  GetTabHeight: Integer;
    procedure SetTabHeight(AValue: Integer);
    procedure SetTabsClosable(AValue: Boolean);
    procedure SetCloseButton(AValue: TTyTabCloseButton);
    procedure SetTabPosition(AValue: TTabPosition);
    procedure SetMultiLine(AValue: Boolean);
    procedure SetRaggedRight(AValue: Boolean);
    function  GetRowCount: Integer;
    procedure SetImages(AValue: TCustomImageList);
    procedure SetImagesWidth(AValue: Integer);
    { #430: TabWidth / TabMinWidth / TabMaxWidth -- see the declarations. }
    function  GetWidthToken(AIndex: Integer): Integer;
    procedure SetWidthToken(AIndex: Integer; AValue: Integer);
    procedure SetTabWordWrap(AValue: Boolean);
    procedure SetOnDrawTab(const AValue: TTyTabStripDrawTabEvent);
    procedure SetOnDrawTabContent(const AValue: TTyTabStripDrawTabContentEvent);
    { #431. }
    procedure SetShowAddTabButton(AValue: Boolean);
    procedure SetShowTabsMenuButton(AValue: Boolean);
    { Device px the strip-end buttons take off the run at APPI: one --tab-button-width per
      button shown, 0 with no band. }
    function  TrailButtonsPx(APPI: Integer): Integer;
    { The run's main extent the tabs may use: the control's, less the buttons. }
    function  TabRunPx(APPI: Integer): Integer;
    { ABand with the buttons' stretch cut off its trailing end (the right one, the left one
      mirrored, the bottom one on a side band). }
    function  CutTrail(const ABand: TRect; AReserve: Integer): TRect;
    procedure PaintTabButtons(P: TTyPainter);
    procedure TabsMenuItemClick(Sender: TObject);
    procedure TabsMenuClosed(Sender: TObject);
    function TabsMenuJustShown: Boolean;
    { Does the band's thickness depend on the tabs -- the shapes whose thickness only a layout
      pass can answer: a side band, folded rows, and captions that may wrap. }
    function  BandNeedsLayout: Boolean;
    { #429: the paint of one tab, cut into parts -- see TTyTabPaintPart. The rects are in the
      painter's coordinates: AHdr the tab, ASlot its slot and AIcon its icon slot (empty when it
      has none), all as the layout placed them relative to one another. }
    procedure InitPaintCtx(out ACtx: TTyTabPaintCtx; APPI: Integer; AFade: Boolean);
    procedure PaintTab(P: TTyPainter; AIndex: Integer; const AHdr, ASlot, AIcon: TRect;
      AState: TTyTabDrawState; AParts: TTyTabPaintParts; var ACtx: TTyTabPaintCtx);
    { The tab's three rects as drawn: the header, the slot and the icon slot (empty rects when
      it has none). The layout must be current. }
    procedure TabRectsAt(AIndex: Integer; out AHdr, ASlot, AIcon: TRect);
    { TabContentRect from those three, at the strip's padding and gap for APPI. }
    function  ContentRectOf(const AHdr, ASlot: TRect; APPI: Integer): TRect;
    { A painter of its own on ACanvas over AHdr, painting AParts of tab AIndex. The three rects
      are in ACanvas's coordinates. For a paint after the strip's own layer has landed (#429). }
    procedure PaintTabOn(ACanvas: TCanvas; AIndex: Integer; const AHdr, ASlot, AIcon: TRect;
      AState: TTyTabDrawState; AParts: TTyTabPaintParts; APPI: Integer);
    { One OnDrawTab tab, after the strip's layer has landed on ACanvas. ARect is RenderTo's (the canvas
      offset), AClipBand the band between the arrows; the tab's rects are control-local. }
    procedure DispatchTabOwnerDraw(ACanvas: TCanvas; const ARect, AClipBand: TRect;
      AIndex: Integer; AWhole: Boolean; const AHdr, ASlot, AIcon: TRect;
      AState: TTyTabDrawState; APPI: Integer);
    { OnDrawTabContent inside the layer -- see the implementation. }
    function DrawTabContentInLayer(P: TTyPainter; AIndex: Integer;
      const AHdr, ASlot: TRect; AState: TTyTabDrawState; const AClipBand: TRect;
      const AOrigin: TPoint; APPI: Integer): Boolean;
    procedure RebuildLayout(APPI: Integer);
    procedure DoCloseClick(AIndex: Integer);
    { #223: see the implementations. }
    function  CloseShowMode: TTyTabCloseShow;
    function  CloseShown(AIndex, AHoverTab: Integer; AShow: TTyTabCloseShow): Boolean;
    function  CloseColorToken(const AName: string; out AColor: TTyColor): Boolean;
    procedure ReadCloseLook(out ALook: TTyTabCloseLook);
    function  TabHPx(APPI: Integer): Integer;
    function  IconPx(APPI: Integer): Integer;
    function  TabCaptionWidth(const ACaption: string;
                              const AStyle: TTyStyleSet; APPI: Integer): Integer;
    { The font-style flags (TyFontItalic ...) the theme gives a preview tab's caption. Read
      once per layout and once per paint, and handed to TabTextStyle. }
    function  PreviewFontFlags: Integer;
    { The style a tab's caption is MEASURED and DRAWN with -- the one definition both use, so
      the box a caption is given is the box its own font needs. }
    function  TabTextStyle(APreview: Boolean; APreviewFlags: Integer;
                           const AStates: TTyStateSet; AInk: Boolean): TTyStyleSet;
    { What the slot shows: AHot is whether the pointer is over the tab, AShow which closable
      tabs show their close button (--tab-close-show, #223). }
    function  SlotMarkOf(AIndex: Integer; const AState: TTyTabState; AHot: Boolean;
                         AShow: TTyTabCloseShow): TTyTabSlotMark;
    { A rect with no tab in it that holds APt, for the hint to be asked again on leaving. }
    function  TabFreeRectAt(const APt: TPoint): TRect;
    procedure SetOnGetTabState(const AValue: TTyTabGetStateEvent);
    { Half-open point-in-rect, spelled out rather than borrowed from Types.PtInRect so the
      [Left,Right) x [Top,Bottom) convention every hit test in this unit already uses is
      visible at the one place it is now shared from. }
    function  HitRect(const R: TRect; AX, AY: Integer): Boolean;
    { The screen coordinate along the band's MAIN axis. Every scan in this unit used to
      hard-code X for it; a left/right band turns the main axis vertical and this is the
      only place that has to know. }
    function  MainOf(AX, AY: Integer): Integer;
    function  HitBandMinor(AX, AY: Integer): Boolean;
    { The band's physical rect BEFORE the mirror, and the control's extent along the
      band's main axis. See the implementations. }
    function  BandBoxPx(AW, AH, AThickness: Integer): TRect;
    function  MainVisiblePx: Integer;
    { Which edge the band is DRAWN on, mirror applied, and the three edge-picking rules
      that take that one answer. See the implementations. }
    function  EffectiveBandSide: TTabPosition;
    procedure InsetForBand(var ARect: TRect);
    procedure ImagesListChanged(Sender: TObject);
    procedure GrowTowardBand(var ARect: TRect; AAmount: Integer);
    function  BandEdgeOf(const ARect: TRect; AThick: Integer): TRect;
  protected
    { Active selection index (-1 = none) and the TabIndex captured during
      csLoading (-1 = none). Protected so subclasses can read/write them while
      reconciling their own page/data backing. }
    FTabIndex: Integer;
    FPendingTabIndex: Integer;
    FApplyingStreamed: Boolean;   { #145: Loaded is applying the saved TabIndex -- no events }
    { Header overflow scroll. FHeaderScroll is the device-px amount the header
      strip is shifted left (>=0). FShowScrollAffordance and the two arrow rects
      are recomputed at the end of RebuildLayout. Kept protected so white-box
      tests can read them. }
    FHeaderScroll: Integer;
    FShowScrollAffordance: Boolean;
    FScrollLeftRect:  TRect;
    FScrollRightRect: TRect;
    { Device-px width of ONE overflow arrow band, 0 while the strip fits. Recomputed by
      RebuildLayout alongside the two arrow rects.

      HeaderShiftPx used to read this quantity off FScrollLeftRect.Right, which is only the
      same number while the back arrow is the one on the left. It is a CONTENT-SPACE
      reservation -- "how much of the band is not available to tab headers at each end" --
      and reading it off a rect whose side is a rendering decision is how the scroll origin
      and the arrow positions come apart. }
    FArrowBandPx: Integer;
    { Tab data is supplied by the subclass: GetTabCount/GetTabCaption are the
      only window the header engine has onto the tab model. The virtual hooks
      below let the subclass react to header gestures (select/reorder/close) and
      to data changes, defaulting to inert/simple behaviour here. }
    function GetTabCount: Integer; virtual; abstract;
    function GetTabCaption(AIndex: Integer): string; virtual; abstract;
    function GetTabClosableAt(AIndex: Integer): Boolean; virtual;
    { Whether this tab shows on the band at all. A hidden tab is laid out zero-wide
      (its neighbours close the gap), is skipped by drawing, hit-testing and key
      navigation -- but its INDEX stays: TabIndex/ActivePageIndex remain full-order,
      so nothing streams or renumbers, and a programmatic select of a hidden tab
      stays legal (the wizard pattern). Default True; TTyPageControl overrides it
      with the page's TabVisible (design time shows every tab -- the Delphi rule). }
    function GetTabVisibleAt(AIndex: Integer): Boolean; virtual;
    { The nearest tab GetTabVisibleAt admits, walking AStep (+1/-1) from AFrom
      (exclusive). AWrap cycles round the ends; without it, hitting an end returns
      AFrom unchanged ("stay put"). Every key-navigation branch resolves its target
      through this, so hidden tabs are skipped in one place. }
    function NearestVisibleTab(AFrom, AStep: Integer; AWrap: Boolean): Integer;
    { The per-tab half of the icon rule: the index into Images this tab carries, or -1.
      The base has no tab data, so it has no index either; TTyPageControl overrides it to
      return the page's ImageIndex. This is the value TabImageIndex seeds OnGetImageIndex
      with -- the event is the override, this is what it overrides. }
    function GetTabImageIndex(AIndex: Integer): Integer; virtual;
    { The per-tab half of the state rule, as GetTabImageIndex is of the icon rule: what the
      TAB carries, laid into AState before OnGetTabState is asked. The base owns no tab data
      and adds nothing; a subclass whose tabs are objects fills AState from them here, and the
      event still has the last word. Same contract as the event: cheap, and changes nothing. }
    procedure GetTabStateAt(AIndex: Integer; var AState: TTyTabState); virtual;
    { #432. Is tab AIndex in the selection besides being the current tab? The base has no
      selection of its own and answers False; TTyTabSet answers its MultiSelect selection. The
      paint lays TyTabSelection over such a tab, and owner draw sees tdsSelected. }
    function GetTabSelectedAt(AIndex: Integer): Boolean; virtual;
    { #432. A left press landed on tab AIndex (not on its slot), with AShift held. Set AHandled
      to keep the strip from making it the current tab and arming a drag -- what a Ctrl+click
      that adds a tab to a selection does. The base does nothing. }
    procedure TabClicked(AIndex: Integer; AShift: TShiftState; var AHandled: Boolean); virtual;
    { #431. Add one tab of the subclass's own kind at the end and return its index, or -1 when
      this strip has no tabs it can add (the base: it owns no tab data). TTyTabSet adds an empty
      caption; TTyPageControl a page. NewTab runs OnInitTab and selects it afterwards. }
    function AddTabData: Integer; virtual;
    { #431. Fill the tabs menu: one radio item per visible tab, the current one checked, its
      icon from Images; a click selects the tab. Override to add items of your own (call
      inherited for the tabs) or to list the tabs your way. AItems is cleared before. }
    procedure PopulateTabsMenu(AItems: TMenuItem); virtual;
    { #431. The one place the tabs menu reaches the screen, at AScreenPt. Virtual so a headless
      test can record the request instead of opening a popup window. }
    procedure PopupTabsMenu(AMenu: TPopupMenu; const AScreenPt: TPoint); virtual;
    { A click on a pinned tab's pin. Default: OnTabPinClick, and nothing without a handler. }
    procedure DoTabPinClick(AIndex: Integer); virtual;
    { Paints AMark into ASlot, the tab's slot as drawn. ACaptionInk is the ink of the tab's
      caption (its TextColor when the state gives one), which the dot shares; AGlyphInk is
      the mark's own ink: the theme's tab ink for the pin, and for the close glyph that or
      the colour --tab-close-color names (#223). Override to draw a mark of
      your own -- a spinner, a lock -- and call inherited for the rest. }
    procedure DrawTabSlotMark(APainter: TTyPainter; AIndex: Integer; const ASlot: TRect;
      AMark: TTyTabSlotMark; ACaptionInk, AGlyphInk: TTyColor); virtual;
    { Fired after the Images list is (re)assigned, before the relayout. The base does nothing;
      TTyPageControl overrides it to re-resolve every page's pending ImageIndex against the new
      list, so a name-keyed page icon survives a list that arrives after the pages. }
    procedure DoImagesChanged; virtual;
    { Which edge the band sits on, as the LAYOUT sees it -- the ONE answer the band box,
      AdjustClientRect, DisplayRect and the arrow ends all take, exactly as
      HeaderRightToLeft is the one answer for direction. A subclass whose own chrome is
      pinned to the top (TTyRibbon: a File tab, a collapse chevron and KeyTip chips, all
      of which assume a top band) declines here in one place instead of shipping a strip
      whose band moved and whose chrome did not. }
    function HeaderTabPosition: TTabPosition; virtual;
    { Does the run FOLD, as the LAYOUT sees it -- the same shape as HeaderTabPosition and for
      the same reason. A subclass whose own chrome is sized to ONE row declines here, in one
      place, instead of growing a band its chrome does not follow. TTyRibbon is that subclass:
      its File tab, its collapse chevron, its KeyTip chips and two of its MouseDown gates are
      all computed as `MulDiv(TabHeight, PPI, 96)` -- one row -- so a two-row ribbon band would
      be drawn two rows tall and answer clicks over one. It needs
        function TTyRibbon.HeaderMultiLine: Boolean; begin Result := False; end;
      which is outside this change's edit scope and is reported rather than made. }
    function HeaderMultiLine: Boolean; virtual;
    { Protected so a subclass can publish the selection under its own name
      (TTyPageControl: ActivePageIndex). Clamps against GetTabCount, fires
      OnChanging/OnChange, calls DoSelectTab. }
    procedure SetTabIndex(AValue: Integer);
    procedure DoSelectTab(AIndex: Integer); virtual;
    procedure DoReorderTabs(AFromIndex, AToIndex: Integer); virtual;
    procedure RemoveTabData(AIndex: Integer); virtual;
    procedure TabsChanged; virtual;
    { #173: OnChange, for a subclass whose selection changed under it -- the selected tab gone. }
    procedure NotifyTabChange;
    { #173: the band's thickness may have changed: the pages are laid out again inside it and an
      AutoSize strip fits it again. }
    procedure HeaderLayoutChanged;
    { Device-px reserved at the LEFT of the header strip: the tab headers are shifted
      right by this much so a subclass can draw its own leftmost element there (e.g. a
      ribbon "File" tab). Default 0. }
    function HeaderLeftInset: Integer; virtual;
    { Which way this header band READS -- the ONE answer every x-axis consumer in this unit
      takes. RebuildLayout's arrow ends, ToScreenRect/ToReadingX, the RenderTo clip and
      caption slot, and the Left/Right arrow keys all call this and nothing else, so a
      subclass whose OWN chrome is still left-to-right can decline in one place instead of
      shipping a strip that is mirrored in three of its four consumers. TTyRibbon does
      exactly that, and tests/test.rtl.pas pins the decline.

      Default: TControl.IsRightToLeft (controls.pp:1833, = BiDiMode <> bdLeftToRight), which
      is public and works from code even though nothing publishes BiDiMode yet. }
    function HeaderRightToLeft: Boolean; virtual;
    { Does anything live BELOW the header band? A pager (TTyPageControl) hosts its
      pages there, so the area is framed as the page container. A caption-only strip
      (TTyTabSet) hosts nothing: framing it would draw an empty box under the tabs.
      Strip-only mode keeps the frame's TOP border as a baseline rail — the tabs must
      still sit on a line — and drops the rest of the box. }
    function HasPageBody: Boolean; virtual;
    function ActiveTabHasFocus: Boolean; virtual;
    { Is any of the active tab's header on show: a band to draw it on, a visible tab at
      TabIndex, and its header at least partly inside the stretch of band between the overflow
      arrows (HeaderClipBand) -- not scrolled off either end. }
    function ActiveTabOnScreen: Boolean;
    { The stretch of ABand the headers are drawn in: between the two overflow arrows when they
      show, all of it otherwise. RenderTo clips the headers to it. The layout must be current. }
    function HeaderClipBand(const ABand: TRect): TRect;
    procedure WMSetFocus(var Message: TLMSetFocus); message LM_SETFOCUS;
    procedure WMKillFocus(var Message: TLMKillFocus); message LM_KILLFOCUS;
    function FrameOverlapsTabs: Boolean; virtual;
    { Shared by the strip's paint and the page's chrome layer. A caption strip or
      ribbon extends its rail or frame one logical pixel into the tab band. }
    function PageBodyRectAt(AW, AH, APPI: Integer): TRect;
    { The class the page frame resolves in on top of StyleClass, for the moment: '' (the
      default) for none. TTyPageControl answers 'no-active-tab' while no visible active tab
      can carry its focus (#324). }
    function PageFrameStyleClass: string; virtual;
    { The style the page frame is drawn in -- by the strip's paint and by a page container's
      chrome layer alike: the control's own, in PageFrameStyleClass, with the corners that
      meet the visible tabs squared. }
    function PageFrameStyle: TTyStyleSet;
    procedure SetController(AValue: TTyCustomStyleController); override;
    { Drops the Images reference when the list is freed. The setter also registers a
      FreeNotification, because opRemove only reaches us for a component we asked about:
      a list owned by another form (or created with Owner = nil) would be freed without a
      word and leave FImages dangling. }
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    function DialogChar(var Message: TLMKey): Boolean; override;
    procedure AdjustClientRect(var ARect: TRect); override;
    { #430: a StyleOverride or theme change can move a tab width token, and with it the band's
      thickness (wrapped captions, a side band): the pages are laid out again and an AutoSize
      strip fits it again. }
    procedure StyleLayoutChanged; override;
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); override;
    { Used by the title bar to distinguish a tab from the blank caption area. }
    function TitleBarHandlesContextAt(AHost: TControl; const APt: TPoint): Boolean;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState;
                        X, Y: Integer); override;
    { Design-time tab clicks. A native page control's header takes clicks in the designer
      through the widgetset; a custom-drawn strip gets none unless it answers
      CM_DESIGNHITTEST, so the only way to flip pages at design time was typing
      ActivePageIndex into the Object Inspector (QQ-group report, Lazarus 4.2). Answer 1
      only ON a tab: the page body keeps normal designer click-to-select, and so does any
      subclass chrome outside the tab rects (the ribbon's File tab and chevron). Subclasses
      opt in via the virtual. }
    function DesignTabClicksEnabled: Boolean; virtual;
    { Applies a streamed TabIndex: the other half of SetTabIndex's csLoading capture. }
    procedure Loaded; override;
    procedure CMDesignHitTest(var Message: TCMDesignHitTest); message CM_DESIGNHITTEST;
    { Over a tab whose state has a Hint, that is the hint; and the hint is asked for again
      when the pointer leaves the tab, so each tab shows its own. }
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState;
                      X, Y: Integer); override;
    procedure MouseLeave; override;
    { #433: a click and a double click whose press went to the title bar are the bar's. }
    procedure Click; override;
    procedure DblClick; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
                         MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Steppable animation seam (no wall clock): advance the active-tab header
      cross-fade by AMs and return True iff the eased progress changed. Tests
      drive this directly via an access subclass; the lazy TTimer drives it at
      runtime. }
    function AdvanceAnimation(AMs: Integer): Boolean;
    { Arm the header fade toward the active style WITHOUT snapping (Progress:=0;
      Target:=1) so AdvanceAnimation can interpolate it even handle-less. Test
      seam only — at runtime SetTabIndex arms it. }
    procedure ArmTabFade;
    { Eased 0..1 header-fade progress. Exposed for deterministic tests. }
    function GetTabFadeEased: Single;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { A tab's visibility flipped (the page objects live in another unit, so this is
      how they reach the strip). Base: relayout+repaint. TTyPageControl adds the
      selection move off a hidden ACTIVE tab. }
    procedure TabVisibilityChanged(AIndex: Integer); virtual;

    function TabCount: Integer;
    function TabCaption(AIndex: Integer): string;
    { Public pure-ish geometry for tests: device px, (0,0)-local. The close rect is the
      tab's close SLOT: a closable tab has it whether or not --tab-close-show shows a
      button in it (#223). }
    function TyTabHeaderRect(AIndex: Integer): TRect;
    function TyTabCloseRect(AIndex: Integer): TRect;
    { Header overflow scroll geometry (device px, (0,0)-local).
      TyHeaderStripWidth: total unshifted width of all tab headers.
      TyMaxHeaderScroll:  largest valid FHeaderScroll (0 when content fits).
      TyTabScrollLeftRect/TyTabScrollRightRect: the prev/next arrow affordance
        rects, or (0,0,0,0) when the strip fits.
      HeaderRectShifted:  header rect translated by the current scroll offset.
      HeaderShiftPx:      device-px translation from content-space to screen — the
        scroll offset plus, when the overflow arrows show, a left inset equal to the
        left-arrow width so the first tab starts AFTER the left arrow instead of
        being clipped underneath it. }
    function TyHeaderStripWidth: Integer;
    function TyMaxHeaderScroll: Integer;
    function TyTabScrollLeftRect: TRect;
    function TyTabScrollRightRect: TRect;
    function HeaderRectShifted(AIndex: Integer): TRect;
    function HeaderShiftPx: Integer;

    { --- The ONE content-space <-> screen transform, and its exact inverse ------------

      A tab strip has FOUR consumers of the same axis -- the paint, the click hit test,
      the drag-reorder midpoint rule and the overflow scroll offset -- and every one of them
      used to apply `OffsetRect(R, HeaderShiftPx, 0)` for itself, six copies of the same
      line. That was survivable while the transform was a translation, because a translation
      written six times is still the same translation. It stops being survivable the moment
      the transform acquires a direction: a drag whose midpoint rule did not follow the paint
      drops tabs on the wrong side of their neighbour, and no static render test can see it.

      So both directions are named here and nothing in this unit converts by hand.

      CONTENT SPACE is what RebuildLayout builds and is the SAME for all four TabPositions:
      a 1-D run of tabs along a MAIN axis (reading order, tab 0 first, origin 0), each tab
      spanning the band's thickness on the CROSS axis. x carries main, y carries cross. The
      layout problem genuinely is 1-D -- tabs of varying length, one uniform thickness -- so
      the four positions differ ONLY in how that run is embedded in the control's box, which
      is what a transform is for and not what a second builder would be for.

      ToScreenRect runs three steps, in this order:
        1. slide along MAIN by HeaderShiftPx (scroll offset + arrow band + subclass inset);
        2. embed: (main, cross) -> (x, y) at the band box for the current TabPosition. At
           tpTop the band box starts at (0,0) and the map is the identity, so every step is
           a no-op and the result is byte-identical to what this did before TabPosition
           existed;
        3. reflect the SCREEN x about the control's Width when the strip reads
           right-to-left. Reflecting last rather than first is what makes one line cover
           two different meanings of "mirrored": on a top/bottom band the reflected axis IS
           the main one (tab order reverses, as it always did), and on a left/right band it
           is the CROSS one, so the band moves to the opposite edge and the close slot moves
           to the other end of its row -- with no second branch anywhere.

      ToReadingMain: a screen POINT -> the main-axis coordinate in SHIFTED content space,
        i.e. steps 3 and 2 run backwards. `MainOf(pt) in ToScreenRect(R)` and
        `ToReadingMain(pt) in shifted R` are then the same predicate for every point, which
        is the property TyDropIndexAt relies on to keep a single forward comparison instead
        of growing a mirrored copy of it one character away from the original. }
    function ToScreenRect(const AContentRect: TRect): TRect;
    function ToReadingMain(const APt: TPoint): Integer;
    { The CROSS-axis half of the same inverse, and written here rather than anywhere else so
      the two cannot drift: they undo the same two steps of ToScreenRect in the same order,
      and each reads off the axis the other does not.

      They differ in exactly one argument, and it is load-bearing. ToReadingMain may pass a
      thickness of 0 to BandBoxPx because it reads the MAJOR axis, which the thickness does
      not place. This reads the MINOR axis, which is the only thing the thickness DOES place
      (`tpBottom` puts the band at `AH - AThickness`, `tpRight` at `AW - AThickness`), so it
      has to pay for the real one. Passing 0 here would answer as if every band were at the
      top-left, which is right at tpTop and off by the control's whole extent elsewhere. }
    function ToReadingCross(const APt: TPoint): Integer;
    { The horizontal-band form of ToReadingMain, kept because it is public API and because
      a top/bottom band is the only shape whose main axis is x. On a LEFT/RIGHT band the
      main axis is y and an x alone cannot answer: ask ToReadingMain. }
    function ToReadingX(AX: Integer): Integer;

    { --- Where the band is ------------------------------------------------------------

      BandIsVertical:  does the tab run go down the side rather than across the top?
      BandThicknessPx: the band's device-px extent across its MINOR axis -- TabHPx on a
        top/bottom band; on a left/right band the widest caption box, because captions are
        never rotated (see RebuildLayout) and a 28px-wide rail could not hold one.
      BandRect:        the band's physical rect in the control, mirror applied. The arrow
        ends, the paint's backdrop fill and the clip all come off this one rect. }
    function BandIsVertical: Boolean;
    function BandThicknessPx: Integer;
    function BandRect: TRect;

    { The icon a tab draws, or -1 for none: the per-tab index (GetTabImageIndex) with
      OnGetImageIndex given the last word over it. }
    function TabImageIndex(AIndex: Integer): Integer;
    { The icon's slot inside the tab, as drawn (device px, mirror applied), or an empty
      rect when this tab draws no icon. }
    function TabImageRect(AIndex: Integer): TRect;

    { --- Per-tab state ----------------------------------------------------------------

      TabState: what tab AIndex is right now -- GetTabStateAt (the tab's own data), then
        OnGetTabState with the last word. Asked afresh on every call: the strip stores no
        answer, so there is none to go stale when tabs are reordered, closed or renamed.
        An index out of range answers the empty state without asking anyone.
      InvalidateTabStates: the host's way of saying "what you would be told has changed".
        Measures and paints again -- a state can change a tab's width (a slot appearing, a
        preview font) and through it a side band's thickness.
      TabSlotMark: what the tab's slot shows at this moment, pointer included -- a modified
        tab's dot is the close glyph (or the pin) while the pointer is over the tab. Not the
        close glyph of a tab whose button --tab-close-show keeps off screen (#223).
      TabSlotRect: the slot as drawn (device px, mirror applied), or an empty rect for a tab
        that has none. The one rect the mark is painted in and a click is tested against. }
    function TabState(AIndex: Integer): TTyTabState;
    procedure InvalidateTabStates;
    function TabSlotMark(AIndex: Integer): TTyTabSlotMark;
    function TabSlotRect(AIndex: Integer): TRect;

    { --- Owner draw (#429) ------------------------------------------------------------

      TabDrawState: what tab AIndex is right now, as OnDrawTab would be told -- see
        TTyTabDrawState. [] for an index out of range.
      TabContentRect: the rect OnDrawTabContent paints in: the tab as drawn, less its padding
        at both ends and, where it has one, its slot and the gap before it. Empty for an index
        out of range or a hidden tab.
      DefaultDrawTab: paints tab AIndex as the strip paints it -- background, icon, caption,
        slot mark -- into ARect on ACanvas, in AState's look (tdsActive, tdsHot, tdsSelected and
        tdsFocused choose it). For an OnDrawTab handler that wants the default tab and something
        on top: call it with the rect and the state it was given. The icon, slot and caption keep
        their places relative to the rect's top-left corner. Draws through a painter of its own
        and lands over what ACanvas holds, so call it before drawing your additions. }
    function TabDrawState(AIndex: Integer): TTyTabDrawState;
    function TabContentRect(AIndex: Integer): TRect;
    procedure DefaultDrawTab(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect;
      AState: TTyTabDrawState);

    { --- The strip-end buttons (#431) -------------------------------------------------

      NewTab: what a click on the new-tab button does -- a tab added at the end (AddTabData),
        OnInitTab to set it up, then it becomes the current tab. Returns its index, or -1 when
        the strip cannot add one. Works with the button hidden too.
      TabsMenu: the menu the all-tabs button opens, filled for this moment (PopulateTabsMenu),
        themed by this strip's controller, with this strip's Images. Built on first use.
      ShowTabsMenu: opens it under the all-tabs button -- or, with the button hidden, under the
        band's trailing end. False when there is nothing to show or at design time.
      TabButtonRect: where a button is (device px, mirror applied), empty when not shown.
      TabButtonAt: which button is at a point, tbkNone for none. }
    function NewTab: Integer;
    function TabsMenu: TPopupMenu;
    function ShowTabsMenu: Boolean;
    function TabButtonRect(AKind: TTyTabButtonKind): TRect;
    function TabButtonAt(X, Y: Integer): TTyTabButtonKind;

    procedure SetHeaderScroll(AValue: Integer);
    procedure ScrollTabIntoView(AIndex: Integer);

    { --- LCL-named geometry / hit-test / scroll -------------------------------------

      Three members that carry LCL's names, and therefore have to carry LCL's MEANINGS.
      The engine already had a near-twin of each under a Ty- name, and in all three cases
      the twin answers a DIFFERENT question -- which is exactly how a ported call site
      binds to the wrong member and gets a plausible wrong answer instead of a compile
      error. Each is spelled out below against the twin it is not. }

    { The tab header's rect AS DRAWN -- scroll offset and left inset applied. That is what
      TCustomTabControl.TabRect returns (comctrls.pp:476) and what any caller positioning a
      tooltip, a menu or an overlay over a tab needs. TyTabHeaderRect is the UNSHIFTED
      content-space rect: identical while the strip fits, and off by the scroll offset the
      moment it does not. Empty rect for an out-of-range index. }
    function TabRect(AIndex: Integer): TRect;
    { The rectangle the PAGE BODY occupies inside the control -- the area below the header
      band, in control-local device px. LCL's TCustomTabControl.DisplayRect (comctrls.pp:469).
      Nothing exposed this before: the inset existed only inside AdjustClientRect. }
    function DisplayRect: TRect;
    { Which tab is under a point, or -1 for NONE.

      TyDropIndexAt is not this and must not be mistaken for it: it is the drag-reorder
      target resolver, it answers with the nearest slot by shifted midpoints, it clamps into
      [0, Count-1], and so it can NEVER say "no tab here" -- ask it where a right-click
      landed on the empty strip past the last tab and it names the last tab. A context menu
      or a per-tab tooltip built on that opens on the wrong tab. This one hit-tests the real
      shifted header rects, requires the point to be inside the band, and returns -1
      everywhere else (including over the two overflow arrows, which are not tabs). }
    function IndexOfTabAt(X, Y: Integer): Integer; overload;
    function IndexOfTabAt(P: TPoint): Integer; overload;
    { Scroll the header band by Delta TABS -- LCL's unit (comctrls.pp:711/862), not ours.
      SetHeaderScroll takes DEVICE PIXELS, so a mechanical rename of a ported ScrollTabs(2)
      would scroll two pixels and look like nothing happened. Positive Delta moves the band
      toward later tabs. Clamped by SetHeaderScroll. }
    procedure ScrollTabs(Delta: Integer);

    { Drag-reorder helpers (pure, no mutation; device px).
      TyDragThresholdPx: how far (in device px at APPI) a press must move before
        a drag counts as a reorder rather than a click. Small + PPI-scaled.
      TyDropIndexAtPoint: the collection index a drag at a device-px POINT should drop
        into, using shifted header midpoints along the band's main axis. Returns the first
        index i whose shifted midpoint lies past the pointer; clamped to [0, Count-1]
        (default the last index when the pointer is past every midpoint).
      TyDropIndexAt: the same for a top/bottom band, where the main axis is x. Kept
        because it is public API; on a left/right band ask TyDropIndexAtPoint. }
    function TyDragThresholdPx(APPI: Integer): Integer;
    function TyDropIndexAt(X, APPI: Integer): Integer;
    function TyDropIndexAtPoint(const APt: TPoint; APPI: Integer): Integer;
    { Where a drag may carry tab AFromIndex when it asks for AToIndex, pinned tabs
      considered: an unpinned tab is not carried in front of a pinned one, and a pinned tab
      is not carried behind an unpinned one -- it stops at the last place that breaks
      neither. So a block of pinned tabs the host has put first stays a block under the
      user's hands. The strip does not sort: the order of the tabs is the host's, and only
      the drag gesture goes through this (MovePage and the host's own moves do not). }
    function TyPinnedDropIndex(AFromIndex, AToIndex: Integer): Integer;

    { The tab index whose slot the pointer is on, when a click there would act -- the close
      glyph, or a pin -- or -1. Distinct from whole-tab hover (FHoverTab): the mark lights up
      on its own so the user sees a precise target. A dot nothing can be done with (a
      modified tab on a strip without close buttons) is not one, nor is a close button
      --tab-close-show keeps off screen (#223). Read-only; driven by MouseMove/MouseLeave. }
    property TyTabHoverClose: Integer read FHoverClose;

    { On by default. When enabled and the control has a window handle, switching
      tabs cross-fades the newly-active header background from the inactive to the
      active style; with no handle (every render test) it snaps, preserving the
      existing exact-pixel header tests. Pages always switch instantly. }
    property AnimationsEnabled: Boolean read FAnimationsEnabled write FAnimationsEnabled default True;
    { The active selection. PUBLIC (not published) on the base: streaming and a
      published RTTI default belong to a concrete subclass that owns real tab
      data. Routes through SetTabIndex, which clamps against GetTabCount, fires
      the OnChanging veto + DoSelectTab + OnChange, and arms the header fade. }
    property TabIndex: Integer read FTabIndex write SetTabIndex;

    { Which edge the tab band sits on. LCL's type and LCL's four values, so a ported
      `TabPosition := tpBottom` compiles and a ported .lfm streams.

      PUBLIC here and PUBLISHED on the concrete subclasses (TTyPageControl, TTyTabSet)
      rather than published here, because TTyRibbon is the third subclass of this engine
      and its own chrome -- the File tab, the collapse chevron, the KeyTip chips -- is
      pinned to a top band. Publishing on the base would have put a property in the
      ribbon's Object Inspector that moves the tabs and leaves that chrome behind.
      A subclass that wants to refuse outright overrides HeaderTabPosition.

      One respect in which this is NOT LCL's tpLeft/tpRight, deliberately: LCL delegates to
      comctl32's TCS_VERTICAL, which ROTATES the caption 90 degrees. We do not rotate --
      the band becomes a stack of full-width rows with upright captions, sized to the widest
      one, which is what every modern themed tab rail does and what this painter can draw
      crisply at any DPI. docs/controls/pagecontrol.md records the divergence. }
    property TabPosition: TTabPosition read FTabPosition write SetTabPosition default tpTop;

    { Let the run FOLD rather than overflow. LCL's name, LCL's default, and LCL's mutual
      exclusion with the scroll affordance: with MultiLine on there is nothing off-screen to
      scroll to, so the two arrow bands are dropped and the offset is pinned at 0. Half of
      this feature would be worse than none -- a strip that both wrapped AND kept the arrows
      would eat 16px at each end of every row to reach content that is already visible.

      It generalises to the side bands with no code of its own, because the layout is 1-D:
      a tpLeft band that folds grows a second COLUMN, which is the same statement about the
      cross axis that a second row is on a top band. comctl32's TCS_MULTILINE + TCS_VERTICAL
      does the same, so this is one of the places we and LCL agree.

      What it does NOT do, deliberately, is move the rows about when the selection changes.
      Delphi/comctl32 re-seat the selected row next to the page body (and TCS_SCROLLOPPOSITE
      picks which way the others go). We do not, and therefore do not offer ScrollOpposite
      either: that rearrangement is what turns selection from a RENDER state into a LAYOUT
      input, and this control has a drag-reorder gesture comctl32 has never had -- during a
      drag the selection is pinned to the POSITION, so a reorder across a row boundary would
      re-fold the band underneath the pointer mid-gesture. docs/controls/pagecontrol.md
      records the divergence.

      PUBLIC here and PUBLISHED on TTyPageControl / TTyTabSet, for the reason TabPosition is:
      TTyRibbon's chrome is one row tall. See HeaderMultiLine. }
    property MultiLine: Boolean read FMultiLine write SetMultiLine default False;
    { With MultiLine on, should a row keep its tabs' natural extents and leave the tail of the
      row empty? LCL's polarity, which reads backwards until you look at the style bit:
      TCS_RAGGEDRIGHT is set when the property is TRUE, and WITHOUT it comctl32 stretches each
      row to fill the band. So False -- the default -- is the JUSTIFIED one. Inert while
      MultiLine is off, where there is only ever one row and nothing to justify against. }
    property RaggedRight: Boolean read FRaggedRight write SetRaggedRight default False;
    { How many rows the run folded into: 0 with no tabs, 1 whenever MultiLine is off.

      READ-ONLY, as LCL has it, and public rather than published for the same reason it is
      read-only: it is the RESULT of the fold, so it has no setter, and a published property
      without a setter is one TWriter.WriteProperty skips and the Object Inspector reports as
      unreadable. }
    property RowCount: Integer read GetRowCount;
    { TCustomTabControl publishes TabStop; ours is public (the custom class publishes
      nothing beyond the LCL root), with the default a tab strip has. }
    property TabStop default True;
    { The icon source for the tab headers, indexed by the per-tab image index.

      A TCustomImageList, like every Images property in the library: a TTyVirtualImageList
      (which is one) is drawn at the exact size the tab asks for, any other list through its
      registered resolutions (tyControls.ImageDraw). A change of the list re-measures the tabs
      through its TChangeLink. }
    property Images: TCustomImageList read FImages write SetImages;
    { Logical-px edge to render tab icons at. 0 (the default) follows the --tab-icon-size
      theme token, which is what keeps icons in step with a density change; a non-zero
      value pins them. LCL's ImagesWidth picks a RESOLUTION out of a multi-resolution list;
      ours is a size request, because a virtual list renders at whatever size it is asked. }
    property ImagesWidth: Integer read FImagesWidth write SetImagesWidth default 0;
    { Last word on a tab's icon -- fired after the per-tab index has been read, with
      AImageIndex seeded from it. -1 draws no icon. }
    property OnGetImageIndex: TTyTabGetImageIndexEvent read FOnGetImageIndex write FOnGetImageIndex;

    { #430. How wide the tabs are, in logical px -- three views of the tokens --tab-width,
      --tab-min-width and --tab-max-width in this strip's own StyleOverride, the way
      CloseButton's properties are (#226): they keep no state, nothing of them is streamed but
      StyleOverride, and -1 -- the default -- takes the declaration out, so the theme decides.

        TabWidth     every tab this wide, slot and icon included; a caption that does not fit
                     ends in an ellipsis (or wraps, with TabWordWrap). 0: each tab as wide as
                     its caption needs. VCL's TabWidth, whose 0 is the same "as wide as needed".
        TabMinWidth  the narrowest a tab sized by its caption gets (a slot adds to it).
                     0: no floor.
        TabMaxWidth  the widest a tab sized by its caption gets; a longer caption ends in an
                     ellipsis (or wraps). 0: no cap. When it is below TabMinWidth the floor
                     wins, as in CSS.

      A tab's own width (TTyTabState.Width, TTyTabSheet.TabWidth) beats TabWidth, and neither
      is floored or capped: a width that was asked for is the width. On a left or right band
      these are the band's thickness -- the width of its widest tab. }
    property TabWidth: Integer index 0 read GetWidthToken write SetWidthToken
      stored False default -1;
    property TabMinWidth: Integer index 1 read GetWidthToken write SetWidthToken
      stored False default -1;
    property TabMaxWidth: Integer index 2 read GetWidthToken write SetWidthToken
      stored False default -1;
    { Header band height in logical px, DPI-scaled at paint time. Left unset it follows
      the theme's --control-height token, so the strip is 28 at classic density and 38 at
      modern density automatically. Set it explicitly and that value wins; assign
      TyTabHeightAuto (or any negative, as LCL does) to hand it back to the theme.

      0 means NO band -- the pages fill the whole control and the host drives paging
      itself. This is where we differ from LCL, ON PURPOSE: LCL's 0 means "size it from
      the font", which is what our UNSET state already does, and LCL spells "no band"
      ShowTabs := False. The only code this catches out is a port that assigns a literal
      0 expecting auto; TyTabHeightAuto is the value it wants, and a Lazarus .lfm can
      never carry the trap because LCL streams TabHeight only when > 0.

      Integer, not LCL's Smallint: narrowing would make an over-large assignment wrap
      silently under the default {$R-}, which is the same class of quiet corruption this
      property is being cleaned up for. Widening costs nothing.

      `stored FTabHeightExplicit`, not LCL's `TabHeight > 0`: a designed-in 0 is a real
      decision that must round-trip through the .lfm, and > 0 would drop it on every
      reload -- the band would silently come back. }
    property TabHeight: Integer read GetTabHeight write SetTabHeight stored FTabHeightExplicit;
    property TabsClosable: Boolean read FTabsClosable write SetTabsClosable default False;
    { A middle click on a tab closes it, by the same road as its close glyph -- OnTabClose
      and its veto included -- when the button comes up over the tab it went down on. Only
      where the tab can be closed at all (TabsClosable), and never a pinned tab. }
    property MiddleClickClose: Boolean read FMiddleClickClose write FMiddleClickClose default True;
    { #226. The close button's tokens as properties: which tabs show it, its colours, its
      radius and its size. A view of this strip's own StyleOverride -- see TTyTabCloseButton. }
    property CloseButton: TTyTabCloseButton read FCloseButton write SetCloseButton;
    property OnTabClose: TTyTabCloseEvent read FOnTabClose write FOnTabClose;
    { The state of each tab -- see TTyTabState and TabState. Called on every measure, paint
      and hit test: keep the handler cheap and free of side effects. }
    property OnGetTabState: TTyTabGetStateEvent read FOnGetTabState write SetOnGetTabState;
    property OnTabPinClick: TTyTabPinClickEvent read FOnTabPinClick write FOnTabPinClick;
    { #429. Owner draw -- see TTyTabStripDrawTabEvent and TTyTabStripDrawTabContentEvent. With
      both assigned, OnDrawTab has the tab and OnDrawTabContent is not asked. Each is asked tab
      by tab in index order, for the visible tabs only. }
    property OnDrawTab: TTyTabStripDrawTabEvent read FOnDrawTab write SetOnDrawTab;
    property OnDrawTabContent: TTyTabStripDrawTabContentEvent read FOnDrawTabContent
      write SetOnDrawTabContent;
    { #431. Two glyph buttons at the band's trailing end (the right end; the left one mirrored;
      the bottom of a side band), the new-tab button nearer the tabs. They take their stretch
      off the tabs' run: the tabs fold, or overflow and scroll, before them. TTabView's names.
        ShowAddTabButton    a "+" that adds a tab (NewTab; OnInitTab sets it up). Ctrl+T does
                            the same while the strip has the focus.
        ShowTabsMenuButton  a drop-down chevron that lists every tab in a menu and selects the
                            one picked. Alt+Down and F4 open it while the strip has the focus.
      Their look is the theme's TyTabButton rule (:hover, :active while pressed), their size
      --tab-button-width and --tab-button-size, their marks --glyph-tab-add / --glyph-tab-menu.
      Off by default, as the strip was. Inert at design time.
      Declared PROTECTED below, and public on TTyPageControl / TTyTabSet: TTyRibbon's own
      chrome holds the band's trailing end (its collapse chevron), and the ribbon never raises
      them. }
    property OnChanging: TTyTabChangingEvent read FOnChanging write FOnChanging;
    property OnReorder: TTyTabReorderEvent read FOnReorder write FOnReorder;
  protected
    { Protected, as TCustomTabControl.OnChange is (comctrls.pp:472). }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { #430. A caption that does not fit its tab -- one narrowed by TabWidth, TabMaxWidth or a
      width of its own -- breaks into lines (at spaces, and between CJK characters) instead of
      ending in an ellipsis, and so does a caption with line breaks in it; the band grows to
      the tab with the most lines (on a left or right band that tab grows down the band).
      TTabView's TabOptions.WordWrap. Not MultiLine, which lays the TABS out in several rows.
      Off by default, which is the strip as it was. With TabHeight = 0 there is no band to grow.

      PROTECTED here and public on TTyPageControl / TTyTabSet, for the reason MultiLine has
      HeaderMultiLine: TTyRibbon's chrome is one row tall, and a wrapped caption would grow its
      band under that chrome. The ribbon never raises it. }
    property TabWordWrap: Boolean read FTabWordWrap write SetTabWordWrap default False;
    { #431. See the public section above (by NewTab) for what they do. }
    property ShowAddTabButton: Boolean read FShowAddTabButton write SetShowAddTabButton
      default False;
    property ShowTabsMenuButton: Boolean read FShowTabsMenuButton write SetShowTabsMenuButton
      default False;
    property OnInitTab: TTyTabInitEvent read FOnInitTab write FOnInitTab;
    { #433. Delphi 13.2 TTabView's BackgroundHitTestTransparent: when the strip sits in a
      TTyTitleBar, a press on its empty part -- no tab, no overflow arrow, no strip-end
      button -- is the title bar's: the window drags from there, a double click maximizes it
      (or does the form's CaptionAction), and the bar's OnMouseDown / OnDblClick hear it. The
      strip does not: no OnMouseDown, OnClick or OnDblClick of its own, and it takes no focus.
      Off the title bar, and at design time, it changes nothing.

      Off on the engine, which TTyPageControl and TTyRibbon keep; TTyTabSet raises it and
      turns it on (see there). Every widgetset: the press is handed on in code rather than by
      the Win32 hit-test answer TTabView gives (HTTRANSPARENT), which GTK, Qt and Cocoa do not
      have. }
    property BackgroundHitTestTransparent: Boolean read FBackgroundHitTestTransparent
      write FBackgroundHitTestTransparent default False;
  end;

function TyTabCloseShowOf(const AText: string): TTyTabCloseShow;

implementation

uses
  LCLIntf, // IntersectClipRect -- the owner-draw clip (#429)
  tyControls.Menu,  // TTyImagesMenu -- the themed tabs menu (#431)
  tyControls.StrConsts   // the strip-end buttons' tooltips (#431)
  {$IFDEF LCLWin32}
  , tyControls.Form
  {$ENDIF}
  {$IF LCL_FULLVERSION < 4000000}
  , Forms   // Application.ActivateHint -- see MouseMove
  {$ENDIF};

type
  TTyDialogCharAccess = class(TControl);   // DialogChar is protected
  { #433: a title bar's mouse methods are protected; the strip hands a press to them. }
  TTyHandOffAccess = class(TControl);
  {$IFDEF LCLWin32}
  TTyTitleBarAccess = class(TTyCustomTitleBar);
  {$ENDIF}

{ #223. The word of --tab-close-show. Anything else, and nothing, is 'always'. }
function TyTabCloseShowOf(const AText: string): TTyTabCloseShow;
var
  v: string;
begin
  v := LowerCase(Trim(AText));
  if v = 'active' then
    Result := tcsActive
  else if v = 'hover' then
    Result := tcsHover
  else
    Result := tcsAlways;
end;

{ TTyCustomTabStrip }

{ TTyTabCloseButton (#226) }

const
  TyTabCloseShowToken = '--tab-close-show';
  TyTabCloseColorTokens: array[0..3] of string = ('--tab-close-color',
    '--tab-close-background', '--tab-close-hover-color', '--tab-close-hover-background');
  TyTabCloseMetricTokens: array[0..1] of string = ('--tab-close-radius', '--tab-close-size');
  { #430. TabWidth, TabMinWidth, TabMaxWidth, by their index. }
  TyTabWidthTokens: array[0..2] of string = ('--tab-width', '--tab-min-width', '--tab-max-width');

constructor TTyTabCloseButton.Create(AStrip: TTyCustomTabStrip);
begin
  inherited Create;
  FStrip := AStrip;
end;

function TTyTabCloseButton.GetOwner: TPersistent;
begin
  Result := FStrip;
end;

procedure TTyTabCloseButton.Put(const AName, AValue: string);
begin
  FStrip.StyleOverride := TyOverrideWith(FStrip.StyleOverride, AName, AValue);
end;

procedure TTyTabCloseButton.Assign(Source: TPersistent);
var
  theirs, mine, v: string;
  i: Integer;

  procedure Take(const AName: string);
  begin
    if not TyOverrideDeclared(theirs, AName, v) then v := '';
    mine := TyOverrideWith(mine, AName, v);
  end;

begin
  if not (Source is TTyTabCloseButton) then
  begin
    inherited Assign(Source);
    Exit;
  end;
  if Source = Self then Exit;
  theirs := TTyTabCloseButton(Source).FStrip.StyleOverride;
  mine := FStrip.StyleOverride;
  Take(TyTabCloseShowToken);
  for i := Low(TyTabCloseColorTokens) to High(TyTabCloseColorTokens) do
    Take(TyTabCloseColorTokens[i]);
  for i := Low(TyTabCloseMetricTokens) to High(TyTabCloseMetricTokens) do
    Take(TyTabCloseMetricTokens[i]);
  FStrip.StyleOverride := mine;
end;

function TTyTabCloseButton.GetVisibility: TTyTabCloseVisibility;
var
  s: string;
begin
  if not FStrip.OwnStyleToken(TyTabCloseShowToken, s) then Exit(tcvTheme);
  case TyTabCloseShowOf(s) of     // read as the strip reads it
    tcsActive: Result := tcvActive;
    tcsHover:  Result := tcvHover;
  else
    Result := tcvAlways;
  end;
end;

procedure TTyTabCloseButton.SetVisibility(AValue: TTyTabCloseVisibility);
const
  Words: array[TTyTabCloseVisibility] of string = ('', 'always', 'active', 'hover');
begin
  if GetVisibility = AValue then Exit;
  Put(TyTabCloseShowToken, Words[AValue]);
end;

function TTyTabCloseButton.GetColorAt(AIndex: Integer): TColor;
var
  c: TTyColor;
begin
  if not FStrip.OwnStyleColor(TyTabCloseColorTokens[AIndex], c) then
    Result := clDefault
  else if TyAlphaOf(c) = 0 then
    Result := clNone
  else
    Result := TyColorToLCL(c);
end;

procedure TTyTabCloseButton.SetColorAt(AIndex: Integer; AValue: TColor);
var
  rgb: TColor;
begin
  if GetColorAt(AIndex) = AValue then Exit;
  if AValue = clDefault then
    Put(TyTabCloseColorTokens[AIndex], '')
  else if AValue = clNone then
    Put(TyTabCloseColorTokens[AIndex], 'transparent')
  else
  begin
    rgb := ColorToRGB(AValue);
    Put(TyTabCloseColorTokens[AIndex],
      Format('#%.2X%.2X%.2X', [Red(rgb), Green(rgb), Blue(rgb)]));
  end;
end;

function TTyTabCloseButton.GetMetricAt(AIndex: Integer): Integer;
begin
  if not FStrip.OwnStyleMetric(TyTabCloseMetricTokens[AIndex], Result) then Result := -1;
end;

{ Radius (index 0) takes 0 -- a square chip. Size (index 1) does not: a button of no size is
  no button, so 0 there is "not set", like any negative number. }
procedure TTyTabCloseButton.SetMetricAt(AIndex: Integer; AValue: Integer);
begin
  if (AIndex = 1) and (AValue = 0) then AValue := -1;
  if GetMetricAt(AIndex) = AValue then Exit;
  if AValue < 0 then
    Put(TyTabCloseMetricTokens[AIndex], '')
  else
    Put(TyTabCloseMetricTokens[AIndex], IntToStr(AValue) + 'px');
end;

constructor TTyCustomTabStrip.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyAccelRegister(Self);
  FTabIndex  := -1;
  FPendingTabIndex := -1;
  FTabHeight := 28;             { fallback; unused while FTabHeightExplicit=False }
  FTabHeightExplicit := False;  { follow --control-height (density-aware) until set }
  FHoverTab  := -1;
  FHoverClose := -1;
  FHeaderScroll := 0;
  FDragTab   := -1;
  FDragging  := False;
  FDragOrigin := -1;
  FTabsClosable := False;
  FTabPosition := tpTop;
  FBandThickness := 0;
  FMultiLine := False;
  FRaggedRight := False;
  FRowCount := 0;
  FImagesWidth := 0;
  FMiddleClickClose := True;
  FMiddleTab := -1;
  FAnimationsEnabled := True;
  { Active-tab header cross-fade: rests at 1 (settled = active style), ~120ms full
    traversal, decelerating. Mirrors the Button hover-fade timing. }
  FTabFade.Progress := 1;
  FTabFade.Target := 1;
  FTabFade.DurationMs := 120;
  FTabFade.Easing := teEaseOutCubic;
  TabStop    := True;
  Width      := 300;
  Height     := 200;
  FImagesLink := TChangeLink.Create;
  FImagesLink.OnChange := @ImagesListChanged;
  FCloseButton := TTyTabCloseButton.Create(Self);
end;

destructor TTyCustomTabStrip.Destroy;
begin
  if FImages <> nil then FImages.UnRegisterChanges(FImagesLink);
  FreeAndNil(FImagesLink);
  { FTimer is owned by Self (would be freed by DestroyComponents), but free it
    explicitly first so the OnTimer callback can never fire mid-teardown. }
  FreeAndNil(FTimer);
  FreeAndNil(FTabsMenu);   // #431: nobody else owns it
  TyAccelUnregister(Self);
  FreeAndNil(FCloseButton);
  inherited Destroy;
end;

procedure TTyCustomTabStrip.SetCloseButton(AValue: TTyTabCloseButton);
begin
  FCloseButton.Assign(AValue);
end;

function TTyCustomTabStrip.DialogChar(var Message: TLMKey): Boolean;
var I: Integer;
begin
  { #142: IsEnabled, not Enabled -- inside a disabled panel the strip is disabled too, and its
    tab accelerators went on switching pages. }
  if IsEnabled and TyShownInForm(Self) then
    for I := 0 to GetTabCount - 1 do
      if GetTabVisibleAt(I)         // a hidden tab shows no label, so no discoverable accel
        and TyIsAccelKey(Message, GetTabCaption(I)) then
      begin
        SetTabIndex(I);
        Exit(True);
      end;
  { #142: then the children shown, only. TWinControl asks every child, so a page control's
    hidden pages answered the Alt keys of the controls on them, taking them from the page on
    screen; LCL asks the active page alone. }
  for I := 0 to ControlCount - 1 do
    if Controls[I].Visible and TTyDialogCharAccess(Controls[I]).DialogChar(Message) then
      Exit(True);
  Result := False;
end;

{ Default virtual hooks. Subclasses override these to wire real tab data:
  GetTabClosableAt reports per-tab closability; DoSelectTab/DoReorderTabs/
  RemoveTabData react to selection/reorder/close gestures; TabsChanged repaints
  when the header model changed (suppressed during streaming). }
function TTyCustomTabStrip.GetTabVisibleAt(AIndex: Integer): Boolean;
begin
  Result := True;
end;

function TTyCustomTabStrip.NearestVisibleTab(AFrom, AStep: Integer; AWrap: Boolean): Integer;
var
  i, n: Integer;
begin
  Result := AFrom;
  n := GetTabCount;
  if (n = 0) or (AStep = 0) then Exit;
  i := AFrom;
  repeat
    Inc(i, AStep);
    if AWrap then
      i := (i + n) mod n
    else if (i < 0) or (i >= n) then
      Exit;                          // ran off the end: stay put
    if i = AFrom then Exit;          // full circle: nothing else is visible
    if GetTabVisibleAt(i) then Exit(i);
  until False;
end;

procedure TTyCustomTabStrip.TabVisibilityChanged(AIndex: Integer);
begin
  TabsChanged;
end;

function TTyCustomTabStrip.GetTabClosableAt(AIndex: Integer): Boolean;
begin
  Result := FTabsClosable;
end;

{ #223. --tab-close-show as this strip reads it: its own StyleOverride, then the theme. }
function TTyCustomTabStrip.CloseShowMode: TTyTabCloseShow;
begin
  Result := TyTabCloseShowOf(StyleToken('--tab-close-show', 'always'));
end;

{ #223. Whether a CLOSABLE tab's button is on screen. AHoverTab is the tab the pointer is on:
  FHoverTab for a paint, and the tab itself for a press or a move that landed on it -- the
  pointer is on that tab whether or not a move was seen first (after a close the next tab
  slides under a pointer that never moved). The paint, the hover scan and the press ask
  here, so a button that is not drawn is never lit and never closes. }
function TTyCustomTabStrip.CloseShown(AIndex, AHoverTab: Integer;
  AShow: TTyTabCloseShow): Boolean;
begin
  case AShow of
    tcsActive: Result := AIndex = FTabIndex;
    tcsHover:  Result := (AIndex = FTabIndex) or (AIndex = AHoverTab);
  else
    Result := True;
  end;
end;

{ #223. A colour token that may not be set. StyleColor answers a missing token, and one
  whose value is no colour, with the default it was handed, so the token is read against
  two different defaults: a real colour comes back the same both times. }
function TTyCustomTabStrip.CloseColorToken(const AName: string; out AColor: TTyColor): Boolean;
const
  ProbeA = TTyColor($01020304);
  ProbeB = TTyColor($04030201);
begin
  AColor := StyleColor(AName, ProbeA);
  Result := (AColor <> ProbeA) or (StyleColor(AName, ProbeB) = ProbeA);
end;

{ #223. The close-button tokens a paint needs, read once for it. }
procedure TTyCustomTabStrip.ReadCloseLook(out ALook: TTyTabCloseLook);
begin
  ALook.Show := CloseShowMode;
  ALook.HasInk       := CloseColorToken('--tab-close-color', ALook.Ink);
  ALook.HasChip      := CloseColorToken('--tab-close-background', ALook.Chip);
  ALook.HasHoverInk  := CloseColorToken('--tab-close-hover-color', ALook.HoverInk);
  ALook.HasHoverChip := CloseColorToken('--tab-close-hover-background', ALook.HoverChip);
  ALook.Radius := StyleMetric('--tab-close-radius', -1);
end;

procedure TTyCustomTabStrip.DoSelectTab(AIndex: Integer);
begin
end;

procedure TTyCustomTabStrip.DoReorderTabs(AFromIndex, AToIndex: Integer);
begin
end;

procedure TTyCustomTabStrip.RemoveTabData(AIndex: Integer);
begin
end;

procedure TTyCustomTabStrip.TabsChanged;
begin
  if csLoading in ComponentState then Exit;
  { #173: on a side band the thickness is the widest tab, and folded rows are as many as the
    captions need -- a caption, an icon, a page shown or added can change it. The pages were
    left at the old inset. #430: a caption that wraps can add a line to the band too. }
  if BandNeedsLayout then
    HeaderLayoutChanged
  else
    Invalidate;
end;

procedure TTyCustomTabStrip.NotifyTabChange;
begin
  if Assigned(FOnChange) and not FApplyingStreamed then
    FOnChange(Self);
end;

procedure TTyCustomTabStrip.HeaderLayoutChanged;
begin
  Realign;
  InvalidatePreferredSize;   { a parent sizing to it asks again too }
  if AutoSize then AdjustSize;
  Invalidate;
end;

{ #173: a change inside the list -- an icon added, replaced, a new size -- re-measures the tabs,
  as a new list does; it was never seen. }
procedure TTyCustomTabStrip.ImagesListChanged(Sender: TObject);
begin
  if csDestroying in ComponentState then Exit;
  DoImagesChanged;
  HeaderLayoutChanged;
end;

function TTyCustomTabStrip.HeaderLeftInset: Integer;
begin
  Result := 0;
end;

function TTyCustomTabStrip.HeaderRightToLeft: Boolean;
begin
  Result := IsRightToLeft;
end;

function TTyCustomTabStrip.HeaderTabPosition: TTabPosition;
begin
  Result := FTabPosition;
end;

function TTyCustomTabStrip.HeaderMultiLine: Boolean;
begin
  Result := FMultiLine;
end;

function TTyCustomTabStrip.GetTabImageIndex(AIndex: Integer): Integer;
begin
  { The base owns no tab data, so it owns no per-tab index either. }
  Result := -1;
end;

procedure TTyCustomTabStrip.DoImagesChanged;
begin
  { The base owns no tabs, so there is nothing to re-resolve. TTyPageControl overrides this. }
end;

function TTyCustomTabStrip.HasPageBody: Boolean;
begin
  Result := True;
end;

function TTyCustomTabStrip.ActiveTabHasFocus: Boolean;
begin
  Result := False;
end;

{ The focus ring follows the strip's own window. When focus moves between
  the strip and an editor on its page, LCL keeps the strip in the focus path
  and skips DoExit/DoEnter. Repaint on the direct focus change as well. }
procedure TTyCustomTabStrip.WMSetFocus(var Message: TLMSetFocus);
begin
  inherited;
  if not (csDestroying in ComponentState) then Invalidate;
end;

procedure TTyCustomTabStrip.WMKillFocus(var Message: TLMKillFocus);
begin
  if not (csDestroying in ComponentState) then Invalidate;
  inherited;  // preserve LCL's EditingDone notification
end;

function TTyCustomTabStrip.FrameOverlapsTabs: Boolean;
begin
  Result := True;
end;

procedure TTyCustomTabStrip.EnsureTimer;
begin
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Enabled := False;
    FTimer.Interval := 16;  // ~60fps
    FTimer.OnTimer := @HandleTimer;
  end;
end;

procedure TTyCustomTabStrip.HandleTimer(Sender: TObject);
begin
  if AdvanceAnimation(FTimer.Interval) then
    Invalidate;
  if not FTabFade.Running then
    FTimer.Enabled := False;
end;

function TTyCustomTabStrip.AdvanceAnimation(AMs: Integer): Boolean;
begin
  Result := FTabFade.Advance(AMs);
end;

procedure TTyCustomTabStrip.ArmTabFade;
begin
  FTabFade.Progress := 0;
  FTabFade.Target := 1;
end;

function TTyCustomTabStrip.GetTabFadeEased: Single;
begin
  Result := FTabFade.Eased;
end;

{ The header engine only needs the inherited controller wiring; a page-owning
  subclass overrides this to propagate the controller down to its child pages. }
procedure TTyCustomTabStrip.SetController(AValue: TTyCustomStyleController);
begin
  inherited SetController(AValue);
end;

{ Shared tab-header-band height: TabHeight logical px → device px at APPI.
  TabHeight = 0 means NO strip and must survive the scale: the old `if Result < 1 then 1`
  floor made "hidden" impossible — it turned 0 into a 1px band that still painted a 1px
  slice of every tab caption. A NON-zero TabHeight still floors at 1px, so a tiny-but-
  present strip cannot round away to nothing at a low DPI. }
function TTyCustomTabStrip.TabHPx(APPI: Integer): Integer;
var
  H: Integer;
begin
  H := GetTabHeight;
  if H <= 0 then Exit(0);
  Result := MulDiv(H, APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomTabStrip.TabCount: Integer;
begin
  Result := GetTabCount;
end;

function TTyCustomTabStrip.TabCaption(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < GetTabCount) then
    Result := GetTabCaption(AIndex)
  else
    Result := '';
end;

{ Measure the rendered caption width using a scratch TBitmap canvas so CJK and
  variable-width fonts are handled correctly (same pattern as TTyGroupBox). }
function TTyCustomTabStrip.TabCaptionWidth(const ACaption: string;
  const AStyle: TTyStyleSet; APPI: Integer): Integer;
var
  MeasBmp: TBitmap;
begin
  MeasBmp := TBitmap.Create;
  try
    MeasBmp.SetSize(1, 1);
    // The weight too: the caption is DRAWN with TabStyle.FontWeight, and a bold caption
    // measured as regular makes a tab narrower than its own ink.
    TyConfigureMeasureFont(MeasBmp.Canvas, AStyle.FontName, ResolveFontSize(AStyle),
      AStyle.FontWeight, APPI);
    Result := MeasBmp.Canvas.TextWidth(ACaption);
  finally
    MeasBmp.Free;
  end;
  if Result < 1 then Result := 1;
end;

procedure TTyCustomTabStrip.SetTabsClosable(AValue: Boolean);
begin
  if FTabsClosable = AValue then Exit;
  FTabsClosable := AValue;
  Invalidate;
end;

{ Moving the band moves the client rect's inset from one edge to another, so the pages
  must be RE-ALIGNED and not merely repainted -- the same reason SetTabHeight calls
  Realign. Invalidate alone would leave every alClient page covering the new band. }
procedure TTyCustomTabStrip.SetTabPosition(AValue: TTabPosition);
begin
  if FTabPosition = AValue then Exit;
  FTabPosition := AValue;
  { The scroll offset is measured along the main axis, and the main axis just changed
    length (Width <-> Height): an offset valid for the old axis is meaningless on the new
    one. Reset rather than clamp -- clamping would silently keep a fraction of it. }
  FHeaderScroll := 0;
  HeaderLayoutChanged;   { #173: an AutoSize strip fits the new band }
end;

{ Folding changes the band's THICKNESS (one row becomes RowCount rows), which is the client
  rect's inset -- so this is the same Realign-not-just-Invalidate rule SetTabHeight and
  SetTabPosition already carry, and for the same reason: Invalidate alone would leave every
  alClient page at its old bounds, covering the rows that just appeared.

  The scroll offset is dropped rather than clamped. Turning MultiLine ON removes overflow
  entirely, so any surviving offset would be a shift with nothing left to shift towards;
  turning it OFF re-measures the run from scratch and RebuildLayout re-clamps anyway. }
procedure TTyCustomTabStrip.SetMultiLine(AValue: Boolean);
begin
  if FMultiLine = AValue then Exit;
  FMultiLine := AValue;
  FHeaderScroll := 0;
  HeaderLayoutChanged;   { #173: an AutoSize strip fits the new band }
end;

{ Justification only moves tabs ALONG their row, so unlike MultiLine this cannot change the
  band's thickness and an Invalidate would do. Realign anyway: it is one layout pass, and the
  alternative is a pair of near-identical setters where one re-lays and the other does not,
  which is the kind of difference that survives a review and then has to be found. }
procedure TTyCustomTabStrip.SetRaggedRight(AValue: Boolean);
begin
  if FRaggedRight = AValue then Exit;
  FRaggedRight := AValue;
  Realign;
  Invalidate;
end;

function TTyCustomTabStrip.GetRowCount: Integer;
begin
  RebuildLayout(Font.PixelsPerInch);
  Result := FRowCount;
end;

procedure TTyCustomTabStrip.SetImages(AValue: TCustomImageList);
begin
  if FImages = AValue then Exit;
  if FImages <> nil then
  begin
    FImages.UnRegisterChanges(FImagesLink);
    FImages.RemoveFreeNotification(Self);
  end;
  FImages := AValue;
  if FImages <> nil then
  begin
    FImages.FreeNotification(Self);
    FImages.RegisterChanges(FImagesLink);
  end;
  { A list arriving is when each page's streamed-but-pending ImageIndex can finally become a name
    (TTyPageControl overrides this; the base does nothing). }
  DoImagesChanged;
  { Icons take room inside every header, so this is a LAYOUT change, not a repaint:
    gaining or losing the list re-measures each tab. Realign because the band's thickness
    on a left/right band is the widest caption box and the icon slot is inside it. }
  Realign;
  Invalidate;
end;

procedure TTyCustomTabStrip.SetImagesWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;   // 0 = follow the theme token; negative is not a size
  if FImagesWidth = AValue then Exit;
  FImagesWidth := AValue;
  Realign;
  Invalidate;
end;

{ #430. What this strip's own StyleOverride declares, or -1: the theme's. }
function TTyCustomTabStrip.GetWidthToken(AIndex: Integer): Integer;
begin
  if not OwnStyleMetric(TyTabWidthTokens[AIndex], Result) then Result := -1;
  if Result < -1 then Result := -1;
end;

{ Writes the declaration, or takes it out for any negative. Setting the value it shows changes
  nothing, so an override written by hand survives a round through the Object Inspector. The
  StyleOverride change is what lays the strip out again (StyleLayoutChanged). }
procedure TTyCustomTabStrip.SetWidthToken(AIndex: Integer; AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if GetWidthToken(AIndex) = AValue then Exit;
  if AValue < 0 then
    StyleOverride := TyOverrideWith(StyleOverride, TyTabWidthTokens[AIndex], '')
  else
    StyleOverride := TyOverrideWith(StyleOverride, TyTabWidthTokens[AIndex],
      IntToStr(AValue) + 'px');
end;

procedure TTyCustomTabStrip.SetTabWordWrap(AValue: Boolean);
begin
  if FTabWordWrap = AValue then Exit;
  FTabWordWrap := AValue;
  HeaderLayoutChanged;   // the band may grow or shrink: the pages follow it
end;

function TTyCustomTabStrip.BandNeedsLayout: Boolean;
begin
  Result := BandIsVertical or HeaderMultiLine or FTabWordWrap;
end;

{ --- The empty part of a strip in a title bar (#433) ------------------------------------- }

function TTyCustomTabStrip.TitleBarHost: TControl;
var
  p: TWinControl;
  barTag: ITyTitleBarTag;
begin
  Result := nil;
  if not FBackgroundHitTestTransparent or (csDesigning in ComponentState) then Exit;
  p := Parent;
  while p <> nil do
  begin
    if Supports(p, ITyTitleBarTag, barTag) then Exit(p);
    p := p.Parent;
  end;
end;

function TTyCustomTabStrip.IsBackgroundAt(X, Y: Integer): Boolean;
begin
  Result := True;
  if not HitBandMinor(X, Y) then Exit;   // off the band: nothing of the strip's is there
  RebuildLayout(Font.PixelsPerInch);
  if FShowScrollAffordance and
     (HitRect(FScrollLeftRect, X, Y) or HitRect(FScrollRightRect, X, Y)) then Exit(False);
  if TabButtonAt(X, Y) <> tbkNone then Exit(False);
  if IndexOfTabAt(X, Y) >= 0 then Exit(False);
end;

function TTyCustomTabStrip.TitleBarHandlesContextAt(AHost: TControl; const APt: TPoint): Boolean;
begin
  Result := (AHost <> nil) and (AHost = TitleBarHost) and IsEnabled
    and (GetPopupMenu = nil) and IsBackgroundAt(APt.X, APt.Y);
end;

procedure TTyCustomTabStrip.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
var
  bar: TControl;
  screenPoint: TPoint;
begin
  inherited DoContextPopup(MousePos, Handled);
  if Handled or ((MousePos.X = -1) and (MousePos.Y = -1)) then Exit;
  bar := TitleBarHost;
  if not TitleBarHandlesContextAt(bar, MousePos) then Exit;
  { Some widgetsets deliver this message only to the control under the pointer.
    Route it through the title bar's LCL handler, including its custom popup menu. }
  screenPoint := ClientToScreen(MousePos);
  Handled := bar.Perform(LM_CONTEXTMENU, 0,
    LPARAM(MakeLong(Word(screenPoint.X), Word(screenPoint.Y)))) <> 0;
end;

function TTyCustomTabStrip.PointIn(AAncestor: TControl; X, Y: Integer): TPoint;
var
  c: TControl;
begin
  Result := Point(X, Y);
  if (AAncestor is TWinControl) and TWinControl(AAncestor).HandleAllocated
     and HandleAllocated then
    Exit(AAncestor.ScreenToClient(ClientToScreen(Result)));
  { no windows yet: walk up, the way the align engine placed each control in its parent }
  c := Self;
  while (c <> nil) and (c <> AAncestor) do
  begin
    Inc(Result.X, c.Left);
    Inc(Result.Y, c.Top);
    c := c.Parent;
  end;
end;

procedure TTyCustomTabStrip.Click;
begin
  if FBarGesture then Exit;   // the click was the title bar's
  inherited Click;
end;

procedure TTyCustomTabStrip.DblClick;
var
  bar: TControl;
begin
  if FBarGesture then
  begin
    bar := TitleBarHost;
    if bar <> nil then
    begin
      {$IFDEF LCLWin32}
      { The capture is the strip's, not the bar's: release it here, as the bar releases its own
        before a native maximize. }
      if GetCaptureControl = Self then SetCaptureControl(nil);
      {$ENDIF}
      TTyHandOffAccess(bar).DblClick;
    end;
    Exit;
  end;
  inherited DblClick;
end;

{ --- The strip-end buttons (#431) ------------------------------------------------------ }

procedure TTyCustomTabStrip.SetShowAddTabButton(AValue: Boolean);
begin
  if FShowAddTabButton = AValue then Exit;
  FShowAddTabButton := AValue;
  FHoverButton := tbkNone;
  FPressedButton := tbkNone;
  TabsChanged;   // the run is shorter: the tabs fold or overflow sooner
  Invalidate;
end;

procedure TTyCustomTabStrip.SetShowTabsMenuButton(AValue: Boolean);
begin
  if FShowTabsMenuButton = AValue then Exit;
  FShowTabsMenuButton := AValue;
  FHoverButton := tbkNone;
  FPressedButton := tbkNone;
  TabsChanged;
  Invalidate;
end;

function TTyCustomTabStrip.TrailButtonsPx(APPI: Integer): Integer;
var
  n: Integer;
begin
  Result := 0;
  if TabHPx(APPI) <= 0 then Exit;   // no band, no buttons on it
  n := Ord(FShowAddTabButton) + Ord(FShowTabsMenuButton);
  if n = 0 then Exit;
  Result := n * Max(1, MulDiv(Max(0, StyleMetric('--tab-button-width', TyTabButtonWidth)),
    APPI, 96));
end;

function TTyCustomTabStrip.TabRunPx(APPI: Integer): Integer;
begin
  Result := MainVisiblePx - TrailButtonsPx(APPI);
end;

function TTyCustomTabStrip.CutTrail(const ABand: TRect; AReserve: Integer): TRect;
begin
  Result := ABand;
  if AReserve <= 0 then Exit;
  if BandIsVertical then
    Dec(Result.Bottom, AReserve)
  else if HeaderRightToLeft then
    Inc(Result.Left, AReserve)
  else
    Dec(Result.Right, AReserve);
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

function TTyCustomTabStrip.TabButtonRect(AKind: TTyTabButtonKind): TRect;
begin
  RebuildLayout(Font.PixelsPerInch);
  case AKind of
    tbkAdd:  Result := FAddBtnRect;
    tbkMenu: Result := FMenuBtnRect;
  else
    Result := Rect(0, 0, 0, 0);
  end;
end;

function TTyCustomTabStrip.TabButtonAt(X, Y: Integer): TTyTabButtonKind;
begin
  Result := tbkNone;
  if not (FShowAddTabButton or FShowTabsMenuButton) then Exit;
  RebuildLayout(Font.PixelsPerInch);
  if HitRect(FAddBtnRect, X, Y) then Exit(tbkAdd);
  if HitRect(FMenuBtnRect, X, Y) then Exit(tbkMenu);
end;

function TTyCustomTabStrip.AddTabData: Integer;
begin
  Result := -1;   // the base owns no tab data, so it cannot add a tab
end;

function TTyCustomTabStrip.NewTab: Integer;
begin
  Result := AddTabData;
  if (Result < 0) or (Result >= GetTabCount) then Exit(-1);
  if Assigned(FOnInitTab) then FOnInitTab(Self, Result);
  { The handler may have done anything to the tabs; select the new one only if it is still
    there. SetTabIndex scrolls it into view and fires OnChanging / OnChange. }
  if (Result >= 0) and (Result < GetTabCount) then
    TabIndex := Result
  else
    Result := -1;
end;

procedure TTyCustomTabStrip.PopulateTabsMenu(AItems: TMenuItem);
var
  i: Integer;
  it: TMenuItem;
begin
  for i := 0 to GetTabCount - 1 do
  begin
    if not GetTabVisibleAt(i) then Continue;   // a tab that is not on the band cannot be picked
    it := TMenuItem.Create(AItems.Owner);
    it.Caption := GetTabCaption(i);
    it.Tag := i;
    it.RadioItem := True;
    it.Checked := i = FTabIndex;
    it.ImageIndex := TabImageIndex(i);
    it.OnClick := @TabsMenuItemClick;
    AItems.Add(it);
  end;
end;

procedure TTyCustomTabStrip.TabsMenuItemClick(Sender: TObject);
var
  idx: Integer;
begin
  if not (Sender is TMenuItem) then Exit;
  idx := TMenuItem(Sender).Tag;
  if (idx >= 0) and (idx < GetTabCount) then
    TabIndex := idx;
end;

function TTyCustomTabStrip.TabsMenu: TPopupMenu;
begin
  if FTabsMenu = nil then
  begin
    FTabsMenu := TTyImagesMenu.Create(nil);
    FTabsMenu.OnClose := @TabsMenuClosed;
  end;
  { Themed like the strip it drops from, with the strip's icons. }
  TTyImagesMenu(FTabsMenu).Controller := ActiveController;
  TTyImagesMenu(FTabsMenu).Images := FImages;
  FTabsMenu.Items.Clear;
  PopulateTabsMenu(FTabsMenu.Items);
  Result := FTabsMenu;
end;

procedure TTyCustomTabStrip.PopupTabsMenu(AMenu: TPopupMenu; const AScreenPt: TPoint);
begin
  if AMenu = nil then Exit;
  AMenu.PopupComponent := Self;   // TTyPopupMenu mirrors with the control it drops from
  AMenu.PopUp(AScreenPt.X, AScreenPt.Y);
end;

procedure TTyCustomTabStrip.TabsMenuClosed(Sender: TObject);
begin
  FTabsMenuClosedAt := GetTickCount64;
end;

function TTyCustomTabStrip.TabsMenuJustShown: Boolean;
const
  ReopenGuardMs = 200;  // same guard as the title bar's window menu
begin
  Result := (FTabsMenu <> nil) and ((ActivePopupMenu = FTabsMenu)
    or ((FTabsMenuClosedAt <> 0) and
        (GetTickCount64 - FTabsMenuClosedAt < ReopenGuardMs)));
end;

function TTyCustomTabStrip.ShowTabsMenu: Boolean;
var
  m: TPopupMenu;
  r: TRect;
  pt: TPoint;
begin
  Result := False;
  if (csDesigning in ComponentState) or
    ((FTabsMenu <> nil) and (ActivePopupMenu = FTabsMenu)) then Exit;
  m := TabsMenu;
  if m.Items.Count = 0 then Exit;
  RebuildLayout(Font.PixelsPerInch);
  r := FMenuBtnRect;
  if r.Right <= r.Left then
    r := CutTrail(BandRect, 0);   // no button: hang it off the band
  { under the button, from its reading-start edge }
  if HeaderRightToLeft then
    pt := Point(r.Right, r.Bottom)
  else
    pt := Point(r.Left, r.Bottom);
  if HandleAllocated then pt := ClientToScreen(pt);
  PopupTabsMenu(m, pt);
  Result := True;
end;

{ The two buttons, each a chip in the TyTabButton look of its state (at rest, under the
  pointer, pressed) with its mark in the rule's ink. The marks are the painter's own -- a plus
  drawn from two bars, and the drop chevron every drop field draws -- behind the icon-font
  seams --glyph-tab-add and --glyph-tab-menu. }
procedure TTyCustomTabStrip.PaintTabButtons(P: TTyPainter);
var
  k: TTyTabButtonKind;
  R, Chip: TRect;
  S: TTyStyleSet;
  States: TTyStateSet;
  side, arm, t, cx, cy: Integer;
begin
  for k := tbkAdd to tbkMenu do
  begin
    if k = tbkAdd then R := FAddBtnRect else R := FMenuBtnRect;
    if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Continue;
    if not IsEnabled then
      States := [tysDisabled]
    else if (FPressedButton = k) and (FHoverButton = k) then
      States := [tysActive]
    else if FHoverButton = k then
      States := [tysHover]
    else
      States := [tysNormal];
    S := ActiveController.Model.ResolveStyle('TyTabButton', '', States);
    side := MulDiv(Max(0, StyleMetric('--tab-button-size', TyTabButtonSize)), P.PPI, 96);
    side := Min(side, Min(R.Right - R.Left, R.Bottom - R.Top));
    if side < 1 then Continue;
    Chip.Left := R.Left + (R.Right - R.Left - side) div 2;
    Chip.Top := R.Top + (R.Bottom - R.Top - side) div 2;
    Chip.Right := Chip.Left + side;
    Chip.Bottom := Chip.Top + side;
    TyFillSubElement(P, Chip, S, TyEffectiveCorners(S));
    if k = tbkAdd then
    begin
      if not TyTryDrawGlyphOverride(P, ActiveController, Chip, '--glyph-tab-add', S.TextColor) then
      begin
        { a plus of whole pixels, the close glyph's share of the chip, one stroke wide }
        arm := side - 2 * MulDiv(side, 3, 11);
        if arm < 3 then arm := side;
        t := Max(1, MulDiv(1, P.PPI, 96));
        cx := Chip.Left + (side - t) div 2;
        cy := Chip.Top + (side - t) div 2;
        P.BeginPath;
        P.RectPath(Chip.Left + (side - arm) div 2, cy, Chip.Left + (side - arm) div 2 + arm, cy + t);
        P.RectPath(cx, Chip.Top + (side - arm) div 2, cx + t, Chip.Top + (side - arm) div 2 + arm);
        P.FillPath(S.TextColor);
      end;
    end
    else
      if not TyTryDrawGlyphOverride(P, ActiveController, Chip, '--glyph-tab-menu', S.TextColor) then
        TyDrawDropChevron(P, ActiveController, Chip, S.TextColor);
  end;
end;

procedure TTyCustomTabStrip.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;   // the pages, laid out in the band's new inset
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
end;

procedure TTyCustomTabStrip.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    { Off the list's links before the field goes: opRemove also comes from RemoveComponent, the
      list then lives on, and the destructor, finding nil, would leave a link that calls into a
      freed strip. A list being destroyed still has its link table here (TCustomImageList.Destroy
      clears it after inherited Destroy). }
    FImages.UnRegisterChanges(FImagesLink);
    FImages := nil;
  end;
end;

{ Device-px edge of a tab icon at APPI. 0 -- meaning "no icon slot at all", which is what
  the layout keys on -- when there is no list to draw from, so a strip without Images
  measures and paints exactly as it did before icons existed. }
function TTyCustomTabStrip.IconPx(APPI: Integer): Integer;
var
  Logical: Integer;
begin
  if FImages = nil then Exit(0);
  if FImagesWidth > 0 then
    Logical := FImagesWidth
  else
    Logical := ActiveController.Metric('--tab-icon-size', TyTabIconSize);
  if Logical <= 0 then Exit(0);
  Result := MulDiv(Logical, APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomTabStrip.HitRect(const R: TRect; AX, AY: Integer): Boolean;
begin
  Result := (AX >= R.Left) and (AX < R.Right) and (AY >= R.Top) and (AY < R.Bottom);
end;

function TTyCustomTabStrip.MainOf(AX, AY: Integer): Integer;
begin
  if BandIsVertical then Result := AY else Result := AX;
end;

{ Is the point on the band, measured across the band's MINOR axis ONLY?

  Only the minor one, and that is not laziness: an overflowing run reaches PAST the control
  along the major axis (the paint clips it, the layout does not), so gating on the major
  axis too would make every hit test disagree with what is drawn -- and the strip's own
  overflow tests press at shifted midpoints that lie beyond Width. At tpTop the band is
  Rect(0, 0, Width, TabH) and this is the `Y < TabH` each caller used to spell for itself. }
function TTyCustomTabStrip.HitBandMinor(AX, AY: Integer): Boolean;
var
  Band: TRect;
begin
  if TabHPx(Font.PixelsPerInch) <= 0 then Exit(False);   // TabHeight = 0: no band to hit
  Band := BandRect;
  if BandIsVertical then
    Result := (AX >= Band.Left) and (AX < Band.Right)
  else
    Result := (AY >= Band.Top) and (AY < Band.Bottom);
end;

{ --- Where the band is. See the declarations. ------------------------------------- }

function TTyCustomTabStrip.BandIsVertical: Boolean;
begin
  Result := HeaderTabPosition in [tpLeft, tpRight];
end;

{ Thickness across the band's MINOR axis. A single-row top/bottom band is one tab-height
  thick and costs nothing to answer. Everything else -- a left/right band, whose thickness is
  its widest caption box, and ANY folded band, whose thickness is RowCount rows -- is a
  number only RebuildLayout knows, so the measuring pass runs for exactly the shapes that
  need it and a default strip pays what it always paid.

  MultiLine had to join BandIsVertical in that test. It is the one line of the band-geometry
  chain that folding does change: InsetForBand, BandBoxPx and BandRect all already speak in
  terms of this answer, which is the whole reason the row count is folded into the THICKNESS
  and not carried separately. #430: so did wrapped captions, which make a row as tall as the
  tab with the most lines. }
function TTyCustomTabStrip.BandThicknessPx: Integer;
begin
  if TabHPx(Font.PixelsPerInch) <= 0 then Exit(0);   // TabHeight = 0 still means NO band
  if not BandNeedsLayout then Exit(TabHPx(Font.PixelsPerInch));
  RebuildLayout(Font.PixelsPerInch);
  Result := FBandThickness;
end;

{ The band's physical rect, mirror applied -- so on a right-to-left strip a tpLeft band
  really is drawn at the right edge, and everything derived from this rect (the arrow ends,
  the backdrop fill, the paint clip) follows without a branch of its own. }
function TTyCustomTabStrip.BandRect: TRect;
begin
  Result := BandBoxPx(Width, Height, BandThicknessPx);
  if HeaderRightToLeft then
    Result := BidiFlipRect(Result, Rect(0, 0, Width, 0), True);
end;

{ The band's physical rect BEFORE the mirror, for an AW x AH box. Split out from BandRect
  because ToScreenRect needs the unmirrored origin: it embeds first and reflects last, and
  reflecting a rect that was already placed at the mirrored edge would mirror it twice. }
function TTyCustomTabStrip.BandBoxPx(AW, AH, AThickness: Integer): TRect;
begin
  case HeaderTabPosition of
    tpBottom: Result := Rect(0, AH - AThickness, AW, AH);
    tpLeft:   Result := Rect(0, 0, AThickness, AH);
    tpRight:  Result := Rect(AW - AThickness, 0, AW, AH);
  else
    { tpTop -- origin (0,0), which is what makes ToScreenRect's embed step the identity
      and the whole transform byte-identical to the pre-TabPosition one. }
    Result := Rect(0, 0, AW, AThickness);
  end;
end;

{ The control extent along the band's MAIN axis: what the strip has to fit into before it
  overflows, and what the scroll arithmetic measures against. }
function TTyCustomTabStrip.MainVisiblePx: Integer;
begin
  if BandIsVertical then Result := Height else Result := Width;
end;

{ Single-pass cached layout, and the ONLY layout builder in this unit. Builds
  FHeaderRects/FCloseRects/FIconRects for all tabs in CONTENT space (device px, origin 0,
  reading order, x carries the MAIN axis and y the CROSS axis -- see ToScreenRect).

  Every TabPosition goes through this one builder because they share the whole of the
  problem: the CAPTION BOX of a tab -- padding + optional icon slot + caption + optional
  close slot, floored at --tab-min-width -- is measured identically whichever edge the band
  is on. The four positions differ only in which of the two measured numbers becomes the
  tab's extent along the run:

    top/bottom  main extent = the caption box; band thickness = one tab height
    left/right  main extent = one tab height;  band thickness = the WIDEST caption box

  because we do not rotate captions (see the TabPosition declaration), so a side band is a
  stack of uniform-height rows whose common width has to hold the longest label. That is
  one `if` inside one loop, which is the whole cost of being axis-generic; a second builder
  would have had to duplicate the measuring, the min-width floor, the close-slot reserve,
  the overflow test and the scroll clamp to buy nothing. }
procedure TTyCustomTabStrip.RebuildLayout(APPI: Integer);
var
  TabH, Pad, MinW, CloseSize, Gap, CloseSlot, Margin: Integer;
  IconSize, IconGap, IconSlot: Integer;
  TabStyle: TTyStyleSet;
  I, J, K, X, TW, MainExt, RowThick, Cy, Lead: Integer;
  Row, CrossLo, CrossHi, RowLen, Extra, Share, Rem, N: Integer;
  MainVisible, WrapLimit, StripLen, AffordanceW, ArrowW, MaxScroll: Integer;
  Vert, Multi: Boolean;
  Boxes: array of Integer;   // pass 1: each tab's measured caption box
  Mains: array of Integer;   // pass 2: each tab's FINAL main-axis extent (post-justification)
  Rows:  array of Integer;   // pass 2: which row each tab folded into
  Slots: array of Boolean;   // pass 1: does the tab have a slot (close glyph, dot or pin)
  Tall:  array of Integer;   // pass 1: how tall the tab's wrapped caption makes it (#430)
  St: TTyTabState;
  PreviewStyle: TTyStyleSet;
  HavePreviewStyle: Boolean;
  Band: TRect;
  dispCap: string;
  mpm: Integer;
  FixedW, MaxW, Natural, Room, LineHLog, BlockW, BlockH, LineH: Integer;
  CapStyle: TTyStyleSet;
begin
  SetLength(FHeaderRects, GetTabCount);
  SetLength(FCloseRects, GetTabCount);
  SetLength(FIconRects, GetTabCount);
  SetLength(FCapLines, GetTabCount);
  SetLength(FCapSqueezed, GetTabCount);

  Vert      := BandIsVertical;
  Multi     := HeaderMultiLine;
  TabH      := TabHPx(APPI);
  Pad       := MulDiv(ActiveController.Metric('--tab-padding', TyTabPad), APPI, 96);
  { #430: the three width tokens, read through this strip's own StyleOverride -- which is
    where TabWidth / TabMinWidth / TabMaxWidth write them -- and then the theme. 0 is "none"
    for the fixed width and the cap; a negative is no length. }
  MinW      := MulDiv(Max(0, StyleMetric('--tab-min-width', TyTabMinWidth)), APPI, 96);
  FixedW    := MulDiv(Max(0, StyleMetric('--tab-width', TyTabFixedWidth)), APPI, 96);
  MaxW      := MulDiv(Max(0, StyleMetric('--tab-max-width', TyTabMaxWidth)), APPI, 96);
  LineHLog  := 0;
  if FTabWordWrap then LineHLog := TyLineHeight(ActiveController);
  CloseSize := MulDiv(StyleMetric('--tab-close-size', TyTabCloseSize), APPI, 96);   // #223
  Gap       := MulDiv(ActiveController.Metric('--tab-gap', TyTabGap),  APPI, 96);
  Margin    := MulDiv(ActiveController.Metric('--tab-margin', TyTabMargin),  APPI, 96);
  CloseSlot := CloseSize + Gap;
  IconSize  := IconPx(APPI);                    // 0 when there is no image list
  if IconSize > 0 then
    IconGap := MulDiv(ActiveController.Metric('--tab-icon-gap', TyTabIconGap), APPI, 96)
  else
    IconGap := 0;
  IconSlot  := IconSize + IconGap;              // 0 without a list -> pre-icon arithmetic

  TabStyle := TabTextStyle(False, 0, [tysNormal], True);   // the strip's font (#113)
  HavePreviewStyle := False;

  { Pass 1 -- measure each tab's CAPTION BOX. This is the number the old single-position
    builder called TW and used directly as the header width; it still is, and on a
    top/bottom band nothing below changes it. }
  SetLength(Boxes, GetTabCount);
  SetLength(Slots, GetTabCount);
  SetLength(Tall, GetTabCount);
  RowThick := TabH;
  for I := 0 to GetTabCount - 1 do
  begin
    FCapLines[I] := '';
    FCapSqueezed[I] := False;
    Tall[I] := TabH;
    { A hidden tab measures zero: it takes no room, widens no side band, and every
      later pass sees the 0 instead of asking again. }
    if not GetTabVisibleAt(I) then
    begin
      Boxes[I] := 0;
      Slots[I] := False;
      Continue;
    end;
    { The tab's state is asked for once per layout and used here only: the slot a close
      glyph, a modified dot or a pin needs is the same slot, at the same place, so a strip
      without close buttons grows one for the tabs that have something to show in it. }
    St := TabState(I);
    Slots[I] := GetTabClosableAt(I) or St.Modified or St.Pinned;
    TyParseMnemonic(GetTabCaption(I), dispCap, mpm);
    if St.Preview then
    begin
      { A preview tab is measured in the font it is drawn in. Resolved once per layout, and
        only when there is a preview tab to measure. }
      if not HavePreviewStyle then
      begin
        PreviewStyle := TabTextStyle(True, PreviewFontFlags, [tysNormal], True);
        HavePreviewStyle := True;
      end;
      CapStyle := PreviewStyle;
    end
    else
      CapStyle := TabStyle;
    TW := TabCaptionWidth(dispCap, CapStyle, APPI) + 2 * Pad;
    if (IconSize > 0) and (TabImageIndex(I) >= 0) then Inc(TW, IconSlot);
    if Slots[I] then Inc(TW, CloseSlot);
    Natural := TW;
    { #430. A width that was asked for -- the tab's own, else the strip's TabWidth -- is the
      width, floor and cap aside. Otherwise the caption's own width, capped at TabMaxWidth and
      then floored at TabMinWidth (a slot adds to the floor, as it always did), so a floor
      above the cap wins, as min-width does over max-width in CSS. }
    if St.Width > 0 then
      TW := MulDiv(St.Width, APPI, 96)
    else if FixedW > 0 then
      TW := FixedW
    else
    begin
      if (MaxW > 0) and (TW > MaxW) then TW := MaxW;
      if Slots[I] then
      begin
        if TW < (MinW + CloseSlot) then TW := MinW + CloseSlot;
      end
      else
        if TW < MinW then TW := MinW;
    end;
    if TW < 1 then TW := 1;
    FCapSqueezed[I] := TW < Natural;
    { #430. Wrapping: a squeezed caption, or one with line breaks of its own, is broken into
      lines at the room the tab leaves it, and the tab is as tall as those lines need -- one
      tab height for the first line, one line box more for each further one, so a one-line
      caption keeps exactly the height it had. No band (TabHeight = 0), nothing to grow. }
    if FTabWordWrap and (TabH > 0) and (dispCap <> '') and
       (FCapSqueezed[I] or (Pos(#10, dispCap) > 0) or (Pos(#13, dispCap) > 0)) then
    begin
      Room := TW - 2 * Pad;
      if (IconSize > 0) and (TabImageIndex(I) >= 0) then Dec(Room, IconSlot);
      if Slots[I] then Dec(Room, CloseSlot);
      if Room < 1 then Room := 1;
      FCapLines[I] := TyWrapTextToWidth(dispCap, CapStyle.FontName, ResolveFontSize(CapStyle),
        CapStyle.FontWeight, APPI, Room);
      TyMeasureTextBlock(FCapLines[I], CapStyle.FontName, ResolveFontSize(CapStyle),
        CapStyle.FontWeight, APPI, 0, LineHLog, BlockW, BlockH);
      TyMeasureTextBlock('Ag', CapStyle.FontName, ResolveFontSize(CapStyle),
        CapStyle.FontWeight, APPI, 0, LineHLog, BlockW, LineH);
      if BlockH > LineH then
        Tall[I] := TabH + BlockH - LineH
      else
        FCapLines[I] := '';   // it fit on one line after all: drawn as it always was
    end;
    Boxes[I] := TW;
    { A side band is only as wide as it has to be, and never narrower than one row. }
    if Vert and (TW > RowThick) then RowThick := TW;
    { A top or bottom band's rows are as tall as its tallest tab. }
    if (not Vert) and (Tall[I] > RowThick) then RowThick := Tall[I];
  end;

  { Pass 2a -- FOLD. RowThick is ONE row's extent across the cross axis, and it comes from
    the same two places it always did (TabHPx off --control-height on a top/bottom band, the
    widest measured caption box on a side one); nothing here introduces a metric of its own.

    The wrap limit is the main extent MINUS the subclass's leading inset, because the run is
    drawn shifted by that inset (HeaderShiftPx) and a row measured against the full extent
    would fold one tab too late and hang it off the end.

    `(X > 0)` is not optional, and not for the reason it looks like. This is a FOR loop over
    a fixed tab count, so omitting it cannot spin -- what it does is fold a tab that is wider
    than the whole band at the START of its row, pushing it onto the next one and leaving the
    row it came from EMPTY. An over-wide tab has to be allowed to overhang a row of its own;
    there is nowhere narrower to put it. }
  { #431: the strip-end buttons take their stretch off the run first -- the tabs fold, or
    overflow, before them. 0 without buttons, which is the run as it always was. }
  FTrailReservePx := TrailButtonsPx(APPI);
  MainVisible := MainVisiblePx - FTrailReservePx;
  WrapLimit   := MainVisible - HeaderLeftInset;
  if WrapLimit < 1 then WrapLimit := 1;

  SetLength(Rows,  GetTabCount);
  SetLength(Mains, GetTabCount);
  Row := 0;
  X   := 0;
  for I := 0 to GetTabCount - 1 do
  begin
    { A hidden tab's extent is 0 on BOTH axes (the Vert branch would hand it TabH). On a side
      band each tab is as tall as its own wrapped caption needs (#430) -- one TabH unwrapped. }
    if not GetTabVisibleAt(I) then MainExt := 0
    else if Vert then MainExt := Tall[I]
    else MainExt := Boxes[I];
    if Multi and (X > 0) and (X + MainExt > WrapLimit) then
    begin
      Inc(Row);
      X := 0;
    end;
    Rows[I]  := Row;
    Mains[I] := MainExt;
    Inc(X, MainExt);
  end;

  if GetTabCount = 0 then
  begin
    { No tabs folded into no rows -- but the BAND is still there, exactly as it was before
      folding existed (an empty strip has always shown one row of backdrop). Deriving the
      thickness from FRowCount here would delete it. }
    FRowCount      := 0;
    FBandThickness := RowThick;
  end
  else
  begin
    FRowCount      := Row + 1;
    FBandThickness := FRowCount * RowThick;
  end;

  { Pass 2b -- JUSTIFY. Not folded into 2a: how many tabs share a row is only known once the
    fold is finished, so the stretch has to be a separate sweep over completed rows. It
    re-measures nothing; it only widens numbers pass 1 already produced.

    The remainder is handed out one pixel at a time rather than dropped. `Extra div N` alone
    leaves the row up to N-1 px short of the band edge, which on a skin with a visible tab
    border is a ragged notch at the end of every row -- the exact thing RaggedRight = False
    exists to remove. }
  if Multi and (not FRaggedRight) then
  begin
    I := 0;
    while I < GetTabCount do
    begin
      J      := I;
      RowLen := 0;
      N      := 0;                 // the slack is shared among the row's VISIBLE tabs only
      while (J < GetTabCount) and (Rows[J] = Rows[I]) do
      begin
        Inc(RowLen, Mains[J]);
        if GetTabVisibleAt(J) then Inc(N);
        Inc(J);
      end;
      Extra := WrapLimit - RowLen;
      if (Extra > 0) and (N > 0) then  // over-wide lone tabs OVERHANG; an all-hidden row has nobody to widen
      begin
        Share := Extra div N;
        Rem   := Extra mod N;
        K := I;
        while K < J do
        begin
          if GetTabVisibleAt(K) then
          begin
            Inc(Mains[K], Share);
            if Rem > 0 then begin Inc(Mains[K]); Dec(Rem); end;
          end;
          Inc(K);
        end;
      end;
      I := J;
    end;
  end;

  { Pass 2c -- PLACE. The close slot sits at the trailing edge of the caption box and the
    icon at its leading edge; the caption box runs along the MAIN axis on a top/bottom band
    and along the CROSS axis on a left/right one, because the text itself is upright in all
    four. Every cross coordinate is measured from CrossLo -- the row's own leading edge --
    rather than from the band's, which is what carries the close glyph and the icon down onto
    row 1 with their tab instead of stranding them all on row 0. At RowCount = 1 CrossLo is 0
    and CrossHi is the band thickness, so this is byte-identical to the unfolded arithmetic. }
  X   := 0;
  Row := -1;
  for I := 0 to GetTabCount - 1 do
  begin
    if Rows[I] <> Row then
    begin
      Row := Rows[I];
      X   := 0;
    end;
    MainExt := Mains[I];
    CrossLo := Row * RowThick;
    CrossHi := CrossLo + RowThick;
    FHeaderRects[I] := Rect(X, CrossLo, X + MainExt, CrossHi);

    if Slots[I] then
    begin
      if Vert then
      begin
        { Centred down the row, measured against the tab's OWN extent so a justified row
          (whose rows are taller than TabH) keeps the glyph in the middle of its tab. }
        Cy := X + (MainExt - CloseSize) div 2;
        FCloseRects[I] := Rect(Cy, CrossHi - Margin - CloseSize,
                               Cy + CloseSize, CrossHi - Margin);
      end
      else
      begin
        Cy := CrossLo + (RowThick - CloseSize) div 2;
        FCloseRects[I] := Rect(X + MainExt - Margin - CloseSize, Cy,
                               X + MainExt - Margin, Cy + CloseSize);
      end;
    end
    else
      FCloseRects[I] := Rect(0, 0, 0, 0);

    if (IconSize > 0) and (TabImageIndex(I) >= 0) and GetTabVisibleAt(I) then
    begin
      if Vert then
      begin
        Lead := X + (MainExt - IconSize) div 2;     // centred down the row
        FIconRects[I] := Rect(Lead, CrossLo + Pad, Lead + IconSize, CrossLo + Pad + IconSize);
      end
      else
      begin
        Cy := CrossLo + (RowThick - IconSize) div 2;
        FIconRects[I] := Rect(X + Pad, Cy, X + Pad + IconSize, Cy + IconSize);
      end;
    end
    else
      FIconRects[I] := Rect(0, 0, 0, 0);

    Inc(X, MainExt);
  end;

  { The run's main extent is the LONGEST row -- which is the last header's Right while there
    is only one row, and is not once there are several (X now holds the last row's length,
    which on a folded strip is usually the shortest). Decide whether that overflows the
    control along the MAIN axis and, if so, reserve an arrow affordance band (two Scale(16)
    arrows) at the run's two ends.

    MULTILINE FORCES THE AFFORDANCE OFF, and that is the feature's one hard interlock rather
    than a tidy-up: folding exists precisely so that nothing is off-screen, so arrows would
    reserve 16px at each end of every row to reach content already in view -- and the first
    tab of every row would be drawn under one of them. FHeaderScroll follows automatically:
    with no affordance MaxScroll is 0 and the clamp at the bottom of this function pins it. }
  StripLen := 0;
  for I := 0 to GetTabCount - 1 do
    if FHeaderRects[I].Right > StripLen then StripLen := FHeaderRects[I].Right;

  AffordanceW  := MulDiv(ActiveController.Metric('--tab-arrow-band', TyTabArrowBand), APPI, 96) * 2;
  FShowScrollAffordance := (not Multi) and (StripLen > MainVisible);
  if FShowScrollAffordance then
  begin
    ArrowW := MulDiv(ActiveController.Metric('--tab-arrow-band', TyTabArrowBand), APPI, 96);
    FArrowBandPx     := ArrowW;
    { The two arrows change ENDS when the strip reads right-to-left, and their names do not:
      FScrollLeftRect is the BACK arrow (a click on it decreases the scroll) and belongs at
      the reading START, which is the right edge there. Renaming the fields would be a
      breaking change for no behavioural gain, so the plan rules it out (§6.3.6) and the
      documentation carries the warning instead -- which is also why every test for this
      asserts the SCROLL DIRECTION a click produces and not the field name.

      Cut from BandRect rather than from Rect(0,0,Width,TabH), so the two arrows land on
      whichever edge the band is on and mirror with it; and written as explicit branches
      rather than a BidiFlipRect over the pair, because these two rects are the only
      geometry in the unit that is NOT in content space -- they are already physical, so
      putting them through the content transform would mirror them twice.

      A VERTICAL band's reading start is the TOP, mirrored or not: reflecting the screen's
      x axis cannot reorder a run that goes down the page (the plan's logical-vs-visual
      rule, §6.3.3), so only the horizontal case has ends to trade.

      Built from the LOCAL FBandThickness rather than from BandRect, which is the same rect:
      BandRect asks BandThicknessPx, and on a vertical (or folded) band BandThicknessPx asks
      RebuildLayout -- i.e. this function. FBandThickness is that answer, set just above.
      Only reached with Multi = False, so the band is one row here either way.
      #431: the arrows bound the run, so they stop where the strip-end buttons start. }
    Band := BandBoxPx(Width, Height, FBandThickness);
    if HeaderRightToLeft then
      Band := BidiFlipRect(Band, Rect(0, 0, Width, 0), True);
    Band := CutTrail(Band, FTrailReservePx);
    if Vert then
    begin
      FScrollLeftRect  := Rect(Band.Left, Band.Top, Band.Right, Band.Top + ArrowW);
      FScrollRightRect := Rect(Band.Left, Band.Bottom - ArrowW, Band.Right, Band.Bottom);
    end
    else if HeaderRightToLeft then
    begin
      FScrollLeftRect  := Rect(Band.Right - ArrowW, Band.Top, Band.Right, Band.Bottom);
      FScrollRightRect := Rect(Band.Left, Band.Top, Band.Left + ArrowW, Band.Bottom);
    end
    else
    begin
      FScrollLeftRect  := Rect(Band.Left, Band.Top, Band.Left + ArrowW, Band.Bottom);
      FScrollRightRect := Rect(Band.Right - ArrowW, Band.Top, Band.Right, Band.Bottom);
    end;
  end
  else
  begin
    FArrowBandPx     := 0;
    FScrollLeftRect  := Rect(0, 0, 0, 0);
    FScrollRightRect := Rect(0, 0, 0, 0);
    AffordanceW := 0; // no band reserved when content fits
  end;

  { Clamp the current scroll to the new maximum. Max scroll is the overshoot of the run past
    the visible extent minus the affordance band. Measured off StripLen and not off X: X now
    holds the LAST ROW's length, which is the same number only while there is one row -- and
    a folded strip never gets here anyway, because folding cleared the affordance above. }
  if FShowScrollAffordance then
    MaxScroll := StripLen - (MainVisible - AffordanceW)
  else
    MaxScroll := 0;
  if MaxScroll < 0 then MaxScroll := 0;
  if FHeaderScroll > MaxScroll then FHeaderScroll := MaxScroll;
  if FHeaderScroll < 0 then FHeaderScroll := 0;

  { #431. The strip-end buttons, in the stretch the run left them at the band's trailing end:
    the new-tab button nearer the tabs, the all-tabs button at the very end. Physical rects,
    like the arrows, spanning the band's thickness. }
  FAddBtnRect  := Rect(0, 0, 0, 0);
  FMenuBtnRect := Rect(0, 0, 0, 0);
  if FTrailReservePx > 0 then
  begin
    Band := BandBoxPx(Width, Height, FBandThickness);
    if HeaderRightToLeft then
      Band := BidiFlipRect(Band, Rect(0, 0, Width, 0), True);
    K := FTrailReservePx;
    if FShowAddTabButton and FShowTabsMenuButton then K := FTrailReservePx div 2;
    if Vert then
    begin
      if FShowTabsMenuButton then
        FMenuBtnRect := Rect(Band.Left, Band.Bottom - K, Band.Right, Band.Bottom);
      if FShowAddTabButton then
        FAddBtnRect := Rect(Band.Left, Band.Bottom - FTrailReservePx, Band.Right,
          Band.Bottom - FTrailReservePx + K);
    end
    else if HeaderRightToLeft then
    begin
      if FShowTabsMenuButton then
        FMenuBtnRect := Rect(Band.Left, Band.Top, Band.Left + K, Band.Bottom);
      if FShowAddTabButton then
        FAddBtnRect := Rect(Band.Left + FTrailReservePx - K, Band.Top,
          Band.Left + FTrailReservePx, Band.Bottom);
    end
    else
    begin
      if FShowTabsMenuButton then
        FMenuBtnRect := Rect(Band.Right - K, Band.Top, Band.Right, Band.Bottom);
      if FShowAddTabButton then
        FAddBtnRect := Rect(Band.Right - FTrailReservePx, Band.Top,
          Band.Right - FTrailReservePx + K, Band.Bottom);
    end;
  end;
end;

function TTyCustomTabStrip.TyTabHeaderRect(AIndex: Integer): TRect;
begin
  RebuildLayout(Font.PixelsPerInch);
  if (AIndex < 0) or (AIndex >= Length(FHeaderRects)) then
    Result := Rect(0, 0, 0, 0)
  else
    Result := FHeaderRects[AIndex];
end;

function TTyCustomTabStrip.TyTabCloseRect(AIndex: Integer): TRect;
begin
  if not FTabsClosable then
    Exit(Rect(0, 0, 0, 0));
  RebuildLayout(Font.PixelsPerInch);
  if (AIndex < 0) or (AIndex >= Length(FCloseRects)) then
    Result := Rect(0, 0, 0, 0)
  else
    Result := FCloseRects[AIndex];
end;

{ Unshifted main extent of the header strip: the LONGEST row (rebuilt at the control's
  current PPI). While the run is one row that is the last header's right edge, which is what
  this used to read directly; once the run folds, the last header is at the end of the last
  row -- normally the SHORTEST one -- and reading it would report a strip narrower than the
  one on screen. }
function TTyCustomTabStrip.TyHeaderStripWidth: Integer;
var
  I: Integer;
begin
  RebuildLayout(Font.PixelsPerInch);
  Result := 0;
  for I := 0 to High(FHeaderRects) do
    if FHeaderRects[I].Right > Result then Result := FHeaderRects[I].Right;
end;

{ Largest valid scroll: the overshoot of the run past the visible MAIN extent minus
  the reserved arrow band. 0 when the strip fits. Mirrors RebuildLayout's clamp. }
function TTyCustomTabStrip.TyMaxHeaderScroll: Integer;
var
  I, StripW, MainVisible, AffordanceW: Integer;
begin
  RebuildLayout(Font.PixelsPerInch);
  { A folded strip has no affordance (RebuildLayout clears it), so this is the ONE place
    MultiLine's "no scrolling" promise is observable from outside, and it answers 0. }
  if not FShowScrollAffordance then Exit(0);
  StripW := 0;
  for I := 0 to High(FHeaderRects) do
    if FHeaderRects[I].Right > StripW then StripW := FHeaderRects[I].Right;
  MainVisible  := TabRunPx(Font.PixelsPerInch);   // #431: less the strip-end buttons
  AffordanceW  := MulDiv(ActiveController.Metric('--tab-arrow-band', TyTabArrowBand), Font.PixelsPerInch, 96) * 2;
  Result := StripW - (MainVisible - AffordanceW);
  if Result < 0 then Result := 0;
end;

function TTyCustomTabStrip.TyTabScrollLeftRect: TRect;
begin
  RebuildLayout(Font.PixelsPerInch);
  Result := FScrollLeftRect;
end;

function TTyCustomTabStrip.TyTabScrollRightRect: TRect;
begin
  RebuildLayout(Font.PixelsPerInch);
  Result := FScrollRightRect;
end;

{ Header rect as drawn: the cached content rect put through the one transform. }
function TTyCustomTabStrip.HeaderRectShifted(AIndex: Integer): TRect;
begin
  RebuildLayout(Font.PixelsPerInch);
  if (AIndex < 0) or (AIndex >= Length(FHeaderRects)) then
    Exit(Rect(0, 0, 0, 0));
  Result := ToScreenRect(FHeaderRects[AIndex]);
end;

{ Content-space → screen TRANSLATION (the transform's first half; ToScreenRect adds the
  second). FArrowBandPx is one arrow's width when the overflow arrows show, 0 otherwise, so
  this is a plain scroll offset when the strip fits. Insetting by it keeps tab headers inside
  the band between the two arrows that the RenderTo clip reserves, so the first/last tab is
  never drawn under an arrow. Callers must have run RebuildLayout so FArrowBandPx and
  FHeaderScroll are current. }
function TTyCustomTabStrip.HeaderShiftPx: Integer;
begin
  // Reserve the subclass's leading inset (e.g. a ribbon File tab) plus the overflow
  // arrow band, minus the current scroll offset.
  Result := FArrowBandPx - FHeaderScroll + HeaderLeftInset;
end;

{ Slide along MAIN, embed at the band, then -- when the strip reads right-to-left --
  reflect the SCREEN x about the control's width. See the declaration for why that order.

  A REFLECTION of the finished layout, not a reversed accumulation loop: a reflection of a
  gapless tiling is gapless by construction, so the mirrored strip cannot grow a 1px seam of
  page body between two headers, and every derived rect (the close slot and the icon slot,
  which live INSIDE a header) lands in the right place without a second formula. LCL's
  BidiFlipRect (controls.pp:2966) is that five-line arithmetic, used here rather than
  rewritten so nobody has to check a `-1` twice.

  The reflection uses the control's own Width -- the same quantity RebuildLayout pins the
  arrow ends to -- so the band between the two arrows maps onto itself and the scroll
  arithmetic, which is all in content space, needs no mirror of its own. }
function TTyCustomTabStrip.ToScreenRect(const AContentRect: TRect): TRect;
var
  R, Band: TRect;
begin
  R := AContentRect;
  Types.OffsetRect(R, HeaderShiftPx, 0);
  Band := BandBoxPx(Width, Height, BandThicknessPx);
  if BandIsVertical then
    { main -> y, cross -> x }
    Result := Rect(Band.Left + R.Top,    Band.Top + R.Left,
                   Band.Left + R.Bottom, Band.Top + R.Right)
  else
    { main -> x, cross -> y. At tpTop the band origin is (0,0), so this is R unchanged. }
    Result := Rect(Band.Left + R.Left,  Band.Top + R.Top,
                   Band.Left + R.Right, Band.Top + R.Bottom);
  if HeaderRightToLeft then
    Result := BidiFlipRect(Result, Rect(0, 0, Width, 0), True);
end;

{ ToScreenRect run backwards as far as the shift -- un-reflect, then un-embed -- which is
  what makes this its EXACT inverse rather than a hand-written `Width - 1 - X` that could
  drift from it by one pixel. `MainOf(pt) in ToScreenRect(R)` and `ToReadingMain(pt) in
  shifted R` are then the same predicate for every point, which is the property
  TyDropIndexAtPoint relies on to keep a single forward comparison.

  The reflection is undone on a 1px-wide rect for the same reason it is applied on one. }
function TTyCustomTabStrip.ToReadingMain(const APt: TPoint): Integer;
var
  MX: Integer;
  Band: TRect;
begin
  MX := APt.X;
  if HeaderRightToLeft then
    MX := BidiFlipRect(Rect(MX, 0, MX + 1, 0), Rect(0, 0, Width, 0), True).Left;
  { The thickness is passed as 0 deliberately. BandBoxPx uses it only to place the band
    across its MINOR axis, and the two lines below read the MAJOR one -- so the answer is
    the same for every thickness, while asking for the real one would mean measuring the
    entire strip (on a side band BandThicknessPx rebuilds the layout) to learn a number
    this cannot use. Still routed through BandBoxPx rather than a hand-written 0, so that
    if the band ever grows a leading gap this inverse picks it up out of the same function
    ToScreenRect placed it with. }
  Band := BandBoxPx(Width, Height, 0);
  if BandIsVertical then
    Result := APt.Y - Band.Top     // main runs down the side; x carried the cross axis
  else
    Result := MX - Band.Left;      // at tpTop Band.Left is 0, so this is the un-reflected x
end;

{ The same inverse read off the OTHER axis, deliberately written next to ToReadingMain and
  built out of the same two undone steps in the same order, so that a change to one is in the
  reviewer's eye when the other is edited. Two inverses of one transform that live apart is
  how a fold ends up drawn on row 1 and answered on row 0.

  The one asymmetry is the thickness handed to BandBoxPx, and it is not an oversight in
  either direction. ToReadingMain reads the axis the band RUNS along, which BandBoxPx places
  at 0 for every thickness, so it passes 0 and skips measuring the strip. This reads the axis
  the band is THICK along, which is the only thing that argument moves, so it has to pay for
  the real number -- and on a folded or vertical band paying for it means a layout pass. }
function TTyCustomTabStrip.ToReadingCross(const APt: TPoint): Integer;
var
  CX: Integer;
  Band: TRect;
begin
  CX := APt.X;
  if HeaderRightToLeft then
    CX := BidiFlipRect(Rect(CX, 0, CX + 1, 0), Rect(0, 0, Width, 0), True).Left;
  Band := BandBoxPx(Width, Height, BandThicknessPx);
  if BandIsVertical then
    Result := CX - Band.Left     // cross runs across the side band; x carried it
  else
    Result := APt.Y - Band.Top;  // at tpTop Band.Top is 0, so this is the plain y
end;

function TTyCustomTabStrip.ToReadingX(AX: Integer): Integer;
begin
  Result := ToReadingMain(Point(AX, 0));
end;

{ Clamp the requested scroll into [0, TyMaxHeaderScroll] and repaint. }
procedure TTyCustomTabStrip.SetHeaderScroll(AValue: Integer);
var
  MaxScroll: Integer;
begin
  MaxScroll := TyMaxHeaderScroll;
  if AValue < 0 then AValue := 0;
  if AValue > MaxScroll then AValue := MaxScroll;
  if AValue = FHeaderScroll then Exit;
  FHeaderScroll := AValue;
  Invalidate;
end;

{ Adjust FHeaderScroll (clamped) so the header at AIndex is fully inside the
  visible band. Pure integer math on the unshifted rect vs the visible band:
  the band is [VisLeft, VisRight], where the arrow affordance (when shown) eats
  ArrowW off each side. Scroll right just enough if the tab's right edge is past
  the band; scroll left just enough if its left edge is before the band. }
procedure TTyCustomTabStrip.ScrollTabIntoView(AIndex: Integer);
var
  ArrowW, VisLeft, VisRight, L, R, Want: Integer;
begin
  RebuildLayout(Font.PixelsPerInch);
  if (AIndex < 0) or (AIndex >= Length(FHeaderRects)) then Exit;

  if FShowScrollAffordance then
  begin
    ArrowW   := MulDiv(ActiveController.Metric('--tab-arrow-band', TyTabArrowBand), Font.PixelsPerInch, 96);
    { Tabs render inset by ArrowW (HeaderShiftPx), so content-main 0 maps to the band's
      starting edge. Measure "into view" in content-minus-scroll space, where the visible
      run is [0, MainVisiblePx - 2*ArrowW] with BOTH arrow bands reserved. }
    VisLeft  := 0;
    VisRight := TabRunPx(Font.PixelsPerInch) - 2 * ArrowW;   // #431: less the buttons
  end
  else
  begin
    VisLeft  := 0;
    VisRight := TabRunPx(Font.PixelsPerInch);
  end;

  Want := FHeaderScroll;
  L := FHeaderRects[AIndex].Left;
  R := FHeaderRects[AIndex].Right;

  { If the tab's right edge falls past the visible right, scroll so it aligns. }
  if (R - Want) > VisRight then
    Want := R - VisRight;
  { If the tab's left edge falls before the visible left, scroll so it aligns. }
  if (L - Want) < VisLeft then
    Want := L - VisLeft;

  SetHeaderScroll(Want);
end;

{ --- LCL-named geometry / hit-test / scroll. See the declarations. --------------- }

function TTyCustomTabStrip.TabRect(AIndex: Integer): TRect;
begin
  { HeaderRectShifted, not FHeaderRects[]: the SHIFTED rect is the one on screen, and on
    screen is what LCL's TabRect means. }
  Result := HeaderRectShifted(AIndex);
end;

function TTyCustomTabStrip.DisplayRect: TRect;
begin
  Result := Rect(0, 0, Width, Height);
  InsetForBand(Result);           // the same inset AdjustClientRect applies
end;

{ A theme draws a tab as it sits on a TOP band: `border-radius: 6px 6px 0 0` rounds the two
  corners that stick out, and leaves square the two that join the body. On another edge the
  same tab has to turn with the band, or the rounding stays on top -- the inner edge of a
  bottom tab, the side edge of a left one. So the corners are carried over the way the tab
  itself is: flipped top-to-bottom for a bottom band, transposed for a left one (the outer
  edge becomes the left edge, and the first corner along the run stays the first), and for a
  right one the outer edge goes right. A mirrored horizontal run swaps left and right on top
  of that; a side band is already on its mirrored edge (EffectiveBandSide), and its run
  still goes down the page. }
function TyTabCornersOnBand(const C: TTyCorners; ASide: TTabPosition;
  AMirror: Boolean): TTyCorners;
var
  t: Integer;
begin
  case ASide of
    tpBottom:
      begin Result.TL := C.BL; Result.TR := C.BR; Result.BR := C.TR; Result.BL := C.TL; end;
    tpLeft:
      begin Result.TL := C.TL; Result.TR := C.BL; Result.BR := C.BR; Result.BL := C.TR; end;
    tpRight:
      begin Result.TL := C.BL; Result.TR := C.TL; Result.BR := C.TR; Result.BL := C.BR; end;
  else
    Result := C;
  end;
  if AMirror and (ASide in [tpTop, tpBottom]) then
  begin
    t := Result.TL; Result.TL := Result.TR; Result.TR := t;
    t := Result.BL; Result.BL := Result.BR; Result.BR := t;
  end;
end;

{ The edge the band is DRAWN on, mirror applied -- the one answer every edge-picking rule
  below takes. On a right-to-left strip tpLeft and tpRight trade places, because
  ToScreenRect's reflection moves the band to the other side and the client-rect inset, the
  frame overlap and the baseline rail all have to move with it. Top and bottom do not trade:
  reflecting the x axis cannot swap them. }
function TTyCustomTabStrip.EffectiveBandSide: TTabPosition;
begin
  Result := HeaderTabPosition;
  if HeaderRightToLeft then
    case Result of
      tpLeft:  Result := tpRight;
      tpRight: Result := tpLeft;
    end;
end;

{ Take the band's edge out of ARect. The ONE place that turns "which edge is the band on"
  into a client-rect inset, shared by AdjustClientRect (which the align engine uses to lay
  the pages out) and DisplayRect (which reports the body to callers), so the two cannot
  disagree about where the body starts. }
procedure TTyCustomTabStrip.InsetForBand(var ARect: TRect);
var
  T: Integer;
begin
  T := BandThicknessPx;
  if T <= 0 then Exit;            // TabHeight = 0: no band, the body fills the control
  case EffectiveBandSide of
    tpBottom: Dec(ARect.Bottom, T);
    tpLeft:   Inc(ARect.Left,   T);
    tpRight:  Dec(ARect.Right,  T);
  else
    Inc(ARect.Top, T);
  end;
  if ARect.Top  > ARect.Bottom then ARect.Top  := ARect.Bottom;
  if ARect.Left > ARect.Right  then ARect.Left := ARect.Right;
end;

{ Push ARect's band-facing edge BACK into the band by AAmount px, so the page frame and the
  active tab merge into one another. At tpTop this is the old `ContentTop := TabH - 1px`. }
procedure TTyCustomTabStrip.GrowTowardBand(var ARect: TRect; AAmount: Integer);
begin
  if AAmount <= 0 then Exit;
  case EffectiveBandSide of
    tpBottom: Inc(ARect.Bottom, AAmount);
    tpLeft:   Dec(ARect.Left,   AAmount);
    tpRight:  Inc(ARect.Right,  AAmount);
  else
    Dec(ARect.Top, AAmount);
  end;
end;

function TTyCustomTabStrip.PageBodyRectAt(AW, AH, APPI: Integer): TRect;
var
  TabH: Integer;
begin
  TabH := BandThicknessPx;
  Result := Rect(0, 0, AW, AH);
  InsetForBand(Result);
  if (TabH > 0) and FrameOverlapsTabs then
    GrowTowardBand(Result, Min(MulDiv(1, APPI, 96), TabH));
end;

function TTyCustomTabStrip.PageFrameStyleClass: string;
begin
  Result := '';
end;

function TTyCustomTabStrip.HeaderClipBand(const ABand: TRect): TRect;
begin
  if FShowScrollAffordance then
    { The band BETWEEN the arrows, whichever end each of them is on. The old expression
      named FScrollLeftRect.Right and FScrollRightRect.Left directly, which is the same
      band only while the back arrow is the left one -- mirrored, it names an INVERTED
      (empty) clip and every header disappears. Min/Max is the same two numbers in
      left-to-right, so this is byte-identical there; and taken along the MAIN axis only,
      so a side band clips top-and-bottom instead. }
    if BandIsVertical then
      Result := Rect(ABand.Left,
                     Min(FScrollLeftRect.Bottom, FScrollRightRect.Bottom),
                     ABand.Right,
                     Max(FScrollLeftRect.Top,    FScrollRightRect.Top))
    else
      Result := Rect(Min(FScrollLeftRect.Right, FScrollRightRect.Right), ABand.Top,
                     Max(FScrollLeftRect.Left,  FScrollRightRect.Left),  ABand.Bottom)
  else
    { #431: all of it but the strip-end buttons' stretch (the whole band without them) }
    Result := CutTrail(ABand, FTrailReservePx);
end;

function TTyCustomTabStrip.ActiveTabOnScreen: Boolean;
var
  Hdr, Seen: TRect;
begin
  { Asked of the geometry the paint uses, which answers every case at once: no tab selected
    (an empty rect), a hidden tab (a header of no extent), TabHeight = 0 (a band of no
    thickness, so nothing is inside the clip), and a header scrolled past either arrow. }
  Hdr := HeaderRectShifted(FTabIndex);   // lays the strip out, so the arrows below are current
  Result := IntersectRect(Seen, Hdr, HeaderClipBand(BandRect));
end;

function TTyCustomTabStrip.PageFrameStyle: TTyStyleSet;
var
  C: TTyCorners;
  Cls: string;
begin
  Cls := PageFrameStyleClass;
  if Cls = '' then
    Result := CurrentStyle
  else
    Result := StyleInState(CurrentStates, Cls);
  if FrameOverlapsTabs or (TabHeight <= 0) or (NearestVisibleTab(-1, 1, False) < 0) then
    Exit;

  // Square only the edge that meets the visible tabs, after any RTL mirroring.
  C := TyEffectiveCorners(Result);
  case EffectiveBandSide of
    tpTop:    begin C.TL := 0; C.TR := 0; end;
    tpBottom: begin C.BL := 0; C.BR := 0; end;
    tpLeft:   begin C.TL := 0; C.BL := 0; end;
    tpRight:  begin C.TR := 0; C.BR := 0; end;
  end;
  Result.Radius := C;
  // An all-zero Radius would otherwise fall back to the old uniform value.
  Result.BorderRadius := Max(Max(C.TL, C.TR), Max(C.BL, C.BR));
end;

{ The AThick-px sliver of ARect that lies ALONG the band -- the baseline rail a caption-only
  strip keeps when it drops the rest of the page box. At tpTop this is
  `Rect(0, Top, W, Top + AThick)`, the row the frame's top border occupied. }
function TTyCustomTabStrip.BandEdgeOf(const ARect: TRect; AThick: Integer): TRect;
begin
  case EffectiveBandSide of
    tpBottom: Result := Rect(ARect.Left, ARect.Bottom - AThick, ARect.Right, ARect.Bottom);
    tpLeft:   Result := Rect(ARect.Left, ARect.Top, ARect.Left + AThick, ARect.Bottom);
    tpRight:  Result := Rect(ARect.Right - AThick, ARect.Top, ARect.Right, ARect.Bottom);
  else
    Result := Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + AThick);
  end;
end;

function TTyCustomTabStrip.IndexOfTabAt(X, Y: Integer): Integer;
var
  PPI, I: Integer;
  HR: TRect;
begin
  Result := -1;
  PPI  := Font.PixelsPerInch;
  if not HitBandMinor(X, Y) then Exit;   // no band, or the point is off it
  RebuildLayout(PPI);
  { The overflow arrows sit ON the band but are not tabs; a click there scrolls, so a
    hit-test that named a tab would put a context menu on a tab the user never aimed at. }
  if FShowScrollAffordance then
  begin
    if HitRect(FScrollLeftRect, X, Y) then Exit;
    if HitRect(FScrollRightRect, X, Y) then Exit;
  end;
  { #431: nor are the strip-end buttons. }
  if HitRect(FAddBtnRect, X, Y) or HitRect(FMenuBtnRect, X, Y) then Exit;
  { BOTH axes, on every band and whether it folded or not.

    It used to be the MAIN axis alone, because a single-row tab spans the whole band across
    the cross axis and the HitBandMinor gate above had already tested that -- the two are the
    same predicate there, which is why nothing below changes for an unfolded strip. They stop
    being the same the moment the run folds: two tabs one above the other cover the same main
    span, a main-only scan finds the row-0 one first, and every tab on row 1 becomes
    unclickable while still being drawn. Written as the unconditional two-axis test rather
    than as `if MultiLine then` so there is one rule to check against the paint, not two. }
  for I := 0 to GetTabCount - 1 do
  begin
    HR := ToScreenRect(FHeaderRects[I]);
    if HitRect(HR, X, Y) then Exit(I);
  end;
end;

function TTyCustomTabStrip.IndexOfTabAt(P: TPoint): Integer;
begin
  Result := IndexOfTabAt(P.x, P.y);
end;

procedure TTyCustomTabStrip.ScrollTabs(Delta: Integer);
var
  Target, Cnt: Integer;
begin
  Cnt := GetTabCount;
  if (Cnt = 0) or (Delta = 0) then Exit;
  RebuildLayout(Font.PixelsPerInch);
  { "By N tabs" is expressed as: find the tab whose left edge the band currently starts at,
    step N along the collection, and scroll to THAT tab's left edge. Doing it in tab space
    rather than by an averaged pixel width keeps the band aligned to a tab boundary even
    when the tabs have wildly different caption widths -- which they normally do. }
  Target := 0;
  while (Target < Cnt - 1) and (FHeaderRects[Target].Right <= FHeaderScroll) do
    Inc(Target);
  Inc(Target, Delta);
  if Target < 0 then Target := 0;
  if Target > Cnt - 1 then Target := Cnt - 1;
  SetHeaderScroll(FHeaderRects[Target].Left);
end;

{ Device-px drag threshold at APPI: 6 logical px scaled. At 96 PPI this is 6. }
function TTyCustomTabStrip.TyDragThresholdPx(APPI: Integer): Integer;
begin
  Result := MulDiv(6, APPI, 96);
  if Result < 1 then Result := 1;
end;

{ Resolve which collection index a drag at device-X should drop into, scanning
  the shifted header midpoints in READING order. Returns the first index whose
  shifted midpoint lies strictly past X; if X is past every midpoint it defaults
  to the last index. Result is clamped to [0, Count-1]. Pure: it rebuilds the
  (cached) layout for measurement but mutates no selection state.

  The pointer is reflected ONCE, at the door, and the scan below is then the plain
  left-to-right one. The alternative -- keeping X physical and writing a second,
  mirrored `X > Mid` branch beside the first -- puts the direction rule in two places one
  character apart, which is the shape §5 of the mirroring plan lists as the hardest kind
  of half-mirroring to spot. ToReadingX is exactly ToScreenRect run backwards, so the slot
  a drag drops into is by construction the slot the paint drew and the hit test names. }
function TTyCustomTabStrip.TyDropIndexAt(X, APPI: Integer): Integer;
begin
  Result := TyDropIndexAtPoint(Point(X, 0), APPI);
end;

function TTyCustomTabStrip.TyDropIndexAtPoint(const APt: TPoint; APPI: Integer): Integer;
var
  I, Mid, RM, RC: Integer;
  HR: TRect;
  Folded, Past: Boolean;
begin
  if GetTabCount = 0 then Exit(0);
  RebuildLayout(APPI);
  RM := ToReadingMain(APt);

  { Is there any row STRUCTURE to compare? Asked of the finished layout (FRowCount) and not
    of the MultiLine property, because that is the condition the comparison below actually
    needs -- MultiLine with everything on one row has no rows to tell apart either.

    The one-row branch is SPELLED OUT rather than derived. The tempting version is to let the
    folded comparison degenerate, and it does not: TabHeight = 0 is a shipped capability (no
    band at all), it makes RowThick and therefore every row's cross extent ZERO, and a
    half-open `RC < HR.Bottom` can never be satisfied against a zero-height row -- the scan
    would fall through every tab and answer with its default for every point on the strip.
    That is a live regression in TyDropIndexAt, which is pure public API and does not go
    through the HitBandMinor gate that hides the rest of a zero-height band. }
  Folded := FRowCount > 1;

  { The pointer's row, CLAMPED into the band. A drag leaves the band constantly, and
    unclamped the comparison would answer with the row above the first or below the last --
    different SLOTS, not nearby ones. Only meaningful while folded, and only computed then:
    a zero-thickness band has no range to clamp into. }
  RC := ToReadingCross(APt);
  if Folded then
  begin
    if RC < 0 then RC := 0;
    if RC > FBandThickness - 1 then RC := FBandThickness - 1;
  end;

  Result := GetTabCount - 1; // default: past every midpoint on the last row -> last
  for I := 0 to GetTabCount - 1 do
  begin
    HR := FHeaderRects[I];
    Types.OffsetRect(HR, HeaderShiftPx, 0); // shifted midpoint (incl. arrow-band inset)
    { Content space always carries MAIN in x and CROSS in y, whichever edge the band ended up
      on -- so this stays the one forward comparison, and it is the paint's own midpoint
      because ToReadingMain/ToReadingCross are exactly the transform that placed the paint,
      run backwards.

      LEXICOGRAPHIC (row, main): tab I is past the pointer if its row is past the pointer's,
      or they share a row and its midpoint is. A main-only rule answers "the nearest midpoint
      anywhere", so dragging up from row 1 into row 0 would drop at whichever row-1 tab
      happened to have a midpoint past the pointer -- a whole slot wrong, silently, and only
      in the gesture nobody re-tests. }
    Mid := (HR.Left + HR.Right) div 2;
    if Folded then
      Past := (RC < HR.Top) or ((RC < HR.Bottom) and (RM < Mid))
    else
      Past := RM < Mid;          // byte-for-byte the rule this shipped with
    if Past then
    begin
      Result := I;
      Break;
    end;
  end;
  if Result < 0 then Result := 0;
  if Result > GetTabCount - 1 then Result := GetTabCount - 1;
end;

{ --- Tab icons ------------------------------------------------------------------- }

{ The per-tab index first, the event last -- the order TTyListView and TTyTreeView already
  use, so a handler sees the value it is replacing and a control with no handler keeps the
  per-tab one. }
function TTyCustomTabStrip.TabImageIndex(AIndex: Integer): Integer;
begin
  Result := -1;
  if (AIndex < 0) or (AIndex >= GetTabCount) then Exit;
  Result := GetTabImageIndex(AIndex);
  if Assigned(FOnGetImageIndex) then
    FOnGetImageIndex(Self, AIndex, Result);
end;

function TTyCustomTabStrip.TabImageRect(AIndex: Integer): TRect;
begin
  RebuildLayout(Font.PixelsPerInch);
  if (AIndex < 0) or (AIndex >= Length(FIconRects)) then Exit(Rect(0, 0, 0, 0));
  if FIconRects[AIndex].Right <= FIconRects[AIndex].Left then Exit(Rect(0, 0, 0, 0));
  Result := ToScreenRect(FIconRects[AIndex]);
end;

{ --- Per-tab state ----------------------------------------------------------------- }

{ The tab's own data first, the event last -- TabImageIndex's order. Nothing is remembered:
  the answer is the host's and can change, or move to another index, without the strip
  hearing of it, so the only safe copy is none. }
function TTyCustomTabStrip.TabState(AIndex: Integer): TTyTabState;
begin
  Result := Default(TTyTabState);
  if (AIndex < 0) or (AIndex >= GetTabCount) then Exit;
  { The layout is built FROM the states, so a handler that asks the strip for geometry
    (TabRect, TabSlotRect ...) is asking it to ask the handler again. It should not; one
    that does gets its answer from a layout with no states in it, instead of the stack
    running out inside a paint. }
  if FAskingTabState then Exit;
  FAskingTabState := True;
  try
    GetTabStateAt(AIndex, Result);
    if Assigned(FOnGetTabState) then
      FOnGetTabState(Self, AIndex, Result);
  finally
    FAskingTabState := False;
  end;
end;

procedure TTyCustomTabStrip.GetTabStateAt(AIndex: Integer; var AState: TTyTabState);
begin
  { The base owns no tab data, so it has no state to give. }
end;

function TTyCustomTabStrip.GetTabSelectedAt(AIndex: Integer): Boolean;
begin
  { The base keeps no selection beside TabIndex. }
  Result := False;
end;

procedure TTyCustomTabStrip.TabClicked(AIndex: Integer; AShift: TShiftState;
  var AHandled: Boolean);
begin
  { The base selects the tab: nothing to add. }
end;

procedure TTyCustomTabStrip.SetOnGetTabState(const AValue: TTyTabGetStateEvent);
begin
  FOnGetTabState := AValue;
  { A handler arriving or leaving changes what every tab is. Not while the strip is torn
    down, when a host clearing its handlers must not start a layout. }
  if not (csDestroying in ComponentState) then
    TabsChanged;
end;

{ A state can give a tab a slot it had not, or another font: a LAYOUT change, and on a side
  or folded band one that moves the pages too. TabsChanged is that rule already. }
procedure TTyCustomTabStrip.InvalidateTabStates;
begin
  TabsChanged;
end;

{ What the slot shows. A modified tab shows its dot until the pointer is over the tab; then
  the slot is what it would have been without the dot -- the pin of a pinned tab, else the
  close glyph where the tab can be closed. With neither behind it the dot has nothing to
  give way to and stays.

  #223: the close glyph is there only where --tab-close-show puts a button. A closable tab
  whose button is kept off screen shows nothing -- and a modified one keeps its dot, pointer
  or not, as it has nothing to give way to. The pin is not a close button and always shows. }
function TTyCustomTabStrip.SlotMarkOf(AIndex: Integer; const AState: TTyTabState;
  AHot: Boolean; AShow: TTyTabCloseShow): TTyTabSlotMark;
var
  hoverTab: Integer;
begin
  if AState.Modified and not AHot then Exit(tsmModified);
  if AState.Pinned then Exit(tsmPin);
  if AHot then hoverTab := AIndex else hoverTab := -1;
  if GetTabClosableAt(AIndex) and CloseShown(AIndex, hoverTab, AShow) then Exit(tsmClose);
  if AState.Modified then Exit(tsmModified);
  Result := tsmNone;
end;

function TTyCustomTabStrip.TabSlotMark(AIndex: Integer): TTyTabSlotMark;
begin
  if (AIndex < 0) or (AIndex >= GetTabCount) or not GetTabVisibleAt(AIndex) then
    Exit(tsmNone);
  Result := SlotMarkOf(AIndex, TabState(AIndex), AIndex = FHoverTab, CloseShowMode);
end;

function TTyCustomTabStrip.TabSlotRect(AIndex: Integer): TRect;
begin
  RebuildLayout(Font.PixelsPerInch);
  if (AIndex < 0) or (AIndex >= Length(FCloseRects)) then Exit(Rect(0, 0, 0, 0));
  if FCloseRects[AIndex].Right <= FCloseRects[AIndex].Left then Exit(Rect(0, 0, 0, 0));
  Result := ToScreenRect(FCloseRects[AIndex]);
end;

procedure TTyCustomTabStrip.DoTabPinClick(AIndex: Integer);
begin
  if Assigned(FOnTabPinClick) then
    FOnTabPinClick(Self, AIndex);
end;

{ The three marks. The close glyph is the painter's, unless the tabs have an icon-font glyph
  of their own (--glyph-tab-close, which one strip can set for itself; #223) or the theme
  has one for every close mark (--glyph-close). The dot and the pin are drawn here
  with the painter's path calls -- neither is a TTyGlyphKind -- behind the same icon-font
  override seam every glyph has: --glyph-tab-modified and --glyph-tab-pin.

  The pin is a thumbtack seen from the side, on an 8 x 8 grid: cap, body, flange, needle.
  Every edge is rounded to a whole pixel, so it is crisp at any slot size. }
procedure TTyCustomTabStrip.DrawTabSlotMark(APainter: TTyPainter; AIndex: Integer;
  const ASlot: TRect; AMark: TTyTabSlotMark; ACaptionInk, AGlyphInk: TTyColor);
var
  w, h, side, n, l, t, d: Integer;

  function GX(AUnits: Integer): Integer;
  begin
    Result := l + (AUnits * n + 4) div 8;
  end;

  function GY(AUnits: Integer): Integer;
  begin
    Result := t + (AUnits * n + 4) div 8;
  end;

begin
  w := ASlot.Right - ASlot.Left;
  h := ASlot.Bottom - ASlot.Top;
  if (w <= 0) or (h <= 0) then Exit;
  case AMark of
    tsmClose:
      if not TyTryDrawGlyphText(APainter, ASlot, StyleToken('--glyph-tab-close', ''),
               AGlyphInk) then
        TyDrawGlyph(APainter, ActiveController, ASlot, tgClose, AGlyphInk, 1);
    tsmModified:
      if not TyTryDrawGlyphOverride(APainter, ActiveController, ASlot,
               '--glyph-tab-modified', ACaptionInk) then
      begin
        d := MulDiv(StyleMetric('--tab-modified-dot-size', TyTabModifiedDotSize),
                    APainter.PPI, 96);
        if d > Min(w, h) then d := Min(w, h);
        if d < 1 then d := 1;
        APainter.BeginPath;
        APainter.CirclePath((ASlot.Left + ASlot.Right) / 2, (ASlot.Top + ASlot.Bottom) / 2, d / 2);
        APainter.FillPath(ACaptionInk);
      end;
    tsmPin:
      if not TyTryDrawGlyphOverride(APainter, ActiveController, ASlot,
               '--glyph-tab-pin', AGlyphInk) then
      begin
        side := Min(w, h);
        n := side - 2 * MulDiv(side, 3, 14);   { the close glyph's share of the slot }
        if n < 4 then n := side;
        l := ASlot.Left + (w - n) div 2;
        t := ASlot.Top + (h - n) div 2;
        APainter.BeginPath;
        APainter.RectPath(GX(1), GY(0), GX(7), GY(1));   { cap }
        APainter.RectPath(GX(2), GY(1), GX(6), GY(4));   { body }
        APainter.RectPath(GX(0), GY(4), GX(8), GY(5));   { flange }
        APainter.RectPath(GX(3), GY(5), GX(5), GY(8));   { needle }
        APainter.FillPath(AGlyphInk);
      end;
  end;
end;

{ --tab-preview-font-style: italic (or oblique) slants a preview tab's caption; anything
  else, or no token, leaves the font as the style gives it. A token because tycss has no
  font-style property a TyTab.preview rule could carry -- and one in the base theme reaches
  every theme, where a rule would be dropped by each skin that writes a TyTab rule. }
function TTyCustomTabStrip.PreviewFontFlags: Integer;
var
  v: string;
begin
  Result := 0;
  v := LowerCase(Trim(StyleToken('--tab-preview-font-style', '')));
  if (v = 'italic') or (v = 'oblique') then Result := TyFontItalic;
end;

function TTyCustomTabStrip.TabTextStyle(APreview: Boolean; APreviewFlags: Integer;
  const AStates: TTyStateSet; AInk: Boolean): TTyStyleSet;
begin
  if not APreview then
    Exit(PartStyle('TyTab', '', AStates, AInk));
  Result := PartStyle('TyTab', 'preview', AStates, AInk);
  if APreviewFlags <> 0 then
  begin
    Result.FontWeight := Result.FontWeight or APreviewFlags;
    Include(Result.Present, tpFontWeight);
  end;
end;

function TTyCustomTabStrip.TyPinnedDropIndex(AFromIndex, AToIndex: Integer): Integer;
var
  I: Integer;
  Pinned: Boolean;
begin
  Result := AToIndex;
  if (AFromIndex < 0) or (AFromIndex >= GetTabCount) then Exit;
  if (AToIndex < 0) or (AToIndex >= GetTabCount) or (AToIndex = AFromIndex) then Exit;
  Pinned := TabState(AFromIndex).Pinned;
  { A hidden tab counts like any other: it is still in the host's order, and the block has
    to be whole when the tab shows again. }
  if AToIndex < AFromIndex then
  begin
    { Toward the front the tab passes everything in [ATo, AFrom). An unpinned one stops
      behind the nearest pinned tab on its way. }
    if not Pinned then
      for I := AFromIndex - 1 downto AToIndex do
        if TabState(I).Pinned then Exit(I + 1);
  end
  else
    { Toward the back it passes everything in (AFrom, ATo]. A pinned one stops in front of
      the nearest unpinned tab on its way. }
    if Pinned then
      for I := AFromIndex + 1 to AToIndex do
        if not TabState(I).Pinned then Exit(I - 1);
end;

{ The largest rect around APt that no tab reaches into: every tab is cut away along the
  axis on which it lies clear of the point. Leaving it is reaching a tab (or the control's
  edge), which is when the hint has to be asked for again. }
function TTyCustomTabStrip.TabFreeRectAt(const APt: TPoint): TRect;
var
  I: Integer;

  procedure CutAway(const R: TRect);
  begin
    if (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
    if R.Right <= APt.X then
    begin
      if R.Right > Result.Left then Result.Left := R.Right;
    end
    else if R.Left > APt.X then
    begin
      if R.Left < Result.Right then Result.Right := R.Left;
    end
    else if R.Bottom <= APt.Y then
    begin
      if R.Bottom > Result.Top then Result.Top := R.Bottom;
    end
    else if R.Top > APt.Y then
      if R.Top < Result.Bottom then Result.Bottom := R.Top;
  end;

begin
  Result := Rect(0, 0, Width, Height);
  RebuildLayout(Font.PixelsPerInch);
  for I := 0 to GetTabCount - 1 do
    if GetTabVisibleAt(I) then
      CutAway(ToScreenRect(FHeaderRects[I]));
  { #431: the strip-end buttons have hints of their own, so reaching one asks again too }
  CutAway(FAddBtnRect);
  CutAway(FMenuBtnRect);
end;

{ LCL asks the control under the pointer what to show (only where ShowHint is on, its own
  or its parent's), and asks again when the pointer leaves CursorRect. So: over a tab, the
  tab's hint if its state has one -- else the strip's own stays -- and the tab's rect; off
  the tabs, the strip's own hint and the tab-free rect around the pointer. OnShowHint still
  gets the last word (inherited). }
procedure TTyCustomTabStrip.CMHintShow(var Message: TLMessage);
var
  Info: PHintInfo;
  Idx: Integer;
  TabHint: string;
  Btn: TTyTabButtonKind;
begin
  Info := PHintInfo(Message.LParam);
  if Info <> nil then
  begin
    { #431: a strip-end button says what it does, the DB navigator's way; leaving it asks
      again. Only where hints show at all (ShowHint, its own or its parent's), as LCL has it. }
    Btn := TabButtonAt(Info^.CursorPos.X, Info^.CursorPos.Y);
    if Btn <> tbkNone then
    begin
      if Btn = tbkAdd then Info^.HintStr := rsTyTabNewTabHint
      else Info^.HintStr := rsTyTabAllTabsHint;
      Info^.CursorRect := TabButtonRect(Btn);
      inherited;
      Exit;
    end;
    Idx := IndexOfTabAt(Info^.CursorPos);
    if Idx >= 0 then
    begin
      TabHint := TabState(Idx).Hint;
      if TabHint <> '' then Info^.HintStr := TabHint;
      Info^.CursorRect := TabRect(Idx);
    end
    else
      Info^.CursorRect := TabFreeRectAt(Info^.CursorPos);
  end;
  inherited;
end;

procedure TTyCustomTabStrip.DoCloseClick(AIndex: Integer);
var
  AllowClose: Boolean;
begin
  if (AIndex < 0) or (AIndex >= GetTabCount) then Exit;
  AllowClose := True;
  if Assigned(FOnTabClose) then
    FOnTabClose(Self, AIndex, AllowClose);
  if AllowClose then
    RemoveTabData(AIndex);
end;

procedure TTyCustomTabStrip.AdjustClientRect(var ARect: TRect);
begin
  inherited AdjustClientRect(ARect);
  InsetForBand(ARect);
end;

procedure TTyCustomTabStrip.SetTabIndex(AValue: Integer);
var
  Clamped: Integer;
  Allow: Boolean;
begin
  { During csLoading the tab data may not exist yet, so clamping against an
    empty count would lose a streamed selection. Capture it and apply later.
    OnChanging is deliberately NOT consulted here: a streamed/loading selection
    is not a user/programmatic runtime switch and must not be vetoable (mirrors
    LCL, which does not fire OnChanging during loading). }
  if csLoading in ComponentState then
  begin
    FPendingTabIndex := AValue;
    Exit;
  end;
  if AValue < -1 then
    Clamped := -1
  else if AValue >= GetTabCount then
    Clamped := GetTabCount - 1
  else
    Clamped := AValue;
  if Clamped = FTabIndex then Exit;
  { Pre-switch veto: a handler may abort the switch by clearing AllowChange. When
    vetoed we keep the old index and commit nothing (no DoSelectTab, no fade, no
    OnChange). }
  Allow := True;
  if Assigned(FOnChanging) and not FApplyingStreamed then
    FOnChanging(Self, Clamped, Allow);
  if not Allow then Exit;
  FTabIndex := Clamped;
  { Let the subclass react to the new selection (e.g. show its page). Only the
    header colour fades — any page switch is the subclass's instant concern. }
  DoSelectTab(FTabIndex);
  { Arm the active-tab header cross-fade when moving to a real tab. Animate when
    enabled and a window handle exists; otherwise snap so headless paint (every
    pixel test) shows the final active style immediately and existing tab tests
    stay green. The -1 (none) case skips: nothing to fade in. }
  if FTabIndex >= 0 then
  begin
    FTabFade.Progress := 0;
    FTabFade.Target := 1;
    if FAnimationsEnabled and HandleAllocated then
    begin
      EnsureTimer;
      FTimer.Enabled := True;
    end
    else
      FTabFade.SetTargetImmediate(1);
    ScrollTabIntoView(FTabIndex);
  end;
  Invalidate;
  NotifyTabChange;
  { A design-time switch (a designer tab click, a component-editor verb) changed a
    published value behind the IDE's back. TWO pings, because the IDE splits the
    concerns: OwnerFormDesignerModified marks the unit dirty (TMainIDE.DesignerModified
    -- it never touches the OI), and the Object Inspector re-reads the value it shows
    only on the RefreshPropertyValues hook, bridged through TyDesignerRefreshValuesProc
    (real-machine feedback, second round: the dirty ping alone left the OI stale).
    Both no-op outside the IDE; the loading/destroying filter matches the LCL one. }
  OwnerFormDesignerModified(Self);
  if ([csDesigning, csLoading, csDestroying] * ComponentState = [csDesigning])
    and Assigned(TyDesignerRefreshValuesProc) then
    TyDesignerRefreshValuesProc();
end;

{ Density-aware header height. Explicit host/.lfm value wins and is streamed; otherwise
  follow --control-height (TyDensityHeight: 28 classic byte-identical / 38 modern). }
function TTyCustomTabStrip.GetTabHeight: Integer;
var
  fh: Integer;
begin
  if FTabHeightExplicit then
    Result := FTabHeight
  else
  begin
    Result := TyDensityHeight(ActiveController, 28);
    { #146: and tall enough for the tabs' font, which a fixed band clipped (LCL's tab control
      grows its tabs with the font too) }
    fh := TyFontHeightPx(ResolveFontSize(PartStyle('TyTab', '', [tysNormal])), 96) + 2;
    if fh > Result then Result := fh;
  end;
end;

procedure TTyCustomTabStrip.SetTabHeight(AValue: Integer);
var
  OldEffective: Integer;
begin
  OldEffective := GetTabHeight;
  if AValue < 0 then
    // TyTabHeightAuto, and every other negative the way LCL reads them: UN-pin, so the
    // band goes back to following --control-height. It used to floor at 0 instead, which
    // silently turned "let the theme size it" into "remove the band" — the two furthest
    // apart outcomes the property has.
    FTabHeightExplicit := False
  else
  begin
    // 0 is legal and means NO header strip: the pages fill the whole control and the host
    // drives paging itself (a sider, a segmented control). It used to clamp to 1, which is
    // not "hidden" — a 1px strip still paints a 1px slice of every tab caption, which reads
    // as a smear of text above the content.
    FTabHeightExplicit := True;   { even if the value equals the fallback, the host meant to pin it }
    FTabHeight := AValue;
  end;
  { Compare the EFFECTIVE height, not the raw field. FTabHeight keeps the classic 28 as a
    fallback it is not using while unpinned, so on a modern-density theme (band = 38)
    `TabHeight := 28` hit the old `if FTabHeight = AValue then Exit` and returned before
    Realign: the getter reported the new 28, the band and the pages stayed at 38, and no
    repaint was ever asked for. Pinning a value must be judged by what it CHANGES, and
    what it changes is GetTabHeight. }
  if GetTabHeight = OldEffective then Exit;
  // The strip's height IS the client rect's top inset (see AdjustClientRect), so the pages
  // must be RE-ALIGNED, not merely repainted: Invalidate alone left every alClient page at
  // its old bounds, covering the new strip (set TabHeight := 30 and no tab was visible).
  Realign;
  Invalidate;
end;

{ #429/#430. The values every tab of one frame shares, read once for it. }
procedure TTyCustomTabStrip.InitPaintCtx(out ACtx: TTyTabPaintCtx; APPI: Integer;
  AFade: Boolean);
var
  IconSize: Integer;
begin
  ACtx := Default(TTyTabPaintCtx);
  if APPI <= 0 then APPI := 96;
  ACtx.PPI := APPI;
  ACtx.Rtl := HeaderRightToLeft;
  ACtx.Fade := AFade;
  ACtx.PreviewFlags := PreviewFontFlags;   { the theme's, read once for the frame }
  ACtx.LookRead := False;
  ACtx.Pad := MulDiv(ActiveController.Metric('--tab-padding', TyTabPad), APPI, 96);
  ACtx.Gap := MulDiv(ActiveController.Metric('--tab-gap', TyTabGap), APPI, 96);
  ACtx.CloseSlot := MulDiv(StyleMetric('--tab-close-size', TyTabCloseSize), APPI, 96) + ACtx.Gap;
  IconSize := IconPx(APPI);
  if IconSize > 0 then
    ACtx.IconSlot := IconSize +
      MulDiv(ActiveController.Metric('--tab-icon-gap', TyTabIconGap), APPI, 96)
  else
    ACtx.IconSlot := 0;
  if FTabWordWrap then
    ACtx.LineHLog := TyLineHeight(ActiveController)
  else
    ACtx.LineHLog := 0;
end;

{ One tab's paint, cut into the three parts an owner-draw handler can take over (#429). With
  all three it is the paint the strip has always done, in the same order: background, icon,
  caption, slot. }
procedure TTyCustomTabStrip.PaintTab(P: TTyPainter; AIndex: Integer;
  const AHdr, ASlot, AIcon: TRect; AState: TTyTabDrawState; AParts: TTyTabPaintParts;
  var ACtx: TTyTabPaintCtx);
var
  St: TTyTabState;
  TabStates: TTyStateSet;
  TabStyle, InactiveS, ActiveS, CloseS, SelS: TTyStyleSet;
  CaptionInk, CloseInk: TTyColor;
  CloseHi: TTyFill;
  CloseRadius, IconIdx, mp: Integer;
  HasSlot, HasIcon, OnClose: Boolean;
  Mark: TTyTabSlotMark;
  TextRect: TRect;
  Corners: TTyCorners;
  FadeEased: Single;
  VariantClass, disp: string;
begin
  St := TabState(AIndex);
  HasSlot := ASlot.Right > ASlot.Left;

  { The look AState asks for -- the three the strip has always drawn a tab in: the current
    tab (focused where the strip marks its focus on it), the tab under the pointer, the rest. }
  TabStates := [];
  if tdsActive in AState then
  begin
    Include(TabStates, tysActive);
    if (tdsFocused in AState) and ActiveTabHasFocus then Include(TabStates, tysFocused);
  end
  else if tdsHot in AState then
    Include(TabStates, tysHover)
  else
    Include(TabStates, tysNormal);

  { The strip's font (#113); the current tab keeps the theme's ink, as a native tab does.
    A preview tab takes the theme's preview look -- the style RebuildLayout measured it
    with. }
  TabStyle := TabTextStyle(St.Preview, ACtx.PreviewFlags, TabStates, not (tysActive in TabStates));
  { The caption's ink: the state's TextColor where it gives one -- at rest, under the
    pointer and selected alike, so a tab marked by its colour does not lose the mark as
    the pointer crosses it -- and the theme's otherwise. A disabled strip keeps the
    theme's ink throughout: a colour that says "look here" has no place on a control that
    cannot be used. The dot takes this ink; the close glyph and the pin keep the theme's. }
  CaptionInk := TabStyle.TextColor;
  if (TyAlphaOf(St.TextColor) <> 0) and IsEnabled then
    CaptionInk := St.TextColor;

  if tppBackground in AParts then
  begin
    { Active-tab header cross-fade. For the newly-active tab only, while the
      fade is mid-flight, blend the inactive TyTab background into the active
      TyTab:active background. Resolving both states explicitly keeps the maths
      independent of the live style and lets the eased animator drive the
      visible colour. At Eased=1 (settled / headless-snapped) it is exactly the
      active background, so existing tab pixel tests are unchanged. Only the
      background fill is touched — text/close glyph/geometry are unaffected. Only in the
      strip's own frame (ACtx.Fade): a tab painted for a handler is painted settled. }
    if ACtx.Fade and (AIndex = FTabIndex) then
    begin
      FadeEased := FTabFade.Eased;
      if (FadeEased > 0) and (FadeEased < 1) and (TabStyle.Background.Kind = tfkSolid) then
      begin
        if St.Preview then VariantClass := 'preview' else VariantClass := '';
        InactiveS := ActiveController.Model.ResolveStyle('TyTab', VariantClass, [tysNormal]);
        ActiveS   := ActiveController.Model.ResolveStyle('TyTab', VariantClass, [tysActive]);
        if (InactiveS.Background.Kind = tfkSolid) and (ActiveS.Background.Kind = tfkSolid) then
          TabStyle.Background.Color :=
            TyLerpColor(InactiveS.Background.Color, ActiveS.Background.Color, FadeEased);
      end;
    end;

    { Fill header background }
    Corners := TyTabCornersOnBand(TyEffectiveCorners(TabStyle), EffectiveBandSide, ACtx.Rtl);
    TyFillSubElement(P, AHdr, TabStyle, Corners);

    { #432. A tab in the selection that is not the current one: TyTabSelection laid over its
      background, in the tab's own corners -- its own typeKey, so the built-in rule reaches
      every theme, which a TyTab state would not (a skin that writes TyTab rules drops the base
      layer's TyTab rules, states and all). }
    if (tdsSelected in AState) and not (tdsActive in AState) then
    begin
      SelS := ActiveController.Model.ResolveStyle('TyTabSelection', '', [tysNormal]);
      TyFillSubElement(P, AHdr, SelS, Corners);
    end;
  end;

  if tppContent in AParts then
  begin
    { Draw caption centered in header, clipped off the close glyph and the icon. The
      close slot is at the header's TRAILING edge -- the right one normally, the left one
      when the strip reads right-to-left (the reflection put it there) -- so it is the
      opposite edge of the caption box that has to give way. Both rects are already
      SCREEN rects and the caption is upright in every TabPosition, so this rule needs no
      branch for a side band: the reflection has already decided which end is which. }
    TextRect := AHdr;
    if HasSlot then
    begin
      if ACtx.Rtl then
        TextRect.Left := ASlot.Right
      else
        TextRect.Right := ASlot.Left;
    end;

    { The icon sits at the caption box's LEADING edge, and the caption steps aside by
      exactly the slot RebuildLayout reserved for it. Blitted through CachedIndex, which
      hands back a borrowed bitmap and allocates nothing -- the path every other icon
      consumer in this library uses (TTyListView.DrawImage). }
    IconIdx := TabImageIndex(AIndex);
    HasIcon := (FImages <> nil) and (IconIdx >= 0) and (IconIdx < TyImageCount(FImages)) and
      (AIcon.Right > AIcon.Left);
    if HasIcon then
    begin
      { a font glyph of our own list in the tab's ink, like its caption }
      TyBlitImageScaled(P, FImages, IconIdx, AIcon.Left, AIcon.Top,
        AIcon.Right - AIcon.Left, tdsDisabled in AState, TabStyle.TextColor);
      if ACtx.Rtl then
      begin
        if AIcon.Left < TextRect.Right then TextRect.Right := AIcon.Left;
      end
      else
        if AIcon.Right > TextRect.Left then TextRect.Left := AIcon.Right;
    end;

    { #430. A tab narrower than its caption keeps the room the layout measured the caption
      into -- the padding at both ends, the icon's slot and the close slot -- so its ellipsis,
      or its wrapped lines, stop short of the tab's edges instead of running into them. One
      pixel of slack each way: the renderer can find a line a pixel wider than the canvas the
      layout measured it on, and the line would lose its last letter to an ellipsis. A tab as
      wide as its caption keeps the rect above, which it has always been drawn in. }
    if (AIndex < Length(FCapSqueezed)) and FCapSqueezed[AIndex] then
    begin
      TextRect := AHdr;
      if ACtx.Rtl then
      begin
        Dec(TextRect.Right, ACtx.Pad);
        if AIcon.Right > AIcon.Left then Dec(TextRect.Right, ACtx.IconSlot);
        Inc(TextRect.Left, ACtx.Pad);
        if HasSlot then Inc(TextRect.Left, ACtx.CloseSlot);
      end
      else
      begin
        Inc(TextRect.Left, ACtx.Pad);
        if AIcon.Right > AIcon.Left then Inc(TextRect.Left, ACtx.IconSlot);
        Dec(TextRect.Right, ACtx.Pad);
        if HasSlot then Dec(TextRect.Right, ACtx.CloseSlot);
      end;
      Dec(TextRect.Left);
      Inc(TextRect.Right);
      if TextRect.Right < TextRect.Left then TextRect.Right := TextRect.Left;
    end;

    if (AIndex < Length(FCapLines)) and (FCapLines[AIndex] <> '') then
      { #430: the lines RebuildLayout broke the caption into, as one centred block. A wrapped
        caption shows no mnemonic underline: the painter places one on a single line only. }
      P.DrawText(TextRect, FCapLines[AIndex],
        TabStyle.FontName, ResolveFontSize(TabStyle), TabStyle.FontWeight,
        CaptionInk, taCenter, tlCenter, True, 0, False, True, ACtx.LineHLog)
    else
    begin
      TyParseMnemonic(GetTabCaption(AIndex), disp, mp);
      P.DrawText(TextRect,
        disp,
        TabStyle.FontName, ResolveFontSize(TabStyle), TabStyle.FontWeight,
        CaptionInk,
        taCenter, tlCenter, True, TyAccelGatePos(mp));
    end;
  end;

  if (tppSlot in AParts) and HasSlot then
  begin
    { #223. The close-button tokens are read at the first slot, so a strip without one
      pays nothing for them. They are the close glyph's: a pin and a dot keep the tab's
      ink, and a pin takes only the theme's chip under the pointer. }
    if not ACtx.LookRead then
    begin
      ReadCloseLook(ACtx.Look);
      ACtx.LookRead := True;
    end;
    Mark := SlotMarkOf(AIndex, St, tdsHot in AState, ACtx.Look.Show);
    { Lit only while what the pointer came for is still there: a slot whose close
      button went off screen under a resting pointer (the selection moved) is not. }
    OnClose := (AIndex = FHoverClose) and (Mark in [tsmClose, tsmPin]);

    { The mark's ink: the tab's own (the tier-b "ink" of the convention) unless a token
      names one for the close glyph. }
    CloseInk := TabStyle.TextColor;
    if Mark = tsmClose then
    begin
      if ACtx.Look.HasInk then CloseInk := ACtx.Look.Ink;
      if OnClose and ACtx.Look.HasHoverInk then CloseInk := ACtx.Look.HoverInk;
    end;

    { The chip behind the mark, so the close glyph -- or the pin -- lights up on its own
      when the pointer is precisely over it. At rest there is one only behind a close
      glyph, when --tab-close-background names it. Under the pointer it is
      --tab-close-hover-background, alone; without that token, and for a pin, it is the
      theme's TyTabClose fill (var(--overlay-hover), an overlay made to tint what is
      under it), laid over the resting chip when there is one. }
    if OnClose or ((Mark = tsmClose) and ACtx.Look.HasChip) then
    begin
      CloseS := ActiveController.Model.ResolveStyle('TyTabClose', '', []);
      CloseRadius := CloseS.BorderRadius;
      if ACtx.Look.Radius >= 0 then CloseRadius := ACtx.Look.Radius;
      CloseHi := Default(TTyFill);
      CloseHi.Kind := tfkSolid;
      if (Mark = tsmClose) and ACtx.Look.HasChip and not (OnClose and ACtx.Look.HasHoverChip) then
      begin
        CloseHi.Color := ACtx.Look.Chip;
        P.FillBackground(ASlot, CloseHi, CloseRadius);
      end;
      if OnClose then
      begin
        if (Mark = tsmClose) and ACtx.Look.HasHoverChip then
          CloseHi.Color := ACtx.Look.HoverChip
        else
          CloseHi.Color := CloseS.Background.Color;
        P.FillBackground(ASlot, CloseHi, CloseRadius);
      end;
    end;

    if Mark <> tsmNone then
      DrawTabSlotMark(P, AIndex, ASlot, Mark, CaptionInk, CloseInk);
  end;
end;

procedure TTyCustomTabStrip.TabRectsAt(AIndex: Integer; out AHdr, ASlot, AIcon: TRect);
begin
  AHdr  := HeaderRectShifted(AIndex);   // lays the strip out
  ASlot := Rect(0, 0, 0, 0);
  AIcon := Rect(0, 0, 0, 0);
  if (AIndex < 0) or (AIndex >= Length(FCloseRects)) then Exit;
  if FCloseRects[AIndex].Right > FCloseRects[AIndex].Left then
    ASlot := ToScreenRect(FCloseRects[AIndex]);
  if (AIndex < Length(FIconRects)) and (FIconRects[AIndex].Right > FIconRects[AIndex].Left) then
    AIcon := ToScreenRect(FIconRects[AIndex]);
end;

function TTyCustomTabStrip.ContentRectOf(const AHdr, ASlot: TRect; APPI: Integer): TRect;
var
  Pad, Gap: Integer;
begin
  Pad := MulDiv(ActiveController.Metric('--tab-padding', TyTabPad), APPI, 96);
  Gap := MulDiv(ActiveController.Metric('--tab-gap', TyTabGap), APPI, 96);
  Result := AHdr;
  Inc(Result.Left, Pad);
  Dec(Result.Right, Pad);
  if ASlot.Right > ASlot.Left then
  begin
    { the slot is at the trailing end: the right one, or the left one mirrored }
    if HeaderRightToLeft then
      Result.Left := Max(Result.Left, ASlot.Right + Gap)
    else
      Result.Right := Min(Result.Right, ASlot.Left - Gap);
  end;
  if Result.Right < Result.Left then Result.Right := Result.Left;
end;

procedure TTyCustomTabStrip.PaintTabOn(ACanvas: TCanvas; AIndex: Integer;
  const AHdr, ASlot, AIcon: TRect; AState: TTyTabDrawState; AParts: TTyTabPaintParts;
  APPI: Integer);
var
  P: TTyPainter;
  Ctx: TTyTabPaintCtx;
  S, I: TRect;
begin
  if (AHdr.Right <= AHdr.Left) or (AHdr.Bottom <= AHdr.Top) then Exit;
  S := ASlot;
  I := AIcon;
  { into the painter's own coordinates, whose origin is the tab's top-left corner }
  Types.OffsetRect(S, -AHdr.Left, -AHdr.Top);
  Types.OffsetRect(I, -AHdr.Left, -AHdr.Top);
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, AHdr, APPI, HeaderRightToLeft);
    InitPaintCtx(Ctx, APPI, False);
    PaintTab(P, AIndex, Rect(0, 0, AHdr.Right - AHdr.Left, AHdr.Bottom - AHdr.Top), S, I,
      AState, AParts, Ctx);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

function TTyCustomTabStrip.TabDrawState(AIndex: Integer): TTyTabDrawState;
begin
  Result := [];
  if (AIndex < 0) or (AIndex >= GetTabCount) then Exit;
  if AIndex = FTabIndex then
  begin
    Include(Result, tdsActive);
    Include(Result, tdsSelected);
    if IsEnabled and Focused then Include(Result, tdsFocused);
  end;
  if AIndex = FHoverTab then Include(Result, tdsHot);
  if AIndex = FDragTab then Include(Result, tdsPressed);
  if not IsEnabled then Include(Result, tdsDisabled);
  if GetTabSelectedAt(AIndex) then Include(Result, tdsSelected);
end;

function TTyCustomTabStrip.TabContentRect(AIndex: Integer): TRect;
var
  Hdr, Slot, Icon: TRect;
begin
  if (AIndex < 0) or (AIndex >= GetTabCount) or not GetTabVisibleAt(AIndex) then
    Exit(Rect(0, 0, 0, 0));
  TabRectsAt(AIndex, Hdr, Slot, Icon);
  Result := ContentRectOf(Hdr, Slot, Font.PixelsPerInch);
end;

procedure TTyCustomTabStrip.DefaultDrawTab(ACanvas: TCanvas; AIndex: Integer;
  const ARect: TRect; AState: TTyTabDrawState);
var
  Hdr, Slot, Icon: TRect;
  dx, dy, ppi: Integer;
begin
  if (ACanvas = nil) or (AIndex < 0) or (AIndex >= GetTabCount) then Exit;
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  { Inside a paint, at the PPI it paints at; otherwise the strip's own. }
  if FRenderPPI > 0 then ppi := FRenderPPI else ppi := Font.PixelsPerInch;
  TabRectsAt(AIndex, Hdr, Slot, Icon);
  { The slot and the icon keep their places relative to the tab's top-left corner. }
  dx := ARect.Left - Hdr.Left;
  dy := ARect.Top - Hdr.Top;
  if Slot.Right > Slot.Left then Types.OffsetRect(Slot, dx, dy);
  if Icon.Right > Icon.Left then Types.OffsetRect(Icon, dx, dy);
  PaintTabOn(ACanvas, AIndex, ARect, Slot, Icon, AState,
    [tppBackground, tppContent, tppSlot], ppi);
end;

procedure TTyCustomTabStrip.SetOnDrawTab(const AValue: TTyTabStripDrawTabEvent);
begin
  FOnDrawTab := AValue;
  if not (csDestroying in ComponentState) then Invalidate;
end;

procedure TTyCustomTabStrip.SetOnDrawTabContent(const AValue: TTyTabStripDrawTabContentEvent);
begin
  FOnDrawTabContent := AValue;
  if not (csDestroying in ComponentState) then Invalidate;
end;

procedure TTyCustomTabStrip.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
type
  { A tab an owner-draw handler takes, kept for after the strip's layer has landed. }
  TPendingTab = record
    Index: Integer;
    Whole: Boolean;            // OnDrawTab; else OnDrawTabContent
    Hdr, Slot, Icon: TRect;    // control-local, as drawn
    State: TTyTabDrawState;
  end;
var
  P: TTyPainter;
  BoxStyle, ArrowStyle: TTyStyleSet;
  R: TRect;
  W, H, TabH, I, NPend: Integer;
  HdrRect, SlotRect, IconRect, SavedClip: TRect;
  Band, Body, ClipBand: TRect;
  BaseFill: TTyFill;
  BaseW: Integer;
  Rtl: Boolean;
  Ctx: TTyTabPaintCtx;
  State: TTyTabDrawState;
  Pend: array of TPendingTab;
begin
  NPend := 0;
  Pend := nil;
  ClipBand := Rect(0, 0, 0, 0);
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    W := R.Right;
    H := R.Bottom;
    Rtl := HeaderRightToLeft;
    { Armed because this control's GEOMETRY mirrors -- that is the rule BeginPaint's comment
      lays down for opting in. Every string this frame draws is taCenter, which
      BidiFlipAlignment leaves alone, so arming changes no pixel today; it is here so that a
      caption alignment which ever stops being centred cannot end up hugging the wrong side
      of a header that already moved. }
    P.BeginPaint(ACanvas, ARect, APPI, Rtl);

    BoxStyle := PageFrameStyle;
    TabH := BandThicknessPx;
    Band := BandRect;

    { The header strip is only painted where tab headers land; the empty area past
      the last tab would otherwise be a stale gap. On an image theme fill
      the whole strip with the form's photo; off-image fill it with the OPAQUE
      resolved parent background (the tabs sit on the form backdrop) so the gap is
      not a transparent hole the Win10 DWM glass shows as the system color. }
    if not FillSharpBackdrop(P, Band) then
      TyFillParentBg(Self, P, Band, BoxStyle);

    { Fill the content area with the form's photo (image theme) or the opaque parent bg
      (solid) FIRST, so a transparent content surface (e.g. green's ribbon body) shows the
      photo instead of a white hole; DrawFrame's own (possibly transparent) fill goes on top. }
    Body := PageBodyRectAt(W, H, APPI);
    if not FillSharpBackdrop(P, Body) then
      TyFillParentBg(Self, P, Body, BoxStyle);
    if HasPageBody then
      DrawFrame(P, Body, BoxStyle)
    else
    begin
      { Caption-only strip: no page container, so no box. Keep just the frame's border
        along the band as a baseline the tabs sit on — same pixel row, same themed colour
        and width, so the rail stays and only the empty body goes. Laid down as a crisp
        fill rather than StrokeBorder's antialiased edge (a hairline rail reads
        sharper that way, and there is no rounded box left for it to follow). Drawn
        BEFORE the headers, as the frame was, so an active tab still merges into it. }
      if (TabH > 0) and TyBorderVisible(BoxStyle) then
      begin
        BaseW := MulDiv(BoxStyle.BorderWidth, APPI, 96);
        if BaseW < 1 then BaseW := 1;
        BaseFill := Default(TTyFill);
        BaseFill.Kind  := tfkSolid;
        BaseFill.Color := BoxStyle.BorderColor;
        P.FillBackground(BandEdgeOf(Body, BaseW), BaseFill, 0);
      end;
    end;

    { TabHeight = 0: no strip at all — skip every header. The pages already fill the control
      (AdjustClientRect adds nothing), so there is nothing to draw and nothing to clip. }
    if TabH <= 0 then
    begin
      P.EndPaint;
      Exit;
    end;

    { Draw each tab header }
    RebuildLayout(APPI);
    InitPaintCtx(Ctx, APPI, True);

    { When overflowing, clip the header strip to the stretch of band between the two arrow
      affordances so shifted headers do not paint over the arrows or past the
      control. When it fits, clip to the whole band (offset is 0 anyway). }
    SavedClip := P.Bitmap.ClipRect;
    { The same stretch ActiveTabOnScreen tests the active header against, so the page frame
      takes the focus exactly when the header it would be drawn on is clipped away (#324). }
    ClipBand := HeaderClipBand(Band);
    P.Bitmap.ClipRect := P.Dev(ClipBand);   // the layer counts device pixels (#83)

    for I := 0 to GetTabCount - 1 do
    begin
      if not GetTabVisibleAt(I) then Continue;   // zero-wide, but skip the ink too
      { The slot -- close glyph, modified dot or pin -- as RebuildLayout placed it. The one
        rect: it is what the caption steps aside for, what the mark is painted in, and what
        the mouse tests (TabSlotRect). }
      TabRectsAt(I, HdrRect, SlotRect, IconRect);
      State := TabDrawState(I);
      if Assigned(FOnDrawTab) then
      begin
        { #429: the handler's turn comes after EndPaint -- a GDI draw on ACanvas now would be
          covered by the layer this painter lays down (see painter-bgra-overwrites). The
          handler paints the whole tab. }
        if NPend = Length(Pend) then SetLength(Pend, NPend + 8);
        Pend[NPend].Index := I;
        Pend[NPend].Whole := True;
        Pend[NPend].Hdr   := HdrRect;
        Pend[NPend].Slot  := SlotRect;
        Pend[NPend].Icon  := IconRect;
        Pend[NPend].State := State;
        Inc(NPend);
        Continue;
      end;
      if Assigned(FOnDrawTabContent) then
      begin
        { #429: the ground and the slot, then the handler on that ground, then -- with
          DefaultDraw left True -- the icon and caption by this painter, over an opaque
          ground as every other tab's caption is drawn (see DrawTabContentInLayer). }
        PaintTab(P, I, HdrRect, SlotRect, IconRect, State, [tppBackground, tppSlot], Ctx);
        if DrawTabContentInLayer(P, I, HdrRect, SlotRect, State, ClipBand,
             Point(ARect.Left, ARect.Top), APPI) then
          PaintTab(P, I, HdrRect, SlotRect, IconRect, State, [tppContent], Ctx);
      end
      else
        PaintTab(P, I, HdrRect, SlotRect, IconRect, State,
          [tppBackground, tppContent, tppSlot], Ctx);
    end;

    { Restore the clip and draw the prev/next arrow affordances on top so they
      are never overlapped by a shifted header. }
    P.Bitmap.ClipRect := SavedClip;
    if FShowScrollAffordance then
    begin
      ArrowStyle := ActiveController.Model.ResolveStyle('TyTab', '', [tysNormal]);
      if tpBackground in ArrowStyle.Present then
      begin
        P.FillBackground(FScrollLeftRect,  ArrowStyle.Background, 0);
        P.FillBackground(FScrollRightRect, ArrowStyle.Background, 0);
      end;
      { The chevrons point the way the strip MOVES, so they turn round with the ends: on a
        mirrored strip the back arrow is at the right and points right, and on a side band
        the run goes down the page so they point up and down instead. Two arrows both
        pointing the old way over swapped rects would be the "size grip drawn on one side,
        grabbed on the other" defect (§5.5) in miniature. }
      if BandIsVertical then
      begin
        { Triangles: the native tab control scrolls with an UPDOWN, i.e. the spin part. }
        P.DrawGlyph(TySquareGlyphBox(FScrollLeftRect),  tgTriangleUp,   ArrowStyle.TextColor, 2, 1);
        P.DrawGlyph(TySquareGlyphBox(FScrollRightRect), tgTriangleDown, ArrowStyle.TextColor, 2, 1);
      end
      else if Rtl then
      begin
        P.DrawGlyph(TySquareGlyphBox(FScrollLeftRect),  tgTriangleRight, ArrowStyle.TextColor, 2, 1);
        P.DrawGlyph(TySquareGlyphBox(FScrollRightRect), tgTriangleLeft,  ArrowStyle.TextColor, 2, 1);
      end
      else
      begin
        P.DrawGlyph(TySquareGlyphBox(FScrollLeftRect),  tgTriangleLeft,  ArrowStyle.TextColor, 2, 1);
        P.DrawGlyph(TySquareGlyphBox(FScrollRightRect), tgTriangleRight, ArrowStyle.TextColor, 2, 1);
      end;
    end;

    { #431: the strip-end buttons, in the stretch the run left them. }
    PaintTabButtons(P);

    P.EndPaint;

    { #429. OnDrawTab, now that the layer is on ACanvas: each on the tab's own stretch of the
      canvas, clipped to it and to the band between the arrows -- the clip the strip's own
      tabs were drawn under. The rects a handler gets are ACanvas's coordinates, so the rect
      it hands back to DefaultDrawTab is the one it was given. The bracket is the canvas-aware
      SaveHandleState/RestoreHandleState, for the reason TTyTreeView's OnDrawNode gives: a raw
      RestoreDC leaves TCanvas believing objects are selected that are not. }
    if NPend > 0 then
    begin
      FRenderPPI := APPI;
      try
        for I := 0 to NPend - 1 do
          DispatchTabOwnerDraw(ACanvas, ARect, ClipBand, Pend[I].Index, Pend[I].Whole,
            Pend[I].Hdr, Pend[I].Slot, Pend[I].Icon, Pend[I].State, APPI);
      finally
        FRenderPPI := 0;
      end;
    end;
  finally
    P.Free;
  end;
end;

procedure TTyCustomTabStrip.DispatchTabOwnerDraw(ACanvas: TCanvas; const ARect,
  AClipBand: TRect; AIndex: Integer; AWhole: Boolean; const AHdr, ASlot, AIcon: TRect;
  AState: TTyTabDrawState; APPI: Integer);
var
  Hdr, Clip: TRect;

  function OnCanvas(const R: TRect): TRect;
  begin
    Result := R;
    if Result.Right > Result.Left then Types.OffsetRect(Result, ARect.Left, ARect.Top);
  end;

  procedure ClipTo(const R: TRect);
  begin
    with TyCanvasRect(ACanvas, R) do
      IntersectClipRect(ACanvas.Handle, Left, Top, Right, Bottom);
  end;

begin
  Hdr  := OnCanvas(AHdr);
  Clip := AClipBand;
  Types.OffsetRect(Clip, ARect.Left, ARect.Top);
  if not (AWhole and Assigned(FOnDrawTab)) then Exit;
  ACanvas.SaveHandleState;
  try
    ClipTo(Clip);
    ClipTo(Hdr);
    FOnDrawTab(Self, ACanvas, AIndex, Hdr, AState);
  finally
    ACanvas.RestoreHandleState;
  end;
end;

{ #429. OnDrawTabContent, inside the strip's own layer, so that the caption the strip then
  draws there is drawn as every other tab's is: by this painter, over an opaque ground. Drawn
  after the layer has landed instead -- the way OnDrawTab is -- the default caption came out of
  a second, transparent layer, which a system font renders without its subpixel smoothing:
  next to its neighbours it looked a shade blurred.

  So the handler draws on a canvas of its own -- a bitmap holding the part of the tab it is
  given, ground and all, as the layer has it -- and what it drew goes back into the layer.
  The canvas's origin is moved so the handler's coordinates are ACanvas's (ARect is
  TabContentRect, offset as RenderTo's rect is); only the part of the tab on screen is
  there to draw on. Answers DefaultDraw: True when the strip is to draw its icon and caption.
  A tab with no content on screen asks nobody and answers True. }
function TTyCustomTabStrip.DrawTabContentInLayer(P: TTyPainter; AIndex: Integer;
  const AHdr, ASlot: TRect; AState: TTyTabDrawState; const AClipBand: TRect;
  const AOrigin: TPoint; APPI: Integer): Boolean;
var
  Content, OnBand, Seen, Dev: TRect;
  w, h: Integer;
  tmp: TBitmap;
  part, back: TBGRABitmap;
  DefaultDraw: Boolean;
begin
  Result := True;
  if not Assigned(FOnDrawTabContent) then Exit;
  Content := ContentRectOf(AHdr, ASlot, APPI);
  if not IntersectRect(OnBand, Content, AClipBand) then Exit;
  if not IntersectRect(Seen, OnBand, Rect(0, 0, P.Bitmap.Width div Max(1, P.DeviceScale),
    P.Bitmap.Height div Max(1, P.DeviceScale))) then Exit;
  w := Seen.Right - Seen.Left;
  h := Seen.Bottom - Seen.Top;
  Dev := P.Dev(Seen);
  tmp := TBitmap.Create;
  try
    tmp.PixelFormat := pf24bit;   // opaque, as a window is: what the handler draws keeps
    tmp.SetSize(w, h);
    part := P.Bitmap.GetPart(Dev) as TBGRABitmap;
    try
      part.Draw(tmp.Canvas, Rect(0, 0, w, h), True);
    finally
      part.Free;
    end;
    { ACanvas's coordinates on the bitmap: what the handler draws at Seen's corner lands at 0,0 }
    MoveWindowOrgEx(tmp.Canvas.Handle, -(Seen.Left + AOrigin.X), -(Seen.Top + AOrigin.Y));
    DefaultDraw := True;
    Types.OffsetRect(Content, AOrigin.X, AOrigin.Y);
    FOnDrawTabContent(Self, tmp.Canvas, AIndex, Content, AState, DefaultDraw);
    MoveWindowOrgEx(tmp.Canvas.Handle, Seen.Left + AOrigin.X, Seen.Top + AOrigin.Y);
    { Read back THROUGH THE CANVAS, as it was written: the layer went in by a draw on the
      device context, which TBitmap never hears of, and TBGRABitmap.Create(tmp) reads the
      bitmap's own copy of its pixels -- black, measured, until a TCanvas call marks it changed. }
    back := TBGRABitmap.Create(w, h);
    try
      back.GetImageFromCanvas(tmp.Canvas, 0, 0);
      if (back.Width <> Dev.Right - Dev.Left) or (back.Height <> Dev.Bottom - Dev.Top) then
        BGRAReplace(back, back.Resample(Dev.Right - Dev.Left, Dev.Bottom - Dev.Top));
      P.Bitmap.PutImage(Dev.Left, Dev.Top, back, dmSet);
    finally
      back.Free;
    end;
  finally
    tmp.Free;
  end;
  Result := DefaultDraw;
end;

procedure TTyCustomTabStrip.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

function TTyCustomTabStrip.DesignTabClicksEnabled: Boolean;
begin
  Result := False;
end;

procedure TTyCustomTabStrip.Loaded;
begin
  inherited Loaded;
  { The other half of SetTabIndex's csLoading capture: the tab data exists now, so the
    streamed selection can finally clamp and apply. This lived only in TTyPageControl's
    override, so every OTHER descendant's designed TabIndex vanished into the pending
    field on load (real-machine report: the OI says 2, the built TTyTabSet selects
    nothing). -1 doubles as the no-capture sentinel: a strip that would stream -1
    declares it as its default, so -1 is never written. }
  if FPendingTabIndex <> -1 then
  begin
    { #145: the saved selection is applied, not chosen: no OnChanging -- which could refuse the
      page the form was saved on -- and no OnChange, both of which ran before FormCreate. }
    FApplyingStreamed := True;
    try
      SetTabIndex(FPendingTabIndex);
    finally
      FApplyingStreamed := False;
    end;
    FPendingTabIndex := -1;
  end;
end;

procedure TTyCustomTabStrip.CMDesignHitTest(var Message: TCMDesignHitTest);
begin
  { Result 1 hands the designer's mouse message to the control's normal path, so the
    existing MouseDown tab hit-test runs and switches the page. Only ON a tab -- the
    body must stay a plain designer click (select the control / drop children).

    GESTURE CONSISTENCY. The designer consults this per message AT THE CURRENT POSITION,
    and its pass-through branches EXIT without touching its own mouse state -- which it
    wrote BEFORE consulting (designer.pp:2208-2257). Two rules follow:

    - The press and the DRAG stay with the control: once a design press lands on a tab
      (MouseDown arms FDesignTabGesture), every consultation with the left button still
      pressed answers 1 anywhere -- a per-position answer tears the gesture the moment
      selecting re-layouts the strip under the pointer.

    - The RELEASE (no MK_LBUTTON in Keys) answers 0 and goes BACK to the designer, even
      when the pointer still sits on the tab. The designer's own MouseUp path is the
      ONLY place its MouseDownComponent is cleared; eating the up (the first fix
      answered 1 here too) left that state armed forever, and the next plain move ran
      the designer's mouse logic with Button defaulting to mbLeft (GetMouseMsgShift) --
      a rubber band chasing the unpressed pointer. Handing the up back also ends the
      click the native way (the control gets selected), and self-heals a gesture whose
      MouseUp we never see. Capture returns with it: our MouseUp will not run. }
  if not DesignTabClicksEnabled then Exit;
  if FDesignTabGesture then
  begin
    if (Message.Keys and MK_LBUTTON) <> 0 then
      Message.Result := 1
    else
    begin
      FDesignTabGesture := False;
      if HandleAllocated then MouseCapture := False;
      Message.Result := 0;
    end;
  end
  else if IndexOfTabAt(Message.XPos, Message.YPos) >= 0 then
    Message.Result := 1;
end;

{ Mouse: hit-test headers on left-click }
procedure TTyCustomTabStrip.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  PPI, Step, I: Integer;
  HdrRect, CloseRect: TRect;
  OnSlot, Handled: Boolean;
  bar: TControl;
  bp: TPoint;
begin
  if not IsEnabled then Exit;
  { #433: a left press on the empty part of a strip in a title bar is the bar's -- the strip
    neither hears it (no OnMouseDown) nor takes the focus. Its moves, its release and a double
    click follow it there (FBarGesture). }
  FBarGesture := False;
  if Button = mbLeft then
  begin
    bar := TitleBarHost;
    if (bar <> nil) and IsBackgroundAt(X, Y) then
    begin
      FBarGesture := True;
      bp := PointIn(bar, X, Y);
      TTyHandOffAccess(bar).MouseDown(Button, Shift, bp.X, bp.Y);
      Exit;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y);
  { A middle press only remembers its tab; the release closes (see MouseUp). Not at design
    time, for the reason a click on the close glyph does not close there. }
  if (Button = mbMiddle) and not (csDesigning in ComponentState) then
    FMiddleTab := IndexOfTabAt(X, Y);
  { A design-time press only ever reaches us through the CM_DESIGNHITTEST pass
    (i.e. it landed on a tab): arm the gesture so every consultation until the
    release stays with the control, and capture so the moves keep flowing here
    even off the control (the designer dropped capture before delivering). }
  if (csDesigning in ComponentState) and (Button = mbLeft) then
  begin
    FDesignTabGesture := True;
    if HandleAllocated then MouseCapture := True;
  end;
  if Button = mbLeft then
  begin
    PPI  := Font.PixelsPerInch;
    if HitBandMinor(X, Y) then
    begin
      RebuildLayout(PPI);

      { Affordance arrows take priority over the header scan. Each click nudges
        the scroll by ~40 logical px (clamped inside SetHeaderScroll). }
      if FShowScrollAffordance then
      begin
        Step := MulDiv(40, PPI, 96);
        if HitRect(FScrollLeftRect, X, Y) then
        begin
          SetHeaderScroll(FHeaderScroll - Step);
          Exit;
        end;
        if HitRect(FScrollRightRect, X, Y) then
        begin
          SetHeaderScroll(FHeaderScroll + Step);
          Exit;
        end;
      end;

      { #431. The strip-end buttons, like the arrows, before the tabs. The all-tabs button
        opens its menu on the press, as a drop-down does; the new-tab button acts on the
        release over it, as a button does (MouseUp). Inert at design time. }
      case TabButtonAt(X, Y) of
        tbkAdd:
          begin
            if not (csDesigning in ComponentState) then
            begin
              FPressedButton := tbkAdd;
              FHoverButton := tbkAdd;
              Invalidate;
            end;
            Exit;
          end;
        tbkMenu:
          begin
            if not TabsMenuJustShown then ShowTabsMenu;
            Exit;
          end;
      end;

      for I := 0 to GetTabCount - 1 do
      begin
        HdrRect := HeaderRectShifted(I);
        if HitRect(HdrRect, X, Y) then     // both axes -- see IndexOfTabAt
        begin
          CloseRect := ToScreenRect(FCloseRects[I]);
          { Not at design time: closing there would delete the page behind the
            designer's back (no Modified, no undo) -- the click selects instead.
            Page management belongs to the component editor. }
          OnSlot := (FCloseRects[I].Right > FCloseRects[I].Left) and HitRect(CloseRect, X, Y)
            and not (csDesigning in ComponentState);
          { What a click on the slot DOES is the tab's state, not what the slot happens to
            be showing: a pinned tab's slot is its pin whether or not the pointer was seen
            arriving, and a pin never closes. A slot that holds only a dot (a modified tab
            where nothing closes) is not a button: the click is the tab's. }
          if OnSlot and TabState(I).Pinned then
            DoTabPinClick(I)
          else if OnSlot and GetTabClosableAt(I)
                  and CloseShown(I, I, CloseShowMode) then   { #223: a hidden button selects }
            DoCloseClick(I)
          else
          begin
            { #432: the subclass may take the click (a Ctrl+click into a selection). }
            Handled := False;
            TabClicked(I, Shift, Handled);
            if Handled then Break;
            TabIndex := I;
            { Arm a drag-reorder candidate. A plain press+release stays a click
              (FDragging never flips); only a move past the threshold reorders.
              FDragOrigin pins the start index so MouseUp can report the net move.
              Not at design time: a reorder there would change the page order
              without the designer hearing about it. }
            if not (csDesigning in ComponentState) then
            begin
              FDragTab    := I;
              FDragOrigin := I;
              FDragStartMain := MainOf(X, Y);
              FDragging   := False;
              { #429: the tab is pressed now (tdsPressed); only an owner-drawn tab shows it }
              if Assigned(FOnDrawTab) or Assigned(FOnDrawTabContent) then Invalidate;
            end;
          end;
          Break;
        end;
      end;
    end;
    try
      if TabStop and CanFocus then SetFocus;   { #143: a click focuses only a tab stop, as TTyCustomControl.MouseDown does }
    except
      { Ignore focus errors in headless/test environments }
    end;
  end;
end;

procedure TTyCustomTabStrip.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  PPI, NewHover, NewHoverClose, I, Target: Integer;
  NewHoverButton: TTyTabButtonKind;
  HdrRect, CloseRect: TRect;
  OverArrow: Boolean;
  bar: TControl;
  bp: TPoint;
  {$IFDEF LCLWin32}
  topEdge: Boolean;
  {$ENDIF}
begin
  { #433: the moves of a press handed to the title bar are the bar's -- they drag the window.
    A move with the button up ends it: the release went to a system move loop (Win32, macOS)
    and never reached the strip. }
  if FBarGesture and not (ssLeft in Shift) then FBarGesture := False;
  if FBarGesture then
  begin
    bar := TitleBarHost;
    if bar <> nil then
    begin
      bp := PointIn(bar, X, Y);
      TTyHandOffAccess(bar).MouseMove(Shift, bp.X, bp.Y);
    end;
    Exit;
  end;
  inherited MouseMove(Shift, X, Y);
  {$IFDEF LCLWin32}
  bar := TitleBarHost;
  topEdge := False;
  if (bar is TTyCustomTitleBar) and IsEnabled then
  begin
    bp := PointIn(bar, X, Y);
    topEdge := TTyTitleBarAccess(bar).OnTopEdge(bp.Y) and IsBackgroundAt(X, Y);
  end;
  TyLendCursor(Self, FBarResizeCursor, topEdge, crSizeNS);
  {$ENDIF}
  PPI  := Font.PixelsPerInch;

  { Drag-reorder gesture. While a candidate is armed and the left button is held,
    a move past the threshold flips into live reorder mode. Each subsequent move
    drops the dragged tab at the index its current X resolves to (shifted-midpoint
    rule). The subclass owns the tab data, so the live move is delegated via
    DoReorderTabs(from, to); FDragTab tracks the dragged tab's new live index.
    Skip the hover scan while dragging. }
  if (FDragTab >= 0) and (ssLeft in Shift) then
  begin
    { Travel is measured along the band's MAIN axis -- the axis the tabs are strung out on
      and therefore the only one a reorder can happen along. On a top/bottom band MainOf is
      X and this is the old `Abs(X - FDragStartX)`. }
    if (not FDragging) and
       (Abs(MainOf(X, Y) - FDragStartMain) >= TyDragThresholdPx(PPI)) then
      FDragging := True;
    if FDragging then
    begin
      { The POINT form, not TyDropIndexAt(X, ...): the midpoint rule has to follow the
        paint onto whichever axis the band runs along, and handing it an x on a side band
        would leave the drag resolving against a coordinate the paint never used. That is
        the one desync this control is most prone to -- the header and the body have come
        apart here before -- so the drag takes the same transform the paint does. }
      { ... and then no further than the pinned tabs let this one go: the order is the
        host's, and a pinned block it has built is not taken apart by a drag. }
      Target := TyPinnedDropIndex(FDragTab, TyDropIndexAtPoint(Point(X, Y), PPI));
      if (Target >= 0) and (Target <> FDragTab) then
      begin
        DoReorderTabs(FDragTab, Target); // subclass reseats its own tab data
        FDragTab := Target;
      end;
      { A live reorder drag is not a close-button hover; drop any stale highlight. }
      if FHoverClose <> -1 then
      begin
        FHoverClose := -1;
        Invalidate;
      end;
      Exit; // skip hover scan while a drag is in progress
    end;
  end;

  NewHover := -1;
  NewHoverClose := -1;
  NewHoverButton := tbkNone;
  if HitBandMinor(X, Y) then
  begin
    RebuildLayout(PPI);
    { #431: a strip-end button lights up on its own. }
    NewHoverButton := TabButtonAt(X, Y);
    { Over an affordance arrow -- or a strip-end button -- counts as no tab hover. }
    OverArrow := (FShowScrollAffordance and
      (HitRect(FScrollLeftRect, X, Y) or HitRect(FScrollRightRect, X, Y)))
      or (NewHoverButton <> tbkNone);
    if not OverArrow then
      for I := 0 to GetTabCount - 1 do
      begin
        HdrRect := HeaderRectShifted(I);
        if HitRect(HdrRect, X, Y) then     // both axes -- see IndexOfTabAt
        begin
          NewHover := I;
          { Independent slot hover: only when the pointer is inside this tab's shifted
            slot rect and a click there would act -- close the tab, or reach its pin.
            Mirrors the MouseDown hit-test so the highlight and the actual target stay
            in lockstep. }
          if FCloseRects[I].Right > FCloseRects[I].Left then
          begin
            CloseRect := ToScreenRect(FCloseRects[I]);
            if HitRect(CloseRect, X, Y)
               and (TabState(I).Pinned
                    or (GetTabClosableAt(I) and CloseShown(I, I, CloseShowMode))) then   { #223 }
              NewHoverClose := I;
          end;
          Break;
        end;
      end;
  end;
  if NewHoverClose <> FHoverClose then
  begin
    FHoverClose := NewHoverClose;
    Invalidate;
  end;
  if NewHoverButton <> FHoverButton then
  begin
    FHoverButton := NewHoverButton;
    Invalidate;
  end;
  if NewHover <> FHoverTab then
  begin
    FHoverTab := NewHover;
    Invalidate;
    {$IF LCL_FULLVERSION < 4000000}
    { Each tab has its own hint (CMHintShow), and LCL 4 asks for it again by itself when the
      pointer leaves the rect the last answer named. Before 4.0 it asks again only on reaching
      another CONTROL, so the first tab's hint stayed up over every other tab: start the hint
      over when the pointer reaches another tab. }
    if ShowHint and (Application <> nil) then
      Application.ActivateHint(Mouse.CursorPos);
    {$ENDIF}
  end;
end;

{ End any drag-reorder gesture. The reorder itself already happened live during
  MouseMove (each crossed midpoint reseated the item), so MouseUp only disarms
  the candidate so a later move without a fresh press cannot reorder. }
procedure TTyCustomTabStrip.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  FromIdx, ToIdx, MidIdx, TabsBefore: Integer;
  Pressed: TTyTabButtonKind;
  bar: TControl;
  bp: TPoint;
begin
  if FDesignTabGesture then
  begin
    FDesignTabGesture := False;
    if HandleAllocated then MouseCapture := False;
  end;
  { #433: the release of a press handed to the title bar is the bar's, and ends it. }
  if FBarGesture then
  begin
    if Button = mbLeft then FBarGesture := False;
    bar := TitleBarHost;
    if bar <> nil then
    begin
      bp := PointIn(bar, X, Y);
      TTyHandOffAccess(bar).MouseUp(Button, Shift, bp.X, bp.Y);
    end;
    Exit;
  end;
  TabsBefore := GetTabCount;
  inherited MouseUp(Button, Shift, X, Y);
  { #431: the new-tab button acts when the button comes up over it. }
  if (Button = mbLeft) and (FPressedButton <> tbkNone) then
  begin
    Pressed := FPressedButton;
    FPressedButton := tbkNone;
    Invalidate;
    if (Pressed = tbkAdd) and IsEnabled and (TabButtonAt(X, Y) = tbkAdd) then
      NewTab;
    Exit;
  end;
  { Middle-click close: the button comes up over the tab it went down on. The tab goes by
    the road its close glyph takes -- DoCloseClick, so OnTabClose can still refuse -- and
    only where that glyph would be there to click: a tab that can be closed. A pinned tab
    stays; that is what pinning it is for.

    OnMouseUp has just run (inherited). A host written before this existed may close the tab
    there itself; the tab now under the pointer is then one nobody clicked, so a release
    during which the tabs changed closes nothing more. }
  if Button = mbMiddle then
  begin
    MidIdx := FMiddleTab;
    FMiddleTab := -1;
    if FMiddleClickClose and (MidIdx >= 0) and IsEnabled and (GetTabCount = TabsBefore)
       and (IndexOfTabAt(X, Y) = MidIdx) and GetTabClosableAt(MidIdx)
       and not TabState(MidIdx).Pinned then
      DoCloseClick(MidIdx);
  end;
  { A committed reorder fires OnReorder exactly once for the whole gesture, with
    the net from (press) -> to (final) move. FDragging only flips True once the
    pointer crossed the threshold and reseated the tab, so a plain click never
    fires it; the move is real only when the final index differs from the start. }
  if FDragging and (FDragOrigin >= 0) and (FDragTab >= 0) and
     (FDragTab <> FDragOrigin) and Assigned(FOnReorder) then
  begin
    FromIdx := FDragOrigin;
    ToIdx   := FDragTab;
    FOnReorder(Self, FromIdx, ToIdx);
  end;
  { #429: a pressed tab is pressed no longer -- only an owner-drawn tab showed it }
  if (FDragTab >= 0) and (Assigned(FOnDrawTab) or Assigned(FOnDrawTabContent)) then
    Invalidate;
  FDragTab    := -1;
  FDragOrigin := -1;
  FDragging   := False;
end;

procedure TTyCustomTabStrip.MouseLeave;
begin
  inherited MouseLeave;
  {$IFDEF LCLWin32}
  TyLendCursor(Self, FBarResizeCursor, False, crDefault);
  {$ENDIF}
  { Disarm any in-flight drag so a re-entry move without a fresh press is inert.
    No OnReorder here: a reorder is only committed/announced on a clean MouseUp. }
  FDragTab    := -1;
  FDragOrigin := -1;
  FDragging   := False;
  FMiddleTab  := -1;   { a middle press that left is not a click }
  if (FHoverTab <> -1) or (FHoverClose <> -1) or (FHoverButton <> tbkNone) then
  begin
    FHoverTab   := -1;
    FHoverClose := -1;
    FHoverButton := tbkNone;   { #431 }
    Invalidate;
  end;
end;

{ Mouse wheel over the header band scrolls the overflowing strip. Mirrors
  ListBox.DoMouseWheel: bail when disabled, let a user handler consume first,
  then act only when the pointer is in the header band and the strip overflows.
  WheelDelta>0 (scroll up/back) decreases the offset; WheelDelta<0 increases it.
  SetHeaderScroll clamps to [0, TyMaxHeaderScroll]. }
function TTyCustomTabStrip.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  PPI, Step: Integer;
begin
  if not IsEnabled then Exit(False);
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then
    Exit(True);

  PPI  := Font.PixelsPerInch;
  RebuildLayout(PPI);

  Result := False;
  if HitBandMinor(MousePos.X, MousePos.Y) and FShowScrollAffordance then
  begin
    Step := MulDiv(40, PPI, 96);
    if WheelDelta > 0 then
      SetHeaderScroll(FHeaderScroll - Step)
    else
      SetHeaderScroll(FHeaderScroll + Step);
    Result := True;
  end;
end;

{ Keyboard: standard tab navigation.
  Ctrl+Tab / Ctrl+Shift+Tab cycle the selection WITH wrap; Ctrl+PageDown /
  Ctrl+PageUp step next/prev clamped at the ends; Home/End jump to first/last;
  the arrow key pointing at the next tab steps next, the other steps prev, both
  clamped (which arrow is which follows HeaderRightToLeft). Every handled key is
  consumed (Key := 0). TabIndex := routes through SetTabIndex, which clamps,
  shows the page, scrolls it into view, and fires OnChange. }
procedure TTyCustomTabStrip.KeyDown(var Key: Word; Shift: TShiftState);
var NewIndex, Cnt, Step: Integer;
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  { #431: the strip-end buttons from the keyboard -- before the tab count, since a strip with
    no tabs is exactly where the new-tab key is wanted. Ctrl+T is the browsers' new-tab key;
    Alt+Down and F4 open a drop-down everywhere on the desktop. Only while the button is
    shown: a hidden button is a choice not to offer it. }
  if (Key = VK_T) and (Shift = [ssCtrl]) and FShowAddTabButton
     and not (csDesigning in ComponentState) then
  begin
    NewTab;
    Key := 0;
    Exit;
  end;
  if FShowTabsMenuButton and
     (((Key = VK_DOWN) and (Shift = [ssAlt])) or ((Key = VK_F4) and (Shift = []))) then
  begin
    ShowTabsMenu;
    Key := 0;
    Exit;
  end;
  Cnt := GetTabCount;
  if Cnt = 0 then Exit;
  { Every branch resolves its target through NearestVisibleTab, so hidden tabs are
    skipped in one place; with none hidden it degenerates to the old ±1 arithmetic. }
  // Ctrl+Tab / Ctrl+Shift+Tab: cycle with wrap.
  if (Key = VK_TAB) and (ssCtrl in Shift) then
  begin
    if ssShift in Shift then Step := -1 else Step := 1;
    NewIndex := NearestVisibleTab(FTabIndex, Step, True);
    if NewIndex >= 0 then TabIndex := NewIndex;
    Key := 0; Exit;
  end;
  // Ctrl+PageDown / Ctrl+PageUp: next/prev, clamp.
  if (Key = VK_NEXT) and (ssCtrl in Shift) then
  begin
    TabIndex := NearestVisibleTab(FTabIndex, 1, False); Key := 0; Exit;
  end;
  if (Key = VK_PRIOR) and (ssCtrl in Shift) then
  begin
    TabIndex := NearestVisibleTab(FTabIndex, -1, False); Key := 0; Exit;
  end;
  { Step := +1 for the key that points at the NEXT tab. On a mirrored strip the next tab is
    the one to the LEFT, so the two arrows trade jobs -- this is LAYOUT direction, which the
    plan separates from text direction precisely here (§6.3.4): a text caret's Left/Right
    belong to the bidi layer and must not be flipped, a tab strip's follow the eye. Home/End
    are logical ends and Ctrl+Tab a logical cycle, so neither turns (§6.3.3); they are handled
    above and below this and deliberately not touched.

    One `Step` rather than two mirrored branches: the branches differ only by a sign, which
    §5.3 lists as the flip reviewers cannot see. }
  { Reflecting the screen's x axis cannot reverse a run that goes DOWN the page, so a
    left/right band's order never turns -- the same logical-vs-visual line §6.3.3 draws for
    Home/End. Only a top/bottom band trades its two arrows. }
  if HeaderRightToLeft and not BandIsVertical then Step := -1 else Step := 1;
  case Key of
    { Logical ends = the first/last VISIBLE tab: walk inward from just outside. With
      every tab hidden the walk returns its off-end start, which the guard drops. }
    VK_HOME:
      begin
        NewIndex := NearestVisibleTab(-1, 1, False);
        if NewIndex >= 0 then TabIndex := NewIndex;
        Key := 0;
      end;
    VK_END:
      begin
        NewIndex := NearestVisibleTab(Cnt, -1, False);
        if NewIndex < Cnt then TabIndex := NewIndex;
        Key := 0;
      end;
    VK_RIGHT:
      begin
        TabIndex := NearestVisibleTab(FTabIndex, Step, False); Key := 0;
      end;
    VK_LEFT:
      begin
        TabIndex := NearestVisibleTab(FTabIndex, -Step, False); Key := 0;
      end;
    { Up/Down step the selection only on a band whose run IS vertical. Handling them on a
      top/bottom band would swallow two keys the strip has never consumed -- a host that
      routes Up/Down to the active page's content would stop receiving them. }
    VK_UP:
      if BandIsVertical then
      begin
        TabIndex := NearestVisibleTab(FTabIndex, -1, False); Key := 0;
      end;
    VK_DOWN:
      if BandIsVertical then
      begin
        TabIndex := NearestVisibleTab(FTabIndex, 1, False); Key := 0;
      end;
  end;
end;

end.
