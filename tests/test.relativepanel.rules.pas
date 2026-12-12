unit test.relativepanel.rules;
{$mode objfpc}{$H+}
{ #473: TTyRelativePanel rules in the form file (ControlCollection), several siblings per child,
  and stretching between two constrained edges. The pure TyRelativeLayout first, then the panel,
  then the form file. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, ExtCtrls, fpcunit, testregistry,
  tyControls.RelativePanel;
type
  TTyRelativeLayoutTest = class(TTestCase)
  private
    function Node(AL, AT, AW, AH: Integer): TTyRelativeNode;
    function Lay(const ANodes: array of TTyRelativeNode; ASpacing: Integer = 10): TTyRelativeBoxes;
  published
    procedure TestNoRuleStaysWhereItIs;
    procedure TestBothPanelEdgesStretch;
    procedure TestOnePanelEdgeKeepsTheWidth;
    procedure TestCentredInThePanel;
    procedure TestCentredOnASibling;
    procedure TestLeftOfBeatsRightOfAndOnlyMoves;
    procedure TestAlignLeftWithAndAlignRightWithSpanTwoSiblings;
    procedure TestBelowWithThePanelBottomOnlyMoves;
    procedure TestRightOfWithThePanelRightOnlyMoves;
    procedure TestLeftOfBeatsAlignLeftWith;
    procedure TestAlignLeftWithStretchesToThePanelRight;
    procedure TestAlignRightWithStretchesFromThePanelLeft;
    procedure TestASiblingCentreComesLast;
    procedure TestAStretchIsHeldToTheConstraints;
    procedure TestSiblingsOnBothAxes;
    procedure TestTheCentreBeatsAPanelEdge;
    procedure TestPositionBeatsAlignmentOnOneEdge;
    procedure TestAStretchNeverMakesTheChildVanish;
    procedure TestAKeepSizeNodeIsNotStretched;
    procedure TestASiblingLaterInTheArrayIsLaidOutFirst;
    procedure TestACircleBreaksAtItsFirstChild;
    procedure TestTheAxesAreOrderedApart;
    procedure TestNoSuchSiblingAndSelfAreIgnored;
    procedure TestSpacingOnlyOnPositionRules;
    procedure TestVerticalCentreOnASibling;
  end;

  TTyRelativeRulesPanelTest = class(TTestCase)
  private
    FForm: TForm;
    function MakePanel: TTyRelativePanel;
    function Child(AP: TWinControl; AL, AT, AW, AH: Integer): TPanel;
    function AutoPanel(out AChild: TPanel): TTyRelativePanel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestADroppedChildGetsAnItem;
    procedure TestAFreedChildLosesItsItem;
    procedure TestAnItemRuleLaysOutAtOnce;
    procedure TestBothPanelEdgesStretchTheChild;
    procedure TestSeveralSiblings;
    procedure TestAFreedSiblingClearsItsRule;
    procedure TestAResizedSiblingMovesItsNeighbour;
    procedure TestSetRulesWritesTheItem;
    procedure TestAnAxisWithoutRulesKeepsThePosition;
    procedure TestASelfSizingChildIsNotStretched;
    procedure TestASiblingIsPlacedAgainstTheRealBox;
    procedure TestARuleWithoutASiblingIsKept;
    procedure TestASiblingWithoutRulesIsObeyed;
    procedure TestTheRulesBeatAChildsAlign;
    procedure TestADroppedChildLosesItsAnchors;
    procedure TestAutoSizeWithAChildOnTheRight;
    procedure TestAutoSizeOnTopKeepsTheChildAtTheRight;
    procedure TestAutoSizeWithAChildAtTheBottom;
    procedure TestAutoSizeWithACentredChild;
    procedure TestAChildWithoutRulesIsLeftAlone;
    procedure TestAChildTakenOffKeepsItsItem;
    procedure TestControlIndex;
    procedure TestItemsCannotBeAddedOrDeletedByHand;
  end;

  TTyRelativeRulesStreamTest = class(TTestCase)
  published
    procedure TestRulesSurviveTheFormFile;
    procedure TestAFormWithoutItemsGetsThem;
  end;

implementation

type
  THostForm = class(TForm)
  published
    Rel: TTyRelativePanel;
  end;

{ ---- TTyRelativeLayoutTest ---- }

function TTyRelativeLayoutTest.Node(AL, AT, AW, AH: Integer): TTyRelativeNode;
var r: TTyRelativeSibling;
begin
  Result.Left := AL;
  Result.Top := AT;
  Result.Width := AW;
  Result.Height := AH;
  Result.PanelAlign := [];
  Result.KeepSize := False;
  Result.MinWidth := 0;
  Result.MaxWidth := 0;
  Result.MinHeight := 0;
  Result.MaxHeight := 0;
  for r := Low(TTyRelativeSibling) to High(TTyRelativeSibling) do
    Result.Siblings[r] := -1;
end;

function TTyRelativeLayoutTest.Lay(const ANodes: array of TTyRelativeNode;
  ASpacing: Integer): TTyRelativeBoxes;
var
  arr: TTyRelativeNodes;
  i: Integer;
begin
  arr := nil;
  SetLength(arr, Length(ANodes));
  for i := 0 to High(ANodes) do arr[i] := ANodes[i];
  Result := TyRelativeLayout(arr, Rect(10, 20, 310, 220), ASpacing);
end;

procedure TTyRelativeLayoutTest.TestNoRuleStaysWhereItIs;
var b: TTyRelativeBoxes;
begin
  b := Lay([Node(33, 44, 50, 20)]);
  AssertEquals('left kept', 33, b[0].Left);
  AssertEquals('top kept', 44, b[0].Top);
  AssertEquals('width kept', 50, b[0].Right - b[0].Left);
end;

procedure TTyRelativeLayoutTest.TestBothPanelEdgesStretch;
var n: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  n := Node(0, 0, 50, 20);
  n.PanelAlign := [rpaLeft, rpaRight, rpaTop, rpaBottom];
  b := Lay([n]);
  AssertEquals('from the panel''s left', 10, b[0].Left);
  AssertEquals('to its right', 310, b[0].Right);
  AssertEquals('from its top', 20, b[0].Top);
  AssertEquals('to its bottom', 220, b[0].Bottom);
end;

procedure TTyRelativeLayoutTest.TestOnePanelEdgeKeepsTheWidth;
var n: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  n := Node(0, 0, 50, 20);
  n.PanelAlign := [rpaRight, rpaBottom];
  b := Lay([n]);
  AssertEquals('against the right edge', 310 - 50, b[0].Left);
  AssertEquals('width kept', 50, b[0].Right - b[0].Left);
  AssertEquals('against the bottom', 220 - 20, b[0].Top);
end;

procedure TTyRelativeLayoutTest.TestCentredInThePanel;
var n: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  n := Node(0, 0, 50, 20);
  n.PanelAlign := [rpaHorizontalCenter, rpaVerticalCenter];
  b := Lay([n]);
  AssertEquals('centred across', 10 + (300 - 50) div 2, b[0].Left);
  AssertEquals('centred down', 20 + (200 - 20) div 2, b[0].Top);
end;

procedure TTyRelativeLayoutTest.TestCentredOnASibling;
var a, c: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(100, 50, 80, 30);
  c := Node(0, 0, 20, 10);
  c.Siblings[rsAlignHorizontalCenterWith] := 0;
  b := Lay([a, c]);
  AssertEquals('centred on the sibling', 100 + (80 - 20) div 2, b[1].Left);
  AssertEquals('the other axis untouched', 0, b[1].Top);
end;

procedure TTyRelativeLayoutTest.TestVerticalCentreOnASibling;
var a, c: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(100, 50, 80, 30);
  c := Node(7, 0, 20, 10);
  c.Siblings[rsAlignVerticalCenterWith] := 0;
  b := Lay([a, c]);
  AssertEquals('centred down on the sibling', 50 + (30 - 10) div 2, b[1].Top);
  AssertEquals('the other axis untouched', 7, b[1].Left);
end;

procedure TTyRelativeLayoutTest.TestLeftOfBeatsRightOfAndOnlyMoves;
var a, c, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  { VCL: LeftOf is looked at first and wins over RightOf; a position rule moves the child and
    never stretches it. }
  a := Node(0, 0, 50, 20);  a.PanelAlign := [rpaLeft];
  c := Node(0, 0, 40, 20);  c.PanelAlign := [rpaRight];
  m := Node(0, 0, 25, 20);
  m.Siblings[rsRightOf] := 0;
  m.Siblings[rsLeftOf] := 1;
  b := Lay([a, c, m]);
  AssertEquals('before the right sibling, a gap apart', 310 - 40 - 10 - 25, b[2].Left);
  AssertEquals('its own width', 25, b[2].Right - b[2].Left);
end;

procedure TTyRelativeLayoutTest.TestAlignLeftWithAndAlignRightWithSpanTwoSiblings;
var a, c, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(30, 0, 50, 20);
  c := Node(200, 50, 40, 20);
  m := Node(0, 100, 5, 20);
  m.Siblings[rsAlignLeftWith] := 0;
  m.Siblings[rsAlignRightWith] := 1;
  b := Lay([a, c, m]);
  AssertEquals('from the first sibling''s left', 30, b[2].Left);
  AssertEquals('to the second''s right', 240, b[2].Right);
end;

procedure TTyRelativeLayoutTest.TestBelowWithThePanelBottomOnlyMoves;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  { VCL: AlignBottomWithPanel puts it at the bottom, then Below moves it under the sibling. }
  a := Node(0, 30, 50, 40);
  m := Node(0, 0, 50, 15);
  m.Siblings[rsBelow] := 0;
  m.PanelAlign := [rpaBottom];
  b := Lay([a, m]);
  AssertEquals('under the sibling, a gap apart', 30 + 40 + 10, b[1].Top);
  AssertEquals('its own height', 15, b[1].Bottom - b[1].Top);
end;

procedure TTyRelativeLayoutTest.TestRightOfWithThePanelRightOnlyMoves;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(10, 20, 50, 20);
  m := Node(0, 0, 30, 20);
  m.Siblings[rsRightOf] := 0;
  m.PanelAlign := [rpaRight];
  b := Lay([a, m]);
  AssertEquals('right of the sibling', 10 + 50 + 10, b[1].Left);
  AssertEquals('its own width', 30, b[1].Right - b[1].Left);
end;

procedure TTyRelativeLayoutTest.TestLeftOfBeatsAlignLeftWith;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  { The old code API's [trLeftOf, traAlignLeftOf] on one sibling: VCL moves it before the
    sibling; it never comes out 0 wide. }
  a := Node(230, 0, 60, 20);
  m := Node(0, 0, 60, 20);
  m.Siblings[rsLeftOf] := 0;
  m.Siblings[rsAlignLeftWith] := 0;
  b := Lay([a, m], 8);
  AssertEquals('before the sibling', 230 - 8 - 60, b[1].Left);
  AssertEquals('its own width', 60, b[1].Right - b[1].Left);
end;

procedure TTyRelativeLayoutTest.TestAlignLeftWithStretchesToThePanelRight;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(60, 0, 50, 20);
  m := Node(0, 40, 30, 20);
  m.Siblings[rsAlignLeftWith] := 0;
  m.PanelAlign := [rpaRight];
  b := Lay([a, m]);
  AssertEquals('from the sibling''s left', 60, b[1].Left);
  AssertEquals('to the panel''s right', 310, b[1].Right);
end;

procedure TTyRelativeLayoutTest.TestAlignRightWithStretchesFromThePanelLeft;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(150, 0, 50, 20);
  m := Node(90, 40, 30, 20);
  m.Siblings[rsAlignRightWith] := 0;
  m.PanelAlign := [rpaLeft];
  b := Lay([a, m]);
  AssertEquals('from the panel''s left', 10, b[1].Left);
  AssertEquals('to the sibling''s right', 200, b[1].Right);
end;

procedure TTyRelativeLayoutTest.TestASiblingCentreComesLast;
var a, c, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(10, 0, 50, 20);
  c := Node(200, 50, 80, 20);
  m := Node(0, 0, 20, 10);
  m.Siblings[rsRightOf] := 0;
  m.Siblings[rsAlignHorizontalCenterWith] := 1;
  b := Lay([a, c, m]);
  AssertEquals('centred on the sibling, over RightOf', 200 + 80 div 2 - 20 div 2, b[2].Left);
end;

procedure TTyRelativeLayoutTest.TestAStretchIsHeldToTheConstraints;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(0, 0, 60, 20);
  a.PanelAlign := [rpaLeft, rpaRight];
  a.MaxWidth := 100;
  m := Node(0, 0, 30, 20);
  m.Siblings[rsRightOf] := 0;
  b := Lay([a, m]);
  AssertEquals('stretched no wider than MaxWidth', 100, b[0].Right - b[0].Left);
  AssertEquals('the sibling lands next to the box the child really has', 10 + 100 + 10, b[1].Left);
end;

procedure TTyRelativeLayoutTest.TestSiblingsOnBothAxes;
var a, c, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(10, 20, 50, 20);
  c := Node(100, 80, 30, 30);
  m := Node(0, 0, 25, 15);
  m.Siblings[rsRightOf] := 0;
  m.Siblings[rsBelow] := 1;
  b := Lay([a, c, m]);
  AssertEquals('right of the first', 10 + 50 + 10, b[2].Left);
  AssertEquals('below the second', 80 + 30 + 10, b[2].Top);
end;

procedure TTyRelativeLayoutTest.TestTheCentreBeatsAPanelEdge;
var n: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  n := Node(0, 0, 50, 20);
  n.PanelAlign := [rpaLeft, rpaHorizontalCenter];
  b := Lay([n]);
  AssertEquals('the centre wins, as in VCL', 10 + (300 - 50) div 2, b[0].Left);
end;

procedure TTyRelativeLayoutTest.TestPositionBeatsAlignmentOnOneEdge;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(40, 0, 50, 20);
  m := Node(0, 0, 30, 20);
  m.Siblings[rsAlignLeftWith] := 0;
  m.Siblings[rsRightOf] := 0;
  m.PanelAlign := [rpaLeft];
  b := Lay([a, m]);
  AssertEquals('RightOf wins over AlignLeftWith and the panel', 40 + 50 + 10, b[1].Left);
  AssertEquals('and the width is kept (one edge)', 30, b[1].Right - b[1].Left);
end;

procedure TTyRelativeLayoutTest.TestAStretchNeverMakesTheChildVanish;
var a, c, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  { Left with a sibling that ends before the other starts: the stretch would come out negative.
    The child keeps its own width at the start edge. }
  a := Node(200, 0, 50, 20);
  c := Node(20, 0, 40, 20);
  m := Node(0, 0, 30, 20);
  m.Siblings[rsAlignLeftWith] := 0;
  m.Siblings[rsAlignRightWith] := 1;
  b := Lay([a, c, m]);
  AssertEquals('at the start edge', 200, b[2].Left);
  AssertEquals('its own width', 30, b[2].Right - b[2].Left);
end;

procedure TTyRelativeLayoutTest.TestAKeepSizeNodeIsNotStretched;
var n: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  n := Node(0, 0, 50, 20);
  n.PanelAlign := [rpaLeft, rpaRight, rpaTop, rpaBottom];
  n.KeepSize := True;
  b := Lay([n]);
  AssertEquals('at the start edge', 10, b[0].Left);
  AssertEquals('its own width', 50, b[0].Right - b[0].Left);
  AssertEquals('its own height', 20, b[0].Bottom - b[0].Top);
end;

procedure TTyRelativeLayoutTest.TestASiblingLaterInTheArrayIsLaidOutFirst;
var a, m: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  m := Node(0, 0, 30, 20);
  m.Siblings[rsRightOf] := 1;
  a := Node(0, 0, 50, 20);
  a.PanelAlign := [rpaRight];
  b := Lay([m, a]);
  AssertEquals('the sibling went right first', 260, b[1].Left);
  AssertEquals('so the child is placed after it', 260 + 50 + 10, b[0].Left);
end;

procedure TTyRelativeLayoutTest.TestACircleBreaksAtItsFirstChild;
var a, c: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(5, 0, 50, 20);
  a.Siblings[rsRightOf] := 1;
  c := Node(0, 0, 30, 20);
  c.Siblings[rsRightOf] := 0;
  b := Lay([a, c]);
  AssertEquals('the first child gives its rule up and stays', 5, b[0].Left);
  AssertEquals('the second follows it', 5 + 50 + 10, b[1].Left);
end;

procedure TTyRelativeLayoutTest.TestTheAxesAreOrderedApart;
var lbl, ed: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  { The label is centred down on the edit; the edit sits right of the label. Across, the edit
    waits for the label; down, the label waits for the edit: no circle. }
  lbl := Node(0, 0, 40, 10);
  lbl.PanelAlign := [rpaLeft];
  lbl.Siblings[rsAlignVerticalCenterWith] := 1;
  ed := Node(0, 0, 80, 30);
  ed.Siblings[rsRightOf] := 0;
  ed.PanelAlign := [rpaTop];
  b := Lay([lbl, ed]);
  AssertEquals('the edit right of the label', 10 + 40 + 10, b[1].Left);
  AssertEquals('the edit at the top', 20, b[1].Top);
  AssertEquals('the label centred down on the edit', 20 + (30 - 10) div 2, b[0].Top);
end;

procedure TTyRelativeLayoutTest.TestNoSuchSiblingAndSelfAreIgnored;
var a: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(12, 13, 50, 20);
  a.Siblings[rsRightOf] := 7;
  a.Siblings[rsBelow] := 0;
  b := Lay([a]);
  AssertEquals('no such sibling: stays', 12, b[0].Left);
  AssertEquals('itself: stays', 13, b[0].Top);
end;

procedure TTyRelativeLayoutTest.TestSpacingOnlyOnPositionRules;
var a, m, k: TTyRelativeNode; b: TTyRelativeBoxes;
begin
  a := Node(40, 60, 50, 20);
  m := Node(0, 0, 30, 20);
  m.Siblings[rsAlignLeftWith] := 0;
  m.Siblings[rsAlignTopWith] := 0;
  k := Node(0, 0, 30, 20);
  k.Siblings[rsLeftOf] := 0;
  k.Siblings[rsAbove] := 0;
  b := Lay([a, m, k], 7);
  AssertEquals('align: no gap', 40, b[1].Left);
  AssertEquals('align top: no gap', 60, b[1].Top);
  AssertEquals('LeftOf: the gap', 40 - 7 - 30, b[2].Left);
  AssertEquals('Above: the gap', 60 - 7 - 20, b[2].Top);
end;

{ ---- TTyRelativeRulesPanelTest ---- }

procedure TTyRelativeRulesPanelTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TTyRelativeRulesPanelTest.TearDown;
begin
  FForm.Free;
end;

function TTyRelativeRulesPanelTest.MakePanel: TTyRelativePanel;
begin
  Result := TTyRelativePanel.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.StyleOverride := 'padding: 0px;';
  Result.Spacing := 10;
  Result.SetBounds(0, 0, 300, 200);
end;

function TTyRelativeRulesPanelTest.Child(AP: TWinControl; AL, AT, AW, AH: Integer): TPanel;
begin
  Result := TPanel.Create(FForm);
  Result.SetBounds(AL, AT, AW, AH);
  Result.Parent := AP;
end;

procedure TTyRelativeRulesPanelTest.TestADroppedChildGetsAnItem;
var p: TTyRelativePanel; c: TPanel;
begin
  p := MakePanel;
  c := Child(p, 0, 0, 40, 20);
  AssertEquals('one item', 1, p.ControlCollection.Count);
  AssertSame('for the child', c, p.ControlCollection[0].Control);
  AssertFalse('with no rules yet', p.ControlCollection[0].HasRules);
  AssertEquals('so no ruled child', 0, p.RuledChildCount);
end;

procedure TTyRelativeRulesPanelTest.TestAFreedChildLosesItsItem;
var p: TTyRelativePanel; c: TPanel;
begin
  p := MakePanel;
  Child(p, 0, 0, 40, 20);
  c := Child(p, 0, 0, 40, 20);
  c.Free;
  AssertEquals('the freed child''s item is gone', 1, p.ControlCollection.Count);
end;

procedure TTyRelativeRulesPanelTest.TestAnItemRuleLaysOutAtOnce;
var p: TTyRelativePanel; c: TPanel;
begin
  p := MakePanel;
  c := Child(p, 0, 0, 40, 20);
  p.ControlCollection.ItemOf(c).AlignRightWithPanel := True;
  AssertEquals('against the right edge', 300 - 40, c.Left);
end;

procedure TTyRelativeRulesPanelTest.TestBothPanelEdgesStretchTheChild;
var p: TTyRelativePanel; c: TPanel; it: TTyRelativePanelControlItem;
begin
  p := MakePanel;
  c := Child(p, 0, 0, 40, 20);
  it := p.ControlCollection.ItemOf(c);
  it.AlignLeftWithPanel := True;
  it.AlignRightWithPanel := True;
  AssertEquals('from the left', 0, c.Left);
  AssertEquals('as wide as the panel', 300, c.Width);
  p.Width := 400;
  AssertEquals('and follows it', 400, c.Width);
end;

procedure TTyRelativeRulesPanelTest.TestSeveralSiblings;
var p: TTyRelativePanel; a, b, m: TPanel; it: TTyRelativePanelControlItem;
begin
  p := MakePanel;
  a := Child(p, 0, 0, 50, 20);
  b := Child(p, 120, 60, 30, 30);
  m := Child(p, 0, 0, 25, 15);
  it := p.ControlCollection.ItemOf(m);
  it.RightOf := a;
  it.Below := b;
  AssertEquals('right of one sibling', 50 + 10, m.Left);
  AssertEquals('below another', 60 + 30 + 10, m.Top);
end;

procedure TTyRelativeRulesPanelTest.TestAFreedSiblingClearsItsRule;
var p: TTyRelativePanel; a, m: TPanel; it: TTyRelativePanelControlItem;
begin
  p := MakePanel;
  a := Child(p, 0, 0, 50, 20);
  m := Child(p, 0, 0, 25, 15);
  it := p.ControlCollection.ItemOf(m);
  it.RightOf := a;
  a.Free;
  AssertNull('the rule lost its sibling', it.RightOf);
  AssertTrue('the code API still reports it', trRightOf in p.GetRules(m));
end;

procedure TTyRelativeRulesPanelTest.TestAResizedSiblingMovesItsNeighbour;
var p: TTyRelativePanel; a, m: TPanel;
begin
  p := MakePanel;
  a := Child(p, 0, 0, 50, 20);
  m := Child(p, 0, 0, 25, 15);
  p.ControlCollection.ItemOf(m).RightOf := a;
  a.Width := 90;
  AssertEquals('the neighbour moves with the wider sibling', 90 + 10, m.Left);
end;

procedure TTyRelativeRulesPanelTest.TestSetRulesWritesTheItem;
var p: TTyRelativePanel; a, m: TPanel; it: TTyRelativePanelControlItem;
begin
  p := MakePanel;
  a := Child(p, 0, 0, 50, 20);
  m := Child(p, 0, 0, 25, 15);
  p.SetRules(m, [trRightOf, traAlignTopOf, traCenterVertical], a);
  it := p.ControlCollection.ItemOf(m);
  AssertSame('RightOf', a, it.RightOf);
  AssertSame('AlignTopWith', a, it.AlignTopWith);
  AssertTrue('the vertical panel centre', it.AlignVerticalCenterWithPanel);
  AssertFalse('not the horizontal one', it.AlignHorizontalCenterWithPanel);
  AssertNull('no rule it did not ask for', it.LeftOf);
  p.SetRules(m, [traCenterInParent]);
  AssertNull('a new set replaces the old one', it.RightOf);
  AssertTrue('both centres', it.AlignHorizontalCenterWithPanel and it.AlignVerticalCenterWithPanel);
  AssertTrue('read back as one rule', p.GetRules(m) = [traCenterInParent]);
end;

procedure TTyRelativeRulesPanelTest.TestAnAxisWithoutRulesKeepsThePosition;
var p: TTyRelativePanel; c: TPanel;
begin
  p := MakePanel;
  c := Child(p, 7, 37, 40, 20);
  p.ControlCollection.ItemOf(c).AlignHorizontalCenterWithPanel := True;
  AssertEquals('centred across', (300 - 40) div 2, c.Left);
  AssertEquals('the top it was given', 37, c.Top);
end;

{ A child that sizes itself is not stretched: LCL's autosizing and the layout would size it in
  turn for ever (a shown form hung). }
procedure TTyRelativeRulesPanelTest.TestASelfSizingChildIsNotStretched;
var p: TTyRelativePanel; c: TPanel; it: TTyRelativePanelControlItem;
begin
  p := MakePanel;
  c := Child(p, 5, 5, 40, 20);
  c.AutoSize := True;
  it := p.ControlCollection.ItemOf(c);
  it.AlignLeftWithPanel := True;
  it.AlignRightWithPanel := True;
  AssertEquals('at the left edge', 0, c.Left);
  AssertEquals('its own width', 40, c.Width);
end;

procedure TTyRelativeRulesPanelTest.TestASiblingIsPlacedAgainstTheRealBox;
var p: TTyRelativePanel; a, c: TPanel; it: TTyRelativePanelControlItem;
begin
  p := MakePanel;
  a := Child(p, 0, 0, 60, 20);
  a.Constraints.MaxWidth := 100;
  c := Child(p, 0, 0, 30, 20);
  it := p.ControlCollection.ItemOf(a);
  it.AlignLeftWithPanel := True;
  it.AlignRightWithPanel := True;
  p.ControlCollection.ItemOf(c).RightOf := a;
  AssertEquals('the stretch stops at MaxWidth', 100, a.Width);
  AssertEquals('the sibling sits next to it', 100 + 10, c.Left);
end;

procedure TTyRelativeRulesPanelTest.TestARuleWithoutASiblingIsKept;
var p: TTyRelativePanel; c: TPanel;
begin
  p := MakePanel;
  c := Child(p, 7, 9, 40, 20);
  p.SetRules(c, [trRightOf]);
  AssertTrue('read back', p.GetRules(c) = [trRightOf]);
  AssertEquals('counted', 1, p.RuledChildCount);
  AssertEquals('and the child stays where it is', 7, c.Left);
end;

procedure TTyRelativeRulesPanelTest.TestASiblingWithoutRulesIsObeyed;
var p: TTyRelativePanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 40, 60, 20);
  b := Child(p, 0, 0, 60, 20);
  p.SetRules(b, [trRightOf], a);
  AssertEquals('right of a sibling that has no rules of its own', 50 + 60 + 10, b.Left);
