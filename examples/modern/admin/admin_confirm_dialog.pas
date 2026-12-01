unit admin_confirm_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button;

type
  TAdminConfirmDialog = class(TTyForm)
    DialogTitleBar: TTyTitleBar;
    ConfirmationMessage: TTyLabel;
    DialogFooter: TTyPanel;
    CancelButton: TTyButton;
    DisableButton: TTyButton;
  end;

function ConfirmAdminAction(AOwner: TComponent; const ATitle, APrompt,
  AButton: string): Boolean;

implementation

uses Controls, tyControls.Controller;

{$R *.lfm}

function ConfirmAdminAction(AOwner: TComponent; const ATitle, APrompt,
  AButton: string): Boolean;
var
  Dialog: TAdminConfirmDialog;
begin
  Dialog := TAdminConfirmDialog.Create(AOwner);
  try
    Dialog.Caption := ATitle;
    Dialog.DialogTitleBar.Caption := ATitle;
    Dialog.ConfirmationMessage.Caption := APrompt;
    Dialog.DisableButton.Caption := AButton;
    Dialog.ApplyChromeTheme(TyDefaultController);
    Result := Dialog.ShowModal = mrYes;
  finally
    Dialog.Free;
  end;
end;

end.
