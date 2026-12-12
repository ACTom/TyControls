unit tyControls.FlowPanel;
{$mode objfpc}{$H+}
{ #470. TTyFlowPanel -- LCL's TFlowPanel (and VCL's): the children are laid out one after another
  in the direction FlowStyle names and wrap to a new line when the next one does not fit. The
  names are LCL's: FlowStyle, AutoWrap, FlowLayout and ControlList, whose items carry the child
  (Control) and WrapAfter. FlowStyle and WrapAfter are LCL's own types, so a form saved by a
  TFlowPanel reads the same here. }
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, ExtCtrls,
  tyControls.Base, tyControls.Panel, tyControls.LayoutPanel, tyControls.StyleModel;

type
  { One child's entry in ControlList: the child and whether a line may end after it.
      waAuto   -- when the next child does not fit;
      waForce  -- always, also when AutoWrap is False;
      waAvoid  -- not, unless the child and those glued after it fill a line on their own;
      waForbid -- never. }
  TTyFlowPanelControl = class(TTyLayoutPanelItem)
  private
    FWrapAfter: TWrapAfter;
    procedure SetWrapAfter(AValue: TWrapAfter);
  public
    procedure Assign(Source: TPersistent); override;
  published
    property WrapAfter: TWrapAfter read FWrapAfter write SetWrapAfter default waAuto;
    { Published as LCL's TFlowPanelControl publishes it: a form saved by a TFlowPanel writes
      Index for every item, and it must read here. }
    property Index;
  end;

  TTyFlowPanelControlList = class(TTyLayoutPanelItems)
  private
    function GetFlowItem(AIndex: Integer): TTyFlowPanelControl;
  public
    property Items[AIndex: Integer]: TTyFlowPanelControl read GetFlowItem; default;
  end;

  { One child as TyFlowLayout sees it: its outer size (with its BorderSpacing) and WrapAfter. }
  TTyFlowItem = record
    Width, Height: Integer;
    WrapAfter: TWrapAfter;
  end;
  TTyFlowItems = array of TTyFlowItem;
  TTyFlowPositions = array of TPoint;

{ #470. Lay AItems out in AClient. The result is each item's outer top-left, parallel to AItems.

  The main direction is the first half of AStyle (left to right, right to left, top to bottom,
  bottom to top); the lines follow each other in the second half. ASpacing is the gap between
  neighbours on a line and between lines. A line ends before a child when the child before it
  says waForce; with AAutoWrap, also when the child -- with the children glued after it by
  waAvoid / waForbid -- would run past the edge (a child that only just fits stays). waForbid
  never ends a line, waAvoid only inside a glued run longer than a line. A child wider than the
  whole line sits alone on its line and runs past the edge.

  ALayout places a child across its line when the line is thicker than the child: tlTop at the
  line's top (left, for a vertical flow), tlCenter in the middle, tlBottom at the bottom (right).
  AExtent is the size the lines take: their longest length and their summed thickness. }
function TyFlowLayout(const AItems: TTyFlowItems; const AClient: TRect; AStyle: TFlowStyle;
  AAutoWrap: Boolean; ALayout: TTextLayout; ASpacing: Integer; out AExtent: TSize): TTyFlowPositions;