end;

procedure TTyRelativeRulesPanelTest.TestTheRulesBeatAChildsAlign;
var p: TTyRelativePanel; c: TPanel;
begin
  p := MakePanel;
  c := Child(p, 10, 10, 60, 20);
  p.SetRules(c, [traAlignParentRight, traAlignParentBottom]);
  c.Align := alClient;
  p.PerformLayout;
  AssertEquals('the rules place it, as in VCL: right', 300 - 60, c.Left);
  AssertEquals('bottom', 200 - 20, c.Top);
  AssertEquals('its own width', 60, c.Width);
end;

procedure TTyRelativeRulesPanelTest.TestADroppedChildLosesItsAnchors;
var p: TTyRelativePanel; c: TPanel;
begin
  p := MakePanel;
  c := Child(p, 0, 0, 40, 20);
  AssertTrue('no anchors, as VCL''s TRelativePanel gives it', c.Anchors = []);
end;

{ A shown form with an AutoSize panel: LCL's autosizing used to move the children to the
  top-left, the rules moved them back, and LCL raised "ChangeBounds loop detected". }
function TTyRelativeRulesPanelTest.AutoPanel(out AChild: TPanel): TTyRelativePanel;
begin
  FForm.SetBounds(0, 0, 500, 400);
  FForm.Show;
  Result := MakePanel;
  AChild := Child(Result, 10, 10, 60, 20);
