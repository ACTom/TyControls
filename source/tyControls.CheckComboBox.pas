unit tyControls.CheckComboBox;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Graphics, StdCtrls,
  tyControls.Types, tyControls.Painter, tyControls.StyleModel, tyControls.Base,
  tyControls.Controller, tyControls.ListBox, tyControls.ComboBox, tyControls.CheckListBox, LCLType;

type
  { Fired for the row that changed, on user toggles AND on programmatic writes. LCL spells
    it TCheckItemChange (comboex.pas:52); TTyCheckGroup already carries the same shape. }
  TTyCheckItemChangeEvent = procedure(Sender: TObject; AIndex: Integer) of object;

  { Per-item state hung off the combo's own Items.Objects[i]. Same shape LCL uses
    (comboex.pas:263 TCheckComboItemState): the check STATE (tri-state, not a boolean),
    a per-row Enabled flag, AND a Data field that hands the application back its per-row
    slot. Riding inside Objects[] is what glues the state to its string through Sorted /
    Insert / Delete -- a parallel array would desync on the first sort -- while Data is
    what stops the two owners from overwriting each other. Instances are owned by the
    combo's state pool, never by Items. }
  TTyCheckComboItemState = class
  public
    State: TCheckBoxState;    // cbUnchecked / cbChecked / cbGrayed
    Enabled: Boolean;         // False = drawn dimmed, and the user's click is refused
    Data: TObject;            // the APPLICATION's object for this row
    Live: Boolean;            // sweep mark; see TTyCheckComboBox.SweepStates
  end;

  { The check combo's own drop-down list. TTyCheckListBox only knows two states and no
    per-row enabled flag, so this paints the row itself from the OWNER's state objects --
    the same "ask the owner" shape TTyComboBoxExPopupList uses. }
  TTyCheckComboPopupList = class(TTyCheckListBox)
  protected
    procedure PaintItemContent(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
    { The owner-draw dispatch TTyComboPopupList carries for every OTHER list in this family.
      Copied rather than inherited because this one descends from TTyCheckListBox, and a
      class cannot have two ancestors -- the reason the protocol is free functions instead
      of a shim class. }
    procedure Paint; override;
    { Per-row heights, for the same reason and by the same route. }
    function RowHeight(AIndex: Integer): Integer; override;
  public
    { The twin of TTyComboPopupList.RenderWithOwnerDraw: canvas-taking, so a headless test
      can drive the whole post-composite dispatch into a bitmap. Paint needs a window. }
    procedure RenderWithOwnerDraw(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

  { A combo box whose drop-down is a CHECK list: the user ticks any number of items and the
    popup STAYS OPEN (multi-select) instead of closing on a pick; the field shows a summary
    (the checked item texts joined by Separator, or EmptyText when none). Each item's state
    lives in a TTyCheckComboItemState in THIS combo's Items.Objects[i] -- the persistent
    truth -- so it survives open/close and Sorted (no parallel array). That state is
    TRI-state (State[] / AllowGrayed) plus a per-row ItemEnabled flag; Checked[] is the
    two-state view of it. The application's own per-row object goes in Objects[i] (this
    control's property, not Items.Objects[]), which is LCL's split too. Locked to
    csDropDownList (an editable prefix-filtered field is meaningless for a multi-check).
    Build with AddItem(text, state) -- or Items.Add + Checked[] as before. }
  TTyCustomCheckComboBox = class(TTyCustomComboBox)
  private
    FSeparator: string;
    FEmptyText: string;
    FAllowGrayed: Boolean;
    FUpdatingPopup: Boolean;
    FOnItemChange: TTyCheckItemChangeEvent;
    function EnsureState(AIndex: Integer): TTyCheckComboItemState;
    procedure SweepStates;
    procedure SyncState(AIndex: Integer);
    function GetChecked(AIndex: Integer): Boolean;
    procedure SetChecked(AIndex: Integer; AValue: Boolean);
    function GetState(AIndex: Integer): TCheckBoxState;
    procedure SetState(AIndex: Integer; AValue: TCheckBoxState);
    function GetItemEnabled(AIndex: Integer): Boolean;
    procedure SetItemEnabled(AIndex: Integer; AValue: Boolean);
    function GetItemObject(AIndex: Integer): TObject;
    procedure SetItemObject(AIndex: Integer; AValue: TObject);
    procedure SetEmptyText(const AValue: TTranslateString);
    procedure PopupCheckClick(Sender: TObject);
    procedure SetSeparator(const AValue: string);   // repaints the summary (#120)
  protected
    { Owns every state object ever created, so nothing leaks when the app deletes or clears
      Items behind our back -- LCL's model leaks exactly there (it only frees what is still
      reachable from Items, in Destroy/DeleteItem/Clear). Protected so a test can watch the
      pool stay bounded. }
    FStates: TList;
    { The popup checklist keeps its own check flags as raw 0/1 in ITS Items.Objects[], and
      the base class fills it with a plain Items.Assign -- which would hand it our state
      POINTERS, every one of which reads as non-zero, i.e. "checked". So the two
      representations get translated at the boundary, in both directions. }
    procedure PushChecksToList(AList: TTyCustomCheckListBox);
    procedure PullChecksFromList(AList: TTyCustomCheckListBox);
    procedure DoItemsChanged; override;
    procedure SyncOpenItems; override;
    { Read-only view of a row's state for the popup list, which paints tri-state and
      disabled rows the base checklist cannot express. Out-of-range answers the
      harmless default rather than raising, because paint code runs mid-resize. }
    function RowState(AIndex: Integer): TCheckBoxState;
    function RowEnabled(AIndex: Integer): Boolean;
    procedure DoItemChange(AIndex: Integer); virtual;
    function CreatePopupList: TTyCustomListBox; override;
    procedure PaintFieldContent(P: TTyPainter; const ATextRect: TRect; const AStyle: TTyStyleSet); override;
    { A row pick must NOT commit/close — checking is a toggle, and the popup stays open. The
      checkbox toggle + field sync happen in the checklist / PopupCheckClick, so this is a no-op. }
    procedure DoPopupPick(AIndex: Integer); override;
    procedure SetStyle(AValue: TTyComboBoxStyle); override;
    { #161: the value is the ticks -- the field shows them, and OnChange is theirs. ItemIndex is
      a row nobody sees, so moving it tells nobody; the keys on the closed field that step it
      in another combo open the list here, as a select-only combobox's do (WAI-ARIA), and
      Space opens it too. In the list the arrows move, Space ticks, Enter or Esc closes. }
    procedure SelectItem(AIndex: Integer); override;
    procedure FieldKeySelect(AIndex: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure DropDown; override;
    // Number of checked items.
    function CheckedCount: Integer;
    // The field summary (checked item texts joined by Separator, or EmptyText when none).
    function CheckedText: string;
    { Append a row with its state (and enabled flag) in ONE call, instead of Items.Add
      followed by Checked[Items.Count-1] -- an index the caller has to get right, and gets
      wrong onto the previous row. Overloads the inherited AddItem(text, TObject) rather
      than hiding it. }
    procedure AddItem(const AItem: string; AState: TCheckBoxState;
      AEnabled: Boolean = True); overload;
    { Replace every row from AItems, dropping all previous states. }
    procedure AssignItems(AItems: TStrings);
    { Remove one row (and release its state). }
    procedure DeleteItem(AIndex: Integer);
    { Bulk-set every row. AAllowGrayed=False skips rows currently grayed, AAllowDisabled=
      False skips disabled rows -- so "check everything the user may actually change" is
      one call and not a loop the caller has to get the exclusions right in. }
    procedure CheckAll(AState: TCheckBoxState; AAllowGrayed: Boolean = True;
      AAllowDisabled: Boolean = True);
    { Advance one row through the cycle a click would take it: unchecked -> checked with
      AllowGrayed off, unchecked -> grayed -> checked with it on (LCL's order). }
    procedure Toggle(AIndex: Integer);
    property Checked[AIndex: Integer]: Boolean read GetChecked write SetChecked;
    { The full tri-state. Checked[] is the two-state view of the same slot; cbGrayed reads
      as NOT checked, which is what "partially selected" has to mean for a summary. }
    property State[AIndex: Integer]: TCheckBoxState read GetState write SetState;
    { A disabled row still shows and is still settable from code, but the user's click and
      Space are refused -- the "unavailable on your licence" row, without deleting it. }
    property ItemEnabled[AIndex: Integer]: Boolean read GetItemEnabled write SetItemEnabled;
    { Test seam: run the popup -> combo state transfer against a list built by hand, so
      the disabled-row veto can be exercised without a real popup window. }
    procedure PullChecksForTest(AList: TTyCustomCheckListBox);
    { The application's per-item slot -- LCL's TCustomCheckCombo.Objects[] (comboex.pas:327),
      which reads and writes TCheckComboItemState.Data. Items.Objects[] belongs to the
      control: writing app data straight into it is what used to destroy the check states,
      and what the check states used to destroy. An object attached the idiomatic way
      (Items.AddObject) is adopted into Data on first use, so either order works. }
    property Objects[AIndex: Integer]: TObject read GetItemObject write SetItemObject;
    // Joins the checked item texts in the field summary (default ', ').
    property Separator: string read FSeparator write SetSeparator;
    // Shown in the field when nothing is checked (default '').
    property EmptyText: TTranslateString read FEmptyText write SetEmptyText;
    { Lets the user's toggle pass through cbGrayed. Off (LCL's default) the click cycle is
      the plain two-state one; Checked[] and CheckAll are unaffected either way. }
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    { Says WHICH row changed. The inherited OnChange fires too, but index-less, so a
      handler had to diff the whole list -- and a programmatic Checked[i] := True used to
      fire nothing at all, silently staling any view bound to the combo. }
    property OnItemChange: TTyCheckItemChangeEvent read FOnItemChange write FOnItemChange;
  end;

  { TTyCheckComboBox publishes TTyCustomCheckComboBox's properties; everything lives in TTyCustomCheckComboBox. }
  TTyCheckComboBox = class(TTyCustomCheckComboBox)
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
    property Text;
    property DropDownCount;
    property Sorted;
    property Style;
    property ItemHeight;
    property ItemWidth;
    property TextHint;
    property AutoDropDown;
    property OnDrawItem;
    property OnMeasureItem;
    property OnChange;
    property OnSelect;
    property OnDropDown;
    property OnCloseUp;
    property OnGetItems;
    property Align;
    property Anchors;
    property Separator;
    property EmptyText;
    property AllowGrayed;
    property OnItemChange;
  end;

implementation

type
  TCheckItemsAccess = class(TStringList);  // TStrings.UpdateCount is protected

{ Items.Objects[] may hold nil, one of our state objects, or the application's own object.
  The class test must never run on the popup checklist's raw 0/1 flags: TObject(1) has no
  VMT, so `is` would dereference address 1 and take the process down. Nothing inside the
  first page is a pointer on any platform we target, so that is the sentinel guard. }
function TyCheckComboStateOf(AObj: TObject): TTyCheckComboItemState;
begin
  Result := nil;
  if PtrUInt(AObj) < 4096 then Exit;
  if AObj is TTyCheckComboItemState then Result := TTyCheckComboItemState(AObj);
end;

{ TTyCheckComboPopupList }

procedure TTyCheckComboPopupList.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  cs: TTyStyleSet;
  combo: TTyCustomCheckComboBox;
  st: TCheckBoxState;
  rowEnabled: Boolean;
  pad, sz, boxTop: Integer;
  boxR, textR: TRect;
  states: TTyStateSet;
  ink: TTyColor;
begin
  { Owner-draw first: this override replaces the whole row, so leaving it to an inherited
    call would be too late. True only when the combo has an owner-draw Style AND a handler;
    the themed row background is already down and the handler runs after EndPaint, from the
    Paint override below. Note what this costs the caller: the CHECK BOX goes with the rest
    of the default content, because the host asked to paint the row. Toggling still works --
    the hit test is not part of the paint. }
  if TyComboCollectRowOwnerDraw(Self, ARowRect, AIndex) then Exit;
  { The Owner is the combo (Create(Self) in CreatePopupList); it holds the only tri-state
    truth. Without an owner we are a plain two-state checklist -- fall back rather than
    guess. }
  if not (Owner is TTyCustomCheckComboBox) then
  begin
    inherited PaintItemContent(P, ARowRect, AIndex, AStyle);
    Exit;
  end;
  combo := TTyCustomCheckComboBox(Owner);
  st := combo.RowState(AIndex);
  rowEnabled := combo.RowEnabled(AIndex);

  pad := P.Scale(4);
  sz := (ARowRect.Bottom - ARowRect.Top) - 2 * pad;
  if sz < P.Scale(6) then sz := P.Scale(6);
  boxTop := ARowRect.Top + ((ARowRect.Bottom - ARowRect.Top) - sz) div 2;
  boxR := Rect(ARowRect.Left + pad, boxTop, ARowRect.Left + pad + sz, boxTop + sz);

  { Box chrome from the shared 'TyCheckBox' token, exactly as TTyCheckListBox resolves it
    -- ticked AND grayed are both "engaged", so both take :active; a disabled row asks the
    theme for :disabled instead of dimming a hardcoded colour here. }
  states := [];
  if st in [cbChecked, cbGrayed] then Include(states, tysActive);
  if not rowEnabled then Include(states, tysDisabled);
  if states = [] then states := [tysNormal];
  cs := ActiveController.Model.ResolveStyle('TyCheckBox', '', states);
  if tpBackground in cs.Present then
    P.FillBackground(boxR, cs.Background, cs.BorderRadius, (tpBorderColor in cs.Present) and (cs.BorderWidth > 0));
  if (tpBorderColor in cs.Present) and (cs.BorderWidth > 0) then
    P.StrokeBorder(boxR, cs.BorderRadius, cs.BorderWidth, cs.BorderColor);
  { v3/C5 glyph override, same call shape TTyCheckBox uses for its own three states. }
  case st of
    cbChecked: TyDrawGlyph(P, ActiveController, boxR, '--glyph-check', tgCheck, cs.TextColor, 2);
    cbGrayed:  TyDrawGlyph(P, ActiveController, boxR, '--glyph-check-indeterminate',
                 tgCheckIndeterminate, cs.TextColor, 2);
  end;

  { Row text: a disabled row takes the list's own :disabled ink so it reads as
    unavailable without the caller having to grey the string itself. }
  ink := AStyle.TextColor;
  if not rowEnabled then
    ink := ActiveController.Model.ResolveStyle(GetStyleTypeKey, '', [tysDisabled]).TextColor;
  textR := Rect(boxR.Right + pad, ARowRect.Top,
    ARowRect.Right - P.Scale(AStyle.Padding.Right), ARowRect.Bottom);
  P.DrawText(textR, Items[AIndex], AStyle.FontName, ResolveFontSize(AStyle),
    AStyle.FontWeight, ink, taLeftJustify, tlCenter, True);
end;

procedure TTyCheckComboPopupList.RenderWithOwnerDraw(ACanvas: TCanvas; const ARect: TRect;
  APPI: Integer);
begin
  TyComboBeginRowOwnerDraw(Self);
  RenderTo(ACanvas, ARect, APPI);   // collects during the row loop; ends with EndPaint
  TyComboDispatchRowOwnerDraw(Self, ACanvas, ARect);
end;

procedure TTyCheckComboPopupList.Paint;
begin
  RenderWithOwnerDraw(Canvas, ClientRect, Font.PixelsPerInch);
end;

function TTyCheckComboPopupList.RowHeight(AIndex: Integer): Integer;
begin
  Result := TyComboMeasureRowHeight(Self, AIndex, inherited RowHeight(AIndex));
end;

{ TTyCustomCheckComboBox }

procedure TTyCustomCheckComboBox.SetSeparator(const AValue: string);
begin
  if FSeparator = AValue then Exit;
  FSeparator := AValue;
  Invalidate;
end;

constructor TTyCustomCheckComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSeparator := ', ';
  FEmptyText := '';
  FAllowGrayed := False;
  FStates := TList.Create;
end;

destructor TTyCustomCheckComboBox.Destroy;
var
  i: Integer;
begin
  for i := 0 to FStates.Count - 1 do
    TTyCheckComboItemState(FStates[i]).Free;
  FStates.Free;
  inherited Destroy;
end;

function TTyCustomCheckComboBox.EnsureState(AIndex: Integer): TTyCheckComboItemState;
var
  raw: TObject;
begin
  raw := Items.Objects[AIndex];
  Result := TyCheckComboStateOf(raw);
  if Result <> nil then Exit;
  { Anything already in the slot is the application's -- Items.AddObject(s, Data) is the
    idiomatic way to attach it -- so adopt it as Data instead of dropping it on the floor. }
  Result := TTyCheckComboItemState.Create;
  Result.State := cbUnchecked;
  Result.Enabled := True;
  Result.Data := raw;
  { Only ever grows on a WRITE (a check, or an Objects[] set): reading must not mutate
    Items, or every repaint would fire the base class's ItemsChanged. }
  if FStates.Count > 2 * Items.Count + 8 then SweepStates;
  FStates.Add(Result);
  Items.Objects[AIndex] := Result;
end;

procedure TTyCustomCheckComboBox.SweepStates;
{ Mark and sweep: Items.Delete / Items.Clear / Items.Assign drop our pointers without
  telling us, so states that are no longer reachable from any row are collected here.
  Called from EnsureState only once the pool has outgrown the list, so a list that is
  merely being filled never pays for it. }
var
  i: Integer;
  st: TTyCheckComboItemState;
begin
  for i := 0 to FStates.Count - 1 do
    TTyCheckComboItemState(FStates[i]).Live := False;
  for i := 0 to Items.Count - 1 do
  begin
    st := TyCheckComboStateOf(Items.Objects[i]);
    if st <> nil then st.Live := True;
  end;
  for i := FStates.Count - 1 downto 0 do
  begin
    st := TTyCheckComboItemState(FStates[i]);
    if not st.Live then
    begin
      FStates.Delete(i);
      st.Free;
    end;
  end;
end;

function TTyCustomCheckComboBox.GetState(AIndex: Integer): TCheckBoxState;
var
  st: TTyCheckComboItemState;
begin
  Result := cbUnchecked;
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  { A read never materialises a state: an item that has none is simply unchecked, and an
    item carrying only the app's object is unchecked too (that used to read as CHECKED). }
  st := TyCheckComboStateOf(Items.Objects[AIndex]);
  if st <> nil then Result := st.State;
end;

procedure TTyCustomCheckComboBox.SyncState(AIndex: Integer);
var
  lst: TTyCustomCheckListBox;
  batching, tick: Boolean;
begin
  batching := TCheckItemsAccess(Items).UpdateCount > 0;
  if (PopupList is TTyCustomCheckListBox) and (AIndex < PopupList.Items.Count) then
  begin
    lst := TTyCustomCheckListBox(PopupList);
    { Keep flags readable from OnItemChange while deferring the popup's repaint too. }
    if batching and not FUpdatingPopup then
    begin
      lst.Items.BeginUpdate;
      FUpdatingPopup := True;
    end;
    tick := GetChecked(AIndex);
    if lst.Checked[AIndex] <> tick then
      lst.Checked[AIndex] := tick
    else if not batching then
      lst.Invalidate;   // enabled or grayed changed without changing the binary flag
  end;
  { The outermost Items.EndUpdate calls ItemsChanged even if only a state object changed. }
  if not batching then Invalidate;
end;

procedure TTyCustomCheckComboBox.SetState(AIndex: Integer; AValue: TCheckBoxState);
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  if GetState(AIndex) = AValue then Exit;
  EnsureState(AIndex).State := AValue;
  SyncState(AIndex);
  DoItemChange(AIndex);
end;

function TTyCustomCheckComboBox.GetChecked(AIndex: Integer): Boolean;
begin
  { Two-state view of the same slot. cbGrayed is deliberately NOT checked: a partially
    selected row must not join the field summary or CheckedCount. }
  Result := GetState(AIndex) = cbChecked;
end;

procedure TTyCustomCheckComboBox.SetChecked(AIndex: Integer; AValue: Boolean);
begin
  if AValue then SetState(AIndex, cbChecked) else SetState(AIndex, cbUnchecked);
end;

function TTyCustomCheckComboBox.GetItemEnabled(AIndex: Integer): Boolean;
var
  st: TTyCheckComboItemState;
begin
  Result := True;             // no state yet == never disabled
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  st := TyCheckComboStateOf(Items.Objects[AIndex]);
  if st <> nil then Result := st.Enabled;
end;

procedure TTyCustomCheckComboBox.SetItemEnabled(AIndex: Integer; AValue: Boolean);
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  if GetItemEnabled(AIndex) = AValue then Exit;
  EnsureState(AIndex).Enabled := AValue;
  SyncState(AIndex);
  { No OnItemChange: LCL fires that for STATE changes only, and an app watching for
    "the user ticked something" must not be woken by a row merely being greyed. }
end;

function TTyCustomCheckComboBox.RowState(AIndex: Integer): TCheckBoxState;
begin
  Result := GetState(AIndex);
end;

function TTyCustomCheckComboBox.RowEnabled(AIndex: Integer): Boolean;
begin
  Result := GetItemEnabled(AIndex);
end;

procedure TTyCustomCheckComboBox.DoItemChange(AIndex: Integer);
begin
  if Assigned(FOnItemChange) then FOnItemChange(Self, AIndex);
end;

procedure TTyCustomCheckComboBox.AddItem(const AItem: string; AState: TCheckBoxState;
  AEnabled: Boolean);
var
  st: TTyCheckComboItemState;
begin
  { Build the state up front and hand it to Items.AddObject, so the row is never briefly
    in the list without one — EnsureState would otherwise adopt the nil slot on first
    touch, which is the same result by a longer road. }
  st := TTyCheckComboItemState.Create;
  st.State := AState;
  st.Enabled := AEnabled;
  st.Data := nil;
  FStates.Add(st);
  Items.AddObject(AItem, st);
end;

procedure TTyCustomCheckComboBox.AssignItems(AItems: TStrings);
begin
  { Every old state becomes unreachable in one step; the pool's sweep is what actually
    frees them, so nothing leaks and nothing dangles. }
  Items.Assign(AItems);
  SweepStates;
  Invalidate;
end;

procedure TTyCustomCheckComboBox.DeleteItem(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  Items.Delete(AIndex);      // the state it referenced is collected by the pool sweep
  Invalidate;
end;

procedure TTyCustomCheckComboBox.CheckAll(AState: TCheckBoxState; AAllowGrayed: Boolean;
  AAllowDisabled: Boolean);
var i: Integer; started: Boolean;
begin
  started := False;
  try
    for i := 0 to Items.Count - 1 do
    begin
      if GetState(i) = AState then Continue;
      if (not AAllowGrayed) and (GetState(i) = cbGrayed) then Continue;
      if (not AAllowDisabled) and (not GetItemEnabled(i)) then Continue;
      if not started then
      begin
        Items.BeginUpdate;
        started := True;
      end;
      SetState(i, AState);
    end;
  finally
    if started then Items.EndUpdate;
  end;
end;

procedure TTyCustomCheckComboBox.Toggle(AIndex: Integer);
const
  { LCL's cycle (comboex.inc:842). Note the grayed path is unchecked -> GRAYED -> checked,
    not checked -> grayed: this matches TCustomCheckCombo, not TTyCheckBox. }
  NextState: array [TCheckBoxState, Boolean] of TCheckBoxState =
    { AllowGrayed:      False         True     }
    ((cbChecked,   cbGrayed),      { cbUnchecked }
     (cbUnchecked, cbUnchecked),   { cbChecked   }
     (cbChecked,   cbChecked));    { cbGrayed    }
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  SetState(AIndex, NextState[GetState(AIndex), FAllowGrayed]);
end;

function TTyCustomCheckComboBox.GetItemObject(AIndex: Integer): TObject;
var
  st: TTyCheckComboItemState;
begin
  Result := nil;
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  st := TyCheckComboStateOf(Items.Objects[AIndex]);
  { No state yet == nothing has been checked here, so the raw slot still holds exactly what
    Items.AddObject put there. Reading it back costs no allocation. }
  if st <> nil then Result := st.Data else Result := Items.Objects[AIndex];
end;

procedure TTyCustomCheckComboBox.SetItemObject(AIndex: Integer; AValue: TObject);
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  EnsureState(AIndex).Data := AValue;
end;

procedure TTyCustomCheckComboBox.SetEmptyText(const AValue: TTranslateString);
begin
  if FEmptyText = AValue then Exit;
  FEmptyText := AValue;
  Invalidate;
end;

function TTyCustomCheckComboBox.CheckedCount: Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to Items.Count - 1 do
    if GetChecked(i) then Inc(Result);
end;

function TTyCustomCheckComboBox.CheckedText: string;
var i: Integer;
begin
  Result := '';
  for i := 0 to Items.Count - 1 do
    if GetChecked(i) then
    begin
      if Result <> '' then Result := Result + FSeparator;
      Result := Result + Items[i];
    end;
  if Result = '' then Result := FEmptyText;
end;

procedure TTyCustomCheckComboBox.PushChecksToList(AList: TTyCustomCheckListBox);
var i: Integer; tick, started: Boolean;
begin
  if AList = nil then Exit;
  started := False;
  try
    for i := 0 to AList.Items.Count - 1 do
    begin
      tick := GetChecked(i);
      { Compare the raw slot. A state pointer copied by Items.Assign also reads
        as unchecked in a checklist, but must be replaced even for that state. }
      if PtrInt(AList.Items.Objects[i]) = Ord(tick) then Continue;
      if not started then
      begin
        AList.Items.BeginUpdate;
        started := True;
      end;
      AList.Checked[i] := tick;
    end;
  finally
    if started then AList.Items.EndUpdate;
  end;
end;

procedure TTyCustomCheckComboBox.DoItemsChanged;
begin
  { The popup list lives until combo destruction. Finish its batch even if an
    OnItemChange handler closed the popup before Items.EndUpdate. }
  if FUpdatingPopup then
  begin
    FUpdatingPopup := False;
    PopupList.Items.EndUpdate;
  end;
  inherited DoItemsChanged;
end;

procedure TTyCustomCheckComboBox.SyncOpenItems;
begin
  { Equals compares captions. When only the ticks changed keep the user's
    highlight and scroll position. After a refill translate the copied pointers. }
  if not (PopupList is TTyCustomCheckListBox) then
  begin
    inherited SyncOpenItems;
    Exit;
  end;
  if not Items.Equals(PopupList.Items) then inherited SyncOpenItems;
  PushChecksToList(TTyCustomCheckListBox(PopupList));
end;

procedure TTyCustomCheckComboBox.PullChecksFromList(AList: TTyCustomCheckListBox);
var i: Integer; v: Boolean;
begin
  if AList = nil then Exit;
  for i := 0 to Items.Count - 1 do
    if i < AList.Items.Count then
    begin
      v := AList.Checked[i];
      if GetChecked(i) = v then Continue;   // untouched rows never allocate a state
      { A disabled row refuses the USER's flip and is pushed back to what it was, which is
        where the veto has to live: the popup checklist toggles on any row it is clicked
        on, and its toggle logic is private to that class. Code writing Checked[]/State[]
        goes through the setters and is deliberately NOT vetoed. }
      if not GetItemEnabled(i) then
      begin
        AList.Checked[i] := GetChecked(i);
        Continue;
      end;
      { Toggle, not SetChecked(i, v): the popup only ever knows a raw 0/1, so it cannot
        express "and now show grayed". Routing the user's click through the same cycle the
        keyboard would use is what makes AllowGrayed reachable by mouse at all. }
      Toggle(i);                            // fires OnItemChange with the row index
      AList.Checked[i] := GetChecked(i);    // the cycle may not have landed where the click aimed
    end;
end;

procedure TTyCustomCheckComboBox.PullChecksForTest(AList: TTyCustomCheckListBox);
begin
  PullChecksFromList(AList);
end;

procedure TTyCustomCheckComboBox.PopupCheckClick(Sender: TObject);
begin
  { A checkbox was toggled in the popup: pull the states back out of the popup COPY (same
    order — csDropDownList never filters), repaint the field summary, and notify. The popup
    stays open. }
  if not (PopupList is TTyCustomCheckListBox) then Exit;
  PullChecksFromList(TTyCustomCheckListBox(PopupList));
  Invalidate;
  if Assigned(OnChange) then OnChange(Self);
end;

procedure TTyCustomCheckComboBox.DropDown;
begin
  { The base fills the popup list with Items.Assign, which copies our state POINTERS into a
    control that reads that slot as a raw 0/1 flag — every row would come up ticked. }
  inherited DropDown;
  { Any check list, not just the library's: a descendant's CreatePopupList may hand over its
    own TTyCustomCheckListBox. It cannot reach PopupCheckClick (private) to wire the tick
    back, so the combo wires it here unless the list already has a handler of its own. }
  if PopupList is TTyCustomCheckListBox then
  begin
    if not Assigned(TTyCustomCheckListBox(PopupList).OnClickCheck) then
      TTyCustomCheckListBox(PopupList).OnClickCheck := @PopupCheckClick;
    PushChecksToList(TTyCustomCheckListBox(PopupList));
  end;
end;

function TTyCustomCheckComboBox.CreatePopupList: TTyCustomListBox;
var lst: TTyCheckComboPopupList;
begin
  lst := TTyCheckComboPopupList.Create(Self);
  lst.OnClickCheck := @PopupCheckClick;
  Result := lst;
end;

procedure TTyCustomCheckComboBox.PaintFieldContent(P: TTyPainter; const ATextRect: TRect;
  const AStyle: TTyStyleSet);
var summary: string;
begin
  summary := CheckedText;
  { Nothing ticked and no EmptyText: fall back to the inherited placeholder rather than
    painting an empty field. EmptyText stays the more specific answer when it is set. }
  if summary = '' then
  begin
    PaintTextHint(P, ATextRect, AStyle);
    Exit;
  end;
  P.DrawText(ATextRect, summary, AStyle.FontName, ResolveFontSize(AStyle),
    AStyle.FontWeight, AStyle.TextColor, taLeftJustify, tlCenter, True);
end;

procedure TTyCustomCheckComboBox.DoPopupPick(AIndex: Integer);
begin
  // Intentionally empty: no single-item commit, no close (see class header).
end;

procedure TTyCustomCheckComboBox.SelectItem(AIndex: Integer);
begin
  BeginQuietChange;
  try
    inherited SelectItem(AIndex);
  finally
    EndQuietChange;
  end;
end;

procedure TTyCustomCheckComboBox.FieldKeySelect(AIndex: Integer);
begin
  if not DroppedDown then DropDown;
  { The row the key landed on is where the list's highlight starts. A highlight, not a tick:
    the list's change goes to DoPopupPick, which ticks nothing. }
  if DroppedDown and (PopupList <> nil) and (AIndex < PopupList.Items.Count) then
    PopupList.SelectItem(AIndex);
end;

procedure TTyCustomCheckComboBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_SPACE) and (Shift = []) and IsEnabled and not DroppedDown then
  begin
    DropDown;
    Key := 0;
  end;
end;

procedure TTyCustomCheckComboBox.SetStyle(AValue: TTyComboBoxStyle);
begin
  { Multi-check is pick-only: an editable, prefix-FILTERED field cannot express a set of
    ticks. Take the EDIT BOX off the requested style rather than replacing the style whole
    -- LCL spells that TComboBoxStyleHelper.SetEditBox(False). The distinction is the whole
    point now that owner-draw exists: it is orthogonal to editability, so csOwnerDrawFixed
    must reach the base intact instead of being flattened to csDropDownList along with it. }
  inherited SetStyle(TyComboStylePickOnly(AValue));
end;

end.
