unit tyControls.RadioGroup;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, LCLType, LMessages, ExtCtrls,
  tyControls.Base, tyControls.Controller, tyControls.GroupBox, tyControls.CheckBox;
type
  { TTyRadioGroup — a titled frame (descends from TTyCustomGroupBox, so it inherits the themed
    caption band + the AdjustClientRect inset) that AUTO-POPULATES one TTyRadioButton
    child per line of Items. The radios all share this control's Parent scope (they are
    parented to Self, GroupIndex 0), so they are mutually exclusive via the base
    TTyRadioButton.UncheckSiblings — no extra grouping is needed.

    The children are INTERNAL helper controls: created owned by Self, flagged
    csNoDesignVisible so they never leak into the IDE object tree, and rebuilt whenever
    Items changes. ItemIndex reads the checked child's index and writes by checking that
    child; OnSelectionChanged fires when the selection changes via a click.

    Layout fills across Columns columns in the order ColumnLayout names -- across each row
    first by default, which is what LCL's TRadioGroup does (ColumnLayout
    = clHorizontalThenVertical, extctrls.pp:777). The geometry is a pure unit-level function
    (TyRadioGroupCellRect) so it is headless-testable in isolation; the row PITCH it tiles
    with is a second pure function shared with TTyCheckGroup (TyGroupRowPitch, in
    tyControls.GroupBox) -- see RowPitch below for why the pitch is not simply the token.

    THE RING AND THE DOT ARE ONE GESTURE. Two separate defects used to pull them apart, and
    both are worth knowing about before touching this file:
      * a click moved the DOT but not the RING (only the second click moved it) -- the group
        hands out a single tab stop and TTyCustomControl.MouseDown gates focus-on-click on
        it; see ItemMouseDown;
      * the ring's bottom edge was CLIPPED by the row below it -- the pitch was shorter than
        the children LCL was clamping into it; see RowPitch.
    Neither is visible from the headless suite (no caret on a form that was never shown, and
    the test process measures the caption font short enough that the overlap cannot arise).
    The real-window half was verified on a real machine during development and is not
    optional cover. }
  TTyCustomRadioGroup = class(TTyCustomGroupBox)
  private
    FItems: TStrings;
    FColumns: Integer;
    FColumnLayout: TColumnLayout;
    FWordWrap: Boolean;
    FButtons: array of TTyRadioButton;
    FOnSelectionChanged: TNotifyEvent;
    FOnItemEnter: TNotifyEvent;
    FOnItemExit: TNotifyEvent;
    FRebuilding: Boolean;      // re-entrancy guard for RebuildButtons
    FUpdatingIndex: Boolean;   // re-entrancy guard for the child OnChange router
    { An ItemIndex read from a form file before the Items it points into; Loaded applies it.
      See SetItemIndex. }
    FStreamedItemIndex: Integer;
    FHasStreamedItemIndex: Boolean;
    FInItemEvent: Integer;     // > 0 while an event relayed from a child runs (see RetireButton)
    procedure SetItems(AValue: TStrings);
    procedure ItemsChanged(Sender: TObject);
    procedure SetColumns(AValue: Integer);
    procedure SetColumnLayout(AValue: TColumnLayout);
    procedure SetWordWrap(AValue: Boolean);
    function GetItemIndex: Integer;
    procedure SetItemIndex(AValue: Integer);
    function GetButton(AIndex: Integer): TTyRadioButton;
    procedure RaiseIndexOutOfBounds(AIndex: Integer);
    procedure ClearButtons;
    procedure RetireButton(AButton: TTyRadioButton);
    procedure RebuildButtons;
    procedure LayoutButtons;
    procedure ChildChanged(Sender: TObject);
    procedure NotifySelection;
    procedure UpdateTabStops;
    { The row PITCH the grid tiles with, in device pixels.

      --row-height is the theme's say in it, but it is only the FLOOR-of-taste: the hosted
      radio has its own minimum height (caption line + the themed --pad-control, never less
      than --radio-size; TTyRadioButton.UpdateSizeConstraints), LCL clamps every SetBounds
      up to Constraints.MinHeight, and a pitch shorter than that clamp does not produce
      shorter rows -- it produces OVERLAPPING ones. On the default light theme at 96ppi the
      token says 22 and the radio's own minimum is 25, so consecutive rows used to overlap
      by 3px; the next row is a LATER sibling and therefore higher in the z-order, so it
      painted over the bottom 3px of the row above -- taking the whole bottom edge of the
      2px :focus ring with it. That is the "the ring is cut off along the bottom" report,
      and it is invisible on the LAST row (nothing below it to paint over it), which is why
      only a probe at the row BOUNDARY finds it.
      Both halves stay theme-driven: the token is a token, and the floor is derived from the
      radio's own themed metrics. No pixel constant is introduced here. }
    function RowPitch: Integer;
    { Move the selection one cell in the direction (AHorzDiff, AVertDiff), honouring
      ColumnLayout, skipping items that cannot take it, and focusing the one it lands on.
      See ItemKeyDown for why this is the group's job and not the radio's. }
    procedure MoveSelection(AHorzDiff, AVertDiff: Integer);
    { The four child-key relays. The group never holds focus -- its whole surface is covered
      by its children -- so without these its OnKeyDown/OnKeyUp/OnKeyPress/OnUTF8KeyPress
      could be assigned and could never fire. LCL wires the identical four
      (include/radiogroup.inc:186-191). ItemKeyDown additionally implements arrow
      navigation, the half of the radio-group keyboard contract a single radio cannot
      provide: only the GROUP knows the grid, so only the group can find the neighbour. }
    procedure ItemKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ItemKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ItemKeyPress(Sender: TObject; var Key: char);
    procedure ItemUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
    procedure ItemEnter(Sender: TObject);
    procedure ItemExit(Sender: TObject);
    { A left press on one option. The group has to hand the caret over ITSELF because it is
      the group that took the tab stop away from every unchosen option: UpdateTabStops leaves
      TabStop True on the CHECKED item only (LCL does the same -- radiogroup.inc:561), and
      TTyCustomControl.MouseDown gates focus-on-click on `TabStop and CanFocus and not
      Focused` (tyControls.Base.pas). So the one option that could take the caret from a
      click was the one that already had the selection: clicking any OTHER option moved the
      DOT and left the RING behind, and only the second click -- by which time the first had
      handed that option the tab stop -- moved the ring. LCL's own radio group is not exposed
      to this because its children are NATIVE TRadioButtons and Windows focuses a clicked
      control whatever WS_TABSTOP says; a self-drawn child gets no such favour.
      Wired to OnMouseDown, which TControl.MouseDown fires BEFORE that gate is evaluated, so
      by the time the gate runs the option is already focused and the gate is a no-op --
      one SetFocus per press, not two. }
    procedure ItemMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
  protected
    { The selection changed -- a click or a key on an option, or code setting ItemIndex --
      called just before OnSelectionChanged fires. Does nothing here. The option a user
      clicks is a child control, so the group's own mouse and key overrides never see the
      gesture; this is where a subclass (the data-aware group) does. }
    procedure SelectionChanged; virtual;
    { The ONE place this group asks for the caret -- mouse and keyboard both come through
      here, so "the ring follows the dot" is a single rule with a single implementation
      rather than two that can drift apart.
      Virtual on purpose: the OS half (SetFocus) cannot run on a form that was never shown
      -- CanFocus answers False there -- so a headless test asserting Focused would be
      permanently, falsely green. A test overrides this to watch the REQUEST, and
      a real-window check during development proved that the request lands. }
    procedure FocusItem(AIndex: Integer); virtual;
    procedure SetParent(AParent: TWinControl); override;
    { #188: a click on the frame, the caption or an empty area is not a choice. OnClick fires
      when ItemIndex changes (NotifySelection), as LCL's. }
    procedure Click; override;
    procedure DoOnResize; override;
    { #146: the row pitch comes from the theme and the font: place the radios again. }
    procedure StyleLayoutChanged; override;
    // Keep the internal radio children on the group's controller so a controller assigned
    // AFTER population still themes them (mirrors TTyCheckGroup.SetController).
    procedure SetController(AValue: TTyCustomStyleController); override;
    { Reading direction changed, so the COLUMNS changed sides -- and the children sit where
      SetBounds last put them, which LCL's own handling never revisits (it invalidates and
      calls AdjustSize; neither re-runs a layout done by hand). Without this the columns keep
      their old order and only each indicator flips, which looks like the mirroring half
      worked and the other half silently did not. }
    procedure CMBiDiModeChanged(var Message: TLMessage); message CM_BIDIMODECHANGED;
    { Applies an ItemIndex that was read before its Items -- the other half of SetItemIndex's
      csLoading capture. }
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Number of item rows == number of radio children. }
    function Count: Integer;
    { Which option currently holds the caret (the FOCUS RING), or -1 when the group does not
      have the focus at all. Deliberately separate from ItemIndex, which answers the other
      question -- which option is CHECKED (the dot). The two are the same after any single
      gesture, and a user report that they had come apart is what this accessor exists to
      make sayable: before, nothing in the public surface could even state the symptom. }
    function FocusedIndex: Integer;
    { The hosted radio itself -- the way to reach one option's Hint, Font, PopupMenu or
      Enabled. LCL publishes the same accessor under the same name (extctrls.pp:773) and
      raises out of range (include/radiogroup.inc:534-540), so this does too. The group
      still owns the child's lifetime and bounds: do not reparent or free one. }
    property Buttons[AIndex: Integer]: TTyRadioButton read GetButton;
    property Items: TStrings read FItems write SetItems;
    property Columns: Integer read FColumns write SetColumns default 1;
    { Which way the item grid FILLS -- see TTyCheckGroup.ColumnLayout, which is the same
      property with the same default. clHorizontalThenVertical (the default, and LCL's)
      reads 6 items in 2 columns as 1 2 / 3 4 / 5 6.
      BREAKING: this control used to be hard-wired column-major (1 4 / 2 5 / 3 6) with no
      way to say otherwise, and the unit header used to record that divergence instead of
      fixing it. Single-column groups -- the default -- are unaffected; a multi-column group
      that wants the old order says ColumnLayout := clVerticalThenHorizontal.
      Arrow-key navigation reads this too, so the keys always move to the neighbour the
      user can SEE. }
    property ColumnLayout: TColumnLayout read FColumnLayout write SetColumnLayout
      default clHorizontalThenVertical;
    { #422: every item's caption wraps in its column (TTyRadioButton.WordWrap, set on each
      hosted radio) and a row is as tall as its tallest item needs -- never shorter than the
      row pitch, so a group whose items all fit on one line is laid out exactly as without it.
      VCL: TCustomRadioGroup.WordWrap. }
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    { -1 = nothing selected. Read = the checked child's index; write = check that child
      (out-of-range clears the selection). Setting it programmatically does NOT fire
      OnSelectionChanged (that is reserved for user clicks); the property setter's own
      change is silent, matching how a code-set value differs from a user gesture. }
    property ItemIndex: Integer read GetItemIndex write SetItemIndex default -1;
    { Fires when ItemIndex changes because the user clicked a radio child. }
    property OnSelectionChanged: TNotifyEvent read FOnSelectionChanged write FOnSelectionChanged;
    { Focus entered / left ONE option, with Sender = that TTyRadioButton -- the hook for
      per-option help text, a status-bar hint, or a preview that follows the keyboard.
      LCL: extctrls.pp:779-780, wired at include/radiogroup.inc:186-187 with the same
      Sender convention (the button, not the group). }
    property OnItemEnter: TNotifyEvent read FOnItemEnter write FOnItemEnter;
    property OnItemExit: TNotifyEvent read FOnItemExit write FOnItemExit;
  end;

  { TTyRadioGroup publishes TTyCustomRadioGroup's properties; everything lives in TTyCustomRadioGroup. }
  TTyRadioGroup = class(TTyCustomRadioGroup)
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
    property Caption;
    property Alignment;
    property ClientWidth;
    property ClientHeight;
    property DockSite;
    property UseDockManager;
    property OnDockDrop;
    property OnDockOver;
    property OnUnDock;
    property OnGetSiteInfo;
    property OnGetDockCaption;
    property OnStartDock;
    property OnEndDock;
    property Align;
    property Anchors;
    property Items;
    property Columns;
    property ColumnLayout;
    property WordWrap;
    property ItemIndex;
    property OnSelectionChanged;
    property OnItemEnter;
    property OnItemExit;
  end;

{ TyRadioGroupCellRect — PURE layout geometry (no control state), the headless-tested core.

  Given AClient (the ALREADY-INSET client rect, i.e. below the caption band), ACount total
  cells, AColumns columns, and a 0-based AIndex, return that cell's rect.

  rows = ceil(ACount / AColumns) either way; ALayout picks the FILL ORDER:
    clHorizontalThenVertical (the default, and LCL's) — across each row first, so 4 items in
                                                        2 columns sit 0 1 / 2 3.
    clVerticalThenHorizontal                          — down each column first: 0 2 / 1 3.
  Column widths split AClient evenly (the last column absorbs the horizontal rounding
  remainder); each cell is a fixed row height with the whole grid vertically centered in
  AClient so short lists do not hug the top edge.

  Returns an empty rect for a degenerate request (ACount <= 0, AColumns <= 0, AIndex out of
  range, or a zero-area client).

  ARightToLeft reverses the COLUMN order (item 0 in the rightmost column), by reflecting the
  finished cell about AClient — see TyCheckGroupCellRect for why it is a reflection and not
  an index flip. Rows and the vertical centring are unaffected. }
function TyRadioGroupCellRect(const AClient: TRect; ACount, AColumns, AIndex: Integer;
  ARowH: Integer = 0; ALayout: TColumnLayout = clHorizontalThenVertical;
  ARightToLeft: Boolean = False): TRect;

implementation

uses
  Forms, tyControls.Types;

const
  TyRadioRowH = 22;   // logical row height per radio child (matches the radio default)

function TyRadioGroupCellRect(const AClient: TRect; ACount, AColumns, AIndex: Integer;
  ARowH: Integer = 0; ALayout: TColumnLayout = clHorizontalThenVertical;
  ARightToLeft: Boolean = False): TRect;
var
  rows, col, row, cw, l, r, gridH, top, cy: Integer;
  clientW, clientH, rowH: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if ARowH > 0 then rowH := ARowH else rowH := TyRadioRowH;
  if (ACount <= 0) or (AColumns <= 0) then Exit;
  if (AIndex < 0) or (AIndex >= ACount) then Exit;
  clientW := AClient.Right - AClient.Left;
  clientH := AClient.Bottom - AClient.Top;
  if (clientW <= 0) or (clientH <= 0) then Exit;

  rows := (ACount + AColumns - 1) div AColumns;   // ceil
  if rows <= 0 then Exit;

  if ALayout = clVerticalThenHorizontal then
  begin
    col := AIndex div rows;   // column-major: fill down column 0 first
    row := AIndex mod rows;
  end
  else
  begin
    col := AIndex mod AColumns;   // row-major: fill across row 0 first
    row := AIndex div AColumns;
  end;

  // Even column split; the last column extends to the client right edge so the tiling
  // covers [Left, Right) with no gap/overlap (integer-division remainder absorbed).
  cw := clientW div AColumns;
  l := AClient.Left + col * cw;
  if col = AColumns - 1 then
    r := AClient.Right
  else
    r := AClient.Left + (col + 1) * cw;

  // Vertically center the grid of `rows` fixed-height rows within the client height so a
  // short list sits centered rather than jammed against the caption band. When the grid
  // is taller than the client (many rows in a small box), pin to the top (top := 0).
  { ARowH>0 = 控件把 --row-height 解析成的行高,单一来源;0(测试)沿用常量。 }
  gridH := rows * rowH;
  if gridH < clientH then
    top := (clientH - gridH) div 2
  else
    top := 0;
  cy := AClient.Top + top + row * rowH;

  Result := Rect(l, cy, r, cy + rowH);
  // Reflect the finished cell — see TyCheckGroupCellRect, same reason, same one line.
  if ARightToLeft then
    Result := BidiFlipRect(Result, AClient, True);
end;

{ TTyCustomRadioGroup }

constructor TTyCustomRadioGroup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TStringList.Create;
  TStringList(FItems).OnChange := @ItemsChanged;
  FColumns := 1;
  FColumnLayout := clHorizontalThenVertical;   // LCL's default fill order
  Width := 185;
  Height := 130;
end;

destructor TTyCustomRadioGroup.Destroy;
begin
  // The children are owned by Self and freed by the inherited destructor's component
  // teardown; drop our tracking array + the Items list explicitly.
  SetLength(FButtons, 0);
  FItems.Free;
  inherited Destroy;
end;

function TTyCustomRadioGroup.Count: Integer;
begin
  Result := Length(FButtons);
end;

function TTyCustomRadioGroup.FocusedIndex: Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FButtons) do
    if (FButtons[i] <> nil) and FButtons[i].Focused then
      Exit(i);
end;

procedure TTyCustomRadioGroup.FocusItem(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(FButtons)) then Exit;
  if FButtons[AIndex] = nil then Exit;
  if not FButtons[AIndex].Enabled then Exit;
  { CanFocus alone is not enough -- it answers from Visible/Enabled up the parent chain and
    says True for a control on a form that was never shown, so SetFocus then raises "TForm
    Can not focus"; it would raise in an app too, for a group on a hidden or inactive form.
    A realised handle is the honest test that a caret exists at all. }
  if FButtons[AIndex].HandleAllocated and FButtons[AIndex].CanFocus
     and not FButtons[AIndex].Focused then
    { Swallowed the way TTyCustomControl.MouseDown swallows its own: SetFocus can still
      refuse (a modal form elsewhere owns the caret), and this runs inside a mouse-down
      handler, where letting it out means an exception dialog in the middle of a click.
      Losing the ring is cosmetic; losing the click is not. }
    try FButtons[AIndex].SetFocus except end;
end;

procedure TTyCustomRadioGroup.ItemMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  if Button <> mbLeft then Exit;          // a right press opens a menu; it moves nothing
  for i := 0 to High(FButtons) do
    if FButtons[i] = Sender then
    begin
      FocusItem(i);
      Exit;
    end;
end;

function TTyCustomRadioGroup.RowPitch: Integer;
var
  i, itemMin, ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  itemMin := 0;
  for i := 0 to High(FButtons) do
    if (FButtons[i] <> nil) and (FButtons[i].Constraints.MinHeight > itemMin) then
      itemMin := FButtons[i].Constraints.MinHeight;
  { The token is LOGICAL pixels; the cell rects are device pixels of our own client area.
    Without this MulDiv a 150% display laid 22-device-px rows under 37-device-px radios --
    the same overlap TyGroupRowPitch exists to stop, only worse, and only on a HiDPI
    machine where nobody was looking. }
  Result := TyGroupRowPitch(
    MulDiv(ActiveController.Metric('--row-height', TyRadioRowH), ppi, 96), itemMin);
end;

procedure TTyCustomRadioGroup.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);   // fires ItemsChanged -> RebuildButtons + LayoutButtons
end;

procedure TTyCustomRadioGroup.ItemsChanged(Sender: TObject);
begin
  RebuildButtons;
end;

procedure TTyCustomRadioGroup.SetColumns(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FColumns = AValue then Exit;
  FColumns := AValue;
  LayoutButtons;
  Invalidate;
end;

procedure TTyCustomRadioGroup.SetColumnLayout(AValue: TColumnLayout);
begin
  if FColumnLayout = AValue then Exit;
  FColumnLayout := AValue;
  LayoutButtons;   // the fill order IS the layout; re-place, do not just repaint
  Invalidate;
end;

procedure TTyCustomRadioGroup.SetWordWrap(AValue: Boolean);
var
  i: Integer;
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  for i := 0 to High(FButtons) do
    if FButtons[i] <> nil then FButtons[i].WordWrap := AValue;
  LayoutButtons;   // the rows change height
  Invalidate;
end;

procedure TTyCustomRadioGroup.RaiseIndexOutOfBounds(AIndex: Integer);
begin
  { Same message shape as TTyCheckGroup's and as LCL's rsIndexOutOfBounds, so the two read
    alike in a log. Note the range is 0..n-1 here -- unlike ItemIndex, where -1 is a legal
    "nothing chosen" and the message says so. }
  raise EListError.CreateFmt('%s Index %d out of bounds 0 .. %d',
    [ClassName, AIndex, Length(FButtons) - 1]);
end;

function TTyCustomRadioGroup.GetButton(AIndex: Integer): TTyRadioButton;
begin
  if (AIndex < 0) or (AIndex > High(FButtons)) then
    RaiseIndexOutOfBounds(AIndex);
  Result := FButtons[AIndex];
end;

procedure TTyCustomRadioGroup.ClearButtons;
var
  i: Integer;
begin
  for i := 0 to High(FButtons) do
    FreeAndNil(FButtons[i]);
  SetLength(FButtons, 0);
end;

procedure TTyCustomRadioGroup.SetController(AValue: TTyCustomStyleController);
var i: Integer;
begin
  inherited SetController(AValue);
  for i := 0 to High(FButtons) do
    if FButtons[i] <> nil then
      FButtons[i].Controller := AValue;
end;

{ A child the new Items leave over is freed -- but not on the spot while one of the group's
  events relayed from a child is running: an Items edit made from OnClick, OnItemClick or a key
  event runs inside that child's own handler, which carries on once the event returns (#137).
  Then it is cut loose -- out of the group's list, its events and its radio group -- hidden, and
  freed once the current message is done. }
procedure TTyCustomRadioGroup.RetireButton(AButton: TTyRadioButton);
begin
  if FInItemEvent = 0 then
  begin
    AButton.Free;
    Exit;
  end;
  AButton.OnChange := nil;
  AButton.OnKeyDown := nil;
  AButton.OnKeyUp := nil;
  AButton.OnKeyPress := nil;
  AButton.OnUTF8KeyPress := nil;
  AButton.OnEnter := nil;
  AButton.OnExit := nil;
  AButton.OnMouseDown := nil;
  AButton.GroupIndex := High(Integer);   // checking it can no longer uncheck the live ones
  AButton.Visible := False;
  Application.ReleaseComponent(AButton);
end;

procedure TTyCustomRadioGroup.RebuildButtons;
var
  prevIndex, newIndex, i, oldCount: Integer;
  oldCaps: array of string;
  carry: TTyItemCarry;
  hadSel, lost: Boolean;
  rb: TTyRadioButton;
begin
  if FRebuilding then Exit;
  lost := False;
  FRebuilding := True;
  try
    { #171: the selection stays on its item -- found by its caption, so a mid-list insert or
      delete does not move it onto another item, and a renamed one by its place, which was lost
      when the selection was kept by caption alone. See TyCarryItems. }
    prevIndex := GetItemIndex;
    hadSel := (prevIndex >= 0) and (prevIndex <= High(FButtons)) and (FButtons[prevIndex] <> nil);
    SetLength(oldCaps, Length(FButtons));
    for i := 0 to High(FButtons) do
      if FButtons[i] <> nil then oldCaps[i] := FButtons[i].Caption else oldCaps[i] := '';
    carry := TyCarryItems(oldCaps, FItems);
    { The buttons are reused, as LCL's are; see RetireButton for the ones left over. }
    oldCount := Length(FButtons);
    for i := FItems.Count to oldCount - 1 do
      RetireButton(FButtons[i]);
    SetLength(FButtons, FItems.Count);
    FUpdatingIndex := True;   // silent: a rebuild is not a user selection change
    try
      for i := 0 to High(FButtons) do
        if i < oldCount then
        begin
          FButtons[i].Caption := FItems[i];
          FButtons[i].Checked := False;
        end;
    finally
      FUpdatingIndex := False;
    end;
    for i := oldCount to FItems.Count - 1 do
    begin
      rb := TTyRadioButton.Create(Self);   // owned by Self (freed with the group)
      // INTERNAL helper: never show up in the IDE designer object tree.
      rb.ControlStyle := rb.ControlStyle + [csNoDesignVisible];
      rb.Parent := Self;
      rb.GroupIndex := 0;                   // same parent + group => auto-exclusive
      rb.Caption := FItems[i];
      rb.WordWrap := FWordWrap;
      rb.OnChange := @ChildChanged;         // routes selection back to us
      { Focus lives on the child, never on the group, so the group's own key and focus
        events can only ever fire through these relays. ItemKeyDown is also where arrow
        navigation lives -- see there. }
      rb.OnKeyDown := @ItemKeyDown;
      rb.OnKeyUp := @ItemKeyUp;
      rb.OnKeyPress := @ItemKeyPress;
      rb.OnUTF8KeyPress := @ItemUTF8KeyPress;
      rb.OnEnter := @ItemEnter;
      rb.OnExit := @ItemExit;
      rb.OnMouseDown := @ItemMouseDown;     // the ring follows the pointer -- see ItemMouseDown
      // Inherit the group's controller so the radios theme with the same style set.
      rb.Controller := Controller;
      FButtons[i] := rb;
    end;
    LayoutButtons;
    // Re-apply the previous selection to the SAME item if it survived the edit.
    if hadSel then
    begin
      newIndex := -1;
      for i := 0 to High(carry) do
        if carry[i] = prevIndex then newIndex := i;
      lost := newIndex < 0;
      if (newIndex >= 0) and (newIndex < Length(FButtons)) then
      begin
        FUpdatingIndex := True;   // silent: a rebuild is not a user selection change
        try
          FButtons[newIndex].Checked := True;
        finally
          FUpdatingIndex := False;
        end;
      end;
    end;
  finally
    FRebuilding := False;
  end;
  { A rebuild makes fresh children, each of which starts as a tab stop. Without this the
    group goes back to N tab stops the moment Items changes. }
  UpdateTabStops;
  Invalidate;
  { #171: restoring the selection is not a choice, but the selected item gone is a change of
    ItemIndex, and it is told -- it went to -1 with no event. }
  if lost and not (csLoading in ComponentState) then NotifySelection;
end;

procedure TTyCustomRadioGroup.LayoutButtons;
var
  i, n, pitch, rows, row, gridH, y: Integer;
  client, cell: TRect;
  rowH, rowTop: array of Integer;
begin
  n := Length(FButtons);
  if n = 0 then Exit;
  // GetClientRect returns the RAW client rect — LCL applies AdjustClientRect only to ALIGNED
  // children, and our radios are alNone + placed by SetBounds. Inset it ourselves so they drop
  // below the caption band (else they paint over the group caption).
  client := ClientRect;
  AdjustClientRect(client);             // TTyGroupBox insets Top below the caption band
  { A client with no area gets the uniform branch's empty cells: no width to wrap in. }
  if FWordWrap and (client.Right > client.Left) and (client.Bottom > client.Top) then
  begin
    { #422: rows of their own heights. The columns come from TyRadioGroupCellRect as always;
      each row is as tall as the tallest of its items needs in its column (never less than the
      pitch), and the rows stack, the whole grid centred as the uniform one is. }
    pitch := RowPitch;
    rows := (n + FColumns - 1) div FColumns;
    SetLength(rowH, rows);
    SetLength(rowTop, rows);
    for row := 0 to rows - 1 do rowH[row] := pitch;
    for i := 0 to n - 1 do
    begin
      if FButtons[i] = nil then Continue;
      if FColumnLayout = clVerticalThenHorizontal then row := i mod rows
      else row := i div FColumns;
      cell := TyRadioGroupCellRect(client, n, FColumns, i, pitch, FColumnLayout, IsRightToLeft);
      y := FButtons[i].PreferredHeightAt(cell.Right - cell.Left);
      if y > rowH[row] then rowH[row] := y;
    end;
    gridH := 0;
    for row := 0 to rows - 1 do Inc(gridH, rowH[row]);
    if gridH < client.Bottom - client.Top then
      y := client.Top + (client.Bottom - client.Top - gridH) div 2
    else
      y := client.Top;
    for row := 0 to rows - 1 do
    begin
      rowTop[row] := y;
      Inc(y, rowH[row]);
    end;
    for i := 0 to n - 1 do
    begin
      if FButtons[i] = nil then Continue;
      if FColumnLayout = clVerticalThenHorizontal then row := i mod rows
      else row := i div FColumns;
      cell := TyRadioGroupCellRect(client, n, FColumns, i, pitch, FColumnLayout, IsRightToLeft);
      FButtons[i].SetBounds(cell.Left, rowTop[row], cell.Right - cell.Left, rowH[row]);
    end;
    Exit;
  end;
  for i := 0 to n - 1 do
  begin
    if FButtons[i] = nil then Continue;
    // MIRRORING: columns reverse; each hosted radio flips its own dot via ParentBiDiMode.
    // See TTyCheckGroup.LayoutCheckBoxes -- there is no hit test on this side either.
    cell := TyRadioGroupCellRect(client, n, FColumns, i,
      RowPitch, FColumnLayout, IsRightToLeft);
    FButtons[i].SetBounds(cell.Left, cell.Top, cell.Right - cell.Left, cell.Bottom - cell.Top);
  end;
end;

{ The group's selection changed, however it changed. OnClick as well as
  OnSelectionChanged: TCustomRadioGroup redeclares FOnClick and fires it on any selection
  change, so code ported from Lazarus hangs its logic there and would otherwise get
  nothing -- TControl's OnClick only fires when the GROUP BOX itself is clicked, which on
  a control whose whole surface is covered by its children is never. }
procedure TTyCustomRadioGroup.NotifySelection;
begin
  SelectionChanged;
  if Assigned(FOnSelectionChanged) then FOnSelectionChanged(Self);
  if Assigned(OnClick) then OnClick(Self);
end;

procedure TTyCustomRadioGroup.SelectionChanged;
begin
end;

{ Only the checked radio is a tab stop, so Tab enters the group once, lands on the current
  choice, and leaves. Every child was a tab stop, so tabbing through a form with a
  five-item radio group meant five stops inside one logical control -- and arrow keys, the
  keys that actually move a radio selection, had nothing to do. LCL: UpdateTabStops. }
procedure TTyCustomRadioGroup.UpdateTabStops;
var
  i, sel: Integer;
begin
  sel := GetItemIndex;
  if (sel < 0) and (Length(FButtons) > 0) then sel := 0;   { nothing chosen: the first }
  for i := 0 to High(FButtons) do
    if FButtons[i] <> nil then
      FButtons[i].TabStop := (i = sel);
end;

procedure TTyCustomRadioGroup.ChildChanged(Sender: TObject);
begin
  // A child's Checked flipped. When a radio becomes checked it unchecks its siblings,
  // each of which ALSO fires ChildChanged — the FUpdatingIndex guard collapses that
  // storm into a single OnSelectionChanged for the one real gesture. We only fire on a
  // child turning ON (a sibling turning OFF is part of the same selection change).
  if FUpdatingIndex then Exit;
  if not (Sender is TTyRadioButton) then Exit;
  if not TTyRadioButton(Sender).Checked then Exit;   // ignore the uncheck half
  FUpdatingIndex := True;
  Inc(FInItemEvent);
  try
    UpdateTabStops;
    NotifySelection;
  finally
    Dec(FInItemEvent);
    FUpdatingIndex := False;
  end;
end;

function TTyCustomRadioGroup.GetItemIndex: Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FButtons) do
    if (FButtons[i] <> nil) and FButtons[i].Checked then
      Exit(i);
end;

procedure TTyCustomRadioGroup.SetItemIndex(AValue: Integer);
var
  i: Integer;
begin
  { -1 is legal and means "nothing chosen"; anything else out of range is a caller bug.
    It used to silently CLEAR the selection instead -- so `RG.ItemIndex := 5` on a
    three-item group looked exactly like `RG.ItemIndex := -1`, and an off-by-one in the
    code that computes the index reads as "the user deselected", which is a plausible
    state and therefore never investigated. LCL raises here for the same reason
    (radiogroup.inc:387), and TTyCheckGroup.Checked[] was given the same treatment on this
    branch; the message shape is deliberately identical so the two read alike in a log.
    Streaming is exempt. A form file whose ItemIndex precedes its Items -- LCL's own
    TRadioGroup publishes them in that order (extctrls.pp:808-809), and so may a third
    party's TTyCustomRadioGroup -- reads the index while there is nothing yet for it to point
    at. Raising would abort ReadComponent and take the whole form down; dropping it to -1
    loses the saved choice. So it waits, and Loaded applies it against the items that
    streamed in after it: LCL does the same with FReading (radiogroup.inc:383-384, applied
    in ReadState at :504-510). The library's own TTyRadioGroup publishes Items first, so for
    it nothing waits. }
  if (AValue < -1) or (AValue >= FItems.Count) then
  begin
    if csLoading in ComponentState then
    begin
      FStreamedItemIndex := AValue;
      FHasStreamedItemIndex := True;
      Exit;
    end;
    raise EListError.CreateFmt('%s Index %d out of bounds -1 .. %d',
      [ClassName, AValue, FItems.Count - 1]);
  end;
  FHasStreamedItemIndex := False;   // a value that could be applied replaces a waiting one
  if GetItemIndex = AValue then Exit;
  { The guard collapses the child-event storm (checking one radio unchecks its siblings,
    each of which fires) into ONE notification -- it is not there to make a programmatic
    set silent. It used to do both, so `RG.ItemIndex := 2` changed the selection and told
    nobody: a handler that keeps a detail panel in step with the choice worked when the
    user clicked and silently did not when the app restored a saved selection. LCL
    deliberately notifies either way (radiogroup.inc, "to be delphi compat"). }
  FUpdatingIndex := True;
  try
    if (AValue >= 0) and (AValue < Length(FButtons)) then
    begin
      if FButtons[AValue] <> nil then FButtons[AValue].Checked := True;
    end
    else
      // Out of range: clear any current selection.
      for i := 0 to High(FButtons) do
        if FButtons[i] <> nil then FButtons[i].Checked := False;
  finally
    FUpdatingIndex := False;
  end;
  UpdateTabStops;
  Invalidate;
  NotifySelection;
end;

procedure TTyCustomRadioGroup.Loaded;
var
  idx, i: Integer;
begin
  inherited Loaded;
  if not FHasStreamedItemIndex then Exit;
  FHasStreamedItemIndex := False;
  idx := FStreamedItemIndex;
  { Still out of range once every item is in: a hand-edited or damaged form file. Nothing
    chosen, as the streaming exemption in SetItemIndex has always promised. }
  if (idx < -1) or (idx >= Length(FButtons)) then idx := -1;
  { Silently, as LCL applies a value read while FReading: reading a form is not the user
    choosing something, and a handler would run before the form is whole. }
  FUpdatingIndex := True;
  try
    if idx >= 0 then
    begin
      if FButtons[idx] <> nil then FButtons[idx].Checked := True;
    end
    else
      for i := 0 to High(FButtons) do
        if FButtons[i] <> nil then FButtons[i].Checked := False;
  finally
    FUpdatingIndex := False;
  end;
  UpdateTabStops;
  Invalidate;
end;

{ Arrow navigation. Only the GROUP can do this: moving "one to the right" means knowing the
  column count and the fill order, and a lone TTyRadioButton knows neither -- which is why
  arrows did nothing at all before, leaving Tab-to-each-item-plus-Space as the only keyboard
  route, and that route CHANGES THE SELECTION on the way past every option it touches.

  The step is the same arithmetic LCL uses (include/radiogroup.inc:260-297): one cell
  horizontally is +1 in row-major order and +Rows in column-major, and one cell vertically is
  the other way round. Items that cannot take the selection are stepped OVER rather than
  stopped on, so a disabled option does not become a wall. }
procedure TTyCustomRadioGroup.MoveSelection(AHorzDiff, AVertDiff: Integer);
var
  rows, step, i, n: Integer;
begin
  n := Length(FButtons);
  if n = 0 then Exit;
  { MIRRORING, the keyboard half. The columns reversed, so a horizontal step must reverse
    with them or Left walks the selection BACKWARDS relative to what the user sees -- the
    single most reviewer-invisible way a mirrored control goes wrong, since every instance
    of it is just a missing minus sign (plans/2026-08-04-rtl-mirroring-scope.md §5.3).
    This is LAYOUT direction, not text direction: an arrow key inside an edit stays the
    bidi layer's business and is deliberately not touched (§6.3 item 4). }
  if IsRightToLeft then AHorzDiff := -AHorzDiff;
  rows := (n + FColumns - 1) div FColumns;   // ceil, matching TyRadioGroupCellRect
  if rows < 1 then rows := 1;
  if FColumnLayout = clVerticalThenHorizontal then
    step := AHorzDiff * rows + AVertDiff
  else
    step := AHorzDiff + AVertDiff * FColumns;
  if step = 0 then Exit;
  i := GetItemIndex;
  if i < 0 then
    // Nothing chosen yet: the first arrow selects the first usable option rather than
    // walking off the end from a phantom -1.
    i := 0
  else
    Inc(i, step);
  while (i >= 0) and (i < n) do
  begin
    if (FButtons[i] <> nil) and FButtons[i].Enabled and FButtons[i].Visible then
    begin
      { Through the property, not the field: a keyboard move IS a selection change, so it
        must notify exactly as a click does and must re-hand the single tab stop. }
      ItemIndex := i;
      { Follow the selection with the caret. Through FocusItem, the same seam the mouse uses:
        "the ring goes where the dot went" is one rule, so it gets one implementation. }
      FocusItem(i);
      Exit;
    end;
    Inc(i, step);
  end;
end;

{ Re-raise on the GROUP first, so a group-level handler can swallow a key before the
  navigation sees it; then, if the key survived, move the selection. }
procedure TTyCustomRadioGroup.ItemKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Inc(FInItemEvent);
  try
    KeyDown(Key, Shift);
    if Shift * [ssShift, ssAlt, ssCtrl] <> [] then Exit;   // modified arrows are not ours
    case Key of
      VK_LEFT:  begin MoveSelection(-1,  0); Key := 0; end;
      VK_RIGHT: begin MoveSelection( 1,  0); Key := 0; end;
      VK_UP:    begin MoveSelection( 0, -1); Key := 0; end;
      VK_DOWN:  begin MoveSelection( 0,  1); Key := 0; end;
    end;
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomRadioGroup.ItemKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Inc(FInItemEvent);
  try
    KeyUp(Key, Shift);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomRadioGroup.ItemKeyPress(Sender: TObject; var Key: char);
begin
  Inc(FInItemEvent);
  try
    KeyPress(Key);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomRadioGroup.ItemUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
begin
  Inc(FInItemEvent);
  try
    UTF8KeyPress(UTF8Key);
  finally
    Dec(FInItemEvent);
  end;
end;

{ Sender stays the BUTTON, as LCL's does -- the whole point is to know WHICH option the
  keyboard is on, which a Sender of Self would not tell anyone. }
procedure TTyCustomRadioGroup.ItemEnter(Sender: TObject);
begin
  Inc(FInItemEvent);
  try
    if Assigned(FOnItemEnter) then FOnItemEnter(Sender);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomRadioGroup.ItemExit(Sender: TObject);
begin
  Inc(FInItemEvent);
  try
    if Assigned(FOnItemExit) then FOnItemExit(Sender);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomRadioGroup.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  // Once we have a parent (and thus a valid ClientRect), re-place the children.
  LayoutButtons;
end;

procedure TTyCustomRadioGroup.Click;
begin
  // nothing: see the declaration
end;

procedure TTyCustomRadioGroup.DoOnResize;
begin
  inherited DoOnResize;
  LayoutButtons;   // reflow the grid when the box is resized
end;

procedure TTyCustomRadioGroup.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;
  LayoutButtons;
end;

procedure TTyCustomRadioGroup.CMBiDiModeChanged(var Message: TLMessage);
begin
  inherited;       // LCL invalidates, tells the children, and calls AdjustSize
  LayoutButtons;   // and then the columns have to actually change sides
end;

end.
