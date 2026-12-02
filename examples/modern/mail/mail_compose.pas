unit mail_compose;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, Forms, Controls, tyControls.Form, tyControls.Panel, tyControls.Button,
  tyControls.Edit, tyControls.Memo, tyControls.TyLabel, mail_data,
  tyControls.Controller;

type
  TComposeResult = (cmCancel, cmSave, cmSend);

  TMailComposer = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowChrome: TTyTitleBar;
    ComposePanel: TTyPanel;
    RecipientLabel: TTyLabel;
    RecipientEdit: TTyEdit;
    SubjectLabel: TTyLabel;
    SubjectEdit: TTyEdit;
    BodyLabel: TTyLabel;
    BodyEdit: TTyMemo;
    ErrorLabel: TTyLabel;
    ButtonBar: TTyPanel;
    CancelButton: TTyButton;
    SaveButton: TTyButton;
    SendButton: TTyButton;
    procedure FieldsChanged(Sender: TObject);
    procedure ValidateSend(Sender: TObject);
    procedure ComposerKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
  private
    function ReadFields: TMailFields;
  public
    function Execute(AOwner: TTyForm; const ATitle: string;
      var AFields: TMailFields): TComposeResult;
    procedure AfterConstruction; override;
  end;

function ComposeMail(AOwner: TTyForm; const ATitle: string;
  var AFields: TMailFields): TComposeResult;

implementation

uses
  SysUtils, Math, Types, LCLType, modern_design_theme;

{$R *.lfm}

resourcestring
  rsInvalidAddress = 'Enter an email address like name@example.com.';
  rsSubjectRequired = 'Enter a subject.';

function TMailComposer.ReadFields: TMailFields;
begin
  Result.Address := Trim(RecipientEdit.Text);
  Result.Subject := Trim(SubjectEdit.Text);
  Result.Body := BodyEdit.Text;
end;

procedure TMailComposer.FieldsChanged(Sender: TObject);
begin
  if csLoading in ComponentState then Exit;
  ErrorLabel.Caption := '';
  SaveButton.Enabled := HasDraftContent(ReadFields);
end;

procedure TMailComposer.ValidateSend(Sender: TObject);
var
  Fields: TMailFields;
begin
  Fields := ReadFields;
  if not MailAddressValid(Fields.Address) then
  begin
    ModalResult := mrNone;
    ErrorLabel.Caption := rsInvalidAddress;
    RecipientEdit.SetFocus;
  end
  else if Fields.Subject = '' then
  begin
    ModalResult := mrNone;
    ErrorLabel.Caption := rsSubjectRequired;
    SubjectEdit.SetFocus;
  end;
end;

procedure TMailComposer.ComposerKeyDown(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AKey = VK_ESCAPE) and (AShift = []) then
  begin
    ModalResult := mrCancel;
    AKey := 0;
  end;
end;

function TMailComposer.Execute(AOwner: TTyForm; const ATitle: string;
  var AFields: TMailFields): TComposeResult;
var
  WorkArea: TRect;
begin
  Caption := ATitle;
  WindowChrome.Caption := ATitle;
  PopupParent := AOwner;
  AutoScale;
  ApplyChromeTheme(TyDefaultController);
  WorkArea := AOwner.Monitor.WorkAreaRect;
  ClientWidth := Min(ClientWidth, Max(1, WorkArea.Width - Scale96ToForm(26)));
  ClientHeight := Min(ClientHeight, Max(1, WorkArea.Height - Scale96ToForm(24)));

  RecipientEdit.AccessibleName := RecipientLabel.Caption;
  SubjectEdit.AccessibleName := SubjectLabel.Caption;
  BodyEdit.AccessibleName := BodyLabel.Caption;
  RecipientEdit.Text := AFields.Address;
  SubjectEdit.Text := AFields.Subject;
  BodyEdit.Text := AFields.Body;
  FieldsChanged(Self);
  if (AFields.Address <> '') and (AFields.Subject <> '') then ActiveControl := BodyEdit
  else ActiveControl := RecipientEdit;

  case ShowModal of
    mrOk: Result := cmSend;
    mrRetry: Result := cmSave;
  else
    Exit(cmCancel);
  end;
  AFields := ReadFields;
end;

function ComposeMail(AOwner: TTyForm; const ATitle: string;
  var AFields: TMailFields): TComposeResult;
var
  Composer: TMailComposer;
begin
  Composer := TMailComposer.Create(AOwner);
  try
    Result := Composer.Execute(AOwner, ATitle, AFields);
  finally
    Composer.Free;
  end;
end;

procedure TMailComposer.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
