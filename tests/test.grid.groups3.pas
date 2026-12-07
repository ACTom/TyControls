unit test.grid.groups3;
{ Row grouping in TTyStringGrid, batch 3: groups ordered by a subtotal (#353), built-in group
  intervals (#354), sticky group rows (#355) and exports that carry the group rows (#356).

  Every test names, in its comment, the change to the product code that must turn it red. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType, LCLIntf, Math,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.Grid.Layout, tyControls.StrConsts,
  test.grid.groups, test.grid.groups2;

type
  TGroup3HostForm = class(TForm)
  published
    Grid: TTyStringGrid;
  end;

  TTyGridGroups3Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FAggCalls: Integer;
    function  NewGrid: TGroup2Grid;
    { Column 0 the region, column 1 the amount, column 2 the rep:
        #0 A 10 x   #1 B 1 y   #2 C 25 x   #3 A 20 y   #4 B 2 x   #5 C 25 y
      Sums: A 30, B 3, C 50. Grouped by column 0, no footer rows, a sum on column 1. }
    function  NewSalesGrid: TGroup2Grid;
    function  Col(G: TTyStringGrid; AIndex: Integer): TTyGridColumn;
    { The group headings in display order as level:key, the footers as F, the data rows as #row. }
    function  Shown(G: TTyStringGrid): string;
    { The level-0 keys in display order. }
    function  TopKeys(G: TTyStringGrid): string;
    function  LoadFormGrid(const AForm: string): TGroup2Grid;
    { gagCustom: the negated sum of column 1 over the rows. }
    procedure HookNegatedSum(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
    { gagCustom: NaN for group A (its first row is #0), else the sum of column 1. }
    procedure HookNaNForA(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
    { gagCustom: ungroups the grid on its first call, then the sum of column 1. }
    procedure HookUngroupOnce(Sender: TObject; ACol, AGroupIndex: Integer;
      const ARows: array of Integer; var AValue: Double; var AText: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { --- #353: groups ordered by a subtotal --- }
    procedure TestGroupSortColumnStreams;
    procedure TestGroupsFollowTheirSubtotal;
    procedure TestTheLevelsDirectionOrdersTheSubtotals;
    procedure TestEqualSubtotalsKeepTheKeyOrder;
    procedure TestEveryLevelIsOrderedBySubtotal;
    procedure TestAColumnWithoutAnAggregateKeepsTheKeyOrder;
    procedure TestACountOrdersToo;
    procedure TestACustomAggregateOrdersByItsValue;
    procedure TestTheOrderFollowsAnEdit;
    procedure TestTheOrderFollowsAFilter;
    procedure TestTheOrderFollowsAnAggregateChange;
    procedure TestCalcFooterOrdersAgain;
    procedure TestCollapsedGroupsStayCollapsed;
    procedure TestTheColumnFollowsAnInsertAndADelete;
    procedure TestAFormOrdersItsGroupsBySubtotal;
    procedure TestANaNSubtotalIsPlacedAsABlank;
    procedure TestAnEditElsewhereMovesNoRow;
    procedure TestNoAggregateCostsNothing;
    procedure TestAHostThatUngroupsInsideOnAggregate;
  end;

implementation

{ ---- fixture ---- }

procedure TTyGridGroups3Test.SetUp;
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
  FAggCalls := 0;
end;

procedure TTyGridGroups3Test.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

function TTyGridGroups3Test.NewGrid: TGroup2Grid;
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

function TTyGridGroups3Test.NewSalesGrid: TGroup2Grid;
const
  K: array[0..5] of string = ('A', 'B', 'C', 'A', 'B', 'C');
  V: array[0..5] of string = ('10', '1', '25', '20', '2', '25');
  R: array[0..5] of string = ('x', 'y', 'x', 'y', 'x', 'y');
var
  i: Integer;
begin
  Result := NewGrid;
  Result.RowCount := 6;
  for i := 0 to 5 do
  begin
    Result.Cells[0, i] := K[i];
    Result.Cells[1, i] := V[i];
    Result.Cells[2, i] := R[i];
  end;
  Result.GroupFooters := gfNone;
  Result.SetColumnAggregate(1, gagSum);
  Result.GroupByColumn(0);
end;

function TTyGridGroups3Test.Col(G: TTyStringGrid; AIndex: Integer): TTyGridColumn;
begin
  Result := G.Header.Columns.Items[AIndex] as TTyGridColumn;
end;

function TTyGridGroups3Test.Shown(G: TTyStringGrid): string;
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

function TTyGridGroups3Test.TopKeys(G: TTyStringGrid): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to G.GroupCount - 1 do
    if G.GroupInfo(i).Level = 0 then Result := Result + G.GroupInfo(i).Key;
end;

function TTyGridGroups3Test.LoadFormGrid(const AForm: string): TGroup2Grid;
var
  Dst: TGroup3HostForm;
  Txt: TStringStream;
  MS: TMemoryStream;
begin
  Dst := TGroup3HostForm.CreateNew(FForm);
  Txt := TStringStream.Create(AForm);
  MS := TMemoryStream.Create;
  try
    ObjectTextToBinary(Txt, MS);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    Result := Dst.FindComponent('Grid') as TGroup2Grid;
  finally
    MS.Free;
    Txt.Free;
  end;
end;

procedure TTyGridGroups3Test.HookNegatedSum(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
begin
  Inc(FAggCalls);
  AValue := 0;
  for i := 0 to High(ARows) do
    AValue := AValue - StrToFloatDef(TTyStringGrid(Sender).Cells[1, ARows[i]], 0);
end;

procedure TTyGridGroups3Test.HookNaNForA(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
begin
  AValue := 0;
  for i := 0 to High(ARows) do
  begin
    if ARows[i] = 0 then
    begin
      AValue := NaN;
      Exit;
    end;
    AValue := AValue + StrToFloatDef(TTyStringGrid(Sender).Cells[1, ARows[i]], 0);
  end;
end;

procedure TTyGridGroups3Test.HookUngroupOnce(Sender: TObject; ACol, AGroupIndex: Integer;
  const ARows: array of Integer; var AValue: Double; var AText: string);
var
  i: Integer;
begin
  Inc(FAggCalls);
  if FAggCalls = 1 then TTyStringGrid(Sender).UngroupRows;
  AValue := 0;
  for i := 0 to High(ARows) do
    AValue := AValue + StrToFloatDef(TTyStringGrid(Sender).Cells[1, ARows[i]], 0);
end;

{ ==== #353: groups ordered by a subtotal ==== }

{ Red if GroupSortColumn is not published, is written at its default (-1), or is not read back. }
procedure TTyGridGroups3Test.TestGroupSortColumnStreams;
var
  Src, Dst: TGroup3HostForm;
  MS: TMemoryStream;
  Txt: TStringStream;
begin
  Src := TGroup3HostForm.CreateNew(nil);
  Dst := TGroup3HostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    Src.Name := 'Group3Host1';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    Src.Grid.Header.Columns.Add;
    Src.Grid.Header.Columns.Add;
    AssertEquals('-1 by default', -1, Src.Grid.GroupSortColumn);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('not written at its default', 0, Pos('GroupSortColumn', Txt.DataString));
    Src.Grid.GroupSortColumn := 1;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertEquals('read back', 1, (Dst.FindComponent('Grid') as TTyStringGrid).GroupSortColumn);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if the groups stay in key order (A, B, C) with GroupSortColumn on a summed column: the
  sums are A 30, B 3, C 50. }
procedure TTyGridGroups3Test.TestGroupsFollowTheirSubtotal;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  AssertEquals('key order without it', 'ABC', TopKeys(G));
  G.GroupSortColumn := 1;
  AssertEquals('by the sum, ascending', 'BAC', TopKeys(G));
  AssertEquals('each group keeps its rows',
    '0:B #1 #4 0:A #0 #3 0:C #2 #5 ', Shown(G));
  G.GroupSortColumn := -1;
  AssertEquals('back to key order', 'ABC', TopKeys(G));
end;

{ Red if the level's GroupDirection is not applied to the subtotal order (C A B descending). }
procedure TTyGridGroups3Test.TestTheLevelsDirectionOrdersTheSubtotals;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 1;
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('by the sum, descending', 'CAB', TopKeys(G));
  { the header sort orders only the rows inside the groups }
  G.SortByColumn(1, sdDescending);
  AssertEquals('a header sort leaves the group order', 'CAB', TopKeys(G));
  AssertEquals('it orders inside the groups',
    '0:C #2 #5 0:A #3 #0 0:B #4 #1 ', Shown(G));
end;

{ Red if groups with equal subtotals are not kept in their key order (in the level's direction):
  A 5, B 5, C 1 is C A B ascending and B A C descending. }
procedure TTyGridGroups3Test.TestEqualSubtotalsKeepTheKeyOrder;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.Cells[1, 0] := '2';  G.Cells[1, 3] := '3';     { A 5 }
  G.Cells[1, 1] := '4';  G.Cells[1, 4] := '1';     { B 5 }
  G.Cells[1, 2] := '';   G.Cells[1, 5] := '1';     { C 1 }
  G.GroupSortColumn := 1;
  AssertEquals('ascending: the tie in key order', 'CAB', TopKeys(G));
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('descending: the tie in the descending key order', 'BAC', TopKeys(G));
end;

{ Red if only the outer level is ordered by subtotal: inside B, y (1) comes before x (2), and
  C's x and y (25 each) keep their key order. }
procedure TTyGridGroups3Test.TestEveryLevelIsOrderedBySubtotal;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupByColumns([0, 2]);
  G.GroupSortColumn := 1;
  AssertEquals('both levels by the sum',
    '0:B 1:y #1 1:x #4 0:A 1:x #0 1:y #3 0:C 1:x #2 1:y #5 ', Shown(G));
  Col(G, 2).GroupDirection := sdDescending;
  AssertEquals('the inner level in its own direction',
    '0:B 1:x #4 1:y #1 0:A 1:y #3 1:x #0 0:C 1:y #5 1:x #2 ', Shown(G));
end;

{ Red if a GroupSortColumn without an aggregate (none, out of range, or gagCustom with nobody
  to compute it) moves the groups. }
procedure TTyGridGroups3Test.TestAColumnWithoutAnAggregateKeepsTheKeyOrder;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 2;                    { no aggregate on column 2 }
  AssertEquals('no aggregate', 'ABC', TopKeys(G));
  G.GroupSortColumn := 9;                    { no such column }
  AssertEquals('out of range', 'ABC', TopKeys(G));
  G.GroupSortColumn := 1;
  G.SetColumnAggregate(1, gagCustom);        { nobody answers it }
  AssertEquals('gagCustom without OnAggregate', 'ABC', TopKeys(G));
  G.SetColumnAggregate(1, gagNone);          { switched off at run time }
  AssertEquals('switched off', 'ABC', TopKeys(G));
end;

{ Red if a count is not a subtotal the groups are ordered by: B has three rows. }
procedure TTyGridGroups3Test.TestACountOrdersToo;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.RowCount := 7;
  G.Cells[0, 6] := 'B';
  G.SetColumnAggregate(2, gagCount);
  G.GroupSortColumn := 2;
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('B (3) first, then C and A (2 each) in descending key order', 'BCA', TopKeys(G));
end;

{ Red if a gagCustom column is not ordered by the value OnAggregate gives (the negated sums:
  C -50, A -30, B -3). }
procedure TTyGridGroups3Test.TestACustomAggregateOrdersByItsValue;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.SetColumnAggregate(1, gagCustom);
  G.OnAggregate := @HookNegatedSum;
  G.GroupSortColumn := 1;
  AssertEquals('by the host''s value', 'CAB', TopKeys(G));
  AssertTrue('the host was asked', FAggCalls > 0);
  { the custom aggregate on column 3 reads column 1: a write to column 1 orders again }
  G.SetColumnAggregate(1, gagNone);
  G.SetColumnAggregate(3, gagCustom);
  G.GroupSortColumn := 3;
  AssertEquals('column 3''s custom value', 'CAB', TopKeys(G));
  G.Cells[1, 1] := '-100';                   { B: -(-100 + 2) = 98 }
  AssertEquals('a write the host''s aggregate reads', 'CAB', TopKeys(G));
  G.Cells[1, 0] := '-200';                   { A: -(-200 + 20) = 180 }
  AssertEquals('A moves to the end', 'CBA', TopKeys(G));
end;

{ Red if a write to the subtotal's column leaves the old order (the grid regroups only for a
  write to a grouped column): B becomes 102. }
procedure TTyGridGroups3Test.TestTheOrderFollowsAnEdit;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 1;
  AssertEquals('before', 'BAC', TopKeys(G));
  G.Cells[1, 1] := '101';
  AssertEquals('B''s sum is the largest now', 'ACB', TopKeys(G));
  G.Cells[2, 1] := 'z';                      { another column: nothing to order again }
  AssertEquals('unchanged by another column', 'ACB', TopKeys(G));
end;

{ Red if the subtotals the groups are ordered by count rows the filter took out: without row 5
  C sums 25 and goes before A. }
procedure TTyGridGroups3Test.TestTheOrderFollowsAFilter;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 1;
  AssertEquals('before', 'BAC', TopKeys(G));
  G.HideRow(5);
  AssertEquals('C 25 now', 'BCA', TopKeys(G));
  G.UnHideRow(5);
  AssertEquals('back', 'BAC', TopKeys(G));
end;

{ Red if a change of the column's aggregate leaves the order (with no footer rows nothing else
  asks for it again). }
procedure TTyGridGroups3Test.TestTheOrderFollowsAnAggregateChange;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.SetColumnAggregate(1, gagNone);
  G.GroupSortColumn := 1;
  AssertEquals('no aggregate yet', 'ABC', TopKeys(G));
  G.SetColumnAggregate(1, gagSum);
  AssertEquals('the sum now', 'BAC', TopKeys(G));
  G.SetColumnAggregate(1, gagMin);
  AssertEquals('the minimum: B 1, A 10, C 25', 'BAC', TopKeys(G));
  G.SetColumnAggregate(1, gagMax);
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('the maximum descending: C 25, A 20, B 2', 'CAB', TopKeys(G));
end;

{ Red if CalcFooter, the host's way to say data the grid was not told about changed, leaves the
  groups where they were. }
procedure TTyGridGroups3Test.TestCalcFooterOrdersAgain;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 1;
  AssertEquals('before', 'BAC', TopKeys(G));
  G.HasOver := True;
  G.OverCol := 1;
  G.OverRow := 1;
  G.OverText := '101';
  AssertEquals('the grid was not told', 'BAC', TopKeys(G));
  G.CalcFooter(1);
  AssertEquals('CalcFooter of the column', 'ACB', TopKeys(G));
  G.OverText := '1';
  G.CalcFooter(-1);
  AssertEquals('CalcFooter(-1)', 'BAC', TopKeys(G));
end;

{ Red if ordering by subtotal loses the collapsed groups (they are kept by path). }
procedure TTyGridGroups3Test.TestCollapsedGroupsStayCollapsed;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 1;
  G.CollapseGroup(1);                        { A }
  AssertEquals('A collapsed', '0:B #1 #4 0:A 0:C #2 #5 ', Shown(G));
  G.Cells[1, 1] := '101';
  AssertEquals('A still collapsed after B moved', '0:A 0:C #2 #5 0:B #1 #4 ', Shown(G));
end;

{ Red if GroupSortColumn does not follow its column when a column is inserted before it, or
  keeps naming a deleted column's index. }
procedure TTyGridGroups3Test.TestTheColumnFollowsAnInsertAndADelete;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 1;
  G.InsertCols(0, 1);
  AssertEquals('moved with its column', 2, G.GroupSortColumn);
  AssertEquals('still ordered by it', 'BAC', TopKeys(G));
  G.DeleteColumn(2);
  AssertEquals('let go of with its column', -1, G.GroupSortColumn);
end;

{ Red if a form file's GroupSortColumn is not applied to the grouping it loads with. }
procedure TTyGridGroups3Test.TestAFormOrdersItsGroupsBySubtotal;
const
  Form =
    'object Group3Host2: TGroup3HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    GroupFooters = gfNone'#10 +
    '    GroupSortColumn = 1'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '        GroupDirection = sdDescending'#10 +
    '      end'#10 +
    '      item'#10 +
    '        Aggregate = gagSum'#10 +
    '      end>'#10 +
    '  end'#10 +
    'end'#10;
const
  K: array[0..5] of string = ('A', 'B', 'C', 'A', 'B', 'C');
  V: array[0..5] of string = ('10', '1', '25', '20', '2', '25');
var
  G: TGroup2Grid;
  i: Integer;
begin
  G := LoadFormGrid(Form);
  G.RowCount := 6;
  for i := 0 to 5 do
  begin
    G.Cells[0, i] := K[i];
    G.Cells[1, i] := V[i];
  end;
  AssertEquals('descending by the sum', 'CAB', TopKeys(G));
end;

{ Red if a NaN subtotal (OnAggregate) is ordered as a number would be compared with it, or not
  as a blank: after the others whatever the direction, before them with gbpFirst. }
procedure TTyGridGroups3Test.TestANaNSubtotalIsPlacedAsABlank;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.SetColumnAggregate(1, gagCustom);
  G.OnAggregate := @HookNaNForA;
  G.GroupSortColumn := 1;
  AssertEquals('A last, ascending', 'BCA', TopKeys(G));
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('A last, descending', 'CBA', TopKeys(G));
  G.BlanksPosition := gbpFirst;
  AssertEquals('A first with gbpFirst', 'ACB', TopKeys(G));
end;

{ Red if a write to a column the groups are not ordered by orders the rows again: the row
  edited inside its group would jump to its sorted place under the cursor (the grid sorts
  again only for writes that move rows between or with groups). }
procedure TTyGridGroups3Test.TestAnEditElsewhereMovesNoRow;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.GroupSortColumn := 1;
  G.SortByColumn(2, sdAscending);
  AssertEquals('before', '0:B #4 #1 0:A #0 #3 0:C #2 #5 ', Shown(G));
  G.Cells[2, 4] := 'z';
  AssertEquals('the row stays where it was', '0:B #4 #1 0:A #0 #3 0:C #2 #5 ', Shown(G));
end;

{ Red if a GroupSortColumn without an aggregate (none, or gagCustom with nobody to compute it)
  still makes the grid cut its groups twice: it costs the cells read without it. }
procedure TTyGridGroups3Test.TestNoAggregateCostsNothing;
var
  G: TGroup2Grid;
  r, base: Integer;

  function Reads: Integer;
  var k: Integer;
  begin
    for k := 0 to 5 do G.ReadsPerRow[k] := 0;
    G.Reorder;
    G.GroupCount;
    Result := 0;
    for k := 0 to 5 do Inc(Result, G.ReadsPerRow[k]);
  end;

begin
  G := NewSalesGrid;
  SetLength(G.ReadsPerRow, 6);
  base := Reads;
  AssertTrue('the cells are read to group them', base > 0);
  G.GroupSortColumn := 2;                    { no aggregate }
  AssertEquals('no aggregate: as many reads', base, Reads);
  G.SetColumnAggregate(2, gagCustom);        { nobody computes it }
  AssertEquals('gagCustom without OnAggregate: as many reads', base, Reads);
  G.SetColumnAggregate(9, gagSum);           { an aggregate for a column that is not there }
  G.GroupSortColumn := 9;
  AssertEquals('no such column: as many reads', base, Reads);
  G.GroupSortColumn := 2;
  G.SetColumnAggregate(2, gagCount);
  r := Reads;
  AssertTrue('a count: the groups are cut again', r > base);
end;

{ Red if the subtotal pass goes on over groups a host dropped from inside OnAggregate (an
  index out of range, or a crash). }
procedure TTyGridGroups3Test.TestAHostThatUngroupsInsideOnAggregate;
var
  G: TGroup2Grid;
begin
  G := NewSalesGrid;
  G.SetColumnAggregate(1, gagCustom);
  G.OnAggregate := @HookUngroupOnce;
  G.GroupSortColumn := 1;
  AssertEquals('ungrouped by the host', 0, G.GroupCount);
  AssertEquals('every row shown', 6, G.DisplayRowCount);
  G.GroupByColumn(0);
  AssertEquals('grouped again: by the sum', 'BAC', TopKeys(G));
end;

initialization
  RegisterClass(TGroup3HostForm);
  RegisterTest(TTyGridGroups3Test);
end.
