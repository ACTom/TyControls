unit admin_alerts;

{$mode objfpc}{$H+}{$codepage utf8}

{ Alerts: open incidents as inline alert bars, a health check, and the settings for
  the pop-ups that announce new alerts. }

interface

uses
  Classes, Types, Controls, Forms, ExtCtrls, tyControls.Form, tyControls.Panel,
  tyControls.TyLabel, tyControls.GlyphButtons, tyControls.Icons.Lucide, tyControls.Card,
  tyControls.ActivityIndicator, tyControls.Badge, tyControls.ProgressBar,
  tyControls.Button, tyControls.Segmented, tyControls.CheckBox, tyControls.Alert,
  tyControls.Empty, tyControls.ListBox, tyControls.Popover, tyControls.Notification,
  tyControls.TabSheet, tyControls.Controller;

type
  TAdminAlertsForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    AlertsArea: TTyPanel;
    PageTitle: TTyLabel;
    PageSubtitle: TTyLabel;
    AcknowledgeButton: TTyGlyphButton;
    ContentHost: TTyPanel;
    SideColumn: TTyPanel;
    HealthCard: TTyCard;
    HealthTitle: TTyLabel;
    HealthSpinner: TTyActivityIndicator;
    LiveDot: TTyBadge;
    HealthStatus: TTyLabel;
    HealthProgress: TTyProgressBar;
    HealthDetail: TTyLabel;
    RunCheckButton: TTyButton;
    SettingsCard: TTyCard;
    SettingsTitle: TTyLabel;
    TipButton: TTyGlyphButton;
    CornerLabel: TTyLabel;
    CornerSwitch: TTySegmented;
    KeepErrorsCheck: TTyCheckBox;
    PauseCheck: TTyCheckBox;
    AnimateCheck: TTyCheckBox;
    SettingsRule: TTyPanel;
    TryLabel: TTyLabel;
    TestButton: TTyButton;
    OutageButton: TTyButton;
    TryNote: TTyLabel;
    OpenCard: TTyCard;
    OpenTitle: TTyLabel;
    OpenCount: TTyBadge;
    OpenNote: TTyLabel;
    AlertList: TTyPanel;
    GatewayAlert: TTyAlert;
    DiskAlert: TTyAlert;
    MaintenanceAlert: TTyAlert;
    BackupAlert: TTyAlert;
    AlertsEmpty: TTyEmpty;
    ResolvedLabel: TTyLabel;
    ResolvedList: TTyListBox;
    FooterRule: TTyPanel;
    EventNote: TTyLabel;
    SnoozeButton: TTyGlyphButton;
    AckBox: TTyPanel;
    AckText: TTyLabel;
    AckConfirm: TTyButton;
    AckCancel: TTyButton;
    TipBox: TTyPanel;
    TipText: TTyLabel;
    SnoozeBox: TTyPanel;
    SnoozeText: TTyLabel;
    ResumeButton: TTyButton;
    AckPopover: TTyPopover;
    TipPopover: TTyPopover;
    SnoozePopover: TTyPopover;
    AlertToast: TTyNotification;
    ErrorToast: TTyNotification;
    CheckTimer: TTimer;
    ActionIcons: TTyLucideIconFont;
    procedure AcknowledgeClicked(Sender: TObject);
    procedure AckConfirmClicked(Sender: TObject);
    procedure AckCancelClicked(Sender: TObject);
    procedure AckShown(Sender: TObject);
    procedure AckHidden(Sender: TObject);
    procedure AlertClosed(Sender: TObject; var AllowClose: Boolean);
    procedure AlertAction(Sender: TObject; AAction: TTyAlertAction);
    procedure RunCheckClicked(Sender: TObject);
    procedure CheckTick(Sender: TObject);
    procedure SettingsChanged(Sender: TObject);
    procedure TipClicked(Sender: TObject);
    procedure TestClicked(Sender: TObject);
    procedure OutageClicked(Sender: TObject);
    procedure SnoozeClicked(Sender: TObject);
    procedure ResumeClicked(Sender: TObject);
    procedure ToastArea(Sender: TObject; var AArea: TRect);
  private
    FChecked: Integer;
    FSnoozed: Boolean;
    procedure LocalizeLists;
    procedure UpdateOpenCount;
    function ClosableCount: Integer;
    procedure UpdateHealth;
    procedure Notify(AToast: TTyNotification; const ATitle, AMessage: string);
  public
    procedure AfterConstruction; override;
    procedure Mount(APage: TTyTabSheet; AHost: TCustomForm);
  end;

