unit tyControls.ListView;
{$mode objfpc}{$H+}
{ TTyListView — a custom-drawn, virtual-capable list/report view.

  Design: docs/superpowers/specs/2026-07-10-listview-design.md
  Plan  : docs/superpowers/plans/2026-07-10-listview-sp1.md (task 2 contract)

  Two coordinate systems run through this control and mixing them is the classic
  source of bugs, so every conversion site is commented with its direction:

    - item index    : stable, 0..ItemCount-1, independent of the sort order. EVERY
                      public/published member and EVERY event speaks only this.
    - display pos   : the (possibly sorted) visual slot, 0..ItemCount-1. It never
                      leaves the private/protected layer; it is what the pure
                      tyControls.ListView.Layout functions take and return.

  FOrder[displayPos] = itemIndex  (display -> item; identity when unsorted)
  FRank [itemIndex ] = displayPos  (item -> display; the O(1) inverse)

  Sorting only permutes FOrder; it never mutates Items and never calls a write
  method, because a shell data source is immutable. Selection is a bit array keyed
  by ITEM index, so it survives a re-sort and a view switch untouched.

  All geometry comes from tyControls.ListView.Layout: TyListItemRect is the single
  source of a cell rect and TyListItemAt is its verified inverse — this control
  never computes a cell rect by hand. Theming: the control owns its own key family
  (GetStyleTypeKey = 'TyListView'); see that method for the part list. }
