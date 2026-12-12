unit test.pagescroller;
{$mode objfpc}{$H+}

{ #479: TTyPageScroller, VCL's TPageScroller.

  One child (Control) keeps its own length along the axis and is stretched across the other,
  Margin in. Themed arrows appear only at an end with more to show; a press steps and repeats,
  AutoScroll steps on hover, DragScroll while a drag passes over an arrow, the wheel steps too.
  Position is the offset (0..MaxPosition); OnScroll may change a step's length. The form has
  no handle: the arrows' mouse handlers are called directly, the timer's tick by hand. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms, LCLType, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Painter, tyControls.Base, tyControls.Panel,
  tyControls.PageScroller;

type
  TScrollerProbe = class(TTyPageScroller)
  public
    procedure Tick;
    function Wheel(ADelta: Integer): Boolean;
    function TypeKey: string;
  end;

  TArrowProbe = class(TTyPageScrollerArrow);

  TPageScrollerTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FPs: TScrollerProbe;
    FChild: TTyPanel;
    FDeltaTo: Integer;
    FSeenOrientation: TTyPageScrollerOrientation;
    FAsked: Integer;
    procedure Child(AW, AH: Integer);
    procedure OnScrollSet(Sender: TObject; Shift: TShiftState; X, Y: Integer;
      Orientation: TTyPageScrollerOrientation; var Delta: Integer);
    function LoadForm(const ABody: string): TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AFreshScrollerHasVclsDefaults;
    procedure TheFirstChildPutInIsTheControl;
    procedure AChildThatFitsHasNoArrows;
    procedure AnOverflowingChildShowsTheArrowThatHasMore;
    procedure TheChildIsStretchedAcrossNotAlong;
    procedure PositionMovesTheChildAndBothArrowsShow;
    procedure PositionIsClamped;
    procedure AStepIsTheToken;
    procedure OnScrollCanChangeTheStep;
    procedure PressingAnArrowStepsAndRepeatsUntilReleased;
    procedure TheRepeatStopsAtTheEnd;
    procedure HoveringScrollsOnlyWithAutoScroll;
    procedure ADragOverAnArrowScrollsWithDragScroll;
    procedure TheWheelScrolls;
    procedure VerticallyEverythingTurns;
    procedure MarginKeepsTheChildIn;
    procedure ButtonSizeIsAViewOfTheToken;
    procedure ButtonStatesFollowTheArrows;
    procedure FreeingTheControlLetsGo;
    procedure AFormCarriesTheControlAndThePosition;
  end;

implementation

{ TScrollerProbe }

procedure TScrollerProbe.Tick;
begin
  TimerTick(nil);
end;

function TScrollerProbe.Wheel(ADelta: Integer): Boolean;
begin
  Result := DoMouseWheel([], ADelta, Point(5, 5));
end;

function TScrollerProbe.TypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

{ TPageScrollerTest }

procedure TPageScrollerTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FCtl := TTyStyleController.Create(FForm);
  FPs := TScrollerProbe.Create(FForm);
  FPs.Parent := FForm;
  FPs.Controller := FCtl;
  FPs.Font.PixelsPerInch := 96;
  FPs.SetBounds(0, 0, 150, 45);
  FChild := nil;
  FDeltaTo := -1;
  FAsked := 0;
end;

procedure TPageScrollerTest.TearDown;
begin
  FForm.Free;
end;

procedure TPageScrollerTest.Child(AW, AH: Integer);
begin
  FChild := TTyPanel.Create(FForm);
  FChild.SetBounds(0, 0, AW, AH);
  FChild.Parent := FPs;
  FPs.UpdateScroller;
end;

procedure TPageScrollerTest.OnScrollSet(Sender: TObject; Shift: TShiftState; X, Y: Integer;
  Orientation: TTyPageScrollerOrientation; var Delta: Integer);
begin
  Inc(FAsked);
  FSeenOrientation := Orientation;
  if FDeltaTo >= 0 then Delta := FDeltaTo;
end;

function TPageScrollerTest.LoadForm(const ABody: string): TForm;
var
  txt: TStringStream;
  bin: TMemoryStream;
begin
  Result := TForm.CreateNew(nil);
  txt := TStringStream.Create('object F: TForm'#10 + ABody + 'end'#10);
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(Result);
  finally
    bin.Free;
    txt.Free;
  end;
end;

procedure TPageScrollerTest.AFreshScrollerHasVclsDefaults;
begin
  AssertEquals('own typeKey', 'TyPageScroller', FPs.TypeKey);
  AssertTrue('no control', FPs.Control = nil);
  AssertTrue('horizontal', FPs.Orientation = psoHorizontal);
  AssertFalse('no AutoScroll', FPs.AutoScroll);
  AssertTrue('DragScroll', FPs.DragScroll);
  AssertEquals('no margin', 0, FPs.Margin);
  AssertEquals('at the start', 0, FPs.Position);
  AssertEquals('12 px buttons, VCL''s size', 12, FPs.ButtonSize);
  AssertEquals('nothing to scroll', 0, FPs.MaxPosition);
end;

procedure TPageScrollerTest.TheFirstChildPutInIsTheControl;
var
  second: TTyPanel;
begin
  Child(100, 20);
  AssertTrue('the first child is the control', FPs.Control = FChild);
  second := TTyPanel.Create(FForm);
  second.Parent := FPs;
  AssertTrue('a second one does not take its place', FPs.Control = FChild);
end;

procedure TPageScrollerTest.AChildThatFitsHasNoArrows;
begin
  Child(100, 20);
  AssertEquals(0, FPs.MaxPosition);
  AssertFalse('no first arrow', FPs.Arrow(psbFirst).Visible);
  AssertFalse('no last arrow', FPs.Arrow(psbLast).Visible);
  AssertTrue(FPs.GetButtonState(psbLast) = pbsInvisible);
  AssertEquals('at the start', 0, FChild.Left);
end;

procedure TPageScrollerTest.AnOverflowingChildShowsTheArrowThatHasMore;
var
  a: TTyPageScrollerArrow;
begin
  Child(400, 20);
  AssertEquals('400 in 150', 250, FPs.MaxPosition);
  AssertFalse('nothing before the start', FPs.Arrow(psbFirst).Visible);
  a := FPs.Arrow(psbLast);
  AssertTrue('more after the end', a.Visible);
  AssertEquals('at the trailing edge', 150 - 12, a.Left);
  AssertEquals('ButtonSize wide', 12, a.Width);
  AssertEquals('the full height', 45, a.Height);
  AssertTrue('a triangle pointing on', a.GlyphKind = tgTriangleRight);
  AssertTrue(FPs.GetButtonState(psbLast) = pbsNormal);
end;

procedure TPageScrollerTest.TheChildIsStretchedAcrossNotAlong;
begin
  Child(400, 20);
  AssertEquals('its own length', 400, FChild.Width);
  AssertEquals('the scroller''s height', 45, FChild.Height);
  AssertEquals(0, FChild.Top);
end;

procedure TPageScrollerTest.PositionMovesTheChildAndBothArrowsShow;
begin
  Child(400, 20);
  FPs.Position := 100;
  AssertEquals(100, FPs.Position);
  AssertEquals('the child moved', -100, FChild.Left);
  AssertTrue('more before', FPs.Arrow(psbFirst).Visible);
  AssertTrue('and after', FPs.Arrow(psbLast).Visible);
  AssertEquals('the first arrow at the leading edge', 0, FPs.Arrow(psbFirst).Left);
  AssertTrue(FPs.Arrow(psbFirst).GlyphKind = tgTriangleLeft);
end;

procedure TPageScrollerTest.PositionIsClamped;
begin
  Child(400, 20);
  FPs.Position := 1000;
  AssertEquals('no further than the overflow', 250, FPs.Position);
  AssertEquals('the child''s end at the scroller''s', 150, FChild.Left + FChild.Width);
  AssertFalse('nothing more after', FPs.Arrow(psbLast).Visible);
  AssertTrue(FPs.Arrow(psbFirst).Visible);
  FPs.Position := -5;
  AssertEquals(0, FPs.Position);
end;

procedure TPageScrollerTest.AStepIsTheToken;
begin
  Child(400, 20);
  FPs.ScrollStep(psbLast);
  AssertEquals('--pagescroller-step', TyPageScrollerStepDef, FPs.Position);
  FPs.StyleOverride := '--pagescroller-step: 10px;';
  FPs.ScrollStep(psbLast);
  AssertEquals(TyPageScrollerStepDef + 10, FPs.Position);
  FPs.ScrollStep(psbFirst);
  AssertEquals('and back', TyPageScrollerStepDef, FPs.Position);
end;

procedure TPageScrollerTest.OnScrollCanChangeTheStep;
begin
  Child(400, 20);
  FPs.OnScroll := @OnScrollSet;
  FDeltaTo := 5;
  FPs.ScrollStep(psbLast);
  AssertEquals('asked', 1, FAsked);
  AssertTrue('told the axis', FSeenOrientation = psoHorizontal);
  AssertEquals('its step', 5, FPs.Position);
  FDeltaTo := 0;
  FPs.ScrollStep(psbLast);
  AssertEquals('0: no step', 5, FPs.Position);
end;

procedure TPageScrollerTest.PressingAnArrowStepsAndRepeatsUntilReleased;
var
  a: TArrowProbe;
begin
  Child(400, 20);
  a := TArrowProbe(FPs.Arrow(psbLast));
  a.MouseDown(mbLeft, [], 2, 2);
  AssertEquals('a press is a step', TyPageScrollerStepDef, FPs.Position);
  AssertTrue('and it goes on', FPs.Repeating = psrPress);
  AssertTrue('depressed', FPs.GetButtonState(psbLast) = pbsDepressed);
  FPs.Tick;
  AssertEquals('a tick is another', 2 * TyPageScrollerStepDef, FPs.Position);
  a.MouseUp(mbLeft, [], 2, 2);
  AssertTrue('let go: it stops', FPs.Repeating = psrNone);
  FPs.Tick;
  AssertEquals('no more steps', 2 * TyPageScrollerStepDef, FPs.Position);
end;

procedure TPageScrollerTest.TheRepeatStopsAtTheEnd;
var
  a: TArrowProbe;
  i: Integer;
begin
  Child(200, 20);   // 50 to go: three steps reach it
  a := TArrowProbe(FPs.Arrow(psbLast));
  a.MouseDown(mbLeft, [], 2, 2);
  for i := 1 to 5 do FPs.Tick;
  AssertEquals('at the end', 50, FPs.Position);
  AssertFalse('the arrow went', a.Visible);
  AssertTrue('and the repeat with it', FPs.Repeating = psrNone);
  a.MouseUp(mbLeft, [], 2, 2);
end;

procedure TPageScrollerTest.HoveringScrollsOnlyWithAutoScroll;
var
  a: TArrowProbe;
begin
  Child(400, 20);
  a := TArrowProbe(FPs.Arrow(psbLast));
  a.MouseEnter;
  AssertEquals('no AutoScroll: a hover does nothing', 0, FPs.Position);
  AssertTrue('but it is hot', FPs.GetButtonState(psbLast) = pbsHot);
  a.MouseLeave;
  FPs.AutoScroll := True;
  a.MouseEnter;
  AssertEquals('AutoScroll: it steps', TyPageScrollerStepDef, FPs.Position);
  AssertTrue(FPs.Repeating = psrHover);
  a.MouseLeave;
  AssertTrue('off the arrow: it stops', FPs.Repeating = psrNone);
end;

procedure TPageScrollerTest.ADragOverAnArrowScrollsWithDragScroll;
var
  a: TArrowProbe;
  accept: Boolean;
begin
  Child(400, 20);
  a := TArrowProbe(FPs.Arrow(psbLast));
  accept := True;
  a.DragOver(nil, 2, 2, dsDragEnter, accept);
  AssertFalse('nothing is dropped on an arrow', accept);
  AssertEquals('DragScroll: it steps', TyPageScrollerStepDef, FPs.Position);
  AssertTrue(FPs.Repeating = psrDrag);
  a.DragOver(nil, 2, 2, dsDragLeave, accept);
  AssertTrue('the drag left: it stops', FPs.Repeating = psrNone);
  FPs.DragScroll := False;
  a.DragOver(nil, 2, 2, dsDragMove, accept);
  AssertEquals('without DragScroll: nothing', TyPageScrollerStepDef, FPs.Position);
end;

procedure TPageScrollerTest.TheWheelScrolls;
begin
  Child(400, 20);
  AssertTrue('taken', FPs.Wheel(-120));
  AssertEquals('down: on', TyPageScrollerStepDef, FPs.Position);
  FPs.Wheel(120);
  AssertEquals('up: back', 0, FPs.Position);
end;

procedure TPageScrollerTest.VerticallyEverythingTurns;
begin
  FPs.Orientation := psoVertical;
  FPs.SetBounds(0, 0, 60, 100);
  Child(20, 300);
  AssertEquals(200, FPs.MaxPosition);
  AssertEquals('stretched across', 60, FChild.Width);
  AssertEquals('its own height', 300, FChild.Height);
  FPs.Position := 40;
  AssertEquals(-40, FChild.Top);
  AssertTrue(FPs.Arrow(psbFirst).GlyphKind = tgTriangleUp);
  AssertTrue(FPs.Arrow(psbLast).GlyphKind = tgTriangleDown);
  AssertEquals('the last arrow along the bottom', 100 - 12, FPs.Arrow(psbLast).Top);
  AssertEquals(60, FPs.Arrow(psbLast).Width);
end;

procedure TPageScrollerTest.MarginKeepsTheChildIn;
begin
  Child(400, 20);
  FPs.Margin := 5;
  AssertEquals(5, FChild.Left);
  AssertEquals(5, FChild.Top);
  AssertEquals(35, FChild.Height);
  AssertEquals('the margins count in the overflow', 410 - 150, FPs.MaxPosition);
end;

procedure TPageScrollerTest.ButtonSizeIsAViewOfTheToken;
begin
  Child(400, 20);
  FPs.ButtonSize := 20;
  AssertEquals('written into the override', '--pagescroller-button-size: 20px;', FPs.StyleOverride);
  AssertEquals(20, FPs.ButtonSize);
  AssertEquals('the arrow follows', 20, FPs.Arrow(psbLast).Width);
  FPs.ButtonSize := 12;
  AssertEquals('the theme''s value again: nothing of its own', '', FPs.StyleOverride);
  AssertFalse('never stored itself', IsStoredProp(FPs, 'ButtonSize'));
end;

procedure TPageScrollerTest.ButtonStatesFollowTheArrows;
begin
  Child(400, 20);
  FPs.Position := 50;
  AssertTrue(FPs.GetButtonState(psbFirst) = pbsNormal);
  FPs.Enabled := False;
  AssertTrue('disabled: grayed', FPs.GetButtonState(psbFirst) = pbsGrayed);
end;

procedure TPageScrollerTest.FreeingTheControlLetsGo;
begin
  Child(400, 20);
  FPs.Position := 50;
  FChild.Free;
  AssertTrue('gone', FPs.Control = nil);
  AssertEquals('back to the start', 0, FPs.Position);
  AssertFalse(FPs.Arrow(psbLast).Visible);
  AssertFalse(FPs.Arrow(psbFirst).Visible);
end;

procedure TPageScrollerTest.AFormCarriesTheControlAndThePosition;
var
  f: TForm;
  ps: TTyPageScroller;
begin
  f := LoadForm(
    '  object Ps: TTyPageScroller'#10 +
    '    Left = 0'#10'    Height = 45'#10'    Top = 0'#10'    Width = 150'#10 +
    '    Control = Inner'#10 +
    '    Position = 60'#10 +
    '    Margin = 2'#10 +
    '    object Inner: TTyPanel'#10 +
    '      Left = 0'#10'      Height = 20'#10'      Top = 0'#10'      Width = 400'#10 +
    '    end'#10 +
    '  end'#10);
  try
    ps := f.FindComponent('Ps') as TTyPageScroller;
    AssertTrue('the control', ps.Control = f.FindComponent('Inner'));
    AssertEquals('the position', 60, ps.Position);
    AssertEquals('the child placed by it', 2 - 60, ps.Control.Left);
  finally
    f.Free;
  end;
end;

initialization
  RegisterTest(TPageScrollerTest);
  RegisterClasses([TTyPageScroller, TTyPanel]);
end.
