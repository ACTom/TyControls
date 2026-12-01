unit tyControls.RibbonBackstage;
{$mode objfpc}{$H+}

{ TTyRibbonBackstage — the Office "File" backstage: a full-window overlay (covering
  everything BELOW the title bar) with an accent command sidebar on the left and a
  content area on the right. Shown by TTyRibbonAppMenu when a Backstage is assigned
  (instead of a small dropdown). A back arrow (or Escape) closes it.

  Colours are token-driven (no new .tycss rule): the sidebar uses the accent 'TyButton'
  'primary' style, the content uses the 'TyRibbon' surface — so it follows the theme.
  Pure geometry (sidebar/row rects, row-at-Y) is unit-tested headlessly; the on-screen
  look + the show-over-form interaction need a real machine. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, ImgList,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.IconFont,
  tyControls.ImageCollection;

const
  TyBackstageSidebarW = 190;   // logical px, sidebar width
  TyBackstageBackH    = 48;     // logical px, the back-arrow band height at the top
  TyBackstageRowH     = 42;     // logical px, a command row height (roomier, like Office)
  TyBackstageBackRow  = -2;     // TyBackstageRowAt sentinel: the back-arrow band
  TyBackstageNoRow    = -1;     // TyBackstageRowAt sentinel: neither back nor a row
  TyBackstageIconX    = 14;     // logical px, left x of a row's icon (when present)
  TyBackstageIconSize = 18;     // logical px, row icon edge length
  TyBackstageTextInset = 40;    // logical px, left inset of a row's text (reserves the icon column)
  TyBackstageSeparator = '-';   // a command whose text is this renders as a separator line

type
  TTyBackstageSelectEvent = procedure(Sender: TObject; AIndex: Integer) of object;

  TTyCustomRibbonBackstage = class(TTyCustomControl)
  private
    FCommands: TStrings;
    FCommandGlyphs: TStrings;
    FBottomCommands: TStrings;
    FBottomCommandGlyphs: TStrings;
    FIconFont: TTyCustomIconFont;
    FImages: TCustomImageList;
    FImagesLink: TChangeLink;   { #308: a changed list repaints the rows }
    FItemIndex: Integer;
    FDefaultItemIndex: Integer;
    FHoverIndex: Integer;
    FSidebarWidth: Integer;
    FSidebarWidthExplicit: Boolean;   { True once a host/.lfm sets SidebarWidth; False = follow
                                        the theme's --backstage-sidebar-width token (density-aware) }
    FOnCommandSelect: TTyBackstageSelectEvent;
    FOnClose: TNotifyEvent;
    { An ItemIndex read from a form before the commands it points into (a descendant that
      publishes ItemIndex first): kept here and applied in Loaded. }
    FPendingItemIndex: Integer;
    FHasPendingIndex: Boolean;
    FPendingNotify: Boolean;   // a handler was hooked when the index was read (3.0 told it)
    procedure SetCommands(AValue: TStrings);
    procedure SetCommandGlyphs(AValue: TStrings);
    procedure SetBottomCommands(AValue: TStrings);
    procedure SetBottomCommandGlyphs(AValue: TStrings);
    procedure SetIconFont(AValue: TTyCustomIconFont);
    procedure SetImages(AValue: TCustomImageList);
    procedure ImagesChanged(Sender: TObject);
    procedure SetItemIndex(AValue: Integer);
    function GetSidebarWidth: Integer;
    procedure SetSidebarWidth(AValue: Integer);
    procedure CommandsChanged(Sender: TObject);
    { Unified addressing across the top (Commands) + bottom (BottomCommands) blocks. }
    function TotalCount: Integer;
    function EntryCaption(AIdx: Integer): string;
    function EntryIsSeparator(AIdx: Integer): Boolean;
    { #177: the first entry from AFrom on, stepping AStep, that is not a separator; -1 = none. }
    function FirstEntryFrom(AFrom, AStep: Integer): Integer;
    procedure GlyphsChanged(Sender: TObject);
  protected
    { "What icon does row N draw?" -- protected rather than private because it is the one
      answer here worth overriding (a descendant that sources icons differently), and because
      the name/position pairing it performs is otherwise unassertable: a private member is
      unit-scoped in FPC, so not even a descendant declared in a test can reach it. }
    function EntryGlyph(AIdx: Integer): string;
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Cover AHost (a form) below its top ATopPx px (the title-bar height), show + focus,
      and bring to front. Anchored so it tracks the host's size. }
    procedure ShowOver(AHost: TWinControl; ATopPx: Integer);
    procedure Close;
    { The content area (device px, client-local) to the RIGHT of the sidebar — where an
      app can place its own content control for the selected command (a recent-files list,
      document info, …). Anchor it [akLeft,akTop,akRight,akBottom] so it tracks resizes. }
    function ContentRect: TRect;
    { The constructor turns this on (the sidebar walks with the arrow keys); declaring the
      default to match is what lets a host turn it OFF in the .lfm — against the inherited
      `default False` that value is dropped as "already the default". }
    property TabStop default True;
    property Commands: TStrings read FCommands write SetCommands;
    { Optional per-command glyph names, rendered from IconFont at the left of each row.

      Two spellings, and the first is the one to use:
        Open=folder-open     paired to the COMMAND TEXT -- survives reordering Commands
        folder-open          matched by POSITION -- the original behaviour, kept working
      Purely positional matching means inserting one command silently shifts every icon below
      it onto the wrong row, which is why the paired form exists. An empty or missing entry is
      no icon. }
    property CommandGlyphs: TStrings read FCommandGlyphs write SetCommandGlyphs;
    { A second command block PINNED to the BOTTOM of the sidebar (e.g. About / Options / Exit —
      fully caller-defined, not hardcoded). A thin separator is drawn above it. Their unified
      selection indices continue after the top Commands (Commands.Count + bottom index). A
      command whose text is '-' renders as a non-selectable separator line. }
    property BottomCommands: TStrings read FBottomCommands write SetBottomCommands;
    property BottomCommandGlyphs: TStrings read FBottomCommandGlyphs write SetBottomCommandGlyphs;
    { Icon-font source for the CommandGlyphs: a name that Images does not have is drawn from
      here, in the row's text colour. }
    property IconFont: TTyCustomIconFont read FIconFont write SetIconFont;
    { #308. The image list for the CommandGlyphs, as on every control of the library: each
      glyph name is looked up in it (TTyVirtualImageList.Names) and drawn from it when it is
      there -- in its own colours, or in the row's text colour where the list gives the item
      the host's ink -- and from IconFont when it is not. (Until 4.0 an assigned image source
      took every row, and a name it lacked drew nothing.) A list without names (an LCL
      TImageList) resolves no glyph name. Typed TCustomImageList since 4.0; a 3.x form that
      names an image collection here loads with the property empty. }
    property Images: TCustomImageList read FImages write SetImages;
    property ItemIndex: Integer read FItemIndex write SetItemIndex default -1;
    { Auto-selected on ShowOver (Office selects Info by default so the right side isn't
      blank). -1 = no default. Point it at a CONTENT command, not an action one. }
    property DefaultItemIndex: Integer read FDefaultItemIndex write FDefaultItemIndex default -1;
    { Sidebar width in logical px. Left unset it follows the theme's --backstage-sidebar-width
      token (density-aware); set it explicitly and that value wins and is streamed (stored
      FSidebarWidthExplicit). }
    property SidebarWidth: Integer read GetSidebarWidth write SetSidebarWidth stored FSidebarWidthExplicit;
    property OnCommandSelect: TTyBackstageSelectEvent read FOnCommandSelect write FOnCommandSelect;
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property Visible default False;
  end;

  { TTyRibbonBackstage publishes TTyCustomRibbonBackstage's properties; everything lives in TTyCustomRibbonBackstage. }
  TTyRibbonBackstage = class(TTyCustomRibbonBackstage)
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
    property Commands;
    property CommandGlyphs;
    property BottomCommands;
    property BottomCommandGlyphs;
    property IconFont;
    property Images;
    property ItemIndex;
    property DefaultItemIndex;
    property SidebarWidth;
    property OnCommandSelect;
    property OnClose;
    property Align;
    property Anchors;
  end;

{ Pure geometry (device px, (0,0)-local). }
function TyBackstageRowRect(AIndex, ASidebarWpx, ABackHpx, ARowHpx: Integer): TRect;
{ Which sidebar element a click Y falls on: TyBackstageBackRow (back band),
  a 0-based command index, or TyBackstageNoRow. AX must be inside the sidebar. }
function TyBackstageRowAt(AY, ABackHpx, ARowHpx, ACount: Integer): Integer;
{ The AJ-th BOTTOM-pinned row (0-based), flush to the sidebar's bottom edge. }
function TyBackstageBottomRowRect(AJ, ABottomCount, AClientHpx, ASidebarWpx, ARowHpx: Integer): TRect;
{ Unified hit-test across the TOP block (indices 0..ATopCount-1, laid from ABackHpx down)
  and the BOTTOM-pinned block (indices ATopCount..ATopCount+ABottomCount-1, flush to the
  bottom). Returns TyBackstageBackRow for the back band, a unified index, or TyBackstageNoRow. }
function TyBackstageIndexAt(AY, AClientHpx, ABackHpx, ARowHpx, ATopCount, ABottomCount: Integer): Integer;

implementation

uses
  tyControls.ImageDraw;   // the one image draw, name lookup, the wrong-class guard (#308)

// ---------------------------------------------------------------------------
// Pure geometry
// ---------------------------------------------------------------------------
function TyBackstageRowRect(AIndex, ASidebarWpx, ABackHpx, ARowHpx: Integer): TRect;
begin
  Result := Rect(0, ABackHpx + AIndex * ARowHpx, ASidebarWpx, ABackHpx + (AIndex + 1) * ARowHpx);
end;

function TyBackstageRowAt(AY, ABackHpx, ARowHpx, ACount: Integer): Integer;
var
  idx: Integer;
begin
  if AY < ABackHpx then Exit(TyBackstageBackRow);
  if ARowHpx <= 0 then Exit(TyBackstageNoRow);
  idx := (AY - ABackHpx) div ARowHpx;
  if (idx >= 0) and (idx < ACount) then
    Result := idx
  else
    Result := TyBackstageNoRow;
end;

function TyBackstageBottomRowRect(AJ, ABottomCount, AClientHpx, ASidebarWpx, ARowHpx: Integer): TRect;
var
  yTop: Integer;
begin
  yTop := AClientHpx - (ABottomCount - AJ) * ARowHpx;
  Result := Rect(0, yTop, ASidebarWpx, yTop + ARowHpx);
end;

function TyBackstageIndexAt(AY, AClientHpx, ABackHpx, ARowHpx, ATopCount, ABottomCount: Integer): Integer;
var
  idx, bottomTopY: Integer;
begin
  if AY < ABackHpx then Exit(TyBackstageBackRow);
  if ARowHpx <= 0 then Exit(TyBackstageNoRow);
  // Top block, laid from the back band downward.
  idx := (AY - ABackHpx) div ARowHpx;
  if (idx >= 0) and (idx < ATopCount) then Exit(idx);
  // Bottom-pinned block, flush to the sidebar's bottom edge.
  if ABottomCount > 0 then
  begin
    bottomTopY := AClientHpx - ABottomCount * ARowHpx;
    if (AY >= bottomTopY) and (AY < AClientHpx) then
    begin
      idx := (AY - bottomTopY) div ARowHpx;
      if (idx >= 0) and (idx < ABottomCount) then Exit(ATopCount + idx);
    end;
  end;
  Result := TyBackstageNoRow;
end;

// ---------------------------------------------------------------------------
// TTyCustomRibbonBackstage
// ---------------------------------------------------------------------------
constructor TTyCustomRibbonBackstage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csNoDesignVisible, csAcceptsControls];
  FCommands := TStringList.Create;
  TStringList(FCommands).OnChange := @CommandsChanged;
  FCommandGlyphs := TStringList.Create;
  TStringList(FCommandGlyphs).OnChange := @GlyphsChanged;   { #177: edited in place, it repaints }
  FBottomCommands := TStringList.Create;
  TStringList(FBottomCommands).OnChange := @CommandsChanged;
  FBottomCommandGlyphs := TStringList.Create;
  TStringList(FBottomCommandGlyphs).OnChange := @GlyphsChanged;
  FItemIndex := -1;
  FDefaultItemIndex := -1;
  FHoverIndex := TyBackstageNoRow;
  FSidebarWidth := TyBackstageSidebarW;   { fallback; unused while FSidebarWidthExplicit=False }
  FSidebarWidthExplicit := False;         { follow --backstage-sidebar-width (density-aware) until set }
  FImagesLink := TChangeLink.Create;
  FImagesLink.OnChange := @ImagesChanged;
  TabStop := True;
  Visible := False;
end;

destructor TTyCustomRibbonBackstage.Destroy;
begin
  if FImages <> nil then FImages.UnRegisterChanges(FImagesLink);
  FreeAndNil(FImagesLink);
  FCommands.Free;
  FCommandGlyphs.Free;
  FBottomCommands.Free;
  FBottomCommandGlyphs.Free;
  inherited Destroy;
end;

function TTyCustomRibbonBackstage.TotalCount: Integer;
begin
  Result := FCommands.Count + FBottomCommands.Count;
end;

function TTyCustomRibbonBackstage.EntryCaption(AIdx: Integer): string;
begin
  if (AIdx >= 0) and (AIdx < FCommands.Count) then
    Result := FCommands[AIdx]
  else if (AIdx >= FCommands.Count) and (AIdx < TotalCount) then
    Result := FBottomCommands[AIdx - FCommands.Count]
  else
    Result := '';
end;

function TTyCustomRibbonBackstage.EntryGlyph(AIdx: Integer): string;

  { BY NAME first, BY POSITION second.

    These two lists were purely index-matched, which is the failure this library keeps finding:
    insert one command at the top and every icon below it silently moves up one. Nothing errors,
    nothing looks broken, and the wrong icon is simply on the wrong row.

    So a glyph list entry may now be written `<command text>=<glyph name>`, and that pairing
    survives any reordering of Commands. A plain entry with no '=' keeps its old positional
    meaning, so every existing form behaves exactly as before -- this adds a spelling, it does
    not change one.

    A command caption containing '=' cannot be paired (TStrings splits on the first one) and
    falls back to its position, which is the pre-existing behaviour anyway. }
  function GlyphFor(AList: TStrings; ALocal: Integer; const ACaption: string): string;
  begin
    Result := '';
    if AList = nil then Exit;
    if ACaption <> '' then
    begin
      Result := AList.Values[ACaption];
      if Result <> '' then Exit;
    end;
    if (ALocal >= 0) and (ALocal < AList.Count) then
    begin
      Result := AList[ALocal];
      { A `name=value` entry that did NOT match this row must not be handed back whole -- it
        would try to render a glyph called 'Open=folder-open'. }
      if Pos('=', Result) > 0 then Result := '';
    end;
  end;

begin
  Result := '';
  if (AIdx >= 0) and (AIdx < FCommands.Count) then
    Result := GlyphFor(FCommandGlyphs, AIdx, EntryCaption(AIdx))
  else if (AIdx >= FCommands.Count) and (AIdx < TotalCount) then
    Result := GlyphFor(FBottomCommandGlyphs, AIdx - FCommands.Count, EntryCaption(AIdx));
end;

function TTyCustomRibbonBackstage.EntryIsSeparator(AIdx: Integer): Boolean;
begin
  Result := EntryCaption(AIdx) = TyBackstageSeparator;
end;

procedure TTyCustomRibbonBackstage.SetBottomCommands(AValue: TStrings);
begin
  if AValue = nil then FBottomCommands.Clear else FBottomCommands.Assign(AValue);
end;

procedure TTyCustomRibbonBackstage.SetBottomCommandGlyphs(AValue: TStrings);
begin
  if AValue = nil then FBottomCommandGlyphs.Clear else FBottomCommandGlyphs.Assign(AValue);
  Invalidate;
end;

function TTyCustomRibbonBackstage.ContentRect: TRect;
var
  sbW: Integer;
begin
  sbW := MulDiv(GetSidebarWidth, Font.PixelsPerInch, 96);
  Result := Rect(sbW, 0, ClientWidth, ClientHeight);
end;

procedure TTyCustomRibbonBackstage.GlyphsChanged(Sender: TObject);
begin
  Invalidate;
end;

procedure TTyCustomRibbonBackstage.SetCommandGlyphs(AValue: TStrings);
begin
  if AValue = nil then FCommandGlyphs.Clear else FCommandGlyphs.Assign(AValue);
  Invalidate;
end;

procedure TTyCustomRibbonBackstage.SetIconFont(AValue: TTyCustomIconFont);
begin
  if FIconFont = AValue then Exit;
  if FIconFont <> nil then FIconFont.RemoveFreeNotification(Self);
  FIconFont := AValue;
  if FIconFont <> nil then FIconFont.FreeNotification(Self);
  Invalidate;
end;

procedure TTyCustomRibbonBackstage.SetImages(AValue: TCustomImageList);
begin
  { A 3.x form names an image collection here; it is refused before anything treats it as a
    list (see TyAcceptImageList). }
  if not TyAcceptImageList(Self, TObject(AValue), 'Images') then Exit;
  if FImages = AValue then Exit;
  if FImages <> nil then
  begin
    FImages.UnRegisterChanges(FImagesLink);
    FImages.RemoveFreeNotification(Self);
  end;
  FImages := AValue;
  if FImages <> nil then
  begin
    FImages.FreeNotification(Self);
    FImages.RegisterChanges(FImagesLink);
  end;
  Invalidate;
end;

procedure TTyCustomRibbonBackstage.ImagesChanged(Sender: TObject);
begin
  if not (csDestroying in ComponentState) then Invalidate;
end;

procedure TTyCustomRibbonBackstage.Loaded;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);   // the form is read: report the references Images refused
  { Reading a form is not a selection: the parked index lands without OnCommandSelect. }
  if FHasPendingIndex then
  begin
    FHasPendingIndex := False;
    if (FPendingItemIndex >= 0) and (FPendingItemIndex < TotalCount) then
    begin
      FItemIndex := FPendingItemIndex;
      Invalidate;
    end
    { Past the commands even now (a hand-edited or stale .lfm): what 3.0 did as it read the
      index -- the library's class reads the commands first -- clamp to the last command, and
      tell OnCommandSelect only if a handler was hooked at that point. }
    else if FPendingNotify then
      SetItemIndex(FPendingItemIndex)
    else if TotalCount > 0 then
    begin
      FItemIndex := TotalCount - 1;
      Invalidate;
    end;
  end;
end;

procedure TTyCustomRibbonBackstage.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FIconFont) then
    FIconFont := nil;
  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    { Off the list's links first: a list taken off its owner (RemoveComponent) lives on, and the
      destructor, finding no list, would unregister nothing (TTyGlyphButtonBase says more). }
    FImages.UnRegisterChanges(FImagesLink);
    FImages := nil;
    if not (csDestroying in ComponentState) then Invalidate;
  end;
end;

function TTyCustomRibbonBackstage.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyRibbon': a full-window overlay with an accent sidebar and command rows is not the ribbon strip.
    Added to 'TyRibbon's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyRibbonBackstage';
end;

procedure TTyCustomRibbonBackstage.SetCommands(AValue: TStrings);
begin
  if AValue = nil then FCommands.Clear else FCommands.Assign(AValue);
end;

procedure TTyCustomRibbonBackstage.CommandsChanged(Sender: TObject);
begin
  if FItemIndex >= TotalCount then FItemIndex := -1;
  if FHoverIndex >= TotalCount then FHoverIndex := TyBackstageNoRow;
  Invalidate;
end;

procedure TTyCustomRibbonBackstage.SetItemIndex(AValue: Integer);
begin
  { Read from a form ahead of the commands it indexes (the library's own class publishes
    Commands first; a descendant may not): the clamp below would cut it to -1. Keep it for
    Loaded. Only when it cannot land now -- an index that already fits takes the 3.0 path. }
  if (csLoading in ComponentState) and (AValue >= TotalCount) then
  begin
    FPendingItemIndex := AValue;
    FHasPendingIndex := True;
    FPendingNotify := Assigned(FOnCommandSelect);
    Exit;
  end;
  FHasPendingIndex := False;
  if AValue < -1 then AValue := -1;
  if AValue >= TotalCount then AValue := TotalCount - 1;
  if FItemIndex = AValue then Exit;
  FItemIndex := AValue;
  Invalidate;
  if Assigned(FOnCommandSelect) then FOnCommandSelect(Self, FItemIndex);
end;

function TTyCustomRibbonBackstage.GetSidebarWidth: Integer;
begin
  if FSidebarWidthExplicit then
    Result := FSidebarWidth
  else
    Result := ActiveController.Metric('--backstage-sidebar-width', TyBackstageSidebarW);
end;

procedure TTyCustomRibbonBackstage.SetSidebarWidth(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  FSidebarWidthExplicit := True;   { even if the value equals the fallback, the host meant to pin it }
  if FSidebarWidth = AValue then Exit;
  FSidebarWidth := AValue;
  Invalidate;
end;

procedure TTyCustomRibbonBackstage.ShowOver(AHost: TWinControl; ATopPx: Integer);
begin
  if AHost = nil then Exit;
  Parent := AHost;
  Align := alNone;
  Anchors := [akLeft, akTop, akRight, akBottom];
  SetBounds(0, ATopPx, AHost.ClientWidth, AHost.ClientHeight - ATopPx);
  Visible := True;
  BringToFront;
  if CanFocus then
    try SetFocus except end;
  // Default-select a command (Office opens on Info with its content shown), so the right
  // side isn't blank. Fired even if it equals the last index — force a fresh select.
  if (FDefaultItemIndex >= 0) and (FDefaultItemIndex < TotalCount) then
  begin
    FItemIndex := -1;                 // ensure SetItemIndex fires OnCommandSelect
    ItemIndex := FDefaultItemIndex;
  end;
end;

procedure TTyCustomRibbonBackstage.Close;
begin
  if not Visible then Exit;
  Visible := False;
  if Assigned(FOnClose) then FOnClose(Self);
end;

procedure TTyCustomRibbonBackstage.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  ContentS, SideS, RowS: TTyStyleSet;
  W, H, sbW, backH, rowH, cy, fs, gsz, gx, gy: Integer;
  nt, nb, k, divY, lineH, imgIdx: Integer;
  rr: TRect;
  arrowCx, arrowCy: Integer;
  glyph: TBGRABitmap;
  glyphName: string;
  sepFill: TTyFill;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    TyApplyStyleOpacity(Self, P, CurrentStyle);   // it draws without DrawFrame (#118)
    W := ARect.Right - ARect.Left;
    H := ARect.Bottom - ARect.Top;
    sbW := P.Scale(GetSidebarWidth);
    backH := P.Scale(ActiveController.Metric('--backstage-back-height', TyBackstageBackH));
    rowH := P.Scale(ActiveController.Metric('--backstage-row-height', TyBackstageRowH));

    // Content surface (right of the sidebar) via the TyRibbon token.
    ContentS := CurrentStyle;
    if tpBackground in ContentS.Present then
      P.FillBackground(Rect(0, 0, W, H), ContentS.Background, 0);

    // Sidebar accent panel via the 'TyButton' primary style.
    { The backstage's font, the accent's ink (#113): the sidebar is an accent surface. }
    SideS := PartStyle('TyButton', 'primary', [], False);
    if tpBackground in SideS.Present then
      P.FillBackground(Rect(0, 0, sbW, H), SideS.Background, 0);
    // Bigger than the base font — the sidebar reads as a menu, not fine print. Resolve through
    // the shared helper so a skin that omits font-size still gets the theme base (+2), not 12.
    fs := ResolveFontSize(SideS) + 2;

    // Back arrow (a left chevron) in the top band.
    arrowCx := P.Scale(22);
    arrowCy := backH div 2;
    P.DrawGlyph(Rect(arrowCx - P.Scale(9), arrowCy - P.Scale(9),
      arrowCx + P.Scale(9), arrowCy + P.Scale(9)), tgArrowLeft, SideS.TextColor, 2);

    // Command rows: the TOP block (Commands) from the back band down, then the
    // BOTTOM-pinned block (BottomCommands) flush to the sidebar's bottom edge.
    nt := FCommands.Count;
    nb := FBottomCommands.Count;
    lineH := P.Scale(1); if lineH < 1 then lineH := 1;
    sepFill := Default(TTyFill);
    sepFill.Kind := tfkSolid;
    sepFill.Color := SideS.TextColor;

    // A divider line just above the bottom-pinned block.
    if nb > 0 then
    begin
      divY := H - nb * rowH - P.Scale(6);
      P.FillBackground(Rect(P.Scale(16), divY, sbW - P.Scale(16), divY + lineH), sepFill, 0);
    end;

    for k := 0 to nt + nb - 1 do
    begin
      if k < nt then
        rr := Rect(0, backH + k * rowH, sbW, backH + (k + 1) * rowH)
      else
        rr := TyBackstageBottomRowRect(k - nt, nb, H, sbW, rowH);

      // A '-' entry is a non-selectable separator line (no bg / icon / text).
      if EntryIsSeparator(k) then
      begin
        P.FillBackground(Rect(P.Scale(16), rr.Top + rowH div 2,
          sbW - P.Scale(16), rr.Top + rowH div 2 + lineH), sepFill, 0);
        Continue;
      end;

      if k = FItemIndex then
        RowS := PartStyle('TyButton', 'primary', [tysActive], False)
      else if k = FHoverIndex then
        RowS := PartStyle('TyButton', 'primary', [tysHover], False)
      else
        RowS := SideS;
      if (k = FItemIndex) or (k = FHoverIndex) then
        if tpBackground in RowS.Present then
          P.FillBackground(rr, RowS.Background, 0);

      // Optional per-command icon at the left; text starts past the icon column. The name
      // is looked up in the image list first and falls back to the icon font (#308).
      glyphName := EntryGlyph(k);
      if glyphName <> '' then
      begin
        gsz := P.Scale(ActiveController.Metric('--backstage-icon-size', TyBackstageIconSize));
        imgIdx := TyImageIndexOfName(FImages, glyphName);
        if imgIdx >= 0 then
          { Drawn as a list control draws an item: its own colours, or the row's text colour
            where the list gives the item the host's ink. }
          glyph := TyRenderImageScaled(P, FImages, imgIdx, gsz, False, SideS.TextColor)
        else if FIconFont <> nil then
          glyph := FIconFont.RenderGlyph(glyphName, P.Dev(gsz), SideS.TextColor)
        else
          glyph := nil;
        if glyph <> nil then
        try
        begin
          { Rendered for the layer (Dev(gsz)); placed in its gsz layout square (#83). }
          gx := P.Scale(ActiveController.Metric('--backstage-icon-x', TyBackstageIconX));
          gy := rr.Top + (rowH - gsz) div 2;
          P.DrawGlyphBitmap(Rect(gx, gy, gx + gsz, gy + gsz), glyph);
        end;
        finally
          glyph.Free;
        end;
      end;

      cy := rr.Left + P.Scale(ActiveController.Metric('--backstage-text-inset', TyBackstageTextInset));
      P.DrawText(Rect(cy, rr.Top, rr.Right - P.Scale(8), rr.Bottom),
        EntryCaption(k), SideS.FontName, fs, SideS.FontWeight, SideS.TextColor,
        taLeftJustify, tlCenter, True);
    end;

    // Fallback content: the selected command's caption (large) — an app that hosts its own
    // content control over ContentRect covers this; kept for headless / un-wired use.
    if (FItemIndex >= 0) and (FItemIndex < TotalCount) and not EntryIsSeparator(FItemIndex) then
      P.DrawText(Rect(sbW + P.Scale(40), P.Scale(30), W - P.Scale(20), P.Scale(70)),
        EntryCaption(FItemIndex), ContentS.FontName, fs + 8,
        600 or (ContentS.FontWeight and not TyFontWeightMask), ContentS.TextColor,
        taLeftJustify, tlTop, True);

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomRibbonBackstage.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomRibbonBackstage.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  sbW, backH, rowH, r: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  sbW := MulDiv(GetSidebarWidth, Font.PixelsPerInch, 96);
  if X >= sbW then Exit;   // clicks in the content area do nothing here
  backH := MulDiv(ActiveController.Metric('--backstage-back-height', TyBackstageBackH), Font.PixelsPerInch, 96);
  rowH := MulDiv(ActiveController.Metric('--backstage-row-height', TyBackstageRowH), Font.PixelsPerInch, 96);
  r := TyBackstageIndexAt(Y, ClientHeight, backH, rowH, FCommands.Count, FBottomCommands.Count);
  if r = TyBackstageBackRow then
    Close
  else if (r >= 0) and not EntryIsSeparator(r) then
    ItemIndex := r;
end;

procedure TTyCustomRibbonBackstage.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  sbW, backH, rowH, r: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  sbW := MulDiv(GetSidebarWidth, Font.PixelsPerInch, 96);
  r := TyBackstageNoRow;
  if X < sbW then
  begin
    backH := MulDiv(ActiveController.Metric('--backstage-back-height', TyBackstageBackH), Font.PixelsPerInch, 96);
    rowH := MulDiv(ActiveController.Metric('--backstage-row-height', TyBackstageRowH), Font.PixelsPerInch, 96);
    r := TyBackstageIndexAt(Y, ClientHeight, backH, rowH, FCommands.Count, FBottomCommands.Count);
    if (r < 0) or EntryIsSeparator(r) then r := TyBackstageNoRow;   // back band / sep / none
  end;
  if r <> FHoverIndex then
  begin
    FHoverIndex := r;
    Invalidate;
  end;
end;

procedure TTyCustomRibbonBackstage.MouseLeave;
begin
  inherited MouseLeave;
  if FHoverIndex <> TyBackstageNoRow then
  begin
    FHoverIndex := TyBackstageNoRow;
    Invalidate;
  end;
end;

procedure TTyCustomRibbonBackstage.KeyDown(var Key: Word; Shift: TShiftState);
var
  step, i: Integer;
begin
  inherited KeyDown(Key, Shift);
  if Key = VK_ESCAPE then
  begin
    Close;
    Key := 0;
    Exit;
  end;
  { #177: Up and Down walk the side bar, over its separators, as the unit always said -- they
    did nothing. Home and End go to its ends. }
  step := 0;
  case Key of
    VK_UP:   step := -1;
    VK_DOWN: step := 1;
    VK_HOME: begin i := FirstEntryFrom(0, 1); if i >= 0 then ItemIndex := i; Key := 0; Exit; end;
    VK_END:  begin i := FirstEntryFrom(TotalCount - 1, -1); if i >= 0 then ItemIndex := i; Key := 0; Exit; end;
  end;
  if step = 0 then Exit;
  if FItemIndex < 0 then
  begin
    if step > 0 then i := FirstEntryFrom(0, 1) else i := FirstEntryFrom(TotalCount - 1, -1);
  end
  else
    i := FirstEntryFrom(FItemIndex + step, step);
  if i >= 0 then ItemIndex := i;
  Key := 0;
end;

function TTyCustomRibbonBackstage.FirstEntryFrom(AFrom, AStep: Integer): Integer;
var
  i: Integer;
begin
  i := AFrom;
  while (i >= 0) and (i < TotalCount) do
  begin
    if not EntryIsSeparator(i) then Exit(i);
    Inc(i, AStep);
  end;
  Result := -1;
end;

end.
