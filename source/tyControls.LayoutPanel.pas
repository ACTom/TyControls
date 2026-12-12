unit tyControls.LayoutPanel;
{$mode objfpc}{$H+}
{ The base of the panels that place their children one after another by a list with one item per
  child: TTyFlowPanel (#470, LCL's TFlowPanel) and TTyStackPanel (#471, VCL's TStackPanel).

  The list is a collection in the form file, one item per child, in layout order: a control
  dropped on the panel gets an item at the end, a control taken off or freed loses its item, and
  the order -- the order the children are laid out in -- is changed in the collection editor, by
  dragging a child in the designer, or with SetControlIndex. A descendant adds its own settings
  to the item and lays the children out in LayoutChildren.

  The children are laid out inside the panel's frame: the BorderWidth band and the theme's
  padding, so they never sit on the panel's border or under its rounded corners. }
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType,
  tyControls.Types, tyControls.Base, tyControls.Panel;

type
  TTyCustomLayoutPanel = class;

  { One child's entry. Control is the child. }
  TTyLayoutPanelItem = class(TCollectionItem, IObjInspInterface)
  private
    FControl: TControl;
    FSlot: TRect;          // where the last layout put the child (its own bounds)
    FHasSlot: Boolean;
    procedure SetControl(AValue: TControl);
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(Source: TPersistent); override;
    { IObjInspInterface: items come and go with the children, not by hand. }
    function AllowAdd: Boolean;
    function AllowDelete: Boolean;
    function Panel: TTyCustomLayoutPanel;
    { Where the last layout put the child; Valid False before the first. }
    function LaidOutAt(out ARect: TRect): Boolean;
  published
    property Control: TControl read FControl write SetControl;
  end;
  TTyLayoutPanelItemClass = class of TTyLayoutPanelItem;

  TTyLayoutPanelItems = class(TOwnedCollection, IObjInspInterface)
  private
    function GetItem(AIndex: Integer): TTyLayoutPanelItem;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    function IndexOf(AControl: TControl): Integer;
    function ItemOf(AControl: TControl): TTyLayoutPanelItem;
    function AllowAdd: Boolean;
    function AllowDelete: Boolean;
    property Items[AIndex: Integer]: TTyLayoutPanelItem read GetItem; default;
  end;
  TTyLayoutPanelItemsClass = class of TTyLayoutPanelItems;

  { What a descendant lays out: the child and its outer box (the control plus its
    BorderSpacing), which it moves; Placed is the outer box it gets. }
  TTyLayoutEntry = record
    Item: TTyLayoutPanelItem;
    Control: TControl;
    OuterWidth, OuterHeight: Integer;
    Placed: TRect;
  end;
  TTyLayoutEntries = array of TTyLayoutEntry;

  TTyCustomLayoutPanel = class(TTyCustomPanel)
  private
    FItems: TTyLayoutPanelItems;
    FInLayout: Boolean;
    function GetSpacing: Integer;
    procedure SetSpacing(AValue: Integer);
    procedure Relayout;
    { #470/#471, designer: a child dropped or dragged takes the place in the order its centre
      lands on, next to the nearest other child (VCL's stack panel does the same). Inside an
      update of the list; the caller lays out. }
    procedure PlaceByPosition(AItem: TTyLayoutPanelItem);
  protected
    { The item class of this panel's list, and the list's class. }
    class function ItemClass: TTyLayoutPanelItemClass; virtual;
    class function ItemsClass: TTyLayoutPanelItemsClass; virtual;
    { The theme token the Spacing property is a view of. }
    function SpacingToken: string; virtual; abstract;
    { Spacing in device px: the panel's own StyleOverride, the theme, 0. }
    function SpacingPx: Integer;
    { The children to lay out, in list order: every child with an item, visible ones only at
      run time (all in the designer, as LCL's TFlowPanel). }
    function Entries: TTyLayoutEntries;
    { Place AEntries (set each Placed, an outer box) inside AClient. AExtent: the size the
      children take, for AutoSize. }
    procedure LayoutChildren(var AEntries: TTyLayoutEntries; const AClient: TRect;
      out AExtent: TSize); virtual; abstract;
    { The content size AutoSize asks for at the given client width or height, without the
      frame. Descendants answer it from their layout. }
    procedure PreferredContentSize(const AEntries: TTyLayoutEntries; const AClient: TRect;
      out AWidth, AHeight: Integer); virtual; abstract;
    { Whether a child dropped at APoint goes before the child laid out at ASlot. }
    function DropsBefore(const APoint: TPoint; const ASlot: TRect): Boolean; virtual; abstract;
    { A control dropped on the panel at run time or in the designer, just given its item. }
    procedure ControlAdded(AItem: TTyLayoutPanelItem); virtual;
    { A setting of the layout changed (a property, an item, the order): the size AutoSize asks
      for is computed again, and the children laid out. }
    procedure LayoutChanged;
    { The padding or the spacing token may have changed with the theme or StyleOverride. }
    procedure StyleLayoutChanged; override;
    procedure CMControlChange(var Message: TCMControlChange); message CM_CONTROLCHANGE;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure AdjustClientRect(var ARect: TRect); override;
    procedure AlignControls(AControl: TControl; var RemainingClientRect: TRect); override;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    property Items: TTyLayoutPanelItems read FItems;
    { The gap between neighbouring children, in logical px: a view of the SpacingToken in this
      panel's StyleOverride (stored there, not as a property of its own). -1: not set here, the
      theme's value is used. }
    property Spacing: Integer read GetSpacing write SetSpacing stored False default -1;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { A child changed size: the children after it move at once (LCL tells a parent through
      AdjustSize, also on a form not yet shown, where aligning waits). }
    procedure AdjustSize; override;
    { The place of AControl in the layout order (-1 when it has none), and moving it there. }
    function GetControlIndex(AControl: TControl): Integer;
    procedure SetControlIndex(AControl: TControl; AIndex: Integer);
    { Lay the children out now. }
    procedure PerformLayout;
  end;

implementation

uses
  tyControls.Css.Parser;

{ ---- TTyLayoutPanelItem ---- }

function TTyLayoutPanelItem.Panel: TTyCustomLayoutPanel;
begin
  Result := nil;
  if (Collection <> nil) and (Collection.Owner is TTyCustomLayoutPanel) then
    Result := TTyCustomLayoutPanel(Collection.Owner);
end;

function TTyLayoutPanelItem.GetDisplayName: string;
begin
  if FControl <> nil then
    Result := '[' + FControl.Name + ']'
  else
    Result := inherited GetDisplayName;
end;

procedure TTyLayoutPanelItem.Assign(Source: TPersistent);
begin
  if Source is TTyLayoutPanelItem then
    Control := TTyLayoutPanelItem(Source).Control
  else
    inherited Assign(Source);
end;

function TTyLayoutPanelItem.AllowAdd: Boolean;
begin
  Result := False;
end;

function TTyLayoutPanelItem.AllowDelete: Boolean;
begin
  Result := False;
end;

function TTyLayoutPanelItem.LaidOutAt(out ARect: TRect): Boolean;
begin
  ARect := FSlot;
  Result := FHasSlot;
end;

procedure TTyLayoutPanelItem.SetControl(AValue: TControl);
var
  p: TTyCustomLayoutPanel;
begin
  if FControl = AValue then Exit;
  FControl := AValue;
  FHasSlot := False;
  p := Panel;
  if (FControl <> nil) and (p <> nil) then
    FControl.FreeNotification(p);
  Changed(False);
end;

{ ---- TTyLayoutPanelItems ---- }

function TTyLayoutPanelItems.GetItem(AIndex: Integer): TTyLayoutPanelItem;
begin
  Result := TTyLayoutPanelItem(inherited GetItem(AIndex));
end;

function TTyLayoutPanelItems.IndexOf(AControl: TControl): Integer;
begin
  if AControl <> nil then
    for Result := 0 to Count - 1 do
      if Items[Result].Control = AControl then Exit;
  Result := -1;
end;

function TTyLayoutPanelItems.ItemOf(AControl: TControl): TTyLayoutPanelItem;
var
  i: Integer;
begin
  i := IndexOf(AControl);
  if i >= 0 then Result := Items[i] else Result := nil;
end;

function TTyLayoutPanelItems.AllowAdd: Boolean;
begin
  Result := False;
end;

function TTyLayoutPanelItems.AllowDelete: Boolean;
begin
  Result := False;
end;

procedure TTyLayoutPanelItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  if Owner is TTyCustomLayoutPanel then
    TTyCustomLayoutPanel(Owner).LayoutChanged;
end;

{ ---- TTyCustomLayoutPanel ---- }

constructor TTyCustomLayoutPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { The children ARE the content; an inherited caption would show between them. An .lfm
    that stores a Caption keeps it. }
  ControlStyle := ControlStyle - [csSetCaption];
  { The layout places the children, LCL's autosizing must not: an AutoSize panel otherwise moved
    its children to the top-left, the layout moved them back, and LCL raised "ChangeBounds loop
    detected" (a right-to-left flow, a stack placing children on the right or in the middle). }
  ControlStyle := ControlStyle + [csAutoSizeKeepChildLeft, csAutoSizeKeepChildTop];
  FItems := ItemsClass.Create(Self, ItemClass);
end;

class function TTyCustomLayoutPanel.ItemsClass: TTyLayoutPanelItemsClass;
begin
  Result := TTyLayoutPanelItems;
end;

destructor TTyCustomLayoutPanel.Destroy;
begin
  inherited Destroy;
  FreeAndNil(FItems);
end;

class function TTyCustomLayoutPanel.ItemClass: TTyLayoutPanelItemClass;
begin
  Result := TTyLayoutPanelItem;
end;

function TTyCustomLayoutPanel.GetSpacing: Integer;
begin
  if not OwnStyleMetric(SpacingToken, Result) then Result := -1;
end;

procedure TTyCustomLayoutPanel.SetSpacing(AValue: Integer);
begin
  { Set to the value it shows, nothing is rewritten (the Object Inspector, a copy and Assign
    all do that, and a value written by hand -- a var() -- has to survive it). }
  if GetSpacing = AValue then Exit;
  if AValue < 0 then
    StyleOverride := TyOverrideWith(StyleOverride, SpacingToken, '')
  else
    StyleOverride := TyOverrideWith(StyleOverride, SpacingToken, IntToStr(AValue) + 'px');
  { StyleOverride lays out again (StyleLayoutChanged), once the style is next looked at; do
    it now, so the value read back and the layout agree at once. }
  LayoutChanged;
end;

function TTyCustomLayoutPanel.SpacingPx: Integer;
var
  ppi: Integer;
begin
  Result := StyleMetric(SpacingToken, 0);
  if Result < 0 then Result := 0;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(Result, ppi, 96);
end;

procedure TTyCustomLayoutPanel.AdjustClientRect(var ARect: TRect);
var
  S: TTyStyleSet;
  ppi: Integer;
begin
  inherited AdjustClientRect(ARect);   // the BorderWidth band (#115)
  S := CurrentStyle;
  if tpPadding in S.Present then
  begin
    ppi := Font.PixelsPerInch;
    if ppi <= 0 then ppi := 96;
    Inc(ARect.Left, MulDiv(S.Padding.Left, ppi, 96));
    Inc(ARect.Top, MulDiv(S.Padding.Top, ppi, 96));
    Dec(ARect.Right, MulDiv(S.Padding.Right, ppi, 96));
    Dec(ARect.Bottom, MulDiv(S.Padding.Bottom, ppi, 96));
  end;
  if ARect.Right < ARect.Left then ARect.Right := ARect.Left;
  if ARect.Bottom < ARect.Top then ARect.Bottom := ARect.Top;
end;

function TTyCustomLayoutPanel.Entries: TTyLayoutEntries;
var
  i, n: Integer;
  it: TTyLayoutPanelItem;
  c: TControl;
begin
  Result := nil;
  SetLength(Result, FItems.Count);
  n := 0;
  for i := 0 to FItems.Count - 1 do
  begin
    it := FItems[i];
    c := it.Control;
    if (c = nil) or (c.Parent <> Self) then Continue;
    if not c.Visible and not (csDesigning in ComponentState) then Continue;
    Result[n].Item := it;
    Result[n].Control := c;
    Result[n].OuterWidth := c.BorderSpacing.ControlWidth;
    Result[n].OuterHeight := c.BorderSpacing.ControlHeight;
    Result[n].Placed := Rect(0, 0, 0, 0);
    Inc(n);
  end;
  SetLength(Result, n);
end;

procedure TTyCustomLayoutPanel.Relayout;
var
  e: TTyLayoutEntries;
  cr, r: TRect;
  ext: TSize;
  i, moved: Integer;
  bs: TControlBorderSpacing;
begin
  if FInLayout or (FItems = nil) then Exit;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if FItems.UpdateCount > 0 then Exit;
  if (csDesigning in ComponentState) and not InDpiAdjust then
  begin
    { In the designer nothing but the designer moves a child (LCL scaling the panel's children
      to another PPI does too, which InDpiAdjust leaves out): one that is no longer where the
      last layout put it was dragged, and takes its new place in the order. Only a MOVE counts:
      a child that grew or shrank in place keeps its turn. LCL reports the drag through the
      child's AdjustSize as well as through AlignControls, so this looks at them all. And only
      ONE moved child: when several moved at once, something else moved them -- LCL scaling a
      form read at another PPI, a group dragged together -- and the order stays. }
    FItems.BeginUpdate;
    FInLayout := True;   // the update's end must not lay out: this does, below
    try
      moved := -1;
      for i := 0 to FItems.Count - 1 do
        if (FItems[i].Control <> nil) and FItems[i].LaidOutAt(r)
           and ((FItems[i].Control.Left <> r.Left) or (FItems[i].Control.Top <> r.Top)) then
        begin
          if moved >= 0 then
          begin
            moved := -1;
            Break;
          end;
          moved := i;
        end;
      if moved >= 0 then
        PlaceByPosition(FItems[moved]);
    finally
      FItems.EndUpdate;
      FInLayout := False;
    end;
  end;
  e := Entries;
  if Length(e) = 0 then Exit;
  cr := ClientRect;
  AdjustClientRect(cr);
  LayoutChildren(e, cr, ext);
  FInLayout := True;
  DisableAlign;
  try
    for i := 0 to High(e) do
    begin
      bs := e[i].Control.BorderSpacing;
      r := e[i].Placed;
      { The control sits inside its outer box by its BorderSpacing, as in LCL's TFlowPanel. }
      r := Rect(r.Left + bs.Left + bs.Around, r.Top + bs.Top + bs.Around,
        r.Right - bs.Right - bs.Around, r.Bottom - bs.Bottom - bs.Around);
      if r.Right < r.Left then r.Right := r.Left;
      if r.Bottom < r.Top then r.Bottom := r.Top;
      e[i].Control.SetBounds(r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top);
      e[i].Item.FSlot := e[i].Control.BoundsRect;
      e[i].Item.FHasSlot := True;
    end;
  finally
    EnableAlign;
    FInLayout := False;
  end;
end;

procedure TTyCustomLayoutPanel.PlaceByPosition(AItem: TTyLayoutPanelItem);
var
  cur, i, best, bestD, d, target: Integer;
  slot, r: TRect;
  p, c: TPoint;
begin
  if (AItem = nil) or (AItem.Control = nil) then Exit;
  cur := AItem.Index;
  r := AItem.Control.BoundsRect;
  p := Point((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  { The nearest other child decides: before or after it. }
  best := -1;
  bestD := High(Integer);
  for i := 0 to FItems.Count - 1 do
  begin
    if i = cur then Continue;
    if not FItems[i].LaidOutAt(slot) then Continue;
    c := Point((slot.Left + slot.Right) div 2, (slot.Top + slot.Bottom) div 2);
    d := Abs(c.X - p.X) + Abs(c.Y - p.Y);
    if d < bestD then
    begin
      bestD := d;
      best := i;
    end;
  end;
  if best < 0 then Exit;
  FItems[best].LaidOutAt(slot);
  if DropsBefore(p, slot) then target := best else target := best + 1;
  if target > cur then Dec(target);   // the moved item leaves its own place first
  if target <> cur then
    AItem.Index := target;
end;

procedure TTyCustomLayoutPanel.PerformLayout;
begin
  Relayout;
end;

procedure TTyCustomLayoutPanel.LayoutChanged;
begin
  if FInLayout then Exit;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if (FItems <> nil) and (FItems.UpdateCount > 0) then Exit;
  InvalidatePreferredSize;
  if AutoSize then
    AdjustSize      // LCL sizes the panel again, and AdjustSize lays out
  else
    PerformLayout;
end;

procedure TTyCustomLayoutPanel.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;
  LayoutChanged;
end;

procedure TTyCustomLayoutPanel.AlignControls(AControl: TControl; var RemainingClientRect: TRect);
begin
  { Not inherited: the panel places every child itself, and LCL's Align and Anchors of a
    child would fight it. }
  Relayout;
end;

procedure TTyCustomLayoutPanel.AdjustSize;
begin
  inherited AdjustSize;
  PerformLayout;
end;

procedure TTyCustomLayoutPanel.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  e: TTyLayoutEntries;
  cr, test: TRect;
  w, h, frameW, frameH: Integer;
begin
  e := nil;
  if FItems <> nil then e := Entries;
  if Length(e) = 0 then
  begin
    inherited CalculatePreferredSize(PreferredWidth, PreferredHeight, WithThemeSpace);
    Exit;
  end;
  { Not LCL's own answer from the children's bounds: they are where the layout put them, so
    that answer would only ever repeat the current size. }
  PreferredWidth := 0;
  PreferredHeight := 0;
  { The frame around the content: the BorderWidth band and the padding. }
  test := Rect(0, 0, 1000, 1000);
  cr := test;
  AdjustClientRect(cr);
  frameW := (test.Right - test.Left) - (cr.Right - cr.Left);
  frameH := (test.Bottom - test.Top) - (cr.Bottom - cr.Top);
  cr := ClientRect;
  AdjustClientRect(cr);
  PreferredContentSize(e, cr, w, h);
  if w > 0 then PreferredWidth := w + frameW;
  if h > 0 then PreferredHeight := h + frameH;
end;

procedure TTyCustomLayoutPanel.ControlAdded(AItem: TTyLayoutPanelItem);
begin
  { LCL's TFlowPanel does the same (customflowpanel.inc, CMControlChange): the panel places the
    child, so its own Align would only fight the layout, and so would its anchors -- with the
    default [akLeft, akTop] LCL's autosizing moves it. In the designer and at run time, never
    while a form is read. }
  if AItem.Control = nil then Exit;
  AItem.Control.Anchors := [];
  if AItem.Control.Align <> alNone then
    AItem.Control.Align := alNone;
end;

function TTyCustomLayoutPanel.GetControlIndex(AControl: TControl): Integer;
begin
  Result := FItems.IndexOf(AControl);
end;

procedure TTyCustomLayoutPanel.SetControlIndex(AControl: TControl; AIndex: Integer);
var
  cur: Integer;
begin
  cur := GetControlIndex(AControl);
  if (cur < 0) or (AIndex < 0) or (AIndex >= FItems.Count) or (cur = AIndex) then Exit;
  FItems[cur].Index := AIndex;   // Changed -> PerformLayout
end;

procedure TTyCustomLayoutPanel.CMControlChange(var Message: TCMControlChange);
var
  it: TTyLayoutPanelItem;
  i: Integer;
begin
  inherited;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if FItems = nil then Exit;
  if Message.Inserting then
  begin
    if (Message.Control = nil) or (Message.Control.Parent <> Self) then Exit;
    if FItems.IndexOf(Message.Control) >= 0 then Exit;
    FItems.BeginUpdate;
    try
      it := FItems.Add as TTyLayoutPanelItem;
      it.Control := Message.Control;
      ControlAdded(it);
      { In the designer the child lands in the order where it was dropped. }
      if csDesigning in ComponentState then
        PlaceByPosition(it);
    finally
      FItems.EndUpdate;   // lays out
    end;
  end
  else
  begin
    i := FItems.IndexOf(Message.Control);
    if i >= 0 then
    begin
      FItems[i].FControl := nil;
      FItems.Delete(i);   // Update -> lays out what is left
    end;
  end;
end;

procedure TTyCustomLayoutPanel.Loaded;
var
  i: Integer;
  it: TTyLayoutPanelItem;
begin
  inherited Loaded;
  if FItems = nil then Exit;
  FItems.BeginUpdate;
  try
    { An item whose control the form file did not resolve, or that names a control that is
      not a child of this panel, is of no use. }
    for i := FItems.Count - 1 downto 0 do
      if (FItems[i].Control = nil) or (FItems[i].Control.Parent <> Self) then
      begin
        FItems[i].FControl := nil;
        FItems.Delete(i);
      end;
    { A child the form file gave no item -- written by hand, or converted from a VCL form,
      whose flow order is the order of its children -- gets one, in child order. }
    for i := 0 to ControlCount - 1 do
      if FItems.IndexOf(Controls[i]) < 0 then
      begin
        it := FItems.Add as TTyLayoutPanelItem;
        it.Control := Controls[i];
      end;
  finally
    FItems.EndUpdate;   // lays out
  end;
end;

procedure TTyCustomLayoutPanel.Notification(AComponent: TComponent; Operation: TOperation);
var
  i: Integer;
begin
  inherited Notification(AComponent, Operation);
  if (Operation <> opRemove) or (FItems = nil) or not (AComponent is TControl) then Exit;
  for i := FItems.Count - 1 downto 0 do
    if FItems[i].Control = AComponent then
    begin
      FItems[i].FControl := nil;
      if csDestroying in ComponentState then
      begin
        FInLayout := True;
        try
          FItems.Delete(i);
        finally
          FInLayout := False;
        end;
      end
      else
        FItems.Delete(i);
    end;
end;

end.