function MountAlerts(AOwner: TComponent; APage: TTyTabSheet;
  AHost: TCustomForm): TAdminAlertsForm;

implementation

uses
  SysUtils, tyControls.Types, modern_design_theme;

{$R *.lfm}

const
  ServiceCount = 8;

resourcestring
  rsTopRight = 'Top right';
  rsBottomRight = 'Bottom right';
  rsResolved1 = '09:12  Cache hit rate back above 90%';
  rsResolved2 = '08:47  Mail relay queue drained';
  rsResolved3 = '07:30  Certificate for api.example.com renewed';
  rsAcknowledged = 'Acknowledged "%s".';
  rsAcknowledgedAll = 'Acknowledged %d alerts.';
  rsAcknowledgedOne = 'Acknowledged 1 alert.';
  rsAcknowledgedTitle = 'Alerts acknowledged';
  rsResolvedEntry = '%s  %s';
  rsRetryTitle = 'Retrying the payment gateway';
  rsRetryMessage = 'A test charge is on its way to settle.example.com.';
  rsRetryNote = 'Retried at %s. Still timing out.';
  rsCleanedTitle = 'Archive disk at 61%';
  rsCleanedNote = 'Removed 120 GB of exports older than 90 days.';
  rsCleaned = 'Cleaned up the archive disk.';
  rsChecking = 'Checking %d of %d services…';
  rsAllReachable = 'All %d services reachable';
  rsSomeDown = '%d of %d services reachable';
  rsCheckedAt = 'Last checked today at %s.';
  rsCheckPassedTitle = 'Health check passed';
  rsCheckPassed = 'Every service answered within 300 ms.';
  rsCheckFailedTitle = 'Health check found a problem';
  rsCheckFailed = 'The payment gateway did not answer.';
  rsTestTitle = 'Test notification';
  rsTestMessage = 'Pop-ups appear here when a new alert opens.';
  rsOutageTitle = 'Payment gateway unreachable';
  rsOutageMessage = 'settle.example.com stopped answering at %s.';
  rsOutageDescription = 'settle.example.com has timed out since %s. Retrying every 30 seconds.';
  rsSnoozed = 'Pop-ups snoozed for one hour.';
  rsResumed = 'Pop-ups are back on.';
  rsSnoozeButton = 'Snooze';
  rsResumeButton = 'Resume pop-ups';

function MountAlerts(AOwner: TComponent; APage: TTyTabSheet;
  AHost: TCustomForm): TAdminAlertsForm;
begin
  Result := TAdminAlertsForm.Create(AOwner);
  try
    Result.Mount(APage, AHost);
  except
    Result.Free;
    raise;
  end;
end;

procedure TAdminAlertsForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

procedure TAdminAlertsForm.Mount(APage: TTyTabSheet; AHost: TCustomForm);
begin
  LocalizeLists;
  AutoScale;
  { Align within the tab while the hidden form keeps its streamed controls and events. }
  AlertsArea.Parent := APage;
  AlertToast.HostForm := AHost;
  ErrorToast.HostForm := AHost;
  ResolvedList.Items.Add(rsResolved1);
  ResolvedList.Items.Add(rsResolved2);
  ResolvedList.Items.Add(rsResolved3);
  SettingsChanged(nil);
  UpdateOpenCount;
  UpdateHealth;
end;

procedure TAdminAlertsForm.LocalizeLists;
var
  Index: Integer;
begin
  Index := CornerSwitch.ItemIndex;
  CornerSwitch.Items.BeginUpdate;
  try
    if CornerSwitch.Items.Count = 2 then
    begin
      CornerSwitch.Items[0] := rsTopRight;
      CornerSwitch.Items[1] := rsBottomRight;
    end;
  finally
    CornerSwitch.Items.EndUpdate;
  end;
  CornerSwitch.ItemIndex := Index;
end;

procedure TAdminAlertsForm.UpdateOpenCount;
var
  Index, Open: Integer;
begin
  Open := 0;
  for Index := 0 to AlertList.ControlCount - 1 do
    if AlertList.Controls[Index].Visible then Inc(Open);
  OpenCount.Value := Open;
  AlertList.Visible := Open > 0;
  AlertsEmpty.Visible := Open = 0;
  { Acknowledge all closes what can be closed; with nothing left to close it has nothing
    to do. While its question is open the button stays disabled (AckShown). }
  if not AckPopover.Showing then AcknowledgeButton.Enabled := ClosableCount > 0;
