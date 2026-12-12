unit test.scrollbox.range;
{$mode objfpc}{$H+}

{ #476: a scroll box's range set by hand, as the LCL's TControlScrollBar sets it.

  HorzScrollBar.Range / VertScrollBar.Range are how far the content reaches while AutoScroll
  is off, and setting one turns AutoScroll off; with AutoScroll on the range is measured from
  the children, as before. A box with no children and a Range is a canvas the application
  paints, moved by ScrollX / ScrollY. Position reads and writes the offset (applied after a
  form is read), Increment is one step of the wheel and the bar's arrows, Tracking whether the
  content follows a dragged thumb, Page the viewport's length. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Panel,
  tyControls.ScrollBar, tyControls.ScrollBox, test.scrollbox.bars;

type
  TScrollBoxRangeTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FBox: TBarsBox;
    function LoadForm(const ABody: string): TForm;
    function FormText(AComp: TComponent): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AFreshBoxMeasuresItsChildren;
    procedure SettingARangeTurnsAutoScrollOff;
    procedure AManualRangeScrollsABoxWithNoChildren;
    procedure PositionIsClampedToTheRange;
    procedure PositionReadsTheOffset;
    procedure AManualRangeLeavesTheChildrenOut;
    procedure AutoScrollBackOnMeasuresTheChildrenAgain;
    procedure PageIsTheViewport;
    procedure IncrementIsTheWheelStep;
    procedure IncrementZeroKeepsTheOldWheelStep;
    procedure IncrementIsTheArrowStep;
    procedure TrackingIsTheBarsLiveTracking;
    procedure RangeIsStoredOnlyWhileItIsInForce;
    procedure AFormCarriesTheRangeAndThePosition;
    procedure AFormSavedWithARangeReadsBack;
    procedure RangeAndIncrementScaleWithTheDpi;
    procedure AssigningCopiesAManualRange;
  end;

implementation

procedure TScrollBoxRangeTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 600, 400);
  FBox := TBarsBox.Create(FForm);
  FBox.Parent := FForm;
  FBox.Controller := FCtl;
  FBox.Font.PixelsPerInch := 96;
  FBox.SetBounds(0, 0, 300, 200);
  FBox.UpdateScrollRange;
end;

procedure TScrollBoxRangeTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

function TScrollBoxRangeTest.LoadForm(const ABody: string): TForm;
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

function TScrollBoxRangeTest.FormText(AComp: TComponent): string;
var
  bin: TMemoryStream;
  txt: TStringStream;
begin
  bin := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    bin.WriteComponent(AComp);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    Result := txt.DataString;
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure TScrollBoxRangeTest.AFreshBoxMeasuresItsChildren;
var
  c: TTyPanel;
begin
  AssertTrue('AutoScroll is on', FBox.AutoScroll);
  AssertEquals('no range of its own', 0, FBox.VertScrollBar.Range);
  c := TTyPanel.Create(FBox);
  c.Parent := FBox;
  c.SetBounds(0, 0, 100, 700);
  FBox.UpdateScrollRange;
  AssertEquals('the range is the child''s', 700, FBox.ContentHeight);
  AssertTrue('and the vertical bar shows', FBox.VShown);
end;

procedure TScrollBoxRangeTest.SettingARangeTurnsAutoScrollOff;
begin
  FBox.VertScrollBar.Range := 1000;
  AssertFalse('a range set by hand is the range', FBox.AutoScroll);
  AssertEquals('the content reaches it', 1000, FBox.ContentHeight);
  AssertEquals('Range reads back', 1000, FBox.VertScrollBar.Range);
end;

procedure TScrollBoxRangeTest.AManualRangeScrollsABoxWithNoChildren;
begin
  FBox.VertScrollBar.Range := 1000;
  FBox.HorzScrollBar.Range := 800;
  AssertTrue('the vertical bar shows', FBox.VShown);
  AssertTrue('and the horizontal one', FBox.HShown);
  FBox.VertScrollBar.Position := 400;
  FBox.HorzScrollBar.Position := 250;
  AssertEquals('the view moved down', 400, FBox.ScrollY);
  AssertEquals('and across', 250, FBox.ScrollX);
  AssertEquals('the bar''s thumb went with it', 400, FBox.VBar.Position);
  FBox.Wheel(-120);
  AssertTrue('the wheel scrolls it too', FBox.ScrollY > 400);
end;

procedure TScrollBoxRangeTest.PositionIsClampedToTheRange;
begin
  FBox.VertScrollBar.Range := 1000;
  FBox.VertScrollBar.Position := 5000;
  AssertEquals('no further than the range less a screenful',
    1000 - FBox.VertScrollBar.Page, FBox.ScrollY);
  FBox.VertScrollBar.Position := -20;
  AssertEquals('and not before the start', 0, FBox.ScrollY);
