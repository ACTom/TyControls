unit tyControls.CheckListBox;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, StdCtrls, LCLType,
  tyControls.Types, tyControls.Painter, tyControls.StyleModel, tyControls.Base,
  tyControls.ListBox;

type
  { A list box with a checkbox per row (via the TTyListBox.PaintItemContent hook).
    Per-row state is packed into Items.Objects[i] so it stays aligned with the item through
    Sorted / Delete (no parallel array that could desync):

        bits 0-1  Ord(State)  -- cbUnchecked / cbChecked / cbGrayed
        bit  2    disabled    -- 0 means enabled, so an untouched nil Objects[] entry is a
                                 plain enabled unchecked row, and every list written before
                                 tri-state existed (which stored 0/1) still reads correctly

    The header flag (Header[]) is NOT in Objects[]: it is the control's own, in the row's
    RowTag, which the base keeps with the row through inserts, deletes, Exchange, Move and
    sorting. An application's small integer id in Objects[] cannot make a row a header.

    Click the checkbox column — or press Space on the selected row — to toggle; selection
    otherwise works as in TTyListBox. A row turned off through ItemEnabled[] refuses both
    and renders in the theme's disabled row style. Checkbox chrome comes from the
    'TyCheckBox' token. OnClickCheck fires when a check toggles.

    OWNER DRAW (Style lbOwnerDrawFixed / lbOwnerDrawVariable + OnDrawItem) hands the handler the
    row's TEXT area: the check box stays the box's to paint, as in LCL and VCL (both shift the
    item rect past the check before calling OnDrawItem). It has to -- the click that toggles a
    row is tested against the square this control draws, and a check box painted by the
    handler somewhere else would look clickable where it is not. A header row has no check
    box, so its handler gets the whole row, its band already down.

    No virtual mode: a row's check state lives in Items with the row, and a virtual list has no
    Items to keep it in. lbVirtual acts as lbStandard here, lbVirtualOwnerDraw as
    lbOwnerDrawFixed (AllowsVirtualStyle). }
  TTyCustomCheckListBox = class(TTyCustomListBox)
  private
    FAllowGrayed: Boolean;
    FOnClickCheck: TNotifyEvent;
    function GetChecked(AIndex: Integer): Boolean;
    procedure SetChecked(AIndex: Integer; AValue: Boolean);
    function GetState(AIndex: Integer): TCheckBoxState;
    procedure SetState(AIndex: Integer; AValue: TCheckBoxState);
    function GetItemEnabled(AIndex: Integer): Boolean;
    procedure SetItemEnabled(AIndex: Integer; AValue: Boolean);
    function GetHeader(AIndex: Integer): Boolean;
    procedure SetHeader(AIndex: Integer; AValue: Boolean);
    function GetHeaderColor: TColor;
    procedure SetHeaderColor(AValue: TColor);
    function GetHeaderBackgroundColor: TColor;
    procedure SetHeaderBackgroundColor(AValue: TColor);
    { A header colour's token, as HeaderColor reads it: clDefault when the control does not set
      it; and the write. }
    function OwnHeaderColor(const AToken: string): TColor;
    procedure PutHeaderColor(const AToken: string; AValue: TColor);
    { The packed word for AIndex, and the write-back. Out of range reads 0. }
    function ItemFlags(AIndex: Integer): PtrInt;
    procedure SetItemFlags(AIndex: Integer; AFlags: PtrInt);
  protected
    { The toggle column, in device px, client coordinates -- everything from the row's leading
      edge to just past the box. It used to be a WIDTH measured from x=0, which was only ever
      right because the column started at x=0; the leading edge moves twice now (a mirrored
      box docks its scrollbar on the left, and the column with it), so the zone is a rect.
      Protected so a guard can assert it against the box PaintItemContent actually drew --
      the two agreeing is the whole point of TyCheckBoxSlotRect. }
    function CheckZoneRect: TRect;
    { The same zone for one row, measured on that row's own rect -- the one the click is
      tested against. It is CheckZoneRect's band cut to the row where every row has the one
      height in one column; a row that is taller (lbOwnerDrawVariable) has a larger square,
      and with Columns each cell has a check box of its own. }
    function CheckZoneRectOf(ARow: Integer): TRect;
    { The look of a header row in AStates: the theme's TyCheckListHeader, with the control's
      own HeaderColor / HeaderBackgroundColor over it. }
    function HeaderStyle(const AStates: TTyStateSet): TTyStyleSet;
    function PaintItemChrome(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet): TRect; override;
    function ItemContentStyle(AIndex: Integer; const AStyle: TTyStyleSet): TTyStyleSet; override;
    procedure PaintItemDefault(P: TTyPainter; const ARect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
    function ItemStatesFor(AIndex: Integer; ABaseStates: TTyStateSet): TTyStateSet; override;
    { Header rows are captions: never selected, stepped over by the keys -- the same rule
      TTyOfficeListBox's group rows follow. }
    function RowSelectable(AIndex: Integer): Boolean; override;
    function FocusTarget(ATarget: Integer): Integer; override;
    function AllowsVirtualStyle: Boolean; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { Raised after a row's check state changed by user action. }
    procedure ClickCheck; virtual;
  public
    { Single selection lands on an item: a header asked for (ItemIndex, a click's target)
      gives way to the nearest item in the direction of travel. }
    procedure SelectItem(AIndex: Integer); override;
    // Number of checked items (cbGrayed counts, as LCL's Checked[] reports it checked).
    function CheckedCount: Integer;
    { Advance AIndex through the state cycle: Unchecked -> Checked -> Unchecked, or, with
      AllowGrayed, Unchecked -> Grayed -> Checked -> Unchecked. LCL's NextStateMap
      (checklst.pas:233-243) value for value. A disabled row does not move. }
    procedure Toggle(AIndex: Integer);
    { Put every row into AState. aAllowGrayed=False leaves rows that are already cbGrayed
      alone; aAllowDisabled=False leaves rows ItemEnabled[] turned off. LCL checklst.pas:246. }
    procedure CheckAll(AState: TCheckBoxState; aAllowGrayed: Boolean = True;
      aAllowDisabled: Boolean = True);
    { Checked[] is the two-value view of State[]: reading it reports cbGrayed as CHECKED
      (LCL checklst.pas:279-282), writing it sets cbChecked / cbUnchecked outright. }
    property Checked[AIndex: Integer]: Boolean read GetChecked write SetChecked;
    { The full three-value state. LCL checklst.pas:85. Without it a "partially selected"
      row -- a parent whose children disagree -- had no way to say so. }
    property State[AIndex: Integer]: TCheckBoxState read GetState write SetState;
    { Turn one row off: it renders in the disabled row style and neither a click nor Space
      can toggle it. LCL checklst.pas:84 plus its keyboard gate at :336. An options list
      where some choices are unavailable no longer has to delete the rows. }
    property ItemEnabled[AIndex: Integer]: Boolean read GetItemEnabled write SetItemEnabled;
    { Whether the user's toggle passes through cbGrayed. LCL checklst.pas:79, default
      False -- and the same name and default TTyCheckBox already carries. }
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    property OnClickCheck: TNotifyEvent read FOnClickCheck write FOnClickCheck;
    { Make row AIndex a header: a caption over the rows below it, drawn as a band in the
      header look, with no check box. It is not checkable -- not by a click, not by Space, not
      by CheckAll -- and not selectable: the keys step over it. Its state reads cbUnchecked.
      LCL's and VCL's Header[] (checklst.pas:81). False for an index out of range. }
    property Header[AIndex: Integer]: Boolean read GetHeader write SetHeader;
    { The header rows' text and band colours for this list -- views of the tokens
      --checklist-header-color and --checklist-header-background in StyleOverride, which is what
      the .lfm keeps (hence stored False). clDefault: the theme's (TyCheckListHeader), which is
      where a skin dresses every list's headers at once. VCL's HeaderColor /
      HeaderBackgroundColor. }
    property HeaderColor: TColor read GetHeaderColor write SetHeaderColor stored False;
    property HeaderBackgroundColor: TColor read GetHeaderBackgroundColor
      write SetHeaderBackgroundColor stored False;
  end;

  { TTyCheckListBox publishes TTyCustomCheckListBox's properties; everything lives in TTyCustomCheckListBox. }
  TTyCheckListBox = class(TTyCustomCheckListBox)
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
    property Align;
    property Anchors;
    property AllowGrayed;
    property HeaderColor;
    property HeaderBackgroundColor;
    property OnClickCheck;
  end;

{ THE CHECK BOX INSIDE ONE ROW -- the only arithmetic in this control that says where the
  square is, and therefore the only one that can be wrong.

  PaintItemContent draws it here and MouseDown toggles when the click lands in the column
  around it; both go through this function with the same ARightToLeft, so there is no
  arrangement in which a mirrored box is drawn on one side and answers clicks on the other.
  That split -- painted right, clicked left -- is the exact defect this pass has been closing
  across the library, and it was live here in the shape of two independent formulas: a
  Left+pad+size rect in the painter and a Padding.Left+pad+size+pad WIDTH in the hit test,
  agreeing only because both happened to start from zero.

  APad is the scaled gap between the row edge and the box, and between the box and the text.
  The square is the row height less a pad top and bottom, floored so a very short row still
  gets something clickable. }
function TyCheckBoxSlotRect(const ARowRect: TRect; APad: Integer;
  ARightToLeft: Boolean): TRect;

const
  { The header rows' ink and band: the theme sets them on :root and TyCheckListHeader reads
    them; HeaderColor / HeaderBackgroundColor set them for one list in its StyleOverride. }
  TyCheckListHeaderColorToken      = '--checklist-header-color';
  TyCheckListHeaderBackgroundToken = '--checklist-header-background';

implementation

uses
  tyControls.Css.Parser;   // TyOverrideWith -- HeaderColor / HeaderBackgroundColor write StyleOverride

function TyCheckBoxSlotRect(const ARowRect: TRect; APad: Integer;
  ARightToLeft: Boolean): TRect;
var
  sz, rowH, boxTop: Integer;
begin
  rowH := ARowRect.Bottom - ARowRect.Top;
  sz := rowH - 2 * APad;
  if sz < 6 then sz := 6;
  boxTop := ARowRect.Top + (rowH - sz) div 2;
  if ARightToLeft then
    Result := Rect(ARowRect.Right - APad - sz, boxTop, ARowRect.Right - APad, boxTop + sz)
  else
    Result := Rect(ARowRect.Left + APad, boxTop, ARowRect.Left + APad + sz, boxTop + sz);
end;

const
  { Bit layout of the packed per-row word in Items.Objects[i]. See the class comment for
    why 'disabled' rather than 'enabled' occupies bit 2. }
  ckStateMask = PtrInt(3);
  ckDisabled  = PtrInt(4);
  ckAllBits   = ckStateMask or ckDisabled;
  { Bit 0 of the row's RowTag (the control's own word beside the row, not Objects[]). }
  ckHeaderTag = PtrInt(1);

function TTyCustomCheckListBox.ItemFlags(AIndex: Integer): PtrInt;
begin
  Result := 0;
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  Result := PtrInt(Items.Objects[AIndex]);
  { Anything with bits outside our range is not ours -- an application (or
    TTyCheckComboBox, which parks a state object there) put a real pointer in Objects[].
    Report 0: such a row is unchecked and enabled, and the next write overwrites the slot
    wholesale rather than rewriting someone else's low bits in place. Reading a pointer as
    "checked" merely because it is non-zero is what made a row carrying app data drop down
    pre-ticked. }
  if (Result and not ckAllBits) <> 0 then Result := 0;
end;

procedure TTyCustomCheckListBox.SetItemFlags(AIndex: Integer; AFlags: PtrInt);
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  if PtrInt(Items.Objects[AIndex]) = AFlags then Exit;
  { TStringList.PutObject notifies the list box, once at the outermost EndUpdate
    when the caller batches the writes. }
  Items.Objects[AIndex] := TObject(AFlags);
end;

function TTyCustomCheckListBox.GetState(AIndex: Integer): TCheckBoxState;
var v: PtrInt;
begin
  { A caption has no check, whatever its Objects[] slot holds -- the application may have
    written a value there that reads as one. }
  if GetHeader(AIndex) then Exit(cbUnchecked);
  v := ItemFlags(AIndex) and ckStateMask;
  // 3 is not a state; a caller that stuffed its own object into Objects[] should not make
  // this raise. Clamp rather than range-check.
  if v > Ord(High(TCheckBoxState)) then v := Ord(cbUnchecked);
  Result := TCheckBoxState(v);
end;

procedure TTyCustomCheckListBox.SetState(AIndex: Integer; AValue: TCheckBoxState);
begin
  { A header has no check to set (Header[]): the write is refused rather than kept out of
    sight, where it would come back the moment the row stopped being a header. }
  if GetHeader(AIndex) then Exit;
  SetItemFlags(AIndex, (ItemFlags(AIndex) and not ckStateMask) or PtrInt(Ord(AValue)));
end;

function TTyCustomCheckListBox.GetHeader(AIndex: Integer): Boolean;
begin
  Result := (RowTag[AIndex] and ckHeaderTag) <> 0;
end;

procedure TTyCustomCheckListBox.SetHeader(AIndex: Integer; AValue: Boolean);
var f: PtrInt;
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  if GetHeader(AIndex) = AValue then Exit;
  { The flag is the control's, beside the row (RowTag): Objects[] stays the application's.
    A row that becomes a caption drops its check -- only when the slot holds one of ours, so
    an application's object or id there is left exactly as it was. }
  if AValue then
  begin
    f := ItemFlags(AIndex);
    if (f and ckStateMask) <> 0 then SetItemFlags(AIndex, f and not ckStateMask);
    RowTag[AIndex] := RowTag[AIndex] or ckHeaderTag;
  end
  else
    RowTag[AIndex] := RowTag[AIndex] and not ckHeaderTag;
  Invalidate;
  { A row that became a caption cannot stay selected: it goes back to no selection, as a
    selected row that is deleted does (reported, being a change the code made). }
  if AValue and Selected[AIndex] then
    Selected[AIndex] := False;
end;

function TTyCustomCheckListBox.OwnHeaderColor(const AToken: string): TColor;
var
  c: TTyColor;
begin
  // a transparent colour is no colour: not set (RichEdit's PaperColor reads its token so)
  if OwnStyleColor(AToken, c) and (TyAlphaOf(c) > 0) then
    Result := TyColorToLCL(c)
  else
    Result := clDefault;
end;

procedure TTyCustomCheckListBox.PutHeaderColor(const AToken: string; AValue: TColor);
var
  rgb: TColor;
begin
  { Set to the colour it already shows, nothing is rewritten: the Object Inspector, a copy
    and Assign all do that, and a value written by hand has to survive it. }
  if OwnHeaderColor(AToken) = AValue then Exit;
  if (AValue = clDefault) or (AValue = clNone) then
    StyleOverride := TyOverrideWith(StyleOverride, AToken, '')
  else
  begin
    rgb := ColorToRGB(AValue);   // a system colour as it is now
    StyleOverride := TyOverrideWith(StyleOverride, AToken,
      Format('#%.2X%.2X%.2X', [Red(rgb), Green(rgb), Blue(rgb)]));
  end;
  Invalidate;
end;

function TTyCustomCheckListBox.GetHeaderColor: TColor;
begin
  Result := OwnHeaderColor(TyCheckListHeaderColorToken);
end;

procedure TTyCustomCheckListBox.SetHeaderColor(AValue: TColor);
begin
  PutHeaderColor(TyCheckListHeaderColorToken, AValue);
end;

function TTyCustomCheckListBox.GetHeaderBackgroundColor: TColor;
begin
  Result := OwnHeaderColor(TyCheckListHeaderBackgroundToken);
end;

procedure TTyCustomCheckListBox.SetHeaderBackgroundColor(AValue: TColor);
begin
  PutHeaderColor(TyCheckListHeaderBackgroundToken, AValue);
end;

function TTyCustomCheckListBox.HeaderStyle(const AStates: TTyStateSet): TTyStyleSet;
var
  c: TTyColor;
begin
  { The list's font face, but the header's own ink: a Font.Color on the list colours its
    items, the header keeps the colour its token gives it (AInk False). }
  Result := PartStyle('TyCheckListHeader', '', AStates, False);
  { The theme's rule reads the :root tokens; a token the control sets for itself in
    StyleOverride is laid over it here, because the theme cannot see one control's tokens. }
  if OwnStyleColor(TyCheckListHeaderColorToken, c) and not (tysDisabled in AStates) then
  begin
    Result.TextColor := c;
    Include(Result.Present, tpTextColor);
  end;
  if OwnStyleColor(TyCheckListHeaderBackgroundToken, c) then
  begin
    Result.Background := Default(TTyFill);
    Result.Background.Kind := tfkSolid;
    Result.Background.Color := c;
    Include(Result.Present, tpBackground);
  end;
end;

function TTyCustomCheckListBox.GetChecked(AIndex: Integer): Boolean;
begin
  // cbGrayed reads as checked, exactly as LCL's GetChecked does (checklst.pas:279-282):
  // "not fully off" is what a two-value caller means by checked.
  Result := (AIndex >= 0) and (AIndex < Items.Count)
    and (GetState(AIndex) <> cbUnchecked);
end;

procedure TTyCustomCheckListBox.SetChecked(AIndex: Integer; AValue: Boolean);
begin
  if AValue then SetState(AIndex, cbChecked) else SetState(AIndex, cbUnchecked);
end;

function TTyCustomCheckListBox.GetItemEnabled(AIndex: Integer): Boolean;
begin
  Result := (ItemFlags(AIndex) and ckDisabled) = 0;
end;

procedure TTyCustomCheckListBox.SetItemEnabled(AIndex: Integer; AValue: Boolean);
var f: PtrInt;
begin
  f := ItemFlags(AIndex) and not ckDisabled;
  if not AValue then f := f or ckDisabled;
  SetItemFlags(AIndex, f);
end;

procedure TTyCustomCheckListBox.Toggle(AIndex: Integer);
const
  { LCL's NextStateMap, checklst.pas:233-243, value for value. }
  NextState: array[TCheckBoxState] of array[Boolean] of TCheckBoxState = (
    {cbUnchecked} (cbChecked,   cbGrayed),
    {cbChecked  } (cbUnchecked, cbUnchecked),
    {cbGrayed   } (cbChecked,   cbChecked));
begin
  if (AIndex < 0) or (AIndex >= Items.Count) then Exit;
  if not GetItemEnabled(AIndex) then Exit;   { a disabled row does not move }
  SetState(AIndex, NextState[GetState(AIndex)][FAllowGrayed]);   { nor a caption: SetState }
  { #164: no ClickCheck -- OnClickCheck is the user's click or Space, as in LCL (checklst.pas:242,
    :339); a toggle from code fired it too. }
end;

procedure TTyCustomCheckListBox.CheckAll(AState: TCheckBoxState; aAllowGrayed: Boolean;
  aAllowDisabled: Boolean);
var i: Integer; started: Boolean;
begin
  { EndUpdate notifies even for an empty batch. Start on the first changed row. }
  started := False;
  try
    for i := 0 to Items.Count - 1 do
    begin
      if GetHeader(i) then Continue;   // a caption has no check
      if GetState(i) = AState then Continue;
      if (not aAllowGrayed) and (GetState(i) = cbGrayed) then Continue;
      if (not aAllowDisabled) and (not GetItemEnabled(i)) then Continue;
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

procedure TTyCustomCheckListBox.ClickCheck;
begin
  if Assigned(FOnClickCheck) then FOnClickCheck(Self);
end;

function TTyCustomCheckListBox.CheckedCount: Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to Items.Count - 1 do
    if GetChecked(i) then Inc(Result);
end;

function TTyCustomCheckListBox.ItemStatesFor(AIndex: Integer; ABaseStates: TTyStateSet): TTyStateSet;
begin
  Result := inherited ItemStatesFor(AIndex, ABaseStates);
  // A row the host turned off must LOOK off. Without this ItemEnabled[] would only refuse
  // input, which reads to a user as a control that has stopped responding.
  if not GetItemEnabled(AIndex) then
  begin
    Exclude(Result, tysNormal);
    Exclude(Result, tysHover);
    Include(Result, tysDisabled);
  end
  else if GetHeader(AIndex) then
  begin
    { A caption is not an item: no hover under the pointer (it cannot be picked), and it
      is never the selection. Its band is the look. }
    Result := Result - [tysHover, tysActive] + [tysNormal];
  end;
end;

function TTyCustomCheckListBox.RowSelectable(AIndex: Integer): Boolean;
begin
  Result := inherited RowSelectable(AIndex) and not GetHeader(AIndex);
end;

function TTyCustomCheckListBox.FocusTarget(ATarget: Integer): Integer;
begin
  if GetHeader(ATarget) then
    Result := NearestSelectable(ATarget)
  else
    Result := ATarget;
end;

procedure TTyCustomCheckListBox.SelectItem(AIndex: Integer);
begin
  if GetHeader(AIndex) then
  begin
    AIndex := FocusTarget(AIndex);
    if AIndex < 0 then Exit;   // nothing but captions -- refuse
  end;
  inherited SelectItem(AIndex);
end;

function TTyCustomCheckListBox.AllowsVirtualStyle: Boolean;
begin
  Result := False;   // the checks live in Items; see the class comment
end;

function TTyCustomCheckListBox.CheckZoneRect: TRect;
var
  ppi, pad, sh, l, r: Integer;
  slot: TRect;
begin
  { Everything BEFORE the item text is the toggle column: the row's leading padding + the
    checkbox square + the gap after it. Built from the same row bounds RenderTo paints between
    and the same slot function PaintItemContent draws into, so the column cannot drift from
    the square inside it -- which is what the old width-from-zero did the moment either edge
    moved. The far end runs to the row's own edge so the leading padding stays clickable, the
    way it always was. }
  ppi := Font.PixelsPerInch;
  pad := MulDiv(4, ppi, 96);
  sh  := MulDiv(ItemHeight, ppi, 96);
  RowContentBounds(ClientWidth, ppi, l, r);
  slot := TyCheckBoxSlotRect(Rect(l, 0, r, sh), pad, RtlRowLayout);
  if RtlRowLayout then
    Result := Rect(slot.Left - pad, 0, ClientWidth, ClientHeight)
  else
    Result := Rect(0, 0, slot.Right + pad, ClientHeight);
end;

function TTyCustomCheckListBox.CheckZoneRectOf(ARow: Integer): TRect;
var
  pad: Integer;
  cell, slot: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if (ARow < 0) or (ARow >= Items.Count) then Exit;
  { The row as PaintItemContent gets it, and the slot drawn into it: the zone and the square
    come from the one rect. Out of columns it keeps CheckZoneRect's reach -- from the box's
    own edge, so the leading padding stays clickable; in columns a cell's zone starts at the
    cell. }
  pad := MulDiv(4, Font.PixelsPerInch, 96);
  cell := ItemContentRect(ARow);
  slot := TyCheckBoxSlotRect(cell, pad, RtlRowLayout);
  if RtlRowLayout then
  begin
    Result := Rect(slot.Left - pad, cell.Top, cell.Right, cell.Bottom);
    if Columns = 0 then Result.Right := ClientWidth;
  end
  else
  begin
    Result := Rect(cell.Left, cell.Top, slot.Right + pad, cell.Bottom);
    if Columns = 0 then Result.Left := 0;
  end;
end;

function TTyCustomCheckListBox.ItemContentStyle(AIndex: Integer;
  const AStyle: TTyStyleSet): TTyStyleSet;
begin
  if not GetHeader(AIndex) then Exit(AStyle);
  if GetItemEnabled(AIndex) then
    Result := HeaderStyle([tysNormal])
  else
    Result := HeaderStyle([tysDisabled]);
end;

function TTyCustomCheckListBox.PaintItemChrome(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet): TRect;
var
  cs, hs: TTyStyleSet;
  st: TCheckBoxState;
  pad: Integer;
  boxR: TRect;
  states: TTyStateSet;
begin
  if GetHeader(AIndex) then
  begin
    { A caption: the band across the row, and no check box. What is left for the text --
      or for OnDrawItem -- is the whole row. }
    hs := ItemContentStyle(AIndex, AStyle);
    if (tpBackground in hs.Present) and (TyAlphaOf(hs.Background.Color) > 0) then
      P.FillBackground(ARowRect, hs.Background, 0);
    Exit(ARowRect);
  end;
  st := GetState(AIndex);
  pad := P.Scale(4);
  boxR := TyCheckBoxSlotRect(ARowRect, pad, RtlRowLayout);
  // Checkbox chrome from the 'TyCheckBox' token. Both non-empty states resolve :active, so
  // a grayed box carries the same accent chrome as a checked one and differs by its glyph
  // -- which is how TTyCheckBox itself renders indeterminate.
  if st <> cbUnchecked then states := [tysActive] else states := [tysNormal];
  if not GetItemEnabled(AIndex) then
  begin
    Exclude(states, tysNormal);
    Include(states, tysDisabled);
  end;
  cs := ActiveController.Model.ResolveStyle('TyCheckBox', '', states);
  if tpBackground in cs.Present then
    P.FillBackground(boxR, cs.Background, cs.BorderRadius, (tpBorderColor in cs.Present) and (cs.BorderWidth > 0));
  if (tpBorderColor in cs.Present) and (cs.BorderWidth > 0) then
    P.StrokeBorder(boxR, cs.BorderRadius, cs.BorderWidth, cs.BorderColor);
  // Through TyDrawGlyph so a theme can substitute an icon-font codepoint, exactly as
  // TTyCheckBox does (tyControls.CheckBox.pas:264-266).
  case st of
    cbChecked: TyDrawGlyph(P, ActiveController, boxR, '--glyph-check', tgCheck, cs.TextColor, 2);
    cbGrayed:  TyDrawGlyph(P, ActiveController, boxR, '--glyph-check-indeterminate',
                           tgCheckIndeterminate, cs.TextColor, 2);
  end;
  // What is left is the text's, on the far side of the checkbox from the row's leading edge.
  if RtlRowLayout then
    Result := Rect(ARowRect.Left, ARowRect.Top, boxR.Left - pad, ARowRect.Bottom)
  else
    Result := Rect(boxR.Right + pad, ARowRect.Top, ARowRect.Right, ARowRect.Bottom);
end;

procedure TTyCustomCheckListBox.PaintItemDefault(P: TTyPainter; const ARect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  textR: TRect;
begin
  if GetHeader(AIndex) then
  begin
    { The caption, inset by the header's own padding, leading edge first in either reading
      direction (as an item's is). }
    if RtlRowLayout then
      textR := Rect(ARect.Left + P.Scale(AStyle.Padding.Right), ARect.Top,
        ARect.Right - P.Scale(AStyle.Padding.Left), ARect.Bottom)
    else
      textR := Rect(ARect.Left + P.Scale(AStyle.Padding.Left), ARect.Top,
        ARect.Right - P.Scale(AStyle.Padding.Right), ARect.Bottom);
  end
  { An item's text starts right after the check box's gap (PaintItemChrome left it there) and
    stops at the row's trailing padding. }
  else if RtlRowLayout then
    textR := Rect(ARect.Left + P.Scale(AStyle.Padding.Right), ARect.Top, ARect.Right, ARect.Bottom)
  else
    textR := Rect(ARect.Left, ARect.Top, ARect.Right - P.Scale(AStyle.Padding.Right), ARect.Bottom);
  DrawItemText(P, textR, Items[AIndex], AStyle);
end;

procedure TTyCustomCheckListBox.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var row: Integer;
begin
  // Let the base handle focus + row selection first, THEN toggle if the click landed in the
  // checkbox column (so clicking a checkbox both selects the row and flips its check).
  inherited MouseDown(Button, Shift, X, Y);
  // NOTE: in LCL, MouseDown's Shift set INCLUDES the pressed button (ssLeft), so do NOT
  // gate on `Shift = []` — that is never true during a left click.
  if Button = mbLeft then
  begin
    row := GetIndexAtXY(X, Y);
    // Toggle already refuses a disabled row and a caption; the guard here is only so a click
    // on one cannot be mistaken for a no-op caused by geometry.
    if (row >= 0) and PtInRect(CheckZoneRectOf(row), Point(X, Y))
       and GetItemEnabled(row) and not GetHeader(row) then
    begin
      Toggle(row);
      ClickCheck;
    end;
  end;
end;

procedure TTyCustomCheckListBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_SPACE) and (Shift = []) and (ItemIndex >= 0) then
  begin
    // LCL gates the keyboard toggle on ItemEnabled too (checklst.pas:336). Space is still
    // consumed on a disabled row: the row IS the focused one, so letting the key fall
    // through to the form would fire whatever default button is there.
    if GetItemEnabled(ItemIndex) and not GetHeader(ItemIndex) then
    begin
      Toggle(ItemIndex);
      ClickCheck;
    end;
    Key := 0;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

end.