end;

procedure TTyRelativeRulesPanelTest.TestAutoSizeWithAChildOnTheRight;
var p: TTyRelativePanel; c: TPanel;
begin
  p := AutoPanel(c);
  p.SetRules(c, [traAlignParentRight, traAlignParentTop]);
  p.AutoSize := True;
  Application.ProcessMessages;
  AssertEquals('the panel takes the child''s size', 60, p.Width);
  AssertEquals('the child against the right edge', 0, c.Left);
  AssertEquals('at the top', 0, c.Top);
end;

procedure TTyRelativeRulesPanelTest.TestAutoSizeOnTopKeepsTheChildAtTheRight;
var p: TTyRelativePanel; c: TPanel;
begin
  p := AutoPanel(c);
  p.Align := alTop;
  p.SetRules(c, [traAlignParentRight, traAlignParentTop]);
  p.AutoSize := True;
  Application.ProcessMessages;
  AssertEquals('the parent stretches the panel width', FForm.ClientWidth, p.Width);
  AssertEquals('the panel takes the child height', c.Height, p.Height);
  AssertEquals('the child stays at the right edge', p.ClientWidth, c.Left + c.Width);
end;

procedure TTyRelativeRulesPanelTest.TestAutoSizeWithAChildAtTheBottom;
var p: TTyRelativePanel; c: TPanel;
begin
  p := AutoPanel(c);
  p.SetRules(c, [traAlignParentBottom, traAlignParentLeft]);
  p.AutoSize := True;
  Application.ProcessMessages;
  AssertEquals('the panel takes the child''s height', 20, p.Height);
  AssertEquals('the child against the bottom', 0, c.Top);
