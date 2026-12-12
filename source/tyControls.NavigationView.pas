unit tyControls.NavigationView;
{$mode objfpc}{$H+}

{ TTyNavigationView -- a vertical list of pages: Delphi 13.2's TNavigationView (Vcl.NavView),
  the left-hand navigation of a Windows 11 style window.

  Items are a design-time collection (Caption, ImageName / ImageIndex, Hint, Enabled, Visible,
  Tag, and the Control the item stands for). One of them is selected (ItemIndex, OnChanging,
  OnChange); the control of the selected item is shown and those of the others are hidden.

  Mode is how much of an item shows:
    nvmNormal  -- the icon and the caption in a row, ExpandedWidth wide;
    nvmCompact -- the icon alone (the caption's first character for an item with no icon, the
                  caption as its hint), CompactWidth wide;
    nvmNarrow  -- the icon over a short caption, NarrowWidth wide: a rail.
  ShowMenuButton puts a menu (hamburger) button above the items. Clicking it collapses the view
  to CollapsedMode and expands it again -- or, when the view sits in a collapsible pane
  (TTySplitView), opens and closes the pane. In such a pane (FollowPane) the view follows the
  pane by itself: closed to its compact strip, the view goes to CollapsedMode; open, to normal.

  Items that do not fit scroll: a button at each end, the wheel, the keyboard. ItemsDraggable
  lets the user drag an item to another place (OnReorder). Each item's Hint shows over it.
  OnDrawItem paints an item instead of the view (DefaultDrawItem paints the default into a rect,
  for a handler that adds to it); OnDrawItemContent paints inside the default background.

  WHY ITS OWN CONTROL. TTyListGroupPanel already has a collapsed icon rail (Collapsed,
  CollapsedWidth, ShowCollapseTrigger): it is a GROUPED accordion -- headers that open and
  close, items under them -- and its rail keeps the group structure. A navigation view is a
  flat list with one selection whose job is to switch pages, with three display modes, a menu
  button at the top, selection styles with an indicator bar, scroll buttons, drag reorder and
  a link to a pane. Folding all that into the grouped panel would make every one of its
  options mean two things. What fits is reused: an item with no icon shows the first
  character of its caption on the rail, as the grouped panel's collapsed rail does
  (TyListGroupRailChar).

  Theme: TyNavigationView is the frame (no background by default: it shows what it sits on,
  a pane's colour in a split view); TyNavigationViewItem the items, in the class of the
  selection style (.pill, .bar, .fill) and .narrow in the narrow mode, with :hover, :selected,
  :active (pressed), :disabled and :focus (the keyboard's item); TyNavigationViewIndicator the
  bar beside the selected item; TyNavigationViewButton the menu and scroll buttons. Sizes are
  --navview-* tokens. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LCLIntf, LMessages, LCLVersion,
  ImgList, Forms, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.StyleModel, tyControls.ImageDraw, tyControls.ComboBox, tyControls.SplitView;

const
  TyNavigationViewKey          = 'TyNavigationView';
  TyNavigationViewItemKey      = 'TyNavigationViewItem';
  TyNavigationViewIndicatorKey = 'TyNavigationViewIndicator';
  TyNavigationViewButtonKey    = 'TyNavigationViewButton';

  { Theme tokens and the logical-px values they fall back to. The values must equal light.tycss. }
  TyNavViewItemHeightVar         = '--navview-item-height';
  TyNavViewItemHeightDef         = 36;
  TyNavViewItemSpacingVar        = '--navview-item-spacing';
  TyNavViewItemSpacingDef        = 2;
  TyNavViewIconSizeVar           = '--navview-icon-size';
  TyNavViewIconSizeDef           = 16;
  TyNavViewIconGapVar            = '--navview-icon-gap';
  TyNavViewIconGapDef            = 12;
  TyNavViewIndicatorWidthVar     = '--navview-indicator-width';
  TyNavViewIndicatorWidthDef     = 3;
  TyNavViewIndicatorHeightVar    = '--navview-indicator-height';
  TyNavViewIndicatorHeightDef    = 16;
  TyNavViewScrollButtonHeightVar = '--navview-scroll-button-height';
  TyNavViewScrollButtonHeightDef = 16;
  TyNavViewSelectionStyleVar     = '--navview-selection-style';
  TyNavViewSelectionStyleDef     = 'pill';

  { The widths of the three modes, logical px. 48 lines a compact item's icon up with the
    normal item's: (48 - 2 * 4 padding) / 2 = 4 + 12 + 16 / 2. }
  TyNavigationViewDefaultExpandedWidth = 200;
  TyNavigationViewDefaultCompactWidth  = 48;
  TyNavigationViewDefaultNarrowWidth   = 72;

type
  TTyNavigationViewMode = (nvmNormal, nvmCompact, nvmNarrow);
  { nvssDefault takes the theme's --navview-selection-style. Delphi's four (themed, color,
    modern rect, modern rounded) are the theme's look, fill, bar and pill. }
  TTyNavigationViewSelectionStyle = (nvssDefault, nvssPill, nvssBar, nvssFill);
  TTyNavigationViewPart = (nvpNone, nvpItem, nvpMenuButton, nvpScrollUp, nvpScrollDown);

  { One frame's geometry, device px, control-local, laid out left to right (the control
    mirrors it under a right-to-left BiDiMode). Positions count the VISIBLE items, 0-based. }
  TTyNavigationViewLayout = record
    Inner: TRect;          // the client less the frame's padding
    MenuButton: TRect;     // empty without the menu button
    ItemsArea: TRect;      // the items' band (between the scroll buttons when they show)
    ScrollUp, ScrollDown: TRect;   // empty when every item fits
    Overflow: Boolean;
    TopIndex: Integer;     // the first position shown
    MaxTopIndex: Integer;
    ItemHeight, Spacing, Count: Integer;
  end;

{ --- pure rules (headless-tested) ------------------------------------------------------- }

{ Lay ACount items AItemH tall, ASpacing apart, into AInner below an optional menu button
  (AMenuW x AMenuH at the top-left, ASpacing above the items). When they do not fit, a scroll
  button AScrollH tall takes each end of the items' band and ATopIndex (clamped) is the first
  item shown. }
function TyNavigationViewLayout(const AInner: TRect; AShowMenu: Boolean;
  AMenuW, AMenuH, AItemH, ASpacing, AScrollH, ACount, ATopIndex: Integer): TTyNavigationViewLayout;
{ Position APos's rect (may lie outside the band when scrolled away). Empty for a position
  that is not there. }
function TyNavigationViewItemRect(const ALayout: TTyNavigationViewLayout; APos: Integer): TRect;
{ The position at (X, Y), or -1: off the band, in a gap between two items, or past the last. The
  inverse of TyNavigationViewItemRect, so what is clicked is what was painted there. }
function TyNavigationViewPosAt(const ALayout: TTyNavigationViewLayout; X, Y: Integer): Integer;
{ The top position that shows APos whole, moving ATop as little as possible. }
function TyNavigationViewScrollTo(const ALayout: TTyNavigationViewLayout; APos: Integer): Integer;
{ How many items show whole in the band. }
function TyNavigationViewFit(const ALayout: TTyNavigationViewLayout): Integer;

type
  TTyCustomNavigationView = class;

  TTyNavigationViewItem = class(TCollectionItem)
  private
    FCaption: TCaption;
    FHint: TTranslateString;
    FImageName: string;
    FImageIndex: Integer;          // last written by index; a fallback view (see ImageIndex)
    FImageIndexPending: Boolean;   // an ImageIndex write not yet turned into a name (no list yet)
    FEnabled: Boolean;
    FVisible: Boolean;
    FTag: PtrInt;
    FControl: TControl;
    FData: Pointer;
    procedure SetCaption(const AValue: TCaption);
    procedure SetImageName(const AValue: string);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    function ImageIndexIsStored: Boolean;
    procedure SetEnabled(AValue: Boolean);
    procedure SetVisible(AValue: Boolean);
    procedure SetControl(AValue: TControl);
    function OwnerImages: TCustomImageList;
  protected
    function GetDisplayName: string; override;
    procedure ResolveImageIndex;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
    { The view the item belongs to, or nil. }
    function NavigationView: TTyCustomNavigationView;
    { Anything the application wants to hang on the item. Not streamed. }
    property Data: Pointer read FData write FData;
  published
    property Caption: TCaption read FCaption write SetCaption;
    { Shown over the item (the view's ShowHint decides, as for any control). In the compact
      mode an item with no hint shows its caption. }
    property Hint: TTranslateString read FHint write FHint;
    { The icon, by name in the view's Images (the name is the durable key) -- the 4.0 image
      model. ImageIndex is a view of it: reading resolves the name, writing picks the name at
      that index; it is written to a form file only when no name can hold it. }
    property ImageName: string read FImageName write SetImageName;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    { A disabled item is drawn so and cannot be selected; a hidden one takes no place. }
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    property Visible: Boolean read FVisible write SetVisible default True;
    property Tag: PtrInt read FTag write FTag default 0;
    { The page this item stands for. When the selection changes, the selected item's control is
      shown and the other items' controls are hidden (at run time). VCL keeps such a link in
      code; here it is a published reference the designer can set. }
    property Control: TControl read FControl write SetControl;
  end;

  TTyNavigationViewItems = class(TOwnedCollection)
  private
    FView: TTyCustomNavigationView;
    function GetItem(AIndex: Integer): TTyNavigationViewItem;
    procedure SetItem(AIndex: Integer; AValue: TTyNavigationViewItem);
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AView: TTyCustomNavigationView);
    function Add: TTyNavigationViewItem;
    property View: TTyCustomNavigationView read FView;
    property Items[AIndex: Integer]: TTyNavigationViewItem read GetItem write SetItem; default;
  end;

  { OnChanging: ANewIndex is the item about to be selected (-1: none); AllowChange False keeps
    the selection. }
  TTyNavigationViewChangingEvent = procedure(Sender: TObject; ANewIndex: Integer;
    var AllowChange: Boolean) of object;
  TTyNavigationViewReorderEvent = procedure(Sender: TObject; AFromIndex, AToIndex: Integer)
    of object;
  { Custom draw of an item's content: ARect is inside the item's default background and
    indicator, which are drawn already. Leave DefaultDraw True and the view then draws the
    icon and the caption over what the handler drew; set it False to draw them yourself.
    ACanvas holds that part of the view and takes the control canvas's coordinates; what is
    drawn on it goes back into the view's layer. Delphi's OnDrawItemContent. }
  TTyNavigationViewDrawItemContentEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    Index: Integer; ARect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean) of object;

  TTyCustomNavigationView = class(TTyCustomControl, ITyPaneFollower)
  private
    FItems: TTyNavigationViewItems;
    FImages: TCustomImageList;
    FImagesLink: TChangeLink;
    FShownControl: TControl;    // last linked page that was made visible
    FSelectedID: Integer;      // the selected item's collection ID, -1 = none
    FFocusID: Integer;         // the keyboard's item, -1 = none yet
    FPendingIndex: Integer;    // ItemIndex read from a form before its items
    FHasPendingIndex: Boolean;
    FMode: TTyNavigationViewMode;
    FCollapsedMode: TTyNavigationViewMode;
    FExpandedWidth, FCompactWidth, FNarrowWidth: Integer;   // logical px
    FItemHeight: Integer;      // logical px; 0 = the theme's
    FItemSpacing: Integer;     // logical px; -1 = the theme's
    FShowMenuButton: Boolean;
    FSelectionStyle: TTyNavigationViewSelectionStyle;
    FItemsDraggable: Boolean;
    FFollowPane: Boolean;
    FMouseWheelScroll: Boolean;
    FTopIndex: Integer;
    FHoverPart: TTyNavigationViewPart;
    FHoverIndex: Integer;      // item index under the pointer
    FPressPart: TTyNavigationViewPart;
    FPressIndex: Integer;
    FDragID: Integer;          // the item a press armed for dragging; -1 none
    FDragOrigin: Integer;
    FDragStartY: Integer;
    FDragging: Boolean;
    FReleasingPointer: Boolean;
    FPaneMoving: Boolean;      // the pane we follow is opening or closing
    FOnChange: TNotifyEvent;
    FOnChanging: TTyNavigationViewChangingEvent;
    FOnMenuButtonClick: TNotifyEvent;
    FOnReorder: TTyNavigationViewReorderEvent;
    FOnDrawItem: TTyDrawItemEvent;
    FOnDrawItemContent: TTyNavigationViewDrawItemContentEvent;
    procedure SetItems(AValue: TTyNavigationViewItems);
    procedure SetImages(AValue: TCustomImageList);
    procedure ImagesListChanged(Sender: TObject);
    function GetItemIndex: Integer;
    procedure SetItemIndex(AValue: Integer);
    procedure SetMode(AValue: TTyNavigationViewMode);
    procedure SetCollapsedMode(AValue: TTyNavigationViewMode);
    procedure SetExpandedWidth(AValue: Integer);
    procedure SetCompactWidth(AValue: Integer);
    procedure SetNarrowWidth(AValue: Integer);
    procedure SetItemHeight(AValue: Integer);
    procedure SetItemSpacing(AValue: Integer);
    procedure SetShowMenuButton(AValue: Boolean);
    procedure SetSelectionStyle(AValue: TTyNavigationViewSelectionStyle);
    procedure SetFollowPane(AValue: Boolean);
    procedure SetOnDrawItem(AValue: TTyDrawItemEvent);
    procedure SetOnDrawItemContent(AValue: TTyNavigationViewDrawItemContentEvent);
    function GetFocusIndex: Integer;
    procedure SetTopIndex(AValue: Integer);
    { Take the width of the mode, unless the view fills its place or follows a pane. }
    procedure ApplyModeWidth;
    procedure ClearPointerPress(out AFromIndex, AToIndex: Integer);
    procedure WMLButtonUp(var Message: TLMLButtonUp); message LM_LBUTTONUP;
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
  protected
    function GetStyleTypeKey: string; override;
    procedure Loaded; override;
    procedure SetParent(AParent: TWinControl); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Paint; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure CaptureChanged; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    { Up / Left and Down / Right move the keyboard's item (skipping disabled ones), Home / End
      go to the ends, Enter and Space select it -- Delphi's keyboard. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure StyleLayoutChanged; override;
    { The collection changed: re-validate the scroll and repaint. }
    procedure ItemsChanged; virtual;
    { Every change of the selection ends here, ANewIndex a selectable item or -1: OnChanging may
      refuse, then the item is selected, the linked controls are shown and hidden, and OnChange
      fires. True when it changed. }
    function ChangeItemIndex(ANewIndex: Integer): Boolean; virtual;
    { Show the selected item's Control, hide the other items' (run time only). }
    procedure ApplyItemControls; virtual;
    { The menu button was clicked: toggle the pane or the mode, then OnMenuButtonClick. }
    procedure MenuButtonClick; virtual;
    { One owner-drawn item: OnDrawItem, or DefaultDrawItem without one. LCL's DrawItem shape. }
    procedure DrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState); virtual;
    { ITyPaneFollower }
    procedure PaneChanged(const AHost: ITyPaneHost);
    { The nearest collapsible pane around the view, when FollowPane. }
    function FindPaneHost(out AHost: ITyPaneHost): Boolean;
    { Sizes, device px at APPI. }
    function ItemHeightPx(APPI: Integer): Integer;
    function SpacingPx(APPI: Integer): Integer;
    function IconPx(APPI: Integer): Integer;
    function ModeWidthPx(AMode: TTyNavigationViewMode): Integer;
    { The selection style in force: SelectionStyle, or the theme's for nvssDefault. }
    function EffectiveSelectionStyle: TTyNavigationViewSelectionStyle;
    { The classes an item and the indicator resolve in: StyleClass, the selection style's
      class, and 'narrow' in the narrow mode. }
    function ItemClasses: string;
    function ItemStyle(AIndex: Integer; const AStates: TTyStateSet): TTyStyleSet;
    function ItemStates(AIndex: Integer): TTyStateSet;
    function OwnerDrawStateOf(AIndex: Integer): TOwnerDrawState;
    { Paint item AIndex into AItem (layer px, mirrored already). AParts: its background and
      indicator, its content, its focus ring. }
    procedure PaintItem(P: TTyPainter; AIndex: Integer; const AItem: TRect;
      const AStates: TTyStateSet; ABackground, AContent, AFocus: Boolean);
    { The rect inside an item that its content takes (the item less its padding). }
    function ItemContentRect(const AItem: TRect; const AStyle: TTyStyleSet; APPI: Integer): TRect;
    { OnDrawItemContent on a canvas of its own whose pixels go back into the layer -- see the
      implementation. Answers DefaultDraw. }
    function DrawItemContentInLayer(P: TTyPainter; AIndex: Integer; const AContent: TRect;
      const AOrigin: TPoint; AState: TOwnerDrawState): Boolean;
    function SelectableIndex(AIndex: Integer): Boolean;
    { The visible items' collection indexes, in order. }
    function VisibleIndexes: TIntegerDynArray;
    function PosOfIndex(AIndex: Integer): Integer;
    procedure ScrollIntoView(AIndex: Integer);
    procedure SetFocusIndex(AIndex: Integer);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The geometry the paint uses now (device px, left to right). }
    function Layout: TTyNavigationViewLayout;
    { What is at client (X, Y): a part, and for an item its collection index (-1 otherwise). }
    function PartAt(X, Y: Integer; out AIndex: Integer): TTyNavigationViewPart;
    { The item at client point P, or -1. }
    function ItemIndexFromPoint(const P: TPoint): Integer;
    function ItemFromPoint(const P: TPoint): TTyNavigationViewItem;
    { Item AIndex's rect in client px (mirrored under right-to-left); empty when it is hidden. }
    function ItemRect(AIndex: Integer): TRect;
    { The selected item, or nil. }
    function ActiveItem: TTyNavigationViewItem;
    { Paint item Index as the view would have, into ARect of ACanvas -- for an OnDrawItem that
      adds to the default item. Without odBackgroundPainted in AState the background and the
      indicator are painted first; the rest of AState picks the look (odSelected, odHotLight,
      odFocused, odDisabled). }
    procedure DefaultDrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    { Scroll one item up (ADelta < 0) or down. }
    procedure ScrollItems(ADelta: Integer);
    { The first item position shown, 0-based among the visible items. }
    property TopIndex: Integer read FTopIndex write SetTopIndex;
    { The keyboard's item (collection index), -1 before there is one. }
    property FocusIndex: Integer read GetFocusIndex;
    property TabStop default True;
    property Items: TTyNavigationViewItems read FItems write SetItems;
    property Images: TCustomImageList read FImages write SetImages;
    { The selected item, -1 for none. A hidden, a disabled or a missing item cannot be selected:
      such a write changes nothing. }
    property ItemIndex: Integer read GetItemIndex write SetItemIndex default -1;
    property Mode: TTyNavigationViewMode read FMode write SetMode default nvmNormal;
    { The mode the menu button and a closed pane collapse the view to: nvmCompact or nvmNarrow
      (nvmNormal is taken as nvmCompact). }
    property CollapsedMode: TTyNavigationViewMode read FCollapsedMode write SetCollapsedMode
      default nvmCompact;
    { The widths of the three modes, logical px. The view takes the one of its mode when it is
      not aligned to fill and does not follow a pane (a pane sets its own width). }
    property ExpandedWidth: Integer read FExpandedWidth write SetExpandedWidth
      default TyNavigationViewDefaultExpandedWidth;
    property CompactWidth: Integer read FCompactWidth write SetCompactWidth
      default TyNavigationViewDefaultCompactWidth;
    property NarrowWidth: Integer read FNarrowWidth write SetNarrowWidth
      default TyNavigationViewDefaultNarrowWidth;
    { Logical px. 0 = the theme's --navview-item-height. In the narrow mode an item is at least
      as tall as its icon over its caption. }
    property ItemHeight: Integer read FItemHeight write SetItemHeight default 0;
    { Logical px between two items. -1 = the theme's --navview-item-spacing. }
    property ItemSpacing: Integer read FItemSpacing write SetItemSpacing default -1;
    property ShowMenuButton: Boolean read FShowMenuButton write SetShowMenuButton default False;
    property SelectionStyle: TTyNavigationViewSelectionStyle read FSelectionStyle
      write SetSelectionStyle default nvssDefault;
    { The user may drag an item to another place (not in the designer). }
    property ItemsDraggable: Boolean read FItemsDraggable write FItemsDraggable default False;
    { In a collapsible pane (TTySplitView), take the compact mode while the pane is closed and
      the normal one while it is open, and let the menu button open and close the pane. }
    property FollowPane: Boolean read FFollowPane write SetFollowPane default True;
    property MouseWheelScroll: Boolean read FMouseWheelScroll write FMouseWheelScroll default True;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnChanging: TTyNavigationViewChangingEvent read FOnChanging write FOnChanging;
    property OnMenuButtonClick: TNotifyEvent read FOnMenuButtonClick write FOnMenuButtonClick;
    { A drag moved item AFromIndex to AToIndex; fired once, when the button comes up. }
    property OnReorder: TTyNavigationViewReorderEvent read FOnReorder write FOnReorder;
    { Owner draw: the handler paints the whole item, in ARect of ACanvas (the control canvas,
      after the view's own layer has landed), clipped to the item. ACanvas comes with the
      item's font and ink and its ground as the brush. TTyComboBox's event shape. }
    property OnDrawItem: TTyDrawItemEvent read FOnDrawItem write SetOnDrawItem;
    property OnDrawItemContent: TTyNavigationViewDrawItemContentEvent read FOnDrawItemContent
      write SetOnDrawItemContent;
  end;

  { TTyNavigationView publishes TTyCustomNavigationView's properties; everything lives in
    TTyCustomNavigationView. }
  TTyNavigationView = class(TTyCustomNavigationView)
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
    property BorderWidth;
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
    property BiDiMode;
    property ParentBiDiMode;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Items;
    property Images;
    property ItemIndex;
    property Mode;
    property CollapsedMode;
    property ExpandedWidth;
    property CompactWidth;
    property NarrowWidth;
    property ItemHeight;
    property ItemSpacing;
    property ShowMenuButton;
    property SelectionStyle;
    property ItemsDraggable;
    property FollowPane;
    property MouseWheelScroll;
    property OnChange;
    property OnChanging;
    property OnMenuButtonClick;
    property OnReorder;
    property OnDrawItem;
    property OnDrawItemContent;
    property Align;
    property Anchors;
  end;

implementation

uses
  Math, tyControls.ListGroupPanel;

{ --- pure rules ------------------------------------------------------------------------- }

function TyNavigationViewFit(const ALayout: TTyNavigationViewLayout): Integer;
var
  pitch: Integer;
begin
  pitch := ALayout.ItemHeight + ALayout.Spacing;
  if pitch <= 0 then Exit(0);
  Result := (ALayout.ItemsArea.Bottom - ALayout.ItemsArea.Top + ALayout.Spacing) div pitch;
  if Result < 0 then Result := 0;
end;

function TyNavigationViewLayout(const AInner: TRect; AShowMenu: Boolean;
  AMenuW, AMenuH, AItemH, ASpacing, AScrollH, ACount, ATopIndex: Integer): TTyNavigationViewLayout;
var
  y, content, fit: Integer;
  area: TRect;
begin
  Result := Default(TTyNavigationViewLayout);
  if AItemH < 1 then AItemH := 1;
  if ASpacing < 0 then ASpacing := 0;
  if AScrollH < 0 then AScrollH := 0;
  if ACount < 0 then ACount := 0;
  Result.Inner := AInner;
  Result.ItemHeight := AItemH;
  Result.Spacing := ASpacing;
  Result.Count := ACount;
  y := AInner.Top;
  if AShowMenu then
  begin
    if AMenuW > AInner.Right - AInner.Left then AMenuW := AInner.Right - AInner.Left;
    if AMenuW < 0 then AMenuW := 0;
    Result.MenuButton := Rect(AInner.Left, y, AInner.Left + AMenuW, y + AMenuH);
    Inc(y, AMenuH + ASpacing);
  end;
  area := Rect(AInner.Left, y, AInner.Right, AInner.Bottom);
  if area.Bottom < area.Top then area.Bottom := area.Top;
  content := ACount * AItemH + Max(0, ACount - 1) * ASpacing;
  if (ACount > 0) and (content > area.Bottom - area.Top) then
  begin
    Result.Overflow := True;
    Result.ScrollUp := Rect(area.Left, area.Top, area.Right, Min(area.Bottom, area.Top + AScrollH));
    Result.ScrollDown := Rect(area.Left, Max(area.Top, area.Bottom - AScrollH), area.Right, area.Bottom);
    Result.ItemsArea := Rect(area.Left, Result.ScrollUp.Bottom, area.Right, Result.ScrollDown.Top);
    if Result.ItemsArea.Bottom < Result.ItemsArea.Top then
      Result.ItemsArea.Bottom := Result.ItemsArea.Top;
    fit := TyNavigationViewFit(Result);
    if fit < 1 then fit := 1;
    Result.MaxTopIndex := Max(0, ACount - fit);
  end
  else
  begin
    Result.ItemsArea := area;
    Result.MaxTopIndex := 0;
  end;
  if ATopIndex > Result.MaxTopIndex then ATopIndex := Result.MaxTopIndex;
  if ATopIndex < 0 then ATopIndex := 0;
  Result.TopIndex := ATopIndex;
end;

function TyNavigationViewItemRect(const ALayout: TTyNavigationViewLayout; APos: Integer): TRect;
var
  top: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (APos < 0) or (APos >= ALayout.Count) then Exit;
  top := ALayout.ItemsArea.Top + (APos - ALayout.TopIndex) * (ALayout.ItemHeight + ALayout.Spacing);
  Result := Rect(ALayout.ItemsArea.Left, top, ALayout.ItemsArea.Right, top + ALayout.ItemHeight);
end;

function TyNavigationViewPosAt(const ALayout: TTyNavigationViewLayout; X, Y: Integer): Integer;
var
  pitch, offs, pos: Integer;
  R: TRect;
begin
  Result := -1;
  if (X < ALayout.ItemsArea.Left) or (X >= ALayout.ItemsArea.Right) then Exit;
  if (Y < ALayout.ItemsArea.Top) or (Y >= ALayout.ItemsArea.Bottom) then Exit;
  pitch := ALayout.ItemHeight + ALayout.Spacing;
  if pitch <= 0 then Exit;
  offs := Y - ALayout.ItemsArea.Top;
  pos := ALayout.TopIndex + offs div pitch;
  if (pos < 0) or (pos >= ALayout.Count) then Exit;
  { The inverse of the paint: a point in the gap below an item is no item. }
  R := TyNavigationViewItemRect(ALayout, pos);
  if (Y >= R.Top) and (Y < R.Bottom) then Result := pos;
end;

function TyNavigationViewScrollTo(const ALayout: TTyNavigationViewLayout; APos: Integer): Integer;
var
  fit: Integer;
begin
  Result := ALayout.TopIndex;
  if not ALayout.Overflow or (APos < 0) or (APos >= ALayout.Count) then Exit;
  fit := TyNavigationViewFit(ALayout);
  if fit < 1 then fit := 1;
  if APos < Result then Result := APos
  else if APos >= Result + fit then Result := APos - fit + 1;
  if Result > ALayout.MaxTopIndex then Result := ALayout.MaxTopIndex;
  if Result < 0 then Result := 0;
end;

{ --- TTyNavigationViewItem -------------------------------------------------------------- }

constructor TTyNavigationViewItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FImageIndex := -1;
  FEnabled := True;
  FVisible := True;
end;

procedure TTyNavigationViewItem.Assign(ASource: TPersistent);
var
  src: TTyNavigationViewItem;
begin
  if ASource is TTyNavigationViewItem then
  begin
    src := TTyNavigationViewItem(ASource);
    FCaption := src.FCaption;
    FHint := src.FHint;
    FImageName := src.FImageName;
    FImageIndex := src.FImageIndex;
    FImageIndexPending := src.FImageIndexPending;
    FEnabled := src.FEnabled;
    FVisible := src.FVisible;
    FTag := src.FTag;
    SetControl(src.FControl);
    FData := src.FData;
    ResolveImageIndex;
    Changed(False);
  end
  else
    inherited Assign(ASource);
end;

function TTyNavigationViewItem.GetDisplayName: string;
begin
  Result := FCaption;
  if Result = '' then Result := inherited GetDisplayName;
end;

function TTyNavigationViewItem.NavigationView: TTyCustomNavigationView;
begin
  Result := nil;
  if Collection is TTyNavigationViewItems then
    Result := TTyNavigationViewItems(Collection).View;
end;

function TTyNavigationViewItem.OwnerImages: TCustomImageList;
var
  v: TTyCustomNavigationView;
begin
  v := NavigationView;
  if v = nil then Result := nil else Result := v.Images;
end;

procedure TTyNavigationViewItem.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Changed(False);
end;

procedure TTyNavigationViewItem.SetImageName(const AValue: string);
begin
  if FImageName = AValue then Exit;
  FImageName := AValue;
  FImageIndexPending := False;   // a later name supersedes an index written before it
  Changed(False);
end;

function TTyNavigationViewItem.GetImageIndex: Integer;
var
  n: Integer;
begin
  { Derived from the name whenever the view's list knows it; otherwise the last index written
    (TTyColumn's rule). }
  if FImageName <> '' then
  begin
    n := TyImageIndexOfName(OwnerImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyNavigationViewItem.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  FImageIndex := AValue;
  { Marked first: the request stands whether or not the view has a list yet. }
  FImageIndexPending := True;
  ResolveImageIndex;
  Changed(False);
end;

procedure TTyNavigationViewItem.ResolveImageIndex;
begin
  if not FImageIndexPending then Exit;
  if OwnerImages = nil then Exit;
  FImageIndexPending := False;
  if FImageIndex < 0 then
    FImageName := ''
  else
    FImageName := TyImageNameOfIndex(OwnerImages, FImageIndex);   // '' for a list without names
end;

function TTyNavigationViewItem.ImageIndexIsStored: Boolean;
begin
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

procedure TTyNavigationViewItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then Exit;
  FEnabled := AValue;
  Changed(False);
end;

procedure TTyNavigationViewItem.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then Exit;
  FVisible := AValue;
  Changed(False);
end;

procedure TTyNavigationViewItem.SetControl(AValue: TControl);
var
  v: TTyCustomNavigationView;
begin
  if FControl = AValue then Exit;
  v := NavigationView;
  { The view hears when the control goes, and drops it from every item that holds it. The
    notification is never removed here: another item may hold the same control. }
  if (AValue <> nil) and (v <> nil) then AValue.FreeNotification(v);
  FControl := AValue;
  Changed(False);
end;

{ --- TTyNavigationViewItems ------------------------------------------------------------- }

constructor TTyNavigationViewItems.Create(AView: TTyCustomNavigationView);
begin
  inherited Create(AView, TTyNavigationViewItem);
  FView := AView;
end;

function TTyNavigationViewItems.Add: TTyNavigationViewItem;
begin
  Result := TTyNavigationViewItem(inherited Add);
end;

function TTyNavigationViewItems.GetItem(AIndex: Integer): TTyNavigationViewItem;
begin
  Result := TTyNavigationViewItem(inherited GetItem(AIndex));
end;

procedure TTyNavigationViewItems.SetItem(AIndex: Integer; AValue: TTyNavigationViewItem);
begin
  inherited SetItem(AIndex, AValue);
end;

procedure TTyNavigationViewItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  { Update, not Notify: gated by the update count, which the collection's destructor raises. }
  if (FView <> nil) and not (csDestroying in FView.ComponentState) then
    FView.ItemsChanged;
end;

{ --- TTyCustomNavigationView ------------------------------------------------------------ }

constructor TTyCustomNavigationView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TTyNavigationViewItems.Create(Self);
  FImagesLink := TChangeLink.Create;
  FImagesLink.OnChange := @ImagesListChanged;
  FSelectedID := -1;
  FFocusID := -1;
  FPendingIndex := -1;
  FMode := nvmNormal;
  FCollapsedMode := nvmCompact;
  FExpandedWidth := TyNavigationViewDefaultExpandedWidth;
  FCompactWidth := TyNavigationViewDefaultCompactWidth;
  FNarrowWidth := TyNavigationViewDefaultNarrowWidth;
  FItemHeight := 0;
  FItemSpacing := -1;
  FSelectionStyle := nvssDefault;
  FFollowPane := True;
  FMouseWheelScroll := True;
  FHoverPart := nvpNone;
  FHoverIndex := -1;
  FPressPart := nvpNone;
  FPressIndex := -1;
  FDragID := -1;
  FDragOrigin := -1;
  TabStop := True;
  SetBounds(0, 0, TyNavigationViewDefaultExpandedWidth, 300);
end;

destructor TTyCustomNavigationView.Destroy;
begin
  if FImages <> nil then FImages.UnRegisterChanges(FImagesLink);
  FreeAndNil(FImagesLink);
  FreeAndNil(FItems);
  inherited Destroy;
end;

function TTyCustomNavigationView.GetStyleTypeKey: string;
begin
  Result := TyNavigationViewKey;
end;

{ --- items, images ---------------------------------------------------------------------- }

procedure TTyCustomNavigationView.SetItems(AValue: TTyNavigationViewItems);
begin
  FItems.Assign(AValue);
end;

procedure TTyCustomNavigationView.SetImages(AValue: TCustomImageList);
var
  i: Integer;
begin
  if not TyAcceptImageList(Self, TObject(AValue), 'Images') then Exit;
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
    { A list arriving is when an item's index written before it can become a name. }
    for i := 0 to FItems.Count - 1 do FItems[i].ResolveImageIndex;
  end;
  Invalidate;
end;

procedure TTyCustomNavigationView.ImagesListChanged(Sender: TObject);
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do FItems[i].ResolveImageIndex;
  Invalidate;
end;

procedure TTyCustomNavigationView.Notification(AComponent: TComponent; Operation: TOperation);
var
  i: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FImages then
  begin
    FImages.UnRegisterChanges(FImagesLink);
    FImages := nil;
    Invalidate;
  end;
  if AComponent = FShownControl then FShownControl := nil;
  if FItems <> nil then
    for i := 0 to FItems.Count - 1 do
      if FItems[i].FControl = AComponent then FItems[i].FControl := nil;
end;

procedure TTyCustomNavigationView.ItemsChanged;
var
  L: TTyNavigationViewLayout;
  selectionLost: Boolean;
begin
  { The inherited constructor already repaints (and so asks the style) before the items exist. }
  if (FItems = nil) or (csLoading in ComponentState) then Exit;
  { The scroll stays inside what the items need now. }
  L := Layout;
  if FTopIndex <> L.TopIndex then FTopIndex := L.TopIndex;
  if (FHoverIndex >= FItems.Count) then FHoverIndex := -1;
  selectionLost := (FSelectedID >= 0) and not SelectableIndex(GetItemIndex);
  if selectionLost then FSelectedID := -1;
  ApplyItemControls;
  Invalidate;
  if selectionLost and not (csDesigning in ComponentState) and Assigned(FOnChange) then
    FOnChange(Self);
end;

function TTyCustomNavigationView.SelectableIndex(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FItems.Count) and FItems[AIndex].Visible
    and FItems[AIndex].Enabled;
end;

function TTyCustomNavigationView.VisibleIndexes: TIntegerDynArray;
var
  i, n: Integer;
begin
  Result := nil;
  SetLength(Result, FItems.Count);
  n := 0;
  for i := 0 to FItems.Count - 1 do
    if FItems[i].Visible then
    begin
      Result[n] := i;
      Inc(n);
    end;
  SetLength(Result, n);
end;

function TTyCustomNavigationView.PosOfIndex(AIndex: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  if (AIndex < 0) or (AIndex >= FItems.Count) or not FItems[AIndex].Visible then Exit;
  Result := 0;
  for i := 0 to AIndex - 1 do
    if FItems[i].Visible then Inc(Result);
end;

{ --- selection -------------------------------------------------------------------------- }

function TTyCustomNavigationView.GetItemIndex: Integer;
var
  it: TCollectionItem;
begin
  if csLoading in ComponentState then
  begin
    if FHasPendingIndex then Exit(FPendingIndex);
  end;
  Result := -1;
  if FSelectedID < 0 then Exit;
  it := FItems.FindItemID(FSelectedID);
  if it <> nil then Result := it.Index;
end;

procedure TTyCustomNavigationView.SetItemIndex(AValue: Integer);
begin
  if csLoading in ComponentState then
  begin
    { The items may not be read yet: Loaded applies it. }
    FPendingIndex := AValue;
    FHasPendingIndex := True;
    Exit;
  end;
  if AValue < -1 then AValue := -1;
  if AValue = GetItemIndex then Exit;
  if (AValue >= 0) and not SelectableIndex(AValue) then Exit;
  ChangeItemIndex(AValue);
end;

function TTyCustomNavigationView.ChangeItemIndex(ANewIndex: Integer): Boolean;
var
  allow: Boolean;
begin
  Result := False;
  allow := True;
  if Assigned(FOnChanging) then FOnChanging(Self, ANewIndex, allow);
  if not allow then Exit;
  if ANewIndex >= 0 then
  begin
    FSelectedID := FItems[ANewIndex].ID;
    FFocusID := FSelectedID;
    ScrollIntoView(ANewIndex);
  end
  else
    FSelectedID := -1;
  ApplyItemControls;
  Invalidate;
  Result := True;
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TTyCustomNavigationView.ActiveItem: TTyNavigationViewItem;
var
  i: Integer;
begin
  i := GetItemIndex;
  if (i >= 0) and (i < FItems.Count) then Result := FItems[i] else Result := nil;
end;

procedure TTyCustomNavigationView.ApplyItemControls;
var
  i, sel: Integer;
  shown, previous: TControl;
begin
  if [csDesigning, csLoading, csDestroying] * ComponentState <> [] then Exit;
  sel := GetItemIndex;
  shown := nil;
  if (sel >= 0) and (sel < FItems.Count) then shown := FItems[sel].FControl;
  previous := FShownControl;
  FShownControl := shown;
  if (previous <> nil) and (previous <> shown) then previous.Hide;
  for i := 0 to FItems.Count - 1 do
    if (FItems[i].FControl <> nil) and (FItems[i].FControl <> shown) then
      FItems[i].FControl.Visible := False;
  if shown <> nil then shown.Visible := True;
end;

function TTyCustomNavigationView.GetFocusIndex: Integer;
var
  it: TCollectionItem;
begin
  Result := -1;
  if FFocusID < 0 then Exit;
  it := FItems.FindItemID(FFocusID);
  if it <> nil then Result := it.Index;
end;

procedure TTyCustomNavigationView.SetFocusIndex(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  if FItems[AIndex].ID = FFocusID then Exit;
  FFocusID := FItems[AIndex].ID;
  ScrollIntoView(AIndex);
  Invalidate;
end;

{ --- mode, sizes ------------------------------------------------------------------------ }

procedure TTyCustomNavigationView.SetMode(AValue: TTyNavigationViewMode);
begin
  if FMode = AValue then Exit;
  FMode := AValue;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  ApplyModeWidth;
  ItemsChanged;
end;

procedure TTyCustomNavigationView.ApplyModeWidth;
var
  host: ITyPaneHost;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  { A view that fills its place, or whose pane sets its width, keeps the width it is given. }
  if FindPaneHost(host) or not (Align in [alNone, alLeft, alRight]) then Exit;
  Width := ModeWidthPx(FMode);
end;

procedure TTyCustomNavigationView.SetCollapsedMode(AValue: TTyNavigationViewMode);
begin
  if AValue = nvmNormal then AValue := nvmCompact;
  FCollapsedMode := AValue;
end;

function TTyCustomNavigationView.ModeWidthPx(AMode: TTyNavigationViewMode): Integer;
var
  ppi, w: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  case AMode of
    nvmCompact: w := FCompactWidth;
    nvmNarrow:  w := FNarrowWidth;
  else
    w := FExpandedWidth;
  end;
  Result := MulDiv(w, ppi, 96);
end;

procedure TTyCustomNavigationView.SetExpandedWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FExpandedWidth = AValue then Exit;
  FExpandedWidth := AValue;
  if FMode = nvmNormal then ApplyModeWidth;
end;

procedure TTyCustomNavigationView.SetCompactWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FCompactWidth = AValue then Exit;
  FCompactWidth := AValue;
  if FMode = nvmCompact then ApplyModeWidth;
end;

procedure TTyCustomNavigationView.SetNarrowWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FNarrowWidth = AValue then Exit;
  FNarrowWidth := AValue;
  if FMode = nvmNarrow then ApplyModeWidth;
end;

procedure TTyCustomNavigationView.SetItemHeight(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FItemHeight = AValue then Exit;
  FItemHeight := AValue;
  ItemsChanged;
end;

procedure TTyCustomNavigationView.SetItemSpacing(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FItemSpacing = AValue then Exit;
  FItemSpacing := AValue;
  ItemsChanged;
end;

procedure TTyCustomNavigationView.SetShowMenuButton(AValue: Boolean);
begin
  if FShowMenuButton = AValue then Exit;
  FShowMenuButton := AValue;
  ItemsChanged;
end;

procedure TTyCustomNavigationView.SetSelectionStyle(AValue: TTyNavigationViewSelectionStyle);
begin
  if FSelectionStyle = AValue then Exit;
  FSelectionStyle := AValue;
  Invalidate;
end;

procedure TTyCustomNavigationView.SetFollowPane(AValue: Boolean);
var
  host: ITyPaneHost;
begin
  if FFollowPane = AValue then Exit;
  FFollowPane := AValue;
  if FFollowPane and ([csLoading, csDestroying] * ComponentState = []) and FindPaneHost(host) then
    PaneChanged(host);
end;

procedure TTyCustomNavigationView.SetOnDrawItem(AValue: TTyDrawItemEvent);
begin
  FOnDrawItem := AValue;
  Invalidate;
end;

procedure TTyCustomNavigationView.SetOnDrawItemContent(AValue: TTyNavigationViewDrawItemContentEvent);
begin
  FOnDrawItemContent := AValue;
  Invalidate;
end;

function TTyCustomNavigationView.ItemHeightPx(APPI: Integer): Integer;
var
  h, nh: Integer;
  s: TTyStyleSet;
begin
  if APPI <= 0 then APPI := 96;
  if FItemHeight > 0 then h := FItemHeight
  else h := StyleMetric(TyNavViewItemHeightVar, TyNavViewItemHeightDef);
  Result := MulDiv(Max(1, h), APPI, 96);
  if FMode = nvmNarrow then
  begin
    { The icon over one line of caption, in the narrow item's padding. }
    s := ItemStyle(-1, [tysNormal]);
    nh := TyFieldPreferredHeight(s, ResolveFontSize(s), APPI) + IconPx(APPI)
      + MulDiv(s.Padding.Top, APPI, 96);
    if nh > Result then Result := nh;
  end;
end;

function TTyCustomNavigationView.SpacingPx(APPI: Integer): Integer;
var
  v: Integer;
begin
  if APPI <= 0 then APPI := 96;
  if FItemSpacing >= 0 then v := FItemSpacing
  else v := StyleMetric(TyNavViewItemSpacingVar, TyNavViewItemSpacingDef);
  Result := MulDiv(Max(0, v), APPI, 96);
end;

function TTyCustomNavigationView.IconPx(APPI: Integer): Integer;
begin
  if APPI <= 0 then APPI := 96;
  Result := MulDiv(Max(1, StyleMetric(TyNavViewIconSizeVar, TyNavViewIconSizeDef)), APPI, 96);
end;

function TTyCustomNavigationView.EffectiveSelectionStyle: TTyNavigationViewSelectionStyle;
var
  t: string;
begin
  if FSelectionStyle <> nvssDefault then Exit(FSelectionStyle);
  t := LowerCase(Trim(StyleToken(TyNavViewSelectionStyleVar, TyNavViewSelectionStyleDef)));
  if t = 'bar' then Result := nvssBar
  else if t = 'fill' then Result := nvssFill
  else Result := nvssPill;
end;

function TTyCustomNavigationView.ItemClasses: string;
const
  CStyleClass: array[TTyNavigationViewSelectionStyle] of string = ('pill', 'pill', 'bar', 'fill');
begin
  Result := CStyleClass[EffectiveSelectionStyle];
  if FMode = nvmNarrow then Result := Result + ' narrow';
  if StyleClass <> '' then Result := StyleClass + ' ' + Result;
end;

function TTyCustomNavigationView.ItemStates(AIndex: Integer): TTyStateSet;
var
  selected: Boolean;
begin
  Result := [];
  selected := (AIndex >= 0) and (AIndex = GetItemIndex);
  if selected then Include(Result, tysSelected);
  if not IsEnabled or ((AIndex >= 0) and (AIndex < FItems.Count) and not FItems[AIndex].Enabled) then
  begin
    Include(Result, tysDisabled);
    Exit;
  end;
  { The selected item keeps its look under the pointer: :hover would wash it out. }
  if not selected then
  begin
    if (FPressPart = nvpItem) and (FPressIndex = AIndex) then Include(Result, tysActive)
    else if (FHoverPart = nvpItem) and (FHoverIndex = AIndex) then Include(Result, tysHover);
  end;
  if Focused and (AIndex >= 0) and (AIndex = GetFocusIndex) then Include(Result, tysFocused);
  if Result = [] then Include(Result, tysNormal);
end;

function TTyCustomNavigationView.ItemStyle(AIndex: Integer; const AStates: TTyStateSet): TTyStyleSet;
begin
  Result := PartStyle(TyNavigationViewItemKey, ItemClasses, AStates);
end;

function TTyCustomNavigationView.OwnerDrawStateOf(AIndex: Integer): TOwnerDrawState;
var
  st: TTyStateSet;
begin
  Result := [];
  st := ItemStates(AIndex);
  if tysSelected in st then Include(Result, odSelected);
  if tysHover in st then Include(Result, odHotLight);
  if tysFocused in st then Include(Result, odFocused);
  if tysDisabled in st then Result := Result + [odDisabled, odGrayed];
end;

{ --- layout ----------------------------------------------------------------------------- }

function TTyCustomNavigationView.Layout: TTyNavigationViewLayout;
var
  ppi, itemH, iconSz, menuW, menuH: Integer;
  S, itStyle: TTyStyleSet;
  inner: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  inner := Rect(0, 0, ClientWidth, ClientHeight);
  { The frame's border and padding (BorderWidth is in the padding: this view draws its own
    content). }
  if TyBorderVisible(S) then
    InflateRect(inner, -MulDiv(S.BorderWidth, ppi, 96), -MulDiv(S.BorderWidth, ppi, 96));
  Inc(inner.Left, MulDiv(S.Padding.Left, ppi, 96));
  Inc(inner.Top, MulDiv(S.Padding.Top, ppi, 96));
  Dec(inner.Right, MulDiv(S.Padding.Right, ppi, 96));
  Dec(inner.Bottom, MulDiv(S.Padding.Bottom, ppi, 96));
  if inner.Right < inner.Left then inner.Right := inner.Left;
  if inner.Bottom < inner.Top then inner.Bottom := inner.Top;
  itemH := ItemHeightPx(ppi);
  iconSz := IconPx(ppi);
  { The menu button lines its glyph up with the items' icons: in the normal mode a square
    whose middle is the icon's, otherwise the whole row (the icons are centred there). }
  if FMode = nvmNormal then
  begin
    itStyle := ItemStyle(-1, [tysNormal]);
    menuW := 2 * MulDiv(itStyle.Padding.Left, ppi, 96) + iconSz;
  end
  else
    menuW := inner.Right - inner.Left;
  { The menu row is as tall as an item of the normal mode (not a narrow item's icon and
    caption). }
  if FItemHeight > 0 then menuH := FItemHeight
  else menuH := StyleMetric(TyNavViewItemHeightVar, TyNavViewItemHeightDef);
  menuH := MulDiv(Max(1, menuH), ppi, 96);
  Result := TyNavigationViewLayout(inner, FShowMenuButton, menuW, menuH, itemH, SpacingPx(ppi),
    MulDiv(Max(0, StyleMetric(TyNavViewScrollButtonHeightVar, TyNavViewScrollButtonHeightDef)), ppi, 96),
    Length(VisibleIndexes), FTopIndex);
end;

function TTyCustomNavigationView.ItemRect(AIndex: Integer): TRect;
var
  L: TTyNavigationViewLayout;
begin
  Result := Rect(0, 0, 0, 0);
  if PosOfIndex(AIndex) < 0 then Exit;
  L := Layout;
  Result := TyNavigationViewItemRect(L, PosOfIndex(AIndex));
  if IsRightToLeft then Result := TyMirrorRectX(Result, ClientWidth);
end;

function TTyCustomNavigationView.PartAt(X, Y: Integer; out AIndex: Integer): TTyNavigationViewPart;
var
  L: TTyNavigationViewLayout;
  pos: Integer;
  vis: TIntegerDynArray;

  function Inside(const R: TRect): Boolean;
  begin
    Result := (R.Right > R.Left) and (X >= R.Left) and (X < R.Right) and (Y >= R.Top) and (Y < R.Bottom);
  end;

begin
  AIndex := -1;
  Result := nvpNone;
  if IsRightToLeft then X := ClientWidth - 1 - X;   // the layout is left to right
  L := Layout;
  if Inside(L.MenuButton) then Exit(nvpMenuButton);
  if L.Overflow then
  begin
    if Inside(L.ScrollUp) then Exit(nvpScrollUp);
    if Inside(L.ScrollDown) then Exit(nvpScrollDown);
  end;
  pos := TyNavigationViewPosAt(L, X, Y);
  if pos < 0 then Exit;
  vis := VisibleIndexes;
  if pos < Length(vis) then
  begin
    AIndex := vis[pos];
    Result := nvpItem;
  end;
end;

function TTyCustomNavigationView.ItemIndexFromPoint(const P: TPoint): Integer;
begin
  if PartAt(P.X, P.Y, Result) <> nvpItem then Result := -1;
end;

function TTyCustomNavigationView.ItemFromPoint(const P: TPoint): TTyNavigationViewItem;
var
  i: Integer;
begin
  i := ItemIndexFromPoint(P);
  if i >= 0 then Result := FItems[i] else Result := nil;
end;

procedure TTyCustomNavigationView.SetTopIndex(AValue: Integer);
var
  L: TTyNavigationViewLayout;
begin
  FTopIndex := AValue;
  L := Layout;
  FTopIndex := L.TopIndex;   // clamped
  Invalidate;
end;

procedure TTyCustomNavigationView.ScrollItems(ADelta: Integer);
begin
  SetTopIndex(FTopIndex + ADelta);
end;

procedure TTyCustomNavigationView.ScrollIntoView(AIndex: Integer);
var
  L: TTyNavigationViewLayout;
  t: Integer;
begin
  if csLoading in ComponentState then Exit;
  L := Layout;
  t := TyNavigationViewScrollTo(L, PosOfIndex(AIndex));
  if t <> FTopIndex then
  begin
    FTopIndex := t;
    Invalidate;
  end;
end;

{ --- pane ------------------------------------------------------------------------------- }

function TTyCustomNavigationView.FindPaneHost(out AHost: ITyPaneHost): Boolean;
var
  p: TWinControl;
begin
  Result := False;
  AHost := nil;
  if not FFollowPane then Exit;
  p := Parent;
  while p <> nil do
  begin
    if Supports(p, ITyPaneHost, AHost) then Exit(True);
    p := p.Parent;
  end;
  AHost := nil;
end;

procedure TTyCustomNavigationView.PaneChanged(const AHost: ITyPaneHost);
var
  st: TTySplitViewState;
begin
  if not FFollowPane or (AHost = nil) then Exit;
  st := AHost.PaneState;
  FPaneMoving := st in [svsOpening, svsClosing];
  { Closed to its strip: the collapsed mode. Open, opening or closing: normal -- the captions
    are uncovered as the pane widens, and cut off as it narrows. A pane that closes away
    entirely leaves the mode alone: nothing of the view shows. }
  if st = svsClosed then
  begin
    if AHost.PaneCloseStyle = svcCompact then SetMode(FCollapsedMode);
  end
  else
    SetMode(nvmNormal);
  Invalidate;
end;

procedure TTyCustomNavigationView.MenuButtonClick;
var
  host: ITyPaneHost;
begin
  if FindPaneHost(host) then
    host.TogglePane
  else if FMode = nvmNormal then
    SetMode(FCollapsedMode)
  else
    SetMode(nvmNormal);
  if Assigned(FOnMenuButtonClick) then FOnMenuButtonClick(Self);
end;

{ --- life ------------------------------------------------------------------------------- }

procedure TTyCustomNavigationView.Loaded;
var
  i, pending: Integer;
  host: ITyPaneHost;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);
  for i := 0 to FItems.Count - 1 do FItems[i].ResolveImageIndex;
  if FHasPendingIndex then
  begin
    pending := FPendingIndex;
    FHasPendingIndex := False;
    FPendingIndex := -1;
    { Silently: reading a form is not a choice of the user's. }
    if SelectableIndex(pending) then FSelectedID := FItems[pending].ID else FSelectedID := -1;
    FFocusID := FSelectedID;
  end;
  if FindPaneHost(host) then PaneChanged(host);
  ApplyItemControls;
  ItemsChanged;
end;

procedure TTyCustomNavigationView.SetParent(AParent: TWinControl);
var
  host: ITyPaneHost;
begin
  inherited SetParent(AParent);
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if FindPaneHost(host) then PaneChanged(host);
end;

procedure TTyCustomNavigationView.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;
  ItemsChanged;
end;

procedure TTyCustomNavigationView.DoEnter;
begin
  inherited DoEnter;
  { The keyboard starts on the selected item, else on the first one it can take. }
  if GetFocusIndex < 0 then
  begin
    if GetItemIndex >= 0 then FFocusID := FSelectedID
    else if Length(VisibleIndexes) > 0 then FFocusID := FItems[VisibleIndexes[0]].ID;
  end;
  Invalidate;
end;

procedure TTyCustomNavigationView.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

{ --- input ------------------------------------------------------------------------------ }

procedure TTyCustomNavigationView.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  part: TTyNavigationViewPart;
  idx: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button <> mbLeft) or not IsEnabled then Exit;
  if Application <> nil then Application.CancelHint;
  part := PartAt(X, Y, idx);
  FPressPart := part;
  FPressIndex := idx;
  case part of
    nvpItem:
      if SelectableIndex(idx) then
      begin
        SetFocusIndex(idx);
        if idx <> GetItemIndex then ChangeItemIndex(idx);
        if FItemsDraggable and not (csDesigning in ComponentState) then
        begin
          FDragID := FItems[idx].ID;
          FDragOrigin := idx;
          FDragStartY := Y;
          FDragging := False;
        end;
      end;
    nvpScrollUp: ScrollItems(-1);
    nvpScrollDown: ScrollItems(1);
  end;
  Invalidate;
end;

procedure TTyCustomNavigationView.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  part: TTyNavigationViewPart;
  idx, target, pos, ppi: Integer;
  L: TTyNavigationViewLayout;
  vis: TIntegerDynArray;
  dragged: TCollectionItem;
begin
  inherited MouseMove(Shift, X, Y);
  { Drag to reorder: past the threshold the item follows the pointer from slot to slot. }
  dragged := FItems.FindItemID(FDragID);
  if (dragged <> nil) and (ssLeft in Shift) then
  begin
    ppi := Font.PixelsPerInch;
    if ppi <= 0 then ppi := 96;
    if not FDragging and (Abs(Y - FDragStartY) >= MulDiv(6, ppi, 96)) then FDragging := True;
    if FDragging then
    begin
      L := Layout;
      if L.Overflow then
      begin
        if Y < L.ItemsArea.Top then ScrollItems(-1)
        else if Y >= L.ItemsArea.Bottom then ScrollItems(1);
        L := Layout;
      end;
      vis := VisibleIndexes;
      if Length(vis) > 0 then
      begin
        { The slot under the pointer: the dragged item takes it, the others close up. }
        pos := L.TopIndex + Max(0, Y - L.ItemsArea.Top) div Max(1, L.ItemHeight + L.Spacing);
        if pos < 0 then pos := 0;
        if pos > High(vis) then pos := High(vis);
        target := vis[pos];
        if target <> dragged.Index then
        begin
          dragged.Index := target;
          FPressIndex := target;
          FHoverIndex := target;
          Invalidate;
        end;
      end;
      Exit;
    end;
  end;
  part := PartAt(X, Y, idx);
  if (part <> FHoverPart) or (idx <> FHoverIndex) then
  begin
    FHoverPart := part;
    FHoverIndex := idx;
    Invalidate;
    {$IF LCL_FULLVERSION < 4000000}
    { LCL 4 asks for a new hint when the pointer leaves the last one's rect; before 4.0 only on
      reaching another control (TTyTabStrip does the same). }
    if ShowHint and (Application <> nil) then Application.ActivateHint(Mouse.CursorPos);
    {$ENDIF}
  end;
end;

procedure TTyCustomNavigationView.ClearPointerPress(out AFromIndex, AToIndex: Integer);
var
  dragged: TCollectionItem;
begin
  AFromIndex := -1;
  AToIndex := -1;
  if FDragging then
  begin
    dragged := FItems.FindItemID(FDragID);
    if (dragged <> nil) and (dragged.Index <> FDragOrigin) then
    begin
      AFromIndex := FDragOrigin;
      AToIndex := dragged.Index;
    end;
  end;
  FPressPart := nvpNone;
  FPressIndex := -1;
  FDragID := -1;
  FDragOrigin := -1;
  FDragging := False;
end;

procedure TTyCustomNavigationView.WMLButtonUp(var Message: TLMLButtonUp);
begin
  { LCL releases capture before calling MouseUp for an ordinary release. }
  FReleasingPointer := True;
  try
    inherited;
  finally
    FReleasingPointer := False;
  end;
end;

procedure TTyCustomNavigationView.CaptureChanged;
var
  fromIdx, toIdx: Integer;
begin
  inherited CaptureChanged;
  if FReleasingPointer or (GetCaptureControl = Self) or (FPressPart = nvpNone) or
    (csDestroying in ComponentState) then Exit;
  ClearPointerPress(fromIdx, toIdx);
  Invalidate;
  { Dragging already moved the item; losing capture commits that new order too. }
  if (fromIdx >= 0) and Assigned(FOnReorder) then FOnReorder(Self, fromIdx, toIdx);
end;

procedure TTyCustomNavigationView.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  part: TTyNavigationViewPart;
  idx, fromIdx, toIdx: Integer;
  wasMenu: Boolean;
begin
  if Button = mbLeft then
  begin
    wasMenu := FPressPart = nvpMenuButton;
    ClearPointerPress(fromIdx, toIdx);
  end;
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  Invalidate;
  if (fromIdx >= 0) and Assigned(FOnReorder) then FOnReorder(Self, fromIdx, toIdx);
  { The menu button clicks on the release over it, as a button does. }
  if wasMenu and IsEnabled then
  begin
    part := PartAt(X, Y, idx);
    if part = nvpMenuButton then MenuButtonClick;
  end;
end;

procedure TTyCustomNavigationView.MouseLeave;
begin
  inherited MouseLeave;
  if (FHoverPart <> nvpNone) or (FHoverIndex <> -1) then
  begin
    FHoverPart := nvpNone;
    FHoverIndex := -1;
    Invalidate;
  end;
end;

function TTyCustomNavigationView.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  L: TTyNavigationViewLayout;
  before: Integer;
begin
  { OnMouseWheel and its Up / Down twins first; Handled there stops the scroll. }
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  Result := False;
  if not FMouseWheelScroll or (WheelDelta = 0) then Exit;
  L := Layout;
  if not L.Overflow then Exit;
  before := FTopIndex;
  if WheelDelta > 0 then ScrollItems(-1) else ScrollItems(1);
  if Application <> nil then Application.CancelHint;
  Result := FTopIndex <> before;
end;

procedure TTyCustomNavigationView.KeyDown(var Key: Word; Shift: TShiftState);
var
  vis: TIntegerDynArray;
  pos, i, start, stepTo: Integer;

  function NextSelectable(AFrom, AStep: Integer): Integer;
  var
    p: Integer;
  begin
    Result := -1;
    p := AFrom;
    while (p >= 0) and (p <= High(vis)) do
    begin
      if FItems[vis[p]].Enabled then Exit(p);
      Inc(p, AStep);
    end;
  end;

begin
  inherited KeyDown(Key, Shift);
  if (Key = 0) or not IsEnabled or (Shift * [ssCtrl, ssAlt, ssShift] <> []) then Exit;
  vis := VisibleIndexes;
  if Length(vis) = 0 then Exit;
  start := PosOfIndex(GetFocusIndex);
  stepTo := -1;
  case Key of
    VK_UP, VK_LEFT:
      begin
        if start < 0 then stepTo := NextSelectable(High(vis), -1)
        else stepTo := NextSelectable(start - 1, -1);
        if stepTo < 0 then stepTo := start;
      end;
    VK_DOWN, VK_RIGHT:
      begin
        if start < 0 then stepTo := NextSelectable(0, 1)
        else stepTo := NextSelectable(start + 1, 1);
        if stepTo < 0 then stepTo := start;
      end;
    VK_HOME: stepTo := NextSelectable(0, 1);
    VK_END:  stepTo := NextSelectable(High(vis), -1);
    VK_RETURN, VK_SPACE:
      begin
        i := GetFocusIndex;
        if SelectableIndex(i) and (i <> GetItemIndex) then ChangeItemIndex(i);
        Key := 0;
        Exit;
      end;
  else
    Exit;
  end;
  Key := 0;
  if stepTo >= 0 then
  begin
    pos := stepTo;
    SetFocusIndex(vis[pos]);
  end;
end;

procedure TTyCustomNavigationView.CMHintShow(var Message: TLMessage);
var
  Info: PHintInfo;
  idx: Integer;
  txt: string;
begin
  Info := PHintInfo(Message.LParam);
  if Info <> nil then
    if PartAt(Info^.CursorPos.X, Info^.CursorPos.Y, idx) = nvpItem then
    begin
      txt := FItems[idx].Hint;
      { A compact item shows no caption: its caption is its hint. }
      if (txt = '') and (FMode = nvmCompact) then txt := FItems[idx].Caption;
      if txt <> '' then Info^.HintStr := txt;
      Info^.CursorRect := ItemRect(idx);
    end;
  inherited;
end;

{ --- paint ------------------------------------------------------------------------------ }

function TTyCustomNavigationView.ItemContentRect(const AItem: TRect; const AStyle: TTyStyleSet;
  APPI: Integer): TRect;
begin
  Result := Rect(AItem.Left + MulDiv(AStyle.Padding.Left, APPI, 96),
    AItem.Top + MulDiv(AStyle.Padding.Top, APPI, 96),
    AItem.Right - MulDiv(AStyle.Padding.Right, APPI, 96),
    AItem.Bottom - MulDiv(AStyle.Padding.Bottom, APPI, 96));
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

procedure TTyCustomNavigationView.PaintItem(P: TTyPainter; AIndex: Integer; const AItem: TRect;
  const AStates: TTyStateSet; ABackground, AContent, AFocus: Boolean);
var
  s, indS: TTyStyleSet;
  it: TTyNavigationViewItem;
  ppi, iconSz, gap, iw, ih, x, y, img: Integer;
  content, iconR, textR, indR, ring: TRect;
  rtl, hasImages: Boolean;
  selStyle: TTyNavigationViewSelectionStyle;
  railTxt: string;
  ink: TTyColor;
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  it := FItems[AIndex];
  ppi := P.PPI;
  rtl := P.RightToLeft;
  s := ItemStyle(AIndex, AStates);
  selStyle := EffectiveSelectionStyle;
  if ABackground then
  begin
    if tpBackground in s.Present then
      P.FillBackground(AItem, s.Background, TyEffectiveCorners(s), TyBorderVisible(s));
    if TyBorderVisible(s) then
      P.StrokeBorder(AItem, TyEffectiveCorners(s), s.BorderWidth, s.BorderColor);
    { The indicator: a bar on the reading-start edge of the selected item. }
    if (tysSelected in AStates) and (selStyle in [nvssPill, nvssBar]) then
    begin
      indS := ActiveController.Model.ResolveStyle(TyNavigationViewIndicatorKey, ItemClasses,
        TyStatesUnlessDisabled(Self, [tysNormal]));
      if tpBackground in indS.Present then
      begin
        iw := MulDiv(Max(1, StyleMetric(TyNavViewIndicatorWidthVar, TyNavViewIndicatorWidthDef)), ppi, 96);
        if selStyle = nvssBar then
          ih := AItem.Bottom - AItem.Top
        else
          ih := Min(AItem.Bottom - AItem.Top,
            MulDiv(Max(1, StyleMetric(TyNavViewIndicatorHeightVar, TyNavViewIndicatorHeightDef)), ppi, 96));
        y := AItem.Top + (AItem.Bottom - AItem.Top - ih) div 2;
        if rtl then
          indR := Rect(AItem.Right - iw, y, AItem.Right, y + ih)
        else
          indR := Rect(AItem.Left, y, AItem.Left + iw, y + ih);
        P.FillBackground(indR, indS.Background, TyEffectiveCorners(indS));
      end;
    end;
  end;
  if AContent then
  begin
    content := ItemContentRect(AItem, s, ppi);
    iconSz := IconPx(ppi);
    gap := MulDiv(Max(0, StyleMetric(TyNavViewIconGapVar, TyNavViewIconGapDef)), ppi, 96);
    hasImages := FImages <> nil;
    img := -1;
    if hasImages then
    begin
      img := it.ImageIndex;
      if (img < 0) or (img >= TyImageCount(FImages)) then img := -1;
    end;
    ink := s.TextColor;
    case FMode of
      nvmNormal:
        begin
          { Icon at the reading start, then the caption. With a list, every item keeps the
            icon's slot so the captions line up. }
          textR := content;
          if hasImages then
          begin
            if rtl then
              iconR := Rect(content.Right - iconSz, 0, content.Right, 0)
            else
              iconR := Rect(content.Left, 0, content.Left + iconSz, 0);
            iconR.Top := (AItem.Top + AItem.Bottom - iconSz) div 2;
            iconR.Bottom := iconR.Top + iconSz;
            if img >= 0 then
              TyBlitImageScaled(P, FImages, img, iconR.Left, iconR.Top, iconSz,
                tysDisabled in AStates, ink);
            if rtl then textR.Right := iconR.Left - gap else textR.Left := iconR.Right + gap;
          end;
          if (it.Caption <> '') and (textR.Right > textR.Left) then
            P.DrawText(Rect(textR.Left, AItem.Top, textR.Right, AItem.Bottom), it.Caption,
              s.FontName, ResolveFontSize(s), s.FontWeight, ink, taLeftJustify, tlCenter,
              not FPaneMoving);
        end;
      nvmCompact:
        begin
          x := (AItem.Left + AItem.Right - iconSz) div 2;
          y := (AItem.Top + AItem.Bottom - iconSz) div 2;
          if img >= 0 then
            TyBlitImageScaled(P, FImages, img, x, y, iconSz, tysDisabled in AStates, ink)
          else
          begin
            { No icon: the caption's first character stands in for it, as on the grouped
              panel's collapsed rail. }
            railTxt := TyListGroupRailChar(it.Caption);
            if railTxt <> '' then
              P.DrawText(AItem, railTxt, s.FontName, ResolveFontSize(s), s.FontWeight, ink,
                taCenter, tlCenter, False);
          end;
        end;
      nvmNarrow:
        begin
          { The icon, then the caption under it; the pair centred in the item. }
          ih := TyFieldPreferredHeight(s, ResolveFontSize(s), ppi)
            - MulDiv(s.Padding.Top + s.Padding.Bottom, ppi, 96);
          y := AItem.Top + (AItem.Bottom - AItem.Top - (iconSz + MulDiv(s.Padding.Top, ppi, 96) + ih)) div 2;
          x := (AItem.Left + AItem.Right - iconSz) div 2;
          if img >= 0 then
            TyBlitImageScaled(P, FImages, img, x, y, iconSz, tysDisabled in AStates, ink)
          else
          begin
            railTxt := TyListGroupRailChar(it.Caption);
            if railTxt <> '' then
              P.DrawText(Rect(AItem.Left, y, AItem.Right, y + iconSz), railTxt, s.FontName,
                ResolveFontSize(s), s.FontWeight, ink, taCenter, tlCenter, False);
          end;
          textR := Rect(content.Left, y + iconSz + MulDiv(s.Padding.Top, ppi, 96),
            content.Right, y + iconSz + MulDiv(s.Padding.Top, ppi, 96) + ih);
          if (it.Caption <> '') and (textR.Right > textR.Left) then
            P.DrawText(textR, it.Caption, s.FontName, ResolveFontSize(s), s.FontWeight, ink,
              taCenter, tlCenter, True);
        end;
    end;
  end;
  if AFocus and (tysFocused in AStates) and (tpOutline in s.Present)
     and (s.OutlineWidth > 0) and (TyAlphaOf(s.OutlineColor) > 0) then
  begin
    ring := AItem;
    InflateRect(ring, MulDiv(s.OutlineOffset, ppi, 96), MulDiv(s.OutlineOffset, ppi, 96));
    if (ring.Right > ring.Left) and (ring.Bottom > ring.Top) then
      P.StrokeBorder(ring, TyEffectiveCorners(s), s.OutlineWidth, s.OutlineColor);
  end;
end;

function TTyCustomNavigationView.DrawItemContentInLayer(P: TTyPainter; AIndex: Integer;
  const AContent: TRect; const AOrigin: TPoint; AState: TOwnerDrawState): Boolean;
var
  seen, dev, content: TRect;
  w, h: Integer;
  tmp: TBitmap;
  part, back: TBGRABitmap;
  defaultDraw: Boolean;
begin
  { OnDrawItemContent inside the view's own layer, so the caption the view then draws over it
    is drawn as every other item's is: by this painter, over an opaque ground (TTyTabStrip's
    content draw does the same). The handler draws on a bitmap holding that part of the item,
    in the control canvas's coordinates; what it drew goes back into the layer. }
  Result := True;
  if not Assigned(FOnDrawItemContent) then Exit;
  if not IntersectRect(seen, AContent, P.LayerBounds) then Exit;
  w := seen.Right - seen.Left;
  h := seen.Bottom - seen.Top;
  if (w <= 0) or (h <= 0) then Exit;
  dev := P.Dev(seen);
  tmp := TBitmap.Create;
  try
    tmp.PixelFormat := pf24bit;   // opaque, as a window is
    tmp.SetSize(w, h);
    part := P.Bitmap.GetPart(dev) as TBGRABitmap;
    try
      part.Draw(tmp.Canvas, Rect(0, 0, w, h), True);
    finally
      part.Free;
    end;
    MoveWindowOrgEx(tmp.Canvas.Handle, -(seen.Left + AOrigin.X), -(seen.Top + AOrigin.Y));
    content := AContent;
    Types.OffsetRect(content, AOrigin.X, AOrigin.Y);
    defaultDraw := True;
    FOnDrawItemContent(Self, tmp.Canvas, AIndex, content, AState, defaultDraw);
    MoveWindowOrgEx(tmp.Canvas.Handle, seen.Left + AOrigin.X, seen.Top + AOrigin.Y);
    { Read back through the canvas, as it was written (see TTyTabStrip). }
    back := TBGRABitmap.Create(w, h);
    try
      back.GetImageFromCanvas(tmp.Canvas, 0, 0);
      if (back.Width <> dev.Right - dev.Left) or (back.Height <> dev.Bottom - dev.Top) then
        BGRAReplace(back, back.Resample(dev.Right - dev.Left, dev.Bottom - dev.Top));
      P.Bitmap.PutImage(dev.Left, dev.Top, back, dmSet);
    finally
      back.Free;
    end;
  finally
    tmp.Free;
  end;
  Result := defaultDraw;
end;

procedure TTyCustomNavigationView.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
type
  TPendingDraw = record
    Index: Integer;
    R: TRect;
    State: TOwnerDrawState;
    FontName: string;
    FontSize: Integer;
    FontWeight: Integer;
    Ink: TColor;
    Ground: TColor;
  end;
var
  P: TTyPainter;
  S, btnS, itStyle: TTyStyleSet;
  R, itemR, glyphR, clip: TRect;
  L: TTyNavigationViewLayout;
  vis: TIntegerDynArray;
  pos, idx, n, k, lineW, lineT, cx, cy, g, iconSz: Integer;
  st: TTyStateSet;
  pend: array of TPendingDraw;
  rtl, contentOwn: Boolean;
  ink: TTyColor;
  fl: TTyFill;
  ground: TColor;

  function M(const AR: TRect): TRect;
  begin
    if rtl then Result := TyMirrorRectX(AR, R.Right) else Result := AR;
  end;

  function ButtonStates(APart: TTyNavigationViewPart; AEnabled: Boolean): TTyStateSet;
  begin
    Result := [];
    if not AEnabled or not IsEnabled then Exit([tysDisabled]);
    if FPressPart = APart then Include(Result, tysActive)
    else if FHoverPart = APart then Include(Result, tysHover);
    if Result = [] then Include(Result, tysNormal);
  end;

  procedure PaintButton(APart: TTyNavigationViewPart; const AR: TRect; AEnabled: Boolean;
    out AInk: TTyColor);
  begin
    btnS := PartStyle(TyNavigationViewButtonKey, StyleClass, ButtonStates(APart, AEnabled));
    if tpBackground in btnS.Present then
      P.FillBackground(M(AR), btnS.Background, TyEffectiveCorners(btnS));
    AInk := btnS.TextColor;
  end;

begin
  rtl := IsRightToLeft;
  pend := nil;
  n := 0;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI, rtl);
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    S := CurrentStyle;
    DrawFrame(P, R, S);
    L := Layout;
    FTopIndex := L.TopIndex;
    iconSz := IconPx(APPI);

    { The menu button: three bars, the size of an icon, lined up with the items' icons. }
    if FShowMenuButton and (L.MenuButton.Right > L.MenuButton.Left) then
    begin
      PaintButton(nvpMenuButton, L.MenuButton, True, ink);
      glyphR := M(L.MenuButton);
      cx := (glyphR.Left + glyphR.Right) div 2;
      cy := (glyphR.Top + glyphR.Bottom) div 2;
      lineW := iconSz;
      lineT := Max(1, MulDiv(1, APPI, 96));
      g := Max(lineT + 1, MulDiv(5, iconSz, 16));
      fl := Default(TTyFill);
      fl.Kind := tfkSolid;
      fl.Color := ink;
      for k := -1 to 1 do
        P.FillBackground(Rect(cx - lineW div 2, cy + k * g - lineT div 2,
          cx - lineW div 2 + lineW, cy + k * g - lineT div 2 + lineT), fl, 0);
    end;

    { The scroll buttons, when the items do not fit. }
    if L.Overflow then
    begin
      PaintButton(nvpScrollUp, L.ScrollUp, L.TopIndex > 0, ink);
      P.DrawChevron(M(L.ScrollUp), tgChevronUp, ink);
      PaintButton(nvpScrollDown, L.ScrollDown, L.TopIndex < L.MaxTopIndex, ink);
      P.DrawChevron(M(L.ScrollDown), tgChevronDown, ink);
    end;

    { The items, clipped to their band. }
    vis := VisibleIndexes;
    clip := M(L.ItemsArea);
    P.Bitmap.ClipRect := P.Dev(clip);
    for pos := L.TopIndex to High(vis) do
    begin
      itemR := TyNavigationViewItemRect(L, pos);
      if itemR.Top >= L.ItemsArea.Bottom then Break;
      idx := vis[pos];
      itemR := M(itemR);
      st := ItemStates(idx);
      if Assigned(FOnDrawItem) then
      begin
        { The handler's turn comes after the layer has landed (a draw on ACanvas now would be
          covered by it). The canvas is handed over dressed as the item. }
        itStyle := ItemStyle(idx, st);
        ground := ColorToRGB(Color);
        if (tpBackground in itStyle.Present) and (itStyle.Background.Kind = tfkSolid)
           and (TyAlphaOf(itStyle.Background.Color) = 255) then
          ground := TyColorToLCL(itStyle.Background.Color)
        else if tpBackground in S.Present then
          ground := TyColorToLCL(S.Background.Color);
        if n = Length(pend) then SetLength(pend, n + 8);
        pend[n].Index := idx;
        pend[n].R := itemR;
        pend[n].State := OwnerDrawStateOf(idx);
        pend[n].FontName := itStyle.FontName;
        pend[n].FontSize := ResolveFontSize(itStyle);
        pend[n].FontWeight := itStyle.FontWeight;
        pend[n].Ink := TyColorToLCL(itStyle.TextColor);
        pend[n].Ground := ground;
        Inc(n);
        Continue;
      end;
      if Assigned(FOnDrawItemContent) then
      begin
        PaintItem(P, idx, itemR, st, True, False, False);
        itStyle := ItemStyle(idx, st);
        contentOwn := not DrawItemContentInLayer(P, idx, ItemContentRect(itemR, itStyle, APPI),
          Point(ARect.Left, ARect.Top), OwnerDrawStateOf(idx));
        PaintItem(P, idx, itemR, st, False, not contentOwn, True);
      end
      else
        PaintItem(P, idx, itemR, st, True, True, True);
    end;
    P.Bitmap.NoClip;
    P.EndPaint;

    { OnDrawItem, now that the layer is on ACanvas: each item on its own stretch, clipped to
      it and to the items' band. SaveHandleState / RestoreHandleState, not raw SaveDC: a raw
      RestoreDC leaves TCanvas believing objects are selected that are not (TTyTreeView's
      OnDrawNode says the rest). }
    clip := M(L.ItemsArea);
    Types.OffsetRect(clip, ARect.Left, ARect.Top);
    for k := 0 to n - 1 do
    begin
      itemR := pend[k].R;
      Types.OffsetRect(itemR, ARect.Left, ARect.Top);
      ACanvas.SaveHandleState;
      try
        IntersectClipRect(ACanvas.Handle, clip.Left, clip.Top, clip.Right, clip.Bottom);
        IntersectClipRect(ACanvas.Handle, itemR.Left, itemR.Top, itemR.Right, itemR.Bottom);
        ACanvas.Brush.Style := bsSolid;
        ACanvas.Brush.Color := pend[k].Ground;
        { The item's font, sized the one way the library sizes a canvas font. }
        TyConfigureMeasureFont(ACanvas, pend[k].FontName, pend[k].FontSize, pend[k].FontWeight, APPI);
        ACanvas.Font.Color := pend[k].Ink;
        DrawItem(ACanvas, pend[k].Index, itemR, pend[k].State);
      finally
        ACanvas.RestoreHandleState;
      end;
    end;
  finally
    P.Free;
  end;
end;

procedure TTyCustomNavigationView.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomNavigationView.DrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
  AState: TOwnerDrawState);
begin
  if Assigned(FOnDrawItem) then
    FOnDrawItem(Self, ACanvas, Index, ARect, AState)
  else
    DefaultDrawItem(ACanvas, Index, ARect, AState);
end;

procedure TTyCustomNavigationView.DefaultDrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
  AState: TOwnerDrawState);
var
  P: TTyPainter;
  st: TTyStateSet;
  style: TTyStyleSet;
  r: TRect;
  ground: TBGRABitmap;
begin
  if (ACanvas = nil) or (Index < 0) or (Index >= FItems.Count)
     or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  st := [];
  if odSelected in AState then Include(st, tysSelected);
  if odDisabled in AState then Include(st, tysDisabled)
  else
  begin
    if (odHotLight in AState) and not (odSelected in AState) then Include(st, tysHover);
    if odFocused in AState then Include(st, tysFocused);
  end;
  if st = [] then Include(st, tysNormal);
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, Font.PixelsPerInch, IsRightToLeft);
    r := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    if not (odBackgroundPainted in AState) then
    begin
      style := ItemStyle(Index, st);
      if (tpBackground in style.Present) and (style.Background.Kind = tfkSolid) and
        (TyAlphaOf(style.Background.Color) in [1..254]) then
      begin
        { A translucent fill must blend over the existing pixels inside the painter, as it
          does for the view's own items. Drawing its bare alpha layer to the canvas instead
          blends with different gamma and changes the selection color. }
        ground := TBGRABitmap.Create(r.Width, r.Height);
        try
          ground.GetImageFromCanvas(ACanvas, ARect.Left, ARect.Top);
          ground.AlphaFill(255);
          if (ground.Width <> P.Bitmap.Width) or (ground.Height <> P.Bitmap.Height) then
            BGRAReplace(ground, ground.Resample(P.Bitmap.Width, P.Bitmap.Height));
          P.Bitmap.PutImage(0, 0, ground, dmSet);
        finally
          ground.Free;
        end;
      end;
    end;
    PaintItem(P, Index, r, st, not (odBackgroundPainted in AState), True, True);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

end.
