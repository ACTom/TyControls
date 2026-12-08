unit test.colorgrid.picks;
{$mode objfpc}{$H+}

{ #439: the colour grid's two picks (VCL's TColorGrid). The left button, Space or Enter picks the
  foreground -- the grid's selection of old, Selected; the right button, Ctrl+Space or Ctrl+Enter
  the background, once BackgroundEnabled lets it. The arrows move a focus cell, ringed while the
  grid has the focus; the picked cells carry FG / BG / FB while there are two picks. }

interface

uses
  Classes, SysUtils, Types, Math, Graphics, Controls, Forms, LCLType, LMessages, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.ColorGrid, tyControls.Dialogs.Color, test.danglingrefs;

type
  TColorGridPicksTest = class(TTestCase)
  private
    FForm: TForm;
    FChanges: Integer;
    procedure CountChange(Sender: TObject);
    function NewGrid(const AColors: array of TColor; AColumns: Integer): TTyColorGrid;
    procedure Click(G: TTyColorGrid; AButton: TMouseButton; AIndex: Integer);
    function Key(G: TTyColorGrid; AKey: Word; AShift: TShiftState = []): Word;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheDefaultsKeepTheSingleSelection;
    procedure TestTheLeftButtonPicksTheForegroundTheRightTheBackground;
    procedure TestADisabledPickIsNotTheUsers;
    procedure TestWritesByCodeFireNoChange;
    procedure TestTheBackgroundFollowsItsItem;
    procedure TestTheFormFileHoldsBothPicks;
    procedure TestTheArrowsMoveTheFocusCell;
    procedure TestTheKeyboardStartsOnTheForeground;
    procedure TestSpaceAndTheLettersPickEnterIsTheForms;
    procedure TestEnterOnTheDialogsGridClosesTheDialog;
    procedure TestNothingPickedBesideANoColorCellRoundTrips;
    procedure TestTheMarksShowWhileThereAreTwoPicks;
    procedure TestTheFocusRingShowsWhileFocused;
  end;

implementation

type
  { Protected members for a real click / key, and a grid that has the focus without a desktop
    to give it one (Focused is virtual in LCL). }
  TGridAccess = class(TTyColorGrid)
  public
    HasFocus: Boolean;
    function Focused: Boolean; override;
  end;

function TGridAccess.Focused: Boolean;
begin
  Result := HasFocus;
end;

var
  WidgetSetReady: Boolean = False;

procedure TColorGridPicksTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FChanges := 0;
end;

procedure TColorGridPicksTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TColorGridPicksTest.CountChange(Sender: TObject);
begin
  Inc(FChanges);
end;

function TColorGridPicksTest.NewGrid(const AColors: array of TColor; AColumns: Integer): TTyColorGrid;
var rows: Integer;
begin
  Result := TGridAccess.Create(FForm);
  Result.Parent := FForm;
  if Length(AColors) > 0 then Result.Items.AssignColors(AColors);
  Result.Columns := AColumns;
  rows := (Result.ColorCount + AColumns - 1) div AColumns;
  Result.SetBounds(0, 0, 20 * AColumns, 20 * Max(rows, 1));   // 20 px cells
  Result.OnChange := @CountChange;
end;

procedure TColorGridPicksTest.Click(G: TTyColorGrid; AButton: TMouseButton; AIndex: Integer);
var x, y: Integer;
begin
  x := (AIndex mod G.Columns) * 20 + 10;
  y := (AIndex div G.Columns) * 20 + 10;
  AssertEquals('setup: the click lands on its cell', AIndex, G.CellAt(x, y));
  TGridAccess(G).MouseDown(AButton, [], x, y);
  TGridAccess(G).MouseUp(AButton, [], x, y);
end;

function TColorGridPicksTest.Key(G: TTyColorGrid; AKey: Word; AShift: TShiftState): Word;
begin
  Result := AKey;
  TGridAccess(G).KeyDown(Result, AShift);
end;

{ Red when a new grid takes the right button, marks its cells, or the foreground is not the
  selection the grid always had. }
