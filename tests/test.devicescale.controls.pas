unit test.devicescale.controls;
{$mode objfpc}{$H+}

{ #83: controls in the states where they draw on the painter's layer directly.

  The palette sweep (test.devicescale.sweep) sees each control as it is created -- an image with
  no picture, a tree with no nodes -- so the drawing that needs content is never reached there.
  Each check here builds a control WITH that content, draws it at S = 2 and compares it with
  S = 1 (test.devicescale.support). }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, ImgList, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.IconFont, tyControls.Image, tyControls.ImageView, tyControls.GlyphButtons,
  tyControls.CharImage, tyControls.ComboBoxEx, Menus, tyControls.HtmlLabel, tyControls.GlowLabel,
  tyControls.Menu, tyControls.Chart, tyControls.HeaderControl, tyControls.Dialogs.Color,
  tyControls.ListView, tyControls.ListBox, tyControls.AdvancedListBox, tyControls.TabSet,
  tyControls.ListGroupPanel, tyControls.ValueListEditor, tyControls.ListView.Layout,
  tyControls.Columns, tyControls.TreeView, tyControls.TabSheet, tyControls.Controller,
  tyControls.Types, StdCtrls, tyControls.ScrollBar, tyControls.Memo, tyControls.ToolWindows,
  tyControls.Icons.Lucide, tyControls.DB.Navigator, tyControls.ColorPalette, tyControls.ColorGrid,
  test.devicescale.support;

