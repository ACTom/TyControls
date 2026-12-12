unit test.menu.columns;
{$mode objfpc}{$H+}

{ #451. The themed menus' column breaks (TTyMenuItem.Break) and automatic access keys
  (AutoHotkeys), VCL's two TMenuItem features LCL lacks.

  One view (TTyMenuView) draws every themed menu -- TTyPopupMenu, TTyImagesMenu, TTyMenuEx and
  TTyMenuBar's drop-downs -- so the column geometry is tested on the view and the wiring on each
  host. The access keys are worked out on the captions (TyAutoHotkeyCaptions), never written
  back. Everything here is headless: the geometry seams take a PPI, and the hosts are asked
  for the view they would show. }

interface

uses
  Classes, SysUtils, Types, Math, TypInfo, Controls, Forms, Graphics, Menus, LCLType, LCLVersion,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes, LMessages,
  tyControls.Types, tyControls.Controller, tyControls.Menu, tyControls.ToolBar;

type
  { The view's protected geometry, keys and paint. }
  TColumnsViewProbe = class(TTyMenuView)
  public
    function MeasureWidth(APPI: Integer): Integer;
    function MeasureHeight(APPI: Integer): Integer;
    function RowTop(AIndex, APPI: Integer): Integer;
    function RowHeight(AIndex, APPI: Integer): Integer;
    function RowAt(AX, AY, APPI: Integer): Integer;
    function RowAtY(AY, APPI: Integer): Integer;
    function RowBounds(AIndex, APPI: Integer): TRect;
    function ColumnCount(APPI: Integer): Integer;
    function ColumnOfRow(AIndex, APPI: Integer): Integer;
    procedure SetHighlight(AIndex: Integer);
    function Highlight: Integer;
    procedure Key(AKey: Word);
    procedure PaintTo(ACanvas: TCanvas; APPI: Integer);
  end;

  TColumnsPopupProbe = class(TTyMenuPopup)
  public
    function Child: TTyMenuPopup;
  end;

  TMenuColumns451Test = class(TTestCase)
  private
    FMenu: TPopupMenu;
    FView: TColumnsViewProbe;
    FOpened, FAdjacent: Integer;
    procedure OpenSub(Sender: TObject; AIndex: Integer);
    procedure Adjacent(Sender: TObject; ADelta: Integer);
    function Add(const ACaption: string; ABreak: TTyMenuBreak): TTyMenuItem;
    { A, Bbbbbbbbbbbbbbbbbbbbb | C (ABreak), D -- two columns, the first one wider. }
    procedure BuildTwoColumns(ABreak: TTyMenuBreak);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheItemPublishesBothWithVclsDefaults;
    procedure TestARowCarriesItsItemsBreak;
    procedure TestABreakStartsAColumnAtTheTop;
    procedure TestTheMenuIsAsTallAsItsTallestColumn;
    procedure TestTheColumnsSitSideBySideAGapApart;
    procedure TestEachColumnIsAsWideAsItsOwnRows;
    procedure TestOneColumnKeepsTheOldGeometry;
    procedure TestTheMouseFindsTheRowInItsColumn;
    procedure TestRightToLeftTheColumnsRunFromTheRight;
    procedure TestLeftAndRightMoveBetweenTheColumns;
    procedure TestASubmenuRowOpensBeforeTheNextColumn;
    procedure TestFromTheLastColumnRightGoesOnToTheBar;
    procedure TestUpAndDownGoThroughTheColumnsInOrder;
    procedure TestALineBeforeABreakGoes;
    procedure TestALineThatBreaksHandsItsBreakOn;
    procedure TestABarBreakDrawsALineAndABreakNone;
    procedure TestTheBreakStreamsAndReadsBack;
    procedure TestTheExMenuAndTheBarDropDownHaveColumnsToo;
    procedure TestAnotherControllerMeasuresAgain;
  end;

  TMenuAutoHotkeys451Test = class(TTestCase)
  private
    FClicks: Integer;
    procedure Clicked(Sender: TObject);
    function Run(const ACaptions: array of string): string;
  published
    procedure TestEachCaptionGetsItsFirstFreeCharacter;
    procedure TestAWrittenKeyStaysAndADuplicateIsReplaced;
    procedure TestLinesAndEmptyCaptionsAreLeftAlone;
    procedure TestTheRetryPassWinsWhenItPlacesMore;
    procedure TestDigitsAndLowerCaseCount;
    procedure TestAWrittenAmpersandIsNotAKey;
    procedure TestAKeyOutsideThePoolIsKept;
    procedure TestCjkCaptionsTakeTheirKeyAtTheEnd;
    procedure TestACjkCaptionWithLatinUsesItsOwnLetter;
    procedure TestTheTypesAreLclsWhereLclHasThem;
    procedure TestRowsGetKeysOnlyWhenAsked;
    procedure TestATyMenuItemDecidesForItsSubmenu;
    procedure TestThePopupMenuIsManualByDefaultAndPushesAutomatic;
    procedure TestASubmenuGetsTheMenusKeys;
    procedure TestTheBarsTopItemsGetKeys;
    procedure TestTheBarFollowsACaptionChange;
    procedure TestTheBarsDropDownGetsKeys;
    procedure TestTheCaptionsAreNeverChanged;
  end;

  { #450. VCL's TToolBar.Menu shows a main menu as buttons on a tool bar. TTyMenuBar is that
    bar of the menu's top items (themed drop-downs, Alt+letter, F10, Left/Right, hover
    switch); what a tool bar adds is the row it shares with tool buttons. A TTyMenuBar placed
    on a TTyToolBar is laid out in the bar's row like any other control, and the keys still
    reach it. }
  TMenuOnToolBar450Test = class(TTestCase)
  private
    FForm: TForm;
    FMenu: TMainMenu;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheMenuBarTakesItsPlaceInTheToolBarsRow;
    procedure TestAltAndTheLetterOpenTheMenuOnTheToolBar;
  end;

