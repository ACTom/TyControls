unit test.accordion.scroll;
{$mode objfpc}{$H+}

{ #480: a stack of sections taller than its accordion scrolls.

  Every section at its least (header + MinBodyHeight) and still too many: the stack is taller
  than the room, a vertical TTyScrollBar sits flush at the trailing edge and the sections give
  it their width. ScrollTo, the bar, the wheel and a section focused from the keyboard move the
  stack; once it fits again the bar goes and the offset is 0. The form has no handle, so the
  stack is laid out on request (Lay), as in test.accordion. }

interface

uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.ScrollBar,
  tyControls.ExPanel, tyControls.Accordion;

type
  TAccScrollProbe = class(TTyAccordion)
  public
    function CanAnimate: Boolean; override;
    procedure Lay;
    procedure Wheel(ADelta: Integer);
    procedure Focus(ASection: TTyCustomExPanel);
  end;

  TAccordionScrollTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FAcc: TAccScrollProbe;
    FSecs: array of TTyExPanel;
    procedure Sections(ACount: Integer);
    function Thick: Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AStackThatFitsHasNoBar;
    procedure AStackTooTallShowsABarAtTheTrailingEdge;
    procedure TheSectionsGiveTheBarTheirWidth;
    procedure ScrollToMovesTheSections;
    procedure ScrollToIsClamped;
    procedure TheBarFollowsAndDrivesTheOffset;
    procedure TheWheelScrollsTheStack;
    procedure TheWheelDoesNothingWhenItFits;
    procedure WhenItFitsAgainTheBarGoes;
    procedure TheBarIsNotASection;
    procedure RightToLeftTheBarIsOnTheLeft;
    procedure AFocusedSectionIsScrolledIntoView;
    procedure OnlyItsOwnBarIsEmbedded;
  end;

implementation

function TAccScrollProbe.CanAnimate: Boolean;
begin
  Result := False;
end;

procedure TAccScrollProbe.Lay;
var
  r: TRect;
begin
  r := ClientRect;
  AlignControls(nil, r);
end;

procedure TAccScrollProbe.Wheel(ADelta: Integer);
begin
  DoMouseWheel([], ADelta, Point(10, 10));
end;

procedure TAccScrollProbe.Focus(ASection: TTyCustomExPanel);
begin
  FocusSection(ASection);
end;