end;

procedure TScrollBoxRangeTest.PositionReadsTheOffset;
begin
  FBox.HorzScrollBar.Range := 900;
  FBox.ScrollTo(123, 0);
  AssertEquals(123, FBox.HorzScrollBar.Position);
  AssertEquals('the other axis has not moved', 0, FBox.VertScrollBar.Position);
end;

procedure TScrollBoxRangeTest.AManualRangeLeavesTheChildrenOut;
var
  c: TTyPanel;
begin
  c := TTyPanel.Create(FBox);
  c.Parent := FBox;
  c.SetBounds(0, 0, 900, 700);
  FBox.UpdateScrollRange;
  AssertTrue('setup: the child overflows', FBox.HShown and FBox.VShown);
  FBox.VertScrollBar.Range := 400;
  AssertEquals('vertically the range is the hand-set one', 400, FBox.ContentHeight);
  AssertEquals('horizontally there is none: the child does not count', 0, FBox.ContentWidth);
  AssertFalse('so that axis does not scroll', FBox.HShown);
end;

procedure TScrollBoxRangeTest.AutoScrollBackOnMeasuresTheChildrenAgain;
var
  c: TTyPanel;
begin
  c := TTyPanel.Create(FBox);
  c.Parent := FBox;
  c.SetBounds(0, 0, 100, 700);
  FBox.VertScrollBar.Range := 300;
  AssertEquals('setup: manual', 300, FBox.ContentHeight);
  FBox.AutoScroll := True;
  AssertEquals('measured from the child again', 700, FBox.ContentHeight);
  AssertEquals('the hand-set range stays for later', 300, FBox.VertScrollBar.Range);
end;

procedure TScrollBoxRangeTest.PageIsTheViewport;
var
  bw: Integer;
begin
  bw := FBox.Frame;
  FBox.VertScrollBar.Range := 1000;   // only the vertical bar: the horizontal page is not cut
  AssertFalse('setup: one bar', FBox.HShown);
  AssertEquals('vertical: the height inside the frame', 200 - 2 * bw,
    FBox.VertScrollBar.Page);
  AssertEquals('horizontal: the width inside the frame, less the vertical bar',
    300 - 2 * bw - FBox.VBar.Width, FBox.HorzScrollBar.Page);
end;

procedure TScrollBoxRangeTest.IncrementIsTheWheelStep;
begin
  FBox.VertScrollBar.Range := 1000;
  FBox.VertScrollBar.Increment := 37;
  FBox.Wheel(-120);
  AssertEquals('one notch is one Increment', 37, FBox.ScrollY);
  FBox.Wheel(-120);
  AssertEquals(74, FBox.ScrollY);
  FBox.Wheel(120);
  AssertEquals('and back', 37, FBox.ScrollY);
end;

procedure TScrollBoxRangeTest.IncrementZeroKeepsTheOldWheelStep;
var
  before: Integer;
begin
  FBox.VertScrollBar.Range := 1000;
  FBox.HorzScrollBar.Increment := 50;   // the other axis's step is not this one's
  FBox.Wheel(-120);
  before := FBox.ScrollY;
  AssertTrue('it moved', before > 0);
  AssertTrue('by a scroll bar''s thickness, not by the other axis''s step', before <> 50);
  AssertEquals(FBox.VBar.Width, before);
end;

procedure TScrollBoxRangeTest.IncrementIsTheArrowStep;
begin
  FBox.VertScrollBar.Range := 1000;
  FBox.HorzScrollBar.Range := 1000;
  FBox.VertScrollBar.Increment := 21;
  AssertEquals('the vertical bar''s arrows step by it', 21, FBox.VBar.SmallChange);
  AssertEquals('the horizontal one''s keep theirs', 1, FBox.HBar.SmallChange);
  FBox.HorzScrollBar.Increment := 9;
  AssertEquals(9, FBox.HBar.SmallChange);
end;

procedure TScrollBoxRangeTest.TrackingIsTheBarsLiveTracking;
begin
  AssertTrue('tracks by default, as this box always has', FBox.VertScrollBar.Tracking);
  AssertTrue(FBox.VBar.LiveTracking);
  FBox.VertScrollBar.Tracking := False;
  AssertFalse('the vertical bar commits on release', FBox.VBar.LiveTracking);
  AssertTrue('the horizontal one still tracks', FBox.HBar.LiveTracking);
  FBox.HorzScrollBar.Tracking := False;
  AssertFalse(FBox.HBar.LiveTracking);
end;

