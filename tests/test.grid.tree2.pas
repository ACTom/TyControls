unit test.grid.tree2;
{$mode objfpc}{$H+}
{ The grid's tree column, batch 2: its look as published properties (#347), the tree view's
  look by default (#350), a tree from an ID column and a parent ID column (#348), and nodes
  that start collapsed (#352).

  The trees here take their levels from column 1 of the grid, as test.grid.tree's do, unless
  a test builds its tree from the key and parent columns. }
interface
uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.Css.Parser,
  test.grid.tree;

type
  { Opens the protected answers the look is drawn from. }
  TTree2Grid = class(TTreeGrid)
  public
    function LinesInForce: TTyGridTreeLines;
    function ButtonsShown: Boolean;
    function Boxed: Boolean;
    function RootFlat: Boolean;
  end;

  TTyGridTree2Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FG: TTree2Grid;
    procedure LevelFromCell(Sender: TObject; ARow: Integer; var ALevel: Integer);
    { A grid of ALevels.Length rows: column 0 says 'n<row>', column 1 holds the level, the
      tree is drawn in column 0 and its levels are read from column 1. }
    function  MakeTree(const ALevels: array of Integer): TTree2Grid;
    function  Declared(const AName: string): string;
    function  IsDeclared(const AName: string): Boolean;
    function  IsRed(ABmp: TBGRABitmap; X, Y: Integer): Boolean;
    function  InkIn(ABmp: TBGRABitmap; const R: TRect): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { T1: the look as published properties (#347) }
    procedure TestTreeLinesIsAViewOfItsToken;
    procedure TestTreeExpanderIsAViewOfItsToken;
    procedure TestAViewSetToTheValueItShowsRewritesNothing;
    procedure TestThemeTakesOnlyItsOwnDeclarationOut;
    procedure TestShowTreeRootReadsTheValueInForce;
    procedure TestShowTreeButtonsReadsTheValueInForce;
    procedure TestTheLookInForceFollowsTheProperties;
    procedure TestASkinValueShowsThroughWhileThePropertyIsTheTheme;
    procedure TestOnlyStyleOverrideIsStored;
    procedure TestWithoutButtonsNoMarkIsDrawnOrClicked;
    procedure TestWithoutButtonsKeysAndDoubleClickStillToggle;
    procedure TestWithoutButtonsTheElbowRunsThroughTheJunction;
  end;

implementation

{ ---- TTree2Grid ---- }

function TTree2Grid.LinesInForce: TTyGridTreeLines;
begin
  Result := TreeLinesInForce;
end;

function TTree2Grid.ButtonsShown: Boolean;
begin
  Result := TreeButtonsShown;
end;

function TTree2Grid.Boxed: Boolean;
begin
  Result := TreeMarkBoxed;
end;

function TTree2Grid.RootFlat: Boolean;
begin
  Result := TreeRootFlat;
end;

{ ---- fixture ---- }

const
  BaseCss = 'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
            'TyGridCell { color: #000000; }';

procedure TTyGridTree2Test.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(BaseCss);
  FG := nil;
end;

procedure TTyGridTree2Test.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

procedure TTyGridTree2Test.LevelFromCell(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  ALevel := StrToIntDef(TTyStringGrid(Sender).Cells[1, ARow], 0);
end;

function TTyGridTree2Test.MakeTree(const ALevels: array of Integer): TTree2Grid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TTree2Grid.Create(FForm);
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
  end;
  Result.OnGetNodeLevel := @LevelFromCell;
  Result.TreeColumn := 0;
  FG := Result;
end;

function TTyGridTree2Test.Declared(const AName: string): string;
begin
  if not TyOverrideDeclared(FG.StyleOverride, AName, Result) then Result := '(none)';
end;

function TTyGridTree2Test.IsDeclared(const AName: string): Boolean;
var s: string;
begin
  Result := TyOverrideDeclared(FG.StyleOverride, AName, s);
end;

function TTyGridTree2Test.IsRed(ABmp: TBGRABitmap; X, Y: Integer): Boolean;
var c: TBGRAPixel;
begin
  if (X < 0) or (Y < 0) or (X >= ABmp.Width) or (Y >= ABmp.Height) then Exit(False);
  c := ABmp.GetPixel(X, Y);
  Result := (c.red > 200) and (c.green < 90) and (c.blue < 90);
end;

function TTyGridTree2Test.InkIn(ABmp: TBGRABitmap; const R: TRect): Integer;
var
  x, y: Integer;
  c: TBGRAPixel;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
    begin
      c := ABmp.GetPixel(x, y);
      if (c.red < 160) and (c.green < 160) and (c.blue < 160) then Inc(Result);
    end;
end;

{ ---- T1 (#347) ---- }

{ Breaks when TreeLines stops writing --grid-tree-lines into the grid's StyleOverride
  (SetTreeLines), or reads it from anywhere but there (GetTreeLines). }
procedure TTyGridTree2Test.TestTreeLinesIsAViewOfItsToken;
const
  Words: array[TTyGridTreeLines] of string = ('', 'none', 'guides', 'classic');
var
  v: TTyGridTreeLines;
begin
  MakeTree([0, 1, 1]);
  AssertEquals('nothing set: the theme', Ord(tlTheme), Ord(FG.TreeLines));
  AssertFalse('and nothing declared', IsDeclared('--grid-tree-lines'));
  for v := tlNone to High(TTyGridTreeLines) do
  begin
    FG.TreeLines := v;
    AssertEquals('reads back ' + Words[v], Ord(v), Ord(FG.TreeLines));
    AssertEquals('StyleOverride holds it', Words[v], Declared('--grid-tree-lines'));
  end;
  FG.TreeLines := tlTheme;
  AssertFalse('tlTheme takes the declaration out', IsDeclared('--grid-tree-lines'));
  AssertEquals(Ord(tlTheme), Ord(FG.TreeLines));
  { a declaration written by hand is what the property reads }
  FG.StyleOverride := '--grid-tree-lines: guides';
  AssertEquals('written by hand', Ord(tlGuides), Ord(FG.TreeLines));
end;

{ Breaks when TreeExpander stops writing --grid-tree-expander into StyleOverride, or reads it
  from anywhere but there. }
procedure TTyGridTree2Test.TestTreeExpanderIsAViewOfItsToken;
const
  Words: array[TTyGridTreeExpander] of string = ('', 'chevron', 'plus-minus');
var
  v: TTyGridTreeExpander;
begin
  MakeTree([0, 1, 1]);
  AssertEquals('nothing set: the theme', Ord(teTheme), Ord(FG.TreeExpander));
  for v := teChevron to High(TTyGridTreeExpander) do
  begin
    FG.TreeExpander := v;
    AssertEquals('reads back ' + Words[v], Ord(v), Ord(FG.TreeExpander));
    AssertEquals('StyleOverride holds it', Words[v], Declared('--grid-tree-expander'));
  end;
  FG.TreeExpander := teTheme;
  AssertFalse('teTheme takes the declaration out', IsDeclared('--grid-tree-expander'));
  AssertEquals(Ord(teTheme), Ord(FG.TreeExpander));
end;

{ Breaks when a setter rewrites the declaration though the property already shows the value:
  the Object Inspector, a copy and Assign all set a property to the value it shows, and a
  word written by hand -- another case -- has to survive that. }
procedure TTyGridTree2Test.TestAViewSetToTheValueItShowsRewritesNothing;
begin
  MakeTree([0, 1, 1]);
  FG.StyleOverride := '--grid-tree-lines: CLASSIC; --grid-tree-expander: Plus-Minus';
  AssertEquals('another case reads the same', Ord(tlClassic), Ord(FG.TreeLines));
  AssertEquals(Ord(tePlusMinus), Ord(FG.TreeExpander));
  FG.TreeLines := tlClassic;
  FG.TreeExpander := tePlusMinus;
  AssertEquals('nothing rewritten',
    '--grid-tree-lines: CLASSIC; --grid-tree-expander: Plus-Minus', FG.StyleOverride);
end;

{ Breaks when going back to the theme drops more than the property's own declaration (the
  rest of StyleOverride is the user's), or leaves a word behind. }
procedure TTyGridTree2Test.TestThemeTakesOnlyItsOwnDeclarationOut;
begin
  MakeTree([0, 1, 1]);
  FG.StyleOverride := '--grid-line-color: #ff0000';
  FG.TreeLines := tlClassic;
  FG.TreeExpander := tePlusMinus;
  FG.ShowTreeRoot := False;
  AssertEquals('the user''s own declaration is kept', '#ff0000', Declared('--grid-line-color'));
  FG.TreeLines := tlTheme;
  FG.TreeExpander := teTheme;
  FG.ShowTreeRoot := True;
  AssertEquals('the user''s declaration is still there', '#ff0000',
    Declared('--grid-line-color'));
  AssertFalse('lines taken out', IsDeclared('--grid-tree-lines'));
  AssertFalse('expander taken out', IsDeclared('--grid-tree-expander'));
  AssertFalse('root taken out', IsDeclared('--grid-tree-root'));
  AssertEquals('and nothing else is left', '--grid-line-color: #ff0000',
    StringReplace(Trim(FG.StyleOverride), ';', '', []));
end;

{ Breaks when ShowTreeRoot reads only the grid's own StyleOverride instead of the value in
  force, when setting it does not reach the layout (TreeRootFlat, the roots' indent), or when
  setting it to the theme's value leaves a declaration behind. }
procedure TTyGridTree2Test.TestShowTreeRootReadsTheValueInForce;
begin
  MakeTree([0, 1, 1, 0]);
  AssertTrue('the default: roots have their mark', FG.ShowTreeRoot);
  AssertEquals('precondition: a root is indented one slot', 16, FG.ContentLeft(0));
  FG.ShowTreeRoot := False;
  AssertFalse(FG.ShowTreeRoot);
  AssertEquals('0', Declared('--grid-tree-root'));
  AssertTrue('the layout follows', FG.RootFlat);
  AssertEquals('a root has no indent now', 0, FG.ContentLeft(0));
  FG.ShowTreeRoot := True;
  AssertTrue(FG.ShowTreeRoot);
  AssertFalse('the theme gives 1: nothing of the grid''s own is left',
    IsDeclared('--grid-tree-root'));
  AssertEquals(16, FG.ContentLeft(0));

  { a theme that flattens the roots: the property reads that, and True is written }
  FCtl.LoadThemeCss(BaseCss + ':root { --grid-tree-root: 0; }');
  AssertFalse('the theme''s value is read', FG.ShowTreeRoot);
  AssertTrue(FG.RootFlat);
  FG.ShowTreeRoot := True;
  AssertEquals('1', Declared('--grid-tree-root'));
  AssertTrue(FG.ShowTreeRoot);
  AssertFalse(FG.RootFlat);
  FG.ShowTreeRoot := False;
  AssertFalse('the theme gives 0: taken out again', IsDeclared('--grid-tree-root'));
  AssertFalse(FG.ShowTreeRoot);
end;

{ Breaks when ShowTreeButtons reads only StyleOverride instead of the value in force, or
  when setting it to the theme's value leaves a declaration behind. }
procedure TTyGridTree2Test.TestShowTreeButtonsReadsTheValueInForce;
begin
  MakeTree([0, 1, 1]);
  AssertTrue('the default', FG.ShowTreeButtons);
  FG.ShowTreeButtons := False;
  AssertFalse(FG.ShowTreeButtons);
  AssertFalse(FG.ButtonsShown);
  AssertEquals('0', Declared('--grid-tree-buttons'));
  FG.ShowTreeButtons := True;
  AssertTrue(FG.ShowTreeButtons);
  AssertFalse(IsDeclared('--grid-tree-buttons'));
  FCtl.LoadThemeCss(BaseCss + ':root { --grid-tree-buttons: 0; }');
  AssertFalse('the theme''s value is read', FG.ShowTreeButtons);
  FG.ShowTreeButtons := True;
  AssertEquals('1', Declared('--grid-tree-buttons'));
  AssertTrue(FG.ButtonsShown);
end;

{ Breaks when what is drawn (TreeLinesInForce, TreeMarkBoxed) does not follow the properties,
  or an unknown word in the token counts as anything but none. }
procedure TTyGridTree2Test.TestTheLookInForceFollowsTheProperties;
begin
  MakeTree([0, 1, 1]);
  FG.TreeLines := tlGuides;
  AssertEquals(Ord(tlGuides), Ord(FG.LinesInForce));
  FG.TreeLines := tlClassic;
  AssertEquals(Ord(tlClassic), Ord(FG.LinesInForce));
  FG.TreeLines := tlNone;
  AssertEquals(Ord(tlNone), Ord(FG.LinesInForce));
  FG.TreeExpander := tePlusMinus;
  AssertTrue(FG.Boxed);
  FG.TreeExpander := teChevron;
  AssertFalse(FG.Boxed);
  FG.StyleOverride := '--grid-tree-lines: bogus';
  AssertEquals('an unknown word: theme', Ord(tlTheme), Ord(FG.TreeLines));
  AssertEquals('and no lines drawn', Ord(tlNone), Ord(FG.LinesInForce));
end;

{ Breaks when the theme's value does not reach a grid whose property is the theme, or a
  grid's own value does not win over it. }
procedure TTyGridTree2Test.TestASkinValueShowsThroughWhileThePropertyIsTheTheme;
begin
  MakeTree([0, 1, 1]);
  FCtl.LoadThemeCss(BaseCss +
    ':root { --grid-tree-lines: classic; --grid-tree-expander: plus-minus; }');
  AssertEquals('the property says nothing', Ord(tlTheme), Ord(FG.TreeLines));
  AssertEquals('the theme''s lines are drawn', Ord(tlClassic), Ord(FG.LinesInForce));
  AssertTrue('and its box', FG.Boxed);
  FG.TreeLines := tlNone;
  FG.TreeExpander := teChevron;
  AssertEquals('the grid''s own wins', Ord(tlNone), Ord(FG.LinesInForce));
  AssertFalse(FG.Boxed);
  FG.TreeLines := tlTheme;
  FG.TreeExpander := teTheme;
  AssertEquals('back to the theme''s', Ord(tlClassic), Ord(FG.LinesInForce));
  AssertTrue(FG.Boxed);
end;

{ Breaks when one of the four properties is written to the form file (they are views:
  `stored False`), or StyleOverride does not carry their values there and back. }
procedure TTyGridTree2Test.TestOnlyStyleOverrideIsStored;
var
  ms: TMemoryStream;
  src, dst: TTreeHostForm;
  txt: TStringStream;
  s: string;
begin
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  src := TTreeHostForm.CreateNew(nil);
  dst := TTreeHostForm.CreateNew(nil);
  try
    src.Name := 'TreeHost1';
    src.Grid := TTyStringGrid.Create(src);
    src.Grid.Name := 'Grid';
    src.Grid.Parent := src;
    src.Grid.TreeLines := tlClassic;
    src.Grid.TreeExpander := tePlusMinus;
    src.Grid.ShowTreeButtons := False;
    src.Grid.ShowTreeRoot := False;
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    s := txt.DataString;
    AssertTrue('StyleOverride is written', Pos('StyleOverride', s) > 0);
    AssertEquals('TreeLines is not', 0, Pos('TreeLines', s));
    AssertEquals('TreeExpander is not', 0, Pos('TreeExpander', s));
    AssertEquals('ShowTreeButtons is not', 0, Pos('ShowTreeButtons', s));
    AssertEquals('ShowTreeRoot is not', 0, Pos('ShowTreeRoot', s));
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertNotNull(dst.Grid);
    AssertEquals('round trip', Ord(tlClassic), Ord(dst.Grid.TreeLines));
    AssertEquals(Ord(tePlusMinus), Ord(dst.Grid.TreeExpander));
    AssertFalse(dst.Grid.ShowTreeButtons);
    AssertFalse(dst.Grid.ShowTreeRoot);
  finally
    dst.Free;
    src.Free;
    txt.Free;
    ms.Free;
  end;
end;

{ Breaks when --grid-tree-buttons: 0 still leaves a mark rectangle (TreeMarkRect), so that a
  mark is drawn and a click on it toggles. }
procedure TTyGridTree2Test.TestWithoutButtonsNoMarkIsDrawnOrClicked;
var
  r: TRect;
  bmp: TBGRABitmap;
begin
  MakeTree([0, 1, 1, 0, 1]);
  FG.TreeLines := tlNone;
  r := FG.MarkRect(0);
  AssertFalse('precondition: row 0 has a mark', IsRectEmpty(r));
  bmp := FG.Render;
  try
    AssertTrue('precondition: it is drawn', InkIn(bmp, r) > 0);
  finally
    bmp.Free;
  end;
  FG.ShowTreeButtons := False;
  AssertTrue('no mark rectangle', IsRectEmpty(FG.MarkRect(0)));
  AssertTrue('nothing to click', IsRectEmpty(FG.TreeToggleRect(0)));
  bmp := FG.Render;
  try
    AssertEquals('nothing drawn where the mark was', 0, InkIn(bmp, r));
  finally
    bmp.Free;
  end;
  FG.ClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertFalse('a click where the mark was does not toggle', FG.NodeCollapsed(0));
end;

{ Breaks when hiding the marks takes the keys or the double-click away as well. }
procedure TTyGridTree2Test.TestWithoutButtonsKeysAndDoubleClickStillToggle;
var
  r: TRect;
begin
  MakeTree([0, 1, 1, 0, 1]);
  FG.ReadOnly := True;            { a double-click on a cell that cannot be edited toggles }
  r := FG.MarkRect(0);
  FG.ShowTreeButtons := False;
  FG.DoubleClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertTrue('a double-click collapses', FG.NodeCollapsed(0));
  FG.Col := 0;
  FG.Row := 3;
  FG.PressKey(VK_LEFT, [ssAlt]);
  AssertTrue('Alt+Left collapses', FG.NodeCollapsed(3));
  FG.PressKey(VK_RIGHT, [ssAlt]);
  AssertFalse('Alt+Right expands', FG.NodeCollapsed(3));
end;

{ Breaks when the classic elbow keeps the gap for a boxed +/- that is not drawn. }
procedure TTyGridTree2Test.TestWithoutButtonsTheElbowRunsThroughTheJunction;
var
  bmp: TBGRABitmap;
  x, mid: Integer;
begin
  { row 1 (level 1) has a child: its own line runs through its slot's centre }
  MakeTree([0, 1, 2, 1]);
  FG.StyleOverride := '--grid-tree-lines-color: #ff0000';
  FG.TreeLines := tlClassic;
  FG.TreeExpander := tePlusMinus;
  x := 16 + 8;                    { slot 1's centre: one indent, then half a mark }
  mid := 20 + 10;                 { row 1's middle }
  bmp := FG.Render;
  try
    AssertFalse('precondition: the box leaves the line out above the junction',
      IsRed(bmp, x, mid - 2));
  finally
    bmp.Free;
  end;
  FG.ShowTreeButtons := False;
  bmp := FG.Render;
  try
    AssertTrue('no box: the line comes down to the junction', IsRed(bmp, x, mid - 2));
    AssertTrue('and meets the stub there', IsRed(bmp, x, mid));
  finally
    bmp.Free;
  end;
end;

initialization
  RegisterTest(TTyGridTree2Test);
end.
