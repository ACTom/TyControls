unit test.combobox.editfield;
{$mode objfpc}{$H+}

{ #244: an editable combo box shows nothing of its item text outside its edit box.
  #369: and its edit box runs to the drop arrow's zone, as a pick-only combo box's text does.

  In the editable styles a TTyEdit lies over the text zone and shows the text. The drop zone
  holds its own room either side of the arrow (--field-drop-pad), so it is the field's right
  inset: the edit box ends where it begins. Without a drop arrow (csSimple) the edit box stops
  one right padding short of the field's edge.

  #244: the combo box painted its own copy of the selected item under the edit box, into a
  text zone that did NOT stop where the edit box did -- and where that copy reached into the
  gap it was in view beside the edit box's text: its last letter when the text just fitted
  ("Microsoft YaHei UIII"), the dots of its ellipsis when it did not.

  #369: the edit box stopped one right padding short of the drop zone as well, so the padding
  was counted twice, and a narrow field had next to nothing left: the inputs example's font
  size box (48 px) gave its edit box 2 px, and "14" was scrolled out of it. TTyComboEdit's text
  did the same beside its drop zone, on whichever side Layout puts it.

  The pictures here are the COMBO BOX's own paint (RenderTo), i.e. what lies under and beside
  the edit box. The theme draws text red on white and no border, so any red in the columns
  between the edit box and the edge is a defect. Every width from narrow to wide is looked at,
  because which part of the text lands where depends on the width. }

interface

uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Edit,
  tyControls.ComboBox, tyControls.FontComboBox, tyControls.ComboEdit;

