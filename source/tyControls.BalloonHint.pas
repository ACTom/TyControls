unit tyControls.BalloonHint;
{$mode objfpc}{$H+}

{ TTyBalloonHint — a themed balloon callout (title + description + optional icon,
  with a pointer to a target control), drawn entirely by TTyPainter using the
  'TyHint' style so it matches the current .tycss theme. Unlike TTyHint (which
  replaces the passive tooltip app-wide) a balloon is shown explicitly via
  ShowFor / ShowAt and auto-hides after HideInterval ms.

  The window is shaped (rounded body + pointer triangle) with a combined region;
  on Wayland (no XShape) it degrades to a plain rounded body (the pointer strip is
  still painted, just not cut to shape).

  Only the pure placement geometry (TyBalloonPlacement) is unit-testable
  headlessly — verify the rendered look on a real machine. }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, LCLIntf, ExtCtrls, ImgList,
  tyControls.Types, tyControls.Component, tyControls.Painter, tyControls.Controller,
  tyControls.StyleModel;

type
  TTyBalloonIcon = (biNone, biInfo, biWarning, biError);

  { Where the balloon body sits relative to its target and where its pointer tip
    touches the target edge (all screen coordinates). }
  TTyBalloonPlacement = record
    Body: TRect;           // rounded body rect (excludes the pointer strip)
    Below: Boolean;        // True: body is below the target, pointer on its top edge
    TipX, TipY: Integer;   // pointer tip (on the target's near edge)
  end;

  TTyBalloonHint = class;
  TTyCustomBalloonHint = class;

  { Internal borderless popup that paints the balloon. Owned by the component. }
  TTyBalloonWindow = class(TForm)
  private
    FOwnerHint: TTyCustomBalloonHint;
    FPlacement: TTyBalloonPlacement;
    FPointerH: Integer;    // device px
    procedure ApplyShape;
  protected
    procedure Paint; override;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); reintroduce;
  end;

  { The balloon component. }
  TTyCustomBalloonHint = class(TTyComponent)
  private
    FTitle: TCaption;
    FDescription: string;
    FIcon: TTyBalloonIcon;
    FHideInterval: Integer;
    FController: TTyCustomStyleController;
    FWin: TTyBalloonWindow;
    FTimer: TTimer;
    { #456: the custom image (the 4.0 image system: the name is the durable key, the index a
      view of it -- as TTyImage) and the delay before a balloon shows. }
    FImages: TCustomImageList;
    FImageIndex: Integer;
    FImageName: string;
    FImageIndexPending: Boolean;
    FDelay: Integer;
    FDelayTimer: TTimer;
    FPendingTarget: TRect;
    FPending: Boolean;
    procedure TimerFire(Sender: TObject);
    procedure DelayTimerFire(Sender: TObject);
    procedure SetController(AValue: TTyCustomStyleController);
    function ActiveModel: TTyStyleModel;
    { Measure the body content (icon + title + description) in device px at APPI. }
    procedure MeasureBody(APPI: Integer; out ABodyW, ABodyH: Integer);
    procedure SetImages(AValue: TCustomImageList);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    procedure ResolveImageIndex;
    function ImageIndexIsStored: Boolean;
    procedure SetDelay(AValue: Integer);
  protected
    { #456: the icon slot's edge in device px at APPI: the image list's size when an image of
      it is to be shown (HasImage), else the built-in icon's 16 px, else 0 (no icon at all). }
    function IconSlotPx(APPI: Integer): Integer;
    { #456: whether the balloon shows an image from Images -- a list, and a name (or, with no
      name, an index) that resolves within it. It takes the place of Icon. }
    function HasImage: Boolean;
    { #456: put the balloon up now, pointing at ATargetScreen. ShowAt calls it at once, or once
      Delay has passed (DelayElapsed). }
    procedure ShowNow(const ATargetScreen: TRect); virtual;
    { #456: Delay has passed: the balloon ShowAt is waiting with goes up. What the delay timer
      calls; nothing when none is waiting. }
    procedure DelayElapsed;
    { #456: HideInterval has passed: the balloon that is up comes down. What the auto-hide timer
      calls. A ShowAt waiting out its Delay meanwhile still shows when its wait is over. }
    procedure AutoHideElapsed;
    { The wedge's half-base AND height in LOGICAL px, from the active theme. Protected so a
      headless test can read what a theme resolved to without putting a window up. }
    function ArrowSizeLogical: Integer;
    { 'TyHint' resolved through the same controller that measures the balloon -- the assigned
      one, or the default when none is set -- so the body is painted and shaped in the theme
      it was sized in. }
    function HintStyle: TTyStyleSet;
    { How far in from each end of its edge the pointer's base must stay so it leaves the
      outline on the straight run: the body's corner radius (clamped the way the painter clamps
      it) plus its border width, device px. }
    function CornerInsetPx(ABodyW, ABodyH, APPI: Integer): Integer;
    { Everything ShowAt decides before it puts the window up: measure, size the pointer, place.
      APointerPx is the pointer's half-base and height, device px. }
    function PlaceAt(const ATargetScreen: TRect; APPI, AScreenW, AScreenH: Integer;
      out APointerPx: Integer): TTyBalloonPlacement; overload;
    { #148: inside AWorkArea, the work area of the target's monitor }
    function PlaceAt(const ATargetScreen: TRect; APPI: Integer; const AWorkArea: TRect;
      out APointerPx: Integer): TTyBalloonPlacement; overload;
    { Paint the balloon -- body, pointer, icon, title, description -- into an AW x AH
      window-local area. The window's Paint is this plus the shape. }
    procedure RenderTo(ACanvas: TCanvas; AW, AH, APPI: Integer;
      const APlacement: TTyBalloonPlacement; APointerH: Integer);
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Show the balloon pointing at AControl (uses its on-screen rectangle, as it is when this
      is called -- also when Delay puts the balloon up later). }
    procedure ShowFor(AControl: TControl);
    { Show the balloon pointing at an arbitrary target rectangle (screen coords). With a Delay
      it goes up once the delay has passed; a second call in the meantime starts the wait
      again, for the new target. }
    procedure ShowAt(const ATargetScreen: TRect);
    { Hide immediately (also called by the auto-hide timer); a balloon still waiting out its
      Delay is not shown. }
    procedure HideHint;
    { #456: a ShowAt is waiting out Delay. }
    property Pending: Boolean read FPending;
    property Title: TCaption read FTitle write FTitle;
    property Description: TCaption read FDescription write FDescription;
    { A built-in icon: a disc in the theme's accent (info, warning) or danger colour (error)
      with a white mark. An image from Images (ImageName / ImageIndex) takes its place. }
    property Icon: TTyBalloonIcon read FIcon write FIcon default biNone;
    { Auto-hide delay in ms (0 = stay until HideHint). Default 4000. VCL's HideAfter. }
    property HideInterval: Integer read FHideInterval write FHideInterval default 4000;
    { #456. ms between ShowFor / ShowAt and the balloon showing, VCL's Delay. 0 (the default)
      shows it at once, as it always did. HideInterval counts from when it shows. }
    property Delay: Integer read FDelay write SetDelay default 0;
    { #456. The image list the balloon's own icon comes from. Drawn at the list's size, scaled
      for the DPI, in the place of Icon; a font glyph of our own list takes the balloon's text
      colour. }
    property Images: TCustomImageList read FImages write SetImages;
    { #456. Which image of Images, by name -- the durable key, as on TTyImage: it outlives a
      reorder of a TTyVirtualImageList. A list with no names (a plain TImageList) has only
      ImageIndex. }
    property ImageName: string read FImageName write SetImageName;
    { #456. Which image of Images, by position: a view of ImageName when the name resolves,
      else the last index written; -1 = none. Stored only when a name cannot hold the choice. }
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    property Controller: TTyCustomStyleController read FController write SetController;
  end;

  { TTyBalloonHint publishes TTyCustomBalloonHint's properties; everything lives in TTyCustomBalloonHint. }
  TTyBalloonHint = class(TTyCustomBalloonHint)
  published
    property Version;
    property Title;
    property Description;
    property Icon;
    property HideInterval;
    property Delay;
    property Images;
    property ImageName;
    property ImageIndex;
    property Controller;
  end;

{ Pure placement: given the target rect and body/pointer sizes + screen, decide
  below vs above, the body rect, and the pointer tip. Prefers below; flips above
  only when there's no room below but there is above; clamps the body to screen
  and the tip within the body. Headless-testable.
  ACornerInset: how much further in from each end of the body's edge the pointer's base must
  stay -- the corner radius plus the border, device px -- so the wedge leaves the outline on
  the straight run, not on a corner's curve. 0 = the old rule; a body too narrow for both
  margins falls back to it (TyPopoverTipMargin, the rule the popover's arrow follows). }
function TyBalloonPlacement(const ATargetScreen: TRect;
  ABodyW, ABodyH, APointerH, AScreenW, AScreenH: Integer;
  ACornerInset: Integer = 0): TTyBalloonPlacement; overload;
{ #148: the same, inside AWorkArea -- the work area of the target's monitor, which need not
  start at 0, 0. }
function TyBalloonPlacement(const ATargetScreen: TRect;
  ABodyW, ABodyH, APointerH: Integer; const AWorkArea: TRect;
  ACornerInset: Integer = 0): TTyBalloonPlacement; overload;

const
  { The pointer's HALF-BASE and its height in one number, logical px -- so the wedge is always
    a right-angled 45 degree one, which is what makes it read as the body's own corner pulled
    out. This is only the FALLBACK for the metric token beside it; a theme retunes it, and the
    modern density pack already does (matching --popover-arrow-size, since the two wedges sit
    side by side in the same UI and a reader cannot see why they would differ). }
  TyBalloonArrowSize    = 8;
  TyBalloonArrowSizeVar = '--balloon-arrow-size';

implementation

uses
  Math, BGRABitmapTypes, BGRACanvas2D, tyControls.QtWS, tyControls.PlatformWS,
  tyControls.Popover, tyControls.Popup, tyControls.ImageDraw;

const
  CGapLogical     = 3;   // gap between title and description, logical px
  CIconLogical    = 16;  // icon box, logical px
  CIconGapLogical = 6;   // between the icon and the text, logical px

// ---------------------------------------------------------------------------
// Pure placement geometry
// ---------------------------------------------------------------------------
function TyBalloonPlacement(const ATargetScreen: TRect;
  ABodyW, ABodyH, APointerH, AScreenW, AScreenH: Integer;
  ACornerInset: Integer): TTyBalloonPlacement;
begin
  Result := TyBalloonPlacement(ATargetScreen, ABodyW, ABodyH, APointerH,
    Rect(0, 0, AScreenW, AScreenH), ACornerInset);
end;

function TyBalloonPlacement(const ATargetScreen: TRect;
  ABodyW, ABodyH, APointerH: Integer; const AWorkArea: TRect;
  ACornerInset: Integer): TTyBalloonPlacement;
var
  cx, bodyLeft, belowTop, roomBelow, margin: Integer;
begin
  cx := (ATargetScreen.Left + ATargetScreen.Right) div 2;
  belowTop := ATargetScreen.Bottom + APointerH;
  roomBelow := AWorkArea.Bottom - belowTop;
  // Prefer below; flip above only when below doesn't fit but above does.
  Result.Below := (roomBelow >= ABodyH)
    or (ATargetScreen.Top - APointerH - ABodyH < AWorkArea.Top);

  bodyLeft := cx - ABodyW div 2;
  if bodyLeft + ABodyW > AWorkArea.Right then bodyLeft := AWorkArea.Right - ABodyW;
  if bodyLeft < AWorkArea.Left then bodyLeft := AWorkArea.Left;

  if Result.Below then
  begin
    Result.Body := Rect(bodyLeft, belowTop, bodyLeft + ABodyW, belowTop + ABodyH);
    Result.TipX := cx;
    Result.TipY := ATargetScreen.Bottom;
  end
  else
  begin
    Result.Body := Rect(bodyLeft, ATargetScreen.Top - APointerH - ABodyH,
      bodyLeft + ABodyW, ATargetScreen.Top - APointerH);
    Result.TipX := cx;
    Result.TipY := ATargetScreen.Top;
  end;

  // Keep the pointer base on the body edge, on the straight run between its rounded corners:
  // a base that starts inside a corner's curve makes the outline run back along the edge and
  // strokes a border line straight across the corner.
  margin := TyPopoverTipMargin(ABodyW, APointerH, ACornerInset);
  if Result.TipX < Result.Body.Left + margin then
    Result.TipX := Result.Body.Left + margin;
  if Result.TipX > Result.Body.Right - margin then
    Result.TipX := Result.Body.Right - margin;
end;

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------
function BalloonAccent(AModel: TTyStyleModel; const AClass: string): TTyColor;
begin
  Result := AModel.ResolveStyle('TyButton', AClass, []).Background.Color;
end;

function MeasureLineH(AFontSizeLogical, AWeight, APPI: Integer; const AFontName: string): Integer;
var
  Meas: TBitmap;
begin
  Meas := TBitmap.Create;
  try
    Meas.SetSize(1, 1);
    TyConfigureMeasureFont(Meas.Canvas, AFontName, AFontSizeLogical, AWeight, APPI);
    Result := Meas.Canvas.TextHeight('Ag');
    if Result < 1 then Result := 1;
  finally
    Meas.Free;
  end;
end;

// ---------------------------------------------------------------------------
// TTyBalloonWindow
// ---------------------------------------------------------------------------
constructor TTyBalloonWindow.CreateNew(AOwner: TComponent; Num: Integer);
begin
  inherited CreateNew(AOwner, Num);
  BorderStyle := bsNone;
  TyPreparePopupWindow(Self);   // GTK3: opt into a native POPUP window (switch, default off)
  ShowInTaskBar := stNever;
  FormStyle := fsStayOnTop;
  FPointerH := 8;
end;

procedure TTyBalloonWindow.Paint;
var
  S: TTyStyleSet;
  ppi: Integer;
begin
  if FOwnerHint = nil then Exit;
  S := FOwnerHint.HintStyle;
  if S.Background.Kind = tfkSolid then Color := TyColorToLCL(S.Background.Color);
  ppi := Font.PixelsPerInch; if ppi <= 0 then ppi := 96;
  FOwnerHint.RenderTo(Canvas, ClientWidth, ClientHeight, ppi, FPlacement, FPointerH);
  ApplyShape;
end;

{ Shape the window: rounded body region OR-combined with the pointer triangle.
  No-op on Wayland (no XShape). }
procedure TTyBalloonWindow.ApplyShape;
var
  S: TTyStyleSet;
  d, cW, cH, bodyTop, bodyBot, tipX: Integer;
  bodyRgn, triRgn: HRGN;
  pts: array[0..2] of TPoint;
begin
  if not HandleAllocated then Exit;
  if TyIsWayland then Exit;
  if FOwnerHint = nil then Exit;
  cW := ClientWidth; cH := ClientHeight;
  S := FOwnerHint.HintStyle;
  d := MulDiv(S.BorderRadius, Font.PixelsPerInch, 96) * 2;
  tipX := FPlacement.TipX - FPlacement.Body.Left;

  if FPlacement.Below then
  begin
    bodyTop := FPointerH; bodyBot := cH;
    pts[0] := Point(tipX, 0);
    pts[1] := Point(tipX - FPointerH, FPointerH + 1);
    pts[2] := Point(tipX + FPointerH, FPointerH + 1);
  end
  else
  begin
    bodyTop := 0; bodyBot := cH - FPointerH;
    pts[0] := Point(tipX, cH);
    pts[1] := Point(tipX - FPointerH, cH - FPointerH - 1);
    pts[2] := Point(tipX + FPointerH, cH - FPointerH - 1);
  end;

  if d > 0 then
    bodyRgn := CreateRoundRectRgn(0, bodyTop, cW + 1, bodyBot + 1, d, d)
  else
    bodyRgn := CreateRectRgn(0, bodyTop, cW + 1, bodyBot + 1);
  triRgn := CreatePolygonRgn(pts, 3, LCLType.WINDING);
  CombineRgn(bodyRgn, bodyRgn, triRgn, RGN_OR);
  DeleteObject(triRgn);
  SetWindowRgn(Handle, bodyRgn, True);   // takes ownership of bodyRgn
end;

// ---------------------------------------------------------------------------
// TTyCustomBalloonHint
// ---------------------------------------------------------------------------
constructor TTyCustomBalloonHint.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIcon := biNone;
  FHideInterval := 4000;
  FImageIndex := -1;
  FDelay := 0;
end;

destructor TTyCustomBalloonHint.Destroy;
begin
  HideHint;
  if FTimer <> nil then
    FTimer.OnTimer := nil;   // detach before free so no queued tick re-enters us
  FreeAndNil(FTimer);
  if FDelayTimer <> nil then
    FDelayTimer.OnTimer := nil;
  FreeAndNil(FDelayTimer);
  SetImages(nil);            // off the list's free-notification list
  FreeAndNil(FWin);
  inherited Destroy;
end;

procedure TTyCustomBalloonHint.SetController(AValue: TTyCustomStyleController);
begin
  if FController = AValue then Exit;
  if FController <> nil then FController.RemoveFreeNotification(Self);
  FController := AValue;
  { The controller may sit on another form, or have no owner at all, and the owner's broadcast
    reaches this component only when the two share an owner. Without a free notification a
    freed controller stayed here: ShowAt measured the balloon
    through its Model, and the IDE read it when it saved the form. }
  if FController <> nil then FController.FreeNotification(Self);
end;

procedure TTyCustomBalloonHint.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FController) then FController := nil;
  if (Operation = opRemove) and (AComponent = FImages) then FImages := nil;
end;

procedure TTyCustomBalloonHint.SetImages(AValue: TCustomImageList);
begin
  if FImages = AValue then Exit;
  // A list on another form, or with no owner, is freed without a word otherwise.
  if FImages <> nil then FImages.RemoveFreeNotification(Self);
  FImages := AValue;
  if FImages <> nil then FImages.FreeNotification(Self);
  ResolveImageIndex;
end;

function TTyCustomBalloonHint.GetImageIndex: Integer;
var
  n: Integer;
begin
  // a view of the name whenever the name resolves (TTyCustomImage.GetImageIndex)
  if (FImages <> nil) and (FImageName <> '') then
  begin
    n := TyImageIndexOfName(FImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyCustomBalloonHint.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  FImageIndex := AValue;
  // marked first: a streamed index read before Images is a request that must not vanish
  FImageIndexPending := True;
  ResolveImageIndex;
end;

procedure TTyCustomBalloonHint.SetImageName(const AValue: string);
begin
  FImageName := AValue;
end;

procedure TTyCustomBalloonHint.ResolveImageIndex;
begin
  if not FImageIndexPending then Exit;
  if FImages = nil then Exit;
  FImageIndexPending := False;
  if FImageIndex < 0 then
    FImageName := ''
  else
    FImageName := TyImageNameOfIndex(FImages, FImageIndex);   // '' for a list with no names
end;

function TTyCustomBalloonHint.ImageIndexIsStored: Boolean;
begin
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

procedure TTyCustomBalloonHint.SetDelay(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  FDelay := AValue;
end;

function TTyCustomBalloonHint.HasImage: Boolean;
var
  n: Integer;
begin
  if FImages = nil then Exit(False);
  { A name set and not found is no image, whatever the index says -- the image system's
    rule (the name is the truth); with no name the index decides. }
  if FImageName <> '' then
    n := TyImageIndexOfName(FImages, FImageName)
  else
    n := FImageIndex;
  Result := (n >= 0) and (n < TyImageCount(FImages));
end;

function TTyCustomBalloonHint.IconSlotPx(APPI: Integer): Integer;
var
  sz: TSize;
begin
  if APPI <= 0 then APPI := 96;
  if HasImage then
  begin
    sz := TyImageSizePx(FImages, MulDiv(FImages.Width, APPI, 96), APPI);
    Result := Max(sz.cx, sz.cy);
    if Result < 1 then Result := MulDiv(CIconLogical, APPI, 96);
  end
  else if FIcon <> biNone then
    Result := MulDiv(CIconLogical, APPI, 96)
  else
    Result := 0;
end;

function TTyCustomBalloonHint.ActiveModel: TTyStyleModel;
begin
  if FController <> nil then
    Result := FController.Model
  else
    Result := TyDefaultController.Model;
end;

function TTyCustomBalloonHint.ArrowSizeLogical: Integer;
begin
  { Read from the controller that MEASURED this balloon, not from the default one: a hint
    wired to its own controller would otherwise size its wedge off a different theme than the
    body it hangs on. Negative is meaningless -- a theme that sets one gets no wedge, not an
    inverted one. }
  if FController <> nil then
    Result := FController.Metric(TyBalloonArrowSizeVar, TyBalloonArrowSize)
  else
    Result := TyDefaultController.Metric(TyBalloonArrowSizeVar, TyBalloonArrowSize);
  if Result < 0 then Result := 0;
end;

function TTyCustomBalloonHint.HintStyle: TTyStyleSet;
begin
  Result := ActiveModel.ResolveStyle('TyHint', '', []);
end;

function TTyCustomBalloonHint.CornerInsetPx(ABodyW, ABodyH, APPI: Integer): Integer;
var
  S: TTyStyleSet;
begin
  if APPI <= 0 then APPI := 96;
  S := HintStyle;
  Result := TyClampRadiusPx(MulDiv(S.BorderRadius, APPI, 96), ABodyW, ABodyH);
  if Result < 0 then Result := 0;
  // The stroke rides an inset centreline, so its curve starts that much further in. Same
  // test as the one RenderTo strokes the outline by.
  if (tpBorderColor in S.Present) and (S.BorderWidth > 0) then
    Inc(Result, MulDiv(S.BorderWidth, APPI, 96));
end;

function TTyCustomBalloonHint.PlaceAt(const ATargetScreen: TRect;
  APPI, AScreenW, AScreenH: Integer; out APointerPx: Integer): TTyBalloonPlacement;
begin
  Result := PlaceAt(ATargetScreen, APPI, Rect(0, 0, AScreenW, AScreenH), APointerPx);
end;

function TTyCustomBalloonHint.PlaceAt(const ATargetScreen: TRect; APPI: Integer;
  const AWorkArea: TRect; out APointerPx: Integer): TTyBalloonPlacement;
var
  bodyW, bodyH: Integer;
begin
  if APPI <= 0 then APPI := 96;
  MeasureBody(APPI, bodyW, bodyH);
  APointerPx := MulDiv(ArrowSizeLogical, APPI, 96);
  Result := TyBalloonPlacement(ATargetScreen, bodyW, bodyH, APointerPx,
    AWorkArea, CornerInsetPx(bodyW, bodyH, APPI));
end;

procedure TTyCustomBalloonHint.MeasureBody(APPI: Integer; out ABodyW, ABodyH: Integer);
var
  S: TTyStyleSet;
  Meas: TBitmap;
  fs, titleH, descH, w, maxW, i, iconPx, lh: Integer;
  Lines: TStringList;
begin
  S := HintStyle;
  fs := S.FontSize; if fs <= 0 then fs := 9;
  maxW := 0; titleH := 0; descH := 0;
  Meas := TBitmap.Create;
  Lines := TStringList.Create;
  try
    Meas.SetSize(1, 1);
    if FTitle <> '' then
    begin
      // The title's own font, whatever the style's weight: one size up and bold, the same
      // (fs + 1, 700) the paint pass hands DrawText.
      TyConfigureMeasureFont(Meas.Canvas, S.FontName, fs + 1, 700, APPI);
      w := Meas.Canvas.TextWidth(FTitle);
      if w > maxW then maxW := w;
      titleH := Meas.Canvas.TextHeight('Ag') + MulDiv(CGapLogical, APPI, 96);
    end;
    if FDescription <> '' then
    begin
      TyConfigureMeasureFont(Meas.Canvas, S.FontName, fs, S.FontWeight, APPI);
      lh := Meas.Canvas.TextHeight('Ag');
      Lines.Text := FDescription;
      if Lines.Count = 0 then Lines.Add('');
      for i := 0 to Lines.Count - 1 do
      begin
        w := Meas.Canvas.TextWidth(Lines[i]);
        if w > maxW then maxW := w;
      end;
      descH := Lines.Count * lh;
    end;
  finally
    Lines.Free;
    Meas.Free;
  end;
  iconPx := IconSlotPx(APPI);
  ABodyW := maxW + MulDiv(S.Padding.Left + S.Padding.Right, APPI, 96);
  if iconPx > 0 then Inc(ABodyW, iconPx + MulDiv(CIconGapLogical, APPI, 96));
  ABodyH := titleH + descH + MulDiv(S.Padding.Top + S.Padding.Bottom, APPI, 96);
  if iconPx > 0 then
    ABodyH := Max(ABodyH, iconPx + MulDiv(S.Padding.Top + S.Padding.Bottom, APPI, 96));
end;

procedure TTyCustomBalloonHint.RenderTo(ACanvas: TCanvas; AW, AH, APPI: Integer;
  const APlacement: TTyBalloonPlacement; APointerH: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  ctx: TBGRACanvas2D;
  Lines: TStringList;
  bodyRect, contentRect: TRect;
  cW, cH, ppi, fs, iconPx, slot, padL, padT, padR, tx, lh, tipX, i, bw: Integer;
  pside: TTyPointerSide;
  disc: TTyColor;
  glyph: string;
begin
  S := HintStyle;
  ppi := APPI; if ppi <= 0 then ppi := 96;
  fs := S.FontSize; if fs <= 0 then fs := 9;
  cW := AW; cH := AH;

  tipX := APlacement.TipX - APlacement.Body.Left;

  P := TTyPainter.Create;
  Lines := TStringList.Create;
  try
    P.BeginPaint(ACanvas, Rect(0, 0, AW, AH), ppi);
    ctx := P.Bitmap.Canvas2D;

    if APlacement.Below then
      bodyRect := Rect(0, APointerH, cW, cH)
    else
      bodyRect := Rect(0, 0, cW, cH - APointerH);

    { Body and pointer are ONE closed path. Drawn as two shapes -- a rounded rect, then a
      triangle on top of it -- the body's own border ran straight across the pointer's base,
      so the wedge read as a grey sliver stuck onto a closed box instead of the balloon
      pointing at anything. One outline has no interior edge to stroke, and the pointer's two
      slanted sides pick up the border they never had.

      Only a SOLID body can do this: the wedge is the body's fill carried past its edge, and a
      gradient / image body has no one colour to carry out there. Such a theme keeps the old
      two-step (and, as before, no wedge colour to speak of). }
    bw := 0;
    if (tpBorderColor in S.Present) and (S.BorderWidth > 0) then bw := S.BorderWidth;
    if S.Background.Kind = tfkSolid then
    begin
      if APlacement.Below then pside := tpsTop else pside := tpsBottom;
      P.FillPointerShape(bodyRect, TyUniformCorners(S.BorderRadius), pside,
        tipX, APointerH, APointerH, S.Background.Color, S.BorderColor, bw);
    end
    else
    begin
      if tpBackground in S.Present then
        P.FillBackground(bodyRect, S.Background, S.BorderRadius, bw > 0);
      if bw > 0 then
        P.StrokeBorder(bodyRect, S.BorderRadius, bw, S.BorderColor);
    end;

    // Content layout.
    padL := P.Scale(S.Padding.Left);
    padT := P.Scale(S.Padding.Top);
    padR := P.Scale(S.Padding.Right);
    slot := IconSlotPx(ppi);
    iconPx := 0;
    if slot > 0 then
      iconPx := slot + P.Scale(CIconGapLogical);

    if HasImage then
      { #456: the app's own image, in the slot the built-in icon would have taken. A font
        glyph of our own list takes the balloon's text colour, as TTyImage's does. }
      TyBlitImageScaled(P, FImages, GetImageIndex, bodyRect.Left + padL, bodyRect.Top + padT,
        slot, False, S.TextColor)
    // Icon disc + glyph.
    else if FIcon <> biNone then
    begin
      case FIcon of
        biInfo:    disc := BalloonAccent(ActiveModel, 'primary');
        biWarning: disc := BalloonAccent(ActiveModel, 'primary');
        biError:   disc := BalloonAccent(ActiveModel, 'danger');
      else
        disc := S.TextColor;
      end;
      case FIcon of
        biInfo:    glyph := 'i';
        biWarning: glyph := '!';
        biError:   glyph := '\';   // rendered as a cross-ish mark; replaced below
      else
        glyph := '';
      end;
      if FIcon = biError then glyph := 'x';
      ctx.beginPath;
      ctx.arc(bodyRect.Left + padL + P.Scale(CIconLogical) div 2,
        bodyRect.Top + padT + P.Scale(CIconLogical) div 2,
        P.Scale(CIconLogical) div 2, 0, 2 * Pi, False);
      ctx.fillStyle(TyColorToBGRA(disc));
      TyCtxFill(ctx);
      P.DrawText(Rect(bodyRect.Left + padL, bodyRect.Top + padT,
        bodyRect.Left + padL + P.Scale(CIconLogical),
        bodyRect.Top + padT + P.Scale(CIconLogical)),
        glyph, S.FontName, fs, 700, TyRGB(255, 255, 255), taCenter, tlCenter, False);
    end;

    contentRect := Rect(bodyRect.Left + padL + iconPx, bodyRect.Top + padT,
      bodyRect.Right - padR, bodyRect.Bottom - P.Scale(S.Padding.Bottom));
    tx := contentRect.Top;

    if FTitle <> '' then
    begin
      lh := MeasureLineH(fs + 1, 700, ppi, S.FontName);
      P.DrawText(Rect(contentRect.Left, tx, contentRect.Right, tx + lh),
        FTitle, S.FontName, fs + 1, 700, S.TextColor,
        taLeftJustify, tlCenter, False);
      Inc(tx, lh + P.Scale(CGapLogical));
    end;
    if FDescription <> '' then
    begin
      lh := MeasureLineH(fs, S.FontWeight, ppi, S.FontName);
      Lines.Text := FDescription;
      for i := 0 to Lines.Count - 1 do
      begin
        P.DrawText(Rect(contentRect.Left, tx, contentRect.Right, tx + lh),
          Lines[i], S.FontName, fs, S.FontWeight, S.TextColor,
          taLeftJustify, tlCenter, False);
        Inc(tx, lh);
      end;
    end;

    P.EndPaint;
  finally
    Lines.Free;
    P.Free;
  end;
end;

procedure TTyCustomBalloonHint.ShowFor(AControl: TControl);
var
  tl: TPoint;
begin
  tl := AControl.ClientToScreen(Point(0, 0));
  ShowAt(Rect(tl.X, tl.Y, tl.X + AControl.Width, tl.Y + AControl.Height));
end;

procedure TTyCustomBalloonHint.ShowAt(const ATargetScreen: TRect);
begin
  if FDelay <= 0 then
  begin
    FPending := False;
    if FDelayTimer <> nil then FDelayTimer.Enabled := False;
    ShowNow(ATargetScreen);
    Exit;
  end;
  { #456: wait out Delay first. The target is taken now, as VCL takes it before it waits. }
  FPendingTarget := ATargetScreen;
  FPending := True;
  if FDelayTimer = nil then
  begin
    FDelayTimer := TTimer.Create(nil);
    FDelayTimer.Enabled := False;
    FDelayTimer.OnTimer := @DelayTimerFire;
  end;
  FDelayTimer.Enabled := False;       // a second ShowAt starts the wait again
  FDelayTimer.Interval := FDelay;
  FDelayTimer.Enabled := True;
end;

procedure TTyCustomBalloonHint.DelayTimerFire(Sender: TObject);
begin
  DelayElapsed;
end;

procedure TTyCustomBalloonHint.DelayElapsed;
begin
  if FDelayTimer <> nil then FDelayTimer.Enabled := False;
  if not FPending then Exit;
  FPending := False;
  ShowNow(FPendingTarget);
end;

procedure TTyCustomBalloonHint.ShowNow(const ATargetScreen: TRect);
var
  ppi, pointerPx: Integer;
  pl: TTyBalloonPlacement;
  winRect: TRect;
begin
  if FWin = nil then
    FWin := TTyBalloonWindow.CreateNew(nil);
  FWin.FOwnerHint := Self;

  ppi := Screen.PixelsPerInch; if ppi <= 0 then ppi := 96;
  pl := PlaceAt(ATargetScreen, ppi, TyPopupWorkArea(ATargetScreen), pointerPx);   // #148
  FWin.FPointerH := pointerPx;
  FWin.FPlacement := pl;

  // Window rect = body plus the pointer strip on the pointer side.
  if pl.Below then
    winRect := Rect(pl.Body.Left, pl.Body.Top - pointerPx, pl.Body.Right, pl.Body.Bottom)
  else
    winRect := Rect(pl.Body.Left, pl.Body.Top, pl.Body.Right, pl.Body.Bottom + pointerPx);

  FWin.SetBounds(winRect.Left, winRect.Top,
    winRect.Right - winRect.Left, winRect.Bottom - winRect.Top);
  TyRaisePopupWindow(FWin);   // macOS: above a modal dialog it opens in (#104)
  TyShowPassive(FWin);        // #178: a hint does not take the focus from what it points at
  FWin.SetBounds(winRect.Left, winRect.Top,
    winRect.Right - winRect.Left, winRect.Bottom - winRect.Top);
  FWin.Invalidate;

  if FHideInterval > 0 then
  begin
    if FTimer = nil then
    begin
      FTimer := TTimer.Create(nil);
      FTimer.OnTimer := @TimerFire;
    end;
    FTimer.Enabled := False;
    FTimer.Interval := FHideInterval;
    FTimer.Enabled := True;
  end;
end;

procedure TTyCustomBalloonHint.HideHint;
begin
  FPending := False;
  if FDelayTimer <> nil then FDelayTimer.Enabled := False;
  if FTimer <> nil then FTimer.Enabled := False;
  if (FWin <> nil) and FWin.Visible then
    FWin.Hide;
end;

procedure TTyCustomBalloonHint.TimerFire(Sender: TObject);
begin
  AutoHideElapsed;
end;

procedure TTyCustomBalloonHint.AutoHideElapsed;
begin
  { The auto-hide takes down the balloon that is up, and nothing else (HideHint would also
    cancel a ShowAt that is waiting out its Delay). }
  if FTimer <> nil then FTimer.Enabled := False;
  if (FWin <> nil) and FWin.Visible then
    FWin.Hide;
end;

end.
