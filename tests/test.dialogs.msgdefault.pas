unit test.dialogs.msgdefault;
{ #441: the default button of a message box -- the one Enter presses and the dialog opens on --
  can be named, as the DefaultButton of LCL's and VCL's MessageDlg; without one it stays the
  first button, as it always was. Headless: the dialog is built, never shown. }
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Controls, Dialogs, Forms, fpcunit, testregistry,
  tyControls.Dialogs, tyControls.Button;
type
  TMsgDefaultButtonTest = class(TTestCase)
  private
    function ButtonNamed(ADlg: TTyDialog; const ACaption: string): TTyButton;
    function StreamOf(AComp: TComponent): string;
  published
    procedure TestWithoutOneTheFirstButtonIsDefault;
    procedure TestTheNamedButtonIsDefaultAndTheDialogOpensOnIt;
    procedure TestANamedButtonTheDialogLacksIsIgnored;
    procedure TestTheComponentReadsTheDialogsOwnChoiceUntilSet;
    procedure TestTheComponentBuildsWithTheButtonItWasGiven;
    procedure TestAFormFileHoldsTheDefaultOnlyOnceSet;
  end;

implementation

function TMsgDefaultButtonTest.ButtonNamed(ADlg: TTyDialog; const ACaption: string): TTyButton;
var
  i: Integer;
begin
  for i := 0 to ADlg.ButtonCount - 1 do
    if ADlg.Buttons[i].Caption = ACaption then Exit(ADlg.Buttons[i]);
  Fail('no button "' + ACaption + '"');
  Result := nil;
end;

function TMsgDefaultButtonTest.StreamOf(AComp: TComponent): string;
var
  bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(AComp);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure TMsgDefaultButtonTest.TestWithoutOneTheFirstButtonIsDefault;
var
  d: TTyDialog;
begin
  d := TyBuildMessageDialog('Save the changes?', mtConfirmation, [mbYes, mbNo, mbCancel]);
  try
    AssertTrue('Yes, the first button, is the default', ButtonNamed(d, 'Yes').Default);
    AssertFalse('No is not', ButtonNamed(d, 'No').Default);
    AssertFalse('Cancel is not', ButtonNamed(d, 'Cancel').Default);
    AssertNull('and the form is left to focus its first tab stop, as before', d.ActiveControl);
  finally d.Free; end;
end;

procedure TMsgDefaultButtonTest.TestTheNamedButtonIsDefaultAndTheDialogOpensOnIt;
var
  d: TTyDialog;
begin
  d := TyBuildMessageDialog('Save the changes?', mtConfirmation, [mbYes, mbNo, mbCancel], mbNo);
  try
    AssertTrue('No is the default', ButtonNamed(d, 'No').Default);
    AssertFalse('Yes is not any more', ButtonNamed(d, 'Yes').Default);
    AssertFalse('Cancel is not', ButtonNamed(d, 'Cancel').Default);
    AssertSame('the dialog opens on No', ButtonNamed(d, 'No'), d.ActiveControl);
    AssertEquals('the buttons keep their places: Yes is still the rightmost',
      'Yes', d.Buttons[0].Caption);
  finally d.Free; end;
end;

procedure TMsgDefaultButtonTest.TestANamedButtonTheDialogLacksIsIgnored;
var
  d: TTyDialog;
begin
  d := TyBuildMessageDialog('Go on?', mtConfirmation, [mbYes, mbNo], mbCancel);
  try
    AssertTrue('the first button is the default again', ButtonNamed(d, 'Yes').Default);
    AssertFalse('No is not', ButtonNamed(d, 'No').Default);
    AssertSame('and the dialog opens on it', ButtonNamed(d, 'Yes'), d.ActiveControl);
  finally d.Free; end;
end;

procedure TMsgDefaultButtonTest.TestTheComponentReadsTheDialogsOwnChoiceUntilSet;
var
  m: TTyMessage;
begin
  m := TTyMessage.Create(nil);
  try
    m.Buttons := [mbYes, mbNo];
    AssertEquals('unset, it reads as the button the dialog picks', Ord(mbYes), Ord(m.DefaultButton));
    m.Buttons := [mbOK, mbCancel];
    AssertEquals('and follows Buttons', Ord(mbOK), Ord(m.DefaultButton));
    m.DefaultButton := mbCancel;
    AssertEquals('once set it is what it was set to', Ord(mbCancel), Ord(m.DefaultButton));
    m.Buttons := [mbYes, mbNo, mbCancel];
    AssertEquals('whatever Buttons says', Ord(mbCancel), Ord(m.DefaultButton));
  finally m.Free; end;
end;

procedure TMsgDefaultButtonTest.TestTheComponentBuildsWithTheButtonItWasGiven;
var
  m: TTyMessage;
  d: TTyDialog;
begin
  m := TTyMessage.Create(nil);
  try
    m.Buttons := [mbYes, mbNo, mbCancel];
    d := m.BuildForm;
    try
      AssertTrue('unset: Yes', ButtonNamed(d, 'Yes').Default);
      AssertNull('unset: nothing named to open on', d.ActiveControl);
    finally d.Free; end;
    m.DefaultButton := mbCancel;
    d := m.BuildForm;
    try
      AssertTrue('set: Cancel', ButtonNamed(d, 'Cancel').Default);
      AssertFalse('set: not Yes', ButtonNamed(d, 'Yes').Default);
      AssertSame('set: the dialog opens on Cancel', ButtonNamed(d, 'Cancel'), d.ActiveControl);
    finally d.Free; end;
  finally m.Free; end;
end;

procedure TMsgDefaultButtonTest.TestAFormFileHoldsTheDefaultOnlyOnceSet;
var
  m: TTyMessage;
  s: string;
begin
  m := TTyMessage.Create(nil);
  try
    m.Buttons := [mbYes, mbNo];
    s := StreamOf(m);
    AssertTrue('unset: not written -- ' + s, Pos('DefaultButton', s) = 0);
    m.DefaultButton := mbNo;
    s := StreamOf(m);
    AssertTrue('set: written -- ' + s, Pos('DefaultButton = mbNo', s) > 0);
  finally m.Free; end;
end;

initialization
  RegisterTest(TMsgDefaultButtonTest);
end.
