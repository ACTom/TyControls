program genicons;
{$mode objfpc}{$H+}
uses
  Interfaces, SysUtils, BGRABitmap, BGRABitmapTypes;

const
  ST = 1.7;   // stroke width at the 24px base; scales with GScale

var
  Ink, Acc, Faint: TBGRAPixel;
  { Coordinates in the glyph routines are authored in a 24-unit space. GScale maps
    that to the actual output size (1.0 -> 24px, 1.5 -> 36px, 2.0 -> 48px) so each
    HiDPI variant is RENDERED crisply at native size, not upscaled from 24px. }
  GScale: single = 1.0;

function ScalePts(const pts: array of TPointF): ArrayOfTPointF;
var i: Integer;
begin
  SetLength(Result, Length(pts));
  for i := 0 to High(pts) do
    Result[i] := PointF(pts[i].x * GScale, pts[i].y * GScale);
end;

procedure Line(b: TBGRABitmap; x1, y1, x2, y2: single; c: TBGRAPixel; w: single = ST);
begin
  b.DrawLineAntialias(x1*GScale, y1*GScale, x2*GScale, y2*GScale, c, w*GScale);
end;

procedure RRect(b: TBGRABitmap; l, t, r, bot, rad: single; c: TBGRAPixel; w: single = ST);
begin
  b.RoundRectAntialias(l*GScale, t*GScale, r*GScale, bot*GScale, rad*GScale, rad*GScale, c, w*GScale);
end;

procedure FillRRect(b: TBGRABitmap; l, t, r, bot, rad: single; c: TBGRAPixel);
begin
  b.FillRoundRectAntialias(l*GScale, t*GScale, r*GScale, bot*GScale, rad*GScale, rad*GScale, c);
end;

procedure Circ(b: TBGRABitmap; cx, cy, rad: single; c: TBGRAPixel; w: single = ST);
begin
  b.EllipseAntialias(cx*GScale, cy*GScale, rad*GScale, rad*GScale, c, w*GScale);
end;

procedure FillCirc(b: TBGRABitmap; cx, cy, rad: single; c: TBGRAPixel);
begin
  b.FillEllipseAntialias(cx*GScale, cy*GScale, rad*GScale, rad*GScale, c);
end;

procedure PolyL(b: TBGRABitmap; const pts: array of TPointF; c: TBGRAPixel; w: single = ST);
begin
  b.DrawPolyLineAntialias(ScalePts(pts), c, w*GScale);
end;

procedure FillPolyG(b: TBGRABitmap; const pts: array of TPointF; c: TBGRAPixel);
begin
  b.FillPolyAntialias(ScalePts(pts), c);
end;

procedure GButton(b: TBGRABitmap); begin RRect(b,3,7,21,17,3,Ink); Line(b,8,12,16,12,Acc,2.4); end;
procedure GLabel(b: TBGRABitmap); begin PolyL(b,[PointF(6,18),PointF(12,6),PointF(18,18)],Ink); Line(b,8.6,13.2,15.4,13.2,Ink); end;
procedure GEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Line(b,7,9.5,7,14.5,Acc,2); Line(b,10,12,16,12,Faint,1.3); end;
procedure GLabeledEdit(b: TBGRABitmap);
begin
  Line(b,3,5,12,5,Ink);
  RRect(b,3,9,21,19,2,Ink);
  Line(b,7,11.5,7,16.5,Acc,2);
  Line(b,10,14,16,14,Faint,1.3);
end;
{ TTyNumericEdit: an edit box with accent digit bars + a decimal dot }
procedure GNumericEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Line(b,8,10,8,14,Acc,1.6); Line(b,11,10,11,14,Acc,1.6); Line(b,14,10,14,14,Acc,1.6); FillCirc(b,16.6,13.4,0.95,Acc); end;
{ TTyCurrencyEdit: an edit box with an accent coin + vertical bar ($) }
procedure GCurrencyEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Circ(b,12,12,3.4,Acc,1.6); Line(b,12,7.6,12,16.4,Acc,1.6); end;
{ TTyMaskEdit: an edit box with slot underscores (first filled = accent, rest faint) }
procedure GMaskEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Line(b,6,14.5,9,14.5,Acc,1.5); Line(b,11,14.5,14,14.5,Faint,1.5); Line(b,16,14.5,19,14.5,Faint,1.5); end;
{ TTyURLEdit: an edit box with an accent open-arrow (->) }
procedure GURLEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Line(b,8,12,15,12,Acc,1.6); PolyL(b,[PointF(12.5,9.5),PointF(15,12),PointF(12.5,14.5)],Acc,1.6); end;
{ TTyEditButton: an edit box with an accent caret + a button divider and three dots on the right }
procedure GEditButton(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,6,9.5,6,14.5,Acc,1.6);
  Line(b,14.5,7.5,14.5,16.5,Faint,1);
  FillCirc(b,15.9,12,0.9,Ink); FillCirc(b,17.9,12,0.9,Ink); FillCirc(b,19.9,12,0.9,Ink);
end;
{ TTyFileNameEdit: an edit box with an accent caret + a small page (folded corner) on the right }
procedure GFileNameEdit(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,6,9.5,6,14.5,Acc,1.6);
  PolyL(b,[PointF(18.6,11),PointF(18.6,15),PointF(14.6,15),PointF(14.6,9),PointF(16.6,9),PointF(18.6,11)],Ink,1.1);
end;
{ TTyDirectoryEdit: an edit box with an accent caret + a small folder on the right }
procedure GDirectoryEdit(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,6,9.5,6,14.5,Acc,1.6);
  PolyL(b,[PointF(13.6,10),PointF(15.6,10),PointF(16.4,11),PointF(19.2,11),PointF(19.2,14.8),PointF(13.6,14.8),PointF(13.6,10)],Ink,1.1);
end;
{ TTyComboEdit: an edit box with an accent caret + a drop chevron on the right }
procedure GComboEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Line(b,6,9.5,6,14.5,Acc,1.6); PolyL(b,[PointF(14,10.8),PointF(16.5,13.4),PointF(19,10.8)],Ink,1.4); end;
{ TTySearchBox: an edit box with an accent caret + a magnifier on the right }
procedure GSearchBox(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,6,9.5,6,14.5,Acc,1.6);
  Circ(b,15.4,11.4,2.4,Ink,1.3);
  Line(b,17.2,13.2,19.2,15.2,Ink,1.4);
end;
{ TTyHotKey: an edit box holding two key caps joined by a plus, the second in the accent }
procedure GHotKey(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  RRect(b,5.5,9.5,10.5,14.5,1,Ink,1.1);
  Line(b,11.8,12,14.2,12,Faint,1.1);
  Line(b,13,10.8,13,13.2,Faint,1.1);
  RRect(b,15.5,9.5,18.5,14.5,1,Acc,1.1);
end;
{ TTyTrackEdit: an edit box with a mini slider (faint track + accent thumb) }
procedure GTrackEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Line(b,6,12,18,12,Faint,1.4); FillCirc(b,13,12,2,Acc); end;
{ TTyColorBox: a combo box with an accent colour swatch + a drop chevron }
procedure GColorBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); FillRRect(b,6,9.5,11,14.5,1,Acc); PolyL(b,[PointF(14,10.8),PointF(16.5,13.4),PointF(19,10.8)],Ink,1.4); end;
{ TTyColorComboBox: a colour combo with a "+" (more…) + a drop chevron }
procedure GColorComboBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); FillRRect(b,5.5,9.5,9.5,14.5,1,Acc); Line(b,12,12,14.5,12,Ink,1.2); Line(b,13.25,10.75,13.25,13.25,Ink,1.2); PolyL(b,[PointF(16,10.8),PointF(17.5,12.6),PointF(19,10.8)],Ink,1.3); end;
{ TTyMRUComboBox: a combo box with a small clock (history) + a drop chevron }
procedure GMRUComboBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Circ(b,8,12,2.8,Acc,1.2); Line(b,8,12,8,10.4,Acc,1); Line(b,8,12,9.2,12.6,Acc,1); PolyL(b,[PointF(15,10.8),PointF(17,13),PointF(19,10.8)],Ink,1.3); end;
{ TTyComboBoxEx: a combo box with an image tile + two text lines + a drop chevron }
procedure GComboBoxEx(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); FillRRect(b,5,9.5,9,13.5,0.8,Acc); Line(b,10.5,10.6,15,10.6,Faint,1.2); Line(b,10.5,13,14,13,Faint,1.2); PolyL(b,[PointF(16.5,10.8),PointF(18,12.6),PointF(19.5,10.8)],Ink,1.2); end;
{ TTyOfficeListBox: a list box with a tinted group-header band + item rows }
procedure GOfficeListBox(b: TBGRABitmap); begin RRect(b,3,5,21,19,2,Ink); FillRRect(b,4,6,20,9,0.5,Faint); Line(b,6,7.5,13,7.5,Ink,1.4); Line(b,6,12,18,12,Faint,1.1); Line(b,6,15,18,15,Faint,1.1); Line(b,6,18,14,18,Faint,1.1); end;
{ TTyOfficeComboBox: a combo box with a tinted group-header hint band + a drop chevron }
procedure GOfficeComboBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); FillRRect(b,5,9,12,11,0.4,Faint); Line(b,5,13.4,12,13.4,Faint,1.1); PolyL(b,[PointF(15.5,10.8),PointF(17.5,13),PointF(19.5,10.8)],Ink,1.3); end;
{ TTyColorGrid: a 3x3 grid of colour swatches with one selected (accent ring) }
procedure GColorGrid(b: TBGRABitmap); begin FillRRect(b,5,5,9.5,9.5,0.6,Acc); FillRRect(b,10.5,5,15,9.5,0.6,Faint); FillRRect(b,16,5,20.5,9.5,0.6,Ink); FillRRect(b,5,10.5,9.5,15,0.6,Faint); FillRRect(b,10.5,10.5,15,15,0.6,Ink); FillRRect(b,16,10.5,20.5,15,0.6,Acc); FillRRect(b,5,16,9.5,20.5,0.6,Ink); FillRRect(b,10.5,16,15,20.5,0.6,Acc); FillRRect(b,16,16,20.5,20.5,0.6,Faint); RRect(b,10,10,15.5,15.5,0.8,Acc,1.6); end;
{ TTyColorPalette: a card -- an Automatic row (swatch + line), a row of base swatches, a
  lighter/darker strip under each, a rule and the More Colors line; one base swatch selected }
procedure GColorPalette(b: TBGRABitmap);
begin
  RRect(b,3,2.5,21,21.5,2,Ink);
  FillRRect(b,5,4.5,7.5,7,0.3,Ink); Line(b,9,5.8,15,5.8,Faint,1.2);
  FillRRect(b,5,9,7.5,11.5,0.3,Faint); FillRRect(b,8.5,9,11,11.5,0.3,Acc);
  FillRRect(b,12,9,14.5,11.5,0.3,Ink); FillRRect(b,15.5,9,18,11.5,0.3,Faint);
  RRect(b,8,8.5,11.5,12,0.6,Acc,1.0);
  FillRRect(b,5,13,7.5,17,0.3,Faint); FillRRect(b,8.5,13,11,17,0.3,Acc);
  FillRRect(b,12,13,14.5,17,0.3,Faint); FillRRect(b,15.5,13,18,17,0.3,Faint);
  Line(b,5,18.5,19,18.5,Faint,0.8); Line(b,8,20.2,15,20.2,Faint,1.0);
