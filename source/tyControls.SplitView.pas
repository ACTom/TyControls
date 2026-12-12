unit tyControls.SplitView;
{$mode objfpc}{$H+}

{ TTySplitView -- ONE collapsible side pane: VCL's TSplitView (Vcl.WinXCtrls), the pane a
  Windows 10/11 style window keeps its navigation in.

  A container. Whatever is dropped in it (a TTyNavigationView, buttons, a tree) rides with it.
  It sits on the left or the right edge of its parent (Placement) and is open (OpenedWidth
  wide) or closed: gone (CloseStyle = svcCollapse) or a strip CompactWidth wide (svcCompact).
  Open, Close and Toggle move between the two, animated over AnimationDuration.

  DisplayMode says what an open pane does to the rest of the parent:
    svmDocked  -- it takes its width from the content (Align = alLeft / alRight, so the
                  content beside it is pushed and shrinks while the pane opens);
    svmOverlay -- it floats over the content. Only its CLOSED width is taken from the content:
                  a slot that wide (an internal, invisible graphic control, aligned where the
                  pane would be docked) holds the place, and the pane lies over that slot and as
                  much of the content as it needs. An open overlay pane takes the theme's
                  `TySplitView.overlay` look -- a shadow over the content by default -- and Esc
                  closes it while the keyboard is in it.
  The two display modes and the two close styles make UWP's four (Inline, Overlay,
  CompactInline, CompactOverlay); VCL has the same two properties.

  WHAT IS NOT HERE. The workbench in tyControls.ToolWindows (an icon strip, several tool windows
  docked side by side and below, dragged between bars, laid out by a manager) is a different
  thing: a docking-free IDE layout. This is one pane with an open and a closed width, and it
  does not care what is in it. The list of pages people usually put in it is
  TTyNavigationView, which follows the pane on its own: closed (compact), it shows its icons;
  open, its captions too (ITyPaneHost / ITyPaneFollower below).

  Theme: TySplitView is the pane -- background, color, font; border-color and border-width are
  the one line drawn on its content side (no frame around the other three); shadow is honoured
  only while an overlay pane is out of its slot, where it has the content to fall on.
  --splitview-animation-duration is the open/close time in ms. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, ExtCtrls, Forms,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.Animation;

