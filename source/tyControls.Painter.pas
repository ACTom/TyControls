unit tyControls.Painter;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, Controls, Graphics, LCLType, LazUTF8, BGRABitmap, BGRABitmapTypes,
  BGRAGradientScanner, BGRACanvas2D, BGRATextBidi,
  FPReadJPEG, FPReadPNG, FPReadBMP,  // register FPImage readers so url() jpg/png/bmp load
  tyControls.Types;

type
  TTyGlyphKind = (tgClose, tgMinimize, tgMaximize, tgRestore, tgCheck, tgCheckIndeterminate,
    tgRadioDot, tgChevronDown, tgChevronRight,
    // tgChevronLeft is tgChevronRight's MIRROR PARTNER and exists for one reason: a
    // right-to-left control that has already moved its collapsed-node chevron to the other
    // end still has to turn the STROKE round, and a direction the glyph set cannot name is a
    // direction no caller can ask for. Not every directional glyph needs a partner -- an
    // arrow at each end of a scroll-bar track reflects onto itself, which is why
    // TTyScrollBar deliberately keeps its pair (tyControls.ScrollBar.pas:617).
    tgChevronLeft,
    tgArrowUp, tgArrowDown, tgArrowLeft, tgArrowRight,
    { FILLED triangles -- the shape Windows itself uses for the STEP role. Rendering the live
      uxtheme parts on a Win10 box: SPIN/SPNP_UP is a solid 5x3 triangle with no antialiasing,
      identical in normal/hot/pressed, and the native tab control's scrollers are the same part
      (it spawns an UPDOWN). The drop-down button is deliberately NOT this shape -- CP_DROPDOWN-
      BUTTON is an antialiased hollow chevron -- so the two idioms are split by ROLE, not by
      taste: triangle to step a value or scroll a strip, chevron to disclose something.
      Before these existed the enum had no filled triangle at all, so the four controls that
      wanted one hand-rolled a path with four different sets of coefficients, and the six that
      wanted a spinner drew tgArrow* (a shaft with an open head) instead. AThicknessLogical is
      meaningless here and ignored; a filled shape has no stroke. }
    tgTriangleUp, tgTriangleDown, tgTriangleLeft, tgTriangleRight,
    tgDialogLauncher,
    // Semantic status marks (TTyAlert / TTyNotification). Drawn in ONE ink like every glyph
    // here, so they are outlines (ring + mark), not AntD's filled discs — a filled disc needs
    // two colours and would not tint with the caller's single AColor.
    tgInfo, tgSuccess, tgWarning, tgError,
    // The fourth chevron. Appended rather than placed beside its siblings so every existing
    // ordinal stays where it was; a GlyphKind in an .lfm streams by name either way. The
    // ribbon's collapse button points up while the ribbon is open, and without this kind it
    // drew a shafted arrow instead.
    tgChevronUp,
    // No glyph (#129). Appended for the same reason as tgChevronUp. It is what a glyph button
    // starts at, and choosing it in the designer takes a GlyphKind off again -- before it there
    // was no value that meant "none", so once set, a GlyphKind could only go by editing the .lfm.
    tgNone);

  { Which side of a body a speech-balloon pointer leaves from. Named for the BODY's edge, so
    tpsTop means the wedge stands above the body -- which is what a balloon ANCHORED BELOW its
    target looks like. }
  TTyPointerSide = (tpsTop, tpsBottom, tpsLeft, tpsRight);

  { How many device pixels one unit of a canvas covers -- see TyCanvasDeviceScale below. }
  TTyCanvasScale = record
    Scale: Integer;        // device pixels per canvas unit, 1..4
    DeviceUnits: Boolean;  // the canvas's own coordinates are device pixels (an S-times cache)
  end;

  TTyPainter = class
  private
    FBmp: TBGRABitmap;
    FCanvas: TCanvas;
    FRect: TRect;
    FPPI: Integer;
    FOwnsBmp: Boolean;
    FGround: TBGRABitmap;       { what the canvas held under the layer, this frame: PrepareTextGround }
    FGroundTried: Boolean;
    FRightToLeft: Boolean;
    { #83: the layer holds FScale device pixels per layout pixel. FLayoutPPI is the PPI callers
      paint at; FPPI is the PPI the drawing code scales by, which is the layout PPI except
      inside a raster scope (RasterEnter), where it is FLayoutPPI * FScale. FDeviceUnits: the
      canvas counts device pixels, so EndPaint lands the layer 1:1 instead of stretching it. }
    FScale: Integer;
    FDeviceUnits: Boolean;
    FLayoutPPI: Integer;
    FRasterDepth: Integer;
    { A caller's surface (BeginPaintOn) at S > 1: its Canvas2D transforms from before the
      preset, which EndPaint puts back. }
    FKeptC2D: Boolean;
    FKeptMatrix, FKeptStrokeMatrix: TAffineMatrix;
    function GetRasterPPI: Integer;
    { The canvas2D of a scaled layer works in layout pixels: BeginPaint presets scale(S, S). }
    procedure PresetCanvas2D;
    { Draw ABmp (layer-sized) onto the canvas at the device scale: into the layout rect, or 1:1 at
      S times its position when the canvas counts device pixels. }
    procedure BlitScaled(ABmp: TBGRABitmap; AOpaque: Boolean);
    { THE RASTER SCOPE. A drawing method enters it first and leaves it last. The OUTERMOST entry
      of a scaled painter switches FPPI to the raster PPI and returns True: the method then maps
      its own geometry (rects, points, device lengths) with Dev, and every Scale inside it --
      and inside the painter methods it calls -- comes out in raster pixels. Nested entries
      return False, so a method that calls another never maps twice. At S = 1 it never maps. }
    function RasterEnter: Boolean;
    procedure RasterLeave;
    { The bodies of the drawing methods that map their rect in the raster scope: the public
      method of the same name enters the scope and calls these with the mapped rect. }
    procedure FillBackgroundAt(const ARect: TRect; const AFill: TTyFill; const ACorners: TTyCorners;
      ABehindBorder: Boolean = False);
    procedure StrokeBorderAt(const ARect: TRect; const ACorners: TTyCorners; AWidthLogical: Integer; AColor: TTyColor);
    procedure DrawEdgeAt(const ARect: TRect; AWidthLogical: Integer; ATLColor, ABRColor: TTyColor);
    procedure DropShadowAt(const ARect: TRect; ARadiusLogical: Integer; AColor: TTyColor; ABlurLogical: Integer; const AOffsetLogical: TPoint);
    procedure DrawGlyphAt(const ARect: TRect; AGlyph: TTyGlyphKind; AColor: TTyColor; AThicknessLogical: Integer; APadLogical: Integer);
    procedure DrawDropChevronAt(const AZoneRect: TRect; AColor: TTyColor; ASizeLogical: Integer);
    procedure DrawChevronAt(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer);
    procedure DrawNavArrowAt(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer);
    procedure FillCornerGapsAt(const ARect: TRect; const ACorners: TTyCorners; AColor: TTyColor);
    function CornerRadiusAt(const ARect: TRect; const ACorners: TTyCorners; out AOptions: TRoundRectangleOptions): Integer;
    procedure EraseRectAt(const ARect: TRect);
    procedure DrawRuleAt(const ARect: TRect; const AColor: TBGRAPixel);
    procedure FillPointerShapeAt(const ABody: TRect; const ACorners: TTyCorners;
      ASide: TTyPointerSide; ATipPos, AHalfBase, AHeight: Integer;
      AFillColor, ABorderColor: TTyColor; ABorderWidthLogical: Integer);
    procedure NineSliceAt(const ARect: TRect; const AImagePath: string; const AInsets: TRect; ATile: Boolean);
    procedure DrawImageFillAt(const ARect: TRect; const AImagePath: string; AMode: TTyImageMode; ABlurLogical: Integer);
    procedure FillImageSliceAt(const ARect: TRect; ASrc: TBGRABitmap; const ASrcOffset: TPoint);
    procedure FillGlassAt(const ARect: TRect; AGlass: TBGRABitmap; const ASrcOffset: TPoint; const ATint: TTyColor; const ACorners: TTyCorners);
    procedure DrawGlyphBitmapAt(const ARect: TRect; ABmp: TBGRABitmap);
    procedure DrawTextAt(const ARect: TRect; const AText, AFontName: string; AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout; AEllipsis: Boolean; AMnemonicPos: Integer; ASmallCrisp: Boolean; AMultiLine: Boolean; ALineHeightLogical: Integer);
    procedure GradientEndpoints(const ARect: TRect; AAngleDeg: Single; out P1, P2: TPointF);
    procedure BlitRegion(ASrc: TBGRABitmap; const ASrcR, ADstR: TRect; ATile: Boolean = False);
    {$IF defined(LINUX) or defined(DARWIN)}
    procedure DrawTextSupersampled(const ARect: TRect; const AText, AFontName: string;
      AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout);
    {$ENDIF}
    { ONE line of text, drawn exactly as DrawText always drew: ellipsis fitting, mnemonic
      underline, SingleLine + Clipping. The public DrawText is now only the dispatcher that
      decides how many of these to draw, so the single-line path is literally the same code
      it was before multi-line existed (and the pixel goldens with it). }
    procedure DrawTextLine(const ARect: TRect; const AText, AFontName: string;
      AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment;
      AVAlign: TTextLayout; AEllipsis: Boolean; AMnemonicPos: Integer; ASmallCrisp: Boolean);
    { ONE line of text that carries right-to-left script, laid out through BGRA's
      TBidiTextLayout instead of through a single TextRect.

      WHY a second path rather than a flag on the first: a bare TextRect is always laid out
      with an IMPLICIT LEFT-TO-RIGHT paragraph base. Inside that call the widgetset's own
      engine does reorder the runs and shape the Arabic -- that part was never broken -- but
      it never asks whose paragraph this is. So "<arabic phrase> Acme" came out with the two
      halves swapped: the Arabic on the left, where a native reader expects the Latin tail.
      TBidiTextLayout resolves the base direction from the first strong character (fbmAuto),
      splits the line into same-level parts and places them itself, which also stops the
      answer depending on which widgetset is underneath.

      The font must already be configured on FBmp: the layout borrows FBmp.FontRenderer.

      LIMIT worth knowing: this is called once per LINE, so a caption that has already been
      wrapped (TyWrapTextCJK, which breaks on spaces and on CJK codepoints and therefore
      wraps Arabic correctly) resolves its base direction PER LINE. UAX #9 says a wrapped
      line should inherit the PARAGRAPH's base direction, so a wrapped right-to-left
      paragraph whose second line happens to begin with a Latin word gets a left-to-right
      base for that line alone. Fixing it means carrying the paragraph's direction down from
      the wrapper, which is a change to every wrapping caller, not to this function.

      AMnemonicPos is a 1-based BYTE offset into AText, 0 for none. }
    procedure DrawTextLineBidi(const ARect: TRect; const AText: string; AColor: TTyColor;
      AHAlign: TAlignment; AVAlign: TTextLayout; AMnemonicPos: Integer);
    { Build ONE line's bidi layout, already anchored in ARect by AHAlign/AVAlign. Shared by
      the drawing path and the caret queries, so a caret can never disagree with the glyph it
      is pointing at. The font must already be configured on FBmp. Caller frees; nil when
      there is nothing to lay out. }
    function BuildLineLayout(const ARect: TRect; const AText: string;
      AHAlign: TAlignment; AVAlign: TTextLayout): TBidiTextLayout;
    { The device-px height of one line box: the theme's --line-height (passed in as logical
      px by the caller, who owns the controller) when set, else the font's own line box.
      Assumes the font is already configured on FBmp. }
    function LineBoxHeight(ALineHeightLogical: Integer): Integer;
  public
    Opacity: Single;
    OpacityBase: TTyColor;   // when Opacity<1, dim TOWARD this opaque colour (0 = old alpha-reduce)
    { ARightToLeft arms this frame's MIRRORING. It says one thing only: the alignments the
      caller is about to pass are LOGICAL -- taLeftJustify means "the reading start", not
      "the left edge" -- so the painter resolves each of them to a physical side through
      LCL's BidiFlipAlignment. The control gets it from TControl.IsRightToLeft
      (controls.pp:1833, = BiDiMode <> bdLeftToRight), which is public and works from code
      even though nothing publishes BiDiMode yet.

      Deliberately a PARAMETER with a False default rather than something read off the
      control, and that is the whole safety property of this batch. Flipping every caller at
      once was the tempting design (plans/2026-08-04-rtl-mirroring-scope.md §2.1 counted 146
      DrawText sites behind this one function), but it is wrong for any caller that has
      already sliced its content rect into a SLOT and pre-positioned the text inside it:
      TTyEdit hands DrawText a taLeftJustify over Rect(ContentRect.Left + AlignOffset, ...)
      (tyControls.Edit.pas:1928) and keeps its caret and selection band on that same offset.
      Flip that alignment without moving the slot and the glyphs jump to the far edge while
      the caret stays put -- paint and hit test disagreeing, which is the exact defect this
      codebase keeps digging out. So a control opts in only once its GEOMETRY mirrors too,
      and `grep -n "BeginPaint(.*IsRightToLeft"` is the honest list of which ones do. }
    procedure BeginPaint(ACanvas: TCanvas; const ARect: TRect; APPI: Integer;
      ARightToLeft: Boolean = False);
    { 画到**调用方提供**的位图上,EndPaint 只 blit 不释放,也不预先清空。
      给需要跨帧复用表面的调用方用(网格的滚动脏区重绘)。 }
    procedure BeginPaintOn(ACanvas: TCanvas; const ARect: TRect; APPI: Integer;
      ABmp: TBGRABitmap; ARightToLeft: Boolean = False);
    { BeginPaint at a device scale the caller already knows -- a painter with no canvas that
      still has to draw for one (TTyForm's glass backdrop). BeginPaint asks TyCanvasDeviceScale. }
    procedure BeginPaintScaled(ACanvas: TCanvas; const ARect: TRect; APPI: Integer;
      const AScale: TTyCanvasScale; ARightToLeft: Boolean = False);
    { Device pixels per layout pixel in this frame (1 outside BeginPaint and off a Retina canvas). }
    property DeviceScale: Integer read FScale;
    { The PPI the layer is drawn at: PPI * DeviceScale. Code that configures a font or renders an
      icon for Bitmap directly uses this, not PPI. }
    property RasterPPI: Integer read GetRasterPPI;
    { Layout pixels to the layer's raster pixels, for code that draws on Bitmap directly with
      anything but its Canvas2D. }
    function Dev(AValue: Integer): Integer; overload;
    function Dev(const ARect: TRect): TRect; overload;
    function Dev(const APoint: TPoint): TPoint; overload;
    { Which way this frame reads. Exposed because a DrawContent override receives the
      painter but not the control (TTyGlyphButtonBase.DrawContent), and asking the painter
      guarantees the slot it lays out agrees with the direction the text was armed with. }
    property RightToLeft: Boolean read FRightToLeft;
    procedure EndPaint;
    function Scale(ALogical: Integer): Integer;
    function Unscale(ADevice: Integer): Integer;
    function MeasureText(const AText, AFontName: string; AFontSizeLogical, AWeight: Integer): TSize;
    { Fills exactly the pixels of ARect, its corners rounded. ABehindBorder: a border is about to be
      stroked on the same rect, so the fill stops half a pixel in, under the middle of that border:
      at a rounded corner a fill reaching the border's outer edge would show through the border's
      antialiased pixels, as a light fringe on a dark parent. }
    procedure FillBackground(const ARect: TRect; const AFill: TTyFill; ARadiusLogical: Integer;
      ABehindBorder: Boolean = False); overload;
    procedure FillBackground(const ARect: TRect; const AFill: TTyFill; const ACorners: TTyCorners;
      ABehindBorder: Boolean = False); overload;
    procedure StrokeBorder(const ARect: TRect; ARadiusLogical, AWidthLogical: Integer; AColor: TTyColor); overload;
    procedure StrokeBorder(const ARect: TRect; const ACorners: TTyCorners; AWidthLogical: Integer; AColor: TTyColor); overload;
    { A rounded body that carries a triangular POINTER out of one of its sides, filled and
      stroked as ONE closed path.

      WHY this exists rather than a rect plus a triangle: drawn as two shapes, the body's own
      border runs straight across the pointer's base, so the wedge reads as a separate sliver
      stuck onto a closed box -- the seam TTyBalloonHint and TTyPopover both documented as a
      known cosmetic. One path has no interior edge to stroke, and the pointer's two slanted
      sides get the border they were missing.

      ABody      the body, DEVICE px. The pointer stands OUTSIDE this rect.
      ACorners   the body's corner radii, LOGICAL px (scaled here, as StrokeBorder does).
      ATipPos    the apex ALONG the pointer's side, device px: x for tpsTop/tpsBottom, y for
                 tpsLeft/tpsRight.
      AHalfBase  half the pointer's base; AHeight how far the apex stands off the body edge.
      ABorderWidthLogical <= 0 (or a fully transparent colour) fills only.

      Fill and stroke are built from DIFFERENT rects, matching the rest of the painter: the
      stroke rides an inset centreline (Left+w/2 .. Right-w/2: a canvas path's coordinates are
      pixel corners) so it covers the same pixels as StrokeBorder and a bordered balloon lines
      up with every other bordered control; the fill stops half a pixel in under it, as
      FillBackground's ABehindBorder does. The pointer is TRANSLATED with the inset, never
      rescaled, so its slope is identical in both passes. }
    procedure FillPointerShape(const ABody: TRect; const ACorners: TTyCorners;
      ASide: TTyPointerSide; ATipPos, AHalfBase, AHeight: Integer;
      AFillColor, ABorderColor: TTyColor; ABorderWidthLogical: Integer);
    { v3/B2: a crisp, square, two-tone 3D bevel. The top+left edges get ATLColor and the
      bottom+right get ABRColor (light/dark for outset; swapped for inset). Corners: the
      light L-shape wins the shared corners. AWidthLogical is the (logical-px) edge width. }
    procedure DrawEdge(const ARect: TRect; AWidthLogical: Integer; ATLColor, ABRColor: TTyColor);
    { v3/C5: blit a pre-rendered glyph bitmap centered in ARect (used for icon-font glyph
      overrides; a nil/empty bitmap draws nothing). ABmp is in RASTER pixels: render it at
      Dev(size) so it stays sharp on a scaled layer (#83); it is placed 1:1. }
    procedure DrawGlyphBitmap(const ARect: TRect; ABmp: TBGRABitmap);
    procedure DropShadow(const ARect: TRect; ARadiusLogical: Integer; AColor: TTyColor; ABlurLogical: Integer; const AOffsetLogical: TPoint);
    { AMultiLine (default False = every existing caller, byte-identical) opts into honouring
      the line breaks the AUTHOR wrote into the caption: without it the text path forced
      SingleLine, so Caption := '你好'#13#10'世界' drew as one run on every control in the
      library. The block is laid out line by line — each line box ALineHeightLogical tall
      (logical px, 0 = the font's own line box) — and the WHOLE block is then anchored by
      AVAlign, the way a paragraph moves as one thing rather than each line centering itself.
      A caption with no break in it falls through to the single-line path unchanged, so
      turning the flag on costs nothing until there IS a break.
      AMnemonicPos is honoured on that single-line fall-through only: the index counts into
      the whole caption, and mapping it onto a line is the caller's knowledge, not ours. }
    procedure DrawText(const ARect: TRect; const AText, AFontName: string; AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout; AEllipsis: Boolean; AMnemonicPos: Integer = 0; ASmallCrisp: Boolean = False; AMultiLine: Boolean = False; ALineHeightLogical: Integer = 0);
    { --- Where a character IS, once bidirectional reordering has moved it ---------------

      These two answer, for the SAME rectangle and font DrawText would use, the two questions
      a text-editing control has to answer: "where do I put the caret for codepoint N" and
      "which codepoint did the user click on". They are exposed because the answer stops
      being derivable from a prefix sum the moment the text is bidirectional: TTyEdit builds
      cumulative codepoint widths in STRING order (MeasureCodepointWidths), which is exactly
      right for Latin and CJK and simply untrue for Arabic or Hebrew, where the caret between
      two logically adjacent codepoints can be at two different places on screen.

      NOTHING IN THIS LIBRARY CALLS THEM YET. TTyEdit still walks its own prefix sum, so an
      Arabic string in an edit now DRAWS correctly and still SELECTS in logical order --
      caret and click-to-position land on the wrong glyph. Wiring the edits up is a separate
      job; this is the seam it needs, put here rather than in a control so that the caret and
      the glyphs are computed by one piece of code.

      Cost: each call builds and lays out a TBidiTextLayout, so they are per-click / per-key
      operations, not per-frame ones. Ask TyTextHasRTL first and keep the cheap prefix sum
      when it says no.

      ACharIndex is a 0-based CODEPOINT index (not a byte offset), 0..codepoint count. }
    function TextCaretX(const ARect: TRect; const AText, AFontName: string;
      AFontSizeLogical, AWeight: Integer; AHAlign: TAlignment; ACharIndex: Integer): Integer;
    { The 0-based codepoint index a click at device-x AX selects. Rounds to the nearer
      character boundary, which is what a text cursor does. }
    function TextCharIndexAtX(const ARect: TRect; const AText, AFontName: string;
      AFontSizeLogical, AWeight: Integer; AHAlign: TAlignment; AX: Integer): Integer;
    procedure DrawGlyph(const ARect: TRect; AGlyph: TTyGlyphKind; AColor: TTyColor; AThicknessLogical: Integer; APadLogical: Integer = 4);
    { A FIXED-SIZE dropdown chevron (a shallow wide "v"), centered in AZoneRect and NOT
      stretched to the zone height — so a tall combo/button keeps a small clean chevron
      instead of a big ugly V. ASizeLogical is the chevron width (height 0.5x). The same mark
      DrawChevron draws pointing down. }
    procedure DrawDropChevron(const AZoneRect: TRect; AColor: TTyColor; ASizeLogical: Integer = TyDropChevronSize);
    { THE disclosure chevron: a drop field's V, a tree node's >, a submenu's >, an expander's V
      or ^ (AKind = tgChevronDown / Right / Left / Up; anything else draws Down). It has a FIXED
      size, centred in AZoneRect, so every caller draws one mark whatever its slot -- the slot
      decides where the mark goes, never how big it is. ASizeLogical is the long side of the
      centre line; the arms meet at 90 degrees, the stroke is 5/28 of the size (1.25 at 7, the
      weight BGRA's linear-light blending needs to match a 1px chevron drawn by Direct2D), and
      the ends and the join are round, as all three desktop platforms draw them. The apex lands
      on a whole device pixel, so the 45-degree arms cross a pixel centre on every row instead
      of smearing over two half-covered pixels. }
    procedure DrawChevron(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer = TyDropChevronSize);
    { THE navigation arrow (#264): Back, Forward, Up -- AKind = tgArrowLeft / Right / Up / Down
      (anything else draws Left). Like the chevron it has a FIXED size, centred in AZoneRect: the
      zone says where the arrow goes, never how big it is. ASizeLogical is the length of the
      shaft; the head goes 5/12 of that back and as far out on each side, so its arms meet at
      90 degrees as the chevron's do; the stroke is an eighth of the length (1.5 at 12), with
      round ends and a round join. The tip and the axis land on whole device pixels.
      DrawGlyph's tgArrow* is another arrow: it fills the box it is given, with a head wider
      than it is deep, and belongs to the callers that size the box themselves. }
    procedure DrawNavArrow(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer = TyNavArrowSize);
    procedure NineSlice(const ARect: TRect; const AImagePath: string; const AInsets: TRect; ATile: Boolean = False);
    procedure DrawImageFill(const ARect: TRect; const AImagePath: string; AMode: TTyImageMode; ABlurLogical: Integer);
    procedure FillImageSlice(const ARect: TRect; ASrc: TBGRABitmap; const ASrcOffset: TPoint);
    procedure FillGlass(const ARect: TRect; AGlass: TBGRABitmap; const ASrcOffset: TPoint; const ATint: TTyColor; const ACorners: TTyCorners);
    { Paint AColor into the area OUTSIDE the rounded rectangle (the 4 corner gaps).
      Used to re-establish a clean parent background in a windowed control's corners
      after a drop shadow bled into them. No-op when there are no rounded corners. }
    procedure FillCornerGaps(const ARect: TRect; const ACorners: TTyCorners; AColor: TTyColor);
    { #394. FillCornerGaps with a picture: AGround, a CopyPixels of ARect, in the corner gaps instead
      of one colour, so what lies under a windowed control shows there. No-op when AGround is not
      ARect's size at the raster scale, or the rect has no rounded corner. }
    procedure FillCornerGapsFrom(const ARect: TRect; const ACorners: TTyCorners; AGround: TBGRABitmap);
    { #394. The pixels under ARect (layout px) as they are now, at the raster scale: a copy the
      caller frees, nil when there is nothing to copy. PutPixels puts such a copy back where it was
      taken, replacing what is there. For a step that paints a ground only to take part of it. }
    function CopyPixels(const ARect: TRect): TBGRABitmap;
    procedure PutPixels(const ARect: TRect; ABmp: TBGRABitmap);
    { #394. ALayer -- layout px, ARect's size, with alpha -- blended over ARect; stretched to the
      raster scale on a scaled layer. }
    procedure DrawLayer(const ARect: TRect; ALayer: TBGRABitmap);
    { For a control whose content runs to its edges and so over its own frame. KeepCornerGround
      copies what lies under the frame's rounded corners, before the frame is painted (nil for a
      square one); LayCornerGround lays that back outside the arc once the content is done, which
      is the clip a rounded frame would have given the content. ABehindBorder: a border goes over
      next, and the arc is the one FillBackground's ABehindBorder fills to. }
    function KeepCornerGround(const ARect: TRect; const ACorners: TTyCorners): TBGRABitmap;
    procedure LayCornerGround(const ARect: TRect; const ACorners: TTyCorners; AGround: TBGRABitmap;
      ABehindBorder: Boolean);
    procedure EraseRect(const ARect: TRect);
    { Bitmap.DrawLine(AX1, AY1, AX2, AY2, AColor, False) for a horizontal or vertical run, in
      layout pixels: the same pixels -- from the first point up to, not including, the second --
      one LAYOUT pixel wide at any device scale. Bitmap.DrawLine is one DEVICE pixel wide: half
      the weight on a 2x layer (#83). A slanted run is Bitmap.DrawLine itself, ends mapped. }
    procedure DrawRule(AX1, AY1, AX2, AY2: Integer; const AColor: TBGRAPixel);
    { The layer, DeviceScale times the layout size (#83). Two conventions on it:
      - Bitmap.Canvas2D takes LAYOUT pixels: BeginPaint presets scale(S) and strokeScale(S).
      - Everything else on it (FillRect, PutImage, ClipRect, DrawLine, TextRect, ...) takes
        RASTER pixels: map with Dev(), give fonts RasterPPI, draw 1-px rules with DrawRule.
      At S = 1 the two are the same and nothing needs mapping. }
    property Bitmap: TBGRABitmap read FBmp;
    { #200. Text is about to be drawn in ARect (layer pixels) on what may be a transparent part of
      the layer, where the renderer can only lay down one grey: it does not know the colour the
      pixel ends up. What ends up there is the layer over the canvas, so that colour is on the
      canvas already. Read it now, lay the layer over it in ARect, and the words go down in their
      subpixels on the very pixels EndPaint would have made. DrawText calls this itself; code
      that draws words straight on a part of Bitmap it has not filled calls it first. Only a
      control's own canvas in a paint is read: a bitmap handed to RenderTo is a picture being
      made. Does nothing where the text would gain nothing or the canvas cannot be trusted: off
      Win32 (a platform's cost stays on it), with ClearType off, on a dimmed layer, on a surface
      that outlives the frame, on a DC that holds a 32-bit DIB. }
    procedure PrepareTextGround(const ARect: TRect);
    { 五角星:10 个内外交替的顶点,第一个顶点在正上方。只描路径、不填不描边 ——
      填法交给调用方(整颗填 / 只描边 / 裁一半做半星)。
      **抽出来是为了让评分控件与网格的星级单元格用同一份几何** ——
      两边各画一套的话,同一个值在两处会长得不一样。 }
    procedure StarPath(ACx, ACy, AOuter, AInner: Double);
    { 在 ARect 内画一颗星:AFilled 为真则实心填 AColor,否则只用 AColor 描边。 }
    procedure DrawStar(const ARect: TRect; AColor: TTyColor; AFilled: Boolean);
    { 本次绘制的 PPI。调用方要自己往别的位图上排文字时(网格的单元格文本缓存)
      必须用同一个 PPI 配字体,否则缓存出来的字号与直接画的不一致。 }
    property PPI: Integer read FLayoutPPI;
    constructor Create;
  end;

{ ===== The device scale (#83) ================================================

  On a Retina Mac one LCL pixel is one POINT and covers two device pixels. LCL-Cocoa says how
  many through TControl.GetCanvasScaleFactor (there since Lazarus 3.0; every other widgetset
  answers 1). A painter that draws its layer at the size of the control's bounds in points
  gets stretched by the system and comes out blurred, so the painter asks how many device
  pixels a canvas unit covers and draws its layer that many times larger. }
var
  { False puts every painter back at one times, as before #83: the way back for code that draws
    on TTyPainter.Bitmap in layout coordinates and has not been taught the device scale. }
  TyDeviceScaleRendering: Boolean = True;

{ A widgetset's scale factor as a whole number of device pixels per unit: rounded, at least 1,
  at most 4. Only whole factors are drawn at (macOS has 1 and 2); NaN and <= 0 read as 1. }
function TyDeviceScaleOf(AFactor: Double): Integer;
{ How many device pixels one unit of ACanvas covers, asked in this order: the switch above
  (off = 1); the test seam; the canvases an S-times offscreen cache registered (DeviceUnits);
  the scale factor of the control a TControlCanvas belongs to; else 1. nil = 1. }
function TyCanvasDeviceScale(ACanvas: TCanvas): TTyCanvasScale;
{ An offscreen cache whose bitmap holds AScale device pixels per layout pixel registers its
  canvas, so a painter drawing onto it draws at that scale and lands 1:1 (DeviceUnits).
  Registering again replaces the scale; unregistering a canvas that is not there does nothing. }
procedure TyRegisterRasterCanvas(ACanvas: TCanvas; AScale: Integer);
procedure TyUnregisterRasterCanvas(ACanvas: TCanvas);
{ ALayout in ACanvas's own units: S times it on a canvas in device units (a raster cache), as it is
  on one in layout units. For code that draws on the canvas outside a painter (#83). }
function TyCanvasRect(ACanvas: TCanvas; const ALayout: TRect): TRect;
{ The scale ACanvas is registered with, 0 when it is not. Compares the pointer only, so it may be
  asked about a canvas that is already freed. }
function TyRegisteredRasterScale(ACanvas: TCanvas): Integer;
{ FOR THE TESTS: answer (AScale, ADeviceUnits) for every canvas; AScale = 0 turns it off. }
procedure TyForceDeviceScaleForTest(AScale: Integer; ADeviceUnits: Boolean);

function TyColorToBGRA(c: TTyColor): TBGRAPixel;

{ The height, in DEVICE PIXELS, of a theme font size at APPI -- the character (em) height, the
  number BGRA calls FontHeight and LCL calls a NEGATIVE Font.Height. The ONE place a font size
  becomes pixels: the drawing side and the measuring side both take it from here, because they
  did not use to, and that was the HiDPI defect reported as ACTom/TyControls#2.

  Drawing always computed exactly this. Measuring wrote `Font.Size := MulDiv(size, APPI, 96)`
  instead -- POINTS, which an LCL TFont turns into pixels with ITS OWN PixelsPerInch, and a
  freshly created TBitmap's font is born at the SCREEN's PPI (font.inc, TFont.Create). So the
  PPI went in twice. Measured, for a 9px theme size:

      screen PPI   drawn   measured
          96         12       12      the two agree, which is what hid it
         144         18       28      150%: line pitch and wrap width 1.5x too large
         168         21       37      175%: every size floor 1.75x too large
          72         12        9      the headless test runner: 25% too SMALL

  A pixel height has no PPI left in it to get wrong. }
function TyFontHeightPx(AFontSizeLogical, APPI: Integer): Integer;

// Shared font setup so text measurement (in controls) matches text drawing
// (in TTyPainter.DrawText) exactly: same BGRA engine, same height semantics.
procedure TyConfigureTextFont(ABmp: TBGRABitmap; const AFontName: string;
  AFontSizeLogical, AWeight, APPI: Integer);
{ AWeight, here and in every text call that passes a style's FontWeight on, is the CSS
  weight with italic, underline and strikeout above it (TyFontItalic & co., #92); the two
  font set-ups decode it with TyFontStylesOf. }

{ How TEXT is rasterized on this widgetset -- the one answer, for every surface that draws
  words (the painter, the HTML label). Icons drawn from an icon font are pictures, not text,
  and keep their own supersampled quality. See the implementation for why each branch. }
function TyTextFontQuality: TBGRAFontQuality;

{ Put the library's text renderer on ABmp. On Win32 that is a renderer that draws text the
  way Windows lays it out and shapes it -- see TTyGdiTextRenderer; on Cocoa one that draws
  each run in its ink's polarity -- see tyControls.CanvasText (#91); elsewhere it leaves
  BGRA's own. TyConfigureTextFont calls it, so every bitmap configured for text has it; a
  surface that configures a font by hand must call it too. }
procedure TyUseTextRenderer(ABmp: TBGRABitmap);
{ FOR THE TESTS: GDI bitmaps the Win32 text renderer has made or grown (it keeps one); 0
  elsewhere. }
function TyGdiTextBitmapsMade: Integer;
{ FOR THE TESTS, pure queries (0 / False elsewhere than Win32): the kept bitmap's handle
  and size (0 when there is none); the bitmaps made for one run only (another thread's
  run, a run too big to keep one for); the runs whose coverage went through a whole
  conversion to BGRA instead of being read off the DIB. }
function TyGdiTextKeptBitmapForTest(out AWidth, AHeight: Integer): THandle;
function TyGdiTextOneOffBitmapsForTest: Integer;
function TyGdiTextConversionsForTest: Integer;
{ FOR THE TESTS: let go of the kept bitmap (the next run makes a new one); send every run
  through the conversion (the path a bitmap that is not a DIB takes). }
procedure TyGdiTextResetForTest;
{ #107. Whether the desktop draws its own text in ClearType is asked of the system at most
  once a second: the answer is kept that long, so a change in the system's settings shows
  within a second and a frame full of text asks once. An application that knows the setting
  changed calls this to have the next text run ask again. Does nothing elsewhere than Win32. }
procedure TyForgetDesktopClearType;
{ FOR THE TESTS: how many times the system has been asked (0 elsewhere than Win32), and a
  shift added to the clock the kept answer is aged by. }
function TyDesktopClearTypeAsksForTest: Integer;
procedure TyDesktopClearTypeClockShiftForTest(AMs: Int64);
{ FOR THE TESTS: how many times a layer has read the canvas under it (0 elsewhere than Win32). }
function TyTextGroundReadsForTest: Integer;
{ FOR THE TESTS: the quality the renderer asks GDI for. On Windows the renderer and a canvas
  measure alike since #199; a check that needs them to disagree puts Natural back. Does nothing
  elsewhere than Win32. }
procedure TyGdiTextQualityForTest(AQuality: TFontQuality);
{ FOR THE TESTS: answer as if the desktop's setting were this one (0 off, 1 ClearType); -1 goes
  back to asking. Does nothing elsewhere than Win32. }
procedure TyDesktopClearTypeForceForTest(AForce: Integer);
procedure TyGdiTextForceConversionForTest(AOn: Boolean);

{ TEXT KEPT TO BE LAID DOWN LATER (#198). A control that keeps rendered words on a bitmap of
  their own (the grid: a hundred thousand rows could not scroll otherwise) has to lay down what
  drawing them straight on the surface would have left, on whatever ground is there by then.

  TyKeptTextBySubpixels says how an entry made now is held. It follows a setting of the desktop's,
  so it belongs in the key of whatever keeps the entries. TyKeptTextBitmap makes the bitmap to draw
  on and says which ink to draw with, which is not always the one asked for. TyLayKeptText lays an
  entry down for the ink it was made for; it keeps to ADest's ClipRect.

  WHAT IS KEPT IS NOT THAT BITMAP (#252). TyKeptTextOf gives the entry to keep: the pixels of the
  bitmap the words were drawn on, in plain memory, and the caller frees the bitmap. On Windows a
  TBGRABitmap is a DIB section, a GDI object, and a process may hold 10 000 of those. A grid
  keeps up to 8192 texts; kept as bitmaps, two grids scrolled for half a minute left
  CreateDIBSection nothing to give and the next paint raised EOutOfMemory, with memory to spare. }
function TyKeptTextBySubpixels: Boolean;
function TyKeptTextBitmap(AWidth, AHeight: Integer; AInk: TTyColor; ABySubpixels: Boolean;
  out ADrawWith: TTyColor): TBGRABitmap;
function TyKeptTextOf(ABitmap: TBGRABitmap): TBGRACustomBitmap;
procedure TyLayKeptText(ADest: TBGRABitmap; AKept: TBGRACustomBitmap; AX, AY: Integer;
  AInk: TTyColor; ABySubpixels: Boolean);

// Resolves the concrete font name to use: the style's font-family if set,
// otherwise the TyFallbackFontName (when non-empty). Both BGRA config and the
// few LCL-canvas caption-width measures (GroupBox/TabControl) go through this so
// measured width matches drawn glyphs even when the theme sets no font-family.
function TyEffectiveFontName(const AName: string): string;
{ The size a measurement/draw will really use: the caller's, or TyFallbackFontSize when the
  caller has none (a theme rule that omitted font-size). Named because THREE places applied
  this same two-line rule -- both font-configuration procedures and, since the measurement
  memo landed, its key -- and a near-copy is how a key stops agreeing with the thing it
  keys. It matters that it is one function: TyFallbackFontSize is rewritten from
  --font-size-base on every theme apply, so a key that computed it differently from the
  measurement would serve a pre-switch width. }
function TyEffectiveFontSizeLogical(AFontSizeLogical: Integer): Integer;
{ Greedy line wrap that understands both scripts. Western words break at spaces (runs
  collapse to one space); CJK text carries no spaces, so each ideograph / kana / hangul
  syllable is its own break opportunity — without this a Chinese run is one unbreakable
  word and overflows a narrow box instead of wrapping. Walks UTF-8 by codepoint so a
  multi-byte glyph is never split. A word wider than the whole line is broken where the
  line runs out (#376, TyOverlongWordHead). ACanvas must already carry the target font so
  TextWidth measures the drawn glyphs. Shared by TTyLabel and TTyNotification. }
procedure TyWrapTextCJK(const AText: string; AMaxWidthPx: Integer;
  ACanvas: TCanvas; ALines: TStrings);
{ True for codepoints that participate in inter-character line breaking: Han, kana, hangul,
  bopomofo, CJK symbols/punctuation and the fullwidth forms. This is the classifier
  TyWrapTextCJK breaks on (each such glyph is its own wrap atom); exported so other wrap
  implementations (TTyMemo's visual-row builder) break at the same codepoints. }
function TyIsCJKCodepoint(AValue: Cardinal): Boolean;
{ #339: kinsoku, the rule Chinese and Japanese typesetting keep at the edges of a line, as CSS
  `line-break: normal` has it. A line never begins with a codepoint TyNoBreakBefore holds
  (closing brackets and quotes, the stops and commas, the middle dot, the iteration marks, the
  ellipses) and never ends with one TyNoBreakAfter holds (opening brackets and quotes).
  TyKinsokuAllowsBreak asks both of a break between APrev and ANext, and keeps a doubled dash
  together. Only CJK and fullwidth punctuation and the curly quotes are
  in the sets: ASCII punctuation already travels with the Latin word it follows. All three
  wrappers -- TyWrapTextCJK, TTyMemo's visual rows, TTyHtmlLabel -- break by it. }
function TyNoBreakBefore(ACodepoint: Cardinal): Boolean;
function TyNoBreakAfter(ACodepoint: Cardinal): Boolean;
function TyKinsokuAllowsBreak(APrev, ANext: Cardinal): Boolean;
{ #376: where to cut a word that is wider than the whole line on its own -- an address, a path,
  anything with no space to wrap at -- so that it is broken where the line runs out instead of
  running on past the right edge. Returns the byte length of the head that goes on the line: the
  longest run of whole codepoints that measures within AMaxWidthPx, one codepoint at least, moved
  back off a spot kinsoku forbids (#339) -- how TTyMemo's visual rows break a word. Length(AWord)
  when the word fits, is one codepoint, or AMaxWidthPx <= 0. A cut is never inside a UTF-8
  sequence, so never inside what UTF-16 holds as a surrogate pair. ACanvas or ABmp must already
  carry the font; TyWrapTextCJK measures on the one, TTyHtmlLabel on the other. }
function TyOverlongWordHead(const AWord: string; AMaxWidthPx: Integer;
  ACanvas: TCanvas): Integer; overload;
function TyOverlongWordHead(const AWord: string; AMaxWidthPx: Integer;
  ABmp: TBGRABitmap): Integer; overload;
{ Split AText on the line breaks the author wrote — CR, LF and CRLF alike — keeping a blank
  line between paragraphs as content and never returning nothing (an empty caption is one
  empty line, so it still measures as one line tall).
  Factored OUT of TyWrapTextCJK rather than written beside it: the wrapping path and the
  no-wrap multi-line path must agree on what a line break is, and two copies of the split
  would eventually stop agreeing. }
procedure TySplitTextLines(const AText: string; ALines: TStrings);
{ Put the font a resolved style asks for onto a MEASUREMENT canvas: the effective family
  (theme font-family, else TyFallbackFontName), the pixel height TyFontHeightPx gives the
  drawing side too, bold above weight 600.
  EVERY caption measurement on an LCL canvas goes through here -- the twelve units that
  used to carry their own copy of these lines now call it -- and tests/test.dpi.measurefont
  scans source/ so that a copy cannot come back: a copy is how the measuring font and the
  drawn font came to disagree at every PPI but 96. }
procedure TyConfigureMeasureFont(ACanvas: TCanvas; const AFontName: string;
  AFontSizeLogical, AWeight, APPI: Integer);
{ The font's own line box on an already-configured canvas. Measured from a fixed reference
  pair ('Ag' — an ascender and a descender) and never from the caption, so an empty caption
  and a caption of digits come out the same height, and floored at 1 so a degenerate font
  cannot make a block zero-tall. }
function TyNaturalLineHeight(ACanvas: TCanvas): Integer;
{ Measure a caption BLOCK: width = the widest line, height = line count x line height.
  - AWrapWidthPx > 0 also wraps to that width (CJK-aware, TyWrapTextCJK); <= 0 honours only
    the breaks the author wrote.
  - ALineHeightLogical is the theme's --line-height in LOGICAL px; 0 = the font's natural
    line box, which is why adding the token moves nothing until a theme sets it. Resolve it
    with TyLineHeight(ActiveController) — the controller lives a unit up from here.
  This is the measurement a size FLOOR is built from: a control's minimum height is this
  height plus its style's vertical padding, because the font and the padding are what decide
  whether the ink fits, not the --control-height the theme asked for. Factored out of
  TTyLabel.MeasureCaption (which now calls it) so every control measures a caption the same
  way instead of each carrying its own near-copy. }
procedure TyMeasureTextBlock(const AText, AFontName: string;
  AFontSizeLogical, AWeight, APPI, AWrapWidthPx, ALineHeightLogical: Integer;
  out AWidthPx, AHeightPx: Integer);
{ The width the RENDERER reports for one line of text -- the exact number DrawTextLine's
  ellipsis test compares the content box against.

  WHY THIS IS NOT TyMeasureTextBlock. That one measures on an LCL TBitmap.Canvas; the text
  is DRAWN on a TBGRABitmap. They are two rasterisers and they round differently: measured
  on this machine at the demo's own font, "Open" comes out 32 on both, but "New" is 26 by
  the canvas and 27 by the renderer. One pixel is enough. A control that builds its size
  floor from the canvas measurement alone sizes its content box to exactly the canvas
  width, the renderer then finds itself one pixel over, and the caption the button JUST
  SIZED ITSELF FOR is ellipsised -- the demo tool bar's AutoSize '&New' rendered "Ne...".
  Which captions get hit is pure luck, which is why it looked like a translation bug.

  So: any control whose size floor feeds a clip must take the LARGER of the two. }
function TyMeasureRenderedTextWidth(const AText, AFontName: string;
  AFontSizeLogical, AWeight, APPI: Integer): Integer;

{ ===== The caption-measurement memo (af881) ==================================
  Both measurement functions above are memoised. This block is the ARGUMENT that the
  memo cannot go stale; read it before changing either of them, because the risk here
  was never performance, it was staleness -- a theme change reaches these controls as a
  bare Invalidate, so a memo keyed on too little silently keeps the previous theme's
  width, which is precisely the ellipsised-toolbar-button defect (memory/
  skin-variance-breaks-fixed-widths) that those Invalidate overrides exist to prevent.

  WHY IT IS WORTH THE RISK. plans/2026-08-08-permonitor-dpi.md §2e measured a 60-control
  form crossing 96->240 DPI: caption re-measurement is 51-57% of the synchronous
  WM_DPICHANGED pass, several hundred calls at ~0.44-0.80 ms each, and linear in control
  count. Nothing else in the pass comes close. §2f is what this memo then did to that.

  THE ENUMERATION -- every input the measured value depends on, and where it is keyed:

    1. AText                        parameter, in the key verbatim
    2. AFontName                    parameter -- NOT keyed raw; see (8)
    3. AFontSizeLogical             parameter -- NOT keyed raw; see (9)
    4. AWeight                      parameter, keyed RAW (see the note below)
    5. APPI                         parameter, in the key
    6. AWrapWidthPx                 parameter, in the key (block measure only --
                                    it selects TyWrapTextCJK over TySplitTextLines)
    7. ALineHeightLogical           parameter, in the key (block measure only)
    8. TyFallbackFontName  GLOBAL   folded: the key carries TyEffectiveFontName(AFontName),
                                    which is the name the font is actually configured with.
                                    The controller writes this global once from
                                    Screen.SystemFont (tyControls.Controller.pas:210).
    9. TyFallbackFontSize  GLOBAL   folded: the key carries the size AFTER the <=0
                                    fallback. This global is rewritten from
                                    --font-size-base on EVERY theme apply
                                    (tyControls.Controller.pas:602), so keying the raw
                                    parameter would be a genuine theme-staleness hole.
   10. the process font registry     NOT keyable -- see TyInvalidateTextMeasureCache.
   11. the widgetset text engine     compile-time -- TyTextFontQuality picks the
                                    rasterizer per widgetset (fqSystem on Win32,
                                    fqSystemClearType elsewhere). Constant per
                                    binary, so it cannot make an entry stale.
   12. Screen.PixelsPerInch          NOT AN INPUT ANY MORE. It used to reach the LCL path
                                    through TFont.Size->Height on the scratch TBitmap,
                                    whose font is born at the screen's PPI -- and that was
                                    the HiDPI defect of ACTom/TyControls#2, not a harmless
                                    process constant. TyConfigureMeasureFont now writes a
                                    pixel Height, which has no PPI left in it;
                                    tests/test.dpi.measurefont varies ScreenInfo to pin it.
                                    (The §5 latch in the DPI plan is a different path and
                                    still reads it -- one layer BELOW this library.)

  FOLD OR KEY RAW -- the rule applied above, stated so the next edit follows it: key the
  RAW parameter when the parameter alone determines what the font engine is configured
  with; fold to the EFFECTIVE value when a global gets a vote. (8) and (9) are folded for
  that reason. (4) is deliberately kept RAW even though only the AWeight>=600 bold test is
  read today: keying the derived boolean would be correct-but-clever, and would rot the
  instant a caller starts honouring real weights. Raw costs only hit rate.

  NOT IN THE KEY, DELIBERATELY: the theme version. It would be redundant -- items 2,3,4,6,7
  ARE the theme's font decision, passed by value by the caller that resolved them, and 8/9
  are folded. The controller drops the memo on a theme change anyway (belt and braces, and
  TyTextMeasureCacheDropsOnThemeChange pins that wiring), but the key is what makes it
  SAFE: a per-control font override that moves no theme version still changes the key.

  THE MEMO IS NOT THREAD-SAFE, exactly like TTyStyleModel's resolve cache. Both are
  reached only from control layout and paint, which are main-thread by LCL contract. }

{ Drop every memoised measurement. Call this after doing anything that changes what a
  font NAME resolves to inside the process -- which is item (10) of the enumeration above
  and the one dependency that is genuinely not observable at measure time: registering a
  font file makes a family that previously fell back to a default suddenly real, and every
  measurement taken before that is wrong by exactly the difference between the two faces.
  TTyIconFont.LoadFontFile / UnloadFontFile (tyControls.IconFont.pas:240) is the library's
  own instance of this and does NOT yet call it -- see the plan's §2f follow-up. Also
  exposed so an application that loads fonts by its own route has a supported way to say so. }
procedure TyInvalidateTextMeasureCache;
{ Memo counters, for the A/B in the plan and for the tests that pin the invalidation
  wiring (an entry count of 0 right after a theme switch is what proves the hook fired --
  a value assertion alone cannot tell "dropped and recomputed" from "never cached").
  AEntries is both caches' live entries; ResetStats zeroes the counters, not the caches. }
procedure TyTextMeasureCacheStats(out AHits, AMisses: Int64; out AEntries: Integer);
procedure TyResetTextMeasureCacheStats;

{ The prefix the ellipsis fitter uses when it has narrowed the text to ACharCount CHARACTERS.
  A named function purely so the invariant is testable: the version this replaced shortened by
  one BYTE, which cuts a three-byte CJK character in half. The headless BGRA path silently
  swallows the stray byte, so a pixel comparison cannot see it -- the real GUI draws a
  replacement glyph, which is what the maintainer saw. Assert the string, not the pixels. }
function TyEllipsisPrefix(const AText: string; ACharCount: Integer): string;

{ What single-line drawing shows of AText: up to its first line break, with '...' when there was
  more. BGRA strips CR/LF before it measures or draws, so a multi-line text drawn on one line used
  to come out with its lines glued together ("first linesecond line..."). A text without a break
  comes back unchanged. }
function TySingleLineText(const AText: string): string;

{ AText fitted into AMaxWidthPx on ABmp's current font, the way DrawText fits a caption: whole if
  it fits, else the longest prefix that fits with '...' after it (one codepoint at the least). A
  text with a line break shows only its first line, with '...' (TySingleLineText). The one fit
  DrawText and the grid share.

  It used to cut one codepoint at a time and measure the whole remaining prefix each time --
  quadratic in the text's length, with a bitmap and a GDI layout behind every measurement. A
  300-line script in a tree cell (about 12k characters) took long enough to freeze the tree
  (#18). Widths only grow with the prefix, so a binary search finds the same cut in about a
  dozen measurements. }
function TyEllipsisFit(ABmp: TBGRABitmap; const AText: string; AMaxWidthPx: Integer): string;
{ Clamp a device-px corner radius to half the shorter side of a WxH rect, so an oversized
  "pill" radius (e.g. border-radius:100 on a short progress track) renders as a rounded pill
  instead of overshooting the corner arcs into a pointed lens. Exposed for tests. }
function TyClampRadiusPx(ARadiusPx, AWidthPx, AHeightPx: Integer): Integer;
{ True when AText contains at least one codepoint from a right-to-left script -- Hebrew,
  Arabic, Syriac, Thaana, N'Ko, Samaritan, Mandaic, Adlam and the Arabic presentation forms
  -- or an explicit right-to-left mark / embedding / override.

  THIS IS THE FAST-PATH GATE, and it is the reason bidirectional support costs the common
  case nothing. Every one of the 146 DrawText call sites in this library passes through it,
  and all but a vanishing few pass Latin or CJK; those must keep taking the single-TextRect
  path they have always taken, because building a TBidiTextLayout per caption per frame is
  the same shape of mistake that once cost TTyMemo half a second per keystroke.

  So the scan is arranged to be cheap in exactly the cases that are common: an ASCII byte is
  one compare, and a non-ASCII lead byte outside the handful that can possibly BEGIN a
  right-to-left codepoint is one set test -- CJK ($E4..$E9) and Cyrillic/Greek ($D0..$D5)
  never get decoded at all.

  Measured on Windows, 2e6 calls each: 24-32 ns for a 14-byte Latin caption, 24 ns for a
  15-byte Chinese one, 227 ns for a 108-byte sentence. The draw it guards, on the same
  machine and in the same run, costs 1.5 ms for a small 11 px label and 11 ms for a 24 px
  one -- so the gate is four to five orders of magnitude below the thing it is protecting,
  and a caption that does NOT need BiDi pays only that. A caption that DOES pays about
  2.1 ms more for the layout (roughly four bare text measurements), once per draw.

  Conservative by design: it answers True for the unassigned holes inside those blocks too.
  A false positive costs one correct-but-slower layout; a false negative would draw the text
  backwards, so test.bidi pins the scan against BGRA's own GetUnicodeBidiClass tables. }
function TyTextHasRTL(const AText: string): Boolean;

var
  // Concrete font used when a style/theme provides no font-family.
  // When AFontName='' and this is non-empty, it is passed to BGRA instead of ''.
  // ''=leave empty (default; unchanged behavior). The controller may set this
  // from the real system font for GUI apps -- see tyControls.Controller. Passing
  // an empty name to BGRA triggers a fallback path that drops the last glyph and
  // mis-advances text in the real GUI, so substituting a concrete name fixes it.
  TyFallbackFontName: string;

  // Fallback font size (logical px) used when a resolved style has font-size <= 0 — i.e.
  // a theme rule that forgot to set font-size (which would otherwise render size-0 = INVISIBLE
  // text, as green.tycss's TyRibbonGroup did). Applied at the single text chokepoint
  // (TyConfigureTextFont), so every draw + measure gets a visible size without each control
  // guarding or each theme repeating font-size on every rule. Apps may lower/raise it.
  TyFallbackFontSize: Integer = 13;

  { ===== af881: the caption-measurement memo ==================================
    Off switch, for two reasons and no others:
      - it makes the A/B honest. The hit-rate and timing numbers in
        plans/2026-08-08-permonitor-dpi.md §2f were taken by flipping THIS, in ONE
        binary, in one load window -- not by building two binaries, which on this
        host varies more than the effect being measured;
      - an application that registers fonts at run time by some route the library
        cannot see (see TyInvalidateTextMeasureCache) can turn the memo off rather
        than reason about when to drop it.
    Flipping it to False never changes an answer, only how long it takes. }
  TyTextMeasureCacheEnabled: Boolean = True;

implementation

uses
  LCLIntf, BGRAText, BGRADefaultBitmap, tyControls.PlatformWS, tyControls.CanvasText;

function TyEffectiveFontName(const AName: string): string;
begin
  if (AName = '') and (TyFallbackFontName <> '') then
    Result := TyFallbackFontName
  else
    Result := AName;
end;

function TyEffectiveFontSizeLogical(AFontSizeLogical: Integer): Integer;
begin
  if AFontSizeLogical <= 0 then
    Result := TyFallbackFontSize
  else
    Result := AFontSizeLogical;
end;

{ ===== The caption-measurement memo -- storage ===============================
  See the long block at the TyInvalidateTextMeasureCache declaration for the staleness
  argument. This half is only mechanics. }
type
  { One memoised block measurement. BOXED rather than packed into Objects[] as a PtrInt:
    two Integers do not fit a 32-bit pointer and this unit compiles for 32-bit targets.
    TyMeasureRenderedTextWidth returns ONE Integer, so its cache stashes it in Objects[]
    directly, the way TTyStyleModel's FMetricCache does. }
  TTyTextBlockMeasure = class
    W, H: Integer;
  end;

const
  { A cap, because the key contains the CAPTION: a caller that measures a stream of
    distinct strings (a data grid walking a column) would otherwise grow this without
    bound for the rest of the process. On overflow the cache is CLEARED rather than
    evicted least-recently-used -- an LRU needs a second index and a recency field to
    save an allocation on a path that is already doing font metrics, and clearing keeps
    the only invariant that matters (every live entry was computed under the CURRENT
    globals) trivially true. }
  TY_TEXT_MEASURE_CACHE_MAX = 4096;

var
  GBlockCache: TStringList = nil;    // sorted; Objects[] OWN TTyTextBlockMeasure
  GRenderCache: TStringList = nil;   // sorted; Objects[] hold a plain Integer width
  GMeasHits: Int64 = 0;
  GMeasMisses: Int64 = 0;

function TyTextMeasureCacheList(var AList: TStringList): TStringList;
begin
  if AList = nil then
  begin
    AList := TStringList.Create;
    AList.CaseSensitive := True;     // font names and captions are case-significant
    AList.Sorted := True;            // IndexOf is a binary search, not a linear scan
    AList.Duplicates := dupIgnore;
  end;
  Result := AList;
end;

{ An INJECTIVE encoding of the key tuple -- distinct inputs can never collide onto one
  string. That is not pedantry: memory/index-keyed-string-sort-trap is this repo's record
  of a string key that silently merged two different things and destroyed data. The
  numeric fields are fixed-arity and delimited; the FONT NAME is length-prefixed (so a
  name containing the delimiter cannot eat into the next field); and the CAPTION is last,
  so nothing follows it that its own content could be mistaken for. }
function TyTextMeasureKey(const AText, AEffFontName: string;
  AEffFontSizeLogical, AWeight, APPI, AWrapWidthPx, ALineHeightLogical: Integer): string;
begin
  Result := IntToStr(AEffFontSizeLogical) + '|' + IntToStr(AWeight) + '|'
    + IntToStr(APPI) + '|' + IntToStr(AWrapWidthPx) + '|'
    + IntToStr(ALineHeightLogical) + '|' + IntToStr(Length(AEffFontName)) + '|'
    + AEffFontName + AText;
end;

procedure TyInvalidateTextMeasureCache;
var
  i: Integer;
begin
  if GBlockCache <> nil then
  begin
    for i := 0 to GBlockCache.Count - 1 do
      GBlockCache.Objects[i].Free;
    GBlockCache.Clear;
  end;
  if GRenderCache <> nil then
    GRenderCache.Clear;             // Objects[] here are plain ints, nothing to free
end;

procedure TyTextMeasureCacheStats(out AHits, AMisses: Int64; out AEntries: Integer);
begin
  AHits := GMeasHits;
  AMisses := GMeasMisses;
  AEntries := 0;
  if GBlockCache <> nil then Inc(AEntries, GBlockCache.Count);
  if GRenderCache <> nil then Inc(AEntries, GRenderCache.Count);
end;

procedure TyResetTextMeasureCacheStats;
begin
  GMeasHits := 0;
  GMeasMisses := 0;
end;

function TyTextHasRTL(const AText: string): Boolean;
const
  { The only UTF-8 LEAD bytes that can begin a right-to-left codepoint:
      $D6..$DF  ->  U+0580..U+07FF   Hebrew, Arabic, Syriac, Thaana, N'Ko
      $E0       ->  U+0800..U+0FFF   Samaritan, Mandaic, Arabic Extended-A/B
      $E2       ->  U+2000..U+2FFF   the RLM / RLE / RLO / RLI / FSI direction controls
      $EF       ->  U+F000..U+FFFF   Hebrew + Arabic presentation forms
      $F0       ->  U+10000..U+3FFFF Cypriot..Kharoshthi, Adlam, Arabic Mathematical
    Everything else -- and that is all of CJK, Cyrillic, Greek, Latin Extended -- is
    rejected on the lead byte alone, without decoding the codepoint. }
  RTL_LEADS = [$D6..$DF, $E0, $E2, $EF, $F0];
var
  i, n, len: Integer;
  b: Byte;
  u: LongWord;
begin
  n := Length(AText);
  i := 1;
  while i <= n do
  begin
    b := Byte(AText[i]);
    if b < $80 then                       // ASCII: the common case, one compare
    begin
      Inc(i);
      Continue;
    end;
    if (b and $E0) = $C0 then len := 2
    else if (b and $F0) = $E0 then len := 3
    else if (b and $F8) = $F0 then len := 4
    else begin Inc(i); Continue; end;     // stray continuation byte -- step, never spin
    if i + len - 1 > n then Break;        // truncated tail: nothing decodable left
    if not (b in RTL_LEADS) then
    begin
      Inc(i, len);
      Continue;
    end;
    case len of
      2: u := ((b and $1F) shl 6) or (Byte(AText[i + 1]) and $3F);
      3: u := ((b and $0F) shl 12) or ((Byte(AText[i + 1]) and $3F) shl 6)
              or (Byte(AText[i + 2]) and $3F);
    else
      u := ((b and $07) shl 18) or ((Byte(AText[i + 1]) and $3F) shl 12)
           or ((Byte(AText[i + 2]) and $3F) shl 6) or (Byte(AText[i + 3]) and $3F);
    end;
    if ((u >= $0590) and (u <= $08FF)) or            // Hebrew .. Arabic Extended-A
       (u = $200F) or (u = $202B) or (u = $202E) or  // RLM, RLE, RLO
       (u = $2067) or (u = $2068) or                 // RLI, FSI
       ((u >= $FB1D) and (u <= $FDFF)) or            // Hebrew + Arabic presentation forms A
       ((u >= $FE70) and (u <= $FEFF)) or            // Arabic presentation forms B
       ((u >= $10800) and (u <= $10FFF)) or          // Cypriot .. Manichaean .. Hanifi
       ((u >= $1E800) and (u <= $1EFFF)) then        // Mende, Adlam, Arabic Mathematical
      Exit(True);
    Inc(i, len);
  end;
  Result := False;
end;

{ Wraps ONE authored line (no CR/LF inside). ABase is ALines.Count at entry, so the
  "never return nothing" guard below is about THIS segment and not about lines an earlier
  segment already contributed. }
function TyEllipsisPrefix(const AText: string; ACharCount: Integer): string;
begin
  if ACharCount <= 0 then Exit('');
  Result := UTF8Copy(AText, 1, ACharCount);
end;

function TySingleLineText(const AText: string): string;
var
  i: Integer;
begin
  for i := 1 to Length(AText) do
    if (AText[i] = #13) or (AText[i] = #10) then
      Exit(Copy(AText, 1, i - 1) + '...');
  Result := AText;
end;

function TyEllipsisFit(ABmp: TBGRABitmap; const AText: string; AMaxWidthPx: Integer): string;
var
  line: string;
  cut: Boolean;
  i, n, lo, hi, mid, best: Integer;
begin
  Result := AText;
  if (ABmp = nil) or (AText = '') then Exit;
  line := AText;
  cut := False;
  for i := 1 to Length(AText) do
    if (AText[i] = #13) or (AText[i] = #10) then
    begin
      line := Copy(AText, 1, i - 1);
      cut := True;
      Break;
    end;
  if cut then
  begin
    { There is more than this line, so the ellipsis is always shown. }
    if line = '' then Exit('...');
    if ABmp.TextSize(line + '...').cx <= AMaxWidthPx then Exit(line + '...');
  end
  else
  begin
    if ABmp.TextSize(line).cx <= AMaxWidthPx then Exit(line);
    if UTF8Length(line) <= 1 then Exit(line);   // a lone codepoint is never ellipsised
  end;
  { The longest prefix of at most n-1 codepoints that fits with '...', and one codepoint when
    none does -- what the one-at-a-time loop found, top down. }
  n := UTF8Length(line) - 1;
  hi := n;
  if hi < 1 then hi := 1;
  lo := 1;
  best := 1;
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if ABmp.TextSize(TyEllipsisPrefix(line, mid) + '...').cx <= AMaxWidthPx then
    begin
      best := mid;
      lo := mid + 1;
    end
    else
      hi := mid - 1;
  end;
  Result := TyEllipsisPrefix(line, best) + '...';
end;

{ Decode one UTF-8 codepoint of AText at 1-based p; returns its byte length. A malformed lead
  or a truncated tail degrades to a single raw byte, so a walk never loops forever. }
function TyDecodeUTF8At(const AText: string; p: Integer; out AValue: Cardinal): Integer;
var k, len: Integer; bb: Byte;
begin
  bb := Byte(AText[p]);
  if bb < $80 then begin AValue := bb; Exit(1); end
  else if (bb and $E0) = $C0 then begin AValue := bb and $1F; len := 2; end
  else if (bb and $F0) = $E0 then begin AValue := bb and $0F; len := 3; end
  else if (bb and $F8) = $F0 then begin AValue := bb and $07; len := 4; end
  else begin AValue := bb; Exit(1); end;
  if p + len - 1 > Length(AText) then begin AValue := bb; Exit(1); end;
  for k := 1 to len - 1 do
    AValue := (AValue shl 6) or (Byte(AText[p + k]) and $3F);
  Result := len;
end;

{ #376: TyOverlongWordHead for either measure -- the LCL canvas or the BGRA bitmap. }
function OverlongWordHead(const AWord: string; AMaxWidthPx: Integer; ACanvas: TCanvas;
  ABmp: TBGRABitmap): Integer;
var
  starts: array of Integer;   // the byte each codepoint starts at, then Length + 1
  cps: array of Cardinal;
  n, p, k, lo, hi, mid: Integer;

  { The width of the first ACount codepoints. }
  function HeadWidth(ACount: Integer): Integer;
  var s: string;
  begin
    s := Copy(AWord, 1, starts[ACount] - 1);
    if ABmp <> nil then
      Result := ABmp.TextSize(s).cx
    else
      Result := ACanvas.TextWidth(s);
  end;

begin
  Result := Length(AWord);
  if (AMaxWidthPx <= 0) or (AWord = '') then Exit;
  SetLength(starts, Length(AWord) + 1);
  SetLength(cps, Length(AWord));
  n := 0;
  p := 1;
  while p <= Length(AWord) do
  begin
    starts[n] := p;
    Inc(p, TyDecodeUTF8At(AWord, p, cps[n]));
    Inc(n);
  end;
  starts[n] := p;
  if (n <= 1) or (HeadWidth(n) <= AMaxWidthPx) then Exit;
  { The longest head that fits, by halves: k codepoints fit and k + 1 do not; one at least. }
  k := 1;
  lo := 1;
  hi := n - 1;
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if HeadWidth(mid) <= AMaxWidthPx then
    begin
      k := mid;
      lo := mid + 1;
    end
    else
      hi := mid - 1;
  end;
  { Not before a closing mark, not after an opening one: the codepoint before goes down too. }
  while (k > 1) and not TyKinsokuAllowsBreak(cps[k - 1], cps[k]) do
    Dec(k);
  Result := starts[k] - 1;
end;

function TyOverlongWordHead(const AWord: string; AMaxWidthPx: Integer;
  ACanvas: TCanvas): Integer;
begin
  Result := OverlongWordHead(AWord, AMaxWidthPx, ACanvas, nil);
end;

function TyOverlongWordHead(const AWord: string; AMaxWidthPx: Integer;
  ABmp: TBGRABitmap): Integer;
begin
  Result := OverlongWordHead(AWord, AMaxWidthPx, nil, ABmp);
end;

procedure TyWrapSegmentCJK(const AText: string; AMaxWidthPx: Integer;
  ACanvas: TCanvas; ALines: TStrings; ABase: Integer);
var
  cur, buf: string;
  bufSpaceBefore, pendingSpace, firstAtom: Boolean;
  i, cpLen: Integer;
  cp, prevCP: Cardinal;
  s: string;

  function DecodeCP(p: Integer; out AValue: Cardinal): Integer;
  begin
    Result := TyDecodeUTF8At(AText, p, AValue);
  end;

  { The shared unit-level classifier (TyIsCJKCodepoint), aliased for brevity. }
  function IsCJKChar(AValue: Cardinal): Boolean;
  begin
    Result := TyIsCJKCodepoint(AValue);
  end;

  { Greedily append one atom (a western word, or a single CJK glyph with any punctuation
    kinsoku binds to it) to the current line, starting a new line when it would overflow
    AMaxWidthPx. }
  procedure PlaceAtom(const AAtom: string; ASpaceBefore: Boolean);
  var t: string;
      k: Integer;
  begin
    if cur = '' then
      t := AAtom
    else if ASpaceBefore then
      t := cur + ' ' + AAtom
    else
      t := cur + AAtom;
    if (AMaxWidthPx > 0) and (cur <> '') and (ACanvas.TextWidth(t) > AMaxWidthPx) then
    begin
      ALines.Add(cur);
      t := AAtom;
    end
    else if cur <> '' then
    begin
      cur := t;
      Exit;
    end;
    { The atom begins a line. #376: one wider than the whole line is broken where the line runs
      out -- each full line goes out, the rest is the line the next atom joins. }
    k := TyOverlongWordHead(t, AMaxWidthPx, ACanvas);
    while k < Length(t) do
    begin
      ALines.Add(Copy(t, 1, k));
      Delete(t, 1, k);
      k := TyOverlongWordHead(t, AMaxWidthPx, ACanvas);
    end;
    cur := t;
  end;

  procedure FlushBuf;
  begin
    if buf <> '' then
    begin
      PlaceAtom(buf, bufSpaceBefore);
      buf := '';
    end;
  end;

begin
  { NO Clear here. This is called once per authored line now, so clearing would wipe the
    segments already wrapped -- which is exactly what it did: every caption came out as its
    LAST line only. Emptying the list is the public entry point's job, once. }
  if AText = '' then
  begin
    ALines.Add('');
    Exit;
  end;
  cur := '';
  buf := '';
  bufSpaceBefore := False;
  pendingSpace := False;
  firstAtom := True;
  prevCP := 0;
  i := 1;
  while i <= Length(AText) do
  begin
    cpLen := DecodeCP(i, cp);
    s := Copy(AText, i, cpLen);
    Inc(i, cpLen);
    if (cp = Ord(' ')) or (cp = 9) then          // ASCII space / tab: a break point
    begin
      FlushBuf;
      pendingSpace := True;
    end
    else
    begin
      { The atom being built ends where a break may fall: beside a CJK glyph (each is its own
        atom), but not before a closing mark or after an opening one (#339) -- there the mark
        joins the glyph beside it, and the two go to the next line together. Between two
        western letters there is no break: the word grows. }
      if (buf <> '') and (IsCJKChar(prevCP) or IsCJKChar(cp)) and
        TyKinsokuAllowsBreak(prevCP, cp) then
        FlushBuf;
      if buf = '' then
        bufSpaceBefore := pendingSpace and not firstAtom;
      buf := buf + s;
      pendingSpace := False;
      firstAtom := False;
      prevCP := cp;
    end;
  end;
  FlushBuf;
  if cur <> '' then
    ALines.Add(cur);
  if ALines.Count = ABase then
    ALines.Add(AText);
end;

procedure TySplitTextLines(const AText: string; ALines: TStrings);
begin
  ALines.Clear;
  if Pos(#10, AText) + Pos(#13, AText) = 0 then
  begin
    { No break at all — one line, even when the caption is empty. Returning an EMPTY list
      here would make an empty caption measure zero lines tall, and a control whose height
      floor is "lines x line height" would then be allowed to collapse. }
    ALines.Add(AText);
    Exit;
  end;
  ALines.Text := AText;         // splits on CR, LF and CRLF alike
  if ALines.Count = 0 then
    ALines.Add('');
end;

{ Greedy CJK-aware wrap of a whole caption.

  Authored line breaks come FIRST. The wrapper only ever knew about spaces and CJK codepoints,
  so a caption written with an explicit #13#10 in it came out as one run: TTyLabel with
  WordWrap on silently swallowed every line the author put there. TTyNotification looked
  correct only because its caller split the message on CR/LF before calling in -- doing it
  here makes that pre-split redundant rather than load-bearing, and fixes every other caller
  at the same time. The split itself is TySplitTextLines, shared with the no-wrap path.

  An empty segment is kept as an empty line: a blank line between paragraphs is content. }

function TyIsCJKCodepoint(AValue: Cardinal): Boolean;
begin
  Result :=
    ((AValue >= $1100) and (AValue <= $11FF)) or   // Hangul Jamo
    ((AValue >= $2E80) and (AValue <= $A4CF)) or   // radicals..CJK punct..kana..Ext-A..Yi
    ((AValue >= $AC00) and (AValue <= $D7A3)) or   // Hangul syllables
    ((AValue >= $F900) and (AValue <= $FAFF)) or   // CJK compat ideographs
    ((AValue >= $FE30) and (AValue <= $FE4F)) or   // CJK compat forms
    ((AValue >= $FF00) and (AValue <= $FF60)) or   // fullwidth forms
    ((AValue >= $FFE0) and (AValue <= $FFE6)) or   // fullwidth signs
    ((AValue >= $20000) and (AValue <= $2FA1F));   // CJK Ext B-F (SMP)
end;

function TyNoBreakBefore(ACodepoint: Cardinal): Boolean;
begin
  case ACodepoint of
    $2019, $201D,                          // ’ ”
    $2025, $2026,                          // ‥ …
    $3001, $3002,                          // 、 。
    $3005, $303B,                          // 々 〻
    $3009, $300B, $300D, $300F, $3011,     // 〉 》 」 』 】
    $3015, $3017, $3019, $301B, $301E, $301F, // 〕 〗 〙 〛 〞 〟
    $309D, $309E, $30FB, $30FD, $30FE,     // ゝ ゞ ・ ヽ ヾ
    $FE50, $FE51, $FE52, $FE54, $FE55, $FE56, $FE57, // small , 、 . ; : ? !
    $FF01, $FF09, $FF0C, $FF0E, $FF1A, $FF1B, $FF1F, // ！ ） ， ． ： ； ？
    $FF3D, $FF5D, $FF60, $FF61, $FF63, $FF64: // ］ ｝ ｠ ｡ ｣ ､
      Result := True;
  else
    Result := False;
  end;
end;

function TyNoBreakAfter(ACodepoint: Cardinal): Boolean;
begin
  case ACodepoint of
    $2018, $201C,                          // ‘ “
    $3008, $300A, $300C, $300E, $3010,     // 〈 《 「 『 【
    $3014, $3016, $3018, $301A, $301D,     // 〔 〖 〘 〚 〝
    $FF08, $FF3B, $FF5B, $FF5F, $FF62:     // （ ［ ｛ ｟ ｢
      Result := True;
  else
    Result := False;
  end;
end;

function TyKinsokuAllowsBreak(APrev, ANext: Cardinal): Boolean;
begin
  { An ellipsis never begins a line (TyNoBreakBefore), so a pair of them stays together by
    that alone; a dash may, but not halfway through a doubled one (——). }
  Result := not TyNoBreakBefore(ANext) and not TyNoBreakAfter(APrev) and
    not ((APrev = $2014) and (ANext = $2014));
end;

procedure TyWrapTextCJK(const AText: string; AMaxWidthPx: Integer;
  ACanvas: TCanvas; ALines: TStrings);
var
  seg: TStringList;
  i: Integer;
begin
  ALines.Clear;
  seg := TStringList.Create;
  try
    TySplitTextLines(AText, seg);
    for i := 0 to seg.Count - 1 do
      if seg[i] = '' then
        ALines.Add('')
      else
        TyWrapSegmentCJK(seg[i], AMaxWidthPx, ACanvas, ALines, ALines.Count);
  finally
    seg.Free;
  end;
end;

function TyFontHeightPx(AFontSizeLogical, APPI: Integer): Integer;
begin
  Result := MulDiv(Round(AFontSizeLogical * 96 / 72), APPI, 96);
  { Never 0: an LCL Font.Height of 0 does not mean "invisible", it means "the default size",
    which would measure a caption nobody is going to draw. }
  if Result < 1 then Result := 1;
end;

procedure TyConfigureMeasureFont(ACanvas: TCanvas; const AFontName: string;
  AFontSizeLogical, AWeight, APPI: Integer);
begin
  // A missing font-size would measure at the canvas's own size, which is not what gets
  // drawn -- TyConfigureTextFont falls back the same way on the drawing side.
  AFontSizeLogical := TyEffectiveFontSizeLogical(AFontSizeLogical);
  ACanvas.Font.Name := TyEffectiveFontName(AFontName);
  { Height, in pixels, NEGATIVE (= character height, what BGRA's FontHeight means) -- never
    Size. Size is points, and the canvas font converts points with its own PixelsPerInch,
    which is the screen's: see TyFontHeightPx for what that did at 150% and 175%.
    Font.PixelsPerInch is deliberately left alone: TFont.SetPixelsPerInch RESCALES a non-zero
    Height, so touching it after this line would put the PPI back in a second time. }
  ACanvas.Font.Height := -TyFontHeightPx(AFontSizeLogical, APPI);
  ACanvas.Font.Style := TyFontStylesOf(AWeight);
end;

function TyNaturalLineHeight(ACanvas: TCanvas): Integer;
begin
  Result := ACanvas.TextHeight('Ag');
  if Result < 1 then Result := 1;
end;

procedure TyMeasureTextBlock(const AText, AFontName: string;
  AFontSizeLogical, AWeight, APPI, AWrapWidthPx, ALineHeightLogical: Integer;
  out AWidthPx, AHeightPx: Integer);
var
  Meas: TBitmap;
  Lines: TStringList;
  i, w, lineH: Integer;
  key: string;
  idx: Integer;
  box: TTyTextBlockMeasure;
  cache: TStringList;
begin
  AWidthPx := 0;
  AHeightPx := 0;

  { The memo. The key is built from the EFFECTIVE font name and size -- the values the
    configuration below will really use -- because both fall back to a mutable global.
    TyFallbackFontSize in particular is rewritten from --font-size-base on every theme
    apply, so keying the raw parameter would serve a pre-switch width. The enumeration
    of every keyed and unkeyed input is at TyInvalidateTextMeasureCache.
    NOTE the two calls below still pass the RAW AFontName/AFontSizeLogical, so the
    fallback is applied by exactly the code it always was: if the key ever stopped
    folding, the measurement would NOT follow it, and the difference is a stale answer a
    test can see. Handing the effective values down instead would hide that. }
  key := '';
  if TyTextMeasureCacheEnabled then
  begin
    key := TyTextMeasureKey(AText, TyEffectiveFontName(AFontName),
      TyEffectiveFontSizeLogical(AFontSizeLogical), AWeight, APPI,
      AWrapWidthPx, ALineHeightLogical);
    cache := TyTextMeasureCacheList(GBlockCache);
    idx := cache.IndexOf(key);
    if idx >= 0 then
    begin
      Inc(GMeasHits);
      box := TTyTextBlockMeasure(cache.Objects[idx]);
      AWidthPx := box.W;
      AHeightPx := box.H;
      Exit;
    end;
    Inc(GMeasMisses);
  end;

  Meas := TBitmap.Create;
  Lines := TStringList.Create;
  try
    Meas.SetSize(1, 1);
    TyConfigureMeasureFont(Meas.Canvas, AFontName, AFontSizeLogical, AWeight, APPI);
    { The theme's line box wins when it set one, else the font's. Scaled here the same way
      the font size was, so a --line-height authored in logical px survives a HiDPI PPI. }
    if ALineHeightLogical > 0 then
      lineH := MulDiv(ALineHeightLogical, APPI, 96)
    else
      lineH := TyNaturalLineHeight(Meas.Canvas);
    if lineH < 1 then lineH := 1;

    if AWrapWidthPx > 0 then
      TyWrapTextCJK(AText, AWrapWidthPx, Meas.Canvas, Lines)
    else
      TySplitTextLines(AText, Lines);

    for i := 0 to Lines.Count - 1 do
    begin
      w := Meas.Canvas.TextWidth(Lines[i]);
      if w > AWidthPx then AWidthPx := w;
    end;
    AHeightPx := Lines.Count * lineH;
  finally
    Lines.Free;
    Meas.Free;
  end;

  if TyTextMeasureCacheEnabled then
  begin
    cache := TyTextMeasureCacheList(GBlockCache);
    if cache.Count >= TY_TEXT_MEASURE_CACHE_MAX then
      TyInvalidateTextMeasureCache;
    box := TTyTextBlockMeasure.Create;
    box.W := AWidthPx;
    box.H := AHeightPx;
    { AddObject on a sorted dupIgnore list DROPS a duplicate key and leaks the object it
      was handed, so check first. A duplicate cannot happen -- the miss above proved the
      key was absent and nothing re-entrantly measures between there and here -- but the
      cost of being wrong is a silent leak, and the cost of the guard is one search. }
    if cache.IndexOf(key) < 0 then
      cache.AddObject(key, box)
    else
      box.Free;
  end;
end;

function TyTextFontQuality: TBGRAFontQuality;
begin
  { Qt, GTK and Cocoa: the native text renderer (fqSystemClearType). fqFineAntialiasing renders
    BLANK on Qt/GTK (diagnostic on Windows+Qt6: fqFine=0 px vs fqSystemClearType=621), and on
    Cocoa it silently drops to single-pass fqSystem for text > ~13px (SYSTEM_RENDERER_IS_FINE, see
    DrawTextSupersampled below), so CJK came out jagged and thin. The native path is also the one
    that runs the OS font-substitution cascade a Latin UI font (macOS San Francisco) needs to
    fill CJK glyphs.

    Win32: fqSystem, which TTyGdiTextRenderer turns into ClearType as Windows lays it down
    -- see there. Rotated text is the one thing that renderer hands back to BGRA. }
  {$IF DEFINED(LCLQt5) or DEFINED(LCLQt6) or DEFINED(LCLGtk2) or DEFINED(LCLGtk3) or DEFINED(LCLCocoa)}
  Result := fqSystemClearType;
  {$ELSE}
  Result := fqSystem;
  {$ENDIF}
end;

{ Which polarity an ink is drawn in: see TTyGdiTextRenderer. }
function TyInkIsLight(const AInk: TBGRAPixel): Boolean;
begin
  Result := (AInk.red * 30 + AInk.green * 59 + AInk.blue * 11) div 100 > 128;
end;

{$IFDEF LCLWin32}
type
  { TEXT ON WINDOWS, AS WINDOWS DRAWS IT.

    Three ways to put a caption on a BGRA surface were tried against the text Windows draws in
    the same window, and each was wrong in its own way:

      fqFineAntialiasing   GDI at six times the size, box-filtered down. The hinting is done
                           for a font six times too big, so no stem lands on the pixel grid:
                           every stroke two grey pixels. Soft and light -- "blurry".
      fqSystem             GDI's grayscale antialiasing at the real size. Crisp, but GDI then
                           hints BOTH axes, and Microsoft YaHei's hinting is written for
                           ClearType, which hints only the vertical: strokes snap sideways to
                           whole pixels, their weights go uneven, the glyphs turn blocky.
                           "Ugly", and rightly.
      fqSystemClearType    the right shapes, but a SUBPIXEL mask: colour fringes on a coloured
                           or translucent surface, and BGRA's compositing of it both fringes
                           more and inks lighter than the OS's.

    What Windows draws is the third one's SHAPES -- hinted vertically only, so horizontal
    strokes are crisp and the glyph keeps its form -- at the weight ClearType gives them. This
    renderer draws exactly that: GDI renders the run in the quality the desktop asks for, the
    one a TLabel gets and any ordinary GDI program, in the ink's polarity --
    dark ink black on white, light ink white on black -- and the three subpixel coverages are
    laid down in the ink colour with the same non-gamma blend GDI uses: channel by channel
    where the surface under the pixel is opaque, as GDI lays them on a window; averaged into
    one grey where it is not, since there the colour the text ends up on is not known yet
    and a coloured edge would land on whatever shows through. (Every pixel was grey until
    #90: weight right, sharpness not -- a stem ClearType puts on two subpixels came out as
    two grey pixels, soft next to the system's own text. A control with no background of its
    own is told the colour by TTyPainter.PrepareTextGround: #200.) A desktop with ClearType off gets
    grey everywhere, as its own text is. The polarity is not a nicety: Windows weights the two
    differently under the user's ClearType contrast. At the default (1400) they cover within
    half a percent of each other; at 1200 a white-on-black line of 9pt Segoe UI inks 12% more
    than the black-on-white one, and light text drawn from the dark-on-light coverage came out
    a tenth lighter than the text Windows drew beside it.
    Measured on a line of 9pt YaHei: the ink it lays down is the ink native ClearType lays
    down (1403 against 1404 at 100%, 3697 against 3697 at 175%), and so is the share of solid
    pixels; on an opaque surface black on white and white on black, every channel of every
    pixel is the one GDI draws there.

    The quality is fqDefault, not a ClearType named here (#199). On a ClearType desktop that is
    plain ClearType; fqCleartypeNatural, asked for here until 3.0.4, moves only hinted Latin
    glyphs, so Chinese matched LCL to the pixel while a line of English differed in 1848 pixels
    and was 341 px wide against 338. On any other desktop it is what that desktop draws.

    Layout is GDI's own, and it is the layout the measuring side reports: the run is drawn by
    the very DrawText call BGRA measures it with (DT_CALCRECT dropped), on the same font in the
    same quality, so the kerning, the right-to-left reading and the mnemonic prefix a
    TextSize or TextFitInfo answer includes are in the glyphs, and a caret placed on measured
    advances sits on them. Not TCanvas.TextOut, which does not kern the pairs DrawText kerns;
    not TCanvas.TextRect, which silently renames an unnamed font 'default' -- a different
    face from the one measured, and a run a fifth wider than its caret positions. Rotated,
    textured and self-underlined text go to BGRA's own path. }
  TTyGdiTextRenderer = class(TLCLFontRenderer)
  private
    { ONE GDI bitmap the runs are drawn on, kept for every renderer (the main thread's):
      a run used to cost a fresh TBitmap and a whole-bitmap conversion to BGRA, about as
      much as drawing it. It grows in the direction a run needs, up to GdiKeptMaxPixels /
      GdiKeptMaxWidth; each run clears the part it uses and its
      coverage is read straight off the DIB. The counters are FOR THE TESTS. }
    class var GShot: TBitmap;
    class var GBitmapsMade, GOneOffs, GConversions: Integer;
    class var GForceConversion: Boolean;
    class var GQuality: TFontQuality;   { fqDefault, but for TyGdiTextQualityForTest }
  protected
    procedure UpdateFont; override;
    { The measuring side, answered for the run exactly as it is drawn. }
    function RunStyle(ARightToLeft, AShowPrefix: Boolean): TTextStyle;
    procedure InternalTextOutAngle(ADest: TBGRACustomBitmap; x, y: single;
      AOrientation: integer; sUTF8: string; c: TBGRAPixel; texture: IBGRAScanner;
      align: TAlignment; AShowPrefix: boolean = false; ARightToLeft: boolean = false); override;
  end;

  TTyCanvasAccess = class(TCanvas);
  TTyBitmapAccess = class(TBitmap);        { GetRawImageDescriptionPtr is protected }

const
  { The kept bitmap stays at most this big (24-bit: 12 MB); a run that would need more
    -- a very long unwrapped line, a huge title -- gets a bitmap of its own, freed after. }
  GdiKeptMaxPixels = 4 * 1024 * 1024;
  GdiKeptMaxWidth = 8192;

function TyGdiFlush: LongBool; stdcall; external 'gdi32' name 'GdiFlush';
function TySystemParametersInfo(uiAction, uiParam: LongWord; pvParam: Pointer;
  fWinIni: LongWord): LongBool; stdcall; external 'user32' name 'SystemParametersInfoW';

{ Whether the desktop draws its own text in ClearType: font smoothing on, and of that type.
  A user32 read of a setting the user can change at any time, which LCL does not pass on (it
  swallows WM_SETTINGCHANGE), so there is no message to refresh a kept answer with. #107:
  asking per run cost two system calls a run (a hundred microseconds and more on a slow
  machine, a tenth of a text-heavy frame), so the answer is kept for ClearTypeKeepMs and asked
  again after; TyForgetDesktopClearType drops it at once. }
const
  ClearTypeKeepMs = 1000;
var
  GClearTypeKnown: Boolean = False;
  GClearType: Boolean = False;
  GClearTypeAskedAt: QWord = 0;
  GClearTypeAsks: Integer = 0;
  GClearTypeClockShift: Int64 = 0;
  GClearTypeForced: Integer = -1;

function TyAskDesktopClearType: Boolean;
const
  SPI_GETFONTSMOOTHING = $004A;
  SPI_GETFONTSMOOTHINGTYPE = $200A;
  FE_FONTSMOOTHINGCLEARTYPE = 2;
var
  smooth: LongBool;
  kind: LongWord;
begin
  Inc(GClearTypeAsks);
  smooth := False;
  kind := 0;
  Result := TySystemParametersInfo(SPI_GETFONTSMOOTHING, 0, @smooth, 0) and smooth
    and TySystemParametersInfo(SPI_GETFONTSMOOTHINGTYPE, 0, @kind, 0)
    and (kind = FE_FONTSMOOTHINGCLEARTYPE);
end;

function TyDesktopClearType: Boolean;
var
  now: QWord;
begin
  if GClearTypeForced >= 0 then Exit(GClearTypeForced = 1);
  now := QWord(Int64(GetTickCount64) + GClearTypeClockShift);
  if not GClearTypeKnown or (now - GClearTypeAskedAt >= ClearTypeKeepMs) then
  begin
    GClearType := TyAskDesktopClearType;
    GClearTypeAskedAt := now;
    GClearTypeKnown := True;
  end;
  Result := GClearType;
end;

function TTyGdiTextRenderer.RunStyle(ARightToLeft, AShowPrefix: Boolean): TTextStyle;
begin
  { BGRA's own Win32 run style (BGRADefaultTextOutStyle, which the unit does not export):
    the one its TextSize measures every unrotated run with. }
  FillChar(Result, SizeOf(Result), 0);
  Result.SingleLine := True;
  Result.Alignment := taLeftJustify;
  Result.Layout := tlTop;
  Result.RightToLeft := ARightToLeft;
  Result.ShowPrefix := AShowPrefix;
end;

procedure TTyGdiTextRenderer.UpdateFont;
begin
  inherited UpdateFont;
  { The measuring side reads this font too: TextSize and TextFitInfo must answer in the
    advances the drawing side lays the glyphs out with. }
  FFont.Quality := GQuality;
end;

procedure TTyGdiTextRenderer.InternalTextOutAngle(ADest: TBGRACustomBitmap; x, y: single;
  AOrientation: integer; sUTF8: string; c: TBGRAPixel; texture: IBGRAScanner;
  align: TAlignment; AShowPrefix: boolean; ARightToLeft: boolean);
var
  sz: TSize;
  ofsX: Single;
  ox, oy, mx, my, w, h, px, py, dx, dy, cov, a: Integer;
  cr, cg, cb, ir, ig, ib, v: Integer;
  flags: Cardinal;
  r: TRect;
  tmp: TBitmap;
  shot: TBGRABitmap;
  row: PBGRAPixel;
  ink: TBGRAPixel;
  kept, lightInk, clearType, wrote: Boolean;
  dline, d: PBGRAPixel;
  ds: TDIBSection;
  bits, line: PByte;
  stride, bpp, nw, nh: Integer;
  bottomUp: Boolean;
begin
  if sUTF8 = '' then Exit;
  if (AOrientation mod 3600 <> 0) or (texture <> nil) or FOwnUnderline then
  begin
    inherited InternalTextOutAngle(ADest, x, y, AOrientation, sUTF8, c, texture, align,
      AShowPrefix, ARightToLeft);
    Exit;
  end;
  if c.alpha = 0 then Exit;
  { Light ink is drawn white on black, as Windows draws light text: see the class comment. }
  lightInk := TyInkIsLight(c);
  UpdateFont;
  sz := InternalTextSizeStyle(sUTF8, RunStyle(ARightToLeft, AShowPrefix), MaxLongint);
  if (sz.cx <= 0) or (sz.cy <= 0) then Exit;
  case align of
    taCenter: ofsX := sz.cx / 2;
    taRightJustify: ofsX := sz.cx;
  else
    ofsX := 0;
  end;
  { Rounded half up, as BGRA's own path places a run: a fractional pen position (a bidi
    layout advances by fractions) lands on the pixel it always did. }
  ox := Floor(x - ofsX + 0.5);
  oy := Floor(y + 0.5);
  { Room for what overhangs the advance box: an italic's lean, a swash, ClearType's bleed. }
  mx := sz.cy div 2 + 2;
  my := sz.cy div 4 + 2;
  w := sz.cx + 2 * mx;
  h := sz.cy + 2 * my;
  { The kept bitmap (GShot) grows in the direction a run needs more room and stays within
    GdiKeptMaxPixels / GdiKeptMaxWidth (it gives up height only to make room for width
    under that cap, never otherwise); only the w x h the run uses is
    cleared and read. A run too big for that, and a thread other than the main one, draw
    on a bitmap of their own, freed after, as every run once did. }
  kept := (GetCurrentThreadId = MainThreadID) and (w <= GdiKeptMaxWidth)
    and (Int64(w) * h <= GdiKeptMaxPixels);
  nw := 0;
  nh := 0;
  if kept then
  begin
    if GShot <> nil then
    begin
      nw := GShot.Width;
      nh := GShot.Height;
    end;
    { half again as much as asked, in the direction that is short: a line a little
      longer than the last does not reallocate, and a tall run after a wide one does not
      widen it }
    if nw < w then nw := Min(Max(w, nw + nw div 2), GdiKeptMaxWidth);
    if nh < h then nh := Max(h, nh + nh div 2);
    if Int64(nw) * nh > GdiKeptMaxPixels then
    begin
      { no room for the headroom: what the run needs (at most the width it has) }
      nh := Max(h, GdiKeptMaxPixels div nw);
      if Int64(nw) * nh > GdiKeptMaxPixels then
        kept := False;
    end;
  end;
  tmp := nil;
  shot := nil;
  try
    if kept then
    begin
      if GShot = nil then
      begin
        GShot := TBitmap.Create;
        GShot.PixelFormat := pf24bit;
        GShot.SetSize(nw, nh);
        Inc(GBitmapsMade);
      end
      else if (GShot.Width <> nw) or (GShot.Height <> nh) then
      begin
        GShot.SetSize(nw, nh);
        Inc(GBitmapsMade);
      end;
      tmp := GShot;
    end
    else
    begin
      tmp := TBitmap.Create;
      Inc(GOneOffs);
      tmp.PixelFormat := pf24bit;
      tmp.SetSize(w, h);
    end;
    if lightInk then tmp.Canvas.Brush.Color := clBlack else tmp.Canvas.Brush.Color := clWhite;
    tmp.Canvas.FillRect(0, 0, w, h);
    { A fresh canvas's font was born at the screen's PPI of the moment, and Assign takes
      the pixel height across only between equal PPIs (Size otherwise): the kept canvas
      is put back to that first, or a run at a changed screen PPI gets another height. }
    tmp.Canvas.Font.PixelsPerInch := ScreenInfo.PixelsPerInchY;
    tmp.Canvas.Font := FFont;
    TTyCanvasAccess(tmp.Canvas).RequiredState([csHandleValid, csFontValid]);
    SetBkMode(tmp.Canvas.Handle, TRANSPARENT);
    if lightInk then SetTextColor(tmp.Canvas.Handle, $FFFFFF) else SetTextColor(tmp.Canvas.Handle, 0);
    { The flags BGRA's BitmapTextExtentStyle measures RunStyle with, less DT_CALCRECT. }
    flags := DT_SINGLELINE or DT_NOCLIP;
    if ARightToLeft then flags := flags or DT_RTLREADING;
    if not AShowPrefix then flags := flags or DT_NOPREFIX;
    r := Rect(mx, my, w, h);
    tmp.Canvas.Changing;
    LCLIntf.DrawText(tmp.Canvas.Handle, PChar(sUTF8), Length(sUTF8), r, flags);
    tmp.Canvas.Changed;   // what TCanvas's own text calls do: the image is read back next
    { The coverage straight off the DIB section GDI drew into -- the bytes BGRA's
      conversion of the whole bitmap used to copy out, without the copy. The row length is
      the one GDI reports; the row order is LCL's own description of the DIB it made: GetObject
      answers a POSITIVE height in dsBmih as in dsBm even for the top-down DIB LCL makes
      (measured on Windows 10 19044), so the sign cannot tell. A bitmap that is not a 24-
      or 32-bit DIB has its w x h copied into a BGRA bitmap, as the conversion did. }
    bits := nil;
    stride := 0;
    bpp := 0;
    if (not GForceConversion) and (LCLIntf.GetObject(tmp.Handle, SizeOf(ds), @ds) = SizeOf(ds))
      and (ds.dsBm.bmBits <> nil) and ((ds.dsBm.bmBitsPixel = 24) or (ds.dsBm.bmBitsPixel = 32)) then
    begin
      TyGdiFlush;                          { GDI may still be batching the DrawText }
      bottomUp := TTyBitmapAccess(tmp).GetRawImageDescriptionPtr^.LineOrder = riloBottomToTop;
      bits := ds.dsBm.bmBits;
      bpp := ds.dsBm.bmBitsPixel div 8;
      stride := ds.dsBm.bmWidthBytes;
    end
    else
    begin
      Inc(GConversions);
      shot := TBGRABitmap.Create(w, h);
      shot.GetImageFromCanvas(tmp.Canvas, 0, 0);
    end;
    ink := c;
    ir := c.red;   { Integer copies: (byte - byte) of a field goes negative here }
    ig := c.green;
    ib := c.blue;
    clearType := TyDesktopClearType;
    wrote := False;
    for py := 0 to h - 1 do
    begin
      dy := oy - my + py;
      if (dy < ADest.ClipRect.Top) or (dy >= ADest.ClipRect.Bottom) then Continue;
      if bits <> nil then
      begin
        if bottomUp then
          line := bits + (ds.dsBm.bmHeight - 1 - py) * stride
        else
          line := bits + py * stride;
        row := nil;
      end
      else
      begin
        line := nil;
        row := shot.ScanLine[py];
      end;
      dline := nil;
      for px := 0 to w - 1 do
      begin
        { the three coverages: a DIB row is blue, green, red }
        if line <> nil then
        begin
          cb := line[px * bpp];
          cg := line[px * bpp + 1];
          cr := line[px * bpp + 2];
        end
        else
        begin
          cr := row[px].red;
          cg := row[px].green;
          cb := row[px].blue;
        end;
        if not lightInk then
        begin
          cr := 255 - cr;
          cg := 255 - cg;
          cb := 255 - cb;
        end;
        if (cr = 0) and (cg = 0) and (cb = 0) then Continue;
        dx := ox - mx + px;
        { An opaque surface: each coverage on its own channel, as GDI lays it on a window. }
        if clearType and (dx >= ADest.ClipRect.Left) and (dx < ADest.ClipRect.Right) then
        begin
          if dline = nil then dline := ADest.ScanLine[dy];
          d := dline + dx;
          if d^.alpha = 255 then
          begin
            v := d^.red;
            d^.red := v + (ir - v) * (cr * c.alpha div 255) div 255;
            v := d^.green;
            d^.green := v + (ig - v) * (cg * c.alpha div 255) div 255;
            v := d^.blue;
            d^.blue := v + (ib - v) * (cb * c.alpha div 255) div 255;
            wrote := True;
            Continue;
          end;
        end;
        cov := (cr + cg + cb) div 3;
        if cov > 0 then
        begin
          a := cov * c.alpha div 255;
          if a > 0 then
          begin
            ink.alpha := a;
            ADest.FastBlendPixel(dx, dy, ink);   // clipped against ClipRect there
          end;
        end;
      end;
    end;
    if wrote then
      ADest.InvalidateBitmap;   // written through ScanLine, as FastBlendPixel does after its own
  finally
    shot.Free;
    if not kept then
      tmp.Free;
  end;
end;
{$ENDIF}

function TyKeptTextBySubpixels: Boolean;
begin
  {$IFDEF LCLWin32}
  Result := TyDesktopClearType;
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

function TyKeptTextBitmap(AWidth, AHeight: Integer; AInk: TTyColor; ABySubpixels: Boolean;
  out ADrawWith: TTyColor): TBGRABitmap;
begin
  ADrawWith := AInk;
  if not ABySubpixels then
    Result := TBGRABitmap.Create(AWidth, AHeight)
  { By subpixels: the words on an opaque bitmap, where the renderer lays its three coverages down
    channel by channel, in the pure ink of AInk's polarity. Each channel then IS that coverage,
    the same three numbers the renderer would have blended the real ink with. }
  else if TyInkIsLight(TyColorToBGRA(AInk)) then
  begin
    Result := TBGRABitmap.Create(AWidth, AHeight, BGRABlack);
    ADrawWith := TyRGBA(255, 255, 255, 255);
  end
  else
  begin
    Result := TBGRABitmap.Create(AWidth, AHeight, BGRAWhite);
    ADrawWith := TyRGBA(0, 0, 0, 255);
  end;
end;

type
  { A kept text: BGRA pixels in memory of its own, with no system object behind them (#252).
    A pointer bitmap is BGRA's bitmap over memory somebody else holds -- here, this object. }
  TTyKeptText = class(TBGRAPtrBitmap)
  private
    FPixels: Pointer;
  public
    constructor CreateCopyOf(ASource: TBGRACustomBitmap);
    destructor Destroy; override;
  end;

constructor TTyKeptText.CreateCopyOf(ASource: TBGRACustomBitmap);
var
  y: Integer;
begin
  GetMem(FPixels, ASource.Width * ASource.Height * SizeOf(TBGRAPixel));
  inherited Create(ASource.Width, ASource.Height, FPixels);
  { Row by row through ScanLine on both sides: a DIB section is bottom-up, this is not. }
  for y := 0 to ASource.Height - 1 do
    Move(ASource.ScanLine[y]^, ScanLine[y]^, ASource.Width * SizeOf(TBGRAPixel));
end;

destructor TTyKeptText.Destroy;
begin
  inherited Destroy;
  FreeMem(FPixels);
end;

function TyKeptTextOf(ABitmap: TBGRABitmap): TBGRACustomBitmap;
begin
  Result := TTyKeptText.CreateCopyOf(ABitmap);
end;

procedure TyLayKeptText(ADest: TBGRABitmap; AKept: TBGRACustomBitmap; AX, AY: Integer;
  AInk: TTyColor; ABySubpixels: Boolean);
const
  { An entry that is not held by subpixels is the ink with its coverage as alpha, and the blend is
    the one a run drawn straight on the surface gets. The renderers on Windows and Cocoa lay their
    grey down without gamma, as the system's own text is. BGRA's renderer, which Qt and GTK draw
    through, blends in linear light. dmDrawWithTransparency everywhere was 16% too much ink for
    light text on dark on Windows and 15% too little for dark text on light. }
  KeptGreyBlend = {$IF DEFINED(LCLQt5) or DEFINED(LCLQt6) or DEFINED(LCLGtk2) or DEFINED(LCLGtk3)}dmDrawWithTransparency{$ELSE}dmLinearBlend{$ENDIF};
var
  c, ink: TBGRAPixel;
  lightInk, wrote: Boolean;
  clip: TRect;
  x0, x1, y0, y1, x, y, cr, cg, cb, cov, a, v, ir, ig, ib: Integer;
  s, d: PBGRAPixel;
begin
  if not ABySubpixels then
  begin
    ADest.PutImage(AX, AY, AKept, KeptGreyBlend);
    Exit;
  end;
  c := TyColorToBGRA(AInk);
  if c.alpha = 0 then Exit;
  lightInk := TyInkIsLight(c);
  clip := ADest.ClipRect;
  x0 := Max(clip.Left - AX, 0);
  x1 := Min(clip.Right - AX, AKept.Width);
  y0 := Max(clip.Top - AY, 0);
  y1 := Min(clip.Bottom - AY, AKept.Height);
  if (x0 >= x1) or (y0 >= y1) then Exit;
  ink := c;
  ir := c.red;   { Integer copies: (byte - byte) of a field goes negative here }
  ig := c.green;
  ib := c.blue;
  wrote := False;
  for y := y0 to y1 - 1 do
  begin
    s := PBGRAPixel(AKept.ScanLine[y]) + x0;
    d := PBGRAPixel(ADest.ScanLine[AY + y]) + AX + x0;
    for x := x0 to x1 - 1 do
    begin
      cr := s^.red;
      cg := s^.green;
      cb := s^.blue;
      if not lightInk then
      begin
        cr := 255 - cr;
        cg := 255 - cg;
        cb := 255 - cb;
      end;
      if (cr <> 0) or (cg <> 0) or (cb <> 0) then
      begin
        { What TTyGdiTextRenderer does with the same three numbers. }
        if d^.alpha = 255 then
        begin
          v := d^.red;
          d^.red := v + (ir - v) * (cr * c.alpha div 255) div 255;
          v := d^.green;
          d^.green := v + (ig - v) * (cg * c.alpha div 255) div 255;
          v := d^.blue;
          d^.blue := v + (ib - v) * (cb * c.alpha div 255) div 255;
          wrote := True;
        end
        else
        begin
          cov := (cr + cg + cb) div 3;
          a := cov * c.alpha div 255;
          if a > 0 then
          begin
            ink.alpha := a;
            ADest.FastBlendPixel(AX + x, AY + y, ink);
          end;
        end;
      end;
      Inc(s);
      Inc(d);
    end;
  end;
  if wrote then
    ADest.InvalidateBitmap;   // written through ScanLine, as FastBlendPixel does after its own
end;

procedure TyForgetDesktopClearType;
begin
  {$IFDEF LCLWin32}
  GClearTypeKnown := False;
  {$ENDIF}
end;

function TyDesktopClearTypeAsksForTest: Integer;
begin
  {$IFDEF LCLWin32}
  Result := GClearTypeAsks;
  {$ELSE}
  Result := 0;
  {$ENDIF}
end;

procedure TyDesktopClearTypeClockShiftForTest(AMs: Int64);
begin
  {$IFDEF LCLWin32}
  GClearTypeClockShift := AMs;
  {$ENDIF}
end;

procedure TyDesktopClearTypeForceForTest(AForce: Integer);
begin
  {$IFDEF LCLWin32}
  GClearTypeForced := AForce;
  {$ELSE}
  if AForce = 0 then ;
  {$ENDIF}
end;

function TyGdiTextBitmapsMade: Integer;
begin
  {$IFDEF LCLWin32}
  Result := TTyGdiTextRenderer.GBitmapsMade;
  {$ELSE}
  Result := 0;
  {$ENDIF}
end;

function TyGdiTextKeptBitmapForTest(out AWidth, AHeight: Integer): THandle;
begin
  AWidth := 0;
  AHeight := 0;
  Result := 0;
  {$IFDEF LCLWin32}
  if TTyGdiTextRenderer.GShot = nil then Exit;
  AWidth := TTyGdiTextRenderer.GShot.Width;
  AHeight := TTyGdiTextRenderer.GShot.Height;
  Result := TTyGdiTextRenderer.GShot.Handle;
  {$ENDIF}
end;

function TyGdiTextOneOffBitmapsForTest: Integer;
begin
  {$IFDEF LCLWin32}
  Result := TTyGdiTextRenderer.GOneOffs;
  {$ELSE}
  Result := 0;
  {$ENDIF}
end;

function TyGdiTextConversionsForTest: Integer;
begin
  {$IFDEF LCLWin32}
  Result := TTyGdiTextRenderer.GConversions;
  {$ELSE}
  Result := 0;
  {$ENDIF}
end;

procedure TyGdiTextResetForTest;
begin
  {$IFDEF LCLWin32}
  FreeAndNil(TTyGdiTextRenderer.GShot);
  {$ENDIF}
end;

procedure TyGdiTextQualityForTest(AQuality: TFontQuality);
begin
  {$IFDEF LCLWin32}
  TTyGdiTextRenderer.GQuality := AQuality;
  {$ELSE}
  if AQuality = fqDefault then ;
  {$ENDIF}
end;

procedure TyGdiTextForceConversionForTest(AOn: Boolean);
begin
  {$IFDEF LCLWin32}
  TTyGdiTextRenderer.GForceConversion := AOn;
  {$ELSE}
  if AOn then ;
  {$ENDIF}
end;

procedure TyUseTextRenderer(ABmp: TBGRABitmap);
begin
  {$IFDEF LCLWin32}
  if not (ABmp.FontRenderer is TTyGdiTextRenderer) then
    ABmp.FontRenderer := TTyGdiTextRenderer.Create;
  {$ENDIF}
  {$IFDEF LCLCocoa}
  if not (ABmp.FontRenderer is TTyCanvasTextRenderer) then
    ABmp.FontRenderer := TTyCanvasTextRenderer.Create;
  {$ENDIF}
  {$IF not defined(LCLWin32) and not defined(LCLCocoa)}
  if ABmp = nil then ;
  {$ENDIF}
end;

procedure TyConfigureTextFont(ABmp: TBGRABitmap; const AFontName: string;
  AFontSizeLogical, AWeight, APPI: Integer);
begin
  // A missing font-size (0) would render invisible text; fall back to a visible default.
  AFontSizeLogical := TyEffectiveFontSizeLogical(AFontSizeLogical);
  ABmp.FontName := TyEffectiveFontName(AFontName);
  ABmp.FontHeight := TyFontHeightPx(AFontSizeLogical, APPI);
  ABmp.FontQuality := TyTextFontQuality;
  TyUseTextRenderer(ABmp);
  ABmp.FontStyle := TyFontStylesOf(AWeight);
end;

function TyMeasureRenderedTextWidth(const AText, AFontName: string;
  AFontSizeLogical, AWeight, APPI: Integer): Integer;
var
  Meas: TBGRABitmap;
  Lines: TStringList;
  i, w: Integer;
  key: string;
  idx: Integer;
  cache: TStringList;
begin
  Result := 0;
  if AText = '' then Exit;

  { Memoised on the same key shape as TyMeasureTextBlock minus the two block-only fields
    (this one neither wraps nor stacks lines), and for the same reasons -- see the
    enumeration at TyInvalidateTextMeasureCache. Kept a SEPARATE cache from the block one
    rather than a shared key namespace: the two answer different questions on different
    rasterisers (that is the whole point of this function's header comment), and one
    namespace would need a discriminator byte doing the same job with more ways to get it
    wrong. }
  key := '';
  if TyTextMeasureCacheEnabled then
  begin
    key := TyTextMeasureKey(AText, TyEffectiveFontName(AFontName),
      TyEffectiveFontSizeLogical(AFontSizeLogical), AWeight, APPI, 0, 0);
    cache := TyTextMeasureCacheList(GRenderCache);
    idx := cache.IndexOf(key);
    if idx >= 0 then
    begin
      Inc(GMeasHits);
      Exit(Integer(PtrInt(cache.Objects[idx])));
    end;
    Inc(GMeasMisses);
  end;

  { A 1x1 surface: TextSize asks the font, never the pixels, so the bitmap never has to be
    big enough to hold the string. Allocated per call for the same reason TyMeasureTextBlock
    allocates its TBitmap per call -- a cached one would carry the last caller's font across
    a theme switch, and this is a size-FLOOR path, not a per-frame paint path. }
  Meas := TBGRABitmap.Create(1, 1);
  Lines := TStringList.Create;
  try
    TyConfigureTextFont(Meas, AFontName, AFontSizeLogical, AWeight, APPI);
    { PER LINE, then the widest -- exactly as TyMeasureTextBlock does it, and for the same
      reason: DrawText renders an authored break as two lines, so the block is as wide as its
      widest line, not as wide as the two of them laid end to end. Measuring the raw string
      here reported '你好'+LineEnding+'你好' as 48 where one '你好' is 24, which is the width
      of a button that draws two 24px lines. }
    TySplitTextLines(AText, Lines);
    for i := 0 to Lines.Count - 1 do
    begin
      if Lines[i] = '' then Continue;
      w := Meas.TextSize(Lines[i]).cx;
      if w > Result then Result := w;
    end;
  finally
    Lines.Free;
    Meas.Free;
  end;
  if Result < 0 then Result := 0;

  if TyTextMeasureCacheEnabled then
  begin
    cache := TyTextMeasureCacheList(GRenderCache);
    if cache.Count >= TY_TEXT_MEASURE_CACHE_MAX then
      TyInvalidateTextMeasureCache;
    if cache.IndexOf(key) < 0 then
      cache.AddObject(key, TObject(PtrInt(Result)));
  end;
end;

function TyColorToBGRA(c: TTyColor): TBGRAPixel;
begin
  Result := BGRA(TyRedOf(c), TyGreenOf(c), TyBlueOf(c), TyAlphaOf(c));
end;

constructor TTyPainter.Create;
begin
  inherited Create;
  FScale := 1;
end;

procedure TTyPainter.BeginPaint(ACanvas: TCanvas; const ARect: TRect; APPI: Integer;
  ARightToLeft: Boolean = False);
begin
  BeginPaintScaled(ACanvas, ARect, APPI, TyCanvasDeviceScale(ACanvas), ARightToLeft);
end;

procedure TTyPainter.BeginPaintScaled(ACanvas: TCanvas; const ARect: TRect; APPI: Integer;
  const AScale: TTyCanvasScale; ARightToLeft: Boolean = False);
begin
  FCanvas := ACanvas;
  FRect := ARect;
  FRightToLeft := ARightToLeft;
  if APPI <= 0 then
    FPPI := 96
  else
    FPPI := APPI;
  FLayoutPPI := FPPI;
  FScale := AScale.Scale;
  if FScale < 1 then FScale := 1;
  FDeviceUnits := AScale.DeviceUnits;
  FRasterDepth := 0;
  Opacity := 1.0;
  OpacityBase := 0;   // 0 alpha = "not set" -> EndPaint uses the old alpha-reduce path
  FBmp := TBGRABitmap.Create((ARect.Right - ARect.Left) * FScale, (ARect.Bottom - ARect.Top) * FScale);
  FOwnsBmp := True;
  FGroundTried := False;
  FKeptC2D := False;
  FBmp.Fill(BGRAPixelTransparent);
  if FScale > 1 then PresetCanvas2D;
end;

procedure TTyPainter.BeginPaintOn(ACanvas: TCanvas; const ARect: TRect;
  APPI: Integer; ABmp: TBGRABitmap; ARightToLeft: Boolean = False);
var
  sc: TTyCanvasScale;
  w, h: Integer;
begin
  FCanvas := ACanvas;
  FRect := ARect;
  FRightToLeft := ARightToLeft;
  if APPI <= 0 then FPPI := 96 else FPPI := APPI;
  FLayoutPPI := FPPI;
  sc := TyCanvasDeviceScale(ACanvas);
  FScale := sc.Scale;
  if FScale < 1 then FScale := 1;
  FDeviceUnits := sc.DeviceUnits;
  FRasterDepth := 0;
  Opacity := 1.0;
  OpacityBase := 0;
  FBmp := ABmp;
  { **不清空** —— 上一帧的像素正是要复用的东西;清哪一块由调用方决定。
    The caller keeps the surface at the raster size; one that does not is given it here (a
    resized surface holds nothing the frame can reuse anyway). }
  w := (ARect.Right - ARect.Left) * FScale;
  h := (ARect.Bottom - ARect.Top) * FScale;
  if (FBmp <> nil) and ((FBmp.Width <> w) or (FBmp.Height <> h)) then
    FBmp.SetSize(w, h);
  FOwnsBmp := False;
  { The surface outlives the frame, and BGRA keeps its Canvas2D -- transform and stroke
    transform -- across SetSize: note what the caller had, so that EndPaint puts it back and a
    frame at S = 1 (the window moved to a one-times screen) does not find scale(S) there. }
  FKeptC2D := (FBmp <> nil) and (FScale > 1);
  if FKeptC2D then
  begin
    FKeptMatrix := FBmp.Canvas2D.matrix;
    FKeptStrokeMatrix := FBmp.Canvas2D.strokeMatrix;
    PresetCanvas2D;
  end;
end;

procedure TTyPainter.PresetCanvas2D;
begin
  FBmp.Canvas2D.resetTransform;
  FBmp.Canvas2D.scale(FScale, FScale);
  { BGRA keeps the stroke geometry apart from the path transform: lineWidth is taken in device
    pixels through strokeMatrix, not through the matrix above. Scale it too, so a lineWidth set
    in layout pixels strokes S times as wide, as it would on an HTML canvas. }
  FBmp.Canvas2D.strokeResetTransform;
  FBmp.Canvas2D.strokeScale(FScale, FScale);
end;

procedure TTyPainter.BlitScaled(ABmp: TBGRABitmap; AOpaque: Boolean);
begin
  if FDeviceUnits then
    ABmp.Draw(FCanvas, FRect.Left * FScale, FRect.Top * FScale, AOpaque)
  else
    ABmp.Draw(FCanvas, FRect, AOpaque);
end;

function TTyPainter.GetRasterPPI: Integer;
begin
  Result := FLayoutPPI * FScale;
end;

function TTyPainter.Dev(AValue: Integer): Integer;
begin
  Result := AValue * FScale;
end;

function TTyPainter.Dev(const ARect: TRect): TRect;
begin
  Result := Rect(ARect.Left * FScale, ARect.Top * FScale, ARect.Right * FScale, ARect.Bottom * FScale);
end;

function TTyPainter.Dev(const APoint: TPoint): TPoint;
begin
  Result := Point(APoint.X * FScale, APoint.Y * FScale);
end;

function TTyPainter.RasterEnter: Boolean;
begin
  Inc(FRasterDepth);
  Result := (FRasterDepth = 1) and (FScale > 1);
  if Result then FPPI := FLayoutPPI * FScale;
end;

procedure TTyPainter.RasterLeave;
begin
  Dec(FRasterDepth);
  if FRasterDepth <= 0 then
  begin
    FRasterDepth := 0;
    FPPI := FLayoutPPI;
  end;
end;

{$IFDEF LCLWin32}
var
  GTextGroundReads: Integer = 0;

function TyGetObjectType(AObj: THandle): LongWord; stdcall; external 'gdi32' name 'GetObjectType';
function TyGetCurrentObject(ADC: THandle; AKind: LongWord): THandle; stdcall;
  external 'gdi32' name 'GetCurrentObject';
{ The system's. LCL's BitBlt sends a 32-bit DIB to its StretchMaskBlt, which does not honour the
  source DC's origin, and a graphic control paints with the parent's DC moved to it: it would read
  the parent's corner instead of what is under it. }
function TyBitBlt(ADest: THandle; AX, AY, AWidth, AHeight: Integer; ASrc: THandle;
  AXSrc, AYSrc: Integer; ARop: LongWord): LongBool; stdcall; external 'gdi32' name 'BitBlt';

{ Whether what a DC holds can come back as opaque paint. A window's DC can, and the compatible
  bitmap LCL double-buffers on. A 32-bit DIB may be someone's picture with real alpha in it, where
  a clear pixel would come back black. }
function TyCanvasHoldsOpaquePaint(ADC: HDC): Boolean;
const
  OBJ_BITMAP = 7;
  OBJ_MEMDC = 10;
var
  ds: TDIBSection;
begin
  Result := True;
  if TyGetObjectType(ADC) <> OBJ_MEMDC then Exit;
  FillChar(ds, SizeOf(ds), 0);
  if (LCLIntf.GetObject(TyGetCurrentObject(ADC, OBJ_BITMAP), SizeOf(ds), @ds) > 0)
    and (ds.dsBm.bmBits <> nil) and (ds.dsBm.bmBitsPixel = 32) then
    Result := False;
end;
{$ENDIF}

function TyTextGroundReadsForTest: Integer;
begin
  {$IFDEF LCLWin32}
  Result := GTextGroundReads;
  {$ELSE}
  Result := 0;
  {$ENDIF}
end;

procedure TTyPainter.PrepareTextGround(const ARect: TRect);
{$IFDEF LCLWin32}
var
  r: TRect;
  x, y, a: Integer;
  s, g: PBGRAPixel;
begin
  if (FBmp = nil) or (not FOwnsBmp) or (FScale <> 1) or (Opacity < 1.0)
    or not (FCanvas is TControlCanvas) then Exit;
  r := TRect.Intersect(ARect, FBmp.ClipRect);
  if (r.Left >= r.Right) or (r.Top >= r.Bottom) then Exit;
  { Every run of text comes through here, and a control with its own background must pay nothing:
    three pixels say so. One they miss only keeps its grey. }
  s := FBmp.ScanLine[(r.Top + r.Bottom) div 2];
  if (s[r.Left].alpha = 255) and (s[(r.Left + r.Right) div 2].alpha = 255)
    and (s[r.Right - 1].alpha = 255) then Exit;
  if not TyDesktopClearType then Exit;
  if not FGroundTried then
  begin
    FGroundTried := True;
    if TyCanvasHoldsOpaquePaint(FCanvas.Handle) then
    begin
      Inc(GTextGroundReads);
      FGround := TBGRABitmap.Create(FBmp.Width, FBmp.Height);
      if TyBitBlt(FGround.Canvas.Handle, 0, 0, FBmp.Width, FBmp.Height, FCanvas.Handle,
        FRect.Left, FRect.Top, SRCCOPY) then
      begin
        TyGdiFlush;
        FGround.AlphaFill(255);    { GDI leaves the alpha byte as it pleases }
      end
      else
        FreeAndNil(FGround);       { a printer, a metafile: no pixels to read }
    end;
  end;
  if FGround = nil then Exit;
  { The layer over the ground, as EndPaint lays it: nothing the layer holds changes, and only the
    words' rect turns opaque. An antialiased shape elsewhere on the layer keeps its blend. }
  for y := r.Top to r.Bottom - 1 do
  begin
    s := PBGRAPixel(FBmp.ScanLine[y]) + r.Left;
    g := PBGRAPixel(FGround.ScanLine[y]) + r.Left;
    for x := r.Left to r.Right - 1 do
    begin
      a := s^.alpha;
      if a = 0 then
        s^ := g^
      else if a < 255 then
      begin
        s^.red := g^.red + (Integer(s^.red) - g^.red) * a div 255;
        s^.green := g^.green + (Integer(s^.green) - g^.green) * a div 255;
        s^.blue := g^.blue + (Integer(s^.blue) - g^.blue) * a div 255;
        s^.alpha := 255;
      end;
      Inc(s);
      Inc(g);
    end;
  end;
  FBmp.InvalidateBitmap;   // written through ScanLine
end;
{$ELSE}
begin
  if ARect.Left = 0 then ;
end;
{$ENDIF}

procedure TTyPainter.EndPaint;
var
  baseBmp: TBGRABitmap;
  c: TBGRAPixel;
begin
  FreeAndNil(FGround);
  if FKeptC2D then
  begin
    { The two transforms only: a path the caller has open holds device points already. }
    FKeptC2D := False;
    if FBmp <> nil then
    begin
      FBmp.Canvas2D.matrix := FKeptMatrix;
      FBmp.Canvas2D.strokeMatrix := FKeptStrokeMatrix;
    end;
  end;
  if Assigned(FBmp) then
  begin
    if Assigned(FCanvas) then
    begin
      if (Opacity < 1.0) and (TyAlphaOf(OpacityBase) > 0) then
      begin
        // Dim the control TOWARD an opaque base colour (its themed parent/surface background)
        // rather than reducing the whole bitmap's alpha. A disabled control on the Win10 DWM
        // sheet-of-glass window would otherwise go semi-transparent and the glass shows through
        // (text looks blurry, background washes white, turns fully white on deactivate). Lay the
        // OPAQUE base onto the canvas first, then draw the faded content over it with the SAME
        // (non-gamma) blend as the normal path — so the dimmed pixels match the old look but the
        // result stays alpha-255, and untouched areas show the opaque base, never glass.
        c := TyColorToBGRA(OpacityBase);
        c.alpha := 255;
        baseBmp := TBGRABitmap.Create(FBmp.Width, FBmp.Height, c);
        try
          if FScale = 1 then
            baseBmp.Draw(FCanvas, FRect.Left, FRect.Top, True)
          else
            BlitScaled(baseBmp, True);
        finally
          baseBmp.Free;
        end;
        FBmp.ApplyGlobalOpacity(Round(Opacity * 255));
        if FScale = 1 then
          FBmp.Draw(FCanvas, FRect.Left, FRect.Top, False)
        else
          BlitScaled(FBmp, False);
        if FOwnsBmp then FreeAndNil(FBmp) else FBmp := nil;
        FScale := 1;
        Exit;
      end;
      if Opacity < 1.0 then
        FBmp.ApplyGlobalOpacity(Round(Opacity * 255));
      if FScale = 1 then
        FBmp.Draw(FCanvas, FRect.Left, FRect.Top, False)
      else
        BlitScaled(FBmp, False);
    end;
    if FOwnsBmp then FreeAndNil(FBmp) else FBmp := nil;
  end;
  FScale := 1;
end;

function TTyPainter.Scale(ALogical: Integer): Integer;
begin
  Result := MulDiv(ALogical, FPPI, 96);
end;

function TTyPainter.Unscale(ADevice: Integer): Integer;
begin
  // Inverse of Scale: device px -> logical px. Used when a caller has device-space
  // geometry but must hand a LOGICAL radius to FillBackground (which Scales it again).
  Result := MulDiv(ADevice, 96, FPPI);
end;

{ Measuring: deliberately OUTSIDE the raster scope, so the font is configured at the layout
  PPI and the answer is in layout pixels however large the layer is (#83). }
function TTyPainter.MeasureText(const AText, AFontName: string; AFontSizeLogical, AWeight: Integer): TSize;
begin
  Result := Size(0, 0);
  if FBmp = nil then Exit;
  // Same font configuration as DrawText, so measured size matches drawn glyphs.
  TyConfigureTextFont(FBmp, AFontName, AFontSizeLogical, AWeight, FPPI);
  { Deliberately NOT routed through the bidi layout, unlike the drawing side. Reordering a
    line does not change how wide it is, and the widgetset's own measurement already accounts
    for Arabic shaping (a joined BEH+TEH measures 31 px against 46 for the two isolated
    forms) -- so the answer is already right, and building a TBidiTextLayout for each of the
    36 MeasureText call sites would buy nothing but cost. The one visible consequence: for a
    MIXED line the layout's own UsedWidth can exceed this by a pixel or two, because it sums
    per-run widths that were each rounded. The draw clips, so the effect is bounded there. }
  Result := FBmp.TextSize(AText);
end;

procedure TTyPainter.GradientEndpoints(const ARect: TRect; AAngleDeg: Single; out P1, P2: TPointF);
var
  rad, dx, dy, cx, cy, hw, hh, t: Single;
begin
  rad := AAngleDeg * Pi / 180;
  dx := Cos(rad);
  dy := Sin(rad);
  cx := (ARect.Left + ARect.Right) / 2;
  cy := (ARect.Top + ARect.Bottom) / 2;
  hw := (ARect.Right - ARect.Left) / 2;
  hh := (ARect.Bottom - ARect.Top) / 2;
  t := Abs(dx) * hw + Abs(dy) * hh;
  P1.x := cx - dx * t;
  P1.y := cy - dy * t;
  P2.x := cx + dx * t;
  P2.y := cy + dy * t;
end;

{ Clamp a device-px corner radius to half the shorter side of its target rect. A large radius
  (e.g. a "pill" progress bar with border-radius:100 on an 18px-tall track) would otherwise
  overshoot the corner arcs into a pointed LENS shape; clamping makes it a proper rounded pill. }
function TyClampRadiusPx(ARadiusPx, AWidthPx, AHeightPx: Integer): Integer;
var m: Integer;
begin
  Result := ARadiusPx;
  if Result < 0 then Result := 0;
  m := AWidthPx;
  if AHeightPx < m then m := AHeightPx;
  m := m div 2;
  if Result > m then Result := m;
end;

procedure TTyPainter.FillBackground(const ARect: TRect; const AFill: TTyFill; ARadiusLogical: Integer;
  ABehindBorder: Boolean);
begin
  FillBackground(ARect, AFill, TyUniformCorners(ARadiusLogical), ABehindBorder);
end;

procedure TTyPainter.FillBackground(const ARect: TRect; const AFill: TTyFill; const ACorners: TTyCorners;
  ABehindBorder: Boolean);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    FillBackgroundAt(R, AFill, ACorners, ABehindBorder);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.FillBackgroundAt(const ARect: TRect; const AFill: TTyFill; const ACorners: TTyCorners;
  ABehindBorder: Boolean);
var
  r: Integer;
  { #196: BGRABitmap's antialiased shapes put pixel CENTRES on whole coordinates, so pixel L runs
    from L - 0.5 to L + 0.5. The rect covering pixels [Left, Right) is Left - 0.5 .. Right - 0.5.
    Left .. Right - 1 left every straight edge half covered: a soft fringe all round, and the
    shape a pixel smaller than asked. }
  fl, ft, fr, fb, fr2: Single;
  opts: TRoundRectangleOptions;
  px: TBGRAPixel;
  p1f, p2f: TPointF;
  grad: TBGRAGradientScanner;
  multi: TBGRAMultiGradient;
  cols: array of TBGRAPixel;
  poss: array of Single;
  i: Integer;
begin
  if FBmp = nil then Exit;
  r := ACorners.TL;
  if ACorners.TR > r then r := ACorners.TR;
  if ACorners.BR > r then r := ACorners.BR;
  if ACorners.BL > r then r := ACorners.BL;
  r := Scale(r);
  r := TyClampRadiusPx(r, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  opts := [];
  if ACorners.TL <= 0 then Include(opts, rrTopLeftSquare);
  if ACorners.TR <= 0 then Include(opts, rrTopRightSquare);
  if ACorners.BR <= 0 then Include(opts, rrBottomRightSquare);
  if ACorners.BL <= 0 then Include(opts, rrBottomLeftSquare);
  if ABehindBorder then
  begin
    fl := ARect.Left;  ft := ARect.Top;  fr := ARect.Right - 1;  fb := ARect.Bottom - 1;
    fr2 := r - 0.5;
    if fr2 < 0 then fr2 := 0;
  end
  else
  begin
    fl := ARect.Left - 0.5;  ft := ARect.Top - 0.5;  fr := ARect.Right - 0.5;  fb := ARect.Bottom - 0.5;
    fr2 := r;
  end;
  case AFill.Kind of
    tfkSolid:
      begin
        px := TyColorToBGRA(AFill.Color);
        if r <= 0 then
          FBmp.FillRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, px, dmDrawWithTransparency)
        else
          FBmp.FillRoundRectAntialias(fl, ft, fr, fb, fr2, fr2, px, opts);
      end;
    tfkNone: ;
    tfkLinearGradient:
      begin
        GradientEndpoints(ARect, AFill.GradAngleDeg, p1f, p2f);
        if TyGradientNeedsStops(AFill) then
        begin
          // v3/B1 multi-stop: build a BGRA multi-gradient from the stops. Two stops at 0 and 1
          // keep the exact 2-colour scanner below (existing themes / the golden byte-identical);
          // two stops anywhere else are placed by position too -- the 2-colour scanner spread
          // '#F00 20%, #00F 80%' over the whole sweep (#49).
          SetLength(cols, Length(AFill.GradStops));
          SetLength(poss, Length(AFill.GradStops));
          for i := 0 to High(AFill.GradStops) do
          begin
            cols[i] := TyColorToBGRA(AFill.GradStops[i].Color);
            poss[i] := AFill.GradStops[i].Pos;
          end;
          multi := TBGRAMultiGradient.Create(cols, poss, False, False);
          grad := TBGRAGradientScanner.Create(multi, gtLinear, p1f, p2f);
          try
            if r <= 0 then
              FBmp.FillRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, grad, dmDrawWithTransparency, daNearestNeighbor)
            else
              FBmp.FillRoundRectAntialias(fl, ft, fr, fb, fr2, fr2, grad, opts + [rrDefault]);
          finally
            grad.Free;
            multi.Free;
          end;
        end
        else
        begin
          grad := TBGRAGradientScanner.Create(TyColorToBGRA(AFill.GradFrom), TyColorToBGRA(AFill.GradTo), gtLinear, p1f, p2f);
          try
            if r <= 0 then
              FBmp.FillRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, grad, dmDrawWithTransparency, daNearestNeighbor)
            else
              FBmp.FillRoundRectAntialias(fl, ft, fr, fb, fr2, fr2, grad, opts + [rrDefault]);
          finally
            grad.Free;
          end;
        end;
      end;
    tfkNineSlice: NineSlice(ARect, AFill.ImagePath, AFill.SliceInsets, AFill.SliceRepeat);
    tfkImage: DrawImageFill(ARect, AFill.ImagePath, AFill.ImageMode, AFill.Blur);
  end;
end;

procedure TTyPainter.FillPointerShape(const ABody: TRect; const ACorners: TTyCorners;
  ASide: TTyPointerSide; ATipPos, AHalfBase, AHeight: Integer;
  AFillColor, ABorderColor: TTyColor; ABorderWidthLogical: Integer);
{ Canvas2D, but in the raster scope like the rect methods, not through the preset scale(S,S):
  the outline follows the pixel-index convention of StrokeBorder (Right - 1, a half-line
  inset), which a matrix would double along with everything else. So the geometry is mapped
  here and drawn with the Canvas2D transforms set aside for the call. }
var
  body: TRect;
  tip, halfBase, height: Integer;
  ctx: TBGRACanvas2D;
begin
  if FBmp = nil then Exit;
  if RasterEnter then
  begin
    body := Dev(ABody);
    tip := Dev(ATipPos);
    halfBase := Dev(AHalfBase);
    height := Dev(AHeight);
  end
  else
  begin
    body := ABody;
    tip := ATipPos;
    halfBase := AHalfBase;
    height := AHeight;
  end;
  try
    if FScale > 1 then
    begin
      ctx := FBmp.Canvas2D;
      ctx.save;
      try
        ctx.resetTransform;
        ctx.strokeResetTransform;
        FillPointerShapeAt(body, ACorners, ASide, tip, halfBase, height, AFillColor,
          ABorderColor, ABorderWidthLogical);
      finally
        ctx.restore;
      end;
    end
    else
      FillPointerShapeAt(body, ACorners, ASide, tip, halfBase, height, AFillColor,
        ABorderColor, ABorderWidthLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.FillPointerShapeAt(const ABody: TRect; const ACorners: TTyCorners;
  ASide: TTyPointerSide; ATipPos, AHalfBase, AHeight: Integer;
  AFillColor, ABorderColor: TTyColor; ABorderWidthLogical: Integer);
var
  ctx: TBGRACanvas2D;
  w: Integer;
  half: Single;

  { Emit the closed outline into ctx: the body's four rounded corners, with the pointer
    spliced into ASide's straight run. AInset shifts every edge inward by that much (0 for
    the fill, half the line width for the stroke) and carries the pointer along with it. }
  procedure BuildPath(AInset: Single);
  var
    l, t, r, b, tp: Single;
    rTL, rTR, rBR, rBL: Single;
    maxR: Integer;

    { Clamp one corner radius so two corners on the same side can never overlap. }
    function Corner(ALogical: Integer): Single;
    begin
      { The outer arc's radius less the inset, so every pass shares one outer curve. }
      Result := TyClampRadiusPx(Scale(ALogical), ABody.Right - ABody.Left, ABody.Bottom - ABody.Top) - AInset;
      if Result < 0 then Result := 0;
    end;

  begin
    l := ABody.Left + AInset;
    t := ABody.Top + AInset;
    r := ABody.Right - AInset;
    b := ABody.Bottom - AInset;
    if (r <= l) or (b <= t) then Exit;
    maxR := ACorners.TL;
    if ACorners.TR > maxR then maxR := ACorners.TR;
    if ACorners.BR > maxR then maxR := ACorners.BR;
    if ACorners.BL > maxR then maxR := ACorners.BL;
    rTL := Corner(ACorners.TL); rTR := Corner(ACorners.TR);
    rBR := Corner(ACorners.BR); rBL := Corner(ACorners.BL);
    if maxR = 0 then begin rTL := 0; rTR := 0; rBR := 0; rBL := 0; end;
    tp := ATipPos;

    ctx.beginPath;
    { Top edge, left to right. }
    ctx.moveTo(l + rTL, t);
    if ASide = tpsTop then
    begin
      ctx.lineTo(tp - AHalfBase, t);
      ctx.lineTo(tp, t - AHeight);
      ctx.lineTo(tp + AHalfBase, t);
    end;
    if rTR > 0 then ctx.arcTo(r, t, r, t + rTR, rTR) else ctx.lineTo(r, t);
    { Right edge, top to bottom. }
    if ASide = tpsRight then
    begin
      ctx.lineTo(r, tp - AHalfBase);
      ctx.lineTo(r + AHeight, tp);
      ctx.lineTo(r, tp + AHalfBase);
    end;
    if rBR > 0 then ctx.arcTo(r, b, r - rBR, b, rBR) else ctx.lineTo(r, b);
    { Bottom edge, right to left. }
    if ASide = tpsBottom then
    begin
      ctx.lineTo(tp + AHalfBase, b);
      ctx.lineTo(tp, b + AHeight);
      ctx.lineTo(tp - AHalfBase, b);
    end;
    if rBL > 0 then ctx.arcTo(l, b, l, b - rBL, rBL) else ctx.lineTo(l, b);
    { Left edge, bottom to top. }
    if ASide = tpsLeft then
    begin
      ctx.lineTo(l, tp + AHalfBase);
      ctx.lineTo(l - AHeight, tp);
      ctx.lineTo(l, tp - AHalfBase);
    end;
    if rTL > 0 then ctx.arcTo(l, t, l + rTL, t, rTL) else ctx.lineTo(l, t);
    ctx.closePath;
  end;

begin
  if FBmp = nil then Exit;
  ctx := FBmp.Canvas2D;
  w := Scale(ABorderWidthLogical);
  if (w > 0) and (TyAlphaOf(ABorderColor) <> 0) then BuildPath(0.5) else BuildPath(0);
  ctx.fillStyle(TyColorToBGRA(AFillColor));
  ctx.fill;

  if (w <= 0) or (TyAlphaOf(ABorderColor) = 0) then Exit;
  half := w / 2;
  { The pointer rides the SAME inset as the body edge, so the wedge is translated inward, not
    reshaped -- its two sides keep the slope the fill drew. }
  BuildPath(half);
  ctx.strokeStyle(TyColorToBGRA(ABorderColor));
  ctx.lineWidth := w;
  ctx.stroke;
end;

procedure TTyPainter.StrokeBorder(const ARect: TRect; ARadiusLogical, AWidthLogical: Integer; AColor: TTyColor);
begin
  StrokeBorder(ARect, TyUniformCorners(ARadiusLogical), AWidthLogical, AColor);
end;

procedure TTyPainter.StrokeBorder(const ARect: TRect; const ACorners: TTyCorners; AWidthLogical: Integer; AColor: TTyColor);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    StrokeBorderAt(R, ACorners, AWidthLogical, AColor);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.StrokeBorderAt(const ARect: TRect; const ACorners: TTyCorners; AWidthLogical: Integer; AColor: TTyColor);
var
  w, r: Integer;
  opts: TRoundRectangleOptions;
  half, rc: Single;
  px: TBGRAPixel;
  l, t, rr, b: Single;
begin
  if FBmp = nil then Exit;
  w := Scale(AWidthLogical);
  if w <= 0 then Exit;
  r := ACorners.TL;
  if ACorners.TR > r then r := ACorners.TR;
  if ACorners.BR > r then r := ACorners.BR;
  if ACorners.BL > r then r := ACorners.BL;
  r := Scale(r);
  opts := [];
  if ACorners.TL <= 0 then Include(opts, rrTopLeftSquare);
  if ACorners.TR <= 0 then Include(opts, rrTopRightSquare);
  if ACorners.BR <= 0 then Include(opts, rrBottomRightSquare);
  if ACorners.BL <= 0 then Include(opts, rrBottomLeftSquare);
  px := TyColorToBGRA(AColor);
  { #196: the line's centre, with pixel centres on whole coordinates: a border w pixels wide along
    the left edge covers pixels Left .. Left + w - 1, so its centre is Left + (w - 1) / 2. It was
    Left + w / 2, half a pixel off: a 1 px line lay half on each of two pixels, twice as wide and
    half as dark. The radius is the outer arc's, as in CSS and as the fill has it; the line runs
    half a width inside that. }
  half := (w - 1) / 2;
  l := ARect.Left + half;
  t := ARect.Top + half;
  rr := ARect.Right - 1 - half;
  b := ARect.Bottom - 1 - half;
  r := TyClampRadiusPx(r, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);   // the fill's clamped corner (no lens)
  rc := r - w / 2;
  if r <= 0 then
  begin
    { Square: whole pixels, four bars that do not overlap (RectangleAntialias softens two of the
      corner pixels, and a translucent colour would double up where lines meet). }
    FBmp.FillRect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + w, px, dmDrawWithTransparency);
    FBmp.FillRect(ARect.Left, ARect.Bottom - w, ARect.Right, ARect.Bottom, px, dmDrawWithTransparency);
    FBmp.FillRect(ARect.Left, ARect.Top + w, ARect.Left + w, ARect.Bottom - w, px, dmDrawWithTransparency);
    FBmp.FillRect(ARect.Right - w, ARect.Top + w, ARect.Right, ARect.Bottom - w, px, dmDrawWithTransparency);
  end
  else if rc <= 0 then
    FBmp.RectangleAntialias(l, t, rr, b, px, w)
  else
    FBmp.RoundRectAntialias(l, t, rr, b, rc, rc, px, w, opts);
end;

procedure TTyPainter.DrawEdge(const ARect: TRect; AWidthLogical: Integer; ATLColor, ABRColor: TTyColor);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    DrawEdgeAt(R, AWidthLogical, ATLColor, ABRColor);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawEdgeAt(const ARect: TRect; AWidthLogical: Integer; ATLColor, ABRColor: TTyColor);
var w: Integer; tl, br: TBGRAPixel;
begin
  if FBmp = nil then Exit;
  w := Scale(AWidthLogical);
  if w <= 0 then Exit;
  tl := TyColorToBGRA(ATLColor);
  br := TyColorToBGRA(ABRColor);
  // Bottom + right edges first (the dark side of a raised bevel)...
  FBmp.FillRect(ARect.Left, ARect.Bottom - w, ARect.Right, ARect.Bottom, br, dmDrawWithTransparency);
  FBmp.FillRect(ARect.Right - w, ARect.Top, ARect.Right, ARect.Bottom, br, dmDrawWithTransparency);
  // ...then top + left on top, so the light L wins the shared (TR/BL) corners.
  FBmp.FillRect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + w, tl, dmDrawWithTransparency);
  FBmp.FillRect(ARect.Left, ARect.Top, ARect.Left + w, ARect.Bottom, tl, dmDrawWithTransparency);
end;

procedure TTyPainter.DrawGlyphBitmap(const ARect: TRect; ABmp: TBGRABitmap);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    DrawGlyphBitmapAt(R, ABmp);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawGlyphBitmapAt(const ARect: TRect; ABmp: TBGRABitmap);
var x, y: Integer;
begin
  if (FBmp = nil) or (ABmp = nil) then Exit;
  x := ARect.Left + ((ARect.Right - ARect.Left) - ABmp.Width) div 2;
  y := ARect.Top + ((ARect.Bottom - ARect.Top) - ABmp.Height) div 2;
  FBmp.PutImage(x, y, ABmp, dmDrawWithTransparency);
end;

procedure TTyPainter.DropShadow(const ARect: TRect; ARadiusLogical: Integer; AColor: TTyColor; ABlurLogical: Integer; const AOffsetLogical: TPoint);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    DropShadowAt(R, ARadiusLogical, AColor, ABlurLogical, AOffsetLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DropShadowAt(const ARect: TRect; ARadiusLogical: Integer; AColor: TTyColor; ABlurLogical: Integer; const AOffsetLogical: TPoint);
var
  r, blur, ox, oy: Integer;
  shadow, blurred: TBGRABitmap;
  px: TBGRAPixel;
begin
  if FBmp = nil then
    Exit;
  r := Scale(ARadiusLogical);
  r := TyClampRadiusPx(r, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  blur := Scale(ABlurLogical);
  ox := Scale(AOffsetLogical.X);
  oy := Scale(AOffsetLogical.Y);
  px := TyColorToBGRA(AColor);
  shadow := TBGRABitmap.Create(FBmp.Width, FBmp.Height, BGRAPixelTransparent);
  try
    if r <= 0 then
      shadow.FillRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, px, dmSet)
    else
      shadow.FillRoundRectAntialias(ARect.Left, ARect.Top, ARect.Right - 1, ARect.Bottom - 1, r, r, px, [rrDefault]);
    if blur > 0 then
    begin
      blurred := shadow.FilterBlurRadial(blur, rbFast) as TBGRABitmap;
      try
        FBmp.PutImage(ox, oy, blurred, dmDrawWithTransparency);
      finally
        blurred.Free;
      end;
    end
    else
      FBmp.PutImage(ox, oy, shadow, dmDrawWithTransparency);
  finally
    shadow.Free;
  end;
end;

{ StarPath and DrawStar stay OUTSIDE the raster scope on purpose: their geometry is pure (a
  centre and radii, no pixel-index convention), so the scale(S,S) BeginPaint presets on the
  Canvas2D draws them at the device scale from layout coordinates -- which is also what lets a
  control trace StarPath and then fill or clip with its own Canvas2D calls (TTyRating). }
procedure TTyPainter.StarPath(ACx, ACy, AOuter, AInner: Double);
var
  ctx: TBGRACanvas2D;
  k: Integer;
  ang, rr: Double;
begin
  if FBmp = nil then Exit;
  ctx := FBmp.Canvas2D;
  ctx.beginPath;
  for k := 0 to 9 do
  begin
    if (k mod 2) = 0 then rr := AOuter else rr := AInner;
    { 从正上方(-90 度)起,每个顶点转 36 度,顺时针。 }
    ang := DegToRad(-90 + k * 36);
    if k = 0 then
      ctx.moveTo(ACx + rr * Cos(ang), ACy + rr * Sin(ang))
    else
      ctx.lineTo(ACx + rr * Cos(ang), ACy + rr * Sin(ang));
  end;
  ctx.closePath;
end;

procedure TTyPainter.DrawStar(const ARect: TRect; AColor: TTyColor; AFilled: Boolean);
var
  ctx: TBGRACanvas2D;
  cx, cy, outer: Double;
begin
  if FBmp = nil then Exit;
  outer := Math.Min(ARect.Right - ARect.Left, ARect.Bottom - ARect.Top) / 2;
  if outer < 2 then Exit;
  cx := (ARect.Left + ARect.Right) / 2;
  cy := (ARect.Top + ARect.Bottom) / 2;

  ctx := FBmp.Canvas2D;
  ctx.lineJoin := 'round';
  { 内半径取外半径的一半 —— 与评分控件同一比例。 }
  StarPath(cx, cy, outer, outer * 0.5);
  if AFilled then
  begin
    ctx.fillStyle(TyColorToBGRA(AColor));
    ctx.fill;
  end
  else
  begin
    ctx.lineWidth := Math.Max(1, Scale(1));
    ctx.strokeStyle(TyColorToBGRA(AColor));
    ctx.stroke;
  end;
end;

function TTyPainter.LineBoxHeight(ALineHeightLogical: Integer): Integer;
begin
  if ALineHeightLogical > 0 then
    Result := Scale(ALineHeightLogical)
  else if FBmp <> nil then
    Result := FBmp.TextSize('Ag').cy   // same reference pair the measurer uses
  else
    Result := 0;
  if Result < 1 then Result := 1;
end;

procedure TTyPainter.DrawText(const ARect: TRect; const AText, AFontName: string; AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout; AEllipsis: Boolean; AMnemonicPos: Integer = 0; ASmallCrisp: Boolean = False; AMultiLine: Boolean = False; ALineHeightLogical: Integer = 0);
var
  R: TRect;
begin
  { The only way text gets onto the layer: DrawTextLine, DrawTextLineBidi and
    DrawTextSupersampled are reached from here alone, so they receive the raster rect and
    configure their fonts at the raster PPI. The measuring side (MeasureText, TextCaretX,
    TextCharIndexAtX) stays out of the scope on purpose: it answers in layout pixels. }
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    DrawTextAt(R, AText, AFontName, AFontSizeLogical, AWeight, AColor, AHAlign, AVAlign,
      AEllipsis, AMnemonicPos, ASmallCrisp, AMultiLine, ALineHeightLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawTextAt(const ARect: TRect; const AText, AFontName: string; AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout; AEllipsis: Boolean; AMnemonicPos: Integer; ASmallCrisp: Boolean; AMultiLine: Boolean; ALineHeightLogical: Integer);
var
  Lines: TStringList;
  i, lineH, blockH, yOff, boxH: Integer;
  LineRect: TRect;
begin
  if FBmp = nil then
    Exit;
  if not AMultiLine then
  begin
    DrawTextLine(ARect, AText, AFontName, AFontSizeLogical, AWeight, AColor,
      AHAlign, AVAlign, AEllipsis, AMnemonicPos, ASmallCrisp);
    Exit;
  end;
  Lines := TStringList.Create;
  try
    TySplitTextLines(AText, Lines);
    if Lines.Count <= 1 then
    begin
      { Nothing to lay out: take the untouched single-line path, mnemonic underline and all,
        so opting into multi-line never changes how an ordinary caption is drawn. }
      DrawTextLine(ARect, AText, AFontName, AFontSizeLogical, AWeight, AColor,
        AHAlign, AVAlign, AEllipsis, AMnemonicPos, ASmallCrisp);
      Exit;
    end;
    // The line box has to be known before the block can be anchored, and it comes from the
    // font unless the theme overrode it -- so configure the font first, then ask.
    TyConfigureTextFont(FBmp, AFontName, AFontSizeLogical, AWeight, FPPI);
    lineH := LineBoxHeight(ALineHeightLogical);
    blockH := Lines.Count * lineH;
    boxH := ARect.Bottom - ARect.Top;
    { AVAlign anchors the WHOLE block, not each line — the way a paragraph moves as one
      thing. Never negative: a block taller than its box starts at the top and loses its
      tail, which is the same "the bottom is what disappears" behaviour a single clipped
      line has, rather than losing the first line instead. }
    case AVAlign of
      tlCenter: yOff := (boxH - blockH) div 2;
      tlBottom: yOff := boxH - blockH;
    else
      yOff := 0;   // tlTop
    end;
    if yOff < 0 then yOff := 0;
    for i := 0 to Lines.Count - 1 do
    begin
      LineRect := Rect(ARect.Left, ARect.Top + yOff + i * lineH,
        ARect.Right, ARect.Top + yOff + (i + 1) * lineH);
      if LineRect.Top >= ARect.Bottom then Break;
      { tlCenter INSIDE the line box: the block is already positioned, so each line only has
        to sit in the middle of its own box — which is where extra leading from a themed
        --line-height goes, half above and half below. }
      DrawTextLine(LineRect, Lines[i], AFontName, AFontSizeLogical, AWeight, AColor,
        AHAlign, tlCenter, AEllipsis, 0, ASmallCrisp);
    end;
  finally
    Lines.Free;
  end;
end;

procedure TTyPainter.DrawTextLine(const ARect: TRect; const AText, AFontName: string;
  AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment;
  AVAlign: TTextLayout; AEllipsis: Boolean; AMnemonicPos: Integer; ASmallCrisp: Boolean);
var
  style: TTextStyle;
  s: string;
  full: TSize;
  px: TBGRAPixel;
  beforeW, charW, ux, uy, uth: Integer;
  rtl: Boolean;
begin
  if FBmp = nil then
    Exit;
  { MIRRORING, resolved once for all four ways out of this function: the supersampled
    twin below, style.Alignment, the mnemonic-underline case, and the bidi path's
    BuildLineLayout. AHAlign arrives LOGICAL (see BeginPaint) and leaves physical, so
    everything downstream of here reads a side, never a direction, and the three
    placements cannot drift apart. BidiFlipAlignment (controls.pp:2922) is a two-row
    lookup: left<->right, taCenter fixed. FRightToLeft = False is the identity row, which
    is why every existing caller stays byte-identical.

    Note this is layout direction, NOT script direction -- `rtl` just below is a different
    question (does the STRING carry right-to-left codepoints), answered per caption. An
    Arabic label on a left-to-right form still reorders its words; a Latin label on a
    right-to-left form still moves to the right edge. }
  AHAlign := BidiFlipAlignment(AHAlign, FRightToLeft);
  { Asked ONCE, of the caption rather than of the ellipsised prefix: this is the question
    "is this a bidirectional caption at all", and a truncation that happens to drop the last
    Arabic word does not turn it into a Latin one. Everything below reads the answer. }
  rtl := TyTextHasRTL(AText);
  {$IF defined(LINUX) or defined(DARWIN)}
  // On Linux/macOS, BGRABitmap's LCL renderer drops fqFineAntialiasing to single-pass
  // fqSystem for text taller than ~13px (bgratext.pas SYSTEM_RENDERER_IS_FINE), so small
  // bold glyphs come out soft/blurry -- unlike Windows, where it always supersamples. For
  // callers that ask for crisp small text (the button badge) we supersample ourselves. Skips
  // the ellipsis/mnemonic features (the badge uses neither); only compiled where it's needed,
  // so Windows/headless keep the exact original path (and the pixel goldens stay byte-identical).
  // Right-to-left text is skipped too: the supersampler is a bare TextRect at 3x, so it
  // carries the same implicit left-to-right paragraph base the ordinary path had. Legible
  // beats crisp, and the only caller (the button badge) draws digits.
  if ASmallCrisp and not AEllipsis and (AMnemonicPos = 0) and not rtl then
  begin
    DrawTextSupersampled(ARect, AText, AFontName, AFontSizeLogical, AWeight, AColor, AHAlign, AVAlign);
    Exit;
  end;
  {$ENDIF}
  px := TyColorToBGRA(AColor);
  TyConfigureTextFont(FBmp, AFontName, AFontSizeLogical, AWeight, FPPI);
  s := AText;
  if AEllipsis then
    { Cut by CODEPOINT, never by byte (a byte cut halves a CJK character and the renderer draws
      a '?'), and in a bounded number of measurements: see TyEllipsisFit. That is the one path
      nearly every control's text goes through -- title-bar captions, button labels, list rows,
      tab headers, tree cells. }
    s := TyEllipsisFit(FBmp, AText, ARect.Right - ARect.Left);
  if rtl then
  begin
    { The mnemonic is dropped for an ellipsised caption here for the same reason the legacy
      path drops it below: the underline would land on a '.' or on a glyph that moved. }
    if s = AText then
      DrawTextLineBidi(ARect, s, AColor, AHAlign, AVAlign, AMnemonicPos)
    else
      DrawTextLineBidi(ARect, s, AColor, AHAlign, AVAlign, 0);
    Exit;
  end;
  style := Default(TTextStyle);
  style.Alignment := AHAlign;
  style.Layout := AVAlign;
  style.SingleLine := True;
  style.Clipping := True;
  PrepareTextGround(ARect);
  FBmp.TextRect(ARect, ARect.Left, ARect.Top, s, style, px);
  // Mnemonic underline: a thin line under the AMnemonicPos-th char (1-based), placed by
  // reusing the same alignment the text was drawn with. Skipped when the text was ellipsis-
  // truncated (s <> AText), so the underline never lands on a '.' or a shifted glyph.
  if (AMnemonicPos >= 1) and (AMnemonicPos <= Length(s)) and (s = AText) then
  begin
    full := FBmp.TextSize(s);
    beforeW := FBmp.TextSize(Copy(s, 1, AMnemonicPos - 1)).cx;
    charW := FBmp.TextSize(Copy(s, AMnemonicPos, 1)).cx;
    case AHAlign of
      taCenter:       ux := ARect.Left + ((ARect.Right - ARect.Left) - full.cx) div 2;
      taRightJustify: ux := ARect.Right - full.cx;
    else
      ux := ARect.Left;
    end;
    Inc(ux, beforeW);
    case AVAlign of
      tlTop:    uy := ARect.Top + full.cy;
      tlBottom: uy := ARect.Bottom;
    else
      uy := ARect.Top + ((ARect.Bottom - ARect.Top) + full.cy) div 2;
    end;
    uth := Scale(1);
    if uth < 1 then uth := 1;
    Dec(uy, uth);
    FBmp.FillRect(ux, uy, ux + charW, uy + uth, px, dmDrawWithTransparency);
  end;
end;

function TTyPainter.BuildLineLayout(const ARect: TRect; const AText: string;
  AHAlign: TAlignment; AVAlign: TTextLayout): TBidiTextLayout;
var
  x, y, w, h: Integer;
begin
  Result := nil;
  if (FBmp = nil) or (AText = '') then Exit;
  { fbmAuto = resolve the paragraph direction from the first strong character, which is what
    "the user typed an Arabic sentence" means. Still deliberately NOT the control's BiDiMode:
    that one answers "which way does this FORM read", which is the question BeginPaint's
    ARightToLeft carries and AHAlign already encodes -- a different question from "which way
    does this SENTENCE read", and conflating them would swap the halves of a Latin caption on
    a right-to-left form. }
  Result := TBidiTextLayout.Create(FBmp.FontRenderer, AText);
  { AvailableWidth is deliberately LEFT UNSET (BGRA reads that as "infinite"), for two
    reasons that happen to be the same reason. It stops the layout from word-wrapping -- this
    is the SINGLE-line path, and the callers that wrap have already wrapped, CJK-aware, in
    TyWrapTextCJK. And it makes the layout's own box exactly as wide as the text, so its
    ParagraphAlignment has nothing left to do and cannot quietly right-align a right-to-left
    paragraph on us. That matters: right-aligning it would be the MIRRORING half of the job,
    and mirroring is now a decision the CONTROL makes and passes down (BeginPaint's
    ARightToLeft, already applied to AHAlign by the time it gets here) -- not something the
    text layout is allowed to infer from the script it happens to be holding. Those two
    answers differ for every Arabic caption on a left-to-right form. So the caller's AHAlign
    stays the only thing that decides where the block sits. Anchor it here, exactly as the
    legacy path anchors a TextRect.
    If a caller ever needs AvailableWidth, it must pin ParagraphAlignment to btaLeftJustify
    at the same time, or that decision changes underneath every control at once. }
  w := Ceil(Result.UsedWidth);
  h := Ceil(Result.TotalTextHeight);
  case AHAlign of
    taCenter:       x := ARect.Left + ((ARect.Right - ARect.Left) - w) div 2;
    taRightJustify: x := ARect.Right - w;
  else
    x := ARect.Left;
  end;
  case AVAlign of
    tlCenter: y := ARect.Top + ((ARect.Bottom - ARect.Top) - h) div 2;
    tlBottom: y := ARect.Bottom - h;
  else
    y := ARect.Top;
  end;
  Result.TopLeft := PointF(x, y);
end;

{ The visual x-span of ONE codepoint of a laid-out line.

  GetCaret alone cannot answer this. Where a left-to-right run meets a right-to-left one,
  a single character index has TWO screen positions, and BGRA resolves the ambiguity towards
  the run that ENDS at that index. So asking it for both edges of the character just AFTER a
  boundary returns the same x twice and the span comes out empty -- which is exactly how the
  mnemonic underline first went missing. Locate the part the codepoint lives in and take
  that part's own end carets when the index sits on its edge. }
function BidiCharSpan(ALayout: TBidiTextLayout; ACharIndex: Integer;
  out AX1, AX2, ABottom: Single): Boolean;

  function EdgeX(APart, AIndex: Integer): Single;
  begin
    if AIndex <= ALayout.PartStartIndex[APart] then
      Result := ALayout.PartStartCaret[APart].Top.x
    else if AIndex >= ALayout.PartEndIndex[APart] then
      Result := ALayout.PartEndCaret[APart].Top.x
    else
      Result := ALayout.GetCaret(AIndex).Top.x;   // strictly inside a part: unambiguous
  end;

var
  i: Integer;
  t: Single;
begin
  Result := False;
  AX1 := 0; AX2 := 0; ABottom := 0;
  for i := 0 to ALayout.PartCount - 1 do
    if (ACharIndex >= ALayout.PartStartIndex[i]) and (ACharIndex < ALayout.PartEndIndex[i]) then
    begin
      AX1 := EdgeX(i, ACharIndex);
      AX2 := EdgeX(i, ACharIndex + 1);
      { A caret inside a right-to-left run advances LEFTWARDS, so the second edge is the
        smaller x. Take the span, not the signed difference. }
      if AX2 < AX1 then begin t := AX1; AX1 := AX2; AX2 := t; end;
      ABottom := ALayout.PartRectF[i].Bottom;
      Exit(True);
    end;
end;

procedure TTyPainter.DrawTextLineBidi(const ARect: TRect; const AText: string;
  AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout; AMnemonicPos: Integer);
var
  lay: TBidiTextLayout;
  ux, uy, uth, uw, cp: Integer;
  oldClip: TRect;
  px: TBGRAPixel;
  x1, x2, bottom: Single;
begin
  lay := BuildLineLayout(ARect, AText, AHAlign, AVAlign);
  if lay = nil then Exit;
  try
    px := TyColorToBGRA(AColor);
    { TextRect clipped for us (style.Clipping); the layout does not, so a caption wider than
      its box would paint over the control next to it. }
    oldClip := FBmp.ClipRect;
    FBmp.ClipRect := TRect.Intersect(oldClip, ARect);
    try
      PrepareTextGround(ARect);
      lay.DrawText(FBmp, px);
      { Mnemonic underline. The legacy arithmetic -- measure the bytes BEFORE the mnemonic,
        add that to the block's left edge -- assumes the glyphs come out in the order the
        bytes went in, which is precisely what stops being true here: in "<arabic> &Save"
        the S displays at the far LEFT and the old sum put its underline a whole word to the
        right. Ask the layout where that character actually landed instead. }
      if (AMnemonicPos >= 1) and (AMnemonicPos <= Length(AText)) then
      begin
        cp := UTF8Length(Copy(AText, 1, AMnemonicPos - 1));   // bytes before -> chars before
        if BidiCharSpan(lay, cp, x1, x2, bottom) then
        begin
          ux := Round(x1);
          uw := Round(x2 - x1);
          uth := Scale(1);
          if uth < 1 then uth := 1;
          uy := Round(bottom) - uth;
          if uw > 0 then
            FBmp.FillRect(ux, uy, ux + uw, uy + uth, px, dmDrawWithTransparency);
        end;
      end;
    finally
      FBmp.ClipRect := oldClip;
    end;
  finally
    lay.Free;
  end;
end;

function TTyPainter.TextCaretX(const ARect: TRect; const AText, AFontName: string;
  AFontSizeLogical, AWeight: Integer; AHAlign: TAlignment; ACharIndex: Integer): Integer;
var
  lay: TBidiTextLayout;
begin
  Result := ARect.Left;
  if FBmp = nil then Exit;
  TyConfigureTextFont(FBmp, AFontName, AFontSizeLogical, AWeight, FPPI);
  { The SAME flip DrawTextLine applies, for the reason this pair exists at all: a caret that
    answered from an unmirrored block would point at a glyph that is no longer there. }
  lay := BuildLineLayout(ARect, AText, BidiFlipAlignment(AHAlign, FRightToLeft), tlTop);
  if lay = nil then Exit;
  try
    if ACharIndex < 0 then ACharIndex := 0;
    if ACharIndex > lay.CharCount then ACharIndex := lay.CharCount;
    Result := Round(lay.GetCaret(ACharIndex).Top.x);
  finally
    lay.Free;
  end;
end;

function TTyPainter.TextCharIndexAtX(const ARect: TRect; const AText, AFontName: string;
  AFontSizeLogical, AWeight: Integer; AHAlign: TAlignment; AX: Integer): Integer;
var
  lay: TBidiTextLayout;
begin
  Result := 0;
  if FBmp = nil then Exit;
  TyConfigureTextFont(FBmp, AFontName, AFontSizeLogical, AWeight, FPPI);
  { See TextCaretX: the inverse query must be built on the block the DRAW produced. }
  lay := BuildLineLayout(ARect, AText, BidiFlipAlignment(AHAlign, FRightToLeft), tlTop);
  if lay = nil then Exit;
  try
    { Probed at the vertical middle of the line the layout actually produced, not of ARect:
      a one-line layout anchored at the top of a tall box would otherwise be probed below
      its own glyphs. }
    Result := lay.GetCharIndexAt(PointF(AX, lay.TopLeft.y + lay.TotalTextHeight / 2));
  finally
    lay.Free;
  end;
end;

{$IF defined(LINUX) or defined(DARWIN)}
procedure TTyPainter.DrawTextSupersampled(const ARect: TRect; const AText, AFontName: string;
  AFontSizeLogical, AWeight: Integer; AColor: TTyColor; AHAlign: TAlignment; AVAlign: TTextLayout);
const
  FACTOR = 3;  // matches BGRA's own Windows supersample factor
var
  w, h: Integer;
  hi: TBGRABitmap;
  lo: TBGRACustomBitmap;
  style: TTextStyle;
  px: TBGRAPixel;
begin
  if (FBmp = nil) or (AText = '') then Exit;
  w := ARect.Right - ARect.Left;
  h := ARect.Bottom - ARect.Top;
  if (w <= 0) or (h <= 0) then Exit;
  px := TyColorToBGRA(AColor);
  // Rasterize the glyphs at FACTOR x the device size: even after BGRA downgrades to fqSystem,
  // big glyphs come out crisp; downscaling them yields smooth grayscale AA (no ClearType colour
  // fringe on the accent pill) -- exactly the supersample BGRA itself applies on Windows.
  hi := TBGRABitmap.Create(w * FACTOR, h * FACTOR);
  try
    hi.Fill(BGRAPixelTransparent);
    TyConfigureTextFont(hi, AFontName, AFontSizeLogical, AWeight, FPPI * FACTOR);
    style := Default(TTextStyle);
    style.Alignment := AHAlign;
    style.Layout := AVAlign;
    style.SingleLine := True;
    style.Clipping := False;
    hi.TextRect(Rect(0, 0, hi.Width, hi.Height), 0, 0, AText, style, px);
    hi.ResampleFilter := rfBestQuality;
    lo := hi.Resample(w, h, rmFineResample);
    try
      FBmp.PutImage(ARect.Left, ARect.Top, lo, dmDrawWithTransparency);
    finally
      lo.Free;
    end;
  finally
    hi.Free;
  end;
end;
{$ENDIF}

procedure TTyPainter.DrawGlyph(const ARect: TRect; AGlyph: TTyGlyphKind; AColor: TTyColor; AThicknessLogical: Integer; APadLogical: Integer = 4);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    DrawGlyphAt(R, AGlyph, AColor, AThicknessLogical, APadLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawGlyphAt(const ARect: TRect; AGlyph: TTyGlyphKind; AColor: TTyColor; AThicknessLogical: Integer; APadLogical: Integer);
var
  px: TBGRAPixel;
  th: Single;
  pad: Integer;
  l, t, r, b, cx, cy, w, h, m: Single;

  { #196: the centre a straight stroke th wide needs to cover whole pixels. }
  function Snap(C: Single): Single;
  begin
    Result := Round(C - (th - 1) / 2) + (th - 1) / 2;
  end;

begin
  if FBmp = nil then
    Exit;
  px := TyColorToBGRA(AColor);
  th := Scale(AThicknessLogical);
  if th < 1 then
    th := 1;
  pad := Scale(APadLogical);
  l := ARect.Left + pad;
  t := ARect.Top + pad;
  r := ARect.Right - 1 - pad;
  b := ARect.Bottom - 1 - pad;
  cx := (l + r) / 2;
  cy := (t + b) / 2;
  w := r - l;
  h := b - t;
  m := w;
  if h < m then
    m := h;
  case AGlyph of
    tgClose:
      begin
        FBmp.DrawLineAntialias(l, t, r, b, px, th, True);
        FBmp.DrawLineAntialias(r, t, l, b, px, th, True);
      end;
    tgMinimize:
      FBmp.DrawLineAntialias(l, Snap(cy), r, Snap(cy), px, th, True);
    tgMaximize:
      FBmp.RectangleAntialias(l, t, r, b, px, th);
    tgRestore:
      begin
        FBmp.RectangleAntialias(l, t + h * 0.25, r - w * 0.25, b, px, th);
        FBmp.DrawPolyLineAntialias([PointF(l + w * 0.25, t + h * 0.25),
          PointF(l + w * 0.25, t), PointF(r, t), PointF(r, b - h * 0.25),
          PointF(r - w * 0.25, b - h * 0.25)], px, th);
      end;
    tgCheck:
      FBmp.DrawPolyLineAntialias([PointF(l, cy), PointF(l + w * 0.35, b),
        PointF(r, t)], px, th);
    tgCheckIndeterminate:
      // centered filled square (Windows indeterminate look); m = min(w,h) from the setup vars
      FBmp.FillRectAntialias(Round(cx - m * 0.28) - 0.5, Round(cy - m * 0.28) - 0.5,
        Round(cx + m * 0.28) + 0.5, Round(cy + m * 0.28) + 0.5, px);
    tgRadioDot:
      FBmp.FillEllipseAntialias(cx, cy, m * 0.3, m * 0.3, px);
    tgChevronDown:
      FBmp.DrawPolyLineAntialias([PointF(l, t + h * 0.3),
        PointF(cx, b - h * 0.2), PointF(r, t + h * 0.3)], px, th);
    tgChevronRight:
      { Right-pointing chevron (>) — apex on the right, arms going up-left and
        down-left from the vertical centre. Mirrors tgChevronDown rotated 90°. }
      FBmp.DrawPolyLineAntialias([PointF(l + w * 0.3, t),
        PointF(r - w * 0.2, cy), PointF(l + w * 0.3, b)], px, th);
    tgChevronLeft:
      { The exact reflection of tgChevronRight about the glyph box's vertical centre line
        (x -> l + r - x), written out rather than derived so the two stay one shape: a
        mirrored control must draw the SAME chevron its unmirrored twin draws, and a second
        set of hand-picked coefficients is a second thing to drift. }
      FBmp.DrawPolyLineAntialias([PointF(r - w * 0.3, t),
        PointF(l + w * 0.2, cy), PointF(r - w * 0.3, b)], px, th);
    tgChevronUp:
      { tgChevronDown reflected about the box's horizontal centre line (y -> t + b - y). }
      FBmp.DrawPolyLineAntialias([PointF(l, b - h * 0.3),
        PointF(cx, t + h * 0.2), PointF(r, b - h * 0.3)], px, th);
    tgArrowUp:
      begin
        FBmp.DrawLineAntialias(Snap(cx), b, Snap(cx), t, px, th, True);
        FBmp.DrawPolyLineAntialias([PointF(l + w * 0.25, t + h * 0.35),
          PointF(Snap(cx), t), PointF(r - w * 0.25, t + h * 0.35)], px, th);
      end;
    tgArrowDown:
      begin
        FBmp.DrawLineAntialias(Snap(cx), t, Snap(cx), b, px, th, True);
        FBmp.DrawPolyLineAntialias([PointF(l + w * 0.25, b - h * 0.35),
          PointF(Snap(cx), b), PointF(r - w * 0.25, b - h * 0.35)], px, th);
      end;
    tgArrowLeft:
      begin
        FBmp.DrawLineAntialias(r, Snap(cy), l, Snap(cy), px, th, True);
        FBmp.DrawPolyLineAntialias([PointF(l + w * 0.35, t + h * 0.25),
          PointF(l, Snap(cy)), PointF(l + w * 0.35, b - h * 0.25)], px, th);
      end;
    tgArrowRight:
      begin
        FBmp.DrawLineAntialias(l, Snap(cy), r, Snap(cy), px, th, True);
        FBmp.DrawPolyLineAntialias([PointF(r - w * 0.35, t + h * 0.25),
          PointF(r, Snap(cy)), PointF(r - w * 0.35, b - h * 0.25)], px, th);
      end;
    { Filled triangles. Base m, height 0.6*m -- the 5:3 proportion the Windows spin part uses,
      kept as a ratio so the shape is the same at every density instead of a fixed 5x3 that
      would vanish on a 200% display. Centred on the glyph box, so a caller that squares its
      button half (TySquareGlyphBox) gets the same triangle up and down. }
    { #196: the flat side lies on a pixel boundary (Round(..) + 0.5, pixel centres being whole):
      anywhere else that whole row is partly covered and the triangle's foot looks soft. }
    tgTriangleUp:
      FBmp.FillPolyAntialias([PointF(cx, cy - m * 0.3),
        PointF(cx + m * 0.5, Round(cy + m * 0.3 - 0.5) + 0.5),
        PointF(cx - m * 0.5, Round(cy + m * 0.3 - 0.5) + 0.5)], px);
    tgTriangleDown:
      FBmp.FillPolyAntialias([PointF(cx, cy + m * 0.3),
        PointF(cx - m * 0.5, Round(cy - m * 0.3 - 0.5) + 0.5),
        PointF(cx + m * 0.5, Round(cy - m * 0.3 - 0.5) + 0.5)], px);
    tgTriangleLeft:
      FBmp.FillPolyAntialias([PointF(cx - m * 0.3, cy),
        PointF(Round(cx + m * 0.3 - 0.5) + 0.5, cy - m * 0.5),
        PointF(Round(cx + m * 0.3 - 0.5) + 0.5, cy + m * 0.5)], px);
    tgTriangleRight:
      FBmp.FillPolyAntialias([PointF(cx + m * 0.3, cy),
        PointF(Round(cx - m * 0.3 - 0.5) + 0.5, cy + m * 0.5),
        PointF(Round(cx - m * 0.3 - 0.5) + 0.5, cy - m * 0.5)], px);
    tgDialogLauncher:
      begin
        // Office group dialog-launcher: a diagonal arrow into the bottom-right corner.
        FBmp.DrawLineAntialias(l, t, r, b, px, th, True);
        FBmp.DrawPolyLineAntialias([PointF(r - w * 0.5, b), PointF(r, b),
          PointF(r, b - h * 0.5)], px, th);
      end;
    { Status marks. All four sit on the SAME m-based circle/triangle so a row of alerts lines up
      optically whatever the type. Closed outlines are drawn as poly-LINES with the first point
      repeated (the painter has no closed-polygon stroke). }
    tgInfo:
      begin
        FBmp.EllipseAntialias(cx, cy, m * 0.5, m * 0.5, px, th);
        FBmp.FillEllipseAntialias(cx, cy - m * 0.26, th * 0.6, th * 0.6, px);   // the tittle
        FBmp.DrawLineAntialias(cx, cy - m * 0.06, cx, cy + m * 0.27, px, th, True);
      end;
    tgSuccess:
      begin
        FBmp.EllipseAntialias(cx, cy, m * 0.5, m * 0.5, px, th);
        FBmp.DrawPolyLineAntialias([PointF(cx - m * 0.23, cy + m * 0.02),
          PointF(cx - m * 0.06, cy + m * 0.19), PointF(cx + m * 0.24, cy - m * 0.19)], px, th);
      end;
    tgWarning:
      begin
        // A triangle, not a ring — the one shape that reads as "warning" at 16px without colour.
        FBmp.DrawPolyLineAntialias([PointF(cx, t), PointF(r, b), PointF(l, b), PointF(cx, t)], px, th);
        FBmp.DrawLineAntialias(cx, t + h * 0.34, cx, t + h * 0.66, px, th, True);
        FBmp.FillEllipseAntialias(cx, t + h * 0.82, th * 0.6, th * 0.6, px);
      end;
    tgError:
      begin
        FBmp.EllipseAntialias(cx, cy, m * 0.5, m * 0.5, px, th);
        FBmp.DrawLineAntialias(cx - m * 0.19, cy - m * 0.19, cx + m * 0.19, cy + m * 0.19, px, th, True);
        FBmp.DrawLineAntialias(cx + m * 0.19, cy - m * 0.19, cx - m * 0.19, cy + m * 0.19, px, th, True);
      end;
    tgNone: ;   // nothing to draw (#129)
  end;
end;

procedure TTyPainter.DrawDropChevron(const AZoneRect: TRect; AColor: TTyColor; ASizeLogical: Integer);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(AZoneRect) else R := AZoneRect;
  try
    DrawDropChevronAt(R, AColor, ASizeLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawDropChevronAt(const AZoneRect: TRect; AColor: TTyColor; ASizeLogical: Integer);
begin
  DrawChevronAt(AZoneRect, tgChevronDown, AColor, ASizeLogical);
end;

procedure TTyPainter.DrawChevron(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(AZoneRect) else R := AZoneRect;
  try
    DrawChevronAt(R, AKind, AColor, ASizeLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawNavArrow(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(AZoneRect) else R := AZoneRect;
  try
    DrawNavArrowAt(R, AKind, AColor, ASizeLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawNavArrowAt(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer);
var
  len, head, th, zx, zy, tx, ty: Single;
  dx, dy, m, ox, oy: Integer;
  px, solid: TBGRAPixel;
  layer: TBGRABitmap;
begin
  if FBmp = nil then Exit;
  px := TyColorToBGRA(AColor);
  if px.alpha = 0 then Exit;
  len := Scale(ASizeLogical);
  if len < 6 then len := 6;
  { Whole pixels back and out, so the arms cross a pixel centre on every row, as the
    chevron's do. }
  head := Round(len * 5 / 12);
  th := len / 8;
  if th < 1 then th := 1;
  case AKind of
    tgArrowRight: begin dx := 1;  dy := 0;  end;
    tgArrowUp:    begin dx := 0;  dy := -1; end;
    tgArrowDown:  begin dx := 0;  dy := 1;  end;
  else
    begin dx := -1; dy := 0; end;
  end;
  { The zone's centre in BGRA's coordinates, where a pixel's CENTRE is the whole number (see
    DrawChevronAt). The tip is half the length ahead of it, rounded onto a pixel centre the
    same way on both sides of a .5; the axis lies on a pixel centre too, so the shaft is
    one full row with the same fringe above and below, and the two arms are each other's
    reflection. }
  zx := (AZoneRect.Left + AZoneRect.Right - 1) / 2;
  zy := (AZoneRect.Top + AZoneRect.Bottom - 1) / 2;
  tx := Floor(zx + dx * len / 2 + 0.5);
  ty := Floor(zy + dy * len / 2 + 0.5);
  { Shaft and head are two strokes that share the tip. Drawn one over the other in an ink
    that is not opaque -- and this mark's ink is the chevrons', which is not -- the tip would
    be inked twice and stand out darker. So they are drawn solid on a layer of their own,
    and the layer is laid down once at the ink's alpha. }
  m := Ceil(th) + 2;
  ox := Round(tx) - Round(len) - m;
  oy := Round(ty) - Round(len) - m;
  layer := TBGRABitmap.Create(2 * (Round(len) + m) + 1, 2 * (Round(len) + m) + 1);
  try
    solid := px;
    solid.alpha := 255;
    layer.JoinStyle := pjsRound;
    layer.LineCap := pecRound;
    layer.DrawPolyLineAntialias([PointF(tx - dx * len - ox, ty - dy * len - oy),
      PointF(tx - ox, ty - oy)], solid, th, True);
    layer.DrawPolyLineAntialias([
      PointF(tx - dx * head - dy * head - ox, ty - dy * head + dx * head - oy),
      PointF(tx - ox, ty - oy),
      PointF(tx - dx * head + dy * head - ox, ty - dy * head - dx * head - oy)], solid, th, True);
    FBmp.PutImage(ox, oy, layer, dmDrawWithTransparency, px.alpha);
  finally
    layer.Free;
  end;
end;

procedure TTyPainter.DrawChevronAt(const AZoneRect: TRect; AKind: TTyGlyphKind; AColor: TTyColor; ASizeLogical: Integer);
var
  len, half, th, zx, zy, ax, ay: Single;
  px: TBGRAPixel;
  pts: array[0..2] of TPointF;
  oldJoin: TPenJoinStyle;
begin
  if FBmp = nil then Exit;
  px := TyColorToBGRA(AColor);
  len := Scale(ASizeLogical);
  if len < 4 then len := 4;
  half := len / 2;
  th := len * 5 / 28;
  if th < 1 then th := 1;
  { The zone's centre in BGRA's coordinates, where a pixel's CENTRE is the whole number: a
    zone [0, 18) covers pixels 0..17, so its centre is 8.5, not 9. }
  zx := (AZoneRect.Left + AZoneRect.Right - 1) / 2;
  zy := (AZoneRect.Top + AZoneRect.Bottom - 1) / 2;
  { The ink box is centred on the zone; the apex is then rounded onto a pixel centre, the
    same way on both sides of a .5 (Floor(x + 0.5), not banker's Round). }
  case AKind of
    tgChevronUp:
      begin
        ax := Floor(zx + 0.5); ay := Floor(zy - half / 2 + 0.5);
        pts[0] := PointF(ax - half, ay + half); pts[1] := PointF(ax, ay); pts[2] := PointF(ax + half, ay + half);
      end;
    tgChevronRight:
      begin
        ax := Floor(zx + half / 2 + 0.5); ay := Floor(zy + 0.5);
        pts[0] := PointF(ax - half, ay - half); pts[1] := PointF(ax, ay); pts[2] := PointF(ax - half, ay + half);
      end;
    tgChevronLeft:
      begin
        ax := Floor(zx - half / 2 + 0.5); ay := Floor(zy + 0.5);
        pts[0] := PointF(ax + half, ay - half); pts[1] := PointF(ax, ay); pts[2] := PointF(ax + half, ay + half);
      end;
  else
    begin
      ax := Floor(zx + 0.5); ay := Floor(zy + half / 2 + 0.5);
      pts[0] := PointF(ax - half, ay - half); pts[1] := PointF(ax, ay); pts[2] := PointF(ax + half, ay - half);
    end;
  end;
  oldJoin := FBmp.JoinStyle;
  FBmp.JoinStyle := pjsRound;
  try
    { AClosedCap TRUE: BGRA's False means "leave the LAST point open so a next segment can
      join it" -- no cap and a gap -- which made the second arm visibly shorter than the
      first (the V's right arm, the >'s lower one). Both ends take the pen's round cap. }
    FBmp.DrawPolyLineAntialias(pts, px, th, True);
  finally
    FBmp.JoinStyle := oldJoin;
  end;
end;

procedure TTyPainter.BlitRegion(ASrc: TBGRABitmap; const ASrcR, ADstR: TRect; ATile: Boolean = False);
var
  part: TBGRABitmap;
  x, y: Integer;
  oldClip: TRect;
begin
  if (ASrcR.Right <= ASrcR.Left) or (ASrcR.Bottom <= ASrcR.Top) then
    Exit;
  if (ADstR.Right <= ADstR.Left) or (ADstR.Bottom <= ADstR.Top) then
    Exit;
  part := ASrc.GetPart(ASrcR) as TBGRABitmap;
  try
    // v3/B3: TILE the region at 1:1 (repeat) when it must EXPAND and tiling is asked; clip to
    // the region so tiles can't bleed into neighbouring nine-slice cells. Otherwise stretch
    // (also the path for corners, whose dst == src size, so tiling would be a no-op anyway).
    if ATile and (part.Width > 0) and (part.Height > 0)
       and ((ADstR.Right - ADstR.Left > part.Width) or (ADstR.Bottom - ADstR.Top > part.Height)) then
    begin
      oldClip := FBmp.ClipRect;
      FBmp.ClipRect := ADstR;
      try
        y := ADstR.Top;
        while y < ADstR.Bottom do
        begin
          x := ADstR.Left;
          while x < ADstR.Right do
          begin
            FBmp.PutImage(x, y, part, dmDrawWithTransparency);
            Inc(x, part.Width);
          end;
          Inc(y, part.Height);
        end;
      finally
        FBmp.ClipRect := oldClip;
      end;
    end
    else
      FBmp.StretchPutImage(ADstR, part, dmDrawWithTransparency);
  finally
    part.Free;
  end;
end;

procedure TTyPainter.NineSlice(const ARect: TRect; const AImagePath: string; const AInsets: TRect; ATile: Boolean);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    NineSliceAt(R, AImagePath, AInsets, ATile);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.NineSliceAt(const ARect: TRect; const AImagePath: string; const AInsets: TRect; ATile: Boolean);
var
  src, big: TBGRABitmap;
  iw, ih: Integer;
  sl, st, sr, sb: Integer;
  dl, dt, dr, db: Integer;
  sxL, sxR, syT, syB: Integer;
begin
  if FBmp = nil then
    Exit;
  if not FileExists(AImagePath) then
    Exit;
  src := TBGRABitmap.Create(AImagePath);
  try
    sl := AInsets.Left;
    st := AInsets.Top;
    sr := AInsets.Right;
    sb := AInsets.Bottom;
    { A theme image is a one-times asset, its pixels layout pixels (#83). On a layer at a device
      scale it is taken S times as large, insets too, so a frame keeps its thickness in layout
      pixels; each image pixel lands on S x S device pixels, as the system would have put it. }
    if FScale > 1 then
    begin
      big := src.Resample(src.Width * FScale, src.Height * FScale, rmSimpleStretch) as TBGRABitmap;
      src.Free;
      src := big;
      sl := sl * FScale;
      st := st * FScale;
      sr := sr * FScale;
      sb := sb * FScale;
    end;
    iw := src.Width;
    ih := src.Height;
    sxL := sl;
    sxR := iw - sr;
    syT := st;
    syB := ih - sb;
    dl := ARect.Left;
    dt := ARect.Top;
    dr := ARect.Right;
    db := ARect.Bottom;
    // corners (0/2/6/8) stay 1:1; edges (1/3/5/7) + center (4) tile when ATile (else stretch).
    BlitRegion(src, Rect(0, 0, sxL, syT), Rect(dl, dt, dl + sl, dt + st));
    BlitRegion(src, Rect(sxL, 0, sxR, syT), Rect(dl + sl, dt, dr - sr, dt + st), ATile);
    BlitRegion(src, Rect(sxR, 0, iw, syT), Rect(dr - sr, dt, dr, dt + st));
    BlitRegion(src, Rect(0, syT, sxL, syB), Rect(dl, dt + st, dl + sl, db - sb), ATile);
    BlitRegion(src, Rect(sxL, syT, sxR, syB), Rect(dl + sl, dt + st, dr - sr, db - sb), ATile);
    BlitRegion(src, Rect(sxR, syT, iw, syB), Rect(dr - sr, dt + st, dr, db - sb), ATile);
    BlitRegion(src, Rect(0, syB, sxL, ih), Rect(dl, db - sb, dl + sl, db));
    BlitRegion(src, Rect(sxL, syB, sxR, ih), Rect(dl + sl, db - sb, dr - sr, db), ATile);
    BlitRegion(src, Rect(sxR, syB, iw, ih), Rect(dr - sr, db - sb, dr, db));
  finally
    src.Free;
  end;
end;

procedure TTyPainter.FillImageSlice(const ARect: TRect; ASrc: TBGRABitmap;
  const ASrcOffset: TPoint);
var
  R: TRect;
  O: TPoint;
begin
  { The backdrop is kept at the device scale too (TTyForm.RebuildBackdrop), so the
    offset into it is mapped with the rect. }
  if RasterEnter then
  begin
    R := Dev(ARect);
    O := Dev(ASrcOffset);
  end
  else
  begin
    R := ARect;
    O := ASrcOffset;
  end;
  try
    FillImageSliceAt(R, ASrc, O);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.FillImageSliceAt(const ARect: TRect; ASrc: TBGRABitmap; const ASrcOffset: TPoint);
{ Blit a (clamped) slice of a backdrop bitmap 1:1 into ARect — used as the opaque
  base behind ANY control on an image-backed form, so its corners read as the same
  photo the form shows instead of a flat solid fill. }
var
  w, h, ovL, ovT, ovR, ovB: Integer;
  part: TBGRABitmap;
  oldClip: TRect;
begin
  if (FBmp = nil) or (ASrc = nil) then Exit;
  w := ARect.Right - ARect.Left;
  h := ARect.Bottom - ARect.Top;
  if (w <= 0) or (h <= 0) then Exit;
  ovL := ASrcOffset.X; if ovL < 0 then ovL := 0;
  ovT := ASrcOffset.Y; if ovT < 0 then ovT := 0;
  ovR := ASrcOffset.X + w; if ovR > ASrc.Width then ovR := ASrc.Width;
  ovB := ASrcOffset.Y + h; if ovB > ASrc.Height then ovB := ASrc.Height;
  if (ovR <= ovL) or (ovB <= ovT) then Exit;
  oldClip := FBmp.ClipRect;
  FBmp.ClipRect := ARect;
  try
    part := ASrc.GetPart(Rect(ovL, ovT, ovR, ovB)) as TBGRABitmap;
    try
      FBmp.PutImage(ARect.Left + (ovL - ASrcOffset.X),
                    ARect.Top  + (ovT - ASrcOffset.Y), part, dmSet);
    finally
      part.Free;
    end;
  finally
    FBmp.ClipRect := oldClip;
  end;
end;

procedure TTyPainter.FillGlass(const ARect: TRect; AGlass: TBGRABitmap;
  const ASrcOffset: TPoint; const ATint: TTyColor; const ACorners: TTyCorners);
var
  R: TRect;
  O: TPoint;
begin
  { The backdrop is kept at the device scale too (TTyForm.RebuildBackdrop), so the
    offset into it is mapped with the rect. }
  if RasterEnter then
  begin
    R := Dev(ARect);
    O := Dev(ASrcOffset);
  end
  else
  begin
    R := ARect;
    O := ASrcOffset;
  end;
  try
    FillGlassAt(R, AGlass, O, ATint, ACorners);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.FillGlassAt(const ARect: TRect; AGlass: TBGRABitmap; const ASrcOffset: TPoint; const ATint: TTyColor; const ACorners: TTyCorners);
{ The glass pane itself: the BLURRED backdrop slice + tint, round-clipped to the
  control's corners and laid over the sharp base FillImageSlice already painted. }
var
  w, h, ovL, ovT, ovR, ovB, r: Integer;
  opts: TRoundRectangleOptions;
  part, temp, mask: TBGRABitmap;
begin
  if (FBmp = nil) or (AGlass = nil) then Exit;
  w := ARect.Right - ARect.Left;
  h := ARect.Bottom - ARect.Top;
  if (w <= 0) or (h <= 0) then Exit;
  ovL := ASrcOffset.X; if ovL < 0 then ovL := 0;
  ovT := ASrcOffset.Y; if ovT < 0 then ovT := 0;
  ovR := ASrcOffset.X + w; if ovR > AGlass.Width then ovR := AGlass.Width;
  ovB := ASrcOffset.Y + h; if ovB > AGlass.Height then ovB := AGlass.Height;
  if (ovR <= ovL) or (ovB <= ovT) then Exit;  // control entirely off the backdrop
  temp := TBGRABitmap.Create(w, h, BGRAPixelTransparent);
  try
    part := AGlass.GetPart(Rect(ovL, ovT, ovR, ovB)) as TBGRABitmap;
    try
      temp.PutImage(ovL - ASrcOffset.X, ovT - ASrcOffset.Y, part, dmSet);
    finally
      part.Free;
    end;
    if TyAlphaOf(ATint) > 0 then
      temp.FillRect(0, 0, w, h, TyColorToBGRA(ATint), dmDrawWithTransparency);
    // Corner radius + per-corner squaring exactly as FillBackground computes them.
    r := ACorners.TL;
    if ACorners.TR > r then r := ACorners.TR;
    if ACorners.BR > r then r := ACorners.BR;
    if ACorners.BL > r then r := ACorners.BL;
    r := Scale(r);
    r := TyClampRadiusPx(r, w, h);
    if r > 0 then
    begin
      opts := [];
      if ACorners.TL <= 0 then Include(opts, rrTopLeftSquare);
      if ACorners.TR <= 0 then Include(opts, rrTopRightSquare);
      if ACorners.BR <= 0 then Include(opts, rrBottomRightSquare);
      if ACorners.BL <= 0 then Include(opts, rrBottomLeftSquare);
      mask := TBGRABitmap.Create(w, h, BGRAPixelTransparent);
      try
        mask.FillRoundRectAntialias(-0.5, -0.5, w - 0.5, h - 0.5, r, r, BGRAWhite, opts);   // #196: every pixel of the rect
        temp.ApplyMask(mask);
      finally
        mask.Free;
      end;
    end;
    FBmp.PutImage(ARect.Left, ARect.Top, temp, dmDrawWithTransparency);
  finally
    temp.Free;
  end;
end;

function TTyPainter.CornerRadiusAt(const ARect: TRect; const ACorners: TTyCorners;
  out AOptions: TRoundRectangleOptions): Integer;
begin
  { Max corner radius + per-corner squaring, exactly as FillBackground computes. }
  Result := ACorners.TL;
  if ACorners.TR > Result then Result := ACorners.TR;
  if ACorners.BR > Result then Result := ACorners.BR;
  if ACorners.BL > Result then Result := ACorners.BL;
  Result := TyClampRadiusPx(Scale(Result), ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  AOptions := [];
  if ACorners.TL <= 0 then Include(AOptions, rrTopLeftSquare);
  if ACorners.TR <= 0 then Include(AOptions, rrTopRightSquare);
  if ACorners.BR <= 0 then Include(AOptions, rrBottomRightSquare);
  if ACorners.BL <= 0 then Include(AOptions, rrBottomLeftSquare);
end;

function TTyPainter.KeepCornerGround(const ARect: TRect; const ACorners: TTyCorners): TBGRABitmap;
var
  R: TRect;
  rad, mx, my, x, y: Integer;
  opts: TRoundRectangleOptions;
begin
  Result := nil;
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    if FBmp = nil then Exit;
    rad := CornerRadiusAt(R, ACorners, opts);
    if rad <= 0 then Exit;
    { 2r x 2r: the four corner squares side by side, which is also the shape of the mask below. }
    Result := TBGRABitmap.Create(2 * rad, 2 * rad, BGRAPixelTransparent);
    for my := 0 to 2 * rad - 1 do
      for mx := 0 to 2 * rad - 1 do
      begin
        if mx < rad then x := R.Left + mx else x := R.Right - 2 * rad + mx;
        if my < rad then y := R.Top + my else y := R.Bottom - 2 * rad + my;
        Result.SetPixel(mx, my, FBmp.GetPixel(x, y));
      end;
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.LayCornerGround(const ARect: TRect; const ACorners: TTyCorners; AGround: TBGRABitmap;
  ABehindBorder: Boolean);
var
  R, clip: TRect;
  rad, mx, my, x, y: Integer;
  opts: TRoundRectangleOptions;
  mask, top: TBGRABitmap;
  c: TBGRAPixel;

  procedure CornerAt(AMx, AMy: Integer; out AX, AY: Integer);
  begin
    if AMx < rad then AX := R.Left + AMx else AX := R.Right - 2 * rad + AMx;
    if AMy < rad then AY := R.Top + AMy else AY := R.Bottom - 2 * rad + AMy;
  end;

begin
  if AGround = nil then Exit;
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    if FBmp = nil then Exit;
    rad := CornerRadiusAt(R, ACorners, opts);
    if (rad <= 0) or (AGround.Width <> 2 * rad) or (AGround.Height <> 2 * rad) then Exit;
    mask := TBGRABitmap.Create(2 * rad, 2 * rad, BGRAPixelTransparent);
    top := TBGRABitmap.Create(2 * rad, 2 * rad, BGRAPixelTransparent);
    try
      if ABehindBorder then
        mask.FillRoundRectAntialias(0, 0, 2 * rad - 1, 2 * rad - 1, rad - 0.5, rad - 0.5, BGRAWhite, opts)
      else
        mask.FillRoundRectAntialias(-0.5, -0.5, 2 * rad - 0.5, 2 * rad - 0.5, rad, rad, BGRAWhite, opts);
      { The content, cut by the arc, laid on the ground: what filling the rounded shape would have
        done, by the same blend, so an edge the content did not touch is the plain frame's edge. }
      for my := 0 to 2 * rad - 1 do
        for mx := 0 to 2 * rad - 1 do
        begin
          CornerAt(mx, my, x, y);
          c := FBmp.GetPixel(x, y);
          c.alpha := (c.alpha * mask.GetPixel(mx, my).alpha + 127) div 255;
          top.SetPixel(mx, my, c);
        end;
      AGround.PutImage(0, 0, top, dmDrawWithTransparency);
      clip := FBmp.ClipRect;
      for my := 0 to 2 * rad - 1 do
        for mx := 0 to 2 * rad - 1 do
        begin
          if mask.GetPixel(mx, my).alpha = 255 then Continue;
          CornerAt(mx, my, x, y);
          if (x < clip.Left) or (x >= clip.Right) or (y < clip.Top) or (y >= clip.Bottom) then Continue;
          FBmp.SetPixel(x, y, AGround.GetPixel(mx, my));
        end;
    finally
      top.Free;
      mask.Free;
    end;
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.FillCornerGaps(const ARect: TRect; const ACorners: TTyCorners; AColor: TTyColor);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    FillCornerGapsAt(R, ACorners, AColor);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.FillCornerGapsAt(const ARect: TRect; const ACorners: TTyCorners; AColor: TTyColor);
var
  temp: TBGRABitmap;
  w, h, r: Integer;
  opts: TRoundRectangleOptions;
begin
  if FBmp = nil then Exit;
  w := ARect.Right - ARect.Left;
  h := ARect.Bottom - ARect.Top;
  if (w <= 0) or (h <= 0) then Exit;
  // Max corner radius + per-corner squaring, exactly as FillBackground/FillGlass compute.
  r := ACorners.TL;
  if ACorners.TR > r then r := ACorners.TR;
  if ACorners.BR > r then r := ACorners.BR;
  if ACorners.BL > r then r := ACorners.BL;
  r := Scale(r);
  r := TyClampRadiusPx(r, w, h);
  if r <= 0 then Exit;   // square control -> no corner gaps to clean
  opts := [];
  if ACorners.TL <= 0 then Include(opts, rrTopLeftSquare);
  if ACorners.TR <= 0 then Include(opts, rrTopRightSquare);
  if ACorners.BR <= 0 then Include(opts, rrBottomRightSquare);
  if ACorners.BL <= 0 then Include(opts, rrBottomLeftSquare);
  // Build AColor everywhere, then erase the rounded interior (AA) so only the corner
  // gaps remain; composite that over FBmp to overwrite whatever (shadow) was there.
  temp := TBGRABitmap.Create(w, h, TyColorToBGRA(AColor));
  try
    temp.EraseRoundRectAntialias(-0.5, -0.5, w - 0.5, h - 0.5, r, r, 255, opts);   // #196: the fill's own outline
    FBmp.PutImage(ARect.Left, ARect.Top, temp, dmDrawWithTransparency);
  finally
    temp.Free;
  end;
end;

procedure TTyPainter.FillCornerGapsFrom(const ARect: TRect; const ACorners: TTyCorners;
  AGround: TBGRABitmap);
var
  R: TRect;
  temp: TBGRABitmap;
  w, h, rad: Integer;
  opts: TRoundRectangleOptions;
begin
  if AGround = nil then Exit;
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    if FBmp = nil then Exit;
    w := R.Right - R.Left;
    h := R.Bottom - R.Top;
    if (w <= 0) or (h <= 0) or (AGround.Width <> w) or (AGround.Height <> h) then Exit;
    rad := CornerRadiusAt(R, ACorners, opts);
    if rad <= 0 then Exit;
    { FillCornerGapsAt's patch with the ground for its colour: the same arc cut out of it. }
    temp := TBGRABitmap(AGround.Duplicate);
    try
      temp.EraseRoundRectAntialias(-0.5, -0.5, w - 0.5, h - 0.5, rad, rad, 255, opts);
      FBmp.PutImage(R.Left, R.Top, temp, dmDrawWithTransparency);
    finally
      temp.Free;
    end;
  finally
    RasterLeave;
  end;
end;

function TTyPainter.CopyPixels(const ARect: TRect): TBGRABitmap;
var
  R: TRect;
begin
  Result := nil;
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    if (FBmp = nil) or (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
    Result := TBGRABitmap.Create(R.Right - R.Left, R.Bottom - R.Top, BGRAPixelTransparent);
    Result.PutImage(-R.Left, -R.Top, FBmp, dmSet);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.PutPixels(const ARect: TRect; ABmp: TBGRABitmap);
var
  R: TRect;
begin
  if ABmp = nil then Exit;
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    if FBmp = nil then Exit;
    FBmp.PutImage(R.Left, R.Top, ABmp, dmSet);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawLayer(const ARect: TRect; ALayer: TBGRABitmap);
var
  R: TRect;
  big: TBGRABitmap;
begin
  if ALayer = nil then Exit;
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    if (FBmp = nil) or (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
    { dmLinearBlend: the layer is what LCL's canvas drew, and the canvas blends a translucent
      picture by its byte values; dmDrawWithTransparency blends in linear light, which put half
      red over white at (255, 169, 169) where the form shows (255, 127, 127). }
    if (ALayer.Width = R.Right - R.Left) and (ALayer.Height = R.Bottom - R.Top) then
      FBmp.PutImage(R.Left, R.Top, ALayer, dmLinearBlend)
    else
    begin
      big := TBGRABitmap(ALayer.Resample(R.Right - R.Left, R.Bottom - R.Top));
      try
        FBmp.PutImage(R.Left, R.Top, big, dmLinearBlend);
      finally
        big.Free;
      end;
    end;
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.EraseRect(const ARect: TRect);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    EraseRectAt(R);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.EraseRectAt(const ARect: TRect);
begin
  if FBmp = nil then Exit;
  FBmp.FillRect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom, BGRA(0,0,0,0), dmSet);
end;

procedure TTyPainter.DrawRule(AX1, AY1, AX2, AY2: Integer; const AColor: TBGRAPixel);
var
  R: TRect;
  mapped: Boolean;
begin
  mapped := RasterEnter;
  try
    if (AX1 <> AX2) and (AY1 <> AY2) then
    begin
      { Slanted: there is no "one layout pixel wide" for it to keep, so it is the plain line. }
      if FBmp = nil then Exit;
      if mapped then
        FBmp.DrawLine(Dev(AX1), Dev(AY1), Dev(AX2), Dev(AY2), AColor, False)
      else
        FBmp.DrawLine(AX1, AY1, AX2, AY2, AColor, False);
      Exit;
    end;
    if AY1 = AY2 then
    begin
      if AX1 = AX2 then Exit;
      if AX2 > AX1 then R := Rect(AX1, AY1, AX2, AY1 + 1)
      else R := Rect(AX2 + 1, AY1, AX1 + 1, AY1 + 1);
    end
    else if AY2 > AY1 then R := Rect(AX1, AY1, AX1 + 1, AY2)
    else R := Rect(AX1, AY2 + 1, AX1 + 1, AY1 + 1);
    if mapped then R := Dev(R);
    DrawRuleAt(R, AColor);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawRuleAt(const ARect: TRect; const AColor: TBGRAPixel);
begin
  if FBmp = nil then Exit;
  FBmp.FillRect(ARect, AColor, dmDrawWithTransparency);
end;

var
  GImgCache: TStringList = nil;  // key 'path|blurDev' -> TBGRABitmap (OwnsObjects)

{ Load (and optionally blur) an image once, cached by path + device-px blur radius.
  The returned bitmap is owned by the cache — callers must not free it. }
function GetCachedImage(const APath: string; ABlurDev: Integer): TBGRABitmap;
var
  key: string;
  idx: Integer;
  raw, bl: TBGRABitmap;
begin
  Result := nil;
  if not FileExists(APath) then Exit;
  if GImgCache = nil then
  begin
    GImgCache := TStringList.Create;
    GImgCache.OwnsObjects := True;
  end;
  key := APath + '|' + IntToStr(ABlurDev);
  idx := GImgCache.IndexOf(key);
  if idx >= 0 then
    Exit(TBGRABitmap(GImgCache.Objects[idx]));
  try
    raw := TBGRABitmap.Create(APath);
  except
    Exit(nil);
  end;
  if ABlurDev > 0 then
  begin
    bl := raw.FilterBlurRadial(ABlurDev, rbFast) as TBGRABitmap;
    raw.Free;
    raw := bl;
  end;
  GImgCache.AddObject(key, raw);
  Result := raw;
end;

procedure TTyPainter.DrawImageFill(const ARect: TRect; const AImagePath: string;
  AMode: TTyImageMode; ABlurLogical: Integer);
var
  R: TRect;
begin
  if RasterEnter then R := Dev(ARect) else R := ARect;
  try
    DrawImageFillAt(R, AImagePath, AMode, ABlurLogical);
  finally
    RasterLeave;
  end;
end;

procedure TTyPainter.DrawImageFillAt(const ARect: TRect; const AImagePath: string; AMode: TTyImageMode; ABlurLogical: Integer);
var
  src: TBGRABitmap;
  iw, ih, dw, dh, sw, sh, ox, oy: Integer;
  sc, scW, scH: Double;
  oldClip: TRect;
begin
  if FBmp = nil then Exit;
  { The image is a one-times asset whose pixels are layout pixels (#83): blurred at the LAYOUT
    radius, then stretched onto the raster with the rest of the picture; centred, it is drawn S
    times its size. At S = 1 the layout PPI is the PPI. }
  src := GetCachedImage(AImagePath, MulDiv(ABlurLogical, FLayoutPPI, 96));
  if src = nil then Exit;
  iw := src.Width * FScale; ih := src.Height * FScale;
  dw := ARect.Right - ARect.Left; dh := ARect.Bottom - ARect.Top;
  if (iw <= 0) or (ih <= 0) or (dw <= 0) or (dh <= 0) then Exit;
  oldClip := FBmp.ClipRect;
  FBmp.ClipRect := ARect;
  try
    case AMode of
      timStretch:
        FBmp.StretchPutImage(ARect, src, dmDrawWithTransparency);
      timCenter:
        if FScale = 1 then
          FBmp.PutImage(ARect.Left + (dw - iw) div 2, ARect.Top + (dh - ih) div 2,
            src, dmDrawWithTransparency)
        else
          FBmp.StretchPutImage(Bounds(ARect.Left + (dw - iw) div 2, ARect.Top + (dh - ih) div 2,
            iw, ih), src, dmDrawWithTransparency);
      timCover:
        begin
          scW := dw / iw; scH := dh / ih;
          if scW > scH then sc := scW else sc := scH;
          sw := Round(iw * sc); sh := Round(ih * sc);
          ox := ARect.Left + (dw - sw) div 2;
          oy := ARect.Top + (dh - sh) div 2;
          FBmp.StretchPutImage(Rect(ox, oy, ox + sw, oy + sh), src, dmDrawWithTransparency);
        end;
    end;
  finally
    FBmp.ClipRect := oldClip;
  end;
end;

{ ===== The device scale (#83) ================================================ }

type
  TTyRasterCanvasEntry = record
    Canvas: TCanvas;
    Scale: Integer;
  end;

var
  GRasterCanvases: array of TTyRasterCanvasEntry;
  GForcedScale: Integer = 0;
  GForcedDeviceUnits: Boolean = False;

function RasterCanvasIndex(ACanvas: TCanvas): Integer;
var
  i: Integer;
begin
  for i := 0 to High(GRasterCanvases) do
    if GRasterCanvases[i].Canvas = ACanvas then Exit(i);
  Result := -1;
end;

function TyDeviceScaleOf(AFactor: Double): Integer;
begin
  if IsNan(AFactor) or (AFactor <= 0) then Exit(1);
  if AFactor > 4 then Exit(4);
  Result := Round(AFactor);
  if Result < 1 then Result := 1;
end;

function TyCanvasDeviceScale(ACanvas: TCanvas): TTyCanvasScale;
var
  i: Integer;
begin
  Result.Scale := 1;
  Result.DeviceUnits := False;
  if not TyDeviceScaleRendering then Exit;
  if GForcedScale > 0 then
  begin
    Result.Scale := GForcedScale;
    Result.DeviceUnits := GForcedDeviceUnits;
    Exit;
  end;
  if ACanvas = nil then Exit;
  i := RasterCanvasIndex(ACanvas);
  if i >= 0 then
  begin
    Result.Scale := GRasterCanvases[i].Scale;
    Result.DeviceUnits := True;
    Exit;
  end;
  { The system is asked through the platform facade, never here: a widgetset that needs its own
    query gets it in PlatformWS and its WS unit, and this unit stays free of widgetset IFDEFs. }
  if (ACanvas is TControlCanvas) and (TControlCanvas(ACanvas).Control <> nil) then
    Result.Scale := TyDeviceScaleOf(TyControlDeviceScale(TControlCanvas(ACanvas).Control));
end;

procedure TyRegisterRasterCanvas(ACanvas: TCanvas; AScale: Integer);
var
  i: Integer;
begin
  if ACanvas = nil then Exit;
  i := RasterCanvasIndex(ACanvas);
  if i < 0 then
  begin
    i := Length(GRasterCanvases);
    SetLength(GRasterCanvases, i + 1);
    GRasterCanvases[i].Canvas := ACanvas;
  end;
  GRasterCanvases[i].Scale := AScale;
end;

procedure TyUnregisterRasterCanvas(ACanvas: TCanvas);
var
  i: Integer;
begin
  i := RasterCanvasIndex(ACanvas);
  if i < 0 then Exit;
  GRasterCanvases[i] := GRasterCanvases[High(GRasterCanvases)];
  SetLength(GRasterCanvases, Length(GRasterCanvases) - 1);
end;

function TyCanvasRect(ACanvas: TCanvas; const ALayout: TRect): TRect;
var
  sc: TTyCanvasScale;
begin
  sc := TyCanvasDeviceScale(ACanvas);
  if sc.DeviceUnits and (sc.Scale > 1) then
    Result := Rect(ALayout.Left * sc.Scale, ALayout.Top * sc.Scale,
      ALayout.Right * sc.Scale, ALayout.Bottom * sc.Scale)
  else
    Result := ALayout;
end;

function TyRegisteredRasterScale(ACanvas: TCanvas): Integer;
var
  i: Integer;
begin
  i := RasterCanvasIndex(ACanvas);
  if i < 0 then Result := 0 else Result := GRasterCanvases[i].Scale;
end;

procedure TyForceDeviceScaleForTest(AScale: Integer; ADeviceUnits: Boolean);
begin
  GForcedScale := AScale;
  GForcedDeviceUnits := ADeviceUnits;
end;

initialization
  // Default: leave font name empty when no font-family is themed (unchanged
  // behavior). The controller opts into a concrete system-font fallback for
  // real GUI apps; headless contexts (tests) keep this empty for determinism.
  TyFallbackFontName := '';

finalization
  {$IFDEF LCLWin32}
  FreeAndNil(TTyGdiTextRenderer.GShot);
  {$ENDIF}
  FreeAndNil(GImgCache);  // OwnsObjects frees the cached bitmaps
  TyInvalidateTextMeasureCache;   // frees the boxed block measurements
  FreeAndNil(GBlockCache);
  FreeAndNil(GRenderCache);
  GRasterCanvases := nil;

end.
