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

  TTyCustomListBox = class(TTyCustomControl, ITyScrollBarFrameHost)
  private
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
    { Device-Y offset where row 0 begins = the listbox padding-top, scaled. Row hit-tests
      (MouseDown/MouseMove/RowAtY) subtract it so clicks agree with the painted row positions
      (RenderTo draws the first row at ContentRect.Top = padding-top, not at Y=0). }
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
    function Count: Integer;
    { Row geometry, published as the paint sees it. ItemRect is the device-px rect row
      AIndex is painted in (empty when the row is scrolled out of view), GetIndexAtY the
      inverse. Both route through the same RowAtY/ScaledItemHeight the painter uses, so a
      caller placing an editor or a popup over a row lands where the row actually is. }
    function ItemRect(AIndex: Integer): TRect;
    function GetIndexAtY(AY: Integer): Integer;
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
    property Items;
    property ItemIndex;
    property MultiSelect;
    property ExtendedSelect;
    property Sorted;
    property ItemHeight;
    property ScrollWidth;
    property ScrollBarAutoHide;
    property TopIndex;
    property OnChange;
    property OnSelectionChange;
    property Align;
    property Anchors;
  end;

implementation

uses
  LazUTF8;

function IfThenIdx(ACond: Boolean; ATrue, AFalse: Integer): Integer;
begin if ACond then Result := ATrue else Result := AFalse; end;