end;

function TAdminAlertsForm.ClosableCount: Integer;
var
  Index: Integer;
  Control: TControl;
begin
  Result := 0;
  for Index := 0 to AlertList.ControlCount - 1 do
  begin
    Control := AlertList.Controls[Index];
    if Control.Visible and (Control is TTyAlert) and TTyAlert(Control).Closable then
      Inc(Result);
  end;
end;

procedure TAdminAlertsForm.UpdateHealth;
var
  Reachable: Integer;
begin
  Reachable := ServiceCount;
  if GatewayAlert.Visible then Dec(Reachable);
  if Reachable = ServiceCount then
  begin
    HealthStatus.Caption := Format(rsAllReachable, [ServiceCount]);
    LiveDot.StyleClass := 'admin-dot';
  end
  else
  begin
    HealthStatus.Caption := Format(rsSomeDown, [Reachable, ServiceCount]);
    LiveDot.StyleClass := 'admin-dot admin-dot-danger';
  end;
  { Between checks the bar shows the share of services that answered; while a check runs
    it shows how far the check has got. }
  if not CheckTimer.Enabled then
    HealthProgress.Position := Reachable * 100 div ServiceCount;
end;

procedure TAdminAlertsForm.Notify(AToast: TTyNotification; const ATitle, AMessage: string);
begin
  if FSnoozed then Exit;
  AToast.Title := ATitle;
  AToast.Message := AMessage;
  AToast.Show;
end;

procedure TAdminAlertsForm.AcknowledgeClicked(Sender: TObject);
begin
  AckPopover.Show;
end;

procedure TAdminAlertsForm.AckShown(Sender: TObject);
begin
  { One question at a time: the button that asked it waits for the answer. }
  AcknowledgeButton.Enabled := False;
end;

procedure TAdminAlertsForm.AckHidden(Sender: TObject);
begin
  AcknowledgeButton.Enabled := ClosableCount > 0;
end;

procedure TAdminAlertsForm.AckConfirmClicked(Sender: TObject);
var
  Index, Closed: Integer;
  Alert: TTyAlert;
begin
  AckPopover.Hide;
  Closed := 0;
  for Index := AlertList.ControlCount - 1 downto 0 do
    if AlertList.Controls[Index] is TTyAlert then
    begin
      Alert := TTyAlert(AlertList.Controls[Index]);
      if Alert.Visible and Alert.Closable then
      begin
        Alert.Close;
        Inc(Closed);
      end;
    end;
  if Closed = 1 then EventNote.Caption := rsAcknowledgedOne
  else EventNote.Caption := Format(rsAcknowledgedAll, [Closed]);
  AlertToast.NotificationType := atSuccess;
  Notify(AlertToast, rsAcknowledgedTitle, EventNote.Caption);
end;

procedure TAdminAlertsForm.AckCancelClicked(Sender: TObject);
begin
  AckPopover.Hide;
end;

procedure TAdminAlertsForm.AlertClosed(Sender: TObject; var AllowClose: Boolean);
var
  Alert: TTyAlert;
begin
  { Closing an alert acknowledges it: the bar hides itself, the history gains a line. }
  AllowClose := True;
  Alert := Sender as TTyAlert;
  ResolvedList.Items.Insert(0, Format(rsResolvedEntry,
    [FormatDateTime('hh:nn', Now), Alert.Message]));
  EventNote.Caption := Format(rsAcknowledged, [Alert.Message]);
  { The bar hides only after this handler returns; count it as gone already. }
  Alert.Visible := False;
  UpdateOpenCount;
  UpdateHealth;
end;

procedure TAdminAlertsForm.AlertAction(Sender: TObject; AAction: TTyAlertAction);
begin
  case AAction.Tag of
    1:
      begin
        GatewayAlert.Description := Format(rsRetryNote, [FormatDateTime('hh:nn', Now)]);
        AlertToast.NotificationType := atInfo;
        Notify(AlertToast, rsRetryTitle, rsRetryMessage);
      end;
    2:
      begin
        { The warning is resolved in place: the same bar turns into a success. }
        DiskAlert.AlertType := atSuccess;
        DiskAlert.Message := rsCleanedTitle;
        DiskAlert.Description := rsCleanedNote;
        AAction.Visible := False;
        EventNote.Caption := rsCleaned;
      end;
  end;