end;

procedure TTyRelativeRulesPanelTest.TestAutoSizeWithACentredChild;
var p: TTyRelativePanel; c: TPanel;
begin
  p := AutoPanel(c);
  p.SetRules(c, [traCenterInParent]);
  p.AutoSize := True;
  Application.ProcessMessages;
  AssertEquals('the panel takes the child''s width', 60, p.Width);
  AssertEquals('centred: at the left', 0, c.Left);
end;

procedure TTyRelativeRulesPanelTest.TestAChildWithoutRulesIsLeftAlone;
var p: TTyRelativePanel; a, c: TPanel;
begin
  p := MakePanel;
  a := Child(p, 0, 0, 40, 20);
  c := Child(p, 33, 44, 40, 20);
  p.ControlCollection.ItemOf(a).AlignRightWithPanel := True;
  AssertEquals('left', 33, c.Left);
  AssertEquals('top', 44, c.Top);
end;

procedure TTyRelativeRulesPanelTest.TestAChildTakenOffKeepsItsItem;
var p: TTyRelativePanel; c: TPanel; other: TPanel;
begin
  p := MakePanel;
  c := Child(p, 0, 0, 40, 20);
  p.ControlCollection.ItemOf(c).AlignRightWithPanel := True;
  other := Child(FForm, 0, 0, 100, 100);
  c.Parent := other;
  AssertEquals('the item stays', 1, p.ControlCollection.Count);
  c.Left := 3;
  p.PerformLayout;
  AssertEquals('and does nothing in the other parent', 3, c.Left);
  c.Parent := p;
  AssertEquals('still one item', 1, p.ControlCollection.Count);
  AssertEquals('back, the rule applies again', 260, c.Left);
