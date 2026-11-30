unit test.capturekept;

{$mode objfpc}{$H+}

{ #265: a drag goes on when another control is turned off in the middle of it.

  Windows tells a window that is being disabled to cancel its modes, and LCL's handler for that
  message lets go of the mouse capture whoever holds it. So an action that an idle update
  turned off -- a tool button going grey because the selection changed -- ended a drag in a
  different control: the slider stopped under the pointer, the column edge stayed where it
  was. A themed control now lets go of the capture on that message only when it holds it, or
  a control inside it does.

  What is held here, with real windows and the messages a mouse sends:

    a slider's drag goes on, and follows the pointer, when an action turns a tool button off,
    and when a button or a panel elsewhere on the form is disabled;
    a control disabled in its OWN drag still lets go of the mouse, as it always did;
    and so does a container, for the control inside it that was being dragged.

  Those are Win32 only: elsewhere disabling a window sends no such message. And on Win32 the
  last two say little about the handler, for Windows takes the mouse from a window it
  disables, and from the windows inside it, whatever the handler does. So the handler is
  also asked directly, the message performed on the control with no window system behind
  it -- as it reaches a control on the other platforms, where LCL itself sends it to the
  holder of the mouse (before a modal form opens, when an exception is shown) and the
  handler is all that lets go:

    told to cancel, the holder lets go, and a container lets go for the control inside it;
    told to cancel, any other control leaves the holder its mouse. }

interface

uses
  Classes, SysUtils, Controls, Forms, ActnList, LCLType, LCLIntf, LMessages, fpcunit,
  testregistry, tyControls.Types, tyControls.TrackBar, tyControls.GlyphButtons,
  tyControls.Button, tyControls.Panel;

type
  TDragKeptTest = class(TTestCase)
  private
    FForm: TForm;
    FTrack: TTyTrackBar;
    function NewTrack(AParent: TWinControl; ATop: Integer): TTyTrackBar;
    function At(X, Y: Integer): LPARAM;
    procedure Press(C: TWinControl; X: Integer);
    { A move to where the last move to this window went is dropped by LCL as one that did
      not move (win32callback.inc, DoMsgMouseMove): no test here moves twice to one place. }
    procedure MoveTo(C: TWinControl; X: Integer);
    procedure Release(C: TWinControl; X: Integer);
    { Where the slider stands after a press at 60 and a move to 240 with nothing in between. }
    function WhereACleanDragEnds: Double;
    { False, with the test ignored, where no window is told to cancel its modes. }
    function OnWin32: Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ADragGoesOnWhenAnActionTurnsAToolButtonOff;
    procedure ADragGoesOnWhenAButtonAndAPanelElsewhereAreTurnedOff;
    procedure AControlTurnedOffInItsOwnDragLetsGoOfTheMouse;
    procedure AContainerTurnedOffLetsGoOfTheMouseForTheControlInside;
    procedure ToldToCancelTheHolderLetsGo;
    procedure ToldToCancelAContainerLetsGoForTheControlInside;
    procedure ToldToCancelAnotherControlLeavesTheHolderItsMouse;
  end;

implementation

const
  CTrackW = 300;
  CTrackH = 30;

{ The widgetset, made once and only when a test needs a real window (see test.base). }
var
  WidgetSetReady: Boolean = False;

procedure NeedWidgetSet;
begin
  if WidgetSetReady then Exit;
  Forms.Application.Initialize;
  WidgetSetReady := True;
end;

procedure TDragKeptTest.SetUp;
begin
  NeedWidgetSet;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 480, 360);
  FForm.HandleNeeded;
  FTrack := NewTrack(FForm, 10);
end;

procedure TDragKeptTest.TearDown;
begin
  if GetCapture <> 0 then ReleaseCapture;
  FForm.Free;
end;

function TDragKeptTest.NewTrack(AParent: TWinControl; ATop: Integer): TTyTrackBar;
begin
  Result := TTyTrackBar.Create(FForm);
  Result.Parent := AParent;
  Result.SetBounds(10, ATop, CTrackW, CTrackH);
  Result.Min := 0;
  Result.Max := 100;
  Result.Position := 0;
  Result.HandleNeeded;
end;

function TDragKeptTest.At(X, Y: Integer): LPARAM;
begin
  Result := LPARAM((Y shl 16) or (X and $FFFF));
end;

procedure TDragKeptTest.Press(C: TWinControl; X: Integer);
begin
  SendMessage(C.Handle, LM_LBUTTONDOWN, MK_LBUTTON, At(X, CTrackH div 2));
