unit test.flowpanel;
{$mode objfpc}{$H+}
{ #470: TTyFlowPanel. The pure TyFlowLayout first, then the panel, then the form file. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, ExtCtrls, fpcunit, testregistry,
  tyControls.LayoutPanel, tyControls.FlowPanel, tyControls.StyleModel;
type
  TTyFlowLayoutTest = class(TTestCase)
  private
    function Items(const AData: array of Integer): TTyFlowItems;
    function Lay(const AItems: TTyFlowItems; AStyle: TFlowStyle = fsLeftRightTopBottom;
      AWrap: Boolean = True; ALayout: TTextLayout = tlTop; ASpacing: Integer = 0): TTyFlowPositions;
  published
    procedure TestOneLineLeftToRight;
    procedure TestTheNextChildThatDoesNotFitStartsALine;
    procedure TestAChildThatJustFitsStays;
    procedure TestWithoutAutoWrapOneLine;
    procedure TestForceBreaksEvenWithoutAutoWrap;
    procedure TestForbidKeepsTheLine;
    procedure TestAGluedRunWrapsTogether;
    procedure TestAvoidBreaksInsideARunLongerThanALine;
    procedure TestRightToLeft;
    procedure TestLinesFromTheBottom;
    procedure TestTopToBottomColumns;
    procedure TestFlowLayoutAcrossTheLine;
    procedure TestSpacingBetweenChildrenAndLines;
    procedure TestAChildWiderThanTheLineSitsAlone;
    procedure TestExtent;
    procedure TestEmpty;
  end;

  TTyFlowPanelTest = class(TTestCase)
  private
    FForm: TForm;
    function MakePanel(AW: Integer = 200; AH: Integer = 100): TTyFlowPanel;
    function Child(AP: TWinControl; AW, AH: Integer): TPanel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTypeKeyHangsUnderThePanel;
    procedure TestDefaults;
    procedure TestChildrenFlowInListOrder;
    procedure TestControlIndexChangesTheOrder;
    procedure TestWrapAfterForce;
    procedure TestAutoWrapOff;
    procedure TestFlowStyleRightToLeft;
    procedure TestBorderSpacingSpacesTheChildren;
    procedure TestSpacingIsATokenInStyleOverride;
    procedure TestTheThemePaddingInsetsTheChildren;
    procedure TestAResizedChildMovesTheOthers;
    procedure TestAFreedChildLeavesTheList;
    procedure TestAChildTakenOffLeavesTheList;
    procedure TestAnInvisibleChildTakesNoRoom;
    procedure TestADroppedChildLosesItsAlign;
    procedure TestAutoSizeRightToLeftOnTop;
    procedure TestPreferredSizeFitsTheLines;
    procedure TestPreferredSizeFollowsAutoWrapWhenNothingMoves;
    procedure TestDraggedInTheDesignerTakesItsPlace;
    procedure TestScaledInTheDesignerKeepsTheOrder;
    procedure TestItemsCannotBeAddedOrDeletedByHand;
  end;

  TTyFlowPanelStreamTest = class(TTestCase)
  published
    procedure TestListOrderAndWrapAfterSurviveTheFormFile;
    procedure TestAFormWithoutAListFlowsInChildOrder;
    procedure TestAnLclFlowPanelFormReads;
  end;

implementation

type
  THostForm = class(TForm)
  published
    Flow: TTyFlowPanel;
  end;

  TFlowAccess = class(TTyFlowPanel)
  public
    procedure BeDesigning;
    procedure ChildMoved(AChild: TControl);
    function TypeKey: string;
  end;

procedure TFlowAccess.BeDesigning;
begin
  SetDesigning(True, False);
end;

procedure TFlowAccess.ChildMoved(AChild: TControl);
var r: TRect;
begin
  r := ClientRect;
  AlignControls(AChild, r);
end;

function TFlowAccess.TypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

{ ---- TTyFlowLayoutTest ---- }

{ Triples: Width, Height, Ord(WrapAfter). }
function TTyFlowLayoutTest.Items(const AData: array of Integer): TTyFlowItems;
var i: Integer;
begin
  Result := nil;
  SetLength(Result, Length(AData) div 3);
  for i := 0 to High(Result) do
  begin
    Result[i].Width := AData[i * 3];
    Result[i].Height := AData[i * 3 + 1];
    Result[i].WrapAfter := TWrapAfter(AData[i * 3 + 2]);
  end;
end;

function TTyFlowLayoutTest.Lay(const AItems: TTyFlowItems; AStyle: TFlowStyle; AWrap: Boolean;
  ALayout: TTextLayout; ASpacing: Integer): TTyFlowPositions;
var ext: TSize;
begin
  Result := TyFlowLayout(AItems, Rect(10, 20, 210, 220), AStyle, AWrap, ALayout, ASpacing, ext);
end;

procedure TTyFlowLayoutTest.TestOneLineLeftToRight;
var p: TTyFlowPositions;
begin
  p := Lay(Items([50, 20, 0, 50, 20, 0, 50, 20, 0]), fsLeftRightTopBottom, True, tlTop, 5);
  AssertEquals('first at the left', 10, p[0].X);
  AssertEquals('second after a gap', 65, p[1].X);
  AssertEquals('third', 120, p[2].X);
  AssertEquals('all on the first line', 20, p[2].Y);
end;

procedure TTyFlowLayoutTest.TestTheNextChildThatDoesNotFitStartsALine;
var p: TTyFlowPositions;
begin
  p := Lay(Items([60, 20, 0, 60, 30, 0, 60, 20, 0, 60, 20, 0]));
  AssertEquals('three fit (180 of 200)', 130, p[2].X);
  AssertEquals('the fourth starts a line', 10, p[3].X);
  AssertEquals('under the tallest of the first', 20 + 30, p[3].Y);
end;

procedure TTyFlowLayoutTest.TestAChildThatJustFitsStays;
var p: TTyFlowPositions;
begin
  p := Lay(Items([100, 20, 0, 100, 20, 0]));
  AssertEquals('a child that ends exactly at the edge stays', 110, p[1].X);
  AssertEquals('on the first line', 20, p[1].Y);
end;

procedure TTyFlowLayoutTest.TestWithoutAutoWrapOneLine;
var p: TTyFlowPositions;
begin
  p := Lay(Items([90, 20, 0, 90, 20, 0, 90, 20, 0]), fsLeftRightTopBottom, False);
  AssertEquals('runs past the edge', 190, p[2].X);
  AssertEquals('on one line', 20, p[2].Y);
end;

procedure TTyFlowLayoutTest.TestForceBreaksEvenWithoutAutoWrap;
var p: TTyFlowPositions;
begin
  p := Lay(Items([30, 20, Ord(waForce), 30, 20, 0]), fsLeftRightTopBottom, False);
  AssertEquals('a new line after waForce', 10, p[1].X);
  AssertEquals('below', 40, p[1].Y);
end;

procedure TTyFlowLayoutTest.TestForbidKeepsTheLine;
var p: TTyFlowPositions;
begin
  p := Lay(Items([150, 20, Ord(waForbid), 150, 20, 0]));
  AssertEquals('stays after waForbid, past the edge', 160, p[1].X);
  AssertEquals('on the first line', 20, p[1].Y);
end;

procedure TTyFlowLayoutTest.TestAGluedRunWrapsTogether;
var p: TTyFlowPositions;
begin
  { X 100, then A 50 (waAvoid) glued to B 80: A alone would fit (150), A+B would not (230), so
    the run starts the next line. }
  p := Lay(Items([100, 20, 0, 50, 20, Ord(waAvoid), 80, 20, 0]));
  AssertEquals('A starts the next line', 10, p[1].X);
  AssertEquals('A below', 40, p[1].Y);
  AssertEquals('B stays with A', 60, p[2].X);
  AssertEquals('B on A''s line', 40, p[2].Y);
end;

procedure TTyFlowLayoutTest.TestAvoidBreaksInsideARunLongerThanALine;
var p: TTyFlowPositions;
begin
  { A run of 120 + 120 glued by waAvoid is longer than the line: it breaks inside after all. }
  p := Lay(Items([120, 20, Ord(waAvoid), 120, 20, 0]));
  AssertEquals('the second goes to the next line', 10, p[1].X);
  AssertEquals('below', 40, p[1].Y);
end;

procedure TTyFlowLayoutTest.TestRightToLeft;
var p: TTyFlowPositions;
begin
  p := Lay(Items([50, 20, 0, 50, 20, 0]), fsRightLeftTopBottom);
  AssertEquals('first against the right', 210 - 50, p[0].X);
  AssertEquals('second to its left', 210 - 100, p[1].X);
end;

procedure TTyFlowLayoutTest.TestLinesFromTheBottom;
var p: TTyFlowPositions;
begin
  p := Lay(Items([150, 20, 0, 150, 30, 0]), fsLeftRightBottomTop);
  AssertEquals('the first line at the bottom', 220 - 20, p[0].Y);
  AssertEquals('the next above it', 220 - 20 - 30, p[1].Y);
  AssertEquals('both from the left', 10, p[1].X);
end;

procedure TTyFlowLayoutTest.TestTopToBottomColumns;
var p: TTyFlowPositions;
begin
  p := Lay(Items([30, 120, 0, 40, 60, 0, 20, 50, 0]), fsTopBottomLeftRight);
  AssertEquals('down the first column', 20 + 120, p[1].Y);
  AssertEquals('same column', 10, p[1].X);
  AssertEquals('the third starts a column', 20, p[2].Y);
  AssertEquals('right of the widest of the first', 10 + 40, p[2].X);
end;

procedure TTyFlowLayoutTest.TestFlowLayoutAcrossTheLine;
var p: TTyFlowPositions;
begin
  p := Lay(Items([30, 20, 0, 30, 40, 0]), fsLeftRightTopBottom, True, tlCenter);
  AssertEquals('centred in a 40 line', 20 + 10, p[0].Y);
  p := Lay(Items([30, 20, 0, 30, 40, 0]), fsLeftRightTopBottom, True, tlBottom);
  AssertEquals('at the bottom of the line', 20 + 20, p[0].Y);
  AssertEquals('the tall one fills it', 20, p[1].Y);
end;

procedure TTyFlowLayoutTest.TestSpacingBetweenChildrenAndLines;
var p: TTyFlowPositions;
begin
  p := Lay(Items([95, 20, 0, 95, 20, 0, 50, 20, 0]), fsLeftRightTopBottom, True, tlTop, 10);
  AssertEquals('a gap on the line', 10 + 95 + 10, p[1].X);
  AssertEquals('a gap between lines', 20 + 20 + 10, p[2].Y);
end;

procedure TTyFlowLayoutTest.TestAChildWiderThanTheLineSitsAlone;
var p: TTyFlowPositions;
begin
  p := Lay(Items([20, 20, 0, 300, 20, 0, 20, 20, 0]));
  AssertEquals('the wide one starts a line', 10, p[1].X);
  AssertEquals('on line two', 40, p[1].Y);
  AssertEquals('the next one does not join it', 60, p[2].Y);
end;

procedure TTyFlowLayoutTest.TestExtent;
var ext: TSize;
begin
  TyFlowLayout(Items([60, 20, 0, 60, 30, 0, 60, 20, 0, 60, 25, 0]), Rect(0, 0, 200, 100),
    fsLeftRightTopBottom, True, tlTop, 4, ext);
  AssertEquals('the longest line', 60 * 3 + 8, ext.cx);
  AssertEquals('the lines with a gap', 30 + 4 + 25, ext.cy);
end;

procedure TTyFlowLayoutTest.TestEmpty;
var ext: TSize;
begin
  AssertEquals('nothing to place', 0, Length(TyFlowLayout(nil, Rect(0, 0, 10, 10),
    fsLeftRightTopBottom, True, tlTop, 0, ext)));
  AssertEquals('no extent', 0, ext.cx);
end;

{ ---- TTyFlowPanelTest ---- }

procedure TTyFlowPanelTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TTyFlowPanelTest.TearDown;
begin
  FForm.Free;
end;

function TTyFlowPanelTest.MakePanel(AW, AH: Integer): TTyFlowPanel;
begin
  Result := TTyFlowPanel.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.StyleOverride := 'padding: 0px;';
  Result.SetBounds(0, 0, AW, AH);
end;

function TTyFlowPanelTest.Child(AP: TWinControl; AW, AH: Integer): TPanel;
begin
  Result := TPanel.Create(FForm);
  Result.SetBounds(0, 0, AW, AH);
  Result.Parent := AP;
end;

procedure TTyFlowPanelTest.TestTypeKeyHangsUnderThePanel;
var p: TFlowAccess;
begin
  p := TFlowAccess.Create(FForm);
  AssertEquals('its own key', 'TyFlowPanel', p.TypeKey);
  AssertEquals('drawn as a panel where a theme does not name it', 'TyPanel',
    TyTypeKeyParent('TyFlowPanel'));
end;

procedure TTyFlowPanelTest.TestDefaults;
var p: TTyFlowPanel;
begin
  p := TTyFlowPanel.Create(FForm);
  AssertTrue('left to right, top to bottom', p.FlowStyle = fsLeftRightTopBottom);
  AssertTrue('wraps', p.AutoWrap);
  AssertTrue('lines start at the top', p.FlowLayout = tlTop);
  AssertEquals('spacing from the theme', -1, p.Spacing);
  AssertEquals('an empty list', 0, p.ControlList.Count);
end;

procedure TTyFlowPanelTest.TestChildrenFlowInListOrder;
var p: TTyFlowPanel; a, b, c: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  c := Child(p, 50, 30);
  AssertEquals('three entries', 3, p.ControlList.Count);
  AssertSame('in the order dropped', c, p.ControlList[2].Control);
  AssertEquals('a', 0, a.Left);
  AssertEquals('b', 50, b.Left);
  AssertEquals('c', 100, c.Left);
  AssertEquals('one line', 0, c.Top);
end;

procedure TTyFlowPanelTest.TestControlIndexChangesTheOrder;
var p: TTyFlowPanel; a, b, c: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  c := Child(p, 50, 20);
  p.SetControlIndex(c, 0);
  AssertEquals('c first now', 0, c.Left);
  AssertEquals('a after it', 50, a.Left);
  AssertEquals('b last', 100, b.Left);
  AssertEquals('the list says so', 0, p.GetControlIndex(c));
end;

procedure TTyFlowPanelTest.TestWrapAfterForce;
var p: TTyFlowPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  p.ControlList[0].WrapAfter := waForce;
  AssertEquals('b starts a line', 0, b.Left);
  AssertEquals('under a', 20, b.Top);
  if a = nil then ;
end;

procedure TTyFlowPanelTest.TestAutoWrapOff;
var p: TTyFlowPanel; c: TPanel;
begin
  p := MakePanel(100, 100);
  Child(p, 60, 20);
  c := Child(p, 60, 20);
  AssertEquals('wrapped', 20, c.Top);
  p.AutoWrap := False;
  AssertEquals('one line', 0, c.Top);
  AssertEquals('past the edge', 60, c.Left);
end;

procedure TTyFlowPanelTest.TestFlowStyleRightToLeft;
var p: TTyFlowPanel; a: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  p.FlowStyle := fsRightLeftTopBottom;
  AssertEquals('against the right', 150, a.Left);
end;

procedure TTyFlowPanelTest.TestBorderSpacingSpacesTheChildren;
var p: TTyFlowPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  a.BorderSpacing.Around := 4;
  AssertEquals('a inside its spacing', 4, a.Left);
  AssertEquals('a from the top', 4, a.Top);
  AssertEquals('b after a and its spacing', 58, b.Left);
end;

procedure TTyFlowPanelTest.TestSpacingIsATokenInStyleOverride;
var p: TTyFlowPanel; b: TPanel;
begin
  p := MakePanel;
  Child(p, 50, 20);
  b := Child(p, 50, 20);
  p.Spacing := 6;
  AssertEquals('read back', 6, p.Spacing);
  AssertTrue('written as the token', Pos('--flowpanel-spacing: 6px', p.StyleOverride) > 0);
  AssertEquals('the gap', 56, b.Left);
  p.Spacing := -1;
  AssertEquals('back to the theme', -1, p.Spacing);
  AssertEquals('no token left', 0, Pos('--flowpanel-spacing', p.StyleOverride));
  AssertEquals('the theme''s gap (none)', 50, b.Left);
  p.StyleOverride := p.StyleOverride + ' --flowpanel-spacing: 3px;';
  AssertEquals('a token written by hand is the property', 3, p.Spacing);
end;

procedure TTyFlowPanelTest.TestTheThemePaddingInsetsTheChildren;
var p: TTyFlowPanel; a: TPanel; probe: TTyFlowPanel; r: TRect;
begin
  p := TTyFlowPanel.Create(FForm);
  p.Parent := FForm;
  p.Font.PixelsPerInch := 96;
  p.SetBounds(0, 0, 200, 100);
  a := Child(p, 50, 20);
  probe := p;
  r := probe.ClientRect;
  AssertTrue('the shipped theme pads the panel', a.Left > 0);
  AssertEquals('the same inset on both axes', a.Left, a.Top);
  p.StyleOverride := 'padding: 3px;';
  AssertEquals('the padding is the theme''s to change', 3, a.Left);
  if r.Left = 0 then ;
end;

procedure TTyFlowPanelTest.TestAResizedChildMovesTheOthers;
var p: TTyFlowPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  a.Width := 80;
  AssertEquals('the next one moves at once', 80, b.Left);
end;

procedure TTyFlowPanelTest.TestAFreedChildLeavesTheList;
var p: TTyFlowPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  a.Free;
  AssertEquals('one entry left', 1, p.ControlList.Count);
  AssertEquals('b moves up', 0, b.Left);
end;

procedure TTyFlowPanelTest.TestAChildTakenOffLeavesTheList;
var p: TTyFlowPanel; a: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  Child(p, 50, 20);
  a.Parent := FForm;
  AssertEquals('one entry left', 1, p.ControlList.Count);
  a.Parent := p;
  AssertEquals('back at the end', 1, p.GetControlIndex(a));
end;

procedure TTyFlowPanelTest.TestAnInvisibleChildTakesNoRoom;
var p: TTyFlowPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  a.Visible := False;
  AssertEquals('b takes a''s place', 0, b.Left);
end;

procedure TTyFlowPanelTest.TestADroppedChildLosesItsAlign;
var p: TTyFlowPanel; a: TPanel;
begin
  p := MakePanel;
  a := TPanel.Create(FForm);
  a.Align := alClient;
  a.Parent := p;
  AssertTrue('the panel places it: no Align', a.Align = alNone);
  AssertTrue('and no anchors, as LCL''s TFlowPanel gives it', a.Anchors = []);
end;

{ A shown form, an AutoSize panel on top flowing right to left: LCL's autosizing used to move the
  children to the left, the layout moved them back, and LCL raised "ChangeBounds loop detected".
  LCL's own TFlowPanel lays this out; so must this one. }
procedure TTyFlowPanelTest.TestAutoSizeRightToLeftOnTop;
var p: TTyFlowPanel; a, b, c: TPanel;
begin
  FForm.SetBounds(0, 0, 800, 400);
  FForm.Show;
  p := MakePanel(300, 100);
  p.FlowStyle := fsRightLeftTopBottom;
  a := Child(p, 50, 25);
  b := Child(p, 50, 35);
  c := Child(p, 50, 45);
  p.Align := alTop;
  p.AutoSize := True;
  Application.ProcessMessages;
  AssertEquals('as wide as the form', FForm.ClientWidth, p.Width);
  AssertEquals('as tall as the tallest child', 45, p.Height);
  AssertEquals('the first at the right', p.Width - 50, a.Left);
  AssertEquals('the second before it', p.Width - 100, b.Left);
  AssertEquals('the third before that', p.Width - 150, c.Left);
end;

procedure TTyFlowPanelTest.TestPreferredSizeFitsTheLines;
var p: TTyFlowPanel; w, h: Integer;
begin
  p := MakePanel(130, 50);
  Child(p, 60, 20);
  Child(p, 60, 30);
  Child(p, 40, 20);
  w := 0;
  h := 0;
  p.GetPreferredSize(w, h, True, True);
  AssertEquals('as wide as the widest child (the lines wrap)', 60, w);
  AssertEquals('as tall as the lines at its width', 30 + 20, h);
  p.AutoWrap := False;
  p.GetPreferredSize(w, h, True, True);
  AssertEquals('without wrapping: the one line', 160, w);
  AssertEquals('one line tall', 30, h);
end;

{ The children fit on one line either way, so switching AutoWrap moves none of them -- nothing
  but the panel itself can tell LCL that the size it asks for changed. }
procedure TTyFlowPanelTest.TestPreferredSizeFollowsAutoWrapWhenNothingMoves;
var p: TTyFlowPanel; w, h: Integer;
begin
  p := MakePanel(300, 50);
  Child(p, 60, 20);
  Child(p, 40, 20);
  w := 0;
  h := 0;
  p.GetPreferredSize(w, h, True, True);
  AssertEquals('wrapping: the widest child', 60, w);
  p.AutoWrap := False;
  p.GetPreferredSize(w, h, True, True);
  AssertEquals('one line: both children', 100, w);
end;

procedure TTyFlowPanelTest.TestDraggedInTheDesignerTakesItsPlace;
var p: TFlowAccess; a, b, c: TPanel;
begin
  p := TFlowAccess.Create(FForm);
  p.Parent := FForm;
  p.Font.PixelsPerInch := 96;
  p.StyleOverride := 'padding: 0px;';
  p.SetBounds(0, 0, 300, 100);
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  c := Child(p, 50, 20);
  p.BeDesigning;
  a.SetBounds(110, 0, 50, 20);   // dragged right of c's middle
  p.ChildMoved(a);
  AssertEquals('a goes after c', 2, p.GetControlIndex(a));
  AssertEquals('b first now', 0, b.Left);
  AssertEquals('a last', 100, a.Left);
  c.SetBounds(-15, 0, 50, 20);   // dragged so its middle is over b's left half
  p.ChildMoved(c);
  AssertEquals('c goes before b', 0, p.GetControlIndex(c));
  a.Width := 70;                 // grown in place: keeps its turn
  p.ChildMoved(a);
  AssertEquals('a keeps its place', 2, p.GetControlIndex(a));
end;

{ LCL scaling a form read at another PPI moves every child: that is no drag. }
procedure TTyFlowPanelTest.TestScaledInTheDesignerKeepsTheOrder;
var p: TFlowAccess; a, b, c: TPanel;
begin
  p := TFlowAccess.Create(FForm);
  p.Parent := FForm;
  p.Font.PixelsPerInch := 96;
  p.StyleOverride := 'padding: 0px;';
  p.SetBounds(0, 0, 300, 100);
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  c := Child(p, 50, 20);
  p.BeDesigning;
  p.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 192, p.Width, p.Width * 2);
  AssertEquals('a first', 0, p.GetControlIndex(a));
  AssertEquals('b second', 1, p.GetControlIndex(b));
  AssertEquals('c third', 2, p.GetControlIndex(c));
end;

procedure TTyFlowPanelTest.TestItemsCannotBeAddedOrDeletedByHand;
var p: TTyFlowPanel;
begin
  p := MakePanel;
  Child(p, 50, 20);
  AssertFalse('no adding', p.ControlList.AllowAdd);
  AssertFalse('no deleting', p.ControlList.AllowDelete);
  AssertFalse('an item: no adding', p.ControlList[0].AllowAdd);
end;

{ ---- TTyFlowPanelStreamTest ---- }

procedure TTyFlowPanelStreamTest.TestListOrderAndWrapAfterSurviveTheFormFile;
var
  src, dst: THostForm;
  ms: TMemoryStream;
  a, b, c: TPanel;
begin
  src := THostForm.CreateNew(nil);
  dst := THostForm.CreateNew(nil);
  ms := TMemoryStream.Create;
  try
    src.Name := 'HostForm1';
    src.Flow := TTyFlowPanel.Create(src);
    src.Flow.Name := 'Flow';
    src.Flow.Parent := src;
    src.Flow.StyleOverride := 'padding: 0px;';
    src.Flow.SetBounds(0, 0, 300, 100);
    a := TPanel.Create(src); a.Name := 'A'; a.SetBounds(0, 0, 50, 20); a.Parent := src.Flow;
    b := TPanel.Create(src); b.Name := 'B'; b.SetBounds(0, 0, 50, 20); b.Parent := src.Flow;
    c := TPanel.Create(src); c.Name := 'C'; c.SetBounds(0, 0, 50, 20); c.Parent := src.Flow;
    src.Flow.SetControlIndex(c, 0);
    src.Flow.ControlList[1].WrapAfter := waForce;   // after A
    src.Flow.Spacing := 5;
    src.Flow.FlowLayout := tlCenter;
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    AssertEquals('three entries', 3, dst.Flow.ControlList.Count);
    AssertSame('C first', dst.FindComponent('C'), dst.Flow.ControlList[0].Control);
    AssertSame('A second', dst.FindComponent('A'), dst.Flow.ControlList[1].Control);
    AssertTrue('WrapAfter read back', dst.Flow.ControlList[1].WrapAfter = waForce);
    AssertEquals('Spacing read back (through StyleOverride)', 5, dst.Flow.Spacing);
    AssertTrue('FlowLayout read back', dst.Flow.FlowLayout = tlCenter);
    AssertEquals('laid out after loading: B under the line', 20 + 5,
      (dst.FindComponent('B') as TPanel).Top);
    AssertEquals('A after C', 55, (dst.FindComponent('A') as TPanel).Left);
  finally
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

procedure TTyFlowPanelStreamTest.TestAFormWithoutAListFlowsInChildOrder;
var
  f: THostForm;
  src: TStringStream;
  bin: TMemoryStream;
begin
  f := THostForm.CreateNew(nil);
  src := TStringStream.Create(
    'object HostForm1: THostForm' + LineEnding +
    '  object Flow: TTyFlowPanel' + LineEnding +
    '    Width = 300' + LineEnding +
    '    Height = 100' + LineEnding +
    '    StyleOverride = ''padding: 0px;''' + LineEnding +
    '    object P1: TPanel' + LineEnding +
    '      Width = 40' + LineEnding +
    '      Height = 20' + LineEnding +
    '    end' + LineEnding +
    '    object P2: TPanel' + LineEnding +
    '      Width = 40' + LineEnding +
    '      Height = 20' + LineEnding +
    '    end' + LineEnding +
    '  end' + LineEnding +
    'end');
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(src, bin);
    bin.Position := 0;
    bin.ReadComponent(f);
    AssertEquals('every child got an entry', 2, f.Flow.ControlList.Count);
    AssertSame('in child order', f.FindComponent('P1'), f.Flow.ControlList[0].Control);
    AssertEquals('and flows so', 40, (f.FindComponent('P2') as TPanel).Left);
  finally
    bin.Free;
    src.Free;
    f.Free;
  end;
end;

{ The ControlList as LCL's TFlowPanel writes it (ide/frames/componentpalette_options.lfm):
  every item with WrapAfter and Index. }
procedure TTyFlowPanelStreamTest.TestAnLclFlowPanelFormReads;
var
  f: THostForm;
  src: TStringStream;
  bin: TMemoryStream;
begin
  f := THostForm.CreateNew(nil);
  src := TStringStream.Create(
    'object HostForm1: THostForm' + LineEnding +
    '  object Flow: TTyFlowPanel' + LineEnding +
    '    Width = 300' + LineEnding +
    '    Height = 100' + LineEnding +
    '    StyleOverride = ''padding: 0px;''' + LineEnding +
    '    ControlList = <' + LineEnding +
    '      item' + LineEnding +
    '        Control = P2' + LineEnding +
    '        WrapAfter = waForce' + LineEnding +
    '        Index = 0' + LineEnding +
    '      end' + LineEnding +
    '      item' + LineEnding +
    '        Control = P1' + LineEnding +
    '        WrapAfter = waAuto' + LineEnding +
    '        Index = 1' + LineEnding +
    '      end>' + LineEnding +
    '    FlowLayout = tlTop' + LineEnding +
    '    FlowStyle = fsLeftRightTopBottom' + LineEnding +
    '    object P1: TPanel' + LineEnding +
    '      Width = 40' + LineEnding +
    '      Height = 20' + LineEnding +
    '    end' + LineEnding +
    '    object P2: TPanel' + LineEnding +
    '      Width = 40' + LineEnding +
    '      Height = 20' + LineEnding +
    '    end' + LineEnding +
    '  end' + LineEnding +
    'end');
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(src, bin);
    bin.Position := 0;
    bin.ReadComponent(f);
    AssertEquals('two entries', 2, f.Flow.ControlList.Count);
    AssertSame('the list''s order, not the children''s', f.FindComponent('P2'),
      f.Flow.ControlList[0].Control);
    AssertEquals('P2 first', 0, (f.FindComponent('P2') as TPanel).Left);
    AssertEquals('P1 on the next line (waForce)', 20, (f.FindComponent('P1') as TPanel).Top);
  finally
    bin.Free;
    src.Free;
    f.Free;
  end;
end;

initialization
  RegisterClass(TTyFlowPanel);
  RegisterClass(TPanel);
  RegisterTest(TTyFlowLayoutTest);
  RegisterTest(TTyFlowPanelTest);
  RegisterTest(TTyFlowPanelStreamTest);
end.
