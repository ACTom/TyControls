
unit board_task_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, Forms, Controls, SysUtils, tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.Edit, tyControls.Memo, tyControls.ComboBox, tyControls.CheckListBox,
  tyControls.Button, tyControls.Controller, board_data;

type
  TBoardTaskDialog = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    EditorBody, FooterPanel: TTyPanel;
    NameLabel, DetailsLabel, StatusLabel, OwnerLabel, TagLabel, ChecklistLabel: TTyLabel;
    NameEdit: TTyEdit;
    DetailsEdit: TTyMemo;
    LanePicker, PersonPicker, TagPicker: TTyComboBox;
    Checklist: TTyCheckListBox;
    SaveButton, CancelButton: TTyButton;
    procedure NameChanged(Sender: TObject);
  public
    function EditTask(var Task: TBoardTask; Creating: Boolean): Boolean;
    procedure AfterConstruction; override;
  end;

implementation

uses
  modern_design_theme;

{$R *.lfm}

resourcestring
  rsNewTask = 'New task';
  rsEditTask = 'Edit task';

procedure TBoardTaskDialog.NameChanged(Sender: TObject);
begin
  SaveButton.Enabled := Trim(NameEdit.Text) <> '';
end;

function TBoardTaskDialog.EditTask(var Task: TBoardTask; Creating: Boolean): Boolean;
var
  Lane: TBoardLane;
  Person: TBoardPerson;
  LabelTag: TBoardTag;
  Check: TBoardCheck;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(Controller);
  if Creating then Caption := rsNewTask else Caption := rsEditTask;
  WindowBar.Caption := Caption;
  for Lane := Low(TBoardLane) to High(TBoardLane) do LanePicker.Items.Add(LaneName(Lane));
  for Person := Low(TBoardPerson) to High(TBoardPerson) do PersonPicker.Items.Add(PersonName(Person));
  for LabelTag := Low(TBoardTag) to High(TBoardTag) do TagPicker.Items.Add(TagName(LabelTag));
  for Check := Low(TBoardCheck) to High(TBoardCheck) do
  begin
    Checklist.Items.Add(CheckName(Check));
    Checklist.Checked[Ord(Check)] := Check in Task.Checked;
  end;
  NameEdit.Text := Task.Title;
  DetailsEdit.Text := Task.Details;
  LanePicker.ItemIndex := Ord(Task.Lane);
  PersonPicker.ItemIndex := Ord(Task.Assignee);
  TagPicker.ItemIndex := Ord(Task.LabelTag);
  NameChanged(NameEdit);
  ActiveControl := NameEdit;
  Result := (ShowModal = mrOK) and (Trim(NameEdit.Text) <> '');
  if not Result then Exit;
  Task.Title := Trim(NameEdit.Text);
  Task.Details := Trim(DetailsEdit.Text);
  Task.Lane := TBoardLane(LanePicker.ItemIndex);
  Task.Assignee := TBoardPerson(PersonPicker.ItemIndex);
  Task.LabelTag := TBoardTag(TagPicker.ItemIndex);
  Task.Checked := [];
  for Check := Low(TBoardCheck) to High(TBoardCheck) do
    if Checklist.Checked[Ord(Check)] then Include(Task.Checked, Check);
end;

procedure TBoardTaskDialog.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
