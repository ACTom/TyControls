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
  Translations,       { TPOFile, TranslateUnitResourceStrings: the shipped Chinese headings }
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid,
  tyControls.Grid.Layout, tyControls.StrConsts,
  test.grid.groups, test.grid.groups2;

type
  { #355: the batch-2 test grid, with the pinned rows' geometry within reach. }
  TGroup3Grid = class(TGroup2Grid)
  public
    { the pinned rows at the scroll position, each as key@top, outer first }
    function  PinnedText: string;
    function  PosAtY(Y: Integer): Integer;          { RowPosAt }
    function  ViewTop(APos: Integer): Integer;      { RowViewTop }
    function  Scroll: Integer;
    procedure SetScroll(AValue: Integer);
    function  DividerAt(X, Y: Integer): Integer;    { RowDividerAtY }
  end;

  TGroup3HostForm = class(TForm)
  published
    Grid: TTyStringGrid;
  end;

  TTyGridGroups3Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FAggCalls: Integer;
    FSavedFormat: TFormatSettings;
    FKeyLog: string;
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
    { Dates in column 0 (amounts 1..n in column 1), and the date format set to yyyy-mm-dd with
      month names M1-N .. M12-N, so the headings are known. }
    function  NewDateGrid(const ADates: array of string): TGroup2Grid;
    { The headings in display order, each GroupCaption followed by '|'. }
    function  Captions(G: TTyStringGrid): string;
    { Column 0: '1999-07' (a key shaped like a month's) for the cells that read 'x'; other
      keys left as they come. }
    procedure HookKeyForX(Sender: TObject; ACol, ARow: Integer; var AKey: string);
    { OnCompareCells: column 2 by priority, High before Medium before Low }
    procedure HookPriority(Sender: TObject; ACol, ARow1, ARow2: Integer; var AResult: Integer);
    { Two columns, Region and Amount: A 10, B 1, A 20, B 2, A 30; grouped by Region, a sum on
      Amount, footer rows when expanded (the default), GroupRowFormat '%s (%d)'. }
    function  NewExportGrid: TGroup2Grid;
    { The strings, each followed by LineEnding (a TStringList's Text). }
    function  Lines(const AItems: array of string): string;
    { #355: rows 0..19 A, 20..39 B, 40..59 C in column 0, the row number in column 1, x for the
      first ten of each, y for the others in column 2; grouped by columns 0 and 2, no footer
      rows, StickyGroupRows on; 400 x 300, no header, 20 px rows. Display positions: A 0, A/x 1,
      rows 0..9 at 2..11, A/y 12, rows 10..19 at 13..22, B 23, B/x 24, rows 20..29 at 25..34,
      B/y 35, ... }
    function  NewStickyGrid: TGroup3Grid;
    function  PixelsEqual(A, B: TBGRABitmap; const R: TRect): Boolean;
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
    procedure TestTheCursorLeavingAnEmptiedGroupGoesBackToRow;
    { --- #354: built-in group intervals --- }
    procedure TestGroupIntervalStreams;
    procedure TestTheIntervalGoesWithTheColumn;
    procedure TestFirstLetterGroups;
    procedure TestYearGroups;
    procedure TestMonthGroupsAreInDateOrder;
    procedure TestDayGroups;
    procedure TestNonDatesGoToTheBlankGroup;
    procedure TestTheDateIsReadAsTheDateSortReadsIt;
    procedure TestRowsInsideFollowTheHeaderSort;
    procedure TestOnGetGroupKeyStillWins;
    procedure TestIntervalKeysAreNotReadAsDates;
    procedure TestIsoDatesAreReadWhateverTheUserFormat;
    procedure TestAnIsoDateColumnSortsByDate;
    procedure TestAnIsoShapedTextThatIsNoDateIsNoDate;
    procedure TestTheHeadingsFollowTheCatalogue;
    procedure TestAnIntervalOnAnInnerLevel;
    procedure TestAnIntervalLeavesOnCompareCellsToTheOtherLevels;
    procedure TestAnIntervalLeavesANumberLevelInNumberOrder;
    procedure TestChangingTheIntervalRegroups;
    procedure TestAFormFileIntervalGroups;
    { --- #356: exports that carry the group rows --- }
    procedure TestExportGroupRowsStreams;
    procedure TestCsvCarriesHeadingsAndFooters;
    procedure TestTheCaptionsColumnsSubtotalFollowsTheCaption;
    procedure TestAHeadingLineShowsWhatItsRowShows;
    procedure TestCsvColumnsAndNesting;
    procedure TestHtmlCarriesHeadingsAndFooters;
    procedure TestCopyCarriesTheGroupRowsItCrosses;
    procedure TestJsonAndUngroupedGridsAreUnchanged;
    procedure TestGroupLinesAreQuotedAndEscaped;
    { --- #355: sticky group rows --- }
    procedure TestStickyGroupRowsStreams;
    procedure TestTheTopRowsGroupsArePinned;
    procedure TestTheNextHeadingPushesThemUp;
    procedure TestAFooterBelongsToItsGroup;
    procedure TestAFrozenHeadingIsNotPinnedAgain;
    procedure TestThePinnedRowsSitUnderTheHeaderStack;
    procedure TestAPinnedRowIsHitAsItsGroupRow;
    procedure TestAClickOnAPinnedRowFocusesItsGroup;
    procedure TestAPinnedRowToggles;
    procedure TestADoubleClickOnAPinnedRowToggles;
    procedure TestTheCursorIsNeverLeftUnderThePinnedRows;
    procedure TestAFocusedPinnedRowTogglesWithTheKeys;
    procedure TestAPinnedRowTogglesRightToLeft;
    procedure TestAPinnedRowIsDrawnLikeItsRow;
    procedure TestThePinnedRowsHaveTheFrozenEdge;
    procedure TestTheFastScrollKeepsThePinnedRows;
    procedure TestTheFastScrollKeepsTheShadowUnderThePinnedRows;
    procedure TestAFocusedPinnedRowWearsTheCursor;
    procedure TestAShortBodyBringsTheRowInAsFarAsItCan;
    procedure TestAPushedPinnedRowIsBroughtInFull;
    procedure TestAPressOnAPushedRowsMarkToggles;
    procedure TestCodeTogglingAPushedRowBringsItBelow;
    procedure TestAPressOnTheMarkOfARowHalfOutOfViewToggles;
    procedure TestNoRowIsResizedUnderAPinnedRow;
    procedure TestACoveredRowsEdgeIsNotTakenFromBelowThePinnedRows;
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
  FSavedFormat := DefaultFormatSettings;
  FKeyLog := '';
end;

procedure TTyGridGroups3Test.TearDown;
begin
  DefaultFormatSettings := FSavedFormat;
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

{ Red if the cursor on a group row that empties is handed on in the middle of the order build
  (the subtotals ask for the order from inside it, and the half-built order has no position
  for Row): it lands on another group instead of going back to Row, as it does by key. }
procedure TTyGridGroups3Test.TestTheCursorLeavingAnEmptiedGroupGoesBackToRow;
var
  G: TGroup2Grid;
  k: Integer;
begin
  for k := 0 to 1 do
  begin
    G := NewSalesGrid;
    if k = 1 then G.GroupSortColumn := 1;      { B A C by the sum }
    G.Row := 1;                                 { in B }
    G.ClickAt(200, 6 * 20 + 10);                { C's heading, position 6 both ways }
    AssertEquals('on C', 'C', G.GroupInfo(G.FocusedGroup).Key);
    G.HideRow(2);
    G.HideRow(5);                               { C has no rows left }
    AssertEquals('back on a data row (' + IntToStr(k) + ')', -1, G.FocusedGroup);
    AssertEquals('Row (' + IntToStr(k) + ')', 1, G.Row);
  end;
end;

{ ==== #354: built-in group intervals ==== }

function TTyGridGroups3Test.NewDateGrid(const ADates: array of string): TGroup2Grid;
var
  i: Integer;
begin
  DefaultFormatSettings.DateSeparator := '-';
  DefaultFormatSettings.ShortDateFormat := 'yyyy-mm-dd';
  DefaultFormatSettings.TimeSeparator := ':';
  for i := 1 to 12 do DefaultFormatSettings.LongMonthNames[i] := 'M' + IntToStr(i) + '-N';
  Result := NewGrid;
  Result.RowCount := Length(ADates);
  for i := 0 to High(ADates) do
  begin
    Result.Cells[0, i] := ADates[i];
    Result.Cells[1, i] := IntToStr(i + 1);
  end;
  Result.GroupFooters := gfNone;
  Result.GroupRowFormat := '%s';
end;

function TTyGridGroups3Test.Captions(G: TTyStringGrid): string;
var
  p, gi: Integer;
begin
  Result := '';
  for p := 0 to G.DisplayRowCount - 1 do
    if G.RowKindAt(p, gi) = grkGroup then Result := Result + G.GroupCaption(gi) + '|';
end;

procedure TTyGridGroups3Test.HookPriority(Sender: TObject; ACol, ARow1, ARow2: Integer;
  var AResult: Integer);

  function Rank(const S: string): Integer;
  begin
    if S = 'High' then Result := 0
    else if S = 'Medium' then Result := 1
    else Result := 2;
  end;

begin
  if ACol <> 2 then Exit;
  AResult := Rank(TTyStringGrid(Sender).Cells[2, ARow1])
    - Rank(TTyStringGrid(Sender).Cells[2, ARow2]);
end;

procedure TTyGridGroups3Test.HookKeyForX(Sender: TObject; ACol, ARow: Integer;
  var AKey: string);
begin
  FKeyLog := FKeyLog + AKey + ';';
  if (ACol = 0) and (AKey = 'x') then AKey := '1999-07';
end;

{ Red if GroupInterval is not published, is written at its default (giValue), or is not read
  back. }
procedure TTyGridGroups3Test.TestGroupIntervalStreams;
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
    Src.Name := 'Group3Host3';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    Src.Grid.Header.Columns.Add;
    Src.Grid.Header.Columns.Add;
    AssertTrue('giValue by default', Col(Src.Grid, 0).GroupInterval = giValue);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('not written at its default', 0, Pos('GroupInterval', Txt.DataString));
    Col(Src.Grid, 1).GroupInterval := giMonth;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back',
      Col(Dst.FindComponent('Grid') as TTyStringGrid, 1).GroupInterval = giMonth);
    AssertTrue('the other column keeps the default',
      Col(Dst.FindComponent('Grid') as TTyStringGrid, 0).GroupInterval = giValue);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if Assign or the column snapshot (a deleted column undone) leaves GroupInterval behind. }
procedure TTyGridGroups3Test.TestTheIntervalGoesWithTheColumn;
var
  G, B: TGroup2Grid;
begin
  G := NewGrid;
  B := NewGrid;
  Col(G, 2).GroupInterval := giYear;
  B.Header.Columns.Assign(G.Header.Columns);
  AssertTrue('Assign carries it', Col(B, 2).GroupInterval = giYear);
  G.DeleteColumn(2);
  AssertTrue('another column at index 2', Col(G, 2).GroupInterval = giValue);
  G.Undo;
  AssertTrue('the undone delete brings it back', Col(G, 2).GroupInterval = giYear);
end;

{ Red if the first-letter interval groups by anything but the first character of the trimmed
  text, upper-cased, with a multi-byte character taken whole: a and A are one group, so are
  e-acute in either case, and a Chinese character is a letter of its own. }
procedure TTyGridGroups3Test.TestFirstLetterGroups;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['apple', 'Avocado', ' banana', 'blueberry', #$C3#$A9'clair',
    #$C3#$89'cume', #$E4#$B8#$AD#$E5#$9B#$BD, #$E4#$B8#$AD#$E6#$96#$87, '']);
  Col(G, 0).GroupInterval := giFirstLetter;
  G.GroupByColumn(0);
  AssertEquals('one group per first letter',
    '0:A #0 #1 0:B #2 #3 0:' + #$C3#$89 + ' #4 #5 0:' + #$E4#$B8#$AD + ' #6 #7 0: #8 ',
    Shown(G));
  AssertEquals('the heading is the letter', 'A|B|' + #$C3#$89 + '|' + #$E4#$B8#$AD + '|' +
    rsGridGroupBlank + '|', Captions(G));
end;

{ Red if the year interval does not group by the year of the date, order the groups by date,
  or head them with rsGridGroupYear. }
procedure TTyGridGroups3Test.TestYearGroups;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['2026-11-01', '2025-03-05', '2026-01-31', '2024-12-31']);
  Col(G, 0).SortKind := gskDate;             { the keys are years, not dates }
  Col(G, 0).GroupInterval := giYear;
  G.GroupByColumn(0);
  AssertEquals('by year, in date order', '0:2024 #3 0:2025 #1 0:2026 #0 #2 ', Shown(G));
  AssertEquals('the headings', FormatDateTime(rsGridGroupYear, EncodeDate(2024, 1, 1)) + '|' +
    FormatDateTime(rsGridGroupYear, EncodeDate(2025, 1, 1)) + '|' +
    FormatDateTime(rsGridGroupYear, EncodeDate(2026, 1, 1)) + '|', Captions(G));
  Col(G, 0).GroupDirection := sdDescending;
  AssertEquals('descending', '0:2026 #0 #2 0:2025 #1 0:2024 #3 ', Shown(G));
end;

{ Red if month groups are ordered by their heading's text (M1-N, M10-N, M2-N ...) rather than
  by date, mix the same month of two years, or are headed otherwise than rsGridGroupMonth with
  the user's month name. }
procedure TTyGridGroups3Test.TestMonthGroupsAreInDateOrder;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['2026-10-05', '2026-02-20', '2025-10-01', '2026-02-01', '2026-01-31']);
  Col(G, 0).GroupInterval := giMonth;
  G.GroupByColumn(0);
  AssertEquals('by month, in date order',
    '0:2025-10 #2 0:2026-01 #4 0:2026-02 #1 #3 0:2026-10 #0 ', Shown(G));
  AssertEquals('headed with the month''s name',
    'M10-N 2025|M1-N 2026|M2-N 2026|M10-N 2026|', Captions(G));
  AssertTrue('the name is in the heading', Pos('M2-N', Captions(G)) > 0);
end;

{ Red if the day interval keeps the time of day (two groups for one day), or is not headed by
  the date in the short date format. }
procedure TTyGridGroups3Test.TestDayGroups;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['2026-11-30 17:30', '2026-12-01', '2026-11-30 09:00']);
  Col(G, 0).GroupInterval := giDay;
  G.GroupByColumn(0);
  AssertEquals('one group a day', '0:2026-11-30 #0 #2 0:2026-12-01 #1 ', Shown(G));
  DefaultFormatSettings.ShortDateFormat := 'dd.mm.yyyy';
  DefaultFormatSettings.DateSeparator := '.';
  AssertEquals('headed in the short date format', '30.11.2026|01.12.2026|', Captions(G));
end;

{ Red if a cell that is no date makes a group of its own text instead of going to the blank
  group, or if that group is not placed as blanks are. }
procedure TTyGridGroups3Test.TestNonDatesGoToTheBlankGroup;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['n/a', '2026-02-20', '', 'soon', '2025-01-01']);
  Col(G, 0).GroupInterval := giMonth;
  G.GroupByColumn(0);
  AssertEquals('the blank group last', '0:2025-01 #4 0:2026-02 #1 0: #0 #2 #3 ', Shown(G));
  AssertTrue('headed (blank)', Pos(rsGridGroupBlank, Captions(G)) > 0);
  G.BlanksPosition := gbpFirst;
  AssertEquals('first with gbpFirst', '0: #0 #2 #3 0:2025-01 #4 0:2026-02 #1 ', Shown(G));
end;

{ Red if the interval reads a date otherwise than the grid's date sort (the user's short date
  format): 05/03/2026 is the 5th of March under dd/mm/yyyy. }
procedure TTyGridGroups3Test.TestTheDateIsReadAsTheDateSortReadsIt;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['05/03/2026', '20/01/2026', '01/05/2026']);
  DefaultFormatSettings.DateSeparator := '/';
  DefaultFormatSettings.ShortDateFormat := 'dd/mm/yyyy';
  Col(G, 0).GroupInterval := giMonth;
  G.GroupByColumn(0);
  AssertEquals('by the month under dd/mm/yyyy',
    '0:2026-01 #1 0:2026-03 #0 0:2026-05 #2 ', Shown(G));
  Col(G, 0).SortKind := gskDate;
  G.UngroupRows;
  G.SortByColumn(0, sdAscending);
  AssertEquals('the date sort agrees', '#1 #0 #2 ', Shown(G));
end;

{ Red if the rows inside an interval group are ordered by the grouped column's full value
  instead of the header sort (the group column put before the user's keys). }
procedure TTyGridGroups3Test.TestRowsInsideFollowTheHeaderSort;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['2026-02-01', '2026-02-20', '2026-02-10']);
  G.Cells[1, 0] := '9';
  G.Cells[1, 1] := '1';
  G.Cells[1, 2] := '5';
  Col(G, 1).SortKind := gskNumber;
  Col(G, 0).GroupInterval := giMonth;
  G.GroupByColumn(0);
  G.SortByColumn(1, sdAscending);
  AssertEquals('by the amount inside the month', '0:2026-02 #1 #2 #0 ', Shown(G));
end;

{ Red if OnGetGroupKey is not asked with the cell's text, or if the interval overrides a key
  the handler changed -- or if a handler that leaves a key alone switches the interval off. }
procedure TTyGridGroups3Test.TestOnGetGroupKeyStillWins;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['x', '2026-02-20', 'x', '2026-03-01']);
  Col(G, 0).GroupInterval := giMonth;
  G.OnGetGroupKey := @HookKeyForX;
  G.GroupByColumn(0);
  AssertEquals('the handler''s key, and the interval for the others',
    '0:1999-07 #0 #2 0:2026-02 #1 0:2026-03 #3 ', Shown(G));
  AssertTrue('asked with the cell''s text', Pos('2026-02-20;', FKeyLog) > 0);
  AssertEquals('the handler''s key is its own heading, even shaped like a month''s',
    '1999-07|M2-N 2026|M3-N 2026|', Captions(G));
end;

{ Red if day groups on a column sorted as dates are not in date order when the cells are in a
  user format that puts the day before the month (yyyy/dd/mm): their keys are compared as text,
  'yyyy-mm-dd', never as dates read in that format. }
procedure TTyGridGroups3Test.TestIntervalKeysAreNotReadAsDates;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['2026/03/02', '2026/05/01']);     { yyyy/dd/mm: 3 February, 5 January }
  DefaultFormatSettings.DateSeparator := '/';
  DefaultFormatSettings.ShortDateFormat := 'yyyy/dd/mm';
  Col(G, 0).SortKind := gskDate;
  Col(G, 0).GroupInterval := giDay;
  G.GroupByColumn(0);
  AssertEquals('5 January before 3 February', '0:2026-01-05 #1 0:2026-02-03 #0 ', Shown(G));
end;

{ Red if ISO 8601 text (yyyy-mm-dd, one-digit month or day, a time after 'T' or a space) is not
  read as a date under a user format that has another separator, or if text in the user's own
  format no longer is -- or if a text that only starts like ISO (two-digit year, a zone, spaces
  around it trimmed) is taken for one. }
procedure TTyGridGroups3Test.TestIsoDatesAreReadWhateverTheUserFormat;
var
  G: TGroup2Grid;
  saved: TFormatSettings;
begin
  saved := DefaultFormatSettings;
  try
    G := NewDateGrid(['2026-07-03', '2026-08-17', '2026-07-31T10:30', '2026-8-1 09:05:07',
      '2026/7/9', ' 2026-08-17 ', '26-07-03', '2026-07-03T10:30Z', 'n/a', '2026-07-03_10:30']);
    DefaultFormatSettings.DateSeparator := '/';
    DefaultFormatSettings.ShortDateFormat := 'yyyy/m/d';
    Col(G, 0).GroupInterval := giMonth;
    G.GroupByColumn(0);
    AssertEquals('two months, and the blank group',
      '0:2026-07 #0 #2 #4 0:2026-08 #1 #3 #5 0: #6 #7 #8 #9 ', Shown(G));
  finally
    DefaultFormatSettings := saved;
  end;
end;

{ Red if a column sorted as dates (gskDate) orders ISO texts as text ('2026-10-01' before
  '2026-9-30'), drops the time of day, or can no longer read the user's own format beside them. }
procedure TTyGridGroups3Test.TestAnIsoDateColumnSortsByDate;
var
  G: TGroup2Grid;
  saved: TFormatSettings;
begin
  saved := DefaultFormatSettings;
  try
    G := NewDateGrid(['2026-10-01', '2026-9-30 18:00', '2026-02-15', '15/03/2026', 'soon',
      '2026-09-30T08:15']);
    DefaultFormatSettings.DateSeparator := '/';
    DefaultFormatSettings.ShortDateFormat := 'd/m/yyyy';
    Col(G, 0).SortKind := gskDate;
    G.SortByColumn(0, sdAscending);
    AssertEquals('by date and time, the text that is no date last', '#2 #3 #5 #1 #0 #4 ',
      Shown(G));
  finally
    DefaultFormatSettings := saved;
  end;
end;

{ Red if a text shaped like ISO 8601 that names no day or no time (month 13, the 30th of
  February, 25 o'clock) is read some other way -- under a user format yyyy-dd-mm,
  '2026-13-01' would be the 13th of January. }
procedure TTyGridGroups3Test.TestAnIsoShapedTextThatIsNoDateIsNoDate;
var
  G: TGroup2Grid;
  saved: TFormatSettings;
begin
  saved := DefaultFormatSettings;
  try
    G := NewDateGrid(['2026-13-01', '2026-03-02', '2026-02-30', '2026-01-05T25:00']);
    DefaultFormatSettings.DateSeparator := '-';
    DefaultFormatSettings.ShortDateFormat := 'yyyy-dd-mm';
    Col(G, 0).GroupInterval := giMonth;
    G.GroupByColumn(0);
    AssertEquals('ISO first; the others no dates', '0:2026-03 #1 0: #0 #2 #3 ', Shown(G));
  finally
    DefaultFormatSettings := saved;
  end;
end;

{ The catalogue entries of AIds, cut out of the shipped Chinese catalogue, as a catalogue of
  their own -- so that a test translates only them. }
function ShippedZhEntries(const AIds: array of string): string;
var
  sl: TStringList;
  i, k: Integer;
  take: Boolean;
begin
  Result := 'msgid ""' + LineEnding + 'msgstr ""' + LineEnding +
    '"Content-Type: text/plain; charset=UTF-8\n"' + LineEnding +
    '"Language: zh_CN\n"' + LineEnding + LineEnding;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'languages' + PathDelim
      + 'tycontrols.strconsts.zh_CN.po');
    take := False;
    for i := 0 to sl.Count - 1 do
    begin
      if Copy(sl[i], 1, 3) = '#: ' then
      begin
        take := False;
        for k := 0 to High(AIds) do
          if sl[i] = '#: tycontrols.strconsts.' + AIds[k] then take := True;
      end;
      if take then Result := Result + sl[i] + LineEnding;
    end;
  finally
    sl.Free;
  end;
end;

{ Red if the headings are not written with rsGridGroupYear / rsGridGroupMonth as the shipped
  Chinese catalogue has them (2026年, 2026年2月) -- the English year format writes the key
  itself, so only a translation shows that the year goes through it. }
procedure TTyGridGroups3Test.TestTheHeadingsFollowTheCatalogue;
const
  EnPo =
    'msgid ""' + LineEnding + 'msgstr ""' + LineEnding +
    '"Content-Type: text/plain; charset=UTF-8\n"' + LineEnding + LineEnding +
    '#: tycontrols.strconsts.rsgridgroupyear' + LineEnding +
    'msgid "yyyy"' + LineEnding + 'msgstr "yyyy"' + LineEnding + LineEnding +
    '#: tycontrols.strconsts.rsgridgroupmonth' + LineEnding +
    'msgid "mmmm yyyy"' + LineEnding + 'msgstr "mmmm yyyy"' + LineEnding;
var
  G: TGroup2Grid;
  po: TPOFile;
begin
  G := NewDateGrid(['2026-02-01', '2025-11-30']);
  po := TPOFile.Create(True);
  try
    po.ReadPOText(ShippedZhEntries(['rsgridgroupyear', 'rsgridgroupmonth']));
    AssertTrue('translated', TranslateUnitResourceStrings('tyControls.StrConsts', po));
  finally
    po.Free;
  end;
  try
    Col(G, 0).GroupInterval := giYear;
    G.GroupByColumn(0);
    AssertEquals('years', '2025年|2026年|', Captions(G));
    Col(G, 0).GroupInterval := giMonth;
    AssertEquals('months, the name left out', '2025年11月|2026年2月|', Captions(G));
  finally
    po := TPOFile.Create(True);      { English again: there is no call that takes it back }
    try
      po.ReadPOText(EnPo);
      TranslateUnitResourceStrings('tyControls.StrConsts', po);
    finally
      po.Free;
    end;
  end;
  AssertEquals('English again', 'yyyy', rsGridGroupYear);
end;

{ Red if an interval on one level makes the levels without one ordered by their texts rather
  than by the column's comparison (OnCompareCells): High, Medium, Low became High, Low,
  Medium. }
procedure TTyGridGroups3Test.TestAnIntervalLeavesOnCompareCellsToTheOtherLevels;
const
  P: array[0..5] of string = ('Low', 'High', 'Medium', 'Low', 'High', 'Medium');
var
  G: TGroup2Grid;
  i: Integer;
begin
  G := NewDateGrid(['2023-01-05', '2024-02-01', '2023-03-03', '2024-04-04', '2023-05-05',
    '2024-06-06']);
  for i := 0 to 5 do G.Cells[2, i] := P[i];
  G.OnCompareCells := @HookPriority;
  G.GroupByColumns([2, 0]);
  AssertEquals('by the host''s comparison', 'HighMediumLow', TopKeys(G));
  Col(G, 0).GroupInterval := giYear;
  AssertEquals('the same with an interval inside', 'HighMediumLow', TopKeys(G));
  AssertEquals('years inside',
    '0:High 1:2023 #4 1:2024 #1 0:Medium 1:2023 #2 1:2024 #5 0:Low 1:2023 #0 1:2024 #3 ',
    Shown(G));
end;

{ Red if a level without an interval beside one loses its column's sort kind: amounts sorted
  as numbers (9 before 10) would come as text (10 before 9), or the keys of a level that asks
  for none are read anyway. }
procedure TTyGridGroups3Test.TestAnIntervalLeavesANumberLevelInNumberOrder;
const
  A: array[0..3] of string = ('10', '9', '10', '9');
var
  G: TGroup2Grid;
  i: Integer;
begin
  G := NewDateGrid(['2026-02-01', '2025-03-05', '2025-02-20', '2026-01-01']);
  for i := 0 to 3 do G.Cells[2, i] := A[i];
  Col(G, 2).SortKind := gskNumber;
  G.GroupByColumns([2, 0]);
  Col(G, 0).GroupInterval := giYear;
  AssertEquals('9 before 10, years inside',
    '0:9 1:2025 #1 1:2026 #3 0:10 1:2025 #2 1:2026 #0 ', Shown(G));
end;

{ Red if an interval works on the outermost level only. }
procedure TTyGridGroups3Test.TestAnIntervalOnAnInnerLevel;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['2026-02-01', '2026-03-05', '2026-02-20', '2025-02-01']);
  G.Cells[2, 0] := 'E';
  G.Cells[2, 1] := 'E';
  G.Cells[2, 2] := 'N';
  G.Cells[2, 3] := 'E';
  Col(G, 0).GroupInterval := giYear;
  G.GroupByColumns([2, 0]);
  AssertEquals('years inside the regions',
    '0:E 1:2025 #3 1:2026 #0 #1 0:N 1:2026 #2 ', Shown(G));
end;

{ Red if setting GroupInterval on a grouped column leaves the groups as they were. }
procedure TTyGridGroups3Test.TestChangingTheIntervalRegroups;
var
  G: TGroup2Grid;
begin
  G := NewDateGrid(['2026-02-01', '2026-03-05', '2026-02-20']);
  G.GroupByColumn(0);
  AssertEquals('by value', 3, G.GroupCount);
  Col(G, 0).GroupInterval := giMonth;
  AssertEquals('by month', '0:2026-02 #0 #2 0:2026-03 #1 ', Shown(G));
  Col(G, 0).GroupInterval := giYear;
  AssertEquals('by year', '0:2026 #0 #1 #2 ', Shown(G));
  Col(G, 0).GroupInterval := giValue;
  AssertEquals('by value again', 3, G.GroupCount);
end;

{ Red if an interval set in the form file on a column grouped in the form file is not applied
  to the data filled in afterwards. }
procedure TTyGridGroups3Test.TestAFormFileIntervalGroups;
const
  Form =
    'object Group3Host4: TGroup3HostForm'#10 +
    '  object Grid: TGroup2Grid'#10 +
    '    GroupFooters = gfNone'#10 +
    '    Header.Columns = <'#10 +
    '      item'#10 +
    '        GroupIndex = 0'#10 +
    '        GroupInterval = giYear'#10 +
    '      end'#10 +
    '      item'#10 +
    '      end>'#10 +
    '  end'#10 +
    'end'#10;
var
  G: TGroup2Grid;
begin
  DefaultFormatSettings.DateSeparator := '-';
  DefaultFormatSettings.ShortDateFormat := 'yyyy-mm-dd';
  G := LoadFormGrid(Form);
  G.RowCount := 3;
  G.Cells[0, 0] := '2026-05-01';
  G.Cells[0, 1] := '2025-05-01';
  G.Cells[0, 2] := '2026-01-01';
  AssertEquals('by year', '0:2025 #1 0:2026 #0 #2 ', Shown(G));
end;

{ ==== #356: exports that carry the group rows ==== }

function TTyGridGroups3Test.NewExportGrid: TGroup2Grid;
const
  K: array[0..4] of string = ('A', 'B', 'A', 'B', 'A');
  V: array[0..4] of string = ('10', '1', '20', '2', '30');
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TGroup2Grid.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 400, 300);
  c := Result.Header.Columns.Add as TTyColumn;
  c.Text := 'Region';
  c := Result.Header.Columns.Add as TTyColumn;
  c.Text := 'Amount';
  Result.RowCount := 5;
  for i := 0 to 4 do
  begin
    Result.Cells[0, i] := K[i];
    Result.Cells[1, i] := V[i];
  end;
  Result.GroupRowFormat := '%s (%d)';
  Result.SetColumnAggregate(1, gagSum);
  Result.GroupByColumn(0);
end;

function TTyGridGroups3Test.Lines(const AItems: array of string): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(AItems) do Result := Result + AItems[i] + LineEnding;
end;

{ Red if ExportGroupRows is not published, is written at its default (False), or is not read
  back. }
procedure TTyGridGroups3Test.TestExportGroupRowsStreams;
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
    Src.Name := 'Group3Host5';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    AssertFalse('False by default', Src.Grid.ExportGroupRows);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('not written at its default', 0, Pos('ExportGroupRows', Txt.DataString));
    Src.Grid.ExportGroupRows := True;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back', (Dst.FindComponent('Grid') as TTyStringGrid).ExportGroupRows);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if the CSV export writes no line for a heading (its caption) and a footer (its subtotals
  under their columns) where they stand in the grid, or writes them while ExportGroupRows is
  off. A collapsed group's heading carries the subtotals its row shows; its rows stay out. }
procedure TTyGridGroups3Test.TestCsvCarriesHeadingsAndFooters;
var
  G: TGroup2Grid;
begin
  G := NewExportGrid;
  AssertEquals('off: the data rows only', Lines(['Region,Amount', 'A,10', 'A,20', 'A,30',
    'B,1', 'B,2']), G.SaveToCSVText);
  G.ExportGroupRows := True;
  AssertEquals('on: headings and footers where they stand', Lines(['Region,Amount',
    'A (3),', 'A,10', 'A,20', 'A,30', ',Sum 60', 'B (2),', 'B,1', 'B,2', ',Sum 3']),
    G.SaveToCSVText);
  G.CollapseGroup(1);
  AssertEquals('a collapsed group: its heading with the subtotal its row shows',
    Lines(['Region,Amount', 'A (3),', 'A,10', 'A,20', 'A,30', ',Sum 60', 'B (2),Sum 3']),
    G.SaveToCSVText);
end;

{ Red if a subtotal of the column the caption is written in is lost on a heading line (the
  grid puts a covered subtotal in brackets after the caption), or is not under its column on a
  footer line. }
procedure TTyGridGroups3Test.TestTheCaptionsColumnsSubtotalFollowsTheCaption;
var
  G: TGroup2Grid;
begin
  G := NewExportGrid;
  G.SetColumnAggregate(0, gagCount);
  G.ExportGroupRows := True;
  G.CollapseGroup(1);
  AssertEquals('count in brackets on the heading, under its column on the footer',
    Lines(['Region,Amount', 'A (3),', 'A,10', 'A,20', 'A,30', 'Count 3,Sum 60',
      'B (2) (Count 2),Sum 3']), G.SaveToCSVText);
end;

{ Red if the subtotals on a heading line follow anything but the heading row: without footer
  rows (gfNone) the row shows them, without ShowGroupSubtotals it does not. }
procedure TTyGridGroups3Test.TestAHeadingLineShowsWhatItsRowShows;
var
  G: TGroup2Grid;
begin
  G := NewExportGrid;
  G.ExportGroupRows := True;
  G.GroupFooters := gfNone;
  AssertEquals('no footers: the subtotals on the headings', Lines(['Region,Amount',
    'A (3),Sum 60', 'A,10', 'A,20', 'A,30', 'B (2),Sum 3', 'B,1', 'B,2']), G.SaveToCSVText);
  G.ShowGroupSubtotals := False;
  AssertEquals('no subtotals on the rows', Lines(['Region,Amount',
    'A (3),', 'A,10', 'A,20', 'A,30', 'B (2),', 'B,1', 'B,2']), G.SaveToCSVText);
end;

{ Red if the caption is not written in the first column exported (a range that starts at
  column 1, a hidden column left out), or if the lines of a nested grouping are not in the
  grid's order (headings outer first, footers inner first). }
procedure TTyGridGroups3Test.TestCsvColumnsAndNesting;
var
  G: TGroup2Grid;
begin
  G := NewExportGrid;
  G.ExportGroupRows := True;
  AssertEquals('from column 1: the caption there', Lines(['Amount', 'A (3)', '10', '20',
    '30', 'Sum 60', 'B (2)', '1', '2', 'Sum 3']), G.SaveToCSVText(',', -1, -1, 1, 1));
  G.Header.Columns.Items[0].Visible := False;
  AssertEquals('column 0 hidden: the caption in column 1', Lines(['Amount', 'A (3)', '10',
    '20', '30', 'Sum 60', 'B (2)', '1', '2', 'Sum 3']),
    G.SaveToCSVText(',', -1, -1, -1, -1, True, True));
  G.Header.Columns.Items[0].Visible := True;
  G.Cells[1, 0] := '10';
  G.GroupByColumns([0, 1]);
  G.GroupFooters := gfWhenExpanded;
  AssertEquals('two levels', Lines(['Region,Amount',
    'A (3),', '10 (1),', 'A,10', ',Sum 10', '20 (1),', 'A,20', ',Sum 20', '30 (1),', 'A,30',
    ',Sum 30', ',Sum 60',
    'B (2),', '1 (1),', 'B,1', ',Sum 1', '2 (1),', 'B,2', ',Sum 2', ',Sum 3']),
    G.SaveToCSVText);
end;

{ Red if the HTML export writes no row for a heading and a footer, or writes them while
  ExportGroupRows is off. }
procedure TTyGridGroups3Test.TestHtmlCarriesHeadingsAndFooters;
var
  G: TGroup2Grid;
  html: string;
begin
  G := NewExportGrid;
  AssertEquals('off: no heading', 0, Pos('A (3)', G.SaveToHTMLText));
  G.ExportGroupRows := True;
  html := G.SaveToHTMLText;
  AssertEquals('on', Lines(['<table border="1" cellspacing="0" cellpadding="4">',
    '<tr><th>Region</th><th>Amount</th></tr>',
    '<tr><td>A (3)</td><td></td></tr>',
    '<tr><td>A</td><td>10</td></tr>', '<tr><td>A</td><td>20</td></tr>',
    '<tr><td>A</td><td>30</td></tr>',
    '<tr><td></td><td>Sum 60</td></tr>',
    '<tr><td>B (2)</td><td></td></tr>',
    '<tr><td>B</td><td>1</td></tr>', '<tr><td>B</td><td>2</td></tr>',
    '<tr><td></td><td>Sum 3</td></tr>',
    '</table>']), html);
end;

{ Red if a copied range that crosses a footer and a heading leaves them out with
  ExportGroupRows on, or takes them in with it off. }
procedure TTyGridGroups3Test.TestCopyCarriesTheGroupRowsItCrosses;
var
  G: TGroup2Grid;
begin
  G := NewExportGrid;
  G.SelectRange(0, 2, 1, 1);         { A's second row to B's first, across A's footer }
  AssertEquals('off', Lines(['A'#9'20', 'A'#9'30', 'B'#9'1']), G.SelectionAsText);
  G.ExportGroupRows := True;
  AssertEquals('on', Lines(['A'#9'20', 'A'#9'30', #9'Sum 60', 'B (2)'#9, 'B'#9'1']),
    G.SelectionAsText);
  G.Header.Columns.Items[0].Visible := False;
  AssertEquals('column 0 hidden: the caption in column 1',
    Lines(['20', '30', 'Sum 60', 'B (2)', '1']), G.SelectionAsText);
end;

{ Red if the JSON export, which the issue leaves as it was, takes the group rows in, or if an
  ungrouped grid exports anything else with ExportGroupRows on. }
procedure TTyGridGroups3Test.TestJsonAndUngroupedGridsAreUnchanged;
var
  G: TGroup2Grid;
  json, csv: string;
begin
  G := NewExportGrid;
  json := G.SaveToJSONText;
  G.ExportGroupRows := True;
  AssertEquals('JSON as before', json, G.SaveToJSONText);
  G.UngroupRows;
  csv := G.SaveToCSVText;
  G.ExportGroupRows := False;
  AssertEquals('ungrouped: the same CSV', G.SaveToCSVText, csv);
end;

{ Red if a group line's texts are written into the CSV unquoted (a comma in a caption splits
  it) or into the HTML unescaped. }
procedure TTyGridGroups3Test.TestGroupLinesAreQuotedAndEscaped;
var
  G: TGroup2Grid;
begin
  G := NewExportGrid;
  G.ExportGroupRows := True;
  G.GroupRowFormat := '<%s>, %d';
  AssertTrue('quoted in the CSV', Pos(LineEnding + '"<A>, 3",' + LineEnding,
    G.SaveToCSVText) > 0);
  AssertTrue('escaped in the HTML', Pos('<td>&lt;A&gt;, 3</td>', G.SaveToHTMLText) > 0);
end;

{ ==== #355: sticky group rows ==== }

{ ---- TGroup3Grid ---- }

function TGroup3Grid.PinnedText: string;
var
  pinned: TTyGridPinnedRows;
  i: Integer;
begin
  Result := '';
  pinned := PinnedGroupRows(GridMetrics);
  for i := 0 to High(pinned) do
  begin
    if Result <> '' then Result := Result + ' ';
    Result := Result + GroupInfo(pinned[i].Group).Key + '@' + IntToStr(pinned[i].Top);
  end;
end;

function TGroup3Grid.PosAtY(Y: Integer): Integer;
begin
  Result := RowPosAt(Y, GridMetrics);
end;

function TGroup3Grid.ViewTop(APos: Integer): Integer;
begin
  Result := RowViewTop(APos, GridMetrics);
end;

function TGroup3Grid.Scroll: Integer;
begin
  Result := ScrollY;
end;

procedure TGroup3Grid.SetScroll(AValue: Integer);
begin
  ScrollY := AValue;
end;

function TGroup3Grid.DividerAt(X, Y: Integer): Integer;
begin
  Result := RowDividerAtY(X, Y);
end;

{ ---- the fixture's sticky grid ---- }

function TTyGridGroups3Test.NewStickyGrid: TGroup3Grid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TGroup3Grid.Create(FForm);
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
  Result.RowCount := 60;
  for i := 0 to 59 do
  begin
    if i < 20 then Result.Cells[0, i] := 'A'
    else if i < 40 then Result.Cells[0, i] := 'B'
    else Result.Cells[0, i] := 'C';
    Result.Cells[1, i] := IntToStr(i);
    if i mod 20 < 10 then Result.Cells[2, i] := 'x' else Result.Cells[2, i] := 'y';
  end;
  Result.GroupFooters := gfNone;
  Result.GroupByColumns([0, 2]);
  Result.StickyGroupRows := True;
end;

function TTyGridGroups3Test.PixelsEqual(A, B: TBGRABitmap; const R: TRect): Boolean;
var
  x, y: Integer;
begin
  Result := False;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
      if A.GetPixel(x, y) <> B.GetPixel(x, y) then Exit;
  Result := True;
end;

{ Red if StickyGroupRows is not published, is written at its default (False), or is not read
  back. }
procedure TTyGridGroups3Test.TestStickyGroupRowsStreams;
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
    Src.Name := 'Group3Host6';
    Src.Grid := TTyStringGrid.Create(Src);
    Src.Grid.Name := 'Grid';
    Src.Grid.Parent := Src;
    AssertFalse('False by default', Src.Grid.StickyGroupRows);
    MS.WriteComponent(Src);
    MS.Position := 0;
    ObjectBinaryToText(MS, Txt);
    AssertEquals('not written at its default', 0, Pos('StickyGroupRows', Txt.DataString));
    Src.Grid.StickyGroupRows := True;
    MS.Clear;
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    AssertTrue('read back', (Dst.FindComponent('Grid') as TTyStringGrid).StickyGroupRows);
  finally
    Txt.Free;
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red if the group rows of the top row are not pinned under the headers, one per level, while
  its rows are in view -- or if a heading still on screen where it would be pinned is pinned
  over itself. Off, nothing is pinned. }
procedure TTyGridGroups3Test.TestTheTopRowsGroupsArePinned;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  AssertEquals('at the top: the headings are where they are', '', G.PinnedText);
  G.SetScroll(100);
  AssertEquals('A and its x, one per level', 'A@0 x@20', G.PinnedText);
  G.SetScroll(470);
  AssertEquals('B and its x', 'B@0 x@20', G.PinnedText);
  G.SetScroll(460);
  AssertEquals('B''s heading on screen at the top: nothing pinned', '', G.PinnedText);
  G.StickyGroupRows := False;
  G.SetScroll(100);
  AssertEquals('off: nothing pinned', '', G.PinnedText);
end;

{ Red if a pinned row stays where it is while the next heading arrives under it (it must be
  pushed up by it), or if the next heading is not pinned in its place once it has arrived. }
procedure TTyGridGroups3Test.TestTheNextHeadingPushesThemUp;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.SetScroll(205);         { A/y's heading 35 px from the top: x is pushed up 5 px }
  AssertEquals('x pushed up', 'A@0 x@15', G.PinnedText);
  AssertEquals('where they overlap, A (drawn over x) is hit', 0, G.PosAtY(17));
  AssertEquals('x below A', 1, G.PosAtY(25));
  G.SetScroll(220);         { A/y's heading exactly where x would be }
  AssertEquals('y''s own heading there', 'A@0', G.PinnedText);
  G.SetScroll(225);
  AssertEquals('y pinned now', 'A@0 y@20', G.PinnedText);
  G.SetScroll(450);         { B's heading 10 px from the top }
  AssertEquals('A pushed up by B, y gone behind it', 'A@-10', G.PinnedText);
end;

{ Red if a footer row is not counted as its group's (the group would leave its pinned place
  before its footer has scrolled past). }
procedure TTyGridGroups3Test.TestAFooterBelongsToItsGroup;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.SetColumnAggregate(1, gagSum);
  G.GroupFooters := gfWhenExpanded;
  { A 0, A/x 20, rows 40..239, x's footer 240..259, A/y 260 }
  G.SetScroll(225);         { x's footer 35 px down }
  AssertEquals('x still pinned, pushed by its footer''s end', 'A@0 x@15', G.PinnedText);
end;

{ Red if a heading in the frozen rows (always on screen) is pinned once more, or if the levels
  under it are not pinned under the frozen rows. }
procedure TTyGridGroups3Test.TestAFrozenHeadingIsNotPinnedAgain;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.FixedRows := 1;          { A's heading is frozen }
  G.SetScroll(100);
  AssertEquals('only x, under the frozen row', 'x@20', G.PinnedText);
  AssertEquals('a row of A/x comes in under x alone', 40, G.ViewTop(6));
end;

{ Red if a body too short for the pinned rows and a row asks for the row to go further down
  than there is room (it is brought as far into view as it can be). }
procedure TTyGridGroups3Test.TestAShortBodyBringsTheRowInAsFarAsItCan;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.Height := 50;
  AssertEquals('room for the row only below 30', 30, G.ViewTop(30));
end;

{ Red if a click on a pinned row the next heading has pushed up under an outer one leaves it
  there, mostly hidden (it is brought into view below the outer pinned rows), or if the
  scroll that brings a group row into view leaves it under them. }
procedure TTyGridGroups3Test.TestAPushedPinnedRowIsBroughtInFull;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.CollapseGroup(1);          { A/x: its heading alone, 20..40 in the content }
  G.SetScroll(15);
  AssertEquals('x pushed up under A by its own end', 'A@0 x@5', G.PinnedText);
  G.ClickAt(200, 22);          { below A, on what shows of x }
  AssertEquals('on x', 'x', G.GroupInfo(G.FocusedGroup).Key);
  AssertEquals('brought in below A', 20, G.RowRectAt(1).Top);
  AssertEquals('so far and no further', 0, G.Scroll);
end;

{ Red if a press on the mark of a pinned row pushed up under an outer one is judged against
  where the row is after the cursor has scrolled it in (the mark is not there any more, and
  the press only focuses). }
procedure TTyGridGroups3Test.TestAPressOnAPushedRowsMarkToggles;
var
  G: TGroup3Grid;
  tg: TRect;
begin
  G := NewStickyGrid;
  G.CollapseGroup(1);
  G.SetScroll(15);
  tg := G.ToggleRectAt(1);
  AssertTrue('its mark half under A', (tg.Top < 20) and (tg.Bottom > 20));
  G.ClickAt((tg.Left + tg.Right) div 2, 20);
  AssertFalse('x expanded', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('and brought in below A', 20, G.RowRectAt(1).Top);
end;

{ Red if a press on the mark of a group row half out of view at the top is judged after the
  cursor has scrolled the row in (no pinned rows here). }
procedure TTyGridGroups3Test.TestAPressOnTheMarkOfARowHalfOutOfViewToggles;
var
  G: TGroup3Grid;
  tg: TRect;
begin
  G := NewStickyGrid;
  G.StickyGroupRows := False;
  G.SetScroll(10);
  tg := G.ToggleRectAt(0);
  AssertTrue('its mark half out of view', (tg.Top < 0) and (tg.Bottom > 0));
  G.ClickAt((tg.Left + tg.Right) div 2, 2);
  AssertTrue('A collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('scrolled in', 0, G.Scroll);
end;

{ Red if the edge of a row a pinned row covers can still be dragged in the row header slot
  (the row is not there to be seen), or if the edges below the pinned rows cannot. }
procedure TTyGridGroups3Test.TestNoRowIsResizedUnderAPinnedRow;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.ShowIndicator := True;
  G.SetScroll(100);           { A and x pinned over 0..40 }
  AssertEquals('under the pinned rows: no edge', -1, G.DividerAt(5, 20));
  AssertEquals('below them: the edge of the row there', 7, G.DividerAt(5, 60));
  G.StickyGroupRows := False;
  AssertEquals('off: the edge of the row at 20', 5, G.DividerAt(5, 20));
end;

{ Red if the edge of a row the pinned rows cover is taken from just below them (the pointer is
  on a row that is shown, the edge it lies near is the covered row's). }
procedure TTyGridGroups3Test.TestACoveredRowsEdgeIsNotTakenFromBelowThePinnedRows;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.ShowIndicator := True;
  G.SetScroll(100);           { A and x pinned over 0..40; position 6 lies under x }
  AssertEquals('just below the pinned rows: not the covered row''s edge', -1, G.DividerAt(5, 41));
  AssertEquals('the next edge down is the shown row''s', 7, G.DividerAt(5, 59));
  G.StickyGroupRows := False;
  AssertEquals('off: the edge of position 6', 6, G.DividerAt(5, 41));
end;

{ Red if code that toggles a group whose pinned row is pushed up under an outer one puts its
  heading where that row was (under the outer one) instead of below it. }
procedure TTyGridGroups3Test.TestCodeTogglingAPushedRowBringsItBelow;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.CollapseGroup(1);
  G.SetScroll(15);
  AssertEquals('x pushed', 'A@0 x@5', G.PinnedText);
  G.ExpandGroup(1);
  AssertEquals('its heading below A', 20, G.RowRectAt(1).Top);
  AssertEquals('scrolled to it', 0, G.Scroll);
end;

{ Red if the pinned rows do not start under the whole header stack (the grouping panel and the
  column headers shown), or do not scale with the PPI. }
procedure TTyGridGroups3Test.TestThePinnedRowsSitUnderTheHeaderStack;
var
  G: TGroup3Grid;
  top: Integer;
begin
  G := NewStickyGrid;
  G.Header.Options := G.Header.Options + [hoVisible];
  G.ShowGroupPanel := True;
  top := G.FrozenH;
  AssertTrue('a header stack', top > 36);
  G.SetScroll(100);
  AssertEquals('under the stack', 'A@' + IntToStr(top) + ' x@' + IntToStr(top + 20),
    G.PinnedText);
  G := NewStickyGrid;
  G.Font.PixelsPerInch := 168;
  G.SetScroll(175);          { five rows of 35 px }
  AssertEquals('168 PPI', 'A@0 x@35', G.PinnedText);
end;

{ Red if a point on a pinned row is answered as the row it covers (a cell, or a data row) and
  not as the group row drawn there. }
procedure TTyGridGroups3Test.TestAPinnedRowIsHitAsItsGroupRow;
var
  G: TGroup3Grid;
  hit: TTyGridHit;
begin
  G := NewStickyGrid;
  G.SetScroll(600);          { B @0, B/x @20 }
  AssertEquals('B and x pinned', 'B@0 x@20', G.PinnedText);
  AssertEquals('slot 0 is B''s heading', 23, G.PosAtY(5));
  AssertEquals('slot 1 is x''s heading', 24, G.PosAtY(25));
  AssertEquals('under the stack, the rows as they are', 32, G.PosAtY(45));
  hit := G.HitAt(200, 25);
  AssertTrue('no cell under a pinned row', hit.Part = ghpNowhere);
  G.StickyGroupRows := False;
  AssertEquals('off: the row under it', 30, G.PosAtY(5));
end;

{ Red if a click on a pinned row does not put the cursor on its group, or scrolls to the group's
  heading (it is on screen, pinned). }
procedure TTyGridGroups3Test.TestAClickOnAPinnedRowFocusesItsGroup;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.SetScroll(600);
  G.ClickAt(200, 30);
  AssertTrue('a group focused', G.FocusedGroup >= 0);
  AssertEquals('x', 'x', G.GroupInfo(G.FocusedGroup).Key);
  AssertEquals('of B', 1, G.GroupInfo(G.FocusedGroup).Level);
  AssertFalse('not toggled', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('no scroll', 600, G.Scroll);
end;

{ Red if the pinned row's expand mark is not where it is drawn (the click lands on the row it
  covers), or if the group toggled from its pinned row does not stay where it was: its own
  heading takes the pinned row's place. }
procedure TTyGridGroups3Test.TestAPinnedRowToggles;
var
  G: TGroup3Grid;
  tg: TRect;
begin
  G := NewStickyGrid;
  G.SetScroll(600);
  tg := G.ToggleRectAt(24);
  AssertTrue('the mark on the pinned row', (tg.Top >= 20) and (tg.Bottom <= 40));
  G.ClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
  AssertTrue('x collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('its heading where the pinned row was', 20, G.RowRectAt(24).Top);
  AssertEquals('scrolled to it', 460, G.Scroll);
  AssertEquals('nothing pinned over it', '', G.PinnedText);
end;

{ Red if a double-click on a pinned row does not toggle its group like any group row's. }
procedure TTyGridGroups3Test.TestADoubleClickOnAPinnedRowToggles;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.SetScroll(600);
  G.DoubleClickAt(200, 30);
  AssertTrue('x collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('its heading where the pinned row was', 20, G.RowRectAt(24).Top);
end;

{ Red if the keys and code bring a row into view under the pinned rows (hidden by them) rather
  than below them. }
procedure TTyGridGroups3Test.TestTheCursorIsNeverLeftUnderThePinnedRows;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.SetScroll(600);
  AssertEquals('a data row goes under its two group rows', 40, G.ViewTop(30));
  AssertEquals('a heading of level 1 under one', 20, G.ViewTop(24));
  AssertEquals('a heading of level 0 under none', 0, G.ViewTop(23));
  G.Row := 25;               { position 30, under B and x at 600 }
  AssertEquals('scrolled to below the stack', 560, G.Scroll);
  AssertEquals('the row just under it', 40, G.RowRectAt(30).Top);
  G.KeyWith(VK_UP, []);
  AssertEquals('up: the next row comes in below the stack too', 540, G.Scroll);
  G.StickyGroupRows := False;
  AssertEquals('off: nothing to keep out from under', 0, G.ViewTop(30));
end;

{ Red if the keys that toggle a focused group row do not keep a pinned group's heading where
  its pinned row was. }
procedure TTyGridGroups3Test.TestAFocusedPinnedRowTogglesWithTheKeys;
var
  G: TGroup3Grid;
begin
  G := NewStickyGrid;
  G.SetScroll(600);
  G.ClickAt(200, 30);        { the cursor on the pinned x }
  G.KeyWith(VK_LEFT, []);
  AssertTrue('x collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('its heading where the pinned row was', 20, G.RowRectAt(24).Top);
  G.KeyWith(VK_RIGHT, []);
  AssertFalse('x expanded again', G.GroupInfo(G.FocusedGroup).Collapsed);
  AssertEquals('still there', 20, G.RowRectAt(24).Top);
end;

{ Red if a pinned row's expand mark is not mirrored with the grid (RTL), so the click lands on
  nothing. }
procedure TTyGridGroups3Test.TestAPinnedRowTogglesRightToLeft;
var
  G: TGroup3Grid;
  tg: TRect;
begin
  G := NewStickyGrid;
  G.BiDiMode := bdRightToLeft;
  G.SetScroll(600);
  tg := G.ToggleRectAt(24);
  AssertTrue('mirrored: at the right', tg.Left > 300);
  G.ClickAt((tg.Left + tg.Right) div 2, (tg.Top + tg.Bottom) div 2);
  AssertTrue('x collapsed', G.GroupInfo(G.FocusedGroup).Collapsed);
end;

{ Red if a pinned row is not drawn the way its group row is drawn in that place (background,
  mark, caption), or lets the rows under it show through. }
procedure TTyGridGroups3Test.TestAPinnedRowIsDrawnLikeItsRow;
var
  G: TGroup3Grid;
  top, pinned: TBGRABitmap;
begin
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; --grid-frozen-line-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridGroupRow { background: rgba(0, 200, 0, 0.5); color: #0000FF; }');
  G := NewStickyGrid;
  G.DoubleBuffered := False;
  top := G.Render;
  G.SetScroll(100);
  pinned := G.Render;
  try
    AssertTrue('A and x drawn as at the top', PixelsEqual(top, pinned, Rect(0, 0, 400, 40)));
    AssertTrue('the rows under them do not show through: a row of A shows at the top otherwise',
      not PixelsEqual(top, pinned, Rect(0, 40, 400, 60)));
    G.SetScroll(205);        { x pushed 5 px up under A }
    pinned.Free;
    pinned := G.Render;
    AssertTrue('A drawn over x sliding up under it', PixelsEqual(top, pinned, Rect(0, 0, 400, 20)));
    G.SetScroll(100);
    G.DoubleBuffered := True;
    pinned.Free;
    pinned := G.Render;
    AssertTrue('double-buffered too', PixelsEqual(top, pinned, Rect(0, 0, 400, 40)));
  finally
    top.Free;
    pinned.Free;
  end;
end;

{ Red if the bottom of the pinned rows gets no edge from the theme's frozen-band line, or gets
  one while nothing is pinned. }
procedure TTyGridGroups3Test.TestThePinnedRowsHaveTheFrozenEdge;
var
  G: TGroup3Grid;
  B: TBGRABitmap;
begin
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; --grid-frozen-line-width: 2px;' +
    ' --grid-frozen-line-color: #FF0000; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }');
  G := NewStickyGrid;
  G.DoubleBuffered := False;
  B := G.Render;
  try
    AssertTrue('nothing pinned: no edge', B.GetPixel(200, 39) <> BGRA(255, 0, 0));
  finally
    B.Free;
  end;
  G.SetScroll(100);
  B := G.Render;
  try
    AssertTrue('the edge under the stack', B.GetPixel(200, 39) = BGRA(255, 0, 0));
    AssertTrue('two pixels', B.GetPixel(200, 38) = BGRA(255, 0, 0));
    AssertTrue('not over the next row', B.GetPixel(200, 40) <> BGRA(255, 0, 0));
  finally
    B.Free;
  end;
end;

{ Red if the scroll's fast path moves the pinned rows with the content (they are drawn again
  where they stay): the frame it makes must be the one a full repaint makes. }
procedure TTyGridGroups3Test.TestTheFastScrollKeepsThePinnedRows;
var
  G: TGroup3Grid;
  fast, full: TBGRABitmap;
  frames: Integer;
begin
  G := NewStickyGrid;
  G.DoubleBuffered := False;
  G.SetScroll(100);
  G.Render.Free;
  frames := G.FastFrames;
  G.ScrollBy(30);
  fast := G.Render;
  try
    AssertEquals('the fast path was taken', frames + 1, G.FastFrames);
    G.Forget;
    full := G.Render;
    try
      AssertTrue('down: the same frame', PixelsEqual(fast, full, Rect(0, 0, 400, 300)));
    finally
      full.Free;
    end;
  finally
    fast.Free;
  end;
  G.ScrollBy(-50);
  fast := G.Render;
  try
    G.Forget;
    full := G.Render;
    try
      AssertTrue('up: the same frame', PixelsEqual(fast, full, Rect(0, 0, 400, 300)));
    finally
      full.Free;
    end;
  finally
    fast.Free;
  end;
end;

{ Red if the scroll's fast path moves the shadow under the pinned rows with the content: the
  shadow lies below the pinned rows, so the band drawn anew must take it in too. }
procedure TTyGridGroups3Test.TestTheFastScrollKeepsTheShadowUnderThePinnedRows;
var
  G: TGroup3Grid;
  fast, full: TBGRABitmap;
  frames: Integer;
begin
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; --grid-frozen-line-width: 0px;' +
    ' --grid-frozen-shadow-size: 4px; --grid-frozen-shadow-color: #FF0000; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }');
  G := NewStickyGrid;
  G.DoubleBuffered := False;
  G.SetScroll(100);
  G.Render.Free;
  frames := G.FastFrames;
  G.ScrollBy(30);
  fast := G.Render;
  try
    AssertEquals('the fast path was taken', frames + 1, G.FastFrames);
    AssertTrue('a shadow under the pinned rows', fast.GetPixel(200, 41).green < 255);
    G.Forget;
    full := G.Render;
    try
      AssertTrue('down: the same frame', PixelsEqual(fast, full, Rect(0, 0, 400, 300)));
    finally
      full.Free;
    end;
  finally
    fast.Free;
  end;
  G.ScrollBy(-50);
  fast := G.Render;
  try
    G.Forget;
    full := G.Render;
    try
      AssertTrue('up: the same frame', PixelsEqual(fast, full, Rect(0, 0, 400, 300)));
    finally
      full.Free;
    end;
  finally
    fast.Free;
  end;
end;

{ Red if the focused group's pinned row is not drawn with the cursor's look. }
procedure TTyGridGroups3Test.TestAFocusedPinnedRowWearsTheCursor;
var
  G: TGroup3Grid;
  B: TBGRABitmap;
begin
  FCtl.LoadThemeCss(
    ':root { --grid-group-footer-rule-width: 0px; --grid-frozen-line-width: 0px; }' +
    'TyGrid { background: #FFFFFF; color: #000000; border-width: 0px; }' +
    'TyGridCell { background: none; color: #000000; }' +
    'TyGridCell:selected { background: #0000FF; color: #FFFFFF; }' +
    'TyGridCellSelectedInactive { background: #0000FF; color: #FFFFFF; }' +
    'TyGridGroupRow { background: #FFFFFF; color: #000000; }');
  G := NewStickyGrid;
  G.DoubleBuffered := False;
  G.SetScroll(600);
  G.ClickAt(200, 30);
  B := G.Render;
  try
    AssertTrue('the pinned x wears the cursor', B.GetPixel(300, 30) = BGRA(0, 0, 255));
    AssertTrue('the pinned B does not', B.GetPixel(300, 10) <> BGRA(0, 0, 255));
  finally
    B.Free;
  end;
end;

initialization
  RegisterClass(TGroup3HostForm);
  RegisterTest(TTyGridGroups3Test);
end.
