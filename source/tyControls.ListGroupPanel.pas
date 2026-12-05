unit tyControls.ListGroupPanel;
{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, ImgList,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.ImageCollection,
  tyControls.ImageDraw;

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
    procedure SetCaption(const AValue: TCaption);
    procedure SetImageIndex(AValue: Integer);
    procedure SetKind(AValue: TTyListGroupItemKind);
    procedure SetVisible(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure AvailabilityChanged;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    property Caption: TCaption read FCaption write SetCaption;
    property ImageIndex: Integer read FImageIndex write SetImageIndex default -1;
    { The stable routing key for click handlers: indexes drift when groups or items
      are added and removed, a Tag does not. Invisible, so no repaint on write. }
    property Tag: PtrInt read FTag write FTag default 0;
    property Kind: TTyListGroupItemKind read FKind write SetKind default lgikItem;
    property Visible: Boolean read FVisible write SetVisible default True;
    property Enabled: Boolean read FEnabled write SetEnabled default True;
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
    HeaderHeight/ItemHeight. All colours and sizes are theme-driven. }

  TTyCustomListGroupPanel = class(TTyCustomControl)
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
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #143: Up and Down walk the rows, headers and the items of open groups, Home and End go
      to the ends; an item the keyboard reaches is selected, as a click selects it. Left goes
      from an item to its header and closes an open one, Right opens a closed header and goes
      on to its first item, Space opens or closes a header. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure Resize; override;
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
    property Align;
    property Anchors;
  end;

implementation

uses
  tyControls.ToolBar;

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
    AvailabilityChanged;
  end
  else
    inherited Assign(ASource);
end;

function TTyListGroupItem.GetDisplayName: string;
begin
  if FCaption <> '' then Result := FCaption else Result := inherited GetDisplayName;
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

function BuildListGroupParts(const AGroups: TTyListGroupShapes;
  AHeaderH, AItemHeight, AClientW: Integer; AModel: TTyListGroups;
  ASeparatorHeight: Integer): TTyListGroupParts;
var
  g, it, y, n, hh, ih, sh, rowH: Integer;
  items: TTyListGroupItems;
begin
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
    for it := 0 to AGroups[g].ItemCount - 1 do
    begin
      if (items <> nil) and not items[it].Visible then Continue;
      if (items <> nil) and (items[it].Kind = lgikSeparator) then
      begin
        Result[n].Kind := lgpSeparator;
        rowH := sh;
      end
      else
      begin
        Result[n].Kind := lgpItem;
        rowH := ih;
      end;
      Result[n].GroupIndex := g;
      Result[n].ItemIndex := it;
      Result[n].Rect := Rect(0, y, AClientW, y + rowH);
      Inc(y, rowH);
      Inc(n);
    end;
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
begin
  ResolveSelection;
  if FScrollClampPending then
  begin
    FScrollClampPending := False;
    ClampScroll;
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
begin
  { Painting and interaction use the same band heights at their respective PPIs. }
  Result := BuildListGroupParts(BuildShapes, EffHeaderHPx(APPI), EffItemHPx(APPI), AWidth,
    FGroups, EffSeparatorHPx(APPI));
end;

function TTyCustomListGroupPanel.MaxScrollOffset: Integer;
var
  contentH, bw: Integer;
begin
  contentH := TyListGroupContentHeight(BuildLayout(Font.PixelsPerInch, Width));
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
end;

procedure TTyCustomListGroupPanel.KeyDown(var Key: Word; Shift: TShiftState);
var
  parts: TTyListGroupParts;
  cur, next: Integer;
begin
  inherited KeyDown(Key, Shift);
  if (Key = 0) or not IsEnabled or (Shift * [ssCtrl, ssAlt] <> []) then Exit;
  parts := BuildLayout(Font.PixelsPerInch, Width);
  if Length(parts) = 0 then Exit;
  cur := KeyPartIndex(parts);
  case Key of
    VK_UP:
      begin
        if cur < 0 then cur := Length(parts);
        cur := AdjacentInteractivePart(parts, cur, -1);
      end;
    VK_DOWN:
      cur := AdjacentInteractivePart(parts, cur, 1);
    VK_HOME: cur := AdjacentInteractivePart(parts, -1, 1);
    VK_END: cur := AdjacentInteractivePart(parts, Length(parts), -1);
    VK_LEFT:
      if cur >= 0 then
        if parts[cur].Kind = lgpItem then
        begin
          while (cur > 0) and (parts[cur].Kind <> lgpHeader) do Dec(cur);
        end
        else if GroupExpanded(parts[cur].GroupIndex) then
          ToggleGroup(parts[cur].GroupIndex);
    VK_RIGHT:
      if (cur >= 0) and (parts[cur].Kind = lgpHeader) then
        if not GroupExpanded(parts[cur].GroupIndex) then
          ToggleGroup(parts[cur].GroupIndex)
        else
        begin
          next := AdjacentInteractivePart(parts, cur, 1);
          if parts[next].Kind = lgpItem then cur := next;
        end;
    VK_SPACE:
      if (cur >= 0) and (parts[cur].Kind = lgpHeader) then
        ToggleGroup(parts[cur].GroupIndex);
  else
    Exit;
  end;
  Key := 0;
  if cur < 0 then Exit;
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
  parts := BuildLayout(Font.PixelsPerInch, Width);
  // Map device Y -> content Y: undo the top-border inset the paint adds, then add the scroll.
  hit := TyListGroupHitTest(parts, Point(X, Y - bw + FScrollOffset));
  if hit.Hit and RowAvailable(hit.GroupIndex, hit.ItemIndex) then
  begin
    FKeyGroup := hit.GroupIndex;   // the keyboard goes on from the row the user clicked
    FKeyItem := hit.ItemIndex;
    if hit.Kind = lgpHeader then
      ToggleGroup(hit.GroupIndex)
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

procedure TTyCustomListGroupPanel.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  parts: TTyListGroupParts;
  hit: TTyListGroupHit;
  newKind: TTyListGroupPartKind;
  newGroup, newItem, bw: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  parts := BuildLayout(Font.PixelsPerInch, Width);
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
  if FScrollOffset <> old then RequestViewUpdate;
  Result := True;
end;

procedure TTyCustomListGroupPanel.Resize;
begin
  inherited Resize;
  RequestViewUpdate(True, False);
end;

procedure TTyCustomListGroupPanel.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  BoxStyle, HdrStyle, ItemStyle: TTyStyleSet;
  separatorFill: TTyFill;
  R, partR, textR, chevRect, pillR, ruleR: TRect;
  parts: TTyListGroupParts;
  i, chevSize, insetPx, indentPx, contentL, trigH, railIcon, railX, railSep, rulePx: Integer;
  states: TTyStateSet;
  kind: TTyGlyphKind;
  savedClip, trigR: TRect;
  cap: string;
  selected, hovered, leftSider, separatorReady: Boolean;
  panelEnabled, rowDisabled, separatorDisabled: Boolean;

  // The leading edge is the icon slot, or the caption start on an iconless row.
  function ItemContentRect(const ARow: TRect; const AStyle: TTyStyleSet): TRect;
  begin
    Result := ARow;
    Inc(Result.Left, insetPx + P.Scale(AStyle.Padding.Left) + indentPx);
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

begin
  ResolveSelection;
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    BoxStyle := CurrentStyle;
    DrawFrame(P, R, BoxStyle);

    chevSize := P.Scale(ActiveController.Metric(TyListGroupChevronSizeVar, TyListGroupDefaultChevronSize));
    insetPx := P.Scale(StyleMetric(TyListGroupItemInsetVar, TyListGroupDefaultItemInset));
    if insetPx < 0 then insetPx := 0;
    if FCollapsed then
    begin
      railIcon := P.Scale(ActiveController.Metric(TyListGroupIconSizeVar, TyListGroupDefaultIconSize));
      if railIcon < 1 then railIcon := 1;
      railX := (R.Left + R.Right - railIcon) div 2;
    end
    else
      indentPx := P.Scale(StyleMetric(TyListGroupItemIndentVar, TyListGroupDefaultItemIndent));

    // Recompute the layout in DEVICE space using APPI (RenderTo may be called with a test
    // PPI that differs from Font.PixelsPerInch), so paint geometry == the pure layout.
    parts := BuildLayout(APPI, R.Right - R.Left);
    separatorReady := False;
    panelEnabled := IsEnabled;

    // Clip everything to the frame interior so scrolled content never paints over the border.
    // Rows additionally stop ABOVE the collapse-trigger band: it owns the bottom strip, and
    // MaxScrollOffset grants the same height back so the last row stays fully reachable.
    trigH := EffTriggerHPx(APPI);
    savedClip := P.Bitmap.ClipRect;
    P.Bitmap.ClipRect := P.Dev(Rect(R.Left + P.Scale(BoxStyle.BorderWidth),
      R.Top + P.Scale(BoxStyle.BorderWidth),
      R.Right - P.Scale(BoxStyle.BorderWidth),
      R.Bottom - P.Scale(BoxStyle.BorderWidth) - trigH));   // layer px (#83)

    for i := 0 to High(parts) do
    begin
      // Inset content down past the top border (so the first row isn't clipped behind it), then
      // shift up by the scroll offset. Paired with MaxScrollOffset's interior-height range, both
      // the first row's top and the last row's bottom become fully reachable.
      partR := parts[i].Rect;
      OffsetRect(partR, 0, P.Scale(BoxStyle.BorderWidth) - FScrollOffset);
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
        selected := (parts[i].GroupIndex = FSelGroup) and (parts[i].ItemIndex = FSelItem);
        hovered := (FHoverKind = lgpItem) and (FHoverGroup = parts[i].GroupIndex)
          and (FHoverItem = parts[i].ItemIndex);
        states := [];
        if rowDisabled then Include(states, tysDisabled)
        else if selected then Include(states, tysActive)
        else if hovered then Include(states, tysHover)
        else Include(states, tysNormal);
        // Its OWN key (was TyListItem, shared with every list): so a selected item can be a
        // soft INSET ROUNDED pill instead of a full-bleed saturated bar.
        ItemStyle := PartStyle('TyListGroupItem', StyleClass, states,
          not selected);   // the panel's font (#113); the selected item keeps its ink

        // The pill: inset from the row's four edges (so it floats, not a full-width bar) and
        // rounded by the style's own border-radius. Inset/radius are theme-driven — that is the
        // single biggest difference from the old hard bar.
        pillR := Rect(partR.Left + insetPx, partR.Top + insetPx div 2,
          partR.Right - insetPx, partR.Bottom - insetPx div 2);
        if tpBackground in ItemStyle.Present then
          P.FillBackground(pillR, ItemStyle.Background, TyEffectiveCorners(ItemStyle));

        // Collapsed rail: the selection pill stays (narrow), the icon centres, and the
        // caption and hierarchy indent are dropped.
        if FCollapsed then
        begin
          if DrawRowIcon(P, railX, partR.Top, partR.Bottom - partR.Top,
            ItemImageIndex(parts[i].GroupIndex, parts[i].ItemIndex), ItemStyle.TextColor, rowDisabled) = railX then
            // No icon: the caption's first glyph keeps the slot identifiable.
            P.DrawText(partR, TyListGroupRailChar(ItemCaption(parts[i].GroupIndex, parts[i].ItemIndex)),
              ItemStyle.FontName, ResolveFontSize(ItemStyle), ItemStyle.FontWeight,
              ItemStyle.TextColor, taCenter, tlCenter, False);
          Continue;
        end;

        // Content inside the pill: the caption's own padding + a HIERARCHY INDENT (a child sits
        // clearly deeper than its group header), then the optional icon, then the caption. The
        // indent is its own token — NOT the pill inset — so the step is tunable independently of
        // how far the pill floats off the edges.
        textR := ItemContentRect(partR, ItemStyle);
        textR.Left := DrawRowIcon(P, textR.Left, partR.Top, partR.Bottom - partR.Top,
          ItemImageIndex(parts[i].GroupIndex, parts[i].ItemIndex), ItemStyle.TextColor, rowDisabled);
        cap := ItemCaption(parts[i].GroupIndex, parts[i].ItemIndex);
        P.DrawText(textR, cap, ItemStyle.FontName, ResolveFontSize(ItemStyle),
          ItemStyle.FontWeight, ItemStyle.TextColor, taLeftJustify, tlCenter, True);
      end;
    end;

    // The collapse-trigger band, under the rows and inside the border. Dressed by the
    // group-header key (normal state) so a skin that tints headers tints the trigger with
    // them; the chevron points where a click will take the edge — away from the content
    // when expanded, back over it when collapsed — mirrored for a right-docked sider.
    if trigH > 0 then
    begin
      P.Bitmap.ClipRect := P.Dev(Rect(R.Left + P.Scale(BoxStyle.BorderWidth),
        R.Top + P.Scale(BoxStyle.BorderWidth),
        R.Right - P.Scale(BoxStyle.BorderWidth),
        R.Bottom - P.Scale(BoxStyle.BorderWidth)));   // layer px (#83)
      trigR := Rect(R.Left + P.Scale(BoxStyle.BorderWidth),
        R.Bottom - P.Scale(BoxStyle.BorderWidth) - trigH,
        R.Right - P.Scale(BoxStyle.BorderWidth),
        R.Bottom - P.Scale(BoxStyle.BorderWidth));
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
end;

procedure TTyCustomListGroupPanel.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
