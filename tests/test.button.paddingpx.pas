unit test.button.paddingpx;
{$mode objfpc}{$H+}

{ #331: a button at its preferred width draws its caption whole, at every scaling.

  The preferred width is the caption plus the padding, and the paint insets the content box
  by the padding. Both turn the same logical padding into device pixels, and when they do not
  do it the same way the content box comes out a pixel narrower than the caption it was sized
  for: at 175 % a 6 px padding is 10.5 px a side, and a sum rounded once (21) is not the two
  sides rounded each (22). A caption the renderer measures to the pixel is then ellipsised --
  the About dialog's "Support" read "Supp..." at 175 %. The same holds for the height floor
  (Constraints.MinHeight): one line plus the vertical padding, which the paint must take whole,
  and for the glyph slot and the colour swatch, which are sized from the content box.

  Asked at 120 and 168 PPI, with paddings of 6, 10 and 7 logical px: 6 and 10 are halves at
  both scalings, 7 rounds the other way at 168 (the sum one pixel MORE than the two sides). }

interface

uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Base, tyControls.Controller, tyControls.Painter,
  tyControls.Button, tyControls.GlyphButtons, tyControls.ColorButton;

type
  TPadProbeButton = class(TTyButton)
  protected
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); override;
  public
    Content: TRect;
    function PrefW: Integer;
    function NeedW(APPI: Integer): Integer;
    function NeedH(APPI: Integer): Integer;
    function Floor: Integer;
    procedure Shot(ACanvas: TCanvas; const R: TRect; APPI: Integer);
  end;

  TPadProbeGlyph = class(TTyGlyphButton)
  protected
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); override;
  public
    Content: TRect;
    function PrefW: Integer;
    function SlotW(APPI: Integer): Integer;
    function Floor: Integer;
    procedure Shot(ACanvas: TCanvas; const R: TRect; APPI: Integer);
  end;

  TPadProbeColor = class(TTyColorButton)
  protected
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); override;
  public
    Content: TRect;
    function PrefW: Integer;
    function TextW(APPI: Integer): Integer;
    procedure Shot(ACanvas: TCanvas; const R: TRect; APPI: Integer);
  end;

  TButtonPaddingPxTest = class(TTestCase)
  private
    FForm: TForm;
    FFont: string;
    FCtls: TList;
    function Theme(APadV, APadH: Integer): TTyStyleController;
    function NewButton(APad, APPI: Integer; const ACaption: string): TPadProbeButton;
    { The two pictures of the button, AWidth wide and 40 px wider, agree across the content
      box of the narrow one: what it drew there is what the roomy one drew. Only the content
      box: a glyph whose ink reaches past its advance ("y") loses that pixel to the clip at
      the box's edge whatever the padding, and that is not a cut caption. }
    function SameAsRoomy(AControl: TControl; AWidth, AHeight, APPI: Integer): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AtItsPreferredWidthTheContentBoxIsTheCaptionsWidth;
    procedure AtItsPreferredWidthTheCaptionIsDrawnWhole;
    procedure AtItsMinimumHeightTheContentBoxIsTheContentsHeight;
    procedure AnAutoGlyphSlotIsTheContentBoxItPaints;
    procedure AGlyphButtonAtItsPreferredWidthDrawsItsCaptionWhole;
    procedure AnIconOnlyButtonAtItsPreferredWidthHasTheRoomOfItsIcon;
    procedure AColourButtonAtItsPreferredWidthHasTheRoomOfItsCaption;
  end;

implementation

const
  CPPIs: array[0..1] of Integer = (120, 168);
  CPads: array[0..2] of Integer = (6, 10, 7);
  CCaptions: array[0..7] of string = ('Support', 'Overview', 'Website', 'Report an issue',
    'Details', 'Close', 'Cancel', 'Apply');

{ TPadProbeButton }

procedure TPadProbeButton.DrawContent(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
begin
  Content := AContentRect;
  inherited DrawContent(APainter, AContentRect, AStyle);
end;

function TPadProbeButton.PrefW: Integer;
var h: Integer;
begin
  Result := 0;
  h := 0;
  CalculatePreferredSize(Result, h, True);
end;

function TPadProbeButton.NeedW(APPI: Integer): Integer;
var h: Integer;
begin
  MeasureCaption(APPI, Result, h);
end;

function TPadProbeButton.NeedH(APPI: Integer): Integer;
begin
  Result := MeasureContentHeight(APPI);
end;

function TPadProbeButton.Floor: Integer;
begin
  DoUpdateSizeConstraints;   // at the font's PPI as it is now
  Result := Constraints.MinHeight;
end;

procedure TPadProbeButton.Shot(ACanvas: TCanvas; const R: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, R, APPI);
end;

{ TPadProbeGlyph }

procedure TPadProbeGlyph.DrawContent(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
begin
  Content := AContentRect;
  inherited DrawContent(APainter, AContentRect, AStyle);
end;

function TPadProbeGlyph.PrefW: Integer;
var h: Integer;
begin
  Result := 0;
  h := 0;
  CalculatePreferredSize(Result, h, True);
end;

function TPadProbeGlyph.SlotW(APPI: Integer): Integer;
begin
  Result := MeasureGlyphSlot(APPI, CurrentStyle);
end;

function TPadProbeGlyph.Floor: Integer;
begin
  DoUpdateSizeConstraints;
  Result := Constraints.MinHeight;
end;

procedure TPadProbeGlyph.Shot(ACanvas: TCanvas; const R: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, R, APPI);
end;

{ TPadProbeColor }

procedure TPadProbeColor.DrawContent(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
begin
  Content := AContentRect;
  inherited DrawContent(APainter, AContentRect, AStyle);
end;

function TPadProbeColor.PrefW: Integer;
var h: Integer;
begin
  Result := 0;
  h := 0;
  CalculatePreferredSize(Result, h, True);
end;

function TPadProbeColor.TextW(APPI: Integer): Integer;
begin
  Result := MeasureHexText(APPI, CurrentStyle);
end;

procedure TPadProbeColor.Shot(ACanvas: TCanvas; const R: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, R, APPI);
end;

{ TButtonPaddingPxTest }

procedure TButtonPaddingPxTest.SetUp;
begin
  { A real family: the renderer measures it to the pixel, which is what makes a missing pixel
    show. Pinned so the answer does not depend on what ran before. }
  FFont := TyFallbackFontName;
  TyFallbackFontName := 'Segoe UI';
  TyInvalidateTextMeasureCache;
  FCtls := TList.Create;
  FForm := TForm.CreateNew(nil);
  { The pictures come from RenderTo onto a bitmap, not from the window's paint, so the form's
    buffering plays no part; set anyway, so nothing here depends on the session type. }
  FForm.DoubleBuffered := False;
  FForm.SetBounds(-4000, -4000, 800, 400);
end;

procedure TButtonPaddingPxTest.TearDown;
var i: Integer;
begin
  FForm.Free;
  for i := 0 to FCtls.Count - 1 do TObject(FCtls[i]).Free;
  FCtls.Free;
  TyFallbackFontName := FFont;
  TyInvalidateTextMeasureCache;
end;

function TButtonPaddingPxTest.Theme(APadV, APadH: Integer): TTyStyleController;
begin
  Result := TTyStyleController.Create(nil);
  FCtls.Add(Result);
  Result.LoadThemeCss(Format(
    'TyButton { color: #000000; background: #FFFFFF; border-width: 0px;' +
    ' border-radius: 0px; font-size: 9px; padding: %dpx %dpx; }', [APadV, APadH]));
end;

function TButtonPaddingPxTest.NewButton(APad, APPI: Integer;
  const ACaption: string): TPadProbeButton;
begin
  Result := TPadProbeButton.Create(FForm);
  Result.Controller := Theme(APad, APad);
  Result.Alignment := taLeftJustify;
  Result.Caption := ACaption;
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 300, 80);
  { After the parent: a parent font would take the PPI back. }
  Result.Font.PixelsPerInch := APPI;
  AssertEquals('setup: the button is at the PPI asked', APPI, Result.Font.PixelsPerInch);
end;

function TButtonPaddingPxTest.SameAsRoomy(AControl: TControl; AWidth, AHeight,
  APPI: Integer): Boolean;
var
  shots: array[0..1] of TBGRABitmap;
  bmp: TBitmap;
  k, x, y, right: Integer;
begin
  Result := True;
  right := AWidth;
  for k := 0 to 1 do
  begin
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf32bit;
      bmp.SetSize(AWidth + 40, AHeight);
      bmp.Canvas.Brush.Color := clWhite;
      bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
      if AControl is TPadProbeButton then
      begin
        TPadProbeButton(AControl).Shot(bmp.Canvas, Rect(0, 0, AWidth + 40 * k, AHeight), APPI);
        if k = 0 then right := TPadProbeButton(AControl).Content.Right;
      end
      else
      begin
        TPadProbeGlyph(AControl).Shot(bmp.Canvas, Rect(0, 0, AWidth + 40 * k, AHeight), APPI);
        if k = 0 then right := TPadProbeGlyph(AControl).Content.Right;
      end;
      shots[k] := TBGRABitmap.Create(bmp);
    finally
      bmp.Free;
    end;
  end;
  try
    for y := 0 to AHeight - 1 do
      for x := 0 to right - 1 do
        if not (shots[0].GetPixel(x, y) = shots[1].GetPixel(x, y)) then Exit(False);
  finally
    shots[0].Free;
    shots[1].Free;
  end;
end;

{ What the measure sized the button for is the caption; what the paint hands DrawContent at
  that width must be exactly the caption's width -- not a pixel less (the caption is cut),
  not a pixel more (the button is wider than it needs). }
procedure TButtonPaddingPxTest.AtItsPreferredWidthTheContentBoxIsTheCaptionsWidth;
var
  p, d: Integer;
  b: TPadProbeButton;
  bmp: TBitmap;
  w: Integer;
begin
  for p := 0 to High(CPPIs) do
    for d := 0 to High(CPads) do
    begin
      b := NewButton(CPads[d], CPPIs[p], 'Support');
      w := b.PrefW;
      bmp := TBitmap.Create;
      try
        bmp.SetSize(w, 80);
        b.Shot(bmp.Canvas, Rect(0, 0, w, 80), CPPIs[p]);
      finally
        bmp.Free;
      end;
      AssertEquals(Format('padding %d px at %d PPI: the content box of a %d px button',
        [CPads[d], CPPIs[p], w]), b.NeedW(CPPIs[p]), b.Content.Right - b.Content.Left);
      b.Free;
    end;
end;

procedure TButtonPaddingPxTest.AtItsPreferredWidthTheCaptionIsDrawnWhole;
var
  p, d, c, w: Integer;
  b: TPadProbeButton;
  cut: TStringList;
begin
  cut := TStringList.Create;
  try
    for p := 0 to High(CPPIs) do
      for d := 0 to High(CPads) do
        for c := 0 to High(CCaptions) do
        begin
          b := NewButton(CPads[d], CPPIs[p], CCaptions[c]);
          w := b.PrefW;
          if not SameAsRoomy(b, w, b.Floor, CPPIs[p]) then
            cut.Add(Format('"%s", padding %d px at %d PPI, %d px wide',
              [CCaptions[c], CPads[d], CPPIs[p], w]));
          b.Free;
        end;
    AssertEquals('captions cut at their own preferred width:' + LineEnding + cut.Text,
      0, cut.Count);
  finally
    cut.Free;
  end;
end;

{ The height floor is one line plus the vertical padding: at that height the content box the
  paint hands DrawContent is the line's own height -- not a pixel lower (the line is clipped),
  not a pixel higher (the button is taller than it needs). }
procedure TButtonPaddingPxTest.AtItsMinimumHeightTheContentBoxIsTheContentsHeight;
var
  p, d, h: Integer;
  b: TPadProbeButton;
  bmp: TBitmap;
begin
  for p := 0 to High(CPPIs) do
    for d := 0 to High(CPads) do
    begin
      b := NewButton(CPads[d], CPPIs[p], 'Support');
      h := b.Floor;
      bmp := TBitmap.Create;
      try
        bmp.SetSize(200, h);
        b.Shot(bmp.Canvas, Rect(0, 0, 200, h), CPPIs[p]);
      finally
        bmp.Free;
      end;
      AssertEquals(Format('padding %d px at %d PPI: the content box at the floor (%d)',
        [CPads[d], CPPIs[p], h]), b.NeedH(CPPIs[p]), b.Content.Bottom - b.Content.Top);
      b.Free;
    end;
end;

{ An auto-sized glyph (GlyphSize 0) is as tall as the content box the paint hands DrawContent,
  and the preferred width is measured from that same square: the measure has to take the box
  as the paint insets it, at every height. }
procedure TButtonPaddingPxTest.AnAutoGlyphSlotIsTheContentBoxItPaints;
var
  p, d, k: Integer;
  g: TPadProbeGlyph;
  bmp: TBitmap;
begin
  for p := 0 to High(CPPIs) do
    for d := 0 to High(CPads) do
    begin
      g := TPadProbeGlyph.Create(FForm);
      try
        g.Controller := Theme(CPads[d], CPads[d]);
        g.GlyphKind := tgCheck;
        g.GlyphSize := 0;
        g.Caption := 'Support';
        g.Parent := FForm;
        g.Font.PixelsPerInch := CPPIs[p];
        bmp := TBitmap.Create;
        try
          for k := 0 to 3 do
          begin
            g.SetBounds(0, 0, 300, 60 + k);
            bmp.SetSize(g.ClientWidth, g.ClientHeight);
            g.Shot(bmp.Canvas, Rect(0, 0, g.ClientWidth, g.ClientHeight), CPPIs[p]);
            AssertEquals(Format('padding %d px at %d PPI, a box %d high',
              [CPads[d], CPPIs[p], g.ClientHeight]),
              g.Content.Bottom - g.Content.Top, g.SlotW(CPPIs[p]));
          end;
        finally
          bmp.Free;
        end;
      finally
        g.Free;
      end;
    end;
end;

{ Icon-only, the glyph and the padding are the whole preferred width: the content box the
  paint leaves at that width is the glyph's slot, not a pixel narrower (a smaller icon). }
procedure TButtonPaddingPxTest.AnIconOnlyButtonAtItsPreferredWidthHasTheRoomOfItsIcon;
var
  p, d, w: Integer;
  g: TPadProbeGlyph;
  bmp: TBitmap;
begin
  for p := 0 to High(CPPIs) do
    for d := 0 to High(CPads) do
    begin
      g := TPadProbeGlyph.Create(FForm);
      try
        g.Controller := Theme(CPads[d], CPads[d]);
        g.GlyphKind := tgCheck;
        g.GlyphSize := 16;
        g.ShowCaption := False;
        g.Caption := 'Support';
        g.Parent := FForm;
        g.SetBounds(0, 0, 300, 80);
        g.Font.PixelsPerInch := CPPIs[p];
        w := g.PrefW;
        bmp := TBitmap.Create;
        try
          bmp.SetSize(w, g.Height);
          g.Shot(bmp.Canvas, Rect(0, 0, w, g.Height), CPPIs[p]);
        finally
          bmp.Free;
        end;
        AssertEquals(Format('padding %d px at %d PPI: the content box of a %d px icon button',
          [CPads[d], CPPIs[p], w]), g.SlotW(CPPIs[p]), g.Content.Right - g.Content.Left);
      finally
        g.Free;
      end;
    end;
end;

procedure TButtonPaddingPxTest.AGlyphButtonAtItsPreferredWidthDrawsItsCaptionWhole;
var
  p, d, c, w: Integer;
  g: TPadProbeGlyph;
  cut: TStringList;
begin
  cut := TStringList.Create;
  try
    for p := 0 to High(CPPIs) do
      for d := 0 to High(CPads) do
        for c := 0 to High(CCaptions) do
        begin
          g := TPadProbeGlyph.Create(FForm);
          try
            g.Controller := Theme(CPads[d], CPads[d]);
            g.Alignment := taLeftJustify;
            g.GlyphKind := tgCheck;
            g.GlyphSize := 16;   // the slot is not taken from the box: the box is the same
            g.GlyphColor := TyRGB(255, 0, 0);
            g.Caption := CCaptions[c];
            g.Parent := FForm;
            g.SetBounds(0, 0, 300, 80);
            g.Font.PixelsPerInch := CPPIs[p];
            AssertEquals('setup: the button is at the PPI asked', CPPIs[p], g.Font.PixelsPerInch);
            g.Height := g.Floor;
            w := g.PrefW;
            if not SameAsRoomy(g, w, g.Height, CPPIs[p]) then
              cut.Add(Format('"%s", padding %d px at %d PPI, %d px wide',
                [CCaptions[c], CPads[d], CPPIs[p], w]));
          finally
            g.Free;
          end;
        end;
    AssertEquals('glyph button captions cut at their own preferred width:' + LineEnding +
      cut.Text, 0, cut.Count);
  finally
    cut.Free;
  end;
end;

{ The colour button is a square swatch as tall as the content box, a gap, and its caption. At
  its preferred width the strip beside the swatch is the caption's width. With the vertical and
  the horizontal padding alike, a sum rounded once is off by the same pixel both ways and the two
  cancel; they do not when the two differ: 7 px above and below and 10 px a side at 168 PPI left
  the caption two pixels short. }
procedure TButtonPaddingPxTest.AColourButtonAtItsPreferredWidthHasTheRoomOfItsCaption;
const
  CPadPairs: array[0..3, 0..1] of Integer = ((7, 10), (10, 7), (6, 7), (7, 6));
var
  p, d, w, gap: Integer;
  cb: TPadProbeColor;
  bmp: TBitmap;
begin
  for p := 0 to High(CPPIs) do
    for d := 0 to High(CPadPairs) do
    begin
      cb := TPadProbeColor.Create(FForm);
      try
        cb.Controller := Theme(CPadPairs[d, 0], CPadPairs[d, 1]);
        cb.Caption := 'Support';
        cb.Parent := FForm;
        cb.SetBounds(0, 0, 300, 60);
        cb.Font.PixelsPerInch := CPPIs[p];
        w := cb.PrefW;
        bmp := TBitmap.Create;
        try
          bmp.SetSize(w, cb.ClientHeight);
          cb.Shot(bmp.Canvas, Rect(0, 0, w, cb.ClientHeight), CPPIs[p]);
        finally
          bmp.Free;
        end;
        gap := MulDiv(TyColorButtonSwatchGap, CPPIs[p], 96);
        AssertEquals(Format('padding %d px / %d px at %d PPI: the caption''s strip of a %d px colour button',
          [CPadPairs[d, 0], CPadPairs[d, 1], CPPIs[p], w]), cb.TextW(CPPIs[p]),
          (cb.Content.Right - cb.Content.Left) - (cb.Content.Bottom - cb.Content.Top) - gap);
      finally
        cb.Free;
      end;
    end;
end;

initialization
  RegisterTest(TButtonPaddingPxTest);
end.