type
  TTyComboBoxClass = class of TTyCustomComboBox;

  TComboEditFieldTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    function NewCombo(AClass: TTyComboBoxClass; AStyle: TTyComboBoxStyle;
      ARtl: Boolean = False): TTyCustomComboBox;
    { Columns [AFrom, ATo) of the combo's own paint that carry text ink, summed. }
    function InkIn(C: TTyCustomComboBox; AFrom, ATo: Integer): Integer;
    { The columns between the edit box and the drop arrow (or the far edge, with no arrow). }
    procedure Gap(C: TTyCustomComboBox; out AFrom, ATo: Integer);
    { The most ink found in the gap over every width from 90 to 260 px, and at which width;
      the gap must be AExpectGap px wide at each. }
    function WorstGapInk(C: TTyCustomComboBox; AExpectGap: Integer; out AWidth: Integer): Integer;
    { At every width from 90 to 260 px, the edit box ends where the drop zone begins. }
    procedure AssertEditBoxMeetsTheDropZone(C: TTyCustomComboBox);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AnEditableCombosEditBoxRunsToTheDropZone;
    procedure AFontCombosToo;
    procedure NorASimpleCombo;
    procedure RightToLeftTheEditBoxRunsToTheZoneOnTheLeft;
    procedure APickOnlyComboKeepsItsWholeTextZone;
    procedure ANarrowEditableComboShowsItsText;
    procedure AComboEditsTextRunsToItsDropZone;
    procedure AComboEditWithItsArrowOnTheLeftStartsItsTextAtTheZone;
  end;

implementation

const
  { The right padding is the width of the gap, and it is NOT the left one here: a fix that
    took the wrong side's padding would leave half the gap inked. }
  cPadRight = 12;
  cTheme =
    'TyComboBox { background: #FFFFFF; color: #FF0000; padding: 4px 12px 4px 6px; '
    + 'border-width: 0px; }';
  cText = 'Microsoft YaHei UI';

type
  TComboCrack = class(TTyCustomComboBox);
  TEditCrack = class(TTyCustomEdit);
  TComboEditCrack = class(TTyCustomComboEdit);

function EditBoxOf(C: TTyCustomComboBox): TTyEdit;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to C.ControlCount - 1 do
    if C.Controls[i] is TTyEdit then Exit(TTyEdit(C.Controls[i]));
end;

procedure TComboEditFieldTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cTheme);
  FForm := TForm.CreateNew(nil);
end;

procedure TComboEditFieldTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

function TComboEditFieldTest.NewCombo(AClass: TTyComboBoxClass; AStyle: TTyComboBoxStyle;
  ARtl: Boolean): TTyCustomComboBox;
begin
  Result := AClass.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  if ARtl then Result.BiDiMode := bdRightToLeft;
  Result.SetBounds(0, 0, 150, 28);
  { Its own row, whatever the class filled itself with (a font combo lists the machine's
    fonts, and a test machine need not have this one). }
  Result.Items.Clear;
  Result.Items.Add(cText);
  Result.Style := AStyle;
  Result.ItemIndex := 0;
end;

function TComboEditFieldTest.InkIn(C: TTyCustomComboBox; AFrom, ATo: Integer): Integer;
var
  bmp: TBitmap;
  img: TBGRABitmap;
  r: TRect;
  x, y: Integer;
  p: PBGRAPixel;
begin
  Result := 0;
  r := Rect(0, 0, C.Width, C.Height);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(C.Width, C.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(r);
    TComboCrack(C).RenderTo(bmp.Canvas, r, 96);
    bmp.Canvas.FillRect(r);
    TComboCrack(C).RenderTo(bmp.Canvas, r, 96);
    img := TBGRABitmap.Create(bmp);
    try
      if AFrom < 0 then AFrom := 0;
      if ATo > img.Width then ATo := img.Width;
      for y := 0 to img.Height - 1 do
      begin
        p := img.ScanLine[y];
        for x := AFrom to ATo - 1 do
          { red text on white: the green channel falls wherever a glyph is }
          if (p[x].red > 150) and (p[x].green < 180) then Inc(Result);
      end;
    finally
      img.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TComboEditFieldTest.Gap(C: TTyCustomComboBox; out AFrom, ATo: Integer);
var
  ed: TTyEdit;
  arrow: Integer;
begin
  ed := EditBoxOf(C);
  if C.Style = csSimple then arrow := 0
  else arrow := TyDropZoneWidth(FCtl);   // 96 PPI: logical = device
  if C.IsRightToLeft then
  begin
    AFrom := arrow;
    ATo := ed.Left;
  end
  else
  begin
    AFrom := ed.Left + ed.Width;
    ATo := C.ClientWidth - arrow;
  end;
end;

function TComboEditFieldTest.WorstGapInk(C: TTyCustomComboBox; AExpectGap: Integer;
  out AWidth: Integer): Integer;
var
  w, a, b, n: Integer;
begin
  Result := 0;
  AWidth := 0;
  for w := 90 to 260 do
  begin
    C.Width := w;
    Gap(C, a, b);
    AssertEquals(Format('precondition: the gap is %d px wide, at width %d', [AExpectGap, w]),
      AExpectGap, b - a);
    n := InkIn(C, a, b);
    if n > Result then
    begin
      Result := n;
      AWidth := w;
    end;
  end;
end;

procedure TComboEditFieldTest.AssertEditBoxMeetsTheDropZone(C: TTyCustomComboBox);
var
  w, a, b: Integer;
begin
  AssertTrue('precondition: the edit box is there', EditBoxOf(C) <> nil);
  for w := 90 to 260 do
  begin
    C.Width := w;
    Gap(C, a, b);
    AssertEquals(Format('the edit box ends where the drop zone begins, at width %d', [w]),
      0, b - a);
  end;
end;

procedure TComboEditFieldTest.AnEditableCombosEditBoxRunsToTheDropZone;
begin
  { #369. With no gap there is nothing for the field's own copy of the text to show in (#244):
    what it paints lies under the edit box. }
  AssertEditBoxMeetsTheDropZone(NewCombo(TTyComboBox, csDropDown));
end;

procedure TComboEditFieldTest.AFontCombosToo;
begin
  { Where #244 was seen. A font combo replaces the field paint to draw the name in its own
    typeface; its edit box is laid out by the same code. }
  AssertEditBoxMeetsTheDropZone(NewCombo(TTyFontComboBox, csDropDown));
end;

procedure TComboEditFieldTest.NorASimpleCombo;
var
  c: TTyCustomComboBox;
  w, n: Integer;
begin
  { No drop arrow: the edit box stops one right padding short of the field's edge, and the
    field paints nothing in that gap. }
  c := NewCombo(TTyComboBox, csSimple);
  c.Height := 120;
  n := WorstGapInk(c, cPadRight, w);
  AssertEquals('no text ink between the edit box and the edge (worst at '
    + IntToStr(w) + ' px)', 0, n);
end;

procedure TComboEditFieldTest.RightToLeftTheEditBoxRunsToTheZoneOnTheLeft;
begin
  { Mirrored, the drop zone is on the left and the edit box begins where it ends. }
  AssertEditBoxMeetsTheDropZone(NewCombo(TTyComboBox, csDropDown, True));
end;

procedure TComboEditFieldTest.APickOnlyComboKeepsItsWholeTextZone;
var
  c: TTyCustomComboBox;
  full, w, zoneRight, tail: Integer;
begin
  { No edit box, nothing to stay clear of: the text may use the zone up to the drop arrow, as
    it always did. Looked at where a long text is cut with an ellipsis -- its dots end at the
    right edge of the zone, in the columns an editable combo must leave alone. }
  c := NewCombo(TTyComboBox, csDropDownList);
  c.Items[0] := 'WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW';
  c.ItemIndex := 0;
  full := 0;
  for w := 120 to 160 do
  begin
    c.Width := w;
    zoneRight := c.ClientWidth - TyDropZoneWidth(FCtl);
    tail := InkIn(c, zoneRight - cPadRight, zoneRight);   // the last right padding of the zone
    if tail > full then full := tail;
  end;
  AssertTrue('the text of a pick-only field reaches the last padding of its zone', full > 0);
end;

procedure TComboEditFieldTest.ANarrowEditableComboShowsItsText;
var
  c: TTyCustomComboBox;
  ed: TTyEdit;
  need: Integer;
begin
  { #369, as it was seen: a narrow field is sized and then given its text, as the inputs
    example's font size box is (48 px in the form file, FontSize := 14 in FormCreate). The
    field is as wide as a pick-only combo needs for the text (FieldWidthFor: one left padding,
    the text, the drop zone) and a few pixels for the caret. The edit box takes the text
    without scrolling it out of view. }
  c := TTyComboBox.Create(FForm);
  c.Parent := FForm;
  c.Controller := FCtl;
  c.Font.PixelsPerInch := 96;
  c.Style := csDropDown;
  need := TComboCrack(c).FieldWidthFor('14');
  c.SetBounds(0, 0, need + 4, 28);
  c.Text := '14';
  ed := EditBoxOf(c);
  AssertTrue('precondition: the edit box is there', ed <> nil);
  AssertEquals(Format('the edit box (%d px wide in a %d px field) shows "14" from its start',
    [ed.Width, c.Width]), 0, TEditCrack(ed).ScrollX);
end;

{ Columns [AFrom, ATo) of an edit's own paint that carry text ink, summed (red text on white). }
function EditInkIn(E: TTyCustomEdit; AFrom, ATo: Integer): Integer;
var
  bmp: TBitmap;
  img: TBGRABitmap;
  r: TRect;
  x, y: Integer;
  p: PBGRAPixel;
begin
  Result := 0;
  r := Rect(0, 0, E.Width, E.Height);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(E.Width, E.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(r);
    TEditCrack(E).RenderTo(bmp.Canvas, r, 96);
    img := TBGRABitmap.Create(bmp);
    try
      if AFrom < 0 then AFrom := 0;
      if ATo > img.Width then ATo := img.Width;
      for y := 0 to img.Height - 1 do
      begin
        p := img.ScanLine[y];
        for x := AFrom to ATo - 1 do
          if (p[x].red > 150) and (p[x].green < 180) then Inc(Result);
      end;
    finally
      img.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TComboEditFieldTest.AComboEditsTextRunsToItsDropZone;
const
  cEditTheme =
    'TyEdit { background: #FFFFFF; color: #FF0000; padding: 4px 12px 4px 6px; '
    + 'border-width: 0px; }';
var
  ctl: TTyStyleController;
  e: TTyComboEdit;
  zoneLeft, tail: Integer;
begin
  { #369. TTyComboEdit hangs the same drop zone on its right (TyDropZoneWidth) and ended its
    text one right padding short of it, as the combo box's edit box did. A long text, looked
    at in the last right padding before the zone: the text reaches it, as a pick-only combo
    box's does. (Its own controller, so this theme's TyEdit padding stays off the combo
    boxes' embedded edit boxes above.) }
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss(cEditTheme);
    e := TTyComboEdit.Create(FForm);
    e.Parent := FForm;
    e.Controller := ctl;
    e.Font.PixelsPerInch := 96;
    e.SetBounds(0, 0, 150, 28);
    e.Text := 'WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW';
    zoneLeft := e.ClientWidth - TyDropZoneWidth(ctl);
    tail := EditInkIn(e, zoneLeft - cPadRight, zoneLeft);
    e.Free;
    AssertTrue('the text of a combo edit reaches the last padding before its drop zone', tail > 0);
  finally
    ctl.Free;
  end;
end;

procedure TComboEditFieldTest.AComboEditWithItsArrowOnTheLeftStartsItsTextAtTheZone;
const
  { The LEFT padding is the one at stake here, and it is not the right one: a fix that took
    the wrong side's padding would leave the first columns after the zone blank. }
  cPadLeft = 12;
  cEditTheme =
    'TyEdit { background: #FFFFFF; color: #FF0000; padding: 4px 6px 4px 12px; '
    + 'border-width: 0px; }';
var
  ctl: TTyStyleController;
  e: TTyComboEdit;
  zoneRight, ink: Integer;
begin
  { #369. An edit button's button goes on the left with Layout = taRightJustify; on the combo
    edit Layout is protected, for a descendant. Its drop zone holds its own room either side
    of the arrow there as well, so the text starts where the zone ends -- not one left padding
    further in, as beside a plain edit button's button (TEditButtonTest.CheckTextArea). }
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss(cEditTheme);
    e := TTyComboEdit.Create(FForm);
    e.Parent := FForm;
    e.Controller := ctl;
    e.Font.PixelsPerInch := 96;
    e.SetBounds(0, 0, 150, 28);
    TComboEditCrack(e).Layout := taRightJustify;
    e.Text := 'WW';
    zoneRight := TyDropZoneWidth(ctl);   // 96 PPI: logical = device
    AssertEquals('precondition: the drop zone is at the left edge', zoneRight,
      e.ButtonRect(96).Right);
    AssertEquals('the caret before the first character stands where the zone ends',
      zoneRight, e.CaretPixelXAt(0, 96));
    ink := EditInkIn(e, zoneRight, zoneRight + cPadLeft);
    AssertTrue('the text is drawn in the first left padding after the zone', ink > 0);
    { Spacing (protected here too) still parts the text from the zone. }
    TComboEditCrack(e).Spacing := 4;
    AssertEquals('Spacing on top of the zone', zoneRight + 4, e.CaretPixelXAt(0, 96));
    e.Free;
  finally
    ctl.Free;
  end;
end;

initialization
  RegisterTest(TComboEditFieldTest);
end.
