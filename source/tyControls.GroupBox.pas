unit tyControls.GroupBox;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, LMessages,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Accel;
type
  TTyCustomGroupBox = class(TTyCustomControl, ITyChromeHost)
  private
    FAlignment: TAlignment;
    procedure SetAlignment(AValue: TAlignment);
    { Shared caption-band height: 16 logical px scaled to APPI.
      Used by both RenderTo and AdjustClientRect so they stay in sync. }
    function CapHAtPPI(APPI: Integer): Integer;
    { The caption's band -- the gap it breaks in the top border -- and the box its text is
      drawn in, for a box AW wide at APPI; False when there is no caption. One definition
      for the box's own paint and for its chrome layer. }
    function LegendAt(APPI, AW: Integer; const AStyle: TTyStyleSet; out ABand, AText: TRect;
      out ADisp: string; out AMnemonic: Integer): Boolean;
    { The caption over the top border, with the box's (0,0) at AOrigin on APainter. }
    procedure PaintLegend(APainter: TTyPainter; const AOrigin: TPoint;
      const AStyle: TTyStyleSet; APPI, AW: Integer);
  protected
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure AdjustClientRect(var ARect: TRect); override;
    function DialogChar(var Message: TLMKey): Boolean; override;
    { #174: the caption is the control's own Caption -- a field of its own hid it, so an action's
      caption did not show and Text said something else (the Name, at design time). }
    procedure TextChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { ITyChromeHost: the frame, its focus ring and the caption across the top border stay
      whole on top of the children -- a hand-placed child no longer cuts the caption out of
      the line. Virtual, so a descendant that draws more chrome adds it. }
    function ChromeFreeRect: TRect; virtual;
    procedure PaintChromeLayer(APainter: TTyPainter; const AOrigin: TPoint); virtual;
    function ChromeSignature: string; virtual;
    property Caption;
    { NOTE: this is the CAPTION's alignment in the band, and it has no LCL counterpart --
      TGroupBox/TRadioGroup/TCheckGroup publish no Alignment at all. It is emphatically NOT
      TCustomCheckBox.Alignment, which is a TLeftRight naming the side the INDICATOR sits on
      (see TTyCheckBox.Alignment). Same word, two subjects; recorded so nobody unifies them. }
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
  end;

  { TTyGroupBox publishes TTyCustomGroupBox's properties; everything lives in TTyCustomGroupBox. }
  TTyGroupBox = class(TTyCustomGroupBox)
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
    { AutoSize hugs the contents: TWinControl computes a container's preferred size from its
      children, and AdjustClientRect reserves the caption band plus the themed padding. }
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
    property Caption;
    property Alignment;
    { The size of the space INSIDE the frame. On a group box the client and the outer bounds
      differ by the caption band and the themed padding, which is exactly what makes "I need
      this much room inside" the natural thing to say -- and it was unsayable in the designer
      and dropped from any ported .lfm that pinned it (LCL: stdctrls.pp:193-194). }
    property ClientWidth;
    property ClientHeight;
    { Docking, republished exactly as TGroupBox does and for the same reason TTyPanel does
      it (tyControls.Panel.pas): every member here is TWinControl's or TControl's own, and
      the dock manager that drives them is LCL code we do not touch.

      It really is republish and not re-implementation, and that is measured rather than
      assumed -- a real drag (mouse_event into the system input queue, hit-tested by
      Windows, dispatched through LCL's DragManager) docks a control into a ty group box
      with no source change at all, and the same probe with DockSite:=False refuses it.
      The findings are in plans/2026-08-04-parity-remaining-programs.md. TTyFormSurface
      does not get in the dock manager's way either; the site's Parent was the surface.

      DockSite/UseDockManager/OnDockDrop/OnDockOver/OnUnDock are public on TWinControl;
      OnGetSiteInfo/OnGetDockCaption and OnStartDock/OnEndDock are PROTECTED, so before
      this no route reached those four -- not the designer, and not hand-written code
      either. }
    property DockSite;
    property UseDockManager;
    property OnDockDrop;
    property OnDockOver;
    property OnUnDock;
    property OnGetSiteInfo;
    property OnGetDockCaption;
    property OnStartDock;
    property OnEndDock;
    property Align;
    property Anchors;
  end;

{ TyGroupRowPitch — PURE, and the shared row-pitch rule of every item-grid group that hosts
  real child controls (TTyRadioGroup, TTyCheckGroup). Both arguments are DEVICE pixels.

  AThemeRowH is what the theme asks for (--row-height, already scaled to the control's ppi).
  AItemMinH is what one hosted item's own Constraints.MinHeight demands -- itself entirely
  theme-derived (caption line + --pad-control, floored at --radio-size / --checkbox-size).

  The larger wins, and that is not a preference. LCL clamps EVERY SetBounds up to
  Constraints.MinHeight, so laying rows AThemeRowH apart while each row is drawn AItemMinH
  tall does not produce shorter rows -- it produces OVERLAPPING ones, and the lower row is a
  later sibling and therefore higher in the child z-order, so it paints over the bottom of
  the row above it. The 2px :focus ring lives exactly at that edge, which is how "the focus
  ring's bottom edge is cut off" was reported. On the default light theme at 96ppi the
  numbers were 22 and 25: three pixels of overlap, and the whole bottom of the ring.

  Pure and unit-level ON PURPOSE. A console test process measures the caption font at 9px
  where a GUI process measures 17, so the hosted item's own minimum comes out at 17 instead
  of 25 there and the overlap never arises in the test runner at all -- an assertion made on
  those ambient numbers is permanently, falsely green (measured: it was, and it let a mutant
  that deleted this whole rule survive). Stating the rule as a function of its two inputs is
  the only form of it a headless test can actually hold. }
function TyGroupRowPitch(AThemeRowH, AItemMinH: Integer): Integer;

const
  { The fallback for --row-height, used ONLY when a theme defines no such token. Not a
    layout constant: every theme in the tree defines it, so this value never reaches a
    real skin. }
  TyGroupDefaultRowH = 22;

implementation

function TyGroupRowPitch(AThemeRowH, AItemMinH: Integer): Integer;
begin
  Result := AThemeRowH;
  if AItemMinH > Result then Result := AItemMinH;
  if Result < 1 then Result := 1;   // a zero pitch would stack every row on row 0
end;

{ TTyCustomGroupBox }

function TTyCustomGroupBox.CapHAtPPI(APPI: Integer): Integer;
var
  fh: Integer;
begin
  // v3/C2: caption-band height is a skin-tunable metric (default 16 logical px).
  Result := MulDiv(ActiveController.Metric('--groupbox-caption-height', 16), APPI, 96);
  { #146: and tall enough for the caption's font. A fixed band clipped a larger caption,
    and the children sat under it. }
  if Caption <> '' then
  begin
    fh := TyFontHeightPx(ResolveFontSize(CurrentStyle), APPI);   // the glyphs' full height
    if fh > Result then Result := fh;
  end;
  if Result < 1 then Result := 1;
end;

procedure TTyCustomGroupBox.AdjustClientRect(var ARect: TRect);
var
  S: TTyStyleSet;
  ppi: Integer;
begin
  inherited AdjustClientRect(ARect);
  ppi := Font.PixelsPerInch;
  S := CurrentStyle;
  // Reserve the caption band (Top) AND the themed content padding on every side, so children
  // never paint over the frame's left/right/bottom border. Padding is theme-token-driven
  // (TyGroupBox) — matching how TTyPanel insets its content.
  // Top: the caption band ONLY (it already separates content from the caption; adding padding.Top
  // would double-space). Left/Right/Bottom: the themed padding, so children clear the frame border.
  Inc(ARect.Left,   MulDiv(S.Padding.Left, ppi, 96));
  Inc(ARect.Top,    CapHAtPPI(ppi));
  Dec(ARect.Right,  MulDiv(S.Padding.Right, ppi, 96));
  Dec(ARect.Bottom, MulDiv(S.Padding.Bottom, ppi, 96));
  if ARect.Right < ARect.Left then ARect.Right := ARect.Left;
  if ARect.Bottom < ARect.Top then ARect.Bottom := ARect.Top;
end;

constructor TTyCustomGroupBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TyAccelRegister(Self);
  // Designer container: the IDE drops child controls INTO the box; they lay out below
  // the caption band carved by AdjustClientRect.
  ControlStyle := ControlStyle + [csAcceptsControls];
  { A box put on a form starts without a caption, as it did with a field of its own: the
    control's Caption would take its Name. }
  ControlStyle := ControlStyle - [csSetCaption];
  FAlignment := taLeftJustify;
  Width := 185;
  Height := 105;
end;

destructor TTyCustomGroupBox.Destroy;
begin
  TyAccelUnregister(Self);
  inherited Destroy;
end;

function TTyCustomGroupBox.DialogChar(var Message: TLMKey): Boolean;
var pf: TCustomForm;
begin
  if IsEnabled and TyShownInForm(Self) and TyIsAccelKey(Message, Caption) then   { #142 }
  begin
    pf := GetParentForm(Self);
    if pf <> nil then pf.SelectNext(Self, True, True);   // focus the first child after the group box
    Exit(True);
  end;
  Result := inherited DialogChar(Message);
end;

function TTyCustomGroupBox.GetStyleTypeKey: string;
begin
  Result := 'TyGroupBox';
end;

procedure TTyCustomGroupBox.TextChanged;
begin
  inherited TextChanged;
  Invalidate;
end;

procedure TTyCustomGroupBox.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Invalidate;
end;

function TTyCustomGroupBox.LegendAt(APPI, AW: Integer; const AStyle: TTyStyleSet;
  out ABand, AText: TRect; out ADisp: string; out AMnemonic: Integer): Boolean;
var
  CapH, TextW, BandLeft: Integer;
  MeasBmp: TBitmap;
  BandAlign: TAlignment;
begin
  ABand := Rect(0, 0, 0, 0);
  AText := ABand;
  ADisp := '';
  AMnemonic := 0;
  Result := Caption <> '';
  if not Result then Exit;
  CapH := CapHAtPPI(APPI);
  { MIRRORING: the caption band moves to the other end of the top border (see RenderTo). }
  BandAlign := BidiFlipAlignment(FAlignment, IsRightToLeft);
  TyParseMnemonic(Caption, ADisp, AMnemonic);
  // Measure actual text width using a scratch bitmap canvas so CJK and
  // variable-width fonts are handled correctly (avoids byte-Length * 8).
  MeasBmp := TBitmap.Create;
  try
    MeasBmp.SetSize(1, 1);
    // Measure with the same effective size AND weight the caption is drawn at, so the
    // erased band matches the now-readable text (ResolveFontSize fallback).
    TyConfigureMeasureFont(MeasBmp.Canvas, AStyle.FontName, ResolveFontSize(AStyle),
      AStyle.FontWeight, APPI);
    TextW := MeasBmp.Canvas.TextWidth(ADisp);
  finally
    MeasBmp.Free;
  end;
  if TextW < 1 then TextW := 1;

  // Position the erase band AND the text from the SAME BandLeft per
  // Alignment, so the erased gap stays centered on the caption ink.
  // BandAlign, not FAlignment: this is a physical x, and the two differ under mirroring.
  case BandAlign of
    taCenter:      BandLeft := (AW - (TextW + MulDiv(16, APPI, 96))) div 2;
    taRightJustify:BandLeft := AW - (TextW + MulDiv(16, APPI, 96)) - MulDiv(4, APPI, 96);
  else             BandLeft := MulDiv(4, APPI, 96);   // taLeftJustify (current look: band starts ~Scale(8))
  end;
  if BandLeft < 0 then BandLeft := 0;
  ABand := Rect(BandLeft, 0, BandLeft + TextW + MulDiv(16, APPI, 96), CapH);
  AText := Rect(BandLeft + MulDiv(4, APPI, 96), 0,
    BandLeft + MulDiv(4, APPI, 96) + TextW + MulDiv(8, APPI, 96), CapH);
end;

procedure TTyCustomGroupBox.PaintLegend(APainter: TTyPainter; const AOrigin: TPoint;
  const AStyle: TTyStyleSet; APPI, AW: Integer);
var
  BandRect, TextRect: TRect;
  disp: string;
  mp: Integer;
begin
  if not LegendAt(APPI, AW, AStyle, BandRect, TextRect, disp, mp) then Exit;
  // Break the top border behind the caption. On an image theme show the
  // form's photo through the gap; otherwise fill the OPAQUE resolved parent
  // background (not a transparent erase — the Win10 DWM glass shows an erased
  // gap as white on deactivate).
  if not FillSharpBackdropAt(APainter, BandRect, AOrigin) then
    TyFillParentBgAt(Self, APainter, BandRect, AOrigin, AStyle);
  // Draw caption text within the band, aligned per FAlignment. The alignment is logical
  // for a painter armed for mirroring (the box's own paint) and physical for one that is
  // not (a chrome layer), so the second gets it flipped here.
  OffsetRect(TextRect, AOrigin.X, AOrigin.Y);
  APainter.DrawText(TextRect, disp, AStyle.FontName, ResolveFontSize(AStyle),
    AStyle.FontWeight, AStyle.TextColor,
    BidiFlipAlignment(FAlignment, IsRightToLeft and not APainter.RightToLeft), tlCenter, True,
    TyAccelGatePos(mp));
end;

function TTyCustomGroupBox.ChromeFreeRect: TRect;
var
  S: TTyStyleSet;
  ppi, capH, band: Integer;
begin
  ppi := Font.PixelsPerInch;
  S := CurrentStyle;
  capH := CapHAtPPI(ppi);
  band := TyFrameChromeBand(S, ppi);
  if (band = 0) and (Caption = '') then Exit(Rect(0, 0, Width, Height));
  Result := Rect(band, capH div 2 + band, Width - band, Height - band);
  { the caption sits across the top border, in the whole band above the frame's line }
  if (Caption <> '') and (Result.Top < capH) then Result.Top := capH;
end;

procedure TTyCustomGroupBox.PaintChromeLayer(APainter: TTyPainter; const AOrigin: TPoint);
var
  S: TTyStyleSet;
  ppi, capH: Integer;
begin
  S := CurrentStyle;
  ppi := Font.PixelsPerInch;
  capH := CapHAtPPI(ppi);
  { Dimmed with the box. Plain alpha, no base colour: the layer goes over the child. }
  if tpOpacity in S.Present then APainter.Opacity := S.Opacity;
  TyDrawChromeFrameAt(Self, APainter, Rect(AOrigin.X, AOrigin.Y + capH div 2,
    AOrigin.X + Width, AOrigin.Y + Height), AOrigin, S);   // #394: AOrigin, to look under the box
  PaintLegend(APainter, AOrigin, S, ppi, Width);
end;

function TTyCustomGroupBox.ChromeSignature: string;
var
  S: TTyStyleSet;
  ppi: Integer;
  band, txt: TRect;
  disp: string;
  mp: Integer;
begin
  S := CurrentStyle;
  ppi := Font.PixelsPerInch;
  Result := TyFrameChromeSignature(Self, S, ppi) + '|g' + IntToStr(CapHAtPPI(ppi));
  if LegendAt(ppi, Width, S, band, txt, disp, mp) then
    Result := Result + '|' + disp + '|' + IntToStr(band.Left) + ',' + IntToStr(band.Right)
      + '|' + S.FontName + ',' + IntToStr(ResolveFontSize(S)) + ',' + IntToStr(S.FontWeight)
      + ',' + IntToHex(S.TextColor, 8) + ',' + IntToStr(Ord(FAlignment))
      + BoolToStr(IsRightToLeft, 'r', 'l') + ',' + IntToStr(TyAccelGatePos(mp));
end;

procedure TTyCustomGroupBox.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  W, H, CapH: Integer;
  FrameRect: TRect;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    { MIRRORING: the caption band moves to the other end of the top border. That is the
      whole visible change -- the frame is symmetric and AdjustClientRect insets left and
      right by their own themed paddings, so a mirrored group box only differs there if a
      skin gave it asymmetric padding, and swapping those would put our containers out of
      step with LCL's for no visible gain. Children are laid out by the align engine, which
      does not mirror (see TTyPanel.RenderTo). No internal hit test. }
    S := CurrentStyle;

    W := ARect.Right - ARect.Left;
    H := ARect.Bottom - ARect.Top;

    // Caption band height: 16 logical pixels (matches AdjustClientRect inset)
    CapH := CapHAtPPI(APPI);
    if CapH < 1 then CapH := 1;

    // Draw the frame rect inset from caption mid-line
    FrameRect := Rect(0, CapH div 2, W, H);
    DrawFrame(P, FrameRect, S);

    // The caption band strip sits ABOVE the frame, so DrawFrame never paints it.
    // On an image theme fill it with the form's photo; off-image fill it with the
    // OPAQUE resolved parent background so it is not a transparent gap (which the
    // Win10 DWM glass would show as white on deactivate).
    if not FillSharpBackdrop(P, Rect(0, 0, W, CapH div 2)) then
      TyFillParentBg(Self, P, Rect(0, 0, W, CapH div 2), S);

    // The caption, with a band of the parent's ground breaking the top border behind it.
    PaintLegend(P, Point(0, 0), S, APPI, W);

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomGroupBox.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

end.
