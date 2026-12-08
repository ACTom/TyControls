unit test.db.navrepeat;
{$mode objfpc}{$H+}

{ #467: holding a navigator button repeats it (VCL's TDBNavigator repeats Prior and Next).

  The hold is made the way a user makes it -- MouseDown on the button's rect, MouseMove off and
  back, MouseUp -- and the timer's ticks are run by hand (RepeatTimerTick), so a test never waits
  on the clock and never depends on a message loop. The table is the numbered one (40 rows). }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, DB, DBCtrls, fpcunit, testregistry,
  dbfixtures, tyControls.DB.Navigator;

type
  TRepeatProbeNavigator = class(TTyDBNavigator)
  public
    procedure Tick;
    function TimerRunning: Boolean;
    function TimerInterval: Integer;
  end;

  TDBNavRepeatTest = class(TTestCase)
  private
    FForm: TForm;
    FFix: TDbRowsFixture;
    FNav: TRepeatProbeNavigator;
    FLog: TStringList;
    function Id: Integer;
    procedure Press(AButton: TDBNavButtonType);
    procedure MoveTo(AButton: TDBNavButtonType);
    procedure Release(AButton: TDBNavButtonType);
    procedure LogBefore(Sender: TObject; Button: TDBNavButtonType);
    procedure LogClick(Sender: TObject; Button: TDBNavButtonType);
    function StreamText(AComponent: TComponent): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestRepeatDefaults;
    procedure TestAFreshNavigatorWritesNoRepeatSettings;
    procedure TestRepeatSettingsSurviveAFormFile;
    procedure TestHoldingNextWaitsThenRepeats;
    procedure TestHoldingPriorRepeatsBackwards;
    procedure TestTheReleaseAfterARepeatAddsNoStep;
    procedure TestAShortPressStillClicksOnce;
    procedure TestAClickAfterARepeatedHoldClicks;
    procedure TestEachRepeatRunsTheEvents;
    procedure TestPointerOffTheButtonPausesTheRepeat;
    procedure TestRepeatStopsAtTheEndOfTheData;
    procedure TestReleaseStopsTheTimer;
    procedure TestOnlyRepeatButtonsRepeat;
    procedure TestNoRepeatButtonsMeansNoRepeat;
    procedure TestADisabledButtonStartsNoRepeat;
    procedure TestRepeatDelayAndIntervalAreAtLeastOne;
    procedure TestAChangedIntervalReachesAHoldUnderWay;
  end;

implementation

uses
  test.db.edits;

type
  TNavInput = class(TWinControl);

{ ======================================================== TRepeatProbeNavigator ===== }

procedure TRepeatProbeNavigator.Tick;
begin
  RepeatTimerTick(nil);
end;

function TRepeatProbeNavigator.TimerRunning: Boolean;
begin
  Result := (RepeatTimer <> nil) and RepeatTimer.Enabled;
end;

function TRepeatProbeNavigator.TimerInterval: Integer;
begin
  if RepeatTimer = nil then Result := -1 else Result := RepeatTimer.Interval;
end;

{ ============================================================== TDBNavRepeatTest ===== }

procedure TDBNavRepeatTest.SetUp;
begin
  NeedDBWidgetSet;
  FLog := TStringList.Create;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FFix := NewRowsFixture(nil);
  FNav := TRepeatProbeNavigator.Create(FForm);
  FNav.Parent := FForm;
  FNav.SetBounds(8, 8, 300, 30);
  FNav.DataSource := FFix.Src;
end;

procedure TDBNavRepeatTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FFix);
  FreeAndNil(FLog);
end;

function TDBNavRepeatTest.Id: Integer;
begin
  Result := FFix.DS.FieldByName('ID').AsInteger;
end;

procedure TDBNavRepeatTest.Press(AButton: TDBNavButtonType);
var
  c: TPoint;
begin
  c := CenterPoint(FNav.ButtonRect(AButton));
  TNavInput(FNav).MouseMove([], c.X, c.Y);
  TNavInput(FNav).MouseDown(mbLeft, [ssLeft], c.X, c.Y);
end;

procedure TDBNavRepeatTest.MoveTo(AButton: TDBNavButtonType);
var
  c: TPoint;
begin
  c := CenterPoint(FNav.ButtonRect(AButton));
  TNavInput(FNav).MouseMove([ssLeft], c.X, c.Y);
