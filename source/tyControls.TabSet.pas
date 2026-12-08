unit tyControls.TabSet;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, LCLType, Controls,
  StdCtrls,   // TSelectionChangeEvent -- LCL's list-box event, for the multi-selection (#432)
  tyControls.Types, tyControls.Base, tyControls.TabStrip;
type
  { TTyTabSet — a pure tab strip (no page container) on the SP1 TTyCustomTabStrip
    header engine. Captions live in a TStrings; selection = TabIndex + OnChange. }
  TTyCustomTabSet = class(TTyCustomTabStrip)
  private
    { Backed by a TStringList (for its OnChange), but typed TStrings so the
      published Tabs field-read property matches its declared type. }
    FTabs: TStrings;
    FTabCaps: array of string;   { #173: Tabs as they were, to keep the selection on its tab }
    { #432. The multi-selection: FSel[i] is True for a tab Ctrl+click (or code) added to it,
      kept parallel to Tabs -- it follows its tab through an insert, a delete, a move and a
      drag, as the current tab does. The current tab is in the selection whatever FSel says. }
    FMultiSelect: Boolean;
    FSel: array of Boolean;
    FOnSelectionChange: TSelectionChangeEvent;
    procedure SetTabs(AValue: TStrings);
    procedure TabsListChanged(Sender: TObject);
    procedure SnapTabs;
    procedure SetMultiSelect(AValue: Boolean);
    function  GetSelected(AIndex: Integer): Boolean;
    procedure SetSelected(AIndex: Integer; AValue: Boolean);
    { The selection beside the current tab, as a string to compare: what OnSelectionChange
      reports a change of. }
    function  SelectionKey: string;
    procedure SelectionChanged(const ABefore: string; AUser: Boolean);
    { FSel follows Tabs: by the carry of an edit, a move, a delete. Silent -- the tabs moved,
      not the selection. }
    procedure CarrySel(const ACarry: TTyItemCarry);
    procedure MoveSel(AFrom, ATo: Integer);
    procedure DeleteSel(AIndex: Integer);
  protected
    { #432 }
    function GetTabSelectedAt(AIndex: Integer): Boolean; override;
    procedure TabClicked(AIndex: Integer; AShift: TShiftState; var AHandled: Boolean); override;
    { #114: what AutoSize asks for -- see the body. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    function GetStyleTypeKey: string; override;
    { No pages — see the class comment. Without this the header engine would frame
      the area below the tabs as a page container, i.e. an empty box under the strip
      (visible whenever Height > TabHeight). }
    function HasPageBody: Boolean; override;
    { Designer tab clicks select tabs (see TTyCustomTabStrip.CMDesignHitTest). }
    function DesignTabClicksEnabled: Boolean; override;
    function GetTabCount: Integer; override;
    function GetTabCaption(AIndex: Integer): string; override;
    procedure DoSelectTab(AIndex: Integer); override;
    procedure DoReorderTabs(AFrom, ATo: Integer); override;
    procedure RemoveTabData(AIndex: Integer); override;
    { #431: the new-tab button adds an empty caption at the end; OnInitTab names it. }
    function AddTabData: Integer; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function TabCountForTest: Integer;
    function TabCaptionForTest(AIndex: Integer): string;
    procedure RemoveTabForTest(AIndex: Integer);
    function StyleTypeKeyForTest: string;
  protected
    property Tabs: TStrings read FTabs write SetTabs;
  public
    { Public, although LCL's TCustomTabControl keeps TabIndex protected (comctrls.pp:471):
      TTyCustomTabStrip already has it public, and a redeclaration cannot take back what an
      ancestor shows -- `TTyCustomTabStrip(ATabSet).TabIndex` reaches it either way (plan
      N16), so a protected one here would only mislead. Redeclared for the RTTI default -1
      that TTyTabSet's published TabIndex inherits. }
    property TabIndex: Integer read FTabIndex write SetTabIndex default -1;
    { #430. Raised from the header engine (protected there for TTyRibbon's sake). }
    property TabWordWrap;
    { #431. Raised from the header engine, likewise. }
    property ShowAddTabButton;
    property ShowTabsMenuButton;
    property OnInitTab;
    { #433. On by default here, and only here: a tab set is the strip that goes into a title
      bar (a browser's tab row), and there an empty stretch that neither drags the window nor
      maximizes it on a double click takes the title bar's two gestures away. Off a title bar
      it does nothing, so the default changes nothing anywhere else. See the engine. }
    property BackgroundHitTestTransparent default True;

    { --- Multi-selection (#432) -------------------------------------------------------

      VCL TTabControl's MultiSelect, for a tab set: with it on, Ctrl+click adds a tab to the
      selection (or takes it out again) and leaves the current tab where it is; a plain click
      makes the clicked tab current and the selection that tab alone. The current tab is
      always in the selection. Selected tabs besides the current one are drawn with the
      theme's TyTabSelection laid over them, and an owner-draw handler sees tdsSelected.

        Selected[I]       in the selection. Writing True adds the tab (without MultiSelect:
                          makes it the current tab); False takes it out -- except the
                          current tab, which stays selected.
        SelCount          how many tabs are selected, the current one included.
        ClearSelection    the selection back to the current tab alone.
        SelectAll         every tab (MultiSelect only).
        OnSelectionChange the tabs selected besides the current one changed: AUser True for a
                          click, False for code. A change of the current tab alone is OnChange.
                          LCL's TCustomListBox event, which a ported handler already fits.
      Off by default. Turning it off clears the selection. A page control shows one page, so
      only the tab set has it. }
    procedure ClearSelection;
    procedure SelectAll;
    function SelCount: Integer;
    property Selected[AIndex: Integer]: Boolean read GetSelected write SetSelected;
    property MultiSelect: Boolean read FMultiSelect write SetMultiSelect default False;
    property OnSelectionChange: TSelectionChangeEvent read FOnSelectionChange
      write FOnSelectionChange;
  end;

  { TTyTabSet publishes TTyCustomTabSet's properties; everything lives in TTyCustomTabSet. }
  TTyTabSet = class(TTyCustomTabSet)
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
    property Images;
    property ImagesWidth;
    property OnGetImageIndex;
    property TabHeight;
    property TabsClosable;
    property CloseButton;
    property MiddleClickClose;
    property OnTabClose;
    { Per-tab state -- modified, preview, pinned, hint, ink -- asked of the host tab by tab.
      See TTyTabState in tyControls.TabStrip. }
    property OnGetTabState;
    property OnTabPinClick;
    property OnChange;
    property OnChanging;
    property OnReorder;
    property Align;
    property Anchors;
    property Tabs;
    property TabIndex;
    { Promoted from public on the header engine -- see TTyPageControl.TabPosition for why
      it is published on the concrete strips and not on the shared base. A caption-only
      strip on the left edge is the "sider" shape, which is the main reason to want it. }
    property TabPosition;
    { Promoted for the reason TabPosition is -- see TTyPageControl.MultiLine. A caption-only
      strip is the shape most likely to want folding: it has no page body competing for the
      space, so extra rows cost only the strip's own height. RowCount stays public (read-only,
      so it cannot be published). }
    property MultiLine;
    property RaggedRight;
    { #430: tab widths (views of --tab-width / --tab-min-width / --tab-max-width in
      StyleOverride) and wrapped captions. A tab's own width comes from OnGetTabState. }
    property TabWidth;
    property TabMinWidth;
    property TabMaxWidth;
    property TabWordWrap;
    { #429: owner-drawn tabs. }
    property OnDrawTab;
    property OnDrawTabContent;
    { #431: the new-tab (adds an empty caption; OnInitTab names it) and all-tabs buttons. }
    property ShowAddTabButton;
    property ShowTabsMenuButton;
    property OnInitTab;
    { #432: Ctrl+click selects several tabs. }
    property MultiSelect;
    property OnSelectionChange;
    { #433: in a title bar, the empty part drags the window. }
    property BackgroundHitTestTransparent;
  end;
implementation

constructor TTyCustomTabSet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFitsToStyle := True;   // AutoSize follows the theme (#114)
  BackgroundHitTestTransparent := True;   // #433: see the declaration
  FTabs := TStringList.Create;
  TStringList(FTabs).OnChange := @TabsListChanged;
  Width := 240; Height := 32;
end;

procedure TTyCustomTabSet.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, h: Integer;
begin
  { The bar's own height from the theme, or more when the font needs it; the width stays the
    form's. }
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := PartStyle('TyTab', '', [tysNormal]);
  { #173: a side band asks for its width -- the widest tab -- and leaves the height to the form;
    folded rows ask for all of them. AutoSize sized every band as one row across the top. }
  if BandIsVertical then
  begin
    PreferredWidth := BandThicknessPx;
    PreferredHeight := 0;
    Exit;
  end;
  PreferredWidth := 0;
  PreferredHeight := MulDiv(TabHeight, ppi, 96);
  h := TyFieldPreferredHeight(S, ResolveFontSize(S), ppi);
  if h > PreferredHeight then PreferredHeight := h;
  { Folded rows, and captions wrapped onto several lines (#430), make the band thicker than one
    row: AutoSize asks for all of it. }
  if (HeaderMultiLine or TabWordWrap) and (BandThicknessPx > PreferredHeight) then
    PreferredHeight := BandThicknessPx;
end;

destructor TTyCustomTabSet.Destroy;
begin
  FTabs.Free;
  inherited Destroy;
end;

function TTyCustomTabSet.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyTabControl': 'TyTabControl' names no control at all, and a caption-only strip is not a page container.
    Added to 'TyTabControl's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyTabSet';
end;

function TTyCustomTabSet.HasPageBody: Boolean;
begin
  Result := False;
end;

function TTyCustomTabSet.DesignTabClicksEnabled: Boolean;
begin
  Result := True;
end;

function TTyCustomTabSet.GetTabCount: Integer;
begin
  Result := FTabs.Count;
end;

function TTyCustomTabSet.GetTabCaption(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FTabs.Count) then Result := FTabs[AIndex] else Result := '';
end;

procedure TTyCustomTabSet.DoSelectTab(AIndex: Integer);
begin
  Invalidate;
end;

procedure TTyCustomTabSet.DoReorderTabs(AFrom, ATo: Integer);
begin
  { #173: the selection follows its tab, as TTyPageControl's follows its page -- pinned to the
    position, a drag past the selected tab selected another one with no OnChange. }
  if (AFrom >= 0) and (AFrom < FTabs.Count) and (ATo >= 0) and (ATo < FTabs.Count) then
  begin
    TStringList(FTabs).OnChange := nil;
    FTabs.Move(AFrom, ATo);
    TStringList(FTabs).OnChange := @TabsListChanged;
    SnapTabs;
    MoveSel(AFrom, ATo);   { #432: a selected tab stays selected where it went }
    if FTabIndex = AFrom then
      FTabIndex := ATo
    else if (AFrom < FTabIndex) and (FTabIndex <= ATo) then
      Dec(FTabIndex)
    else if (ATo <= FTabIndex) and (FTabIndex < AFrom) then
      Inc(FTabIndex);
    TabsChanged;
  end;
end;

procedure TTyCustomTabSet.RemoveTabData(AIndex: Integer);
var want: Integer;
begin
  // Base DoCloseClick delegates ALL reconciliation here (mirror TTyPageControl.UnregisterPage).
  // FOnChange is PRIVATE on the base — route the selection change through SetTabIndex.
  if (AIndex < 0) or (AIndex >= FTabs.Count) then Exit;
  want := FTabIndex;
  if AIndex < FTabIndex then Dec(want);
  TStringList(FTabs).OnChange := nil;
  FTabs.Delete(AIndex);
  TStringList(FTabs).OnChange := @TabsListChanged;
  SnapTabs;
  DeleteSel(AIndex);   { #432: the closed tab leaves the selection with it }
  if FTabs.Count = 0 then want := -1
  else if want > FTabs.Count - 1 then want := FTabs.Count - 1;
  if want <> FTabIndex then
    SetTabIndex(want)
  else
  begin
    TabsChanged;
    { #173: the selected tab closed (not the last): the index is the same, the tab is another --
      a change of the selection, and told. }
    if AIndex = FTabIndex then
    begin
      DoSelectTab(FTabIndex);
      NotifyTabChange;
    end;
  end;
  { A vetoing OnChanging handler makes SetTabIndex return without updating
    FTabIndex; the tab data is already gone, so clamp to keep the invariant.
    (When FTabs.Count = 0 this yields -1, which is correct.) }
  if FTabIndex > FTabs.Count - 1 then
    FTabIndex := FTabs.Count - 1;
end;

function TTyCustomTabSet.AddTabData: Integer;
begin
  Result := FTabs.Add('');
end;

{ --- Multi-selection (#432) ----------------------------------------------------------- }

procedure TTyCustomTabSet.CarrySel(const ACarry: TTyItemCarry);
var
  old: array of Boolean;
  i: Integer;
begin
  old := Copy(FSel, 0, Length(FSel));
  SetLength(FSel, FTabs.Count);
  for i := 0 to High(FSel) do
    FSel[i] := (i <= High(ACarry)) and (ACarry[i] >= 0) and (ACarry[i] <= High(old))
      and old[ACarry[i]];
end;

procedure TTyCustomTabSet.MoveSel(AFrom, ATo: Integer);
var
  b: Boolean;
  i: Integer;
begin
  if Length(FSel) <> FTabs.Count then SetLength(FSel, FTabs.Count);
  if (AFrom < 0) or (AFrom > High(FSel)) or (ATo < 0) or (ATo > High(FSel)) then Exit;
  b := FSel[AFrom];
  if AFrom < ATo then
    for i := AFrom to ATo - 1 do FSel[i] := FSel[i + 1]
  else
    for i := AFrom downto ATo + 1 do FSel[i] := FSel[i - 1];
  FSel[ATo] := b;
end;

procedure TTyCustomTabSet.DeleteSel(AIndex: Integer);
var
  i: Integer;
begin
  if (AIndex >= 0) and (AIndex <= High(FSel)) then
  begin
    for i := AIndex to High(FSel) - 1 do FSel[i] := FSel[i + 1];
    SetLength(FSel, Length(FSel) - 1);
  end;
  if Length(FSel) <> FTabs.Count then SetLength(FSel, FTabs.Count);
end;

function TTyCustomTabSet.SelectionKey: string;
var
  i: Integer;
begin
  SetLength(Result, Length(FSel));
  for i := 0 to High(FSel) do
    if FMultiSelect and FSel[i] and (i <> FTabIndex) then
      Result[i + 1] := '1'
    else
      Result[i + 1] := '0';
end;

procedure TTyCustomTabSet.SelectionChanged(const ABefore: string; AUser: Boolean);
begin
  if SelectionKey = ABefore then Exit;
  Invalidate;
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self, AUser);
end;

function TTyCustomTabSet.GetTabSelectedAt(AIndex: Integer): Boolean;
begin
  Result := FMultiSelect and (AIndex >= 0) and (AIndex <= High(FSel)) and FSel[AIndex];
end;

function TTyCustomTabSet.GetSelected(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then Exit(False);
  Result := (AIndex = FTabIndex) or GetTabSelectedAt(AIndex);
end;

procedure TTyCustomTabSet.SetSelected(AIndex: Integer; AValue: Boolean);
var
  before: string;
begin
  if (AIndex < 0) or (AIndex >= FTabs.Count) then Exit;
  if not FMultiSelect then
  begin
    { one tab selected at a time: selecting one is making it current }
    if AValue then SetTabIndex(AIndex);
    Exit;
  end;
  if AIndex = FTabIndex then Exit;   // the current tab is selected, whatever is asked
  if Length(FSel) <> FTabs.Count then SetLength(FSel, FTabs.Count);
  before := SelectionKey;
  FSel[AIndex] := AValue;
  SelectionChanged(before, False);
end;

procedure TTyCustomTabSet.ClearSelection;
var
  before: string;
  i: Integer;
begin
  before := SelectionKey;
  for i := 0 to High(FSel) do FSel[i] := False;
  SelectionChanged(before, False);
end;

procedure TTyCustomTabSet.SelectAll;
var
  before: string;
  i: Integer;
begin
  if not FMultiSelect then Exit;
  if Length(FSel) <> FTabs.Count then SetLength(FSel, FTabs.Count);
  before := SelectionKey;
  for i := 0 to High(FSel) do FSel[i] := True;
  SelectionChanged(before, False);
end;

function TTyCustomTabSet.SelCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to FTabs.Count - 1 do
    if GetSelected(i) then Inc(Result);
end;

procedure TTyCustomTabSet.SetMultiSelect(AValue: Boolean);
var
  before: string;
  i: Integer;
begin
  if FMultiSelect = AValue then Exit;
  before := SelectionKey;
  FMultiSelect := AValue;
  { off: the selection is the current tab alone again, and stays so when it comes back on }
  if not AValue then
    for i := 0 to High(FSel) do FSel[i] := False;
  SelectionChanged(before, False);
end;

{ Ctrl+click: in or out of the selection, the current tab where it was. A plain click: the
  clicked tab current and the selection that tab alone -- then the strip goes on as for any
  click (the SetTabIndex it does is a no-op now) and arms a drag. Not at design time, where a
  click picks the tab the designer shows. }
procedure TTyCustomTabSet.TabClicked(AIndex: Integer; AShift: TShiftState;
  var AHandled: Boolean);
var
  before: string;
  i: Integer;
begin
  if not FMultiSelect or (csDesigning in ComponentState) then Exit;
  if (AIndex < 0) or (AIndex >= FTabs.Count) then Exit;
  if Length(FSel) <> FTabs.Count then SetLength(FSel, FTabs.Count);
  before := SelectionKey;
  if ssCtrl in AShift then
  begin
    AHandled := True;
    if AIndex <> FTabIndex then FSel[AIndex] := not FSel[AIndex];
    SelectionChanged(before, True);
    Exit;
  end;
  SetTabIndex(AIndex);
  if FTabIndex = AIndex then   { not refused by OnChanging }
    for i := 0 to High(FSel) do FSel[i] := False;
  SelectionChanged(before, True);
end;

procedure TTyCustomTabSet.SetTabs(AValue: TStrings);
begin
  FTabs.Assign(AValue);
end;

procedure TTyCustomTabSet.SnapTabs;
var
  i: Integer;
begin
  SetLength(FTabCaps, FTabs.Count);
  for i := 0 to FTabs.Count - 1 do FTabCaps[i] := FTabs[i];
end;

procedure TTyCustomTabSet.TabsListChanged(Sender: TObject);
var
  carry: TTyItemCarry;
  i, want: Integer;
  gone: Boolean;
begin
  { #173: the selection stays on its tab across a Tabs edit -- found by its caption, a renamed one
    by its place (TyCarryItems), so a Delete or an Insert before it no longer moves the highlight
    onto another tab. The selected tab gone, the one now at its place (or the last) is selected.
    Either way the selection changed, and OnChange says so: it was clamped, or left on another
    tab, without a word. }
  carry := TyCarryItems(FTabCaps, FTabs);
  SnapTabs;
  CarrySel(carry);   { #432: the multi-selection stays on its tabs too }
  if csLoading in ComponentState then
  begin
    TabsChanged;
    Exit;
  end;
  want := FTabIndex;
  gone := False;
  if FTabIndex >= 0 then
  begin
    want := -1;
    for i := 0 to High(carry) do
      if carry[i] = FTabIndex then want := i;
    if want < 0 then
    begin
      gone := True;
      want := FTabIndex;
      if want > FTabs.Count - 1 then want := FTabs.Count - 1;
    end;
  end;
  if (want = FTabIndex) and not gone then
  begin
    TabsChanged;
    Exit;
  end;
  FTabIndex := want;   { no OnChanging: a tab that is gone cannot be kept }
  DoSelectTab(FTabIndex);
  TabsChanged;
  NotifyTabChange;
end;

function TTyCustomTabSet.TabCountForTest: Integer; begin Result := GetTabCount; end;
function TTyCustomTabSet.TabCaptionForTest(AIndex: Integer): string; begin Result := GetTabCaption(AIndex); end;
procedure TTyCustomTabSet.RemoveTabForTest(AIndex: Integer); begin RemoveTabData(AIndex); end;
function TTyCustomTabSet.StyleTypeKeyForTest: string; begin Result := GetStyleTypeKey; end;

initialization
  RegisterClass(TTyTabSet);
end.