procedure TAccordionScrollTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.Font.PixelsPerInch := 96;
  FForm.SetBounds(0, 0, 400, 600);
  FCtl := TTyStyleController.Create(FForm);
  FAcc := TAccScrollProbe.Create(FForm);
  FAcc.Parent := FForm;
  FAcc.Controller := FCtl;
  FAcc.Font.PixelsPerInch := 96;
  { no strips and no frame, so the arithmetic below is the sections' alone }
  FAcc.StyleOverride := '--accordion-splitter-size: 0px; border-width: 0;';
  FAcc.MinBodyHeight := 100;
  FAcc.SetBounds(0, 0, 200, 300);
  FSecs := nil;
end;

procedure TAccordionScrollTest.TearDown;
begin
  FForm.Free;
end;

{ ACount sections, header 20, so each is at least 120 high. }
procedure TAccordionScrollTest.Sections(ACount: Integer);
var
  i: Integer;
begin
  SetLength(FSecs, ACount);
  for i := 0 to ACount - 1 do
  begin
    FSecs[i] := TTyExPanel.Create(FForm);
    FSecs[i].Name := 'Sec' + IntToStr(i);
    FSecs[i].Parent := FAcc;
    FSecs[i].Controller := FCtl;
    FSecs[i].Font.PixelsPerInch := 96;
    FSecs[i].HeaderHeight := 20;
    FSecs[i].AnimationDuration := 0;
    FSecs[i].ExpandedHeight := 100;
  end;
  FAcc.Lay;
end;

function TAccordionScrollTest.Thick: Integer;
begin
  Result := FCtl.Metric('--scrollbar-size', TyScrollbarSize);
end;

procedure TAccordionScrollTest.AStackThatFitsHasNoBar;
begin
  Sections(2);   // 240 in 300
  AssertEquals('nothing to scroll', 0, FAcc.ScrollMax);
  AssertTrue('no bar in view', (FAcc.ScrollBar = nil) or not FAcc.ScrollBar.Visible);
  AssertEquals('the sections take the whole width', 200, FSecs[0].Width);
end;

procedure TAccordionScrollTest.AStackTooTallShowsABarAtTheTrailingEdge;
var
  bar: TTyScrollBar;
begin
  Sections(4);   // 480 in 300
  AssertEquals('the stack is 180 too tall', 180, FAcc.ScrollMax);
  bar := FAcc.ScrollBar;
  AssertNotNull('a bar', bar);
  AssertTrue('in view', bar.Visible);
  AssertTrue('vertical', bar.Kind = sbVertical);
  AssertEquals('flush at the trailing edge', 200 - Thick, bar.Left);
  AssertEquals('as wide as the theme''s scroll bar', Thick, bar.Width);
  AssertEquals('the whole height', 300, bar.Height);
  AssertEquals('its range is the overflow', 180, bar.Max);
  AssertEquals('a page is the room', 300, bar.PageSize);
end;

procedure TAccordionScrollTest.TheSectionsGiveTheBarTheirWidth;
var
  i: Integer;
begin
  Sections(4);
  for i := 0 to 3 do
    AssertEquals('section ' + IntToStr(i), 200 - Thick, FSecs[i].Width);
  AssertEquals('each at its least', 120, FSecs[0].Height);
  AssertEquals('stacked from the top', 0, FSecs[0].Top);
  AssertEquals(360, FSecs[3].Top);
end;

procedure TAccordionScrollTest.ScrollToMovesTheSections;
begin
  Sections(4);
  FAcc.ScrollTo(50);
  AssertEquals(50, FAcc.ScrollY);
  AssertEquals('the first section went up', -50, FSecs[0].Top);
  AssertEquals('and so did the last', 310, FSecs[3].Top);
  AssertEquals('the thumb with them', 50, FAcc.ScrollBar.Position);
end;

procedure TAccordionScrollTest.ScrollToIsClamped;
begin
  Sections(4);
  FAcc.ScrollTo(1000);
  AssertEquals('no further than the overflow', 180, FAcc.ScrollY);
  AssertEquals('the last section ends at the bottom', 300, FSecs[3].Top + FSecs[3].Height);
  FAcc.ScrollTo(-5);
  AssertEquals('nor before the start', 0, FAcc.ScrollY);
end;

procedure TAccordionScrollTest.TheBarFollowsAndDrivesTheOffset;
begin
  Sections(4);
  FAcc.ScrollBar.Position := 70;
  AssertEquals('the bar scrolls the stack', 70, FAcc.ScrollY);
  AssertEquals(-70, FSecs[0].Top);
end;

procedure TAccordionScrollTest.TheWheelScrollsTheStack;
begin
  Sections(4);
  FAcc.Wheel(-120);
  AssertEquals('a notch down is three bar thicknesses', 3 * Thick, FAcc.ScrollY);
  FAcc.Wheel(120);
  AssertEquals('and back', 0, FAcc.ScrollY);
end;

procedure TAccordionScrollTest.TheWheelDoesNothingWhenItFits;
begin
  Sections(2);
  FAcc.Wheel(-120);
  AssertEquals(0, FAcc.ScrollY);
  AssertEquals(0, FSecs[0].Top);
end;

procedure TAccordionScrollTest.WhenItFitsAgainTheBarGoes;
begin
  Sections(4);
  FAcc.ScrollTo(100);
  FSecs[1].Collapsed := True;
  FSecs[2].Collapsed := True;
  FAcc.Lay;
  AssertEquals('120 + 20 + 20 + 120 fits in 300', 0, FAcc.ScrollMax);
  AssertEquals('the offset is back at 0', 0, FAcc.ScrollY);
  AssertFalse('the bar is gone', FAcc.ScrollBar.Visible);
  AssertEquals('the first section is at the top again', 0, FSecs[0].Top);
  AssertEquals('and takes the whole width', 200, FSecs[0].Width);
end;

procedure TAccordionScrollTest.TheBarIsNotASection;
begin
  Sections(4);
  AssertEquals('four sections, the bar not among them', 4, FAcc.SectionCount);
  AssertTrue('the bar is not a neighbour', FAcc.NeighbourSection(FSecs[3], True) = nil);
  FAcc.StyleOverride := '--accordion-splitter-size: 4px; border-width: 0;';
  FAcc.Lay;
  AssertEquals('strips between the four, none for the bar', 3, FAcc.SplitterCount);
  AssertEquals('a strip stops at the bar', 200 - Thick, FAcc.SplitterRect(0).Right);
end;

procedure TAccordionScrollTest.RightToLeftTheBarIsOnTheLeft;
begin
  FAcc.BiDiMode := bdRightToLeft;
  Sections(4);
  AssertEquals('the bar at the left edge', 0, FAcc.ScrollBar.Left);
  AssertEquals('the sections after it', Thick, FSecs[0].Left);
  AssertEquals(200 - Thick, FSecs[0].Width);
end;

procedure TAccordionScrollTest.AFocusedSectionIsScrolledIntoView;
begin
  Sections(4);
  FAcc.Focus(FSecs[3]);
  AssertEquals('the last section''s bottom is at the room''s', 300,
    FSecs[3].Top + FSecs[3].Height);
  FAcc.Focus(FSecs[0]);
  AssertEquals('and back up to the first', 0, FSecs[0].Top);
  FAcc.Focus(FSecs[1]);
  AssertEquals('one in view is left where it is', 120, FSecs[1].Top);
end;

procedure TAccordionScrollTest.OnlyItsOwnBarIsEmbedded;
var
  stray: TTyScrollBar;
  host: ITyScrollBarFrameHost;
begin
  Sections(4);
  AssertTrue(Supports(FAcc, ITyScrollBarFrameHost, host));
  AssertTrue('its bar', host.EmbedsScrollBar(FAcc.ScrollBar));
  stray := TTyScrollBar.Create(FForm);
  AssertFalse('not another', host.EmbedsScrollBar(stray));
end;

initialization
  RegisterTest(TAccordionScrollTest);
end.