procedure TColorGridPicksTest.TestTheDefaultsKeepTheSingleSelection;
var g: TTyColorGrid;
begin
  g := NewGrid([], 8);
  AssertEquals('no foreground', -1, g.ForegroundIndex);
  AssertEquals('no background', -1, g.BackgroundIndex);
  AssertTrue('the foreground can be picked', g.ForegroundEnabled);
  AssertFalse('the background cannot', g.BackgroundEnabled);
  AssertEquals('no focus cell', -1, g.FocusIndex);
  g.Selected := clRed;
  AssertEquals('Selected is the foreground', g.Items.IndexOfColor(clRed), g.ForegroundIndex);
  AssertTrue('ForegroundColor', g.ForegroundColor = clRed);
  AssertTrue('BackgroundColor', g.BackgroundColor = clNone);
  g.ForegroundIndex := 2;
  AssertTrue('and back', g.Selected = g.ColorAt(2));
end;

{ Red when the buttons do not pick their own colour, or a repeated pick reports a change. }
procedure TColorGridPicksTest.TestTheLeftButtonPicksTheForegroundTheRightTheBackground;
var g: TTyColorGrid;
begin
  g := NewGrid([], 8);
  g.BackgroundEnabled := True;
  Click(g, mbRight, 3);
  AssertEquals('right: the background', 3, g.BackgroundIndex);
  AssertTrue('its colour', g.BackgroundColor = g.ColorAt(3));
  AssertEquals('not the foreground', -1, g.ForegroundIndex);
  AssertEquals('OnChange', 1, FChanges);
  Click(g, mbLeft, 5);
  AssertEquals('left: the foreground', 5, g.ForegroundIndex);
  AssertTrue('Selected', g.Selected = g.ColorAt(5));
  AssertEquals('the background stays', 3, g.BackgroundIndex);
  AssertEquals('OnChange again', 2, FChanges);
  Click(g, mbRight, 3);
  Click(g, mbLeft, 5);
  AssertEquals('the same cells again: no change', 2, FChanges);
  Click(g, mbRight, 5);
  AssertEquals('one cell can be both', 5, g.BackgroundIndex);
  AssertEquals('and still the foreground', 5, g.ForegroundIndex);
  AssertEquals('the click is where the keyboard is', 5, g.FocusIndex);
end;

{ Red when a disabled pick still answers the user. }
procedure TColorGridPicksTest.TestADisabledPickIsNotTheUsers;
var g: TTyColorGrid;
begin
  g := NewGrid([], 8);
  Click(g, mbRight, 3);
  AssertEquals('BackgroundEnabled off: the right button picks nothing', -1, g.BackgroundIndex);
  AssertEquals('no OnChange', 0, FChanges);
  AssertEquals('it does move the focus cell', 3, g.FocusIndex);
  g.ForegroundEnabled := False;
  Click(g, mbLeft, 4);
  AssertEquals('ForegroundEnabled off: the left button picks nothing', -1, g.ForegroundIndex);
  AssertEquals('still no OnChange', 0, FChanges);
  g.ForegroundIndex := 4;
  AssertEquals('code still can', 4, g.ForegroundIndex);
end;

{ Red when a write by code fires OnChange, or an index outside the grid is kept. }
procedure TColorGridPicksTest.TestWritesByCodeFireNoChange;
var g: TTyColorGrid;
begin
  g := NewGrid([], 8);
  g.ForegroundIndex := 2;
  g.BackgroundIndex := 4;
  AssertEquals('the background, kept while it cannot be picked', 4, g.BackgroundIndex);
  AssertEquals('no OnChange', 0, FChanges);
  g.ForegroundIndex := 99;
  g.BackgroundIndex := -5;
  AssertEquals('outside: none', -1, g.ForegroundIndex);
  AssertEquals('outside: none', -1, g.BackgroundIndex);
  g.FocusIndex := 99;
  AssertEquals('the focus cell is clamped into the grid', g.ColorCount - 1, g.FocusIndex);
end;

