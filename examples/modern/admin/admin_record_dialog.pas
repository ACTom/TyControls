unit admin_record_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.Edit, tyControls.ComboBox, tyControls.CheckBox, tyControls.Memo,
  tyControls.Image;

type
  TAdminRecordDialog = class(TTyForm)
    DialogTitleBar: TTyTitleBar;
    NameLabel, CodeLabel, DetailLabel, ParentLabel, ErrorLabel: TTyLabel;
    NameBox, CodeBox: TTyEdit;
    DetailBox: TTyMemo;
    ParentBox: TTyComboBox;
    ActiveBox: TTyCheckBox;
    PreviewImage: TTyImage;
    DialogFooter: TTyPanel;
    CancelButton, SaveButton: TTyButton;
  end;

implementation

{$R *.lfm}

end.
