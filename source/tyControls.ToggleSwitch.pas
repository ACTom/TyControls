unit tyControls.ToggleSwitch;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, ExtCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller, tyControls.Animation,
  tyControls.Accel;

{ Pure knob-X geometry (device pixels). Progress is clamped to [0,1]:
    OffX = AMarginDev (knob at left margin)
    OnX  = ATrackWidthDev - AMarginDev - AKnobSideDev (knob at right margin)
  Result interpolates OffX..OnX by AProgress via TyLerpI. }
function TyToggleKnobX(ATrackWidthDev, AMarginDev, AKnobSideDev: Integer;
  AProgress: Single): Integer;

const
  { #424: the theme key of the state text (StateCaptions) beside a switch. }
  TyToggleSwitchStateKey = 'TyToggleSwitchState';

type
  TTyCustomToggleSwitch = class;

  { #424: the two texts a switch shows beside itself while ShowStateCaption is on -- VCL's
    TToggleSwitchStateCaptions. Their defaults are the resourcestrings rsTyToggleSwitchOn /
    rsTyToggleSwitchOff ('On' / 'Off', translated with the rest of the library), and a text is
    only written to the form when it differs from that default -- so a form made in one language
    shows the other language's words. }
  TTyToggleSwitchStateCaptions = class(TPersistent)
  private
    FOwner: TTyCustomToggleSwitch;
    FCaptionOn: string;
    FCaptionOff: string;
    procedure SetCaptionOn(const AValue: string);
    procedure SetCaptionOff(const AValue: string);
    function IsCaptionOnStored: Boolean;
    function IsCaptionOffStored: Boolean;
  protected
    function GetOwner: TPersistent; override;
  public
    constructor Create(AOwner: TTyCustomToggleSwitch);
    procedure Assign(Source: TPersistent); override;
  published
    property CaptionOn: string read FCaptionOn write SetCaptionOn stored IsCaptionOnStored;
    property CaptionOff: string read FCaptionOff write SetCaptionOff stored IsCaptionOffStored;
  end;

  TTyCustomToggleSwitch = class(TTyCustomControl, ITyActionCheckable)
  private
    FSpaceDown: Boolean;   // Space held down on it; it toggles on the key-up (#151)
    FChecked: Boolean;
    FOnChange: TNotifyEvent;
    FKnobAnim: TTyAnimator;
    FAnimationsEnabled: Boolean;
    FTimer: TTimer;
    FRefitting: Boolean;   // guards the AutoSize re-fit in Invalidate against re-entry
    FStateCaptions: TTyToggleSwitchStateCaptions;
    FShowStateCaption: Boolean;
    FAlignment: TLeftRight;
    FReadOnly: Boolean;
    procedure SetChecked(const AValue: Boolean);
    procedure EnsureTimer;
    procedure HandleTimer(Sender: TObject);
    function GetKnobAnimProgress: Single;
    procedure SetStateCaptions(AValue: TTyToggleSwitchStateCaptions);
    procedure SetShowStateCaption(AValue: Boolean);
    procedure SetAlignment(AValue: TLeftRight);
  protected
    { #424: the style the state text is drawn with: TyToggleSwitchState in the switch's class and
      states (on = tysActive), with the switch's font and StyleOverride laid over it (PartStyle);
      what that rule leaves out -- the ink, a font -- is the switch's own, so a switch on the
      title bar keeps its title-bar ink without a rule of its own. Measure with what you draw. }
    function StateStyle: TTyStyleSet;
    { #424: the room the state text takes beside the switch, device px at APPI: AWidth the wider
      of the two texts, so the caption after it does not move when the switch flips, AHeight its
      line ('Ag'). Both 0 while ShowStateCaption is off. }
    procedure MeasureStateCaption(APPI: Integer; out AWidth, AHeight: Integer);
    { #424: the state text shown now -- CaptionOn or CaptionOff. }
    function StateText: string;
    { Every change of Checked -- a click, a key, Toggle, code -- ends here, AValue differing
      from Checked: the knob moves, then OnChange fires. A descendant that must ask before the
      switch flips, or act after it, overrides this (the data-aware switch writes its field). }
    procedure ChangeChecked(AValue: Boolean); virtual;
    function GetStyleTypeKey: string; override;
    function CurrentStates: TTyStateSet; override;
    { The size the caption actually needs, in DEVICE px at APPI. Measured with the SAME
      measurer the paint draws with (see the implementation), so what AutoSize reserves and
      what RenderTo puts on screen cannot drift. AHeight is the reference line height ('Ag'),
      returned for callers that want the caption's natural height — the switch itself never
      proposes one (see CalculatePreferredSize). }
    procedure MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
    { The width the switch needs: its pill zone plus — when there IS a caption — the gap and
      the measured caption, i.e. exactly the strip RenderTo hands to DrawText. Without this a
      switch keeps the width the .lfm gave it and a caption that outgrows it (a longer
      translation, a bigger theme font, another platform's default font) is simply cut off. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { Clamp the switch so it can never be smaller than the caption it must draw. A hand-set
      size and the theme's --control-height are REQUESTS; what is actually possible is decided
      by the font, and only the control knows it — on Linux/Qt6 the same 9pt CJK caption
      resolves a fallback face whose ink is taller than Windows', and DrawText draws with
      Clipping on and tlCenter, so a box shorter than the ink loses the BOTTOM of the text.
      Constraints, deliberately, and NOT CalculatePreferredSize's height: proposing a height
      makes the control negotiate with its parent, and that is what once bounced a TTyButton
      against a TTyToolBar's ButtonHeight until LCL aborted with "ChangeBounds loop detected".
      Constraints clamp inside SetBounds instead, with no negotiation.

      覆盖基类钩子:基类的 UpdateSizeConstraints 带守卫,LCL 跨屏 DPI 流程正在缩放同一份
      Constraints 时会挡住这里的重算(见 tyControls.Base.pas)。没有它,一次 100%->250%
      把系数应用了两遍,来回三趟宽度还会继续往上爬。 }
    procedure DoUpdateSizeConstraints; override;
    { #172: the caption is the control's own Caption -- a field of its own hid it, and an
      action's caption never showed. A new one re-fits AutoSize and the size floor. }
    procedure TextChanged; override;
    { #172: ITyActionCheckable -- an action's Checked and GroupIndex drive it. }
    function ActionCheckable: Boolean;
    function GetActionChecked: Boolean;
    procedure SetActionChecked(AValue: Boolean);
    function HasActionGroupIndex: Boolean;
    function GetActionGroupIndex: Integer;
    procedure SetActionGroupIndex(AValue: Integer);
    function GetActionLinkClass: TControlActionLinkClass; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { A theme switch reaches every control as a bare Invalidate, and the new theme's font
      changes the width the caption needs — so an AutoSize switch must re-fit here too. }
    procedure Invalidate; override;
    procedure Paint; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { #142: the caption's underlined letter toggles it, as a check box's does; '&' was drawn
      as is. }
    function DialogChar(var Message: TLMKey): Boolean; override;
    { The caption as drawn: '&' marks taken out. }
    function DisplayCaption: string;
    { #151: Space acts on its key-up, once -- held down, auto-repeat included, it
      acted on every key-down. The focus leaving with the key down cancels it. }
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    { #151: the second press of a quick double click is a click too, as on a native button;
      OnDblClick still fires. }
    procedure DblClick; override;
    // Steppable animation seam (no wall-clock): advance the knob slide by AMs
    // and return True iff the eased progress changed. Tests drive this directly
    // via an access subclass; the lazy TTimer drives it at runtime.
    function AdvanceAnimation(AMs: Integer): Boolean;
    // Arm the knob slide toward ATarget without snapping (Progress is left where
    // it is so AdvanceAnimation can interpolate). Test seam only — at runtime
    // the slide is driven by SetChecked + the lazy TTimer.
    procedure ArmKnobAnim(ATarget: Single);
    // Raw (un-eased) knob progress, 0..1. Exposed for deterministic tests.
    property KnobAnimProgress: Single read GetKnobAnimProgress;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Toggle;
    procedure Click; override;
    // On by default. When enabled and the control has a window handle, flipping
    // Checked animates the knob slide; with no handle (every render test) it
    // snaps, preserving the existing exact-pixel toggle tests.
    property AnimationsEnabled: Boolean read FAnimationsEnabled write FAnimationsEnabled default True;
    { The constructor turns this on (Space toggles a focused switch); declaring the default
      to match is what lets a host turn it OFF in the .lfm — against the inherited
      `default False` that value is dropped as "already the default". }
    property TabStop default True;
    // Optional text label drawn beside the switch -- to its RIGHT by default (Alignment).
    // Empty (the default) renders the bare switch unchanged.
    property Caption;
    { #424: VCL's StateCaptions -- the On / Off texts shown while ShowStateCaption is on. }
    property StateCaptions: TTyToggleSwitchStateCaptions read FStateCaptions write SetStateCaptions;
    { #424: show CaptionOn or CaptionOff right beside the switch, the Caption (if any) after it.
      The slot is as wide as the wider of the two, so nothing moves when the switch flips; the
      text is drawn as TyToggleSwitchState (tysActive while on). OFF by default -- VCL's is on,
      but a switch already on a form must not grow a text. }
    property ShowStateCaption: Boolean read FShowStateCaption write SetShowStateCaption default False;
    { #424: which side the texts are on -- VCL's (and the check box's) TLeftRight.
      taRightJustify (the default, as always): the switch at the left edge, the texts after it.
      taLeftJustify: the switch at the RIGHT edge, the state text beside it and the Caption from
      the left edge -- the settings-page row, 'Wi-Fi ........ On [switch]'. }
    property Alignment: TLeftRight read FAlignment write SetAlignment default taRightJustify;
    { #424: the user cannot flip it -- a click, Space and the accelerator do nothing (no
      OnChange, no OnClick) -- yet it looks as it always does, not disabled, and keeps the focus
      and the Tab order. Code still sets Checked and calls Toggle; an action still drives it.
      VCL: TToggleSwitch.ReadOnly. }
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  protected
    property Checked: Boolean read FChecked write SetChecked default False;
  end;

  { TTyToggleSwitch publishes TTyCustomToggleSwitch's properties; everything lives in TTyCustomToggleSwitch. }
  TTyToggleSwitch = class(TTyCustomToggleSwitch)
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
    { Off by default (a designed switch keeps the width the .lfm gave it). Switch it on and the
      control WIDENS to hug its pill plus its caption, so a caption that grows — a longer
      translation, a theme with a bigger or heavier font, a platform whose default font measures
      wider — lengthens the switch instead of being cut off. Height is left alone (see
      CalculatePreferredSize): it belongs to whoever lays out the row. }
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
    property Checked;
    property Caption;
    property OnChange;
    property Align;
    property Anchors;
    property StateCaptions;
    property ShowStateCaption;
    property Alignment;
    property ReadOnly;
  end;

implementation

uses
  tyControls.StrConsts;

{ TTyToggleSwitchStateCaptions }

constructor TTyToggleSwitchStateCaptions.Create(AOwner: TTyCustomToggleSwitch);
begin
  inherited Create;
  FOwner := AOwner;
  FCaptionOn := rsTyToggleSwitchOn;
  FCaptionOff := rsTyToggleSwitchOff;
end;

function TTyToggleSwitchStateCaptions.GetOwner: TPersistent;
begin
  Result := FOwner;
end;

procedure TTyToggleSwitchStateCaptions.Assign(Source: TPersistent);
begin
  if Source is TTyToggleSwitchStateCaptions then
  begin
    FCaptionOn := TTyToggleSwitchStateCaptions(Source).FCaptionOn;
    FCaptionOff := TTyToggleSwitchStateCaptions(Source).FCaptionOff;
    if FOwner <> nil then FOwner.Invalidate;
  end
  else
    inherited Assign(Source);
end;

procedure TTyToggleSwitchStateCaptions.SetCaptionOn(const AValue: string);
begin
  if FCaptionOn = AValue then Exit;
  FCaptionOn := AValue;
  { The slot is the wider text: AutoSize and the floor follow (the switch's Invalidate). }
  if FOwner <> nil then FOwner.Invalidate;
end;

procedure TTyToggleSwitchStateCaptions.SetCaptionOff(const AValue: string);
begin
  if FCaptionOff = AValue then Exit;
  FCaptionOff := AValue;
  if FOwner <> nil then FOwner.Invalidate;
end;

function TTyToggleSwitchStateCaptions.IsCaptionOnStored: Boolean;
begin
  Result := FCaptionOn <> rsTyToggleSwitchOn;
end;

function TTyToggleSwitchStateCaptions.IsCaptionOffStored: Boolean;
begin
  Result := FCaptionOff <> rsTyToggleSwitchOff;
end;

function TyToggleKnobX(ATrackWidthDev, AMarginDev, AKnobSideDev: Integer;
  AProgress: Single): Integer;
var
  OffX, OnX: Integer;
begin
  OffX := AMarginDev;
  OnX := ATrackWidthDev - AMarginDev - AKnobSideDev;
  if AProgress < 0 then AProgress := 0
  else if AProgress > 1 then AProgress := 1;
  Result := TyLerpI(OffX, OnX, AProgress);
end;

{ TTyCustomToggleSwitch }

constructor TTyCustomToggleSwitch.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { A switch dropped on a form starts bare, as it did with a caption of its own: the control's
    Caption would take its Name. }
  ControlStyle := ControlStyle - [csSetCaption];
  TabStop := True;
  FChecked := False;
  FAnimationsEnabled := True;
  // Knob slide animator: rest at 0 (off), ~120ms full traversal, decelerating.
  FKnobAnim.Progress := 0;
  FKnobAnim.Target := 0;
  FKnobAnim.DurationMs := 120;
  FKnobAnim.Easing := teEaseOutCubic;
  FStateCaptions := TTyToggleSwitchStateCaptions.Create(Self);
  FAlignment := taRightJustify;   // the texts to the right of the switch, as always
  Height := TyDensityHeight(ActiveController, 24);   { classic 24 / modern --control-height }
  Width := MulDiv(Height, 44, 24);                   { keep the 44:24 pill aspect at any density }
  TyAccelRegister(Self);   // repaint when Alt shows the underline
end;

destructor TTyCustomToggleSwitch.Destroy;
begin
  // FTimer is owned by Self (would be freed by DestroyComponents), but free it
  // explicitly first so the OnTimer callback can never fire mid-teardown.
  FreeAndNil(FTimer);
  TyAccelUnregister(Self);
  inherited Destroy;
  FreeAndNil(FStateCaptions);   // after inherited: a last Invalidate may still measure it
end;

procedure TTyCustomToggleSwitch.SetStateCaptions(AValue: TTyToggleSwitchStateCaptions);
begin
  FStateCaptions.Assign(AValue);
end;

procedure TTyCustomToggleSwitch.SetShowStateCaption(AValue: Boolean);
begin
  if FShowStateCaption = AValue then Exit;
  FShowStateCaption := AValue;
  Invalidate;   // a strip more or less: the floor and AutoSize follow (see Invalidate)
end;

procedure TTyCustomToggleSwitch.SetAlignment(AValue: TLeftRight);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Invalidate;   // the same parts, the other way round: no size changes
end;

function TTyCustomToggleSwitch.StateText: string;
begin
  if FChecked then
    Result := FStateCaptions.CaptionOn
  else
    Result := FStateCaptions.CaptionOff;
end;

function TTyCustomToggleSwitch.StateStyle: TTyStyleSet;
var
  S: TTyStyleSet;
begin
  S := CurrentStyle;
  Result := PartStyle(TyToggleSwitchStateKey, StyleClass, CurrentStates);
  if not (tpTextColor in Result.Present) then
  begin
    Result.TextColor := S.TextColor;
    Include(Result.Present, tpTextColor);
  end;
  if not (tpFontName in Result.Present) then Result.FontName := S.FontName;
  if not (tpFontSize in Result.Present) then Result.FontSize := S.FontSize;
  if not (tpFontWeight in Result.Present) then Result.FontWeight := S.FontWeight;
end;

procedure TTyCustomToggleSwitch.MeasureStateCaption(APPI: Integer; out AWidth, AHeight: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  fs, w: Integer;
begin
  AWidth := 0;
  AHeight := 0;
  if not FShowStateCaption or (FStateCaptions = nil) then Exit;
  S := StateStyle;
  P := TTyPainter.Create;
  try
    P.BeginPaint(nil, Rect(0, 0, 1, 1), APPI);   // measure only (see MeasureCaption)
    fs := ResolveFontSize(S);
    AHeight := P.MeasureText('Ag', S.FontName, fs, S.FontWeight).cy;
    if FStateCaptions.CaptionOn <> '' then
      AWidth := P.MeasureText(FStateCaptions.CaptionOn, S.FontName, fs, S.FontWeight).cx;
    if FStateCaptions.CaptionOff <> '' then
    begin
      w := P.MeasureText(FStateCaptions.CaptionOff, S.FontName, fs, S.FontWeight).cx;
      if w > AWidth then AWidth := w;
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

function TTyCustomToggleSwitch.DisplayCaption: string;
var
  mp: Integer;
begin
  TyParseMnemonic(Caption, Result, mp);
end;

function TTyCustomToggleSwitch.DialogChar(var Message: TLMKey): Boolean;
begin
  if IsEnabled and TyShownInForm(Self) and TyIsAccelKey(Message, Caption) then
  begin
    if CanFocus then SetFocus;
    Click;
    Exit(True);
  end;
  Result := inherited DialogChar(Message);
end;

function TTyCustomToggleSwitch.GetStyleTypeKey: string;
begin
  Result := 'TyToggleSwitch';
end;

function TTyCustomToggleSwitch.CurrentStates: TTyStateSet;
begin
  Result := inherited CurrentStates;
  if FChecked then
    Include(Result, tysActive);
end;

procedure TTyCustomToggleSwitch.SetChecked(const AValue: Boolean);
begin
  if FChecked <> AValue then ChangeChecked(AValue);
end;

procedure TTyCustomToggleSwitch.ChangeChecked(AValue: Boolean);
begin
  FChecked := AValue;
  FKnobAnim.Target := Ord(AValue);
  if FAnimationsEnabled and HandleAllocated then
  begin
    // Animate: keep the current raw progress and let the lazy TTimer step the
    // knob toward the new target. Only reachable with a real window handle.
    EnsureTimer;
    FTimer.Enabled := True;
  end
  else
    // Headless (no window handle) or animations off: snap so paint is correct
    // immediately. Because every render test runs handle-less, this keeps the
    // existing exact-pixel toggle tests green regardless of the default.
    FKnobAnim.SetTargetImmediate(Ord(AValue));
  Invalidate;
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTyCustomToggleSwitch.TextChanged;
begin
  inherited TextChanged;
  // 新标题要的宽度变了,所以 AutoSize 的开关必须重新贴合,地板也得跟着换。
  UpdateSizeConstraints;
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomToggleSwitch.Invalidate;
begin
  inherited Invalidate;
  { 换肤时每个控件收到的只是一个裸 Invalidate(TTyStyleController 向注册控件广播),而新主题
    带来的是另一套字体 —— 标题需要的宽度也就跟着变了。不在这里重新贴合,控件就会留着旧主题
    的宽度,标题被切掉;TTyButton / TTyBadge 出于同样的理由也在自己的 Invalidate 里重量。
    地板同理,而且和 AutoSize 无关:字体是主题给的,换主题就换了标题的墨迹。
    FRefitting 挡住重入:AdjustSize -> SetBounds -> Invalidate 会递归。}
  if not FRefitting and not (csDestroying in ComponentState) then
  begin
    FRefitting := True;
    try
      UpdateSizeConstraints;
      if AutoSize then
      begin
        InvalidatePreferredSize;
        AdjustSize;
      end;
    finally
      FRefitting := False;
    end;
  end;
end;

procedure TTyCustomToggleSwitch.MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
{ 用 TTyPainter 量,而不是 LCL canvas:标题是 P.DrawText 以 BGRA 字体度量画出来的,只有同一个
  度量器给出的宽度才等于这些字形真正占的位置。画布传 nil —— BeginPaint 只建内部位图,EndPaint
  见 canvas 为 nil 就不 blit、直接释放,所以在 paint 周期之外调用安全且不泄漏
  (TTySegmented / TTyBadge 用的是同一套写法)。 }
var
  P: TTyPainter;
  S: TTyStyleSet;
  fs: Integer;
  sz: TSize;
begin
  AWidth := 0;
  AHeight := 0;
  // 和 RenderTo 画标题时用的是同一份已解析样式(字体名/字号/字重都取自它)。
  S := CurrentStyle;
  P := TTyPainter.Create;
  try
    P.BeginPaint(nil, Rect(0, 0, 1, 1), APPI);   // 1x1:什么都不画,只量
    fs := ResolveFontSize(S);
    // 稳定的参考字形:空标题也给出一行的高度。
    sz := P.MeasureText('Ag', S.FontName, fs, S.FontWeight);
    AHeight := sz.cy;
    // 空标题时 RenderTo 一个字都不画,所以宽度是 0,不是某个占位字符串的宽度。
    if Caption <> '' then
      AWidth := P.MeasureText(DisplayCaption, S.FontName, fs, S.FontWeight).cx;
    P.EndPaint;   // nil canvas -> 不 blit,只释放度量位图
  finally
    P.Free;
  end;
  if AWidth < 0 then AWidth := 0;
  if AHeight < 1 then AHeight := 1;
end;

procedure TTyCustomToggleSwitch.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  ppi, devH, switchW, tw, th, sw, sh: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  { 开关区的宽度完全由高度推出(44:24 的药丸比例)—— RenderTo 里 SwitchW 的同一条式子。
    这个控件是无边框的窗口化控件,Paint 把 ClientRect 交给 RenderTo,所以那里的 DevH 就是
    这里的 Height。宽度依赖高度、高度不依赖宽度,所以两者之间不会来回弹。 }
  devH := Height;
  if devH < 1 then devH := 1;
  switchW := MulDiv(devH, 44, 24);
  MeasureCaption(ppi, tw, th);
  PreferredWidth := switchW;
  { 有标题时,RenderTo 把标题画进 [开关区右缘 + TyCheckBoxGap, 客户区右缘],左对齐并裁剪到
    这个矩形 —— 少算一个像素就是吃掉标题最后一个字。所以这里必须把间隙和标题都算进来。
    (TyToggleSwitch 的绘制路径不使用 padding 令牌 —— 主题也没给它 —— 所以预留里也没有
    padding:预留必须等于绘制,多算和少算一样是撒谎。) }
  if Caption <> '' then
    Inc(PreferredWidth, MulDiv(TyCheckBoxGap, ppi, 96) + tw);
  { #424: the state text's slot (the wider of the two texts) and its gap, either side. }
  if FShowStateCaption then
  begin
    MeasureStateCaption(ppi, sw, sh);
    Inc(PreferredWidth, MulDiv(TyCheckBoxGap, ppi, 96) + sw);
  end;
  if PreferredWidth < 1 then PreferredWidth := 1;
  { 只管宽度 —— 0 是 LCL 的"这个轴上没有意见",高度就留给排版方。开关同时提议高度,就会和
    任何钉死高度的容器打架(TTyToolBar 把每个子控件都压到 ButtonHeight),两边来回弹到 LCL
    以 "TControl.ChangeBounds loop detected" 中止。想要标题自然高度的调用方可以自己读
    MeasureCaption。 }
  PreferredHeight := 0;
end;

procedure TTyCustomToggleSwitch.DoUpdateSizeConstraints;
var
  ppi, tw, th, prefW, prefH, sw, sh: Integer;
begin
  if csDestroying in ComponentState then Exit;
  if (Caption = '') and not FShowStateCaption then
  begin
    { 没有标题就没有会被裁掉的墨迹:药丸是照客户区画的(RenderTo 里 R = FullR),给多大画
      多大,滑块也是从高度推的 —— 一个 20x14 的裸开关画出来仍然是一个完整的小开关,没有
      任何东西"放不下"。所以这里不设地板,裸开关的尺寸完全还是宿主说了算(把它钉在 44x24
      上等于凭空多出一条谁也没要求过的规矩)。 }
    Constraints.MinWidth := 0;
    Constraints.MinHeight := 0;
    Exit;
  end;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  { 宽度直接问 CalculatePreferredSize:那已经是 RenderTo 的排布(开关区 | gap | 标题),
    再抄一遍式子就是给"预留的"和"画出来的"留下走偏的机会。窄下去先被压扁的是标题那一段
    (RenderTo 会把开关区钳在客户区里,剩下给标题的宽度就没了)。 }
  prefW := 0;
  prefH := 0;
  CalculatePreferredSize(prefW, prefH, True);
  MeasureCaption(ppi, tw, th);
  Constraints.MinWidth := prefW;
  { 高度就是标题的墨迹本身:这条绘制路径不用 padding 令牌(主题也没给它),而药丸和滑块
    都是按高度推出来的 —— 只有标题的墨迹是字体定死的、不会跟着盒子缩。
    #424: the state text's line too, which a theme may give a font of its own. }
  MeasureStateCaption(ppi, sw, sh);
  if sh > th then th := sh;
  Constraints.MinHeight := th;
end;

procedure TTyCustomToggleSwitch.EnsureTimer;
begin
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Enabled := False;
    FTimer.Interval := 16;  // ~60fps
    FTimer.OnTimer := @HandleTimer;
  end;
end;

procedure TTyCustomToggleSwitch.HandleTimer(Sender: TObject);
begin
  if AdvanceAnimation(FTimer.Interval) then
    Invalidate;
  if not FKnobAnim.Running then
    FTimer.Enabled := False;
end;

function TTyCustomToggleSwitch.AdvanceAnimation(AMs: Integer): Boolean;
begin
  Result := FKnobAnim.Advance(AMs);
end;

procedure TTyCustomToggleSwitch.ArmKnobAnim(ATarget: Single);
begin
  FKnobAnim.Target := ATarget;
end;

function TTyCustomToggleSwitch.GetKnobAnimProgress: Single;
begin
  Result := FKnobAnim.Progress;
end;

procedure TTyCustomToggleSwitch.Toggle;
begin
  SetChecked(not FChecked);
end;

procedure TTyCustomToggleSwitch.Click;
begin
  if not IsEnabled then Exit;
  { #424: read-only, the user's click -- the mouse, Space's key-up, the accelerator, all of
    which come here -- changes nothing and so reports nothing, as the data-aware switch refuses
    a flip its dataset will not take. }
  if FReadOnly then Exit;
  Toggle;
  inherited Click;
end;

procedure TTyCustomToggleSwitch.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  { #144: Space only. Enter goes on to the form's default button, as a native check box lets
    it; it toggled the switch and was swallowed. #424: read-only, Space is not armed (and is
    left to go on, as any key the switch does not use). }
  if (Key = VK_SPACE) and not FReadOnly then
  begin
    FSpaceDown := True;   // the key-up toggles
    Key := 0;
  end;
end;

procedure TTyCustomToggleSwitch.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key = VK_SPACE) and FSpaceDown then
  begin
    FSpaceDown := False;
    Key := 0;
    Click;   // toggles and fires OnClick, as a click and the check box's Space do
  end;
end;

procedure TTyCustomToggleSwitch.DoExit;
begin
  FSpaceDown := False;
  inherited DoExit;
end;

procedure TTyCustomToggleSwitch.DblClick;
begin
  { LCL does not mark a double click's press csClicked, so its button-up clicked nothing and
    the second of two quick clicks was lost. Marked here, the button-up clicks as the first
    one's did -- inside the control only. }
  ControlState := ControlState + [csClicked];
  inherited DblClick;
end;

procedure TTyCustomToggleSwitch.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, TrackS, KnobStyle: TTyStyleSet;
  R, FullR, CaptionRect: TRect;
  TrackRadius: Integer;
  DevH, Margin, KnobSide, KnobLogical, KnobX, KnobRadiusLogical: Integer;
  SwitchW, Gap, stateW, stateH: Integer;
  KnobRect, StripR, StateR: TRect;
  KnobFill: TTyFill;
  StS: TTyStyleSet;
  dispCap: string;
  mp: Integer;
  hasText: Boolean;
begin
  P := TTyPainter.Create;
  try
    // FullR = the whole client; R = the SWITCH zone. With no caption the switch
    // fills the client (R = FullR) so existing exact-pixel toggle tests are
    // unchanged. With a caption, the switch is constrained to a fixed-width zone
    // on the LEFT (its natural 44:24 aspect relative to the device height) and
    // the caption is drawn to the right of it.
    FullR := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    R := FullR;
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;

    // This is a WINDOWED control (unlike TTyLabel, a graphic control that draws straight over the
    // parent's painted surface). The track + caption cover only part of the client, so fill the
    // WHOLE background with the parent's themed surface first -- otherwise the uncovered strips
    // (around the pill, behind the caption) show the raw parent LCL Color (e.g. the OS grey on a
    // title bar). Solid + image themes both handled here.
    TyFillParentBg(Self, P, FullR, S);

    DevH := R.Bottom - R.Top;
    { #424: the state text counts as text too -- with either, the switch keeps its own zone. }
    hasText := (Caption <> '') or FShowStateCaption;
    if hasText then
    begin
      // Natural switch width keeps the default 44:24 aspect (→ exactly 44 dev-px
      // at the 24px default height), purely height-derived so it is theme-safe.
      SwitchW := MulDiv(DevH, 44, 24);
      if SwitchW > (FullR.Right - FullR.Left) then
        SwitchW := FullR.Right - FullR.Left;
      { #424: Alignment = taLeftJustify puts the texts on the left, so the switch goes to the
        right edge; the default keeps it at the left edge, where it always was. }
      if FAlignment = taLeftJustify then
        R.Left := R.Right - SwitchW
      else
        R.Right := R.Left + SwitchW;
    end;

    // Build a track style with a pill border-radius.
    // If the theme supplies a BorderRadius, use it; otherwise half the device height.
    // "Supplies" is the declaration, not the value: a skin that writes 0 (classic, where
    // nothing is round) means a square track. Testing the value made 0 read as "unset", so
    // the track stayed a pill around a knob the same token had made square.
    TrackS := S;
    if not (tpBorderRadius in TrackS.Present) then
    begin
      // Compute logical radius so that Scale() → device half-height
      TrackRadius := MulDiv(DevH, 96, APPI) div 2;
      TrackS.BorderRadius := TrackRadius;
    end;
    DrawFrame(P, R, TrackS);

    // Knob geometry (device pixels)
    Margin := P.Scale(3);
    KnobSide := DevH - 2 * Margin;
    if KnobSide < 1 then KnobSide := 1;

    // Pure geometry seam: Progress = eased knob-animator position. With
    // animations off (the headless/test default) SetChecked snaps the animator,
    // so this equals Ord(FChecked) and the knob lands exactly on Off/On.
    KnobX := TyToggleKnobX(R.Right - R.Left, Margin, KnobSide, FKnobAnim.Eased);

    KnobRect := Rect(KnobX, Margin, KnobX + KnobSide, Margin + KnobSide);
    { The knob rides the switch zone: from its left edge, which is 0 unless the zone is at the
      right (#424). }
    OffsetRect(KnobRect, R.Left, 0);

    // Knob is its own sub-element typeKey (TyToggleKnob): both its fill color and
    // its border-radius come from there, not the parent's TextColor/BorderRadius.
    KnobStyle := ActiveController.Model.ResolveStyle('TyToggleKnob', '', []);

    // Logical knob values for FillBackground (which calls Scale internally).
    // Cap the token (TyToggleKnob.BorderRadius, logical) against the knob's logical
    // half-side; both are logical so Min is unit-safe. Default TyToggleKnob
    // border-radius:12px with a 44x24 toggle → KnobLogical div 2 = 9 →
    // Min(12,9)=9 → circle unchanged.
    KnobLogical := MulDiv(KnobSide, 96, APPI);
    KnobRadiusLogical := TyClampRadius(KnobStyle.BorderRadius, KnobLogical div 2);

    // Knob fill: solid TyToggleKnob.background (white in the default theme).
    KnobFill := Default(TTyFill);
    KnobFill.Kind := tfkSolid;
    KnobFill.Color := KnobStyle.Background.Color;

    { Through TyFillSubElement, so a skin can give the knob an edge (classic's raised one);
      a knob style with no border is only filled, as before. }
    KnobStyle.Background := KnobFill;
    Include(KnobStyle.Present, tpBackground);
    TyFillSubElement(P, KnobRect, KnobStyle, TyUniformCorners(KnobRadiusLogical));

    // Caption: drawn to the RIGHT of the switch zone (LEFT with Alignment = taLeftJustify),
    // vertically centred, using the same style tokens captioned controls use
    // (font/size/weight/text-color).
    if hasText then
    begin
      // The caption strip sits OUTSIDE the narrowed track rect, so DrawFrame never
      // composited a backdrop there. On an image theme fill it with the form's photo
      // (no-op off-image/headless) so it is not a solid gap beside the switch.
      if FAlignment = taLeftJustify then
        StripR := Rect(FullR.Left, FullR.Top, R.Left, FullR.Bottom)
      else
        StripR := Rect(R.Right, FullR.Top, FullR.Right, FullR.Bottom);
      FillSharpBackdrop(P, StripR);
      Gap := P.Scale(TyCheckBoxGap);
      if FAlignment = taLeftJustify then
        CaptionRect := Rect(FullR.Left, FullR.Top, R.Left - Gap, FullR.Bottom)
      else
        CaptionRect := Rect(R.Right + Gap, FullR.Top, FullR.Right, FullR.Bottom);
      if FShowStateCaption then
      begin
        { #424: the state text right beside the switch, in a slot as wide as the wider of the
          two texts and hugging the switch; the caption takes what is left beyond it. }
        StS := StateStyle;
        MeasureStateCaption(APPI, stateW, stateH);
        if FAlignment = taLeftJustify then
        begin
          StateR := Rect(CaptionRect.Right - stateW, CaptionRect.Top, CaptionRect.Right,
            CaptionRect.Bottom);
          if StateR.Left < CaptionRect.Left then StateR.Left := CaptionRect.Left;
          P.DrawText(StateR, StateText, StS.FontName, ResolveFontSize(StS), StS.FontWeight,
            StS.TextColor, taRightJustify, tlCenter, True);
          CaptionRect.Right := StateR.Left - Gap;
        end
        else
        begin
          StateR := Rect(CaptionRect.Left, CaptionRect.Top, CaptionRect.Left + stateW,
            CaptionRect.Bottom);
          if StateR.Right > CaptionRect.Right then StateR.Right := CaptionRect.Right;
          P.DrawText(StateR, StateText, StS.FontName, ResolveFontSize(StS), StS.FontWeight,
            StS.TextColor, taLeftJustify, tlCenter, True);
          CaptionRect.Left := StateR.Right + Gap;
        end;
      end;
      if Caption <> '' then
      begin
        TyParseMnemonic(Caption, dispCap, mp);
        P.DrawText(CaptionRect, dispCap, S.FontName, ResolveFontSize(S),
          S.FontWeight, S.TextColor, taLeftJustify, tlCenter, True, TyAccelGatePos(mp));
      end;
    end;

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomToggleSwitch.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;


{ #172: an action's Checked drives the switch. }
function TTyCustomToggleSwitch.ActionCheckable: Boolean;
begin
  Result := True;
end;

function TTyCustomToggleSwitch.GetActionChecked: Boolean;
begin
  Result := FChecked;
end;

procedure TTyCustomToggleSwitch.SetActionChecked(AValue: Boolean);
begin
  Checked := AValue;   { Checked does not click: OnChange only }
end;

function TTyCustomToggleSwitch.HasActionGroupIndex: Boolean;
begin
  Result := False;
end;

function TTyCustomToggleSwitch.GetActionGroupIndex: Integer;
begin
  Result := 0;
end;

procedure TTyCustomToggleSwitch.SetActionGroupIndex(AValue: Integer);
begin
end;

function TTyCustomToggleSwitch.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TTyCheckActionLink;
end;

procedure TTyCustomToggleSwitch.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited ActionChange(Sender, CheckDefaults);
  TyApplyActionChecked(Self, Sender, CheckDefaults);
end;

end.
