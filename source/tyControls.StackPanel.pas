unit tyControls.StackPanel;
{$mode objfpc}{$H+}
{ #471. TTyStackPanel -- VCL's TStackPanel: the children one under another (or side by side),
  each placed across the stack on its own -- at the start, in the middle, at the end, or
  stretched to fill it. The panel's HorizontalPositioning / VerticalPositioning are the default;
  an item of ControlCollection overrides it for one child. The names and enum values are VCL's,
  so a stack panel converted from a VCL form reads its values here.

  A control of its own, not a mode of TTyPanel: the per-child settings need a collection in the
  form file, and putting one on every panel would add it to every panel's form file. }
interface
uses
  Classes, SysUtils, Types, Controls, Graphics,
  tyControls.Base, tyControls.Panel, tyControls.LayoutPanel, tyControls.StyleModel;

type
  TTyStackPanelOrientation = (spoVertical, spoHorizontal);
  { Across a vertical stack. sphpDefault (a child's only): the panel's HorizontalPositioning. }
  TTyStackPanelControlHorizontalPositioning = (sphpDefault, sphpLeft, sphpCenter, sphpRight,
    sphpFill);
  TTyStackPanelHorizontalPositioning = sphpLeft..sphpFill;
  { Across a horizontal stack. spvpDefault (a child's only): the panel's VerticalPositioning. }
  TTyStackPanelControlVerticalPositioning = (spvpDefault, spvpTop, spvpCenter, spvpBottom,
    spvpFill);
  TTyStackPanelVerticalPositioning = spvpTop..spvpFill;

  { One child's entry in ControlCollection: how it sits across the stack. HorizontalPositioning
    counts in a vertical stack, VerticalPositioning in a horizontal one. }
  TTyStackPanelControlItem = class(TTyLayoutPanelItem)
  private
    FHorizontalPositioning: TTyStackPanelControlHorizontalPositioning;
    FVerticalPositioning: TTyStackPanelControlVerticalPositioning;
    procedure SetHorizontalPositioning(AValue: TTyStackPanelControlHorizontalPositioning);
    procedure SetVerticalPositioning(AValue: TTyStackPanelControlVerticalPositioning);
  public
    procedure Assign(Source: TPersistent); override;
  published
    property HorizontalPositioning: TTyStackPanelControlHorizontalPositioning
      read FHorizontalPositioning write SetHorizontalPositioning default sphpDefault;
    property VerticalPositioning: TTyStackPanelControlVerticalPositioning
      read FVerticalPositioning write SetVerticalPositioning default spvpDefault;
  end;

  TTyStackPanelControlCollection = class(TTyLayoutPanelItems)
  private
    function GetStackItem(AIndex: Integer): TTyStackPanelControlItem;
  public
    property Items[AIndex: Integer]: TTyStackPanelControlItem read GetStackItem; default;
  end;

  { One child as TyStackLayout sees it: its outer size and where it sits across (no Default). }
  TTyStackItem = record
    Width, Height: Integer;
    HorizontalPositioning: TTyStackPanelHorizontalPositioning;
    VerticalPositioning: TTyStackPanelVerticalPositioning;
  end;
  TTyStackItems = array of TTyStackItem;
  TTyStackRects = array of TRect;

{ #471. Stack AItems in AClient: one under another from the top (spoVertical) or side by side
  from the left (spoHorizontal), ASpacing apart. Across the stack each item sits by its own
  positioning; Fill gives it the whole width (height). The result is each item's outer box,
  parallel to AItems. AExtent is what the stack takes: the summed length with the gaps, and
  the thickest item that does not fill. }
function TyStackLayout(const AItems: TTyStackItems; const AClient: TRect;
  AOrientation: TTyStackPanelOrientation; ASpacing: Integer; out AExtent: TSize): TTyStackRects;

type
  TTyCustomStackPanel = class(TTyCustomLayoutPanel)
  private
    FOrientation: TTyStackPanelOrientation;
    FHorizontalPositioning: TTyStackPanelHorizontalPositioning;
    FVerticalPositioning: TTyStackPanelVerticalPositioning;
    procedure SetOrientation(AValue: TTyStackPanelOrientation);
    procedure SetHorizontalPositioning(AValue: TTyStackPanelHorizontalPositioning);
    procedure SetVerticalPositioning(AValue: TTyStackPanelVerticalPositioning);
    function GetControlCollection: TTyStackPanelControlCollection;
    procedure SetControlCollection(AValue: TTyStackPanelControlCollection);
    function GetControlHorizontalPositioning(AControl: TControl): TTyStackPanelControlHorizontalPositioning;
    procedure SetControlHorizontalPositioning(AControl: TControl;
      AValue: TTyStackPanelControlHorizontalPositioning);
    function GetControlVerticalPositioning(AControl: TControl): TTyStackPanelControlVerticalPositioning;
    procedure SetControlVerticalPositioning(AControl: TControl;
      AValue: TTyStackPanelControlVerticalPositioning);
    function StackItems(const AEntries: TTyLayoutEntries): TTyStackItems;
  protected
    class function ItemClass: TTyLayoutPanelItemClass; override;
    class function ItemsClass: TTyLayoutPanelItemsClass; override;
    function GetStyleTypeKey: string; override;
    function SpacingToken: string; override;
    procedure ControlAdded(AItem: TTyLayoutPanelItem); override;
    procedure LayoutChildren(var AEntries: TTyLayoutEntries; const AClient: TRect;
      out AExtent: TSize); override;
    procedure PreferredContentSize(const AEntries: TTyLayoutEntries; const AClient: TRect;
      out AWidth, AHeight: Integer); override;
    function DropsBefore(const APoint: TPoint; const ASlot: TRect): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    { Where AControl sits across the stack, for one child (VCL's names). Setting it on a
      control with no item does nothing. }
    property ControlHorizontalPositioning[AControl: TControl]: TTyStackPanelControlHorizontalPositioning
      read GetControlHorizontalPositioning write SetControlHorizontalPositioning;
    property ControlVerticalPositioning[AControl: TControl]: TTyStackPanelControlVerticalPositioning
      read GetControlVerticalPositioning write SetControlVerticalPositioning;
    property Orientation: TTyStackPanelOrientation read FOrientation write SetOrientation
      default spoVertical;
    { Across a vertical stack, for every child whose own setting is sphpDefault. }
    property HorizontalPositioning: TTyStackPanelHorizontalPositioning
      read FHorizontalPositioning write SetHorizontalPositioning default sphpLeft;
    { Across a horizontal stack, for every child whose own setting is spvpDefault. }
    property VerticalPositioning: TTyStackPanelVerticalPositioning
      read FVerticalPositioning write SetVerticalPositioning default spvpCenter;
    { The children in stack order, each with its own positioning. }
    property ControlCollection: TTyStackPanelControlCollection read GetControlCollection
      write SetControlCollection;
    { The gap between neighbours, logical px: a view of the theme token --stackpanel-spacing
      in this panel's StyleOverride. -1 = the theme's (2 in the shipped themes, VCL's
      default). }
    property Spacing;
  end;

  { TTyStackPanel publishes TTyCustomStackPanel's properties; everything lives in TTyCustomStackPanel. }
  TTyStackPanel = class(TTyCustomStackPanel)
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
    property VerticalAlignment;
    property WordWrap;
    property ShowAccelChar;
    property Align;
    property Anchors;
    property ControlCollection;
    property Orientation;
    property HorizontalPositioning;
    property VerticalPositioning;
    property Spacing;
  end;

implementation

const
  TyStackSpacingToken = '--stackpanel-spacing';

{ ---- TyStackLayout ---- }

function TyStackLayout(const AItems: TTyStackItems; const AClient: TRect;
  AOrientation: TTyStackPanelOrientation; ASpacing: Integer; out AExtent: TSize): TTyStackRects;
var
  i, n, pos, cw, ch, w, h, x, y, thick: Integer;
begin
  Result := nil;
  AExtent.cx := 0;
  AExtent.cy := 0;
  n := Length(AItems);
  SetLength(Result, n);
  if n = 0 then Exit;
  if ASpacing < 0 then ASpacing := 0;
  cw := AClient.Right - AClient.Left;
  ch := AClient.Bottom - AClient.Top;
  if cw < 0 then cw := 0;
  if ch < 0 then ch := 0;
  thick := 0;
  if AOrientation = spoVertical then
    pos := AClient.Top
  else
    pos := AClient.Left;
  for i := 0 to n - 1 do
  begin
    w := AItems[i].Width;
    h := AItems[i].Height;
    if w < 0 then w := 0;
    if h < 0 then h := 0;
    if i > 0 then Inc(pos, ASpacing);
    if AOrientation = spoVertical then
    begin
      y := pos;
      case AItems[i].HorizontalPositioning of
        sphpCenter: x := AClient.Left + (cw - w) div 2;
        sphpRight:  x := AClient.Right - w;
        sphpFill:
          begin
            x := AClient.Left;
            w := cw;
          end;
      else
        x := AClient.Left;
      end;
      if (AItems[i].HorizontalPositioning <> sphpFill) and (w > thick) then thick := w;
      Inc(pos, h);
    end
    else
    begin
      x := pos;
      case AItems[i].VerticalPositioning of
        spvpTop:    y := AClient.Top;
        spvpBottom: y := AClient.Bottom - h;
        spvpFill:
          begin
            y := AClient.Top;
            h := ch;
          end;
      else
        y := AClient.Top + (ch - h) div 2;   // spvpCenter
      end;
      if (AItems[i].VerticalPositioning <> spvpFill) and (h > thick) then thick := h;
      Inc(pos, w);
    end;
    Result[i] := Rect(x, y, x + w, y + h);
  end;
  if AOrientation = spoVertical then
  begin
    AExtent.cx := thick;
    AExtent.cy := pos - AClient.Top;
  end
  else
  begin
    AExtent.cx := pos - AClient.Left;
    AExtent.cy := thick;
  end;
end;

{ ---- TTyStackPanelControlItem ---- }

procedure TTyStackPanelControlItem.SetHorizontalPositioning(
  AValue: TTyStackPanelControlHorizontalPositioning);
begin
  if FHorizontalPositioning = AValue then Exit;
  FHorizontalPositioning := AValue;
  Changed(False);
end;

procedure TTyStackPanelControlItem.SetVerticalPositioning(
  AValue: TTyStackPanelControlVerticalPositioning);
begin
  if FVerticalPositioning = AValue then Exit;
  FVerticalPositioning := AValue;
  Changed(False);
end;

procedure TTyStackPanelControlItem.Assign(Source: TPersistent);
begin
  if Source is TTyStackPanelControlItem then
  begin
    FHorizontalPositioning := TTyStackPanelControlItem(Source).HorizontalPositioning;
    FVerticalPositioning := TTyStackPanelControlItem(Source).VerticalPositioning;
  end;
  inherited Assign(Source);
end;

{ ---- TTyStackPanelControlCollection ---- }

function TTyStackPanelControlCollection.GetStackItem(AIndex: Integer): TTyStackPanelControlItem;
begin
  Result := TTyStackPanelControlItem(inherited Items[AIndex]);
end;

{ ---- TTyCustomStackPanel ---- }

constructor TTyCustomStackPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FOrientation := spoVertical;
  FHorizontalPositioning := sphpLeft;
  FVerticalPositioning := spvpCenter;
  Width := 185;    // VCL's TStackPanel
  Height := 200;
end;

class function TTyCustomStackPanel.ItemClass: TTyLayoutPanelItemClass;
begin
  Result := TTyStackPanelControlItem;
end;

class function TTyCustomStackPanel.ItemsClass: TTyLayoutPanelItemsClass;
begin
  Result := TTyStackPanelControlCollection;
end;

function TTyCustomStackPanel.GetStyleTypeKey: string;
begin
  { Its own key, a child of TyPanel (see TTyCustomFlowPanel.GetStyleTypeKey). }
  Result := 'TyStackPanel';
end;

function TTyCustomStackPanel.SpacingToken: string;
begin
  Result := TyStackSpacingToken;
end;

function TTyCustomStackPanel.GetControlCollection: TTyStackPanelControlCollection;
begin
  Result := TTyStackPanelControlCollection(Items);
end;

procedure TTyCustomStackPanel.SetControlCollection(AValue: TTyStackPanelControlCollection);
begin
  Items.Assign(AValue);
end;

procedure TTyCustomStackPanel.SetOrientation(AValue: TTyStackPanelOrientation);
begin
  if FOrientation = AValue then Exit;
  FOrientation := AValue;
  LayoutChanged;
end;

procedure TTyCustomStackPanel.SetHorizontalPositioning(AValue: TTyStackPanelHorizontalPositioning);
begin
  if FHorizontalPositioning = AValue then Exit;
  FHorizontalPositioning := AValue;
  LayoutChanged;
end;

procedure TTyCustomStackPanel.SetVerticalPositioning(AValue: TTyStackPanelVerticalPositioning);
begin
  if FVerticalPositioning = AValue then Exit;
  FVerticalPositioning := AValue;
  LayoutChanged;
end;

function TTyCustomStackPanel.GetControlHorizontalPositioning(
  AControl: TControl): TTyStackPanelControlHorizontalPositioning;
var
  it: TTyLayoutPanelItem;
begin
  it := Items.ItemOf(AControl);
  if it <> nil then
    Result := TTyStackPanelControlItem(it).HorizontalPositioning
  else
    Result := sphpDefault;
end;

procedure TTyCustomStackPanel.SetControlHorizontalPositioning(AControl: TControl;
  AValue: TTyStackPanelControlHorizontalPositioning);
var
  it: TTyLayoutPanelItem;
begin
  it := Items.ItemOf(AControl);
  if it <> nil then
    TTyStackPanelControlItem(it).HorizontalPositioning := AValue;
end;

function TTyCustomStackPanel.GetControlVerticalPositioning(
  AControl: TControl): TTyStackPanelControlVerticalPositioning;
var
  it: TTyLayoutPanelItem;
begin
  it := Items.ItemOf(AControl);
  if it <> nil then
    Result := TTyStackPanelControlItem(it).VerticalPositioning
  else
    Result := spvpDefault;
end;

procedure TTyCustomStackPanel.SetControlVerticalPositioning(AControl: TControl;
  AValue: TTyStackPanelControlVerticalPositioning);
var
  it: TTyLayoutPanelItem;
begin
  it := Items.ItemOf(AControl);
  if it <> nil then
    TTyStackPanelControlItem(it).VerticalPositioning := AValue;
end;

procedure TTyCustomStackPanel.ControlAdded(AItem: TTyLayoutPanelItem);
var
  it: TTyStackPanelControlItem;
begin
  { VCL's MapAlign: a child dropped with an Align says how it wants to sit across the stack --
    alTop / alBottom fill the width, alLeft / alRight the height, alClient both. The panel
    places it from then on, so the Align itself goes (inherited). }
  it := TTyStackPanelControlItem(AItem);
  if AItem.Control <> nil then
    case AItem.Control.Align of
      alTop:    begin it.HorizontalPositioning := sphpFill; it.VerticalPositioning := spvpTop; end;
      alBottom: begin it.HorizontalPositioning := sphpFill; it.VerticalPositioning := spvpBottom; end;
      alLeft:   begin it.HorizontalPositioning := sphpLeft; it.VerticalPositioning := spvpFill; end;
      alRight:  begin it.HorizontalPositioning := sphpRight; it.VerticalPositioning := spvpFill; end;
      alClient: begin it.HorizontalPositioning := sphpFill; it.VerticalPositioning := spvpFill; end;
    end;
  inherited ControlAdded(AItem);
end;

function TTyCustomStackPanel.StackItems(const AEntries: TTyLayoutEntries): TTyStackItems;
var
  i: Integer;
  it: TTyStackPanelControlItem;
  h: TTyStackPanelControlHorizontalPositioning;
  v: TTyStackPanelControlVerticalPositioning;
begin
  Result := nil;
  SetLength(Result, Length(AEntries));
  for i := 0 to High(AEntries) do
  begin
    it := TTyStackPanelControlItem(AEntries[i].Item);
    Result[i].Width := AEntries[i].OuterWidth;
    Result[i].Height := AEntries[i].OuterHeight;
    h := it.HorizontalPositioning;
    if h = sphpDefault then h := FHorizontalPositioning;
    v := it.VerticalPositioning;
    if v = spvpDefault then v := FVerticalPositioning;
    { A child that sizes itself (AutoSize) is not filled: LCL's autosizing would size it back
      after every layout, and the two would take turns for ever. It sits at the start. }
    if AEntries[i].Control.AutoSize then
    begin
      if h = sphpFill then h := sphpLeft;
      if v = spvpFill then v := spvpTop;
    end;
    Result[i].HorizontalPositioning := h;
    Result[i].VerticalPositioning := v;
  end;
end;

procedure TTyCustomStackPanel.LayoutChildren(var AEntries: TTyLayoutEntries;
  const AClient: TRect; out AExtent: TSize);
var
  r: TTyStackRects;
  i: Integer;
begin
  r := TyStackLayout(StackItems(AEntries), AClient, FOrientation, SpacingPx, AExtent);
  for i := 0 to High(AEntries) do
    AEntries[i].Placed := r[i];
end;

procedure TTyCustomStackPanel.PreferredContentSize(const AEntries: TTyLayoutEntries;
  const AClient: TRect; out AWidth, AHeight: Integer);
var
  ext: TSize;
begin
  TyStackLayout(StackItems(AEntries), AClient, FOrientation, SpacingPx, ext);
  AWidth := ext.cx;
  AHeight := ext.cy;
end;

function TTyCustomStackPanel.DropsBefore(const APoint: TPoint; const ASlot: TRect): Boolean;
begin
  if FOrientation = spoVertical then
    Result := APoint.Y < (ASlot.Top + ASlot.Bottom) div 2
  else
    Result := APoint.X < (ASlot.Left + ASlot.Right) div 2;
end;

initialization
  TyTryRegisterTypeKeyParent('TyStackPanel', 'TyPanel');
finalization
  TyUnregisterTypeKeyParent('TyStackPanel');
end.
