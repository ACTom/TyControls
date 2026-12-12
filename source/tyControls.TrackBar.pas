unit tyControls.TrackBar;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Controls, Graphics, LCLType, ExtCtrls, Forms,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller, tyControls.Animation;
const
  { #425: the gap between a value tip and its thumb, logical px, when the theme's
    --track-tip-gap says nothing. }
  TyTrackTipGapDefault = 4;

type
  TTyTrackOrientation = (toHorizontal, toVertical);
  { Which side of the groove the ticks sit on. LCL: TTickMark = (tmBottomRight,
    tmTopLeft, tmBoth), comctrls.pp:2729. Own identifiers so a unit that uses both
    ComCtrls and this one has no ambiguity. }
  TTyTrackTickMark = (ttmBottomRight, ttmTopLeft, ttmBoth);
  { How the ticks are generated. LCL: TTickStyle = (tsNone, tsAuto, tsManual),
    comctrls.pp:2730. ttsAuto = one every Frequency units; ttsManual = only the values
    handed to SetTick, which is how an irregular scale (a gamma curve, a set of stops)
    is expressed. }
  TTyTrackTickStyle = (ttsNone, ttsAuto, ttsManual);

  { Hands the text of one tick label to the application before it is measured and drawn:
    "Jan" for 1, "$100" for 100. An empty AText leaves that tick without a label. }
  TTyTrackTickLabelEvent = procedure(Sender: TObject; AValue: Integer; var AText: string) of object;

  { #425: where the value tip shows while a thumb is dragged -- VCL's TPositionToolTip (ptNone,
    ptTop, ptLeft, ptBottom, ptRight), with own identifiers as the other enums here. The side
    of the THUMB the tip sits on: above, below, left or right of it, centred on it the other
    way -- on either orientation. }
  TTyTrackPositionToolTip = (tptNone, tptTop, tptLeft, tptBottom, tptRight);
  { #425: the text of the value tip for AValue, already formatted by PositionToolTipFormat;
    change AText to show something else ('50 %', 'Medium'). }
  TTyTrackFormatValueEvent = procedure(Sender: TObject; AValue: Integer; var AText: string) of object;

  { Owner-draw: one thumb, asked before it is painted (#242). On TTyTrackBar AIndex is 0; on
    the multi-thumb bars it is the thumb's index. ARect is the thumb as it is painted, in
    APainter's coordinates: in the slider band (so narrower across than ThumbRect's hit
    rectangle), and with --track-thumb-thickness applied. AStyle is the style the bar would
    paint it with: TyTrackThumb in AStates (normal / hover / active, focused for the thumb
    the keyboard moves while the bar has the focus), with the thumb's own class and colour,
    --track-thumb-radius, and the fading of a thumb being dragged off. ADefaultDraw := False
    leaves that thumb to the handler. The hit test keeps the thumb's rectangle whatever is
    drawn in it. }
  TTyTrackDrawThumbEvent = procedure(Sender: TObject; APainter: TTyPainter; AIndex: Integer;
    const ARect: TRect; const AStyle: TTyStyleSet; AStates: TTyStateSet;
    var ADefaultDraw: Boolean) of object;

  { One label that survived the overlap pass of TyLayoutTrackTicks. Lead is where its leading
    edge sits along the track, in device pixels from the track's origin (the same origin as the
    thumb offset); Size is the measured text. }
  TTyTrackTickLabel = record
    Value: Integer;
    Text: string;
    Size: TSize;
    Lead: Integer;
  end;

  { THE TICK BAND, shared by TTyTrackBar and the multi-thumb bars so the two cannot drift apart
    on where a tick or its label goes. The caller fills the inputs, calls TyLayoutTrackTicks
    (which measures the labels, drops the ones that would overlap and works out how thick the
    strips are), reserves TickBand + LabelBand on every side TickMarks names, then calls
    TyDrawTrackTicks with the control's rectangle.

    Layout across the track, from the control's edge inwards: the label strip (LabelBand, only
    with Labels on), the tick strip (TickBand), then the slider. With Labels off LabelBand is 0
    and everything sits where it always did. }
  TTyTrackTicks = record
    { inputs }
    Orientation: TTyTrackOrientation;
    TickMarks: TTyTrackTickMark;
    TickStyle: TTyTrackTickStyle;
    Frequency: Integer;
    Manual: array of Integer;     // ttsManual: the hand-placed values, in any order
    Min, Max: Integer;
    Invert: Boolean;
    MainLen, ThumbLen: Integer;   // device px, as handed to TyTrackThumbOffset
    Labels: Boolean;
    FontName: string;             // the label font and colour: the control's own style,
    FontSize, FontWeight: Integer;//   the same `color` the ticks are drawn in
    Color: TTyColor;
    Sender: TObject;              // passed to OnFormatLabel
    OnFormatLabel: TTyTrackTickLabelEvent;
    { outputs of TyLayoutTrackTicks }
    TickBand: Integer;            // device px of the tick strip on each tick side; 0 = ttsNone
    LabelBand: Integer;           // device px of the label strip outside it; 0 = no labels
    Shown: array of TTyTrackTickLabel;   // the labels to draw, in track order
  end;

  TTyCustomTrackBar = class(TTyCustomControl)
  private
    FMin, FMax, FPosition: Integer;
    FOrientation: TTyTrackOrientation;
    FReversed: Boolean;
    FTickMarks: TTyTrackTickMark;
    FTickStyle: TTyTrackTickStyle;
    FManualTicks: array of Integer;   // ttsManual: the hand-placed tick values
    FFrequency: Integer;
    FLineSize, FPageSize: Integer;
    FOnChange: TNotifyEvent;
    FThumbHover: Boolean;
    FShowValue: Boolean;
    FSelStart, FSelEnd: Integer;
    FShowSelRange: Boolean;
    { 数值读数占掉的那一条(横向在右、纵向在下)的像素宽/高。
      要量文字才知道,而量文字需要一个 painter —— 所以在 RenderTo 里算好缓存下来,
      几何与命中都读这个缓存值。首帧之前它是 0(还没画过的控件也拖不动)。 }
    FValueAreaPx: Integer;
    { 读数文字自身的高度(跨轴方向要让出多少),同样量于绘制、缓存于此:
      AutoSize 的跨轴预期尺寸要用它,而量文字必须有 painter。 }
    FValueTextPx: Integer;
    FTickLabels: Boolean;
    FOnFormatTickLabel: TTyTrackTickLabelEvent;
    FOnDrawThumb: TTyTrackDrawThumbEvent;
    { The label strip's thickness on one tick side, measured at paint time and cached for
      CalculatePreferredSize -- the FValueTextPx arrangement, for the same reason. }
    FTickLabelPx: Integer;

    FAnimEnabled: Boolean;
    FPosAnim: TTyAnimator;      // 0..1 traversal driving FAnimFrom -> FAnimTo
    FAnimFrom, FAnimTo: Single; // displayed-thumb-position endpoints (Min..Max units)
    FTimer: TTimer;             // lazy; only created when actually animating
    FPositionToolTip: TTyTrackPositionToolTip;
    FPositionToolTipFormat: string;
    FOnFormatPositionToolTip: TTyTrackFormatValueEvent;
    FTipWnd: THintWindow;       // #425: lazy; the value tip while a thumb is dragged
    procedure SetMin(const AValue: Integer);
    procedure SetMax(const AValue: Integer);
    procedure SetPosition(const AValue: Integer);
    procedure SetOrientation(const AValue: TTyTrackOrientation);
    procedure SetReversed(const AValue: Boolean);
    procedure SetTickMarks(const AValue: TTyTrackTickMark);
    procedure SetTickStyle(const AValue: TTyTrackTickStyle);
    procedure SetFrequency(const AValue: Integer);
    procedure SetLineSize(const AValue: Integer);
    procedure SetPageSize(const AValue: Integer);
    procedure SetShowValue(const AValue: Boolean);
    procedure SetSelStart(const AValue: Integer);
    procedure SetSelEnd(const AValue: Integer);
    procedure SetShowSelRange(const AValue: Boolean);
    procedure SetTickLabels(const AValue: Boolean);
    procedure SetOnFormatTickLabel(const AValue: TTyTrackTickLabelEvent);
    procedure SetOnDrawThumb(const AValue: TTyTrackDrawThumbEvent);
    function  ValueText: string;
    function ThumbWAtPPI(APPI: Integer): Integer;
    { #236. What the frame keeps on each edge, in device px at APPI (a TRect used as four
      insets): the style's padding, and the wider of the border and the FOCUS RING. The ring
      is kept room for whether the bar has the focus now or not -- a track that moved when it
      was focused would be worse than a ring that is drawn over. }
    function FrameInsets(APPI: Integer): TRect;
    { The rectangle the groove, the thumb, the ticks and the value are laid out in: AClient
      less FrameInsets. The ONE place both the paint and the hit test take it from. }
    function ContentRectIn(const AClient: TRect; APPI: Integer): TRect;
    { Where the track starts on its own axis, in client px. }
    function MainOrigin: Integer;
    function MainLen: Integer;
    function Inverted: Boolean;
    procedure EnsureTimer;
    procedure HandleTimer(Sender: TObject);
  protected
    FDragging: Boolean;
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { #242. Paints one thumb: asks OnDrawThumb, then draws it as the theme says
      (TyDrawTrackThumb) unless the handler took it. The ONE place a thumb is painted
      from, so a descendant with a thumb of its own overrides this. The parameters are
      the event's. }
    procedure PaintThumb(APainter: TTyPainter; AIndex: Integer; const ARect: TRect;
      const AStyle: TTyStyleSet; AStates: TTyStateSet); virtual;
    procedure Paint; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #147: the mouse capture taken away mid-drag ends the drag. }
    procedure CaptureChanged; override;
    procedure EndDragLost;
    { #425: the value tip follows the drag -- shown (or moved, with the new value) while the
      thumb is dragged and PositionToolTip is not tptNone, gone otherwise. Called wherever a
      drag starts, steps or ends. }
    procedure UpdatePositionTip;
    { #425: put the tip AText beside AThumb (the thumb's hit rectangle, client px) on
      PositionToolTip's side; and take it away. The window is a TTyHintWindow -- the themed
      hint, TyHint in the theme -- made on first use. Virtual so a test can watch the requests
      without a window on the screen. }
    procedure ShowPositionTip(const AText: string; const AThumb: TRect); virtual;
    procedure HidePositionTip; virtual;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    // Current displayed (possibly mid-animation) thumb position, eased between
    // the from/to endpoints. At rest this equals the logical FPosition.
    function DisplayPos: Single;
    // Steppable animation seam (no wall-clock): advance the thumb ease by AMs and
    // return True iff the eased progress changed. The lazy TTimer drives it at
    // runtime; tests drive it directly via an access subclass.
    function AdvanceAnimation(AMs: Integer): Boolean;
    // Force the *animating* path toward AValue (clamped) regardless of handle
    // state. Runtime always routes through SetPosition (which snaps headless);
    // this is the test seam so the animation is reachable without a window.
    procedure SetPositionAnimating(AValue: Integer);
    { AutoSize is republished on the base class already; without this it had nothing to
      ask. CROSS AXIS ONLY, the same split LCL makes in ShouldAutoAdjust
      (include/trackbar.inc:95-107): the length of the track is the form author's call,
      the thickness is what the theme's thumb, ticks and readout actually need. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function ThumbRect: TRect;
    procedure DragTo(APos: Integer);
    { Place a tick by hand. Only drawn while TickStyle = ttsManual, which is what makes
      an irregular scale expressible at all; LCL's TCustomTrackBar.SetTick
      (comctrls.pp:2778) is the same call, forwarded to the widget's tick list. Values
      outside Min..Max and duplicates are ignored. }
    procedure SetTick(AValue: Integer);
    { Drop every hand-placed tick. LCL has no counterpart -- its ticks live in the
      widget and are cleared by recreating it -- but a tick list you can only add to is
      a leak in a control that lives as long as the form. }
    procedure ClearTicks;
    { How many hand-placed ticks are set (chiefly so the list is observable). }
    function TickCount: Integer;
    // On by default. When enabled and the control has a window handle, a
    // PROGRAMMATIC Position change (keyboard/wheel) eases the painted thumb to
    // the new value; with no handle (every render test) or while dragging it
    // snaps, preserving exact-pixel tests and live mouse tracking.
    property AnimationsEnabled: Boolean read FAnimEnabled write FAnimEnabled default True;
    property TabStop default True;
    property Min: Integer read FMin write SetMin default 0;
    property Max: Integer read FMax write SetMax default 100;
    property Position: Integer read FPosition write SetPosition default 0;
    property Orientation: TTyTrackOrientation read FOrientation write SetOrientation default toHorizontal;
    { Flip the value axis WITHOUT changing the orientation: a horizontal bar that counts
      down left-to-right, or a vertical bar with Min at the top. It used to be hard-wired
      to the orientation (vertical inverted, horizontal not) with no opt-out, so two of
      the four configurations were unreachable. LCL: comctrls.pp:2789.

      DIFFERS FROM LCL ON THE VERTICAL AXIS, deliberately: this bar's un-reversed
      vertical direction is Max at the top (a volume slider), because that is what makes
      "up increases" true for the keyboard, the wheel and the drag alike -- see KeyDown.
      LCL/Win32's un-reversed vertical is Min at the top, so a ported form that sets
      Reversed on a VERTICAL bar draws the other way round here. Migration: drop
      Reversed on ported vertical bars, set it on ported horizontal ones unchanged.
      The keys and the wheel follow the screen, as LCL's on Windows: Reversed does not change
      which way any of them moves the thumb (TyTrackInputStep). }
    property Reversed: Boolean read FReversed write SetReversed default False;
    { Which side of the groove the ticks are drawn on. LCL: comctrls.pp:2795, same
      default. Ticks used to be nailed to one side (below when horizontal, right when
      vertical), so a slider needing them above its groove could not have them. }
    property TickMarks: TTyTrackTickMark read FTickMarks write SetTickMarks default ttmBottomRight;
    { How the ticks are chosen: ttsAuto (every Frequency units, the default and the old
      behaviour), ttsNone, or ttsManual -- only the values passed to SetTick. LCL:
      comctrls.pp:2796, same default. Frequency = 0 still suppresses the automatic
      ticks, so nothing that relied on that sentinel changes. }
    property TickStyle: TTyTrackTickStyle read FTickStyle write SetTickStyle default ttsAuto;
    { One tick per value-unit, matching LCL's TTrackBar (comctrls.pp: default 1). It
      was 0 here, and 0 means "no ticks" -- so a track bar dropped on a form showed a
      bare groove and the tick marks looked unimplemented rather than switched off. }
    property Frequency: Integer read FFrequency write SetFrequency default 1;
    property LineSize: Integer read FLineSize write SetLineSize default 1;
    property PageSize: Integer read FPageSize write SetPageSize default 10;
    { 在滑轨旁显示当前值(横向在右、纵向在下)。默认关 —— 打开会占掉一条空间,
      不该悄悄改变已有界面的排版。 }
    property ShowValue: Boolean read FShowValue write SetShowValue default False;
    { LCL's selection range (comctrls.pp): a stretch of the track highlighted between two
      values, in the same units as Position. Display only -- the user can't drag it; a range the
      user moves is TTyRangeTrackBar's job. Drawn when ShowSelRange is on and the two are not both
      0 (LCL's "no selection", so a bar dropped on a form shows none), from the nearer end to the
      farther, both clamped to Min..Max; SelStart > SelEnd draws nothing, as the Win32 trackbar
      does with that pair. Public here and published by TTyTrackBar, as LCL publishes it on
      TTrackBar. }
    property SelStart: Integer read FSelStart write SetSelStart default 0;
    property SelEnd: Integer read FSelEnd write SetSelEnd default 0;
    property ShowSelRange: Boolean read FShowSelRange write SetShowSelRange default True;
    { The selection's pixel span along the groove at APPI, in client coordinates of the main
      axis (low..high, whichever way the bar runs). False when nothing is drawn -- the rule above.
      What RenderTo fills, exposed so the geometry can be checked without counting pixels. }
    function SelRangeSpan(APPI: Integer; out ALow, AHigh: Integer): Boolean;
    { Write each tick's value beside it, on the far side of the tick from the groove. Off by
      default: the labels take a strip of their own across the track, and a bar already on a
      form must not change shape. Font and colour come from the control's style -- the same
      `color` the ticks use. Labels that would run into a neighbour are skipped; the first and
      the last are kept (on a bar too short for even those two, only the first). The strip's
      thickness is measured when the bar paints, so an AutoSize'd bar takes it into account
      from its next layout on, as with ShowValue. }
    property TickLabels: Boolean read FTickLabels write SetTickLabels default False;
    { Change a label's text before it is drawn ("Jan", "$100"); an empty text drops that label. }
    property OnFormatTickLabel: TTyTrackTickLabelEvent read FOnFormatTickLabel write SetOnFormatTickLabel;
    { #242. Draw the thumb yourself: a triangle, a picture, a shape of the application's
      own. See TTyTrackDrawThumbEvent. }
    property OnDrawThumb: TTyTrackDrawThumbEvent read FOnDrawThumb write SetOnDrawThumb;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { #425: a tip with the value follows the thumb while the user drags it -- VCL's
      PositionToolTip (LCL's TTrackBar has none). tptNone (the default) shows nothing; the
      others name the side of the thumb it sits on, --track-tip-gap away. It is the library's
      themed hint (TyHint), whatever hint window the application uses. Keys and the wheel move
      the thumb without it, as on Windows. }
    property PositionToolTip: TTyTrackPositionToolTip read FPositionToolTip
      write FPositionToolTip default tptNone;
    { #425: the tip's text as a Format pattern of the value: '%d %%', 'Level %d'. Empty (the
      default) shows the bare number; a pattern that does not take one integer shows it too. }
    property PositionToolTipFormat: string read FPositionToolTipFormat write FPositionToolTipFormat;
    { #425: the tip's text, last word: after PositionToolTipFormat, for what a pattern cannot say
      ('Low' / 'Medium' / 'High'). }
    property OnFormatPositionToolTip: TTyTrackFormatValueEvent read FOnFormatPositionToolTip
      write FOnFormatPositionToolTip;
    { #425: what the tip says for AValue: PositionToolTipFormat, then OnFormatPositionToolTip. }
    function PositionToolTipText(AValue: Integer): string;
  end;

  { TTyTrackBar publishes TTyCustomTrackBar's properties; everything lives in TTyCustomTrackBar. }
  TTyTrackBar = class(TTyCustomTrackBar)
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
    property Min;
    property Max;
    property Position;
    property Orientation;
    property Reversed;
    property TickMarks;
    property TickStyle;
    property Frequency;
    property LineSize;
    property PageSize;
    property ShowValue;
    property OnChange;
    property Align;
    property Anchors;
    property SelStart;
    property SelEnd;
    property ShowSelRange;
    property TickLabels;
    property OnFormatTickLabel;
    property OnDrawThumb;
    property PositionToolTip;
    property PositionToolTipFormat;
    property OnFormatPositionToolTip;
  end;

{ #425: where a value tip ATipW x ATipH goes, AGap from AThumb (screen px) on APlace's side and
  centred on it the other way, then moved inside AWork (the monitor's work area; an empty AWork
  moves nothing). tptNone gives an empty rectangle. Shared with the multi-thumb bars. }
function TyTrackTipRect(const AThumb, AWork: TRect; ATipW, ATipH, AGap: Integer;
  APlace: TTyTrackPositionToolTip): TRect;
{ #425: AText formatted for AValue: Format(AFormat, [AValue]), or the bare number when AFormat is
  empty or does not take one integer. }
function TyTrackTipText(const AFormat: string; AValue: Integer): string;
{ #425: the value tip on AControl's screen: AWnd (a TTyHintWindow, made on first use, owned by
  AControl) showing AText beside AThumb (AControl's client px) on APlace's side, AGap px away --
  moved and re-captioned in place while it is up, so a drag does not flicker it. Nothing without
  a window handle. TyHideTrackTip takes it away. }
procedure TyShowTrackTip(AControl: TWinControl; var AWnd: THintWindow; const AText: string;
  const AThumb: TRect; APlace: TTyTrackPositionToolTip; AGap: Integer);
procedure TyHideTrackTip(AWnd: THintWindow);

function TyTrackThumbOffset(AMainLen, AThumbLen, AMin, AMax, APos: Integer; AInvert: Boolean): Integer;
function TyTrackPosFromOffset(AMainLen, AThumbLen, AMin, AMax, AOffset: Integer; AInvert: Boolean): Integer;
{ #182: the keys and the wheel follow the screen, as LCL's TTrackBar does on Windows: each one
  moves the thumb the way it moves it on an unreversed bar of the same orientation, so on a
  Reversed bar it changes the value the other way. AStep is what a key or a wheel notch adds
  to the value of an unreversed bar; the result is what it adds on this one. Shared by
  TTyTrackBar and the multi-thumb bars. }
function TyTrackInputStep(AStep: Integer; AReversed: Boolean): Integer;
{ THE SLIDER'S SHAPE, shared by TTyTrackBar and the multi-thumb bars so a thumb, a groove and a
  slider band come out the same size and in the same place on both.
  TyTrackThumbLen: the thumb's length along the track at APPI (12 logical px, at least 1). }
function TyTrackThumbLen(APPI: Integer): Integer;
{ #236. What a track bar's frame keeps on each edge, in device px at APPI (a TRect used as
  four insets): AStyle's padding, and the wider of its border and the focus ring that
  AFocusedStyle -- the bar's style with the focus -- draws. }
function TyTrackFrameInsets(const AStyle, AFocusedStyle: TTyStyleSet; APPI: Integer): TRect;
{ AClient less AInsets: the rectangle the groove, the thumbs, the ticks and the value are
  laid out in. An axis the frame leaves nothing of keeps the client's extent, so a bar too
  small for its frame keeps its parts rather than turning them inside out. }
function TyTrackContentRect(const AClient, AInsets: TRect): TRect;
{ #237. A thumb's rectangle AThumb given a thickness across the track (device px): centred
  on the slider band ASlide. Left as it is when the band is no wider than that. }
procedure TyTrackFitThumbAcross(const ASlide: TRect; AOrientation: TTyTrackOrientation;
  AThicknessPx: Integer; var AThumb: TRect);
{ The groove's thickness across the track, in device px: the theme's --track-thickness. }
function TyTrackGrooveThickness(APainter: TTyPainter; AController: TTyCustomStyleController): Integer;
{ The band the thumb rides in: AR less the tick strips (ABand -- ticks plus labels -- on each
  side AMarks names) and the readout strip (AValueArea, at the right / bottom end). A control
  too short to hold both keeps the whole of AR rather than an inverted band. }
function TyTrackSlideRect(const AR: TRect; AOrientation: TTyTrackOrientation;
  AMarks: TTyTrackTickMark; ABand, AValueArea: Integer): TRect;
{ The groove: AThickness thick, centred across ASlide, AMainLen long from its leading edge. }
function TyTrackGrooveRect(const ASlide: TRect; AOrientation: TTyTrackOrientation;
  AMainLen, AThickness: Integer): TRect;
{ Fill the outputs of AT (see TTyTrackTicks): the strip thicknesses and the labels that fit.
  Needs the painter for its scale and to measure the labels. }
procedure TyLayoutTrackTicks(APainter: TTyPainter; var AT: TTyTrackTicks);
{ Draw the ticks and the labels TyLayoutTrackTicks kept, against the edges of ARect (the
  control's rectangle; the track starts at its left / top edge). }
procedure TyDrawTrackTicks(APainter: TTyPainter; const ARect: TRect; const AT: TTyTrackTicks);
{ Paint one thumb in its resolved style AStyle: the background, then -- only when the style has
  one, i.e. a theme's TyTrackThumb:focus rule resolved -- the outline as a ring inside AR,
  outline-offset in from the thumb's edge (positive = inward, as the control focus rings). }
procedure TyDrawTrackThumb(APainter: TTyPainter; const AR: TRect; const AStyle: TTyStyleSet);
{ The step between automatic ticks over a track ALenPx long (#187): Frequency, widened to a
  multiple of it once the ticks would stand closer than 2 px. With Frequency 1 a range of a
  million drew a million ticks on every paint, and at High(Integer) the counter wrapped and
  the paint never ended. Int64, so a caller can count with it without wrapping either. }
function TyTrackAutoTickStride(AMin, AMax, AFrequency, ALenPx: Integer): Int64;

implementation

uses
  tyControls.Hint;

function TyTrackTipRect(const AThumb, AWork: TRect; ATipW, ATipH, AGap: Integer;
  APlace: TTyTrackPositionToolTip): TRect;
var
  cx, cy, dx, dy: Integer;
begin
  Result := Rect(0, 0, 0, 0);
  if APlace = tptNone then Exit;
  cx := (AThumb.Left + AThumb.Right) div 2;
  cy := (AThumb.Top + AThumb.Bottom) div 2;
  case APlace of
    tptTop:    Result := Rect(cx - ATipW div 2, AThumb.Top - AGap - ATipH, 0, 0);
    tptBottom: Result := Rect(cx - ATipW div 2, AThumb.Bottom + AGap, 0, 0);
    tptLeft:   Result := Rect(AThumb.Left - AGap - ATipW, cy - ATipH div 2, 0, 0);
  else         Result := Rect(AThumb.Right + AGap, cy - ATipH div 2, 0, 0);   // tptRight
  end;
  Result.Right := Result.Left + ATipW;
  Result.Bottom := Result.Top + ATipH;
  { On the screen: moved in from whichever edge it crosses, the left / top edge winning when
    the tip is larger than the work area. }
  if (AWork.Right > AWork.Left) and (AWork.Bottom > AWork.Top) then
  begin
    dx := 0;
    dy := 0;
    if Result.Right > AWork.Right then dx := AWork.Right - Result.Right;
    if Result.Left + dx < AWork.Left then dx := AWork.Left - Result.Left;
    if Result.Bottom > AWork.Bottom then dy := AWork.Bottom - Result.Bottom;
    if Result.Top + dy < AWork.Top then dy := AWork.Top - Result.Top;
    OffsetRect(Result, dx, dy);
  end;
end;

function TyTrackTipText(const AFormat: string; AValue: Integer): string;
begin
  Result := IntToStr(AValue);
  if AFormat = '' then Exit;
  try
    Result := Format(AFormat, [AValue]);
  except
    on EConvertError do Result := IntToStr(AValue);   // '%s', '%d %d': not a pattern of one integer
  end;
end;

procedure TyShowTrackTip(AControl: TWinControl; var AWnd: THintWindow; const AText: string;
  const AThumb: TRect; APlace: TTyTrackPositionToolTip; AGap: Integer);
var
  r, scr, work: TRect;
  tl: TPoint;
  mon: TMonitor;
begin
  if (APlace = tptNone) or not AControl.HandleAllocated then Exit;
  if AWnd = nil then AWnd := TTyHintWindow.Create(AControl);
  r := AWnd.CalcHintRect(0, AText, nil);
  tl := AControl.ClientToScreen(AThumb.TopLeft);
  scr := Rect(tl.X, tl.Y, tl.X + AThumb.Right - AThumb.Left, tl.Y + AThumb.Bottom - AThumb.Top);
  mon := Screen.MonitorFromRect(scr);
  if mon <> nil then work := mon.WorkareaRect else work := Rect(0, 0, 0, 0);
  r := TyTrackTipRect(scr, work, r.Right - r.Left, r.Bottom - r.Top, AGap, APlace);
  if AWnd.Visible then
  begin
    { Up already: a new value and a new place, without the hide-and-show ActivateHint does
      for a new text -- one flicker per drag step otherwise. }
    AWnd.Caption := AText;
    AWnd.SetBounds(r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top);
    AWnd.Invalidate;
  end
  else
    AWnd.ActivateWithBounds(r, AText);
end;

procedure TyHideTrackTip(AWnd: THintWindow);
begin
  if (AWnd <> nil) and AWnd.Visible then AWnd.Hide;
end;

function TyTrackAutoTickStride(AMin, AMax, AFrequency, ALenPx: Integer): Int64;
var
  ticks, maxTicks: Int64;
begin
  Result := AFrequency;
  if (AFrequency <= 0) or (AMax <= AMin) then Exit;
  maxTicks := ALenPx div 2;
  if maxTicks < 2 then maxTicks := 2;
  ticks := (Int64(AMax) - AMin) div AFrequency + 1;
  if ticks > maxTicks then
    Result := Int64(AFrequency) * ((ticks + maxTicks - 1) div maxTicks);
end;


function TyTrackInputStep(AStep: Integer; AReversed: Boolean): Integer;
begin
  if AReversed then Result := -AStep else Result := AStep;
end;

function TyTrackThumbOffset(AMainLen, AThumbLen, AMin, AMax, APos: Integer; AInvert: Boolean): Integer;
var travel, span, eff: Integer;
begin
  travel := AMainLen - AThumbLen;
  span := AMax - AMin;
  if (travel <= 0) or (span <= 0) then Exit(0);
  if APos < AMin then APos := AMin;
  if APos > AMax then APos := AMax;
  if AInvert then eff := AMax - APos else eff := APos - AMin;   // distance from the "0-offset" end
  Result := (travel * eff + span div 2) div span;
end;

function TyTrackPosFromOffset(AMainLen, AThumbLen, AMin, AMax, AOffset: Integer; AInvert: Boolean): Integer;
var travel, span, eff: Integer;
begin
  travel := AMainLen - AThumbLen;
  span := AMax - AMin;
  if (travel <= 0) or (span <= 0) then Exit(AMin);
  if AOffset < 0 then AOffset := 0;
  if AOffset > travel then AOffset := travel;
  eff := (AOffset * span + travel div 2) div travel;
  if AInvert then Result := AMax - eff else Result := AMin + eff;
end;

function TyTrackThumbLen(APPI: Integer): Integer;
begin
  Result := MulDiv(TyTrackThumbLength, APPI, 96);
  if Result < 1 then Result := 1;
end;

function TyTrackFrameInsets(const AStyle, AFocusedStyle: TTyStyleSet; APPI: Integer): TRect;
var
  edge, ring: Integer;
begin
  edge := 0;
  if TyBorderVisible(AStyle) then edge := MulDiv(AStyle.BorderWidth, APPI, 96);
  if (tpOutline in AFocusedStyle.Present) and (AFocusedStyle.OutlineWidth > 0) then
  begin
    ring := MulDiv(AFocusedStyle.OutlineWidth, APPI, 96);
    if AFocusedStyle.OutlineOffset > 0 then
      Inc(ring, MulDiv(AFocusedStyle.OutlineOffset, APPI, 96));
    if ring > edge then edge := ring;
  end;
  Result.Left   := edge + MulDiv(AStyle.Padding.Left, APPI, 96);
  Result.Top    := edge + MulDiv(AStyle.Padding.Top, APPI, 96);
  Result.Right  := edge + MulDiv(AStyle.Padding.Right, APPI, 96);
  Result.Bottom := edge + MulDiv(AStyle.Padding.Bottom, APPI, 96);
end;

function TyTrackContentRect(const AClient, AInsets: TRect): TRect;
begin
  Result := Rect(AClient.Left + AInsets.Left, AClient.Top + AInsets.Top,
                 AClient.Right - AInsets.Right, AClient.Bottom - AInsets.Bottom);
  if Result.Right <= Result.Left then
  begin
    Result.Left := AClient.Left;
    Result.Right := AClient.Right;
  end;
  if Result.Bottom <= Result.Top then
  begin
    Result.Top := AClient.Top;
    Result.Bottom := AClient.Bottom;
  end;
end;

procedure TyTrackFitThumbAcross(const ASlide: TRect; AOrientation: TTyTrackOrientation;
  AThicknessPx: Integer; var AThumb: TRect);
var
  mid: Integer;
begin
  if AThicknessPx <= 0 then Exit;
  if AOrientation = toVertical then
  begin
    if AThicknessPx < AThumb.Right - AThumb.Left then
    begin
      mid := (ASlide.Left + ASlide.Right) div 2;
      AThumb.Left := mid - AThicknessPx div 2;
      AThumb.Right := AThumb.Left + AThicknessPx;
    end;
  end
  else if AThicknessPx < AThumb.Bottom - AThumb.Top then
  begin
    mid := (ASlide.Top + ASlide.Bottom) div 2;
    AThumb.Top := mid - AThicknessPx div 2;
    AThumb.Bottom := AThumb.Top + AThicknessPx;
  end;
end;

function TyTrackGrooveThickness(APainter: TTyPainter; AController: TTyCustomStyleController): Integer;
begin
  Result := APainter.Scale(AController.Metric('--track-thickness', TyTrackThickness));
  if Result < 1 then Result := 1;
end;

function TyTrackSlideRect(const AR: TRect; AOrientation: TTyTrackOrientation;
  AMarks: TTyTrackTickMark; ABand, AValueArea: Integer): TRect;
begin
  Result := AR;
  if AOrientation = toVertical then
  begin
    if AMarks in [ttmTopLeft, ttmBoth]     then Inc(Result.Left,  ABand);
    if AMarks in [ttmBottomRight, ttmBoth] then Dec(Result.Right, ABand);
    Dec(Result.Bottom, AValueArea);
  end
  else
  begin
    if AMarks in [ttmTopLeft, ttmBoth]     then Inc(Result.Top,    ABand);
    if AMarks in [ttmBottomRight, ttmBoth] then Dec(Result.Bottom, ABand);
    Dec(Result.Right, AValueArea);
  end;
  if Result.Right <= Result.Left then Result := AR;
  if Result.Bottom <= Result.Top then Result := AR;
end;

procedure TyDrawTrackThumb(APainter: TTyPainter; const AR: TRect; const AStyle: TTyStyleSet);
var
  off, rad: Integer;
  ring: TRect;
begin
  { Filled and framed like any part (#47): a skin that gives the thumb a border or a bevel
    gets it on every track bar. }
  TyFillSubElement(APainter, AR, AStyle, TyUniformCorners(AStyle.BorderRadius));
  if (tpOutline in AStyle.Present) and (AStyle.OutlineWidth > 0) then
  begin
    off := APainter.Scale(AStyle.OutlineOffset);
    ring := Rect(AR.Left + off, AR.Top + off, AR.Right - off, AR.Bottom - off);
    if (ring.Right <= ring.Left) or (ring.Bottom <= ring.Top) then Exit;
    rad := AStyle.BorderRadius - AStyle.OutlineOffset;
    if rad < 0 then rad := 0;
    APainter.StrokeBorder(ring, rad, AStyle.OutlineWidth, AStyle.OutlineColor);
  end;
end;

function TyTrackGrooveRect(const ASlide: TRect; AOrientation: TTyTrackOrientation;
  AMainLen, AThickness: Integer): TRect;
var
  Mid: Integer;
begin
  if AOrientation = toVertical then
  begin
    Mid := (ASlide.Left + ASlide.Right) div 2;
    Result := Rect(Mid - AThickness div 2, ASlide.Top,
                   Mid - AThickness div 2 + AThickness, ASlide.Top + AMainLen);
  end
  else
  begin
    Mid := (ASlide.Top + ASlide.Bottom) div 2;
    Result := Rect(ASlide.Left, Mid - AThickness div 2,
                   ASlide.Left + AMainLen, Mid - AThickness div 2 + AThickness);
  end;
end;

type
  TTrackTickAt = record
    V: Integer;   // the tick's value
    C: Integer;   // the thumb's centre at that value, device px along the track
  end;
  TTrackTickAtArray = array of TTrackTickAt;

{ Every tick of AT, in the order it is generated. Which VALUES get one is TickStyle's call
  (auto = every Frequency units from Min, manual = only the hand-placed ones); a tick sits under
  the thumb's centre at its value, so the marks line up with where the thumb stops. }
function TrackTickCentres(const AT: TTyTrackTicks): TTrackTickAtArray;
var
  arr: TTrackTickAtArray;
  n, i: Integer;
  V, stride: Int64;

  procedure Add(AV: Integer);
  begin
    if n = Length(arr) then SetLength(arr, n * 2 + 8);
    arr[n].V := AV;
    arr[n].C := TyTrackThumbOffset(AT.MainLen, AT.ThumbLen, AT.Min, AT.Max, AV, AT.Invert)
      + AT.ThumbLen div 2;
    Inc(n);
  end;

begin
  arr := nil;
  n := 0;
  if (AT.TickStyle <> ttsNone) and (AT.Max > AT.Min) then
  begin
    if AT.TickStyle = ttsManual then
    begin
      for i := 0 to High(AT.Manual) do
      begin
        { A tick the range has since moved past is not drawn -- TyTrackThumbOffset clamps,
          which would otherwise pile it onto an end and invent a mark. }
        if (AT.Manual[i] < AT.Min) or (AT.Manual[i] > AT.Max) then Continue;
        Add(AT.Manual[i]);
      end;
    end
    else if AT.Frequency > 0 then
    begin
      { #187/#182: thinned once the ticks would stand closer than 2 px, and counted in Int64 so
        the counter cannot wrap at High(Integer). }
      stride := TyTrackAutoTickStride(AT.Min, AT.Max, AT.Frequency, AT.MainLen);
      V := AT.Min;
      while V <= AT.Max do
      begin
        Add(Integer(V));
        Inc(V, stride);
      end;
    end;
  end;
  SetLength(arr, n);
  Result := arr;
end;

procedure TyLayoutTrackTicks(APainter: TTyPainter; var AT: TTyTrackTicks);
var
  ticks: TTrackTickAtArray;
  order: array of Integer;
  n, i, j, k, fi, li, gap, prevEnd, cross, kept: Integer;
  first, last, lab: TTyTrackTickLabel;
  haveLast: Boolean;

  function Along(const L: TTyTrackTickLabel): Integer;
  begin
    if AT.Orientation = toVertical then Result := L.Size.cy else Result := L.Size.cx;
  end;

  { The label of the tick at ticks[AIdx]: text (through OnFormatLabel), measured size, and its
    leading edge centred on the tick but kept inside the track. False = no text, no label. }
  function MakeLabel(AIdx: Integer; out L: TTyTrackTickLabel): Boolean;
  var
    a: Integer;
  begin
    L.Value := ticks[AIdx].V;
    L.Text := IntToStr(L.Value);
    if Assigned(AT.OnFormatLabel) then AT.OnFormatLabel(AT.Sender, L.Value, L.Text);
    L.Size := Default(TSize);
    L.Lead := 0;
    Result := L.Text <> '';
    if not Result then Exit;
    L.Size := APainter.MeasureText(L.Text, AT.FontName, AT.FontSize, AT.FontWeight);
    a := Along(L);
    L.Lead := ticks[AIdx].C - a div 2;
    if L.Lead > AT.MainLen - a then L.Lead := AT.MainLen - a;
    if L.Lead < 0 then L.Lead := 0;
  end;

  procedure Keep(const L: TTyTrackTickLabel);
  begin
    if kept = Length(AT.Shown) then SetLength(AT.Shown, kept * 2 + 4);
    AT.Shown[kept] := L;
    Inc(kept);
  end;

begin
  AT.Shown := nil;
  AT.LabelBand := 0;
  { The tick strip: 4 px of tick and 2 of air, the strip the slider has always cleared. }
  if AT.TickStyle = ttsNone then
    AT.TickBand := 0
  else
    AT.TickBand := APainter.Scale(4) + APainter.Scale(2);
  if not AT.Labels then Exit;
  ticks := TrackTickCentres(AT);
  n := Length(ticks);
  if n = 0 then Exit;

  { Labels in track order. The automatic ticks already come in order (backwards on an inverted
    axis, hence the flip), so the insertion sort only does real work on hand-placed ones. }
  SetLength(order, n);
  if ticks[0].C > ticks[n - 1].C then
    for i := 0 to n - 1 do order[i] := n - 1 - i
  else
    for i := 0 to n - 1 do order[i] := i;
  for i := 1 to n - 1 do
  begin
    k := order[i];
    j := i - 1;
    while (j >= 0) and (ticks[order[j]].C > ticks[k].C) do
    begin
      order[j + 1] := order[j];
      Dec(j);
    end;
    order[j + 1] := k;
  end;

  { The space between two labels is a space in the label font, so it follows the theme's type. }
  gap := APainter.MeasureText(' ', AT.FontName, AT.FontSize, AT.FontWeight).cx;
  if gap < 1 then gap := 1;

  { The first and the last label always stay; the ones between are taken left to right (top to
    bottom) as long as each clears the one before it and leaves room for the last. }
  kept := 0;
  fi := 0;
  while (fi < n) and not MakeLabel(order[fi], first) do Inc(fi);
  if fi >= n then Exit;
  haveLast := False;
  li := n - 1;
  while li > fi do
  begin
    if MakeLabel(order[li], last) then
    begin
      haveLast := True;
      Break;
    end;
    Dec(li);
  end;
  { Too short for even those two: the first only. }
  if haveLast and (last.Lead < first.Lead + Along(first) + gap) then haveLast := False;
  if not haveLast then li := n;

  Keep(first);
  prevEnd := first.Lead + Along(first);
  for i := fi + 1 to li - 1 do
  begin
    { A label's leading edge is never past its tick, so a tick still inside the previous label
      (plus the gap) cannot clear it -- skipped without measuring, which keeps a 0..10000 bar
      with Frequency 1 from formatting and measuring ten thousand strings per paint. }
    if ticks[order[i]].C < prevEnd + gap then Continue;
    if not MakeLabel(order[i], lab) then Continue;
    if lab.Lead < prevEnd + gap then Continue;
    if haveLast and (lab.Lead + Along(lab) + gap > last.Lead) then Continue;
    Keep(lab);
    prevEnd := lab.Lead + Along(lab);
  end;
  if haveLast then Keep(last);
  SetLength(AT.Shown, kept);

  { The strip is as thick as the thickest label across the track (its height on a horizontal
    bar, its width on a vertical one) plus 2 px between it and the ticks. }
  cross := 0;
  for i := 0 to kept - 1 do
    if AT.Orientation = toVertical then
      cross := Math.Max(cross, AT.Shown[i].Size.cx)
    else
      cross := Math.Max(cross, AT.Shown[i].Size.cy);
  if cross > 0 then AT.LabelBand := cross + APainter.Scale(2);
end;

procedure TyDrawTrackTicks(APainter: TTyPainter; const ARect: TRect; const AT: TTyTrackTicks);
var
  ticks: TTrackTickAtArray;
  TickFill: TTyFill;
  TickLen, TickW, LB, Air, i: Integer;
  L: TTyTrackTickLabel;
  R, TR: TRect;

  { One tick at offset AC along the track, on whichever side(s) TickMarks names, against the
    inner edge of the label strip (the control's edge when there are no labels). }
  procedure DrawTickAt(AC: Integer);
  begin
    if AT.Orientation = toVertical then
    begin
      if AT.TickMarks in [ttmBottomRight, ttmBoth] then
        APainter.FillBackground(Rect(R.Right - LB - TickLen, R.Top + AC,
          R.Right - LB, R.Top + AC + TickW), TickFill, 0);
      if AT.TickMarks in [ttmTopLeft, ttmBoth] then
        APainter.FillBackground(Rect(R.Left + LB, R.Top + AC,
          R.Left + LB + TickLen, R.Top + AC + TickW), TickFill, 0);
    end
    else
    begin
      if AT.TickMarks in [ttmBottomRight, ttmBoth] then
        APainter.FillBackground(Rect(R.Left + AC, R.Bottom - LB - TickLen,
          R.Left + AC + TickW, R.Bottom - LB), TickFill, 0);
      if AT.TickMarks in [ttmTopLeft, ttmBoth] then
        APainter.FillBackground(Rect(R.Left + AC, R.Top + LB,
          R.Left + AC + TickW, R.Top + LB + TickLen), TickFill, 0);
    end;
  end;

  procedure DrawLabelIn(const ARectL: TRect);
  begin
    APainter.DrawText(ARectL, L.Text, AT.FontName, AT.FontSize, AT.FontWeight, AT.Color,
      taLeftJustify, tlTop, False);
  end;

begin
  if (AT.TickStyle = ttsNone) or (AT.Max <= AT.Min) then Exit;
  R := ARect;
  TickLen := APainter.Scale(4);
  TickW := APainter.Scale(1);
  if TickW < 1 then TickW := 1;
  TickFill := Default(TTyFill);
  TickFill.Kind := tfkSolid;
  TickFill.Color := AT.Color;
  LB := AT.LabelBand;
  if LB < 0 then LB := 0;

  ticks := TrackTickCentres(AT);
  for i := 0 to High(ticks) do
    DrawTickAt(ticks[i].C);

  { The labels hug the ticks across the 2 px the layout put between them. }
  if LB = 0 then Exit;
  Air := APainter.Scale(2);
  for i := 0 to High(AT.Shown) do
  begin
    L := AT.Shown[i];
    if AT.Orientation = toVertical then
    begin
      if AT.TickMarks in [ttmBottomRight, ttmBoth] then
      begin
        TR.Left := R.Right - LB + Air;
        TR.Top := R.Top + L.Lead;
        TR.Right := TR.Left + L.Size.cx;
        TR.Bottom := TR.Top + L.Size.cy;
        DrawLabelIn(TR);
      end;
      if AT.TickMarks in [ttmTopLeft, ttmBoth] then
      begin
        TR.Right := R.Left + LB - Air;
        TR.Left := TR.Right - L.Size.cx;
        TR.Top := R.Top + L.Lead;
        TR.Bottom := TR.Top + L.Size.cy;
        DrawLabelIn(TR);
      end;
    end
    else
    begin
      if AT.TickMarks in [ttmBottomRight, ttmBoth] then
      begin
        TR.Left := R.Left + L.Lead;
        TR.Right := TR.Left + L.Size.cx;
        TR.Top := R.Bottom - LB + Air;
        TR.Bottom := TR.Top + L.Size.cy;
        DrawLabelIn(TR);
      end;
      if AT.TickMarks in [ttmTopLeft, ttmBoth] then
      begin
        TR.Left := R.Left + L.Lead;
        TR.Right := TR.Left + L.Size.cx;
        TR.Bottom := R.Top + LB - Air;
        TR.Top := TR.Bottom - L.Size.cy;
        DrawLabelIn(TR);
      end;
    end;
  end;
end;

{ TTyCustomTrackBar }

constructor TTyCustomTrackBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowSelRange := True;   // LCL default
  TabStop := True;
  FMin := 0;
  FMax := 100;
  FPosition := 0;
  FOrientation := toHorizontal;
  FReversed := False;
  FTickMarks := ttmBottomRight;   // LCL's default (comctrls.pp:2795)
  FTickStyle := ttsAuto;          // LCL's default (comctrls.pp:2796)
  FFrequency := 1;
  FLineSize := 1;
  FPageSize := 10;
  FDragging := False;
  FThumbHover := False;
  FAnimEnabled := True;
  // Thumb-glide animator: 0..1 traversal in ~120ms, decelerating. Start settled
  // at the rest endpoint so DisplayPos == FPosition before any change.
  FPosAnim.Progress := 1;
  FPosAnim.Target := 1;
  FPosAnim.DurationMs := 120;
  FPosAnim.Easing := teEaseOutCubic;
  FAnimFrom := FPosition;
  FAnimTo := FPosition;
  Width := 160;
  Height := TyDensityHeight(ActiveController, 24);
end;

destructor TTyCustomTrackBar.Destroy;
begin
  // FTimer is owned by Self (would be freed by DestroyComponents), but free it
  // explicitly first so the OnTimer callback can never fire mid-teardown.
  FreeAndNil(FTimer);
  inherited Destroy;
end;

function TTyCustomTrackBar.GetStyleTypeKey: string;
begin
  Result := 'TyTrackBar';
end;

function TTyCustomTrackBar.ThumbWAtPPI(APPI: Integer): Integer;
begin
  { #237: the thumb's size ALONG the track -- this bar's own StyleOverride, then the theme. }
  Result := MulDiv(StyleMetric('--track-thumb-length', TyTrackThumbLength), APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomTrackBar.FrameInsets(APPI: Integer): TRect;
begin
  Result := TyTrackFrameInsets(CurrentStyle, StyleInState(CurrentStates + [tysFocused]), APPI);
end;

function TTyCustomTrackBar.ContentRectIn(const AClient: TRect; APPI: Integer): TRect;
begin
  Result := TyTrackContentRect(AClient, FrameInsets(APPI));
end;

function TTyCustomTrackBar.MainOrigin: Integer;
var
  C: TRect;
begin
  C := ContentRectIn(Rect(0, 0, ClientWidth, ClientHeight), Font.PixelsPerInch);
  if FOrientation = toVertical then Result := C.Top else Result := C.Left;
end;

function TTyCustomTrackBar.MainLen: Integer;
var
  C: TRect;
begin
  C := ContentRectIn(Rect(0, 0, ClientWidth, ClientHeight), Font.PixelsPerInch);
  if FOrientation = toVertical then Result := C.Bottom - C.Top
  else Result := C.Right - C.Left;
  { 读数占掉的那一条不属于滑轨。收口在这里,ThumbRect 与 DragTo 都走它,
    于是"画在哪"和"点了算多少"不会各算各的。 }
  Dec(Result, FValueAreaPx);
  if Result < 1 then Result := 1;
end;

procedure TTyCustomTrackBar.SetShowValue(const AValue: Boolean);
begin
  if FShowValue = AValue then Exit;
  FShowValue := AValue;
  if not FShowValue then FValueAreaPx := 0;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetSelStart(const AValue: Integer);
begin
  if FSelStart = AValue then Exit;
  FSelStart := AValue;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetSelEnd(const AValue: Integer);
begin
  if FSelEnd = AValue then Exit;
  FSelEnd := AValue;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetShowSelRange(const AValue: Boolean);
begin
  if FShowSelRange = AValue then Exit;
  FShowSelRange := AValue;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetTickLabels(const AValue: Boolean);
begin
  if FTickLabels = AValue then Exit;
  FTickLabels := AValue;
  if not FTickLabels then FTickLabelPx := 0;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetOnFormatTickLabel(const AValue: TTyTrackTickLabelEvent);
begin
  FOnFormatTickLabel := AValue;
  if FTickLabels then Invalidate;
end;

procedure TTyCustomTrackBar.SetOnDrawThumb(const AValue: TTyTrackDrawThumbEvent);
begin
  FOnDrawThumb := AValue;
  Invalidate;   // the handler is what the thumb looks like
end;

procedure TTyCustomTrackBar.PaintThumb(APainter: TTyPainter; AIndex: Integer;
  const ARect: TRect; const AStyle: TTyStyleSet; AStates: TTyStateSet);
var
  dflt: Boolean;
begin
  dflt := True;
  if Assigned(FOnDrawThumb) then
    FOnDrawThumb(Self, APainter, AIndex, ARect, AStyle, AStates, dflt);
  if dflt then TyDrawTrackThumb(APainter, ARect, AStyle);
end;

function TTyCustomTrackBar.SelRangeSpan(APPI: Integer; out ALow, AHigh: Integer): Boolean;
var
  s, e, TW, MLen, a, b: Integer;
begin
  ALow := 0;
  AHigh := 0;
  Result := False;
  if not FShowSelRange or ((FSelStart = 0) and (FSelEnd = 0)) or (FMax <= FMin) then Exit;
  if FSelStart > FSelEnd then Exit;
  { Ends outside Min..Max land on Min / Max: TyTrackThumbOffset clamps, as it does for the thumb. }
  s := FSelStart;
  e := FSelEnd;
  TW := ThumbWAtPPI(APPI);
  MLen := MainLen;   // #236: the track inside the frame, the one the thumb rides
  { The thumb's CENTRE at each value: a selection from 20 to 60 runs under the thumb's middle at
    20 to its middle at 60, whichever way the axis is inverted. }
  a := TyTrackThumbOffset(MLen, TW, FMin, FMax, s, Inverted) + TW div 2;
  b := TyTrackThumbOffset(MLen, TW, FMin, FMax, e, Inverted) + TW div 2;
  if a <= b then begin ALow := a; AHigh := b; end
  else begin ALow := b; AHigh := a; end;
  Result := True;
end;

function TTyCustomTrackBar.ValueText: string;
begin
  Result := IntToStr(FPosition);
end;

function TTyCustomTrackBar.Inverted: Boolean;
begin
  { The axis' natural direction (horizontal = Min left, vertical = Max top), flipped by
    Reversed. Every geometry call -- thumb offset, drag, ticks -- reads this one
    function, so there is exactly one place that decides which way the values run. }
  Result := (FOrientation = toVertical) xor FReversed;
end;

procedure TTyCustomTrackBar.SetReversed(const AValue: Boolean);
begin
  if FReversed = AValue then Exit;
  FReversed := AValue;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetTickMarks(const AValue: TTyTrackTickMark);
begin
  if FTickMarks = AValue then Exit;
  FTickMarks := AValue;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetTickStyle(const AValue: TTyTrackTickStyle);
begin
  if FTickStyle = AValue then Exit;
  FTickStyle := AValue;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetTick(AValue: Integer);
var
  i: Integer;
begin
  if (AValue < FMin) or (AValue > FMax) then Exit;
  for i := 0 to High(FManualTicks) do
    if FManualTicks[i] = AValue then Exit;    // a tick placed twice is still one tick
  SetLength(FManualTicks, Length(FManualTicks) + 1);
  FManualTicks[High(FManualTicks)] := AValue;
  if FTickStyle = ttsManual then Invalidate;
end;

procedure TTyCustomTrackBar.ClearTicks;
begin
  if Length(FManualTicks) = 0 then Exit;
  SetLength(FManualTicks, 0);
  if FTickStyle = ttsManual then Invalidate;
end;

function TTyCustomTrackBar.TickCount: Integer;
begin
  Result := Length(FManualTicks);
end;

procedure TTyCustomTrackBar.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  ppi, thumbW, tickLen, cross: Integer;
  ins: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  { #237: a thumb that was given a thickness asks for that; one that was not still asks
    for the default thumb's length across, as it always did. }
  thumbW := MulDiv(StyleMetric('--track-thumb-thickness', 0), ppi, 96);
  if thumbW < 1 then thumbW := MulDiv(TyTrackThumbLength, ppi, 96);
  { The thumb spans the whole cross axis, so it sets the floor; the ticks are drawn
    against the far edge (4 device-independent px, the constant RenderTo scales) and
    would otherwise be painted straight over the thumb. }
  tickLen := MulDiv(4, ppi, 96);
  cross := thumbW + tickLen;
  { A readout needs its own room on top. Its height is measured at paint time and cached
    (FValueTextPx) for the same reason FValueAreaPx is: measuring text needs a painter.
    Before the first paint it is 0, so an AutoSize'd bar settles on its second layout --
    the same first-frame caveat MainLen already carries. }
  if FShowValue and (FValueTextPx > 0) then Inc(cross, FValueTextPx);
  { The tick labels' strip, on each side that has ticks; measured and cached at paint time
    like the readout, with the same first-frame caveat. }
  if FTickLabels and (FTickLabelPx > 0) then
    if FTickMarks = ttmBoth then Inc(cross, 2 * FTickLabelPx)
    else Inc(cross, FTickLabelPx);
  { #236: the frame on the two edges ACROSS the track -- the padding and the focus ring. It
    used to be the top and bottom padding whichever way the bar ran, and no ring at all. }
  ins := FrameInsets(ppi);
  if FOrientation = toVertical then Inc(cross, ins.Left + ins.Right)
  else Inc(cross, ins.Top + ins.Bottom);
  if cross < 1 then cross := 1;
  { CROSS AXIS ONLY: 0 means "no preference" to LCL, so the track keeps whatever length
    the form gave it and only the thickness follows the theme. }
  if FOrientation = toVertical then
  begin
    PreferredWidth := cross;
    PreferredHeight := 0;
  end
  else
  begin
    PreferredWidth := 0;
    PreferredHeight := cross;
  end;
end;

procedure TTyCustomTrackBar.EnsureTimer;
begin
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Enabled := False;
    FTimer.Interval := 16;  // ~60fps
    FTimer.OnTimer := @HandleTimer;
  end;
end;

procedure TTyCustomTrackBar.HandleTimer(Sender: TObject);
begin
  if AdvanceAnimation(FTimer.Interval) then
    Invalidate;
  if not FPosAnim.Running then
    FTimer.Enabled := False;
end;

function TTyCustomTrackBar.AdvanceAnimation(AMs: Integer): Boolean;
begin
  Result := FPosAnim.Advance(AMs);
end;

function TTyCustomTrackBar.DisplayPos: Single;
begin
  Result := TyLerpF(FAnimFrom, FAnimTo, FPosAnim.Eased);
end;

procedure TTyCustomTrackBar.SetPositionAnimating(AValue: Integer);
var
  Clamped: Integer;
begin
  Clamped := AValue;
  if Clamped < FMin then Clamped := FMin;
  if Clamped > FMax then Clamped := FMax;
  // Arm the ease from the currently displayed thumb position to the new target,
  // independent of handle state (test seam). FPosition still tracks the logical
  // value for Min/Max/value semantics.
  FAnimFrom := DisplayPos;
  FAnimTo := Clamped;
  FPosAnim.Progress := 0;
  FPosAnim.Target := 1;
  FPosition := Clamped;
  Invalidate;
end;

function TTyCustomTrackBar.ThumbRect: TRect;
var
  TW, Off: Integer;
  PPI: Integer;
begin
  PPI := Font.PixelsPerInch;
  TW := ThumbWAtPPI(PPI);
  Off := TyTrackThumbOffset(MainLen, TW, FMin, FMax, FPosition, Inverted);
  { The HIT rect spans the whole cross axis, which is deliberately more than the thumb now
    paints: RenderTo confines the visible thumb to the slider band so it clears the tick
    marks, but a pointer anywhere in the control's column should still grab it. A hit target
    larger than the mark is the forgiving direction, and it is what every platform slider
    does; shrinking this to the painted band would make the ticks a dead strip. }
  Inc(Off, MainOrigin);   // #236: the track starts inside the frame
  if FOrientation = toVertical then
    Result := Rect(0, Off, ClientWidth, Off + TW)
  else
    Result := Rect(Off, 0, Off + TW, ClientHeight);
end;

procedure TTyCustomTrackBar.DragTo(APos: Integer);
var
  TW, Off: Integer;
  PPI: Integer;
begin
  PPI := Font.PixelsPerInch;
  TW := ThumbWAtPPI(PPI);
  Off := (APos - MainOrigin) - TW div 2;
  Position := TyTrackPosFromOffset(MainLen, TW, FMin, FMax, Off, Inverted);
end;

procedure TTyCustomTrackBar.SetMin(const AValue: Integer);
begin
  if FMin = AValue then Exit;
  FMin := AValue;
  if FPosition < FMin then FPosition := FMin;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetMax(const AValue: Integer);
begin
  if FMax = AValue then Exit;
  FMax := AValue;
  if FPosition > FMax then FPosition := FMax;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetPosition(const AValue: Integer);
var
  Clamped: Integer;
begin
  Clamped := AValue;
  if Clamped < FMin then Clamped := FMin;
  if Clamped > FMax then Clamped := FMax;
  if FPosition = Clamped then Exit;
  // Decide how the PAINTED thumb reaches the new value:
  if FDragging then
  begin
    // Live drag: the thumb must track the mouse, so snap instantly.
    FAnimFrom := Clamped;
    FAnimTo := Clamped;
    FPosAnim.SetTargetImmediate(1);
  end
  else if FAnimEnabled and HandleAllocated then
  begin
    // Programmatic change with a window: ease the thumb from where it is now to
    // the new value. (Headless render tests have no handle -> they snap below.)
    FAnimFrom := DisplayPos;
    FAnimTo := Clamped;
    FPosAnim.Progress := 0;
    FPosAnim.Target := 1;
    EnsureTimer;
    FTimer.Enabled := True;
  end
  else
  begin
    // Headless (no handle) or animations off: snap so DisplayPos == new
    // immediately, keeping the existing exact-pixel trackbar tests green.
    FAnimFrom := Clamped;
    FAnimTo := Clamped;
    FPosAnim.SetTargetImmediate(1);
  end;
  FPosition := Clamped;
  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTyCustomTrackBar.SetOrientation(const AValue: TTyTrackOrientation);
var
  w, h: Integer;
begin
  if FOrientation = AValue then Exit;
  FOrientation := AValue;
  { Swap the axis with the orientation, as LCL does. Without it, switching a 200x30 bar to
    vertical left a bar 200 wide and 30 tall drawing a vertical track inside it -- a
    horizontal box containing a vertical control, which every caller then had to fix by
    hand. Not during streaming: the .lfm carries explicit bounds and they must win. }
  if not (csLoading in ComponentState) then
  begin
    w := Width; h := Height;
    if ((AValue = toVertical) and (w > h)) or ((AValue = toHorizontal) and (h > w)) then
      SetBounds(Left, Top, h, w);
  end;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetFrequency(const AValue: Integer);
var
  Clamped: Integer;
begin
  if AValue < 0 then Clamped := 0 else Clamped := AValue;
  if FFrequency = Clamped then Exit;
  FFrequency := Clamped;
  Invalidate;
end;

procedure TTyCustomTrackBar.SetLineSize(const AValue: Integer);
begin
  if AValue < 1 then
    FLineSize := 1
  else
    FLineSize := AValue;
end;

procedure TTyCustomTrackBar.SetPageSize(const AValue: Integer);
begin
  if AValue < 1 then
    FPageSize := 1
  else
    FPageSize := AValue;
end;

procedure TTyCustomTrackBar.KeyDown(var Key: Word; Shift: TShiftState);
var
  DecKey, IncKey, DecKey2, IncKey2: Word;
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  if FOrientation = toVertical then
  begin
    DecKey := VK_DOWN;
    IncKey := VK_UP;   // up increases (top=max)
  end
  else
  begin
    DecKey := VK_LEFT;
    IncKey := VK_RIGHT;
  end;
  { #180: the arrows across the bar move it too -- up and right are more, as Up is on the
    vertical bar -- rather than going on to the form and taking the focus away. }
  if FOrientation = toVertical then
  begin
    DecKey2 := VK_LEFT;
    IncKey2 := VK_RIGHT;
  end
  else
  begin
    DecKey2 := VK_DOWN;
    IncKey2 := VK_UP;
  end;
  if Key = IncKey2 then Key := IncKey
  else if Key = DecKey2 then Key := DecKey;
  { #182: on a Reversed bar each key moves the thumb the same way on screen as here, so it
    changes Position the other way (TyTrackInputStep); Home / End go to the end of the screen
    they go to here. }
  if Key = IncKey then
  begin
    Position := FPosition + TyTrackInputStep(FLineSize, FReversed);
    Key := 0;
  end
  else if Key = DecKey then
  begin
    Position := FPosition + TyTrackInputStep(-FLineSize, FReversed);
    Key := 0;
  end
  else
    case Key of
      VK_PRIOR:   // PageUp increases
        begin
          Position := FPosition + TyTrackInputStep(FPageSize, FReversed);
          Key := 0;
        end;
      VK_NEXT:
        begin
          Position := FPosition + TyTrackInputStep(-FPageSize, FReversed);
          Key := 0;
        end;
      VK_HOME:
        begin
          if TyTrackInputStep(-1, FReversed) < 0 then Position := FMin else Position := FMax;
          Key := 0;
        end;
      VK_END:
        begin
          if TyTrackInputStep(1, FReversed) > 0 then Position := FMax else Position := FMin;
          Key := 0;
        end;
    end;
end;

procedure TTyCustomTrackBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if not IsEnabled then Exit;
  inherited MouseDown(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FDragging := True;
    if FOrientation = toVertical then DragTo(Y) else DragTo(X);
    UpdatePositionTip;
    Invalidate;
  end;
end;

function TTyCustomTrackBar.PositionToolTipText(AValue: Integer): string;
begin
  Result := TyTrackTipText(FPositionToolTipFormat, AValue);
  if Assigned(FOnFormatPositionToolTip) then FOnFormatPositionToolTip(Self, AValue, Result);
end;

procedure TTyCustomTrackBar.UpdatePositionTip;
begin
  if FDragging and (FPositionToolTip <> tptNone) then
    ShowPositionTip(PositionToolTipText(FPosition), ThumbRect)
  else
    HidePositionTip;
end;

procedure TTyCustomTrackBar.ShowPositionTip(const AText: string; const AThumb: TRect);
begin
  TyShowTrackTip(Self, FTipWnd, AText, AThumb, FPositionToolTip,
    MulDiv(StyleMetric('--track-tip-gap', TyTrackTipGapDefault), Font.PixelsPerInch, 96));
end;

procedure TTyCustomTrackBar.HidePositionTip;
begin
  TyHideTrackTip(FTipWnd);
end;

procedure TTyCustomTrackBar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  HoverRect: TRect;
  WasHover: Boolean;
begin
  if not IsEnabled then Exit;
  inherited MouseMove(Shift, X, Y);
  { #147: no button held -- the button-up went elsewhere (see CaptureChanged). }
  if FDragging and not (ssLeft in Shift) then EndDragLost;
  if FDragging then
  begin
    if FOrientation = toVertical then DragTo(Y) else DragTo(X);
    UpdatePositionTip;
    Invalidate;
  end
  else
  begin
    HoverRect := ThumbRect;
    WasHover := FThumbHover;
    FThumbHover := (X >= HoverRect.Left) and (X < HoverRect.Right)
               and (Y >= HoverRect.Top) and (Y < HoverRect.Bottom);
    if FThumbHover <> WasHover then
      Invalidate;
  end;
end;

procedure TTyCustomTrackBar.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    FDragging := False;
    UpdatePositionTip;   // the drag is over: the tip goes
    Invalidate;
  end;
end;

procedure TTyCustomTrackBar.CaptureChanged;
begin
  inherited CaptureChanged;
  { #147: the capture taken away mid-drag -- a modal dialog opened from OnChange, a switch to
    another window, another control taking it: the button-up goes elsewhere, so the drag ends
    here. LCL lets go of the capture just before MouseUp too, which ends a drag the same way. }
  if FDragging then EndDragLost;
end;

procedure TTyCustomTrackBar.EndDragLost;
begin
  FDragging := False;
  UpdatePositionTip;
  Invalidate;
end;

procedure TTyCustomTrackBar.MouseLeave;
begin
  inherited MouseLeave;
  FThumbHover := False;
  // FDragging is NOT cleared here: drag ends on MouseUp only, so dragging
  // outside the control bounds and back stays consistent.
  Invalidate;
end;

function TTyCustomTrackBar.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  // Let the published OnMouseWheel/Up/Down events fire first; if a handler marks
  // the wheel handled, honor that and do not step.
  Result := inherited DoMouseWheel(Shift, WheelDelta, MousePos);
  if Result then Exit;
  if not IsEnabled then Exit;
  // Convention: match the native LCL TTrackBar slider -> wheel-up
  // (WheelDelta > 0) INCREASES Position by LineSize; wheel-down decreases it.
  // #182: on a Reversed bar the thumb moves the same way on screen, so the other way in value.
  Position := Position + TyTrackInputStep(Sign(WheelDelta) * FLineSize, FReversed);
  Result := True;
end;

procedure TTyCustomTrackBar.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, ThumbS, GrooveS, SelS: TTyStyleSet;
  R, C, SlideR, GrooveR, ThumbR, SelR: TRect;
  SelLo, SelHi: Integer;
  ThumbStates: TTyStateSet;
  TW, MLen, Off, ThumbTh, ThumbRad: Integer;
  Ticks: TTyTrackTicks;
  Band, GrooveTh: Integer;
  vs, vw: TSize;
begin
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    DrawFrame(P, R, S);
    { #236. Everything below is laid out in C, the client rect less what the frame keeps.
      It used to be R: the groove ran through the focus ring, the thumb and the ticks sat on
      it, the value touched it, and the style's padding moved nothing. }
    C := ContentRectIn(R, APPI);

    // Compute thumb geometry using APPI for pixel-exact rendering.
    // Horizontal goes through the non-inverted branch of TyTrackThumbOffset,
    // which equals the legacy formula exactly (pixel regression).
    TW := ThumbWAtPPI(APPI);
    { 读数条:先量出它要多宽(按 Min/Max 里更宽的那个算,免得拖动时滑轨长度
      跟着位数变来变去、滑块自己抖),再把滑轨缩短同样多。 }
    if FShowValue then
    begin
      vs := P.MeasureText(IntToStr(FMin), S.FontName, ResolveFontSize(S), S.FontWeight);
      vw := P.MeasureText(IntToStr(FMax), S.FontName, ResolveFontSize(S), S.FontWeight);
      if vs.cx > vw.cx then vw := vs;
      FValueTextPx := vw.cy;    // cached for CalculatePreferredSize
      if FOrientation = toVertical then
        FValueAreaPx := vw.cy + MulDiv(4, APPI, 96)
      else
        FValueAreaPx := vw.cx + MulDiv(8, APPI, 96);
    end
    else
    begin
      FValueAreaPx := 0;
      FValueTextPx := 0;
    end;

    if FOrientation = toVertical then
      MLen := (C.Bottom - C.Top) - FValueAreaPx
    else
      MLen := (C.Right - C.Left) - FValueAreaPx;
    if MLen < 1 then MLen := 1;

    { THE TICK BAND. Ticks are drawn flush against the control's outer edge on whichever side
      TickMarks names; reserve that strip so the groove and the thumb sit BESIDE the marks
      instead of under them. Before this the slider spanned the whole cross axis and the ticks
      were painted into the same pixels -- the reported "the ruler covers the slider". The tick
      labels, when on, take a further strip outside the ticks. }
    Ticks := Default(TTyTrackTicks);
    Ticks.Orientation := FOrientation;
    Ticks.TickMarks := FTickMarks;
    Ticks.TickStyle := FTickStyle;
    Ticks.Frequency := FFrequency;
    Ticks.Manual := FManualTicks;
    Ticks.Min := FMin;
    Ticks.Max := FMax;
    Ticks.Invert := Inverted;
    Ticks.MainLen := MLen;
    Ticks.ThumbLen := TW;
    Ticks.Labels := FTickLabels;
    Ticks.FontName := S.FontName;
    Ticks.FontSize := ResolveFontSize(S);
    Ticks.FontWeight := S.FontWeight;
    Ticks.Color := S.TextColor;
    Ticks.Sender := Self;
    Ticks.OnFormatLabel := FOnFormatTickLabel;
    TyLayoutTrackTicks(P, Ticks);
    FTickLabelPx := Ticks.LabelBand;    // cached for CalculatePreferredSize
    Band := Ticks.TickBand + Ticks.LabelBand;
    { A control too short to hold both bands keeps the slider rather than inverting it. }
    SlideR := TyTrackSlideRect(C, FOrientation, FTickMarks, Band, FValueAreaPx);

    { THE GROOVE. Its own theme key, because the recess is a part of the control and not the
      control: TyTrackBar itself now declares no background and inherits the parent surface. }
    GrooveS := ActiveController.Model.ResolveStyle('TyTrackGroove', '', []);
    GrooveTh := TyTrackGrooveThickness(P, ActiveController);
    GrooveR := TyTrackGrooveRect(SlideR, FOrientation, MLen, GrooveTh);
    TyFillSubElement(P, GrooveR, GrooveS, TyUniformCorners(GrooveS.BorderRadius));
    { THE SELECTION RANGE (LCL SelStart/SelEnd): the groove filled between the two values, under
      the thumb. Its own theme key, so a skin can colour it apart from the thumb. }
    if SelRangeSpan(APPI, SelLo, SelHi) and (SelHi > SelLo) then
    begin
      SelS := ActiveController.Model.ResolveStyle('TyTrackSelection', '', []);
      if tpBackground in SelS.Present then
      begin
        if FOrientation = toVertical then
          SelR := Rect(GrooveR.Left, SlideR.Top + SelLo, GrooveR.Right, SlideR.Top + SelHi)
        else
          SelR := Rect(SlideR.Left + SelLo, GrooveR.Top, SlideR.Left + SelHi, GrooveR.Bottom);
        P.FillBackground(SelR, SelS.Background, SelS.BorderRadius);
      end;
    end;
    // The PAINTED thumb uses the displayed (possibly mid-animation) position; at
    // rest DisplayPos == FPosition so headless renders are pixel-identical. The
    // hover hit-test (ThumbRect), DragTo, hit math and keyboard keep using
    // FPosition for exact value semantics.
    Off := TyTrackThumbOffset(MLen, TW, FMin, FMax, Round(DisplayPos), Inverted);
    { The thumb rides the SLIDER band -- taller than the groove, clear of the ticks. }
    if FOrientation = toVertical then
      ThumbR := Rect(SlideR.Left, SlideR.Top + Off, SlideR.Right, SlideR.Top + Off + TW)
    else
      ThumbR := Rect(SlideR.Left + Off, SlideR.Top, SlideR.Left + Off + TW, SlideR.Bottom);

    // Resolve thumb style with hover/drag states
    ThumbStates := [];
    if FDragging then
      Include(ThumbStates, tysActive)
    else if FThumbHover then
      Include(ThumbStates, tysHover)
    else
      Include(ThumbStates, tysNormal);
    { The bar has the keyboard: a theme can mark the thumb the keys move (TyTrackThumb:focus),
      as on the multi-thumb bars. Without such a rule the thumb looks as it always did. }
    if Focused then Include(ThumbStates, tysFocused);
    ThumbS := ActiveController.Model.ResolveStyle('TyTrackThumb', '', ThumbStates);

    { #237. The thumb's size across the track and its corners, from this bar's tokens. No
      thickness given: it fills the slider band, as it always did. One given: that, centred
      on the groove and never more than the band. }
    ThumbTh := P.Scale(StyleMetric('--track-thumb-thickness', 0));
    TyTrackFitThumbAcross(SlideR, FOrientation, ThumbTh, ThumbR);
    ThumbRad := StyleMetric('--track-thumb-radius', -1);
    if ThumbRad >= 0 then ThumbS.BorderRadius := ThumbRad;
    PaintThumb(P, 0, ThumbR, ThumbS, ThumbStates);

    { Tick marks and their labels. Which VALUES get one is TickStyle's call (auto = every
      Frequency units, manual = only the hand-placed ones); which SIDE they are drawn on is
      TickMarks'. Theme-driven colour (S.TextColor) either way. }
    TyDrawTrackTicks(P, C, Ticks);

    { 读数。画在滑轨让出来的那一条里,颜色/字体全走本体样式,不硬编码。 }
    if FShowValue and (FValueAreaPx > 0) then
    begin
      { #236: in the content rect, and with two px after the number -- flush against the
        edge it touched the ring. The strip is the widest value plus eight, so the number
        still stands clear of the track. }
      if FOrientation = toVertical then
        P.DrawText(Rect(C.Left, C.Bottom - FValueAreaPx, C.Right, C.Bottom),
          ValueText, S.FontName, ResolveFontSize(S), S.FontWeight, S.TextColor,
          taCenter, tlCenter, False)
      else
        P.DrawText(Rect(C.Right - FValueAreaPx, C.Top, C.Right - P.Scale(2), C.Bottom),
          ValueText, S.FontName, ResolveFontSize(S), S.FontWeight, S.TextColor,
          taRightJustify, tlCenter, False);
    end;

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomTrackBar.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
