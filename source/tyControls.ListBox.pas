unit tyControls.ListBox;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.ScrollBar;
type
  { Selection-changed notification carrying LCL's User flag: True when the change came from
    the USER (a click, a key), False when code moved the selection. LCL:
    TSelectionChangeEvent, stdctrls.pp:529.

    Why the flag matters: a handler that writes back into the model, and a model that
    writes back into ItemIndex, is the standard two-way binding. Without a way to tell its
    own writes from the user's, such a handler either loops or has to carry a private
    "I am updating" boolean at every call site. }
  TTySelectionChangeEvent = procedure(Sender: TObject; AUser: Boolean) of object;

  { How the rows are drawn and where their text comes from -- VCL's TListBoxStyle, whose five
    values are LCL's four (stdctrls.pp:527) plus lbVirtualOwnerDraw:

      lbStandard          the box draws every row from Items.
      lbOwnerDrawFixed    OnDrawItem draws each row; every row is ItemHeight tall.
      lbOwnerDrawVariable the same, and OnMeasureItem gives each row its own height.
      lbVirtual           no Items: Count says how many rows there are, OnData gives a row's
                          text when the box needs it (to paint it, to copy it), OnDataFind
                          finds the row type-to-find asks for. The box draws the rows.
      lbVirtualOwnerDraw  virtual, and OnDrawItem draws the rows (one height, as Fixed).

    An owner-draw style with no OnDrawItem draws the rows itself, as LCL's DrawItem does; a
    variable style with no OnMeasureItem keeps ItemHeight. So setting Style alone never blanks
    or collapses a list. }
  TTyListBoxStyle = (lbStandard, lbOwnerDrawFixed, lbOwnerDrawVariable, lbVirtual,
                     lbVirtualOwnerDraw);

  { The application paints one row. The same shape as tyControls.ComboBox's TTyDrawItemEvent
    -- declared again here, not moved, because the combo box unit uses this one and a unit
    cannot use the unit that uses it. Procedure types with the same parameters are assignment
    compatible, so one handler serves a combo box and a list box alike. See the combo's
    declaration for why the canvas is a parameter.

    The handler runs after the box has drawn its frame and the row's background (hover,
    selection -- odBackgroundPainted says so), on the canvas the box was composited onto,
    clipped to the row. The canvas comes prepared: Font is the row's font and ink, Brush the
    row's ground, so `ACanvas.TextOut(ARect.Left + 2, ARect.Top, Items[Index])` reads right in
    every skin, selected or not. DefaultDrawItem paints the row as the box would have, for a
    handler that only adds to it. }
  TTyDrawItemEvent = procedure(Sender: TObject; ACanvas: TCanvas; Index: Integer;
    ARect: TRect; AState: TOwnerDrawState) of object;

  { How tall row Index is, in logical px, for lbOwnerDrawVariable. AHeight arrives seeded with
    ItemHeight; a handler that leaves it alone keeps that, an answer below 1 is ignored. The
    same shape as tyControls.ComboBox's TTyMeasureItemEvent (see TTyDrawItemEvent). }
  TTyMeasureItemEvent = procedure(Sender: TObject; Index: Integer;
    var AHeight: Integer) of object;

  { Virtual mode (lbVirtual, lbVirtualOwnerDraw): the text of row Index, the object of row
    Index, and the row a typed prefix finds (-1 for none). VCL's OnData / OnDataObject /
    OnDataFind, with Sender first as everywhere in this library. }
  TTyListBoxDataEvent = procedure(Sender: TObject; Index: Integer;
    var Data: string) of object;
  TTyListBoxDataObjectEvent = procedure(Sender: TObject; Index: Integer;
    var DataObject: TObject) of object;
  TTyListBoxDataFindEvent = function(Sender: TObject;
    const FindString: string): Integer of object;

  TTyCustomListBox = class(TTyCustomControl, ITyScrollBarFrameHost)
  private type
    { One owner-drawn row, collected while RenderTo paints and handed to DrawItem once the
      painter has been composited onto the canvas: the rect (painter-local), the row, its
      state, and what the canvas is prepared with. }
    TOwnerDrawRow = record
      R: TRect;
      Index: Integer;
      State: TOwnerDrawState;
      FontName: string;
      FontSize, FontWeight: Integer;   // the row style's, as the painter takes them
      Ink, Ground: TColor;
    end;
  private
    FStyle: TTyListBoxStyle;
    FColumns: Integer;
    FTabWidth: Integer;
    FVirtualCount: Integer;
    FOnDrawItem: TTyDrawItemEvent;
    FOnMeasureItem: TTyMeasureItemEvent;
    FOnData: TTyListBoxDataEvent;
    FOnDataObject: TTyListBoxDataObjectEvent;
    FOnDataFind: TTyListBoxDataFindEvent;
    FDrawQueue: array of TOwnerDrawRow;
    FDrawQueueCount: Integer;
    FDrawQueueing: Boolean;
    FDrawGround: TColor;
    FDrawPPI: Integer;
    { The box's own dimming in this paint (its style's opacity, :disabled's) and the colour it
      dims towards: what the handler's canvas colours are dimmed by, as the box's rows are. }
    FDrawOpacity: Single;
    FDrawDimBase: TTyColor;
    { The control's word per row, beside Items -- see RowTag. Shorter than Items when the rows
      at the end were never given one (they read 0). }
    FRowTags: array of PtrInt;
    FItems: TStringList;
    FItemIndex: Integer;
    FItemHeight: Integer;
    FItemHeightExplicit: Boolean;   { True once set; False = follow --item-height (density) }
    FTopIndex: Integer;
    { ItemIndex / TopIndex as a form file gave them, kept for Loaded when they were read
      before the Items they index. See SetItemIndex. }
    FStreamedItemIndex: Integer;
    FStreamedTopIndex: Integer;
    FItemIndexWaits: Boolean;
    FTopIndexWaits: Boolean;
    FTopIndexStreamed: Boolean;
    FOnChange: TNotifyEvent;
    FHoverRow: Integer;       // -1 = none; set in MouseMove, cleared in MouseLeave
    FScrollBar: TTyScrollBar; // nil until first needed
    FSyncingScroll: Boolean;  // reentrancy guard
    { --- horizontal scrolling ------------------------------------------------------------
      FScrollWidth is LCL's property: the row content's width in LOGICAL px, 0 = the rows
      are exactly as wide as the box and nothing scrolls. FHOffset is how far the content
      has been slid, in DEVICE px, always within [0, MaxHOffset]. FHScrollBar is the bottom
      bar; like the vertical one it is created the first time it is actually needed. }
    FScrollWidth: Integer;
    FHOffset: Integer;
    FHScrollBar: TTyScrollBar;
    FSyncingHScroll: Boolean;
    FScrollBarAutoHide: TTyScrollBarAutoHide;
    FMultiSelect: Boolean;
    FSelected: array of Boolean;
    FSelAnchor: Integer;
    FSorted: Boolean;
    FSuppressItemsChanged: Boolean;  // guard while we drive a reorder ourselves
    FExtendedSelect: Boolean;
    FOnSelectionChange: TTySelectionChangeEvent;
    FLockSelectionChange: Integer;   // >0 = report every change as programmatic
    { Nesting depth of a MOUSE/KEY handler. DoSelectionChange derives LCL's User flag from
      it, rather than threading a second argument through SelectItem / SetSelected /
      SelectAll -- SelectItem is public AND virtual, so widening it would break every
      descendant that overrides it (TTyValueListEditor does). }
    FUserAction: Integer;
    { #164: bumped by every announced selection change, so a key handler can tell whether it
      moved the selection -- which LCL's list box reports as a click. }
    FSelChanges: Cardinal;
    { #164: type-to-find's prefix and when it was last typed to; the button held on a row. }
    FFindPrefix: string;
    FFindTick: QWord;
    FDragSelecting: Boolean;
    procedure NavigateByKey(var Key: Word; Shift: TShiftState);
    { Put the caret on ATarget as a plain arrow key does: the selection in single mode, the
      selection (or, AExtend, the range from the anchor) in extended mode, the caret alone in
      the simple multi-select. }
    procedure MoveCaretTo(ATarget: Integer; AExtend: Boolean);
    procedure DragSelectTo(ARow: Integer);
    function GetItems: TStrings;
    procedure SetItems(const AValue: TStrings);
    procedure SetSorted(const AValue: Boolean);
    { Snapshot the currently-selected strings (single OR multi mode). }
    function SnapshotSelectedTexts: TStringList;
    { After the item list was reordered, re-mark exactly the items whose text
      was selected before the reorder. Keeps the SAME logical selection without
      firing OnChange (only positions shifted, not the selection set). }
    procedure ResyncSelectionFromTexts(ASelTexts: TStringList);
    { Fires when the underlying TStringList mutates (add/insert/delete). When
      Sorted is on, an insert can reorder indices, so re-pin the selection. }
    procedure ItemsChanged(Sender: TObject);
    procedure SetItemIndex(const AValue: Integer);
    { The TopIndex PROPERTY's writer: notes a value read from a form file, then goes through
      SetTopIndex like every other scroll. Internal scrolls call SetTopIndex directly, so
      they are never mistaken for the streamed value. }
    procedure WriteTopIndex(const AValue: Integer);
    function GetItemHeight: Integer;
    procedure SetItemHeight(const AValue: Integer);
    function MaxTopIndex: Integer;
    procedure EnsureSelectionVisible;
    procedure ScrollBarChange(Sender: TObject);
    procedure HScrollBarChange(Sender: TObject);
    procedure SetScrollWidth(const AValue: Integer);
    procedure SetScrollBarAutoHide(const AValue: TTyScrollBarAutoHide);
    { 把「指针在本控件身上」转发给两条内嵌条。见 MouseEnter。 }
    procedure NoteHostHover(AHovered: Boolean);
    { A bar's thickness in device px -- the same '--scrollbar-size' metric for both, so the
      horizontal one is as thick as the vertical one is wide on every theme and density. }
    function ScrollBarThickness: Integer;
    { The row area BEFORE horizontal scrolling: the padding off both sides and the VERTICAL
      bar's gutter off its own. RowContentBounds is this plus the offset and the extension
      to the content width; MaxHOffset needs it WITHOUT them, or the clamp would be reading
      a width that already has the very offset it is clamping folded into it. }
    procedure RowViewportBounds(AWidth, APPI: Integer; out ALeft, ARight: Integer);
    { How far the content can slide: the scaled ScrollWidth beyond one screenful, or 0 when
      the rows already fit. }
    function MaxHOffset: Integer;
    { Slide the content to AValue device px (clamped). }
    procedure SetHOffset(AValue: Integer);
    { Height available to ROWS: the box, less the horizontal bar's gutter when it shows. }
    function ViewportHeight: Integer;
    { How many WHOLE rows of AHeight px fit walking FORWARD from AStart / BACKWARD from
      AEnd. Two directions because they answer different questions: forward is "what is on
      screen now" (VisibleRows), backward is "how far can TopIndex go" (MaxTopIndex), and
      with per-row heights those stop being the same number. }
    function RowsFittingIn(AStart, AHeight: Integer): Integer;
    function RowsFittingBackIn(AEnd, AHeight: Integer): Integer;
    { Does the list reach ALimit device px? Sums only until it does, so a long list costs
      one screenful of RowHeight calls rather than one per item. }
    function ContentFillsHeight(ALimit, APPI: Integer): Boolean;
    procedure EnsureSelectedLen;
    function GetSelected(AIndex: Integer): Boolean;
    procedure SetSelected(AIndex: Integer; AValue: Boolean);
    procedure SetMultiSelect(AValue: Boolean);
    procedure DoChangeSel;
    { The one place a selection change is announced. Every mutator calls it; it decides the
      User flag from FUserAction and the lock. }
    procedure FireSelectionChanged;
    procedure ClearAllBits;
    function FSelAnchorOr(ADefault: Integer): Integer;
    procedure ApplyRangeSelection(ALo, AHi: Integer);
    { Items tells the box a row is about to go in / come out / all go, so the selection stays
      on the rows it was on, as a native list box's does (#123). }
    procedure RowInserting(AIndex: Integer);
    procedure RowDeleting(AIndex: Integer);
    procedure RowsClearing;
    function GetRowTag(AIndex: Integer): PtrInt;
    procedure SetRowTag(AIndex: Integer; AValue: PtrInt);
    { Items swapped two rows: their tags go with them. }
    procedure RowsExchanged(AIndex1, AIndex2: Integer);
    function GetCount: Integer;
    procedure SetCount(AValue: Integer);
    procedure SetColumns(AValue: Integer);
    procedure SetTabWidth(AValue: Integer);
    procedure SetOnDrawItem(const AValue: TTyDrawItemEvent);
    procedure SetOnMeasureItem(const AValue: TTyMeasureItemEvent);
    { Virtual mode: what OnData / OnDataObject say for row AIndex ('' / nil without a handler). }
    function DoGetData(AIndex: Integer): string;
    function DoGetDataObject(AIndex: Integer): TObject;
    { --- Columns ---------------------------------------------------------------------------
      With Columns > 0 the rows run top to bottom and then on into the next column, Columns of
      them side by side, and the list scrolls sideways a whole column at a time -- a Win32
      multi-column list box (LBS_MULTICOLUMN), which is what VCL's Columns is. TopIndex is then
      the first row of the leftmost column shown, so always a multiple of RowsPerColumn.
      Every row has the one height: as in Win32, OnMeasureItem is not asked in columns. }
    { How many whole rows one column holds (at least one). }
    function RowsPerColumn: Integer;
    { One column's width in device px, for a box AWidth wide: the row area split Columns ways. }
    function ColumnWidthPx(AWidth, APPI: Integer): Integer;
    { How many columns the rows fill. }
    function ColumnTotal: Integer;
    { The bottom bar, created the first time it is needed (the ScrollWidth and Columns cases). }
    procedure EnsureHScrollBar;
    { Owner draw: note a row for DrawItem, and hand the noted rows to it after the composite. }
    procedure QueueOwnerDraw(const ARect: TRect; AIndex: Integer; const AStyle: TTyStyleSet);
    procedure DispatchOwnerDraw(ACanvas: TCanvas; const AOrigin: TPoint; const AClip: TRect);
    { The state DrawItem is told for row AIndex, read from the box (selection, hover, caret). }
    function OwnerDrawStateOf(AIndex: Integer): TOwnerDrawState;
  protected
    { False = do not write Items into the .lfm, the switch TTyCustomComboBox has (FItemsStreamed
      there too). A subclass whose rows are BUILT rather than authored clears it:
      TTyCustomColorListBox, whose palette comes from Style and whose colours a TStrings in a form
      file cannot carry. READING an Items block is unaffected, so older .lfm files still load. }
    FItemsStreamed: Boolean;
    { #164: False = typing does not find a row, and dragging with the button down does not
      select. A list whose selection change is a pick -- TTyComboBox's drop-down -- or whose
      typing and dragging are its own -- TTyValueListEditor -- turns them off. }
    FTypeToFind: Boolean;
    FDragSelect: Boolean;
    function ItemsStored: Boolean;
    function GetStyleTypeKey: string; override;
    { 本控件画框用的样式 —— RenderTo 自己读它,贴边的内嵌条(ITyScrollBarFrameHost)也读它,
      所以两边画出来的框是同一份。Wayland 弹层上的方角处理就在这里面,条替它画的那一截框
      也跟着是方的。 }
    function ScrollBarFrameStyle: TTyStyleSet;
    { ITyScrollBarFrameHost:这两条是本控件自己的内嵌条(点它们焦点归本控件)。 }
    function EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    // Per-item content paint (default: the item text). A subclass overrides to draw a
    // swatch / glyph / checkbox before the text. ARowRect is the full row; AStyle the
    // resolved row style (GetItemStyleTypeKey) for the row's current state. Used by
    // TTyColorListBox etc.
    procedure PaintItemContent(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); virtual;
    { The theme typeKey ONE ROW resolves. Virtual because RenderTo -- not the subclass -- owns
      the row loop, so this is the only seam through which a descendant that is NOT a plain
      list of strings can stop rendering its rows as 'TyListItem'. TTyValueListEditor (a
      two-column property inspector) uses it; every subclass that really does draw one line of
      text per row keeps the shared key, which is why they can all be restyled at once. }
    function GetItemStyleTypeKey: string; virtual;
    { The state set ONE ROW resolves, after the base has decided active/hover/normal. The
      row loop lives in RenderTo, so this is the only seam through which a descendant can
      say something about an individual row's condition -- TTyCheckListBox adds tysDisabled
      for a row its ItemEnabled[] turns off, which is what makes such a row look disabled
      instead of merely refusing to toggle. Default: unchanged. }
    function ItemStatesFor(AIndex: Integer; ABaseStates: TTyStateSet): TTyStateSet; virtual;
    { THE HEIGHT OF ONE ROW, in LOGICAL px. Virtual, and the only per-row height there is:
      the row loop lives in RenderTo and every geometry function (ItemRect, RowAtY,
      VisibleRows, MaxTopIndex, the scrollbar range) reads rows through here, so this is the
      single seam a descendant needs to make a list whose rows are not all the same height.
      TTyComboPopupList overrides it to ask the owning combo's OnMeasureItem, which is what
      csOwnerDrawVariable means.

      Default: the box's one ItemHeight -- a class that does not override this is byte for
      byte the uniform-height list it was. AIndex may be out of range (the row walkers count
      past the end of a short list on purpose; see RowsFittingIn), so an override must
      answer for any index rather than assume Items[AIndex] exists. }
    function RowHeight(AIndex: Integer): Integer; virtual;
    { RowHeight in DEVICE px. The APPI form is what RenderTo uses (it is handed the scale);
      the other reads Font.PixelsPerInch, which is the same number outside a paint. }
    function ScaledRowHeightAt(AIndex, APPI: Integer): Integer;
    function ScaledRowHeight(AIndex: Integer): Integer;
    { DOES THIS CLASS'S ROW LAYOUT MIRROR? Answered per CLASS, not per instance, and the
      default answer is "whatever the form says" -- IsRightToLeft.

      A descendant OVERRIDES THIS TO FALSE when its own PaintItemContent computes an x
      coordinate that something else recomputes independently. This box has fifteen
      descendants; each slices ARowRect into its own slots, and mirroring the row underneath
      one whose hit test was written against the unmirrored row is precisely the failure this
      pass has spent itself removing (a shape claiming its whole bounding box, a tree reading
      x as a scroll offset, a picker selecting the month you did not click). TTyValueListEditor
      is the one that does: its splitter and expander triangles are hit-tested from
      ContentLeftDp/SplitXDp, a SECOND computation of the geometry PaintItemContent derives
      from ARowRect, and the two cannot both follow this flag until they are one computation.

      Everything else in the family is safe because it has no x-axis hit test at all -- which
      is a property worth re-checking, not assuming, before adding a descendant that does. }
    function RtlRowLayout: Boolean; virtual;
    { THE LEFT AND RIGHT EDGE OF A PAINTED ROW, in device px, client coordinates.

      One definition, because two things need it and they must not disagree: RenderTo draws
      every row between these, and TTyCheckListBox hit-tests its toggle column against them.
      What makes it load-bearing is the scrollbar gutter -- right-to-left it moves to the LEFT
      edge, so the row's LEADING edge is the one that gets inset, and a check box painted from
      one edge while the click was measured from the other lands a full bar's width out.
      ContentTopOffset is this function's y-axis sibling and exists for the same reason.

      AWidth is the width being painted into (RenderTo is handed a rect; the hit tests use
      ClientWidth), APPI the same scale RenderTo's painter uses. }
    procedure RowContentBounds(AWidth, APPI: Integer; out ALeft, ARight: Integer);
    // Row index at client device Y (or -1 if outside any item). For subclasses that
    // hit-test rows, e.g. TTyCheckListBox's checkbox column.
    function RowAtY(AY: Integer): Integer;
    { Fixed space above the scrolling rows, in device pixels, inside the style padding. }
    function HeaderHeightAt(APPI: Integer): Integer; virtual;
    procedure PaintHeader(P: TTyPainter; const ARect: TRect); virtual;
    function ContentTopOffset: Integer;
    { Re-pin the selected index WITHOUT firing OnChange — for a subclass that keeps the same
      logical selection across a structural rebuild (only positions shifted, selection set
      unchanged). Mirrors ResyncSelectionFromTexts' silent contract, but caller-driven. }
    procedure SetItemIndexSilent(const AIndex: Integer);
    { The same for one multi-select bit: a rebuild putting the selection back on the rows it
      was on (TTyValueListEditor, #124). No OnChange; ignored outside MultiSelect. }
    procedure SetSelectedSilent(AIndex: Integer; AValue: Boolean);
    { TopIndex setter — protected virtual so a subclass with an inline editor
      (TTyValueListEditor) can commit/close it before the list scrolls (all scroll paths —
      wheel, scrollbar, keyboard auto-scroll — funnel through here). }
    procedure SetTopIndex(const AValue: Integer); virtual;
    { Raise OnChange and OnSelectionChange. AUser is LCL's flag (stdctrls.pp:608
      DoSelectionChange). Virtual so a descendant can observe every selection change
      without claiming the app's event slot. }
    procedure DoSelectionChange(AUser: Boolean); virtual;
    procedure Paint; override;
    { The reading direction changed, so the scrollbar changed SIDES -- and the bar's Align is
      written by UpdateScrollBar, which LCL's own handling never re-runs (it invalidates,
      notifies the children and calls AdjustSize; none of those revisits an Align this control
      set by hand). Without this the bar keeps its old edge while the rows re-inset for the
      new one, i.e. a gutter on one side and a bar on the other. Same defect and same fix as
      TTyRadioGroup.CMBiDiModeChanged. }
    procedure CMBiDiModeChanged(var Message: TLMessage); message CM_BIDIMODECHANGED;
    { Applies an ItemIndex / TopIndex that was read before its Items. }
    procedure Loaded; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    { 指针进/出本控件 = 内嵌滚动条显示 / 开始倒计时。规则见
      docs/controls/scrollbar.md §7。 }
    procedure MouseEnter; override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    { #164: the tilt wheel scrolls sideways, as Shift+wheel does. }
    function DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure Resize; override;
    procedure UpdateScrollBar;
    { How far the rows have been slid sideways, in DEVICE px. Protected because it is
      runtime view state, never something a .lfm should carry (ScrollWidth is the streamed
      half); a subclass that hit-tests an x coordinate needs it, and so do the tests. }
    property HScrollOffset: Integer read FHOffset write SetHOffset;
  protected
    { #114: what AutoSize asks for -- see the body. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { #123: whether row AIndex can be selected at all, and the row the keyboard focus lands
      on when it is sent to ATarget. Every multi-select path asks them -- the arrow keys, a
      Shift range, SelectRange, SelectAll, Selected[] -- so a descendant with rows that are
      not items (TTyOfficeListBox's group headers) says so once. Defaults: every row, and
      ATarget itself; -1 from FocusTarget means there is nowhere to go. }
    function RowSelectable(AIndex: Integer): Boolean; virtual;
    function FocusTarget(ATarget: Integer): Integer; virtual;
    { The selectable row nearest ATarget in the direction the caret is travelling (from
      ItemIndex towards ATarget), turning back at the end of the list; -1 when no row is
      selectable. For a FocusTarget whose rows are not all selectable. }
    function NearestSelectable(ATarget: Integer): Integer;
    { The first selectable row at or after ATarget, else the last one before it; -1 when no
      row is selectable. What ItemIndex lands on when code points it at a row that cannot be
      selected (a header): the group under it, whichever way the selection was. }
    function SelectableFrom(ATarget: Integer): Integer;
    { One word per row that belongs to the CONTROL -- Items.Objects[] is the application's.
      It goes with its row through everything Items can do to the rows: an insert or a delete
      above it, Exchange, Move, a sort (Sorted, Sort, CustomSort). A row added by Add, Insert or
      Assign, or after Clear, has 0. TTyCheckListBox keeps its header flag here. }
    property RowTag[AIndex: Integer]: PtrInt read GetRowTag write SetRowTag;
    { --- the parts of one row ----------------------------------------------------------
      RenderTo fills a row's background and calls PaintItemContent, which is these three in
      turn: PaintItemChrome paints what the box keeps for itself even when the row is
      owner-drawn (TTyCheckListBox: the check box, a header's band) and returns the rect left
      for the rest; ItemContentStyle is the style the rest is drawn in; PaintItemDefault draws
      it. In an owner-draw Style with a handler the last step is DrawItem instead, run after
      the composite. A descendant overrides the step it changes; one that overrides
      PaintItemContent itself keeps its rows out of owner draw. }
    function PaintItemChrome(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet): TRect; virtual;
    function ItemContentStyle(AIndex: Integer; const AStyle: TTyStyleSet): TTyStyleSet; virtual;
    procedure PaintItemDefault(P: TTyPainter; const ARect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); virtual;
    { One line of item text in ARect, leading-aligned, its tab characters set at the TabWidth
      stops (counted from ARect's leading edge). Without TabWidth the text is drawn as it is. }
    procedure DrawItemText(P: TTyPainter; const ARect: TRect; const AText: string;
      const AStyle: TTyStyleSet);
    { The rect PaintItemContent is handed for row AIndex, in client coordinates: the row
      between the content bounds, or its cell with Columns. }
    function ItemContentRect(AIndex: Integer): TRect;
    { Whether the rows go to DrawItem: an owner-draw Style and an OnDrawItem. A descendant
      that overrides DrawItem to draw without the event answers True here too. }
    function OwnerDrawsItems: Boolean; virtual;
    { Paint one owner-drawn row: OnDrawItem, or DefaultDrawItem without one. LCL's DrawItem
      (stdctrls.pp:604) with the canvas as a parameter. }
    procedure DrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState); virtual;
    { False = this list has no virtual mode: lbVirtual and lbVirtualOwnerDraw set on it act as
      lbStandard and lbOwnerDrawFixed. For a list whose rows carry state of their own in Items
      (TTyCheckListBox's checks) or whose Items are what it chooses among (TTyDBListBox). }
    function AllowsVirtualStyle: Boolean; virtual;
    { Style's writer, virtual as LCL's is (stdctrls.pp:603). }
    procedure SetStyle(AValue: TTyListBoxStyle); virtual;
    { Style is lbVirtual or lbVirtualOwnerDraw. }
    function IsVirtual: Boolean;
  public
    { Whether ItemHeight was set, or follows the theme's --item-height; and the way back to the
      theme. For a host that pins the height and later lets it go -- the combo box's ItemHeight
      set back to 0 (#120). }
    function ItemHeightIsExplicit: Boolean;
    procedure FollowThemeItemHeight;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SelectItem(AIndex: Integer); virtual;
    function VisibleRows: Integer;
    // Public helper for headless keyboard tests
    procedure SimulateKeyDown(AKey: Word);
    function SelCount: Integer;
    procedure ClearSelection;
    procedure SelectAll;
    { The control-level list surface every LCL list control has and this one did not, so
      list code ported from Lazarus failed to compile on the method name -- `Lb.Clear`,
      `Lb.AddItem(s, obj)`, `Lb.Count`. Going through Items works, but only once you know
      to; and Clear in particular is not the same call, because emptying the list has to
      reset ItemIndex and the multi-select bitmap too. }
    procedure Clear;
    procedure AddItem(const AItem: string; AnObject: TObject);
    { Row geometry, published as the paint sees it. ItemRect is the device-px rect row
      AIndex is painted in (empty when the row is scrolled out of view), GetIndexAtY the
      inverse. Both route through the same RowAtY/ScaledItemHeight the painter uses, so a
      caller placing an editor or a popup over a row lands where the row actually is.
      With Columns, ItemRect is the row's cell and GetIndexAtY cannot tell the columns apart:
      GetIndexAtXY can. }
    function ItemRect(AIndex: Integer): TRect;
    function GetIndexAtY(AY: Integer): Integer;
    { The row at client point (X, Y), or -1. LCL's GetIndexAtXY. }
    function GetIndexAtXY(X, Y: Integer): Integer;
    { The row at APos, VCL's and LCL's ItemAtPos: -1 off every row, except that with
      AExisting False a point inside the box but past the last row answers Count. }
    function ItemAtPos(const APos: TPoint; AExisting: Boolean): Integer;
    { How tall row Index is (lbOwnerDrawVariable): asks OnMeasureItem. LCL's MeasureItem
      (stdctrls.pp:627), virtual for a descendant that measures without the event. }
    procedure MeasureItem(Index: Integer; var TheHeight: Integer); virtual;
    { Paint row Index as the box would have, into ARect of ACanvas -- for an OnDrawItem that
      adds to the default row instead of replacing it. Without odBackgroundPainted in AState
      the row's background is painted first; the rest of AState picks the look (odSelected the
      selected row's, odHotLight the hovered one's). }
    procedure DefaultDrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    { How many rows there are. Read it always; WRITE it only in virtual mode (lbVirtual,
      lbVirtualOwnerDraw), where it is the row count OnData serves -- a million rows cost no
      strings until they are painted. Writing it in another Style raises EListError, as VCL's
      does: there the rows are Items. }
    property Count: Integer read GetCount write SetCount;
    { Delete every selected row (multi-select aware, back-to-front so the indices behind
      the cursor stay valid) and return the number removed. }
    function DeleteSelected: Integer;
    { Select the inclusive range [ALow..AHigh]. No-op when not MultiSelect, because a
      single-select box cannot hold a range and silently selecting only one end would be
      worse than doing nothing. }
    procedure SelectRange(ALow, AHigh: Integer; ASelected: Boolean);
    { The selected rows' text, newline-joined -- what a "copy the selection" command wants. }
    function GetSelectedText: string;
    { Bracket a bulk programmatic update so every OnSelectionChange inside it reports
      AUser = False, however the change was produced. LCL: stdctrls.pp:625/:631, bodies at
      customlistbox.inc:708-716 -- note the lock DEMOTES the flag, it does not suppress the
      event, so a handler that only cares about user edits stays correct while one that
      mirrors the selection still sees every move. Reference-counted; pair them. }
    procedure LockSelectionChange;
    procedure UnlockSelectionChange;
    { The backing store behind Items. Items is typed TStrings, as LCL types it, which is
      what lets `LB.Items := AnyTStrings` compile -- but it also hides the TStringList
      members, and one of them is load-bearing for anyone who wants to be told when the
      list itself mutates: OnChange. Same object as Items; never free it, never swap it. }
    property ItemsList: TStringList read FItems;
    property Selected[AIndex: Integer]: Boolean read GetSelected write SetSelected;
  public
    { When True, the box surface is painted with SQUARE corners (frame radius forced to 0). The
      ComboBox dropdown sets this on Wayland, where the popup window can't be shape-masked, so a
      square paint matches the square window. Default False — embedded listboxes keep their radius. }
    ForceSquareSurface: Boolean;
    property TabStop default True;
    { Typed TStrings, as LCL types it (stdctrls.pp:435/:647). It was TStringList, which made
      `LB.Items := Memo.Lines` -- the everyday population idiom -- a compile error, because
      the ABSTRACT base is what every other TStrings source is. The backing store is still a
      TStringList (Sorted rides on it); assigning any TStrings copies into it. }
    property Items: TStrings read GetItems write SetItems stored ItemsStored;
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    { With MultiSelect on, WHICH multi-select discipline the mouse follows. True (LCL's
      default, stdctrls.pp:642) is the extended one: a plain click replaces the selection,
      Ctrl toggles one row, Shift takes a range. False is simple multi-select -- every plain
      click toggles that row and nothing else, no modifier needed, which is the only usable
      discipline on a touch screen or a kiosk. It governs the MOUSE; arrow-key navigation is
      the same in both, as it is on the platforms LCL wraps. }
    property ExtendedSelect: Boolean read FExtendedSelect write FExtendedSelect default True;
    { When True, Items are kept in ascending (case-insensitive) order. The
      previously-selected item(s) stay selected, tracked by their text and
      re-pinned to their new indices after each reorder. }
    property Sorted: Boolean read FSorted write SetSorted default False;
    { Unset it follows --item-height (24 classic / 38 modern); set it pins and is streamed. }
    property ItemHeight: Integer read GetItemHeight write SetItemHeight stored FItemHeightExplicit;
    { THE WIDTH OF ONE ROW'S CONTENT, in logical px. 0 (the default, and LCL's) means the
      rows are exactly as wide as the box and there is nothing to scroll; a value WIDER than
      the box gives the list a horizontal bar along the bottom and lets the part of a row
      that does not fit be scrolled into view. Below the box's own width it is inert -- a
      row is never narrower than the box it is painted in.

      LCL: stdctrls.pp:676 / :721, where it is the Win32 LB_SETHORIZONTALEXTENT the widgetset
      forwards. It is a NUMBER YOU SET, not a measurement: neither LCL nor this box walks the
      items to find the longest one, because the strings are the application's and only the
      application knows how it draws them (a row with a swatch or a glyph is wider than its
      text). An app that wants auto-fit measures its own widest row and assigns it here. }
    property ScrollWidth: Integer read FScrollWidth write SetScrollWidth default 0;
    { 这个列表的两条滚动条要不要在没人用的时候淡出。转发给内嵌条，
      语义见 TTyScrollBar.AutoHide。 }
    property ScrollBarAutoHide: TTyScrollBarAutoHide
      read FScrollBarAutoHide write SetScrollBarAutoHide default sbahDefault;
    property TopIndex: Integer read FTopIndex write WriteTopIndex default 0;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { LCL's name and shape for the same notification (stdctrls.pp:668). Fires alongside
      OnChange, never instead of it, so nothing that already listens has to move. }
    property OnSelectionChange: TTySelectionChangeEvent
      read FOnSelectionChange write FOnSelectionChange;
    { How the rows are drawn and where they come from; see TTyListBoxStyle. Entering a
      virtual style empties Items and turns Sorted off (the rows are the application's, in
      its order), as VCL's does; assigning Items in one goes back to lbStandard /
      lbOwnerDrawFixed. }
    property Style: TTyListBoxStyle read FStyle write SetStyle default lbStandard;
    { 0 = one column. N > 0 = the rows flow top to bottom into N columns that share the
      width, and the list scrolls sideways by whole columns (VCL's Columns, a Win32
      multi-column list). In columns the arrow keys Left / Right step a column, the wheel
      scrolls a column, ScrollWidth is not used, and every row is ItemHeight tall. }
    property Columns: Integer read FColumns write SetColumns default 0;
    { The distance between tab stops in item text, in quarters of the font's average
      character width -- VCL's TabWidth, and the unit Win32's list box sets its stops in, so a
      value carried over from a .dfm lands where it did. 0 = no tab stops (a tab is drawn as
      the font draws it). The stops follow the font, so they keep their place in every skin
      and at every scale. }
    property TabWidth: Integer read FTabWidth write SetTabWidth default 0;
    property OnDrawItem: TTyDrawItemEvent read FOnDrawItem write SetOnDrawItem;
    property OnMeasureItem: TTyMeasureItemEvent read FOnMeasureItem write SetOnMeasureItem;
    property OnData: TTyListBoxDataEvent read FOnData write FOnData;
    property OnDataObject: TTyListBoxDataObjectEvent read FOnDataObject write FOnDataObject;
    { Type-to-find in virtual mode: called with the typed prefix, answers the row to select
      or -1. Without it a virtual list does no type-to-find -- it would otherwise have to ask
      OnData for every row. }
    property OnDataFind: TTyListBoxDataFindEvent read FOnDataFind write FOnDataFind;
  end;

  { TTyListBox publishes TTyCustomListBox's properties; everything lives in TTyCustomListBox. }
  TTyListBox = class(TTyCustomListBox)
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
    property Style;
    property Items;
    property ItemIndex;
    property MultiSelect;
    property ExtendedSelect;
    property Sorted;
    property ItemHeight;
    property ScrollWidth;
    property ScrollBarAutoHide;
    property TopIndex;
    property Columns;
    property TabWidth;
    property OnChange;
    property OnSelectionChange;
    property OnDrawItem;
    property OnMeasureItem;
    property OnData;
    property OnDataObject;
    property OnDataFind;
    property Align;
    property Anchors;
  end;

implementation

uses
  LazUTF8, LCLIntf;

function IfThenIdx(ACond: Boolean; ATrue, AFalse: Integer): Integer;
begin if ACond then Result := ATrue else Result := AFalse; end;

type
  { Items' own class: TStringList's change notification says only THAT the list changed, so
    an insert or a delete could not move the selection with the rows (#123). }
  TTyListBoxItems = class(TStringList)
  private
    FBox: TTyCustomListBox;
    FExchanged: Boolean;   // ExchangeItems ran inside Exchange (see Exchange)
    procedure RefuseVirtual;
  protected
    { VIRTUAL MODE reads through here. In lbVirtual / lbVirtualOwnerDraw Items is a view of
      the application's rows: Count is the box's Count, a row's text is OnData's answer and its
      object OnDataObject's. So every reader -- the box itself, a descendant painting
      Items[AIndex], the selection text -- works unchanged, and a row's string exists only for
      as long as someone is reading it. The stored list stays empty underneath; a change to
      it is refused, because the rows are not the box's to change (Clear is Count := 0). }
    function Get(Index: Integer): string; override;
    function GetCount: Integer; override;
    function GetObject(Index: Integer): TObject; override;
    procedure Put(Index: Integer; const S: string); override;
    procedure PutObject(Index: Integer; AObject: TObject); override;
    procedure InsertItem(Index: Integer; const S: string; O: TObject); override;
    { The swap a sort makes (QuickSort calls it when it is overridden): the box's row tags
      are swapped with the rows. }
    procedure ExchangeItems(Index1, Index2: Integer); override;
  public
    constructor Create(ABox: TTyCustomListBox);
    procedure Delete(Index: Integer); override;
    procedure Clear; override;
    procedure Exchange(Index1, Index2: Integer); override;
    { TStrings.Move is a delete and an insert: the row's tag is carried across them. }
    procedure Move(CurIndex, NewIndex: Integer); override;
    { In virtual mode a row is found by the application, as VCL's TListBoxStrings.IndexOf
      finds it (DoFindData): OnDataFind, or -1 without one -- never a walk asking OnData for
      every row. }
    function IndexOf(const S: string): Integer; override;
  end;

constructor TTyListBoxItems.Create(ABox: TTyCustomListBox);
begin
  inherited Create;
  FBox := ABox;
end;

procedure TTyListBoxItems.RefuseVirtual;
begin
  raise EListError.Create(FBox.Name + ': a virtual list box (Style lbVirtual or ' +
    'lbVirtualOwnerDraw) has no Items to change -- its rows come from OnData; set Count.');
end;

function TTyListBoxItems.Get(Index: Integer): string;
begin
  if FBox.IsVirtual and (Index >= 0) and (Index < FBox.FVirtualCount) then
    Result := FBox.DoGetData(Index)
  else
    Result := inherited Get(Index);
end;

function TTyListBoxItems.GetCount: Integer;
begin
  if FBox.IsVirtual then
    Result := FBox.FVirtualCount
  else
    Result := inherited GetCount;
end;

function TTyListBoxItems.GetObject(Index: Integer): TObject;
begin
  if FBox.IsVirtual and (Index >= 0) and (Index < FBox.FVirtualCount) then
    Result := FBox.DoGetDataObject(Index)
  else
    Result := inherited GetObject(Index);
end;

procedure TTyListBoxItems.Put(Index: Integer; const S: string);
begin
  if FBox.IsVirtual then RefuseVirtual;
  inherited Put(Index, S);
end;

procedure TTyListBoxItems.PutObject(Index: Integer; AObject: TObject);
begin
  if FBox.IsVirtual then RefuseVirtual;
  inherited PutObject(Index, AObject);
end;

procedure TTyListBoxItems.InsertItem(Index: Integer; const S: string; O: TObject);
begin
  if FBox.IsVirtual then RefuseVirtual;
  FBox.RowInserting(Index);
  inherited InsertItem(Index, S, O);
end;

procedure TTyListBoxItems.Delete(Index: Integer);
begin
  if FBox.IsVirtual then RefuseVirtual;
  if (Index >= 0) and (Index < Count) then
    FBox.RowDeleting(Index);
  inherited Delete(Index);
end;

procedure TTyListBoxItems.Clear;
begin
  if FBox.IsVirtual then
  begin
    FBox.SetCount(0);
    Exit;
  end;
  if Count > 0 then
    FBox.RowsClearing;
  inherited Clear;
end;

procedure TTyListBoxItems.Exchange(Index1, Index2: Integer);
begin
  if FBox.IsVirtual then RefuseVirtual;
  { FPC 3.2's Exchange swaps through the private ExchangeItemsInt, not ExchangeItems; a
    version that goes through ExchangeItems has swapped the tags already. }
  FExchanged := False;
  inherited Exchange(Index1, Index2);
  if not FExchanged then FBox.RowsExchanged(Index1, Index2);
end;

procedure TTyListBoxItems.ExchangeItems(Index1, Index2: Integer);
begin
  FExchanged := True;
  FBox.RowsExchanged(Index1, Index2);
  inherited ExchangeItems(Index1, Index2);
end;

procedure TTyListBoxItems.Move(CurIndex, NewIndex: Integer);
var
  tag: PtrInt;
begin
  if FBox.IsVirtual then RefuseVirtual;
  tag := FBox.GetRowTag(CurIndex);
  inherited Move(CurIndex, NewIndex);
  if (tag <> 0) and (NewIndex >= 0) and (NewIndex < Count) then FBox.SetRowTag(NewIndex, tag);
end;

function TTyListBoxItems.IndexOf(const S: string): Integer;
begin
  if not FBox.IsVirtual then Exit(inherited IndexOf(S));
  Result := -1;
  if Assigned(FBox.FOnDataFind) then
  begin
    Result := FBox.FOnDataFind(FBox, S);
    if (Result < 0) or (Result >= FBox.FVirtualCount) then Result := -1;
  end;
end;

{ TTyCustomListBox }

constructor TTyCustomListBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TTyListBoxItems.Create(Self);
  FItems.OnChange := @ItemsChanged;
  FItemsStreamed := True;   // a plain list's Items IS the persisted row set
  FSorted := False;
  FSuppressItemsChanged := False;
  FItemIndex := -1;
  FItemHeight := 24;              { fallback; unused while FItemHeightExplicit=False }
  FItemHeightExplicit := False;   { follow --item-height (density-aware) until set }
  FTopIndex := 0;
  FHoverRow := -1;
  FScrollBar := nil;
  FSyncingScroll := False;
  FScrollWidth := 0;              { no horizontal scrolling until a host sets an extent }
  FHOffset := 0;
  FHScrollBar := nil;
  FSyncingHScroll := False;
  FScrollBarAutoHide := sbahDefault;   { 与 published 的 default 一致 }
  FSelAnchor := -1;
  FExtendedSelect := True;        { LCL's default discipline }
  FLockSelectionChange := 0;
  FUserAction := 0;
  FTypeToFind := True;
  FDragSelect := True;
  FStyle := lbStandard;           { the published defaults }
  FColumns := 0;
  FTabWidth := 0;
  FVirtualCount := 0;
  TabStop := True;
  Width := 160;
  Height := 120;
end;

procedure TTyCustomListBox.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
begin
  { No natural size, as LCL's own has none: 0 x 0 keeps the bounds, where TWinControl would
    otherwise size the control to its internal scroll bars or editor. }
  PreferredWidth := 0;
  PreferredHeight := 0;
end;

destructor TTyCustomListBox.Destroy;
begin
  FItems.Free;
  // FScrollBar is owned by Self (via Create(Self)) so it is freed by TComponent
  inherited Destroy;
end;

function TTyCustomListBox.GetStyleTypeKey: string;
begin
  Result := 'TyListBox';
end;

function TTyCustomListBox.GetItemStyleTypeKey: string;
begin
  Result := 'TyListItem';
end;

function TTyCustomListBox.ItemStatesFor(AIndex: Integer; ABaseStates: TTyStateSet): TTyStateSet;
begin
  Result := ABaseStates;
end;

function TTyCustomListBox.GetItems: TStrings;
begin
  Result := FItems;
end;

procedure TTyCustomListBox.SetItems(const AValue: TStrings);
var
  wasIndex: Integer;
begin
  { Rows handed over as Items are not virtual rows: back to the non-virtual twin of the
    Style, as VCL's SetItems does, and the assignment below fills the list. }
  if FStyle = lbVirtual then SetStyle(lbStandard)
  else if FStyle = lbVirtualOwnerDraw then SetStyle(lbOwnerDrawFixed);
  wasIndex := FItemIndex;
  // Drive the assignment ourselves; suppress the per-mutation ItemsChanged hook
  // so we do the clamping/selection bookkeeping exactly once below.
  FSuppressItemsChanged := True;
  try
    FItems.Assign(AValue);
    // TStringList.Assign copies the source's Sorted flag, which would silently
    // drop our Sorted state. Re-apply it so an externally-set list stays sorted.
    if FItems.Sorted <> FSorted then
      FItems.Sorted := FSorted;
  finally
    FSuppressItemsChanged := False;
  end;
  // Clamp TopIndex in case list shrank
  if FTopIndex > MaxTopIndex then
    FTopIndex := MaxTopIndex;
  { Assign clears first, and the selection goes with the rows it was on (#123), as LCL's. }
  if (wasIndex >= 0) and (FItemIndex < 0) then
    FireSelectionChanged;
  SetLength(FSelected, FItems.Count);
  UpdateScrollBar;
  Invalidate;
end;

procedure TTyCustomListBox.SetSorted(const AValue: Boolean);
var
  SelTexts: TStringList;
begin
  if FSorted = AValue then Exit;
  { A virtual list's rows are the application's, in its order: there is nothing here to sort
    (VCL's SetSorted exits the same way). Entering a virtual Style turns Sorted off. }
  if AValue and IsVirtual then Exit;
  FSorted := AValue;
  // Snapshot the selected item text(s) BEFORE the reorder so we can re-pin the
  // SAME logical selection afterwards (indices shift, the selection set does not).
  SelTexts := SnapshotSelectedTexts;
  try
    // TStringList natively supports Sorted: setting it sorts in place (ascending,
    // case-insensitive) and keeps subsequent Adds sorted. Suppress our OnChange
    // hook while we flip it; we re-pin the selection explicitly below.
    FSuppressItemsChanged := True;
    try
      FItems.Sorted := FSorted;
    finally
      FSuppressItemsChanged := False;
    end;
    ResyncSelectionFromTexts(SelTexts);
  finally
    SelTexts.Free;
  end;
  UpdateScrollBar;
  Invalidate;
end;

function TTyCustomListBox.SnapshotSelectedTexts: TStringList;
var
  i: Integer;
begin
  Result := TStringList.Create;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    for i := 0 to High(FSelected) do
      if FSelected[i] and (i < FItems.Count) then
        Result.Add(FItems[i]);
  end
  else if (FItemIndex >= 0) and (FItemIndex < FItems.Count) then
    Result.Add(FItems[FItemIndex]);
end;

procedure TTyCustomListBox.ResyncSelectionFromTexts(ASelTexts: TStringList);
var
  i, Idx: Integer;
begin
  // Re-mark exactly the items whose text was selected before the reorder. The
  // selection set is logically unchanged (only positions moved) so we do NOT
  // fire OnChange here.
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    for i := 0 to High(FSelected) do FSelected[i] := False;
    for i := 0 to ASelTexts.Count - 1 do
    begin
      Idx := FItems.IndexOf(ASelTexts[i]);
      if (Idx >= 0) and (Idx < Length(FSelected)) then
        FSelected[Idx] := True;
    end;
  end
  else
  begin
    if ASelTexts.Count = 0 then Exit;        // nothing was selected
    Idx := FItems.IndexOf(ASelTexts[0]);
    if Idx >= 0 then
      FItemIndex := Idx
    else
      FItemIndex := -1;                       // selected text no longer present
  end;
end;

procedure TTyCustomListBox.ItemsChanged(Sender: TObject);
var
  SelTexts: TStringList;
begin
  if FSuppressItemsChanged then Exit;
  // Keep the FSelected bit-array length in step with the item count.
  EnsureSelectedLen;
  // When Sorted is on, an Add can land anywhere (reordering indices). Re-pin the
  // existing selection to its text so it survives the shift. We can only do this
  // meaningfully when the selected text(s) still resolve; capturing here would be
  // post-reorder, so this primarily guards direct external mutation. The dominant
  // reorder path (SetSorted) snapshots before flipping and re-pins explicitly.
  if FSorted then
  begin
    SelTexts := SnapshotSelectedTexts;
    try
      ResyncSelectionFromTexts(SelTexts);
    finally
      SelTexts.Free;
    end;
  end;
  // Clamp stale indices if the list shrank.
  if FItemIndex >= FItems.Count then FItemIndex := -1;
  if FTopIndex > MaxTopIndex then FTopIndex := MaxTopIndex;
  Invalidate;
end;

procedure TTyCustomListBox.SetItemIndex(const AValue: Integer);
var
  v: Integer;
begin
  { A form file can hold ItemIndex ahead of Items: a third party's TTyCustomListBox publishes
    in whatever order it likes (the library's own list boxes publish Items first). Read then,
    the index points past an empty list and would land on -1, losing the saved row. So it
    waits, and Loaded applies it against the items that streamed in after it -- the way a
    radio group and a tab strip hold theirs (LCL's TRadioGroup: FReading). }
  if csLoading in ComponentState then
  begin
    if AValue >= FItems.Count then
    begin
      FStreamedItemIndex := AValue;
      FItemIndexWaits := True;
      Exit;
    end;
    FItemIndexWaits := False;   // a value that could be applied replaces a waiting one
  end;
  { Code pointing ItemIndex at a row that cannot be selected (a header) gets the first item
    under it -- the group it heads -- wherever the selection was; the keys, which go through
    SelectItem directly, keep going the way they travel. No item at all: nothing changes. }
  v := AValue;
  if (v >= 0) and (v < FItems.Count) and not RowSelectable(v) then
  begin
    v := SelectableFrom(v);
    if v < 0 then Exit;
  end;
  SelectItem(v);
end;

procedure TTyCustomListBox.WriteTopIndex(const AValue: Integer);
begin
  { The same for TopIndex, which clamps against the rows there are: ahead of Items it would
    clamp to 0. Noted even when it does apply, because a waiting ItemIndex applied in Loaded
    scrolls its row into view, and the saved TopIndex has to win over that, as it does when
    the items come first (ItemIndex scrolls, then TopIndex is read). }
  if csLoading in ComponentState then
  begin
    FStreamedTopIndex := AValue;
    FTopIndexStreamed := True;
    FTopIndexWaits := AValue > MaxTopIndex;
    if FTopIndexWaits then Exit;
  end;
  SetTopIndex(AValue);
end;

procedure TTyCustomListBox.Loaded;
begin
  inherited Loaded;
  if not (FItemIndexWaits or FTopIndexWaits) then
  begin
    FTopIndexStreamed := False;
    Exit;
  end;
  { Silently: reading a form is not a selection change, and a handler would run before the
    form is whole. The order is the one the library's own list boxes stream in. }
  if FItemIndexWaits then
  begin
    SetItemIndexSilent(FStreamedItemIndex);
    EnsureSelectionVisible;
  end;
  if FTopIndexStreamed then
    SetTopIndex(FStreamedTopIndex);
  FItemIndexWaits := False;
  FTopIndexWaits := False;
  FTopIndexStreamed := False;
  UpdateScrollBar;
  Invalidate;
end;

{ Effective row height: an explicit ItemHeight wins; otherwise follow --item-height,
  which the density pack raises for modern. Resolved live so a density toggle re-heights
  the rows on the next layout. }
function TTyCustomListBox.GetItemHeight: Integer;
begin
  if FItemHeightExplicit then
    Result := FItemHeight
  else
    Result := ActiveController.Metric('--item-height', 24);
end;

function TTyCustomListBox.ItemHeightIsExplicit: Boolean;
begin
  Result := FItemHeightExplicit;
end;

procedure TTyCustomListBox.FollowThemeItemHeight;
begin
  if not FItemHeightExplicit then Exit;
  FItemHeightExplicit := False;
  UpdateScrollBar;
  Invalidate;
end;

procedure TTyCustomListBox.SetItemHeight(const AValue: Integer);
begin
  { #164: 0 is the default height, as LCL's -- it gave 1 px rows; a negative one is refused. }
  if AValue < 0 then Exit;
  if AValue = 0 then
  begin
    FollowThemeItemHeight;
    Exit;
  end;
  FItemHeightExplicit := True;   { host pinned it, even at the fallback value }
  if FItemHeight = AValue then Exit;
  FItemHeight := AValue;
  UpdateScrollBar;
  Invalidate;
end;

function TTyCustomListBox.MaxTopIndex: Integer;
begin
  { The furthest TopIndex that still fills the box, counted from the LAST row backwards.
    With one height for every row this is Count - VisibleRows and always was; with per-row
    heights the two stop agreeing, because the rows at the end of the list need not be the
    same size as the ones under the cursor -- and it is the ones at the end that decide how
    far down the list can go. }
  if FColumns > 0 then
  begin
    { In columns: the first row of the column that leaves the last Columns of them showing. }
    Result := (ColumnTotal - FColumns) * RowsPerColumn;
    if Result < 0 then Result := 0;
    Exit;
  end;
  Result := FItems.Count - RowsFittingBackIn(FItems.Count - 1, ViewportHeight);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomListBox.SetTopIndex(const AValue: Integer);
var
  Clamped, rpc: Integer;
begin
  Clamped := AValue;
  if Clamped < 0 then Clamped := 0;
  if Clamped > MaxTopIndex then Clamped := MaxTopIndex;
  if FColumns > 0 then
  begin
    { A column is scrolled in whole: the top row is always a column's first. }
    rpc := RowsPerColumn;
    Clamped := (Clamped div rpc) * rpc;
  end;
  if FTopIndex = Clamped then Exit;
  FTopIndex := Clamped;
  // Sync scrollbar position (guard reentrancy)
  if (FColumns > 0) and (not FSyncingHScroll) and (FHScrollBar <> nil) and FHScrollBar.Visible then
  begin
    FSyncingHScroll := True;
    try
      FHScrollBar.Position := FTopIndex div RowsPerColumn;
    finally
      FSyncingHScroll := False;
    end;
  end;
  if (not FSyncingScroll) and (FScrollBar <> nil) and FScrollBar.Visible then
  begin
    FSyncingScroll := True;
    try
      FScrollBar.Position := FTopIndex;
    finally
      FSyncingScroll := False;
    end;
  end;
  Invalidate;
end;

function TTyCustomListBox.RowHeight(AIndex: Integer): Integer;
var
  h: Integer;
begin
  Result := GetItemHeight;
  { lbOwnerDrawVariable: the row's own height, from MeasureItem -- asked only for a row that
    exists (the walkers count past the end on purpose, at the one height) and never in
    columns, which share one height as Win32's do. Not cached: see the combo box's
    MeasureRowHeight, which made the same call for the same reasons. }
  if (FStyle = lbOwnerDrawVariable) and (FColumns = 0)
     and (AIndex >= 0) and (AIndex < FItems.Count) then
  begin
    h := Result;
    MeasureItem(AIndex, h);
    if h > 0 then Result := h;   // 0 is not a row; keep the seed
  end;
end;

procedure TTyCustomListBox.MeasureItem(Index: Integer; var TheHeight: Integer);
begin
  if Assigned(FOnMeasureItem) then FOnMeasureItem(Self, Index, TheHeight);
end;

function TTyCustomListBox.ScaledRowHeightAt(AIndex, APPI: Integer): Integer;
begin
  Result := MulDiv(RowHeight(AIndex), APPI, 96);
  { A row of zero px would make every walker below spin forever, so the floor is not
    defensive tidiness -- it is what stops a host answering 0 from OnMeasureItem hanging
    the paint. }
  if Result < 1 then Result := 1;
end;

function TTyCustomListBox.ScaledRowHeight(AIndex: Integer): Integer;
begin
  Result := ScaledRowHeightAt(AIndex, Font.PixelsPerInch);
end;

function TTyCustomListBox.ViewportHeight: Integer;
var
  S: TTyStyleSet;
  PPI: Integer;
begin
  // Use Height rather than ClientHeight so the result is testable headlessly
  // (in headless LCL without a native handle, ClientHeight can lag behind SetBounds).
  // For this borderless control Height = ClientHeight at runtime.
  Result := Height;
  { The horizontal bar's gutter is the one thing that DOES come off it: the bar is a real
    child window along the bottom, so a row counted into that band would be painted behind
    it. This is the vertical half of the gutter rule -- RowContentBounds is the other. }
  if (FHScrollBar <> nil) and FHScrollBar.Visible then
    Dec(Result, ScrollBarThickness);
  { The theme's vertical padding comes off it too: RenderTo lays rows into the
    padding-inset content area, so a viewport measured to the control edge counts rows
    the paint has nowhere to put -- scrolled to the bottom, the last row straddled the
    content edge and was clipped in the bottom padding band. Each side scaled
    SEPARATELY, the same per-side rounding RenderTo's P.Scale applies. }
  S := CurrentStyle;
  PPI := Font.PixelsPerInch;
  Dec(Result, MulDiv(S.Padding.Top, PPI, 96) + MulDiv(S.Padding.Bottom, PPI, 96)
    + HeaderHeightAt(PPI));
  if Result < 1 then Result := 1;
end;

function TTyCustomListBox.RowsFittingIn(AStart, AHeight: Integer): Integer;
var
  y, i: Integer;
begin
  { Counts ROWS, not items: past the end of the list it keeps counting at whatever
    RowHeight answers for an out-of-range index (the default height). That is deliberate --
    "how many rows fit in the box" has never depended on how many there are, an empty
    100px box with 24px rows has always reported 4, and MaxTopIndex subtracts the count
    from Items.Count. Stopping at the last item would quietly change what every caller of
    VisibleRows means. }
  Result := 0;
  y := 0;
  i := AStart;
  while y < AHeight do
  begin
    Inc(y, ScaledRowHeightAt(i, Font.PixelsPerInch));
    Inc(Result);
    Inc(i);
  end;
  { The row that crossed the edge is PARTIAL. The uniform-height form was Height div SH,
    which counted whole rows only, so drop it unless it landed exactly on the edge. }
  if y > AHeight then Dec(Result);
  if Result < 1 then Result := 1;
end;

function TTyCustomListBox.RowsFittingBackIn(AEnd, AHeight: Integer): Integer;
var
  y, i: Integer;
begin
  Result := 0;
  y := 0;
  i := AEnd;
  while (y < AHeight) and (i >= 0) do
  begin
    Inc(y, ScaledRowHeightAt(i, Font.PixelsPerInch));
    Inc(Result);
    Dec(i);
  end;
  if y > AHeight then Dec(Result);
  if Result < 1 then Result := 1;
end;

function TTyCustomListBox.ContentFillsHeight(ALimit, APPI: Integer): Boolean;
var
  y, i: Integer;
begin
  y := 0;
  i := 0;
  while (i < FItems.Count) and (y < ALimit) do
  begin
    Inc(y, ScaledRowHeightAt(i, APPI));
    Inc(i);
  end;
  Result := y >= ALimit;
end;

function TTyCustomListBox.VisibleRows: Integer;
begin
  if FColumns > 0 then
    Result := RowsPerColumn * FColumns   // the rows of the columns on screen
  else
    Result := RowsFittingIn(FTopIndex, ViewportHeight);
end;

function TTyCustomListBox.RowsPerColumn: Integer;
begin
  Result := ViewportHeight div ScaledRowHeight(0);
  if Result < 1 then Result := 1;
end;

function TTyCustomListBox.ColumnWidthPx(AWidth, APPI: Integer): Integer;
var
  l, r: Integer;
begin
  { Win32's LB_SETCOLUMNWIDTH from VCL's SetColumnWidth: the width over Columns. Measured on
    the row area, so the box's padding stays a margin rather than part of a column. }
  RowViewportBounds(AWidth, APPI, l, r);
  Result := (r - l) div FColumns;
  if Result < 1 then Result := 1;
end;

function TTyCustomListBox.ColumnTotal: Integer;
var
  rpc: Integer;
begin
  rpc := RowsPerColumn;
  Result := (FItems.Count + rpc - 1) div rpc;
end;

procedure TTyCustomListBox.EnsureSelectionVisible;
var
  VR, rpc, col, first: Integer;
begin
  if FItemIndex < 0 then Exit;
  if FColumns > 0 then
  begin
    { Whole columns: bring the row's column on screen, the nearer edge first. }
    rpc := RowsPerColumn;
    col := FItemIndex div rpc;
    first := FTopIndex div rpc;
    if col < first then first := col
    else if col >= first + FColumns then first := col - FColumns + 1;
    FTopIndex := first * rpc;
    if FTopIndex > MaxTopIndex then FTopIndex := MaxTopIndex;
    if FTopIndex < 0 then FTopIndex := 0;
    Exit;
  end;
  VR := VisibleRows;
  if FItemIndex < FTopIndex then
    FTopIndex := FItemIndex
  else if FItemIndex >= FTopIndex + VR then
    { How many rows fit ABOVE and including the selected one -- counted BACKWARDS from it,
      not by subtracting the forward count. With one height for every row the two are the
      same number and this is FItemIndex - VisibleRows + 1, as it was; with per-row heights
      they are not, and the forward count (measured from the OLD top) would leave the row it
      was asked to reveal hanging off the bottom edge. }
    FTopIndex := FItemIndex - RowsFittingBackIn(FItemIndex, ViewportHeight) + 1;
  // Clamp TopIndex to valid range
  if FTopIndex < 0 then FTopIndex := 0;
  if FTopIndex > MaxTopIndex then FTopIndex := MaxTopIndex;
end;

procedure TTyCustomListBox.SelectItem(AIndex: Integer);
var
  NewIndex: Integer;
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    NewIndex := AIndex
  else
    NewIndex := -1;
  if NewIndex = FItemIndex then Exit;
  FItemIndex := NewIndex;
  if FMultiSelect then
  begin
    { #123, as LCL's (win32wsstdctrls.pp:1025): with several rows selectable, ItemIndex
      written makes that row the selection, not just the caret. }
    ClearAllBits;
    if NewIndex >= 0 then FSelected[NewIndex] := True;
    FSelAnchor := NewIndex;
  end;
  EnsureSelectionVisible;
  UpdateScrollBar;
  Invalidate;
  FireSelectionChanged;
end;

procedure TTyCustomListBox.RowInserting(AIndex: Integer);
var
  i: Integer;
begin
  EnsureSelectedLen;   // as long as the list still is
  SetLength(FSelected, Length(FSelected) + 1);
  for i := High(FSelected) downto AIndex + 1 do
    FSelected[i] := FSelected[i - 1];
  if (AIndex >= 0) and (AIndex <= High(FSelected)) then
    FSelected[AIndex] := False;
  if (FItemIndex >= 0) and (FItemIndex >= AIndex) then Inc(FItemIndex);
  if (FSelAnchor >= 0) and (FSelAnchor >= AIndex) then Inc(FSelAnchor);
  { The row tags past the insert move down one; the new row has none. Tags that were never
    set (the tail beyond the array) are already 0 and need nothing. }
  if (AIndex >= 0) and (AIndex < Length(FRowTags)) then
  begin
    SetLength(FRowTags, Length(FRowTags) + 1);
    for i := High(FRowTags) downto AIndex + 1 do
      FRowTags[i] := FRowTags[i - 1];
    FRowTags[AIndex] := 0;
  end;
end;

procedure TTyCustomListBox.RowDeleting(AIndex: Integer);
var
  i: Integer;
begin
  EnsureSelectedLen;
  for i := AIndex to High(FSelected) - 1 do
    FSelected[i] := FSelected[i + 1];
  if Length(FSelected) > 0 then
    SetLength(FSelected, Length(FSelected) - 1);
  { The selected row itself going takes the selection with it, as LCL's (no event: the host
    deleted it, the user did not change anything). }
  if FItemIndex = AIndex then FItemIndex := -1
  else if FItemIndex > AIndex then Dec(FItemIndex);
  if FSelAnchor = AIndex then FSelAnchor := -1
  else if FSelAnchor > AIndex then Dec(FSelAnchor);
  if AIndex < Length(FRowTags) then
  begin
    for i := AIndex to High(FRowTags) - 1 do
      FRowTags[i] := FRowTags[i + 1];
    SetLength(FRowTags, Length(FRowTags) - 1);
  end;
end;

procedure TTyCustomListBox.RowsClearing;
begin
  SetLength(FSelected, 0);
  SetLength(FRowTags, 0);
  FItemIndex := -1;
  FSelAnchor := -1;
end;

function TTyCustomListBox.GetRowTag(AIndex: Integer): PtrInt;
begin
  if (AIndex >= 0) and (AIndex < Length(FRowTags)) then
    Result := FRowTags[AIndex]
  else
    Result := 0;
end;

procedure TTyCustomListBox.SetRowTag(AIndex: Integer; AValue: PtrInt);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  if AIndex >= Length(FRowTags) then
  begin
    if AValue = 0 then Exit;            // the tail reads 0 already
    SetLength(FRowTags, AIndex + 1);    // new slots are 0
  end;
  FRowTags[AIndex] := AValue;
end;

procedure TTyCustomListBox.RowsExchanged(AIndex1, AIndex2: Integer);
var
  t: PtrInt;
  n: Integer;
begin
  if (AIndex1 < 0) or (AIndex2 < 0) or (AIndex1 = AIndex2) then Exit;
  if (AIndex1 >= Length(FRowTags)) and (AIndex2 >= Length(FRowTags)) then Exit;   // both 0
  n := AIndex1;
  if AIndex2 > n then n := AIndex2;
  if n >= Length(FRowTags) then SetLength(FRowTags, n + 1);
  t := FRowTags[AIndex1];
  FRowTags[AIndex1] := FRowTags[AIndex2];
  FRowTags[AIndex2] := t;
end;

function TTyCustomListBox.RowSelectable(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FItems.Count);
end;

function TTyCustomListBox.FocusTarget(ATarget: Integer): Integer;
begin
  Result := ATarget;
end;

function TTyCustomListBox.NearestSelectable(ATarget: Integer): Integer;
var
  dir, i: Integer;
begin
  { The way the caret is going decides which neighbour wins: on past a row that cannot be
    selected, and back the other way only when that runs off the end. }
  if ATarget >= FItemIndex then dir := 1 else dir := -1;
  i := ATarget;
  while (i >= 0) and (i < FItems.Count) and not RowSelectable(i) do Inc(i, dir);
  if (i < 0) or (i >= FItems.Count) then
  begin
    dir := -dir;
    i := ATarget;
    while (i >= 0) and (i < FItems.Count) and not RowSelectable(i) do Inc(i, dir);
    if (i < 0) or (i >= FItems.Count) then Exit(-1);
  end;
  Result := i;
end;

function TTyCustomListBox.SelectableFrom(ATarget: Integer): Integer;
begin
  Result := ATarget;
  while (Result < FItems.Count) and not RowSelectable(Result) do Inc(Result);
  if Result < FItems.Count then Exit;
  Result := ATarget - 1;
  while (Result >= 0) and not RowSelectable(Result) do Dec(Result);
end;

function TTyCustomListBox.ItemsStored: Boolean;
begin
  { A virtual list has no Items to write: what Items reads there is OnData. }
  Result := FItemsStreamed and not IsVirtual;
end;

procedure TTyCustomListBox.ScrollBarChange(Sender: TObject);
begin
  if FSyncingScroll then Exit;
  FSyncingScroll := True;
  try
    SetTopIndex(FScrollBar.Position);
  finally
    FSyncingScroll := False;
  end;
end;

procedure TTyCustomListBox.HScrollBarChange(Sender: TObject);
begin
  if FSyncingHScroll then Exit;
  FSyncingHScroll := True;
  try
    if FColumns > 0 then
      SetTopIndex(FHScrollBar.Position * RowsPerColumn)   // in columns the bar counts columns
    else
      SetHOffset(FHScrollBar.Position);
  finally
    FSyncingHScroll := False;
  end;
end;

function TTyCustomListBox.ScrollBarThickness: Integer;
begin
  Result := MulDiv(ActiveController.Metric('--scrollbar-size', TyScrollbarSize),
    Font.PixelsPerInch, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomListBox.MaxHOffset: Integer;
var
  l, r: Integer;
begin
  Result := 0;
  if FScrollWidth <= 0 then Exit;
  RowViewportBounds(Width, Font.PixelsPerInch, l, r);
  Result := MulDiv(FScrollWidth, Font.PixelsPerInch, 96) - (r - l);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomListBox.SetHOffset(AValue: Integer);
var
  m: Integer;
begin
  m := MaxHOffset;
  if AValue > m then AValue := m;
  if AValue < 0 then AValue := 0;
  if FHOffset = AValue then Exit;
  { COMMIT THE OFFSET FIRST, then move the bar. Everything downstream -- RowContentBounds,
    the row hit tests, a subclass's check-box column -- reads this field, so a bar told to
    move while the field still held the old value would leave the two describing different
    origins for the length of the notification. }
  FHOffset := AValue;
  if (not FSyncingHScroll) and (FHScrollBar <> nil) and FHScrollBar.Visible then
  begin
    FSyncingHScroll := True;
    try
      FHScrollBar.Position := FHOffset;
    finally
      FSyncingHScroll := False;
    end;
  end;
  Invalidate;
end;

procedure TTyCustomListBox.SetScrollWidth(const AValue: Integer);
begin
  if FScrollWidth = AValue then Exit;
  if AValue < 0 then FScrollWidth := 0 else FScrollWidth := AValue;
  { Narrowing the extent (or switching it off) has to pull the view back, or the rows would
    stay slid off an edge that no longer exists -- and UpdateScrollBar is where that happens,
    because settling the bars is what tells it how wide the viewport now is. A re-clamp HERE
    as well would be dead code that reads like a safeguard: this line runs immediately after
    it and could not reach a state it has not already corrected. (A mutation pass removed
    exactly such a call and no test moved, which is what it is for.) }
  UpdateScrollBar;
  Invalidate;
end;

procedure TTyCustomListBox.SetScrollBarAutoHide(const AValue: TTyScrollBarAutoHide);
begin
  if FScrollBarAutoHide = AValue then Exit;
  FScrollBarAutoHide := AValue;
  { 两条都是惰性创建的，建的时候也要带上——所以创建处同样要写一遍。
    这里管「已经建好的」，创建处管「之后才建的」；只写这一半的话，
    先设属性后滚动的用法(在 .lfm 里设好、运行时才填满)会静静丢值。 }
  if FScrollBar <> nil then FScrollBar.AutoHide := AValue;
  if FHScrollBar <> nil then FHScrollBar.AutoHide := AValue;
end;

procedure TTyCustomListBox.EnsureSelectedLen;
begin
  if Length(FSelected) <> FItems.Count then
    SetLength(FSelected, FItems.Count);   // new slots default False
end;

function TTyCustomListBox.GetSelected(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit(False);
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    Result := FSelected[AIndex];
  end
  else
    Result := (AIndex = FItemIndex);
end;

procedure TTyCustomListBox.SetSelected(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    if FSelected[AIndex] = AValue then Exit;
    if AValue and not RowSelectable(AIndex) then Exit;   // #123
    FSelected[AIndex] := AValue;
    Invalidate;
    FireSelectionChanged;
  end
  else if AValue then
    SelectItem(AIndex)    // single mode: setting True selects it
  else if FItemIndex = AIndex then
    { ...and setting False DEselects it. Exiting here instead (which is what this did)
      made Selected[i] := False a silent no-op in the mode most listboxes run in.
      LCL: customlistbox.inc SetSelected -> else ItemIndex := -1. }
    SelectItem(-1);
end;

procedure TTyCustomListBox.SetMultiSelect(AValue: Boolean);
var i: Integer;
begin
  if FMultiSelect = AValue then Exit;
  FMultiSelect := AValue;
  EnsureSelectedLen;
  // Clean slate on any mode switch so stale multi-select bits never resurface.
  for i := 0 to High(FSelected) do FSelected[i] := False;
  { #152: ...but the row the single selection holds stays selected. A form file reads
    ItemIndex before MultiSelect, and the saved selection was wiped as the form loaded. }
  if FMultiSelect and (FItemIndex >= 0) and (FItemIndex <= High(FSelected)) then
    FSelected[FItemIndex] := True;
  Invalidate;
end;

function TTyCustomListBox.SelCount: Integer;
var i: Integer;
begin
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    Result := 0;
    for i := 0 to High(FSelected) do if FSelected[i] then Inc(Result);
  end
  else if (FItemIndex >= 0) and (FItemIndex < FItems.Count) then Result := 1
  else Result := 0;
end;

procedure TTyCustomListBox.ClearSelection;
var i: Integer; AnyChanged: Boolean;
begin
  if not FMultiSelect then
  begin
    { A single-select listbox has exactly one selection, so "clear the selection"
      is a meaningful request -- it means ItemIndex := -1. Returning early made the
      method do nothing at all unless MultiSelect happened to be on. }
    SelectItem(-1);
    Exit;
  end;
  EnsureSelectedLen;
  AnyChanged := False;
  for i := 0 to High(FSelected) do
    if FSelected[i] then begin FSelected[i] := False; AnyChanged := True; end;
  if AnyChanged then
  begin
    Invalidate;
    FireSelectionChanged;
  end;
end;

procedure TTyCustomListBox.SelectAll;
var i: Integer; AnyChanged: Boolean;
begin
  if not FMultiSelect then Exit;
  EnsureSelectedLen;
  AnyChanged := False;
  for i := 0 to High(FSelected) do
    if not FSelected[i] and RowSelectable(i) then begin FSelected[i] := True; AnyChanged := True; end;
  if AnyChanged then
  begin
    Invalidate;
    FireSelectionChanged;
  end;
end;

procedure TTyCustomListBox.DoChangeSel;
begin
  FireSelectionChanged;
end;

{ The User flag LCL carries is derived here, once, rather than plumbed through every
  mutator: FUserAction is non-zero only inside MouseDown/KeyDown, and a held lock demotes
  the flag exactly as customlistbox.inc:360 does. }
procedure TTyCustomListBox.FireSelectionChanged;
begin
  Inc(FSelChanges);
  DoSelectionChange((FUserAction > 0) and (FLockSelectionChange = 0));
end;

procedure TTyCustomListBox.DoSelectionChange(AUser: Boolean);
begin
  if Assigned(FOnChange) then FOnChange(Self);
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self, AUser);
end;

procedure TTyCustomListBox.LockSelectionChange;
begin
  Inc(FLockSelectionChange);
end;

procedure TTyCustomListBox.UnlockSelectionChange;
begin
  if FLockSelectionChange > 0 then Dec(FLockSelectionChange);
end;

procedure TTyCustomListBox.ClearAllBits;
var i: Integer;
begin
  EnsureSelectedLen;
  for i := 0 to High(FSelected) do FSelected[i] := False;
end;

function TTyCustomListBox.FSelAnchorOr(ADefault: Integer): Integer;
begin
  if (FSelAnchor >= 0) and (FSelAnchor < FItems.Count) then Result := FSelAnchor
  else Result := ADefault;
end;

procedure TTyCustomListBox.ApplyRangeSelection(ALo, AHi: Integer);
var i, t: Integer;
begin
  EnsureSelectedLen;
  if ALo > AHi then begin t := ALo; ALo := AHi; AHi := t; end;
  ClearAllBits;
  for i := ALo to AHi do
    if (i >= 0) and (i < FItems.Count) and RowSelectable(i) then FSelected[i] := True;
  Invalidate;
  DoChangeSel;
end;

procedure TTyCustomListBox.EnsureHScrollBar;
begin
  if FHScrollBar = nil then
  begin
    FHScrollBar := TTyScrollBar.Create(Self);
    FHScrollBar.Parent := Self;
    FHScrollBar.Kind := sbHorizontal;
    { Same reasoning as the vertical bar: an EMBEDDED bar must not take focus off the
      list, or dragging it would cost the box its focus ring and its arrow keys. }
    FHScrollBar.TabStop := False;
    FHScrollBar.OnChange := @HScrollBarChange;
    FHScrollBar.AnimationsEnabled := False;
    FHScrollBar.AutoHide := FScrollBarAutoHide;   // the bar is born AFTER the property may have been set
    FHScrollBar.ControlStyle := FHScrollBar.ControlStyle + [csNoDesignVisible];
  end;
  { alBottom, and LCL aligns alBottom BEFORE alRight/alLeft -- so the horizontal bar takes
    the full width and the vertical one gives up the corner, which is the arrangement
    every platform's list box has. }
  FHScrollBar.Align := alBottom;
  { Mirrored, the content starts at the right -- the first column, the leading end of a
    ScrollWidth row -- so Position = Min has to be at the right too, as the grid, the list
    view and the tree tell their bars. }
  FHScrollBar.MirrorHorizontal := RtlRowLayout;
  FHScrollBar.Height := ScrollBarThickness;
  FHScrollBar.Controller := Self.Controller;
  FHScrollBar.Visible := True;
end;

procedure TTyCustomListBox.UpdateScrollBar;
var
  VR, MaxPos, MaxTop, pass, thick, availH, viewW, extentW, step, padW, padV, PPI,
  maxH: Integer;
  wantV, wantH: Boolean;
  S: TTyStyleSet;
begin
  PPI   := Font.PixelsPerInch;
  thick := ScrollBarThickness;
  { CurrentStyle resolves the whole cascade and is NOT cached, and this runs at the top of
    every RenderTo -- i.e. on every hover. Read it ONCE here and derive the padding from it,
    rather than calling RowViewportBounds (which reads it again) inside the settle loop. }
  S    := CurrentStyle;
  { Each side scaled SEPARATELY and then added, which is what RowViewportBounds does with
    the same two numbers. Scaling the sum instead rounds once where that rounds twice, and
    the two can differ by a pixel -- which would put the decision "is there an overhang" and
    the answer "how big is it" a pixel apart, from two copies of one formula. }
  padW := MulDiv(S.Padding.Left, PPI, 96) + MulDiv(S.Padding.Right, PPI, 96);
  padV := MulDiv(S.Padding.Top, PPI, 96) + MulDiv(S.Padding.Bottom, PPI, 96)
    + HeaderHeightAt(PPI);
  extentW := MulDiv(FScrollWidth, PPI, 96);
  if FColumns > 0 then
  begin
    { --- Columns: one bar, the bottom one, counting columns ----------------------------
      Decided once, on the full height. Its gutter takes rows out of every column, and fewer
      rows per column only ever means more columns: a bar wanted without its gutter is still
      wanted with it, and one not wanted without it cannot be -- so, unlike the two-bar
      settle below, one pass is the fixed point. }
    if FScrollBar <> nil then FScrollBar.Visible := False;
    FHOffset := 0;
    step := ScaledRowHeightAt(0, PPI);
    availH := Height - padV;
    VR := availH div step;
    if VR < 1 then VR := 1;
    wantH := (FItems.Count + VR - 1) div VR > FColumns;
    if wantH then
      EnsureHScrollBar
    else if FHScrollBar <> nil then
      FHScrollBar.Visible := False;
    { Committed: RowsPerColumn and MaxTopIndex read the bar's Visible from here on. }
    VR := RowsPerColumn;
    MaxTop := MaxTopIndex;
    FTopIndex := (FTopIndex div VR) * VR;
    if FTopIndex > MaxTop then FTopIndex := MaxTop;
    if wantH then
    begin
      FSyncingHScroll := True;
      try
        FHScrollBar.Min := 0;
        FHScrollBar.Max := ColumnTotal - FColumns;
        FHScrollBar.PageSize := FColumns;
        FHScrollBar.SmallChange := 1;
        FHScrollBar.Position := FTopIndex div VR;
      finally
        FSyncingHScroll := False;
      end;
    end;
    Exit;
  end;
  { 两条条都**贴边**摆,不为边框让一个像素:条是窗口化子控件,它盖住的那几个像素上的边框和
    焦点环由条自己画回去(本控件实现 ITyScrollBarFrameHost,见 TTyScrollBar.RenderTo)。
    从前按边框那一圈内缩、圆角上再把两端截短,真机的结论是「条飘着的,不够紧凑」。
    gutter 与之无关,一直只扣 thick。 }
  { --- settle the TWO bars together ----------------------------------------------------
    Each bar's gutter comes out of the other's viewport, so one pass can decide "no
    horizontal bar" from a width the vertical bar has not given up yet, and the other way
    round. Two passes is the fixed point for two bars -- the second sees both gutters -- and
    a third could not move anything, because neither gutter has more than one size. }
  wantV := False;
  wantH := False;
  for pass := 1 to 2 do
  begin
    viewW := Width - padW;
    if wantV then Dec(viewW, thick);
    wantH := (FScrollWidth > 0) and (extentW > viewW);
    { The same height ViewportHeight will answer once the bars are committed -- re-derived
      here (padding off, then the horizontal gutter) because the bars' Visible still holds
      last time's state inside the settle loop. Leave the padding on and rows that only fit
      the padding band read as fitting: an exactly-full box decides "no bar" and its last
      row is clipped with no way to ever scroll to it. }
    availH := Height - padV;
    if wantH then Dec(availH, thick);
    if availH < 1 then availH := 1;
    { The bar is wanted when the rows do not all fit -- counted back from the last row, the
      way MaxTopIndex counts, over the rows there are. Counting forward from TopIndex instead
      ran on past the last row at ItemHeight: with rows of their own heights a list scrolled
      down past a tall first row read as fitting, and lost its bar. With one height for every
      row the two counts agree. }
    wantV := FItems.Count - RowsFittingBackIn(FItems.Count - 1, availH) > 0;
  end;

  { --- COMMIT BOTH BARS' VISIBILITY BEFORE EITHER RANGE IS COMPUTED --------------------
    ViewportHeight reads the horizontal bar's Visible and RowViewportBounds reads the
    vertical one's, so a range worked out while one of them was still carrying its previous
    state would be measured against the wrong viewport. }
  if wantH then
    EnsureHScrollBar
  else if FHScrollBar <> nil then
    FHScrollBar.Visible := False;

  if wantV then
  begin
    // Ensure scrollbar created
    if FScrollBar = nil then
    begin
      FScrollBar := TTyScrollBar.Create(Self);
      FScrollBar.Parent := Self;
      FScrollBar.Kind := sbVertical;
      // A standalone TTyScrollBar is focusable (it has its own arrow/page keys), but an
      // EMBEDDED one must not be: dragging the bar would pull focus off the list box, which
      // would then lose its focus ring and its arrow-key navigation mid-scroll.
      FScrollBar.TabStop := False;
      FScrollBar.OnChange := @ScrollBarChange;
      // Embedded scrollbar drives content scrolling: keep it instant (no thumb
      // glide) so scrolling never lags behind the wheel/keyboard.
      FScrollBar.AnimationsEnabled := False;
      FScrollBar.AutoHide := FScrollBarAutoHide;   // the bar is born AFTER the property may have been set
      FScrollBar.ControlStyle := FScrollBar.ControlStyle + [csNoDesignVisible];   // internal: never a designable child
    end;
    { WHICH EDGE THE BAR DOCKS TO -- set on EVERY call, not once at creation, because it can
      change after the bar exists (BiDiMode is writable at runtime; CMBiDiModeChanged comes
      straight back here). LCL's alignment engine has no BiDi of its own, so alRight stays
      the right-hand edge on a mirrored form and the side has to be chosen explicitly; this
      is the one place that chooses it, and RowContentBounds insets the rows to match. }
    { 贴边:RTL 下停在左边,条画出来的是本控件的**左**边和左边两个角。横条在的时候竖条的
      下沿挨着横条(alBottom 先摆),角上那一格归横条。 }
    if RtlRowLayout then
      FScrollBar.Align := alLeft
    else
      FScrollBar.Align := alRight;
    // Update DPI-dependent width and controller every call so DPI changes take effect
    FScrollBar.Width := thick;
    FScrollBar.Controller := Self.Controller;
    FScrollBar.Visible := True;
  end
  else if FScrollBar <> nil then
    FScrollBar.Visible := False;

  { How far the content may slide, asked of the ONE function that defines it -- once, into a
    local. Re-clamp the offset against it now: a bar that just appeared narrowed the
    viewport, which can only ever REDUCE the overhang. }
  maxH := MaxHOffset;
  if FHOffset > maxH then FHOffset := maxH;
  if FHOffset < 0 then FHOffset := 0;

  if wantH then
  begin
    { One arrow click moves one line of text, not one pixel: the step is the resolved font
      size, so it tracks the theme's type scale and the density pack instead of being a
      number picked here. }
    step := MulDiv(ResolveFontSize(S), PPI, 96);
    if step < 1 then step := 1;
    FSyncingHScroll := True;
    try
      FHScrollBar.Min := 0;
      FHScrollBar.Max := maxH;
      { The thumb spans one screenful of the extent: extent - overhang IS the viewport, so
        this cannot disagree with the range above however the padding is themed. }
      FHScrollBar.PageSize := extentW - maxH;
      FHScrollBar.SmallChange := step;
      FHScrollBar.Position := FHOffset;
    finally
      FSyncingHScroll := False;
    end;
  end;

  VR := VisibleRows;
  // Clamp FTopIndex in case Items were mutated directly (Clear/Add without SetItems)
  MaxTop := MaxTopIndex;
  if FTopIndex > MaxTop then FTopIndex := MaxTop;
  if wantV then
  begin
    MaxPos := MaxTop;
    FSyncingScroll := True;
    try
      FScrollBar.Min := 0;
      FScrollBar.Max := MaxPos;
      FScrollBar.PageSize := VR;
      FScrollBar.Position := FTopIndex;
    finally
      FSyncingScroll := False;
    end;
  end;
end;

procedure TTyCustomListBox.KeyDown(var Key: Word; Shift: TShiftState);
var changes: Cardinal;
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  changes := FSelChanges;
  NavigateByKey(Key, Shift);
  { #164: a selection the keyboard moved is a click, as LCL's list box reports it (LBN_SELCHANGE). }
  if FSelChanges <> changes then Click;
end;

procedure TTyCustomListBox.NavigateByKey(var Key: Word; Shift: TShiftState);
var RowTotal, NewFocus, VR, rpc: Integer; Extend, toNext: Boolean;
  procedure MoveFocus(ATarget: Integer);
  begin
    if ATarget < 0 then ATarget := 0;
    if ATarget > RowTotal - 1 then ATarget := RowTotal - 1;
    NewFocus := ATarget;
  end;
begin
  { #164: sideways while there is something to the side -- the keys of Shift+wheel. In
    columns they step a column instead, below. }
  if ((Key = VK_LEFT) or (Key = VK_RIGHT)) and (FColumns = 0) then
  begin
    if (FHScrollBar <> nil) and FHScrollBar.Visible then
    begin
      if Key = VK_LEFT then
        SetHOffset(FHOffset - FHScrollBar.SmallChange)
      else
        SetHOffset(FHOffset + FHScrollBar.SmallChange);
      Key := 0;
    end;
    Exit;
  end;
  RowTotal := FItems.Count;
  if RowTotal = 0 then Exit;
  { Every selection change from here down is the USER's; the counter is what lets
    OnSelectionChange report it as such without a second parameter on SelectItem. }
  Inc(FUserAction);
  try
  VR := VisibleRows;
  Extend := (ssShift in Shift) and FMultiSelect;
  NewFocus := FItemIndex;

  case Key of
    VK_UP:    MoveFocus(IfThenIdx(FItemIndex <= 0, 0, FItemIndex - 1));
    VK_DOWN:  MoveFocus(IfThenIdx(FItemIndex < 0, 0, FItemIndex + 1));
    VK_PRIOR: MoveFocus(IfThenIdx(FItemIndex < 0, 0, FItemIndex - VR));   // PageUp
    VK_NEXT:  MoveFocus(IfThenIdx(FItemIndex < 0, 0, FItemIndex + VR));   // PageDown
    VK_HOME:  MoveFocus(0);
    VK_END:   MoveFocus(RowTotal - 1);
    VK_LEFT, VK_RIGHT:
      begin
        { Columns only (the other case left above): a column over, as Win32's multi-column
          list does -- the next one stops at the last row, the previous one does not move
          from the first column. Mirrored, the next column is the one on the left. }
        rpc := RowsPerColumn;
        toNext := (Key = VK_RIGHT) <> RtlRowLayout;
        if FItemIndex < 0 then MoveFocus(0)
        else if toNext then MoveFocus(FItemIndex + rpc)
        else if FItemIndex >= rpc then MoveFocus(FItemIndex - rpc);
      end;
    VK_SPACE:
      begin
        if FMultiSelect and (FItemIndex >= 0) then
        begin
          EnsureSelectedLen;
          FSelected[FItemIndex] := not FSelected[FItemIndex];
          FSelAnchor := FItemIndex;
          Invalidate; DoChangeSel;
          Key := 0;
        end;
        Exit;   // single-select: do NOT consume Space (parent/form may handle it)
      end;
  else
    Exit;   // key not handled (leave Key unconsumed)
  end;
  Key := 0;
  MoveCaretTo(NewFocus, Extend);
  finally
    Dec(FUserAction);   { every Exit above passes through here }
  end;
end;

procedure TTyCustomListBox.MoveCaretTo(ATarget: Integer; AExtend: Boolean);
begin
  if not FMultiSelect then
  begin
    SelectItem(ATarget);   // single mode: existing behavior (clamps, OnChange, scrolls)
    Exit;
  end;
  // Multi mode: move focus; extend range from anchor if Shift, else select-only.
  ATarget := FocusTarget(ATarget);   // #123: rows that are not items are stepped over
  if ATarget < 0 then Exit;
  FItemIndex := ATarget;
  EnsureSelectedLen;
  if not FExtendedSelect then
  begin
    { #123: ExtendedSelect = False is the simple multi-select (LBS_MULTIPLESEL): the arrows
      move the caret only, Shift or not, as Win32 and Qt do; Space toggles the row under it. }
    Invalidate;
  end
  else if AExtend then
    ApplyRangeSelection(FSelAnchorOr(ATarget), ATarget)
  else
  begin
    ClearAllBits;
    FSelected[ATarget] := True;
    FSelAnchor := ATarget;
    Invalidate; DoChangeSel;
  end;
  EnsureSelectionVisible;
  UpdateScrollBar;
end;

{ #164: type-to-find, as a native list box has: the typed prefix finds the next row that starts
  with it, case aside. A growing prefix looks from the current row on (it may still be the one);
  a first key looks past it, so one key pressed again walks the rows that start with it. A pause
  of 600 ms starts a new prefix. }
procedure TTyCustomListBox.UTF8KeyPress(var UTF8Key: TUTF8Char);
var
  nowTick: QWord;
  n, start, i, row, hit: Integer;
  changes: Cardinal;
  low: string;
begin
  if not IsEnabled then Exit;
  inherited UTF8KeyPress(UTF8Key);
  if not FTypeToFind or (UTF8Key = '') or (UTF8Key[1] < #32) then Exit;
  n := FItems.Count;
  if n = 0 then Exit;
  nowTick := TyTypeAheadTicks;
  if nowTick - FFindTick > TyTypeAheadPauseMs then FFindPrefix := '';
  FFindTick := nowTick;
  FFindPrefix := FFindPrefix + UTF8Key;
  low := UTF8LowerCase(FFindPrefix);
  if Length(FFindPrefix) > Length(UTF8Key) then start := FItemIndex else start := FItemIndex + 1;
  if start < 0 then start := 0;
  hit := -1;
  if IsVirtual then
  begin
    { Virtual rows are found by the application, which knows them: walking them here would
      ask OnData for every row up to the hit, a million strings for a miss. VCL's OnDataFind;
      without it, no type-to-find. }
    if Assigned(FOnDataFind) then
    begin
      hit := FOnDataFind(Self, FFindPrefix);
      if (hit >= 0) and not RowSelectable(hit) then hit := -1;   // past the end too
    end;
  end
  else
    for i := 0 to n - 1 do
    begin
      row := (start + i) mod n;
      if RowSelectable(row) and (Pos(low, UTF8LowerCase(FItems[row])) = 1) then
      begin
        hit := row;
        Break;
      end;
    end;
  if hit < 0 then Exit;
  UTF8Key := '';
  changes := FSelChanges;
  Inc(FUserAction);
  try
    MoveCaretTo(hit, False);
  finally
    Dec(FUserAction);
  end;
  if FSelChanges <> changes then Click;
end;

procedure TTyCustomListBox.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Row: Integer;
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    { RowAtY, not a division of its own: with per-row heights there is no single row height
      a second copy of the arithmetic could use, and there never should have been two.
      Through GetIndexAtXY, which is RowAtY outside columns and reads X too in them. }
    Row := GetIndexAtXY(X, Y);
    { #164: a row that is not an item (TTyOfficeListBox's group header) takes the click -- the
      event and the focus below -- but not the selection. }
    if (Row >= 0) and (Row < FItems.Count) and RowSelectable(Row) then
    begin
      { #164: held down and dragged, the selection follows the pointer -- the row under it in
        single mode, the range from the anchor in the extended one -- as a native list's. }
      FDragSelecting := FDragSelect and ((not FMultiSelect) or (FExtendedSelect and not (ssCtrl in Shift)));
      Inc(FUserAction);   { everything below is the USER moving the selection }
      try
        if not FMultiSelect then
          SelectItem(Row)
        else
        begin
          EnsureSelectedLen;
          if ssShift in Shift then
          begin
            ApplyRangeSelection(FSelAnchorOr(Row), Row);
            FItemIndex := Row;
          end
          else if ssCtrl in Shift then
          begin
            FSelected[Row] := not FSelected[Row];
            FItemIndex := Row; FSelAnchor := Row;
            Invalidate; DoChangeSel;
          end
          else if not FExtendedSelect then
          begin
            { Simple multi-select: a plain click toggles THAT row and touches nothing else.
              No modifier is reachable on a touch screen, which is the whole reason LCL
              carries the switch (LBS_MULTIPLESEL vs LBS_EXTENDEDSEL). }
            FSelected[Row] := not FSelected[Row];
            FItemIndex := Row; FSelAnchor := Row;
            Invalidate; DoChangeSel;
          end
          else
          begin
            ClearAllBits;
            FSelected[Row] := True;
            FItemIndex := Row; FSelAnchor := Row;
            Invalidate; DoChangeSel;
          end;
        end;
      finally
        Dec(FUserAction);
      end;
    end;
    try
      if TabStop and CanFocus then   { #143: a click focuses only a tab stop, as TTyCustomControl.MouseDown does }
        SetFocus;
    except
      // Ignore focus errors in headless/test environments
    end;
  end;
end;

procedure TTyCustomListBox.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  NewRow, dragRow: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if FDragSelecting and (ssLeft in Shift) and (FItems.Count > 0) then
  begin
    { Past the top or the bottom it reaches for the row beyond the view, which scrolls it in.
      In columns it follows the row under the pointer and stops off the rows. }
    dragRow := GetIndexAtXY(X, Y);
    if FColumns = 0 then
    begin
      if Y < ContentTopOffset then
        dragRow := FTopIndex - 1
      else if dragRow < 0 then
        dragRow := FTopIndex + VisibleRows;
      if dragRow < 0 then dragRow := 0;
      if dragRow > FItems.Count - 1 then dragRow := FItems.Count - 1;
    end;
    if dragRow >= 0 then DragSelectTo(dragRow);
  end;
  NewRow := GetIndexAtXY(X, Y);
  if NewRow <> FHoverRow then
  begin
    FHoverRow := NewRow;
    Invalidate;
  end;
end;

procedure TTyCustomListBox.NoteHostHover(AHovered: Boolean);
begin
  { **两条都要告诉。** 只喂竖条的话，一个横向也溢出的列表指针进来时只亮一半
    ——「转发只写了一半」是本库反复出过的那种故障。
    两条都是惰性建的，nil 判断是真的会走到（内容还没撑出条的时候）。 }
  if FScrollBar <> nil then FScrollBar.SetHostHovered(AHovered);
  if FHScrollBar <> nil then FHScrollBar.SetHostHovered(AHovered);
end;

procedure TTyCustomListBox.MouseEnter;
begin
  { 必须 inherited：吞掉 LCL 那层的 hover 状态是本库出过好几次的故障。 }
  inherited MouseEnter;
  NoteHostHover(True);
end;

procedure TTyCustomListBox.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then FDragSelecting := False;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TTyCustomListBox.DragSelectTo(ARow: Integer);
begin
  if (ARow = FItemIndex) or not RowSelectable(ARow) then Exit;
  Inc(FUserAction);
  try
    if not FMultiSelect then
      SelectItem(ARow)
    else
    begin
      ApplyRangeSelection(FSelAnchorOr(ARow), ARow);
      FItemIndex := ARow;
      EnsureSelectionVisible;
      UpdateScrollBar;
    end;
  finally
    Dec(FUserAction);
  end;
end;

procedure TTyCustomListBox.MouseLeave;
begin
  inherited MouseLeave;
  { 只是起倒计时，不当场隐藏：指针从列表正文挪到条上时这里也会走一趟。 }
  NoteHostHover(False);
  if FHoverRow <> -1 then
  begin
    FHoverRow := -1;
    Invalidate;
  end;
end;

function TTyCustomListBox.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  Delta: Integer;
begin
  if not IsEnabled then Exit(False);
  // Let the user's OnMouseWheel handler run first; if it consumes the event, stop.
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then
  begin
    Result := True;
    Exit;
  end;
  if FColumns > 0 then
  begin
    { In columns every way of scrolling is sideways, a column a notch, as Win32's. }
    if WheelDelta > 0 then
      SetTopIndex(FTopIndex - RowsPerColumn)
    else
      SetTopIndex(FTopIndex + RowsPerColumn);
    Result := True;
    Exit;
  end;
  { Shift+wheel scrolls SIDEWAYS -- the gesture every list with a horizontal extent has,
    and the only one a trackpad user has for it. Only while the bar is actually showing;
    otherwise the wheel keeps its ordinary vertical meaning. }
  if (ssShift in Shift) and (FHScrollBar <> nil) and FHScrollBar.Visible then
  begin
    Delta := 3 * FHScrollBar.SmallChange;
    if WheelDelta > 0 then Delta := -Delta;
    SetHOffset(FHOffset + Delta);
    Result := True;
    Exit;
  end;
  // WheelDelta > 0 = scroll up (TopIndex decreases)
  // WheelDelta < 0 = scroll down (TopIndex increases)
  if WheelDelta > 0 then
    Delta := -3
  else
    Delta := 3;
  SetTopIndex(FTopIndex + Delta);
  Result := True;
end;

function TTyCustomListBox.DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var Delta: Integer;
begin
  if not IsEnabled then Exit(False);
  if inherited DoMouseWheelHorz(Shift, WheelDelta, MousePos) then Exit(True);
  Result := False;
  if FColumns > 0 then
  begin
    if WheelDelta < 0 then
      SetTopIndex(FTopIndex - RowsPerColumn)
    else
      SetTopIndex(FTopIndex + RowsPerColumn);
    Exit(True);
  end;
  if (FHScrollBar = nil) or not FHScrollBar.Visible then Exit;
  { LCL's sign: a positive WheelDelta tilts to the right (control.inc DoMouseWheelHorz). }
  Delta := 3 * FHScrollBar.SmallChange;
  if WheelDelta < 0 then Delta := -Delta;
  SetHOffset(FHOffset + Delta);
  Result := True;
end;

procedure TTyCustomListBox.Resize;
begin
  inherited Resize;
  UpdateScrollBar;
end;

function TTyCustomListBox.ScrollBarFrameStyle: TTyStyleSet;
begin
  Result := CurrentStyle;
  // Wayland popup: the window can't be shape-masked, so paint square corners to match it. Per-corner
  // Radius wins in TyEffectiveCorners, so zero it AND BorderRadius (row caps key off BorderRadius).
  if ForceSquareSurface then
  begin
    Result.BorderRadius := 0;
    Result.Radius := Default(TTyCorners);
  end;
end;

function TTyCustomListBox.EmbedsScrollBar(ABar: TTyScrollBar): Boolean;
begin
  Result := (ABar = FScrollBar) or (ABar = FHScrollBar);
end;

procedure TTyCustomListBox.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  BoxStyle: TTyStyleSet;
  R, ContentRect, RowRect, interiorR, headerRect: TRect;
  headerHeight: Integer;
  SBWidth, SBHeight, SH, i, LastRow, rowTop: Integer;
  cLeft, cRight, leadSB, trailSB: Integer;
  capR, fillTop, fillBottom, inset, insetLogical: Integer;
  rpc, colW, firstCol, vc, rr, x: Integer;
  contentFills, caretOn: Boolean;
  rowCorners: TTyCorners;
  savedClip: TRect;
  caretR: TRect;
  caretInk: TTyColor;

  { One row: its state, its background over AFill, its content in ARow; ACaret is where the
    multi-select caret outline goes if this row holds the caret. }
  procedure PaintRow(AIndex: Integer; const ARow, AFill, ACaret: TRect;
    const ACorners: TTyCorners);
  var
    ItemStates: TTyStateSet;
    RowStyle: TTyStyleSet;
  begin
    ItemStates := [];
    if (FMultiSelect and GetSelected(AIndex)) or ((not FMultiSelect) and (AIndex = FItemIndex)) then
      Include(ItemStates, tysActive)
    else if AIndex = FHoverRow then
      Include(ItemStates, tysHover)
    else
      Include(ItemStates, tysNormal);
    ItemStates := ItemStatesFor(AIndex, ItemStates);
    // Resolve the row style for this row ('TyListItem', or the descendant's own key)
    RowStyle := PartStyle(GetItemStyleTypeKey, '', ItemStates,
      not (tysActive in ItemStates));   // the list's font (#113); a selected row keeps its ink
    if tpBackground in RowStyle.Present then
      P.FillBackground(AFill, RowStyle.Background, ACorners);
    // Per-item content (default: the text; a subclass draws a swatch/glyph + text).
    PaintItemContent(P, ARow, AIndex, RowStyle);
    if AIndex = FItemIndex then
    begin
      caretR := ACaret;
      caretInk := RowStyle.TextColor;
    end;
  end;

begin
  // Keep scrollbar in sync (cheap; catches external Items.Add calls)
  UpdateScrollBar;

  { Owner draw: PaintItemContent notes the rows instead of drawing their content, and they
    are handed to DrawItem after EndPaint -- a GDI draw made before the composite would be
    painted over by it. Emptied on every paint, so a render that never dispatches (a test
    drawing straight to a bitmap) cannot leak rows into the next. }
  FDrawQueueCount := 0;
  FDrawQueueing := OwnerDrawsItems;
  FDrawPPI := APPI;
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    BoxStyle := ScrollBarFrameStyle;
    DrawFrame(P, R, BoxStyle);
    FDrawGround := ColorToRGB(clWindow);
    if (tpBackground in BoxStyle.Present) and (TyAlphaOf(BoxStyle.Background.Color) > 0) then
      FDrawGround := TyColorToLCL(BoxStyle.Background.Color);

    { Content area = full rect inset by the LISTBOX style's Padding, with the x edges coming
      from RowContentBounds -- which also takes the visible bar's gutter off the side the bar
      is docked to. The hit tests read the same function, so "where a row starts" has one
      definition rather than a painted one and a clicked one. }
    RowContentBounds(R.Right - R.Left, APPI, cLeft, cRight);

    // The bar's gutter, and which side of the row FILL it comes off (the fills are measured
    // from the frame, not from the padding, so they need the number separately).
    SBWidth := 0;
    if (FScrollBar <> nil) and FScrollBar.Visible then
      SBWidth := MulDiv(ActiveController.Metric('--scrollbar-size', TyScrollbarSize), APPI, 96);
    if RtlRowLayout then begin leadSB := SBWidth; trailSB := 0; end
    else                 begin leadSB := 0;       trailSB := SBWidth; end;
    { The horizontal bar's band along the bottom -- the rows stop above it, so the last-row
      cap below reaches the bar rather than disappearing behind it. }
    SBHeight := 0;
    if (FHScrollBar <> nil) and FHScrollBar.Visible then
      SBHeight := MulDiv(ActiveController.Metric('--scrollbar-size', TyScrollbarSize), APPI, 96);

    ContentRect := Rect(
      cLeft,
      R.Top    + P.Scale(BoxStyle.Padding.Top),
      cRight,
      R.Bottom - P.Scale(BoxStyle.Padding.Bottom) - SBHeight
    );

    // Inset the rows just PAST the focus chrome (border + focus ring) and HARD-clip them
    // there, so the chrome — drawn once by DrawFrame over the listbox background — keeps a
    // UNIFORM colour: the row fills never touch its anti-aliased inner edge (which otherwise
    // picked up the row colour at a hovered/selected row, tinting the border/ring there).
    // How WIDE that band is: TyChromeInsetLogical. The formula was worked out here first and
    // lives in Base.pas now. (The embedded bars no longer read it: they sit flush and repaint
    // this band over their own rects -- see TTyScrollBar.RenderTo.)
    insetLogical := TyChromeInsetLogical(BoxStyle);
    inset := P.Scale(insetLogical);
    savedClip := P.Bitmap.ClipRect;
    { The clip is what makes the horizontal scroll safe: RowContentBounds hands the rows a
      rect that runs PAST the box on the trailing side (out to ScrollWidth), and this is
      what stops the overflow being painted. Its bottom also gives up the horizontal bar's
      band, so a partially-scrolled row does not bleed under it. }
    interiorR := Rect(R.Left + inset, R.Top + inset, R.Right - inset, R.Bottom - inset - SBHeight);
    P.Bitmap.ClipRect := P.Dev(interiorR);   // the layer counts device pixels (#83)

    headerHeight := HeaderHeightAt(APPI);
    if headerHeight > 0 then
    begin
      headerRect := ContentRect;
      headerRect.Bottom := ContentRect.Top + headerHeight;
      if headerRect.Bottom > ContentRect.Bottom then headerRect.Bottom := ContentRect.Bottom;
      if headerRect.Bottom > headerRect.Top then PaintHeader(P, headerRect);
      Inc(ContentRect.Top, headerHeight);
    end;

    caretR := Rect(0, 0, 0, 0);
    caretInk := BoxStyle.TextColor;
    if FColumns > 0 then
    begin
      { --- Columns: the cells, column by column. A cell is its row's whole fill and caret
        rect -- there is no box edge for it to run to, as a single column's rows do. }
      rpc := RowsPerColumn;
      colW := ColumnWidthPx(R.Right - R.Left, APPI);
      SH := ScaledRowHeightAt(0, APPI);
      firstCol := FTopIndex div rpc;
      for vc := 0 to FColumns - 1 do
        for rr := 0 to rpc - 1 do
        begin
          i := (firstCol + vc) * rpc + rr;
          if i >= FItems.Count then Break;
          if RtlRowLayout then x := cRight - (vc + 1) * colW else x := cLeft + vc * colW;
          RowRect := Rect(x, ContentRect.Top + rr * SH, x + colW, ContentRect.Top + (rr + 1) * SH);
          PaintRow(i, RowRect, RowRect, RowRect, TyCorners(0, 0, 0, 0));
        end;
    end
    else
    begin
      LastRow := FTopIndex + VisibleRows - 1;
      if LastRow >= FItems.Count - 1 then
        LastRow := FItems.Count - 1;
      { Asked ONCE, not once per row: with per-row heights the answer is a walk, and inside
        the loop it would turn one screenful of paint into a walk per row. It cannot change
        mid-loop -- nothing in the loop touches Items or a row height. }
      contentFills := ContentFillsHeight(ContentRect.Bottom - ContentRect.Top, APPI);
      rowTop := ContentRect.Top;
      for i := FTopIndex to LastRow do
      begin
        SH := ScaledRowHeightAt(i, APPI);
        // Row rect: the content width (RowContentBounds already gave up the bar's gutter on
        // whichever side the bar is on), height = scaledItemHeight
        RowRect := Rect(ContentRect.Left, rowTop, ContentRect.Right, rowTop + SH);

        // The row's background, if the style has one, fills the INTERIOR width (flush to the
        // inner border, minus the scrollbar). The first/last rows extend to the inner border
        // edge and cap their outer corners CONCENTRIC with the rounded border (radius - border
        // width) so they nest exactly; only when the list FILLS the box does the last item
        // cap+extend its bottom (else a short list's last row would bleed into the empty space
        // below). The border is re-stroked ON TOP after the loop, so a highlight reaching the
        // edge never covers it (no overlap). Middle rows are square.
        capR := BoxStyle.BorderRadius - insetLogical;
        if capR < 0 then capR := 0;
        fillTop := RowRect.Top;
        fillBottom := RowRect.Bottom;
        rowCorners := TyCorners(0, 0, 0, 0);
        if (i = 0) and (headerHeight = 0) then
        begin
          fillTop := R.Top + inset;
          rowCorners.TL := capR; rowCorners.TR := capR;
        end;
        if (i = FItems.Count - 1) and contentFills then
        begin
          fillBottom := R.Bottom - inset - SBHeight;
          rowCorners.BR := capR; rowCorners.BL := capR;
        end;
        PaintRow(i, RowRect,
          Rect(R.Left + inset + leadSB, fillTop, R.Right - inset - trailSB, fillBottom),
          Rect(R.Left + inset + leadSB, RowRect.Top, R.Right - inset - trailSB, RowRect.Bottom),
          rowCorners);
        Inc(rowTop, SH);
      end;
    end;

    { #164: with several rows selectable the selection does not say where the keys are, so the
      caret row is outlined while the box has the focus, as a native list box draws its focus
      rectangle -- in the box's focus ring colour, or the row's ink where the theme has none. }
    caretOn := FMultiSelect and (tysFocused in CurrentStates) and not IsRectEmpty(caretR);
    if caretOn then
    begin
      if (tpOutline in BoxStyle.Present) and (BoxStyle.OutlineWidth > 0) then
        caretInk := BoxStyle.OutlineColor;
      { Owner-drawn, the outline goes on after the handler (below), over the row it drew, as
        VCL draws its focus rectangle after DrawItem -- under it, a handler's FillRect would
        wipe it out. }
      if not FDrawQueueing then
        P.StrokeBorder(caretR, 0, 1, caretInk);
    end;
    P.Bitmap.ClipRect := savedClip;   // restore (rows were clipped to the interior)
    { The box's dimming (its style's opacity -- :disabled's) is applied by EndPaint, before
      any handler runs; DispatchOwnerDraw dims the colours it hands over by the same amount. }
    FDrawOpacity := P.Opacity;
    FDrawDimBase := P.OpacityBase;

    P.EndPaint;
    { The composite is down: now the owner-drawn rows, each clipped to its own rect and to
      the same interior the rows were clipped to above, and then the caret over them. }
    if FDrawQueueing and (FDrawQueueCount > 0) then
      DispatchOwnerDraw(ACanvas, ARect.TopLeft, interiorR);
    if FDrawQueueing and caretOn then
    begin
      P.BeginPaint(ACanvas, Rect(ARect.Left + caretR.Left, ARect.Top + caretR.Top,
        ARect.Left + caretR.Right, ARect.Top + caretR.Bottom), APPI);
      P.StrokeBorder(Rect(0, 0, caretR.Right - caretR.Left, caretR.Bottom - caretR.Top), 0, 1,
        caretInk);
      P.EndPaint;
    end;
  finally
    FDrawQueueing := False;
    P.Free;
  end;
end;

procedure TTyCustomListBox.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  r: TRect;
  s: TTyStyleSet;
begin
  r := PaintItemChrome(P, ARowRect, AIndex, AStyle);
  s := ItemContentStyle(AIndex, AStyle);
  if FDrawQueueing then
    QueueOwnerDraw(r, AIndex, s)   // DrawItem paints it, after the composite
  else
    PaintItemDefault(P, r, AIndex, s);
end;

function TTyCustomListBox.PaintItemChrome(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet): TRect;
begin
  Result := ARowRect;   // a plain row keeps nothing back: all of it is content
end;

function TTyCustomListBox.ItemContentStyle(AIndex: Integer;
  const AStyle: TTyStyleSet): TTyStyleSet;
begin
  Result := AStyle;
end;

procedure TTyCustomListBox.PaintItemDefault(P: TTyPainter; const ARect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  textR: TRect;
begin
  { Default: the item text, inset by the item padding. BOTH halves have to mirror together --
    the slot AND the alignment inside it. The painter's own flag is not enough here for the
    reason phase 0 recorded: this caller pre-slices its rect, so flipping only the alignment
    would push the text to the far edge of a slot that is still cut for the other direction.
    Padding.Left is the LEADING inset in either mode, so it changes physical sides with the
    text -- a theme that gives a row an asymmetric indent keeps that indent next to the text's
    start, which is what an author writing `padding-left` for a list means. }
  if RtlRowLayout then
    textR := Rect(ARect.Left  + P.Scale(AStyle.Padding.Right), ARect.Top,
                  ARect.Right - P.Scale(AStyle.Padding.Left),  ARect.Bottom)
  else
    textR := Rect(ARect.Left  + P.Scale(AStyle.Padding.Left),  ARect.Top,
                  ARect.Right - P.Scale(AStyle.Padding.Right), ARect.Bottom);
  DrawItemText(P, textR, FItems[AIndex], AStyle);
end;

procedure TTyCustomListBox.DrawItemText(P: TTyPainter; const ARect: TRect; const AText: string;
  const AStyle: TTyStyleSet);
const
  { Windows' average character width is this string's width over 52 (GdiGetCharDimensions),
    which is what a list box's tab stops are counted in quarters of. }
  AvgSample = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
var
  fontPx, k, p0, segW: Integer;
  stop, x: Double;
  seg, rest: string;
  segR: TRect;
  rtl: Boolean;
  al: TAlignment;
begin
  rtl := RtlRowLayout;
  al := BidiFlipAlignment(taLeftJustify, rtl);
  fontPx := ResolveFontSize(AStyle);
  if (FTabWidth <= 0) or (Pos(#9, AText) = 0) then
  begin
    P.DrawText(ARect, AText, AStyle.FontName, fontPx, AStyle.FontWeight, AStyle.TextColor,
      al, tlCenter, True);
    Exit;
  end;
  { Tab stops every TabWidth quarters of the average character, from the leading edge. A tab
    goes to the first stop PAST the text before it, so a segment wider than one stop pushes
    the next one on to the stop after, as TabbedTextOut does. Each segment runs to the far
    edge of the row, so only the one that reaches it is cut short. }
  stop := P.MeasureText(AvgSample, AStyle.FontName, fontPx, AStyle.FontWeight).cx / 52 *
    FTabWidth / 4;
  if stop < 1 then stop := 1;
  x := 0;
  rest := AText;
  k := 0;
  repeat
    p0 := Pos(#9, rest);
    if p0 > 0 then
    begin
      seg := Copy(rest, 1, p0 - 1);
      Delete(rest, 1, p0);
    end
    else
    begin
      seg := rest;
      rest := '';
    end;
    if k > 0 then
      x := (Trunc(x / stop) + 1) * stop;   // the next stop past the text so far
    if rtl then
      segR := Rect(ARect.Left, ARect.Top, ARect.Right - Round(x), ARect.Bottom)
    else
      segR := Rect(ARect.Left + Round(x), ARect.Top, ARect.Right, ARect.Bottom);
    if segR.Right <= segR.Left then Break;   // the stops have run past the row
    if seg <> '' then
    begin
      P.DrawText(segR, seg, AStyle.FontName, fontPx, AStyle.FontWeight, AStyle.TextColor,
        al, tlCenter, True);
      segW := P.MeasureText(seg, AStyle.FontName, fontPx, AStyle.FontWeight).cx;
      x := x + segW;
    end;
    Inc(k);
  until p0 = 0;
end;

function TTyCustomListBox.ItemContentRect(AIndex: Integer): TRect;
var
  l, r: Integer;
begin
  Result := ItemRect(AIndex);
  if FColumns > 0 then Exit;   // the cell is the rect
  RowContentBounds(ClientWidth, Font.PixelsPerInch, l, r);
  Result.Left := l;
  Result.Right := r;
end;

function TTyCustomListBox.IsVirtual: Boolean;
begin
  Result := FStyle in [lbVirtual, lbVirtualOwnerDraw];
end;

function TTyCustomListBox.AllowsVirtualStyle: Boolean;
begin
  Result := True;
end;

procedure TTyCustomListBox.SetStyle(AValue: TTyListBoxStyle);
var
  wasVirtual, toVirtual: Boolean;
begin
  if not AllowsVirtualStyle then
    case AValue of
      lbVirtual:          AValue := lbStandard;
      lbVirtualOwnerDraw: AValue := lbOwnerDrawFixed;
    end;
  if FStyle = AValue then Exit;
  wasVirtual := IsVirtual;
  toVirtual := AValue in [lbVirtual, lbVirtualOwnerDraw];
  if toVirtual and not wasVirtual then
  begin
    { Into virtual mode: the stored rows go, and Sorted with them -- from here on the rows are
      OnData's, Count of them (VCL's SetStyle does the same). }
    SetSorted(False);
    FItems.Clear;
    FVirtualCount := 0;
  end
  else if wasVirtual and not toVirtual then
  begin
    { Out of it: the application's rows go back to the application, and the box to its own
      Items, which are empty. The selection was on rows that are not there any more. }
    FVirtualCount := 0;
    RowsClearing;
  end;
  FStyle := AValue;
  { From and to a variable style the row heights change, from and to a virtual one the rows
    themselves: settle the view on what there is now. }
  EnsureSelectedLen;
  if FTopIndex > MaxTopIndex then FTopIndex := MaxTopIndex;
  if FHoverRow >= FItems.Count then FHoverRow := -1;
  UpdateScrollBar;
  Invalidate;
end;

function TTyCustomListBox.GetCount: Integer;
begin
  Result := FItems.Count;   // the virtual Count in virtual mode (TTyListBoxItems.GetCount)
end;

procedure TTyCustomListBox.SetCount(AValue: Integer);
begin
  if not IsVirtual then
    raise EListError.Create(Name + ': Count can be set only in a virtual list box (Style ' +
      'lbVirtual or lbVirtualOwnerDraw); in any other Style the rows are Items.');
  if AValue < 0 then AValue := 0;
  if AValue = FVirtualCount then Exit;
  FVirtualCount := AValue;
  { Rows past the new end are gone, and a selection, caret or hover on one with them -- quietly,
    as when Items loses a row (#123): the application changed its data, the user did nothing. }
  if FItemIndex >= AValue then FItemIndex := -1;
  if FSelAnchor >= AValue then FSelAnchor := -1;
  if FHoverRow >= AValue then FHoverRow := -1;
  EnsureSelectedLen;
  if FTopIndex > MaxTopIndex then FTopIndex := MaxTopIndex;
  UpdateScrollBar;
  Invalidate;
end;

function TTyCustomListBox.DoGetData(AIndex: Integer): string;
begin
  Result := '';
  if Assigned(FOnData) then FOnData(Self, AIndex, Result);
end;

function TTyCustomListBox.DoGetDataObject(AIndex: Integer): TObject;
begin
  Result := nil;
  if Assigned(FOnDataObject) then FOnDataObject(Self, AIndex, Result);
end;

procedure TTyCustomListBox.SetColumns(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FColumns = AValue then Exit;
  FColumns := AValue;
  { The two layouts count TopIndex differently -- a column's first row in columns, any row
    outside them -- so the view starts over from the selection. }
  FHOffset := 0;
  if (FColumns > 0) and (FScrollBar <> nil) then FScrollBar.Visible := False;
  UpdateScrollBar;
  EnsureSelectionVisible;
  UpdateScrollBar;
  Invalidate;
end;

procedure TTyCustomListBox.SetTabWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FTabWidth = AValue then Exit;
  FTabWidth := AValue;
  Invalidate;
end;

procedure TTyCustomListBox.SetOnDrawItem(const AValue: TTyDrawItemEvent);
begin
  { Assigning or clearing the handler switches an owner-draw Style between the application's
    rows and the box's own, so it repaints, as the combo box's does. }
  FOnDrawItem := AValue;
  Invalidate;
end;

procedure TTyCustomListBox.SetOnMeasureItem(const AValue: TTyMeasureItemEvent);
begin
  { Every row height may have changed: settle the bars on the new ones. }
  FOnMeasureItem := AValue;
  if FTopIndex > MaxTopIndex then FTopIndex := MaxTopIndex;
  UpdateScrollBar;
  Invalidate;
end;

function TTyCustomListBox.OwnerDrawsItems: Boolean;
begin
  Result := (FStyle in [lbOwnerDrawFixed, lbOwnerDrawVariable, lbVirtualOwnerDraw])
    and Assigned(FOnDrawItem);
end;

procedure TTyCustomListBox.DrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
  AState: TOwnerDrawState);
begin
  if Assigned(FOnDrawItem) then
    FOnDrawItem(Self, ACanvas, Index, ARect, AState)
  else
    DefaultDrawItem(ACanvas, Index, ARect, AState);
end;

function TTyCustomListBox.OwnerDrawStateOf(AIndex: Integer): TOwnerDrawState;
var
  st: TTyStateSet;
begin
  { What a native list box puts in DRAWITEMSTRUCT.itemState, read off the box: selected,
    the caret row of a focused box, hot under the pointer, and grayed for a row or a box that
    is off. Always odBackgroundPainted: RenderTo filled the row before it was collected. }
  Result := [odBackgroundPainted];
  { The row's own say first, as the paint asks it (ItemStatesFor): a check list's caption
    takes no hover, a row that is off neither. }
  if GetSelected(AIndex) then st := [tysActive]
  else if AIndex = FHoverRow then st := [tysHover]
  else st := [tysNormal];
  st := ItemStatesFor(AIndex, st);
  if GetSelected(AIndex) then Include(Result, odSelected)
  else if tysHover in st then Include(Result, odHotLight);
  if (AIndex = FItemIndex) and (tysFocused in CurrentStates) then Include(Result, odFocused);
  if (tysDisabled in st) or not IsEnabled then
    Result := Result + [odDisabled, odGrayed];
end;

procedure TTyCustomListBox.QueueOwnerDraw(const ARect: TRect; AIndex: Integer;
  const AStyle: TTyStyleSet);
var
  d: TOwnerDrawRow;
  c: TTyColor;
  a: Integer;

  function Mix(AOver, AUnder: Integer): Integer;
  begin
    Result := (AOver * a + AUnder * (255 - a) + 127) div 255;
  end;

begin
  d.R := ARect;
  d.Index := AIndex;
  d.State := OwnerDrawStateOf(AIndex);
  { The canvas is handed over dressed as the row: its font and ink, and its ground -- the
    colour the row's fill shows over the box (a selected row's highlight, a hovered row's
    wash, a header's band), the box's where the row has none -- so a handler written for
    VCL's prepared canvas, FillRect and TextOut, paints the colours the box would. }
  d.FontName := AStyle.FontName;
  d.FontSize := ResolveFontSize(AStyle);
  d.FontWeight := AStyle.FontWeight;
  d.Ink := TyColorToLCL(AStyle.TextColor);
  d.Ground := FDrawGround;
  if (tpBackground in AStyle.Present) and (AStyle.Background.Kind = tfkSolid) then
  begin
    c := AStyle.Background.Color;
    a := TyAlphaOf(c);
    if a > 0 then
      d.Ground := RGBToColor(Mix(TyRedOf(c), Red(FDrawGround)),
        Mix(TyGreenOf(c), Green(FDrawGround)), Mix(TyBlueOf(c), Blue(FDrawGround)));
  end;
  if FDrawQueueCount = Length(FDrawQueue) then
    SetLength(FDrawQueue, Length(FDrawQueue) + 16);
  FDrawQueue[FDrawQueueCount] := d;
  Inc(FDrawQueueCount);
end;

procedure TTyCustomListBox.DispatchOwnerDraw(ACanvas: TCanvas; const AOrigin: TPoint;
  const AClip: TRect);
var
  k, a: Integer;
  R: TRect;
  base, ink, ground: TColor;

  { AColor as the box's dimming shows it: mixed towards the colour EndPaint dimmed the box
    towards (the parent's), or towards the box's own ground where it only lowered the alpha. }
  function Dimmed(AColor: TColor): TColor;
  begin
    if a >= 255 then Exit(AColor);
    Result := RGBToColor(
      (Red(AColor) * a + Red(base) * (255 - a) + 127) div 255,
      (Green(AColor) * a + Green(base) * (255 - a) + 127) div 255,
      (Blue(AColor) * a + Blue(base) * (255 - a) + 127) div 255);
  end;

begin
  { A disabled box (its style's opacity, :disabled's) was dimmed by EndPaint, before any
    handler ran: the colours handed over are dimmed by the same amount, so a handler that
    paints with the canvas it was given looks as disabled as the box's own rows. Colours a
    handler picks for itself are its own; reading its output back to dim it is not something
    every widgetset's paint canvas allows. }
  a := Round(FDrawOpacity * 255);
  if a < 0 then a := 0;
  if TyAlphaOf(FDrawDimBase) > 0 then base := TyColorToLCL(FDrawDimBase) else base := FDrawGround;
  { --- the application's pass, on the COMPOSITED canvas --------------------------------
    The per-row bracket is Canvas.SaveHandleState / RestoreHandleState and NOT raw
    SaveDC / RestoreDC: an LCL TCanvas caches which of its objects it believes are selected,
    and after a raw RestoreDC a handler assigning the same Font.Color it assigned on the row
    before gets a silent no-op and inks with whatever the restore put back. The combo box's
    DispatchRowOwnerDraw says the rest, and fixed the same defect in the tree and the menu.
    The rects are painter-local: offset into the canvas, clip each to the interior and to
    itself, so no handler reaches its neighbour or the frame. }
  for k := 0 to FDrawQueueCount - 1 do
  begin
    R := FDrawQueue[k].R;
    Types.OffsetRect(R, AOrigin.X, AOrigin.Y);
    ACanvas.SaveHandleState;
    try
      IntersectClipRect(ACanvas.Handle, AOrigin.X + AClip.Left, AOrigin.Y + AClip.Top,
        AOrigin.X + AClip.Right, AOrigin.Y + AClip.Bottom);
      IntersectClipRect(ACanvas.Handle, R.Left, R.Top, R.Right, R.Bottom);
      ink := Dimmed(FDrawQueue[k].Ink);
      ground := Dimmed(FDrawQueue[k].Ground);
      ACanvas.Brush.Style := bsSolid;
      ACanvas.Brush.Color := ground;
      { The font the box draws the row's text in, set up the way the painter's text is
        measured (face, pixel height at this scale, style) -- so a handler's TextOut is the
        size the box's own rows are. }
      TyConfigureMeasureFont(ACanvas, FDrawQueue[k].FontName, FDrawQueue[k].FontSize,
        FDrawQueue[k].FontWeight, FDrawPPI);
      ACanvas.Font.Color := ink;
      DrawItem(ACanvas, FDrawQueue[k].Index, R, FDrawQueue[k].State);
    finally
      ACanvas.RestoreHandleState;
    end;
  end;
  FDrawQueueCount := 0;
end;

procedure TTyCustomListBox.DefaultDrawItem(ACanvas: TCanvas; Index: Integer; ARect: TRect;
  AState: TOwnerDrawState);
var
  P: TTyPainter;
  st: TTyStateSet;
  s, bs: TTyStyleSet;
  r: TRect;
  a: Integer;
  base: TTyColor;

  function Dim(C: TTyColor): TTyColor;
  begin
    Result := TyRGBA(
      (TyRedOf(C) * a + TyRedOf(base) * (255 - a) + 127) div 255,
      (TyGreenOf(C) * a + TyGreenOf(base) * (255 - a) + 127) div 255,
      (TyBlueOf(C) * a + TyBlueOf(base) * (255 - a) + 127) div 255,
      TyAlphaOf(C));
  end;

begin
  if (ACanvas = nil) or (Index < 0) or (Index >= FItems.Count)
     or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  { The look the box gives a row in that state: selected, hot, or at rest -- and whatever the
    row's own condition adds (a check list row that is off). }
  if odSelected in AState then st := [tysActive]
  else if odHotLight in AState then st := [tysHover]
  else st := [tysNormal];
  st := ItemStatesFor(Index, st);
  s := ItemContentStyle(Index,
    PartStyle(GetItemStyleTypeKey, '', st, not (tysActive in st)));
  { Dimmed as the box dims itself (:disabled's opacity): EndPaint mixes the box towards its
    parent's ground (TyApplyStyleOpacity), so the row's colours are mixed towards the same
    one here -- the text then comes out the colour the box's own text does. Not through the
    painter's Opacity: towards an opaque base it would cover the row ground already on the
    canvas, and by alpha alone it would come out paler than the box. }
  bs := CurrentStyle;
  if (tpOpacity in bs.Present) and (bs.Opacity < 1) then
  begin
    a := Round(bs.Opacity * 255);
    if not TyResolveParentBg(Self, base) then
      if tpBackground in bs.Present then base := bs.Background.Color
      else base := TyRGBA(255, 255, 255, 255);
    s.TextColor := Dim(s.TextColor);
    s.Background.Color := Dim(s.Background.Color);
  end;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, Font.PixelsPerInch);
    r := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    if not (odBackgroundPainted in AState) and (tpBackground in s.Present) then
      P.FillBackground(r, s.Background, 0);
    PaintItemDefault(P, r, Index, s);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomListBox.Clear;
begin
  { A convenience alias, and honestly nothing more: Items.Clear fires ItemsChanged, which
    already resizes the FSelected bitmap, clamps a now-out-of-range ItemIndex to -1 and
    pulls TopIndex back. Re-doing any of that here would be dead code that reads like a
    safeguard. What Clear buys is the NAME -- `Lb.Clear` is what ported code writes.
    No OnChange: LCL's Clear does not report a selection change either, and a caller who
    just emptied the list does not need to be told the selection went with it. }
  FItems.Clear;
  UpdateScrollBar;
end;

procedure TTyCustomListBox.AddItem(const AItem: string; AnObject: TObject);
begin
  FItems.AddObject(AItem, AnObject);
end;

function TTyCustomListBox.ItemRect(AIndex: Integer): TRect;
var
  i, rowTop, rpc, colW, rowH, vc, x, l, r: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  if FColumns > 0 then
  begin
    { The row's cell: its column counted from the first one shown (negative or past the last
      when it is scrolled out), its row within the column. RenderTo lays the cells out the
      same way, and GetIndexAtXY is the inverse. }
    rpc := RowsPerColumn;
    rowH := ScaledRowHeight(0);
    colW := ColumnWidthPx(ClientWidth, Font.PixelsPerInch);
    RowViewportBounds(ClientWidth, Font.PixelsPerInch, l, r);
    vc := AIndex div rpc - FTopIndex div rpc;
    if RtlRowLayout then x := r - (vc + 1) * colW else x := l + vc * colW;
    rowTop := ContentTopOffset + (AIndex mod rpc) * rowH;
    Exit(Rect(x, rowTop, x + colW, rowTop + rowH));
  end;
  { The inverse of RowAtY, deliberately -- one accumulation of the same per-row heights, so
    what a caller is told and what gets painted cannot drift. }
  rowTop := ContentTopOffset;
  if AIndex >= FTopIndex then
    for i := FTopIndex to AIndex - 1 do Inc(rowTop, ScaledRowHeight(i))
  else
    for i := AIndex to FTopIndex - 1 do Dec(rowTop, ScaledRowHeight(i));
  Result := Rect(0, rowTop, ClientWidth, rowTop + ScaledRowHeight(AIndex));
end;

function TTyCustomListBox.GetIndexAtY(AY: Integer): Integer;
begin
  Result := RowAtY(AY);
end;

function TTyCustomListBox.GetIndexAtXY(X, Y: Integer): Integer;
var
  rpc, rowH, colW, d, dx, row, col, l, r: Integer;
begin
  if FColumns = 0 then Exit(RowAtY(Y));
  { ItemRect's inverse. `div` truncates toward zero, so a pointer in the top padding band
    or the leading one reads as the first row / column, as RowAtY's does; the band under the
    last whole row and the sliver past the last column are no row. }
  rpc := RowsPerColumn;
  rowH := ScaledRowHeight(0);
  d := Y - ContentTopOffset;
  if (d < 0) and (HeaderHeightAt(Font.PixelsPerInch) > 0) then Exit(-1);
  row := d div rowH;
  if (d <= -rowH) or (row >= rpc) then Exit(-1);
  colW := ColumnWidthPx(ClientWidth, Font.PixelsPerInch);
  RowViewportBounds(ClientWidth, Font.PixelsPerInch, l, r);
  if RtlRowLayout then dx := r - 1 - X else dx := X - l;
  col := dx div colW;
  if (dx <= -colW) or (col >= FColumns) then Exit(-1);
  Result := (FTopIndex div rpc + col) * rpc + row;
  if (Result < 0) or (Result >= FItems.Count) then Result := -1;
end;

function TTyCustomListBox.ItemAtPos(const APos: TPoint; AExisting: Boolean): Integer;
begin
  Result := GetIndexAtXY(APos.X, APos.Y);
  if (Result < 0) and not AExisting and PtInRect(ClientRect, APos) then
    Result := FItems.Count;
end;

function TTyCustomListBox.DeleteSelected: Integer;
var
  i: Integer;
begin
  Result := 0;
  { A virtual list's rows are the application's to delete (and then to recount): nothing
    here to remove. }
  if IsVirtual then Exit;
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    { Back to front: deleting row i shifts every row after it, so forward iteration would
      delete the wrong rows the moment it removed the first one. }
    for i := High(FSelected) downto 0 do
      if (i < FItems.Count) and FSelected[i] then
      begin
        FItems.Delete(i);
        Inc(Result);
      end;
    SetLength(FSelected, 0);
    EnsureSelectedLen;
    FItemIndex := -1;
  end
  else if (FItemIndex >= 0) and (FItemIndex < FItems.Count) then
  begin
    FItems.Delete(FItemIndex);
    FItemIndex := -1;
    Result := 1;
  end;
  if Result > 0 then
  begin
    if FTopIndex > MaxTopIndex then FTopIndex := MaxTopIndex;   // #164: it went back to the top
    UpdateScrollBar;
    Invalidate;
    FireSelectionChanged;
  end;
end;

procedure TTyCustomListBox.SelectRange(ALow, AHigh: Integer; ASelected: Boolean);
var
  i, lo, hi: Integer;
  moved: Boolean;
begin
  if not FMultiSelect then Exit;
  lo := ALow; hi := AHigh;
  if lo > hi then begin i := lo; lo := hi; hi := i; end;
  if lo < 0 then lo := 0;
  if hi > FItems.Count - 1 then hi := FItems.Count - 1;
  EnsureSelectedLen;
  moved := False;
  for i := lo to hi do
    if (i <= High(FSelected)) and (FSelected[i] <> ASelected)
       and ((not ASelected) or RowSelectable(i)) then
    begin
      FSelected[i] := ASelected;
      moved := True;
    end;
  if moved then
  begin
    Invalidate;
    FireSelectionChanged;
  end;
end;

function TTyCustomListBox.GetSelectedText: string;
var
  i: Integer;
begin
  Result := '';
  if FMultiSelect then
  begin
    EnsureSelectedLen;
    for i := 0 to FItems.Count - 1 do
      if (i <= High(FSelected)) and FSelected[i] then
      begin
        if Result <> '' then Result := Result + LineEnding;
        Result := Result + FItems[i];
      end;
  end
  else if (FItemIndex >= 0) and (FItemIndex < FItems.Count) then
    Result := FItems[FItemIndex];
end;

function TTyCustomListBox.RowAtY(AY: Integer): Integer;
var
  d, h, idx: Integer;
begin
  d := AY - ContentTopOffset;
  if (d < 0) and (HeaderHeightAt(Font.PixelsPerInch) > 0) then Exit(-1);
  idx := FTopIndex;
  if d >= 0 then
  begin
    { Walk DOWN, one row's own height at a time. With one height for every row this is the
      division it replaces; with per-row heights it is the only thing that can be right. }
    while True do
    begin
      h := ScaledRowHeight(idx);
      if d < h then Break;
      Dec(d, h);
      Inc(idx);
      if idx > FItems.Count then Break;   // ran off the list; the range check below rejects it
    end;
  end
  else
  begin
    { Walk UP, reproducing what Pascal's `div` did on the negative side: it truncates
      TOWARD ZERO, so a PARTIAL row above the first one still read as the first one -- the
      top padding band clamping to row 0 is exactly that, and a test pins it. Count only
      WHOLE rows going up. }
    d := -d;
    while d > 0 do
    begin
      h := ScaledRowHeight(idx - 1);
      if d < h then Break;
      Dec(d, h);
      Dec(idx);
    end;
  end;
  Result := idx;
  if (Result < 0) or (Result >= FItems.Count) then Result := -1;
end;

function TTyCustomListBox.HeaderHeightAt(APPI: Integer): Integer;
begin
  Result := 0;
end;

procedure TTyCustomListBox.PaintHeader(P: TTyPainter; const ARect: TRect);
begin
end;

function TTyCustomListBox.ContentTopOffset: Integer;
begin
  { Same scale RenderTo uses (P.Scale = MulDiv(x, APPI, 96)); Font.PixelsPerInch tracks APPI. }
  Result := MulDiv(CurrentStyle.Padding.Top, Font.PixelsPerInch, 96)
    + HeaderHeightAt(Font.PixelsPerInch);
end;

function TTyCustomListBox.RtlRowLayout: Boolean;
begin
  Result := IsRightToLeft;
end;

procedure TTyCustomListBox.RowViewportBounds(AWidth, APPI: Integer; out ALeft, ARight: Integer);
var
  S: TTyStyleSet;
  sb: Integer;
begin
  S := CurrentStyle;
  ALeft  := MulDiv(S.Padding.Left,  APPI, 96);
  ARight := AWidth - MulDiv(S.Padding.Right, APPI, 96);
  { The gutter a VISIBLE bar owns, taken off the side the bar is actually docked to (see
    UpdateScrollBar, which docks it). Take it off the wrong side and the rows run underneath
    the bar while a strip of empty box sits opposite. }
  sb := 0;
  if (FScrollBar <> nil) and FScrollBar.Visible then
    sb := MulDiv(ActiveController.Metric('--scrollbar-size', TyScrollbarSize), APPI, 96);
  if RtlRowLayout then
    Inc(ALeft, sb)
  else
    Dec(ARight, sb);
  if ARight < ALeft then ARight := ALeft;
end;

procedure TTyCustomListBox.RowContentBounds(AWidth, APPI: Integer; out ALeft, ARight: Integer);
var
  viewW, contentW: Integer;
begin
  RowViewportBounds(AWidth, APPI, ALeft, ARight);
  { --- horizontal scrolling, both halves of it ----------------------------------------
    The row EXTENDS along the scrolled axis to the CONTENT width -- a row still cut at the
    viewport would have nothing to scroll to, which is the whole complaint -- and its
    ORIGIN follows the offset. Which end moves is a reading-direction question: left to
    right the content starts at the left and slides left, right to left it starts at the
    right and slides right, so in both cases it is the LEADING edge that the offset moves
    and the trailing one that runs off the box. RenderTo hard-clips the rows to the box
    interior, so what now hangs past the viewport is simply not painted.

    Inert while ScrollWidth is 0 or no wider than the box: the rows come back byte for byte
    what they were, which is what keeps every list that never asked for this unchanged. }
  viewW := ARight - ALeft;
  contentW := MulDiv(FScrollWidth, APPI, 96);
  { In columns the far edge this extends is never read: a column is laid out from the
    leading edge, which only the offset moves, and UpdateScrollBar keeps that at 0 there. }
  if contentW <= viewW then Exit;
  if RtlRowLayout then
  begin
    Inc(ARight, FHOffset);
    ALeft := ARight - contentW;
  end
  else
  begin
    Dec(ALeft, FHOffset);
    ARight := ALeft + contentW;
  end;
end;

procedure TTyCustomListBox.CMBiDiModeChanged(var Message: TLMessage);
begin
  inherited;          // LCL invalidates, tells the children and calls AdjustSize
  UpdateScrollBar;    // and then the bar has to actually change edges
  Invalidate;
end;

procedure TTyCustomListBox.SetItemIndexSilent(const AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    FItemIndex := AIndex
  else
    FItemIndex := -1;
end;

procedure TTyCustomListBox.SetSelectedSilent(AIndex: Integer; AValue: Boolean);
begin
  if not FMultiSelect or (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  EnsureSelectedLen;
  FSelected[AIndex] := AValue;
end;

procedure TTyCustomListBox.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomListBox.SimulateKeyDown(AKey: Word);
begin
  KeyDown(AKey, []);
end;

end.
