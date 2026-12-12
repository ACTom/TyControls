unit tyControls.LinkLabel;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Controls, Graphics, LCLType,
  tyControls.Types, tyControls.Painter, tyControls.Base;

{ Underline rect for a caption of measured pixel width AWidthPx, horizontally
  aligned per AAlign inside AContentRect and dropped AUnderlineDrop px above the
  content bottom. Clamps the width to the content width so the line never spills.
  Pure geometry -> unit-tested. }
function TyLinkUnderlineRect(const AContentRect: TRect; AWidthPx, AUnderlineDrop: Integer;
  AAlign: TAlignment): TRect;

type
  { A themed hyperlink label: the caption is drawn in the theme's link ink (TyLinkLabelLink)
    and underlined with a 1px hairline spanning the measured text width (like the About-dialog
    homepage link). On hover the ink is brightened slightly. Clicking opens URL via OpenURL when
    AutoOpen and URL <> ''. Text font comes from CurrentStyle (typeKey 'TyLinkLabel'), never
    hard-coded.

    #426: WINDOWED (TTyCustomControl), so the link can have the keyboard: with TabStop on, Tab
    reaches it, Enter or Space opens it -- OnClick, then URL, exactly as a click -- and a focus
    ring (TyLinkLabel:focus's outline) is drawn round the link's text. It was a graphic control,
    which LCL can never focus. TabStop stays off by default, as VCL's TLinkLabel: a form keeps
    its Tab order until the author puts the link in it. }
  TTyCustomLinkLabel = class(TTyCustomControl)
  private
    FAlignment: TAlignment;
    FLayout: TTextLayout;
    FURL: string;
    FAutoOpen: Boolean;
    FRefitting: Boolean;   // guards the AutoSize re-fit in Invalidate against re-entry
    FSpaceDown: Boolean;   // Space held down on it; it opens the link on the key-up
    procedure SetAlignment(AValue: TAlignment);
    procedure SetLayout(AValue: TTextLayout);
    procedure SetURL(const AValue: string);
    { Effective font size: theme font-size, then control Font.Size, then a default. }
    function ResolveFontSize(const AStyle: TTyStyleSet): Integer;
    { The accent (link) colour, brightened when hovered. }
    function LinkColor: TTyColor;
  protected
    function GetStyleTypeKey: string; override;   // 'TyLabel' (reuse label theming)
    { The width the caption really needs: the measured text plus the theme's padding.
      Without it the link keeps whatever width the .lfm gave it, and a caption that outgrows
      that width -- a longer translation, a denser scale, a skin with a bigger font -- is
      clipped, taking the accent underline (which clamps to the content width) with it. A
      skin legitimately changes font and padding, which is exactly why a hand-set width
      cannot survive a skin switch. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    { The caption's drawn size in DEVICE px at APPI. The '&' is deliberately NOT stripped:
      RenderTo hands Caption to DrawText verbatim (this label does no mnemonic parsing -- a
      hyperlink has no Alt+key path), so an ampersand is a real glyph here and measuring it
      away would under-reserve. }
    procedure MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
    { Caption changes at runtime route here (CM_TEXTCHANGED); with AutoSize the link must
      re-measure to the new text. }
    procedure TextChanged; override;
    { A theme switch reaches every control as a bare Invalidate, and the new theme brings a
      different font and padding -- so the width the caption needs changed too and an
      AutoSize link has to re-fit here, not merely repaint. }
    procedure Invalidate; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure Click; override;
    { #426: Enter opens the link at once; Space on its key-up, once (a check box's #151 rule). }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    { #426: the focus ring is drawn while this is True -- Focused; virtual so a test can draw
      it without a window that has the focus. }
    function LinkHasFocus: Boolean; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { #426: only a tab stop takes the focus -- by Tab, by the arrows, by a click or from code.
      LCL's arrow keys walk every control CanFocus admits (TApplication.DoArrowKey ->
      SelectNext with CheckTabStop off; GetTabOrderList filters by CanFocus), so with only
      TabStop off a windowed link was one arrow press away, and Enter then opened it. VCL's
      TLinkLabel does not take the focus from a click either while TabStop is off; the click
      itself opens the link as always. The scroll bar does the same (#56). }
    function CanFocus: Boolean; override;
    { #426: the box round the link's text, client px at APPI -- where the underline runs across
      and the text's line box down. The focus ring is drawn round it. }
    function LinkTextRect(APPI: Integer): TRect;
  protected
    property URL: string read FURL write SetURL;
    property AutoOpen: Boolean read FAutoOpen write FAutoOpen default True;
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    property Layout: TTextLayout read FLayout write SetLayout default tlCenter;
  published
    { #108: TControl publishes Cursor and a redeclaration cannot unpublish it, so it is redeclared
      here with the value the constructor sets -- the designer can then store the other ones,
      and a descendant gets the clause too. }
    property Cursor default crHandPoint;
  end;

  { TTyLinkLabel publishes TTyCustomLinkLabel's properties; everything lives in TTyCustomLinkLabel. }
  TTyLinkLabel = class(TTyCustomLinkLabel)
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
    { #426: off by default (VCL's too): set it and Tab reaches the link. }
    property TabStop;
    property TabOrder;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    { Off by default (a designed link keeps the width the .lfm gave it). Switch it on and the
      link WIDENS to hug its caption plus the theme's padding, so a caption that grows
      lengthens the control -- and with it the accent underline -- instead of being clipped.
      Height is left alone (see CalculatePreferredSize): it belongs to whoever lays out the row. }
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
    property URL;
    property AutoOpen;
    property Alignment;
    property Layout;
  end;

implementation

uses
  LCLIntf,                       // OpenURL
  tyControls.StyleModel,         // ActiveController.Model.ResolveStyle
  tyControls.Css.Values;         // TyLighten

{ #426: the box the caption's text takes in AContent: its line box down (ATextSize.cy, placed by
  ALayout), and across the stretch the underline runs (TyLinkUnderlineRect: the text's width,
  never wider than AContent, placed by AAlign). The underline and the focus ring both stand on
  it. }
function LinkBox(const AContent: TRect; const ATextSize: TSize; ALayout: TTextLayout;
  AAlign: TAlignment): TRect;
var
  u: TRect;
begin
  Result := AContent;
  case ALayout of
    tlTop:    Result.Bottom := Result.Top + ATextSize.cy;
    tlCenter: begin
                Result.Top := Result.Top + ((AContent.Bottom - AContent.Top) - ATextSize.cy) div 2;
                Result.Bottom := Result.Top + ATextSize.cy;
              end;
  else
    Result.Top := Result.Bottom - ATextSize.cy;
  end;
  u := TyLinkUnderlineRect(Result, ATextSize.cx, 0, AAlign);
  Result.Left := u.Left;
  Result.Right := u.Right;
end;

function TyLinkUnderlineRect(const AContentRect: TRect; AWidthPx, AUnderlineDrop: Integer;
  AAlign: TAlignment): TRect;
var
  contentW, tw, lx, uy: Integer;
begin
  contentW := AContentRect.Right - AContentRect.Left;
  tw := AWidthPx;
  if tw < 0 then tw := 0;
  if tw > contentW then tw := contentW;
  case AAlign of
    taRightJustify: lx := AContentRect.Right - tw;
    taCenter:       lx := (AContentRect.Left + AContentRect.Right - tw) div 2;
  else
    lx := AContentRect.Left;    // taLeftJustify
  end;
  uy := AContentRect.Bottom - AUnderlineDrop;
  Result := Rect(lx, uy, lx + tw, uy + 1);
end;

{ TTyCustomLinkLabel }

constructor TTyCustomLinkLabel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAlignment := taLeftJustify;
  FLayout := tlCenter;
  FAutoOpen := True;
  Cursor := crHandPoint;
  TabStop := False;   // #426: Tab reaches it once the author says so (VCL's default)
end;

procedure TTyCustomLinkLabel.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  if Shift * [ssCtrl, ssAlt, ssMeta] <> [] then Exit;
  case Key of
    VK_RETURN:
      begin
        Key := 0;
        Click;   // OnClick, then the URL: what a click does
      end;
    VK_SPACE:
      begin
        FSpaceDown := True;   // the key-up opens it
        Key := 0;
      end;
  end;
end;

procedure TTyCustomLinkLabel.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key = VK_SPACE) and FSpaceDown then
  begin
    FSpaceDown := False;
    Key := 0;
    if IsEnabled then Click;
  end;
end;

procedure TTyCustomLinkLabel.DoExit;
begin
  FSpaceDown := False;
  inherited DoExit;
end;

function TTyCustomLinkLabel.LinkTextRect(APPI: Integer): TRect;
var
  P: TTyPainter;
  S: TTyStyleSet;
  ContentRect: TRect;
  weight: Integer;
  ts: TSize;
begin
  Result := Rect(0, 0, 0, 0);
  if Caption = '' then Exit;
  S := CurrentStyle;
  weight := S.FontWeight;
  if weight <= 0 then weight := 400;
  P := TTyPainter.Create;
  try
    P.BeginPaint(nil, Rect(0, 0, 1, 1), APPI);   // measure only
    ts := P.MeasureText(Caption, S.FontName, ResolveFontSize(S), weight);
    P.EndPaint;
  finally
    P.Free;
  end;
  ContentRect := Rect(0, 0, ClientWidth, ClientHeight);
  Result := LinkBox(ContentRect, ts, FLayout, FAlignment);
end;

function TTyCustomLinkLabel.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyLabel': an always-on accent underline is a mark a plain label never draws.
    Added to 'TyLabel's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyLinkLabel';
end;

function TTyCustomLinkLabel.ResolveFontSize(const AStyle: TTyStyleSet): Integer;
begin
  Result := TyResolveFontSize(AStyle, ParentFont, Font.Size, ActiveController);
end;

function TTyCustomLinkLabel.LinkColor: TTyColor;
var
  accentS: TTyStyleSet;
begin
  { Hyperlink ink has its own key. It used to borrow 'TyGaugeFill' to avoid adding a rule —
    which meant recolouring a gauge's fill silently recoloured every hyperlink in the app,
    and the link colour itself could not be themed at all. Same resolved value (both are
    var(--accent)), read off `color` because this is text ink, not a fill. }
  { The label's Font.Color and a StyleOverride colour win over the theme's link ink (#113). }
  accentS := PartStyle('TyLinkLabelLink', StyleClass, []);
  Result := accentS.TextColor;
  if FHover then
    Result := TyLighten(Result, 15);   // brighten slightly on hover
end;

procedure TTyCustomLinkLabel.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Invalidate;
end;

procedure TTyCustomLinkLabel.SetLayout(AValue: TTextLayout);
begin
  if FLayout = AValue then Exit;
  FLayout := AValue;
  Invalidate;
end;

procedure TTyCustomLinkLabel.SetURL(const AValue: string);
begin
  if FURL = AValue then Exit;
  FURL := AValue;
end;

procedure TTyCustomLinkLabel.Click;
begin
  inherited Click;   // fire OnClick first
  if FAutoOpen and (FURL <> '') then
    OpenURL(FURL);
end;

procedure TTyCustomLinkLabel.MeasureCaption(APPI: Integer; out AWidth, AHeight: Integer);
var
  S: TTyStyleSet;
  Meas: TBitmap;
  weight: Integer;
begin
  // The same style RenderTo paints with, so what AutoSize reserves and what gets drawn
  // cannot drift when a skin changes the font family, size or weight.
  S := CurrentStyle;
  // RenderTo's own normalisation: an unset weight paints as regular, so measure it as one.
  weight := S.FontWeight;
  if weight <= 0 then weight := 400;
  Meas := TBitmap.Create;
  try
    Meas.SetSize(1, 1);
    // The measuring twin of TyConfigureTextFont, which the paint path goes through.
    TyConfigureMeasureFont(Meas.Canvas, S.FontName, ResolveFontSize(S), weight, APPI);
    // Caption verbatim -- RenderTo never calls TyParseMnemonic, so an '&' is a drawn glyph.
    AWidth := Meas.Canvas.TextWidth(Caption);
    // A stable reference glyph: an empty caption still measures as one line.
    AHeight := Meas.Canvas.TextHeight('Ag');
    if AWidth < 0 then AWidth := 0;
    if AHeight < 1 then AHeight := 1;
  finally
    Meas.Free;
  end;
end;

procedure TTyCustomLinkLabel.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, tw, th: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  MeasureCaption(ppi, tw, th);
  { The underline needs no slot of its own: TyLinkUnderlineRect spans the MEASURED caption
    width and clamps it to the content width, so a box that fits the text fits the hairline
    exactly. Reserving the caption width is therefore also what keeps the link's mark
    full-length -- clip the text and the underline shortens with it.
    The theme padding is added even though RenderTo lays the caption out in the FULL client
    rect (this control applies no padding inset): that can only leave slack, never cut the
    caption short, and a skin that pads TyLinkLabel still gets the roomier box it asked for. }
  PreferredWidth := tw + MulDiv(S.Padding.Left + S.Padding.Right, ppi, 96);
  if PreferredWidth < 1 then PreferredWidth := 1;
  { WIDTH ONLY -- 0 is LCL's "no preference on this axis", so the label keeps its height.
    A caption-driven control grows sideways for a longer caption; its height is a LAYOUT
    decision, owned by whoever arranges the row. Proposing a height as well makes the control
    fight any container that pins one: TTyToolBar sizes every child to its ButtonHeight, so a
    child asking for a different one bounced between the two until LCL aborted with
    "TControl.ChangeBounds loop detected". Callers who want the caption's natural height can
    read it from MeasureCaption plus the style's vertical padding. }
  PreferredHeight := 0;
end;

procedure TTyCustomLinkLabel.TextChanged;
begin
  inherited TextChanged;
  // The new caption needs a different width, so an auto-sized link must re-fit.
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
end;

procedure TTyCustomLinkLabel.Invalidate;
begin
  inherited Invalidate;
  { A theme switch reaches every control as a bare Invalidate (TTyStyleController broadcasts
    one to each registered control), and the new theme brings a different font and padding --
    so the width an AutoSize link needs changed too. Without re-fitting here the link keeps
    the old skin's width and the caption is clipped, which is exactly what a hand-set width
    does under the 'xp' skin.
    FRefitting guards the re-entry: AdjustSize -> SetBounds -> Invalidate would recurse. }
  if AutoSize and not FRefitting and not (csDestroying in ComponentState) then
  begin
    FRefitting := True;
    try
      InvalidatePreferredSize;
      AdjustSize;
    finally
      FRefitting := False;
    end;
  end;
end;

function TTyCustomLinkLabel.CanFocus: Boolean;
begin
  Result := TabStop and inherited CanFocus;
end;

function TTyCustomLinkLabel.LinkHasFocus: Boolean;
begin
  Result := Focused;
end;

procedure TTyCustomLinkLabel.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, FrameS, FocS: TTyStyleSet;
  ContentRect, UnderR, TextR, Ring: TRect;
  fontSize, weight, tw, off: Integer;
  ts: TSize;
  col: TTyColor;
  fill: TTyFill;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    ContentRect := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    { #426: a windowed control now. DrawFrame lays the parent's backdrop under it (the surface
      a graphic control drew straight onto) and honours :disabled { opacity } as the label did;
      the theme gives TyLinkLabel no background or border, so that is all it draws. Its :focus
      outline is the LINK's, drawn round the text below -- not round the control. }
    FrameS := S;
    Exclude(FrameS.Present, tpOutline);
    DrawFrame(P, ContentRect, FrameS);
    fontSize := ResolveFontSize(S);
    weight := S.FontWeight;
    if weight <= 0 then weight := 400;
    col := LinkColor;

    P.DrawText(ContentRect, Caption, S.FontName, fontSize, weight, col,
      FAlignment, FLayout, False);

    // 1px accent underline spanning the measured caption width.
    if Caption <> '' then
    begin
      ts := P.MeasureText(Caption, S.FontName, fontSize, weight);
      tw := ts.cx;
      { #181: under the text where Layout put it -- the line box DrawText laid it in -- not at
        the bottom of the control, which only matched the text when the two were one height. }
      TextR := LinkBox(ContentRect, ts, FLayout, FAlignment);
      UnderR := Rect(TextR.Left, TextR.Bottom - P.Scale(3), TextR.Left + TextR.Right - TextR.Left,
        TextR.Bottom - P.Scale(3) + 1);
      if tw <= 0 then UnderR.Right := UnderR.Left;
      if (UnderR.Right > UnderR.Left) then
      begin
        fill := Default(TTyFill);
        fill.Kind := tfkSolid;
        fill.Color := col;
        P.FillBackground(UnderR, fill, TyUniformCorners(0));
      end;
      { #426: the focus ring round the link's text, outline-offset from it (negative = out), kept
        inside the control so the window does not cut it off. }
      if LinkHasFocus then FocS := StyleInState(CurrentStates + [tysFocused]);
      if LinkHasFocus and (tpOutline in FocS.Present) and (FocS.OutlineWidth > 0) then
      begin
        Ring := TextR;
        off := P.Scale(FocS.OutlineOffset);
        InflateRect(Ring, -off, -off);
        if Ring.Left < ContentRect.Left then Ring.Left := ContentRect.Left;
        if Ring.Top < ContentRect.Top then Ring.Top := ContentRect.Top;
        if Ring.Right > ContentRect.Right then Ring.Right := ContentRect.Right;
        if Ring.Bottom > ContentRect.Bottom then Ring.Bottom := ContentRect.Bottom;
        P.StrokeBorder(Ring, TyEffectiveCorners(FocS), FocS.OutlineWidth, FocS.OutlineColor);
      end;
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomLinkLabel.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
