unit tyControls.PageScroller;
{$mode objfpc}{$H+}

{ #479. TTyPageScroller -- scroll arrows around one child, VCL's TPageScroller (the Windows
  pager control) drawn by this library.

  The child (Control) keeps its own length along the axis and is stretched across the other
  one, Margin in from every edge. When it is longer than the scroller, a themed arrow button
  appears at each end that has more to show -- none when it fits -- and pressing one scrolls
  the child a step at a time while it is held. With AutoScroll a button scrolls while the
  pointer merely rests on it; with DragScroll (the default) while a drag-and-drop passes over
  it. The wheel scrolls too. Position is the offset, device px, from 0 to the overflow.

  The arrows are windowed buttons above the child, so they cover its ends while they are
  there -- which is where the content they point at continues. They are TTyGlyphButton with
  the 'ghost' class (the flat look of the tool bar's own "more" button) and the theme's filled
  triangles, the scroll-a-strip mark. The scroller's own typeKey is 'TyPageScroller' -- the
  surface round the child: --pagescroller-button-size is the arrows' thickness and
  --pagescroller-step how far one step goes. ButtonSize writes the former into StyleOverride.

  OnScroll is asked before every step and may change its length (0 or less: no step), VCL's
  TPageScroller.OnScroll. Right to left the content is not mirrored -- the child lays itself
  out -- and the arrows stay at the ends they point to. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, ExtCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.GlyphButtons;

const
  TyPageScrollerButtonVar = '--pagescroller-button-size';
  TyPageScrollerButtonDef = 12;
  TyPageScrollerStepVar   = '--pagescroller-step';
  TyPageScrollerStepDef   = 24;
  { How often a held (or hovered, or dragged-over) arrow steps, ms. }
  TyPageScrollerRepeatMs  = 50;

type
  TTyPageScrollerOrientation = (psoHorizontal, psoVertical);
  TTyPageScrollerButton = (psbFirst, psbLast);
  TTyPageScrollerButtonState = (pbsNormal, pbsInvisible, pbsGrayed, pbsDepressed, pbsHot);
  { VCL's TPageScrollEvent: Delta is the step about to be taken, device px. }
  TTyPageScrollEvent = procedure(Sender: TObject; Shift: TShiftState; X, Y: Integer;
    Orientation: TTyPageScrollerOrientation; var Delta: Integer) of object;

  TTyCustomPageScroller = class;

  { Why an arrow is scrolling. }
  TTyPageScrollerRepeat = (psrNone, psrPress, psrHover, psrDrag);

  { One of the two arrows: a ghost glyph button that tells its scroller when it is pressed,
    entered and left, and when a drag passes over it. Owned by the scroller and never stored. }
  TTyPageScrollerArrow = class(TTyGlyphButton)
  private
    FScroller: TTyCustomPageScroller;
    FWhich: TTyPageScrollerButton;
    FArrowHot: Boolean;
    FArrowPressed: Boolean;
  protected
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure DragOver(Source: TObject; X, Y: Integer; State: TDragState;
      var Accept: Boolean); override;
    { Sized by the scroller (--pagescroller-button-size), not by its content: the button's
      own size floor would widen it. }
    procedure DoUpdateSizeConstraints; override;
  public
    constructor CreateArrow(AScroller: TTyCustomPageScroller; AWhich: TTyPageScrollerButton);
    property Which: TTyPageScrollerButton read FWhich;
    property ArrowHot: Boolean read FArrowHot;
    property ArrowPressed: Boolean read FArrowPressed;
  end;

  TTyCustomPageScroller = class(TTyCustomControl)
  private
    FControl: TControl;
    FOrientation: TTyPageScrollerOrientation;
    FAutoScroll: Boolean;
    FDragScroll: Boolean;
    FMargin: Integer;
    FPosition: Integer;
    FOnScroll: TTyPageScrollEvent;
    FArrows: array[TTyPageScrollerButton] of TTyPageScrollerArrow;
    FTimer: TTimer;
    FRepeat: TTyPageScrollerRepeat;
    FRepeatButton: TTyPageScrollerButton;
    FInLayout: Boolean;
    procedure SetControl(AValue: TControl);
    procedure SetOrientation(AValue: TTyPageScrollerOrientation);
    procedure SetAutoScroll(AValue: Boolean);
    procedure SetDragScroll(AValue: Boolean);
    procedure SetMargin(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    function GetButtonSize: Integer;
    procedure SetButtonSize(AValue: Integer);
    procedure EnsureArrows;
    function OwnPPI: Integer;
  protected
    { One tick of a held, hovered or dragged-over arrow: its timer calls it. }
    procedure TimerTick(Sender: TObject);
    function GetStyleTypeKey: string; override;
    procedure Paint; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure AlignControls(AControl: TControl; var RemainingClientRect: TRect); override;
    procedure Resize; override;
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure StyleLayoutChanged; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    function DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    { VCL's Scroll: fires OnScroll, which may change ADelta. }
    procedure Scroll(Shift: TShiftState; X, Y: Integer;
      AOrientation: TTyPageScrollerOrientation; var ADelta: Integer); virtual;
    { The room the child is laid out in: the client rect inside the frame. }
    function ContentRect: TRect;
    { What the arrows tell the scroller. }
    procedure BeginRepeat(AButton: TTyPageScrollerButton; AWhy: TTyPageScrollerRepeat);
    procedure EndRepeat(AWhy: TTyPageScrollerRepeat);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure InsertControl(AControl: TControl; Index: Integer); override;
    procedure RemoveControl(AControl: TControl); override;
    { Lays the child and the arrows out now. }
    procedure UpdateScroller;
    { How long the child is along the axis with its margins, and how long the scroller is
      there (inside its frame); device px. }
    function ContentExtent: Integer;
    function ViewExtent: Integer;
    { How far Position can go: the overflow, 0 when the child fits. }
    function MaxPosition: Integer;
    { One step of AButton, as a press takes it: OnScroll first, then Position moves. }
    procedure ScrollStep(AButton: TTyPageScrollerButton; Shift: TShiftState = []);
    { The step's length before OnScroll, device px: --pagescroller-step. }
    function StepPx: Integer;
    { The arrow's device-px thickness: --pagescroller-button-size. }
    function ButtonSizePx: Integer;
    { VCL's GetButtonState. }
    function GetButtonState(AButton: TTyPageScrollerButton): TTyPageScrollerButtonState;
    { The arrow control at that end (shown or not). }
    function Arrow(AButton: TTyPageScrollerButton): TTyPageScrollerArrow;
    { Whether an arrow is scrolling, and why. }
    property Repeating: TTyPageScrollerRepeat read FRepeat;
    { The scrolled child. Assigning a control makes it a child of the scroller; the first
      control dropped into an empty scroller becomes it, as in VCL. }
    property Control: TControl read FControl write SetControl;
    property Orientation: TTyPageScrollerOrientation read FOrientation write SetOrientation
      default psoHorizontal;
    { Scroll while the pointer rests on an arrow, without a press. }
    property AutoScroll: Boolean read FAutoScroll write SetAutoScroll default False;
    { Scroll while a drag-and-drop passes over an arrow. }
    property DragScroll: Boolean read FDragScroll write SetDragScroll default True;
    { The arrows' thickness, logical px: a view of --pagescroller-button-size, written into
      StyleOverride (only the override goes into the form file). Reads what is in force. }
    property ButtonSize: Integer read GetButtonSize write SetButtonSize stored False;
    { Room between the scroller's edges and the child, logical px. }
    property Margin: Integer read FMargin write SetMargin default 0;
    { The scroll offset, device px, 0..MaxPosition. }
    property Position: Integer read FPosition write SetPosition default 0;
    property OnScroll: TTyPageScrollEvent read FOnScroll write FOnScroll;
  end;

  { TTyPageScroller publishes TTyCustomPageScroller's properties; everything lives in
    TTyCustomPageScroller. }
  TTyPageScroller = class(TTyCustomPageScroller)
  published
    property Version;
    property Align;
    property Anchors;
    property BorderSpacing;
    property Constraints;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property ParentShowHint;
    property PopupMenu;
    property TabOrder;
    property TabStop;
    property DragCursor;
    property DragKind;
    property DragMode;
    property OnClick;
    property OnDblClick;
    property OnContextPopup;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDrag;
    property OnStartDrag;
    property OnEnter;
    property OnExit;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnResize;
    property OnPaint;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Control;
    property Orientation;
    property AutoScroll;
    property DragScroll;
    property ButtonSize;
    property Margin;
    property Position;
    property OnScroll;
  end;

implementation

uses
  tyControls.Css.Parser;   // TyOverrideWith

{ ---- TTyPageScrollerArrow ---- }

constructor TTyPageScrollerArrow.CreateArrow(AScroller: TTyCustomPageScroller;
  AWhich: TTyPageScrollerButton);
begin
  inherited Create(AScroller);   // owned by the scroller: never streamed, freed with it
  FScroller := AScroller;
  FWhich := AWhich;
  ControlStyle := ControlStyle + [csNoDesignVisible];
  TabStop := False;
  ShowCaption := False;
  StyleClass := 'ghost';
  { The arrow is as thin as --pagescroller-button-size says (12 px by default); a button's
    padding on both sides would leave its triangle no room at all. The look -- fill, hover,
    press, ink -- stays the theme's. }
  StyleOverride := 'padding: 0;';
  Visible := False;
end;

procedure TTyPageScrollerArrow.DoUpdateSizeConstraints;
begin
  Constraints.MinWidth := 0;
  Constraints.MinHeight := 0;
end;

procedure TTyPageScrollerArrow.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button = mbLeft) and (FScroller <> nil) and FScroller.IsEnabled then
  begin
    FArrowPressed := True;
    FScroller.BeginRepeat(FWhich, psrPress);
  end;
end;

procedure TTyPageScrollerArrow.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FArrowPressed := False;
    if FScroller <> nil then FScroller.EndRepeat(psrPress);
  end;
end;

procedure TTyPageScrollerArrow.MouseEnter;
begin
  inherited MouseEnter;
  FArrowHot := True;
  if (FScroller <> nil) and FScroller.AutoScroll and FScroller.IsEnabled then
    FScroller.BeginRepeat(FWhich, psrHover);
end;

procedure TTyPageScrollerArrow.MouseLeave;
begin
  inherited MouseLeave;
  FArrowHot := False;
  if FScroller <> nil then FScroller.EndRepeat(psrHover);
end;

procedure TTyPageScrollerArrow.DragOver(Source: TObject; X, Y: Integer; State: TDragState;
  var Accept: Boolean);
begin
  inherited DragOver(Source, X, Y, State, Accept);
  Accept := False;   // nothing is dropped on an arrow; it only scrolls under the drag
  if FScroller = nil then Exit;
  if State = dsDragLeave then
    FScroller.EndRepeat(psrDrag)
  else if FScroller.DragScroll and FScroller.IsEnabled then
    FScroller.BeginRepeat(FWhich, psrDrag);
end;

{ ---- TTyCustomPageScroller ---- }

constructor TTyCustomPageScroller.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls] - [csSetCaption];
  AccessibleRole := larGroup;
  FOrientation := psoHorizontal;
  FDragScroll := True;
  FRepeat := psrNone;
  Width := 150;
  Height := 45;
end;

destructor TTyCustomPageScroller.Destroy;
begin
  FreeAndNil(FTimer);   // first, so it cannot fire into a scroller being taken down
  inherited Destroy;
end;

function TTyCustomPageScroller.GetStyleTypeKey: string;
begin
  Result := 'TyPageScroller';
end;

function TTyCustomPageScroller.OwnPPI: Integer;
begin
  Result := Font.PixelsPerInch;
  if Result <= 0 then Result := 96;
end;

procedure TTyCustomPageScroller.EnsureArrows;
var
  b: TTyPageScrollerButton;
begin
  for b := Low(b) to High(b) do
    if FArrows[b] = nil then
    begin
      FArrows[b] := TTyPageScrollerArrow.CreateArrow(Self, b);
      FArrows[b].Parent := Self;
    end;
end;

function TTyCustomPageScroller.Arrow(AButton: TTyPageScrollerButton): TTyPageScrollerArrow;
begin
  Result := FArrows[AButton];
end;

function TTyCustomPageScroller.ButtonSizePx: Integer;
begin
  Result := MulDiv(StyleMetric(TyPageScrollerButtonVar, TyPageScrollerButtonDef), OwnPPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomPageScroller.StepPx: Integer;
begin
  Result := MulDiv(StyleMetric(TyPageScrollerStepVar, TyPageScrollerStepDef), OwnPPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomPageScroller.GetButtonSize: Integer;
begin
  Result := StyleMetric(TyPageScrollerButtonVar, TyPageScrollerButtonDef);
end;

procedure TTyCustomPageScroller.SetButtonSize(AValue: Integer);
var
  theme: Integer;
begin
  if AValue < 1 then AValue := 1;
  { Set to what it shows, nothing is rewritten (the Object Inspector, a copy, Assign). }
  if GetButtonSize = AValue then Exit;
  { Saying what the theme says is saying nothing: the declaration goes. }
  theme := ActiveController.Metric(TyPageScrollerButtonVar, TyPageScrollerButtonDef);
  if theme = AValue then
    StyleOverride := TyOverrideWith(StyleOverride, TyPageScrollerButtonVar, '')
  else
    StyleOverride := TyOverrideWith(StyleOverride, TyPageScrollerButtonVar,
      IntToStr(AValue) + 'px');
end;

procedure TTyCustomPageScroller.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;
  UpdateScroller;
end;

function TTyCustomPageScroller.ContentRect: TRect;
var
  S: TTyStyleSet;
  bw: Integer;
begin
  Result := ClientRect;
  S := CurrentStyle;
  if TyBorderVisible(S) then bw := MulDiv(S.BorderWidth, OwnPPI, 96) else bw := 0;
  if bw > 0 then InflateRect(Result, -bw, -bw);
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

function TTyCustomPageScroller.ContentExtent: Integer;
var
  m: Integer;
begin
  Result := 0;
  if (FControl = nil) or not FControl.Visible then Exit;
  m := MulDiv(FMargin, OwnPPI, 96);
  if FOrientation = psoHorizontal then Result := FControl.Width + 2 * m
  else Result := FControl.Height + 2 * m;
end;

function TTyCustomPageScroller.ViewExtent: Integer;
var
  r: TRect;
begin
  r := ContentRect;
  if FOrientation = psoHorizontal then Result := r.Right - r.Left
  else Result := r.Bottom - r.Top;
end;

function TTyCustomPageScroller.MaxPosition: Integer;
begin
  Result := ContentExtent - ViewExtent;
  if Result < 0 then Result := 0;
end;

procedure TTyCustomPageScroller.UpdateScroller;
var
  r: TRect;
  m, bs, mx: Integer;
  showFirst, showLast: Boolean;
  b: TTyPageScrollerButton;
begin
  if FInLayout or ([csLoading, csDestroying] * ComponentState <> []) then Exit;
  FInLayout := True;
  try
    EnsureArrows;
    r := ContentRect;
    m := MulDiv(FMargin, OwnPPI, 96);
    bs := ButtonSizePx;
    mx := MaxPosition;
    if FPosition > mx then FPosition := mx;
    if FPosition < 0 then FPosition := 0;
    if (FControl <> nil) and (FControl.Parent = Self) then
    begin
      { Along the axis the child keeps its own length; across it, it fills the room. }
      if FOrientation = psoHorizontal then
        FControl.SetBounds(r.Left + m - FPosition, r.Top + m, FControl.Width,
          r.Bottom - r.Top - 2 * m)
      else
        FControl.SetBounds(r.Left + m, r.Top + m - FPosition, r.Right - r.Left - 2 * m,
          FControl.Height);
    end;
    { An arrow at each end with more to show; none while the child fits. }
    showFirst := (mx > 0) and (FPosition > 0);
    showLast := (mx > 0) and (FPosition < mx);
    for b := Low(b) to High(b) do
    begin
      FArrows[b].Controller := Controller;
      if FOrientation = psoHorizontal then
      begin
        if b = psbFirst then
        begin
          FArrows[b].GlyphKind := tgTriangleLeft;
          FArrows[b].SetBounds(r.Left, r.Top, bs, r.Bottom - r.Top);
        end
        else
        begin
          FArrows[b].GlyphKind := tgTriangleRight;
          FArrows[b].SetBounds(r.Right - bs, r.Top, bs, r.Bottom - r.Top);
        end;
      end
      else
      begin
        if b = psbFirst then
        begin
          FArrows[b].GlyphKind := tgTriangleUp;
          FArrows[b].SetBounds(r.Left, r.Top, r.Right - r.Left, bs);
        end
        else
        begin
          FArrows[b].GlyphKind := tgTriangleDown;
          FArrows[b].SetBounds(r.Left, r.Bottom - bs, r.Right - r.Left, bs);
        end;
      end;
    end;
    FArrows[psbFirst].Visible := showFirst;
    FArrows[psbLast].Visible := showLast;
    for b := Low(b) to High(b) do
      if FArrows[b].Visible then FArrows[b].BringToFront;
    { An arrow that went away while it was scrolling has nothing left to scroll. }
    if (FRepeat <> psrNone) and not FArrows[FRepeatButton].Visible then
    begin
      FRepeat := psrNone;
      if FTimer <> nil then FTimer.Enabled := False;
    end;
  finally
    FInLayout := False;
  end;
  Invalidate;
end;

procedure TTyCustomPageScroller.AlignControls(AControl: TControl; var RemainingClientRect: TRect);
begin
  { Not inherited: the scroller places its child and its arrows itself. }
  if FInLayout then Exit;
  UpdateScroller;
end;

procedure TTyCustomPageScroller.Resize;
begin
  inherited Resize;
  UpdateScroller;
end;

procedure TTyCustomPageScroller.Loaded;
var
  i: Integer;
begin
  inherited Loaded;
  { A form that names no Control: the first child is it, as one dropped in would be. }
  if FControl = nil then
    for i := 0 to ControlCount - 1 do
      if not (Controls[i] is TTyPageScrollerArrow) then
      begin
        Control := Controls[i];
        Break;
      end;
  UpdateScroller;
end;

procedure TTyCustomPageScroller.InsertControl(AControl: TControl; Index: Integer);
begin
  inherited InsertControl(AControl, Index);
  { VCL's CM_CONTROLCHANGE: the first control put into an empty scroller is the one it
    scrolls. While a form is read the Control reference comes on its own. }
  if (FControl = nil) and not (AControl is TTyPageScrollerArrow)
     and not (csLoading in ComponentState) then
    Control := AControl;
end;

procedure TTyCustomPageScroller.RemoveControl(AControl: TControl);
begin
  if AControl = FControl then
  begin
    FControl.RemoveFreeNotification(Self);
    FControl := nil;
    FPosition := 0;
  end;
  if (AControl is TTyPageScrollerArrow) then
  begin
    if AControl = FArrows[psbFirst] then FArrows[psbFirst] := nil;
    if AControl = FArrows[psbLast] then FArrows[psbLast] := nil;
  end;
  inherited RemoveControl(AControl);
  if not (csDestroying in ComponentState) then UpdateScroller;
end;

procedure TTyCustomPageScroller.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent <> nil) and (AComponent = FControl) then
  begin
    FControl := nil;
    FPosition := 0;
    if not (csDestroying in ComponentState) then UpdateScroller;
  end;
end;

procedure TTyCustomPageScroller.SetControl(AValue: TControl);
begin
  if AValue = Self then Exit;
  if FControl = AValue then Exit;
  if FControl <> nil then FControl.RemoveFreeNotification(Self);
  FControl := AValue;
  { Another child starts at its start -- but a form's Position, read before its Control
    reference is fixed up, is the form's. }
  if not (csLoading in ComponentState) then FPosition := 0;
  if FControl <> nil then
  begin
    FControl.FreeNotification(Self);
    if not (csLoading in ComponentState) and (FControl.Parent <> Self) then
      FControl.Parent := Self;
  end;
  UpdateScroller;
end;

procedure TTyCustomPageScroller.SetOrientation(AValue: TTyPageScrollerOrientation);
begin
  if FOrientation = AValue then Exit;
  FOrientation := AValue;
  FPosition := 0;
  UpdateScroller;
end;

procedure TTyCustomPageScroller.SetAutoScroll(AValue: Boolean);
begin
  if FAutoScroll = AValue then Exit;
  FAutoScroll := AValue;
  if not FAutoScroll then EndRepeat(psrHover);
end;

procedure TTyCustomPageScroller.SetDragScroll(AValue: Boolean);
begin
  if FDragScroll = AValue then Exit;
  FDragScroll := AValue;
  if not FDragScroll then EndRepeat(psrDrag);
end;

procedure TTyCustomPageScroller.SetMargin(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FMargin = AValue then Exit;
  FMargin := AValue;
  UpdateScroller;
end;

procedure TTyCustomPageScroller.SetPosition(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  { Read from a form the child is not in yet; the clamp waits for Loaded. }
  if not (csLoading in ComponentState) and (AValue > MaxPosition) then AValue := MaxPosition;
  if FPosition = AValue then Exit;
  FPosition := AValue;
  UpdateScroller;
end;

procedure TTyCustomPageScroller.Scroll(Shift: TShiftState; X, Y: Integer;
  AOrientation: TTyPageScrollerOrientation; var ADelta: Integer);
begin
  if Assigned(FOnScroll) then FOnScroll(Self, Shift, X, Y, AOrientation, ADelta);
end;

procedure TTyCustomPageScroller.ScrollStep(AButton: TTyPageScrollerButton; Shift: TShiftState);
var
  d: Integer;
  p: TPoint;
begin
  if MaxPosition <= 0 then Exit;
  d := StepPx;
  { Where the pointer is over the scroller, as VCL hands it on; nowhere without a window. }
  if HandleAllocated then p := ScreenToClient(Mouse.CursorPos) else p := Point(0, 0);
  Scroll(Shift, p.X, p.Y, FOrientation, d);
  if d <= 0 then Exit;
  if AButton = psbFirst then Position := FPosition - d
  else Position := FPosition + d;
end;

procedure TTyCustomPageScroller.BeginRepeat(AButton: TTyPageScrollerButton;
  AWhy: TTyPageScrollerRepeat);
begin
  if (FRepeat <> psrNone) and (FRepeatButton = AButton) then Exit;   // already at it
  FRepeat := AWhy;
  FRepeatButton := AButton;
  ScrollStep(AButton);   // at once: a click is one step
  if FRepeat = psrNone then Exit;   // the step reached the end and took the arrow away
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Enabled := False;
    FTimer.Interval := TyPageScrollerRepeatMs;
    FTimer.OnTimer := @TimerTick;
  end;
  FTimer.Enabled := True;
end;

procedure TTyCustomPageScroller.EndRepeat(AWhy: TTyPageScrollerRepeat);
begin
  if FRepeat <> AWhy then Exit;
  FRepeat := psrNone;
  if FTimer <> nil then FTimer.Enabled := False;
end;

procedure TTyCustomPageScroller.TimerTick(Sender: TObject);
begin
  if FRepeat = psrNone then
  begin
    if FTimer <> nil then FTimer.Enabled := False;
    Exit;
  end;
  ScrollStep(FRepeatButton);
end;

function TTyCustomPageScroller.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if Result or not IsEnabled or (MaxPosition <= 0) then Exit;
  { Down (or away from the reader) goes towards the end, whichever way the strip runs. }
  if WheelDelta < 0 then ScrollStep(psbLast, Shift) else ScrollStep(psbFirst, Shift);
  Result := True;
end;

function TTyCustomPageScroller.DoMouseWheelHorz(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheelHorz(Shift, WheelDelta, MousePos);
  if Result or not IsEnabled or (MaxPosition <= 0) then Exit;
  if WheelDelta > 0 then ScrollStep(psbLast, Shift) else ScrollStep(psbFirst, Shift);
  Result := True;
end;

function TTyCustomPageScroller.GetButtonState(AButton: TTyPageScrollerButton): TTyPageScrollerButtonState;
var
  a: TTyPageScrollerArrow;
begin
  a := FArrows[AButton];
  if (a = nil) or not a.Visible then Exit(pbsInvisible);
  if not IsEnabled then Exit(pbsGrayed);
  if a.ArrowPressed then Exit(pbsDepressed);
  if a.ArrowHot then Exit(pbsHot);
  Result := pbsNormal;
end;

procedure TTyCustomPageScroller.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    DrawFrame(P, Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top), CurrentStyle);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomPageScroller.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

initialization
  RegisterClass(TTyPageScroller);
end.
