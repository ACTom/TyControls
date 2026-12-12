unit tyControls.ColorGrid;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Controls, Graphics, LCLType, LMessages,
  BGRABitmapTypes, BGRACanvas2D,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.ColorBox;

type
  TTyColorArray = array of TColor;

  { One colour of a set (TTyColorItems): the colour, and what its swatch's hint says. }
  TTyColorItem = class(TCollectionItem)
  private
    FColor: TColor;
    FHint: TTranslateString;
    procedure SetColor(AValue: TColor);
    procedure SetHint(const AValue: TTranslateString);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
    { What the swatch's hint shows: Hint, or the colour as '#RRGGBB' when Hint is empty. }
    function DisplayHint: string;
  published
    property Color: TColor read FColor write SetColor default clBlack;
    { '' = the colour's '#RRGGBB'. }
    property Hint: TTranslateString read FHint write SetHint;
  end;

  { A set of colours a host shows as swatches (TTyColorPalette's theme and standard colours,
    TTyColorGrid's cells), edited in the Object Inspector and stored in the form file. The
    owner hears of every change through OnChange. }
  TTyColorItems = class;
  TTyColorItemEvent = procedure(ASender: TTyColorItems; AItem: TTyColorItem) of object;

  TTyColorItems = class(TOwnedCollection)
  private
    FOnChange: TNotifyEvent;
    FOnRemoving: TTyColorItemEvent;
    function GetItem(AIndex: Integer): TTyColorItem;
    procedure SetItem(AIndex: Integer; AValue: TTyColorItem);
  protected
    procedure Update(Item: TCollectionItem); override;
    { Tells OnRemoving of an item leaving the set (deleted, freed, cleared), before it goes. }
    procedure Notify(Item: TCollectionItem; Action: TCollectionNotification); override;
  public
    constructor Create(AOwner: TPersistent);
    { Append AColor with AHint. }
    function Add(AColor: TColor; const AHint: string = ''): TTyColorItem; overload;
    { The index of the first item holding AColor, -1 when none does. }
    function IndexOfColor(AColor: TColor): Integer;
    { Replace the whole set with AColors, no hints; one change. }
    procedure AssignColors(const AColors: array of TColor);
    { The set holds exactly AColors, in that order, and no item has a hint. What a host's
      "stored only when it differs from the default" test asks. }
    function SameColors(const AColors: array of TColor): Boolean;
    property Items[AIndex: Integer]: TTyColorItem read GetItem write SetItem; default;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { An item is about to leave the set: a host that keeps a reference to one lets go of it. }
    property OnRemoving: TTyColorItemEvent read FOnRemoving write FOnRemoving;
  end;

{ Fills ARect with the swatch of AColor: an RGB or system colour as that colour; clDefault
  with AInk (the control's text colour: an "Automatic" swatch); clNone left empty with a
  diagonal in AInk (a "No Color" swatch; mirrored when the painter reads right to left).
  No outline -- the caller strokes its own. Shared by TTyColorGrid and TTyColorPalette so a
  sentinel in a colour set never comes out as black or white. ADimToward, when not fully
  transparent, mixes a colour fill halfway toward it (a disabled control's swatches, dimmed
  toward its background as a skin without layer opacity dims content). }
procedure TyDrawColorSwatch(P: TTyPainter; const ARect: TRect; AColor: TColor; AInk: TTyColor;
  ADimToward: TTyColor = 0);

type
  { A grid of colour swatches: click a cell to select its colour. The colours are Items, a
    collection edited in the Object Inspector and stored in the form file when it differs
    from the sixteen default colours (#297); AddColor, ClearColors, ColorAt and SetColorAt
    work on the same items. The grid surface, cell outlines and the selection ring are all
    theme-driven. Selecting fires OnChange; setting Selected in code just repaints (no event).

    #439, VCL's TColorGrid: two picks. The left button (or Space, or F) picks the
    FOREGROUND -- the selection above, Selected is its colour; the right button (or Ctrl+Space,
    Cmd on macOS, or B) picks the BACKGROUND, once BackgroundEnabled lets it. The arrow keys move
    a focus cell, ringed while the grid has the focus. Enter is the form's, as on VCL's grid. }
  TTyCustomColorGrid = class(TTyCustomControl)
  private
    FItems: TTyColorItems;
    FColumns: Integer;
    { The selected cell's ITEM, nil for none: the selection belongs to the item, so it
      follows it when other items are inserted, deleted or moved, and goes away with it
      (OnRemoving). Not a colour value: a set may hold the same colour twice, and only the
      clicked cell rings. This is the FOREGROUND pick (#439). }
    FSelectedItem: TTyColorItem;
    { #439: the background pick's item, kept the same way. }
    FBackgroundItem: TTyColorItem;
    FForegroundEnabled: Boolean;
    FBackgroundEnabled: Boolean;
    { #439: the cell the keyboard is on; -1 before the grid has had the focus. An index, not
      an item: it is where the user is looking, not a choice, and it is clamped into the
      grid wherever it is read. }
    FFocusIndex: Integer;
    FOnChange: TNotifyEvent;
    procedure ItemRemoving(ASender: TTyColorItems; AItem: TTyColorItem);
    function SelectedIndex: Integer;
    procedure SetColumns(AValue: Integer);
    function GetSelected: TColor;
    procedure SetSelected(const AValue: TColor);
    function RowCount: Integer;
    procedure SetItems(AValue: TTyColorItems);
    function IsItemsStored: Boolean;
    procedure ItemsChanged(Sender: TObject);
    function ItemAt(AIndex: Integer): TTyColorItem;
    function GetBackgroundIndex: Integer;
    procedure SetForegroundIndex(AValue: Integer);
    procedure SetBackgroundIndex(AValue: Integer);
    function IsForegroundIndexStored: Boolean;
    procedure SetForegroundEnabled(AValue: Boolean);
    procedure SetBackgroundEnabled(AValue: Boolean);
    function GetBackgroundColor: TColor;
    function GetFocusIndex: Integer;
    procedure SetFocusIndex(AValue: Integer);
    { Cell AIndex in client coordinates; empty outside the grid. }
    function CellRect(AIndex: Integer): TRect;
    { The ink a mark or the focus ring reads in on a swatch of AColor: the theme's text colour
      or its surface, whichever lies further from the swatch's lightness. }
    function MarkInk(AColor: TColor; const AStyle: TTyStyleSet): TTyColor;
  protected
    function GetStyleTypeKey: string; override;   // 'TyColorGrid'
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #439: arrows / Home / End move the focus cell (Ctrl+Home / Ctrl+End: the first / last
      cell); Space or F picks the foreground there, Ctrl+Space (Cmd) or B the background. Enter
      is left to the form. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    { #439: the user picks cell AIndex as the foreground (ABackground False) or the background.
      Nothing when that pick is disabled or AIndex is outside the grid; OnChange when the pick
      moved. The mouse and the keyboard both come here. }
    procedure PickCell(AIndex: Integer; ABackground: Boolean); virtual;
    { Over a cell whose item has a Hint, the hint is that item's; anywhere else the
      control's own. }
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Draws the grid into ARect of ACanvas at APPI (what Paint does; also for off-screen
      pictures and tests). }
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { The hint cell AIndex shows: its item's Hint; '' (the control's own hint) when the item
      has none or AIndex is outside the grid. }
    function CellHint(AIndex: Integer): string;
    { The grid's colours. Default: the sixteen colours of TyAddDefaultColorPalette, not
      stored while they are unchanged. }
    property Items: TTyColorItems read FItems write SetItems stored IsItemsStored;
    // Append a colour to the grid and repaint.
    procedure AddColor(AColor: TColor);
    // Remove every colour (the built-in palette too) and the selection; repaint.
    procedure ClearColors;
    // The colour in cell AIndex; clNone outside the grid.
    function ColorAt(AIndex: Integer): TColor;
    // Repaint cell AIndex in AColor (ignored outside the grid). The selection stays on the
    // cell, so a selected cell now stands for the new colour. No OnChange.
    procedure SetColorAt(AIndex: Integer; AColor: TColor);
    // Number of colours in the grid (test seam).
    function ColorCount: Integer;
    // Cell index at device point (AX, AY), or -1 if the point is outside any cell
    // (empty grid, or the trailing gap on the last, partially-filled row). Test seam.
    function CellAt(AX, AY: Integer): Integer;
    // Declared True to match the constructor, so a host's TabStop=False opt-out streams.
    property TabStop default True;
    // Number of columns; clamped to >= 1.
    property Columns: Integer read FColumns write SetColumns default 8;
    // The selected colour. Writing stores + repaints (no OnChange); a left-click on a
    // cell sets it AND fires OnChange.
    property Selected: TColor read GetSelected write SetSelected;
    { #439: the foreground cell -- the cell Selected names, -1 for none (an index outside the
      grid sets none). Written by code: repaints, no OnChange, as Selected. Stored only when
      Selected cannot say which cell it is: the colour stands in an earlier cell too, or nothing
      is picked and a "No Color" cell would take the clNone that Selected then writes. Selected
      is the form file's record of the pick, as it was before this existed, and a descendant
      that publishes Selected alone keeps reading and writing it. No declared default: -1 has
      to be writable for that "nothing" (IsForegroundIndexStored says when). }
    property ForegroundIndex: Integer read SelectedIndex write SetForegroundIndex
      stored IsForegroundIndexStored;
    { #439: the background cell, -1 for none. Kept, written and read even while
      BackgroundEnabled is False; only the user's pick and its mark wait for that. }
    property BackgroundIndex: Integer read GetBackgroundIndex write SetBackgroundIndex default -1;
    { #439: the user can pick the foreground (left button, Space, F) and its cell is
      marked. False: those picks do nothing and the foreground is not marked; code can still
      set it. Default True, as the grid always picked. }
    property ForegroundEnabled: Boolean read FForegroundEnabled write SetForegroundEnabled
      default True;
    { #439: the user can pick the background (right button, Ctrl+Space, B) and its
      cell is marked. While it is on the picked cells carry "FG" / "BG" ("FB" for one cell
      that is both); with only the foreground in play the ring alone marks it, as the grid
      always did. Default False -- VCL's is True -- so a grid that picks one colour does not
      start taking the right button. }
    property BackgroundEnabled: Boolean read FBackgroundEnabled write SetBackgroundEnabled
      default False;
    { #439: the foreground's colour (Selected) and the background's; clNone for no pick. }
    property ForegroundColor: TColor read GetSelected;
    property BackgroundColor: TColor read GetBackgroundColor;
    { #439: the cell the keyboard is on, -1 for none; writing it moves the focus ring (an
      index outside the grid is clamped into it). Runtime only: where the keyboard stands is
      no setting of the form's. }
    property FocusIndex: Integer read GetFocusIndex write SetFocusIndex;
    { The user picked a cell -- either pick, by mouse or keyboard. Not for writes by code. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { TTyColorGrid publishes TTyCustomColorGrid's properties; everything lives in TTyCustomColorGrid. }
  TTyColorGrid = class(TTyCustomColorGrid)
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
    property Columns;
    { Before Selected: a form file sets the colours first, then picks the cell in them. }
    property Items;
    property Selected;
    property ForegroundIndex;
    property BackgroundIndex;
    property ForegroundEnabled;
    property BackgroundEnabled;
    property OnChange;
    property Align;
    property Anchors;
  end;

implementation

uses tyControls.StrConsts, tyControls.Css.Values;

procedure TyDrawColorSwatch(P: TTyPainter; const ARect: TRect; AColor: TColor; AInk: TTyColor;
  ADimToward: TTyColor);
var
  fill: TTyFill;
  ctx: TBGRACanvas2D;
begin
  if IsRectEmpty(ARect) then Exit;
  fill := Default(TTyFill);
  fill.Kind := tfkSolid;
  if AColor = clNone then
  begin
    { The layer's Canvas2D takes LAYOUT pixels: at a device scale the painter has preset its
      scale and stroke scale. Mapping the ends and the width with Dev as well drew the line at
      twice its place, length and width on a 2x layer (a Retina screen), out of its box. }
    ctx := P.Bitmap.Canvas2D;
    ctx.strokeStyle(TyColorToBGRA(AInk));
    ctx.lineWidth := Max(1, P.Scale(1));
    ctx.beginPath;
    if P.RightToLeft then
    begin
      ctx.moveTo(ARect.Left, ARect.Top);
      ctx.lineTo(ARect.Right, ARect.Bottom);
    end
    else
    begin
      ctx.moveTo(ARect.Left, ARect.Bottom);
      ctx.lineTo(ARect.Right, ARect.Top);
    end;
    ctx.stroke;
    Exit;
  end;
  if AColor = clDefault then
    fill.Color := AInk
  else
    fill.Color := TyTColorToTy(AColor);
  if TyAlphaOf(ADimToward) <> 0 then
    fill.Color := TyMix(fill.Color, ADimToward or TTyColor($FF000000), 50);
  P.FillBackground(ARect, fill, 0);
end;

{ TTyColorItem }

constructor TTyColorItem.Create(ACollection: TCollection);
begin
  { Before inherited: inherited Create adds the item to the collection, and the change it
    reports must already see the default colour. }
  FColor := clBlack;
  inherited Create(ACollection);
end;

procedure TTyColorItem.Assign(Source: TPersistent);
begin
  if Source is TTyColorItem then
  begin
    FColor := TTyColorItem(Source).FColor;
    FHint := TTyColorItem(Source).FHint;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

procedure TTyColorItem.SetColor(AValue: TColor);
begin
  if FColor = AValue then Exit;
  FColor := AValue;
  Changed(False);
end;

procedure TTyColorItem.SetHint(const AValue: TTranslateString);
begin
  if FHint = AValue then Exit;
  FHint := AValue;
  Changed(False);
end;

function TTyColorItem.DisplayHint: string;
var r, g, b: Byte;
begin
  if FHint <> '' then Exit(FHint);
  if FColor = clDefault then Exit(rsColorPaletteAutomatic);
  if FColor = clNone then Exit(rsColorPaletteNoColor);
  RedGreenBlue(ColorToRGB(FColor), r, g, b);
  Result := Format('#%.2X%.2X%.2X', [r, g, b]);
end;

function TTyColorItem.GetDisplayName: string;
begin
  Result := DisplayHint;
end;

{ TTyColorItems }

constructor TTyColorItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TTyColorItem);
end;

function TTyColorItems.GetItem(AIndex: Integer): TTyColorItem;
begin
  Result := TTyColorItem(inherited Items[AIndex]);
end;

procedure TTyColorItems.SetItem(AIndex: Integer; AValue: TTyColorItem);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TTyColorItems.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyColorItems.Notify(Item: TCollectionItem; Action: TCollectionNotification);
begin
  if (Action in [cnExtracting, cnDeleting]) and Assigned(FOnRemoving) then
    FOnRemoving(Self, TTyColorItem(Item));
  inherited Notify(Item, Action);
end;

function TTyColorItems.Add(AColor: TColor; const AHint: string): TTyColorItem;
begin
  BeginUpdate;
  try
    Result := TTyColorItem(inherited Add);
    Result.FColor := AColor;
    Result.FHint := AHint;
  finally
    EndUpdate;
  end;
end;

function TTyColorItems.IndexOfColor(AColor: TColor): Integer;
var i: Integer;
begin
  for i := 0 to Count - 1 do
    if Items[i].Color = AColor then Exit(i);
  Result := -1;
end;

procedure TTyColorItems.AssignColors(const AColors: array of TColor);
var i: Integer;
begin
  BeginUpdate;
  try
    Clear;
    for i := 0 to High(AColors) do
      Add(AColors[i]);
  finally
    EndUpdate;
  end;
end;

function TTyColorItems.SameColors(const AColors: array of TColor): Boolean;
var i: Integer;
begin
  if Count <> Length(AColors) then Exit(False);
  for i := 0 to Count - 1 do
    if (Items[i].Color <> AColors[i]) or (Items[i].Hint <> '') then Exit(False);
  Result := True;
end;

{ TTyCustomColorGrid }

constructor TTyCustomColorGrid.Create(AOwner: TComponent);
var
  sl: TStringList;
  i: Integer;
begin
  inherited Create(AOwner);
  // A picker, not a swatch display: clicking a cell selects a colour, so the click has to
  // move focus onto the grid too (TTyCustomControl.MouseDown gates that on TabStop) and
  // Tab has to be able to reach it.
  TabStop := True;
  FColumns := 8;
  FSelectedItem := nil;
  FBackgroundItem := nil;
  FForegroundEnabled := True;
  FBackgroundEnabled := False;
  FFocusIndex := -1;
  FItems := TTyColorItems.Create(Self);
  // Seed the classic 16-colour VGA palette, from the shared ColorBox helper (which fills a
  // TStrings with the colours in Objects[]) -- we keep no names, just the swatch colours.
  sl := TStringList.Create;
  try
    TyAddDefaultColorPalette(sl);
    FItems.BeginUpdate;
    try
      for i := 0 to sl.Count - 1 do
        FItems.Add(TyColorOfItem(sl, i));
    finally
      FItems.EndUpdate;
    end;
  finally
    sl.Free;
  end;
  FItems.OnChange := @ItemsChanged;
  FItems.OnRemoving := @ItemRemoving;
  Width := 160;
  Height := 120;
end;

destructor TTyCustomColorGrid.Destroy;
begin
  FItems.OnChange := nil;
  FItems.OnRemoving := nil;
  FSelectedItem := nil;
  FBackgroundItem := nil;
  FreeAndNil(FItems);
  inherited Destroy;
end;

procedure TTyCustomColorGrid.ItemRemoving(ASender: TTyColorItems; AItem: TTyColorItem);
begin
  if AItem = FSelectedItem then FSelectedItem := nil;
  if AItem = FBackgroundItem then FBackgroundItem := nil;
end;

function TTyCustomColorGrid.SelectedIndex: Integer;
begin
  if FSelectedItem = nil then Result := -1 else Result := FSelectedItem.Index;
end;

function TTyCustomColorGrid.ItemAt(AIndex: Integer): TTyColorItem;
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex]
  else
    Result := nil;
end;

function TTyCustomColorGrid.GetBackgroundIndex: Integer;
begin
  if FBackgroundItem = nil then Result := -1 else Result := FBackgroundItem.Index;
end;

procedure TTyCustomColorGrid.SetForegroundIndex(AValue: Integer);
var it: TTyColorItem;
begin
  it := ItemAt(AValue);
  if it = FSelectedItem then Exit;
  FSelectedItem := it;
  Invalidate;   // by code: no OnChange, as Selected
end;

procedure TTyCustomColorGrid.SetBackgroundIndex(AValue: Integer);
var it: TTyColorItem;
begin
  it := ItemAt(AValue);
  if it = FBackgroundItem then Exit;
  FBackgroundItem := it;
  Invalidate;
end;

function TTyCustomColorGrid.IsForegroundIndexStored: Boolean;
begin
  { Selected is written always and read first, and it names the FIRST cell of its colour. A pick
    of a later cell of the same colour needs the index as well -- and so does no pick at all
    when the grid has a clNone cell: Selected reads clNone then, and reading clNone back picks
    that cell. }
  if FSelectedItem = nil then
    Result := FItems.IndexOfColor(clNone) >= 0
  else
    Result := FItems.IndexOfColor(FSelectedItem.Color) <> FSelectedItem.Index;
end;

procedure TTyCustomColorGrid.SetForegroundEnabled(AValue: Boolean);
begin
  if FForegroundEnabled = AValue then Exit;
  FForegroundEnabled := AValue;
  Invalidate;
end;

procedure TTyCustomColorGrid.SetBackgroundEnabled(AValue: Boolean);
begin
  if FBackgroundEnabled = AValue then Exit;
  FBackgroundEnabled := AValue;
  Invalidate;
end;

function TTyCustomColorGrid.GetBackgroundColor: TColor;
begin
  if FBackgroundItem <> nil then
    Result := FBackgroundItem.Color
  else
    Result := clNone;
end;

function TTyCustomColorGrid.GetFocusIndex: Integer;
begin
  Result := FFocusIndex;
  if Result >= FItems.Count then Result := FItems.Count - 1;
end;

procedure TTyCustomColorGrid.SetFocusIndex(AValue: Integer);
begin
  if AValue >= FItems.Count then AValue := FItems.Count - 1;
  if AValue < -1 then AValue := -1;
  if FFocusIndex = AValue then Exit;
  FFocusIndex := AValue;
  Invalidate;
end;

procedure TTyCustomColorGrid.PickCell(AIndex: Integer; ABackground: Boolean);
var it: TTyColorItem;
begin
  it := ItemAt(AIndex);
  if it = nil then Exit;
  if ABackground then
  begin
    if not FBackgroundEnabled or (it = FBackgroundItem) then Exit;
    FBackgroundItem := it;
  end
  else
  begin
    if not FForegroundEnabled or (it = FSelectedItem) then Exit;
    FSelectedItem := it;
  end;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

function TTyCustomColorGrid.CellRect(AIndex: Integer): TRect;
var cellW, cellH, rows: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if (AIndex < 0) or (AIndex >= ColorCount) then Exit;
  cellW := ClientWidth div FColumns;
  rows := RowCount;
  if (cellW <= 0) or (rows <= 0) then Exit;
  cellH := ClientHeight div rows;
  if cellH <= 0 then Exit;
  Result := Rect((AIndex mod FColumns) * cellW, (AIndex div FColumns) * cellH,
    (AIndex mod FColumns + 1) * cellW, (AIndex div FColumns + 1) * cellH);
end;

function TTyCustomColorGrid.MarkInk(AColor: TColor; const AStyle: TTyStyleSet): TTyColor;
var
  ink, paper, swatch: TTyColor;

  function Lightness(C: TTyColor): Integer;
  begin
    Result := (299 * TyRedOf(C) + 587 * TyGreenOf(C) + 114 * TyBlueOf(C)) div 1000;
  end;

begin
  ink := AStyle.TextColor;
  paper := StyleColor('--surface', TyRGB(255, 255, 255));
  if AColor = clDefault then
    swatch := ink           // the Automatic swatch is filled with the text colour
  else if AColor = clNone then
    swatch := paper         // the No Color swatch is left empty
  else
    swatch := TyTColorToTy(AColor);
  if Abs(Lightness(ink) - Lightness(swatch)) >= Abs(Lightness(paper) - Lightness(swatch)) then
    Result := ink
  else
    Result := paper;
end;

{ The sixteen colours a new grid starts with. }
function DefaultGridColors: TTyColorArray;
var
  sl: TStringList;
  i: Integer;
begin
  Result := nil;
  sl := TStringList.Create;
  try
    TyAddDefaultColorPalette(sl);
    SetLength(Result, sl.Count);
    for i := 0 to sl.Count - 1 do
      Result[i] := TyColorOfItem(sl, i);
  finally
    sl.Free;
  end;
end;

procedure TTyCustomColorGrid.SetItems(AValue: TTyColorItems);
begin
  FItems.Assign(AValue);
end;

function TTyCustomColorGrid.IsItemsStored: Boolean;
begin
  Result := not FItems.SameColors(DefaultGridColors);
end;

procedure TTyCustomColorGrid.ItemsChanged(Sender: TObject);
begin
  { The selection needs no fixing here: it is an item, and ItemRemoving drops it when its
    item goes. }
  Invalidate;
end;

function TTyCustomColorGrid.CellHint(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].Hint
  else
    Result := '';
end;

procedure TTyCustomColorGrid.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  idx, cw, ch, rows, k: Integer;
  any: Boolean;
begin
  inherited;
  info := PHintInfo(Message.LParam);
  if info = nil then Exit;
  { No item has a hint: the grid's own Hint over the whole grid, exactly as before items
    could carry one -- a per-cell rectangle would pop that same hint again at every cell
    boundary. }
  any := False;
  for k := 0 to FItems.Count - 1 do
    if FItems[k].Hint <> '' then
    begin
      any := True;
      Break;
    end;
  if not any then Exit;
  idx := CellAt(info^.CursorPos.X, info^.CursorPos.Y);
  if CellHint(idx) <> '' then info^.HintStr := CellHint(idx);
  { Leaving the cell asks again, so the next cell shows its own; off the cells (the trailing
    gap of the last row) the pointer's own pixel. }
  if idx < 0 then
    info^.CursorRect := Rect(info^.CursorPos.X, info^.CursorPos.Y,
      info^.CursorPos.X + 1, info^.CursorPos.Y + 1)
  else
  begin
    cw := ClientWidth div FColumns;
    rows := RowCount;
    if rows > 0 then
    begin
      ch := ClientHeight div rows;
      info^.CursorRect := Rect((idx mod FColumns) * cw, (idx div FColumns) * ch,
        (idx mod FColumns + 1) * cw, (idx div FColumns + 1) * ch);
    end;
  end;
end;

function TTyCustomColorGrid.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyPanel': a swatch matrix with a selection ring is not a panel surface.
    Added to 'TyPanel's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyColorGrid';
end;

function TTyCustomColorGrid.ColorCount: Integer;
begin
  Result := FItems.Count;
end;

function TTyCustomColorGrid.RowCount: Integer;
begin
  // Ceil(ColorCount / Columns); FColumns is always >= 1.
  Result := (ColorCount + FColumns - 1) div FColumns;
end;

procedure TTyCustomColorGrid.SetColumns(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FColumns = AValue then Exit;
  FColumns := AValue;
  Invalidate;
end;

function TTyCustomColorGrid.GetSelected: TColor;
begin
  if FSelectedItem <> nil then
    Result := FSelectedItem.Color
  else
    Result := clNone;
end;

procedure TTyCustomColorGrid.SetSelected(const AValue: TColor);
var
  idx: Integer;
  it: TTyColorItem;
begin
  // Map the colour to the FIRST cell holding it (clNone / not-present -> deselect).
  idx := FItems.IndexOfColor(AValue);
  if idx >= 0 then it := FItems[idx] else it := nil;
  if it = FSelectedItem then Exit;
  FSelectedItem := it;
  Invalidate;   // programmatic set: repaint only, no OnChange
end;

procedure TTyCustomColorGrid.AddColor(AColor: TColor);
begin
  FItems.Add(AColor);   // repaints through ItemsChanged
end;

procedure TTyCustomColorGrid.ClearColors;
begin
  FSelectedItem := nil;
  FItems.Clear;
  Invalidate;
end;

function TTyCustomColorGrid.ColorAt(AIndex: Integer): TColor;
begin
  if (AIndex >= 0) and (AIndex < FItems.Count) then
    Result := FItems[AIndex].Color
  else
    Result := clNone;
end;

procedure TTyCustomColorGrid.SetColorAt(AIndex: Integer; AColor: TColor);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then Exit;
  FItems[AIndex].Color := AColor;
end;

function TTyCustomColorGrid.CellAt(AX, AY: Integer): Integer;
var
  cellW, cellH, rows, col, row, idx: Integer;
begin
  Result := -1;
  if ColorCount = 0 then Exit;
  cellW := ClientWidth div FColumns;
  rows := RowCount;
  if (cellW <= 0) or (rows <= 0) then Exit;
  cellH := ClientHeight div rows;
  if cellH <= 0 then Exit;
  if (AX < 0) or (AY < 0) then Exit;
  col := AX div cellW;
  row := AY div cellH;
  if (col < 0) or (col >= FColumns) or (row < 0) or (row >= rows) then Exit;
  idx := row * FColumns + col;
  if (idx < 0) or (idx >= ColorCount) then Exit;   // trailing gap on the last row
  Result := idx;
end;

procedure TTyCustomColorGrid.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomColorGrid.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  st: TTyStyleSet;
  R, cellR: TRect;
  ctx: TBGRACanvas2D;
  outline: TTyColor;
  cellW, cellH, rows, i, col, row, ringW, fgI, bgI, focusI: Integer;

  { "FG" / "BG" / "FB" over cell AIndex, in the ink that reads on its swatch -- inside the
    selection ring, at the theme's text size or as much smaller as it takes to fit there (a
    translation is wider: "前背"; a cell is small). }
  procedure DrawMark(AIndex: Integer; const AText: string);
  var
    mr: TRect;
    fs, textWidth: Integer;
  begin
    mr := CellRect(AIndex);
    InflateRect(mr, -P.Scale(ringW), -P.Scale(ringW));
    if IsRectEmpty(mr) then Exit;
    fs := ResolveFontSize(st);
    while fs > 6 do
    begin
      textWidth := P.MeasureText(AText, st.FontName, fs, st.FontWeight).cx;
      if textWidth <= mr.Right - mr.Left then Break;
      Dec(fs);
    end;
    P.DrawText(mr, AText, st.FontName, fs, st.FontWeight,
      MarkInk(FItems[AIndex].Color, st), taCenter, tlCenter, False);
  end;

begin
  { #439: the picks that show. The foreground ring is the grid's selection ring of old; the
    background gets one too once it can be picked, and then both carry their marks. }
  if FForegroundEnabled then fgI := SelectedIndex else fgI := -1;
  if FBackgroundEnabled then bgI := GetBackgroundIndex else bgI := -1;
  if Focused and IsEnabled then focusI := GetFocusIndex else focusI := -1;
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ClientWidth, ClientHeight);
    P.BeginPaint(ACanvas, ARect, APPI);
    st := CurrentStyle;
    // Cell outline + selection ring colour: the theme border colour, but fall back to the
    // text colour when the theme leaves the border transparent (so light swatches and the
    // ring never vanish). Both are theme tokens — no hard-coded chrome colour.
    outline := st.BorderColor;
    if TyAlphaOf(outline) = 0 then outline := st.TextColor;
    // Windowed control: fill the full rect with the parent/form background first, so the
    // gaps around the grid (and any partial last row) read as the form/image-theme photo.
    TyFillParentBg(Self, P, R, st);

    if ColorCount > 0 then
    begin
      cellW := ClientWidth div FColumns;
      rows := RowCount;
      if (cellW > 0) and (rows > 0) then
      begin
        cellH := ClientHeight div rows;
        if cellH > 0 then
        begin
          ctx := P.Bitmap.Canvas2D;
          { LOGICAL: StrokeBorder scales its width. P.Scale(2) here was scaled twice, a
            7 px ring at 175%. }
          ringW := 2;
          for i := 0 to ColorCount - 1 do
          begin
            col := i mod FColumns;
            row := i div FColumns;
            cellR := Rect(col * cellW, row * cellH,
              (col + 1) * cellW, (row + 1) * cellH);
            // Swatch fill (palette DATA colour — a literal is fine here). clDefault and clNone
            // are meanings, not colours: drawn as the colour palette's Automatic and No Color
            // swatches, never as the black and white ColorToRGB would make of them.
            if (FItems[i].Color = clDefault) or (FItems[i].Color = clNone) then
              TyDrawColorSwatch(P, cellR, FItems[i].Color, st.TextColor)
            else
            begin
              ctx.fillStyle(TyColorToBGRA(TyTColorToTy(FItems[i].Color)));
              ctx.fillRect(cellR.Left, cellR.Top,
                cellR.Right - cellR.Left, cellR.Bottom - cellR.Top);
            end;
            // 1px cell outline in the theme border colour (so light swatches still show).
            P.StrokeBorder(cellR, 0, 1, outline);
            // Selection ring: a thicker inset outline in the same theme colour.
            if (i = fgI) or (i = bgI) then
              P.StrokeBorder(cellR, 0, ringW, outline);
          end;
          { #439: the marks, while there are two picks to tell apart. One cell that is both
            says so instead of carrying two marks on top of each other. }
          if FBackgroundEnabled then
          begin
            if fgI >= 0 then
              if fgI = bgI then DrawMark(fgI, rsColorGridBothMark)
              else DrawMark(fgI, rsColorGridForegroundMark);
            if (bgI >= 0) and (bgI <> fgI) then DrawMark(bgI, rsColorGridBackgroundMark);
          end;
          { #439: the focus ring, inside the selection ring: the theme's focus colour, and a
            line inside it in the ink that reads on the swatch -- a cell of the focus colour
            itself would otherwise hide it. }
          if focusI >= 0 then
          begin
            cellR := CellRect(focusI);
            InflateRect(cellR, -P.Scale(ringW + 1), -P.Scale(ringW + 1));
            if not IsRectEmpty(cellR) then
            begin
              P.StrokeBorder(cellR, 0, 2, StyleColor('--focus-ring',
                StyleColor('--accent', TyRGB(59, 130, 246))));
              InflateRect(cellR, -P.Scale(2), -P.Scale(2));
              if not IsRectEmpty(cellR) then
                P.StrokeBorder(cellR, 0, 1, MarkInk(FItems[focusI].Color, st));
            end;
          end;
        end;
      end;
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomColorGrid.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  idx: Integer;
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if not (Button in [mbLeft, mbRight]) then Exit;
  idx := CellAt(X, Y);
  if idx < 0 then Exit;
  { The clicked cell is where the keyboard carries on from (VCL's Selection), whichever
    button it was and whether or not that pick is enabled. }
  SetFocusIndex(idx);
  PickCell(idx, Button = mbRight);
end;

procedure TTyCustomColorGrid.DoEnter;
begin
  inherited DoEnter;
  { The keyboard starts on the foreground cell, else the first one. }
  if (FFocusIndex < 0) or (FFocusIndex >= FItems.Count) then
  begin
    FFocusIndex := SelectedIndex;
    if (FFocusIndex < 0) and (FItems.Count > 0) then FFocusIndex := 0;
  end;
  Invalidate;
end;

procedure TTyCustomColorGrid.DoExit;
begin
  inherited DoExit;
  Invalidate;   // the focus ring goes
end;

procedure TTyCustomColorGrid.KeyDown(var Key: Word; Shift: TShiftState);
var
  n, cur, target, rowStart: Integer;
  background: Boolean;
begin
  inherited KeyDown(Key, Shift);
  if (Key = 0) or not IsEnabled then Exit;
  n := FItems.Count;
  if n = 0 then Exit;
  cur := GetFocusIndex;
  { The picks at the focus cell. Space picks the foreground, as a button's Space presses it, and
    Ctrl (Cmd) with it the background -- the keyboard's right button. F and B are VCL's keys for
    the two (Vcl.ColorGrd), with no Ctrl, Alt or Cmd: those combinations are the form's
    shortcuts. Enter is NOT a pick: VCL's grid leaves it to the form, and in a dialog it is the
    default button's -- the colour dialog closes on it. A key whose pick is disabled is not taken
    either. }
  if (Key = VK_SPACE) or ((Key in [VK_F, VK_B]) and (Shift * [ssCtrl, ssAlt, ssMeta] = [])) then
  begin
    if Key = VK_SPACE then
      background := TyIsShortcutShift(Shift)
    else
      background := Key = VK_B;
    if (background and not FBackgroundEnabled) or (not background and not FForegroundEnabled) then
      Exit;
    if cur >= 0 then PickCell(cur, background);
    Key := 0;
    Exit;
  end;
  if cur < 0 then
  begin
    { No focus cell yet: any move lands on the foreground cell, else the first. }
    if not (Key in [VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN, VK_HOME, VK_END]) then Exit;
    target := SelectedIndex;
    if target < 0 then target := 0;
  end
  else
  begin
    rowStart := cur - cur mod FColumns;
    { Past the last cell is the last cell: SetFocusIndex clamps (the short last row's End, a
      Right on the last cell). Before the first is not, so Left stops at 0 here. }
    case Key of
      VK_LEFT:  target := Max(cur - 1, 0);
      VK_RIGHT: target := cur + 1;
      { Up and Down keep the column; on the short last row a Down that has no cell under it
        stays where it is. }
      VK_UP:    if cur - FColumns >= 0 then target := cur - FColumns else target := cur;
      VK_DOWN:  if cur + FColumns < n then target := cur + FColumns else target := cur;
      VK_HOME:  if ssCtrl in Shift then target := 0 else target := rowStart;
      VK_END:   if ssCtrl in Shift then target := n - 1 else target := rowStart + FColumns - 1;
    else
      Exit;
    end;
  end;
  SetFocusIndex(target);
  { Taken at an edge too: an arrow the grid does not use would move the focus to a sibling
    (LCL's DoArrowKey). }
  Key := 0;
end;

end.
