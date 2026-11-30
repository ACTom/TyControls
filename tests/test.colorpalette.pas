unit test.colorpalette;
{$mode objfpc}{$H+}

{ TTyColorPalette (#294): the colour card -- Automatic, No Color, theme colours with their
  lighter and darker rows, standard colours, recent colours, More Colors. The entries, the
  picking, the keyboard, the hints, the size it asks for, the pictures it draws, the form file.

  No test opens a dialog: More Colors goes through OnMoreColors, or through a probe whose
  RunColorDialog records that the dialog would have opened. }

interface

uses
  Classes, SysUtils, Types, Math, Graphics, Controls, LCLType, LMessages, Forms,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.ColorMath, tyControls.ColorGrid,
  tyControls.ColorPalette;

type
  TPalProbe = class(TTyColorPalette)
  public
    DialogCalls: Integer;
    DialogStart: TColor;
    DialogAnswer: Boolean;
    DialogColor: TColor;
    function RunColorDialog(var AColor: TColor): Boolean; override;
    procedure Lay;
    procedure ClickAt(X, Y: Integer);
    procedure ClickEntry(AIndex: Integer);
    procedure HoverAt(X, Y: Integer);
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure Enter;
    procedure Shot(ABmp: TBGRABitmap);
    procedure Pref(out W, H: Integer);
  end;

  TColorPaletteTest = class(TTestCase)
  private
    FLog: string;
    FPicked: TColor;
    procedure NoteChange(Sender: TObject);
    procedure NotePicked(Sender: TObject; AColor: TColor);
    procedure MoreAccept(Sender: TObject; var AColor: TColor; var AHandled, AAccepted: Boolean);
    procedure MoreRefuse(Sender: TObject; var AColor: TColor; var AHandled, AAccepted: Boolean);
    procedure MoreLookOnly(Sender: TObject; var AColor: TColor; var AHandled, AAccepted: Boolean);
    function NewPal: TPalProbe;
  published
    procedure TestColorItemsApi;
    procedure TestDefaultContentAndOrder;
    procedure TestEachSectionSwitchedOffLeavesNoRoomAndNoEntries;
    procedure TestNoColorRowWhenSwitchedOn;
    procedure TestEmptySetsTakeNoRoom;
    procedure TestVariantRowsZeroAndFive;
    procedure TestAClickPicks;
    procedure TestAutomaticAndNoColorReportTheirSentinels;
    procedure TestSelectedColorMarksTheFirstMatch;
    procedure TestTheSelectionRingIsAroundThatSwatchOnly;
    procedure TestPickingTheSelectedColorFiresPickedNotChange;
    procedure TestMoreColorsThroughTheEvent;
    procedure TestMoreColorsOpensTheDialogWhenNotHandled;
    procedure TestRecentColorsDeduplicateAndCap;
    procedure TestKeyboardWalkOverAFullCard;
    procedure TestKeyboardWalkWithSectionsMissing;
    procedure TestRightToLeftMirrorsTheSwatchOrder;
    procedure TestPreferredSizeGrowsWithRowsAndARecentColour;
    procedure TestCaptionsReplaced;
    procedure TestHintTextPerEntry;
    procedure TestGeometryScalesAt144Dpi;
    procedure TestTheTokensAreHonouredFromStyleOverride;
    procedure TestStreamingDefaultWritesNeitherSet;
    procedure TestStreamingRoundTrips;
    procedure TestANarrowOrEmptyCardDrawsNothingOutsideItself;
    procedure TestHoverFillsATextRow;
    { the theme section wraps in chunks of Columns }
    procedure TestElevenThemeColoursWrapInChunks;
    procedure TestTwentyFiveThemeColoursWrapInChunks;
    procedure TestAWrappedThemeSectionWithoutVariants;
    procedure TestAWrappedThemeSectionRightToLeft;
    procedure TestTheKeyboardWalksAWrappedThemeSection;
    { a system colour and the sentinels in a colour set }
    procedure TestASystemColourInASetIsMarked;
    procedure TestTheSameRgbMarksASystemColourAndTheOtherWayRound;
    procedure TestSentinelsInASetDrawAsTheirRows;
    procedure TestSentinelsInASetReportThemselvesAndAreNamedAfterTheirRows;
    { the keyboard keeps the column the user chose }
    procedure TestTheColumnSticksThroughANarrowRow;
    procedure TestTheColumnSticksThroughATextRow;
    procedure TestTheColumnSticksThroughAWrappedThemeSection;
    { CM_HINTSHOW as LCL sends it }
    procedure TestTheHintMessageOverASwatch;
    procedure TestTheHintMessageOverAGap;
    procedure TestTheHintMessageOverAVariant;
    procedure TestTheHintMessageOverATextRow;
    { Enabled = False }
    procedure TestADisabledCardTakesNoPointerNorKeys;
    procedure TestADisabledCardDimsItsSwatchesAndRing;
    { the size a new card has }
    procedure TestANewCardHasItsPreferredSize;
    procedure TestTheDpiPassLeavesAFixedSizeAlone;
    { the layout is kept until something it depends on changes }
    procedure TestPointerMovesAndPaintsDoNotRebuildTheLayout;
    procedure TestEachInputOfTheLayoutRebuildsIt;
    { --colorpalette-caption-weight }
    procedure TestTheCaptionWeightTokenMakesCaptionsBold;
  end;

implementation

function Hex(ARGB: LongWord): TColor;
begin
  Result := RGBToColor((ARGB shr 16) and $FF, (ARGB shr 8) and $FF, ARGB and $FF);
end;

function Px(ABmp: TBGRABitmap; X, Y: Integer): TBGRAPixel;
begin
  Result := ABmp.GetPixel(X, Y);
end;

function SameInk(const A: TBGRAPixel; AColor: TColor; ATol: Integer = 8): Boolean;
begin
  Result := (Abs(A.red - Red(AColor)) <= ATol) and (Abs(A.green - Green(AColor)) <= ATol) and
    (Abs(A.blue - Blue(AColor)) <= ATol);
end;

function IsAccent(const A: TBGRAPixel): Boolean;
begin
  { The default theme's accent, #3B82F6: blue well above red. }
  Result := (A.blue > 180) and (A.red < 140) and (A.blue - A.red > 80);
end;

{ TPalProbe }

function TPalProbe.RunColorDialog(var AColor: TColor): Boolean;
begin
  Inc(DialogCalls);
  DialogStart := AColor;
  Result := DialogAnswer;
  if Result then AColor := DialogColor;
end;

procedure TPalProbe.Pref(out W, H: Integer);
begin
  W := 0; H := 0;
  CalculatePreferredSize(W, H, False);
end;

procedure TPalProbe.Lay;
var w, h: Integer;
begin
  Pref(w, h);
  SetBounds(0, 0, w, h);
end;

procedure TPalProbe.ClickAt(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
  MouseUp(mbLeft, [], X, Y);
end;

procedure TPalProbe.ClickEntry(AIndex: Integer);
var r: TRect;
begin
  r := EntryRect(AIndex);
  ClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
end;

procedure TPalProbe.HoverAt(X, Y: Integer);
begin
  MouseMove([], X, Y);
end;

procedure TPalProbe.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

procedure TPalProbe.Enter;
begin
  DoEnter;
end;

procedure TPalProbe.Shot(ABmp: TBGRABitmap);
var host: TBitmap;
begin
  host := TBitmap.Create;
  try
    host.PixelFormat := pf32bit;
    host.SetSize(Width, Height);
    host.Canvas.Brush.Color := clFuchsia;
    host.Canvas.FillRect(0, 0, Width, Height);
    RenderTo(host.Canvas, Rect(0, 0, Width, Height), Font.PixelsPerInch);
    ABmp.Assign(host);
  finally
    host.Free;
  end;
end;

{ TColorPaletteTest }

function TColorPaletteTest.NewPal: TPalProbe;
begin
  Result := TPalProbe.Create(nil);
  Result.Lay;
  FLog := '';
  FPicked := clNone;
end;

procedure TColorPaletteTest.NoteChange(Sender: TObject);
begin
  FLog := FLog + 'change;';
end;

procedure TColorPaletteTest.NotePicked(Sender: TObject; AColor: TColor);
begin
  FLog := FLog + 'picked;';
  FPicked := AColor;
end;

procedure TColorPaletteTest.MoreAccept(Sender: TObject; var AColor: TColor;
  var AHandled, AAccepted: Boolean);
begin
  FLog := FLog + 'more;';
  AColor := Hex($123456);
  AHandled := True;
  AAccepted := True;
end;

procedure TColorPaletteTest.MoreRefuse(Sender: TObject; var AColor: TColor;
  var AHandled, AAccepted: Boolean);
begin
  FLog := FLog + 'more;';
  AColor := Hex($654321);
  AHandled := True;
  AAccepted := False;
end;

procedure TColorPaletteTest.MoreLookOnly(Sender: TObject; var AColor: TColor;
  var AHandled, AAccepted: Boolean);
begin
  FLog := FLog + 'more;';
end;

{ Red when the collection's helpers lose their meaning (a hint stops counting as a
  difference, AssignColors appends). }
procedure TColorPaletteTest.TestColorItemsApi;
var items: TTyColorItems; it: TTyColorItem;
begin
  items := TTyColorItems.Create(nil);
  try
    it := items.Add(clRed, 'Red');
    items.Add(clLime);
    AssertEquals('two', 2, items.Count);
    AssertTrue('colour', it.Color = clRed);
    AssertEquals('hint', 'Red', it.Hint);
    AssertEquals('display hint is the hint', 'Red', it.DisplayHint);
    AssertEquals('no hint: #RRGGBB', '#00FF00', items[1].DisplayHint);
    AssertEquals('index of lime', 1, items.IndexOfColor(clLime));
    AssertEquals('index of blue', -1, items.IndexOfColor(clBlue));
    AssertFalse('a hint makes the set differ', items.SameColors([clRed, clLime]));
    items.AssignColors([clRed, clLime]);
    AssertEquals('replaced, not appended', 2, items.Count);
    AssertTrue('same colours', items.SameColors([clRed, clLime]));
    AssertFalse('other order', items.SameColors([clLime, clRed]));
    AssertFalse('other length', items.SameColors([clRed]));
    AssertTrue('a new item is black', TTyColorItem(items.Add).Color = clBlack);
  finally
    items.Free;
  end;
end;

{ Red when an entry goes missing, or the reading order (base row, then each variant row
  across) changes. }
procedure TColorPaletteTest.TestDefaultContentAndOrder;
var p: TPalProbe; i, r: Integer; theme, std: TTyColorArray;
begin
  p := NewPal;
  try
    theme := TyColorPaletteDefaultThemeColors;
    std := TyColorPaletteDefaultStandardColors;
    AssertEquals('theme base', '#156082', Format('#%.2X%.2X%.2X',
      [Red(theme[4]), Green(theme[4]), Blue(theme[4])]));
    AssertEquals('standard first', '#C00000', Format('#%.2X%.2X%.2X',
      [Red(std[0]), Green(std[0]), Blue(std[0])]));
    AssertEquals('1 + 10 + 50 + 10 + 1 entries', 72, p.EntryCount);
    AssertTrue('automatic first', p.EntryKind(0) = cpsAutomatic);
    AssertTrue('automatic reports clDefault', p.EntryColor(0) = clDefault);
    for i := 0 to 9 do
    begin
      AssertTrue('theme base ' + IntToStr(i), p.EntryKind(1 + i) = cpsTheme);
      AssertTrue('theme base colour ' + IntToStr(i), p.EntryColor(1 + i) = theme[i]);
      for r := 1 to 5 do
        AssertTrue(Format('variant %d of %d', [r, i]),
          p.EntryColor(1 + 10 * r + i) = TyColorVariant(theme[i], r));
      AssertTrue('standard ' + IntToStr(i), p.EntryKind(61 + i) = cpsStandard);
      AssertTrue('standard colour ' + IntToStr(i), p.EntryColor(61 + i) = std[i]);
    end;
    AssertTrue('more colors last', p.EntryKind(71) = cpsMoreColors);
    { Reading order is also the geometry's: across, then down. }
    AssertTrue('base 1 right of base 0', p.EntryRect(2).Left > p.EntryRect(1).Left);
    AssertTrue('variant row below base row', p.EntryRect(11).Top > p.EntryRect(1).Bottom);
    AssertTrue('variant rows packed tight', p.EntryRect(21).Top = p.EntryRect(11).Bottom);
    AssertTrue('standard below the variants', p.EntryRect(61).Top > p.EntryRect(51).Bottom);
    AssertTrue('more below standard', p.EntryRect(71).Top > p.EntryRect(61).Bottom);
  finally
    p.Free;
  end;
end;

{ Red when a switched-off section still takes room or leaves entries behind. }
procedure TColorPaletteTest.TestEachSectionSwitchedOffLeavesNoRoomAndNoEntries;
var
  p: TPalProbe;
  s: TTyColorPaletteSection;
  w0, h0, w, h, i: Integer;
  lost: array[TTyColorPaletteSection] of Integer;
begin
  lost[cpsAutomatic] := 1; lost[cpsNoColor] := 0; lost[cpsTheme] := 60;
  lost[cpsStandard] := 10; lost[cpsRecent] := 0; lost[cpsMoreColors] := 1;
  p := NewPal;
  try
    p.Pref(w0, h0);
    for s := Low(s) to High(s) do
    begin
      if not (s in TyColorPaletteDefaultSections) then Continue;
      p.Sections := TyColorPaletteDefaultSections - [s];
      p.Lay;
      p.Pref(w, h);
      AssertEquals('entries without ' + IntToStr(Ord(s)), 72 - lost[s], p.EntryCount);
      for i := 0 to p.EntryCount - 1 do
        AssertTrue('no entry of the section ' + IntToStr(Ord(s)), p.EntryKind(i) <> s);
      if lost[s] > 0 then
        AssertTrue('less height without ' + IntToStr(Ord(s)), h < h0)
      else
        AssertEquals('no recent colours: the same height', h0, h);
    end;
    p.Sections := [];
    p.Lay;
    p.Pref(w, h);
    AssertEquals('nothing: no entries', 0, p.EntryCount);
    AssertEquals('nothing: the padding alone', 16, h);
    AssertTrue('nothing: still as wide as a row of swatches', w >= 10 * 16 + 9 * 4);
  finally
    p.Free;
  end;
end;

{ Red when No Color does not take its row under Automatic, or reports anything but clNone. }
procedure TColorPaletteTest.TestNoColorRowWhenSwitchedOn;
var p: TPalProbe; w, h0, h: Integer;
begin
  p := NewPal;
  try
    p.Pref(w, h0);
    p.Sections := p.Sections + [cpsNoColor];
    p.Lay;
    p.Pref(w, h);
    AssertEquals('one row more', h0 + 26, h);
    AssertEquals('one entry more', 73, p.EntryCount);
    AssertTrue('second entry', p.EntryKind(1) = cpsNoColor);
    AssertTrue('reports clNone', p.EntryColor(1) = clNone);
    AssertEquals('right under Automatic', p.EntryRect(0).Bottom, p.EntryRect(1).Top);
  finally
    p.Free;
  end;
end;

{ Red when an empty set still draws its caption or rows. }
procedure TColorPaletteTest.TestEmptySetsTakeNoRoom;
var p: TPalProbe; w, h0, h: Integer;
begin
  p := NewPal;
  try
    p.Pref(w, h0);
    p.ThemeColors.Clear;
    p.Lay;
    p.Pref(w, h);
    AssertEquals('no theme entries', 12, p.EntryCount);
    { caption 26 + base row 16 + wider gap 8 + five rows 80 + the gap before the block 8 }
    AssertEquals('the whole block gone', h0 - (26 + 16 + 8 + 80 + 8), h);
    p.StandardColors.Clear;
    p.Lay;
    p.Pref(w, h);
    AssertEquals('only automatic and more', 2, p.EntryCount);
  finally
    p.Free;
  end;
end;

{ Red when VariantRows is not honoured or the variant colours are not TyColorVariant's. }
procedure TColorPaletteTest.TestVariantRowsZeroAndFive;
var p: TPalProbe; i, w, h5, h0: Integer;
begin
  p := NewPal;
  try
    p.Pref(w, h5);
    p.VariantRows := 0;
    p.Lay;
    p.Pref(w, h0);
    AssertEquals('base row only', 22, p.EntryCount);
    AssertEquals('five rows and the wider gap less', h5 - 80 - 8, h0);
    p.VariantRows := 7;
    AssertEquals('clamped to 5', 5, p.VariantRows);
    p.VariantRows := -1;
    AssertEquals('clamped to 0', 0, p.VariantRows);
    p.VariantRows := 2;
    p.Lay;
    AssertEquals('two variant rows', 42, p.EntryCount);
    for i := 0 to 9 do
      AssertTrue('row 2 is TyColorVariant row 2',
        p.EntryColor(21 + i) = TyColorVariant(p.ThemeColors[i].Color, 2));
  finally
    p.Free;
  end;
end;

{ Red when a click stops picking, or the events change order. }
procedure TColorPaletteTest.TestAClickPicks;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.OnChange := @NoteChange;
    p.OnColorPicked := @NotePicked;
    p.ClickEntry(5);
    AssertTrue('selected the swatch', p.SelectedColor = p.ThemeColors[4].Color);
    AssertEquals('change, then picked', 'change;picked;', FLog);
    AssertTrue('picked the colour', FPicked = p.ThemeColors[4].Color);
    FLog := '';
    p.ClickEntry(61);
    AssertTrue('a standard colour', p.SelectedColor = p.StandardColors[0].Color);
    AssertEquals('again both', 'change;picked;', FLog);
    { A press on one swatch and a release on another picks nothing. }
    FLog := '';
    p.MouseDown(mbLeft, [], p.EntryRect(1).Left + 2, p.EntryRect(1).Top + 2);
    p.MouseUp(mbLeft, [], p.EntryRect(2).Left + 2, p.EntryRect(2).Top + 2);
    AssertEquals('no pick', '', FLog);
    { Between swatches: nothing. }
    p.ClickAt(p.EntryRect(1).Right + 1, p.EntryRect(1).Top + 2);
    AssertEquals('the gap picks nothing', '', FLog);
  finally
    p.Free;
  end;
end;

{ Red when Automatic or No Color reports black, or a real colour. }
procedure TColorPaletteTest.TestAutomaticAndNoColorReportTheirSentinels;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.Sections := p.Sections + [cpsNoColor];
    p.Lay;
    p.OnColorPicked := @NotePicked;
    p.SelectedColor := clRed;
    p.ClickEntry(0);
    AssertTrue('automatic -> clDefault', FPicked = clDefault);
    AssertTrue('selected clDefault', p.SelectedColor = clDefault);
    p.ClickEntry(1);
    AssertTrue('no color -> clNone', FPicked = clNone);
    AssertTrue('selected clNone', p.SelectedColor = clNone);
  finally
    p.Free;
  end;
end;

{ Red when the mark goes to a later duplicate, or a sentinel is matched as black. }
procedure TColorPaletteTest.TestSelectedColorMarksTheFirstMatch;
var p: TPalProbe;
begin
  p := NewPal;
  try
    AssertEquals('clDefault marks Automatic', 0, p.SelectedEntry);
    p.SelectedColor := clBlack;
    AssertEquals('black is theme base 1', 2, p.SelectedEntry);
    p.SelectedColor := p.StandardColors[3].Color;
    AssertEquals('a standard colour', 64, p.SelectedEntry);
    { The same colour in the theme row comes first. }
    p.ThemeColors[6].Color := p.StandardColors[3].Color;
    AssertEquals('first match in reading order', 7, p.SelectedEntry);
    p.SelectedColor := Hex($010203);
    AssertEquals('no match marks nothing', -1, p.SelectedEntry);
    p.SelectedColor := clNone;
    AssertEquals('clNone without No Color marks nothing', -1, p.SelectedEntry);
    p.Sections := p.Sections + [cpsNoColor];
    AssertEquals('clNone marks No Color', 1, p.SelectedEntry);
    p.Sections := p.Sections - [cpsAutomatic];
    p.SelectedColor := clDefault;
    AssertEquals('clDefault without Automatic marks nothing (not the black swatch)', -1,
      p.SelectedEntry);
  finally
    p.Free;
  end;
end;

{ Red when the selection ring is not drawn, or drawn around a second swatch of that colour. }
procedure TColorPaletteTest.TestTheSelectionRingIsAroundThatSwatchOnly;
var p: TPalProbe; bmp: TBGRABitmap; a, b: TRect;
begin
  p := NewPal;
  bmp := TBGRABitmap.Create;
  try
    p.ThemeColors[6].Color := p.StandardColors[3].Color;
    p.SelectedColor := p.StandardColors[3].Color;
    a := p.EntryRect(7);
    b := p.EntryRect(64);
    p.Shot(bmp);
    AssertTrue('ring above the theme swatch', IsAccent(Px(bmp, (a.Left + a.Right) div 2, a.Top - 1)));
    AssertTrue('ring left of the theme swatch', IsAccent(Px(bmp, a.Left - 1, (a.Top + a.Bottom) div 2)));
    AssertFalse('no ring above the standard swatch', IsAccent(Px(bmp, (b.Left + b.Right) div 2, b.Top - 1)));
    AssertFalse('no ring above the next theme swatch',
      IsAccent(Px(bmp, (p.EntryRect(8).Left + p.EntryRect(8).Right) div 2, a.Top - 1)));
    { The swatch is filled with its own colour. }
    AssertTrue('swatch ink', SameInk(Px(bmp, (b.Left + b.Right) div 2, (b.Top + b.Bottom) div 2),
      p.StandardColors[3].Color));
    { clDefault: the ring is around Automatic's swatch, not the black one. }
    p.SelectedColor := clDefault;
    p.Shot(bmp);
    a := p.EntryRect(2);
    AssertFalse('no ring around the black swatch', IsAccent(Px(bmp, (a.Left + a.Right) div 2, a.Top - 1)));
  finally
    bmp.Free;
    p.Free;
  end;
end;

{ Red when PickColor of the colour already selected fires OnChange, or stops firing
  OnColorPicked. }
procedure TColorPaletteTest.TestPickingTheSelectedColorFiresPickedNotChange;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.SelectedColor := clRed;
    p.OnChange := @NoteChange;
    p.OnColorPicked := @NotePicked;
    p.PickColor(clRed);
    AssertEquals('picked only', 'picked;', FLog);
    FLog := '';
    p.SelectedColor := clBlue;
    AssertEquals('a write changes', 'change;', FLog);
  finally
    p.Free;
  end;
end;

{ Red when More Colors skips OnMoreColors, picks a refused colour, or keeps it out of the
  recent colours. }
procedure TColorPaletteTest.TestMoreColorsThroughTheEvent;
var p: TPalProbe; w, h0, h: Integer;
begin
  p := NewPal;
  try
    p.Pref(w, h0);
    p.OnChange := @NoteChange;
    p.OnColorPicked := @NotePicked;
    p.OnMoreColors := @MoreRefuse;
    p.ClickEntry(71);
    AssertEquals('asked, refused', 'more;', FLog);
    AssertEquals('no dialog', 0, p.DialogCalls);
    AssertEquals('nothing recent', 0, p.RecentColorCount);
    FLog := '';
    p.OnMoreColors := @MoreAccept;
    p.ChooseMoreColors;
    AssertEquals('asked, picked', 'more;change;picked;', FLog);
    AssertEquals('no dialog either', 0, p.DialogCalls);
    AssertTrue('selected', p.SelectedColor = Hex($123456));
    AssertEquals('one recent', 1, p.RecentColorCount);
    AssertTrue('the recent colour', p.RecentColor(0) = Hex($123456));
    p.Lay;
    AssertEquals('a recent entry', 73, p.EntryCount);
    AssertTrue('recent before more', p.EntryKind(71) = cpsRecent);
    AssertTrue('the recent entry selected', p.SelectedEntry = 71);
    p.Pref(w, h);
    AssertEquals('caption, row and gap more', h0 + 8 + 26 + 16, h);
  finally
    p.Free;
  end;
end;

{ Red when an unhandled More Colors does not reach the dialog, or starts it from a sentinel. }
procedure TColorPaletteTest.TestMoreColorsOpensTheDialogWhenNotHandled;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.OnMoreColors := @MoreLookOnly;
    p.ChooseMoreColors;
    AssertEquals('asked first', 'more;', FLog);
    AssertEquals('the dialog would open', 1, p.DialogCalls);
    AssertTrue('from black, not from clDefault', p.DialogStart = clBlack);
    AssertEquals('refused: nothing recent', 0, p.RecentColorCount);
    p.SelectedColor := clTeal;
    p.DialogAnswer := True;
    p.DialogColor := Hex($ABCDEF);
    p.OnMoreColors := nil;
    p.ChooseMoreColors;
    AssertEquals('again', 2, p.DialogCalls);
    AssertTrue('from the selected colour', p.DialogStart = clTeal);
    AssertTrue('accepted and picked', p.SelectedColor = Hex($ABCDEF));
    AssertTrue('recent', p.RecentColor(0) = Hex($ABCDEF));
  finally
    p.Free;
  end;
end;

{ Red when a colour shows twice in the recent row, the newest is not first, or the row
  grows past Columns. }
procedure TColorPaletteTest.TestRecentColorsDeduplicateAndCap;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.AddRecentColor(clRed);
    p.AddRecentColor(clBlue);
    p.AddRecentColor(clRed);
    AssertEquals('no duplicate', 2, p.RecentColorCount);
    AssertTrue('the latest first', p.RecentColor(0) = clRed);
    AssertTrue('then blue', p.RecentColor(1) = clBlue);
    p.AddRecentColor(clDefault);
    p.AddRecentColor(clNone);
    p.AddRecentColor(clBtnFace);
    AssertEquals('sentinels and system colours stay out', 2, p.RecentColorCount);
    p.Columns := 3;
    p.AddRecentColor(clLime);
    p.AddRecentColor(clYellow);
    p.AddRecentColor(clAqua);
    AssertEquals('capped at Columns', 3, p.RecentColorCount);
    AssertTrue('newest', p.RecentColor(0) = clAqua);
    AssertTrue('oldest kept', p.RecentColor(2) = clLime);
    AssertTrue('outside', p.RecentColor(3) = clNone);
    p.Columns := 2;
    AssertEquals('fewer columns, fewer recent', 2, p.RecentColorCount);
    p.ClearRecentColors;
    AssertEquals('cleared', 0, p.RecentColorCount);
  finally
    p.Free;
  end;
end;

{ Red when an arrow, Home or End lands anywhere but the next entry in its direction. }
procedure TColorPaletteTest.TestKeyboardWalkOverAFullCard;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.OnColorPicked := @NotePicked;
    AssertEquals('no focus mark yet', -1, p.FocusedEntry);
    p.Enter;
    AssertEquals('entering: the selected entry', 0, p.FocusedEntry);
    p.Key(VK_LEFT);
    AssertEquals('nothing before the first', 0, p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('down: the base row', 1, p.FocusedEntry);
    p.Key(VK_RIGHT);
    AssertEquals('right', 2, p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('down: variant row 1, same column', 12, p.FocusedEntry);
    p.Key(VK_END);
    AssertEquals('end of the row', 20, p.FocusedEntry);
    p.Key(VK_RIGHT);
    AssertEquals('right wraps to the next row', 21, p.FocusedEntry);
    p.Key(VK_HOME);
    AssertEquals('home of the row', 21, p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('up', 11, p.FocusedEntry);
    p.Key(VK_END, [ssCtrl]);
    AssertEquals('ctrl+end: More Colors', 71, p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('nothing below the last', 71, p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('up: the standard row', 61, p.FocusedEntry);
    p.Key(VK_RETURN);
    AssertTrue('enter picks', FPicked = p.StandardColors[0].Color);
    p.Key(VK_HOME, [ssCtrl]);
    AssertEquals('ctrl+home', 0, p.FocusedEntry);
    p.Key(VK_SPACE);
    AssertTrue('space picks', FPicked = clDefault);
  finally
    p.Free;
  end;
end;

{ Red when the walk assumes a section that is not there. }
procedure TColorPaletteTest.TestKeyboardWalkWithSectionsMissing;
var p: TPalProbe; k: Word;
begin
  p := NewPal;
  try
    p.Sections := [cpsStandard, cpsMoreColors];
    p.Lay;
    p.SelectedColor := p.StandardColors[4].Color;
    p.Enter;
    AssertEquals('the selected swatch', 4, p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('nothing above the standard row', 4, p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('down: More Colors', 10, p.FocusedEntry);
    k := VK_DOWN;
    p.KeyDown(k, []);
    AssertEquals('an arrow is used even at the edge (no focus leak)', 0, k);
    p.Sections := [];
    p.Lay;
    k := VK_DOWN;
    p.KeyDown(k, []);
    AssertEquals('nothing to walk: the key is left alone', VK_DOWN, k);
  finally
    p.Free;
  end;
end;

{ Red when right to left keeps the left-to-right swatch order, or paint and hit-test part. }
procedure TColorPaletteTest.TestRightToLeftMirrorsTheSwatchOrder;
var p: TPalProbe; bmp: TBGRABitmap; ltr, rtl: TRect;
begin
  p := NewPal;
  bmp := TBGRABitmap.Create;
  try
    ltr := p.EntryRect(61);
    p.BiDiMode := bdRightToLeft;
    rtl := p.EntryRect(61);
    AssertEquals('mirrored', p.ClientWidth - ltr.Right, rtl.Left);
    AssertTrue('first theme swatch on the right', p.EntryRect(1).Left > p.EntryRect(2).Left);
    AssertEquals('hit test agrees', 61, p.EntryAt((rtl.Left + rtl.Right) div 2, (rtl.Top + rtl.Bottom) div 2));
    p.Shot(bmp);
    AssertTrue('C00000 drawn at the mirrored place',
      SameInk(Px(bmp, (rtl.Left + rtl.Right) div 2, (rtl.Top + rtl.Bottom) div 2), Hex($C00000)));
    AssertFalse('not at the left-to-right place',
      SameInk(Px(bmp, (ltr.Left + ltr.Right) div 2, (ltr.Top + ltr.Bottom) div 2), Hex($C00000)));
    p.Key(VK_HOME, [ssCtrl]);
    p.Key(VK_DOWN);
    p.Key(VK_LEFT);
    AssertEquals('left reads forward right to left', 2, p.FocusedEntry);
  finally
    bmp.Free;
    p.Free;
  end;
end;

{ Red when the preferred size stops following the rows the card shows. }
procedure TColorPaletteTest.TestPreferredSizeGrowsWithRowsAndARecentColour;
var p: TPalProbe; w0, h0, w, h: Integer;
begin
  p := NewPal;
  try
    p.Pref(w0, h0);
    AssertEquals('ten swatches and the padding wide', 10 * 16 + 9 * 4 + 16, w0);
    p.Columns := 5;
    p.Pref(w, h);
    AssertTrue('narrower', w < w0);
    { theme: one more chunk -- the section gap, its base row, the wider gap, its five
      variant rows; standard: one more row (gap + 16) }
    AssertEquals('taller by the extra rows', h0 + (8 + 16 + 8 + 80) + (4 + 16), h);
    p.Columns := 10;
    p.AddRecentColor(clRed);
    p.Pref(w, h);
    AssertEquals('the recent block', h0 + 8 + 26 + 16, h);
  finally
    p.Free;
  end;
end;

{ Red when a caption property is ignored, or '' does not give the library's text back. }
procedure TColorPaletteTest.TestCaptionsReplaced;
var p: TPalProbe; w0, h, w: Integer;
begin
  p := NewPal;
  try
    AssertEquals('Automatic', p.CaptionText(cpsAutomatic));
    AssertEquals('No Color', p.CaptionText(cpsNoColor));
    AssertEquals('Theme Colors', p.CaptionText(cpsTheme));
    AssertEquals('Standard Colors', p.CaptionText(cpsStandard));
    AssertEquals('Recent Colors', p.CaptionText(cpsRecent));
    AssertEquals('More Colors…', p.CaptionText(cpsMoreColors));
    p.AutomaticCaption := 'Auto';
    p.NoColorCaption := 'None';
    p.ThemeCaption := 'Theme';
    p.StandardCaption := 'Standard';
    p.RecentCaption := 'Recent';
    p.MoreColorsCaption := 'Other…';
    AssertEquals('Auto', p.CaptionText(cpsAutomatic));
    AssertEquals('None', p.CaptionText(cpsNoColor));
    AssertEquals('Theme', p.CaptionText(cpsTheme));
    AssertEquals('Standard', p.CaptionText(cpsStandard));
    AssertEquals('Recent', p.CaptionText(cpsRecent));
    AssertEquals('Other…', p.CaptionText(cpsMoreColors));
    p.AutomaticCaption := '';
    AssertEquals('back to the library text', 'Automatic', p.CaptionText(cpsAutomatic));
    p.Pref(w0, h);
    p.ThemeCaption := 'A theme caption far wider than ten swatches can ever be';
    p.Pref(w, h);
    AssertTrue('a wide caption widens the card', w > w0);
  finally
    p.Free;
  end;
end;

{ Red when a swatch's hint loses the item's Hint, the hex fallback or a variant's name. }
procedure TColorPaletteTest.TestHintTextPerEntry;
var p: TPalProbe; v: TColor;
begin
  p := NewPal;
  try
    AssertEquals('theme base, no hint', '#FFFFFF', p.EntryHint(1));
    v := p.ThemeColors[4].Color;
    AssertEquals('variant: the base''s hex and the row name',
      Format('#%.2X%.2X%.2X, Lighter 80%%', [Red(v), Green(v), Blue(v)]), p.EntryHint(15));
    p.ThemeColors[4].Hint := 'Blue, Accent 1';
    AssertEquals('item hint', 'Blue, Accent 1', p.EntryHint(5));
    AssertEquals('item hint and the row name', 'Blue, Accent 1, Darker 25%', p.EntryHint(45));
    AssertEquals('standard', '#C00000', p.EntryHint(61));
    AssertEquals('automatic shows its caption, no hint', '', p.EntryHint(0));
    AssertEquals('more colors', '', p.EntryHint(71));
    AssertEquals('outside', '', p.EntryHint(-1));
    p.ShowSwatchHints := False;
    AssertEquals('switched off', '', p.EntryHint(1));
  finally
    p.Free;
  end;
end;

{ Red when the geometry ignores the PPI. }
procedure TColorPaletteTest.TestGeometryScalesAt144Dpi;
var p: TPalProbe; r, r2: TRect; w, h96, h: Integer;
begin
  p := NewPal;
  try
    p.Pref(w, h96);
    p.Font.PixelsPerInch := 144;
    p.Lay;
    r := p.EntryRect(1);
    r2 := p.EntryRect(2);
    AssertEquals('swatch 24 px', 24, r.Right - r.Left);
    AssertEquals('pitch 30 px', 30, r2.Left - r.Left);
    AssertEquals('row 39 px', 39, p.EntryRect(0).Bottom - p.EntryRect(0).Top);
    AssertEquals('padding 12 px', 12, p.EntryRect(0).Left);
    p.Pref(w, h);
    AssertEquals('width', 10 * 24 + 9 * 6 + 24, w);
    AssertEquals('height one and a half times', h96 * 3 div 2, h);
  finally
    p.Free;
  end;
end;

{ Red when a layout token is read from the theme only (not from the control's StyleOverride)
  or not at all. }
procedure TColorPaletteTest.TestTheTokensAreHonouredFromStyleOverride;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.StyleOverride := '--colorpalette-swatch-size: 20px; --colorpalette-gap: 2px; ' +
      '--colorpalette-padding: 3px; --colorpalette-row-height: 30px; ' +
      '--colorpalette-section-gap: 5px;';
    p.Lay;
    AssertEquals('swatch', 20, p.EntryRect(1).Right - p.EntryRect(1).Left);
    AssertEquals('gap', 22, p.EntryRect(2).Left - p.EntryRect(1).Left);
    AssertEquals('padding', 3, p.EntryRect(0).Left);
    AssertEquals('row', 30, p.EntryRect(0).Bottom - p.EntryRect(0).Top);
    { automatic row, section gap, caption row, then the base row }
    AssertEquals('section gap', 3 + 30 + 5 + 30, p.EntryRect(1).Top);
  finally
    p.Free;
  end;
end;

function StreamText(AComp: TComponent): string;
var bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(AComp);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetLength(Result, txt.Size);
    if txt.Size > 0 then Move(txt.Memory^, Result[1], txt.Size);
  finally
    bin.Free;
    txt.Free;
  end;
end;

procedure CopyByStream(ASrc, ADst: TComponent);
var bin: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  try
    bin.WriteComponent(ASrc);
    bin.Position := 0;
    bin.ReadComponent(ADst);
  finally
    bin.Free;
  end;
end;

{ Red when a default card writes its colour sets (or its sections, selection, rows) into
  every form file. }
procedure TColorPaletteTest.TestStreamingDefaultWritesNeitherSet;
var p: TTyColorPalette; s: string;
begin
  p := TTyColorPalette.Create(nil);
  try
    s := StreamText(p);
    AssertEquals('no theme colours', 0, Pos('ThemeColors', s));
    AssertEquals('no standard colours', 0, Pos('StandardColors', s));
    AssertEquals('no sections', 0, Pos('Sections', s));
    AssertEquals('no selected colour', 0, Pos('SelectedColor', s));
    AssertEquals('no variant rows', 0, Pos('VariantRows', s));
    AssertEquals('no columns', 0, Pos('Columns', s));
    AssertEquals('no tab stop', 0, Pos('TabStop', s));
    AssertEquals('no auto size', 0, Pos('AutoSize', s));
    AssertEquals('no hints switch', 0, Pos('ShowSwatchHints', s));
  finally
    p.Free;
  end;
end;

{ Red when a changed set, the sections or another property does not come back from the form
  file as it went in. }
procedure TColorPaletteTest.TestStreamingRoundTrips;
var a, b: TTyColorPalette;
begin
  a := TTyColorPalette.Create(nil);
  b := TTyColorPalette.Create(nil);
  try
    a.ThemeColors.AssignColors([clRed, clGreen, clBlue]);
    a.ThemeColors[1].Hint := 'Green';
    a.StandardColors[0].Color := clYellow;
    a.Sections := [cpsNoColor, cpsTheme, cpsMoreColors];
    a.SelectedColor := clNone;
    a.VariantRows := 3;
    a.Columns := 7;
    a.ThemeCaption := 'Palette';
    a.ShowSwatchHints := False;
    CopyByStream(a, b);
    AssertEquals('three theme colours', 3, b.ThemeColors.Count);
    AssertTrue('red', b.ThemeColors[0].Color = clRed);
    AssertTrue('blue', b.ThemeColors[2].Color = clBlue);
    AssertEquals('hint', 'Green', b.ThemeColors[1].Hint);
    AssertEquals('ten standard', 10, b.StandardColors.Count);
    AssertTrue('yellow', b.StandardColors[0].Color = clYellow);
    AssertTrue('sections', b.Sections = [cpsNoColor, cpsTheme, cpsMoreColors]);
    AssertTrue('clNone kept, not black', b.SelectedColor = clNone);
    AssertEquals('variant rows', 3, b.VariantRows);
    AssertEquals('columns', 7, b.Columns);
    AssertEquals('caption', 'Palette', b.ThemeCaption);
    AssertFalse('hints', b.ShowSwatchHints);
    { Sections = [] is not the default either. }
    a.Sections := [];
    CopyByStream(a, b);
    AssertTrue('empty sections', b.Sections = []);
  finally
    a.Free;
    b.Free;
  end;
end;

{ Red when the card paints outside ARect (a swatch row wider than a narrow card, or an empty
  card). }
procedure TColorPaletteTest.TestANarrowOrEmptyCardDrawsNothingOutsideItself;
var p: TPalProbe; host: TBitmap; bmp: TBGRABitmap; x, y: Integer; ok: Boolean;
begin
  p := NewPal;
  host := TBitmap.Create;
  bmp := TBGRABitmap.Create;
  try
    p.SetBounds(0, 0, 10, 60);
    host.PixelFormat := pf32bit;
    host.SetSize(80, 120);
    host.Canvas.Brush.Color := clFuchsia;
    host.Canvas.FillRect(0, 0, 80, 120);
    p.RenderTo(host.Canvas, Rect(20, 20, 30, 80), 96);
    bmp.Assign(host);
    ok := True;
    for y := 0 to 119 do
      for x := 0 to 79 do
        if not ((x >= 20) and (x < 30) and (y >= 20) and (y < 80)) then
          if not SameInk(bmp.GetPixel(x, y), clFuchsia, 0) then ok := False;
    AssertTrue('a narrow card stays inside', ok);
    AssertTrue('and draws inside', not SameInk(bmp.GetPixel(25, 50), clFuchsia, 0));
    AssertTrue('hit test outside the client is nothing', p.EntryAt(15, 30) = -1);
    p.Sections := [];
    p.SetBounds(0, 0, 40, 16);
    host.Canvas.FillRect(0, 0, 80, 120);
    p.RenderTo(host.Canvas, Rect(20, 20, 60, 36), 96);
    bmp.Assign(host);
    ok := True;
    for y := 0 to 119 do
      for x := 0 to 79 do
        if not ((x >= 20) and (x < 60) and (y >= 20) and (y < 36)) then
          if not SameInk(bmp.GetPixel(x, y), clFuchsia, 0) then ok := False;
    AssertTrue('an empty card stays inside', ok);
  finally
    bmp.Free;
    host.Free;
    p.Free;
  end;
end;

{ Red when the pointer over a text row does not show on it, or the hot entry is not the one
  under the pointer. }
procedure TColorPaletteTest.TestHoverFillsATextRow;
var p: TPalProbe; bmp: TBGRABitmap; r: TRect; before: TBGRAPixel;
begin
  p := NewPal;
  bmp := TBGRABitmap.Create;
  try
    r := p.EntryRect(71);
    p.Shot(bmp);
    before := Px(bmp, r.Right - 3, (r.Top + r.Bottom) div 2);
    p.HoverAt(r.Right - 3, (r.Top + r.Bottom) div 2);
    AssertEquals('hot', 71, p.HotEntry);
    p.Shot(bmp);
    AssertFalse('the row lights up', SameInk(Px(bmp, r.Right - 3, (r.Top + r.Bottom) div 2),
      RGBToColor(before.red, before.green, before.blue), 0));
    p.HoverAt(p.EntryRect(1).Right + 1, p.EntryRect(1).Top + 1);
    AssertEquals('between swatches: nothing hot', -1, p.HotEntry);
  finally
    bmp.Free;
    p.Free;
  end;
end;

{ A theme-only card with ACount theme colours (shades of grey) and AVariantRows rows. }
function ThemeOnly(ACount, AVariantRows: Integer): TPalProbe;
var i: Integer; cols: array of TColor;
begin
  Result := TPalProbe.Create(nil);
  Result.Sections := [cpsTheme];
  Result.VariantRows := AVariantRows;
  SetLength(cols, ACount);
  for i := 0 to ACount - 1 do cols[i] := RGBToColor(40 + i * 8, 90, 160 - i * 4);
  Result.ThemeColors.AssignColors(cols);
  Result.Lay;
end;

{ Entry index of theme item AItem's variant row ARow (0 = its base), for a card laid out in
  chunks of AColumns with AVariantRows rows and ACount items. }
function ThemeEntry(AItem, ARow, AColumns, AVariantRows, ACount: Integer): Integer;
var chunk, chunkStart, chunkLen: Integer;
begin
  chunk := AItem div AColumns;
  chunkStart := chunk * AColumns * (1 + AVariantRows);
  chunkLen := Min(AColumns, ACount - chunk * AColumns);
  Result := chunkStart + ARow * chunkLen + AItem mod AColumns;
end;

{ Red when the theme section lays all base rows first: item 10's swatch then sits between
  item 0 and item 0's variants. }
procedure TColorPaletteTest.TestElevenThemeColoursWrapInChunks;
var p: TPalProbe; base0, base10, lastVar0, var10: TRect; r: Integer;
begin
  p := ThemeOnly(11, 5);
  try
    AssertEquals('11 bases and their five rows', 66, p.EntryCount);
    for r := 0 to 5 do
      AssertTrue('item 10 row ' + IntToStr(r),
        p.EntryColor(ThemeEntry(10, r, 10, 5, 11)) = TyColorVariant(p.ThemeColors[10].Color, r));
    AssertTrue('item 3 row 4', p.EntryColor(ThemeEntry(3, 4, 10, 5, 11)) =
      TyColorVariant(p.ThemeColors[3].Color, 4));
    base0 := p.EntryRect(ThemeEntry(0, 0, 10, 5, 11));
    lastVar0 := p.EntryRect(ThemeEntry(0, 5, 10, 5, 11));
    base10 := p.EntryRect(ThemeEntry(10, 0, 10, 5, 11));
    var10 := p.EntryRect(ThemeEntry(10, 1, 10, 5, 11));
    AssertEquals('item 10 in the first column', base0.Left, base10.Left);
    AssertEquals('item 10 a section gap under item 0''s last variant', lastVar0.Bottom + 8, base10.Top);
    AssertEquals('its variants a wider gap under it', base10.Bottom + 8, var10.Top);
    AssertEquals('and in its column', base10.Left, var10.Left);
  finally
    p.Free;
  end;
end;

{ Red when a third, shorter chunk is laid out with the others' width or lost. }
procedure TColorPaletteTest.TestTwentyFiveThemeColoursWrapInChunks;
var p: TPalProbe; w, h: Integer; i: Integer;
begin
  p := ThemeOnly(25, 5);
  try
    AssertEquals('25 x 6 entries', 150, p.EntryCount);
    for i := 0 to 24 do
      AssertTrue('item ' + IntToStr(i) + ' row 2',
        p.EntryColor(ThemeEntry(i, 2, 10, 5, 25)) = TyColorVariant(p.ThemeColors[i].Color, 2));
    AssertEquals('item 24 in column 4', p.EntryRect(ThemeEntry(4, 0, 10, 5, 25)).Left,
      p.EntryRect(ThemeEntry(24, 0, 10, 5, 25)).Left);
    AssertTrue('chunk 3 under chunk 2', p.EntryRect(ThemeEntry(20, 0, 10, 5, 25)).Top >
      p.EntryRect(ThemeEntry(19, 5, 10, 5, 25)).Bottom);
    p.Pref(w, h);
    { padding, caption, then three chunks of (base, wider gap, five rows) with two section gaps }
    AssertEquals('height', 8 + 26 + 3 * (16 + 8 + 80) + 2 * 8 + 8, h);
  finally
    p.Free;
  end;
end;

{ Red when base rows without variants are parted by more than a row gap, or out of order. }
procedure TColorPaletteTest.TestAWrappedThemeSectionWithoutVariants;
var p: TPalProbe;
begin
  p := ThemeOnly(11, 0);
  try
    AssertEquals('11 entries', 11, p.EntryCount);
    AssertEquals('item 10 a row gap under item 0', p.EntryRect(0).Bottom + 4, p.EntryRect(10).Top);
    AssertEquals('first column', p.EntryRect(0).Left, p.EntryRect(10).Left);
  finally
    p.Free;
  end;
end;

{ Red when mirroring loses the chunk layout. }
procedure TColorPaletteTest.TestAWrappedThemeSectionRightToLeft;
var p: TPalProbe; b0, b10, v10: TRect;
begin
  p := ThemeOnly(11, 5);
  try
    p.BiDiMode := bdRightToLeft;
    b0 := p.EntryRect(ThemeEntry(0, 0, 10, 5, 11));
    b10 := p.EntryRect(ThemeEntry(10, 0, 10, 5, 11));
    v10 := p.EntryRect(ThemeEntry(10, 3, 10, 5, 11));
    AssertEquals('item 0 at the right edge', p.ClientWidth - 8, b0.Right);
    AssertEquals('item 10 under it', b0.Right, b10.Right);
    AssertEquals('its variant under it', b10.Right, v10.Right);
    AssertTrue('below', v10.Top > b10.Bottom);
  finally
    p.Free;
  end;
end;

{ Red when Up / Down cross a chunk boundary to the wrong row. }
procedure TColorPaletteTest.TestTheKeyboardWalksAWrappedThemeSection;
var p: TPalProbe;
begin
  p := ThemeOnly(11, 5);
  try
    p.Enter;
    AssertEquals('starts on item 0', 0, p.FocusedEntry);
    p.Key(VK_DOWN); p.Key(VK_DOWN); p.Key(VK_DOWN); p.Key(VK_DOWN); p.Key(VK_DOWN);
    AssertEquals('item 0 row 5', ThemeEntry(0, 5, 10, 5, 11), p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('down into the next chunk: item 10', ThemeEntry(10, 0, 10, 5, 11), p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('item 10 row 1', ThemeEntry(10, 1, 10, 5, 11), p.FocusedEntry);
    p.Key(VK_UP); p.Key(VK_UP);
    AssertEquals('back up to item 0 row 5', ThemeEntry(0, 5, 10, 5, 11), p.FocusedEntry);
  finally
    p.Free;
  end;
end;

{ Red when a system colour selected is never compared with a set's system colour (the old
  "real colours only" guard). }
procedure TColorPaletteTest.TestASystemColourInASetIsMarked;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.ThemeColors[0].Color := clBtnFace;
    p.SelectedColor := clBtnFace;
    AssertEquals('the clBtnFace swatch', 1, p.SelectedEntry);
    p.StandardColors[2].Color := clBtnFace;
    AssertEquals('still the first one', 1, p.SelectedEntry);
  finally
    p.Free;
  end;
end;

{ Red when only identical values match, so a system colour and the RGB it shows never mark
  each other; or when an exact match loses to an earlier RGB match. }
procedure TColorPaletteTest.TestTheSameRgbMarksASystemColourAndTheOtherWayRound;
var p: TPalProbe; face: TColor;
begin
  p := NewPal;
  try
    face := ColorToRGB(clBtnFace);
    p.StandardColors[4].Color := clBtnFace;
    p.SelectedColor := face;
    AssertEquals('RGB selected marks the system colour', 65, p.SelectedEntry);
    p.StandardColors[4].Color := face;
    p.SelectedColor := clBtnFace;
    AssertEquals('system colour selected marks the RGB', 65, p.SelectedEntry);
    p.StandardColors[6].Color := clBtnFace;
    AssertEquals('the exact value wins over an earlier RGB match', 67, p.SelectedEntry);
    p.SelectedColor := clDefault;
    p.Sections := p.Sections - [cpsAutomatic];
    AssertEquals('clDefault has no RGB to match (not black)', -1, p.SelectedEntry);
  finally
    p.Free;
  end;
end;

{ Red when a set's clDefault / clNone is drawn through ColorToRGB (black, white). }
procedure TColorPaletteTest.TestSentinelsInASetDrawAsTheirRows;
var p: TPalProbe; bmp: TBGRABitmap; a, n: TRect; ink, auto: TBGRAPixel;
begin
  p := NewPal;
  bmp := TBGRABitmap.Create;
  try
    p.ThemeColors[2].Color := clDefault;
    p.ThemeColors[3].Color := clNone;
    p.Shot(bmp);
    auto := Px(bmp, (p.EntryRect(0).Left + 4 + 8), (p.EntryRect(0).Top + p.EntryRect(0).Bottom) div 2);
    a := p.EntryRect(3);
    ink := Px(bmp, (a.Left + a.Right) div 2, (a.Top + a.Bottom) div 2);
    AssertTrue(Format('clDefault item in the Automatic swatch''s ink (%d,%d,%d vs %d,%d,%d)',
      [ink.red, ink.green, ink.blue, auto.red, auto.green, auto.blue]),
      (Abs(ink.red - auto.red) < 8) and (Abs(ink.green - auto.green) < 8) and (Abs(ink.blue - auto.blue) < 8));
    AssertFalse('not black', (ink.red = 0) and (ink.green = 0) and (ink.blue = 0));
    n := p.EntryRect(4);
    ink := Px(bmp, n.Left + 3, n.Top + 3);
    AssertTrue('clNone item: empty away from the diagonal', (ink.red > 200) and (ink.green > 200));
    AssertTrue('clNone item: the diagonal through the middle',
      Min(Min(Px(bmp, (n.Left + n.Right) div 2, (n.Top + n.Bottom) div 2).red,
        Px(bmp, (n.Left + n.Right) div 2 - 1, (n.Top + n.Bottom) div 2).red),
        Min(Px(bmp, (n.Left + n.Right) div 2, (n.Top + n.Bottom) div 2 - 1).red,
        Px(bmp, (n.Left + n.Right) div 2 - 1, (n.Top + n.Bottom) div 2 + 1).red)) < 160);
    { Their variants are themselves too. }
    a := p.EntryRect(13);
    ink := Px(bmp, (a.Left + a.Right) div 2, (a.Top + a.Bottom) div 2);
    AssertTrue('a clDefault variant drawn as Automatic', Abs(ink.red - auto.red) < 8);
  finally
    bmp.Free;
    p.Free;
  end;
end;

{ Red when a set's sentinel is picked as another colour or named by a hex of black. }
procedure TColorPaletteTest.TestSentinelsInASetReportThemselvesAndAreNamedAfterTheirRows;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.ThemeColors[2].Color := clDefault;
    p.ThemeColors[3].Color := clNone;
    p.OnColorPicked := @NotePicked;
    p.ClickEntry(3);
    AssertTrue('clDefault picked', FPicked = clDefault);
    AssertEquals('Automatic still marks clDefault first', 0, p.SelectedEntry);
    p.ClickEntry(4);
    AssertTrue('clNone picked', FPicked = clNone);
    AssertEquals('no No Color row: the item is the mark', 4, p.SelectedEntry);
    AssertEquals('hint', 'Automatic', p.EntryHint(3));
    AssertEquals('hint', 'No Color', p.EntryHint(4));
    AssertEquals('a variant has no lighter / darker name', 'Automatic', p.EntryHint(13));
    AssertEquals('item display name', 'No Color', p.ThemeColors[3].DisplayHint);
  finally
    p.Free;
  end;
end;

{ Red when Up / Down take the column of the row they pass through: Standard column 7, Down
  onto two recent colours (column 1), Down onto More Colors (column 0), Up, Up ended on
  Standard column 0. }
procedure TColorPaletteTest.TestTheColumnSticksThroughANarrowRow;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.AddRecentColor(Hex($112233));
    p.AddRecentColor(Hex($445566));
    p.Lay;
    p.ClickEntry(68);   // Standard column 7 (entries 61..70; recent 71, 72; More 73)
    AssertEquals('on standard column 7', 68, p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('the recent row is narrower: its last entry', 72, p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('More Colors', 73, p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('back on the recent row, its last entry', 72, p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('back on standard column 7', 68, p.FocusedEntry);
    { A Left / Right is a choice of column: it replaces the remembered one. }
    p.Key(VK_DOWN);
    p.Key(VK_LEFT);
    AssertEquals('the first recent colour', 71, p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('up from column 0', 61, p.FocusedEntry);
  finally
    p.Free;
  end;
end;

{ Red when a text row (Automatic) resets the column to 0. }
procedure TColorPaletteTest.TestTheColumnSticksThroughATextRow;
var p: TPalProbe;
begin
  p := NewPal;
  try
    p.Enter;
    p.Key(VK_DOWN);
    p.Key(VK_END);
    AssertEquals('theme base column 9', 10, p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('Automatic', 0, p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('back on column 9', 10, p.FocusedEntry);
  finally
    p.Free;
  end;
end;

{ Red when the one-colour last chunk of a wrapped theme section makes the walk forget the
  column. }
procedure TColorPaletteTest.TestTheColumnSticksThroughAWrappedThemeSection;
var p: TPalProbe; i: Integer;
begin
  p := ThemeOnly(11, 5);
  try
    p.ClickEntry(ThemeEntry(7, 0, 10, 5, 11));
    for i := 1 to 5 do p.Key(VK_DOWN);
    AssertEquals('item 7 row 5', ThemeEntry(7, 5, 10, 5, 11), p.FocusedEntry);
    p.Key(VK_DOWN);
    AssertEquals('the next chunk has one colour: item 10', ThemeEntry(10, 0, 10, 5, 11), p.FocusedEntry);
    p.Key(VK_UP);
    AssertEquals('back to item 7 row 5', ThemeEntry(7, 5, 10, 5, 11), p.FocusedEntry);
  finally
    p.Free;
  end;
end;

{ Sends CM_HINTSHOW for the point (X, Y) as LCL's hint machinery does; the text and the
  rectangle the control answers with. }
procedure AskHint(AControl: TControl; X, Y: Integer; out AText: string; out ARect: TRect);
var info: THintInfo; msg: TLMessage;
begin
  info := Default(THintInfo);
  info.HintControl := AControl;
  info.CursorPos := Point(X, Y);
  info.HintStr := AControl.Hint;
  info.CursorRect := AControl.ClientRect;
  msg := Default(TLMessage);
  msg.Msg := CM_HINTSHOW;
  msg.LParam := PtrInt(@info);
  AControl.Dispatch(msg);
  AText := info.HintStr;
  ARect := info.CursorRect;
end;

{ Red when a swatch's answer is not its hint, or not bounded by its own rectangle. }
procedure TColorPaletteTest.TestTheHintMessageOverASwatch;
var p: TPalProbe; t: string; r, e: TRect;
begin
  p := NewPal;
  try
    p.Hint := 'card';
    e := p.EntryRect(61);
    AskHint(p, e.Left + 2, e.Top + 2, t, r);
    AssertEquals('the swatch''s hint', '#C00000', t);
    AssertTrue('bounded by the swatch', EqualRect(r, e));
  finally
    p.Free;
  end;
end;

{ Red when a gap answers with the whole control: the hint asked there is then not asked again
  when the pointer moves onto a swatch. }
procedure TColorPaletteTest.TestTheHintMessageOverAGap;
var p: TPalProbe; t: string; r, e: TRect; x, y, i: Integer;

  procedure CheckGap(const AWhat: string; AX, AY: Integer);
  var k: Integer;
  begin
    AssertEquals(AWhat + ': no entry there', -1, p.EntryAt(AX, AY));
    AskHint(p, AX, AY, t, r);
    AssertEquals(AWhat + ': the control''s hint', 'card', t);
    AssertTrue(AWhat + ': the rectangle holds the pointer', PtInRect(r, Point(AX, AY)));
    for k := 0 to p.EntryCount - 1 do
      AssertFalse(AWhat + ': and no entry', IntersectRect(e, r, p.EntryRect(k)));
  end;

begin
  p := NewPal;
  try
    p.Hint := 'card';
    CheckGap('between two swatches', p.EntryRect(61).Right + 1, p.EntryRect(61).Top + 3);
    CheckGap('the padding', 2, 2);
    x := p.EntryRect(61).Left + 2;
    y := p.EntryRect(61).Top - 3;   // between the standard caption and its swatches
    i := p.EntryAt(x, y);
    if i < 0 then CheckGap('above the standard row', x, y);
  finally
    p.Free;
  end;
end;

{ Red when a variant's hint names its own colour and then its base's variation ("#FF9999,
  Lighter 40%" reads as #FF9999 lightened again), instead of what the swatch is: the base
  colour, lighter or darker. }
procedure TColorPaletteTest.TestTheHintMessageOverAVariant;
var p: TPalProbe; t: string; r, e: TRect;
begin
  p := NewPal;
  try
    e := p.EntryRect(15);   // item 4 (#156082), row 1
    AskHint(p, e.Left + 2, e.Top + 2, t, r);
    AssertEquals('the base and the row', '#156082, Lighter 80%', t);
    AssertTrue('bounded by the variant swatch', EqualRect(r, e));
    p.ThemeColors[4].Hint := 'Blue, Accent 1';
    AskHint(p, e.Left + 2, e.Top + 2, t, r);
    AssertEquals('the base''s hint and the row', 'Blue, Accent 1, Lighter 80%', t);
  finally
    p.Free;
  end;
end;

{ Red when a text row answers with nothing of its own and an unbounded rectangle. }
procedure TColorPaletteTest.TestTheHintMessageOverATextRow;
var p: TPalProbe; t: string; r, e: TRect;
begin
  p := NewPal;
  try
    p.Hint := 'card';
    e := p.EntryRect(0);
    AskHint(p, e.Right - 3, e.Top + 3, t, r);
    AssertEquals('the control''s hint', 'card', t);
    AssertTrue('bounded by the row', EqualRect(r, e));
  finally
    p.Free;
  end;
end;

{ Red when a disabled card lights up under the pointer, picks or walks. }
procedure TColorPaletteTest.TestADisabledCardTakesNoPointerNorKeys;
var p: TPalProbe; r: TRect;
begin
  p := NewPal;
  try
    p.OnColorPicked := @NotePicked;
    p.OnChange := @NoteChange;
    p.Enabled := False;
    r := p.EntryRect(61);
    p.HoverAt(r.Left + 2, r.Top + 2);
    AssertEquals('nothing hot', -1, p.HotEntry);
    p.ClickEntry(61);
    AssertEquals('no pick, no change', '', FLog);
    p.Key(VK_RIGHT);
    p.Key(VK_RETURN);
    AssertEquals('no keys', '', FLog);
    AssertTrue('selection unchanged', p.SelectedColor = clDefault);
  finally
    p.Free;
  end;
end;

{ Red when a disabled card draws its swatches and its accent ring as an enabled one does. }
procedure TColorPaletteTest.TestADisabledCardDimsItsSwatchesAndRing;
var p: TPalProbe; bmp: TBGRABitmap; r: TRect; c: TBGRAPixel;
begin
  p := NewPal;
  bmp := TBGRABitmap.Create;
  try
    p.SelectedColor := p.StandardColors[1].Color;   // FF0000
    p.Enabled := False;
    p.Shot(bmp);
    r := p.EntryRect(61);                            // C00000
    c := Px(bmp, (r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
    AssertTrue(Format('C00000 mixed halfway to the white card: (%d,%d,%d)', [c.red, c.green, c.blue]),
      (Abs(c.red - $DF) <= 3) and (Abs(c.green - $80) <= 3) and (Abs(c.blue - $80) <= 3));
    r := p.EntryRect(62);
    AssertFalse('no accent ring around the selected swatch',
      IsAccent(Px(bmp, (r.Left + r.Right) div 2, r.Top - 1)));
    AssertFalse('but a ring is still there', SameInk(Px(bmp, (r.Left + r.Right) div 2, r.Top - 1),
      clWhite, 4));
  finally
    bmp.Free;
    p.Free;
  end;
end;

{ Red when the constructor's size is a hard-coded guess rather than what AutoSize gives: a
  card dropped on a form jumps on the first layout pass. }
procedure TColorPaletteTest.TestANewCardHasItsPreferredSize;
var p: TPalProbe; f: TForm; w, h, pw, ph: Integer;
begin
  p := TPalProbe.Create(nil);
  try
    w := p.Width;
    h := p.Height;
    p.Pref(pw, ph);
    AssertEquals('width as AutoSize gives it', pw, w);
    AssertEquals('height as AutoSize gives it', ph, h);
    pw := 0; ph := 0;
    p.GetPreferredSize(pw, ph);
    AssertEquals('what LCL asks for: width', w, pw);
    AssertEquals('what LCL asks for: height', h, ph);
  finally
    p.Free;
  end;
  { The tokens decide it, not a number in the constructor. }
  TyDefaultController.StyleOverride := ':root { --colorpalette-padding: 12px; }';
  p := TPalProbe.Create(nil);
  try
    p.Pref(pw, ph);
    AssertEquals('wider padding: the new width', 10 * 16 + 9 * 4 + 24, p.Width);
    AssertEquals('as AutoSize gives it', pw, p.Width);
    AssertEquals('and the height', ph, p.Height);
  finally
    p.Free;
    TyDefaultController.StyleOverride := '';
  end;
  f := TForm.CreateNew(nil);
  try
    p := TPalProbe.Create(f);
    w := p.Width;
    h := p.Height;
    p.Parent := f;
    f.HandleNeeded;
    p.AdjustSize;
    AssertEquals('on a form: the width stays', w, p.Width);
    AssertEquals('on a form: the height stays', h, p.Height);
  finally
    f.Free;
  end;
end;

{ Red when the DPI pass resizes a card whose size is not AutoSize's to decide. }
procedure TColorPaletteTest.TestTheDpiPassLeavesAFixedSizeAlone;
var p: TPalProbe; pw, ph: Integer;
begin
  p := TPalProbe.Create(nil);
  try
    p.AutoSize := False;
    p.SetBounds(0, 0, 300, 100);
    p.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 192, 0, 0);
    AssertEquals('AutoSize off: scaled as any control, width', 600, p.Width);
    AssertEquals('AutoSize off: height', 200, p.Height);
    p.AutoSize := True;
    p.Align := alLeft;
    p.SetBounds(0, 0, 300, 100);
    p.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 192, 0, 0);
    p.Pref(pw, ph);
    AssertTrue(Format('aligned: the height (%d) belongs to the parent, not the preferred %d',
      [p.Height, ph]), p.Height <> ph);
  finally
    p.Free;
  end;
end;

{ Red when the layout (and its 50 TyColorVariant calls) is rebuilt on every mouse move, paint
  and hint. }
procedure TColorPaletteTest.TestPointerMovesAndPaintsDoNotRebuildTheLayout;
var p: TPalProbe; bmp: TBGRABitmap; i, n0: Integer; t: string; r: TRect;
begin
  p := NewPal;
  bmp := TBGRABitmap.Create;
  try
    p.EntryCount;   // laid out at the card's own size
    n0 := p.LayoutBuilds;
    for i := 0 to 9 do
      p.HoverAt(10 + i * 15, 60 + i * 10);
    p.Shot(bmp);
    p.Shot(bmp);
    AskHint(p, p.EntryRect(5).Left + 1, p.EntryRect(5).Top + 1, t, r);
    p.SelectedEntry;
    AssertEquals('no rebuild over ten moves, two paints and a hint', n0, p.LayoutBuilds);
  finally
    bmp.Free;
    p.Free;
  end;
end;

{ Red when a cached layout outlives a change it depends on. }
procedure TColorPaletteTest.TestEachInputOfTheLayoutRebuildsIt;
var p: TPalProbe; n: Integer;

  procedure Expect(const AWhat: string);
  begin
    p.EntryCount;
    AssertTrue(AWhat + ' rebuilds', p.LayoutBuilds > n);
    n := p.LayoutBuilds;
  end;

begin
  p := NewPal;
  try
    p.EntryCount;
    n := p.LayoutBuilds;
    p.SetBounds(0, 0, p.Width + 10, p.Height);       Expect('the size');
    p.Font.PixelsPerInch := 144;                      Expect('the PPI');
    p.Font.PixelsPerInch := 96;                       Expect('the PPI back');
    p.BiDiMode := bdRightToLeft;                      Expect('BiDi');
    p.Sections := [cpsTheme];                         Expect('the sections');
    p.Columns := 7;                                   Expect('the columns');
    p.VariantRows := 2;                               Expect('the variant rows');
    p.ThemeColors[0].Color := clRed;                  Expect('a colour');
    p.ThemeCaption := 'Theme';                        Expect('a caption');
    p.Sections := p.Sections + [cpsRecent];           Expect('the sections again');
    p.AddRecentColor(clBlue);                         Expect('a recent colour');
    p.StyleOverride := '--colorpalette-gap: 2px;';    Expect('the style');
    AssertEquals('and the new gap is in it', 18, Abs(p.EntryRect(1).Left - p.EntryRect(0).Left));
  finally
    p.Free;
  end;
end;

{ Red when the token is not read, or read where the captions are drawn but not where they
  are measured (or the other way round). }
procedure TColorPaletteTest.TestTheCaptionWeightTokenMakesCaptionsBold;
var p: TPalProbe; w0, w1, h: Integer; bmp: TBGRABitmap; ink0, ink1: Integer;

  function CaptionInk: Integer;
  var xx, yy: Integer;
  begin
    Result := 0;
    p.Shot(bmp);
    { the theme caption row: between the Automatic row and the first base swatch }
    for yy := p.EntryRect(0).Bottom + 8 to p.EntryRect(1).Top - 1 do
      for xx := 8 to p.Width - 9 do
        if bmp.GetPixel(xx, yy).red < 128 then Inc(Result);
  end;

begin
  p := NewPal;
  bmp := TBGRABitmap.Create;
  try
    p.ThemeCaption := 'A theme caption much wider than ten swatches are';
    p.Lay;
    p.Pref(w0, h);
    ink0 := CaptionInk;
    p.StyleOverride := '--colorpalette-caption-weight: 700;';
    p.Pref(w1, h);
    AssertTrue(Format('a bold caption is measured wider (%d -> %d)', [w0, w1]), w1 > w0);
    p.Lay;
    ink1 := CaptionInk;
    AssertTrue(Format('and drawn heavier (%d -> %d dark pixels)', [ink0, ink1]), ink1 > ink0);
  finally
    bmp.Free;
    p.Free;
  end;
end;

initialization
  RegisterTest(TColorPaletteTest);
end.
