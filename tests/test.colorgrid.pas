unit test.colorgrid;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Graphics, Forms, fpcunit, testregistry,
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

initialization
  RegisterClass(TTyColorGrid);
  RegisterTest(TColorGridTest);
end.
