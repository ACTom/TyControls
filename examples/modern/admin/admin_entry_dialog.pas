unit admin_entry_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.Edit, tyControls.ComboBox, tyControls.CheckBox;

type
  TAdminEntryDialog = class(TTyForm)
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
  end;

implementation

{$R *.lfm}

end.
