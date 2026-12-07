unit test.grid.tree3;
{$mode objfpc}{$H+}
{ The grid's tree column, batch 3: node icons and tri-state check boxes (#357), and the
  parents' subtotals, on the parent rows or in footer rows (#358).

  Most trees here are TREE7, levels read from column 1 as in test.grid.tree:
    row 0 A      level 0      column 2: ''
    row 1 A1     level 1                '100'
    row 2 A1a    level 2                '10'
    row 3 A1b    level 2                '20'
    row 4 A2     level 1                '5'
    row 5 B      level 0                ''
    row 6 B1     level 1                '7'
  so A's descendants total 135, A1's 30 and B's 7. }
interface
uses
  Classes, SysUtils, Types, Math, Graphics, Controls, Forms, LCLType, StdCtrls, ImgList,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.TreeView, tyControls.BuiltinThemes, tyControls.Painter,
  tyControls.ImageCollection, tyControls.IconFont, tyControls.Grid.Layout,
  test.grid.tree;

type
  { Opens what the tests need of the grid. }
  TTree3Grid = class(TTreeGrid)
  public
    { the left edge of row ARow's text in its tree cell, as RenderCells uses it }
    function TextLeft(ARow: Integer): Integer;
    function RowNumber(APos: Integer): Integer;
    function ShowsNumber(APos: Integer): Boolean;
  public
    { how often a cell of column 2 was read }
    Col2Reads: Integer;
    function GetCellText(ACol, ARow: Integer): string; override;
  end;

  { a root to read form fragments into }
  TTree3HostForm = class(TForm)
  published
    Grid: TTree3Grid;
    Pics: TTyVirtualImageList;
  end;

  { the tree view, for the box it draws }
  TTv3Access = class(TTyTreeView)
  public
    function RenderBmp: TBGRABitmap;
  end;

  TTyGridTree3Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FG: TTree3Grid;
    FColl: TTyImageCollection;
    FList: TTyVirtualImageList;
    FFont: TTyIconFont;
    FLog: string;
    FRefuse: Integer;          { the row OnNodeChecking refuses, -1 none }
    FStateInEvent: string;     { the check states OnNodeChecked saw }
    FImageAsks: Integer;
    FAggLog: string;
    FHostVals: array of string;   { what OnGetCellText answers for column 2 }
    procedure HostText(Sender: TObject; ACol, ARow: Integer; var AText: string);
    procedure LevelFromCell(Sender: TObject; ARow: Integer; var ALevel: Integer);
    { TREE7, tree in column 0, levels in column 1, values in column 2; column 3 'x' }
    function  MakeTree7: TTree3Grid;
    function  MakeTree(const ALevels: array of Integer): TTree3Grid;
    { every row's check state: u, c or m }
    function  Checks: string;
    { the display positions: d<row>, f<node> for a tree footer, g for a group row }
    function  Kinds: string;
    function  Col2: TTyGridColumn;
    procedure MakeList;
    procedure ImageOfRow(Sender: TObject; ARow: Integer; var AImageIndex: Integer;
      var AImageName: string);
    procedure NodeChecking(Sender: TObject; ARow: Integer; var AAllow: Boolean);
    procedure NodeChecked(Sender: TObject; ARow: Integer);
    procedure CustomAgg(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
    procedure FooterTextOf(Sender: TObject; ACol, AGroupIndex: Integer; var AText: string);
    procedure ReverseRows(Sender: TObject; ACol, ARow1, ARow2: Integer; var AResult: Integer);
    function  IsColour(ABmp: TBGRABitmap; X, Y: Integer; R, G, B: Byte): Boolean;
    function  CountColour(ABmp: TBGRABitmap; const ARect: TRect; R, G, B: Byte): Integer;
    function  ReadFragment(const AText: string): TTree3HostForm;
    function  Centre(const R: TRect): TPoint;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { #357: icons }
    procedure TestTheIconSlotMovesTheTextRight;
    procedure TestEachRowsIconComesFromTheEvent;
    procedure TestTheIconsAreDrawnBetweenTheMarkAndTheText;
    procedure TestAGlyphIconTakesTheCellsInk;
    procedure TestTheIconIsDrawnAtTheDeviceSize;
    procedure TestAFreedListIsLetGo;
    { #357: check boxes }
    procedure TestCheckingANodeChecksItsSubtreeAndItsParentsFollow;
    procedure TestAMixedLeafMakesItsParentsMixed;
    procedure TestAClickOnTheBoxTogglesItAndMovesNothing;
    procedure TestTheBoxSitsAfterTheMarkAndBeforeTheIcon;
    procedure TestTheBoxMirrorsUnderRightToLeft;
    procedure TestSpaceTogglesTheCursorsNode;
    procedure TestTheEventsComeOncePerActionAndCanRefuse;
    procedure TestTheStatesMoveWithTheirRows;
    procedure TestTheStatesComeBackWithAnUndoneDelete;
    procedure TestTheStatesFollowAPhysicalSortAndAMove;
    procedure TestRowsAddedUnderACheckedNodeTakeItsState;
    procedure TestAKeyTreesParentsFollowItsShape;
    procedure TestTheBoxIsDrawnWithTheTreeViewsKey;
    procedure TestTheBoxLooksAsTheTreeViewsInEverySkin;
    { #357 and #359 }
    procedure TestAGroupedGridShowsNoBoxNoIconAndKeepsTheStates;
    procedure TestTheNewPropertiesStream;
    { #358: subtotals }
    procedure TestOnParentDrawsTheDescendantsAggregate;
    procedure TestOnParentLeavesTheTreeColumnAndPlainColumns;
    procedure TestSubtotalsFollowEditsFilteringAndShape;
    procedure TestFooterRowsFollowTheExpandedParents;
    procedure TestFooterRowsAreNotDataRows;
    procedure TestExportGroupRowsWritesAFooterRowsSubtotals;
    procedure TestFooterRowsFollowAShapeEditedInPlace;
    procedure TestAPhysicalSortWithFooterRowsMovesTheData;
    procedure TestCustomAggregateIsAskedPerNodeWithItsRow;
    procedure TestTheFooterRowIsDrawnAsAGroupFooter;
    procedure TestTheLinesRunThroughAFooterRow;
    procedure TestAGroupedGridHasNoTreeSubtotals;
    procedure TestAHostsDataIsAddedUpAsItIsNow;
    procedure TestASubtotalIsWorkedOutOnce;
    { review fixes }
    procedure TestAPasteGoesOnPastTheFooterRows;
    procedure TestAPasteGoesOnPastAGroupsRows;
    procedure TestTheJsonExportParsesWhenAFooterRowIsLast;
    procedure TestFooterAndGroupRowsAreDrawnAmongTheFixedRows;
    procedure TestAParentWithEveryChildFilteredOutDrawsItsValue;
    procedure TestSpaceOnAReadOnlyCheckBoxCellTogglesTheNode;
    { #368: a parent showing a subtotal is sorted by it }
    procedure TestSortingOrdersParentsByTheirSubtotal;
    procedure TestAParentShowingItsOwnValueIsSortedByIt;
    procedure TestACustomSubtotalSortsByItsValueAndATextColumnByItsText;
    procedure TestTheHostsComparisonComesFirst;
  end;

implementation

uses
  fpjson, jsonparser,
  tyControls.StrConsts;

{ ---- TTree3Grid ---- }

function TTree3Grid.TextLeft(ARow: Integer): Integer;
begin
  Result := TreeContentLeft(TreeColumn, ARow);
end;

function TTree3Grid.RowNumber(APos: Integer): Integer;
begin
  Result := RowNumberAt(APos);
end;

function TTree3Grid.ShowsNumber(APos: Integer): Boolean;
begin
  Result := ShowsRowNumber(APos);
end;

function TTree3Grid.GetCellText(ACol, ARow: Integer): string;
begin
  if ACol = 2 then Inc(Col2Reads);
  Result := inherited GetCellText(ACol, ARow);
end;

{ ---- TTv3Access ---- }

function TTv3Access.RenderBmp: TBGRABitmap;
var b: TBitmap;
begin
  b := TBitmap.Create;
  try
    b.PixelFormat := pf32bit;
    b.SetSize(Width, Height);
    b.Canvas.Brush.Color := clWhite;
    b.Canvas.FillRect(0, 0, Width, Height);
    RenderTo(b.Canvas, Rect(0, 0, Width, Height), 96);
    Result := TBGRABitmap.Create(b);
  finally
    b.Free;
  end;
end;

{ ---- fixture ---- }

const
  BaseCss = 'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
            'TyGridCell { color: #000000; }';
  TREE7LV: array[0..6] of Integer = (0, 1, 2, 2, 1, 0, 1);
  TREE7NM: array[0..6] of string = ('A', 'A1', 'A1a', 'A1b', 'A2', 'B', 'B1');
  TREE7V: array[0..6] of string = ('', '100', '10', '20', '5', '', '7');

procedure TTyGridTree3Test.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(BaseCss);
  FG := nil;
  FColl := nil;
  FList := nil;
  FFont := nil;
  FLog := '';
  FRefuse := -1;
  FStateInEvent := '';
  FImageAsks := 0;
  FAggLog := '';
end;

procedure TTyGridTree3Test.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FList);
  FreeAndNil(FFont);
  FreeAndNil(FColl);
  FreeAndNil(FCtl);
end;

procedure TTyGridTree3Test.LevelFromCell(Sender: TObject; ARow: Integer; var ALevel: Integer);
begin
  ALevel := StrToIntDef(TTyStringGrid(Sender).Cells[1, ARow], 0);
end;

function TTyGridTree3Test.MakeTree(const ALevels: array of Integer): TTree3Grid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TTree3Grid.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.DoubleBuffered := False;
  Result.SetBounds(0, 0, 400, 300);
  for i := 0 to 3 do
  begin
    c := Result.Header.Columns.Add as TTyColumn;
    c.Width := 80;
  end;
  Result.Header.Options := Result.Header.Options - [hoVisible];
  Result.DefaultRowHeight := 20;
  Result.RowCount := Length(ALevels);
  for i := 0 to High(ALevels) do
  begin
    Result.Cells[0, i] := 'n' + IntToStr(i);
    Result.Cells[1, i] := IntToStr(ALevels[i]);
    Result.Cells[3, i] := 'x';
  end;
  Result.OnGetNodeLevel := @LevelFromCell;
  Result.TreeColumn := 0;
  FG := Result;
end;

function TTyGridTree3Test.MakeTree7: TTree3Grid;
var i: Integer;
begin
  Result := MakeTree(TREE7LV);
  for i := 0 to High(TREE7NM) do
  begin
    Result.Cells[0, i] := TREE7NM[i];
    Result.Cells[2, i] := TREE7V[i];
  end;
end;

function TTyGridTree3Test.Checks: string;
var r: Integer;
begin
  Result := '';
  for r := 0 to FG.RowCount - 1 do
    case FG.NodeCheckState[r] of
      cbUnchecked: Result := Result + 'u';
      cbChecked:   Result := Result + 'c';
      cbGrayed:    Result := Result + 'm';
    end;
end;

function TTyGridTree3Test.Kinds: string;
var
  p, gi: Integer;
begin
  Result := '';
  for p := 0 to FG.DisplayRowCount - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    case FG.RowKindAt(p, gi) of
      grkData:        Result := Result + 'd' + IntToStr(FG.DisplayRow(p));
      grkTreeFooter:  Result := Result + 'f' + IntToStr(gi);
    else
      Result := Result + 'g';
    end;
  end;
end;

function TTyGridTree3Test.Col2: TTyGridColumn;
begin
  Result := FG.Header.Columns.Items[2] as TTyGridColumn;
end;

procedure TTyGridTree3Test.MakeList;
var bmp: TBGRABitmap;
begin
  FColl := TTyImageCollection.Create(nil);
  bmp := TBGRABitmap.Create(16, 16, BGRA(255, 0, 0));
  try
    FColl.AddBitmap('red', bmp);
  finally
    bmp.Free;
  end;
  bmp := TBGRABitmap.Create(16, 16, BGRA(0, 0, 255));
  try
    FColl.AddBitmap('blue', bmp);
  finally
    bmp.Free;
  end;
  FFont := TTyIconFont.Create(nil);
  FFont.FontFamily := 'Arial';
  FFont.MapGlyph('block', $2588);
  FList := TTyVirtualImageList.Create(nil);
  FList.Collection := FColl;
  FList.IconFont := FFont;
  FList.Names.Text := 'red' + LineEnding + 'blue' + LineEnding + 'block';
end;

{ row 0 by its name, row 1 by its index, row 2 by a name the list does not have and an index
  it has (the index then), row 3 by a name over a wrong index (the name), row 6 the glyph }
procedure TTyGridTree3Test.ImageOfRow(Sender: TObject; ARow: Integer;
  var AImageIndex: Integer; var AImageName: string);
begin
  Inc(FImageAsks);
  case ARow of
    0: AImageName := 'red';
    1: AImageIndex := 1;
    2: begin AImageName := 'nothing'; AImageIndex := 0; end;
    3: begin AImageName := 'blue'; AImageIndex := 0; end;
    5: AImageIndex := 7;
    6: AImageName := 'block';
  end;
end;

procedure TTyGridTree3Test.NodeChecking(Sender: TObject; ARow: Integer; var AAllow: Boolean);
begin
  FLog := FLog + 'ing' + IntToStr(ARow) + ',';
  if ARow = FRefuse then AAllow := False;
end;

procedure TTyGridTree3Test.NodeChecked(Sender: TObject; ARow: Integer);
begin
  FLog := FLog + 'ed' + IntToStr(ARow) + ',';
  FStateInEvent := Checks;
end;

procedure TTyGridTree3Test.CustomAgg(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var i: Integer;
begin
  FAggLog := FAggLog + IntToStr(AGroupIndex) + ':';
  for i := 0 to High(ARows) do FAggLog := FAggLog + IntToStr(ARows[i]) + ' ';
  FAggLog := FAggLog + ';';
  AValue := Length(ARows);
end;

procedure TTyGridTree3Test.FooterTextOf(Sender: TObject; ACol, AGroupIndex: Integer;
  var AText: string);
begin
  AText := '[' + IntToStr(AGroupIndex) + ']' + AText;
end;

{ the later data row first, whatever the cells say }
procedure TTyGridTree3Test.ReverseRows(Sender: TObject; ACol, ARow1, ARow2: Integer;
  var AResult: Integer);
begin
  AResult := ARow2 - ARow1;
end;

procedure TTyGridTree3Test.HostText(Sender: TObject; ACol, ARow: Integer; var AText: string);
begin
  if (ACol = 2) and (ARow >= 0) and (ARow <= High(FHostVals)) then AText := FHostVals[ARow];
end;

function TTyGridTree3Test.IsColour(ABmp: TBGRABitmap; X, Y: Integer; R, G, B: Byte): Boolean;
var c: TBGRAPixel;
begin
  if (X < 0) or (Y < 0) or (X >= ABmp.Width) or (Y >= ABmp.Height) then Exit(False);
  c := ABmp.GetPixel(X, Y);
  Result := (Abs(c.red - R) < 40) and (Abs(c.green - G) < 40) and (Abs(c.blue - B) < 40);
end;

function TTyGridTree3Test.CountColour(ABmp: TBGRABitmap; const ARect: TRect; R, G, B: Byte): Integer;
var x, y: Integer;
begin
  Result := 0;
  for y := ARect.Top to ARect.Bottom - 1 do
    for x := ARect.Left to ARect.Right - 1 do
      if IsColour(ABmp, x, y, R, G, B) then Inc(Result);
end;

function TTyGridTree3Test.Centre(const R: TRect): TPoint;
begin
  Result := Point((R.Left + R.Right) div 2, (R.Top + R.Bottom) div 2);
end;

function TTyGridTree3Test.ReadFragment(const AText: string): TTree3HostForm;
var
  txt: TStringStream;
  ms: TMemoryStream;
begin
  Result := TTree3HostForm.CreateNew(nil);
  txt := TStringStream.Create(AText);
  ms := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, ms);
    ms.Position := 0;
    ms.ReadComponent(Result);
  finally
    ms.Free;
    txt.Free;
  end;
  Result.Grid.Controller := FCtl;
  Result.Grid.Font.PixelsPerInch := 96;
  Result.Grid.DoubleBuffered := False;
end;

{ ---- #357: icons ---- }

{ Breaks when an assigned TreeImages reserves no slot (the text stays where it was and the icon
  is drawn under it), when a slot is reserved without a list or with an empty one, or when the
  slot is not the list's width plus the tree view's icon gap. }
procedure TTyGridTree3Test.TestTheIconSlotMovesTheTextRight;
var x0: Integer;
begin
  MakeTree7;
  MakeList;
  x0 := FG.TextLeft(0);
  AssertEquals('precondition: the mark''s slot', 16, x0);
  FG.TreeImages := FList;
  AssertEquals('the icon''s slot and the gap', x0 + 16 + 2, FG.TextLeft(0));
  AssertEquals('every row the same, deeper ones indented', 16 + 16 + 16 + 2, FG.TextLeft(1));
  FList.Names.Clear;
  AssertEquals('an empty list: no slot', x0, FG.TextLeft(0));
  FList.Names.Text := 'red';
  AssertEquals('filled again: the slot', x0 + 18, FG.TextLeft(0));
  FG.TreeImages := nil;
  AssertEquals('no list: no slot', x0, FG.TextLeft(0));
end;

{ Breaks when OnGetNodeImage is not asked, when a name the list resolves does not win over
  the index, or when a name it does not resolve is not left for the index. }
procedure TTyGridTree3Test.TestEachRowsIconComesFromTheEvent;
begin
  MakeTree7;
  MakeList;
  FG.TreeImages := FList;
  AssertEquals('no event: no icon', -1, FG.NodeImageIndex(0));
  FG.OnGetNodeImage := @ImageOfRow;
  AssertEquals('by name', 0, FG.NodeImageIndex(0));
  AssertEquals('by index', 1, FG.NodeImageIndex(1));
  AssertEquals('a name the list does not have: the index', 0, FG.NodeImageIndex(2));
  AssertEquals('a name it has wins over the index', 1, FG.NodeImageIndex(3));
  AssertEquals('nothing given: none', -1, FG.NodeImageIndex(4));
  AssertEquals('an index past the list: none', -1, FG.NodeImageIndex(5));
  FG.TreeImages := nil;
  AssertEquals('no list: none', -1, FG.NodeImageIndex(0));
end;

{ Breaks when the icons are not drawn, drawn somewhere other than between the mark and the
  text, or drawn for a row that has none. }
procedure TTyGridTree3Test.TestTheIconsAreDrawnBetweenTheMarkAndTheText;
var
  bmp: TBGRABitmap;
begin
  MakeTree7;
  MakeList;
  FG.TreeImages := FList;
  FG.OnGetNodeImage := @ImageOfRow;
  bmp := FG.Render;
  try
    { row 0, a root: the slot right after its mark, 16..32; row 1 one level in, 32..48 }
    AssertTrue('row 0''s icon, red', IsColour(bmp, 24, 10, 255, 0, 0));
    AssertTrue('row 1''s icon, blue', IsColour(bmp, 40, 30, 0, 0, 255));
    AssertEquals('row 4 has none', 0,
      CountColour(bmp, Rect(32, 80, 48, 100), 255, 0, 0) +
      CountColour(bmp, Rect(32, 80, 48, 100), 0, 0, 255));
    AssertEquals('not under row 0''s mark', 0, CountColour(bmp, Rect(0, 0, 15, 20), 255, 0, 0));
    AssertTrue('the whole slot', CountColour(bmp, Rect(16, 0, 32, 20), 255, 0, 0) >= 15 * 15);
  finally
    bmp.Free;
  end;
end;

{ Breaks when an icon-font glyph in the list is drawn in its own (black) colour instead of
  the ink of the cell's text -- the selection's ink on a selected row. }
procedure TTyGridTree3Test.TestAGlyphIconTakesTheCellsInk;
var
  bmp: TBGRABitmap;
begin
  MakeTree7;
  MakeList;
  FG.TreeImages := FList;
  FG.OnGetNodeImage := @ImageOfRow;
  FCtl.StyleOverride := 'TyGridCell { color: #1EAA5A; } ' +
    'TyGridCell:selected { color: #0A7CC8; background: #404040; }';
  FG.SelectionMode := gsmRow;
  FG.Col := 2;                            { the cursor beside the tree cell: that one is filled }
  FG.Row := 0;
  FG.Cells[0, 6] := '';                   { no text to take the ink: only the icon }
  bmp := FG.Render;
  try
    { row 6, B1: level 1, its slot 32..48, rows 120..140 }
    AssertTrue('the glyph in the cell''s ink',
      CountColour(bmp, Rect(32, 120, 48, 140), $1E, $AA, $5A) > 20);
  finally
    bmp.Free;
  end;
  FG.Row := 6;
  bmp := FG.Render;
  try
    AssertTrue('selected: the selection''s ink',
      CountColour(bmp, Rect(32, 120, 48, 140), $0A, $7C, $C8) > 20);
  finally
    bmp.Free;
  end;
end;

{ Breaks when the icon is drawn at its 96 PPI size, or its slot is not scaled, at 168 PPI. }
procedure TTyGridTree3Test.TestTheIconIsDrawnAtTheDeviceSize;
var
  bmp: TBGRABitmap;
  slot, sz, rowH, mark: Integer;
begin
  MakeTree7;
  MakeList;
  FG.TreeImages := FList;
  FG.OnGetNodeImage := @ImageOfRow;
  FG.Font.PixelsPerInch := 168;
  FG.SetBounds(0, 0, 700, 520);
  sz := MulDiv(16, 168, 96);
  mark := sz;
  AssertEquals('the slot scales', mark + sz + MulDiv(2, 168, 96), FG.TextLeft(0));
  bmp := FG.RenderAt(168);
  try
    rowH := MulDiv(20, 168, 96);
    slot := CountColour(bmp, Rect(mark, 0, mark + sz, rowH), 255, 0, 0);
    AssertTrue(Format('the icon fills its scaled slot (%d red)', [slot]), slot >= (sz - 2) * (sz - 2));
  finally
    bmp.Free;
  end;
end;

{ Breaks when the grid keeps a list freed elsewhere (no free notification), or stays on the
  change list of a list it no longer shows. }
procedure TTyGridTree3Test.TestAFreedListIsLetGo;
var
  other: TForm;
  lst: TTyVirtualImageList;
begin
  MakeTree7;
  other := TForm.CreateNew(nil);
  try
    lst := TTyVirtualImageList.Create(other);
    lst.Names.Text := 'a';
    FG.TreeImages := lst;
    lst.Free;
    AssertTrue('let go', FG.TreeImages = nil);
    AssertEquals('and no slot', 16, FG.TextLeft(0));
  finally
    other.Free;
  end;
end;

{ ---- #357: check boxes ---- }

{ Breaks when checking a node does not check its descendants, when a parent does not follow
  its children (all checked, none, or mixed), or when unchecking leaves a descendant checked. }
procedure TTyGridTree3Test.TestCheckingANodeChecksItsSubtreeAndItsParentsFollow;
begin
  MakeTree7;
  FG.TreeCheckBoxes := True;
  AssertEquals('none checked to start', 'uuuuuuu', Checks);
  FG.NodeChecked[0] := True;
  AssertEquals('A and its whole subtree', 'ccccc' + 'uu', Checks);
  FG.NodeChecked[1] := False;
  AssertEquals('A1''s subtree cleared, A mixed', 'muuuc' + 'uu', Checks);
  FG.NodeChecked[4] := False;
  AssertEquals('nothing under A checked: A unchecked', 'uuuuuuu', Checks);
  FG.NodeChecked[2] := True;
  AssertEquals('one leaf: both its parents mixed', 'mmcuu' + 'uu', Checks);
  FG.NodeChecked[3] := True;
  AssertEquals('both leaves: A1 checked, A still mixed', 'mccc' + 'u' + 'uu', Checks);
  FG.NodeChecked[4] := True;
  AssertEquals('every child: A checked', 'ccccc' + 'uu', Checks);
  AssertTrue('NodeChecked reads it', FG.NodeChecked[0]);
  FG.NodeChecked[6] := True;
  AssertEquals('B''s only child: B checked', 'ccccccc', Checks);
end;

{ Breaks when a leaf cannot hold the mixed state (NodeCheckState := cbGrayed), when its
  parents do not show it, when NodeChecked reads True for it, or when a parent can be set
  mixed against what its children say. }
procedure TTyGridTree3Test.TestAMixedLeafMakesItsParentsMixed;
begin
  MakeTree7;
  FG.NodeCheckState[5] := cbChecked;
  AssertEquals('precondition', 'uuuuu' + 'cc', Checks);
  FG.NodeCheckState[5] := cbGrayed;
  AssertEquals('a parent follows its children: not set mixed', 'uuuuu' + 'cc', Checks);
  FG.NodeCheckState[6] := cbGrayed;
  AssertEquals('a mixed leaf: its parent mixed', 'uuuuu' + 'mm', Checks);
  AssertFalse('NodeChecked is False for mixed', FG.NodeChecked[6]);
  FG.NodeChecked[5] := True;
  AssertEquals('checking the parent checks it', 'uuuuu' + 'cc', Checks);
end;

{ Breaks when a click on the box does not toggle the node (or toggles it twice: down and
  double-click), when it moves the cursor or starts an edit, when a click beside the box
  toggles it, or when there is a box to click without TreeCheckBoxes. }
procedure TTyGridTree3Test.TestAClickOnTheBoxTogglesItAndMovesNothing;
var
  r: TRect;
  p: TPoint;
begin
  MakeTree7;
  r := FG.TreeCheckRect(1);
  AssertTrue('no box without TreeCheckBoxes', IsRectEmpty(r));
  FG.TreeCheckBoxes := True;
  FG.Col := 2;
  FG.Row := 6;
  r := FG.TreeCheckRect(1);
  AssertFalse('a box', IsRectEmpty(r));
  p := Centre(r);
  FG.ClickAt(p.X, p.Y);
  AssertEquals('A1 and its children', 'mccc' + 'u' + 'uu', Checks);
  AssertEquals('the cursor stays', 6, FG.Row);
  AssertEquals('in its column', 2, FG.Col);
  FG.DoubleClickAt(p.X, p.Y);
  AssertEquals('a double-click is two clicks: toggled twice, no edit', 'mccc' + 'u' + 'uu',
    Checks);
  AssertFalse('no edit', FG.EditorMode);
  { the text beside the box: a click there is the cell's }
  FG.ClickAt(r.Right + 20, p.Y);
  AssertEquals('beside it: nothing toggled', 'mccc' + 'u' + 'uu', Checks);
  AssertEquals('it put the cursor on the row', 1, FG.Row);
  p := Centre(FG.TreeCheckRect(0));
  FG.ClickAt(p.X, p.Y);
  AssertEquals('a mixed node clicked is checked, all under it', 'ccccc' + 'uu', Checks);
  { the box of the cursor's own cell: its double-click is still the box's, not an edit }
  FG.Col := 0;
  FG.Row := 1;
  p := Centre(FG.TreeCheckRect(1));
  FG.DoubleClickAt(p.X, p.Y);
  AssertFalse('a double-click on the cursor cell''s box edits nothing', FG.EditorMode);
  AssertEquals('it toggled twice', 'ccccc' + 'uu', Checks);
end;

{ Breaks when the box is not in its 16 px slot right after the mark, before the icon, or the
  text does not move past both. }
procedure TTyGridTree3Test.TestTheBoxSitsAfterTheMarkAndBeforeTheIcon;
var
  r: TRect;
  bmp: TBGRABitmap;
begin
  MakeTree7;
  MakeList;
  FG.TreeCheckBoxes := True;
  AssertEquals('the box''s slot moves the text', 16 + 16 + 2, FG.TextLeft(0));
  FG.TreeImages := FList;
  FG.OnGetNodeImage := @ImageOfRow;
  AssertEquals('box and icon', 16 + 16 + 16 + 2, FG.TextLeft(0));
  r := FG.TreeCheckRect(0);
  AssertEquals('the box''s slot starts where the mark''s ends', 16, r.Left);
  AssertEquals('16 px wide', 32, r.Right);
  r := FG.TreeCheckRect(1);
  AssertEquals('one level in', 32, r.Left);
  bmp := FG.Render;
  try
    AssertTrue('the icon after the box: 32..48', IsColour(bmp, 40, 10, 255, 0, 0));
    AssertEquals('no icon in the box''s slot', 0, CountColour(bmp, Rect(16, 0, 32, 20), 255, 0, 0));
  finally
    bmp.Free;
  end;
end;

{ Breaks when the box is laid out in screen space instead of reading space under RTL (the box
  on the wrong side of the mark), or when the click is tested against another rectangle. }
procedure TTyGridTree3Test.TestTheBoxMirrorsUnderRightToLeft;
var
  ltr, rtl, cell: TRect;
  p: TPoint;
begin
  MakeTree7;
  FG.TreeCheckBoxes := True;
  ltr := FG.TreeCheckRect(1);
  cell := FG.CellRect(0, 1);
  AssertEquals('precondition: LTR from the cell''s left', cell.Left + 32, ltr.Left);
  FG.BiDiMode := bdRightToLeft;
  cell := FG.CellRect(0, 1);
  rtl := FG.TreeCheckRect(1);
  AssertEquals('RTL from the cell''s right', cell.Right - 32, rtl.Right);
  AssertEquals('as wide', ltr.Right - ltr.Left, rtl.Right - rtl.Left);
  p := Centre(rtl);
  FG.ClickAt(p.X, p.Y);
  AssertEquals('a click on it toggles', 'mccc' + 'u' + 'uu', Checks);
end;

{ Breaks when Space does not toggle the cursor row's node, when its character then opens an
  editor, when it toggles without TreeCheckBoxes, or when it takes Space from a check-box
  cell, which toggles the cell. }
procedure TTyGridTree3Test.TestSpaceTogglesTheCursorsNode;
begin
  MakeTree7;
  FG.Col := 3;
  FG.Row := 5;
  AssertFalse('without boxes Space is not the tree''s', FG.PressKey(VK_SPACE, []));
  FG.TreeCheckBoxes := True;
  AssertTrue('Space taken', FG.PressKey(VK_SPACE, []));
  AssertEquals('B and its child', 'uuuuu' + 'cc', Checks);
  FG.TypeChar(' ');
  AssertFalse('its character opens no editor', FG.EditorMode);
  AssertEquals('the cell keeps its text', 'x', FG.Cells[3, 5]);
  FG.PressKey(VK_SPACE, []);
  AssertEquals('again: cleared', 'uuuuuuu', Checks);
  FG.PressKey(VK_SPACE, [ssShift]);
  AssertEquals('Shift+Space is not it', 'uuuuuuu', Checks);
  { a check-box cell under the cursor keeps Space for itself }
  (FG.Header.Columns.Items[3] as TTyGridColumn).EditorKind := gekCheckBox;
  FG.Cells[3, 5] := '';
  FG.PressKey(VK_SPACE, []);
  AssertEquals('the cell toggled', '1', FG.Cells[3, 5]);
  AssertEquals('not the node', 'uuuuuuu', Checks);
end;

{ Breaks when OnNodeChecking cannot refuse, when the events come for every node the action
  changed instead of once for the node acted on, when OnNodeChecked comes before the parents
  follow, or when a write from code fires them. }
procedure TTyGridTree3Test.TestTheEventsComeOncePerActionAndCanRefuse;
var p: TPoint;
begin
  MakeTree7;
  FG.TreeCheckBoxes := True;
  FG.OnNodeChecking := @NodeChecking;
  FG.OnNodeChecked := @NodeChecked;
  p := Centre(FG.TreeCheckRect(1));
  FG.ClickAt(p.X, p.Y);
  AssertEquals('once for the node clicked', 'ing1,ed1,', FLog);
  AssertEquals('told after the subtree and the parents followed', 'mccc' + 'u' + 'uu',
    FStateInEvent);
  FLog := '';
  FRefuse := 5;
  FG.Row := 5;
  FG.PressKey(VK_SPACE, []);
  AssertEquals('refused: asked, not told', 'ing5,', FLog);
  AssertEquals('and nothing changed', 'mccc' + 'u' + 'uu', Checks);
  FLog := '';
  FG.NodeChecked[6] := True;
  FG.NodeCheckState[2] := cbUnchecked;
  AssertEquals('code says nothing', '', FLog);
end;

{ Breaks when the states stay with the row numbers instead of their rows as rows are inserted
  and deleted. }
procedure TTyGridTree3Test.TestTheStatesMoveWithTheirRows;
begin
  MakeTree7;
  FG.TreeCheckBoxes := True;
  FG.NodeChecked[5] := True;
  AssertEquals('precondition', 'uuuuu' + 'cc', Checks);
  FG.InsertRow(0);
  FG.Cells[0, 0] := 'new';
  FG.Cells[1, 0] := '0';
  AssertEquals('B and B1 went down a row; the new root is unchecked', 'u' + 'uuuuu' + 'cc', Checks);
  FG.DeleteRow(0);
  AssertEquals('and back', 'uuuuu' + 'cc', Checks);
  FG.DeleteRow(2);
  AssertEquals('a row out of A1''s subtree', 'uuuu' + 'cc', Checks);
  FG.RowCount := 4;
  FG.RowCount := 6;
  FG.Cells[1, 4] := '0';
  FG.Cells[1, 5] := '1';
  AssertEquals('rows that go take their states; new rows start unchecked', 'uuuu' + 'uu', Checks);
end;

{ Breaks when an undone delete, insert or change of the row count brings the rows back without
  their states, or a redo puts the state of a row it took on another row. }
procedure TTyGridTree3Test.TestTheStatesComeBackWithAnUndoneDelete;
begin
  MakeTree7;
  FG.TreeCheckBoxes := True;
  FG.NodeChecked[3] := True;
  FG.NodeChecked[6] := True;
  AssertEquals('precondition', 'mmuc' + 'u' + 'cc', Checks);
  FG.DeleteRow(3);
  AssertEquals('deleted', 'uuu' + 'u' + 'cc', Checks);
  FG.Undo;
  AssertEquals('undone: back with its state', 'mmuc' + 'u' + 'cc', Checks);
  FG.Redo;
  AssertEquals('redone', 'uuu' + 'u' + 'cc', Checks);
  FG.Undo;
  FG.InsertRow(1);
  FG.Cells[1, 1] := '1';
  FG.Undo;
  FG.Undo;
  FG.Redo;
  FG.Redo;
  AssertEquals('an insert undone and redone keeps the others', 7 + 1, FG.RowCount);
  AssertEquals('the states on their rows', 'mumuc' + 'u' + 'cc', Checks);
  FG.RowCount := 5;
  AssertEquals('B and B1 gone', 'mumuc', Checks);
  FG.Undo;
  AssertEquals('a row count undone brings their states', 'mumuc' + 'u' + 'cc', Checks);
  FG.RowCount := 10;
  FG.NodeChecked[9] := True;
  FG.Undo;
  AssertEquals('a grown row count undone', 8, FG.RowCount);
  FG.Redo;
  AssertEquals('redone: the row back', 10, FG.RowCount);
  AssertTrue('with the state it had', FG.NodeChecked[9]);
  AssertFalse('and only that one', FG.NodeChecked[8]);
end;

{ Breaks when a physical sort or MoveRow leaves the states on the row numbers. }
procedure TTyGridTree3Test.TestTheStatesFollowAPhysicalSortAndAMove;
var r: Integer;
begin
  MakeTree7;
  FG.TreeCheckBoxes := True;
  FG.NodeChecked[5] := True;
  FG.Cells[3, 0] := 'b';
  FG.Cells[3, 5] := 'a';
  FG.SortMode := gsmData;
  FG.SortByColumn(3, sdAscending);
  AssertEquals('precondition: B came first', 'B', FG.Cells[0, 0]);
  for r := 0 to FG.RowCount - 1 do
    AssertEquals(FG.Cells[0, r], (FG.Cells[0, r] = 'B') or (FG.Cells[0, r] = 'B1'),
      FG.NodeChecked[r]);
  FG.MoveRow(1, 6);
  AssertEquals('precondition: B1 moved', 'B1', FG.Cells[0, 6]);
  AssertTrue('B1 still checked where it went', FG.NodeChecked[6]);
  AssertFalse('A1a unchecked where it went', FG.NodeChecked[3]);
  AssertEquals('A1a moved up a row', 'A1a', FG.Cells[0, 3]);
end;

{ Breaks when rows added under a checked node (a node loaded as it opens) start unchecked,
  which unchecks the node the user checked, or when they take a state from an unchecked or a
  mixed node. }
procedure TTyGridTree3Test.TestRowsAddedUnderACheckedNodeTakeItsState;
begin
  MakeTree([0, 0, 0]);
  FG.TreeCheckBoxes := True;
  FG.NodeChecked[0] := True;
  AssertEquals('precondition', 'cuu', Checks);
  FG.InsertRow(1);
  FG.Cells[1, 1] := '1';
  FG.InsertRow(1);
  FG.Cells[1, 1] := '1';
  AssertEquals('the new children of a checked node are checked, it stays checked', 'cccuu',
    Checks);
  FG.InsertRow(4);
  FG.Cells[1, 4] := '1';
  AssertEquals('under an unchecked one: unchecked', 'cccuuu', Checks);
  { a node mixed since: a row added before anything asks takes the node as it is now }
  FG.NodeChecked[1] := False;
  FG.InsertRow(3);
  FG.Cells[1, 3] := '1';
  AssertEquals('under a node that turned mixed: unchecked', 'mucuuuu', Checks);
end;

{ Breaks when a tree from key and parent columns (#348) keeps the parents' states of the old
  shape after a parent cell is edited. }
procedure TTyGridTree3Test.TestAKeyTreesParentsFollowItsShape;
var i: Integer;
begin
  MakeTree([0, 0, 0, 0]);
  for i := 0 to 3 do
  begin
    FG.Cells[1, i] := IntToStr(i + 1);    { key }
    FG.Cells[2, i] := '';                 { parent }
  end;
  FG.Cells[2, 1] := '1';
  FG.Cells[2, 2] := '1';
  FG.TreeKeyColumn := 1;
  FG.TreeParentColumn := 2;
  FG.TreeCheckBoxes := True;
  FG.NodeChecked[1] := True;
  AssertEquals('1 has 2 and 3; 2 checked: 1 mixed', 'mcuu', Checks);
  FG.Cells[2, 2] := '4';                  { 3 goes under 4 }
  AssertEquals('1 has only 2 now: checked; 4 has 3: unchecked', 'ccuu', Checks);
  FG.Cells[2, 1] := '4';                  { 2 goes under 4 too }
  AssertEquals('1 has nothing: keeps its state; 4 mixed', 'ccum', Checks);
end;

{ Breaks when the box is not drawn, or drawn with another key than the tree view's
  (TyTreeCheckBox) and its states: unchecked, checked (:active), mixed (the inner square in the
  plain state's colour). }
procedure TTyGridTree3Test.TestTheBoxIsDrawnWithTheTreeViewsKey;
var
  bmp: TBGRABitmap;
  r: TRect;
  c: TPoint;
begin
  MakeTree7;
  FCtl.StyleOverride :=
    'TyTreeCheckBox { background: #FF0000; border-color: #0000FF; border-width: 1px; ' +
    'border-radius: 0px; color: #FFFF00; } ' +
    'TyTreeCheckBox:active { background: #00FF00; border-color: #00FF00; color: #0000FF; } ' +
    'TyGridCheckBox { background: #FF00FF; }';
  bmp := FG.Render;
  try
    AssertEquals('no box without TreeCheckBoxes', 0, CountColour(bmp, Rect(0, 0, 80, 140), 255, 0, 0));
  finally
    bmp.Free;
  end;
  FG.TreeCheckBoxes := True;
  FG.NodeChecked[1] := True;
  FG.NodeCheckState[6] := cbGrayed;
  bmp := FG.Render;
  try
    { row 0 (A) mixed, row 1 (A1) checked, row 4 (A2) unchecked, row 6 (B1) a mixed leaf }
    r := FG.TreeCheckRect(4);
    c := Centre(r);
    AssertTrue('unchecked: the key''s background', IsColour(bmp, c.X, c.Y, 255, 0, 0));
    AssertTrue('a 12 px box: its border',
      CountColour(bmp, Rect(c.X - 6, c.Y - 6, c.X + 6, c.Y + 6), 0, 0, 255) > 20);
    AssertEquals('nothing outside it', 0,
      CountColour(bmp, Rect(c.X - 10, c.Y - 1, c.X - 7, c.Y + 1), 0, 0, 255));
    r := FG.TreeCheckRect(1);
    c := Centre(r);
    AssertTrue('checked: :active''s background', IsColour(bmp, c.X - 3, c.Y - 3, 0, 255, 0));
    r := FG.TreeCheckRect(6);
    c := Centre(r);
    AssertTrue('mixed: the inner square in the plain colour', IsColour(bmp, c.X, c.Y, 255, 255, 0));
    AssertTrue('on the plain background', IsColour(bmp, c.X - 4, c.Y - 4, 255, 0, 0));
    AssertEquals('never the grid''s own check-box key', 0,
      CountColour(bmp, Rect(0, 0, 80, 140), 255, 0, 255));
  finally
    bmp.Free;
  end;
end;

{ Breaks when the grid's box differs from the box a tree view draws in the same skin (its
  size, colours, check mark, mixed mark). Checked, unchecked and mixed are compared pixel by
  pixel, 12 x 12 at 96 PPI, the corners (where the two controls' own grounds show through)
  left out. }
procedure TTyGridTree3Test.TestTheBoxLooksAsTheTreeViewsInEverySkin;
var
  c: TTyStyleController;
  tv: TTv3Access;
  names: TStringArray;
  i, m: Integer;
  bad: TStringList;
  items: array[0..2] of TTyTreeNodeItem;

  function TreeBox(ANode: PTyTreeNode): TRect;
  var
    row: TRect;
    x, y, x0, x1: Integer;
    part: TTyTreeHitPart;
  begin
    tv.GetCellRect(ANode, -1, row);
    y := (row.Top + row.Bottom) div 2;
    x0 := -1;
    x1 := -1;
    for x := row.Left to row.Right - 1 do
      if (tv.GetNodeAtPoint(x, y, part) = ANode) and (part = hpCheckBox) then
      begin
        if x0 < 0 then x0 := x;
        x1 := x;
      end;
    x := (x0 + x1 + 1) div 2;
    Result := Rect(x - 6, y - 6, x + 6, y + 6);
  end;

  procedure Check(const AWhere: string);
  var
    gb, tb: TBGRABitmap;
    k, x, y, diff: Integer;
    gr, tr: TRect;
    gp, tp: TBGRAPixel;
    nodes: array[0..2] of PTyTreeNode;
  begin
    nodes[0] := items[0].Node;
    nodes[1] := items[1].Node;
    nodes[2] := items[2].Node;
    gb := FG.Render;
    tb := tv.RenderBmp;
    try
      for k := 0 to 2 do
      begin
        gr := FG.TreeCheckRect(k);
        gr := Rect(Centre(gr).X - 6, Centre(gr).Y - 6, Centre(gr).X + 6, Centre(gr).Y + 6);
        tr := TreeBox(nodes[k]);
        diff := 0;
        for y := 0 to 11 do
          for x := 0 to 11 do
          begin
            if ((x < 2) or (x > 9)) and ((y < 2) or (y > 9)) then Continue;   { corners }
            gp := gb.GetPixel(gr.Left + x, gr.Top + y);
            tp := tb.GetPixel(tr.Left + x, tr.Top + y);
            if (Abs(gp.red - tp.red) > 24) or (Abs(gp.green - tp.green) > 24)
               or (Abs(gp.blue - tp.blue) > 24) then Inc(diff);
          end;
        if diff > 4 then
          bad.Add(Format('%s, row %d: %d pixels differ', [AWhere, k, diff]));
      end;
    finally
      gb.Free;
      tb.Free;
    end;
  end;

begin
  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  c := TTyStyleController.Create(nil);
  bad := TStringList.Create;
  try
    MakeTree([0, 0, 0]);
    FG.Controller := c;
    FG.TreeCheckBoxes := True;
    FG.NodeChecked[0] := True;
    FG.NodeCheckState[2] := cbGrayed;
    FG.Col := 3;                 { the cursor's cell filled under a box: not a tree view's row }
    tv := TTv3Access.Create(FForm);
    tv.Parent := FForm;
    tv.Controller := c;
    tv.Font.PixelsPerInch := 96;
    tv.SetBounds(0, 0, 200, 100);
    tv.Options := tv.Options + [toCheckSupport];
    items[0] := tv.Items.AddChild(nil, 'n0');
    items[1] := tv.Items.AddChild(nil, 'n1');
    items[2] := tv.Items.AddChild(nil, 'n2');
    items[0].CheckType := ctCheckBox;
    items[1].CheckType := ctCheckBox;
    items[2].CheckType := ctTriStateCheckBox;
    items[0].CheckState := csChecked;
    items[2].CheckState := csMixed;
    Check('default light');
    c.Mode := 'dark';
    Check('default dark');
    for i := 0 to High(names) do
    begin
      c.ThemeName := names[i];
      for m := 0 to 1 do
      begin
        if m = 0 then c.Mode := 'light' else c.Mode := 'dark';
        Check(names[i] + ' ' + c.Mode);
      end;
    end;
    AssertEquals('boxes unlike the tree view''s:' + LineEnding + bad.Text, 0, bad.Count);
  finally
    bad.Free;
    FG.Controller := FCtl;
    c.Free;
  end;
end;

{ #359. Breaks when a grouped grid's tree column (a plain column) still reserves the box or
  icon slots, draws them or toggles a node from them, or when the states are lost and do not
  come back on ungrouping. }
procedure TTyGridTree3Test.TestAGroupedGridShowsNoBoxNoIconAndKeepsTheStates;
var
  r: TRect;
  bmp: TBGRABitmap;
begin
  MakeTree7;
  MakeList;
  FG.TreeImages := FList;
  FG.OnGetNodeImage := @ImageOfRow;
  FG.TreeCheckBoxes := True;
  FG.NodeChecked[1] := True;
  r := FG.TreeCheckRect(1);
  FG.GroupByColumn(3);
  AssertEquals('no slot: a plain column', 0, FG.TextLeft(1));
  AssertTrue('no box to click', IsRectEmpty(FG.TreeCheckRect(1)));
  FImageAsks := 0;
  bmp := FG.Render;
  try
    AssertEquals('no icon drawn', 0, CountColour(bmp, Rect(0, 0, 80, 300), 255, 0, 0));
  finally
    bmp.Free;
  end;
  AssertEquals('nor asked for', 0, FImageAsks);
  FG.Col := 3;
  FG.Row := 5;
  FG.PressKey(VK_SPACE, []);
  AssertEquals('Space toggles nothing', 'mccc' + 'u' + 'uu', Checks);
  FG.UngroupRows;
  AssertEquals('ungrouped: the slots again', 16 + 16 + 16 + 2, FG.TextLeft(0));
  AssertEquals('and the states as they were', 'mccc' + 'u' + 'uu', Checks);
  AssertTrue('and the box', EqualRect(r, FG.TreeCheckRect(1)));
end;

{ Breaks when TreeImages, TreeCheckBoxes or TreeSubtotals are not published, or do not come
  back from a form file. }
procedure TTyGridTree3Test.TestTheNewPropertiesStream;
var
  host: TTree3HostForm;
begin
  host := ReadFragment(
    'object TreeHost3: TTree3HostForm' + LineEnding +
    '  object Pics: TTyVirtualImageList' + LineEnding +
    '  end' + LineEnding +
    '  object Grid: TTree3Grid' + LineEnding +
    '    TreeColumn = 0' + LineEnding +
    '    TreeImages = Pics' + LineEnding +
    '    TreeCheckBoxes = True' + LineEnding +
    '    TreeSubtotals = gtsFooter' + LineEnding +
    '  end' + LineEnding +
    'end');
  try
    AssertTrue('TreeImages', host.Grid.TreeImages = host.Pics);
    AssertTrue('TreeCheckBoxes', host.Grid.TreeCheckBoxes);
    AssertTrue('TreeSubtotals', host.Grid.TreeSubtotals = gtsFooter);
  finally
    host.Free;
  end;
  MakeTree7;
  AssertFalse('TreeCheckBoxes defaults to False', FG.TreeCheckBoxes);
  AssertTrue('TreeSubtotals defaults to none', FG.TreeSubtotals = gtsNone);
end;

{ ---- #358: subtotals ---- }

{ Breaks when a parent row draws its own value instead of its descendants' aggregate, when
  the cell's value changes, when a leaf's text changes, or when the column's AggregateFormat
  is not used. }
procedure TTyGridTree3Test.TestOnParentDrawsTheDescendantsAggregate;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  Col2.AggregateFormat := '0';
  AssertEquals('precondition: no subtotals by default', '100', FG.DisplayCellText(2, 1));
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('A: every descendant', '135', FG.DisplayCellText(2, 0));
  AssertEquals('A1: its two', '30', FG.DisplayCellText(2, 1));
  AssertEquals('B', '7', FG.DisplayCellText(2, 5));
  AssertEquals('a leaf draws its own', '10', FG.DisplayCellText(2, 2));
  AssertEquals('the value is untouched', '100', FG.Cells[2, 1]);
  AssertEquals('NodeSubtotalText answers it', '30', FG.NodeSubtotalText(1, 2));
  AssertEquals('NodeSubtotalValue', 135, FG.NodeSubtotalValue(0, 2), 0);
  AssertEquals('a leaf has none', 0, FG.NodeSubtotalValue(2, 2), 0);
  Col2.AggregateFormat := '';
  AssertEquals('without a format: the prefix', rsGridSumPrefix + '30', FG.DisplayCellText(2, 1));
  FG.SetColumnAggregate(2, gagCount);
  AssertEquals('a count of the descendants', rsGridCountPrefix + '4', FG.DisplayCellText(2, 0));
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('footer rows: the parent draws its own', '100', FG.DisplayCellText(2, 1));
end;

{ Breaks when the tree column's caption is replaced by its subtotal, or a column without an
  aggregate draws one. }
procedure TTyGridTree3Test.TestOnParentLeavesTheTreeColumnAndPlainColumns;
begin
  MakeTree7;
  FG.SetColumnAggregate(0, gagCount);
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('the node''s caption stays', 'A', FG.DisplayCellText(0, 0));
  AssertEquals('a plain column', 'x', FG.DisplayCellText(3, 0));
  AssertEquals('precondition: a parent''s subtotal', rsGridSumPrefix + '30',
    FG.DisplayCellText(2, 1));
  FG.SetColumnAggregate(2, gagCustom);
  AssertEquals('a custom aggregate with nobody to compute it: the value', '100',
    FG.DisplayCellText(2, 1));
end;

{ Breaks when a subtotal keeps an old value after an edit, a filter or a change of the tree's
  shape, or when a collapsed parent stops showing it. }
procedure TTyGridTree3Test.TestSubtotalsFollowEditsFilteringAndShape;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  Col2.AggregateFormat := '0';
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('precondition', '30', FG.DisplayCellText(2, 1));
  FG.Cells[2, 2] := '15';
  AssertEquals('an edit', '35', FG.DisplayCellText(2, 1));
  AssertEquals('and above', '140', FG.DisplayCellText(2, 0));
  FG.Cells[3, 3] := 'y';
  FG.SetColumnFilter(3, 'x');
  AssertEquals('a filter: A1b filtered out', '15', FG.DisplayCellText(2, 1));
  FG.SetColumnFilter(3, '');
  FG.Cells[1, 4] := '2';                  { A2 goes under A1 }
  AssertEquals('the shape', '40', FG.DisplayCellText(2, 1));
  FG.CollapseNode(0);
  AssertEquals('collapsed: still the total', '140', FG.DisplayCellText(2, 0));
end;

{ Breaks when a footer row is missing after an expanded parent's last descendant, follows a
  collapsed one, comes in the wrong order for nested parents, or comes without an aggregate. }
procedure TTyGridTree3Test.TestFooterRowsFollowTheExpandedParents;
begin
  MakeTree7;
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('no aggregate: no footer rows', 'd0,d1,d2,d3,d4,d5,d6', Kinds);
  FG.SetColumnAggregate(2, gagSum);
  AssertEquals('after each expanded parent''s last descendant, the inner first',
    'd0,d1,d2,d3,f1,d4,f0,d5,d6,f5', Kinds);
  FG.CollapseNode(1);
  AssertEquals('a collapsed parent has none', 'd0,d1,d4,f0,d5,d6,f5', Kinds);
  FG.CollapseNode(0);
  AssertEquals('nor do the ones under it', 'd0,d5,d6,f5', Kinds);
  FG.ExpandAllNodes;
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('on the parents: none', 'd0,d1,d2,d3,d4,d5,d6', Kinds);
  FG.TreeSubtotals := gtsFooter;
  FG.SetColumnAggregate(2, gagCustom);
  AssertEquals('a custom aggregate nobody computes: none', 'd0,d1,d2,d3,d4,d5,d6', Kinds);
  FG.SetColumnAggregate(2, gagSum);
  FG.Cells[3, 6] := 'y';
  FG.SetColumnFilter(3, 'x');
  AssertEquals('B shown, its only child filtered out: no footer for B',
    'd0,d1,d2,d3,f1,d4,f0,d5', Kinds);
end;

{ Breaks when a footer row is a data row anywhere: the cursor stops on it, a click hits a
  cell there, it takes a row number, it is selected, copied or exported, or the footer band
  counts it. }
procedure TTyGridTree3Test.TestFooterRowsAreNotDataRows;
var
  hit: TTyGridHit;
  csv: TStringList;
  band: Double;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  Col2.AggregateFormat := '0';
  band := FG.AggregateValue(2);
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('precondition', 'd0,d1,d2,d3,f1,d4,f0,d5,d6,f5', Kinds);
  AssertEquals('the footer row''s subtotal', '30', FG.NodeSubtotalText(1, 2));
  AssertEquals('three footer rows shown', 10, FG.DisplayRowCount);
  AssertTrue('not a data row', FG.DisplayRow(4) < 0);
  FG.Row := 3;
  FG.PressKey(VK_DOWN, []);
  AssertEquals('Down steps over it', 4, FG.Row);
  FG.PressKey(VK_UP, []);
  AssertEquals('Up too', 3, FG.Row);
  hit := FG.CellAt(10, 4 * 20 + 10);
  AssertTrue('a click there hits no cell', hit.Part = ghpNowhere);
  AssertEquals('it takes no row number', FG.RowNumber(3) + 1, FG.RowNumber(5));
  AssertFalse('nor shows one', FG.ShowsNumber(4));
  AssertTrue('a data row does', FG.ShowsNumber(5));
  FG.SelectAll;
  csv := TStringList.Create;
  try
    csv.Text := FG.SelectionAsText;
    AssertEquals('copied: the data rows only', 7, csv.Count);
    csv.Text := FG.SaveToCSVText(',', -1, -1, -1, -1, False);
    AssertEquals('exported: the data rows only', 7, csv.Count);
  finally
    csv.Free;
  end;
  AssertEquals('the band: the same total', band, FG.AggregateValue(2), 0);
  FG.TreeSubtotals := gtsNone;
  AssertEquals('footer rows gone: every row numbered again', 6, FG.RowNumber(5));
end;

{ Red if ExportGroupRows writes a tree node's footer row as an empty line, or leaves it out: it
  is a footer row the grid shows, so its line is the node's subtotals under their columns, as a
  group footer's is (#356 meets #358). }
procedure TTyGridTree3Test.TestExportGroupRowsWritesAFooterRowsSubtotals;
var
  csv: TStringList;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  Col2.AggregateFormat := '0';
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('precondition', 'd0,d1,d2,d3,f1,d4,f0,d5,d6,f5', Kinds);
  FG.ExportGroupRows := True;
  csv := TStringList.Create;
  try
    csv.Text := FG.SaveToCSVText(',', -1, -1, -1, -1, False);
    AssertEquals('the data rows and the three footer rows', 10, csv.Count);
    AssertEquals('A1''s footer, after its last child', ',,30,', csv[4]);
    AssertEquals('A''s footer', ',,135,', csv[6]);
    AssertEquals('B''s footer', ',,7,', csv[9]);
    FG.SelectAll;
    csv.Text := FG.SelectionAsText;
    AssertEquals('copied: the footer rows it crosses (not B''s, after the last row)', 9, csv.Count);
    AssertEquals('copied: A1''s footer', #9#9'30'#9, csv[4]);
  finally
    csv.Free;
  end;
end;

{ Breaks when the footer rows stay where the old shape put them after a level is written in
  place (the order is not rebuilt for an edit; the tree is read again at the next paint). }
procedure TTyGridTree3Test.TestFooterRowsFollowAShapeEditedInPlace;
var bmp: TBGRABitmap;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('precondition', 'd0,d1,d2,d3,f1,d4,f0,d5,d6,f5', Kinds);
  FG.Cells[1, 4] := '2';                  { A2 under A1 }
  bmp := FG.Render;
  bmp.Free;
  AssertEquals('A1''s footer after A2 now', 'd0,d1,d2,d3,d4,f1,f0,d5,d6,f5', Kinds);
end;

{ Breaks when a physical sort takes the footer rows' positions as rows to move the data to. }
procedure TTyGridTree3Test.TestAPhysicalSortWithFooterRowsMovesTheData;
var
  r: Integer;
  names: string;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsFooter;
  FG.Cells[3, 0] := 'b';
  FG.Cells[3, 5] := 'a';
  FG.SortMode := gsmData;
  FG.SortByColumn(3, sdAscending);
  names := '';
  for r := 0 to FG.RowCount - 1 do names := names + FG.Cells[0, r] + ' ';
  AssertEquals('the rows in their new order, none lost', 'B B1 A A1 A1a A1b A2 ', names);
  AssertEquals(7, FG.RowCount);
  AssertEquals('the footer rows after', 'd0,d1,f0,d2,d3,d4,d5,f3,d6,f2', Kinds);
end;

{ Breaks when OnAggregate is not asked for a node's gagCustom subtotal, is asked with another
  group index than the node's row or with rows other than its descendants that pass the
  filter, or when OnGetGroupFooterText does not get the last word with the same index. }
procedure TTyGridTree3Test.TestCustomAggregateIsAskedPerNodeWithItsRow;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagCustom);
  Col2.AggregateFormat := '0';
  FG.OnAggregate := @CustomAgg;
  FG.TreeSubtotals := gtsOnParent;
  FAggLog := '';
  AssertEquals('the host''s value', '2', FG.DisplayCellText(2, 1));
  AssertEquals('asked with the node''s row and its descendants', '1:2 3 ;', FAggLog);
  FAggLog := '';
  AssertEquals('A', '4', FG.NodeSubtotalText(0, 2));
  AssertEquals('1 2 3 4', '0:1 2 3 4 ;', FAggLog);
  FG.OnGetGroupFooterText := @FooterTextOf;
  AssertEquals('the last word, with the node''s row', '[5]1', FG.DisplayCellText(2, 5));
  FAggLog := '';
  FG.AggregateValue(2);
  AssertEquals('the band is still -1', '-1:0 1 2 3 4 5 6 ;', FAggLog);
  FAggLog := '';
  AssertEquals('a leaf has no subtotal', 0, FG.NodeSubtotalValue(2, 2), 0);
  AssertEquals('and asks nobody for one', '', FAggLog);
end;

{ Breaks when the footer row is not drawn with the group footer's key (TyGridGroupFooter) and
  its subtotals, or is drawn over the data rows. }
procedure TTyGridTree3Test.TestTheFooterRowIsDrawnAsAGroupFooter;
var bmp: TBGRABitmap;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsFooter;
  FCtl.StyleOverride := 'TyGridGroupFooter { background: #FF0000; color: #0000FF; }';
  bmp := FG.Render;
  try
    { display position 4 is A1's footer, 6 A's }
    AssertTrue('the footer row''s ground', IsColour(bmp, 200, 4 * 20 + 10, 255, 0, 0));
    AssertTrue('across the row', IsColour(bmp, 5, 4 * 20 + 10, 255, 0, 0));
    AssertFalse('not a data row''s', IsColour(bmp, 200, 3 * 20 + 10, 255, 0, 0));
    AssertTrue('its subtotal under column 2, in the footer''s ink',
      CountColour(bmp, Rect(160, 4 * 20, 240, 5 * 20), 0, 0, 255) > 5);
    AssertTrue('A''s too', CountColour(bmp, Rect(160, 6 * 20, 240, 7 * 20), 0, 0, 255) > 5);
  finally
    bmp.Free;
  end;
end;

{ Breaks when a footer row breaks the tree's lines that run past it (the ancestors' guides,
  the classic line of a node with a sibling below), when it carries on the guide of the node's
  own children, or when its rule starts elsewhere than where the node's mark slot ends. }
procedure TTyGridTree3Test.TestTheLinesRunThroughAFooterRow;
var bmp: TBGRABitmap;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsFooter;
  FG.StyleOverride := '--grid-tree-lines: classic; --grid-tree-lines-style: solid; ' +
    '--grid-tree-lines-color: #ff0000; --grid-group-footer-rule-color: #0000ff';
  AssertEquals('precondition', 'd0,d1,d2,d3,f1,d4,f0,d5,d6,f5', Kinds);
  bmp := FG.Render;
  try
    { A1's footer at position 4: A1 (slot 1, x 24) goes on to A2, A (slot 0, x 8) to B }
    AssertTrue('classic: A1''s own line runs on to A2', IsColour(bmp, 24, 4 * 20 + 10, 255, 0, 0));
    AssertTrue('and A''s to B', IsColour(bmp, 8, 4 * 20 + 10, 255, 0, 0));
    { A's footer at 6: A's line goes on to B; nothing at A1's level }
    AssertTrue('A''s footer: A''s line', IsColour(bmp, 8, 6 * 20 + 10, 255, 0, 0));
    AssertFalse('no line of a level below', IsColour(bmp, 24, 6 * 20 + 10, 255, 0, 0));
    { B's footer at 9: B is the last root }
    AssertFalse('B''s footer: B has no sibling below', IsColour(bmp, 8, 9 * 20 + 10, 255, 0, 0));
    { the rule: from the end of A1's mark slot (32) }
    AssertTrue('the rule under A1''s content', IsColour(bmp, 40, 4 * 20, 0, 0, 255));
    AssertFalse('not across its mark', IsColour(bmp, 28, 4 * 20, 0, 0, 255));
  finally
    bmp.Free;
  end;
  FG.StyleOverride := '--grid-tree-lines: guides; --grid-tree-lines-style: solid; ' +
    '--grid-tree-lines-color: #ff0000';
  bmp := FG.Render;
  try
    AssertTrue('guides: A''s guide through A1''s footer', IsColour(bmp, 8, 4 * 20 + 10, 255, 0, 0));
    AssertFalse('A1''s children''s guide ends at its last child',
      IsColour(bmp, 24, 4 * 20 + 10, 255, 0, 0));
    AssertTrue('precondition: it runs through that child', IsColour(bmp, 24, 3 * 20 + 10, 255, 0, 0));
  finally
    bmp.Free;
  end;
end;

{ Breaks when a subtotal is worked out again, reading every descendant's cell, each time it is
  drawn (#272's rule for the groups: a paint asks every parent shown), or when it is kept past
  an edit. }
procedure TTyGridTree3Test.TestASubtotalIsWorkedOutOnce;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  Col2.AggregateFormat := '0';
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('precondition', '135', FG.DisplayCellText(2, 0));
  FG.Col2Reads := 0;
  AssertEquals('again', '135', FG.DisplayCellText(2, 0));
  AssertEquals('no cell read for it', 0, FG.Col2Reads);
  FG.Cells[2, 4] := '15';
  AssertEquals('an edit: worked out again', '145', FG.DisplayCellText(2, 0));
  AssertTrue('reading the cells', FG.Col2Reads > 0);
end;

{ Breaks when the subtotals of a grid fed by OnGetCellText are kept (its host's data changes
  without the grid being told, #272's rule). }
procedure TTyGridTree3Test.TestAHostsDataIsAddedUpAsItIsNow;
var i: Integer;
begin
  MakeTree7;
  SetLength(FHostVals, 7);
  for i := 0 to 6 do FHostVals[i] := TREE7V[i];
  FG.OnGetCellText := @HostText;
  FG.SetColumnAggregate(2, gagSum);
  Col2.AggregateFormat := '0';
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('precondition', '30', FG.DisplayCellText(2, 1));
  FHostVals[2] := '50';
  AssertEquals('the host''s data as it is now', '70', FG.DisplayCellText(2, 1));
end;

{ #359. Breaks when a grouped grid's tree column draws its parents' subtotals or adds footer
  rows, or when they do not come back on ungrouping. }
procedure TTyGridTree3Test.TestAGroupedGridHasNoTreeSubtotals;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  Col2.AggregateFormat := '0';
  FG.TreeSubtotals := gtsOnParent;
  FG.GroupByColumn(3);
  AssertEquals('on the parents: the value', '100', FG.DisplayCellText(2, 1));
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('no tree footer rows', 0, Pos('f', Kinds));
  FG.UngroupRows;
  AssertEquals('back', 'd0,d1,d2,d3,f1,d4,f0,d5,d6,f5', Kinds);
  { grouped while the tree has footer rows: the group rows are group rows }
  FG.GroupByColumn(3);
  AssertEquals('a group''s rows, no tree footer among them', 0, Pos('f', Kinds));
  AssertTrue('the group row is one', Pos('g', Kinds) = 1);
end;

{ ---- review of batch 3 ---- }

{ Breaks when a pasted block's lines are laid on display positions, so that a line landing on a
  footer row is dropped and the rows after it get the wrong lines, or when the rows a paste
  adds at the end are counted with the footer rows as if those took lines. }
procedure TTyGridTree3Test.TestAPasteGoesOnPastTheFooterRows;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('precondition', 'd0,d1,d2,d3,f1,d4,f0,d5,d6,f5', Kinds);
  FG.Col := 3;
  FG.Row := 2;
  FG.PasteFromText('p' + LineEnding + 'q' + LineEnding + 'r');
  AssertEquals('on A1a, A1b and, past A1''s footer, A2', 'p,q,r,x',
    FG.Cells[3, 2] + ',' + FG.Cells[3, 3] + ',' + FG.Cells[3, 4] + ',' + FG.Cells[3, 5]);
  AssertEquals('no row added', 7, FG.RowCount);
  FG.Row := 6;
  FG.PasteFromText('u' + LineEnding + 'v' + LineEnding + 'w');
  AssertEquals('from the last row: two rows added for the two lines past it', 9, FG.RowCount);
  AssertEquals('each line on its row', 'u,v,w',
    FG.Cells[3, 6] + ',' + FG.Cells[3, 7] + ',' + FG.Cells[3, 8]);
end;

{ The same for a grouped grid: a line landing on a group's footer row or heading row was
  dropped. Breaks when it is. }
procedure TTyGridTree3Test.TestAPasteGoesOnPastAGroupsRows;
var r: Integer;
begin
  MakeTree7;
  for r := 0 to 6 do
    if r < 4 then FG.Cells[3, r] := 'a' else FG.Cells[3, r] := 'b';
  FG.SetColumnAggregate(2, gagSum);
  FG.GroupByColumn(3);
  AssertEquals('precondition: a footer and a heading after row 3', 'g,d0,d1,d2,d3,g,g,d4,d5,d6,g',
    Kinds);
  FG.Col := 0;
  FG.Row := 3;
  FG.PasteFromText('p' + LineEnding + 'q' + LineEnding + 'r');
  AssertEquals('on rows 3, 4 and 5', 'p,q,r,B1',
    FG.Cells[0, 3] + ',' + FG.Cells[0, 4] + ',' + FG.Cells[0, 5] + ',' + FG.Cells[0, 6]);
  FG.Row := 6;
  FG.PasteFromText('u' + LineEnding + 'v' + LineEnding + 'w');
  AssertEquals('from the last row, past b''s footer: two rows added', 9, FG.RowCount);
  AssertEquals('each line on its row', 'u,v,w',
    FG.Cells[0, 6] + ',' + FG.Cells[0, 7] + ',' + FG.Cells[0, 8]);
end;

{ Breaks when SaveToJSONText decides the comma after an object by the display position, so that
  a footer row last on screen (a tree's, or a group's under gfAlways) leaves a comma before the
  closing bracket and the text does not parse. }
procedure TTyGridTree3Test.TestTheJsonExportParsesWhenAFooterRowIsLast;
var
  r: Integer;

  procedure CheckParses(const AWhere: string);
  var
    j: TJSONData;
  begin
    j := GetJSON(FG.SaveToJSONText);
    try
      AssertTrue(AWhere + ': an array', j is TJSONArray);
      AssertEquals(AWhere + ': one object per data row', 7, j.Count);
      AssertEquals(AWhere + ': the last is B1', 'B1', TJSONObject(j.Items[6]).Strings['col0']);
    finally
      j.Free;
    end;
  end;

begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('precondition: a footer row last', 'f5', Copy(Kinds, Length(Kinds) - 1, 2));
  CheckParses('a tree');
  FG.TreeSubtotals := gtsNone;
  for r := 0 to 6 do
    if r < 4 then FG.Cells[3, r] := 'a' else FG.Cells[3, r] := 'b';
  FG.GroupFooters := gfAlways;
  FG.GroupByColumn(3);
  AssertEquals('precondition: a group footer last', 'g,d4,d5,d6,g',
    Copy(Kinds, Length(Kinds) - 11, 12));
  CheckParses('a grouped grid');
end;

{ Breaks when a tree's footer row, a group's heading row or a group's footer row among the
  fixed rows (FixedRows) is not drawn: the renderers left out a row whose rectangle ends above
  the frozen band's bottom, which every fixed row's does. }
procedure TTyGridTree3Test.TestFooterAndGroupRowsAreDrawnAmongTheFixedRows;
var
  bmp: TBGRABitmap;
  r: Integer;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsFooter;
  FCtl.StyleOverride := 'TyGridGroupFooter { background: #FF0000; color: #0000FF; } ' +
    'TyGridGroupRow { background: #00FF00; color: #000000; }';
  FG.FixedRows := 5;
  bmp := FG.Render;
  try
    { A1's footer at position 4, the last fixed row }
    AssertTrue('a tree footer row among the fixed rows: its ground',
      IsColour(bmp, 200, 4 * 20 + 10, 255, 0, 0));
    AssertTrue('and its subtotal', CountColour(bmp, Rect(160, 4 * 20, 240, 5 * 20), 0, 0, 255) > 5);
  finally
    bmp.Free;
  end;
  FG.FixedRows := 0;
  FG.TreeSubtotals := gtsNone;
  for r := 0 to 6 do
    if r < 4 then FG.Cells[3, r] := 'a' else FG.Cells[3, r] := 'b';
  FG.GroupByColumn(3);
  AssertEquals('precondition', 'g,d0,d1,d2,d3,g,g,d4,d5,d6,g', Kinds);
  FG.FixedRows := 6;
  bmp := FG.Render;
  try
    AssertTrue('a group''s heading row among the fixed rows', IsColour(bmp, 200, 10, 0, 255, 0));
    AssertTrue('a group''s footer row among them', IsColour(bmp, 200, 5 * 20 + 10, 255, 0, 0));
  finally
    bmp.Free;
  end;
end;

{ Breaks when a parent whose descendants are all filtered out (or hidden) draws the aggregate of
  no rows -- 'Max 0', a value no row has -- instead of its own value, or answers a subtotal
  for them; a footer row is left out in that state already. }
procedure TTyGridTree3Test.TestAParentWithEveryChildFilteredOutDrawsItsValue;
var r: Integer;
begin
  MakeTree7;
  FG.SetColumnAggregate(2, gagMax);
  FG.Cells[2, 5] := '42';
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('precondition: B draws B1''s', rsGridMaxPrefix + '7', FG.DisplayCellText(2, 5));
  FG.Cells[3, 6] := 'y';
  FG.SetColumnFilter(3, 'x');
  AssertEquals('precondition: B shown, B1 filtered out', 'd0,d1,d2,d3,d4,d5', Kinds);
  AssertEquals('B draws its own value', '42', FG.DisplayCellText(2, 5));
  AssertEquals('it has no subtotal', '', FG.NodeSubtotalText(5, 2));
  AssertEquals('nor a value', 0, FG.NodeSubtotalValue(5, 2), 0);
  AssertEquals('A still has one', rsGridMaxPrefix + '100', FG.DisplayCellText(2, 0));
  FG.SetColumnFilter(3, '');
  FG.HideRow(6);
  AssertEquals('a hidden child: the same', '42', FG.DisplayCellText(2, 5));
  FG.UnHideRow(6);
  AssertEquals('shown again: the subtotal again', rsGridMaxPrefix + '7', FG.DisplayCellText(2, 5));
  { a host's aggregate is not asked about no rows }
  FG.SetColumnAggregate(2, gagCustom);
  FG.OnAggregate := @CustomAgg;
  FG.HideRow(6);
  FAggLog := '';
  AssertEquals('gagCustom: no value', 0, FG.NodeSubtotalValue(5, 2), 0);
  AssertEquals('and nobody asked', '', FAggLog);
  { a grandchild the band counts makes a subtotal though the child between is filtered out }
  FG.OnAggregate := nil;
  FG.UnHideRow(6);
  FG.SetColumnAggregate(2, gagSum);
  for r := 0 to 6 do FG.Cells[3, r] := 'x';
  FG.Cells[3, 2] := 'm';
  FG.TreeFilterMode := tfmMatchOnly;
  FG.SetColumnFilter(3, 'm');
  AssertEquals('precondition: only A1a shown', 'd2', Kinds);
  AssertEquals('A: A1a''s, through A1', 10, FG.NodeSubtotalValue(0, 2), 0);
end;

{ Breaks when Space on a check-box cell that cannot be edited (a read-only column) is left to
  the cell, which cannot take it: then neither the cell nor the node toggled. Only a cell Space
  can toggle keeps it. }
procedure TTyGridTree3Test.TestSpaceOnAReadOnlyCheckBoxCellTogglesTheNode;
var c: TTyGridColumn;
begin
  MakeTree7;
  FG.TreeCheckBoxes := True;
  c := FG.Header.Columns.Items[3] as TTyGridColumn;
  c.EditorKind := gekCheckBox;
  FG.Cells[3, 5] := '';
  FG.Col := 3;
  FG.Row := 5;
  FG.PressKey(VK_SPACE, []);
  AssertEquals('precondition: an editable check-box cell takes Space', '1', FG.Cells[3, 5]);
  AssertEquals('precondition: not the node', 'uuuuuuu', Checks);
  c.ReadOnly := True;
  AssertTrue('Space taken', FG.PressKey(VK_SPACE, []));
  AssertEquals('a read-only one cannot: the node toggles', 'uuuuu' + 'cc', Checks);
  AssertEquals('and the cell does not', '1', FG.Cells[3, 5]);
end;

{ #368. Red if a parent showing its subtotal is sorted by its own cell. A shows 180 (its own cell
  empty), B 7 (empty), A1 30 (its own cell 100) against its leaf sibling A2's own 50. Red too if
  switching the subtotals or the aggregate leaves the order as it was. }
procedure TTyGridTree3Test.TestSortingOrdersParentsByTheirSubtotal;
begin
  MakeTree7;
  FG.Cells[2, 4] := '50';
  Col2.SortKind := gskNumber;
  FG.SetColumnAggregate(2, gagSum);
  FG.SortByColumn(2, sdAscending);
  AssertEquals('no subtotals shown: A and B by their blank cells, A2 (50) before A1 (100)',
    'd0,d4,d1,d2,d3,d5,d6', Kinds);
  FG.TreeSubtotals := gtsOnParent;
  AssertEquals('on parent, ascending: B (7) before A (180), A1 (30) before A2 (50)',
    'd5,d6,d0,d1,d2,d3,d4', Kinds);
  FG.SortByColumn(2, sdDescending);
  AssertEquals('descending: A, then A2 (50) and A1 (30), whose A1b (20) comes before A1a (10)',
    'd0,d4,d1,d3,d2,d5,d6', Kinds);
  FG.SortByColumn(2, sdAscending);
  FG.SetColumnAggregate(2, gagNone);
  AssertEquals('no aggregate: the cells again', 'd0,d4,d1,d2,d3,d5,d6', Kinds);
  FG.SetColumnAggregate(2, gagSum);
  AssertEquals('the aggregate back: the subtotals again', 'd5,d6,d0,d1,d2,d3,d4', Kinds);
  FG.TreeSubtotals := gtsFooter;
  AssertEquals('footer mode: the cells, the footer rows after them',
    'd0,d4,d1,d2,d3,f1,f0,d5,d6,f5', Kinds);
end;

{ #368. Red if a parent that shows its own value -- its only child filtered out -- is sorted as
  if it had a subtotal of nothing (a blank, placed last whatever the direction). }
procedure TTyGridTree3Test.TestAParentShowingItsOwnValueIsSortedByIt;
begin
  MakeTree7;
  Col2.SortKind := gskNumber;
  FG.SetColumnAggregate(2, gagSum);
  FG.Cells[2, 5] := '500';
  FG.TreeSubtotals := gtsOnParent;
  FG.Cells[3, 6] := 'y';
  FG.SetColumnFilter(3, 'x');
  FG.SortByColumn(2, sdDescending);
  AssertEquals('B (its own 500) before A (135)', 'd5,d0,d1,d3,d2,d4', Kinds);
  AssertEquals('B draws its own value', '500', FG.DisplayCellText(2, 5));
  { a blank among the siblings stays last whatever the direction, as a blank cell does }
  FG.SetColumnFilter(3, '');
  FG.Cells[2, 4] := '';
  FG.SortByColumn(2, sdAscending);
  FG.SortByColumn(2, sdDescending);
  AssertEquals('A (130) before B (7); A2 blank after A1 (30)', 'd0,d1,d3,d2,d4,d5,d6', Kinds);
end;

{ #368. Red if a gagCustom column sorted as numbers is ordered by anything but OnAggregate's
  AValue (CustomAgg: how many rows -- A 4, A1 2, B 1), or a column sorted as text by anything but
  the text drawn ('Count 4' and the like, against the leaves' 'x'). }
procedure TTyGridTree3Test.TestACustomSubtotalSortsByItsValueAndATextColumnByItsText;
var
  c3: TTyGridColumn;
begin
  MakeTree7;
  Col2.SortKind := gskNumber;
  FG.SetColumnAggregate(2, gagCustom);
  FG.OnAggregate := @CustomAgg;
  FG.TreeSubtotals := gtsOnParent;
  FG.SortByColumn(2, sdAscending);
  AssertEquals('by AValue: B (1) before A (4), A1 (2) before A2 (its own 5)',
    'd5,d6,d0,d1,d2,d3,d4', Kinds);
  FG.OnAggregate := nil;
  FG.SetColumnAggregate(2, gagNone);
  c3 := FG.Header.Columns.Items[3] as TTyGridColumn;
  c3.SortKind := gskText;
  FG.SetColumnAggregate(3, gagCount);
  FG.SortByColumn(3, sdAscending);
  AssertEquals('precondition: what A draws', rsGridCountPrefix + '4', FG.DisplayCellText(3, 0));
  AssertEquals('by the text drawn: B (' + rsGridCountPrefix + '1) before A, A1 before A2 (x)',
    'd5,d6,d0,d1,d2,d3,d4', Kinds);
  { the whole text AggregateFormat writes: z1, z4 and z2 now come after the leaves' x }
  c3.AggregateFormat := '"z"0';
  FG.SortByColumn(3, sdAscending);
  AssertEquals('by the formatted text: B (z1) before A (z4), A2 (x) before A1 (z2)',
    'd5,d6,d0,d4,d1,d2,d3', Kinds);
  { and OnGetGroupFooterText has the last word: [0]Count 4 before [5]Count 1 }
  c3.AggregateFormat := '';
  FG.OnGetGroupFooterText := @FooterTextOf;
  FG.SortByColumn(3, sdAscending);
  AssertEquals('by the host''s text: A ([0]...) before B ([5]...); A2 (x, compared as X)'
    + ' before A1 ([1]...)', 'd0,d4,d1,d2,d3,d5,d6', Kinds);
end;

{ #368. Red if a parent's subtotal is compared before the host's OnCompareCells is asked: the
  host orders every pair here (the later data row first). }
procedure TTyGridTree3Test.TestTheHostsComparisonComesFirst;
begin
  MakeTree7;
  Col2.SortKind := gskNumber;
  FG.SetColumnAggregate(2, gagSum);
  FG.TreeSubtotals := gtsOnParent;
  FG.OnCompareCells := @ReverseRows;
  FG.SortByColumn(2, sdAscending);
  AssertEquals('the host''s order: B before A, A2 before A1, A1b before A1a',
    'd5,d6,d0,d4,d1,d3,d2', Kinds);
end;

initialization
  RegisterTest(TTyGridTree3Test);
  RegisterClass(TTree3HostForm);
  RegisterClass(TTree3Grid);
end.