end;

procedure TDragKeptTest.MoveTo(C: TWinControl; X: Integer);
begin
  SendMessage(C.Handle, LM_MOUSEMOVE, MK_LBUTTON, At(X, CTrackH div 2));
end;

procedure TDragKeptTest.Release(C: TWinControl; X: Integer);
begin
  SendMessage(C.Handle, LM_LBUTTONUP, 0, At(X, CTrackH div 2));
end;

function TDragKeptTest.WhereACleanDragEnds: Double;
var
  pressed: Double;
begin
  FTrack.Position := 0;
  Press(FTrack, 60);
  pressed := FTrack.Position;
  AssertTrue('precondition: the press took the mouse', GetCapture = FTrack.Handle);
  MoveTo(FTrack, 240);
  Result := FTrack.Position;
  MoveTo(FTrack, 120);                    { on from 240: the tests' own move there is a move }
  Release(FTrack, 120);
  AssertTrue(Format('precondition: a drag moves the slider (%.0f at the press, %.0f after the move)',
    [pressed, Result]), Result > pressed + 20);
  AssertFalse('precondition: released, the mouse is let go', GetCapture = FTrack.Handle);
  FTrack.Position := 0;
end;

function TDragKeptTest.OnWin32: Boolean;
begin
  {$IFDEF LCLWin32}
  Result := True;
  {$ELSE}
  Result := False;
  Ignore('Win32 only: Windows sends WM_CANCELMODE to a window it disables, and the capture is a window''s');
  {$ENDIF}
end;

procedure TDragKeptTest.ADragGoesOnWhenAnActionTurnsAToolButtonOff;
var
  actions: TActionList;
  act: TAction;
  btn: TTySpeedButton;
  clean: Double;
begin
  if not OnWin32 then Exit;
  { A tool button on an action, as a tool bar has them. The action goes off while the slider
    is being dragged -- what an idle update does when what the action works on changes. }
  actions := TActionList.Create(FForm);
  act := TAction.Create(FForm);
  act.ActionList := actions;
  act.Caption := 'insert';
  btn := TTySpeedButton.Create(FForm);
  btn.Parent := FForm;
  btn.SetBounds(400, 60, 24, 24);
  btn.Action := act;
  btn.HandleNeeded;
  AssertTrue('precondition: the button is on while its action is', btn.Enabled);
  clean := WhereACleanDragEnds;

  Press(FTrack, 60);
  AssertTrue('precondition: the press took the mouse', GetCapture = FTrack.Handle);
  act.Enabled := False;
  AssertFalse('precondition: the action turned its button off', btn.Enabled);
  AssertTrue('the slider keeps the mouse', GetCapture = FTrack.Handle);
  MoveTo(FTrack, 240);
  AssertEquals('the drag goes on: the slider is where a drag with nothing in between leaves it',
    clean, FTrack.Position, 0.001);
  Release(FTrack, 240);
  AssertFalse('released, the mouse is let go', GetCapture = FTrack.Handle);
end;

procedure TDragKeptTest.ADragGoesOnWhenAButtonAndAPanelElsewhereAreTurnedOff;
var
  btn: TTyButton;
  panel: TTyPanel;
  clean: Double;
begin
  if not OnWin32 then Exit;
  { Not tool buttons alone: every themed control with a window is told to cancel its modes
    when it is disabled. }
  btn := TTyButton.Create(FForm);
  btn.Parent := FForm;
  btn.SetBounds(10, 60, 90, 28);
  btn.HandleNeeded;
  panel := TTyPanel.Create(FForm);
  panel.Parent := FForm;
  panel.SetBounds(10, 100, 200, 80);
  panel.HandleNeeded;
  clean := WhereACleanDragEnds;

  Press(FTrack, 60);
  AssertTrue('precondition: the press took the mouse', GetCapture = FTrack.Handle);
  btn.Enabled := False;
  AssertTrue('a button disabled: the slider keeps the mouse', GetCapture = FTrack.Handle);
  MoveTo(FTrack, 150);
  panel.Enabled := False;
  AssertTrue('a panel disabled: the slider keeps the mouse', GetCapture = FTrack.Handle);
  MoveTo(FTrack, 240);
  AssertEquals('the drag goes on: the slider is where a drag with nothing in between leaves it',
    clean, FTrack.Position, 0.001);
  Release(FTrack, 240);
  AssertFalse('released, the mouse is let go', GetCapture = FTrack.Handle);
end;

procedure TDragKeptTest.AControlTurnedOffInItsOwnDragLetsGoOfTheMouse;
var
  pressed: Double;
begin
  if not OnWin32 then Exit;
  { The cancel is this control's own business when it is the one that holds the mouse: a
    slider disabled while it is being dragged stops there. }
  Press(FTrack, 60);
  pressed := FTrack.Position;
  AssertTrue('precondition: the press took the mouse', GetCapture = FTrack.Handle);
  FTrack.Enabled := False;
  AssertFalse('disabled in its own drag, the slider lets go of the mouse', GetCapture = FTrack.Handle);
  AssertTrue('and no control is left holding it', GetCaptureControl = nil);
  FTrack.Enabled := True;
  MoveTo(FTrack, 200);
  MoveTo(FTrack, 240);
  AssertEquals('the drag is over: enabled again, moves with the button held move nothing',
    pressed, FTrack.Position, 0.001);
end;

procedure TDragKeptTest.AContainerTurnedOffLetsGoOfTheMouseForTheControlInside;
var
  panel: TTyPanel;
  inner: TTyTrackBar;
  pressed: Double;
begin
  if not OnWin32 then Exit;
  { A container is told to cancel when it is disabled, the controls inside it are not: it
    lets go of the mouse for them. A slider on a panel that goes off stops there. }
  panel := TTyPanel.Create(FForm);
  panel.Parent := FForm;
  panel.SetBounds(10, 100, CTrackW + 40, 80);
  panel.HandleNeeded;
  inner := NewTrack(panel, 10);

  Press(inner, 60);
  pressed := inner.Position;
  AssertTrue('precondition: the press took the mouse', GetCapture = inner.Handle);
  panel.Enabled := False;
  AssertFalse('its panel disabled, the slider no longer holds the mouse', GetCapture = inner.Handle);
  AssertTrue('and no control is left holding it', GetCaptureControl = nil);
  panel.Enabled := True;
  MoveTo(inner, 200);
  MoveTo(inner, 240);
  AssertEquals('the drag is over: enabled again, moves with the button held move nothing',
    pressed, inner.Position, 0.001);
end;

procedure TDragKeptTest.ToldToCancelTheHolderLetsGo;
begin
  SetCaptureControl(FTrack);
  AssertTrue('precondition: the slider holds the mouse', GetCaptureControl = FTrack);
  FTrack.Perform(LM_CANCELMODE, 0, 0);
  AssertTrue('told to cancel, the holder lets go', GetCaptureControl = nil);
end;

procedure TDragKeptTest.ToldToCancelAContainerLetsGoForTheControlInside;
var
  panel: TTyPanel;
  inner: TTyTrackBar;
begin
  panel := TTyPanel.Create(FForm);
  panel.Parent := FForm;
  panel.SetBounds(10, 100, CTrackW + 40, 80);
  panel.HandleNeeded;
  inner := NewTrack(panel, 10);
  SetCaptureControl(inner);
  AssertTrue('precondition: the slider on the panel holds the mouse', GetCaptureControl = inner);
  panel.Perform(LM_CANCELMODE, 0, 0);
  AssertTrue('told to cancel, the panel lets go for the slider on it', GetCaptureControl = nil);
end;

procedure TDragKeptTest.ToldToCancelAnotherControlLeavesTheHolderItsMouse;
var
  btn: TTyButton;
  panel: TTyPanel;
begin
  btn := TTyButton.Create(FForm);
  btn.Parent := FForm;
  btn.SetBounds(10, 60, 90, 28);
  btn.HandleNeeded;
  panel := TTyPanel.Create(FForm);         { a container, and not the slider's }
  panel.Parent := FForm;
  panel.SetBounds(10, 100, 200, 80);
  panel.HandleNeeded;
  SetCaptureControl(FTrack);
  AssertTrue('precondition: the slider holds the mouse', GetCaptureControl = FTrack);
  btn.Perform(LM_CANCELMODE, 0, 0);
  AssertTrue('a button told to cancel: the slider still holds the mouse', GetCaptureControl = FTrack);
  panel.Perform(LM_CANCELMODE, 0, 0);
  AssertTrue('a panel elsewhere told to cancel: the slider still holds the mouse',
    GetCaptureControl = FTrack);
  AssertTrue('and the window''s capture is the slider''s', GetCapture = FTrack.Handle);
end;

initialization
  RegisterTest(TDragKeptTest);
end.
