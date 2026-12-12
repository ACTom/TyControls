unit tyControls.CheckBox;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, StdCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller, tyControls.Accel;
type
  TTyCustomCheckBox = class(TTyCustomControl, ITyActionCheckable)
  private
    FSpaceDown: Boolean;   // Space held down on it; it clicks on the key-up (#151)
    FState: TCheckBoxState;
    FAllowGrayed: Boolean;
    FAlignment: TLeftRight;
    FWordWrap: Boolean;
    FRefitting: Boolean;   // guards the AutoSize re-fit in Invalidate against re-entry
    FClicksDisabled: Boolean;
    FOnChange: TNotifyEvent;
    function GetChecked: Boolean;
    procedure SetState(const AValue: TCheckBoxState);
    procedure SetChecked(const AValue: Boolean);
    procedure SetAlignment(const AValue: TLeftRight);
    procedure SetWordWrap(const AValue: Boolean);
  protected
    { #422: a wrapping box's height follows its width, so a new width re-fits AutoSize (the
      label's DoSetBounds, the same guard). }
    procedure DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    { #188: as LCL's -- while it is on, a change of State fires OnChange but not OnClick. For
      code that keeps a box in step with something else (a data field, a select-all box) and
      must not run the box's click handler doing it. }
    property ClicksDisabled: Boolean read FClicksDisabled write FClicksDisabled;
    { #172: ITyActionCheckable -- an action's Checked and GroupIndex drive it. }
    function ActionCheckable: Boolean;
    function GetActionChecked: Boolean;
    procedure SetActionChecked(AValue: Boolean);
    function HasActionGroupIndex: Boolean;
    function GetActionGroupIndex: Integer;
    procedure SetActionGroupIndex(AValue: Integer);
    function GetActionLinkClass: TControlActionLinkClass; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    { Every change of State -- a click, a key, code -- ends here, AValue differing from State:
      State is set, then OnChange and OnClick fire. A descendant that must ask before the box
      flips, or act after it, overrides this (the data-aware box writes its field). }
    procedure ChangeState(AValue: TCheckBoxState); virtual;
    function GetStyleTypeKey: string; override;
    function CurrentStates: TTyStateSet; override;
    { 控件真正需要的宽度:主题 padding + 指示框 + 间距 + 量出来的标题 —— 也就是 RenderTo
      排的那几段,所以 AutoSize 预留的宽度和实际画出来的宽度不会走偏。没有这个,复选框就
      一直是 .lfm 给的宽度,标题一旦变长(更长的译文、padding 更宽松的皮肤、更重的字体)
      就被省略号截掉。
      注意指示框和间距是主题可调的(--checkbox-size / --checkbox-gap),换皮肤会变,
      所以两边必须读同一个 Metric,不能写死常量。 }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { 标题在 APPI 下画出来的尺寸(设备像素),已去掉 & 助记符标记。 }
    procedure MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
    { 把控件钳住,让它永远不会小于自己必须画出来的东西。主题的 --control-height 和 .lfm 里
      写死的 Height 都只是**请求**;真正可能的尺寸由字体、padding 和指示框尺寸决定,而这三样
      只有控件自己同时知道。Linux/Qt6 上同一句 9pt 中文标题走的是另一张回退字体,墨迹比
      Windows 高,DrawText 又是 tlCenter + 裁剪画的 —— 盒子比墨迹矮一像素,少掉的就是**底部**。
      刻意用 Constraints,而不是 CalculatePreferredSize 的高度:提议高度等于让控件跟父容器
      谈判,TTyButton 当初就是这么在 TTyToolBar 上和 ButtonHeight 来回弹,直到 LCL 抛
      "ChangeBounds loop detected" 把 demo 在启动时弄死的。Constraints 是在 SetBounds 内部
      直接钳,不谈判 —— 只要容器要的高度本身放得下,高度就还是容器说了算。

      覆盖基类钩子而不是自立门户:基类的 UpdateSizeConstraints 是带守卫的入口,LCL 的跨屏
      DPI 流程正在缩放同一份 Constraints 时,它会挡住这里的重算(见 tyControls.Base.pas)。
      没有那道守卫,一次 100%->250% 就把系数应用了两遍,来回一趟后高度停在 60px 回不去。 }
    procedure DoUpdateSizeConstraints; override;
    { 运行期改 Caption 走这里(CM_TEXTCHANGED);开了 AutoSize 就得按新文字重新量。 }
    procedure TextChanged; override;
    { 换主题是以一个裸 Invalidate 的形式传到控件的,而新主题的字体、padding 和
      --checkbox-size/--checkbox-gap 都可能不同 —— 需要的宽度也就变了,所以
      AutoSize 的复选框必须在这里重新贴合。 }
    procedure Invalidate; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { #151: Space acts on its key-up, once -- held down, auto-repeat included, it
      acted on every key-down. The focus leaving with the key down cancels it. }
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    { #151: the second press of a quick double click is a click too, as on a native button;
      OnDblClick still fires. }
    procedure DblClick; override;
    function DialogChar(var Message: TLMKey): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Click; override;
    { 构造函数把它打开(复选框天然是 tab stop);这里把**声明的默认值**也改成 True,
      是为了让"关掉"这条路走得通 —— 继承来的声明默认值是 False,设计器里设成 False
      就等于默认值,压根不会写进 .lfm,运行时又被构造函数的 True 盖回去。 }
    property TabStop default True;
    property State: TCheckBoxState read FState write SetState default cbUnchecked;
    property AllowGrayed: Boolean read FAllowGrayed write FAllowGrayed default False;
    { 指示框在标题的哪一侧。名字、类型和默认值都照 LCL 抄
      (TCustomCheckBox.Alignment: TLeftRight default taRightJustify,stdctrls.pp:1358)。

      注意这个名字在 LCL 里说的**不是**标题的对齐方式:taRightJustify(默认)= 指示框在
      左、标题在右,也就是一直以来的样子;taLeftJustify = 指示框挪到**右边**,标题靠着它
      右对齐(LCL 靠 BS_RIGHTBUTTON 实现,include/customcheckbox.inc:269-274)。
      同名不同义正是这一轮在清的那类坑,所以这里既没有借用 TTyGroupBox.Alignment 的
      TAlignment(那个是标题对齐,另一件事),也没有自己发明一套语义。

      宽度两种摆法完全一样(padding + 指示框 + gap + 标题),所以 CalculatePreferredSize
      不用分支。 }
    property Alignment: TLeftRight read FAlignment write SetAlignment default taRightJustify;
    { #422: the caption wraps onto more lines in the width beside the box -- at spaces, and
      between two CJK characters (TyWrapTextCJK, the label's wrapping). The box sits beside
      the FIRST line, as on Windows; the lines stand as a block centred in the control, or from
      its top when they are taller than it. Off by default, and then nothing changes: one line,
      cut with '...'. With AutoSize the control keeps its width and takes the height its lines
      need (without WordWrap AutoSize fits the width only). VCL: TButtonControl.WordWrap. }
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    { #422: the height this box needs at AWidth (device px), as AutoSize would size it: the
      caption wrapped in what AWidth leaves beside the box (WordWrap), or one line, plus the
      padding, and never less than the box. What a group lays its rows out with. }
    function PreferredHeightAt(AWidth: Integer): Integer;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  protected
    property Checked: Boolean read GetChecked write SetChecked default False;
  end;

  { TTyCheckBox publishes TTyCustomCheckBox's properties; everything lives in TTyCustomCheckBox. }
  TTyCheckBox = class(TTyCustomCheckBox)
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
    { 默认关(设计好的复选框保持 .lfm 给的宽度)。打开后控件会横向撑开,刚好裹住
      指示框 + 间距 + 标题 + 主题 padding,标题变长时是控件变长而不是文字被截。
      高度不参与(见 CalculatePreferredSize):行高是排版方的事,这样放进任何会钉死
      子控件高度的容器里都不会打架。 }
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
    property State;
    property AllowGrayed;
    property Checked;
    property Alignment;
    property Caption;
    property Align;
    property Anchors;
    property OnChange;
    property WordWrap;
  end;

  TTyCustomRadioButton = class(TTyCustomControl, ITyActionCheckable)
  private
    FSpaceDown: Boolean;   // Space held down on it; it clicks on the key-up (#151)
    FChecked: Boolean;
    FGroupIndex: Integer;
    FAlignment: TLeftRight;
    FWordWrap: Boolean;
    FRefitting: Boolean;   // guards the AutoSize re-fit in Invalidate against re-entry
    FClicksDisabled: Boolean;
    FOnChange: TNotifyEvent;
    procedure SetChecked(const AValue: Boolean);
    procedure SetAlignment(const AValue: TLeftRight);
    procedure SetGroupIndex(const AValue: Integer);
    procedure SetWordWrap(const AValue: Boolean);
    procedure UncheckSiblings;
  protected
    { #422: see TTyCustomCheckBox.DoSetBounds. }
    procedure DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    { #188: as TTyCustomCheckBox.ClicksDisabled. }
    property ClicksDisabled: Boolean read FClicksDisabled write FClicksDisabled;
    { #172: ITyActionCheckable -- an action's Checked and GroupIndex drive it. }
    function ActionCheckable: Boolean;
    function GetActionChecked: Boolean;
    procedure SetActionChecked(AValue: Boolean);
    function HasActionGroupIndex: Boolean;
    function GetActionGroupIndex: Integer;
    procedure SetActionGroupIndex(AValue: Integer);
    function GetActionLinkClass: TControlActionLinkClass; override;
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    function GetStyleTypeKey: string; override;
    function CurrentStates: TTyStateSet; override;
    { 与 TTyCheckBox.CalculatePreferredSize 同理,只是指示器读的是 --radio-size /
      --radio-gap 这两个令牌(RenderTo 用的也是它们)。 }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { 标题在 APPI 下画出来的尺寸(设备像素),已去掉 & 助记符标记。 }
    procedure MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
    { 尺寸地板,理由见 TTyCheckBox.DoUpdateSizeConstraints;圆点读的是自己的 --radio-size。 }
    procedure DoUpdateSizeConstraints; override;
    { 运行期改 Caption 走这里;开了 AutoSize 就得按新文字重新量。 }
    procedure TextChanged; override;
    { 换主题以裸 Invalidate 的形式到达控件,新主题的字体/padding/指示器令牌都可能不同,
      AutoSize 的单选钮必须在这里重新贴合。见 TTyCheckBox.Invalidate。 }
    procedure Invalidate; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { #151: Space acts on its key-up, once -- held down, auto-repeat included, it
      acted on every key-down. The focus leaving with the key down cancels it. }
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    { #151: the second press of a quick double click is a click too, as on a native button;
      OnDblClick still fires. }
    procedure DblClick; override;
    function DialogChar(var Message: TLMKey): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Click; override;
    // 同 TTyCheckBox:声明的默认值必须和构造函数一致,否则 .lfm 里关不掉。
    property TabStop default True;
    property GroupIndex: Integer read FGroupIndex write SetGroupIndex default 0;
    { 圆点在标题的哪一侧 —— 见 TTyCheckBox.Alignment,同名同型同默认值
      (LCL 在 TRadioButton 上转发的是同一个 TCustomCheckBox.Alignment)。 }
    property Alignment: TLeftRight read FAlignment write SetAlignment default taRightJustify;
    { #422: as TTyCheckBox.WordWrap -- the dot sits beside the first line. }
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    { #422: as TTyCheckBox.PreferredHeightAt, with the dot's --radio-* tokens. }
    function PreferredHeightAt(AWidth: Integer): Integer;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  protected
    property Checked: Boolean read FChecked write SetChecked default False;
  end;

  { TTyRadioButton publishes TTyCustomRadioButton's properties; everything lives in TTyCustomRadioButton. }
  TTyRadioButton = class(TTyCustomRadioButton)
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
    { 默认关。打开后控件横向撑开到刚好裹住圆点 + 间距 + 标题 + 主题 padding;
      高度不参与,交给排版方。见 TTyCheckBox.AutoSize。 }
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
    property GroupIndex;
    property Alignment;
    property Caption;
    property Align;
    property Anchors;
    property OnChange;
    property WordWrap;
  end;
implementation

{ The caption measurement the check box and the radio button share (each used to carry
  its own copy).

  The caption is drawn as ONE line (DrawText without AMultiLine), so what is wanted is the
  width of the whole string as one line and the 'Ag' line box. For a caption without a
  line break that is exactly what TyMeasureTextBlock returns -- one line, TextWidth plus
  TyNaturalLineHeight, on the same TyConfigureMeasureFont -- and that one is memoised.
  This is measured often: every Invalidate re-measures (that is how a theme switch reaches
  the size floor), twenty-odd times per check box between the first streamed property and
  the first paint (about 280 times for the eight check boxes and three radio buttons of the
  containers example), and each time used to build a fresh TBitmap (a DIB, a DC, a font).
  A caption WITH a line break stays off the memo: the block measure would take the widest
  line and count the lines, while the control draws one line, so it is measured whole as
  before. }
procedure MeasureOneLineCaption(const ACaption, AFontName: string;
  AFontSize, AWeight, APPI: Integer; out AWidth, AHeight: Integer);
var
  Meas: TBitmap;
  disp: string;
  mp, rw: Integer;
begin
  // The & marker is drawn as an underline, not a character: it adds no width.
  TyParseMnemonic(ACaption, disp, mp);
  if Pos(#10, disp) + Pos(#13, disp) = 0 then
    TyMeasureTextBlock(disp, AFontName, AFontSize, AWeight, APPI, 0, 0, AWidth, AHeight)
  else
  begin
    Meas := TBitmap.Create;
    try
      Meas.SetSize(1, 1);
      TyConfigureMeasureFont(Meas.Canvas, AFontName, AFontSize, AWeight, APPI);
      AWidth := Meas.Canvas.TextWidth(disp);
      // The line box from a fixed reference pair: an empty caption is still one line tall.
      AHeight := Meas.Canvas.TextHeight('Ag');
    finally
      Meas.Free;
    end;
  end;
  { Ask the renderer too and keep the larger width. The canvas and the renderer are two
    rasterisers and round differently; RenderTo ellipsises against the renderer's width, so
    a renderer one or two pixels wider turns the caption AutoSize just measured into
    "Try it in the previ...". TTyButton.MeasureCaption met the same problem and does the
    same. }
  rw := TyMeasureRenderedTextWidth(disp, AFontName, AFontSize, AWeight, APPI);
  if rw > AWidth then AWidth := rw;
  if AWidth < 0 then AWidth := 0;
  if AHeight < 1 then AHeight := 1;
end;

{ #422, shared by the check box and the radio button: the height of ACaption (marks taken out)
  wrapped at AWrapPx -- TyMeasureTextBlock, so the cached block measure the label uses, with the
  theme's --line-height. AWrapPx <= 0 = the author's lines only, unwrapped. An empty caption is
  still one line tall, as MeasureOneLineCaption has it. }
function WrappedCaptionHeight(AController: TTyCustomStyleController;
  const ACaption, AFontName: string; AFontSize, AWeight, APPI, AWrapPx: Integer): Integer;
var
  disp: string;
  mp, w: Integer;
begin
  TyParseMnemonic(ACaption, disp, mp);
  if disp = '' then disp := ' ';
  TyMeasureTextBlock(disp, AFontName, AFontSize, AWeight, APPI, AWrapPx,
    TyLineHeight(AController), w, Result);
  if Result < 1 then Result := 1;
end;

{ #422: the lines RenderTo draws for a wrapping caption: ADisp wrapped at AWidthPx on the canvas
  TyMeasureTextBlock wraps on (so the drawn lines are the measured lines), the line box, and the
  top of the block -- centred between ATop and ABottom, or at ATop when taller. }
procedure LayoutWrappedCaption(AController: TTyCustomStyleController;
  const ADisp, AFontName: string; AFontSize, AWeight, APPI, AWidthPx, ATop, ABottom: Integer;
  ALines: TStrings; out ALineH, ABlockTop: Integer);
var
  Meas: TBitmap;
  blockH: Integer;
begin
  Meas := TBitmap.Create;
  try
    Meas.SetSize(1, 1);
    TyConfigureMeasureFont(Meas.Canvas, AFontName, AFontSize, AWeight, APPI);
    ALineH := TyLineHeight(AController);
    if ALineH > 0 then
      ALineH := MulDiv(ALineH, APPI, 96)
    else
      ALineH := TyNaturalLineHeight(Meas.Canvas);
    if ALineH < 1 then ALineH := 1;
    if AWidthPx < 1 then AWidthPx := 1;
    TyWrapTextCJK(ADisp, AWidthPx, Meas.Canvas, ALines);
  finally
    Meas.Free;
  end;
  if ALines.Count = 0 then ALines.Add('');
  blockH := ALines.Count * ALineH;
  if blockH < ABottom - ATop then
    ABlockTop := ATop + (ABottom - ATop - blockH) div 2
  else
    ABlockTop := ATop;
end;

{ #422: the lines LayoutWrappedCaption made, drawn from ABlockTop down in the strip
  [ALeft, ARight), each in its own line box, the mnemonic's underline on the line it fell on.
  A line wholly below ABottom is not drawn. }
procedure DrawWrappedCaption(P: TTyPainter; ALines: TStrings; const ADisp: string;
  AMnemonicPos, ALeft, ARight, ABlockTop, ABottom, ALineH: Integer;
  const AFontName: string; AFontSize, AWeight: Integer; AColor: TTyColor; AAlign: TAlignment);
var
  i, accLine, accPos, ap: Integer;
  r: TRect;
begin
  TyAccelPosInLines(ADisp, AMnemonicPos, ALines, accLine, accPos);
  for i := 0 to ALines.Count - 1 do
  begin
    r := Rect(ALeft, ABlockTop + i * ALineH, ARight, ABlockTop + (i + 1) * ALineH);
    if r.Top >= ABottom then Break;
    if i = accLine then ap := TyAccelGatePos(accPos) else ap := 0;
    P.DrawText(r, ALines[i], AFontName, AFontSize, AWeight, AColor, AAlign, tlCenter, False, ap);
  end;
end;

{ TTyCustomCheckBox }

constructor TTyCustomCheckBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyAccelRegister(Self);
  TabStop := True;
  FAlignment := taRightJustify;   // indicator left, caption right — LCL's default
  Width := 130;
  Height := TyDensityHeight(ActiveController, 22);
end;

procedure TTyCustomCheckBox.SetAlignment(const AValue: TLeftRight);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Invalidate;
end;

destructor TTyCustomCheckBox.Destroy;
begin
  TyAccelUnregister(Self);
  inherited Destroy;
end;

function TTyCustomCheckBox.DialogChar(var Message: TLMKey): Boolean;
begin
  if IsEnabled and TyShownInForm(Self) and TyIsAccelKey(Message, Caption) then   { #142 }
  begin
    if CanFocus then SetFocus;
    Click;
    Exit(True);
  end;
  Result := inherited DialogChar(Message);
end;

function TTyCustomCheckBox.GetStyleTypeKey: string;
begin
  Result := 'TyCheckBox';
end;

function TTyCustomCheckBox.CurrentStates: TTyStateSet;
begin
  // A checked checkbox enters tysActive so the theme's :active rule (accent box
  // fill + white glyph) actually resolves. The :active 'color' would whiten the
  // CAPTION too, so RenderTo resolves the caption text from a separate
  // active-free state set — keeping the accent + white-glyph effect box-only.
  Result := inherited CurrentStates;
  if (FState in [cbChecked, cbGrayed]) and IsEnabled then
    Include(Result, tysActive);
end;

procedure TTyCustomCheckBox.SetState(const AValue: TCheckBoxState);
begin
  if FState <> AValue then ChangeState(AValue);
end;

procedure TTyCustomCheckBox.ChangeState(AValue: TCheckBoxState);
begin
  FState := AValue;
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
  { #188: OnClick on every change of State, the user's or the code's, as LCL's DoClickOnChange
    (customcheckbox.inc) -- not only for a click. Not while the form is read or torn down. }
  if not FClicksDisabled and ([csLoading, csDestroying] * ComponentState = []) then
    inherited Click;
end;

procedure TTyCustomCheckBox.SetChecked(const AValue: Boolean);
begin
  if AValue then SetState(cbChecked) else SetState(cbUnchecked);
end;

function TTyCustomCheckBox.GetChecked: Boolean;
begin
  Result := FState = cbChecked;
end;

procedure TTyCustomCheckBox.Click;
begin
  if not IsEnabled then Exit;
  { The click changes State, and the change clicks (SetState): OnClick fires once, with the
    new state in place. }
  if FAllowGrayed then
    case FState of
      cbUnchecked: SetState(cbChecked);
      cbChecked:   SetState(cbGrayed);
      cbGrayed:    SetState(cbUnchecked);
    end
  else
    SetChecked(FState <> cbChecked);
end;

procedure TTyCustomCheckBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  if Key = VK_SPACE then
  begin
    FSpaceDown := True;   // the key-up clicks
    Key := 0;
  end;
end;

procedure TTyCustomCheckBox.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key = VK_SPACE) and FSpaceDown then
  begin
    FSpaceDown := False;
    Key := 0;
    Click;
  end;
end;

procedure TTyCustomCheckBox.DoExit;
begin
  FSpaceDown := False;
  inherited DoExit;
end;

procedure TTyCustomCheckBox.DblClick;
begin
  { LCL does not mark a double click's press csClicked, so its button-up clicked nothing and
    the second of two quick clicks was lost. Marked here, the button-up clicks as the first
    one's did -- inside the control only. }
  ControlState := ControlState + [csClicked];
  inherited DblClick;
end;

procedure TTyCustomCheckBox.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, FrameS, CaptionS: TTyStyleSet;
  ContentRect, BoxRect, TextRect, FullRect: TRect;
  BoxSize, Gap, BoxTop, lineH, blockTop: Integer;
  TextAlign, SideAlign: TAlignment;
  disp: string;
  mp: Integer;
  Lines: TStringList;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    { MIRRORING. The switch was already here -- Alignment has moved the indicator to the
      other side and re-hugged the caption since that property landed -- so all right-to-left
      does is decide which way the switch points. SideAlign is the PHYSICAL side; FAlignment
      is untouched, because RTL overrides the effective side for one frame and never rewrites
      what the author wrote (LCL does the same: grids.pas:4006 flips a column's own alignment
      at paint time, checklst.pas:199 flips the check side unconditionally). }
    SideAlign := BidiFlipAlignment(FAlignment, IsRightToLeft);
    // S drives the BOX (and its glyph): when checked it carries tysActive so the
    // :active accent fill + white glyph resolve. CaptionS is resolved WITHOUT the
    // checked-derived tysActive so the :active 'color:#FFFFFF' never whitens the
    // caption text — keeping the accent + white-glyph effect box-only.
    S := CurrentStyle;
    CaptionS := ActiveController.Model.ResolveStyle(
      GetStyleTypeKey, StyleClass, CurrentStates - [tysActive]);
    // DrawFrame propagates opacity (and shadow) for the whole control, but the
    // theme's background/border style the small BOX, not the control rect —
    // so the frame copy clears them to keep the v1 transparent look.
    FrameS := S;
    FrameS.Background := Default(TTyFill);
    FrameS.BorderWidth := 0;
    // The focus ring is reissued LAST (below), on TOP of the indicator box. A themed
    // inward outline-offset would otherwise slide the ring's left edge UNDER the box and
    // clip it (seen on ubuntu/macos), so DrawFrame must not draw it here.
    Exclude(FrameS.Present, tpOutline);
    // Use a (0,0)-local rect: the painter builds a (W x H) bitmap and blits it
    // at ARect.Left/Top, so a non-zero ARect origin would shift/clip the frame.
    FullRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    DrawFrame(P, FullRect, FrameS);
    ContentRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    // Inset content rect by all four padding sides
    ContentRect := Rect(
      ContentRect.Left   + P.Scale(S.Padding.Left),
      ContentRect.Top    + P.Scale(S.Padding.Top),
      ContentRect.Right  - P.Scale(S.Padding.Right),
      ContentRect.Bottom - P.Scale(S.Padding.Bottom)
    );
    // v3/C: box size + caption gap are skin-tunable metrics (default = the built-in constants).
    BoxSize := P.Scale(ActiveController.Metric('--checkbox-size', TyCheckBoxBox));
    Gap := P.Scale(ActiveController.Metric('--checkbox-gap', TyCheckBoxGap));
    BoxTop := ContentRect.Top + ((ContentRect.Bottom - ContentRect.Top - BoxSize) div 2);
    // Alignment picks the SIDE the indicator sits on; see the property. Vertical centring
    // and every size are identical either way, so only the two X coordinates branch.
    if SideAlign = taLeftJustify then
      BoxRect := Rect(ContentRect.Right - BoxSize, BoxTop, ContentRect.Right, BoxTop + BoxSize)
    else
      BoxRect := Rect(ContentRect.Left, BoxTop, ContentRect.Left + BoxSize, BoxTop + BoxSize);
    // The caption takes the strip left over, hugging the indicator from whichever side it
    // is on — so the pair reads as one unit at either alignment instead of drifting apart.
    // The strip is a PHYSICAL rect, so it follows SideAlign; TextAlign is a LOGICAL one the
    // painter resolves (it was armed with the same flag), so it follows FAlignment and is
    // exactly the line it always was. Both readings agree because "hug the indicator" is
    // direction-free: the caption sits on the indicator's inner side either way round.
    if SideAlign = taLeftJustify then
    begin
      TextRect := Rect(ContentRect.Left, ContentRect.Top, BoxRect.Left - Gap, ContentRect.Bottom);
      if TextRect.Right < TextRect.Left then TextRect.Right := TextRect.Left;
    end
    else
      TextRect := Rect(BoxRect.Right + Gap, ContentRect.Top, ContentRect.Right, ContentRect.Bottom);
    if FAlignment = taLeftJustify then
      TextAlign := taRightJustify
    else
      TextAlign := taLeftJustify;
    TyParseMnemonic(Caption, disp, mp);
    Lines := nil;
    try
      if FWordWrap then
      begin
        { #422: the caption's lines first, then the box beside the FIRST line -- one line puts
          it where it always was, the middle of the content. }
        Lines := TStringList.Create;
        LayoutWrappedCaption(ActiveController, disp, S.FontName, ResolveFontSize(S),
          S.FontWeight, APPI, TextRect.Right - TextRect.Left, ContentRect.Top,
          ContentRect.Bottom, Lines, lineH, blockTop);
        BoxTop := blockTop + (lineH - BoxSize) div 2;
        BoxRect := Rect(BoxRect.Left, BoxTop, BoxRect.Right, BoxTop + BoxSize);
      end;
      P.FillBackground(BoxRect, S.Background, S.BorderRadius, True);
      P.StrokeBorder(BoxRect, S.BorderRadius, S.BorderWidth, S.BorderColor);
      // v3/C5: the check/indeterminate glyph is theme-overridable with an icon-font codepoint.
      case FState of
        cbChecked: TyDrawGlyph(P, ActiveController, BoxRect, '--glyph-check', tgCheck, S.TextColor, 2);
        cbGrayed:  TyDrawGlyph(P, ActiveController, BoxRect, '--glyph-check-indeterminate', tgCheckIndeterminate, S.TextColor, 2);
      end;
      if FWordWrap then
        DrawWrappedCaption(P, Lines, disp, mp, TextRect.Left, TextRect.Right, blockTop,
          ContentRect.Bottom, lineH, S.FontName, ResolveFontSize(S), S.FontWeight,
          CaptionS.TextColor, TextAlign)
      else
        P.DrawText(TextRect, disp, S.FontName, ResolveFontSize(S), S.FontWeight,
          CaptionS.TextColor, TextAlign, tlCenter, True, TyAccelGatePos(mp));
    finally
      Lines.Free;
    end;
    // Focus ring on top, hugging the control's OUTER edge — NOT the themed inward offset,
    // which lands under the indicator box. Frames the whole control and is never clipped.
    if (tpOutline in S.Present) and (S.OutlineWidth > 0) then
      P.StrokeBorder(FullRect, TyEffectiveCorners(S), S.OutlineWidth, S.OutlineColor);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomCheckBox.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomCheckBox.MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
var
  S: TTyStyleSet;
begin
  // RenderTo 画标题用的是 S(盒子那份样式)的字体,CaptionS 只提供墨色 —— 所以这里也
  // 必须用 S 量,否则 :active 一旦带了自己的字体,量出来的和画出来的就对不上。
  S := CurrentStyle;
  MeasureOneLineCaption(Caption, S.FontName, ResolveFontSize(S), S.FontWeight, APPI,
    AWidth, AHeight);
end;

procedure TTyCustomCheckBox.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, tw, th, boxSize, gap: Integer;
begin
  if FWordWrap then
  begin
    { #422: wrapping, the width is the author's -- it is where the caption wraps -- and the
      height is what its lines need there (the label's split: ShouldAutoAdjust then scales the
      width with the DPI, as it does for any axis answered 0). }
    PreferredWidth := 0;
    PreferredHeight := PreferredHeightAt(Width);
    Exit;
  end;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  MeasureCaption(ppi, tw, th);
  // 和 RenderTo 完全一样的两个主题令牌(P.Scale 就是 MulDiv(x, ppi, 96)),所以预留的
  // 指示框宽度和真正画出来的那一块是同一个数。
  boxSize := MulDiv(ActiveController.Metric('--checkbox-size', TyCheckBoxBox), ppi, 96);
  gap := MulDiv(ActiveController.Metric('--checkbox-gap', TyCheckBoxGap), ppi, 96);
  if boxSize < 0 then boxSize := 0;
  if gap < 0 then gap := 0;
  // RenderTo 的排布:padding.Left | 指示框 | gap | 标题 | padding.Right。
  PreferredWidth := MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96) + boxSize + gap + tw;
  if PreferredWidth < 1 then PreferredWidth := 1;
  { 只管宽度 —— 0 是 LCL 的"这个轴上没有意见",高度保持原样。控件横向长出来去装更长的
    标题,高度则是排版决定的,归摆这一行的人管。连高度一起提议会让控件跟任何钉死高度的
    容器打架:TTyToolBar 把每个子控件都设成自己的 ButtonHeight,子控件却要另一个高度,
    两边来回弹到 LCL 抛 "TControl.ChangeBounds loop detected"。需要标题自然高度的调用方
    可以自己用 MeasureCaption 加上样式的上下 padding 算。 }
  PreferredHeight := 0;
end;

procedure TTyCustomCheckBox.DoUpdateSizeConstraints;
var
  S: TTyStyleSet;
  ppi, tw, th, padH, boxSize, prefW, prefH, minH: Integer;
begin
  if csDestroying in ComponentState then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  boxSize := MulDiv(ActiveController.Metric('--checkbox-size', TyCheckBoxBox), ppi, 96);
  padH := MulDiv(S.Padding.Top + S.Padding.Bottom, ppi, 96);
  if FWordWrap then
  begin
    { #422, the label's wrapping floor (TTyLabel.DoUpdateSizeConstraints): no floor at the
      caption's width -- a wrapping box is MEANT to be narrower than its caption -- only at the
      box and its gap, the part that cannot wrap; and a height floor that does not move with
      the width: the author's lines, unwrapped. Any width can only add lines. }
    Constraints.MinWidth := MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96) + boxSize +
      MulDiv(ActiveController.Metric('--checkbox-gap', TyCheckBoxGap), ppi, 96);
    minH := WrappedCaptionHeight(ActiveController, Caption, S.FontName, ResolveFontSize(S),
      S.FontWeight, ppi, 0) + padH;
    if boxSize > minH then minH := boxSize;
    Constraints.MinHeight := minH;
    Exit;
  end;
  { 宽度直接问 CalculatePreferredSize —— 那里已经是 RenderTo 的排布
    (padding.Left | 指示框 | gap | 标题 | padding.Right)。在这里把同一条式子再抄一遍,
    就是给"预留的"和"画出来的"留下走偏的机会。 }
  prefW := 0;
  prefH := 0;
  CalculatePreferredSize(prefW, prefH, True);
  { 高度只能自己算:CalculatePreferredSize 在这个轴上故意不表态(见那里的注释)。
    RenderTo 把标题画进上下 padding 之间,tlCenter + 裁剪 —— 这段比墨迹矮一像素,少的就是
    底部那一行。指示框是按控件中线摆的(它可以占用 padding,一直如此),所以它只要求控件
    本身别比它矮;两者取大的那个。 }
  MeasureCaption(ppi, tw, th);
  minH := th + padH;
  if boxSize > minH then minH := boxSize;
  Constraints.MinWidth := prefW;
  Constraints.MinHeight := minH;
end;

procedure TTyCustomCheckBox.SetWordWrap(const AValue: Boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  { The floor means another thing on each side of the flag, and an AutoSize box fits the
    other axis: Invalidate refreshes the floor first and then re-fits (see there). }
  Invalidate;
end;

procedure TTyCustomCheckBox.DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer);
var
  WidthChanged: Boolean;
begin
  WidthChanged := AWidth <> Width;
  inherited DoSetBounds(ALeft, ATop, AWidth, AHeight);
  if WidthChanged and FWordWrap and AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
end;

function TTyCustomCheckBox.PreferredHeightAt(AWidth: Integer): Integer;
var
  S: TTyStyleSet;
  ppi, boxSize, gap, textW, tw, th: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  boxSize := MulDiv(ActiveController.Metric('--checkbox-size', TyCheckBoxBox), ppi, 96);
  gap := MulDiv(ActiveController.Metric('--checkbox-gap', TyCheckBoxGap), ppi, 96);
  if FWordWrap then
  begin
    { RenderTo's strip, side by side: each padding scaled on its own, as P.Scale does. }
    textW := AWidth - MulDiv(S.Padding.Left, ppi, 96) - MulDiv(S.Padding.Right, ppi, 96) -
      boxSize - gap;
    if textW < 1 then textW := 1;
    th := WrappedCaptionHeight(ActiveController, Caption, S.FontName, ResolveFontSize(S),
      S.FontWeight, ppi, textW);
  end
  else
    MeasureCaption(ppi, tw, th);
  Result := th + MulDiv(S.Padding.Top, ppi, 96) + MulDiv(S.Padding.Bottom, ppi, 96);
  if boxSize > Result then Result := boxSize;
end;

procedure TTyCustomCheckBox.TextChanged;
begin
  inherited TextChanged;
  // 标题换了,它需要的地板也就换了(空标题也仍然是一行的高度)。
  UpdateSizeConstraints;
  // 新标题需要的宽度变了,AutoSize 的控件得重新贴合。
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomCheckBox.Invalidate;
begin
  inherited Invalidate;
  { 换主题时 TTyStyleController 给每个注册控件广播一个裸 Invalidate,而新主题的字体、
    padding 和 --checkbox-size/--checkbox-gap 都可能不同 —— AutoSize 需要的宽度也就跟着
    变了。不在这里重新量,控件就留着旧皮肤的宽度,标题被省略号截掉(TTyButton 的工具条
    按钮当初换到 antdesign 皮肤时就是这个症状)。
    地板同理,而且和 AutoSize 无关:主题决定字体、padding 和指示框尺寸,换主题就换了地板,
    所以它在 AutoSize 之外也要更新。
    FRefitting 挡住重入:AdjustSize -> SetBounds -> Invalidate 会绕回来。 }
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

{ TTyCustomRadioButton }

constructor TTyCustomRadioButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyAccelRegister(Self);
  TabStop := True;
  FAlignment := taRightJustify;   // dot left, caption right — LCL's default
  Width := 130;
  Height := TyDensityHeight(ActiveController, 22);
end;

procedure TTyCustomRadioButton.SetAlignment(const AValue: TLeftRight);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Invalidate;
end;

destructor TTyCustomRadioButton.Destroy;
begin
  TyAccelUnregister(Self);
  inherited Destroy;
end;

function TTyCustomRadioButton.DialogChar(var Message: TLMKey): Boolean;
begin
  if IsEnabled and TyShownInForm(Self) and TyIsAccelKey(Message, Caption) then   { #142 }
  begin
    if CanFocus then SetFocus;
    Click;
    Exit(True);
  end;
  Result := inherited DialogChar(Message);
end;

function TTyCustomRadioButton.GetStyleTypeKey: string;
begin
  Result := 'TyRadioButton';
end;

function TTyCustomRadioButton.CurrentStates: TTyStateSet;
begin
  // See TTyCheckBox.CurrentStates: checked -> tysActive so :active accent fill +
  // white dot resolve; the caption text is resolved active-free in RenderTo so
  // the accent/white stays confined to the box (dot).
  Result := inherited CurrentStates;
  if FChecked and IsEnabled then
    Include(Result, tysActive);
end;

procedure TTyCustomRadioButton.SetChecked(const AValue: Boolean);
begin
  if FChecked = AValue then Exit;
  FChecked := AValue;
  { #145: not while the form is read. Checked is read before GroupIndex, so the group is not
    known yet: a radio button checked in another group unchecked the one in group 0, with an
    OnChange that ran before FormCreate. LCL leaves the siblings alone while loading too
    (radiobutton.inc, ApplyChanges). }
  if csLoading in ComponentState then Exit;
  if FChecked then
    UncheckSiblings;          // each unchecked sibling routes through its own
                             // SetChecked, so it fires ITS OnChange + Invalidates
  Invalidate;
  if Assigned(FOnChange) then FOnChange(Self);
  { #188: OnClick when it becomes checked, from a click or from code, as LCL's
    TRadioButton.DoClickOnChange; the one unchecked by it fires only OnChange. }
  if FChecked and not FClicksDisabled and not (csDestroying in ComponentState) then
    inherited Click;
end;

{ #171: a checked radio button moved into another group is that group's checked one -- the
  others in it are unchecked, as a click on it would. It was a field written straight, and the
  group had two checked buttons. Not while the form is read (see SetChecked). }
procedure TTyCustomRadioButton.SetGroupIndex(const AValue: Integer);
begin
  if FGroupIndex = AValue then Exit;
  FGroupIndex := AValue;
  if FChecked and not (csLoading in ComponentState) then UncheckSiblings;
end;

procedure TTyCustomRadioButton.UncheckSiblings;
var
  I: Integer;
  Sib: TControl;
begin
  if Parent = nil then Exit;
  for I := 0 to Parent.ControlCount - 1 do
  begin
    Sib := Parent.Controls[I];
    { Any radio button shares the group, a third-party TTyCustomRadioButton descendant too. }
    if (Sib <> Self) and (Sib is TTyCustomRadioButton)
       and (TTyCustomRadioButton(Sib).GroupIndex = FGroupIndex) then
      TTyCustomRadioButton(Sib).SetChecked(False);
  end;
end;

procedure TTyCustomRadioButton.Click;
begin
  if not IsEnabled then Exit;
  { Becoming checked clicks (SetChecked); one already checked does not change, so a click on
    it fires nothing, as in LCL. }
  SetChecked(True);
end;

procedure TTyCustomRadioButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  if Key = VK_SPACE then
  begin
    FSpaceDown := True;   // the key-up clicks
    Key := 0;
  end;
end;

procedure TTyCustomRadioButton.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key = VK_SPACE) and FSpaceDown then
  begin
    FSpaceDown := False;
    Key := 0;
    Click;
  end;
end;

procedure TTyCustomRadioButton.DoExit;
begin
  FSpaceDown := False;
  inherited DoExit;
end;

procedure TTyCustomRadioButton.DblClick;
begin
  { LCL does not mark a double click's press csClicked, so its button-up clicked nothing and
    the second of two quick clicks was lost. Marked here, the button-up clicks as the first
    one's did -- inside the control only. }
  ControlState := ControlState + [csClicked];
  inherited DblClick;
end;

procedure TTyCustomRadioButton.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, FrameS, CaptionS: TTyStyleSet;
  ContentRect, DotRect, TextRect, FullRect: TRect;
  BoxSize, Gap, DotRadiusLogical, DotTop, lineH, blockTop: Integer;
  TextAlign, SideAlign: TAlignment;
  disp: string;
  mp: Integer;
  Lines: TStringList;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    // MIRRORING: see TTyCheckBox.RenderTo -- same switch, same two readings of Alignment.
    SideAlign := BidiFlipAlignment(FAlignment, IsRightToLeft);
    // S drives the dot box (+ its glyph): checked -> tysActive -> :active accent
    // fill + white dot. CaptionS is resolved WITHOUT the checked-derived tysActive
    // so the caption text colour stays normal (box-only). See TTyCheckBox.RenderTo.
    S := CurrentStyle;
    CaptionS := ActiveController.Model.ResolveStyle(
      GetStyleTypeKey, StyleClass, CurrentStates - [tysActive]);
    // See TTyCheckBox.RenderTo: frame copy clears background/border so the
    // theme's box styling doesn't paint a control-wide fill or outline.
    FrameS := S;
    FrameS.Background := Default(TTyFill);
    FrameS.BorderWidth := 0;
    // The focus ring is reissued LAST (below), on TOP of the indicator box. A themed
    // inward outline-offset would otherwise slide the ring's left edge UNDER the box and
    // clip it (seen on ubuntu/macos), so DrawFrame must not draw it here.
    Exclude(FrameS.Present, tpOutline);
    // Use a (0,0)-local rect (see TTyCheckBox.RenderTo) so a non-zero ARect
    // origin doesn't shift/clip the frame within the painter's local bitmap.
    FullRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    DrawFrame(P, FullRect, FrameS);
    ContentRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    // Inset content rect by all four padding sides
    ContentRect := Rect(
      ContentRect.Left   + P.Scale(S.Padding.Left),
      ContentRect.Top    + P.Scale(S.Padding.Top),
      ContentRect.Right  - P.Scale(S.Padding.Right),
      ContentRect.Bottom - P.Scale(S.Padding.Bottom)
    );
    // v3/C: radio indicator size + caption gap are skin-tunable (default = the built-in constants).
    BoxSize := P.Scale(ActiveController.Metric('--radio-size', TyCheckBoxBox));
    Gap := P.Scale(ActiveController.Metric('--radio-gap', TyCheckBoxGap));
    DotTop := ContentRect.Top + ((ContentRect.Bottom - ContentRect.Top - BoxSize) div 2);
    // See TTyCheckBox.RenderTo: Alignment picks the SIDE, nothing else changes.
    if SideAlign = taLeftJustify then
      DotRect := Rect(ContentRect.Right - BoxSize, DotTop, ContentRect.Right, DotTop + BoxSize)
    else
      DotRect := Rect(ContentRect.Left, DotTop, ContentRect.Left + BoxSize, DotTop + BoxSize);
    // Physical strip from SideAlign, logical text alignment from FAlignment -- see
    // TTyCheckBox.RenderTo for why the two branch conditions differ on purpose.
    if SideAlign = taLeftJustify then
    begin
      TextRect := Rect(ContentRect.Left, ContentRect.Top, DotRect.Left - Gap, ContentRect.Bottom);
      if TextRect.Right < TextRect.Left then TextRect.Right := TextRect.Left;
    end
    else
      TextRect := Rect(DotRect.Right + Gap, ContentRect.Top, ContentRect.Right, ContentRect.Bottom);
    if FAlignment = taLeftJustify then
      TextAlign := taRightJustify
    else
      TextAlign := taLeftJustify;
    TyParseMnemonic(Caption, disp, mp);
    Lines := nil;
    try
      if FWordWrap then
      begin
        { #422: see TTyCheckBox.RenderTo -- the dot beside the first line. }
        Lines := TStringList.Create;
        LayoutWrappedCaption(ActiveController, disp, S.FontName, ResolveFontSize(S),
          S.FontWeight, APPI, TextRect.Right - TextRect.Left, ContentRect.Top,
          ContentRect.Bottom, Lines, lineH, blockTop);
        DotTop := blockTop + (lineH - BoxSize) div 2;
        DotRect := Rect(DotRect.Left, DotTop, DotRect.Right, DotTop + BoxSize);
      end;
      // FillBackground/StrokeBorder take a LOGICAL radius (they Scale() internally),
      // so cap the token (S.BorderRadius, logical) against the dot's LOGICAL half-side.
      // The dot box is P.Scale(TyCheckBoxBox) device wide → logical half = MulDiv(BoxSize,96,APPI) div 2,
      // which is 8 at 96ppi. Default TyRadioButton border-radius:8px → Min(8,8)=8 → circle
      // unchanged; only a SMALLER theme radius squares the corners.
      DotRadiusLogical := TyClampRadius(S.BorderRadius, MulDiv(BoxSize, 96, APPI) div 2);
      P.FillBackground(DotRect, S.Background, DotRadiusLogical, True);
      P.StrokeBorder(DotRect, DotRadiusLogical, S.BorderWidth, S.BorderColor);
      if FChecked then
        TyDrawGlyph(P, ActiveController, DotRect, '--glyph-radio', tgRadioDot, S.TextColor, 2);
      if FWordWrap then
        DrawWrappedCaption(P, Lines, disp, mp, TextRect.Left, TextRect.Right, blockTop,
          ContentRect.Bottom, lineH, S.FontName, ResolveFontSize(S), S.FontWeight,
          CaptionS.TextColor, TextAlign)
      else
        P.DrawText(TextRect, disp, S.FontName, ResolveFontSize(S), S.FontWeight,
          CaptionS.TextColor, TextAlign, tlCenter, True, TyAccelGatePos(mp));
    finally
      Lines.Free;
    end;
    // Focus ring on top, hugging the control's OUTER edge — NOT the themed inward offset,
    // which lands under the indicator box. Frames the whole control and is never clipped.
    if (tpOutline in S.Present) and (S.OutlineWidth > 0) then
      P.StrokeBorder(FullRect, TyEffectiveCorners(S), S.OutlineWidth, S.OutlineColor);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomRadioButton.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomRadioButton.MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
var
  S: TTyStyleSet;
begin
  // 见 TTyCheckBox.MeasureCaption:字体取自 S(圆点那份样式),CaptionS 只给墨色。
  S := CurrentStyle;
  MeasureOneLineCaption(Caption, S.FontName, ResolveFontSize(S), S.FontWeight, APPI,
    AWidth, AHeight);
end;

procedure TTyCustomRadioButton.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, tw, th, boxSize, gap: Integer;
begin
  if FWordWrap then
  begin
    { #422: see TTyCheckBox.CalculatePreferredSize. }
    PreferredWidth := 0;
    PreferredHeight := PreferredHeightAt(Width);
    Exit;
  end;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  MeasureCaption(ppi, tw, th);
  // RenderTo 用的就是这两个令牌;单选钮有自己的一套(--radio-*),别借复选框的。
  boxSize := MulDiv(ActiveController.Metric('--radio-size', TyCheckBoxBox), ppi, 96);
  gap := MulDiv(ActiveController.Metric('--radio-gap', TyCheckBoxGap), ppi, 96);
  if boxSize < 0 then boxSize := 0;
  if gap < 0 then gap := 0;
  // RenderTo 的排布:padding.Left | 圆点 | gap | 标题 | padding.Right。
  PreferredWidth := MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96) + boxSize + gap + tw;
  if PreferredWidth < 1 then PreferredWidth := 1;
  { 只管宽度,高度交给排版方 —— 理由见 TTyCheckBox.CalculatePreferredSize。 }
  PreferredHeight := 0;
end;

procedure TTyCustomRadioButton.DoUpdateSizeConstraints;
{ 见 TTyCheckBox.DoUpdateSizeConstraints —— 同一套推导,只是圆点读的是 --radio-size。 }
var
  S: TTyStyleSet;
  ppi, tw, th, padH, dotSize, prefW, prefH, minH: Integer;
begin
  if csDestroying in ComponentState then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  padH := MulDiv(S.Padding.Top + S.Padding.Bottom, ppi, 96);
  dotSize := MulDiv(ActiveController.Metric('--radio-size', TyCheckBoxBox), ppi, 96);
  if FWordWrap then
  begin
    { #422: see TTyCheckBox.DoUpdateSizeConstraints -- the dot and its gap, the author's lines. }
    Constraints.MinWidth := MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96) + dotSize +
      MulDiv(ActiveController.Metric('--radio-gap', TyCheckBoxGap), ppi, 96);
    minH := WrappedCaptionHeight(ActiveController, Caption, S.FontName, ResolveFontSize(S),
      S.FontWeight, ppi, 0) + padH;
    if dotSize > minH then minH := dotSize;
    Constraints.MinHeight := minH;
    Exit;
  end;
  prefW := 0;
  prefH := 0;
  CalculatePreferredSize(prefW, prefH, True);
  MeasureCaption(ppi, tw, th);
  minH := th + padH;
  if dotSize > minH then minH := dotSize;
  Constraints.MinWidth := prefW;
  Constraints.MinHeight := minH;
end;

procedure TTyCustomRadioButton.SetWordWrap(const AValue: Boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  Invalidate;   // the floor first, then AutoSize -- see TTyCheckBox.SetWordWrap
end;

procedure TTyCustomRadioButton.DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer);
var
  WidthChanged: Boolean;
begin
  WidthChanged := AWidth <> Width;
  inherited DoSetBounds(ALeft, ATop, AWidth, AHeight);
  if WidthChanged and FWordWrap and AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
end;

function TTyCustomRadioButton.PreferredHeightAt(AWidth: Integer): Integer;
var
  S: TTyStyleSet;
  ppi, dotSize, gap, textW, tw, th: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  dotSize := MulDiv(ActiveController.Metric('--radio-size', TyCheckBoxBox), ppi, 96);
  gap := MulDiv(ActiveController.Metric('--radio-gap', TyCheckBoxGap), ppi, 96);
  if FWordWrap then
  begin
    textW := AWidth - MulDiv(S.Padding.Left, ppi, 96) - MulDiv(S.Padding.Right, ppi, 96) -
      dotSize - gap;
    if textW < 1 then textW := 1;
    th := WrappedCaptionHeight(ActiveController, Caption, S.FontName, ResolveFontSize(S),
      S.FontWeight, ppi, textW);
  end
  else
    MeasureCaption(ppi, tw, th);
  Result := th + MulDiv(S.Padding.Top, ppi, 96) + MulDiv(S.Padding.Bottom, ppi, 96);
  if dotSize > Result then Result := dotSize;
end;

procedure TTyCustomRadioButton.TextChanged;
begin
  inherited TextChanged;
  UpdateSizeConstraints;   // 标题换了,地板也换了
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomRadioButton.Invalidate;
begin
  inherited Invalidate;
  { 见 TTyCheckBox.Invalidate:换主题是一个裸 Invalidate,新主题的字体/padding/指示器
    令牌都变了,地板要跟着动(与 AutoSize 无关),AutoSize 还要重新贴合;FRefitting 挡住
    AdjustSize -> SetBounds -> Invalidate 的重入。 }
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


{ #172: an action's Checked drives the check box -- its Checked, as LCL's TButtonActionLink
  drives a TCheckBox. }
function TTyCustomCheckBox.ActionCheckable: Boolean;
begin
  Result := True;
end;

function TTyCustomCheckBox.GetActionChecked: Boolean;
begin
  Result := Checked;
end;

procedure TTyCustomCheckBox.SetActionChecked(AValue: Boolean);
var
  was: Boolean;
begin
  was := FClicksDisabled;
  FClicksDisabled := True;
  try
    Checked := AValue;
  finally
    FClicksDisabled := was;
  end;
end;

function TTyCustomCheckBox.HasActionGroupIndex: Boolean;
begin
  Result := False;
end;

function TTyCustomCheckBox.GetActionGroupIndex: Integer;
begin
  Result := 0;
end;

procedure TTyCustomCheckBox.SetActionGroupIndex(AValue: Integer);
begin
end;

function TTyCustomCheckBox.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TTyCheckActionLink;
end;

procedure TTyCustomCheckBox.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited ActionChange(Sender, CheckDefaults);
  TyApplyActionChecked(Self, Sender, CheckDefaults);
end;

{ #172: an action's Checked and GroupIndex drive the radio button. }
function TTyCustomRadioButton.ActionCheckable: Boolean;
begin
  Result := True;
end;

function TTyCustomRadioButton.GetActionChecked: Boolean;
begin
  Result := FChecked;
end;

procedure TTyCustomRadioButton.SetActionChecked(AValue: Boolean);
var
  was: Boolean;
begin
  was := FClicksDisabled;
  FClicksDisabled := True;
  try
    Checked := AValue;
  finally
    FClicksDisabled := was;
  end;
end;

function TTyCustomRadioButton.HasActionGroupIndex: Boolean;
begin
  Result := True;
end;

function TTyCustomRadioButton.GetActionGroupIndex: Integer;
begin
  Result := FGroupIndex;
end;

procedure TTyCustomRadioButton.SetActionGroupIndex(AValue: Integer);
begin
  GroupIndex := AValue;
end;

function TTyCustomRadioButton.GetActionLinkClass: TControlActionLinkClass;
begin
  Result := TTyCheckActionLink;
end;

procedure TTyCustomRadioButton.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited ActionChange(Sender, CheckDefaults);
  TyApplyActionChecked(Self, Sender, CheckDefaults);
end;

end.
