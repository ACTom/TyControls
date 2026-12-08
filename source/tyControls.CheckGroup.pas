unit tyControls.CheckGroup;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, LCLType, LMessages, ExtCtrls,
  tyControls.Controller, tyControls.GroupBox, tyControls.CheckBox;
type
  { Fired when a hosted checkbox toggles; AIndex is that item's index. }
  TCheckGroupItemEvent = procedure(Sender: TObject; AIndex: Integer) of object;

  { LCL spells the same event TCheckGroupClicked (extctrls.pp:852) with an identical
    parameter list, and hangs it on OnItemClick. The alias lets a ported handler
    declaration compile unchanged; OnItemClick below is the property it binds to. }
  TCheckGroupClicked = TCheckGroupItemEvent;

  { TTyCheckGroup — a titled frame (descends from TTyCustomGroupBox) that auto-populates one
    TTyCheckBox per Items entry, laid out in a column grid inside the group's client
    rect (which TTyGroupBox already insets below the caption band). Unlike a radio
    group, the checkboxes are INDEPENDENT — no mutual exclusion. The child controls
    are internal helpers (owned by Self, csNoDesignVisible) so they never leak into
    the IDE designer; they are rebuilt whenever Items changes, preserving the checked
    state by index where the item still exists. }
  TTyCustomCheckGroup = class(TTyCustomGroupBox)
  private
    FItems: TStrings;
    FColumns: Integer;
    FColumnLayout: TColumnLayout;
    FWordWrap: Boolean;
    FCheckBoxes: array of TTyCheckBox;
    FOnItemChange: TCheckGroupItemEvent;
    FOnItemClick: TCheckGroupClicked;
    FRebuilding: Boolean;
    FInItemEvent: Integer;   // > 0 while an event relayed from a child runs (see RetireCheckBox)
    procedure SetItems(AValue: TStrings);
    procedure ItemsChanged(Sender: TObject);
    procedure SetColumns(AValue: Integer);
    procedure SetColumnLayout(AValue: TColumnLayout);
    procedure SetWordWrap(AValue: Boolean);
    function GetChecked(AIndex: Integer): Boolean;
    procedure SetChecked(AIndex: Integer; AValue: Boolean);
    function GetButton(AIndex: Integer): TTyCheckBox;
    function GetCheckEnabled(AIndex: Integer): Boolean;
    procedure SetCheckEnabled(AIndex: Integer; AValue: Boolean);
    procedure ClearCheckBoxes;
    procedure RetireCheckBox(ABox: TTyCheckBox);
    procedure RebuildCheckBoxes;
    procedure LayoutCheckBoxes;
    { The row PITCH the grid tiles with, in device pixels -- the same rule, and for the same
      measured reason, as TTyRadioGroup.RowPitch (read the comment there).
      This used to be a bare `rowH := 24`, which is both a hardcoded visual value and, on the
      default light theme at 96ppi, one pixel SHORT of what a hosted TTyCheckBox's own
      Constraints.MinHeight (25) forces LCL to clamp every SetBounds up to -- so consecutive
      rows overlapped by 1px and the later row, being higher in the z-order, shaved the
      bottom edge off the row above it (the :focus ring lives exactly there). Milder than the
      radio group's 3px, same defect. }
    function RowPitch: Integer;
    procedure ChildChanged(Sender: TObject);   // wired to each child's OnChange
    { Re-raise a hosted item's key events ON THE GROUP. The group never holds focus --
      every pixel of it is covered by its children -- so without these its OnKeyDown /
      OnKeyUp / OnKeyPress / OnUTF8KeyPress could be assigned and could never fire, which
      is the silent-no-op this pass exists to remove. LCL wires the identical four
      (include/customcheckgroup.inc:238-241, handlers :147-171). }
    procedure ItemKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ItemKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ItemKeyPress(Sender: TObject; var Key: char);
    procedure ItemUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
    { Names the class, the offending index and the largest valid one -- a form with six
      groups on it needs all three to be actionable. Same shape as LCL's
      rsIndexOutOfBounds ('%s Index %d out of bounds 0 .. %d',
      C:/lazarus/lcl/lclstrconsts.pas:268, raised by
      include/customcheckgroup.inc:173-177). }
    procedure RaiseIndexOutOfBounds(AIndex: Integer);
  protected
    { The AIndex-th hosted checkbox, or nil when out of range. Protected: the group owns
      its children's lifetime and layout, so handing them out publicly would invite code
      that reparents or frees one. A descendant (and a test probe) legitimately needs to
      reach the child to simulate what a real click does.
      Deliberately NOT raising the way Checked[] now does: this is an internal probe with
      no LCL counterpart, and "is there a child here?" is a question a descendant may
      legitimately ask about an index it has not validated. nil IS the answer. }
    function CheckBoxAt(AIndex: Integer): TTyCheckBox;
    procedure SetParent(AParent: TWinControl); override;
    procedure Resize; override;
    { #146: the row pitch comes from the theme and the font: place the boxes again. }
    procedure StyleLayoutChanged; override;
    procedure SetController(AValue: TTyCustomStyleController); override;
    { See TTyRadioGroup.CMBiDiModeChanged: LCL's own handling invalidates and calls
      AdjustSize, neither of which re-runs a layout this control did with SetBounds -- so
      without this the indicators would flip and the columns would not. }
    procedure CMBiDiModeChanged(var Message: TLMessage); message CM_BIDIMODECHANGED;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Number of hosted checkboxes (= Items.Count). }
    function Count: Integer;
    { How many items are currently checked. }
    function CheckedCount: Integer;
    { AIndex-th checkbox's Checked state (indexed property). An out-of-range index on
      EITHER side RAISES EListError naming the class, the index and the maximum -- as
      LCL's TCustomCheckGroup does (include/customcheckgroup.inc:313-338). It used to
      answer False for a read and drop a write, which is exactly how a populate-order
      or off-by-one bug hides: an item that does not exist is indistinguishable from
      one the user simply left unticked, and a lost write looks like the user unticking
      it again. Note CheckedCount and Count are the safe ways to ask about the range. }
    property Checked[AIndex: Integer]: Boolean read GetChecked write SetChecked;
    { The hosted checkbox itself, so a host can reach anything the group does not
      re-expose -- one item's Hint, PopupMenu, Font or an extra event hook. LCL hands out
      the same thing under the same name (extctrls.pp:901, public) and raises out of range
      (include/customcheckgroup.inc:321-326), so this does too.
      The group still OWNS the child: reparenting or freeing one through this handle
      corrupts the group's array. That is exactly the risk CheckBoxAt was protected to
      avoid, and it is why the two coexist -- CheckBoxAt answers "is there a child here?"
      for internal code that has not validated its index, Buttons[] is the app-facing
      accessor that blames a bad index. }
    property Buttons[AIndex: Integer]: TTyCheckBox read GetButton;
    { Enable/disable ONE item while the rest stay live -- the standard "this option is not
      available in your edition" greying. Out of range raises on either side, as
      Checked[] does. LCL: extctrls.pp:904, include/customcheckgroup.inc:288-301.
      Survives an Items edit the same way Checked[] does: RebuildCheckBoxes restores the
      flag onto the item with the SAME CAPTION, not onto whatever slides into that slot. }
    property CheckEnabled[AIndex: Integer]: Boolean read GetCheckEnabled write SetCheckEnabled;
    property Items: TStrings read FItems write SetItems;
    property Columns: Integer read FColumns write SetColumns default 1;
    { Which way the item grid FILLS. clHorizontalThenVertical (the default, and LCL's --
      extctrls.pp:906) runs across each row first, so 6 items in 2 columns read
      1 2 / 3 4 / 5 6; clVerticalThenHorizontal fills down each column first and they read
      1 4 / 2 5 / 3 6.
      BREAKING: this control used to be hard-wired column-major with no way to say
      otherwise, so a multi-column group silently disagreed with the same .lfm loaded in
      Lazarus. Single-column groups (the default) are unaffected; a multi-column group that
      wants the old order says ColumnLayout := clVerticalThenHorizontal. }
    property ColumnLayout: TColumnLayout read FColumnLayout write SetColumnLayout
      default clHorizontalThenVertical;
    { #422: as TTyRadioGroup.WordWrap -- every item's caption wraps in its column
      (TTyCheckBox.WordWrap on each hosted box) and a row is as tall as its tallest item needs,
      never shorter than the row pitch. }
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    property OnItemChange: TCheckGroupItemEvent read FOnItemChange write FOnItemChange;
    { LCL's name for the very same notification (extctrls.pp:907, published on TCheckGroup
      at :955). Both fire, OnItemChange first, so an existing handler keeps working and a
      ported one binds without being renamed -- the alternative was to rename ours and
      break every form already built on it. }
    property OnItemClick: TCheckGroupClicked read FOnItemClick write FOnItemClick;
  end;

  { TTyCheckGroup publishes TTyCustomCheckGroup's properties; everything lives in TTyCustomCheckGroup. }
  TTyCheckGroup = class(TTyCustomCheckGroup)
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
    { Caption / Alignment come from TTyCustomGroupBox: the frame + caption band. }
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
    property OnItemChange;
    property OnItemClick;
  end;

{ The device-px cell rect of item AIndex within a client area AClientRect, given
  ACount items laid out in AColumns columns with each row ARowH device px tall.

  ALayout picks the FILL ORDER, exactly as TCustomCheckGroup.ColumnLayout does:
    clHorizontalThenVertical (the default) — across each row first: 4 items / 2 columns
                                             sit 0 1 / 2 3.
    clVerticalThenHorizontal                — down each column first: 0 2 / 1 3.

  Columns divide the client width evenly; the last column absorbs the width remainder so
  cells tile flush. Rows stack from the top; a partially-filled last row/column simply has
  fewer cells. An out-of-range AIndex, ACount <= 0, AColumns <= 0 or ARowH <= 0 yields an
  empty rect. PURE — no control state; unit-tested directly.

  ARightToLeft reverses the COLUMN order: item 0 starts in the rightmost column and the
  fill order runs leftwards. Rows are untouched (top-to-bottom is not a reading direction
  this library mirrors). Implemented as a reflection of the finished cell about AClientRect
  rather than as `col := cols - 1 - col`, so the flush tiling — which the remainder-absorbing
  last column exists to guarantee — is preserved by construction instead of by argument. }
function TyCheckGroupCellRect(const AClientRect: TRect;
  ACount, AColumns, AIndex, ARowH: Integer;
  ALayout: TColumnLayout = clHorizontalThenVertical;
  ARightToLeft: Boolean = False): TRect;

implementation

uses
  Forms, tyControls.Types;

function TyCheckGroupCellRect(const AClientRect: TRect;
  ACount, AColumns, AIndex, ARowH: Integer;
  ALayout: TColumnLayout = clHorizontalThenVertical;
  ARightToLeft: Boolean = False): TRect;
var
  cols, rowsPerCol, col, row, colW, l, r, cw: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (ACount <= 0) or (AColumns <= 0) or (AIndex < 0) or (AIndex >= ACount) then Exit;
  if ARowH <= 0 then Exit;

  cols := AColumns;
  if cols > ACount then cols := ACount;   // never more columns than items
  // Ceil-divide items across columns; the same row count serves both fill orders.
  rowsPerCol := (ACount + cols - 1) div cols;
  if rowsPerCol < 1 then rowsPerCol := 1;

  if ALayout = clVerticalThenHorizontal then
  begin
    col := AIndex div rowsPerCol;   // column 0 fills top-to-bottom first
    row := AIndex mod rowsPerCol;
  end
  else
  begin
    col := AIndex mod cols;         // row 0 fills left-to-right first
    row := AIndex div cols;
  end;
  if col > cols - 1 then col := cols - 1;  // clamp (defensive; the maths keeps it in range)

  cw := AClientRect.Right - AClientRect.Left;
  colW := cw div cols;
  l := AClientRect.Left + col * colW;
  if col = cols - 1 then
    r := AClientRect.Right          // last column absorbs the width remainder
  else
    r := AClientRect.Left + (col + 1) * colW;

  Result := Rect(l,
                 AClientRect.Top + row * ARowH,
                 r,
                 AClientRect.Top + row * ARowH + ARowH);
  { Reflect the finished cell about AClientRect's vertical centre — LCL's own five-liner
    (controls.pp:2966), because a reflection of a gapless tiling is gapless and a
    hand-written index flip is where the seam would come from. }
  if ARightToLeft then
    Result := BidiFlipRect(Result, AClientRect, True);
end;

{ TTyCustomCheckGroup }

constructor TTyCustomCheckGroup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FItems := TStringList.Create;
  TStringList(FItems).OnChange := @ItemsChanged;
  FColumns := 1;
  FColumnLayout := clHorizontalThenVertical;   // LCL's default fill order
  FRebuilding := False;
  Width := 185;
  Height := 130;
end;

destructor TTyCustomCheckGroup.Destroy;
begin
  // Children are owned by Self and freed by the inherited destructor, but clear our
  // array first so any late Notification/OnChange can't touch a stale reference.
  ClearCheckBoxes;
  FItems.Free;
  inherited Destroy;
end;

function TTyCustomCheckGroup.Count: Integer;
begin
  Result := FItems.Count;
end;

function TTyCustomCheckGroup.CheckedCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to High(FCheckBoxes) do
    if (FCheckBoxes[i] <> nil) and FCheckBoxes[i].Checked then Inc(Result);
end;

procedure TTyCustomCheckGroup.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);   // fires ItemsChanged -> rebuild + relayout
end;

procedure TTyCustomCheckGroup.ItemsChanged(Sender: TObject);
begin
  RebuildCheckBoxes;
end;

procedure TTyCustomCheckGroup.SetColumns(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FColumns = AValue then Exit;
  FColumns := AValue;
  LayoutCheckBoxes;
  Invalidate;
end;

procedure TTyCustomCheckGroup.SetColumnLayout(AValue: TColumnLayout);
begin
  if FColumnLayout = AValue then Exit;
  FColumnLayout := AValue;
  LayoutCheckBoxes;   // the fill order IS the layout; re-place, do not just repaint
  Invalidate;
end;

procedure TTyCustomCheckGroup.SetWordWrap(AValue: Boolean);
var
  i: Integer;
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  for i := 0 to High(FCheckBoxes) do
    if FCheckBoxes[i] <> nil then FCheckBoxes[i].WordWrap := AValue;
  LayoutCheckBoxes;   // the rows change height
  Invalidate;
end;

procedure TTyCustomCheckGroup.ClearCheckBoxes;
var
  i: Integer;
begin
  for i := 0 to High(FCheckBoxes) do
    FreeAndNil(FCheckBoxes[i]);
  SetLength(FCheckBoxes, 0);
end;

{ A child the new Items leave over is freed -- but not on the spot while one of the group's
  events relayed from a child is running: an Items edit made from OnClick, OnItemClick or a key
  event runs inside that child's own handler, which carries on once the event returns (#137).
  Then it is cut loose -- out of the group's list, its events and its radio group -- hidden, and
  freed once the current message is done. }
procedure TTyCustomCheckGroup.RetireCheckBox(ABox: TTyCheckBox);
begin
  if FInItemEvent = 0 then
  begin
    ABox.Free;
    Exit;
  end;
  ABox.OnChange := nil;
  ABox.OnKeyDown := nil;
  ABox.OnKeyUp := nil;
  ABox.OnKeyPress := nil;
  ABox.OnUTF8KeyPress := nil;
  ABox.Visible := False;
  Application.ReleaseComponent(ABox);
end;

procedure TTyCustomCheckGroup.RebuildCheckBoxes;
var
  i, n, oldCount: Integer;
  oldCaps: array of string;
  wasChecked, wasDisabled: array of Boolean;
  carry: TTyItemCarry;
  cb: TTyCheckBox;
begin
  if FRebuilding then Exit;   // guard against re-entrancy (child churn shouldn't recurse)
  FRebuilding := True;
  try
    { Each item keeps its check across an Items edit, and CheckEnabled with it -- a per-item
      greying that survived only until the next edit would be a knob that works in the demo and
      not in the app. #171: an item is found by its caption, so a mid-list insert or delete does
      not move a check onto another item, and a renamed one by its place; by caption alone a
      rename unchecked it. Duplicate captions pair off in order. See TyCarryItems. }
    SetLength(oldCaps, Length(FCheckBoxes));
    SetLength(wasChecked, Length(FCheckBoxes));
    SetLength(wasDisabled, Length(FCheckBoxes));
    for i := 0 to High(FCheckBoxes) do
    begin
      oldCaps[i] := '';
      wasChecked[i] := False;
      wasDisabled[i] := False;
      if FCheckBoxes[i] <> nil then
      begin
        oldCaps[i] := FCheckBoxes[i].Caption;
        wasChecked[i] := FCheckBoxes[i].Checked;
        wasDisabled[i] := not FCheckBoxes[i].Enabled;
      end;
    end;
    carry := TyCarryItems(oldCaps, FItems);

    { The boxes are reused, as LCL's are; see RetireCheckBox for the ones left over. }
    n := FItems.Count;
    oldCount := Length(FCheckBoxes);
    for i := n to oldCount - 1 do
      RetireCheckBox(FCheckBoxes[i]);
    SetLength(FCheckBoxes, n);
    for i := 0 to n - 1 do
    begin
      if i < oldCount then
      begin
        cb := FCheckBoxes[i];
        cb.Checked := False;               // silent: FRebuilding
        cb.Enabled := True;
      end
      else
      begin
        cb := TTyCheckBox.Create(Self);    // owned by Self; freed on our Destroy/Clear
        // Internal helper control: never a designable child in the IDE.
        cb.ControlStyle := cb.ControlStyle + [csNoDesignVisible];
        cb.Parent := Self;
        cb.Controller := Controller;       // follow the group's controller (nil-safe)
      end;
      cb.WordWrap := FWordWrap;
      cb.Caption := FItems[i];
      if (carry[i] >= 0) and wasChecked[carry[i]] then cb.Checked := True;
      if (carry[i] >= 0) and wasDisabled[carry[i]] then cb.Enabled := False;
      cb.OnChange := @ChildChanged;        // wired AFTER the initial Checked set above,
                                           // so restoring state does not fire OnItemChange
      { Focus lives on the child, never on the group, so the group's own key events can
        only ever fire through these. See ItemKeyDown. }
      cb.OnKeyDown := @ItemKeyDown;
      cb.OnKeyUp := @ItemKeyUp;
      cb.OnKeyPress := @ItemKeyPress;
      cb.OnUTF8KeyPress := @ItemUTF8KeyPress;
      FCheckBoxes[i] := cb;
    end;

    LayoutCheckBoxes;
  finally
    FRebuilding := False;
  end;
  Invalidate;
end;

function TTyCustomCheckGroup.RowPitch: Integer;
var
  i, itemMin, ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  itemMin := 0;
  for i := 0 to High(FCheckBoxes) do
    if (FCheckBoxes[i] <> nil) and (FCheckBoxes[i].Constraints.MinHeight > itemMin) then
      itemMin := FCheckBoxes[i].Constraints.MinHeight;
  Result := TyGroupRowPitch(
    MulDiv(ActiveController.Metric('--row-height', TyGroupDefaultRowH), ppi, 96), itemMin);
end;

procedure TTyCustomCheckGroup.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;
  LayoutCheckBoxes;
end;

procedure TTyCustomCheckGroup.LayoutCheckBoxes;
var
  cr: TRect;
  n, rowH, i, cols, rows, row, y: Integer;
  cell: TRect;
  rowHs, rowTop: array of Integer;
begin
  n := Length(FCheckBoxes);
  if n = 0 then Exit;
  cr := ClientRect;
  AdjustClientRect(cr);             // TTyGroupBox insets Top below the caption band
  rowH := RowPitch;                 // device px, never shorter than a hosted checkbox
  if FWordWrap and (cr.Right > cr.Left) then
  begin
    { #422: rows of their own heights, stacked from the top as the uniform rows are. The
      columns come from TyCheckGroupCellRect, whose arithmetic (never more columns than items)
      the row index repeats. }
    cols := FColumns;
    if cols > n then cols := n;
    rows := (n + cols - 1) div cols;
    SetLength(rowHs, rows);
    SetLength(rowTop, rows);
    for row := 0 to rows - 1 do rowHs[row] := rowH;
    for i := 0 to n - 1 do
    begin
      if FCheckBoxes[i] = nil then Continue;
      if FColumnLayout = clVerticalThenHorizontal then row := i mod rows
      else row := i div cols;
      cell := TyCheckGroupCellRect(cr, n, FColumns, i, rowH, FColumnLayout, IsRightToLeft);
      y := FCheckBoxes[i].PreferredHeightAt(cell.Right - cell.Left);
      if y > rowHs[row] then rowHs[row] := y;
    end;
    y := cr.Top;
    for row := 0 to rows - 1 do
    begin
      rowTop[row] := y;
      Inc(y, rowHs[row]);
    end;
    for i := 0 to n - 1 do
    begin
      if FCheckBoxes[i] = nil then Continue;
      if FColumnLayout = clVerticalThenHorizontal then row := i mod rows
      else row := i div cols;
      cell := TyCheckGroupCellRect(cr, n, FColumns, i, rowH, FColumnLayout, IsRightToLeft);
      FCheckBoxes[i].SetBounds(cell.Left, rowTop[row], cell.Right - cell.Left, rowHs[row]);
    end;
    Exit;
  end;
  for i := 0 to n - 1 do
  begin
    if FCheckBoxes[i] = nil then Continue;
    { MIRRORING: the columns reverse here; each hosted TTyCheckBox flips its OWN indicator,
      because BiDiMode propagates parent-to-child through LCL (CMParentBiDiModeChanged,
      include/control.inc:5993) and every child has ParentBiDiMode on by default. Nothing to
      keep a hit test in step with: the children are real controls that answer their own
      clicks, so there is no index-to-position arithmetic on the input side at all. }
    cell := TyCheckGroupCellRect(cr, n, FColumns, i, rowH, FColumnLayout, IsRightToLeft);
    FCheckBoxes[i].SetBounds(cell.Left, cell.Top,
      cell.Right - cell.Left, cell.Bottom - cell.Top);
  end;
end;

procedure TTyCustomCheckGroup.ChildChanged(Sender: TObject);
var
  i: Integer;
begin
  if FRebuilding then Exit;         // state restore during a rebuild is not a user toggle
  if not (Assigned(FOnItemChange) or Assigned(FOnItemClick)) then Exit;
  for i := 0 to High(FCheckBoxes) do
    if FCheckBoxes[i] = Sender then
    begin
      // Two names, one notification (see OnItemClick). Ours first, so the ordering is
      // stated rather than left to whichever field happens to be declared first.
      Inc(FInItemEvent);
      try
        if Assigned(FOnItemChange) then FOnItemChange(Self, i);
        if Assigned(FOnItemClick) then FOnItemClick(Self, i);
      finally
        Dec(FInItemEvent);
      end;
      Exit;
    end;
end;

{ The four child-key relays. Sender is the child; the event is re-raised on the GROUP so
  `CG.OnKeyDown := @H` sees keys typed while focus is on any item -- which is the only way
  it can ever fire, the group itself never being focusable. Key stays `var` all the way
  through, so a handler that swallows a key really swallows it. }
procedure TTyCustomCheckGroup.ItemKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Inc(FInItemEvent);
  try
    KeyDown(Key, Shift);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomCheckGroup.ItemKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Inc(FInItemEvent);
  try
    KeyUp(Key, Shift);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomCheckGroup.ItemKeyPress(Sender: TObject; var Key: char);
begin
  Inc(FInItemEvent);
  try
    KeyPress(Key);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomCheckGroup.ItemUTF8KeyPress(Sender: TObject; var UTF8Key: TUTF8Char);
begin
  Inc(FInItemEvent);
  try
    UTF8KeyPress(UTF8Key);
  finally
    Dec(FInItemEvent);
  end;
end;

procedure TTyCustomCheckGroup.RaiseIndexOutOfBounds(AIndex: Integer);
begin
  raise EListError.CreateFmt('%s Index %d out of bounds 0 .. %d',
    [ClassName, AIndex, Length(FCheckBoxes) - 1]);
end;

function TTyCustomCheckGroup.GetChecked(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex > High(FCheckBoxes)) then
    RaiseIndexOutOfBounds(AIndex);
  { A nil slot is not a caller error -- it can only exist mid-rebuild -- so it keeps the
    old quiet answer rather than blaming the index, which is in range. }
  if FCheckBoxes[AIndex] = nil then Exit(False);
  Result := FCheckBoxes[AIndex].Checked;
end;

procedure TTyCustomCheckGroup.SetChecked(AIndex: Integer; AValue: Boolean);
var
  cb: TTyCheckBox;
  saved: TNotifyEvent;
begin
  if (AIndex < 0) or (AIndex > High(FCheckBoxes)) then
    RaiseIndexOutOfBounds(AIndex);
  if FCheckBoxes[AIndex] = nil then Exit;   // mid-rebuild slot; see GetChecked
  cb := FCheckBoxes[AIndex];
  { OnItemChange reports what the USER did. Firing it for a programmatic write makes
    the two indistinguishable, so a handler that writes back (the common "uncheck the
    others" shape) re-enters itself. LCL suppresses the same way -- nil the child's
    event, assign, restore (include/customcheckgroup.inc). }
  saved := cb.OnChange;
  cb.OnChange := nil;
  try
    cb.Checked := AValue;
  finally
    cb.OnChange := saved;
  end;
end;

function TTyCustomCheckGroup.CheckBoxAt(AIndex: Integer): TTyCheckBox;
begin
  if (AIndex < 0) or (AIndex > High(FCheckBoxes)) then Exit(nil);
  Result := FCheckBoxes[AIndex];
end;

function TTyCustomCheckGroup.GetButton(AIndex: Integer): TTyCheckBox;
begin
  if (AIndex < 0) or (AIndex > High(FCheckBoxes)) then
    RaiseIndexOutOfBounds(AIndex);
  Result := FCheckBoxes[AIndex];
end;

function TTyCustomCheckGroup.GetCheckEnabled(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex > High(FCheckBoxes)) then
    RaiseIndexOutOfBounds(AIndex);
  // A nil slot can only exist mid-rebuild; see GetChecked. "Not usable" is the honest
  // answer for a child that does not exist yet, and it is what the caller would observe.
  if FCheckBoxes[AIndex] = nil then Exit(False);
  Result := FCheckBoxes[AIndex].Enabled;
end;

procedure TTyCustomCheckGroup.SetCheckEnabled(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex > High(FCheckBoxes)) then
    RaiseIndexOutOfBounds(AIndex);
  if FCheckBoxes[AIndex] = nil then Exit;   // mid-rebuild slot; see SetChecked
  FCheckBoxes[AIndex].Enabled := AValue;
end;

procedure TTyCustomCheckGroup.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  LayoutCheckBoxes;                 // client rect may resolve differently once parented
end;

procedure TTyCustomCheckGroup.Resize;
begin
  inherited Resize;
  LayoutCheckBoxes;                 // reflow on resize (columns share the new width)
end;

procedure TTyCustomCheckGroup.CMBiDiModeChanged(var Message: TLMessage);
begin
  inherited;
  LayoutCheckBoxes;                 // the columns have to actually change sides
end;

procedure TTyCustomCheckGroup.SetController(AValue: TTyCustomStyleController);
var
  i: Integer;
begin
  inherited SetController(AValue);
  // Keep the internal children on the same controller so they theme consistently.
  for i := 0 to High(FCheckBoxes) do
    if FCheckBoxes[i] <> nil then
      FCheckBoxes[i].Controller := AValue;
end;

end.