end;

procedure TDBNavRepeatTest.Release(AButton: TDBNavButtonType);
var
  c: TPoint;
begin
  c := CenterPoint(FNav.ButtonRect(AButton));
  TNavInput(FNav).MouseUp(mbLeft, [], c.X, c.Y);
end;

procedure TDBNavRepeatTest.LogBefore(Sender: TObject; Button: TDBNavButtonType);
begin
  FLog.Add('before ' + IntToStr(Id));
end;

procedure TDBNavRepeatTest.LogClick(Sender: TObject; Button: TDBNavButtonType);
begin
  FLog.Add('click ' + IntToStr(Id));
end;

function TDBNavRepeatTest.StreamText(AComponent: TComponent): string;
var
  bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(AComponent);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure TDBNavRepeatTest.TestRepeatDefaults;
var
  n: TTyDBNavigator;
begin
  n := TTyDBNavigator.Create(nil);
  try
    AssertTrue('Prior and Next repeat, as VCL''s', n.RepeatButtons = [nbPrior, nbNext]);
    AssertEquals('VCL''s delay', 400, n.RepeatDelay);
    AssertEquals('VCL''s interval', 100, n.RepeatInterval);
  finally
    n.Free;
  end;
end;

procedure TDBNavRepeatTest.TestAFreshNavigatorWritesNoRepeatSettings;
var
  n: TTyDBNavigator;
begin
  n := TTyDBNavigator.Create(nil);
  try
    AssertEquals('nothing about repeating', 0, Pos('Repeat', StreamText(n)));
  finally
    n.Free;
  end;
end;

procedure TDBNavRepeatTest.TestRepeatSettingsSurviveAFormFile;
var
  dm, dm2: TDataModule;
  n, n2: TTyDBNavigator;
  ms: TMemoryStream;
begin
  dm := TDataModule.CreateNew(nil);
  dm2 := TDataModule.CreateNew(nil);
  ms := TMemoryStream.Create;
  try
    dm.Name := 'Root';
    n := TTyDBNavigator.Create(dm);
    n.Name := 'Nav';
    n.RepeatButtons := [nbFirst, nbNext];
    n.RepeatDelay := 250;
    n.RepeatInterval := 40;
    ms.WriteComponent(dm);
    ms.Position := 0;
    ms.ReadComponent(dm2);
    n2 := dm2.FindComponent('Nav') as TTyDBNavigator;
    AssertNotNull('read back', n2);
    AssertTrue('RepeatButtons', n2.RepeatButtons = [nbFirst, nbNext]);
    AssertEquals('RepeatDelay', 250, n2.RepeatDelay);
    AssertEquals('RepeatInterval', 40, n2.RepeatInterval);
  finally
    ms.Free;
    dm2.Free;
    dm.Free;
  end;
end;

procedure TDBNavRepeatTest.TestHoldingNextWaitsThenRepeats;
begin
  FNav.RepeatDelay := 300;
  FNav.RepeatInterval := 70;
  Press(nbNext);
  AssertEquals('the press itself does not move', 1, Id);
  AssertTrue('the hold is timed', FNav.TimerRunning);
  AssertEquals('the first wait is the delay', 300, FNav.TimerInterval);
  FNav.Tick;
  AssertEquals('the delay over: one step', 2, Id);
  AssertEquals('then the pace is the interval', 70, FNav.TimerInterval);
  FNav.Tick;
  FNav.Tick;
  AssertEquals('a step a tick', 4, Id);
  AssertTrue('still held', FNav.TimerRunning);
end;

procedure TDBNavRepeatTest.TestHoldingPriorRepeatsBackwards;
begin
  FFix.DS.RecNo := 10;
  Press(nbPrior);
  FNav.Tick;
  FNav.Tick;
  AssertEquals('two steps back', 8, Id);
end;

procedure TDBNavRepeatTest.TestTheReleaseAfterARepeatAddsNoStep;
begin
  Press(nbNext);
  FNav.Tick;
  FNav.Tick;
  Release(nbNext);
  AssertEquals('the record let go at', 3, Id);
end;

procedure TDBNavRepeatTest.TestAShortPressStillClicksOnce;
begin
  Press(nbNext);
  Release(nbNext);
  AssertEquals('a plain click', 2, Id);
  AssertFalse('no timer left running', FNav.TimerRunning);