end;

procedure TAdminAlertsForm.RunCheckClicked(Sender: TObject);
begin
  FChecked := 0;
  HealthProgress.Position := 0;
  HealthSpinner.Visible := True;
  HealthSpinner.Active := True;
  RunCheckButton.Enabled := False;
  HealthStatus.Caption := Format(rsChecking, [1, ServiceCount]);
  CheckTimer.Enabled := True;
end;

procedure TAdminAlertsForm.CheckTick(Sender: TObject);
begin
  Inc(FChecked);
  HealthProgress.Position := FChecked * 100 div ServiceCount;
  if FChecked < ServiceCount then
  begin
    HealthStatus.Caption := Format(rsChecking, [FChecked + 1, ServiceCount]);
    Exit;
  end;
  CheckTimer.Enabled := False;
  HealthSpinner.Active := False;
  HealthSpinner.Visible := False;
  RunCheckButton.Enabled := True;
  HealthDetail.Caption := Format(rsCheckedAt, [FormatDateTime('hh:nn', Now)]);
  UpdateHealth;
  if GatewayAlert.Visible then
  begin
    AlertToast.NotificationType := atWarning;
    Notify(AlertToast, rsCheckFailedTitle, rsCheckFailed);
  end
  else
  begin
    AlertToast.NotificationType := atSuccess;
    Notify(AlertToast, rsCheckPassedTitle, rsCheckPassed);
  end;
end;

procedure TAdminAlertsForm.SettingsChanged(Sender: TObject);
var
  Corner: TTyNotificationPosition;
begin
  if CornerSwitch.ItemIndex = 1 then Corner := npBottomRight
  else Corner := npTopRight;
  AlertToast.Position := Corner;
  ErrorToast.Position := Corner;
  { An error that leaves on its own can be missed; Duration 0 keeps it until closed. }
  if KeepErrorsCheck.Checked then ErrorToast.Duration := 0
  else ErrorToast.Duration := TyNotificationDuration;
  AlertToast.PauseOnHover := PauseCheck.Checked;
  ErrorToast.PauseOnHover := PauseCheck.Checked;
  AckPopover.AnimationsEnabled := AnimateCheck.Checked;
  TipPopover.AnimationsEnabled := AnimateCheck.Checked;
  SnoozePopover.AnimationsEnabled := AnimateCheck.Checked;
end;

procedure TAdminAlertsForm.TipClicked(Sender: TObject);
begin
  TipPopover.Show;
end;

procedure TAdminAlertsForm.TestClicked(Sender: TObject);
begin
  AlertToast.NotificationType := atInfo;
  Notify(AlertToast, rsTestTitle, rsTestMessage);
end;

procedure TAdminAlertsForm.OutageClicked(Sender: TObject);
var
  Stamp: string;
begin
  Stamp := FormatDateTime('hh:nn', Now);
  GatewayAlert.Description := Format(rsOutageDescription, [Stamp]);
  GatewayAlert.Visible := True;
  GatewayAlert.Top := 0;
  UpdateOpenCount;
  UpdateHealth;
  Notify(ErrorToast, rsOutageTitle, Format(rsOutageMessage, [Stamp]));
end;

procedure TAdminAlertsForm.SnoozeClicked(Sender: TObject);
begin
  { The button says what pressing it does: while pop-ups are snoozed it resumes them, so
    the snooze stays visible after its panel closes. }
  if FSnoozed then
  begin
    ResumeClicked(Sender);
    Exit;
  end;
  FSnoozed := True;
  SnoozeButton.Caption := rsResumeButton;
  SnoozePopover.Show;
  EventNote.Caption := rsSnoozed;
end;

procedure TAdminAlertsForm.ResumeClicked(Sender: TObject);
begin
  FSnoozed := False;
  SnoozeButton.Caption := rsSnoozeButton;
  SnoozePopover.Hide;
  EventNote.Caption := rsResumed;
end;

procedure TAdminAlertsForm.ToastArea(Sender: TObject; var AArea: TRect);
var
  PageTop: Integer;
begin
  { Pop-ups stack over the page, below the search bar and the tabs. }
  if not AlertsArea.IsVisible then Exit;
  PageTop := AlertsArea.ClientToScreen(Point(0, 0)).Y;
  if PageTop > AArea.Top then AArea.Top := PageTop;
end;

end.