end;
{ TTyLColorPicker: a vertical brightness bar (light->accent->dark) + a marker triangle }
procedure GLColorPicker(b: TBGRABitmap); begin RRect(b,8,3,16,21,1.5,Ink); FillRRect(b,9,4,15,8.5,0,Faint); FillRRect(b,9,8.5,15,14,0,Acc); FillRRect(b,9,14,15,20,0,Ink); Line(b,7,11,17,11,Ink,1.6); FillPolyG(b,[PointF(17.6,11),PointF(19,9.7),PointF(19,12.3)],Acc); end;
{ TTyHSColorPicker: a hue/sat square with an accent gradient corner + a crosshair marker }
procedure GHSColorPicker(b: TBGRABitmap); begin RRect(b,4,4,20,20,2,Ink); FillRRect(b,5,5,19,19,1,Faint); FillPolyG(b,[PointF(5,5),PointF(15,5),PointF(5,15)],Acc); Circ(b,9.5,9.5,2.2,Ink,1.4); Line(b,9.5,6.4,9.5,12.6,Ink,0.9); Line(b,6.4,9.5,12.6,9.5,Ink,0.9); end;
{ TTyAdvancedListBox: rich rows = an image tile + a title line + a dim subtitle line }
procedure GAdvancedListBox(b: TBGRABitmap); begin RRect(b,3,4,21,20,2,Ink); FillRRect(b,5,6,9,10,0.6,Acc); Line(b,10.5,7,18,7,Ink,1.3); Line(b,10.5,9.2,15,9.2,Faint,1); FillRRect(b,5,13,9,17,0.6,Faint); Line(b,10.5,14,18,14,Ink,1.3); Line(b,10.5,16.2,15,16.2,Faint,1); end;
{ TTyAdvancedComboBox: a combo box with an image tile + title + subtitle + a drop chevron }
procedure GAdvancedComboBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); FillRRect(b,5,9.5,9,13.5,0.6,Acc); Line(b,10.5,10.6,15,10.6,Ink,1.3); Line(b,10.5,12.8,13.5,12.8,Faint,1); PolyL(b,[PointF(16.5,10.8),PointF(18,12.6),PointF(19.5,10.8)],Ink,1.2); end;
{ TTyCheckComboBox: a combo box with a ticked checkbox + a drop chevron }
procedure GCheckComboBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); RRect(b,5.5,9.5,9,13,0.6,Ink); PolyL(b,[PointF(6,11.2),PointF(6.9,12.1),PointF(8.4,10.3)],Acc,1.3); PolyL(b,[PointF(15.5,10.8),PointF(17.5,13),PointF(19.5,10.8)],Ink,1.3); end;
{ TTyValueListEditor: a 2-column name/value grid — a divider + key tiles left, value lines right }
procedure GValueListEditor(b: TBGRABitmap); begin RRect(b,3,5,21,19,2,Ink); Line(b,10,5,10,19,Faint,1); FillRRect(b,5,7,8.5,8.8,0.3,Acc); Line(b,11.5,7.9,18,7.9,Faint,1.1); FillRRect(b,5,11,8.5,12.8,0.3,Faint); Line(b,11.5,11.9,16,11.9,Faint,1.1); FillRRect(b,5,15,8.5,16.8,0.3,Faint); Line(b,11.5,15.9,17,15.9,Faint,1.1); end;
{ TTyPropertyGrid: a name/value grid whose first row is an expanded group (an accent chevron),
  with a colour swatch among the values -- an object's properties, typed }
procedure GPropertyGrid(b: TBGRABitmap); begin RRect(b,3,4,21,20,2,Ink); Line(b,10,4,10,20,Faint,1); FillPolyG(b,[PointF(4.8,6.8),PointF(8,6.8),PointF(6.4,8.8)],Acc); Line(b,11.5,7.8,18,7.8,Faint,1.1); FillRRect(b,6.5,11.1,9,12.7,0.3,Faint); FillRRect(b,11.5,10.8,14.6,13,0.5,Acc); Line(b,15.8,11.9,18.5,11.9,Faint,1.1); FillRRect(b,6.5,15.3,9,16.9,0.3,Faint); Line(b,11.5,16.1,17,16.1,Faint,1.1); end;
{ TTyCalculator: a calculator body — a display band over a grid of button dots (right col = ops) }
procedure GCalculator(b: TBGRABitmap); begin RRect(b,5,3,19,21,2,Ink); FillRRect(b,6.5,4.5,17.5,8,0.6,Faint); FillCirc(b,8,11,0.9,Ink); FillCirc(b,10.5,11,0.9,Ink); FillCirc(b,13,11,0.9,Ink); FillCirc(b,15.5,11,0.9,Acc); FillCirc(b,8,14,0.9,Ink); FillCirc(b,10.5,14,0.9,Ink); FillCirc(b,13,14,0.9,Ink); FillCirc(b,15.5,14,0.9,Acc); FillCirc(b,8,17,0.9,Ink); FillCirc(b,10.5,17,0.9,Ink); FillCirc(b,13,17,0.9,Ink); FillCirc(b,15.5,17,0.9,Acc); end;
{ TTyCalcEdit: a numeric edit with a trailing 2x2 keypad (calculator) button }
procedure GCalcEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); Line(b,6,12,10,12,Ink,1.4); FillCirc(b,14.6,10.6,0.8,Acc); FillCirc(b,17.4,10.6,0.8,Acc); FillCirc(b,14.6,13.4,0.8,Acc); FillCirc(b,17.4,13.4,0.8,Acc); end;
{ TTyCalcCurrencyEdit: a currency (¥) edit with a trailing calculator button }
procedure GCalcCurrencyEdit(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); PolyL(b,[PointF(5,9.5),PointF(6.6,11.6),PointF(8.2,9.5)],Acc,1.1); Line(b,6.6,11.6,6.6,14.5,Acc,1.1); Line(b,5.2,12.6,8,12.6,Acc,1); Line(b,5.2,13.8,8,13.8,Acc,1); FillCirc(b,14.6,10.6,0.8,Ink); FillCirc(b,17.4,10.6,0.8,Ink); FillCirc(b,14.6,13.4,0.8,Ink); FillCirc(b,17.4,13.4,0.8,Ink); end;
{ TTyColorListBox: a list box with swatch rows }
procedure GColorListBox(b: TBGRABitmap); begin RRect(b,3,5,21,19,2,Ink); FillRRect(b,5.5,7,8.5,10,0.6,Acc); Line(b,10.5,8.5,18,8.5,Faint,1.2); FillRRect(b,5.5,10.8,8.5,13.8,0.6,Ink); Line(b,10.5,12.3,18,12.3,Faint,1.2); FillRRect(b,5.5,14.6,8.5,17.6,0.6,Faint); Line(b,10.5,16.1,18,16.1,Faint,1.2); end;
{ TTyFontComboBox: a combo box with an "A" glyph + a drop chevron }
procedure GFontComboBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); PolyL(b,[PointF(6,15),PointF(8.5,9),PointF(11,15)],Acc,1.6); Line(b,7,12.6,10,12.6,Acc,1.2); PolyL(b,[PointF(14,10.8),PointF(16.5,13.4),PointF(19,10.8)],Ink,1.4); end;
{ TTyFontListBox: a list box with "A" rows }
procedure GFontListBox(b: TBGRABitmap); begin RRect(b,3,5,21,19,2,Ink); PolyL(b,[PointF(6,10),PointF(7.4,7),PointF(8.8,10)],Acc,1.2); Line(b,11,8.5,18,8.5,Faint,1.1); PolyL(b,[PointF(6,14.6),PointF(7.4,11.6),PointF(8.8,14.6)],Ink,1.2); Line(b,11,13.1,18,13.1,Faint,1.1); end;
{ TTyFontSizeComboBox: a combo box with a small "A" + a big "A" + a drop chevron }
procedure GFontSizeComboBox(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); PolyL(b,[PointF(6,14),PointF(7.3,10.8),PointF(8.6,14)],Acc,1.2); PolyL(b,[PointF(9.6,14.5),PointF(11.6,8.5),PointF(13.6,14.5)],Acc,1.5); PolyL(b,[PointF(15.2,11),PointF(17,13),PointF(18.8,11)],Ink,1.3); end;
{ TTyCheckListBox: a list box with a checked row + an unchecked row }
procedure GCheckListBox(b: TBGRABitmap); begin RRect(b,3,5,21,19,2,Ink); RRect(b,5.5,7,8.5,10,0.6,Ink); PolyL(b,[PointF(6,8.6),PointF(7,9.6),PointF(8,7.6)],Acc,1.3); Line(b,11,8.6,18,8.6,Faint,1.1); RRect(b,5.5,13,8.5,16,0.6,Ink); Line(b,11,14.6,18,14.6,Faint,1.1); end;
procedure GCheckBox(b: TBGRABitmap); begin RRect(b,4,4,20,20,3,Ink); PolyL(b,[PointF(8,12.4),PointF(11,15.4),PointF(16,8.6)],Acc,2.2); end;
procedure GRadio(b: TBGRABitmap); begin Circ(b,12,12,8,Ink); FillCirc(b,12,12,3.1,Acc); end;
procedure GCombo(b: TBGRABitmap); begin RRect(b,3,7,21,17,2,Ink); PolyL(b,[PointF(13.5,10.8),PointF(16,13.4),PointF(18.5,10.8)],Ink); end;
procedure GToggle(b: TBGRABitmap); begin RRect(b,3,8,21,16,4,Ink); FillCirc(b,16.5,12,2.7,Acc); end;
procedure GTrack(b: TBGRABitmap); begin Line(b,3,12,21,12,Ink); Line(b,6,10.4,6,13.6,Ink); Line(b,18,10.4,18,13.6,Ink); FillCirc(b,12,12,3,Acc); end;
{ TTyRangeTrackBar: a track with two thumbs and the accent span between them }
procedure GRangeTrack(b: TBGRABitmap); begin Line(b,3,12,21,12,Faint); Line(b,8,12,16,12,Acc,2.6); FillCirc(b,8,12,2.6,Acc); FillCirc(b,16,12,2.6,Acc); end;
{ TTyMultiTrackBar: a track split into three coloured stretches by three thumbs }
procedure GMultiTrack(b: TBGRABitmap); begin Line(b,3,12,7,12,Faint); Line(b,7,12,12,12,Acc,2.2); Line(b,12,12,17,12,Ink,2.2); Line(b,17,12,21,12,Faint); FillCirc(b,7,12,2.2,Acc); FillCirc(b,12,12,2.2,Ink); FillCirc(b,17,12,2.2,Acc); end;
{ TTyGradientTrackBar: a strip shading from ink to accent, with three stop markers under it }
procedure GGradientTrack(b: TBGRABitmap);
var i: Integer; t: Single;
begin
  for i := 0 to 8 do
  begin
    t := i / 8;
    FillRRect(b, 3 + i * 2, 7, 5.2 + i * 2, 13, 0, BGRA(Round(Ink.red + (Acc.red - Ink.red) * t),
      Round(Ink.green + (Acc.green - Ink.green) * t), Round(Ink.blue + (Acc.blue - Ink.blue) * t), 255));
  end;
  FillPolyG(b, [PointF(4, 15), PointF(6.5, 19), PointF(1.5, 19)], Ink);
  FillPolyG(b, [PointF(12, 15), PointF(14.5, 19), PointF(9.5, 19)], Faint);
  FillPolyG(b, [PointF(20, 15), PointF(22.5, 19), PointF(17.5, 19)], Acc);
end;
procedure GProgress(b: TBGRABitmap); begin RRect(b,3,9,21,15,3,Ink); FillRRect(b,3,9,13,15,3,Acc); end;
{ TTyGauge: a speedometer — upper scale arc + accent needle + hub }
procedure GGauge(b: TBGRABitmap); begin PolyL(b,[PointF(3.5,15),PointF(5,10.5),PointF(8.5,7.5),PointF(12,6.5),PointF(15.5,7.5),PointF(19,10.5),PointF(20.5,15)],Ink,1.8); Line(b,12,16,16.5,9,Acc,2); FillCirc(b,12,16,1.6,Acc); end;
{ TTyCircularProgress: a faint track ring + a ~3/4 accent progress arc }
procedure GCircularProgress(b: TBGRABitmap); begin Circ(b,12,12,7,Faint,2); PolyL(b,[PointF(12,5),PointF(16.9,7),PointF(19,12),PointF(16.9,17),PointF(12,19),PointF(7.1,17)],Acc,2.4); end;
{ TTyActivityIndicator: a spinning accent "C" arc (no track) }
procedure GActivityIndicator(b: TBGRABitmap); begin PolyL(b,[PointF(7.1,17),PointF(12,19),PointF(16.9,17),PointF(19,12),PointF(16.9,7),PointF(12,5)],Acc,2.6); end;
{ TTyActivityBar: an indeterminate linear bar — track outline + a mid-track accent segment (marching) }
procedure GActivityBar(b: TBGRABitmap); begin RRect(b,3,9,21,15,3,Ink); FillRRect(b,9,9,15,15,3,Acc); end;
{ TTyMeter: a dial arc with tick marks + accent needle + hub }
procedure GMeter(b: TBGRABitmap); begin PolyL(b,[PointF(4,14),PointF(6,9),PointF(12,6.5),PointF(18,9),PointF(20,14)],Ink,1.6); Line(b,4,14,5.4,13.3,Ink,1.2); Line(b,12,6.5,12,8,Ink,1.2); Line(b,20,14,18.6,13.3,Ink,1.2); Line(b,12,16,15.5,9.5,Acc,2); FillCirc(b,12,16,1.6,Acc); end;
{ TTyLevelMeter: a VU bar — track + lit accent segments + a peak line }
procedure GLevelMeter(b: TBGRABitmap); begin RRect(b,3,8,21,16,2,Ink); FillRRect(b,5,10,7.5,14,0.8,Acc); FillRRect(b,8.5,10,11,14,0.8,Acc); FillRRect(b,12,10,14.5,14,0.8,Acc); FillRRect(b,15.5,10,18,14,0.8,Faint); Line(b,19.5,8,19.5,16,Acc,1.6); end;
{ TTyDial: a knob body + accent pointer + hub }
procedure GDial(b: TBGRABitmap); begin FillCirc(b,12,12,9,Faint); Circ(b,12,12,9,Ink); Line(b,12,12,6,6,Acc); FillCirc(b,12,12,2,Ink); end;
{ TTyAnalogClock: a face with 4 ticks + hour/minute/accent-second hands + hub }
procedure GAnalogClock(b: TBGRABitmap); begin Circ(b,12,12,8.5,Ink,1.4); Line(b,12,4.5,12,6,Ink,1); Line(b,12,18,12,19.5,Ink,1); Line(b,4.5,12,6,12,Ink,1); Line(b,18,12,19.5,12,Ink,1); Line(b,12,12,12,7.5,Ink,1.6); Line(b,12,12,15.5,12,Ink,1.4); Line(b,12,12,9,15.5,Acc,1); FillCirc(b,12,12,1.4,Acc); end;
{ TTySparkline: an accent trend polyline + last-point dot over a faint baseline }
procedure GSparkline(b: TBGRABitmap); begin PolyL(b,[PointF(4,15),PointF(7,11),PointF(10,13),PointF(13,6),PointF(16,10),PointF(20,7)],Acc,2); FillCirc(b,20,7,1.8,Acc); Line(b,3,19,21,19,Faint,1.2); end;
{ TTyRating: a single filled accent star }
procedure GRating(b: TBGRABitmap); begin FillPolyG(b,[PointF(12,3.8),PointF(13.94,9.33),PointF(19.8,9.47),PointF(15.14,13.02),PointF(16.82,18.63),PointF(12,15.3),PointF(7.18,18.63),PointF(8.86,13.02),PointF(4.2,9.47),PointF(10.06,9.33)],Acc); end;
{ TTyGearDial: a gear body (teeth around the rim) + accent pointer + hub }
procedure GGearDial(b: TBGRABitmap); var i: Integer; a, cx, cy, rr, tr: Double; begin cx:=12; cy:=12; rr:=8; tr:=10.5; for i:=0 to 7 do begin a:=i*Pi/4; Line(b, cx+rr*Cos(a), cy+rr*Sin(a), cx+tr*Cos(a), cy+tr*Sin(a), Ink, 2.2); end; FillCirc(b,12,12,8,Faint); Circ(b,12,12,8,Ink); Circ(b,12,12,4.6,Ink); Line(b,12,12,6.5,6.5,Acc); FillCirc(b,12,12,1.8,Acc); end;
{ TTyGearActivityIndicator: a spinning accent gear (teeth + disc, faint hub, no pointer) }
procedure GGearActivityIndicator(b: TBGRABitmap); var i: Integer; a, cx, cy, rr, tr: Double; begin cx:=12; cy:=12; rr:=7; tr:=9.5; for i:=0 to 7 do begin a:=i*Pi/4+0.2; Line(b, cx+rr*Cos(a), cy+rr*Sin(a), cx+tr*Cos(a), cy+tr*Sin(a), Acc, 2.4); end; FillCirc(b,12,12,7,Acc); FillCirc(b,12,12,3,Faint); end;
{ TTyUpDown: stacked up/down spin buttons — a box split in two with accent arrows }
procedure GUpDown(b: TBGRABitmap); begin RRect(b,7,3,17,21,3,Ink); Line(b,7,12,17,12,Ink,1.2); FillPolyG(b,[PointF(12,6),PointF(14.6,9.4),PointF(9.4,9.4)],Acc); FillPolyG(b,[PointF(12,18),PointF(14.6,14.6),PointF(9.4,14.6)],Acc); end;
{ TTyLinkLabel: a chain link + an accent underline }
procedure GLinkLabel(b: TBGRABitmap); begin Circ(b,9,10,3,Ink,1.8); Circ(b,15,10,3,Ink,1.8); Line(b,10.5,10,13.5,10,Ink,1.8); Line(b,4,17,20,17,Acc,1.6); end;
{ TTyShadowLabel: an "A" with a faint offset shadow "A" behind it }
procedure GShadowLabel(b: TBGRABitmap); begin PolyL(b,[PointF(7.6,19),PointF(13.6,7),PointF(19.6,19)],Faint); Line(b,10.2,14.2,17,14.2,Faint); PolyL(b,[PointF(6,18),PointF(12,6),PointF(18,18)],Ink); Line(b,8.6,13.2,15.4,13.2,Ink); end;
{ TTyGlowLabel: an "A" over a soft accent halo }
procedure GGlowLabel(b: TBGRABitmap); begin FillCirc(b,12,13,7,Faint); PolyL(b,[PointF(6,18),PointF(12,6),PointF(18,18)],Ink); Line(b,8.6,13.2,15.4,13.2,Ink); end;
{ TTyHint: a tooltip bubble with a tail + two text lines }
procedure GHint(b: TBGRABitmap); begin FillRRect(b,3,4,21,16,3,Faint); FillPolyG(b,[PointF(7,16),PointF(7,20),PointF(12,16)],Faint); RRect(b,3,4,21,16,3,Ink); Line(b,6,9,18,9,Ink,1.5); Line(b,6,12,14,12,Ink,1.5); end;
{ TTyBalloonHint: a callout with an accent icon dot + title/body lines + tail }
procedure GBalloonHint(b: TBGRABitmap); begin FillRRect(b,3,3,21,15,3,Faint); FillPolyG(b,[PointF(8,15),PointF(8,20),PointF(13,15)],Faint); RRect(b,3,3,21,15,3,Ink); FillCirc(b,8,9,2.6,Acc); Line(b,12,8,18,8,Ink,1.5); Line(b,12,11,17,11,Ink,1.4); end;
{ TTyIconFont: a glyph tile — a filled rounded frame with an accent asterisk (a font of symbols) }
procedure GIconFont(b: TBGRABitmap); begin FillRRect(b,3,3,21,21,4,Faint); RRect(b,3,3,21,21,4,Ink); Line(b,12,7,12,17,Acc,1.8); Line(b,7.5,9.5,16.5,14.5,Acc,1.8); Line(b,16.5,9.5,7.5,14.5,Acc,1.8); end;
{ TTyLucideIconFont: the same asterisk mark, but on a STACK of sheets -- a bundled pack 
  rather than a font you point at. }