type
  TTyCustomFlowPanel = class(TTyCustomLayoutPanel)
  private
    FFlowStyle: TFlowStyle;
    FAutoWrap: Boolean;
    FFlowLayout: TTextLayout;
    procedure SetFlowStyle(AValue: TFlowStyle);
    procedure SetAutoWrap(AValue: Boolean);
    procedure SetFlowLayout(AValue: TTextLayout);
    function GetControlList: TTyFlowPanelControlList;
    procedure SetControlList(AValue: TTyFlowPanelControlList);
    function FlowItems(const AEntries: TTyLayoutEntries): TTyFlowItems;
    function Horizontal: Boolean;
  protected
    class function ItemClass: TTyLayoutPanelItemClass; override;
    class function ItemsClass: TTyLayoutPanelItemsClass; override;
    function GetStyleTypeKey: string; override;
    function SpacingToken: string; override;
    procedure LayoutChildren(var AEntries: TTyLayoutEntries; const AClient: TRect;
      out AExtent: TSize); override;
    procedure PreferredContentSize(const AEntries: TTyLayoutEntries; const AClient: TRect;
      out AWidth, AHeight: Integer); override;
    function DropsBefore(const APoint: TPoint; const ASlot: TRect): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    { The direction the children follow each other in, then the direction the lines follow
      each other in (LCL's names). }
    property FlowStyle: TFlowStyle read FFlowStyle write SetFlowStyle default fsLeftRightTopBottom;
    { Start a new line when the next child does not fit. Off, everything stays on one line,
      except after a child whose WrapAfter is waForce. }
    property AutoWrap: Boolean read FAutoWrap write SetAutoWrap default True;
    { Where a child sits across a line thicker than itself (see TyFlowLayout). }
    property FlowLayout: TTextLayout read FFlowLayout write SetFlowLayout default tlTop;
    { The children in flow order, each with its WrapAfter. }
    property ControlList: TTyFlowPanelControlList read GetControlList write SetControlList;
    { The gap between neighbours and between lines, logical px: a view of the theme token
      --flowpanel-spacing in this panel's StyleOverride. -1 = the theme's (0 in the shipped
      themes, as LCL's and VCL's flow panels have none: the children's BorderSpacing spaces
      them there, and here too). }
    property Spacing;
  end;

  { TTyFlowPanel publishes TTyCustomFlowPanel's properties; everything lives in TTyCustomFlowPanel. }
  TTyFlowPanel = class(TTyCustomFlowPanel)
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
    property ControlList;
    property FlowStyle;
    property AutoWrap;
    property FlowLayout;
    property Spacing;
  end;

implementation

const
  TyFlowSpacingToken = '--flowpanel-spacing';

{ ---- TyFlowLayout ---- }

function TyFlowLayout(const AItems: TTyFlowItems; const AClient: TRect; AStyle: TFlowStyle;
  AAutoWrap: Boolean; ALayout: TTextLayout; ASpacing: Integer; out AExtent: TSize): TTyFlowPositions;
var
  n, i, k, lineStart, avail, linePos, lineCross, lines, crossPos, maxLen, off: Integer;
  horiz, mainRev, crossRev, brk: Boolean;
  lineOf, lineLen, lineThick: array of Integer;
  prev: TWrapAfter;
  bandStart, along, across, glued: Integer;

  function MainLen(AI: Integer): Integer;
  begin
    if horiz then Result := AItems[AI].Width else Result := AItems[AI].Height;
    if Result < 0 then Result := 0;
  end;

  function CrossLen(AI: Integer): Integer;
  begin
    if horiz then Result := AItems[AI].Height else Result := AItems[AI].Width;
    if Result < 0 then Result := 0;
  end;

begin
  Result := nil;
  AExtent.cx := 0;
  AExtent.cy := 0;
  n := Length(AItems);
  SetLength(Result, n);
  if n = 0 then Exit;
  if ASpacing < 0 then ASpacing := 0;
  horiz := AStyle in [fsLeftRightTopBottom, fsRightLeftTopBottom, fsLeftRightBottomTop,
    fsRightLeftBottomTop];
  mainRev := AStyle in [fsRightLeftTopBottom, fsRightLeftBottomTop, fsBottomTopLeftRight,
    fsBottomTopRightLeft];
  crossRev := AStyle in [fsLeftRightBottomTop, fsRightLeftBottomTop, fsTopBottomRightLeft,
    fsBottomTopRightLeft];
  if horiz then avail := AClient.Right - AClient.Left else avail := AClient.Bottom - AClient.Top;
  if avail < 0 then avail := 0;

  { 1. Break into lines. }
  SetLength(lineOf, n);
  SetLength(lineLen, n);
  SetLength(lineThick, n);
  lines := 0;
  lineStart := 0;
  linePos := 0;
  lineCross := 0;
  for i := 0 to n - 1 do
  begin
    if i > lineStart then
    begin
      prev := AItems[i - 1].WrapAfter;
      brk := False;
      if prev = waForce then
        brk := True
      else if AAutoWrap and (prev = waAvoid) then
        brk := linePos + ASpacing + MainLen(i) > avail
      else if AAutoWrap and (prev = waAuto) then
      begin
        { The child and the children glued after it go together. }
        glued := MainLen(i);
        k := i;
        while (k < n - 1) and (AItems[k].WrapAfter in [waAvoid, waForbid]) do
        begin
          Inc(glued, ASpacing + MainLen(k + 1));
          Inc(k);
        end;
        brk := linePos + ASpacing + glued > avail;
      end;
      if brk then
      begin
        lineLen[lines] := linePos;
        lineThick[lines] := lineCross;
        Inc(lines);
        lineStart := i;
        linePos := 0;
        lineCross := 0;
      end;
    end;
    if i > lineStart then Inc(linePos, ASpacing);
    Inc(linePos, MainLen(i));
    if CrossLen(i) > lineCross then lineCross := CrossLen(i);
    lineOf[i] := lines;
  end;
  lineLen[lines] := linePos;
  lineThick[lines] := lineCross;
  Inc(lines);

  { 2. Place: along each line, then the lines one after another. }
  maxLen := 0;
  crossPos := 0;
  off := 0;
  k := -1;
  bandStart := 0;
  for i := 0 to n - 1 do
  begin
    if lineOf[i] <> k then
    begin
      if k >= 0 then Inc(crossPos, lineThick[k] + ASpacing);
      k := lineOf[i];
      off := 0;
      if lineLen[k] > maxLen then maxLen := lineLen[k];
      { The band of this line, in screen terms (its top or its left). }
      if horiz then
      begin
        if crossRev then bandStart := AClient.Bottom - crossPos - lineThick[k]
        else bandStart := AClient.Top + crossPos;
      end
      else
      begin
        if crossRev then bandStart := AClient.Right - crossPos - lineThick[k]
        else bandStart := AClient.Left + crossPos;
      end;
    end
    else
      Inc(off, ASpacing);
    if horiz then
    begin
      if mainRev then along := AClient.Right - off - MainLen(i)
      else along := AClient.Left + off;
    end
    else
    begin
      if mainRev then along := AClient.Bottom - off - MainLen(i)
      else along := AClient.Top + off;
    end;
    case ALayout of
      tlCenter: across := bandStart + (lineThick[k] - CrossLen(i)) div 2;
      tlBottom: across := bandStart + lineThick[k] - CrossLen(i);
    else
      across := bandStart;
    end;
    if horiz then Result[i] := Point(along, across) else Result[i] := Point(across, along);
    Inc(off, MainLen(i));
  end;
  Inc(crossPos, lineThick[k]);
  if horiz then
  begin
    AExtent.cx := maxLen;
    AExtent.cy := crossPos;
  end
  else
  begin
    AExtent.cx := crossPos;
    AExtent.cy := maxLen;
  end;
end;

{ ---- TTyFlowPanelControl ---- }

procedure TTyFlowPanelControl.SetWrapAfter(AValue: TWrapAfter);
begin
  if FWrapAfter = AValue then Exit;
  FWrapAfter := AValue;
  Changed(False);
end;

procedure TTyFlowPanelControl.Assign(Source: TPersistent);
begin
  if Source is TTyFlowPanelControl then
    FWrapAfter := TTyFlowPanelControl(Source).WrapAfter;
  inherited Assign(Source);
end;

{ ---- TTyFlowPanelControlList ---- }

function TTyFlowPanelControlList.GetFlowItem(AIndex: Integer): TTyFlowPanelControl;
begin
  Result := TTyFlowPanelControl(inherited Items[AIndex]);
end;

{ ---- TTyCustomFlowPanel ---- }

constructor TTyCustomFlowPanel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFlowStyle := fsLeftRightTopBottom;
  FAutoWrap := True;
  FFlowLayout := tlTop;
  Width := 200;
  Height := 100;
end;

class function TTyCustomFlowPanel.ItemClass: TTyLayoutPanelItemClass;
begin
  Result := TTyFlowPanelControl;
end;

class function TTyCustomFlowPanel.ItemsClass: TTyLayoutPanelItemsClass;
begin
  Result := TTyFlowPanelControlList;
end;

function TTyCustomFlowPanel.GetStyleTypeKey: string;
begin
  { Its own key, a child of TyPanel: it looks like a panel in every theme that does not name it,
    and a theme can still give it a look of its own. }
  Result := 'TyFlowPanel';
end;

function TTyCustomFlowPanel.SpacingToken: string;
begin
  Result := TyFlowSpacingToken;
end;

function TTyCustomFlowPanel.GetControlList: TTyFlowPanelControlList;
begin
  Result := TTyFlowPanelControlList(Items);
end;

procedure TTyCustomFlowPanel.SetControlList(AValue: TTyFlowPanelControlList);
begin
  Items.Assign(AValue);
end;

procedure TTyCustomFlowPanel.SetFlowStyle(AValue: TFlowStyle);
begin
  if FFlowStyle = AValue then Exit;
  FFlowStyle := AValue;
  LayoutChanged;
end;

procedure TTyCustomFlowPanel.SetAutoWrap(AValue: Boolean);
begin
  if FAutoWrap = AValue then Exit;
  FAutoWrap := AValue;
  LayoutChanged;
end;

procedure TTyCustomFlowPanel.SetFlowLayout(AValue: TTextLayout);
begin
  if FFlowLayout = AValue then Exit;
  FFlowLayout := AValue;
  LayoutChanged;
end;

function TTyCustomFlowPanel.Horizontal: Boolean;
begin
  Result := FFlowStyle in [fsLeftRightTopBottom, fsRightLeftTopBottom, fsLeftRightBottomTop,
    fsRightLeftBottomTop];
end;

function TTyCustomFlowPanel.FlowItems(const AEntries: TTyLayoutEntries): TTyFlowItems;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, Length(AEntries));
  for i := 0 to High(AEntries) do
  begin
    Result[i].Width := AEntries[i].OuterWidth;
    Result[i].Height := AEntries[i].OuterHeight;
    Result[i].WrapAfter := TTyFlowPanelControl(AEntries[i].Item).WrapAfter;
  end;
end;

procedure TTyCustomFlowPanel.LayoutChildren(var AEntries: TTyLayoutEntries;
  const AClient: TRect; out AExtent: TSize);
var
  pos: TTyFlowPositions;
  i: Integer;
begin
  pos := TyFlowLayout(FlowItems(AEntries), AClient, FFlowStyle, FAutoWrap, FFlowLayout,
    SpacingPx, AExtent);
  for i := 0 to High(AEntries) do
    AEntries[i].Placed := Rect(pos[i].X, pos[i].Y, pos[i].X + AEntries[i].OuterWidth,
      pos[i].Y + AEntries[i].OuterHeight);
end;

procedure TTyCustomFlowPanel.PreferredContentSize(const AEntries: TTyLayoutEntries;
  const AClient: TRect; out AWidth, AHeight: Integer);
var
  fi: TTyFlowItems;
  ext: TSize;
  i, widest: Integer;
  cr: TRect;
begin
  fi := FlowItems(AEntries);
  { Along the flow, as LCL's TFlowPanel: with AutoWrap the panel needs only its widest child
    (the lines wrap to whatever it is given); without, the one line. Across, the lines laid out
    at the length the panel has now. }
  widest := 0;
  for i := 0 to High(fi) do
    if Horizontal then
    begin
      if fi[i].Width > widest then widest := fi[i].Width;
    end
    else if fi[i].Height > widest then widest := fi[i].Height;
  cr := AClient;
  if not FAutoWrap then
  begin
    { One line however long: lay it out with all the room it needs. }
    if Horizontal then cr.Right := cr.Left + High(Integer) div 4
    else cr.Bottom := cr.Top + High(Integer) div 4;
  end
  else if Horizontal and (cr.Right - cr.Left < widest) then
    cr.Right := cr.Left + widest
  else if (not Horizontal) and (cr.Bottom - cr.Top < widest) then
    cr.Bottom := cr.Top + widest;
  TyFlowLayout(fi, cr, FFlowStyle, FAutoWrap, FFlowLayout, SpacingPx, ext);
  if Horizontal then
  begin
    if FAutoWrap then AWidth := widest else AWidth := ext.cx;
    AHeight := ext.cy;
  end
  else
  begin
    AWidth := ext.cx;
    if FAutoWrap then AHeight := widest else AHeight := ext.cy;
  end;
end;

function TTyCustomFlowPanel.DropsBefore(const APoint: TPoint; const ASlot: TRect): Boolean;
var
  c: TPoint;
begin
  c := Point((ASlot.Left + ASlot.Right) div 2, (ASlot.Top + ASlot.Bottom) div 2);
  case FFlowStyle of
    fsLeftRightTopBottom, fsLeftRightBottomTop: Result := APoint.X < c.X;
    fsRightLeftTopBottom, fsRightLeftBottomTop: Result := APoint.X > c.X;
    fsTopBottomLeftRight, fsTopBottomRightLeft: Result := APoint.Y < c.Y;
  else
    Result := APoint.Y > c.Y;   // bottom to top
  end;
end;

initialization
  TyTryRegisterTypeKeyParent('TyFlowPanel', 'TyPanel');
finalization
  TyUnregisterTypeKeyParent('TyFlowPanel');
end.