{ Red when the background is kept as an index (it moves to the neighbour) or outlives its item. }
procedure TColorGridPicksTest.TestTheBackgroundFollowsItsItem;
var g: TTyColorGrid; c: TColor;
begin
  g := NewGrid([], 8);
  c := g.ColorAt(5);
  g.BackgroundIndex := 5;
  g.Items.Delete(0);
  AssertEquals('an earlier cell goes: it moves with its item', 4, g.BackgroundIndex);
  AssertTrue('the same colour', g.BackgroundColor = c);
  { Poisoned: a freed item read through a stale reference would otherwise still answer -1
    from the memory it left (TCollectionItem.Index of an item out of its collection). }
  BeginPoison;
  try
    g.Items.Delete(4);
    AssertEquals('its own item goes: none', -1, g.BackgroundIndex);
    AssertTrue('and no colour', g.BackgroundColor = clNone);
  finally
    EndPoison;
  end;
  g.BackgroundIndex := 1;
  g.ClearColors;
  AssertEquals('ClearColors: none', -1, g.BackgroundIndex);
end;

{ Red when a form file loses the background, the flags, or which of two equal colours is the
  foreground; or when a fresh grid starts writing the new properties. }
procedure TColorGridPicksTest.TestTheFormFileHoldsBothPicks;
var
  g, back: TTyColorGrid;
  ms: TMemoryStream;
  txt: TStringStream;

  function StreamText: string;
  begin
    ms.Clear;
    ms.WriteComponent(g);
    ms.Position := 0;
    txt.Size := 0;
    ObjectBinaryToText(ms, txt);
    Result := txt.DataString;
  end;

begin
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    g := NewGrid([], 8);
    AssertEquals('fresh: no ForegroundIndex', 0, Pos('ForegroundIndex', StreamText));
    AssertEquals('fresh: no BackgroundIndex', 0, Pos('BackgroundIndex', StreamText));
    AssertEquals('fresh: no Enabled flags', 0, Pos('groundEnabled', StreamText));
    g.Items.AssignColors([clRed, clBlue, clRed, clLime]);
    g.ForegroundIndex := 1;
    AssertEquals('Selected says which cell: no index', 0, Pos('ForegroundIndex', StreamText));
    g.ForegroundIndex := 2;
    g.BackgroundIndex := 3;
    g.BackgroundEnabled := True;
    g.ForegroundEnabled := False;
    AssertTrue('the second red needs its index', Pos('ForegroundIndex = 2', StreamText) > 0);
    StreamText;   // leaves the binary stream in ms
    back := TTyColorGrid.Create(FForm);
    ms.Position := 0;
    ms.ReadComponent(back);
    AssertEquals('the second red, not the first', 2, back.ForegroundIndex);
    AssertEquals('the background', 3, back.BackgroundIndex);
    AssertTrue('BackgroundEnabled', back.BackgroundEnabled);
    AssertFalse('ForegroundEnabled', back.ForegroundEnabled);
  finally
    txt.Free;
    ms.Free;
  end;
end;

{ Red when an arrow lands anywhere but its neighbour, runs off the grid, or is let through to
  the form (LCL would move the focus to a sibling). }
procedure TColorGridPicksTest.TestTheArrowsMoveTheFocusCell;
var g: TTyColorGrid;
begin
  g := NewGrid([clRed, clRed, clRed, clRed, clRed, clRed, clRed, clRed, clRed, clRed], 4);
  // 4 columns: rows 0-3, 4-7, 8-9
  g.ForegroundIndex := 5;
  AssertEquals('the first move lands on the foreground', 0, Key(g, VK_RIGHT));
  AssertEquals('there', 5, g.FocusIndex);
  Key(g, VK_RIGHT);
  AssertEquals('right', 6, g.FocusIndex);
  Key(g, VK_UP);
  AssertEquals('up keeps the column', 2, g.FocusIndex);
  AssertEquals('taken at the top too', 0, Key(g, VK_UP));
  AssertEquals('the top row stays', 2, g.FocusIndex);
  Key(g, VK_DOWN);
  Key(g, VK_DOWN);
  AssertEquals('down to the short row', 2, g.FocusIndex mod 4);
  AssertEquals('no cell under column 2 of the short row', 6, g.FocusIndex);
  Key(g, VK_LEFT);
  Key(g, VK_LEFT);
  AssertEquals('left', 4, g.FocusIndex);
  Key(g, VK_LEFT);
  AssertEquals('left runs back along the rows', 3, g.FocusIndex);
  Key(g, VK_END);
  AssertEquals('End: the row''s last', 3, g.FocusIndex);
  Key(g, VK_HOME);
  AssertEquals('Home: the row''s first', 0, g.FocusIndex);
  Key(g, VK_END, [ssCtrl]);
  AssertEquals('Ctrl+End: the last cell', 9, g.FocusIndex);
  Key(g, VK_END);
  AssertEquals('End on the short row: its last cell', 9, g.FocusIndex);
  Key(g, VK_RIGHT);
  AssertEquals('right stops at the last', 9, g.FocusIndex);
  Key(g, VK_HOME, [ssCtrl]);
  AssertEquals('Ctrl+Home: the first', 0, g.FocusIndex);
  Key(g, VK_LEFT);
  AssertEquals('left stops at the first', 0, g.FocusIndex);
  AssertEquals('the arrows pick nothing', 5, g.ForegroundIndex);
  AssertEquals('nor change anything', 0, FChanges);
  AssertEquals('a key of nobody''s goes on', VK_A, Key(g, VK_A));
