unit tyControls.ControlBar;
{$mode objfpc}{$H+}

{ Phase-5 containers — TTyControlBar: a dockable BAND host.

  A TTyControlBar arranges its child controls (typically toolbars / small panels) into
  horizontal BANDS (rows). Each child sits on a band; a band may hold several children
  side by side; when the current row runs out of width the next child wraps down to a new
  band. Every child has a GRIPPER of its own before it (a couple of vertical dotted rails,
  theme-derived), as VCL's TControlBar draws them -- BandGrippers, True by default since 4.0.
  With BandGrippers off there is one gripper per row, before its first child, the look of 3.x.

  #477: THE GRIPPER IS A HANDLE. Grabbing it moves the band -- the child after a row's
  gripper, or with BandGrippers the child the gripper belongs to -- to wherever the pointer
  takes it: along its row (past a neighbour's middle), onto another row, or below the last
  row onto a row of its own. The same approach as TTyCoolBar: the bands' ORDER is the
  children's order (SetControlIndex), and a band that STARTS a row on purpose carries a
  break (BandBreak), so a row a band was dragged onto stays a row while the others still
  wrap by width. A form keeps the arrangement in its children's positions, which is where
  VCL keeps it too: when the form is read, a child that starts a row it would have fitted
  before is given its break back. AutoDrag (VCL's): dragged a band's height out of the bar,
  the band starts an ordinary drag-and-drop of its control (OnBandDrag may refuse) -- there
  is no docking. RowSnap (VCL's): True stretches every band to RowSize; False leaves each its
  own height, a row as tall as its tallest band. OnBeginBandMove / OnBandMove / OnEndBandMove
  report the drag. TTyCoolBar keeps its own drag (BandGripAt answers nil there).

  A CHILD THAT SIZES ITSELF. A band aligned alTop / alBottom -- a TTyToolBar is, by default --
  grows its own height to its content (a tool bar to its rows). The bar does not fight it: that
  band keeps its height and its row grows to it, the way a rebar row is as tall as its tallest
  band. Every other band is stretched to its row. Forcing the row height on such a band was a
  layout loop: the bar set RowSize, the tool bar set its rows back, and on a shown form the LCL
  stopped the pair with "ChangeBounds loop detected". A bar that cannot let a band size itself
  (TTyCoolBar.Vertical) makes it alNone, as the LCL's TCoolBand does with every band.

  It descends from TTyCustomPanel (GetStyleTypeKey='TyPanel') — reusing the panel's themed frame —
  and adds the band packing. The PACKING is a pure unit-level function (TyControlBarPack)
  the tests exercise directly with no window handle; the control is a thin shell that runs
  the solver in AlignControls and SetBounds()s each child. A per-child band assignment (which
  band index a child ends up on) is stored keyed by the child TControl and dropped when the
  child is freed (via Notification), so it survives across relayouts.

  HARD RULE: reuse the 'TyPanel' typeKey — no new .tycss. Colours (gripper rails, band
  separators) come from the resolved TyPanel style (BorderColor / TextColor). }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.Panel;

type
  TTyControlBarCtls = array of TControl;

  { #477, VCL's event shapes. }
  TTyBeginBandMoveEvent = procedure(Sender: TObject; Control: TControl;
    var AllowMove: Boolean) of object;
  TTyBandEvent = procedure(Sender: TObject; Control: TControl) of object;
  TTyBandDragEvent = procedure(Sender: TObject; Control: TControl;
    var Drag: Boolean) of object;

  { TTyControlBar — a dockable band host (descends from TTyCustomPanel). }
  TTyCustomControlBar = class(TTyCustomPanel)
  private
    { #477: the drag, the row breaks, and the properties that steer them. }
    FBreakCtl: TTyControlBarCtls;      // the bands that start a row on purpose
    FDragBand: TControl;
    FDragStart: TPoint;
    FDragLive: Boolean;                // past the threshold: the pointer moves the band
    FAutoDrag: Boolean;
    FRowSnap: Boolean;
    FBandGrippers: Boolean;
    FOnBeginBandMove: TTyBeginBandMoveEvent;
    FOnBandMove: TTyBandEvent;
    FOnEndBandMove: TTyBandEvent;
    FOnBandDrag: TTyBandDragEvent;
    FBandHeight: Integer;
    { True once a host/.lfm pins BandHeight; False = follow the theme's --header-control-height
      token (density-aware: classic 26 == the original constant, modern raises it). }
    FBandHeightExplicit: Boolean;
    FGripperWidth: Integer;
    FBandSpacing: Integer;
    FInLayout: Boolean;
    { Per-child band assignment, keyed by the child control. A parallel pair of arrays
      (FAssignCtl[i] -> FAssignBand[i]); dropped in Notification(opRemove). This is what a
      live drag-to-reband would update. NOTE it is currently write-only from the layout's
      point of view: AlignControls rebuilds it FROM the packing result, and TyControlBarPack
      takes no preferred-band parameter, so setting it does not steer the packer. }
    FAssignCtl: array of TControl;
    FAssignBand: array of Integer;
    { The last packing had a band of its own height (BandOwnHeight), so its rows may differ in
      height: row ordinals are counted, not divided out of RowSize. }
    FRowsVary: Boolean;
    procedure SetRowSnap(AValue: Boolean);
    procedure SetBandGrippers(AValue: Boolean);
    procedure EndBandMove;
    { #477: give back the breaks a form's child positions say a band was dragged onto. }
    procedure AdoptStreamedBreaks;
    function GetBandHeight: Integer;
    procedure SetBandHeight(AValue: Integer);
    procedure SetGripperWidth(AValue: Integer);
    procedure SetBandSpacing(AValue: Integer);
  protected
    { Reachable by a subclass now that packing and gripper placement are overridable seams --
      an override cannot re-lay-out or draw a grip without them. }
    procedure Relayout;
    function BandCount: Integer;
    { The device-px strip the PAINTED frame owns on each edge. TTyPanel's DrawFrame strokes
      CurrentStyle.BorderWidth INSIDE the client rect, so a band laid out at (0,0) sits on that
      stroke -- and a band is a windowed child, which paints after its parent AND erases its own
      rect, so the stroke is wiped rather than merely covered. Derived from the same theme token
      the painter strokes: nothing is hardcoded, and a padding-heavier skin (xp/classic) widens
      its border with the bands stepping in to match. }
    function FrameInsetPx: Integer;
    { The box the bands live in: the client rect minus that frame strip. ONE definition, read by
      the packer, by the gripper painter, by the auto-grow height and by TTyCoolBar -- four
      places that each used to assume the whole client rect, which is why the containers demo
      showed the rebar's top edge drawn in the corner arc and then nothing. }
    function BandContentRect: TRect;
    procedure DrawGripper(P: TTyPainter; const ABandRect: TRect; const AStyle: TTyStyleSet);
    { Packing and gripper placement are the ONE thing a CoolBar does differently from a
      ControlBar -- a grip per BAND rather than one per row -- so they are the seam a subclass
      overrides instead of duplicating the whole layout. }
    function PackBands(const ABands: array of TControl; const ASizes: array of TSize;
      const AOwnHeights: array of Integer;
      AAvail, ABandHeight, AGripperW, ASpacing: Integer): TTyRectArray; virtual;
    procedure PaintGrippers(APainter: TTyPainter; const AStyle: TTyStyleSet;
      ABandCount, ABandHeight, AGripperW, ASpacing: Integer); virtual;
    { Whether a child is laid out as a band: a visible child. A subclass with chrome of its own
      among the children (TTyCoolBar's chevrons) leaves that out. }
    function IsBand(AControl: TControl): Boolean; virtual;
    { The height a band gives itself, which the bar keeps (device px), or 0 for a band the bar
      stretches to its row. A band aligned alTop / alBottom sizes its own height -- a TTyToolBar
      grows to its rows -- so it keeps it. TTyCoolBar.Vertical answers 0: a band there runs DOWN
      the column, and its height is the band's length. }
    function BandOwnHeight(AControl: TControl): Integer; virtual;
    { The last layout had a band of its own height, so its rows may differ in height. }
    property RowsVary: Boolean read FRowsVary;
    procedure Paint; override;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    { The bands are placed with SetBounds, and LCL's own CM_BIDIMODECHANGED handling only
      invalidates and calls AdjustSize -- neither of which re-runs a SetBounds layout. Without
      this, switching direction would move the gripper column and leave every child where it
      was. (Same hole TTyCheckGroup/TTyRadioGroup had to plug.) }
    procedure CMBiDiModeChanged(var Message: TLMessage); message CM_BIDIMODECHANGED;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    { #477: the drag. }
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure CaptureChanged; override;
    { #477: the band whose gripper is under (X, Y), or nil. TTyCoolBar answers nil: it has a
      drag of its own. }
    function BandGripAt(X, Y: Integer): TControl; virtual;
    { #477: the gripper rect of every laid-out band (an empty rect for a band with none: a
      row's later bands when the grippers are per row). }
    function BandGripRect(AControl: TControl): TRect;
    { #477: moves the dragged band to where (X, Y) points; True when it moved. }
    function MoveBandTo(ABand: TControl; X, Y: Integer): Boolean; virtual;
    function DoBeginBandMove(AControl: TControl): Boolean; virtual;
    procedure DoBandMove(AControl: TControl); virtual;
    procedure DoEndBandMove(AControl: TControl); virtual;
    { #477, VCL's DragControl: OnBandDrag, then the control's own BeginDrag. }
    function DragBandOut(AControl: TControl): Boolean; virtual;
    { #477: published by TTyControlBar only -- TTyCoolBar has its own drag. }
    property AutoDrag: Boolean read FAutoDrag write FAutoDrag default True;
    property RowSnap: Boolean read FRowSnap write SetRowSnap default True;
    property BandGrippers: Boolean read FBandGrippers write SetBandGrippers default True;
    property OnBeginBandMove: TTyBeginBandMoveEvent read FOnBeginBandMove write FOnBeginBandMove;
    property OnBandMove: TTyBandEvent read FOnBandMove write FOnBandMove;
    property OnEndBandMove: TTyBandEvent read FOnEndBandMove write FOnEndBandMove;
    property OnBandDrag: TTyBandDragEvent read FOnBandDrag write FOnBandDrag;
  public
    constructor Create(AOwner: TComponent); override;
    function GetStyleTypeKey: string; override;
    { #477: a band that starts a row even where it would fit on the one before -- what dragging
      it onto a row of its own sets. Inert on the first band. }
    procedure SetBandBreak(AControl: TControl; AValue: Boolean);
    function BandBreak(AControl: TControl): Boolean;
    { #477: the band being dragged, or nil. }
    property DraggedBand: TControl read FDragBand;
    { The band index a child currently sits on (-1 when the control is not a child / not yet
      laid out). Read-only view of the packer's result. }
    function BandIndexOf(AControl: TControl): Integer;
    { The pixel height of each band (row). A child is stretched to its row; a row is this high,
      or as high as a band on it that sizes itself (BandOwnHeight -- an alTop tool bar), when
      that is more. Changing it re-lays the bands. RowSize is a VCL-familiar alias. Left unset it
      follows the theme's --header-control-height token, so bands pack denser at classic
      density (26) and roomier at modern automatically; set it explicitly and that value wins
      and is streamed (stored FBandHeightExplicit). }
    property BandHeight: Integer read GetBandHeight write SetBandHeight stored FBandHeightExplicit;
    property RowSize: Integer read GetBandHeight write SetBandHeight stored FBandHeightExplicit;
    { The left gripper rail width reserved on each band; children start past it. }
    property GripperWidth: Integer read FGripperWidth write SetGripperWidth default 12;
    { Vertical gap between consecutive bands. }
    property BandSpacing: Integer read FBandSpacing write SetBandSpacing default 3;
  end;

  { TTyControlBar publishes TTyCustomControlBar's properties; everything lives in TTyCustomControlBar. }
  TTyControlBar = class(TTyCustomControlBar)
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
    property VerticalAlignment;
    property WordWrap;
    property ShowAccelChar;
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
    property BandHeight;
    property RowSize;
    property GripperWidth;
    property BandSpacing;
    property AutoDrag;
    property RowSnap;
    property BandGrippers;
    property OnBeginBandMove;
    property OnBandMove;
    property OnEndBandMove;
    property OnBandDrag;
  end;

{ #477. The packing with breaks, grippers per band and rows of their own height.

  ABreaks (parallel to AChildSizes, a missing entry reads False) starts a row at that child
  even where it would fit. APerBandGrip reserves a gripper before EVERY child instead of only
  the first of a row. ARowSnap = False gives every child its own height (cy; a non-positive cy
  falls back to ABandHeight) and every row the height of its tallest child; True is the old
  rule, every child ABandHeight. With no breaks, per-row grippers and RowSnap this is
  TyControlBarPack to the pixel. }
function TyControlBarPackEx(const AChildSizes: array of TSize; const ABreaks: array of Boolean;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer;
  ARightToLeft, APerBandGrip, ARowSnap: Boolean): TTyRectArray; overload;

{ The same, with bands that keep a height of their own. AOwnHeights is parallel to
  AChildSizes; a positive entry is a band that sized itself (an alTop tool bar): with ARowSnap
  it keeps that height and its row grows to it -- a row is as tall as ABandHeight or its tallest
  such band, whichever is more, and every other band on it is stretched to the row. A band's
  Top is its row's top. Without ARowSnap every band keeps its own height already and the entries
  change nothing. A missing or non-positive entry is a band the bar sizes; with none at all this
  is the overload above to the pixel. }
function TyControlBarPackEx(const AChildSizes: array of TSize; const ABreaks: array of Boolean;
  const AOwnHeights: array of Integer;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer;
  ARightToLeft, APerBandGrip, ARowSnap: Boolean): TTyRectArray; overload;

{ The rows of a horizontal packing, read back off its rects in packing order: a band whose Top
  differs from the band before it starts a row (the packers put every band of a row at the row's
  top). ARowTop / ARowHeight are per row; a row is as tall as its tallest band, and at least
  AMinHeight -- RowSize, for a packing that stretches its bands to their rows. }
procedure TyBandRowsOf(const ARects: array of TRect; AMinHeight: Integer;
  out ARowTop, ARowHeight: TIntegerDynArray);

{ The row ordinal at AY, for rows of the heights TyBandRowsOf read: the last row whose top is at
  or above AY, a row's gap below it included. Past the last row's gap the count goes on in
  steps of AStep (RowSize + spacing) -- the rows a band could be dragged onto. Above the first row,
  or with AStep <= 0, it is 0. With no rows at all it is AY div AStep. For rows that are all
  RowSize high this is AY div AStep exactly. }
function TyBandRowAt(const ARowTop, ARowHeight: array of Integer; ASpacing, AStep, AY: Integer): Integer;

{ Pure packing: place each child (widths+heights in AChildSizes, device px) left-to-right
  into horizontal bands of height ABandHeight, each band indented past a AGripperW gripper,
  with ASpacing between children on a row and between bands. Wrap to a new band when the
  next child would overflow AAvail. A child WIDER than the usable row still gets its own
  band (clamped to the usable width) rather than looping forever. Returns each child's rect
  (device px, (0,0)-local). AChildSizes[i].cy is honoured only for centring within the
  band; every returned rect is exactly ABandHeight tall.

  - avail <= gripperW  -> degenerate: children pinned at the gripper edge, zero usable width.
  - zero children      -> empty result.
  Headless-testable; the control just feeds it the child list and applies the rects.

  ARightToLeft MIRRORS the finished packing about the bar's vertical centre: the gripper
  column moves to the RIGHT edge, children fill leftwards from it, and a row that overflows
  still wraps to the next band. The wrap RULE inverts with it -- "would run off the left end"
  -- and it does so for free, because reflecting the whole result is the same layout read
  the other way. Written that way rather than as a second, decrementing loop for the reason
  every mirrored geometry in this library is: a reflection of a gapless row is gapless, and
  a hand-written `contentRight - x - w` is where the one-pixel seam comes from. }
function TyControlBarPack(const AChildSizes: array of TSize;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer;
  ARightToLeft: Boolean = False): TTyRectArray;

implementation

// ---------------------------------------------------------------------------
// Pure packing
// ---------------------------------------------------------------------------
function TyControlBarPack(const AChildSizes: array of TSize;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer;
  ARightToLeft: Boolean = False): TTyRectArray;
begin
  Result := TyControlBarPackEx(AChildSizes, [], AAvail, ABandHeight, AGripperW, ASpacing,
    ARightToLeft, False, True);
end;

function TyControlBarPackEx(const AChildSizes: array of TSize; const ABreaks: array of Boolean;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer;
  ARightToLeft, APerBandGrip, ARowSnap: Boolean): TTyRectArray;
begin
  Result := TyControlBarPackEx(AChildSizes, ABreaks, [], AAvail, ABandHeight, AGripperW,
    ASpacing, ARightToLeft, APerBandGrip, ARowSnap);
end;

function TyControlBarPackEx(const AChildSizes: array of TSize; const ABreaks: array of Boolean;
  const AOwnHeights: array of Integer;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer;
  ARightToLeft, APerBandGrip, ARowSnap: Boolean): TTyRectArray;
var
  N, I, row, x, w, h, own, lead, left: Integer;
  rowOf, hOf, rowH, rowTop: array of Integer;
  stretch: array of Boolean;
  firstOnBand, brk: Boolean;
  span: TRect;
begin
  Result := nil;
  N := Length(AChildSizes);
  SetLength(Result, N);
  if N = 0 then Exit;
  if ABandHeight < 0 then ABandHeight := 0;
  if AGripperW < 0 then AGripperW := 0;
  if ASpacing < 0 then ASpacing := 0;
  SetLength(rowOf, N);
  SetLength(hOf, N);
  SetLength(stretch, N);
  SetLength(rowH, N);              // at most one row per band

  { Pass 1 -- the run: which row each band lands on, where along it, and how tall each row is.
    The tops wait for pass 2: a row's height is known only once the row is complete. }
  x := 0;          // the row's run so far, gripper(s) included
  row := 0;
  rowH[0] := 0;
  firstOnBand := True;
  for I := 0 to N - 1 do
  begin
    w := AChildSizes[I].cx;
    if w < 0 then w := 0;
    own := 0;
    if (I < Length(AOwnHeights)) and (AOwnHeights[I] > 0) then own := AOwnHeights[I];
    stretch[I] := False;
    if not ARowSnap then
    begin
      h := AChildSizes[I].cy;
      if h <= 0 then h := ABandHeight;
    end
    else if own > 0 then
      h := own                     // it sized itself: it keeps that, and its row grows to it
    else
    begin
      h := ABandHeight;            // stretched to its row once the row's height is known
      stretch[I] := True;
    end;
    hOf[I] := h;
    brk := (I < Length(ABreaks)) and ABreaks[I];
    // A gripper before the first child of a row -- before every child with APerBandGrip.
    if firstOnBand or APerBandGrip then lead := AGripperW else lead := 0;
    // Wrap: a break, or this child (past the first on the band) would overflow the row.
    if (not firstOnBand) and (brk or (x + lead + w > AAvail)) then
    begin
      Inc(row);
      rowH[row] := 0;
      x := 0;
      firstOnBand := True;
      lead := AGripperW;
    end;
    left := x + lead;
    // A child wider than the usable row is clamped so it fits its own band exactly.
    if left + w > AAvail then w := AAvail - left;
    if w < 0 then w := 0;
    Result[I].Left := left;
    Result[I].Right := left + w;
    rowOf[I] := row;
    // RowSize is a floor under a snapped row: a short band of its own height leaves it as tall.
    if ARowSnap and (h < ABandHeight) then h := ABandHeight;
    if h > rowH[row] then rowH[row] := h;
    x := left + w + ASpacing;
    firstOnBand := False;
  end;

  { Pass 2 -- the tops: each row starts a spacing below the one before. }
  SetLength(rowTop, row + 1);
  rowTop[0] := 0;
  for I := 1 to row do
    rowTop[I] := rowTop[I - 1] + rowH[I - 1] + ASpacing;
  for I := 0 to N - 1 do
  begin
    Result[I].Top := rowTop[rowOf[I]];
    if stretch[I] then
      Result[I].Bottom := Result[I].Top + rowH[rowOf[I]]
    else
      Result[I].Bottom := Result[I].Top + hOf[I];
  end;
  { MIRROR once, at the end, through LCL's BidiFlipRect (controls.pp:2966). Bands (the y
    axis) are untouched: top-to-bottom is not a reading direction this library mirrors. }
  if ARightToLeft then
  begin
    span := Rect(0, 0, AAvail, 0);
    for I := 0 to N - 1 do
      Result[I] := BidiFlipRect(Result[I], span, True);
  end;
end;

procedure TyBandRowsOf(const ARects: array of TRect; AMinHeight: Integer;
  out ARowTop, ARowHeight: TIntegerDynArray);
var
  I, n, h: Integer;
begin
  ARowTop := nil;
  ARowHeight := nil;
  SetLength(ARowTop, Length(ARects));
  SetLength(ARowHeight, Length(ARects));
  n := 0;
  for I := 0 to High(ARects) do
  begin
    if (I = 0) or (ARects[I].Top <> ARects[I - 1].Top) then
    begin
      ARowTop[n] := ARects[I].Top;
      ARowHeight[n] := AMinHeight;
      Inc(n);
    end;
    h := ARects[I].Bottom - ARects[I].Top;
    if h > ARowHeight[n - 1] then ARowHeight[n - 1] := h;
  end;
  SetLength(ARowTop, n);
  SetLength(ARowHeight, n);
end;

function TyBandRowAt(const ARowTop, ARowHeight: array of Integer; ASpacing, AStep, AY: Integer): Integer;
var
  I, last, past: Integer;
begin
  Result := 0;
  if AStep <= 0 then Exit;
  if Length(ARowTop) = 0 then
  begin
    if AY > 0 then Result := AY div AStep;
    Exit;
  end;
  last := High(ARowTop);
  past := ARowTop[last] + ARowHeight[last] + ASpacing;   // where a row after the last would start
  if AY >= past then
    Exit(last + 1 + (AY - past) div AStep);
  for I := 0 to last do
    if ARowTop[I] <= AY then Result := I;
end;

// ===========================================================================
// TTyCustomControlBar
// ===========================================================================
constructor TTyCustomControlBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { #176: a band host has no caption -- dropped in the designer it showed its own Name in the
    middle, as a panel does. TTyCoolBar inherits this. }
  ControlStyle := ControlStyle - [csSetCaption];
  // TTyPanel already sets csAcceptsControls; keep the band host a designer container.
  FBandHeight := 26;             { classic fallback; unused while FBandHeightExplicit=False }
  FBandHeightExplicit := False;  { follow --header-control-height (density-aware) until set }
  FGripperWidth := 12;
  FBandSpacing := 3;
  FAutoDrag := True;             { #477: VCL's defaults }
  FRowSnap := True;
  FBandGrippers := True;         { 4.0: a gripper per band, as VCL; False is the 3.x look }
  Width := 320;
  Height := TyDensityHeight(ActiveController, 32);
end;

function TTyCustomControlBar.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyPanel': the per-band grippers are marks a panel never draws.
    Added to 'TyPanel's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyControlBar';
end;

{ Effective band height in logical px: an explicit BandHeight wins; otherwise follow the
  theme's --header-control-height token, whose classic value (26) equals the original constant
  byte-for-byte and which the density pack raises for modern density. Resolved live (not
  cached) so toggling Controller.Density re-heights the bands on the next layout. }
function TTyCustomControlBar.GetBandHeight: Integer;
begin
  if FBandHeightExplicit then
    Result := FBandHeight
  else
    Result := ActiveController.Metric('--header-control-height', 26);
end;

procedure TTyCustomControlBar.SetBandHeight(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  FBandHeightExplicit := True;   { even if it equals the classic default, the host pinned it }
  if FBandHeight = AValue then Exit;
  FBandHeight := AValue;
  Relayout;
end;

procedure TTyCustomControlBar.SetGripperWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FGripperWidth = AValue then Exit;
  FGripperWidth := AValue;
  Relayout;
end;

procedure TTyCustomControlBar.SetBandSpacing(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FBandSpacing = AValue then Exit;
  FBandSpacing := AValue;
  Relayout;
end;

function TTyCustomControlBar.PackBands(const ABands: array of TControl; const ASizes: array of TSize;
  const AOwnHeights: array of Integer;
  AAvail, ABandHeight, AGripperW, ASpacing: Integer): TTyRectArray;
var
  brks: array of Boolean;
  i: Integer;
begin
  { A ControlBar reserves ONE gripper per row, at the row's LEADING edge -- its left, or its
    right when the bar reads right-to-left -- or one per band with BandGrippers (#477). A band
    dragged onto a row of its own starts it (BandBreak); RowSnap = False lets each band keep
    its height. }
  SetLength(brks, Length(ABands));
  for i := 0 to High(ABands) do brks[i] := BandBreak(ABands[i]);
  Result := TyControlBarPackEx(ASizes, brks, AOwnHeights, AAvail, ABandHeight, AGripperW,
    ASpacing, IsRightToLeft, FBandGrippers, FRowSnap);
end;

function TTyCustomControlBar.BandOwnHeight(AControl: TControl): Integer;
begin
  Result := 0;
  if (AControl <> nil) and (AControl.Align in [alTop, alBottom]) then
    Result := AControl.Height;
end;

{ ---- #477: breaks, grippers, the drag ---- }

procedure TTyCustomControlBar.SetRowSnap(AValue: Boolean);
begin
  if FRowSnap = AValue then Exit;
  FRowSnap := AValue;
  Relayout;
end;

procedure TTyCustomControlBar.SetBandGrippers(AValue: Boolean);
begin
  if FBandGrippers = AValue then Exit;
  FBandGrippers := AValue;
  Relayout;
end;

function TTyCustomControlBar.BandBreak(AControl: TControl): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(FBreakCtl) do
    if FBreakCtl[i] = AControl then Exit(True);
  Result := False;
end;

{ Without the relayout: the drag sets several and lays out once. }
procedure SetBreakIn(var AList: TTyControlBarCtls; AControl: TControl; AValue: Boolean);
var
  i, j: Integer;
begin
  if AControl = nil then Exit;
  for i := 0 to High(AList) do
    if AList[i] = AControl then
    begin
      if not AValue then
      begin
        for j := i to High(AList) - 1 do AList[j] := AList[j + 1];
        SetLength(AList, Length(AList) - 1);
      end;
      Exit;
    end;
  if AValue then
  begin
    SetLength(AList, Length(AList) + 1);
    AList[High(AList)] := AControl;
  end;
end;

procedure TTyCustomControlBar.SetBandBreak(AControl: TControl; AValue: Boolean);
begin
  if (AControl = nil) or (BandBreak(AControl) = AValue) then Exit;
  SetBreakIn(FBreakCtl, AControl, AValue);
  Relayout;
end;

procedure TTyCustomControlBar.AdoptStreamedBreaks;
var
  i, gw, sp, lead: Integer;
  prev, cur: TControl;
  content: TRect;
begin
  { A form keeps where the bands were. A band that starts a later row although it would have
    fitted after the band before it was put there on purpose -- dragged onto a row of its own --
    and gets its break back; one that only wrapped for want of room gets none, so a form saved
    before #477, whose rows all came from wrapping, lays out as it always did. }
  content := BandContentRect;
  gw := MulDiv(FGripperWidth, Font.PixelsPerInch, 96);
  sp := MulDiv(FBandSpacing, Font.PixelsPerInch, 96);
  if FBandGrippers then lead := gw else lead := 0;
  prev := nil;
  for i := 0 to ControlCount - 1 do
  begin
    cur := Controls[i];
    if not IsBand(cur) then Continue;
    if (prev <> nil) and (cur.Top >= prev.Top + prev.Height) then
    begin
      if IsRightToLeft then
      begin
        if prev.Left - sp - lead - cur.Width >= content.Left then
          SetBreakIn(FBreakCtl, cur, True);
      end
      else if prev.Left + prev.Width + sp + lead + cur.Width <= content.Right then
        SetBreakIn(FBreakCtl, cur, True);
    end;
    prev := cur;
  end;
end;

procedure TTyCustomControlBar.Loaded;
begin
  AdoptStreamedBreaks;   // before the first layout moves anything
  inherited Loaded;
end;

function TTyCustomControlBar.BandGripRect(AControl: TControl): TRect;
var
  i, row, gw, rTop, rBottom: Integer;
  content: TRect;
  c: TControl;
begin
  Result := Rect(0, 0, 0, 0);
  if (AControl = nil) or not IsBand(AControl) then Exit;
  row := BandIndexOf(AControl);
  if row < 0 then Exit;
  gw := MulDiv(FGripperWidth, Font.PixelsPerInch, 96);
  if gw <= 0 then Exit;
  if FBandGrippers then
  begin
    { Immediately before the band, on its reading side. }
    if IsRightToLeft then
      Result := Rect(AControl.Left + AControl.Width, AControl.Top,
        AControl.Left + AControl.Width + gw, AControl.Top + AControl.Height)
    else
      Result := Rect(AControl.Left - gw, AControl.Top, AControl.Left,
        AControl.Top + AControl.Height);
    Exit;
  end;
  { One per row, the first band's: as tall as the row's tallest band. }
  rTop := MaxInt;
  rBottom := -MaxInt;
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if not IsBand(c) or (BandIndexOf(c) <> row) then Continue;
    if rTop = MaxInt then
      if c <> AControl then Exit;   // a later band of the row: the grip is the first one's
    if c.Top < rTop then rTop := c.Top;
    if c.Top + c.Height > rBottom then rBottom := c.Top + c.Height;
  end;
  if rTop = MaxInt then Exit;
  content := BandContentRect;
  Result := Rect(content.Left, rTop, content.Left + gw, rBottom);
  if IsRightToLeft then
    Result := BidiFlipRect(Result, Rect(content.Left, 0, content.Right, 0), True);
end;

function TTyCustomControlBar.BandGripAt(X, Y: Integer): TControl;
var
  i: Integer;
  r: TRect;
begin
  Result := nil;
  for i := 0 to ControlCount - 1 do
  begin
    r := BandGripRect(Controls[i]);
    if (r.Right > r.Left) and PtInRect(r, Point(X, Y)) then Exit(Controls[i]);
  end;
end;

function TTyCustomControlBar.DoBeginBandMove(AControl: TControl): Boolean;
begin
  Result := True;
  if Assigned(FOnBeginBandMove) then FOnBeginBandMove(Self, AControl, Result);
end;

procedure TTyCustomControlBar.DoBandMove(AControl: TControl);
begin
  if Assigned(FOnBandMove) then FOnBandMove(Self, AControl);
end;

procedure TTyCustomControlBar.DoEndBandMove(AControl: TControl);
begin
  if Assigned(FOnEndBandMove) then FOnEndBandMove(Self, AControl);
end;

function TTyCustomControlBar.DragBandOut(AControl: TControl): Boolean;
begin
  Result := True;
  if Assigned(FOnBandDrag) then FOnBandDrag(Self, AControl, Result);
  { The control's own drag-and-drop, as VCL's DragControl starts it -- whatever its DragKind
    says; this bar docks nothing. }
  if Result then AControl.BeginDrag(True);
end;

procedure TTyCustomControlBar.EndBandMove;
var
  c: TControl;
begin
  c := FDragBand;
  FDragBand := nil;
  FDragLive := False;
  if c <> nil then DoEndBandMove(c);
end;

function TTyCustomControlBar.MoveBandTo(ABand: TControl; X, Y: Integer): Boolean;
var
  list, rowList: TTyControlBarCtls;
  i, n, idx, targetRow, k, maxBottom, mid, bi, ti: Integer;
  after: Boolean;
  first, prev, oldNext: TControl;
begin
  Result := False;
  if ABand = nil then Exit;
  { The bands as the packer last laid them, in order. }
  SetLength(list, ControlCount);
  n := 0;
  idx := -1;
  maxBottom := -MaxInt;
  for i := 0 to ControlCount - 1 do
    if IsBand(Controls[i]) and (BandIndexOf(Controls[i]) >= 0) then
    begin
      list[n] := Controls[i];
      if list[n] = ABand then idx := n;
      if list[n].Top + list[n].Height > maxBottom then maxBottom := list[n].Top + list[n].Height;
      Inc(n);
    end;
  SetLength(list, n);
  if idx < 0 then Exit;
  oldNext := nil;
  if (idx < n - 1) and (BandIndexOf(list[idx + 1]) = BandIndexOf(ABand)) then
    oldNext := list[idx + 1];

  if Y >= maxBottom then
  begin
    { Below every row: a row of its own at the end -- unless it is that already. }
    if (idx = n - 1) and ((oldNext = nil) and ((idx = 0)
       or (BandIndexOf(list[idx - 1]) <> BandIndexOf(ABand)))) then Exit;
    if BandBreak(ABand) and (oldNext <> nil) then SetBreakIn(FBreakCtl, oldNext, True);
    SetControlIndex(ABand, ControlCount - 1);
    SetBreakIn(FBreakCtl, ABand, True);
  end
  else
  begin
    { The row under the pointer: the last row starting at or above it. }
    targetRow := 0;
    for i := 0 to n - 1 do
      if list[i].Top <= Y then targetRow := BandIndexOf(list[i]);
    SetLength(rowList, n);
    k := 0;
    for i := 0 to n - 1 do
      if (i <> idx) and (BandIndexOf(list[i]) = targetRow) then
      begin
        rowList[k] := list[i];
        Inc(k);
      end;
    SetLength(rowList, k);
    if Length(rowList) = 0 then Exit;   // its own row, alone on it: nowhere to go
    { Where on the row: past a band's middle is after it -- mirrored, past it to the left. }
    k := 0;
    for i := 0 to High(rowList) do
    begin
      mid := rowList[i].Left + rowList[i].Width div 2;
      if IsRightToLeft then after := X < mid else after := X >= mid;
      if after then k := i + 1;
    end;
    { Already there: on that row, with the same bands before it. }
    if BandIndexOf(ABand) = targetRow then
    begin
      bi := 0;
      for i := 0 to idx - 1 do
        if BandIndexOf(list[i]) = targetRow then Inc(bi);
      if bi = k then Exit;
    end;
    { Its row keeps its boundary: a band that opened one hands the break on. }
    if BandBreak(ABand) and (oldNext <> nil) then SetBreakIn(FBreakCtl, oldNext, True);
    SetBreakIn(FBreakCtl, ABand, False);
    if k = 0 then
    begin
      first := rowList[0];
      { It opens the row now: below the first row that takes a break of its own, or the band
        would rejoin the row above wherever it had room there. }
      if (targetRow > 0) or BandBreak(first) then
      begin
        SetBreakIn(FBreakCtl, ABand, True);
        SetBreakIn(FBreakCtl, first, False);
      end;
      bi := GetControlIndex(ABand);
      ti := GetControlIndex(first);
      { SetControlIndex takes the band out first: moving later, the index lands after. }
      if bi < ti then SetControlIndex(ABand, ti - 1) else SetControlIndex(ABand, ti);
    end
    else
    begin
      prev := rowList[k - 1];
      bi := GetControlIndex(ABand);
      ti := GetControlIndex(prev);
      if bi < ti then SetControlIndex(ABand, ti) else SetControlIndex(ABand, ti + 1);
    end;
  end;
  Relayout;
  DoBandMove(ABand);
  Result := True;
end;

procedure TTyCustomControlBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  c: TControl;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button <> mbLeft) or not IsEnabled then Exit;
  c := BandGripAt(X, Y);
  if (c = nil) or not DoBeginBandMove(c) then Exit;
  FDragBand := c;
  FDragStart := Point(X, Y);
  FDragLive := False;
end;

procedure TTyCustomControlBar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  th, m: Integer;
  c: TControl;
begin
  inherited MouseMove(Shift, X, Y);
  if FDragBand = nil then Exit;
  if not FDragLive then
  begin
    { A twitch on the grip is a click, not a drag. }
    th := MulDiv(4, Font.PixelsPerInch, 96);
    if (Abs(X - FDragStart.X) < th) and (Abs(Y - FDragStart.Y) < th) then Exit;
    FDragLive := True;
  end;
  { AutoDrag (VCL's rule): a band's height out of the bar, and the band leaves it as an
    ordinary drag-and-drop of its control. }
  if FAutoDrag and not (csDesigning in ComponentState) then
  begin
    m := FDragBand.Height;
    if (X < -m) or (Y < -m) or (X > ClientWidth + m) or (Y > ClientHeight + m) then
    begin
      c := FDragBand;
      EndBandMove;
      DragBandOut(c);
      Exit;
    end;
  end;
  MoveBandTo(FDragBand, X, Y);
end;

procedure TTyCustomControlBar.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then EndBandMove;
end;

procedure TTyCustomControlBar.CaptureChanged;
begin
  inherited CaptureChanged;
  { The mouse was taken away mid-drag (a dialog, Alt+Tab): the drag is over. }
  if (FDragBand <> nil) and (GetCaptureControl <> Self) then EndBandMove;
end;

procedure TTyCustomControlBar.PaintGrippers(APainter: TTyPainter; const AStyle: TTyStyleSet;
  ABandCount, ABandHeight, AGripperW, ASpacing: Integer);
var
  i: Integer;
  strip: TRect;
begin
  { #477: the strips the grip is hit-tested against, so a gripper is drawn exactly where it is
    grabbed -- one per row before its first band (in the box AlignControls packed into,
    mirrored with it: BandGripRect), or one before every band with BandGrippers. }
  for i := 0 to ControlCount - 1 do
  begin
    strip := BandGripRect(Controls[i]);
    if strip.Right > strip.Left then DrawGripper(APainter, strip, AStyle);
  end;
end;

function TTyCustomControlBar.IsBand(AControl: TControl): Boolean;
begin
  Result := (AControl <> nil) and AControl.Visible;
end;

procedure TTyCustomControlBar.Relayout;
begin
  if csDestroying in ComponentState then Exit;
  Realign;
  Invalidate;
end;

function TTyCustomControlBar.FrameInsetPx: Integer;
var
  S: TTyStyleSet;
begin
  S := CurrentStyle;
  { TyBorderVisible is DrawFrame's own guard -- ask the same question, so "no frame is stroked"
    and "no strip is reserved" cannot disagree. }
  if not TyBorderVisible(S) then Exit(0);
  Result := MulDiv(S.BorderWidth, Font.PixelsPerInch, 96);   // == TTyPainter.Scale at this PPI
  if Result < 0 then Result := 0;
end;

function TTyCustomControlBar.BandContentRect: TRect;
var
  ins: Integer;
begin
  { NOTE ClientRect is LCL's RAW rect -- it is NOT inset by AdjustClientRect, so a control that
    positions children itself has to apply its own inset. That is this function: the frame,
    and BorderWidth as TTyCustomControl.AdjustClientRect insets it (#115). }
  Result := ClientRect;
  ins := FrameInsetPx + BorderInsetPx;
  InflateRect(Result, -ins, -ins);
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

function TTyCustomControlBar.BandIndexOf(AControl: TControl): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to High(FAssignCtl) do
    if FAssignCtl[I] = AControl then Exit(FAssignBand[I]);
end;

// The number of distinct bands currently occupied (derived from the stored assignments).
function TTyCustomControlBar.BandCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FAssignBand) do
    if FAssignBand[I] + 1 > Result then Result := FAssignBand[I] + 1;
end;

procedure TTyCustomControlBar.AlignControls(AControl: TControl; var ARect: TRect);
var
  I, N, bands: Integer;
  list: array of TControl;
  sizes: array of TSize;
  own: array of Integer;
  rects: TTyRectArray;
  spacing, gripW, bandH: Integer;
  ppi: Integer;
  ctl: TControl;
  newH, maxBottom, b: Integer;
  content: TRect;
begin
  // Re-entrancy guard: the trailing Height assignment triggers another AlignControls.
  if FInLayout then Exit;
  FInLayout := True;
  try
    ppi := Font.PixelsPerInch;
    // Scale the logical band metrics to device px (headless PPI=96 -> identity).
    bandH := MulDiv(GetBandHeight, ppi, 96);
    gripW := MulDiv(FGripperWidth, ppi, 96);
    spacing := MulDiv(FBandSpacing, ppi, 96);

    // Collect the visible child controls in child order.
    SetLength(list, ControlCount);
    SetLength(own, ControlCount);
    N := 0;
    FRowsVary := False;
    for I := 0 to ControlCount - 1 do
    begin
      ctl := Controls[I];
      if IsBand(ctl) then
      begin
        { A band that sizes its own height keeps it, and its row grows to it. A TTyToolBar is
          alTop by default and grows to its rows: forced to RowSize it set its rows' height back
          after every pass of the bar, and on a shown form the LCL stopped the pair with
          "ChangeBounds loop detected". Where the bar cannot let it (BandOwnHeight 0), it is
          not aligned at all -- as the LCL's TCoolBand sets Align := alNone. }
        own[N] := BandOwnHeight(ctl);
        if own[N] > 0 then
          FRowsVary := True
        else if ctl.Align in [alTop, alBottom] then
          ctl.Align := alNone;
        list[N] := ctl;
        Inc(N);
      end;
    end;
    SetLength(list, N);
    SetLength(own, N);
    SetLength(sizes, N);
    for I := 0 to N - 1 do
    begin
      sizes[I].cx := list[I].Width;
      sizes[I].cy := list[I].Height;
    end;

    { Pack into the CONTENT box, not the raw client rect: the packer works in a (0,0)-local
      space, so it is handed the content WIDTH and its results are translated by the content
      origin below. Keeping the mirror inside the packer (one reflection, about the content
      width) is what stops a mirrored bar acquiring a one-pixel seam at the frame. }
    content := BandContentRect;
    rects := PackBands(list, sizes, own, content.Right - content.Left, bandH, gripW, spacing);

    // Rebuild the per-child band assignment from the packed rects (band index = the row
    // ordinal, derived from Top / (bandH + spacing)). Keyed by the child control so it
    // survives relayouts and is dropped on free.
    SetLength(FAssignCtl, N);
    SetLength(FAssignBand, N);
    maxBottom := 0;
    for I := 0 to N - 1 do
    begin
      FAssignCtl[I] := list[I];
      { The band ordinal is read off the CONTENT-local Top, which is what the packer returned --
        translating first would make every row index drift by the frame inset. Rows of their
        own height (#477, RowSnap off) are counted instead: a new Top is a new row. }
      if (not FRowSnap) or FRowsVary then
      begin
        if I = 0 then FAssignBand[I] := 0
        else if rects[I].Top > rects[I - 1].Top then FAssignBand[I] := FAssignBand[I - 1] + 1
        else FAssignBand[I] := FAssignBand[I - 1];
      end
      else if (bandH + spacing) > 0 then
        FAssignBand[I] := rects[I].Top div (bandH + spacing)
      else
        FAssignBand[I] := 0;
      { A snapped row is RowSize high at least, even when its one band is a shorter one of its
        own height. }
      b := rects[I].Bottom;
      if FRowSnap and (rects[I].Top + bandH > b) then b := rects[I].Top + bandH;
      if b > maxBottom then maxBottom := b;
      { The packed rect's own height, not bandH: the two are the same across a row, but a
        packer that runs bands DOWN a column (TTyCoolBar.Vertical) hands back each band's
        length there, and bandH made every one of them a band-height long. }
      list[I].SetBounds(rects[I].Left + content.Left, rects[I].Top + content.Top,
                        rects[I].Right - rects[I].Left, rects[I].Bottom - rects[I].Top);
    end;
    bands := BandCount;

    // Grow the bar to fit the bands when top/bottom-docked (like the toolbar auto-grow).
    if (Align in [alTop, alBottom]) and (bands > 0) then
    begin
      { The last row's bottom -- every row RowSize high with RowSnap, its own height without, or
        with a band of its own height on it. }
      if FRowSnap and not FRowsVary then
        newH := bands * bandH + (bands - 1) * spacing
      else
        newH := maxBottom;
      // Breathing room below the last band, plus the frame strip on BOTH edges -- the bands now
      // start at the content top, so the frame has to be paid for twice or the bar would be one
      // inset too short and the bottom stroke would land back under the last band. BorderWidth
      // is paid for on both edges too: the bands start inside it (#115).
      Inc(newH, 2 * spacing + 2 * (FrameInsetPx + BorderInsetPx));
      if Height <> newH then
        Height := newH;   // re-lays via a fresh AlignControls once FInLayout clears
    end;
  finally
    FInLayout := False;
  end;
end;

procedure TTyCustomControlBar.CMBiDiModeChanged(var Message: TLMessage);
var
  r: TRect;
begin
  inherited;
  { The bands have to actually change sides, not merely repaint. Relayout would be the
    idiomatic call and is what every other setter here uses -- but it routes through
    Realign -> AdjustSize, which the LCL DELAYS for a control whose form is not showing, so a
    bar mirrored before it is shown would keep its old child positions until something else
    happened to lay it out. Run the packing directly instead: it is idempotent, FInLayout
    guards the re-entry, and it is the only form of this that is observable at all. }
  r := Rect(0, 0, Width, Height);
  AlignControls(nil, r);
  Invalidate;
end;

procedure TTyCustomControlBar.Notification(AComponent: TComponent; Operation: TOperation);
var
  I, J: Integer;
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent is TControl) then
  begin
    { #477: nor may a freed band be dragged on, or keep a break a new control at its address
      would inherit. }
    SetBreakIn(FBreakCtl, TControl(AComponent), False);
    if FDragBand = AComponent then
    begin
      FDragBand := nil;
      FDragLive := False;
    end;
    // Drop the freed child's band assignment (compact the parallel arrays).
    I := 0;
    while I <= High(FAssignCtl) do
      if FAssignCtl[I] = AComponent then
      begin
        for J := I to High(FAssignCtl) - 1 do
        begin
          FAssignCtl[J] := FAssignCtl[J + 1];
          FAssignBand[J] := FAssignBand[J + 1];
        end;
        SetLength(FAssignCtl, Length(FAssignCtl) - 1);
        SetLength(FAssignBand, Length(FAssignBand) - 1);
      end
      else
        Inc(I);
  end;
end;

{ Draw a band gripper: a couple of vertical dotted rails centred in ABandRect -- the reserved
  gripper column, which the caller has already placed on the band's leading edge (its left, or
  its right on a mirrored bar) -- in the theme's border colour (falls back to text colour).
  Symmetric within the column, so this function has nothing of its own to mirror. }
procedure TTyCustomControlBar.DrawGripper(P: TTyPainter; const ABandRect: TRect;
  const AStyle: TTyStyleSet);
var
  railColor: TTyColor;
  fill: TTyFill;
  gw, cx, railGap, inset, railW, y0, y1: Integer;
begin
  gw := ABandRect.Right - ABandRect.Left;   // = gripper column width (device px)
  if gw <= 0 then Exit;
  if tpBorderColor in AStyle.Present then railColor := AStyle.BorderColor
  else railColor := AStyle.TextColor;
  fill := Default(TTyFill);
  fill.Kind := tfkSolid;
  fill.Color := railColor;

  railW := P.Scale(1); if railW < 1 then railW := 1;
  railGap := P.Scale(3); if railGap < railW + 1 then railGap := railW + 1;
  inset := P.Scale(3);
  y0 := ABandRect.Top + inset;
  y1 := ABandRect.Bottom - inset;
  if y1 <= y0 then Exit;

  // Two rails centred in the gripper column.
  cx := ABandRect.Left + gw div 2 - (railGap div 2);
  P.FillBackground(Rect(cx, y0, cx + railW, y1), fill, 0);
  P.FillBackground(Rect(cx + railGap, y0, cx + railGap + railW, y1), fill, 0);
end;

procedure TTyCustomControlBar.Paint;
var
  P: TTyPainter;
  S: TTyStyleSet;
  ppi, bandH, gripW, spacing, bandTop, I, bands: Integer;
begin
  // Draw the TyPanel frame first (reuses the inherited RenderTo via CurrentStyle).
  inherited Paint;
  // Then overlay a gripper rail per occupied band.
  ppi := Font.PixelsPerInch;
  bandH := MulDiv(GetBandHeight, ppi, 96);
  gripW := MulDiv(FGripperWidth, ppi, 96);
  spacing := MulDiv(FBandSpacing, ppi, 96);
  if (gripW <= 0) or (bandH <= 0) then Exit;
  bands := BandCount;
  if bands <= 0 then Exit;
  P := TTyPainter.Create;
  try
    { Armed for the same reason TTyPanel's pass is: a CoolBar band caption goes out through
      this painter (TTyCoolBar.PaintGrippers), and its taLeftJustify has to mean "the reading
      start". The grippers themselves are marks, not text, and are placed by geometry. }
    P.BeginPaint(Canvas, ClientRect, ppi, IsRightToLeft);
    S := CurrentStyle;
    PaintGrippers(P, S, bands, bandH, gripW, spacing);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

initialization
  RegisterClass(TTyControlBar);
end.
