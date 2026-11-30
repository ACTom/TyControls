unit test.grid.reveal;
{$mode objfpc}{$H+}

{ The cursor and a row that a collapsed group or a collapsed tree node hides.

  A grid's cursor is a data row. A collapsed group, or a collapsed node of a tree column, takes
  its rows out of the display order, so a cursor that is put on one of them -- by `Row :=`, by
  code that walks the data -- is nowhere on screen: nothing is highlighted and the arrow keys
  start from a place the user cannot see. Moving the cursor to such a row opens what hides it.

  A row the FILTER hides is another matter: the user asked not to see it, and it stays hidden. }

interface

uses
  Classes, SysUtils, Forms, Controls, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.Grid;

type
  TRevealGrid = class(TTyStringGrid)
  public
    function Shown(ARow: Integer): Boolean;
  end;

  TGridRevealTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    function MakeGrid(ARows: Integer): TRevealGrid;
    procedure LevelOf(Sender: TObject; ARow: Integer; var ALevel: Integer);
    procedure HasKids(Sender: TObject; ARow: Integer; var AHas: Boolean);
    procedure RefuseGroup(Sender: TObject; AGroupIndex: Integer; var AAllow: Boolean);
    procedure NoteNode(Sender: TObject; ARow: Integer);
  private
    FAsked: Integer;
    FOpened: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheCursorOpensTheGroupThatHidesItsRow;
    procedure TestTheCursorOpensEveryLevelOfGroupAboveItsRow;
    procedure TestTheCursorOpensTheNodesAboveItsRow;
    procedure TestARowTheFilterHidesStaysHidden;
    procedure TestOtherGroupsStayAsTheyWere;
    procedure TestAStepSidewaysOnARowCollapsedAwayOpensNothing;
    procedure TestTheHostIsAskedAndItsRefusalLeavesTheRowHidden;
    procedure TestTheHostIsToldOfEveryNodeThatOpened;
    { what a mutation round found unguarded }
    procedure TestTheCursorOpensTheFirstGroup;
    procedure TestARowTheFilterHidesOpensNoNodeAboveIt;
  end;

implementation

function TRevealGrid.Shown(ARow: Integer): Boolean;
begin
  Result := DataToDisplay(ARow) >= 0;
end;

procedure TGridRevealTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(FForm);
end;

procedure TGridRevealTest.TearDown;
begin
  FreeAndNil(FForm);
end;

function TGridRevealTest.MakeGrid(ARows: Integer): TRevealGrid;
var
  i: Integer;
  c: TTyColumn;
begin
  Result := TRevealGrid.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 400, 300);
  for i := 0 to 2 do
  begin
    c := Result.Header.Columns.Add as TTyColumn;
    c.Width := 80;
  end;
  Result.DefaultRowHeight := 20;
  Result.RowCount := ARows;
end;

{ 0, 1, 2, 2,  0, 1, 2, 2: two roots, each with a child that has two children. }
procedure TGridRevealTest.LevelOf(Sender: TObject; ARow: Integer; var ALevel: Integer);
begin
  case ARow mod 4 of
    0: ALevel := 0;
    1: ALevel := 1;
  else ALevel := 2;
  end;
end;

procedure TGridRevealTest.HasKids(Sender: TObject; ARow: Integer; var AHas: Boolean);
begin
  AHas := (ARow mod 4) < 2;
end;

{ Dies if moving the cursor does not expand the group its row is in. }
procedure TGridRevealTest.TestTheCursorOpensTheGroupThatHidesItsRow;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(6);
  for r := 0 to 5 do
  begin
    if r < 3 then G.Cells[0, r] := 'east' else G.Cells[0, r] := 'west';
    G.Cells[1, r] := IntToStr(r);
  end;
  G.GroupByColumn(0);
  G.CollapseAllGroups;
  AssertFalse('collapsed: row 4 is not shown', G.Shown(4));
  G.Row := 4;
  AssertEquals('the cursor is on the row it was sent to', 4, G.Row);
  AssertTrue('the row under the cursor is shown', G.Shown(4));
end;

{ Dies if only the innermost (or only the outermost) group is expanded. }
procedure TGridRevealTest.TestTheCursorOpensEveryLevelOfGroupAboveItsRow;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(8);
  for r := 0 to 7 do
  begin
    if r < 4 then G.Cells[0, r] := 'east' else G.Cells[0, r] := 'west';
    if (r mod 4) < 2 then G.Cells[1, r] := 'a' else G.Cells[1, r] := 'b';
  end;
  G.GroupByColumns([0, 1]);
  G.CollapseAllGroups;
  AssertFalse('collapsed: row 6 is not shown', G.Shown(6));
  G.Row := 6;
  AssertTrue('both levels above row 6 are open', G.Shown(6));
end;

{ Dies if moving the cursor does not expand the collapsed ancestors of its row. }
procedure TGridRevealTest.TestTheCursorOpensTheNodesAboveItsRow;
var
  G: TRevealGrid;
begin
  G := MakeGrid(8);
  G.OnGetNodeLevel := @LevelOf;
  G.OnGetHasChildren := @HasKids;
  G.TreeColumn := 0;
  G.CollapseAllNodes;
  AssertFalse('collapsed: row 6 (a grandchild) is not shown', G.Shown(6));
  G.Row := 6;
  AssertTrue('the grandchild under the cursor is shown', G.Shown(6));
  AssertFalse('its root is open', G.NodeCollapsed(4));
  AssertFalse('its parent is open', G.NodeCollapsed(5));
  AssertTrue('the other root was left collapsed', G.NodeCollapsed(0));