end;

{ Red when the grid's focus starts anywhere but the foreground cell (the first cell without
  one), or moves a focus cell the user already put somewhere. }
procedure TColorGridPicksTest.TestTheKeyboardStartsOnTheForeground;
var g: TTyColorGrid;
begin
  g := NewGrid([], 8);
  g.ForegroundIndex := 6;
  TGridAccess(g).DoEnter;
  AssertEquals('the foreground cell', 6, g.FocusIndex);
  g.FocusIndex := 2;
  TGridAccess(g).DoExit;
  TGridAccess(g).DoEnter;
  AssertEquals('back again: where it was left', 2, g.FocusIndex);
  g := NewGrid([], 8);
  TGridAccess(g).DoEnter;
  AssertEquals('no foreground: the first cell', 0, g.FocusIndex);
end;

{ Red when Space or VCL's F / B do not pick, Ctrl does not make Space the background, a
  disabled pick still takes its key, a shortcut (Ctrl+F) is taken -- or Enter is: it belongs to
  the form's default button, as on VCL's grid. }
procedure TColorGridPicksTest.TestSpaceAndTheLettersPickEnterIsTheForms;
var g: TTyColorGrid;
begin
  g := NewGrid([], 8);
  g.FocusIndex := 4;
  AssertEquals('Enter is not taken', VK_RETURN, Key(g, VK_RETURN));
  AssertEquals('and picks nothing', -1, g.ForegroundIndex);
  AssertEquals('Space is taken', 0, Key(g, VK_SPACE));
  AssertEquals('Space: the foreground', 4, g.ForegroundIndex);
  AssertEquals('OnChange', 1, FChanges);
  AssertEquals('Ctrl+Space, background off: not taken', VK_SPACE, Key(g, VK_SPACE, [ssCtrl]));
  AssertEquals('B, background off: not taken', VK_B, Key(g, VK_B));
  AssertEquals('and nothing picked', -1, g.BackgroundIndex);
  g.BackgroundEnabled := True;
  g.FocusIndex := 6;
  AssertEquals('Ctrl+Space is taken', 0, Key(g, VK_SPACE, [ssCtrl]));
  AssertEquals('Ctrl+Space: the background', 6, g.BackgroundIndex);
  g.FocusIndex := 7;
  Key(g, VK_SPACE, [ssMeta]);
  AssertEquals('Cmd+Space: the background', 7, g.BackgroundIndex);
  g.FocusIndex := 2;
  AssertEquals('B is taken', 0, Key(g, VK_B));
  AssertEquals('B: the background', 2, g.BackgroundIndex);
  g.FocusIndex := 3;
  AssertEquals('F is taken', 0, Key(g, VK_F, [ssShift]));
  AssertEquals('F (Shift too): the foreground', 3, g.ForegroundIndex);
  AssertEquals('five picks, five changes', 5, FChanges);
  g.FocusIndex := 5;
  AssertEquals('Ctrl+F is the form''s', VK_F, Key(g, VK_F, [ssCtrl]));
  AssertEquals('Ctrl+Enter too', VK_RETURN, Key(g, VK_RETURN, [ssCtrl]));
  AssertEquals('they picked nothing', 3, g.ForegroundIndex);
  g.ForegroundEnabled := False;
  AssertEquals('Space, foreground off: not taken', VK_SPACE, Key(g, VK_SPACE));
  AssertEquals('F, foreground off: not taken', VK_F, Key(g, VK_F));