end;

procedure TTyRelativeRulesPanelTest.TestControlIndex;
var p: TTyRelativePanel; a, c: TPanel;
begin
  p := MakePanel;
  a := Child(p, 0, 0, 40, 20);
  c := Child(p, 0, 0, 40, 20);
  AssertEquals('second', 1, p.GetControlIndex(c));
  p.SetControlIndex(c, 0);
  AssertEquals('moved first', 0, p.GetControlIndex(c));
  AssertEquals('the other one after it', 1, p.GetControlIndex(a));
end;

procedure TTyRelativeRulesPanelTest.TestItemsCannotBeAddedOrDeletedByHand;
var p: TTyRelativePanel;
begin
  p := MakePanel;
  Child(p, 0, 0, 40, 20);
  AssertFalse('no adding in the collection editor', p.ControlCollection.AllowAdd);
  AssertFalse('no deleting', p.ControlCollection.AllowDelete);
end;

{ ---- TTyRelativeRulesStreamTest ---- }

procedure TTyRelativeRulesStreamTest.TestRulesSurviveTheFormFile;
var
  src, dst: THostForm;
  ms: TMemoryStream;
  a, b, m: TPanel;
  it: TTyRelativePanelControlItem;
begin
  src := THostForm.CreateNew(nil);
  dst := THostForm.CreateNew(nil);
  ms := TMemoryStream.Create;
  try
    src.Name := 'HostForm1';
    src.Rel := TTyRelativePanel.Create(src);
    src.Rel.Name := 'Rel';
    src.Rel.Parent := src;
    src.Rel.StyleOverride := 'padding: 0px;';
    src.Rel.Spacing := 10;
    src.Rel.SetBounds(0, 0, 300, 200);
    a := TPanel.Create(src); a.Name := 'A'; a.SetBounds(0, 0, 50, 20); a.Parent := src.Rel;
    b := TPanel.Create(src); b.Name := 'B'; b.SetBounds(0, 0, 40, 20); b.Parent := src.Rel;
    m := TPanel.Create(src); m.Name := 'M'; m.SetBounds(0, 0, 5, 20); m.Parent := src.Rel;
    src.Rel.ControlCollection.ItemOf(b).AlignRightWithPanel := True;
    it := src.Rel.ControlCollection.ItemOf(m);
    it.AlignLeftWith := a;
    it.AlignRightWith := b;
    it.AlignBottomWithPanel := True;
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertEquals('three items, none doubled', 3, dst.Rel.ControlCollection.Count);
    m := dst.FindComponent('M') as TPanel;
    it := dst.Rel.ControlCollection.ItemOf(m);
    AssertNotNull('M has its item', it);
    AssertSame('AlignLeftWith read back', dst.FindComponent('A'), it.AlignLeftWith);
    AssertSame('AlignRightWith read back', dst.FindComponent('B'), it.AlignRightWith);
    AssertTrue('a panel rule read back', it.AlignBottomWithPanel);
    AssertFalse('an unset one stays unset', it.AlignTopWithPanel);
    AssertEquals('laid out after loading: stretched from A''s left', 0, m.Left);
    AssertEquals('...to B''s right', 300, m.Left + m.Width);
  finally
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

procedure TTyRelativeRulesStreamTest.TestAFormWithoutItemsGetsThem;
var
  f: THostForm;
  src: TStringStream;
  bin: TMemoryStream;
begin
  f := THostForm.CreateNew(nil);
  src := TStringStream.Create(
    'object HostForm1: THostForm' + LineEnding +
    '  object Rel: TTyRelativePanel' + LineEnding +
    '    object P1: TPanel' + LineEnding +
    '    end' + LineEnding +
    '    object P2: TPanel' + LineEnding +
    '    end' + LineEnding +
    '  end' + LineEnding +
    'end');
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(src, bin);
    bin.Position := 0;
    bin.ReadComponent(f);
    AssertEquals('every child got an item', 2, f.Rel.ControlCollection.Count);
    AssertSame('in the order read', f.FindComponent('P1'), f.Rel.ControlCollection[0].Control);
  finally
    bin.Free;
    src.Free;
    f.Free;
  end;
end;

initialization
  RegisterClass(TTyRelativePanel);
  RegisterClass(TPanel);
  RegisterTest(TTyRelativeLayoutTest);
  RegisterTest(TTyRelativeRulesPanelTest);
  RegisterTest(TTyRelativeRulesStreamTest);
end.
