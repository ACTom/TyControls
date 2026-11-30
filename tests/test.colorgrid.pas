unit test.colorgrid;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Types, Math, Graphics, Controls, LMessages, Forms, fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.ColorGrid;
type
  TColorGridTest = class(TTestCase)
  published
    { #297: the colours are a published collection }
    procedure TestTheColoursAreTheItems;
    procedure TestDefaultItemsAreNotStored;
    procedure TestAChangedSetRoundTripsThroughAForm;
    procedure TestAddColorAfterLoadingAppends;
    procedure TestTheItemsHintIsTheCellsHint;
    { the selection belongs to the item, not to the index }
    procedure TestDeletingTheSelectedCellSelectsNothing;
    procedure TestDeletingAnEarlierCellKeepsTheSelection;
    procedure TestInsertingAnEarlierCellKeepsTheSelection;
    procedure TestMovingCellsKeepsTheSelection;
    procedure TestClearColorsAndAssignDropTheSelection;
    procedure TestLoadingAFormReplacesTheSelection;
    { clDefault / clNone cells }
    procedure TestSentinelCellsDrawAsAutomaticAndNoColor;
    { CM_HINTSHOW as LCL sends it }
    procedure TestWithoutItemHintsTheHintMessageIsAsBefore;
    procedure TestWithItemHintsEachCellAnswersForItself;
    procedure TestDefaultPalette;
    procedure TestColumnsDefault;
    procedure TestSetColumns;
    procedure TestColumnsClamp;
    procedure TestAddColor;
    procedure TestSelected;
    procedure TestClearColorsEmptiesAndDeselects;
    procedure TestColorAtAndSetColorAt;
  end;
implementation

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

{ A form holding one grid, written and read back into a fresh form; the grid read back. }
function RoundTrip(AGrid: TTyColorGrid; out AForm: TForm): TTyColorGrid;
var bin: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  try
    bin.WriteComponent(AGrid.Owner);
    bin.Position := 0;
    AForm := TForm.CreateNew(nil);
    bin.ReadComponent(AForm);
    Result := AForm.FindComponent(AGrid.Name) as TTyColorGrid;
  finally
    bin.Free;
  end;
end;

{ Red when the methods and the collection hold two copies of the colours. }
procedure TColorGridTest.TestTheColoursAreTheItems;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    AssertEquals('sixteen items', 16, g.Items.Count);
    AssertTrue('the same first colour', g.Items[0].Color = g.ColorAt(0));
    g.Items[3].Color := clFuchsia;
    AssertTrue('an item written is the cell', g.ColorAt(3) = clFuchsia);
    g.SetColorAt(4, clTeal);
    AssertTrue('a cell written is the item', g.Items[4].Color = clTeal);
    g.AddColor(clOlive);
    AssertEquals('AddColor adds an item', 17, g.Items.Count);
    g.Items.Add(clNavy);
    AssertEquals('an item added is a cell', 18, g.ColorCount);
    g.Selected := clNavy;
    AssertTrue('selected', g.Selected = clNavy);
    g.Items.Delete(17);
    AssertTrue('the selected cell went with its item', g.Selected = clNone);
    g.AddColor(clMaroon);
    AssertTrue('a stale selection does not land on the next new cell', g.Selected = clNone);
    g.ClearColors;
    AssertEquals('ClearColors empties the items', 0, g.Items.Count);
  finally
    g.Free;
  end;
end;

{ Red when a grid with the sixteen default colours writes them into every form file. }
procedure TColorGridTest.TestDefaultItemsAreNotStored;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    AssertEquals('default: no Items', 0, Pos('Items', StreamText(g)));
    g.Items[0].Hint := 'Black';
    AssertTrue('a hint is a difference', Pos('Items', StreamText(g)) > 0);
    g.Items[0].Hint := '';
    g.AddColor(clSkyBlue);
    AssertTrue('a seventeenth colour is a difference', Pos('Items', StreamText(g)) > 0);
  finally
    g.Free;
  end;
end;

{ Red when a changed set (and the selection in it) does not come back from the form file. }
procedure TColorGridTest.TestAChangedSetRoundTripsThroughAForm;
var frm, back: TForm; g, g2: TTyColorGrid;
begin
  frm := TForm.CreateNew(nil);
  back := nil;
  try
    g := TTyColorGrid.Create(frm);
    g.Name := 'Grid1';
    g.Parent := frm;
    g.Items.AssignColors([clRed, clBlue, clLime]);
    g.Items[1].Hint := 'Blue';
    g.Selected := clLime;
    g2 := RoundTrip(g, back);
    AssertNotNull('read back', g2);
    AssertEquals('three colours', 3, g2.ColorCount);
    AssertTrue('red', g2.ColorAt(0) = clRed);
    AssertTrue('blue', g2.ColorAt(1) = clBlue);
    AssertTrue('lime', g2.ColorAt(2) = clLime);
    AssertEquals('hint', 'Blue', g2.Items[1].Hint);
    AssertTrue('the selection in the loaded set', g2.Selected = clLime);
  finally
    back.Free;
    frm.Free;
  end;
end;

{ Red when loading leaves the default sixteen under the loaded set, so AddColor lands at 17. }
procedure TColorGridTest.TestAddColorAfterLoadingAppends;
var frm, back: TForm; g, g2: TTyColorGrid;
begin
  frm := TForm.CreateNew(nil);
  back := nil;
  try
    g := TTyColorGrid.Create(frm);
    g.Name := 'Grid1';
    g.Parent := frm;
    g.Items.AssignColors([clRed, clBlue]);
    g2 := RoundTrip(g, back);
    g2.AddColor(clYellow);
    AssertEquals('appended to the loaded two', 3, g2.ColorCount);
    AssertTrue('at the end', g2.ColorAt(2) = clYellow);
  finally
    back.Free;
    frm.Free;
  end;
end;

{ Red when an item's Hint is not what its cell shows. }
procedure TColorGridTest.TestTheItemsHintIsTheCellsHint;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    g.Items[2].Hint := 'Dark green';
    AssertEquals('the item hint', 'Dark green', g.CellHint(2));
    AssertEquals('no hint: the control''s own', '', g.CellHint(3));
    AssertEquals('outside', '', g.CellHint(99));
  finally
    g.Free;
  end;
end;

procedure TColorGridTest.TestDefaultPalette;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    // Constructor seeds the classic 16-colour VGA palette.
    AssertEquals('seeded palette', 16, g.ColorCount);
  finally g.Free; end;
end;

procedure TColorGridTest.TestColumnsDefault;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    AssertEquals('default columns', 8, g.Columns);
  finally g.Free; end;
end;

procedure TColorGridTest.TestSetColumns;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    g.Columns := 4;
    AssertEquals('columns stick', 4, g.Columns);
  finally g.Free; end;
end;

procedure TColorGridTest.TestColumnsClamp;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    g.Columns := 0;
    AssertEquals('clamped to >= 1', 1, g.Columns);
    g.Columns := -5;
    AssertEquals('negative clamped to 1', 1, g.Columns);
  finally g.Free; end;
end;

procedure TColorGridTest.TestAddColor;
var g: TTyColorGrid; n: Integer;
begin
  g := TTyColorGrid.Create(nil);
  try
    n := g.ColorCount;
    g.AddColor(clSkyBlue);
    AssertEquals('grows by one', n + 1, g.ColorCount);
  finally g.Free; end;
end;

procedure TColorGridTest.TestSelected;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    AssertTrue('initial selected clNone', g.Selected = clNone);
    g.Selected := clRed;
    AssertTrue('selected set/get', g.Selected = clRed);
    g.Selected := clBlue;
    AssertTrue('selected updates', g.Selected = clBlue);
  finally g.Free; end;
end;

procedure TColorGridTest.TestClearColorsEmptiesAndDeselects;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    { Select the FIRST cell: a stale selection index left behind by ClearColors only shows once
      a new cell lands on it, and the first AddColor below fills cell 0. }
    g.Selected := g.ColorAt(0);
    AssertTrue('setup: cell 0 selected', g.Selected = g.ColorAt(0));
    g.ClearColors;
    AssertEquals('no colours left, the VGA palette included', 0, g.ColorCount);
    AssertTrue('and nothing selected', g.Selected = clNone);
    g.AddColor(clLime);
    AssertTrue('a stale selection index does not land on the new cell', g.Selected = clNone);
  finally g.Free; end;
end;

procedure TColorGridTest.TestColorAtAndSetColorAt;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    g.ClearColors;
    g.AddColor(clRed);
    g.AddColor(clBlue);
    AssertTrue('cell 0', g.ColorAt(0) = clRed);
    AssertTrue('cell 1', g.ColorAt(1) = clBlue);
    AssertTrue('outside -> clNone', g.ColorAt(2) = clNone);
    AssertTrue('negative -> clNone', g.ColorAt(-1) = clNone);
    g.Selected := clBlue;
    g.SetColorAt(1, clYellow);
    AssertTrue('cell 1 repainted', g.ColorAt(1) = clYellow);
    AssertTrue('the selected cell now stands for its new colour', g.Selected = clYellow);
    g.SetColorAt(5, clGreen);   // ignored
    AssertEquals('no cell added', 2, g.ColorCount);
  finally g.Free; end;
end;

{ Red when the selection is kept as an index: deleting the selected cell selected the next
  colour. }
procedure TColorGridTest.TestDeletingTheSelectedCellSelectsNothing;
var g: TTyColorGrid;
begin
  g := TTyColorGrid.Create(nil);
  try
    g.Selected := g.ColorAt(3);
    g.Items.Delete(3);
    AssertTrue('nothing selected', g.Selected = clNone);
    g.Items.Add(clMaroon);
    AssertTrue('still nothing after an add', g.Selected = clNone);
  finally
    g.Free;
  end;
end;

{ Red when deleting a cell before the selected one moves the selection to another colour. }
procedure TColorGridTest.TestDeletingAnEarlierCellKeepsTheSelection;
var g: TTyColorGrid; c: TColor;
begin
  g := TTyColorGrid.Create(nil);
  try
    c := g.ColorAt(5);
    g.Selected := c;
    g.Items.Delete(0);
    AssertTrue('the same colour', g.Selected = c);
    g.Items.Delete(g.ColorCount - 1);
    AssertTrue('a later delete changes nothing', g.Selected = c);
  finally
    g.Free;
  end;
end;

{ Red when an insert before the selected cell moves the selection to its neighbour. }
procedure TColorGridTest.TestInsertingAnEarlierCellKeepsTheSelection;
var g: TTyColorGrid; c: TColor;
begin
  g := TTyColorGrid.Create(nil);
  try
    c := g.ColorAt(5);
    g.Selected := c;
    TTyColorItem(g.Items.Insert(0)).Color := clMaroon;
    AssertTrue('the same colour', g.Selected = c);
    AssertTrue('now in cell 6', g.ColorAt(6) = c);
  finally
    g.Free;
  end;
end;

{ Red when moving items around leaves the selection on the old index. }
procedure TColorGridTest.TestMovingCellsKeepsTheSelection;
var g: TTyColorGrid; c: TColor;
begin
  g := TTyColorGrid.Create(nil);
  try
    c := g.ColorAt(5);
    g.Selected := c;
    g.Items[5].Index := 0;
    AssertTrue('moved itself: still selected', g.Selected = c);
    g.Items[9].Index := 0;
    AssertTrue('another moved before it: still selected', g.Selected = c);
    { Selected := colour still means the first cell of that colour. }
    g.Items[3].Color := clMaroon;
    g.Items[7].Color := clMaroon;
    g.Selected := clMaroon;
    g.Items[3].Color := clNavy;
    AssertTrue('the selected cell is cell 3, now navy', g.Selected = clNavy);
  finally
    g.Free;
  end;
end;

{ Red when ClearColors or a whole new set keeps a selection that pointed into the old one. }
procedure TColorGridTest.TestClearColorsAndAssignDropTheSelection;
var g: TTyColorGrid; other: TTyColorItems;
begin
  g := TTyColorGrid.Create(nil);
  other := TTyColorItems.Create(nil);
  try
    g.Selected := g.ColorAt(2);
    g.ClearColors;
    AssertTrue('cleared', g.Selected = clNone);
    g.Items.AssignColors([clRed, clLime]);
    g.Selected := clLime;
    other.AssignColors([clLime, clBlue, clRed]);
    g.Items.Assign(other);
    AssertTrue('a whole new set: nothing selected', g.Selected = clNone);
    g.Selected := clRed;
    g.Items.AssignColors([clAqua, clRed]);
    AssertTrue('AssignColors: nothing selected', g.Selected = clNone);
  finally
    other.Free;
    g.Free;
  end;
end;

{ Red when a stream read into a grid that has a selection leaves that selection pointing at
  a cell of the loaded colours (the grid read as the root, as a form reads its own state). }
procedure TColorGridTest.TestLoadingAFormReplacesTheSelection;
var g, g2: TTyColorGrid; bin: TMemoryStream;
begin
  g := TTyColorGrid.Create(nil);
  g2 := TTyColorGrid.Create(nil);
  bin := TMemoryStream.Create;
  try
    g.Items.AssignColors([clRed, clBlue, clLime]);
    g.Selected := clNone;
    bin.WriteComponent(g);
    g2.Selected := g2.ColorAt(1);
    bin.Position := 0;
    bin.ReadComponent(g2);
    AssertEquals('the loaded colours', 3, g2.ColorCount);
    AssertTrue('the file said nothing is selected', g2.Selected = clNone);
    g.Selected := clBlue;
    bin.Clear;
    bin.WriteComponent(g);
    g2.Selected := g2.ColorAt(0);
    bin.Position := 0;
    bin.ReadComponent(g2);
    AssertTrue('the file''s selection', g2.Selected = clBlue);
  finally
    bin.Free;
    g2.Free;
    g.Free;
  end;
end;

{ Red when a clDefault / clNone cell is filled through ColorToRGB (black / white). }
procedure TColorGridTest.TestSentinelCellsDrawAsAutomaticAndNoColor;
var g: TTyColorGrid; host: TBitmap; bmp: TBGRABitmap; px: TBGRAPixel;
begin
  g := TTyColorGrid.Create(nil);
  host := TBitmap.Create;
  bmp := TBGRABitmap.Create;
  try
    g.Items.AssignColors([clDefault, clNone, clRed]);
    g.Columns := 3;
    g.SetBounds(0, 0, 60, 20);
    host.PixelFormat := pf32bit;
    host.SetSize(60, 20);
    host.Canvas.Brush.Color := clWhite;
    host.Canvas.FillRect(0, 0, 60, 20);
    g.RenderTo(host.Canvas, Rect(0, 0, 60, 20), 96);
    bmp.Assign(host);
    px := bmp.GetPixel(10, 10);
    AssertFalse(Format('clDefault cell: the text colour, not black (%d,%d,%d)',
      [px.red, px.green, px.blue]), (px.red = 0) and (px.green = 0) and (px.blue = 0));
    AssertTrue('clDefault cell: dark ink', px.red < 100);
    AssertTrue('clNone cell: the diagonal through the middle',
      Min(Min(bmp.GetPixel(29, 10).red, bmp.GetPixel(30, 10).red),
        Min(bmp.GetPixel(30, 9).red, bmp.GetPixel(29, 11).red)) < 160);
    px := bmp.GetPixel(24, 4);
    AssertTrue('clNone cell: empty away from it', px.red > 200);
    AssertEquals('the item names it', 'Automatic', g.Items[0].DisplayHint);
  finally
    bmp.Free;
    host.Free;
    g.Free;
  end;
end;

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

{ Red when a grid none of whose items has a hint answers with a per-cell rectangle: its own
  Hint then pops up again at every cell boundary, which it never did. }
procedure TColorGridTest.TestWithoutItemHintsTheHintMessageIsAsBefore;
var g: TTyColorGrid; t: string; r: TRect;
begin
  g := TTyColorGrid.Create(nil);
  try
    g.SetBounds(0, 0, 160, 40);
    g.Hint := 'Pick a colour';
    AskHint(g, 25, 5, t, r);
    AssertEquals('the grid''s hint', 'Pick a colour', t);
    AssertTrue('the whole grid', EqualRect(r, Rect(0, 0, 160, 40)));
  finally
    g.Free;
  end;
end;

{ Red when a cell with a hint does not show it, or a cell answers past its own edges. }
procedure TColorGridTest.TestWithItemHintsEachCellAnswersForItself;
var g: TTyColorGrid; t: string; r: TRect;
begin
  g := TTyColorGrid.Create(nil);
  try
    g.SetBounds(0, 0, 160, 40);   // 8 columns of 20, 2 rows of 20
    g.Hint := 'Pick a colour';
    g.Items[2].Hint := 'Olive';
    AskHint(g, 45, 5, t, r);
    AssertEquals('cell 2''s hint', 'Olive', t);
    AssertTrue('cell 2''s rectangle', EqualRect(r, Rect(40, 0, 60, 20)));
    AskHint(g, 65, 5, t, r);
    AssertEquals('cell 3: the grid''s hint', 'Pick a colour', t);
    AssertTrue('cell 3''s rectangle', EqualRect(r, Rect(60, 0, 80, 20)));
  finally
    g.Free;
  end;
end;

initialization
  RegisterClass(TTyColorGrid);
  RegisterTest(TColorGridTest);
end.
