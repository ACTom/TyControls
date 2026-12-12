unit tyControls.ControlList;
{$mode objfpc}{$H+}

{ TTyControlList: a virtual list whose rows are drawn from ONE item designed in the form -- the
  counterpart of Delphi's TControlList (Vcl.ControlList, 10.4.2+).

  HOW IT WORKS. In the designer the controls dropped on the list ARE its children, laid out in
  the item area at the top left (ItemWidth x ItemHeight; the rest of the box is hatched). They
  are written to the form file as the list's children, the shape a VCL form has. When the form
  is read at run time they go into a hidden template instead (GetChildParent): a parentless
  container the size of one item. For every row on screen the list fires OnBeforeDrawItem, in
  which the application fills the template's controls from its data (a caption, an image
  index), and then paints the template's controls into the row, through the same LM_PAINT
  call LCL uses to paint a graphic control on its parent. Nothing is created per row: a list
  of 100,000 items costs what one screenful costs.

  WHICH CONTROLS. Graphic controls only (TGraphicControl descendants: TTyLabel, TTyImage,
  TTyShape, TTyBadge, TTyProgressBar, TTyControlListButton, LCL's TLabel, TImage, TShape ...),
  as in VCL: a windowed control has a window of its own and cannot be painted once per row.
  The designer drops a windowed control on the form instead (ChildClassAllowed).

  THE ROW CACHE. A painted row is kept as a bitmap keyed by its index, its size and its state
  (hot, selected, focused, disabled) and blitted while none of them changes: scrolling renders
  only the rows that come into view, a hover renders the two rows it moves between. The cache
  is dropped by Invalidate -- the application calls it after changing its data or the template,
  or UpdateItem for one row. Scrolling, hover and selection repaint without dropping it.

  INTERACTION. The rows are pictures, so the list routes the mouse itself: a press selects the
  row (OnChange, OnItemClick), a release over the same control of the same row clicks that
  control (its OnClick runs with ItemIndex = the row), a double click on a row is
  OnItemDblClick. TTyControlListButton is the button made for this: it shows hot and pressed
  in the row the pointer is on, and its OnClick reports the row through ItemIndex.

  THEME. The list's type key TyControlList hangs under TyListBox, the item's TyControlListItem
  under TyListItem (states: :hover = hot, :active = selected, :focus = selected while the list
  has the focus, :disabled = an item OnEnableItem turned off), the button's TyControlListButton
  under TyButton. ItemColor and ItemSelectionOptions are views of --controllist-* tokens in the
  list's own StyleOverride. }

interface

uses
  Classes, SysUtils, Types, Math, Controls, Graphics, LCLType, LCLIntf, LMessages, Forms,
  ImgList, StdCtrls, Buttons, BGRABitmap,
  tyControls.Types, tyControls.StyleModel, tyControls.Css.Parser, tyControls.Painter,
  tyControls.Base,
  tyControls.Controller, tyControls.ScrollBar, tyControls.ImageDraw, tyControls.ComboBox,
  tyControls.TyLabel;

const
  { The --controllist-* tokens the properties are views of (in the list's own StyleOverride; a
    theme may declare them too). A colour token not declared, or transparent, is no colour:
    the item rule of the theme decides. An alpha token is 0..255, 255 = the colour as it is. }
  TyControlListItemColorToken     = '--controllist-item-color';
  TyControlListHotColorToken      = '--controllist-hot-color';
  TyControlListSelectedColorToken = '--controllist-selected-color';
  TyControlListFocusedColorToken  = '--controllist-focused-color';
  TyControlListHotAlphaToken      = '--controllist-hot-alpha';
  TyControlListSelectedAlphaToken = '--controllist-selected-alpha';
  TyControlListFocusedAlphaToken  = '--controllist-focused-alpha';
  TyControlListHotInkToken        = '--controllist-hot-ink';
  TyControlListSelectedInkToken   = '--controllist-selected-ink';
  TyControlListFocusedInkToken    = '--controllist-focused-ink';

  { The item a new list has, logical px: Delphi's default height, the full width. }
  TyControlListDefaultItemHeight = 70;

type
  TTyCustomControlList = class;

  { How the items are laid out. cltSingle: one column, scrolled vertically. With an ItemWidth,
    cltMultiTopToBottom fills rows left to right as many items wide as fit, scrolled vertically;
    cltMultiLeftToRight fills columns top to bottom as many items high as fit, scrolled
    sideways. Without an ItemWidth (0) every layout is cltSingle, as in VCL. }
  TTyControlListColumnLayout = (cltSingle, cltMultiTopToBottom, cltMultiLeftToRight);

  { Sender first, as every event in this library. }
  TTyControlListDrawItemsEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    ARect: TRect) of object;
  TTyControlListEnableItemEvent = procedure(Sender: TObject; AIndex: Integer;
    var AEnabled: Boolean) of object;
  TTyControlListShowControlEvent = procedure(Sender: TObject; AIndex: Integer;
    AControl: TControl; var AVisible: Boolean) of object;
  TTyControlListEnableControlEvent = procedure(Sender: TObject; AIndex: Integer;
    AControl: TControl; var AEnabled: Boolean) of object;
  { AHint arrives with the hint of the control under the pointer in that item (or the list's
    own); the handler may replace it. '' shows none. }
  TTyControlListItemHintEvent = procedure(Sender: TObject; AIndex: Integer;
    var AHint: string) of object;

  { The space around each item, logical px: the gap between two items is the right (bottom)
    margin of one plus the left (top) margin of the next. Delphi's TMargins. }
  TTyControlListItemMargins = class(TPersistent)
  private
    FLeft, FTop, FRight, FBottom: Integer;
    FOnChange: TNotifyEvent;
    procedure SetMargin(AIndex, AValue: Integer);
  public
    procedure Assign(Source: TPersistent); override;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property Left: Integer index 0 read FLeft write SetMargin default 0;
    property Top: Integer index 1 read FTop write SetMargin default 0;
    property Right: Integer index 2 read FRight write SetMargin default 0;
    property Bottom: Integer index 3 read FBottom write SetMargin default 0;
  end;

  { The look of a hot, a selected and a focused (selected while the list has the focus) item.
    Each colour is a VIEW of a --controllist-* token in the list's own StyleOverride, as every
    look property in this library is: clDefault (the default) leaves the theme's item rule in
    charge, a colour writes the token, a theme may declare the tokens itself. Not written to the
    form file: StyleOverride carries them. An Alpha below 255 fades that state's fill, whichever
    colour it is (the theme's or the one set here). }
  TTyControlListSelectionOptions = class(TPersistent)
  private
    FList: TTyCustomControlList;
    FUseFontColorForLabels: Boolean;
    function GetColor(AIndex: Integer): TColor;
    procedure SetColor(AIndex: Integer; AValue: TColor);
    function GetAlpha(AIndex: Integer): Byte;
    procedure SetAlpha(AIndex: Integer; AValue: Byte);
    procedure SetUseFontColorForLabels(AValue: Boolean);
  public
    constructor Create(AList: TTyCustomControlList);
    procedure Assign(Source: TPersistent); override;
  published
    property HotColor: TColor index 0 read GetColor write SetColor stored False default clDefault;
    property SelectedColor: TColor index 1 read GetColor write SetColor stored False default clDefault;
    property FocusedColor: TColor index 2 read GetColor write SetColor stored False default clDefault;
    property HotColorAlpha: Byte index 0 read GetAlpha write SetAlpha stored False default 255;
    property SelectedColorAlpha: Byte index 1 read GetAlpha write SetAlpha stored False default 255;
    property FocusedColorAlpha: Byte index 2 read GetAlpha write SetAlpha stored False default 255;
    { The ink of the item in that state; a label in the item takes it (UseFontColorForLabels). }
    property HotFontColor: TColor index 3 read GetColor write SetColor stored False default clDefault;
    property SelectedFontColor: TColor index 4 read GetColor write SetColor stored False default clDefault;
    property FocusedFontColor: TColor index 5 read GetColor write SetColor stored False default clDefault;
    { True: the labels of a hot or selected item (TTyLabel, LCL's TLabel) are drawn in that
      item's ink while it is in that state -- on the theme's selection, which is a solid accent
      in most skins, a label keeps its contrast. False: they keep their own colour. Delphi's
      default is False; here it is True because the default selection is opaque. }
    property UseFontColorForLabels: Boolean read FUseFontColorForLabels
      write SetUseFontColorForLabels default True;
  end;

  { The template at run time: the item's controls, one item in size, with no parent so that it
    never appears and its controls never paint themselves. The list still lays its controls out
    (Relayout): an Align or an Anchor follows the item's width, an auto-sized TTyLabel follows
    the caption the application gives it. Its background, as the controls on it ask for it, is
    the background of the row being painted. }
  TTyControlListTemplate = class(TWinControl, ITyBackgroundHost)
  private
    FList: TTyCustomControlList;
    FGround: TTyFill;
    FHasGround: Boolean;
  protected
    function ChildClassAllowed(ChildClass: TClass): Boolean; override;
    { ITyBackgroundHost: the ground of the row being painted, laid over this item. }
    function OwnBackground(out AFill: TTyFill): Boolean;
  public
    constructor CreateFor(AList: TTyCustomControlList);
    procedure RemoveControl(AControl: TControl); override;
    { Lay the controls out for the current size now (LCL would only once a handle exists). }
    procedure Relayout;
    { Whether a control in the item sizes itself (Relayout is then due after every fill). }
    function HasAutoSized: Boolean;
    property List: TTyCustomControlList read FList;
  end;

  TTyCustomControlList = class(TTyCustomControl, ITyScrollBarFrameHost)
  private type
    { One kept row. }
    TRowEntry = record
      Index: Integer;
      W, H: Integer;
      State: Integer;
      Bmp: TBitmap;
      Used: Boolean;
    end;
    { Where everything is, device px, client coordinates. }
    TLayout = record
      Content: TRect;          // the rows' viewport: inside the padding, off the bars
      IW, IH: Integer;         // one item, without its margins
      CW, CH: Integer;         // one cell: the item with its margins
      MarL, MarT: Integer;     // the margins before the item in its cell
      Cols: Integer;           // items across (vertical layouts)
      Rows: Integer;           // items down (cltMultiLeftToRight)
      Lines: Integer;          // rows (vertical) or columns (horizontal) of the whole list
      Horizontal: Boolean;     // scrolled sideways
      Extent: Int64;           // the content's length along the scroll axis
      Viewport: Integer;       // the viewport's length along it
    end;
  private
    FTemplate: TTyControlListTemplate;
    FItemCount: Integer;
    FItemIndex: Integer;
    FItemHeight: Integer;
    FItemWidth: Integer;
    FItemMargins: TTyControlListItemMargins;
    FColumnLayout: TTyControlListColumnLayout;
    FMultiSelect: Boolean;
    FMarkDisabledItem: Boolean;
    FSmoothWheel: Boolean;
    FSelOptions: TTyControlListSelectionOptions;
    FSelBits: array of LongWord;
    FAnchor: Integer;
    FHotIndex: Integer;
    FHotControl: TControl;
    FDownIndex: Integer;
    FDownControl: TControl;
    FMousePos: TPoint;
    FMouseKnown: Boolean;
    FScrollPos: Integer;
    FVBar, FHBar: TTyScrollBar;
    FSyncingBars: Boolean;
    FAddingInternal: Boolean;
    FLayout: TLayout;
    FLayoutValid: Boolean;
    FCursorLoan: TTyCursorLoan;
    { The row cache (see the unit header). }
    FRows: array of TRowEntry;
    FRowCache: Boolean;
    FKeepCache: Integer;
    FRendered: Int64;
    { The item being painted, -1 outside a row's paint: what a TTyControlListButton asks. }
    FPaintIndex: Integer;
    FPainting: Boolean;
    FOnChange: TNotifyEvent;
    FOnItemClick: TNotifyEvent;
    FOnItemDblClick: TNotifyEvent;
    FOnBeforeDrawItem, FOnAfterDrawItem: TTyDrawItemEvent;
    FOnBeforeDrawItems, FOnAfterDrawItems: TTyControlListDrawItemsEvent;
    FOnEnableItem: TTyControlListEnableItemEvent;
    FOnEnableControl: TTyControlListEnableControlEvent;
    FOnShowControl: TTyControlListShowControlEvent;
    FOnGetItemHint: TTyControlListItemHintEvent;
    procedure SetItemCount(AValue: Integer);
    procedure SetItemIndex(AValue: Integer);
    procedure SetItemHeight(AValue: Integer);
    procedure SetItemWidth(AValue: Integer);
    procedure SetItemMargins(AValue: TTyControlListItemMargins);
    procedure SetColumnLayout(AValue: TTyControlListColumnLayout);
    procedure SetMultiSelect(AValue: Boolean);
    procedure SetMarkDisabledItem(AValue: Boolean);
    procedure SetSelOptions(AValue: TTyControlListSelectionOptions);
    function GetItemColor: TColor;
    procedure SetItemColor(AValue: TColor);
    function GetSelected(AIndex: Integer): Boolean;
    procedure SetSelected(AIndex: Integer; AValue: Boolean);
    function GetSelectedCount: Integer;
    procedure MarginsChanged(Sender: TObject);
    { --- selection bits --- }
    function BitGet(AIndex: Integer): Boolean;
    procedure BitSet(AIndex: Integer; AValue: Boolean);
    procedure BitsClear;
    procedure BitsRange(ALo, AHi: Integer; AValue: Boolean);
    { --- layout --- }
    function InternalColumnLayout: TTyControlListColumnLayout;
    function ScrollBarThickness: Integer;
    procedure ComputeLayout(out L: TLayout; AVBar, AHBar: Boolean);
    function Layout: TLayout;
    procedure LayoutChanged;
    procedure SyncBars;
    procedure BarChanged(Sender: TObject);
    function MaxScroll: Integer;
    procedure SetScrollPos(AValue: Integer);
    function CellRect(AIndex: Integer; const L: TLayout): TRect;
    procedure VisibleRange(const L: TLayout; out AFirst, ALast: Integer);
    procedure EnsureTemplateSize(const L: TLayout);
    procedure SyncTemplateFont;
    { --- painting --- }
    procedure RepaintKeep;
    procedure DropRowCache;
    function FindRow(AIndex, AW, AH, AState: Integer): Integer;
    function AcquireRow(AIndex, AW, AH, AState: Integer): Integer;
    procedure ReleaseUnusedRows;
    function StateKey(const AState: TOwnerDrawState): Integer;
    function ItemTyStates(const AState: TOwnerDrawState): TTyStateSet;
    procedure ItemLook(const AState: TOwnerDrawState; out AFill: TTyFill; out AInk: TTyColor;
      out ACorners: TTyCorners);
    procedure ListGround(const ARect: TRect; out AFill: TTyFill);
    procedure RenderItem(ACanvas: TCanvas; AIndex, AW, AH: Integer;
      const AState: TOwnerDrawState; const AClientRect: TRect; AFillGround: Boolean);
    procedure PaintTemplateControls(ACanvas: TCanvas; AIndex: Integer;
      const AState: TOwnerDrawState; AInk: TTyColor; AUseInk: Boolean);
    procedure PaintRuntime(ACanvas: TCanvas);
    procedure PaintDesign(ACanvas: TCanvas);
    { --- interaction --- }
    procedure UpdateHot(X, Y: Integer);
    procedure SetHotState(AIndex: Integer; AControl: TControl);
    procedure ClickItem(AIndex: Integer; AShift: TShiftState);
    procedure MoveByKey(ATarget: Integer; AShift: TShiftState; AForward: Boolean);
    function NextEnabled(AFrom: Integer; AForward: Boolean): Integer;
    procedure ScrollIntoView(AIndex: Integer);
    procedure DoItemClick;
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
  protected
    function GetStyleTypeKey: string; override;   // 'TyControlList', child of 'TyListBox'
    { The item's type key, 'TyControlListItem' (child of 'TyListItem'). }
    function GetItemStyleTypeKey: string; virtual;
    { ITyScrollBarFrameHost }
    function ScrollBarFrameStyle: TTyStyleSet;
    function EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
    function ChildClassAllowed(ChildClass: TClass): Boolean; override;
    function GetChildParent: TComponent; override;
    procedure AdjustClientRect(var ARect: TRect); override;
    function ThemesChildBackdrop: Boolean; override;
    procedure Loaded; override;
    procedure FontChanged(Sender: TObject); override;
    procedure Resize; override;
    procedure Paint; override;
    procedure PointerStateChanged; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure CMBiDiModeChanged(var Message: TLMessage); message CM_BIDIMODECHANGED;
    procedure DoChange; virtual;
    { The two halves of a row's paint the application hooks; virtual so a descendant can fill
      the template itself. ARect is the item in its own coordinates, (0, 0, ItemWidth,
      ItemHeight) in device px, on ACanvas whose origin is the item's corner. }
    procedure DoBeforeDrawItem(AIndex: Integer; ACanvas: TCanvas; const ARect: TRect;
      AState: TOwnerDrawState); virtual;
    procedure DoAfterDrawItem(AIndex: Integer; ACanvas: TCanvas; const ARect: TRect;
      AState: TOwnerDrawState); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
      const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer); override;
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
    { Drops every kept row and repaints: what to call after the data behind the rows, or the
      template, changed. }
    procedure Invalidate; override;
    { Repaints item AIndex only (its kept picture is dropped). }
    procedure UpdateItem(AIndex: Integer); virtual;
    { Puts AControl into the item (a graphic control; any other is ignored, as in VCL). The way
      code adds a control at run time: Parent := ControlList1 puts it on the list itself. }
    procedure AddControlToItem(AControl: TControl; AUpdate: Boolean = False);
    { Item AIndex's rectangle, client coordinates, device px, without its margins (empty when
      the index is out of range). It may lie outside the client area. }
    function ItemRect(AIndex: Integer): TRect;
    { The item at a client point, -1 for none (a margin, the padding, past the last item). }
    function ItemAtPos(X, Y: Integer): Integer;
    { The control of the item under a client point, as the item AIndex shows it (visible and
      enabled there), or nil. }
    function ItemControlAtPos(AIndex, X, Y: Integer): TControl;
    { The answers OnEnableItem, OnShowControl and OnEnableControl give for an item; virtual. }
    function IsItemEnabled(AIndex: Integer): Boolean; virtual;
    function IsControlVisible(AIndex: Integer; AControl: TControl): Boolean; overload; virtual;
    function IsControlEnabled(AIndex: Integer; AControl: TControl): Boolean; virtual;
    { How item AIndex is drawn now: odSelected (odFocused with it while the list has the focus),
      odHotLight, odDisabled. }
    function GetItemState(AIndex: Integer): TOwnerDrawState;
    { Scrolls item AIndex into view. }
    procedure MakeItemVisible(AIndex: Integer);
    procedure ClearSelection;
    procedure SelectAll;
    { The template at run time: the container of the item's controls (the list itself in the
      designer). }
    function ItemControls: TWinControl;
    { Paints the list as Paint does, onto ACanvas at its origin (the list's client size). }
    procedure RenderTo(ACanvas: TCanvas);
    { The scroll position along the scroll axis, device px. }
    property ScrollPos: Integer read FScrollPos write SetScrollPos;
    { The item under the pointer, -1 for none. }
    property HotItemIndex: Integer read FHotIndex;
    { The item being painted while a row is painted (in OnBeforeDrawItem, OnAfterDrawItem and in
      a template control's Paint), -1 otherwise. }
    property PaintingItemIndex: Integer read FPaintIndex;
    property Selected[AIndex: Integer]: Boolean read GetSelected write SetSelected;
    property SelectedCount: Integer read GetSelectedCount;
    { Keep painted rows as bitmaps (see the unit header). True by default; False paints every
      row afresh on every paint. }
    property RowCache: Boolean read FRowCache write FRowCache;
    { How many rows have been painted afresh since the list was made (for measuring). }
    property RenderedItemCount: Int64 read FRendered;
  public
    property TabStop default True;
    property ItemCount: Integer read FItemCount write SetItemCount default 0;
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    { One item's size, logical px. ItemWidth 0 = as wide as the list. }
    property ItemHeight: Integer read FItemHeight write SetItemHeight
      default TyControlListDefaultItemHeight;
    property ItemWidth: Integer read FItemWidth write SetItemWidth default 0;
    property ItemMargins: TTyControlListItemMargins read FItemMargins write SetItemMargins;
    property ColumnLayout: TTyControlListColumnLayout read FColumnLayout write SetColumnLayout
      default cltSingle;
    { The background of an item at rest: a view of --controllist-item-color (clDefault: the
      theme's). }
    property ItemColor: TColor read GetItemColor write SetItemColor stored False default clDefault;
    property ItemSelectionOptions: TTyControlListSelectionOptions read FSelOptions
      write SetSelOptions;
    { An item OnEnableItem turned off is drawn faded (the theme's disabled opacity). }
    property MarkDisabledItem: Boolean read FMarkDisabledItem write SetMarkDisabledItem
      default True;
    { With Ctrl (toggle) and Shift (range) the user selects several items; ItemIndex is the
      current one. }
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    { The wheel scrolls by pixels rather than by whole items. }
    property SmoothMouseWheelScrolling: Boolean read FSmoothWheel write FSmoothWheel
      default False;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnItemClick: TNotifyEvent read FOnItemClick write FOnItemClick;
    property OnItemDblClick: TNotifyEvent read FOnItemDblClick write FOnItemDblClick;
    property OnBeforeDrawItem: TTyDrawItemEvent read FOnBeforeDrawItem write FOnBeforeDrawItem;
    property OnAfterDrawItem: TTyDrawItemEvent read FOnAfterDrawItem write FOnAfterDrawItem;
    property OnBeforeDrawItems: TTyControlListDrawItemsEvent read FOnBeforeDrawItems
      write FOnBeforeDrawItems;
    property OnAfterDrawItems: TTyControlListDrawItemsEvent read FOnAfterDrawItems
      write FOnAfterDrawItems;
    property OnEnableItem: TTyControlListEnableItemEvent read FOnEnableItem write FOnEnableItem;
    property OnEnableControl: TTyControlListEnableControlEvent read FOnEnableControl
      write FOnEnableControl;
    property OnShowControl: TTyControlListShowControlEvent read FOnShowControl
      write FOnShowControl;
    property OnGetItemHint: TTyControlListItemHintEvent read FOnGetItemHint
      write FOnGetItemHint;
  end;

  { TTyControlList publishes TTyCustomControlList's properties; everything lives in
    TTyCustomControlList. }
  TTyControlList = class(TTyCustomControlList)
  published
    property Version;
    property Align;
    property Anchors;
    property BorderSpacing;
    property Constraints;
    property Enabled;
    property Visible;
    property Font;
    property ParentFont;
    property ShowHint;
    property ParentShowHint;
    property PopupMenu;
    property TabOrder;
    property TabStop;
    property DragMode;
    property DragKind;
    property DragCursor;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property ItemCount;
    property ItemIndex;
    property ItemHeight;
    property ItemWidth;
    property ItemMargins;
    property ColumnLayout;
    property ItemColor;
    property ItemSelectionOptions;
    property MarkDisabledItem;
    property MultiSelect;
    property SmoothMouseWheelScrolling;
    property OnChange;
    property OnItemClick;
    property OnItemDblClick;
    property OnBeforeDrawItem;
    property OnAfterDrawItem;
    property OnBeforeDrawItems;
    property OnAfterDrawItems;
    property OnEnableItem;
    property OnEnableControl;
    property OnShowControl;
    property OnGetItemHint;
    property OnClick;
    property OnDblClick;
    property OnContextPopup;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDrag;
    property OnStartDrag;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnUTF8KeyPress;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    property OnResize;
    property OnShowHint;
  end;

  { How a TTyControlListButton looks: a push button, a flat tool button (the button's
    `ghost` look), a link. }
  TTyControlListButtonStyle = (clbsPushButton, clbsToolButton, clbsLink);

  { A button for the item of a TTyControlList (Delphi's TControlListButton). A graphic control,
    so the list can paint it in every row; in the row under the pointer it shows hot and
    pressed. Its OnClick runs when it is clicked in a row, with the list's ItemIndex on that
    row. Elsewhere (on a form) it is an ordinary graphic button. }
  TTyCustomControlListButton = class(TTyGraphicControl)
  private
    FImageRef: TTyImageRef;
    FStyle: TTyControlListButtonStyle;
    FLayout: TButtonLayout;
    FSpacing: Integer;
    procedure ImageRefChanged(Sender: TObject);
    function GetImages: TCustomImageList;
    procedure SetImages(AValue: TCustomImageList);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    function GetImageName: string;
    procedure SetImageName(const AValue: string);
    function ImageIndexIsStored: Boolean;
    procedure SetStyle(AValue: TTyControlListButtonStyle);
    procedure SetLayout(AValue: TButtonLayout);
    procedure SetSpacing(AValue: Integer);
  protected
    function GetStyleTypeKey: string; override;   // 'TyControlListButton', child of 'TyButton'
    function CurrentStates: TTyStateSet; override;
    procedure TextChanged; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Paint; override;
    class function GetControlClassDefaultSize: TSize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { The list whose item this button is in at run time, nil elsewhere. }
    function ControlList: TTyCustomControlList;
    property Images: TCustomImageList read GetImages write SetImages;
    property ImageName: string read GetImageName write SetImageName;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    property Style: TTyControlListButtonStyle read FStyle write SetStyle default clbsPushButton;
    property Layout: TButtonLayout read FLayout write SetLayout default blGlyphLeft;
    { Between the image and the caption, logical px. }
    property Spacing: Integer read FSpacing write SetSpacing default 4;
  end;

  { TTyControlListButton publishes TTyCustomControlListButton's properties; everything lives
    in TTyCustomControlListButton. }
  TTyControlListButton = class(TTyCustomControlListButton)
  published
    property Version;
    property Align;
    property Anchors;
    property BorderSpacing;
    property Constraints;
    property Caption;
    property Enabled;
    property Visible;
    property Font;
    property ParentFont;
    property Hint;
    property ShowHint;
    property ParentShowHint;
    property PopupMenu;
    property Cursor;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Images;
    property ImageName;
    property ImageIndex;
    property Style;
    property Layout;
    property Spacing;
    property OnClick;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
  end;

implementation

type
  TControlAccess = class(TControl);

function SameFill(const A, B: TTyFill): Boolean;
begin
  Result := (A.Kind = B.Kind) and (A.Color = B.Color);
end;

{ The colour token AName as AList reads it (its own StyleOverride, then the theme), or False when
  it names no visible colour. }
function TokenColor(AList: TTyCustomControlList; const AName: string; out AColor: TTyColor): Boolean;
begin
  AColor := AList.StyleColor(AName, tyTransparent);
  Result := TyAlphaOf(AColor) > 0;
end;

function LclToTy(AColor: TColor): TTyColor;
var
  rgb: TColor;
begin
  rgb := ColorToRGB(AColor);
  Result := TyRGB(Red(rgb), Green(rgb), Blue(rgb));
end;

function WithAlpha(AColor: TTyColor; AAlpha: Integer): TTyColor;
begin
  Result := TyRGBA(TyRedOf(AColor), TyGreenOf(AColor), TyBlueOf(AColor), Byte(AAlpha));
end;

{ ATop over ABottom (both colours; ABottom opaque). }
function Blend(ABottom, ATop: TTyColor): TTyColor;
var
  a: Integer;
begin
  a := TyAlphaOf(ATop);
  Result := TyRGB(
    (TyRedOf(ATop) * a + TyRedOf(ABottom) * (255 - a)) div 255,
    (TyGreenOf(ATop) * a + TyGreenOf(ABottom) * (255 - a)) div 255,
    (TyBlueOf(ATop) * a + TyBlueOf(ABottom) * (255 - a)) div 255);
end;

{ TTyControlListItemMargins }

procedure TTyControlListItemMargins.SetMargin(AIndex, AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  case AIndex of
    0: if FLeft = AValue then Exit else FLeft := AValue;
    1: if FTop = AValue then Exit else FTop := AValue;
    2: if FRight = AValue then Exit else FRight := AValue;
    3: if FBottom = AValue then Exit else FBottom := AValue;
  end;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyControlListItemMargins.Assign(Source: TPersistent);
begin
  if Source is TTyControlListItemMargins then
  begin
    FLeft := TTyControlListItemMargins(Source).FLeft;
    FTop := TTyControlListItemMargins(Source).FTop;
    FRight := TTyControlListItemMargins(Source).FRight;
    FBottom := TTyControlListItemMargins(Source).FBottom;
    if Assigned(FOnChange) then FOnChange(Self);
  end
  else
    inherited Assign(Source);
end;

{ TTyControlListSelectionOptions }

const
  CSelColorTokens: array[0..5] of string = (TyControlListHotColorToken,
    TyControlListSelectedColorToken, TyControlListFocusedColorToken, TyControlListHotInkToken,
    TyControlListSelectedInkToken, TyControlListFocusedInkToken);
  CSelAlphaTokens: array[0..2] of string = (TyControlListHotAlphaToken,
    TyControlListSelectedAlphaToken, TyControlListFocusedAlphaToken);

constructor TTyControlListSelectionOptions.Create(AList: TTyCustomControlList);
begin
  inherited Create;
  FList := AList;
  FUseFontColorForLabels := True;
end;

function TTyControlListSelectionOptions.GetColor(AIndex: Integer): TColor;
var
  c: TTyColor;
begin
  { What the list's own StyleOverride says; a transparent colour is none (clDefault). }
  if FList.OwnStyleColor(CSelColorTokens[AIndex], c) and (TyAlphaOf(c) > 0) then
    Result := TyColorToLCL(c)
  else
    Result := clDefault;
end;

procedure TTyControlListSelectionOptions.SetColor(AIndex: Integer; AValue: TColor);
var
  rgb: TColor;
begin
  { Set to what it shows, nothing is rewritten (the Object Inspector, Assign). }
  if GetColor(AIndex) = AValue then Exit;
  if (AValue = clDefault) or (AValue = clNone) then
    FList.StyleOverride := TyOverrideWith(FList.StyleOverride, CSelColorTokens[AIndex], '')
  else
  begin
    rgb := ColorToRGB(AValue);
    FList.StyleOverride := TyOverrideWith(FList.StyleOverride, CSelColorTokens[AIndex],
      Format('#%.2X%.2X%.2X', [Red(rgb), Green(rgb), Blue(rgb)]));
  end;
end;

function TTyControlListSelectionOptions.GetAlpha(AIndex: Integer): Byte;
var
  v: Integer;
begin
  if FList.OwnStyleMetric(CSelAlphaTokens[AIndex], v) then
    Result := Byte(EnsureRange(v, 0, 255))
  else
    Result := 255;
end;

procedure TTyControlListSelectionOptions.SetAlpha(AIndex: Integer; AValue: Byte);
begin
  if GetAlpha(AIndex) = AValue then Exit;
  if AValue = 255 then
    FList.StyleOverride := TyOverrideWith(FList.StyleOverride, CSelAlphaTokens[AIndex], '')
  else
    FList.StyleOverride := TyOverrideWith(FList.StyleOverride, CSelAlphaTokens[AIndex],
      IntToStr(AValue));
end;

procedure TTyControlListSelectionOptions.SetUseFontColorForLabels(AValue: Boolean);
begin
  if FUseFontColorForLabels = AValue then Exit;
  FUseFontColorForLabels := AValue;
  FList.Invalidate;
end;

procedure TTyControlListSelectionOptions.Assign(Source: TPersistent);
var
  i: Integer;
  src: TTyControlListSelectionOptions;
begin
  if Source is TTyControlListSelectionOptions then
  begin
    src := TTyControlListSelectionOptions(Source);
    for i := 0 to High(CSelColorTokens) do SetColor(i, src.GetColor(i));
    for i := 0 to High(CSelAlphaTokens) do SetAlpha(i, src.GetAlpha(i));
    UseFontColorForLabels := src.UseFontColorForLabels;
  end
  else
    inherited Assign(Source);
end;

{ TTyControlListTemplate }

constructor TTyControlListTemplate.CreateFor(AList: TTyCustomControlList);
begin
  inherited Create(nil);
  FList := AList;
  ControlStyle := ControlStyle + [csAcceptsControls];
end;

procedure TTyControlListTemplate.Relayout;
var
  r: TRect;
  i: Integer;
  c: TControl;
begin
  { LCL lays a container out only once it has a window (TWinControl.DoAllAutoSize creates
    one first), and this one never has: it has no parent, on purpose. So the two steps LCL
    would take are taken here: every AutoSize control takes its preferred size, then the
    Align / Anchors pass runs over the item. }
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if c.AutoSize and c.Visible then TControlAccess(c).DoAutoSize;
  end;
  r := Rect(0, 0, Width, Height);
  AlignControls(nil, r);
end;

function TTyControlListTemplate.HasAutoSized: Boolean;
var
  i: Integer;
begin
  for i := 0 to ControlCount - 1 do
    if Controls[i].AutoSize then Exit(True);
  Result := False;
end;

function TTyControlListTemplate.ChildClassAllowed(ChildClass: TClass): Boolean;
begin
  Result := (ChildClass <> nil) and ChildClass.InheritsFrom(TGraphicControl);
end;

procedure TTyControlListTemplate.RemoveControl(AControl: TControl);
begin
  if FList <> nil then
  begin
    if FList.FHotControl = AControl then
    begin
      FList.FHotControl := nil;
      TyLendCursor(FList, FList.FCursorLoan, False, crDefault);
    end;
    if FList.FDownControl = AControl then FList.FDownControl := nil;
  end;
  inherited RemoveControl(AControl);
end;

function TTyControlListTemplate.OwnBackground(out AFill: TTyFill): Boolean;
begin
  AFill := FGround;
  Result := FHasGround;
end;

{ TTyCustomControlList }

constructor TTyCustomControlList.Create(AOwner: TComponent);
begin
  { Before inherited: a paint or a layout pass during construction asks for them. }
  FItemMargins := TTyControlListItemMargins.Create;
  FItemMargins.OnChange := @MarginsChanged;
  FSelOptions := TTyControlListSelectionOptions.Create(Self);
  FItemHeight := TyControlListDefaultItemHeight;
  FItemIndex := -1;
  FHotIndex := -1;
  FDownIndex := -1;
  FAnchor := -1;
  FPaintIndex := -1;
  FMarkDisabledItem := True;
  FRowCache := True;
  inherited Create(AOwner);
  FTemplate := TTyControlListTemplate.CreateFor(Self);
  ControlStyle := ControlStyle + [csAcceptsControls, csCaptureMouse, csClickEvents,
    csDoubleClicks, csOpaque];
  TabStop := True;
  SetInitialBounds(0, 0, 200, 200);
  SyncTemplateFont;
end;

destructor TTyCustomControlList.Destroy;
begin
  DropRowCache;
  if FTemplate <> nil then FTemplate.FList := nil;
  FreeAndNil(FTemplate);
  inherited Destroy;
  FreeAndNil(FSelOptions);
  FreeAndNil(FItemMargins);
end;

function TTyCustomControlList.GetStyleTypeKey: string;
begin
  Result := 'TyControlList';
end;

function TTyCustomControlList.GetItemStyleTypeKey: string;
begin
  Result := 'TyControlListItem';
end;

function TTyCustomControlList.ScrollBarFrameStyle: TTyStyleSet;
begin
  Result := CurrentStyle;
end;

function TTyCustomControlList.EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
begin
  Result := (ABar <> nil) and ((ABar = FVBar) or (ABar = FHBar));
end;

function TTyCustomControlList.ThemesChildBackdrop: Boolean;
begin
  { The children in the designer are the item's controls, drawn on the item; the list's LCL
    Color has nothing to carry for them. }
  Result := False;
end;

function TTyCustomControlList.ChildClassAllowed(ChildClass: TClass): Boolean;
begin
  { Only what can be painted once per row, plus the list's own scroll bars. The designer asks
    this before it drops a control here, so a windowed control lands on the form instead. }
  Result := (ChildClass <> nil) and
    (ChildClass.InheritsFrom(TGraphicControl) or FAddingInternal);
end;

function TTyCustomControlList.GetChildParent: TComponent;
begin
  { A form read at run time puts the item's controls into the template; in the designer they
    stay the list's own children, where they are designed. }
  if (csDesigning in ComponentState) or (FTemplate = nil) then
    Result := Self
  else
    Result := FTemplate;
end;

procedure TTyCustomControlList.GetChildren(Proc: TGetChildProc; Root: TComponent);
begin
  { The list's own children (the designer's item, or a control code parented here), then the
    template's: a form written at run time keeps its item. }
  inherited GetChildren(Proc, Root);
  if (FTemplate <> nil) and not (csDesigning in ComponentState) then
    FTemplate.GetChildren(Proc, Root);
end;

function TTyCustomControlList.ItemControls: TWinControl;
begin
  if (csDesigning in ComponentState) or (FTemplate = nil) then
    Result := Self
  else
    Result := FTemplate;
end;

procedure TTyCustomControlList.AddControlToItem(AControl: TControl; AUpdate: Boolean);
begin
  if not (AControl is TGraphicControl) then Exit;
  AControl.Parent := ItemControls;
  if AUpdate then Invalidate;
end;

procedure TTyCustomControlList.AdjustClientRect(var ARect: TRect);
var
  ppi: Integer;
begin
  inherited AdjustClientRect(ARect);
  { In the designer the controls are laid out in the item area, so an Align or an Anchor is
    relative to the item, as it is at run time in the template. }
  if csDesigning in ComponentState then
  begin
    ppi := Font.PixelsPerInch;
    ARect.Left := 0;
    ARect.Top := 0;
    if FItemWidth > 0 then
      ARect.Right := MulDiv(FItemWidth, ppi, 96)
    else
      ARect.Right := ClientWidth;
    ARect.Bottom := MulDiv(FItemHeight, ppi, 96);
  end;
end;

procedure TTyCustomControlList.SyncTemplateFont;
begin
  if FTemplate = nil then Exit;
  FTemplate.Font.Assign(Font);
  FTemplate.BiDiMode := BiDiMode;
end;

procedure TTyCustomControlList.Loaded;
begin
  inherited Loaded;
  SyncTemplateFont;
  { An ItemIndex read before ItemCount was clamped to nothing; read again. }
  if FItemIndex >= FItemCount then FItemIndex := FItemCount - 1;
  LayoutChanged;
end;

procedure TTyCustomControlList.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  SyncTemplateFont;
  LayoutChanged;
end;

procedure TTyCustomControlList.AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
  const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer);
begin
  inherited AutoAdjustLayout(AMode, AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth);
  { The template is no child of the list's, so the form's DPI pass does not reach its
    controls: take them along. ItemWidth/ItemHeight are logical and need nothing. }
  if (FTemplate <> nil) and not (csDesigning in ComponentState) then
    FTemplate.AutoAdjustLayout(AMode, AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth);
  LayoutChanged;
end;

{ ---- properties ---- }

procedure TTyCustomControlList.SetItemCount(AValue: Integer);
var
  cap: Int64;
  ch: Integer;
begin
  if AValue < 0 then AValue := 0;
  { The content's length is a scroll position, an Integer: as Delphi does, the count is held to
    what fits (one item per row, the most rows there can be). }
  ch := MulDiv(FItemHeight + FItemMargins.Top + FItemMargins.Bottom, Font.PixelsPerInch, 96);
  if ch < 1 then ch := 1;
  cap := High(Integer) div ch;
  if AValue > cap then AValue := Integer(cap);
  if FItemCount = AValue then Exit;
  FItemCount := AValue;
  BitsClear;
  SetLength(FSelBits, 0);
  if FItemIndex >= FItemCount then
  begin
    if csLoading in ComponentState then
      // read before the count is final: Loaded clamps
    else
      SetItemIndex(FItemCount - 1);
  end;
  if FAnchor >= FItemCount then FAnchor := -1;
  if FHotIndex >= FItemCount then FHotIndex := -1;
  LayoutChanged;
  Invalidate;
end;

procedure TTyCustomControlList.SetItemIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if not (csLoading in ComponentState) and (AValue > FItemCount - 1) then
    AValue := FItemCount - 1;
  if FItemIndex = AValue then Exit;
  FItemIndex := AValue;
  if FMultiSelect and (AValue >= 0) then BitSet(AValue, True);
  if FAnchor < 0 then FAnchor := AValue;
  if csLoading in ComponentState then Exit;
  if (AValue >= 0) and not (csDesigning in ComponentState) then ScrollIntoView(AValue);
  RepaintKeep;
  DoChange;
end;

procedure TTyCustomControlList.SetItemHeight(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FItemHeight = AValue then Exit;
  FItemHeight := AValue;
  LayoutChanged;
  if csDesigning in ComponentState then ReAlign;
  Invalidate;
end;

procedure TTyCustomControlList.SetItemWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FItemWidth = AValue then Exit;
  FItemWidth := AValue;
  LayoutChanged;
  if csDesigning in ComponentState then ReAlign;
  Invalidate;
end;

procedure TTyCustomControlList.SetItemMargins(AValue: TTyControlListItemMargins);
begin
  FItemMargins.Assign(AValue);
end;

procedure TTyCustomControlList.MarginsChanged(Sender: TObject);
begin
  LayoutChanged;
  Invalidate;
end;

procedure TTyCustomControlList.SetColumnLayout(AValue: TTyControlListColumnLayout);
begin
  if FColumnLayout = AValue then Exit;
  FColumnLayout := AValue;
  FScrollPos := 0;
  LayoutChanged;
  Invalidate;
end;

procedure TTyCustomControlList.SetMultiSelect(AValue: Boolean);
begin
  if FMultiSelect = AValue then Exit;
  FMultiSelect := AValue;
  BitsClear;
  if FMultiSelect and (FItemIndex >= 0) then BitSet(FItemIndex, True);
  RepaintKeep;
end;

procedure TTyCustomControlList.SetMarkDisabledItem(AValue: Boolean);
begin
  if FMarkDisabledItem = AValue then Exit;
  FMarkDisabledItem := AValue;
  Invalidate;
end;

procedure TTyCustomControlList.SetSelOptions(AValue: TTyControlListSelectionOptions);
begin
  FSelOptions.Assign(AValue);
end;

function TTyCustomControlList.GetItemColor: TColor;
var
  c: TTyColor;
begin
  if OwnStyleColor(TyControlListItemColorToken, c) and (TyAlphaOf(c) > 0) then
    Result := TyColorToLCL(c)
  else
    Result := clDefault;
end;

procedure TTyCustomControlList.SetItemColor(AValue: TColor);
var
  rgb: TColor;
begin
  if GetItemColor = AValue then Exit;
  if (AValue = clDefault) or (AValue = clNone) then
    StyleOverride := TyOverrideWith(StyleOverride, TyControlListItemColorToken, '')
  else
  begin
    rgb := ColorToRGB(AValue);
    StyleOverride := TyOverrideWith(StyleOverride, TyControlListItemColorToken,
      Format('#%.2X%.2X%.2X', [Red(rgb), Green(rgb), Blue(rgb)]));
  end;
end;

{ ---- selection ---- }

function TTyCustomControlList.BitGet(AIndex: Integer): Boolean;
var
  w: Integer;
begin
  w := AIndex shr 5;
  Result := (AIndex >= 0) and (w < Length(FSelBits)) and
    ((FSelBits[w] and (LongWord(1) shl (AIndex and 31))) <> 0);
end;

procedure TTyCustomControlList.BitSet(AIndex: Integer; AValue: Boolean);
var
  w: Integer;
begin
  if (AIndex < 0) or (AIndex >= FItemCount) then Exit;
  w := AIndex shr 5;
  if w >= Length(FSelBits) then
  begin
    if not AValue then Exit;
    SetLength(FSelBits, (FItemCount + 31) shr 5);   // zeroed by SetLength
  end;
  if AValue then
    FSelBits[w] := FSelBits[w] or (LongWord(1) shl (AIndex and 31))
  else
    FSelBits[w] := FSelBits[w] and not (LongWord(1) shl (AIndex and 31));
end;

procedure TTyCustomControlList.BitsClear;
begin
  if Length(FSelBits) > 0 then FillDWord(FSelBits[0], Length(FSelBits), 0);
end;

procedure TTyCustomControlList.BitsRange(ALo, AHi: Integer; AValue: Boolean);
var
  i: Integer;
begin
  if ALo > AHi then begin i := ALo; ALo := AHi; AHi := i; end;
  if ALo < 0 then ALo := 0;
  if AHi > FItemCount - 1 then AHi := FItemCount - 1;
  for i := ALo to AHi do BitSet(i, AValue);
end;

function TTyCustomControlList.GetSelected(AIndex: Integer): Boolean;
begin
  if FMultiSelect then
    Result := BitGet(AIndex)
  else
    Result := (AIndex >= 0) and (AIndex = FItemIndex);
end;

procedure TTyCustomControlList.SetSelected(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= FItemCount) then Exit;
  if GetSelected(AIndex) = AValue then Exit;
  if FMultiSelect then
  begin
    BitSet(AIndex, AValue);
    UpdateItem(AIndex);
  end
  else if AValue then
    ItemIndex := AIndex
  else
    ItemIndex := -1;
end;

function TTyCustomControlList.GetSelectedCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  if not FMultiSelect then
  begin
    if FItemIndex >= 0 then Result := 1;
    Exit;
  end;
  for i := 0 to High(FSelBits) do
    Inc(Result, PopCnt(FSelBits[i]));
end;

procedure TTyCustomControlList.ClearSelection;
begin
  BitsClear;
  FAnchor := -1;
  if FItemIndex <> -1 then
    ItemIndex := -1
  else
    RepaintKeep;
end;

procedure TTyCustomControlList.SelectAll;
begin
  if not FMultiSelect or (FItemCount = 0) then Exit;
  SetLength(FSelBits, (FItemCount + 31) shr 5);
  FillDWord(FSelBits[0], Length(FSelBits), $FFFFFFFF);
  { The bits past the last item stay clear, so the count is the count of items. }
  if (FItemCount and 31) <> 0 then
    FSelBits[High(FSelBits)] := (LongWord(1) shl (FItemCount and 31)) - 1;
  RepaintKeep;
end;

{ ---- items ---- }

function TTyCustomControlList.IsItemEnabled(AIndex: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnEnableItem) then FOnEnableItem(Self, AIndex, Result);
end;

function TTyCustomControlList.IsControlVisible(AIndex: Integer; AControl: TControl): Boolean;
begin
  if AControl = nil then Exit(False);
  Result := AControl.Visible;
  if Assigned(FOnShowControl) then FOnShowControl(Self, AIndex, AControl, Result);
end;

function TTyCustomControlList.IsControlEnabled(AIndex: Integer; AControl: TControl): Boolean;
begin
  if AControl = nil then Exit(False);
  Result := AControl.Enabled;
  if Assigned(FOnEnableControl) then FOnEnableControl(Self, AIndex, AControl, Result);
end;

function TTyCustomControlList.GetItemState(AIndex: Integer): TOwnerDrawState;
begin
  Result := [];
  if csDesigning in ComponentState then Exit;
  if not IsItemEnabled(AIndex) then Exit([odDisabled]);
  if GetSelected(AIndex) then
  begin
    Include(Result, odSelected);
    if Focused then Include(Result, odFocused);
  end;
  if AIndex = FHotIndex then Include(Result, odHotLight);
end;

procedure TTyCustomControlList.DoChange;
begin
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyCustomControlList.DoItemClick;
begin
  if Assigned(FOnItemClick) then FOnItemClick(Self);
end;

procedure TTyCustomControlList.DoBeforeDrawItem(AIndex: Integer; ACanvas: TCanvas;
  const ARect: TRect; AState: TOwnerDrawState);
begin
  if Assigned(FOnBeforeDrawItem) then FOnBeforeDrawItem(Self, ACanvas, AIndex, ARect, AState);
end;

procedure TTyCustomControlList.DoAfterDrawItem(AIndex: Integer; ACanvas: TCanvas;
  const ARect: TRect; AState: TOwnerDrawState);
begin
  if Assigned(FOnAfterDrawItem) then FOnAfterDrawItem(Self, ACanvas, AIndex, ARect, AState);
end;

{ ---- layout ---- }

function TTyCustomControlList.InternalColumnLayout: TTyControlListColumnLayout;
begin
  if FItemWidth = 0 then Result := cltSingle else Result := FColumnLayout;
end;

function TTyCustomControlList.ScrollBarThickness: Integer;
begin
  Result := MulDiv(ActiveController.Metric('--scrollbar-size', TyScrollbarSize),
    Font.PixelsPerInch, 96);
  if Result < 1 then Result := 1;
end;

procedure TTyCustomControlList.ComputeLayout(out L: TLayout; AVBar, AHBar: Boolean);
var
  S: TTyStyleSet;
  ppi, thick, cw, chh: Integer;
  mode: TTyControlListColumnLayout;
begin
  L := Default(TLayout);
  ppi := Font.PixelsPerInch;
  S := ScrollBarFrameStyle;
  thick := ScrollBarThickness;
  L.Content := Rect(MulDiv(S.Padding.Left, ppi, 96), MulDiv(S.Padding.Top, ppi, 96),
    ClientWidth - MulDiv(S.Padding.Right, ppi, 96), ClientHeight - MulDiv(S.Padding.Bottom, ppi, 96));
  if AVBar then
  begin
    if IsRightToLeft then L.Content.Left := Math.Max(L.Content.Left, thick)
    else L.Content.Right := Math.Min(L.Content.Right, ClientWidth - thick);
  end;
  if AHBar then L.Content.Bottom := Math.Min(L.Content.Bottom, ClientHeight - thick);
  if L.Content.Right < L.Content.Left then L.Content.Right := L.Content.Left;
  if L.Content.Bottom < L.Content.Top then L.Content.Bottom := L.Content.Top;
  L.MarL := MulDiv(FItemMargins.Left, ppi, 96);
  L.MarT := MulDiv(FItemMargins.Top, ppi, 96);
  L.IH := Math.Max(1, MulDiv(FItemHeight, ppi, 96));
  L.CH := L.IH + L.MarT + MulDiv(FItemMargins.Bottom, ppi, 96);
  if FItemWidth > 0 then
  begin
    L.IW := Math.Max(1, MulDiv(FItemWidth, ppi, 96));
    L.CW := L.IW + L.MarL + MulDiv(FItemMargins.Right, ppi, 96);
  end
  else
  begin
    L.CW := Math.Max(1, L.Content.Right - L.Content.Left);
    L.IW := Math.Max(1, L.CW - L.MarL - MulDiv(FItemMargins.Right, ppi, 96));
  end;
  cw := Math.Max(1, L.Content.Right - L.Content.Left);
  chh := Math.Max(1, L.Content.Bottom - L.Content.Top);
  mode := InternalColumnLayout;
  L.Horizontal := mode = cltMultiLeftToRight;
  L.Cols := 1;
  L.Rows := 1;
  case mode of
    cltSingle:
      L.Lines := FItemCount;
    cltMultiTopToBottom:
      begin
        L.Cols := Math.Max(1, cw div L.CW);
        L.Lines := (FItemCount + L.Cols - 1) div L.Cols;
      end;
    cltMultiLeftToRight:
      begin
        L.Rows := Math.Max(1, chh div L.CH);
        L.Lines := (FItemCount + L.Rows - 1) div L.Rows;
      end;
  end;
  if L.Horizontal then
  begin
    L.Extent := Int64(L.Lines) * L.CW;
    L.Viewport := cw;
  end
  else
  begin
    L.Extent := Int64(L.Lines) * L.CH;
    L.Viewport := chh;
  end;
end;

function TTyCustomControlList.Layout: TLayout;
begin
  if not FLayoutValid then SyncBars;
  Result := FLayout;
end;

procedure TTyCustomControlList.LayoutChanged;
begin
  FLayoutValid := False;
  if ([csLoading, csDestroying] * ComponentState = []) then SyncBars;
end;

function TTyCustomControlList.MaxScroll: Integer;
var
  L: TLayout;
  m: Int64;
begin
  L := Layout;
  m := L.Extent - L.Viewport;
  if m < 0 then m := 0;
  if m > High(Integer) then m := High(Integer);
  Result := Integer(m);
end;

procedure TTyCustomControlList.SyncBars;
var
  L: TLayout;
  wantV, wantH: Boolean;
  pass: Integer;
  m: Int64;
begin
  if FSyncingBars then Exit;
  FSyncingBars := True;
  try
    { The two bars' gutters change what fits; two passes settle it (TTyListBox's reasoning). }
    wantV := False;
    wantH := False;
    if csDesigning in ComponentState then
      ComputeLayout(L, False, False)
    else
      for pass := 1 to 2 do
      begin
        ComputeLayout(L, wantV, wantH);
        if L.Horizontal then wantH := L.Extent > L.Viewport
        else wantV := L.Extent > L.Viewport;
      end;
    FLayout := L;
    FLayoutValid := True;
    m := L.Extent - L.Viewport;
    if m < 0 then m := 0;
    if m > High(Integer) then m := High(Integer);
    if FScrollPos > m then FScrollPos := Integer(m);
    if FScrollPos < 0 then FScrollPos := 0;
    if csDesigning in ComponentState then Exit;
    if wantV and (FVBar = nil) then
    begin
      FAddingInternal := True;
      try
        FVBar := TTyScrollBar.Create(Self);
        FVBar.ControlStyle := FVBar.ControlStyle + [csNoDesignVisible];
        FVBar.Kind := sbVertical;
        FVBar.TabStop := False;
        FVBar.AnimationsEnabled := False;
        FVBar.OnChange := @BarChanged;
        FVBar.Parent := Self;
      finally
        FAddingInternal := False;
      end;
    end;
    if wantH and (FHBar = nil) then
    begin
      FAddingInternal := True;
      try
        FHBar := TTyScrollBar.Create(Self);
        FHBar.ControlStyle := FHBar.ControlStyle + [csNoDesignVisible];
        FHBar.Kind := sbHorizontal;
        FHBar.TabStop := False;
        FHBar.AnimationsEnabled := False;
        FHBar.OnChange := @BarChanged;
        FHBar.Parent := Self;
      finally
        FAddingInternal := False;
      end;
    end;
    if FVBar <> nil then
    begin
      if wantV then
      begin
        if IsRightToLeft then FVBar.Align := alLeft else FVBar.Align := alRight;
        FVBar.Width := ScrollBarThickness;
        FVBar.Controller := Controller;
        FVBar.Min := 0;
        FVBar.Max := Integer(m);
        FVBar.PageSize := Math.Max(1, L.Viewport);
        FVBar.SmallChange := Math.Max(1, L.CH);
        FVBar.LargeChange := Math.Max(1, L.Viewport - L.CH);
        FVBar.Position := FScrollPos;
      end;
      FVBar.Visible := wantV;
    end;
    if FHBar <> nil then
    begin
      if wantH then
      begin
        FHBar.Align := alBottom;
        FHBar.Height := ScrollBarThickness;
        FHBar.Controller := Controller;
        FHBar.MirrorHorizontal := IsRightToLeft;
        FHBar.Min := 0;
        FHBar.Max := Integer(m);
        FHBar.PageSize := Math.Max(1, L.Viewport);
        FHBar.SmallChange := Math.Max(1, L.CW);
        FHBar.LargeChange := Math.Max(1, L.Viewport - L.CW);
        FHBar.Position := FScrollPos;
      end;
      FHBar.Visible := wantH;
    end;
  finally
    FSyncingBars := False;
  end;
end;

procedure TTyCustomControlList.BarChanged(Sender: TObject);
begin
  if FSyncingBars then Exit;
  SetScrollPos(TTyScrollBar(Sender).Position);
end;

procedure TTyCustomControlList.SetScrollPos(AValue: Integer);
var
  m: Integer;
begin
  m := MaxScroll;
  if AValue > m then AValue := m;
  if AValue < 0 then AValue := 0;
  if FScrollPos = AValue then Exit;
  FScrollPos := AValue;
  FSyncingBars := True;
  try
    if (FVBar <> nil) and FVBar.Visible then FVBar.Position := FScrollPos;
    if (FHBar <> nil) and FHBar.Visible then FHBar.Position := FScrollPos;
  finally
    FSyncingBars := False;
  end;
  { The item under a pointer that did not move is another one now. }
  if FMouseKnown then UpdateHot(FMousePos.X, FMousePos.Y);
  RepaintKeep;
end;

function TTyCustomControlList.CellRect(AIndex: Integer; const L: TLayout): TRect;
var
  line, pos: Integer;
  x, y: Int64;
begin
  case InternalColumnLayout of
    cltMultiLeftToRight:
      begin
        line := AIndex div L.Rows;
        pos := AIndex mod L.Rows;
        x := Int64(line) * L.CW - FScrollPos;
        y := Int64(pos) * L.CH;
      end;
    cltMultiTopToBottom:
      begin
        line := AIndex div L.Cols;
        pos := AIndex mod L.Cols;
        x := Int64(pos) * L.CW;
        y := Int64(line) * L.CH - FScrollPos;
      end;
  else
    x := 0;
    y := Int64(AIndex) * L.CH - FScrollPos;
  end;
  { Far outside the viewport is outside it all the same; keep the numbers Integers. }
  x := EnsureRange(x, -$3FFFFFFF, $3FFFFFFF);
  y := EnsureRange(y, -$3FFFFFFF, $3FFFFFFF);
  Result := Rect(L.Content.Left + Integer(x), L.Content.Top + Integer(y),
    L.Content.Left + Integer(x) + L.CW, L.Content.Top + Integer(y) + L.CH);
  { Right to left, the cells are mirrored inside the viewport (the item's controls are not). }
  if IsRightToLeft then
  begin
    x := Result.Left - L.Content.Left;
    Result.Right := L.Content.Right - Integer(x);
    Result.Left := Result.Right - L.CW;
  end;
end;

function TTyCustomControlList.ItemRect(AIndex: Integer): TRect;
var
  L: TLayout;
begin
  if (AIndex < 0) or (AIndex >= FItemCount) then Exit(Rect(0, 0, 0, 0));
  L := Layout;
  Result := CellRect(AIndex, L);
  if IsRightToLeft then
    Result.Left := Result.Right - L.MarL - L.IW
  else
    Inc(Result.Left, L.MarL);
  Inc(Result.Top, L.MarT);
  Result.Right := Result.Left + L.IW;
  Result.Bottom := Result.Top + L.IH;
end;

procedure TTyCustomControlList.VisibleRange(const L: TLayout; out AFirst, ALast: Integer);
var
  first, last: Int64;
  per: Integer;
begin
  AFirst := 0;
  ALast := -1;
  if FItemCount = 0 then Exit;
  if L.Horizontal then
  begin
    per := L.Rows;
    first := FScrollPos div L.CW;
    last := (Int64(FScrollPos) + L.Viewport - 1) div L.CW;
  end
  else
  begin
    per := L.Cols;
    first := FScrollPos div L.CH;
    last := (Int64(FScrollPos) + L.Viewport - 1) div L.CH;
  end;
  AFirst := Integer(Math.Min(Int64(FItemCount - 1), first * per));
  ALast := Integer(Math.Min(Int64(FItemCount - 1), (last + 1) * per - 1));
end;

function TTyCustomControlList.ItemAtPos(X, Y: Integer): Integer;
var
  L: TLayout;
  first, last, i: Integer;
begin
  Result := -1;
  if csDesigning in ComponentState then Exit;
  L := Layout;
  if not PtInRect(L.Content, Point(X, Y)) then Exit;
  VisibleRange(L, first, last);
  for i := first to last do
    if PtInRect(ItemRect(i), Point(X, Y)) then Exit(i);
end;

function TTyCustomControlList.ItemControlAtPos(AIndex, X, Y: Integer): TControl;
var
  r: TRect;
  i: Integer;
  c: TControl;
  p: TPoint;
begin
  Result := nil;
  if (AIndex < 0) or (AIndex >= FItemCount) or (FTemplate = nil) then Exit;
  r := ItemRect(AIndex);
  if not PtInRect(r, Point(X, Y)) then Exit;
  EnsureTemplateSize(Layout);
  p := Point(X - r.Left, Y - r.Top);
  { Topmost first. }
  for i := FTemplate.ControlCount - 1 downto 0 do
  begin
    c := FTemplate.Controls[i];
    if PtInRect(c.BoundsRect, p) and IsControlVisible(AIndex, c) and
       IsControlEnabled(AIndex, c) then
      Exit(c);
  end;
end;

procedure TTyCustomControlList.EnsureTemplateSize(const L: TLayout);
begin
  if FTemplate = nil then Exit;
  if (FTemplate.Width <> L.IW) or (FTemplate.Height <> L.IH) then
  begin
    FTemplate.SetBounds(0, 0, L.IW, L.IH);
    FTemplate.Relayout;
  end;
end;

procedure TTyCustomControlList.ScrollIntoView(AIndex: Integer);
var
  L: TLayout;
  r: TRect;
  lo, hi: Integer;
begin
  if (AIndex < 0) or (AIndex >= FItemCount) then Exit;
  L := Layout;
  r := CellRect(AIndex, L);
  if L.Horizontal then
  begin
    if IsRightToLeft then
    begin
      lo := L.Content.Right - r.Right;
      hi := L.Content.Right - r.Left;
    end
    else
    begin
      lo := r.Left - L.Content.Left;
      hi := r.Right - L.Content.Left;
    end;
  end
  else
  begin
    lo := r.Top - L.Content.Top;
    hi := r.Bottom - L.Content.Top;
  end;
  if lo < 0 then
    SetScrollPos(FScrollPos + lo)
  else if hi > L.Viewport then
    SetScrollPos(FScrollPos + Math.Min(lo, hi - L.Viewport));
end;

procedure TTyCustomControlList.MakeItemVisible(AIndex: Integer);
begin
  ScrollIntoView(AIndex);
end;

procedure TTyCustomControlList.Resize;
begin
  inherited Resize;
  LayoutChanged;
end;

procedure TTyCustomControlList.CMBiDiModeChanged(var Message: TLMessage);
begin
  inherited;
  SyncTemplateFont;
  LayoutChanged;
  Invalidate;
end;

{ ---- painting ---- }

procedure TTyCustomControlList.Invalidate;
begin
  if FPainting then Exit;   // a template control told of a change while a row is painted
  if FKeepCache = 0 then DropRowCache;
  inherited Invalidate;
end;

procedure TTyCustomControlList.RepaintKeep;
begin
  Inc(FKeepCache);
  try
    Invalidate;
  finally
    Dec(FKeepCache);
  end;
end;

procedure TTyCustomControlList.PointerStateChanged;
begin
  { Hover on the list changes its frame, not its rows. }
  RepaintKeep;
end;

procedure TTyCustomControlList.DoEnter;
begin
  Inc(FKeepCache);
  try
    inherited DoEnter;
  finally
    Dec(FKeepCache);
  end;
  RepaintKeep;
end;

procedure TTyCustomControlList.DoExit;
begin
  Inc(FKeepCache);
  try
    inherited DoExit;
  finally
    Dec(FKeepCache);
  end;
  RepaintKeep;
end;

procedure TTyCustomControlList.UpdateItem(AIndex: Integer);
var
  i: Integer;
  r: TRect;
begin
  for i := 0 to High(FRows) do
    if FRows[i].Index = AIndex then FRows[i].Index := -1;
  if not HandleAllocated or FPainting then
  begin
    RepaintKeep;
    Exit;
  end;
  r := CellRect(AIndex, Layout);
  { The whole control when the row cannot be told apart (it is cheap: the other rows are kept). }
  if IntersectRect(r, r, Layout.Content) then
    InvalidateRect(Handle, @r, False)
  else
    Exit;
end;

procedure TTyCustomControlList.DropRowCache;
var
  i: Integer;
begin
  for i := 0 to High(FRows) do
    FRows[i].Index := -1;
end;

function TTyCustomControlList.StateKey(const AState: TOwnerDrawState): Integer;
begin
  Result := 0;
  if odSelected in AState then Result := Result or 1;
  if odFocused in AState then Result := Result or 2;
  if odHotLight in AState then Result := Result or 4;
  if odDisabled in AState then Result := Result or 8;
  if not IsEnabled then Result := Result or 16;
end;

function TTyCustomControlList.FindRow(AIndex, AW, AH, AState: Integer): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FRows) do
    with FRows[i] do
      if (Index = AIndex) and (W = AW) and (H = AH) and (State = AState) then Exit(i);
  Result := -1;
end;

function TTyCustomControlList.AcquireRow(AIndex, AW, AH, AState: Integer): Integer;
var
  i: Integer;
begin
  { A slot not used in this paint: a dropped one, or one whose row is off screen now. }
  Result := -1;
  for i := 0 to High(FRows) do
    if not FRows[i].Used then begin Result := i; Break; end;
  if Result < 0 then
  begin
    Result := Length(FRows);
    SetLength(FRows, Result + 1);
    FRows[Result].Bmp := nil;
  end;
  with FRows[Result] do
  begin
    if Bmp = nil then
    begin
      Bmp := TBitmap.Create;
      { Opaque and blitted without compositing: pf24bit (TTyPaintCache's GTK2 note). }
      Bmp.PixelFormat := pf24bit;
    end;
    if (Bmp.Width <> AW) or (Bmp.Height <> AH) then Bmp.SetSize(AW, AH);
    Index := AIndex;
    W := AW;
    H := AH;
    State := AState;
    Used := True;
  end;
end;

procedure TTyCustomControlList.ReleaseUnusedRows;
var
  i, keep, n: Integer;
begin
  { The rows not on screen give their picture up, and slots beyond twice a screenful go. }
  keep := 0;
  for i := 0 to High(FRows) do
    if FRows[i].Used then Inc(keep);
  n := 0;
  for i := 0 to High(FRows) do
    if not FRows[i].Used then
    begin
      FRows[i].Index := -1;
      Inc(n);
      if n > keep + 4 then FreeAndNil(FRows[i].Bmp);
    end;
end;

function TTyCustomControlList.ItemTyStates(const AState: TOwnerDrawState): TTyStateSet;
begin
  Result := [];
  if odDisabled in AState then Exit([tysDisabled]);
  if odHotLight in AState then Include(Result, tysHover);
  if odSelected in AState then
  begin
    Include(Result, tysActive);
    if odFocused in AState then Include(Result, tysFocused);
  end;
  if Result = [] then Result := [tysNormal];
end;

procedure TTyCustomControlList.ItemLook(const AState: TOwnerDrawState; out AFill: TTyFill;
  out AInk: TTyColor; out ACorners: TTyCorners);
var
  st: TTyStyleSet;
  states: TTyStateSet;
  c: TTyColor;
  a, slot: Integer;
begin
  states := ItemTyStates(AState);
  st := PartStyle(GetItemStyleTypeKey, '', states, not (tysActive in states));
  AFill := Default(TTyFill);
  if tpBackground in st.Present then AFill := st.Background;
  AInk := st.TextColor;
  ACorners := TyEffectiveCorners(st);
  { The tokens the properties are views of: the strongest state first. slot: 0 hot, 1 selected,
    2 focused (selected with the focus); -1 at rest. }
  slot := -1;
  if (odSelected in AState) and (odFocused in AState) then slot := 2
  else if odSelected in AState then slot := 1
  else if odHotLight in AState then slot := 0;
  if odDisabled in AState then slot := -1;
  if slot >= 0 then
  begin
    if TokenColor(Self, CSelColorTokens[slot], c) or
       ((slot = 2) and TokenColor(Self, CSelColorTokens[1], c)) then
    begin
      AFill := Default(TTyFill);
      AFill.Kind := tfkSolid;
      AFill.Color := c;
    end;
    if TokenColor(Self, CSelColorTokens[slot + 3], c) or
       ((slot = 2) and TokenColor(Self, CSelColorTokens[4], c)) then
      AInk := c;
    a := StyleMetric(CSelAlphaTokens[slot], 255);
    if (a < 255) and (AFill.Kind = tfkSolid) then
      AFill.Color := WithAlpha(AFill.Color, TyAlphaOf(AFill.Color) * EnsureRange(a, 0, 255) div 255);
  end
  else if not (odDisabled in AState) and TokenColor(Self, TyControlListItemColorToken, c) then
  begin
    AFill := Default(TTyFill);
    AFill.Kind := tfkSolid;
    AFill.Color := c;
  end;
end;

procedure TTyCustomControlList.ListGround(const ARect: TRect; out AFill: TTyFill);
begin
  { What the list shows under the item at ARect (client coordinates), opaque, laid over a rect
    the item's size. }
  if not TyStyledBackdropFill(Self, ScrollBarFrameStyle, ARect, AFill) then
  begin
    AFill := Default(TTyFill);
    AFill.Kind := tfkSolid;
    AFill.Color := LclToTy(clWindow);
  end;
end;

procedure TTyCustomControlList.PaintTemplateControls(ACanvas: TCanvas; AIndex: Integer;
  const AState: TOwnerDrawState; AInk: TTyColor; AUseInk: Boolean);
var
  i, saved: Integer;
  c: TControl;
  dc: HDC;
  wasEnabled, nowEnabled: Boolean;
  inkColor, oldColor: TColor;
  inked: Boolean;
begin
  dc := ACanvas.Handle;
  inkColor := TyColorToLCL(AInk);
  for i := 0 to FTemplate.ControlCount - 1 do
  begin
    c := FTemplate.Controls[i];
    if not (c is TGraphicControl) then Continue;
    if (c.Width <= 0) or (c.Height <= 0) then Continue;
    if not IsControlVisible(AIndex, c) then Continue;
    { The control as this item has it: enabled or not (OnEnableControl), in the item's ink. }
    wasEnabled := c.Enabled;
    nowEnabled := IsControlEnabled(AIndex, c);
    if nowEnabled <> wasEnabled then c.Enabled := nowEnabled;
    inked := AUseInk and ((c is TCustomLabel) or (c is TTyCustomLabel));
    oldColor := c.Font.Color;
    if inked and (oldColor <> inkColor) then c.Font.Color := inkColor
    else inked := False;
    try
      saved := SaveDC(dc);
      try
        MoveWindowOrg(dc, c.Left, c.Top);
        IntersectClipRect(dc, 0, 0, c.Width, c.Height);
        c.Perform(LM_PAINT, WParam(dc), 0);
      finally
        RestoreDC(dc, saved);
      end;
    finally
      if inked then c.Font.Color := oldColor;
      if c.Enabled <> wasEnabled then c.Enabled := wasEnabled;
    end;
  end;
end;

procedure TTyCustomControlList.RenderItem(ACanvas: TCanvas; AIndex, AW, AH: Integer;
  const AState: TOwnerDrawState; const AClientRect: TRect; AFillGround: Boolean);
var
  P: TTyPainter;
  fill, ground: TTyFill;
  ink, under: TTyColor;
  corners: TTyCorners;
  r: TRect;
  veil: TTyFill;
  op: Single;
  dimmed, useInk: Boolean;
  rest: TTyFill;
  restInk: TTyColor;
  restCorners: TTyCorners;
begin
  Inc(FRendered);
  r := Rect(0, 0, AW, AH);
  ItemLook(AState, fill, ink, corners);
  ListGround(AClientRect, ground);
  { 1. The ground (a kept picture starts with nothing) and the item's own fill. }
  if AFillGround or (TyAlphaOf(fill.Color) > 0) or (fill.Kind <> tfkSolid) then
  begin
    P := TTyPainter.Create;
    try
      P.BeginPaint(ACanvas, r, Font.PixelsPerInch);
      if AFillGround then P.FillBackground(r, ground, 0);
      if (fill.Kind <> tfkNone) and ((fill.Kind <> tfkSolid) or (TyAlphaOf(fill.Color) > 0)) then
        P.FillBackground(r, fill, corners);
      P.EndPaint;
    finally
      P.Free;
    end;
  end;
  { What the item's controls stand on (ITyBackgroundHost): the item's fill over the list's. }
  FTemplate.FGround := ground;
  if (fill.Kind = tfkSolid) and (TyAlphaOf(fill.Color) > 0) then
  begin
    if ground.Kind = tfkSolid then under := ground.Color
    else under := TyFillCentreColor(ground, r);
    FTemplate.FGround := Default(TTyFill);
    FTemplate.FGround.Kind := tfkSolid;
    FTemplate.FGround.Color := Blend(under, fill.Color);
  end
  else if (fill.Kind = tfkLinearGradient) then
    FTemplate.FGround := fill;
  FTemplate.FHasGround := True;
  { 2. The application fills the template from its data, and may draw under the controls; a
    control that sizes itself to what it was given is laid out again. }
  DoBeforeDrawItem(AIndex, ACanvas, r, AState);
  if FTemplate.HasAutoSized then FTemplate.Relayout;
  { 3. The controls. A label takes the item's ink in a state whose ink is not the resting one. }
  useInk := False;
  if FSelOptions.UseFontColorForLabels and ([odSelected, odHotLight] * AState <> []) and
     not (odDisabled in AState) then
  begin
    ItemLook([], rest, restInk, restCorners);
    useInk := restInk <> ink;
  end;
  PaintTemplateControls(ACanvas, AIndex, AState, ink, useInk);
  { 4. An item turned off (or a list turned off) fades toward the ground, as far as the theme's
    disabled opacity says. }
  dimmed := (FMarkDisabledItem and (odDisabled in AState)) or not IsEnabled;
  if dimmed then
  begin
    { The item's own :disabled opacity, else the list's (a list box fades by the theme's
      --disabled-opacity); a theme with neither does not fade. }
    op := 1;
    with StyleInState([tysDisabled]) do
      if tpOpacity in Present then op := Opacity;
    if odDisabled in AState then
      with PartStyle(GetItemStyleTypeKey, '', [tysDisabled], True) do
        if tpOpacity in Present then op := Opacity;
    if op < 1 then
    begin
      veil := Default(TTyFill);
      veil.Kind := tfkSolid;
      if ground.Kind = tfkSolid then veil.Color := ground.Color
      else veil.Color := TyFillCentreColor(ground, r);
      veil.Color := WithAlpha(veil.Color, Round((1 - EnsureRange(op, 0, 1)) * 255));
      P := TTyPainter.Create;
      try
        P.BeginPaint(ACanvas, r, Font.PixelsPerInch);
        P.FillBackground(r, veil, 0);
        P.EndPaint;
      finally
        P.Free;
      end;
    end;
  end;
  { 5. Over everything. }
  DoAfterDrawItem(AIndex, ACanvas, r, AState);
  FTemplate.FHasGround := False;
end;

procedure TTyCustomControlList.PaintRuntime(ACanvas: TCanvas);
var
  P: TTyPainter;
  S: TTyStyleSet;
  L: TLayout;
  first, last, i, slot, savedOuter, savedRow, key: Integer;
  cell, item, ir: TRect;
  st: TOwnerDrawState;
  dc: HDC;
  cache: Boolean;
  sc: TTyCanvasScale;
begin
  L := Layout;
  S := ScrollBarFrameStyle;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, Rect(0, 0, ClientWidth, ClientHeight), Font.PixelsPerInch);
    DrawFrame(P, Rect(0, 0, ClientWidth, ClientHeight), S);
    P.EndPaint;
  finally
    P.Free;
  end;
  if FTemplate = nil then Exit;
  EnsureTemplateSize(L);
  dc := ACanvas.Handle;
  sc := TyCanvasDeviceScale(ACanvas);
  { A kept picture is drawn 1:1; on a canvas in layout units of a Retina screen it would be
    stretched, so there every row is painted where it shows. }
  cache := FRowCache and ((sc.Scale <= 1) or sc.DeviceUnits);
  for i := 0 to High(FRows) do FRows[i].Used := False;
  savedOuter := SaveDC(dc);
  FPainting := True;
  try
    IntersectClipRect(dc, L.Content.Left, L.Content.Top, L.Content.Right, L.Content.Bottom);
    if Assigned(FOnBeforeDrawItems) then FOnBeforeDrawItems(Self, ACanvas, L.Content);
    VisibleRange(L, first, last);
    for i := first to last do
    begin
      cell := CellRect(i, L);
      if not IntersectRect(ir, cell, L.Content) then Continue;
      item := ItemRect(i);
      st := GetItemState(i);
      FPaintIndex := i;
      if cache then
      begin
        key := StateKey(st);
        slot := FindRow(i, L.IW, L.IH, key);
        if slot < 0 then
        begin
          slot := AcquireRow(i, L.IW, L.IH, key);
          RenderItem(FRows[slot].Bmp.Canvas, i, L.IW, L.IH, st, item, True);
        end
        else
          FRows[slot].Used := True;
        ACanvas.Draw(item.Left, item.Top, FRows[slot].Bmp);
      end
      else
      begin
        savedRow := SaveDC(dc);
        try
          MoveWindowOrg(dc, item.Left, item.Top);
          IntersectClipRect(dc, 0, 0, L.IW, L.IH);
          RenderItem(ACanvas, i, L.IW, L.IH, st, item, False);
        finally
          RestoreDC(dc, savedRow);
        end;
      end;
    end;
    FPaintIndex := -1;
    if Assigned(FOnAfterDrawItems) then FOnAfterDrawItems(Self, ACanvas, L.Content);
  finally
    FPaintIndex := -1;
    FPainting := False;
    RestoreDC(dc, savedOuter);
  end;
  if cache then ReleaseUnusedRows else DropRowCache;
end;

procedure TTyCustomControlList.PaintDesign(ACanvas: TCanvas);
var
  P: TTyPainter;
  S: TTyStyleSet;
  R, tpl: TRect;
  ink: TTyColor;
  x, step, h: Integer;
  fill, ground: TTyFill;
  ink2: TTyColor;
  corners: TTyCorners;
begin
  R := Rect(0, 0, ClientWidth, ClientHeight);
  S := CurrentStyle;
  tpl := Rect(0, 0, 0, 0);
  AdjustClientRect(tpl);   // the item area in the designer
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, R, Font.PixelsPerInch);
    DrawFrame(P, R, S);
    { Only the item is designed: the box is hatched, the item area drawn over it as an item at
      rest, outlined. }
    ink := S.TextColor;
    step := Math.Max(4, P.Scale(8));
    h := R.Bottom - R.Top;
    P.BeginPath;
    x := R.Left - h;
    while x < R.Right do
    begin
      P.MoveTo(x, R.Bottom);
      P.LineTo(x + h, R.Top);
      Inc(x, step);
    end;
    P.StrokePath(WithAlpha(ink, 40), 1);
    ListGround(tpl, ground);
    P.FillBackground(tpl, ground, 0);
    ItemLook([], fill, ink2, corners);
    if (fill.Kind <> tfkSolid) or (TyAlphaOf(fill.Color) > 0) then
      P.FillBackground(tpl, fill, corners);
    P.StrokeBorder(tpl, 0, 1, WithAlpha(ink, 120));
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomControlList.RenderTo(ACanvas: TCanvas);
begin
  if (ClientWidth <= 0) or (ClientHeight <= 0) then Exit;
  if csDesigning in ComponentState then
    PaintDesign(ACanvas)
  else
    PaintRuntime(ACanvas);
end;

procedure TTyCustomControlList.Paint;
begin
  RenderTo(Canvas);
end;

{ ---- interaction ---- }

procedure TTyCustomControlList.SetHotState(AIndex: Integer; AControl: TControl);
var
  oldIndex: Integer;
  oldControl: TControl;
  hotButton: Boolean;
begin
  if (AIndex = FHotIndex) and (AControl = FHotControl) then Exit;
  oldIndex := FHotIndex;
  oldControl := FHotControl;
  hotButton := (oldControl is TTyCustomControlListButton) or (AControl is TTyCustomControlListButton);
  FHotIndex := AIndex;
  FHotControl := AControl;
  if (oldControl <> AControl) then
  begin
    if oldControl is TTyCustomControlListButton then
      TControlAccess(oldControl).MouseLeave;
    { A handler may remove a template control. RemoveControl clears FHotControl. }
    if FHotControl is TTyCustomControlListButton then
      TControlAccess(FHotControl).MouseEnter;
    if FHotControl <> nil then
      TyLendCursor(Self, FCursorLoan, FHotControl.Cursor <> crDefault, FHotControl.Cursor)
    else
      TyLendCursor(Self, FCursorLoan, False, crDefault);
    Application.CancelHint;
  end;
  if oldIndex <> AIndex then
  begin
    if oldIndex >= 0 then UpdateItem(oldIndex);
    if AIndex >= 0 then UpdateItem(AIndex);
  end
  else if (AIndex >= 0) and hotButton then
    UpdateItem(AIndex);   // the button in the hot item lights or goes out
end;

procedure TTyCustomControlList.UpdateHot(X, Y: Integer);
var
  idx: Integer;
  c: TControl;
begin
  if not IsEnabled then
  begin
    SetHotState(-1, nil);
    Exit;
  end;
  idx := ItemAtPos(X, Y);
  if (idx >= 0) and not IsItemEnabled(idx) then
    c := nil
  else
    c := ItemControlAtPos(idx, X, Y);
  SetHotState(idx, c);
end;

procedure TTyCustomControlList.MouseEnter;
begin
  inherited MouseEnter;
  if FVBar <> nil then FVBar.SetHostHovered(True);
  if FHBar <> nil then FHBar.SetHostHovered(True);
end;

procedure TTyCustomControlList.MouseLeave;
begin
  inherited MouseLeave;
  if FVBar <> nil then FVBar.SetHostHovered(False);
  if FHBar <> nil then FHBar.SetHostHovered(False);
  FMouseKnown := False;
  SetHotState(-1, nil);
end;

procedure TTyCustomControlList.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  r: TRect;
begin
  inherited MouseMove(Shift, X, Y);
  if csDesigning in ComponentState then Exit;
  FMousePos := Point(X, Y);
  FMouseKnown := True;
  UpdateHot(X, Y);
  if (FHotControl is TTyCustomControlListButton) and (FHotIndex >= 0) then
  begin
    r := ItemRect(FHotIndex);
    TControlAccess(FHotControl).MouseMove(Shift, X - r.Left - FHotControl.Left,
      Y - r.Top - FHotControl.Top);
  end;
end;

procedure TTyCustomControlList.ClickItem(AIndex: Integer; AShift: TShiftState);
var
  wasIndex: Integer;
begin
  wasIndex := FItemIndex;
  if FMultiSelect then
  begin
    if (ssShift in AShift) and (FAnchor >= 0) then
    begin
      if not (ssCtrl in AShift) then BitsClear;
      BitsRange(FAnchor, AIndex, True);
    end
    else if ssCtrl in AShift then
    begin
      BitSet(AIndex, not BitGet(AIndex));
      FAnchor := AIndex;
    end
    else
    begin
      BitsClear;
      BitSet(AIndex, True);
      FAnchor := AIndex;
    end;
    FItemIndex := AIndex;
  end
  else
  begin
    FItemIndex := AIndex;
    FAnchor := AIndex;
  end;
  ScrollIntoView(AIndex);
  RepaintKeep;
  if wasIndex <> FItemIndex then DoChange;
end;

procedure TTyCustomControlList.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  idx: Integer;
  c: TControl;
  r: TRect;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (csDesigning in ComponentState) or not IsEnabled then Exit;
  FDownIndex := -1;
  FDownControl := nil;
  if Button <> mbLeft then Exit;
  idx := ItemAtPos(X, Y);
  if (idx < 0) or not IsItemEnabled(idx) then Exit;
  c := ItemControlAtPos(idx, X, Y);
  FDownIndex := idx;
  FDownControl := c;
  if ssDouble in Shift then
  begin
    { The second press of a double click: the item was selected by the first. }
    if not (c is TTyCustomControlListButton) and Assigned(FOnItemDblClick) then
      FOnItemDblClick(Self);
  end
  else
  begin
    ClickItem(idx, Shift);
    DoItemClick;
  end;
  if (FDownControl = c) and (c is TTyCustomControlListButton) then
  begin
    r := ItemRect(idx);
    TControlAccess(c).MouseDown(Button, Shift, X - r.Left - c.Left, Y - r.Top - c.Top);
    UpdateItem(idx);
  end;
end;

procedure TTyCustomControlList.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  idx, downIdx: Integer;
  c, downC: TControl;
  r: TRect;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (csDesigning in ComponentState) or (Button <> mbLeft) then Exit;
  downIdx := FDownIndex;
  downC := FDownControl;
  FDownIndex := -1;
  if (downIdx < 0) or (downC = nil) then Exit;
  { Keep the reference tracked by RemoveControl while the event handlers run.
    A command must never act on a different record after a change of selection. }
  try
    if downC is TTyCustomControlListButton then
    begin
      r := ItemRect(downIdx);
      TControlAccess(downC).MouseUp(Button, Shift, X - r.Left - downC.Left, Y - r.Top - downC.Top);
      UpdateItem(downIdx);
    end;
    idx := ItemAtPos(X, Y);
    if (idx <> downIdx) or (FDownControl <> downC) or not IsEnabled or
       not IsItemEnabled(idx) then Exit;
    c := ItemControlAtPos(idx, X, Y);
    if (c <> downC) or (FDownControl <> downC) or (FItemIndex <> idx) then Exit;
  finally
    FDownControl := nil;
  end;
  TControlAccess(downC).Click;
end;

function TTyCustomControlList.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  L: TLayout;
  step: Integer;
begin
  if not IsEnabled then Exit(False);
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  L := Layout;
  if FSmoothWheel then
    step := Math.Max(1, Mouse.WheelScrollLines * Abs(WheelDelta) * 4 div 120)
  else
  begin
    if L.Horizontal then step := L.CW else step := L.CH;
    step := step * Math.Max(1, Abs(WheelDelta) div 120);
  end;
  if WheelDelta > 0 then step := -step;
  SetScrollPos(FScrollPos + step);
  Result := True;
end;

function TTyCustomControlList.NextEnabled(AFrom: Integer; AForward: Boolean): Integer;
var
  i: Integer;
begin
  { AFrom itself when it is enabled, else the nearest enabled one in that direction, else the
    nearest the other way; -1 when none is. }
  Result := -1;
  if FItemCount = 0 then Exit;
  AFrom := EnsureRange(AFrom, 0, FItemCount - 1);
  if not Assigned(FOnEnableItem) then Exit(AFrom);
  i := AFrom;
  while (i >= 0) and (i < FItemCount) do
  begin
    if IsItemEnabled(i) then Exit(i);
    if AForward then Inc(i) else Dec(i);
  end;
  i := AFrom;
  while (i >= 0) and (i < FItemCount) do
  begin
    if IsItemEnabled(i) then Exit(i);
    if AForward then Dec(i) else Inc(i);
  end;
end;

procedure TTyCustomControlList.MoveByKey(ATarget: Integer; AShift: TShiftState; AForward: Boolean);
var
  wasIndex: Integer;
begin
  ATarget := NextEnabled(ATarget, AForward);
  if ATarget < 0 then Exit;
  wasIndex := FItemIndex;
  if FMultiSelect then
  begin
    BitsClear;
    if (ssShift in AShift) and (FAnchor >= 0) then
      BitsRange(FAnchor, ATarget, True)
    else
    begin
      BitSet(ATarget, True);
      FAnchor := ATarget;
    end;
  end
  else
    FAnchor := ATarget;
  FItemIndex := ATarget;
  ScrollIntoView(ATarget);
  RepaintKeep;
  if wasIndex <> FItemIndex then DoChange;
  if (wasIndex <> FItemIndex) or FMultiSelect then DoItemClick;
end;

procedure TTyCustomControlList.KeyDown(var Key: Word; Shift: TShiftState);
var
  L: TLayout;
  cur, page, across, down: Integer;
  rtl: Boolean;
begin
  inherited KeyDown(Key, Shift);
  if (Key = 0) or not IsEnabled or (FItemCount = 0) then Exit;
  L := Layout;
  cur := FItemIndex;
  rtl := IsRightToLeft;
  { One step across and one step down the screen, in items. }
  if L.Horizontal then
  begin
    across := L.Rows;
    down := 1;
  end
  else
  begin
    across := 1;
    down := L.Cols;
  end;
  if L.Horizontal then
    page := Math.Max(1, L.Viewport div L.CW) * L.Rows
  else
    page := Math.Max(1, L.Viewport div L.CH) * L.Cols;
  if (Key = VK_A) and (Shift = [ssCtrl]) and FMultiSelect then
  begin
    SelectAll;
    DoItemClick;
    Key := 0;
    Exit;
  end;
  if cur < 0 then
  begin
    if Key in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT, VK_HOME, VK_END, VK_PRIOR, VK_NEXT] then
    begin
      if Key = VK_END then MoveByKey(FItemCount - 1, Shift, False)
      else MoveByKey(0, Shift, True);
      Key := 0;
    end;
    Exit;
  end;
  case Key of
    VK_UP:    if cur - down >= 0 then MoveByKey(cur - down, Shift, False);
    VK_DOWN:  if cur + down < FItemCount then MoveByKey(cur + down, Shift, True);
    VK_LEFT:
      if rtl then
      begin
        if (across > 1) or (L.Cols > 1) then
          if cur + across < FItemCount then MoveByKey(cur + across, Shift, True);
      end
      else if (across > 1) or (L.Cols > 1) then
        if cur - across >= 0 then MoveByKey(cur - across, Shift, False);
    VK_RIGHT:
      if rtl then
      begin
        if (across > 1) or (L.Cols > 1) then
          if cur - across >= 0 then MoveByKey(cur - across, Shift, False);
      end
      else if (across > 1) or (L.Cols > 1) then
        if cur + across < FItemCount then MoveByKey(cur + across, Shift, True);
    VK_HOME:  MoveByKey(0, Shift, True);
    VK_END:   MoveByKey(FItemCount - 1, Shift, False);
    VK_PRIOR: MoveByKey(Math.Max(0, cur - page), Shift, False);
    VK_NEXT:  MoveByKey(Math.Min(FItemCount - 1, cur + page), Shift, True);
  else
    Exit;
  end;
  Key := 0;
end;

procedure TTyCustomControlList.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  idx: Integer;
  c: TControl;
  txt: string;
  r: TRect;
begin
  inherited;
  info := PHintInfo(Message.LParam);
  if (info = nil) or (csDesigning in ComponentState) then Exit;
  idx := ItemAtPos(info^.CursorPos.X, info^.CursorPos.Y);
  if idx < 0 then Exit;
  c := ItemControlAtPos(idx, info^.CursorPos.X, info^.CursorPos.Y);
  txt := info^.HintStr;
  if (c <> nil) and (c.Hint <> '') then txt := GetShortHint(c.Hint);
  if Assigned(FOnGetItemHint) then FOnGetItemHint(Self, idx, txt);
  info^.HintStr := txt;
  { Asked again on another item or another control. }
  r := ItemRect(idx);
  if c <> nil then
    r := Rect(r.Left + c.Left, r.Top + c.Top, r.Left + c.Left + c.Width, r.Top + c.Top + c.Height);
  info^.CursorRect := r;
  if txt = '' then Message.Result := 1;
end;

{ TTyCustomControlListButton }

constructor TTyCustomControlListButton.Create(AOwner: TComponent);
begin
  FImageRef := TTyImageRef.Create(Self, @ImageRefChanged);
  FLayout := blGlyphLeft;
  FSpacing := 4;
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csSetCaption] - [csOpaque];
  with GetControlClassDefaultSize do
    SetInitialBounds(0, 0, cx, cy);
end;

destructor TTyCustomControlListButton.Destroy;
begin
  FImageRef.Unlink;
  inherited Destroy;
  FreeAndNil(FImageRef);
end;

class function TTyCustomControlListButton.GetControlClassDefaultSize: TSize;
begin
  Result.cx := 75;
  Result.cy := 25;
end;

function TTyCustomControlListButton.GetStyleTypeKey: string;
begin
  Result := 'TyControlListButton';
end;

function TTyCustomControlListButton.ControlList: TTyCustomControlList;
begin
  if Parent is TTyControlListTemplate then
    Result := TTyControlListTemplate(Parent).List
  else
    Result := nil;
end;

function TTyCustomControlListButton.CurrentStates: TTyStateSet;
var
  list: TTyCustomControlList;
  hot, pressed: Boolean;
begin
  list := ControlList;
  if (list = nil) or (list.PaintingItemIndex < 0) then
    Exit(inherited CurrentStates);
  { In a row: hot and pressed are the list's, for the row being painted. }
  Result := [];
  if not Enabled then Exit([tysDisabled]);
  hot := (list.FHotControl = Self) and (list.FHotIndex = list.PaintingItemIndex);
  pressed := hot and (list.FDownControl = Self) and (list.FDownIndex = list.PaintingItemIndex);
  if hot then Include(Result, tysHover);
  if pressed then Include(Result, tysActive);
  if Result = [] then Result := [tysNormal];
end;

procedure TTyCustomControlListButton.ImageRefChanged(Sender: TObject);
begin
  Invalidate;
end;

function TTyCustomControlListButton.GetImages: TCustomImageList;
begin
  Result := FImageRef.Images;
end;

procedure TTyCustomControlListButton.SetImages(AValue: TCustomImageList);
begin
  FImageRef.Images := AValue;
end;

function TTyCustomControlListButton.GetImageIndex: Integer;
begin
  Result := FImageRef.ImageIndex;
end;

procedure TTyCustomControlListButton.SetImageIndex(AValue: Integer);
begin
  FImageRef.ImageIndex := AValue;
end;

function TTyCustomControlListButton.GetImageName: string;
begin
  Result := FImageRef.ImageName;
end;

procedure TTyCustomControlListButton.SetImageName(const AValue: string);
begin
  FImageRef.ImageName := AValue;
end;

function TTyCustomControlListButton.ImageIndexIsStored: Boolean;
begin
  Result := FImageRef.IndexIsStored;
end;

procedure TTyCustomControlListButton.SetStyle(AValue: TTyControlListButtonStyle);
begin
  if FStyle = AValue then Exit;
  FStyle := AValue;
  Invalidate;
end;

procedure TTyCustomControlListButton.SetLayout(AValue: TButtonLayout);
begin
  if FLayout = AValue then Exit;
  FLayout := AValue;
  Invalidate;
end;

procedure TTyCustomControlListButton.SetSpacing(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FSpacing = AValue then Exit;
  FSpacing := AValue;
  Invalidate;
end;

procedure TTyCustomControlListButton.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TTyCustomControlListButton.Loaded;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);
end;

procedure TTyCustomControlListButton.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if FImageRef <> nil then FImageRef.Notification(AComponent, Operation);
end;

procedure TTyCustomControlListButton.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  R, content, imgR, textR: TRect;
  model: TTyStyleModel;
  ink: TTyColor;
  states: TTyStateSet;
  idx, sz, gap, tw, total: Integer;
  bmp: TBGRABitmap;
  ext: TSize;
  weight, fsize: Integer;
begin
  R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  if (R.Right <= 0) or (R.Bottom <= 0) then Exit;
  states := CurrentStates;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    case FStyle of
      clbsToolButton:
        begin
          { The button's ghost look: flat at rest, filled under the pointer. }
          model := ActiveController.Model;
          S := model.ResolveStyle(GetStyleTypeKey,
            TyStyleClassFor(Self, Trim(StyleClass + ' ghost')), states);
          TyApplyControlFont(S, Self, states);
          if StyleOverride <> '' then TyMergeStyleSet(S, model.ResolveOverride(StyleOverride));
          DrawFrame(P, R, S);
        end;
      clbsLink:
        begin
          { No frame: the caption in a link's ink, underlined under the pointer. }
          S := PartStyle('TyLinkLabelLink', StyleClass, states);
          TyApplyStyleOpacity(Self, P, StyleInState(states));
        end;
    else
      S := StyleInState(states);
      DrawFrame(P, R, S);
    end;
    ink := S.TextColor;
    weight := S.FontWeight;
    if (FStyle = clbsLink) and (tysHover in states) then weight := weight or TyFontUnderline;
    fsize := TyResolveFontSize(S, ParentFont, Font.Size, ActiveController);
    content := Rect(R.Left + P.Scale(S.Padding.Left), R.Top + P.Scale(S.Padding.Top),
      R.Right - P.Scale(S.Padding.Right), R.Bottom - P.Scale(S.Padding.Bottom));
    if FStyle = clbsLink then content := R;
    idx := FImageRef.DrawnIndex;
    sz := 0;
    if idx >= 0 then sz := Math.Min(P.Scale(16), Math.Min(content.Right - content.Left,
      content.Bottom - content.Top));
    tw := 0;
    ext := Default(TSize);
    if Caption <> '' then
    begin
      ext := P.MeasureText(Caption, S.FontName, fsize, weight);
      tw := ext.cx;
    end;
    gap := 0;
    if (sz > 0) and (Caption <> '') then gap := P.Scale(FSpacing);
    imgR := Rect(0, 0, 0, 0);
    textR := content;
    if sz > 0 then
    begin
      case FLayout of
        blGlyphTop, blGlyphBottom:
          begin
            total := sz + gap + ext.cy;
            if Caption = '' then total := sz;
            if FLayout = blGlyphTop then
            begin
              imgR.Top := content.Top + (content.Bottom - content.Top - total) div 2;
              textR.Top := imgR.Top + sz + gap;
              textR.Bottom := textR.Top + ext.cy;
            end
            else
            begin
              textR.Top := content.Top + (content.Bottom - content.Top - total) div 2;
              textR.Bottom := textR.Top + ext.cy;
              imgR.Top := textR.Bottom + gap;
            end;
            imgR.Left := content.Left + (content.Right - content.Left - sz) div 2;
          end;
      else
        total := sz + gap + tw;
        imgR.Top := content.Top + (content.Bottom - content.Top - sz) div 2;
        if (FLayout = blGlyphRight) xor IsRightToLeft then
        begin
          textR.Left := content.Left + (content.Right - content.Left - total) div 2;
          textR.Right := textR.Left + tw;
          imgR.Left := textR.Right + gap;
        end
        else
        begin
          imgR.Left := content.Left + (content.Right - content.Left - total) div 2;
          textR.Left := imgR.Left + sz + gap;
          textR.Right := textR.Left + tw;
        end;
      end;
      imgR.Right := imgR.Left + sz;
      imgR.Bottom := imgR.Top + sz;
      bmp := TyRenderImageScaled(P, FImageRef.Images, idx, sz, not Enabled, ink);
      if bmp <> nil then
      try
        P.DrawGlyphBitmap(imgR, bmp);
      finally
        bmp.Free;
      end;
    end;
    if Caption <> '' then
      P.DrawText(textR, Caption, S.FontName, fsize, weight, ink, taCenter, tlCenter, True);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomControlListButton.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

initialization
  { The list draws like a list box and its items like list rows unless a theme writes rules of
    their own; the button is a button. }
  TyTryRegisterTypeKeyParent('TyControlList', 'TyListBox');
  TyTryRegisterTypeKeyParent('TyControlListItem', 'TyListItem');
  TyTryRegisterTypeKeyParent('TyControlListButton', 'TyButton');
  RegisterClasses([TTyControlList, TTyControlListButton]);

finalization
  TyUnregisterTypeKeyParent('TyControlList');
  TyUnregisterTypeKeyParent('TyControlListItem');
  TyUnregisterTypeKeyParent('TyControlListButton');

end.