type
  { Items' own class: TStringList's change notification says only THAT the list changed, so
    an insert or a delete could not move the selection with the rows (#123). }
  TTyListBoxItems = class(TStringList)
  private
    FBox: TTyCustomListBox;
  protected
    procedure InsertItem(Index: Integer; const S: string; O: TObject); override;
  public
    constructor Create(ABox: TTyCustomListBox);
    procedure Delete(Index: Integer); override;
    procedure Clear; override;
  end;

constructor TTyListBoxItems.Create(ABox: TTyCustomListBox);
begin
  inherited Create;
  FBox := ABox;
end;

procedure TTyListBoxItems.InsertItem(Index: Integer; const S: string; O: TObject);
begin
  FBox.RowInserting(Index);
  inherited InsertItem(Index, S, O);
end;

procedure TTyListBoxItems.Delete(Index: Integer);
begin
  if (Index >= 0) and (Index < Count) then
    FBox.RowDeleting(Index);
  inherited Delete(Index);
end;

procedure TTyListBoxItems.Clear;
begin
  if Count > 0 then
    FBox.RowsClearing;
  inherited Clear;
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
  SelectItem(AValue);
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
  Result := FItems.Count - RowsFittingBackIn(FItems.Count - 1, ViewportHeight);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomListBox.SetTopIndex(const AValue: Integer);
var
  Clamped: Integer;
begin
  Clamped := AValue;
  if Clamped < 0 then Clamped := 0;
  if Clamped > MaxTopIndex then Clamped := MaxTopIndex;
  if FTopIndex = Clamped then Exit;
  FTopIndex := Clamped;
  // Sync scrollbar position (guard reentrancy)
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
begin
  Result := GetItemHeight;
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
  Dec(Result, MulDiv(S.Padding.Top, PPI, 96) + MulDiv(S.Padding.Bottom, PPI, 96));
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
  Result := RowsFittingIn(FTopIndex, ViewportHeight);
end;

procedure TTyCustomListBox.EnsureSelectionVisible;
var
  VR: Integer;
begin
  if FItemIndex < 0 then Exit;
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
end;

procedure TTyCustomListBox.RowsClearing;
begin
  SetLength(FSelected, 0);
  FItemIndex := -1;
  FSelAnchor := -1;
end;

function TTyCustomListBox.RowSelectable(AIndex: Integer): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex < FItems.Count);
end;

function TTyCustomListBox.FocusTarget(ATarget: Integer): Integer;
begin
  Result := ATarget;
end;

function TTyCustomListBox.ItemsStored: Boolean;
begin
  Result := FItemsStreamed;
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
  padV := MulDiv(S.Padding.Top, PPI, 96) + MulDiv(S.Padding.Bottom, PPI, 96);
  extentW := MulDiv(FScrollWidth, PPI, 96);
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
    wantV := FItems.Count > RowsFittingIn(FTopIndex, availH);
  end;

  { --- COMMIT BOTH BARS' VISIBILITY BEFORE EITHER RANGE IS COMPUTED --------------------
    ViewportHeight reads the horizontal bar's Visible and RowViewportBounds reads the
    vertical one's, so a range worked out while one of them was still carrying its previous
    state would be measured against the wrong viewport. }
  if wantH then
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
    FHScrollBar.Height := thick;
    FHScrollBar.Controller := Self.Controller;
    FHScrollBar.Visible := True;
  end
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
var RowTotal, NewFocus, VR: Integer; Extend: Boolean;
  procedure MoveFocus(ATarget: Integer);
  begin
    if ATarget < 0 then ATarget := 0;
    if ATarget > RowTotal - 1 then ATarget := RowTotal - 1;
    NewFocus := ATarget;
  end;
begin
  { #164: sideways while there is something to the side -- the keys of Shift+wheel. }
  if (Key = VK_LEFT) or (Key = VK_RIGHT) then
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
      a second copy of the arithmetic could use, and there never should have been two. }
    Row := RowAtY(Y);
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
    { Past the top or the bottom it reaches for the row beyond the view, which scrolls it in. }
    dragRow := RowAtY(Y);
    if Y < ContentTopOffset then
      dragRow := FTopIndex - 1
    else if dragRow < 0 then
      dragRow := FTopIndex + VisibleRows;
    if dragRow < 0 then dragRow := 0;
    if dragRow > FItems.Count - 1 then dragRow := FItems.Count - 1;
    DragSelectTo(dragRow);
  end;
  NewRow := RowAtY(Y);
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
  BoxStyle, RowStyle: TTyStyleSet;
  R, ContentRect, RowRect: TRect;
  SBWidth, SBHeight, SH, i, LastRow, rowTop: Integer;
  cLeft, cRight, leadSB, trailSB: Integer;
  ItemStates: TTyStateSet;
  capR, fillTop, fillBottom, inset, insetLogical: Integer;
  contentFills: Boolean;
  rowCorners: TTyCorners;
  savedClip: TRect;
  caretR: TRect;
  caretInk: TTyColor;
begin
  // Keep scrollbar in sync (cheap; catches external Items.Add calls)
  UpdateScrollBar;

  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    BoxStyle := ScrollBarFrameStyle;
    DrawFrame(P, R, BoxStyle);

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

    LastRow := FTopIndex + VisibleRows - 1;
    if LastRow >= FItems.Count - 1 then
      LastRow := FItems.Count - 1;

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
    P.Bitmap.ClipRect := P.Dev(Rect(R.Left + inset, R.Top + inset, R.Right - inset,
      R.Bottom - inset - SBHeight));   // the layer counts device pixels (#83)

    { Asked ONCE, not once per row: with per-row heights the answer is a walk, and inside the
      loop it would turn one screenful of paint into a walk per row. It cannot change
      mid-loop -- nothing in the loop touches Items or a row height. }
    contentFills := ContentFillsHeight(ContentRect.Bottom - ContentRect.Top, APPI);

    caretR := Rect(0, 0, 0, 0);
    caretInk := BoxStyle.TextColor;
    rowTop := ContentRect.Top;
    for i := FTopIndex to LastRow do
    begin
      SH := ScaledRowHeightAt(i, APPI);
      // Determine item states
      ItemStates := [];
      if (FMultiSelect and GetSelected(i)) or ((not FMultiSelect) and (i = FItemIndex)) then
        Include(ItemStates, tysActive)
      else if i = FHoverRow then
        Include(ItemStates, tysHover)
      else
        Include(ItemStates, tysNormal);
      ItemStates := ItemStatesFor(i, ItemStates);

      // Resolve the row style for this row ('TyListItem', or the descendant's own key)
      RowStyle := PartStyle(GetItemStyleTypeKey, '', ItemStates,
        not (tysActive in ItemStates));   // the list's font (#113); a selected row keeps its ink

      // Row rect: the content width (RowContentBounds already gave up the bar's gutter on
      // whichever side the bar is on), height = scaledItemHeight
      RowRect := Rect(ContentRect.Left, rowTop, ContentRect.Right, rowTop + SH);

      // Fill row background if the style has one. The highlight spans the full interior
      // width (to the edges, minus the scrollbar). The first/last rows extend to the listbox
      // edge and round their OUTER corners by the listbox radius so the fill reaches the
      // rounded corner exactly (no gap); only when the list actually FILLS the box does the
      // last item cap+extend its bottom (else a short list's last row would bleed into the
      // empty space below). The border is re-stroked ON TOP after the loop, so a highlight
      // reaching the edge never covers it (no overlap). Middle rows are square.
      if tpBackground in RowStyle.Present then
      begin
        // Fill the INTERIOR width (flush to the inner border, minus the scrollbar). The
        // first/last rows extend to the inner border edge and cap their outer corners
        // CONCENTRIC with the rounded border (radius - border width) so they nest exactly;
        // only when the list FILLS the box does the last item cap+extend its bottom (else a
        // short list's last row would bleed into the empty space below). Middle rows square.
        capR := BoxStyle.BorderRadius - insetLogical;
        if capR < 0 then capR := 0;
        fillTop := RowRect.Top;
        fillBottom := RowRect.Bottom;
        rowCorners := TyCorners(0, 0, 0, 0);
        if i = 0 then
        begin
          fillTop := R.Top + inset;
          rowCorners.TL := capR; rowCorners.TR := capR;
        end;
        if (i = FItems.Count - 1) and contentFills then
        begin
          fillBottom := R.Bottom - inset - SBHeight;
          rowCorners.BR := capR; rowCorners.BL := capR;
        end;
        P.FillBackground(Rect(R.Left + inset + leadSB, fillTop, R.Right - inset - trailSB, fillBottom),
          RowStyle.Background, rowCorners);
      end;

      // Per-item content (default: the text; a subclass draws a swatch/glyph + text).
      PaintItemContent(P, RowRect, i, RowStyle);
      if i = FItemIndex then
      begin
        caretR := Rect(R.Left + inset + leadSB, RowRect.Top, R.Right - inset - trailSB, RowRect.Bottom);
        caretInk := RowStyle.TextColor;
      end;
      Inc(rowTop, SH);
    end;

    { #164: with several rows selectable the selection does not say where the keys are, so the
      caret row is outlined while the box has the focus, as a native list box draws its focus
      rectangle -- in the box's focus ring colour, or the row's ink where the theme has none. }
    if FMultiSelect and (tysFocused in CurrentStates) and not IsRectEmpty(caretR) then
    begin
      if (tpOutline in BoxStyle.Present) and (BoxStyle.OutlineWidth > 0) then
        caretInk := BoxStyle.OutlineColor;
      P.StrokeBorder(caretR, 0, 1, caretInk);
    end;
    P.Bitmap.ClipRect := savedClip;   // restore (rows were clipped to the interior)

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomListBox.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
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
    textR := Rect(ARowRect.Left  + P.Scale(AStyle.Padding.Right), ARowRect.Top,
                  ARowRect.Right - P.Scale(AStyle.Padding.Left),  ARowRect.Bottom)
  else
    textR := Rect(ARowRect.Left  + P.Scale(AStyle.Padding.Left),  ARowRect.Top,
                  ARowRect.Right - P.Scale(AStyle.Padding.Right), ARowRect.Bottom);
  P.DrawText(
    textR,
    FItems[AIndex],
    AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
    AStyle.TextColor,
    BidiFlipAlignment(taLeftJustify, RtlRowLayout), tlCenter, True
  );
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

function TTyCustomListBox.Count: Integer;
begin
  Result := FItems.Count;
end;

function TTyCustomListBox.ItemRect(AIndex: Integer): TRect;
var
  i, rowTop: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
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

function TTyCustomListBox.DeleteSelected: Integer;
var
  i: Integer;
begin
  Result := 0;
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

function TTyCustomListBox.ContentTopOffset: Integer;
begin
  { Same scale RenderTo uses (P.Scale = MulDiv(x, APPI, 96)); Font.PixelsPerInch tracks APPI. }
  Result := MulDiv(CurrentStyle.Padding.Top, Font.PixelsPerInch, 96);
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
