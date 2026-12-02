unit calendar_event_dialog;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, DateUtils, Forms, Controls,
  tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.Edit, tyControls.ComboBox, tyControls.CheckBox, tyControls.DateTimePicker,
  tyControls.Memo, tyControls.Button, tyControls.Controller, calendar_data;

type
  TCalendarEventDialog = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    Body: TTyPanel;
    TitleLabel: TTyLabel;
    TitleEdit: TTyEdit;
    CategoryLabel: TTyLabel;
    CategoryPicker: TTyComboBox;
    AllDayCheck: TTyCheckBox;
    StartLabel: TTyLabel;
    StartDate: TTyDateTimePicker;
    StartTime: TTyDateTimePicker;
    EndLabel: TTyLabel;
    EndDate: TTyDateTimePicker;
    EndTime: TTyDateTimePicker;
    LocationLabel: TTyLabel;
    LocationEdit: TTyEdit;
    NotesLabel: TTyLabel;
    NotesEdit: TTyMemo;
    FeedbackLabel: TTyLabel;
    Footer: TTyPanel;
    FooterRule: TTyPanel;
    DeleteButton: TTyButton;
    CancelButton: TTyButton;
    SaveButton: TTyButton;
    procedure FormCreate(Sender: TObject);
    procedure FieldChanged(Sender: TObject);
    procedure AllDayChanged(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
  private
    FDraft: TPlannerEvent;
    FConfirmDelete: Boolean;
    FReady: Boolean;
  public
    procedure LoadEvent(const AEvent: TPlannerEvent; AExisting: Boolean);
    property Draft: TPlannerEvent read FDraft;
    procedure AfterConstruction; override;
  end;

implementation

uses
  modern_design_theme;

{$R *.lfm}

resourcestring
  rsEditEvent = 'Edit event';
  rsNeedTitle = 'Enter an event title.';
  rsNeedTimeRange = 'The event must end after it starts.';
  rsNeedDayRange = 'The end date must be on or after the start date.';
  rsDelete = 'Delete';
  rsConfirmDelete = 'Click Delete event to remove this event.';
  rsDeleteEvent = 'Delete event';
  rsStartDate = 'Start date';
  rsStartTime = 'Start time';
  rsEndDate = 'End date';
  rsEndTime = 'End time';

procedure TCalendarEventDialog.FormCreate(Sender: TObject);
var
  Category: TCalendarCategory;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(Controller);
  for Category := Low(TCalendarCategory) to High(TCalendarCategory) do
    CategoryPicker.Items.Add(CategoryName(Category));
  TitleEdit.AccessibleName := TitleLabel.Caption;
  CategoryPicker.AccessibleName := CategoryLabel.Caption;
  StartDate.AccessibleName := rsStartDate;
  StartTime.AccessibleName := rsStartTime;
  EndDate.AccessibleName := rsEndDate;
  EndTime.AccessibleName := rsEndTime;
  LocationEdit.AccessibleName := LocationLabel.Caption;
  NotesEdit.AccessibleName := NotesLabel.Caption;
  ActiveControl := TitleEdit;
end;

procedure TCalendarEventDialog.LoadEvent(const AEvent: TPlannerEvent; AExisting: Boolean);
begin
  FReady := False;
  FDraft := AEvent;
  if AExisting then
  begin
    Caption := rsEditEvent;
    WindowBar.Caption := rsEditEvent;
  end;
  DeleteButton.Visible := AExisting;
  TitleEdit.Text := AEvent.Title;
  CategoryPicker.ItemIndex := Ord(AEvent.Category);
  LocationEdit.Text := AEvent.Location;
  NotesEdit.Lines.Text := AEvent.Notes;
  AllDayCheck.Checked := AEvent.AllDay;
  StartDate.DateTime := DateOf(AEvent.StartsAt);
  if AEvent.AllDay then
  begin
    EndDate.DateTime := IncDay(DateOf(AEvent.EndsAt), -1);
    StartTime.DateTime := EncodeTime(9, 0, 0, 0);
    EndTime.DateTime := EncodeTime(10, 0, 0, 0);
  end
  else
  begin
    EndDate.DateTime := DateOf(AEvent.EndsAt);
    StartTime.DateTime := TimeOf(AEvent.StartsAt);
    EndTime.DateTime := TimeOf(AEvent.EndsAt);
  end;
  FReady := True;
  AllDayChanged(AllDayCheck);
  TitleEdit.SelectAll;
end;

procedure TCalendarEventDialog.FieldChanged(Sender: TObject);
begin
  if not FReady then Exit;
  FeedbackLabel.Caption := '';
  if FConfirmDelete then
  begin
    FConfirmDelete := False;
    DeleteButton.Caption := rsDelete;
  end;
end;

procedure TCalendarEventDialog.AllDayChanged(Sender: TObject);
begin
  if not FReady then Exit;
  StartTime.Enabled := not AllDayCheck.Checked;
  EndTime.Enabled := not AllDayCheck.Checked;
  FieldChanged(Sender);
end;

procedure TCalendarEventDialog.SaveClick(Sender: TObject);
var
  StartAt, EndAt: TDateTime;
begin
  FieldChanged(Sender);
  case ValidateEvent(TitleEdit.Text, StartDate.Date, StartTime.Time, EndDate.Date,
    EndTime.Time, AllDayCheck.Checked, StartAt, EndAt) of
    evTitle:
      begin
        FeedbackLabel.Caption := rsNeedTitle;
        TitleEdit.SetFocus;
        Exit;
      end;
    evRange:
      begin
        if AllDayCheck.Checked then FeedbackLabel.Caption := rsNeedDayRange
        else FeedbackLabel.Caption := rsNeedTimeRange;
        EndDate.SetFocus;
        Exit;
      end;
  end;
  FDraft.Title := Trim(TitleEdit.Text);
  FDraft.Category := TCalendarCategory(CategoryPicker.ItemIndex);
  FDraft.Location := Trim(LocationEdit.Text);
  FDraft.Notes := TrimRight(NotesEdit.Lines.Text);
  FDraft.AllDay := AllDayCheck.Checked;
  FDraft.StartsAt := StartAt;
  FDraft.EndsAt := EndAt;
  ModalResult := mrOK;
end;

procedure TCalendarEventDialog.DeleteClick(Sender: TObject);
begin
  if FConfirmDelete then
  begin
    ModalResult := mrAbort;
    Exit;
  end;
  FConfirmDelete := True;
  FeedbackLabel.Caption := rsConfirmDelete;
  DeleteButton.Caption := rsDeleteEvent;
end;

procedure TCalendarEventDialog.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
