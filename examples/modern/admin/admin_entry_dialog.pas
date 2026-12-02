unit admin_entry_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.Edit, tyControls.ComboBox, tyControls.CheckBox,
  tyControls.Controller;

type
  TAdminEntryDialog = class(TTyForm)
    PreviewTheme: TTyStyleController;
    DialogTitleBar: TTyTitleBar;
    NameLabel: TTyLabel;
    NameBox: TTyEdit;
    DetailLabel: TTyLabel;
    DetailBox: TTyEdit;
    RoleOrScopeLabel: TTyLabel;
    RoleOrScope: TTyComboBox;
    ExtraUserFields: TTyPanel;
    AccountLabel, PhoneLabel, DepartmentLabel: TTyLabel;
    AccountBox, PhoneBox: TTyEdit;
    DepartmentBox: TTyComboBox;
    EntryActive: TTyCheckBox;
    EntryError: TTyLabel;
    DialogFooter: TTyPanel;
    CancelButton: TTyButton;
    SaveButton: TTyButton;
  public
    procedure AfterConstruction; override;
  end;

implementation

uses
  modern_design_theme;

{$R *.lfm}

procedure TAdminEntryDialog.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
