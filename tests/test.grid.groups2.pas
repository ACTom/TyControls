unit test.grid.groups2;
{ Row grouping in TTyStringGrid, batch 2: grouping kept in the columns (#343),
  HideGroupedColumns (#344), the grouping panel and the header menu (#345), the cursor on group
  rows (#346), footer rows by default (#349), layouts that carry the grouping (#351) and
  groups that start collapsed (#352).

  Every test names, in its comment, the change to the product code that must turn it red. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.Grid.Layout, tyControls.StrConsts, tyControls.Painter, test.grid.groups;

type
  { The batch-1 test grid, with the few more doors batch 2 needs. }
  TGroup2Grid = class(TGroupGrid)
  public
    procedure KeyWith(AKey: Word; AShift: TShiftState);
    procedure CharKey(AChar: Char);
    procedure DoubleClickAt(X, Y: Integer);
  end;

  TGroup2HostForm = class(TForm)
  published
    Grid: TTyStringGrid;
  end;

  TTyGridGroups2Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    function  NewGrid: TGroup2Grid;
    { A, B, A, B, A in column 0; 10, 1, 20, 2, 30 in column 1. }
    function  NewRegionGrid: TGroup2Grid;
    { Two levels: (E, X), (E, Y), (N, X), (E, X) in columns 0 and 2, 1..4 in column 1. }
    function  NewTwoLevelGrid: TGroup2Grid;
    function  Col(G: TTyStringGrid; AIndex: Integer): TTyGridColumn;
    { The group headings in display order, each as level:key, and the data rows as #row. }
    function  Shown(G: TTyStringGrid): string;
    function  GroupCols(G: TTyStringGrid): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { --- #343: grouping in the form file --- }
    procedure TestGroupIndexAndDirectionStream;
    procedure TestAFormFragmentLoadsGrouped;
    procedure TestLevelsFollowGroupIndexWithGapsAndTies;
    procedure TestSettingGroupIndexGroupsTheRows;
    procedure TestGroupByColumnsWritesTheColumns;
    procedure TestEachLevelHasItsOwnDirection;
    procedure TestTheHeaderSortLeavesTheGroupsInOrder;
    procedure TestMovingAGroupedColumnKeepsItsLevel;
    procedure TestAnUndoneColumnDeleteRegroups;
    procedure TestColumnsClearedStraightUngroup;
    procedure TestAssignCarriesTheGrouping;
    procedure TestADirectionChangeKeepsTheCollapsedGroups;
    { --- #344: HideGroupedColumns --- }
    procedure TestHideGroupedColumnsStreams;
    procedure TestAGroupedColumnLeavesTheLayoutWhileGrouped;
    procedure TestItsVisibleIsNeverWritten;
    procedure TestTheCursorNeverLandsInAHiddenGroupedColumn;
    procedure TestTheSavedLayoutKeepsTheUsersVisible;
    procedure TestExportOfVisibleColumnsLeavesItOut;
    procedure TestAutoFillGivesItsWidthToTheOthers;
  end;

implementation

{ ---- TGroup2Grid ---- }

procedure TGroup2Grid.KeyWith(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
end;

procedure TGroup2Grid.CharKey(AChar: Char);
var
  c: Char;
begin
  c := AChar;
  KeyPress(c);
end;

procedure TGroup2Grid.DoubleClickAt(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
  MouseUp(mbLeft, [], X, Y);
  MouseDown(mbLeft, [ssDouble], X, Y);
  DblClick;
  MouseUp(mbLeft, [], X, Y);
end;

{ ---- fixture ---- }

procedure TTyGridGroups2Test.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }' +
    'TyGridGroupFooter { background: #FFFFFF; color: #000000; }');
end;

procedure TTyGridGroups2Test.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

function TTyGridGroups2Test.NewGrid: TGroup2Grid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TGroup2Grid.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 400, 300);
  for i := 0 to 3 do
  begin
    c := Result.Header.Columns.Add as TTyColumn;
    c.Width := 80;
  end;
  Result.Header.Options := Result.Header.Options - [hoVisible];
  Result.DefaultRowHeight := 20;
  Result.GridLines := False;
  Result.RowCount := 10;
end;

function TTyGridGroups2Test.NewRegionGrid: TGroup2Grid;
const
  K: array[0..4] of string = ('A', 'B', 'A', 'B', 'A');
  V: array[0..4] of string = ('10', '1', '20', '2', '30');
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 5;
  for i := 0 to 4 do
  begin
    Result.Cells[0, i] := K[i];
    Result.Cells[1, i] := V[i];
  end;
end;

function TTyGridGroups2Test.NewTwoLevelGrid: TGroup2Grid;
const
  K0: array[0..3] of string = ('E', 'E', 'N', 'E');
  K2: array[0..3] of string = ('X', 'Y', 'X', 'X');
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 4;
  for i := 0 to 3 do
  begin
    Result.Cells[0, i] := K0[i];
    Result.Cells[1, i] := IntToStr(i + 1);
    Result.Cells[2, i] := K2[i];
  end;
end;

function TTyGridGroups2Test.Col(G: TTyStringGrid; AIndex: Integer): TTyGridColumn;
begin
  Result := G.Header.Columns.Items[AIndex] as TTyGridColumn;
end;

function TTyGridGroups2Test.Shown(G: TTyStringGrid): string;
var
  p, gi: Integer;
  info: TTyGridGroupInfo;
begin
  Result := '';
  for p := 0 to G.DisplayRowCount - 1 do
    case G.RowKindAt(p, gi) of
      grkGroup:
        begin
          info := G.GroupInfo(gi);
          Result := Result + IntToStr(info.Level) + ':' + info.Key + ' ';
        end;
      grkGroupFooter: Result := Result + 'F ';
    else
      Result := Result + '#' + IntToStr(G.DisplayToData(p)) + ' ';
    end;
end;

function TTyGridGroups2Test.GroupCols(G: TTyStringGrid): string;
var
  a: TTyIntArray;
  i: Integer;
begin
  a := G.GroupColumns;
  Result := '';
  for i := 0 to High(a) do Result := Result + IntToStr(a[i]) + ' ';
end;

{ ==== #343: grouping in the form file ==== }

{ Red if GroupIndex or GroupDirection is not published (nothing written, nothing read back), or
  is written at its default. }
procedure TTyGridGroups2Test.TestGroupIndexAndDirectionStream;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
  i: Integer;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group2Host1';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    for i := 0 to 2 do Src.Grid.Header.Columns.Add;
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('no GroupIndex at its default', 0, Pos('GroupIndex', Txt.DataString));
    AssertEquals('no GroupDirection at its default', 0, Pos('GroupDirection', Txt.DataString));

    Col(Src.Grid, 1).GroupIndex := 0;
    Col(Src.Grid, 1).GroupDirection := sdDescending;
    Col(Src.Grid, 2).GroupIndex := 1;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertEquals('levels read back', '1 2 ', GroupCols(Dst.FindComponent('Grid') as TTyStringGrid));
    AssertTrue('direction read back',
      Col(Dst.FindComponent('Grid') as TTyStringGrid, 1).GroupDirection = sdDescending);
    AssertTrue('the other level keeps the default',
      Col(Dst.FindComponent('Grid') as TTyStringGrid, 2).GroupDirection = sdAscending);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if Loaded does not take the columns' grouping in (a form loads ungrouped), or if the
  columns are taken in while the form is read (a level is set before its column exists). }
procedure TTyGridGroups2Test.TestAFormFragmentLoadsGrouped;
const
  Form =
    'object Group2Host2: TGroup2HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 1'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '        GroupDirection = sdDescending'#10 +
    '      end>'#10 +
    '  end'#10 +
    'end'#10;
var
  Dst: TGroup2HostForm;
  Txt: TStringStream;
  MS: TMemoryStream;
  G: TTyStringGrid;
begin
  Dst := TGroup2HostForm.CreateNew(nil);
  Txt := TStringStream.Create(Form);
  MS := TMemoryStream.Create;
  try
    ObjectTextToBinary(Txt, MS);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    G := Dst.FindComponent('Grid') as TTyStringGrid;
    AssertEquals('grouped by column 2, then column 0', '2 0 ', GroupCols(G));
    G.RowCount := 3;
    G.Cells[0, 0] := 'a'; G.Cells[2, 0] := 'x';
    G.Cells[0, 1] := 'b'; G.Cells[2, 1] := 'y';
    G.Cells[0, 2] := 'a'; G.Cells[2, 2] := 'y';
    (G as TGroup2Grid).Reorder;     { an edit regroups nothing until the order is rebuilt }
    AssertEquals('column 2 descending outside, column 0 inside',
      '0:y 1:a #2 1:b #1 0:x 1:a #0 ', Shown(G));
  finally
    MS.Free;
    Txt.Free;
    Dst.Free;
  end;
end;

{ Red if the levels are not ordered by GroupIndex (column order instead), if a gap is taken
  for an empty level, or if a tie is broken otherwise than by the column's index. }
procedure TTyGridGroups2Test.TestLevelsFollowGroupIndexWithGapsAndTies;
var
  G: TGroup2Grid;
begin
  G := NewGrid;
  Col(G, 3).GroupIndex := 5;
  Col(G, 2).GroupIndex := 2;
  Col(G, 0).GroupIndex := 2;
  Col(G, 1).GroupIndex := 0;
  AssertEquals('by GroupIndex, a tie by index, the gaps are no levels', '1 0 2 3 ', GroupCols(G));
  Col(G, 1).GroupIndex := 9;
  AssertEquals('moved to the inside', '0 2 3 1 ', GroupCols(G));
  Col(G, 2).GroupIndex := -7;
  AssertEquals('below -1 is not grouped', -1, Col(G, 2).GroupIndex);
  AssertEquals('and out of the levels', '0 3 1 ', GroupCols(G));
end;

{ Red if setting GroupIndex on a column does not regroup the rows. }
procedure TTyGridGroups2Test.TestSettingGroupIndexGroupsTheRows;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  AssertEquals('not grouped', 0, G.GroupCount);
  Col(G, 0).GroupIndex := 0;
  AssertEquals('grouped by column 0', '0:A #0 #2 #4 0:B #1 #3 ', Shown(G));
  AssertEquals('GroupColumn', 0, G.GroupColumn);
  Col(G, 0).GroupIndex := -1;
  AssertEquals('ungrouped', 0, G.GroupCount);
  AssertEquals('every row', '#0 #1 #2 #3 #4 ', Shown(G));
end;

{ Red if GroupByColumns keeps a list of its own instead of writing the columns, leaves an
  earlier grouped column's GroupIndex, or resets GroupDirection. }
procedure TTyGridGroups2Test.TestGroupByColumnsWritesTheColumns;
var
  G: TGroup2Grid;
begin
  G := NewGrid;
  Col(G, 2).GroupDirection := sdDescending;
  G.GroupByColumns([2, 0, 2, 9]);
  AssertEquals('column 2 outermost', 0, Col(G, 2).GroupIndex);
  AssertEquals('column 0 next (the repeat and the stray index passed over)', 1, Col(G, 0).GroupIndex);
  AssertEquals('column 1 not grouped', -1, Col(G, 1).GroupIndex);
  AssertEquals('the grid agrees', '2 0 ', GroupCols(G));
  G.GroupByColumns([1]);
  AssertEquals('column 2 let go', -1, Col(G, 2).GroupIndex);
  AssertEquals('column 0 let go', -1, Col(G, 0).GroupIndex);
  AssertEquals('column 1 alone', 0, Col(G, 1).GroupIndex);
  AssertTrue('the direction is left alone', Col(G, 2).GroupDirection = sdDescending);
  G.UngroupRows;
  AssertEquals('ungrouped', -1, Col(G, 1).GroupIndex);
  AssertEquals('nothing grouped', '', GroupCols(G));
  G.RowCount := 2;
  G.Cells[1, 0] := 'a';
  G.Cells[1, 1] := 'b';
  G.GroupByColumn(1);
  G.CollapseGroup(0);
  G.GroupByColumn(1);
  AssertFalse('grouping by the same column again forgets the collapsed groups, as it did',
    G.GroupInfo(0).Collapsed);
end;

{ Red if a level's groups follow the grid's sort direction (or one direction for all levels)
  instead of their column's GroupDirection. }
procedure TTyGridGroups2Test.TestEachLevelHasItsOwnDirection;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  AssertEquals('both ascending', '0:E 1:X #0 #3 1:Y #1 0:N 1:X #2 ', Shown(G));
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('outer descending, inner ascending', '0:N 1:X #2 0:E 1:X #0 #3 1:Y #1 ', Shown(G));
  Col(G, 0).GroupDirection := sdAscending;
  Col(G, 2).GroupDirection := sdDescending;
  AssertEquals('outer ascending, inner descending', '0:E 1:Y #1 1:X #0 #3 0:N 1:X #2 ', Shown(G));
end;

{ Red if the header sort's direction still orders the groups (EffectiveSortKeys or
  OrderByGroupKeys reading FSortDir for the grouped columns). }
procedure TTyGridGroups2Test.TestTheHeaderSortLeavesTheGroupsInOrder;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.SortByColumn(1, sdDescending);
  AssertEquals('groups ascending, rows descending inside', '0:A #4 #2 #0 0:B #3 #1 ', Shown(G));
  G.SortByColumn(0, sdDescending);
  AssertEquals('sorting by the grouped column turns no group over', '0:A #0 #2 #4 0:B #1 #3 ', Shown(G));
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('only GroupDirection does', '0:B #1 #3 0:A #0 #2 #4 ', Shown(G));
  { the same with the host's keys (OrderByGroupKeys' other path) }
end;

{ Red if a column move remaps the grouping by screen place (the level would follow the place),
  or if an inserted column shifts the levels off their columns. }
procedure TTyGridGroups2Test.TestMovingAGroupedColumnKeepsItsLevel;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.MoveColumn(2, 0);
  AssertEquals('still column 0 then column 2', '0 2 ', GroupCols(G));
  AssertEquals('the same groups', '0:E 1:X #0 #3 1:Y #1 0:N 1:X #2 ', Shown(G));
  G.InsertColumn(1);
  AssertEquals('the indexes follow their columns', '0 3 ', GroupCols(G));
  AssertEquals('GroupIndex stays on the column', 1, Col(G, 3).GroupIndex);
  AssertEquals('the new column is not grouped', -1, Col(G, 1).GroupIndex);
end;

{ Red if the column snapshot leaves GroupIndex or GroupDirection out (an undone delete brings
  the column back ungrouped). }
procedure TTyGridGroups2Test.TestAnUndoneColumnDeleteRegroups;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  Col(G, 2).GroupDirection := sdDescending;
  G.DeleteColumn(2);
  AssertEquals('one level left', '0 ', GroupCols(G));
  G.Undo;
  AssertEquals('back at its level', 1, Col(G, 2).GroupIndex);
  AssertTrue('in its direction', Col(G, 2).GroupDirection = sdDescending);
  AssertEquals('the grid groups by it again', '0 2 ', GroupCols(G));
end;

{ Red if the grid does not work the grouping out again when the columns change behind its back
  (Header.Columns.Clear left it grouped by columns that are gone). }
procedure TTyGridGroups2Test.TestColumnsClearedStraightUngroup;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.Header.Columns.Add;
  AssertEquals('a column added is not grouped (it is heard of before its constructor ran)',
    '0 2 ', GroupCols(G));
  Col(G, 2).Index := 0;                    { the collection reordered: the levels follow }
  AssertEquals('column 2 (level 1) is index 0 now, column 0 (level 0) index 1',
    '1 0 ', GroupCols(G));
  Col(G, 0).Index := 2;                    { and back }
  AssertEquals('back', '0 2 ', GroupCols(G));
  G.Header.Columns.Delete(0);
  AssertEquals('the remaining grouped column, now at index 1', '1 ', GroupCols(G));
  G.Header.Columns.Clear;
  AssertEquals('nothing grouped', '', GroupCols(G));
  AssertEquals('no groups', 0, G.GroupCount);
end;

{ Red if TTyGridColumn.Assign leaves GroupIndex or GroupDirection behind. }
procedure TTyGridGroups2Test.TestAssignCarriesTheGrouping;
var
  A, B: TGroup2Grid;
begin
  A := NewTwoLevelGrid;
  B := NewTwoLevelGrid;
  Col(A, 2).GroupIndex := 0;
  Col(A, 2).GroupDirection := sdDescending;
  B.Header.Columns.Assign(A.Header.Columns);
  AssertEquals('grouped like A', '2 ', GroupCols(B));
  AssertTrue('in A''s direction', Col(B, 2).GroupDirection = sdDescending);
end;

{ Red if a direction change is treated as a regrouping (which forgets the collapsed groups). }
procedure TTyGridGroups2Test.TestADirectionChangeKeepsTheCollapsedGroups;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(0);
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('B first, A still collapsed', '0:B #1 #3 0:A ', Shown(G));
end;

{ ==== #344: HideGroupedColumns ==== }

{ Red if HideGroupedColumns is written at its default, or not published (not read back). }
procedure TTyGridGroups2Test.TestHideGroupedColumnsStreams;
var
  Src, Dst: TGroup2HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
begin
  Src := TGroup2HostForm.CreateNew(nil);
  Dst := TGroup2HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group2Host3';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    AssertFalse('off by default', Src.Grid.HideGroupedColumns);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('the default is not written', 0, Pos('HideGroupedColumns', Txt.DataString));
    Src.Grid.HideGroupedColumns := True;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back', (Dst.FindComponent('Grid') as TTyStringGrid).HideGroupedColumns);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if a grouped column keeps its place while HideGroupedColumns is on (width, hit), or does
  not come back when ungrouped or when the property is turned off. }
procedure TTyGridGroups2Test.TestAGroupedColumnLeavesTheLayoutWhileGrouped;
var
  G: TGroup2Grid;
  left1, y: Integer;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  left1 := G.ColLeft(1);
  AssertEquals('not grouped: shown', G.Scale(80), G.ColWidth(1));
  G.GroupByColumn(1);
  AssertEquals('grouped: no width', 0, G.ColWidth(1));
  AssertTrue('hidden', G.IsHiddenColumn(1));
  AssertEquals('column 2 stands where it stood', left1, G.ColLeft(2));
  y := G.RowRectAt(1).Top + 3;
  AssertEquals('a click there is on column 2', 2, G.HitAt(left1 + 5, y).Col);
  G.HideGroupedColumns := False;
  AssertEquals('turned off: back', G.Scale(80), G.ColWidth(1));
  AssertFalse('not hidden', G.IsHiddenColumn(1));
  G.HideGroupedColumns := True;
  AssertEquals('on again: gone', 0, G.ColWidth(1));
  G.UngroupRows;
  AssertEquals('ungrouped: back', G.Scale(80), G.ColWidth(1));
  AssertEquals('column 2 after it again', left1 + G.Scale(80), G.ColLeft(2));
end;

{ Red if hiding a grouped column writes its Visible (or coVisible), so that ungrouping, the form
  or the layout loses what the user set. }
procedure TTyGridGroups2Test.TestItsVisibleIsNeverWritten;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  G.GroupByColumn(1);
  AssertTrue('Visible stays True', Col(G, 1).Visible);
  AssertTrue('coVisible stays', coVisible in Col(G, 1).Options);
  G.HideColumn(1);                       { the user hides it as well }
  G.UngroupRows;
  AssertFalse('the user''s Visible is kept', Col(G, 1).Visible);
  AssertEquals('so it stays hidden', 0, G.ColWidth(1));
  G.ShowColumn(1);
  AssertEquals('and comes back when shown', G.Scale(80), G.ColWidth(1));
end;

{ Red if the cursor can stand in, or move into, a grouped column hidden by HideGroupedColumns. }
procedure TTyGridGroups2Test.TestTheCursorNeverLandsInAHiddenGroupedColumn;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.Col := 1;
  G.HideGroupedColumns := True;
  G.GroupByColumn(1);
  AssertFalse('moved off the column that went', G.Col = 1);
  G.Col := 0;
  G.KeyWith(VK_RIGHT, []);
  AssertEquals('Right steps over it', 2, G.Col);
  G.KeyWith(VK_LEFT, []);
  AssertEquals('Left steps over it', 0, G.Col);
  G.Col := 1;
  AssertFalse('nor can code put it there', G.Col = 1);
end;

{ Red if the saved layout records the grouped column as hidden (the user's Visible lost on the
  next load). }
procedure TTyGridGroups2Test.TestTheSavedLayoutKeepsTheUsersVisible;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  G.GroupByColumn(1);
  G.HideColumn(3);
  s := G.SaveLayoutToString;
  H := NewRegionGrid;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertTrue('the grouped column was visible for the user', Col(H, 1).Visible);
  AssertFalse('the column the user hid is hidden', Col(H, 3).Visible);
end;

{ Red if the export of the visible columns still writes a grouped column HideGroupedColumns
  hides. }
procedure TTyGridGroups2Test.TestExportOfVisibleColumnsLeavesItOut;
var
  G: TGroup2Grid;
  csv: string;
begin
  G := NewRegionGrid;
  G.HideGroupedColumns := True;
  G.GroupByColumn(0);
  csv := G.SaveToCSVText(',', -1, -1, -1, -1, False, True);
  AssertEquals('no key column in the visible export', 0, Pos('A', csv));
  csv := G.SaveToCSVText(',', -1, -1, -1, -1, False, False);
  AssertTrue('the full export still has it', Pos('A', csv) > 0);
end;

{ Red if AutoFillColumns still counts the hidden grouped column (it keeps part of the width and
  the others do not fill the view). }
procedure TTyGridGroups2Test.TestAutoFillGivesItsWidthToTheOthers;
var
  G: TGroup2Grid;
  before: Integer;
begin
  G := NewRegionGrid;
  G.AutoFillColumns := True;
  G.HideGroupedColumns := True;
  before := G.ColWidth(0);
  G.GroupByColumn(1);
  AssertTrue('the shown columns are wider', G.ColWidth(0) > before);
  AssertTrue('and fill the view', G.ColWidth(0) + G.ColWidth(2) + G.ColWidth(3) >= 4 * before - 3);
end;

initialization
  RegisterClass(TGroup2HostForm);
  RegisterClass(TGroup2Grid);
  RegisterTest(TTyGridGroups2Test);
end.
