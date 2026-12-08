unit tyControls.TabSet;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, LCLType, Controls, ImgList,
  StdCtrls,   // TSelectionChangeEvent -- LCL's list-box event, for the multi-selection (#432)
  tyControls.Types, tyControls.Base, tyControls.TabStrip;
type
  TTyCustomTabSet = class;

  { One tab of a TTyTabSet: what the strip shows of it and the application's own data on it.
    A design-time collection item (TabItems), so a tab's icon, hint, width and the rest are
    set in the Object Inspector and stream with the form -- before this a tab was a caption
    in a TStrings and everything else had to come from OnGetTabState, which still has the
    last word over what an item says. TTabView's TTabViewTab, plus the per-tab states the
    strip already draws. }
  TTyTabItem = class(TCollectionItem)
  private
    FCaption: string;
    FImageIndex: Integer;          // last written BY index; a fallback view (see ImageIndex)
    FImageName: string;            // the durable icon key, resolved against the set's Images
    FImageIndexPending: Boolean;   // an ImageIndex write not yet turned into a name
    FHint: string;
    FWidth: Integer;
    FVisible: Boolean;
    FClosable: Boolean;
    FModified: Boolean;
    FPreview: Boolean;
    FPinned: Boolean;
    FTag: Integer;
    FData: Pointer;
    FControl: TControl;
    FSelected: Boolean;            // #432: in the multi-selection besides the current tab
    procedure SetCaption(const AValue: string);
    function  GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    function  ImageIndexIsStored: Boolean;
    procedure SetHint(const AValue: string);
    procedure SetWidth(AValue: Integer);
    procedure SetVisible(AValue: Boolean);
    procedure SetClosable(AValue: Boolean);
    procedure SetModified(AValue: Boolean);
    procedure SetPreview(AValue: Boolean);
    procedure SetPinned(AValue: Boolean);
    procedure SetControl(AValue: TControl);
    function  GetSelected: Boolean;
    procedure SetSelected(AValue: Boolean);
    function  OwnerImages: TCustomImageList;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    { Frees Data when the set's Tabs owns its objects (TStringList(Tabs).OwnsObjects). }
    destructor Destroy; override;
    procedure Assign(Source: TPersistent); override;
    { The tab set this item is a tab of, or nil off one. }
    function TabSet: TTyCustomTabSet;
    { Re-resolve a pending ImageIndex into a name against the set's Images (the set calls it
      when its list changes). Idempotent. }
    procedure ResolveImageIndex;
    { The application's own pointer, kept with the tab wherever it moves. Tabs.Objects[I] is
      this same field. Not streamed. }
    property Data: Pointer read FData write FData;
    { In the tab set's selection -- TTyCustomTabSet.Selected[Index]. }
    property Selected: Boolean read GetSelected write SetSelected;
  published
    property Caption: string read FCaption write SetCaption;
    { The tab's icon BY NAME, resolved against the set's Images -- the durable key (the
      library's image rule: Images + ImageIndex + ImageName). '' = none. }
    property ImageName: string read FImageName write SetImageName;
    { Index into the set's Images -- a view of ImageName, streamed only when a name cannot
      hold the choice (a foreign list without names). -1 = no icon. OnGetImageIndex still has
      the last word. }
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    { The strip's hint while the pointer is over this tab ('' = the strip's own). }
    property Hint: string read FHint write SetHint;
    { This tab's width in logical px, slot and icon included; 0 = the strip's rule. }
    property Width: Integer read FWidth write SetWidth default 0;
    { Whether the tab shows on the strip; the item and its data stay. Hiding the current tab
      moves the selection to the nearest visible one. At design time every tab shows. }
    property Visible: Boolean read FVisible write SetVisible default True;
    { With TabsClosable on, whether this tab has its close button. }
    property Closable: Boolean read FClosable write SetClosable default True;
    { The editor-tab states (see TTyTabState): a dot in the slot, the preview look, a pin. }
    property Modified: Boolean read FModified write SetModified default False;
    property Preview: Boolean read FPreview write SetPreview default False;
    property Pinned: Boolean read FPinned write SetPinned default False;
    property Tag: Integer read FTag write FTag default 0;
    { A control the application links with this tab -- TTabView's Control. A reference
      only: which control shows when the tab changes is the application's to decide. Cleared
      when the control is freed. }
    property Control: TControl read FControl write SetControl;
  end;

  { The tab set's TabItems. }
  TTyTabItems = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): TTyTabItem;
    procedure SetItem(AIndex: Integer; AValue: TTyTabItem);
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AOwner: TTyCustomTabSet);
    function Add: TTyTabItem;
    function Insert(AIndex: Integer): TTyTabItem;
    property Items[AIndex: Integer]: TTyTabItem read GetItem write SetItem; default;
  end;

  { TTyTabSet — a pure tab strip (no page container) on the SP1 TTyCustomTabStrip
    header engine. Its tabs are a collection (TabItems); Tabs is the TStrings view of their
    captions that LCL's TTabControl and VCL's TTabSet have. Selection = TabIndex + OnChange. }
  TTyCustomTabSet = class(TTyCustomTabStrip)
  private
    FItems: TTyTabItems;
    { The TStrings view of FItems -- see TTyTabSetStrings in the implementation. Typed
      TStrings so the published Tabs field-read property matches its declared type. }
    FTabs: TStrings;
    { The items as the last sync saw them, by ID (never reused, unlike a pointer): what lets
      the selection stay on its tab across an edit, a move or a delete. }
    FSnapIDs: array of Integer;
    FSyncMuted: Integer;
    { #432. The multi-selection lives on the items (TTyTabItem.FSelected), so it follows its
      tab through an insert, a delete, a move and a drag, as the current tab does. }
    FMultiSelect: Boolean;
    FOnSelectionChange: TSelectionChangeEvent;
    procedure SetTabs(AValue: TStrings);
    procedure SetTabItems(AValue: TTyTabItems);
    function  TabItemsStored: Boolean;
    procedure SnapTabs;
    procedure SetMultiSelect(AValue: Boolean);
    function  GetSelected(AIndex: Integer): Boolean;
    procedure SetSelected(AIndex: Integer; AValue: Boolean);
    { The selection beside the current tab, as a string to compare: what OnSelectionChange
      reports a change of. }
    function  SelectionKey: string;
    procedure SelectionChanged(const ABefore: string; AUser: Boolean);
    function  ItemAt(AIndex: Integer): TTyTabItem;
  protected
    { The collection tells: AItem = nil, the list itself changed (added, deleted, moved,
      cleared) and the selection is carried to its tab; else one tab's look changed. }
    procedure ItemsChanged(AItem: TTyTabItem);
    procedure ItemVisibilityChanged(AItem: TTyTabItem);
    { #432 }
    function GetTabSelectedAt(AIndex: Integer): Boolean; override;
    procedure TabClicked(AIndex: Integer; AShift: TShiftState; var AHandled: Boolean); override;
    { The items' per-tab data, for the header engine. OnGetTabState / OnGetImageIndex still
      have the last word. }
    function GetTabImageIndex(AIndex: Integer): Integer; override;
    function GetTabVisibleAt(AIndex: Integer): Boolean; override;
    function GetTabClosableAt(AIndex: Integer): Boolean; override;
    procedure GetTabStateAt(AIndex: Integer; var AState: TTyTabState); override;
    procedure DoImagesChanged; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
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
    { #431: the new-tab button adds an empty item at the end; OnInitTab names it. }
    function AddTabData: Integer; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Hiding the CURRENT tab (TTyTabItem.Visible) moves the selection to the nearest visible
      one, next first -- the rule TTyPageControl's pages follow. }
    procedure TabVisibilityChanged(AIndex: Integer); override;
    function TabCountForTest: Integer;
    function TabCaptionForTest(AIndex: Integer): string;
    procedure RemoveTabForTest(AIndex: Integer);
    function StyleTypeKeyForTest: string;
  protected
    { The captions, as a TStrings: LCL's TTabControl.Tabs and VCL's TTabSet.Tabs. A VIEW of
      TabItems -- adding, inserting, deleting or moving a string adds, inserts, deletes or
      moves an item, and Objects[I] is TabItems[I].Data. An edit in a BeginUpdate/EndUpdate
      bracket (Assign, Text, the Object Inspector's string editor) keeps the items whose
      captions are still there, with everything set on them, and the selection on its tab.

      STREAMING. `stored False`: a form stores TabItems, not both. A form written before
      TabItems existed carries `Tabs.Strings`, which still reads -- into items. }
    property Tabs: TStrings read FTabs write SetTabs stored False;
    { The tabs, as a design-time collection -- see TTyTabItem. Stored when there are any. }
    property TabItems: TTyTabItems read FItems write SetTabItems stored TabItemsStored;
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
                          current tab, which stays selected. TTyTabItem.Selected is the same.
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
    { The tabs: the collection, and the TStrings view of their captions (not streamed). The
      collection comes first, so the Object Inspector lists what is stored first. }
    property TabItems;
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
      StyleOverride) and wrapped captions. A tab's own width is TTyTabItem.Width. }
    property TabWidth;
    property TabMinWidth;
    property TabMaxWidth;
    property TabWordWrap;
    { #429: owner-drawn tabs. }
    property OnDrawTab;
    property OnDrawTabContent;
    { #431: the new-tab (adds an empty item; OnInitTab names it) and all-tabs buttons. }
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

uses
  tyControls.ImageDraw;   // TyImageIndexOfName / TyImageNameOfIndex -- the items' icons

type
  { The Tabs view: a TStrings over the items' captions. Outside a BeginUpdate/EndUpdate
    bracket each call acts on the items at once. Inside one it works on a staged copy of the
    captions (and Objects), and EndUpdate reconciles the items with it: an item whose caption
    the edit kept -- found as TyCarryItems finds it, by caption, a renamed one by its place --
    stays, with everything set on it; the rest are added or freed. That is what keeps a tab's
    width, icon or hint through an Assign or the Object Inspector's string editor, which
    clear the list and add it again.

    A TStringList, though it keeps no strings of its own: code written for the old Tabs casts
    it to one -- `TStringList(Bar.Tabs).OwnsObjects := True` is the documented way to have a
    tab set own the objects it carries -- and that cast has to stay sound. OwnsObjects is
    honoured: an item frees its Data when it goes (TTyTabItem.Destroy). Sort and CustomSort
    reorder the items. Sorted is not supported: TStringList keeps a sorted list in a field of
    its own that this view does not use. }
  TTyTabSetStrings = class(TStringList)
  private
    FSet: TTyCustomTabSet;
    FStage: TStringList;
    procedure Reconcile;
    { Puts the items in the order of AIdx -- the indexes a sort produced, read off the list
      before anything moved. }
    procedure ApplyOrder(const AIdx: array of Integer);
  protected
    function Get(Index: Integer): string; override;
    function GetCount: Integer; override;
    function GetObject(Index: Integer): TObject; override;
    procedure Put(Index: Integer; const S: string); override;
    procedure PutObject(Index: Integer; AObject: TObject); override;
    procedure SetUpdateState(Updating: Boolean); override;
  public
    constructor Create(ASet: TTyCustomTabSet);
    destructor Destroy; override;
    function Add(const S: string): Integer; override;
    procedure Clear; override;
    procedure Delete(Index: Integer); override;
    procedure Insert(Index: Integer; const S: string); override;
    procedure Move(CurIndex, NewIndex: Integer); override;
    procedure Exchange(Index1, Index2: Integer); override;
    procedure CustomSort(CompareFn: TStringListSortCompare); override;
    { TStringList's own Sort compares through its private list, which this view does not
      fill: by the captions instead, as the list's own comparison (case, locale) would. }
    procedure Sort; override;
  end;

{ TTyTabSetStrings }

constructor TTyTabSetStrings.Create(ASet: TTyCustomTabSet);
begin
  inherited Create;
  FSet := ASet;
end;

destructor TTyTabSetStrings.Destroy;
begin
  FreeAndNil(FStage);
  inherited Destroy;
end;

function TTyTabSetStrings.Get(Index: Integer): string;
begin
  if FStage <> nil then Exit(FStage[Index]);
  Result := FSet.FItems[Index].Caption;
end;

function TTyTabSetStrings.GetCount: Integer;
begin
  if FStage <> nil then Exit(FStage.Count);
  Result := FSet.FItems.Count;
end;

function TTyTabSetStrings.GetObject(Index: Integer): TObject;
begin
  if FStage <> nil then Exit(FStage.Objects[Index]);
  Result := TObject(FSet.FItems[Index].Data);
end;

procedure TTyTabSetStrings.Put(Index: Integer; const S: string);
begin
  if FStage <> nil then
    FStage[Index] := S
  else
    FSet.FItems[Index].Caption := S;
end;

procedure TTyTabSetStrings.PutObject(Index: Integer; AObject: TObject);
begin
  if FStage <> nil then
    FStage.Objects[Index] := AObject
  else
    FSet.FItems[Index].Data := Pointer(AObject);
end;

function TTyTabSetStrings.Add(const S: string): Integer;
begin
  Result := GetCount;
  Insert(Result, S);
end;

procedure TTyTabSetStrings.ApplyOrder(const AIdx: array of Integer);
var
  items: array of TTyTabItem;
  i: Integer;
begin
  SetLength(items, Length(AIdx));
  for i := 0 to High(AIdx) do items[i] := FSet.FItems[AIdx[i]];
  FSet.FItems.BeginUpdate;
  try
    for i := 0 to High(items) do items[i].Index := i;
  finally
    FSet.FItems.EndUpdate;   // one change: the selection follows its tab
  end;
end;

procedure TTyTabSetStrings.CustomSort(CompareFn: TStringListSortCompare);
var
  idx: array of Integer;
  i, j, k, n: Integer;
begin
  if FStage <> nil then
  begin
    FStage.CustomSort(CompareFn);
    Exit;
  end;
  n := FSet.FItems.Count;
  if n < 2 then Exit;
  { order the indexes first -- the comparison reads the list, which must not move under it --
    then move the items into that order: a stable insertion sort }
  SetLength(idx, n);
  for i := 0 to n - 1 do idx[i] := i;
  for i := 1 to n - 1 do
  begin
    k := idx[i];
    j := i - 1;
    while (j >= 0) and (CompareFn(Self, idx[j], k) > 0) do
    begin
      idx[j + 1] := idx[j];
      Dec(j);
    end;
    idx[j + 1] := k;
  end;
  ApplyOrder(idx);
end;

procedure TTyTabSetStrings.Sort;
var
  idx: array of Integer;
  i, j, k, n: Integer;
begin
  if FStage <> nil then
  begin
    FStage.Sort;
    Exit;
  end;
  n := FSet.FItems.Count;
  if n < 2 then Exit;
  SetLength(idx, n);
  for i := 0 to n - 1 do idx[i] := i;
  for i := 1 to n - 1 do
  begin
    k := idx[i];
    j := i - 1;
    while (j >= 0) and (DoCompareText(Get(idx[j]), Get(k)) > 0) do
    begin
      idx[j + 1] := idx[j];
      Dec(j);
    end;
    idx[j + 1] := k;
  end;
  ApplyOrder(idx);
end;

procedure TTyTabSetStrings.Clear;
begin
  if FStage <> nil then
    FStage.Clear
  else
    FSet.FItems.Clear;
end;

procedure TTyTabSetStrings.Delete(Index: Integer);
begin
  if FStage <> nil then
    FStage.Delete(Index)
  else
    FSet.FItems.Delete(Index);
end;

procedure TTyTabSetStrings.Insert(Index: Integer; const S: string);
var
  it: TTyTabItem;
begin
  if FStage <> nil then
  begin
    FStage.Insert(Index, S);
    Exit;
  end;
  if (Index < 0) or (Index > FSet.FItems.Count) then
    Error('List index (%d) out of bounds', Index);
  { One change for the list: the item arrives with its caption, at its place. }
  FSet.FItems.BeginUpdate;
  try
    it := FSet.FItems.Insert(Index);
    it.Caption := S;
  finally
    FSet.FItems.EndUpdate;
  end;
end;

procedure TTyTabSetStrings.Move(CurIndex, NewIndex: Integer);
begin
  if FStage <> nil then
  begin
    FStage.Move(CurIndex, NewIndex);
    Exit;
  end;
  { The item moves -- TStrings.Move would delete one and insert another. }
  if CurIndex <> NewIndex then
    FSet.FItems[CurIndex].Index := NewIndex;
end;

procedure TTyTabSetStrings.Exchange(Index1, Index2: Integer);
var
  a, b: TTyTabItem;
begin
  if FStage <> nil then
  begin
    FStage.Exchange(Index1, Index2);
    Exit;
  end;
  if Index1 = Index2 then Exit;
  a := FSet.FItems[Index1];
  b := FSet.FItems[Index2];
  FSet.FItems.BeginUpdate;
  try
    a.Index := Index2;
    b.Index := Index1;
  finally
    FSet.FItems.EndUpdate;
  end;
end;

procedure TTyTabSetStrings.SetUpdateState(Updating: Boolean);
var
  i: Integer;
begin
  if Updating then
  begin
    FreeAndNil(FStage);
    FStage := TStringList.Create;
    for i := 0 to FSet.FItems.Count - 1 do
      FStage.AddObject(FSet.FItems[i].Caption, TObject(FSet.FItems[i].Data));
  end
  else if FStage <> nil then
  begin
    try
      Reconcile;
    finally
      FreeAndNil(FStage);
    end;
  end;
end;

procedure TTyTabSetStrings.Reconcile;
var
  old: array of string;
  olds: array of TTyTabItem;
  carry: TTyItemCarry;
  used: array of Boolean;
  order: array of TTyTabItem;
  i, k: Integer;
  it: TTyTabItem;
begin
  SetLength(old, FSet.FItems.Count);
  SetLength(olds, FSet.FItems.Count);
  SetLength(used, FSet.FItems.Count);
  for i := 0 to FSet.FItems.Count - 1 do
  begin
    olds[i] := FSet.FItems[i];
    old[i] := olds[i].Caption;
    used[i] := False;
  end;
  carry := TyCarryItems(old, FStage);
  SetLength(order, FStage.Count);
  FSet.FItems.BeginUpdate;
  try
    for i := 0 to FStage.Count - 1 do
    begin
      if (i <= High(carry)) and (carry[i] >= 0) and (carry[i] <= High(olds))
         and not used[carry[i]] then
      begin
        it := olds[carry[i]];
        used[carry[i]] := True;
      end
      else
        it := FSet.FItems.Add;
      it.Caption := FStage[i];
      it.Data := Pointer(FStage.Objects[i]);
      order[i] := it;
    end;
    for i := 0 to High(olds) do
      if not used[i] then
      begin
        { an object the edit handed to another tab is that tab's now, not this one's to free }
        for k := 0 to High(order) do
          if order[k].Data = olds[i].Data then olds[i].Data := nil;
        olds[i].Free;
      end;
    for i := 0 to High(order) do
      order[i].Index := i;
  finally
    FSet.FItems.EndUpdate;   // the one change the whole edit is
  end;
end;

{ TTyTabItem }

constructor TTyTabItem.Create(ACollection: TCollection);
begin
  FImageIndex := -1;
  FVisible := True;
  FClosable := True;
  inherited Create(ACollection);
end;

destructor TTyTabItem.Destroy;
var
  ts: TTyCustomTabSet;
begin
  ts := TabSet;
  if (FData <> nil) and (ts <> nil) and (ts.FTabs is TStringList)
     and TStringList(ts.FTabs).OwnsObjects then
    TObject(FData).Free;
  FData := nil;
  inherited Destroy;
end;

function TTyTabItem.TabSet: TTyCustomTabSet;
begin
  if (Collection is TTyTabItems) and (TTyTabItems(Collection).Owner is TTyCustomTabSet) then
    Result := TTyCustomTabSet(TTyTabItems(Collection).Owner)
  else
    Result := nil;
end;

procedure TTyTabItem.Assign(Source: TPersistent);
var
  s: TTyTabItem;
begin
  if not (Source is TTyTabItem) then
  begin
    inherited Assign(Source);
    Exit;
  end;
  s := TTyTabItem(Source);
  FCaption := s.FCaption;
  FImageIndex := s.FImageIndex;
  FImageName := s.FImageName;
  FImageIndexPending := s.FImageIndexPending;
  FHint := s.FHint;
  FWidth := s.FWidth;
  FVisible := s.FVisible;
  FClosable := s.FClosable;
  FModified := s.FModified;
  FPreview := s.FPreview;
  FPinned := s.FPinned;
  FTag := s.FTag;
  FData := s.FData;
  SetControl(s.FControl);
  Changed(False);
end;

function TTyTabItem.GetDisplayName: string;
begin
  Result := FCaption;
  if Result = '' then Result := inherited GetDisplayName;
end;

procedure TTyTabItem.SetCaption(const AValue: string);
begin
  if FCaption = AValue then Exit;
  FCaption := AValue;
  Changed(False);
end;

function TTyTabItem.OwnerImages: TCustomImageList;
begin
  if TabSet <> nil then Result := TabSet.Images else Result := nil;
end;

function TTyTabItem.GetImageIndex: Integer;
var
  n: Integer;
begin
  { DERIVED from the name whenever it resolves; otherwise the last index written --
    TTyTabSheet's rule. }
  if FImageName <> '' then
  begin
    n := TyImageIndexOfName(OwnerImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyTabItem.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  FImageIndex := AValue;
  FImageIndexPending := True;   // stands until a list can turn it into a name
  ResolveImageIndex;
  Changed(False);
end;

procedure TTyTabItem.SetImageName(const AValue: string);
begin
  if FImageName = AValue then Exit;
  FImageName := AValue;
  Changed(False);
end;

procedure TTyTabItem.ResolveImageIndex;
begin
  if not FImageIndexPending then Exit;
  if OwnerImages = nil then Exit;
  FImageIndexPending := False;
  if FImageIndex < 0 then
    FImageName := ''
  else
    FImageName := TyImageNameOfIndex(OwnerImages, FImageIndex);   // '' for a foreign list
end;

function TTyTabItem.ImageIndexIsStored: Boolean;
begin
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

procedure TTyTabItem.SetHint(const AValue: string);
begin
  if FHint = AValue then Exit;
  FHint := AValue;
  Changed(False);
end;

procedure TTyTabItem.SetWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FWidth = AValue then Exit;
  FWidth := AValue;
  Changed(False);
end;

procedure TTyTabItem.SetVisible(AValue: Boolean);
begin
  if FVisible = AValue then Exit;
  FVisible := AValue;
  if TabSet <> nil then
    TabSet.ItemVisibilityChanged(Self)
  else
    Changed(False);
end;

procedure TTyTabItem.SetClosable(AValue: Boolean);
begin
  if FClosable = AValue then Exit;
  FClosable := AValue;
  Changed(False);
end;

procedure TTyTabItem.SetModified(AValue: Boolean);
begin
  if FModified = AValue then Exit;
  FModified := AValue;
  Changed(False);
end;

procedure TTyTabItem.SetPreview(AValue: Boolean);
begin
  if FPreview = AValue then Exit;
  FPreview := AValue;
  Changed(False);
end;

procedure TTyTabItem.SetPinned(AValue: Boolean);
begin
  if FPinned = AValue then Exit;
  FPinned := AValue;
  Changed(False);
end;

procedure TTyTabItem.SetControl(AValue: TControl);
begin
  if FControl = AValue then Exit;
  FControl := AValue;
  { The set hears of the control's end and clears the reference. It is not taken back when
    another control is linked: another item may still name the old one. }
  if (FControl <> nil) and (TabSet <> nil) then
    FControl.FreeNotification(TabSet);
end;

function TTyTabItem.GetSelected: Boolean;
begin
  if TabSet <> nil then
    Result := TabSet.Selected[Index]
  else
    Result := FSelected;
end;

procedure TTyTabItem.SetSelected(AValue: Boolean);
begin
  if TabSet <> nil then
    TabSet.Selected[Index] := AValue
  else
    FSelected := AValue;
end;

{ TTyTabItems }

constructor TTyTabItems.Create(AOwner: TTyCustomTabSet);
begin
  inherited Create(AOwner, TTyTabItem);
end;

function TTyTabItems.GetItem(AIndex: Integer): TTyTabItem;
begin
  Result := TTyTabItem(inherited Items[AIndex]);
end;

procedure TTyTabItems.SetItem(AIndex: Integer; AValue: TTyTabItem);
begin
  inherited Items[AIndex] := AValue;
end;

function TTyTabItems.Add: TTyTabItem;
begin
  Result := TTyTabItem(inherited Add);
end;

function TTyTabItems.Insert(AIndex: Integer): TTyTabItem;
begin
  Result := TTyTabItem(inherited Insert(AIndex));
end;

procedure TTyTabItems.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TTyCustomTabSet then
    TTyCustomTabSet(Owner).ItemsChanged(TTyTabItem(Item));
end;

{ TTyCustomTabSet }

constructor TTyCustomTabSet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFitsToStyle := True;   // AutoSize follows the theme (#114)
  BackgroundHitTestTransparent := True;   // #433: see the declaration
  FItems := TTyTabItems.Create(Self);
  FTabs := TTyTabSetStrings.Create(Self);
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
  FreeAndNil(FItems);   // csDestroying: the items going tell nobody; owned objects go with them
  FreeAndNil(FTabs);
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

function TTyCustomTabSet.ItemAt(AIndex: Integer): TTyTabItem;
begin
  if (FItems <> nil) and (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex]
  else
    Result := nil;
end;

function TTyCustomTabSet.GetTabCount: Integer;
begin
  if FItems = nil then Exit(0);
  Result := FItems.Count;
end;

function TTyCustomTabSet.GetTabCaption(AIndex: Integer): string;
var
  it: TTyTabItem;
begin
  it := ItemAt(AIndex);
  if it <> nil then Result := it.Caption else Result := '';
end;

function TTyCustomTabSet.GetTabImageIndex(AIndex: Integer): Integer;
var
  it: TTyTabItem;
begin
  it := ItemAt(AIndex);
  if it <> nil then Result := it.ImageIndex else Result := -1;
end;

function TTyCustomTabSet.GetTabVisibleAt(AIndex: Integer): Boolean;
var
  it: TTyTabItem;
begin
  if csDesigning in ComponentState then Exit(True);   // you cannot click what is not there
  it := ItemAt(AIndex);
  Result := (it = nil) or it.Visible;
end;

function TTyCustomTabSet.GetTabClosableAt(AIndex: Integer): Boolean;
var
  it: TTyTabItem;
begin
  Result := inherited GetTabClosableAt(AIndex);
  it := ItemAt(AIndex);
  if Result and (it <> nil) then Result := it.Closable;
end;

procedure TTyCustomTabSet.GetTabStateAt(AIndex: Integer; var AState: TTyTabState);
var
  it: TTyTabItem;
begin
  inherited GetTabStateAt(AIndex, AState);
  it := ItemAt(AIndex);
  if it = nil then Exit;
  AState.Modified := it.Modified;
  AState.Preview := it.Preview;
  AState.Pinned := it.Pinned;
  AState.Hint := it.Hint;
  AState.Width := it.Width;
end;

procedure TTyCustomTabSet.DoImagesChanged;
var
  i: Integer;
begin
  { A list arriving is when an item's pending ImageIndex can become its durable name. }
  if FItems <> nil then
    for i := 0 to FItems.Count - 1 do
      FItems[i].ResolveImageIndex;
end;

procedure TTyCustomTabSet.Notification(AComponent: TComponent; Operation: TOperation);
var
  i: Integer;
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FItems <> nil) and (AComponent is TControl) then
    for i := 0 to FItems.Count - 1 do
      if FItems[i].FControl = AComponent then
        FItems[i].FControl := nil;
end;

procedure TTyCustomTabSet.ItemVisibilityChanged(AItem: TTyTabItem);
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  TabVisibilityChanged(AItem.Index);
end;

procedure TTyCustomTabSet.TabVisibilityChanged(AIndex: Integer);
var
  NewIdx: Integer;
begin
  { Runtime only, and only when the CURRENT tab was hidden: next visible first, then
    previous; with none left visible the selection stays (TTyPageControl's rule). }
  if not (csDesigning in ComponentState)
    and (AIndex = TabIndex) and not GetTabVisibleAt(AIndex) then
  begin
    NewIdx := NearestVisibleTab(AIndex, 1, False);
    if NewIdx = AIndex then NewIdx := NearestVisibleTab(AIndex, -1, False);
    if NewIdx <> AIndex then TabIndex := NewIdx;
  end;
  inherited TabVisibilityChanged(AIndex);
end;

procedure TTyCustomTabSet.DoSelectTab(AIndex: Integer);
begin
  Invalidate;
end;

procedure TTyCustomTabSet.DoReorderTabs(AFrom, ATo: Integer);
begin
  { #173: the selection follows its tab, as TTyPageControl's follows its page -- pinned to the
    position, a drag past the selected tab selected another one with no OnChange. The item
    moves, so its multi-selection (#432) goes with it. }
  if (AFrom >= 0) and (AFrom < FItems.Count) and (ATo >= 0) and (ATo < FItems.Count) then
  begin
    Inc(FSyncMuted);
    try
      FItems[AFrom].Index := ATo;
    finally
      Dec(FSyncMuted);
    end;
    SnapTabs;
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
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  want := FTabIndex;
  if AIndex < FTabIndex then Dec(want);
  Inc(FSyncMuted);
  try
    FItems.Delete(AIndex);
  finally
    Dec(FSyncMuted);
  end;
  SnapTabs;
  if FItems.Count = 0 then want := -1
  else if want > FItems.Count - 1 then want := FItems.Count - 1;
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
    (When FItems.Count = 0 this yields -1, which is correct.) }
  if FTabIndex > FItems.Count - 1 then
    FTabIndex := FItems.Count - 1;
end;

function TTyCustomTabSet.AddTabData: Integer;
begin
  Result := FItems.Add.Index;
end;

procedure TTyCustomTabSet.SetTabs(AValue: TStrings);
begin
  FTabs.Assign(AValue);
end;

procedure TTyCustomTabSet.SetTabItems(AValue: TTyTabItems);
begin
  FItems.Assign(AValue);
end;

function TTyCustomTabSet.TabItemsStored: Boolean;
begin
  Result := FItems.Count > 0;
end;

procedure TTyCustomTabSet.SnapTabs;
var
  i: Integer;
begin
  SetLength(FSnapIDs, FItems.Count);
  for i := 0 to FItems.Count - 1 do FSnapIDs[i] := FItems[i].ID;
end;

procedure TTyCustomTabSet.ItemsChanged(AItem: TTyTabItem);
var
  carry: array of Integer;
  i, j, want: Integer;
  gone: Boolean;
begin
  if (FItems = nil) or (FSyncMuted > 0) or (csDestroying in ComponentState) then Exit;
  if AItem <> nil then
  begin
    { one tab's caption, icon, hint, width... -- measured and painted again }
    TabsChanged;
    Exit;
  end;
  { #173: the selection stays on its tab across an edit of the list -- found by the item, which
    a delete, an insert or a move before it does not change (an edit through Tabs in a
    BeginUpdate bracket keeps the items it can; see TTyTabSetStrings). The selected tab gone,
    the one now at its place (or the last) is selected. Either way the selection changed, and
    OnChange says so. }
  SetLength(carry, FItems.Count);
  for i := 0 to FItems.Count - 1 do
  begin
    carry[i] := -1;
    for j := 0 to High(FSnapIDs) do
      if FSnapIDs[j] = FItems[i].ID then
      begin
        carry[i] := j;
        Break;
      end;
  end;
  SnapTabs;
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
      if want > FItems.Count - 1 then want := FItems.Count - 1;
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

{ --- Multi-selection (#432) ----------------------------------------------------------- }

function TTyCustomTabSet.SelectionKey: string;
var
  i: Integer;
begin
  SetLength(Result, FItems.Count);
  for i := 0 to FItems.Count - 1 do
    if FMultiSelect and FItems[i].FSelected and (i <> FTabIndex) then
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
var
  it: TTyTabItem;
begin
  it := ItemAt(AIndex);
  Result := FMultiSelect and (it <> nil) and it.FSelected;
end;

function TTyCustomTabSet.GetSelected(AIndex: Integer): Boolean;
begin
  if ItemAt(AIndex) = nil then Exit(False);
  Result := (AIndex = FTabIndex) or GetTabSelectedAt(AIndex);
end;

procedure TTyCustomTabSet.SetSelected(AIndex: Integer; AValue: Boolean);
var
  before: string;
begin
  if ItemAt(AIndex) = nil then Exit;
  if not FMultiSelect then
  begin
    { one tab selected at a time: selecting one is making it current }
    if AValue then SetTabIndex(AIndex);
    Exit;
  end;
  if AIndex = FTabIndex then Exit;   // the current tab is selected, whatever is asked
  before := SelectionKey;
  FItems[AIndex].FSelected := AValue;
  SelectionChanged(before, False);
end;

procedure TTyCustomTabSet.ClearSelection;
var
  before: string;
  i: Integer;
begin
  before := SelectionKey;
  for i := 0 to FItems.Count - 1 do FItems[i].FSelected := False;
  SelectionChanged(before, False);
end;

procedure TTyCustomTabSet.SelectAll;
var
  before: string;
  i: Integer;
begin
  if not FMultiSelect then Exit;
  before := SelectionKey;
  for i := 0 to FItems.Count - 1 do FItems[i].FSelected := True;
  SelectionChanged(before, False);
end;

function TTyCustomTabSet.SelCount: Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := 0 to FItems.Count - 1 do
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
    for i := 0 to FItems.Count - 1 do FItems[i].FSelected := False;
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
  if ItemAt(AIndex) = nil then Exit;
  before := SelectionKey;
  if ssCtrl in AShift then
  begin
    AHandled := True;
    if AIndex <> FTabIndex then FItems[AIndex].FSelected := not FItems[AIndex].FSelected;
    SelectionChanged(before, True);
    Exit;
  end;
  SetTabIndex(AIndex);
  if FTabIndex = AIndex then   { not refused by OnChanging }
    for i := 0 to FItems.Count - 1 do FItems[i].FSelected := False;
  SelectionChanged(before, True);
end;

function TTyCustomTabSet.TabCountForTest: Integer; begin Result := GetTabCount; end;
function TTyCustomTabSet.TabCaptionForTest(AIndex: Integer): string; begin Result := GetTabCaption(AIndex); end;
procedure TTyCustomTabSet.RemoveTabForTest(AIndex: Integer); begin RemoveTabData(AIndex); end;
function TTyCustomTabSet.StyleTypeKeyForTest: string; begin Result := GetStyleTypeKey; end;

initialization
  RegisterClass(TTyTabSet);
end.
