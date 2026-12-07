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
    function  ToggleRectAt(APos: Integer): TRect;
    function  SubtotalsOnRow(AGroupIndex: Integer): Boolean;
    { where no vertical grid line crosses heading row APos (RowLineGap), as (from, to) }
    function  HeadingGap(APos: Integer): TPoint;
  end;

  TGroup2HostForm = class(TForm)
  published
    Grid: TTyStringGrid;
  end;

  TTyGridGroups2Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FFocusEvents: Integer;
    FFocusLog: string;
    procedure HookFocusChange(Sender: TObject);
    { rows 0, 2, 4 ... roots, the odd rows their children }
    procedure HookTwoLevels(Sender: TObject; ARow: Integer; var ALevel: Integer);
    { the region grid grouped by column 0: A #0 #2 #4 B #1 #3, OnFocusedGroupChange hooked }
    function  NewFocusGrid: TGroup2Grid;
    function  NewGrid: TGroup2Grid;
    { A, B, A, B, A in column 0; 10, 1, 20, 2, 30 in column 1. }
    function  NewRegionGrid: TGroup2Grid;
    { Two levels: (E, X), (E, Y), (N, X), (E, X) in columns 0 and 2, 1..4 in column 1. }
    function  NewTwoLevelGrid: TGroup2Grid;
    { Rows over three levels: (E X p) (E X q) (E Y p) (N X p) in columns 0, 2, 3. }
    function  NewThreeLevelGrid: TGroup2Grid;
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
    { --- #346: the cursor on group rows --- }
    procedure TestUpAndDownStopOnGroupRows;
    procedure TestHomeEndAndPagesStopOnGroupRows;
    procedure TestFootersNeverHoldTheCursor;
    procedure TestLeftRightMinusPlusOnAGroupRow;
    procedure TestStarExpandsEverythingBelowAndEnterToggles;
    procedure TestNothingEditsOnAGroupRow;
    procedure TestSelectionLeavesGroupRowsOut;
    procedure TestTheGroupVanishingUnderTheCursor;
    procedure TestClickFocusesAndDoubleClickToggles;
    procedure TestAltArrowsOnADataRow;
    procedure TestGroupToggleStreams;
    procedure TestTheFocusedGroupRowHasTheCursorLook;
    { --- #349: footer rows by default --- }
    procedure TestGroupFootersDefaultsToWhenExpanded;
    procedure TestWhereTheSubtotalsGo;
    procedure TestAnExpandedGroupsCaptionRunsAcross;
    procedure TestTheDefaultThemeTintsAGroupRow;
    procedure TestAnExpandedHeadingDrawsNoSubtotal;
    { --- #351: layouts carry the grouping --- }
    procedure TestALayoutCarriesTheGrouping;
    procedure TestCollapsedKeysWithSeparatorsSurvive;
    procedure TestAVersionOneLayoutStillLoads;
    procedure TestAVersionTwoLayoutForOtherColumnsIsRefused;
    procedure TestALayoutLeavesTheTreeAlone;
    procedure TestTheStateStreamCarriesTheGrouping;
    procedure TestACollapsedGroupFilteredOutIsSaved;
    { --- #352: groups that start collapsed --- }
    procedure TestGroupsExpandedLevelsDecidesTheStart;
    procedure TestANewGroupFollowsTheRule;
    procedure TestTheUsersTogglesOutliveARebuild;
    procedure TestGroupsExpandedLevelsLoadsFromTheForm;
    procedure TestALayoutUnderTheRuleKeepsItsOpenGroups;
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

function TGroup2Grid.ToggleRectAt(APos: Integer): TRect;
begin
  Result := GroupToggleRect(APos);
end;

function TGroup2Grid.HeadingGap(APos: Integer): TPoint;
var
  a, b: Integer;
begin
  if not RowLineGap(APos, GridMetrics, a, b) then Exit(Point(-1, -1));
  Result := Point(a, b);
end;

function TGroup2Grid.SubtotalsOnRow(AGroupIndex: Integer): Boolean;
begin
  Result := (GroupCount >= 0) and GroupRowShowsSubtotals(AGroupIndex);   { the order built }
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

{ ==== #346: the cursor on group rows ==== }

procedure TTyGridGroups2Test.HookFocusChange(Sender: TObject);
begin
  Inc(FFocusEvents);
  FFocusLog := FFocusLog + IntToStr((Sender as TTyStringGrid).FocusedGroup) + ';';
end;

{ The region grid grouped by column 0: A(0) #0 #2 #4 B(1) #1 #3 -- positions 0..7. }
function TTyGridGroups2Test.NewFocusGrid: TGroup2Grid;
begin
  Result := NewRegionGrid;
  Result.GroupByColumn(0);
  Result.OnFocusedGroupChange := @HookFocusChange;
  FFocusEvents := 0;
  FFocusLog := '';
end;

{ Red if Up / Down step over the group rows (RowStep's data rows only), or if a group row the
  cursor stands on is not FocusedGroup, or if Row is moved off its data row by it. }
procedure TTyGridGroups2Test.TestUpAndDownStopOnGroupRows;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.Row := 1;                              { B's first row, position 5 }
  AssertEquals('on a data row', -1, G.FocusedGroup);
  G.KeyWith(VK_UP, []);
  AssertEquals('Up stops on B''s heading', 1, G.FocusedGroup);
  AssertEquals('Row keeps the data row', 1, G.Row);
  G.KeyWith(VK_UP, []);
  AssertEquals('Up again: A''s last row', -1, G.FocusedGroup);
  AssertEquals('Row', 4, G.Row);
  G.KeyWith(VK_DOWN, []);
  AssertEquals('Down: B''s heading', 1, G.FocusedGroup);
  G.KeyWith(VK_DOWN, []);
  AssertEquals('Down: off it', -1, G.FocusedGroup);
  AssertEquals('onto B''s first row', 1, G.Row);
  AssertEquals('one event per change', 4, FFocusEvents);
  AssertEquals('what each event saw', '1;-1;1;-1;', FFocusLog);
  G.KeyWith(VK_UP, []);
  AssertEquals('Up: B''s heading again, Row kept', 1, G.Row);
  G.KeyWith(VK_DOWN, []);
  AssertEquals('Down onto the very row Row kept leaves the group row', -1, G.FocusedGroup);
  AssertEquals('Row', 1, G.Row);
end;

{ Red if Ctrl+Home / Ctrl+End, PgUp / PgDn or Home / End on a group row skip the group rows. }
procedure TTyGridGroups2Test.TestHomeEndAndPagesStopOnGroupRows;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.Row := 3;
  G.KeyWith(VK_HOME, [ssCtrl]);
  AssertEquals('Ctrl+Home: the first row is A''s heading', 0, G.FocusedGroup);
  G.KeyWith(VK_END, []);
  AssertEquals('End on a group row: the last row', -1, G.FocusedGroup);
  AssertEquals('which is #3', 3, G.Row);
  G.KeyWith(VK_HOME, []);
  AssertEquals('Home on a data row stays on it (first column)', -1, G.FocusedGroup);
  G.KeyWith(VK_UP, []);
  G.KeyWith(VK_UP, []);
  AssertEquals('two up: B''s heading', 1, G.FocusedGroup);
  G.KeyWith(VK_HOME, []);
  AssertEquals('Home on a group row: the first row', 0, G.FocusedGroup);
  G.KeyWith(VK_NEXT, []);
  AssertEquals('PgDn from the top of a tall view: the last row', -1, G.FocusedGroup);
  G.KeyWith(VK_PRIOR, []);
  AssertEquals('PgUp: back to the heading on top', 0, G.FocusedGroup);
end;

{ Red if a footer row can hold the cursor. }
procedure TTyGridGroups2Test.TestFootersNeverHoldTheCursor;
var
  G: TGroup2Grid;
  p, gi: Integer;
  saw: string;
begin
  G := NewFocusGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupFooters := gfWhenExpanded;      { A #0 #2 #4 F B #1 #3 F }
  G.KeyWith(VK_HOME, [ssCtrl]);
  saw := '';
  for p := 0 to 9 do
  begin
    if G.FocusedGroup >= 0 then saw := saw + 'G' else saw := saw + 'd';
    G.KeyWith(VK_DOWN, []);
  end;
  AssertEquals('headings and rows, no footer', 'GdddGddddd', saw);
  gi := -1;
  AssertTrue('the last position is a footer', G.RowKindAt(G.DisplayRowCount - 1, gi) = grkGroupFooter);
  G.KeyWith(VK_END, [ssCtrl]);
  AssertEquals('Ctrl+End stops on the last data row', 3, G.Row);
  AssertEquals('not on a group', -1, G.FocusedGroup);
end;

{ Red if Left / '-' do not collapse a group row (or on a collapsed one do not go to the parent),
  Right / '+' do not expand, or RTL does not swap Left and Right. }
procedure TTyGridGroups2Test.TestLeftRightMinusPlusOnAGroupRow;
var
  G: TGroup2Grid;
  fg: Integer;
begin
  G := NewTwoLevelGrid;                    { E: X(#0 #3) Y(#1); N: X(#2) }
  G.GroupByColumns([0, 2]);
  G.KeyWith(VK_HOME, [ssCtrl]);
  G.KeyWith(VK_DOWN, []);                  { E/X }
  fg := G.FocusedGroup;
  AssertEquals('on E/X', 'X', G.GroupInfo(fg).Key);
  G.KeyWith(VK_LEFT, []);
  AssertTrue('Left collapses', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.KeyWith(VK_LEFT, []);
  AssertEquals('Left on a collapsed group: the parent', 'E', G.GroupInfo(G.FocusedGroup).Key);
  AssertFalse('which stays open', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.KeyWith(VK_SUBTRACT, []);
  G.CharKey('-');                          { the pad key's own character: swallowed }
  AssertTrue('pad minus collapses E', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('once: still on E', 'E', G.GroupInfo(G.FocusedGroup).Key);
  G.KeyWith(VK_RIGHT, []);
  AssertFalse('Right expands', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.CharKey('-');
  AssertTrue('the - character collapses', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.CharKey('+');
  AssertFalse('the + character expands', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.BiDiMode := bdRightToLeft;
  G.KeyWith(VK_RIGHT, []);
  AssertTrue('RTL: Right collapses', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.KeyWith(VK_LEFT, []);
  AssertFalse('RTL: Left expands', G.GroupInfo(G.FocusedGroup).Collapsed);
  G.BiDiMode := bdLeftToRight;
  G.KeyWith(VK_DOWN, []);                  { E/X, collapsed since the start }
  G.KeyWith(VK_RIGHT, []);                 { open }
  G.KeyWith(VK_SUBTRACT, []);
  G.CharKey('-');                          { the pad key's character: acted on once only }
  AssertEquals('still on E/X', 'X', G.GroupInfo(G.FocusedGroup).Key);
  AssertTrue('collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
end;

{ Red if '*' expands only the group itself, or Enter does not toggle it. }
procedure TTyGridGroups2Test.TestStarExpandsEverythingBelowAndEnterToggles;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.CollapseAllGroups;
  G.KeyWith(VK_HOME, [ssCtrl]);           { E }
  G.CharKey('*');
  AssertEquals('E and both of its groups open; N and N/X shut',
    '0:E 1:X #0 #3 1:Y #1 0:N ', Shown(G));
  G.KeyWith(VK_RETURN, []);
  AssertEquals('Enter toggles E', '0:E 0:N ', Shown(G));
  G.KeyWith(VK_RETURN, []);
  AssertEquals('and back', '0:E 1:X #0 #3 1:Y #1 0:N ', Shown(G));
end;

{ Red if nothing stops editing on a group row: F2, typing, Delete, Space and paste reach the
  data cell the cursor last had. }
procedure TTyGridGroups2Test.TestNothingEditsOnAGroupRow;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.Col := 1;
  G.Row := 0;
  G.KeyWith(VK_UP, []);                    { A's heading }
  AssertEquals('on A', 0, G.FocusedGroup);
  G.KeyWith(VK_F2, []);
  AssertFalse('F2 opens no editor', G.EditorMode);
  G.CharKey('7');
  AssertFalse('typing opens no editor', G.EditorMode);
  AssertEquals('and writes nothing', '10', G.Cells[1, 0]);
  G.KeyWith(VK_DELETE, []);
  AssertFalse('Delete opens no editor', G.EditorMode);
  AssertFalse('BeginEdit refuses', G.BeginEdit);
end;

{ Red if the selection (or SelectAll) counts a group or footer row, or the data cell the cursor
  last had stays selected while a group row has the cursor. }
procedure TTyGridGroups2Test.TestSelectionLeavesGroupRowsOut;
var
  G: TGroup2Grid;
begin
  G := NewFocusGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupFooters := gfWhenExpanded;
  G.Row := 0;
  AssertEquals('a data cell selected', 1, G.SelectedCellCount);
  G.KeyWith(VK_UP, []);
  AssertEquals('on a group row nothing is selected', 0, G.SelectedCellCount);
  G.SelectAll;
  AssertEquals('SelectAll leaves the group row', -1, G.FocusedGroup);
  AssertEquals('every data cell, no heading, no footer', 5 * 4, G.SelectedCellCount);
end;

{ Red if FocusedGroup is left naming a group that is gone, or an index out of range, after a
  filter or a regrouped edit takes the group away; it falls back to a row that is shown. }
procedure TTyGridGroups2Test.TestTheGroupVanishingUnderTheCursor;
var
  G: TGroup2Grid;
  i: Integer;
begin
  G := NewFocusGrid;
  G.Row := 1;
  G.KeyWith(VK_UP, []);                    { B }
  AssertEquals('on B', 1, G.FocusedGroup);
  G.SetColumnFilter(0, 'A');                     { B is filtered out }
  AssertTrue('a valid answer', G.FocusedGroup < G.GroupCount);
  AssertEquals('A''s heading is what is left: no group focused or A', True,
    (G.FocusedGroup = -1) or (G.GroupInfo(G.FocusedGroup).Key = 'A'));
  AssertTrue('the cursor is on something shown',
    (G.FocusedGroup >= 0) or (G.DataPos(G.Row) >= 0));
  G.ClearFilters;
  G.Row := 1;
  G.KeyWith(VK_UP, []);                    { B again }
  for i := 0 to G.RowCount - 1 do
    if G.Cells[0, i] = 'B' then G.Cells[0, i] := 'A';
  G.Reorder;                               { the edit regroups when the order is built }
  AssertTrue('no index out of range', G.FocusedGroup < G.GroupCount);
  AssertTrue('on something shown', (G.FocusedGroup >= 0) or (G.DataPos(G.Row) >= 0));

  { a group hidden under its collapsed parent hands the cursor to the parent's row }
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.Row := 2;                              { N/X's row }
  G.KeyWith(VK_UP, []);                    { N/X }
  AssertEquals('on N/X', 1, G.GroupInfo(G.FocusedGroup).Level);
  G.CollapseGroup(3);                      { N, from code }
  AssertEquals('on N now (not the first row, E)', 'N', G.GroupInfo(G.FocusedGroup).Key);
  AssertEquals('at level 0', 0, G.GroupInfo(G.FocusedGroup).Level);
end;

{ Red if a click on a group row toggles it (gtButton), if it does not focus it, if a
  double-click does not toggle it, or if gtRowClick does not bring the old toggling back. }
procedure TTyGridGroups2Test.TestClickFocusesAndDoubleClickToggles;
var
  G: TGroup2Grid;
  r, tg: TRect;
begin
  G := NewFocusGrid;
  AssertTrue('gtButton by default', G.GroupToggle = gtButton);
  r := G.RowRectAt(4);                     { B's heading }
  G.ClickAt(r.Left + 150, (r.Top + r.Bottom) div 2);
  AssertEquals('the click focuses B', 1, G.FocusedGroup);
  AssertFalse('and does not toggle it', G.GroupInfo(1).Collapsed);
  G.DoubleClickAt(r.Left + 150, (r.Top + r.Bottom) div 2);
  AssertTrue('a double-click toggles it', G.GroupInfo(1).Collapsed);
  tg := G.ToggleRectAt(4);
  G.ClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
  AssertFalse('a click on its mark toggles it', G.GroupInfo(1).Collapsed);
  G.DoubleClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
  AssertFalse('a double-click on the mark toggles twice, not three times', G.GroupInfo(1).Collapsed);
  G.GroupToggle := gtRowClick;
  G.ClickAt(r.Left + 150, (r.Top + r.Bottom) div 2);
  AssertTrue('gtRowClick: any click toggles', G.GroupInfo(1).Collapsed);
  AssertEquals('and focuses', 1, G.FocusedGroup);
end;

{ Red if Alt+Left on a data row does not collapse its innermost group and put the cursor on
  it, or Alt+Right does not expand. }
procedure TTyGridGroups2Test.TestAltArrowsOnADataRow;
var
  G: TGroup2Grid;
begin
  G := NewTwoLevelGrid;
  G.GroupByColumns([0, 2]);
  G.Row := 3;                              { E/X }
  G.KeyWith(VK_LEFT, [ssAlt]);
  AssertEquals('on the innermost group', 'X', G.GroupInfo(G.FocusedGroup).Key);
  AssertEquals('of E', 1, G.GroupInfo(G.FocusedGroup).Level);
  AssertTrue('collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('Row kept', 3, G.Row);
  G.KeyWith(VK_DOWN, []);
  G.KeyWith(VK_DOWN, []);                  { E/Y heading, #1 }
  AssertEquals('on #1', 1, G.Row);
  G.CollapseGroup(G.GroupCount - 1);       { anything; then Alt+Right on #1 expands its own }
  G.KeyWith(VK_RIGHT, [ssAlt]);
  AssertEquals('Alt+Right leaves the cursor on the row', -1, G.FocusedGroup);
end;

{ Red if GroupToggle is not published or is written at its default. }
procedure TTyGridGroups2Test.TestGroupToggleStreams;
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
    Src.Name := 'Group2Host4';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('the default is not written', 0, Pos('GroupToggle', Txt.DataString));
    Src.Grid.GroupToggle := gtRowClick;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back', (Dst.FindComponent('Grid') as TTyStringGrid).GroupToggle = gtRowClick);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if a focused group row is painted like any group row (no cursor look). Paint test:
  DoubleBuffered set explicitly. }
procedure TTyGridGroups2Test.TestTheFocusedGroupRowHasTheCursorLook;
var
  G: TGroup2Grid;
  B: TBGRABitmap;
  r, rd: TRect;
  px, px0, pd: TBGRAPixel;
begin
  FCtl.LoadThemeCss(
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridCell:selected { background: #0000FF; color: #FFFFFF; }' +
    'TyGridActiveCell { background: #00FF00; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }');
  G := NewFocusGrid;
  G.DoubleBuffered := False;
  r := G.RowRectAt(4);                     { B's heading }
  rd := G.RowRectAt(5);                    { #1, the row Row keeps }
  B := G.Render;
  try
    px0 := B.GetPixel(r.Left + 300, (r.Top + r.Bottom) div 2);
  finally
    B.Free;
  end;
  G.Row := 1;
  G.KeyWith(VK_UP, []);
  B := G.Render;
  try
    px := B.GetPixel(r.Left + 300, (r.Top + r.Bottom) div 2);
    pd := B.GetPixel(rd.Left + 3, (rd.Top + rd.Bottom) div 2);
  finally
    B.Free;
  end;
  AssertEquals('not blue before', 255, Integer(px0.red));
  AssertEquals('the selection''s blue on the focused row', 255, Integer(px.blue));
  AssertEquals('no red in it', 0, Integer(px.red));
  AssertEquals('the row Row keeps wears no cursor (not green)', 255, Integer(pd.red));
  AssertEquals('nor the selection (not blue)', 255, Integer(pd.green));
end;

{ ==== #349: footer rows by default ==== }

{ Red if GroupFooters still defaults to gfNone (constructor or the declared default). }
procedure TTyGridGroups2Test.TestGroupFootersDefaultsToWhenExpanded;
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
    Src.Name := 'Group2Host6';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    AssertTrue('gfWhenExpanded', Src.Grid.GroupFooters = gfWhenExpanded);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('the default is not written', 0, Pos('GroupFooters', Txt.DataString));
    Src.Grid.GroupFooters := gfNone;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('gfNone is written and read back',
      (Dst.FindComponent('Grid') as TTyStringGrid).GroupFooters = gfNone);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if a group row draws its subtotals where a footer row carries them, or leaves them off
  where none does. The matrix {gfNone, gfWhenExpanded, gfAlways} x {expanded, collapsed} x
  ShowGroupSubtotals, on the layout routine. }
procedure TTyGridGroups2Test.TestWhereTheSubtotalsGo;
const
  { [footers][collapsed][show] -> on the group row }
  Want: array[TTyGridGroupFooters, Boolean, Boolean] of Boolean = (
    { gfNone }         ((False, True), (False, True)),
    { gfWhenExpanded } ((False, False), (False, True)),
    { gfAlways }       ((False, False), (False, False)));
var
  G: TGroup2Grid;
  f: TTyGridGroupFooters;
  c, s: Boolean;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  for f := Low(TTyGridGroupFooters) to High(TTyGridGroupFooters) do
    for c := False to True do
      for s := False to True do
      begin
        G.GroupFooters := f;
        G.ShowGroupSubtotals := s;
        if c then G.CollapseGroup(0) else G.ExpandGroup(0);
        AssertEquals(Format('footers %d, collapsed %s, show %s',
          [Ord(f), BoolToStr(c, True), BoolToStr(s, True)]),
          Want[f, c, s], G.SubtotalsOnRow(0));
      end;
end;

{ Red if an expanded group's caption still carries the subtotals of the columns it covers when
  its footer row shows them (the default), or a collapsed one's lacks them. }
procedure TTyGridGroups2Test.TestAnExpandedGroupsCaptionRunsAcross;
var
  G: TGroup2Grid;
begin
  G := NewRegionGrid;
  G.SetColumnAggregate(0, gagCount);       { under the caption }
  G.GroupByColumn(0);
  AssertTrue('precondition: a subtotal to append', G.GroupFooterText(0, 0) <> '');
  AssertEquals('expanded: no subtotal appended (the footer row has it)', 0,
    Pos(G.GroupFooterText(0, 0), G.GroupCaption(0)));
  G.CollapseGroup(0);
  AssertTrue('collapsed: the subtotal moves into the caption',
    Pos(G.GroupFooterText(0, 0), G.GroupCaption(0)) > 0);
end;

{ Red if the default theme draws a group row like a data row (no tint). Paint test,
  DoubleBuffered set explicitly, the shipped default theme (no controller). }
procedure TTyGridGroups2Test.TestTheDefaultThemeTintsAGroupRow;
var
  G: TGroup2Grid;
  B: TBGRABitmap;
  rg, rd: TRect;
  pg, pd: TBGRAPixel;
begin
  G := NewRegionGrid;
  G.Controller := nil;
  G.DoubleBuffered := False;
  G.GroupByColumn(0);
  rg := G.RowRectAt(0);
  rd := G.RowRectAt(1);
  B := G.Render;
  try
    pg := B.GetPixel(rg.Right - 20, (rg.Top + rg.Bottom) div 2);
    pd := B.GetPixel(rd.Right - 20, (rd.Top + rd.Bottom) div 2);
  finally
    B.Free;
  end;
  AssertTrue('the group row is tinted',
    (pg.red <> pd.red) or (pg.green <> pd.green) or (pg.blue <> pd.blue));
end;

{ Red if the heading row still paints its subtotals under their columns while its footer row
  carries them (the painting not asking GroupRowShowsSubtotals). Paint test, DoubleBuffered
  set explicitly. }
procedure TTyGridGroups2Test.TestAnExpandedHeadingDrawsNoSubtotal;
var
  G: TGroup2Grid;
  B: TBGRABitmap;
  r: TRect;
  ink: Integer;

  function InkUnderColumn1: Integer;
  var
    x, y: Integer;
    px: TBGRAPixel;
  begin
    Result := 0;
    B := G.Render;
    try
      for y := r.Top + 2 to r.Bottom - 3 do
        for x := G.ColLeft(1) + 2 to G.ColLeft(1) + G.ColWidth(1) - 2 do
        begin
          px := B.GetPixel(x, y);
          if px.red + px.green + px.blue < 400 then Inc(Result);
        end;
    finally
      B.Free;
    end;
  end;

begin
  G := NewRegionGrid;
  G.DoubleBuffered := False;
  G.SetColumnAggregate(1, gagSum);
  G.GroupByColumn(0);
  r := G.RowRectAt(0);                     { A's heading, expanded: its footer has the sum }
  ink := InkUnderColumn1;
  AssertEquals('expanded: nothing under column 1 on the heading', 0, ink);
  AssertTrue('expanded: no vertical line crosses the heading anywhere',
    G.HeadingGap(0).Y >= G.ColLeft(3) + G.ColWidth(3));
  G.CollapseGroup(0);
  r := G.RowRectAt(0);
  ink := InkUnderColumn1;
  AssertTrue('collapsed: the sum is on the heading', ink > 0);
  AssertTrue('collapsed: the lines stop only under the caption',
    G.HeadingGap(0).Y < G.ColLeft(1));
end;

procedure TTyGridGroups2Test.HookTwoLevels(Sender: TObject; ARow: Integer;
  var ALevel: Integer);
begin
  ALevel := ARow mod 2;
end;

{ ==== #351: layouts carry the grouping ==== }

{ Red if the layout leaves the grouped columns, their levels or directions, or the collapsed
  groups out, or still writes the /1 tag. }
procedure TTyGridGroups2Test.TestALayoutCarriesTheGrouping;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewTwoLevelGrid;
  Col(G, 0).GroupIndex := 0;
  Col(G, 2).GroupIndex := 3;
  Col(G, 0).GroupDirection := sdDescending;
  G.CollapseGroup(G.GroupCount - 1);       { E/Y: the last group, N first when descending }
  s := G.SaveLayoutToString;
  AssertEquals('the new tag', 1, Pos('TYGRIDLAYOUT/2|', s));
  H := NewTwoLevelGrid;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('the same columns at the same levels', '0 2 ', GroupCols(H));
  AssertEquals('the level itself', 3, Col(H, 2).GroupIndex);
  AssertTrue('the direction', Col(H, 0).GroupDirection = sdDescending);
  AssertEquals('the same groups collapsed', Shown(G), Shown(H));
end;

{ Red if a key holding |, , or : (or a quote) breaks the collapsed list. }
procedure TTyGridGroups2Test.TestCollapsedKeysWithSeparatorsSurvive;
const
  K: array[0..4] of string = ('a|b', 'c,d', 'e:f', 'g"h', 'i%2Cj');
var
  G, H: TGroup2Grid;
  i: Integer;
  s: string;
begin
  G := NewGrid;
  G.RowCount := 5;
  for i := 0 to 4 do G.Cells[0, i] := K[i];
  G.GroupByColumn(0);
  G.CollapseAllGroups;
  G.ExpandGroup(4);                        { i%2Cj stays open }
  s := G.SaveLayoutToString;
  H := NewGrid;
  H.RowCount := 5;
  for i := 0 to 4 do H.Cells[0, i] := K[i];
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('each group as it was', Shown(G), Shown(H));
  AssertEquals('all five keys are groups', 5, H.GroupCount);
end;

{ Red if a layout saved under /1 no longer loads, or if loading it touches the grouping. }
procedure TTyGridGroups2Test.TestAVersionOneLayoutStillLoads;
var
  G: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(1);
  s := G.SaveLayoutToString;
  s := 'TYGRIDLAYOUT/1' + Copy(s, Pos('|', s), Pos('|groups=', s) - Pos('|', s));
  Col(G, 1).Width := 33;
  AssertTrue('a /1 string loads', G.LoadLayoutFromString(s));
  AssertEquals('its widths apply', 80, Col(G, 1).Width);
  AssertEquals('the grouping is untouched', '0:A #0 #2 #4 0:B ', Shown(G));
end;

{ Red if a /2 string for another number of columns is applied (in part). }
procedure TTyGridGroups2Test.TestAVersionTwoLayoutForOtherColumnsIsRefused;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.GroupByColumn(1);
  s := G.SaveLayoutToString;
  H := NewRegionGrid;
  H.Header.Columns.Add;
  H.GroupByColumn(0);
  AssertFalse('refused', H.LoadLayoutFromString(s));
  AssertEquals('grouping untouched', '0 ', GroupCols(H));
  AssertFalse('a grouped column out of range is refused too',
    G.LoadLayoutFromString(StringReplace(s, '|groups=1:', '|groups=9:', [])));
  AssertEquals('and G is as it was', '1 ', GroupCols(G));
end;

{ Red if loading a layout changes a tree node's collapsed state. }
procedure TTyGridGroups2Test.TestALayoutLeavesTheTreeAlone;
var
  G: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.TreeColumn := 1;
  G.OnGetNodeLevel := @HookTwoLevels;
  G.CollapseNode(0);
  s := G.SaveLayoutToString;
  G.ExpandNode(0);
  G.CollapseNode(2);
  AssertTrue('loads', G.LoadLayoutFromString(s));
  AssertFalse('node 0 as the user left it', G.NodeCollapsed(0));
  AssertTrue('node 2 as the user left it', G.NodeCollapsed(2));
end;

{ Red if SaveToStream's state leaves the grouping behind. }
procedure TTyGridGroups2Test.TestTheStateStreamCarriesTheGrouping;
var
  G, H: TGroup2Grid;
  MS: TMemoryStream;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  Col(G, 0).GroupDirection := sdDescending;
  G.CollapseGroup(0);
  MS := TMemoryStream.Create;
  try
    G.SaveToStream(MS);
    MS.Position := 0;
    H := NewGrid;
    H.LoadFromStream(MS);
    AssertEquals('grouped and collapsed the same', Shown(G), Shown(H));
  finally
    MS.Free;
  end;
end;


{ Red if the layout keeps only the collapsed groups the grid shows now: one filtered out comes
  back expanded. }
procedure TTyGridGroups2Test.TestACollapsedGroupFilteredOutIsSaved;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewRegionGrid;
  G.GroupByColumn(0);
  G.CollapseGroup(1);                      { B }
  G.SetColumnFilter(0, 'A');               { B is not there now }
  s := G.SaveLayoutToString;
  H := NewRegionGrid;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('B comes up collapsed', '0:A #0 #2 #4 0:B ', Shown(H));
end;

{ ==== #352: groups that start collapsed ==== }

{ Rows over three levels: (E X p) (E X q) (E Y p) (N X p) in columns 0, 2, 3. }
function TTyGridGroups2Test.NewThreeLevelGrid: TGroup2Grid;
const
  K0: array[0..3] of string = ('E', 'E', 'E', 'N');
  K2: array[0..3] of string = ('X', 'X', 'Y', 'X');
  K3: array[0..3] of string = ('p', 'q', 'p', 'p');
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 4;
  for i := 0 to 3 do
  begin
    Result.Cells[0, i] := K0[i];
    Result.Cells[1, i] := IntToStr(i);
    Result.Cells[2, i] := K2[i];
    Result.Cells[3, i] := K3[i];
  end;
end;

{ Red if GroupsExpandedLevels does not decide which levels start collapsed (N = -1, 0, 1, 2). }
procedure TTyGridGroups2Test.TestGroupsExpandedLevelsDecidesTheStart;
var
  G: TGroup2Grid;
begin
  G := NewThreeLevelGrid;
  AssertEquals('-1 by default', -1, G.GroupsExpandedLevels);
  G.GroupByColumns([0, 2, 3]);
  AssertEquals('-1: everything open',
    '0:E 1:X 2:p #0 2:q #1 1:Y 2:p #2 0:N 1:X 2:p #3 ', Shown(G));
  G.GroupsExpandedLevels := 0;
  AssertEquals('0: everything collapsed', '0:E 0:N ', Shown(G));
  G.GroupsExpandedLevels := 1;
  AssertEquals('1: the outer level open', '0:E 1:X 1:Y 0:N 1:X ', Shown(G));
  G.GroupsExpandedLevels := 2;
  AssertEquals('2: two levels open', '0:E 1:X 2:p 2:q 1:Y 2:p 0:N 1:X 2:p ', Shown(G));
  G.UngroupRows;
  G.GroupByColumns([0, 2]);
  AssertEquals('applies when grouping is set', '0:E 1:X #0 #1 1:Y #2 0:N 1:X #3 ', Shown(G));
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([2, 0]);
  AssertEquals('and when it changes', '0:X 1:E 1:N 0:Y 1:E ', Shown(G));
end;

{ Red if a group first seen after the grouping was set (a new key) ignores the rule. }
procedure TTyGridGroups2Test.TestANewGroupFollowsTheRule;
var
  G: TGroup2Grid;
begin
  G := NewThreeLevelGrid;
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([0, 2]);
  G.RowCount := 5;
  G.Cells[0, 4] := 'S';
  G.Cells[2, 4] := 'Z';
  G.Reorder;
  AssertEquals('S open, S/Z collapsed', '0:E 1:X 1:Y 0:N 1:X 0:S 1:Z ', Shown(G));
end;

{ Red if a rebuild puts back the rule over the user's own toggles. }
procedure TTyGridGroups2Test.TestTheUsersTogglesOutliveARebuild;
var
  G: TGroup2Grid;
begin
  G := NewThreeLevelGrid;
  G.GroupsExpandedLevels := 1;
  G.GroupByColumns([0, 2]);
  G.ExpandGroup(1);                        { E/X }
  G.CollapseGroup(3);                      { N }
  G.SortByColumn(1, sdDescending);
  AssertEquals('E/X open, N shut after a sort', '0:E 1:X #1 #0 1:Y 0:N ', Shown(G));
  G.Reorder;
  AssertEquals('and after a rebuild', '0:E 1:X #1 #0 1:Y 0:N ', Shown(G));
  G.ExpandAllGroups;
  AssertEquals('ExpandAllGroups as before', '0:E 1:X #1 #0 1:Y #2 0:N 1:X #3 ', Shown(G));
  G.GroupsExpandedLevels := 2;
  G.GroupsExpandedLevels := 1;
  AssertEquals('setting it again applies the rule afresh', '0:E 1:X 1:Y 0:N 1:X ', Shown(G));
  G.ExpandGroup(1);                        { E/X }
  G.GroupByColumns([0, 2]);
  AssertEquals('grouping again starts the groups afresh', '0:E 1:X 1:Y 0:N 1:X ', Shown(G));
  { the footer band totals every row, the ones in groups the rule collapsed too }
  G.SetColumnAggregate(1, gagSum);
  AssertEquals('0+1+2+3', 6.0, G.AggregateValue(1), 0.001);
  G.CollapseGroup(0);                      { E, a level the rule leaves open }
  AssertTrue('E collapsed', G.GroupInfo(0).Collapsed);
  G.GroupsExpandedLevels := 2;
  AssertFalse('setting the levels opens it again', G.GroupInfo(0).Collapsed);
end;

{ Red if GroupsExpandedLevels is not published, is written at its default, or is not applied
  when the form loads. }
procedure TTyGridGroups2Test.TestGroupsExpandedLevelsLoadsFromTheForm;
const
  Form =
    'object Group2Host5: TGroup2HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    GroupsExpandedLevels = 0'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end>'#10 +
    '    RowCount = 3'#10 +
    '  end'#10 +
    'end'#10;
var
  Dst: TGroup2HostForm;
  Txt: TStringStream;
  MS: TMemoryStream;
  G: TGroup2Grid;
begin
  Dst := TGroup2HostForm.CreateNew(nil);
  Txt := TStringStream.Create(Form);
  MS := TMemoryStream.Create;
  try
    ObjectTextToBinary(Txt, MS);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    G := Dst.FindComponent('Grid') as TGroup2Grid;
    AssertEquals('read', 0, G.GroupsExpandedLevels);
    G.Cells[0, 0] := 'a'; G.Cells[0, 1] := 'b'; G.Cells[0, 2] := 'a';
    G.Reorder;
    AssertEquals('every group starts collapsed', '0:a 0:b ', Shown(G));
  finally
    MS.Free;
    Txt.Free;
    Dst.Free;
  end;
end;

{ Red if a layout loaded under GroupsExpandedLevels lets the rule collapse the groups the layout
  had open. }
procedure TTyGridGroups2Test.TestALayoutUnderTheRuleKeepsItsOpenGroups;
var
  G, H: TGroup2Grid;
  s: string;
begin
  G := NewThreeLevelGrid;
  G.GroupByColumns([0, 2]);
  G.CollapseGroup(3);                      { N }
  s := G.SaveLayoutToString;
  H := NewThreeLevelGrid;
  H.GroupsExpandedLevels := 1;
  AssertTrue('loads', H.LoadLayoutFromString(s));
  AssertEquals('the layout''s states, not the rule''s', Shown(G), Shown(H));
end;

initialization
  RegisterClass(TGroup2HostForm);
  RegisterClass(TGroup2Grid);
  RegisterTest(TTyGridGroups2Test);
end.
