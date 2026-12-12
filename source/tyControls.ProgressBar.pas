unit tyControls.ProgressBar;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Controls, Graphics, ExtCtrls, ComCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller, tyControls.Animation;
type
  { #492. LCL's and VCL's TProgressBarState (pbsNormal, pbsError, pbsPaused): LCL has it from
    4.0 in ComCtrls, and this IS that type there, so code written against TProgressBar compiles
    unchanged; on 3.0, which lacks it, the same names are declared here. }
{$IF DECLARED(TProgressBarState)}
  TTyProgressBarState = TProgressBarState;
{$ELSE}
  TTyProgressBarState = (pbsNormal, pbsError, pbsPaused);
{$ENDIF}

  { All four fill directions LCL has (TProgressBarOrientation, comctrls.pp:1801):
    left->right, bottom->up, right->left and top->down. The last two used to be
    unreachable, so an RTL layout and a "draining" meter could not be drawn at all. }
  TTyProgressOrientation = (tpoHorizontal, tpoVertical, tpoRightToLeft, tpoTopDown);

  TTyCustomProgressBar = class(TTyGraphicControl)
  private
    FMin, FMax, FPosition, FStep: Integer;
    FAnimEnabled: Boolean;
    FBarShowText: Boolean;
    FBarTextFormat: string;
    FOnChange: TNotifyEvent;
    FOrientation: TTyProgressOrientation;
    FPosAnim: TTyAnimator;     // 0..1 traversal driving FAnimFrom -> FAnimTo
    FAnimFrom, FAnimTo: Single; // displayed-position endpoints (in Min..Max units)
    FTimer: TTimer;            // lazy; only created when actually animating
    { #492. }
    FStyle: TProgressBarStyle;
    FMarqueeInterval: Integer;
    FState: TTyProgressBarState;
    FMarqueePhase: Double;     // where the marquee block is, 0..1 across the track
    FMarqueeTimer: TTimer;     // lazy; only while the marquee can be seen moving
    procedure SetStyle(AValue: TProgressBarStyle);
    procedure SetMarqueeInterval(AValue: Integer);
    procedure SetState(AValue: TTyProgressBarState);
    procedure SetAnimationsEnabled(AValue: Boolean);
    procedure SetMin(const AValue: Integer);
    procedure SetMax(const AValue: Integer);
    procedure SetPosition(const AValue: Integer);
    procedure SetOrientation(const AValue: TTyProgressOrientation);
    procedure SetStep(const AValue: Integer);
    procedure SetBarShowText(const AValue: Boolean);
    procedure SetBarTextFormat(const AValue: string);
    procedure EnsureTimer;
    procedure HandleTimer(Sender: TObject);
  protected
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    // Current displayed (possibly mid-animation) position, eased between the
    // from/to endpoints. At rest this equals the logical FPosition.
    function DisplayPos: Single;
    // Steppable animation seam (no wall-clock): advance the fill ease by AMs and
    // return True iff the eased progress changed. The lazy TTimer drives it at
    // runtime; tests drive it directly via an access subclass.
    function AdvanceAnimation(AMs: Integer): Boolean;
    // Force the *animating* path toward AValue (clamped) regardless of handle
    // state. Runtime always routes through SetPosition (which snaps headless);
    // this is the test seam so the animation is reachable without a window.
    procedure SetPositionAnimating(AValue: Integer);
    { #492. Starts the marquee's timer when it can be seen moving -- Style is pbstMarquee,
      AnimationsEnabled, the bar enabled and visible on a parent with a window, not in the
      designer -- and stops it otherwise. Paint and every tick ask again. }
    procedure UpdateMarquee;
    { #492. Step seam: moves the marquee on by ATicks steps of MarqueeInterval (no wall
      clock); the timer calls it with 1. }
    procedure AdvanceMarquee(ATicks: Integer);
    { #492. The fill for State: the fill as it is for pbsNormal; for pbsError --progress-error,
      for pbsPaused --progress-paused -- the bar's own StyleOverride first, then the theme. The
      built-in base layer defines them as var(--danger) / var(--warning), so a theme that leaves
      them out gets its own danger / warning colours. }
    function StateFill(const AFill: TTyFill): TTyFill;
    { #492. Whether the marquee timer is running, and its interval (-1 without one); tests. }
    function MarqueeRunning: Boolean;
    function MarqueeTimerInterval: Integer;
    { #492. The marquee timer's tick: asks UpdateMarquee again (the bar may have been hidden,
      disabled or taken off its parent since), then steps once if it still runs. }
    procedure MarqueeTick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Advance by Step, clamped to Min..Max -- the idiomatic
      `for i := 1 to n do begin Work; Bar.StepIt; end` loop, which had no equivalent
      here at all. LCL: include/progressbar.inc:235-241. }
    procedure StepIt;
    { Advance by an explicit delta, clamped the same way. LCL: progressbar.inc:256. }
    procedure StepBy(ADelta: Integer);
    { The text BarShowText draws, with the template already filled in. Public so a host
      can put the same string somewhere else (a status line) without re-deriving it. }
    function BarText: string;
    property Min: Integer read FMin write SetMin default 0;
    property Max: Integer read FMax write SetMax default 100;
    property Position: Integer read FPosition write SetPosition default 0;
    // v3/C4: which way the fill grows. A per-instance layout choice (mirrors LCL
    // TProgressBar.Orientation), not a theme metric.
    property Orientation: TTyProgressOrientation read FOrientation write SetOrientation default tpoHorizontal;
    { The increment StepIt uses. LCL: comctrls.pp:1853, same default. }
    property Step: Integer read FStep write SetStep default 10;
    { Draw the progress as text inside the bar -- the '47%' readout that otherwise
      needs a separate label kept in sync by hand, even though three sibling controls
      here already render their own value. LCL: comctrls.pp:1855, same default. }
    property BarShowText: Boolean read FBarShowText write SetBarShowText default False;
    { The template BarShowText fills in: %v = Position, %l = Min, %u = Max,
      %p = percent. LCL hard-codes '%v from [%l-%u] (=%p%%)' in the gtk interface
      (include/progressbar.inc:48) and gives no way to change it; ours defaults to the
      plain percentage, which is what the readout is actually used for, and is
      settable. }
    property BarTextFormat: string read FBarTextFormat write SetBarTextFormat;
    // On by default. When enabled and the control has a window handle, changing
    // Position eases the fill from the old to the new value; with no handle
    // (every render test) it snaps, preserving the existing exact-pixel tests.
    { #492: and moves the marquee (Style = pbstMarquee); off, the marquee block stands still. }
    property AnimationsEnabled: Boolean read FAnimEnabled write SetAnimationsEnabled default True;
    { #492. LCL's and VCL's Style: pbstNormal fills up to Position; pbstMarquee shows a block
      that runs along the track over and over -- busy, for how long nobody knows -- and ignores
      Position and BarShowText. It moves only while it can be seen and AnimationsEnabled is on. }
    property Style: TProgressBarStyle read FStyle write SetStyle default pbstNormal;
    { #492. VCL's MarqueeInterval: the milliseconds between two steps of the marquee; smaller
      is faster. One step moves the block 1/150 of a run, so 10 (the default) runs the track in
      1.5 s. }
    property MarqueeInterval: Integer read FMarqueeInterval write SetMarqueeInterval default 10;
    { #492. VCL's State (LCL 4's TProgressBar has it too): pbsError draws the fill in
      --progress-error (else the theme's --danger), pbsPaused in --progress-paused (else
      --warning); pbsNormal is the theme's TyProgressFill. }
    property State: TTyProgressBarState read FState write SetState default pbsNormal;
    { #492. Where the marquee block is: 0 off the start of the track, 1 off its end. }
    property MarqueePhase: Double read FMarqueePhase;
    // Fired whenever Position (or Min/Max) actually changes — i.e. after the
    // "if = then Exit" guard in the setters, so a same-value set never fires.
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { TTyProgressBar publishes TTyCustomProgressBar's properties; everything lives in TTyCustomProgressBar. }
  TTyProgressBar = class(TTyCustomProgressBar)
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
    property Min;
    property Max;
    property Position;
    property Orientation;
    property Step;
    property BarShowText;
    property BarTextFormat;
    property AnimationsEnabled;
    property Style;
    property MarqueeInterval;
    property State;
    property OnChange;
    property Align;
    property Anchors;
  end;

function TyProgressFillRect(const ATrack: TRect; AMin, AMax, APosition: Integer;
  AOrientation: TTyProgressOrientation = tpoHorizontal): TRect;

implementation

const
  cMarqueeSteps   = 150;    // steps of MarqueeInterval for the block to run the track once
  cMarqueeSegment = 0.25;   // the block, as a part of the track

{ Where a block ASeg long is at APhase (0..1) on a track from AFrom to ATo: wholly before it at
  0, wholly past it at 1, clipped to the track. Empty (Y <= X) when it is off the track. }
function MarqueeSpan(APhase: Double; AFrom, ATo, ASeg: Integer): TPoint;
var
  travel: Double;
  a: Integer;
begin
  travel := (ATo - AFrom) + ASeg;
  a := AFrom - ASeg + Round(APhase * travel);
  Result.X := Math.Max(a, AFrom);
  Result.Y := Math.Min(a + ASeg, ATo);
end;

function TyProgressFillRect(const ATrack: TRect; AMin, AMax, APosition: Integer;
  AOrientation: TTyProgressOrientation = tpoHorizontal): TRect;
var
  TrackLen, Travel, Pos0, FillLen: Integer;
begin
  Result := ATrack;
  { Default: empty, collapsed against the direction's ORIGIN edge -- left, bottom, right
    or top. Every one of the four is one case here, so a new direction cannot be added
    to the enum and quietly fall through to "horizontal", which is what happened to
    right-to-left and top-down before they existed. }
  case AOrientation of
    tpoVertical:
      begin
        Result.Top := Result.Bottom;
        TrackLen := ATrack.Bottom - ATrack.Top;
      end;
    tpoTopDown:
      begin
        Result.Bottom := Result.Top;
        TrackLen := ATrack.Bottom - ATrack.Top;
      end;
    tpoRightToLeft:
      begin
        Result.Left := Result.Right;
        TrackLen := ATrack.Right - ATrack.Left;
      end;
  else
    Result.Right := Result.Left;
    TrackLen := ATrack.Right - ATrack.Left;
  end;
  Travel := AMax - AMin;
  if Travel <= 0 then
    Exit;  // degenerate: Max <= Min → zero fill
  Pos0 := APosition - AMin;
  if Pos0 <= 0 then
    Exit;  // Pos <= Min → zero fill
  if Pos0 >= Travel then
  begin
    // Pos >= Max → full fill
    case AOrientation of
      tpoVertical:     Result.Top := ATrack.Top;
      tpoTopDown:      Result.Bottom := ATrack.Bottom;
      tpoRightToLeft:  Result.Left := ATrack.Left;
    else
      Result.Right := ATrack.Right;
    end;
    Exit;
  end;
  // Normal case: scale the fill length by Pos0/Travel.
  FillLen := (TrackLen * Pos0) div Travel;
  case AOrientation of
    tpoVertical:     Result.Top := ATrack.Bottom - FillLen;   // grows from the bottom up
    tpoTopDown:      Result.Bottom := ATrack.Top + FillLen;   // drains from the top down
    tpoRightToLeft:  Result.Left := ATrack.Right - FillLen;   // grows leftward
  else
    Result.Right := ATrack.Left + FillLen;
  end;
end;

{ TTyCustomProgressBar }

constructor TTyCustomProgressBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMin := 0;
  FMax := 100;
  FPosition := 0;
  FStep := 10;                  // LCL's default (comctrls.pp:1853)
  FBarShowText := False;
  FBarTextFormat := '%p%%';     // the readout people actually want: "47%"
  FAnimEnabled := True;
  // Fill-ease animator: 0..1 traversal in ~120ms, decelerating. Start settled at
  // the rest endpoint so DisplayPos == FPosition before any change.
  FPosAnim.Progress := 1;
  FPosAnim.Target := 1;
  FPosAnim.DurationMs := 120;
  FPosAnim.Easing := teEaseOutCubic;
  FAnimFrom := FPosition;
  FAnimTo := FPosition;
  FStyle := pbstNormal;
  FMarqueeInterval := 10;     // VCL's default
  FState := pbsNormal;
  FMarqueePhase := 0.5;       // standing still, the block is in the middle
  Width := 200;
  Height := TyDensityHeight(ActiveController, 20);
end;

destructor TTyCustomProgressBar.Destroy;
begin
  // FTimer is owned by Self (would be freed by DestroyComponents), but free it
  // explicitly first so the OnTimer callback can never fire mid-teardown.
  FreeAndNil(FTimer);
  FreeAndNil(FMarqueeTimer);
  inherited Destroy;
end;

function TTyCustomProgressBar.GetStyleTypeKey: string;
begin
  Result := 'TyProgressBar';
end;

procedure TTyCustomProgressBar.EnsureTimer;
begin
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Enabled := False;
    FTimer.Interval := 16;  // ~60fps
    FTimer.OnTimer := @HandleTimer;
  end;
end;

procedure TTyCustomProgressBar.HandleTimer(Sender: TObject);
begin
  if AdvanceAnimation(FTimer.Interval) then
    Invalidate;
  if not FPosAnim.Running then
    FTimer.Enabled := False;
end;

function TTyCustomProgressBar.AdvanceAnimation(AMs: Integer): Boolean;
begin
  Result := FPosAnim.Advance(AMs);
end;

function TTyCustomProgressBar.DisplayPos: Single;
begin
  Result := TyLerpF(FAnimFrom, FAnimTo, FPosAnim.Eased);
end;

procedure TTyCustomProgressBar.SetPositionAnimating(AValue: Integer);
var
  Clamped: Integer;
begin
  Clamped := AValue;
  if Clamped < FMin then Clamped := FMin;
  if Clamped > FMax then Clamped := FMax;
  // Arm the ease from the currently displayed position to the new target,
  // independent of handle state (test seam). FPosition still tracks the logical
  // value for Min/Max/value semantics.
  FAnimFrom := DisplayPos;
  FAnimTo := Clamped;
  FPosAnim.Progress := 0;
  FPosAnim.Target := 1;
  FPosition := Clamped;
  Invalidate;
end;

procedure TTyCustomProgressBar.SetMin(const AValue: Integer);
begin
  if FMin = AValue then Exit;
  FMin := AValue;
  if FPosition < FMin then FPosition := FMin;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyCustomProgressBar.SetMax(const AValue: Integer);
begin
  if FMax = AValue then Exit;
  FMax := AValue;
  if FPosition > FMax then FPosition := FMax;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyCustomProgressBar.SetPosition(const AValue: Integer);
var
  Clamped: Integer;
begin
  Clamped := AValue;
  if Clamped < FMin then Clamped := FMin;
  if Clamped > FMax then Clamped := FMax;
  if FPosition = Clamped then Exit;
  // A graphic control has no window handle of its own; it paints onto its
  // parent. "Has a window to animate into" therefore means the parent's handle
  // is allocated. Headless render tests parent to an unshown form (no handle),
  // so this snaps — keeping the existing exact-pixel progress tests green.
  if FAnimEnabled and (Parent <> nil) and Parent.HandleAllocated then
  begin
    // Animate: ease the displayed fill from where it is now to the new value.
    FAnimFrom := DisplayPos;
    FAnimTo := Clamped;
    FPosAnim.Progress := 0;
    FPosAnim.Target := 1;
    EnsureTimer;
    FTimer.Enabled := True;
  end
  else
  begin
    // Headless (no window handle) or animations off: snap so DisplayPos == new
    // immediately. Every render test runs handle-less, so this keeps the
    // existing exact-pixel progress tests green.
    FAnimFrom := Clamped;
    FAnimTo := Clamped;
    FPosAnim.SetTargetImmediate(1);
  end;
  FPosition := Clamped;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyCustomProgressBar.SetStyle(AValue: TProgressBarStyle);
begin
  if FStyle = AValue then Exit;
  FStyle := AValue;
  UpdateMarquee;
  Invalidate;
end;

procedure TTyCustomProgressBar.SetMarqueeInterval(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FMarqueeInterval = AValue then Exit;
  FMarqueeInterval := AValue;
  if FMarqueeTimer <> nil then FMarqueeTimer.Interval := AValue;
end;

procedure TTyCustomProgressBar.SetState(AValue: TTyProgressBarState);
begin
  if FState = AValue then Exit;
  FState := AValue;
  Invalidate;
end;

procedure TTyCustomProgressBar.SetAnimationsEnabled(AValue: Boolean);
begin
  if FAnimEnabled = AValue then Exit;
  FAnimEnabled := AValue;
  UpdateMarquee;
end;

procedure TTyCustomProgressBar.UpdateMarquee;
begin
  { A graphic control paints onto its parent: "can be seen moving" needs the parent's window.
    Headless tests have none, so the block stands still there and renders are exact. }
  if (FStyle = pbstMarquee) and FAnimEnabled and Enabled and IsVisible and (Parent <> nil)
     and Parent.HandleAllocated and not (csDesigning in ComponentState) then
  begin
    if FMarqueeTimer = nil then
    begin
      FMarqueeTimer := TTimer.Create(Self);
      FMarqueeTimer.Enabled := False;
      FMarqueeTimer.OnTimer := @MarqueeTick;
    end;
    FMarqueeTimer.Interval := FMarqueeInterval;
    FMarqueeTimer.Enabled := True;
  end
  else if FMarqueeTimer <> nil then
    FMarqueeTimer.Enabled := False;
end;

function TTyCustomProgressBar.MarqueeRunning: Boolean;
begin
  Result := (FMarqueeTimer <> nil) and FMarqueeTimer.Enabled;
end;

function TTyCustomProgressBar.MarqueeTimerInterval: Integer;
begin
  if FMarqueeTimer <> nil then Result := FMarqueeTimer.Interval else Result := -1;
end;

procedure TTyCustomProgressBar.AdvanceMarquee(ATicks: Integer);
begin
  FMarqueePhase := FMarqueePhase + ATicks / cMarqueeSteps;
  FMarqueePhase := FMarqueePhase - Floor(FMarqueePhase);
  Invalidate;
end;

procedure TTyCustomProgressBar.MarqueeTick(Sender: TObject);
begin
  { Hidden, disabled or taken off its parent since the last tick: stop. }
  UpdateMarquee;
  if MarqueeRunning then AdvanceMarquee(1);
end;

function TTyCustomProgressBar.StateFill(const AFill: TTyFill): TTyFill;
begin
  Result := AFill;
  case FState of
    pbsError:
      begin
        Result := Default(TTyFill);
        Result.Kind := tfkSolid;
        Result.Color := StyleColor('--progress-error', AFill.Color);
      end;
    pbsPaused:
      begin
        Result := Default(TTyFill);
        Result.Kind := tfkSolid;
        Result.Color := StyleColor('--progress-paused', AFill.Color);
      end;
  end;
end;

procedure TTyCustomProgressBar.SetOrientation(const AValue: TTyProgressOrientation);
begin
  if FOrientation = AValue then Exit;
  FOrientation := AValue;
  Invalidate;
end;

procedure TTyCustomProgressBar.SetStep(const AValue: Integer);
begin
  if FStep = AValue then Exit;
  FStep := AValue;    // no clamp: LCL allows a negative Step, i.e. a counting-down bar
end;

procedure TTyCustomProgressBar.SetBarShowText(const AValue: Boolean);
begin
  if FBarShowText = AValue then Exit;
  FBarShowText := AValue;
  Invalidate;
end;

procedure TTyCustomProgressBar.SetBarTextFormat(const AValue: string);
begin
  if FBarTextFormat = AValue then Exit;
  FBarTextFormat := AValue;
  if FBarShowText then Invalidate;
end;

procedure TTyCustomProgressBar.StepIt;
begin
  StepBy(FStep);
end;

procedure TTyCustomProgressBar.StepBy(ADelta: Integer);
begin
  { Straight through the setter, so the clamp, the repaint, the ease and OnChange are
    the same ones a Position write gets. LCL reaches around its own setter here
    (progressbar.inc:237) and pays for it with a StepIt that skips the notification. }
  Position := FPosition + ADelta;
end;

function TTyCustomProgressBar.BarText: string;
var
  Travel, Pct: Integer;
begin
  Travel := FMax - FMin;
  if Travel <= 0 then Pct := 0
  else Pct := Round(((FPosition - FMin) * 100.0) / Travel);
  Result := FBarTextFormat;
  Result := StringReplace(Result, '%v', IntToStr(FPosition), [rfReplaceAll]);
  Result := StringReplace(Result, '%l', IntToStr(FMin), [rfReplaceAll]);
  Result := StringReplace(Result, '%u', IntToStr(FMax), [rfReplaceAll]);
  Result := StringReplace(Result, '%p', IntToStr(Pct), [rfReplaceAll]);
  // '%%' last, so a literal percent sign in the template survives the substitutions
  // above rather than being eaten by whichever one ran into it first.
  Result := StringReplace(Result, '%%', '%', [rfReplaceAll]);
end;

procedure TTyCustomProgressBar.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, FillS: TTyStyleSet;
  R, TrackR, FillR: TRect;
  BW, DispPos, seg: Integer;
  Ink: TTyColor;
  span: TPoint;
  ph: Double;
begin
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    DrawFrame(P, R, S);
    // Inset the fill track by the border width so the fill doesn't paint over the border
    BW := P.Scale(S.BorderWidth);
    TrackR := Rect(R.Left + BW, R.Top + BW, R.Right - BW, R.Bottom - BW);
    // Resolve fill style for the progress fill. Drive the fill geometry from the
    // displayed (possibly mid-animation) position; at rest DisplayPos == FPosition
    // so headless renders are pixel-identical to the pre-animation behavior.
    DispPos := Round(DisplayPos);
    FillS := ActiveController.Model.ResolveStyle('TyProgressFill', '', []);
    FillS.Background := StateFill(FillS.Background);   // #492: pbsError / pbsPaused
    if FStyle = pbstMarquee then
    begin
      { #492: a block running along the track the way the fill grows; Position and the text
        do not apply. }
      ph := FMarqueePhase;
      if FOrientation in [tpoRightToLeft, tpoVertical] then ph := 1 - ph;
      if FOrientation in [tpoVertical, tpoTopDown] then
      begin
        seg := Math.Max(1, Round((TrackR.Bottom - TrackR.Top) * cMarqueeSegment));
        span := MarqueeSpan(ph, TrackR.Top, TrackR.Bottom, seg);
        FillR := Rect(TrackR.Left, span.X, TrackR.Right, span.Y);
      end
      else
      begin
        seg := Math.Max(1, Round((TrackR.Right - TrackR.Left) * cMarqueeSegment));
        span := MarqueeSpan(ph, TrackR.Left, TrackR.Right, seg);
        FillR := Rect(span.X, TrackR.Top, span.Y, TrackR.Bottom);
      end;
      if (FillR.Right > FillR.Left) and (FillR.Bottom > FillR.Top) then
        P.FillBackground(FillR, FillS.Background, TyUniformCorners(FillS.BorderRadius));
      P.EndPaint;
      Exit;
    end;
    FillR := TyProgressFillRect(TrackR, FMin, FMax, DispPos, FOrientation);
    if (FillR.Right > FillR.Left) and (FillR.Bottom > FillR.Top) then
    begin
      // Full fill (Position >= Max) matches the track edge-to-edge, so round all four
      // corners. A partial fill is anchored at its origin (left for horizontal, bottom for
      // vertical) and its leading edge sits mid-track, so round only the ORIGIN corners and
      // keep the leading edge square — otherwise the fill looks like a floating pill.
      if DispPos >= FMax then
        P.FillBackground(FillR, FillS.Background, TyUniformCorners(FillS.BorderRadius))
      else
        case FOrientation of
          tpoVertical:
            P.FillBackground(FillR, FillS.Background,
              TyCorners(0, 0, FillS.BorderRadius, FillS.BorderRadius));  // bottom-anchored: BR, BL
          tpoTopDown:
            P.FillBackground(FillR, FillS.Background,
              TyCorners(FillS.BorderRadius, FillS.BorderRadius, 0, 0));  // top-anchored: TL, TR
          tpoRightToLeft:
            P.FillBackground(FillR, FillS.Background,
              TyCorners(0, FillS.BorderRadius, FillS.BorderRadius, 0));  // right-anchored: TR, BR
        else
          P.FillBackground(FillR, FillS.Background,
            TyCorners(FillS.BorderRadius, 0, 0, FillS.BorderRadius));    // left-anchored: TL, BL
        end;
    end;
    if FBarShowText then
    begin
      { The readout's ink. 'TyProgressBar' has no color declaration in any shipped
        theme, and an undeclared TextColor resolves to $00000000 -- alpha 0 -- which is
        how TTyTrackBar's ShowValue managed to reserve a strip and then paint nothing
        into it for its whole life. So: the theme's own ink when a theme states one,
        and the muted 'TyTextHint' ink (which every theme does define) when it does
        not. No colour is written down here. }
      if tpTextColor in S.Present then
        Ink := S.TextColor
      else
        Ink := ActiveController.Model.ResolveStyle('TyTextHint', '', []).TextColor;
      P.DrawText(TrackR, BarText, S.FontName,
        TyResolveFontSize(S, ParentFont, Font.Size, ActiveController), S.FontWeight,
        Ink, taCenter, tlCenter, False);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomProgressBar.Paint;
begin
  UpdateMarquee;   // #492: begin moving once there is a window to move in
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