implementation

type
  TMenuBarProbe = class(TTyMenuBar)
  public
    function Mn(AIndex: Integer): Char;
    function Cap(AIndex: Integer): string;
  end;

function TMenuBarProbe.Mn(AIndex: Integer): Char;
begin
  Result := TopMnemonic(AIndex);
end;

function TMenuBarProbe.Cap(AIndex: Integer): string;
begin
  Result := TopCaption(AIndex);
end;

{ ---- probes ---- }

function TColumnsViewProbe.MeasureWidth(APPI: Integer): Integer;
begin Result := inherited MeasureWidth(APPI); end;
function TColumnsViewProbe.MeasureHeight(APPI: Integer): Integer;
begin Result := inherited MeasureHeight(APPI); end;
function TColumnsViewProbe.RowTop(AIndex, APPI: Integer): Integer;
begin Result := inherited RowTop(AIndex, APPI); end;
function TColumnsViewProbe.RowHeight(AIndex, APPI: Integer): Integer;
begin Result := inherited RowHeight(AIndex, APPI); end;
function TColumnsViewProbe.RowAt(AX, AY, APPI: Integer): Integer;
begin Result := inherited RowAt(AX, AY, APPI); end;
function TColumnsViewProbe.RowAtY(AY, APPI: Integer): Integer;
begin Result := inherited RowAtY(AY, APPI); end;
function TColumnsViewProbe.RowBounds(AIndex, APPI: Integer): TRect;
begin Result := inherited RowBounds(AIndex, APPI); end;
function TColumnsViewProbe.ColumnCount(APPI: Integer): Integer;
begin Result := inherited ColumnCount(APPI); end;
function TColumnsViewProbe.ColumnOfRow(AIndex, APPI: Integer): Integer;
begin Result := inherited ColumnOfRow(AIndex, APPI); end;
procedure TColumnsViewProbe.SetHighlight(AIndex: Integer);
begin inherited SetHighlight(AIndex); end;
function TColumnsViewProbe.Highlight: Integer;
begin Result := inherited Highlight; end;