end;

{ Dies if revealing is done for every hidden row and not only for collapsed ones. }
procedure TGridRevealTest.TestARowTheFilterHidesStaysHidden;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(6);
  for r := 0 to 5 do
    if Odd(r) then G.Cells[0, r] := 'odd' else G.Cells[0, r] := 'even';
  G.SetColumnFilter(0, 'even');
  AssertFalse('filtered out', G.Shown(3));
  G.Row := 3;
  AssertFalse('the filter still hides it', G.Shown(3));
  AssertTrue('and still shows what it showed', G.Shown(2));
end;

{ Dies if the cursor expands every group instead of the ones above its row. }
procedure TGridRevealTest.TestOtherGroupsStayAsTheyWere;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(6);
  for r := 0 to 5 do
    if r < 3 then G.Cells[0, r] := 'east' else G.Cells[0, r] := 'west';
  G.GroupByColumn(0);
  G.CollapseAllGroups;
  G.Row := 4;
  AssertTrue('west is open', G.Shown(4));
  AssertFalse('east stays collapsed', G.Shown(1));
end;

procedure TGridRevealTest.RefuseGroup(Sender: TObject; AGroupIndex: Integer;
  var AAllow: Boolean);
begin
  Inc(FAsked);
  AAllow := False;
end;

procedure TGridRevealTest.NoteNode(Sender: TObject; ARow: Integer);
begin
  FOpened := FOpened + IntToStr(ARow) + ' ';
end;

{ Dies if the row is revealed whenever the cursor moves, and not only when its row changes:
  a group the user has just collapsed over the cursor would open at the next Left or Right. }
procedure TGridRevealTest.TestAStepSidewaysOnARowCollapsedAwayOpensNothing;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(6);
  for r := 0 to 5 do
    if r < 3 then G.Cells[0, r] := 'east' else G.Cells[0, r] := 'west';
  G.GroupByColumn(0);
  G.Row := 4;
  G.CollapseAllGroups;
  AssertFalse('collapsed over the cursor', G.Shown(4));
  G.Col := 2;
  AssertEquals('the cursor went sideways', 2, G.Col);
  AssertEquals('on the same row', 4, G.Row);
  AssertFalse('and its group is still collapsed', G.Shown(4));
end;

{ Dies if the groups are opened behind the host's back (not through the expanding event). }
procedure TGridRevealTest.TestTheHostIsAskedAndItsRefusalLeavesTheRowHidden;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(6);
  for r := 0 to 5 do
    if r < 3 then G.Cells[0, r] := 'east' else G.Cells[0, r] := 'west';
  G.GroupByColumn(0);
  G.CollapseAllGroups;
  G.OnGroupExpanding := @RefuseGroup;
  FAsked := 0;
  G.Row := 4;
  AssertEquals('the host was asked about the one group above the row', 1, FAsked);
  AssertEquals('the cursor is where it was sent', 4, G.Row);
  AssertFalse('the host said no: the row stays hidden', G.Shown(4));
end;

{ Dies if the nodes are opened without the done event, or innermost first. }
procedure TGridRevealTest.TestTheHostIsToldOfEveryNodeThatOpened;
var
  G: TRevealGrid;
begin
  G := MakeGrid(8);
  G.OnGetNodeLevel := @LevelOf;
  G.OnGetHasChildren := @HasKids;
  G.TreeColumn := 0;
  G.CollapseAllNodes;
  G.OnNodeExpanded := @NoteNode;
  FOpened := '';
  G.Row := 7;
  AssertEquals('the root, then its child; the other root not at all', '4 5 ', FOpened);
end;

{ Dies if RevealRow passes over the first of the groups (index 0) when it looks for the
  collapsed groups that hold the row. }
procedure TGridRevealTest.TestTheCursorOpensTheFirstGroup;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(6);
  for r := 0 to 5 do
    if r < 3 then G.Cells[0, r] := 'east' else G.Cells[0, r] := 'west';
  G.GroupByColumn(0);
  G.CollapseAllGroups;
  AssertFalse('collapsed: row 1 is not shown', G.Shown(1));
  G.Row := 1;
  AssertTrue('east, the first group, is open', G.Shown(1));
  AssertFalse('west stays collapsed', G.Shown(4));
end;

{ Dies if RevealRow opens the nodes above a row the filter hides: the row stays hidden and
  the nodes were opened for nothing. }
procedure TGridRevealTest.TestARowTheFilterHidesOpensNoNodeAboveIt;
var
  G: TRevealGrid;
  r: Integer;
begin
  G := MakeGrid(8);
  for r := 0 to 7 do
    if r = 6 then G.Cells[1, r] := 'drop' else G.Cells[1, r] := 'keep';
  G.OnGetNodeLevel := @LevelOf;
  G.OnGetHasChildren := @HasKids;
  G.TreeColumn := 0;
  G.CollapseAllNodes;
  G.SetColumnFilter(1, 'keep');
  G.Row := 6;
  AssertFalse('the filter still hides it', G.Shown(6));
  AssertTrue('its root stays collapsed', G.NodeCollapsed(4));
  AssertTrue('so does its parent', G.NodeCollapsed(5));
end;

initialization
  RegisterTest(TGridRevealTest);
end.