procedure TScrollBoxRangeTest.RangeIsStoredOnlyWhileItIsInForce;
begin
  AssertFalse('auto: nothing to store', IsStoredProp(FBox.VertScrollBar, 'Range'));
  FBox.VertScrollBar.Range := 1000;
  AssertTrue('manual: the form keeps it', IsStoredProp(FBox.VertScrollBar, 'Range'));
  FBox.AutoScroll := True;
  AssertFalse('auto again: not the form''s any more', IsStoredProp(FBox.VertScrollBar, 'Range'));
end;

procedure TScrollBoxRangeTest.AFormCarriesTheRangeAndThePosition;
var
  f: TForm;
  box: TTyScrollBox;
begin
  f := LoadForm(
    '  object Box: TTyScrollBox'#10 +
    '    Left = 0'#10 +
    '    Height = 200'#10 +
    '    Top = 0'#10 +
    '    Width = 300'#10 +
    '    AutoScroll = False'#10 +
    '    VertScrollBar.Increment = 15'#10 +
    '    VertScrollBar.Range = 1000'#10 +
    '    VertScrollBar.Position = 300'#10 +
    '    VertScrollBar.Tracking = False'#10 +
    '  end'#10);
  try
    box := f.FindComponent('Box') as TTyScrollBox;
    AssertNotNull(box);
    AssertFalse(box.AutoScroll);
    AssertEquals('the range', 1000, box.VertScrollBar.Range);
    AssertEquals('the increment', 15, box.VertScrollBar.Increment);
    AssertFalse('tracking', box.VertScrollBar.Tracking);
    AssertEquals('it opens where it was saved', 300, box.ScrollY);
    AssertEquals('Position says so', 300, box.VertScrollBar.Position);
  finally
    f.Free;
  end;
end;

procedure TScrollBoxRangeTest.AFormSavedWithARangeReadsBack;
var
  txt: string;
  f: TForm;
  box: TTyScrollBox;
begin
  FBox.Name := 'Box';
  FBox.VertScrollBar.Range := 1000;
  FBox.VertScrollBar.Increment := 12;
  txt := FormText(FBox);
  AssertTrue('AutoScroll = False is written: ' + txt, Pos('AutoScroll = False', txt) > 0);
  AssertTrue('and the range', Pos('VertScrollBar.Range = 1000', txt) > 0);
  AssertTrue('and the increment', Pos('VertScrollBar.Increment = 12', txt) > 0);
  AssertEquals('no horizontal range: it is 0', 0, Pos('HorzScrollBar.Range', txt));
  f := LoadForm(
    '  object Box: TTyScrollBox'#10 +
    '    Left = 0'#10 +
    '    Height = 200'#10 +
    '    Top = 0'#10 +
    '    Width = 300'#10 +
    '    VertScrollBar.Range = 1000'#10 +
    '  end'#10);
  try
    box := f.FindComponent('Box') as TTyScrollBox;
    AssertFalse('a Range read from a form is a manual range too', box.AutoScroll);
    AssertEquals(1000, box.ContentHeight);
  finally
    f.Free;
  end;
end;

procedure TScrollBoxRangeTest.RangeAndIncrementScaleWithTheDpi;
begin
  FBox.VertScrollBar.Range := 1000;
  FBox.VertScrollBar.Increment := 10;
  FBox.HorzScrollBar.Range := 400;
  FBox.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 192, 0, 0);
  AssertEquals('device px, like the bounds', 2000, FBox.VertScrollBar.Range);
  AssertEquals(20, FBox.VertScrollBar.Increment);
  AssertEquals(800, FBox.HorzScrollBar.Range);
end;

procedure TScrollBoxRangeTest.AssigningCopiesAManualRange;
var
  other: TBarsBox;
begin
  other := TBarsBox.Create(FForm);
  other.Parent := FForm;
  other.Controller := FCtl;
  other.SetBounds(0, 0, 300, 200);
  FBox.VertScrollBar.Range := 1000;
  FBox.VertScrollBar.Increment := 7;
  FBox.VertScrollBar.Tracking := False;
  other.VertScrollBar := FBox.VertScrollBar;
  AssertFalse('the range is manual there, so here', other.AutoScroll);
  AssertEquals(1000, other.VertScrollBar.Range);
  AssertEquals(7, other.VertScrollBar.Increment);
  AssertFalse(other.VertScrollBar.Tracking);
  { An automatic range is not copied: it is the children's, not the bar's. }
  other.AutoScroll := True;
  FBox.AutoScroll := True;
  FBox.HorzScrollBar.Increment := 3;
  other.HorzScrollBar := FBox.HorzScrollBar;
  AssertTrue('an automatic range stays automatic', other.AutoScroll);
  AssertEquals(3, other.HorzScrollBar.Increment);
end;

initialization
  RegisterTest(TScrollBoxRangeTest);
  { the .lfm texts here name it; not left to another unit to have registered it }
  RegisterClasses([TTyScrollBox]);
end.
