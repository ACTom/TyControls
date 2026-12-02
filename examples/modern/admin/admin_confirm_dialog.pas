unit admin_confirm_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.Controller;

type
  TAdminConfirmDialog = class(TTyForm)
    PreviewTheme: TTyStyleController;
    DialogTitleBar: TTyTitleBar;
    ConfirmationMessage: TTyLabel;
    DialogFooter: TTyPanel;
    CancelButton: TTyButton;
    DisableButton: TTyButton;
  public
    procedure AfterConstruction; override;
  end;

function ConfirmAdminAction(AOwner: TComponent; const ATitle, APrompt,
  AButton: string): Boolean;

implementation

uses
  Controls, modern_design_theme;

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

procedure TAdminConfirmDialog.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