procedure TColumnsViewProbe.Key(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
end;

procedure TColumnsViewProbe.PaintTo(ACanvas: TCanvas; APPI: Integer);
begin
  RenderTo(ACanvas, Rect(0, 0, Width, Height), APPI);
end;

function TColumnsPopupProbe.Child: TTyMenuPopup;
begin
  Result := ChildForTest;
end;

{ ---- columns ---- }

procedure TMenuColumns451Test.OpenSub(Sender: TObject; AIndex: Integer);
begin
  FOpened := AIndex;
end;

procedure TMenuColumns451Test.Adjacent(Sender: TObject; ADelta: Integer);
begin
  FAdjacent := ADelta;
end;

procedure TMenuColumns451Test.SetUp;
begin
  FMenu := TPopupMenu.Create(nil);
  FView := TColumnsViewProbe.Create(nil);
  FView.Font.PixelsPerInch := 96;
  FView.OnOpenSubmenu := @OpenSub;
  FView.OnNavigateAdjacentBar := @Adjacent;
  FOpened := -1;
  FAdjacent := 0;
end;

procedure TMenuColumns451Test.TearDown;
begin
  FreeAndNil(FView);
  FreeAndNil(FMenu);
end;

function TMenuColumns451Test.Add(const ACaption: string; ABreak: TTyMenuBreak): TTyMenuItem;
begin
  Result := TTyMenuItem.Create(FMenu);
  Result.Caption := ACaption;
  Result.Break := ABreak;
  FMenu.Items.Add(Result);
end;

procedure TMenuColumns451Test.BuildTwoColumns(ABreak: TTyMenuBreak);
begin
  Add('A', mbNone);
  Add('Bbbbbbbbbbbbbbbbbbbbb', mbNone);
  Add('C', ABreak);
  Add('D', mbNone);
  FView.SetRows(TyBuildMenuRows(FMenu.Items));
  FView.Width := FView.MeasureWidth(96);
  FView.Height := FView.MeasureHeight(96);
end;

{ Red when TTyMenuItem loses either property, or its constructor's AutoHotkeys is not the
  declared maParent. }
procedure TMenuColumns451Test.TestTheItemPublishesBothWithVclsDefaults;
var
  it: TTyMenuItem;
begin
  it := Add('A', mbNone);
  AssertTrue('Break is published', IsPublishedProp(it, 'Break'));
  AssertTrue('AutoHotkeys is published', IsPublishedProp(it, 'AutoHotkeys'));
  AssertTrue('Break defaults to mbNone', it.Break = mbNone);
  AssertTrue('AutoHotkeys defaults to maParent', it.AutoHotkeys = maParent);
  AssertEquals('the declared default is the constructor''s', Ord(maParent),
    GetPropInfo(it, 'AutoHotkeys')^.Default);
  AssertEquals('Break''s declared default', Ord(mbNone), GetPropInfo(it, 'Break')^.Default);
end;

{ Red when the row builder does not read the item's Break. }
procedure TMenuColumns451Test.TestARowCarriesItsItemsBreak;
var
  rows: TTyMenuRowArray;
begin
  Add('A', mbNone);
  Add('B', mbBarBreak);
  rows := TyBuildMenuRows(FMenu.Items);
  AssertTrue('no break on A', rows[0].ColumnBreak = mbNone);
  AssertTrue('B''s bar break', rows[1].ColumnBreak = mbBarBreak);
end;

{ Red when a row's top counts the rows of the columns before it. }
procedure TMenuColumns451Test.TestABreakStartsAColumnAtTheTop;
begin
  BuildTwoColumns(mbBreak);
  AssertEquals('two columns', 2, FView.ColumnCount(96));
  AssertEquals('A in the first', 0, FView.ColumnOfRow(1, 96));
  AssertEquals('C in the second', 1, FView.ColumnOfRow(2, 96));
  AssertEquals('C starts at the top, beside A', FView.RowTop(0, 96), FView.RowTop(2, 96));
  AssertEquals('D under C', FView.RowTop(1, 96), FView.RowTop(3, 96));
end;

{ Red when the height still adds every row. }
procedure TMenuColumns451Test.TestTheMenuIsAsTallAsItsTallestColumn;
var
  one: Integer;
begin
  Add('A', mbNone);
  Add('B', mbNone);
  FView.SetRows(TyBuildMenuRows(FMenu.Items));
  one := FView.MeasureHeight(96);
  Add('C', mbBreak);
  Add('D', mbNone);
  FView.SetRows(TyBuildMenuRows(FMenu.Items));
  AssertEquals('four rows in two columns of two: the height of two', one,
    FView.MeasureHeight(96));
end;

{ The content width of a one-column menu of ACaptions alone: its width less an empty menu's
  (the padding). }
function OwnWidth(const ACaptions: array of string): Integer;
var
  pm: TPopupMenu;
  v: TColumnsViewProbe;
  i, pad: Integer;
begin
  pm := TPopupMenu.Create(nil);
  v := TColumnsViewProbe.Create(nil);
  try
    v.Font.PixelsPerInch := 96;
    pad := v.MeasureWidth(96);
    for i := 0 to High(ACaptions) do
      pm.Items.Add(NewItem(ACaptions[i], 0, False, True, nil, 0, ''));
    v.SetRows(TyBuildMenuRows(pm.Items));
    Result := v.MeasureWidth(96) - pad;
  finally
    v.Free;
    pm.Free;
  end;
end;

{ Red when the second column does not start a gap (the separator's slot) after the first, or
  the menu's width leaves the gap out. }
procedure TMenuColumns451Test.TestTheColumnsSitSideBySideAGapApart;
var
  a, c: TRect;
  pad: Integer;
begin
  BuildTwoColumns(mbBreak);
  a := FView.RowBounds(0, 96);
  c := FView.RowBounds(2, 96);
  AssertEquals('one row high, side by side', a.Top, c.Top);
  AssertEquals('a gap of the separator''s slot (7)', 7, c.Left - a.Right);
  pad := FView.MeasureWidth(96) - c.Right + a.Left;   // the paddings, left and right
  AssertEquals('the width is both columns, the gap and the padding',
    OwnWidth(['A', 'Bbbbbbbbbbbbbbbbbbbbb']) + 7 + OwnWidth(['C', 'D']) + pad,
    FView.MeasureWidth(96));
end;

{ Red when a column takes the widest row of the menu, not of its own. }
procedure TMenuColumns451Test.TestEachColumnIsAsWideAsItsOwnRows;
var
  a, c: TRect;
begin
  BuildTwoColumns(mbBreak);
  a := FView.RowBounds(0, 96);
  c := FView.RowBounds(2, 96);
  AssertEquals('the first column is the width of its own rows',
    OwnWidth(['A', 'Bbbbbbbbbbbbbbbbbbbbb']), a.Right - a.Left);
  AssertEquals('so is the second', OwnWidth(['C', 'D']), c.Right - c.Left);
  AssertTrue('and they differ', (a.Right - a.Left) > (c.Right - c.Left) + 40);
end;

{ Red when a menu with no break moves: its rows span the view inside the padding (a view
  opened wider than it measures included), and its height is every row. }
procedure TMenuColumns451Test.TestOneColumnKeepsTheOldGeometry;
var
  r0, r: TRect;
  w, h1: Integer;
begin
  Add('A', mbNone);
  FView.SetRows(TyBuildMenuRows(FMenu.Items));
  h1 := FView.MeasureHeight(96);
  Add('Bbbbbbbbbbbbbbbbbbbbb', mbNone);
  Add('C', mbNone);
  FView.SetRows(TyBuildMenuRows(FMenu.Items));
  AssertEquals('one column', 1, FView.ColumnCount(96));
  AssertEquals('C under B', FView.RowTop(1, 96) + FView.RowHeight(1, 96), FView.RowTop(2, 96));
  AssertEquals('two more rows, two rows taller', h1 + 2 * FView.RowHeight(0, 96),
    FView.MeasureHeight(96));
  w := FView.MeasureWidth(96);
  FView.Width := w;
  r0 := FView.RowBounds(0, 96);
  FView.Width := w + 50;   // opened under a wide bar cell
  r := FView.RowBounds(0, 96);
  AssertEquals('the row starts where it did', r0.Left, r.Left);
  AssertEquals('and reaches the right padding of the wider view', r0.Right + 50, r.Right);
end;

{ Red when the hit test reads y alone. }
procedure TMenuColumns451Test.TestTheMouseFindsTheRowInItsColumn;
var
  a, c: TRect;
begin
  BuildTwoColumns(mbBreak);
  a := FView.RowBounds(0, 96);
  c := FView.RowBounds(2, 96);
  AssertEquals('over A', 0, FView.RowAt((a.Left + a.Right) div 2, a.Top + 1, 96));
  AssertEquals('over C, at A''s height', 2, FView.RowAt((c.Left + c.Right) div 2, c.Top + 1, 96));
  AssertEquals('the first column for RowAtY', 0, FView.RowAtY(a.Top + 1, 96));
end;

{ Red when the columns do not mirror, or the hit test does not mirror with them. }
procedure TMenuColumns451Test.TestRightToLeftTheColumnsRunFromTheRight;
var
  a, c: TRect;
begin
  FView.BiDiMode := bdRightToLeft;
  BuildTwoColumns(mbBreak);
  a := FView.RowBounds(0, 96);
  c := FView.RowBounds(2, 96);
  AssertTrue('the second column is left of the first', c.Right < a.Left);
  AssertEquals('over C', 2, FView.RowAt((c.Left + c.Right) div 2, c.Top + 1, 96));
  AssertEquals('over A', 0, FView.RowAt((a.Left + a.Right) div 2, a.Top + 1, 96));
end;

{ Red when Right / Left do not move between the columns. }
procedure TMenuColumns451Test.TestLeftAndRightMoveBetweenTheColumns;
begin
  BuildTwoColumns(mbBreak);
  FView.SetHighlight(1);
  FView.Key(VK_RIGHT);
  AssertEquals('Right: the next column''s first row', 2, FView.Highlight);
  AssertEquals('not the bar', 0, FAdjacent);
  FView.SetHighlight(3);
  FView.Key(VK_LEFT);
  AssertEquals('Left: the previous column''s first row', 0, FView.Highlight);
  FView.BiDiMode := bdRightToLeft;
  FView.Key(VK_LEFT);
  AssertEquals('mirrored, Left goes on to the next column', 2, FView.Highlight);
end;

{ Red when Right moves to the next column from a submenu row instead of opening it. }
procedure TMenuColumns451Test.TestASubmenuRowOpensBeforeTheNextColumn;
var
  sub: TTyMenuItem;
begin
  sub := Add('Sub', mbNone);
  sub.Add(NewItem('x', 0, False, True, nil, 0, ''));
  Add('C', mbBreak);
  FView.SetRows(TyBuildMenuRows(FMenu.Items));
  FView.SetHighlight(0);
  FView.Key(VK_RIGHT);
  AssertEquals('the submenu opened', 0, FOpened);
  AssertEquals('the highlight stayed', 0, FView.Highlight);
end;

{ Red when the last column (or the first, going back) does not go on as one column does. }
procedure TMenuColumns451Test.TestFromTheLastColumnRightGoesOnToTheBar;
begin
  BuildTwoColumns(mbBreak);
  FView.SetHighlight(2);
  FView.Key(VK_RIGHT);
  AssertEquals('on to the next top of the bar', 1, FAdjacent);
  AssertEquals('the highlight stayed', 2, FView.Highlight);
end;

{ Up and Down are the order of the items, across the columns, as on Windows. }
procedure TMenuColumns451Test.TestUpAndDownGoThroughTheColumnsInOrder;
begin
  BuildTwoColumns(mbBreak);
  FView.SetHighlight(1);
  FView.Key(VK_DOWN);
  AssertEquals('from the bottom of the first column to the top of the second', 2, FView.Highlight);
  FView.Key(VK_UP);
  AssertEquals('and back', 1, FView.Highlight);
end;

{ Red when a line that ends a column is kept (it would be drawn at the column's foot). }
procedure TMenuColumns451Test.TestALineBeforeABreakGoes;
var
  rows: TTyMenuRowArray;
begin
  Add('A', mbNone);
  FMenu.Items.Add(NewLine);
  Add('B', mbBreak);
  rows := TyBuildMenuRows(FMenu.Items);
  AssertEquals('A and B', 2, Length(rows));
  AssertTrue('B still breaks', rows[1].ColumnBreak = mbBreak);
end;

{ Red when a line at a column's top is kept, or goes and takes its break with it. }
procedure TMenuColumns451Test.TestALineThatBreaksHandsItsBreakOn;
var
  rows: TTyMenuRowArray;
  line: TTyMenuItem;
begin
  Add('A', mbNone);
  line := Add('-', mbBarBreak);
  AssertTrue('setup: a line', line.IsLine);
  Add('B', mbNone);
  rows := TyBuildMenuRows(FMenu.Items);
  AssertEquals('A and B', 2, Length(rows));
  AssertTrue('B carries the line''s bar break', rows[1].ColumnBreak = mbBarBreak);
end;

{ Red when mbBarBreak draws no line, or mbBreak draws one. }
procedure TMenuColumns451Test.TestABarBreakDrawsALineAndABreakNone;
const
  Css = 'TyMenuView { background: #FFFFFF; border-width: 0; border-radius: 0; padding: 4px; }'
    + ' TyMenuItem { background: #FFFFFF; color: #000000; border-color: #FF0000; padding: 2px 6px;'
    + ' font-size: 12px; }';
var
  ctl: TTyStyleController;

  function RedInGap(ABreak: TTyMenuBreak): Integer;
  var
    bmp: TBitmap;
    img: TBGRABitmap;
    a, c: TRect;
    x, y: Integer;
    p: TBGRAPixel;
  begin
    Result := 0;
    FMenu.Items.Clear;
    BuildTwoColumns(ABreak);
    a := FView.RowBounds(0, 96);
    c := FView.RowBounds(2, 96);
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf32bit;
      bmp.SetSize(FView.Width, FView.Height);
      FView.PaintTo(bmp.Canvas, 96);
      img := TBGRABitmap.Create(bmp);
      try
        for x := a.Right to c.Left - 1 do
        begin
          y := FView.Height div 2;
          p := img.GetPixel(x, y);
          if (p.red > 200) and (p.green < 80) and (p.blue < 80) then Inc(Result);
        end;
      finally
        img.Free;
      end;
    finally
      bmp.Free;
    end;
  end;

begin
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss(Css);
    FView.Controller := ctl;
    AssertEquals('a bar break: one line in the gap', 1, RedInGap(mbBarBreak));
    AssertEquals('a plain break: none', 0, RedInGap(mbBreak));
  finally
    FView.Controller := nil;
    ctl.Free;
  end;
end;

{ Red when TTyMenuItem is not registered for streaming, or Break does not stream. }
procedure TMenuColumns451Test.TestTheBreakStreamsAndReadsBack;
var
  src, dst: TTyPopupMenu;
  it: TTyMenuItem;
  ms: TMemoryStream;
begin
  src := TTyPopupMenu.Create(nil);
  dst := nil;
  ms := TMemoryStream.Create;
  try
    it := TTyMenuItem.Create(src);
    it.Name := 'ItemA';
    it.Caption := 'A';
    src.Items.Add(it);
    it := TTyMenuItem.Create(src);
    it.Name := 'ItemB';
    it.Caption := 'B';
    it.Break := mbBarBreak;
    it.AutoHotkeys := maManual;
    src.Items.Add(it);
    ms.WriteComponent(src);
    ms.Position := 0;
    dst := TTyPopupMenu.Create(nil);
    ms.ReadComponent(dst);
    AssertEquals('two items read', 2, dst.Items.Count);
    AssertTrue('as TTyMenuItem', dst.Items[1] is TTyMenuItem);
    AssertTrue('the break read back', TTyMenuItem(dst.Items[1]).Break = mbBarBreak);
    AssertTrue('and AutoHotkeys', TTyMenuItem(dst.Items[1]).AutoHotkeys = maManual);
    AssertTrue('the default stayed', TTyMenuItem(dst.Items[0]).AutoHotkeys = maParent);
  finally
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

{ Red when a host's renderer does not get the break: the Ex menu's view, and the bar's
  drop-down. }
procedure TMenuColumns451Test.TestTheExMenuAndTheBarDropDownHaveColumnsToo;
var
  ex: TTyMenuEx;
  it: TTyMenuItem;
  mm: TMainMenu;
  top: TMenuItem;
  bar: TTyMenuBar;
  i: Integer;
begin
  ex := TTyMenuEx.Create(nil);
  try
    for i := 0 to 3 do
    begin
      it := TTyMenuItem.Create(ex);
      it.Caption := 'Item' + IntToStr(i);
      if i = 2 then it.Break := mbBreak;
      ex.Items.Add(it);
    end;
    AssertEquals('the Ex menu shows two columns', 2,
      TColumnsViewProbe(ex.RendererForTest.ViewForTest).ColumnCount(96));
  finally
    ex.Free;
  end;
  mm := TMainMenu.Create(nil);
  bar := TTyMenuBar.Create(nil);
  try
    top := TMenuItem.Create(mm);
    top.Caption := 'File';
    mm.Items.Add(top);
    for i := 0 to 3 do
    begin
      it := TTyMenuItem.Create(mm);
      it.Caption := 'Item' + IntToStr(i);
      if i = 2 then it.Break := mbBarBreak;
      top.Add(it);
    end;
    bar.Menu := mm;
    bar.OpenTopForTest(0);
    AssertEquals('the bar''s drop-down shows two columns', 2,
      TColumnsViewProbe(bar.PopupForTest.ViewForTest).ColumnCount(96));
  finally
    bar.Free;
    mm.Free;
  end;
end;

{ The column widths are cached with the row heights. Two controllers' models can share a
  ThemeVersion (each counts its own loads); a view handed another one -- the popup host sets it
  after the rows are built -- must not keep the first one's sizes. Red when the cache is keyed
  by the version alone. }
procedure TMenuColumns451Test.TestAnotherControllerMeasuresAgain;
var
  a, b: TTyStyleController;
  wa, wb: Integer;
begin
  a := TTyStyleController.Create(nil);
  b := TTyStyleController.Create(nil);
  try
    a.LoadThemeCss('TyMenuItem { padding: 2px 4px; font-size: 12px; }');
    b.LoadThemeCss('TyMenuItem { padding: 2px 40px; font-size: 12px; }');
    AssertEquals('setup: one version each', a.Model.ThemeVersion, b.Model.ThemeVersion);
    Add('A', mbNone);
    Add('B', mbBreak);
    FView.Controller := a;
    FView.SetRows(TyBuildMenuRows(FMenu.Items));
    wa := FView.MeasureWidth(96);
    FView.Controller := b;
    wb := FView.MeasureWidth(96);
    AssertEquals('two columns, 72 px more padding each', wa + 2 * 72, wb);
  finally
    FView.Controller := nil;
    b.Free;
    a.Free;
  end;
end;

{ ---- access keys ---- }

function TMenuAutoHotkeys451Test.Run(const ACaptions: array of string): string;
var
  r: TStringArray;
  i: Integer;
begin
  r := TyAutoHotkeyCaptions(ACaptions);
  Result := '';
  for i := 0 to High(r) do
  begin
    if i > 0 then Result := Result + '|';
    Result := Result + r[i];
  end;
end;

{ Red when the search does not take the first free character, or lets two share one. }
procedure TMenuAutoHotkeys451Test.TestEachCaptionGetsItsFirstFreeCharacter;
begin
  AssertEquals('&Open|O&ptions|&Exit', Run(['Open', 'Options', 'Exit']));
end;

{ Red when a written key is moved, or a duplicate one is kept. }
procedure TMenuAutoHotkeys451Test.TestAWrittenKeyStaysAndADuplicateIsReplaced;
begin
  AssertEquals('&File|F&ormat|&Edit', Run(['&File', '&Format', 'Edit']));
  AssertEquals('a written key that is free is kept', 'E&xit|&Edit', Run(['E&xit', 'Edit']));
end;

procedure TMenuAutoHotkeys451Test.TestLinesAndEmptyCaptionsAreLeftAlone;
begin
  AssertEquals('-||&A', Run(['-', '', 'A']));
end;

{ VCL's retry: 'AB' takes A and 'A' finds nothing; tried first, 'A' takes A and 'AB' takes B.
  Red when there is no retry, or a pass that places more does not win. }
procedure TMenuAutoHotkeys451Test.TestTheRetryPassWinsWhenItPlacesMore;
begin
  AssertEquals('A&B|&A', Run(['AB', 'A']));
  { Every pass places two of the three; the first stays (a later pass must place MORE to
    replace it, as VCL's LDid.Count > LBestCount). The last pass would give 'AB|&B|&A'. }
  AssertEquals('a pass that places no more does not win', '&AB|&B|A', Run(['AB', 'B', 'A']));
end;

procedure TMenuAutoHotkeys451Test.TestDigitsAndLowerCaseCount;
begin
  AssertEquals('&1st|&abc|a&Bc', Run(['1st', 'abc', 'aBc']));
end;

{ Red when '&&' (a written ampersand) is taken for a key or stripped. }
procedure TMenuAutoHotkeys451Test.TestAWrittenAmpersandIsNotAKey;
begin
  AssertEquals('&Save && Close', Run(['Save && Close']));
  AssertEquals('a duplicate key goes and the written one stays', '&Save|S&ync && Close',
    Run(['&Save', '&Sync && Close']));
end;

{ A key that is not 0-9 or A-Z is kept as written and takes nothing from the pool. }
procedure TMenuAutoHotkeys451Test.TestAKeyOutsideThePoolIsKept;
begin
  AssertEquals('&'#$C3#$89'tat|&Etat', Run(['&'#$C3#$89'tat', 'Etat']));
end;

{ Red when a CJK caption gets nothing, or its key inline, or not from the end of the pool in
  VCL's order. VCL builds its to-do list with InsertObject(0) and keeps the captions that found
  nothing in that list's order, then hands out the pool's end to them from the front of it: the
  LOWEST such caption gets Z, the one above it Y. }
procedure TMenuAutoHotkeys451Test.TestCjkCaptionsTakeTheirKeyAtTheEnd;
const
  File_ = #$E6#$96#$87#$E4#$BB#$B6;   // 文件
  Edit_ = #$E7#$BC#$96#$E8#$BE#$91;   // 编辑
begin
  AssertEquals(File_ + '(&Y)|' + Edit_ + '(&Z)|&Open', Run([File_, Edit_, 'Open']));
  AssertEquals('before the dots', File_ + '(&Z)...', Run([File_ + '...']));
  AssertEquals('a duplicate "(&F)" goes whole', File_ + '(&F)|' + Edit_ + '(&Z)',
    Run([File_ + '(&F)', Edit_ + '(&F)']));
end;

procedure TMenuAutoHotkeys451Test.TestACjkCaptionWithLatinUsesItsOwnLetter;
const
  Open_ = #$E6#$89#$93#$E5#$BC#$80;   // 打开
begin
  AssertEquals(Open_ + ' File(&F)...', Run([Open_ + ' File...']));
end;

procedure TMenuAutoHotkeys451Test.TestTheTypesAreLclsWhereLclHasThem;
begin
  {$IF LCL_FULLVERSION >= 4000000}
  AssertTrue('the flag is Menus.TMenuAutoFlag',
    TypeInfo(TTyMenuAutoFlag) = TypeInfo(Menus.TMenuAutoFlag));
  AssertTrue('the item flag is Menus.TMenuItemAutoFlag',
    TypeInfo(TTyMenuItemAutoFlag) = TypeInfo(Menus.TMenuItemAutoFlag));
  {$ELSE}
  AssertEquals('three item flags', 2, Ord(High(TTyMenuItemAutoFlag)));
  {$ENDIF}
end;

{ Red when the row builder gives keys without being asked, or not when asked. }
procedure TMenuAutoHotkeys451Test.TestRowsGetKeysOnlyWhenAsked;
var
  pm: TPopupMenu;
  rows: TTyMenuRowArray;
begin
  pm := TPopupMenu.Create(nil);
  try
    pm.Items.Add(NewItem('Open', 0, False, True, nil, 0, ''));
    pm.Items.Add(NewItem('Options', 0, False, True, nil, 0, ''));
    rows := TyBuildMenuRows(pm.Items, False, False);
    AssertEquals('not asked: no key', #0, rows[0].Mnemonic);
    rows := TyBuildMenuRows(pm.Items, False, True);
    AssertEquals('asked: O', 'O', rows[0].Mnemonic);
    AssertEquals('and P', 'P', rows[1].Mnemonic);
    AssertEquals('the display has no ampersand', 'Options', rows[1].Display);
    AssertEquals('the underline is under the p', 2, rows[1].MnemonicPos);
  finally
    pm.Free;
  end;
end;

{ Red when a TTyMenuItem's own AutoHotkeys does not decide for its submenu. }
procedure TMenuAutoHotkeys451Test.TestATyMenuItemDecidesForItsSubmenu;
var
  pm: TPopupMenu;
  outer, inner: TTyMenuItem;
begin
  pm := TPopupMenu.Create(nil);
  try
    outer := TTyMenuItem.Create(pm);
    pm.Items.Add(outer);
    inner := TTyMenuItem.Create(pm);
    outer.Add(inner);
    AssertFalse('maParent all the way: the menu''s manual', TyMenuAutoHotkeysOn(inner, False));
    AssertTrue('maParent all the way: the menu''s automatic', TyMenuAutoHotkeysOn(inner, True));
    outer.AutoHotkeys := maAutomatic;
    AssertTrue('the outer item turns it on below it', TyMenuAutoHotkeysOn(inner, False));
    inner.AutoHotkeys := maManual;
    AssertFalse('the inner item turns it off for its own', TyMenuAutoHotkeysOn(inner, True));
  finally
    pm.Free;
  end;
end;

procedure TMenuAutoHotkeys451Test.Clicked(Sender: TObject);
begin
  Inc(FClicks);
end;

{ Red when TTyPopupMenu's default is not maManual, or maAutomatic does not reach the rows its
  view shows: the O key chooses Open only when the view's rows have that key. }
procedure TMenuAutoHotkeys451Test.TestThePopupMenuIsManualByDefaultAndPushesAutomatic;
var
  pm: TTyImagesMenu;
  v: TColumnsViewProbe;
begin
  FClicks := 0;
  pm := TTyImagesMenu.Create(nil);
  try
    AssertTrue('maManual', pm.AutoHotkeys = maManual);
    AssertTrue('published', IsPublishedProp(pm, 'AutoHotkeys'));
    AssertEquals('declared default maManual', Ord(maManual),
      GetPropInfo(pm, 'AutoHotkeys')^.Default);
    pm.Items.Add(NewItem('Open', 0, False, True, @Clicked, 0, ''));
    v := TColumnsViewProbe(pm.RendererForTest.ViewForTest);
    v.Key(VK_O);
    AssertEquals('manual: O chooses nothing', 0, FClicks);
    pm.AutoHotkeys := maAutomatic;
    v := TColumnsViewProbe(pm.RendererForTest.ViewForTest);
    v.Key(VK_O);
    AssertEquals('automatic: O chooses Open', 1, FClicks);
  finally
    pm.Free;
  end;
end;

{ Red when the popup does not hand AutoHotkeys to the submenu it opens. }
procedure TMenuAutoHotkeys451Test.TestASubmenuGetsTheMenusKeys;
var
  pm: TPopupMenu;
  sub: TMenuItem;
  p: TColumnsPopupProbe;
begin
  pm := TPopupMenu.Create(nil);
  p := TColumnsPopupProbe.Create(nil);
  try
    sub := NewSubMenu('Recent', 0, '', [NewItem('one', 0, False, True, nil, 0, '')]);
    pm.Items.Add(sub);
    p.AutoHotkeys := True;
    p.SetRoot(pm.Items);
    p.ActivateRowForTest(0);
    AssertTrue('a child opened', p.Child <> nil);
    AssertTrue('with the menu''s access keys', p.Child.AutoHotkeys);
  finally
    p.Free;
    pm.Free;
  end;
end;

{ Red when the bar's top items do not get keys under maAutomatic, or get them under maManual. }
procedure TMenuAutoHotkeys451Test.TestTheBarsTopItemsGetKeys;
var
  mm: TMainMenu;
  bar: TMenuBarProbe;
begin
  mm := TMainMenu.Create(nil);
  bar := TMenuBarProbe.Create(nil);
  try
    mm.Items.Add(NewSubMenu('File', 0, '', [NewItem('x', 0, False, True, nil, 0, '')]));
    mm.Items.Add(NewSubMenu('Format', 0, '', [NewItem('y', 0, False, True, nil, 0, '')]));
    bar.Menu := mm;
    AssertTrue('maManual by default', bar.AutoHotkeys = maManual);
    AssertEquals('manual: no key', #0, bar.Mn(0));
    bar.AutoHotkeys := maAutomatic;
    AssertEquals('File: F', 'F', bar.Mn(0));
    AssertEquals('Format: O', 'O', bar.Mn(1));
    AssertEquals('the caption shows no ampersand', 'Format', bar.Cap(1));
  finally
    bar.Free;
    mm.Free;
  end;
end;

{ Red when the bar keeps the keys worked out for captions that have changed. }
procedure TMenuAutoHotkeys451Test.TestTheBarFollowsACaptionChange;
var
  mm: TMainMenu;
  bar: TMenuBarProbe;
begin
  mm := TMainMenu.Create(nil);
  bar := TMenuBarProbe.Create(nil);
  try
    mm.Items.Add(NewSubMenu('File', 0, '', [NewItem('x', 0, False, True, nil, 0, '')]));
    mm.Items.Add(NewSubMenu('Format', 0, '', [NewItem('y', 0, False, True, nil, 0, '')]));
    bar.Menu := mm;
    bar.AutoHotkeys := maAutomatic;
    AssertEquals('setup', 'O', bar.Mn(1));
    mm.Items[0].Caption := 'Project';
    AssertEquals('Format takes its F now', 'F', bar.Mn(1));
  finally
    bar.Free;
    mm.Free;
  end;
end;

{ Red when the bar does not hand AutoHotkeys to the drop-down it opens. }
procedure TMenuAutoHotkeys451Test.TestTheBarsDropDownGetsKeys;
var
  mm: TMainMenu;
  bar: TTyMenuBar;
begin
  mm := TMainMenu.Create(nil);
  bar := TTyMenuBar.Create(nil);
  try
    mm.Items.Add(NewSubMenu('File', 0, '', [NewItem('Open', 0, False, True, nil, 0, '')]));
    bar.Menu := mm;
    bar.OpenTopForTest(0);
    AssertFalse('manual', bar.PopupForTest.AutoHotkeys);
    bar.AutoHotkeys := maAutomatic;
    bar.OpenTopForTest(0);
    AssertTrue('automatic', bar.PopupForTest.AutoHotkeys);
  finally
    bar.Free;
    mm.Free;
  end;
end;

{ The access keys are the display's: a menu that gets them saves what it loaded. }
procedure TMenuAutoHotkeys451Test.TestTheCaptionsAreNeverChanged;
var
  pm: TPopupMenu;
  mm: TMainMenu;
  bar: TMenuBarProbe;
begin
  pm := TPopupMenu.Create(nil);
  mm := TMainMenu.Create(nil);
  bar := TMenuBarProbe.Create(nil);
  try
    pm.Items.Add(NewItem('Open', 0, False, True, nil, 0, ''));
    TyBuildMenuRows(pm.Items, False, True);
    AssertEquals('the item''s caption', 'Open', pm.Items[0].Caption);
    mm.Items.Add(NewSubMenu('File', 0, '', [NewItem('x', 0, False, True, nil, 0, '')]));
    bar.Menu := mm;
    bar.AutoHotkeys := maAutomatic;
    AssertEquals('setup', 'F', bar.Mn(0));
    AssertEquals('the top item''s caption', 'File', mm.Items[0].Caption);
  finally
    bar.Free;
    mm.Free;
    pm.Free;
  end;
end;

{ ---- #450: a menu bar on a tool bar ---- }

type
  TToolBar450Probe = class(TTyToolBar)
  public
    procedure ForceLayout;
  end;

  TMenuBar450Probe = class(TTyMenuBar)
  public
    function Fit: Integer;
  end;

  TForm450Crack = class(TForm);

procedure TToolBar450Probe.ForceLayout;
var
  dummy: TRect;
begin
  dummy := ClientRect;
  AlignControls(nil, dummy);
end;

function TMenuBar450Probe.Fit: Integer;
begin
  Result := FitWidth(Font.PixelsPerInch);
end;

procedure TMenuOnToolBar450Test.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 300);
  FMenu := TMainMenu.Create(FForm);
  FMenu.Items.Add(NewSubMenu('&File', 0, '', [NewItem('Open', 0, False, True, nil, 0, '')]));
  FMenu.Items.Add(NewSubMenu('&Edit', 0, '', [NewItem('Copy', 0, False, True, nil, 0, '')]));
end;

procedure TMenuOnToolBar450Test.TearDown;
begin
  FreeAndNil(FForm);
end;

{ The menu's cells first, then the tool buttons, in one row. Red when the bar does not lay a
  menu bar out as one of its tools (its own width, centred in the row). }
procedure TMenuOnToolBar450Test.TestTheMenuBarTakesItsPlaceInTheToolBarsRow;
var
  bar: TToolBar450Probe;
  mb: TMenuBar450Probe;
  b: TTyToolButton;
  ppi: Integer;
begin
  bar := TToolBar450Probe.Create(FForm);
  bar.Parent := FForm;
  bar.Align := alNone;
  bar.SetBounds(0, 0, 500, 30);
  mb := TMenuBar450Probe.Create(FForm);
  mb.Parent := bar;
  mb.Menu := FMenu;
  mb.AutoSizeWidth := True;
  b := TTyToolButton.Create(FForm);
  b.Parent := bar;
  b.Caption := 'Go';
  bar.ForceLayout;
  ppi := bar.Font.PixelsPerInch;
  AssertEquals('the menu is as wide as its cells', mb.Fit, mb.Width);
  AssertEquals('it starts the row at the indent', MulDiv(bar.Indent, ppi, 96), mb.Left);
  AssertEquals('the tool button follows it', mb.Left + mb.Width + MulDiv(bar.ButtonSpacing, ppi, 96),
    b.Left);
  AssertTrue('in the same row', Abs((mb.Top + mb.Height div 2) - (b.Top + b.Height div 2)) <= 1);
end;

{ Red when Alt+F no longer reaches a menu bar that sits on a tool bar (the form's DialogChar
  goes through the bar to it). }
procedure TMenuOnToolBar450Test.TestAltAndTheLetterOpenTheMenuOnTheToolBar;
var
  bar: TTyToolBar;
  mb: TTyMenuBar;
  msg: TLMKey;
begin
  bar := TTyToolBar.Create(FForm);
  bar.Parent := FForm;
  mb := TTyMenuBar.Create(FForm);
  mb.Parent := bar;
  mb.Menu := FMenu;
  msg := Default(TLMKey);
  msg.Msg := LM_SYSCHAR;
  msg.CharCode := Ord('e');
  msg.KeyData := $20000000;   // Alt held (KeyDataToShiftState's ALT_MASK)
  AssertTrue('the form took Alt+E', TForm450Crack(FForm).DialogChar(msg));
  AssertEquals('Edit opened', 1, mb.OpenIndexForTest);
end;

initialization
  RegisterTest(TMenuColumns451Test);
  RegisterTest(TMenuAutoHotkeys451Test);
  RegisterTest(TMenuOnToolBar450Test);
end.