end;

procedure TDBNavRepeatTest.TestAClickAfterARepeatedHoldClicks;
begin
  Press(nbNext);
  FNav.Tick;
  Release(nbNext);
  AssertEquals('the hold', 2, Id);
  Press(nbNext);
  Release(nbNext);
  AssertEquals('the next click is a click again', 3, Id);
end;

procedure TDBNavRepeatTest.TestEachRepeatRunsTheEvents;
begin
  FNav.BeforeAction := @LogBefore;
  FNav.OnClick := @LogClick;
  Press(nbNext);
  FNav.Tick;
  FNav.Tick;
  Release(nbNext);
  AssertEquals('BeforeAction and OnClick per step', 4, FLog.Count);
  AssertEquals('before 1', FLog[0]);
  AssertEquals('click 2', FLog[1]);
  AssertEquals('before 2', FLog[2]);
  AssertEquals('click 3', FLog[3]);
end;

procedure TDBNavRepeatTest.TestPointerOffTheButtonPausesTheRepeat;
begin
  Press(nbNext);
  FNav.Tick;
  AssertEquals('on the button', 2, Id);
  MoveTo(nbLast);
  FNav.Tick;
  FNav.Tick;
  AssertEquals('off it: the repeat waits', 2, Id);
  AssertTrue('but the hold goes on', FNav.TimerRunning);
  MoveTo(nbNext);
  FNav.Tick;
  AssertEquals('back on: it goes on', 3, Id);
end;

procedure TDBNavRepeatTest.TestRepeatStopsAtTheEndOfTheData;
begin
  FFix.DS.RecNo := CFixRowCount - 1;
  Press(nbNext);
  FNav.Tick;
  AssertEquals('the last row', CFixRowCount, Id);
  AssertTrue('the hold is still timed', FNav.TimerRunning);
  FNav.Tick;   // Next on the last row: the dataset is at its end now (EOF)
  FNav.Tick;
  AssertFalse('Next cannot be clicked any more: the repeat stops', FNav.TimerRunning);
  AssertEquals('still the last row', CFixRowCount, Id);
end;

procedure TDBNavRepeatTest.TestReleaseStopsTheTimer;
begin
  Press(nbNext);
  FNav.Tick;
  Release(nbNext);
  AssertFalse('released', FNav.TimerRunning);
end;

procedure TDBNavRepeatTest.TestOnlyRepeatButtonsRepeat;
begin
  FNav.RepeatButtons := [nbLast];
  Press(nbNext);
  AssertFalse('Next is not one of them now', FNav.TimerRunning);
  Release(nbNext);
  FFix.DS.First;
  Press(nbLast);
  AssertTrue('Last is', FNav.TimerRunning);
end;

procedure TDBNavRepeatTest.TestNoRepeatButtonsMeansNoRepeat;
begin
  FNav.RepeatButtons := [];
  Press(nbNext);
  AssertFalse('no timer', FNav.TimerRunning);
  FNav.Tick;   // even a stray tick finds nothing held for repeating
  Release(nbNext);
  AssertEquals('one plain click', 2, Id);
end;

procedure TDBNavRepeatTest.TestADisabledButtonStartsNoRepeat;
begin
  FFix.DS.First;
  Press(nbPrior);
  AssertFalse('Prior cannot be clicked on the first row', FNav.TimerRunning);
end;

procedure TDBNavRepeatTest.TestRepeatDelayAndIntervalAreAtLeastOne;
begin
  FNav.RepeatDelay := 0;
  FNav.RepeatInterval := -5;
  AssertEquals('delay', 1, FNav.RepeatDelay);
  AssertEquals('interval', 1, FNav.RepeatInterval);
end;

procedure TDBNavRepeatTest.TestAChangedIntervalReachesAHoldUnderWay;
begin
  Press(nbNext);
  FNav.RepeatInterval := 55;
  AssertEquals('still waiting out the delay', 400, FNav.TimerInterval);
  FNav.Tick;
  AssertEquals('then the new pace', 55, FNav.TimerInterval);
  FNav.RepeatInterval := 33;
  AssertEquals('changed while repeating', 33, FNav.TimerInterval);
end;

initialization
  RegisterClass(TTyDBNavigator);   // read back from a form file
  RegisterTest(TDBNavRepeatTest);
end.
