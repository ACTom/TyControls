unit test.select.presskeeps;

{$mode objfpc}{$H+}

{ #253: with several rows selected, a plain press on one of them collapsed the selection to
  that row at once, so a drag that began with that press carried one item. The press now
  keeps the selection and the row becomes the only selected one when the button is released
  in place -- as a file manager does. What is put off is dropped when the press turns out to
  be a drag, when the selection is changed by another route in the meantime, and when the
  press is cancelled. TTyListView and TTyTreeView alike; the tree's own node drag carries
  every selected node. }

interface

uses
  Classes, SysUtils, Types, Graphics, Controls, Forms, LCLType, LMessages,
  fpcunit, testregistry,
  tyControls.Columns, tyControls.Controller,
  tyControls.ListView.Layout, tyControls.ListView, tyControls.TreeView;

type
  TListPressKeepsTest = class(TTestCase)
  private
    FForm: TForm;
    FLV: TTyListView;
    FLog: string;        // the selection events, in the order they came
    FVeto: Boolean;      // OnChanging refuses
    FClickSel: string;   // the selection OnClick saw
    FUpSel: string;      // the selection OnMouseUp saw
    FActivated: string;  // the rows OnItemActivate was told about
    FDragStarted: Boolean;
    procedure DragStarted(Sender: TObject; var DragObject: TDragObject);
    procedure Changing(Sender: TObject; AIndex: Integer; AChange: TTyItemChange;
      var AAllowChange: Boolean);
    procedure Changed(Sender: TObject; AIndex: Integer; AChange: TTyItemChange);
    procedure SelectItem(Sender: TObject; AIndex: Integer; ASelected: Boolean);
    procedure Clicked(Sender: TObject);
    procedure MouseWentUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    procedure Activated(Sender: TObject; AIndex: Integer);
    procedure ListenToSelection;
    { The middle of the row that shows item AItem. }
    function RowPoint(AItem: Integer): TPoint;
    function EmptyPoint: TPoint;
    procedure Press(AItem: Integer; AShift: TShiftState = []);
    procedure MoveTo(const APoint: TPoint; AHeld: Boolean = True);
    procedure Release(AItem: Integer);
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure SelectRows(const ARows: array of Integer);
    { The selected items, as '0,1,2'. }
    function Sel: string;
    { Rows 0, 1 and 2 selected and the button down on row 1. }
    procedure PressInsideSelection;
    { Into a window, for the tests that send window messages. }
    procedure Host;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the press }
    procedure APressOnAnUnselectedRowSelectsOnlyItAtOnce;
    procedure APressOnTheOnlySelectedRowIsAsItWas;
    procedure APressOnASelectedRowKeepsTheSelection;
    procedure ThePressedRowBecomesTheFocusedOne;
    { the release }
    procedure ReleasedInPlaceThePressedRowIsTheOnlyOneSelected;
    procedure TheCollapseFiresItsEventsOnceAndOnTheRelease;
    procedure ARefusedCollapseLeavesTheSelection;
    procedure OnMouseUpSeesTheRowAlone;
    procedure ASecondReleaseDoesNothing;
    procedure OnlyTheLeftButtonComingUpIsTheClick;
    { what stays as it was }
    procedure ACtrlPressOnASelectedRowTakesItOutAtOnce;
    procedure AShiftPressSelectsTheRangeAtOnce;
    procedure APressOnEmptySpaceClearsAtOnceAndStartsAMarquee;
    procedure APressOnACheckBoxLeavesTheSelectionForGood;
    procedure APressOnTheHeaderLeavesTheSelectionForGood;
    procedure ADoubleClickOnASelectedRowActivatesItAlone;
    procedure ASingleSelectListIsAsItWas;
    { the press was a drag }
    procedure AMoveShortOfTheDragThresholdStillCollapses;
    procedure AMoveOfTheDragThresholdToTheRightKeepsTheSelection;
    procedure AMoveOfTheDragThresholdToTheLeftKeepsTheSelection;
    procedure AMoveOfTheDragThresholdDownKeepsTheSelection;
    procedure AMoveOfTheDragThresholdUpKeepsTheSelection;
    procedure AnLclDragThatStartsKeepsTheSelection;
    procedure AMoveWithNoButtonHeldKeepsTheSelection;
    { the selection changed by another route }
    procedure AnArrowKeyInBetweenWins;
    procedure AKeyThatChangesNothingStillCollapses;
    procedure SelectAllInBetweenWins;
    procedure ClearSelectionInBetweenWins;
    procedure ARowSelectedFromCodeInBetweenStays;
    procedure ItemIndexAssignedInBetweenWins;
    procedure ThePressedItemDeletedInBetweenSelectsNothingElse;
    procedure AnyRowDeletedInBetweenKeepsTheSelection;
    procedure TheItemsClearedInBetweenIsNoError;
    procedure ThePressedItemMovedFromUnderThePointerKeepsTheSelection;
    procedure ACaptionChangedInBetweenStillCollapses;
    procedure AnOwnerDataListToldItsRowsChangedKeepsTheSelection;
    { the press was cancelled }
    procedure EscapeKeepsTheSelectionAndStaysUnhandled;
    procedure APressOfAnotherButtonKeepsTheSelection;
    procedure TheCaptureLostKeepsTheSelection;
    procedure TheWheelKeepsTheSelection;
    procedure TheTiltWheelKeepsTheSelection;
    procedure AReleaseOnAnotherRowKeepsTheSelection;
    procedure AReleaseOnEmptySpaceKeepsTheSelection;
    procedure ADragLetGoOnEmptySpaceKeepsTheSelection;
    { through the window messages }
    procedure AClickSentAsMessagesCollapsesBeforeOnClick;
    procedure TheCaptureTakenAwayWhileTheButtonIsDownKeepsTheSelection;
  end;

  TTreePressKeepsTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FTree: TTyTreeView;
    FN: array[0..5] of PTyTreeNode;   // the six top-level nodes
    FChild: PTyTreeNode;              // node 0's child
    FLog: string;                     // the events, in the order they came
    FClickSel: string;                // the selection OnClick saw
    FMoved: string;                   // the nodes OnNodeMoved was told about
    FOverSrc: PTyTreeNode;            // OnNodeDragOver's last Src ...
    FOverAllowed: Boolean;            // ... and what Allowed came in as
    FOverVeto: Boolean;               // OnNodeDragOver refuses
    FUpSel: string;                   // the selection OnMouseUp saw
    FDragStarted: Boolean;
    FClearOnMove: Boolean;            // OnNodeMoved empties the tree
    procedure DragStarted(Sender: TObject; var DragObject: TDragObject);
    procedure MouseWentUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    procedure GetText(Sender: TTyCustomTreeView; Node: PTyTreeNode; var Text: string);
    procedure TreeChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure FocusChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure SelectionChanged(Sender: TObject);
    procedure NodeClicked(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure Clicked(Sender: TObject);
    procedure NodeMoved(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure DragOver(Sender: TTyCustomTreeView; Src, Target: PTyTreeNode;
      Mode: TTyTreeDropMode; var Allowed: Boolean);
    procedure Listen;
    procedure Layout;
    function NameOf(ANode: PTyTreeNode): string;
    { The middle of ANode's row, on its label. }
    function RowPoint(ANode: PTyTreeNode): TPoint;
    procedure Press(ANode: PTyTreeNode; AShift: TShiftState = []);
    procedure MoveTo(const APoint: TPoint; AHeld: Boolean = True);
    procedure Release(ANode: PTyTreeNode);
    procedure Click(ANode: PTyTreeNode; AShift: TShiftState = []);
    procedure Key(AKey: Word; AShift: TShiftState = []);
    { The selected nodes in view, as '0,1,2'. }
    function Sel: string;
    { The children of AParent in their order, as '0,1,2'. }
    function Order(AParent: PTyTreeNode): string;
    { Nodes 1, 2 and 3 selected and the button down on node 2. }
    procedure PressInsideSelection;
    { A drag of the pressed node to ATarget's upper third, middle or lower third. }
    procedure DragTo(ATarget: PTyTreeNode; AMode: TTyTreeDropMode);
    procedure DropOn(ATarget: PTyTreeNode; AMode: TTyTreeDropMode);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the press }
    procedure APressOnAnUnselectedNodeSelectsOnlyItAtOnce;
    procedure APressOnTheOnlySelectedNodeIsAsItWas;
    procedure APressOnASelectedNodeKeepsTheSelection;
    procedure ThePressedNodeBecomesTheFocusedOne;
    { the release }
    procedure ReleasedInPlaceThePressedNodeIsTheOnlyOneSelected;
    procedure TheCollapseFiresItsEventsOnceAndOnTheRelease;
    procedure OnMouseUpSeesTheNodeAlone;
    procedure ASecondReleaseDoesNothing;
    procedure OnlyTheLeftButtonComingUpIsTheClick;
    { what stays as it was }
    procedure ACtrlPressOnASelectedNodeTakesItOutAtOnce;
    procedure AShiftPressSelectsTheRangeAtOnce;
    procedure APressInTheIndentCollapsesAtOnce;
    procedure APressOnAnExpandButtonLeavesTheSelectionForGood;
    procedure ASingleSelectTreeIsAsItWas;
    { the press was a drag }
    procedure AMoveShortOfTheDragThresholdStillCollapses;
    procedure AMoveOfTheDragThresholdAcrossKeepsTheSelection;
    procedure AMoveOfTheDragThresholdBackKeepsTheSelection;
    procedure AMoveOfTheDragThresholdDownKeepsTheSelection;
    procedure AMoveOfTheDragThresholdUpKeepsTheSelection;
    procedure AnLclDragThatStartsKeepsTheSelection;
    procedure TheNodeDragThatStartsKeepsTheSelection;
    procedure AMoveWithNoButtonHeldKeepsTheSelection;
    { the selection changed by another route }
    procedure AnArrowKeyInBetweenWins;
    procedure AKeyThatChangesNothingStillCollapses;
    procedure SelectAllInBetweenStays;
    procedure ClearSelectionInBetweenWins;
    procedure ANodeSelectedFromCodeInBetweenStays;
    procedure AChildNodeUnselectedInBetweenStaysUnselected;
    procedure ASelectedNodeDeletedInBetweenKeepsTheRest;
    procedure ThePressedNodeDeletedInBetweenIsNoError;
    procedure TheTreeClearedInBetweenIsNoError;
    procedure MultiSelectTurnedOffInBetweenWins;
    { the press was cancelled }
    procedure EscapeKeepsTheSelectionAndStaysUnhandled;
    procedure APressOfAnotherButtonKeepsTheSelection;
    procedure TheCaptureLostKeepsTheSelection;
    procedure TheWheelKeepsTheSelection;
    procedure AReleaseOnAnotherNodeKeepsTheSelection;
    { the tree's node drag carries the selection }
    procedure ADragOfASelectedNodeMovesEverySelectedNodeBelowTheTarget;
    procedure ADragOfASelectedNodeMovesEverySelectedNodeAboveTheTarget;
    procedure ADragOfASelectedNodeMovesEverySelectedNodeIntoTheTarget;
    procedure ASelectedNodeAlreadyInPlaceStaysAndIsNotReported;
    procedure ADropWhereTheSelectionAlreadySitsIsRefused;
    procedure ASelectedChildTravelsInsideItsSelectedParent;
    procedure ADropOnAnotherDraggedNodeIsRefused;
    procedure ADropInsideADraggedNodeIsRefused;
    procedure ADropTheHostRefusedMovesNothing;
    procedure ADropWithNoTargetOrNoDraggedNodeMovesNothing;
    procedure ADragOfAnUnselectedNodeMovesItAlone;
    procedure TheDragOverEventNamesThePressedNode;
    procedure ATreeEmptiedFromOnNodeMovedIsNoError;
    { through the window messages }
    procedure AClickSentAsMessagesCollapsesBeforeOnClick;
    procedure TheCaptureTakenAwayWhileTheButtonIsDownKeepsTheSelection;
  end;

implementation

type
  { The protected mouse and key handlers. }
  TLvAcc = class(TTyListView);

  TTreeAcc = class(TTyTreeView)
  public
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

const
  TREE_CSS =
    'TyTreeView { background: #FFFFFF; border-width: 0px; padding: 0px; } ' +
    'TyTreeNode { background: none; color: #000000; } ' +
    'TyTreeNode:selected { background: #3B82F6; color: #FFFFFF; } ';

{ The lParam a widgetset packs a pointer position into. }
function MousePos(const APoint: TPoint): PtrInt;
begin
  Result := PtrInt((APoint.Y shl 16) or (APoint.X and $FFFF));
end;

procedure TTreeAcc.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

{ ===========================================================================
  TTyListView
  =========================================================================== }

procedure TListPressKeepsTest.SetUp;
var
  c: TTyColumn;
  i: Integer;
begin
  FLog := '';
  FVeto := False;
  FClickSel := '';
  FUpSel := '';
  FActivated := '';
  FDragStarted := False;
  FLV := TTyListView.Create(nil);
  FLV.Font.PixelsPerInch := 96;
  FLV.SetBounds(0, 0, 400, 300);
  FLV.ViewStyle := lvsReport;
  c := FLV.Header.Columns.Add as TTyColumn;
  c.Text := 'name';
  c.Width := 300;
  FLV.Header.Options := FLV.Header.Options + [hoVisible];
  FLV.Header.MainColumn := 0;
  FLV.MultiSelect := True;
  for i := 0 to 5 do
    FLV.Items.Add.Caption := 'item' + IntToStr(i);
  FLV.ItemsChanged;
end;

procedure TListPressKeepsTest.TearDown;
begin
  FreeAndNil(FLV);
  FreeAndNil(FForm);
end;

procedure TListPressKeepsTest.Host;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 420, 320);
  FForm.Show;
  FLV.Parent := FForm;
  FLV.SetBounds(0, 0, 400, 300);
  FLV.HandleNeeded;
end;

procedure TListPressKeepsTest.Changing(Sender: TObject; AIndex: Integer;
  AChange: TTyItemChange; var AAllowChange: Boolean);
begin
  FLog := FLog + 'changing(' + IntToStr(AIndex) + ') ';
  if FVeto then AAllowChange := False;
end;

procedure TListPressKeepsTest.Changed(Sender: TObject; AIndex: Integer;
  AChange: TTyItemChange);
begin
  FLog := FLog + 'change(' + IntToStr(AIndex) + ') ';
end;

procedure TListPressKeepsTest.SelectItem(Sender: TObject; AIndex: Integer;
  ASelected: Boolean);
begin
  if ASelected then
    FLog := FLog + 'in(' + IntToStr(AIndex) + ') '
  else
    FLog := FLog + 'out(' + IntToStr(AIndex) + ') ';
end;

procedure TListPressKeepsTest.Clicked(Sender: TObject);
begin
  FClickSel := Sel;
end;

procedure TListPressKeepsTest.DragStarted(Sender: TObject; var DragObject: TDragObject);
begin
  FDragStarted := True;
end;

procedure TListPressKeepsTest.MouseWentUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  FUpSel := Sel;
end;

procedure TListPressKeepsTest.Activated(Sender: TObject; AIndex: Integer);
begin
  FActivated := FActivated + IntToStr(AIndex) + ' ';
end;

procedure TListPressKeepsTest.ListenToSelection;
begin
  FLV.OnChanging := @Changing;
  FLV.OnChange := @Changed;
  FLV.OnSelectItem := @SelectItem;
  FLog := '';
end;

function TListPressKeepsTest.RowPoint(AItem: Integer): TPoint;
var
  y, first, last: Integer;
begin
  first := -1;
  last := -1;
  for y := 0 to FLV.Height - 1 do
    if FLV.GetItemAt(100, y) = AItem then
    begin
      if first < 0 then first := y;
      last := y;
    end;
  AssertTrue('setup: item ' + IntToStr(AItem) + ' has a row in view', first >= 0);
  AssertTrue('setup: a row is tall enough to move the drag threshold inside it',
    last - first >= 2 * Mouse.DragThreshold + 1);
  Result := Point(100, (first + last) div 2);
end;

function TListPressKeepsTest.EmptyPoint: TPoint;
begin
  Result := Point(100, FLV.Height - 20);
  AssertEquals('setup: no row at the bottom of the list', -1,
    FLV.GetItemAt(Result.X, Result.Y));
  AssertTrue('setup: and it is not the header', FLV.GetHitPart(Result.X, Result.Y) = lhpNowhere);
end;

procedure TListPressKeepsTest.Press(AItem: Integer; AShift: TShiftState);
var
  p: TPoint;
begin
  p := RowPoint(AItem);
  TLvAcc(FLV).MouseDown(mbLeft, [ssLeft] + AShift, p.X, p.Y);
end;

procedure TListPressKeepsTest.MoveTo(const APoint: TPoint; AHeld: Boolean);
begin
  if AHeld then
    TLvAcc(FLV).MouseMove([ssLeft], APoint.X, APoint.Y)
  else
    TLvAcc(FLV).MouseMove([], APoint.X, APoint.Y);
end;

procedure TListPressKeepsTest.Release(AItem: Integer);
var
  p: TPoint;
begin
  p := RowPoint(AItem);
  TLvAcc(FLV).MouseUp(mbLeft, [], p.X, p.Y);
end;

procedure TListPressKeepsTest.Key(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  TLvAcc(FLV).KeyDown(k, AShift);
end;

procedure TListPressKeepsTest.SelectRows(const ARows: array of Integer);
var
  i: Integer;
begin
  FLV.ClearSelection;
  for i := 0 to High(ARows) do
    FLV.Selected[ARows[i]] := True;
end;

function TListPressKeepsTest.Sel: string;
var
  i: Integer;
begin
  Result := '';
  i := -1;
  while FLV.GetNextSelected(i) do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + IntToStr(i);
  end;
end;

procedure TListPressKeepsTest.PressInsideSelection;
begin
  SelectRows([0, 1, 2]);
  Press(1);
  AssertEquals('setup: the press kept the three rows', '0,1,2', Sel);
end;

{ --- the press ------------------------------------------------------------- }

procedure TListPressKeepsTest.APressOnAnUnselectedRowSelectsOnlyItAtOnce;
begin
  SelectRows([0, 1, 2]);
  Press(4);
  AssertEquals('a press outside the selection selects that row alone, before the release',
    '4', Sel);
  AssertEquals('and focuses it', 4, FLV.ItemIndex);
  Release(4);
  AssertEquals('the release adds nothing', '4', Sel);
end;

procedure TListPressKeepsTest.APressOnTheOnlySelectedRowIsAsItWas;
begin
  FLV.ItemIndex := 3;
  ListenToSelection;
  Press(3);
  AssertEquals('the one selected row stays selected', '3', Sel);
  AssertEquals('and the press asks and tells as it always did', 'changing(3) change(3) ', FLog);
  FLog := '';
  Release(3);
  AssertEquals('nothing was put off to the release', '', FLog);
  AssertEquals('3', Sel);
end;

procedure TListPressKeepsTest.APressOnASelectedRowKeepsTheSelection;
begin
  SelectRows([0, 1, 2]);
  Press(1);
  AssertEquals('with the button down on a selected row, every selected row is still selected',
    '0,1,2', Sel);
  AssertEquals(3, FLV.SelCount);
end;

procedure TListPressKeepsTest.ThePressedRowBecomesTheFocusedOne;
begin
  SelectRows([0, 1, 2]);
  FLV.Selected[4] := True;
  AssertEquals('setup: rows selected from code leave no focused row', -1, FLV.ItemIndex);
  Press(2);
  AssertEquals('the pressed row is the focused one', 2, FLV.ItemIndex);
  AssertEquals('and the selection is what it was', '0,1,2,4', Sel);
end;

{ --- the release ----------------------------------------------------------- }

procedure TListPressKeepsTest.ReleasedInPlaceThePressedRowIsTheOnlyOneSelected;
begin
  PressInsideSelection;
  Release(1);
  AssertEquals('released where it was pressed, the row is the only one selected', '1', Sel);
  AssertEquals(1, FLV.ItemIndex);
end;

procedure TListPressKeepsTest.TheCollapseFiresItsEventsOnceAndOnTheRelease;
begin
  SelectRows([0, 1, 2]);
  ListenToSelection;
  Press(1);
  AssertEquals('the press changes no selection, so it asks nothing and tells nothing', '', FLog);
  Release(1);
  AssertEquals('the release asks, changes, and reports each row that left the selection',
    'changing(1) change(1) out(0) out(2) ', FLog);
end;

procedure TListPressKeepsTest.ARefusedCollapseLeavesTheSelection;
begin
  SelectRows([0, 1, 2]);
  Press(1);
  ListenToSelection;
  FVeto := True;
  Release(1);
  AssertEquals('OnChanging was asked once', 'changing(1) ', FLog);
  AssertEquals('and its no leaves the three rows selected', '0,1,2', Sel);
  FVeto := False;
  Release(1);
  AssertEquals('a release that follows is not asked again', 'changing(1) ', FLog);
end;

procedure TListPressKeepsTest.OnMouseUpSeesTheRowAlone;
begin
  PressInsideSelection;
  TLvAcc(FLV).OnMouseUp := @MouseWentUp;
  Release(1);
  AssertEquals('OnMouseUp sees the row alone, as it did when the press collapsed', '1', FUpSel);
end;

procedure TListPressKeepsTest.ASecondReleaseDoesNothing;
begin
  PressInsideSelection;
  Release(0);
  AssertEquals('setup: released on another row, the three rows stay', '0,1,2', Sel);
  Release(1);
  AssertEquals('a release with no press before it changes nothing', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.OnlyTheLeftButtonComingUpIsTheClick;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  TLvAcc(FLV).MouseUp(mbRight, [ssLeft], p.X, p.Y);
  AssertEquals('another button coming up on the row is not the click', '0,1,2', Sel);
  Release(1);
  AssertEquals('the left one is', '1', Sel);
end;

{ --- what stays as it was -------------------------------------------------- }

procedure TListPressKeepsTest.ACtrlPressOnASelectedRowTakesItOutAtOnce;
begin
  SelectRows([0, 1, 2]);
  Press(1, [ssCtrl]);
  AssertEquals('Ctrl takes the row out on the press', '0,2', Sel);
  Release(1);
  AssertEquals('and the release leaves that alone', '0,2', Sel);
end;

procedure TListPressKeepsTest.AShiftPressSelectsTheRangeAtOnce;
begin
  Press(1);
  Release(1);
  FLV.Selected[4] := True;
  Press(3, [ssShift]);
  AssertEquals('Shift selects from the anchor to the row on the press', '1,2,3', Sel);
  Release(3);
  AssertEquals('and the release leaves that alone', '1,2,3', Sel);
end;

procedure TListPressKeepsTest.APressOnEmptySpaceClearsAtOnceAndStartsAMarquee;
var
  p, q: TPoint;
begin
  SelectRows([0, 1, 2]);
  p := EmptyPoint;
  TLvAcc(FLV).MouseDown(mbLeft, [ssLeft], p.X, p.Y);
  AssertEquals('a press on empty space clears the selection on the press', '', Sel);
  q := RowPoint(4);
  MoveTo(q);
  AssertTrue('and the drag that follows is a marquee: it reaches row 4', FLV.Selected[4]);
  AssertTrue('and row 5 on the way', FLV.Selected[5]);
  TLvAcc(FLV).MouseUp(mbLeft, [], q.X, q.Y);
  AssertTrue('the release keeps what the marquee selected', FLV.Selected[4] and FLV.Selected[5]);
end;

procedure TListPressKeepsTest.APressOnACheckBoxLeavesTheSelectionForGood;
var
  p: TPoint;
  x: Integer;
begin
  FLV.Checkboxes := True;
  SelectRows([0, 1, 2]);
  p := RowPoint(1);
  x := 0;
  while (x < 60) and (FLV.GetHitPart(x, p.Y) <> lhpCheck) do Inc(x);
  AssertTrue('setup: row 1 has a check box', FLV.GetHitPart(x, p.Y) = lhpCheck);
  TLvAcc(FLV).MouseDown(mbLeft, [ssLeft], x + 1, p.Y);
  AssertTrue('the press checks the row', FLV.Checked[1]);
  AssertEquals('and leaves the selection', '0,1,2', Sel);
  TLvAcc(FLV).MouseUp(mbLeft, [], x + 1, p.Y);
  AssertEquals('the release leaves it too: a check box is not a click on the row',
    '0,1,2', Sel);
end;

procedure TListPressKeepsTest.APressOnTheHeaderLeavesTheSelectionForGood;
begin
  SelectRows([0, 1, 2]);
  AssertTrue('setup: the top of the list is the header', FLV.GetHitPart(100, 3) = lhpHeader);
  TLvAcc(FLV).MouseDown(mbLeft, [ssLeft], 100, 3);
  TLvAcc(FLV).MouseUp(mbLeft, [], 100, 3);
  AssertEquals('a click on the header selects nothing and unselects nothing', 3, FLV.SelCount);
end;

procedure TListPressKeepsTest.ADoubleClickOnASelectedRowActivatesItAlone;
var
  p: TPoint;
begin
  FLV.OnItemActivate := @Activated;
  SelectRows([0, 1, 2]);
  p := RowPoint(1);
  { What LCL sends for a double click: down, up, DblClick and a down that says ssDouble, up. }
  TLvAcc(FLV).MouseDown(mbLeft, [ssLeft], p.X, p.Y);
  TLvAcc(FLV).MouseUp(mbLeft, [], p.X, p.Y);
  TLvAcc(FLV).DblClick;
  TLvAcc(FLV).MouseDown(mbLeft, [ssLeft, ssDouble], p.X, p.Y);
  TLvAcc(FLV).MouseUp(mbLeft, [], p.X, p.Y);
  AssertEquals('the double-clicked row is activated, once', '1 ', FActivated);
  AssertEquals('and is the only one selected', '1', Sel);
end;

procedure TListPressKeepsTest.ASingleSelectListIsAsItWas;
begin
  FLV.MultiSelect := False;
  FLV.ItemIndex := 2;
  ListenToSelection;
  Press(2);
  AssertEquals('a single-select list asks and tells on the press, as it did',
    'changing(2) change(2) ', FLog);
  FLog := '';
  Release(2);
  AssertEquals('and has nothing left for the release', '', FLog);
  Press(4);
  AssertEquals('a press on another row selects it on the press', 4, FLV.ItemIndex);
  AssertEquals('changing(4) change(4) out(2) in(4) ', FLog);
  FLog := '';
  Release(4);
  AssertEquals('', FLog);
end;

{ --- the press was a drag -------------------------------------------------- }

procedure TListPressKeepsTest.AMoveShortOfTheDragThresholdStillCollapses;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  MoveTo(Point(p.X + Mouse.DragThreshold - 1, p.Y + Mouse.DragThreshold - 1));
  MoveTo(Point(p.X - Mouse.DragThreshold + 1, p.Y - Mouse.DragThreshold + 1));
  AssertEquals('a hand that trembles inside the drag threshold moves no selection', '0,1,2', Sel);
  TLvAcc(FLV).MouseUp(mbLeft, [], p.X - Mouse.DragThreshold + 1, p.Y - Mouse.DragThreshold + 1);
  AssertEquals('and its release is still a click on the row', '1', Sel);
end;

procedure TListPressKeepsTest.AMoveOfTheDragThresholdToTheRightKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  MoveTo(Point(p.X + Mouse.DragThreshold, p.Y));
  AssertEquals('a host that starts its drag here finds the three rows', '0,1,2', Sel);
  MoveTo(p);
  Release(1);
  AssertEquals('the press was a drag: back on the row, the release collapses nothing',
    '0,1,2', Sel);
end;

procedure TListPressKeepsTest.AMoveOfTheDragThresholdToTheLeftKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  MoveTo(Point(p.X - Mouse.DragThreshold, p.Y));
  Release(1);
  AssertEquals('a drag to the left is a drag', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.AMoveOfTheDragThresholdDownKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  MoveTo(Point(p.X, p.Y + Mouse.DragThreshold));
  Release(1);
  AssertEquals('a drag down is a drag', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.AMoveOfTheDragThresholdUpKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  MoveTo(Point(p.X, p.Y - Mouse.DragThreshold));
  Release(1);
  AssertEquals('a drag up is a drag', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.AnLclDragThatStartsKeepsTheSelection;
var
  obj: TDragObject;
begin
  PressInsideSelection;
  TLvAcc(FLV).OnStartDrag := @DragStarted;
  obj := nil;
  TLvAcc(FLV).DoStartDrag(obj);   // what BeginDrag calls
  AssertTrue('OnStartDrag is told as before', FDragStarted);
  Release(1);
  AssertEquals('an LCL drag started from the press: the release collapses nothing',
    '0,1,2', Sel);
end;

procedure TListPressKeepsTest.AMoveWithNoButtonHeldKeepsTheSelection;
begin
  PressInsideSelection;
  MoveTo(RowPoint(1), False);   // the button-up went to another window
  Release(1);
  AssertEquals('a move with no button held ended the press', '0,1,2', Sel);
end;

{ --- the selection changed by another route -------------------------------- }

procedure TListPressKeepsTest.AnArrowKeyInBetweenWins;
begin
  PressInsideSelection;
  Key(VK_DOWN);
  AssertEquals('setup: Down selects the row after the pressed one', '2', Sel);
  Release(1);
  AssertEquals('the release does not undo what the key did', '2', Sel);
end;

procedure TListPressKeepsTest.AKeyThatChangesNothingStillCollapses;
begin
  PressInsideSelection;
  Key(VK_SHIFT, [ssShift]);
  Release(1);
  AssertEquals('a key that selects nothing leaves the click a click', '1', Sel);
end;

procedure TListPressKeepsTest.SelectAllInBetweenWins;
begin
  PressInsideSelection;
  FLV.SelectAll;
  Release(1);
  AssertEquals('the release does not undo SelectAll', '0,1,2,3,4,5', Sel);
end;

procedure TListPressKeepsTest.ClearSelectionInBetweenWins;
begin
  PressInsideSelection;
  FLV.ClearSelection;
  Release(1);
  AssertEquals('the release does not select what ClearSelection unselected', '', Sel);
end;

procedure TListPressKeepsTest.ARowSelectedFromCodeInBetweenStays;
begin
  PressInsideSelection;
  FLV.Selected[4] := True;
  Release(1);
  AssertEquals('the release keeps the row the code added', '0,1,2,4', Sel);
end;

procedure TListPressKeepsTest.ItemIndexAssignedInBetweenWins;
begin
  PressInsideSelection;
  FLV.ItemIndex := 4;
  AssertEquals('setup: ItemIndex selects its row alone', '4', Sel);
  Release(1);
  AssertEquals('the release does not undo it', '4', Sel);
end;

procedure TListPressKeepsTest.ThePressedItemDeletedInBetweenSelectsNothingElse;
begin
  PressInsideSelection;
  FLV.Items.Delete(1);
  AssertEquals('setup: the two other items are selected, in rows 0 and 1', '0,1', Sel);
  Release(1);
  AssertEquals('the row that took the deleted item''s place is not clicked', '0,1', Sel);
end;

procedure TListPressKeepsTest.AnyRowDeletedInBetweenKeepsTheSelection;
begin
  PressInsideSelection;
  FLV.Items.Delete(5);
  Release(1);
  AssertEquals('rows came or went while the button was down: the release collapses nothing',
    '0,1,2', Sel);
end;

procedure TListPressKeepsTest.TheItemsClearedInBetweenIsNoError;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  FLV.Items.Clear;
  TLvAcc(FLV).MouseUp(mbLeft, [], p.X, p.Y);
  AssertEquals('an emptied list has nothing selected after the release', 0, FLV.SelCount);
  AssertEquals(-1, FLV.ItemIndex);
end;

procedure TListPressKeepsTest.ThePressedItemMovedFromUnderThePointerKeepsTheSelection;
begin
  SelectRows([0, 1]);
  Press(1);
  FLV.Items[1].Index := 0;   // the pressed item is in row 0 now, the other selected one in row 1
  AssertEquals('setup: the same two items are selected', '0,1', Sel);
  AssertEquals('setup: the pressed item went to row 0', 'item1', FLV.Items[0].Caption);
  Release(1);
  AssertEquals('the item under the pointer is not the one that was pressed', '0,1', Sel);
end;

procedure TListPressKeepsTest.ACaptionChangedInBetweenStillCollapses;
begin
  PressInsideSelection;
  FLV.Items[4].Caption := 'renamed';   // a list that shows progress does this all the time
  Release(1);
  AssertEquals('a text that changed moved no row: the release is still a click', '1', Sel);
end;

procedure TListPressKeepsTest.AnOwnerDataListToldItsRowsChangedKeepsTheSelection;
begin
  FLV.Items.Clear;
  FLV.OwnerData := True;
  FLV.ItemCount := 6;
  PressInsideSelection;
  FLV.ItemsChanged;   // the app's store changed; nothing says which row is which now
  Release(1);
  AssertEquals('the rows are the app''s and they changed: the release collapses nothing',
    '0,1,2', Sel);
end;

{ --- the press was cancelled ----------------------------------------------- }

procedure TListPressKeepsTest.EscapeKeepsTheSelectionAndStaysUnhandled;
var
  k: Word;
begin
  PressInsideSelection;
  k := VK_ESCAPE;
  TLvAcc(FLV).KeyDown(k, []);
  AssertEquals('Escape is left for the form, as it was', VK_ESCAPE, k);
  Release(1);
  AssertEquals('Escape cancelled the press', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.APressOfAnotherButtonKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  TLvAcc(FLV).MouseDown(mbRight, [ssLeft, ssRight], p.X, p.Y);
  AssertEquals('setup: a right press on a selected row keeps the selection', '0,1,2', Sel);
  Release(1);
  AssertEquals('the right button cancelled the left press', '0,1,2', Sel);
  Press(1);
  TLvAcc(FLV).MouseDown(mbMiddle, [ssLeft, ssMiddle], p.X, p.Y);
  Release(1);
  AssertEquals('and so does the middle one', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.TheCaptureLostKeepsTheSelection;
begin
  PressInsideSelection;
  TLvAcc(FLV).CaptureChanged;   // what LCL calls when the capture goes
  Release(1);
  AssertEquals('the capture went while the button was down: nothing collapses', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.TheWheelKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  TLvAcc(FLV).DoMouseWheel([ssLeft], -120, p);
  AssertEquals('setup: six rows do not scroll, the row is still under the pointer', 1,
    FLV.GetItemAt(p.X, p.Y));
  Release(1);
  AssertEquals('the wheel cancelled the press', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.TheTiltWheelKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(1);
  TLvAcc(FLV).DoMouseWheelHorz([ssLeft], 120, p);
  Release(1);
  AssertEquals('the tilt wheel cancelled the press', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.AReleaseOnAnotherRowKeepsTheSelection;
begin
  PressInsideSelection;
  Release(2);
  AssertEquals('released on another selected row, nothing collapses', '0,1,2', Sel);
  Press(1);
  Release(4);
  AssertEquals('nor on an unselected one', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.AReleaseOnEmptySpaceKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := EmptyPoint;
  TLvAcc(FLV).MouseUp(mbLeft, [], p.X, p.Y);
  AssertEquals('released off the rows, nothing collapses', '0,1,2', Sel);
end;

procedure TListPressKeepsTest.ADragLetGoOnEmptySpaceKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := EmptyPoint;
  MoveTo(p);
  TLvAcc(FLV).MouseUp(mbLeft, [], p.X, p.Y);
  AssertEquals('a drag let go off the rows unselects nothing', '0,1,2', Sel);
end;

{ --- through the window messages ------------------------------------------- }

procedure TListPressKeepsTest.AClickSentAsMessagesCollapsesBeforeOnClick;
var
  p: TPoint;
begin
  Host;
  TLvAcc(FLV).OnClick := @Clicked;
  SelectRows([0, 1, 2]);
  p := RowPoint(1);
  FLV.Perform(LM_LBUTTONDOWN, MK_LBUTTON, MousePos(p));
  AssertEquals('the button down, the three rows are selected', '0,1,2', Sel);
  FLV.Perform(LM_LBUTTONUP, 0, MousePos(p));
  AssertEquals('the button up, the row alone: the capture LCL lets go of on the way does not cancel the click',
    '1', Sel);
  AssertEquals('OnClick comes before MouseUp, and sees the row alone as it did when the press collapsed',
    '1', FClickSel);
end;

procedure TListPressKeepsTest.TheCaptureTakenAwayWhileTheButtonIsDownKeepsTheSelection;
var
  p: TPoint;
begin
  Host;
  SelectRows([0, 1, 2]);
  p := RowPoint(1);
  FLV.Perform(LM_LBUTTONDOWN, MK_LBUTTON, MousePos(p));
  AssertTrue('setup: the list has the capture', GetCaptureControl = FLV);
  SetCaptureControl(nil);   // another window, a modal dialog, a drag session of the system's
  FLV.Perform(LM_LBUTTONUP, 0, MousePos(p));
  AssertEquals('a button-up that comes after the capture went collapses nothing', '0,1,2', Sel);
end;

{ ===========================================================================
  TTyTreeView
  =========================================================================== }

procedure TTreePressKeepsTest.SetUp;
var
  i: Integer;
begin
  FLog := '';
  FClickSel := '';
  FMoved := '';
  FOverSrc := nil;
  FOverAllowed := False;
  FOverVeto := False;
  FUpSel := '';
  FDragStarted := False;
  FClearOnMove := False;
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(TREE_CSS);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 320, 220);
  FTree := TTyTreeView.Create(FForm);
  FTree.Parent := FForm;
  FTree.Controller := FCtl;
  FTree.Font.PixelsPerInch := 96;
  FTree.DefaultNodeHeight := 22;
  FTree.Indent := 16;
  FTree.ShowButtons := True;
  FTree.ShowTreeLines := False;
  FTree.ShowRoot := True;
  FTree.SetBounds(0, 0, 300, 200);
  FTree.OnGetText := @GetText;
  FTree.RootNodeCount := 6;
  FN[0] := FTree.RootNode^.FirstChild;
  for i := 1 to 5 do
    FN[i] := FN[i - 1]^.NextSibling;
  FTree.InitNode(FN[0]);
  FChild := FTree.AddChild(FN[0]);   // node 0 has a child, and is collapsed
  FTree.Options := [toMultiSelect];
  Layout;
end;

procedure TTreePressKeepsTest.TearDown;
begin
  FreeAndNil(FForm);   // and the tree with it
  FTree := nil;
  FreeAndNil(FCtl);
end;

procedure TTreePressKeepsTest.GetText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  var Text: string);
begin
  Text := 'node';
end;

procedure TTreePressKeepsTest.TreeChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
begin
  FLog := FLog + 'change ';
end;

procedure TTreePressKeepsTest.FocusChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
begin
  FLog := FLog + 'focus(' + NameOf(Node) + ') ';
end;

procedure TTreePressKeepsTest.SelectionChanged(Sender: TObject);
begin
  FLog := FLog + 'selection(' + Sel + ') ';
end;

procedure TTreePressKeepsTest.NodeClicked(Sender: TTyCustomTreeView; Node: PTyTreeNode);
begin
  FLog := FLog + 'click(' + NameOf(Node) + ') ';
end;

procedure TTreePressKeepsTest.Clicked(Sender: TObject);
begin
  FClickSel := Sel;
end;

procedure TTreePressKeepsTest.DragStarted(Sender: TObject; var DragObject: TDragObject);
begin
  FDragStarted := True;
end;

procedure TTreePressKeepsTest.MouseWentUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  FUpSel := Sel;
end;

procedure TTreePressKeepsTest.NodeMoved(Sender: TTyCustomTreeView; Node: PTyTreeNode);
begin
  FMoved := FMoved + NameOf(Node) + ' ';
  if FClearOnMove then FTree.Clear;
end;

procedure TTreePressKeepsTest.DragOver(Sender: TTyCustomTreeView; Src, Target: PTyTreeNode;
  Mode: TTyTreeDropMode; var Allowed: Boolean);
begin
  FOverSrc := Src;
  FOverAllowed := Allowed;
  if FOverVeto then Allowed := False;
end;

procedure TTreePressKeepsTest.Listen;
begin
  FTree.OnChange := @TreeChanged;
  FTree.OnFocusChanged := @FocusChanged;
  FTree.OnSelectionChanged := @SelectionChanged;
  FTree.OnNodeClick := @NodeClicked;
  FLog := '';
end;

procedure TTreePressKeepsTest.Layout;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.SetSize(300, 200);
    TTreeAcc(FTree).RenderTo(bmp.Canvas, Rect(0, 0, 300, 200), 96);
  finally
    bmp.Free;
  end;
end;

function TTreePressKeepsTest.NameOf(ANode: PTyTreeNode): string;
var
  i: Integer;
begin
  if ANode = nil then Exit('nil');
  if ANode = FChild then Exit('c');
  for i := 0 to 5 do
    if ANode = FN[i] then Exit(IntToStr(i));
  Result := '?';
end;

function TTreePressKeepsTest.RowPoint(ANode: PTyTreeNode): TPoint;
var
  y, first, last: Integer;
  part: TTyTreeHitPart;
begin
  first := -1;
  last := -1;
  for y := 0 to FTree.Height - 1 do
    if (FTree.GetNodeAtPoint(120, y, part) = ANode) and (part = hpLabel) then
    begin
      if first < 0 then first := y;
      last := y;
    end;
  AssertTrue('setup: node ' + NameOf(ANode) + ' has a row in view', first >= 0);
  AssertTrue('setup: a row is tall enough to move the drag threshold inside it',
    last - first >= 2 * Mouse.DragThreshold + 1);
  Result := Point(120, (first + last) div 2);
end;

procedure TTreePressKeepsTest.Press(ANode: PTyTreeNode; AShift: TShiftState);
var
  p: TPoint;
begin
  p := RowPoint(ANode);
  TTreeAcc(FTree).MouseDown(mbLeft, [ssLeft] + AShift, p.X, p.Y);
end;

procedure TTreePressKeepsTest.MoveTo(const APoint: TPoint; AHeld: Boolean);
begin
  if AHeld then
    TTreeAcc(FTree).MouseMove([ssLeft], APoint.X, APoint.Y)
  else
    TTreeAcc(FTree).MouseMove([], APoint.X, APoint.Y);
end;

procedure TTreePressKeepsTest.Release(ANode: PTyTreeNode);
var
  p: TPoint;
begin
  p := RowPoint(ANode);
  TTreeAcc(FTree).MouseUp(mbLeft, [], p.X, p.Y);
end;

procedure TTreePressKeepsTest.Click(ANode: PTyTreeNode; AShift: TShiftState);
begin
  Press(ANode, AShift);
  Release(ANode);
end;

procedure TTreePressKeepsTest.Key(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  TTreeAcc(FTree).KeyDown(k, AShift);
end;

function TTreePressKeepsTest.Sel: string;
var
  n: PTyTreeNode;
begin
  Result := '';
  n := FTree.GetFirstSelected;
  while n <> nil do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + NameOf(n);
    n := FTree.GetNextSelected(n);
  end;
end;

function TTreePressKeepsTest.Order(AParent: PTyTreeNode): string;
var
  n: PTyTreeNode;
begin
  Result := '';
  n := AParent^.FirstChild;
  while n <> nil do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + NameOf(n);
    n := n^.NextSibling;
  end;
end;

procedure TTreePressKeepsTest.PressInsideSelection;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  AssertEquals('setup: three nodes are selected', '1,2,3', Sel);
  Press(FN[2]);
  AssertEquals('setup: the press kept the three nodes', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.DragTo(ATarget: PTyTreeNode; AMode: TTyTreeDropMode);
var
  p, q: TPoint;
begin
  q := RowPoint(ATarget);
  case AMode of
    dmAbove: Dec(q.Y, 9);
    dmBelow: Inc(q.Y, 9);
  end;
  p := Point(q.X + 40, q.Y);
  MoveTo(p);   // far from the press: the drag starts
  MoveTo(q);
  AssertTrue('setup: the node drag is on', FTree.IsDraggingNode);
end;

procedure TTreePressKeepsTest.DropOn(ATarget: PTyTreeNode; AMode: TTyTreeDropMode);
var
  q: TPoint;
begin
  DragTo(ATarget, AMode);
  AssertSame('setup: the drop target', ATarget, FTree.DropTargetNode);
  AssertEquals('setup: the drop mode', Ord(AMode), Ord(FTree.DropMode));
  q := RowPoint(ATarget);
  case AMode of
    dmAbove: Dec(q.Y, 9);
    dmBelow: Inc(q.Y, 9);
  end;
  TTreeAcc(FTree).MouseUp(mbLeft, [], q.X, q.Y);
end;

{ --- the press ------------------------------------------------------------- }

procedure TTreePressKeepsTest.APressOnAnUnselectedNodeSelectsOnlyItAtOnce;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Press(FN[4]);
  AssertEquals('a press outside the selection selects that node alone, before the release',
    '4', Sel);
  AssertSame('and focuses it', FN[4], FTree.FocusedNode);
  Release(FN[4]);
  AssertEquals('the release adds nothing', '4', Sel);
end;

procedure TTreePressKeepsTest.APressOnTheOnlySelectedNodeIsAsItWas;
begin
  Click(FN[3]);
  Listen;
  Press(FN[3]);
  AssertEquals('the one selected node stays selected', '3', Sel);
  AssertEquals('and the press tells what it always told',
    'change selection(3) click(3) ', FLog);
  FLog := '';
  Release(FN[3]);
  AssertEquals('nothing was put off to the release', '', FLog);
end;

procedure TTreePressKeepsTest.APressOnASelectedNodeKeepsTheSelection;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  Press(FN[2]);
  AssertEquals('with the button down on a selected node, every selected node is still selected',
    '1,2,3', Sel);
  AssertEquals(3, FTree.SelectedCount);
end;

procedure TTreePressKeepsTest.ThePressedNodeBecomesTheFocusedOne;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  AssertSame('setup: the last node clicked has the focus', FN[3], FTree.FocusedNode);
  Listen;
  Press(FN[1]);
  AssertSame('the pressed node is the focused one', FN[1], FTree.FocusedNode);
  AssertEquals('the focus is all that moved, and the node click is told as before',
    'focus(1) click(1) ', FLog);
  AssertEquals('1,2,3', Sel);
end;

{ --- the release ----------------------------------------------------------- }

procedure TTreePressKeepsTest.ReleasedInPlaceThePressedNodeIsTheOnlyOneSelected;
begin
  PressInsideSelection;
  Release(FN[2]);
  AssertEquals('released where it was pressed, the node is the only one selected', '2', Sel);
  AssertEquals(1, FTree.SelectedCount);
  Click(FN[4], [ssShift]);
  AssertEquals('and it is where a Shift click ranges from', '2,3,4', Sel);
end;

procedure TTreePressKeepsTest.TheCollapseFiresItsEventsOnceAndOnTheRelease;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  Press(FN[2]);
  Listen;
  Release(FN[2]);
  AssertEquals('the release tells that the selection changed, once, when it is the node alone',
    'change selection(2) ', FLog);
end;

procedure TTreePressKeepsTest.OnMouseUpSeesTheNodeAlone;
begin
  PressInsideSelection;
  TTreeAcc(FTree).OnMouseUp := @MouseWentUp;
  Release(FN[2]);
  AssertEquals('OnMouseUp sees the node alone, as it did when the press collapsed', '2', FUpSel);
end;

procedure TTreePressKeepsTest.ASecondReleaseDoesNothing;
begin
  PressInsideSelection;
  Release(FN[1]);
  AssertEquals('setup: released on another node, the three stay', '1,2,3', Sel);
  Release(FN[2]);
  AssertEquals('a release with no press before it changes nothing', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.OnlyTheLeftButtonComingUpIsTheClick;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  TTreeAcc(FTree).MouseUp(mbRight, [ssLeft], p.X, p.Y);
  AssertEquals('another button coming up on the node is not the click', '1,2,3', Sel);
  Release(FN[2]);
  AssertEquals('the left one is', '2', Sel);
end;

{ --- what stays as it was -------------------------------------------------- }

procedure TTreePressKeepsTest.ACtrlPressOnASelectedNodeTakesItOutAtOnce;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  Press(FN[2], [ssCtrl]);
  AssertEquals('Ctrl takes the node out on the press', '1,3', Sel);
  Release(FN[2]);
  AssertEquals('and the release leaves that alone', '1,3', Sel);
end;

procedure TTreePressKeepsTest.AShiftPressSelectsTheRangeAtOnce;
begin
  Click(FN[1]);
  Click(FN[4], [ssCtrl]);
  Click(FN[1], [ssCtrl]);
  Click(FN[1], [ssCtrl]);   // nodes 1 and 4, the anchor on node 1
  AssertEquals('setup', '1,4', Sel);
  Press(FN[3], [ssShift]);
  AssertEquals('Shift selects from the anchor to the node on the press', '1,2,3', Sel);
  Release(FN[3]);
  AssertEquals('and the release leaves that alone', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.APressInTheIndentCollapsesAtOnce;
var
  p: TPoint;
  part: TTyTreeHitPart;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  p := RowPoint(FN[2]);
  AssertSame('setup: the left end of the row is node 2', FN[2],
    FTree.GetNodeAtPoint(8, p.Y, part));
  AssertTrue('setup: and it is the indent, not the label', part = hpIndent);
  TTreeAcc(FTree).MouseDown(mbLeft, [ssLeft], 8, p.Y);
  AssertEquals('beside the node is not on it: the press selects it alone, as it did', '2', Sel);
end;

procedure TTreePressKeepsTest.APressOnAnExpandButtonLeavesTheSelectionForGood;
var
  p: TPoint;
  part: TTyTreeHitPart;
begin
  Click(FN[0]);
  Click(FN[1], [ssCtrl]);
  p := RowPoint(FN[0]);
  FTree.GetNodeAtPoint(8, p.Y, part);
  AssertTrue('setup: node 0 has an expand button', part = hpButton);
  TTreeAcc(FTree).MouseDown(mbLeft, [ssLeft], 8, p.Y);
  TTreeAcc(FTree).MouseUp(mbLeft, [], 8, p.Y);
  AssertTrue('the button expands', FTree.Expanded[FN[0]]);
  AssertEquals('and the click leaves the selection', '0,1', Sel);
end;

procedure TTreePressKeepsTest.ASingleSelectTreeIsAsItWas;
begin
  FTree.Options := [];
  Layout;
  Click(FN[2]);
  Listen;
  Press(FN[4]);
  AssertEquals('a single-select tree selects on the press', '4', Sel);
  AssertEquals('change focus(4) click(4) ', FLog);
  FLog := '';
  Release(FN[4]);
  AssertEquals('and has nothing left for the release', '', FLog);
end;

{ --- the press was a drag -------------------------------------------------- }

procedure TTreePressKeepsTest.AMoveShortOfTheDragThresholdStillCollapses;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  MoveTo(Point(p.X + Mouse.DragThreshold - 1, p.Y + Mouse.DragThreshold - 1));
  MoveTo(Point(p.X - Mouse.DragThreshold + 1, p.Y - Mouse.DragThreshold + 1));
  AssertEquals('a hand that trembles inside the drag threshold moves no selection', '1,2,3', Sel);
  TTreeAcc(FTree).MouseUp(mbLeft, [], p.X - Mouse.DragThreshold + 1,
    p.Y - Mouse.DragThreshold + 1);
  AssertEquals('and its release is still a click on the node', '2', Sel);
end;

procedure TTreePressKeepsTest.AMoveOfTheDragThresholdAcrossKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  MoveTo(Point(p.X + Mouse.DragThreshold, p.Y));
  AssertEquals('a host that starts its drag here finds the three nodes', '1,2,3', Sel);
  MoveTo(p);
  Release(FN[2]);
  AssertEquals('the press was a drag: back on the node, the release collapses nothing',
    '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.AMoveOfTheDragThresholdBackKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  MoveTo(Point(p.X - Mouse.DragThreshold, p.Y));
  Release(FN[2]);
  AssertEquals('a drag the other way is a drag', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.AMoveOfTheDragThresholdDownKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  MoveTo(Point(p.X, p.Y + Mouse.DragThreshold));
  Release(FN[2]);
  AssertEquals('a drag down is a drag', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.AMoveOfTheDragThresholdUpKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  MoveTo(Point(p.X, p.Y - Mouse.DragThreshold));
  Release(FN[2]);
  AssertEquals('a drag up is a drag', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.AnLclDragThatStartsKeepsTheSelection;
var
  obj: TDragObject;
begin
  PressInsideSelection;
  TTreeAcc(FTree).OnStartDrag := @DragStarted;
  obj := nil;
  TTreeAcc(FTree).DoStartDrag(obj);   // what BeginDrag calls
  AssertTrue('OnStartDrag is told as before', FDragStarted);
  Release(FN[2]);
  AssertEquals('an LCL drag started from the press: the release collapses nothing',
    '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.TheNodeDragThatStartsKeepsTheSelection;
var
  p: TPoint;
  was: Integer;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  Layout;
  PressInsideSelection;
  p := RowPoint(FN[2]);
  was := Mouse.DragThreshold;
  Mouse.DragThreshold := 100;   // so that it is the tree's own drag that says "this is a drag"
  try
    MoveTo(Point(p.X + 8, p.Y));
    AssertTrue('setup: the tree''s node drag began', FTree.IsDraggingNode);
    AssertEquals('the drag has the three nodes to carry', '1,2,3', Sel);
    MoveTo(p);
    TTreeAcc(FTree).MouseUp(mbLeft, [], p.X, p.Y);   // dropped on itself: nothing moves
    AssertEquals('and the release where the press was collapses nothing', '1,2,3', Sel);
    AssertEquals('setup: nothing moved', '0,1,2,3,4,5', Order(FTree.RootNode));
  finally
    Mouse.DragThreshold := was;
  end;
end;

procedure TTreePressKeepsTest.AMoveWithNoButtonHeldKeepsTheSelection;
begin
  PressInsideSelection;
  MoveTo(RowPoint(FN[2]), False);   // the button-up went to another window
  Release(FN[2]);
  AssertEquals('a move with no button held ended the press', '1,2,3', Sel);
end;

{ --- the selection changed by another route -------------------------------- }

procedure TTreePressKeepsTest.AnArrowKeyInBetweenWins;
begin
  PressInsideSelection;
  Key(VK_DOWN);
  AssertEquals('setup: Down selects the node after the pressed one', '3', Sel);
  Release(FN[2]);
  AssertEquals('the release does not undo what the key did', '3', Sel);
end;

procedure TTreePressKeepsTest.AKeyThatChangesNothingStillCollapses;
begin
  PressInsideSelection;
  Key(VK_SHIFT, [ssShift]);
  Release(FN[2]);
  AssertEquals('a key that selects nothing leaves the click a click', '2', Sel);
end;

procedure TTreePressKeepsTest.SelectAllInBetweenStays;
begin
  PressInsideSelection;
  FTree.SelectAll;
  Release(FN[2]);
  AssertEquals('the release does not undo SelectAll', '0,1,2,3,4,5', Sel);
end;

procedure TTreePressKeepsTest.ClearSelectionInBetweenWins;
begin
  PressInsideSelection;
  FTree.ClearSelection;
  Release(FN[2]);
  AssertEquals('the release does not select what ClearSelection unselected', '', Sel);
end;

procedure TTreePressKeepsTest.ANodeSelectedFromCodeInBetweenStays;
begin
  PressInsideSelection;
  FTree.NodeSelected[FN[5]] := True;   // takes the place of the first node that was selected
  AssertEquals('setup: three nodes are selected still, and not the same three', '2,3,5', Sel);
  Release(FN[2]);
  AssertEquals('the release keeps what the code selected', '2,3,5', Sel);
end;

procedure TTreePressKeepsTest.AChildNodeUnselectedInBetweenStaysUnselected;
begin
  FTree.Expanded[FN[0]] := True;
  Layout;
  Click(FChild);
  Click(FN[1], [ssCtrl]);
  Click(FN[2], [ssCtrl]);
  Press(FN[1]);
  AssertEquals('setup: the press kept the child and the two nodes', 'c,1,2', Sel);
  FTree.NodeSelected[FChild] := False;
  Release(FN[1]);
  AssertEquals('a selection that changed below the top level is a changed selection',
    '1,2', Sel);
end;

procedure TTreePressKeepsTest.ASelectedNodeDeletedInBetweenKeepsTheRest;
begin
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  Click(FN[4], [ssCtrl]);
  Press(FN[2]);
  FTree.DeleteNode(FN[4]);   // below the pressed node, which stays under the pointer
  Layout;
  Release(FN[2]);
  AssertEquals('the selection is not the one that was pressed in: nothing collapses',
    '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.ThePressedNodeDeletedInBetweenIsNoError;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  FTree.DeleteNode(FN[2]);
  Layout;
  TTreeAcc(FTree).MouseUp(mbLeft, [], p.X, p.Y);
  AssertEquals('the two nodes that are left stay selected', '1,3', Sel);
end;

procedure TTreePressKeepsTest.TheTreeClearedInBetweenIsNoError;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  FTree.Clear;
  TTreeAcc(FTree).MouseUp(mbLeft, [], p.X, p.Y);
  AssertEquals('an emptied tree has nothing selected after the release', 0, FTree.SelectedCount);
end;

procedure TTreePressKeepsTest.MultiSelectTurnedOffInBetweenWins;
var
  one: string;
begin
  PressInsideSelection;
  FTree.Options := [];
  one := Sel;
  AssertEquals('setup: one node is left selected', 1, FTree.SelectedCount);
  AssertTrue('setup: and it is not the pressed one', one <> '2');
  Release(FN[2]);
  AssertEquals('the release does not move it', one, Sel);
end;

{ --- the press was cancelled ----------------------------------------------- }

procedure TTreePressKeepsTest.EscapeKeepsTheSelectionAndStaysUnhandled;
var
  k: Word;
begin
  PressInsideSelection;
  k := VK_ESCAPE;
  TTreeAcc(FTree).KeyDown(k, []);
  AssertEquals('Escape is left for the form, as it was', VK_ESCAPE, k);
  Release(FN[2]);
  AssertEquals('Escape cancelled the press', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.APressOfAnotherButtonKeepsTheSelection;
var
  p: TPoint;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  TTreeAcc(FTree).MouseDown(mbRight, [ssLeft, ssRight], p.X, p.Y);
  AssertEquals('setup: a right press on a selected node keeps the selection', '1,2,3', Sel);
  Release(FN[2]);
  AssertEquals('the right button cancelled the left press', '1,2,3', Sel);
  Press(FN[2]);
  TTreeAcc(FTree).MouseDown(mbMiddle, [ssLeft, ssMiddle], p.X, p.Y);
  Release(FN[2]);
  AssertEquals('and so does the middle one', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.TheCaptureLostKeepsTheSelection;
begin
  PressInsideSelection;
  TTreeAcc(FTree).CaptureChanged;   // what LCL calls when the capture goes
  Release(FN[2]);
  AssertEquals('the capture went while the button was down: nothing collapses', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.TheWheelKeepsTheSelection;
var
  p: TPoint;
  part: TTyTreeHitPart;
begin
  PressInsideSelection;
  p := RowPoint(FN[2]);
  TTreeAcc(FTree).DoMouseWheel([ssLeft], -120, p);
  AssertSame('setup: six rows do not scroll, the node is still under the pointer', FN[2],
    FTree.GetNodeAtPoint(p.X, p.Y, part));
  Release(FN[2]);
  AssertEquals('the wheel cancelled the press', '1,2,3', Sel);
end;

procedure TTreePressKeepsTest.AReleaseOnAnotherNodeKeepsTheSelection;
begin
  PressInsideSelection;
  Release(FN[3]);
  AssertEquals('released on another selected node, nothing collapses', '1,2,3', Sel);
  Press(FN[2]);
  Release(FN[5]);
  AssertEquals('nor on an unselected one', '1,2,3', Sel);
end;

{ --- the tree's node drag carries the selection ---------------------------- }

procedure TTreePressKeepsTest.ADragOfASelectedNodeMovesEverySelectedNodeBelowTheTarget;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  Layout;
  Click(FN[1]);
  Click(FN[3], [ssCtrl]);
  Press(FN[3]);
  DropOn(FN[5], dmBelow);
  AssertEquals('both selected nodes went below the target, in the order they had',
    '0,2,4,5,1,3', Order(FTree.RootNode));
  AssertEquals('each is reported, in that order', '1 3 ', FMoved);
  AssertEquals('and they are still the selection', '1,3', Sel);
end;

procedure TTreePressKeepsTest.ADragOfASelectedNodeMovesEverySelectedNodeAboveTheTarget;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  Layout;
  Click(FN[2]);
  Click(FN[4], [ssCtrl]);
  Press(FN[2]);
  DropOn(FN[1], dmAbove);
  AssertEquals('both selected nodes went above the target, in the order they had',
    '0,2,4,1,3,5', Order(FTree.RootNode));
  AssertEquals('each is reported, in that order', '2 4 ', FMoved);
end;

procedure TTreePressKeepsTest.ADragOfASelectedNodeMovesEverySelectedNodeIntoTheTarget;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  Layout;
  Click(FN[2]);
  Click(FN[4], [ssCtrl]);
  Press(FN[4]);
  DropOn(FN[0], dmOn);
  AssertEquals('both selected nodes became the target''s last children, in the order they had',
    'c,2,4', Order(FN[0]));
  AssertEquals('0,1,3,5', Order(FTree.RootNode));
  AssertEquals('2 4 ', FMoved);
end;

procedure TTreePressKeepsTest.ASelectedNodeAlreadyInPlaceStaysAndIsNotReported;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  Layout;
  Click(FN[1]);
  Click(FN[3], [ssCtrl]);
  Press(FN[1]);
  DropOn(FN[4], dmAbove);   // node 3 is above node 4 already
  AssertEquals('node 1 joins node 3 above the target', '0,2,1,3,4,5', Order(FTree.RootNode));
  AssertEquals('only the node that moved is reported', '1 ', FMoved);
end;

procedure TTreePressKeepsTest.ADropWhereTheSelectionAlreadySitsIsRefused;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  FTree.OnNodeDragOver := @DragOver;
  Layout;
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Press(FN[2]);
  DragTo(FN[3], dmAbove);   // nodes 1 and 2 are above node 3 already
  AssertFalse('a drop that would move nothing is offered as refused', FOverAllowed);
  AssertEquals('and shows no drop mark', Ord(dmNone), Ord(FTree.DropMode));
  DragTo(FN[0], dmBelow);   // and below node 0
  AssertFalse('nor below the node they follow', FOverAllowed);
  DragTo(FN[4], dmAbove);
  AssertTrue('a drop that moves them is offered as allowed', FOverAllowed);
  AssertEquals(Ord(dmAbove), Ord(FTree.DropMode));
end;

procedure TTreePressKeepsTest.ASelectedChildTravelsInsideItsSelectedParent;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  FTree.Expanded[FN[0]] := True;
  Layout;
  Click(FN[0]);
  Click(FChild, [ssCtrl]);
  Click(FN[2], [ssCtrl]);
  AssertEquals('setup: a node, its child and another node are selected', '0,c,2', Sel);
  Press(FN[2]);
  DropOn(FN[5], dmBelow);
  AssertEquals('the parent and the other node moved', '1,3,4,5,0,2', Order(FTree.RootNode));
  AssertEquals('the child is where it was, in its parent', 'c', Order(FN[0]));
  AssertEquals('and is not reported as moved', '0 2 ', FMoved);
end;

procedure TTreePressKeepsTest.ADropOnAnotherDraggedNodeIsRefused;
var
  q: TPoint;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  FTree.OnNodeDragOver := @DragOver;
  Layout;
  Click(FN[1]);
  Click(FN[3], [ssCtrl]);
  Press(FN[3]);
  DragTo(FN[1], dmOn);   // node 1 is dragged too
  AssertFalse('a dragged node is no place to drop', FOverAllowed);
  AssertEquals(Ord(dmNone), Ord(FTree.DropMode));
  q := RowPoint(FN[1]);
  TTreeAcc(FTree).MouseUp(mbLeft, [], q.X, q.Y);
  AssertEquals('and the drop moves nothing', '0,1,2,3,4,5', Order(FTree.RootNode));
  AssertEquals('', FMoved);
end;

procedure TTreePressKeepsTest.ADropInsideADraggedNodeIsRefused;
var
  q: TPoint;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  FTree.OnNodeDragOver := @DragOver;
  FTree.Expanded[FN[0]] := True;
  Layout;
  Click(FN[0]);
  Click(FN[2], [ssCtrl]);
  Press(FN[2]);
  DragTo(FChild, dmOn);   // inside node 0, which is dragged too
  AssertFalse('inside a dragged node is no place to drop', FOverAllowed);
  q := RowPoint(FChild);
  TTreeAcc(FTree).MouseUp(mbLeft, [], q.X, q.Y);
  AssertEquals('0,1,2,3,4,5', Order(FTree.RootNode));
  AssertEquals('c', Order(FN[0]));
  AssertEquals('', FMoved);
end;

procedure TTreePressKeepsTest.ADropTheHostRefusedMovesNothing;
var
  q: TPoint;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  FTree.OnNodeDragOver := @DragOver;
  Layout;
  Click(FN[1]);
  Click(FN[3], [ssCtrl]);
  Press(FN[3]);
  FOverVeto := True;
  DragTo(FN[5], dmBelow);
  AssertTrue('setup: the drop came in as allowed', FOverAllowed);
  AssertEquals('the host''s no shows no drop mark', Ord(dmNone), Ord(FTree.DropMode));
  q := RowPoint(FN[5]);
  TTreeAcc(FTree).MouseUp(mbLeft, [], q.X, q.Y + 9);
  AssertEquals('and the drop moves none of the dragged nodes', '0,1,2,3,4,5',
    Order(FTree.RootNode));
  AssertEquals('', FMoved);
end;

procedure TTreePressKeepsTest.ADropWithNoTargetOrNoDraggedNodeMovesNothing;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  Layout;
  Click(FN[1]);
  Click(FN[3], [ssCtrl]);
  { The drag state as a descendant may set it (SetActiveDragState is protected). }
  TTreeAcc(FTree).SetActiveDragState(FN[3], nil, dmBelow);
  TTreeAcc(FTree).MouseUp(mbLeft, [], 5, 190);
  AssertEquals('with no node to drop at, nothing moves', '0,1,2,3,4,5', Order(FTree.RootNode));
  TTreeAcc(FTree).SetActiveDragState(nil, FN[5], dmBelow);
  TTreeAcc(FTree).MouseUp(mbLeft, [], 5, 190);
  AssertEquals('with no dragged node, nothing moves', '0,1,2,3,4,5', Order(FTree.RootNode));
  AssertEquals('', FMoved);
end;

procedure TTreePressKeepsTest.ADragOfAnUnselectedNodeMovesItAlone;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  Layout;
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  Press(FN[3], [ssCtrl]);   // Ctrl takes node 3 out of the selection
  AssertEquals('setup', '1,2', Sel);
  DropOn(FN[5], dmBelow);
  AssertEquals('the node that was dragged moved, the selected ones stayed',
    '0,1,2,4,5,3', Order(FTree.RootNode));
  AssertEquals('3 ', FMoved);
end;

procedure TTreePressKeepsTest.TheDragOverEventNamesThePressedNode;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeDragOver := @DragOver;
  Layout;
  Click(FN[1]);
  Click(FN[3], [ssCtrl]);
  Press(FN[3]);
  DragTo(FN[5], dmBelow);
  AssertSame('Src is the node under the pointer when the button went down', FN[3], FOverSrc);
  AssertTrue('and the drop comes in as allowed', FOverAllowed);
end;

procedure TTreePressKeepsTest.ATreeEmptiedFromOnNodeMovedIsNoError;
begin
  FTree.Options := [toMultiSelect, toNodeDrag];
  FTree.OnNodeMoved := @NodeMoved;
  Layout;
  Click(FN[1]);
  Click(FN[3], [ssCtrl]);
  Press(FN[3]);
  FClearOnMove := True;
  DropOn(FN[5], dmBelow);
  AssertEquals('the handler that emptied the tree is not called again with a node that is gone',
    '1 ', FMoved);
  AssertEquals(0, Integer(FTree.RootNode^.ChildCount));
end;

{ --- through the window messages ------------------------------------------- }

procedure TTreePressKeepsTest.AClickSentAsMessagesCollapsesBeforeOnClick;
var
  p: TPoint;
begin
  FForm.Show;
  FTree.HandleNeeded;
  TTreeAcc(FTree).OnClick := @Clicked;
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  p := RowPoint(FN[2]);
  FTree.Perform(LM_LBUTTONDOWN, MK_LBUTTON, MousePos(p));
  AssertEquals('the button down, the three nodes are selected', '1,2,3', Sel);
  FTree.Perform(LM_LBUTTONUP, 0, MousePos(p));
  AssertEquals('the button up, the node alone: the capture LCL lets go of on the way does not cancel the click',
    '2', Sel);
  AssertEquals('OnClick comes before MouseUp, and sees the node alone as it did when the press collapsed',
    '2', FClickSel);
end;

procedure TTreePressKeepsTest.TheCaptureTakenAwayWhileTheButtonIsDownKeepsTheSelection;
var
  p: TPoint;
begin
  FForm.Show;
  FTree.HandleNeeded;
  Click(FN[1]);
  Click(FN[2], [ssCtrl]);
  Click(FN[3], [ssCtrl]);
  p := RowPoint(FN[2]);
  FTree.Perform(LM_LBUTTONDOWN, MK_LBUTTON, MousePos(p));
  AssertTrue('setup: the tree has the capture', GetCaptureControl = FTree);
  SetCaptureControl(nil);   // another window, a modal dialog, a drag session of the system's
  FTree.Perform(LM_LBUTTONUP, 0, MousePos(p));
  AssertEquals('a button-up that comes after the capture went collapses nothing', '1,2,3', Sel);
end;

initialization
  RegisterTest(TListPressKeepsTest);
  RegisterTest(TTreePressKeepsTest);
end.