procedure GLucideIconFont(b: TBGRABitmap); begin RRect(b,6,2,21,17,3,Faint); FillRRect(b,3,7,18,22,3,Faint); RRect(b,3,7,18,22,3,Ink); Line(b,10.5,11,10.5,18,Acc,1.6); Line(b,7.2,12.7,13.8,16.3,Acc,1.6); Line(b,13.8,12.7,7.2,16.3,Acc,1.6); end;
{ TTyCharImage: a rounded frame with an accent 5-point star (a single glyph char as an image) }
procedure GCharImage(b: TBGRABitmap); begin RRect(b,3,3,21,21,4,Ink,2); FillPolyG(b,[PointF(12,6),PointF(13.6,10.1),PointF(18,10.4),PointF(14.6,13.2),PointF(15.7,17.5),PointF(12,15),PointF(8.3,17.5),PointF(9.4,13.2),PointF(6,10.4),PointF(10.4,10.1)],Acc); end;
{ TTyGlyphImageList: two overlapping glyph tiles, the front carrying an accent mark }
procedure GGlyphImageList(b: TBGRABitmap); begin FillRRect(b,3,3,16,16,3,Faint); RRect(b,3,3,16,16,3,Ink,1.2); Line(b,9.5,4,9.5,15,Ink,1); Line(b,4,9.5,15,9.5,Ink,1); FillRRect(b,8,8,21,21,3,Faint); RRect(b,8,8,21,21,3,Ink,1.2); PolyL(b,[PointF(11,15),PointF(13.5,18),PointF(18,12)],Acc,1.6); FillCirc(b,18.5,10.5,1.6,Acc); end;
{ TTyImage: a rounded photo frame with an accent sun + a mountain silhouette }
procedure GImage(b: TBGRABitmap); begin RRect(b,3,5,21,19,2,Ink); FillCirc(b,7.5,9,2,Acc); PolyL(b,[PointF(4,18),PointF(9,12),PointF(12,15),PointF(16,9),PointF(20,18)],Ink); end;
{ TTyImageCollection: a stack of overlapping photo tiles (mountain + sun in the front) }
procedure GImageCollection(b: TBGRABitmap);
begin
  FillRRect(b,9,5,22,15,2,Faint); RRect(b,9,5,22,15,2,Ink,1);
  FillRRect(b,5,9,18,19,2,Acc);   RRect(b,5,9,18,19,2,Ink,1);
  FillCirc(b,9,12,1.4,Faint);
  FillPolyG(b,[PointF(6,18),PointF(11,13),PointF(17,18)],Ink);
end;
{ TTyVirtualImageList: a list of image rows — a thumbnail square + a label line each }
procedure GVirtualImageList(b: TBGRABitmap);
var y: Integer;
begin
  for y := 0 to 2 do
  begin
    FillRRect(b,4,5+y*6,9,10+y*6,1,Acc); RRect(b,4,5+y*6,9,10+y*6,1,Ink,1);
    Line(b,12,7+y*6,20,7+y*6,Ink,1);
  end;
end;
{ TTyLucideImageList: the same image-list rows, but the top thumbnail carries the Lucide
  asterisk mark — an image list pre-fed from the bundled pack. }
procedure GLucideImageList(b: TBGRABitmap);
var y: Integer;
begin
  for y := 0 to 2 do
  begin
    FillRRect(b,4,5+y*6,9,10+y*6,1,Faint); RRect(b,4,5+y*6,9,10+y*6,1,Ink,1);
    Line(b,12,7+y*6,20,7+y*6,Ink,1);
  end;
  Line(b,6.5,5.7,6.5,9.3,Acc,1.2); Line(b,5.2,6.6,7.8,8.4,Acc,1.2); Line(b,7.8,6.6,5.2,8.4,Acc,1.2);
end;
{ TTyGlyphButton: a rounded command button — accent icon square on the left + caption lines }
procedure GGlyphButton(b: TBGRABitmap); begin RRect(b,3,7,21,17,3,Ink); FillRRect(b,6,10,11,15,1.5,Acc); Line(b,13,11,18,11,Ink,1.4); Line(b,13,14,17,14,Ink,1.4); end;
{ TTyGlyphContainerButton: a tall ribbon button — big accent icon on top over a caption line }
procedure GGlyphContainerButton(b: TBGRABitmap); begin RRect(b,6,3,18,21,3,Ink); FillRRect(b,9,6,15,12,1.5,Acc); Line(b,8,16,16,16,Ink,1.4); end;
{ TTySpeedButton: a flat toolbar button (faint outline only) with an accent glyph }
procedure GSpeedButton(b: TBGRABitmap); begin RRect(b,4,4,20,20,3,Faint); FillCirc(b,12,12,4,Acc); end;
{ TTyDropDownButton: a split button — a divider carving off a right zone with a down triangle }
procedure GDropDownButton(b: TBGRABitmap); begin RRect(b,3,7,21,17,3,Ink); Line(b,15.5,7.5,15.5,16.5,Faint,1.3); FillPolyG(b,[PointF(16.4,11),PointF(19.6,11),PointF(18,13.6)],Acc); end;
{ TTyMenuButton: a button with a caption line + a trailing down triangle (whole button drops) }
procedure GMenuButton(b: TBGRABitmap); begin RRect(b,3,7,21,17,3,Ink); Line(b,7,12,14,12,Acc,2.2); FillPolyG(b,[PointF(15.4,10.8),PointF(18.6,10.8),PointF(17,13.4)],Ink); end;
{ TTyColorButton: a button with an accent colour swatch + faint hex-text ticks }
procedure GColorButton(b: TBGRABitmap); begin RRect(b,3,7,21,17,3,Ink); FillRRect(b,6,10,12,15,1.5,Acc); Line(b,15,11,19,11,Faint,1.3); Line(b,15,14,18,14,Faint,1.3); end;
{ TTyButtonGroup: three adjacent segments in one rounded outline, the middle one accent-selected }
procedure GButtonGroup(b: TBGRABitmap); begin FillRRect(b,9,8,15,16,0,Acc); RRect(b,3,8,21,16,2,Ink); Line(b,9,8,9,16,Ink,1); Line(b,15,8,15,16,Ink,1); end;
{ TTyRibbon: a command band — a tab strip on top (accent active tab) + a content band with group dividers }
procedure GRibbon(b: TBGRABitmap); begin RRect(b,2,4,22,20,2,Ink); Line(b,2,9,22,9,Ink,1); FillRRect(b,3,5,8,9,1,Acc); Line(b,10,7,13,7,Ink); Line(b,15,7,19,7,Ink); Line(b,8,12,8,18,Ink,1); Line(b,15,12,15,18,Ink,1); end;
{ TTyRibbonPage: one ribbon page with group dividers + an accent control }
procedure GRibbonPage(b: TBGRABitmap); begin RRect(b,3,4,21,20,2,Ink); Line(b,10,4,10,20,Ink,1); Line(b,15,4,15,20,Ink,1); FillRRect(b,5,7,8,13,1,Acc); end;
{ TTyRibbonGroup: a labelled group box — a bottom caption band + an accent control + text lines }
procedure GRibbonGroup(b: TBGRABitmap); begin RRect(b,4,4,20,20,2,Ink); Line(b,4,16,20,16,Ink,1); Line(b,8,18,16,18,Faint); FillRRect(b,7,7,10,14,1,Acc); Line(b,13,8,17,8,Faint); Line(b,13,12,17,12,Faint); end;
{ TTyRibbonAppMenu: the accent "File" application button with a down triangle }
procedure GRibbonAppMenu(b: TBGRABitmap); begin FillRRect(b,3,7,17,17,3,Acc); Line(b,6,12,12,12,Faint,1.6); RRect(b,3,7,17,17,3,Ink); FillPolyG(b,[PointF(18.4,10.6),PointF(21.6,10.6),PointF(20,13.4)],Ink); end;
{ TTyRibbonQuickAccess: a compact command strip with three tiny command marks }
procedure GRibbonQuickAccess(b: TBGRABitmap); begin FillRRect(b,2,8,22,16,3,Faint); RRect(b,2,8,22,16,3,Ink); FillRRect(b,4,10,8,14,1,Ink); FillCirc(b,12,12,2,Ink); FillRRect(b,15,10,19,14,1,Acc); end;
{ TTyRibbonGallery: a 3x2 grid of thumbnail cells (one accent-selected) + a dropdown chevron }
procedure GRibbonGallery(b: TBGRABitmap);
var i: Integer; cx, cy: single;
begin
  RRect(b,2,3,22,17,2,Ink);
  for i := 0 to 5 do
  begin
    cx := 4 + (i mod 3) * 6.2; cy := 5 + (i div 3) * 6.2;
    if i = 1 then FillRRect(b, cx, cy, cx+5, cy+5, 1, Acc)
    else RRect(b, cx, cy, cx+5, cy+5, 1, Faint);
  end;
  FillPolyG(b,[PointF(9,20),PointF(15,20),PointF(12,23)],Ink);
end;
{ TTyRibbonBackstage: a window with an accent left sidebar (rows) + a content area (the File view) }
procedure GRibbonBackstage(b: TBGRABitmap); begin FillRRect(b,3,4,9,20,1,Acc); RRect(b,3,4,21,20,2,Ink); Line(b,5,8,7,8,Faint); Line(b,5,12,7,12,Faint); Line(b,5,16,7,16,Faint); Line(b,12,8,19,8,Ink); Line(b,12,12,17,12,Faint); Line(b,12,16,18,16,Faint); end;
procedure GControlList(b: TBGRABitmap);
begin
  RRect(b,3,3,21,21,2,Ink);
  FillRRect(b,6,6,10,10,1,Acc); Line(b,13,8,18,8,Ink);
  Line(b,3,12,21,12,Ink,1);
  FillRRect(b,6,14,10,18,1,Acc); Line(b,13,16,18,16,Ink);
end;
procedure GControlListButton(b: TBGRABitmap);
begin
  RRect(b,2,4,22,20,2,Ink);
  Line(b,5,9,10,9,Ink); Line(b,5,15,10,15,Ink);
  FillRRect(b,12,7,19,11,1,Acc); RRect(b,12,13,19,17,1,Ink,1);
end;
procedure GListBox(b: TBGRABitmap); begin RRect(b,3,4,21,20,2,Ink); Line(b,6,9,18,9,Acc,2); Line(b,6,13,18,13,Ink); Line(b,6,17,15,17,Ink); end;
procedure GTabControl(b: TBGRABitmap); begin FillRRect(b,3.5,5,11.5,10.5,1.5,Acc); RRect(b,12.5,6.2,20,10.5,1.5,Ink); RRect(b,3,10,21,20,2,Ink); end;
procedure GTabSheet(b: TBGRABitmap); begin RRect(b,3,4,21,20,2,Ink); Line(b,3,9,21,9,Acc,2); end;
procedure GGroupBox(b: TBGRABitmap); begin RRect(b,4,7,20,20,2,Ink); Line(b,6.5,7,11.5,7,Acc,2.6); end;
procedure GPanel(b: TBGRABitmap); begin RRect(b,3,5,21,19,2,Ink); end;
procedure GScrollBar(b: TBGRABitmap); begin RRect(b,9,3,15,21,3,Ink); PolyL(b,[PointF(10.5,7),PointF(12,5.5),PointF(13.5,7)],Ink); PolyL(b,[PointF(10.5,17),PointF(12,18.5),PointF(13.5,17)],Ink); FillRRect(b,9.5,10,14.5,15,1.5,Acc); end;
procedure GSpinEdit(b: TBGRABitmap); begin RRect(b,3,7,15,17,2,Ink); Line(b,6,9.5,6,14.5,Acc,2); Line(b,15,7,15,17,Ink); PolyL(b,[PointF(16.5,11),PointF(18,9.5),PointF(19.5,11)],Ink); PolyL(b,[PointF(16.5,13),PointF(18,14.5),PointF(19.5,13)],Ink); end;
{ TTyFloatSpinEdit: the spin box again, but the field holds "digit . digit" instead of a bare
  caret — that decimal point is the whole difference between it and TTySpinEdit. }
procedure GFloatSpinEdit(b: TBGRABitmap); begin RRect(b,3,7,15,17,2,Ink); Line(b,6,10,6,14,Acc,1.6); FillCirc(b,8.4,13.6,0.95,Acc); Line(b,11,10,11,14,Acc,1.6); Line(b,15,7,15,17,Ink); PolyL(b,[PointF(16.5,11),PointF(18,9.5),PointF(19.5,11)],Ink); PolyL(b,[PointF(16.5,13),PointF(18,14.5),PointF(19.5,13)],Ink); end;
procedure GMemo(b: TBGRABitmap); begin RRect(b,3,3,21,21,2,Ink); Line(b,6,8,17,8,Ink); Line(b,6,12,17,12,Ink); Line(b,6,16,13,16,Ink); end;
{ TTyRichEdit: the memo's page, its first lines taken by a large accent "A" (formatted text), two
  short lines beside it and a full line under it }
procedure GRichEdit(b: TBGRABitmap);
begin
  RRect(b,3,3,21,21,2,Ink);
  PolyL(b,[PointF(5.8,13.4),PointF(8.9,5.6),PointF(12,13.4)],Acc,2);
  Line(b,7.1,10.6,10.7,10.6,Acc,1.6);
  Line(b,14,7.5,18,7.5,Ink); Line(b,14,11.5,18,11.5,Ink);
  Line(b,6,16.5,18,16.5,Ink);