end;

{ Red when Enter on the colour dialog's focused grid does not reach the dialog's default
  button: the key as the widgetset delivers it (CN_KEYDOWN, then LM_KEYDOWN when still standing;
  CN_KEYUP, LM_KEYUP), so LCL's own Enter handling (TApplication.DoReturnKey on key-up) runs. }
procedure TColorGridPicksTest.TestEnterOnTheDialogsGridClosesTheDialog;
var
  d: TTyColorForm;
  g: TTyColorGrid;
begin
  if not WidgetSetReady then
  begin
    Forms.Application.Initialize;
    WidgetSetReady := True;
  end;
  d := TyBuildColorDialog('Pick', TyRGB(0, 0, 0));
  try
    d.SetBounds(-4000, -4000, d.Width, d.Height);
    d.Show;
    g := d.Swatches;
    TGridAccess(g).MouseDown(mbLeft, [], 5, 5);   // a basic colour picked, the grid focused
    TGridAccess(g).MouseUp(mbLeft, [], 5, 5);
    AssertEquals('setup: picked', 0, g.ForegroundIndex);
    if g.Perform(CN_KEYDOWN, VK_RETURN, 0) = 0 then
      g.Perform(LM_KEYDOWN, VK_RETURN, 0);
    if g.Perform(CN_KEYUP, VK_RETURN, 0) = 0 then
      g.Perform(LM_KEYUP, VK_RETURN, 0);
    AssertEquals('Enter: the default button closes the dialog', Ord(mrOK), Ord(d.ModalResult));
  finally
    d.Free;
  end;
end;

{ Red when a grid with a "No Color" cell and nothing picked reads back with that cell picked:
  Selected writes clNone for "nothing", and clNone read back picks the clNone cell. }
procedure TColorGridPicksTest.TestNothingPickedBesideANoColorCellRoundTrips;
var
  g, back: TTyColorGrid;
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    g := NewGrid([clNone, clRed, clBlue], 3);
    ms.WriteComponent(g);
    back := TTyColorGrid.Create(FForm);
    ms.Position := 0;
    ms.ReadComponent(back);
    AssertEquals('nothing picked comes back as nothing', -1, back.ForegroundIndex);
    g.ForegroundIndex := 0;
    ms.Clear;
    ms.WriteComponent(g);
    back.Free;
    back := TTyColorGrid.Create(FForm);
    ms.Position := 0;
    ms.ReadComponent(back);
    AssertEquals('the No Color cell picked comes back picked', 0, back.ForegroundIndex);
    g.ForegroundIndex := 1;
    ms.Clear;
    ms.WriteComponent(g);
    back.Free;
    back := TTyColorGrid.Create(FForm);
    ms.Position := 0;
    ms.ReadComponent(back);
    AssertEquals('red', 1, back.ForegroundIndex);
  finally
    ms.Free;
  end;
end;

{ The interior of cell AIndex (inside the selection ring): how many pixels are within 60 of
  AInk in each channel. }
function InkIn(B: TBGRABitmap; AIndex, AColumns: Integer; AInk: TBGRAPixel): Integer;
var x, y, x0, y0: Integer; px: TBGRAPixel;
begin
  Result := 0;
  x0 := (AIndex mod AColumns) * 20;
  y0 := (AIndex div AColumns) * 20;
  for y := y0 + 4 to y0 + 15 do
    for x := x0 + 4 to x0 + 15 do
    begin
      px := B.GetPixel(x, y);
      if (Abs(px.red - AInk.red) < 60) and (Abs(px.green - AInk.green) < 60)
        and (Abs(px.blue - AInk.blue) < 60) then Inc(Result);
    end;
end;

function Render(G: TTyColorGrid): TBGRABitmap;
var host: TBitmap;
begin
  host := TBitmap.Create;
  try
    host.PixelFormat := pf32bit;
    host.SetSize(G.Width, G.Height);
    host.Canvas.Brush.Color := clFuchsia;
    host.Canvas.FillRect(0, 0, G.Width, G.Height);
    G.RenderTo(host.Canvas, Rect(0, 0, G.Width, G.Height), 96);
    Result := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
end;

{ Red when the marks show with only one pick (an existing grid would change), do not show with
  two, are drawn in an ink that does not read on the swatch, or one cell that is both says FG. }
procedure TColorGridPicksTest.TestTheMarksShowWhileThereAreTwoPicks;
var
  g: TTyColorGrid;
  b, fgOnly: TBGRABitmap;
  x, y, diff: Integer;
begin
  g := NewGrid([clWhite, clBlack, clWhite, clBlack], 4);
  g.ForegroundIndex := 0;
  g.BackgroundIndex := 1;
  b := Render(g);
  try
    AssertEquals('one pick: no mark on the white cell', 0, InkIn(b, 0, 4, BGRABlack));
    AssertEquals('one pick: no mark on the black cell', 0, InkIn(b, 1, 4, BGRAWhite));
  finally
    b.Free;
  end;
  b := Render(g);
  fgOnly := nil;
  try
    g.BackgroundEnabled := True;
    fgOnly := Render(g);
    AssertTrue('two picks: the background cell is ringed too',
      b.GetPixel(21, 10) <> fgOnly.GetPixel(21, 10));
  finally
    b.Free;
    fgOnly.Free;
  end;
  b := Render(g);
  try
    AssertTrue('FG in dark ink on white', InkIn(b, 0, 4, BGRABlack) > 3);
    AssertTrue('BG in light ink on black', InkIn(b, 1, 4, BGRAWhite) > 3);
    AssertEquals('no mark on a cell nobody picked', 0, InkIn(b, 2, 4, BGRABlack));
  finally
    b.Free;
  end;
  fgOnly := Render(g);
  g.BackgroundIndex := 0;
  b := Render(g);
  try
    diff := 0;
    for y := 4 to 15 do
      for x := 4 to 15 do
        if b.GetPixel(x, y) <> fgOnly.GetPixel(x, y) then Inc(diff);
    AssertTrue('both on one cell: FB, not FG', diff > 3);
    AssertEquals('and the black cell lost its mark', 0, InkIn(b, 1, 4, BGRAWhite));
  finally
    b.Free;
    fgOnly.Free;
  end;
end;

{ Red when the focus cell is not ringed while the grid has the focus, or still is without it. }
procedure TColorGridPicksTest.TestTheFocusRingShowsWhileFocused;
var
  g: TGridAccess;
  b, plain: TBGRABitmap;
  x, y, diff: Integer;
begin
  g := TGridAccess(NewGrid([clWhite, clWhite, clWhite, clWhite], 4));
  g.FocusIndex := 2;
  plain := Render(g);
  g.HasFocus := True;
  b := Render(g);
  try
    diff := 0;
    for y := 0 to 19 do
      for x := 40 to 59 do
        if b.GetPixel(x, y) <> plain.GetPixel(x, y) then Inc(diff);
    AssertTrue('focused: cell 2 is ringed', diff > 20);
    diff := 0;
    for y := 0 to 19 do
      for x := 0 to 39 do
        if b.GetPixel(x, y) <> plain.GetPixel(x, y) then Inc(diff);
    AssertEquals('and no other cell', 0, diff);
    AssertTrue('a dark line inside it, which reads on any swatch', InkIn(b, 2, 4, BGRABlack) > 0);
  finally
    b.Free;
    plain.Free;
  end;
  { Disabled, against a disabled picture without the focus (the theme may draw a disabled grid
    differently). }
  g.Enabled := False;
  g.HasFocus := False;
  plain := Render(g);
  g.HasFocus := True;
  b := Render(g);
  try
    diff := 0;
    for y := 0 to 19 do
      for x := 40 to 59 do
        if b.GetPixel(x, y) <> plain.GetPixel(x, y) then Inc(diff);
    AssertEquals('disabled: no ring', 0, diff);
  finally
    b.Free;
    plain.Free;
  end;
end;

initialization
  RegisterTest(TColorGridPicksTest);
end.
