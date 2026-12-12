unit tyControls.Button;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, LMessages, ExtCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller, tyControls.Animation, tyControls.Accel,
  tyControls.StrConsts;
type
  // Which corner the numeric badge sits in (inset within the button's client rect).
  TTyBadgePosition = (bpTopLeft, bpTopRight, bpBottomLeft, bpBottomRight);
  // Display hook: default text/visibility are computed first, then this may rewrite
  // AText or set AVisible:=False for a custom policy (e.g. hide when AValue < 3).
  TTyBadgeDisplayEvent = procedure(Sender: TObject; AValue: Integer;
    var AText: string; var AVisible: Boolean) of object;

  { #420. What a push button looks like: VCL's TCustomButton.TButtonStyle, value for value, less
    bsSplitButton (that is TTyDropDownButton). bsCommandLink is the Windows command link: an
    arrow (or the button's own image) on the left, a larger caption, and CommandLinkHint as a
    smaller note under it, both wrapping. }
  TTyButtonStyle = (bsPushButton, bsCommandLink);

  TTyCustomButton = class(TTyCustomControl)
  private
    FKeyPress: Word;   // the Space or Enter held down on the focused button, 0 = none (#151)
    FBgAnim: TTyAnimator;
    FAnimationsEnabled: Boolean;
    FTimer: TTimer;
    FDefault: Boolean;
    FCancel: Boolean;
    FRolesUpdateLocked: Boolean;   // while we register with the form (LCL's TCustomButton, #119)
    FModalResult: TModalResult;
    FDown: Boolean;
    FAlignment: TAlignment;
    FShowAccelChar: Boolean;
    FShowBadge: Boolean;
    FRefitting: Boolean;   // guards the AutoSize re-fit in Invalidate against re-entry
    FContentInsetTop, FContentInsetBottom: Integer;   // #241, see ContentInsetTop
    FBadgeValue: Integer;
    FBadgePosition: TTyBadgePosition;
    FOnBadgeDisplay: TTyBadgeDisplayEvent;
    FWordWrap: Boolean;              // #420
    FStyle: TTyButtonStyle;          // #420
    FCommandLinkHint: TCaption;        // #420
    procedure SetWordWrap(AValue: Boolean);
    procedure SetStyle(AValue: TTyButtonStyle);
    procedure SetCommandLinkHint(const AValue: TCaption);
    procedure SetAlignment(AValue: TAlignment);
    procedure SetShowAccelChar(AValue: Boolean);
    procedure SetShowBadge(AValue: Boolean);
    procedure SetBadgeValue(AValue: Integer);
    procedure SetBadgePosition(AValue: TTyBadgePosition);
    procedure EnsureTimer;
    procedure HandleTimer(Sender: TObject);
    function GetBgAnimProgress: Single;
    procedure SetCancel(AValue: Boolean);
    procedure SetDefault(AValue: Boolean);
    // Register/unregister Self as the host form's Default/Cancel control. No-op
    // when there is no parent form yet (e.g. Default/Cancel streamed from the LFM
    // before Parent); Loaded re-applies it once the parent is known.
    procedure RegisterDefaultWithForm;
    procedure RegisterCancelWithForm;
  protected
    { Virtual so a grouped descendant (TTySpeedButton) can make `Down := True` from
      code release its radio siblings, the way a click already does. }
    procedure SetDown(AValue: Boolean); virtual;
    function GetStyleTypeKey: string; override;
    // Inject tysSelected when Down (and enabled), so ':selected' theme rules apply.
    function CurrentStates: TTyStateSet; override;
    // Decide whether/what to draw for the badge. ShowBadge off -> False; else default
    // text ('99+' cap, includes '0') + AVisible:=True, then OnBadgeDisplay may rewrite;
    // True only when visible and the text is non-empty.
    function ResolveBadgeDisplay(out AText: string): Boolean;
    // Paint the badge (if visible) at the chosen corner, inset within AFullRect.
    procedure DrawBadge(P: TTyPainter; const AFullRect: TRect);
    // Draw the button's content within the already-padded AContentRect using the
    // resolved style AStyle. Base draws the centered caption; descendants (glyph /
    // dropdown / colour buttons) override to add a glyph, arrow or swatch, and may
    // call inherited with a narrowed rect to place the caption. The frame, hover
    // bg-fade, states and badge are handled by RenderTo around this hook.
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); virtual;
    { The size the caption actually needs: measured text plus the THEME's padding — the very
      inset RenderTo applies before DrawContent, so what AutoSize reserves and what gets
      drawn cannot drift. Without this a button keeps its designed width and a caption that
      outgrows it (a longer translation, a bigger density, a heavier font) is ellipsised.
      Descendants that draw more than the caption (a glyph, an arrow, a swatch) add their
      slot by overriding and calling inherited first. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { The caption's drawn size in DEVICE px at APPI, mnemonic markers removed. }
    procedure MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
    { The string this button actually DRAWS, and the 1-based index of its mnemonic (0 = none).
      The single place ShowAccelChar is honoured, so measuring and painting can never
      disagree about whether an '&' is a marker or a character. Descendants that draw a
      caption of their own (the colour button) route through here too. }
    procedure ResolveCaptionText(out AText: string; out AMnemonicPos: Integer);
    { The ink this control stacks INSIDE the padded content box, in device px at APPI — the
      vertical half of the floor, the half CalculatePreferredSize deliberately refuses to
      answer (it reports 0 on that axis so nothing negotiates a height with its parent).
      The base is one line of the resolved font; an empty caption still gets a line, so a
      button that is captioned later is not born flat.

      Override it where the control STACKS ink vertically (a ribbon tile's glyph ABOVE its
      caption) or draws something else entirely (a colour swatch instead of the caption). A
      slot that sits BESIDE the caption — a glyph on the left, a drop-down's arrow zone —
      displaces the caption sideways, not downwards: it costs WIDTH, it already lives in
      CalculatePreferredSize, and the floor picks it up from there for free. }
    function MeasureContentHeight(APPI: Integer): Integer; virtual;
    { Clamp the control so it can never be smaller than the content it must draw. The theme's
      --control-height and a hand-set Height are REQUESTS; the font and the padding decide
      what is actually possible, and only the control knows both.

      Constraints, deliberately, and NOT CalculatePreferredSize's height: proposing a height
      makes the control negotiate with its parent, and a button on a TTyToolBar bounced
      against the bar's ButtonHeight until LCL aborted with "ChangeBounds loop detected".
      Constraints clamp inside SetBounds instead, with no negotiation.

      Overrides the base hook rather than declaring its own method: the base's
      UpdateSizeConstraints is the guarded entry point that suppresses this recompute while
      LCL's per-monitor DPI pass is scaling the SAME Constraints (see tyControls.Base.pas).
      Without that, one 100%->250% crossing applied the factor twice and this button went
      29 -> 175 -> 70 px across a there-and-back trip. }
    procedure DoUpdateSizeConstraints; override;
    { #241. True when a box ABoxH tall cannot hold the content and APadSum of vertical
      padding (both device px at APPI), so the padding has to give way. ANeed is the
      content's height: the floor less the border, so no text is measured to answer. }
    function PaddingGivesWay(ABoxH, APadSum, APPI: Integer; const AStyle: TTyStyleSet;
      out ANeed: Integer): Boolean;
    { #241. The top and bottom insets of the content box in a box ABoxH tall: ATop / ABottom
      come in as the style's padding (device px) and go out shared between what the content
      leaves, in their own proportion, when the box is lower than the comfortable height. }
    procedure FitPaddingV(ABoxH, APPI: Integer; const AStyle: TTyStyleSet;
      var ATop, ABottom: Integer);
    { #241. The height of the content box RenderTo hands DrawContent in a box ABoxH tall at
      APPI: ABoxH less the vertical padding, or -- lower than the comfortable height -- the
      content's own height. A descendant that MEASURES by the content box (an icon as tall
      as it, a colour swatch) asks here, so what it measures is what gets drawn. }
    function ContentBoxHeight(ABoxH, APPI: Integer; const AStyle: TTyStyleSet): Integer;
    { The vertical insets RenderTo applied for the DrawContent now running: the padding, or
      what was left of it. For a descendant that paints outside the content box. }
    property ContentInsetTop: Integer read FContentInsetTop;
    property ContentInsetBottom: Integer read FContentInsetBottom;
    { #420. True when the caption is laid out in lines that wrap at the button's width: WordWrap,
      or the command-link style. AutoSize then keeps the width and fits the height to the lines,
      and the width is no longer floored at the caption's one-line width. }
    function WrapsCaption: Boolean;
    { #420. One line of the button's caption in device px at APPI: the theme's --line-height
      when it sets one, else the font's own line box. }
    function CaptionLineHeight(APPI: Integer; const AStyle: TTyStyleSet): Integer;
    { #420. The content's height in device px at APPI when the caption wraps in a content box
      AContentWidth wide -- what an AutoSize button that wraps (WrapsCaption) grows to, less
      its padding. The base: the caption's wrapped lines, or for a command link the caption
      and the note in the text column beside the glyph (or the glyph, when taller). A glyph
      button adds its glyph to the push style's answer. }
    function WrappedContentHeight(APPI: Integer; const AStyle: TTyStyleSet;
      AContentWidth: Integer): Integer; virtual;
    { #420. The command link's glyph edge in device px at APPI: '--commandlink-glyph-size'. A
      glyph button that was given a GlyphSize answers that. }
    function CommandLinkGlyphPx(APPI: Integer): Integer; virtual;
    { #420. Draw the command link's glyph into ARect (layout px) in AColor: an arrow pointing
      the way the text reads. A glyph button draws its own picture there when it has one. }
    procedure DrawCommandLinkGlyph(APainter: TTyPainter; const ARect: TRect;
      AColor: TTyColor); virtual;
    { #420. A button that wraps and sizes itself re-fits its height when its width changes. }
    procedure DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    { Caption changes at runtime route here (CM_TEXTCHANGED); with AutoSize the button must
      re-measure to the new text (mirrors TTyTag / TTyLabel). }
    procedure TextChanged; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { A theme switch arrives as a bare Invalidate, and the new theme's font/padding change the
      width the caption needs — so an AutoSize button must re-fit here too. }
    procedure Invalidate; override;
    procedure Paint; override;
    function DialogChar(var Message: TLMKey): Boolean; override;
    procedure MouseEnter; override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { #151: Space and Enter act on their key-up, once -- held down, auto-repeat
      included, they acted on every key-down. The focus leaving with the key down cancels it. }
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    { #151: the second press of a quick double click is a click too, as on a native button;
      OnDblClick still fires. }
    procedure DblClick; override;
    // VCL-style dialog-key path (CM_DIALOGKEY carries a VK_* CharCode). LCL marks
    // CM_DIALOGKEY "unimplemented" so a real form drives the action methods above,
    // not this handler; it exists so the same routing is exercisable headlessly
    // through the directly-testable WantsDialogKey seam.
    procedure CMDialogKey(var Message: TCMDialogKey); message CM_DIALOGKEY;
    // Steppable animation seam (no wall-clock): advance the hover bg-fade by AMs
    // and return True iff the eased progress changed. Tests drive this directly
    // via an access subclass; the lazy TTimer drives it at runtime.
    function AdvanceAnimation(AMs: Integer): Boolean;
    // Arm the bg-fade toward ATarget without snapping (Progress is left where it
    // is so AdvanceAnimation can interpolate). Test seam only — at runtime the
    // hover path is driven by MouseEnter/MouseLeave + the lazy TTimer.
    procedure ArmBgAnim(ATarget: Single);
    // Raw (un-eased) fade progress, 0..1. Exposed for deterministic tests.
    property BgAnimProgress: Single read GetBgAnimProgress;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    // Re-apply Default/Cancel registration after streaming: if Default/Cancel was
    // loaded from the LFM before Parent was assigned, the setter's GetParentForm
    // returned nil and the registration was dropped — redo it now that the parent
    // form is known (mirrors native re-application in Loaded/CreateWnd).
    procedure Loaded; override;
    { #119, as LCL's TCustomButton: a button set Default or Cancel in code before it had a
      parent registers once it has one; and the form tells the button that lost the role to
      another, so its own Default/Cancel follows instead of staying True and being saved. }
    procedure SetParent(NewParent: TWinControl); override;
    procedure UpdateRolesForForm; override;
    procedure Click; override;
    // LCL-native default/cancel routing. A focused control's Enter/Esc make the
    // owning form invoke ExecuteDefaultAction / ExecuteCancelAction on its
    // DefaultControl / CancelControl (registered by SetDefault/SetCancel below).
    procedure ExecuteDefaultAction; override;
    procedure ExecuteCancelAction; override;
    // Directly-testable dialog-key seam: True iff this button should activate for
    // ACharCode — VK_RETURN when Default, VK_ESCAPE when Cancel. The CMDialogKey
    // handler (and headless tests) route through here.
    function WantsDialogKey(ACharCode: Word): Boolean;
    { #241. The height this button is comfortable at, in device px: one line of content plus
      the style's vertical padding. What a tool bar, a flow panel and a dialog size their
      rows by, and what Constraints.MinHeight used to hold. The constraint is now the HARD
      floor -- one line of content plus the border -- so a height below this one is kept,
      and painted with the padding giving way. }
    function ComfortableHeight: Integer;
    { A push button is a tab stop, exactly as the native TButton is: Tab reaches it and
      Space/Enter presses it (KeyDown below), and TTyCustomControl.MouseDown gates its
      click-to-focus on this flag, so without it a click never moved focus off whatever
      had it. Re-published with default True so a host that wants a particular button OUT
      of the cycle can say TabStop=False in the .lfm and have it STREAM — with the
      inherited `default False` a False was equal to the declared default and silently
      dropped, leaving the constructor's True to win at run time. }
    property TabStop default True;
    // On by default. When enabled and the control has a window handle, hovering
    // fades the background between the normal and hover styles; with no handle
    // (every render test) it snaps, preserving the existing exact-pixel paint tests.
    property AnimationsEnabled: Boolean read FAnimationsEnabled write FAnimationsEnabled default True;
    // Native TButton parity. Default: Enter on the form activates this button.
    // Cancel: Esc activates it. ModalResult: clicking sets the host form's
    // ModalResult (closing a modal dialog).
    property Default: Boolean read FDefault write SetDefault default False;
    property Cancel: Boolean read FCancel write SetCancel default False;
    // VS Code-style persistent selected state: when True, CurrentStates injects
    // tysSelected, triggering the theme's ':selected' rules (e.g. TyButton.ghost:selected).
    // Mutually-exclusive grouping is left to the app, which toggles each button's Down
    // in OnClick (no built-in GroupIndex this round).
    property Down: Boolean read FDown write SetDown default False;
    property ModalResult: TModalResult read FModalResult write FModalResult default mrNone;
    { Horizontal placement of the caption inside the button. taCenter (the default) is the
      push-button look; taLeftJustify is what a vertical navigation rail or a ribbon's file
      menu needs, where icon and label must line up down the left edge. LCL's self-drawn
      button spells it the same way (TCustomSpeedButton.Alignment, buttons.pp:414, also
      default taCenter).
      A glyph button applies this to the caption in the rect LEFT OVER beside the glyph, so
      the glyph stays anchored and only the text moves. }
    property Alignment: TAlignment read FAlignment write SetAlignment default taCenter;
    { On by default: '&' in the caption marks the next character as the Alt accelerator and
      is not drawn. Turn it OFF for a caption that legitimately contains an ampersand --
      'AT&T', 'Save & Close', or any string coming from data -- which otherwise silently
      loses the character AND acquires a stray accelerator. The button then also stops
      answering Alt+letter, because it no longer has one. LCL: buttons.pp:431. }
    property ShowAccelChar: Boolean read FShowAccelChar write SetShowAccelChar default True;
    // Badge: numeric only, >99 shows '99+'. ShowBadge is the master switch; by default
    // it shows even for 0, and OnBadgeDisplay may rewrite the text or set AVisible:=False
    // to hide it. Styled via the TyBadge typeKey theme.
    property ShowBadge: Boolean read FShowBadge write SetShowBadge default False;
    property BadgeValue: Integer read FBadgeValue write SetBadgeValue default 0;
    property BadgePosition: TTyBadgePosition read FBadgePosition write SetBadgePosition default bpBottomRight;
    property OnBadgeDisplay: TTyBadgeDisplayEvent read FOnBadgeDisplay write FOnBadgeDisplay;
    { #420, VCL TButton.WordWrap. On, the caption wraps at the button's width -- at spaces, and
      between any two CJK characters -- and its lines are centred in the button as a block, each
      aligned by Alignment. With AutoSize the button keeps its width and grows (or shrinks) its
      HEIGHT to the lines, and fits again when its width changes; the width is not floored at
      the caption's one-line width any more. Off (the default): one line, as always (authored
      line breaks still break). }
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    { #420, VCL TButton.Style. bsPushButton (the default) is the button as it always was.
      bsCommandLink lays the content out as a Windows command link, inside the same themed
      frame: an arrow on the left (a glyph button's own image, when it has one), the caption in
      a larger font beside it, and CommandLinkHint under the caption in the button's font and a
      muted colour; both wrap at the width, and AutoSize fits the height to them as WordWrap
      does. The look comes from theme tokens -- '--commandlink-caption-grow' (how much larger
      the caption is than the button's font), '--commandlink-note-color', '--commandlink-note-gap',
      '--commandlink-glyph-size', '--commandlink-glyph-gap' -- read through StyleOverride first,
      so one button can be tuned in CSS. For the flat look of Windows' command links, give it
      the 'ghost' StyleClass. }
    property Style: TTyButtonStyle read FStyle write SetStyle default bsPushButton;
    { #420, VCL TButton.CommandLinkHint: the note under the caption of a command link (Style =
      bsCommandLink); a push button does not draw it. }
    property CommandLinkHint: TCaption read FCommandLinkHint write SetCommandLinkHint;
  end;

  { TTyButton publishes TTyCustomButton's properties; everything lives in TTyCustomButton. }
  TTyButton = class(TTyCustomButton)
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
    { Off by default (a designed button keeps the width the .lfm gave it). Switch it on and
      the button WIDENS to hug its caption plus the theme's padding, so a caption that grows
      — a longer translation, a denser scale, a heavier font — lengthens the button instead
      of being ellipsised. Height is left alone (see CalculatePreferredSize): it belongs to
      whoever lays out the row, which is what makes this safe inside a TTyToolBar. }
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
    property AnimationsEnabled;
    property Default;
    property Cancel;
    property Down;
    property ModalResult;
    property Alignment;
    property ShowAccelChar;
    property ShowBadge;
    property BadgeValue;
    property BadgePosition;
    property OnBadgeDisplay;
    property Caption;
    property Align;
    property Anchors;
    property WordWrap;
    property Style;
    property CommandLinkHint;
  end;

{ The badge corner mirrored for a right-to-left button: left <-> right, top/bottom fixed.
  A two-row lookup rather than an if-chain, and public rather than local, for the reason
  LCL's BidiAdjustButtonLayout (buttons.pp:700) is both -- one table is checkable at a
  glance and testable without a painter, where four scattered comparisons are neither.
  AFlip = False is the identity row. }
function TyBidiFlipBadgePosition(APos: TTyBadgePosition; AFlip: Boolean): TTyBadgePosition;
{ #241. The height a row is sized by for AControl: a button's ComfortableHeight; for any
  other control its own floor, Constraints.MinHeight. }
function TyComfortableHeight(AControl: TControl): Integer;
{ #331. A button's padding in device px at APPI, each side converted on its own and rounded as
  TTyPainter.Scale rounds it. The ONE conversion of the button family: RenderTo insets the
  content box by it, and every measure -- the preferred width, the comfortable height, the
  content box a descendant sizes a swatch or an icon by, the split of an arrow part -- adds back
  exactly that. A sum converted in one go is rounded once where the paint rounds twice: at 125 %
  and 175 % a 6 or 10 px padding is a half pixel a side, the two sides came to a pixel more than
  their sum, and a caption the button was sized for to the pixel was drawn ellipsised. }
function TyButtonPaddingPx(const AStyle: TTyStyleSet; APPI: Integer): TRect;

implementation

const
  BidiBadgePos: array[Boolean, TTyBadgePosition] of TTyBadgePosition =
  (
    ( bpTopLeft,  bpTopRight, bpBottomLeft,  bpBottomRight ),
    ( bpTopRight, bpTopLeft,  bpBottomRight, bpBottomLeft  )
  );

function TyBidiFlipBadgePosition(APos: TTyBadgePosition; AFlip: Boolean): TTyBadgePosition;
begin
  Result := BidiBadgePos[AFlip, APos];
end;

function TyButtonPaddingPx(const AStyle: TTyStyleSet; APPI: Integer): TRect;
begin
  if APPI <= 0 then APPI := 96;   // as TTyPainter.BeginPaint takes an unset PPI
  Result.Left := MulDiv(AStyle.Padding.Left, APPI, 96);
  Result.Top := MulDiv(AStyle.Padding.Top, APPI, 96);
  Result.Right := MulDiv(AStyle.Padding.Right, APPI, 96);
  Result.Bottom := MulDiv(AStyle.Padding.Bottom, APPI, 96);
end;

constructor TTyCustomButton.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyAccelRegister(Self);
  // LCL's TWinControl defaults TabStop to False, which for a button means the Space/Enter
  // handling in KeyDown can never fire and a click cannot move focus onto it (see the
  // gate in TTyCustomControl.MouseDown). Every descendant that must stay OUT of the tab
  // cycle turns it back off explicitly (TTySpeedButton; TTyTransfer's rail buttons).
  TabStop := True;
  FAnimationsEnabled := True;
  FAlignment := taCenter;
  FShowAccelChar := True;
  FBadgePosition := bpBottomRight;
  FWordWrap := False;          // #420
  FStyle := bsPushButton;
  // Hover bg-fade animator: rest at 0 (normal), ~120ms full traversal,
  // decelerating. Mirrors the ToggleSwitch knob-slide timing.
  FBgAnim.Progress := 0;
  FBgAnim.Target := 0;
  FBgAnim.DurationMs := 120;
  FBgAnim.Easing := teEaseOutCubic;
  Width := 88;
  Height := TyDensityHeight(ActiveController, 30);
end;

destructor TTyCustomButton.Destroy;
begin
  // FTimer is owned by Self (would be freed by DestroyComponents), but free it
  // explicitly first so the OnTimer callback can never fire mid-teardown.
  FreeAndNil(FTimer);
  TyAccelUnregister(Self);
  inherited Destroy;
end;

{ ---- #420: word wrap and the command link ------------------------------------ }

const
  { The command link's tokens, and what each is when the theme states none. }
  TyCommandLinkCaptionGrowVar = '--commandlink-caption-grow';
  TyCommandLinkCaptionGrow = 3;
  TyCommandLinkNoteColorVar = '--commandlink-note-color';
  TyCommandLinkNoteGapVar = '--commandlink-note-gap';
  TyCommandLinkNoteGap = 2;
  TyCommandLinkGlyphSizeVar = '--commandlink-glyph-size';
  TyCommandLinkGlyphSize = 16;
  TyCommandLinkGlyphGapVar = '--commandlink-glyph-gap';
  TyCommandLinkGlyphGap = 6;

{ AText in lines no wider than AWidthPx (device px) in the given font -- CJK-aware, as a label
  wraps (TyWrapTextCJK) -- and the height of one line: ALineHeightLogical scaled when it is
  set, else the font's own. AWrap False keeps only the breaks the text has. }
procedure ButtonTextLines(const AText, AFontName: string; AFontSize, AWeight, APPI,
  AWidthPx, ALineHeightLogical: Integer; AWrap: Boolean; ALines: TStrings; out ALineH: Integer);
var
  meas: TBitmap;
begin
  ALines.Clear;
  meas := TBitmap.Create;
  try
    meas.SetSize(1, 1);
    TyConfigureMeasureFont(meas.Canvas, AFontName, AFontSize, AWeight, APPI);
    if ALineHeightLogical > 0 then
      ALineH := MulDiv(ALineHeightLogical, APPI, 96)
    else
      ALineH := TyNaturalLineHeight(meas.Canvas);
    if ALineH < 1 then ALineH := 1;
    if AWrap then
    begin
      if AWidthPx < 1 then AWidthPx := 1;
      TyWrapTextCJK(AText, AWidthPx, meas.Canvas, ALines);
    end
    else
      TySplitTextLines(AText, ALines);
  finally
    meas.Free;
  end;
end;

{ ALines one under another from ATop, each ALineH tall, between ALeft and ARight, aligned by
  AAlign; the mnemonic of line AAccelLine underlined at AAccelPos. A line that does not fit
  above ABottom is not drawn -- half a line cut through by the frame reads worse than none --
  except, with AKeepFirst, the first, which is always there (a caption is never blank). }
procedure DrawButtonLines(APainter: TTyPainter; ALines: TStrings; ALeft, ATop, ARight,
  ABottom, ALineH: Integer; const AFontName: string; AFontSize, AWeight: Integer;
  AColor: TTyColor; AAlign: TAlignment; AAccelLine, AAccelPos: Integer; AKeepFirst: Boolean);
var
  i, ap: Integer;
  r: TRect;
begin
  for i := 0 to ALines.Count - 1 do
  begin
    r := Rect(ALeft, ATop + i * ALineH, ARight, ATop + (i + 1) * ALineH);
    if (r.Bottom > ABottom) and ((i > 0) or not AKeepFirst) then Break;
    if i = AAccelLine then ap := TyAccelGatePos(AAccelPos) else ap := 0;
    APainter.DrawText(r, ALines[i], AFontName, AFontSize, AWeight, AColor, AAlign, tlCenter,
      False, ap);
  end;
end;

function TTyCustomButton.WrapsCaption: Boolean;
begin
  Result := FWordWrap or (FStyle = bsCommandLink);
end;

procedure TTyCustomButton.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  { The floor and the preferred size both change: Invalidate re-fits. }
  InvalidatePreferredSize;
  Invalidate;
end;

procedure TTyCustomButton.SetStyle(AValue: TTyButtonStyle);
begin
  if FStyle = AValue then Exit;
  FStyle := AValue;
  InvalidatePreferredSize;
  Invalidate;
end;

procedure TTyCustomButton.SetCommandLinkHint(const AValue: TCaption);
begin
  if FCommandLinkHint = AValue then Exit;
  FCommandLinkHint := AValue;
  if FStyle = bsCommandLink then
  begin
    InvalidatePreferredSize;
    Invalidate;
  end;
end;

function TTyCustomButton.CaptionLineHeight(APPI: Integer; const AStyle: TTyStyleSet): Integer;
var
  lines: TStringList;
begin
  lines := TStringList.Create;
  try
    ButtonTextLines('', AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight, APPI, 0,
      TyLineHeight(ActiveController), False, lines, Result);
  finally
    lines.Free;
  end;
end;

function TTyCustomButton.CommandLinkGlyphPx(APPI: Integer): Integer;
begin
  Result := MulDiv(StyleMetric(TyCommandLinkGlyphSizeVar, TyCommandLinkGlyphSize), APPI, 96);
  if Result < 0 then Result := 0;
end;

type
  { The command link's layout, the one both the paint and the measure read. }
  TTyCommandLinkLayout = record
    Glyph: TRect;          // the glyph's square; empty when it has no size
    TextLeft, TextRight: Integer;
    Top: Integer;          // the caption's first line
    CaptionSize, NoteSize: Integer;   // logical font sizes
    CaptionLineH, NoteLineH, NoteGap: Integer;
    Height: Integer;       // the content's height: the text block, or the glyph when taller
  end;

{ The command link laid out in ABox (device px at APPI): the glyph at the start of the line, the
  text column beside it; ACaption and ANote get their lines at the column's width. AWrap False
  keeps the authored breaks only (the size floor, which must not depend on the width). The
  block is centred in ABox, the glyph level with the caption's first line. }
procedure LayoutCommandLink(AButton: TTyCustomButton; const ABox: TRect; APPI: Integer;
  ARightToLeft, AWrap: Boolean; const AStyle: TTyStyleSet; ACaption, ANote: TStrings;
  out L: TTyCommandLinkLayout); forward;

function TTyCustomButton.WrappedContentHeight(APPI: Integer; const AStyle: TTyStyleSet;
  AContentWidth: Integer): Integer;
var
  lines, note: TStringList;
  disp: string;
  mp, lh: Integer;
  L: TTyCommandLinkLayout;
begin
  lines := TStringList.Create;
  note := TStringList.Create;
  try
    if FStyle = bsCommandLink then
    begin
      LayoutCommandLink(Self, Rect(0, 0, AContentWidth, 0), APPI, False, True, AStyle, lines,
        note, L);
      Result := L.Height;
    end
    else
    begin
      ResolveCaptionText(disp, mp);
      ButtonTextLines(disp, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight, APPI,
        AContentWidth, TyLineHeight(ActiveController), FWordWrap, lines, lh);
      Result := lines.Count * lh;
    end;
  finally
    note.Free;
    lines.Free;
  end;
  if Result < 1 then Result := 1;
end;

procedure TTyCustomButton.DrawCommandLinkGlyph(APainter: TTyPainter; const ARect: TRect;
  AColor: TTyColor);
const
  Arrow: array[Boolean] of TTyGlyphKind = (tgArrowRight, tgArrowLeft);
begin
  if (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  APainter.DrawGlyph(ARect, Arrow[APainter.RightToLeft], AColor, 2, 1);
end;

procedure LayoutCommandLink(AButton: TTyCustomButton; const ABox: TRect; APPI: Integer;
  ARightToLeft, AWrap: Boolean; const AStyle: TTyStyleSet; ACaption, ANote: TStrings;
  out L: TTyCommandLinkLayout);
var
  base, glyphPx, glyphGap, textW, blockH, boxH, mp: Integer;
  disp: string;
begin
  L := Default(TTyCommandLinkLayout);
  base := AButton.ResolveFontSize(AStyle);
  L.CaptionSize := base + AButton.StyleMetric(TyCommandLinkCaptionGrowVar, TyCommandLinkCaptionGrow);
  if L.CaptionSize < 1 then L.CaptionSize := 1;
  L.NoteSize := base;
  glyphPx := AButton.CommandLinkGlyphPx(APPI);
  glyphGap := 0;
  if glyphPx > 0 then
    glyphGap := MulDiv(AButton.StyleMetric(TyCommandLinkGlyphGapVar, TyCommandLinkGlyphGap), APPI, 96);
  if glyphGap < 0 then glyphGap := 0;
  L.NoteGap := MulDiv(AButton.StyleMetric(TyCommandLinkNoteGapVar, TyCommandLinkNoteGap), APPI, 96);
  if L.NoteGap < 0 then L.NoteGap := 0;
  textW := (ABox.Right - ABox.Left) - glyphPx - glyphGap;
  if textW < 1 then textW := 1;
  { The text column: beside the glyph, on the side the text starts from. }
  if ARightToLeft then
  begin
    L.TextLeft := ABox.Left;
    L.TextRight := ABox.Left + textW;
  end
  else
  begin
    L.TextLeft := ABox.Right - textW;
    L.TextRight := ABox.Right;
  end;
  AButton.ResolveCaptionText(disp, mp);
  { The caption's own line box: a theme's --line-height is set for the button's font, not for
    this larger one. }
  ButtonTextLines(disp, AStyle.FontName, L.CaptionSize, AStyle.FontWeight, APPI, textW, 0,
    AWrap, ACaption, L.CaptionLineH);
  if AButton.CommandLinkHint <> '' then
    ButtonTextLines(AButton.CommandLinkHint, AStyle.FontName, L.NoteSize, AStyle.FontWeight,
      APPI, textW, TyLineHeight(AButton.ActiveController), AWrap, ANote, L.NoteLineH)
  else
  begin
    ANote.Clear;
    L.NoteLineH := 0;
  end;
  blockH := ACaption.Count * L.CaptionLineH;
  if ANote.Count > 0 then Inc(blockH, L.NoteGap + ANote.Count * L.NoteLineH);
  L.Height := blockH;
  if glyphPx > L.Height then L.Height := glyphPx;
  { Centred in the box as one; the glyph level with the first line, or from the top when it is
    the taller of the two. }
  boxH := ABox.Bottom - ABox.Top;
  L.Top := ABox.Top + (boxH - L.Height) div 2;
  if L.Top < ABox.Top then L.Top := ABox.Top;
  if glyphPx > 0 then
  begin
    if ARightToLeft then
      L.Glyph.Left := ABox.Right - glyphPx
    else
      L.Glyph.Left := ABox.Left;
    if glyphPx >= L.CaptionLineH then
      L.Glyph.Top := L.Top
    else
      L.Glyph.Top := L.Top + (L.CaptionLineH - glyphPx) div 2;
    L.Glyph.Right := L.Glyph.Left + glyphPx;
    L.Glyph.Bottom := L.Glyph.Top + glyphPx;
  end;
end;

procedure TTyCustomButton.DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer);
var
  widthChanged: Boolean;
begin
  widthChanged := AWidth <> Width;
  inherited DoSetBounds(ALeft, ATop, AWidth, AHeight);
  { The lines -- so the height AutoSize wants -- depend on the width; the label's idiom, and it
    settles once AdjustSize leaves the width as it is (a wrapping button never asks for one). }
  if widthChanged and WrapsCaption and AutoSize and not (csLoading in ComponentState) then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
end;

procedure TTyCustomButton.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Invalidate;
end;

procedure TTyCustomButton.SetShowAccelChar(AValue: Boolean);
begin
  if FShowAccelChar = AValue then Exit;
  FShowAccelChar := AValue;
  { The displayed string just changed length ('Save & Close' is two characters wider than
    'Save  Close'), so an AutoSize button has to re-fit and the size floor has to move.
    Invalidate already does both (see there). }
  Invalidate;
end;

procedure TTyCustomButton.ResolveCaptionText(out AText: string; out AMnemonicPos: Integer);
begin
  if FShowAccelChar then
    TyParseMnemonic(Caption, AText, AMnemonicPos)
  else
  begin
    // Literal: every character is drawn, including '&', and there is no mnemonic to
    // underline. 0 is TyParseMnemonic's own "no mnemonic" value, so DrawText's gate is fed
    // the same sentinel it would get from a caption that simply had no '&'.
    AText := Caption;
    AMnemonicPos := 0;
  end;
end;

function TTyCustomButton.DialogChar(var Message: TLMKey): Boolean;
begin
  { No mnemonic parsing means no mnemonic: a button showing 'AT&T' literally must not also
    answer Alt+T, or the escape hatch would only fix half the bug. }
  if IsEnabled and FShowAccelChar and TyShownInForm(Self) and TyIsAccelKey(Message, Caption) then
  begin
    Click;
    Exit(True);
  end;
  Result := inherited DialogChar(Message);
end;

procedure TTyCustomButton.Click;
var
  Form: TCustomForm;
begin
  if not IsEnabled then Exit;
  // Set the host form's ModalResult BEFORE OnClick (native TButton semantics,
  // buttons.inc:160-170). This lets an OnClick handler veto/override the close by
  // writing Form.ModalResult := mrNone; doing it after would clobber the handler.
  if FModalResult <> mrNone then
  begin
    Form := GetParentForm(Self);
    if Form <> nil then
      Form.ModalResult := FModalResult;
  end;
  inherited Click;  // OnClick may now veto by resetting Form.ModalResult
end;

procedure TTyCustomButton.RegisterDefaultWithForm;
var
  Form: TCustomForm;
begin
  // Register/unregister with the host form so its Enter handling routes here.
  Form := GetParentForm(Self);
  if Form <> nil then
  begin
    FRolesUpdateLocked := True;
    try
      if FDefault then
        Form.DefaultControl := Self
      else if Form.DefaultControl = Self then
        Form.DefaultControl := nil;
    finally
      FRolesUpdateLocked := False;
    end;
  end;
end;

procedure TTyCustomButton.RegisterCancelWithForm;
var
  Form: TCustomForm;
begin
  // Register/unregister with the host form so its Esc handling routes here.
  Form := GetParentForm(Self);
  if Form <> nil then
  begin
    FRolesUpdateLocked := True;
    try
      if FCancel then
        Form.CancelControl := Self
      else if Form.CancelControl = Self then
        Form.CancelControl := nil;
    finally
      FRolesUpdateLocked := False;
    end;
  end;
end;

procedure TTyCustomButton.SetParent(NewParent: TWinControl);
var
  Form: TCustomForm;
begin
  { Leaving a form: it keeps no role pointing at us. Locked, so the button keeps its own
    Default/Cancel for the form it goes to. }
  Form := GetParentForm(Self);
  if (Form <> nil) and (NewParent <> Parent) then
  begin
    FRolesUpdateLocked := True;
    try
      if Form.DefaultControl = Self then Form.DefaultControl := nil;
      if Form.CancelControl = Self then Form.CancelControl := nil;
    finally
      FRolesUpdateLocked := False;
    end;
  end;
  inherited SetParent(NewParent);
  if not (csLoading in ComponentState) then
  begin
    if FDefault then RegisterDefaultWithForm;
    if FCancel then RegisterCancelWithForm;
  end;
end;

procedure TTyCustomButton.UpdateRolesForForm;
var
  Form: TCustomForm;
  roles: TControlRolesForForm;
begin
  if FRolesUpdateLocked then Exit;
  Form := GetParentForm(Self);
  if Form = nil then Exit;   // not on a form: keep the settings
  roles := Form.GetRolesForControl(Self);
  Default := crffDefault in roles;
  Cancel := crffCancel in roles;
end;

procedure TTyCustomButton.Loaded;
begin
  inherited Loaded;
  // Parent is assigned by now; re-apply registration dropped during streaming
  // (Default/Cancel set before Parent => GetParentForm was nil in the setter).
  if FDefault then RegisterDefaultWithForm;
  if FCancel then RegisterCancelWithForm;
end;

procedure TTyCustomButton.SetDefault(AValue: Boolean);
begin
  if FDefault = AValue then Exit;
  FDefault := AValue;
  RegisterDefaultWithForm;
end;

procedure TTyCustomButton.SetCancel(AValue: Boolean);
begin
  if FCancel = AValue then Exit;
  FCancel := AValue;
  RegisterCancelWithForm;
end;

procedure TTyCustomButton.SetDown(AValue: Boolean);
begin
  if FDown = AValue then Exit;
  FDown := AValue;
  Invalidate;
end;

function TTyCustomButton.CurrentStates: TTyStateSet;
begin
  Result := inherited CurrentStates;   // hover/active/focused/disabled, or normal
  // Enabled=False makes inherited return [tysDisabled] only; disabled wins, so we
  // never layer selected on top of it. Otherwise Down adds the resting selected state.
  if FDown and IsEnabled then
  begin
    Include(Result, tysSelected);
    Exclude(Result, tysNormal);
  end;
end;

procedure TTyCustomButton.SetShowBadge(AValue: Boolean);
begin
  if FShowBadge = AValue then Exit;
  FShowBadge := AValue;
  Invalidate;
end;

procedure TTyCustomButton.SetBadgeValue(AValue: Integer);
begin
  if FBadgeValue = AValue then Exit;
  FBadgeValue := AValue;
  if FShowBadge then Invalidate;
end;

procedure TTyCustomButton.SetBadgePosition(AValue: TTyBadgePosition);
begin
  if FBadgePosition = AValue then Exit;
  FBadgePosition := AValue;
  if FShowBadge then Invalidate;
end;

function TTyCustomButton.ResolveBadgeDisplay(out AText: string): Boolean;
var vis: Boolean;
begin
  Result := False;
  AText := '';
  if not FShowBadge then Exit;
  if FBadgeValue > 99 then AText := rsBadgeOverflow else AText := IntToStr(FBadgeValue);
  vis := True;   // default: show (including '0'); the event may override
  if Assigned(FOnBadgeDisplay) then FOnBadgeDisplay(Self, FBadgeValue, AText, vis);
  Result := vis and (AText <> '');
end;

procedure TTyCustomButton.DrawBadge(P: TTyPainter; const AFullRect: TRect);
var
  S: TTyStyleSet;
  txt: string;
  fs, fw, padX, padY, tw, bh, bw, inset, minSize, x, y, half, themedR, rLogical: Integer;
  szH, szW: TSize;
  badgeRect: TRect;
begin
  if not ResolveBadgeDisplay(txt) then Exit;
  S := ActiveController.Model.ResolveStyle('TyBadge', '', []);
  if not (tpBackground in S.Present) then Exit;   // no theme key -> nothing to draw
  fs := ResolveFontSize(S);
  fw := S.FontWeight;
  // Height from a stable reference glyph ('0'); width from the actual text.
  szH := P.MeasureText('0', S.FontName, fs, fw);
  szW := P.MeasureText(txt, S.FontName, fs, fw);
  padX := P.Scale(S.Padding.Left);
  padY := P.Scale(S.Padding.Top);
  // Both metrics are theme tokens (TTyBadge resolves the SAME two the same way, so the
  // built-in and standalone badges retune together and cannot drift).
  minSize := ActiveController.Metric(TyBadgeMinSizeVar, TyBadgeMinSize);
  if minSize < 1 then minSize := 1;
  bh := szH.cy + 2 * padY;
  if bh < P.Scale(minSize) then bh := P.Scale(minSize);  // degenerate-measure floor: stay visible
  tw := szW.cx;
  bw := tw + 2 * padX;
  if bw < bh then bw := bh;                     // single glyph -> near-circle
  inset := ActiveController.Metric(TyBadgeInsetVar, TyBadgeInset);
  if inset < 0 then inset := 0;
  inset := P.Scale(inset);
  { MIRRORING: the badge names a corner, and a corner has a reading-order meaning -- the
    default bpBottomRight is "the trailing corner", which is bottom-LEFT on a right-to-left
    form. Flipped here rather than stored flipped, exactly as Alignment is. The vertical
    half never moves; only the horizontal half has a reading direction. }
  case TyBidiFlipBadgePosition(FBadgePosition, P.RightToLeft) of
    bpTopLeft:     begin x := AFullRect.Left  + inset;       y := AFullRect.Top    + inset;       end;
    bpTopRight:    begin x := AFullRect.Right - inset - bw;  y := AFullRect.Top    + inset;       end;
    bpBottomLeft:  begin x := AFullRect.Left  + inset;       y := AFullRect.Bottom - inset - bh;  end;
    bpBottomRight: begin x := AFullRect.Right - inset - bw;  y := AFullRect.Bottom - inset - bh;  end;
  else
    begin x := AFullRect.Right - inset - bw; y := AFullRect.Bottom - inset - bh; end;
  end;
  badgeRect := Rect(x, y, x + bw, y + bh);
  // Pill by default (half-height radius); honour a smaller themed radius if set.
  // FillBackground takes a LOGICAL radius and Scales it, so unscale the device half.
  half := P.Unscale(bh div 2);
  themedR := TyEffectiveCorners(S).TL;
  if themedR <= 0 then rLogical := half
  else rLogical := TyClampRadius(themedR, half);
  P.FillBackground(badgeRect, S.Background, TyUniformCorners(rLogical));
  // Anti-clip breathing room. The pill is sized to MeasureText, but some widgetsets (notably
  // LCL-Qt6) render small bold glyphs a hair larger than they measure; DrawText clips to its rect,
  // so the digit edges get shaved -> the number looks cut off and the clipped AA edges read as
  // blurry (TyBadge padding is 0px vertically, so the height is especially tight). Inflate ONLY the
  // text's clip rect by 1px each side: the centred text stays on the same point and the pill
  // geometry is unchanged, so Windows / headless render byte-identically (their measure == render,
  // so nothing was at the clip boundary).
  Dec(badgeRect.Left, P.Scale(1));  Dec(badgeRect.Top, P.Scale(1));
  Inc(badgeRect.Right, P.Scale(1)); Inc(badgeRect.Bottom, P.Scale(1));
  // ASmallCrisp: on Linux/macOS the digits are supersampled (BGRA otherwise renders small bold
  // text soft there); Windows ignores the flag and renders identically to before.
  P.DrawText(badgeRect, txt, S.FontName, fs, fw, S.TextColor, taCenter, tlCenter, False, 0, True);
end;

function TTyCustomButton.WantsDialogKey(ACharCode: Word): Boolean;
begin
  Result := (FDefault and (ACharCode = VK_RETURN)) or
            (FCancel  and (ACharCode = VK_ESCAPE));
end;

procedure TTyCustomButton.ExecuteDefaultAction;
begin
  if FDefault then
    Click
  else
    inherited ExecuteDefaultAction;
end;

procedure TTyCustomButton.ExecuteCancelAction;
begin
  if FCancel then
    Click
  else
    inherited ExecuteCancelAction;
end;

procedure TTyCustomButton.CMDialogKey(var Message: TCMDialogKey);
begin
  if WantsDialogKey(Message.CharCode) then
  begin
    if IsEnabled then Click;
    Message.Result := 1;  // handled
  end
  else
    inherited;
end;

procedure TTyCustomButton.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  { Held down it only waits; the key-up clicks. Enter is taken here too, so the button it
    clicks is the focused one, not the form's default button. }
  if (Key = VK_SPACE) or (Key = VK_RETURN) then
  begin
    FKeyPress := Key;
    Key := 0;
  end;
end;

procedure TTyCustomButton.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key <> 0) and (Key = FKeyPress) then
  begin
    FKeyPress := 0;
    Key := 0;
    Click;            // Click already guards Enabled and fires OnClick
  end;
end;

procedure TTyCustomButton.DoExit;
begin
  FKeyPress := 0;
  inherited DoExit;
end;

procedure TTyCustomButton.DblClick;
begin
  { LCL does not mark a double click's press csClicked, so its button-up clicked nothing and
    the second of two quick clicks was lost. Marked here, the button-up clicks as the first
    one's did -- inside the control only. }
  ControlState := ControlState + [csClicked];
  inherited DblClick;
end;

function TTyCustomButton.GetStyleTypeKey: string;
begin
  Result := 'TyButton';
end;

procedure TTyCustomButton.EnsureTimer;
begin
  if FTimer = nil then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Enabled := False;
    FTimer.Interval := 16;  // ~60fps
    FTimer.OnTimer := @HandleTimer;
  end;
end;

procedure TTyCustomButton.HandleTimer(Sender: TObject);
begin
  if AdvanceAnimation(FTimer.Interval) then
    Invalidate;
  if not FBgAnim.Running then
    FTimer.Enabled := False;
end;

function TTyCustomButton.AdvanceAnimation(AMs: Integer): Boolean;
begin
  Result := FBgAnim.Advance(AMs);
end;

procedure TTyCustomButton.ArmBgAnim(ATarget: Single);
begin
  FBgAnim.Target := ATarget;
end;

function TTyCustomButton.GetBgAnimProgress: Single;
begin
  Result := FBgAnim.Progress;
end;

procedure TTyCustomButton.MouseEnter;
begin
  inherited MouseEnter;  // sets FHover := True; Invalidate
  FBgAnim.Target := 1;
  if FAnimationsEnabled and HandleAllocated then
  begin
    // Animate: keep the current raw progress and let the lazy TTimer step the
    // fade toward the hover target. Only reachable with a real window handle.
    EnsureTimer;
    FTimer.Enabled := True;
  end
  else
    // Headless (no window handle) or animations off: snap so paint is correct
    // immediately. Because every render test runs handle-less, this keeps the
    // existing exact-pixel button tests green regardless of the default.
    FBgAnim.SetTargetImmediate(1);
end;

procedure TTyCustomButton.MouseLeave;
begin
  inherited MouseLeave;  // sets FHover := False; Invalidate
  FBgAnim.Target := 0;
  if FAnimationsEnabled and HandleAllocated then
  begin
    EnsureTimer;
    FTimer.Enabled := True;
  end
  else
    FBgAnim.SetTargetImmediate(0);
end;

procedure TTyCustomButton.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, NormalS, HoverS: TTyStyleSet;
  ContentRect, BadgeArea, Pad: TRect;
  Eased: Single;
begin
  P := TTyPainter.Create;
  try
    { MIRRORING for the whole button family, armed once here because every descendant paints
      through this RenderTo and overrides only DrawContent. For a plain button it costs
      nothing visible: Alignment defaults to taCenter and BidiFlipAlignment leaves taCenter
      alone, so the overwhelming majority of buttons render byte-identically either way --
      only one that was explicitly left- or right-aligned moves. The descendants that DO
      have sides (glyph slot, colour swatch) read APainter.RightToLeft in their DrawContent.
      The button has no internal hit test: the whole face is one click target.
      EXCEPTION, deliberate: TTyDropDownButton splits that face into caption + arrow zone and
      hit-tests the split (TyDropArrowHit, tyControls.DropButtons.pas:170). Its arrow stays
      on the right for now -- mirroring the paint without the hit test is the "drawn right,
      answers left" bug this library has already been bitten by three times. }
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    S := CurrentStyle;
    Eased := FBgAnim.Eased;
    // When mid-fade, blend the normal-state and hover-state background colours.
    // Resolving both explicitly keeps the maths independent of FHover and lets
    // the eased animator drive the visible colour. At Eased=0 this is exactly
    // the normal background; at Eased=1 exactly the hover background.
    if (Eased > 0) and (Eased < 1) and (S.Background.Kind = tfkSolid) then
    begin
      // Resting end = the current state set MINUS hover (a selected button rests on
      // its :selected bg, a plain one on :normal); hover end = current state PLUS hover.
      // Alpha participates in the lerp (ghost's transparent rest -> opaque hover fade).
      NormalS := ActiveController.Model.ResolveStyle(GetStyleTypeKey, StyleClass, CurrentStates - [tysHover]);
      HoverS  := ActiveController.Model.ResolveStyle(GetStyleTypeKey, StyleClass, CurrentStates + [tysHover]);
      if (NormalS.Background.Kind = tfkSolid) and (HoverS.Background.Kind = tfkSolid) then
        S.Background.Color := TyLerpColor(NormalS.Background.Color, HoverS.Background.Color, Eased);
    end;
    ContentRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    // Fill the parent's OPAQUE surface first, so a transparent/ghost background (and the
    // gaps outside the rounded frame) show the parent — not the Win10 DWM sheet-of-glass,
    // which otherwise bleeds through a windowed button and washes white on deactivate.
    TyFillParentBg(Self, P, ContentRect, S);
    DrawFrame(P, ContentRect, S);
    BadgeArea := ContentRect;   // full client rect for badge positioning (pre-padding)
    { Inset content by all four padding sides -- in the conversion the measures add back
      (#331). #241: in a box lower than the comfortable height the top and bottom padding give
      way, so the content keeps its own height. }
    Pad := TyButtonPaddingPx(S, P.PPI);
    FContentInsetTop := Pad.Top;
    FContentInsetBottom := Pad.Bottom;
    FitPaddingV(ContentRect.Bottom - ContentRect.Top, APPI, S, FContentInsetTop,
      FContentInsetBottom);
    ContentRect := Rect(
      ContentRect.Left   + Pad.Left,
      ContentRect.Top    + FContentInsetTop,
      ContentRect.Right  - Pad.Right,
      ContentRect.Bottom - FContentInsetBottom
    );
    DrawContent(P, ContentRect, S);
    DrawBadge(P, BadgeArea);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

function TTyCustomButton.MeasureContentHeight(APPI: Integer): Integer;
var
  tw, th: Integer;
  cap, note: TStringList;
  L: TTyCommandLinkLayout;
begin
  { #420: a command link's floor is its glyph, or its caption and note with only the breaks
    they were written with -- the width cannot take one away, so it is the same at any width. }
  if FStyle = bsCommandLink then
  begin
    cap := TStringList.Create;
    note := TStringList.Create;
    try
      LayoutCommandLink(Self, Rect(0, 0, 0, 0), APPI, False, False, CurrentStyle, cap, note, L);
      Result := L.Height;
    finally
      note.Free;
      cap.Free;
    end;
    if Result < 1 then Result := 1;
    Exit;
  end;
  // A push button is a single centred caption: one line of the resolved font, and no more.
  // With WordWrap too: wrapping only adds lines at a width, and the floor is not the width's.
  MeasureCaption(APPI, tw, th);
  Result := th;
end;

procedure TTyCustomButton.DoUpdateSizeConstraints;
var
  S: TTyStyleSet;
  ppi, borderV, pw, ph: Integer;
begin
  if csDestroying in ComponentState then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  { HEIGHT — the axis CalculatePreferredSize answers 0 on (see there), so it is computed
    here. #241: the HARD floor, the stacked ink plus the border. It used to be the ink plus
    the top and bottom padding, which is the height a button is comfortable at
    (ComfortableHeight) but not the least it can be: the padding can give way (RenderTo),
    the ink cannot. A form that stores a lower button -- LCL's TButton is 25 px -- keeps it.
    Set FIRST: the width below may be measured from the content box (an icon as tall as
    it), and that box stands on this floor (PaddingGivesWay). }
  borderV := 0;
  if TyBorderVisible(S) then borderV := 2 * MulDiv(S.BorderWidth, ppi, 96);
  Constraints.MinHeight := MeasureContentHeight(ppi) + borderV;
  { WIDTH — ask the control what it would want if it were auto-sizing, i.e. run the very
    method that measures its own content beside the code that draws it. Going through
    CalculatePreferredSize is what keeps the floor honest for every descendant without each
    of them restating its geometry: a split button's arrow zone, a glyph button's icon slot
    and gap, a colour button's swatch and hex are all already measured there, so the minimum
    physically cannot drift away from the paint. }
  pw := 0;
  ph := 0;
  CalculatePreferredSize(pw, ph, True);
  if pw < 0 then pw := 0;
  Constraints.MinWidth := pw;
end;

function TTyCustomButton.ComfortableHeight: Integer;
var
  S: TTyStyleSet;
  ppi, padV, borderV: Integer;
  pad: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  pad := TyButtonPaddingPx(S, ppi);   // #331: the insets RenderTo takes, not their sum rounded once
  padV := pad.Top + pad.Bottom;
  borderV := 0;
  if TyBorderVisible(S) then borderV := 2 * MulDiv(S.BorderWidth, ppi, 96);
  { From the floor, which is the content plus the border and is there from the day the
    button is made: no text is measured again for a container that asks every tool on
    every layout pass. }
  Result := Constraints.MinHeight - borderV + padV;
end;

function TTyCustomButton.PaddingGivesWay(ABoxH, APadSum, APPI: Integer;
  const AStyle: TTyStyleSet; out ANeed: Integer): Boolean;
var
  fontPPI, borderV: Integer;
begin
  fontPPI := Font.PixelsPerInch;
  if fontPPI <= 0 then fontPPI := 96;
  borderV := 0;
  if TyBorderVisible(AStyle) then borderV := 2 * MulDiv(AStyle.BorderWidth, fontPPI, 96);
  ANeed := MulDiv(Constraints.MinHeight - borderV, APPI, fontPPI);
  Result := (APadSum > 0) and (ABoxH < APadSum + ANeed);
end;

procedure TTyCustomButton.FitPaddingV(ABoxH, APPI: Integer; const AStyle: TTyStyleSet;
  var ATop, ABottom: Integer);
var
  sum, need, spare: Integer;
begin
  sum := ATop + ABottom;
  if not PaddingGivesWay(ABoxH, sum, APPI, AStyle, need) then Exit;
  spare := ABoxH - need;
  if spare < 0 then spare := 0;
  ATop := MulDiv(spare, ATop, sum);
  ABottom := spare - ATop;
end;

function TTyCustomButton.ContentBoxHeight(ABoxH, APPI: Integer;
  const AStyle: TTyStyleSet): Integer;
var
  sum, need: Integer;
  pad: TRect;
begin
  pad := TyButtonPaddingPx(AStyle, APPI);   // #331: the insets RenderTo takes
  sum := pad.Top + pad.Bottom;
  if PaddingGivesWay(ABoxH, sum, APPI, AStyle, need) then
    Result := need
  else
    Result := ABoxH - sum;
end;

function TyComfortableHeight(AControl: TControl): Integer;
begin
  if AControl is TTyCustomButton then
    Result := TTyCustomButton(AControl).ComfortableHeight
  else
    Result := AControl.Constraints.MinHeight;
end;

procedure TTyCustomButton.TextChanged;
begin
  inherited TextChanged;
  UpdateSizeConstraints;
  // The new caption needs a different width, so an auto-sized button must re-fit.
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomButton.Invalidate;
begin
  inherited Invalidate;
  { A theme switch reaches every control as a bare Invalidate (TTyStyleController broadcasts
    one to each registered control), and the new theme brings a different font and padding —
    so the width an AutoSize button needs changed too. Without re-fitting here the button
    keeps the old theme's width and the caption is ellipsised, which is exactly what the
    demo's tool-bar buttons did when it switched to the antdesign skin.
    TTyBadge re-measures from its own Invalidate override for the same reason.
    FRefitting guards the re-entry: AdjustSize -> SetBounds -> Invalidate would recurse. }
  if not FRefitting and not (csDestroying in ComponentState) then
  begin
    FRefitting := True;
    try
      { The theme decides the font and the padding, so a theme switch moves the floor too. }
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

procedure TTyCustomButton.MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
var
  S: TTyStyleSet;
  Meas: TBitmap;
  disp: string;
  mp, rw: Integer;
begin
  S := CurrentStyle;
  // Measure the string DrawContent will draw: with ShowAccelChar on the '&' markers are
  // not drawn and must not be measured, with it off they are both.
  ResolveCaptionText(disp, mp);
  { Measure the BLOCK, not one line: a caption may carry authored breaks
    (Caption := '你好' + #13#10 + '世界'), and DrawContent now renders them, so the size floor
    has to cover every line or the second one is what gets clipped. TyMeasureTextBlock is the
    shared measurement the label uses too, so the two can never disagree; for a caption with
    no break it returns exactly the single line this used to compute by hand. }
  TyMeasureTextBlock(disp, S.FontName, ResolveFontSize(S), S.FontWeight, APPI,
    0, TyLineHeight(ActiveController), AWidth, AHeight);
  { ...and then ask the RENDERER, because the renderer is the one that decides whether the
    caption fits. TyMeasureTextBlock measures on an LCL canvas; DrawTextLine ellipsises
    against TBGRABitmap.TextSize, and the two round differently -- one pixel was enough to
    make an AutoSize '&New' render "Ne..." while '&Open' beside it, where the two agreed
    exactly, was fine. Taking the larger closes the gap in the only direction that matters:
    a button is never sized smaller than the text it is about to draw. It cannot shrink any
    existing button (Max never lowers AWidth) and it costs one font-metrics call on a size
    floor, not on a paint. }
  rw := TyMeasureRenderedTextWidth(disp, S.FontName, ResolveFontSize(S), S.FontWeight, APPI);
  if rw > AWidth then AWidth := rw;
  if AWidth < 0 then AWidth := 0;
  if AHeight < 1 then AHeight := 1;
end;

procedure TTyCustomButton.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, tw, th, cw, borderV: Integer;
  pad: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  pad := TyButtonPaddingPx(S, ppi);
  { #420. A caption that wraps takes the width it is given and wraps in it: no width is asked
    for (0 -- LCL keeps the width, and the DPI pass scales it), and the height is the lines'.
    Only for a button that wraps: a push button's height stays its row's (see below). }
  if WrapsCaption then
  begin
    cw := Width - pad.Left - pad.Right;
    if cw < 1 then cw := 1;
    th := WrappedContentHeight(ppi, S, cw);
    borderV := 0;
    if TyBorderVisible(S) then borderV := 2 * MulDiv(S.BorderWidth, ppi, 96);
    PreferredWidth := 0;
    PreferredHeight := th + pad.Top + pad.Bottom;
    if PreferredHeight < th + borderV then PreferredHeight := th + borderV;
    Exit;
  end;
  MeasureCaption(ppi, tw, th);
  { The SAME padding RenderTo insets ContentRect by before handing it to DrawContent, side by
    side in its own conversion (#331): the sum rounded once was a pixel short at 125 % and
    175 %, and the caption the button was sized for came out ellipsised. }
  PreferredWidth := tw + pad.Left + pad.Right;
  if PreferredWidth < 1 then PreferredWidth := 1;
  { WIDTH ONLY — 0 is LCL's "no preference on this axis", so the button keeps its height.
    A button grows sideways to fit a longer caption; its height is a LAYOUT decision, owned
    by whoever arranges the row. Proposing a height as well makes the button fight any
    container that pins one: TTyToolBar sizes every child to its ButtonHeight, so a button
    asking for a taller one bounced between the two forever and LCL aborted with
    "TControl.ChangeBounds loop detected". Callers who want the caption's natural height can
    read it from MeasureCaption plus the style's vertical padding. }
  PreferredHeight := 0;
end;

procedure TTyCustomButton.DrawContent(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
var
  disp: string;
  mp, lh, accLine, accPos, lineTop: Integer;
  lines, note: TStringList;
  L: TTyCommandLinkLayout;
  noteColor: TTyColor;
begin
  ResolveCaptionText(disp, mp);
  if FStyle = bsCommandLink then
  begin
    { #420. The glyph, the caption in its larger font, and the note under it in the muted
      colour -- disabled, the note takes the disabled text colour as the caption does. }
    lines := TStringList.Create;
    note := TStringList.Create;
    try
      LayoutCommandLink(Self, AContentRect, APainter.PPI, APainter.RightToLeft, True, AStyle,
        lines, note, L);
      DrawCommandLinkGlyph(APainter, L.Glyph, AStyle.TextColor);
      TyAccelPosInLines(disp, mp, lines, accLine, accPos);
      { taLeftJustify: the painter turns it round for a right-to-left button. }
      DrawButtonLines(APainter, lines, L.TextLeft, L.Top, L.TextRight, AContentRect.Bottom,
        L.CaptionLineH, AStyle.FontName, L.CaptionSize, AStyle.FontWeight, AStyle.TextColor,
        taLeftJustify, accLine, accPos, True);
      if note.Count > 0 then
      begin
        if IsEnabled then
          noteColor := StyleColor(TyCommandLinkNoteColorVar, AStyle.TextColor)
        else
          noteColor := AStyle.TextColor;
        lineTop := L.Top + lines.Count * L.CaptionLineH + L.NoteGap;
        DrawButtonLines(APainter, note, L.TextLeft, lineTop, L.TextRight, AContentRect.Bottom,
          L.NoteLineH, AStyle.FontName, L.NoteSize, AStyle.FontWeight, noteColor,
          taLeftJustify, -1, 0, False);
      end;
    finally
      note.Free;
      lines.Free;
    end;
    Exit;
  end;
  if FWordWrap then
  begin
    { #420. The lines at the content's width, centred in it as one block, each by Alignment. }
    lines := TStringList.Create;
    try
      ButtonTextLines(disp, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
        APainter.PPI, AContentRect.Right - AContentRect.Left, TyLineHeight(ActiveController),
        True, lines, lh);
      TyAccelPosInLines(disp, mp, lines, accLine, accPos);
      lineTop := AContentRect.Top + ((AContentRect.Bottom - AContentRect.Top) - lines.Count * lh) div 2;
      if lineTop < AContentRect.Top then lineTop := AContentRect.Top;
      DrawButtonLines(APainter, lines, AContentRect.Left, lineTop, AContentRect.Right,
        AContentRect.Bottom, lh, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
        AStyle.TextColor, FAlignment, accLine, accPos, True);
    finally
      lines.Free;
    end;
    Exit;
  end;
  { AMultiLine: an authored break in the caption really renders. Costs nothing when there is
    none -- the painter early-outs to the identical single-line path, mnemonic and all. }
  APainter.DrawText(AContentRect, disp, AStyle.FontName, ResolveFontSize(AStyle),
    AStyle.FontWeight, AStyle.TextColor, FAlignment, tlCenter, True, TyAccelGatePos(mp),
    False, True, TyLineHeight(ActiveController));
end;

procedure TTyCustomButton.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
