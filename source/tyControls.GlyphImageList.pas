unit tyControls.GlyphImageList;
{$mode objfpc}{$H+}

{ DEPRECATED in 4.0, removed in 5.0 (#310): use TTyVirtualImageList with IconFont and Names.
  That list does everything this one does -- glyphs by name from an icon font, rendered on
  demand at any size and in any colour (GlyphColor, or the ink of the control drawing it) --
  and it is a TCustomImageList, so every control's Images takes it. This one never was: no
  control in the library could use it, and it was only ever drawn by hand.
    TTyGlyphImageList.Glyphs       -> TTyVirtualImageList.Names
    DefaultColor                   -> GlyphColor (or leave it at TyGlyphColorDefault)
    Count                          -> Names.Count
    RenderIndex(i, px, colour)     -> RenderIndex(i, px, colour) (colour = the host's ink)
    DrawIndex(c, i, x, y, px, col) -> DrawIndex(c, i, x, y, px, False, col)
  The classes stay until 5.0 so existing forms load.

  TTyGlyphImageList — an ordered list of icon-font glyphs (by NAME), backed by a
  TTyIconFont, that renders any item crisply on demand at the consumer's pixel
  size + color. Because it renders vectors on demand rather than holding a
  fixed-resolution raster set, it is a plain TComponent with a Draw method, not
  a TCustomImageList descendant.

  The Glyphs list holds the glyph NAMES (one per line) — each name is a key into
  the referenced IconFont.Glyphs map. RenderIndex/Draw look the name up in the
  IconFont and delegate the rasterization to TTyIconFont.RenderGlyph, so the
  name->index bookkeeping here is pure and unit-tested headlessly; the actual
  pixels need a real machine + the registered font (same contract as the font). }

interface

uses
  Classes, SysUtils, Graphics, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Component, tyControls.IconFont,
  { for TyFadeBitmapAlpha / TyGhostedAlpha -- the library has ONE "unavailable" look
    and both image lists must reach for the same one. }
  tyControls.ImageCollection;

type
  TTyCustomGlyphImageList = class(TTyComponent)
  private
    FGlyphs: TStrings;          // ordered glyph NAMES, one per line (a TStringList)
    FIconFont: TTyCustomIconFont;
    FDefaultSize: Integer;
    FDefaultColor: TTyColor;
    procedure SetGlyphs(AValue: TStrings);
    procedure SetIconFont(AValue: TTyCustomIconFont);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { Number of items (= Glyphs.Count). }
    function Count: Integer;
    { The glyph name at AIndex, or '' when AIndex is out of range. }
    function GlyphNameOf(AIndex: Integer): string;
    { Index of the (case-sensitive) glyph name AName, or -1 when absent. }
    function IndexOf(const AName: string): Integer;
    { Render item AIndex via IconFont into an ASizePx square, colored AColor, on a
      transparent background. Caller OWNS the returned bitmap. Never nil: returns an
      empty transparent bitmap of the requested size when IconFont is unset, AIndex
      is out of range, or ASizePx <= 0 (clamped to a 1px square). }
    function RenderIndex(AIndex: Integer; ASizePx: Integer; AColor: TTyColor): TBGRABitmap;
    { Paint item AIndex onto ACanvas at (AX, AY) at DefaultSize in DefaultColor.

      DELIBERATELY LCL's signature (imglist.pp:356), for the same reason as
      TTyVirtualImageList.Draw: this method used to carry LCL's NAME with the index and
      the coordinates transposed, so a ported `Images.Draw(C, X, Y, Idx)` compiled into
      the wrong icon in the wrong place. The size/colour-carrying form is DrawIndex.

      AEnabled=False draws the glyph dimmed -- Enabled, not Ghosted; the two are
      negations and both are Booleans. Guards every edge case (nil canvas/IconFont, bad
      index) so it never raises. }
    procedure Draw(ACanvas: TCanvas; AX, AY, AIndex: Integer;
      AEnabled: Boolean = True);
    { The size- and colour-carrying form: (AIndex, AX, AY, ASizePx, AColor), as Draw
      used to be. Renamed so the two argument orders cannot be confused. }
    procedure DrawIndex(ACanvas: TCanvas; AIndex, AX, AY, ASizePx: Integer;
      AColor: TTyColor);
    { The glyph source. Setting it registers a FreeNotification so the reference is
      nil'd automatically if the font component is freed first. }
    property IconFont: TTyCustomIconFont read FIconFont write SetIconFont;
    { The ordered glyph NAMES, one per line — each a key into IconFont.Glyphs. }
    property Glyphs: TStrings read FGlyphs write SetGlyphs;
    { Default item edge in LOGICAL px, used by consumers that don't pass a size. }
    property DefaultSize: Integer read FDefaultSize write FDefaultSize default 16;
    { Default glyph color ($AARRGGBB), used by consumers that don't pass a color. }
    property DefaultColor: TTyColor read FDefaultColor write FDefaultColor;
  end deprecated 'TyControls 4.0: use TTyVirtualImageList with IconFont and Names; removed in 5.0';

  { TTyGlyphImageList publishes TTyCustomGlyphImageList's properties; everything lives in TTyCustomGlyphImageList. }
  TTyGlyphImageList = class(TTyCustomGlyphImageList)
  published
    property Version;
    property IconFont;
    property Glyphs;
    property DefaultSize;
    property DefaultColor;
  end deprecated 'TyControls 4.0: use TTyVirtualImageList with IconFont and Names; removed in 5.0';

implementation

constructor TTyCustomGlyphImageList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FGlyphs := TStringList.Create;
  FDefaultSize := 16;
  { Opaque black, NOT 0. TTyColor is $AARRGGBB, so 0 is fully transparent -- this component
    used to render every glyph invisible unless the caller happened to set a colour, which the
    icons example does and nothing else did. (TTyVirtualImageList.GlyphColor avoids the same
    trap another way: its 0 means "the ink of whoever draws", and black where nobody does.) }
  FDefaultColor := $FF000000;
end;

destructor TTyCustomGlyphImageList.Destroy;
begin
  FGlyphs.Free;
  inherited Destroy;
end;

procedure TTyCustomGlyphImageList.SetGlyphs(AValue: TStrings);
begin
  FGlyphs.Assign(AValue);
end;

procedure TTyCustomGlyphImageList.SetIconFont(AValue: TTyCustomIconFont);
begin
  if FIconFont = AValue then Exit;
  if FIconFont <> nil then
    FIconFont.RemoveFreeNotification(Self);
  FIconFont := AValue;
  if FIconFont <> nil then
    FIconFont.FreeNotification(Self);
end;

procedure TTyCustomGlyphImageList.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FIconFont) then
    FIconFont := nil;
end;

function TTyCustomGlyphImageList.Count: Integer;
begin
  Result := FGlyphs.Count;
end;

function TTyCustomGlyphImageList.GlyphNameOf(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FGlyphs.Count) then
    Result := FGlyphs[AIndex]
  else
    Result := '';
end;

function TTyCustomGlyphImageList.IndexOf(const AName: string): Integer;
begin
  Result := FGlyphs.IndexOf(AName);
end;

function TTyCustomGlyphImageList.RenderIndex(AIndex: Integer; ASizePx: Integer;
  AColor: TTyColor): TBGRABitmap;
var
  gname: string;
begin
  if ASizePx < 1 then ASizePx := 1;
  gname := GlyphNameOf(AIndex);
  // No font, or index out of range -> an empty transparent square of the
  // requested size (never nil), so consumers can blit it unconditionally.
  if (FIconFont = nil) or (gname = '') then
    Result := TBGRABitmap.Create(ASizePx, ASizePx, BGRAPixelTransparent)
  else
    Result := FIconFont.RenderGlyph(gname, ASizePx, AColor);
end;

procedure TTyCustomGlyphImageList.Draw(ACanvas: TCanvas; AX, AY, AIndex: Integer;
  AEnabled: Boolean);
var
  bmp: TBGRABitmap;
begin
  if ACanvas = nil then Exit;
  bmp := RenderIndex(AIndex, FDefaultSize, FDefaultColor);
  try
    // Alpha only: a disabled glyph keeps its colour and loses its presence. Nothing is
    // shared here (RenderIndex hands back an owned bitmap), so this fades in place.
    if not AEnabled then TyFadeBitmapAlpha(bmp, TyGhostedAlpha);
    bmp.Draw(ACanvas, AX, AY, False);
  finally
    bmp.Free;
  end;
end;

procedure TTyCustomGlyphImageList.DrawIndex(ACanvas: TCanvas; AIndex, AX, AY, ASizePx: Integer;
  AColor: TTyColor);
var
  bmp: TBGRABitmap;
begin
  if ACanvas = nil then Exit;
  if ASizePx < 1 then ASizePx := 1;
  // RenderIndex always returns a non-nil bitmap (empty when unrenderable), so the
  // blit is safe even with no IconFont / a bad index. bmp.Draw blends onto the LCL
  // canvas at (AX, AY); the False keeps its alpha (transparent background).
  bmp := RenderIndex(AIndex, ASizePx, AColor);
  try
    bmp.Draw(ACanvas, AX, AY, False);
  finally
    bmp.Free;
  end;
end;

end.