end;
{ TTyRichEditRuler: a ruler's strip with its ticks, the first-line indent's accent triangle
  above it and the hanging indent's below it, at the same place }
procedure GRichEditRuler(b: TBGRABitmap);
begin
  RRect(b,2,8,22,16,1.5,Ink);
  Line(b,10,8,10,12.5,Ink,1); Line(b,14,8,14,11,Ink,1); Line(b,18,8,18,12.5,Ink,1);
  FillPolyG(b,[PointF(3.4,3),PointF(8.6,3),PointF(6,7)],Acc);
  FillPolyG(b,[PointF(3.4,21),PointF(8.6,21),PointF(6,17)],Acc);
end;
{ terminal: a window with a title strip, a > prompt and an underscore cursor, two short output lines }
procedure GTerminal(b: TBGRABitmap); begin RRect(b,3,4,21,20,2,Ink); Line(b,3,8,21,8,Ink); Line(b,6,11,8,13,Acc); Line(b,8,13,6,15,Acc); Line(b,10,15,13,15,Acc); Line(b,6,18,11,18,Ink); Line(b,13,18,18,18,Ink); end;
procedure GTitleBar(b: TBGRABitmap); begin RRect(b,3,4,21,20,2,Ink); Line(b,3,9,21,9,Ink); FillCirc(b,15,6.5,0.9,Ink); FillCirc(b,17,6.5,0.9,Ink); FillCirc(b,19,6.5,0.9,Acc); end;
procedure GMenuBar(b: TBGRABitmap); begin RRect(b,3,6,21,12,2,Ink); Line(b,6,9,8,9,Acc); Line(b,10,9,12,9,Ink); Line(b,14,9,16,9,Ink); end;
procedure GStyleController(b: TBGRABitmap); begin RRect(b,4,4,20,20,3,Ink); FillPolyG(b,[PointF(5,19),PointF(19,19),PointF(5,5)],Acc); end;
procedure GPopupMenu(b: TBGRABitmap); begin RRect(b,4,3,19,21,2,Ink); Line(b,7,7,16,7,Ink); Line(b,7,11,16,11,Acc); Line(b,7,15,16,15,Ink); end;
procedure GImagesMenu(b: TBGRABitmap); begin RRect(b,4,3,19,21,2,Ink); FillRRect(b,6,6,9,9,1,Acc); Line(b,11,7.5,16,7.5,Ink); FillRRect(b,6,11,9,14,1,Acc); Line(b,11,12.5,16,12.5,Ink); FillRRect(b,6,16,9,19,1,Acc); Line(b,11,17.5,16,17.5,Ink); end;
procedure GMenuEx(b: TBGRABitmap); begin RRect(b,4,3,19,21,2,Ink); Line(b,7,7,12,7,Acc); Line(b,7,11,16,11,Ink); Line(b,7,15,16,15,Ink); Line(b,7,18.5,16,18.5,Ink); end;

{ TTyNativeStyler: a plain rect (native control) with an accent paint-drop swatch in the corner }
procedure GNativeStyler(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  FillRRect(b,14,13,20,19,2,Acc);
  RRect(b,14,13,20,19,2,Acc);
end;

{ TTySplitter: vertical centre line with left+right arrowheads (resize handle) }
procedure GSplitter(b: TBGRABitmap);
begin
  Line(b,12,3,12,21,Ink,2);
  PolyL(b,[PointF(8,10),PointF(5,12),PointF(8,14)],Acc,1.8);
  PolyL(b,[PointF(16,10),PointF(19,12),PointF(16,14)],Acc,1.8);
end;

{ TTyStatusBar: rounded rect with thin bottom band divided into 3 cells }
procedure GStatusBar(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Line(b,3,15,21,15,Ink);
  FillRRect(b,3.5,15.5,20.5,19.5,1,Faint);
  Line(b,9,15,9,20,Ink,1);
  Line(b,15,15,15,20,Ink,1);
end;

{ TTyToolBar: rounded rect with a top band holding 3 small dot-buttons }
procedure GToolBar(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Line(b,3,10,21,10,Ink);
  FillRRect(b,3.5,4.5,20.5,9.5,1,Faint);
  FillCirc(b,7.5,7,1.8,Acc);
  FillCirc(b,12,7,1.8,Ink);
  FillCirc(b,16.5,7,1.8,Ink);
end;

{ TTyToolButton: one flat tool button — a faint tool-bar strip behind it, an accent glyph
  square, and the trailing drop-down chevron that is this class's own (tbsDropDown) }
procedure GToolButton(b: TBGRABitmap);
begin
  Line(b,2,19,22,19,Faint,1.2);                     // the bar it sits on
  RRect(b,4,5,20,17,2.5,Ink);                       // the button face
  FillRRect(b,6.5,8,12,13.5,1.5,Acc);               // its glyph
  Line(b,14.5,6,14.5,16,Faint,1.1);                 // the split divider
  FillPolyG(b,[PointF(16,10),PointF(19,10),PointF(17.5,12.6)],Ink);   // the arrow
end;

{ TTyColorToolButton: a split tool button whose glyph is a letter A with a colour bar under it,
  the arrow beside them }
procedure GColorToolButton(b: TBGRABitmap);
begin
  RRect(b,3,3,21,21,2.5,Ink);                                   // the button face
  PolyL(b,[PointF(6.2,14.2),PointF(9,6),PointF(11.8,14.2)],Ink,1.4);   // the letter A
  Line(b,7.2,11.4,10.8,11.4,Ink,1.2);
  FillRRect(b,5.5,16,12.5,18.6,0.4,Acc);                        // the colour bar under it
  Line(b,14.5,5.5,14.5,18.5,Faint,1.1);                         // the split divider
  FillPolyG(b,[PointF(16,11),PointF(19,11),PointF(17.5,13.6)],Ink);   // the arrow
end;

{ TTyToolSeparator: a single short vertical line centred in the icon }
procedure GToolSeparator(b: TBGRABitmap);
begin
  Line(b,12,6,12,18,Faint,1.4);
  Line(b,12,7,12,17,Ink,1.8);
end;

{ TTyBevel: a 3D framed rectangle (outer bevel highlight/shadow + inset inner ring -> groove/ridge) }
procedure GBevel(b: TBGRABitmap);
begin
  Line(b,4,4,20,4,Acc,1.7); Line(b,4,4,4,20,Acc,1.7);
  Line(b,4,20,20,20,Ink,1.7); Line(b,20,4,20,20,Ink,1.7);
  Line(b,7,7,17,7,Ink,1.3); Line(b,7,7,7,17,Ink,1.3);
  Line(b,7,17,17,17,Faint,1.3); Line(b,17,7,17,17,Faint,1.3);
end;

{ TTyDivider: a short accent caption bar on the left + a thin rule filling to the right }
procedure GDivider(b: TBGRABitmap);
begin
  Line(b,4,12,9,12,Acc,2.4); Line(b,11,12,20,12,Ink,1.4);
  Line(b,4,7,7,7,Faint,1.1); Line(b,4,17,6,17,Faint,1.1);
end;

{ TTyPaintPanel: a panel frame with an accent paint swipe + brush nib (owner-draw surface) }
procedure GPaintPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2.5,Ink);
  PolyL(b,[PointF(6,17),PointF(10,10),PointF(15,8)],Acc,2.2);
  FillPolyG(b,[PointF(15,8),PointF(18.4,6.2),PointF(16.8,10.4)],Acc);
  Line(b,7.2,14.6,9.2,13.6,Faint,1.2);
end;

{ TTySizeBox: a panel corner with a diagonal 3/2/1 ladder of dots (the Windows size grip) }
procedure GSizeBox(b: TBGRABitmap);
begin
  RRect(b,3,3,21,21,2,Ink);
  FillCirc(b,9,17,1.15,Acc);  FillCirc(b,13,17,1.15,Ink);  FillCirc(b,17,17,1.15,Ink);
  FillCirc(b,13,13,1.15,Ink); FillCirc(b,17,13,1.15,Ink);
  FillCirc(b,17,9,1.15,Ink);
end;

{ TTyRadioGroup: a group-box frame (caption stub) enclosing a selected + an unselected radio row }
procedure GRadioGroup(b: TBGRABitmap);
begin
  RRect(b,4,7,20,20,2,Ink); Line(b,6.5,7,11.5,7,Acc,2.6);
  Circ(b,8,12,2,Ink,1.2); FillCirc(b,8,12,0.9,Acc); Line(b,11.5,12,17,12,Faint,1.2);
  Circ(b,8,16.5,2,Ink,1.2); Line(b,11.5,16.5,17,16.5,Faint,1.2);
end;

{ TTyCheckGroup: a titled group frame with two check rows — first ticked (accent), second empty }
procedure GCheckGroup(b: TBGRABitmap);
begin
  RRect(b,3,6,21,20,2,Ink); Line(b,6,6,11,6,Acc,2.6);
  RRect(b,6,9.5,9,12.5,0.6,Ink); PolyL(b,[PointF(6.4,11),PointF(7.3,11.9),PointF(8.7,10.1)],Acc,1.3);
  Line(b,11,11,18,11,Faint,1.2);
  RRect(b,6,14.5,9,17.5,0.6,Ink); Line(b,11,16,18,16,Faint,1.2);
end;

{ TTyToolGroupPanel: a group box with a bottom caption band + a row of small tool-button tiles }
procedure GToolGroupPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); Line(b,3,16,21,16,Ink,1); Line(b,8,18,16,18,Faint);
  FillRRect(b,5.5,6.5,9.5,13.5,1,Acc);
  FillRRect(b,10.5,6.5,14.5,13.5,1,Faint);
  FillRRect(b,15.5,6.5,19.5,13.5,1,Faint);
end;

{ TTyScrollBox: a panel frame with a right-edge scrollbar track + accent thumb (a scrolling viewport) }
procedure GScrollBox(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); Line(b,16.5,4,16.5,20,Faint,1);
  FillRRect(b,17.5,5,19.5,19,1,Faint); FillRRect(b,17.5,6.5,19.5,12,1,Acc);
  Line(b,6,8,13,8,Faint,1.2); Line(b,6,11.5,13,11.5,Faint,1.2); Line(b,6,15,10,15,Faint,1.2);
end;

{ TTyScrollPanel: a panel frame with four accent arrowheads fanning toward each edge + a centre dot }
procedure GScrollPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2.5,Ink); FillCirc(b,12,12,1.1,Ink);
  PolyL(b,[PointF(10.6,8),PointF(12,6.4),PointF(13.4,8)],Acc,1.5);
  PolyL(b,[PointF(10.6,16),PointF(12,17.6),PointF(13.4,16)],Acc,1.5);
  PolyL(b,[PointF(7,10.6),PointF(5.4,12),PointF(7,13.4)],Acc,1.5);
  PolyL(b,[PointF(17,10.6),PointF(18.6,12),PointF(17,13.4)],Acc,1.5);
end;

{ TTyExPanel: a collapsible panel — a rounded frame with a tinted header band, a down-chevron + title }
procedure GExPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); FillRRect(b,4,5,20,9.5,1,Faint);
  FillPolyG(b,[PointF(6,7),PointF(9,7),PointF(7.5,9)],Acc);
  Line(b,11,7.4,17,7.4,Ink,1.2); Line(b,6,13,18,13,Faint,1.2); Line(b,6,16.5,15,16.5,Faint,1.2);
end;

{ TTyExPanelActions: a header band with its caption line and, at the far end, two accent
  buttons -- the action area of a collapsible panel's header }
procedure GExPanelActions(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,6,12,11,12,Faint,1.3);
  FillRRect(b,13,9.5,16,14.5,0.8,Acc);
  FillRRect(b,17,9.5,20,14.5,0.8,Acc);
end;

{ TTyAccordion: three section headers stacked in one frame, each with its chevron -- the
  middle section open (accent chevron pointing down, its body under it), the other two closed }
procedure GAccordion(b: TBGRABitmap);
begin
  RRect(b,3,3.5,21,20.5,2,Ink);
  Line(b,3,8,21,8,Ink,1); Line(b,3,16,21,16,Ink,1);
  PolyL(b,[PointF(5.6,4.9),PointF(7,5.8),PointF(5.6,6.7)],Ink,1.2);
  Line(b,9.2,5.8,16.5,5.8,Faint,1.2);
  PolyL(b,[PointF(5.1,9.8),PointF(6.2,11.1),PointF(7.3,9.8)],Acc,1.4);
  Line(b,9.2,10.4,16.5,10.4,Ink,1.2);
  Line(b,6,13.4,17.5,13.4,Faint,1.2);
  PolyL(b,[PointF(5.6,17.3),PointF(7,18.2),PointF(5.6,19.1)],Ink,1.2);
  Line(b,9.2,18.2,16.5,18.2,Faint,1.2);
end;

{ TTyPageScroller: a strip of three items cut at both ends by accent arrows -- a filled triangle
  at each end, the strip running on under them }
procedure GPageScroller(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,8,10,8,14,Faint,1.2); Line(b,12,10,12,14,Ink,1.2); Line(b,16,10,16,14,Faint,1.2);
  FillPolyG(b,[PointF(6,9.5),PointF(6,14.5),PointF(3.6,12)],Acc);
  FillPolyG(b,[PointF(18,9.5),PointF(18,14.5),PointF(20.4,12)],Acc);
end;

{ TTyGridPanel: a rounded frame carved into a 3x2 cell grid, top-left cell accent-filled }
procedure GGridPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); FillRRect(b,4,5,10,11,1,Acc);
  Line(b,10,4,10,20,Ink,1); Line(b,16,4,16,20,Ink,1); Line(b,3,12,21,12,Ink,1);
end;

{ TTyRelativePanel: an accent tile top-left + a sibling tile to its right with a connector arrow }
procedure GRelativePanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); FillRRect(b,5.5,6.5,10.5,11.5,1,Acc); RRect(b,13,6.5,18.5,11.5,1,Faint);
  Line(b,10.5,9,13,9,Ink,1.2); PolyL(b,[PointF(12,7.8),PointF(13,9),PointF(12,10.2)],Ink,1.1);
  Line(b,5.5,14.5,18.5,14.5,Faint,1.2); Line(b,5.5,17.2,15,17.2,Faint,1.2);
end;

{ TTyFlowPanel: a frame whose tiles flow along a line and wrap to the next -- three across the
  first line (the first accent), two starting the second }
procedure GFlowPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  FillRRect(b,5,6.5,9,10.5,0.8,Acc); RRect(b,10.5,6.5,14.5,10.5,0.8,Ink); RRect(b,16,6.5,19,10.5,0.8,Ink);
  RRect(b,5,13,10.5,17,0.8,Ink); RRect(b,12,13,15.5,17,0.8,Faint);
end;

{ TTyStackPanel: a frame with three bars stacked from the top -- one stretched across (accent),
  two of their own widths against the left }
procedure GStackPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  FillRRect(b,5.5,6.5,18.5,9.3,0.8,Acc);
  RRect(b,5.5,11,14,13.8,0.8,Ink);
  RRect(b,5.5,15.5,11.5,18.3,0.8,Faint);
