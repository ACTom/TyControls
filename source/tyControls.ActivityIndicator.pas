unit tyControls.ActivityIndicator;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Controls, Graphics, ExtCtrls,
  BGRABitmapTypes, BGRACanvas2D,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.StyleModel;

{ Advance a rotation (degrees) by AMs of a APeriodMs full turn, wrapped to [0,360). }
function TyActivityAdvance(ACurrentDeg: Double; AMs, APeriodMs: Integer): Double;

type
  { #455. What the indicator draws. aitArc is the spinning arc it always drew; the other five
    are VCL's TActivityIndicator types, drawn as vectors in the theme's colours rather than from
    bitmaps:
      aitMomentumDots    five dots running round a circle, slow at the top and fast at the
                         bottom, so they bunch up and spread out (Windows 8 / 10)
      aitRotatingSector  a ring of eight sectors; the lit one moves round, two fading behind it
      aitSectorRing      the sectors light one by one until the ring is full, then go out one
                         by one
      aitRotatingLines   twelve spokes, the head darkest and the rest fading behind it
      aitRefresh         a refresh arrow (an arc of Sweep with a head) turning round
    The other two busy shapes of the library are controls of their own: TTyGearActivityIndicator
    (a spinning gear) and TTyActivityBar (a bar with a block sliding along it). }
  TTyActivityIndicatorType = (aitArc, aitMomentumDots, aitRotatingSector, aitSectorRing,
    aitRotatingLines, aitRefresh);

  { #455. VCL's preset sizes: 24, 32, 48 and 64 px squares, scaled with the DPI. aisCustom
    (the default, and first here, unlike VCL: a control born before its fields are set is
    already custom) leaves Width and Height to the form. }
  TTyActivityIndicatorSize = (aisCustom, aisSmall, aisMedium, aisLarge, aisXLarge);