const
  TySplitViewKey = 'TySplitView';
  { The class an overlay pane is resolved in: a theme writes `TySplitView.overlay`. }
  TySplitViewOverlayClass = 'overlay';
  { VCL's defaults (Vcl.WinXCtrls: DefaultSplitViewOpenedWidth / ...CompactWidth), logical px. }
  TySplitViewDefaultOpenedWidth = 200;
  TySplitViewDefaultCompactWidth = 50;
  { The open / close time in ms when AnimationDuration is -1. Unitless, like
    --popover-show-duration. The value must equal the token in light.tycss. }
  TySplitViewAnimationDurationVar = '--splitview-animation-duration';
  TySplitViewAnimationDurationDef = 200;

type
  TTySplitViewDisplayMode = (svmDocked, svmOverlay);
  TTySplitViewCloseStyle = (svcCollapse, svcCompact);
  TTySplitViewPlacement = (svpLeft, svpRight);
  { VCL's four. Opening and closing are the animated stretches in between. }
  TTySplitViewState = (svsOpened, svsOpening, svsClosed, svsClosing);
  { OnOpening / OnClosing: AllowChange False keeps the pane as it is (LCL's TTabChangingEvent
    shape). VCL's are plain notifications, and fire only when animated; these fire on every
    Open and Close that would change something. }
  TTySplitViewChangingEvent = procedure(Sender: TObject; var AllowChange: Boolean) of object;

  { A collapsible pane, as what sits in it sees it. TTySplitView is one; a container of another
    kind can be one too. }
  ITyPaneHost = interface
    ['{6C1E2D7A-93B4-4F0E-8A51-2D7C4B9E0F13}']
    function PaneState: TTySplitViewState;
    function PaneCloseStyle: TTySplitViewCloseStyle;
    { Open a closed or closing pane, close an open or opening one. }
    procedure TogglePane;
  end;

  { A control that follows the pane it sits in (TTyNavigationView). The host tells every such
    control inside it -- not inside a pane nested in it -- whenever its state or close style
    changed; a follower also asks its nearest host itself when it is put in one. }
  ITyPaneFollower = interface
    ['{0E7F3A92-5B1C-4D86-9C2A-7F41E6B3D508}']
    procedure PaneChanged(const AHost: ITyPaneHost);
  end;

{ --- pure rules (headless-tested) ------------------------------------------------------- }

{ The pane's width when closed, device px: 0 for svcCollapse, ACompactPx for svcCompact. }
function TySplitViewClosedWidth(ACloseStyle: TTySplitViewCloseStyle; ACompactPx: Integer): Integer;

{ Where an overlay pane goes, in its parent's coordinates: on ASlot's outer edge (the slot is
  where the closed pane is docked), AExtent + ABand wide -- ABand being the shadow band on the
  content side -- and as tall as the slot. Left placement grows to the right of the slot's left
  edge, right placement to the left of its right edge. }
function TySplitViewOverlayBounds(const ASlot: TRect; APlacement: TTySplitViewPlacement;
  AExtent, ABand: Integer): TRect;

{ How long a move from AFrom to ATo takes when the whole way from AClosed to AOpened takes
  AFullMs: in proportion to the distance, so turning round half way takes half the time. At
  least 1 ms for a move that goes anywhere, 0 for one that does not. }
function TySplitViewTravelMs(AFrom, ATo, AClosed, AOpened, AFullMs: Integer): Integer;

type
  TTyCustomSplitView = class;

  { The slot an overlay pane floats over: aligned where the docked pane would be, as wide as the
    closed pane, invisible. It is the split view's own (not the form's), so it is never written
    to a form file; it tells the pane whenever the alignment moves it. }
  TTySplitViewSlot = class(TGraphicControl)
  private
    FPane: TTyCustomSplitView;
  protected
    procedure DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Pane: TTyCustomSplitView read FPane;
  end;

  TTyCustomSplitView = class(TTyCustomControl, ITyPaneHost)
  private
    FState: TTySplitViewState;
    FDisplayMode: TTySplitViewDisplayMode;
    FCloseStyle: TTySplitViewCloseStyle;
    FPlacement: TTySplitViewPlacement;
    FOpenedWidth: Integer;      // logical px
    FCompactWidth: Integer;     // logical px
    FUseAnimation: Boolean;
    FAnimationDuration: Integer;   // ms; -1 = the theme's --splitview-animation-duration
    FExtent: Integer;           // the pane's width now (shadow band not counted), device px
    FAnimating: Boolean;
    FAnimFrom, FAnimTo: Integer;
    FAnimator: TTyAnimator;
    FTimer: TTimer;             // lazy; only while a real window animates
    FSlot: TTySplitViewSlot;    // overlay only
    FPlacing: Boolean;          // our own bounds changes, not the user's
    FLayoutPPI: Integer;        // the PPI FExtent was worked out at
    FBandStale: Boolean;        // laid out for a PPI the font has not reached yet
    FKeyHooked: Boolean;
    FPaintCache: TTyPaintCache;
    FOnOpening, FOnClosing: TTySplitViewChangingEvent;
    FOnOpened, FOnClosed: TNotifyEvent;
    function GetOpened: Boolean;
    procedure SetOpened(AValue: Boolean);
    procedure SetDisplayMode(AValue: TTySplitViewDisplayMode);
    procedure SetCloseStyle(AValue: TTySplitViewCloseStyle);
    procedure SetPlacement(AValue: TTySplitViewPlacement);
    procedure SetOpenedWidth(AValue: Integer);
    procedure SetCompactWidth(AValue: Integer);
    procedure SetAnimationDuration(AValue: Integer);
    procedure TimerTick(Sender: TObject);
    procedure AppUnhandledKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure UpdateKeyHook;
    procedure DropSlot;
    procedure EnsureSlot;
    { Start the move to ATarget (svsOpened or svsClosed), asking OnOpening / OnClosing first.
      False when nothing changed: vetoed, or already there or on the way. }
    function BeginChange(AOpen: Boolean): Boolean;
    procedure FinishChange;
    procedure CMVisibleChanged(var Message: TLMessage); message CM_VISIBLECHANGED;
    { The widths at APPI, device px. }
    function OpenedWidthAt(APPI: Integer): Integer;
    function ClosedWidthAt(APPI: Integer): Integer;
    { Take FExtent (and a running move) from FLayoutPPI to APPI. }
    procedure SyncExtentToPPI(APPI: Integer);
  protected
    { A ParentFont pane learns its new PPI from its parent's font, after its own DPI pass:
      the widths are worked out again then. }
    procedure FontChanged(Sender: TObject); override;
    procedure StyleLayoutChanged; override;
    function GetStyleTypeKey: string; override;
    procedure Loaded; override;
    procedure SetParent(AParent: TWinControl); override;
    procedure AdjustClientRect(var ARect: TRect); override;
    procedure Paint; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { Whether a change animates. Default: UseAnimation, a positive duration, a window, a
      visible pane, and neither the designer nor a form being read. A descendant (a test) may
      answer otherwise; the frames then come from AdvanceAnimation. }
    function CanAnimate: Boolean; virtual;
    { The look of the pane now: TySplitView, in the 'overlay' class while overlaying. }
    function CurrentPaneStyle: TTyStyleSet;
    { The shadow band beside an overlay pane that is out of its slot, device px (0 otherwise). }
    function ShadowBandPx: Integer;
    { The one line on the content side, device px. }
    function EdgeWidthPx: Integer;
    { What the shadow band lies on: the windowed control under it -- its theme's solid
      background, or its Color -- else (False) the parent's background. ABand is in this
      control's coordinates. }
    function BandGround(const ABand: TRect; out AFill: TTyFill): Boolean;
    { Put the pane where DisplayMode, Placement and the width now say: aligned at FExtent, or
      over its slot. Tells the followers when AStateChanged. }
    procedure ApplyLayout;
    procedure PlaceOverSlot;
    { The slot moved (the parent realigned). }
    procedure SlotMoved;
    procedure NotifyFollowers;
    { Event dispatch, virtual for a descendant that must act on a move. }
    procedure DoOpening(var AllowChange: Boolean); virtual;
    procedure DoOpened; virtual;
    procedure DoClosing(var AllowChange: Boolean); virtual;
    procedure DoClosed; virtual;
    { ITyPaneHost }
    function PaneState: TTySplitViewState;
    function PaneCloseStyle: TTySplitViewCloseStyle;
    procedure TogglePane;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Invalidate; override;
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    { The widths are logical px: after a DPI change the pane takes them at the new PPI. }
    procedure AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
      const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer); override;
    { Open / close the pane: OnOpening (or OnClosing) may refuse; then it moves, animated when
      it can, and OnOpened (OnClosed) fires once it is there. Called during a move the other
      way, it turns round from where it is. }
    procedure Open;
    procedure Close;
    procedure Toggle;
    { Step a running open / close AMs on, as the timer does. True when the pane moved. The
      frames of an animation drawn without a timer (tests, pictures) come from here. }
    function AdvanceAnimation(AMs: Integer): Boolean;
    { The widths in device px at the pane's PPI. }
    function OpenedWidthPx: Integer;
    function CompactWidthPx: Integer;
    function ClosedWidthPx: Integer;
    { The animation time in ms, AnimationDuration or the theme's. }
    function AnimationDurationMs: Integer;
    property State: TTySplitViewState read FState;
    { The pane's width now in device px, the shadow band not counted. }
    property PaneWidth: Integer read FExtent;
    { The slot an overlay pane lies over (nil when docked). For tests and for code that lines
      other things up with the pane. }
    property OverlaySlot: TTySplitViewSlot read FSlot;
    { Open or not. Reading it during a move answers False (VCL's: only svsOpened is open);
      writing it is Open / Close. }
    property Opened: Boolean read GetOpened write SetOpened default True;
    property DisplayMode: TTySplitViewDisplayMode read FDisplayMode write SetDisplayMode
      default svmDocked;
    property CloseStyle: TTySplitViewCloseStyle read FCloseStyle write SetCloseStyle
      default svcCollapse;
    property Placement: TTySplitViewPlacement read FPlacement write SetPlacement default svpLeft;
    { Logical px (96 PPI), scaled with the pane. Width follows OpenedWidth while the pane is
      open, and changing Width of an open pane (the designer's handles) changes OpenedWidth. }
    property OpenedWidth: Integer read FOpenedWidth write SetOpenedWidth
      default TySplitViewDefaultOpenedWidth;
    property CompactWidth: Integer read FCompactWidth write SetCompactWidth
      default TySplitViewDefaultCompactWidth;
    property UseAnimation: Boolean read FUseAnimation write FUseAnimation default True;
    { ms for the whole way; -1 = the theme's --splitview-animation-duration; 0 = no animation. }
    property AnimationDuration: Integer read FAnimationDuration write SetAnimationDuration
      default -1;
    property OnOpening: TTySplitViewChangingEvent read FOnOpening write FOnOpening;
    property OnOpened: TNotifyEvent read FOnOpened write FOnOpened;
    property OnClosing: TTySplitViewChangingEvent read FOnClosing write FOnClosing;
    property OnClosed: TNotifyEvent read FOnClosed write FOnClosed;
  end;

  { TTySplitView publishes TTyCustomSplitView's properties; everything lives in
    TTyCustomSplitView. Align and Anchors are not published: Placement and DisplayMode own
    them, as VCL's TSplitView owns its Align. }
  TTySplitView = class(TTyCustomSplitView)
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
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Opened;
    property DisplayMode;
    property CloseStyle;
    property Placement;
    property OpenedWidth;
    property CompactWidth;
    property UseAnimation;
    property AnimationDuration;
    property OnOpening;
    property OnOpened;
    property OnClosing;
    property OnClosed;
  end;

implementation

uses
  Math;

{ --- pure rules ------------------------------------------------------------------------- }

function TySplitViewClosedWidth(ACloseStyle: TTySplitViewCloseStyle; ACompactPx: Integer): Integer;
begin
  if (ACloseStyle = svcCompact) and (ACompactPx > 0) then
    Result := ACompactPx
  else
    Result := 0;
end;

function TySplitViewOverlayBounds(const ASlot: TRect; APlacement: TTySplitViewPlacement;
  AExtent, ABand: Integer): TRect;
var
  w: Integer;
begin
  if AExtent < 0 then AExtent := 0;
  if ABand < 0 then ABand := 0;
  w := AExtent + ABand;
  if APlacement = svpLeft then
    Result := Rect(ASlot.Left, ASlot.Top, ASlot.Left + w, ASlot.Bottom)
  else
    Result := Rect(ASlot.Right - w, ASlot.Top, ASlot.Right, ASlot.Bottom);
end;

function TySplitViewTravelMs(AFrom, ATo, AClosed, AOpened, AFullMs: Integer): Integer;
var
  full, part: Integer;
begin
  part := Abs(ATo - AFrom);
  if (part = 0) or (AFullMs <= 0) then Exit(0);
  full := Abs(AOpened - AClosed);
  if full <= 0 then Exit(AFullMs);
  if part >= full then Exit(AFullMs);
  Result := MulDiv(AFullMs, part, full);
  if Result < 1 then Result := 1;
end;

{ --- TTySplitViewSlot ------------------------------------------------------------------- }

constructor TTySplitViewSlot.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  if AOwner is TTyCustomSplitView then FPane := TTyCustomSplitView(AOwner);
  { Not a thing to select or click in the designer: the pane lies over it. }
  ControlStyle := ControlStyle + [csNoDesignSelectable] - [csOpaque];
end;

procedure TTySplitViewSlot.DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  inherited DoSetBounds(ALeft, ATop, AWidth, AHeight);
  if (FPane <> nil) and not (csDestroying in FPane.ComponentState) then
    FPane.SlotMoved;
end;

procedure TTySplitViewSlot.Paint;
begin
  { Nothing: the slot only takes the room. }
end;

{ --- TTyCustomSplitView ----------------------------------------------------------------- }

constructor TTyCustomSplitView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csAcceptsControls] - [csSetCaption];
  AccessibleRole := larGroup;
  FState := svsOpened;
  FDisplayMode := svmDocked;
  FCloseStyle := svcCollapse;
  FPlacement := svpLeft;
  FOpenedWidth := TySplitViewDefaultOpenedWidth;
  FCompactWidth := TySplitViewDefaultCompactWidth;
  FUseAnimation := True;
  FAnimationDuration := -1;
  FAnimator := TyAnimatorInit(TySplitViewAnimationDurationDef, teEaseOutCubic);
  FAnimator.SetTargetImmediate(1);
  FExtent := OpenedWidthPx;
  FLayoutPPI := Font.PixelsPerInch;
  FPlacing := True;
  try
    Align := alLeft;
    SetBounds(0, 0, FExtent, 300);
  finally
    FPlacing := False;
  end;
end;

destructor TTyCustomSplitView.Destroy;
begin
  if FKeyHooked and (Application <> nil) then
    Application.RemoveOnKeyDownHandler(@AppUnhandledKeyDown);
  FKeyHooked := False;
  FreeAndNil(FTimer);
  FreeAndNil(FSlot);
  FPaintCache.Free;
  inherited Destroy;
end;

function TTyCustomSplitView.GetStyleTypeKey: string;
begin
  Result := TySplitViewKey;
end;

{ --- widths ----------------------------------------------------------------------------- }

function TTyCustomSplitView.OpenedWidthAt(APPI: Integer): Integer;
begin
  if APPI <= 0 then APPI := 96;
  Result := MulDiv(FOpenedWidth, APPI, 96);
  { Never narrower than the pane is closed: opening would then shrink it. }
  if Result < ClosedWidthAt(APPI) then Result := ClosedWidthAt(APPI);
end;

function TTyCustomSplitView.ClosedWidthAt(APPI: Integer): Integer;
begin
  if APPI <= 0 then APPI := 96;
  Result := TySplitViewClosedWidth(FCloseStyle, MulDiv(FCompactWidth, APPI, 96));
end;

function TTyCustomSplitView.OpenedWidthPx: Integer;
begin
  Result := OpenedWidthAt(Font.PixelsPerInch);
end;

function TTyCustomSplitView.CompactWidthPx: Integer;
var
  ppi: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(FCompactWidth, ppi, 96);
end;

function TTyCustomSplitView.ClosedWidthPx: Integer;
begin
  Result := ClosedWidthAt(Font.PixelsPerInch);
end;

procedure TTyCustomSplitView.SyncExtentToPPI(APPI: Integer);
var
  fromPPI: Integer;
begin
  if APPI <= 0 then APPI := 96;
  fromPPI := FLayoutPPI;
  if fromPPI <= 0 then fromPPI := 96;
  if FAnimating then
  begin
    FAnimFrom := MulDiv(FAnimFrom, APPI, fromPPI);
    FExtent := MulDiv(FExtent, APPI, fromPPI);
    if FState = svsOpening then FAnimTo := OpenedWidthAt(APPI) else FAnimTo := ClosedWidthAt(APPI);
  end
  else if FState = svsOpened then
    FExtent := OpenedWidthAt(APPI)
  else
    FExtent := ClosedWidthAt(APPI);
  FLayoutPPI := APPI;
end;

function TTyCustomSplitView.AnimationDurationMs: Integer;
begin
  Result := FAnimationDuration;
  if Result < 0 then
    Result := StyleMetric(TySplitViewAnimationDurationVar, TySplitViewAnimationDurationDef);
  if Result < 0 then Result := 0;
end;

{ --- style ------------------------------------------------------------------------------ }

function TTyCustomSplitView.CurrentPaneStyle: TTyStyleSet;
begin
  if FDisplayMode = svmOverlay then
    Result := StyleInState(CurrentStates, TySplitViewOverlayClass)
  else
    Result := CurrentStyle;
end;

function TTyCustomSplitView.ShadowBandPx: Integer;
var
  S: TTyStyleSet;
  ppi: Integer;
begin
  Result := 0;
  { Only an overlay pane out of its slot has content beside it to cast a shadow on. }
  if (FDisplayMode <> svmOverlay) or (FExtent <= ClosedWidthPx) then Exit;
  S := CurrentPaneStyle;
  if not (tpShadow in S.Present) or (TyAlphaOf(S.ShadowColor) = 0) then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(Max(0, S.ShadowBlur) + Abs(S.ShadowOffset.X), ppi, 96);
end;

function TTyCustomSplitView.EdgeWidthPx: Integer;
var
  S: TTyStyleSet;
  ppi: Integer;
begin
  Result := 0;
  S := CurrentPaneStyle;
  if not TyBorderVisible(S) then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(S.BorderWidth, ppi, 96);
  if (Result < 1) and (S.BorderWidth > 0) then Result := 1;
end;

function TTyCustomSplitView.BandGround(const ABand: TRect; out AFill: TTyFill): Boolean;
var
  i: Integer;
  c: TControl;
  pt: TPoint;
  st: TTyStyleSet;
  ctl: TTyCustomStyleController;
  styleable: ITyStyleable;
  col: TColor;
begin
  Result := False;
  AFill := Default(TTyFill);
  if Parent = nil then Exit;
  pt := Point(Left + (ABand.Left + ABand.Right) div 2, Top + (ABand.Top + ABand.Bottom) div 2);
  { The content under the band: the windowed sibling below this pane in the z-order that holds
    the band's middle. A child window cannot show what is under it, so the band paints that
    control's ground for it -- the shadow then falls on the colour of the content, not of the
    form. What is ON that control (text, its children) is not painted: the band is narrow. }
  for i := Parent.GetControlIndex(Self) - 1 downto 0 do
  begin
    c := Parent.Controls[i];
    if (c = FSlot) or not c.Visible or not (c is TWinControl) then Continue;
    if not PtInRect(c.BoundsRect, pt) then Continue;
    if (c is TTyCustomControl) and Supports(c, ITyStyleable, styleable) then
    begin
      ctl := TTyCustomControl(c).Controller;
      if ctl = nil then ctl := TyDefaultController;
      st := ctl.Model.ResolveStyle(styleable.GetStyleTypeKey, TTyCustomControl(c).StyleClass,
        [tysNormal]);
      Result := (tpBackground in st.Present) and (st.Background.Kind = tfkSolid)
        and (TyAlphaOf(st.Background.Color) = 255);
      if Result then AFill := st.Background;
      Exit;
    end;
    col := c.Color;
    if (col = clDefault) or (col = clNone) then Exit;
    col := ColorToRGB(col);
    AFill.Kind := tfkSolid;
    AFill.Color := TyRGBA(Red(col), Green(col), Blue(col), 255);
    Exit(True);
  end;
end;

{ --- state ------------------------------------------------------------------------------ }

function TTyCustomSplitView.GetOpened: Boolean;
begin
  Result := FState = svsOpened;
end;

procedure TTyCustomSplitView.SetOpened(AValue: Boolean);
begin
  if csLoading in ComponentState then
  begin
    { Read from a form: the state, quietly; Loaded lays the pane out. }
    if AValue then FState := svsOpened else FState := svsClosed;
    Exit;
  end;
  if AValue then Open else Close;
end;

procedure TTyCustomSplitView.DoOpening(var AllowChange: Boolean);
begin
  if Assigned(FOnOpening) then FOnOpening(Self, AllowChange);
end;

procedure TTyCustomSplitView.DoOpened;
begin
  if Assigned(FOnOpened) then FOnOpened(Self);
end;

procedure TTyCustomSplitView.DoClosing(var AllowChange: Boolean);
begin
  if Assigned(FOnClosing) then FOnClosing(Self, AllowChange);
end;

procedure TTyCustomSplitView.DoClosed;
begin
  if Assigned(FOnClosed) then FOnClosed(Self);
end;

function TTyCustomSplitView.CanAnimate: Boolean;
begin
  Result := FUseAnimation and (AnimationDurationMs > 0) and HandleAllocated and IsVisible
    and ([csDesigning, csLoading, csDestroying] * ComponentState = []);
end;

function TTyCustomSplitView.BeginChange(AOpen: Boolean): Boolean;
var
  allow: Boolean;
  target: Integer;
begin
  Result := False;
  if AOpen then
  begin
    if FState in [svsOpened, svsOpening] then Exit;
    allow := True;
    DoOpening(allow);
    if not allow then Exit;
    target := OpenedWidthPx;
  end
  else
  begin
    if FState in [svsClosed, svsClosing] then Exit;
    allow := True;
    DoClosing(allow);
    if not allow then Exit;
    target := ClosedWidthPx;
  end;
  Result := True;
  if CanAnimate and (FExtent <> target) then
  begin
    if AOpen then FState := svsOpening else FState := svsClosing;
    FAnimFrom := FExtent;
    FAnimTo := target;
    FAnimator := TyAnimatorInit(TySplitViewTravelMs(FAnimFrom, FAnimTo, ClosedWidthPx,
      OpenedWidthPx, AnimationDurationMs), teEaseOutCubic);
    FAnimating := True;
    { An overlay pane coming out of its slot goes over the content. }
    if AOpen and (FDisplayMode = svmOverlay) and not (csDesigning in ComponentState) then
      BringToFront;
    UpdateKeyHook;
    NotifyFollowers;
    if HandleAllocated then
    begin
      if FTimer = nil then
      begin
        FTimer := TTimer.Create(Self);
        FTimer.Enabled := False;
        FTimer.Interval := 16;   // ~60 fps
        FTimer.OnTimer := @TimerTick;
      end;
      FTimer.Enabled := True;
    end;
    Exit;
  end;
  { No animation: straight there. }
  if AOpen then FState := svsOpened else FState := svsClosed;
  FAnimating := False;
  if FTimer <> nil then FTimer.Enabled := False;
  FExtent := target;
  if AOpen and (FDisplayMode = svmOverlay) and not (csDesigning in ComponentState) then
    BringToFront;
  ApplyLayout;
  NotifyFollowers;
  if AOpen then DoOpened else DoClosed;
end;

procedure TTyCustomSplitView.FinishChange;
var
  wasOpening: Boolean;
begin
  FAnimating := False;
  if FTimer <> nil then FTimer.Enabled := False;
  wasOpening := FState = svsOpening;
  if wasOpening then FState := svsOpened else FState := svsClosed;
  FExtent := FAnimTo;
  ApplyLayout;
  NotifyFollowers;
  if wasOpening then DoOpened else DoClosed;
end;

procedure TTyCustomSplitView.Open;
begin
  BeginChange(True);
end;

procedure TTyCustomSplitView.Close;
begin
  BeginChange(False);
end;

procedure TTyCustomSplitView.Toggle;
begin
  if FState in [svsOpened, svsOpening] then Close else Open;
end;

function TTyCustomSplitView.AdvanceAnimation(AMs: Integer): Boolean;
var
  before: Integer;
begin
  Result := False;
  if not FAnimating then Exit;
  before := FExtent;
  FAnimator.Advance(AMs);
  FExtent := TyLerpI(FAnimFrom, FAnimTo, FAnimator.Eased);
  if not FAnimator.Running then
    FinishChange
  else if FExtent <> before then
    ApplyLayout;
  Result := FExtent <> before;
end;

procedure TTyCustomSplitView.TimerTick(Sender: TObject);
begin
  if FTimer = nil then Exit;
  if not FAnimating then
  begin
    FTimer.Enabled := False;
    Exit;
  end;
  AdvanceAnimation(FTimer.Interval);
end;

{ --- ITyPaneHost ------------------------------------------------------------------------ }

function TTyCustomSplitView.PaneState: TTySplitViewState;
begin
  Result := FState;
end;

function TTyCustomSplitView.PaneCloseStyle: TTySplitViewCloseStyle;
begin
  Result := FCloseStyle;
end;

procedure TTyCustomSplitView.TogglePane;
begin
  Toggle;
end;

procedure TTyCustomSplitView.NotifyFollowers;

  procedure Walk(AParent: TWinControl);
  var
    i: Integer;
    c: TControl;
    f: ITyPaneFollower;
    h: ITyPaneHost;
  begin
    for i := 0 to AParent.ControlCount - 1 do
    begin
      c := AParent.Controls[i];
      if Supports(c, ITyPaneFollower, f) then f.PaneChanged(Self);
      { A pane nested in this one has followers of its own. }
      if (c is TWinControl) and not Supports(c, ITyPaneHost, h) then
        Walk(TWinControl(c));
    end;
  end;

begin
  if csDestroying in ComponentState then Exit;
  Walk(Self);
end;

{ --- properties ------------------------------------------------------------------------- }

procedure TTyCustomSplitView.SetDisplayMode(AValue: TTySplitViewDisplayMode);
begin
  if FDisplayMode = AValue then Exit;
  FDisplayMode := AValue;
  if csLoading in ComponentState then Exit;
  if (FDisplayMode = svmOverlay) and (FState in [svsOpened, svsOpening])
     and not (csDesigning in ComponentState) then
    BringToFront;
  ApplyLayout;
end;

procedure TTyCustomSplitView.SetCloseStyle(AValue: TTySplitViewCloseStyle);
begin
  if FCloseStyle = AValue then Exit;
  FCloseStyle := AValue;
  if csLoading in ComponentState then Exit;
  if FState = svsClosed then FExtent := ClosedWidthPx
  else if FState = svsClosing then FAnimTo := ClosedWidthPx;
  ApplyLayout;
  NotifyFollowers;
end;

procedure TTyCustomSplitView.SetPlacement(AValue: TTySplitViewPlacement);
begin
  if FPlacement = AValue then Exit;
  FPlacement := AValue;
  if csLoading in ComponentState then Exit;
  { The slot moves to the other edge with the pane. }
  DropSlot;
  ApplyLayout;
end;

procedure TTyCustomSplitView.SetOpenedWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FOpenedWidth = AValue then Exit;
  FOpenedWidth := AValue;
  if csLoading in ComponentState then Exit;
  if FState = svsOpened then
  begin
    FExtent := OpenedWidthPx;
    ApplyLayout;
  end
  else if FState = svsOpening then
    FAnimTo := OpenedWidthPx;
end;

procedure TTyCustomSplitView.SetCompactWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FCompactWidth = AValue then Exit;
  FCompactWidth := AValue;
  if csLoading in ComponentState then Exit;
  if FState = svsClosed then FExtent := ClosedWidthPx
  else if FState = svsClosing then FAnimTo := ClosedWidthPx
  else if FState = svsOpened then FExtent := OpenedWidthPx;   // the floor may have moved
  ApplyLayout;
end;

procedure TTyCustomSplitView.SetAnimationDuration(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  FAnimationDuration := AValue;
end;

{ --- layout ----------------------------------------------------------------------------- }

procedure TTyCustomSplitView.DropSlot;
begin
  FreeAndNil(FSlot);
end;

procedure TTyCustomSplitView.EnsureSlot;
var
  w: Integer;
begin
  if Parent = nil then Exit;
  w := ClosedWidthPx;
  if FSlot = nil then
  begin
    FSlot := TTySplitViewSlot.Create(Self);
    { Where the docked pane is: the alignment sorts the slot among the other edge-aligned
      controls by this position, so it takes the pane's place among them. }
    if FPlacement = svpLeft then
      FSlot.SetBounds(Left, Top, w, Height)
    else
      FSlot.SetBounds(Left + Width - w, Top, w, Height);
    FSlot.Visible := Visible;
    if FPlacement = svpLeft then FSlot.Align := alLeft else FSlot.Align := alRight;
    FSlot.Parent := Parent;
  end
  else
  begin
    if FSlot.Parent <> Parent then FSlot.Parent := Parent;
    if FSlot.Width <> w then FSlot.Width := w;
  end;
end;

procedure TTyCustomSplitView.PlaceOverSlot;
var
  R: TRect;
begin
  if FSlot = nil then
    R := Rect(Left, Top, Left + FExtent + ShadowBandPx, Top + Height)
  else
    R := TySplitViewOverlayBounds(FSlot.BoundsRect, FPlacement, FExtent, ShadowBandPx);
  FPlacing := True;
  try
    SetBounds(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  finally
    FPlacing := False;
  end;
end;

procedure TTyCustomSplitView.SlotMoved;
begin
  if (FDisplayMode <> svmOverlay) or FPlacing then Exit;
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  PlaceOverSlot;
end;

procedure TTyCustomSplitView.ApplyLayout;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  FPlacing := True;
  try
    if FDisplayMode = svmDocked then
    begin
      DropSlot;
      if FPlacement = svpLeft then Align := alLeft else Align := alRight;
      if Width <> FExtent then Width := FExtent;
    end
    else
    begin
      { The slot first, so the content never has the whole edge to itself in between. }
      EnsureSlot;
      if Align <> alNone then Align := alNone;
      Anchors := [akLeft, akTop];
    end;
  finally
    FPlacing := False;
  end;
  if FDisplayMode = svmOverlay then PlaceOverSlot;
  UpdateKeyHook;
  { A child aligned to fill the pane moves with the band and the edge line (AdjustClientRect). }
  ReAlign;
  Invalidate;
end;

procedure TTyCustomSplitView.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
var
  ppi, logical: Integer;
begin
  { A width given to an open pane from outside -- the designer's handles, code setting Width --
    is the open width, as VCL's Width is. The pane's own moves, a form being read and a DPI
    change are not. }
  if not FPlacing and (FState = svsOpened) and (AWidth <> Width)
     and ([csLoading, csDestroying] * ComponentState = []) and not InDpiAdjust then
  begin
    ppi := Font.PixelsPerInch;
    if ppi <= 0 then ppi := 96;
    logical := MulDiv(Max(0, AWidth - ShadowBandPx), 96, ppi);
    FOpenedWidth := logical;
    FExtent := Max(0, AWidth - ShadowBandPx);
  end;
  inherited SetBounds(ALeft, ATop, AWidth, AHeight);
end;

procedure TTyCustomSplitView.AdjustClientRect(var ARect: TRect);
var
  d: Integer;
begin
  inherited AdjustClientRect(ARect);
  { The children stay off the edge line and the shadow band. }
  d := EdgeWidthPx + ShadowBandPx;
  if d > 0 then
  begin
    if FPlacement = svpLeft then Dec(ARect.Right, d) else Inc(ARect.Left, d);
    if ARect.Right < ARect.Left then
      if FPlacement = svpLeft then ARect.Right := ARect.Left else ARect.Left := ARect.Right;
  end;
end;

procedure TTyCustomSplitView.Loaded;
begin
  inherited Loaded;
  if FState in [svsOpened, svsOpening] then
  begin
    FState := svsOpened;
    FExtent := OpenedWidthPx;
  end
  else
  begin
    FState := svsClosed;
    FExtent := ClosedWidthPx;
  end;
  FLayoutPPI := Font.PixelsPerInch;
  ApplyLayout;
  NotifyFollowers;
end;

procedure TTyCustomSplitView.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);
  if csDestroying in ComponentState then Exit;
  if FSlot <> nil then
  begin
    if AParent = nil then DropSlot else FSlot.Parent := AParent;
  end;
  if (AParent <> nil) and not (csLoading in ComponentState) then
  begin
    { Born at the design PPI, now at the parent's: the widths are logical. }
    SyncExtentToPPI(Font.PixelsPerInch);
    ApplyLayout;
  end;
end;

procedure TTyCustomSplitView.AutoAdjustLayout(AMode: TLayoutAdjustmentPolicy;
  const AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth: Integer);
begin
  inherited AutoAdjustLayout(AMode, AFromPPI, AToPPI, AOldFormWidth, ANewFormWidth);
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if not (AMode in [lapAutoAdjustWithoutHorizontalScrolling, lapAutoAdjustForDPI])
     or (AToPPI <= 0) then Exit;
  { The widths are logical: the pane takes them at the new PPI -- AToPPI, not its font's: a
    ParentFont pane is told the new PPI only when its parent's font changes, after this. The
    shadow band and the edge line are read off the font, so they wait for that (FontChanged). }
  SyncExtentToPPI(AToPPI);
  FBandStale := Font.PixelsPerInch <> AToPPI;
  ApplyLayout;
end;

procedure TTyCustomSplitView.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  if InDpiAdjust or ([csLoading, csDestroying] * ComponentState <> []) or (Parent = nil) then
    Exit;
  if Font.PixelsPerInch <> FLayoutPPI then
  begin
    SyncExtentToPPI(Font.PixelsPerInch);
    FBandStale := False;
    ApplyLayout;
  end
  else if FBandStale then
  begin
    FBandStale := False;
    ApplyLayout;
  end;
end;

procedure TTyCustomSplitView.StyleLayoutChanged;
begin
  inherited StyleLayoutChanged;
  if not FPlacing and (FSlot <> nil) and (Width <> FExtent + ShadowBandPx) then
    ApplyLayout;
end;

procedure TTyCustomSplitView.CMVisibleChanged(var Message: TLMessage);
begin
  inherited;
  if FSlot <> nil then FSlot.Visible := Visible;
  UpdateKeyHook;
end;

{ --- Esc -------------------------------------------------------------------------------- }

procedure TTyCustomSplitView.UpdateKeyHook;
var
  want: Boolean;
begin
  want := (FDisplayMode = svmOverlay) and (FState in [svsOpened, svsOpening]) and Visible
    and ([csDesigning, csDestroying] * ComponentState = []) and (Application <> nil);
  if want = FKeyHooked then Exit;
  if want then
    Application.AddOnKeyDownHandler(@AppUnhandledKeyDown)
  else
    Application.RemoveOnKeyDownHandler(@AppUnhandledKeyDown);
  FKeyHooked := want;
end;

procedure TTyCustomSplitView.AppUnhandledKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  { Let the focused control and its in-place editor consume Escape first. An unhandled Escape
    from inside an open overlay closes the pane. }
  if (Key <> VK_ESCAPE) or (Shift <> []) then Exit;
  if (FDisplayMode <> svmOverlay) or not (FState in [svsOpened, svsOpening]) then Exit;
  if not ((Sender = Self) or ((Sender is TControl) and ContainsControl(TControl(Sender)))) then
    Exit;
  Close;
  { Taken only when it closed: a pane OnClosing kept open leaves the key to the control. }
  if FState in [svsClosed, svsClosing] then Key := 0;
end;

{ --- paint ------------------------------------------------------------------------------ }

procedure TTyCustomSplitView.Invalidate;
begin
  if FPaintCache <> nil then FPaintCache.Drop;
  inherited Invalidate;
end;

procedure TTyCustomSplitView.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, frameS: TTyStyleSet;
  R, pane, edgeR, bandR: TRect;
  band, edge: Integer;
  ink, ground: TTyFill;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    S := CurrentPaneStyle;
    band := ShadowBandPx;
    edge := EdgeWidthPx;
    pane := R;
    if FPlacement = svpLeft then Dec(pane.Right, band) else Inc(pane.Left, band);
    { The band shows what lies under the pane, with the shadow on it. }
    if band > 0 then
    begin
      TyFillParentBgAt(Self, P, R, Point(0, 0), S);
      if FPlacement = svpLeft then
        bandR := Rect(pane.Right, R.Top, R.Right, R.Bottom)
      else
        bandR := Rect(R.Left, R.Top, pane.Left, R.Bottom);
      if BandGround(bandR, ground) then P.FillBackground(bandR, ground, 0);
    end;
    { No frame around the pane: its border is the one line on the content side, below. A
      shadow only where there is a band for it. }
    frameS := S;
    frameS.BorderWidth := 0;
    Exclude(frameS.Present, tpBorderWidth);
    Exclude(frameS.Present, tpOutline);
    if band = 0 then Exclude(frameS.Present, tpShadow);
    if pane.Right > pane.Left then
      DrawFrame(P, pane, frameS);
    if (edge > 0) and (pane.Right > pane.Left) then
    begin
      if FPlacement = svpLeft then
        edgeR := Rect(Max(pane.Left, pane.Right - edge), pane.Top, pane.Right, pane.Bottom)
      else
        edgeR := Rect(pane.Left, pane.Top, Min(pane.Right, pane.Left + edge), pane.Bottom);
      ink := Default(TTyFill);
      ink.Kind := tfkSolid;
      ink.Color := S.BorderColor;
      P.FillBackground(edgeR, ink, 0);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomSplitView.Paint;
var
  w, h: Integer;
begin
  w := ClientWidth;
  h := ClientHeight;
  if (w <= 0) or (h <= 0) then Exit;
  if csDesigning in ComponentState then
  begin
    RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
    Exit;
  end;
  { As TTyCustomPanel: a child's damage blits the cached pane instead of drawing it again. }
  if FPaintCache = nil then FPaintCache := TTyPaintCache.Create;
  if FPaintCache.NeedsRender(w, h, TyCanvasDeviceScale(Canvas)) then
    RenderTo(FPaintCache.Canvas, Rect(0, 0, w, h), Font.PixelsPerInch);
  FPaintCache.Blit(Canvas);
end;

end.
