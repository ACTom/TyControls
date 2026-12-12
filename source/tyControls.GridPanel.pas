unit tyControls.GridPanel;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, Forms,
  tyControls.Painter, tyControls.Controller, tyControls.Base, tyControls.Panel;
type
  { A track (column or row) is sized in one of four ways:
      tgtAbsolute — a fixed logical-px length (Value = the px count).
      tgtPercent  — a percentage (Value = 0..100) of the ORIGINAL total minus spacing.
      tgtStar     — a "star" track: shares the leftover space in PROPORTION to
                    its weight (Value = share count, floored at 1; '*' = 1, '2*' = 2×),
                    the LAST star absorbing the integer-division rounding remainder.
      tgtAuto     — as wide (tall) as the content of its cells ('auto' in ColumnSizes /
                    RowSizes, #472). The panel measures the cells and hands the solver the
                    length in Value, in device px; the solver takes it as it takes an
                    absolute track. Appended last so the ordinals of the other three stay. }
  TTyGridTrackKind = (tgtAbsolute, tgtPercent, tgtStar, tgtAuto);

  TTyGridTrack = record
    Kind: TTyGridTrackKind;
    Value: Integer;   // px for tgtAbsolute / tgtAuto; 0..100 for tgtPercent; share count for tgtStar (>=1)
  end;
  TTyGridTracks = array of TTyGridTrack;

  { Local integer-array alias (tyControls.Types has no shared one; declaring our own
    avoids a hard dependency on the per-unit TTyIntArray in Edit/Memo). }
  TTyGridIntArray = array of Integer;

  { #472. One cell as the span resolver sees it: its slot (Col, Row) and the spans it asks for. }
  TTyGridSpanCell = record
    Col, Row: Integer;
    ColSpan, RowSpan: Integer;
  end;
  TTyGridSpanCells = array of TTyGridSpanCell;

  { What the resolver gives each cell: the spans it really gets, or Covered when its slot lies
    under another cell's span. A cell outside the grid gets neither (Covered False, spans 0). }
  TTyGridPlacement = record
    ColSpan, RowSpan: Integer;
    Covered: Boolean;
  end;
  TTyGridPlacements = array of TTyGridPlacement;

type
  { One cell of a TTyGridPanel. A transparent, windowed container: it paints NOTHING
    (no themed background/border) and only positions + clips + pads its dropped children.
    Col/Row are its grid coordinates (set by the grid, streamed so a loaded form re-seats
    it). Padding insets its content on all sides. Mirrors TTyTabSheet's designer-container
    ControlStyle, but stays VISIBLE (all cells show at once, unlike a tab page).

    Lives in the SAME unit as TTyGridPanel on purpose: the Lazarus designer adds the
    dropped component's unit to the form's uses, but NOT the units of sub-components the
    component auto-creates. A separate unit would make an IDE-dropped grid's auto-generated
    cell fields fail to compile ("Identifier not found TTyGridCell"). Same unit = one uses
    entry covers both. (tyControls.GridCell remains as a thin re-export for older code.) }
  TTyCustomGridCell = class(TTyCustomControl)
  private
    FPadding: Integer;
    FCol: Integer;
    FRow: Integer;
    FColSpan: Integer;
    FRowSpan: Integer;
    FCovered: Boolean;
    FProvisional: Boolean;
    FColSet, FRowSet: Boolean;   // Col / Row were given (by code, the form file or the grid)
    procedure SetPadding(AValue: Integer);
    { #472. Covered changed: show or hide the cell's window (IsControlVisible). }
    procedure SetCovered(AValue: Boolean);
    procedure SetCol(AValue: Integer);
    procedure SetRow(AValue: Integer);
    procedure SetColSpan(AValue: Integer);
    procedure SetRowSpan(AValue: Integer);
  protected
    procedure SetParent(AParent: TWinControl); override;
    procedure Loaded; override;
    function GetStyleTypeKey: string; override;
    procedure AdjustClientRect(var ARect: TRect); override;
    { Split out of Paint so the paint path is drivable with NO window handle (the
      test.bevel / test.card access-subclass pattern) — a cell's whole visual job is
      "show what is behind me", and that is exactly what a headless render can check. }
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    { #472. A covered cell is out of sight at run time: its window is hidden and its controls
      are skipped by Tab (CanFocus asks every parent). Its published Visible is not touched. In
      the designer it stays reachable. }
    function IsControlVisible: Boolean; override;
    { #472. Neither Col nor Row was ever given: the grid seats the cell in its next free slot
      the next time it is laid out. }
    function WaitsForASlot: Boolean;
    { Transient (NON-published, never streamed): True on a cell the owning grid seeded as
      a constructor default. A streamed load discards these once real cells arrive (see
      TTyGridPanel.Loaded); a designer drop / code path keeps them. }
    property Provisional: Boolean read FProvisional write FProvisional;
    { Set by the owning grid; TTyGridCell publishes them so a streamed form re-seats the cell.
      A cell parented to a grid with neither Col nor Row ever given goes to the grid's next free
      slot the next time the grid is laid out (#472) -- not at once, so code that sets Parent
      first and Col / Row next gets the slot it asks for. }
    property Col: Integer read FCol write SetCol;
    property Row: Integer read FRow write SetRow;
    { #472. How many columns / rows the cell covers from its slot, to the right / downwards.
      Below 1 counts as 1; a span past the last track stops there. The cells whose slots it
      covers are Covered: the grid gives them no room, and they keep what they hold, so a
      smaller span brings them back. Where two spans would overlap, the cell that comes first
      in reading order (top row first, left to right) keeps the slots, and the later span
      stops short of them -- across first, then down. }
    property ColSpan: Integer read FColSpan write SetColSpan default 1;
    property RowSpan: Integer read FRowSpan write SetRowSpan default 1;
    { #472. True while another cell's span covers this cell's slot: the grid then gives the
      cell no room (zero size at its slot). Set by the grid's layout, not streamed. }
    property Covered: Boolean read FCovered;
    property Padding: Integer read FPadding write SetPadding default 0;
  end;

  { TTyGridCell publishes TTyCustomGridCell's properties; everything lives in TTyCustomGridCell. }
  TTyGridCell = class(TTyCustomGridCell)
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
    property Col;
    property Row;
    property ColSpan;
    property RowSpan;
    property Padding;
    property Align;
    property Anchors;
  end;

  { TTyGridPanel — a droppable N×M grid of form-owned TTyGridCell containers.

    Descends from TTyCustomPanel (reuses the 'TyPanel' typeKey; NO new .tycss). Setting
    ColumnCount × RowCount materialises that many TTyGridCell child containers, each
    owned by the form and parented to the grid (mirrors TTyPageControl/TTyTabSheet);
    a control dropped into a cell is constrained (alClient) to that cell. Track sizes
    come from the published ColumnSizes/RowSizes strings (empty = all-star / equal),
    solved by the pure TyGridTrackSizes/TyGridTrackOrigins/TyGridCellRect. A cell can
    span several tracks (ColSpan/RowSpan, resolved by TyGridResolveSpans); an 'auto' track
    is as long as the content of its cells (#472). }
  TTyGridCellArray = array of TObject;   // TTyCustomGridCell (see FCells)

  TTyCustomGridPanel = class(TTyCustomPanel)
  private
    { Flat, one cell per (col,row); index = row*Cols+col. Any TTyCustomGridCell: the panel
      makes TTyGridCell, and a third party's cell class registers itself here too (C11-1). }
    FCells: array of TObject;
    FColumnCount: Integer;
    FRowCount: Integer;
    FColumnSizes: string;
    FRowSizes: string;
    FSpacing: Integer;
    FInLayout: Boolean;
    FDestroying: Boolean;
    FHadStreamedCells: Boolean;      // a cell registered while csLoading -> streamed load
    FPlaceQueued: Boolean;           // #472: an async PlaceWaitingCells is queued
    FInLoaded: Boolean;              // #472: inside Loaded, before the streamed cells are seated
    procedure SetColumnCount(AValue: Integer);
    procedure SetRowCount(AValue: Integer);
    procedure SetColumnSizes(const AValue: string);
    procedure SetRowSizes(const AValue: string);
    procedure SetSpacing(AValue: Integer);
    function  GetCell(ACol, ARow: Integer): TObject;   // a TTyCustomGridCell, or nil
    function  CellIndex(ACol, ARow: Integer): Integer;
    procedure EnsureCells;           // create/destroy cells to match Count, preserve in-bounds
    procedure DiscardProvisionalCells;  // free the constructor-seeded default cells
    { #472. FCells as the span resolver sees them, and what it makes of them (parallel to FCells). }
    function  SpanCells: TTyGridSpanCells;
    function  ResolvePlacements: TTyGridPlacements;
    { #472. Seat ACell in the next free slot (reading order); with none free, a row is added
      and the cell takes its first slot. AEnsure False leaves filling and laying out to the
      caller (Loaded seats several cells, then fills once). }
    procedure PlaceInFreeSlot(ACell: TObject; AEnsure: Boolean = True);
    { #472. Whether a cell registered before ACell has the same slot. }
    function  SlotTakenBefore(ACell: TObject): Boolean;
    { #472. The content length of an 'auto' track: the largest preferred width (AColumns) or
      height of the cells that sit in that track alone. }
    function  AutoTrackLength(ATrack: Integer; AColumns: Boolean;
      const APlace: TTyGridPlacements): Integer;
    function  HasAutoTracks: Boolean;
    { The tracks of both axes, solved for AClient in DEVICE px. Spacing and an absolute
      track are logical px ("a fixed logical-px length"); the client rect they are solved
      against is device px, so both are scaled by the panel's PPI first. An 'auto' track is
      measured from its cells, in device px already. ONE solver for the layout and for the
      design-time guides, so the guides are drawn where the cells are. }
    procedure SolveTracks(const AClient: TRect; const APlace: TTyGridPlacements;
      out AColW, ARowH, AColX, ARowY: TTyGridIntArray);
    procedure Relayout;
  protected
    { #472. Called by a cell whose streamed slot is missing or already taken (a pasted cell). }
    procedure CellLoaded(ACell: TObject);
    { #472. Seat every cell that waits for a slot (WaitsForASlot), in the order they came. }
    procedure PlaceWaitingCells;
    procedure AsyncPlaceWaitingCells(AData: PtrInt);
    procedure AlignControls(AControl: TControl; var RemainingClientRect: TRect); override;
    function  GetStyleTypeKey: string; override;
    procedure SetController(AValue: TTyCustomStyleController); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Resize; override;
    procedure Loaded; override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { #472. A control in a cell changed size: an 'auto' track may have to follow. LCL calls a
      parent's AdjustSize when a child's size or preferred size changes. }
    procedure AdjustSize; override;
    { Public so a cell's SetParent -- any TTyCustomGridCell, a third party's included -- can
      self-register. Idempotent. }
    procedure RegisterCell(ACell: TObject);
    procedure UnregisterCell(ACell: TObject; AFree: Boolean);
    function  CellCount: Integer;
    { Test/iteration accessor: the i-th registered cell (registration order), or nil. }
    function  CellAt(AIndex: Integer): TObject;
    { Cell at (col,row), or nil. Cast the result to TTyCustomGridCell in cell-aware code. }
    property  Cells[ACol, ARow: Integer]: TObject read GetCell;
    property ColumnCount: Integer read FColumnCount write SetColumnCount default 2;
    property RowCount: Integer read FRowCount write SetRowCount default 2;
    property ColumnSizes: string read FColumnSizes write SetColumnSizes;
    property RowSizes: string read FRowSizes write SetRowSizes;
    property Spacing: Integer read FSpacing write SetSpacing default 4;
  end;

  { TTyGridPanel publishes TTyCustomGridPanel's properties; everything lives in TTyCustomGridPanel. }
  TTyGridPanel = class(TTyCustomGridPanel)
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
    property ColumnCount;
    property RowCount;
    property ColumnSizes;
    property RowSizes;
    property Spacing;
  end;

{ --- Pure, headless-tested grid math --------------------------------------------- }

{ Resolve a line of tracks to concrete pixel lengths along one axis.

  ATotal   — the full axis length available (the client width or height).
  ASpacing — the gutter counted BETWEEN adjacent tracks: (n-1) gutters are subtracted
             from the available length before the tracks are sized (n = track count).
             Negative clamps to 0.
  ATracks  — the track sizing descriptors.

  Order of resolution (matching WPF/CSS grid semantics):
    1) tgtAbsolute tracks take their Value px.
    2) tgtPercent tracks take round(Value/100 * usable), where `usable` is the axis
       length minus the gutters (the ORIGINAL usable, NOT reduced by the absolute tracks).
    3) the leftover (usable minus absolute minus percent, floored at 0) is split among the
       tgtStar tracks IN PROPORTION to their weight (Value, floored at 1); the LAST star
       track absorbs the integer-division remainder.

  Over-subscription (absolutes + percents exceed usable) never yields a negative track and
  never yields a negative star pool: individual lengths are clamped to >= 0. Returns an
  array of length Length(ATracks); an empty track list returns an empty array. }
function TyGridTrackSizes(ATotal, ASpacing: Integer; const ATracks: TTyGridTracks): TTyGridIntArray;

{ The union rectangle of the cells a child spans, in the SAME coordinate space as the
  passed line origins/lengths.

  AColX/AColW — per-column left origin and width (parallel arrays; length = column count).
  ARowY/ARowH — per-row top origin and height.
  ACol/ARow   — the top-left cell of the span.
  AColSpan/ARowSpan — how many columns/rows the child covers (values < 1 treated as 1).

  The span is CLAMPED to the grid (a span running off the right/bottom edge stops at the
  last track). An out-of-range ACol or ARow (or empty track lists) yields an EMPTY rect
  (Rect(0,0,0,0)). }
function TyGridCellRect(const AColX, AColW, ARowY, ARowH: TTyGridIntArray;
  ACol, ARow, AColSpan, ARowSpan: Integer): TRect;

{ Line origins (the left/top of each track) from a resolved length array + the gutter
  spacing: origin[0] = 0, origin[i] = origin[i-1] + length[i-1] + spacing. Exposed so the
  control (and tests) can turn TyGridTrackSizes output into per-track positions. }
function TyGridTrackOrigins(const ALengths: TTyGridIntArray; ASpacing: Integer): TTyGridIntArray;

{ Parse a designer track-template string into tracks. Comma-separated tokens:
  'N*' or '*' = star (N shares, default 1); 'N%' = percent; 'auto' (any case) = size to
  content (Value 0, measured by the panel); 'N' = absolute px.
  An EMPTY string yields ADefaultCount all-star tracks (equal distribution). }
function TyParseGridTracks(const ASpec: string; ADefaultCount: Integer): TTyGridTracks;

{ #472. Which slots each cell really covers, for an AColCount x ARowCount grid. The result is
  parallel to ACells.

  Cells are taken in reading order of their slots (top row first, left to right; cells that
  share a slot in array order). A cell whose slot an EARLIER cell's span already covers is
  Covered (spans 0). Any other cell in the grid gets its span clipped to the grid, and then
  stopped short of slots an earlier cell holds: across first (the columns its own row has
  free), then down (the rows whose whole width is free). Two cells given the SAME slot do not
  cover each other -- both are laid out there, as before spans existed. A cell outside the
  grid gets spans 0 and is not Covered. Spans below 1 count as 1. }
function TyGridResolveSpans(const ACells: TTyGridSpanCells;
  AColCount, ARowCount: Integer): TTyGridPlacements;

{ #472. The first slot in reading order that no cell holds and no span covers. False (and
  -1, -1) when the grid is full. }
function TyGridNextFreeSlot(const ACells: TTyGridSpanCells; AColCount, ARowCount: Integer;
  out ACol, ARow: Integer): Boolean;

implementation

{ --- Pure functions -------------------------------------------------------------- }

function TyGridTrackSizes(ATotal, ASpacing: Integer; const ATracks: TTyGridTracks): TTyGridIntArray;
var
  i, n, usable, gutters, used, starWeight, starLast: Integer;
  pool, w, given: Integer;
begin
  Result := nil;
  n := Length(ATracks);
  SetLength(Result, n);
  if n = 0 then Exit;
  if ASpacing < 0 then ASpacing := 0;

  // Usable axis length after removing the (n-1) gutters between tracks. Floored at 0.
  gutters := (n - 1) * ASpacing;
  usable := ATotal - gutters;
  if usable < 0 then usable := 0;

  // Pass 1 + 2: absolute then percent (both measured against the ORIGINAL usable).
  used := 0;
  starWeight := 0;
  starLast := -1;
  for i := 0 to n - 1 do
  begin
    case ATracks[i].Kind of
      tgtAbsolute, tgtAuto:   // an auto track arrives measured: a length like an absolute one
        begin
          Result[i] := ATracks[i].Value;
          if Result[i] < 0 then Result[i] := 0;
          Inc(used, Result[i]);
        end;
      tgtPercent:
        begin
          // round(Value% of usable). Value clamped to [0,100].
          if ATracks[i].Value <= 0 then
            Result[i] := 0
          else if ATracks[i].Value >= 100 then
            Result[i] := usable
          else
            Result[i] := (ATracks[i].Value * usable + 50) div 100;
          if Result[i] < 0 then Result[i] := 0;
          Inc(used, Result[i]);
        end;
      tgtStar:
        begin
          Result[i] := 0;   // filled in pass 3
          // Weighted share: 'N*' has Value=N shares; '*' (Value 0/1) counts as one.
          w := ATracks[i].Value;
          if w < 1 then w := 1;
          Inc(starWeight, w);
          starLast := i;
        end;
    end;
  end;

  // Pass 3: split the leftover among the star tracks IN PROPORTION to their weight;
  // the last star absorbs the integer-division remainder so the sum is exact.
  pool := usable - used;
  if pool < 0 then pool := 0;
  if starWeight > 0 then
  begin
    given := 0;
    for i := 0 to n - 1 do
      if ATracks[i].Kind = tgtStar then
      begin
        if i = starLast then
          Result[i] := pool - given   // absorb the rounding remainder
        else
        begin
          w := ATracks[i].Value;
          if w < 1 then w := 1;
          // Int64 intermediate: a pathological ColumnSizes weight (e.g. '200000*') on a
          // wide axis would overflow a 32-bit multiply. The result itself fits in Integer.
          Result[i] := Integer((Int64(pool) * w) div starWeight);
          Inc(given, Result[i]);
        end;
        if Result[i] < 0 then Result[i] := 0;
      end;
  end;
end;

function TyGridTrackOrigins(const ALengths: TTyGridIntArray; ASpacing: Integer): TTyGridIntArray;
var
  i, n, x: Integer;
begin
  Result := nil;
  n := Length(ALengths);
  SetLength(Result, n);
  if n = 0 then Exit;
  if ASpacing < 0 then ASpacing := 0;
  x := 0;
  for i := 0 to n - 1 do
  begin
    Result[i] := x;
    Inc(x, ALengths[i] + ASpacing);
  end;
end;

function TyParseGridTracks(const ASpec: string; ADefaultCount: Integer): TTyGridTracks;
var
  parts: TStringList;
  i, v, e: Integer;
  tok: string;
begin
  Result := nil;
  if Trim(ASpec) = '' then
  begin
    if ADefaultCount < 0 then ADefaultCount := 0;
    SetLength(Result, ADefaultCount);
    for i := 0 to ADefaultCount - 1 do
    begin
      Result[i].Kind := tgtStar;
      Result[i].Value := 1;
    end;
    Exit;
  end;
  parts := TStringList.Create;
  try
    parts.Delimiter := ',';
    parts.StrictDelimiter := True;
    parts.DelimitedText := ASpec;
    SetLength(Result, parts.Count);
    for i := 0 to parts.Count - 1 do
    begin
      tok := Trim(parts[i]);
      if (tok <> '') and (tok[Length(tok)] = '*') then
      begin
        Result[i].Kind := tgtStar;
        Val(Copy(tok, 1, Length(tok) - 1), v, e);
        if (e <> 0) or (v < 1) then v := 1;   // '*' alone -> 1 share
        Result[i].Value := v;
      end
      else if (tok <> '') and (tok[Length(tok)] = '%') then
      begin
        Result[i].Kind := tgtPercent;
        Val(Copy(tok, 1, Length(tok) - 1), v, e);
        if e <> 0 then v := 0;
        Result[i].Value := v;
      end
      else if SameText(tok, 'auto') then
      begin
        Result[i].Kind := tgtAuto;   // #472: measured by the panel
        Result[i].Value := 0;
      end
      else
      begin
        Result[i].Kind := tgtAbsolute;
        Val(tok, v, e);
        if e <> 0 then v := 0;
        Result[i].Value := v;
      end;
    end;
  finally
    parts.Free;
  end;
end;

function TyGridCellRect(const AColX, AColW, ARowY, ARowH: TTyGridIntArray;
  ACol, ARow, AColSpan, ARowSpan: Integer): TRect;
var
  nc, nr, lastCol, lastRow: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  nc := Length(AColX);
  nr := Length(ARowY);
  // Guard mismatched parallel arrays too (defensive): use the shorter of X/W and Y/H.
  if Length(AColW) < nc then nc := Length(AColW);
  if Length(ARowH) < nr then nr := Length(ARowH);
  if (nc = 0) or (nr = 0) then Exit;
  // Out-of-range top-left cell -> empty rect.
  if (ACol < 0) or (ACol >= nc) or (ARow < 0) or (ARow >= nr) then Exit;

  if AColSpan < 1 then AColSpan := 1;
  if ARowSpan < 1 then ARowSpan := 1;

  // Clamp the span to the last in-range track.
  lastCol := ACol + AColSpan - 1;
  if lastCol >= nc then lastCol := nc - 1;
  lastRow := ARow + ARowSpan - 1;
  if lastRow >= nr then lastRow := nr - 1;

  Result.Left := AColX[ACol];
  Result.Top := ARowY[ARow];
  Result.Right := AColX[lastCol] + AColW[lastCol];
  Result.Bottom := ARowY[lastRow] + ARowH[lastRow];
end;

{ The resolver proper. AOwner gets, per slot (Row * AColCount + Col), the index of the cell that
  holds it, -1 when no cell does. }
function ResolveSpansAndSlots(const ACells: TTyGridSpanCells; AColCount, ARowCount: Integer;
  out AOwner: TTyGridIntArray): TTyGridPlacements;
var
  n, i, j, k, idx, c, r, cs, rs, gotC, gotR, rr, cc: Integer;
  order: TTyGridIntArray;
  ok: Boolean;

  function Before(A, B: Integer): Boolean;
  begin
    Result := (ACells[A].Row < ACells[B].Row)
      or ((ACells[A].Row = ACells[B].Row) and (ACells[A].Col < ACells[B].Col));
  end;

  { A slot is free for cell ACell when nobody holds it, or the holder has ACell's own slot
    (two cells given one slot share it, as they did before spans). }
  function FreeFor(ASlotCol, ASlotRow, ACell: Integer): Boolean;
  var o: Integer;
  begin
    o := AOwner[ASlotRow * AColCount + ASlotCol];
    Result := (o < 0)
      or ((ACells[o].Col = ACells[ACell].Col) and (ACells[o].Row = ACells[ACell].Row));
  end;

begin
  Result := nil;
  AOwner := nil;
  n := Length(ACells);
  SetLength(Result, n);
  for i := 0 to n - 1 do
  begin
    Result[i].ColSpan := 0;
    Result[i].RowSpan := 0;
    Result[i].Covered := False;
  end;
  if (AColCount < 1) or (ARowCount < 1) then Exit;
  SetLength(AOwner, AColCount * ARowCount);
  for k := 0 to High(AOwner) do AOwner[k] := -1;
  if n = 0 then Exit;

  { Reading order of the slots; cells sharing a slot keep their array order (stable). }
  SetLength(order, n);
  for i := 0 to n - 1 do order[i] := i;
  for i := 1 to n - 1 do
  begin
    k := order[i];
    j := i - 1;
    while (j >= 0) and Before(k, order[j]) do
    begin
      order[j + 1] := order[j];
      Dec(j);
    end;
    order[j + 1] := k;
  end;

  for i := 0 to n - 1 do
  begin
    idx := order[i];
    c := ACells[idx].Col;
    r := ACells[idx].Row;
    if (c < 0) or (c >= AColCount) or (r < 0) or (r >= ARowCount) then Continue;
    if not FreeFor(c, r, idx) then
    begin
      Result[idx].Covered := True;   // an earlier span lies over this cell's slot
      Continue;
    end;
    cs := ACells[idx].ColSpan;
    rs := ACells[idx].RowSpan;
    if cs < 1 then cs := 1;
    if rs < 1 then rs := 1;
    if cs > AColCount - c then cs := AColCount - c;
    if rs > ARowCount - r then rs := ARowCount - r;
    { Across first: the columns of the cell's own row that are free... }
    gotC := 1;
    while (gotC < cs) and FreeFor(c + gotC, r, idx) do Inc(gotC);
    { ...then down: the rows whose whole width is free. }
    gotR := 1;
    while gotR < rs do
    begin
      ok := True;
      for cc := c to c + gotC - 1 do
        if not FreeFor(cc, r + gotR, idx) then
        begin
          ok := False;
          Break;
        end;
      if not ok then Break;
      Inc(gotR);
    end;
    Result[idx].ColSpan := gotC;
    Result[idx].RowSpan := gotR;
    for rr := r to r + gotR - 1 do
      for cc := c to c + gotC - 1 do
        if AOwner[rr * AColCount + cc] < 0 then
          AOwner[rr * AColCount + cc] := idx;
  end;
end;

function TyGridResolveSpans(const ACells: TTyGridSpanCells;
  AColCount, ARowCount: Integer): TTyGridPlacements;
var
  slots: TTyGridIntArray;
begin
  Result := ResolveSpansAndSlots(ACells, AColCount, ARowCount, slots);
end;

function TyGridNextFreeSlot(const ACells: TTyGridSpanCells; AColCount, ARowCount: Integer;
  out ACol, ARow: Integer): Boolean;
var
  slots: TTyGridIntArray;
  c, r: Integer;
begin
  ACol := -1;
  ARow := -1;
  Result := False;
  ResolveSpansAndSlots(ACells, AColCount, ARowCount, slots);
  for r := 0 to ARowCount - 1 do
    for c := 0 to AColCount - 1 do
      if slots[r * AColCount + c] < 0 then
      begin
        ACol := c;
        ARow := r;
        Exit(True);
      end;
end;

{ TTyCustomGridPanel }

constructor TTyCustomGridPanel.Create(AOwner: TComponent);
var i: Integer;
begin
  inherited Create(AOwner);
  { The cells tile the client, so an inherited caption only showed in the gaps between them --
    a new grid panel acquired its own Name there (#116). An .lfm that stores a Caption keeps it. }
  ControlStyle := ControlStyle - [csSetCaption];
  FColumnCount := 2;
  FRowCount := 2;
  FSpacing := 4;
  Width := 200;
  Height := 150;
  { Seed the default 2x2 UNCONDITIONALLY and tag the cells provisional. FPC's TReader
    sets csLoading only AFTER Create returns (reader.inc: Create at ~952, csLoading at
    ~959), so a `if not csLoading` guard here is a no-op during streaming — a streamed
    grid would seed a default AND take the streamed cells (double-create). Instead we
    always seed, then Loaded discards these provisional cells if real cells streamed in;
    a designer palette-drop / code path keeps them. }
  EnsureCells;
  for i := 0 to High(FCells) do
    TTyCustomGridCell(FCells[i]).Provisional := True;
end;

destructor TTyCustomGridPanel.Destroy;
begin
  FDestroying := True;
  Application.RemoveAsyncCalls(Self);
  inherited Destroy;                // cells owned by the form (or Self) freed normally
end;

function TTyCustomGridPanel.GetStyleTypeKey: string;
begin
  { Its OWN key, deliberately left undefined by the shipped themes. The grid is a LAYOUT host:
    with no themed background, DrawFrame's TyFillParentBg makes it take the parent's colour, so
    the gutters between cells read as transparent instead of punching a white panel through
    whatever the grid sits on. A theme that WANTS a visible grid surface can define
    `TyGridPanel { background: ...; border: ... }` and gets it. (Borrowing 'TyPanel' — as this
    did — both forced the panel surface AND left the grid unreachable from the theme layer.) }
  Result := 'TyGridPanel';
end;

procedure TTyCustomGridPanel.SetController(AValue: TTyCustomStyleController);
var i: Integer;
begin
  inherited SetController(AValue);
  { Re-propagate to existing cells (mirrors TTyPageControl.SetController). }
  for i := 0 to High(FCells) do
    if FCells[i] <> nil then
      TTyCustomGridCell(FCells[i]).Controller := AValue;
end;

function TTyCustomGridPanel.CellIndex(ACol, ARow: Integer): Integer;
var i: Integer; c: TTyCustomGridCell;
begin
  Result := -1;
  for i := 0 to High(FCells) do
  begin
    c := TTyCustomGridCell(FCells[i]);
    if (c <> nil) and (c.Col = ACol) and (c.Row = ARow) then Exit(i);
  end;
end;

function TTyCustomGridPanel.GetCell(ACol, ARow: Integer): TObject;
var idx: Integer;
begin
  idx := CellIndex(ACol, ARow);
  if idx >= 0 then Result := FCells[idx] else Result := nil;
end;

function TTyCustomGridPanel.CellCount: Integer;
begin
  Result := Length(FCells);
end;

function TTyCustomGridPanel.CellAt(AIndex: Integer): TObject;
begin
  if (AIndex >= 0) and (AIndex <= High(FCells)) then Result := FCells[AIndex]
  else Result := nil;
end;

procedure TTyCustomGridPanel.RegisterCell(ACell: TObject);
var i: Integer;
begin
  for i := 0 to High(FCells) do
    if FCells[i] = ACell then Exit;         // idempotent
  SetLength(FCells, Length(FCells) + 1);
  FCells[High(FCells)] := ACell;
  TTyCustomGridCell(ACell).Controller := Self.Controller;
  { A cell registering while the GRID is csLoading is a STREAMED cell — the
    constructor's provisional seed registers with csLoading clear. Note it so Loaded
    can drop the provisional defaults in favour of the streamed cells. }
  if csLoading in ComponentState then
    FHadStreamedCells := True;
  if not (csLoading in ComponentState) then
  begin
    Relayout;
    { #472: a cell given no slot takes the next free one -- but not now. Code that sets Parent
      first and Col / Row right after would have had a slot chosen for it, and a full grid a row
      added, that it never asked for. The cell waits for the grid's next layout (AdjustSize,
      AlignControls), and a shown grid has one queued. A cell being read asks for itself once
      it is loaded (CellLoaded). }
    if TTyCustomGridCell(ACell).WaitsForASlot and HandleAllocated and not FPlaceQueued
       and not (csLoading in TComponent(ACell).ComponentState) then
    begin
      FPlaceQueued := True;
      Application.QueueAsyncCall(@AsyncPlaceWaitingCells, 0);
    end;
  end;
end;

procedure TTyCustomGridPanel.PlaceWaitingCells;
var
  i: Integer;
  any: Boolean;
  c: TTyCustomGridCell;
begin
  if FInLoaded or FInLayout or ([csLoading, csDestroying] * ComponentState <> []) then Exit;
  any := False;
  i := 0;
  while i <= High(FCells) do
  begin
    c := TTyCustomGridCell(FCells[i]);
    if (c <> nil) and c.WaitsForASlot and not (csLoading in c.ComponentState) then
    begin
      PlaceInFreeSlot(c, False);
      any := True;
    end;
    Inc(i);
  end;
  if any then EnsureCells;
end;

procedure TTyCustomGridPanel.AsyncPlaceWaitingCells(AData: PtrInt);
begin
  FPlaceQueued := False;
  PlaceWaitingCells;
end;

procedure TTyCustomGridPanel.AlignControls(AControl: TControl; var RemainingClientRect: TRect);
begin
  inherited AlignControls(AControl, RemainingClientRect);
  PlaceWaitingCells;
end;

function TTyCustomGridPanel.SpanCells: TTyGridSpanCells;
var
  i: Integer;
  c: TTyCustomGridCell;
begin
  Result := nil;
  SetLength(Result, Length(FCells));
  for i := 0 to High(FCells) do
  begin
    c := TTyCustomGridCell(FCells[i]);
    if c = nil then
    begin
      Result[i].Col := -1;
      Result[i].Row := -1;
      Result[i].ColSpan := 1;
      Result[i].RowSpan := 1;
      Continue;
    end;
    Result[i].Col := c.Col;
    Result[i].Row := c.Row;
    Result[i].ColSpan := c.ColSpan;
    Result[i].RowSpan := c.RowSpan;
  end;
end;

function TTyCustomGridPanel.ResolvePlacements: TTyGridPlacements;
begin
  Result := TyGridResolveSpans(SpanCells, FColumnCount, FRowCount);
end;

function TTyCustomGridPanel.SlotTakenBefore(ACell: TObject): Boolean;
var
  i: Integer;
  me, c: TTyCustomGridCell;
begin
  Result := False;
  me := TTyCustomGridCell(ACell);
  for i := 0 to High(FCells) do
  begin
    if FCells[i] = ACell then Exit;
    c := TTyCustomGridCell(FCells[i]);
    if (c <> nil) and (c.Col = me.Col) and (c.Row = me.Row) then Exit(True);
  end;
end;

procedure TTyCustomGridPanel.PlaceInFreeSlot(ACell: TObject; AEnsure: Boolean);
var
  spans: TTyGridSpanCells;
  i, col, row: Integer;
  cell: TTyCustomGridCell;
begin
  cell := TTyCustomGridCell(ACell);
  { The free slots are judged without this cell: its own Col/Row are being replaced. }
  spans := SpanCells;
  for i := 0 to High(FCells) do
    if FCells[i] = ACell then
    begin
      spans[i].Col := -1;
      spans[i].Row := -1;
    end;
  if not TyGridNextFreeSlot(spans, FColumnCount, FRowCount, col, row) then
  begin
    { Full: a new row, as VCL's TGridPanel adds one (its default ExpandStyle). The rest of the
      row is filled by EnsureCells. }
    col := 0;
    row := FRowCount;
    Inc(FRowCount);
  end;
  { Field writes: the setters would lay out a cell that is half placed. }
  cell.FCol := col;
  cell.FRow := row;
  cell.FColSet := True;
  cell.FRowSet := True;
  if AEnsure then
    EnsureCells;   // fills a row just added, and lays out
end;

procedure TTyCustomGridPanel.CellLoaded(ACell: TObject);
var
  cell: TTyCustomGridCell;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;   // Loaded places them
  cell := TTyCustomGridCell(ACell);
  if (cell.Col < 0) or (cell.Row < 0) or SlotTakenBefore(ACell) then
    PlaceInFreeSlot(ACell)
  else
    EnsureCells;   // a span read with the cell may cover or free slots
end;

procedure TTyCustomGridPanel.UnregisterCell(ACell: TObject; AFree: Boolean);
var idx, j: Integer;
begin
  idx := -1;
  for j := 0 to High(FCells) do
    if FCells[j] = ACell then begin idx := j; Break; end;
  if idx < 0 then Exit;
  for j := idx to High(FCells) - 1 do FCells[j] := FCells[j + 1];
  SetLength(FCells, Length(FCells) - 1);
  if AFree and (ACell <> nil) then TTyCustomGridCell(ACell).Free;
  if not (csDestroying in ComponentState) then Relayout;
end;

procedure TTyCustomGridPanel.DiscardProvisionalCells;
var i: Integer; cell: TTyCustomGridCell;
begin
  i := 0;
  while i <= High(FCells) do
  begin
    cell := TTyCustomGridCell(FCells[i]);
    if (cell <> nil) and cell.Provisional then
      UnregisterCell(cell, True)   // frees + shrinks FCells; do not Inc(i)
    else
      Inc(i);
  end;
end;

procedure TTyCustomGridPanel.EnsureCells;
var
  col, row: Integer;
  cell: TTyCustomGridCell;
  cellOwner: TComponent;
  i: Integer;
  wanted: TTyCustomGridCell;
  slots: TTyGridIntArray;
begin
  if csLoading in ComponentState then Exit;   // Loaded reconciles instead
  if Owner <> nil then cellOwner := Owner else cellOwner := Self;
  // 1) create a cell for every slot in bounds that no cell holds and no span covers (#472:
  //    a covered slot gets none; its cell comes, or comes back, when the span shrinks)
  ResolveSpansAndSlots(SpanCells, FColumnCount, FRowCount, slots);
  for row := 0 to FRowCount - 1 do
    for col := 0 to FColumnCount - 1 do
    begin
      if slots[row * FColumnCount + col] >= 0 then Continue;
      wanted := TTyCustomGridCell(GetCell(col, row));
      if wanted = nil then
      begin
        cell := TTyGridCell.Create(cellOwner);
        cell.Col := col;
        cell.Row := row;
        cell.Parent := Self;                   // SetParent -> RegisterCell
      end;
    end;
  // 2) free cells now out of bounds (col>=ColumnCount or row>=RowCount). #174: what a cell held
  //    moves to the nearest cell left -- freed with the cell, the controls lost their Parent and
  //    vanished from the form.
  i := 0;
  while i <= High(FCells) do
  begin
    cell := TTyCustomGridCell(FCells[i]);
    { The next layout will seat an unassigned cell. Rebuilding the grid before then
      (for example, when its span changes) must keep that cell alive. }
    if (cell = nil) or (not cell.WaitsForASlot and
       ((cell.Col >= FColumnCount) or (cell.Row >= FRowCount)
       or (cell.Col < 0) or (cell.Row < 0))) then
    begin
      if cell <> nil then
      begin
        col := cell.Col;
        row := cell.Row;
        if col > FColumnCount - 1 then col := FColumnCount - 1;
        if row > FRowCount - 1 then row := FRowCount - 1;
        if col < 0 then col := 0;
        if row < 0 then row := 0;
        { #472: the cell that HOLDS that slot -- under a span it is the spanning cell, not the
          covered one, which would show nothing it was given. }
        ResolveSpansAndSlots(SpanCells, FColumnCount, FRowCount, slots);
        if slots[row * FColumnCount + col] >= 0 then
          wanted := TTyCustomGridCell(FCells[slots[row * FColumnCount + col]])
        else
          wanted := TTyCustomGridCell(GetCell(col, row));
        if (wanted <> nil) and (wanted <> cell) then
          while cell.ControlCount > 0 do
            cell.Controls[cell.ControlCount - 1].Parent := wanted;
      end;
      UnregisterCell(cell, True)               // shrinks FCells; do not Inc(i)
    end
    else
      Inc(i);
  end;
  Relayout;
end;

procedure TTyCustomGridPanel.SetColumnCount(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FColumnCount = AValue then Exit;
  FColumnCount := AValue;
  EnsureCells;
end;

procedure TTyCustomGridPanel.SetRowCount(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FRowCount = AValue then Exit;
  FRowCount := AValue;
  EnsureCells;
end;

procedure TTyCustomGridPanel.SetColumnSizes(const AValue: string);
begin
  if FColumnSizes = AValue then Exit;
  FColumnSizes := AValue;
  Relayout;
end;

procedure TTyCustomGridPanel.SetRowSizes(const AValue: string);
begin
  if FRowSizes = AValue then Exit;
  FRowSizes := AValue;
  Relayout;
end;

procedure TTyCustomGridPanel.SetSpacing(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FSpacing = AValue then Exit;
  FSpacing := AValue;
  Relayout;
end;

procedure TTyCustomGridPanel.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if FDestroying then Exit;
  if (Operation = opRemove) and (AComponent is TTyCustomGridCell) then
    UnregisterCell(AComponent, False);        // LCL already freeing it
end;

procedure TTyCustomGridPanel.Resize;
begin
  inherited Resize;
  Relayout;
end;

procedure TTyCustomGridPanel.Loaded;
var
  i: Integer;
begin
  { LCL may lay the grid out inside inherited Loaded (AdjustSize), when the provisional cells
    still fill every slot: the streamed cells with no slot would each get a row of their own.
    They are seated below, once the provisional ones are gone. }
  FInLoaded := True;   // also while the provisional cells are freed (each frees a slot)
  try
    inherited Loaded;
    { Cells self-registered via SetParent during streaming; FCells now holds the streamed
      cells PLUS the provisional 2x2 the constructor seeded. If real cells streamed in,
      drop the provisional ones (they were only a placeholder); then reconcile against
      ColumnCount/RowCount (covers a hand-edited .lfm with no cells, where the provisional
      defaults are kept and grown/shrunk to match). }
    if FHadStreamedCells then
      DiscardProvisionalCells;
    { #472: a streamed cell with no slot (a hand-written form) takes the next free one, in the
      order the cells were read -- before EnsureCells, which drops a cell outside the grid. }
    for i := 0 to High(FCells) do
      if (FCells[i] <> nil) and ((TTyCustomGridCell(FCells[i]).Col < 0)
         or (TTyCustomGridCell(FCells[i]).Row < 0)) then
        PlaceInFreeSlot(FCells[i], False);
  finally
    FInLoaded := False;
  end;
  EnsureCells;
end;

procedure FitTracks(var ATracks: TTyGridTracks; ACount: Integer);
var
  i, n: Integer;
begin
  if ACount < 0 then ACount := 0;
  n := Length(ATracks);
  SetLength(ATracks, ACount);
  for i := n to ACount - 1 do
  begin
    ATracks[i].Kind := tgtStar;
    ATracks[i].Value := 1;
  end;
end;

function TTyCustomGridPanel.HasAutoTracks: Boolean;
var
  i: Integer;
  t: TTyGridTracks;
begin
  Result := False;
  t := TyParseGridTracks(FColumnSizes, 0);
  for i := 0 to High(t) do
    if (i < FColumnCount) and (t[i].Kind = tgtAuto) then Exit(True);
  t := TyParseGridTracks(FRowSizes, 0);
  for i := 0 to High(t) do
    if (i < FRowCount) and (t[i].Kind = tgtAuto) then Exit(True);
end;

function TTyCustomGridPanel.AutoTrackLength(ATrack: Integer; AColumns: Boolean;
  const APlace: TTyGridPlacements): Integer;
var
  i, w, h, len: Integer;
  cell: TTyCustomGridCell;
begin
  Result := 0;
  for i := 0 to High(FCells) do
  begin
    if i > High(APlace) then Break;
    cell := TTyCustomGridCell(FCells[i]);
    if (cell = nil) or APlace[i].Covered then Continue;
    { Only a cell that sits in this track ALONE says how long it is: a cell spanning several
      tracks is given what they add up to, as VCL's TGridPanel leaves its spanning controls out
      of an auto column. }
    if AColumns then
    begin
      if (cell.Col <> ATrack) or (APlace[i].ColSpan <> 1) then Continue;
    end
    else if (cell.Row <> ATrack) or (APlace[i].RowSpan <> 1) then Continue;
    if not cell.Visible and not (csDesigning in ComponentState) then Continue;
    { LCL's own idea of what the cell's content needs: its children, aligned or placed, plus
      the cell's padding. Raw, so an empty cell asks for nothing; the cell's Constraints then
      give a floor or a ceiling. }
    w := 0;
    h := 0;
    cell.GetPreferredSize(w, h, True, True);
    if w < 0 then w := 0;
    if h < 0 then h := 0;
    if AColumns then
      len := cell.Constraints.MinMaxWidth(w)
    else
      len := cell.Constraints.MinMaxHeight(h);
    if len > Result then Result := len;
  end;
end;

procedure TTyCustomGridPanel.SolveTracks(const AClient: TRect; const APlace: TTyGridPlacements;
  out AColW, ARowH, AColX, ARowY: TTyGridIntArray);
var
  cols, rows: TTyGridTracks;
  ppi, spacingPx, i: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  cols := TyParseGridTracks(FColumnSizes, FColumnCount);
  rows := TyParseGridTracks(FRowSizes, FRowCount);
  { #174: one track per column and per row -- a list longer than the count is cut to it, and a
    shorter one is filled with equal shares, as no list at all is. Left as they were, the cells
    past a short list were never placed. }
  FitTracks(cols, FColumnCount);
  FitTracks(rows, FRowCount);
  { Only the ABSOLUTE tracks carry a length; a percentage and a star share are ratios of
    whatever the client is, and the client is device px already. An auto track (#472) is
    measured from its cells, which are device px too. }
  for i := 0 to High(cols) do
    if cols[i].Kind = tgtAbsolute then cols[i].Value := MulDiv(cols[i].Value, ppi, 96)
    else if cols[i].Kind = tgtAuto then cols[i].Value := AutoTrackLength(i, True, APlace);
  for i := 0 to High(rows) do
    if rows[i].Kind = tgtAbsolute then rows[i].Value := MulDiv(rows[i].Value, ppi, 96)
    else if rows[i].Kind = tgtAuto then rows[i].Value := AutoTrackLength(i, False, APlace);
  spacingPx := MulDiv(FSpacing, ppi, 96);
  AColW := TyGridTrackSizes(AClient.Right - AClient.Left, spacingPx, cols);
  ARowH := TyGridTrackSizes(AClient.Bottom - AClient.Top, spacingPx, rows);
  AColX := TyGridTrackOrigins(AColW, spacingPx);
  ARowY := TyGridTrackOrigins(ARowH, spacingPx);
end;

procedure TTyCustomGridPanel.Relayout;
var
  cr: TRect;
  colW, rowH, colX, rowY: TTyGridIntArray;
  i: Integer;
  cell: TTyCustomGridCell;
  cellR: TRect;
  place: TTyGridPlacements;
begin
  if csDestroying in ComponentState then Exit;
  if csLoading in ComponentState then Exit;
  if FInLayout then Exit;
  FInLayout := True;
  try
    cr := ClientRect;
    AdjustClientRect(cr);   // the BorderWidth band stays clear of the cells (#115)
    place := ResolvePlacements;
    SolveTracks(cr, place, colW, rowH, colX, rowY);
    for i := 0 to High(FCells) do
    begin
      cell := TTyCustomGridCell(FCells[i]);
      if cell = nil then Continue;
      cell.SetCovered(place[i].Covered);
      if (cell.Col < 0) or (cell.Col >= Length(colW)) then Continue;
      if (cell.Row < 0) or (cell.Row >= Length(rowH)) then Continue;
      if place[i].Covered then
      begin
        { #472: under another cell's span. No room, at its own slot: it keeps what it holds,
          out of sight, until the span shrinks. }
        cellR := TyGridCellRect(colX, colW, rowY, rowH, cell.Col, cell.Row, 1, 1);
        OffsetRect(cellR, cr.Left, cr.Top);
        cell.SetBounds(cellR.Left, cellR.Top, 0, 0);
        Continue;
      end;
      cellR := TyGridCellRect(colX, colW, rowY, rowH, cell.Col, cell.Row,
        place[i].ColSpan, place[i].RowSpan);
      OffsetRect(cellR, cr.Left, cr.Top);
      cell.SetBounds(cellR.Left, cellR.Top,
        cellR.Right - cellR.Left, cellR.Bottom - cellR.Top);
    end;
  finally
    FInLayout := False;
  end;
  Invalidate;
end;

procedure TTyCustomGridPanel.AdjustSize;
begin
  inherited AdjustSize;
  { #472: the grid is being laid out again -- the cells waiting for a slot get one now. }
  if (not FInLayout) and ([csLoading, csDestroying] * ComponentState = []) then
    PlaceWaitingCells;
  { Only a grid with an auto track depends on what its cells hold; the rest are laid out by
    their own size alone, as before. FInLayout keeps the cells this sets from coming back. }
  if (not FInLayout) and ([csLoading, csDestroying] * ComponentState = []) and HasAutoTracks then
    Relayout;
end;

procedure TTyCustomGridPanel.Paint;
var
  cr: TRect;
  colW, rowH, colX, rowY: TTyGridIntArray;
  i, x, y: Integer;
begin
  inherited Paint;
  if not (csDesigning in ComponentState) then Exit;   // guides are design-time only
  cr := ClientRect;
  AdjustClientRect(cr);   // the guides follow the cells (#115)
  SolveTracks(cr, ResolvePlacements, colW, rowH, colX, rowY);
  Canvas.Pen.Style := psDot;
  Canvas.Pen.Color := clGray;
  for i := 0 to High(colX) do
  begin
    x := cr.Left + colX[i];
    Canvas.Line(x, cr.Top, x, cr.Bottom);
    Canvas.Line(x + colW[i], cr.Top, x + colW[i], cr.Bottom);
  end;
  for i := 0 to High(rowY) do
  begin
    y := cr.Top + rowY[i];
    Canvas.Line(cr.Left, y, cr.Right, y);
    Canvas.Line(cr.Left, y + rowH[i], cr.Right, y + rowH[i]);
  end;
end;

{ TTyCustomGridCell ------------------------------------------------------------- }

constructor TTyCustomGridCell.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls, csDesignFixedBounds, csNoFocus];
  FPadding := 0;
  FCol := -1;
  FRow := -1;
  FColSpan := 1;
  FRowSpan := 1;
end;

function TTyCustomGridCell.GetStyleTypeKey: string;
begin
  { Its OWN key, and NOT 'TyGridCell' — that name belongs to the DATA grid's body cell
    (TTyGrid; themes/light.tycss defines it, plus :hover/:selected/padding). Two unrelated
    controls answering to one key is the borrowed-typeKey defect: a skin that wanted to tint
    data cells silently tinted every layout cell as well, and a skin that wanted to give the
    layout cell a surface could not — the data cell's base rule is `background: none` BY
    DESIGN (a body cell must let the grid surface through), so the layout cell inherited a
    transparency it never asked for and could never override.

    Named 'TyGridPanelCell' to sit beside its host's 'TyGridPanel'. Like that key, the
    shipped themes leave it UNDEFINED on purpose — see the note in themes/light.tycss, and
    tests/test.gridpanel.pas's TestGutterIsTransparentUnlessThemed, which sweeps every
    built-in theme for BOTH keys (and pins that a theme CAN still claim either one). }
  Result := 'TyGridPanelCell';
end;

procedure TTyCustomGridCell.SetPadding(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FPadding = AValue then Exit;
  FPadding := AValue;
  Realign;       // re-lay aligned children into the new padded rect
  { #472: the padding is part of what the cell's content needs, so an 'auto' track of the
    grid follows it (the grid hears it through AdjustSize). }
  InvalidatePreferredSize;
  AdjustSize;
  Invalidate;
end;

procedure TTyCustomGridCell.AdjustClientRect(var ARect: TRect);
var pad: Integer;
begin
  inherited AdjustClientRect(ARect);
  pad := MulDiv(FPadding, Font.PixelsPerInch, 96);
  Inc(ARect.Left, pad);
  Inc(ARect.Top, pad);
  Dec(ARect.Right, pad);
  Dec(ARect.Bottom, pad);
  if ARect.Right < ARect.Left then ARect.Right := ARect.Left;
  if ARect.Bottom < ARect.Top then ARect.Bottom := ARect.Top;
end;

{ #174: a cell moved to another column or row is placed there at once -- the field was written
  straight, and the cell stayed where it was until the panel was next resized. }
procedure TTyCustomGridCell.SetCol(AValue: Integer);
begin
  FColSet := True;   // #472: given, even if it is the value it had
  if FCol = AValue then Exit;
  FCol := AValue;
  if (Parent is TTyCustomGridPanel) and not (csLoading in ComponentState) then
    TTyCustomGridPanel(Parent).Relayout;
end;

procedure TTyCustomGridCell.SetRow(AValue: Integer);
begin
  FRowSet := True;
  if FRow = AValue then Exit;
  FRow := AValue;
  if (Parent is TTyCustomGridPanel) and not (csLoading in ComponentState) then
    TTyCustomGridPanel(Parent).Relayout;
end;

{ #472. A span that changes covers slots or gives them back: EnsureCells seats a cell in a slot
  given back that has none, and lays the grid out. }
procedure TTyCustomGridCell.SetColSpan(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FColSpan = AValue then Exit;
  FColSpan := AValue;
  if (Parent is TTyCustomGridPanel) and not (csLoading in ComponentState) then
    TTyCustomGridPanel(Parent).EnsureCells;
end;

procedure TTyCustomGridCell.SetRowSpan(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FRowSpan = AValue then Exit;
  FRowSpan := AValue;
  if (Parent is TTyCustomGridPanel) and not (csLoading in ComponentState) then
    TTyCustomGridPanel(Parent).EnsureCells;
end;

function TTyCustomGridCell.WaitsForASlot: Boolean;
begin
  Result := (not FColSet) and (not FRowSet) and (Parent is TTyCustomGridPanel);
end;

function TTyCustomGridCell.IsControlVisible: Boolean;
begin
  Result := inherited IsControlVisible
    and not (FCovered and not (csDesigning in ComponentState));
end;

procedure TTyCustomGridCell.SetCovered(AValue: Boolean);
begin
  if FCovered = AValue then Exit;
  FCovered := AValue;
  { The window follows IsControlVisible; the published Visible stays what it was. }
  if not (csDesigning in ComponentState) then
    UpdateControlState;
end;

procedure TTyCustomGridCell.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  { Self-register with the hosting grid. Fires for grid-created cells, a designer drop,
    and a streamed load when Parent is applied — cell list rebuilt in all paths. }
  if (AParent <> nil) and (AParent is TTyCustomGridPanel) then
    TTyCustomGridPanel(AParent).RegisterCell(Self);
end;

procedure TTyCustomGridCell.Loaded;
begin
  inherited Loaded;
  { #472. Read on its own -- pasted into a grid that is not loading -- the cell had no slot
    when it registered; with its Col/Row read now, it takes them, or the next free slot when
    it has none or another cell already has that one. A whole form's cells are read with the
    grid, which seats them in its own Loaded. }
  if Parent is TTyCustomGridPanel then
    TTyCustomGridPanel(Parent).CellLoaded(Self);
end;

procedure TTyCustomGridCell.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  R: TRect;
begin
  R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  if (R.Right <= 0) or (R.Bottom <= 0) then Exit;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    { DrawFrame's FIRST act is TyFillParentBg (tyControls.Base) — and that is the whole fix.

      A cell is a WINDOWED control, so it does not inherit its parent's painted pixels: its
      own HWND is erased by the widgetset with the control's LCL Color before Paint runs.
      With an EMPTY Paint nothing ever overwrote that erase, so every cell showed the raw
      system colour — a LIGHT rectangle punched through a dark window, and on a gradient form
      background a flat patch that broke the sweep. (The same defect, and the same fix, as
      the host: see TTyGridPanel.GetStyleTypeKey.)

      TyFillParentBg re-expresses the PARENT's backdrop in this cell's rect — a gradient
      hands down the slice of its sweep that this cell covers, and an image theme hands down
      the form photo at the right offset — so the cell reads as genuinely transparent instead
      of as a hole. That is why this is a fill and not `background: var(--surface)`: a solid
      mode-following fill would fix the dark-mode patch and still band a gradient.

      And because it goes through DrawFrame rather than calling TyFillParentBg directly, a
      skin that DOES define TyGridPanelCell gets the full treatment — surface, border, radius,
      shadow — for free. Transparent is the default, not the only option. }
    DrawFrame(P, R, CurrentStyle);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomGridCell.Paint;
begin
  { Design-time grid guides are painted by the parent TTyGridPanel, not per-cell. }
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

initialization
  { Non-field nested cells are instantiated by the streamer via class name. }
  RegisterClass(TTyGridCell);
end.
