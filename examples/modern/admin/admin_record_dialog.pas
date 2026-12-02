unit admin_record_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.Edit, tyControls.ComboBox, tyControls.CheckBox, tyControls.Memo,
  tyControls.Image,
  tyControls.Controller;

type
  TAdminRecordDialog = class(TTyForm)
    PreviewTheme: TTyStyleController;
    DialogTitleBar: TTyTitleBar;
    NameLabel, CodeLabel, DetailLabel, ParentLabel, ErrorLabel: TTyLabel;
    NameBox, CodeBox: TTyEdit;
    DetailBox: TTyMemo;
    ParentBox: TTyComboBox;
    ActiveBox: TTyCheckBox;
    PreviewImage: TTyImage;
    DialogFooter: TTyPanel;
    CancelButton, SaveButton: TTyButton;
  public
    procedure AfterConstruction; override;
  end;

implementation

uses
  modern_design_theme;

{$R *.lfm}

procedure TAdminRecordDialog.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
