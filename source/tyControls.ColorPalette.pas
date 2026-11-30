unit tyControls.ColorPalette;
{$mode objfpc}{$H+}

{ TTyColorPalette: the colour card an office program drops from its font-colour button.
  Top to bottom: an "Automatic" row (reports clDefault), a "No Color" row (reports clNone),
  the theme colours -- a row of base colours with rows of lighter and darker variants under
  each (TyColorVariant) --, the standard colours, the recent colours, and "More Colors...".
  One custom-drawn control; every part can be switched off, both colour sets are collections
  edited in the Object Inspector and stored when they differ from the defaults.

  Geometry: one routine (BuildLayout) lays the entries out, and painting, hit-testing, the
  keyboard and the hints all read the rectangles it gives. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages,
  BGRABitmapTypes, BGRACanvas2D,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.ColorGrid;

type
  { The colour item and set live in tyControls.ColorGrid (TTyColorGrid holds its cells in the
    same collection); named here too so a unit that uses only the palette can name them. }
  TTyColorItem = tyControls.ColorGrid.TTyColorItem;
  TTyColorItems = tyControls.ColorGrid.TTyColorItems;

  TTyColorPaletteSection = (cpsAutomatic, cpsNoColor, cpsTheme, cpsStandard, cpsRecent,
    cpsMoreColors);
  TTyColorPaletteSections = set of TTyColorPaletteSection;

  TTyColorPickedEvent = procedure(Sender: TObject; AColor: TColor) of object;
  { Before the library's colour dialog. AColor comes in as the colour to start from; set
    AHandled to skip the library's dialog, and AAccepted (with AColor) to pick a colour. }
  TTyMoreColorsEvent = procedure(Sender: TObject; var AColor: TColor;
    var AHandled, AAccepted: Boolean) of object;

  { One entry of the card as laid out: a text row (Automatic, No Color, More Colors) or a
    swatch. Rect is in client px, already mirrored for right to left. }
  TTyColorPaletteEntry = record
    Kind: TTyColorPaletteSection;
    Color: TColor;
    Rect: TRect;
    { The swatch drawn in a text row (Automatic, No Color); empty for More Colors. For a
      swatch entry the same as Rect. }
    Swatch: TRect;
    { The keyboard's rows: entries with the same NavRow are one row, NavCol counts along it
      in reading order. }
    NavRow, NavCol: Integer;
    { Theme colours: 0 for the base row, 1..VariantRows for the variants. }
    VariantRow: Integer;
    { The index in ThemeColors / StandardColors / the recent colours; -1 for a text row. }
    ItemIndex: Integer;
  end;
  TTyColorPaletteEntries = array of TTyColorPaletteEntry;

  { A caption or a rule the card draws that is not an entry. }
  TTyColorPaletteLabel = record
    Rect: TRect;
    Text: string;
    IsRule: Boolean;
  end;
  TTyColorPaletteLabels = array of TTyColorPaletteLabel;

  { The theme colours' variant rows, one strip per column (drawn with one outline). }
  TTyColorPaletteStrips = array of TRect;

  TTyCustomColorPalette = class(TTyCustomControl)
  private
    FSections: TTyColorPaletteSections;
    FThemeColors: TTyColorItems;
    FStandardColors: TTyColorItems;
    FRecent: array of TColor;
    FVariantRows: Integer;
    FColumns: Integer;
    FSelectedColor: TColor;
    FAutomaticCaption, FNoColorCaption, FThemeCaption, FStandardCaption,
      FRecentCaption, FMoreColorsCaption: TTranslateString;
    FShowSwatchHints: Boolean;
    FHotIndex: Integer;
    FDownIndex: Integer;
    FFocusIndex: Integer;
    { The column the user last chose (Left, Right, Home, End, a click, entering the card);
      Up and Down go back to it whenever a row is wide enough, and a narrower row they pass
      through does not change it. -1 = take the focused entry's column. }
    FWantCol: Integer;
    { The layout cache (BuildLayout) and how often it was computed (LayoutBuilds). }
    FLayValid: Boolean;
    FLayPPI, FLayWidth, FLayInset: Integer;
    FLayRTL: Boolean;
    FLayEntries: TTyColorPaletteEntries;
    FLayLabels: TTyColorPaletteLabels;
    FLayStrips: TTyColorPaletteStrips;
    FLayHeight: Integer;
    FLayoutBuilds: Integer;
    FOnChange: TNotifyEvent;
    FOnColorPicked: TTyColorPickedEvent;
    FOnMoreColors: TTyMoreColorsEvent;
    procedure SetSections(AValue: TTyColorPaletteSections);
    procedure SetThemeColors(AValue: TTyColorItems);
    procedure SetStandardColors(AValue: TTyColorItems);
    procedure SetVariantRows(AValue: Integer);
    procedure SetColumns(AValue: Integer);
    procedure SetSelectedColor(AValue: TColor);
    procedure SetAutomaticCaption(const AValue: TTranslateString);
    procedure SetNoColorCaption(const AValue: TTranslateString);
    procedure SetThemeCaption(const AValue: TTranslateString);
    procedure SetStandardCaption(const AValue: TTranslateString);
    procedure SetRecentCaption(const AValue: TTranslateString);
    procedure SetMoreColorsCaption(const AValue: TTranslateString);
    function IsThemeColorsStored: Boolean;
    function IsStandardColorsStored: Boolean;
    function IsSectionsStored: Boolean;
    procedure ColorsChanged(Sender: TObject);
    procedure LayoutChanged;
    procedure SetHotIndex(AValue: Integer);
    procedure MoveFocus(AIndex: Integer);
  protected
    function GetStyleTypeKey: string; override;   // 'TyColorPalette', child of 'TyPanel'
    { Lays the card out at APPI for a client AWidth wide, left to right or mirrored: the
      entries, the captions and rules, the variant strips, and the height it all takes. }
    procedure BuildLayout(APPI, AWidth: Integer; ARightToLeft: Boolean;
      out AEntries: TTyColorPaletteEntries; out ALabels: TTyColorPaletteLabels;
      out AStrips: TTyColorPaletteStrips; out AHeight: Integer);
    { What BuildLayout hands out: computed once, kept until something it reads changes --
      the PPI, the width, the direction or the border inset it is asked for (the key), or
      the sections, colours, columns, variant rows, captions, recent colours or style
      (LayoutChanged, StyleLayoutChanged drop it). }
    procedure ComputeLayout(APPI, AWidth: Integer; ARightToLeft: Boolean;
      out AEntries: TTyColorPaletteEntries; out ALabels: TTyColorPaletteLabels;
      out AStrips: TTyColorPaletteStrips; out AHeight: Integer);
    { The card's natural width at APPI: the swatch rows, or a caption when it is wider. }
    function NaturalWidth(APPI: Integer): Integer;
    { The weight the section captions are drawn and measured with: the token
      --colorpalette-caption-weight (100..900) when the theme or StyleOverride sets one, else
      the card's own weight. Not bold by default: bold text of a caption's length drawn on a
      2x device canvas comes out narrower than at twice the PPI (the device-scale sweep). }
    function CaptionWeight(const AStyle: TTyStyleSet): Integer;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { The DPI pass leaves the axes AutoSize decides alone (ShouldAutoAdjust), counting on
      LCL's autosizing to come by -- which it does not while the form has no handle (a form
      scaled before it is shown). With AutoSize on, the card takes its preferred size at the
      new PPI here, so its box follows the PPI either way. }
    procedure DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy;
      const AXProportion, AYProportion: Double); override;
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure CMHintShow(var Message: TLMessage); message CM_HINTSHOW;
    procedure StyleLayoutChanged; override;
    { Runs an entry as a click on it does: picks its colour, or runs More Colors. }
    procedure ActivateEntry(AIndex: Integer); virtual;
    { The library's colour dialog, starting from AColor; True when the user accepted one.
      Virtual: a descendant (or a test) asks some other way. }
    function RunColorDialog(var AColor: TColor): Boolean; virtual;
    procedure DoChange; virtual;
    procedure DoColorPicked(AColor: TColor); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Draws the card into ARect of ACanvas at APPI (what Paint does; also for off-screen
      pictures and tests). }
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { Pick as a click does: sets SelectedColor, fires OnChange if it changed, then
      OnColorPicked. }
    procedure PickColor(AColor: TColor);
    { Puts AColor at the front of the recent colours: no duplicates, at most Columns.
      clDefault, clNone and system colours are not added. }
    procedure AddRecentColor(AColor: TColor);
    procedure ClearRecentColors;
    function RecentColorCount: Integer;
    { The recent colour at AIndex (0 = the latest); clNone outside. }
    function RecentColor(AIndex: Integer): TColor;
    { Run "More Colors..." as a click on it does: OnMoreColors first, then, unless it handled
      the request, the library's colour dialog. An accepted colour goes to the front of the
      recent colours and is picked. }
    procedure ChooseMoreColors;
    { The geometry at the control's own size and PPI, for tests and hosts. Painting and
      hit-testing read the same rectangles. }
    function EntryCount: Integer;
    { The entry at client point (X, Y); -1 between entries and outside. }
    function EntryAt(X, Y: Integer): Integer;
    function EntryRect(AIndex: Integer): TRect;
    { The colour the entry reports: clDefault for Automatic, clNone for No Color and for
      More Colors (which reports what the dialog gives). }
    function EntryColor(AIndex: Integer): TColor;
    function EntryKind(AIndex: Integer): TTyColorPaletteSection;
    { The hint the entry's swatch shows: its item's Hint, else its '#RRGGBB' (clDefault /
      clNone: the Automatic / No Color caption); a variant shows its BASE colour's text and
      the row's name ('#156082, Lighter 80%'). '' for the text rows, which show their
      caption, and when ShowSwatchHints is off. }
    function EntryHint(AIndex: Integer): string;
    { The entry SelectedColor marks: the first match in reading order; -1 when none. }
    function SelectedEntry: Integer;
    { The entry the keyboard is on; -1 before the card has had the focus. }
    function FocusedEntry: Integer;
    { The entry under the pointer; -1 when none. }
    function HotEntry: Integer;
    { How many times the layout has been computed (test seam for the cache). }
    function LayoutBuilds: Integer;
    { The caption text a row or section shows: its property, or the library's text. }
    function CaptionText(ASection: TTyColorPaletteSection): string;

    property TabStop default True;
    property AutoSize default True;
    property Sections: TTyColorPaletteSections read FSections write SetSections
      stored IsSectionsStored;
    property ThemeColors: TTyColorItems read FThemeColors write SetThemeColors
      stored IsThemeColorsStored;
    property StandardColors: TTyColorItems read FStandardColors write SetStandardColors
      stored IsStandardColorsStored;
    { How many rows of lighter and darker variants show under the theme colours; 0..5. }
    property VariantRows: Integer read FVariantRows write SetVariantRows default 5;
    { Swatches per row; at least 1. Also the most recent colours kept. }
    property Columns: Integer read FColumns write SetColumns default 10;
    { The colour the card marks. clDefault marks Automatic, clNone marks No Color. Writing it
      marks and repaints; OnChange fires when it changes. }
    property SelectedColor: TColor read FSelectedColor write SetSelectedColor default clDefault;
    { '' = the library's text. }
    property AutomaticCaption: TTranslateString read FAutomaticCaption write SetAutomaticCaption;
    property NoColorCaption: TTranslateString read FNoColorCaption write SetNoColorCaption;
    property ThemeCaption: TTranslateString read FThemeCaption write SetThemeCaption;
    property StandardCaption: TTranslateString read FStandardCaption write SetStandardCaption;
    property RecentCaption: TTranslateString read FRecentCaption write SetRecentCaption;
    property MoreColorsCaption: TTranslateString read FMoreColorsCaption write SetMoreColorsCaption;
    { Each swatch shows its own hint (when the control shows hints at all: ShowHint). }
    property ShowSwatchHints: Boolean read FShowSwatchHints write FShowSwatchHints default True;
    { SelectedColor changed. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { The user picked a colour -- also the one already selected. }
    property OnColorPicked: TTyColorPickedEvent read FOnColorPicked write FOnColorPicked;
    { "More Colors..." was chosen; before the library's dialog. }
    property OnMoreColors: TTyMoreColorsEvent read FOnMoreColors write FOnMoreColors;
  end;

  { TTyColorPalette publishes TTyCustomColorPalette's properties; everything lives in
    TTyCustomColorPalette. }
  TTyColorPalette = class(TTyCustomColorPalette)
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
    property Align;
    property Anchors;
    property Sections;
    property ThemeColors;
    property StandardColors;
    property VariantRows;
    property Columns;
    property SelectedColor;
    property AutomaticCaption;
    property NoColorCaption;
    property ThemeCaption;
    property StandardCaption;
    property RecentCaption;
    property MoreColorsCaption;
    property ShowSwatchHints;
    property OnChange;
    property OnColorPicked;
    property OnMoreColors;
  end;

const
  TyColorPaletteDefaultSections: TTyColorPaletteSections =
    [cpsAutomatic, cpsTheme, cpsStandard, cpsRecent, cpsMoreColors];

{ The default theme colours (Office's current theme) and standard colours, as TColor. }
type
  TTyColorArray = tyControls.ColorGrid.TTyColorArray;

function TyColorPaletteDefaultThemeColors: TTyColorArray;
function TyColorPaletteDefaultStandardColors: TTyColorArray;

implementation

uses
  Math, tyControls.ColorMath, tyControls.StyleModel, tyControls.StrConsts,
  tyControls.Dialogs.Color;

const
  { RRGGBB }
  CDefaultTheme: array[0..9] of LongWord = (
    $FFFFFF, $000000, $E8E8E8, $0E2841, $156082, $E97132, $196B24, $0F9ED5, $A02B93, $4EA72E);
  CDefaultStandard: array[0..9] of LongWord = (
    $C00000, $FF0000, $FFC000, $FFFF00, $92D050, $00B050, $00B0F0, $0070C0, $002060, $7030A0);

  { Logical px defaults of the layout tokens (themes/light.tycss holds the same). }
  CSwatchSize = 16;
  CGap = 4;
  CSectionGap = 8;
  CPadding = 8;
  CRowHeight = 26;

function FromRGB(const ARGB: array of LongWord): TTyColorArray;
var i: Integer;
begin
  Result := nil;
  SetLength(Result, Length(ARGB));
  for i := 0 to High(ARGB) do
    Result[i] := RGBToColor((ARGB[i] shr 16) and $FF, (ARGB[i] shr 8) and $FF, ARGB[i] and $FF);
end;

function TyColorPaletteDefaultThemeColors: TTyColorArray;
begin
  Result := FromRGB(CDefaultTheme);
end;

function TyColorPaletteDefaultStandardColors: TTyColorArray;
begin
  Result := FromRGB(CDefaultStandard);
end;

function SolidFill(AColor: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := AColor;
end;

function IsRealColor(AColor: TColor): Boolean;
begin
  Result := (AColor and TColor($FF000000)) = 0;
end;

{ clDefault or clNone: a meaning, not a colour. }
function IsSentinel(AColor: TColor): Boolean;
begin
  Result := (AColor = clDefault) or (AColor = clNone);
end;

{ TTyCustomColorPalette }

constructor TTyCustomColorPalette.Create(AOwner: TComponent);
var
  w, h: Integer;
begin
  inherited Create(AOwner);
  { A picker: Tab reaches it, a click focuses it. One tab stop for the whole card. }
  TabStop := True;
  FSections := TyColorPaletteDefaultSections;
  FVariantRows := 5;
  FColumns := 10;
  FSelectedColor := clDefault;
  FShowSwatchHints := True;
  FHotIndex := -1;
  FDownIndex := -1;
  FFocusIndex := -1;
  FWantCol := -1;
  FThemeColors := TTyColorItems.Create(Self);
  FThemeColors.AssignColors(TyColorPaletteDefaultThemeColors);
  FThemeColors.OnChange := @ColorsChanged;
  FStandardColors := TTyColorItems.Create(Self);
  FStandardColors.AssignColors(TyColorPaletteDefaultStandardColors);
  FStandardColors.OnChange := @ColorsChanged;
  { The size a new card has before any layout pass: its preferred size at 96 PPI, computed
    rather than written down, so a card dropped on a form does not jump when AutoSize first
    runs (and the number follows the tokens and the captions). }
  w := 0;
  h := 0;
  CalculatePreferredSize(w, h, False);
  SetBounds(Left, Top, w, h);
  AutoSize := True;
end;

destructor TTyCustomColorPalette.Destroy;
begin
  FThemeColors.OnChange := nil;
  FStandardColors.OnChange := nil;
  FreeAndNil(FThemeColors);
  FreeAndNil(FStandardColors);
  inherited Destroy;
end;

function TTyCustomColorPalette.GetStyleTypeKey: string;
begin
  Result := 'TyColorPalette';
end;

{ ---- properties ---- }

procedure TTyCustomColorPalette.LayoutChanged;
begin
  FLayValid := False;
  InvalidatePreferredSize;
  AdjustSize;
  Invalidate;
end;

procedure TTyCustomColorPalette.ColorsChanged(Sender: TObject);
begin
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetSections(AValue: TTyColorPaletteSections);
begin
  if FSections = AValue then Exit;
  FSections := AValue;
  LayoutChanged;
end;

function TTyCustomColorPalette.IsSectionsStored: Boolean;
begin
  Result := FSections <> TyColorPaletteDefaultSections;
end;

procedure TTyCustomColorPalette.SetThemeColors(AValue: TTyColorItems);
begin
  FThemeColors.Assign(AValue);
end;

procedure TTyCustomColorPalette.SetStandardColors(AValue: TTyColorItems);
begin
  FStandardColors.Assign(AValue);
end;

function TTyCustomColorPalette.IsThemeColorsStored: Boolean;
begin
  Result := not FThemeColors.SameColors(TyColorPaletteDefaultThemeColors);
end;

function TTyCustomColorPalette.IsStandardColorsStored: Boolean;
begin
  Result := not FStandardColors.SameColors(TyColorPaletteDefaultStandardColors);
end;

procedure TTyCustomColorPalette.SetVariantRows(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, 5);
  if FVariantRows = AValue then Exit;
  FVariantRows := AValue;
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetColumns(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FColumns = AValue then Exit;
  FColumns := AValue;
  if Length(FRecent) > FColumns then SetLength(FRecent, FColumns);
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetSelectedColor(AValue: TColor);
begin
  if FSelectedColor = AValue then Exit;
  FSelectedColor := AValue;
  Invalidate;
  if not (csLoading in ComponentState) then DoChange;
end;

procedure TTyCustomColorPalette.SetAutomaticCaption(const AValue: TTranslateString);
begin
  if FAutomaticCaption = AValue then Exit;
  FAutomaticCaption := AValue;
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetNoColorCaption(const AValue: TTranslateString);
begin
  if FNoColorCaption = AValue then Exit;
  FNoColorCaption := AValue;
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetThemeCaption(const AValue: TTranslateString);
begin
  if FThemeCaption = AValue then Exit;
  FThemeCaption := AValue;
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetStandardCaption(const AValue: TTranslateString);
begin
  if FStandardCaption = AValue then Exit;
  FStandardCaption := AValue;
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetRecentCaption(const AValue: TTranslateString);
begin
  if FRecentCaption = AValue then Exit;
  FRecentCaption := AValue;
  LayoutChanged;
end;

procedure TTyCustomColorPalette.SetMoreColorsCaption(const AValue: TTranslateString);
begin
  if FMoreColorsCaption = AValue then Exit;
  FMoreColorsCaption := AValue;
  LayoutChanged;
end;

function TTyCustomColorPalette.CaptionText(ASection: TTyColorPaletteSection): string;
begin
  case ASection of
    cpsAutomatic:  Result := FAutomaticCaption;
    cpsNoColor:    Result := FNoColorCaption;
    cpsTheme:      Result := FThemeCaption;
    cpsStandard:   Result := FStandardCaption;
    cpsRecent:     Result := FRecentCaption;
    cpsMoreColors: Result := FMoreColorsCaption;
  end;
  if Result <> '' then Exit;
  case ASection of
    cpsAutomatic:  Result := rsColorPaletteAutomatic;
    cpsNoColor:    Result := rsColorPaletteNoColor;
    cpsTheme:      Result := rsColorPaletteTheme;
    cpsStandard:   Result := rsColorPaletteStandard;
    cpsRecent:     Result := rsColorPaletteRecent;
    cpsMoreColors: Result := rsColorPaletteMore;
  end;
end;

{ ---- recent colours ---- }

procedure TTyCustomColorPalette.AddRecentColor(AColor: TColor);
var i, j: Integer;
begin
  if not IsRealColor(AColor) then Exit;
  { Out with an equal one, so it moves to the front instead of showing twice. }
  for i := High(FRecent) downto 0 do
    if FRecent[i] = AColor then
    begin
      for j := i to High(FRecent) - 1 do FRecent[j] := FRecent[j + 1];
      SetLength(FRecent, Length(FRecent) - 1);
    end;
  SetLength(FRecent, Length(FRecent) + 1);
  for j := High(FRecent) downto 1 do FRecent[j] := FRecent[j - 1];
  FRecent[0] := AColor;
  if Length(FRecent) > FColumns then SetLength(FRecent, FColumns);
  LayoutChanged;
end;

procedure TTyCustomColorPalette.ClearRecentColors;
begin
  if FRecent = nil then Exit;
  FRecent := nil;
  LayoutChanged;
end;

function TTyCustomColorPalette.RecentColorCount: Integer;
begin
  Result := Length(FRecent);
end;

function TTyCustomColorPalette.RecentColor(AIndex: Integer): TColor;
begin
  if (AIndex >= 0) and (AIndex <= High(FRecent)) then
    Result := FRecent[AIndex]
  else
    Result := clNone;
end;

{ ---- layout ---- }

procedure TTyCustomColorPalette.BuildLayout(APPI, AWidth: Integer; ARightToLeft: Boolean;
  out AEntries: TTyColorPaletteEntries; out ALabels: TTyColorPaletteLabels;
  out AStrips: TTyColorPaletteStrips; out AHeight: Integer);
begin
  if not (FLayValid and (FLayPPI = APPI) and (FLayWidth = AWidth) and (FLayRTL = ARightToLeft)
    and (FLayInset = BorderInsetPx)) then
  begin
    ComputeLayout(APPI, AWidth, ARightToLeft, FLayEntries, FLayLabels, FLayStrips, FLayHeight);
    FLayPPI := APPI;
    FLayWidth := AWidth;
    FLayRTL := ARightToLeft;
    FLayInset := BorderInsetPx;
    FLayValid := True;
  end;
  { Dynamic arrays: handed out by reference count, so no copy is made. Callers only read. }
  AEntries := FLayEntries;
  ALabels := FLayLabels;
  AStrips := FLayStrips;
  AHeight := FLayHeight;
end;

function TTyCustomColorPalette.LayoutBuilds: Integer;
begin
  Result := FLayoutBuilds;
end;

procedure TTyCustomColorPalette.ComputeLayout(APPI, AWidth: Integer; ARightToLeft: Boolean;
  out AEntries: TTyColorPaletteEntries; out ALabels: TTyColorPaletteLabels;
  out AStrips: TTyColorPaletteStrips; out AHeight: Integer);
var
  sw, gap, secGap, pad, rowH, y, x0, contentW, navRow, i, r, n, col, stripTop: Integer;
  anyBlock: Boolean;

  function Px(ALogical: Integer): Integer;
  begin
    Result := MulDiv(ALogical, APPI, 96);
  end;

  procedure AddEntry(AKind: TTyColorPaletteSection; AColor: TColor; const ARect, ASwatch: TRect;
    ANavCol, AVariantRow, AItemIndex: Integer);
  var k: Integer;
  begin
    k := Length(AEntries);
    SetLength(AEntries, k + 1);
    AEntries[k].Kind := AKind;
    AEntries[k].Color := AColor;
    AEntries[k].Rect := ARect;
    AEntries[k].Swatch := ASwatch;
    AEntries[k].NavRow := navRow;
    AEntries[k].NavCol := ANavCol;
    AEntries[k].VariantRow := AVariantRow;
    AEntries[k].ItemIndex := AItemIndex;
  end;

  procedure AddLabel(const ARect: TRect; const AText: string; AIsRule: Boolean);
  var k: Integer;
  begin
    k := Length(ALabels);
    SetLength(ALabels, k + 1);
    ALabels[k].Rect := ARect;
    ALabels[k].Text := AText;
    ALabels[k].IsRule := AIsRule;
  end;

  { A gap before every block but the first. }
  procedure StartBlock;
  begin
    if anyBlock then Inc(y, secGap);
    anyBlock := True;
  end;

  procedure TextRow(AKind: TTyColorPaletteSection; AColor: TColor; AWithSwatch: Boolean);
  var row, swr: TRect;
  begin
    row := Rect(x0, y, x0 + contentW, y + rowH);
    if AWithSwatch then
      swr := Rect(x0 + gap, y + (rowH - sw) div 2, x0 + gap + sw, y + (rowH - sw) div 2 + sw)
    else
      swr := Rect(0, 0, 0, 0);
    AddEntry(AKind, AColor, row, swr, 0, 0, -1);
    Inc(navRow);
    Inc(y, rowH);
  end;

  procedure Caption(ASection: TTyColorPaletteSection);
  begin
    AddLabel(Rect(x0, y, x0 + contentW, y + rowH), CaptionText(ASection), False);
    Inc(y, rowH);
  end;

  function SwatchAt(ACol: Integer): TRect;
  begin
    Result := Rect(x0 + ACol * (sw + gap), y, x0 + ACol * (sw + gap) + sw, y + sw);
  end;

  { AColors laid out in rows of FColumns, gap between rows. }
  procedure SwatchRows(AKind: TTyColorPaletteSection; AItems: TTyColorItems;
    const ARecent: array of TColor; AFromItems: Boolean);
  var k, cnt: Integer; c: TColor; rr: TRect;
  begin
    if AFromItems then cnt := AItems.Count else cnt := Length(ARecent);
    for k := 0 to cnt - 1 do
    begin
      if (k > 0) and (k mod FColumns = 0) then
      begin
        Inc(y, sw + gap);
        Inc(navRow);
      end;
      if AFromItems then c := AItems[k].Color else c := ARecent[k];
      rr := SwatchAt(k mod FColumns);
      AddEntry(AKind, c, rr, rr, k mod FColumns, 0, k);
    end;
    Inc(y, sw);
    Inc(navRow);
  end;

begin
  Inc(FLayoutBuilds);
  AEntries := nil;
  ALabels := nil;
  AStrips := nil;
  sw := Px(Max(1, StyleMetric('--colorpalette-swatch-size', CSwatchSize)));
  gap := Px(Max(0, StyleMetric('--colorpalette-gap', CGap)));
  secGap := Px(Max(0, StyleMetric('--colorpalette-section-gap', CSectionGap)));
  pad := Px(Max(0, StyleMetric('--colorpalette-padding', CPadding))) + BorderInsetPx;
  rowH := Px(Max(1, StyleMetric('--colorpalette-row-height', CRowHeight)));
  if sw < 1 then sw := 1;
  if rowH < 1 then rowH := 1;
  x0 := pad;
  { Text rows and captions run across what the card has; at least the swatch rows' width,
    so a narrower card clips them rather than squeezing them to nothing. }
  contentW := Max(FColumns * sw + (FColumns - 1) * gap, AWidth - 2 * pad);
  y := pad;
  navRow := 0;
  anyBlock := False;

  if (cpsAutomatic in FSections) or (cpsNoColor in FSections) then
  begin
    StartBlock;
    if cpsAutomatic in FSections then TextRow(cpsAutomatic, clDefault, True);
    if cpsNoColor in FSections then TextRow(cpsNoColor, clNone, True);
  end;

  if (cpsTheme in FSections) and (FThemeColors.Count > 0) then
  begin
    StartBlock;
    Caption(cpsTheme);
    { In chunks of Columns colours: a chunk's base row, the wider gap, its variant rows
      packed tight; then the next chunk. Each variant sits under its own base colour, and the
      keyboard and "first match" read across before down. Between two chunks: the section
      gap when they have variants (it parts one block of strips from the next base row), the
      row gap when they have none (base rows then read as one set). }
    n := FThemeColors.Count;
    for r := 0 to (n - 1) div FColumns do
    begin
      if r > 0 then
        if FVariantRows > 0 then Inc(y, secGap) else Inc(y, gap);
      for col := 0 to FColumns - 1 do
      begin
        i := r * FColumns + col;
        if i >= n then Break;
        AddEntry(cpsTheme, FThemeColors[i].Color, SwatchAt(col), SwatchAt(col), col, 0, i);
      end;
      Inc(y, sw);
      Inc(navRow);
      if FVariantRows > 0 then
      begin
        Inc(y, secGap);
        stripTop := y;
        for i := 1 to FVariantRows do
        begin
          for col := 0 to FColumns - 1 do
          begin
            if r * FColumns + col >= n then Break;
            AddEntry(cpsTheme, TyColorVariant(FThemeColors[r * FColumns + col].Color, i),
              SwatchAt(col), SwatchAt(col), col, i, r * FColumns + col);
          end;
          Inc(y, sw);
          Inc(navRow);
        end;
        for col := 0 to FColumns - 1 do
        begin
          if r * FColumns + col >= n then Break;
          SetLength(AStrips, Length(AStrips) + 1);
          AStrips[High(AStrips)] := Rect(x0 + col * (sw + gap), stripTop,
            x0 + col * (sw + gap) + sw, y);
        end;
      end;
    end;
  end;

  if (cpsStandard in FSections) and (FStandardColors.Count > 0) then
  begin
    StartBlock;
    Caption(cpsStandard);
    SwatchRows(cpsStandard, FStandardColors, [], True);
  end;

  if (cpsRecent in FSections) and (Length(FRecent) > 0) then
  begin
    StartBlock;
    Caption(cpsRecent);
    SwatchRows(cpsRecent, nil, FRecent, False);
  end;

  if cpsMoreColors in FSections then
  begin
    if anyBlock then
    begin
      { The rule in the middle of the gap above the row. }
      Inc(y, secGap div 2);
      AddLabel(Rect(x0, y, x0 + contentW, y + Max(1, Px(1))), '', True);
      Inc(y, secGap - secGap div 2);
    end;
    anyBlock := True;
    TextRow(cpsMoreColors, clNone, False);
  end;

  AHeight := y + pad;

  if ARightToLeft then
  begin
    for i := 0 to High(AEntries) do
    begin
      AEntries[i].Rect := TyMirrorRectX(AEntries[i].Rect, AWidth);
      if not IsRectEmpty(AEntries[i].Swatch) then
        AEntries[i].Swatch := TyMirrorRectX(AEntries[i].Swatch, AWidth);
    end;
    for i := 0 to High(ALabels) do
      ALabels[i].Rect := TyMirrorRectX(ALabels[i].Rect, AWidth);
    for i := 0 to High(AStrips) do
      AStrips[i] := TyMirrorRectX(AStrips[i], AWidth);
  end;
end;

function TTyCustomColorPalette.CaptionWeight(const AStyle: TTyStyleSet): Integer;
var w: Integer;
begin
  w := StyleMetric('--colorpalette-caption-weight', 0);
  if (w >= 100) and (w <= 1000) then
    { The style's italic / underline flags stay; only the weight is the token's. }
    Result := (AStyle.FontWeight and not TyFontWeightMask) or w
  else
    Result := AStyle.FontWeight;
end;

function TTyCustomColorPalette.NaturalWidth(APPI: Integer): Integer;
var
  st: TTyStyleSet;
  sw, gap, pad, w, tw, bold: Integer;
  s: TTyColorPaletteSection;

  function Px(ALogical: Integer): Integer;
  begin
    Result := MulDiv(ALogical, APPI, 96);
  end;

  function TextW(const AText: string; AWeight: Integer): Integer;
  var bw, bh: Integer;
  begin
    TyMeasureTextBlock(AText, st.FontName, ResolveFontSize(st), AWeight, APPI, 0, 0, bw, bh);
    Result := Max(bw, TyMeasureRenderedTextWidth(AText, st.FontName, ResolveFontSize(st),
      AWeight, APPI));
  end;

begin
  st := CurrentStyle;
  sw := Px(Max(1, StyleMetric('--colorpalette-swatch-size', CSwatchSize)));
  gap := Px(Max(0, StyleMetric('--colorpalette-gap', CGap)));
  pad := Px(Max(0, StyleMetric('--colorpalette-padding', CPadding))) + BorderInsetPx;
  bold := CaptionWeight(st);   // as RenderTo draws the captions
  w := FColumns * sw + (FColumns - 1) * gap;
  for s := Low(TTyColorPaletteSection) to High(TTyColorPaletteSection) do
  begin
    if not (s in FSections) then Continue;
    case s of
      cpsAutomatic, cpsNoColor, cpsMoreColors:
        { The swatch slot (gap, swatch, two gaps), the text, a gap. }
        tw := gap + sw + 2 * gap + TextW(CaptionText(s), st.FontWeight) + gap;
      cpsTheme:
        if FThemeColors.Count > 0 then tw := TextW(CaptionText(s), bold) else tw := 0;
      cpsStandard:
        if FStandardColors.Count > 0 then tw := TextW(CaptionText(s), bold) else tw := 0;
      cpsRecent:
        if Length(FRecent) > 0 then tw := TextW(CaptionText(s), bold) else tw := 0;
    else
      tw := 0;
    end;
    if tw > w then w := tw;
  end;
  Result := w + 2 * pad;
end;

procedure TTyCustomColorPalette.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  ppi, h: Integer;
  e: TTyColorPaletteEntries;
  l: TTyColorPaletteLabels;
  s: TTyColorPaletteStrips;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  PreferredWidth := NaturalWidth(ppi);
  BuildLayout(ppi, PreferredWidth, False, e, l, s, h);
  PreferredHeight := h;
end;

procedure TTyCustomColorPalette.DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy;
  const AXProportion, AYProportion: Double);
var
  w, h: Integer;
begin
  inherited DoAutoAdjustLayout(AMode, AXProportion, AYProportion);
  { Only a free-standing AutoSize card: without AutoSize the DPI pass has scaled the size
    already, and an aligned card's size is its parent's to give. }
  if not AutoSize or (Align <> alNone) then Exit;
  w := 0;
  h := 0;
  CalculatePreferredSize(w, h, True);
  if (w > 0) and (h > 0) then
  begin
    InvalidatePreferredSize;
    SetBounds(Left, Top, w, h);
  end;
end;

procedure TTyCustomColorPalette.StyleLayoutChanged;
begin
  FLayValid := False;
  inherited StyleLayoutChanged;
  InvalidatePreferredSize;
  AdjustSize;
end;

{ ---- geometry for hosts and tests ---- }

function TTyCustomColorPalette.EntryCount: Integer;
var e: TTyColorPaletteEntries; l: TTyColorPaletteLabels; s: TTyColorPaletteStrips; h: Integer;
begin
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  Result := Length(e);
end;

function TTyCustomColorPalette.EntryAt(X, Y: Integer): Integer;
var e: TTyColorPaletteEntries; l: TTyColorPaletteLabels; s: TTyColorPaletteStrips;
  h, i: Integer;
begin
  Result := -1;
  if (X < 0) or (Y < 0) or (X >= ClientWidth) or (Y >= ClientHeight) then Exit;
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  for i := 0 to High(e) do
    if PtInRect(e[i].Rect, Point(X, Y)) then Exit(i);
end;

function TTyCustomColorPalette.EntryRect(AIndex: Integer): TRect;
var e: TTyColorPaletteEntries; l: TTyColorPaletteLabels; s: TTyColorPaletteStrips; h: Integer;
begin
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  if (AIndex >= 0) and (AIndex <= High(e)) then Result := e[AIndex].Rect
  else Result := Rect(0, 0, 0, 0);
end;

function TTyCustomColorPalette.EntryColor(AIndex: Integer): TColor;
var e: TTyColorPaletteEntries; l: TTyColorPaletteLabels; s: TTyColorPaletteStrips; h: Integer;
begin
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  if (AIndex >= 0) and (AIndex <= High(e)) then Result := e[AIndex].Color
  else Result := clNone;
end;

function TTyCustomColorPalette.EntryKind(AIndex: Integer): TTyColorPaletteSection;
var e: TTyColorPaletteEntries; l: TTyColorPaletteLabels; s: TTyColorPaletteStrips; h: Integer;
begin
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  if (AIndex >= 0) and (AIndex <= High(e)) then Result := e[AIndex].Kind
  else Result := cpsMoreColors;
end;

function TTyCustomColorPalette.EntryHint(AIndex: Integer): string;
var e: TTyColorPaletteEntries; l: TTyColorPaletteLabels; s: TTyColorPaletteStrips; h: Integer;

  { A colour without a hint of its own: '#RRGGBB', or for clDefault / clNone in a set the
    name of the row that means the same (Automatic, No Color). }
  function ColorText(AColor: TColor): string;
  var r, g, b: Byte;
  begin
    if AColor = clDefault then Exit(CaptionText(cpsAutomatic));
    if AColor = clNone then Exit(CaptionText(cpsNoColor));
    RedGreenBlue(ColorToRGB(AColor), r, g, b);
    Result := Format('#%.2X%.2X%.2X', [r, g, b]);
  end;

begin
  Result := '';
  if not FShowSwatchHints then Exit;
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  if (AIndex < 0) or (AIndex > High(e)) then Exit;
  case e[AIndex].Kind of
    cpsTheme:
      begin
        { What the swatch IS: its base colour (the item's Hint, or the base's #RRGGBB), and
          for a variant the row -- "Blue, Accent 1, Lighter 40%", as office programs say. }
        Result := FThemeColors[e[AIndex].ItemIndex].Hint;
        if Result = '' then Result := ColorText(FThemeColors[e[AIndex].ItemIndex].Color);
        if (e[AIndex].VariantRow > 0) and
          (TyColorVariantName(FThemeColors[e[AIndex].ItemIndex].Color, e[AIndex].VariantRow) <> '') then
          Result := Result + ', ' +
            TyColorVariantName(FThemeColors[e[AIndex].ItemIndex].Color, e[AIndex].VariantRow);
      end;
    cpsStandard:
      begin
        Result := FStandardColors[e[AIndex].ItemIndex].Hint;
        if Result = '' then Result := ColorText(e[AIndex].Color);
      end;
    cpsRecent:
      Result := ColorText(e[AIndex].Color);
  else
    Result := '';
  end;
end;

function TTyCustomColorPalette.SelectedEntry: Integer;
var e: TTyColorPaletteEntries; l: TTyColorPaletteLabels; s: TTyColorPaletteStrips;
  h, i: Integer;
begin
  Result := -1;
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  { First the entry whose colour VALUE is SelectedColor: Automatic for clDefault, No Color for
    clNone, a swatch for its own value (a system colour too, and a set's clDefault / clNone
    item when the row of that name is off). More Colors is never marked. }
  for i := 0 to High(e) do
    if (e[i].Kind <> cpsMoreColors) and (e[i].Color = FSelectedColor) then Exit(i);
  { Then, for a real or system colour, the first swatch that shows the same RGB: clBtnFace
    selected marks an F0F0F0 swatch, and the other way round. The sentinels have no RGB. }
  if not IsSentinel(FSelectedColor) then
    for i := 0 to High(e) do
      if (e[i].Kind in [cpsTheme, cpsStandard, cpsRecent]) and not IsSentinel(e[i].Color)
        and (ColorToRGB(e[i].Color) = ColorToRGB(FSelectedColor)) then Exit(i);
end;

function TTyCustomColorPalette.FocusedEntry: Integer;
begin
  if FFocusIndex >= EntryCount then Result := EntryCount - 1 else Result := FFocusIndex;
end;

function TTyCustomColorPalette.HotEntry: Integer;
begin
  Result := FHotIndex;
end;

{ ---- picking ---- }

procedure TTyCustomColorPalette.DoChange;
begin
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyCustomColorPalette.DoColorPicked(AColor: TColor);
begin
  if Assigned(FOnColorPicked) then FOnColorPicked(Self, AColor);
end;

procedure TTyCustomColorPalette.PickColor(AColor: TColor);
begin
  SelectedColor := AColor;   // OnChange when it changed
  DoColorPicked(AColor);
end;

function TTyCustomColorPalette.RunColorDialog(var AColor: TColor): Boolean;
var a: Byte;
begin
  a := 255;
  Result := TySelectColor(rsColorButtonDialogTitle, AColor, a);
end;

procedure TTyCustomColorPalette.ChooseMoreColors;
var
  c: TColor;
  handled, accepted: Boolean;
begin
  if IsRealColor(FSelectedColor) then c := FSelectedColor else c := clBlack;
  handled := False;
  accepted := False;
  if Assigned(FOnMoreColors) then FOnMoreColors(Self, c, handled, accepted);
  if not handled then accepted := RunColorDialog(c);
  if not accepted then Exit;
  AddRecentColor(c);
  PickColor(c);
end;

procedure TTyCustomColorPalette.ActivateEntry(AIndex: Integer);
var
  e: TTyColorPaletteEntries;
  l: TTyColorPaletteLabels;
  s: TTyColorPaletteStrips;
  h: Integer;
begin
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  if (AIndex < 0) or (AIndex > High(e)) then Exit;
  if e[AIndex].Kind = cpsMoreColors then
    ChooseMoreColors
  else
    PickColor(e[AIndex].Color);
end;

{ ---- mouse ---- }

procedure TTyCustomColorPalette.SetHotIndex(AValue: Integer);
begin
  if FHotIndex = AValue then Exit;
  FHotIndex := AValue;
  Invalidate;
end;

procedure TTyCustomColorPalette.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FDownIndex := EntryAt(X, Y);
    if FDownIndex >= 0 then
    begin
      MoveFocus(FDownIndex);
      FWantCol := -1;   // the clicked entry's column is the chosen one
    end;
  end;
end;

procedure TTyCustomColorPalette.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if IsEnabled then SetHotIndex(EntryAt(X, Y)) else SetHotIndex(-1);
end;

procedure TTyCustomColorPalette.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var idx: Integer;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if (Button <> mbLeft) or not IsEnabled then Exit;
  idx := EntryAt(X, Y);
  { A pick is a press and a release on the same entry, as on a menu or a button. }
  if (idx >= 0) and (idx = FDownIndex) then
  begin
    FDownIndex := -1;
    ActivateEntry(idx);
  end
  else
    FDownIndex := -1;
end;

procedure TTyCustomColorPalette.MouseLeave;
begin
  inherited MouseLeave;
  SetHotIndex(-1);
end;

procedure TTyCustomColorPalette.CMHintShow(var Message: TLMessage);
var
  info: PHintInfo;
  idx: Integer;
  txt: string;
begin
  info := PHintInfo(Message.LParam);
  if (info = nil) or not FShowSwatchHints then
  begin
    inherited;
    Exit;
  end;
  idx := EntryAt(info^.CursorPos.X, info^.CursorPos.Y);
  txt := EntryHint(idx);
  inherited;
  if txt <> '' then info^.HintStr := txt;
  { The rectangle ends where the answer would change, so moving onto another entry asks
    again: the entry's own rectangle over an entry; over a gap (the padding, between
    sections or swatches) the pointer's own pixel, which holds no entry. }
  if idx >= 0 then
    info^.CursorRect := EntryRect(idx)
  else
    info^.CursorRect := Rect(info^.CursorPos.X, info^.CursorPos.Y,
      info^.CursorPos.X + 1, info^.CursorPos.Y + 1);
end;

{ ---- keyboard ---- }

procedure TTyCustomColorPalette.MoveFocus(AIndex: Integer);
begin
  if FFocusIndex = AIndex then Exit;
  FFocusIndex := AIndex;
  Invalidate;
end;

procedure TTyCustomColorPalette.DoEnter;
begin
  inherited DoEnter;
  if (FFocusIndex < 0) or (FFocusIndex >= EntryCount) then
  begin
    FFocusIndex := SelectedEntry;
    if (FFocusIndex < 0) and (EntryCount > 0) then FFocusIndex := 0;
    FWantCol := -1;
  end;
  Invalidate;
end;

procedure TTyCustomColorPalette.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TTyCustomColorPalette.KeyDown(var Key: Word; Shift: TShiftState);
var
  e: TTyColorPaletteEntries;
  l: TTyColorPaletteLabels;
  s: TTyColorPaletteStrips;
  h, cur, i, target, wantRow, best: Integer;
  fwd: Boolean;

  { The entry in row ARow at column ACol (the last one when the row is shorter). }
  function InRow(ARow, ACol: Integer): Integer;
  var k: Integer;
  begin
    Result := -1;
    for k := 0 to High(e) do
      if e[k].NavRow = ARow then
      begin
        Result := k;
        if e[k].NavCol >= ACol then Exit;
      end;
  end;

  { Up / Down keep FWantCol; every other move makes the target's column the wanted one. }
  procedure Choose(AIndex: Integer);
  begin
    target := AIndex;
    if (AIndex >= 0) and (AIndex <= High(e)) then FWantCol := e[AIndex].NavCol;
  end;

begin
  inherited KeyDown(Key, Shift);
  if (Key = 0) or not IsEnabled then Exit;
  BuildLayout(Font.PixelsPerInch, ClientWidth, IsRightToLeft, e, l, s, h);
  if Length(e) = 0 then Exit;
  cur := FFocusIndex;
  if (cur < 0) or (cur > High(e)) then cur := -1;
  target := -2;   // -2 = not a key of ours
  case Key of
    VK_LEFT, VK_RIGHT:
      begin
        { Reading order: Right moves on left to right, Left does right to left. }
        fwd := (Key = VK_RIGHT) <> IsRightToLeft;
        if cur < 0 then Choose(0)
        else if fwd then Choose(Min(cur + 1, High(e)))
        else Choose(Max(cur - 1, 0));
      end;
    VK_UP, VK_DOWN:
      begin
        if cur < 0 then Choose(0)
        else
        begin
          if FWantCol < 0 then FWantCol := e[cur].NavCol;
          if Key = VK_DOWN then wantRow := e[cur].NavRow + 1 else wantRow := e[cur].NavRow - 1;
          best := InRow(wantRow, FWantCol);
          if best >= 0 then target := best else target := cur;
        end;
      end;
    VK_HOME, VK_END:
      begin
        if ssCtrl in Shift then
        begin
          if Key = VK_HOME then Choose(0) else Choose(High(e));
        end
        else if cur < 0 then Choose(0)
        else
        begin
          best := cur;
          for i := 0 to High(e) do
            if e[i].NavRow = e[cur].NavRow then
            begin
              if Key = VK_HOME then begin best := i; Break; end
              else best := i;
            end;
          Choose(best);
        end;
      end;
    VK_RETURN, VK_SPACE:
      begin
        if cur >= 0 then ActivateEntry(cur);
        Key := 0;
        Exit;
      end;
  end;
  if target = -2 then Exit;
  MoveFocus(target);
  Key := 0;
end;

{ ---- paint ---- }

procedure TTyCustomColorPalette.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  st: TTyStyleSet;
  R, rr: TRect;
  e: TTyColorPaletteEntries;
  l: TTyColorPaletteLabels;
  s: TTyColorPaletteStrips;
  h, i, w, sel, bold, fs, textX: Integer;
  outline, ink, accent, hoverBg, focusInk, dim: TTyColor;
  rtl: Boolean;
  sr: TRect;
begin
  w := ARect.Right - ARect.Left;
  rtl := IsRightToLeft;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI, rtl);
    st := CurrentStyle;
    R := Rect(0, 0, w, ARect.Bottom - ARect.Top);
    DrawFrame(P, R, st);
    BuildLayout(APPI, w, rtl, e, l, s, h);
    outline := st.BorderColor;
    if TyAlphaOf(outline) = 0 then outline := st.TextColor;
    ink := st.TextColor;
    accent := StyleColor('--accent', TyRGB(59, 130, 246));
    focusInk := StyleColor('--focus-ring', accent);
    hoverBg := StyleColor('--surface-hover', TyRGBA(0, 0, 0, 16));
    { Disabled: the swatches mixed halfway toward the card's background (the theme's
      disabled style only greys the text, and the colours are data, not ink), the selection
      ring in the disabled text colour instead of the accent. }
    dim := 0;
    if not IsEnabled then
    begin
      if (st.Background.Kind = tfkSolid) and (TyAlphaOf(st.Background.Color) <> 0) then
        dim := st.Background.Color
      else
        dim := StyleColor('--surface', TyRGB(255, 255, 255));
      accent := ink;
    end;
    fs := ResolveFontSize(st);
    bold := CaptionWeight(st);

    { Captions and the rule. }
    for i := 0 to High(l) do
      if l[i].IsRule then
        P.FillBackground(l[i].Rect, SolidFill(outline), 0)
      else
        { No ellipsis: the card's natural width already holds the caption, and the renderer
          measuring a pixel wider at another device scale must not cut it to "Colo...". A
          caption wider than a card that was made narrower is clipped by the card. }
        P.DrawText(l[i].Rect, l[i].Text, st.FontName, fs, bold, ink, taLeftJustify,
          tlCenter, False);

    sel := SelectedEntry;
    for i := 0 to High(e) do
    begin
      case e[i].Kind of
        cpsAutomatic, cpsNoColor, cpsMoreColors:
          begin
            if (i = FHotIndex) and IsEnabled then
              P.FillBackground(e[i].Rect, SolidFill(hoverBg), 0);
            sr := e[i].Swatch;
            if e[i].Kind in [cpsAutomatic, cpsNoColor] then
              TyDrawColorSwatch(P, sr, e[i].Color, ink);
            if e[i].Kind = cpsNoColor then
              P.StrokeBorder(sr, 0, 1, outline);
            { The text after the swatch slot, so the three rows line up. }
            textX := MulDiv(Max(0, StyleMetric('--colorpalette-gap', CGap)), APPI, 96);
            textX := 3 * textX + MulDiv(Max(1, StyleMetric('--colorpalette-swatch-size',
              CSwatchSize)), APPI, 96);
            rr := e[i].Rect;
            if rtl then Dec(rr.Right, textX) else Inc(rr.Left, textX);
            P.DrawText(rr, CaptionText(e[i].Kind), st.FontName, fs, st.FontWeight, ink,
              taLeftJustify, tlCenter, True);
          end;
      else
        { A set's clDefault / clNone item draws as the Automatic / No Color swatch does. }
        TyDrawColorSwatch(P, e[i].Rect, e[i].Color, ink, dim);
        { Base, standard and recent swatches have their own outline; the variants share
          their column's (below). }
        if e[i].VariantRow = 0 then
          P.StrokeBorder(e[i].Rect, 0, 1, outline);
      end;
    end;
    for i := 0 to High(s) do
      P.StrokeBorder(s[i], 0, 1, outline);

    { The marks on top: hover, selection, keyboard focus. }
    for i := 0 to High(e) do
    begin
      if e[i].Kind in [cpsAutomatic, cpsNoColor, cpsMoreColors] then
        sr := e[i].Swatch
      else
        sr := e[i].Rect;
      if (i = FHotIndex) and IsEnabled and not IsRectEmpty(sr) and
        not (e[i].Kind in [cpsAutomatic, cpsNoColor, cpsMoreColors]) then
      begin
        rr := sr;
        InflateRect(rr, P.Scale(1), P.Scale(1));
        P.StrokeBorder(rr, 0, 1, ink);
      end;
      if (i = sel) and not IsRectEmpty(sr) then
      begin
        rr := sr;
        InflateRect(rr, P.Scale(2), P.Scale(2));
        P.StrokeBorder(rr, 0, 2, accent);
      end;
      if (i = FFocusIndex) and Focused and IsEnabled then
      begin
        if e[i].Kind in [cpsAutomatic, cpsNoColor, cpsMoreColors] then
          rr := e[i].Rect
        else
        begin
          rr := sr;
          InflateRect(rr, P.Scale(3), P.Scale(3));
        end;
        P.StrokeBorder(rr, 0, 1, focusInk);
      end;
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomColorPalette.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

initialization
  { The card's frame and text are a panel's unless a theme writes TyColorPalette rules. }
  TyTryRegisterTypeKeyParent('TyColorPalette', 'TyPanel');

finalization
  TyUnregisterTypeKeyParent('TyColorPalette');

end.
