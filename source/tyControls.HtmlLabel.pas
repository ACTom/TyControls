unit tyControls.HtmlLabel;
{$mode objfpc}{$H+}
{ TTyHtmlLabel -- a mini rich-text label rendering an INLINE HTML SUBSET (NOT a
  browser). Supported: plain text + <b> <i> <u> <s>, <font color=#rrggbb size=N>,
  <a href="...">, <br>, and the entities &lt; &gt; &amp; &quot; &nbsp;. Tags are
  case-insensitive; malformed / unknown tags are tolerated (skipped), never raise.
  Not supported (v1): tables, images, CSS, lists, block/box layout (<div>/<p>).

  Windowed (TTyCustomControl) because links need mouse hit-testing. GetStyleTypeKey
  = 'TyLabel' so it reuses the themed label text style with ZERO new tokens; link
  runs are painted in the theme accent colour.

  The pure markup->runs logic lives in the interface function TyHtmlParse so it is
  headless-testable; wrapping/painting/mouse are real-machine (they need BGRA text
  measurement and a live window). }
interface
uses
  Classes, SysUtils, StrUtils, Types, Math, Controls, Graphics, LCLType, LCLIntf, LMessages, LazUTF8,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base,
  tyControls.Controller, tyControls.StyleModel;

type
  { One styled fragment of parsed rich text. A run with LineBreak=True carries no
    text and forces the next content onto a new line (from <br>). Color is an LCL
    TColor and only meaningful when HasColor=True; SizePt=0 means "use the themed
    default size"; Href='' means the run is not a link. }
  TTyHtmlRun = record
    Text: string;
    Bold, Italic, Underline, Strike, LineBreak: Boolean;
    Color: TColor;
    HasColor: Boolean;
    SizePt: Integer;   // 0 = default
    Href: string;      // '' = not a link
  end;
  TTyHtmlRunArray = array of TTyHtmlRun;

  { A laid-out fragment: a run plus the client-space rectangle it occupies. Link is the
    index of the link it belongs to (#426: the label's links in reading order -- runs with
    the same href one after another, a <br> inside them included, are one link), -1 for
    plain text. }
  TTyHtmlFrag = record
    Run: TTyHtmlRun;
    Rect: TRect;
    Link: Integer;
  end;
  TTyHtmlFragArray = array of TTyHtmlFrag;

  TTyHtmlLinkEvent = procedure(Sender: TObject; const AHref: string) of object;

  TTyCustomHtmlLabel = class(TTyCustomControl)
  private
    FHtml: string;
    FRuns: TTyHtmlRunArray;
    FLayout: TTyHtmlFragArray;
    FWordWrap: Boolean;
    FOnLinkClick: TTyHtmlLinkEvent;
    FOverLink: Boolean;      { hovering a link -> Cursor forced to crHandPoint }
    FSavedCursor: TCursor;   { the app's Cursor, saved on link-enter, restored on leave }
    { #426: the links (see TTyHtmlFrag.Link): each run's link, each link's href, and the one
      that has the keyboard (-1 = none). }
    FRunLink: array of Integer;
    FLinkHref: array of string;
    FFocusLink: Integer;
    FSpaceDown: Boolean;     { Space held on a link: it is opened on the key-up }
    procedure SetHtml(const AValue: string);
    procedure IndexLinks;
    procedure SetFocusedLink(AValue: Integer);
    { The link the keyboard goes to next (AForward) or before, from FocusedLink; -1 = none. }
    function NextLink(AForward: Boolean): Integer;
    procedure ActivateLink(AIndex: Integer);
    procedure SetWordWrap(AValue: Boolean);
    { Wrap FRuns into positioned fragments within [AContentLeft .. AContentLeft+AContentWidth],
      filling FLayout; returns the used extents (device px). AContentWidth is only honored
      when WordWrap is on. }
    procedure BuildLayout(AContentLeft, AContentTop, AContentWidth, APPI: Integer;
      out AExtW, AExtH: Integer);
    { Rebuild FLayout from the current client width if it is empty (e.g. a mouse event
      arrives before the first paint). }
    procedure EnsureLayout;
    { The href of the link fragment under the client point, or '' if none. }
    function LinkAt(X, Y: Integer): string;
  protected
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    { Wrapping: the width is an input, not a result -- same rule as TTyLabel. }
    procedure ShouldAutoAdjust(var AWidth, AHeight: Boolean); override;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    procedure DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
    { #153: the layout runs the other way }
    procedure CMBiDiModeChanged(var Message: TLMessage); message CM_BIDIMODECHANGED;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #426: a press on a link gives it the keyboard (the ring goes where the click went). }
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #426, the keyboard on the links (TabStop on): Tab and Shift+Tab step through them before
      leaving the label, the arrows step without leaving (Left / Up back, Right / Down on; Left
      and Right the other way under a right-to-left layout), Enter opens the link at once and
      Space on its key-up -- OnLinkClick, as a click. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    { Tab is asked for only while there is a link to go to that way, so after the last one
      (before the first) the form's Tab takes the focus on. }
    procedure CMWantSpecialKey(var Message: TLMKey); message CM_WANTSPECIALKEY;
    { Coming in by Tab: the first link (Shift+Tab: the last); by a click: the press decides;
      from code: the link it had, or the first. }
    procedure DoEnter; override;
    procedure DoExit; override;
    { The modifier keys and buttons held now, and whether Tab is down -- what CM_ENTER does not
      carry; virtual so a test can hold them (as TTyMultiTrackBarBase's). }
    function KeyShiftState: TShiftState; virtual;
    function TabHeld: Boolean; virtual;
    { The focus ring is drawn while this is True -- Focused; virtual so a test can draw it
      without a window that has the focus. }
    function LinkHasFocus: Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { #426: only a tab stop takes the focus -- see TTyLinkLabel.CanFocus: the arrow keys reached
      a label with TabStop off, put its first link under the keyboard, and Enter fired
      OnLinkClick. A click on a link still fires it. }
    function CanFocus: Boolean; override;
    { #426: how many links the markup has. }
    function LinkCount: Integer;
    { #426: the index of the link under client point (X, Y) -- what a click there opens --
      or -1. }
    function LinkIndexAt(X, Y: Integer): Integer;
    { #426: link AIndex's href; out of range raises EListError. }
    function LinkHref(AIndex: Integer): string;
    { #426: the link the keyboard is on -- its ring shows while the label has the focus, and
      Enter or Space opens it; -1 = none. Out of range sets -1. }
    property FocusedLink: Integer read FFocusLink write SetFocusedLink;
  protected
    property Html: string read FHtml write SetHtml;
    property WordWrap: Boolean read FWordWrap write SetWordWrap default True;
    property OnLinkClick: TTyHtmlLinkEvent read FOnLinkClick write FOnLinkClick;
  end;

  { TTyHtmlLabel publishes TTyCustomHtmlLabel's properties; everything lives in TTyCustomHtmlLabel. }
  TTyHtmlLabel = class(TTyCustomHtmlLabel)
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
    property Html;
    property WordWrap;
    property OnLinkClick;
    property Align;
    property Anchors;
  end;

{ Parse an inline-HTML-subset string into a flat sequence of styled runs. A style
  STACK is pushed by opening tags (<b>/<i>/<u>/<s>/<font>/<a>) and popped by their
  matching close tags; <br> emits a LineBreak run; entities are decoded; malformed
  or unknown tags are skipped. Never raises. }
function TyHtmlParse(const AHtml: string): TTyHtmlRunArray;

implementation

{ ---- pure helpers ---- }

function LclColorToTy(c: TColor): TTyColor;
var r, g, b: Byte;
begin
  RedGreenBlue(ColorToRGB(c), r, g, b);
  Result := TyRGB(r, g, b);
end;

{ Decode a bare entity name (no '&' / ';', already lower-cased). Returns '' when
  the name is unknown, so the caller keeps the literal '&'. &nbsp; decodes to a
  UTF-8 no-break space (so it never becomes a wrap point). }
function DecodeEntity(const AName: string): string;
begin
  if AName = 'lt' then Result := '<'
  else if AName = 'gt' then Result := '>'
  else if AName = 'amp' then Result := '&'
  else if AName = 'quot' then Result := '"'
  else if AName = 'nbsp' then Result := #$C2#$A0
  else Result := '';
end;

{ Extract the value of attribute AName from a tag body (e.g. 'font color=#ff0000 size=14').
  Case-insensitive name match; the value may be double/single quoted or bare. '' if absent.
  The returned value preserves the original case (href / hex need it). }
function GetTagAttr(const ATag, AName: string): string;
var
  low, ln: string;
  p, q, e: Integer;
  quote: Char;
begin
  Result := '';
  low := LowerCase(ATag);
  ln := LowerCase(AName);
  if ln = '' then Exit;
  p := Pos(ln, low);
  while p > 0 do
  begin
    q := p + Length(ln);
    // The name must be a standalone token: preceded by whitespace/start.
    if (p = 1) or (low[p - 1] = ' ') or (low[p - 1] = #9) then
    begin
      while (q <= Length(low)) and ((low[q] = ' ') or (low[q] = #9)) do Inc(q);
      if (q <= Length(low)) and (low[q] = '=') then
      begin
        Inc(q);
        while (q <= Length(ATag)) and ((ATag[q] = ' ') or (ATag[q] = #9)) do Inc(q);
        if q > Length(ATag) then Exit;
        if (ATag[q] = '"') or (ATag[q] = '''') then
        begin
          quote := ATag[q];
          Inc(q);
          e := q;
          while (e <= Length(ATag)) and (ATag[e] <> quote) do Inc(e);
          Result := Copy(ATag, q, e - q);
        end
        else
        begin
          { A bare (unquoted) value ends at whitespace OR the self-closing slash / tag
            close, so <font size=14/> yields '14' not '14/'. }
          e := q;
          while (e <= Length(ATag)) and (ATag[e] <> ' ') and (ATag[e] <> #9)
            and (ATag[e] <> '/') and (ATag[e] <> '>') do Inc(e);
          Result := Copy(ATag, q, e - q);
        end;
        Exit;
      end;
    end;
    p := PosEx(ln, low, p + 1);
  end;
end;

{ Parse a 6-hex-digit '#rrggbb' body (the 'rrggbb' part) into an LCL TColor. False
  when the string is not exactly six hex digits. }
function TryParseHexColor(const AHex: string; out AColor: TColor): Boolean;
var r, g, b: Integer;
begin
  Result := False;
  if Length(AHex) <> 6 then Exit;
  if not TryStrToInt('$' + Copy(AHex, 1, 2), r) then Exit;
  if not TryStrToInt('$' + Copy(AHex, 3, 2), g) then Exit;
  if not TryStrToInt('$' + Copy(AHex, 5, 2), b) then Exit;
  AColor := RGBToColor(r, g, b);
  Result := True;
end;

function TyHtmlParse(const AHtml: string): TTyHtmlRunArray;
var
  stack: TTyHtmlRunArray;   // style stack; stack[0] is the base (empty) style
  sp: Integer;              // top-of-stack index
  cur: string;             // pending decoded text
  i, n, j: Integer;
  ch: Char;
  ent, decoded: string;

  procedure AppendRun(const ARun: TTyHtmlRun);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := ARun;
  end;

  procedure FlushText;
  var r: TTyHtmlRun;
  begin
    if cur = '' then Exit;
    r := stack[sp];        // inherit the current style
    r.Text := cur;
    r.LineBreak := False;
    AppendRun(r);
    cur := '';
  end;

  procedure EmitLineBreak;
  var r: TTyHtmlRun;
  begin
    r := Default(TTyHtmlRun);
    r.LineBreak := True;
    AppendRun(r);
  end;

  procedure StackPush(const ANew: TTyHtmlRun);
  begin
    Inc(sp);
    if sp > High(stack) then SetLength(stack, sp + 1);
    stack[sp] := ANew;
  end;

  procedure StackPop;
  begin
    if sp > 0 then Dec(sp);   // never pop the base
  end;

  procedure HandleTag(const ATag: string);
  var
    t, nm: string;
    k: Integer;
    st: TTyHtmlRun;
    cv: string;
    tc: TColor;
  begin
    t := Trim(ATag);
    if t = '' then Exit;
    if t[1] = '/' then
    begin
      nm := LowerCase(Trim(Copy(t, 2, Length(t))));
      k := Pos(' ', nm);
      if k > 0 then nm := Copy(nm, 1, k - 1);
      if (nm = 'b') or (nm = 'i') or (nm = 'u') or (nm = 's')
         or (nm = 'font') or (nm = 'a') then
        StackPop;
      Exit;
    end;
    // Opening (or self-closing) tag: isolate the tag name.
    k := 1;
    while (k <= Length(t)) and (t[k] <> ' ') and (t[k] <> #9) and (t[k] <> '/') do
      Inc(k);
    nm := LowerCase(Copy(t, 1, k - 1));
    if nm = 'br' then
    begin
      EmitLineBreak;
      Exit;
    end;
    st := stack[sp];   // inherit and modify
    if nm = 'b' then
    begin st.Bold := True; StackPush(st); end
    else if nm = 'i' then
    begin st.Italic := True; StackPush(st); end
    else if nm = 'u' then
    begin st.Underline := True; StackPush(st); end
    else if nm = 's' then
    begin st.Strike := True; StackPush(st); end
    else if nm = 'font' then
    begin
      cv := GetTagAttr(t, 'color');
      if (Length(cv) = 7) and (cv[1] = '#') and TryParseHexColor(Copy(cv, 2, 6), tc) then
      begin st.Color := tc; st.HasColor := True; end;
      cv := GetTagAttr(t, 'size');
      if cv <> '' then
      begin
        k := StrToIntDef(cv, 0);
        if k > 0 then st.SizePt := k;
      end;
      StackPush(st);
    end
    else if nm = 'a' then
    begin
      st.Href := GetTagAttr(t, 'href');
      StackPush(st);
    end;
    // Any other tag name is ignored (tolerant): no push, so no close is expected.
  end;

begin
  Result := nil;
  SetLength(stack, 1);
  stack[0] := Default(TTyHtmlRun);
  sp := 0;
  cur := '';
  i := 1;
  n := Length(AHtml);
  while i <= n do
  begin
    ch := AHtml[i];
    if ch = '<' then
    begin
      j := i + 1;
      while (j <= n) and (AHtml[j] <> '>') do Inc(j);
      if j > n then
      begin
        // No closing '>' -> treat the '<' as a literal character (tolerant).
        cur := cur + '<';
        Inc(i);
        Continue;
      end;
      FlushText;
      HandleTag(Copy(AHtml, i + 1, j - i - 1));
      i := j + 1;
    end
    else if ch = '&' then
    begin
      j := i + 1;
      while (j <= n) and (j <= i + 10) and (AHtml[j] <> ';') do Inc(j);
      if (j <= n) and (j <= i + 10) and (AHtml[j] = ';') then
      begin
        ent := LowerCase(Copy(AHtml, i + 1, j - i - 1));
        decoded := DecodeEntity(ent);
        if decoded <> '' then
        begin cur := cur + decoded; i := j + 1; end
        else
        begin cur := cur + '&'; Inc(i); end;
      end
      else
      begin cur := cur + '&'; Inc(i); end;
    end
    else
    begin
      cur := cur + ch;
      Inc(i);
    end;
  end;
  FlushText;
end;

{ ---- font configuration shared by measure + draw ---- }

procedure ConfigRunFont(ABmp: TBGRABitmap; const ARun: TTyHtmlRun;
  const AFontName: string; ABaseSize, ABaseWeight, APPI: Integer);
var
  sz: Integer;
  fs: TFontStyles;
begin
  if ARun.SizePt > 0 then sz := ARun.SizePt else sz := ABaseSize;
  if sz <= 0 then sz := TyFallbackFontSize;
  ABmp.FontName := TyEffectiveFontName(AFontName);
  ABmp.FontHeight := MulDiv(Round(sz * 96 / 72), APPI, 96);
  ABmp.FontQuality := TyTextFontQuality;   // the painter's answer, not a copy of an old one
  TyUseTextRenderer(ABmp);
  { the label's own font style (#92: a control Font laid over the style), then the markup's }
  fs := TyFontStylesOf(ABaseWeight);
  if ARun.Bold then Include(fs, fsBold);
  if ARun.Italic then Include(fs, fsItalic);
  ABmp.FontStyle := fs;
end;

{ ---- TTyCustomHtmlLabel ---- }

constructor TTyCustomHtmlLabel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FWordWrap := True;
  FFocusLink := -1;
  TabStop := False;   // a label is not a tab stop by default
  SetInitialBounds(0, 0, 120, 20);
end;

procedure TTyCustomHtmlLabel.IndexLinks;
var
  i, prev: Integer;
begin
  SetLength(FRunLink, Length(FRuns));
  SetLength(FLinkHref, 0);
  prev := -1;   // the last run with text: its link carries on into an equal href
  for i := 0 to High(FRuns) do
  begin
    FRunLink[i] := -1;
    if FRuns[i].LineBreak then
      Continue;   // a <br> belongs to no link, and does not end the one around it
    if FRuns[i].Href <> '' then
    begin
      if (prev >= 0) and (FRunLink[prev] >= 0) and (FRuns[prev].Href = FRuns[i].Href) then
        FRunLink[i] := FRunLink[prev]
      else
      begin
        SetLength(FLinkHref, Length(FLinkHref) + 1);
        FLinkHref[High(FLinkHref)] := FRuns[i].Href;
        FRunLink[i] := High(FLinkHref);
      end;
    end;
    prev := i;
  end;
  if FFocusLink > High(FLinkHref) then FFocusLink := -1;
end;

function TTyCustomHtmlLabel.CanFocus: Boolean;
begin
  Result := TabStop and inherited CanFocus;
end;

function TTyCustomHtmlLabel.LinkCount: Integer;
begin
  Result := Length(FLinkHref);
end;

function TTyCustomHtmlLabel.LinkHref(AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex > High(FLinkHref)) then
    raise EListError.CreateFmt('%s link %d out of bounds 0 .. %d',
      [ClassName, AIndex, High(FLinkHref)]);
  Result := FLinkHref[AIndex];
end;

procedure TTyCustomHtmlLabel.SetFocusedLink(AValue: Integer);
begin
  if (AValue < 0) or (AValue > High(FLinkHref)) then AValue := -1;
  if FFocusLink = AValue then Exit;
  FFocusLink := AValue;
  Invalidate;
end;

function TTyCustomHtmlLabel.NextLink(AForward: Boolean): Integer;
begin
  Result := -1;
  if Length(FLinkHref) = 0 then Exit;
  if FFocusLink < 0 then
  begin
    if AForward then Result := 0 else Result := High(FLinkHref);
    Exit;
  end;
  if AForward then Result := FFocusLink + 1 else Result := FFocusLink - 1;
  if (Result < 0) or (Result > High(FLinkHref)) then Result := -1;
end;

procedure TTyCustomHtmlLabel.ActivateLink(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(FLinkHref)) then Exit;
  if Assigned(FOnLinkClick) then FOnLinkClick(Self, FLinkHref[AIndex]);
end;

function TTyCustomHtmlLabel.KeyShiftState: TShiftState;
begin
  Result := GetKeyShiftState;
  if GetKeyState(VK_LBUTTON) < 0 then Include(Result, ssLeft);
  if GetKeyState(VK_RBUTTON) < 0 then Include(Result, ssRight);
  if GetKeyState(VK_MBUTTON) < 0 then Include(Result, ssMiddle);
end;

function TTyCustomHtmlLabel.TabHeld: Boolean;
begin
  Result := GetKeyState(VK_TAB) < 0;
end;

function TTyCustomHtmlLabel.LinkHasFocus: Boolean;
begin
  Result := Focused;
end;

procedure TTyCustomHtmlLabel.CMWantSpecialKey(var Message: TLMKey);
var
  sh: TShiftState;
begin
  if (Message.CharCode = VK_TAB) and Enabled and (FFocusLink >= 0) then
  begin
    sh := KeyShiftState;
    if (sh * [ssCtrl, ssAlt, ssMeta] = []) and (NextLink(not (ssShift in sh)) >= 0) then
    begin
      Message.Result := 1;
      Exit;
    end;
  end;
  inherited;
end;

procedure TTyCustomHtmlLabel.DoEnter;
var
  sh: TShiftState;
begin
  sh := KeyShiftState;
  if (Length(FLinkHref) > 0) and (sh * [ssLeft, ssRight, ssMiddle] = []) then
  begin
    if TabHeld then
    begin
      if ssShift in sh then FocusedLink := High(FLinkHref) else FocusedLink := 0;
    end
    else if FFocusLink < 0 then
      FocusedLink := 0;
  end;
  inherited DoEnter;
end;

procedure TTyCustomHtmlLabel.DoExit;
begin
  FSpaceDown := False;
  inherited DoExit;
end;

procedure TTyCustomHtmlLabel.KeyDown(var Key: Word; Shift: TShiftState);
var
  back, fwd: Word;
  n: Integer;
begin
  inherited KeyDown(Key, Shift);
  if (Key = 0) or not IsEnabled or (Length(FLinkHref) = 0) then Exit;
  if Shift * [ssCtrl, ssAlt, ssMeta] <> [] then Exit;
  if IsRightToLeft then
  begin
    back := VK_RIGHT;
    fwd := VK_LEFT;
  end
  else
  begin
    back := VK_LEFT;
    fwd := VK_RIGHT;
  end;
  if Key = VK_TAB then
  begin
    { Here only when CMWantSpecialKey asked for it: there is a link that way. }
    n := NextLink(not (ssShift in Shift));
    if n >= 0 then
    begin
      FocusedLink := n;
      Key := 0;
    end;
  end
  else if (Key = back) or (Key = VK_UP) or (Key = fwd) or (Key = VK_DOWN) then
  begin
    n := NextLink((Key = fwd) or (Key = VK_DOWN));
    if n >= 0 then FocusedLink := n;
    Key := 0;   // the arrows stay in the label, at the ends too
  end
  else if (Key = VK_RETURN) and (FFocusLink >= 0) then
  begin
    Key := 0;
    ActivateLink(FFocusLink);
  end
  else if (Key = VK_SPACE) and (FFocusLink >= 0) then
  begin
    FSpaceDown := True;
    Key := 0;
  end;
end;

procedure TTyCustomHtmlLabel.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key = VK_SPACE) and FSpaceDown then
  begin
    FSpaceDown := False;
    Key := 0;
    if IsEnabled then ActivateLink(FFocusLink);
  end;
end;

procedure TTyCustomHtmlLabel.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  i: Integer;
begin
  if Button = mbLeft then
  begin
    EnsureLayout;
    i := LinkIndexAt(X, Y);
    if i >= 0 then FocusedLink := i;
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

function TTyCustomHtmlLabel.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyLabel': it paints per-run fragments plus link underlines — marks a plain label has no concept of.
    Added to 'TyLabel's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyHtmlLabel';
end;

procedure TTyCustomHtmlLabel.SetHtml(const AValue: string);
begin
  if FHtml = AValue then Exit;
  FHtml := AValue;
  FRuns := TyHtmlParse(FHtml);
  IndexLinks;
  SetLength(FLayout, 0);   // force a re-layout
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomHtmlLabel.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  SetLength(FLayout, 0);
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomHtmlLabel.BuildLayout(AContentLeft, AContentTop, AContentWidth, APPI: Integer;
  out AExtW, AExtH: Integer);
var
  bmp: TBGRABitmap;
  S: TTyStyleSet;
  baseSize: Integer;
  fontName: string;
  frags: TTyHtmlFragArray;
  fragLine: array of Integer;
  lineH, lineTop: array of Integer;
  nf, curLine, penX, curLineH, ii, jj, kk, rh, sLen, yy, maxRight, h: Integer;
  run: TTyHtmlRun;

  procedure EnsureLine(idx: Integer);
  begin
    if idx > High(lineH) then SetLength(lineH, idx + 1);
  end;

  procedure NewLine;
  begin
    EnsureLine(curLine);
    if curLineH > lineH[curLine] then lineH[curLine] := curLineH;
    Inc(curLine);
    EnsureLine(curLine);
    penX := AContentLeft;
    curLineH := 0;
  end;

  procedure PlaceToken(const ATok: string; AIsSpace: Boolean);
  var w, k: Integer;
      rest: string;
  begin
    w := bmp.TextSize(ATok).cx;
    { #376: a token wider than the whole content box -- an address, a path, no space to wrap
      at -- is broken where the line runs out, as TyWrapTextCJK breaks it: it starts a line of
      its own, each full line goes out, and the rest goes on like any token. Every piece keeps
      the run, so a link is a link on each of its lines. }
    if FWordWrap and (AContentWidth > 0) and not AIsSpace and (w > AContentWidth) then
    begin
      k := TyOverlongWordHead(ATok, AContentWidth, bmp);
      if k < Length(ATok) then
      begin
        if penX > AContentLeft then NewLine;
        rest := ATok;
        while k < Length(rest) do
        begin
          PlaceToken(Copy(rest, 1, k), False);
          NewLine;
          Delete(rest, 1, k);
          k := TyOverlongWordHead(rest, AContentWidth, bmp);
        end;
        PlaceToken(rest, False);
        Exit;
      end;
    end;
    if FWordWrap and (AContentWidth > 0) and (penX > AContentLeft)
       and (penX + w > AContentLeft + AContentWidth) then
    begin
      NewLine;
      if AIsSpace then Exit;   // drop a wrapping space
    end;
    if AIsSpace and (penX = AContentLeft) then Exit;   // skip a leading space
    if nf > High(frags) then
    begin
      SetLength(frags, (nf + 1) * 2);
      SetLength(fragLine, (nf + 1) * 2);
    end;
    frags[nf].Run := run;
    frags[nf].Run.Text := ATok;
    if ii <= High(FRunLink) then frags[nf].Link := FRunLink[ii] else frags[nf].Link := -1;
    frags[nf].Rect := Rect(penX, 0, penX + w, rh);   // Rect.Bottom carries the height for now
    fragLine[nf] := curLine;
    Inc(nf);
    Inc(penX, w);
    if rh > curLineH then curLineH := rh;
  end;

  { #181: a CJK glyph is a wrap point of its own, as TyWrapTextCJK has it for TTyLabel. CJK
    text has no spaces, so a run of it went out as one token and never wrapped.
    #339: but not before a closing mark or after an opening one (kinsoku): the mark stays in
    one token with the glyph beside it, and the two go to the next line together. }
  procedure PlaceWord(const AWord: string);
  var
    p, n, cl, start: Integer;
    cp, prev: Cardinal;
  begin
    p := 1;
    n := Length(AWord);
    start := 1;
    prev := 0;
    while p <= n do
    begin
      cl := UTF8CodepointSize(@AWord[p]);
      if cl < 1 then cl := 1;
      cp := UTF8CodepointToUnicode(@AWord[p], cl);
      if (p > start) and (TyIsCJKCodepoint(prev) or TyIsCJKCodepoint(cp)) and
        TyKinsokuAllowsBreak(prev, cp) then
      begin
        PlaceToken(Copy(AWord, start, p - start), False);
        start := p;
      end;
      prev := cp;
      Inc(p, cl);
    end;
    if start <= n then PlaceToken(Copy(AWord, start, n - start + 1), False);
  end;

begin
  AExtW := 0;
  AExtH := 0;
  SetLength(FLayout, 0);
  S := CurrentStyle;
  baseSize := ResolveFontSize(S);
  fontName := S.FontName;

  bmp := TBGRABitmap.Create(1, 1);
  try
    nf := 0;
    curLine := 0;
    penX := AContentLeft;
    curLineH := 0;
    SetLength(lineH, 1);
    lineH[0] := 0;

    for ii := 0 to High(FRuns) do
    begin
      run := FRuns[ii];
      if run.LineBreak then
      begin
        if curLineH = 0 then
        begin
          ConfigRunFont(bmp, run, fontName, baseSize, S.FontWeight, APPI);
          curLineH := bmp.TextSize('Ag').cy;   // an empty line still has height
        end;
        NewLine;
        Continue;
      end;
      if run.Text = '' then Continue;
      ConfigRunFont(bmp, run, fontName, baseSize, S.FontWeight, APPI);
      rh := bmp.TextSize('Ag').cy;
      jj := 1;
      sLen := Length(run.Text);
      while jj <= sLen do
      begin
        if (run.Text[jj] = ' ') or (run.Text[jj] = #9)
           or (run.Text[jj] = #10) or (run.Text[jj] = #13) then
        begin
          while (jj <= sLen) and ((run.Text[jj] = ' ') or (run.Text[jj] = #9)
                or (run.Text[jj] = #10) or (run.Text[jj] = #13)) do Inc(jj);
          PlaceToken(' ', True);
        end
        else
        begin
          kk := jj;
          while (jj <= sLen) and not ((run.Text[jj] = ' ') or (run.Text[jj] = #9)
                or (run.Text[jj] = #10) or (run.Text[jj] = #13)) do Inc(jj);
          PlaceWord(Copy(run.Text, kk, jj - kk));
        end;
      end;
    end;

    // Finalize the last line's height.
    EnsureLine(curLine);
    if curLineH > lineH[curLine] then lineH[curLine] := curLineH;

    // Cumulative line tops.
    SetLength(lineTop, Length(lineH));
    yy := AContentTop;
    for ii := 0 to High(lineH) do
    begin
      lineTop[ii] := yy;
      Inc(yy, lineH[ii]);
    end;
    AExtH := yy - AContentTop;

    // Assign final Y and collect FLayout; compute width extent.
    SetLength(FLayout, nf);
    maxRight := AContentLeft;
    for ii := 0 to nf - 1 do
    begin
      FLayout[ii] := frags[ii];
      h := frags[ii].Rect.Bottom;   // height stashed earlier
      FLayout[ii].Rect.Top := lineTop[fragLine[ii]];
      FLayout[ii].Rect.Bottom := lineTop[fragLine[ii]] + h;
      if FLayout[ii].Rect.Right > maxRight then maxRight := FLayout[ii].Rect.Right;
    end;
    AExtW := maxRight - AContentLeft;
    { #153: mirrored, each line runs from the right edge: the fragments change sides within the
      content box. Paint and LinkAt both read FLayout, so the links answer where they are drawn. }
    if IsRightToLeft then
      for ii := 0 to nf - 1 do
      begin
        h := FLayout[ii].Rect.Right - FLayout[ii].Rect.Left;
        FLayout[ii].Rect.Left := AContentLeft + AContentWidth - (FLayout[ii].Rect.Right - AContentLeft);
        FLayout[ii].Rect.Right := FLayout[ii].Rect.Left + h;
      end;
  finally
    bmp.Free;
  end;
end;

procedure TTyCustomHtmlLabel.CMBiDiModeChanged(var Message: TLMessage);
begin
  inherited;
  SetLength(FLayout, 0);
  Invalidate;
end;

procedure TTyCustomHtmlLabel.EnsureLayout;
var
  S: TTyStyleSet;
  ppi, cl, ct, cw, ew, eh: Integer;
begin
  if Length(FLayout) > 0 then Exit;
  if Length(FRuns) = 0 then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  cl := MulDiv(S.Padding.Left, ppi, 96);
  ct := MulDiv(S.Padding.Top, ppi, 96);
  cw := ClientWidth - MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96);
  if cw < 1 then cw := 1;
  BuildLayout(cl, ct, cw, ppi, ew, eh);
end;

function TTyCustomHtmlLabel.LinkIndexAt(X, Y: Integer): Integer;
var
  ii: Integer;
  pt: TPoint;
begin
  Result := -1;
  EnsureLayout;   // public: a caller may ask before the first paint
  pt := Point(X, Y);
  for ii := 0 to High(FLayout) do
    if (FLayout[ii].Link >= 0) and PtInRect(FLayout[ii].Rect, pt) then
      Exit(FLayout[ii].Link);
end;

function TTyCustomHtmlLabel.LinkAt(X, Y: Integer): string;
var
  ii: Integer;
  pt: TPoint;
begin
  Result := '';
  pt := Point(X, Y);
  for ii := 0 to High(FLayout) do
    if (FLayout[ii].Run.Href <> '') and PtInRect(FLayout[ii].Rect, pt) then
      Exit(FLayout[ii].Run.Href);
end;

procedure TTyCustomHtmlLabel.ShouldAutoAdjust(var AWidth, AHeight: Boolean);
begin
  inherited ShouldAutoAdjust(AWidth, AHeight);
  if AutoSize and FWordWrap then AWidth := True;
end;

procedure TTyCustomHtmlLabel.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, padW, padH, cl, ct, cw, ew, eh: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  padW := MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96);
  padH := MulDiv(S.Padding.Top + S.Padding.Bottom, ppi, 96);
  cl := MulDiv(S.Padding.Left, ppi, 96);
  ct := MulDiv(S.Padding.Top, ppi, 96);
  if FWordWrap then
  begin
    cw := ClientWidth - padW;
    if cw < 1 then cw := 1;
  end
  else
    cw := 0;   // no wrapping -> natural width
  BuildLayout(cl, ct, cw, ppi, ew, eh);
  PreferredWidth := ew + padW;
  PreferredHeight := eh + padH;
  if PreferredWidth < 1 then PreferredWidth := 1;
  if PreferredHeight < 1 then PreferredHeight := 1;
end;

procedure TTyCustomHtmlLabel.DoSetBounds(ALeft, ATop, AWidth, AHeight: Integer);
var
  widthChanged: Boolean;
begin
  widthChanged := AWidth <> Width;
  inherited DoSetBounds(ALeft, ATop, AWidth, AHeight);
  SetLength(FLayout, 0);   // width may have changed -> stale layout
  if widthChanged and FWordWrap and AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
end;

procedure TTyCustomHtmlLabel.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, ov, FrameS, FocS: TTyStyleSet;
  ring: TRect;
  off, jj: Integer;
  fb: TBGRABitmap;
  contentRect: TRect;
  cl, ct, cw, ew, eh, baseSize, ii, th, ly, thd: Integer;
  fontName: string;
  linkColor, col: TTyColor;
  run: TTyHtmlRun;
  isLink: Boolean;
  rr: TRect;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    // Fill the (transparent-fill) label background + honor disabled opacity, and
    // composite the parent backdrop behind this windowed control.
    contentRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    { #426: the :focus outline is drawn below -- round the focused LINK, or round the whole
      label when no link has the keyboard (no links, or the focus came by a click on plain
      text). Not by DrawFrame: the rule's outline-offset is negative (the ring stands out from
      the link), and round the control that put it outside the window, where nothing shows. }
    FrameS := S;
    Exclude(FrameS.Present, tpOutline);
    DrawFrame(P, contentRect, FrameS);

    cl := P.Scale(S.Padding.Left);
    ct := P.Scale(S.Padding.Top);
    cw := (contentRect.Right - contentRect.Left) - P.Scale(S.Padding.Left + S.Padding.Right);
    if cw < 1 then cw := 1;
    BuildLayout(cl, ct, cw, APPI, ew, eh);

    // Link colour = the theme accent (fall back to the text colour if unavailable).
    ov := ActiveController.Model.ResolveOverride('color: var(--accent);');
    if tpTextColor in ov.Present then linkColor := ov.TextColor
    else linkColor := S.TextColor;

    baseSize := ResolveFontSize(S);
    fontName := S.FontName;
    th := P.Scale(1);
    if th < 1 then th := 1;

    { The runs are laid out in layout pixels (BuildLayout measures at APPI) and drawn straight
      on the layer, which counts device pixels: each run's box and the rule thickness are
      mapped, and its font is set at the raster PPI (#83). }
    fb := P.Bitmap;
    thd := P.Dev(th);
    for ii := 0 to High(FLayout) do
    begin
      run := FLayout[ii].Run;
      isLink := run.Href <> '';
      ConfigRunFont(fb, run, fontName, baseSize, S.FontWeight, P.RasterPPI);
      rr := P.Dev(FLayout[ii].Rect);
      if isLink then col := linkColor
      else if run.HasColor then col := LclColorToTy(run.Color)
      else col := S.TextColor;
      fb.TextOut(rr.Left, rr.Top, run.Text, TyColorToBGRA(col));
      // Links are underlined for affordance; <u> underlines any run; <s> strikes it.
      if run.Underline or isLink then
      begin
        ly := rr.Bottom - thd;
        fb.FillRect(rr.Left, ly, rr.Right, ly + thd,
          TyColorToBGRA(col), dmDrawWithTransparency);
      end;
      if run.Strike then
      begin
        ly := (rr.Top + rr.Bottom) div 2;
        fb.FillRect(rr.Left, ly, rr.Right, ly + thd,
          TyColorToBGRA(col), dmDrawWithTransparency);
      end;
    end;
    { #426: the focus ring round the link the keyboard is on -- one ring per line it runs over
      (its fragments on that line, side by side), outline-offset from them (negative = out),
      kept inside the label so the window does not cut it off. }
    if LinkHasFocus then FocS := StyleInState(CurrentStates + [tysFocused]);
    if LinkHasFocus and (FFocusLink < 0) and (tpOutline in FocS.Present) and (FocS.OutlineWidth > 0) then
      { No link has the keyboard: the ring round the label, inside it. }
      P.StrokeBorder(contentRect, TyEffectiveCorners(FocS), FocS.OutlineWidth, FocS.OutlineColor)
    else if LinkHasFocus and (tpOutline in FocS.Present) and (FocS.OutlineWidth > 0) then
    begin
      off := P.Scale(FocS.OutlineOffset);
      ii := 0;
      while ii <= High(FLayout) do
      begin
        if FLayout[ii].Link <> FFocusLink then
        begin
          Inc(ii);
          Continue;
        end;
        ring := FLayout[ii].Rect;
        jj := ii + 1;
        while (jj <= High(FLayout)) and (FLayout[jj].Link = FFocusLink) and
              (FLayout[jj].Rect.Top = FLayout[ii].Rect.Top) do
        begin
          UnionRect(ring, ring, FLayout[jj].Rect);
          Inc(jj);
        end;
        InflateRect(ring, -off, -off);
        if ring.Left < contentRect.Left then ring.Left := contentRect.Left;
        if ring.Top < contentRect.Top then ring.Top := contentRect.Top;
        if ring.Right > contentRect.Right then ring.Right := contentRect.Right;
        if ring.Bottom > contentRect.Bottom then ring.Bottom := contentRect.Bottom;
        P.StrokeBorder(ring, TyEffectiveCorners(FocS), FocS.OutlineWidth, FocS.OutlineColor);
        ii := jj;
      end;
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomHtmlLabel.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomHtmlLabel.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  onLink: Boolean;
begin
  EnsureLayout;
  onLink := LinkAt(X, Y) <> '';
  { Only OVERRIDE the cursor while over a link, and restore the app-set Cursor when
    leaving it -- do not hard-clobber to crDefault (that would eat a user's Cursor). }
  if onLink and not FOverLink then
  begin
    FSavedCursor := Cursor;
    Cursor := crHandPoint;
    FOverLink := True;
  end
  else if (not onLink) and FOverLink then
  begin
    Cursor := FSavedCursor;
    FOverLink := False;
  end;
  inherited MouseMove(Shift, X, Y);
end;

procedure TTyCustomHtmlLabel.MouseLeave;
begin
  if FOverLink then
  begin
    Cursor := FSavedCursor;   { restore if the mouse left the control while over a link }
    FOverLink := False;
  end;
  inherited MouseLeave;
end;

procedure TTyCustomHtmlLabel.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  href: string;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button = mbLeft then
  begin
    EnsureLayout;
    href := LinkAt(X, Y);
    if (href <> '') and Assigned(FOnLinkClick) then
      FOnLinkClick(Self, href);
  end;
end;

initialization
  RegisterClass(TTyHtmlLabel);

end.
