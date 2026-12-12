unit tyControls.TyLabel;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Controls, Graphics, LCLType, LMessages,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.Accel;
type
  { #423: where a label puts '...' when its text does not fit -- VCL's TEllipsisPosition
    (Vcl.StdCtrls; LCL's TLabel has none, it only skips the VCL property when reading a form).
    Own identifiers, as the track bar's enums have, so a unit that also uses VCL-ported code has
    no clash.
      tepNone          the text is clipped at the label's edge (what a label always did);
      tepEndEllipsis   the end goes: 'This caption is too l...';
      tepWordEllipsis  the end goes at a word boundary: 'This caption is...' (between two CJK
                       characters too, since CJK text has no spaces); a first word too long for
                       the label is cut like tepEndEllipsis;
      tepPathEllipsis  the middle goes and the last path segment stays:
                       'C:\Program...\file.txt'; text without '\' or '/' loses its middle.
    With WordWrap (or line breaks in the caption), the lines that do not fit below the label's
    bottom are dropped and the last line shown ends in '...' -- cut at a word boundary for
    tepWordEllipsis, at a character otherwise. }
  TTyEllipsisPosition = (tepNone, tepPathEllipsis, tepEndEllipsis, tepWordEllipsis);
  { The width of AText in pixels, as the caller draws it -- the measuring half of
    TyFitEllipsis, so the fitting can be tested with any font, or none. }
  TTyTextWidthFunc = function(const AText: string): Integer of object;

  TTyCustomLabel = class(TTyGraphicControl)
  private
    FAlignment: TAlignment;
    FLayout: TTextLayout;
    FWordWrap: Boolean;
    FTransparent: Boolean;
    FFocusControl: TWinControl;
    FEllipsisPosition: TTyEllipsisPosition;
    FShowAccelChar: Boolean;
    FRefitting: Boolean;   // guards the size-floor refresh in Invalidate against re-entry
    procedure SetAlignment(AValue: TAlignment);
    procedure SetLayout(AValue: TTextLayout);
    procedure SetWordWrap(AValue: Boolean);
    procedure SetTransparent(AValue: Boolean);
    procedure SetFocusControl(AValue: TWinControl);
    procedure SetEllipsisPosition(AValue: TTyEllipsisPosition);
    procedure SetShowAccelChar(AValue: Boolean);
    { The lines of ADispCap that RenderTo draws when EllipsisPosition is not tepNone: wrapped
      (WordWrap) or split at the author's breaks, cut to the lines that fit AContentH, each
      fitted to AContentW. The single-line case does not come here (see RenderTo). }
    procedure RenderEllipsised(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet; AFontSize, APPI: Integer; const ADispCap: string;
      AMnemonicPos: Integer);
    { Resolve the effective font size. TTyGraphicControl has no ResolveFontSize, so this
      thin method delegates to the shared TyResolveFontSize (theme font-size → explicit
      control font → theme --font-size-base var → inherited/default). }
    function ResolveFontSize(const AStyle: TTyStyleSet): Integer;
    { Greedy word-wrap of AText so each line fits AMaxWidth pixels, measured with
      the given (already PPI-scaled) canvas font. Returns the lines. }
    procedure WrapText(const AText: string; AMaxWidthPx: Integer;
      ACanvas: TCanvas; ALines: TStrings);
  protected
    function GetStyleTypeKey: string; override;
    { The string this label DRAWS and the 1-based index of its mnemonic (0 = none): the one
      place ShowAccelChar is honoured, so measuring and painting agree on whether '&' is a
      marker or a character (as TTyButton.ResolveCaptionText). }
    procedure ResolveCaptionText(out AText: string; out AMnemonicPos: Integer);
    { What the constructor sets ShowAccelChar to: True here (LCL's TLabel); the data label
      answers False. A class function the constructor reads, so a descendant's default needs no
      setter call -- that one re-measures, and a fresh control would write the floor it set. }
    class function DefaultShowAccelChar: Boolean; virtual;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure Click; override;
    function DialogChar(var Message: TLMKey): Boolean; override;
    { A WRAPPING label takes its width as given: the width is where the text wraps, and the
      preferred size is only what that width makes of it. So its width is never re-fitted,
      AutoSize or not, and LCL's DPI pass has to scale it -- see the base's declaration. }
    procedure ShouldAutoAdjust(var AWidth, AHeight: Boolean); override;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { Clamp the label so it can never be smaller than the text it must draw. A hand-set
      Height and the theme's metrics are REQUESTS; what is possible is decided by the font
      and the padding, and only the control knows both — on Linux/Qt6 the same 9pt CJK
      caption resolves a fallback face whose ink is taller than Windows', and both text
      paths draw clipped, so a box shorter than the ink loses the BOTTOM of the text.

      Constraints, deliberately, and NOT CalculatePreferredSize's height: a proposed height
      is negotiated with the parent, and that negotiation is what once bounced a control
      against a TTyToolBar's pinned height until LCL aborted with "ChangeBounds loop
      detected". Constraints clamp inside SetBounds, with no negotiation.

      WordWrap is the interesting case, and it gets a DIFFERENT floor:
      - No width floor at all. A wrapping label is MEANT to be narrower than its text —
        flooring it at the widest line would make wrapping impossible, and the message
        dialog (which measures the block at a column it chooses, then pins that column)
        would snap back into the single-line ribbon it used to be.
      - The height floor is the block measured WITHOUT wrapping, i.e. only the breaks the
        author wrote. That number is the one thing about a wrapped block that does not move
        with the width: any width can only ADD breaks, never remove an authored one. The
        block at the CURRENT width would have been the tempting answer and is a trap — it
        is a different number for every width, so a label whose bounds are set width-and-
        height together (again: the message dialog) would be clamped by a height measured
        at the width it had a moment ago.

      Overrides the base hook rather than declaring its own method: the base's
      UpdateSizeConstraints is the guarded entry point that suppresses this recompute while
      LCL's per-monitor DPI pass is scaling the SAME Constraints (see tyControls.Base.pas).
      Without that, one 100%->250% crossing applied the factor twice and this label went
      26 -> 100 -> 40 px across a there-and-back trip. }
    procedure DoUpdateSizeConstraints; override;
    { A theme switch reaches every control as a bare Invalidate, and the new theme owns the
      font and the padding the floor is derived from — so it has to be recomputed here. }
    procedure Invalidate; override;
    { Caption changes at runtime route here (CM_TEXTCHANGED). When AutoSize is on,
      re-measure so the label grows/shrinks to the new text (mirrors native
      TCustomLabel.TextChanged -> UpdateSize). }
    procedure TextChanged; override;
    { A WordWrap+AutoSize label's height depends on its width, so a width change must
      re-wrap and re-fit. Guarded by WidthChanged (computed before inherited), which
      settles once AdjustSize stops changing the width (native TCustomLabel idiom). }
    procedure DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Measure the caption: width = widest line, height = line-count * line-height.
      Honors WordWrap at AAvailWidthPx (only used when WordWrap=True; <=0 = no wrap).
      PUBLIC because a host that sizes ITSELF around a label needs the text's real wrapped
      size before it can decide its own bounds — the message dialog does exactly that, and
      pinning a guessed box instead is how it used to cut every message past two lines. }
    procedure MeasureCaption(APPI, AAvailWidthPx: Integer; out AWidthPx, AHeightPx: Integer);
  protected
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    property Layout: TTextLayout read FLayout write SetLayout default tlCenter;
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;
    property Transparent: Boolean read FTransparent write SetTransparent default True;
    property FocusControl: TWinControl read FFocusControl write SetFocusControl;
    { #423: what happens to text that does not fit -- see TTyEllipsisPosition. VCL's name and
      values; tepNone (the default) clips it, as the label always did. Only the drawing
      changes: AutoSize and the size floor still measure the whole text. }
    property EllipsisPosition: TTyEllipsisPosition read FEllipsisPosition
      write SetEllipsisPosition default tepNone;
    { #423: on by default -- '&' marks the next character as the Alt accelerator (which
      focuses FocusControl) and is not drawn. Turn it off for text that contains a real
      ampersand ('AT&T', 'Save & Close', anything from data): every character is drawn and
      the label answers no Alt key. LCL: TCustomLabel.ShowAccelChar. }
    property ShowAccelChar: Boolean read FShowAccelChar write SetShowAccelChar default True;
  end;

  { TTyLabel publishes TTyCustomLabel's properties; everything lives in TTyCustomLabel. }
  TTyLabel = class(TTyCustomLabel)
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
    property Caption;
    property Align;
    property Anchors;
    property Alignment;
    property Layout;
    property WordWrap;
    property Transparent;
    property FocusControl;
    property EllipsisPosition;
    property ShowAccelChar;
  end;

{ #423. AText fitted into AMaxWidthPx by AMode (see TTyEllipsisPosition), AWidthOf measuring.
  Text that fits comes back unchanged -- unless AForce, which says more text follows (a line
  below was dropped), and the result then always ends in '...'. Cuts by codepoint, never inside
  a UTF-8 sequence. A lone codepoint that does not fit is returned as it is (as the painter's
  own end ellipsis does): three dots in its place would say less. AForce with tepPathEllipsis
  cuts like tepEndEllipsis -- the end of a wrapped block is not a path. tepNone returns AText. }
function TyFitEllipsis(const AText: string; AMaxWidthPx: Integer; AMode: TTyEllipsisPosition;
  AForce: Boolean; AWidthOf: TTyTextWidthFunc): string;

implementation

uses
  LazUTF8;

const
  TyEllipsisMark = '...';

function FitEndEllipsis(const S: string; AMax: Integer; AForce: Boolean;
  AWidthOf: TTyTextWidthFunc): string;
var
  n, lo, hi, mid, best: Integer;
begin
  if not AForce then
  begin
    if AWidthOf(S) <= AMax then Exit(S);
    if UTF8Length(S) <= 1 then Exit(S);
  end
  else if AWidthOf(S + TyEllipsisMark) <= AMax then
    Exit(S + TyEllipsisMark);
  { The longest prefix that fits with the mark; the whole of S already failed. }
  n := UTF8Length(S);
  lo := 0;
  hi := n - 1;
  best := 0;
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if AWidthOf(UTF8Copy(S, 1, mid) + TyEllipsisMark) <= AMax then
    begin
      best := mid;
      lo := mid + 1;
    end
    else
      hi := mid - 1;
  end;
  Result := UTF8Copy(S, 1, best) + TyEllipsisMark;
end;

function IsSpaceCp(c: Cardinal): Boolean;
begin
  Result := (c = 32) or (c = 9) or (c = $3000);
end;

function FitWordEllipsis(const S: string; AMax: Integer; AForce: Boolean;
  AWidthOf: TTyTextWidthFunc): string;
var
  ends: array of Integer;   // byte lengths of the prefixes that end at a word boundary
  p, n, cl, cnt, lo, hi, mid, best: Integer;
  cp, prev: Cardinal;
  head: string;
begin
  if not AForce then
  begin
    if AWidthOf(S) <= AMax then Exit(S);
  end
  else if AWidthOf(TrimRight(S) + TyEllipsisMark) <= AMax then
    Exit(TrimRight(S) + TyEllipsisMark);
  { The boundaries: before a space, and between two codepoints of which one is CJK where the
    line-breaking rules allow a break (TyKinsokuAllowsBreak -- a closing mark stays with the
    character before it). }
  SetLength(ends, 0);
  cnt := 0;
  n := Length(S);
  p := 1;
  prev := 0;
  while p <= n do
  begin
    cl := UTF8CodepointSize(@S[p]);
    if cl < 1 then cl := 1;
    cp := UTF8CodepointToUnicode(@S[p], cl);
    if (p > 1) and not IsSpaceCp(prev) and
       (IsSpaceCp(cp) or
        ((TyIsCJKCodepoint(prev) or TyIsCJKCodepoint(cp)) and TyKinsokuAllowsBreak(prev, cp))) then
    begin
      if cnt > High(ends) then SetLength(ends, cnt * 2 + 4);
      ends[cnt] := p - 1;
      Inc(cnt);
    end;
    prev := cp;
    Inc(p, cl);
  end;
  { The longest such prefix that fits with the mark. }
  lo := 0;
  hi := cnt - 1;
  best := -1;
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    head := TrimRight(Copy(S, 1, ends[mid]));
    if (head <> '') and (AWidthOf(head + TyEllipsisMark) <= AMax) then
    begin
      best := mid;
      lo := mid + 1;
    end
    else
      hi := mid - 1;
  end;
  if best >= 0 then
    Result := TrimRight(Copy(S, 1, ends[best])) + TyEllipsisMark
  else
    { Not even the first word fits: it is cut, as DT_WORD_ELLIPSIS cuts it. }
    Result := FitEndEllipsis(S, AMax, AForce, AWidthOf);
end;

function FitPathEllipsis(const S: string; AMax: Integer; AWidthOf: TTyTextWidthFunc): string;
var
  i, p, n, lo, hi, mid, best: Integer;
  head, tail: string;
begin
  if AWidthOf(S) <= AMax then Exit(S);
  n := UTF8Length(S);
  if n <= 1 then Exit(S);
  p := 0;
  for i := Length(S) downto 1 do
    if (S[i] = '\') or (S[i] = '/') then
    begin
      p := i;
      Break;
    end;
  if p > 0 then
  begin
    { 'C:\Program...\file.txt': as much of the head as fits before the last segment. }
    head := Copy(S, 1, p - 1);
    tail := Copy(S, p, MaxInt);
    lo := 0;
    hi := UTF8Length(head) - 1;
    best := -1;
    while lo <= hi do
    begin
      mid := (lo + hi) div 2;
      if AWidthOf(UTF8Copy(head, 1, mid) + TyEllipsisMark + tail) <= AMax then
      begin
        best := mid;
        lo := mid + 1;
      end
      else
        hi := mid - 1;
    end;
    if best >= 0 then
      Exit(UTF8Copy(head, 1, best) + TyEllipsisMark + tail);
    { Not even '...\file.txt' fits: the end of the name stays (the extension is what tells
      files apart), its start goes. }
    n := UTF8Length(tail);
    lo := 1;
    hi := n - 1;
    best := 0;
    while lo <= hi do
    begin
      mid := (lo + hi) div 2;
      if AWidthOf(TyEllipsisMark + UTF8Copy(tail, n - mid + 1, mid)) <= AMax then
      begin
        best := mid;
        lo := mid + 1;
      end
      else
        hi := mid - 1;
    end;
    Exit(TyEllipsisMark + UTF8Copy(tail, n - best + 1, best));
  end;
  { No path: the middle goes, the two ends share what fits (the head gets the odd one). }
  lo := 0;
  hi := n - 1;
  best := 0;
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if AWidthOf(UTF8Copy(S, 1, (mid + 1) div 2) + TyEllipsisMark +
                UTF8Copy(S, n - (mid div 2) + 1, mid div 2)) <= AMax then
    begin
      best := mid;
      lo := mid + 1;
    end
    else
      hi := mid - 1;
  end;
  Result := UTF8Copy(S, 1, (best + 1) div 2) + TyEllipsisMark +
            UTF8Copy(S, n - (best div 2) + 1, best div 2);
end;

function TyFitEllipsis(const AText: string; AMaxWidthPx: Integer; AMode: TTyEllipsisPosition;
  AForce: Boolean; AWidthOf: TTyTextWidthFunc): string;
begin
  Result := AText;
  if (AMode = tepNone) or not Assigned(AWidthOf) then Exit;
  case AMode of
    tepWordEllipsis: Result := FitWordEllipsis(AText, AMaxWidthPx, AForce, AWidthOf);
    tepPathEllipsis:
      if AForce then
        Result := FitEndEllipsis(AText, AMaxWidthPx, True, AWidthOf)
      else
        Result := FitPathEllipsis(AText, AMaxWidthPx, AWidthOf);
  else
    Result := FitEndEllipsis(AText, AMaxWidthPx, AForce, AWidthOf);
  end;
end;

type
  { The painter's own measure (the width DrawText draws at), handed to TyFitEllipsis. }
  TTyLabelTextWidth = class
    Painter: TTyPainter;
    FontName: string;
    FontSize, Weight: Integer;
    function WidthOf(const AText: string): Integer;
  end;

function TTyLabelTextWidth.WidthOf(const AText: string): Integer;
begin
  Result := Painter.MeasureText(AText, FontName, FontSize, Weight).cx;
end;

constructor TTyCustomLabel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyAccelRegister(Self);
  FAlignment := taLeftJustify;
  FLayout := tlCenter;
  FWordWrap := False;
  FTransparent := True;
  FEllipsisPosition := tepNone;
  FShowAccelChar := DefaultShowAccelChar;
  { Assistive technology has no native peer to fall back on for a self-drawn control, so
    without this a caption reads as an unidentified custom control -- and a label whose whole
    job is to name the control beside it is the worst one to lose. LCL assigns the role in the
    same one line in TCustomEdit.Create (include/customedit.inc:87). }
  AccessibleRole := larLabel;
end;

destructor TTyCustomLabel.Destroy;
begin
  TyAccelUnregister(Self);
  inherited Destroy;
end;

function TTyCustomLabel.DialogChar(var Message: TLMKey): Boolean;
begin
  { #142: the key focuses FocusControl, as LCL's label does -- it went through Click, which
    fired the label's own OnClick too. #423: with ShowAccelChar off there is no accelerator --
    the '&' is a drawn character -- so no key is answered. }
  if FShowAccelChar and (FFocusControl <> nil) and TyShownInForm(Self)
     and TyIsAccelKey(Message, Caption) and FFocusControl.CanFocus then
  begin
    FFocusControl.SetFocus;
    Exit(True);
  end;
  Result := inherited DialogChar(Message);
end;

function TTyCustomLabel.GetStyleTypeKey: string;
begin
  Result := 'TyLabel';
end;

function TTyCustomLabel.ResolveFontSize(const AStyle: TTyStyleSet): Integer;
begin
  { TTyGraphicControl has no ResolveFontSize helper, so it delegates to the shared one —
    which recovers the theme's --font-size-base when a skin suppresses the typeKey font-size
    (else graphic labels fall back to the inherited OS font and render enlarged). }
  Result := TyResolveFontSize(AStyle, ParentFont, Font.Size, ActiveController);
end;

procedure TTyCustomLabel.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Invalidate;
end;

procedure TTyCustomLabel.SetLayout(AValue: TTextLayout);
begin
  if FLayout = AValue then Exit;
  FLayout := AValue;
  Invalidate;
end;

procedure TTyCustomLabel.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  { The floor means a different thing on each side of this flag (see UpdateSizeConstraints),
    so refresh it BEFORE AdjustSize — otherwise a label that is given its caption first and
    wrapped second spends one layout pass floored at the width of its whole text on one
    line, which is exactly the shape the message dialog builds. }
  UpdateSizeConstraints;
  if AutoSize then
    InvalidatePreferredSize;
  AdjustSize;
  Invalidate;
end;

procedure TTyCustomLabel.SetTransparent(AValue: Boolean);
begin
  if FTransparent = AValue then Exit;
  FTransparent := AValue;
  Invalidate;
end;

procedure TTyCustomLabel.SetEllipsisPosition(AValue: TTyEllipsisPosition);
begin
  if FEllipsisPosition = AValue then Exit;
  FEllipsisPosition := AValue;
  Invalidate;   // only the drawing changes; nothing is measured differently
end;

procedure TTyCustomLabel.SetShowAccelChar(AValue: Boolean);
begin
  if FShowAccelChar = AValue then Exit;
  FShowAccelChar := AValue;
  { The drawn string changed ('AT&T' is a character wider than 'ATT'), so the floor and an
    AutoSize label have to be measured again, as after a new caption. }
  UpdateSizeConstraints;
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

class function TTyCustomLabel.DefaultShowAccelChar: Boolean;
begin
  Result := True;
end;

procedure TTyCustomLabel.ResolveCaptionText(out AText: string; out AMnemonicPos: Integer);
begin
  if FShowAccelChar then
    TyParseMnemonic(Caption, AText, AMnemonicPos)
  else
  begin
    AText := Caption;
    AMnemonicPos := 0;   // TyParseMnemonic's own "none", so DrawText's gate sees the same
  end;
end;

procedure TTyCustomLabel.SetFocusControl(AValue: TWinControl);
begin
  if FFocusControl = AValue then Exit;
  if FFocusControl <> nil then
    FFocusControl.RemoveFreeNotification(Self);
  FFocusControl := AValue;
  if FFocusControl <> nil then
    FFocusControl.FreeNotification(Self);
end;

procedure TTyCustomLabel.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FFocusControl) then
    FFocusControl := nil;
end;

procedure TTyCustomLabel.Click;
begin
  inherited Click;
  if (FFocusControl <> nil) and FFocusControl.CanFocus then
    FFocusControl.SetFocus;
end;

procedure TTyCustomLabel.DoUpdateSizeConstraints;
var
  S: TTyStyleSet;
  ppi, padH, w, h: Integer;
begin
  if csDestroying in ComponentState then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  if FWordWrap then
  begin
    { AAvailWidthPx = 0 is MeasureCaption's "do not wrap", so this is the authored-breaks
      block — the width-independent lower bound (see the declaration). }
    MeasureCaption(ppi, 0, w, h);
    S := CurrentStyle;
    padH := MulDiv(S.Padding.Top + S.Padding.Bottom, ppi, 96);
    Constraints.MinWidth := 0;
    Constraints.MinHeight := h + padH;
  end
  else
  begin
    { No wrap: CalculatePreferredSize already measures exactly this block plus the style's
      padding — the padding RenderTo insets by — so the floor asks IT rather than repeating
      the arithmetic, and the two can never disagree. }
    w := 0;
    h := 0;
    CalculatePreferredSize(w, h, True);
    Constraints.MinHeight := h;
  end;
  { HEIGHT ONLY, for a label, in both branches. Clipping a caption vertically is never
    something anyone asked for -- that is the bug this floor exists to stop. Being NARROWER
    than the text is different: a status strip or a fixed column that deliberately shows less
    than the whole value is an ordinary layout, not a mistake -- clipped at the edge by
    default, or 'Some very long value...' with EllipsisPosition (#423; before it this comment
    said the label ellipsised, and it never did: run, it clipped). A width
    floor would silently overrule the Width its host set, which is exactly what it did: the
    label test set Width := 60 and got the whole caption's width back.
    Buttons are the opposite case and DO floor their width -- there the caption is the
    affordance, and an ellipsised button label is a usability failure rather than a layout. }
  Constraints.MinWidth := 0;
end;

procedure TTyCustomLabel.Invalidate;
begin
  inherited Invalidate;
  { A theme switch arrives as a bare Invalidate (the controller broadcasts one to every
    registered control), and the new theme brings a different font and padding — so the
    floor derived from them moved too. FRefitting guards the re-entry: setting a constraint
    can trigger a resize, and a resize repaints. }
  if not FRefitting and not (csDestroying in ComponentState) then
  begin
    FRefitting := True;
    try
      UpdateSizeConstraints;
    finally
      FRefitting := False;
    end;
  end;
end;

procedure TTyCustomLabel.TextChanged;
begin
  inherited TextChanged;
  UpdateSizeConstraints;   // the new caption needs a different floor
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomLabel.DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer);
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

procedure TTyCustomLabel.WrapText(const AText: string; AMaxWidthPx: Integer;
  ACanvas: TCanvas; ALines: TStrings);
{ Greedy CJK-aware wrap. The algorithm now lives in tyControls.Painter (TyWrapTextCJK)
  so TTyNotification shares the exact same line-breaking; kept as a method for the two
  internal call sites. Behaviour is byte-identical — TestWordWrapCJK guards it. }
begin
  TyWrapTextCJK(AText, AMaxWidthPx, ACanvas, ALines);
end;

procedure TTyCustomLabel.MeasureCaption(APPI, AAvailWidthPx: Integer;
  out AWidthPx, AHeightPx: Integer);
{ The body of this used to live here: build a measuring bitmap, set the four font fields,
  split or wrap, widest line x line count. It is now TyMeasureTextBlock in tyControls.Painter,
  because a size FLOOR needs exactly this measurement and every control that grows one would
  otherwise carry a near-copy — near-copies are how measuring and drawing drift apart.
  Behaviour is unchanged: the same font, the same 'Ag' line box, the same wrap. }
var
  S: TTyStyleSet;
  mpos, wrapW, rw: Integer;
  disp: string;
begin
  S := CurrentStyle;
  ResolveCaptionText(disp, mpos);
  if FWordWrap then
    wrapW := AAvailWidthPx    // <=0 there already meant "unconstrained", and still does
  else
    wrapW := 0;
  TyMeasureTextBlock(disp, S.FontName, ResolveFontSize(S), S.FontWeight, APPI,
    wrapW, TyLineHeight(ActiveController), AWidthPx, AHeightPx);
  { ...and, unwrapped, the renderer too, keeping the larger. The caption is drawn through the
    painter, whose own advance widths decide where its ink ends; TyMeasureTextBlock measures on
    an LCL canvas, and the two round differently. A label clips by default (EllipsisPosition =
    tepNone), so a canvas width that came out short did not show as "...": the label's edge
    cut the last letter off -- and with an ellipsis on it would show as one. The
    same remedy as TTyButton.MeasureCaption, per line like it. A wrapping label is left alone:
    its width is the width it was given, not the text's. }
  if not FWordWrap then
  begin
    rw := TyMeasureRenderedTextWidth(disp, S.FontName, ResolveFontSize(S), S.FontWeight, APPI);
    if rw > AWidthPx then AWidthPx := rw;
  end;
end;

procedure TTyCustomLabel.ShouldAutoAdjust(var AWidth, AHeight: Boolean);
begin
  inherited ShouldAutoAdjust(AWidth, AHeight);
  if AutoSize and FWordWrap then AWidth := True;
end;

procedure TTyCustomLabel.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, availW, padW, padH, tw, th: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  padW := MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96);
  padH := MulDiv(S.Padding.Top + S.Padding.Bottom, ppi, 96);

  // For WordWrap, wrap at the current content width; non-wrap measures the whole line.
  if FWordWrap then
  begin
    availW := Width - padW;
    if availW < 1 then availW := 1;
  end
  else
    availW := 0;

  MeasureCaption(ppi, availW, tw, th);
  PreferredWidth := tw + padW;
  PreferredHeight := th + padH;
  if PreferredWidth < 1 then PreferredWidth := 1;
  if PreferredHeight < 1 then PreferredHeight := 1;
end;

procedure TTyCustomLabel.RenderEllipsised(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet; AFontSize, APPI: Integer; const ADispCap: string;
  AMnemonicPos: Integer);
var
  Meas: TBitmap;
  Lines: TStringList;
  Fit: TTyLabelTextWidth;
  LineRect: TRect;
  lineH, contentW, contentH, shown, i, blockH, yOff, accLine, accPos, ap: Integer;
  s: string;
begin
  Meas := TBitmap.Create;
  Lines := TStringList.Create;
  Fit := TTyLabelTextWidth.Create;
  try
    Meas.SetSize(1, 1);
    TyConfigureMeasureFont(Meas.Canvas, AStyle.FontName, AFontSize, AStyle.FontWeight, APPI);
    { The line box the WordWrap path draws with (the theme's --line-height, else the font's). }
    lineH := TyLineHeight(ActiveController);
    if lineH > 0 then
      lineH := MulDiv(lineH, APPI, 96)
    else
      lineH := TyNaturalLineHeight(Meas.Canvas);
    contentW := AContentRect.Right - AContentRect.Left;
    contentH := AContentRect.Bottom - AContentRect.Top;
    if FWordWrap then
      WrapText(ADispCap, contentW, Meas.Canvas, Lines)
    else
      TySplitTextLines(ADispCap, Lines);
    TyAccelPosInLines(ADispCap, AMnemonicPos, Lines, accLine, accPos);
    { The lines that fit, and never none: a label shorter than one line still shows the first
      (cut at the bottom, as without the option). }
    shown := Lines.Count;
    if (lineH > 0) and (shown * lineH > contentH) then
    begin
      shown := contentH div lineH;
      if shown < 1 then shown := 1;
    end;
    blockH := shown * lineH;
    case FLayout of
      tlCenter: yOff := Max(0, (contentH - blockH) div 2);
      tlBottom: yOff := Max(0, contentH - blockH);
    else
      yOff := 0;
    end;
    Fit.Painter := APainter;
    Fit.FontName := AStyle.FontName;
    Fit.FontSize := AFontSize;
    Fit.Weight := AStyle.FontWeight;
    for i := 0 to shown - 1 do
    begin
      { The last line shown, with lines dropped below it, always ends in '...'. }
      s := TyFitEllipsis(Lines[i], contentW, FEllipsisPosition,
        (i = shown - 1) and (shown < Lines.Count), @Fit.WidthOf);
      if (i = accLine) and (s = Lines[i]) then ap := TyAccelGatePos(accPos) else ap := 0;
      LineRect := Rect(AContentRect.Left, AContentRect.Top + yOff + i * lineH,
        AContentRect.Right, AContentRect.Top + yOff + (i + 1) * lineH);
      APainter.DrawText(LineRect, s, AStyle.FontName, AFontSize, AStyle.FontWeight,
        AStyle.TextColor, FAlignment, tlCenter, False, ap);
    end;
  finally
    Fit.Free;
    Lines.Free;
    Meas.Free;
  end;
end;

procedure TTyCustomLabel.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  ContentRect, LineRect: TRect;
  Meas: TBitmap;
  Lines: TStringList;
  lineH, i, availW, fontSize, contentH, blockH, yOff, mp: Integer;
  accLine, accPos, ap: Integer;
  dispCap, fitted: string;
  Fit: TTyLabelTextWidth;
begin
  P := TTyPainter.Create;
  try
    { MIRRORING: the whole of it, for this control. Both DrawText calls below hand the
      painter the FULL content rect (or a full-width line box out of the wrap loop), so
      there is no slot to move -- flipping the alignment IS flipping the layout. The label
      has no internal hit test either (Click is the whole box), so paint and hit cannot
      diverge. Alignment is not rewritten: RTL overrides the EFFECTIVE side each frame and
      the stored property keeps saying what the author wrote. }
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    S := CurrentStyle;
    fontSize := ResolveFontSize(S);
    ResolveCaptionText(dispCap, mp);
    ContentRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    // When opaque, paint the style background (DrawFrame fill). When transparent
    // (default), skip the fill so no background paints regardless of theme — but
    // still honor the style opacity (e.g. :disabled { opacity: 0.5 }) so the
    // default transparent label dims exactly as before.
    if not FTransparent then
      DrawFrame(P, ContentRect, S)
    else if tpOpacity in S.Present then
      P.Opacity := S.Opacity;
    // Inset content by all four padding sides
    ContentRect := Rect(
      ContentRect.Left   + P.Scale(S.Padding.Left),
      ContentRect.Top    + P.Scale(S.Padding.Top),
      ContentRect.Right  - P.Scale(S.Padding.Right),
      ContentRect.Bottom - P.Scale(S.Padding.Bottom)
    );

    if (FEllipsisPosition <> tepNone) and (FWordWrap or (Pos(#10, dispCap) + Pos(#13, dispCap) > 0)) then
      { #423: a block of lines with an ellipsis -- see RenderEllipsised. Below, the two
        tepNone paths are untouched, so a label without the option draws what it drew. }
      RenderEllipsised(P, ContentRect, S, fontSize, APPI, dispCap, mp)
    else if FEllipsisPosition = tepEndEllipsis then
      { One line, the end cut: the painter's own end ellipsis, which measures at the raster's
        PPI and so fits to the pixel at any scale. It drops the underline of a cut caption. }
      P.DrawText(ContentRect, dispCap, S.FontName, fontSize, S.FontWeight,
        S.TextColor, FAlignment, FLayout, True, TyAccelGatePos(mp))
    else if FEllipsisPosition <> tepNone then
    begin
      { One line, a word or a path cut: fitted with the painter's measure, the underline kept
        only when nothing was cut (it would land on a moved glyph). }
      Fit := TTyLabelTextWidth.Create;
      try
        Fit.Painter := P;
        Fit.FontName := S.FontName;
        Fit.FontSize := fontSize;
        Fit.Weight := S.FontWeight;
        fitted := TyFitEllipsis(dispCap, ContentRect.Right - ContentRect.Left,
          FEllipsisPosition, False, @Fit.WidthOf);
      finally
        Fit.Free;
      end;
      if fitted = dispCap then ap := TyAccelGatePos(mp) else ap := 0;
      P.DrawText(ContentRect, fitted, S.FontName, fontSize, S.FontWeight,
        S.TextColor, FAlignment, FLayout, False, ap);
    end
    else if FWordWrap then
    begin
      Meas := TBitmap.Create;
      Lines := TStringList.Create;
      try
        Meas.SetSize(1, 1);
        TyConfigureMeasureFont(Meas.Canvas, S.FontName, fontSize, S.FontWeight, APPI);
        { The SAME line box MeasureCaption used, or the label draws its lines at the font's
          natural spacing inside a box it sized for the theme's --line-height. }
        lineH := TyLineHeight(ActiveController);
        if lineH > 0 then
          lineH := MulDiv(lineH, APPI, 96)
        else
          lineH := TyNaturalLineHeight(Meas.Canvas);
        availW := ContentRect.Right - ContentRect.Left;
        WrapText(dispCap, availW, Meas.Canvas, Lines);
        { #142: the underline goes on the line the mnemonic fell on -- wrapped, it was never
          drawn. }
        TyAccelPosInLines(dispCap, mp, Lines, accLine, accPos);
        // Position the whole wrapped block per Layout (native vertically anchors
        // the block, not each line): compute a one-off vertical offset, then draw
        // each wrapped line top-anchored within its single-line rect.
        contentH := ContentRect.Bottom - ContentRect.Top;
        blockH := Lines.Count * lineH;
        case FLayout of
          tlCenter: yOff := Max(0, (contentH - blockH) div 2);
          tlBottom: yOff := Max(0, contentH - blockH);
        else
          yOff := 0; // tlTop
        end;
        for i := 0 to Lines.Count - 1 do
        begin
          LineRect := Rect(ContentRect.Left, ContentRect.Top + yOff + i * lineH,
            ContentRect.Right, ContentRect.Top + yOff + (i + 1) * lineH);
          if LineRect.Top >= ContentRect.Bottom then Break;
          if i = accLine then ap := TyAccelGatePos(accPos) else ap := 0;
          P.DrawText(LineRect, Lines[i], S.FontName, fontSize, S.FontWeight,
            S.TextColor, FAlignment, tlCenter, False, ap);
        end;
      finally
        Lines.Free;
        Meas.Free;
      end;
    end
    else
      { Multi-line even with WordWrap off: MeasureCaption has ALWAYS counted the author's
        line breaks as lines (so an AutoSize label is already sized for them), but the draw
        forced SingleLine and ran them together. Passing the line breaks through is what
        makes the drawn label match the box it was measured into. }
      P.DrawText(ContentRect, dispCap, S.FontName, fontSize, S.FontWeight,
        S.TextColor, FAlignment, FLayout, False, TyAccelGatePos(mp), False,
        True, TyLineHeight(ActiveController));
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomLabel.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