interface
uses
  Classes, SysUtils, ImgList, Types, Math, DateUtils, Controls, Graphics, LCLType, LMessages,
  { ComCtrls: LCL's own TCustomDrawStage and THitTests, so a ported `Stage = cdPostPaint` and
    `htOnStateIcon in LV.GetHitTestInfoAt(X, Y)` compile as written (#412/#413). Before
    tyControls.Columns, whose sdAscending / sdDescending must win over ComCtrls' own. }
  ComCtrls,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.ScrollBar, tyControls.Columns, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.Edit, tyControls.ComboBox, tyControls.ListView.Layout;

const
  { The RowHeight property's default, in logical px. Public because a published property's
    `default` directive needs a compile-time constant visible where the property is declared. }
  TyLvRowHeight = 22;
  { Row-checkbox edge length, in logical px (DPI-scaled at paint time). }
  TyLvCheckPx = 14;
  { One sideways step of the report's Left / Right keys, in logical px (#165); the tilt wheel
    goes three. }
  TyLvSideStep = 16;

type
  { Per-item state flags. lisChecked/lisCut are surfaced through GetItemState so a
    theme/renderer can react; checkboxes ARE drawn (RenderCheckBox); this note used to say they were not. }
  TTyListItemState  = (lisChecked, lisCut, lisDisabled);
  TTyListItemStates = set of TTyListItemState;

  TTyCustomListView = class;   { forward }
  TTyListView  = class;   { forward }
  TTyListItems = class;   { forward }

  { ===================================================================
    TTyListItem — one row of the built-in collection (non-virtual mode)
    =================================================================== }
  TTyListItem = class(TCollectionItem)
  private
    FCaption:    TCaption;
    FSubItems:   TStrings;
    FImageIndex: Integer;             { last written BY index; a fallback view (see ImageIndex) }
    FImageName:  string;              { durable key; resolves against Large- or SmallImages }
    FImageIndexPending: Boolean;
    FData:       Pointer;
    FStates:     TTyListItemStates;
    FGroupIndex: Integer;
    FStateRow:   Integer;   { row owning this item's selection/focus at the last remap }
    FStateIndex:   Integer;   { #413 }
    FOverlayIndex: Integer;   { #413 }
    FIndent:       Integer;   { #414 }
    FHint:         TCaption;    { #414 }
    function  OwnerImages: TCustomImageList;
    procedure SetStateIndex(AValue: Integer);
    procedure SetOverlayIndex(AValue: Integer);
    procedure SetIndent(AValue: Integer);
    procedure SetCaption(const AValue: TCaption);
    procedure SetSubItems(AValue: TStrings);
    function  GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    function  ImageIndexIsStored: Boolean;
    procedure SetStates(AValue: TTyListItemStates);
    procedure SetGroupIndex(AValue: Integer);
    procedure SubItemsChanged(Sender: TObject);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    { Turn a pending ImageIndex into its durable name against the view's list; called by
      TTyListView.SetLargeImages/SetSmallImages when a list arrives after the items. }
    procedure ResolveImageIndex;
    { Opaque per-item payload; not streamed. }
    property Data: Pointer read FData write FData;
    { Item state flags (checked/cut/disabled). Public (not published) — the built-in
      GetItemState reads it; the design-time contract only publishes text/image. }
    property States: TTyListItemStates read FStates write SetStates;
  published
    property Caption:    TCaption  read FCaption    write SetCaption;
    { Columns 1..N (column 0 is Caption). }
    property SubItems:   TStrings read FSubItems  write SetSubItems;
    { The item icon BY NAME -- the durable key, resolved against the view's LargeImages (or
      SmallImages when there is no large list). LCL keeps the two lists parallel, so one name is
      right for both. Name-keyed against one of ours (survives a reorder); inert on a foreign
      list. '' = none. }
    property ImageName:  string  read FImageName  write SetImageName;
    { The item icon BY POSITION -- a view of ImageName. Streams only when a name cannot hold it. }
    property ImageIndex: Integer read GetImageIndex write SetImageIndex stored ImageIndexIsStored default -1;
    { Which group (index into TTyListView.Groups) owns this item, or -1 for the implicit
      headerless bucket. Only consulted when GroupView is on and the built-in collection is
      the data source; OwnerData routes through OnGetItemGroup instead. }
    property GroupIndex: Integer read FGroupIndex write SetGroupIndex default -1;
    { #413. The image of the view's StateImages drawn left of the item's icon, -1 for
      none. VCL's "check box made of state images": read where a click landed with
      GetHitTestInfoAt (htOnStateIcon) and step this index in OnMouseDown / OnClick. }
    property StateIndex: Integer read FStateIndex write SetStateIndex default -1;
    { #413. An image of the SAME list as the item's icon (LargeImages or SmallImages, as
      the view shows) drawn over the icon -- a shortcut arrow, a lock. -1 for none. VCL
      indexes a separate overlay table of the image list; here it is a plain image index. }
    property OverlayIndex: Integer read FOverlayIndex write SetOverlayIndex default -1;
    { #414. How far the report view's item column is indented, in small-icon widths. }
    property Indent: Integer read FIndent write SetIndent default 0;
    { #414. Shown as the hint while the pointer is over this item (with ShowHint on);
      OnInfoTip can change it. '' = the control's own Hint. }
    property Hint: TCaption read FHint write FHint;
  end;

  { ===================================================================
    TTyListItems — the built-in item collection
    =================================================================== }
  { WHICH item the collection is telling us about, and what happened to it. Used only to
    reach the control (which republishes it as OnInsert / OnDeletion); the app never sees
    this type. FPC fires cnAdded AFTER the item joins the list and cnExtracting BEFORE it
    leaves (collect.inc:200-226), so AItem.Index is valid in both directions -- which is
    what makes an index-carrying notification possible at all. }
  TTyListItemsNotifyEvent = procedure(Sender: TObject; AItem: TCollectionItem;
    AAction: TCollectionNotification) of object;

  TTyListItems = class(TCollection)
  private
    FOwner:    TPersistent;
    FOnChange: TNotifyEvent;
    FOnItemNotify: TTyListItemsNotifyEvent;
    FEndingUpdate: Boolean;
    function GetItem(AIndex: Integer): TTyListItem;
    procedure SetItem(AIndex: Integer; AValue: TTyListItem);
  protected
    function GetOwner: TPersistent; override;
    procedure Notify(Item: TCollectionItem; Action: TCollectionNotification); override;
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    function Add: TTyListItem;
    procedure EndUpdate; override;
    property Items[AIndex: Integer]: TTyListItem read GetItem write SetItem; default;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnItemNotify: TTyListItemsNotifyEvent read FOnItemNotify write FOnItemNotify;
  end;

  { ===================================================================
    TTyListGroup / TTyListGroups — the grouping model (SP2b)

    Groups are ALWAYS a real collection, even under OwnerData: only the items are
    virtualised, never the (always small) group list. A group is addressed by its GROUP
    index — its position in the collection — which is what GroupIndex / OnGetItemGroup /
    OnGroupCollapsed speak; it is never a display position.
    =================================================================== }
  TTyListGroup = class(TCollectionItem)
  private
    FCaption:   TCaption;
    FCollapsed: Boolean;
    FFooter:      TCaption;     { #414 }
    FFooterAlign: TAlignment;   { #414 }
    FTitleImage:  Integer;      { #414 }
    procedure SetCaption(const AValue: TCaption);
    procedure SetCollapsed(AValue: Boolean);
    procedure SetFooter(const AValue: TCaption);
    procedure SetFooterAlign(AValue: TAlignment);
    procedure SetTitleImage(AValue: Integer);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    property Caption:   TCaption  read FCaption   write SetCaption;
    property Collapsed: Boolean read FCollapsed write SetCollapsed default False;
    { #414. A line of text under the group's items ('' = no footer band). Hidden while the
      group is collapsed. It resolves 'TyListViewGroupFooter', else the group band's ink. }
    property Footer: TCaption read FFooter write SetFooter;
    property FooterAlign: TAlignment read FFooterAlign write SetFooterAlign default taLeftJustify;
    { #414. An image of the view's GroupHeaderImages drawn in the group band before the
      caption; -1 for none. VCL: TListGroup.TitleImage. }
    property TitleImage: Integer read FTitleImage write SetTitleImage default -1;
  end;

  TTyListGroups = class(TCollection)
  private
    FOwner:    TPersistent;
    FOnChange: TNotifyEvent;
    function GetItem(AIndex: Integer): TTyListGroup;
    procedure SetItem(AIndex: Integer; AValue: TTyListGroup);
  protected
    function GetOwner: TPersistent; override;
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    function Add: TTyListGroup;
    property Items[AIndex: Integer]: TTyListGroup read GetItem write SetItem; default;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { Events. Every AIndex/AColumn is an ITEM index / column index; a var out-param is
    the LCL convention (mirrors TListView's owner-data events). }
  TTyListGetTextEvent  = procedure(Sender: TObject; AIndex, AColumn: Integer;
                                   var AText: string) of object;
  TTyListGetImageEvent = procedure(Sender: TObject; AIndex, AColumn: Integer;
                                   var AImageIndex: Integer) of object;
  TTyListGetStateEvent = procedure(Sender: TObject; AIndex: Integer;
                                   var AStates: TTyListItemStates) of object;
  TTyListCompareEvent  = procedure(Sender: TObject; AIndex1, AIndex2, AColumn: Integer;
                                   var ACompare: Integer) of object;
  TTyListColumnEvent   = procedure(Sender: TObject; AColumn: Integer) of object;
  TTyListItemEvent     = procedure(Sender: TObject; AIndex: Integer) of object;

  { WHAT changed about an item. Mirrors LCL's TItemChange (comctrls.pp:1286) value for
    value, so a `case AChange of ctText/ctImage/ctState` lifted out of a TListView handler
    compiles here unedited. Without it OnChange could only say "something moved" and the
    host had to re-read the whole control to find out what.

    ctImage is declared for that parity but the BUILT-IN data paths never raise it: this
    control owns no per-item image mutator (an image is whatever the data source answers
    for GetItemImageIndex). A descendant that does own one raises it through the protected
    DoChange. LCL is in the same position off Windows, where the native notification it
    derives ctImage from never arrives. }
  TTyItemChange = (ctText, ctImage, ctState);

  { Selection notification. LCL: TLVSelectItemEvent (comctrls.pp:1323) = (Sender, Item,
    Selected); Item is an ITEM index here, as everywhere in this control.
    ASelected is what makes the event usable: it fires for BOTH directions, so a host can
    tell "row 3 was chosen" from "row 3 was abandoned". Without it the abandoned row was
    never reported at all and a host had to diff the selection itself. }
  TTyListSelectItemEvent = procedure(Sender: TObject; AIndex: Integer;
                                     ASelected: Boolean) of object;

  { Item-change notification / veto. LCL: TLVChangeEvent / TLVChangingEvent
    (comctrls.pp:1292 / 1294).
    AIndex is an ITEM index, or -1 for a bulk change with no single subject (Select All,
    Clear Selection, a rubber-band sweep, a MultiSelect collapse) — exactly LCL's
    `iItem < 0 -> Item = nil` in customlistview.inc:337.
    OnChanging runs BEFORE the change and vetoes it by clearing AAllowChange; the control
    then leaves the selection untouched and never raises OnChange/OnSelectItem. }
  { An item was inserted, or is ABOUT to be deleted. LCL: TLVDeletedEvent /
    TLVInsertEvent (comctrls.pp:1313/1320), published as OnDeletion / OnInsert.
    AIndex is an ITEM index, valid for the duration of the call.

    OnDeletion is the only moment at which an item's Data payload is still reachable and
    the row is still there. Without it a collection holding owned objects in Data leaked
    every one of them: TTyListItems is a TCollection whose Notify is protected and already
    consumed internally, so short of subclassing the collection there was no hook at all. }
  TTyListItemNotifyEvent = procedure(Sender: TObject; AIndex: Integer) of object;

  TTyListChangeEvent   = procedure(Sender: TObject; AIndex: Integer;
                                   AChange: TTyItemChange) of object;
  TTyListChangingEvent = procedure(Sender: TObject; AIndex: Integer;
                                   AChange: TTyItemChange;
                                   var AAllowChange: Boolean) of object;

  { Grouping events (SP2b). OnGetItemGroup resolves an ITEM index to a GROUP index in
    OwnerData mode (var out-param, LCL convention; leave -1 for the implicit bucket).
    OnGroupCollapsed fires AFTER a header click toggled a group's Collapsed state and
    carries that GROUP index. }
  TTyListGetGroupEvent = procedure(Sender: TObject; AIndex: Integer;
                                   var AGroup: Integer) of object;
  TTyListGroupEvent    = procedure(Sender: TObject; AGroup: Integer) of object;

  { Inline-rename events. AIndex is an ITEM index. OnEditing can veto (AAllow := False);
    OnEdited may rewrite the committed text (var AText) and treats '' as "abandon". }
  TTyListEditingEvent  = procedure(Sender: TObject; AIndex: Integer;
                                   var AAllow: Boolean) of object;
  TTyListEditedEvent   = procedure(Sender: TObject; AIndex: Integer;
                                   var AText: string) of object;

  { #413/#414. One integer an OwnerData list answers for an item: its state image
    (OnGetItemStateIndex), its overlay (OnGetItemOverlayIndex), its indent
    (OnGetItemIndent). AValue arrives seeded with "none" (-1, -1, 0). The collection
    reads the item's own StateIndex / OverlayIndex / Indent instead. }
  TTyListItemValueEvent = procedure(Sender: TObject; AIndex: Integer;
                                    var AValue: Integer) of object;

  { #414. The hint for the item under the pointer. AInfoTip arrives holding the item's
    Hint ('' in OwnerData mode); '' after the handler means "no item hint" and the
    control's own Hint shows instead. VCL: TLVInfoTipEvent. }
  TTyListInfoTipEvent = procedure(Sender: TObject; AIndex: Integer;
                                  var AInfoTip: string) of object;

  { #414. A right click on a column header. APoint is in client coordinates. VCL:
    TLVColumnRClickEvent (Sender, Column, Point). }
  TTyListColumnRClickEvent = procedure(Sender: TObject; AColumn: Integer;
                                       APoint: TPoint) of object;

  { #412. Custom draw, VCL's / LCL's shape with the canvas as a parameter (the library's
    owner-draw convention, see TTyDrawItemEvent in tyControls.ComboBox).

    The handler runs BEFORE the control paints the item and may do either of two things:
      - tweak ACanvas.Font (colour, style, name, size) and ACanvas.Brush.Color and leave
        ADefaultDraw True: the control then paints the item itself, with that font and,
        when the brush colour changed, on that background;
      - paint the item itself and set ADefaultDraw := False: the control paints nothing
        for it.
    ACanvas arrives with Font and Brush set to what the control would use, clipped to
    ARect (the item's cell in client coordinates). AState: odSelected, odFocused,
    odDisabled / odGrayed, odHotLight, odChecked. Works in every ViewStyle.

    The SubItem form is for the report view's other columns (ASubItem = the column index,
    1..ColumnCount-1; column 0 is the item's, as in VCL), its ARect that column's cell.
    The Advanced forms add the stage: cdPrePaint is the same call as the plain one,
    cdPostPaint comes after the item was painted, for drawing on top. The control-wide
    pair (OnCustomDraw / OnAdvancedCustomDraw) wraps the whole item area: ADefaultDraw :=
    False before the paint leaves every item unpainted. }
  TTyListCustomDrawEvent = procedure(Sender: TObject; ACanvas: TCanvas; ARect: TRect;
    var ADefaultDraw: Boolean) of object;
  TTyListAdvancedCustomDrawEvent = procedure(Sender: TObject; ACanvas: TCanvas; ARect: TRect;
    AStage: TCustomDrawStage; var ADefaultDraw: Boolean) of object;
  TTyListCustomDrawItemEvent = procedure(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
    ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean) of object;
  TTyListAdvancedCustomDrawItemEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    AIndex: Integer; ARect: TRect; AState: TOwnerDrawState; AStage: TCustomDrawStage;
    var ADefaultDraw: Boolean) of object;
  TTyListCustomDrawSubItemEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    AIndex, ASubItem: Integer; ARect: TRect; AState: TOwnerDrawState;
    var ADefaultDraw: Boolean) of object;
  TTyListAdvancedCustomDrawSubItemEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    AIndex, ASubItem: Integer; ARect: TRect; AState: TOwnerDrawState;
    AStage: TCustomDrawStage; var ADefaultDraw: Boolean) of object;

  { #412. What a custom-draw handler left on the canvas, as the paint applies it to one
    item or one column: each part only when the handler changed it. }
  TTyListDrawTweak = record
    Skip:      Boolean;     { ADefaultDraw went False: paint nothing here }
    BgSet:     Boolean;     { Brush.Color changed: the cell's background }
    Bg:        TTyColor;
    InkSet:    Boolean;     { Font.Color changed }
    Ink:       TTyColor;
    FontSet:   Boolean;     { name, size or style changed }
    FontName:  string;
    FontSize:  Integer;
    FontWeight: Integer;
  end;
  TTyListDrawTweaks = array of TTyListDrawTweak;

  { #412. One item of a paint that custom draw or owner draw takes part in, collected by
    RenderTo and painted after the control's own layer reached the canvas. }
  TTyListPostItem = record
    Item:    Integer;
    Cell:    TRect;            { client coords }
    States:  TTyStateSet;
    OdState: TOwnerDrawState;
    Owner:   Boolean;          { OwnerDraw + OnDrawItem paints it }
    Tweak:   TTyListDrawTweak; { the item's own (OnCustomDrawItem) }
    Cols:    TTyListDrawTweaks;{ report: per column, the item's tweak overlaid by OnCustomDrawSubItem }
  end;

  { ===================================================================
    TTyListView
    =================================================================== }
  TTyCustomListView = class(TTyCustomControl, ITyScrollBarFrameHost)
  private
    { data }
    FItems:      TTyListItems;
    FItemCount:  Integer;         { OwnerData row count }
    FOwnerData:  Boolean;
    { view }
    FViewStyle:         TTyListViewStyle;
    FRowHeight:         Integer;   { logical px; explicit override (see FRowHeightExplicit) }
    FRowHeightExplicit: Boolean;   { True once a host/.lfm sets RowHeight; False = follow the
                                     theme's --row-height token (density-aware: 22 classic / 32 modern) }
    FHeader:            TTyHeader;
    FShowColumnHeaders: Boolean;
    FGridLines:         Boolean;
    FRowSelect:         Boolean;
    FHotTrack:          Boolean;
    FLargeImages:       TCustomImageList;
    FSmallImages:       TCustomImageList;
    { sort }
    FSortColumn:    Integer;
    FSortDirection: TTySortDirection;
    FSortKind:      TTyListSortKind;
    FAutoSort:      Boolean;
    FAutoSizing:    Boolean;   // reentrancy guard: ApplyAutoSize -> column width -> HeaderChanged (#125)
    { selection / focus (all keyed by ITEM index) }
    FMultiSelect: Boolean;
    FItemIndex:   Integer;        { focused item index, -1 = none }
    FAnchor:      Integer;        { shift-range anchor, item index }
    FHot:         Integer;        { hot-tracked item index, -1 = none }
    { Cursor feedback over a header divider. We RESTORE what was there rather than forcing
      crDefault, so an app that set its own Cursor keeps it once the pointer moves off the
      divider. }
    FSavedCursor:      TCursor;
    FCursorOverridden: Boolean;
    FSelected:    array of Boolean;
    { #141: each surviving item carries its old row in FStateRow. No references to
      deleted items survive until EndUpdate, even if the allocator reuses an address. }
    FStateRowCount: Integer;
    { order maps (private only) }
    FOrder:   array of Integer;   { display pos -> item index }
    FRank:    array of Integer;   { item index -> display pos }
    FSortBuf: array of Integer;   { merge-sort scratch }
    { scrolling (device pixels, both axes, 0..range) }
    FOffsetX, FOffsetY: Integer;
    FVScroll, FHScroll: TTyScrollBar;
    FScrollBarAutoHide: TTyScrollBarAutoHide;
    FSyncingScroll:     Boolean;
    { interaction state }
    { What the last MouseDown landed on. DblClick carries no coordinates, and a
      double-click in the header must not activate the focused ITEM. }
    FPressHit:     TTyListHitPart;
    { #155: the header section under the pointer (hoHotTrack) and the one pressed, -1 for
      none; a press on a section that the pointer then drags (hoDrag + coDraggable) moves
      the column instead of clicking it. }
    FHeaderHot, FHeaderPressed: Integer;
    FColDragging: Boolean;
    FColDragStartX: Integer;
    FSpringW: Integer;   { #155: the width coAutoSpring last shared out, logical px }
    FResizing:     Boolean;
    FResizeCol:    Integer;
    FResizeStartX: Integer;
    FResizeStartW: Integer;
    FMarquee:      Boolean;
    FMarqueeStart: TPoint;
    FMarqueeCur:   TPoint;
    { #253: a plain press on a selected row of a multi-selection leaves the selection as it
      is, so that a drag which begins with that press carries all of it; the row becomes the
      only selected one when the button comes up where it went down -- a file manager's
      click. FPressItem is that row (-1: no press has anything left to do), FPressPos where
      the button went down, FPressSel the selection the press left. }
    FPressItem:    Integer;
    FPressPos:     TPoint;
    FPressSel:     array of Boolean;
    { type-ahead }
    FSearchBuffer:  string;
    FSearchTime:    TDateTime;
    FSearchTimeout: Integer;
    { batching }
    FUpdateCount: Integer;
    FRefreshing: Boolean;
    { events }
    FOnGetItemText:   TTyListGetTextEvent;
    FOnGetItemImage:  TTyListGetImageEvent;
    FOnGetItemState:  TTyListGetStateEvent;
    FOnCompare:       TTyListCompareEvent;
    FOnColumnClick:   TTyListColumnEvent;
    FOnItemActivate:  TTyListItemEvent;
    FOnSelectItem:    TTyListSelectItemEvent;
    FOnChange:        TTyListChangeEvent;
    FOnChanging:      TTyListChangingEvent;
    FOnInsert:        TTyListItemNotifyEvent;
    FOnDeletion:      TTyListItemNotifyEvent;
    { checkboxes }
    FCheckboxes:      Boolean;
    FOnItemChecked:   TTyListItemEvent;
    { inline rename }
    FReadOnly:        Boolean;
    FEditor:          TTyEdit;
    { The item being edited. It is an ITEM index, never a display position, so an edit
      survives a re-sort (rule 9): the row moves, the index does not. -1 = not editing. }
    FEditItem:        Integer;
    { Re-entry guard: EndEdit hides the editor (which fires OnExit -> EndEdit again) and
      may SetFocus (another OnExit); without this the commit path recurses. }
    FEndingEdit:      Boolean;
    { The size the last Resize saw. LCL calls Resize on every layout pass, size changed or
      not, so Resize compares against these to tell a real resize (rule 4) from a pass. }
    FResizeW, FResizeH: Integer;
    FOnEditing:       TTyListEditingEvent;
    FOnEdited:        TTyListEditedEvent;
    { grouping (SP2b) }
    FGroupView:       Boolean;
    FGroups:          TTyListGroups;
    { The vertical map cached once per order/layout pass; the ONLY geometry source in
      grouped mode. FGroupMap.Groups doubles as the per-group info array (Count / Collapsed /
      HasHeader), so RefreshGroupMap can re-derive the metric-dependent Tops from it without
      re-bucketing the items. }
    FGroupMap:        TTyListGroupMap;
    FOnGetItemGroup:  TTyListGetGroupEvent;
    FOnGroupCollapsed: TTyListGroupEvent;
    { #412 owner draw / custom draw }
    FOwnerDraw:       Boolean;
    FOnDrawItem:      TTyDrawItemEvent;
    FOnCustomDraw:    TTyListCustomDrawEvent;
    FOnCustomDrawItem: TTyListCustomDrawItemEvent;
    FOnCustomDrawSubItem: TTyListCustomDrawSubItemEvent;
    FOnAdvancedCustomDraw: TTyListAdvancedCustomDrawEvent;
    FOnAdvancedCustomDrawItem: TTyListAdvancedCustomDrawItemEvent;
    FOnAdvancedCustomDrawSubItem: TTyListAdvancedCustomDrawSubItemEvent;
    { The items of the paint in progress that custom / owner draw take part in (see
      DispatchCustomDraw), and where the paint put the client's (0,0) on its canvas. }
    FPost:            array of TTyListPostItem;
    FPostCount:       Integer;
    FPaintOrigin:     TPoint;
    FPaintSize:       TPoint;    { the client size the paint in progress paints at }
    FPaintPPI:        Integer;
    FCollecting:      Boolean;   { RenderTo collects the items instead of painting them }
    { Set while one item's default content is painted for a custom-draw handler: the
      per-column tweaks RenderReportRow applies. Empty = none. }
    FColDraw:         TTyListDrawTweaks;
    { ... and the item's ground, when it goes column by column (see RenderPostItem). }
    FColFill:         TTyFill;
    FColFillSet:      Boolean;
    { #413 state images }
    FStateImages:     TCustomImageList;
    FOnGetItemStateIndex:   TTyListItemValueEvent;
    FOnGetItemOverlayIndex: TTyListItemValueEvent;
    { #414 }
    FOnGetItemIndent: TTyListItemValueEvent;
    FHideSelection:   Boolean;
    FTileSubLineCount: Integer;
    FGroupHeaderImages: TCustomImageList;
    FOnInfoTip:       TTyListInfoTipEvent;
    FHintItem:        Integer;   { the item the hint last spoke for, -1 for none }
    FOnColumnRightClick: TTyListColumnRClickEvent;
    FHeaderRPressed:  Integer;   { the header section a right press went down on, -1 }

    function BatchActive: Boolean;
    procedure RefreshItems(ALayout: Boolean);
    procedure SyncSelectionRows(AIndex: Integer = -1; AReading: Boolean = False);
    procedure ItemsCollectionChanged(Sender: TObject);
    procedure ItemsCollectionNotify(Sender: TObject; AItem: TCollectionItem;
      AAction: TCollectionNotification);
    function  GetColumns: TTyColumns;
    function  GetColumn(AIndex: Integer): TTyColumn;
    function  GetColumnCount: Integer;
    procedure HeaderChanged(Sender: TObject);
    { #125: hoAutoResize -- the Header.AutoSizeIndex column takes up the rest of the width,
      on a resize and on any header change, as TTyTreeView's does. }
    procedure ApplyHeaderAutoSize;
    { #125: the column an inline rename reads and writes -- Header.MainColumn in the report
      view, where the editor sits over it, else the caption. }
    function EditColumn: Integer;
    function HighlightRect(const ACell: TRect): TRect;
    procedure GroupsChanged(Sender: TObject);
    procedure VScrollChange(Sender: TObject);
    procedure HScrollChange(Sender: TObject);
    procedure SetScrollBarAutoHide(const AValue: TTyScrollBarAutoHide);
    { 把「指针在本控件身上」转发给两条内嵌条。见 MouseEnter。 }
    procedure NoteHostHover(AHovered: Boolean);

    procedure SetOwnerData(AValue: Boolean);
    procedure SetItemCount(AValue: Integer);
    procedure SetViewStyle(AValue: TTyListViewStyle);
    function  GetRowHeight: Integer;
    procedure SetRowHeight(AValue: Integer);
    procedure SetShowColumnHeaders(AValue: Boolean);
    procedure SetGridLines(AValue: Boolean);
    procedure SetRowSelect(AValue: Boolean);
    procedure SetHotTrack(AValue: Boolean);
    procedure SetMultiSelect(AValue: Boolean);
    procedure SetItems(AValue: TTyListItems);
    procedure SetHeader(AValue: TTyHeader);
    procedure SetSortColumn(AValue: Integer);
    procedure SetSortDirection(AValue: TTySortDirection);
    procedure SetSortKind(AValue: TTyListSortKind);
    procedure SetAutoSort(AValue: Boolean);
    procedure SetLargeImages(AValue: TCustomImageList);
    procedure SetSmallImages(AValue: TCustomImageList);
    procedure ResolveItemIcons;   { re-resolve every item's pending ImageIndex against a new list }
    function  GetItemIndex: Integer;
    procedure SetItemIndex(AValue: Integer);
    function  GetSelected(AIndex: Integer): Boolean;
    procedure SetSelected(AIndex: Integer; AValue: Boolean);
    procedure SetCheckboxes(AValue: Boolean);
    function  GetChecked(AIndex: Integer): Boolean;    { item index }
    procedure SetChecked(AIndex: Integer; AValue: Boolean);   { item index }
    procedure SetGroupView(AValue: Boolean);
    procedure SetGroups(AValue: TTyListGroups);
    procedure SetOwnerDraw(AValue: Boolean);
    procedure SetStateImages(AValue: TCustomImageList);
    procedure SetHideSelection(AValue: Boolean);
    procedure SetTileSubLineCount(AValue: Integer);
    procedure SetGroupHeaderImages(AValue: TCustomImageList);
    function  GetTopItem: Integer;
    function  GetVisibleRowCount: Integer;
    function  GetViewOrigin: TPoint;

    { #412 custom / owner draw }
    { Whether any custom-draw or owner-draw handler takes part in painting the items. }
    function  CustomDrawActive: Boolean;
    function  OwnerDrawsRows: Boolean;
    function  OwnerDrawStateOf(AItem: Integer; const AStates: TTyStateSet): TOwnerDrawState;
    function  StatesOfOwnerDraw(AItem: Integer; AState: TOwnerDrawState): TTyStateSet;
    procedure CollectPost(AItem: Integer; const ACell: TRect; const AStates: TTyStateSet);
    { Put Font and Brush on ACanvas as the item would be painted, call a custom-draw
      handler through ACall, and read back what it changed into ATweak. }
    procedure SeedCanvas(ACanvas: TCanvas; const AStyle: TTyStyleSet; ABg: TTyColor);
    procedure ReadTweak(ACanvas: TCanvas; const AStyle: TTyStyleSet; ABg: TTyColor;
      var ATweak: TTyListDrawTweak);
    function  ItemGroundColor(const AStyle: TTyStyleSet; const AStates: TTyStateSet): TTyColor;
    procedure ApplyTweak(var AStyle: TTyStyleSet; const ATweak: TTyListDrawTweak);
    { The default content of one collected item, on the painter of the second pass. }
    procedure RenderPostItem(P: TTyPainter; const AItem: TTyListPostItem);
    procedure DispatchCustomDraw(ACanvas: TCanvas; const ARect: TRect; APPI: Integer;
      const M: TTyListMetrics; const AFrame: TTyStyleSet; AGround: TBGRABitmap);
    { The last layer of a custom-draw paint: the rubber band, the arc of the corners and the
      frame's border and focus ring, over everything the items and handlers drew. }
    procedure RenderFrameLast(P: TTyPainter; const AClient: TRect; const AFrame: TTyStyleSet;
      AGround: TBGRABitmap);
    { The column cell of one report row, client coords; empty when the column is hidden. }
    function  ColumnCellRect(AColumn: Integer; const ACell: TRect): TRect;

    { #413/#414 item geometry: the ONE source of where an item's state image, icon and
      text sit inside its cell -- paint, hit test and the rename editor all read it. }
    procedure ItemPartRects(AIndex: Integer; const ACell: TRect;
      out AState, AIcon, AText: TRect);
    function  StateIconPx: Integer;
    function  IndentPx(AIndex: Integer): Integer;
    { How far a flow cell's icon moves along for the state image (0 without StateImages). }
    function  FlowStateShift: Integer;
    function  ItemHintText(AIndex: Integer): string;
    { #414: the largest client rect around APt that no item cell on screen reaches into. }
    function  ItemFreeRectAt(const APt: TPoint): TRect;
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    { #414 group bands }
    function  GroupFooterHeightPx: Integer;
    procedure RenderGroupFooter(P: TTyPainter; const M: TTyListMetrics; AGroup: Integer);

    { grouping helpers — all in DISPLAY / GROUP space internally, mapped at the boundary }
    function  UseGroupedLayout: Boolean;               { FGroupView and ViewStyle <> lvsList }
    function  GroupHeaderHeightPx: Integer;            { group-band height, device px }
    procedure BuildGroupedOrder;                       { buckets + per-bucket sort + FOrder/FRank/FGroupMap }
    procedure RefreshGroupMap;                         { re-derive FGroupMap.Tops from current metrics, O(G) }
    procedure MergeSortRange(var A: TTyIntArray; ALo, AHi: Integer; var ABuf: TTyIntArray);
    { The on-screen index-in-group window [AFirst, ALast] for group AGroup, bounded by the
      viewport (never the whole group). False = the group has nothing visible. }
    function  GroupVisibleItemRange(AGroup: Integer; const M: TTyListMetrics;
                out AFirst, ALast: Integer): Boolean;
    procedure RenderGrouped(P: TTyPainter; const M: TTyListMetrics);
    procedure RenderGroupHeader(P: TTyPainter; const M: TTyListMetrics; AGroup: Integer);
    procedure ToggleGroupCollapsed(AGroup: Integer);   { group index }

    { device-pixel scale from the control's DPI (mirrors ListBox: no painter needed) }
    function  Dpi: Integer;
    function  ScaleI(ALogical: Integer): Integer;
    function  UnscaleI(ADevice: Integer): Integer;

    { order / rank / selection housekeeping }
    procedure RebuildOrder;
    procedure SyncRank;
    procedure SyncArrays;
    procedure EnsureSelectedLen;
    procedure ClearAllBits;
    procedure ClampIndex(var AIndex: Integer);
    function  IsSelectedItem(AItem: Integer): Boolean; { item index }
    procedure SetSingleSelection(AItem: Integer);      { item index }
    procedure SelectRangeByDisplay(AAnchorItem, ATargetItem: Integer);
    { The selection DELTA machinery behind OnSelectItem. SnapshotSelection captures the
      EFFECTIVE selection (single mode: the focused item; multi mode: the set bits) as an
      ascending list of ITEM indices; FireSelectionDelta re-snapshots and raises
      DoSelectItem once per item whose state actually flipped — True for gained, False for
      lost. Comparing snapshots is the only way to report the LOST rows: the mutators
      overwrite the whole selection (ClearAllBits) and never see the individual bits go out.
      Both are no-ops when OnSelectItem is unassigned, so a million-row virtual list pays
      nothing at all unless the host opted in. }
    function  SnapshotSelection: TTyIntArray;
    procedure FireSelectionDelta(const ABefore: TTyIntArray);
    function  StatesFor(AItem: Integer): TTyStateSet;  { item index }

    { text accessor handed (as a callback) to the pure prefix-match loop. Its AIndex
      argument is a DISPLAY position so type-ahead follows the visible sort order. }
    function  GetDisplayText(ADisplayPos: Integer): string;

    { layout / metrics (all device pixels) }
    procedure FillMetrics(out AMetrics: TTyListMetrics; AViewW, AViewH: Integer);

    { compare + stable sort of FOrder }

    procedure MergeSortOrder(ALo, AHi: Integer);

    { rendering helpers }
    { Which list a column header's ImageIndex is resolved against — Header.Images when
      set, else SmallImages. See the body for why the fallback is the ported behaviour. }
    function  HeaderImageList: TCustomImageList;
    procedure RenderHeader(P: TTyPainter; const M: TTyListMetrics; const AFrame: TTyStyleSet);
    procedure RenderGridLines(P: TTyPainter; const M: TTyListMetrics; const AFrame: TTyStyleSet);
    procedure RenderMarquee(P: TTyPainter; const AFrame: TTyStyleSet);
    procedure RenderReportRow(P: TTyPainter; AIndex: Integer; const ACell: TRect;
      const AStyle: TTyStyleSet);
    procedure RenderFlowCell(P: TTyPainter; AIndex: Integer; const ACell: TRect;
      const AStyle: TTyStyleSet);
    { AGhosted: drawn faded, as Explorer draws a cut item's icon (lisCut, #165). AInk: the
      colour of the text beside the icon, which a font glyph of our own list is drawn in; a
      cut item's label is not faded, so the fade goes into the glyph's ink. }
    procedure DrawImage(P: TTyPainter; AList: TCustomImageList;
      AImageIndex, AX, AY, ASizePx: Integer; AGhosted: Boolean = False;
      AInk: TTyColor = TyGlyphColorDefault);
    procedure RenderCheckBox(P: TTyPainter; const ABox: TRect; AChecked: Boolean);
    { #413: the state image (AStateR) and the icon with its overlay (AIconR) of one item. }
    procedure RenderItemImages(P: TTyPainter; AIndex: Integer; AList: TCustomImageList;
      const AStateR, AIconR: TRect; AInk: TTyColor);

    { inline rename }
    { Editor bounds for an ITEM index = that item's label rect, derived from TyListItemRect
      (report: the main column's text rect; flow: the cell's label rect). No separate geometry. }
    function  EditorBoundsFor(AIndex: Integer): TRect;   { item index }
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditorExit(Sender: TObject);

    { mouse helpers }
    procedure ItemMouseSelect(AItem: Integer; Shift: TShiftState);
    { #253: the left button came up at X, Y -- what the press put off, if it still holds. }
    procedure PressReleased(X, Y: Integer);
    procedure WMLButtonUp(var Message: TLMLButtonUp); message LM_LBUTTONUP;
    procedure ApplyMarquee;
    procedure EndInteractions;
    function  MeasureTextW(ABmp: TBGRABitmap; const AText: string;
                           const AStyle: TTyStyleSet): Integer;   { device px }
    procedure SetDividerCursor(AOn: Boolean);
    procedure UpdateHoverCursor(X, Y: Integer);
  protected
    { #114: what AutoSize asks for -- see the body. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { The boundary between the two index spaces. FOrder/FRank themselves stay private --
      a descendant has no business reshuffling the display order -- but reading the map
      is exactly what a descendant (and a test) needs: TTyShellListView wants to know
      which item a display row is showing, without ever seeing the arrays. }
    { Virtual so a subclass whose ORDER is part of what it is (TTyShellListView sorts
      folders before files on raw values, not display strings) can implement it instead of
      claiming the published OnCompare slot. Claiming that slot meant an application which
      assigned OnCompare silently replaced the shell's ordering, with nothing to say so. }
    function  CompareItems(AItemA, AItemB: Integer): Integer; virtual;
    { Same reasoning for activation: a shell list navigates folders and fires
      OnFileActivate for files, which it used to do by owning OnItemActivate. }
    procedure DoItemActivate(AIndex: Integer); virtual;
    { #144: whether activating AIndex does anything -- Enter is taken only then, and goes on
      to the form's default button otherwise. True with an OnItemActivate handler. }
    function  ItemActivates(AIndex: Integer): Boolean; virtual;
    function  DisplayToItem(APos: Integer): Integer;   { display pos -> item index, -1 if out of range }
    function  ItemToDisplay(AItem: Integer): Integer;  { item index -> display pos, -1 if out of range }
    { How far a flow cell's icon+label shift right to clear the checkbox. lvsIcon overlays
      the box in the free top-left corner (not shifted); every other flow mode draws the
      icon at the left edge, where the box would otherwise sit on top of it. 0 when
      checkboxes are off or the box does not fit. }
    function  FlowCheckShift(const ACell: TRect): Integer;
    { Where a flow cell's icon and its label go, given the box's shift. Two functions
      rather than four mirrored expressions inside RenderFlowCell: the tile branch and
      the small-icon branch are the same layout written twice, and mirroring one and not
      the other is exactly the shape this pass exists to make impossible. }
    function  FlowIconLeft(const ACell: TRect; ACbShift, APad, AImgPx: Integer): Integer;
    function  FlowLabelRect(const ACell: TRect; AIconLeft, AImgPx, APad,
                            ATop, ABottom: Integer): TRect;
    { The single box-geometry source for the control: it computes the main-column sub-rect
      (report) or passes the whole cell (flow) into the pure TyListCheckRect. Paint and
      hit-test both call it. ACell is a client-coord cell rect. Empty rect = no box.
      Protected rather than private so a guard can ask the paint and the hit test the same
      question -- the box is the one piece of row chrome this control both draws AND clicks. }
    function  CheckRectForCell(const ACell: TRect): TRect;

    { The embedded bars, read-only. A descendant may want to observe them, and the thumb's
      Max/PageSize contract is otherwise only verifiable by eye -- which is exactly how a
      wrong Max survived the first pass. }
    property VScrollBar: TTyScrollBar read FVScroll;
    property HScrollBar: TTyScrollBar read FHScroll;
    { The device-px scroll offsets the current layout pass is using. Read-only, and
      protected for the same reason CurrentMetrics is: a descendant (or a guard) that wants
      the cell rect the PAINT drew has to pass the paint's own offsets to TyListItemRect,
      and re-deriving them from the bars would be a second answer to a question that
      already has one. }
    property ScrollOffsetX: Integer read FOffsetX;
    property ScrollOffsetY: Integer read FOffsetY;
    procedure UpdateScrollBars;
    { The device-px metrics of the current layout pass. A RenderItem override needs them. }
    function  CurrentMetrics: TTyListMetrics;
    { Item index -> its cell in client coords, as the paint draws it (grouped or not);
      empty when the item is not shown (a collapsed group, out of range). }
    function  ItemCellRect(AIndex: Integer): TRect;

    { --- 横轴镜像(RTL)-------------------------------------------------------

      本控件这一帧的横轴要不要镜像。**按类回答,不按实例**:默认跟着窗体的阅读方向
      (TControl.IsRightToLeft),后代在自己的 x 命中还没和绘制收口成一个来源之前
      覆写成 False。与 TTyListBox.RtlRowLayout / TTyCustomGrid.RtlLayout 同一条约定,
      `grep -n "RtlLayout"` 就是"谁镜像了"的诚实清单。

      本控件的两个后代(TTyShellListView / TTyShellTreeView 的列表半边)都不覆写:
      它们只换了数据源(GetItemCount/GetItemText/…)和列宽分配,一个 x 也没有自己算,
      所以镜像与否对它们是透明的。加后代时要先问这句话再决定要不要覆写。

      **BiDiMode 不 published** —— 见 tests/test.parity.pas 的
      LyingPropertiesStayUnpublished。阅读方向从窗体继承,不在列表上单独摆一个开关。 }
    function  RtlLayout: Boolean; virtual;
    { 本控件列轴的唯一描述:原点、密度、方向,以及镜像时反射用的那条带。
      九个消费者(三处绘制、两处列命中、勾选框、格线、拖列、表头)全部从这里取,
      于是"往哪边排"这个答案在本控件里只存在一份。反射带是**视口**
      [0, ViewportW) —— 竖滚动条占掉的那一条不属于视口(见 §"不镜像的"文档)。 }
    function  ColumnAxis: TTyColumnAxis;
    { 屏幕 x → 阅读空间 x 的精确逆(LTR 恒等)。命中侧凡是要按"第几格"反推的地方
      都先过这里,`div PitchX` 那套算术就一个字都不用改。 }
    function  ToReadingX(AX: Integer): Integer;

    { The single data intake. Painting, hit-testing, sorting and type-ahead call ONLY
      these four; there is no second "if OwnerData" anywhere else. Override two of them
      (count + text, say) to back the view with an external store. }
    function GetItemCount: Integer; virtual;
    function GetItemText(AIndex, AColumn: Integer): string; virtual;
    function GetItemImageIndex(AIndex, AColumn: Integer): Integer; virtual;
    function GetItemState(AIndex: Integer): TTyListItemStates; virtual;
    { The fifth reader, parallel to the four above: the RAW group index an item declares.
      OwnerData fires OnGetItemGroup; the collection reads GroupIndex. It returns exactly what
      the data says -- a value outside [0, Groups.Count-1], e.g. 99 or -1, is returned verbatim.
      Normalising an out-of-range value into the implicit bucket is the ORDER BUILDER's policy,
      not this accessor's, so a TTyShellListView override can just return its natural group id. }
    function GetItemGroup(AItemIndex: Integer): Integer; virtual;
    { #246. What group AGroup's band says: its caption and, in brackets, how many items it
      holds. Virtual: a list whose groups are headings rather than counted buckets (the
      places of a file dialog) says the caption alone. }
    function GroupHeaderCaption(AGroup: Integer): string; virtual;
    { #413/#414. Three more readers in the same discipline: the collection answers from the
      item, OwnerData from OnGetItemStateIndex / OnGetItemOverlayIndex / OnGetItemIndent. }
    function GetItemStateIndex(AIndex: Integer): Integer; virtual;
    function GetItemOverlayIndex(AIndex: Integer): Integer; virtual;
    function GetItemIndent(AIndex: Integer): Integer; virtual;
    { #412. OnDrawItem / the custom-draw events, and VCL's CustomDraw seams. A descendant
      overrides these rather than assigning the events, which belong to the application;
      IsCustomDrawn (VCL's / LCL's name) says which stages it takes part in. }
    function IsCustomDrawn(ATarget: TCustomDrawTarget; AStage: TCustomDrawStage): Boolean; virtual;
    procedure DrawItem(ACanvas: TCanvas; AIndex: Integer; ARect: TRect;
      AState: TOwnerDrawState); virtual;
    function CustomDraw(ACanvas: TCanvas; const ARect: TRect;
      AStage: TCustomDrawStage): Boolean; virtual;
    function CustomDrawItem(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect;
      AState: TOwnerDrawState; AStage: TCustomDrawStage): Boolean; virtual;
    function CustomDrawSubItem(ACanvas: TCanvas; AIndex, ASubItem: Integer;
      const ARect: TRect; AState: TOwnerDrawState; AStage: TCustomDrawStage): Boolean; virtual;
    { #414. OnInfoTip, after the item's own Hint was put in AInfoTip. }
    procedure DoInfoTip(AIndex: Integer; var AInfoTip: string); virtual;
    { #414. Whether any item can have a hint of its own: OnInfoTip is assigned, or an item's
      Hint is set. False leaves LCL's hint handling exactly as for any control. A descendant
      that answers hints in DoInfoTip without the event overrides this to say so. }
    function HasItemHints: Boolean; virtual;

    { Write the check state for an ITEM index. Collection mode writes lisChecked into
      Items[AIndex].States; OwnerData does NOTHING — the control caches no check state, the
      app mutates its own store from OnItemChecked. Reads always go through GetItemState, so
      both modes share a single read path. }
    procedure SetItemChecked(AIndex: Integer; AValue: Boolean); virtual;   { item index }
    { Commit an inline rename for an ITEM index. Fires OnEdited (app may rewrite / abandon).
      Collection mode writes Items[AIndex].Caption; OwnerData does NOTHING — the app owns the
      data and updates its store from OnEdited. }
    procedure CommitEdit(AIndex: Integer; const AText: string); virtual;   { item index }
    { The persistent inline editor, read-only to descendants. }
    property InlineEditor: TTyEdit read FEditor;
    { #125: a form file may carry the sort under either name -- this control's own, or a
      hand-written Header.SortColumn; the control's wins, the header's fills in for it. }
    procedure Loaded; override;

    { The item-change seams, mirroring LCL's protected Change / CanChange / DoSelectItem
      (comctrls.pp:1529-1531, customlistview.inc:193/208/701).

      They are PROTECTED VIRTUAL on purpose. A descendant that needs to react to a change
      overrides one of these; it must NOT assign OnChange / OnChanging / OnSelectItem on
      itself, because those slots belong to the APP — a library class that grabs one
      silently replaces whatever the host assigned, and the host gets no warning at all.
      TTyFileDialogForm is a host in exactly this sense: it assigns OnSelectItem on its own
      list, which is legitimate precisely because the control never consumes it.

      DoChange raises OnChange; AIndex is an ITEM index, or -1 for a bulk change with no
      single subject. CanChange raises OnChanging and returns False when the host vetoed;
      every selection mutator asks it BEFORE touching a bit. DoSelectItem raises
      OnSelectItem for one item that gained (ASelected) or lost the selection. }
    procedure DoChange(AIndex: Integer; AChange: TTyItemChange); virtual;
    function  CanChange(AIndex: Integer; AChange: TTyItemChange): Boolean; virtual;
    procedure DoSelectItem(AIndex: Integer; ASelected: Boolean); virtual;
    { Structural seams, same discipline: DoInsert raises OnInsert just after an item joined
      the built-in collection, DoDeletion raises OnDeletion just before one leaves it (and
      per item when the collection is cleared or the control is destroyed), so the row's
      Data payload is still reachable. Neither fires in OwnerData mode: there is no
      collection there and the app already owns the lifetime. LCL: comctrls.pp:1610/1613. }
    procedure DoInsert(AIndex: Integer); virtual;
    procedure DoDeletion(AIndex: Integer); virtual;

    function GetStyleTypeKey: string; override;
    procedure SetController(AValue: TTyCustomStyleController); override;

    { The per-item paint seam TreeView never had. ACell is client coords; AStyle the
      resolved 'TyListViewItem' style for AStates. }
    procedure RenderItem(P: TTyPainter; AIndex: Integer; const ACell: TRect;
      const AStyle: TTyStyleSet; AStates: TTyStateSet); virtual;

    { ITyScrollBarFrameHost:两条内嵌条贴边摆,由它们把本控件的框画回自己那块矩形上。 }
    function ScrollBarFrameStyle: TTyStyleSet;
    { ITyScrollBarFrameHost:这两条是本控件自己的内嵌条(点它们焦点归本控件)。 }
    function EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { 指针进/出本控件 = 内嵌滚动条显示 / 开始倒计时。规则见
      docs/controls/scrollbar.md §7。 }
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    { #253: both end a press whose collapse to one row was put off to the release. }
    procedure DoStartDrag(var DragObject: TDragObject); override;
    procedure CaptureChanged; override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;
    { #165: the tilt wheel scrolls sideways. }
    function DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { Virtual-mode / batch bookkeeping. }
    procedure BeginUpdate;
    procedure EndUpdate;
    { Call after the app mutated its own store in OwnerData mode: resizes the order /
      rank / selection arrays, clamps focus/anchor/hot, re-sorts while SortColumn is set. }
    procedure ItemsChanged;
    procedure RemapRowsToItems;

    procedure Sort;

    { Selection API — all ITEM indices. }
    function  SelCount: Integer;
    procedure SelectAll;
    procedure ClearSelection;
    { Iterate selected ITEM indices; pass -1 to get the first. }
    function  GetNextSelected(var AIndex: Integer): Boolean;
    property  Selected[AIndex: Integer]: Boolean read GetSelected write SetSelected;

    { The report columns, reachable WITHOUT the Header hop. `LV.Columns[0].Width := 120`
      and `LV.ColumnCount` are how every line of ported TListView column code is written
      (comctrls.pp:1582/:1664/:1665), and Header.Columns was the only spelling here.
      PUBLIC, not published, deliberately: Header already streams the collection, and a
      second published path to the same objects would write them into the .lfm twice. }
    property Columns: TTyColumns read GetColumns;
    property Column[AIndex: Integer]: TTyColumn read GetColumn;
    property ColumnCount: Integer read GetColumnCount;

    { Hit-testing / scrolling — ITEM indices in, ITEM indices out. }
    function  GetItemAt(X, Y: Integer): Integer;
    function  GetHitPart(X, Y: Integer): TTyListHitPart;
    procedure ScrollIntoView(AIndex: Integer);
    { Widen/narrow a column to fit its header caption and its cell text. Also bound to a
      double-click on the column's right divider. }
    procedure AutoFitColumn(AColumn: Integer);

    { Checkbox state — ITEM index. Reads lisChecked via GetItemState (one read path for
      both data modes); the writer ignores an out-of-range index silently. }
    property Checked[AIndex: Integer]: Boolean read GetChecked write SetChecked;

    { #412. Paint item AIndex as the control would, into ARect of ACanvas (ARect is the
      item's cell as an owner-draw or custom-draw handler was given it; in the report view
      the columns keep their header positions and only ARect's rows are painted). For a
      handler that wants the default item and something of its own on it. With
      odBackgroundPainted in AState the selection fill is left alone, as OnDrawItem's
      background already is; odSelected / odHotLight / odDisabled pick the look. }
    procedure DefaultDrawItem(ACanvas: TCanvas; AIndex: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    { #413. Which parts of the view are at (X, Y), client coords -- VCL's / LCL's
      GetHitTestInfoAt: htOnItem with htOnIcon / htOnLabel / htOnStateIcon on an item (the
      check box counts as the state icon, as in VCL), htNowhere in the empty area, htAbove /
      htBelow / htToLeft / htToRight outside the client. }
    function GetHitTestInfoAt(X, Y: Integer): THitTests;
    { #414. The first item from AStartIndex on whose caption is AValue (APartial: starts
      with it), ignoring case; -1 when none. AInclusive starts AT AStartIndex instead of
      after it; AWrap goes on from item 0 past the end. Item-index order, as VCL's. }
    function FindCaption(AStartIndex: Integer; const AValue: string;
      APartial, AInclusive, AWrap: Boolean): Integer;
    { #414. The same for an item's Data pointer (built-in collection only; -1 in OwnerData). }
    function FindData(AStartIndex: Integer; AValue: Pointer;
      AInclusive, AWrap: Boolean): Integer;
    { #414. Scroll the view by DX, DY pixels (client px), clamped to the content. VCL's
      Scroll. ScrollIntoView brings one item into view. }
    procedure Scroll(DX, DY: Integer);
    { #414. The first item (in display order) whose cell shows at the top of the item area,
      -1 when the view is empty. Every view style, unlike VCL's (report / list only). }
    property TopItem: Integer read GetTopItem;
    { #414. How many items fit wholly in the item area: rows in the report view, cells in
      the others. VCL answers report / list only; here every view answers. }
    property VisibleRowCount: Integer read GetVisibleRowCount;
    { #414. The scroll offset: the content point shown at the item area's top-left. }
    property ViewOrigin: TPoint read GetViewOrigin;

    { Inline rename — all ITEM indices. }
    function  Editing: Boolean;
    procedure BeginEdit(AIndex: Integer);                                { item index }
    procedure EndEdit(ACommit: Boolean; ARestoreFocus: Boolean = False);

    property ItemIndex: Integer read GetItemIndex write SetItemIndex;
    property TabStop default True;
    property OwnerData: Boolean read FOwnerData write SetOwnerData default False;
    property Items: TTyListItems read FItems write SetItems;
    property GridLines: Boolean read FGridLines write SetGridLines default False;
    property RowSelect: Boolean read FRowSelect write SetRowSelect default True;
    property HotTrack: Boolean read FHotTrack write SetHotTrack default False;
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    { Row-first checkboxes. A click on the box, or Space on the focused row, toggles the
      check without touching the selection. The box resolves this control's own
      'TyListViewCheckBox', so a file list's boxes can differ from a tree's. }
    property Checkboxes: Boolean read FCheckboxes write SetCheckboxes default False;
    { Inline rename is opt-in, like TTyTreeView's toEditable and UNLIKE LCL
      TListView.ReadOnly=False: a file panel must not enter rename on a stray F2. }
    property ReadOnly: Boolean read FReadOnly write FReadOnly default True;
  protected
    property ViewStyle: TTyListViewStyle read FViewStyle write SetViewStyle default lvsReport;
    { Report row height in logical px, DPI-scaled at paint time. Left unset it follows the
      theme's --row-height token, so a list gets denser rows at classic density (22) and
      roomier ones at modern density (32) automatically. Set it explicitly (a file dialog
      wants its own density) and that value wins and is streamed; the getter then returns
      what you set. Streamed only when explicitly set (stored FRowHeightExplicit). }
    property RowHeight: Integer read GetRowHeight write SetRowHeight stored FRowHeightExplicit;
    property ItemCount: Integer read FItemCount write SetItemCount default 0;
    property Header: TTyHeader read FHeader write SetHeader;
    property ShowColumnHeaders: Boolean read FShowColumnHeaders write SetShowColumnHeaders default True;
    property SortColumn: Integer read FSortColumn write SetSortColumn default -1;
    property SortDirection: TTySortDirection read FSortDirection write SetSortDirection default sdAscending;
    property SortKind: TTyListSortKind read FSortKind write SetSortKind default lskText;
    { Whether a click on a column header sorts by it, as LCL's (#125). A list with a SortColumn
      keeps itself sorted as items change either way; SortColumn := -1 stops that. }
    property AutoSort: Boolean read FAutoSort write SetAutoSort default True;
    property LargeImages: TCustomImageList read FLargeImages write SetLargeImages;
    property SmallImages: TCustomImageList read FSmallImages write SetSmallImages;
    { Grouped view. When on (and ViewStyle <> lvsList, which cannot host group bands and so
      silently ignores it), items are partitioned into collapsible bands. The band resolves
      'TyListViewGroupHeader' -- its own key, NOT the report column-header band's. }
    property GroupView: Boolean read FGroupView write SetGroupView default False;
    property Groups: TTyListGroups read FGroups write SetGroups;
    { Whether this list's two scrollbars fade out while nobody is using them. Forwarded to
      the embedded bars; for what the three values mean see TTyScrollBar.AutoHide. }
    property ScrollBarAutoHide: TTyScrollBarAutoHide
      read FScrollBarAutoHide write SetScrollBarAutoHide default sbahDefault;
    property OnGetItemText:  TTyListGetTextEvent  read FOnGetItemText  write FOnGetItemText;
    property OnGetItemImage: TTyListGetImageEvent read FOnGetItemImage write FOnGetItemImage;
    property OnGetItemState: TTyListGetStateEvent read FOnGetItemState write FOnGetItemState;
    property OnCompare:      TTyListCompareEvent  read FOnCompare      write FOnCompare;
    property OnColumnClick:  TTyListColumnEvent   read FOnColumnClick  write FOnColumnClick;
    property OnItemActivate: TTyListItemEvent     read FOnItemActivate write FOnItemActivate;
    { Fires once for EVERY row whose selected state flipped — the chosen one with
      ASelected = True and each abandoned one with False. }
    property OnSelectItem:   TTyListSelectItemEvent read FOnSelectItem write FOnSelectItem;
    { What changed and how. AIndex = -1 means a bulk change (Select All / Clear Selection /
      marquee), matching LCL's nil Item. }
    property OnChange:       TTyListChangeEvent   read FOnChange       write FOnChange;
    { Runs before a selection change and can veto it (AAllowChange := False). The rename and
      checkbox paths keep their own vetoes (OnEditing / OnItemChecked) and are NOT routed
      through here, so nothing is double-vetoed. }
    property OnChanging:     TTyListChangingEvent read FOnChanging     write FOnChanging;
    property OnItemChecked:  TTyListItemEvent     read FOnItemChecked  write FOnItemChecked;
    { Fires just after a row joined the built-in collection. }
    property OnInsert:       TTyListItemNotifyEvent read FOnInsert   write FOnInsert;
    { Fires just BEFORE a row leaves it -- the only moment its Data payload is still
      reachable. An item collection holding owned objects had no hook to free them. }
    property OnDeletion:     TTyListItemNotifyEvent read FOnDeletion write FOnDeletion;
    property OnEditing:      TTyListEditingEvent  read FOnEditing      write FOnEditing;
    property OnEdited:       TTyListEditedEvent   read FOnEdited       write FOnEdited;
    property OnGetItemGroup:   TTyListGetGroupEvent read FOnGetItemGroup   write FOnGetItemGroup;
    property OnGroupCollapsed: TTyListGroupEvent    read FOnGroupCollapsed write FOnGroupCollapsed;
    { #412. With OnDrawItem assigned, the report view's rows are the application's to paint
      (VCL / LCL: report view only; the other views paint as usual). The row's selection
      fill is painted first and AState says so (odBackgroundPainted); DefaultDrawItem paints
      the rest of the default row on request. }
    property OwnerDraw: Boolean read FOwnerDraw write SetOwnerDraw default False;
    property OnDrawItem: TTyDrawItemEvent read FOnDrawItem write FOnDrawItem;
    { #412. Custom draw -- see TTyListCustomDrawEvent. }
    property OnCustomDraw: TTyListCustomDrawEvent read FOnCustomDraw write FOnCustomDraw;
    property OnCustomDrawItem: TTyListCustomDrawItemEvent read FOnCustomDrawItem write FOnCustomDrawItem;
    property OnCustomDrawSubItem: TTyListCustomDrawSubItemEvent
      read FOnCustomDrawSubItem write FOnCustomDrawSubItem;
    property OnAdvancedCustomDraw: TTyListAdvancedCustomDrawEvent
      read FOnAdvancedCustomDraw write FOnAdvancedCustomDraw;
    property OnAdvancedCustomDrawItem: TTyListAdvancedCustomDrawItemEvent
      read FOnAdvancedCustomDrawItem write FOnAdvancedCustomDrawItem;
    property OnAdvancedCustomDrawSubItem: TTyListAdvancedCustomDrawSubItemEvent
      read FOnAdvancedCustomDrawSubItem write FOnAdvancedCustomDrawSubItem;
    { #413. The images an item's StateIndex picks, drawn left of its icon at the small icon
      size (--listview-state-icon-size). While it is set every item keeps the slot, so the
      icons and captions stay in line. Icon-font glyphs take the item's ink, pictures keep
      their colours, as for the item icons. }
    property StateImages: TCustomImageList read FStateImages write SetStateImages;
    property OnGetItemStateIndex: TTyListItemValueEvent
      read FOnGetItemStateIndex write FOnGetItemStateIndex;
    property OnGetItemOverlayIndex: TTyListItemValueEvent
      read FOnGetItemOverlayIndex write FOnGetItemOverlayIndex;
    property OnGetItemIndent: TTyListItemValueEvent read FOnGetItemIndent write FOnGetItemIndent;
    { #414. True: while the list does not have the focus, its selected items are drawn as
      unselected (VCL / LCL's HideSelection; they default it to True, this list keeps its
      selection showing unless asked). }
    property HideSelection: Boolean read FHideSelection write SetHideSelection default False;
    { #414. How many lines of sub-item text a tile shows under its caption: columns 1, 2,
      ... in order. VCL: TileOptions.SubLineCount. 0 shows the caption alone. }
    property TileSubLineCount: Integer read FTileSubLineCount write SetTileSubLineCount default 1;
    { #414. The images a group's TitleImage picks, drawn in its band before the caption. }
    property GroupHeaderImages: TCustomImageList read FGroupHeaderImages write SetGroupHeaderImages;
    property OnInfoTip: TTyListInfoTipEvent read FOnInfoTip write FOnInfoTip;
    property OnColumnRightClick: TTyListColumnRClickEvent
      read FOnColumnRightClick write FOnColumnRightClick;
  end;

  { TTyListView publishes TTyCustomListView's properties; everything lives in TTyCustomListView. }
  TTyListView = class(TTyCustomListView)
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
    property ViewStyle;
    property RowHeight;
    property OwnerData;
    property ItemCount;
    property Items;
    property Header;
    property ShowColumnHeaders;
    property GridLines;
    property RowSelect;
    property HotTrack;
    property MultiSelect;
    property SortColumn;
    property SortDirection;
    property SortKind;
    property AutoSort;
    property LargeImages;
    property SmallImages;
    property Checkboxes;
    property ReadOnly;
    property GroupView;
    property Groups;
    property ScrollBarAutoHide;
    property OnGetItemText;
    property OnGetItemImage;
    property OnGetItemState;
    property OnCompare;
    property OnColumnClick;
    property OnItemActivate;
    property OnSelectItem;
    property OnChange;
    property OnChanging;
    property OnItemChecked;
    property OnInsert;
    property OnDeletion;
    property OnEditing;
    property OnEdited;
    property OnGetItemGroup;
    property OnGroupCollapsed;
    property OwnerDraw;
    property OnDrawItem;
    property OnCustomDraw;
    property OnCustomDrawItem;
    property OnCustomDrawSubItem;
    property OnAdvancedCustomDraw;
    property OnAdvancedCustomDrawItem;
    property OnAdvancedCustomDrawSubItem;
    property StateImages;
    property OnGetItemStateIndex;
    property OnGetItemOverlayIndex;
    property OnGetItemIndent;
    property HideSelection;
    property TileSubLineCount;
    property GroupHeaderImages;
    property OnInfoTip;
    property OnColumnRightClick;
    property Align;
    property Anchors;
  end;

implementation

uses
  LazUTF8, LCLIntf, Forms, LCLVersion;

const
  { Logical-px (96-PPI baseline) layout constants; each is scaled per-DPI. }
  TyLvHGap      = 10;   { horizontal gap between flow cells }
  TyLvVGap      = 8;    { vertical gap between flow cells / rows }
  TyLvPad       = 3;    { cell inner padding unit (fed to TyListCellSize) }
  TyLvLabelH    = 16;   { label line height }
  TyLvLargeIcon = 48;   { icon edge for lvsIcon / lvsTile }
  TyLvSmallIcon = 16;   { icon edge for the other styles }
  { Label column widths. The label gets a width of its OWN -- sizing a cell from the icon
    alone leaves room for about four characters, which is what the first real-machine pass
    of this control found. }
  TyLvIconLabelW  = 88;   { lvsIcon: label under the icon }
  TyLvSmallLabelW = 150;  { lvsSmallIcon / lvsList: label right of a small icon }
  { lvsTile: two lines right of a large icon. 150 keeps three tiles across a ~700px pane
    while still fitting a '2026-07-10 08:30' second line; 180 dropped it to two. }
  TyLvTileLabelW  = 150;
  { The inset of a report or header cell's content: the icon when there is one, else the
    text, from the cell's reading start (--listview-text-margin). #98: the rows put their
    icon 2 px from the edge whatever this was, so they never lined up with the header's. }
  TyLvTextMargin = 4;
  { The gap between a report row's icon and its caption (--listview-icon-gap). 2 px is where
    the caption has always started, so making it a token moved no text (#98). }
  TyLvIconGap = 2;
  { Column-header icon slot, in logical px. Both are theme tokens first
    ('--listview-header-icon-size' / '--listview-header-icon-gap'); these are only the
    values a theme that says nothing about them falls back to, and they are deliberately
    the small-icon edge and the text margin, so wiring a header icon changes nothing
    about a header that has none. }
  TyLvHeaderIcon    = TyLvSmallIcon;
  TyLvHeaderIconGap = TyLvTextMargin;
  { Group-header band height in logical px (DPI-scaled at paint time). There is no theme token
    for a band height, so this is a layout constant like TyLvRowHeight; the band's
    colours/font come from the 'TyListViewGroupHeader' style. }
  TyLvGroupHeaderH = 22;
  { Rubber-band translucency. The colour comes from the theme ('TyListViewMarquee'); see
    RenderMarquee. }
  TyLvMarqueeFillAlpha = 60;
  TyLvMarqueeEdgeAlpha = 180;

{ A flat fill of one colour -- what a custom-draw handler's Brush.Color paints (#412). }
function LvSolidFill(AColor: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := AColor;
end;

{ The frame's corners and whether its border is drawn, as DrawFrameOverContent reads them
  for cutting the arc (#412: a custom-draw paint cuts it in a later layer). }
procedure LvFrameCorners(const AFrame: TTyStyleSet; out ACorners: TTyCorners;
  out ABehind: Boolean);
var
  eff: TTyStyleSet;
begin
  ACorners := TyEffectiveCorners(AFrame);
  eff := AFrame;
  TyApplyRenderStyle(eff, ACorners);
  ABehind := TyBorderVisible(eff);
end;

{ #412. Whether a custom-draw paint's later layers can start from what the canvas already
  shows. They draw the items' text, and text drawn on a layer's empty pixels is not text
  drawn on its ground: ClearType needs the colour under it, which the painter reads back
  only from a control's canvas (PrepareTextGround, Win32). Starting the layer from the
  canvas gives every canvas that ground -- a bitmap RenderTo paints into as well -- and
  makes the layer's blend the one-pass paint's blend exactly. Win32 only, where reading a
  DC back is the BitBlt the painter itself relies on, and at one device pixel per layout
  pixel; elsewhere the layer starts empty, as every layer of the library does there. }
function LvCanReadBack(ACanvas: TCanvas): Boolean;
begin
  {$IFDEF LCLWin32}
  Result := (ACanvas <> nil) and (TyCanvasDeviceScale(ACanvas).Scale = 1);
  {$ELSE}
  Result := False;
  if ACanvas = nil then ;
  {$ENDIF}
end;

{ Begin P over ARect of ACanvas -- on a copy of what ACanvas shows there when it can be read
  back (LvCanReadBack), else on an empty layer. The copy is returned for the caller to free
  after EndPaint (nil for an empty layer). }
{$IFDEF LCLWin32}
{ The system's BitBlt, as tyControls.Painter's PrepareTextGround reads a canvas back: LCL's
  CopyRect hands a 32-bit DIB to AlphaBlend, which drops every pixel GDI drew there (GDI
  leaves their alpha byte 0) -- a handler's FillRect on a bitmap would read back as nothing. }
function LvBitBlt(ADest: THandle; AX, AY, AWidth, AHeight: Integer; ASrc: THandle;
  AXSrc, AYSrc: Integer; ARop: LongWord): LongBool; stdcall; external 'gdi32' name 'BitBlt';
function LvGdiFlush: LongBool; stdcall; external 'gdi32' name 'GdiFlush';
{$ENDIF}

function LvBeginLayer(P: TTyPainter; ACanvas: TCanvas; const ARect: TRect; APPI: Integer;
  ARightToLeft: Boolean): TBGRABitmap;
{$IFDEF LCLWin32}
const
  SRCCOPY = $00CC0020;
{$ENDIF}
begin
  Result := nil;
  {$IFDEF LCLWin32}
  if LvCanReadBack(ACanvas) then
  begin
    Result := TBGRABitmap.Create(ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    if LvBitBlt(Result.Canvas.Handle, 0, 0, Result.Width, Result.Height, ACanvas.Handle,
      ARect.Left, ARect.Top, SRCCOPY) then
    begin
      LvGdiFlush;              { GDI may still be batching the copy }
      Result.AlphaFill(255);   { and leaves the alpha byte as it pleases }
      P.BeginPaintOn(ACanvas, ARect, APPI, Result, ARightToLeft);
      Exit;
    end;
    FreeAndNil(Result);        { a printer, a metafile: no pixels to read }
  end;
  {$ENDIF}
  P.BeginPaint(ACanvas, ARect, APPI, ARightToLeft);
end;

{ An LCL colour as a TTyColor, opaque. }
function LvFromLCL(AColor: TColor): TTyColor;
var
  c: TColor;
begin
  c := ColorToRGB(AColor);
  Result := TyRGBA(Red(c), Green(c), Blue(c), 255);
end;

{ ---------------------------------------------------------------------------
  TTyListItem
  --------------------------------------------------------------------------- }

constructor TTyListItem.Create(ACollection: TCollection);
begin
  FSubItems := TStringList.Create;
  TStringList(FSubItems).OnChange := @SubItemsChanged;
  FImageIndex := -1;
  FStates := [];
  FGroupIndex := -1;
  FStateRow := -1;
  FStateIndex := -1;
  FOverlayIndex := -1;
  FIndent := 0;
  inherited Create(ACollection);   { joins the collection and raises OnInsert }
end;

destructor TTyListItem.Destroy;
begin
  Collection := nil;   { raise OnDeletion while SubItems and Data are still available }
  FSubItems.Free;
  inherited Destroy;
end;

procedure TTyListItem.Assign(ASource: TPersistent);
var
  src: TTyListItem;
begin
  if ASource is TTyListItem then
  begin
    src := TTyListItem(ASource);
    FCaption := src.FCaption;
    FSubItems.Assign(src.FSubItems);
    FImageIndex := src.FImageIndex;
    FImageName := src.FImageName;
    FImageIndexPending := src.FImageIndexPending;
    FStates := src.FStates;
    FGroupIndex := src.FGroupIndex;
    FStateIndex := src.FStateIndex;
    FOverlayIndex := src.FOverlayIndex;
    FIndent := src.FIndent;
    FHint := src.FHint;
    ResolveImageIndex;
    Changed(False);
  end
  else
    inherited Assign(ASource);
end;

function TTyListItem.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;

procedure TTyListItem.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Changed(False);
end;

procedure TTyListItem.SetSubItems(AValue: TStrings);
begin
  FSubItems.Assign(AValue);
  Changed(False);
end;

function TTyListItem.OwnerImages: TCustomImageList;
var own: TPersistent;
begin
  Result := nil;
  if not (Collection is TTyListItems) then Exit;
  own := TTyListItems(Collection).GetOwner;   // GetOwner is unit-visible
  if own is TTyCustomListView then
  begin
    { The two lists are parallel in LCL, so resolve against whichever exists -- large first,
      because icon view is the mode that shows the name most prominently. }
    Result := TTyCustomListView(own).LargeImages;
    if Result = nil then Result := TTyCustomListView(own).SmallImages;
  end;
end;

function TTyListItem.GetImageIndex: Integer;
var n: Integer;
begin
  if FImageName <> '' then
  begin
    n := TyImageIndexOfName(OwnerImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyListItem.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  FImageIndex := AValue;
  FImageIndexPending := True;
  ResolveImageIndex;
  Changed(False);
end;

procedure TTyListItem.SetImageName(const AValue: string);
begin
  if FImageName = AValue then Exit;
  FImageName := AValue;
  Changed(False);
end;

function TTyListItem.ImageIndexIsStored: Boolean;
begin
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

procedure TTyListItem.ResolveImageIndex;
begin
  if not FImageIndexPending then Exit;
  if OwnerImages = nil then Exit;   // no view list yet; SetLargeImages/SetSmallImages retries
  FImageIndexPending := False;
  if FImageIndex < 0 then SetImageName('')
  else SetImageName(TyImageNameOfIndex(OwnerImages, FImageIndex));
end;

procedure TTyListItem.SetStates(AValue: TTyListItemStates);
begin
  if FStates = AValue then Exit;
  FStates := AValue;
  Changed(False);
end;

procedure TTyListItem.SetGroupIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FGroupIndex = AValue then Exit;
  FGroupIndex := AValue;
  Changed(False);
end;

procedure TTyListItem.SubItemsChanged(Sender: TObject);
begin
  Changed(False);
end;

procedure TTyListItem.SetStateIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FStateIndex = AValue then Exit;
  FStateIndex := AValue;
  Changed(False);
end;

procedure TTyListItem.SetOverlayIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FOverlayIndex = AValue then Exit;
  FOverlayIndex := AValue;
  Changed(False);
end;

procedure TTyListItem.SetIndent(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FIndent = AValue then Exit;
  FIndent := AValue;
  Changed(False);
end;

{ ---------------------------------------------------------------------------
  TTyListItems
  --------------------------------------------------------------------------- }

constructor TTyListItems.Create(AOwner: TPersistent);
begin
  inherited Create(TTyListItem);
  FOwner := AOwner;
end;

function TTyListItems.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

function TTyListItems.Add: TTyListItem;
begin
  Result := TTyListItem(inherited Add);
end;

function TTyListItems.GetItem(AIndex: Integer): TTyListItem;
begin
  Result := TTyListItem(inherited Items[AIndex]);
end;

procedure TTyListItems.SetItem(AIndex: Integer; AValue: TTyListItem);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TTyListItems.Notify(Item: TCollectionItem; Action: TCollectionNotification);
begin
  inherited Notify(Item, Action);
  { Lifetime events must run even during BeginUpdate. TCollection calls Update after
    the actual insertion/removal, or once at EndUpdate, to refresh the view. }
  if Assigned(FOnItemNotify) then FOnItemNotify(Self, Item, Action);
end;

procedure TTyListItems.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyListItems.EndUpdate;
begin
  { Update(nil) also fires on individual structural edits. Only a batch needs
    to settle deferred header and scrollbar layout before the next paint. }
  FEndingUpdate := True;
  try
    inherited EndUpdate;
  finally
    FEndingUpdate := False;
  end;
end;

{ ---------------------------------------------------------------------------
  TTyListGroup
  --------------------------------------------------------------------------- }

function TTyListGroup.GetDisplayName: string;
begin
  if FCaption <> '' then
    Result := FCaption
  else
    Result := inherited GetDisplayName;
end;

constructor TTyListGroup.Create(ACollection: TCollection);
begin
  FFooterAlign := taLeftJustify;
  FTitleImage := -1;
  inherited Create(ACollection);
end;

procedure TTyListGroup.Assign(ASource: TPersistent);
var
  src: TTyListGroup;
begin
  if ASource is TTyListGroup then
  begin
    src := TTyListGroup(ASource);
    FCaption   := src.FCaption;
    FCollapsed := src.FCollapsed;
    FFooter := src.FFooter;
    FFooterAlign := src.FFooterAlign;
    FTitleImage := src.FTitleImage;
    Changed(False);
  end
  else
    inherited Assign(ASource);
end;

procedure TTyListGroup.SetFooter(const AValue: TCaption);
begin
  if FFooter = AValue then Exit;
  FFooter := AValue;
  Changed(False);
end;

procedure TTyListGroup.SetFooterAlign(AValue: TAlignment);
begin
  if FFooterAlign = AValue then Exit;
  FFooterAlign := AValue;
  Changed(False);
end;

procedure TTyListGroup.SetTitleImage(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FTitleImage = AValue then Exit;
  FTitleImage := AValue;
  Changed(False);
end;

procedure TTyListGroup.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Changed(False);
end;

procedure TTyListGroup.SetCollapsed(AValue: Boolean);
begin
  if FCollapsed = AValue then Exit;
  FCollapsed := AValue;
  Changed(False);
end;

{ ---------------------------------------------------------------------------
  TTyListGroups
  --------------------------------------------------------------------------- }

constructor TTyListGroups.Create(AOwner: TPersistent);
begin
  inherited Create(TTyListGroup);
  FOwner := AOwner;
end;

function TTyListGroups.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

function TTyListGroups.Add: TTyListGroup;
begin
  Result := TTyListGroup(inherited Add);
end;

function TTyListGroups.GetItem(AIndex: Integer): TTyListGroup;
begin
  Result := TTyListGroup(inherited Items[AIndex]);
end;

procedure TTyListGroups.SetItem(AIndex: Integer; AValue: TTyListGroup);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TTyListGroups.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Assigned(FOnChange) then FOnChange(Self);
end;

{ ---------------------------------------------------------------------------
  TTyCustomListView — lifecycle
  --------------------------------------------------------------------------- }

constructor TTyCustomListView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TTyListItems.Create(Self);
  FItems.OnChange := @ItemsCollectionChanged;
  FItems.OnItemNotify := @ItemsCollectionNotify;

  FGroups := TTyListGroups.Create(Self);
  FGroups.OnChange := @GroupsChanged;
  FGroupView := False;

  FViewStyle         := lvsReport;
  FRowHeight         := TyLvRowHeight;   { fallback; unused while FRowHeightExplicit=False }
  FRowHeightExplicit := False;           { follow --row-height (density-aware) until set }
  FShowColumnHeaders := True;
  FGridLines         := False;
  FRowSelect         := True;
  FHotTrack          := False;
  FMultiSelect       := False;
  FOwnerData         := False;
  FItemCount         := 0;

  FSortColumn    := -1;
  FSortDirection := sdAscending;
  FSortKind      := lskText;
  FAutoSort      := True;

  FItemIndex := -1;
  FAnchor    := -1;
  FPressItem := -1;
  FHeaderHot     := -1;   // #155
  FHeaderPressed := -1;
  FHot       := -1;

  FResizeCol     := NoColumn;
  FSearchTimeout := 1000;

  FOwnerDraw        := False;   // #412
  FHideSelection    := False;   // #414: the selection keeps showing, as it always has
  FTileSubLineCount := 1;       // #414: the one sub line a tile has always had
  FHintItem         := -1;
  FHeaderRPressed   := -1;

  { Header sub-object; wire its change hook so column edits re-layout. }
  FHeader := TTyHeader.Create;
  FHeader.Host := Self;
  FHeader.OnChange := @HeaderChanged;
  FHeader.SortStored := False;   // SortColumn / SortDirection stream under this control (#125)

  { Two embedded scrollbars, eager + hidden + non-designable (see TreeView 1835).
    TabStop=False: a standalone TTyScrollBar is focusable (it owns arrow/page keys), but a
    bar living INSIDE a list must not be — dragging it would take focus off the list view,
    which would then lose its focus ring and its keyboard navigation mid-scroll. }
  FScrollBarAutoHide := sbahDefault;   { matches the published default; set BEFORE the bars read it }
  FVScroll := TTyScrollBar.Create(Self);
  FVScroll.Parent            := Self;
  FVScroll.Kind              := tyControls.ScrollBar.sbVertical;   // not Forms' (implementation uses)
  FVScroll.TabStop           := False;
  FVScroll.AnimationsEnabled := False;
  { Necessarily the freshly-constructed default here — nobody can have set the property yet.
    Written anyway so this reads like the lazy hosts (ListBox/Memo): should these bars ever
    become lazy, the value would not quietly go missing. }
  FVScroll.AutoHide          := FScrollBarAutoHide;
  FVScroll.OnChange          := @VScrollChange;
  FVScroll.ControlStyle      := FVScroll.ControlStyle + [csNoDesignVisible];
  FVScroll.Visible           := False;

  FHScroll := TTyScrollBar.Create(Self);
  FHScroll.Parent            := Self;
  FHScroll.Kind              := tyControls.ScrollBar.sbHorizontal;
  FHScroll.TabStop           := False;
  FHScroll.AnimationsEnabled := False;
  FHScroll.AutoHide          := FScrollBarAutoHide;   { same as the vertical bar above }
  FHScroll.OnChange          := @HScrollChange;
  FHScroll.ControlStyle      := FHScroll.ControlStyle + [csNoDesignVisible];
  FHScroll.Visible           := False;

  FCheckboxes := False;
  FReadOnly   := True;    { rename is opt-in }
  FEditItem   := -1;

  { The persistent inline rename editor — hidden, non-tab-stop, parented to Self so it
    shares the list's client coordinate space and Controller (rule 3). Shown + positioned
    on demand by BeginEdit; dormant while ReadOnly. Rule 8: set csNoDesignVisible BEFORE
    Visible so the hidden editor never leaks into the IDE designer. }
  FEditor := TTyEdit.Create(Self);
  FEditor.Parent      := Self;
  FEditor.TabStop     := False;
  FEditor.ControlStyle := FEditor.ControlStyle + [csNoDesignVisible];
  FEditor.Visible     := False;
  FEditor.OnKeyDown   := @EditorKeyDown;   { Enter commits, Esc cancels }
  FEditor.OnExit      := @EditorExit;      { focus loss commits Explorer-style }

  TabStop := True;
  Width   := 280;
  Height  := 180;

  RebuildOrder;
end;

procedure TTyCustomListView.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
begin
  { No natural size, as LCL's own has none: 0 x 0 keeps the bounds, where TWinControl would
    otherwise size the control to its internal scroll bars or editor. }
  PreferredWidth := 0;
  PreferredHeight := 0;
end;

destructor TTyCustomListView.Destroy;
begin
  { Items go FIRST, and with OnItemNotify still armed: OnDeletion fires per row as the
    collection empties, and a control going away is exactly when a host holding owned
    objects in Data must free them. That means the handler can still call back into the
    control, so everything it might read -- the header above all -- has to outlive it. }
  FItems.OnChange := nil;
  FItems.Free;
  FItems := nil;
  FHeader.OnChange := nil;
  FHeader.Free;
  FGroups.OnChange := nil;
  FGroups.Free;
  { FVScroll / FHScroll owned by Self, freed by TComponent. }
  inherited Destroy;
end;

function TTyCustomListView.GetStyleTypeKey: string;
begin
  { Its own key, not the tree's. This control is not a tree: it draws icon / tile / small-icon
    flow cells, a horizontally scrolling report column band, ruled grid lines, collapsible
    group bands and a rubber band -- parts a tree has no concept of. While it rendered from
    'TyTreeView' a skin could not make an Explorer-style file list read differently from an
    outline tree, and could not even tell the report's COLUMN header apart from a GROUP band,
    because both resolved the one literal 'TyTreeHeader'. Its parts are now:
      TyListView               the frame (this key)
      TyListViewItem           a row / flow cell, per state
      TyListViewHeader         the report column-header band
      TyListViewHeaderSection  one column-header cell
      TyListViewGroupHeader    the collapsible group band (was welded to the header band)
      TyListViewCheckBox       the row checkbox
      TyListViewLine           the grid lines   (previously had no token at all)
      TyListViewMarquee        the rubber band  (previously had no token at all) }
  Result := 'TyListView';
end;

procedure TTyCustomListView.SetController(AValue: TTyCustomStyleController);
begin
  inherited SetController(AValue);
  if FVScroll <> nil then FVScroll.Controller := AValue;
  if FHScroll <> nil then FHScroll.Controller := AValue;
  { Rule 3: push the controller down, else an inline editor inside a single-instance-themed
    list pops up wearing the global default skin. }
  if FEditor <> nil then FEditor.Controller := AValue;
end;

procedure TTyCustomListView.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FLargeImages then FLargeImages := nil;
    if AComponent = FSmallImages then FSmallImages := nil;
    if AComponent = FStateImages then FStateImages := nil;               // #413
    if AComponent = FGroupHeaderImages then FGroupHeaderImages := nil;   // #414
  end;
end;

{ ---------------------------------------------------------------------------
  Data intake — the ONLY four readers
  --------------------------------------------------------------------------- }

function TTyCustomListView.GetItemCount: Integer;
begin
  if FOwnerData then
    Result := FItemCount
  else
    Result := FItems.Count;
end;

function TTyCustomListView.GetItemText(AIndex, AColumn: Integer): string;
begin
  Result := '';
  if FOwnerData then
  begin
    if Assigned(FOnGetItemText) then
      FOnGetItemText(Self, AIndex, AColumn, Result);
    Exit;
  end;
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  if AColumn <= 0 then
    Result := FItems[AIndex].Caption
  else if AColumn - 1 < FItems[AIndex].SubItems.Count then
    Result := FItems[AIndex].SubItems[AColumn - 1];
end;

function TTyCustomListView.GetItemImageIndex(AIndex, AColumn: Integer): Integer;
begin
  Result := -1;
  if FOwnerData then
  begin
    if Assigned(FOnGetItemImage) then
      FOnGetItemImage(Self, AIndex, AColumn, Result);
    Exit;
  end;
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  { The built-in item carries a single image, shown in the main/first column. }
  if AColumn <= 0 then
    Result := FItems[AIndex].ImageIndex;
end;

function TTyCustomListView.GetItemState(AIndex: Integer): TTyListItemStates;
begin
  Result := [];
  if FOwnerData then
  begin
    if Assigned(FOnGetItemState) then
      FOnGetItemState(Self, AIndex, Result);
    Exit;
  end;
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].States;
end;

function TTyCustomListView.GetItemGroup(AItemIndex: Integer): Integer;
begin
  Result := -1;
  if FOwnerData then
  begin
    if Assigned(FOnGetItemGroup) then
      FOnGetItemGroup(Self, AItemIndex, Result);   { item index in, GROUP index out (var) }
    Exit;
  end;
  if (AItemIndex >= 0) and (AItemIndex < FItems.Count) then
    Result := FItems[AItemIndex].GroupIndex;
end;

function TTyCustomListView.GetItemStateIndex(AIndex: Integer): Integer;
begin
  Result := -1;
  if FOwnerData then
  begin
    if Assigned(FOnGetItemStateIndex) then FOnGetItemStateIndex(Self, AIndex, Result);
    Exit;
  end;
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].StateIndex;
end;

function TTyCustomListView.GetItemOverlayIndex(AIndex: Integer): Integer;
begin
  Result := -1;
  if FOwnerData then
  begin
    if Assigned(FOnGetItemOverlayIndex) then FOnGetItemOverlayIndex(Self, AIndex, Result);
    Exit;
  end;
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].OverlayIndex;
end;

function TTyCustomListView.GetItemIndent(AIndex: Integer): Integer;
begin
  Result := 0;
  if FOwnerData then
  begin
    if Assigned(FOnGetItemIndent) then FOnGetItemIndent(Self, AIndex, Result);
  end
  else if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].Indent;
  if Result < 0 then Result := 0;
end;

{ ---------------------------------------------------------------------------
  Scale helpers
  --------------------------------------------------------------------------- }

function TTyCustomListView.Dpi: Integer;
begin
  Result := Font.PixelsPerInch;
  if Result <= 0 then Result := 96;
end;

function TTyCustomListView.ScaleI(ALogical: Integer): Integer;
begin
  Result := MulDiv(ALogical, Dpi, 96);
end;

function TTyCustomListView.UnscaleI(ADevice: Integer): Integer;
begin
  Result := MulDiv(ADevice, 96, Dpi);
end;

function TTyCustomListView.RtlLayout: Boolean;
begin
  Result := IsRightToLeft;
end;

function TTyCustomListView.ColumnAxis: TTyColumnAxis;
begin
  { -FOffsetX is this control's content origin (FOffsetX >= 0 here, unlike the tree's <= 0);
    the span source takes the origin so the sign lives in one place. The reflection band is
    the VIEWPORT -- [0, ViewportW) -- which is the strip RenderHeader and the report rows
    are painted across; the vertical bar's gutter beyond it is not part of it. }
  Result := TyColumnAxis(-FOffsetX, Dpi, RtlLayout, 0, CurrentMetrics.ViewportW);
end;

function TTyCustomListView.ToReadingX(AX: Integer): Integer;
begin
  { The exact inverse of the reflection, done by reflecting a 1px rect rather than writing
    `VW - 1 - X` out by hand: "X is inside ToScreen(R)" and "ToReadingX(X) is inside R" have
    to be the SAME predicate, and a hand-written version that is half a pixel out is exactly
    the "painted right, answers left" defect. LTR is the identity. }
  Result := AX;
  if not RtlLayout then Exit;
  Result := BidiFlipRect(Rect(AX, 0, AX + 1, 0),
                         Rect(0, 0, CurrentMetrics.ViewportW, 0), True).Left;
end;

{ ---------------------------------------------------------------------------
  Order / rank / selection housekeeping
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.RebuildOrder;
var
  cnt, i: Integer;
begin
  if UseGroupedLayout then
  begin
    { Grouped: FOrder holds only visible items, FRank has -1 for collapsed/out-of-range. }
    BuildGroupedOrder;
    Exit;
  end;
  cnt := GetItemCount;
  SetLength(FOrder, cnt);
  SetLength(FRank, cnt);
  for i := 0 to cnt - 1 do
  begin
    FOrder[i] := i;   { display i shows item i }
    FRank[i]  := i;   { item i sits at display i }
  end;
  if (FSortColumn >= 0) and (cnt > 1) then
  begin
    SetLength(FSortBuf, cnt);
    MergeSortOrder(0, cnt - 1);
    SetLength(FSortBuf, 0);
    SyncRank;
  end;
end;

{ ---------------------------------------------------------------------------
  Grouping engine (SP2b)
  --------------------------------------------------------------------------- }

function TTyCustomListView.UseGroupedLayout: Boolean;
begin
  { lvsList (column-major) cannot host group bands, so it falls back to the flat SP1 path. }
  Result := FGroupView and (FViewStyle <> lvsList);
end;

function TTyCustomListView.GroupHeaderHeightPx: Integer;
begin
  Result := ScaleI(StyleMetric('--listview-group-header-height', TyLvGroupHeaderH));
end;

function TTyCustomListView.GroupFooterHeightPx: Integer;
begin
  { #414. A footer is a line of text: the group band's height unless a theme says otherwise. }
  Result := ScaleI(StyleMetric('--listview-group-footer-height',
    StyleMetric('--listview-group-header-height', TyLvGroupHeaderH)));
end;

{ Stable merge sort of a sub-array by the SAME comparator Sort uses (ties by item index, so
  it stays stable). ABuf is a caller-owned scratch buffer at least AHi+1 long. }
procedure TTyCustomListView.MergeSortRange(var A: TTyIntArray; ALo, AHi: Integer; var ABuf: TTyIntArray);
var
  mid, i, j, k: Integer;
begin
  if ALo >= AHi then Exit;
  mid := (ALo + AHi) div 2;
  MergeSortRange(A, ALo, mid, ABuf);
  MergeSortRange(A, mid + 1, AHi, ABuf);
  i := ALo; j := mid + 1; k := ALo;
  while (i <= mid) and (j <= AHi) do
  begin
    if CompareItems(A[i], A[j]) <= 0 then
    begin
      ABuf[k] := A[i]; Inc(i);
    end
    else
    begin
      ABuf[k] := A[j]; Inc(j);
    end;
    Inc(k);
  end;
  while i <= mid do begin ABuf[k] := A[i]; Inc(i); Inc(k); end;
  while j <= AHi do begin ABuf[k] := A[j]; Inc(j); Inc(k); end;
  for k := ALo to AHi do
    A[k] := ABuf[k];
end;

procedure TTyCustomListView.BuildGroupedOrder;
var
  cnt, gcnt, i, g, bucket, total, p, k, b, maxLen: Integer;
  itemBucket: TTyIntArray;         { item index -> bucket index (0..gcnt, gcnt = implicit) }
  fillPos:    TTyIntArray;         { running write cursor per bucket }
  buckets:    array of TTyIntArray;{ length gcnt+1; each holds ITEM indices in natural order }
  infoArray:  TTyListGroupInfoArray;
  buf:        TTyIntArray;
  m:          TTyListMetrics;
  collapsed:  Boolean;
begin
  { Explicit init of the managed locals (FPC hint 5091). }
  itemBucket := nil;
  fillPos := nil;
  buckets := nil;
  infoArray := nil;
  buf := nil;
  cnt  := GetItemCount;
  gcnt := FGroups.Count;

  { Pass 1: classify each item into a bucket (two-pass fill avoids O(n^2) append growth). }
  SetLength(itemBucket, cnt);
  SetLength(buckets, gcnt + 1);
  SetLength(fillPos, gcnt + 1);   { zero-filled }
  for i := 0 to cnt - 1 do
  begin
    g := GetItemGroup(i);                     { item index -> group index (or -1) }
    if (g < 0) or (g >= gcnt) then
      bucket := gcnt                          { implicit headerless bucket, after all real groups }
    else
      bucket := g;
    itemBucket[i] := bucket;
    Inc(fillPos[bucket]);
  end;
  for b := 0 to gcnt do
  begin
    SetLength(buckets[b], fillPos[b]);
    fillPos[b] := 0;
  end;
  { Pass 2: fill buckets in ascending item index = the group-local natural order. }
  for i := 0 to cnt - 1 do
  begin
    bucket := itemBucket[i];
    buckets[bucket][fillPos[bucket]] := i;
    Inc(fillPos[bucket]);
  end;

  { Per-bucket stable sort with the active comparator (only when a sort column is set). }
  if FSortColumn >= 0 then
  begin
    maxLen := 0;
    for b := 0 to gcnt do
      if Length(buckets[b]) > maxLen then maxLen := Length(buckets[b]);
    SetLength(buf, maxLen);
    for b := 0 to gcnt do
      if Length(buckets[b]) > 1 then
        MergeSortRange(buckets[b], 0, High(buckets[b]), buf);
  end;

  { Concatenate the NON-collapsed buckets into FOrder (display positions cover visible items
    only). The implicit bucket (b = gcnt) is never collapsible. }
  total := 0;
  for b := 0 to gcnt do
  begin
    collapsed := (b < gcnt) and FGroups[b].Collapsed;
    if not collapsed then Inc(total, Length(buckets[b]));
  end;
  SetLength(FOrder, total);
  p := 0;
  for b := 0 to gcnt do
  begin
    collapsed := (b < gcnt) and FGroups[b].Collapsed;
    if collapsed then Continue;
    for k := 0 to High(buckets[b]) do
    begin
      FOrder[p] := buckets[b][k];   { display p shows this item }
      Inc(p);
    end;
  end;

  { FRank: -1 everywhere (covers collapsed + out-of-range), then filled from FOrder. }
  SetLength(FRank, cnt);
  for i := 0 to cnt - 1 do
    FRank[i] := -1;
  for p := 0 to High(FOrder) do
    FRank[FOrder[p]] := p;         { item FOrder[p] lives at display p }

  { Info array parallels the buckets: real groups carry a header, the implicit bucket does not
    and is never collapsed. Cache the vertical map (the sole grouped geometry source). }
  SetLength(infoArray, gcnt + 1);
  for b := 0 to gcnt - 1 do
  begin
    infoArray[b].Count     := Length(buckets[b]);
    infoArray[b].Collapsed := FGroups[b].Collapsed;
    infoArray[b].HasHeader := True;
    infoArray[b].HasFooter := FGroups[b].Footer <> '';   // #414
  end;
  infoArray[gcnt].Count     := Length(buckets[gcnt]);
  infoArray[gcnt].Collapsed := False;
  infoArray[gcnt].HasHeader := False;
  infoArray[gcnt].HasFooter := False;

  m := CurrentMetrics;
  FGroupMap := TyListBuildGroupMap(infoArray, m, GroupHeaderHeightPx, GroupFooterHeightPx);
end;

{ Re-derive the metric-dependent map (Tops) from the cached info array (Counts/Collapsed/
  HasHeader are metric-independent, so FOrder/FRank need not be rebuilt). O(G). Keeps grouped
  geometry correct after a resize or a scrollbar-visibility flip changed the metrics. }
procedure TTyCustomListView.RefreshGroupMap;
var
  m: TTyListMetrics;
begin
  m := CurrentMetrics;
  FGroupMap := TyListBuildGroupMap(FGroupMap.Groups, m, GroupHeaderHeightPx, GroupFooterHeightPx);
end;

procedure TTyCustomListView.SyncRank;
var
  p: Integer;
begin
  { Rebuild the inverse map after FOrder was permuted. }
  if Length(FRank) <> Length(FOrder) then
    SetLength(FRank, Length(FOrder));
  for p := 0 to High(FOrder) do
    FRank[FOrder[p]] := p;   { item FOrder[p] now lives at display p }
end;

procedure TTyCustomListView.SyncArrays;
var
  cnt: Integer;
begin
  { A paint or hit test explicitly requested during a batch needs current rows:
    the count alone cannot detect a move, a deletion + add, or a vanished group. }
  if BatchActive or (FGroups.UpdateCount > 0) then
  begin
    RefreshItems(True);
    Exit;
  end;
  cnt := GetItemCount;
  { Contract: judge staleness by FRank, not FOrder. FRank is always ItemCount long; FOrder is
    only the VISIBLE count under grouping (shorter whenever a group is collapsed), so testing
    it here would force a needless rebuild every pass once anything is collapsed. In the flat
    path the two lengths always move together, so this is behaviourally identical there. }
  if Length(FRank) <> cnt then
    RebuildOrder
  else if UseGroupedLayout then
    RefreshGroupMap;   { metrics may have changed (resize / scrollbar flip); keep Tops fresh }
  if Length(FSelected) <> cnt then
    SetLength(FSelected, cnt);
  ClampIndex(FItemIndex);
  ClampIndex(FAnchor);
  ClampIndex(FHot);
end;

procedure TTyCustomListView.EnsureSelectedLen;
begin
  if Length(FSelected) <> GetItemCount then
    SetLength(FSelected, GetItemCount);
end;

procedure TTyCustomListView.ClearAllBits;
var
  i: Integer;
begin
  EnsureSelectedLen;
  for i := 0 to High(FSelected) do
    FSelected[i] := False;
end;

procedure TTyCustomListView.ClampIndex(var AIndex: Integer);
var
  cnt: Integer;
begin
  cnt := GetItemCount;
  if AIndex >= cnt then AIndex := cnt - 1;   { cnt=0 -> -1 }
  if AIndex < -1 then AIndex := -1;
end;

function TTyCustomListView.DisplayToItem(APos: Integer): Integer;
begin
  { display pos -> item index (bounds-guarded so stale indices never crash) }
  if (APos >= 0) and (APos < Length(FOrder)) then
    Result := FOrder[APos]
  else
    Result := -1;
end;

function TTyCustomListView.ItemToDisplay(AItem: Integer): Integer;
begin
  { item index -> display pos (bounds-guarded) }
  if (AItem >= 0) and (AItem < Length(FRank)) then
    Result := FRank[AItem]
  else
    Result := -1;
end;

function TTyCustomListView.IsSelectedItem(AItem: Integer): Boolean;
begin
  if (AItem < 0) or (AItem >= GetItemCount) then Exit(False);
  if FMultiSelect then
  begin
    if AItem < Length(FSelected) then
      Result := FSelected[AItem]
    else
      Result := False;
  end
  else
    Result := (AItem = FItemIndex);
end;

procedure TTyCustomListView.SetSingleSelection(AItem: Integer);
var
  before: TTyIntArray;
begin
  { Ask first: a vetoed change must leave the control exactly as it was. }
  if not CanChange(AItem, ctState) then Exit;
  before := SnapshotSelection;
  EnsureSelectedLen;
  ClearAllBits;
  if (AItem >= 0) and FMultiSelect and (AItem < Length(FSelected)) then
    FSelected[AItem] := True;
  FItemIndex := AItem;
  FAnchor    := AItem;
  if not BatchActive then Invalidate;
  { LCL order: Change first, then DoSelectItem (customlistview.inc:405-406). }
  DoChange(AItem, ctState);
  FireSelectionDelta(before);
end;

procedure TTyCustomListView.SelectRangeByDisplay(AAnchorItem, ATargetItem: Integer);
var
  aPos, tPos, lo, hi, p, it: Integer;
begin
  EnsureSelectedLen;
  if AAnchorItem < 0 then AAnchorItem := ATargetItem;
  aPos := ItemToDisplay(AAnchorItem);   { item index -> display pos }
  tPos := ItemToDisplay(ATargetItem);   { item index -> display pos }
  if TyListRangeBounds(aPos, tPos, lo, hi) then
  begin
    ClearAllBits;
    for p := lo to hi do
    begin
      it := DisplayToItem(p);           { display pos -> item index }
      if (it >= 0) and (it < Length(FSelected)) then
        FSelected[it] := True;
    end;
  end;
end;

procedure TTyCustomListView.DoChange(AIndex: Integer; AChange: TTyItemChange);
begin
  if Assigned(FOnChange) then FOnChange(Self, AIndex, AChange);
end;

function TTyCustomListView.CanChange(AIndex: Integer; AChange: TTyItemChange): Boolean;
begin
  { LCL's CanChange (customlistview.inc:208): default True, the host lowers it. Unlike LCL
    -- where the veto only ever reaches the Win32 widgetset -- this control is its own
    "widgetset", so the answer is honoured on every platform. }
  Result := True;
  if Assigned(FOnChanging) then
    FOnChanging(Self, AIndex, AChange, Result);
end;

procedure TTyCustomListView.DoSelectItem(AIndex: Integer; ASelected: Boolean);
begin
  if Assigned(FOnSelectItem) then FOnSelectItem(Self, AIndex, ASelected);
end;

function TTyCustomListView.SnapshotSelection: TTyIntArray;
var
  i, n, cnt: Integer;
begin
  Result := nil;
  { Nobody listening -> no scan and no allocation. This is what keeps a virtual list with a
    million rows from paying for a delta it would only throw away. }
  if not Assigned(FOnSelectItem) then Exit;
  cnt := GetItemCount;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    SetLength(Result, cnt);
    n := 0;
    for i := 0 to cnt - 1 do
      if (i < Length(FSelected)) and FSelected[i] then
      begin
        Result[n] := i;
        Inc(n);
      end;
    SetLength(Result, n);
  end
  else if (FItemIndex >= 0) and (FItemIndex < cnt) then
  begin
    { Single mode: the selection IS the focused item (see IsSelectedItem); the bit array is
      not consulted, so reading it here would report a stale multi-mode selection. }
    SetLength(Result, 1);
    Result[0] := FItemIndex;
  end;
end;

procedure TTyCustomListView.FireSelectionDelta(const ABefore: TTyIntArray);
var
  after: TTyIntArray;
  a, b: Integer;
begin
  if not Assigned(FOnSelectItem) then Exit;
  after := SnapshotSelection;
  { Both lists are ascending, so one merge walk finds every difference in O(n) and reports
    the rows in item order. }
  a := 0;
  b := 0;
  while (a < Length(ABefore)) or (b < Length(after)) do
  begin
    if (b >= Length(after)) or
       ((a < Length(ABefore)) and (ABefore[a] < after[b])) then
    begin
      DoSelectItem(ABefore[a], False);   { was selected, is not: the abandoned row }
      Inc(a);
    end
    else if (a >= Length(ABefore)) or (after[b] < ABefore[a]) then
    begin
      DoSelectItem(after[b], True);      { newly selected }
      Inc(b);
    end
    else
    begin
      Inc(a);                            { in both: unchanged, stays silent }
      Inc(b);
    end;
  end;
end;

function TTyCustomListView.StatesFor(AItem: Integer): TTyStateSet;
begin
  Result := [];
  if not IsEnabled then
  begin
    Include(Result, tysDisabled);
    Exit;
  end;
  { Selected WINS over hover (mirrors TTyTreeView's row states): a selected row that is
    also hovered must keep its selection background, not fall to the plain :hover grey —
    otherwise the resolve applies :hover LAST and its background overrides :selected,
    leaving the selected row's light text on a grey hover fill. Hover feedback is for
    UNSELECTED rows only. }
  { #165: lisDisabled draws the item disabled; MouseDown refuses it. }
  if lisDisabled in GetItemState(AItem) then
  begin
    Include(Result, tysDisabled);
    Exit;
  end;
  { #414: HideSelection draws a selected item as an unselected one while the focus is
    elsewhere -- the rename editor is part of the list, so a rename keeps it showing. }
  if IsSelectedItem(AItem) and not (FHideSelection and not Focused
     and not ((FEditor <> nil) and FEditor.Visible and FEditor.Focused)) then
    Include(Result, tysSelected)
  else if FHotTrack and (AItem = FHot) then
    Include(Result, tysHover);
  if Result = [] then
    Include(Result, tysNormal);
end;

function TTyCustomListView.GetDisplayText(ADisplayPos: Integer): string;
begin
  { callback domain is DISPLAY position -> map to item, then read column 0 }
  Result := GetItemText(DisplayToItem(ADisplayPos), 0);
end;

{ ---------------------------------------------------------------------------
  Metrics + scrollbars
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.FillMetrics(out AMetrics: TTyListMetrics; AViewW, AViewH: Integer);
var
  sz: TSize;
  icon: Integer;
begin
  AMetrics := Default(TTyListMetrics);
  AMetrics.ViewStyle := FViewStyle;
  AMetrics.ViewportW := AViewW;
  AMetrics.ViewportH := AViewH;
  { Asked ONCE per layout pass and carried in the record, so the geometry functions, the
    hit tests and the navigation all read the same answer -- they take the metrics, not
    the control, and a second question could be answered differently mid-frame. }
  AMetrics.RightToLeft := RtlLayout;
  AMetrics.HGap := ScaleI(StyleMetric('--listview-hgap', TyLvHGap));
  AMetrics.VGap := ScaleI(StyleMetric('--listview-vgap', TyLvVGap));
  AMetrics.Pad  := ScaleI(StyleMetric('--listview-cell-padding', TyLvPad));
  if FViewStyle in [lvsIcon, lvsTile] then icon := StyleMetric('--listview-large-icon-size', TyLvLargeIcon) else icon := StyleMetric('--listview-small-icon-size', TyLvSmallIcon);
  AMetrics.IconPx := ScaleI(icon);
  AMetrics.LabelH := ScaleI(StyleMetric('--listview-label-height', TyLvLabelH));
  case FViewStyle of
    lvsIcon: AMetrics.LabelW := ScaleI(StyleMetric('--listview-icon-label-width', TyLvIconLabelW));
    lvsTile: AMetrics.LabelW := ScaleI(StyleMetric('--listview-tile-label-width', TyLvTileLabelW));
  else
    AMetrics.LabelW := ScaleI(StyleMetric('--listview-small-label-width', TyLvSmallLabelW));
  end;
  AMetrics.TileLines := 1 + FTileSubLineCount;   // #414: the caption and its sub lines
  AMetrics.RowH   := ScaleI(GetRowHeight);
  if (FViewStyle = lvsReport) and FShowColumnHeaders and (hoVisible in FHeader.Options) then
    AMetrics.HeaderH := ScaleI(FHeader.Height)
  else
    AMetrics.HeaderH := 0;
  AMetrics.ReportWidth := ScaleI(FHeader.Columns.TotalWidth);
  sz := TyListCellSize(AMetrics);
  AMetrics.CellW := sz.cx;
  AMetrics.CellH := sz.cy;
end;

function TTyCustomListView.CurrentMetrics: TTyListMetrics;
var
  vw, vh, sb: Integer;
begin
  sb := ScaleI(StyleMetric('--scrollbar-size', TyScrollbarSize));
  vw := ClientWidth;
  vh := ClientHeight;
  if (FVScroll <> nil) and FVScroll.Visible then Dec(vw, sb);
  if (FHScroll <> nil) and FHScroll.Visible then Dec(vh, sb);
  if vw < 0 then vw := 0;
  if vh < 0 then vh := 0;
  FillMetrics(Result, vw, vh);
end;

function TTyCustomListView.ScrollBarFrameStyle: TTyStyleSet;
begin
  Result := CurrentStyle;   // RenderTo's DrawFrame uses exactly this
end;

function TTyCustomListView.EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
begin
  Result := (ABar = FVScroll) or (ABar = FHScroll);
end;

procedure TTyCustomListView.UpdateScrollBars;
var
  cnt, sb, vw, vh, pass, regionH, maxV, maxH: Integer;
  m: TTyListMetrics;
  ext: TSize;
  needV, needH, vertCap, horzCap: Boolean;
begin
  if csDestroying in ComponentState then Exit;
  cnt := GetItemCount;
  sb  := ScaleI(StyleMetric('--scrollbar-size', TyScrollbarSize));
  { Which axis can scroll at all (see the flow table in the Layout unit). }
  vertCap := FViewStyle in [lvsReport, lvsIcon, lvsSmallIcon, lvsTile];
  horzCap := FViewStyle in [lvsReport, lvsList];

  needV := False;
  needH := False;
  vw := ClientWidth;
  vh := ClientHeight;
  { Two passes converge the cross-steal (a bar on one axis shrinks the other). }
  for pass := 0 to 1 do
  begin
    vw := ClientWidth  - IfThen(needV, sb, 0);
    vh := ClientHeight - IfThen(needH, sb, 0);
    if vw < 0 then vw := 0;
    if vh < 0 then vh := 0;
    FillMetrics(m, vw, vh);
    ext := TyListContentExtent(cnt, m);
    { Grouped height comes from the group map (header bands + per-group bodies), rebuilt for
      THESE pass metrics from the stable info array so the two-pass convergence stays correct. }
    if UseGroupedLayout then
      ext.cy := TyListGroupContentHeight(TyListBuildGroupMap(FGroupMap.Groups, m,
        GroupHeaderHeightPx, GroupFooterHeightPx));
    needV := vertCap and (ext.cy > vh - m.HeaderH);
    needH := horzCap and (ext.cx > vw);
  end;

  vw := ClientWidth  - IfThen(needV, sb, 0);
  vh := ClientHeight - IfThen(needH, sb, 0);
  if vw < 0 then vw := 0;
  if vh < 0 then vh := 0;
  { 两条都**贴边**:竖条 (ClientWidth-sb, 0) 高 vh,横条 (0, ClientHeight-sb) 宽 vw,右下角那
    一格两条都不占。条盖住的边框和焦点环由条自己画回去(ITyScrollBarFrameHost,见
    TTyScrollBar.RenderTo);从前内缩、圆角上再截短两端,真机上读出来是「条飘着的」。 }
  FillMetrics(m, vw, vh);
  ext := TyListContentExtent(cnt, m);
  if UseGroupedLayout then
    ext.cy := TyListGroupContentHeight(TyListBuildGroupMap(FGroupMap.Groups, m,
      GroupHeaderHeightPx, GroupFooterHeightPx));

  regionH := vh - m.HeaderH;
  if regionH < 0 then regionH := 0;

  { Clamp scroll offsets to the (device-pixel) content range. }
  maxV := ext.cy - regionH;  if maxV < 0 then maxV := 0;
  maxH := ext.cx - vw;       if maxH < 0 then maxH := 0;
  if FOffsetY > maxV then FOffsetY := maxV;
  if FOffsetY < 0 then FOffsetY := 0;
  if FOffsetX > maxH then FOffsetX := maxH;
  if FOffsetX < 0 then FOffsetX := 0;

  { Vertical bar. }
  if needV then
  begin
    FVScroll.Width := sb;
    FVScroll.Controller := Self.Controller;
    if not FVScroll.Dragging then
      FVScroll.SetBounds(ClientWidth - sb, 0, sb, vh);
    FSyncingScroll := True;
    try
      FVScroll.Min      := 0;
      { Max is the maximum POSITION, not the content size -- TyScrollThumbRect sizes the
        thumb as PageSize/((Max-Min)+PageSize) and only reaches the track end at
        Position = Max. Feeding it ext.cy would undersize the thumb, leave a permanent gap
        below it, and make a drag to the bottom snap back. Same convention as TTyListBox. }
      FVScroll.Max      := maxV;
      FVScroll.PageSize := regionH;
      FVScroll.Position := FOffsetY;
    finally
      FSyncingScroll := False;
    end;
    FVScroll.Visible := True;
  end
  else
  begin
    FVScroll.Visible := False;
    FOffsetY := 0;
  end;

  { Horizontal bar. }
  if needH then
  begin
    FHScroll.Height := sb;
    FHScroll.Controller := Self.Controller;
    { A mirrored list scrolls from the RIGHT: Position = Min shows the reading start, which
      is now the right-hand end of the content. The bar has to be told, because
      MirrorHorizontal is opt-in and deliberately NOT wired to BiDiMode -- a bar must never
      mirror ahead of the content it scrolls, and until this commit this one's content did
      not. Same call TTyCustomGrid makes for the same reason. }
    FHScroll.MirrorHorizontal := RtlLayout;
    if not FHScroll.Dragging then
      FHScroll.SetBounds(0, ClientHeight - sb, vw, sb);
    FSyncingScroll := True;
    try
      FHScroll.Min      := 0;
      FHScroll.Max      := maxH;   { maximum position, not content width -- see above }
      FHScroll.PageSize := vw;
      FHScroll.Position := FOffsetX;
    finally
      FSyncingScroll := False;
    end;
    FHScroll.Visible := True;
  end
  else
  begin
    FHScroll.Visible := False;
    FOffsetX := 0;
  end;
end;

procedure TTyCustomListView.VScrollChange(Sender: TObject);
begin
  if FSyncingScroll then Exit;
  EndEdit(True);   { rule 4: the edited cell scrolls away — commit + close before it moves }
  FOffsetY := FVScroll.Position;
  Invalidate;
end;

procedure TTyCustomListView.HScrollChange(Sender: TObject);
begin
  if FSyncingScroll then Exit;
  EndEdit(True);   { rule 4 }
  FOffsetX := FHScroll.Position;
  Invalidate;
end;

procedure TTyCustomListView.SetScrollBarAutoHide(const AValue: TTyScrollBarAutoHide);
begin
  if FScrollBarAutoHide = AValue then Exit;
  FScrollBarAutoHide := AValue;
  { Both bars exist from the constructor, so these two lines are the only path a value
    actually travels by; the nil guards are defensive. }
  if FVScroll <> nil then FVScroll.AutoHide := AValue;
  if FHScroll <> nil then FHScroll.AutoHide := AValue;
end;

{ ---------------------------------------------------------------------------
  Sorting
  --------------------------------------------------------------------------- }

function TTyCustomListView.ItemActivates(AIndex: Integer): Boolean;
begin
  Result := Assigned(FOnItemActivate);
end;

procedure TTyCustomListView.DoItemActivate(AIndex: Integer);
begin
  if Assigned(FOnItemActivate) then FOnItemActivate(Self, AIndex);
end;

function TTyCustomListView.CompareItems(AItemA, AItemB: Integer): Integer;
var
  c: Integer;
begin
  if Assigned(FOnCompare) then
  begin
    c := 0;
    FOnCompare(Self, AItemA, AItemB, FSortColumn, c);
    { The built-in comparator bakes direction in; a user handler does not, so we
      apply it here. The tie-break below is NEVER flipped, keeping the sort stable
      in both directions. }
    if FSortDirection = sdDescending then c := -c;
  end
  else
    c := TyListCompareCells(GetItemText(AItemA, FSortColumn),
                            GetItemText(AItemB, FSortColumn),
                            FSortKind, FSortDirection);
  if c = 0 then
    c := AItemA - AItemB;   { stable tie-break by item index }
  Result := c;
end;

procedure TTyCustomListView.MergeSortOrder(ALo, AHi: Integer);
var
  mid, i, j, k: Integer;
begin
  if ALo >= AHi then Exit;
  mid := (ALo + AHi) div 2;
  MergeSortOrder(ALo, mid);
  MergeSortOrder(mid + 1, AHi);
  i := ALo; j := mid + 1; k := ALo;
  while (i <= mid) and (j <= AHi) do
  begin
    if CompareItems(FOrder[i], FOrder[j]) <= 0 then
    begin
      FSortBuf[k] := FOrder[i]; Inc(i);
    end
    else
    begin
      FSortBuf[k] := FOrder[j]; Inc(j);
    end;
    Inc(k);
  end;
  while i <= mid do begin FSortBuf[k] := FOrder[i]; Inc(i); Inc(k); end;
  while j <= AHi do begin FSortBuf[k] := FOrder[j]; Inc(j); Inc(k); end;
  for k := ALo to AHi do
    FOrder[k] := FSortBuf[k];
end;

procedure TTyCustomListView.Sort;
begin
  if BatchActive then Exit;
  { Rule 4: rows move under a sort. Commit + close the editor first so it never hangs over a
    stale cell. (FEditItem is an item index, so a commit lands on the right row regardless.)
    EndEdit clears FEditItem before CommitEdit, so the caption write this triggers cannot
    recurse back into Sort. }
  EndEdit(True);
  RebuildOrder;
  Invalidate;
end;

{ ---------------------------------------------------------------------------
  Public API — batching / virtual mode
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

function TTyCustomListView.BatchActive: Boolean;
begin
  Result := FRefreshing or (FUpdateCount > 0) or
    (not FOwnerData and (FItems <> nil) and (FItems.UpdateCount > 0));
end;

procedure TTyCustomListView.EndUpdate;
begin
  if FUpdateCount > 0 then Dec(FUpdateCount);
  if BatchActive then Exit;
  RefreshItems(True);
  Invalidate;
end;

procedure TTyCustomListView.ItemsChanged;
begin
  if BatchActive then Exit;
  RefreshItems(FItems.FEndingUpdate);
  Invalidate;
end;

procedure TTyCustomListView.RefreshItems(ALayout: Boolean);
var
  cnt: Integer;
  inUpdate: Boolean;
begin
  if FRefreshing then Exit;
  { A paint or a hit test asking for the rows as they are now, before EndUpdate. }
  inUpdate := BatchActive or (FGroups.UpdateCount > 0);
  FRefreshing := True;
  try
    if FOwnerData then
    begin
      FStateRowCount := 0;
      FPressItem := -1;   { #253: no identity to follow in the app's store }
    end
    else
      RemapRowsToItems;
    { Rule 5: cancel a vanished edit. Rule 9: commit a surviving edit before
      sorting. Its caption write belongs to this refresh, so must not re-enter it.
      #322: not inside an update, where the user may still be typing: the editor follows
      its row below, and the refresh at EndUpdate commits it. }
    if (FEditor <> nil) and (FEditItem >= 0) then
    begin
      if FEditItem >= GetItemCount then EndEdit(False)
      else if (FSortColumn >= 0) and not inUpdate then
      begin
        EndEdit(True);
        { #322: the commit ran the host's OnEdited and OnChange, which may have added or
          removed items; their rows follow them as the others did above. }
        if not FOwnerData then RemapRowsToItems;
      end;
    end;
    cnt := GetItemCount;
    SetLength(FSelected, cnt);
    ClampIndex(FItemIndex);
    ClampIndex(FAnchor);
    ClampIndex(FHot);
    RebuildOrder;   { flat or grouped, including the sort, in one pass }
    if ALayout then
    begin
      UpdateScrollBars;
      ApplyHeaderAutoSize;
      if UseGroupedLayout then RefreshGroupMap;
    end;
    if (FEditor <> nil) and (FEditItem >= 0) and (FEditItem < cnt) then
      FEditor.BoundsRect := EditorBoundsFor(FEditItem);
  finally
    FRefreshing := False;
  end;
end;

procedure TTyCustomListView.ItemsCollectionChanged(Sender: TObject);
begin
  if FOwnerData then Exit;     { the collection is dormant in virtual mode }
  ItemsChanged;
end;

procedure TTyCustomListView.ItemsCollectionNotify(Sender: TObject; AItem: TCollectionItem;
  AAction: TCollectionNotification);
var
  idx: Integer;
begin
  if (AItem = nil) or (AAction = cnDeleting) then Exit;
  if AAction = cnAdded then TTyListItem(AItem).FStateRow := -1;
  if FOwnerData then Exit;     { no collection lifetime to report in virtual mode }
  { FPC appends before cnAdded and clears from the end. Index scans the collection,
    so use the last position directly on these two common bulk paths. }
  idx := FItems.Count - 1;
  if (idx < 0) or (FItems[idx] <> AItem) then idx := AItem.Index;
  case AAction of
    cnAdded:
      begin
        { A plain append leaves existing indices alone. Let OnInsert and batch
          callers select the new row without remapping the entire collection. }
        if idx = FStateRowCount then
        begin
          TTyListItem(AItem).FStateRow := idx;
          Inc(FStateRowCount);
        end;
        DoInsert(idx);
      end;
    { cnExtracting ONLY. Delete(i) fires cnDeleting and then, through the item's destructor,
      cnExtracting (collect.inc:391-398); Clear and the destructor go straight to the item's
      Free and fire cnExtracting alone (:362-365). Reacting to both would report every
      Delete twice and every Clear once -- an inconsistency the host cannot compensate for.
      cnExtracting is the one path every removal takes, and it still runs BEFORE the item
      leaves the list, which is what keeps the index and the Data payload valid. }
    cnExtracting: DoDeletion(idx);
  end;
end;

procedure TTyCustomListView.SyncSelectionRows(AIndex: Integer; AReading: Boolean);
begin
  { Public selection calls address today's item indices, even before EndUpdate. }
  if FRefreshing or FOwnerData or not BatchActive then Exit;
  { A row still where it was keeps its own state. That is all a read of it needs (#322: a read
    of every row was a remap of every row); a change reported to OnSelectItem compares the
    whole selection before and after, so then every row must be current. }
  if (AIndex >= 0) and (AIndex < FStateRowCount) and (FItems.Count = FStateRowCount)
     and (FItems[AIndex].FStateRow = AIndex)
     and (AReading or not Assigned(FOnSelectItem)) then Exit;
  RemapRowsToItems;
end;

procedure TTyCustomListView.RemapRowsToItems;
var
  i, n, r: Integer;
  rows: array of Integer;
  sel: array of Boolean;

  function NewRow(ARow: Integer): Integer;
  begin
    Result := -1;
    if (ARow >= 0) and (ARow < Length(rows)) then Result := rows[ARow];
  end;

begin
  n := FItems.Count;
  { Appends and property edits usually leave all old rows in place. }
  if n = FStateRowCount then
  begin
    i := 0;
    while (i < n) and (FItems[i].FStateRow = i) do Inc(i);
    if i = n then Exit;
  end;
  SetLength(rows, FStateRowCount);
  for i := 0 to High(rows) do rows[i] := -1;   { deleted unless found below }
  for i := 0 to n - 1 do
  begin
    r := FItems[i].FStateRow;
    if (r >= 0) and (r < Length(rows)) then rows[r] := i;
    FItems[i].FStateRow := i;
  end;
  FStateRowCount := n;
  if Length(rows) > 0 then
  begin
    SetLength(sel, n);
    for i := 0 to High(FSelected) do
      if FSelected[i] then
      begin
        r := NewRow(i);
        if r >= 0 then sel[r] := True;
      end;
    FSelected := sel;
    if (FEditor <> nil) and (FEditItem >= 0) then
    begin
      r := NewRow(FEditItem);
      if r < 0 then EndEdit(False) else FEditItem := r;   { rule 5: never into a row that went }
    end;
    FItemIndex := NewRow(FItemIndex);
    FAnchor := NewRow(FAnchor);
    FHot := NewRow(FHot);
    FPressItem := NewRow(FPressItem);   { #253: the pressed row is its item's, or nobody's }
  end;
end;

procedure TTyCustomListView.DoInsert(AIndex: Integer);
begin
  if Assigned(FOnInsert) then FOnInsert(Self, AIndex);
end;

procedure TTyCustomListView.DoDeletion(AIndex: Integer);
begin
  if Assigned(FOnDeletion) then FOnDeletion(Self, AIndex);
end;

function TTyCustomListView.GetColumns: TTyColumns;
begin
  Result := FHeader.Columns;
end;

function TTyCustomListView.GetColumn(AIndex: Integer): TTyColumn;
begin
  // Out of range is nil rather than an exception: `if LV.Column[i] <> nil` is how the
  // rest of this control's index-first surface is written.
  if (AIndex >= 0) and (AIndex < FHeader.Columns.Count) then
    Result := FHeader.Columns[AIndex]
  else
    Result := nil;
end;

function TTyCustomListView.GetColumnCount: Integer;
begin
  Result := FHeader.Columns.Count;
end;

procedure TTyCustomListView.Loaded;
begin
  inherited Loaded;
  FSpringW := UnscaleI(ClientWidth);   // #155: the authored widths are for this width
  if (FSortColumn < 0) and (FHeader.SortColumn >= 0) then
  begin
    FSortColumn := FHeader.SortColumn;
    FSortDirection := FHeader.SortDirection;
  end
  else
  begin
    FHeader.SortColumn := FSortColumn;
    FHeader.SortDirection := FSortDirection;
  end;
  if FSortColumn >= 0 then Sort;
  ApplyHeaderAutoSize;
end;

procedure TTyCustomListView.HeaderChanged(Sender: TObject);
begin
  if (csLoading in ComponentState) or FAutoSizing then Exit;
  { #125: one sort state. Header.SortColumn / SortDirection set by the host (or assigned with
    the header) sort the list as this control's own two properties do. }
  if (FHeader.SortColumn <> FSortColumn) or (FHeader.SortDirection <> FSortDirection) then
  begin
    FSortColumn := FHeader.SortColumn;
    if FSortColumn < -1 then FSortColumn := -1;
    FSortDirection := FHeader.SortDirection;
    if FSortColumn >= 0 then Sort;
  end;
  { Mirror the sort state immediately, even in a batch mixing view and header setters. }
  if BatchActive then Exit;
  ApplyHeaderAutoSize;
  Invalidate;
end;

procedure TTyCustomListView.ApplyHeaderAutoSize;
var
  w: Integer;
begin
  if FAutoSizing or (FHeader = nil) then Exit;
  if not (hoAutoResize in FHeader.Options) then Exit;
  if (FHeader.AutoSizeIndex < 0) or (FHeader.AutoSizeIndex >= FHeader.Columns.Count) then Exit;
  FAutoSizing := True;
  try
    w := ClientWidth;
    if (FVScroll <> nil) and FVScroll.Visible then Dec(w, FVScroll.Width);
    { #372: a width that scales back inside w -- MulDiv(w, 96, PPI) can round up a pixel. }
    FHeader.Columns.ApplyAutoSize(TyFitLogicalWidth(w, Font.PixelsPerInch), FHeader.AutoSizeIndex);
    UpdateScrollBars;
  finally
    FAutoSizing := False;
  end;
end;

function TTyCustomListView.EditColumn: Integer;
begin
  Result := 0;
  if (FViewStyle = lvsReport) and (FHeader.MainColumn >= 0)
     and (FHeader.MainColumn < FHeader.Columns.Count) then
    Result := FHeader.MainColumn;
end;

{ ---------------------------------------------------------------------------
  Public API — selection
  --------------------------------------------------------------------------- }

function TTyCustomListView.SelCount: Integer;
var
  i: Integer;
begin
  SyncSelectionRows;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    Result := 0;
    for i := 0 to High(FSelected) do
      if FSelected[i] then Inc(Result);
  end
  else if (FItemIndex >= 0) and (FItemIndex < GetItemCount) then
    Result := 1
  else
    Result := 0;
end;

procedure TTyCustomListView.SelectAll;
var
  i: Integer;
  anyChanged: Boolean;
  before: TTyIntArray;
begin
  if not FMultiSelect then Exit;
  SyncSelectionRows;
  EnsureSelectedLen;
  { Decide whether anything WOULD change before asking OnChanging: a Select All over an
    already-full selection is not a change and must not raise a veto prompt. }
  anyChanged := False;
  for i := 0 to High(FSelected) do
    if not FSelected[i] then begin anyChanged := True; Break; end;
  if not anyChanged then Exit;
  { -1: a bulk change has no single subject (LCL's nil Item). }
  if not CanChange(-1, ctState) then Exit;
  before := SnapshotSelection;
  for i := 0 to High(FSelected) do
    FSelected[i] := True;
  if not BatchActive then Invalidate;
  DoChange(-1, ctState);
  FireSelectionDelta(before);
end;

procedure TTyCustomListView.ClearSelection;
var
  i: Integer;
  anyChanged: Boolean;
  before: TTyIntArray;
begin
  SyncSelectionRows;
  anyChanged := FItemIndex <> -1;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    for i := 0 to High(FSelected) do
      if FSelected[i] then begin anyChanged := True; Break; end;
  end;
  if not anyChanged then Exit;
  if not CanChange(-1, ctState) then Exit;
  before := SnapshotSelection;
  if FMultiSelect then
    for i := 0 to High(FSelected) do
      FSelected[i] := False;
  FItemIndex := -1;
  if not BatchActive then Invalidate;
  DoChange(-1, ctState);
  FireSelectionDelta(before);
end;

function TTyCustomListView.GetNextSelected(var AIndex: Integer): Boolean;
var
  i, cnt: Integer;
begin
  { AIndex is an ITEM index; pass -1 to get the first. #322: inside an update each row is
    brought up to date as the scan reaches it, as Selected[i] does, so a walk over the
    selection costs what it costs outside one. }
  cnt := GetItemCount;
  Result := False;
  if FMultiSelect then
  begin
    for i := AIndex + 1 to cnt - 1 do
      if i >= 0 then
      begin
        SyncSelectionRows(i, True);
        if (i < Length(FSelected)) and FSelected[i] then
        begin
          AIndex := i;
          Exit(True);
        end;
      end;
  end
  else
  begin
    if FItemIndex >= 0 then SyncSelectionRows(FItemIndex, True);
    if (FItemIndex >= 0) and (FItemIndex < cnt) and (AIndex < FItemIndex) then
    begin
      AIndex := FItemIndex;
      Exit(True);
    end;
  end;
end;

function TTyCustomListView.GetItemIndex: Integer;
begin
  if FItemIndex >= 0 then SyncSelectionRows(FItemIndex, True);
  Result := FItemIndex;
end;

procedure TTyCustomListView.SetItemIndex(AValue: Integer);
begin
  SyncSelectionRows(AValue);
  if (AValue < 0) or (AValue >= GetItemCount) then AValue := -1;
  if FItemIndex = AValue then Exit;
  SetSingleSelection(AValue);
end;

function TTyCustomListView.GetSelected(AIndex: Integer): Boolean;
begin
  SyncSelectionRows(AIndex, True);
  Result := IsSelectedItem(AIndex);
end;

procedure TTyCustomListView.SetSelected(AIndex: Integer; AValue: Boolean);
var
  before: TTyIntArray;
begin
  if (AIndex < 0) or (AIndex >= GetItemCount) then Exit;
  SyncSelectionRows(AIndex);
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    if FSelected[AIndex] = AValue then Exit;
    if not CanChange(AIndex, ctState) then Exit;
    before := SnapshotSelection;
    FSelected[AIndex] := AValue;
    if not BatchActive then Invalidate;
    DoChange(AIndex, ctState);
    FireSelectionDelta(before);
  end
  else if AValue then
    SetSingleSelection(AIndex)
  else if AIndex = FItemIndex then
    SetSingleSelection(-1);   { #141: unselecting the one selected row clears it, as in LCL }
end;

{ ---------------------------------------------------------------------------
  Checkboxes
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.SetCheckboxes(AValue: Boolean);
begin
  if FCheckboxes = AValue then Exit;
  FCheckboxes := AValue;
  { Report mode only shifts the main column's icon+text at PAINT time; cell geometry and the
    content extent are unchanged, so a repaint is all that is needed (no UpdateScrollBars). }
  if not BatchActive then Invalidate;
end;

function TTyCustomListView.GetChecked(AIndex: Integer): Boolean;
begin
  { The control does NOT own check state: read lisChecked through the single data path. }
  Result := lisChecked in GetItemState(AIndex);
end;

procedure TTyCustomListView.SetChecked(AIndex: Integer; AValue: Boolean);
begin
  { Public writer: AIndex is an ITEM index. Out-of-range is silently ignored (never raises). }
  if (AIndex < 0) or (AIndex >= GetItemCount) then Exit;
  if GetChecked(AIndex) = AValue then Exit;
  SetItemChecked(AIndex, AValue);   { collection: writes lisChecked; owner-data: no-op }
  if Assigned(FOnItemChecked) then FOnItemChecked(Self, AIndex);   { item index }
  { A check IS item state, so it is an OnChange(ctState) as well as the dedicated
    OnItemChecked. Without this an app that listens to OnChange to keep a summary line in
    sync sees selection moves but never a tick. Deliberately NOT routed through CanChange:
    the checkbox path has its own gate (a host that wants to refuse a tick simply does not
    write Checked), and a second veto for the same action is a trap, not a feature. }
  DoChange(AIndex, ctState);
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetItemChecked(AIndex: Integer; AValue: Boolean);
var
  st: TTyListItemStates;
begin
  if FOwnerData then Exit;   { the app owns the state; it mutates its store from OnItemChecked }
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  st := FItems[AIndex].States;
  if AValue then Include(st, lisChecked) else Exclude(st, lisChecked);
  FItems[AIndex].States := st;
end;

{ ---------------------------------------------------------------------------
  Public API — hit-testing / scrolling
  --------------------------------------------------------------------------- }

function TTyCustomListView.GetItemAt(X, Y: Integer): Integer;
var
  m: TTyListMetrics;
  pos, g, idx: Integer;
begin
  SyncArrays;
  m := CurrentMetrics;
  if UseGroupedLayout then
  begin
    { grouped hit -> (group, index-in-group); a header hit or a miss both yield -1 }
    if TyListGroupHitTest(FGroupMap, Point(X, Y), m, GroupHeaderHeightPx,
         FOffsetX, FOffsetY, g, idx) and (idx >= 0) then
      Result := DisplayToItem(TyListGroupDisplayPos(FGroupMap, g, idx))  { (g,idx)->display->item }
    else
      Result := -1;
    Exit;
  end;
  { display pos from the pure inverse, then map back to a stable item index }
  pos := TyListItemAt(Point(X, Y), GetItemCount, m, FOffsetX, FOffsetY);
  Result := DisplayToItem(pos);   { display pos -> item index (-1 stays -1) }
end;

function TTyCustomListView.GetHitPart(X, Y: Integer): TTyListHitPart;
var
  m: TTyListMetrics;
  pos, g, idx: Integer;
  cell, chk, stR, icoR, txR: TRect;
begin
  SyncArrays;
  m := CurrentMetrics;
  if (FViewStyle = lvsReport) and (m.HeaderH > 0) and (Y < m.HeaderH) then
  begin
    { Device X against -FOffsetX, the SAME origin RenderHeader paints the cells
      from. Converting down to logical first rounded the edge twice and could put
      the grip one device pixel off the border it belongs to. }
    if (hoColumnResize in FHeader.Options) and
       (FHeader.Columns.DetermineSplitterIndex(X, ColumnAxis) <> NoColumn) then
      Result := lhpDivider
    else
      Result := lhpHeader;
    Exit;
  end;

  if UseGroupedLayout then
  begin
    { A group band reuses lhpHeader (rule 5 forbids adding lhpGroupHeader to the layout
      unit's enum): a hit with index-in-group = -1 is the band. MouseDown re-runs the same
      TyListGroupHitTest to get the group index for the collapse toggle, so no new enum value
      is needed to distinguish it. }
    if TyListGroupHitTest(FGroupMap, Point(X, Y), m, GroupHeaderHeightPx,
         FOffsetX, FOffsetY, g, idx) then
    begin
      if idx < 0 then
        Exit(lhpHeader);        { group header band }
      cell := TyListGroupItemRect(FGroupMap, g, idx, m, GroupHeaderHeightPx, FOffsetX, FOffsetY);
      if FCheckboxes then
      begin
        chk  := CheckRectForCell(cell);
        if (chk.Right > chk.Left) and PtInRect(chk, Point(X, Y)) then
          Exit(lhpCheck);
      end;
      if FStateImages <> nil then
      begin
        ItemPartRects(DisplayToItem(TyListGroupDisplayPos(FGroupMap, g, idx)), cell, stR, icoR, txR);
        if PtInRect(stR, Point(X, Y)) then Exit(lhpStateIcon);   { #413 }
      end;
      Exit(lhpLabel);
    end;
    Exit(lhpNowhere);
  end;

  pos := TyListItemAt(Point(X, Y), GetItemCount, m, FOffsetX, FOffsetY);   { -> display pos }
  if pos < 0 then
    Exit(lhpNowhere);
  cell := TyListItemRect(pos, GetItemCount, m, FOffsetX, FOffsetY);
  if FCheckboxes then
  begin
    { Same geometry the painter uses (CheckRectForCell -> TyListCheckRect): a hit inside the
      box is lhpCheck, so a click there toggles the check instead of selecting the row. }
    chk  := CheckRectForCell(cell);
    if (chk.Right > chk.Left) and PtInRect(chk, Point(X, Y)) then
      Exit(lhpCheck);
  end;
  if FStateImages <> nil then
  begin
    { #413: the state image, from the rects the paint drew it in }
    ItemPartRects(DisplayToItem(pos), cell, stR, icoR, txR);
    if PtInRect(stR, Point(X, Y)) then Exit(lhpStateIcon);
  end;
  Result := lhpLabel;
end;

procedure TTyCustomListView.ScrollIntoView(AIndex: Integer);
var
  m: TTyListMetrics;
  pos, regionH, gv, iv: Integer;
  rect0: TRect;
  vertCap, horzCap: Boolean;
begin
  SyncArrays;
  if (AIndex < 0) or (AIndex >= GetItemCount) then Exit;
  m := CurrentMetrics;
  pos := ItemToDisplay(AIndex);        { item index -> display pos }
  if pos < 0 then Exit;                { in a collapsed group (FRank = -1): silent no-op }
  { Cell at zero scroll = its content-space rect (plus HeaderH). }
  if UseGroupedLayout then
  begin
    if not TyListGroupOfDisplayPos(FGroupMap, pos, gv, iv) then Exit;   { display -> (g,idx) }
    rect0 := TyListGroupItemRect(FGroupMap, gv, iv, m, GroupHeaderHeightPx, 0, 0);
  end
  else
    rect0 := TyListItemRect(pos, GetItemCount, m, 0, 0);
  regionH := m.ViewportH - m.HeaderH;
  if regionH < 0 then regionH := 0;

  vertCap := FViewStyle in [lvsReport, lvsIcon, lvsSmallIcon, lvsTile];
  { #155/#165: a report row spans every column, so bringing it into view sideways jumped the
    view to the row's far end (or back to its start) on every arrow key. Only the list
    mode's column-major cells scroll into view sideways. }
  horzCap := FViewStyle = lvsList;

  if vertCap then
  begin
    if rect0.Top - FOffsetY < m.HeaderH then
      FOffsetY := rect0.Top - m.HeaderH
    else if rect0.Bottom - FOffsetY > m.ViewportH then
      FOffsetY := rect0.Bottom - m.ViewportH;
    if FOffsetY < 0 then FOffsetY := 0;
  end;
  if horzCap then
  begin
    if rect0.Left - FOffsetX < 0 then
      FOffsetX := rect0.Left
    else if rect0.Right - FOffsetX > m.ViewportW then
      FOffsetX := rect0.Right - m.ViewportW;
    if FOffsetX < 0 then FOffsetX := 0;
  end;

  UpdateScrollBars;
  Invalidate;
end;

function TTyCustomListView.ItemCellRect(AIndex: Integer): TRect;
var
  m: TTyListMetrics;
  pos, g, i: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  SyncArrays;
  pos := ItemToDisplay(AIndex);       { item index -> display pos; -1 when not shown }
  if pos < 0 then Exit;
  m := CurrentMetrics;
  if UseGroupedLayout then
  begin
    if TyListGroupOfDisplayPos(FGroupMap, pos, g, i) then
      Result := TyListGroupItemRect(FGroupMap, g, i, m, GroupHeaderHeightPx, FOffsetX, FOffsetY);
  end
  else
    Result := TyListItemRect(pos, GetItemCount, m, FOffsetX, FOffsetY);
end;

function TTyCustomListView.GetHitTestInfoAt(X, Y: Integer): THitTests;
var
  item: Integer;
  cell, chk, stR, icoR, txR: TRect;
  pt: TPoint;
begin
  Result := [];
  if Y < 0 then Include(Result, htAbove)
  else if Y >= ClientHeight then Include(Result, htBelow);
  if X < 0 then Include(Result, htToLeft)
  else if X >= ClientWidth then Include(Result, htToRight);
  if Result <> [] then Exit;
  item := GetItemAt(X, Y);
  if item < 0 then Exit([htNowhere]);
  Result := [htOnItem];
  pt := Point(X, Y);
  cell := ItemCellRect(item);
  { The same rects the paint drew the item's parts in. The check box is VCL's state image
    (it is one there), so a ported `htOnStateIcon in ...` finds it either way. }
  if FCheckboxes then
  begin
    chk := CheckRectForCell(cell);
    if (chk.Right > chk.Left) and PtInRect(chk, pt) then Exit(Result + [htOnStateIcon]);
  end;
  ItemPartRects(item, cell, stR, icoR, txR);
  if PtInRect(stR, pt) then Include(Result, htOnStateIcon)
  else if PtInRect(icoR, pt) then Include(Result, htOnIcon)
  else if PtInRect(txR, pt) then Include(Result, htOnLabel);
end;

function TTyCustomListView.FindCaption(AStartIndex: Integer; const AValue: string;
  APartial, AInclusive, AWrap: Boolean): Integer;
var
  cnt, first, k, i: Integer;
  s: string;
  hit: Boolean;
begin
  Result := -1;
  cnt := GetItemCount;
  if cnt <= 0 then Exit;
  first := AStartIndex;
  if not AInclusive then Inc(first);
  if first < 0 then first := 0;
  for k := 0 to cnt - 1 do
  begin
    if (first + k >= cnt) and not AWrap then Exit;
    i := (first + k) mod cnt;
    { Without AInclusive the start item is not a candidate, wrapped round to or not -- the
      list's own find (LVM_FINDITEM) excludes it the same way. }
    if (not AInclusive) and (i = AStartIndex) then Continue;
    s := GetItemText(i, 0);
    if APartial then
      hit := UTF8CompareText(UTF8Copy(s, 1, UTF8Length(AValue)), AValue) = 0
    else
      hit := UTF8CompareText(s, AValue) = 0;
    if hit then Exit(i);
  end;
end;

function TTyCustomListView.FindData(AStartIndex: Integer; AValue: Pointer;
  AInclusive, AWrap: Boolean): Integer;
var
  cnt, first, k, i: Integer;
begin
  Result := -1;
  if FOwnerData then Exit;   { the application's store holds the data, not the items }
  cnt := FItems.Count;
  if cnt <= 0 then Exit;
  first := AStartIndex;
  if not AInclusive then Inc(first);
  if first < 0 then first := 0;
  for k := 0 to cnt - 1 do
  begin
    if (first + k >= cnt) and not AWrap then Exit;
    i := (first + k) mod cnt;
    if (not AInclusive) and (i = AStartIndex) then Continue;
    if FItems[i].Data = AValue then Exit(i);
  end;
end;

procedure TTyCustomListView.Scroll(DX, DY: Integer);
begin
  if (DX = 0) and (DY = 0) then Exit;
  EndEdit(True);   { rule 4: the edited cell moves }
  SyncArrays;
  Inc(FOffsetX, DX);
  Inc(FOffsetY, DY);
  if FOffsetX < 0 then FOffsetX := 0;
  if FOffsetY < 0 then FOffsetY := 0;
  UpdateScrollBars;   { clamps both to the content and moves the bars }
  Invalidate;
end;

function TTyCustomListView.GetTopItem: Integer;
var
  m: TTyListMetrics;
  cnt, first, last, pos, gFirst, gLast, g, iFirst, iLast, i: Integer;
  cell: TRect;

  function Shows(const R: TRect): Boolean;
  begin
    Result := (R.Bottom > m.HeaderH) and (R.Top < m.ViewportH)
      and (R.Right > 0) and (R.Left < m.ViewportW);
  end;

begin
  Result := -1;
  SyncArrays;
  cnt := GetItemCount;
  if cnt = 0 then Exit;
  m := CurrentMetrics;
  if UseGroupedLayout then
  begin
    if TyListGroupVisibleRange(FGroupMap, m, FOffsetY, gFirst, gLast) then
      for g := gFirst to gLast do
        if GroupVisibleItemRange(g, m, iFirst, iLast) then
          for i := iFirst to iLast do
          begin
            cell := TyListGroupItemRect(FGroupMap, g, i, m, GroupHeaderHeightPx, FOffsetX, FOffsetY);
            if Shows(cell) then Exit(DisplayToItem(FGroupMap.FirstVisible[g] + i));
          end;
    Exit;
  end;
  { The window's candidates, each verified against the cell the paint draws -- the first
    row of a flow view may be scrolled into its gap, which shows no cell. }
  if TyListVisibleRange(cnt, m, FOffsetX, FOffsetY, first, last) then
    for pos := first to last do
      if Shows(TyListItemRect(pos, cnt, m, FOffsetX, FOffsetY)) then
        Exit(DisplayToItem(pos));
end;

function TTyCustomListView.GetVisibleRowCount: Integer;
var
  m: TTyListMetrics;
  regionH, pitch: Integer;
begin
  m := CurrentMetrics;
  regionH := m.ViewportH - m.HeaderH;
  Result := 0;
  if regionH <= 0 then Exit;
  case FViewStyle of
    lvsReport:
      if m.RowH > 0 then Result := regionH div m.RowH;
    lvsList:
      begin
        { column-major: whole columns across, Tracks cells down each }
        pitch := m.CellW + m.HGap;
        if pitch > 0 then Result := TyListTracks(m) * ((m.ViewportW + m.HGap) div pitch);
      end;
  else
    begin
      pitch := m.CellH + m.VGap;
      if pitch > 0 then Result := TyListTracks(m) * ((regionH + m.VGap) div pitch);
    end;
  end;
  if Result < 0 then Result := 0;
end;

function TTyCustomListView.GetViewOrigin: TPoint;
begin
  Result := Point(FOffsetX, FOffsetY);
end;

{ ---------------------------------------------------------------------------
  #414 per-item hints
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.DoInfoTip(AIndex: Integer; var AInfoTip: string);
begin
  if Assigned(FOnInfoTip) then FOnInfoTip(Self, AIndex, AInfoTip);
end;

function TTyCustomListView.ItemHintText(AIndex: Integer): string;
begin
  Result := '';
  if (not FOwnerData) and (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].Hint;
  DoInfoTip(AIndex, Result);
end;

function TTyCustomListView.HasItemHints: Boolean;
var
  i: Integer;
begin
  { OnInfoTip can give any item a hint; without it only an item's own Hint can, and the
    OwnerData store has none. }
  Result := Assigned(FOnInfoTip);
  if Result or FOwnerData then Exit;
  for i := 0 to FItems.Count - 1 do
    if FItems[i].Hint <> '' then Exit(True);
end;

function TTyCustomListView.ItemFreeRectAt(const APt: TPoint): TRect;
var
  m: TTyListMetrics;
  cnt, first, last, pos, gFirst, gLast, g, iFirst, iLast, i: Integer;

  { Cut away R along the axis on which it lies clear of the point -- TabFreeRectAt's rule.
    R as the paint shows it: inside the item area, so a row scrolled up under the header
    does not reach into the header band, where it is not an item. }
  procedure CutBy(ACell: TRect);
  var
    R: TRect;
  begin
    if not IntersectRect(R, ACell, Rect(0, m.HeaderH, m.ViewportW, m.ViewportH)) then Exit;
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
  { The largest rect around APt that no item cell on screen reaches into: leaving it is
    reaching an item (or the control's edge), which is when the hint has to be asked for
    again. Only the cells the paint draws can be reached, so only those are cut. }
  Result := Rect(0, 0, Width, Height);
  SyncArrays;
  m := CurrentMetrics;
  cnt := GetItemCount;
  if UseGroupedLayout then
  begin
    if TyListGroupVisibleRange(FGroupMap, m, FOffsetY, gFirst, gLast) then
      for g := gFirst to gLast do
        if GroupVisibleItemRange(g, m, iFirst, iLast) then
          for i := iFirst to iLast do
            CutBy(TyListGroupItemRect(FGroupMap, g, i, m, GroupHeaderHeightPx, FOffsetX, FOffsetY));
  end
  else if TyListVisibleRange(cnt, m, FOffsetX, FOffsetY, first, last) then
    for pos := first to last do
      CutBy(TyListItemRect(pos, cnt, m, FOffsetX, FOffsetY));
end;

{ LCL asks the control under the pointer what to show (with ShowHint on, its own or its
  parent's) and asks again when the pointer leaves CursorRect. A list none of whose items
  has a hint leaves both alone, so the list's own hint stays put while the pointer moves,
  as over any control. Otherwise, over an item: the item's hint when it has one -- else the
  list's own stays -- and the item's cell, so the next item asks again; off the items: the
  list's own hint and the item-free rect around the pointer (ItemFreeRectAt). OnShowHint
  still gets the last word (inherited). Same shape as TTyCustomTabStrip.CMHintShow. }
procedure TTyCustomListView.CMHintShow(var Message: TLMessage);
var
  Info: PHintInfo;
  item: Integer;
  tip: string;
  cell, area: TRect;
  m: TTyListMetrics;
begin
  Info := PHintInfo(Message.LParam);
  FHintItem := -1;
  if (Info <> nil) and HasItemHints then
  begin
    item := GetItemAt(Info^.CursorPos.X, Info^.CursorPos.Y);
    FHintItem := item;
    if item >= 0 then
    begin
      tip := ItemHintText(item);
      if tip <> '' then Info^.HintStr := tip;
      cell := ItemCellRect(item);
      m := CurrentMetrics;
      area := Rect(0, m.HeaderH, m.ViewportW, m.ViewportH);
      if IntersectRect(cell, cell, area) then
        Info^.CursorRect := cell
      else
        Info^.CursorRect := ItemFreeRectAt(Info^.CursorPos);
    end
    else
      Info^.CursorRect := ItemFreeRectAt(Info^.CursorPos);
  end;
  inherited;
end;

{ ---------------------------------------------------------------------------
  Inline rename
  --------------------------------------------------------------------------- }

function TTyCustomListView.Editing: Boolean;
begin
  Result := (FEditor <> nil) and (FEditItem >= 0) and FEditor.Visible;
end;

{ The editor's bounds for an ITEM index = the item's label rect, derived from the same
  TyListItemRect the painter uses (report: the main column's text rect after the checkbox +
  icon shifts; flow: the cell's label rect). No geometry is invented here. }
function TTyCustomListView.EditorBoundsFor(AIndex: Integer): TRect;
var
  m: TTyListMetrics;
  pos, gPos, iPos: Integer;
  cell, stR, icoR: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  m := CurrentMetrics;
  pos := ItemToDisplay(AIndex);   { item index -> display pos }
  if pos < 0 then Exit;
  if UseGroupedLayout then
  begin
    if not TyListGroupOfDisplayPos(FGroupMap, pos, gPos, iPos) then Exit;  { display -> (g,idx) }
    cell := TyListGroupItemRect(FGroupMap, gPos, iPos, m, GroupHeaderHeightPx, FOffsetX, FOffsetY);
  end
  else
    cell := TyListItemRect(pos, GetItemCount, m, FOffsetX, FOffsetY);

  { The label rect the paint draws the caption in -- one geometry source (#413), which also
    knows about the indent and the state image the editor must not cover. }
  ItemPartRects(AIndex, cell, stR, icoR, Result);
end;

procedure TTyCustomListView.BeginEdit(AIndex: Integer);
var
  allow: Boolean;
begin
  { Rule 2: the base constructor runs Resize before this subclass creates FEditor, so every
    editor-touching path guards against a nil editor. }
  if FEditor = nil then Exit;
  if FReadOnly then Exit;                          { opt-in, like toEditable }
  if (AIndex < 0) or (AIndex >= GetItemCount) then Exit;
  SyncSelectionRows;
  allow := True;
  if Assigned(FOnEditing) then FOnEditing(Self, AIndex, allow);   { item index; may veto }
  if not allow then Exit;
  if FEditItem = AIndex then Exit;
  if FEditItem >= 0 then EndEdit(True);            { commit a prior edit before starting a new one }

  FEditItem := AIndex;                             { rule 6/9: store the ITEM index }
  FEditor.Controller := Self.Controller;           { rule 3: themed like the list }
  FEditor.Text := GetItemText(AIndex, EditColumn); { the column the editor sits over (#125) }
  FEditor.BoundsRect := EditorBoundsFor(AIndex);
  FEditor.Visible := True;
  try
    if CanFocus and FEditor.CanFocus then FEditor.SetFocus;
  except
    { headless / test environments may reject focus }
  end;
  if FEditor.CanFocus then FEditor.SelectAll;
  Invalidate;
end;

procedure TTyCustomListView.EndEdit(ACommit: Boolean; ARestoreFocus: Boolean);
var
  item: Integer;
  txt: string;
begin
  if FEditor = nil then Exit;          { rule 2 }
  if FEditItem < 0 then Exit;
  if FEndingEdit then Exit;            { re-entry guard: Visible:=False / SetFocus refire OnExit }
  if ACommit then
  begin
    SyncSelectionRows;
    if FEditItem < 0 then Exit;       { its row was deleted during the batch }
  end;
  FEndingEdit := True;
  try
    item := FEditItem;                 { rule 6/9: an ITEM index — stable across any re-sort }
    txt  := FEditor.Text;
    FEditItem := -1;
    FEditor.Visible := False;
    if ACommit then
    begin
      { Rule 6: re-confirm the row still exists after any async / modal boundary before
        committing into it. }
      if (item >= 0) and (item < GetItemCount) then
        CommitEdit(item, txt)
      else if not BatchActive then
        Invalidate;
    end
    else if not BatchActive then
      Invalidate;
    { Rule 7: a keyboard commit/cancel returns focus to the list; a focus-loss commit does
      NOT (focus is already elsewhere), so the caller passes ARestoreFocus accordingly. }
    if ARestoreFocus then
      try
        if CanFocus then SetFocus;
      except
      end;
  finally
    FEndingEdit := False;
  end;
end;

procedure TTyCustomListView.CommitEdit(AIndex: Integer; const AText: string);
var
  s: string;
  col: Integer;
begin
  if (AIndex < 0) or (AIndex >= GetItemCount) then Exit;
  s := AText;
  if Assigned(FOnEdited) then FOnEdited(Self, AIndex, s);   { item index; app may rewrite text }
  if s = '' then Exit;                 { '' after the handler means "abandon" (per contract) }
  { Collection mode writes the caption; OwnerData does nothing — the app updated its own store
    inside OnEdited. Same single-writer discipline as SetItemChecked. }
  if not FOwnerData then
  begin
    if (AIndex >= 0) and (AIndex < FItems.Count) then
    begin
      col := EditColumn;   // the column the editor was over (#125)
      if col = 0 then
        FItems[AIndex].Caption := s
      else
      begin
        while FItems[AIndex].SubItems.Count < col do FItems[AIndex].SubItems.Add('');
        FItems[AIndex].SubItems[col - 1] := s;
      end;
    end;
  end;
  { The one place this control produces a TEXT change, and the reason OnChange carries a
    reason at all: a host filtering on ctText hears renames without also hearing every
    selection move. A descendant that overrides CommitEdit WITHOUT calling inherited (the
    shell view renames on disk instead) owns this notification itself. }
  DoChange(AIndex, ctText);
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_RETURN: begin EndEdit(True,  True); Key := 0; end;   { commit + return focus (rule 7) }
    VK_ESCAPE: begin EndEdit(False, True); Key := 0; end;   { cancel + return focus (rule 7) }
  end;
end;

procedure TTyCustomListView.EditorExit(Sender: TObject);
begin
  { Rule 1: during form teardown the Items may already be freed — never commit into them. }
  if csDestroying in ComponentState then Exit;
  if FEditor = nil then Exit;   { rule 2 }
  { Rule 7: focus-loss commits but does NOT restore focus (it has already moved away). }
  if (FEditItem >= 0) and not FEndingEdit then EndEdit(True, False);
end;

{ ---------------------------------------------------------------------------
  Property setters
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.SetOwnerData(AValue: Boolean);
begin
  if FOwnerData = AValue then Exit;
  FOwnerData := AValue;
  ItemsChanged;
end;

procedure TTyCustomListView.SetItemCount(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FItemCount = AValue then Exit;
  FItemCount := AValue;
  if FOwnerData then
    ItemsChanged;
end;

{ Effective report row height in logical px: an explicit RowHeight wins; otherwise follow
  the theme's --row-height token, which the density pack raises for modern density. Resolved
  live (not cached) so toggling Controller.Density re-heights the rows on the next layout. }
function TTyCustomListView.GetRowHeight: Integer;
begin
  if FRowHeightExplicit then
    Result := FRowHeight
  else
    Result := StyleMetric('--row-height', TyLvRowHeight);
end;

procedure TTyCustomListView.SetRowHeight(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  FRowHeightExplicit := True;   { even if the value equals the fallback, the host meant to pin it }
  if FRowHeight = AValue then Exit;
  FRowHeight := AValue;
  if BatchActive then Exit;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomListView.SetViewStyle(AValue: TTyListViewStyle);
begin
  if FViewStyle = AValue then Exit;
  EndEdit(True);   { rule 4: the cell geometry changes wholesale — commit + close first }
  FViewStyle := AValue;
  { A view switch changes the scrolling axis: reset offsets so nothing is stranded. }
  FOffsetX := 0;
  FOffsetY := 0;
  if BatchActive then Exit;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomListView.SetShowColumnHeaders(AValue: Boolean);
begin
  if FShowColumnHeaders = AValue then Exit;
  FShowColumnHeaders := AValue;
  if BatchActive then Exit;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomListView.SetGridLines(AValue: Boolean);
begin
  if FGridLines = AValue then Exit;
  FGridLines := AValue;
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetRowSelect(AValue: Boolean);
begin
  if FRowSelect = AValue then Exit;
  FRowSelect := AValue;
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetHotTrack(AValue: Boolean);
begin
  if FHotTrack = AValue then Exit;
  FHotTrack := AValue;
  if not FHotTrack then FHot := -1;
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetMultiSelect(AValue: Boolean);
var
  i: Integer;
  before: TTyIntArray;
begin
  if FMultiSelect = AValue then Exit;
  SyncSelectionRows;
  EnsureSelectedLen;
  { Snapshot under the OLD mode: SnapshotSelection reads the bits in multi mode and the
    focused item in single mode, so collapsing to single is exactly where the difference
    (every row but the survivor drops out) has to be captured. No CanChange here — this is
    a property write, not an item change; a host that wants to refuse it just does not
    write the property. }
  before := SnapshotSelection;

  if not AValue then
  begin
    { Collapsing to single. The survivor is the focused item. A programmatic
      `Selected[i] := True` sets a bit without moving the focus, so a multi-selection can
      exist with no focused item at all -- in that case adopt the first selected item
      rather than silently discarding the whole selection. }
    if (FItemIndex < 0) or (FItemIndex >= GetItemCount) then
    begin
      FItemIndex := -1;
      for i := 0 to High(FSelected) do
        if FSelected[i] then
        begin
          FItemIndex := i;
          Break;
        end;
    end;
    FAnchor := FItemIndex;
  end;

  FMultiSelect := AValue;
  { Clean slate so stale multi bits never resurface. In single mode the selection IS
    FItemIndex (see IsSelectedItem/SelCount), so there is no bit to set. }
  ClearAllBits;
  if FMultiSelect and (FItemIndex >= 0) and (FItemIndex < Length(FSelected)) then
    FSelected[FItemIndex] := True;
  if not BatchActive then Invalidate;
  DoChange(-1, ctState);
  FireSelectionDelta(before);
end;

procedure TTyCustomListView.SetItems(AValue: TTyListItems);
begin
  FItems.Assign(AValue);
  ItemsChanged;
end;

procedure TTyCustomListView.SetHeader(AValue: TTyHeader);
begin
  FHeader.Assign(AValue);
  if BatchActive then Exit;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomListView.SetSortColumn(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FSortColumn = AValue then Exit;
  FSortColumn := AValue;
  FHeader.SortColumn := AValue;   // #125: the header shows what the list does
  Sort;
end;

procedure TTyCustomListView.SetSortDirection(AValue: TTySortDirection);
begin
  if FSortDirection = AValue then Exit;
  FSortDirection := AValue;
  FHeader.SortDirection := AValue;   // #125
  if BatchActive then Exit;
  if FSortColumn >= 0 then Sort else Invalidate;
end;

procedure TTyCustomListView.SetSortKind(AValue: TTyListSortKind);
begin
  if FSortKind = AValue then Exit;
  FSortKind := AValue;
  if FSortColumn >= 0 then Sort;
end;

procedure TTyCustomListView.SetAutoSort(AValue: Boolean);
begin
  if FAutoSort = AValue then Exit;
  FAutoSort := AValue;
end;

procedure TTyCustomListView.ResolveItemIcons;
var i: Integer;
begin
  { A list arriving is when each streamed item's pending ImageIndex can finally become a durable
    name against it. Only the built-in collection carries items to resolve. }
  if FItems = nil then Exit;
  for i := 0 to FItems.Count - 1 do
    FItems[i].ResolveImageIndex;
end;

procedure TTyCustomListView.SetLargeImages(AValue: TCustomImageList);
begin
  if FLargeImages = AValue then Exit;
  if FLargeImages <> nil then FLargeImages.RemoveFreeNotification(Self);
  FLargeImages := AValue;
  if FLargeImages <> nil then FLargeImages.FreeNotification(Self);
  ResolveItemIcons;
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetSmallImages(AValue: TCustomImageList);
begin
  if FSmallImages = AValue then Exit;
  if FSmallImages <> nil then FSmallImages.RemoveFreeNotification(Self);
  FSmallImages := AValue;
  if FSmallImages <> nil then FSmallImages.FreeNotification(Self);
  ResolveItemIcons;
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetGroupView(AValue: Boolean);
begin
  if FGroupView = AValue then Exit;
  EndEdit(True);   { rule 4: the whole layout changes — commit + close the editor first }
  FGroupView := AValue;
  { The content extent changes wholesale; reset scroll so nothing is stranded off-content. }
  FOffsetX := 0;
  FOffsetY := 0;
  if BatchActive then Exit;
  RebuildOrder;    { flat <-> grouped: FOrder/FRank lengths + FGroupMap all re-derive }
  ClampIndex(FItemIndex);
  ClampIndex(FAnchor);
  ClampIndex(FHot);
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomListView.SetGroups(AValue: TTyListGroups);
begin
  FGroups.Assign(AValue);   { fires GroupsChanged via the collection's OnChange }
end;

procedure TTyCustomListView.SetOwnerDraw(AValue: Boolean);
begin
  if FOwnerDraw = AValue then Exit;
  FOwnerDraw := AValue;
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetStateImages(AValue: TCustomImageList);
begin
  if FStateImages = AValue then Exit;
  if FStateImages <> nil then FStateImages.RemoveFreeNotification(Self);
  FStateImages := AValue;
  if FStateImages <> nil then FStateImages.FreeNotification(Self);
  { The slot moves every caption along: an open editor follows its row. }
  if (FEditor <> nil) and (FEditItem >= 0) then FEditor.BoundsRect := EditorBoundsFor(FEditItem);
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetHideSelection(AValue: Boolean);
begin
  if FHideSelection = AValue then Exit;
  FHideSelection := AValue;
  if not BatchActive then Invalidate;
end;

procedure TTyCustomListView.SetTileSubLineCount(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FTileSubLineCount = AValue then Exit;
  EndEdit(True);   { rule 4: a tile's height changes }
  FTileSubLineCount := AValue;
  if BatchActive then Exit;
  if UseGroupedLayout then RefreshGroupMap;
  UpdateScrollBars;
  Invalidate;
end;

procedure TTyCustomListView.SetGroupHeaderImages(AValue: TCustomImageList);
begin
  if FGroupHeaderImages = AValue then Exit;
  if FGroupHeaderImages <> nil then FGroupHeaderImages.RemoveFreeNotification(Self);
  FGroupHeaderImages := AValue;
  if FGroupHeaderImages <> nil then FGroupHeaderImages.FreeNotification(Self);
  if not BatchActive then Invalidate;
end;

{ A group's caption/collapsed edit, or an add/remove, re-derives the order (item->group
  membership and the concat of expanded buckets both depend on it). }
procedure TTyCustomListView.GroupsChanged(Sender: TObject);
begin
  if (csLoading in ComponentState) or BatchActive then Exit;
  if not UseGroupedLayout then
  begin
    { Groups edited while not actually grouping: nothing to reorder, just reflect a caption
      change should grouping later turn on. }
    Invalidate;
    Exit;
  end;
  RebuildOrder;
  ClampIndex(FItemIndex);
  ClampIndex(FAnchor);
  ClampIndex(FHot);
  UpdateScrollBars;
  Invalidate;
end;

{ Header-click collapse toggle. Setting Collapsed fires GroupsChanged, which rebuilds the
  order + map and repaints; then OnGroupCollapsed reports the GROUP index. A focused item that
  falls into the now-collapsed group keeps FItemIndex (ItemToDisplay becomes -1, so it is
  simply not visible) — the contract accepts this; focus is not moved. }
procedure TTyCustomListView.ToggleGroupCollapsed(AGroup: Integer);
begin
  if (AGroup < 0) or (AGroup >= FGroups.Count) then Exit;
  FGroups[AGroup].Collapsed := not FGroups[AGroup].Collapsed;
  if Assigned(FOnGroupCollapsed) then FOnGroupCollapsed(Self, AGroup);   { group index }
end;

{ ---------------------------------------------------------------------------
  Rendering
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.DrawImage(P: TTyPainter; AList: TCustomImageList;
  AImageIndex, AX, AY, ASizePx: Integer; AGhosted: Boolean; AInk: TTyColor);
begin
  if (AList = nil) or (AImageIndex < 0) or (AImageIndex >= TyImageCount(AList)) or (ASizePx <= 0) then Exit;
  { Both branches in-layer. Our list is the hot path (HotTrack repaints on every mouse move),
    borrowed from the collection cache with no per-icon allocation; a foreign list is
    materialised. }
  if AGhosted then AInk := TyGhostInk(AInk);
  TyBlitImageScaled(P, AList, AImageIndex, AX, AY, ASizePx, AGhosted, AInk);
end;

function TTyCustomListView.CheckRectForCell(const ACell: TRect): TRect;
var
  sub: TRect;
  mainIdx: Integer;
  mainCol: TTyColumn;
  span: TTyColumnSpan;
begin
  Result := Rect(0, 0, 0, 0);
  if not FCheckboxes then Exit;
  if FViewStyle = lvsReport then
  begin
    { Report: the box lives in the MAIN COLUMN's sub-rect. The layout unit knows nothing
      about columns, so the sub-rect is resolved here -- but through Span and the shared
      axis, NOT by re-deriving `ACell.Left + ScaleI(mainCol.Left)` as it used to. That
      hand-rolled pair happened to equal the span reading left-to-right, so nothing ever
      caught it; mirrored it is a different number, and the box would have been drawn and
      clicked in the column the main one used to occupy. }
    mainIdx := FHeader.MainColumn;
    if (mainIdx < 0) or (mainIdx >= FHeader.Columns.Count) then Exit;
    mainCol := FHeader.Columns.Items[mainIdx] as TTyColumn;
    if not (coVisible in mainCol.Options) then Exit;
    span := mainCol.Span(ColumnAxis);
    sub  := Rect(span.Left, ACell.Top, span.Right, ACell.Bottom);
  end
  else
    sub := ACell;   { flow: the whole cell }
  Result := TyListCheckRect(sub, FViewStyle,
    ScaleI(StyleMetric('--listview-check-size', TyLvCheckPx)),
    ScaleI(StyleMetric('--listview-cell-padding', TyLvPad)),
    RtlLayout);
end;

function TTyCustomListView.StateIconPx: Integer;
begin
  Result := ScaleI(StyleMetric('--listview-state-icon-size',
    StyleMetric('--listview-small-icon-size', TyLvSmallIcon)));
end;

function TTyCustomListView.IndentPx(AIndex: Integer): Integer;
var
  n: Integer;
begin
  { #414. VCL's unit: one small image's width per step -- the report view's icon edge. }
  Result := 0;
  if FViewStyle <> lvsReport then Exit;
  n := GetItemIndent(AIndex);
  if n > 0 then
    Result := n * ScaleI(StyleMetric('--listview-small-icon-size', TyLvSmallIcon));
end;

function TTyCustomListView.FlowStateShift: Integer;
begin
  { #413. lvsIcon puts the state image beside the big icon, in the cell's free margin; the
    others move the icon and its label along to make room for it, as for the check box. }
  Result := 0;
  if (FStateImages = nil) or (FViewStyle in [lvsIcon, lvsReport]) then Exit;
  Result := StateIconPx + ScaleI(StyleMetric('--listview-cell-padding', TyLvPad));
end;

procedure TTyCustomListView.ItemPartRects(AIndex: Integer; const ACell: TRect;
  out AState, AIcon, AText: TRect);
var
  mainIdx, margin, lead, trail, sign, cbShift, imgPx, stPx, gap, x, ii, pad, ix, iy, sx: Integer;
  mainCol: TTyColumn;
  span: TTyColumnSpan;
  chk: TRect;
  imgList: TCustomImageList;

  { An edge-long square at reading offset AOff from lead, centred on the row. }
  function Slot(AOff, AEdge: Integer): TRect;
  var l: Integer;
  begin
    l := lead + sign * AOff;
    if RtlLayout then Dec(l, AEdge);
    Result.Left := l;
    Result.Top := ACell.Top + (ACell.Bottom - ACell.Top - AEdge) div 2;
    Result.Right := l + AEdge;
    Result.Bottom := Result.Top + AEdge;
  end;

begin
  AState := Rect(0, 0, 0, 0);
  AIcon := AState;
  AText := AState;
  stPx := StateIconPx;
  if FViewStyle = lvsReport then
  begin
    mainIdx := FHeader.MainColumn;
    if (mainIdx < 0) or (mainIdx >= FHeader.Columns.Count) then Exit;
    mainCol := FHeader.Columns.Items[mainIdx] as TTyColumn;
    if not (coVisible in mainCol.Options) then Exit;
    span := mainCol.Span(ColumnAxis);
    margin := ScaleI(StyleMetric('--listview-text-margin', TyLvTextMargin));
    { The chrome (box, indent, state image, icon) sits at the cell's READING START and the
      text steps aside from it; lead / trail name the two ends so it is written once. }
    if RtlLayout then begin lead := span.Right; trail := span.Left; sign := -1; end
    else begin lead := span.Left; trail := span.Right; sign := 1; end;
    cbShift := 0;
    if FCheckboxes then
    begin
      chk := CheckRectForCell(ACell);
      if chk.Right > chk.Left then
        cbShift := ScaleI(StyleMetric('--listview-check-size', TyLvCheckPx))
          + ScaleI(StyleMetric('--listview-cell-padding', TyLvPad));
    end;
    imgPx := ScaleI(StyleMetric('--listview-small-icon-size', TyLvSmallIcon));
    gap := ScaleI(StyleMetric('--listview-icon-gap', TyLvIconGap));
    x := cbShift + margin + IndentPx(AIndex);
    if FStateImages <> nil then
    begin
      { The slot is every item's while the list has state images, so the icons and the
        captions stay in one line whether an item shows a state or not. }
      AState := Slot(x, stPx);
      Inc(x, stPx + gap);
    end;
    ii := GetItemImageIndex(AIndex, mainIdx);
    if (FSmallImages <> nil) and (ii >= 0) then
    begin
      { the icon at the margin, as the header puts its column icon (#98) }
      AIcon := Slot(x, imgPx);
      Inc(x, imgPx + gap);
    end;
    if RtlLayout then
      AText := Rect(trail + margin, ACell.Top, lead + sign * x, ACell.Bottom)
    else
      AText := Rect(lead + sign * x, ACell.Top, trail - margin, ACell.Bottom);
    Exit;
  end;

  pad := ScaleI(StyleMetric('--listview-cell-padding', TyLvPad));
  if FViewStyle in [lvsIcon, lvsTile] then
  begin
    imgList := FLargeImages;
    imgPx := ScaleI(StyleMetric('--listview-large-icon-size', TyLvLargeIcon));
  end
  else
  begin
    imgList := FSmallImages;
    imgPx := ScaleI(StyleMetric('--listview-small-icon-size', TyLvSmallIcon));
  end;
  ii := GetItemImageIndex(AIndex, 0);
  case FViewStyle of
    lvsIcon:
      begin
        { icon centred on top, label below (one top pad; the label runs to the cell bottom) }
        ix := ACell.Left + (ACell.Right - ACell.Left - imgPx) div 2;
        iy := ACell.Top + pad;
        if (imgList <> nil) and (ii >= 0) then
          AIcon := Rect(ix, iy, ix + imgPx, iy + imgPx);
        AText := Rect(ACell.Left + pad, iy + imgPx + pad, ACell.Right - pad, ACell.Bottom);
        if FStateImages <> nil then
        begin
          { Beside the icon on its reading-start side, level with its foot, as Explorer puts
            it; held inside the cell when the label column leaves too little room. }
          if RtlLayout then
          begin
            sx := ix + imgPx + pad;
            if sx + stPx > ACell.Right then sx := ACell.Right - stPx;
          end
          else
          begin
            sx := ix - pad - stPx;
            if sx < ACell.Left then sx := ACell.Left;
          end;
          AState := Rect(sx, iy + imgPx - stPx, sx + stPx, iy + imgPx);
        end;
      end;
  else
    begin
      { lvsTile / lvsSmallIcon / lvsList: [box][state][icon][label] from the reading start }
      cbShift := FlowCheckShift(ACell);
      ix := FlowIconLeft(ACell, cbShift + FlowStateShift, pad, imgPx);
      iy := ACell.Top + (ACell.Bottom - ACell.Top - imgPx) div 2;
      if (imgList <> nil) and (ii >= 0) then
        AIcon := Rect(ix, iy, ix + imgPx, iy + imgPx);
      if FStateImages <> nil then
      begin
        sx := FlowIconLeft(ACell, cbShift, pad, stPx);
        iy := ACell.Top + (ACell.Bottom - ACell.Top - stPx) div 2;
        AState := Rect(sx, iy, sx + stPx, iy + stPx);
      end;
      if FViewStyle = lvsTile then
        AText := FlowLabelRect(ACell, ix, imgPx, pad, ACell.Top + pad,
          ACell.Top + pad + ScaleI(StyleMetric('--listview-label-height', TyLvLabelH)))
      else
        AText := FlowLabelRect(ACell, ix, imgPx, pad, ACell.Top, ACell.Bottom);
    end;
  end;
end;

function TTyCustomListView.FlowCheckShift(const ACell: TRect): Integer;
var
  chk: TRect;
begin
  Result := 0;
  if (not FCheckboxes) or (FViewStyle = lvsIcon) then Exit;
  chk := CheckRectForCell(ACell);
  if chk.Right > chk.Left then
    Result := ScaleI(StyleMetric('--listview-check-size', TyLvCheckPx)) + ScaleI(StyleMetric('--listview-cell-padding', TyLvPad));
end;

function TTyCustomListView.FlowIconLeft(const ACell: TRect;
  ACbShift, APad, AImgPx: Integer): Integer;
begin
  if RtlLayout then
    Result := ACell.Right - APad - ACbShift - AImgPx
  else
    Result := ACell.Left + APad + ACbShift;
end;

function TTyCustomListView.FlowLabelRect(const ACell: TRect; AIconLeft, AImgPx, APad,
  ATop, ABottom: Integer): TRect;
begin
  { The label starts two pads past the icon, on whichever side "past" is, and runs to the
    cell's far pad. Anchored on the icon's own rect rather than recomputed from the cell,
    so a label can never be laid out for an icon that is somewhere else. }
  if RtlLayout then
    Result := Rect(ACell.Left + APad, ATop, AIconLeft - 2 * APad, ABottom)
  else
    Result := Rect(AIconLeft + AImgPx + 2 * APad, ATop, ACell.Right - APad, ABottom);
end;

{ Draw the box resolving this control's own 'TyListViewCheckBox' token ([tysActive] when
  checked, '' otherwise) — no literal colours. Mirrors the checkbox path in TTyTreeView, but
  a skin can now size/tint a file list's boxes without touching the tree's. }
procedure TTyCustomListView.RenderCheckBox(P: TTyPainter; const ABox: TRect; AChecked: Boolean);
var
  cb, S: TTyStyleSet;
begin
  if (ABox.Right <= ABox.Left) or (ABox.Bottom <= ABox.Top) then Exit;
  S := CurrentStyle;
  if AChecked then
    cb := ActiveController.Model.ResolveStyle('TyListViewCheckBox', '', [tysActive])
  else
    cb := ActiveController.Model.ResolveStyle('TyListViewCheckBox', '', []);
  if tpBackground in cb.Present then
    P.FillBackground(ABox, cb.Background, cb.BorderRadius, True)
  else
    P.FillBackground(ABox, S.Background, 2, True);
  if tpBorderColor in cb.Present then
    P.StrokeBorder(ABox, cb.BorderRadius, cb.BorderWidth, cb.BorderColor)
  else
    P.StrokeBorder(ABox, 2, 1, S.BorderColor);
  if AChecked then
  begin
    if tpTextColor in cb.Present then
      P.DrawGlyph(ABox, tgCheck, cb.TextColor, 2)
    else
      P.DrawGlyph(ABox, tgCheck, S.TextColor, 2);
  end;
end;

{ #413: an item's state image and its overlay, through the same in-layer blit as its icon:
  an icon-font glyph takes the ink, a picture keeps its colours. }
procedure TTyCustomListView.RenderItemImages(P: TTyPainter; AIndex: Integer;
  AList: TCustomImageList; const AStateR, AIconR: TRect; AInk: TTyColor);
var
  cut: Boolean;
  c: Integer;
begin
  cut := lisCut in GetItemState(AIndex);
  if (FStateImages <> nil) and (AStateR.Right > AStateR.Left) then
    DrawImage(P, FStateImages, GetItemStateIndex(AIndex), AStateR.Left, AStateR.Top,
      AStateR.Right - AStateR.Left, False, AInk);
  if AIconR.Right > AIconR.Left then
  begin
    if FViewStyle = lvsReport then c := FHeader.MainColumn else c := 0;
    DrawImage(P, AList, GetItemImageIndex(AIndex, c),
      AIconR.Left, AIconR.Top, AIconR.Right - AIconR.Left, cut, AInk);
    DrawImage(P, AList, GetItemOverlayIndex(AIndex), AIconR.Left, AIconR.Top,
      AIconR.Right - AIconR.Left, cut, AInk);
  end;
end;

procedure TTyCustomListView.RenderReportRow(P: TTyPainter; AIndex: Integer; const ACell: TRect;
  const AStyle: TTyStyleSet);
var
  posIdx, colIdx, colLeft, colRight, mainCol: Integer;
  margin, fSize, fWeight: Integer;
  col: TTyColumn;
  span: TTyColumnSpan;
  txt, fName: string;
  tc, restTc, ink: TTyColor;
  rest: TTyStyleSet;
  tr, chk, stR, icoR: TRect;
  tw: TTyListDrawTweak;
  tweaked: Boolean;
begin
  mainCol := FHeader.MainColumn;
  if tpTextColor in AStyle.Present then tc := AStyle.TextColor
  else tc := CurrentStyle.TextColor;
  { #125: without RowSelect only the main column is highlighted, so the others keep the ink
    of a row that is not -- the highlight's own ink may not read on the bare background. }
  restTc := tc;
  if not FRowSelect then
  begin
    rest := PartStyle('TyListViewItem', '', TyStatesUnlessDisabled(Self, []));
    if tpTextColor in rest.Present then restTc := rest.TextColor
    else restTc := CurrentStyle.TextColor;
  end;
  for posIdx := 0 to FHeader.Columns.Count - 1 do
  begin
    col := FHeader.Columns.ColumnByPosition(posIdx);
    if col = nil then Continue;
    if not (coVisible in col.Options) then Continue;
    colIdx := col.Index;
    { #412: what a custom-draw handler left for this column -- skip it, or its own
      background, ink and font. Nothing outside a custom-draw paint. }
    tweaked := colIdx < Length(FColDraw);
    if tweaked then
    begin
      tw := FColDraw[colIdx];
      if tw.Skip then Continue;
    end;
    { The ONE column-x source, through the ONE description of this control's axis. The
      row rect is NOT used as the origin any more: it happened to equal -FOffsetX reading
      left-to-right, but a mirrored row band starts somewhere else entirely, and an origin
      taken from it would place the columns inside a reflection of themselves. }
    span     := col.Span(ColumnAxis);
    colLeft  := span.Left;
    colRight := span.Right;
    if tweaked then
    begin
      { the item's ground, column by column (see RenderPostItem), then the column's own }
      if FColFillSet and (FRowSelect or (colIdx = mainCol)) then
        P.FillBackground(Rect(colLeft, ACell.Top, colRight, ACell.Bottom), FColFill, 0);
      if tw.BgSet then
        P.FillBackground(Rect(colLeft, ACell.Top, colRight, ACell.Bottom), LvSolidFill(tw.Bg), 0);
    end;
    if colIdx = mainCol then ink := tc else ink := restTc;
    fName := AStyle.FontName;
    fSize := ResolveFontSize(AStyle);
    fWeight := AStyle.FontWeight;
    if tweaked then
    begin
      if tw.InkSet then ink := tw.Ink;
      if tw.FontSet then
      begin
        fName := tw.FontName;
        fSize := tw.FontSize;
        fWeight := tw.FontWeight;
      end;
    end;
    if colIdx = mainCol then
    begin
      { The box occupies the main column's reading start; the indent, the state image, the
        icon and the text follow it. Every rect comes from ItemPartRects, which the hit
        test and the rename editor read too. }
      if FCheckboxes then
      begin
        chk := CheckRectForCell(ACell);
        if chk.Right > chk.Left then
          RenderCheckBox(P, chk, GetChecked(AIndex));   { AIndex is an item index }
      end;
      ItemPartRects(AIndex, ACell, stR, icoR, tr);
      RenderItemImages(P, AIndex, FSmallImages, stR, icoR, ink);
    end
    else
    begin
      margin := ScaleI(StyleMetric('--listview-text-margin', TyLvTextMargin));
      tr := Rect(colLeft + margin, ACell.Top, colRight - margin, ACell.Bottom);
    end;
    txt := GetItemText(AIndex, colIdx);
    if tr.Left < tr.Right then
      P.DrawText(tr, txt, fName, fSize, fWeight, ink, col.Alignment, tlCenter, True);
  end;
end;

procedure TTyCustomListView.RenderFlowCell(P: TTyPainter; AIndex: Integer; const ACell: TRect;
  const AStyle: TTyStyleSet);
var
  imgList: TCustomImageList;
  pad, k, lines, lineH, y0: Integer;
  tc: TTyColor;
  lbl, sub: string;
  tr, chk, stR, icoR: TRect;
begin
  if tpTextColor in AStyle.Present then tc := AStyle.TextColor
  else tc := CurrentStyle.TextColor;
  pad := ScaleI(StyleMetric('--listview-cell-padding', TyLvPad));
  { Must agree with FillMetrics, which sizes the cell from the LARGE icon for both lvsIcon
    and lvsTile (ItemPartRects sizes the icon the same way). Testing only lvsIcon here drew a
    16px glyph inside a cell laid out for 48. }
  if FViewStyle in [lvsIcon, lvsTile] then
    imgList := FLargeImages
  else
    imgList := FSmallImages;
  lbl := GetItemText(AIndex, 0);
  { Where the state image, the icon and the label go: the one geometry source the hit test
    and the rename editor read too (lvsIcon: the icon centred on top with ONE top pad and the
    label run to the cell bottom, so a CJK label keeps its full LabelH; the others: the box,
    the state image and the icon at the reading start, the label after them). }
  ItemPartRects(AIndex, ACell, stR, icoR, tr);
  RenderItemImages(P, AIndex, imgList, stR, icoR, tc);
  case FViewStyle of
    lvsIcon:
      if tr.Top < tr.Bottom then
        P.DrawText(tr, lbl, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
          tc, taCenter, tlTop, True);
    lvsTile:
      begin
        { the caption, then TileSubLineCount lines of columns 1, 2, ... sharing what is left
          of the cell (#414) -- one sub line takes all of it, as it always has }
        if tr.Left < tr.Right then
          P.DrawText(tr, lbl, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
            tc, taLeftJustify, tlCenter, True);
        lines := FTileSubLineCount;
        if lines > 0 then
        begin
          y0 := tr.Bottom;
          lineH := (ACell.Bottom - pad - y0) div lines;
          for k := 1 to lines do
          begin
            sub := GetItemText(AIndex, k);
            tr := Rect(tr.Left, y0 + (k - 1) * lineH, tr.Right, y0 + k * lineH);
            if k = lines then tr.Bottom := ACell.Bottom - pad;
            if (tr.Left < tr.Right) and (tr.Top < tr.Bottom) and (sub <> '') then
              P.DrawText(tr, sub, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
                tc, taLeftJustify, tlCenter, True);
          end;
        end;
      end;
  else
    { lvsSmallIcon / lvsList: a single label }
    if tr.Left < tr.Right then
      P.DrawText(tr, lbl, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
        tc, taLeftJustify, tlCenter, True);
  end;
  { Flow modes OVERLAY the box (top-left for lvsIcon, left-centre otherwise) and do NOT
    change the cell size; draw it last so it sits on top of the icon/label. }
  if FCheckboxes then
  begin
    chk := CheckRectForCell(ACell);
    if chk.Right > chk.Left then
      RenderCheckBox(P, chk, GetChecked(AIndex));   { AIndex is an item index }
  end;
end;

procedure TTyCustomListView.RenderItem(P: TTyPainter; AIndex: Integer; const ACell: TRect;
  const AStyle: TTyStyleSet; AStates: TTyStateSet);
begin
  { Highlight only selected / hovered cells (a resting TyListViewItem has no row fill). }
  if ((tysSelected in AStates) or (tysHover in AStates)) and (tpBackground in AStyle.Present) then
    P.FillBackground(HighlightRect(ACell), AStyle.Background, 0);
  if FViewStyle = lvsReport then
    RenderReportRow(P, AIndex, ACell, AStyle)
  else
    RenderFlowCell(P, AIndex, ACell, AStyle);
end;

function TTyCustomListView.HighlightRect(const ACell: TRect): TRect;
var
  span: TTyColumnSpan;
begin
  { #125: RowSelect = False highlights the main column's cell only, as LCL's report view
    without full-row select does; the other views have one cell per item anyway. }
  Result := ACell;
  if FRowSelect or (FViewStyle <> lvsReport) then Exit;
  if (FHeader.MainColumn < 0) or (FHeader.MainColumn >= FHeader.Columns.Count) then Exit;
  span := (FHeader.Columns.Items[FHeader.MainColumn] as TTyColumn).Span(ColumnAxis);
  Result := Rect(span.Left, ACell.Top, span.Right, ACell.Bottom);
end;

function TTyCustomListView.HeaderImageList: TCustomImageList;
begin
  { The header's OWN list when it has one, else the control's SmallImages.

    The fallback is not a convenience: Delphi and LCL resolve TListColumn.ImageIndex
    against the list view's SmallImages -- a TListView has no separate header list at all
    -- so this is the behaviour ported code expects, and one wired image list is enough
    for the ordinary case. Header.Images is the OVERRIDE, for a header that wants a set
    of its own; that is what TCustomHeaderControl.Images (comctrls.pp:4037) is.

    Once Header.Images is set it wins outright, even if it can draw nothing at the
    requested index -- an override that silently fell back would not be one. }
  Result := FHeader.Images;
  if Result = nil then Result := FSmallImages;
end;

procedure TTyCustomListView.RenderHeader(P: TTyPainter; const M: TTyListMetrics;
  const AFrame: TTyStyleSet);
var
  hb, hs: TTyStyleSet;
  posIdx, colLeft, colRight, sortSz, icoPx, icoGap: Integer;
  lead, sign, margin, textLead, icoLeft, divX: Integer;
  col: TTyColumn;
  span: TTyColumnSpan;
  cellR, tr, sortR: TRect;
  tc: TTyColor;
  useSec: Boolean;
  border: TBGRAPixel;
  icoList: TCustomImageList;
  secStates: TTyStateSet;
begin
  { The REPORT column-header band and its cells. Distinct from the group band's key
    ('TyListViewGroupHeader'): the two used to share one literal, so a skin that wanted a flat
    column strip also got a flat group strip whether it wanted one or not. }
  hb := PartStyle('TyListViewHeader', '', []);
  hs := PartStyle('TyListViewHeaderSection', '', TyStatesUnlessDisabled(Self, []));   // #118
  border := TyColorToBGRA(AFrame.BorderColor);

  { band background }
  if tpBackground in hb.Present then
    P.FillBackground(Rect(0, 0, M.ViewportW, M.HeaderH), hb.Background, 0)
  else if tpBackground in AFrame.Present then
    P.FillBackground(Rect(0, 0, M.ViewportW, M.HeaderH), AFrame.Background, 0);

  useSec := tpTextColor in hs.Present;
  if useSec then tc := hs.TextColor else tc := AFrame.TextColor;

  { The icon slot. Sized and spaced by theme tokens, not by the caption's margin: a skin
    that wants 20px header icons must not have to widen every caption inset to get them. }
  icoList := HeaderImageList;
  icoPx  := ScaleI(StyleMetric('--listview-header-icon-size', TyLvHeaderIcon));
  icoGap := ScaleI(StyleMetric('--listview-header-icon-gap', TyLvHeaderIconGap));

  for posIdx := 0 to FHeader.Columns.Count - 1 do
  begin
    col := FHeader.Columns.ColumnByPosition(posIdx);
    if col = nil then Continue;
    if not (coVisible in col.Options) then Continue;
    { The shared axis: origin, density and reading direction in one value, so the header
      strip cannot end up on a different axis from the rows under it. }
    span     := col.Span(ColumnAxis);
    colLeft  := span.Left;
    colRight := span.Right;
    if colRight <= 0 then Continue;
    if colLeft >= M.ViewportW then Continue;
    cellR := Rect(colLeft, 0, colRight, M.HeaderH);
    if cellR.Left < 0 then cellR.Left := 0;
    if cellR.Right > M.ViewportW then cellR.Right := M.ViewportW;

    { #155: the section's own states -- :hover under the pointer with hoHotTrack, :selected
      while pressed. They were never resolved, though the theme styles both. }
    { Pressed wins over hover -- the resolve applies :hover last. }
    secStates := [];
    if col.Index = FHeaderPressed then secStates := [tysSelected]
    else if (hoHotTrack in FHeader.Options) and (col.Index = FHeaderHot) then secStates := [tysHover];
    hs := PartStyle('TyListViewHeaderSection', '', TyStatesUnlessDisabled(Self, secStates));
    useSec := tpTextColor in hs.Present;
    if useSec then tc := hs.TextColor else tc := AFrame.TextColor;
    if tpBackground in hs.Present then
      P.FillBackground(cellR, hs.Background, 0);

    sortSz := 0;
    if (hoShowSortGlyphs in FHeader.Options) and (col.Index = FSortColumn) then
      sortSz := ScaleI(10);

    { The icon leads the caption, so it sits at the cell's READING START and the caption
      box gives up that end. Written as lead/sign once rather than as two mirrored
      expressions per piece. }
    margin := ScaleI(StyleMetric('--listview-text-margin', TyLvTextMargin));
    if IsRightToLeft then begin lead := cellR.Right; sign := -1; end
    else begin lead := cellR.Left; sign := 1; end;
    textLead := lead + sign * margin;
    { Column icon, left of the caption -- TTyColumn.ImageIndex (tyControls.Columns.pas:95),
      LCL's THeaderSection.ImageIndex (comctrls.pp:3991). The caption STEPS ASIDE for it:
      drawing the icon without moving textLeft would just stamp it over the first
      characters, which reads as a rendering fault rather than as an icon.
      Drawn through DrawImage -- the same borrowed-from-cache blit every item icon uses.
      Deliberately NOT TTyVirtualImageList.Draw: this path needs an explicit pixel SIZE,
      which Draw does not take (DrawIndex is the size-carrying form), and DrawImage is the
      allocation-free cache blit already on the hot path. Historical note, since the scar
      is still worth carrying: Draw's flag used to be AGhosted while LCL's carries Enabled
      in the same slot with the OPPOSITE sense, so a call written from LCL muscle memory
      compiled clean and inverted the result. Draw now matches LCL's order and polarity. }
    if (icoList <> nil) and (col.ImageIndex >= 0) and (icoPx > 0) and
       (textLead + sign * icoPx >= cellR.Left) and
       (textLead + sign * icoPx <= cellR.Right) then
    begin
      if IsRightToLeft then icoLeft := textLead - icoPx else icoLeft := textLead;
      DrawImage(P, icoList, col.ImageIndex, icoLeft,
        (M.HeaderH - icoPx) div 2, icoPx, False, tc);
      Inc(textLead, sign * (icoPx + icoGap));
    end;
    { The sort glyph's gutter comes off the cell's OTHER end -- see the sortR block. }
    if IsRightToLeft then
      tr := Rect(cellR.Left + margin + sortSz, 0, textLead, M.HeaderH)
    else
      tr := Rect(textLead, 0, cellR.Right - margin - sortSz, M.HeaderH);
    if tr.Left < tr.Right then
    begin
      if useSec then
        P.DrawText(tr, col.Text, hs.FontName, ResolveFontSize(hs), hs.FontWeight,
          tc, col.CaptionAlignment, tlCenter, True)
      else
        P.DrawText(tr, col.Text, AFrame.FontName, ResolveFontSize(AFrame), AFrame.FontWeight,
          tc, col.CaptionAlignment, tlCenter, True);
    end;

    if sortSz > 0 then
    begin
      { The gutter the caption box just gave up, at the cell's reading END. Up/down is a
        direction of ORDER, not of reading, so the arrow itself does not turn round. }
      if IsRightToLeft then
        sortR := Rect(cellR.Left + margin, ScaleI(2),
                      cellR.Left + margin + sortSz, M.HeaderH - ScaleI(2))
      else
        sortR := Rect(cellR.Right - sortSz - margin, ScaleI(2),
                      cellR.Right - margin, M.HeaderH - ScaleI(2));
      if sortR.Right > sortR.Left then
      begin
        DrawSortMark(P, sortR, FSortDirection = sdAscending, tc);
      end;
    end;

    { The divider on the edge this section shares with its successor -- the SAME edge
      DetermineSplitterIndex grabs (its right reading rightward, its left when mirrored),
      so the line a user aims at is the line that resizes. }
    if IsRightToLeft then divX := colLeft else divX := colRight - 1;
    { Rules are one LAYOUT pixel thick: DeviceScale device pixels on the layer (#83). }
    if (divX >= 0) and (divX < M.ViewportW) then
      P.Bitmap.FillRect(P.Dev(Rect(divX, 0, divX + 1, M.HeaderH)), border, dmDrawWithTransparency);
  end;

  { bottom border of the header band }
  P.Bitmap.FillRect(P.Dev(Rect(0, M.HeaderH - 1, M.ViewportW, M.HeaderH)), border,
    dmDrawWithTransparency);
end;

procedure TTyCustomListView.RenderGridLines(P: TTyPainter; const M: TTyListMetrics;
  const AFrame: TTyStyleSet);
var
  first, last, pos, posIdx, x: Integer;
  col: TTyColumn;
  span: TTyColumnSpan;
  cell: TRect;
  lineS: TTyStyleSet;
  border: TBGRAPixel;
begin
  { The rules have a token of their own now, so a report can be ruled in a colour that is NOT
    the frame's border -- the grid family already proves the shape with 'TyGridLine'
    (TTyCustomGrid.GridLineColor). Theme silent about it => the frame border, i.e. unchanged. }
  lineS := ActiveController.Model.ResolveStyle('TyListViewLine', '', []);
  if tpBackground in lineS.Present then
    border := TyColorToBGRA(lineS.Background.Color)
  else
    border := TyColorToBGRA(AFrame.BorderColor);
  { horizontal lines under each visible row }
  if TyListVisibleRange(GetItemCount, M, FOffsetX, FOffsetY, first, last) then
    for pos := first to last do
    begin
      cell := TyListItemRect(pos, GetItemCount, M, FOffsetX, FOffsetY);
      P.Bitmap.FillRect(P.Dev(Rect(0, cell.Bottom - 1, M.ViewportW, cell.Bottom)), border,
        dmDrawWithTransparency);   // one layout pixel (#83)
    end;
  { vertical lines at each column's right edge }
  for posIdx := 0 to FHeader.Columns.Count - 1 do
  begin
    col := FHeader.Columns.ColumnByPosition(posIdx);
    if col = nil then Continue;
    if not (coVisible in col.Options) then Continue;
    { The rule sits on the column's LAST pixel on the side it shares with its successor --
      the same span edge the header divider and the report row are drawn from, so the rule
      cannot drift off the cell. Reading rightward that is Right-1; mirrored it is Left,
      which is that same pixel reflected. }
    span := col.Span(ColumnAxis);
    if RtlLayout then x := span.Left else x := span.Right - 1;
    if (x >= 0) and (x < M.ViewportW) then
      P.Bitmap.FillRect(P.Dev(Rect(x, M.HeaderH, x + 1, M.ViewportH)), border,
        dmDrawWithTransparency);   // one layout pixel (#83)
  end;
end;

procedure TTyCustomListView.RenderMarquee(P: TTyPainter; const AFrame: TTyStyleSet);
var
  box: TRect;
  mq, sel: TTyStyleSet;
  acc: TTyColor;
  t: Integer;
  edge: TBGRAPixel;
begin
  box.Left   := FMarqueeStart.X; box.Right  := FMarqueeCur.X;
  box.Top    := FMarqueeStart.Y; box.Bottom := FMarqueeCur.Y;
  if box.Left > box.Right then begin t := box.Left; box.Left := box.Right; box.Right := t; end;
  if box.Top  > box.Bottom then begin t := box.Top; box.Top := box.Bottom; box.Bottom := t; end;
  { The band has a token of its own now ('TyListViewMarquee'), so a skin can give the rubber
    band a hue that is not the selection's -- it could not before. Silent theme => the old
    source, the selected row's fill, then the frame border: the fallback chain is what keeps
    this a themability change and not a repaint. }
  mq := ActiveController.Model.ResolveStyle('TyListViewMarquee', '', []);
  if tpBackground in mq.Present then acc := mq.Background.Color
  else
  begin
    sel := ActiveController.Model.ResolveStyle('TyListViewItem', '', [tysSelected]);
    if tpBackground in sel.Present then acc := sel.Background.Color
    else acc := AFrame.BorderColor;
  end;
  { The HUE is the theme's; only the translucency is fixed. The two alphas stay constants:
    a rubber band is a transient overlay, not a surface, and the style set has no alpha
    token -- the same deviation TTyOfficeListBox makes when it derives its header band from
    the text colour at a fixed alpha. A theme change still recolours the band. }
  { The band is in layout pixels, the layer counts device pixels (#83): the fill is mapped, and
    the one-pixel edge is four layout-pixel strips -- the pixels Rectangle draws, each corner
    once -- so it keeps its weight. }
  edge := BGRA(TyRedOf(acc), TyGreenOf(acc), TyBlueOf(acc), TyLvMarqueeEdgeAlpha);
  P.Bitmap.FillRect(P.Dev(box),
    BGRA(TyRedOf(acc), TyGreenOf(acc), TyBlueOf(acc), TyLvMarqueeFillAlpha),
    dmDrawWithTransparency);
  P.Bitmap.FillRect(P.Dev(Rect(box.Left, box.Top, box.Right, box.Top + 1)), edge, dmDrawWithTransparency);
  if box.Bottom - box.Top > 1 then
    P.Bitmap.FillRect(P.Dev(Rect(box.Left, box.Bottom - 1, box.Right, box.Bottom)), edge,
      dmDrawWithTransparency);
  if box.Bottom - box.Top > 2 then
  begin
    P.Bitmap.FillRect(P.Dev(Rect(box.Left, box.Top + 1, box.Left + 1, box.Bottom - 1)), edge,
      dmDrawWithTransparency);
    if box.Right - box.Left > 1 then
      P.Bitmap.FillRect(P.Dev(Rect(box.Right - 1, box.Top + 1, box.Right, box.Bottom - 1)), edge,
        dmDrawWithTransparency);
  end;
end;

{ The on-screen index-in-group window, bounded by the viewport (never the whole group). It
  derives candidate rows arithmetically then the caller verifies each cell through
  TyListGroupItemRect — the same candidate-then-verify discipline the flat path uses, so no
  independent geometry is invented. False = the group contributes nothing on screen. }
function TTyCustomListView.GroupVisibleItemRange(AGroup: Integer; const M: TTyListMetrics;
  out AFirst, ALast: Integer): Boolean;
var
  hh, bodyTopCy, regionH, visTop, visBottom, Tracks, PitchY,
  firstRow, lastRow, maxRow, delta, cnt: Integer;
begin
  AFirst := -1;
  ALast := -1;
  Result := False;
  if (AGroup < 0) or (AGroup >= Length(FGroupMap.Groups)) then Exit;
  if FGroupMap.Groups[AGroup].Collapsed then Exit;
  cnt := FGroupMap.Groups[AGroup].Count;
  if cnt <= 0 then Exit;

  if FGroupMap.Groups[AGroup].HasHeader then hh := GroupHeaderHeightPx else hh := 0;
  bodyTopCy := FGroupMap.Tops[AGroup] + hh;   { content Y of this group's body top }
  regionH := M.ViewportH - M.HeaderH;
  if regionH < 0 then regionH := 0;
  visTop := FOffsetY;
  visBottom := FOffsetY + regionH;            { exclusive }

  if M.ViewStyle = lvsReport then
  begin
    Tracks := 1;
    PitchY := M.RowH;
  end
  else
  begin
    Tracks := TyListTracks(M);
    PitchY := M.CellH + M.VGap;
  end;
  if PitchY <= 0 then
  begin
    { degenerate cell: fall back to the whole (bounded) group so nothing silently vanishes }
    AFirst := 0;
    ALast := cnt - 1;
    Exit(True);
  end;

  delta := visTop - bodyTopCy;
  if delta <= 0 then firstRow := 0 else firstRow := delta div PitchY;
  if visBottom - bodyTopCy <= 0 then Exit;    { body entirely below the viewport }
  lastRow := (visBottom - bodyTopCy - 1) div PitchY;
  if lastRow < 0 then Exit;
  maxRow := (cnt - 1) div Tracks;
  if lastRow > maxRow then lastRow := maxRow;
  if firstRow > maxRow then Exit;
  if firstRow > lastRow then Exit;

  AFirst := firstRow * Tracks;
  ALast := (lastRow + 1) * Tracks - 1;
  if ALast > cnt - 1 then ALast := cnt - 1;
  Result := True;
end;

{ One group's header band: the 'TyListViewGroupHeader' style, the caption with a
  ' (count)' suffix, and a collapse chevron (right = collapsed, down = expanded). The band is
  full-width and does not scroll horizontally; TyListGroupHeaderRect already folds in AScrollY. }
function TTyCustomListView.GroupHeaderCaption(AGroup: Integer): string;
begin
  Result := FGroups[AGroup].Caption + ' (' + IntToStr(FGroupMap.Groups[AGroup].Count) + ')';
end;

procedure TTyCustomListView.RenderGroupHeader(P: TTyPainter; const M: TTyListMetrics; AGroup: Integer);
var
  band, tri, tr: TRect;
  hb, S: TTyStyleSet;
  tc: TTyColor;
  triSz, imgPx: Integer;
  grp: TTyListGroup;
  cap: string;
begin
  band := TyListGroupHeaderRect(FGroupMap, AGroup, M, GroupHeaderHeightPx, FOffsetY);
  if (band.Bottom <= band.Top) or (band.Right <= band.Left) then Exit;
  S := CurrentStyle;
  { The GROUP band's own key. It used to resolve the same literal as the report's column
    header, so the two could never be styled apart -- inside one control. }
  hb := PartStyle('TyListViewGroupHeader', '', []);

  if tpBackground in hb.Present then
    P.FillBackground(band, hb.Background, 0)
  else if tpBackground in S.Present then
    P.FillBackground(band, S.Background, 0);
  if tpTextColor in hb.Present then tc := hb.TextColor else tc := S.TextColor;

  grp := FGroups[AGroup];
  cap := GroupHeaderCaption(AGroup);

  { collapse chevron, boxed at the band's left edge }
  triSz := band.Bottom - band.Top;
  tri := Rect(band.Left, band.Top, band.Left + triSz, band.Bottom);
  if grp.Collapsed then
    TyDrawChevron(P, ActiveController, tri, tgChevronRight, tc)
  else
    TyDrawChevron(P, ActiveController, tri, tgChevronDown, tc);

  tr := Rect(band.Left + triSz, band.Top, band.Right - ScaleI(StyleMetric('--listview-text-margin', TyLvTextMargin)), band.Bottom);
  { #414: the group's TitleImage, between the chevron and the caption, which steps aside. }
  if (FGroupHeaderImages <> nil) and (grp.TitleImage >= 0)
     and (grp.TitleImage < TyImageCount(FGroupHeaderImages)) then
  begin
    imgPx := ScaleI(StyleMetric('--listview-group-image-size',
      StyleMetric('--listview-small-icon-size', TyLvSmallIcon)));
    if imgPx > band.Bottom - band.Top then imgPx := band.Bottom - band.Top;
    { At the caption's reading start, which mirrored is the band's right end -- the painter
      puts the caption there (taLeftJustify is the reading start), so the image goes with
      it and the caption's box gives up that end. }
    if RtlLayout then
    begin
      DrawImage(P, FGroupHeaderImages, grp.TitleImage, tr.Right - imgPx,
        band.Top + (band.Bottom - band.Top - imgPx) div 2, imgPx, False, tc);
      Dec(tr.Right, imgPx + ScaleI(StyleMetric('--listview-text-margin', TyLvTextMargin)));
    end
    else
    begin
      DrawImage(P, FGroupHeaderImages, grp.TitleImage, tr.Left,
        band.Top + (band.Bottom - band.Top - imgPx) div 2, imgPx, False, tc);
      Inc(tr.Left, imgPx + ScaleI(StyleMetric('--listview-text-margin', TyLvTextMargin)));
    end;
  end;
  if tr.Left < tr.Right then
  begin
    if tpTextColor in hb.Present then
      P.DrawText(tr, cap, hb.FontName, ResolveFontSize(hb), hb.FontWeight,
        tc, taLeftJustify, tlCenter, True)
    else
      P.DrawText(tr, cap, S.FontName, ResolveFontSize(S), S.FontWeight,
        tc, taLeftJustify, tlCenter, True);
  end;
end;

{ #414. A group's footer: its Footer text in the band under its items, aligned by
  FooterAlign. 'TyListViewGroupFooter' when the theme styles it, else the group band's ink
  and font on no band of its own -- a footer is a note under the items, not a second
  header. The key is deliberately left undefined by the base layer (tycss-reference §8.4). }
procedure TTyCustomListView.RenderGroupFooter(P: TTyPainter; const M: TTyListMetrics; AGroup: Integer);
var
  band, tr: TRect;
  fs, hb, S, txt: TTyStyleSet;
  tc: TTyColor;
  margin: Integer;
begin
  if (AGroup < 0) or (AGroup >= FGroups.Count) then Exit;
  band := TyListGroupFooterRect(FGroupMap, AGroup, M, GroupFooterHeightPx, FOffsetY);
  if (band.Bottom <= band.Top) or (band.Right <= band.Left) then Exit;
  S := CurrentStyle;
  fs := PartStyle('TyListViewGroupFooter', '', []);
  hb := PartStyle('TyListViewGroupHeader', '', []);
  if tpBackground in fs.Present then
    P.FillBackground(band, fs.Background, 0);
  { The font comes with the ink, as in RenderGroupHeader: from the first style that has one. }
  if tpTextColor in fs.Present then txt := fs
  else if tpTextColor in hb.Present then txt := hb
  else txt := S;
  tc := txt.TextColor;
  margin := ScaleI(StyleMetric('--listview-text-margin', TyLvTextMargin));
  tr := Rect(band.Left + margin, band.Top, band.Right - margin, band.Bottom);
  if tr.Left < tr.Right then
    P.DrawText(tr, FGroups[AGroup].Footer, txt.FontName, ResolveFontSize(txt), txt.FontWeight,
      tc, FGroups[AGroup].FooterAlign, tlCenter, True);
end;

{ Grouped item region: the visible group range, then per group its header band and its
  on-screen items. Every cell rect comes from TyListGroupItemRect (single geometry source);
  RenderItem is reused unchanged. }
procedure TTyCustomListView.RenderGrouped(P: TTyPainter; const M: TTyListMetrics);
var
  gFirst, gLast, g, iFirst, iLast, i, pos, item: Integer;
  cell: TRect;
  states: TTyStateSet;
  rowStyle: TTyStyleSet;
begin
  if not TyListGroupVisibleRange(FGroupMap, M, FOffsetY, gFirst, gLast) then Exit;
  for g := gFirst to gLast do
  begin
    if FGroupMap.Groups[g].HasHeader then
      RenderGroupHeader(P, M, g);
    if FGroupMap.Groups[g].Collapsed then Continue;
    if FGroupMap.Groups[g].HasFooter then
      RenderGroupFooter(P, M, g);   // #414
    if not GroupVisibleItemRange(g, M, iFirst, iLast) then Continue;
    for i := iFirst to iLast do
    begin
      pos := FGroupMap.FirstVisible[g] + i;   { (group, index-in-group) -> display pos }
      item := DisplayToItem(pos);             { display pos -> item index }
      if item < 0 then Continue;
      cell := TyListGroupItemRect(FGroupMap, g, i, M, GroupHeaderHeightPx, FOffsetX, FOffsetY);
      states := StatesFor(item);
      if FCollecting then
        CollectPost(item, cell, states)   // #412: painted after the layer, with its handlers
      else
      begin
        rowStyle := PartStyle('TyListViewItem', '', states);
        RenderItem(P, item, cell, rowStyle, states);
      end;
    end;
  end;
end;

{ ---------------------------------------------------------------------------
  #412 Owner draw and custom draw

  The control paints into a BGRA layer that EndPaint lays over the canvas in one go; a
  handler drawing on the canvas before that is drawn over, and the layer cannot take a
  TCanvas. So while any custom-draw or owner-draw handler takes part, RenderTo paints the
  frame, the header and the group bands as always but only COLLECTS the items, and
  DispatchCustomDraw then runs VCL's order on the canvas itself, after the layer:

    1  OnCustomDraw / OnAdvancedCustomDraw(cdPrePaint)    the item area, before any item
    2  per item: OnCustomDrawItem / Advanced(cdPrePaint), then per column
       OnCustomDrawSubItem / Advanced(cdPrePaint)          what they leave on Font / Brush
                                                           is read back as a tweak
    3  ONE second layer paints every item the handlers left to the control, with the
       tweaks applied (and the selection fill of the owner-drawn rows)
    4  OnDrawItem for owner-drawn rows; Advanced(cdPostPaint) for items and columns
    5  OnAdvancedCustomDraw(cdPostPaint)

  Items never overlap, so doing a stage for all items before the next is the same picture
  as doing every stage per item. Each handler call is bracketed by SaveHandleState /
  RestoreHandleState (not SaveDC: see TTyCustomComboBox.DispatchRowOwnerDraw for why) and
  clipped to its cell inside the frame's free area, so nothing lands on the border.
  --------------------------------------------------------------------------- }

function TTyCustomListView.IsCustomDrawn(ATarget: TCustomDrawTarget;
  AStage: TCustomDrawStage): Boolean;
begin
  { VCL's table (Vcl.ComCtrls TCustomListView.IsCustomDrawn): the plain events take part in
    the pre-paint stage only, the Advanced ones in both. }
  case ATarget of
    dtControl:
      if AStage = cdPrePaint then
        Result := Assigned(FOnCustomDraw) or Assigned(FOnAdvancedCustomDraw)
      else
        Result := Assigned(FOnAdvancedCustomDraw);
    dtItem:
      if AStage = cdPrePaint then
        Result := Assigned(FOnCustomDrawItem) or Assigned(FOnAdvancedCustomDrawItem)
      else
        Result := Assigned(FOnAdvancedCustomDrawItem);
    dtSubItem:
      if AStage = cdPrePaint then
        Result := Assigned(FOnCustomDrawSubItem) or Assigned(FOnAdvancedCustomDrawSubItem)
      else
        Result := Assigned(FOnAdvancedCustomDrawSubItem);
  else
    Result := False;
  end;
end;

function TTyCustomListView.OwnerDrawsRows: Boolean;
begin
  { VCL / LCL: owner draw replaces the rows of the report view only. Without a handler a
    row paints as the default one (DrawItem), so the switch alone changes nothing. }
  Result := FOwnerDraw and (FViewStyle = lvsReport);
end;

function TTyCustomListView.CustomDrawActive: Boolean;
begin
  Result := OwnerDrawsRows
    or IsCustomDrawn(dtControl, cdPrePaint) or IsCustomDrawn(dtControl, cdPostPaint)
    or IsCustomDrawn(dtItem, cdPrePaint) or IsCustomDrawn(dtItem, cdPostPaint)
    or ((FViewStyle = lvsReport)
        and (IsCustomDrawn(dtSubItem, cdPrePaint) or IsCustomDrawn(dtSubItem, cdPostPaint)));
end;

procedure TTyCustomListView.DrawItem(ACanvas: TCanvas; AIndex: Integer; ARect: TRect;
  AState: TOwnerDrawState);
begin
  if Assigned(FOnDrawItem) then
    FOnDrawItem(Self, ACanvas, AIndex, ARect, AState)
  else
    DefaultDrawItem(ACanvas, AIndex, ARect, AState);
end;

function TTyCustomListView.CustomDraw(ACanvas: TCanvas; const ARect: TRect;
  AStage: TCustomDrawStage): Boolean;
begin
  Result := True;
  if (AStage = cdPrePaint) and Assigned(FOnCustomDraw) then
    FOnCustomDraw(Self, ACanvas, ARect, Result);
  if Assigned(FOnAdvancedCustomDraw) then
    FOnAdvancedCustomDraw(Self, ACanvas, ARect, AStage, Result);
end;

function TTyCustomListView.CustomDrawItem(ACanvas: TCanvas; AIndex: Integer;
  const ARect: TRect; AState: TOwnerDrawState; AStage: TCustomDrawStage): Boolean;
begin
  Result := True;
  if (AStage = cdPrePaint) and Assigned(FOnCustomDrawItem) then
    FOnCustomDrawItem(Self, ACanvas, AIndex, ARect, AState, Result);
  if Assigned(FOnAdvancedCustomDrawItem) then
    FOnAdvancedCustomDrawItem(Self, ACanvas, AIndex, ARect, AState, AStage, Result);
end;

function TTyCustomListView.CustomDrawSubItem(ACanvas: TCanvas; AIndex, ASubItem: Integer;
  const ARect: TRect; AState: TOwnerDrawState; AStage: TCustomDrawStage): Boolean;
begin
  Result := True;
  if (AStage = cdPrePaint) and Assigned(FOnCustomDrawSubItem) then
    FOnCustomDrawSubItem(Self, ACanvas, AIndex, ASubItem, ARect, AState, Result);
  if Assigned(FOnAdvancedCustomDrawSubItem) then
    FOnAdvancedCustomDrawSubItem(Self, ACanvas, AIndex, ASubItem, ARect, AState, AStage, Result);
end;

function TTyCustomListView.OwnerDrawStateOf(AItem: Integer;
  const AStates: TTyStateSet): TOwnerDrawState;
begin
  Result := [];
  if tysSelected in AStates then Include(Result, odSelected);
  if tysDisabled in AStates then Result := Result + [odDisabled, odGrayed];
  if tysHover in AStates then Include(Result, odHotLight);
  if lisChecked in GetItemState(AItem) then Include(Result, odChecked);
  if (AItem = FItemIndex) and Focused then Include(Result, odFocused);
end;

function TTyCustomListView.StatesOfOwnerDraw(AItem: Integer;
  AState: TOwnerDrawState): TTyStateSet;
begin
  if not IsEnabled or ([odDisabled, odGrayed] * AState <> []) then Result := [tysDisabled]
  else if odSelected in AState then Result := [tysSelected]
  else if odHotLight in AState then Result := [tysHover]
  else Result := [tysNormal];
  if AItem < 0 then ;
end;

procedure TTyCustomListView.CollectPost(AItem: Integer; const ACell: TRect;
  const AStates: TTyStateSet);
begin
  if FPostCount = Length(FPost) then
    SetLength(FPost, FPostCount + 32);
  FPost[FPostCount].Item := AItem;
  FPost[FPostCount].Cell := ACell;
  FPost[FPostCount].States := AStates;
  FPost[FPostCount].OdState := OwnerDrawStateOf(AItem, AStates);
  FPost[FPostCount].Owner := OwnerDrawsRows;
  FPost[FPostCount].Tweak := Default(TTyListDrawTweak);
  FPost[FPostCount].Cols := nil;
  Inc(FPostCount);
end;

function TTyCustomListView.ItemGroundColor(const AStyle: TTyStyleSet;
  const AStates: TTyStateSet): TTyColor;
begin
  { What the item is painted on: its own fill when it has one (selected, hot), else the
    list's. A handler reads it from Brush.Color, as from a VCL list view's canvas. }
  if ((tysSelected in AStates) or (tysHover in AStates)) and (tpBackground in AStyle.Present) then
    Result := AStyle.Background.Color
  else
    Result := CurrentStyle.Background.Color;
end;

function LvInkOf(const AStyle, AFrame: TTyStyleSet): TTyColor;
begin
  if tpTextColor in AStyle.Present then Result := AStyle.TextColor
  else Result := AFrame.TextColor;
end;

procedure TTyCustomListView.SeedCanvas(ACanvas: TCanvas; const AStyle: TTyStyleSet; ABg: TTyColor);
begin
  if FPaintPPI > 0 then ACanvas.Font.PixelsPerInch := FPaintPPI;
  ACanvas.Font.Name := TyEffectiveFontName(AStyle.FontName);
  ACanvas.Font.Size := ResolveFontSize(AStyle);
  ACanvas.Font.Style := TyFontStylesOf(AStyle.FontWeight);
  ACanvas.Font.Color := TyColorToLCL(LvInkOf(AStyle, CurrentStyle));
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := TyColorToLCL(ABg);
end;

procedure TTyCustomListView.ReadTweak(ACanvas: TCanvas; const AStyle: TTyStyleSet;
  ABg: TTyColor; var ATweak: TTyListDrawTweak);
var
  base: Integer;
  fs: TFontStyles;
begin
  { Only what the handler CHANGED: compared with exactly what SeedCanvas put there. }
  if ACanvas.Brush.Color <> TyColorToLCL(ABg) then
  begin
    ATweak.BgSet := True;
    ATweak.Bg := LvFromLCL(ACanvas.Brush.Color);
  end;
  if ACanvas.Font.Color <> TyColorToLCL(LvInkOf(AStyle, CurrentStyle)) then
  begin
    ATweak.InkSet := True;
    ATweak.Ink := LvFromLCL(ACanvas.Font.Color);
  end;
  fs := ACanvas.Font.Style;
  if (ACanvas.Font.Name <> TyEffectiveFontName(AStyle.FontName))
     or (ACanvas.Font.Size <> ResolveFontSize(AStyle))
     or (fs <> TyFontStylesOf(AStyle.FontWeight)) then
  begin
    ATweak.FontSet := True;
    ATweak.FontName := ACanvas.Font.Name;
    ATweak.FontSize := ACanvas.Font.Size;
    { The style's weight with the handler's style laid over it -- and a bold style the
      handler took the bold off goes back to regular. }
    base := TyFontWeightOf(AStyle.FontWeight);
    if (base = 0) then base := 400;
    if (not (fsBold in fs)) and (base >= 600) then base := 400;
    ATweak.FontWeight := TyFontWeightWithStyle(base, fs);
  end;
end;

procedure TTyCustomListView.ApplyTweak(var AStyle: TTyStyleSet; const ATweak: TTyListDrawTweak);
begin
  if ATweak.InkSet then
  begin
    AStyle.TextColor := ATweak.Ink;
    Include(AStyle.Present, tpTextColor);
  end;
  if ATweak.FontSet then
  begin
    AStyle.FontName := ATweak.FontName;
    AStyle.FontSize := ATweak.FontSize;
    AStyle.FontWeight := ATweak.FontWeight;
    Include(AStyle.Present, tpFontName);
    Include(AStyle.Present, tpFontWeight);
  end;
end;

function TTyCustomListView.ColumnCellRect(AColumn: Integer; const ACell: TRect): TRect;
var
  col: TTyColumn;
  span: TTyColumnSpan;
begin
  Result := Rect(0, 0, 0, 0);
  if (AColumn < 0) or (AColumn >= FHeader.Columns.Count) then Exit;
  col := FHeader.Columns.Items[AColumn] as TTyColumn;
  if not (coVisible in col.Options) then Exit;
  span := col.Span(ColumnAxis);   { the axis the row paints its columns on }
  Result := Rect(span.Left, ACell.Top, span.Right, ACell.Bottom);
end;

procedure TTyCustomListView.RenderPostItem(P: TTyPainter; const AItem: TTyListPostItem);
var
  st: TTyStyleSet;
  fill: TTyFill;
  hasFill, anySkip: Boolean;
  c: Integer;
begin
  st := PartStyle('TyListViewItem', '', AItem.States);
  if AItem.Owner then
  begin
    { the selection fill OnDrawItem is told about (odBackgroundPainted) }
    if ((tysSelected in AItem.States) or (tysHover in AItem.States))
       and (tpBackground in st.Present) then
      P.FillBackground(HighlightRect(AItem.Cell), st.Background, 0);
    Exit;
  end;
  if AItem.Tweak.Skip then Exit;
  { The item's ground: the handler's Brush.Color, else the selection's / hot fill. }
  hasFill := False;
  if AItem.Tweak.BgSet then
  begin
    fill := LvSolidFill(AItem.Tweak.Bg);
    hasFill := True;
  end
  else if ((tysSelected in AItem.States) or (tysHover in AItem.States))
     and (tpBackground in st.Present) then
  begin
    fill := st.Background;
    hasFill := True;
  end;
  anySkip := False;
  for c := 0 to High(AItem.Cols) do
    if AItem.Cols[c].Skip then
    begin
      anySkip := True;
      Break;
    end;
  if hasFill then
  begin
    Exclude(st.Present, tpBackground);
    { A sub item its handler painted itself (ADefaultDraw := False) keeps what it painted,
      as in VCL, where the ground is painted with each sub item: then the ground goes column
      by column (RenderReportRow). Otherwise in one piece, so a gradient stays one sweep. }
    if anySkip then
    begin
      FColFill := fill;
      FColFillSet := True;
    end
    else
      P.FillBackground(HighlightRect(AItem.Cell), fill, 0);
  end;
  ApplyTweak(st, AItem.Tweak);
  FColDraw := AItem.Cols;
  try
    RenderItem(P, AItem.Item, AItem.Cell, st, AItem.States);
  finally
    FColDraw := nil;
    FColFillSet := False;
  end;
end;

procedure TTyCustomListView.RenderFrameLast(P: TTyPainter; const AClient: TRect;
  const AFrame: TTyStyleSet; AGround: TBGRABitmap);
var
  corners: TTyCorners;
  behind: Boolean;
  cut: TBGRABitmap;
begin
  if FMarquee then
  begin
    P.Bitmap.ClipRect := P.Dev(Rect(0, CurrentMetrics.HeaderH, CurrentMetrics.ViewportW,
      CurrentMetrics.ViewportH));
    RenderMarquee(P, AFrame);
  end;
  P.Bitmap.ClipRect := P.Dev(AClient);
  { The arc, as DrawFrameOverContent cuts it: with the ground the first pass kept when this
    layer started from the canvas (then the canvas still holds the square fill and this is
    the one cut); else the first pass cut the ground already, and a transparent ground here
    cuts away only what the later layers added. }
  LvFrameCorners(AFrame, corners, behind);
  if AGround <> nil then
    P.LayCornerGround(AClient, corners, AGround, behind)
  else
  begin
    cut := P.KeepCornerGround(AClient, corners);
    try
      if cut <> nil then
      begin
        cut.Fill(BGRAPixelTransparent);
        P.LayCornerGround(AClient, corners, cut, behind);
      end;
    finally
      cut.Free;
    end;
  end;
  TyDrawFrameChrome(Self, P, AClient, AFrame);
end;

procedure TTyCustomListView.DispatchCustomDraw(ACanvas: TCanvas; const ARect: TRect;
  APPI: Integer; const M: TTyListMetrics; const AFrame: TTyStyleSet; AGround: TBGRABitmap);
var
  freeR, r, clientBox: TRect;
  savedFont: TFont;
  savedBrush: TBrush;
  savedPen: TPen;
  defaultAll, dd, itemPre, itemPost, subPre, subPost, any, late, shows: Boolean;
  i, c, nCols: Integer;
  P: TTyPainter;
  st, stItem: TTyStyleSet;
  bg, bgItem: TTyColor;
  colTw: TTyListDrawTweak;
  back: TBGRABitmap;

  function ToCanvas(const R: TRect): TRect;
  begin
    Result := R;
    Types.OffsetRect(Result, ARect.Left, ARect.Top);
  end;

  { Bracket one handler call: clipped to the free area and to ACell (client coords). }
  procedure BeginCall(const ACell: TRect);
  var cr: TRect;
  begin
    ACanvas.SaveHandleState;
    cr := ToCanvas(freeR);
    IntersectClipRect(ACanvas.Handle, cr.Left, cr.Top, cr.Right, cr.Bottom);
    cr := ToCanvas(ACell);
    IntersectClipRect(ACanvas.Handle, cr.Left, cr.Top, cr.Right, cr.Bottom);
  end;

begin
  { The item region -- exactly the clip the one-pass paint gives its items. Nothing is held
    back from the frame's edge: the frame (border, focus ring, the corners' arc) is drawn
    LAST, over the items and whatever the handlers drew, as the one-pass paint draws it
    over its items. So a handler that changes nothing leaves the picture as it was. }
  clientBox := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  shows := IntersectRect(freeR, clientBox, Rect(0, M.HeaderH, M.ViewportW, M.ViewportH));
  { Whether anything paints after the second layer; else that layer finishes the frame. }
  late := OwnerDrawsRows or IsCustomDrawn(dtItem, cdPostPaint)
    or ((FViewStyle = lvsReport) and IsCustomDrawn(dtSubItem, cdPostPaint))
    or IsCustomDrawn(dtControl, cdPostPaint);
  FPaintOrigin := ARect.TopLeft;
  FPaintSize := Point(clientBox.Right, clientBox.Bottom);
  FPaintPPI := APPI;
  savedFont := TFont.Create;
  savedBrush := TBrush.Create;
  savedPen := TPen.Create;
  try
    savedFont.Assign(ACanvas.Font);
    savedBrush.Assign(ACanvas.Brush);
    savedPen.Assign(ACanvas.Pen);

    { 1. the item area, before any item }
    defaultAll := True;
    if shows and IsCustomDrawn(dtControl, cdPrePaint) then
    begin
      BeginCall(freeR);
      try
        SeedCanvas(ACanvas, AFrame, AFrame.Background.Color);
        defaultAll := CustomDraw(ACanvas, ToCanvas(freeR), cdPrePaint);
      finally
        ACanvas.RestoreHandleState;
      end;
    end;

    if defaultAll and shows then
    begin
      { 2. the pre-paint handlers, item by item, read back into tweaks }
      itemPre := IsCustomDrawn(dtItem, cdPrePaint);
      subPre := (FViewStyle = lvsReport) and IsCustomDrawn(dtSubItem, cdPrePaint);
      nCols := FHeader.Columns.Count;
      for i := 0 to FPostCount - 1 do
      begin
        if FPost[i].Owner then Continue;
        st := PartStyle('TyListViewItem', '', FPost[i].States);
        bg := ItemGroundColor(st, FPost[i].States);
        if itemPre then
        begin
          BeginCall(FPost[i].Cell);
          try
            SeedCanvas(ACanvas, st, bg);
            dd := CustomDrawItem(ACanvas, FPost[i].Item, ToCanvas(FPost[i].Cell),
              FPost[i].OdState, cdPrePaint);
            if dd then ReadTweak(ACanvas, st, bg, FPost[i].Tweak)
            else FPost[i].Tweak.Skip := True;
          finally
            ACanvas.RestoreHandleState;
          end;
        end;
        if FPost[i].Tweak.Skip or (FViewStyle <> lvsReport) then Continue;
        { Every column starts from the item's own font and ink (VCL: an item's Font.Color
          colours its sub items too). The item's fill is RenderPostItem's: whole, or column
          by column when a sub item's handler painted that column itself. }
        colTw := FPost[i].Tweak;
        colTw.BgSet := False;
        any := colTw.InkSet or colTw.FontSet;
        if any or subPre then
        begin
          SetLength(FPost[i].Cols, nCols);
          for c := 0 to nCols - 1 do FPost[i].Cols[c] := colTw;
        end;
        if not subPre then Continue;
        stItem := st;
        ApplyTweak(stItem, FPost[i].Tweak);
        if FPost[i].Tweak.BgSet then bgItem := FPost[i].Tweak.Bg else bgItem := bg;
        { Column 0 is the item's, as in VCL; the sub items are the columns after it. }
        for c := 1 to nCols - 1 do
        begin
          r := ColumnCellRect(c, FPost[i].Cell);
          if (r.Right <= r.Left) or (r.Bottom <= r.Top) then Continue;
          BeginCall(r);
          try
            SeedCanvas(ACanvas, stItem, bgItem);
            dd := CustomDrawSubItem(ACanvas, FPost[i].Item, c, ToCanvas(r),
              FPost[i].OdState, cdPrePaint);
            if dd then ReadTweak(ACanvas, stItem, bgItem, FPost[i].Cols[c])
            else FPost[i].Cols[c].Skip := True;
          finally
            ACanvas.RestoreHandleState;
          end;
        end;
      end;

      { 3. one layer for everything the handlers left to the control. It starts from what
        the canvas shows where the canvas can give it back (LvBeginLayer), so the items'
        text is drawn on its real ground, as in the one-pass paint. }
      P := TTyPainter.Create;
      back := nil;
      try
        back := LvBeginLayer(P, ACanvas, ARect, APPI, RtlLayout);
        P.Bitmap.ClipRect := P.Dev(freeR);
        for i := 0 to FPostCount - 1 do
          RenderPostItem(P, FPost[i]);
        if (FViewStyle = lvsReport) and FGridLines and not UseGroupedLayout then
          RenderGridLines(P, M, AFrame);
        if not late then
        begin
          RenderFrameLast(P, clientBox, AFrame, AGround);
          FreeAndNil(AGround);
        end;
        P.EndPaint;
      finally
        P.Free;
        back.Free;
      end;

      { 4. owner draw, then the post-paint handlers }
      itemPost := IsCustomDrawn(dtItem, cdPostPaint);
      subPost := (FViewStyle = lvsReport) and IsCustomDrawn(dtSubItem, cdPostPaint);
      for i := 0 to FPostCount - 1 do
      begin
        if FPost[i].Owner then
        begin
          BeginCall(FPost[i].Cell);
          try
            SeedCanvas(ACanvas, PartStyle('TyListViewItem', '', FPost[i].States),
              ItemGroundColor(PartStyle('TyListViewItem', '', FPost[i].States), FPost[i].States));
            DrawItem(ACanvas, FPost[i].Item, ToCanvas(FPost[i].Cell),
              FPost[i].OdState + [odBackgroundPainted]);
          finally
            ACanvas.RestoreHandleState;
          end;
          Continue;
        end;
        { VCL asks for an item's post-paint only when its pre-paint let the control paint }
        if FPost[i].Tweak.Skip then Continue;
        if itemPost then
        begin
          BeginCall(FPost[i].Cell);
          try
            st := PartStyle('TyListViewItem', '', FPost[i].States);
            SeedCanvas(ACanvas, st, ItemGroundColor(st, FPost[i].States));
            CustomDrawItem(ACanvas, FPost[i].Item, ToCanvas(FPost[i].Cell),
              FPost[i].OdState, cdPostPaint);
          finally
            ACanvas.RestoreHandleState;
          end;
        end;
        if subPost then
          for c := 1 to nCols - 1 do
          begin
            if (c < Length(FPost[i].Cols)) and FPost[i].Cols[c].Skip then Continue;
            r := ColumnCellRect(c, FPost[i].Cell);
            if (r.Right <= r.Left) or (r.Bottom <= r.Top) then Continue;
            BeginCall(r);
            try
              st := PartStyle('TyListViewItem', '', FPost[i].States);
              SeedCanvas(ACanvas, st, ItemGroundColor(st, FPost[i].States));
              CustomDrawSubItem(ACanvas, FPost[i].Item, c, ToCanvas(r),
                FPost[i].OdState, cdPostPaint);
            finally
              ACanvas.RestoreHandleState;
            end;
          end;
      end;

      { 5. the item area, after every item }
      if IsCustomDrawn(dtControl, cdPostPaint) then
      begin
        BeginCall(freeR);
        try
          SeedCanvas(ACanvas, AFrame, AFrame.Background.Color);
          CustomDraw(ACanvas, ToCanvas(freeR), cdPostPaint);
        finally
          ACanvas.RestoreHandleState;
        end;
      end;
    end;

    { The frame, over whatever the handlers drew -- unless the second layer drew it, being
      the last thing to paint. }
    if late or not (defaultAll and shows) then
    begin
      P := TTyPainter.Create;
      back := nil;
      try
        back := LvBeginLayer(P, ACanvas, ARect, APPI, RtlLayout);
        RenderFrameLast(P, clientBox, AFrame, AGround);
        P.EndPaint;
      finally
        P.Free;
        back.Free;
      end;
    end;
  finally
    AGround.Free;
    ACanvas.Font.Assign(savedFont);
    ACanvas.Brush.Assign(savedBrush);
    ACanvas.Pen.Assign(savedPen);
    savedFont.Free;
    savedBrush.Free;
    savedPen.Free;
    for i := 0 to FPostCount - 1 do FPost[i].Cols := nil;
    FPostCount := 0;
    FPaintOrigin := Point(0, 0);
    FPaintSize := Point(0, 0);
    FPaintPPI := 0;
  end;
end;

procedure TTyCustomListView.DefaultDrawItem(ACanvas: TCanvas; AIndex: Integer; ARect: TRect;
  AState: TOwnerDrawState);
var
  P: TTyPainter;
  states: TTyStateSet;
  st: TTyStyleSet;
  bandR, cell, client: TRect;
  vw, ppi: Integer;
  back, cut: TBGRABitmap;
  corners: TTyCorners;
  behind: Boolean;
begin
  if (ACanvas = nil) or (AIndex < 0) or (AIndex >= GetItemCount) then Exit;
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  states := StatesOfOwnerDraw(AIndex, AState);
  st := PartStyle('TyListViewItem', '', states);
  if odBackgroundPainted in AState then Exclude(st.Present, tpBackground);
  ppi := FPaintPPI;
  if ppi <= 0 then ppi := Font.PixelsPerInch;
  { The layer spans the whole width of the item area across ARect's rows: the report view
    places its columns by the header (client x), so the layer's x must BE client x; only
    the rows move. ARect is in canvas coordinates -- FPaintOrigin is where the paint in
    progress put the client's (0,0). }
  vw := CurrentMetrics.ViewportW;
  if vw <= 0 then Exit;
  bandR := Rect(FPaintOrigin.X, ARect.Top, FPaintOrigin.X + vw, ARect.Bottom);
  cell := Rect(ARect.Left - FPaintOrigin.X, 0, ARect.Right - FPaintOrigin.X, ARect.Bottom - ARect.Top);
  P := TTyPainter.Create;
  back := nil;
  try
    { On what the canvas shows, where it can be read back: the text then lands on its real
      ground, as in the one-pass paint (see LvCanReadBack); the frame's last layer cuts the
      corners after it. On an empty layer this item is cut by the arc here: the canvas's
      corners are cut already, and only what this layer adds must not poke out of them. }
    back := LvBeginLayer(P, ACanvas, bandR, ppi, RtlLayout);
    P.Bitmap.ClipRect := P.Dev(Rect(Max(cell.Left, 0), 0, Min(cell.Right, vw), cell.Bottom));
    RenderItem(P, AIndex, cell, st, states);
    if back = nil then
    begin
      { the client rect in this band's coordinates: its corners where the frame's are }
      if FPaintSize.X > 0 then
        client := Rect(0, FPaintOrigin.Y - ARect.Top, FPaintSize.X,
          FPaintOrigin.Y - ARect.Top + FPaintSize.Y)
      else
        client := Rect(0, -ARect.Top, ClientWidth, ClientHeight - ARect.Top);
      LvFrameCorners(CurrentStyle, corners, behind);
      P.Bitmap.ClipRect := P.Dev(Rect(0, 0, vw, cell.Bottom));
      cut := P.KeepCornerGround(client, corners);
      try
        if cut <> nil then
        begin
          cut.Fill(BGRAPixelTransparent);
          P.LayCornerGround(client, corners, cut, behind);
        end;
      finally
        cut.Free;
      end;
    end;
    P.EndPaint;
  finally
    P.Free;
    back.Free;
  end;
end;

procedure TTyCustomListView.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  ground: TBGRABitmap;
  P: TTyPainter;
  S, rowStyle: TTyStyleSet;
  m: TTyListMetrics;
  cnt, first, last, pos, item, w, h: Integer;
  cell, clientBox, saved: TRect;
  states: TTyStateSet;
  collect, readBack, behind: Boolean;
  corners: TTyCorners;
begin
  if FRefreshing then Exit;
  { During a batch SyncArrays refreshes the group map before sizing the bars. }
  if not BatchActive and (FGroups.UpdateCount = 0) then UpdateScrollBars;
  SyncArrays;

  { #412: custom / owner draw -- the items are collected here and painted by
    DispatchCustomDraw once the layer is on the canvas. }
  collect := CustomDrawActive;
  FPostCount := 0;
  FCollecting := collect;
  P := TTyPainter.Create;
  try
    { The painter's alignment lever: it resolves every alignment passed below from a
      reading-order one to a physical one, which is what moves the TEXT inside the boxes.
      The boxes themselves are moved by the axis and the metrics' own direction flag. }
    P.BeginPaint(ACanvas, ARect, APPI, RtlLayout);
    w := ARect.Right - ARect.Left;
    h := ARect.Bottom - ARect.Top;
    clientBox := Rect(0, 0, w, h);
    S := CurrentStyle;
    ground := DrawFrameUnderContent(P, clientBox, S);

    m := CurrentMetrics;
    cnt := GetItemCount;

    { Clip the item region (below the header, inside the scrollbars). }
    saved := P.Bitmap.ClipRect;
    P.Bitmap.ClipRect := P.Dev(Rect(0, m.HeaderH, m.ViewportW, m.ViewportH));   // layer px (#83)

    if UseGroupedLayout then
      RenderGrouped(P, m)
    else
    begin
      if TyListVisibleRange(cnt, m, FOffsetX, FOffsetY, first, last) then
        for pos := first to last do
        begin
          item := DisplayToItem(pos);   { display pos -> item index }
          if item < 0 then Continue;
          cell := TyListItemRect(pos, cnt, m, FOffsetX, FOffsetY);
          states := StatesFor(item);
          if collect then
            CollectPost(item, cell, states)
          else
          begin
            rowStyle := PartStyle('TyListViewItem', '', states);
            RenderItem(P, item, cell, rowStyle, states);
          end;
        end;

      { With custom draw the rules go on the second layer, over the items' fills. }
      if (FViewStyle = lvsReport) and FGridLines and not collect then
        RenderGridLines(P, m, S);
    end;

    P.Bitmap.ClipRect := saved;

    if (FViewStyle = lvsReport) and (m.HeaderH > 0) then
      RenderHeader(P, m, S);

    if FMarquee and not collect then
      RenderMarquee(P, S);

    { The header band runs to the control's edges, so the frame goes back over it. With
      custom draw the items come later (DispatchCustomDraw), and the frame has to go over
      THEM, as it goes over them here: so this pass leaves out the border and the focus
      ring, and leaves the arc of the corners to the last layer too when that layer starts
      from the canvas (then it can cut the corners exactly once, after everything, as here);
      otherwise it cuts them now and the later layers cut only what they add. }
    if not collect then
      DrawFrameOverContent(P, clientBox, S, ground)
    else
    begin
      readBack := LvCanReadBack(ACanvas);
      if not readBack then
      begin
        LvFrameCorners(S, corners, behind);
        P.LayCornerGround(clientBox, corners, ground, behind);
        FreeAndNil(ground);
      end;
    end;

    P.EndPaint;
  finally
    P.Free;
    FCollecting := False;
  end;
  if collect then
    DispatchCustomDraw(ACanvas, ARect, APPI, m, S, ground);   { frees ground }
end;

procedure TTyCustomListView.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomListView.Resize;
begin
  inherited Resize;
  { Rule 4: a resize moves cells. Commit + close the editor first. Rule 2: the base
    constructor calls Resize before FEditor exists, so EndEdit's own nil-guard covers that.
    Only a real resize, though: LCL calls Resize on every layout pass, and showing the
    editor starts one, so closing on every call shut each rename the moment it opened (#54). }
  if (Width <> FResizeW) or (Height <> FResizeH) then
  begin
    FResizeW := Width;
    FResizeH := Height;
    EndEdit(True);
  end;
  if not BatchActive then UpdateScrollBars;
  if not (csLoading in ComponentState) then
    FHeader.Columns.SpringTo(UnscaleI(ClientWidth), FSpringW);   // #155
  if not BatchActive then ApplyHeaderAutoSize;   // #125
end;

{ ---------------------------------------------------------------------------
  Mouse
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.ItemMouseSelect(AItem: Integer; Shift: TShiftState);
var
  before: TTyIntArray;
begin
  EnsureSelectedLen;
  if not FMultiSelect then
  begin
    SetSingleSelection(AItem);   { asks CanChange and fires the delta itself }
    Exit;
  end;
  if ssShift in Shift then
  begin
    if not CanChange(AItem, ctState) then Exit;
    before := SnapshotSelection;
    SelectRangeByDisplay(FAnchor, AItem);   { anchor stays; range via display order }
    FItemIndex := AItem;
    Invalidate;
    DoChange(AItem, ctState);
    { The range replaces the previous one wholesale, so the rows that fell out of it are
      reported as deselected -- which is exactly what a Shift-drag looks like to the user. }
    FireSelectionDelta(before);
  end
  else if ssCtrl in Shift then
  begin
    if not CanChange(AItem, ctState) then Exit;
    before := SnapshotSelection;
    if AItem < Length(FSelected) then
      FSelected[AItem] := not FSelected[AItem];
    FItemIndex := AItem;
    FAnchor := AItem;
    Invalidate;
    DoChange(AItem, ctState);
    { Ctrl+click on an already-selected row REMOVES it: the delta reports ASelected=False,
      which the old one-argument event could not express at all. }
    FireSelectionDelta(before);
  end
  else if IsSelectedItem(AItem) and (SelCount > 1) then
  begin
    { #253: one of several selected rows. Making it the only one here, on the press, left
      a drag that begins with this press one row to carry -- so the selection stays, the row
      takes the focus, and PressReleased makes it the only one if this was a click. Nothing
      is selected or unselected yet, so nothing is asked (OnChanging) or told. }
    FItemIndex := AItem;
    FPressItem := AItem;
    FPressSel := Copy(FSelected);
  end
  else
    SetSingleSelection(AItem);
end;

procedure TTyCustomListView.PressReleased(X, Y: Integer);
var
  item, i: Integer;
begin
  item := FPressItem;
  FPressItem := -1;
  { A click is a release on the row that was pressed ... }
  if (item < 0) or (GetItemAt(X, Y) <> item) then Exit;
  { ... with the selection still what the press left. A key, SelectAll, Selected[], rows that
    came or went: whatever changed it in between is newer than the click and stays. }
  if Length(FSelected) <> Length(FPressSel) then Exit;
  for i := 0 to High(FSelected) do
    if FSelected[i] <> FPressSel[i] then Exit;
  SetSingleSelection(item);   { asks OnChanging and reports, as the press used to }
end;

procedure TTyCustomListView.WMLButtonUp(var Message: TLMLButtonUp);
var
  p: TPoint;
begin
  { #253: before LCL's handling, not in MouseUp. LCL lets go of the mouse capture first --
    which reaches CaptureChanged and would call the click off -- and raises OnClick before
    MouseUp, and a handler there has always found the clicked row the only selected one. }
  p := GetMousePosFromMessage(Message.Pos);
  PressReleased(p.X, p.Y);
  inherited;
end;

procedure TTyCustomListView.DoStartDrag(var DragObject: TDragObject);
begin
  FPressItem := -1;   { #253: the press was the start of a drag, which carries the selection }
  inherited DoStartDrag(DragObject);
end;

procedure TTyCustomListView.CaptureChanged;
begin
  inherited CaptureChanged;
  { #253: the capture taken away with the button down -- another window, a modal dialog, a
    drag session the host began with the system. The button-up may never come, or come
    later and elsewhere; it is not this press's click. }
  FPressItem := -1;
end;

procedure TTyCustomListView.ApplyMarquee;
var
  box, cell: TRect;
  hits: TTyIntArray;
  before: TTyIntArray;
  m: TTyListMetrics;
  i, it, t, gFirst, gLast, g, iFirst, iLast, k, lastItem: Integer;
begin
  { A rubber-band sweep rewrites the whole selection on every mouse move, so it is a bulk
    change (-1) and the veto has to be honoured per move -- otherwise a host that refused
    the first move would silently get the rest. }
  if not CanChange(-1, ctState) then Exit;
  before := SnapshotSelection;
  box.Left := FMarqueeStart.X; box.Right := FMarqueeCur.X;
  box.Top := FMarqueeStart.Y; box.Bottom := FMarqueeCur.Y;
  if box.Left > box.Right then begin t := box.Left; box.Left := box.Right; box.Right := t; end;
  if box.Top > box.Bottom then begin t := box.Top; box.Top := box.Bottom; box.Bottom := t; end;
  m := CurrentMetrics;

  if UseGroupedLayout then
  begin
    { Grouped marquee walks only the ON-SCREEN items (visible group range x each group's
      visible item window), testing each cell (from the single geometry source) against the
      box. Selection stays keyed by item index; the last hit in display order takes focus,
      matching the flat path. }
    EnsureSelectedLen;
    ClearAllBits;
    lastItem := -1;
    if TyListGroupVisibleRange(FGroupMap, m, FOffsetY, gFirst, gLast) then
      for g := gFirst to gLast do
      begin
        if FGroupMap.Groups[g].Collapsed then Continue;
        if not GroupVisibleItemRange(g, m, iFirst, iLast) then Continue;
        for k := iFirst to iLast do
        begin
          cell := TyListGroupItemRect(FGroupMap, g, k, m, GroupHeaderHeightPx, FOffsetX, FOffsetY);
          if (cell.Left <= box.Right) and (cell.Right >= box.Left) and
             (cell.Top <= box.Bottom) and (cell.Bottom >= box.Top) then   { inclusive touch }
          begin
            it := DisplayToItem(FGroupMap.FirstVisible[g] + k);   { (g,k)->display->item }
            if (it >= 0) and (it < Length(FSelected)) then
            begin
              FSelected[it] := True;
              lastItem := it;
            end;
          end;
        end;
      end;
    if lastItem >= 0 then
      FItemIndex := lastItem;
    DoChange(-1, ctState);
    FireSelectionDelta(before);
    Exit;
  end;

  hits := TyListMarqueeHits(box, GetItemCount, m, FOffsetX, FOffsetY);   { display positions }
  EnsureSelectedLen;
  ClearAllBits;
  for i := 0 to High(hits) do
  begin
    it := DisplayToItem(hits[i]);   { display pos -> item index }
    if (it >= 0) and (it < Length(FSelected)) then
      FSelected[it] := True;
  end;
  if Length(hits) > 0 then
    FItemIndex := DisplayToItem(hits[High(hits)]);
  DoChange(-1, ctState);
  FireSelectionDelta(before);
end;

procedure TTyCustomListView.EndInteractions;
begin
  if FResizing or FMarquee then
  begin
    FResizing := False;
    FMarquee := False;
    MouseCapture := False;
    { The next MouseMove re-decides; MouseLeave restores if the pointer went away. }
    Invalidate;
  end;
end;

procedure TTyCustomListView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  m: TTyListMetrics;
  cnt, pos, item, dividerCol, clickCol, g, idx: Integer;
  col: TTyColumn;
begin
  { #253: a press of any button ends what the one before it put off. }
  FPressItem := -1;
  FPressPos := Point(X, Y);
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  { #165: a right-click puts the selection on the item under the pointer when it is not
    selected already -- the item a context menu is about, as in Explorer and LCL's list
    view; on a selected one it keeps the selection. }
  if Button = mbRight then
  begin
    try
      if TabStop and CanFocus then SetFocus;
    except
    end;
    { #414: a right press on a column header is OnColumnRightClick's, when the button comes
      up on the same section (MouseUp), as a header's NM_RCLICK. }
    FHeaderRPressed := -1;
    if (FViewStyle = lvsReport) and (CurrentMetrics.HeaderH > 0) and (Y >= 0)
       and (Y < CurrentMetrics.HeaderH) then
    begin
      FHeaderRPressed := FHeader.Columns.ColumnFromPosition(X, ColumnAxis);
      Exit;
    end;
    item := GetItemAt(X, Y);
    if (item >= 0) and not IsSelectedItem(item) and not (lisDisabled in GetItemState(item))
      and not ((FViewStyle = lvsReport) and (CurrentMetrics.HeaderH > 0) and (Y < CurrentMetrics.HeaderH)) then
      ItemMouseSelect(item, []);
    Exit;
  end;
  if Button <> mbLeft then Exit;
  try
    if TabStop and CanFocus then SetFocus;   { #143: a click focuses only a tab stop, as TTyCustomControl.MouseDown does }
  except
    { headless / test environments may reject focus }
  end;

  SyncArrays;
  m := CurrentMetrics;
  cnt := GetItemCount;
  FPressHit := GetHitPart(X, Y);

  { Header band (report mode). }
  if (FViewStyle = lvsReport) and (m.HeaderH > 0) and (Y < m.HeaderH) then
  begin
    { Device X against -FOffsetX — the origin the header cells are painted from
      (see GetHitPart). }
    dividerCol := NoColumn;
    if hoColumnResize in FHeader.Options then
      dividerCol := FHeader.Columns.DetermineSplitterIndex(X, ColumnAxis);
    if dividerCol <> NoColumn then
    begin
      { Double-click on a divider fits the column to its content, as in Explorer. }
      if ssDouble in Shift then
      begin
        AutoFitColumn(dividerCol);
        Exit;
      end;
      FResizing := True;
      FResizeCol := dividerCol;
      FResizeStartX := X;
      FResizeStartW := (FHeader.Columns.Items[dividerCol] as TTyColumn).Width;
      { A press with no prior MouseMove (a tap, a synthetic click) still shows the grab
        cursor for the duration of the drag; MouseMove exits early while FResizing. }
      SetDividerCursor(True);
      if HandleAllocated then MouseCapture := True;   { headless: no handle to capture with — same guard TTyTreeView already carries }
      Exit;
    end;
    { #155: a header click is a press and a release on the same section with no column
      dragged on the way (MouseUp) -- as LVN_COLUMNCLICK. It fired on the press, which left
      no room for hoDrag. }
    clickCol := FHeader.Columns.ColumnFromPosition(X, ColumnAxis);
    if clickCol <> NoColumn then
    begin
      FHeaderPressed := clickCol;
      FColDragging := False;
      FColDragStartX := X;
      if HandleAllocated then MouseCapture := True;
      Invalidate;
    end;
    Exit;
  end;

  { Grouped item area: same selection / check / marquee behaviour, but the hit and the header
    toggle go through the group map. }
  if UseGroupedLayout then
  begin
    if TyListGroupHitTest(FGroupMap, Point(X, Y), m, GroupHeaderHeightPx,
         FOffsetX, FOffsetY, g, idx) then
    begin
      if idx < 0 then
      begin
        { Group header band: toggle collapse (rebuilds order + map, fires OnGroupCollapsed). }
        ToggleGroupCollapsed(g);
        Exit;
      end;
      item := DisplayToItem(TyListGroupDisplayPos(FGroupMap, g, idx));  { (g,idx)->display->item }
      if (item >= 0) and (lisDisabled in GetItemState(item)) then Exit;   { #165 }
      if item >= 0 then
      begin
        if FPressHit = lhpCheck then
        begin
          SetChecked(item, not GetChecked(item));   { item index; fires OnItemChecked + Invalidate }
          Exit;
        end;
        ItemMouseSelect(item, Shift);
      end;
    end
    else
    begin
      if not (ssCtrl in Shift) then
        ClearSelection;
      if FMultiSelect then
      begin
        FMarquee := True;
        FMarqueeStart := Point(X, Y);
        FMarqueeCur := Point(X, Y);
        if HandleAllocated then MouseCapture := True;   { headless: no handle to capture with — same guard TTyTreeView already carries }
      end;
    end;
    Exit;
  end;

  { Item area. }
  pos := TyListItemAt(Point(X, Y), cnt, m, FOffsetX, FOffsetY);   { -> display pos }
  if pos >= 0 then
  begin
    item := DisplayToItem(pos);   { display pos -> item index }
    if (item >= 0) and (lisDisabled in GetItemState(item)) then Exit;   { #165 }
    if item >= 0 then
    begin
      if FPressHit = lhpCheck then
      begin
        { A click on the box toggles the check and returns WITHOUT touching the selection or
          the focus — straight Exit, never into the selection logic. }
        SetChecked(item, not GetChecked(item));   { item index; fires OnItemChecked + Invalidate }
        Exit;
      end;
      ItemMouseSelect(item, Shift);
    end;
  end
  else
  begin
    { Empty space: clear (unless Ctrl-extending) and, in multi-select, start a marquee. }
    if not (ssCtrl in Shift) then
      ClearSelection;
    if FMultiSelect then
    begin
      FMarquee := True;
      FMarqueeStart := Point(X, Y);
      FMarqueeCur := Point(X, Y);
      if HandleAllocated then MouseCapture := True;   { headless: no handle to capture with — same guard TTyTreeView already carries }
    end;
  end;
end;

{ Width of AText in DEVICE px, using the same font configuration DrawText would. ABmp is a
  scratch 1x1 bitmap the caller owns -- BGRA text measurement wants a bitmap but not a canvas,
  so this works with no window. }
function TTyCustomListView.MeasureTextW(ABmp: TBGRABitmap; const AText: string;
  const AStyle: TTyStyleSet): Integer;
begin
  if AText = '' then Exit(0);
  TyConfigureTextFont(ABmp, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
    Font.PixelsPerInch);
  Result := ABmp.TextSize(AText).cx;
end;

{ Fit a column to its content: the header caption and the cell text of the first
  TyLvAutoFitSample display rows. The extras mirror what the two renderers actually add --
  TyLvTextMargin on each side, the main column's small icon, and the sort glyph (reserved
  whether or not this column is currently sorted, so the width does not jump when it is).

  Measuring EVERY row is what Explorer does, but BGRA text measurement is far too slow for a
  100k-row virtual list, so the sample is capped. For any list that fits the cap -- which is
  every ordinary one -- the fit is exact. }
procedure TTyCustomListView.AutoFitColumn(AColumn: Integer);
const
  TyLvAutoFitSample = 500;
var
  col: TTyColumn;
  bmp: TBGRABitmap;
  rowS, hdrS: TTyStyleSet;
  cnt, sample, i, item, w, bestDev, iconDev: Integer;
begin
  if FHeader = nil then Exit;
  if (AColumn < 0) or (AColumn >= FHeader.Columns.Count) then Exit;
  col := FHeader.Columns.Items[AColumn] as TTyColumn;
  if not (coResizable in col.Options) then Exit;

  SyncArrays;
  { Measure with the SAME styles the paint uses, or the fitted width misses the drawn text. }
  rowS := PartStyle('TyListViewItem', '', []);
  hdrS := PartStyle('TyListViewHeaderSection', '', []);

  iconDev := 0;
  if (AColumn = FHeader.MainColumn) and (FSmallImages <> nil) then
    iconDev := ScaleI(StyleMetric('--listview-small-icon-size', TyLvSmallIcon))
      + ScaleI(StyleMetric('--listview-icon-gap', TyLvIconGap));
  { #413: the state image's slot is every item's while the list has state images }
  if (AColumn = FHeader.MainColumn) and (FStateImages <> nil) then
    Inc(iconDev, StateIconPx + ScaleI(StyleMetric('--listview-icon-gap', TyLvIconGap)));

  bmp := TBGRABitmap.Create(1, 1);
  try
    bestDev := MeasureTextW(bmp, col.Text, hdrS);
    if hoShowSortGlyphs in FHeader.Options then
      Inc(bestDev, ScaleI(10));

    cnt := GetItemCount;
    sample := Min(cnt, TyLvAutoFitSample);
    for i := 0 to sample - 1 do
    begin
      item := DisplayToItem(i);          { display pos -> item index }
      if item < 0 then Continue;
      w := MeasureTextW(bmp, GetItemText(item, AColumn), rowS) + iconDev;
      if AColumn = FHeader.MainColumn then Inc(w, IndentPx(item));   { #414 }
      if w > bestDev then bestDev := w;
    end;
  finally
    bmp.Free;
  end;

  { Width is LOGICAL; the setter clamps to the column's Min/MaxWidth. }
  col.Width := UnscaleI(bestDev) + 2 * StyleMetric('--listview-text-margin', TyLvTextMargin);
  UpdateScrollBars;
  Invalidate;
end;

{ Show the horizontal-split cursor while the pointer can grab a column divider. The
  predicate is GetHitPart, the SAME one MouseDown uses to start a resize, so what the
  cursor promises and what a click does cannot drift apart. }
procedure TTyCustomListView.SetDividerCursor(AOn: Boolean);
begin
  if AOn = FCursorOverridden then Exit;
  if AOn then
  begin
    FSavedCursor := Cursor;
    Cursor := crHSplit;
  end
  else
    Cursor := FSavedCursor;
  FCursorOverridden := AOn;
end;

procedure TTyCustomListView.UpdateHoverCursor(X, Y: Integer);
begin
  SetDividerCursor(GetHitPart(X, Y) = lhpDivider);
end;

procedure TTyCustomListView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  m: TTyListMetrics;
  newW, pos, newHot: Integer;
begin
  inherited MouseMove(Shift, X, Y);

  { #253: a press that has travelled the drag threshold is a drag, whoever runs it. A host
    that begins a drag of its own (from OnMouseMove, a native drag session) never says so,
    and the selection it carries must not collapse under it when the button comes up. A
    move with no button held: the button-up went to another window (#147). }
  if (FPressItem >= 0) and (not (ssLeft in Shift)
    or (Abs(X - FPressPos.X) >= Mouse.DragThreshold)
    or (Abs(Y - FPressPos.Y) >= Mouse.DragThreshold)) then
    FPressItem := -1;

  if FResizing then
  begin
    { A stolen MouseUp would otherwise leave us dragging forever. }
    if not (ssLeft in Shift) then begin EndInteractions; Exit; end;
    { A drag AWAY from the reading start widens the column, and the grip is the column's
      trailing edge -- so the sign flips with the direction. This one is not inside any
      *Rect function, which is why it is the classic silent half-mirror: the screenshot is
      perfect and the column grows the wrong way the moment anyone drags it. }
    if RtlLayout then
      newW := FResizeStartW + UnscaleI(FResizeStartX - X)   { device delta -> logical }
    else
      newW := FResizeStartW + UnscaleI(X - FResizeStartX);
    (FHeader.Columns.Items[FResizeCol] as TTyColumn).Width := newW;   { clamps internally }
    UpdateScrollBars;
    Invalidate;
    Exit;
  end;

  if FMarquee then
  begin
    if not (ssLeft in Shift) then begin EndInteractions; Exit; end;
    FMarqueeCur := Point(X, Y);
    ApplyMarquee;
    Invalidate;
    Exit;
  end;

  { #155: a pressed section dragged past the threshold is a column move, when hoDrag and the
    column's coDraggable allow it. }
  if (FHeaderPressed >= 0) and (ssLeft in Shift) and not FColDragging
    and (Abs(X - FColDragStartX) > ScaleI(4)) and (hoDrag in FHeader.Options)
    and (coDraggable in (FHeader.Columns.Items[FHeaderPressed] as TTyColumn).Options) then
  begin
    FColDragging := True;
    Invalidate;
  end;
  { #155: hoHotTrack lights the header section under the pointer. }
  if hoHotTrack in FHeader.Options then
  begin
    m := CurrentMetrics;
    if (FViewStyle = lvsReport) and (m.HeaderH > 0) and (Y >= 0) and (Y < m.HeaderH) then
      newHot := FHeader.Columns.ColumnFromPosition(X, ColumnAxis)
    else
      newHot := -1;
    if newHot <> FHeaderHot then
    begin
      FHeaderHot := newHot;
      Invalidate;
    end;
  end;

  UpdateHoverCursor(X, Y);

  if FHotTrack then
  begin
    { #165: GetItemAt, which knows the group layout -- the flat hit test lit the wrong row there. }
    newHot := GetItemAt(X, Y);
    if newHot <> FHot then
    begin
      FHot := newHot;
      Invalidate;
    end;
  end;
  {$IF LCL_FULLVERSION < 4000000}
  { #414: each item has its own hint (CMHintShow), and LCL 4 asks again by itself when the
    pointer leaves the cell the last answer named. Before 4.0 it asks again only on reaching
    another CONTROL: start the hint over when the pointer reaches another item. }
  if ShowHint and (Application <> nil) and HasItemHints then
  begin
    newHot := GetItemAt(X, Y);
    if newHot <> FHintItem then
    begin
      FHintItem := newHot;
      Application.ActivateHint(Mouse.CursorPos);
    end;
  end;
  {$ENDIF}
end;

procedure TTyCustomListView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  m: TTyListMetrics;
  upCol, target: Integer;
  col: TTyColumn;
begin
  { #253: before OnMouseUp, which has always found the clicked row the only selected one.
    From a window message WMLButtonUp has done it already; this is a MouseUp called directly. }
  if Button = mbLeft then PressReleased(X, Y);
  inherited MouseUp(Button, Shift, X, Y);
  { #414: a right click on a column header -- pressed and released on the same section. }
  if Button = mbRight then
  begin
    upCol := FHeaderRPressed;
    FHeaderRPressed := -1;
    if (upCol >= 0) and (FViewStyle = lvsReport) and (Y >= 0) and (Y < CurrentMetrics.HeaderH)
       and (FHeader.Columns.ColumnFromPosition(X, ColumnAxis) = upCol)
       and Assigned(FOnColumnRightClick) then
      FOnColumnRightClick(Self, upCol, Point(X, Y));
  end;
  if (Button = mbLeft) and (FHeaderPressed >= 0) then
  begin
    col := FHeader.Columns.Items[FHeaderPressed] as TTyColumn;
    upCol := FHeader.Columns.ColumnFromPosition(X, ColumnAxis);
    if FColDragging then
    begin
      { #155: the column goes where it was dropped. }
      if upCol <> NoColumn then
        target := (FHeader.Columns.Items[upCol] as TTyColumn).Position
      else if X > 0 then
        target := FHeader.Columns.Count - 1
      else
        target := 0;
      if target <> Integer(col.Position) then
        FHeader.Columns.AdjustPosition(col, target);
    end
    else
    begin
      m := CurrentMetrics;
      if (upCol = FHeaderPressed) and (Y >= 0) and (Y < m.HeaderH)
        and (coAllowClick in col.Options) then
      begin
        { #155: coAllowClick gates the click, and the sort is AutoSort's and the header's
          hoHeaderClickAutoSort's both -- the header option was ignored. }
        if Assigned(FOnColumnClick) then FOnColumnClick(Self, upCol);
        if FAutoSort and (hoHeaderClickAutoSort in FHeader.Options) then
        begin
          if FSortColumn = upCol then
          begin
            if FSortDirection = sdAscending then FSortDirection := sdDescending
            else FSortDirection := sdAscending;
          end
          else
          begin
            FSortColumn := upCol;
            FSortDirection := sdAscending;
          end;
          FHeader.SortColumn := FSortColumn;       // #125: in step before the header notifies
          FHeader.SortDirection := FSortDirection;
          Sort;
        end;
      end;
    end;
    FHeaderPressed := -1;
    FColDragging := False;
    if HandleAllocated then MouseCapture := False;
    Invalidate;
  end;
  if FResizing then
  begin
    FResizing := False;
    MouseCapture := False;
    UpdateScrollBars;
    Invalidate;
  end;
  if FMarquee then
  begin
    FMarquee := False;
    MouseCapture := False;
    Invalidate;
  end;
end;

procedure TTyCustomListView.NoteHostHover(AHovered: Boolean);
begin
  { **两条都要告诉**——转发只写一半是本库反复出过的那种故障。
    两条都从构造函数起就存在，nil 判断是防御。 }
  if FVScroll <> nil then FVScroll.SetHostHovered(AHovered);
  if FHScroll <> nil then FHScroll.SetHostHovered(AHovered);
end;

procedure TTyCustomListView.MouseEnter;
begin
  { 必须 inherited：吞掉 LCL 那层的 hover 状态是本库出过好几次的故障。 }
  inherited MouseEnter;
  NoteHostHover(True);
end;

procedure TTyCustomListView.MouseLeave;
begin
  inherited MouseLeave;
  { 只是起倒计时，不当场隐藏：指针从正文挪到条上时这里也会走一趟。 }
  NoteHostHover(False);
  SetDividerCursor(False);
  if FHeaderHot <> -1 then
  begin
    FHeaderHot := -1;
    Invalidate;
  end;
  if FHot <> -1 then
  begin
    FHot := -1;
    Invalidate;
  end;
end;

procedure TTyCustomListView.DblClick;
begin
  inherited DblClick;
  { DblClick carries no coordinates, so lean on what the press landed on. Without this a
    double-click in the header band -- including the auto-fit gesture -- activates whatever
    item happens to be focused. }
  if not (FPressHit in [lhpIcon, lhpLabel, lhpStateIcon]) then Exit;
  if FItemIndex >= 0 then DoItemActivate(FItemIndex);
end;

{ ---------------------------------------------------------------------------
  Keyboard
  --------------------------------------------------------------------------- }

procedure TTyCustomListView.KeyDown(var Key: Word; Shift: TShiftState);
var
  m: TTyListMetrics;
  cnt, curPos, newPos, newItem: Integer;
  navKey: TTyListNavKey;
  mapped: Boolean;
  before: TTyIntArray;   { selection snapshot for the OnSelectItem delta }
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  { #253: Escape with the button down calls the click off. The key is not taken: it goes on
    to the form as it did. }
  if Key = VK_ESCAPE then FPressItem := -1;
  cnt := GetItemCount;
  if cnt = 0 then Exit;
  SyncArrays;
  m := CurrentMetrics;

  if (Key = VK_F2) and (Shift = []) and (FItemIndex >= 0) then
  begin
    { Rename on F2 only — no slow double-click, which would fight OnItemActivate's double-click.
      BeginEdit itself guards ReadOnly and the OnEditing veto. }
    BeginEdit(FItemIndex);   { item index }
    Key := 0;
    Exit;
  end;
  if (Key = VK_A) and (ssCtrl in Shift) and FMultiSelect then
  begin
    SelectAll;
    Key := 0;
    Exit;
  end;
  if (Key = VK_RETURN) and (FItemIndex >= 0) and ItemActivates(FItemIndex) then
  begin
    DoItemActivate(FItemIndex);
    Key := 0;
    Exit;
  end;
  if (Key = VK_SPACE) and (FItemIndex >= 0) then
  begin
    { Checkboxes on: Space toggles the focused row's CHECK; Ctrl+Space still toggles the
      SELECTION (multi-select). Checkboxes off: Space keeps the original selection toggle. }
    if FCheckboxes and not (ssCtrl in Shift) then
    begin
      SetChecked(FItemIndex, not GetChecked(FItemIndex));   { item index }
      Key := 0;
      Exit;
    end;
    if FMultiSelect then
    begin
      EnsureSelectedLen;
      if CanChange(FItemIndex, ctState) then
      begin
        before := SnapshotSelection;
        if FItemIndex < Length(FSelected) then
          FSelected[FItemIndex] := not FSelected[FItemIndex];
        FAnchor := FItemIndex;
        Invalidate;
        DoChange(FItemIndex, ctState);
        FireSelectionDelta(before);
      end;
      { Consumed either way: a vetoed Space must not fall through to type-ahead and start
        searching for a row whose caption begins with a blank. }
      Key := 0;
      Exit;
    end;
  end;

  { #165: a report has one column of items -- Left and Right scroll it sideways, as LCL's. }
  if (FViewStyle = lvsReport) and ((Key = VK_LEFT) or (Key = VK_RIGHT)) and (Shift = []) then
  begin
    if (FHScroll <> nil) and FHScroll.Visible then
    begin
      if Key = VK_LEFT then
        Dec(FOffsetX, ScaleI(TyLvSideStep))
      else
        Inc(FOffsetX, ScaleI(TyLvSideStep));
      if FOffsetX < 0 then FOffsetX := 0;
      UpdateScrollBars;   { re-clamps to the content range }
      Invalidate;
      Key := 0;
    end;
    Exit;
  end;
  mapped := True;
  case Key of
    VK_LEFT:  navKey := lnLeft;
    VK_RIGHT: navKey := lnRight;
    VK_UP:    navKey := lnUp;
    VK_DOWN:  navKey := lnDown;
    VK_HOME:  navKey := lnHome;
    VK_END:   navKey := lnEnd;
    VK_PRIOR: navKey := lnPageUp;
    VK_NEXT:  navKey := lnPageDown;
  else
    mapped := False;
  end;
  if not mapped then Exit;   { leave the key unconsumed }

  curPos := ItemToDisplay(FItemIndex);   { item index -> display pos (-1 if none) }
  if UseGroupedLayout then
    newPos := TyListGroupNavigate(FGroupMap, curPos, navKey, m)   { grouped 2-D nav }
  else
    newPos := TyListNavigate(curPos, cnt, navKey, m);
  Key := 0;
  if newPos < 0 then Exit;
  newItem := DisplayToItem(newPos);       { display pos -> item index }
  if newItem < 0 then Exit;

  if FMultiSelect and (ssShift in Shift) then
  begin
    if not CanChange(newItem, ctState) then Exit;   { vetoed: focus and view stay put }
    before := SnapshotSelection;
    SelectRangeByDisplay(FAnchor, newItem);
    FItemIndex := newItem;
    Invalidate;
    DoChange(newItem, ctState);
    FireSelectionDelta(before);
  end
  else
    SetSingleSelection(newItem);
  ScrollIntoView(newItem);
end;

procedure TTyCustomListView.UTF8KeyPress(var UTF8Key: TUTF8Char);
var
  cnt, startDisp, searchFrom, foundDisp, item: Integer;
begin
  inherited UTF8KeyPress(UTF8Key);
  if UTF8Key = '' then Exit;
  { ignore control chars (Enter, Tab, Esc …) }
  if (Length(UTF8Key) = 1) and (UTF8Key[1] < ' ') then Exit;
  cnt := GetItemCount;
  if cnt = 0 then Exit;
  SyncArrays;

  { restart the buffer once the timeout lapses }
  if MilliSecondsBetween(Now, FSearchTime) > FSearchTimeout then
    FSearchBuffer := '';
  FSearchTime := Now;
  FSearchBuffer := FSearchBuffer + UTF8Key;

  { search in DISPLAY order: the callback + returned index are display positions }
  startDisp := ItemToDisplay(FItemIndex);   { item index -> display pos }

  { A REFINING keystroke -- one that lengthens an existing buffer -- must be able to stay on
    the item the previous keystroke landed on. Type 'r', land on "Report"; type 'e', and "re"
    should keep "Report", not skip past it to "Resume". TyListPrefixMatch scans from
    AStartAfter + 1, so step the origin back one position to make the scan inclusive of the
    current row. A fresh single key keeps the exclusive origin, which is what makes repeating
    the same letter cycle through its matches. Same rule as TTyTreeView.DoIncrementalSearch. }
  searchFrom := startDisp;
  if (Length(FSearchBuffer) > Length(UTF8Key)) and (startDisp >= 0) then
    Dec(searchFrom);   { never below -1: that already means "scan from position 0" }

  foundDisp := TyListPrefixMatch(@GetDisplayText, cnt, searchFrom, FSearchBuffer);
  { the refined prefix matches nothing: fall back to cycling on the last key alone }
  if (foundDisp < 0) and (Length(FSearchBuffer) > Length(UTF8Key)) then
  begin
    FSearchBuffer := UTF8Key;
    foundDisp := TyListPrefixMatch(@GetDisplayText, cnt, startDisp, FSearchBuffer);
  end;
  if foundDisp >= 0 then
  begin
    item := DisplayToItem(foundDisp);   { display pos -> item index }
    if item >= 0 then
    begin
      SetSingleSelection(item);
      ScrollIntoView(item);
    end;
  end;
end;

function TTyCustomListView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  m: TTyListMetrics;
  step: Integer;
begin
  FPressItem := -1;   { #253: the wheel turned with the button down calls the click off }
  if not IsEnabled then Exit(False);
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  EndEdit(True);   { rule 4: wheel scroll moves the edited cell — commit + close first }
  m := CurrentMetrics;
  if FViewStyle = lvsList then
  begin
    { column-major: the wheel scrolls horizontally }
    step := 3 * (m.CellW + m.HGap);
    if WheelDelta > 0 then Dec(FOffsetX, step) else Inc(FOffsetX, step);
  end
  else
  begin
    if FViewStyle = lvsReport then step := 3 * m.RowH
    else step := 3 * (m.CellH + m.VGap);
    if WheelDelta > 0 then Dec(FOffsetY, step) else Inc(FOffsetY, step);
  end;
  if FOffsetX < 0 then FOffsetX := 0;
  if FOffsetY < 0 then FOffsetY := 0;
  UpdateScrollBars;   { re-clamps to the content range }
  Invalidate;
  Result := True;
end;

function TTyCustomListView.DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  FPressItem := -1;   { #253: as the wheel }
  if not IsEnabled then Exit(False);
  if inherited DoMouseWheelHorz(Shift, WheelDelta, MousePos) then Exit(True);
  Result := False;
  if (FHScroll = nil) or not FHScroll.Visible then Exit;
  EndEdit(True);   { as the wheel: the edited cell would move }
  { LCL's sign: a positive WheelDelta tilts to the right (control.inc DoMouseWheelHorz). }
  if WheelDelta > 0 then Inc(FOffsetX, 3 * ScaleI(TyLvSideStep))
  else Dec(FOffsetX, 3 * ScaleI(TyLvSideStep));
  if FOffsetX < 0 then FOffsetX := 0;
  UpdateScrollBars;
  Invalidate;
  Result := True;
end;

initialization
  { Register for LFM streaming (mirrors tyControls.Columns' initialization block). }
  RegisterClass(TTyListItem);
  RegisterClass(TTyListItems);
  RegisterClass(TTyListGroup);
  RegisterClass(TTyListGroups);
  RegisterClass(TTyListView);

end.
