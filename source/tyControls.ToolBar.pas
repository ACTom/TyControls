unit tyControls.ToolBar;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, ImgList,
  LCLIntf,                      // IntersectClipRect — the per-button owner-draw clip
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Button,
  tyControls.GlyphButtons, tyControls.ImageCollection,
  tyControls.DropButtons,       // TyDropArrowHit — ONE arrow-zone hit rule for the whole library
  tyControls.Menu,              // TTyPopupMenu — the themed menu a tool button drops
  tyControls.Popover,           // TTyCustomPopover — the card a tool button drops (#296)
  tyControls.Css.Parser,        // TyOverrideWith -- Display / IconSize write StyleOverride (#234)
  tyControls.Controller;

const
  { LCL's TToolButton.cDefSeparatorWidth / cDefDividerWidth (comctrls.pp:2144-2145), in logical
    px. Setting Style to a space-holder resizes the button to these, exactly as LCL's SetStyle
    does — a separator that kept a command button's width would leave a hole in the bar. }
  TyToolSeparatorWidth = 8;
  TyToolDividerWidth   = 5;
  { #299: the arrow part of a tbsDropDown / tbsButtonDrop tool button, in logical px measured
    from the button's edge, when neither the bar's DropDownWidth nor the token
    '--toolbar-drop-arrow-width' says. }
  TyDefaultToolDropArrowWidth = 14;

type
  { LCL's TToolButtonStyle (comctrls.pp:2068), member for member AND in LCL's order.

    The NAMES are copied deliberately: an .lfm stores an enum by identifier, so `Style =
    tbsDropDown` copied out of an LCL form only reads back here if the identifier matches.
    (Same call the status bar already made — TTyStatusPanelStyle is LCL's psText/psOwnerDraw
    verbatim.) The cost is that a unit which uses BOTH `ComCtrls` and this one gets LCL's
    TToolButtonStyle members shadowed by these; qualify (`tyControls.ToolBar.tbsButton`) if a
    form really needs both.

    All six are BUILT. TToolButton.Marked and TToolButton.Indeterminate are stored and then read
    by NOTHING in LCL's own Paint; here they are drawn (#449, VCL's meaning: see the
    properties). TToolButton.MenuItem is absent, but only for scope: it copies caption/enabled/
    image/checked off a TMenuItem and pops it, which is a second menu model on top of
    DropdownMenu. }
  TTyToolButtonStyle = (
    tbsButton,      // plain command button: a click fires OnClick
    tbsCheck,       // toggle: a click flips Down; groupable (see Grouped)
    tbsDropDown,    // SPLIT: main area + a right-hand arrow zone with its own hit test
    tbsSeparator,   // space holder: takes room, draws nothing
    tbsDivider,     // space holder with a vertical rule
    tbsButtonDrop   // button with an ATTACHED arrow: any click drops the menu, no split
  );

  TTyCustomToolBar = class;
  TTyToolBar = class;

  TTyCustomToolSeparator = class(TTyCustomControl)
  protected
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  { TTyToolSeparator publishes TTyCustomToolSeparator's properties; everything lives in TTyCustomToolSeparator. }
  TTyToolSeparator = class(TTyCustomToolSeparator)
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
    property Align;
  end;

  { LCL's TToolButton (comctrls.pp:2103) — the toolbar's own button class.

    It lives in THIS unit, next to the bar, for the same reason LCL puts TToolButton next to
    TToolBar: three of its properties are defined RELATIVE TO THE BAR and cannot be honoured
    from outside it. `Grouped` means "one of the run of adjacent grouped check buttons on my
    bar"; `Wrap` means "the bar's row breaks after me"; `Index` is a position in the bar's
    button list. A separate unit would have had to reach back into the bar anyway, and the bar
    would not have been able to see the button at all (a cycle).

    It descends from TTyGlyphButtonBase, so the icon plumbing (Images/ImageName/IconFont/
    GlyphName/GlyphSize/ShowCaption/Spacing) is inherited rather than restated, and the bar's
    existing lend-Images / adopt-ShowCaptions machinery reaches it with no new code.

    NOT from TTySpeedButton, deliberately — see Grouped. }
  TTyCustomToolButton = class(TTyGlyphButtonBase, ITyPopoverObserver, ITyComponentReferrer,
    ITyActionCheckable)
  private
    FStyle: TTyToolButtonStyle;
    { #449. VCL's TToolButton.Marked / Indeterminate. }
    FMarked: Boolean;
    FIndeterminate: Boolean;
    { #296. The popover dropped instead of a menu, not owned; and whether it was up when the
      left button went down -- the press that closes it must not open it again. }
    FDropdownPopover: TTyCustomPopover;
    FPopoverUpAtDown: Boolean;
    { True while Alt+Down runs the click router as a click in the drop zone (KeyDown). }
    FKeyArrow: Boolean;
    FGrouped: Boolean;
    FAllowAllUp: Boolean;
    FWrap: Boolean;
    FDropdownMenu: TTyPopupMenu;
    FOnArrowClick: TNotifyEvent;
    { True once anything has WRITTEN GlyphLayout on this button (the .lfm reader and host
      code both come through the setter). The bar's List adoption then leaves it alone
      forever — the exact FShowCaptionExplicit contract, restated here because the base's
      flag is private to its unit and List did not exist when it was built. }
    FGlyphLayoutExplicit: Boolean;
    { The WIDTH FLOOR bookkeeping — the FLentImages pattern, in width space. When the bar's
      ButtonWidth widens this button, FBarLentWidth records what the bar imposed and
      FBarNaturalWidth what the host had; a Width still equal to the lent value is ours to
      re-derive from (so lowering ButtonWidth restores the host's width), anything else is
      the host having written Width meanwhile and is the new natural value. 0 = nothing lent.
      #228: the button's own content floor is a lend of the same kind (a caption switched
      on widens a tool of a fixed width, and switched off lets it come back), and
      FBarNaturalWidth is kept on every pass, lent or not -- see BarNaturalWidth. }
    FBarLentWidth: Integer;
    FBarNaturalWidth: Integer;
    { Device-x of the last left mouse-down (-1 = none). LCL synthesises Click AFTER MouseUp,
      so the arrow-vs-main decision is made from the DOWN position and applied in Click —
      exactly as TTyDropDownButton does it. }
    FDownX: Integer;
    { Test-visible record of the last CheckMenuDropdown: would it have popped a menu? }
    FRequestedPopup: Boolean;
    { True while the GROUP is releasing this button, so the AllowAllUp guard in SetDown —
      which exists to stop the USER un-pressing the only down radio — does not also block the
      group's own bookkeeping. (TTySpeedButton carries the same guard for the same reason.) }
    FInGroupUpdate: Boolean;
    procedure SetStyle(AValue: TTyToolButtonStyle);
    procedure SetMarked(AValue: Boolean);
    procedure SetIndeterminate(AValue: Boolean);
    { #449. The marked look's fill, over the box inside the border, before the content. }
    procedure PaintMarked(APainter: TTyPainter; const AStyle: TTyStyleSet);
    { #449. The content as DrawContent draws it, with no indeterminate fade. }
    procedure DrawContentParts(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet);
    { #296 / #449 review. The pressed background of a tbsDropDown's arrow zone while its popover
      is up -- background, so DrawContent lays it before the content and outside the fade. }
    procedure PaintPressedArrowZone(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet);
    procedure SetGrouped(AValue: Boolean);
    procedure SetAllowAllUp(AValue: Boolean);
    procedure SetWrap(AValue: Boolean);
    procedure SetDropdownMenu(AValue: TTyPopupMenu);
    procedure SetDropdownPopover(AValue: TTyCustomPopover);
    { #296. DropdownPopover is up for this button (its ShownFor). }
    function PopoverDropped: Boolean;
    function GetIndex: Integer;
    function GetToolBar: TTyCustomToolBar;
    { Release this button without consulting AllowAllUp — the group's own bookkeeping.
      LCL writes CurButton.FDown directly for the same reason (toolbutton.inc:645). }
    procedure ForceUp;
    { Ask the host bar to re-run its layout (a Wrap or a Style change moves the rows). }
    procedure RequestBarRelayout;
    { True iff device-x AX is in the arrow zone. tbsDropDown only — every other style is one
      hit zone, which is what makes the split a property of the STYLE and not of the geometry. }
    function IsInArrowZone(AX: Integer): Boolean;
    { The arrow part's LOGICAL width — the ONE place the bar's DropDownWidth and the theme's
      '--toolbar-drop-arrow-width' are arbitrated, so the hit test, the paint and the preferred
      width cannot disagree about how wide the part is. Bar's DropDownWidth > 0 pins it; 0 (or
      no bar) follows the token — the ImagesWidth precedent from the tab strip. }
    function DropArrowLogicalWidth: Integer;
    { #299. THE split of a tbsDropDown / tbsButtonDrop, the one routine the paint, the hit test,
      the pressed look, GlyphArea and the preferred width read. For a button AWidth device px
      wide at APPI whose left / right padding are APadL / APadR device px: AArrow is the arrow
      part's x span -- the trailing ArrowZoneWidth px measured from the button's EDGE (its
      border box, the trailing padding inside it, not added to it) -- and AMain the main part's
      CONTENT span, between the leading padding and the arrow part's inner edge less the
      trailing padding, so the main part keeps the padding on both its sides. Right to left the
      two are reflected once (TyMirrorRectX): the arrow part is the leading px. False (and
      AMain the whole content span) for another style, or when the arrow part leaves the main
      part no room. Only the x of the rects means anything. }
    function SplitParts(AWidth, APPI, APadL, APadR: Integer; out AArrow, AMain: TRect): Boolean;
    { The width the HOST owns, with the bar's imposed floor peeled off: Width, unless Width
      still equals what the bar lent (then the remembered natural width). See FBarLentWidth. }
    function BarNaturalWidth: Integer;
    { Record what the bar is about to SetBounds: AImposed <> natural marks a lend, equality
      clears it. Called by the bar (private is unit-wide) right before it applies the floor. }
    procedure RecordBarImposedWidth(AImposed: Integer);
    { Container DEFAULT for GlyphLayout (the bar's List pushes glLeft/glTop through here).
      A no-op once the host wrote GlyphLayout itself — AdoptShowCaption's contract. }
    procedure AdoptGlyphLayout(AValue: TTyGlyphLayout);
  protected
    { Marks FGlyphLayoutExplicit BEFORE the no-change early-exit (writing the value the bar
      happens to have pushed is still the host claiming the property), then defers to the
      base. The claim rule is TTyGlyphButtonBase.SetShowCaption's, for the same reason. }
    procedure SetGlyphLayout(AValue: TTyGlyphLayout); override;
    { 'TyToolSeparator' for the two space-holder styles, the inherited 'TyButton' otherwise.
      The key follows the STYLE because the ink does: a tbsDivider draws the standalone
      TTyToolSeparator's rule, and giving it a key of its own would let a skin dim one and not
      the other — two spellings of one divider that a theme author must remember to keep in
      step. A command tool button keeps 'TyButton' (it IS a push button) and gets its flat
      toolbar look from the 'ghost' StyleClass the bar hands it when Flat is on, which is the
      one lever LCL's Flat pulls too. }
    function GetStyleTypeKey: string; override;
    { The arrow part in DEVICE px at APPI, 0 for a style that has none. The LOGICAL width is
      DropArrowLogicalWidth's arbitration: '--toolbar-drop-arrow-width' (#299: a tool button's
      own, narrower than the '--drop-arrow-width' a menu button, a drop-down button and a combo
      box reserve) unless the host bar pinned TTyToolBar.DropDownWidth — LCL puts that property
      on the TOOLBAR, and here 0 keeps the token in charge, exactly as the tab strip's
      ImagesWidth does. }
    function ArrowZoneWidth(APPI: Integer): Integer;
    { The space-holder's logical width (0 for a real button) — the value SetStyle applies and
      CalculatePreferredSize reports, from one place so they cannot disagree. }
    function SpaceHolderWidth: Integer;
    { Main part + arrow part (SplitParts), then the inherited glyph/caption draw in the main
      part and a chevron centred in the arrow part. tbsDropDown additionally gets the 1px
      divider at the arrow part's inner edge that says where the second hit zone starts;
      tbsButtonDrop does NOT (LCL: "not separated from each other"). }
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); override;
    { #295. The main part's content box of a tbsDropDown / tbsButtonDrop (SplitParts, #299):
      where the glyph, the caption and the colour bar are laid out. DrawContent draws them in
      exactly this rect, so a bar is centred under its glyph and not under the whole button. }
    function GlyphArea(const AContentBox: TRect; APPI: Integer): TRect; override;
    { Substitute the bar's HotImages / DisabledImages for the bar's Images when this tool is
      hovered / disabled. A SWAP of the list only, into the same slot, so the base's contract
      (a different picture, never a different presence or size) holds by construction rather
      than by discipline. Declines, leaving the normal icon, unless ALL of: the bar exists,
      this tool is drawing the bar's OWN list (a tool that brought its own is not something
      the bar's alternates describe), an alternate is assigned, and the alternate really has
      an item for this tool -- by NAME when the tool has one and the alternate has names
      (a TTyVirtualImageList), else by the INDEX the tool draws when the alternate has that
      many items. A named tool on a named alternate that lacks the name gets no alternate:
      falling back to the index there would draw some other icon. LCL blanks the icon when
      HotImages is shorter than Images; here a missing item simply means "no alternate". }
    function GetGlyphSource(AStates: TTyStateSet): TTyGlyphSource; override;
    { A space holder is its fixed width and asks for no caption room; the two arrow styles add
      the zone DrawContent carves off, or AutoSize (and the size FLOOR that rides on it) would
      report a fit while the chevron ate the caption. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { A space holder stacks no ink, so it must not push the bar's rows taller than the tools. }
    function MeasureContentHeight(APPI: Integer): Integer; override;
    { Grouping belongs here and not only in Click: `Btn.Down := True` from code is an ordinary
      way to preselect a radio, and LCL routes the same way (SetDown -> uncheck the group). }
    procedure SetDown(AValue: Boolean); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { #296. Alt+Down drops (or, while it is up, closes) what a tbsDropDown / tbsButtonDrop drops,
      as on a combo box. Space and Enter stay the button's click. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { #296. A tbsButtonDrop is drawn pressed (:active) while its DropdownPopover is up; a
      tbsDropDown only in its arrow zone (DrawContent). #449: an Indeterminate button is never
      drawn down (:selected), whatever Down says. }
    function CurrentStates: TTyStateSet; override;
    { #449: ITyActionCheckable -- a linked action's Checked is Down, as LCL's and VCL's
      TToolButtonActionLink: on every style but the two space holders, and with no condition
      on the group. TTySpeedButton links only when GroupIndex <> 0 and AllowAllUp, because a
      speed button outside a group cannot stay down and one in a group without AllowAllUp
      cannot come up; a tool button's Down is a resting state on every style, and a grouped
      tbsCheck that the action would release is refused by its group (SetDown), as a release
      from code is. The tool button has no GroupIndex (Grouped is its grouping model). }
    function ActionCheckable: Boolean;
    function GetActionChecked: Boolean;
    procedure SetActionChecked(AValue: Boolean);
    function HasActionGroupIndex: Boolean;
    function GetActionGroupIndex: Integer;
    procedure SetActionGroupIndex(AValue: Integer);
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    { #296. Put DropdownPopover up for this button: DropdownPopover.ShowFor(Self), once the
      button has a window -- the seam CheckMenuDropdown has, so a headless caller learns the
      decision with nothing popped on a screen. Override to place it some other way. }
    procedure ShowDropdownPopover; virtual;
    { The ordinary click, once Click has routed a press to it: the inherited Click (the form's
      ModalResult, OnClick, the action). Click calls it for a press on the main area (a
      tbsCheck has flipped Down by then) and, after the drop, for any press on a
      tbsButtonDrop; never for the arrow zone. Virtual: a descendant that acts on a click
      before OnClick and the action runs -- the colour tool button applies its colour --
      overrides it; one that does not call inherited swallows OnClick and the action. }
    procedure PrimaryClick; virtual;
    { #296. ITyPopoverObserver: repaint when DropdownPopover goes up or down; and a press on
      this button (a drop-down style) is the button's to answer, not a click outside. }
    procedure PopoverShowingChanged(APopover: TTyCustomPopover);
    function PopoverPressAnchor(APopover: TTyCustomPopover): TControl;
    { #296. ITyComponentReferrer: True for the DropdownPopover and the DropdownMenu this
      button holds (TyDropFreeNotificationLink asks before it cuts a link). }
    function RefersTo(AComponent: TComponent): Boolean;
    { The space-holder paint. Its own path rather than a branch inside the button's, because a
      separator has no frame, no padding, no content box and no badge. }
    procedure RenderSpaceHolder(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The click router. tbsSeparator/tbsDivider swallow it (LCL's CMHitTest declines the hit);
      tbsCheck flips Down first; tbsButtonDrop drops the menu; a click that STARTED in a
      tbsDropDown's arrow zone drops the menu or — only when there is no menu — fires
      OnArrowClick, and never the primary OnClick. }
    procedure Click; override;
    { Fires OnArrowClick. Public and virtual, as LCL's is. }
    procedure ArrowClick; virtual;
    { Pop DropdownMenu if there is one. Returns True iff a menu WOULD be shown, so a headless
      caller learns the decision without a window (the real PopUp is behind HandleAllocated,
      the same seam TTyDropDownButton.DoDropDown uses).
      DIVERGENCE: LCL also requires DropdownMenu.AutoPopup and accepts a MenuItem instead
      (toolbutton.inc:892). Neither applies here — the library's two other drop-down buttons
      ignore AutoPopup as well, so "a menu that is assigned is a menu that drops" is one rule
      across all three. }
    function CheckMenuDropdown: Boolean; virtual;
    { #296. Drop what the arrow drops: DropdownMenu if there is one (CheckMenuDropdown), else
      DropdownPopover (ShowDropdownPopover). True iff something was dropped -- False sends an
      arrow click on to OnArrowClick. Like CheckMenuDropdown, a headless caller gets the
      decision without anything on screen. }
    function CheckDropdown: Boolean; virtual;
    { LCL's signature (toolbutton.inc:478). True iff (X, Y) is inside the arrow zone — which
      only a tbsDropDown has. Routed through TyDropArrowHit, the SAME pure rule
      TTyDropDownButton hit-tests with, so the two controls cannot disagree about where an
      arrow zone begins. }
    function PointInArrow(const X, Y: Integer): Boolean;
    { Test seam: run the drop-down decision as an arrow click would, with no GUI PopUp. }
    procedure DropDownForTest;
    { The [AStart..AEnd] span of the group this button belongs to, in the host bar's Buttons[]
      index space. False (and -1/-1) unless it is a GROUPED tbsCheck on a bar — LCL's
      GetGroupBounds contract, and the same three conditions. }
    function GetGroupBounds(out AStart, AEnd: Integer): Boolean;
    { True when the whole group may be up: trivially so when this button is not grouped, and
      otherwise only if SOME member of the group has AllowAllUp (LCL's GroupAllUpAllowed). }
    function GroupAllUpAllowed: Boolean;
    { True after a CheckMenuDropdown that had a menu to pop. }
    property RequestedPopup: Boolean read FRequestedPopup;
    { Position in the host bar's Buttons[] list, or -1 when this button is not on a bar.
      LCL publishes the same read-only property. }
    property Index: Integer read GetIndex;
    { The bar this button sits on, or nil. }
    property ToolBar: TTyCustomToolBar read GetToolBar;
    { A tool button never takes focus — the point of a toolbar is that clicking it leaves the
      caret where it was. Same call TTySpeedButton makes, and the declared default has to
      agree with the constructor or the streamer writes TabStop into every .lfm. }
    property TabStop default False;
    { Re-declared for its STORAGE, not its meaning: the host bar's List pushes a layout onto
      every tool that never chose one (AdoptGlyphLayout), so an ADOPTED layout must not
      stream — reloading would turn it into an explicit choice and List could never move the
      button again. `stored FGlyphLayoutExplicit` is ShowCaption's exact arrangement, and
      `nodefault` removes the base's `default glLeft` for the same reason ShowCaption carries
      no default: an EXPLICIT glLeft written on a List=False bar must survive the round trip,
      and a default directive would suppress writing exactly that case. }
    property GlyphLayout stored FGlyphLayoutExplicit nodefault;
    { Which of the six kinds this button is. Changing it to a space holder resizes the button
      to TyToolSeparatorWidth / TyToolDividerWidth, as LCL's SetStyle does. }
    property Style: TTyToolButtonStyle read FStyle write SetStyle default tbsButton;
    { LCL's ADJACENCY grouping: this button forms an exclusive (radio) set with the run of
      NEIGHBOURING buttons on the same bar that are also Grouped and are tbsCheck — space
      holders inside the run do not break it, anything else does. Pressing one releases the
      others; AllowAllUp lets the whole run go up.

      This is the ONE grouping model on this class. GroupIndex — the numbered model — is
      deliberately NOT published here even though a sibling control has it: they answer the
      same question two ways, and a class carrying both would let a host set a GroupIndex that
      the adjacency rule ignores. TTySpeedButton keeps GroupIndex and is the control to reach
      for when groups must be numbered rather than adjacent; the two are exactly
      inter-translatable (give each maximal Grouped run its own GroupIndex). }
    property Grouped: Boolean read FGrouped write SetGrouped default False;
    { Lets a click on the pressed member of a group release it, leaving the whole group up.
      Setting it re-evaluates the group, as TTySpeedButton's does: turning it OFF on a group
      that is currently all-up would otherwise leave an exclusive group with nothing selected
      until the user happened to click. }
    property AllowAllUp: Boolean read FAllowAllUp write SetAllowAllUp default False;
    { LCL's TRAILING row break: the bar's row ends AFTER this button, and the NEXT one starts a
      new row. Kept trailing on purpose so a ported .lfm means what it says; the bar converts
      it to the layout solver's LEADING flag with the documented one-liner
      `breakBefore[i] := (i > 0) and wrapAfter[i-1]` (see TyToolbarLayout, and
      TyToolWrapToBreakBefore below, which is that line as a function).

      TWO DIVERGENCES, both in the bar's favour and both pinned by tests:
      * LCL reads Wrap ONLY when TToolBar.Wrapable is False (toolbar.inc:1003). Here it is
        honoured in BOTH modes — a division the host asked for in so many words is not a
        surprise, and refusing it would put the feature out of reach of the default bar
        (Wrapable defaults to True).
      * Wrap on the LAST button does nothing here. LCL still bumps its FRowCount for it and
        ends up reporting a row with nothing on it, which the bar would then be sized for.
      Wrap on an INVISIBLE button also does nothing: an invisible tool is not laid out, so it
      has no row to end. And it does nothing on a TTyToolBarEx in overflow mode
      (Wrapable = False there), which by construction has exactly one row. }
    property Wrap: Boolean read FWrap write SetWrap default False;
    { The themed menu dropped by a tbsDropDown's arrow zone or by any click on a tbsButtonDrop.
      TTyPopupMenu rather than LCL's TPopupMenu — it IS a TPopupMenu descendant, so this is a
      narrowing and not a different concept, and it is what the library's other two drop-down
      buttons take. FreeNotification-tracked. }
    property DropdownMenu: TTyPopupMenu read FDropdownMenu write SetDropdownMenu;
    { Fired by a click in a tbsDropDown's arrow zone — but only when no DropdownMenu was
      dropped, exactly as LCL suppresses it (toolbutton.inc:170-179): the event is the
      ALTERNATIVE to a menu, not a hook in front of it. If you need to run code BEFORE the
      menu pops (to build it, say), TTyDropDownButton.OnDropDown is that hook. }
    property OnArrowClick: TNotifyEvent read FOnArrowClick write FOnArrowClick;
    { #296. A popover dropped by a tbsDropDown's arrow zone or by any click on a tbsButtonDrop,
      when there is no DropdownMenu (a menu still comes first; with neither, OnArrowClick
      fires). It is shown for the button (ShowFor) with its own Placement -- ppBottomLeft with
      ShowArrow off reads as a drop-down. A press on the button while it is up closes it and
      does not open it again; Alt+Down toggles it from the keyboard. While it is up the button
      is drawn pressed (a tbsDropDown in its arrow zone). Not owned: FreeNotification-tracked
      both ways, and the popover's OnShow / OnHide stay the host's. A tbsButton ignores it. }
    property DropdownPopover: TTyCustomPopover read FDropdownPopover write SetDropdownPopover;
    { #449. VCL's TToolButton.Marked: a highlight the application puts on the button to draw
      the eye to it. Drawn as the token '--toolbar-marked-background' (the theme's selection
      colour by default) laid over the box inside the border, under the glyph and caption, in
      every state but disabled; the hover and pressed looks still show through it. Changes
      nothing else: the button clicks, groups and drops as before. }
    property Marked: Boolean read FMarked write SetMarked default False;
    { #449. VCL's TToolButton.Indeterminate: the button shows a mixed state, neither up nor
      down -- "Bold" over a selection that is partly bold. Setting it True sets Down False
      first, as VCL's does. While it is True the button is never drawn down, and its glyph,
      caption and arrow are drawn at the token '--toolbar-indeterminate-opacity' (the theme's
      disabled opacity by default) over its own background. It stays enabled: it hovers,
      presses and clicks; the application clears it, as in VCL (a click does not). }
    property Indeterminate: Boolean read FIndeterminate write SetIndeterminate default False;
  end;

  { TTyToolButton publishes TTyCustomToolButton's properties; everything lives in TTyCustomToolButton. }
  TTyToolButton = class(TTyCustomToolButton)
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
    property AnimationsEnabled;
    property Default;
    property Cancel;
    { The resting pressed state, from TTyCustomButton: on a tbsCheck it is the CHECKED state a
      click flips (and that the group keeps exclusive), where on the other styles it is just the
      ':selected' look. }
    property Down;
    property ModalResult;
    property Alignment;
    property ShowAccelChar;
    property ShowBadge;
    property BadgeValue;
    property BadgePosition;
    property OnBadgeDisplay;
    property Caption;
    property Align;
    property Anchors;
    property IconFont;
    property GlyphName;
    property GlyphKind;
    property GlyphSize;
    property GlyphColor;
    property Images;
    property ImageName;
    property GlyphLayout;
    property Spacing;
    property ShowCaption;
    property Style;
    property Grouped;
    property AllowAllUp;
    property Wrap;
    property ImageIndex;
    property DropdownMenu;
    property OnArrowClick;
    property ShowColorBar;
    property ColorBarColor;
    property DropdownPopover;
    property Marked;
    property Indeterminate;
  end;

  { LCL's TToolBarOnPaintButton (comctrls.pp:2253), member for member: the button, and the
    themed STATE as the same integer LCL passes (1 normal / 2 hot / 3 pressed / 4 disabled /
    5 checked / 6 checked-hot — TyToolButtonPaintState below is that table as a function).
    The canvas is NOT a parameter because LCL's is not, and here — unlike the combo rows,
    which are painted by a different control — Sender.Canvas IS the surface the handler must
    use, so the LCL-ported handler works unchanged. }
  TTyToolBarOnPaintButton = procedure(Sender: TTyCustomToolButton; AState: Integer) of object;

  { #234. How a bar shows its tools: the word of the token --toolbar-display, and the value
    of the Display property that writes it. tbdTheme is "nothing said here". As the
    property's value: this bar's own StyleOverride does not set the token. As the display in
    force (DisplayInForce): no layer sets it, and ShowCaptions and List decide as they did
    before there was a token. }
  TTyToolBarDisplay = (tbdTheme, tbdIconOnly, tbdTextOnly, tbdTextBesideIcon, tbdTextUnderIcon);

  { What the bar remembers about a button it laid out wider than the button was: the width
    the button had (Natural) and the width its content needed (Lent). See
    TTyCustomToolBar.ContentFlooredWidth. }
  TTyToolWidthLend = record
    Ctl: TControl;
    Natural, Lent: Integer;
  end;

  TTyCustomToolBar = class(TTyCustomControl, ITyChromeHost, ITyGlyphSizeHost,
    ITyGlyphDisplayHost)
  private
    FButtonHeight: Integer;
    FButtonHeightExplicit: Boolean;
    FButtonWidth: Integer;
    FButtonWidthExplicit: Boolean;
    FButtonSpacing: Integer;
    FDropDownWidth: Integer;
    FIndent: Integer;
    FList: Boolean;
    FWrapable: Boolean;
    FShowCaptions: Boolean;
    FFlat: Boolean;
    FOnPaintButton: TTyToolBarOnPaintButton;
    FImages: TCustomImageList;
    { The collection this bar last LENT to its tools. A tool still holding it is one we
      handed it to, so we may re-point or take it back; anything else is the host's own
      choice and is left alone. Nil'd with FImages in Notification — a freed collection's
      address can be re-used, and a stale marker would make us adopt a stranger's. }
    FLentImages: TCustomImageList;
    { Per-state ALTERNATES for FImages, looked up by the SAME ImageName. Deliberately NOT
      lent to the tools the way FImages is: lending exists so a tool can own its icon
      source, and these are the BAR's statement about the bar's own icons. A tool asks for
      them at paint time (TTyToolButton.GetGlyphSource) and only when it is drawing FImages. }
    FHotImages: TCustomImageList;
    FDisabledImages: TCustomImageList;
    { The alternates' own change notification (#308). Images needs none here: every tool it is
      lent to watches it itself. }
    FHotLink, FDisabledLink: TChangeLink;
    FInLayout: Boolean;
    { #231: the icon size last told to the tools (HostGlyphSize), so that a change -- the
      theme, the controller's or this bar's own StyleOverride -- is noticed and passed on. }
    FSeenGlyphSize: Integer;
    { #234: the display the tools were last told (DisplayInForce), noticed the same way. }
    FSeenDisplay: TTyToolBarDisplay;
    { #228: the width bookkeeping of the buttons that are not tool buttons (those keep
      their own, FBarLentWidth / FBarNaturalWidth): one record per such child. }
    FLends: array of TTyToolWidthLend;
    function ContentFlooredWidth(ACtl: TControl): Integer;
    function GetDisplay: TTyToolBarDisplay;
    procedure SetDisplay(AValue: TTyToolBarDisplay);
    function GetIconSize: Integer;
    procedure SetIconSize(AValue: Integer);
    function GetButtonHeight: Integer;
    function GetButtonWidth: Integer;
    function GetButtonCount: Integer;
    function GetButton(AIndex: Integer): TTyCustomToolButton;
    procedure SetButtonHeight(AValue: Integer);
    procedure SetButtonWidth(AValue: Integer);
    procedure SetButtonSpacing(AValue: Integer);
    procedure SetDropDownWidth(AValue: Integer);
    procedure SetIndent(AValue: Integer);
    procedure SetList(AValue: Boolean);
    procedure SetWrapable(AValue: Boolean);
    procedure SetShowCaptions(AValue: Boolean);
    procedure SetImages(AValue: TCustomImageList);
    procedure SetHotImages(AValue: TCustomImageList);
    procedure SetDisabledImages(AValue: TCustomImageList);
    procedure InvalidateTools;   { #176: the bar and every tool, each a window of its own }
    procedure AltImagesChanged(Sender: TObject);
    procedure SetFlat(AValue: Boolean);
    procedure SetOnPaintButton(AValue: TTyToolBarOnPaintButton);
    procedure Relayout;
  protected
    { The vertical breathing room above the first row and below the last, in logical px.
      Theme-driven (--toolbar-pad-y) rather than a published property: it is chrome, and
      the fallback is 4 — byte-for-byte the value Indent used to supply here, so no
      existing bar changes height. Protected because TTyToolBarEx lays its own row out and
      must use the SAME pad, or the two bars would sit their tools at different heights. }
    function ContentPadY: Integer;
    { The PPI this bar lays its tools out at. ButtonHeight, ButtonWidth, ButtonSpacing,
      Indent and ContentPadY are all LOGICAL px; the layout multiplies each by this over 96
      before it meets a child's size, which is device px. One function because TTyToolBarEx
      lays its own row out and must scale by the same number. }
    function LayoutPPI: Integer;
    { The device-px height of the bottom hairline RenderTo strokes at APPI -- the bar's only
      painted border. Extracted from RenderTo (which is still its only caller for drawing) so
      the LAYOUT can read the same number: a tool button is a WINDOWED child, so it paints
      after the bar AND erases its whole rect to the surface colour. A row that reaches into
      this strip does not merely draw over the line, it wipes it -- which is exactly what the
      containers demo showed, the hairline surviving only in the gaps between buttons.
      Paint and layout must not each carry their own copy of this number. }
    function BottomBorderPx(APPI: Integer): Integer;
    { Protected rather than private so a test can drive the one call a relayout makes
      without needing a window handle and a live align pass. }
    procedure ApplyToButton(B: TTyCustomButton);
    { Push Images + ShowCaptions (and, to tool buttons, List's glyph layout) onto every tool
      that can draw an icon. Protected for the same reason.
      #234: where --toolbar-display names a display, the captions and the layout pushed are
      that display's, not ShowCaptions' and List's. }
    procedure ApplyToolProperties;
    { #234. The display --toolbar-display names for this bar: its own StyleOverride, then the
      theme. tbdTheme when no layer names one. }
    function DisplayInForce: TTyToolBarDisplay;
    { The width the LAYOUT gives ACtl this pass: its own (natural) width, raised to
      ButtonWidth for a real tool button (TyToolFloorWidth's rule), with the lend recorded on
      the button so lowering ButtonWidth later can find the natural width again. Protected
      because TTyToolBarEx lays its own row out and must impose the SAME floor, or the two
      bars would disagree about how wide a button is. Asking twice in a pass is harmless:
      the second answer is derived from the same remembered natural width.

      #228: a button is also raised to what it has to draw (Constraints.MinWidth), and
      that is a lend too. LCL applies a control's constraints
      only when its bounds CHANGE, so a floor that rose under an unchanged width -- captions
      switched on over icon-only tools -- left the tool as narrow as it was, its caption cut
      off; and a width the floor had pushed up never came back when the floor fell. }
    function EffectiveToolWidth(ACtl: TControl): Integer;
    { The height of a row this pass, in device px: ButtonHeight, raised to the tallest floor
      among AKids. }
    function RowHeightPx(const AKids: array of TControl): Integer;
    { Gives each button among AKids the height the row is about to have, and has one whose
      height really changed measure itself again -- BEFORE the widths of the pass are read
      (EffectiveToolWidth). A button's width floor can depend on its height: an icon nobody
      sized is as tall as its box. The button measures that floor when it is invalidated, not
      when it is resized, so a row that grew for a large icon and shrank again left its
      buttons with the wide floor of the tall row. Protected for TTyToolBarEx, like the
      width. }
    procedure SettleRowHeight(const AKids: array of TControl; ARowHeight: Integer);
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The form is read: the references Images / HotImages / DisabledImages refused in it are
      reported (TyImageListGuardLoaded). }
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure InsertControl(AControl: TControl; Index: Integer); override;
    procedure RemoveControl(AControl: TControl); override;
    { ITyChromeHost: the bottom hairline -- the bar's one painted border -- stays whole on top
      of a tool too tall for the row shift to keep off it. No frame and no corners: the bar
      draws neither. Virtual, so a descendant adds chrome of its own. }
    function ChromeFreeRect: TRect; virtual;
    procedure PaintChromeLayer(APainter: TTyPainter; const AOrigin: TPoint); virtual;
    function ChromeSignature: string; virtual;
    { #231, ITyGlyphSizeHost: the icon size of every icon button on this bar that has no
      GlyphSize of its own -- the token --toolbar-icon-size, in logical px, as this bar reads
      it (its own StyleOverride, then the theme). 0 while the token is unset: an icon is
      then sized from its button, as it always was. AFor is the button that asks; a
      descendant answers 0 for a part of its own (TTyToolBarEx, for its overflow chevron). }
    function HostGlyphSize(AFor: TControl): Integer; virtual;
    { #234, ITyGlyphDisplayHost: True while the bar shows captions only (--toolbar-display:
      text). A button with no caption to show keeps its icon; that is the button's rule
      (TTyGlyphButtonBase.CanShowGlyph), so the overflow chevron needs no exception here. }
    function HostHidesGlyph(AFor: TControl): Boolean; virtual;
    { Every repaint is where a changed --toolbar-icon-size or --toolbar-display is noticed:
      the tools measure by them, and a measurement they remember has to be taken again. }
    procedure Invalidate; override;
    { The bar's TTyToolButton children, in child order — LCL's TToolBar.ButtonCount /
      Buttons[] (comctrls.pp:2367), and the index space TTyToolButton.Index, Grouped and
      GetGroupBounds all speak in.

      Only TTyToolButtons are in it, which is LCL's rule too: its FButtons list holds nothing
      else, so a plain button, an edit or a separator CONTROL sitting between two grouped check
      buttons does not divide their group. (A tbsSeparator tool BUTTON is in the list and, per
      LCL, does not divide one either — see TyToolGroupBounds.)
      An out-of-range index answers nil rather than raising: callers here walk the list while
      a layout is moving under them. }
    property ButtonCount: Integer read GetButtonCount;
    property Buttons[AIndex: Integer]: TTyCustomToolButton read GetButton;
    { Position of AButton in Buttons[], or -1 when it is not one of ours. }
    function IndexOfButton(AButton: TTyCustomToolButton): Integer;
    { Density-aware: unset follows --control-height (classic 24 / modern 38). A host/.lfm value
      pins it (streamed only when explicitly set -- stored FButtonHeightExplicit). }
    property ButtonHeight: Integer read GetButtonHeight write SetButtonHeight stored FButtonHeightExplicit;
    { LCL's WIDTH FLOOR, not a uniform width: a real tool button (tbsButton / tbsCheck /
      tbsDropDown — LCL's exact style set, which EXCLUDES tbsButtonDrop) that is narrower
      than this is laid out at this width; one that needs more keeps its own. AutoSize
      buttons, space holders and non-TTyToolButton children are never touched — all four
      exclusions are LCL's own (toolbar.inc CalculatePosition).

      Unset (the default) means NO floor at all, which is where this deliberately leaves
      LCL: there an unset ButtonWidth is a themed ~23px floor on every button, because LCL
      derives every button's width from its content at each layout. Here a button's width is
      a DESIGNED value the .lfm owns, so a default floor would silently widen existing bars.
      LOWERING the floor restores each button's own width (the bar remembers what it lent —
      the FLentImages pattern, in width space). Same units as ButtonHeight.
      Reading it back while unset answers 0 ("no floor"). stored FButtonWidthExplicit, the
      ButtonHeight arrangement. }
    property ButtonWidth: Integer read GetButtonWidth write SetButtonWidth stored FButtonWidthExplicit;
    property ButtonSpacing: Integer read FButtonSpacing write SetButtonSpacing default 2;
    { The arrow zone of the two drop-down styles, in LOGICAL px. 0 (the default) keeps the
      theme's '--drop-arrow-width' in charge — the same token every trailing chevron in the
      library shares — and a positive value pins it for THIS bar's tool buttons: the drawn
      chevron zone, the tbsDropDown hit test and the preferred width all move together,
      because all three read the one DropArrowLogicalWidth arbitration. (The ImagesWidth
      precedent from the tab strip: 0 = follow the token, non-zero pins.)
      LCL keys the same property to both styles (tbsButtonDrop via its ButtonDropWidth
      derivation); here both styles read the same zone width, pinned by a test. Note it does
      NOT reach a TTyDropDownButton / TTyMenuButton that happens to sit on the bar — those
      are not tool buttons, and their chevron stays with the token. }
    property DropDownWidth: Integer read FDropDownWidth write SetDropDownWidth default 0;
    { Blank space at the LEADING edge of the bar, before the first tool — and nothing else.
      LCL's TToolBar.Indent (comctrls.pp:2398) means exactly that, and ours used to mean
      two more things besides: it was also the TOP pad every row started at, and the bar's
      auto-grown height was `Indent*2 + rows`. So `Indent := 24` — a perfectly ordinary LCL
      value, used to clear a logo or a leading label — silently made the bar 48 px taller
      and pushed its tools down 24 px, which is not what any LCL form that set it asked for.
      The vertical breathing room is now its own value (ContentPadY, theme token
      --toolbar-pad-y, default 4 = the old Indent default), so the two knobs move apart.

      Still differs from LCL in one respect: LCL's default is 1, ours is 4. That one is left
      alone on purpose — a `default` directive is what decides how every existing .lfm that
      OMITTED the value is read, so changing it would re-indent every toolbar already out
      there. A ported form that relied on LCL's 1 should set Indent := 1 explicitly. }
    property Indent: Integer read FIndent write SetIndent default 4;
    { LCL's List mode: True lays a tool button's icon BESIDE its caption, False stacks the
      icon ABOVE it. It reaches TTyToolButtons only (LCL's List reaches only TToolButtons —
      its FButtons list holds nothing else), through AdoptGlyphLayout: a tool whose
      GlyphLayout the host wrote itself is never touched, the AdoptShowCaption contract.

      THE DEFAULT IS INVERTED from LCL's False, and stays so: a `default` directive decides
      how every existing .lfm that omitted the value is read, so changing it would stack the
      icons of every tool bar already out there. It was inverted because a stacked glyph
      with no GlyphSize took the whole content box and left the caption nothing to be drawn
      in -- a False default would have made ShowCaptions=True paint no caption on any icon
      tool. That reason is gone (#229): such a glyph now takes what the caption's line and
      the gap leave, never under TyGlyphStackedMin, and the height floor grows the row for
      both, so List=False needs no explicit GlyphSize any more.

      A second divergence rides on the existing ShowCaption machinery: LCL honours a
      per-button ShowCaption=False only in List mode ("allow hide caption only in list
      mode"); here a per-tool ShowCaption is honoured in BOTH modes — strictly more capable,
      and the machinery predates List. }
    property List: Boolean read FList write SetList default True;
    property Wrapable: Boolean read FWrapable write SetWrapable default True;
    { LCL parity: False (the default) makes the tools ICON-ONLY, True draws their captions.
      It reaches every child that CAN draw an icon (TTyGlyphButtonBase — TTyGlyphButton /
      TTySpeedButton / TTyGlyphContainerButton) via AdoptShowCaption, which is a no-op on
      any tool whose ShowCaption the host set itself. A plain TTyButton has no glyph model
      at all and is untouched, and a glyph tool with no icon keeps its caption rather than
      painting an empty box — so the False default can never blank an existing toolbar. }
    property ShowCaptions: Boolean read FShowCaptions write SetShowCaptions default False;
    { #234. Icons, text, or both -- one setting in place of ShowCaptions and List, and the
      only way to text alone. It is a VIEW of the token --toolbar-display in this bar's own
      StyleOverride and keeps no state: tbdTextOnly writes '--toolbar-display: text',
      tbdTheme takes the declaration out, and a word written into StyleOverride by hand
      shows here. Hence `stored False`: the form file holds StyleOverride and nothing else,
      so the two cannot disagree (TTyTabCloseButton is the precedent, #226).

      tbdTheme is this bar saying nothing: the theme's --toolbar-display then decides -- one
      line in the theme or in the controller's StyleOverride switches every bar of an
      application -- and where no layer sets the token, ShowCaptions and List decide as
      before. Where the token IS set it wins over both.

      A tool whose own ShowCaption or GlyphLayout was written keeps it (the adopt contract).
      Under text only, a tool with no caption drawn keeps its icon. Beside or under reaches
      tool buttons only, as List does; whether icon and caption show reaches every icon
      button on the bar. }
    property Display: TTyToolBarDisplay read GetDisplay write SetDisplay stored False
      default tbdTheme;
    { #235. The icon size of the bar's buttons, in logical px: a view of --toolbar-icon-size
      in this bar's own StyleOverride (#231), as Display is of its token. -1 = not set
      here, the theme's size if it has one. 0 is a size of its own: this bar's icons are
      sized from their buttons, whatever the theme says. A button's own GlyphSize wins. }
    property IconSize: Integer read GetIconSize write SetIconSize stored False default -1;
    property Flat: Boolean read FFlat write SetFlat default True;
    { The image list the tools draw from: a child glyph button that has no Images of its own
      is LENT this list, so tools only need an ImageName (or an ImageIndex). A tool carrying
      its own list keeps it — the bar re-points or takes back only the reference IT lent.

      An image list, as on every control of the library (#308): a TTyVirtualImageList over an
      image collection or an icon font, or a plain LCL TImageList (by index). Until 4.0 it
      was the collection itself; a 3.x form that names one here loads with the property
      empty, and the designer says what to do. }
    property Images: TCustomImageList read FImages write SetImages;
    { Per-state ALTERNATE artwork for the tools that draw Images.

      LCL's pair (comctrls.pp: HotImages/DisabledImages) are parallel lists indexed by the
      same ImageIndex. Here a tool is looked up by its NAME when it has one and the alternate
      has names (a TTyVirtualImageList) -- the lookup that survives a host reordering one list
      and not the other -- and by the INDEX it draws otherwise, LCL's way.

      What they add, stated because it was nearly refused: a glyph of the list already takes
      the resolved TextColor where the list says so, and a skin restates that colour per
      :hover and :disabled — so per-state COLOUR needs no property here and never will. These
      exist for per-state SHAPE, the one thing a colour cannot reach: a filled icon on hover
      against an outline at rest, or disabled art that says something a wash of grey does
      not (a padlock, a slash). DisabledImages' art is drawn as it is; a disabled tool without
      one fades its normal image.

      THE OVERRIDE IS A SWAP, NEVER AN ADDITION. A tool consults these only when it is
      already drawing the bar's own Images AND the alternate really has an item for it;
      otherwise the normal icon is drawn. So a half-filled HotImages cannot blank an icon on
      hover (LCL's does), a tool carrying its OWN list is left alone, and the measured glyph
      slot — which reads the published fields, not the per-state seam — cannot move when the
      pointer arrives. Setting these without Images does nothing at all, which is the honest
      answer: there is no icon to substitute for.

      Precedence when a button is both disabled and hot: DISABLED wins (LCL orders it the
      same way, and a disabled tool is not really hovered — it just has a pointer over it). }
    property HotImages: TCustomImageList read FHotImages write SetHotImages;
    property DisabledImages: TCustomImageList read FDisabledImages write SetDisabledImages;
    property Align default alTop;
    { LCL's per-button owner draw (comctrls.pp:2416): while assigned, EVERY tool button's
      paint — all six styles, separators included, exactly as LCL routes it — is REPLACED by
      this handler; clearing it restores the themed default, so assigning it can never blank
      a bar by accident and not assigning it changes nothing. The handler draws on
      Sender.Canvas, clipped to the button, inside a SaveHandleState/RestoreHandleState
      bracket (see TTyToolButton.Paint). AState is LCL's themed-state integer
      (TyToolButtonPaintState). DIVERGENCE, recorded: LCL additionally reports states 1 and
      4 as 2 ("hot") when Flat=False — a Win32 always-raised rendering kludge that makes
      State lie about a disabled button; here AState is always the true state, and Flat
      keeps to the one lever it already pulls (the ghost StyleClass). }
    property OnPaintButton: TTyToolBarOnPaintButton read FOnPaintButton write SetOnPaintButton;
  end;

  { TTyToolBar publishes TTyCustomToolBar's properties; everything lives in TTyCustomToolBar. }
  TTyToolBar = class(TTyCustomToolBar)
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
    property ButtonHeight;
    property ButtonWidth;
    property ButtonSpacing;
    property DropDownWidth;
    property Indent;
    property List;
    property Wrapable;
    property ShowCaptions;
    property Display;
    property IconSize;
    property Flat;
    property Images;
    property HotImages;
    property DisabledImages;
    property Align;
    property Anchors;
    property OnPaintButton;
  end;

{ AIndent is the LEADING (horizontal) gap before the first tool on every row; ATopPad is the
  vertical gap above the first row. They used to be one number, so a bar could not be indented
  without also being padded — see TTyToolBar.Indent.

  ABreakBefore is a FORCED row division, parallel to AItemSizes: item i opens a new row whether
  or not it would have fitted. It is what LCL's TToolButton.Wrap needs and what the width rule
  alone can never express — a group division the width did not ask for. Same shape and same
  tolerance as TyCoolBarPack's ABreaks (tyControls.CoolBar): a SHORTER array is legal and a
  missing entry reads as False, so a caller that knows only the leading flags may pass just
  those, and an empty array means "no breaks at all".

  Two rules that are not obvious:

  * The flag is LEADING — "item i STARTS a row" — matching TyCoolBarPack. LCL's Wrap is
    TRAILING: toolbar.inc:1003 applies it in the step-to-next-position, so it moves the NEXT
    control. The mapping is `breakBefore[i] := (i > 0) and wrapAfter[i-1]`, and it is pinned by
    a test rather than left for the caller to rediscover. Leading also makes an empty row
    unrepresentable: a break on item 0 has no row above it to leave and is ignored, where LCL's
    trailing Wrap on the LAST button still bumps its FRowCount and leaves the bar a row too tall.

  * The break is honoured REGARDLESS of AWrapable. With AWrapable=False this is exactly LCL's
    behaviour (that is the only mode in which LCL reads Wrap at all); with AWrapable=True we
    additionally let an explicit break compose with the width rule, which LCL does not. Honouring
    a division the host asked for in so many words is not a surprise, and refusing it would put
    the feature out of reach of the default bar — Wrapable defaults to True here. }
function TyToolbarLayout(const AItemSizes: array of TSize; ABarWidth, AIndent, ATopPad, ASpacing, AButtonHeight: Integer; AWrapable: Boolean; out ARows: Integer): TTyRectArray; overload;
function TyToolbarLayout(const AItemSizes: array of TSize; const ABreakBefore: array of Boolean;
  ABarWidth, AIndent, ATopPad, ASpacing, AButtonHeight: Integer; AWrapable: Boolean;
  out ARows: Integer): TTyRectArray; overload;

{ THE SHIFT, as a function rather than as a line every caller re-derives: LCL's Wrap is
  TRAILING ("the row breaks after button i") and TyToolbarLayout's ABreakBefore is LEADING
  ("button i starts a row"), so

      breakBefore[i] := (i > 0) and wrapAfter[i - 1]

  Two things it deliberately cannot express, both of them LCL bugs rather than features:
  it never produces a break on item 0 (there is no item -1 to trail, and a leading break there
  would open an empty row), and it DROPS wrapAfter on the LAST item — LCL bumps its FRowCount
  for that one and reports a row with nothing on it, which is a bar one button-height too tall.
  An empty input gives an empty result. }
function TyToolWrapToBreakBefore(const AWrapAfter: array of Boolean): TBooleanDynArray;

{ LCL's TToolButton.GetGroupBounds (toolbutton.inc:807) as a pure function over the bar's
  button list: the [AStart..AEnd] span of the adjacency group containing AIndex.

  False (with AStart = AEnd = -1) unless item AIndex is itself Grouped AND tbsCheck — which is
  LCL's rule and is what makes `Grouped` inert on a plain command button rather than a lie. The
  run then extends in both directions while the neighbour is Grouped and is one of
  tbsCheck / tbsSeparator / tbsDivider: a space holder INSIDE a run of radios does not divide
  it (you may put a gap between two of them), but a command, drop-down or ungrouped button does.

  Both arrays are parallel to the button list; the shorter one governs, so a caller cannot
  read past either. Headless-testable — no bar, no window, no paint. }
function TyToolGroupBounds(const AGrouped: array of Boolean;
  const AStyles: array of TTyToolButtonStyle; AIndex: Integer;
  out AStart, AEnd: Integer): Boolean;

{ LCL's ButtonWidth rule as a pure function (toolbar.inc, CalculatePosition's row branch):
  the width item gets is its own NATURAL width, raised to AFloorPx — a FLOOR, never a cap —
  and only for the three styles LCL floors (tbsButton / tbsCheck / tbsDropDown; LCL's own
  list excludes tbsButtonDrop, mirrored here so a ported form lays out the same) and only
  when the button is not AutoSize (an AutoSize button hugs its content, LCL's exclusion
  too). AFloorPx <= 0 means no floor. Headless-testable — no bar, no window. }
function TyToolFloorWidth(ANaturalPx, AFloorPx: Integer; AStyle: TTyToolButtonStyle;
  AAutoSize: Boolean): Integer;

{ LCL's OnPaintButton State integer (the TThemedToolBar state numbers its GetButtonDrawDetail
  produces): 1 normal / 2 hot / 3 pressed / 4 disabled / 5 checked / 6 checked-hot.
  Disabled WINS over Down — LCL tests Enabled first, so a disabled checked button reports 4,
  not 5. "Pressed" only counts while the pointer is still over the button (LCL requires
  tbfPressed AND FMouseInControl both), which is also when this library sets tysActive. }
function TyToolButtonPaintState(AEnabled, ADown, APressed, AHover: Boolean): Integer;

const
  { TTyToolBar.List -> the glyph layout its tool buttons adopt. A table rather than an
    if-expression so the mapping is checkable at a glance and pinned by one assertion:
    List=True lays the icon BESIDE the caption (glLeft), False stacks it ABOVE (glTop) —
    LCL's two poles under LCL's own meaning of the flag. }
  TyToolListLayout: array[Boolean] of TTyGlyphLayout = (glTop, glLeft);

const
  { The theme metric that dims the FALLBACK rule ink (0..255). See TyToolRuleInk. }
  TyToolRuleAlphaVar = '--tool-rule-alpha';
  { Default for it, and not an arbitrary pick: the resolved text colour at 50/255 laid over
    light.tycss's --surface (#FFFFFF) lands on (211,213,216), which is --border (#D1D5DB) to
    within two levels per channel. So the fallback rule looks like the border it would have
    had if the variant had given it one — which is exactly what it is standing in for. }
  TyToolRuleGhostAlpha = 50;

{ The ink for an inset 1px tool rule: the separator's vertical line, and the tbsDropDown split
  divider.

  NOT simply AStyle.BorderColor, and that is the entire point. A bar with Flat = True — THE
  DEFAULT — hands every tool the 'ghost' variant, and ghost's whole idea is a border that keeps
  its width but shows nothing at rest: light.tycss spells it `alpha(var(--border), 0)`. A rule
  drawn in that colour is drawn in nothing, so on a default tool bar a tbsDropDown looked
  IDENTICAL to a tbsButtonDrop while behaving differently — click the body of the first and it
  runs OnClick, of the second and it opens the menu. DrawContent's own comment calls this rule
  "the visible half of the hit test"; it was not visible. (Found on a real screen: forcing
  Flat := False made both dividers appear at once.)

  So: the border's colour whenever the theme gave it ANY ink, and otherwise the resolved TEXT
  colour dimmed to AFallbackAlpha. The fallback is DERIVED FROM A THEME COLOUR, never a literal
  one, and it triggers only on a FULLY transparent border (alpha = 0 — the exact thing ghost
  states), so every skin that draws a real border stays pixel-identical.

  AFallbackAlpha comes from the theme too ('--tool-rule-alpha'), so a skin can retune the rule
  or set 0 to suppress it without a line of control code changing. The BASE LAYER defines it --
  light.tycss's :root carries it, so all seventeen built-in themes inherit it in both modes --
  and per-skin overrides are the intended way to tune the rule. TyToolRuleGhostAlpha stays as
  the fallback for a theme that drops the token entirely, and its value is the base layer's, so
  nothing moved when the token arrived.

  One alpha genuinely serves both modes: the fallback ink is the mode's own text colour over
  the mode's own chrome, so the pair swaps together. Four skins still come in thin because their
  ghost ink is a mid-luma accent they do not lift for dark, and the remedy is a per-skin value —
  which is precisely what having the token in the theme layer buys. The four, and the measured
  numbers behind that sentence, are in docs/controls/toolbar.md; they are not repeated here.

  Pure, so the decision is unit-testable without a canvas. }
function TyToolRuleInk(const AStyle: TTyStyleSet; AFallbackAlpha: Integer): TTyColor;

{ The separator/divider INK, shared by TTyToolSeparator and by a space-holder TTyToolButton so
  a skin physically cannot make the two disagree — they resolve the same 'TyToolSeparator' key
  and then run this same routine. The caller does its own BeginPaint + FillSharpBackdrop first
  (that part needs the control), and passes the already-resolved style.
  ADrawRule = False lays only the seamless backdrop, which is what a tbsSeparator is: room, and
  no ink.
  AFallbackAlpha is handed in rather than read here so this stays canvas-and-theme-free; the
  callers, which have a controller, read the metric. }
procedure TyDrawToolSeparatorInk(P: TTyPainter; AWidth, AHeight: Integer;
  const AStyle: TTyStyleSet; ADrawRule: Boolean; AFallbackAlpha: Integer);

implementation

uses
  BGRABitmap, BGRABitmapTypes,  // #449: the indeterminate fade works on the painter's layer
  tyControls.ImageDraw;   // name <-> index on any list, the wrong-class guard (#308)

{ The break-free entry point is a pure DELEGATION, not a second copy of the loop: there is one
  implementation, so "no break set lays out exactly as it did before" is true by construction
  rather than by two bodies being kept in step. Kept as an overload rather than folded into the
  new signature because every existing caller — the control below, and the tests that pin its
  arithmetic — passes no flags, and a source break for all of them buys nothing. }
function TyToolbarLayout(const AItemSizes: array of TSize; ABarWidth, AIndent, ATopPad, ASpacing, AButtonHeight: Integer; AWrapable: Boolean; out ARows: Integer): TTyRectArray;
var
  noBreaks: array of Boolean;   // nil -> Length 0 -> every entry reads as False
begin
  noBreaks := nil;
  Result := TyToolbarLayout(AItemSizes, noBreaks, ABarWidth, AIndent, ATopPad, ASpacing,
    AButtonHeight, AWrapable, ARows);
end;

function TyToolbarLayout(const AItemSizes: array of TSize; const ABreakBefore: array of Boolean;
  ABarWidth, AIndent, ATopPad, ASpacing, AButtonHeight: Integer; AWrapable: Boolean;
  out ARows: Integer): TTyRectArray;
var
  i, x, y: Integer;
  brk: Boolean;
begin
  Result := nil;
  SetLength(Result, Length(AItemSizes));
  ARows := 1;
  x := AIndent; y := ATopPad;
  for i := 0 to High(AItemSizes) do
  begin
    { A missing flag reads as False, so a short (or absent) array is legal — TyCoolBarPack's
      tolerance, and what makes the break-free overload a delegation rather than a fork. }
    brk := (i < Length(ABreakBefore)) and ABreakBefore[i];
    { `i > 0` guards BOTH rules, which is what keeps the break from opening an empty leading
      row. It also leaves the width rule byte-for-byte what it was: with brk always False this
      whole condition collapses to `AWrapable and (i > 0) and overflow` — the original, with its
      operands merely regrouped. The break is deliberately OUTSIDE the AWrapable test: see the
      interface comment for why it is honoured in both modes. }
    if (i > 0) and (brk or (AWrapable and (x + AItemSizes[i].cx > ABarWidth - AIndent))) then
    begin
      x := AIndent; Inc(y, AButtonHeight + ASpacing); Inc(ARows);
    end;
    Result[i].Left := x;
    Result[i].Top := y;
    Result[i].Right := x + AItemSizes[i].cx;
    Result[i].Bottom := y + AButtonHeight;
    Inc(x, AItemSizes[i].cx + ASpacing);
  end;
end;

function TyToolWrapToBreakBefore(const AWrapAfter: array of Boolean): TBooleanDynArray;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, Length(AWrapAfter));
  for i := 0 to High(Result) do
    Result[i] := (i > 0) and AWrapAfter[i - 1];
end;

function TyToolGroupBounds(const AGrouped: array of Boolean;
  const AStyles: array of TTyToolButtonStyle; AIndex: Integer;
  out AStart, AEnd: Integer): Boolean;
var
  n: Integer;
begin
  AStart := -1;
  AEnd := -1;
  // The SHORTER array governs: neither loop below may read past either one.
  n := Length(AGrouped);
  if Length(AStyles) < n then n := Length(AStyles);
  // LCL's three conditions, in one place: on a bar (the caller's business), Grouped, tbsCheck.
  Result := (AIndex >= 0) and (AIndex < n) and AGrouped[AIndex] and (AStyles[AIndex] = tbsCheck);
  if not Result then Exit;
  AStart := AIndex;
  AEnd := AIndex;
  while (AStart > 0) and AGrouped[AStart - 1]
    and (AStyles[AStart - 1] in [tbsCheck, tbsSeparator, tbsDivider]) do
    Dec(AStart);
  while (AEnd < n - 1) and AGrouped[AEnd + 1]
    and (AStyles[AEnd + 1] in [tbsCheck, tbsSeparator, tbsDivider]) do
    Inc(AEnd);
end;

function TyToolFloorWidth(ANaturalPx, AFloorPx: Integer; AStyle: TTyToolButtonStyle;
  AAutoSize: Boolean): Integer;
begin
  Result := ANaturalPx;
  if AAutoSize then Exit;                                        // hugs its content (LCL)
  if not (AStyle in [tbsButton, tbsCheck, tbsDropDown]) then Exit;  // LCL's exact style set
  if AFloorPx > Result then Result := AFloorPx;                  // a floor, never a cap
end;

function TyToolButtonPaintState(AEnabled, ADown, APressed, AHover: Boolean): Integer;
begin
  // The exact increments of LCL's GetButtonDrawDetail (toolbutton.inc:985+), collapsed to
  // the state numbers its TThemedElementDetails carries. Enabled is tested FIRST, so
  // disabled wins over checked; pressed needs the pointer still over the button.
  if not AEnabled then Exit(4);
  if APressed and AHover then Exit(3);
  if ADown then
  begin
    if AHover then Exit(6);
    Exit(5);
  end;
  if AHover then Exit(2);
  Result := 1;
end;

{ A 1px hairline / rule fill. Factored out because `Default(TTyFill)` is NOT usable inside
  TTyToolButton: TTyCustomButton declares a property named `Default`, which shadows the compiler
  intrinsic of that name inside every method of a descendant, and the resulting error
  ("Incompatible types: got Boolean expected TTyFill") points at the assignment rather than at
  the shadowing. One helper, so no method of that class has to know. }
function TyToolRuleFill(AColor: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := AColor;
end;

function TyToolRuleInk(const AStyle: TTyStyleSet; AFallbackAlpha: Integer): TTyColor;
begin
  // The theme gave the border ink: use it, unchanged. Every bordered skin is untouched.
  if TyAlphaOf(AStyle.BorderColor) > 0 then
    Exit(AStyle.BorderColor);
  if AFallbackAlpha < 0 then AFallbackAlpha := 0;
  if AFallbackAlpha > 255 then AFallbackAlpha := 255;
  // A fully transparent border says "no border ink at all" — so the rule has to find its own,
  // and the only other colour the variant DOES state is the text colour.
  Result := TyRGBA(TyRedOf(AStyle.TextColor), TyGreenOf(AStyle.TextColor),
    TyBlueOf(AStyle.TextColor), AFallbackAlpha);
end;

procedure TyDrawToolSeparatorInk(P: TTyPainter; AWidth, AHeight: Integer;
  const AStyle: TTyStyleSet; ADrawRule: Boolean; AFallbackAlpha: Integer);
begin
  if tpBackground in AStyle.Present then
    P.FillBackground(Rect(0, 0, AWidth, AHeight), AStyle.Background, 0);   // seamless with the bar
  if not ADrawRule then Exit;
  P.FillBackground(Rect(AWidth div 2, P.Scale(3), AWidth div 2 + 1, AHeight - P.Scale(3)),
    TyToolRuleFill(TyToolRuleInk(AStyle, AFallbackAlpha)), 0);
end;

{ TTyCustomToolSeparator }
constructor TTyCustomToolSeparator.Create(AOwner: TComponent);
begin inherited Create(AOwner); Width := 8; Height := TyDensityHeight(ActiveController, 24); end;
// Its own key, NOT the bar's. The separator draws ink the bar does not — an inset
// vertical rule — and borrowing 'TyToolBar' made that rule the SAME colour as the bar's
// own bottom hairline BY CONSTRUCTION, so a theme could not dim, thicken or suppress the
// divider while keeping the bar's edge (the classic "lighter inset divider on a bordered
// bar"). It needs background too: that fill is what keeps the separator seamless with
// the bar it sits on.
function TTyCustomToolSeparator.GetStyleTypeKey: string; begin Result := 'TyToolSeparator'; end;
procedure TTyCustomToolSeparator.Paint; begin RenderTo(Canvas, ClientRect, Font.PixelsPerInch); end;
procedure TTyCustomToolSeparator.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var P: TTyPainter; S: TTyStyleSet; W, H: Integer;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    W := ARect.Right - ARect.Left; H := ARect.Bottom - ARect.Top;
    FillSharpBackdrop(P, Rect(0, 0, W, H));   // photo through the separator on an image theme (no-op on solid)
    // The bg fill (seamless with the bar) + the inset 1px rule now live in TyDrawToolSeparatorInk,
    // which a tbsDivider TTyToolButton runs too — one routine, so the two can never drift apart.
    TyDrawToolSeparatorInk(P, W, H, S, True,
      ActiveController.Metric(TyToolRuleAlphaVar, TyToolRuleGhostAlpha));
    P.EndPaint;
  finally P.Free; end;
end;

{ ========================================================================== }
{ TTyCustomToolButton                                                        }
{ ========================================================================== }

constructor TTyCustomToolButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FStyle := tbsButton;
  FDownX := -1;
  FGlyphLayout := glLeft;
  { A tool button is the one button that must NOT take focus: the point of a tool bar is that
    a click on it leaves the caret in the editor the command acts upon. TTyButton turns TabStop
    on for push buttons, so undo it — a bar of ten tools would otherwise plant ten dead stops
    in the Tab cycle. The keyboard path is the mnemonic, not Tab. }
  TabStop := False;
  // LCL's TToolButton.GetControlClassDefaultSize (toolbutton.inc:1207) is 23 x 22. The height
  // rides the density axis because everything else in this library does; the bar overrides it
  // per row anyway, so it only decides what a button dropped OUTSIDE a bar looks like.
  Width := 23;
  Height := TyDensityHeight(ActiveController, 22);
end;

function TTyCustomToolButton.GetStyleTypeKey: string;
begin
  if FStyle in [tbsSeparator, tbsDivider] then
    Result := 'TyToolSeparator'
  else
    Result := inherited GetStyleTypeKey;   // 'TyButton'
end;

function TTyCustomToolButton.GetToolBar: TTyCustomToolBar;
begin
  if Parent is TTyCustomToolBar then
    Result := TTyCustomToolBar(Parent)
  else
    Result := nil;
end;

function TTyCustomToolButton.GetIndex: Integer;
var
  bar: TTyCustomToolBar;
begin
  bar := GetToolBar;
  if bar = nil then Exit(-1);
  Result := bar.IndexOfButton(Self);
end;

procedure TTyCustomToolButton.RequestBarRelayout;
var
  bar: TTyCustomToolBar;
begin
  if csLoading in ComponentState then Exit;
  bar := GetToolBar;
  // Relayout is private on TTyToolBar; private is UNIT-wide in Object Pascal, which is one
  // more reason this class lives here rather than in a unit of its own.
  if bar <> nil then bar.Relayout;
end;

procedure TTyCustomToolButton.SetStyle(AValue: TTyToolButtonStyle);
begin
  if FStyle = AValue then Exit;
  FStyle := AValue;
  { Order matters: the floor has to move BEFORE the width does. Constraints.MinWidth is
    clamped inside SetBounds, so assigning the 8/5px space-holder width while the old
    command-button minimum is still in force would silently keep the button wide. }
  UpdateSizeConstraints;
  { LCL's SetStyle resizes to the space-holder width (toolbutton.inc:733) — but NOT while
    streaming. Width is declared on TControl and Style on this class, so an .lfm writes Width
    FIRST: without the guard, a separator the designer had widened to 20 would be snapped back
    to 8 by its own Style line on every load, and the designed value could never survive. An
    interactive Style change still snaps, which is what makes the property usable in the IDE. }
  if (FStyle in [tbsSeparator, tbsDivider]) and not (csLoading in ComponentState) then
    Width := SpaceHolderWidth;
  Invalidate;
  RequestBarRelayout;
end;

procedure TTyCustomToolButton.SetMarked(AValue: Boolean);
begin
  if FMarked = AValue then Exit;
  FMarked := AValue;
  Invalidate;
end;

procedure TTyCustomToolButton.SetIndeterminate(AValue: Boolean);
begin
  if FIndeterminate = AValue then Exit;
  { VCL's order: the button comes up first. A grouped radio its group will not release stays
    down (SetDown's rule) and is drawn indeterminate all the same (CurrentStates). }
  if AValue then Down := False;
  FIndeterminate := AValue;
  Invalidate;
end;

{ #449: the action link, as LCL's and VCL's TToolButtonActionLink. }
function TTyCustomToolButton.ActionCheckable: Boolean;
begin
  Result := not (FStyle in [tbsSeparator, tbsDivider]);
end;

function TTyCustomToolButton.GetActionChecked: Boolean;
begin
  Result := Down;
end;

procedure TTyCustomToolButton.SetActionChecked(AValue: Boolean);
begin
  Down := AValue;   { Down does not click }
end;

function TTyCustomToolButton.HasActionGroupIndex: Boolean;
begin
  Result := False;
end;

function TTyCustomToolButton.GetActionGroupIndex: Integer;
begin
  Result := 0;
end;

procedure TTyCustomToolButton.SetActionGroupIndex(AValue: Integer);
begin
  { No GroupIndex here: Grouped is the tool button's grouping model. }
end;

procedure TTyCustomToolButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited ActionChange(Sender, CheckDefaults);
  TyApplyActionChecked(Self, Sender, CheckDefaults);
end;

function TTyCustomToolButton.SpaceHolderWidth: Integer;
begin
  case FStyle of
    tbsSeparator: Result := TyToolSeparatorWidth;
    tbsDivider:   Result := TyToolDividerWidth;
  else
    Result := 0;
  end;
end;

procedure TTyCustomToolButton.SetWrap(AValue: Boolean);
begin
  if FWrap = AValue then Exit;
  FWrap := AValue;
  RequestBarRelayout;   // the rows moved
end;

procedure TTyCustomToolButton.SetDropdownMenu(AValue: TTyPopupMenu);
begin
  if FDropdownMenu = AValue then Exit;
  if FDropdownMenu <> nil then FDropdownMenu.RemoveFreeNotification(Self);
  FDropdownMenu := AValue;
  if FDropdownMenu <> nil then FDropdownMenu.FreeNotification(Self);
  Invalidate;
end;

procedure TTyCustomToolButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FDropdownMenu) then
    FDropdownMenu := nil;
  if (Operation = opRemove) and (AComponent = FDropdownPopover) then
  begin
    FDropdownPopover := nil;
    FPopoverUpAtDown := False;
    if not (csDestroying in ComponentState) then Invalidate;   // no longer pressed
  end;
end;

destructor TTyCustomToolButton.Destroy;
begin
  // #296: the popover must not call a button that is gone.
  if FDropdownPopover <> nil then FDropdownPopover.RemoveObserver(Self);
  FDropdownPopover := nil;
  inherited Destroy;
end;

procedure TTyCustomToolButton.SetDropdownPopover(AValue: TTyCustomPopover);
var
  old: TTyCustomPopover;
begin
  if FDropdownPopover = AValue then Exit;
  old := FDropdownPopover;
  FDropdownPopover := AValue;
  FPopoverUpAtDown := False;
  if old <> nil then
  begin
    old.RemoveObserver(Self);
    { The link stays while the popover still refers to this button -- as its Target, say:
      cutting it would leave the popover holding a freed button. }
    TyDropFreeNotificationLink(old, Self);
  end;
  if FDropdownPopover <> nil then
  begin
    FDropdownPopover.FreeNotification(Self);
    FDropdownPopover.AddObserver(Self);
  end;
  Invalidate;
end;

function TTyCustomToolButton.RefersTo(AComponent: TComponent): Boolean;
begin
  Result := (AComponent <> nil)
    and ((AComponent = FDropdownPopover) or (AComponent = FDropdownMenu));
end;

function TTyCustomToolButton.PopoverDropped: Boolean;
begin
  { Up FOR THIS BUTTON: a popover shared by several buttons (or shown for another target) that
    is up for another one is not this button's to close -- a press here moves it here. }
  Result := (FDropdownPopover <> nil) and FDropdownPopover.Showing
    and (FDropdownPopover.ShownFor = Self);
end;

procedure TTyCustomToolButton.PopoverShowingChanged(APopover: TTyCustomPopover);
begin
  if (APopover = FDropdownPopover) and not (csDestroying in ComponentState) then
    Invalidate;   // pressed while it is up
end;

function TTyCustomToolButton.PopoverPressAnchor(APopover: TTyCustomPopover): TControl;
begin
  { Only for the popover this button drops, and only when a press here can close it: the
    two drop-down styles. Any other press on the button is a click outside like any other. }
  if (APopover = FDropdownPopover) and (FStyle in [tbsDropDown, tbsButtonDrop]) and IsEnabled then
    Result := Self
  else
    Result := nil;
end;

procedure TTyCustomToolButton.ShowDropdownPopover;
begin
  if FDropdownPopover = nil then Exit;
  // A popover's window needs a live one under it to place against; headless callers stop at
  // the decision (CheckDropdown's result), the way CheckMenuDropdown does.
  if HandleAllocated then
    FDropdownPopover.ShowFor(Self);
end;

function TTyCustomToolButton.CurrentStates: TTyStateSet;
begin
  Result := inherited CurrentStates;
  if tysDisabled in Result then Exit;   // disabled is all a disabled button is
  { #449: indeterminate is neither up nor down -- the :selected look Down gives is not drawn.
    Hover and pressed stay: the button still answers the pointer. }
  if FIndeterminate and (tysSelected in Result) then
  begin
    Exclude(Result, tysSelected);
    if Result * [tysHover, tysActive, tysFocused] = [] then Include(Result, tysNormal);
  end;
  // A tbsButtonDrop -- one target -- while the popover it dropped is up.
  if (FStyle = tbsButtonDrop) and PopoverDropped then
  begin
    Include(Result, tysActive);
    Exclude(Result, tysNormal);
  end;
end;

procedure TTyCustomToolButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  { Only when there is something to drop: a button with neither a menu nor a popover leaves the
    key alone, for the host's OnKeyDown, as it always did. Then exactly what a click in the
    drop zone does for this style -- the click router with the press counted as one in the
    arrow (FKeyArrow): a tbsDropDown drops (or closes) and fires nothing else, a tbsButtonDrop
    drops and fires OnClick, as its click does. }
  if (Key = VK_DOWN) and (ssAlt in Shift) and IsEnabled
     and (FStyle in [tbsDropDown, tbsButtonDrop])
     and ((FDropdownMenu <> nil) or (FDropdownPopover <> nil)) then
  begin
    Key := 0;
    FKeyArrow := True;
    try
      Click;
    finally
      FKeyArrow := False;
    end;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

{ ---- the bar's adopted defaults ------------------------------------------- }

procedure TTyCustomToolButton.SetGlyphLayout(AValue: TTyGlyphLayout);
begin
  { Mark BEFORE the base's no-change early-exit: writing the very value the bar happens to
    have adopted is still the host claiming the property, and must pin it — otherwise
    `Tool.GlyphLayout := glLeft` on a List=True bar would silently follow the bar back down
    the moment List was switched off. (SetShowCaption states the same rule.) }
  FGlyphLayoutExplicit := True;
  inherited SetGlyphLayout(AValue);
end;

procedure TTyCustomToolButton.AdoptGlyphLayout(AValue: TTyGlyphLayout);
begin
  if FGlyphLayoutExplicit then Exit;   // the host owns it; the container must not fight
  if FGlyphLayout = AValue then Exit;
  FGlyphLayout := AValue;
  { Invalidate, not a bare repaint: the layout moves the slot between the width axis and the
    height axis, and TTyButton.Invalidate is where the size floor and an AutoSize re-fit
    live (the same reason the base's SetGlyphLayout routes there). }
  Invalidate;
end;

function TTyCustomToolButton.BarNaturalWidth: Integer;
begin
  { Width still equal to what the bar lent -> the bar may re-derive from the remembered
    natural width; anything else means the HOST wrote Width since, and that write is the new
    natural value (the FLentImages equality rule). A host write that lands exactly on the
    lent value is indistinguishable and reads as still-lent — same value either way. }
  if (FBarLentWidth > 0) and (Width = FBarLentWidth) then
    Result := FBarNaturalWidth
  { #228. A width that is exactly the button's own floor, and above the width the bar last
    knew as natural: the floor rose, and LCL clamped the button up to it between two reads
    (it does as soon as the button's bounds change for any other reason -- the row growing
    taller, in the pass where a larger icon arrives). That is still the bar's to re-derive
    from; taken for the host's, the button would stay that wide after the floor fell. }
  else if (FBarNaturalWidth > 0) and (Width > FBarNaturalWidth)
          and (Width = Constraints.MinWidth) then
    Result := FBarNaturalWidth
  else
    Result := Width;
end;

procedure TTyCustomToolButton.RecordBarImposedWidth(AImposed: Integer);
var
  nat: Integer;
begin
  nat := BarNaturalWidth;
  FBarNaturalWidth := nat;   // remembered on every pass, lent or not: see BarNaturalWidth
  if AImposed <> nat then
    FBarLentWidth := AImposed
  else
    FBarLentWidth := 0;   // laying out at the natural width is not a lend
end;

{ ---- grouping ------------------------------------------------------------- }

function TTyCustomToolButton.GetGroupBounds(out AStart, AEnd: Integer): Boolean;
var
  bar: TTyCustomToolBar;
  n, i, me: Integer;
  groupFlags: array of Boolean;
  styles: array of TTyToolButtonStyle;
begin
  AStart := -1;
  AEnd := -1;
  bar := GetToolBar;
  // The three conditions are re-stated by TyToolGroupBounds for item `me`; this early exit
  // only avoids building the arrays for the overwhelmingly common ungrouped case.
  if (bar = nil) or (not FGrouped) or (FStyle <> tbsCheck) then Exit(False);
  n := bar.ButtonCount;
  SetLength(groupFlags, n);
  SetLength(styles, n);
  me := -1;
  for i := 0 to n - 1 do
  begin
    groupFlags[i] := bar.Buttons[i].Grouped;
    styles[i] := bar.Buttons[i].Style;
    if bar.Buttons[i] = Self then me := i;
  end;
  if me < 0 then Exit(False);
  Result := TyToolGroupBounds(groupFlags, styles, me, AStart, AEnd);
end;

function TTyCustomToolButton.GroupAllUpAllowed: Boolean;
var
  s, e, i: Integer;
  bar: TTyCustomToolBar;
begin
  if not GetGroupBounds(s, e) then Exit(True);   // ungrouped: nothing constrains it
  bar := GetToolBar;
  for i := s to e do
    if bar.Buttons[i].AllowAllUp then Exit(True);
  Result := False;
end;

procedure TTyCustomToolButton.ForceUp;
begin
  FInGroupUpdate := True;
  try
    Down := False;
  finally
    FInGroupUpdate := False;
  end;
end;

procedure TTyCustomToolButton.SetDown(AValue: Boolean);
var
  s, e, i: Integer;
  bar: TTyCustomToolBar;
  b: TTyCustomToolButton;
begin
  if Down = AValue then Exit;
  { The group's own bookkeeping (ForceUp) goes straight through: the guard below exists to
    stop the USER releasing the only pressed radio, not to stop the group replacing it. }
  if FInGroupUpdate then
  begin
    inherited SetDown(AValue);
    Exit;
  end;
  // LCL toolbutton.inc:632 — pressing is always allowed; RELEASING a grouped check button
  // needs the group's permission.
  if AValue or (FStyle <> tbsCheck) or GroupAllUpAllowed then
    inherited SetDown(AValue);
  if not Down then Exit;   // it went (or stayed) up: nothing to release
  if not GetGroupBounds(s, e) then Exit;
  bar := GetToolBar;
  for i := s to e do
  begin
    b := bar.Buttons[i];
    if (b <> Self) and (b <> nil) and b.Down then b.ForceUp;
  end;
end;

procedure TTyCustomToolButton.SetGrouped(AValue: Boolean);
var
  s, e, i, j: Integer;
  bar: TTyCustomToolBar;
begin
  if FGrouped = AValue then Exit;
  FGrouped := AValue;
  Invalidate;
  if csLoading in ComponentState then Exit;
  { Joining a group must leave it with at most ONE member down — LCL's SetGrouped
    (toolbutton.inc:659) does the same sweep. Without it, `Grouped := True` on two already-down
    buttons produces an exclusive group with two selections, and the next click makes it look
    as if a release were lost. }
  if not GetGroupBounds(s, e) then Exit;
  bar := GetToolBar;
  for i := s to e - 1 do
    if bar.Buttons[i].Down then
    begin
      for j := i + 1 to e do
        if bar.Buttons[j].Down then bar.Buttons[j].ForceUp;
      Break;
    end;
end;

procedure TTyCustomToolButton.SetAllowAllUp(AValue: Boolean);
var
  s, e, i: Integer;
  bar: TTyCustomToolBar;
  anyDown: Boolean;
begin
  if FAllowAllUp = AValue then Exit;
  FAllowAllUp := AValue;
  { Turning it OFF means "this group must always have exactly one member down". If none is,
    press Self — it is the button the caller was configuring, so it is the least surprising
    one to become the selection. (TTySpeedButton.SetAllowAllUp restores the same invariant;
    a raw field write left an exclusive group with nothing selected until the user clicked.) }
  if AValue then Exit;
  if not GetGroupBounds(s, e) then Exit;
  bar := GetToolBar;
  anyDown := False;
  for i := s to e do
    if bar.Buttons[i].Down then
    begin
      anyDown := True;
      Break;
    end;
  if not anyDown then Down := True;
end;

function TTyCustomToolButton.GetGlyphSource(AStates: TTyStateSet): TTyGlyphSource;
var
  bar: TTyCustomToolBar;
  alt: TCustomImageList;
  idx: Integer;
begin
  Result := inherited GetGlyphSource(AStates);
  bar := GetToolBar;
  if bar = nil then Exit;
  // Nothing to substitute FOR: a font-glyph tool, or one with no image at all.
  if (Result.Images = nil) or (Result.ImageIndex < 0) then Exit;
  // Only the bar's OWN icons have bar-provided alternates; a tool's own list is its own.
  if Result.Images <> bar.Images then Exit;
  { Disabled outranks hover: a disabled tool can still have the pointer over it, and LCL
    orders the two the same way. }
  if tysDisabled in AStates then
    alt := bar.DisabledImages
  else if tysHover in AStates then
    alt := bar.HotImages
  else
    alt := nil;
  if alt = nil then Exit;
  { An item the alternate really has, or nothing: drawing a miss would blank the icon on
    hover. By name where both sides speak names; by index otherwise (see the declaration). }
  if (Result.ImageName <> '') and (alt is TTyCustomVirtualImageList) then
    idx := TyImageIndexOfName(alt, Result.ImageName)
  else if Result.ImageIndex < TyImageCount(alt) then
    idx := Result.ImageIndex
  else
    idx := -1;
  if idx < 0 then Exit;
  Result.Images := alt;
  Result.ImageIndex := idx;
  { The disabled list IS the disabled look; it is not faded on top of that. Hot art is drawn
    as the normal image is. }
  Result.StateArt := tysDisabled in AStates;
end;

{ ---- arrow zone / drop-down ----------------------------------------------- }

function TTyCustomToolButton.DropArrowLogicalWidth: Integer;
var
  bar: TTyCustomToolBar;
begin
  bar := GetToolBar;
  if (bar <> nil) and (bar.DropDownWidth > 0) then
    Result := bar.DropDownWidth
  else
    { #299: a tool button's own metric, not '--drop-arrow-width'. That one is the width a
      menu button, a drop-down button and a combo box reserve (18 px), and on a tool button
      -- some 44 px wide with only an icon -- it left the button itself 26: the arrow looked
      like half the control and took nearly half the clicks. The button is the control and
      the arrow its accessory, so the zone is the chevron and a narrow margin. Read through
      StyleMetric: one button's StyleOverride can set it too. }
    Result := StyleMetric('--toolbar-drop-arrow-width', TyDefaultToolDropArrowWidth);
  if Result < 0 then Result := 0;
end;

function TTyCustomToolButton.ArrowZoneWidth(APPI: Integer): Integer;
begin
  if not (FStyle in [tbsDropDown, tbsButtonDrop]) then Exit(0);
  // The same 96-baseline conversion TTyMenuButton uses (and APainter.Scale IS this MulDiv),
  // over the one arbitrated logical width — hit test, paint and preferred width agree.
  Result := MulDiv(DropArrowLogicalWidth, APPI, 96);
  if Result < 0 then Result := 0;
end;

function TTyCustomToolButton.SplitParts(AWidth, APPI, APadL, APadR: Integer;
  out AArrow, AMain: TRect): Boolean;
var
  aw: Integer;
begin
  AArrow := Rect(0, 0, 0, 0);
  AMain := Rect(APadL, 0, AWidth - APadR, 0);
  aw := ArrowZoneWidth(APPI);   // 0 for a style without an arrow
  { The arrow part is measured from the EDGE; the main part keeps the leading padding and a
    trailing padding of its own before the arrow part. A button too narrow for that has no
    arrow at all: nothing drawn, nothing hit-tested as one. }
  Result := (aw > 0) and (AWidth - aw - APadR > APadL);
  if not Result then Exit;
  AArrow := Rect(AWidth - aw, 0, AWidth, 0);
  AMain := Rect(APadL, 0, AWidth - aw - APadR, 0);
  if IsRightToLeft then
  begin
    AArrow := TyMirrorRectX(AArrow, AWidth);
    AMain := TyMirrorRectX(AMain, AWidth);
  end;
end;

function TTyCustomToolButton.IsInArrowZone(AX: Integer): Boolean;
var
  ppi, cl, cr: Integer;
  arrow, main: TRect;
begin
  // tbsButtonDrop draws an arrow but is ONE hit zone (LCL: "not separated from each other"),
  // so only tbsDropDown has a zone to be inside.
  if FStyle <> tbsDropDown then Exit(False);
  { #299. SplitParts over the button's own width and padding -- the routine the paint reads
    too, so the divider a user can see is the first pixel that answers, on either side. }
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  TyButtonContentSpanX(Width, ppi, CurrentStyle, cl, cr);
  Result := SplitParts(Width, ppi, cl, Width - cr, arrow, main)
    and (AX >= arrow.Left) and (AX < arrow.Right);
end;

function TTyCustomToolButton.PointInArrow(const X, Y: Integer): Boolean;
begin
  Result := (Y >= 0) and (Y <= ClientHeight) and IsInArrowZone(X);
end;

function TTyCustomToolButton.CheckMenuDropdown: Boolean;
var
  p: TPoint;
begin
  Result := (not (csDesigning in ComponentState)) and (FDropdownMenu <> nil);
  FRequestedPopup := Result;
  if not Result then Exit;
  { #176: the menu learns what it was opened from, as LCL's TToolBar.CheckMenuDropdown tells it
    -- OnPopup read a stale PopupComponent, and the menu took its direction from it. }
  FDropdownMenu.PopupComponent := Self;
  // The themed PopUp needs a live window (ClientToScreen + a GUI form). Headless callers stop
  // after the decision above; only pop for real when mapped.
  if HandleAllocated then
  begin
    p := ClientToScreen(Point(0, Height));
    FDropdownMenu.PopUp(p.X, p.Y);
  end;
end;

procedure TTyCustomToolButton.ArrowClick;
begin
  if Assigned(FOnArrowClick) then FOnArrowClick(Self);
end;

function TTyCustomToolButton.CheckDropdown: Boolean;
begin
  Result := CheckMenuDropdown;   // a menu comes first, as it always did
  if Result then Exit;
  Result := (not (csDesigning in ComponentState)) and (FDropdownPopover <> nil);
  if Result then ShowDropdownPopover;
end;

procedure TTyCustomToolButton.DropDownForTest;
begin
  CheckDropdown;
end;

{ ---- clicking ------------------------------------------------------------- }

procedure TTyCustomToolButton.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  // Remember WHERE the press landed; the native Click that follows the mouse-up reads it to
  // route arrow-zone presses. A non-left button leaves the record cleared so it can never
  // spuriously drop. (TTyDropDownButton.MouseDown, same rule.)
  if Button = mbLeft then FDownX := X else FDownX := -1;
  { #296. Whether the popover was up when this press began. The popup window loses the
    activation before the press reaches the button; the popover holds itself up for a press
    on this button (PopoverPressAnchor), so it is still showing here, and Click closes it. }
  FPopoverUpAtDown := (Button = mbLeft) and PopoverDropped;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TTyCustomToolButton.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  // A release OUTSIDE the client suppresses the native Click that would otherwise consume
  // FDownX, so clear it here — else a later keyboard/mnemonic Click (which never sets FDownX
  // afresh) would misroute a stale arrow-zone press and swallow the primary OnClick.
  if (X < 0) or (Y < 0) or (X >= Width) or (Y >= Height) then
  begin
    FDownX := -1;
    FPopoverUpAtDown := False;   // no Click: the popover settles as after a click away
  end;
end;

procedure TTyCustomToolButton.Click;
var
  inArrow, fromMouse, wasUp: Boolean;
begin
  if not IsEnabled then Exit;
  // A space holder is not a control surface. LCL declines the hit outright (CMHitTest,
  // toolbutton.inc:557); doing it here keeps a mnemonic/keyboard Click out too.
  if FStyle in [tbsSeparator, tbsDivider] then
  begin
    FDownX := -1;
    FPopoverUpAtDown := False;
    Exit;
  end;
  // Decide from the mouse-DOWN position, then consume it: the next Click without a fresh
  // MouseDown (keyboard, mnemonic) is a primary click by definition.
  fromMouse := FDownX >= 0;
  inArrow := (fromMouse and IsInArrowZone(FDownX)) or FKeyArrow;   // #296: Alt+Down
  FDownX := -1;

  { #296. A click on a drop-down button while its popover is up closes it, and that is all it
    does there: it never opens it again. A mouse click is judged by the state at mouse-down
    (the popover may have gone down since, and the press was still meant to close it); a
    keyboard click by the state now. On a split button a press on the MAIN area closes it and
    still runs the main click below. }
  if fromMouse then wasUp := FPopoverUpAtDown else wasUp := PopoverDropped;
  FPopoverUpAtDown := False;
  if wasUp and (FDropdownPopover <> nil) and (FStyle in [tbsDropDown, tbsButtonDrop]) then
  begin
    FDropdownPopover.Hide;
    if not ((FStyle = tbsDropDown) and fromMouse and not inArrow) then Exit;
  end
  else if (FStyle = tbsButtonDrop) or ((FStyle = tbsButton) and (FDropdownMenu <> nil)) then
  { #176: a tbsButton with a DropdownMenu drops it on the whole face, as LCL's -- it dropped
    nothing. }
  begin
    // The whole face drops (LCL routes tbsButtonDrop through CheckMenuDropdown on any press).
    // The menu first, then the ordinary OnClick — the order TTyMenuButton uses, and for its
    // reason: an OnClick handler that frees the button would leave the pop dereferencing
    // freed memory if it ran last. A tbsButtonDrop drops its popover when it has no menu
    // (#296); a tbsButton drops only a menu.
    if FStyle = tbsButtonDrop then CheckDropdown else CheckMenuDropdown;
    PrimaryClick;
    Exit;
  end
  else if inArrow then
  begin
    // LCL toolbutton.inc:170-179: the arrow zone NEVER fires the primary OnClick, and
    // OnArrowClick is suppressed when a menu (or, #296, the popover) was actually shown.
    if not CheckDropdown then ArrowClick;
    Exit;
  end;

  if FStyle = tbsCheck then Down := not Down;   // SetDown releases the group
  PrimaryClick;
end;

procedure TTyCustomToolButton.PrimaryClick;
begin
  inherited Click;
end;

{ ---- measuring + painting -------------------------------------------------- }

function TTyCustomToolButton.MeasureContentHeight(APPI: Integer): Integer;
begin
  // A space holder stacks no ink. Reporting a caption line here would raise
  // Constraints.MinHeight above the bar's ButtonHeight and make every row that carries a
  // separator taller than every row that does not.
  if FStyle in [tbsSeparator, tbsDivider] then Exit(0);
  Result := inherited MeasureContentHeight(APPI);
end;

procedure TTyCustomToolButton.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  ppi: Integer;
begin
  if FStyle in [tbsSeparator, tbsDivider] then
  begin
    ppi := Font.PixelsPerInch;
    if ppi <= 0 then ppi := 96;
    PreferredWidth := MulDiv(SpaceHolderWidth, ppi, 96);
    PreferredHeight := 0;   // the height axis belongs to whoever lays out the row
    Exit;
  end;
  // Glyph slot, gap and caption come from TTyGlyphButtonBase.
  inherited CalculatePreferredSize(PreferredWidth, PreferredHeight, WithThemeSpace);
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  // #299: the arrow part is the trailing ArrowZoneWidth px from the edge and the main part
  // keeps the padding on both its sides (SplitParts), so the width is padding + content +
  // padding + the arrow part -- or AutoSize (and the size FLOOR that rides on this method)
  // would report a fit while the chevron ate the caption. 0 for the styles without an arrow.
  Inc(PreferredWidth, ArrowZoneWidth(ppi));
  if PreferredWidth < 1 then PreferredWidth := 1;
end;

{ #449. A token read as a fraction: '0.4', '.4' or '40%'. ADefault when it is missing or is
  not a number in 0..1. }
function TyToolTokenFraction(const AText: string; ADefault: Single): Single;
var
  s: string;
  v: Double;
  code: Integer;
  pct: Boolean;
begin
  Result := ADefault;
  s := Trim(AText);
  pct := (s <> '') and (s[Length(s)] = '%');
  if pct then s := Trim(Copy(s, 1, Length(s) - 1));
  if s = '' then Exit;
  Val(s, v, code);   // Val reads '.' as the separator whatever the locale says
  if code <> 0 then Exit;
  if pct then v := v / 100;
  if (v < 0) or (v > 1) then Exit;
  Result := v;
end;

{ #449. Every pixel of ALayer moved from its value in ABefore toward its value now by AFrac
  (0 = as before, 1 = as now), in premultiplied colour so a pixel whose alpha changed is not
  tinted. The two are the same size. }
procedure TyToolFadeTowards(ALayer, ABefore: TBGRABitmap; AFrac: Single);
var
  i, n: Integer;
  pa, pb: PBGRAPixel;
  t, aa, ab, ra: Single;
begin
  if (ALayer = nil) or (ABefore = nil) then Exit;
  if (ALayer.Width <> ABefore.Width) or (ALayer.Height <> ABefore.Height) then Exit;
  n := ALayer.NbPixels;
  pa := ALayer.Data;
  pb := ABefore.Data;
  t := AFrac;
  for i := 0 to n - 1 do
  begin
    if PLongWord(pa)^ <> PLongWord(pb)^ then
    begin
      aa := pa^.alpha;
      ab := pb^.alpha;
      ra := ab + (aa - ab) * t;
      if ra <= 0 then
        pa^ := BGRAPixelTransparent
      else
      begin
        pa^.red := Round((pb^.red * ab + (pa^.red * aa - pb^.red * ab) * t) / ra);
        pa^.green := Round((pb^.green * ab + (pa^.green * aa - pb^.green * ab) * t) / ra);
        pa^.blue := Round((pb^.blue * ab + (pa^.blue * aa - pb^.blue * ab) * t) / ra);
        pa^.alpha := Round(ra);
      end;
    end;
    Inc(pa);
    Inc(pb);
  end;
  ALayer.InvalidateBitmap;
end;

procedure TTyCustomToolButton.PaintMarked(APainter: TTyPainter; const AStyle: TTyStyleSet);
var
  bw: Integer;
  ink: TTyColor;
begin
  bw := 0;
  if TyBorderVisible(AStyle) then bw := APainter.Scale(AStyle.BorderWidth);
  { The theme's token, through StyleColor: one button's StyleOverride can set it too. A theme
    without it falls back to its selection colour, and one without that to the text colour
    at the separators' ghost alpha (TyToolRuleInk's rule for a skin that states no ink). }
  ink := StyleColor('--toolbar-marked-background',
    ActiveController.Model.ResolveColorToken('--selection',
      TyRGBA(TyRedOf(AStyle.TextColor), TyGreenOf(AStyle.TextColor),
        TyBlueOf(AStyle.TextColor), TyToolRuleGhostAlpha)));
  APainter.FillBackground(Rect(bw, bw, ClientWidth - bw, ClientHeight - bw),
    TyToolRuleFill(ink), TyEffectiveCorners(AStyle));
end;

procedure TTyCustomToolButton.DrawContent(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
var
  disabled: Boolean;
  before: TBGRABitmap;
  frac: Single;
begin
  disabled := tysDisabled in CurrentStates;
  { #449. Marked lies under the content; disabled is all a disabled button is. The pressed arrow
    zone (#296) is background too, laid here, before the content and outside the fade below. }
  if FMarked and not disabled then PaintMarked(APainter, AStyle);
  PaintPressedArrowZone(APainter, AContentRect, AStyle);
  if not FIndeterminate or disabled then
  begin
    DrawContentParts(APainter, AContentRect, AStyle);
    Exit;
  end;
  { #449. Indeterminate: the content -- glyph, caption, colour bar, arrow and divider -- at the
    token's opacity over what the button has drawn under it. The layer is taken before and
    each pixel the content changed is moved back toward it, so the background, border and
    marked fill stay as they are and only the content fades. }
  frac := TyToolTokenFraction(StyleToken('--toolbar-indeterminate-opacity', ''), 0.5);
  before := APainter.Bitmap.Duplicate as TBGRABitmap;
  try
    DrawContentParts(APainter, AContentRect, AStyle);
    TyToolFadeTowards(APainter.Bitmap, before, frac);
  finally
    before.Free;
  end;
end;

procedure TTyCustomToolButton.PaintPressedArrowZone(APainter: TTyPainter;
  const AContentRect: TRect; const AStyle: TTyStyleSet);
var
  bw, w, padR: Integer;
  part, mainRect, zone: TRect;
  pressed: TTyStyleSet;
  corners: TTyCorners;
begin
  { #296. While the popover it dropped is up, a split button's ARROW ZONE is drawn pressed --
    the half that dropped it -- in the style the button has when pressed, from the divider to
    the frame's inner edge. The main area stays as it is. The geometry is DrawContentParts':
    SplitParts over the box RenderTo painted, the arrow part inside the border. }
  if (FStyle <> tbsDropDown) or not PopoverDropped or (tysDisabled in CurrentStates) then Exit;
  padR := TyButtonPaddingPx(AStyle, APainter.PPI).Right;   // #331: the inset RenderTo took
  w := AContentRect.Right + padR;
  if not SplitParts(w, APainter.PPI, AContentRect.Left, padR, part, mainRect) then Exit;
  bw := 0;
  if TyBorderVisible(AStyle) then bw := APainter.Scale(AStyle.BorderWidth);
  zone := Rect(part.Left, bw, part.Right, ClientHeight - bw);
  if zone.Left < bw then zone.Left := bw;
  if zone.Right > w - bw then zone.Right := w - bw;
  pressed := StyleInState(CurrentStates + [tysActive] - [tysNormal]);
  corners := TyEffectiveCorners(AStyle);
  { The arrow part, from its inner edge to the frame's inner edge; its corners at the divider
    are square. }
  if IsRightToLeft then
  begin
    corners.TR := 0;
    corners.BR := 0;
  end
  else
  begin
    corners.TL := 0;
    corners.BL := 0;
  end;
  if tpBackground in pressed.Present then
    APainter.FillBackground(zone, pressed.Background, corners);
end;

procedure TTyCustomToolButton.DrawContentParts(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
var
  divX, bw, w, padR: Integer;
  mainRect, arrowRect, part, chevRect: TRect;
  pressed: TTyStyleSet;
  arrowInk: TTyColor;
begin
  if not (FStyle in [tbsDropDown, tbsButtonDrop]) then
  begin
    inherited DrawContent(APainter, AContentRect, AStyle);
    Exit;
  end;
  { #299. SplitParts over the box RenderTo painted: its width is the content box's right edge
    plus the right padding RenderTo inset it by, its paddings the ones it inset
    (TyButtonPaddingPx, which the hit test reads too). The hit test reads the same routine, so
    the drawn divider is the first pixel that answers, on either side. }
  padR := TyButtonPaddingPx(AStyle, APainter.PPI).Right;   // #331: the inset RenderTo took
  w := AContentRect.Right + padR;
  if not SplitParts(w, APainter.PPI, AContentRect.Left, padR, part, mainRect) then
  begin
    // No room for an arrow, so nothing hit-tests as one either: glyph + caption, full box.
    inherited DrawContent(APainter, AContentRect, AStyle);
    Exit;
  end;
  arrowRect := Rect(part.Left, AContentRect.Top, part.Right, AContentRect.Bottom);
  mainRect := GlyphArea(AContentRect, APainter.PPI);   // SplitParts' main part, as GlyphArea says

  inherited DrawContent(APainter, mainRect, AStyle);   // glyph + caption in the main part

  bw := 0;
  if TyBorderVisible(AStyle) then bw := APainter.Scale(AStyle.BorderWidth);
  { The chevron is centred in the arrow part inside the border: the part reaches the button's
    edge, the border is the outer bw px of it. }
  chevRect := arrowRect;
  if chevRect.Left < bw then chevRect.Left := bw;
  if chevRect.Right > w - bw then chevRect.Right := w - bw;

  { The DIVIDER is the visible half of the hit test: it is what tells a user that the right end
    of a tbsDropDown is a second target. tbsButtonDrop has one target, so it gets no divider —
    LCL says the same thing ("button with arrow (not separated from each other)").

    Its ink comes from TyToolRuleInk, NOT from AStyle.BorderColor directly. On the DEFAULT bar
    (Flat = True) every tool wears the 'ghost' variant, whose border is deliberately fully
    transparent — so this line used to be drawn in nothing at all, and a tbsDropDown was
    pixel-identical to a tbsButtonDrop while routing clicks differently. A comment calling a
    rule "the visible half of the hit test" is a claim the paint has to actually keep. }
  { #296. While the popover it dropped is up, a split button's ARROW ZONE is drawn pressed --
    the half that dropped it -- in the style the button has when pressed, from the divider to
    the frame's inner edge. The main area stays as it is. }
  if (FStyle = tbsDropDown) and PopoverDropped and not (tysDisabled in CurrentStates) then
  begin
    { Its BACKGROUND is PaintPressedArrowZone's, laid by DrawContent before the content (an
      Indeterminate button fades its content only); here only its ink. }
    pressed := StyleInState(CurrentStates + [tysActive] - [tysNormal]);
    arrowInk := pressed.TextColor;
  end
  else
    arrowInk := AStyle.TextColor;
  if FStyle = tbsDropDown then
  begin
    { The divider is the arrow part's inner edge: its first pixel from the main part. }
    if IsRightToLeft then divX := arrowRect.Right - 1 else divX := arrowRect.Left;
    APainter.FillBackground(Rect(divX, arrowRect.Top + APainter.Scale(3),
      divX + 1, arrowRect.Bottom - APainter.Scale(3)),
      TyToolRuleFill(TyToolRuleInk(AStyle,
        ActiveController.Metric(TyToolRuleAlphaVar, TyToolRuleGhostAlpha))), 0);
  end;
  TyDrawDropChevron(APainter, ActiveController, chevRect, arrowInk);
end;

function TTyCustomToolButton.GlyphArea(const AContentBox: TRect; APPI: Integer): TRect;
var
  padR: Integer;
  arrow, main: TRect;
begin
  Result := AContentBox;
  if not (FStyle in [tbsDropDown, tbsButtonDrop]) then Exit;
  { #299. SplitParts' main part: the content box is the button inset by its padding, so the
    button's width is its right edge plus the right padding. }
  padR := TyButtonPaddingPx(CurrentStyle, APPI).Right;   // #331: the inset RenderTo took
  if not SplitParts(AContentBox.Right + padR, APPI, AContentBox.Left, padR, arrow, main) then
    Exit;   // no room for an arrow: the whole box
  Result.Left := main.Left;
  Result.Right := main.Right;
end;

procedure TTyCustomToolButton.RenderSpaceHolder(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  W, H: Integer;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;   // 'TyToolSeparator' — see GetStyleTypeKey
    W := ARect.Right - ARect.Left;
    H := ARect.Bottom - ARect.Top;
    FillSharpBackdrop(P, Rect(0, 0, W, H));
    TyDrawToolSeparatorInk(P, W, H, S, FStyle = tbsDivider,
      ActiveController.Metric(TyToolRuleAlphaVar, TyToolRuleGhostAlpha));
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomToolButton.Paint;
var
  bar: TTyCustomToolBar;
begin
  { LCL's OnPaintButton contract, whole: while the BAR's handler is assigned it REPLACES the
    default paint for every style — LCL calls it and exits before the themed draw, separators
    included — and runs in the designer too (LCL has no csDesigning gate here). The handler
    draws on Sender.Canvas, which for a windowed control is bound to the paint DC right now.

    The bracket is Canvas.SaveHandleState / RestoreHandleState and NOT raw SaveDC/RestoreDC:
    RestoreDC swaps the DC's pen/font back while the LCL canvas goes on believing its own
    objects are selected, so the SECOND callback on the same bound canvas that assigns the
    SAME Pen.Color gets a silent no-op and inks with whatever the restore put back. The
    canvas-aware pair deselects on both sides, so the cache never outlives the DC state it
    describes (the combo's DispatchRowOwnerDraw states the full history; 2477173 and 7629c14
    are the shipped instances). The second call is REACHABLE: TCustomControl.PaintWindow
    only rebinds the canvas when the DC actually CHANGED, so successive paints against one
    DC share one binding. The clip stops a handler bleeding past its own button — on a
    shared/parent DC the window no longer does that for us. }
  bar := GetToolBar;
  if (bar <> nil) and Assigned(bar.FOnPaintButton) then
  begin
    Canvas.SaveHandleState;
    try
      LCLIntf.IntersectClipRect(Canvas.Handle, 0, 0, ClientWidth, ClientHeight);
      bar.FOnPaintButton(Self,
        TyToolButtonPaintState(Enabled, Down, FPressed, FHover));
    finally
      Canvas.RestoreHandleState;
    end;
    Exit;
  end;
  // A space holder has no frame, no padding, no content box and no badge — so it does not go
  // through the button's paint at all.
  if FStyle in [tbsSeparator, tbsDivider] then
    RenderSpaceHolder(Canvas, ClientRect, Font.PixelsPerInch)
  else
    inherited Paint;
end;

{ TTyCustomToolBar }
constructor TTyCustomToolBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls];   // hosts the tool buttons
  FButtonHeight := 24; FButtonHeightExplicit := False;   // follow --control-height (density-aware) until set
  FButtonWidth := 0; FButtonWidthExplicit := False;      // no width floor until set (see ButtonWidth)
  FDropDownWidth := 0;                                   // follow --drop-arrow-width until set
  FButtonSpacing := 2; FIndent := 4; FWrapable := True; FFlat := True;
  FList := True;   // icon BESIDE caption — the inverted LCL default, argued at the property
  Align := alTop;
  Width := 300; Height := 30;
  FHotLink := TChangeLink.Create;
  FHotLink.OnChange := @AltImagesChanged;
  FDisabledLink := TChangeLink.Create;
  FDisabledLink.OnChange := @AltImagesChanged;
end;

destructor TTyCustomToolBar.Destroy;
begin
  if FHotImages <> nil then FHotImages.UnRegisterChanges(FHotLink);
  if FDisabledImages <> nil then FDisabledImages.UnRegisterChanges(FDisabledLink);
  FreeAndNil(FHotLink);
  FreeAndNil(FDisabledLink);
  inherited Destroy;
end;

function TTyCustomToolBar.GetStyleTypeKey: string; begin Result := 'TyToolBar'; end;

function TTyCustomToolBar.ContentPadY: Integer;
begin
  Result := ActiveController.Metric('--toolbar-pad-y', 4);
  if Result < 0 then Result := 0;
end;

function TTyCustomToolBar.LayoutPPI: Integer;
begin
  Result := Font.PixelsPerInch;
  if Result <= 0 then Result := 96;
end;

function TTyCustomToolBar.BottomBorderPx(APPI: Integer): Integer;
var S: TTyStyleSet;
begin
  { No border colour resolved -> RenderTo strokes nothing -> there is no strip to keep clear. }
  S := CurrentStyle;
  if not (tpBorderColor in S.Present) then Exit(0);
  Result := MulDiv(S.BorderWidth, APPI, 96);   // == TTyPainter.Scale at the same PPI
  if Result < 1 then Result := 1;              // RenderTo floors its own stroke at 1px
end;

function TTyCustomToolBar.GetButtonCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyCustomToolButton then Inc(Result);
end;

function TTyCustomToolBar.GetButton(AIndex: Integer): TTyCustomToolButton;
var
  i, k: Integer;
begin
  Result := nil;
  if AIndex < 0 then Exit;
  k := 0;
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyCustomToolButton then
    begin
      if k = AIndex then Exit(TTyCustomToolButton(Controls[i]));
      Inc(k);
    end;
end;

function TTyCustomToolBar.IndexOfButton(AButton: TTyCustomToolButton): Integer;
var
  i, k: Integer;
begin
  Result := -1;
  if AButton = nil then Exit;
  k := 0;
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyCustomToolButton then
    begin
      if Controls[i] = AButton then Exit(k);
      Inc(k);
    end;
end;

function TTyCustomToolBar.GetButtonHeight: Integer;
begin
  if FButtonHeightExplicit then
    Result := FButtonHeight
  else
    Result := TyDensityMetric(ActiveController, 24, '--control-height');
end;
function TTyCustomToolBar.GetButtonWidth: Integer;
begin
  // Unlike ButtonHeight there is no token to follow: unset means NO floor (0), because a
  // button's width here is a designed value — see the published property for the argument.
  if FButtonWidthExplicit then
    Result := FButtonWidth
  else
    Result := 0;
end;
procedure TTyCustomToolBar.SetButtonHeight(AValue: Integer); begin FButtonHeightExplicit := True; if FButtonHeight = AValue then Exit; FButtonHeight := AValue; Relayout; end;
procedure TTyCustomToolBar.SetButtonWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;   // one "no floor" value, not a range of them
  FButtonWidthExplicit := True;     // mark first — ButtonHeight's arrangement
  if FButtonWidth = AValue then Exit;
  FButtonWidth := AValue;
  Relayout;
end;
procedure TTyCustomToolBar.SetButtonSpacing(AValue: Integer); begin if FButtonSpacing = AValue then Exit; FButtonSpacing := AValue; Relayout; end;
procedure TTyCustomToolBar.SetDropDownWidth(AValue: Integer);
var
  i: Integer;
begin
  if AValue < 0 then AValue := 0;   // 0 = the token's; there is no second kind of auto
  if FDropDownWidth = AValue then Exit;
  FDropDownWidth := AValue;
  // The zone is part of every drop-style button's preferred width, so the buttons must
  // RE-MEASURE, not just repaint — TTyButton.Invalidate is where the size floor re-runs
  // (the same reason a theme switch arrives as a bare Invalidate).
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyCustomToolButton then Controls[i].Invalidate;
  Relayout;
end;
procedure TTyCustomToolBar.SetIndent(AValue: Integer); begin if FIndent = AValue then Exit; FIndent := AValue; Relayout; end;
procedure TTyCustomToolBar.SetList(AValue: Boolean);
begin
  if FList = AValue then Exit;
  FList := AValue;
  ApplyToolProperties;   // adopt the new layout onto every tool that never chose its own
  Relayout;
end;
procedure TTyCustomToolBar.SetWrapable(AValue: Boolean); begin if FWrapable = AValue then Exit; FWrapable := AValue; Relayout; end;
procedure TTyCustomToolBar.SetShowCaptions(AValue: Boolean); begin if FShowCaptions = AValue then Exit; FShowCaptions := AValue; ApplyToolProperties; Relayout; end;
procedure TTyCustomToolBar.SetFlat(AValue: Boolean); begin if FFlat = AValue then Exit; FFlat := AValue; Relayout; end;
procedure TTyCustomToolBar.SetOnPaintButton(AValue: TTyToolBarOnPaintButton);
var
  i: Integer;
begin
  { Assigning (or clearing) the handler is what switches every button between the host's
    paint and the themed default, so the BUTTONS have to repaint — the combo's SetOnDrawItem
    states the same rule. The bar's own chrome is untouched by the event, so only the
    buttons are invalidated. }
  FOnPaintButton := AValue;
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyCustomToolButton then Controls[i].Invalidate;
end;

procedure TTyCustomToolBar.SetImages(AValue: TCustomImageList);
begin
  { A 3.x form names an image collection here; it is refused before anything treats it as a
    list -- or lends it to a tool (see TyAcceptImageList). }
  if not TyAcceptImageList(Self, TObject(AValue), 'Images') then Exit;
  if FImages = AValue then Exit;
  // FreeNotification, not just the Notification override: opRemove only reaches us for a
  // component we asked about. A collection that is not owned by our owner (created with
  // Owner = nil, or living on another form) would be freed without a word, leaving FImages
  // AND every reference we lent to the tools dangling.
  if FImages <> nil then FImages.RemoveFreeNotification(Self);
  FImages := AValue;
  if FImages <> nil then FImages.FreeNotification(Self);
  ApplyToolProperties;
  Relayout;
end;

procedure TTyCustomToolBar.SetHotImages(AValue: TCustomImageList);
begin
  if not TyAcceptImageList(Self, TObject(AValue), 'HotImages') then Exit;
  if FHotImages = AValue then Exit;
  if FHotImages <> nil then
  begin
    FHotImages.UnRegisterChanges(FHotLink);
    FHotImages.RemoveFreeNotification(Self);
  end;
  FHotImages := AValue;
  if FHotImages <> nil then
  begin
    FHotImages.FreeNotification(Self);
    FHotImages.RegisterChanges(FHotLink);   // its pictures changing repaints the tools
  end;
  { No ApplyToolProperties and no Relayout: these are never lent, and by contract they can
    only change the PICTURE, never the slot — so nothing to push and nothing to re-measure.
    #176: but the tools are windows of their own, which a repaint of the bar does not reach --
    each is repainted. }
  InvalidateTools;
end;

procedure TTyCustomToolBar.SetDisabledImages(AValue: TCustomImageList);
begin
  if not TyAcceptImageList(Self, TObject(AValue), 'DisabledImages') then Exit;
  if FDisabledImages = AValue then Exit;
  if FDisabledImages <> nil then
  begin
    FDisabledImages.UnRegisterChanges(FDisabledLink);
    FDisabledImages.RemoveFreeNotification(Self);
  end;
  FDisabledImages := AValue;
  if FDisabledImages <> nil then
  begin
    FDisabledImages.FreeNotification(Self);
    FDisabledImages.RegisterChanges(FDisabledLink);
  end;
  InvalidateTools;   { #176: see SetHotImages }
end;

procedure TTyCustomToolBar.AltImagesChanged(Sender: TObject);
begin
  { An alternate list's pictures changed: only pictures, never the slot (they are never lent
    and never measured), so the tools repaint and nothing is laid out again. }
  if not (csDestroying in ComponentState) then InvalidateTools;
end;

procedure TTyCustomToolBar.InvalidateTools;
var
  i: Integer;
begin
  Invalidate;
  for i := 0 to ControlCount - 1 do
    Controls[i].Invalidate;
end;

const
  TyToolBarDisplayToken = '--toolbar-display';
  TyToolBarIconSizeToken = '--toolbar-icon-size';
  TyToolBarDisplayWords: array[TTyToolBarDisplay] of string =
    ('', 'icon', 'text', 'text-beside-icon', 'text-under-icon');

{ #234. The display a word of --toolbar-display names. Any other word, and none, names no
  display (tbdTheme). }
function TyToolBarDisplayOf(const AText: string): TTyToolBarDisplay;
var
  v: string;
  d: TTyToolBarDisplay;
begin
  v := LowerCase(AText);   // the token readers hand a word over trimmed
  for d := Succ(tbdTheme) to High(TTyToolBarDisplay) do
    if v = TyToolBarDisplayWords[d] then Exit(d);
  Result := tbdTheme;
end;

function TTyCustomToolBar.DisplayInForce: TTyToolBarDisplay;
begin
  Result := TyToolBarDisplayOf(StyleToken(TyToolBarDisplayToken, ''));
end;

function TTyCustomToolBar.HostHidesGlyph(AFor: TControl): Boolean;
begin
  Result := DisplayInForce = tbdTextOnly;
end;

function TTyCustomToolBar.GetDisplay: TTyToolBarDisplay;
var
  s: string;
begin
  if OwnStyleToken(TyToolBarDisplayToken, s) then
    Result := TyToolBarDisplayOf(s)     // read as the bar reads it
  else
    Result := tbdTheme;
end;

procedure TTyCustomToolBar.SetDisplay(AValue: TTyToolBarDisplay);
begin
  { Set to the value it shows, nothing is rewritten: the Object Inspector, a copy and Assign
    all do that, and a word written by hand -- another case, a var() -- has to survive it. }
  if GetDisplay = AValue then Exit;
  StyleOverride := TyOverrideWith(StyleOverride, TyToolBarDisplayToken,
    TyToolBarDisplayWords[AValue]);
end;

function TTyCustomToolBar.GetIconSize: Integer;
begin
  if not OwnStyleMetric(TyToolBarIconSizeToken, Result) then Result := -1;
end;

procedure TTyCustomToolBar.SetIconSize(AValue: Integer);
begin
  if GetIconSize = AValue then Exit;   // see SetDisplay
  if AValue < 0 then
    StyleOverride := TyOverrideWith(StyleOverride, TyToolBarIconSizeToken, '')
  else
    StyleOverride := TyOverrideWith(StyleOverride, TyToolBarIconSizeToken,
      IntToStr(AValue) + 'px');
end;

function TTyCustomToolBar.HostGlyphSize(AFor: TControl): Integer;
begin
  Result := StyleMetric(TyToolBarIconSizeToken, 0);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomToolBar.Invalidate;
var
  i, cur: Integer;
  disp: TTyToolBarDisplay;
begin
  inherited Invalidate;
  if [csDestroying, csLoading] * ComponentState <> [] then Exit;
  cur := HostGlyphSize(nil);
  disp := DisplayInForce;
  if (cur = FSeenGlyphSize) and (disp = FSeenDisplay) then Exit;
  { Recorded BEFORE the tools are told: a tool that re-fits invalidates its surroundings,
    and coming back in here must find nothing left to do. }
  FSeenGlyphSize := cur;
  { #234. A display that changed has captions and a layout to hand out anew; whether the
    icons show the tools ask for themselves, and re-fit below like for a new icon size. }
  if disp <> FSeenDisplay then
  begin
    FSeenDisplay := disp;
    ApplyToolProperties;
  end;
  { A glyph button's Invalidate is where it re-fits and moves its height floor
    (TTyButton.Invalidate), which is exactly what a new icon size calls for. It forgets a
    remembered preferred size only when it is auto-sized, so that is said here for all. }
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyGlyphButtonBase then
    begin
      Controls[i].InvalidatePreferredSize;
      Controls[i].Invalidate;
    end;
  Realign;
end;

procedure TTyCustomToolBar.ApplyToButton(B: TTyCustomButton);
begin
  { A tbsSeparator / tbsDivider tool button is a SPACE HOLDER, not a button: it resolves the
    'TyToolSeparator' key and paints a rule, so stamping the button-family 'ghost' variant on
    it would ask the theme for a rule (TyToolSeparator.ghost) that no skin defines, and would
    also leave a StyleClass behind on a control the host never styled. }
  if (B is TTyCustomToolButton) and (TTyCustomToolButton(B).Style in [tbsSeparator, tbsDivider]) then Exit;
  // Reuse the ghost/flat TTyButton look, but only over a class the bar itself put
  // there. Assigning unconditionally (which is what this did) meant every relayout
  // wiped a caller's StyleClass := 'primary' -- and a relayout runs on any metric
  // change, so the styling vanished at an unpredictable moment rather than at once.
  if FFlat then
  begin
    if B.StyleClass = '' then B.StyleClass := 'ghost';
  end
  else
    if B.StyleClass = 'ghost' then B.StyleClass := '';
  // Images/ShowCaptions are NOT pushed from here: this runs on every relayout (many per
  // resize), and re-asserting host-visible state that often is what made the StyleClass
  // handling above a bug in the first place. They are applied by ApplyToolProperties at
  // the three moments they can actually change -- the two setters and a tool joining.
end;

procedure TTyCustomToolBar.ApplyToolProperties;
var
  i: Integer;
  G: TTyGlyphButtonBase;
  captions, beside: Boolean;
begin
  if csDestroying in ComponentState then Exit;
  { #234. ShowCaptions and List, unless --toolbar-display names a display: that one then
    says both. (Text only also takes the icons away; a tool asks the bar for that itself,
    HostHidesGlyph, so there is nothing to push and nothing to take back.) }
  captions := FShowCaptions;
  beside := FList;
  case DisplayInForce of
    tbdIconOnly: captions := False;
    tbdTextOnly: captions := True;
    tbdTextBesideIcon: begin captions := True; beside := True; end;
    tbdTextUnderIcon:  begin captions := True; beside := False; end;
  end;
  for i := 0 to ControlCount - 1 do
  begin
    // Only a glyph button has an icon model to point at a collection; a plain TTyButton
    // (or a separator) has nothing to draw an image with, so the bar leaves it alone.
    if not (Controls[i] is TTyGlyphButtonBase) then Continue;
    G := TTyGlyphButtonBase(Controls[i]);
    // Lend the bar's collection ONLY to a tool that has none, or that still holds the one
    // we lent last time. A tool with its own collection keeps it: the bar manages the
    // reference it put there and nothing else.
    if (G.Images = nil) or (G.Images = FLentImages) then
      G.Images := FImages;
    // Container default; a no-op on any tool whose ShowCaption the host wrote itself.
    G.AdoptShowCaption(captions);
    { #238: a row of icons stacked over captions -- a tool that draws no caption keeps the
      caption's line, and with it its neighbours' icon size. }
    G.AdoptCaptionRow(captions and not beside);
    { (A tool whose ImageIndex was written before any list existed has been holding the
      request; the lend above resolves it -- the button's SetImages does, #308.)
      List reaches TOOL buttons only — LCL's List reaches only its FButtons — and through the
      same adopt contract ShowCaption uses: a tool whose GlyphLayout the host wrote is never
      touched. A TTySpeedButton on the bar keeps its own published GlyphLayout. }
    if G is TTyCustomToolButton then
      TTyCustomToolButton(G).AdoptGlyphLayout(TyToolListLayout[beside]);
  end;
  // Remember what a later pass must recognise as "ours to re-point or take back".
  FLentImages := FImages;
end;

function TTyCustomToolBar.EffectiveToolWidth(ACtl: TControl): Integer;
var
  btn: TTyCustomToolButton;
  nat: Integer;
begin
  if not (ACtl is TTyCustomToolButton) then
  begin
    // ButtonWidth floors only tool buttons (LCL); what a button has to draw floors any button.
    if ACtl is TTyCustomButton then
      Exit(ContentFlooredWidth(ACtl));
    Exit(ACtl.Width);
  end;
  btn := TTyCustomToolButton(ACtl);
  nat := btn.BarNaturalWidth;
  // ButtonWidth is logical px ("same units as ButtonHeight"); the width it floors is a
  // child's real one, in device px.
  Result := TyToolFloorWidth(nat, MulDiv(GetButtonWidth, LayoutPPI, 96), btn.Style,
    btn.AutoSize);
  { The content floor (see the declaration). An auto-sized button is at it already: its
    floor and the width LCL gives it are one measurement. }
  if btn.Constraints.MinWidth > Result then
    Result := btn.Constraints.MinWidth;
  { Record the lend NOW, against the natural width just read — the SetBounds that applies
    Result follows in the same pass. For a button the pass then hides instead (the Ex bar's
    overflow set), Width keeps the natural value, the equality test fails, and the stale
    record self-heals to "the host's width" on the next read. }
  btn.RecordBarImposedWidth(Result);
end;

function TTyCustomToolBar.RowHeightPx(const AKids: array of TControl): Integer;
var
  i: Integer;
begin
  Result := MulDiv(GetButtonHeight, LayoutPPI, 96);
  for i := 0 to High(AKids) do
    if TyComfortableHeight(AKids[i]) > Result then Result := TyComfortableHeight(AKids[i]);   // #241
end;

type
  { reach TTyCustomButton's guarded floor update (protected) from the bar that resizes it }
  TTyButtonFloor = class(TTyCustomButton);

procedure TTyCustomToolBar.SettleRowHeight(const AKids: array of TControl; ARowHeight: Integer);
var
  i, w: Integer;
begin
  for i := 0 to High(AKids) do
    if (AKids[i] is TTyCustomButton) and (AKids[i].Height <> ARowHeight) then
    begin
      { The width goes in floored, and recorded as a lend: SetBounds applies the WIDTH
        constraint as well, and a width it pushed up here, unrecorded, would be taken for
        the button's own from then on. }
      w := EffectiveToolWidth(AKids[i]);
      AKids[i].SetBounds(AKids[i].Left, AKids[i].Top, w, ARowHeight);
      { The floor, for the new height. Asked for directly, not through Invalidate: this pass
        may be running INSIDE this very button's Invalidate (its floor moved, LCL re-aligned
        its parent at once), and Invalidate does nothing a second time while its first is
        under way -- the button whose change ran the pass kept the old row's floor. }
      TTyButtonFloor(AKids[i]).UpdateSizeConstraints;
    end;
end;

function TTyCustomToolBar.ContentFlooredWidth(ACtl: TControl): Integer;
var
  i, idx, nat: Integer;
begin
  idx := -1;
  for i := 0 to High(FLends) do
    if FLends[i].Ctl = ACtl then
    begin
      idx := i;
      Break;
    end;
  { The two rules of TTyCustomToolButton.BarNaturalWidth: a width still equal to what was lent, or
    one the button's own floor clamped it up to since, is the bar's to re-derive from;
    anything else is the host having written Width meanwhile. }
  nat := ACtl.Width;
  if idx >= 0 then
  begin
    if (FLends[idx].Lent > 0) and (ACtl.Width = FLends[idx].Lent) then
      nat := FLends[idx].Natural
    else if (ACtl.Width > FLends[idx].Natural)
            and (ACtl.Width = ACtl.Constraints.MinWidth) then
      nat := FLends[idx].Natural;
  end;
  Result := nat;
  if ACtl.Constraints.MinWidth > Result then
    Result := ACtl.Constraints.MinWidth;
  if idx < 0 then
  begin
    SetLength(FLends, Length(FLends) + 1);
    idx := High(FLends);
    FLends[idx].Ctl := ACtl;
  end;
  FLends[idx].Natural := nat;   // remembered on every pass, lent or not
  if Result <> nat then
    FLends[idx].Lent := Result
  else
    FLends[idx].Lent := 0;      // laid out at its own width: nothing is lent
end;

procedure TTyCustomToolBar.RemoveControl(AControl: TControl);
var
  i: Integer;
begin
  for i := High(FLends) downto 0 do
    if FLends[i].Ctl = AControl then
    begin
      FLends[i] := FLends[High(FLends)];
      SetLength(FLends, Length(FLends) - 1);
    end;
  inherited RemoveControl(AControl);
end;

procedure TTyCustomToolBar.InsertControl(AControl: TControl; Index: Integer);
begin
  inherited InsertControl(AControl, Index);
  // A tool can join the bar long after Images/ShowCaptions were set (code that builds the
  // bar top-down, an .lfm whose component references are fixed up last, or TTyToolBarEx
  // handing a button back from its overflow flyout), so the bar's icon source is applied
  // HERE as well as in the setters. Doing it here rather than in the layout pass also
  // means TTyToolBarEx — which overrides AlignControls and never calls ApplyToButton —
  // still hands its tools the bar's icons.
  ApplyToolProperties;
end;

procedure TTyCustomToolBar.Relayout;
begin
  if csDestroying in ComponentState then Exit;
  Realign;        // re-runs AlignControls over the children
  Invalidate;
end;

procedure TTyCustomToolBar.AlignControls(AControl: TControl; var ARect: TRect);
var
  ih: Integer;
  i, n, rows: Integer;
  sizes: array of TSize;
  rects: TTyRectArray;
  ctl: TControl;
  kids: array of TControl;
  wrapAfter: array of Boolean;
  breaks: TBooleanDynArray;
  newH, bh, padY: Integer;
  ppi, indentPx, spacingPx: Integer;
  rowShift, limitH, contentBottom, bottomBorder: Integer;
begin
  // re-entrancy guard: Height assignment at the end triggers another AlignControls call
  if FInLayout then Exit;
  FInLayout := True;
  try
    // collect visible children in child order
    SetLength(kids, ControlCount); n := 0;
    for i := 0 to ControlCount - 1 do
    begin
      ctl := Controls[i];
      if ctl.Visible then begin kids[n] := ctl; Inc(n); end;
    end;
    SetLength(kids, n); SetLength(sizes, n); SetLength(wrapAfter, n);
    for i := 0 to n - 1 do
    begin
      { Every push button counts: a glyph, speed or tool button is a TTyCustomButton but no
        longer a TTyButton (4.0 hangs them on the custom chain, the LCL way). }
      if kids[i] is TTyCustomButton then ApplyToButton(TTyCustomButton(kids[i]));
    end;
    SettleRowHeight(kids, RowHeightPx(kids));
    for i := 0 to n - 1 do
    begin
      { The natural width, raised to ButtonWidth for a real tool button (LCL's floor).
        With ButtonWidth unset this is exactly kids[i].Width — no existing bar moves. }
      sizes[i].cx := EffectiveToolWidth(kids[i]);
      sizes[i].cy := kids[i].Height;  // cy is not used by TyToolbarLayout (AButtonHeight governs row height)
      { TToolButton.Wrap, collected over the VISIBLE tools only — an invisible tool is not laid
        out, so it has no row to end. Any other kind of child reads as False: only a tool button
        carries the flag. }
      wrapAfter[i] := (kids[i] is TTyCustomToolButton) and TTyCustomToolButton(kids[i]).Wrap;
    end;
    { ButtonHeight is what the bar ASKS for; a child may refuse to be that short. Controls
      whose caption decides their size publish Constraints.MinHeight, and SetBounds clamps to
      it -- so a row sized purely from ButtonHeight left the child overflowing DOWNWARD out
      of its slot: it covered the bar's bottom border and stopped lining up with the children
      that did fit. Take the tallest floor in the row first, then lay out against that. }
    { The bar's own knobs are LOGICAL px -- ButtonHeight follows --control-height, the pad is
      a theme token, Indent and ButtonSpacing are what the designer typed -- and everything
      they meet below is DEVICE px: ClientWidth, a child's width, a child's floor. They used
      to go in raw, which is the same number only at 96 PPI: at 175% the buttons stood 1.75x
      taller in rows still pitched for 96. Scaled here, once, for the whole pass. }
    ppi := LayoutPPI;
    indentPx := MulDiv(FIndent, ppi, 96);
    spacingPx := MulDiv(FButtonSpacing, ppi, 96);
    bh := MulDiv(GetButtonHeight, ppi, 96);
    for i := 0 to n - 1 do
      if TyComfortableHeight(kids[i]) > bh then bh := TyComfortableHeight(kids[i]);   // #241
    padY := MulDiv(ContentPadY, ppi, 96);
    { LCL's TRAILING Wrap -> the solver's LEADING break, through the one function that shift
      lives in. With no tool button carrying Wrap the result is all-False, which the solver
      reads exactly as the break-free overload did — so an existing bar does not move a pixel. }
    breaks := TyToolWrapToBreakBefore(wrapAfter);
    rects := TyToolbarLayout(sizes, breaks, ClientWidth, indentPx, padY, spacingPx, bh, FWrapable, rows);

    { ROW SHIFT -- keep the LAST row out of the strip RenderTo strokes the bottom hairline into.

      A tool button is a WINDOWED child: it paints after the bar and erases its whole rect to
      the surface colour, so a row reaching into that strip WIPES the line rather than drawing
      over it. TTyToolBarEx closed exactly this in its own override (3ac97c6); the base was left
      with the same hole because the ONLY thing keeping its rows off the hairline was the
      auto-grow below -- and that runs for alTop/alBottom alone. An alNone (or alLeft/alRight/
      alClient) bar whose content is taller than the height the host gave it has nothing to
      grow into, so its bottom row simply overflowed the border.

      Pull the rows UP rather than squash them: the children's own Constraints.MinHeight would
      defeat a squash anyway, since SetBounds clamps the height back up.

      The clamp is measured against the height this pass is ABOUT to have, not the stale one.
      For an auto-growing bar those differ, and using the stale one would squeeze the rows up
      for one frame and let them spring back on the next -- a visible twitch on every relayout,
      and a single ForceLayout in a test would read the transient. }
    newH := padY*2 + rows*bh + (rows-1)*spacingPx;
    limitH := ClientHeight;
    if (Align in [alTop, alBottom]) and (rows > 0) then
      Inc(limitH, newH - Height);      { the grow at the end of this pass, applied in advance }
    bottomBorder := BottomBorderPx(Font.PixelsPerInch);
    rowShift := 0;
    if n > 0 then
    begin
      { The last row's bottom: every child is centred INSIDE its row and clamped to bh (see the
        loop), so the row's own bottom bounds all of them. }
      contentBottom := padY + rows*bh + (rows-1)*spacingPx;
      rowShift := contentBottom - (limitH - bottomBorder);
      if rowShift < 0 then rowShift := 0;
      { Never above the top edge. rects[0].Top is padY, so padY is the whole budget. When the
        content is so much taller than the bar that this is not enough (five rows in a 20px
        bar, or a theme with --toolbar-pad-y: 0 whose auto-grow leaves exactly no room for the
        stroke), the rows still reach the border -- showing the content wins over preserving a
        1px line. Same call, and the same reasoning, as the Ex override's `if rowTop < 0`. }
      if rowShift > padY then rowShift := padY;
    end;

    for i := 0 to n - 1 do
    begin
      { Centre each child in the row. A child SHORTER than the row (an edit, a combo that
        is happy at 24 while a CJK caption needs 29) must sit on the row's centre line, or the
        bar reads as ragged -- which is the second half of the same report. }
      { #230: a BUTTON and a SEPARATOR take the row's height -- that is what ButtonHeight
        says it sets, and what LCL's bar does. Every child used to keep its own, so a taller
        ButtonHeight moved the rows apart and left the buttons as they were. }
      if (kids[i] is TTyCustomButton) or (kids[i] is TTyCustomToolSeparator) then
        ih := bh
      else
      begin
        ih := kids[i].Height;
        if ih > bh then ih := bh;
      end;
      if kids[i].Constraints.MinHeight > ih then ih := kids[i].Constraints.MinHeight;
      // The FLOORED width the slot was solved for, not kids[i].Width — with no floor the
      // two are the same number, so nothing moves until ButtonWidth is actually set.
      kids[i].SetBounds(rects[i].Left, rects[i].Top - rowShift + (bh - ih) div 2, sizes[i].cx, ih);
    end;
    // grow the bar to fit the rows when alTop/alBottom
    if (Align in [alTop, alBottom]) and (rows > 0) then
    begin
      // The VERTICAL pad closes the bar, top and bottom -- Indent is horizontal and has no
      // business in a height (a bar indented 24px to clear a logo was 48px taller for it).
      // newH was computed above, where the row shift needed the same number.
      if Height <> newH then
        Height := newH;
    end;
  finally
    FInLayout := False;
  end;
end;

procedure TTyCustomToolBar.Loaded;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);
end;

procedure TTyCustomToolBar.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FImages then FImages := nil;
    // Clear the lent-marker too. It points at the same object; left stale it would be a
    // dangling address that a freshly allocated collection could land on, and the next
    // pass would then mistake a tool's OWN collection for one of ours and overwrite it.
    if AComponent = FLentImages then FLentImages := nil;
    // Same dangling-address reasoning as FImages: these are read on every tool paint. Their
    // links come off first: opRemove also comes from RemoveComponent, the list then lives on,
    // and the destructor, finding nil here, would leave a link that calls into a freed bar.
    if AComponent = FHotImages then
    begin
      FHotImages.UnRegisterChanges(FHotLink);
      FHotImages := nil;
    end;
    if AComponent = FDisabledImages then
    begin
      FDisabledImages.UnRegisterChanges(FDisabledLink);
      FDisabledImages := nil;
    end;
  end;
end;

procedure TTyCustomToolBar.Paint; begin RenderTo(Canvas, ClientRect, Font.PixelsPerInch); end;

function TTyCustomToolBar.ChromeFreeRect: TRect;
begin
  { BottomBorderPx is 0 exactly when RenderTo draws no line: then nothing is chrome. }
  Result := Rect(0, 0, Width, Height - BottomBorderPx(Font.PixelsPerInch));
end;

procedure TTyCustomToolBar.PaintChromeLayer(APainter: TTyPainter; const AOrigin: TPoint);
var
  S: TTyStyleSet;
  bw: Integer;
  f: TTyFill;
begin
  S := CurrentStyle;
  bw := BottomBorderPx(Font.PixelsPerInch);
  if bw <= 0 then Exit;
  f := Default(TTyFill);
  f.Kind := tfkSolid;
  f.Color := S.BorderColor;
  { the same strip RenderTo fills }
  APainter.FillBackground(Rect(AOrigin.X, AOrigin.Y + Height - bw, AOrigin.X + Width,
    AOrigin.Y + Height), f, 0);
end;

function TTyCustomToolBar.ChromeSignature: string;
begin
  Result := IntToStr(Width) + ',' + IntToStr(Height) + ',' + IntToStr(Font.PixelsPerInch)
    + '|' + IntToStr(BottomBorderPx(Font.PixelsPerInch)) + ',' + IntToHex(CurrentStyle.BorderColor, 8);
end;
procedure TTyCustomToolBar.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var P: TTyPainter; S: TTyStyleSet; W, H, bw: Integer; bg: TTyFill;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    W := ARect.Right - ARect.Left; H := ARect.Bottom - ARect.Top;
    // Lay the form's photo down FIRST so an alpha CSS background tints the photo (glass),
    // like TTyPanel. No-op (False) on solid/non-image themes -> their look is unchanged.
    FillSharpBackdrop(P, Rect(0, 0, W, H));
    // Paint S.Background directly (not a solid bg.Color rebuild) so an alpha() background is
    // honored OVER the backdrop instead of replacing it with an opaque tint.
    if tpBackground in S.Present then P.FillBackground(Rect(0, 0, W, H), S.Background, 0);
    bg := Default(TTyFill); bg.Kind := tfkSolid;
    { The SAME number the layout keeps its rows out of -- see BottomBorderPx. It returns 0
      when no border colour resolved, which is precisely when the branch below draws nothing. }
    bw := BottomBorderPx(APPI); if bw < 1 then bw := 1;
    if tpBorderColor in S.Present then
    begin
      bg.Color := S.BorderColor;
      P.FillBackground(Rect(0, H - bw, W, H), bg, 0);   // bottom hairline
    end;
    P.EndPaint;
  finally P.Free; end;
end;

end.