const
  { #455. VCL's FrameDelay default: ms per animation frame. }
  TyActivityFrameDelayDefault = 50;
  { The frames each type takes for one cycle, so a cycle lasts FrameDelay times this. The arc's
    22 keeps the 1.1 s turn it always had. }
  TyActivityFramesPerCycle: array[TTyActivityIndicatorType] of Integer =
    (22, 40, 16, 32, 24, 22);
  { The steps a stepped type moves in per cycle (0 = it moves smoothly): the sectors and the
    spokes jump from one to the next as VCL's frames do. The sector ring takes two passes of
    eight, one filling and one emptying. }
  TyActivityStepsPerCycle: array[TTyActivityIndicatorType] of Integer =
    (0, 0, 8, 16, 12, 0);
  { The presets' edges, logical px. }
  TyActivityIndicatorSizes: array[TTyActivityIndicatorSize] of Integer = (0, 24, 32, 48, 64);
  { #455. The token IndicatorColor is a view of. 'transparent' (the base theme's value) means
    none: the lit parts take TyActivityIndicatorFill's background. }
  TyActivityIndicatorColorToken = '--activity-indicator-color';
  { The parts each stepped type is cut into. }
  TyActivitySectorCount = 8;
  TyActivityLineCount = 12;
  TyActivityDotCount = 5;

{ #455. The momentum dots at APhase (0..1) of a cycle: for each dot, whether it shows and
  its angle in degrees (0 = 12 o'clock, clockwise). A dot runs one lap per cycle with a speed
  of 1 - 0.6 cos (slow at the top, fast at the bottom), each a little behind the one ahead, and
  is out of sight for the last part of the cycle, so the five gather at the top and start again.
  Pure, for the tests. }
procedure TyActivityMomentumDots(APhase: Double; out AVisible: array of Boolean;
  out AAngleDeg: array of Double);

{ #455. How lit sector / spoke AIndex of ACount is at step AStep, 0..1 (0 = the track's colour,
  1 = the full accent):
    aitRotatingSector  the head (AStep mod ACount) is 1, the two behind it 0.6 and 0.3
    aitSectorRing      steps 0..ACount-1 light sectors 0..AStep; steps ACount..2*ACount-1
                       put them out again in the same order
    aitRotatingLines   the head is 1, each one behind it fades by 1/ACount, none under 0.15
  Any other type: 0. Pure, for the tests. }
function TyActivityPartLevel(AType: TTyActivityIndicatorType; AIndex, ACount, AStep: Integer): Double;

type
  { An INDETERMINATE spinner. No value; `Active` starts/stops the animation. Themed as itself
    -- 'TyActivityIndicator' (the track: the faint ring, the unlit sectors and spokes) and
    'TyActivityIndicatorFill' (the lit part), or IndicatorColor for this indicator alone. A busy
    spinner is a different UI category from a data display: it is routinely muted, or drawn
    on a modal dim where it must read light-on-dark, and the common flat look wants a
    TRANSPARENT track — none of which was reachable while the ring was nailed to the
    gauge's sunk track token. Animates only when Active AND painted (has a parent handle);
    headless it is static. }
  TTyCustomActivityIndicator = class(TTyGraphicControl)
  private
    FActive: Boolean;
    FThickness: Integer;
    FSweep: Integer;      // the arc's and the refresh arrow's length (degrees)
    { Where in the cycle the animation is, in ms, 0..CycleMs-1. Whole ms, not a running sum of
      fractions: a float phase added up tick by tick landed a hair short of a step boundary, and
      a stepped type showed one step twice and skipped the next (review of #455). }
    FElapsed: Integer;
    FIndicatorType: TTyActivityIndicatorType;
    FIndicatorSize: TTyActivityIndicatorSize;
    FFrameDelay: Word;
    FTimer: TTimer;
    procedure SetActive(const AValue: Boolean);
    procedure SetThickness(const AValue: Integer);
    procedure SetSweep(const AValue: Integer);
    procedure SetIndicatorType(const AValue: TTyActivityIndicatorType);
    procedure SetIndicatorSize(const AValue: TTyActivityIndicatorSize);
    procedure SetFrameDelay(const AValue: Word);
    function GetIndicatorColor: TColor;
    procedure SetIndicatorColor(const AValue: TColor);
    function GetAngle: Double;
    function GetCycleMs: Integer;
    function GetPhase: Double;
    { Keeps the place in the cycle when the cycle's length changes (FrameDelay, IndicatorType). }
    procedure RescaleElapsed(AOldCycle: Integer);
    procedure EnsureTimer;
    procedure HandleTimer(Sender: TObject);
    procedure UpdateRunning;
    function TickMs: Integer;
  protected
    function GetStyleTypeKey: string; override;   // 'TyActivityIndicator' (+ 'Fill' sub-part)
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { A preset IndicatorSize holds the control at its square, as VCL's does: a width or height
      the form or the designer asks for is replaced by the preset's, at this control's DPI. }
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    // Step seam (no wall-clock): advance the animation by AMs; returns True (always moves).
    function AdvanceAnimation(AMs: Integer): Boolean;
    { The colour the lit parts are drawn in now: IndicatorColor (or the theme's
      --activity-indicator-color) when it is set, else TyActivityIndicatorFill's background. }
    function IndicatorColorInForce: TTyColor;
    { The step a stepped type shows now (0 for the smooth ones). }
    function CurrentStep: Integer;
    // Read-only current rotation of the arc and the refresh arrow, for tests/introspection.
    property Angle: Double read GetAngle;
    // Where in its cycle the animation is, 0..1.
    property Phase: Double read GetPhase;
    // How long one cycle of the current type lasts: FrameDelay * TyActivityFramesPerCycle.
    property CycleMs: Integer read GetCycleMs;
    property Active: Boolean read FActive write SetActive default True;
    { The arc's and the dots' and the sectors' ring width, the spokes' width and the refresh
      arrow's stroke, logical px; a dot is this wide. }
    property Thickness: Integer read FThickness write SetThickness default 6;
    { The arc's and the refresh arrow's length, degrees (10..350). The other types are whole
      rings or dots and do not read it. }
    property Sweep: Integer read FSweep write SetSweep default 270;
    property IndicatorType: TTyActivityIndicatorType read FIndicatorType
      write SetIndicatorType default aitArc;
    property IndicatorSize: TTyActivityIndicatorSize read FIndicatorSize
      write SetIndicatorSize default aisCustom;
    { VCL's speed: ms per frame, lower is faster. A cycle lasts FrameDelay times the frames of
      the type (TyActivityFramesPerCycle). 1..65535. }
    property FrameDelay: Word read FFrameDelay write SetFrameDelay
      default TyActivityFrameDelayDefault;
    { The lit parts' colour for this indicator: a view of --activity-indicator-color in its
      own StyleOverride (`stored False`, as TTyRichEdit.PaperColor is of --paper). clDefault:
      not set here -- the theme's token, else TyActivityIndicatorFill. A system colour is
      written as its RGB at the moment it is set. }
    property IndicatorColor: TColor read GetIndicatorColor write SetIndicatorColor
      stored False default clDefault;
  end;

  { TTyActivityIndicator publishes TTyCustomActivityIndicator's properties; everything lives in TTyCustomActivityIndicator. }
  TTyActivityIndicator = class(TTyCustomActivityIndicator)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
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
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Active;
    property Thickness;
    property Sweep;
    property IndicatorType;
    property IndicatorSize;
    property FrameDelay;
    property IndicatorColor;
    property Align;
    property Anchors;
  end;

implementation

uses
  LCLType,                 // MulDiv
  tyControls.Css.Parser;   // TyOverrideWith -- IndicatorColor writes StyleOverride

const
  cSmoothTickMs = 16;      // the smooth types repaint at about 60 per second
  cDotRunShare = 0.82;     // the share of a cycle a momentum dot is in sight
  cDotLag = 0.06;          // how far (of a cycle) each dot runs behind the one ahead

function TyActivityAdvance(ACurrentDeg: Double; AMs, APeriodMs: Integer): Double;
begin
  if APeriodMs <= 0 then Exit(ACurrentDeg);
  Result := ACurrentDeg + 360 * (AMs / APeriodMs);
  while Result >= 360 do Result := Result - 360;
  while Result < 0 do Result := Result + 360;
end;

procedure TyActivityMomentumDots(APhase: Double; out AVisible: array of Boolean;
  out AAngleDeg: array of Double);
var
  i: Integer;
  u, s: Double;
begin
  for i := 0 to High(AVisible) do
  begin
    AVisible[i] := False;
    if i <= High(AAngleDeg) then AAngleDeg[i] := 0;
    u := APhase - i * cDotLag;
    u := u - Floor(u);
    if u >= cDotRunShare then Continue;      // gathered at the top, out of sight
    s := u / cDotRunShare;                   // 0..1 of its lap
    AVisible[i] := True;
    // the integral of a speed of 1 - 0.6 cos(2 pi s): slow at the top, fast at the bottom
    if i <= High(AAngleDeg) then
      AAngleDeg[i] := 360 * (s - 0.6 * Sin(2 * Pi * s) / (2 * Pi));
  end;
end;

function TyActivityPartLevel(AType: TTyActivityIndicatorType; AIndex, ACount, AStep: Integer): Double;
var
  head, behind: Integer;
begin
  Result := 0;
  if ACount <= 0 then Exit;
  case AType of
    aitRotatingSector, aitRotatingLines:
      begin
        head := AStep mod ACount;
        if head < 0 then Inc(head, ACount);
        behind := (head - AIndex) mod ACount;   // how many places behind the head
        if behind < 0 then Inc(behind, ACount);
        if AType = aitRotatingSector then
          case behind of
            0: Result := 1;
            1: Result := 0.6;
            2: Result := 0.3;
          else
            Result := 0;
          end
        else
          Result := Max(0.15, 1 - behind / ACount);
      end;
    aitSectorRing:
      begin
        AStep := AStep mod (2 * ACount);
        if AStep < 0 then Inc(AStep, 2 * ACount);
        if AStep < ACount then
        begin
          if AIndex <= AStep then Result := 1;            // filling
        end
        else if AIndex > AStep - ACount then Result := 1; // emptying, in the same order
      end;
  end;
end;

constructor TTyCustomActivityIndicator.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FActive := True;
  FThickness := 6;
  FSweep := 270;
  FElapsed := 0;
  FIndicatorType := aitArc;
  FIndicatorSize := aisCustom;
  FFrameDelay := TyActivityFrameDelayDefault;
  Width := 32;
  Height := 32;
end;

destructor TTyCustomActivityIndicator.Destroy;
begin
  FreeAndNil(FTimer);
  inherited Destroy;
end;

function TTyCustomActivityIndicator.GetStyleTypeKey: string;
begin
  { Its own key, not the gauge's: a skin can now mute or fully clear the spinner's track
    (the flat look) without flattening every gauge track in the app. }
  Result := 'TyActivityIndicator';
end;

function TTyCustomActivityIndicator.GetCycleMs: Integer;
begin
  Result := Integer(FFrameDelay) * TyActivityFramesPerCycle[FIndicatorType];
end;

function TTyCustomActivityIndicator.GetPhase: Double;
begin
  if CycleMs <= 0 then Exit(0);
  Result := (FElapsed mod CycleMs) / CycleMs;
end;

procedure TTyCustomActivityIndicator.RescaleElapsed(AOldCycle: Integer);
begin
  if (AOldCycle > 0) and (CycleMs > 0) then
    FElapsed := MulDiv(FElapsed mod AOldCycle, CycleMs, AOldCycle) mod CycleMs
  else
    FElapsed := 0;
end;

function TTyCustomActivityIndicator.GetAngle: Double;
begin
  Result := GetPhase * 360;
end;

function TTyCustomActivityIndicator.CurrentStep: Integer;
var
  n: Integer;
begin
  n := TyActivityStepsPerCycle[FIndicatorType];
  if n <= 0 then Exit(0);
  if CycleMs <= 0 then Exit(0);
  // integer arithmetic: the step a tick of CycleMs div n lands on is exactly the next one
  Result := (FElapsed mod CycleMs) * n div CycleMs;
  if Result >= n then Result := n - 1;
end;

function TTyCustomActivityIndicator.TickMs: Integer;
var
  n: Integer;
begin
  { A stepped type changes only once a step: repainting it more often draws the same picture
    again. A smooth one is repainted about 60 times a second. }
  n := TyActivityStepsPerCycle[FIndicatorType];
  if n > 0 then
    Result := Max(1, CycleMs div n)
  else
    Result := Max(1, Min(cSmoothTickMs, CycleMs));
end;

procedure TTyCustomActivityIndicator.EnsureTimer;
begin
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Enabled := False;
    FTimer.Interval := TickMs;
    FTimer.OnTimer := @HandleTimer;
  end;
end;

function TTyCustomActivityIndicator.AdvanceAnimation(AMs: Integer): Boolean;
var
  c: Integer;
begin
  c := CycleMs;
  if (c > 0) and (AMs > 0) then
    FElapsed := (FElapsed mod c + AMs mod c) mod c;
  Result := True;
end;

procedure TTyCustomActivityIndicator.HandleTimer(Sender: TObject);
begin
  { #149: hidden since the last tick, taken off its parent, or in the designer: stop. }
  UpdateRunning;
  if not FTimer.Enabled then Exit;
  AdvanceAnimation(FTimer.Interval);
  Invalidate;
end;

procedure TTyCustomActivityIndicator.UpdateRunning;
begin
  { #149: and only while it can be seen, and not in the form designer -- hidden, in a hidden
    panel or on a hidden form, it repainted for nothing. The tick stops it (HandleTimer);
    shown again, it is painted, and Paint starts it here. }
  if FActive and (Parent <> nil) and Parent.HandleAllocated and IsVisible
     and not (csDesigning in ComponentState) then
  begin
    EnsureTimer;
    if FTimer.Interval <> Cardinal(TickMs) then FTimer.Interval := TickMs;
    FTimer.Enabled := True;
  end
  else if FTimer <> nil then
    FTimer.Enabled := False;
end;

procedure TTyCustomActivityIndicator.SetActive(const AValue: Boolean);
begin
  if FActive = AValue then Exit;
  FActive := AValue;
  UpdateRunning;
  Invalidate;
end;

procedure TTyCustomActivityIndicator.SetThickness(const AValue: Integer);
begin
  if FThickness = AValue then Exit;
  FThickness := Math.Max(1, AValue);
  Invalidate;
end;

procedure TTyCustomActivityIndicator.SetSweep(const AValue: Integer);
var v: Integer;
begin
  v := AValue;
  if v < 10 then v := 10 else if v > 350 then v := 350;
  if FSweep = v then Exit;
  FSweep := v;
  Invalidate;
end;

procedure TTyCustomActivityIndicator.SetIndicatorType(const AValue: TTyActivityIndicatorType);
var
  old: Integer;
begin
  if FIndicatorType = AValue then Exit;
  old := CycleMs;
  FIndicatorType := AValue;
  RescaleElapsed(old);
  UpdateRunning;     // the tick of a stepped type is not a smooth one's
  Invalidate;
end;

procedure TTyCustomActivityIndicator.SetIndicatorSize(const AValue: TTyActivityIndicatorSize);
begin
  if FIndicatorSize = AValue then Exit;
  FIndicatorSize := AValue;
  SetBounds(Left, Top, Width, Height);   // a preset takes its square now
end;

procedure TTyCustomActivityIndicator.SetFrameDelay(const AValue: Word);
var
  v: Word;
  old: Integer;
begin
  v := AValue;
  if v < 1 then v := 1;      // 0 would be a cycle of no length: no motion at all
  if FFrameDelay = v then Exit;
  old := CycleMs;
  FFrameDelay := v;
  RescaleElapsed(old);
  UpdateRunning;
end;

procedure TTyCustomActivityIndicator.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
var
  ppi: Integer;
begin
  if FIndicatorSize <> aisCustom then
  begin
    { From the preset and the DPI alone, never from the size it had: the DPI pass scales the
      bounds and the font, and a size derived from the old one would be scaled twice. }
    ppi := Font.PixelsPerInch;
    if ppi <= 0 then ppi := 96;
    AWidth := MulDiv(TyActivityIndicatorSizes[FIndicatorSize], ppi, 96);
    AHeight := AWidth;
  end;
  inherited SetBounds(ALeft, ATop, AWidth, AHeight);
end;

function TTyCustomActivityIndicator.GetIndicatorColor: TColor;
var
  c: TTyColor;
begin
  // a transparent colour is no colour: not set
  if OwnStyleColor(TyActivityIndicatorColorToken, c) and (TyAlphaOf(c) > 0) then
    Result := TyColorToLCL(c)
  else
    Result := clDefault;
end;

procedure TTyCustomActivityIndicator.SetIndicatorColor(const AValue: TColor);
var
  rgb: TColor;
begin
  { Set to the value it shows, nothing is rewritten (TTyCustomRichEdit.SetPaperColor). }
  if GetIndicatorColor = AValue then Exit;
  if (AValue = clDefault) or (AValue = clNone) then
    StyleOverride := TyOverrideWith(StyleOverride, TyActivityIndicatorColorToken, '')
  else
  begin
    rgb := ColorToRGB(AValue);
    StyleOverride := TyOverrideWith(StyleOverride, TyActivityIndicatorColorToken,
      Format('#%.2X%.2X%.2X', [Red(rgb), Green(rgb), Blue(rgb)]));
  end;
end;

function TTyCustomActivityIndicator.IndicatorColorInForce: TTyColor;
begin
  Result := StyleColor(TyActivityIndicatorColorToken, TyRGBA(0, 0, 0, 0));
  if TyAlphaOf(Result) = 0 then
    { Sub-part key derived from the box key so the two can never drift apart. }
    Result := ActiveController.Model.ResolveStyle(GetStyleTypeKey + 'Fill', StyleClass, [])
      .Background.Color;
end;

{ A colour between the track's (ALevel 0) and the accent (1): the accent laid over the track
  at ALevel -- so a transparent track fades the accent out rather than towards black. }
function LevelColor(ATrack, AAccent: TTyColor; ALevel: Double): TBGRAPixel;
var
  t, a: TBGRAPixel;
begin
  t := TyColorToBGRA(ATrack);
  a := TyColorToBGRA(AAccent);
  if ALevel <= 0 then Exit(t);
  if ALevel >= 1 then Exit(a);
  if t.alpha = 0 then
  begin
    Result := a;
    Result.alpha := Round(a.alpha * ALevel);
  end
  else
    Result := MergeBGRA(t, Round(255 * (1 - ALevel)), a, Round(255 * ALevel));
end;

procedure TTyCustomActivityIndicator.Paint;
var
  P: TTyPainter;
  trackS: TTyStyleSet;
  accent: TTyColor;
  R: TRect;
  ctx: TBGRACanvas2D;
  cx, cy, radius, a0, a1, gap, ang, rIn, rOut, ex, ey, hs: Double;
  th, i, n, step: Integer;
  vis: array[0..TyActivityDotCount - 1] of Boolean;
  angs: array[0..TyActivityDotCount - 1] of Double;
begin
  UpdateRunning;   // begin animating once we have a paintable handle
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ClientWidth, ClientHeight);
    P.BeginPaint(Canvas, ClientRect, Font.PixelsPerInch);
    TyApplyStyleOpacity(Self, P, CurrentStyle);   // :disabled { opacity } — this control self-draws (no DrawFrame)
    trackS := CurrentStyle;                       // TyActivityIndicator track
    accent := IndicatorColorInForce;
    th := P.Scale(FThickness);
    cx := (R.Left + R.Right) / 2;
    cy := (R.Top + R.Bottom) / 2;
    radius := (Math.Min(R.Right - R.Left, R.Bottom - R.Top) - th) / 2;
    step := CurrentStep;
    if radius >= 1 then
    begin
      ctx := P.Bitmap.Canvas2D;
      ctx.lineWidth := th;
      ctx.lineCap := 'round';
      case FIndicatorType of
        aitMomentumDots:
          begin
            TyActivityMomentumDots(GetPhase, vis, angs);
            ctx.fillStyle(TyColorToBGRA(accent));
            for i := 0 to TyActivityDotCount - 1 do
              if vis[i] then
              begin
                ang := DegToRad(angs[i] - 90);      // 0 deg = 12 o'clock
                ctx.beginPath;
                ctx.arc(cx + radius * Cos(ang), cy + radius * Sin(ang), th / 2, 0, 2 * Pi, False);
                TyCtxFill(ctx);
              end;
          end;
        aitRotatingSector, aitSectorRing:
          begin
            { Eight sectors of the ring with a gap of a quarter sector between them, butt
              ended so the gaps are straight cuts. Sector 0 starts at 12 o'clock. }
            n := TyActivitySectorCount;
            ctx.lineCap := 'butt';
            gap := 2 * Pi / n * 0.25;
            for i := 0 to n - 1 do
            begin
              a0 := -Pi / 2 + i * 2 * Pi / n + gap / 2;
              a1 := a0 + 2 * Pi / n - gap;
              ctx.beginPath;
              ctx.arc(cx, cy, radius, a0, a1, False);
              ctx.strokeStyle(LevelColor(trackS.Background.Color, accent,
                TyActivityPartLevel(FIndicatorType, i, n, step)));
              TyCtxStroke(ctx);
            end;
          end;
        aitRotatingLines:
          begin
            { Twelve spokes from 45 % to 100 % of the radius (the round cap reaches the edge),
              spoke 0 at 12 o'clock. }
            n := TyActivityLineCount;
            rOut := radius;
            rIn := radius * 0.45;
            for i := 0 to n - 1 do
            begin
              ang := -Pi / 2 + i * 2 * Pi / n;
              ctx.beginPath;
              ctx.moveTo(cx + rIn * Cos(ang), cy + rIn * Sin(ang));
              ctx.lineTo(cx + rOut * Cos(ang), cy + rOut * Sin(ang));
              ctx.strokeStyle(LevelColor(trackS.Background.Color, accent,
                TyActivityPartLevel(aitRotatingLines, i, n, step)));
              TyCtxStroke(ctx);
            end;
          end;
        aitRefresh:
          begin
            { An arc of Sweep with an arrow head at its leading end, the whole turning. The
              radius leaves room for the head, which is two strokes wide. }
            hs := th * 1.6;
            radius := (Math.Min(R.Right - R.Left, R.Bottom - R.Top)) / 2 - hs;
            if radius >= 1 then
            begin
              a0 := DegToRad(Angle - 90);
              a1 := a0 + DegToRad(FSweep);
              ctx.beginPath;
              ctx.arc(cx, cy, radius, a0, a1, False);
              ctx.strokeStyle(TyColorToBGRA(accent));
              TyCtxStroke(ctx);
              // the head: a triangle on the arc's end, pointing along it
              ex := cx + radius * Cos(a1);
              ey := cy + radius * Sin(a1);
              ctx.beginPath;
              ctx.moveTo(ex + hs * Cos(a1), ey + hs * Sin(a1));                 // outward
              ctx.lineTo(ex - hs * Cos(a1), ey - hs * Sin(a1));                 // inward
              ctx.lineTo(ex + hs * 1.2 * Cos(a1 + Pi / 2), ey + hs * 1.2 * Sin(a1 + Pi / 2));
              ctx.closePath;
              ctx.fillStyle(TyColorToBGRA(accent));
              TyCtxFill(ctx);
            end;
          end;
      else
        begin
          // aitArc: a faint full track ring under a rotating accent arc
          ctx.beginPath;
          ctx.arc(cx, cy, radius, 0, 2 * Pi, False);
          ctx.strokeStyle(TyColorToBGRA(trackS.Background.Color));
          TyCtxStroke(ctx);
          ctx.beginPath;
          ctx.arc(cx, cy, radius, DegToRad(Angle), DegToRad(Angle + FSweep), False);
          ctx.strokeStyle(TyColorToBGRA(accent));
          TyCtxStroke(ctx);
        end;
      end;
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

end.
