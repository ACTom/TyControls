unit tyControls.ButtonGroup;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LCLIntf, LMessages, ImgList, ActnList,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller, tyControls.Accel,
  tyControls.ImageDraw, tyControls.ScrollBar;

const
  { Logical (96 ppi) fallbacks for the theme metric tokens named below. }
  TyButtonGroupDefaultIconSize = 16;
  TyButtonGroupDefaultIconGap = 6;
  TyButtonGroupDefaultGap = 2;
  TyButtonGroupDefaultInsertWidth = 2;
  TyButtonGroupIconSizeVar = '--buttongroup-icon-size';
  TyButtonGroupIconGapVar = '--buttongroup-icon-gap';
  { The space between two buttons that stand on their own (ButtonWidth or ButtonHeight set);
    the joined segments of the default bar have none. }
  TyButtonGroupGapVar = '--buttongroup-gap';
  { The thickness of the mark that shows where a dragged button will land. }
  TyButtonGroupInsertWidthVar = '--buttongroup-insert-width';

type
  { The state an owner-draw handler is told a button is in. TTyListGroupPanel's items are
    drawn with the same set.
      bdsSelected  selected (ItemIndex, or a toggled button in MultiSelect)
      bdsHot       under the mouse
      bdsFocused   the button the keyboard is on, while the control has the focus
      bdsDown      pressed: the mouse is down on it
      bdsDragged   the button being dragged to a new place
      bdsDisabled  the control or the button is disabled
      bdsInsert*   a dragged button would land on that side of this one }
  TTyButtonDrawStateItem = (bdsSelected, bdsHot, bdsFocused, bdsDown, bdsDragged, bdsDisabled,
    bdsInsertLeft, bdsInsertTop, bdsInsertRight, bdsInsertBottom);
  TTyButtonDrawState = set of TTyButtonDrawStateItem;

  { gboAllowReorder  the user drags a button to another place (OnReorderButton)
    gboFullSize      one button per row, as wide as the control
    gboGroupStyle    a click selects (ItemIndex, or MultiSelect's toggles); without it the
                     buttons are plain command buttons and nothing stays selected
    gboShowCaptions  the captions are drawn; without it only the images (the caption becomes
                     the hint of a button that has none) }
  TTyButtonGroupOption = (gboAllowReorder, gboFullSize, gboGroupStyle, gboShowCaptions);
  TTyButtonGroupOptions = set of TTyButtonGroupOption;

  TTyButtonGroupButtonEvent = procedure(Sender: TObject; Index: Integer) of object;
  { Paints one button. ACanvas is the control's canvas, clipped to ARect; the parameter style
    of TTyDrawItemEvent (tyControls.ComboBox). }
  TTyButtonGroupDrawButtonEvent = procedure(Sender: TObject; ACanvas: TCanvas; Index: Integer;
    ARect: TRect; AState: TTyButtonDrawState) of object;
  TTyButtonGroupReorderEvent = procedure(Sender: TObject; OldIndex, NewIndex: Integer) of object;

  TTyCustomButtonGroup = class;
  TTyButtonGroupButton = class;

  { Keeps a button's Caption, Hint, ImageIndex and Enabled in step with its Action, as LCL's
    menu items and buttons are. }
  TTyButtonGroupActionLink = class(TActionLink)
  protected
    FClient: TTyButtonGroupButton;
    procedure AssignClient(AClient: TObject); override;
    procedure SetCaption(const Value: string); override;
    procedure SetEnabled(Value: Boolean); override;
    procedure SetHint(const Value: string); override;
    procedure SetImageIndex(Value: Integer); override;
  public
    function IsCaptionLinked: Boolean; override;
    function IsEnabledLinked: Boolean; override;
    function IsHintLinked: Boolean; override;
    function IsImageIndexLinked: Boolean; override;
  end;

  { One button of the group. Items (a TStrings) is the view of the captions only; this is the
    whole button. }
  TTyButtonGroupButton = class(TCollectionItem)
  private
    FCaption: TCaption;
    FImageIndex: Integer;          // last written BY index; a fallback view (see ImageIndex)
    FImageName: string;            // the durable icon key, resolved against the group's Images
    FImageIndexPending: Boolean;   // an ImageIndex write not yet turned into a name
    FHint: TCaption;
    FEnabled: Boolean;
    FTag: PtrInt;
    FData: Pointer;
    FActionLink: TTyButtonGroupActionLink;
    function GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure DoActionChange(Sender: TObject);
    procedure SetCaption(const AValue: TCaption);
    procedure SetEnabled(AValue: Boolean);
    procedure SetHint(const AValue: TCaption);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    function IsCaptionStored: Boolean;
    function IsEnabledStored: Boolean;
    function IsHintStored: Boolean;
    function ImageIndexIsStored: Boolean;
    function OwnerImages: TCustomImageList;
  protected
    function GetDisplayName: string; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); virtual;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    { Turns an ImageIndex written before the group had a list into a name; idempotent. }
    procedure ResolveImageIndex;
    { The group this button is in (nil outside one). }
    function ButtonGroup: TTyCustomButtonGroup;
    property ActionLink: TTyButtonGroupActionLink read FActionLink;
    { The application's pointer for this button: not streamed. Items.Objects[] reads it. }
    property Data: Pointer read FData write FData;
    { True when this button has more than a caption to save -- what decides whether the group
      writes its Buttons or only the captions (Items) to the form file. }
    function HasMoreThanCaption: Boolean;
  published
    { Executed by a click instead of OnButtonClicked, as LCL's controls run their Action. Its
      Caption, Hint, ImageIndex and Enabled reach the button. }
    property Action: TBasicAction read GetAction write SetAction;
    property Caption: TCaption read FCaption write SetCaption stored IsCaptionStored;
    property Enabled: Boolean read FEnabled write SetEnabled stored IsEnabledStored default True;
    { Shown when the mouse rests on this button (the control's ShowHint must be on). }
    property Hint: TCaption read FHint write SetHint stored IsHintStored;
    { The icon BY NAME, resolved against the group's Images; '' = none (or ImageIndex). }
    property ImageName: string read FImageName write SetImageName;
    { The icon BY POSITION in the group's Images -- a view of ImageName; streamed only when a
      name cannot hold it (a list without names). -1 = none. }
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    { A stable key for click handlers: indexes move when buttons are added or reordered. }
    property Tag: PtrInt read FTag write FTag default 0;
  end;

  TTyButtonGroupButtons = class(TOwnedCollection)
  private
    FGroup: TTyCustomButtonGroup;
    function GetItem(AIndex: Integer): TTyButtonGroupButton;
    procedure SetItem(AIndex: Integer; AValue: TTyButtonGroupButton);
  protected
    { Every change of the buttons reaches the group here (Update only; see
      TTyListGroupItems.Update for why not Notify). }
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AGroup: TTyCustomButtonGroup);
    function Add: TTyButtonGroupButton;
    function AddButton(const ACaption: string; AImageIndex: Integer = -1): TTyButtonGroupButton;
    function Insert(AIndex: Integer): TTyButtonGroupButton;
    property Items[AIndex: Integer]: TTyButtonGroupButton read GetItem write SetItem; default;
    property Group: TTyCustomButtonGroup read FGroup;
  end;

  { Items: the buttons' captions as a TStrings, so Items.Add('Day'), Items[i] and the form
    files that hold Items.Strings keep working. Each line is a button; Objects[] is its Data. }
  TTyButtonGroupCaptions = class(TStrings)
  private
    FButtons: TTyButtonGroupButtons;
  protected
    function Get(Index: Integer): string; override;
    function GetCount: Integer; override;
    function GetObject(Index: Integer): TObject; override;
    procedure Put(Index: Integer; const S: string); override;
    procedure PutObject(Index: Integer; AObject: TObject); override;
    procedure SetUpdateState(Updating: Boolean); override;
  public
    constructor Create(AButtons: TTyButtonGroupButtons);
    procedure Clear; override;
    procedure Delete(Index: Integer); override;
    procedure Insert(Index: Integer; const S: string); override;
    { The button moves, not only its caption: what it carries (image, hint, selection) goes
      with it. }
    procedure Move(CurIndex, NewIndex: Integer); override;
    procedure Exchange(Index1, Index2: Integer); override;
  end;

  { TTyButtonGroup — a group of buttons. By default a horizontal SEGMENTED bar: N adjacent
    cells laid out edge-to-edge, single-select (radio: ItemIndex) or multi-select (a toggle
    set: IsSelected/SetSelected). Each segment is custom-drawn through TTyPainter with the
    'TyButtonGroup' token; the selected segment(s) resolve with tysSelected, the hovered one
    with tysHover. Only the group's OUTER corners are rounded.

    The rest is opt-in and leaves that bar as it was:
      * Buttons: a collection (Caption, ImageIndex/ImageName, Hint, Enabled, Action, Tag);
        Images draws the icons. Items stays the captions' TStrings.
      * ButtonOptions: gboFullSize stacks the buttons one per row; without gboGroupStyle they
        are command buttons (OnButtonClicked, nothing stays selected); without gboShowCaptions
        only their images show; gboAllowReorder lets the user drag them (OnReorderButton).
      * ButtonWidth / ButtonHeight: buttons of that size, wrapping into rows; a themed scroll
        bar when the rows overflow.
      * OnDrawButton replaces a button's painting; OnBeforeDrawButton / OnAfterDrawButton add
        to it, and DrawDefaultButton paints the default one into a handler's rect. }
  TTyCustomButtonGroup = class(TTyCustomControl)
  private
    FButtons: TTyButtonGroupButtons;
    FItems: TTyButtonGroupCaptions;
    FImages: TCustomImageList;
    FImageChangeLink: TChangeLink;
    FButtonOptions: TTyButtonGroupOptions;
    FButtonWidth, FButtonHeight: Integer;
    FMultiSelect: Boolean;
    FItemIndex: Integer;
    { An ItemIndex read from a form file before the Items it points into; Loaded applies it.
      See SetItemIndex. }
    FStreamedItemIndex: Integer;
    FItemIndexWaits: Boolean;
    FSelected: array of Boolean;   // multi-select bit-set (kept sized to the button count)
    FItemCaps: array of string;    // #171: the buttons as they were, to carry the selection
    FItemIDs: array of Integer;    //       across an edit -- by object first, then by caption
    FHoverSeg: Integer;            // -1 = none; tracked in MouseMove for :hover styling
    FKeySeg: Integer;              // #143: the keyboard's button, -1 = none yet
    FDownIndex: Integer;           // the button the left mouse went down on, -1 = none
    FDragIndex: Integer;           // a button that may be dragged / is being dragged, -1 = none
    FDragStart: TPoint;
    FDragging: Boolean;
    FDropIndex: Integer;           // where a drop would insert (0..Count), -1 = nowhere
    FScrollOffset: Integer;        // device px the rows are shifted up by (>= 0)
    FScrollBar: TTyScrollBar;      // nil until the rows first overflow
    FSyncingScroll: Boolean;
    FRefitting: Boolean;           // guards the AutoSize re-fit in Invalidate against re-entry
    FOnSelectionChange: TNotifyEvent;
    FOnButtonClicked: TTyButtonGroupButtonEvent;
    FOnHotButton: TTyButtonGroupButtonEvent;
    FOnReorderButton: TTyButtonGroupReorderEvent;
    FOnDrawButton: TTyButtonGroupDrawButtonEvent;
    FOnBeforeDrawButton: TTyButtonGroupDrawButtonEvent;
    FOnAfterDrawButton: TTyButtonGroupDrawButtonEvent;
    function GetItems: TStrings;
    procedure SetItems(AValue: TStrings);
    procedure SetButtons(AValue: TTyButtonGroupButtons);
    function IsItemsStored: Boolean;
    function IsButtonsStored: Boolean;
    procedure SetMultiSelect(AValue: Boolean);
    procedure SetItemIndex(AValue: Integer);
    function GetItemIndex: Integer;
    procedure SetImages(AValue: TCustomImageList);
    procedure ImageListChange(Sender: TObject);
    procedure SetButtonOptions(AValue: TTyButtonGroupOptions);
    procedure SetButtonWidth(AValue: Integer);
    procedure SetButtonHeight(AValue: Integer);
    procedure SetOnDrawButton(AValue: TTyButtonGroupDrawButtonEvent);
    procedure SetOnBeforeDrawButton(AValue: TTyButtonGroupDrawButtonEvent);
    procedure SetOnAfterDrawButton(AValue: TTyButtonGroupDrawButtonEvent);
    procedure EnsureSelectedLen;
    procedure DoSelectionChange;
    procedure SetHoverSeg(AValue: Integer);
    function GroupStyle: Boolean;
    function ButtonUsable(AIndex: Integer): Boolean;
    procedure ScrollBarChange(Sender: TObject);
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
  protected
    function GetStyleTypeKey: string; override;
    { Applies an ItemIndex that was read before its Items. }
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The collection changed: carry the selection, re-fit, repaint. }
    procedure ButtonsChanged;
    { Hit-test AX to a segment and apply selection, mirroring what a click does.
      Single-select: sets ItemIndex (fires OnSelectionChange iff it changed).
      Multi-select: toggles that segment (always fires OnSelectionChange on a valid
      segment). A hit outside any segment is a no-op. Exposed to tests as a seam. }
    procedure SelectAt(AX: Integer);
    { What a click on segment seg does: select it, or toggle it in MultiSelect. Command
      buttons (no gboGroupStyle) only move the keyboard there. }
    procedure SelectSegment(seg: Integer);
    { A button was clicked (mouse, Space/Enter, its accelerator): its Action runs, else
      OnButtonClicked. }
    procedure DoButtonClicked(AIndex: Integer); virtual;
    procedure DoReorderButton(AOldIndex, ANewIndex: Integer); virtual;
    { The widest button content and the reference line height, in DEVICE px at APPI, measured
      with AStyle's font. Mnemonic markers are stripped first — they are drawn as an underline,
      not as a character, so measuring them would over-reserve. The content is the caption
      (when captions show) and the icon slot (when the button has an image). }
    procedure MeasureItems(APPI: Integer; const AStyle: TTyStyleSet;
      out AWidestPx, ALineHeightPx: Integer);
    { The size this bar actually needs, in DEVICE px, at the RESTING segment style.
        width  = COUNT x (widest content + that style's left/right padding) — every cell is
                 the same width (RenderTo tiles them evenly) and each caption is drawn inside
                 exactly that horizontal inset, so under-counting one cell clips them all.
        height = ONE line of the resolved font, and no padding: RenderTo hands DrawText the
                 segment's FULL top-to-bottom span (it insets left/right only), so vertical
                 padding is not part of what the text needs — the line itself is.
      A stacked bar (gboFullSize, no ButtonHeight) turns the two round: one cell wide, COUNT
      lines tall. Buttons of a set ButtonWidth or ButtonHeight need nothing: their size is
      given, and the rows scroll.
      Both the preferred size and the size FLOOR read this one method, so "what the bar asks
      for" and "what the bar refuses to go below" are the same measurement and cannot drift
      apart, nor drift away from RenderTo. Empty bar -> 0 on both axes. }
    procedure MeasureNeeded(out AWidthPx, AHeightPx: Integer);
    { The width the bar needs. Without this the bar keeps its designed width and a theme with
      roomier padding (xp asks for 12px where the default asks 6px, i.e. 24px more per cell)
      ellipsises every segment. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { Clamp the bar so it can never be smaller than the captions it must draw. The theme's
      --control-height and a hand-set Height are REQUESTS; what is POSSIBLE is decided by the
      font and the padding, and only the control knows both — on Linux/Qt6 a 9pt CJK caption
      resolves through a fallback face with taller metrics, and DrawText clips with tlCenter,
      so a bar shorter than the ink loses the BOTTOM of every segment.

      Constraints, deliberately, and NOT a proposed PreferredHeight: proposing one makes the
      bar negotiate with its parent, and a child on a TTyToolBar bounced against the bar's
      ButtonHeight until LCL aborted with "ChangeBounds loop detected". Constraints clamp
      inside SetBounds instead, with no negotiation.

      覆盖基类钩子:基类的 UpdateSizeConstraints 带守卫,LCL 跨屏 DPI 流程正在缩放同一份
      Constraints 时会挡住这里的重算(见 tyControls.Base.pas)。没有它,一次 100%->250%
      把系数应用了两遍,分段条来回一趟从 200x28 变成 336x39。 }
    procedure DoUpdateSizeConstraints; override;
    { The buttons' rectangles in CONTENT space (before the scroll offset), device px, for a
      control AWidth x AHeight at APPI. See TyButtonGroupLayout. }
    function BuildLayout(APPI, AWidth, AHeight: Integer): TTyRectArray;
    { The width the rows are laid out in: the control's, less the scroll bar while it shows. }
    function LayoutWidth: Integer;
    { True while the buttons are the joined segments of one bar (a row, or a gboFullSize
      column with no ButtonHeight); False for buttons of a set size, which stand apart. }
    function IsSegmented: Boolean;
    { True when the buttons run down one column (gboFullSize): Up/Down step one button and a
      drop mark lies across. }
    function IsColumn: Boolean;
    function ButtonsPerRow(const ALayout: TTyRectArray): Integer;
    function MaxScrollOffset: Integer;
    procedure UpdateScrollBar;
    procedure ScrollIntoView(AIndex: Integer);
    { The draw state of button AIndex as it is now. }
    function ButtonDrawState(AIndex: Integer): TTyButtonDrawState;
    { Paints button AIndex into ACell (painter space) in AState. ABody: the fill and border;
      AContent: the icon and caption. AFirst / ALast: its place in the bar, for the rounded
      outer corners of the segmented look. }
    procedure PaintButton(P: TTyPainter; AIndex: Integer; const ACell: TRect;
      AState: TTyButtonDrawState; ABody, AContent: Boolean);
    { Where a button dropped at X, Y (client px) would go: 0..Count, -1 = nowhere. }
    function TargetIndexAt(X, Y: Integer): Integer;
    procedure CancelDrag;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { A theme switch reaches every control as a bare Invalidate, and the new theme's font and
      padding change the width the captions need — so an AutoSize bar must re-fit here too. }
    procedure Invalidate; override;
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    { #142: the underlined letter of a segment picks it, as a click does. }
    function DialogChar(var Message: TLMKey): Boolean; override;
    { #143: Left/Up and Right/Down step, Home and End go to the ends. One choice: they pick
      the segment. MultiSelect and command buttons: they move the keyboard's button, drawn
      hovered; Space toggles / clicks it (Enter too, for command buttons). Buttons in rows of
      more than one: Up and Down go to the row above and below. Escape cancels a drag. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { True iff segment AIndex is selected (single-select: AIndex = ItemIndex;
      multi-select: its bit). Out-of-range -> False. }
    function IsSelected(AIndex: Integer): Boolean;
    { Set segment AIndex's selected flag. Multi-select: sets/clears its bit (fires
      OnSelectionChange on a real change). Single-select: AValue=True selects it
      (=ItemIndex := AIndex); AValue=False clears it only when it was the selected one. }
    procedure SetSelected(AIndex: Integer; AValue: Boolean);
    function Count: Integer;
    { Which button is at X, Y (client px); -1 = none. }
    function IndexOfButtonAt(X, Y: Integer): Integer;
    { Button AIndex's rectangle in client px as it is drawn now (scrolled); empty when out of
      range. }
    function GetButtonRect(AIndex: Integer): TRect;
    { Moves a button, as a drag does, without OnReorderButton. The selection goes with it. }
    procedure MoveButton(AFromIndex, AToIndex: Integer);
    { Paints the default look of button AIndex into ARect of ACanvas, in AState -- for an
      OnDrawButton handler that wants the default and something more. }
    procedure DrawDefaultButton(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect;
      AState: TTyButtonDrawState);
    { Device px the rows are scrolled by (0 when they fit). }
    property ScrollOffset: Integer read FScrollOffset;
    { The button being dragged, -1 = none. }
    property DragIndex: Integer read FDragIndex;
    { Declared True to match the constructor, so that a host wanting this bar out of the
      tab cycle writes TabStop=False and it actually STREAMS (against the inherited
      `default False` that value looks like the default and is dropped). }
    property TabStop default True;
    { The captions, one line per button. Written to the form file while the buttons carry
      nothing else; Buttons takes over once one of them does. }
    property Items: TStrings read GetItems write SetItems stored IsItemsStored;
    property Buttons: TTyButtonGroupButtons read FButtons write SetButtons stored IsButtonsStored;
    property Images: TCustomImageList read FImages write SetImages;
    property ButtonOptions: TTyButtonGroupOptions read FButtonOptions write SetButtonOptions
      default [gboGroupStyle, gboShowCaptions];
    { Logical px; 0 (default) = the buttons share the row evenly, the segmented bar. Set, the
      buttons are that wide and wrap into rows (ignored with gboFullSize). }
    property ButtonWidth: Integer read FButtonWidth write SetButtonWidth default 0;
    { Logical px; 0 (default) = the buttons share the height. Set, each row is that tall and
      the rows scroll when they overflow. }
    property ButtonHeight: Integer read FButtonHeight write SetButtonHeight default 0;
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    property ItemIndex: Integer read GetItemIndex write SetItemIndex default -1;
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    { A button was clicked: by the mouse (down and up on it), Space (Enter too for command
      buttons) or its accelerator. A button with an Action runs the action instead. }
    property OnButtonClicked: TTyButtonGroupButtonEvent read FOnButtonClicked write FOnButtonClicked;
    { The button under the mouse changed (-1 = none). }
    property OnHotButton: TTyButtonGroupButtonEvent read FOnHotButton write FOnHotButton;
    { After the user dragged a button from OldIndex to NewIndex (gboAllowReorder). }
    property OnReorderButton: TTyButtonGroupReorderEvent read FOnReorderButton write FOnReorderButton;
    { Replaces the painting of every button. }
    property OnDrawButton: TTyButtonGroupDrawButtonEvent read FOnDrawButton write SetOnDrawButton;
    { Called after a button's fill and border are painted, before its icon and caption. }
    property OnBeforeDrawButton: TTyButtonGroupDrawButtonEvent read FOnBeforeDrawButton
      write SetOnBeforeDrawButton;
    { Called after a button is painted. }
    property OnAfterDrawButton: TTyButtonGroupDrawButtonEvent read FOnAfterDrawButton
      write SetOnAfterDrawButton;
  end;

  { TTyButtonGroup publishes TTyCustomButtonGroup's properties; everything lives in TTyCustomButtonGroup. }
  TTyButtonGroup = class(TTyCustomButtonGroup)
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
    { Off by default (a designed bar keeps the width the .lfm gave it). Switch it on and the bar
      WIDENS so every cell fits its caption plus the theme's padding — a longer translation, a
      denser scale, a heavier font or a roomier skin lengthens the bar instead of ellipsising
      each segment. Height is left alone (see CalculatePreferredSize): it belongs to whoever
      lays out the row. }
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
    property Items;
    property Buttons;
    property Images;
    property ButtonOptions;
    property ButtonWidth;
    property ButtonHeight;
    property MultiSelect;
    property ItemIndex;
    property OnSelectionChange;
    property OnButtonClicked;
    property OnHotButton;
    property OnReorderButton;
    property OnDrawButton;
    property OnBeforeDrawButton;
    property OnAfterDrawButton;
    property Align;
    property Anchors;
  end;

{ Which segment index AX (device px, 0-based from the group's left edge) falls in,
  given the group's device width AWidthPx and segment count ACount. Segments divide
  the width evenly; the last cell absorbs rounding so the tiling exactly covers
  [0, AWidthPx). Returns -1 when empty (ACount <= 0), zero-width, or AX is outside
  [0, AWidthPx). PURE — no control state; unit-tested. }
function TySegmentAt(AX, AWidthPx, ACount: Integer): Integer;

{ The device-px rect of segment AIndex within a group of AWidthPx x AHeightPx and
  ACount segments. Segments tile left-to-right with equal widths; the last cell
  extends to AWidthPx (absorbing the integer-division remainder) so there are no
  gaps/overlaps and the rects cover [0, AWidthPx) x [0, AHeightPx). An out-of-range
  AIndex (or ACount <= 0) yields an empty rect. PURE — unit-tested. }
function TySegmentRect(AIndex, AWidthPx, AHeightPx, ACount: Integer): TRect;

{ The cells of ACount buttons in a AWidthPx x AHeightPx control, in CONTENT space (y from 0,
  before any scroll), device px. AButtonW / AButtonH are device px, 0 = share evenly.
    * not AFullSize, AButtonW = 0: one row, cells share the width (TySegmentRect); AButtonH
      tall, or the full height when 0.
    * not AFullSize, AButtonW > 0: AWidthPx div AButtonW per row (at least one), wrapping;
      rows AButtonH tall, or sharing the height when 0 (the last row absorbs the remainder).
    * AFullSize: one per row, full width; AButtonH tall, or sharing the height when 0.
  PURE — unit-tested. }
function TyButtonGroupLayout(ACount, AWidthPx, AHeightPx, AButtonW, AButtonH: Integer;
  AFullSize: Boolean): TTyRectArray;

{ The index of the first cell of ALayout that holds APt; -1 = none. PURE. }
function TyButtonGroupHitTest(const ALayout: TTyRectArray; const APt: TPoint): Integer;

implementation

uses
  Forms;

function TySegmentAt(AX, AWidthPx, ACount: Integer): Integer;
var
  seg, segW: Integer;
begin
  Result := -1;
  if (ACount <= 0) or (AWidthPx <= 0) then Exit;
  if (AX < 0) or (AX >= AWidthPx) then Exit;
  segW := AWidthPx div ACount;
  if segW <= 0 then
  begin
    // Degenerate: fewer device px than segments. Distribute proportionally so a
    // click still maps to a real segment (and the last cell still absorbs the tail).
    seg := (AX * ACount) div AWidthPx;
  end
  else
  begin
    seg := AX div segW;
    // The last cell absorbs the rounding remainder, so any X past the start of the
    // last equal slice belongs to the last segment (never a phantom ACount-th cell).
    if seg > ACount - 1 then seg := ACount - 1;
  end;
  Result := seg;
end;

function TySegmentRect(AIndex, AWidthPx, AHeightPx, ACount: Integer): TRect;
var
  segW, l, r: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (ACount <= 0) or (AIndex < 0) or (AIndex >= ACount) then Exit;
  if (AWidthPx <= 0) or (AHeightPx <= 0) then Exit;
  segW := AWidthPx div ACount;
  l := AIndex * segW;
  if AIndex = ACount - 1 then
    r := AWidthPx           // last cell absorbs the remainder -> tile covers [0, W)
  else
    r := (AIndex + 1) * segW;
  Result := Rect(l, 0, r, AHeightPx);
end;

function TyButtonGroupLayout(ACount, AWidthPx, AHeightPx, AButtonW, AButtonH: Integer;
  AFullSize: Boolean): TTyRectArray;
var
  i, perRow, rows, row, col, rowH, top, bottom: Integer;
  r: TRect;
begin
  Result := nil;
  if (ACount <= 0) or (AWidthPx <= 0) or (AHeightPx <= 0) then Exit;
  SetLength(Result, ACount);
  if not AFullSize and (AButtonW <= 0) then
  begin
    if AButtonH > 0 then rowH := AButtonH else rowH := AHeightPx;
    for i := 0 to ACount - 1 do
      Result[i] := TySegmentRect(i, AWidthPx, rowH, ACount);
    Exit;
  end;
  if AFullSize then
    perRow := 1
  else
  begin
    perRow := AWidthPx div AButtonW;
    if perRow < 1 then perRow := 1;
  end;
  rows := (ACount + perRow - 1) div perRow;
  for i := 0 to ACount - 1 do
  begin
    row := i div perRow;
    col := i mod perRow;
    if AButtonH > 0 then
    begin
      top := row * AButtonH;
      bottom := top + AButtonH;
    end
    else
    begin
      // The rows share the height like the segments share the width: the last one takes
      // the remainder, so the rows cover [0, AHeightPx) exactly.
      r := TySegmentRect(row, AHeightPx, 1, rows);
      top := r.Left;
      bottom := r.Right;
    end;
    if AFullSize then
      Result[i] := Rect(0, top, AWidthPx, bottom)
    else
      Result[i] := Rect(col * AButtonW, top, (col + 1) * AButtonW, bottom);
  end;
end;

function TyButtonGroupHitTest(const ALayout: TTyRectArray; const APt: TPoint): Integer;
var
  i: Integer;
begin
  for i := 0 to High(ALayout) do
    if PtInRect(ALayout[i], APt) then Exit(i);
  Result := -1;
end;

{ ---- TTyButtonGroupActionLink ---- }

procedure TTyButtonGroupActionLink.AssignClient(AClient: TObject);
begin
  FClient := AClient as TTyButtonGroupButton;
end;

function TTyButtonGroupActionLink.IsCaptionLinked: Boolean;
begin
  Result := inherited IsCaptionLinked and (Action is TCustomAction)
    and (FClient.Caption = TCustomAction(Action).Caption);
end;

function TTyButtonGroupActionLink.IsEnabledLinked: Boolean;
begin
  Result := inherited IsEnabledLinked and (Action is TCustomAction)
    and (FClient.Enabled = TCustomAction(Action).Enabled);
end;

function TTyButtonGroupActionLink.IsHintLinked: Boolean;
begin
  Result := inherited IsHintLinked and (Action is TCustomAction)
    and (FClient.Hint = TCustomAction(Action).Hint);
end;

function TTyButtonGroupActionLink.IsImageIndexLinked: Boolean;
begin
  Result := inherited IsImageIndexLinked and (Action is TCustomAction)
    and (FClient.ImageIndex = TCustomAction(Action).ImageIndex);
end;

procedure TTyButtonGroupActionLink.SetCaption(const Value: string);
begin
  if IsCaptionLinked then FClient.Caption := Value;
end;

procedure TTyButtonGroupActionLink.SetEnabled(Value: Boolean);
begin
  if IsEnabledLinked then FClient.Enabled := Value;
end;

procedure TTyButtonGroupActionLink.SetHint(const Value: string);
begin
  if IsHintLinked then FClient.Hint := Value;
end;

procedure TTyButtonGroupActionLink.SetImageIndex(Value: Integer);
begin
  if IsImageIndexLinked then FClient.ImageIndex := Value;
end;

{ ---- TTyButtonGroupButton ---- }

constructor TTyButtonGroupButton.Create(ACollection: TCollection);
begin
  { Fields BEFORE inherited: joining the collection fires Changed->Update, which walks the
    buttons -- everything a walker reads must already hold its default. }
  FImageIndex := -1;
  FEnabled := True;
  inherited Create(ACollection);
end;

destructor TTyButtonGroupButton.Destroy;
begin
  FreeAndNil(FActionLink);
  inherited Destroy;
end;

procedure TTyButtonGroupButton.Assign(ASource: TPersistent);
var
  src: TTyButtonGroupButton;
begin
  if ASource is TTyButtonGroupButton then
  begin
    src := TTyButtonGroupButton(ASource);
    FCaption := src.FCaption;
    FImageIndex := src.FImageIndex;
    FImageName := src.FImageName;
    FImageIndexPending := src.FImageIndexPending;
    FHint := src.FHint;
    FEnabled := src.FEnabled;
    FTag := src.FTag;
    FData := src.FData;
    Action := src.Action;
    Changed(False);
  end
  else
    inherited Assign(ASource);
end;

function TTyButtonGroupButton.GetDisplayName: string;
begin
  if FCaption <> '' then Result := FCaption else Result := inherited GetDisplayName;
end;

function TTyButtonGroupButton.ButtonGroup: TTyCustomButtonGroup;
begin
  if Collection is TTyButtonGroupButtons then
    Result := TTyButtonGroupButtons(Collection).Group
  else
    Result := nil;
end;

function TTyButtonGroupButton.OwnerImages: TCustomImageList;
var
  g: TTyCustomButtonGroup;
begin
  g := ButtonGroup;
  if g <> nil then Result := g.Images else Result := nil;
end;

function TTyButtonGroupButton.GetAction: TBasicAction;
begin
  if FActionLink <> nil then Result := FActionLink.Action else Result := nil;
end;

procedure TTyButtonGroupButton.SetAction(AValue: TBasicAction);
var
  g: TTyCustomButtonGroup;
begin
  if AValue = GetAction then Exit;
  if AValue = nil then
  begin
    FreeAndNil(FActionLink);
    Exit;
  end;
  if FActionLink = nil then
    FActionLink := TTyButtonGroupActionLink.Create(Self);
  FActionLink.Action := AValue;
  FActionLink.OnChange := @DoActionChange;
  ActionChange(AValue, csLoading in AValue.ComponentState);
  g := ButtonGroup;
  if g <> nil then AValue.FreeNotification(g);
end;

procedure TTyButtonGroupButton.DoActionChange(Sender: TObject);
begin
  if Sender = GetAction then ActionChange(Sender, False);
end;

procedure TTyButtonGroupButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
var
  a: TCustomAction;
begin
  if not (Sender is TCustomAction) then Exit;
  a := TCustomAction(Sender);
  if not CheckDefaults or (FCaption = '') then Caption := a.Caption;
  if not CheckDefaults or FEnabled then Enabled := a.Enabled;
  if not CheckDefaults or (FHint = '') then Hint := a.Hint;
  if not CheckDefaults or (ImageIndex = -1) then ImageIndex := a.ImageIndex;
end;

function TTyButtonGroupButton.IsCaptionStored: Boolean;
begin
  Result := (FActionLink = nil) or not FActionLink.IsCaptionLinked;
end;

function TTyButtonGroupButton.IsEnabledStored: Boolean;
begin
  Result := (FActionLink = nil) or not FActionLink.IsEnabledLinked;
end;

function TTyButtonGroupButton.IsHintStored: Boolean;
begin
  Result := (FActionLink = nil) or not FActionLink.IsHintLinked;
end;

function TTyButtonGroupButton.ImageIndexIsStored: Boolean;
begin
  // The NAME is the durable state; the index streams only as the fallback a name cannot hold
  // (see TTyImage.ImageIndexIsStored), and not while the Action supplies it.
  Result := (FImageName = '') and (FImageIndex >= 0)
    and ((FActionLink = nil) or not FActionLink.IsImageIndexLinked);
end;

function TTyButtonGroupButton.HasMoreThanCaption: Boolean;
begin
  Result := (FImageName <> '') or (FImageIndex >= 0) or (FHint <> '') or not FEnabled
    or (FTag <> 0) or (GetAction <> nil);
end;

procedure TTyButtonGroupButton.SetCaption(const AValue: TCaption);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Changed(False);
end;

procedure TTyButtonGroupButton.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then Exit;
  FEnabled := AValue;
  Changed(False);
end;

procedure TTyButtonGroupButton.SetHint(const AValue: TCaption);
begin
  if FHint = AValue then Exit;
  FHint := AValue;
  Changed(False);   // only to keep the Buttons-or-Items storage decision current
end;

function TTyButtonGroupButton.GetImageIndex: Integer;
var
  n: Integer;
begin
  // DERIVED from the name whenever it resolves against the group's list; otherwise the last
  // index written -- so "set the name, read the index" and its inverse agree.
  if FImageName <> '' then
  begin
    n := TyImageIndexOfName(OwnerImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyButtonGroupButton.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;   // one "no icon" value, not a range of them
  FImageIndex := AValue;
  // Mark FIRST: the request stands whether or not the group has a list yet.
  FImageIndexPending := True;
  ResolveImageIndex;
  Changed(False);
end;

procedure TTyButtonGroupButton.SetImageName(const AValue: string);
begin
  if FImageName = AValue then Exit;
  FImageName := AValue;
  Changed(False);
end;

procedure TTyButtonGroupButton.ResolveImageIndex;
var
  list: TCustomImageList;
begin
  if not FImageIndexPending then Exit;   // nothing outstanding: never touch a set ImageName
  list := OwnerImages;
  if list = nil then Exit;               // no list yet; SetImages retries
  FImageIndexPending := False;
  if FImageIndex < 0 then
    FImageName := ''                     // an explicit -1 clears the icon
  else
    FImageName := TyImageNameOfIndex(list, FImageIndex);  // '' on a list without names
end;

{ ---- TTyButtonGroupButtons ---- }

constructor TTyButtonGroupButtons.Create(AGroup: TTyCustomButtonGroup);
begin
  inherited Create(AGroup, TTyButtonGroupButton);
  FGroup := AGroup;
end;

function TTyButtonGroupButtons.GetItem(AIndex: Integer): TTyButtonGroupButton;
begin
  Result := TTyButtonGroupButton(inherited Items[AIndex]);
end;

procedure TTyButtonGroupButtons.SetItem(AIndex: Integer; AValue: TTyButtonGroupButton);
begin
  TTyButtonGroupButton(inherited Items[AIndex]).Assign(AValue);
end;

function TTyButtonGroupButtons.Add: TTyButtonGroupButton;
begin
  Result := TTyButtonGroupButton(inherited Add);
end;

function TTyButtonGroupButtons.AddButton(const ACaption: string;
  AImageIndex: Integer): TTyButtonGroupButton;
begin
  BeginUpdate;
  try
    Result := Add;
    Result.FCaption := ACaption;
    if AImageIndex >= 0 then Result.ImageIndex := AImageIndex;
  finally
    EndUpdate;
  end;
end;

function TTyButtonGroupButtons.Insert(AIndex: Integer): TTyButtonGroupButton;
begin
  Result := TTyButtonGroupButton(inherited Insert(AIndex));
end;

procedure TTyButtonGroupButtons.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  if FGroup <> nil then FGroup.ButtonsChanged;
end;

{ ---- TTyButtonGroupCaptions ---- }

constructor TTyButtonGroupCaptions.Create(AButtons: TTyButtonGroupButtons);
begin
  inherited Create;
  FButtons := AButtons;
end;

function TTyButtonGroupCaptions.Get(Index: Integer): string;
begin
  Result := FButtons[Index].Caption;
end;

function TTyButtonGroupCaptions.GetCount: Integer;
begin
  Result := FButtons.Count;
end;

function TTyButtonGroupCaptions.GetObject(Index: Integer): TObject;
begin
  Result := TObject(FButtons[Index].Data);
end;

procedure TTyButtonGroupCaptions.Put(Index: Integer; const S: string);
begin
  FButtons[Index].Caption := S;
end;

procedure TTyButtonGroupCaptions.PutObject(Index: Integer; AObject: TObject);
begin
  FButtons[Index].Data := Pointer(AObject);
end;

procedure TTyButtonGroupCaptions.SetUpdateState(Updating: Boolean);
begin
  if Updating then FButtons.BeginUpdate else FButtons.EndUpdate;
end;

procedure TTyButtonGroupCaptions.Clear;
begin
  FButtons.Clear;
end;

procedure TTyButtonGroupCaptions.Delete(Index: Integer);
begin
  FButtons.Delete(Index);
end;

procedure TTyButtonGroupCaptions.Insert(Index: Integer; const S: string);
var
  b: TTyButtonGroupButton;
begin
  FButtons.BeginUpdate;
  try
    b := FButtons.Insert(Index);
    b.FCaption := S;
  finally
    FButtons.EndUpdate;
  end;
end;

procedure TTyButtonGroupCaptions.Move(CurIndex, NewIndex: Integer);
begin
  if CurIndex = NewIndex then Exit;
  FButtons[CurIndex].Index := NewIndex;
end;

procedure TTyButtonGroupCaptions.Exchange(Index1, Index2: Integer);
var
  b1, b2: TTyButtonGroupButton;
begin
  if Index1 = Index2 then Exit;
  b1 := FButtons[Index1];
  b2 := FButtons[Index2];
  FButtons.BeginUpdate;
  try
    b1.Index := Index2;
    b2.Index := Index1;
  finally
    FButtons.EndUpdate;
  end;
end;

{ ---- TTyCustomButtonGroup ---- }

constructor TTyCustomButtonGroup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyAccelRegister(Self);
  // A selection control, not a decoration: a click picks a segment, so the click must also
  // move focus here (TTyCustomControl.MouseDown gates that on TabStop) and Tab must be able
  // to reach the bar. Same call TTySegmented — the other segmented bar — already makes.
  TabStop := True;
  FButtonOptions := [gboGroupStyle, gboShowCaptions];
  FItemIndex := -1;
  FHoverSeg := -1;
  FKeySeg := -1;
  FDownIndex := -1;
  FDragIndex := -1;
  FDropIndex := -1;
  FImageChangeLink := TChangeLink.Create;
  FImageChangeLink.OnChange := @ImageListChange;
  FButtons := TTyButtonGroupButtons.Create(Self);
  FItems := TTyButtonGroupCaptions.Create(FButtons);
  FMultiSelect := False;
  Width := 240;
  Height := TyDensityHeight(ActiveController, 30);
end;

destructor TTyCustomButtonGroup.Destroy;
begin
  TyAccelUnregister(Self);
  if FImages <> nil then
  begin
    FImages.UnRegisterChanges(FImageChangeLink);
    FImages := nil;
  end;
  FreeAndNil(FItems);
  FreeAndNil(FButtons);
  FreeAndNil(FImageChangeLink);
  inherited Destroy;
end;

function TTyCustomButtonGroup.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyButton': a segmented bar with asymmetric per-cell corners is not one button.
    Added to 'TyButton's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyButtonGroup';
end;

function TTyCustomButtonGroup.Count: Integer;
begin
  if FButtons = nil then Exit(0);
  Result := FButtons.Count;
end;

function TTyCustomButtonGroup.GetItems: TStrings;
begin
  Result := FItems;
end;

procedure TTyCustomButtonGroup.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);   // one batch of the buttons: ButtonsChanged runs once
end;

procedure TTyCustomButtonGroup.SetButtons(AValue: TTyButtonGroupButtons);
begin
  FButtons.Assign(AValue);
end;

function TTyCustomButtonGroup.IsButtonsStored: Boolean;
var
  i: Integer;
begin
  for i := 0 to FButtons.Count - 1 do
    if FButtons[i].HasMoreThanCaption then Exit(True);
  Result := False;
end;

function TTyCustomButtonGroup.IsItemsStored: Boolean;
begin
  { A bar of captions only is written as it always was (Items.Strings), so a form saved again
    does not change; the first image, hint, tag or action switches it to Buttons. }
  Result := not IsButtonsStored;
end;

function TTyCustomButtonGroup.GroupStyle: Boolean;
begin
  Result := gboGroupStyle in FButtonOptions;
end;

function TTyCustomButtonGroup.ButtonUsable(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < Count) and FButtons[AIndex].Enabled;
end;

procedure TTyCustomButtonGroup.EnsureSelectedLen;
begin
  if Length(FSelected) <> Count then
    SetLength(FSelected, Count);   // new slots default False
end;

procedure TTyCustomButtonGroup.DoSelectionChange;
begin
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
end;

procedure TTyCustomButtonGroup.ButtonsChanged;
var
  i, j, n, before, after, newIndex: Integer;
  carry: array of Integer;
  used: array of Boolean;
  sel: array of Boolean;
begin
  if (FButtons = nil) or (csDestroying in ComponentState) then Exit;
  n := FButtons.Count;
  { #171: the selection stays on its buttons across an edit. A button that is still there
    keeps its own (its collection ID: a move, a rename, an insert before it); one that came
    in new is matched by caption to one that went (Items.Text replaced every button), then by
    place (a renamed line). A selected button that is gone is a change of the selection, and
    is told. }
  SetLength(carry, n);
  SetLength(used, Length(FItemIDs));
  for j := 0 to High(used) do used[j] := False;
  for i := 0 to n - 1 do
  begin
    carry[i] := -1;
    for j := 0 to High(FItemIDs) do
      if not used[j] and (FItemIDs[j] = FButtons[i].ID) then
      begin
        carry[i] := j;
        used[j] := True;
        Break;
      end;
  end;
  for i := 0 to n - 1 do
    if carry[i] < 0 then
      for j := 0 to High(FItemCaps) do
        if not used[j] and (FItemCaps[j] = FButtons[i].Caption) then
        begin
          carry[i] := j;
          used[j] := True;
          Break;
        end;
  for i := 0 to n - 1 do
    if (carry[i] < 0) and (i <= High(FItemCaps)) and not used[i] then
    begin
      carry[i] := i;
      used[i] := True;
    end;
  SetLength(FItemCaps, n);
  SetLength(FItemIDs, n);
  for i := 0 to n - 1 do
  begin
    FItemCaps[i] := FButtons[i].Caption;
    FItemIDs[i] := FButtons[i].ID;
  end;
  before := 0;
  for i := 0 to High(FSelected) do
    if FSelected[i] then Inc(before);
  SetLength(sel, n);
  after := 0;
  for i := 0 to High(sel) do
  begin
    sel[i] := (carry[i] >= 0) and (carry[i] <= High(FSelected)) and FSelected[carry[i]];
    if sel[i] then Inc(after);
  end;
  FSelected := sel;
  if FItemIndex >= 0 then
  begin
    Inc(before);
    newIndex := -1;
    for i := 0 to High(carry) do
      if carry[i] = FItemIndex then newIndex := i;
    FItemIndex := newIndex;
    if FItemIndex >= 0 then Inc(after);
  end;
  { The keyboard's button follows its button too, so a drag does not leave it behind. }
  if FKeySeg >= 0 then
  begin
    newIndex := -1;
    for i := 0 to High(carry) do
      if carry[i] = FKeySeg then newIndex := i;
    FKeySeg := newIndex;
  end;
  if FHoverSeg >= n then FHoverSeg := -1;
  if FDownIndex >= n then FDownIndex := -1;
  if FDragIndex >= n then CancelDrag;
  // 条目变了(数量、文字)→ 要的宽度也变了,AutoSize 的分段条必须重新贴合。
  // 这是本控件的"标题改变"钩子(标题住在按钮上,不在 TControl.Caption 上),所以
  // 下限也得先跟着走一遍(对应 TTyButton.TextChanged 里的那一步)——顺序要紧:
  // AdjustSize 得在新的 Constraints 下跑,不然它按旧下限落一次、下一次 Invalidate 再纠。
  UpdateSizeConstraints;
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  UpdateScrollBar;
  Invalidate;
  if (after < before) and not (csLoading in ComponentState) then DoSelectionChange;
end;

procedure TTyCustomButtonGroup.Invalidate;
begin
  inherited Invalidate;
  { 换肤时每个控件收到的只是一个裸 Invalidate(TTyStyleController 向注册控件广播),而新主题
    带来的是另一套字体和 padding —— 每格要的宽度也就跟着变了。不在这里重新贴合,分段条就会
    留着旧主题的宽度,每个分段的文字都被省略号截断;TTyButton / TTyBadge 出于同样的理由也在
    自己的 Invalidate 里重量。FRefitting 挡住重入:AdjustSize -> SetBounds -> Invalidate
    会递归。
    下限(UpdateSizeConstraints)**不**看 AutoSize:主题拥有字体和 padding,换肤同样会把
    "文字装得下的最小尺寸"整个抬高或压低,而这跟这条分段条愿不愿意自动贴合无关。下限必须
    始终是推导出来的——把字号和 padding 调小,它就该跟着降下去,不然"嫌大就改 CSS"这句话
    就是空话。 }
  if not FRefitting and not (csDestroying in ComponentState) then
  begin
    FRefitting := True;
    try
      UpdateSizeConstraints;
      if AutoSize then
      begin
        InvalidatePreferredSize;
        AdjustSize;
      end;
    finally
      FRefitting := False;
    end;
  end;
end;

procedure TTyCustomButtonGroup.SetMultiSelect(AValue: Boolean);
var
  i: Integer;
begin
  if FMultiSelect = AValue then Exit;
  FMultiSelect := AValue;
  EnsureSelectedLen;
  // Clean slate on any mode switch so stale multi bits never resurface.
  for i := 0 to High(FSelected) do FSelected[i] := False;
  FItemIndex := -1;
  Invalidate;
end;

procedure TTyCustomButtonGroup.Loaded;
begin
  inherited Loaded;
  UpdateScrollBar;
  if not FItemIndexWaits then Exit;
  FItemIndexWaits := False;
  { Silently: reading a form is not a selection change. Out of range still (a damaged form
    file) means nothing selected, as SetItemIndex has always treated it. }
  if (FStreamedItemIndex >= 0) and (FStreamedItemIndex < Count) and GroupStyle then
    FItemIndex := FStreamedItemIndex
  else
    FItemIndex := -1;
  Invalidate;
end;

procedure TTyCustomButtonGroup.SetItemIndex(AValue: Integer);
var
  NewIndex, i: Integer;
  anyChange: Boolean;
begin
  { A form file can hold ItemIndex ahead of Items -- a third party's TTyCustomButtonGroup
    publishes in whatever order it likes (TTyButtonGroup publishes Items first). Read then, it
    points past an empty list, and the Items that follow would reset the selection anyway
    (ButtonsChanged). So it waits for Loaded, as on a radio group. }
  if csLoading in ComponentState then
  begin
    if AValue >= Count then
    begin
      FStreamedItemIndex := AValue;
      FItemIndexWaits := True;
      Exit;
    end;
    FItemIndexWaits := False;   // a value that could be applied replaces a waiting one
  end;
  { Command buttons keep nothing selected (VCL's TButtonGroup without gboGroupStyle). }
  if not GroupStyle then Exit;
  if (AValue >= 0) and (AValue < Count) then
    NewIndex := AValue
  else
    NewIndex := -1;
  { #171: in MultiSelect, ItemIndex selects that one segment and no other (-1: none) -- it
    fired OnSelectionChange and selected nothing. }
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    anyChange := False;
    for i := 0 to High(FSelected) do
      if FSelected[i] <> (i = NewIndex) then
      begin
        FSelected[i] := i = NewIndex;
        anyChange := True;
      end;
    if NewIndex >= 0 then FKeySeg := NewIndex;
    if not anyChange then Exit;
    Invalidate;
    DoSelectionChange;
    Exit;
  end;
  if NewIndex >= 0 then FKeySeg := NewIndex;
  if NewIndex = FItemIndex then Exit;
  FItemIndex := NewIndex;
  ScrollIntoView(NewIndex);
  Invalidate;
  DoSelectionChange;
end;

{ #171: in MultiSelect, the first selected segment, so ItemIndex reads back what it was set to. }
function TTyCustomButtonGroup.GetItemIndex: Integer;
var
  i: Integer;
begin
  if not FMultiSelect then Exit(FItemIndex);
  EnsureSelectedLen;
  for i := 0 to High(FSelected) do
    if FSelected[i] then Exit(i);
  Result := -1;
end;

function TTyCustomButtonGroup.IsSelected(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex >= Count) or not GroupStyle then Exit(False);
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    Result := FSelected[AIndex];
  end
  else
    Result := (AIndex = FItemIndex);
end;

procedure TTyCustomButtonGroup.SetSelected(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= Count) or not GroupStyle then Exit;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    if FSelected[AIndex] = AValue then Exit;
    FSelected[AIndex] := AValue;
    Invalidate;
    DoSelectionChange;
  end
  else if AValue then
    SetItemIndex(AIndex)                      // single mode: True selects it
  else if AIndex = FItemIndex then
    SetItemIndex(-1);                         // clearing the selected one deselects
end;

procedure TTyCustomButtonGroup.SetImages(AValue: TCustomImageList);
var
  i: Integer;
begin
  if FImages = AValue then Exit;
  if FImages <> nil then
  begin
    FImages.UnRegisterChanges(FImageChangeLink);
    FImages.RemoveFreeNotification(Self);
  end;
  FImages := AValue;
  if FImages <> nil then
  begin
    FImages.RegisterChanges(FImageChangeLink);
    FImages.FreeNotification(Self);
    { A list arriving is when each button's pending image index can become a durable name. }
    for i := 0 to Count - 1 do FButtons[i].ResolveImageIndex;
  end;
  ButtonsChanged;   // the icon slots come or go: the size floor and the paint change
end;

procedure TTyCustomButtonGroup.ImageListChange(Sender: TObject);
begin
  if csDestroying in ComponentState then Exit;
  UpdateSizeConstraints;
  Invalidate;
end;

procedure TTyCustomButtonGroup.Notification(AComponent: TComponent; Operation: TOperation);
var
  i: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if AComponent = FImages then
  begin
    // Unregister before forgetting it: the list is still alive here and keeps its links.
    FImages.UnRegisterChanges(FImageChangeLink);
    FImages := nil;
    if not (csDestroying in ComponentState) then Invalidate;
  end
  else if (AComponent is TBasicAction) and (FButtons <> nil) then
    for i := 0 to FButtons.Count - 1 do
      if FButtons[i].Action = AComponent then FButtons[i].Action := nil;
end;

procedure TTyCustomButtonGroup.SetButtonOptions(AValue: TTyButtonGroupOptions);
var
  old: TTyButtonGroupOptions;
  i: Integer;
begin
  if FButtonOptions = AValue then Exit;
  old := FButtonOptions;
  FButtonOptions := AValue;
  if (gboGroupStyle in old) and not (gboGroupStyle in AValue) then
  begin
    { Command buttons hold no selection: drop it (VCL does the same). }
    FItemIndex := -1;
    for i := 0 to High(FSelected) do FSelected[i] := False;
  end;
  if not (gboAllowReorder in AValue) then CancelDrag;
  FScrollOffset := 0;
  ButtonsChanged;
end;

procedure TTyCustomButtonGroup.SetButtonWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FButtonWidth = AValue then Exit;
  FButtonWidth := AValue;
  FScrollOffset := 0;
  ButtonsChanged;
end;

procedure TTyCustomButtonGroup.SetButtonHeight(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FButtonHeight = AValue then Exit;
  FButtonHeight := AValue;
  FScrollOffset := 0;
  ButtonsChanged;
end;

procedure TTyCustomButtonGroup.SetOnDrawButton(AValue: TTyButtonGroupDrawButtonEvent);
begin
  FOnDrawButton := AValue;
  Invalidate;
end;

procedure TTyCustomButtonGroup.SetOnBeforeDrawButton(AValue: TTyButtonGroupDrawButtonEvent);
begin
  FOnBeforeDrawButton := AValue;
  Invalidate;
end;

procedure TTyCustomButtonGroup.SetOnAfterDrawButton(AValue: TTyButtonGroupDrawButtonEvent);
begin
  FOnAfterDrawButton := AValue;
  Invalidate;
end;

{ ---- geometry ---- }

function TTyCustomButtonGroup.IsSegmented: Boolean;
begin
  if gboFullSize in FButtonOptions then
    Result := FButtonHeight = 0
  else
    Result := FButtonWidth = 0;
end;

function TTyCustomButtonGroup.IsColumn: Boolean;
begin
  Result := gboFullSize in FButtonOptions;
end;

function TTyCustomButtonGroup.BuildLayout(APPI, AWidth, AHeight: Integer): TTyRectArray;
var
  bw, bh: Integer;
begin
  bw := 0;
  bh := 0;
  if FButtonWidth > 0 then bw := MulDiv(FButtonWidth, APPI, 96);
  if FButtonHeight > 0 then bh := MulDiv(FButtonHeight, APPI, 96);
  if (FButtonWidth > 0) and (bw < 1) then bw := 1;
  if (FButtonHeight > 0) and (bh < 1) then bh := 1;
  Result := TyButtonGroupLayout(Count, AWidth, AHeight, bw, bh, gboFullSize in FButtonOptions);
end;

function TTyCustomButtonGroup.LayoutWidth: Integer;
begin
  Result := Width;
  if (FScrollBar <> nil) and FScrollBar.Visible then Dec(Result, FScrollBar.Width);
  if Result < 0 then Result := 0;
end;

function TTyCustomButtonGroup.ButtonsPerRow(const ALayout: TTyRectArray): Integer;
var
  i: Integer;
begin
  Result := Length(ALayout);
  for i := 1 to High(ALayout) do
    if ALayout[i].Top <> ALayout[0].Top then Exit(i);
end;

function TTyCustomButtonGroup.MaxScrollOffset: Integer;
var
  L: TTyRectArray;
begin
  Result := 0;
  if IsSegmented or (FButtonHeight = 0) then Exit;   // shared heights never overflow
  L := BuildLayout(Font.PixelsPerInch, LayoutWidth, Height);
  if Length(L) = 0 then Exit;
  Result := L[High(L)].Bottom - Height;
  if Result < 0 then Result := 0;
end;

procedure TTyCustomButtonGroup.UpdateScrollBar;
var
  thick, contentH, pass, w: Integer;
  want: Boolean;
  L: TTyRectArray;
begin
  if (FButtons = nil) or (csDestroying in ComponentState) then Exit;
  want := False;
  if not IsSegmented and (FButtonHeight > 0) and (Count > 0) then
  begin
    thick := MulDiv(ActiveController.Metric('--scrollbar-size', TyScrollbarSize),
      Font.PixelsPerInch, 96);
    { The bar's width comes out of the rows, which can change how many buttons a row holds
      and so how tall the rows are: two passes settle it. }
    for pass := 1 to 2 do
    begin
      w := Width;
      if want then Dec(w, thick);
      if w < 1 then w := 1;
      L := BuildLayout(Font.PixelsPerInch, w, Height);
      contentH := 0;
      if Length(L) > 0 then contentH := L[High(L)].Bottom;
      want := contentH > Height;
    end;
    if want then
    begin
      if FScrollBar = nil then
      begin
        FScrollBar := TTyScrollBar.Create(Self);
        FScrollBar.Parent := Self;
        FScrollBar.Kind := tyControls.ScrollBar.sbVertical;
        { Not a tab stop and not focused by a click: the keyboard stays with the buttons. }
        FScrollBar.TabStop := False;
        FScrollBar.OnChange := @ScrollBarChange;
        FScrollBar.AnimationsEnabled := False;
        FScrollBar.ControlStyle := FScrollBar.ControlStyle + [csNoDesignVisible];
      end;
      FScrollBar.Align := alRight;
      FScrollBar.Width := thick;
      FScrollBar.Controller := Self.Controller;
      FScrollBar.Visible := True;
    end;
  end;
  if not want and (FScrollBar <> nil) then FScrollBar.Visible := False;
  if FScrollOffset > MaxScrollOffset then FScrollOffset := MaxScrollOffset;
  if FScrollOffset < 0 then FScrollOffset := 0;
  if want then
  begin
    FSyncingScroll := True;
    try
      FScrollBar.Min := 0;
      FScrollBar.Max := MaxScrollOffset;
      FScrollBar.PageSize := Height;
      FScrollBar.SmallChange := MulDiv(FButtonHeight, Font.PixelsPerInch, 96);
      FScrollBar.Position := FScrollOffset;
    finally
      FSyncingScroll := False;
    end;
  end;
end;

procedure TTyCustomButtonGroup.ScrollBarChange(Sender: TObject);
begin
  if FSyncingScroll or (FScrollBar = nil) then Exit;
  FScrollOffset := FScrollBar.Position;
  Invalidate;
end;

procedure TTyCustomButtonGroup.ScrollIntoView(AIndex: Integer);
var
  L: TTyRectArray;
  old: Integer;
begin
  if (AIndex < 0) or (AIndex >= Count) or (MaxScrollOffset = 0) then Exit;
  L := BuildLayout(Font.PixelsPerInch, LayoutWidth, Height);
  old := FScrollOffset;
  if L[AIndex].Top < FScrollOffset then
    FScrollOffset := L[AIndex].Top
  else if L[AIndex].Bottom > FScrollOffset + Height then
    FScrollOffset := L[AIndex].Bottom - Height;
  if FScrollOffset <> old then
  begin
    UpdateScrollBar;
    Invalidate;
  end;
end;

procedure TTyCustomButtonGroup.Resize;
begin
  inherited Resize;
  UpdateScrollBar;
end;

function TTyCustomButtonGroup.IndexOfButtonAt(X, Y: Integer): Integer;
begin
  if Count = 0 then Exit(-1);
  if (Y < 0) or (Y >= Height) then Exit(-1);
  { The default bar keeps the exact mapping it always had (TySegmentAt): by X alone over the
    whole height, even with fewer pixels than segments. }
  if not IsColumn and (FButtonWidth = 0) and (FButtonHeight = 0) then
    Exit(TySegmentAt(X, Width, Count));
  if X >= LayoutWidth then Exit(-1);   // the scroll bar's strip
  Result := TyButtonGroupHitTest(BuildLayout(Font.PixelsPerInch, LayoutWidth, Height),
    Point(X, Y + FScrollOffset));
end;

function TTyCustomButtonGroup.GetButtonRect(AIndex: Integer): TRect;
var
  L: TTyRectArray;
begin
  Result := Rect(0, 0, 0, 0);
  if (AIndex < 0) or (AIndex >= Count) then Exit;
  L := BuildLayout(Font.PixelsPerInch, LayoutWidth, Height);
  if AIndex > High(L) then Exit;
  Result := L[AIndex];
  Types.OffsetRect(Result, 0, -FScrollOffset);
end;

{ ---- interaction ---- }

procedure TTyCustomButtonGroup.SelectAt(AX: Integer);
begin
  SelectSegment(TySegmentAt(AX, Width, Count));
end;

function TTyCustomButtonGroup.DialogChar(var Message: TLMKey): Boolean;
var
  i: Integer;
begin
  if IsEnabled and TyShownInForm(Self) then
    for i := 0 to Count - 1 do
      if FButtons[i].Enabled and TyIsAccelKey(Message, FButtons[i].Caption) then
      begin
        if CanFocus then SetFocus;
        SelectSegment(i);
        DoButtonClicked(i);
        Exit(True);
      end;
  Result := inherited DialogChar(Message);
end;

procedure TTyCustomButtonGroup.SelectSegment(seg: Integer);
begin
  if (seg < 0) or (seg >= Count) or not FButtons[seg].Enabled then Exit;
  FKeySeg := seg;   // the keyboard goes on from the segment the user picked
  if not GroupStyle then
  begin
    ScrollIntoView(seg);
    Invalidate;
    Exit;
  end;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    FSelected[seg] := not FSelected[seg];
    ScrollIntoView(seg);
    Invalidate;
    DoSelectionChange;                        // multi: a click always toggles + fires
  end
  else
    SetItemIndex(seg);                        // single: fires only when index changes
end;

procedure TTyCustomButtonGroup.DoButtonClicked(AIndex: Integer);
var
  b: TTyButtonGroupButton;
begin
  if (AIndex < 0) or (AIndex >= Count) then Exit;
  b := FButtons[AIndex];
  if not b.Enabled then Exit;
  { The button's Action instead of the event, as LCL's TControl.Click runs its Action. }
  if (b.ActionLink <> nil) and not (csDesigning in ComponentState) then
    b.ActionLink.Execute(Self)
  else if Assigned(FOnButtonClicked) then
    FOnButtonClicked(Self, AIndex);
end;

procedure TTyCustomButtonGroup.DoReorderButton(AOldIndex, ANewIndex: Integer);
begin
  MoveButton(AOldIndex, ANewIndex);
  if Assigned(FOnReorderButton) then FOnReorderButton(Self, AOldIndex, ANewIndex);
end;

procedure TTyCustomButtonGroup.MoveButton(AFromIndex, AToIndex: Integer);
begin
  if (AFromIndex < 0) or (AFromIndex >= Count) then Exit;
  if AToIndex < 0 then AToIndex := 0;
  if AToIndex >= Count then AToIndex := Count - 1;
  if AFromIndex = AToIndex then Exit;
  FButtons[AFromIndex].Index := AToIndex;   // the collection ID travels: ButtonsChanged carries
end;

procedure TTyCustomButtonGroup.KeyDown(var Key: Word; Shift: TShiftState);
var
  n, cur, step, start: Integer;
  L: TTyRectArray;
  keyMoves: Boolean;
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_ESCAPE) and (FDragIndex >= 0) then
  begin
    CancelDrag;
    Key := 0;
    Exit;
  end;
  if (Key = 0) or not IsEnabled or (Count = 0) or (Shift * [ssCtrl, ssAlt] <> []) then
    Exit;
  n := Count;
  { The keyboard picks in one-choice mode; in MultiSelect and with command buttons it moves a
    button of its own, drawn hovered. }
  keyMoves := FMultiSelect or not GroupStyle;
  if keyMoves then cur := FKeySeg else cur := FItemIndex;
  if (cur < 0) or (cur >= n) then cur := -1;
  { Rows of more than one button: Up and Down go to the row above and below. }
  step := 1;
  if not IsSegmented and not IsColumn then
  begin
    L := BuildLayout(Font.PixelsPerInch, LayoutWidth, Height);
    step := ButtonsPerRow(L);
    if step < 1 then step := 1;
  end;
  start := cur;
  case Key of
    VK_LEFT:
      if cur < 0 then cur := n - 1 else if cur > 0 then Dec(cur);
    VK_RIGHT:
      if cur < 0 then cur := 0 else if cur < n - 1 then Inc(cur);
    VK_UP:
      if cur < 0 then cur := n - 1 else if cur - step >= 0 then Dec(cur, step);
    VK_DOWN:
      if cur < 0 then cur := 0 else if cur + step <= n - 1 then Inc(cur, step);
    VK_HOME: cur := 0;
    VK_END: cur := n - 1;
    VK_SPACE, VK_RETURN:
      begin
        { Enter clicks only a command button: a selection bar leaves it to the form's
          default button, as it always did. }
        if (Key = VK_RETURN) and GroupStyle then Exit;
        if (Key = VK_SPACE) and GroupStyle and not FMultiSelect then
        begin
          { A plain selection bar has no click to deliver. Leave Space alone as it
            did before buttons could have actions and a click handler. }
          if not ButtonUsable(cur) then Exit;
          if (FButtons[cur].ActionLink = nil) and not Assigned(FOnButtonClicked) then Exit;
          DoButtonClicked(cur);
          Key := 0;
          Exit;
        end;
        if cur < 0 then cur := 0;
        if not ButtonUsable(cur) then Exit;
        SelectSegment(cur);
        DoButtonClicked(cur);
        Key := 0;
        Exit;
      end;
  else
    Exit;
  end;
  Key := 0;
  { A disabled button is passed over in the direction of travel. }
  if (cur >= 0) and not ButtonUsable(cur) then
  begin
    if (start >= 0) and (cur < start) then
      while (cur > 0) and not ButtonUsable(cur) do Dec(cur)
    else
      while (cur < n - 1) and not ButtonUsable(cur) do Inc(cur);
    if not ButtonUsable(cur) then cur := start;
  end;
  if cur < 0 then Exit;
  if keyMoves then
  begin
    FKeySeg := cur;
    ScrollIntoView(cur);
    Invalidate;
  end
  else
    SetItemIndex(cur);
end;

procedure TTyCustomButtonGroup.SetHoverSeg(AValue: Integer);
begin
  if AValue = FHoverSeg then Exit;
  FHoverSeg := AValue;
  Invalidate;
  if Assigned(FOnHotButton) then FOnHotButton(Self, FHoverSeg);
end;

procedure TTyCustomButtonGroup.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  idx: Integer;
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  idx := IndexOfButtonAt(X, Y);
  if not ButtonUsable(idx) then Exit;
  FDownIndex := idx;
  if (gboAllowReorder in FButtonOptions) and (Count > 1) then
  begin
    FDragIndex := idx;
    FDragStart := Point(X, Y);
    FDragging := False;
  end;
  SelectSegment(idx);
  Invalidate;
end;

procedure TTyCustomButtonGroup.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  seg, drop, zone: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if (FDragIndex >= 0) and (ssLeft in Shift) then
  begin
    if not FDragging and ((Abs(X - FDragStart.X) >= Mouse.DragThreshold)
      or (Abs(Y - FDragStart.Y) >= Mouse.DragThreshold)) then
    begin
      FDragging := True;
      FDownIndex := -1;   // a drag is not a click
      SetHoverSeg(-1);
    end;
    if FDragging then
    begin
      { In the top or bottom third of a row's height the rows scroll under the dragged
        button, a quarter of a row per move. }
      zone := MulDiv(FButtonHeight, Font.PixelsPerInch, 96) div 3;
      if zone > 0 then
      begin
        if (Y < zone) and (FScrollOffset > 0) then
        begin
          FScrollOffset := FScrollOffset - (zone * 3) div 4 - 1;
          UpdateScrollBar;
        end
        else if (Y > Height - zone) and (FScrollOffset < MaxScrollOffset) then
        begin
          FScrollOffset := FScrollOffset + (zone * 3) div 4 + 1;
          UpdateScrollBar;
        end;
      end;
      drop := TargetIndexAt(X, Y);
      if (drop = FDragIndex) or (drop = FDragIndex + 1) then drop := -1;   // no move
      if drop <> FDropIndex then
      begin
        FDropIndex := drop;
        Invalidate;
      end;
      Exit;
    end;
  end;
  seg := IndexOfButtonAt(X, Y);
  if not ButtonUsable(seg) then seg := -1;
  SetHoverSeg(seg);
end;

procedure TTyCustomButtonGroup.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  down, from, target: Integer;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  if FDragging then
  begin
    from := FDragIndex;
    target := FDropIndex;
    CancelDrag;
    if (from >= 0) and (target >= 0) then
    begin
      if target > from then Dec(target);   // the dragged button leaves its own place first
      if target <> from then DoReorderButton(from, target);
    end;
    Exit;
  end;
  FDragIndex := -1;
  down := FDownIndex;
  FDownIndex := -1;
  if down >= 0 then
  begin
    Invalidate;
    if IndexOfButtonAt(X, Y) = down then DoButtonClicked(down);
  end;
end;

procedure TTyCustomButtonGroup.CancelDrag;
begin
  FDragging := False;
  FDragIndex := -1;
  FDownIndex := -1;
  if FDropIndex <> -1 then
  begin
    FDropIndex := -1;
    Invalidate;
  end;
end;

procedure TTyCustomButtonGroup.MouseLeave;
begin
  inherited MouseLeave;
  SetHoverSeg(-1);
end;

function TTyCustomButtonGroup.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  m, old, step: Integer;
begin
  if not IsEnabled then Exit(False);
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  m := MaxScrollOffset;
  if m <= 0 then Exit(False);
  step := MulDiv(FButtonHeight, Font.PixelsPerInch, 96);
  if step < 1 then step := 1;
  old := FScrollOffset;
  if WheelDelta > 0 then Dec(FScrollOffset, step) else Inc(FScrollOffset, step);
  if FScrollOffset > m then FScrollOffset := m;
  if FScrollOffset < 0 then FScrollOffset := 0;
  if FScrollOffset <> old then
  begin
    UpdateScrollBar;
    Invalidate;
  end;
  Result := True;
end;

function TTyCustomButtonGroup.TargetIndexAt(X, Y: Integer): Integer;
var
  L: TTyRectArray;
  i, n: Integer;
  r: TRect;
  pt: TPoint;
begin
  Result := -1;
  n := Count;
  if n = 0 then Exit;
  L := BuildLayout(Font.PixelsPerInch, LayoutWidth, Height);
  pt := Point(X, Y + FScrollOffset);
  i := TyButtonGroupHitTest(L, pt);
  if i >= 0 then
  begin
    { Before the button, or after it: the half the pointer is in, along the way they run. }
    r := L[i];
    if IsColumn then
    begin
      if pt.Y >= (r.Top + r.Bottom) div 2 then Inc(i);
    end
    else if pt.X >= (r.Left + r.Right) div 2 then
      Inc(i);
    Exit(i);
  end;
  { Past the last button (in its row, or below the rows): the end. }
  r := L[n - 1];
  if (pt.Y >= r.Bottom) or ((pt.Y >= r.Top) and (pt.X >= r.Right)) then Result := n;
end;

procedure TTyCustomButtonGroup.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  idx: Integer;
  txt: string;
begin
  inherited;
  info := PHintInfo(Message.LParam);
  if info = nil then Exit;
  idx := IndexOfButtonAt(info^.CursorPos.X, info^.CursorPos.Y);
  if (idx < 0) or (idx >= Count) then Exit;
  txt := FButtons[idx].Hint;
  { Without captions the caption is the hint, as VCL's button group does. }
  if (txt = '') and not (gboShowCaptions in FButtonOptions) then
    txt := FButtons[idx].Caption;
  if txt <> '' then info^.HintStr := Forms.GetShortHint(txt);
  { The rectangle ends where the answer would change, so moving onto another button asks
    again. }
  info^.CursorRect := GetButtonRect(idx);
end;

{ ---- measuring ---- }

procedure TTyCustomButtonGroup.MeasureItems(APPI: Integer; const AStyle: TTyStyleSet;
  out AWidestPx, ALineHeightPx: Integer);
{ 用 TTyPainter 量,而不是 LCL canvas:每格文字是 P.DrawText 以 BGRA 字体度量画出来的,只有
  同一个度量器给出的宽度才等于这些字形真正占的位置。画布传 nil —— BeginPaint 只建内部位图,
  EndPaint 见 canvas 为 nil 就不 blit、直接释放,所以在 paint 周期之外调用安全且不泄漏
  (TTySegmented / TTyBadge 用的是同一套写法)。 }
var
  P: TTyPainter;
  sz: TSize;
  i, fs, mp, w, iconPx, gapPx: Integer;
  disp: string;
  hasImage, captions: Boolean;
begin
  AWidestPx := 0;
  ALineHeightPx := 0;
  captions := gboShowCaptions in FButtonOptions;
  iconPx := MulDiv(StyleMetric(TyButtonGroupIconSizeVar, TyButtonGroupDefaultIconSize), APPI, 96);
  gapPx := MulDiv(StyleMetric(TyButtonGroupIconGapVar, TyButtonGroupDefaultIconGap), APPI, 96);
  P := TTyPainter.Create;
  try
    P.BeginPaint(nil, Rect(0, 0, 1, 1), APPI);   // 1x1:什么都不画,只量
    fs := ResolveFontSize(AStyle);
    // 稳定的参考字形:一个空条目也给出一行的高度。
    sz := P.MeasureText('Ag', AStyle.FontName, fs, AStyle.FontWeight);
    ALineHeightPx := sz.cy;
    for i := 0 to Count - 1 do
    begin
      w := 0;
      if captions then
      begin
        // '&' 记号画成下划线而不是字符,RenderTo 也是先 TyParseMnemonic 再画 —— 量的必须是
        // 同一个字符串,否则每格都会多预留一个 '&' 的宽度。
        TyParseMnemonic(FButtons[i].Caption, disp, mp);
        w := P.MeasureText(disp, AStyle.FontName, fs, AStyle.FontWeight).cx;
      end;
      { The icon slot only for a button that has an image to draw: a bar without Images
        measures exactly as it always did. }
      hasImage := (FImages <> nil) and (FButtons[i].ImageIndex >= 0)
        and (FButtons[i].ImageIndex < TyImageCount(FImages));
      if hasImage then
      begin
        if w > 0 then Inc(w, gapPx);
        Inc(w, iconPx);
        if iconPx > ALineHeightPx then ALineHeightPx := iconPx;
      end;
      if w > AWidestPx then AWidestPx := w;
    end;
    P.EndPaint;   // nil canvas -> 不 blit,只释放度量位图
  finally
    P.Free;
  end;
  if AWidestPx < 0 then AWidestPx := 0;
  if ALineHeightPx < 1 then ALineHeightPx := 1;
end;

procedure TTyCustomButtonGroup.MeasureNeeded(out AWidthPx, AHeightPx: Integer);
var
  S: TTyStyleSet;
  ppi, n, widest, lineH, cellW: Integer;
begin
  AWidthPx := 0;
  AHeightPx := 0;
  { 祖先的构造函数里那次 SetBounds 会广播 Invalidate,而 Invalidate 现在无条件重算下限 ——
    那一刻按钮集合还没建出来。 }
  if FButtons = nil then Exit;
  n := Count;
  // 空分段条什么都不画(RenderTo 同样提前退出),所以两个轴上都"没有意见"/没有下限。
  if n <= 0 then Exit;
  { Buttons of a set size need nothing of the control: the rows scroll. }
  if not IsSegmented then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  { 按**静止态**的分段样式来量:主题可以把选中格写成粗体,但分段条的尺寸不该取决于此刻选中
    的是哪一格 —— 否则每次点击都会让整条抖动。这和 RenderTo 解析未选中格用的是同一条
    (typeKey + StyleClass + [tysNormal])路径;控件的字体与 StyleOverride 一起叠上(#113)。 }
  S := StyleInState([tysNormal]);
  MeasureItems(ppi, S, widest, lineH);
  { 每格 = 最宽的内容 + 该样式的左右 padding —— RenderTo 交给 DrawText 之前对每格做的正是这个
    内缩。分段是均分的(最后一格吃掉余数),所以整条 = 格数 x 每格;少算一格就是每格都被截。
    padding 按 MulDiv(...,ppi,96) 缩放,和绘制路径里的 P.Scale 一致。 }
  cellW := widest + MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96);
  if cellW < 1 then cellW := 1;
  if IsColumn then
  begin
    { A stacked bar: one cell wide, a line per button. }
    AWidthPx := cellW;
    AHeightPx := n * lineH;
    Exit;
  end;
  AWidthPx := n * cellW;
  { 高度只算**一行文字本身**,不加上下 padding:RenderTo 给 DrawText 的矩形上下沿就是整格
    (只内缩左右),所以上下 padding 不在"文字装得下"这件事里。多加一份就成了凭空抬高,
    工具条上的分段条会莫名其妙变高。 }
  AHeightPx := lineH;
end;

procedure TTyCustomButtonGroup.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  w, h: Integer;
begin
  MeasureNeeded(w, h);
  PreferredWidth := w;
  { 只管宽度 —— 0 是 LCL 的"这个轴上没有意见",高度就留给排版方。分段条同时提议高度,就会和
    任何钉死高度的容器打架(TTyToolBar 把每个子控件都压到 ButtonHeight),两边来回弹到 LCL
    以 "TControl.ChangeBounds loop detected" 中止。装不下时兜底的是 UpdateSizeConstraints
    的下限:它在 SetBounds 里钳,不参与协商,所以不会来回顶。 }
  PreferredHeight := 0;
end;

procedure TTyCustomButtonGroup.DoUpdateSizeConstraints;
var
  w, h: Integer;
begin
  if csDestroying in ComponentState then Exit;
  // 和 CalculatePreferredSize 同一次测量:报出去的宽度和守住的下限不会各说各话。
  MeasureNeeded(w, h);
  Constraints.MinWidth  := w;
  Constraints.MinHeight := h;
end;

{ ---- painting ---- }

function TTyCustomButtonGroup.ButtonDrawState(AIndex: Integer): TTyButtonDrawState;
begin
  Result := [];
  if (AIndex < 0) or (AIndex >= Count) then Exit;
  if not IsEnabled or not FButtons[AIndex].Enabled then Include(Result, bdsDisabled);
  if IsSelected(AIndex) then Include(Result, bdsSelected);
  if AIndex = FHoverSeg then Include(Result, bdsHot);
  if (AIndex = FDownIndex) and (AIndex = FHoverSeg) then Include(Result, bdsDown);
  if Focused and (AIndex = FKeySeg) then Include(Result, bdsFocused);
  if FDragging and (AIndex = FDragIndex) then Include(Result, bdsDragged);
  if FDropIndex >= 0 then
  begin
    if IsColumn then
    begin
      if AIndex = FDropIndex then Include(Result, bdsInsertTop);
      if AIndex = FDropIndex - 1 then Include(Result, bdsInsertBottom);
    end
    else
    begin
      if AIndex = FDropIndex then Include(Result, bdsInsertLeft);
      if AIndex = FDropIndex - 1 then Include(Result, bdsInsertRight);
    end;
  end;
end;

procedure TTyCustomButtonGroup.PaintButton(P: TTyPainter; AIndex: Integer; const ACell: TRect;
  AState: TTyButtonDrawState; ABody, AContent: Boolean);
var
  segStates: TTyStateSet;
  segStyle: TTyStyleSet;
  frameR, contentR, textR: TRect;
  corners: TTyCorners;
  radius, gap, iconPx, gapPx, imgIdx, contentW, x, n, insW, bw: Integer;
  disp, cap: string;
  mp: Integer;
  segmented, hasImage, captions, disabled: Boolean;
  hAlign: TAlignment;
  sz: TSize;
  fill: TTyFill;
  ink: TTyColor;
  markR: TRect;
begin
  n := Count;
  segmented := IsSegmented;
  captions := gboShowCaptions in FButtonOptions;
  disabled := bdsDisabled in AState;
  // Per-button state set: disabled wins; else selected + hover (the keyboard's button too,
  // while the mouse is elsewhere) + pressed; otherwise normal.
  segStates := [];
  if disabled then
    Include(segStates, tysDisabled)
  else
  begin
    if bdsSelected in AState then Include(segStates, tysSelected);
    if (bdsHot in AState)
       or ((FMultiSelect or not GroupStyle) and (FHoverSeg < 0) and (bdsFocused in AState)) then
      Include(segStates, tysHover);
    if bdsDown in AState then Include(segStates, tysActive);
    if segStates = [] then Include(segStates, tysNormal);
  end;

  { The group's font and StyleOverride reach every segment (#113), except that the
    selected one keeps the theme's fill and ink -- an override that recoloured it too
    would leave nothing to show which segment is selected. }
  if tysSelected in segStates then
  begin
    segStyle := PartStyle(GetStyleTypeKey, TyStyleClassFor(Self, StyleClass), segStates);
    // BorderWidth insets its caption as it does the others' (#115)
    Inc(segStyle.Padding.Left, BorderWidth);
    Inc(segStyle.Padding.Right, BorderWidth);
  end
  else
    segStyle := StyleInState(segStates);

  frameR := ACell;
  if segmented then
  begin
    // Outer corners only: round the group's ends, square the seams.
    radius := StyleInState([tysNormal]).BorderRadius;
    if radius < 0 then radius := 0;
    corners := TyCorners(0, 0, 0, 0);
    if IsColumn then
    begin
      if AIndex = 0 then begin corners.TL := radius; corners.TR := radius; end;
      if AIndex = n - 1 then begin corners.BL := radius; corners.BR := radius; end;
      // its top edge on the bottom edge of the one above
      if (AIndex > 0) and TyBorderVisible(segStyle) then
        Dec(frameR.Top, P.Scale(segStyle.BorderWidth));
    end
    else
    begin
      if AIndex = 0 then begin corners.TL := radius; corners.BL := radius; end;
      if AIndex = n - 1 then begin corners.TR := radius; corners.BR := radius; end;
      // its left edge on the right edge of the one before
      if (AIndex > 0) and TyBorderVisible(segStyle) then
        Dec(frameR.Left, P.Scale(segStyle.BorderWidth));
    end;
  end
  else
  begin
    { A button of its own: all four corners as the theme rounds a button, and the theme's gap
      between it and its neighbours. }
    corners := TyEffectiveCorners(segStyle);
    gap := P.Scale(StyleMetric(TyButtonGroupGapVar, TyButtonGroupDefaultGap));
    if gap < 0 then gap := 0;
    Inc(frameR.Left, gap div 2);
    Inc(frameR.Top, gap div 2);
    Dec(frameR.Right, gap - gap div 2);
    Dec(frameR.Bottom, gap - gap div 2);
  end;

  if ABody then
  begin
    if tpBackground in segStyle.Present then
      P.FillBackground(frameR, segStyle.Background, corners, TyBorderVisible(segStyle));
    if TyBorderVisible(segStyle) then
      P.StrokeBorder(frameR, corners, segStyle.BorderWidth, segStyle.BorderColor);
  end;

  if AContent then
  begin
    // Content inset horizontally by the style's left/right padding; the full height.
    contentR := Rect(ACell.Left + P.Scale(segStyle.Padding.Left), ACell.Top,
      ACell.Right - P.Scale(segStyle.Padding.Right), ACell.Bottom);
    if not segmented then
    begin
      contentR.Top := frameR.Top;
      contentR.Bottom := frameR.Bottom;
    end;
    imgIdx := FButtons[AIndex].ImageIndex;
    hasImage := (FImages <> nil) and (imgIdx >= 0) and (imgIdx < TyImageCount(FImages));
    cap := '';
    if captions then cap := FButtons[AIndex].Caption;
    TyParseMnemonic(cap, disp, mp);
    { One row of the buttons, full width (gboFullSize with a ButtonHeight), reads like a
      list: its content starts at the left. Everything else centres it. }
    if IsColumn and not segmented then hAlign := taLeftJustify else hAlign := taCenter;
    if hasImage then
    begin
      iconPx := P.Scale(StyleMetric(TyButtonGroupIconSizeVar, TyButtonGroupDefaultIconSize));
      gapPx := P.Scale(StyleMetric(TyButtonGroupIconGapVar, TyButtonGroupDefaultIconGap));
      if iconPx < 1 then iconPx := 1;
      contentW := iconPx;
      if disp <> '' then
      begin
        sz := P.MeasureText(disp, segStyle.FontName, ResolveFontSize(segStyle), segStyle.FontWeight);
        Inc(contentW, gapPx + sz.cx);
      end;
      if (hAlign = taCenter) and (contentW < contentR.Right - contentR.Left) then
        x := contentR.Left + (contentR.Right - contentR.Left - contentW) div 2
      else
        x := contentR.Left;
      TyBlitImageScaled(P, FImages, imgIdx, x, contentR.Top + (contentR.Bottom - contentR.Top - iconPx) div 2,
        iconPx, disabled, segStyle.TextColor);
      textR := Rect(x + iconPx + gapPx, contentR.Top, contentR.Right, contentR.Bottom);
      if disp <> '' then
        P.DrawText(textR, disp, segStyle.FontName, ResolveFontSize(segStyle), segStyle.FontWeight,
          segStyle.TextColor, taLeftJustify, tlCenter, True, TyAccelGatePos(mp));
    end
    else if disp <> '' then
      P.DrawText(contentR, disp, segStyle.FontName, ResolveFontSize(segStyle), segStyle.FontWeight,
        segStyle.TextColor, hAlign, tlCenter, True, TyAccelGatePos(mp));
  end;

  { Where a dragged button would land: a bar in the accent on that side of this one. }
  if AState * [bdsInsertLeft, bdsInsertTop, bdsInsertRight, bdsInsertBottom] <> [] then
  begin
    insW := P.Scale(StyleMetric(TyButtonGroupInsertWidthVar, TyButtonGroupDefaultInsertWidth));
    if insW < 1 then insW := 1;
    ink := StyleColor('--accent', segStyle.BorderColor);
    fill := Default(TTyFill);
    fill.Kind := tfkSolid;
    fill.Color := ink;
    bw := insW div 2;
    if bdsInsertLeft in AState then
    begin
      markR := Rect(ACell.Left - bw, ACell.Top, ACell.Left - bw + insW, ACell.Bottom);
      if markR.Left < 0 then Types.OffsetRect(markR, -markR.Left, 0);
      P.FillBackground(markR, fill, 0);
    end;
    if bdsInsertRight in AState then
    begin
      markR := Rect(ACell.Right - bw, ACell.Top, ACell.Right - bw + insW, ACell.Bottom);
      P.FillBackground(markR, fill, 0);
    end;
    if bdsInsertTop in AState then
    begin
      markR := Rect(ACell.Left, ACell.Top - bw, ACell.Right, ACell.Top - bw + insW);
      if markR.Top < 0 then Types.OffsetRect(markR, 0, -markR.Top);
      P.FillBackground(markR, fill, 0);
    end;
    if bdsInsertBottom in AState then
    begin
      markR := Rect(ACell.Left, ACell.Bottom - bw, ACell.Right, ACell.Bottom - bw + insW);
      P.FillBackground(markR, fill, 0);
    end;
  end;
end;

procedure TTyCustomButtonGroup.DrawDefaultButton(ACanvas: TCanvas; AIndex: Integer;
  const ARect: TRect; AState: TTyButtonDrawState);
var
  P: TTyPainter;
begin
  if (ACanvas = nil) or (AIndex < 0) or (AIndex >= Count) then Exit;
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, Font.PixelsPerInch);
    PaintButton(P, AIndex, Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top),
      AState, True, True);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomButtonGroup.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  W, H, LW, i, n, pass, scroll: Integer;
  L: TTyRectArray;
  cell, savedClip: TRect;
  st: TTyButtonDrawState;
  ownerDraw, split, events, segmented: Boolean;

  { A handler's turn on the control's canvas, clipped to the button (and the rows' area). }
  procedure CallHandler(AHandler: TTyButtonGroupDrawButtonEvent; AIndex: Integer;
    const ACellR: TRect);
  var
    d: TRect;
  begin
    d := ACellR;
    Types.OffsetRect(d, ARect.Left, ARect.Top);
    ACanvas.SaveHandleState;
    try
      IntersectClipRect(ACanvas.Handle, ARect.Left, ARect.Top, ARect.Left + LW, ARect.Top + H);
      IntersectClipRect(ACanvas.Handle, d.Left, d.Top, d.Right, d.Bottom);
      AHandler(Self, ACanvas, AIndex, d, ButtonDrawState(AIndex));
    finally
      ACanvas.RestoreHandleState;
    end;
  end;

  function Visible(const ACellR: TRect): Boolean;
  begin
    Result := (ACellR.Bottom > 0) and (ACellR.Top < H) and (ACellR.Right > ACellR.Left);
  end;

begin
  W := ARect.Right - ARect.Left;
  H := ARect.Bottom - ARect.Top;
  n := Count;
  LW := W;
  if (FScrollBar <> nil) and FScrollBar.Visible then Dec(LW, FScrollBar.Width);
  if LW < 0 then LW := 0;
  L := BuildLayout(APPI, LW, H);
  scroll := FScrollOffset;
  segmented := IsSegmented;
  { Handlers run on the canvas, never at design time (the designer's methods are not code). }
  events := not (csDesigning in ComponentState);
  ownerDraw := events and Assigned(FOnDrawButton);
  split := events and not ownerDraw and Assigned(FOnBeforeDrawButton);
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    // Fill the parent's OPAQUE surface first: unselected ghost segments resolve to a
    // transparent background, which on the Win10 DWM sheet-of-glass would otherwise bleed
    // through as white/mismatched patches on dark themes (same fix as TTyButton).
    TyFillParentBg(Self, P, Rect(0, 0, W, H), StyleInState([tysNormal]));
    if (n <= 0) or (Length(L) = 0) then
    begin
      // Nothing to draw beyond the frame — an empty group still fills its background
      // (headless-safe: no segment maths at all).
      P.EndPaint;
      Exit;
    end;
    savedClip := P.Bitmap.ClipRect;
    if LW < W then P.Bitmap.ClipRect := P.Dev(Rect(0, 0, LW, H));   // layer px (#83)
    if not ownerDraw then
      { #196: neighbours share the line between them, each laid over the one before. A
        selected or hovered segment goes on top, so all four of its edges show its own colour. }
      for pass := 0 to 1 do
        for i := 0 to n - 1 do
        begin
          cell := L[i];
          Types.OffsetRect(cell, 0, -scroll);
          if not Visible(cell) then Continue;
          st := ButtonDrawState(i);
          if segmented then
          begin
            if (pass = 1) <> (st * [bdsSelected, bdsHot] <> []) then Continue;
          end
          else if pass = 1 then
            Continue;
          PaintButton(P, i, cell, st, True, not split);
        end;
    P.Bitmap.ClipRect := savedClip;
    P.EndPaint;
  finally
    P.Free;
  end;

  if not events then Exit;
  if ownerDraw then
  begin
    for i := 0 to n - 1 do
    begin
      cell := L[i];
      Types.OffsetRect(cell, 0, -scroll);
      if Visible(cell) then CallHandler(FOnDrawButton, i, cell);
    end;
    Exit;
  end;
  if split then
  begin
    for i := 0 to n - 1 do
    begin
      cell := L[i];
      Types.OffsetRect(cell, 0, -scroll);
      if Visible(cell) then CallHandler(FOnBeforeDrawButton, i, cell);
    end;
    { The icons and captions go over what the handlers drew. }
    P := TTyPainter.Create;
    try
      P.BeginPaint(ACanvas, ARect, APPI);
      if LW < W then P.Bitmap.ClipRect := P.Dev(Rect(0, 0, LW, H));
      for i := 0 to n - 1 do
      begin
        cell := L[i];
        Types.OffsetRect(cell, 0, -scroll);
        if Visible(cell) then PaintButton(P, i, cell, ButtonDrawState(i), False, True);
      end;
      P.EndPaint;
    finally
      P.Free;
    end;
  end;
  if Assigned(FOnAfterDrawButton) then
    for i := 0 to n - 1 do
    begin
      cell := L[i];
      Types.OffsetRect(cell, 0, -scroll);
      if Visible(cell) then CallHandler(FOnAfterDrawButton, i, cell);
    end;
end;

procedure TTyCustomButtonGroup.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
