unit tyControls.ListGroupPanel;
{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, ImgList,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.ImageCollection,
  tyControls.ImageDraw, tyControls.ButtonGroup, tyControls.ScrollBar, tyControls.Edit;

const
  // Logical (96ppi) defaults. Header band matches the ExPanel caption band; item rows
  // match the ListBox row height so the two families read as one visual system.
  TyListGroupDefaultHeaderHeight = 26;
  TyListGroupDefaultItemHeight   = 24;
  // Chevron / icon / selected-pill metrics (logical px). Each is the fallback for the theme
  // metric token named below; a skin retunes the whole sider through them.
  TyListGroupDefaultChevronSize  = 14;   // >= ~12, or TyDrawGlyph's 4px/side inset smudges it
  TyListGroupDefaultIconSize     = 16;   // per-row icon slot
  TyListGroupDefaultIconGap      = 6;    // gap between the icon and the caption
  TyListGroupDefaultItemInset    = 6;    // the selected pill's inset from the row's edges
  TyListGroupDefaultItemIndent   = 16;   // child content's hierarchy step past the group header

  // Theme metric token names. Named constants (not string literals) so a typo cannot strand a
  // call site on the default. Heights: the token WINS when a theme sets it, else the published
  // HeaderHeight/ItemHeight property is the fallback — so a skin owns the sider's rhythm
  // ('40px airy' is a skin decision) while a single instance can still override.
  // Sider collapse (the AntD trigger): the icon-rail width when Collapsed, and the bottom
  // trigger band's height when ShowCollapseTrigger is on.
  TyListGroupDefaultCollapsedWidth = 48;
  TyListGroupDefaultTriggerHeight  = 28;
  TyListGroupHeaderHeightVar = '--listgroup-header-height';
  TyListGroupItemHeightVar   = '--listgroup-item-height';
  TyListGroupSeparatorHeightVar = '--listgroup-separator-height';
  TyListGroupChevronSizeVar  = '--listgroup-chevron-size';
  TyListGroupCollapsedWidthVar = '--listgroup-collapsed-width';
  TyListGroupTriggerHeightVar  = '--listgroup-trigger-height';
  TyListGroupIconSizeVar     = '--listgroup-icon-size';
  TyListGroupIconGapVar      = '--listgroup-icon-gap';
  TyListGroupItemInsetVar    = '--listgroup-item-inset';
  TyListGroupItemIndentVar   = '--listgroup-item-indent';
  { The thickness of the mark that shows where a dragged item or group will land. }
  TyListGroupDefaultInsertWidth = 2;
  TyListGroupInsertWidthVar  = '--listgroup-insert-width';

type
  TTyListGroupPartKind = (lgpHeader, lgpItem, lgpSeparator);

  { One laid-out rectangle in CONTENT space (y measured from 0 at the top of the first
    header, growing downward; a scroll offset is applied by the control at paint/hit time).
    For a header, GroupIndex is the group and ItemIndex is -1. Items and separators
    both carry their index in the group's item collection. }
  TTyListGroupPart = record
    Kind: TTyListGroupPartKind;
    GroupIndex: Integer;
    ItemIndex: Integer;   // -1 for a header
    Rect: TRect;
  end;
  TTyListGroupParts = array of TTyListGroupPart;

  { A group's shape as the pure layout needs it: whether it is expanded and how many
    items it holds. The caller (the control / a test) fills one per group. }
  TTyListGroupShape = record
    Expanded: Boolean;
    ItemCount: Integer;
  end;
  TTyListGroupShapes = array of TTyListGroupShape;

  { The result of a hit test: what kind of part (if any) was hit and its indices.
    Hit=False when the point missed every part (e.g. below the last row). }
  TTyListGroupHit = record
    Hit: Boolean;
    Kind: TTyListGroupPartKind;
    GroupIndex: Integer;
    ItemIndex: Integer;   // -1 for a header hit
  end;

{ ---- PURE, headless-tested layout/hit-test (all in DEVICE pixels) ---- }

{ Build the ordered list of parts for AGroups stacked top-to-bottom in a AClientW-wide
  column: each group contributes ONE header (AHeaderH tall), then — only if that group is
  Expanded — AItemHeight-tall item rows, one per item. All rects are full-width [0..AClientW].
  Content y starts at 0 (no scroll applied here). An empty expanded group contributes only
  its header (no item rects). Returns the parts in visual (top-to-bottom) order. }
function TyListGroupLayout(const AGroups: TTyListGroupShapes;
  AHeaderH, AItemHeight, AClientW: Integer): TTyListGroupParts;

{ Total content height of a layout = bottom of the last part (0 for no groups). }
function TyListGroupContentHeight(const AParts: TTyListGroupParts): Integer;

{ Hit-test APt (already in CONTENT space — the caller adds the scroll offset back) against
  the parts. Returns the first interactive part whose rect contains APt. Separators
  take layout space but do not receive hits. }
function TyListGroupHitTest(const AParts: TTyListGroupParts; const APt: TPoint): TTyListGroupHit;

{ The collapsed rail's fallback cell: the caption's first UTF-8 glyph ('' for an empty
  caption) — what an icon-less row shows on the rail (the AntD collapsed-menu move), so
  no row is a blank, unidentifiable slot. Exported for the tests: walking UTF-8 wrong
  here clips a CJK caption to a mojibake byte. }
function TyListGroupRailChar(const ACaption: string): string;

type
  TTyCustomListGroupPanel = class;

  { The sider's model: NESTED collections, matching how the sider is authored -- add
    Groups, then add each group's Items under it (real-machine feedback: the flat
    kind-per-row list read as "everything is an item"). Published and streamed, so the
    designer builds the sider in the Object Inspector: the Groups editor lists the
    groups; selecting one shows its properties, whose Items '...' opens that group's
    own items editor. The code-building API (AddGroup / AddItem / ...) delegates here. }
  TTyListGroup = class;
  TTyListGroups = class;

  TTyListGroupItemKind = (lgikItem, lgikSeparator);

  TTyListGroupItem = class(TCollectionItem)
  private
    FCaption: string;
    FImageIndex: Integer;
    FTag: PtrInt;
    FKind: TTyListGroupItemKind;
    FVisible, FEnabled: Boolean;
    FHint: TCaption;
    procedure SetCaption(const AValue: TCaption);
    procedure SetImageIndex(AValue: Integer);
    procedure SetKind(AValue: TTyListGroupItemKind);
    procedure SetVisible(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure AvailabilityChanged;
    function GetGroup: TTyListGroup;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
    { The group this item is in (nil outside one). }
    property Group: TTyListGroup read GetGroup;
  published
    property Caption: TCaption read FCaption write SetCaption;
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    { The stable routing key for click handlers: indexes drift when groups or items
      are added and removed, a Tag does not. Invisible, so no repaint on write. }
    property Tag: PtrInt read FTag write FTag default 0;
    property Kind: TTyListGroupItemKind read FKind write SetKind default lgikItem;
    property Visible: Boolean read FVisible write SetVisible default True;
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    { Shown when the mouse rests on this row (the panel's ShowHint must be on). }
    property Hint: TCaption read FHint write FHint;
  end;

  TTyListGroupItems = class(TOwnedCollection)
  private
    FGroup: TTyListGroup;
    function GetItem(AIndex: Integer): TTyListGroupItem;
    procedure SetItem(AIndex: Integer; AValue: TTyListGroupItem);
  protected
    { Bubble every item change up through the owning group, so the panel re-clamps and
      repaints no matter which level the edit came in at. Update ONLY, never Notify:
      FPC fires Changed after both insert and remove so nothing is missed, and Update
      is gated by FUpdateCount -- which TCollection.Destroy raises, keeping teardown
      from walking half-destroyed groups (Notify has no such gate). }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AGroup: TTyListGroup);
    function Add: TTyListGroupItem;
    property Items[AIndex: Integer]: TTyListGroupItem read GetItem write SetItem; default;
    { The group these rows belong to -- how an item's editor walks back up the model. }
    property Group: TTyListGroup read FGroup;
  end;

  TTyListGroup = class(TCollectionItem)
  private
    FCaption: string;
    FImageIndex: Integer;
    FExpanded: Boolean;
    FVisible, FEnabled: Boolean;
    FItems: TTyListGroupItems;
    FTag: PtrInt;
    FHint: TCaption;
    procedure SetCaption(const AValue: TCaption);
    procedure SetImageIndex(AValue: Integer);
    procedure SetExpanded(AValue: Boolean);
    procedure SetVisible(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure SetItems(AValue: TTyListGroupItems);
    procedure ForgetRow(AItemID: Integer);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
  published
    property Caption: TCaption read FCaption write SetCaption;
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    { Whether the group starts open. The designer default is open (an authored sider
      should show its rows); the AddGroup facade keeps its historical default of closed. }
    property Expanded: Boolean read FExpanded write SetExpanded default True;
    { The group's own rows, edited in their own collection editor. }
    property Items: TTyListGroupItems read FItems write SetItems;
    { The stable routing key, as on TTyListGroupItem. }
    property Tag: PtrInt read FTag write FTag default 0;
    { Applies to the header and its rows without changing their own flags. }
    property Visible: Boolean read FVisible write SetVisible default True;
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    { Shown when the mouse rests on the group's header (the panel's ShowHint must be on). }
    property Hint: TCaption read FHint write FHint;
  end;

  TTyListGroups = class(TOwnedCollection)
  private
    FPanel: TTyCustomListGroupPanel;
    function GetGroup(AIndex: Integer): TTyListGroup;
    procedure SetGroup(AIndex: Integer; AValue: TTyListGroup);
  protected
    { The funnel into the panel: ANY route into the model -- the Object Inspector, the
      .lfm reader, the facade, a direct property write -- re-clamps selection and scroll.
      Update ONLY (see TTyListGroupItems.Update). }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(APanel: TTyCustomListGroupPanel);
    function Add: TTyListGroup;
    property Groups[AIndex: Integer]: TTyListGroup read GetGroup write SetGroup; default;
  end;

  TTyListGroupToggleEvent = procedure(Sender: TObject; AGroupIndex: Integer) of object;
  TTyListGroupItemEvent = procedure(Sender: TObject; AGroupIndex, AItemIndex: Integer) of object;
  { After the user dragged AItem from AOldIndex in group AOldGroup to ANewIndex in ANewGroup. }
  TTyListGroupReorderItemEvent = procedure(Sender: TObject; AItem: TTyListGroupItem;
    AOldGroup, AOldIndex, ANewGroup, ANewIndex: Integer) of object;
  TTyListGroupReorderGroupEvent = procedure(Sender: TObject; AOldIndex, ANewIndex: Integer) of object;
  { In-place rename. AItemIndex = -1: the group's header. OnEditing can veto (AAllow := False);
    OnEdited may rewrite the text, and '' abandons the rename (as TTyListView's). }
  TTyListGroupEditingEvent = procedure(Sender: TObject; AGroupIndex, AItemIndex: Integer;
    var AAllow: Boolean) of object;
  TTyListGroupEditedEvent = procedure(Sender: TObject; AGroupIndex, AItemIndex: Integer;
    var AText: string) of object;
  { Paints an item, or its icon or caption. ACanvas is the panel's canvas, clipped to ARect;
    the parameter style of TTyDrawItemEvent (tyControls.ComboBox), with the item as an object
    (AItem.Group is its group) and TTyButtonGroup's draw state. }
  TTyListGroupDrawItemEvent = procedure(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem;
    ARect: TRect; AState: TTyButtonDrawState) of object;

  { TTyListGroupPanel — an Outlook-style grouped, expandable (accordion) list.

    A vertical stack of named GROUPS. Each group is a header band (caption + a chevron,
    reusing the ExPanel chevron geometry) that toggles the group open/closed. When open a
    group shows its items and optional separator rules. Clicking a header toggles Expanded (and fires
    OnGroupToggle); clicking an item selects it (SelectedGroup/SelectedItem) and fires
    OnItemClick.

    SCROLLING: when the stacked content is taller than the control it is CLIPPED to the
    client and the mouse wheel pans it (FScrollOffset). This keeps the whole layout in the
    pure geometry functions (no embedded child scrollbar). Content shorter than the client
    pins the offset to 0.

    THEMING (its OWN typeKeys, so a theme can restyle the sider without touching the tree/list
    column headers — the old design borrowed TyTreeHeaderSection/TyListItem, which are shared
    with TreeView/ListView, and made this look literally unreachable):
      * the frame (background + border) is 'TyPanel' (GetStyleTypeKey);
      * each group header is 'TyListGroupHeader' — :hover, and :selected = the group is OPEN.
        It fills ONLY if the theme sets a background (a modern sider leaves it unfilled), draws
        a right-aligned chevron in its TextColor, and an optional group icon;
      * each item row is 'TyListGroupItem' (:hover / :active=selected). :active is drawn as a
        SOFT INSET ROUNDED pill (the control insets + rounds; the colour/radius are the style's),
        not a full-bleed bar. Rows carry an optional icon from Images.
    Sizes are theme metrics (--listgroup-header-height / -item-height / -chevron-size /
    -icon-size / -icon-gap / -item-inset), each falling back to a named constant / the published
    HeaderHeight/ItemHeight. All colours and sizes are theme-driven.

    What VCL's TCategoryButtons adds, all opt-in (#482): rows and headers carry a Hint;
    ItemWidth lays a group's items out as tiles, several to a row, and ShowCaptions False
    leaves only their icons; AllowReorder lets the user drag items within and between groups,
    and groups among themselves (OnReorderItem / OnReorderGroup); ReadOnly False lets F2 or
    BeginEdit rename an item or a group in place (OnEditing / OnEdited); OnDrawItem,
    OnBeforeDrawItem, OnAfterDrawItem, OnDrawItemIcon and OnDrawItemText let the application
    paint items, with DrawDefaultItem for the default; ShowScrollBar adds a themed scroll bar
    while the rows overflow. }

  TTyCustomListGroupPanel = class(TTyCustomControl, ITyScrollBarFrameHost)
  private
    FGroups: TTyListGroups;
    FImages: TCustomImageList;      // per-row icon source (nil = no icons); any list works
    FHeaderHeight: Integer;
    FItemHeight: Integer;
    FHeaderHeightExplicit: Boolean;   // set by the host or a form file (#128)
    FItemHeightExplicit: Boolean;
    FSelGroup: Integer;     // -1 = none
    FSelItem: Integer;      // -1 = none
    FHoverKind: TTyListGroupPartKind;
    FHoverGroup: Integer;   // -1 = none
    FHoverItem: Integer;    // -1 = none
    FScrollOffset: Integer; // device px content is shifted UP by (>=0)
    FKeyGroup: Integer;     // #143: the keyboard's row -- a header (FKeyItem = -1) or an item;
    FKeyItem: Integer;      //       -1, -1 = none yet
    FCollapsed: Boolean;
    FShowCollapseTrigger: Boolean;
    FCollapsedWidth: Integer;      // logical px fallback for the width token
    FExpandedWidth: Integer;       // captured by a runtime collapse; 0 = never collapsed
    FOnGroupToggle: TTyListGroupToggleEvent;
    FOnItemClick: TTyListGroupItemEvent;
    { #167: the selected group's and item's collection IDs -- they stay with the objects when
      rows go in or out, where the indexes do not, and never dangle as a reference would. }
    FSelGroupID, FSelItemID: Integer;
    FUpdateDepth: Integer;
    FScrollClampPending, FRepaintPending: Boolean;
    FOnItemDblClick: TTyListGroupItemEvent;
    FOnCollapsedChange: TNotifyEvent;
    { #482: tiles, dragging, renaming, owner draw, the scroll bar. }
    FItemWidth: Integer;            // logical px; 0 = full-width rows
    FShowCaptions: Boolean;
    FAllowReorder: Boolean;
    FDragKind: TTyListGroupPartKind;
    FDragGroup, FDragItem: Integer; // the row pressed with AllowReorder on; -1 = none
    FDragStart: TPoint;
    FDragging: Boolean;
    FDropGroup, FDropItem: Integer; // where a drop would go; FDropGroup -1 = nowhere
    FPendingToggle: Integer;        // a header pressed with AllowReorder on: toggles on release
    FReadOnly: Boolean;
    FEditor: TTyEdit;               // nil until the first rename
    FEditGroupID, FEditItemID: Integer;   // the row being renamed (collection IDs), -1 = none
    FEndingEdit: Boolean;
    FShowScrollBar: Boolean;
    FScrollBarAutoHide: TTyScrollBarAutoHide;
    FScrollBar: TTyScrollBar;       // nil until first needed
    FSyncingScroll: Boolean;
    FOnReorderItem: TTyListGroupReorderItemEvent;
    FOnReorderGroup: TTyListGroupReorderGroupEvent;
    FOnEditing: TTyListGroupEditingEvent;
    FOnEdited: TTyListGroupEditedEvent;
    FOnDrawItem: TTyListGroupDrawItemEvent;
    FOnBeforeDrawItem: TTyListGroupDrawItemEvent;
    FOnAfterDrawItem: TTyListGroupDrawItemEvent;
    FOnDrawItemIcon: TTyListGroupDrawItemEvent;
    FOnDrawItemText: TTyListGroupDrawItemEvent;
    procedure SetItemWidth(AValue: Integer);
    procedure SetShowCaptions(AValue: Boolean);
    procedure SetAllowReorder(AValue: Boolean);
    procedure SetShowScrollBar(AValue: Boolean);
    procedure SetScrollBarAutoHide(AValue: TTyScrollBarAutoHide);
    procedure SetOnDrawItem(AValue: TTyListGroupDrawItemEvent);
    procedure SetOnBeforeDrawItem(AValue: TTyListGroupDrawItemEvent);
    procedure SetOnAfterDrawItem(AValue: TTyListGroupDrawItemEvent);
    procedure SetOnDrawItemIcon(AValue: TTyListGroupDrawItemEvent);
    procedure SetOnDrawItemText(AValue: TTyListGroupDrawItemEvent);
    procedure ScrollBarChange(Sender: TObject);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditorExit(Sender: TObject);
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    procedure SetCollapsed(AValue: Boolean);
    procedure SetShowCollapseTrigger(AValue: Boolean);
    procedure SetCollapsedWidth(AValue: Integer);
    procedure SetGroups(AValue: TTyListGroups);
    { Collection changes invalidate the hover and the view. }
    procedure GroupsChanged;
    procedure RequestViewUpdate(AClampScroll: Boolean = False; ARepaint: Boolean = True);
    procedure FlushViewUpdate;
    procedure ClearSelection;
    procedure ResolveSelection;
    function RowAvailable(AGroup, AItem: Integer): Boolean;
    { The rail width / the trigger band's height in device px (0 when the trigger is off). }
    function EffCollapsedWPx(APPI: Integer): Integer;
    function EffTriggerHPx(APPI: Integer): Integer;
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetItemHeight(AValue: Integer);
    procedure SetImages(AValue: TCustomImageList);
    function BandHeight(const AToken: string; AValue: Integer; AExplicit: Boolean): Integer;
    { Effective band heights in DEVICE px at APPI: the theme metric token when set, else the
      published property. The token WINS so airiness is a skin decision (see the const notes). }
    function EffHeaderHPx(APPI: Integer): Integer;
    function EffItemHPx(APPI: Integer): Integer;
    function EffSeparatorHPx(APPI: Integer): Integer;
    { Draw the AImages icon AIndex, sized to fit, left-aligned at AX, vertically centred in
      [ATop, ATop+ARowH); returns the x just past it (AX unchanged if nothing drawn). AInk is
      the row's text colour: a font glyph of our own list is drawn in it. }
    function DrawRowIcon(P: TTyPainter; AX, ATop, ARowH, AIndex: Integer;
      AInk: TTyColor; ADisabled: Boolean): Integer;
    { Build the pure shapes array from the live group model. }
    function BuildShapes: TTyListGroupShapes;
    { The device-space layout (content coords, no scroll applied), for the current client width. }
    function BuildLayout(APPI, AWidth: Integer): TTyListGroupParts;
    function MaxScrollOffset: Integer;
    procedure ClampScroll;
    function GetSelGroup: Integer;
    function GetSelItem: Integer;
    procedure SetSelGroup(AValue: Integer);
    procedure SetSelItem(AValue: Integer);
    { #143: the row of AParts the keyboard is on (its own, else the selected item); -1 none. }
    function KeyPartIndex(const AParts: TTyListGroupParts): Integer;
    function AdjacentInteractivePart(const AParts: TTyListGroupParts;
      AIndex, AStep: Integer): Integer;
    procedure ScrollIntoView(const AContentRect: TRect);
    procedure ClearHover;
    function GroupExpanded(AGroup: Integer): Boolean;
    procedure SetGroupExpanded(AGroup: Integer; AValue: Boolean);
    function GetGroupCaption(AGroup: Integer): string;
    procedure SetGroupCaption(AGroup: Integer; const AValue: string);
  protected
    function GetStyleTypeKey: string; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { True while ItemWidth lays the items out as tiles (never on the collapsed rail). }
    function TileMode: Boolean;
    { The width the rows are laid out in: the panel's, less the scroll bar while it shows. }
    function LayoutWidth: Integer;
    procedure UpdateScrollBar;
    { The draw state of the item APart is (APart.Kind = lgpItem) as the panel is now. }
    function ItemDrawState(const APart: TTyListGroupPart): TTyButtonDrawState;
    { Paints the item AItem into ARow (painter space) in AState. ABody: the pill; AIcon / AText:
      the icon and the caption. AIconR / ATextR: where they go (empty when there is none). }
    procedure PaintItem(P: TTyPainter; AItem: TTyListGroupItem; const ARow: TRect;
      AState: TTyButtonDrawState; ABody, AIcon, AText: Boolean; out AIconR, ATextR: TRect);
    { Where a drop at X, Y (client px) would go: an item drag answers a group and an index in
      its items, a group drag an index among the groups. False = nowhere (or no move). }
    function DropTargetAt(X, Y: Integer; out AGroup, AIndex: Integer): Boolean;
    { The mark for the drop the user is aiming at, in content space; empty when none. }
    function DropMarkRect(APPI: Integer; const AParts: TTyListGroupParts): TRect;
    procedure CancelDrag;
    procedure DoReorderItem(AItem: TTyListGroupItem; AOldGroup, AOldIndex, ANewGroup,
      ANewIndex: Integer); virtual;
    procedure DoReorderGroup(AOldIndex, ANewIndex: Integer); virtual;
    { The rectangle of the rename editor for a row, in client px; empty when not shown. }
    function EditorRect(AGroup, AItem: Integer): TRect;
    { ITyScrollBarFrameHost: the embedded bar draws this frame over its strip. }
    function ScrollBarFrameStyle: TTyStyleSet;
    function EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #143: Up and Down walk the rows, headers and the items of open groups, Home and End go
      to the ends; an item the keyboard reaches is selected, as a click selects it. Left goes
      from an item to its header and closes an open one, Right opens a closed header and goes
      on to its first item, Space opens or closes a header. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure Resize; override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { Batch changes to the view. Calls nest; the outer EndUpdate clamps scrolling and
      requests the repaint. Model edits and their events are synchronous. }
    procedure BeginUpdate;
    procedure EndUpdate;

    { Model mutation. }
    function AddGroup(const ACaption: string; AImageIndex: Integer = -1): Integer;
    function AddItem(AGroupIndex: Integer; const ACaption: string; AImageIndex: Integer = -1): Integer;
    procedure Clear;
    function GroupCount: Integer;
    function ItemCount(AGroupIndex: Integer): Integer;
    function ItemCaption(AGroupIndex, AItemIndex: Integer): string;
    function ItemImageIndex(AGroupIndex, AItemIndex: Integer): Integer;

    { Toggle a group's expand state (fires OnGroupToggle on a real change). }
    procedure ToggleGroup(AGroupIndex: Integer);
    { Select an item (fires OnItemClick on a real change). Hidden, disabled
      and separator rows leave the selection alone. Pass (-1,-1) to clear. }
    procedure SelectItem(AGroupIndex, AItemIndex: Integer);

    { Moves an item, as a drag does, without OnReorderItem: within its group, or into another
      (AToItem = that group's item count appends). The selection goes with it. }
    procedure MoveItem(AFromGroup, AFromItem, AToGroup, AToItem: Integer);
    { Moves a group, as a drag does, without OnReorderGroup. }
    procedure MoveGroup(AFromIndex, AToIndex: Integer);
    { Starts renaming an item (AItemIndex >= 0) or a group's header (AItemIndex = -1) in place.
      Nothing happens while ReadOnly, for a hidden, disabled or separator row, or when
      OnEditing vetoes. }
    procedure BeginEdit(AGroupIndex, AItemIndex: Integer);
    { Ends a rename: ACommit writes the text (through OnEdited). }
    procedure EndEdit(ACommit: Boolean);
    function IsEditing: Boolean;
    { The rename editor while one is shown (nil before the first rename). }
    property InlineEditor: TTyEdit read FEditor;
    { Paints the default look of AItem into ARect of ACanvas, in AState -- for an OnDrawItem
      handler that wants the default and something more. }
    procedure DrawDefaultItem(ACanvas: TCanvas; AItem: TTyListGroupItem; const ARect: TRect;
      AState: TTyButtonDrawState);
    { The row (group, item; item -1 = the header) at X, Y in client px. False: none. }
    function RowAt(X, Y: Integer; out AGroup, AItem: Integer): Boolean;
    { A row's rectangle in client px as it is drawn now (scrolled); empty when hidden. }
    function RowRect(AGroup, AItem: Integer): TRect;
    { Per-group accessors. }
    property Expanded[AGroup: Integer]: Boolean read GroupExpanded write SetGroupExpanded;
    property GroupCaption[AGroup: Integer]: string read GetGroupCaption write SetGroupCaption;

    { The currently-selected item (both -1 when nothing is selected). }
    property SelectedGroup: Integer read GetSelGroup write SetSelGroup;
    property SelectedItem: Integer read GetSelItem write SetSelItem;

    { Current vertical scroll offset (device px, 0..MaxScrollOffset); wheel-driven. }
    property ScrollOffset: Integer read FScrollOffset;
    property TabStop default True;
    { Sider collapse (QQ-group request). Collapsed narrows the panel to an icon rail
      (captions, group chevrons and hierarchy indent are dropped; icons stay clickable)
      and expanding restores the width the runtime collapse captured. ShowCollapseTrigger
      adds a full-width band along the bottom whose chevron toggles Collapsed — off by
      default, so existing siders keep their look. CollapsedWidth is the logical-px
      fallback for the --listgroup-collapsed-width token (the token wins, as with the
      band heights). A panel LOADED with Collapsed=True keeps its streamed width; the
      first runtime expand then leaves the width to the host until a collapse captures one. }
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    property ShowCollapseTrigger: Boolean read FShowCollapseTrigger
      write SetShowCollapseTrigger default False;
    property CollapsedWidth: Integer read FCollapsedWidth write SetCollapsedWidth
      default TyListGroupDefaultCollapsedWidth;
    property OnCollapsedChange: TNotifyEvent read FOnCollapsedChange write FOnCollapsedChange;
    { The sider's model, editable in the Object Inspector and streamed to the .lfm:
      groups first, each group's Items nested under it. }
    property Groups: TTyListGroups read FGroups write SetGroups;
    { Written once set, the default value too: unset, the theme's token decides, so a 26 the
      host chose must reach the form file to win over it again (#128). }
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight
      stored FHeaderHeightExplicit;
    property ItemHeight: Integer read FItemHeight write SetItemHeight
      stored FItemHeightExplicit;
    { Icon source for the group headers and item rows (addressed by ImageIndex). nil = text
      only. Same facility TTyComboBoxEx uses. }
    property Images: TCustomImageList read FImages write SetImages;
    property OnGroupToggle: TTyListGroupToggleEvent read FOnGroupToggle write FOnGroupToggle;
    property OnItemClick: TTyListGroupItemEvent read FOnItemClick write FOnItemClick;
    { The second press of a double-click on an item row (headers keep toggling).
      OnItemClick has already fired for the pair's first press. }
    property OnItemDblClick: TTyListGroupItemEvent read FOnItemDblClick write FOnItemDblClick;
    { Logical px; 0 (default) = an item is a full-width row. Set, a group's items are tiles
      this wide, as many to a row as fit (a separator starts a new row). }
    property ItemWidth: Integer read FItemWidth write SetItemWidth default 0;
    { False: the items show their icons only, and an item's caption becomes its hint. }
    property ShowCaptions: Boolean read FShowCaptions write SetShowCaptions default True;
    { The user drags items within and between groups, and groups among themselves. While on,
      a header opens or closes on release (a press may start a drag). }
    property AllowReorder: Boolean read FAllowReorder write SetAllowReorder default False;
    { False: F2 (or BeginEdit) renames the keyboard's item or group in place. }
    property ReadOnly: Boolean read FReadOnly write FReadOnly default True;
    { A themed scroll bar while the rows overflow (the wheel and the keyboard scroll anyway). }
    property ShowScrollBar: Boolean read FShowScrollBar write SetShowScrollBar default False;
    property ScrollBarAutoHide: TTyScrollBarAutoHide read FScrollBarAutoHide
      write SetScrollBarAutoHide default sbahDefault;
    property OnReorderItem: TTyListGroupReorderItemEvent read FOnReorderItem write FOnReorderItem;
    property OnReorderGroup: TTyListGroupReorderGroupEvent read FOnReorderGroup write FOnReorderGroup;
    property OnEditing: TTyListGroupEditingEvent read FOnEditing write FOnEditing;
    property OnEdited: TTyListGroupEditedEvent read FOnEdited write FOnEdited;
    { Replaces the painting of every item (headers and separators stay the panel's). }
    property OnDrawItem: TTyListGroupDrawItemEvent read FOnDrawItem write SetOnDrawItem;
    { Called after an item's pill is painted, before its icon and caption. }
    property OnBeforeDrawItem: TTyListGroupDrawItemEvent read FOnBeforeDrawItem
      write SetOnBeforeDrawItem;
    { Called after an item is painted. }
    property OnAfterDrawItem: TTyListGroupDrawItemEvent read FOnAfterDrawItem
      write SetOnAfterDrawItem;
    { Replaces the icon of every item; ARect is the icon's slot (every item gets one). }
    property OnDrawItemIcon: TTyListGroupDrawItemEvent read FOnDrawItemIcon
      write SetOnDrawItemIcon;
    { Replaces the caption of every item; ARect is where it goes. }
    property OnDrawItemText: TTyListGroupDrawItemEvent read FOnDrawItemText
      write SetOnDrawItemText;
  end;

  { TTyListGroupPanel publishes TTyCustomListGroupPanel's properties; everything lives in TTyCustomListGroupPanel. }
  TTyListGroupPanel = class(TTyCustomListGroupPanel)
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
    property Collapsed;
    property ShowCollapseTrigger;
    property CollapsedWidth;
    property OnCollapsedChange;
    property Groups;
    property HeaderHeight;
    property ItemHeight;
    property Images;
    property OnGroupToggle;
    property OnItemClick;
    property OnItemDblClick;
    property ItemWidth;
    property ShowCaptions;
    property AllowReorder;
    property ReadOnly;
    property ShowScrollBar;
    property ScrollBarAutoHide;
    property OnReorderItem;
    property OnReorderGroup;
    property OnEditing;
    property OnEdited;
    property OnDrawItem;
    property OnBeforeDrawItem;
    property OnAfterDrawItem;
    property OnDrawItemIcon;
    property OnDrawItemText;
    property Align;
    property Anchors;
  end;

implementation

uses
  Forms, LCLIntf, tyControls.ToolBar;

{ ---- the group model ---- }

constructor TTyListGroupItem.Create(ACollection: TCollection);
begin
  { Fields BEFORE inherited: joining the collection fires Changed->Update, which walks
    the model -- everything a walker reads must already hold its default. }
  FImageIndex := -1;
  FVisible := True;
  FEnabled := True;
  inherited Create(ACollection);
end;

procedure TTyListGroupItem.Assign(ASource: TPersistent);
var
  item: TTyListGroupItem;
begin
  if ASource is TTyListGroupItem then
  begin
    item := TTyListGroupItem(ASource);
    FCaption := item.FCaption;
    FImageIndex := item.FImageIndex;
    FTag := item.FTag;
    FVisible := item.FVisible;
    FEnabled := item.FEnabled;
    FKind := item.FKind;
    FHint := item.FHint;
    AvailabilityChanged;
  end
  else
    inherited Assign(ASource);
end;

function TTyListGroupItem.GetDisplayName: string;
begin
  if FCaption <> '' then Result := FCaption else Result := inherited GetDisplayName;
end;

function TTyListGroupItem.GetGroup: TTyListGroup;
begin
  if Collection is TTyListGroupItems then
    Result := TTyListGroupItems(Collection).Group
  else
    Result := nil;
end;

procedure TTyListGroupItem.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Changed(False);
end;

procedure TTyListGroupItem.SetImageIndex(AValue: Integer);
begin
  if FImageIndex = AValue then Exit;
  FImageIndex := AValue;
  Changed(False);
end;

procedure TTyListGroupItem.SetKind(AValue: TTyListGroupItemKind);
begin
  if FKind = AValue then Exit;
  FKind := AValue;
  AvailabilityChanged;
end;

procedure TTyListGroupItem.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then Exit;
  FVisible := AValue;
  AvailabilityChanged;
end;

procedure TTyListGroupItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then Exit;
  FEnabled := AValue;
  AvailabilityChanged;
end;

procedure TTyListGroupItem.AvailabilityChanged;
begin
  if (not FVisible or not FEnabled or (FKind = lgikSeparator))
    and (Collection is TTyListGroupItems) and (TTyListGroupItems(Collection).Group <> nil) then
    TTyListGroupItems(Collection).Group.ForgetRow(ID);
  Changed(False);
end;

constructor TTyListGroupItems.Create(AGroup: TTyListGroup);
begin
  inherited Create(AGroup, TTyListGroupItem);
  FGroup := AGroup;
end;

function TTyListGroupItems.Add: TTyListGroupItem;
begin
  Result := TTyListGroupItem(inherited Add);
end;

function TTyListGroupItems.GetItem(AIndex: Integer): TTyListGroupItem;
begin
  Result := TTyListGroupItem(inherited Items[AIndex]);
end;

procedure TTyListGroupItems.SetItem(AIndex: Integer; AValue: TTyListGroupItem);
begin
  TTyListGroupItem(inherited Items[AIndex]).Assign(AValue);
end;

procedure TTyListGroupItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  if FGroup <> nil then FGroup.Changed(False);
end;

constructor TTyListGroup.Create(ACollection: TCollection);
begin
  { Fields BEFORE inherited: joining the collection fires Changed->Update, and the
    panel's layout walk reads Items/Expanded off every group -- including this one. }
  FImageIndex := -1;
  FExpanded := True;
  FVisible := True;
  FEnabled := True;
  FItems := TTyListGroupItems.Create(Self);
  inherited Create(ACollection);
end;

destructor TTyListGroup.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

procedure TTyListGroup.Assign(ASource: TPersistent);
begin
  if ASource is TTyListGroup then
  begin
    FCaption := TTyListGroup(ASource).FCaption;
    FImageIndex := TTyListGroup(ASource).FImageIndex;
    FExpanded := TTyListGroup(ASource).FExpanded;
    FVisible := TTyListGroup(ASource).FVisible;
    FEnabled := TTyListGroup(ASource).FEnabled;
    if not (FVisible and FEnabled) then ForgetRow(-1);
    FTag := TTyListGroup(ASource).FTag;
    FHint := TTyListGroup(ASource).FHint;
    FItems.Assign(TTyListGroup(ASource).FItems);
    Changed(False);
  end
  else
    inherited Assign(ASource);
end;

function TTyListGroup.GetDisplayName: string;
begin
  if FCaption <> '' then Result := FCaption else Result := inherited GetDisplayName;
end;

procedure TTyListGroup.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Changed(False);
end;

procedure TTyListGroup.SetImageIndex(AValue: Integer);
begin
  if FImageIndex = AValue then Exit;
  FImageIndex := AValue;
  Changed(False);
end;

procedure TTyListGroup.SetExpanded(AValue: Boolean);
begin
  if FExpanded = AValue then Exit;
  FExpanded := AValue;
  Changed(False);
end;

procedure TTyListGroup.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then Exit;
  FVisible := AValue;
  if not FVisible then ForgetRow(-1);
  Changed(False);
end;

procedure TTyListGroup.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then Exit;
  FEnabled := AValue;
  if not FEnabled then ForgetRow(-1);
  Changed(False);
end;

procedure TTyListGroup.ForgetRow(AItemID: Integer);
var
  panel: TTyCustomListGroupPanel;
begin
  { Forget the selection immediately, even if the row becomes available
    again before EndUpdate. A negative item ID applies to the whole group. }
  if not (Collection is TTyListGroups) then Exit;
  panel := TTyListGroups(Collection).FPanel;
  if panel = nil then Exit;
  if (panel.FSelGroupID = ID) and ((AItemID < 0) or (panel.FSelItemID = AItemID)) then
    panel.ClearSelection;
  if (panel.FKeyGroup >= 0) and (panel.FKeyGroup < Collection.Count)
    and (Collection.Items[panel.FKeyGroup] = Self)
    and ((AItemID < 0) or ((panel.FKeyItem >= 0) and (panel.FKeyItem < FItems.Count)
      and (FItems[panel.FKeyItem].ID = AItemID))) then
  begin
    panel.FKeyGroup := -1;
    panel.FKeyItem := -1;
  end;
end;

procedure TTyListGroup.SetItems(AValue: TTyListGroupItems);
begin
  FItems.Assign(AValue);
end;

constructor TTyListGroups.Create(APanel: TTyCustomListGroupPanel);
begin
  inherited Create(APanel, TTyListGroup);
  FPanel := APanel;
end;

function TTyListGroups.Add: TTyListGroup;
begin
  Result := TTyListGroup(inherited Add);
end;

function TTyListGroups.GetGroup(AIndex: Integer): TTyListGroup;
begin
  Result := TTyListGroup(inherited Items[AIndex]);
end;

procedure TTyListGroups.SetGroup(AIndex: Integer; AValue: TTyListGroup);
begin
  TTyListGroup(inherited Items[AIndex]).Assign(AValue);
end;

procedure TTyListGroups.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  if FPanel <> nil then FPanel.GroupsChanged;
end;

function TyListGroupRailChar(const ACaption: string): string;
var
  n: Integer;
  b: Byte;
begin
  Result := '';
  if ACaption = '' then Exit;
  b := Ord(ACaption[1]);
  if b < $80 then n := 1
  else if b >= $F0 then n := 4
  else if b >= $E0 then n := 3
  else if b >= $C0 then n := 2
  else n := 1;                       // a stray continuation byte: take it alone
  if n > Length(ACaption) then n := Length(ACaption);
  Result := Copy(ACaption, 1, n);
end;

{ The rail's section-rule ink, the TyToolSeparator rule: the theme's border ink when it
  has any, else the row's text colour at a whisper — so borderless modern skins still
  get a visible rule without a new token. }
function RailRuleFill(const AStyle: TTyStyleSet): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  if TyAlphaOf(AStyle.BorderColor) > 0 then
    Result.Color := AStyle.BorderColor
  else
    Result.Color := TyRGBA(TyRedOf(AStyle.TextColor), TyGreenOf(AStyle.TextColor),
      TyBlueOf(AStyle.TextColor), 48);
end;

{ ---- pure geometry ---- }

{ ATileW > 0 (#482): a group's items are tiles ATileW wide from ATileLeft, as many to a row
  as fit in AClientW; a separator closes the row of tiles and takes a full-width row. }
function BuildListGroupParts(const AGroups: TTyListGroupShapes;
  AHeaderH, AItemHeight, AClientW: Integer; AModel: TTyListGroups;
  ASeparatorHeight: Integer; ATileW: Integer = 0; ATileLeft: Integer = 0): TTyListGroupParts;
var
  g, it, y, n, hh, ih, sh, rowH, col, perRow: Integer;
  items: TTyListGroupItems;
begin
  perRow := 1;
  if ATileW > 0 then
  begin
    perRow := (AClientW - ATileLeft) div ATileW;
    if perRow < 1 then perRow := 1;
  end;
  Result := nil;
  hh := AHeaderH;  if hh < 1 then hh := 1;
  ih := AItemHeight;  if ih < 1 then ih := 1;
  sh := ASeparatorHeight;  if sh < 1 then sh := 1;
  // Reserve space for the visible groups, then trim any skipped item slots.
  n := 0;
  for g := 0 to High(AGroups) do
  begin
    if (AModel <> nil) and not AModel[g].Visible then Continue;
    Inc(n);   // the header
    if AGroups[g].Expanded and (AGroups[g].ItemCount > 0) then
      Inc(n, AGroups[g].ItemCount);
  end;
  SetLength(Result, n);
  y := 0;
  n := 0;
  for g := 0 to High(AGroups) do
  begin
    if (AModel <> nil) and not AModel[g].Visible then Continue;
    Result[n].Kind := lgpHeader;
    Result[n].GroupIndex := g;
    Result[n].ItemIndex := -1;
    Result[n].Rect := Rect(0, y, AClientW, y + hh);
    Inc(y, hh);
    Inc(n);
    if not AGroups[g].Expanded then Continue;
    items := nil;
    if AModel <> nil then items := AModel[g].Items;
    col := 0;
    for it := 0 to AGroups[g].ItemCount - 1 do
    begin
      if (items <> nil) and not items[it].Visible then Continue;
      Result[n].GroupIndex := g;
      Result[n].ItemIndex := it;
      if (items <> nil) and (items[it].Kind = lgikSeparator) then
      begin
        if col > 0 then begin Inc(y, ih); col := 0; end;   // close the row of tiles
        Result[n].Kind := lgpSeparator;
        Result[n].Rect := Rect(0, y, AClientW, y + sh);
        Inc(y, sh);
      end
      else if ATileW > 0 then
      begin
        if col >= perRow then begin Inc(y, ih); col := 0; end;
        Result[n].Kind := lgpItem;
        Result[n].Rect := Rect(ATileLeft + col * ATileW, y, ATileLeft + (col + 1) * ATileW, y + ih);
        Inc(col);
      end
      else
      begin
        Result[n].Kind := lgpItem;
        rowH := ih;
        Result[n].Rect := Rect(0, y, AClientW, y + rowH);
        Inc(y, rowH);
      end;
      Inc(n);
    end;
    if col > 0 then Inc(y, ih);
  end;
  if Length(Result) <> n then SetLength(Result, n);
end;

function TyListGroupLayout(const AGroups: TTyListGroupShapes;
  AHeaderH, AItemHeight, AClientW: Integer): TTyListGroupParts;
begin
  Result := BuildListGroupParts(AGroups, AHeaderH, AItemHeight, AClientW, nil, 0);
end;

function TyListGroupContentHeight(const AParts: TTyListGroupParts): Integer;
begin
  { The last part's bottom -- on a row of tiles every tile has the row's. }
  if Length(AParts) = 0 then
    Result := 0
  else
    Result := AParts[High(AParts)].Rect.Bottom;
end;

function TyListGroupHitTest(const AParts: TTyListGroupParts; const APt: TPoint): TTyListGroupHit;
var
  i: Integer;
begin
  Result := Default(TTyListGroupHit);
  Result.Hit := False;
  Result.GroupIndex := -1;
  Result.ItemIndex := -1;
  for i := 0 to High(AParts) do
    if (AParts[i].Kind <> lgpSeparator) and PtInRect(AParts[i].Rect, APt) then
    begin
      Result.Hit := True;
      Result.Kind := AParts[i].Kind;
      Result.GroupIndex := AParts[i].GroupIndex;
      Result.ItemIndex := AParts[i].ItemIndex;
      Exit;
    end;
end;

{ ---- TTyCustomListGroupPanel ---- }

constructor TTyCustomListGroupPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FHeaderHeight := TyListGroupDefaultHeaderHeight;
  FItemHeight := TyListGroupDefaultItemHeight;
  ClearSelection;
  FGroups := TTyListGroups.Create(Self);
  FHoverGroup := -1;
  FHoverItem := -1;
  FScrollOffset := 0;
  FKeyGroup := -1;
  FKeyItem := -1;
  FCollapsedWidth := TyListGroupDefaultCollapsedWidth;
  FShowCaptions := True;
  FReadOnly := True;              // rename is opt-in, as on TTyListView
  FDragGroup := -1;
  FDragItem := -1;
  FDropGroup := -1;
  FDropItem := -1;
  FPendingToggle := -1;
  FEditGroupID := -1;
  FEditItemID := -1;
  TabStop := True;
  Width := 200;
  Height := 260;
end;

destructor TTyCustomListGroupPanel.Destroy;
begin
  FGroups.Free;
  inherited Destroy;
end;

procedure TTyCustomListGroupPanel.SetGroups(AValue: TTyListGroups);
begin
  FGroups.Assign(AValue);
end;

procedure TTyCustomListGroupPanel.GroupsChanged;
begin
  FHoverKind := lgpHeader;
  FHoverGroup := -1;
  FHoverItem := -1;
  RequestViewUpdate(True);
end;

procedure TTyCustomListGroupPanel.BeginUpdate;
begin
  Inc(FUpdateDepth);
end;

procedure TTyCustomListGroupPanel.EndUpdate;
begin
  if FUpdateDepth = 0 then Exit;
  Dec(FUpdateDepth);
  if FUpdateDepth = 0 then FlushViewUpdate;
end;

procedure TTyCustomListGroupPanel.RequestViewUpdate(AClampScroll, ARepaint: Boolean);
begin
  FScrollClampPending := FScrollClampPending or AClampScroll;
  FRepaintPending := FRepaintPending or ARepaint;
  if FUpdateDepth = 0 then FlushViewUpdate;
end;

procedure TTyCustomListGroupPanel.FlushViewUpdate;
var
  g, i: Integer;
  found: Boolean;
begin
  ResolveSelection;
  if FScrollClampPending then
  begin
    FScrollClampPending := False;
    UpdateScrollBar;
    ClampScroll;
  end;
  { A rename in progress follows its row, and ends without writing when the row is gone or
    can no longer be renamed. }
  if (FEditGroupID >= 0) and not FEndingEdit and (FGroups <> nil) then
  begin
    found := False;
    for g := 0 to FGroups.Count - 1 do
      if FGroups[g].ID = FEditGroupID then
      begin
        if FEditItemID < 0 then
          found := RowAvailable(g, -1) and FGroups[g].Visible
        else
          for i := 0 to FGroups[g].Items.Count - 1 do
            if FGroups[g].Items[i].ID = FEditItemID then
            begin
              found := RowAvailable(g, i) and (FGroups[g].Items[i].Kind = lgikItem)
                and FGroups[g].Expanded;
              if found and (FEditor <> nil) then FEditor.BoundsRect := EditorRect(g, i);
              Break;
            end;
        if found and (FEditItemID < 0) and (FEditor <> nil) then
          FEditor.BoundsRect := EditorRect(g, -1);
        Break;
      end;
    if not found then EndEdit(False);
  end;
  if FRepaintPending then
  begin
    FRepaintPending := False;
    Invalidate;
  end;
end;

procedure TTyCustomListGroupPanel.ClearSelection;
begin
  FSelGroup := -1;
  FSelItem := -1;
  FSelGroupID := -1;
  FSelItemID := -1;
end;

procedure TTyCustomListGroupPanel.ResolveSelection;
var
  g, i: Integer;
  items: TTyListGroupItems;
begin
  if (FGroups = nil) or (FSelGroupID < 0) then Exit;
  { Most edits keep the selected item at the same index. Check that first so appends
    do not scan the collections. Reordered items are found by the IDs they kept. }
  if (FSelGroup < FGroups.Count) and (FGroups[FSelGroup].ID = FSelGroupID) then
  begin
    items := FGroups[FSelGroup].Items;
    if (FSelItem < items.Count) and (items[FSelItem].ID = FSelItemID)
      and (items[FSelItem].Kind = lgikItem) then Exit;
  end;
  for g := 0 to FGroups.Count - 1 do
    if FGroups[g].ID = FSelGroupID then
    begin
      items := FGroups[g].Items;
      for i := 0 to items.Count - 1 do
        if items[i].ID = FSelItemID then
        begin
          if items[i].Kind = lgikItem then
          begin
            FSelGroup := g;
            FSelItem := i;
            Exit;
          end;
          Break;
        end;
      Break;
    end;
  ClearSelection;
end;

function TTyCustomListGroupPanel.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyPanel': it already owns its header/item keys; the box it sits in deserves the same reachability.
    Added to 'TyPanel's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyListGroupPanel';
end;

function TTyCustomListGroupPanel.BuildShapes: TTyListGroupShapes;
var
  g: Integer;
begin
  Result := nil;
  SetLength(Result, FGroups.Count);
  for g := 0 to FGroups.Count - 1 do
  begin
    Result[g].Expanded := FGroups[g].Expanded;
    Result[g].ItemCount := FGroups[g].Items.Count;
  end;
end;

function TTyCustomListGroupPanel.BuildLayout(APPI, AWidth: Integer): TTyListGroupParts;
var
  tileW, tileL: Integer;
begin
  tileW := 0;
  tileL := 0;
  if TileMode then
  begin
    tileW := MulDiv(FItemWidth, APPI, 96);
    if tileW < 1 then tileW := 1;
    { The tiles start where an item's pill starts in a list: past the hierarchy indent. }
    tileL := MulDiv(StyleMetric(TyListGroupItemIndentVar, TyListGroupDefaultItemIndent), APPI, 96);
    if tileL < 0 then tileL := 0;
  end;
  { Painting and interaction use the same band heights at their respective PPIs. }
  Result := BuildListGroupParts(BuildShapes, EffHeaderHPx(APPI), EffItemHPx(APPI), AWidth,
    FGroups, EffSeparatorHPx(APPI), tileW, tileL);
end;

function TTyCustomListGroupPanel.MaxScrollOffset: Integer;
var
  contentH, bw: Integer;
begin
  contentH := TyListGroupContentHeight(BuildLayout(Font.PixelsPerInch, LayoutWidth));
  // Content is painted inside the frame INTERIOR (inset by the border on top and bottom), so the
  // scrollable range is against the interior height, not the full Height — else the last row's
  // bottom stays hidden behind the border and can never be scrolled fully into view. The
  // collapse-trigger band comes off it too: rows never paint under the band, so the band's
  // height must be scrollable-past for the same reason.
  bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
  Result := contentH - (Height - 2 * bw - EffTriggerHPx(Font.PixelsPerInch));
  if Result < 0 then Result := 0;
end;

function TTyCustomListGroupPanel.RowAvailable(AGroup, AItem: Integer): Boolean;
var
  g: TTyListGroup;
begin
  g := FGroups[AGroup];
  Result := g.Visible and g.Enabled and
    ((AItem < 0) or (g.Items[AItem].Visible and g.Items[AItem].Enabled));
end;

function TTyCustomListGroupPanel.KeyPartIndex(const AParts: TTyListGroupParts): Integer;
var
  i: Integer;
begin
  for i := 0 to High(AParts) do
    if (AParts[i].Kind <> lgpSeparator) and (AParts[i].GroupIndex = FKeyGroup)
      and (AParts[i].ItemIndex = FKeyItem) and RowAvailable(FKeyGroup, FKeyItem) then Exit(i);
  ResolveSelection;
  if FSelGroup >= 0 then
    for i := 0 to High(AParts) do
      if (AParts[i].Kind = lgpItem) and (AParts[i].GroupIndex = FSelGroup)
         and (AParts[i].ItemIndex = FSelItem) then Exit(i);
  Result := -1;
end;

function TTyCustomListGroupPanel.AdjacentInteractivePart(const AParts: TTyListGroupParts; AIndex,
  AStep: Integer): Integer;
var
  i: Integer;
begin
  i := AIndex + AStep;
  while (i >= 0) and (i <= High(AParts)) do
  begin
    if (AParts[i].Kind <> lgpSeparator)
      and RowAvailable(AParts[i].GroupIndex, AParts[i].ItemIndex) then Exit(i);
    Inc(i, AStep);
  end;
  Result := AIndex;
  if Result > High(AParts) then Result := -1;  // all rows disabled, starting from End
end;

procedure TTyCustomListGroupPanel.ScrollIntoView(const AContentRect: TRect);
var
  bw, viewH: Integer;
begin
  bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
  viewH := Height - 2 * bw - EffTriggerHPx(Font.PixelsPerInch);
  if AContentRect.Top < FScrollOffset then
    FScrollOffset := AContentRect.Top
  else if AContentRect.Bottom > FScrollOffset + viewH then
    FScrollOffset := AContentRect.Bottom - viewH;
  RequestViewUpdate(True);
  UpdateScrollBar;
end;

procedure TTyCustomListGroupPanel.KeyDown(var Key: Word; Shift: TShiftState);
var
  parts: TTyListGroupParts;
  cur, next: Integer;
  tiles: Boolean;

  { #482: tiles, Up and Down: the nearest tile (or header) in the row above or below. }
  function Beside(AFrom, ADir: Integer): Integer;
  var
    i, bestEdge, bestDx, cx, dx, edge: Integer;
    r: TRect;
  begin
    Result := AFrom;
    r := parts[AFrom].Rect;
    cx := (r.Left + r.Right) div 2;
    bestEdge := -1;
    bestDx := MaxInt;
    for i := 0 to High(parts) do
    begin
      if (parts[i].Kind = lgpSeparator) or not RowAvailable(parts[i].GroupIndex, parts[i].ItemIndex) then
        Continue;
      if ADir < 0 then
      begin
        if parts[i].Rect.Bottom > r.Top then Continue;
        edge := parts[i].Rect.Bottom;
        if (bestEdge >= 0) and (edge < bestEdge) then Continue;
      end
      else
      begin
        if parts[i].Rect.Top < r.Bottom then Continue;
        edge := parts[i].Rect.Top;
        if (bestEdge >= 0) and (edge > bestEdge) then Continue;
      end;
      dx := Abs((parts[i].Rect.Left + parts[i].Rect.Right) div 2 - cx);
      if (edge <> bestEdge) or (dx < bestDx) then
      begin
        bestEdge := edge;
        bestDx := dx;
        Result := i;
      end;
    end;
  end;

begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_ESCAPE) and (FDragGroup >= 0) then
  begin
    CancelDrag;
    Key := 0;
    Exit;
  end;
  if (Key = 0) or not IsEnabled or (Shift * [ssCtrl, ssAlt] <> []) then Exit;
  parts := BuildLayout(Font.PixelsPerInch, LayoutWidth);
  if Length(parts) = 0 then Exit;
  cur := KeyPartIndex(parts);
  tiles := TileMode;
  case Key of
    VK_F2:
      begin
        { #482: renames the keyboard's row (ReadOnly False). }
        if (cur >= 0) and not FReadOnly then
        begin
          Key := 0;
          BeginEdit(parts[cur].GroupIndex, parts[cur].ItemIndex);
        end;
        Exit;
      end;
    VK_UP:
      begin
        if cur < 0 then cur := Length(parts);
        if tiles and (cur < Length(parts)) and (parts[cur].Kind = lgpItem) then
          cur := Beside(cur, -1)
        else
          cur := AdjacentInteractivePart(parts, cur, -1);
      end;
    VK_DOWN:
      if tiles and (cur >= 0) and (parts[cur].Kind = lgpItem) then
        cur := Beside(cur, 1)
      else
        cur := AdjacentInteractivePart(parts, cur, 1);
    VK_HOME: cur := AdjacentInteractivePart(parts, -1, 1);
    VK_END: cur := AdjacentInteractivePart(parts, Length(parts), -1);
    VK_LEFT:
      if cur >= 0 then
        if parts[cur].Kind = lgpItem then
        begin
          next := -1;
          if tiles then next := AdjacentInteractivePart(parts, cur, -1);
          { Tiles: the one before in its group; else (and from the first) its header. }
          if (next >= 0) and (next <> cur) and (parts[next].Kind = lgpItem)
            and (parts[next].GroupIndex = parts[cur].GroupIndex) then
            cur := next
          else
            while (cur > 0) and (parts[cur].Kind <> lgpHeader) do Dec(cur);
        end
        else if GroupExpanded(parts[cur].GroupIndex) then
          ToggleGroup(parts[cur].GroupIndex);
    VK_RIGHT:
      if (cur >= 0) and (parts[cur].Kind = lgpHeader) then
      begin
        if not GroupExpanded(parts[cur].GroupIndex) then
          ToggleGroup(parts[cur].GroupIndex)
        else
        begin
          next := AdjacentInteractivePart(parts, cur, 1);
          if parts[next].Kind = lgpItem then cur := next;
        end;
      end
      else if tiles and (cur >= 0) and (parts[cur].Kind = lgpItem) then
      begin
        { Tiles: the next one in its group. }
        next := AdjacentInteractivePart(parts, cur, 1);
        if (parts[next].Kind = lgpItem) and (parts[next].GroupIndex = parts[cur].GroupIndex) then
          cur := next;
      end;
    VK_SPACE:
      if (cur >= 0) and (parts[cur].Kind = lgpHeader) then
        ToggleGroup(parts[cur].GroupIndex);
  else
    Exit;
  end;
  Key := 0;
  if (cur < 0) or (cur > High(parts)) then Exit;
  { a header that opened or closed moved the rows below it, not itself }
  FKeyGroup := parts[cur].GroupIndex;
  FKeyItem := parts[cur].ItemIndex;
  if parts[cur].Kind = lgpItem then SelectItem(FKeyGroup, FKeyItem);
  ScrollIntoView(parts[cur].Rect);
end;

procedure TTyCustomListGroupPanel.ClampScroll;
var
  m: Integer;
begin
  if FScrollOffset = 0 then Exit;  // no layout is needed to clamp an already valid offset
  m := MaxScrollOffset;
  if FScrollOffset > m then FScrollOffset := m;
  if FScrollOffset < 0 then FScrollOffset := 0;
  if (FScrollBar <> nil) and FScrollBar.Visible and not FSyncingScroll then
  begin
    FSyncingScroll := True;
    try
      FScrollBar.Position := FScrollOffset;
    finally
      FSyncingScroll := False;
    end;
  end;
end;

function TTyCustomListGroupPanel.EffCollapsedWPx(APPI: Integer): Integer;
begin
  Result := MulDiv(ActiveController.Metric(TyListGroupCollapsedWidthVar, FCollapsedWidth),
    APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomListGroupPanel.EffTriggerHPx(APPI: Integer): Integer;
begin
  if not FShowCollapseTrigger then Exit(0);
  Result := MulDiv(ActiveController.Metric(TyListGroupTriggerHeightVar,
    TyListGroupDefaultTriggerHeight), APPI, 96);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomListGroupPanel.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed = AValue then Exit;
  FCollapsed := AValue;
  { While streaming, only record the state: Width streams on its own (the .lfm holds the
    designed width), and juggling it mid-load would capture half-loaded geometry. }
  if not (csLoading in ComponentState) then
  begin
    BeginUpdate;
    try
      if FCollapsed then
      begin
        FExpandedWidth := Width;
        Width := EffCollapsedWPx(Font.PixelsPerInch);
      end
      else if FExpandedWidth > 0 then
        Width := FExpandedWidth;
      GroupsChanged;
    finally
      EndUpdate;
    end;
    if Assigned(FOnCollapsedChange) then FOnCollapsedChange(Self);
  end;
end;

procedure TTyCustomListGroupPanel.SetShowCollapseTrigger(AValue: Boolean);
begin
  if FShowCollapseTrigger = AValue then Exit;
  FShowCollapseTrigger := AValue;
  RequestViewUpdate(True);    // the band changes the scroll viewport
end;

procedure TTyCustomListGroupPanel.SetCollapsedWidth(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FCollapsedWidth = AValue then Exit;
  FCollapsedWidth := AValue;
  if FCollapsed and not (csLoading in ComponentState) then
    Width := EffCollapsedWPx(Font.PixelsPerInch);
end;

procedure TTyCustomListGroupPanel.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  { Pinned even at the default: from here on the theme's token no longer decides (#128). }
  if (FHeaderHeight = AValue) and FHeaderHeightExplicit then Exit;
  FHeaderHeight := AValue;
  FHeaderHeightExplicit := True;
  RequestViewUpdate(True);
end;

procedure TTyCustomListGroupPanel.SetItemHeight(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if (FItemHeight = AValue) and FItemHeightExplicit then Exit;   // see SetHeaderHeight
  FItemHeight := AValue;
  FItemHeightExplicit := True;
  RequestViewUpdate(True);
end;

function TTyCustomListGroupPanel.AddGroup(const ACaption: string; AImageIndex: Integer): Integer;
var
  g: TTyListGroup;
begin
  FGroups.BeginUpdate;
  try
    Result := FGroups.Count;
    g := FGroups.Add;
    g.FCaption := ACaption;
    g.FImageIndex := AImageIndex;
    g.FExpanded := False;            // the facade's historical default: closed
  finally
    FGroups.EndUpdate;
  end;
end;

procedure TTyCustomListGroupPanel.SetImages(AValue: TCustomImageList);
begin
  if FImages = AValue then Exit;
  if FImages <> nil then FImages.RemoveFreeNotification(Self);
  FImages := AValue;
  if FImages <> nil then FImages.FreeNotification(Self);
  RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FImages) then FImages := nil;
end;

{ #128: StyleOverride first, then a height the host set, then the theme's token, then the
  default -- so a skin still owns the rhythm of a panel nobody sized, and HeaderHeight /
  ItemHeight set on one panel are no longer lost under a skin that sets the token. }
function TTyCustomListGroupPanel.BandHeight(const AToken: string; AValue: Integer;
  AExplicit: Boolean): Integer;
begin
  if not AExplicit then Exit(StyleMetric(AToken, AValue));
  { #225: through OwnStyleMetric, which keeps the override's answer; every row laid out
    comes here. }
  if not OwnStyleMetric(AToken, Result) then
    Result := AValue;
end;

function TTyCustomListGroupPanel.EffHeaderHPx(APPI: Integer): Integer;
begin
  Result := MulDiv(BandHeight(TyListGroupHeaderHeightVar, FHeaderHeight, FHeaderHeightExplicit),
    APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomListGroupPanel.EffItemHPx(APPI: Integer): Integer;
begin
  Result := MulDiv(BandHeight(TyListGroupItemHeightVar, FItemHeight, FItemHeightExplicit),
    APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomListGroupPanel.EffSeparatorHPx(APPI: Integer): Integer;
begin
  Result := MulDiv(StyleMetric(TyListGroupSeparatorHeightVar, TyToolSeparatorWidth), APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomListGroupPanel.DrawRowIcon(P: TTyPainter; AX, ATop, ARowH, AIndex: Integer;
  AInk: TTyColor; ADisabled: Boolean): Integer;
var
  sz: Integer;
begin
  Result := AX;
  if (FImages = nil) or (AIndex < 0) or (AIndex >= TyImageCount(FImages)) then Exit;
  sz := P.Scale(ActiveController.Metric(TyListGroupIconSizeVar, TyListGroupDefaultIconSize));
  if sz < 1 then sz := 1;
  { In-layer, both branches: our list renders the vector at sz, a foreign list is materialised.
    APPI: this control composites at device px, so P's PPI is the device PPI. }
  TyBlitImageScaled(P, FImages, AIndex, AX, ATop + (ARowH - sz) div 2, sz, ADisabled, AInk);
  Result := AX + sz + P.Scale(ActiveController.Metric(TyListGroupIconGapVar, TyListGroupDefaultIconGap));
end;

function TTyCustomListGroupPanel.AddItem(AGroupIndex: Integer; const ACaption: string;
  AImageIndex: Integer): Integer;
var
  it: TTyListGroupItem;
  items: TTyListGroupItems;
begin
  if (AGroupIndex < 0) or (AGroupIndex >= FGroups.Count) then Exit(-1);
  items := FGroups[AGroupIndex].Items;
  FGroups.BeginUpdate;
  try
    Result := items.Count;
    it := items.Add;
    it.FCaption := ACaption;
    it.FImageIndex := AImageIndex;
  finally
    FGroups.EndUpdate;
  end;
end;

procedure TTyCustomListGroupPanel.Clear;
begin
  BeginUpdate;
  try
    ClearSelection;
    FKeyGroup := -1;
    FKeyItem := -1;
    FScrollOffset := 0;
    FGroups.Clear;
    GroupsChanged;
  finally
    EndUpdate;
  end;
end;

function TTyCustomListGroupPanel.GroupCount: Integer;
begin
  Result := FGroups.Count;
end;

function TTyCustomListGroupPanel.ItemCount(AGroupIndex: Integer): Integer;
begin
  if (AGroupIndex < 0) or (AGroupIndex >= FGroups.Count) then Exit(0);
  Result := FGroups[AGroupIndex].Items.Count;
end;

function TTyCustomListGroupPanel.ItemCaption(AGroupIndex, AItemIndex: Integer): string;
begin
  Result := '';
  if (AGroupIndex < 0) or (AGroupIndex >= FGroups.Count) then Exit;
  if (AItemIndex < 0) or (AItemIndex >= FGroups[AGroupIndex].Items.Count) then Exit;
  Result := FGroups[AGroupIndex].Items[AItemIndex].Caption;
end;

function TTyCustomListGroupPanel.ItemImageIndex(AGroupIndex, AItemIndex: Integer): Integer;
begin
  Result := -1;
  if (AGroupIndex < 0) or (AGroupIndex >= FGroups.Count) then Exit;
  if (AItemIndex < 0) or (AItemIndex >= FGroups[AGroupIndex].Items.Count) then Exit;
  Result := FGroups[AGroupIndex].Items[AItemIndex].ImageIndex;
end;

function TTyCustomListGroupPanel.GroupExpanded(AGroup: Integer): Boolean;
begin
  if (AGroup < 0) or (AGroup >= FGroups.Count) then Exit(False);
  Result := FGroups[AGroup].Expanded;
end;

procedure TTyCustomListGroupPanel.SetGroupExpanded(AGroup: Integer; AValue: Boolean);
begin
  if (AGroup < 0) or (AGroup >= FGroups.Count) then Exit;
  if FGroups[AGroup].Expanded = AValue then Exit;
  FGroups[AGroup].FExpanded := AValue;  // direct: the refresh below covers it
  RequestViewUpdate(True);
  if Assigned(FOnGroupToggle) then FOnGroupToggle(Self, AGroup);
end;

function TTyCustomListGroupPanel.GetGroupCaption(AGroup: Integer): string;
begin
  Result := '';
  if (AGroup < 0) or (AGroup >= FGroups.Count) then Exit;
  Result := FGroups[AGroup].Caption;
end;

procedure TTyCustomListGroupPanel.SetGroupCaption(AGroup: Integer; const AValue: string);
begin
  if (AGroup < 0) or (AGroup >= FGroups.Count) then Exit;
  FGroups[AGroup].Caption := AValue;    // the setter funnels the repaint
end;

procedure TTyCustomListGroupPanel.ToggleGroup(AGroupIndex: Integer);
begin
  if (AGroupIndex < 0) or (AGroupIndex >= GroupCount) then Exit;
  if not RowAvailable(AGroupIndex, -1) then Exit;
  SetGroupExpanded(AGroupIndex, not GroupExpanded(AGroupIndex));
end;

procedure TTyCustomListGroupPanel.SelectItem(AGroupIndex, AItemIndex: Integer);
var
  item: TTyListGroupItem;
  groupID, itemID: Integer;
begin
  groupID := -1;
  itemID := -1;
  if (AItemIndex >= 0) and (AItemIndex < ItemCount(AGroupIndex)) then
  begin
    item := FGroups[AGroupIndex].Items[AItemIndex];
    if (item.Kind = lgikSeparator) or not RowAvailable(AGroupIndex, AItemIndex) then Exit;
    groupID := FGroups[AGroupIndex].ID;
    itemID := item.ID;
  end
  else
  begin
    AGroupIndex := -1;
    AItemIndex := -1;
  end;
  FSelGroup := AGroupIndex;
  FSelItem := AItemIndex;
  if (FSelGroupID = groupID) and (FSelItemID = itemID) then Exit;
  FSelGroupID := groupID;
  FSelItemID := itemID;
  RequestViewUpdate;
  if (AGroupIndex >= 0) and Assigned(FOnItemClick) then
    FOnItemClick(Self, AGroupIndex, AItemIndex);
end;

function TTyCustomListGroupPanel.GetSelGroup: Integer;
begin
  ResolveSelection;
  Result := FSelGroup;
end;

function TTyCustomListGroupPanel.GetSelItem: Integer;
begin
  ResolveSelection;
  Result := FSelItem;
end;

procedure TTyCustomListGroupPanel.SetSelGroup(AValue: Integer);
begin
  SelectItem(AValue, SelectedItem);
end;

procedure TTyCustomListGroupPanel.SetSelItem(AValue: Integer);
begin
  SelectItem(SelectedGroup, AValue);
end;

procedure TTyCustomListGroupPanel.ClearHover;
begin
  if (FHoverGroup <> -1) or (FHoverItem <> -1) then
  begin
    FHoverKind := lgpHeader;
    FHoverGroup := -1;
    FHoverItem := -1;
    RequestViewUpdate;
  end;
end;

procedure TTyCustomListGroupPanel.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  parts: TTyListGroupParts;
  hit: TTyListGroupHit;
  bw: Integer;
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  if IsEditing then EndEdit(True);   // a click elsewhere commits, as focus loss would
  bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
  // The collapse-trigger band claims the bottom strip before any row hit-testing.
  if FShowCollapseTrigger and (Y >= Height - bw - EffTriggerHPx(Font.PixelsPerInch))
    and (Y < Height - bw) then
  begin
    Collapsed := not Collapsed;
    try
      if TabStop and CanFocus then SetFocus;   { #143: a click focuses only a tab stop, as TTyCustomControl.MouseDown does }
    except
      // headless / no-handle: ignore
    end;
    Exit;
  end;
  parts := BuildLayout(Font.PixelsPerInch, LayoutWidth);
  // Map device Y -> content Y: undo the top-border inset the paint adds, then add the scroll.
  hit := TyListGroupHitTest(parts, Point(X, Y - bw + FScrollOffset));
  if hit.Hit and RowAvailable(hit.GroupIndex, hit.ItemIndex) then
  begin
    FKeyGroup := hit.GroupIndex;   // the keyboard goes on from the row the user clicked
    FKeyItem := hit.ItemIndex;
    { #482: a press with AllowReorder on may become a drag of this row. }
    if FAllowReorder then
    begin
      FDragKind := hit.Kind;
      FDragGroup := hit.GroupIndex;
      FDragItem := hit.ItemIndex;
      FDragStart := Point(X, Y);
      FDragging := False;
    end;
    if hit.Kind = lgpHeader then
    begin
      { With AllowReorder the header opens or closes on release: the press may be a drag. }
      if FAllowReorder then
        FPendingToggle := hit.GroupIndex
      else
        ToggleGroup(hit.GroupIndex);
    end
    else
    begin
      { #167: every click on an item is an OnItemClick -- on the selected one too, which
        SelectItem (no change, no event) passed over. The second press of a double-click is
        the OnItemDblClick, as LCL's controls have no second click there. }
      ResolveSelection;
      if (hit.GroupIndex = FSelGroup) and (hit.ItemIndex = FSelItem) then
      begin
        if not (ssDouble in Shift) and Assigned(FOnItemClick) then
          FOnItemClick(Self, hit.GroupIndex, hit.ItemIndex);
      end
      else
        SelectItem(hit.GroupIndex, hit.ItemIndex);
      { ssDouble, not a timer (the Edit/Memo lesson): the widgetset already decided
        this press is the pair's second. }
      if (ssDouble in Shift) and Assigned(FOnItemDblClick) then
        FOnItemDblClick(Self, hit.GroupIndex, hit.ItemIndex);
    end;
  end;
  try
    if TabStop and CanFocus then SetFocus;   { #143: a click focuses only a tab stop, as TTyCustomControl.MouseDown does }
  except
    // headless / no-handle: ignore
  end;
end;

procedure TTyCustomListGroupPanel.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  kind: TTyListGroupPartKind;
  fromG, fromI, toG, toI, pending: Integer;
  item: TTyListGroupItem;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  pending := FPendingToggle;
  FPendingToggle := -1;
  if FDragging then
  begin
    kind := FDragKind;
    fromG := FDragGroup;
    fromI := FDragItem;
    toG := FDropGroup;
    toI := FDropItem;
    CancelDrag;
    if toG < 0 then Exit;
    if kind = lgpHeader then
    begin
      if toG > fromG then Dec(toG);   // the dragged group leaves its own place first
      if toG <> fromG then DoReorderGroup(fromG, toG);
    end
    else
    begin
      if (toG = fromG) and (toI > fromI) then Dec(toI);
      if (toG <> fromG) or (toI <> fromI) then
      begin
        item := FGroups[fromG].Items[fromI];
        DoReorderItem(item, fromG, fromI, toG, toI);
      end;
    end;
    Exit;
  end;
  CancelDrag;
  { A header pressed with AllowReorder on opens or closes now, when released on itself. }
  if (pending >= 0) and RowAt(X, Y, toG, toI) and (toG = pending) and (toI = -1) then
    ToggleGroup(pending);
end;

procedure TTyCustomListGroupPanel.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  parts: TTyListGroupParts;
  hit: TTyListGroupHit;
  newKind: TTyListGroupPartKind;
  newGroup, newItem, bw, g, idx, zone, step: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  { #482: past the drag threshold a press with AllowReorder on becomes a drag. }
  if (FDragGroup >= 0) and (ssLeft in Shift) then
  begin
    if not FDragging and ((Abs(X - FDragStart.X) >= Mouse.DragThreshold)
      or (Abs(Y - FDragStart.Y) >= Mouse.DragThreshold)) then
    begin
      FDragging := True;
      FPendingToggle := -1;   // a drag is not a click on the header
      ClearHover;
    end;
    if FDragging then
    begin
      { Within a row's height of the top or bottom the rows scroll under the pointer. }
      zone := EffItemHPx(Font.PixelsPerInch);
      step := zone div 3 + 1;
      if (Y < zone) and (FScrollOffset > 0) then
      begin
        FScrollOffset := FScrollOffset - step;
        if FScrollOffset < 0 then FScrollOffset := 0;
        UpdateScrollBar;
      end
      else if (Y > Height - zone) and (FScrollOffset < MaxScrollOffset) then
      begin
        FScrollOffset := FScrollOffset + step;
        ClampScroll;
        UpdateScrollBar;
      end;
      if not DropTargetAt(X, Y, g, idx) then
      begin
        g := -1;
        idx := -1;
      end;
      if (g <> FDropGroup) or (idx <> FDropItem) then
      begin
        FDropGroup := g;
        FDropItem := idx;
        RequestViewUpdate;
      end;
      Exit;
    end;
  end;
  parts := BuildLayout(Font.PixelsPerInch, LayoutWidth);
  bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
  hit := TyListGroupHitTest(parts, Point(X, Y - bw + FScrollOffset));
  if hit.Hit and RowAvailable(hit.GroupIndex, hit.ItemIndex) then
  begin
    newKind := hit.Kind;
    newGroup := hit.GroupIndex;
    newItem := hit.ItemIndex;
  end
  else
  begin
    newKind := lgpHeader;
    newGroup := -1;
    newItem := -1;
  end;
  if (newKind <> FHoverKind) or (newGroup <> FHoverGroup) or (newItem <> FHoverItem) then
  begin
    FHoverKind := newKind;
    FHoverGroup := newGroup;
    FHoverItem := newItem;
    RequestViewUpdate;
  end;
end;

procedure TTyCustomListGroupPanel.MouseLeave;
begin
  inherited MouseLeave;
  ClearHover;
end;

function TTyCustomListGroupPanel.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  step, m, old: Integer;
begin
  if not IsEnabled then Exit(False);
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  m := MaxScrollOffset;
  if m <= 0 then Exit(False);   // nothing to scroll
  step := EffItemHPx(Font.PixelsPerInch) * 3;
  old := FScrollOffset;
  if WheelDelta > 0 then
    Dec(FScrollOffset, step)
  else
    Inc(FScrollOffset, step);
  if FScrollOffset > m then FScrollOffset := m;
  if FScrollOffset < 0 then FScrollOffset := 0;
  if FScrollOffset <> old then
  begin
    if IsEditing then EndEdit(True);   // the row scrolls away from under the editor
    UpdateScrollBar;
    RequestViewUpdate;
  end;
  Result := True;
end;

procedure TTyCustomListGroupPanel.Resize;
begin
  inherited Resize;
  RequestViewUpdate(True, False);
  UpdateScrollBar;
end;

procedure TTyCustomListGroupPanel.Loaded;
begin
  inherited Loaded;
  UpdateScrollBar;
end;

function TTyCustomListGroupPanel.ItemDrawState(const APart: TTyListGroupPart): TTyButtonDrawState;
var
  g, it, n: Integer;
begin
  Result := [];
  g := APart.GroupIndex;
  it := APart.ItemIndex;
  if not IsEnabled or not RowAvailable(g, it) then Include(Result, bdsDisabled);
  if (g = FSelGroup) and (it = FSelItem) then Include(Result, bdsSelected);
  if (FHoverKind = lgpItem) and (FHoverGroup = g) and (FHoverItem = it) then Include(Result, bdsHot);
  if Focused and (FKeyGroup = g) and (FKeyItem = it) then Include(Result, bdsFocused);
  if FDragging and (FDragKind = lgpItem) and (FDragGroup = g) and (FDragItem = it) then
    Include(Result, bdsDragged);
  if FDragging and (FDragKind = lgpItem) and (FDropGroup = g) then
  begin
    n := FGroups[g].Items.Count;
    if FDropItem = it then
    begin
      if TileMode then Include(Result, bdsInsertLeft) else Include(Result, bdsInsertTop);
    end
    else if (FDropItem >= n) and (it = n - 1) then
    begin
      if TileMode then Include(Result, bdsInsertRight) else Include(Result, bdsInsertBottom);
    end;
  end;
end;

procedure TTyCustomListGroupPanel.PaintItem(P: TTyPainter; AItem: TTyListGroupItem;
  const ARow: TRect; AState: TTyButtonDrawState; ABody, AIcon, AText: Boolean;
  out AIconR, ATextR: TRect);
var
  ItemStyle: TTyStyleSet;
  states: TTyStateSet;
  selected, disabled, tiles, iconEvent: Boolean;
  pillR, contentR: TRect;
  insetPx, indentPx, iconPx, gapPx, railIcon, railX, x, idx: Integer;
  hasImage: Boolean;
  cap: string;
begin
  AIconR := Rect(0, 0, 0, 0);
  ATextR := Rect(0, 0, 0, 0);
  selected := bdsSelected in AState;
  disabled := bdsDisabled in AState;
  tiles := TileMode;
  iconEvent := not (csDesigning in ComponentState) and Assigned(FOnDrawItemIcon);
  states := [];
  if disabled then Include(states, tysDisabled)
  else if selected then Include(states, tysActive)
  else if bdsHot in AState then Include(states, tysHover)
  else Include(states, tysNormal);
  // Its OWN key (was TyListItem, shared with every list): so a selected item can be a
  // soft INSET ROUNDED pill instead of a full-bleed saturated bar.
  ItemStyle := PartStyle('TyListGroupItem', StyleClass, states,
    not selected);   // the panel's font (#113); the selected item keeps its ink
  insetPx := P.Scale(StyleMetric(TyListGroupItemInsetVar, TyListGroupDefaultItemInset));
  if insetPx < 0 then insetPx := 0;

  // The pill: inset from the row's four edges (so it floats, not a full-width bar) and
  // rounded by the style's own border-radius. Inset/radius are theme-driven — that is the
  // single biggest difference from the old hard bar. A tile insets by half on every side, so
  // two tiles side by side are as far apart as a row is from the edge.
  if tiles then
    pillR := Rect(ARow.Left + insetPx div 2, ARow.Top + insetPx div 2,
      ARow.Right - insetPx div 2, ARow.Bottom - insetPx div 2)
  else
    pillR := Rect(ARow.Left + insetPx, ARow.Top + insetPx div 2,
      ARow.Right - insetPx, ARow.Bottom - insetPx div 2);
  if ABody and (tpBackground in ItemStyle.Present) then
    P.FillBackground(pillR, ItemStyle.Background, TyEffectiveCorners(ItemStyle));

  idx := AItem.ImageIndex;
  hasImage := (FImages <> nil) and (idx >= 0) and (idx < TyImageCount(FImages));
  iconPx := P.Scale(ActiveController.Metric(TyListGroupIconSizeVar, TyListGroupDefaultIconSize));
  if iconPx < 1 then iconPx := 1;
  gapPx := P.Scale(ActiveController.Metric(TyListGroupIconGapVar, TyListGroupDefaultIconGap));

  // Collapsed rail: the selection pill stays (narrow), the icon centres, and the
  // caption and hierarchy indent are dropped.
  if FCollapsed then
  begin
    railIcon := iconPx;
    railX := (ARow.Left + ARow.Right - railIcon) div 2;
    if hasImage or iconEvent then
      AIconR := Rect(railX, ARow.Top + (ARow.Bottom - ARow.Top - railIcon) div 2,
        railX + railIcon, ARow.Top + (ARow.Bottom - ARow.Top - railIcon) div 2 + railIcon);
    if not AIcon then Exit;
    if hasImage then
      DrawRowIcon(P, railX, ARow.Top, ARow.Bottom - ARow.Top, idx, ItemStyle.TextColor, disabled)
    else if not iconEvent then
      // No icon: the caption's first glyph keeps the slot identifiable.
      P.DrawText(ARow, TyListGroupRailChar(AItem.Caption),
        ItemStyle.FontName, ResolveFontSize(ItemStyle), ItemStyle.FontWeight,
        ItemStyle.TextColor, taCenter, tlCenter, False);
    Exit;
  end;

  if tiles then
  begin
    { A tile: its padding inside the pill; the icon centred when it shows alone. }
    contentR := Rect(pillR.Left + P.Scale(ItemStyle.Padding.Left), ARow.Top,
      pillR.Right - P.Scale(ItemStyle.Padding.Right), ARow.Bottom);
    if contentR.Right < contentR.Left then contentR.Right := contentR.Left;
  end
  else
  begin
    // Content inside the pill: the caption's own padding + a HIERARCHY INDENT (a child sits
    // clearly deeper than its group header), then the optional icon, then the caption. The
    // indent is its own token — NOT the pill inset — so the step is tunable independently of
    // how far the pill floats off the edges.
    indentPx := P.Scale(StyleMetric(TyListGroupItemIndentVar, TyListGroupDefaultItemIndent));
    contentR := ARow;
    Inc(contentR.Left, insetPx + P.Scale(ItemStyle.Padding.Left) + indentPx);
    Dec(contentR.Right, insetPx + P.Scale(ItemStyle.Padding.Right));
  end;

  cap := '';
  if FShowCaptions then cap := AItem.Caption;
  x := contentR.Left;
  if hasImage or iconEvent then
  begin
    if tiles and (cap = '') and (contentR.Right - contentR.Left > iconPx) then
      x := contentR.Left + (contentR.Right - contentR.Left - iconPx) div 2;
    AIconR := Rect(x, ARow.Top + (ARow.Bottom - ARow.Top - iconPx) div 2,
      x + iconPx, ARow.Top + (ARow.Bottom - ARow.Top - iconPx) div 2 + iconPx);
    if AIcon and hasImage then
      DrawRowIcon(P, x, ARow.Top, ARow.Bottom - ARow.Top, idx, ItemStyle.TextColor, disabled);
    x := x + iconPx + gapPx;
  end;
  if FShowCaptions then
  begin
    ATextR := Rect(x, ARow.Top, contentR.Right, ARow.Bottom);
    if AText and (cap <> '') then
      P.DrawText(ATextR, cap, ItemStyle.FontName, ResolveFontSize(ItemStyle),
        ItemStyle.FontWeight, ItemStyle.TextColor, taLeftJustify, tlCenter, True);
  end;
end;

procedure TTyCustomListGroupPanel.DrawDefaultItem(ACanvas: TCanvas; AItem: TTyListGroupItem;
  const ARect: TRect; AState: TTyButtonDrawState);
var
  P: TTyPainter;
  ir, tr: TRect;
begin
  if (ACanvas = nil) or (AItem = nil) then Exit;
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, Font.PixelsPerInch);
    PaintItem(P, AItem, Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top),
      AState, True, True, True, ir, tr);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

function TTyCustomListGroupPanel.DropMarkRect(APPI: Integer; const AParts: TTyListGroupParts): TRect;
var
  i, w, n, g, last, first: Integer;
  r: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not FDragging or (FDropGroup < 0) then Exit;
  w := MulDiv(StyleMetric(TyListGroupInsertWidthVar, TyListGroupDefaultInsertWidth), APPI, 96);
  if w < 1 then w := 1;
  g := FDropGroup;
  if FDragKind = lgpHeader then
  begin
    { Between groups: above the header of the group it goes before, or under the last. }
    for i := 0 to High(AParts) do
      if (AParts[i].Kind = lgpHeader) and (AParts[i].GroupIndex >= g) then
      begin
        r := AParts[i].Rect;
        Exit(Rect(r.Left, r.Top - w div 2, r.Right, r.Top - w div 2 + w));
      end;
    if Length(AParts) > 0 then
    begin
      r := AParts[High(AParts)].Rect;
      Result := Rect(0, r.Bottom - w, r.Right, r.Bottom);
      if r.Left > 0 then Result.Right := AParts[0].Rect.Right;
    end;
    Exit;
  end;
  { An item: before the row of the item at FDropItem, else after the group's last row (or
    under its header). }
  first := -1;
  last := -1;
  n := -1;
  for i := 0 to High(AParts) do
    if AParts[i].GroupIndex = g then
    begin
      if AParts[i].Kind = lgpHeader then n := i
      else
      begin
        last := i;
        if (first < 0) and (AParts[i].ItemIndex >= FDropItem) then first := i;
      end;
    end;
  if first >= 0 then
  begin
    r := AParts[first].Rect;
    if TileMode and (AParts[first].Kind = lgpItem) then
      Exit(Rect(r.Left - w div 2, r.Top, r.Left - w div 2 + w, r.Bottom));
    Exit(Rect(r.Left, r.Top - w div 2, r.Right, r.Top - w div 2 + w));
  end;
  if last >= 0 then
  begin
    r := AParts[last].Rect;
    if TileMode and (AParts[last].Kind = lgpItem) then
      Exit(Rect(r.Right - w div 2, r.Top, r.Right - w div 2 + w, r.Bottom));
    Exit(Rect(r.Left, r.Bottom - w div 2, r.Right, r.Bottom - w div 2 + w));
  end;
  if n >= 0 then
  begin
    r := AParts[n].Rect;
    Result := Rect(r.Left, r.Bottom - w, r.Right, r.Bottom);
  end;
end;

procedure TTyCustomListGroupPanel.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
type
  TPending = record
    Item: TTyListGroupItem;
    Row, IconR, TextR: TRect;
    State: TTyButtonDrawState;
  end;
var
  P: TTyPainter;
  BoxStyle, HdrStyle: TTyStyleSet;
  separatorFill, markFill: TTyFill;
  R, partR, textR, chevRect, ruleR, markR, contentClip: TRect;
  parts: TTyListGroupParts;
  i, chevSize, insetPx, contentL, trigH, railIcon, railX, railSep, rulePx, LW, bwPx: Integer;
  states: TTyStateSet;
  kind: TTyGlyphKind;
  savedClip, trigR, ir, tr: TRect;
  cap: string;
  hovered, leftSider, separatorReady: Boolean;
  panelEnabled, rowDisabled, separatorDisabled: Boolean;
  events, ownerDraw, split, iconEv, textEv, afterEv: Boolean;
  pend: array of TPending;
  nPend: Integer;
  st: TTyButtonDrawState;

  // The leading edge is the icon slot, or the caption start on an iconless row.
  function ItemContentRect(const ARow: TRect; const AStyle: TTyStyleSet): TRect;
  begin
    Result := ARow;
    Inc(Result.Left, insetPx + P.Scale(AStyle.Padding.Left)
      + P.Scale(StyleMetric(TyListGroupItemIndentVar, TyListGroupDefaultItemIndent)));
    Dec(Result.Right, insetPx + P.Scale(AStyle.Padding.Right));
  end;

  procedure PrepareSeparator(const ARow: TRect);
  var
    S: TTyStyleSet;
    St: TTyStateSet;
  begin
    if rowDisabled then St := [tysDisabled] else St := [tysNormal];
    S := PartStyle('TyListGroupSeparator', StyleClass, St);
    separatorFill := Default(TTyFill);
    separatorFill.Kind := tfkSolid;
    // Fall back per property so a width-only rule keeps the old toolbar ink.
    if tpBorderColor in S.Present then
      separatorFill.Color := S.BorderColor
    else
      separatorFill.Color := TyToolRuleInk(PartStyle('TyToolSeparator', StyleClass, St),
        StyleMetric(TyToolRuleAlphaVar, TyToolRuleGhostAlpha));
    rulePx := 1;  // The original hairline is one device pixel at every DPI.
    if tpBorderWidth in S.Present then rulePx := P.Scale(S.BorderWidth);
    if (tpBorderStyle in S.Present) and (S.BorderStyle = tbsNone) then rulePx := 0;
    if rulePx > ARow.Bottom - ARow.Top then rulePx := ARow.Bottom - ARow.Top;

    // Reuse these bounds and style while the separator state stays the same.
    if FCollapsed then
      ruleR := Rect(railX, 0, railX + railIcon, 0)
    else
      ruleR := ItemContentRect(ARow, PartStyle('TyListGroupItem', StyleClass, St));
    separatorReady := True;
    separatorDisabled := rowDisabled;
  end;

  { A handler's turn on the panel's canvas, clipped to ACell and to the rows' area. }
  procedure CallHandler(AHandler: TTyListGroupDrawItemEvent; const APend: TPending;
    const ACell: TRect);
  var
    d: TRect;
  begin
    if (ACell.Right <= ACell.Left) or (ACell.Bottom <= ACell.Top) then Exit;
    d := ACell;
    Types.OffsetRect(d, ARect.Left, ARect.Top);
    ACanvas.SaveHandleState;
    try
      IntersectClipRect(ACanvas.Handle, ARect.Left + contentClip.Left, ARect.Top + contentClip.Top,
        ARect.Left + contentClip.Right, ARect.Top + contentClip.Bottom);
      IntersectClipRect(ACanvas.Handle, d.Left, d.Top, d.Right, d.Bottom);
      AHandler(Self, ACanvas, APend.Item, d, APend.State);
    finally
      ACanvas.RestoreHandleState;
    end;
  end;

begin
  ResolveSelection;
  { #482: owner draw. Handlers run on the canvas after the layer is down, never at design
    time (the designer's methods are not code). }
  events := not (csDesigning in ComponentState);
  ownerDraw := events and Assigned(FOnDrawItem);
  split := events and not ownerDraw and Assigned(FOnBeforeDrawItem);
  iconEv := events and not ownerDraw and Assigned(FOnDrawItemIcon);
  textEv := events and not ownerDraw and Assigned(FOnDrawItemText);
  afterEv := events and not ownerDraw and Assigned(FOnAfterDrawItem);
  pend := nil;
  nPend := 0;
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    BoxStyle := CurrentStyle;
    DrawFrame(P, R, BoxStyle);

    chevSize := P.Scale(ActiveController.Metric(TyListGroupChevronSizeVar, TyListGroupDefaultChevronSize));
    insetPx := P.Scale(StyleMetric(TyListGroupItemInsetVar, TyListGroupDefaultItemInset));
    if insetPx < 0 then insetPx := 0;
    { The rows' width: the panel's, less the scroll bar while it shows (it is a child window
      over the right edge). }
    LW := R.Right - R.Left;
    if (FScrollBar <> nil) and FScrollBar.Visible then Dec(LW, FScrollBar.Width);
    if LW < 0 then LW := 0;
    railIcon := P.Scale(ActiveController.Metric(TyListGroupIconSizeVar, TyListGroupDefaultIconSize));
    if railIcon < 1 then railIcon := 1;
    railX := (R.Left + LW - railIcon) div 2;

    // Recompute the layout in DEVICE space using APPI (RenderTo may be called with a test
    // PPI that differs from Font.PixelsPerInch), so paint geometry == the pure layout.
    parts := BuildLayout(APPI, LW);
    separatorReady := False;
    panelEnabled := IsEnabled;

    // Clip everything to the frame interior so scrolled content never paints over the border.
    // Rows additionally stop ABOVE the collapse-trigger band: it owns the bottom strip, and
    // MaxScrollOffset grants the same height back so the last row stays fully reachable.
    trigH := EffTriggerHPx(APPI);
    bwPx := P.Scale(BoxStyle.BorderWidth);
    contentClip := Rect(R.Left + bwPx, R.Top + bwPx, R.Right - bwPx, R.Bottom - bwPx - trigH);
    savedClip := P.Bitmap.ClipRect;
    P.Bitmap.ClipRect := P.Dev(contentClip);   // layer px (#83)

    for i := 0 to High(parts) do
    begin
      // Inset content down past the top border (so the first row isn't clipped behind it), then
      // shift up by the scroll offset. Paired with MaxScrollOffset's interior-height range, both
      // the first row's top and the last row's bottom become fully reachable.
      partR := parts[i].Rect;
      Types.OffsetRect(partR, 0, bwPx - FScrollOffset);
      // Skip parts entirely outside the visible band (the trigger strip is not row space).
      if (partR.Bottom <= R.Top) or (partR.Top >= R.Bottom - trigH) then Continue;

      rowDisabled := not panelEnabled or not RowAvailable(parts[i].GroupIndex, parts[i].ItemIndex);
      if parts[i].Kind = lgpSeparator then
      begin
        if not separatorReady or (separatorDisabled <> rowDisabled) then PrepareSeparator(partR);
        if (rulePx <= 0) or (ruleR.Left >= ruleR.Right) then Continue;
        ruleR.Top := partR.Top + (partR.Bottom - partR.Top - rulePx + 1) div 2;
        ruleR.Bottom := ruleR.Top + rulePx;
        P.FillBackground(ruleR, separatorFill, 0);
        Continue;
      end;

      if parts[i].Kind = lgpHeader then
      begin
        hovered := ((FHoverGroup = parts[i].GroupIndex) and (FHoverItem = -1)
          and (FHoverKind = lgpHeader))
          or ((FHoverGroup < 0) and Focused and (FKeyItem = -1)
              and (FKeyGroup = parts[i].GroupIndex));
        states := [];
        if rowDisabled then Include(states, tysDisabled)
        else if GroupExpanded(parts[i].GroupIndex) then Include(states, tysSelected)
        else if hovered then Include(states, tysHover)
        else Include(states, tysNormal);
        // Its OWN key, not the tree column header's: TyTreeHeaderSection is shared with
        // TreeView/ListView, so borrowing it made the sider un-restyleable. tysSelected = the
        // group is OPEN (a skin tints the open group accent through it).
        HdrStyle := PartStyle('TyListGroupHeader', StyleClass, states);

        // Fill ONLY when the theme gives a background: a modern sider leaves the group row
        // unfilled (no grey band), so the absence of a bg must mean "no band", not a default.
        if tpBackground in HdrStyle.Present then
          P.FillBackground(partR, HdrStyle.Background, TyEffectiveCorners(HdrStyle));

        // Collapsed rail: the group header keeps its band and shows its icon centred —
        // no chevron, no caption (there is no room for either).
        if FCollapsed then
        begin
          // The rail's hierarchy cue (real-machine feedback: a rail of same-sized icons
          // reads as one flat list): a short inset rule ABOVE each group but the first.
          // With captions and indents gone, section breaks are the only structure left.
          if i > 0 then
          begin
            railSep := (partR.Right - partR.Left) div 5;
            P.FillBackground(Rect(partR.Left + railSep, partR.Top,
              partR.Right - railSep, partR.Top + 1), RailRuleFill(HdrStyle), 0);
          end;
          if DrawRowIcon(P, railX, partR.Top, partR.Bottom - partR.Top,
            FGroups[parts[i].GroupIndex].ImageIndex, HdrStyle.TextColor, rowDisabled) = railX then
            // No icon: the caption's first glyph keeps the slot identifiable.
            P.DrawText(partR, TyListGroupRailChar(GetGroupCaption(parts[i].GroupIndex)),
              HdrStyle.FontName, ResolveFontSize(HdrStyle), HdrStyle.FontWeight,
              HdrStyle.TextColor, taCenter, tlCenter, False);
          Continue;
        end;

        // Chevron on the RIGHT (Ant's placement), in a themed square slot. Down = expanded,
        // right = collapsed. chevRect is the slot --listgroup-chevron-size reserves; the mark
        // in it is the library's one disclosure chevron (--glyph-chevron-size), so a group
        // header's V matches a tree's and a combo box's instead of filling its own slot.
        chevRect := Rect(partR.Right - P.Scale(HdrStyle.Padding.Right) - chevSize,
          partR.Top + (partR.Bottom - partR.Top - chevSize) div 2,
          partR.Right - P.Scale(HdrStyle.Padding.Right),
          partR.Top + (partR.Bottom - partR.Top - chevSize) div 2 + chevSize);
        if GroupExpanded(parts[i].GroupIndex) then kind := tgChevronDown else kind := tgChevronRight;
        TyDrawChevron(P, ActiveController, chevRect, kind, HdrStyle.TextColor);

        // Optional group icon on the left, then the caption between icon and chevron.
        contentL := partR.Left + P.Scale(HdrStyle.Padding.Left);
        contentL := DrawRowIcon(P, contentL, partR.Top, partR.Bottom - partR.Top,
          FGroups[parts[i].GroupIndex].ImageIndex, HdrStyle.TextColor, rowDisabled);
        cap := GetGroupCaption(parts[i].GroupIndex);
        if cap <> '' then
        begin
          textR := Rect(contentL, partR.Top, chevRect.Left - P.Scale(HdrStyle.Padding.Left),
            partR.Bottom);
          P.DrawText(textR, cap, HdrStyle.FontName, ResolveFontSize(HdrStyle),
            HdrStyle.FontWeight, HdrStyle.TextColor, taLeftJustify, tlCenter, True);
        end;
      end
      else
      begin
        // Item row.
        st := ItemDrawState(parts[i]);
        if ownerDraw or split or iconEv or textEv or afterEv then
        begin
          if nPend = Length(pend) then SetLength(pend, nPend * 2 + 8);
          pend[nPend].Item := FGroups[parts[i].GroupIndex].Items[parts[i].ItemIndex];
          pend[nPend].Row := partR;
          pend[nPend].State := st;
        end;
        if ownerDraw then
        begin
          Inc(nPend);
          Continue;   // the handler paints all of it
        end;
        PaintItem(P, FGroups[parts[i].GroupIndex].Items[parts[i].ItemIndex], partR, st,
          True, not split and not iconEv, not split and not textEv, ir, tr);
        if split or iconEv or textEv or afterEv then
        begin
          pend[nPend].IconR := ir;
          pend[nPend].TextR := tr;
          Inc(nPend);
        end;
      end;
    end;

    { #482: where a dragged item or group would land. }
    if not split then
    begin
      markR := DropMarkRect(APPI, parts);
      if markR.Right > markR.Left then
      begin
        Types.OffsetRect(markR, 0, bwPx - FScrollOffset);
        markFill := Default(TTyFill);
        markFill.Kind := tfkSolid;
        markFill.Color := StyleColor('--accent', BoxStyle.BorderColor);
        P.FillBackground(markR, markFill, 0);
      end;
    end;

    // The collapse-trigger band, under the rows and inside the border. Dressed by the
    // group-header key (normal state) so a skin that tints headers tints the trigger with
    // them; the chevron points where a click will take the edge — away from the content
    // when expanded, back over it when collapsed — mirrored for a right-docked sider.
    if trigH > 0 then
    begin
      P.Bitmap.ClipRect := P.Dev(Rect(R.Left + bwPx, R.Top + bwPx,
        R.Right - bwPx, R.Bottom - bwPx));   // layer px (#83)
      trigR := Rect(R.Left + bwPx, R.Bottom - bwPx - trigH, R.Right - bwPx, R.Bottom - bwPx);
      HdrStyle := PartStyle('TyListGroupHeader', StyleClass, TyStatesUnlessDisabled(Self, [tysNormal]));
      if tpBackground in HdrStyle.Present then
        P.FillBackground(trigR, HdrStyle.Background, TyEffectiveCorners(HdrStyle));
      leftSider := Align <> alRight;
      if leftSider xor FCollapsed then kind := tgChevronLeft else kind := tgChevronRight;
      chevRect := Rect((trigR.Left + trigR.Right - chevSize) div 2,
        (trigR.Top + trigR.Bottom - chevSize) div 2,
        (trigR.Left + trigR.Right + chevSize) div 2,
        (trigR.Top + trigR.Bottom + chevSize) div 2);
      TyDrawChevron(P, ActiveController, chevRect, kind, HdrStyle.TextColor);
    end;

    P.Bitmap.ClipRect := savedClip;
    P.EndPaint;
  finally
    P.Free;
  end;

  if nPend = 0 then Exit;
  if ownerDraw then
  begin
    for i := 0 to nPend - 1 do CallHandler(FOnDrawItem, pend[i], pend[i].Row);
    Exit;
  end;
  if split then
  begin
    for i := 0 to nPend - 1 do CallHandler(FOnBeforeDrawItem, pend[i], pend[i].Row);
    { The icons and captions, and the drop mark, go over what the handlers drew. }
    P := TTyPainter.Create;
    try
      P.BeginPaint(ACanvas, ARect, APPI);
      P.Bitmap.ClipRect := P.Dev(contentClip);
      for i := 0 to nPend - 1 do
        PaintItem(P, pend[i].Item, pend[i].Row, pend[i].State, False, not iconEv, not textEv,
          ir, tr);
      markR := DropMarkRect(APPI, parts);
      if markR.Right > markR.Left then
      begin
        Types.OffsetRect(markR, 0, bwPx - FScrollOffset);
        markFill := Default(TTyFill);
        markFill.Kind := tfkSolid;
        markFill.Color := StyleColor('--accent', BoxStyle.BorderColor);
        P.FillBackground(markR, markFill, 0);
      end;
      P.EndPaint;
    finally
      P.Free;
    end;
  end;
  if iconEv then
    for i := 0 to nPend - 1 do CallHandler(FOnDrawItemIcon, pend[i], pend[i].IconR);
  if textEv then
    for i := 0 to nPend - 1 do CallHandler(FOnDrawItemText, pend[i], pend[i].TextR);
  if afterEv then
    for i := 0 to nPend - 1 do CallHandler(FOnAfterDrawItem, pend[i], pend[i].Row);
end;

{ ---- #482: what VCL's TCategoryButtons adds ---- }

function TTyCustomListGroupPanel.TileMode: Boolean;
begin
  Result := (FItemWidth > 0) and not FCollapsed;
end;

function TTyCustomListGroupPanel.LayoutWidth: Integer;
begin
  Result := Width;
  if (FScrollBar <> nil) and FScrollBar.Visible then Dec(Result, FScrollBar.Width);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomListGroupPanel.SetItemWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FItemWidth = AValue then Exit;
  FItemWidth := AValue;
  RequestViewUpdate(True);
end;

procedure TTyCustomListGroupPanel.SetShowCaptions(AValue: Boolean);
begin
  if FShowCaptions = AValue then Exit;
  FShowCaptions := AValue;
  RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.SetAllowReorder(AValue: Boolean);
begin
  if FAllowReorder = AValue then Exit;
  FAllowReorder := AValue;
  if not AValue then CancelDrag;
end;

procedure TTyCustomListGroupPanel.SetShowScrollBar(AValue: Boolean);
begin
  if FShowScrollBar = AValue then Exit;
  FShowScrollBar := AValue;
  UpdateScrollBar;
  RequestViewUpdate(True);
end;

procedure TTyCustomListGroupPanel.SetScrollBarAutoHide(AValue: TTyScrollBarAutoHide);
begin
  if FScrollBarAutoHide = AValue then Exit;
  FScrollBarAutoHide := AValue;
  if FScrollBar <> nil then FScrollBar.AutoHide := AValue;
end;

procedure TTyCustomListGroupPanel.SetOnDrawItem(AValue: TTyListGroupDrawItemEvent);
begin
  FOnDrawItem := AValue;
  RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.SetOnBeforeDrawItem(AValue: TTyListGroupDrawItemEvent);
begin
  FOnBeforeDrawItem := AValue;
  RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.SetOnAfterDrawItem(AValue: TTyListGroupDrawItemEvent);
begin
  FOnAfterDrawItem := AValue;
  RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.SetOnDrawItemIcon(AValue: TTyListGroupDrawItemEvent);
begin
  FOnDrawItemIcon := AValue;
  RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.SetOnDrawItemText(AValue: TTyListGroupDrawItemEvent);
begin
  FOnDrawItemText := AValue;
  RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.UpdateScrollBar;
var
  thick, bw, trigH, viewH, contentH, m: Integer;
  want: Boolean;
begin
  if (FGroups = nil) or (csDestroying in ComponentState) then Exit;
  want := False;
  if FShowScrollBar then
  begin
    thick := MulDiv(ActiveController.Metric('--scrollbar-size', TyScrollbarSize),
      Font.PixelsPerInch, 96);
    bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
    trigH := EffTriggerHPx(Font.PixelsPerInch);
    viewH := Height - 2 * bw - trigH;
    { Asked at the full width: rows that fit it need no bar. Once the bar shows, tiles may
      wrap into more rows, which only makes the overflow larger. }
    contentH := TyListGroupContentHeight(BuildLayout(Font.PixelsPerInch, Width));
    want := contentH > viewH;
    if want then
    begin
      if FScrollBar = nil then
      begin
        FScrollBar := TTyScrollBar.Create(Self);
        FScrollBar.Parent := Self;
        FScrollBar.Kind := tyControls.ScrollBar.sbVertical;
        { An EMBEDDED bar must not take focus off the panel (see TTyListBox). }
        FScrollBar.TabStop := False;
        FScrollBar.OnChange := @ScrollBarChange;
        FScrollBar.AnimationsEnabled := False;
        FScrollBar.AutoHide := FScrollBarAutoHide;
        FScrollBar.ControlStyle := FScrollBar.ControlStyle + [csNoDesignVisible];
      end;
      { Along the right edge, down to the collapse trigger's band (it keeps the bottom). }
      FScrollBar.Controller := Self.Controller;
      FScrollBar.SetBounds(Width - thick, 0, thick, Height - trigH);
      FScrollBar.Visible := True;
    end;
  end;
  if not want and (FScrollBar <> nil) then FScrollBar.Visible := False;
  if want then
  begin
    m := MaxScrollOffset;
    if FScrollOffset > m then FScrollOffset := m;
    FSyncingScroll := True;
    try
      FScrollBar.Min := 0;
      FScrollBar.Max := m;
      FScrollBar.PageSize := Height - 2 * MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96)
        - EffTriggerHPx(Font.PixelsPerInch);
      FScrollBar.SmallChange := EffItemHPx(Font.PixelsPerInch);
      FScrollBar.Position := FScrollOffset;
    finally
      FSyncingScroll := False;
    end;
  end;
end;

procedure TTyCustomListGroupPanel.ScrollBarChange(Sender: TObject);
begin
  if FSyncingScroll or (FScrollBar = nil) then Exit;
  if IsEditing then EndEdit(True);
  FScrollOffset := FScrollBar.Position;
  RequestViewUpdate;
end;

function TTyCustomListGroupPanel.ScrollBarFrameStyle: TTyStyleSet;
begin
  Result := CurrentStyle;
end;

function TTyCustomListGroupPanel.EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
begin
  Result := (ABar <> nil) and (ABar = FScrollBar);
end;

function TTyCustomListGroupPanel.RowAt(X, Y: Integer; out AGroup, AItem: Integer): Boolean;
var
  hit: TTyListGroupHit;
  bw: Integer;
begin
  AGroup := -1;
  AItem := -1;
  bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
  if (X >= LayoutWidth) or (Y < bw) or (Y >= Height - bw - EffTriggerHPx(Font.PixelsPerInch)) then
    Exit(False);
  hit := TyListGroupHitTest(BuildLayout(Font.PixelsPerInch, LayoutWidth),
    Point(X, Y - bw + FScrollOffset));
  Result := hit.Hit;
  if Result then
  begin
    AGroup := hit.GroupIndex;
    AItem := hit.ItemIndex;
  end;
end;

function TTyCustomListGroupPanel.RowRect(AGroup, AItem: Integer): TRect;
var
  parts: TTyListGroupParts;
  i, bw: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  parts := BuildLayout(Font.PixelsPerInch, LayoutWidth);
  bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
  for i := 0 to High(parts) do
    if (parts[i].GroupIndex = AGroup) and (parts[i].ItemIndex = AItem)
      and ((AItem >= 0) or (parts[i].Kind = lgpHeader)) then
    begin
      Result := parts[i].Rect;
      Types.OffsetRect(Result, 0, bw - FScrollOffset);
      Exit;
    end;
end;

procedure TTyCustomListGroupPanel.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  g, it: Integer;
  txt: string;
  shown: Boolean;
begin
  inherited;
  info := PHintInfo(Message.LParam);
  if info = nil then Exit;
  if not RowAt(info^.CursorPos.X, info^.CursorPos.Y, g, it) then Exit;
  if (g < 0) or (g >= FGroups.Count) then Exit;
  if it < 0 then
  begin
    txt := FGroups[g].Hint;
    shown := not FCollapsed;
    if (txt = '') and not shown then txt := FGroups[g].Caption;
  end
  else
  begin
    if FGroups[g].Items[it].Kind <> lgikItem then Exit;
    txt := FGroups[g].Items[it].Hint;
    { A caption that is not drawn -- the rail, or ShowCaptions off -- is the hint. }
    shown := FShowCaptions and not FCollapsed;
    if (txt = '') and not shown then txt := FGroups[g].Items[it].Caption;
  end;
  if txt <> '' then info^.HintStr := Forms.GetShortHint(txt);
  { The rectangle ends where the answer would change, so the next row asks again. }
  info^.CursorRect := RowRect(g, it);
end;

{ ---- dragging ---- }

function TTyCustomListGroupPanel.DropTargetAt(X, Y: Integer; out AGroup, AIndex: Integer): Boolean;
var
  parts: TTyListGroupParts;
  bw, i, g, n, lastVisible: Integer;
  pt: TPoint;
  r: TRect;
  found: Boolean;
begin
  AGroup := -1;
  AIndex := -1;
  Result := False;
  if (FDragGroup < 0) or (FDragGroup >= FGroups.Count) then Exit;
  parts := BuildLayout(Font.PixelsPerInch, LayoutWidth);
  if Length(parts) = 0 then Exit;
  bw := MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96);
  pt := Point(X, Y - bw + FScrollOffset);
  found := False;
  i := -1;
  for n := 0 to High(parts) do
    if PtInRect(parts[n].Rect, pt) then
    begin
      i := n;
      found := True;
      Break;
    end;
  if FDragKind = lgpHeader then
  begin
    { A group goes before the group under the pointer (the top half of its header), else
      after it; below everything, last. }
    if found then
    begin
      g := parts[i].GroupIndex;
      r := parts[i].Rect;
      if (parts[i].Kind = lgpHeader) and (pt.Y < (r.Top + r.Bottom) div 2) then
        AGroup := g
      else
        AGroup := g + 1;
    end
    else if pt.Y >= TyListGroupContentHeight(parts) then
      AGroup := FGroups.Count
    else
      Exit;
    if (AGroup = FDragGroup) or (AGroup = FDragGroup + 1) then Exit;   // no move
    Result := True;
    Exit;
  end;
  { An item: before or after the row under the pointer; on a header, the top of an open
    group or the end of a closed one; below everything, the end of the last group. }
  if found then
  begin
    g := parts[i].GroupIndex;
    r := parts[i].Rect;
    if parts[i].Kind = lgpHeader then
    begin
      if GroupExpanded(g) then AIndex := 0 else AIndex := FGroups[g].Items.Count;
    end
    else
    begin
      AIndex := parts[i].ItemIndex;
      if TileMode and (parts[i].Kind = lgpItem) then
      begin
        if pt.X >= (r.Left + r.Right) div 2 then Inc(AIndex);
      end
      else if pt.Y >= (r.Top + r.Bottom) div 2 then
        Inc(AIndex);
    end;
  end
  else if pt.Y >= TyListGroupContentHeight(parts) then
  begin
    lastVisible := -1;
    for n := 0 to High(parts) do
      if parts[n].Kind = lgpHeader then lastVisible := parts[n].GroupIndex;
    if lastVisible < 0 then Exit;
    g := lastVisible;
    AIndex := FGroups[g].Items.Count;
  end
  else
    Exit;
  { Only into a group that takes rows: shown and enabled. }
  if not (FGroups[g].Visible and FGroups[g].Enabled) then Exit;
  AGroup := g;
  if (g = FDragGroup) and ((AIndex = FDragItem) or (AIndex = FDragItem + 1)) then
  begin
    AGroup := -1;
    AIndex := -1;
    Exit;   // no move
  end;
  Result := True;
end;

procedure TTyCustomListGroupPanel.CancelDrag;
var
  had: Boolean;
begin
  had := FDragging or (FDropGroup >= 0);
  FDragging := False;
  FDragGroup := -1;
  FDragItem := -1;
  FDropGroup := -1;
  FDropItem := -1;
  if had then RequestViewUpdate;
end;

procedure TTyCustomListGroupPanel.DoReorderItem(AItem: TTyListGroupItem; AOldGroup, AOldIndex,
  ANewGroup, ANewIndex: Integer);
begin
  MoveItem(AOldGroup, AOldIndex, ANewGroup, ANewIndex);
  if Assigned(FOnReorderItem) then
    FOnReorderItem(Self, AItem, AOldGroup, AOldIndex, ANewGroup, AItem.Index);
end;

procedure TTyCustomListGroupPanel.DoReorderGroup(AOldIndex, ANewIndex: Integer);
begin
  MoveGroup(AOldIndex, ANewIndex);
  if Assigned(FOnReorderGroup) then FOnReorderGroup(Self, AOldIndex, ANewIndex);
end;

procedure TTyCustomListGroupPanel.MoveItem(AFromGroup, AFromItem, AToGroup, AToItem: Integer);
var
  it: TTyListGroupItem;
  dst: TTyListGroupItems;
  wasSelected: Boolean;
  keyGroup: TTyListGroup;
  keyItem: TCollectionItem;
begin
  if IsEditing then EndEdit(True);   // moving rows ends a rename
  if (AFromGroup < 0) or (AFromGroup >= FGroups.Count) then Exit;
  if (AToGroup < 0) or (AToGroup >= FGroups.Count) then Exit;
  if (AFromItem < 0) or (AFromItem >= FGroups[AFromGroup].Items.Count) then Exit;
  it := FGroups[AFromGroup].Items[AFromItem];
  dst := FGroups[AToGroup].Items;
  ResolveSelection;
  wasSelected := (FSelGroup = AFromGroup) and (FSelItem = AFromItem);
  { The keyboard's row is remembered by object: every row after a moved one shifts. }
  keyGroup := nil;
  keyItem := nil;
  if (FKeyGroup >= 0) and (FKeyGroup < FGroups.Count) then
  begin
    keyGroup := FGroups[FKeyGroup];
    if (FKeyItem >= 0) and (FKeyItem < keyGroup.Items.Count) then
      keyItem := keyGroup.Items[FKeyItem];
  end;
  BeginUpdate;
  try
    if AFromGroup <> AToGroup then
    begin
      if AToItem < 0 then AToItem := 0;
      if AToItem > dst.Count then AToItem := dst.Count;
      it.Collection := dst;        // appended, with an ID of the new group
      it.Index := AToItem;
      if keyItem = it then keyGroup := FGroups[AToGroup];
    end
    else
    begin
      if AToItem < 0 then AToItem := 0;
      if AToItem >= dst.Count then AToItem := dst.Count - 1;
      if AToItem = AFromItem then Exit;
      it.Index := AToItem;
    end;
    if wasSelected then
    begin
      FSelGroup := AToGroup;
      FSelItem := it.Index;
      FSelGroupID := FGroups[AToGroup].ID;
      FSelItemID := it.ID;
    end;
    if keyGroup <> nil then
    begin
      FKeyGroup := keyGroup.Index;
      if keyItem <> nil then FKeyItem := keyItem.Index;
    end;
    GroupsChanged;
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomListGroupPanel.MoveGroup(AFromIndex, AToIndex: Integer);
var
  keyGroup: TTyListGroup;
begin
  if (AFromIndex < 0) or (AFromIndex >= FGroups.Count) then Exit;
  if AToIndex < 0 then AToIndex := 0;
  if AToIndex >= FGroups.Count then AToIndex := FGroups.Count - 1;
  if AFromIndex = AToIndex then Exit;
  if IsEditing then EndEdit(True);   // moving rows ends a rename
  keyGroup := nil;
  if (FKeyGroup >= 0) and (FKeyGroup < FGroups.Count) then keyGroup := FGroups[FKeyGroup];
  BeginUpdate;
  try
    FGroups[AFromIndex].Index := AToIndex;   // IDs travel: the selection resolves by them
    if keyGroup <> nil then FKeyGroup := keyGroup.Index;
    GroupsChanged;
  finally
    EndUpdate;
  end;
end;

{ ---- renaming ---- }

function TTyCustomListGroupPanel.IsEditing: Boolean;
begin
  Result := (FEditGroupID >= 0) and (FEditor <> nil) and FEditor.Visible;
end;

function TTyCustomListGroupPanel.EditorRect(AGroup, AItem: Integer): TRect;
var
  row: TRect;
  S: TTyStyleSet;
  P: TTyPainter;
  ir, tr: TRect;
  st: TTyButtonDrawState;
  part: TTyListGroupPart;
  lead: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  row := RowRect(AGroup, AItem);
  if row.Bottom <= row.Top then Exit;
  if AItem < 0 then
  begin
    { The header's caption: past its padding and icon, short of the chevron's slot. }
    S := PartStyle('TyListGroupHeader', StyleClass, [tysNormal]);
    lead := MulDiv(S.Padding.Left, Font.PixelsPerInch, 96);
    if (FImages <> nil) and (FGroups[AGroup].ImageIndex >= 0) then
      Inc(lead, MulDiv(ActiveController.Metric(TyListGroupIconSizeVar, TyListGroupDefaultIconSize)
        + ActiveController.Metric(TyListGroupIconGapVar, TyListGroupDefaultIconGap), Font.PixelsPerInch, 96));
    Result := Rect(row.Left + lead, row.Top,
      row.Right - MulDiv(S.Padding.Right + ActiveController.Metric(TyListGroupChevronSizeVar,
        TyListGroupDefaultChevronSize), Font.PixelsPerInch, 96), row.Bottom);
  end
  else
  begin
    { The item's caption, where PaintItem puts it. }
    part.Kind := lgpItem;
    part.GroupIndex := AGroup;
    part.ItemIndex := AItem;
    st := ItemDrawState(part);
    P := TTyPainter.Create;
    try
      P.BeginPaint(nil, Rect(0, 0, 1, 1), Font.PixelsPerInch);
      PaintItem(P, FGroups[AGroup].Items[AItem], row, st, False, False, False, ir, tr);
      P.EndPaint;
    finally
      P.Free;
    end;
    Result := tr;
    if Result.Right <= Result.Left then
      Result := Rect(row.Left, row.Top, row.Right, row.Bottom);
  end;
  if Result.Right < Result.Left + 8 then Result.Right := Result.Left + 8;
end;

procedure TTyCustomListGroupPanel.BeginEdit(AGroupIndex, AItemIndex: Integer);
var
  allow: Boolean;
  r: TRect;
  txt: string;
begin
  if FReadOnly or FCollapsed or (csDesigning in ComponentState) then Exit;
  if (AGroupIndex < 0) or (AGroupIndex >= FGroups.Count) then Exit;
  if AItemIndex >= FGroups[AGroupIndex].Items.Count then Exit;
  if not RowAvailable(AGroupIndex, AItemIndex) or not FGroups[AGroupIndex].Visible then Exit;
  if AItemIndex >= 0 then
  begin
    if (FGroups[AGroupIndex].Items[AItemIndex].Kind <> lgikItem)
      or not FGroups[AGroupIndex].Items[AItemIndex].Visible
      or not FGroups[AGroupIndex].Expanded then Exit;
    txt := FGroups[AGroupIndex].Items[AItemIndex].Caption;
  end
  else
    txt := FGroups[AGroupIndex].Caption;
  allow := True;
  if Assigned(FOnEditing) then FOnEditing(Self, AGroupIndex, AItemIndex, allow);
  if not allow then Exit;
  if IsEditing then EndEdit(True);
  { Into view first, so the editor lands on the row. }
  r := RowRect(AGroupIndex, AItemIndex);
  if r.Bottom > r.Top then
  begin
    Types.OffsetRect(r, 0, FScrollOffset - MulDiv(CurrentStyle.BorderWidth, Font.PixelsPerInch, 96));
    ScrollIntoView(r);
  end;
  if FEditor = nil then
  begin
    { Born on demand: a panel nobody renames never carries the child window. Hidden from the
      designer before it is ever shown. }
    FEditor := TTyEdit.Create(Self);
    FEditor.ControlStyle := FEditor.ControlStyle + [csNoDesignVisible];
    FEditor.Visible := False;
    FEditor.TabStop := False;
    FEditor.Parent := Self;
    FEditor.OnKeyDown := @EditorKeyDown;   { Enter commits, Esc cancels }
    FEditor.OnExit := @EditorExit;         { focus loss commits }
  end;
  FEditGroupID := FGroups[AGroupIndex].ID;
  if AItemIndex >= 0 then
    FEditItemID := FGroups[AGroupIndex].Items[AItemIndex].ID
  else
    FEditItemID := -1;
  FEditor.Controller := Self.Controller;
  FEditor.Text := txt;
  FEditor.BoundsRect := EditorRect(AGroupIndex, AItemIndex);
  FEditor.Visible := True;
  try
    if CanFocus and FEditor.CanFocus then FEditor.SetFocus;
  except
    // headless / no-handle: ignore
  end;
  if FEditor.CanFocus then FEditor.SelectAll;
end;

procedure TTyCustomListGroupPanel.EndEdit(ACommit: Boolean);
var
  g, i, gi, ii: Integer;
  txt: string;
  wasFocused: Boolean;
begin
  if (FEditor = nil) or (FEditGroupID < 0) or FEndingEdit then Exit;
  FEndingEdit := True;
  try
    txt := FEditor.Text;
    wasFocused := FEditor.Focused;
    gi := -1;
    ii := -1;
    for g := 0 to FGroups.Count - 1 do
      if FGroups[g].ID = FEditGroupID then
      begin
        gi := g;
        if FEditItemID >= 0 then
        begin
          for i := 0 to FGroups[g].Items.Count - 1 do
            if FGroups[g].Items[i].ID = FEditItemID then ii := i;
          if ii < 0 then gi := -1;    // the item is gone
        end;
        Break;
      end;
    FEditGroupID := -1;
    FEditItemID := -1;
    FEditor.Visible := False;
    if wasFocused then
      try
        if CanFocus then SetFocus;
      except
      end;
    if ACommit and (gi >= 0) then
    begin
      if Assigned(FOnEdited) then FOnEdited(Self, gi, ii, txt);
      if txt <> '' then     // '' after the handler abandons the rename
      begin
        if ii >= 0 then FGroups[gi].Items[ii].Caption := txt
        else FGroups[gi].Caption := txt;
      end;
    end;
    RequestViewUpdate;
  finally
    FEndingEdit := False;
  end;
end;

procedure TTyCustomListGroupPanel.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_RETURN: begin EndEdit(True); Key := 0; end;
    VK_ESCAPE: begin EndEdit(False); Key := 0; end;
  end;
end;

procedure TTyCustomListGroupPanel.EditorExit(Sender: TObject);
begin
  { During teardown the groups may already be gone: never commit into them. }
  if csDestroying in ComponentState then Exit;
  if (FEditGroupID >= 0) and not FEndingEdit then EndEdit(True);
end;

procedure TTyCustomListGroupPanel.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