type
  TDeviceScaleControlsTest = class(TDeviceScaleCase)
  private
    FIconFont: TTyIconFont;
    FImages: TImageList;
    FMode: Integer;
    FSheetTheme: TTyStyleController;
    FBarTheme: TTyStyleController;
    function BarTheme: TTyStyleController;
    function BuildEmbeddedBar(AParent: TWinControl; APPI: Integer): TControl;
    function BuildFadingBar(AParent: TWinControl; APPI: Integer): TControl;
    function BuildToolWindow(AParent: TWinControl; APPI: Integer): TControl;
    function BuildToolWindowBar(AParent: TWinControl; APPI: Integer): TControl;
    function BuildDBNavigator(AParent: TWinControl; APPI: Integer): TControl;
    function BuildDBNavigatorLucide(AParent: TWinControl; APPI: Integer): TControl;
    function IconFont: TTyIconFont;
    function Images: TImageList;
    function BuildImage(AParent: TWinControl; APPI: Integer): TControl;
    function BuildImageView(AParent: TWinControl; APPI: Integer): TControl;
    function BuildGlyphButton(AParent: TWinControl; APPI: Integer): TControl;
    function BuildCharImage(AParent: TWinControl; APPI: Integer): TControl;
    function BuildComboBoxEx(AParent: TWinControl; APPI: Integer): TControl;
    function BuildHtmlLabel(AParent: TWinControl; APPI: Integer): TControl;
    function BuildGlowLabel(AParent: TWinControl; APPI: Integer): TControl;
    function BuildMenuView(AParent: TWinControl; APPI: Integer): TControl;
    function BuildMenuViewMirrored(AParent: TWinControl; APPI: Integer): TControl;
    function BuildBarChart(AParent: TWinControl; APPI: Integer): TControl;
    function BuildHeader(AParent: TWinControl; APPI: Integer): TControl;
    function BuildHsvSquare(AParent: TWinControl; APPI: Integer): TControl;
    function BuildHueBar(AParent: TWinControl; APPI: Integer): TControl;
    function BuildNoColorPalette(AParent: TWinControl; APPI: Integer): TControl;
    function BuildNoneColorGrid(AParent: TWinControl; APPI: Integer): TControl;
    function BuildBigNoneColorGrid(AParent: TWinControl; APPI: Integer): TControl;
    function BuildNoColorPaletteRtl(AParent: TWinControl; APPI: Integer): TControl;
    function BuildBigNoColorPaletteRtl(AParent: TWinControl; APPI: Integer): TControl;
    procedure CheckSwatchInk(const AName: string; ABuild: TTyBuildForScale; AW, AH: Integer);
    function BuildListViewReport(AParent: TWinControl; APPI: Integer): TControl;
    function BuildListViewMarquee(AParent: TWinControl; APPI: Integer): TControl;
    function BuildListBoxScrolled(AParent: TWinControl; APPI: Integer): TControl;
    function BuildAdvancedListBox(AParent: TWinControl; APPI: Integer): TControl;
    function BuildTabSetOverflow(AParent: TWinControl; APPI: Integer): TControl;
    function BuildListGroupPanel(AParent: TWinControl; APPI: Integer): TControl;
    function BuildValueListEditor(AParent: TWinControl; APPI: Integer): TControl;
    procedure TabImage(Sender: TObject; AIndex: Integer; var AImageIndex: Integer);
    function NewTree(AParent: TWinControl; APPI: Integer; AColumns: Boolean): TTyTreeView;
    function BuildTabSheet(AParent: TWinControl; APPI: Integer): TControl;
    function BuildTreeLines(AParent: TWinControl; APPI: Integer): TControl;
    function BuildTreeSeparators(AParent: TWinControl; APPI: Integer): TControl;
    function BuildTreeMixedCheck(AParent: TWinControl; APPI: Integer): TControl;
    function BuildTreeColumns(AParent: TWinControl; APPI: Integer): TControl;
    function BuildTreeColumnDrag(AParent: TWinControl; APPI: Integer): TControl;
    function BuildTreeDropMark(AParent: TWinControl; APPI: Integer): TControl;
  protected
    procedure TearDown; override;
  published
    { Task 9: icons and pictures. }
    procedure TestImageStretched;
    procedure TestImageCentred;
    procedure TestImageAtItsOwnSize;
    procedure TestImageFromImageList;
    procedure TestImageView;
    procedure TestGlyphButtonIcon;
    procedure TestCharImage;
    procedure TestComboBoxExImage;
    { Task 10: text laid out on the layer, and the rest of that family. }
    procedure TestHtmlLabelRichText;
    procedure TestGlowLabel;
    procedure TestMenuViewBannerAndIcons;
    procedure TestMenuViewBannerMirrored;
    procedure TestBarChartWithLegend;
    procedure TestHeaderDividers;
    procedure TestColourSquare;
    procedure TestHueBar;
    { The No Color swatch's diagonal (a Canvas2D path) on the palette's No Color row and in a
      colour grid's clNone cell }
    procedure TestNoColorPalette;
    procedure TestNoneColorGrid;
    procedure TestNoneSwatchLineWidth;
    procedure TestNoColorPaletteMirrored;
    procedure TestNoneSwatchLineWidthMirrored;
    { Task 11: lists and their clips. }
    procedure TestListViewReport;
    procedure TestListViewMarquee;
    { A 1-px rule drawn in layout coordinates hardly moves the comparison: half its length at
      half its strength, on a field the same colour. The header's dividers are such rules, so
      they are checked as rules (CheckRules). }
    procedure TestListViewHeaderRules;
    procedure TestListBoxScrolled;
    procedure TestAdvancedListBoxIcons;
    procedure TestTabSetOverflow;
    procedure TestListGroupPanelIcons;
    procedure TestValueListEditorImage;
    { Task 12: the tree's lines, marks and clips. }
    procedure TestTreeLines;
    procedure TestTreeSeparators;
    procedure TestTreeMixedCheck;
    procedure TestTreeColumnsWithLines;
    procedure TestTreeHeaderRules;
    procedure TestTreeSeparatorRules;
    procedure TestTreeColumnDrag;
    procedure TestTreeDropAbove;
    procedure TestTreeDropBelow;
    procedure TestTreeDropOn;
    { Task 14: a tab sheet paints through its cache, like a panel; the palette sweep sees it at
      8 x 8. Drawn with a coloured, bordered, rounded theme: on the default white it would look
      the same in any quarter. }
    procedure TestTabSheetThroughItsCache;
    { plan B Task 6: a scroll bar docked on its host's edge paints the host's background, its
      own body and the host's frame in three layers of its own (RenderOverHostFrame); a
      standalone bar fading out composes its body as a layer too. Both layers at the raster. }
    procedure TestEmbeddedBarComposesAtTheDeviceScale;
    procedure TestFadingBarComposesAtTheDeviceScale;
    { The averaged comparison cannot see a sliver of the bar's body left outside the host's
      rounded corner, next to the border's strong ink. test.scrollbar.hostframe's criterion, at
      S = 2: every pixel of the bar's rect that the host itself draws as frame -- border, its
      antialiasing, the parent's background outside the arc -- is the same on the bar. }
    procedure TestEmbeddedBarRedrawsTheHostFrameAtTheDeviceScale;
    { plan B Task 8: the palette sweep sees a tool-window bar with no windows (it draws nothing at
      8 x 8) and a navigator with no images. A tool window paints through its cache, like a
      panel; the bar's strip draws each window's icon; the navigator its images. }
    procedure TestToolWindowThroughItsCache;
    procedure TestToolWindowBarStripIcons;
    procedure TestDBNavigatorImages;
    { Review: main's Lucide list is a TTyCustomVirtualImageList, not a TTyVirtualImageList; it
      must be rendered as ours at the raster size -- in a slot no baked width fits (16 from a
      12 list: 32 px at S = 2) and greyed the library's way (the navigator's buttons are
      disabled with no data source). }
    procedure TestDBNavigatorLucideImages;
  end;

{ A picture with structure in every direction, so a placement or a stretch that is off shows. }
procedure TyFillTestPicture(ABmp: TBitmap; AW, AH: Integer);

implementation

type
  TControlAccess = class(TControl);
  TListViewAccess = class(TTyListView);
  TTreeAccess = class(TTyTreeView);

  TMemoAccess = class(TTyMemo)
  public
    { The bar the memo builds, laid out where it docks: LCL skips the realign on a form that was
      never shown, but the align engine runs when called (test.scrollbar.hostframe ForceAlign). }
    function SettledBar: TTyScrollBar;
  end;

function TMemoAccess.SettledBar: TTyScrollBar;
var
  r: TRect;
  i: Integer;
begin
  UpdateScrollBar;
  r := Rect(0, 0, Width, Height);
  AdjustClientRect(r);
  AlignControls(nil, r);
  Result := nil;
  for i := 0 to ControlCount - 1 do
    if (Controls[i] is TTyScrollBar) and (TTyScrollBar(Controls[i]).Kind = sbVertical) then
      Exit(TTyScrollBar(Controls[i]));
end;

const
  CTreeW = 240;
  CTreeH = 160;

procedure TyFillTestPicture(ABmp: TBitmap; AW, AH: Integer);
var
  x, y: Integer;
begin
  ABmp.PixelFormat := pf24bit;
  ABmp.SetSize(AW, AH);
  for y := 0 to AH - 1 do
    for x := 0 to AW - 1 do
      ABmp.Canvas.Pixels[x, y] := RGBToColor((x * 255) div AW, (y * 255) div AH,
        ((x div 4 + y div 4) mod 2) * 200);
end;

procedure TDeviceScaleControlsTest.TearDown;
begin
  FreeAndNil(FIconFont);
  FreeAndNil(FImages);
  FreeAndNil(FSheetTheme);
  FreeAndNil(FBarTheme);
  inherited TearDown;
end;

function TDeviceScaleControlsTest.IconFont: TTyIconFont;
var
  i: Integer;
begin
  if FIconFont = nil then
  begin
    FIconFont := TTyIconFont.Create(nil);
    FIconFont.FontFamily := 'Arial';
    for i := 0 to 11 do
      FIconFont.MapGlyph('glyph' + IntToStr(i), Ord('A') + i);   // letters: a font with ink
  end;
  Result := FIconFont;
end;

function TDeviceScaleControlsTest.Images: TImageList;
var
  b: TBitmap;
begin
  if FImages = nil then
  begin
    FImages := TImageList.Create(nil);
    FImages.Width := 16;
    FImages.Height := 16;
    b := TBitmap.Create;
    try
      TyFillTestPicture(b, 16, 16);
      FImages.Add(b, nil);
    finally
      b.Free;
    end;
  end;
  Result := FImages;
end;

{ ---- builders ---- }

function TDeviceScaleControlsTest.BuildImage(AParent: TWinControl; APPI: Integer): TControl;
var
  im: TTyImage;
  b: TBitmap;
begin
  im := TTyImage.Create(AParent);
  im.Parent := AParent;
  TControlAccess(im).Font.PixelsPerInch := APPI;
  if FMode = 3 then
  begin
    { From an image list instead of a picture -- a foreign (LCL) one with a 16 px bitmap
      only, which at S = 2 must still show 16 layout pixels. }
    im.Images := Images;
    im.ImageIndex := 0;
    im.Center := True;
  end
  else
  begin
    b := TBitmap.Create;
    try
      TyFillTestPicture(b, 40, 28);
      im.Picture.Assign(b);
    finally
      b.Free;
    end;
  end;
  case FMode of
    0: im.Stretch := True;
    1: im.Center := True;
  end;
  Result := im;
end;

function TDeviceScaleControlsTest.BuildImageView(AParent: TWinControl; APPI: Integer): TControl;
var
  v: TTyImageView;
  b: TBitmap;
begin
  v := TTyImageView.Create(AParent);
  v.Parent := AParent;
  TControlAccess(v).Font.PixelsPerInch := APPI;
  b := TBitmap.Create;
  try
    TyFillTestPicture(b, 60, 40);
    v.Picture.Assign(b);
  finally
    b.Free;
  end;
  Result := v;
end;

function TDeviceScaleControlsTest.BuildGlyphButton(AParent: TWinControl; APPI: Integer): TControl;
var
  g: TTyGlyphButton;
begin
  g := TTyGlyphButton.Create(AParent);
  g.Parent := AParent;
  TControlAccess(g).Font.PixelsPerInch := APPI;
  g.IconFont := IconFont;
  g.GlyphName := 'glyph3';
  g.Caption := 'Save';
  Result := g;
end;

function TDeviceScaleControlsTest.BuildCharImage(AParent: TWinControl; APPI: Integer): TControl;
var
  c: TTyCharImage;
begin
  c := TTyCharImage.Create(AParent);
  c.Parent := AParent;
  TControlAccess(c).Font.PixelsPerInch := APPI;
  c.IconFont := IconFont;
  c.GlyphName := 'glyph6';
  Result := c;
end;

function TDeviceScaleControlsTest.BuildComboBoxEx(AParent: TWinControl; APPI: Integer): TControl;
var
  c: TTyComboBoxEx;
begin
  c := TTyComboBoxEx.Create(AParent);
  c.Parent := AParent;
  TControlAccess(c).Font.PixelsPerInch := APPI;
  c.Images := Images;
  c.AddItem('First', 0);
  c.AddItem('Second', 0);
  c.ItemIndex := 0;
  Result := c;
end;

{ ---- Task 9 ---- }

procedure TDeviceScaleControlsTest.TestImageStretched;
begin
  FMode := 0;
  CheckScale('TTyImage-stretched', @BuildImage, 120, 80);
end;

procedure TDeviceScaleControlsTest.TestImageCentred;
begin
  FMode := 1;
  CheckScale('TTyImage-centred', @BuildImage, 120, 80);
end;

procedure TDeviceScaleControlsTest.TestImageAtItsOwnSize;
begin
  FMode := 2;
  CheckScale('TTyImage-own-size', @BuildImage, 120, 80);
end;

procedure TDeviceScaleControlsTest.TestImageFromImageList;
begin
  FMode := 3;
  CheckScale('TTyImage-image-list', @BuildImage, 60, 40);
end;

procedure TDeviceScaleControlsTest.TestImageView;
begin
  CheckScale('TTyImageView', @BuildImageView, 160, 120);
end;

procedure TDeviceScaleControlsTest.TestGlyphButtonIcon;
begin
  CheckScale('TTyGlyphButton-icon', @BuildGlyphButton, 110, 32);
end;

procedure TDeviceScaleControlsTest.TestCharImage;
begin
  CheckScale('TTyCharImage', @BuildCharImage, 64, 64);
end;

procedure TDeviceScaleControlsTest.TestComboBoxExImage;
begin
  CheckScale('TTyComboBoxEx-image', @BuildComboBoxEx, 160, 28);
end;

{ ---- Task 10 ---- }

function TDeviceScaleControlsTest.BuildHtmlLabel(AParent: TWinControl; APPI: Integer): TControl;
var
  h: TTyHtmlLabel;
begin
  h := TTyHtmlLabel.Create(AParent);
  h.Parent := AParent;
  TControlAccess(h).Font.PixelsPerInch := APPI;
  h.Html := 'Plain <b>bold</b> <u>under</u> <s>struck</s> <a href="x">link</a>';
  Result := h;
end;

function TDeviceScaleControlsTest.BuildGlowLabel(AParent: TWinControl; APPI: Integer): TControl;
var
  g: TTyGlowLabel;
begin
  g := TTyGlowLabel.Create(AParent);
  g.Parent := AParent;
  TControlAccess(g).Font.PixelsPerInch := APPI;
  g.Caption := 'Glowing';
  g.GlowRadius := 6;
  g.GlowColor := TyRGBA(255, 0, 0, 255);   // a halo strong enough to show where it lands
  Result := g;
end;

function TDeviceScaleControlsTest.BuildMenuView(AParent: TWinControl; APPI: Integer): TControl;
var
  v: TTyMenuView;
  mm: TMainMenu;
  top, it: TMenuItem;
begin
  mm := TMainMenu.Create(AParent);   // freed with the form
  top := TMenuItem.Create(mm);
  top.Caption := 'File';
  mm.Items.Add(top);
  it := NewItem('Open', 0, False, True, nil, 0, '');
  it.ImageIndex := 0;
  top.Add(it);
  top.Add(NewItem('Save as', 0, False, True, nil, 0, ''));
  v := TTyMenuView.Create(AParent);
  v.Parent := AParent;
  TControlAccess(v).Font.PixelsPerInch := APPI;
  v.Images := Images;
  v.BannerCaption := 'Tools';
  v.BannerWidth := 22;
  v.SetRows(TyBuildMenuRows(top));
  Result := v;
end;

function TDeviceScaleControlsTest.BuildMenuViewMirrored(AParent: TWinControl; APPI: Integer): TControl;
begin
  { The strip at the far end: its left edge is no longer 0 in either scale. }
  Result := BuildMenuView(AParent, APPI);
  Result.BiDiMode := bdRightToLeft;
end;

function TDeviceScaleControlsTest.BuildBarChart(AParent: TWinControl; APPI: Integer): TControl;
var
  c: TTyChart;
begin
  c := TTyChart.Create(AParent);
  c.Parent := AParent;
  TControlAccess(c).Font.PixelsPerInch := APPI;
  c.ChartType := ctBar;
  c.Title := 'Sales';
  c.Categories.Add('Q1');
  c.Categories.Add('Q2');
  c.Categories.Add('Q3');
  c.Series.Add.Values := '3,5,2';
  c.Series.Add.Values := '4,1,6';
  Result := c;
end;

function TDeviceScaleControlsTest.BuildHeader(AParent: TWinControl; APPI: Integer): TControl;
var
  h: TTyHeaderControl;
begin
  h := TTyHeaderControl.Create(AParent);
  h.Parent := AParent;
  TControlAccess(h).Font.PixelsPerInch := APPI;
  h.AddSection('Name', 80);
  h.AddSection('Size', 60);
  h.AddSection('Date', 70);
  Result := h;
end;

function TDeviceScaleControlsTest.BuildHsvSquare(AParent: TWinControl; APPI: Integer): TControl;
var
  q: TTyHSVSquare;
begin
  q := TTyHSVSquare.Create(AParent);
  q.Parent := AParent;
  TControlAccess(q).Font.PixelsPerInch := APPI;
  q.Hue := 200;
  Result := q;
end;

function TDeviceScaleControlsTest.BuildHueBar(AParent: TWinControl; APPI: Integer): TControl;
var
  b: TTyHueBar;
begin
  b := TTyHueBar.Create(AParent);
  b.Parent := AParent;
  TControlAccess(b).Font.PixelsPerInch := APPI;
  b.Hue := 120;
  Result := b;
end;

procedure TDeviceScaleControlsTest.TestHtmlLabelRichText;
begin
  CheckScale('TTyHtmlLabel-rich', @BuildHtmlLabel, 260, 26);
end;

procedure TDeviceScaleControlsTest.TestGlowLabel;
begin
  CheckScale('TTyGlowLabel', @BuildGlowLabel, 140, 40);
end;

procedure TDeviceScaleControlsTest.TestMenuViewBannerAndIcons;
begin
  CheckScale('TTyMenuView-banner-icons', @BuildMenuView, 180, 80);
end;

procedure TDeviceScaleControlsTest.TestMenuViewBannerMirrored;
begin
  CheckScale('TTyMenuView-banner-mirrored', @BuildMenuViewMirrored, 180, 80);
end;

procedure TDeviceScaleControlsTest.TestBarChartWithLegend;
begin
  CheckScale('TTyChart-bars', @BuildBarChart, 260, 180);
end;

procedure TDeviceScaleControlsTest.TestHeaderDividers;
begin
  CheckScale('TTyHeaderControl-sections', @BuildHeader, 240, 26);
end;

procedure TDeviceScaleControlsTest.TestColourSquare;
begin
  CheckScale('TTyHSVSquare', @BuildHsvSquare, 120, 120);
end;

procedure TDeviceScaleControlsTest.TestHueBar;
begin
  CheckScale('TTyHueBar', @BuildHueBar, 18, 120);
end;

function TDeviceScaleControlsTest.BuildNoColorPalette(AParent: TWinControl; APPI: Integer): TControl;
var
  p: TTyColorPalette;
begin
  p := TTyColorPalette.Create(AParent);
  p.AutoSize := False;
  p.Sections := [cpsNoColor, cpsStandard];
  p.Parent := AParent;
  TControlAccess(p).Font.PixelsPerInch := APPI;
  Result := p;
end;

function TDeviceScaleControlsTest.BuildNoneColorGrid(AParent: TWinControl; APPI: Integer): TControl;
var
  g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(AParent);
  g.Parent := AParent;
  TControlAccess(g).Font.PixelsPerInch := APPI;
  g.ClearColors;
  g.Columns := 3;
  g.AddColor(clRed);
  g.AddColor(clNone);
  g.AddColor(clBlue);
  Result := g;
end;

{ Red when the diagonal is mapped to the layer twice -- the Canvas2D preset takes layout pixels
  at the device scale, and the swatch mapped them again: twice the length, twice the width, at
  twice the place, out of its box on a Retina screen. }
procedure TDeviceScaleControlsTest.TestNoColorPalette;
begin
  CheckScale('TTyColorPalette-nocolor', @BuildNoColorPalette, 240, 90);
end;

{ The mirrored diagonal: its own branch. }
function TDeviceScaleControlsTest.BuildNoColorPaletteRtl(AParent: TWinControl; APPI: Integer): TControl;
begin
  Result := BuildNoColorPalette(AParent, APPI);
  Result.BiDiMode := bdRightToLeft;
end;

procedure TDeviceScaleControlsTest.TestNoColorPaletteMirrored;
begin
  CheckScale('TTyColorPalette-nocolor-rtl', @BuildNoColorPaletteRtl, 240, 90);
end;

procedure TDeviceScaleControlsTest.TestNoneColorGrid;
begin
  CheckScale('TTyColorGrid-none', @BuildNoneColorGrid, 120, 44);
end;

{ One clNone cell filling the grid: a long diagonal. }
function TDeviceScaleControlsTest.BuildBigNoneColorGrid(AParent: TWinControl; APPI: Integer): TControl;
var
  g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(AParent);
  g.Parent := AParent;
  TControlAccess(g).Font.PixelsPerInch := APPI;
  g.ClearColors;
  g.Columns := 1;
  g.AddColor(clNone);
  Result := g;
end;

{ How much darker than the picture's lightest pixel each pixel is, summed: the ink it holds. }
function InkMass(B: TBGRABitmap): Double;
var
  x, y, r, g, bl, l, top: Integer;
  p: TBGRAPixel;
begin
  top := 0;
  for y := 0 to B.Height - 1 do
    for x := 0 to B.Width - 1 do
    begin
      p := B.GetPixel(x, y);
      r := p.red;
      g := p.green;
      bl := p.blue;
      l := (r + g + bl) div 3;
      if l > top then top := l;
    end;
  Result := 0;
  for y := 0 to B.Height - 1 do
    for x := 0 to B.Width - 1 do
    begin
      p := B.GetPixel(x, y);
      r := p.red;
      g := p.green;
      bl := p.blue;
      Result := Result + (top - (r + g + bl) div 3);
    end;
end;

{ Red when the diagonal's width is mapped to the layer twice. At S = 2 a line twice as long
  and twice as wide holds four times the ink it holds at S = 1 (the cell's outline scales the
  same way); four times as wide, about six and a half. CheckScale's 2:1 comparison forgives a
  line one layout pixel too wide. }
procedure TDeviceScaleControlsTest.CheckSwatchInk(const AName: string; ABuild: TTyBuildForScale;
  AW, AH: Integer);
var
  raster, ref: TBGRABitmap;
  ratio: Double;
begin
  TyPaintAtBothScales(ABuild, AW, AH, raster, ref);
  try
    AssertEquals(AName + ': the raster is twice the size', 2 * AW, raster.Width);
    ratio := InkMass(raster) / InkMass(ref);
    AssertTrue(Format('%s: the ink at S = 2 is %.2f times that at S = 1, not about 4',
      [AName, ratio]), (ratio > 3.4) and (ratio < 4.8));
  finally
    raster.Free;
    ref.Free;
  end;
end;

procedure TDeviceScaleControlsTest.TestNoneSwatchLineWidth;
begin
  CheckSwatchInk('clNone cell', @BuildBigNoneColorGrid, 60, 60);
end;

{ The mirrored branch (a colour grid does not mirror; the palette does): the No Color row alone,
  its swatch made large so the diagonal is most of the ink. A doubled line there falls off the
  card, and too little ink is left. }
function TDeviceScaleControlsTest.BuildBigNoColorPaletteRtl(AParent: TWinControl; APPI: Integer): TControl;
var
  p: TTyColorPalette;
begin
  p := TTyColorPalette.Create(AParent);
  p.AutoSize := False;
  p.Sections := [cpsNoColor];
  p.StyleOverride := '--colorpalette-swatch-size: 48';
  p.BiDiMode := bdRightToLeft;
  p.Parent := AParent;
  TControlAccess(p).Font.PixelsPerInch := APPI;
  Result := p;
end;

procedure TDeviceScaleControlsTest.TestNoneSwatchLineWidthMirrored;
begin
  CheckSwatchInk('No Color swatch, right to left', @BuildBigNoColorPaletteRtl, 160, 72);
end;

{ ---- Task 11 ---- }

function TDeviceScaleControlsTest.BuildListViewReport(AParent: TWinControl; APPI: Integer): TControl;
var
  lv: TTyListView;
  i: Integer;
  it: TTyListItem;
begin
  lv := TTyListView.Create(AParent);
  lv.Parent := AParent;
  TControlAccess(lv).Font.PixelsPerInch := APPI;
  lv.ViewStyle := lvsReport;
  lv.GridLines := True;
  lv.SmallImages := Images;
  lv.MultiSelect := True;
  lv.Columns.Add.Text := 'Name';
  lv.Columns.Add.Text := 'Size';
  lv.Columns.Add.Text := 'Kind';
  for i := 0 to 3 do
  begin
    it := lv.Items.Add;
    it.Caption := 'Item ' + IntToStr(i);
    it.ImageIndex := 0;
    it.SubItems.Add(IntToStr(i * 10) + ' KB');
    it.SubItems.Add('File');
  end;
  Result := lv;
end;

function TDeviceScaleControlsTest.BuildListViewMarquee(AParent: TWinControl; APPI: Integer): TControl;
begin
  { A rubber band in progress: pressed on the empty area below the rows, dragged up-left. }
  Result := BuildListViewReport(AParent, APPI);
  TControlAccess(Result).MouseDown(mbLeft, [ssLeft], 220, 140);
  TControlAccess(Result).MouseMove([ssLeft], 40, 50);
end;

function TDeviceScaleControlsTest.BuildListBoxScrolled(AParent: TWinControl; APPI: Integer): TControl;
var
  lb: TTyListBox;
  i: Integer;
begin
  lb := TTyListBox.Create(AParent);
  lb.Parent := AParent;
  TControlAccess(lb).Font.PixelsPerInch := APPI;
  for i := 0 to 29 do lb.Items.Add('Row number ' + IntToStr(i));
  lb.TopIndex := 5;
  Result := lb;
end;

function TDeviceScaleControlsTest.BuildAdvancedListBox(AParent: TWinControl; APPI: Integer): TControl;
var
  lb: TTyAdvancedListBox;
begin
  lb := TTyAdvancedListBox.Create(AParent);
  lb.Parent := AParent;
  TControlAccess(lb).Font.PixelsPerInch := APPI;
  lb.Images := Images;
  lb.AddItem('First', 'with a subtitle', 0);
  lb.AddItem('Second', 'another one', 0);
  Result := lb;
end;

procedure TDeviceScaleControlsTest.TabImage(Sender: TObject; AIndex: Integer; var AImageIndex: Integer);
begin
  AImageIndex := 0;
end;

function TDeviceScaleControlsTest.BuildTabSetOverflow(AParent: TWinControl; APPI: Integer): TControl;
var
  ts: TTyTabSet;
  i: Integer;
begin
  ts := TTyTabSet.Create(AParent);
  ts.Parent := AParent;
  TControlAccess(ts).Font.PixelsPerInch := APPI;
  ts.Images := Images;
  ts.OnGetImageIndex := @TabImage;
  for i := 0 to 9 do ts.Tabs.Add('Tab number ' + IntToStr(i));
  ts.TabIndex := 1;
  Result := ts;
end;

function TDeviceScaleControlsTest.BuildListGroupPanel(AParent: TWinControl; APPI: Integer): TControl;
var
  g: TTyListGroupPanel;
  gi: Integer;
begin
  g := TTyListGroupPanel.Create(AParent);
  g.Parent := AParent;
  TControlAccess(g).Font.PixelsPerInch := APPI;
  g.Images := Images;
  gi := g.AddGroup('Documents', 0);
  g.AddItem(gi, 'Report', 0);
  g.AddItem(gi, 'Letter', 0);
  gi := g.AddGroup('Pictures', 0);
  g.AddItem(gi, 'Holiday', 0);
  Result := g;
end;

function TDeviceScaleControlsTest.BuildValueListEditor(AParent: TWinControl; APPI: Integer): TControl;
var
  v: TTyValueListEditor;
begin
  v := TTyValueListEditor.Create(AParent);
  v.Parent := AParent;
  TControlAccess(v).Font.PixelsPerInch := APPI;
  v.Images := Images;
  v.AddRow('Name', 'Value').ImageIndex := 0;
  v.AddRow('Other', 'Thing');
  Result := v;
end;

procedure TDeviceScaleControlsTest.TestListViewReport;
begin
  CheckScale('TTyListView-report', @BuildListViewReport, 280, 140);
end;

procedure TDeviceScaleControlsTest.TestListViewMarquee;
begin
  CheckScale('TTyListView-marquee', @BuildListViewMarquee, 280, 160);
end;

procedure TDeviceScaleControlsTest.TestListViewHeaderRules;
const
  W = 280;
  H = 140;
var
  f: TForm;
  c: TControl;
  headerH: Integer;
begin
  f := TForm.CreateNew(nil);
  try
    f.SetBounds(0, 0, W + 40, H + 40);
    c := BuildListViewReport(f, 96);
    c.SetBounds(0, 0, W, H);
    headerH := TListViewAccess(c).CurrentMetrics.HeaderH;
  finally
    f.Free;
  end;
  AssertTrue('the report view has a header', headerH > 4);
  { Three 100-px columns in 280: two dividers inside the control. }
  CheckRules('the list view header dividers', @BuildListViewReport, W, H,
    Rect(0, 0, W, headerH), True, 2, 8);
end;

procedure TDeviceScaleControlsTest.TestListBoxScrolled;
begin
  CheckScale('TTyListBox-scrolled', @BuildListBoxScrolled, 160, 120);
end;

procedure TDeviceScaleControlsTest.TestAdvancedListBoxIcons;
begin
  CheckScale('TTyAdvancedListBox-icons', @BuildAdvancedListBox, 200, 120, CMaxMismatchBoldTitle);
end;

procedure TDeviceScaleControlsTest.TestTabSetOverflow;
begin
  CheckScale('TTyTabSet-overflow', @BuildTabSetOverflow, 240, 32);
end;

procedure TDeviceScaleControlsTest.TestListGroupPanelIcons;
begin
  CheckScale('TTyListGroupPanel-icons', @BuildListGroupPanel, 200, 160);
end;

procedure TDeviceScaleControlsTest.TestValueListEditorImage;
begin
  CheckScale('TTyValueListEditor-image', @BuildValueListEditor, 200, 80);
end;

{ ---- Task 12 ---- }

function TDeviceScaleControlsTest.NewTree(AParent: TWinControl; APPI: Integer;
  AColumns: Boolean): TTyTreeView;
var
  a, b: TTyTreeNodeItem;
  col: TTyColumn;
begin
  Result := TTyTreeView.Create(AParent);
  Result.Parent := AParent;
  TControlAccess(Result).Font.PixelsPerInch := APPI;
  { Sized here as well: the drag states below are set up with the mouse, on this layout. }
  Result.SetBounds(0, 0, CTreeW, CTreeH);
  Result.ShowTreeLines := False;
  Result.ShowSeparators := False;
  if AColumns then
  begin
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'Name';
    col.Width := 100;
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'Size';
    col.Width := 70;
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'Kind';
    col.Width := 70;
  end;
  a := Result.Items.AddChild(nil, 'Documents');
  b := Result.Items.AddChild(a, 'Reports');
  Result.Items.AddChild(b, 'First quarter');
  Result.Items.AddChild(b, 'Second quarter');
  Result.Items.AddChild(a, 'Letters');
  b := Result.Items.AddChild(nil, 'Pictures');
  Result.Items.AddChild(b, 'Holiday');
  Result.FullExpand;
end;

function TDeviceScaleControlsTest.BuildTreeLines(AParent: TWinControl; APPI: Integer): TControl;
var
  t: TTyTreeView;
begin
  t := NewTree(AParent, APPI, False);
  t.ShowTreeLines := True;
  Result := t;
end;

function TDeviceScaleControlsTest.BuildTreeSeparators(AParent: TWinControl; APPI: Integer): TControl;
var
  t: TTyTreeView;
begin
  t := NewTree(AParent, APPI, False);
  t.ShowSeparators := True;
  Result := t;
end;

function TDeviceScaleControlsTest.BuildTreeMixedCheck(AParent: TWinControl; APPI: Integer): TControl;
var
  t: TTyTreeView;
  i: Integer;
begin
  t := NewTree(AParent, APPI, False);
  t.Options := t.Options + [toCheckSupport];
  for i := 0 to t.Items.Count - 1 do
  begin
    t.Items[i].CheckType := ctTriStateCheckBox;
    if i mod 2 = 0 then t.Items[i].CheckState := csMixed;
  end;
  t.FullExpand;   // switching the check support on folds the tree back
  Result := t;
end;

function TDeviceScaleControlsTest.BuildTreeColumns(AParent: TWinControl; APPI: Integer): TControl;
var
  t: TTyTreeView;
begin
  t := NewTree(AParent, APPI, True);
  t.ShowTreeLines := True;
  Result := t;
end;

function TDeviceScaleControlsTest.BuildTreeColumnDrag(AParent: TWinControl; APPI: Integer): TControl;
var
  t: TTyTreeView;
  y: Integer;
begin
  { "Name" pressed in the header and dragged over "Size": the ghost over Name, the drop caret at
    Size's left edge. }
  t := NewTree(AParent, APPI, True);
  y := t.ContentRect.Top div 2;
  TControlAccess(t).MouseDown(mbLeft, [ssLeft], 40, y);
  TControlAccess(t).MouseMove([ssLeft], 130, y);
  Result := t;
end;

function TDeviceScaleControlsTest.BuildTreeDropMark(AParent: TWinControl; APPI: Integer): TControl;
var
  t: TTyTreeView;
  target: PTyTreeNode;
begin
  t := NewTree(AParent, APPI, False);
  target := t.Items[2].Node;   // "First quarter", a level-2 row in the middle
  TTreeAccess(t).SetActiveDragState(target, target, TTyTreeDropMode(FMode));
  Result := t;
end;

procedure TDeviceScaleControlsTest.TestTreeLines;
begin
  CheckScale('TTyTreeView-lines', @BuildTreeLines, CTreeW, CTreeH);
end;

procedure TDeviceScaleControlsTest.TestTreeSeparators;
begin
  CheckScale('TTyTreeView-separators', @BuildTreeSeparators, CTreeW, CTreeH);
end;

procedure TDeviceScaleControlsTest.TestTreeMixedCheck;
begin
  CheckScale('TTyTreeView-mixed-check', @BuildTreeMixedCheck, CTreeW, CTreeH);
end;

procedure TDeviceScaleControlsTest.TestTreeColumnsWithLines;
begin
  CheckScale('TTyTreeView-columns', @BuildTreeColumns, CTreeW, CTreeH);
end;

procedure TDeviceScaleControlsTest.TestTreeHeaderRules;
var
  f: TForm;
  c: TControl;
  band: TRect;
begin
  { As TestListViewHeaderRules. The band is the header above the content, between the
    content's sides (inside the frame). }
  f := TForm.CreateNew(nil);
  try
    f.SetBounds(0, 0, CTreeW + 40, CTreeH + 40);
    c := BuildTreeColumns(f, 96);
    band := TTyTreeView(c).ContentRect;
    band := Rect(band.Left, 0, band.Right, band.Top);
  finally
    f.Free;
  end;
  AssertTrue('the tree has a header', band.Bottom > 8);
  { Two dividers between three sections. }
  CheckRules('the tree header dividers', @BuildTreeColumns, CTreeW, CTreeH, band, True, 2, 8);
end;

procedure TDeviceScaleControlsTest.TestTreeSeparatorRules;
var
  f: TForm;
  c: TControl;
  band: TRect;
begin
  f := TForm.CreateNew(nil);
  try
    f.SetBounds(0, 0, CTreeW + 40, CTreeH + 40);
    c := BuildTreeSeparators(f, 96);
    band := TTyTreeView(c).ContentRect;
  finally
    f.Free;
  end;
  { A rule under each of the two top-level rows. }
  CheckRules('the tree row separators', @BuildTreeSeparators, CTreeW, CTreeH, band, False, 2, 8);
end;

procedure TDeviceScaleControlsTest.TestTreeColumnDrag;
begin
  CheckScale('TTyTreeView-column-drag', @BuildTreeColumnDrag, CTreeW, CTreeH);
end;

procedure TDeviceScaleControlsTest.TestTreeDropAbove;
begin
  FMode := Ord(dmAbove);
  CheckScale('TTyTreeView-drop-above', @BuildTreeDropMark, CTreeW, CTreeH);
end;

procedure TDeviceScaleControlsTest.TestTreeDropBelow;
begin
  FMode := Ord(dmBelow);
  CheckScale('TTyTreeView-drop-below', @BuildTreeDropMark, CTreeW, CTreeH);
end;

procedure TDeviceScaleControlsTest.TestTreeDropOn;
begin
  FMode := Ord(dmOn);
  CheckScale('TTyTreeView-drop-on', @BuildTreeDropMark, CTreeW, CTreeH);
end;

{ ---- Task 14 ---- }

function TDeviceScaleControlsTest.BuildTabSheet(AParent: TWinControl; APPI: Integer): TControl;
var
  s: TTyTabSheet;
begin
  if FSheetTheme = nil then
  begin
    FSheetTheme := TTyStyleController.Create(nil);
    FSheetTheme.LoadThemeCss('TyTabSheet { background: #DCE6F0; border-width: 2px; ' +
      'border-color: #506070; border-radius: 8px; }');
  end;
  s := TTyTabSheet.Create(AParent);
  s.Parent := AParent;
  TControlAccess(s).Font.PixelsPerInch := APPI;
  s.Controller := FSheetTheme;
  Result := s;
end;

procedure TDeviceScaleControlsTest.TestTabSheetThroughItsCache;
begin
  CheckScale('TTyTabSheet', @BuildTabSheet, 160, 100);
end;

{ ---- plan B Task 6: the scroll bar's layers ---- }

function TDeviceScaleControlsTest.BarTheme: TTyStyleController;
begin
  { A coloured, rounded host frame and a bar unlike the host's face, so the bar's three layers
    -- host background, body, host frame -- each have ink of their own. }
  if FBarTheme = nil then
  begin
    FBarTheme := TTyStyleController.Create(nil);
    FBarTheme.LoadThemeCss(':root { --scrollbar-size: 14; --scrollbar-auto-hide: 1000; }' +
      'TyMemo { background: #FFFFFF; color: #000000; border-color: #506070; ' +
      'border-width: 2px; border-radius: 8px; padding: 6px; }' +
      'TyScrollBar { background: #C8D0D8; color: #404040; border-width: 0px; }' +
      'TyScrollThumb { background: #304050; }');
  end;
  Result := FBarTheme;
end;

function TDeviceScaleControlsTest.BuildEmbeddedBar(AParent: TWinControl; APPI: Integer): TControl;
var
  m: TMemoAccess;
  bar: TTyScrollBar;
  i: Integer;
begin
  m := TMemoAccess.Create(AParent);
  m.Parent := AParent;
  m.Controller := BarTheme;
  m.Font.PixelsPerInch := APPI;
  m.SetBounds(0, 0, 160, 100);
  m.ScrollBars := ssAutoVertical;
  for i := 1 to 40 do m.Lines.Add('line ' + IntToStr(i));
  bar := m.SettledBar;
  AssertNotNull('precondition: the memo docks a vertical bar', bar);
  AssertEquals('precondition: the bar touches the memo''s right edge', m.Width,
    bar.Left + bar.Width);
  AssertTrue('precondition: the bar is embedded', bar.IsEmbedded);
  bar.NoteActivity;
  Result := bar;
end;

function TDeviceScaleControlsTest.BuildFadingBar(AParent: TWinControl; APPI: Integer): TControl;
var
  bar: TTyScrollBar;
begin
  bar := TTyScrollBar.Create(AParent);
  bar.Parent := AParent;
  bar.Controller := BarTheme;
  TControlAccess(bar).Font.PixelsPerInch := APPI;
  bar.Kind := sbVertical;
  bar.Max := 100;
  bar.PageSize := 20;
  bar.Position := 30;
  bar.NoteActivity;
  bar.AutoHideTick(2000);
  bar.AutoHideTick(TyScrollBarFadeOutMs div 3);
  AssertTrue('precondition: the bar is part way through its fade',
    (bar.FadeLevel > 0.01) and (bar.FadeLevel < 0.99));
  Result := bar;
end;

procedure TDeviceScaleControlsTest.TestEmbeddedBarComposesAtTheDeviceScale;
begin
  CheckScale('TTyScrollBar-embedded', @BuildEmbeddedBar, 0, 0);
end;

procedure TDeviceScaleControlsTest.TestFadingBarComposesAtTheDeviceScale;
begin
  CheckScale('TTyScrollBar-fading', @BuildFadingBar, 14, 120);
end;

function TDeviceScaleControlsTest.BuildToolWindow(AParent: TWinControl; APPI: Integer): TControl;
var
  w: TTyToolWindow;
begin
  if FSheetTheme = nil then
  begin
    FSheetTheme := TTyStyleController.Create(nil);
    FSheetTheme.LoadThemeCss('TyTabSheet { background: #DCE6F0; border-width: 2px; ' +
      'border-color: #506070; border-radius: 8px; }' +
      'TyToolWindow { background: #DCE6F0; border-width: 2px; border-color: #506070; ' +
      'border-radius: 8px; color: #102030; }');
  end;
  w := TTyToolWindow.Create(AParent);
  w.Parent := AParent;
  TControlAccess(w).Font.PixelsPerInch := APPI;
  w.Controller := FSheetTheme;
  w.Caption := 'Explorer';
  Result := w;
end;

function TDeviceScaleControlsTest.BuildToolWindowBar(AParent: TWinControl; APPI: Integer): TControl;
var
  bar: TTyToolWindowBar;
  list: TTyLucideImageList;
  a, b: TTyToolWindow;
begin
  bar := TTyToolWindowBar.Create(AParent);
  bar.Parent := AParent;
  TControlAccess(bar).Font.PixelsPerInch := APPI;
  list := TTyLucideImageList.Create(AParent);
  list.Names.Text := 'house';
  bar.Images := list;
  a := TTyToolWindow.Create(AParent);
  a.Parent := bar;
  a.ImageName := 'house';
  b := TTyToolWindow.Create(AParent);
  b.Parent := bar;
  b.ImageName := 'house';
  bar.ActiveWindow := a;
  Result := bar;
end;

function TDeviceScaleControlsTest.BuildDBNavigator(AParent: TWinControl; APPI: Integer): TControl;
var
  n: TTyDBNavigator;
begin
  n := TTyDBNavigator.Create(AParent);
  n.Parent := AParent;
  TControlAccess(n).Font.PixelsPerInch := APPI;
  n.Images := Images;   // one picture: the first button's
  Result := n;
end;

function TDeviceScaleControlsTest.BuildDBNavigatorLucide(AParent: TWinControl;
  APPI: Integer): TControl;
var
  n: TTyDBNavigator;
  list: TTyLucideImageList;
begin
  list := TTyLucideImageList.Create(AParent);
  list.Width := 12;
  list.Height := 12;
  list.Names.Text := 'house'#10'file'#10'search';
  n := TTyDBNavigator.Create(AParent);
  n.Parent := AParent;
  TControlAccess(n).Font.PixelsPerInch := APPI;
  n.Images := list;
  Result := n;
end;

procedure TDeviceScaleControlsTest.TestDBNavigatorLucideImages;
begin
  CheckScale('TTyDBNavigator-lucide', @BuildDBNavigatorLucide, 240, 28);
end;

procedure TDeviceScaleControlsTest.TestToolWindowThroughItsCache;
begin
  CheckScale('TTyToolWindow', @BuildToolWindow, 200, 140);
end;

procedure TDeviceScaleControlsTest.TestToolWindowBarStripIcons;
begin
  CheckScale('TTyToolWindowBar-strip', @BuildToolWindowBar, 200, 160);
end;

procedure TDeviceScaleControlsTest.TestDBNavigatorImages;
begin
  CheckScale('TTyDBNavigator-images', @BuildDBNavigator, 240, 28);
end;

procedure TDeviceScaleControlsTest.TestEmbeddedBarRedrawsTheHostFrameAtTheDeviceScale;
var
  f: TForm;
  bar: TTyScrollBar;
  hostRaster, barRaster: TBGRABitmap;
  ph, pb: TBGRAPixel;
  x, y, checked, outside, dr, dg, db: Integer;
  bad: string;
begin
  f := TForm.CreateNew(nil);
  hostRaster := nil;
  barRaster := nil;
  try
    f.SetBounds(0, 0, 200, 140);
    bar := TTyScrollBar(BuildEmbeddedBar(f, 96));
    AssertEquals('precondition: the bar runs the host''s whole height', bar.Parent.Height, bar.Height);
    hostRaster := TyPaintOwnSurface(bar.Parent, 2);
    barRaster := TyPaintOwnSurface(bar, 2);
    checked := 0;
    outside := 0;
    bad := '';
    for y := 0 to barRaster.Height - 1 do
      for x := 0 to barRaster.Width - 1 do
      begin
        ph := hostRaster.GetPixel(2 * bar.Left + x, 2 * bar.Top + y);
        { the host's face (#FFFFFF): the bar's body goes there }
        if (ph.red = 255) and (ph.green = 255) and (ph.blue = 255) then Continue;
        Inc(checked);
        { the parent's background outside the corner's arc, as far from the border as from the
          face: the body must not be there }
        if (ph.red > 200) and (ph.red < 250) then Inc(outside);
        pb := barRaster.GetPixel(x, y);
        dr := ph.red;
        dr := Abs(dr - pb.red);
        dg := ph.green;
        dg := Abs(dg - pb.green);
        db := ph.blue;
        db := Abs(db - pb.blue);
        if (bad = '') and ((dr > 8) or (dg > 8) or (db > 8)) then
          bad := Format('(%d,%d): the host draws (%d,%d,%d), the bar (%d,%d,%d)',
            [x, y, ph.red, ph.green, ph.blue, pb.red, pb.green, pb.blue]);
      end;
    AssertTrue(Format('precondition: the frame runs under the whole bar (%d frame pixels, %d rows)',
      [checked, barRaster.Height]), checked >= barRaster.Height);
    AssertTrue(Format('precondition: the bar covers the host''s corners (%d pixels outside the arc)',
      [outside]), outside >= 8);
    AssertEquals('the bar redraws the host''s frame at S = 2', '', bad);
  finally
    barRaster.Free;
    hostRaster.Free;
    f.Free;
  end;
end;

initialization
  RegisterTest(TDeviceScaleControlsTest);

end.