end;

{ TTyToolBarEx: a toolbar strip (2 command dots) with a "»" overflow chevron at the right }
procedure GToolBarEx(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); Line(b,3,10,21,10,Ink); FillRRect(b,3.5,4.5,20.5,9.5,1,Faint);
  FillCirc(b,7,7,1.7,Acc); FillCirc(b,11,7,1.7,Ink);
  PolyL(b,[PointF(14.5,5.5),PointF(16.5,7),PointF(14.5,8.5)],Acc,1.4);
  PolyL(b,[PointF(16.5,5.5),PointF(18.5,7),PointF(16.5,8.5)],Acc,1.4);
end;

{ TTyControlBar: two horizontal bands, each with a left gripper rail + tool dots (a band host) }
procedure GControlBar(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Line(b,5.5,6,5.5,10,Acc,1.3); Line(b,7,6,7,10,Acc,1.3);
  FillCirc(b,10,8,1.3,Ink); FillCirc(b,13.5,8,1.3,Ink); FillCirc(b,17,8,1.3,Faint);
  Line(b,3,12,21,12,Faint,1);
  Line(b,5.5,14,5.5,18,Acc,1.3); Line(b,7,14,7,18,Acc,1.3);
  FillCirc(b,10,16,1.3,Ink); FillCirc(b,13.5,16,1.3,Faint);
end;

{ TTyCoolBar: a rebar — two stacked draggable bands with accent dot-grippers + faint content bars }
procedure GCoolBar(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); Line(b,3,12,21,12,Ink,1);
  FillCirc(b,5.4,7.4,0.8,Acc); FillCirc(b,5.4,9.4,0.8,Acc); FillRRect(b,8,7,18,10,0.8,Faint);
  FillCirc(b,5.4,15,0.8,Acc); FillCirc(b,5.4,17,0.8,Acc); FillRRect(b,8,14.6,15,17.6,0.8,Faint);
end;

{ TTyHeaderControl: a column-header strip — 3 sections divided by rules, first with a sort triangle }
procedure GHeaderControl(b: TBGRABitmap);
begin
  RRect(b,3,5,21,19,2,Ink); Line(b,3,10.5,21,10.5,Ink,1.1);
  Line(b,9,5,9,10.5,Ink,1); Line(b,15,5,15,10.5,Ink,1);
  FillPolyG(b,[PointF(5.5,6.6),PointF(8,6.6),PointF(6.75,9)],Acc);
  Line(b,10.5,7.8,13.5,7.8,Faint,1); Line(b,16.5,7.8,19,7.8,Faint,1);
end;

{ TTyListGroupPanel: an Outlook grouped list — an expanded group-header (down-chevron + items) over a
  collapsed group-header (right-chevron) }
procedure GListGroupPanel(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink); FillRRect(b,4,5,20,8.5,0.5,Faint);
  PolyL(b,[PointF(6,6.4),PointF(7.2,7.6),PointF(8.4,6.4)],Ink,1.1); Line(b,10,7,17,7,Ink,1.3);
  Line(b,7,11,18,11,Faint,1.1); Line(b,7,13.5,16,13.5,Faint,1.1);
  FillRRect(b,4,15.5,20,19,0.5,Faint);
  PolyL(b,[PointF(6,16.4),PointF(7.2,17.6),PointF(6,18.8)],Ink,1.1); Line(b,10,17.6,17,17.6,Ink,1.3);
end;

{ TTyCalendar: rounded rect with a top header bar + two rows of day dots }
procedure GCalendar(b: TBGRABitmap);
begin
  RRect(b,3,4,21,21,2,Ink);
  FillRRect(b,3.5,4.5,20.5,9.5,1,Acc);
  // two small page-turn dots in the header
  FillCirc(b,7,7,1.2,BGRAWhite);
  FillCirc(b,17,7,1.2,BGRAWhite);
  // grid dots: two rows of three
  FillCirc(b,8,13,1.2,Ink);
  FillCirc(b,12,13,1.2,Ink);
  FillCirc(b,16,13,1.2,Acc);
  FillCirc(b,8,17.5,1.2,Ink);
  FillCirc(b,12,17.5,1.2,Ink);
  FillCirc(b,16,17.5,1.2,Ink);
end;

{ TTyDateTimePicker: edit-field rounded rect with a chevron-down button on the right }
procedure GDateTimePicker(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,16,7,16,17,Ink,1);
  // chevron-down glyph inside the button area (x: 16..21 range)
  PolyL(b,[PointF(17.5,11.3),PointF(19,13),PointF(20.5,11.3)],Acc,1.8);
end;

{ TTyTreeView: a root row with a triangle expand button + two indented child rows }
procedure GTreeView(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  // root row: triangle (expand button) + row line
  FillPolyG(b,[PointF(6,7.5),PointF(9,9),PointF(6,10.5)],Acc);
  Line(b,10.5,9,19,9,Ink);
  // child row 1 (indented)
  Line(b,8,13,8,16,Faint,1.2);   // tree connector
  Line(b,8,13,10,13,Faint,1.2);
  Line(b,10.5,13,19,13,Ink);
  // child row 2 (indented)
  Line(b,8,16,10,16,Faint,1.2);
  Line(b,10.5,17,19,17,Ink);
end;

{ --- Dialogs palette group --------------------------------------------------- }

{ TTyMessage: dialog rect + a centred accent "!" (exclamation) }
procedure GTyMessage(b: TBGRABitmap);
begin
  RRect(b,4,4,20,20,3,Ink);
  Line(b,12,7.5,12,13.5,Acc,2.2);
  FillCirc(b,12,16.4,1.15,Acc);
end;

{ TTyInputDialog: dialog rect containing a small edit field with an accent caret }
procedure GTyInputDialog(b: TBGRABitmap);
begin
  RRect(b,3,5,21,19,2,Ink);
  RRect(b,6,10,18,14,1.2,Faint,1.3);
  Line(b,8,10.8,8,13.2,Acc,1.8);
end;

{ TTyPasswordDialog: dialog rect + a short row of accent dots (masked input) }
procedure GTyPasswordDialog(b: TBGRABitmap);
begin
  RRect(b,3,5,21,19,2,Ink);
  RRect(b,6,10,18,14,1.2,Faint,1.3);
  FillCirc(b,8.5,12,1.05,Acc);
  FillCirc(b,11.2,12,1.05,Acc);
  FillCirc(b,13.9,12,1.05,Ink);
  FillCirc(b,16.6,12,1.05,Ink);
end;

{ TTyTextDialog: dialog rect + 3 text lines (multi-line, GMemo-inside-a-frame) }
procedure GTyTextDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Line(b,6,9,18,9,Ink);
  Line(b,6,12,18,12,Ink);
  Line(b,6,15,13,15,Acc);
end;

{ TTySelectValueDialog: dialog rect + a combo chevron (reuse the GCombo motif) }
procedure GTySelectValueDialog(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  Line(b,15.5,7,15.5,17,Ink,1);
  PolyL(b,[PointF(17,11),PointF(18.5,13),PointF(20,11)],Acc,1.8);
  Line(b,6,12,13,12,Faint,1.3);
end;

{ TTySelectPathDialog: dialog rect + a folder glyph }
procedure GTySelectPathDialog(b: TBGRABitmap);
begin
  RRect(b,3,5,21,19,2,Ink);
  // folder tab + body
  PolyL(b,[PointF(7,9),PointF(9.5,9),PointF(11,10.5),PointF(16,10.5)],Acc,1.6);
  RRect(b,7,10.5,17,16,1.2,Acc);
end;

{ TTyColorDialog: dialog rect + an accent-filled swatch square }
procedure GTyColorDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  FillRRect(b,8,8,16,16,1.5,Acc);
  RRect(b,8,8,16,16,1.5,Ink,1.2);
end;

{ TTyFontDialog: dialog rect + a serif "A" }
procedure GTyFontDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  // 'A' strokes
  PolyL(b,[PointF(9,17),PointF(12,7),PointF(15,17)],Acc,1.9);
  Line(b,10.2,13,13.8,13,Acc,1.6);
  // serif feet
  Line(b,7.8,17,10.2,17,Ink,1.4);
  Line(b,13.8,17,16.2,17,Ink,1.4);
end;

{ TTyFindDialog: dialog rect + a magnifier (circle + short handle) }
procedure GTyFindDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Circ(b,11,11,3.6,Acc,1.9);
  Line(b,13.6,13.6,17,17,Acc,2);
end;

{ TTyReplaceDialog: a magnifier + two small swap arrows }
procedure GTyReplaceDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Circ(b,10,10,3.3,Ink,1.7);
  Line(b,12.4,12.4,15,15,Ink,1.8);
  // swap arrows (bottom-right)
  Line(b,13.5,17,19,17,Acc,1.5);
  PolyL(b,[PointF(17.5,15.5),PointF(19,17),PointF(17.5,18.5)],Acc,1.5);
  Line(b,13.5,20,19,20,Acc,1.5);
  PolyL(b,[PointF(15,18.5),PointF(13.5,20),PointF(15,21.5)],Acc,1.5);
end;

{ TTyProgressDialog: dialog rect + a progress-bar band (reuse the GProgress motif) }
procedure GTyProgressDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Line(b,6,9,18,9,Faint,1.3);
  RRect(b,6,13,18,17,2,Ink);
  FillRRect(b,6,13,13,17,2,Acc);
end;

{ TTyAboutDialog: dialog rect + an accent info mark ("i" = dot over a stem) }
procedure GTyAboutDialog(b: TBGRABitmap);
begin
  RRect(b,4,4,20,20,3,Ink);
  FillCirc(b,12,8.6,1.2,Acc);         // dot (top)
  Line(b,12,11.2,12,16.8,Acc,2.2);    // stem (below)
end;

{ TTyIconBrowserDialog: dialog rect holding a 2x2 grid of glyph cells, one of them picked
  (accent) -- the grid IS the dialog, so the icon says "choose an icon" and not just
  "a dialog". }
procedure GTyIconBrowserDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2.5,Ink);
  Line(b,3,8,21,8,Faint,1.2);          // a title strip, so it reads as a dialog
  FillRRect(b,6,10.5,11,15.5,1.2,Acc); // the picked cell
  RRect(b,13,10.5,18,15.5,1.2,Ink);
  RRect(b,6,16.8,11,18.6,1,Ink);
  RRect(b,13,16.8,18,18.6,1,Ink);
end;

{ --- Print dialogs (tycontrols_print) ------------------------------------------ }

{ A printer: the paper going in at the top, the body, a sheet coming out at the front. Shared by
  the three print dialogs, which add their own mark. }
procedure PrinterBody(b: TBGRABitmap);
begin
  RRect(b,7,3,17,8,0.8,Ink,1.4);           // the paper in the feeder
  RRect(b,3,8,21,16,2,Ink);                // the body
  FillCirc(b,17.5,11,0.9,Acc);             // the power light
  FillRRect(b,7,14,17,21,0.6,BGRA($FF,$FF,$FF,255));
  RRect(b,7,14,17,21,0.6,Ink,1.4);         // the printed sheet
end;

{ TTyPrintDialog: the printer, lines printed on its sheet }
procedure GTyPrintDialog(b: TBGRABitmap);
begin
  PrinterBody(b);
  Line(b,9,17,15,17,Acc,1.3);
  Line(b,9,19,13.5,19,Acc,1.3);
end;

{ TTyPrinterSetupDialog: the printer with a small gear (settings) on its sheet }
procedure GTyPrinterSetupDialog(b: TBGRABitmap);
begin
  PrinterBody(b);
  Circ(b,12,17.6,1.9,Acc,1.4);
  FillCirc(b,12,17.6,0.6,Acc);
end;

{ TTyPageSetupDialog: a sheet with its margins drawn in, and a corner ruler }
procedure GTyPageSetupDialog(b: TBGRABitmap);
begin
  RRect(b,5,3,19,21,1,Ink);
  RRect(b,8,6.5,16,17.5,0.3,Acc,1.1);
  Line(b,9.5,9,14.5,9,Faint,1.1);
  Line(b,9.5,11.5,14.5,11.5,Faint,1.1);
  Line(b,9.5,14,13,14,Faint,1.1);
end;

{ TTyTabSet: a pure tab strip — one selected tab + two unselected + baseline }
procedure GTabSet(b: TBGRABitmap); begin FillRRect(b,3,5,9,11,1.5,Acc); RRect(b,9.5,5,15.5,11,1.5,Ink); RRect(b,16,5,21,11,1.5,Ink); Line(b,3,11,21,11,Ink,1.4); end;

{ TTyShape: the classic shape-primitive pair — an outlined square overlapped by a filled circle }
procedure GShape(b: TBGRABitmap);
begin
  RRect(b,3.5,3.5,15.5,15.5,2,Ink);
  FillCirc(b,16,16,5.4,Acc);
end;

{ TTyStarShape: a filled 5-point star (outer r=9, inner r=3.9), first point straight up }
procedure GStarShape(b: TBGRABitmap);
const
  Star: array[0..9] of TPointF = (
    (x:12.00; y: 3.00), (x:14.29; y: 8.84), (x:20.56; y: 9.22), (x:15.71; y:13.21),
    (x:17.29; y:19.28), (x:12.00; y:15.90), (x: 6.71; y:19.28), (x: 8.29; y:13.21),
    (x: 3.44; y: 9.22), (x: 9.71; y: 8.84));
begin
  FillPolyG(b,Star,Acc);
  PolyL(b,[Star[0],Star[1],Star[2],Star[3],Star[4],Star[5],
           Star[6],Star[7],Star[8],Star[9],Star[0]],Ink,1.2);
end;

{ TTyArrow: a right-pointing block arrow (7 vertices), filled accent + ink outline }
procedure GArrow(b: TBGRABitmap);
const
  Arr: array[0..6] of TPointF = (
    (x:21.0; y:12.0), (x:12.9; y: 5.0), (x:12.9; y: 8.5), (x: 3.0; y: 8.5),
    (x: 3.0; y:15.5), (x:12.9; y:15.5), (x:12.9; y:19.0));
begin
  FillPolyG(b,Arr,Acc);
  PolyL(b,[Arr[0],Arr[1],Arr[2],Arr[3],Arr[4],Arr[5],Arr[6],Arr[0]],Ink,1.2);
end;

{ TTyListView: a report view -- header band on top, then rows of icon + text }
procedure GListView(b: TBGRABitmap);
var i: Integer; y: single;
begin
  RRect(b,3,4,21,20,2,Ink);
  FillRRect(b,3.6,4.6,20.4,8.4,1.2,Faint);      // header band
  Line(b,3,8.5,21,8.5,Ink,1.1);
  Line(b,12,4.6,12,8.4,Ink,0.9);                // one column divider
  for i := 0 to 2 do
  begin
    y := 11.0 + i * 3.4;
    FillRRect(b,5.2,y-1.3,7.6,y+1.3,0.6,Acc);   // per-row icon
    Line(b,9.4,y,18.6,y,Ink,1.1);               // per-row text
  end;
end;

{ TTyShellListView: a folder over a couple of file rows -- a folder-contents view }
procedure GShellListView(b: TBGRABitmap);
begin
  FillRRect(b,3,4,13,11,1.5,Acc);              // folder tab+body (top-left)
  FillRRect(b,3,6.5,13,15,1.5,Acc);
  RRect(b,3,4,21,20,2,Ink);                    // outer frame
  FillRRect(b,15.5,7.5,17.5,9.5,0.4,Faint);    // a file glyph + row
  Line(b,15,13,20,13,Ink,1.1);
  Line(b,15,16.5,20,16.5,Ink,1.1);
end;

{ TTyShellTreeView: a root folder branching down to two child folders -- a
  directory hierarchy (distinct from GTreeView's rows and GShellListView's frame) }
procedure GShellTreeView(b: TBGRABitmap);
begin
  // root folder (top-left): tab + body
  FillRRect(b,3,5.5,7,7,0.4,Acc);
  FillRRect(b,3,6.5,11,11,1,Acc);
  RRect(b,3,6.5,11,11,1,Ink);
  // tree connectors down the left, each stubbing right into a child folder
  Line(b,6.5,11,6.5,15,Faint,1.2);
  Line(b,6.5,15,9.5,15,Faint,1.2);
  Line(b,6.5,15,6.5,19,Faint,1.2);
  Line(b,6.5,19,9.5,19,Faint,1.2);
  // child folder 1
  FillRRect(b,10,13.4,13.5,14.4,0.3,Faint);
  FillRRect(b,10,14,20,16.6,0.7,Faint);
  RRect(b,10,14,20,16.6,0.7,Ink);
  // child folder 2
  FillRRect(b,10,17.4,13.5,18.4,0.3,Faint);
  FillRRect(b,10,18,20,20.6,0.7,Faint);
  RRect(b,10,18,20,20.6,0.7,Ink);
end;

{ TTyShellChangeNotifier: a folder watched by an eye -- the non-visual folder watcher }
procedure GShellChangeNotifier(b: TBGRABitmap);
begin
  FillRRect(b,3,10,8,11.6,0.4,Acc);               // folder tab
  FillRRect(b,3,11,14,20,1.2,Acc);                // folder body
  b.EllipseAntialias(16.5*GScale,7*GScale,5*GScale,3.2*GScale,Ink,1.3*GScale);   // the eye
  FillCirc(b,16.5,7,1.6,Ink);                     // its pupil
  Line(b,16,13,16,15.5,Faint,1.2);                // a change rippling down to the folder
  Line(b,18.5,12,18.5,16.5,Faint,1.2);
end;

{ The two grids share one skeleton on purpose — a frame, a tinted fixed ROW along the top and
  a tinted fixed COLUMN down the left, and the body carved into cells. That silhouette is what
  says "grid" at 16px (GGridPanel's cell frame has no fixed bands; GListView's header band has
  no fixed column), and drawing both from it makes them read as siblings. Only the CELL
  CONTENT differs, which is exactly what distinguishes the two classes. }

{ TTyDrawGrid: cells you paint yourself — one accent-filled cell plus two other cells holding
  arbitrary shapes, i.e. the owner-draw contract }
procedure GDrawGrid(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);                      // outer frame
  FillRRect(b,3.5,4.5,20.5,8.5,1,Faint);         // fixed row (top)
  FillRRect(b,3.5,8.5,8.5,19.5,1,Faint);         // fixed column (left)
  Line(b,3,8.5,21,8.5,Ink,1.1);                  // the two fixed-cell rules read as the axes
  Line(b,8.5,4,8.5,20,Ink,1.1);
  Line(b,3,14.2,21,14.2,Faint,1);                // body cell rules, lighter than the fixed ones
  Line(b,14.5,8.5,14.5,20,Faint,1);
  FillRRect(b,9.4,9.4,13.6,13.3,0.6,Acc);        // a fully painted cell
  FillCirc(b,17.5,11.3,1.7,Ink);                 // …and two cells drawn as free shapes
  FillPolyG(b,[PointF(11.5,15.4),PointF(13.4,18.6),PointF(9.6,18.6)],Ink);
end;

{ TTyStringGrid: the same grid holding TEXT — a text line per body cell, the current cell's in
  accent }
procedure GStringGrid(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  FillRRect(b,3.5,4.5,20.5,8.5,1,Faint);
  FillRRect(b,3.5,8.5,8.5,19.5,1,Faint);
  Line(b,3,8.5,21,8.5,Ink,1.1);
  Line(b,8.5,4,8.5,20,Ink,1.1);
  Line(b,3,14.2,21,14.2,Faint,1);
  Line(b,14.5,8.5,14.5,20,Faint,1);
  Line(b,4.8,6.5,7.2,6.5,Ink,1.1);               // fixed-cell captions (row + column headers)
  Line(b,10.2,6.5,12.8,6.5,Ink,1.1); Line(b,16.2,6.5,18.8,6.5,Ink,1.1);
  Line(b,4.8,11.3,7.2,11.3,Ink,1.1); Line(b,4.8,17,7.2,17,Ink,1.1);
  Line(b,9.8,11.3,13.2,11.3,Acc,1.4);            // the current cell's text
  Line(b,15.8,11.3,19.2,11.3,Ink,1.1);           // …the rest of the cell text
  Line(b,9.8,17,13.2,17,Ink,1.1); Line(b,15.8,17,18.4,17,Ink,1.1);
end;

{ TTyFilterComboBox: a combo field with a funnel (filter) + a drop chevron }
procedure GFilterComboBox(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  FillPolyG(b,[PointF(5.5,9.5),PointF(11.5,9.5),PointF(9.2,12),PointF(9.2,15.2),
               PointF(7.8,14.2),PointF(7.8,12)],Acc);
  PolyL(b,[PointF(15.5,10.8),PointF(17.5,13),PointF(19.5,10.8)],Ink,1.3);
end;

{ TTyShellComboBox: a "look in" combo -- a small folder + a drop chevron }
procedure GShellComboBox(b: TBGRABitmap);
begin
  RRect(b,3,7,21,17,2,Ink);
  FillRRect(b,5,9.8,7.6,10.8,0.2,Acc);      // folder tab
  FillRRect(b,5,10.5,11,14.6,0.6,Acc);      // folder body
  PolyL(b,[PointF(15.5,10.8),PointF(17.5,13),PointF(19.5,10.8)],Ink,1.3);
end;

{ TTyOpenDialog: an open folder (back box + a lifted front flap) }
procedure GOpenDialog(b: TBGRABitmap);
begin
  FillRRect(b,3,6,10,8,0.5,Acc);                        // tab
  RRect(b,3,7,21,19,1.5,Ink);                           // folder back box
  FillPolyG(b,[PointF(3,19),PointF(6.5,12.5),PointF(20.5,12.5),PointF(17,19)],Faint); // front flap
  PolyL(b,[PointF(3,19),PointF(6.5,12.5),PointF(20.5,12.5)],Ink,1);
end;

{ TTySaveDialog: a floppy disk (classic save) }
procedure GSaveDialog(b: TBGRABitmap);
begin
  RRect(b,4,4,20,20,2,Ink);                             // disk body
  FillRRect(b,8,4,16,9,0.4,Acc);                        // top shutter
  FillRRect(b,13,4.5,15,8.5,0.3,Ink);                   // notch
  RRect(b,7,12,17,19,1,Ink);                            // label
  Line(b,9,15,15,15,Faint,1);
end;

{ TTyOpenPictureDialog: a folder framing a small picture (sun + mountain) }
procedure GOpenPictureDialog(b: TBGRABitmap);
begin
  FillRRect(b,3,5,9,7,0.4,Acc);                         // tab
  RRect(b,3,6,21,20,1.5,Ink);                           // folder frame
  RRect(b,6,10,18,17.5,1,Ink);                          // picture
  FillCirc(b,9,12.5,1.2,Acc);                           // sun
  FillPolyG(b,[PointF(6.5,17),PointF(11,12.5),PointF(15,17)],Faint); // mountain
end;

{ TTySavePictureDialog: a picture with a down arrow (save an image) }
procedure GSavePictureDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,17,15,1.5,Ink);                           // picture frame
  FillCirc(b,7,7.5,1.3,Acc);                            // sun
  FillPolyG(b,[PointF(4,13),PointF(9,7.5),PointF(13.5,13)],Faint);  // mountain
  Line(b,19,9,19,17,Ink,1.4);                           // down arrow shaft
  PolyL(b,[PointF(16.5,14.5),PointF(19,17.2),PointF(21.5,14.5)],Ink,1.4);
end;

{ TTyPreviewBox: a preview pane -- a little picture over text lines }
procedure GPreviewBox(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);                            // pane frame
  FillCirc(b,7,8,1.1,Acc);                             // sun
  FillPolyG(b,[PointF(5,12),PointF(9,8),PointF(13,12)],Faint);  // mountain
  Line(b,4,12.5,20,12.5,Faint,1);                      // divider
  Line(b,6,15,18,15,Faint,1.1);                        // text lines
  Line(b,6,17.5,15,17.5,Faint,1.1);
end;

{ TTyOpenPreviewDialog: a folder + a magnifier (preview) }
procedure GOpenPreviewDialog(b: TBGRABitmap);
begin
  FillRRect(b,3,6,9,8,0.4,Acc);                        // tab
  RRect(b,3,7,14,18,1.5,Ink);                          // folder box
  Circ(b,16,11,3,Acc,1.4);                             // lens
  Line(b,18.2,13.2,20.5,15.5,Ink,1.6);                 // handle
end;

{ TTySavePreviewDialog: a floppy + a magnifier (preview) }
procedure GSavePreviewDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,14,17,1.5,Ink);                          // floppy body
  FillRRect(b,6,4,11,7.5,0.4,Acc);                     // shutter
  RRect(b,5.5,10,11.5,15,0.8,Ink);                     // label
  Circ(b,16.5,10,3,Acc,1.4);                           // lens
  Line(b,18.7,12.2,21,14.5,Ink,1.6);                   // handle
end;

{ TTyOpenTextFileDialog: an open folder holding a text page (lines) }
procedure GOpenTextFileDialog(b: TBGRABitmap);
begin
  FillRRect(b,3,6,9,8,0.4,Acc);                        // tab
  RRect(b,3,7,21,19,1.5,Ink);                          // folder box
  Line(b,7,11,17,11,Ink,1.2);                          // text lines
  Line(b,7,13.8,17,13.8,Faint,1.2);
  Line(b,7,16.4,13,16.4,Acc,1.4);
end;

{ TTySaveTextFileDialog: a text page with a down arrow (save a text file) }
procedure GSaveTextFileDialog(b: TBGRABitmap);
begin
  RRect(b,3,4,15,20,1.5,Ink);                          // page
  Line(b,6,8,12,8,Ink,1.2);                            // text lines
  Line(b,6,11,12,11,Faint,1.2);
  Line(b,6,14,10,14,Acc,1.4);
  Line(b,19,8,19,17,Ink,1.4);                          // down arrow shaft
  PolyL(b,[PointF(16.5,14.5),PointF(19,17.2),PointF(21.5,14.5)],Ink,1.4);
end;

{ TTyTaskDialog: a dialog with a big accent instruction line and two command links }
procedure GTaskDialog(b: TBGRABitmap);
begin
  RRect(b,3,3,21,21,2,Ink);                            // dialog
  FillCirc(b,7,7.5,1.8,Acc);                           // icon
  Line(b,10.5,7.5,18,7.5,Acc,1.6);                     // main instruction
  PolyL(b,[PointF(6,12),PointF(7.5,13.3),PointF(6,14.6)],Ink,1.1);   // command link 1
  Line(b,9.5,13.3,18,13.3,Ink,1.2);
  PolyL(b,[PointF(6,16.4),PointF(7.5,17.7),PointF(6,19)],Ink,1.1);   // command link 2
  Line(b,9.5,17.7,15,17.7,Faint,1.2);
end;

{ TTyImageView: a framed picture (sun + mountain) with a magnifier -- view/zoom }
procedure GImageView(b: TBGRABitmap);
begin
  RRect(b,3,4,17,16,1.5,Ink);                          // picture frame
  FillCirc(b,7,8,1.4,Acc);                             // sun
  FillPolyG(b,[PointF(4,14),PointF(9,8),PointF(14,14)],Faint);  // mountain
  Circ(b,16,15,3.4,Acc,1.5);                           // lens
  Line(b,18.4,17.4,21,20,Ink,1.7);                     // handle
end;

{ TTyChart: a bar chart -- axes + three bars of different heights }
procedure GChart(b: TBGRABitmap);
begin
  Line(b,4,4,4,20,Ink,1.4);                    // Y axis
  Line(b,4,20,21,20,Ink,1.4);                  // X axis
  FillRRect(b,6.5,12,9.5,20,0.4,Acc);          // bars
  FillRRect(b,10.5,8,13.5,20,0.4,Faint);
  FillRRect(b,14.5,5,17.5,20,0.4,Acc);
end;

{ TTyHtmlLabel: text lines with a bold first line + an accent link underline ("<>" mark) }
procedure GHtmlLabel(b: TBGRABitmap);
begin
  Line(b,4,6,20,6,Ink,2);                      // bold title line
  Line(b,4,11,18,11,Faint,1.2);                // body lines
  Line(b,4,14.5,16,14.5,Faint,1.2);
  Line(b,4,18,12,18,Acc,1.4);                  // an accent (link) line
  Line(b,4,19.4,12,19.4,Acc,0.7);              // its underline
end;

type
  TGlyphProc = procedure(b: TBGRABitmap);
  TGlyph = record Name: string; Draw: TGlyphProc; end;

{ TTyCard: the card surface with its title band separated off by a hairline — an accent
  title stub above the rule, body text below. (No dots: that is TTyTitleBar's glyph.) }
procedure GCard(b: TBGRABitmap); begin RRect(b,3,3,21,21,2.5,Ink); Line(b,3,9,21,9,Ink); Line(b,6,6,13,6,Acc,2); Line(b,6,13,18,13,Ink,1.5); Line(b,6,16.5,15,16.5,Ink,1.5); end;
{ TTyTag: the control itself — a round-ended pill holding an accent caption and a close x }
procedure GTag(b: TBGRABitmap); begin RRect(b,2,8,22,16,4,Ink); Line(b,5.5,12,13,12,Acc,2); Line(b,16,10.5,19,13.5,Ink,1.5); Line(b,19,10.5,16,13.5,Ink,1.5); end;
{ TTyBadge: the marker's whole point — an accent count bubble stuck on a host's corner }
procedure GBadge(b: TBGRABitmap); begin RRect(b,3,7,17,21,2,Ink); FillCirc(b,17.5,7.5,4.5,Acc); end;

{ TTyAlert: the inline bar — a status dot on the left, the message beside it }
procedure GAlert(b: TBGRABitmap); begin RRect(b,2,7,22,17,2,Ink); FillCirc(b,6.5,12,2.2,Acc); Line(b,11,10.5,18.5,10.5,Ink,1.4); Line(b,11,13.8,16,13.8,Ink,1.4); end;
{ TTyNotification: a toast card floating in a screen's corner — the corner IS the concept }
procedure GNotification(b: TBGRABitmap); begin RRect(b,2,3,22,21,1.5,Faint); FillRRect(b,12,5.5,20,12,1.5,Acc); Line(b,4.5,17,10,17,Faint,1.3); Line(b,4.5,19.5,8,19.5,Faint,1.3); end;
{ TTyEmpty: an open, empty carton — the universal "nothing here" }
procedure GEmpty(b: TBGRABitmap); begin PolyL(b,[PointF(4,12),PointF(12,7.5),PointF(20,12)],Ink); RRect(b,4,12,20,19.5,1,Ink); Line(b,9,15.5,15,15.5,Acc,1.6); end;
{ TTySegmented: one track, the first segment lifted — a thumb in a groove }
procedure GSegmented(b: TBGRABitmap); begin RRect(b,2,8,22,16,2,Ink); FillRRect(b,3,9,9.2,15,1.4,Acc); Line(b,15.4,8.6,15.4,15.4,Ink,1.2); end;
{ TTyPagination: a row of page cells, the current one filled }
procedure GPagination(b: TBGRABitmap); begin FillRRect(b,2,9,7,15,1.2,Acc); RRect(b,8.4,9,13.4,15,1.2,Ink); RRect(b,14.8,9,19.8,15,1.2,Ink); FillCirc(b,21.6,14.4,0.7,Ink); end;
{ TTySteps: markers on a rail — the first done (filled), the rest waiting }
procedure GSteps(b: TBGRABitmap); begin FillCirc(b,4,12,2.4,Acc); Line(b,6.4,12,9.6,12,Ink,1.4); Circ(b,12,12,2.4,Ink); Line(b,14.4,12,17.6,12,Ink,1.4); Circ(b,20,12,2.4,Ink); end;
{ TTyBreadcrumb: crumbs separated by chevrons; the last is the current location }
procedure GBreadcrumb(b: TBGRABitmap); begin Line(b,2,12,6,12,Acc,2); PolyL(b,[PointF(8,9.6),PointF(10.4,12),PointF(8,14.4)],Ink,1.3); Line(b,12.4,12,16.4,12,Ink,2); PolyL(b,[PointF(18.4,9.6),PointF(20.8,12),PointF(18.4,14.4)],Ink,1.3); end;
{ TTyTransfer: two panes and the move rail between them }
procedure GTransfer(b: TBGRABitmap); begin RRect(b,2,5,9,19,1.5,Ink); RRect(b,15,5,22,19,1.5,Ink); Line(b,10.2,10,13.4,10,Acc,1.3); PolyL(b,[PointF(12.2,8.8),PointF(13.6,10),PointF(12.2,11.2)],Acc,1.3); Line(b,13.8,14,10.6,14,Ink,1.3); PolyL(b,[PointF(11.8,12.8),PointF(10.4,14),PointF(11.8,15.2)],Ink,1.3); end;
{ TTyTreeSelect: a combo field dropping a tree }
procedure GTreeSelect(b: TBGRABitmap); begin RRect(b,3,3,21,10,2,Ink); PolyL(b,[PointF(15.4,5.6),PointF(17.4,7.6),PointF(19.4,5.6)],Ink,1.3); Line(b,6,13,6,20,Faint,1.2); Line(b,6,15,10,15,Faint,1.2); Line(b,6,19,10,19,Faint,1.2); FillRRect(b,11.5,13.8,18,16.2,0.8,Acc); Line(b,11.5,19,17,19,Ink,1.3); end;
{ TTyCascader: a field dropping two linked columns — picking left reveals right }
procedure GCascader(b: TBGRABitmap); begin RRect(b,3,3,21,10,2,Ink); PolyL(b,[PointF(15.4,5.6),PointF(17.4,7.6),PointF(19.4,5.6)],Ink,1.3); RRect(b,3,12.5,11.5,21,1.2,Ink); FillRRect(b,3.9,13.4,10.6,15.8,0.8,Acc); RRect(b,12.5,12.5,21,21,1.2,Ink); Line(b,13.6,15,19.9,15,Faint,1.2); end;
{ TTyPopover: a bubble with a pointer that HOLDS controls — that is the whole gap it fills }
procedure GPopover(b: TBGRABitmap); begin RRect(b,2,4,22,17,2,Ink); PolyL(b,[PointF(9,17),PointF(11.5,20.5),PointF(14,17)],Ink); FillRRect(b,5,7.5,10.5,13.5,1,Acc); Line(b,12.5,9,19,9,Ink,1.3); Line(b,12.5,12,17.5,12,Ink,1.3); end;

{ Data-aware controls (tycontrols_db): the base control's glyph with a small database
  cylinder in the bottom-right corner. The corner is cleared first so the badge reads on
  any glyph under it. }
procedure DbBadge(b: TBGRABitmap);
begin
  b.FillRect(Round(14*GScale), Round(14*GScale), b.Width, b.Height, BGRAPixelTransparent, dmSet);
  b.FillRectAntialias(15.2*GScale, 16.4*GScale, 22.8*GScale, 21.6*GScale, Acc);
  b.FillEllipseAntialias(19*GScale, 21.6*GScale, 3.8*GScale, 1.5*GScale, Acc);
  b.FillEllipseAntialias(19*GScale, 16.4*GScale, 3.8*GScale, 1.5*GScale, BGRA($93, $BB, $FB, 255));
  b.DrawLineAntialias(15.6*GScale, 19*GScale, 22.4*GScale, 19*GScale, BGRAWhite, 0.8*GScale);
end;

{ TTyDBNavigator: a bar of four record moves -- |< < > >| -- the middle two in the accent }
procedure GDBNavigator(b: TBGRABitmap);
begin
  RRect(b,1.5,7,22.5,17,2,Ink);
  Line(b,4.5,9.6,4.5,14.4,Ink,1.3);
  FillPolyG(b,[PointF(8.6,9.6),PointF(5.4,12),PointF(8.6,14.4)],Ink);
  FillPolyG(b,[PointF(12.8,9.6),PointF(9.6,12),PointF(12.8,14.4)],Acc);
  FillPolyG(b,[PointF(14.4,9.6),PointF(17.6,12),PointF(14.4,14.4)],Acc);
  FillPolyG(b,[PointF(15.4,9.6),PointF(18.6,12),PointF(15.4,14.4)],Acc);
  Line(b,19.5,9.6,19.5,14.4,Ink,1.3);
end;

procedure GDBText(b: TBGRABitmap); begin GLabel(b); DbBadge(b); end;
procedure GDBEdit(b: TBGRABitmap); begin GEdit(b); DbBadge(b); end;
procedure GDBMaskEdit(b: TBGRABitmap); begin GMaskEdit(b); DbBadge(b); end;
procedure GDBNumericEdit(b: TBGRABitmap); begin GNumericEdit(b); DbBadge(b); end;
procedure GDBCurrencyEdit(b: TBGRABitmap); begin GCurrencyEdit(b); DbBadge(b); end;
procedure GDBSpinEdit(b: TBGRABitmap); begin GSpinEdit(b); DbBadge(b); end;
procedure GDBFloatSpinEdit(b: TBGRABitmap); begin GFloatSpinEdit(b); DbBadge(b); end;
procedure GDBMemo(b: TBGRABitmap); begin GMemo(b); DbBadge(b); end;
procedure GDBCheckBox(b: TBGRABitmap); begin GCheckBox(b); DbBadge(b); end;
procedure GDBToggleSwitch(b: TBGRABitmap); begin GToggle(b); DbBadge(b); end;
procedure GDBRadioGroup(b: TBGRABitmap); begin GRadioGroup(b); DbBadge(b); end;
procedure GDBSegmented(b: TBGRABitmap); begin GSegmented(b); DbBadge(b); end;
procedure GDBRating(b: TBGRABitmap); begin GRating(b); DbBadge(b); end;
procedure GDBComboBox(b: TBGRABitmap); begin GCombo(b); DbBadge(b); end;
procedure GDBLookupComboBox(b: TBGRABitmap); begin GComboBoxEx(b); DbBadge(b); end;
procedure GDBListBox(b: TBGRABitmap); begin GListBox(b); DbBadge(b); end;
procedure GDBLookupListBox(b: TBGRABitmap); begin GAdvancedListBox(b); DbBadge(b); end;
procedure GDBImage(b: TBGRABitmap); begin GImage(b); DbBadge(b); end;
procedure GDBDateTimePicker(b: TBGRABitmap); begin GDateTimePicker(b); DbBadge(b); end;
procedure GDBCalendar(b: TBGRABitmap); begin GCalendar(b); DbBadge(b); end;
procedure GDBGrid(b: TBGRABitmap); begin GStringGrid(b); DbBadge(b); end;
procedure GDBRichEdit(b: TBGRABitmap); begin GRichEdit(b); DbBadge(b); end;
procedure GDBCtrlGrid(b: TBGRABitmap);
begin
  GListBox(b);
  DbBadge(b);
end;

{ TTyToolWindowBar: a window frame with an icon strip down its left edge (three small squares,
  the top one in the accent colour = the current page) and the content area to its right }
procedure GToolWindowBar(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  Line(b,8.5,4,8.5,20,Ink);
  FillRRect(b,4.5,6.5,7.5,9.5,0.8,Acc);
  FillRRect(b,4.5,11,7.5,14,0.8,Ink);
  FillRRect(b,4.5,15.5,7.5,18.5,0.8,Ink);
  Line(b,11,8,18,8,Ink,1.2);
  Line(b,11,11.5,16,11.5,Ink,1.2);
end;

{ TTyToolWindowManager: two side bars (left and right) with a two-way arrow between them —
  a tool window can be moved from one side to the other }
procedure GToolWindowManager(b: TBGRABitmap);
begin
  RRect(b,2.5,4,7.5,20,1.5,Ink);
  RRect(b,16.5,4,21.5,20,1.5,Ink);
  Line(b,9.5,12,14.5,12,Acc,1.8);
  PolyL(b,[PointF(11,10),PointF(9.2,12),PointF(11,14)],Acc,1.8);
  PolyL(b,[PointF(13,10),PointF(14.8,12),PointF(13,14)],Acc,1.8);
end;

{ TTySplitView: a window frame whose left pane (shaded, cut off by a divider) folds away --
  an accent chevron pointing at the edge it closes to }
procedure GSplitView(b: TBGRABitmap);
begin
  RRect(b,3,4,21,20,2,Ink);
  FillRRect(b,3.8,4.8,10,19.2,1.2,Faint);
  Line(b,10,4,10,20,Ink);
  PolyL(b,[PointF(7.6,9.4),PointF(5.6,12),PointF(7.6,14.6)],Acc,1.7);
  Line(b,13,9,18,9,Ink,1.2);
  Line(b,13,12,17,12,Ink,1.2);
end;

{ TTyNavigationView: a menu (hamburger) button over three pages, the middle one selected --
  an accent bar at its start and a soft fill }
procedure GNavigationView(b: TBGRABitmap);
begin
  Line(b,4,4.5,9,4.5,Ink,1.3); Line(b,4,6.8,9,6.8,Ink,1.3); Line(b,4,9.1,9,9.1,Ink,1.3);
  FillRRect(b,4.5,11.2,7,13.8,0.6,Ink); Line(b,9,12.5,18,12.5,Ink,1.2);
  FillRRect(b,3.4,15,21,19.4,1.2,Faint); Line(b,3.4,15.6,3.4,18.8,Acc,1.8);
  FillRRect(b,5,15.9,7.5,18.5,0.6,Acc); Line(b,9.5,17.2,18,17.2,Ink,1.2);
end;

const
  Glyphs: array[0..221] of TGlyph = (
    (Name:'TTyButton';          Draw:@GButton),
    (Name:'TTyLabel';           Draw:@GLabel),
    (Name:'TTyEdit';            Draw:@GEdit),
    (Name:'TTyLabeledEdit';     Draw:@GLabeledEdit),
    (Name:'TTyNumericEdit';     Draw:@GNumericEdit),
    (Name:'TTyCurrencyEdit';    Draw:@GCurrencyEdit),
    (Name:'TTyMaskEdit';        Draw:@GMaskEdit),
    (Name:'TTyURLEdit';         Draw:@GURLEdit),
    (Name:'TTyEditButton';      Draw:@GEditButton),
    (Name:'TTyFileNameEdit';    Draw:@GFileNameEdit),
    (Name:'TTyDirectoryEdit';   Draw:@GDirectoryEdit),
    (Name:'TTyComboEdit';       Draw:@GComboEdit),
    (Name:'TTySearchBox';       Draw:@GSearchBox),
    (Name:'TTyHotKey';          Draw:@GHotKey),
    (Name:'TTyTrackEdit';       Draw:@GTrackEdit),
    (Name:'TTyColorBox';        Draw:@GColorBox),
    (Name:'TTyColorComboBox';   Draw:@GColorComboBox),
    (Name:'TTyMRUComboBox';     Draw:@GMRUComboBox),
    (Name:'TTyComboBoxEx';      Draw:@GComboBoxEx),
    (Name:'TTyOfficeListBox';   Draw:@GOfficeListBox),
    (Name:'TTyOfficeComboBox';  Draw:@GOfficeComboBox),
    (Name:'TTyColorGrid';       Draw:@GColorGrid),
    (Name:'TTyColorPalette';    Draw:@GColorPalette),
    (Name:'TTyLColorPicker';    Draw:@GLColorPicker),
    (Name:'TTyHSColorPicker';   Draw:@GHSColorPicker),
    (Name:'TTyAdvancedListBox'; Draw:@GAdvancedListBox),
    (Name:'TTyAdvancedComboBox';Draw:@GAdvancedComboBox),
    (Name:'TTyCheckComboBox';   Draw:@GCheckComboBox),
    (Name:'TTyValueListEditor'; Draw:@GValueListEditor),
    (Name:'TTyPropertyGrid'; Draw:@GPropertyGrid),
    (Name:'TTyCalculator';      Draw:@GCalculator),
    (Name:'TTyCalcEdit';        Draw:@GCalcEdit),
    (Name:'TTyCalcCurrencyEdit';Draw:@GCalcCurrencyEdit),
    (Name:'TTyColorListBox';    Draw:@GColorListBox),
    (Name:'TTyFontComboBox';    Draw:@GFontComboBox),
    (Name:'TTyFontListBox';     Draw:@GFontListBox),
    (Name:'TTyFontSizeComboBox'; Draw:@GFontSizeComboBox),
    (Name:'TTyCheckListBox';    Draw:@GCheckListBox),
    (Name:'TTyCheckBox';        Draw:@GCheckBox),
    (Name:'TTyRadioButton';     Draw:@GRadio),
    (Name:'TTyComboBox';        Draw:@GCombo),
    (Name:'TTyToggleSwitch';    Draw:@GToggle),
    (Name:'TTyTrackBar';        Draw:@GTrack),
    (Name:'TTyRangeTrackBar';   Draw:@GRangeTrack),
    (Name:'TTyMultiTrackBar';   Draw:@GMultiTrack),
    (Name:'TTyGradientTrackBar'; Draw:@GGradientTrack),
    (Name:'TTyProgressBar';     Draw:@GProgress),
    (Name:'TTyGauge';           Draw:@GGauge),
    (Name:'TTyCircularProgress'; Draw:@GCircularProgress),
    (Name:'TTyActivityIndicator'; Draw:@GActivityIndicator),
    (Name:'TTyActivityBar';      Draw:@GActivityBar),
    (Name:'TTyMeter';            Draw:@GMeter),
    (Name:'TTyLevelMeter';       Draw:@GLevelMeter),
    (Name:'TTyDial';             Draw:@GDial),
    (Name:'TTyAnalogClock';      Draw:@GAnalogClock),
    (Name:'TTySparkline';        Draw:@GSparkline),
    (Name:'TTyRating';           Draw:@GRating),
    (Name:'TTyGearDial';         Draw:@GGearDial),
    (Name:'TTyGearActivityIndicator'; Draw:@GGearActivityIndicator),
    (Name:'TTyUpDown';           Draw:@GUpDown),
    (Name:'TTyLinkLabel';        Draw:@GLinkLabel),
    (Name:'TTyShadowLabel';      Draw:@GShadowLabel),
    (Name:'TTyGlowLabel';        Draw:@GGlowLabel),
    (Name:'TTyHint';             Draw:@GHint),
    (Name:'TTyBalloonHint';      Draw:@GBalloonHint),
    (Name:'TTyIconFont';         Draw:@GIconFont),
    (Name:'TTyLucideIconFont';   Draw:@GLucideIconFont),
    (Name:'TTyCharImage';        Draw:@GCharImage),
    (Name:'TTyGlyphImageList';   Draw:@GGlyphImageList),
    (Name:'TTyImage';            Draw:@GImage),
    (Name:'TTyImageCollection';  Draw:@GImageCollection),
    (Name:'TTyVirtualImageList'; Draw:@GVirtualImageList),
    (Name:'TTyLucideImageList';  Draw:@GLucideImageList),
    (Name:'TTyGlyphButton';      Draw:@GGlyphButton),
    (Name:'TTyGlyphContainerButton'; Draw:@GGlyphContainerButton),
    (Name:'TTySpeedButton';      Draw:@GSpeedButton),
    (Name:'TTyDropDownButton';   Draw:@GDropDownButton),
    (Name:'TTyMenuButton';       Draw:@GMenuButton),
    (Name:'TTyColorButton';      Draw:@GColorButton),
    (Name:'TTyButtonGroup';      Draw:@GButtonGroup),
    (Name:'TTyRibbon';           Draw:@GRibbon),
    (Name:'TTyRibbonPage';       Draw:@GRibbonPage),
    (Name:'TTyRibbonGroup';      Draw:@GRibbonGroup),
    (Name:'TTyRibbonAppMenu';    Draw:@GRibbonAppMenu),
    (Name:'TTyRibbonQuickAccess'; Draw:@GRibbonQuickAccess),
    (Name:'TTyRibbonGallery';     Draw:@GRibbonGallery),
    (Name:'TTyRibbonBackstage';   Draw:@GRibbonBackstage),
    (Name:'TTyControlList';     Draw:@GControlList),
    (Name:'TTyControlListButton'; Draw:@GControlListButton),
    (Name:'TTyListBox';         Draw:@GListBox),
    (Name:'TTyPageControl';     Draw:@GTabControl),
    (Name:'TTyTabSheet';        Draw:@GTabSheet),
    (Name:'TTyGroupBox';        Draw:@GGroupBox),
    (Name:'TTyPanel';           Draw:@GPanel),
    (Name:'TTyScrollBar';       Draw:@GScrollBar),
    (Name:'TTySpinEdit';        Draw:@GSpinEdit),
    (Name:'TTyFloatSpinEdit';   Draw:@GFloatSpinEdit),
    (Name:'TTyMemo';            Draw:@GMemo),
    (Name:'TTyRichEdit';        Draw:@GRichEdit),
    (Name:'TTyRichEditRuler';   Draw:@GRichEditRuler),
    (Name:'TTyTerminalView';    Draw:@GTerminal),
    (Name:'TTyTitleBar';        Draw:@GTitleBar),
    (Name:'TTyMenuBar';         Draw:@GMenuBar),
    (Name:'TTyStyleController';  Draw:@GStyleController),
    (Name:'TTyPopupMenu';       Draw:@GPopupMenu),
    (Name:'TTyImagesMenu';      Draw:@GImagesMenu),
    (Name:'TTyMenuEx';          Draw:@GMenuEx),
    (Name:'TTyNativeStyler';   Draw:@GNativeStyler),
    (Name:'TTySplitter';        Draw:@GSplitter),
    (Name:'TTyStatusBar';       Draw:@GStatusBar),
    (Name:'TTyToolBar';         Draw:@GToolBar),
    (Name:'TTyToolButton';      Draw:@GToolButton),
    (Name:'TTyColorToolButton'; Draw:@GColorToolButton),
    (Name:'TTyToolSeparator';   Draw:@GToolSeparator),
    (Name:'TTyCalendar';        Draw:@GCalendar),
    (Name:'TTyDateTimePicker';  Draw:@GDateTimePicker),
    (Name:'TTyTreeView';        Draw:@GTreeView),
    (Name:'TTyMessage';           Draw:@GTyMessage),
    (Name:'TTyInputDialog';       Draw:@GTyInputDialog),
    (Name:'TTyPasswordDialog';    Draw:@GTyPasswordDialog),
    (Name:'TTyTextDialog';        Draw:@GTyTextDialog),
    (Name:'TTySelectValueDialog'; Draw:@GTySelectValueDialog),
    (Name:'TTySelectPathDialog';  Draw:@GTySelectPathDialog),
    (Name:'TTyColorDialog';       Draw:@GTyColorDialog),
    (Name:'TTyFontDialog';        Draw:@GTyFontDialog),
    (Name:'TTyFindDialog';        Draw:@GTyFindDialog),
    (Name:'TTyReplaceDialog';     Draw:@GTyReplaceDialog),
    (Name:'TTyProgressDialog';    Draw:@GTyProgressDialog),
    (Name:'TTyAboutDialog';       Draw:@GTyAboutDialog),
    (Name:'TTyIconBrowserDialog'; Draw:@GTyIconBrowserDialog),
    (Name:'TTyPrintDialog';        Draw:@GTyPrintDialog),
    (Name:'TTyPrinterSetupDialog'; Draw:@GTyPrinterSetupDialog),
    (Name:'TTyPageSetupDialog';    Draw:@GTyPageSetupDialog),
    (Name:'TTyTabSet';            Draw:@GTabSet),
    (Name:'TTyBevel';             Draw:@GBevel),
    (Name:'TTyDivider';           Draw:@GDivider),
    (Name:'TTyPaintPanel';        Draw:@GPaintPanel),
    (Name:'TTySizeBox';           Draw:@GSizeBox),
    (Name:'TTyRadioGroup';        Draw:@GRadioGroup),
    (Name:'TTyCheckGroup';        Draw:@GCheckGroup),
    (Name:'TTyToolGroupPanel';    Draw:@GToolGroupPanel),
    (Name:'TTyScrollBox';         Draw:@GScrollBox),
    (Name:'TTyScrollPanel';       Draw:@GScrollPanel),
    (Name:'TTyExPanel';           Draw:@GExPanel),
    (Name:'TTyExPanelActions';    Draw:@GExPanelActions),
    (Name:'TTyAccordion';         Draw:@GAccordion),
    (Name:'TTyPageScroller';      Draw:@GPageScroller),
    (Name:'TTyGridPanel';         Draw:@GGridPanel),
    (Name:'TTyRelativePanel';     Draw:@GRelativePanel),
    (Name:'TTyFlowPanel';         Draw:@GFlowPanel),
    (Name:'TTyStackPanel';        Draw:@GStackPanel),
    (Name:'TTyToolBarEx';         Draw:@GToolBarEx),
    (Name:'TTyControlBar';        Draw:@GControlBar),
    (Name:'TTyCoolBar';           Draw:@GCoolBar),
    (Name:'TTyHeaderControl';     Draw:@GHeaderControl),
    (Name:'TTyListGroupPanel';    Draw:@GListGroupPanel),
    (Name:'TTyShape';             Draw:@GShape),
    (Name:'TTyStarShape';         Draw:@GStarShape),
    (Name:'TTyArrow';             Draw:@GArrow),
    (Name:'TTyListView';          Draw:@GListView),
    (Name:'TTyShellListView';     Draw:@GShellListView),
    (Name:'TTyShellTreeView';     Draw:@GShellTreeView),
    (Name:'TTyShellChangeNotifier'; Draw:@GShellChangeNotifier),
    (Name:'TTyDrawGrid';          Draw:@GDrawGrid),
    (Name:'TTyStringGrid';        Draw:@GStringGrid),
    (Name:'TTyFilterComboBox';    Draw:@GFilterComboBox),
    (Name:'TTyShellComboBox';     Draw:@GShellComboBox),
    (Name:'TTyOpenDialog';        Draw:@GOpenDialog),
    (Name:'TTySaveDialog';        Draw:@GSaveDialog),
    (Name:'TTyOpenPictureDialog'; Draw:@GOpenPictureDialog),
    (Name:'TTySavePictureDialog'; Draw:@GSavePictureDialog),
    (Name:'TTyPreviewBox';        Draw:@GPreviewBox),
    (Name:'TTyOpenPreviewDialog'; Draw:@GOpenPreviewDialog),
    (Name:'TTySavePreviewDialog'; Draw:@GSavePreviewDialog),
    (Name:'TTyOpenTextFileDialog'; Draw:@GOpenTextFileDialog),
    (Name:'TTySaveTextFileDialog'; Draw:@GSaveTextFileDialog),
    (Name:'TTyTaskDialog';        Draw:@GTaskDialog),
    (Name:'TTyImageView';         Draw:@GImageView),
    (Name:'TTyChart';             Draw:@GChart),
    (Name:'TTyHtmlLabel';         Draw:@GHtmlLabel),
    (Name:'TTyCard';              Draw:@GCard),
    (Name:'TTyTag';               Draw:@GTag),
    (Name:'TTyBadge';             Draw:@GBadge),
    (Name:'TTyAlert';             Draw:@GAlert),
    (Name:'TTyNotification';      Draw:@GNotification),
    (Name:'TTyEmpty';             Draw:@GEmpty),
    (Name:'TTySegmented';         Draw:@GSegmented),
    (Name:'TTyPagination';        Draw:@GPagination),
    (Name:'TTySteps';             Draw:@GSteps),
    (Name:'TTyBreadcrumb';        Draw:@GBreadcrumb),
    (Name:'TTyTransfer';          Draw:@GTransfer),
    (Name:'TTyTreeSelect';        Draw:@GTreeSelect),
    (Name:'TTyCascader';          Draw:@GCascader),
    (Name:'TTyPopover';           Draw:@GPopover),
    (Name:'TTyToolWindowBar';     Draw:@GToolWindowBar),
    (Name:'TTyToolWindowManager'; Draw:@GToolWindowManager),
    (Name:'TTySplitView';         Draw:@GSplitView),
    (Name:'TTyNavigationView';    Draw:@GNavigationView),
    (Name:'TTyDBNavigator'; Draw:@GDBNavigator),
    (Name:'TTyDBText'; Draw:@GDBText),
    (Name:'TTyDBEdit'; Draw:@GDBEdit),
    (Name:'TTyDBMaskEdit'; Draw:@GDBMaskEdit),
    (Name:'TTyDBNumericEdit'; Draw:@GDBNumericEdit),
    (Name:'TTyDBCurrencyEdit'; Draw:@GDBCurrencyEdit),
    (Name:'TTyDBSpinEdit'; Draw:@GDBSpinEdit),
    (Name:'TTyDBFloatSpinEdit'; Draw:@GDBFloatSpinEdit),
    (Name:'TTyDBMemo'; Draw:@GDBMemo),
    (Name:'TTyDBCheckBox'; Draw:@GDBCheckBox),
    (Name:'TTyDBToggleSwitch'; Draw:@GDBToggleSwitch),
    (Name:'TTyDBRadioGroup'; Draw:@GDBRadioGroup),
    (Name:'TTyDBSegmented'; Draw:@GDBSegmented),
    (Name:'TTyDBRating'; Draw:@GDBRating),
    (Name:'TTyDBComboBox'; Draw:@GDBComboBox),
    (Name:'TTyDBLookupComboBox'; Draw:@GDBLookupComboBox),
    (Name:'TTyDBListBox'; Draw:@GDBListBox),
    (Name:'TTyDBLookupListBox'; Draw:@GDBLookupListBox),
    (Name:'TTyDBImage'; Draw:@GDBImage),
    (Name:'TTyDBDateTimePicker'; Draw:@GDBDateTimePicker),
    (Name:'TTyDBCalendar'; Draw:@GDBCalendar),
    (Name:'TTyDBGrid'; Draw:@GDBGrid),
    (Name:'TTyDBRichEdit'; Draw:@GDBRichEdit),
    (Name:'TTyDBCtrlGrid'; Draw:@GDBCtrlGrid)
  );

const
  { Lazarus HiDPI palette convention: base name = 100% (24px); '_150' = 150% (36px);
    '_200' = 200% (48px). The IDE picks the variant matching the display scaling, so
    no upscaling/blur. (Verified against stock components/PascalScript/pascalscript.lrs.) }
  SizePx:     array[0..2] of Integer = (24, 36, 48);
  SizeSuffix: array[0..2] of string  = ('', '_150', '_200');

var
  OutDir: string;
  i, s, total: Integer;
  bmp: TBGRABitmap;
begin
  Ink   := BGRA($3C, $3C, $3C, 255);
  Acc   := BGRA($3B, $82, $F6, 255);
  Faint := BGRA($3C, $3C, $3C, 140);

  if ParamCount >= 1 then OutDir := ParamStr(1) else OutDir := GetCurrentDir;
  OutDir := IncludeTrailingPathDelimiter(OutDir);
  ForceDirectories(OutDir);

  total := 0;
  for s := 0 to High(SizePx) do
  begin
    GScale := SizePx[s] / 24.0;
    for i := 0 to High(Glyphs) do
    begin
      bmp := TBGRABitmap.Create(SizePx[s], SizePx[s]);   // fully transparent
      try
        Glyphs[i].Draw(bmp);
        if (bmp.Width <> SizePx[s]) or (bmp.Height <> SizePx[s]) then
        begin
          writeln('ERROR: ', Glyphs[i].Name, ' wrong size');
          Halt(2);
        end;
        bmp.SaveToFile(OutDir + Glyphs[i].Name + SizeSuffix[s] + '.png');
        Inc(total);
      finally
        bmp.Free;
      end;
    end;
  end;
  writeln('Wrote ', total, ' icons (', Length(Glyphs), ' x ', Length(SizePx), ' sizes) to ', OutDir);
end.
