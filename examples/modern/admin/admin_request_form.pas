unit admin_request_form;

{$mode objfpc}{$H+}{$codepage utf8}

{ New request: a three-step form. The steps are clickable, so a requester can go
  back to any part of the form; a failed submit marks the step that needs work. }

interface

uses
  Classes, Types, Controls, Forms, tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.Card, tyControls.Steps, tyControls.Edit, tyControls.ComboBox,
  tyControls.NumericEdit, tyControls.DateTimePicker, tyControls.ColorButton,
  tyControls.TrackBar, tyControls.ToggleSwitch, tyControls.TreeView,
  tyControls.TreeSelect, tyControls.Cascader, tyControls.Transfer, tyControls.Memo,
  tyControls.CheckBox, tyControls.RadioGroup, tyControls.Alert, tyControls.Button,
  tyControls.Image, tyControls.Icons.Lucide, tyControls.Notification,
  tyControls.TabSheet, tyControls.Controller, admin_requests_data;

type
  TAdminNewRequestForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    RequestArea: TTyPanel;
    PageTitle: TTyLabel;
    PageSubtitle: TTyLabel;
    ContentHost: TTyPanel;
    SummaryCard: TTyCard;
    SummaryTitle: TTyLabel;
    SummaryNote: TTyLabel;
    SummaryRule: TTyPanel;
    TitleKey, TitleValue: TTyLabel;
    KindKey, KindValue, AmountKey, AmountValue, DueKey, DueValue: TTyLabel;
    PriorityKey, PriorityValue, DepartmentKey, DepartmentValue: TTyLabel;
    LocationKey, LocationValue, ApproversKey, ApproversValue: TTyLabel;
    NotifyKey, NotifyValue: TTyLabel;
    RoutingAlert: TTyAlert;
    WizardCard: TTyCard;
    FlowSteps: TTySteps;
    StepsRule: TTyPanel;
    DetailsStep: TTyPanel;
    TitleLabel: TTyLabel;
    TitleBox: TTyEdit;
    KindLabel: TTyLabel;
    KindBox: TTyComboBox;
    AmountLabel: TTyLabel;
    AmountBox: TTyNumericEdit;
    DueLabel: TTyLabel;
    DueBox: TTyDateTimePicker;
    ColorLabel: TTyLabel;
    ColorBox: TTyColorButton;
    PriorityLabel: TTyLabel;
    PriorityBar: TTyTrackBar;
    UrgencyLabel: TTyLabel;
    UrgentSwitch: TTyToggleSwitch;
    DetailsHint: TTyLabel;
    RoutingStep: TTyPanel;
    DepartmentLabel: TTyLabel;
    DepartmentBox: TTyTreeSelect;
    LocationLabel: TTyLabel;
    LocationBox: TTyCascader;
    ApproversLabel: TTyLabel;
    ApproversBox: TTyTransfer;
    RoutingHint: TTyLabel;
    ReviewStep: TTyPanel;
    NoteLabel: TTyLabel;
    NoteBox: TTyMemo;
    NotifyCheck: TTyCheckBox;
    ChannelLabel: TTyLabel;
    ChannelGroup: TTyRadioGroup;
    SubmitAlert: TTyAlert;
    DoneStep: TTyPanel;
    DoneTile: TTyPanel;
    DoneIcon: TTyImage;
    DoneTitle: TTyLabel;
    DoneNote: TTyLabel;
    ViewRequestsButton: TTyButton;
    AnotherButton: TTyButton;
    FooterRule: TTyPanel;
    ResetButton: TTyButton;
    BackButton: TTyButton;
    NextButton: TTyButton;
    SubmitButton: TTyButton;
    SubmitToast: TTyNotification;
    DoneIcons: TTyLucideImageList;
    procedure StepChanged(Sender: TObject);
    procedure FieldChanged(Sender: TObject);
    procedure DepartmentsDropDown(Sender: TObject);
    procedure BackClicked(Sender: TObject);
    procedure NextClicked(Sender: TObject);
    procedure SubmitClicked(Sender: TObject);
    procedure ResetClicked(Sender: TObject);
    procedure ViewRequestsClicked(Sender: TObject);
    procedure ToastArea(Sender: TObject; var AArea: TRect);
  private
    FBook: TAdminRequestBook;
    FOnOpenRequests: TNotifyEvent;
    FDepartmentID: Integer;
    FUpdating: Boolean;
    FProblemControl: TWinControl;
    procedure LocalizeLists;
    procedure RebuildDepartments;
    procedure RebuildApprovers(ADefaults: Boolean);
    procedure UpdateSummary;
    procedure LayoutSummary;
    procedure ShowStep;
    function FindProblem(out AStep: Integer): string;
    procedure Revalidate;
  public
    procedure AfterConstruction; override;
    procedure Mount(ABook: TAdminRequestBook; APage: TTyTabSheet; AHost: TCustomForm);
    procedure ApplyAppearance;
    property OnOpenRequests: TNotifyEvent read FOnOpenRequests write FOnOpenRequests;
  end;

function MountNewRequest(AOwner: TComponent; ABook: TAdminRequestBook;
  APage: TTyTabSheet; AHost: TCustomForm): TAdminNewRequestForm;

implementation

uses
  SysUtils, Math, admin_data, tyControls.Types, modern_design_theme;

{$R *.lfm}

const
  { The sample directory's ops lead and finance reviewer approve a new request unless
    the requester changes them. }
  DefaultApproverIDs: array[0..1] of Integer = (1002, 1008);
  FinanceThreshold = 10000;
  { The colour button's own default, which the form file leaves unstated. }
  DefaultLabelColor = $FF3B82F6;

resourcestring
  rsStepDetails = 'Basic details';
  rsStepRouting = 'Approval routing';
  rsStepReview = 'Review and submit';
  rsChannelEmail = 'Email';
  rsChannelSms = 'SMS';
  rsChannelInApp = 'In-app message';
  rsNotSet = 'Not set';
  rsNoUpdates = 'Off';
  rsPriorityValue = '%d of 100';
  rsPriorityUrgent = '%d of 100, urgent';
  rsFinanceTitle = 'Supplier quote needed';
  rsFinanceNote = 'Finance asks for one over ¥10,000.';
  rsManagerTitle = 'Two sign-offs';
  rsManagerNote = 'Your approvers, then Finance.';
  rsNotReady = 'This request is not ready yet';
  rsNeedTitle = 'Basic details: add a title.';
  rsNeedAmount = 'Basic details: enter an amount above zero.';
  rsNeedDepartment = 'Approval routing: choose the paying department.';
  rsNeedApprovers = 'Approval routing: add at least one approver.';
  rsDoneNote = '%s is waiting for %s.';
  { Its own separator: an English sentence follows a space, a Chinese one does not. }
  rsDoneNotify = ' Progress updates: %s.';
  rsSubmittedToast = '%s "%s" is waiting for %s.';

function MountNewRequest(AOwner: TComponent; ABook: TAdminRequestBook;
  APage: TTyTabSheet; AHost: TCustomForm): TAdminNewRequestForm;
begin
  Result := TAdminNewRequestForm.Create(AOwner);
  try
    Result.Mount(ABook, APage, AHost);
  except
    Result.Free;
    raise;
  end;
end;

procedure TAdminNewRequestForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

procedure TAdminNewRequestForm.Mount(ABook: TAdminRequestBook; APage: TTyTabSheet;
  AHost: TCustomForm);
begin
  FBook := ABook;
  FUpdating := True;
  try
    LocalizeLists;
    AutoScale;
    { Align within the tab while the hidden form keeps its streamed controls and events. }
    RequestArea.Parent := APage;
    SubmitToast.HostForm := AHost;
    RebuildDepartments;
    RebuildApprovers(True);
  finally
    FUpdating := False;
  end;
  ApplyAppearance;
  UpdateSummary;
  ShowStep;
end;

procedure TAdminNewRequestForm.ApplyAppearance;
begin
  DoneIcons.GlyphColor := TyDefaultController.Model.ResolveColorToken('--admin-teal-ink',
    TyRGB(8, 120, 99));
end;

procedure TAdminNewRequestForm.LocalizeLists;

  procedure TranslateItem(AItems: TStrings; const AOriginal, ATranslation: string);
  var
    Index: Integer;
  begin
    if AOriginal = ATranslation then Exit;
    Index := AItems.IndexOf(AOriginal);
    if Index >= 0 then AItems[Index] := ATranslation;
  end;

var
  Kind: Integer;
begin
  { Item lists are plain strings, which the form translator leaves alone. Match the
    source values so an edit made in the designer survives at runtime. }
  Kind := KindBox.ItemIndex;
  TranslateItem(KindBox.Items, 'Purchase', RequestKindName(rkPurchase));
  TranslateItem(KindBox.Items, 'Reimbursement', RequestKindName(rkReimbursement));
  TranslateItem(KindBox.Items, 'Service', RequestKindName(rkService));
  TranslateItem(KindBox.Items, 'Other', RequestKindName(rkOther));
  KindBox.ItemIndex := Kind;
  TranslateItem(FlowSteps.Items, 'Basic details', rsStepDetails);
  TranslateItem(FlowSteps.Items, 'Approval routing', rsStepRouting);
  TranslateItem(FlowSteps.Items, 'Review and submit', rsStepReview);
  TranslateItem(ChannelGroup.Items, 'Email', rsChannelEmail);
  TranslateItem(ChannelGroup.Items, 'SMS', rsChannelSms);
  TranslateItem(ChannelGroup.Items, 'In-app message', rsChannelInApp);
end;

function DepartmentAt(ATree: TTyTreeView; ANode: PTyTreeNode): Integer;
var
  Index: Integer;
begin
  Result := 0;
  if ANode <> nil then
    for Index := 0 to ATree.Items.Count - 1 do
      if ATree.Items[Index].Node = ANode then
        Exit(PtrUInt(ATree.Items[Index].Data));
end;

procedure TAdminNewRequestForm.RebuildDepartments;
var
  SelectedItem: TTyTreeNodeItem;
  Selected: PTyTreeNode;

  procedure AddChildren(AParent: TTyTreeNodeItem; AParentID: Integer);
  var
    Entry: TManagementEntry;
    Child: TTyTreeNodeItem;
  begin
    for Entry in FBook.Departments^ do
      if Entry.ParentID = AParentID then
      begin
        Child := DepartmentBox.Items.AddChild(AParent, Entry.Name);
        Child.Data := Pointer(PtrUInt(Entry.ID));
        Child.Expanded := True;
        if Entry.ID = FDepartmentID then SelectedItem := Child;
        AddChildren(Child, Entry.ID);
      end;
  end;

var
  WasUpdating: Boolean;
begin
  if (FBook = nil) or (FBook.Departments = nil) then Exit;
  WasUpdating := FUpdating;
  FUpdating := True;
  try
    { The departments page can rename or remove a department, so the tree is built
      from the directory each time it opens. Drop the old node before its tree goes. }
    DepartmentBox.SelectedNode := nil;
    SelectedItem := nil;
    DepartmentBox.Items.BeginUpdate;
    try
      DepartmentBox.Items.Clear;
      AddChildren(nil, 0);
    finally
      DepartmentBox.Items.EndUpdate;
    end;
    { The tree makes its nodes at EndUpdate: only now does the picked item have one. }
    Selected := nil;
    if SelectedItem <> nil then Selected := SelectedItem.Node;
    DepartmentBox.SelectedNode := Selected;
    if Selected = nil then FDepartmentID := 0;
  finally
    FUpdating := WasUpdating;
  end;
end;

procedure TAdminNewRequestForm.RebuildApprovers(ADefaults: Boolean);
var
  ActiveNames, Chosen, Available: TStringList;
  Entry: TDirectoryEntry;
  Index: Integer;
  WasUpdating: Boolean;
begin
  if (FBook = nil) or (FBook.Users = nil) then Exit;
  WasUpdating := FUpdating;
  FUpdating := True;
  ActiveNames := TStringList.Create;
  Chosen := TStringList.Create;
  Available := TStringList.Create;
  try
    for Entry in FBook.Users^ do
      if Entry.Active then
      begin
        ActiveNames.Add(Entry.Name);
        if ADefaults and ((Entry.ID = DefaultApproverIDs[0]) or
          (Entry.ID = DefaultApproverIDs[1])) then Chosen.Add(Entry.Name);
      end;
    { Keep the chosen order; an approver whose account was disabled since leaves it. }
    if not ADefaults then
      for Index := 0 to ApproversBox.Selected.Count - 1 do
        if ActiveNames.IndexOf(ApproversBox.Selected[Index]) >= 0 then
          Chosen.Add(ApproversBox.Selected[Index]);
    for Index := 0 to ActiveNames.Count - 1 do
      if Chosen.IndexOf(ActiveNames[Index]) < 0 then Available.Add(ActiveNames[Index]);
    ApproversBox.Items := Available;
    ApproversBox.Selected := Chosen;
  finally
    Available.Free;
    Chosen.Free;
    ActiveNames.Free;
    FUpdating := WasUpdating;
  end;
end;

procedure TAdminNewRequestForm.UpdateSummary;

  function Pick(const AText: string): string;
  begin
    if Trim(AText) = '' then Result := rsNotSet
    else Result := AText;
  end;

var
  Names: string;
  Index: Integer;
begin
  TitleValue.Caption := Pick(Trim(TitleBox.Text));
  KindValue.Caption := Pick(KindBox.Text);
  AmountValue.Caption := MoneyText(AmountBox.Value);
  DueValue.Caption := FormatDateTime('yyyy-mm-dd', DueBox.Date);
  if UrgentSwitch.Checked then
    PriorityValue.Caption := Format(rsPriorityUrgent, [PriorityBar.Position])
  else
    PriorityValue.Caption := Format(rsPriorityValue, [PriorityBar.Position]);
  DepartmentValue.Caption := Pick(DepartmentBox.Text);
  LocationValue.Caption := Pick(LocationBox.Text);
  Names := '';
  for Index := 0 to ApproversBox.Selected.Count - 1 do
  begin
    if Names <> '' then Names := Names + rsNameSeparator;
    Names := Names + ApproversBox.Selected[Index];
  end;
  ApproversValue.Caption := Pick(Names);
  if NotifyCheck.Checked and (ChannelGroup.ItemIndex >= 0) then
    NotifyValue.Caption := ChannelGroup.Items[ChannelGroup.ItemIndex]
  else
    NotifyValue.Caption := rsNoUpdates;
  LayoutSummary;
  if AmountBox.Value > FinanceThreshold then
  begin
    RoutingAlert.AlertType := atWarning;
    RoutingAlert.Message := rsFinanceTitle;
    RoutingAlert.Description := rsFinanceNote;
  end
  else
  begin
    RoutingAlert.AlertType := atInfo;
    RoutingAlert.Message := rsManagerTitle;
    RoutingAlert.Description := rsManagerNote;
  end;
end;

procedure TAdminNewRequestForm.LayoutSummary;
var
  Keys, Values: array[0..8] of TTyLabel;
  Index, Y, Gap: Integer;
begin
  Keys[0] := TitleKey;       Values[0] := TitleValue;
  Keys[1] := KindKey;        Values[1] := KindValue;
  Keys[2] := AmountKey;      Values[2] := AmountValue;
  Keys[3] := DueKey;         Values[3] := DueValue;
  Keys[4] := PriorityKey;    Values[4] := PriorityValue;
  Keys[5] := DepartmentKey;  Values[5] := DepartmentValue;
  Keys[6] := LocationKey;    Values[6] := LocationValue;
  Keys[7] := ApproversKey;   Values[7] := ApproversValue;
  Keys[8] := NotifyKey;      Values[8] := NotifyValue;
  { A long title or route wraps; the rows below it move down instead of overlapping. }
  Gap := (8 * TitleKey.Font.PixelsPerInch + 48) div 96;
  Y := TitleKey.Top;
  for Index := Low(Keys) to High(Keys) do
  begin
    Keys[Index].Top := Y;
    Values[Index].Top := Y;
    Values[Index].AdjustSize;
    Inc(Y, Max(Keys[Index].Height, Values[Index].Height) + Gap);
  end;
end;

procedure TAdminNewRequestForm.ShowStep;
var
  Index: Integer;
  Finished: Boolean;
begin
  Index := FlowSteps.StepIndex;
  Finished := Index >= FlowSteps.Count;
  DetailsStep.Visible := Index <= 0;
  RoutingStep.Visible := Index = 1;
  ReviewStep.Visible := Index = 2;
  DoneStep.Visible := Finished;
  FooterRule.Visible := not Finished;
  ResetButton.Visible := not Finished;
  BackButton.Visible := (Index >= 1) and not Finished;
  NextButton.Visible := Index < 2;
  SubmitButton.Visible := Index = 2;
  { A submitted request is done: its steps are a record now, not a way back in. }
  FlowSteps.Clickable := not Finished;
end;

procedure TAdminNewRequestForm.StepChanged(Sender: TObject);
begin
  if FlowSteps.StepIndex = 1 then RebuildApprovers(False);
  ShowStep;
  if (FlowSteps.ErrorIndex >= 0) and (FlowSteps.ErrorIndex = FlowSteps.StepIndex) and
    Assigned(FProblemControl) and FProblemControl.CanFocus then
    FProblemControl.SetFocus;
end;

procedure TAdminNewRequestForm.FieldChanged(Sender: TObject);
begin
  if FUpdating then Exit;
  if Sender = DepartmentBox then
    FDepartmentID := DepartmentAt(DepartmentBox.Tree, DepartmentBox.SelectedNode);
  UpdateSummary;
  if FlowSteps.ErrorIndex >= 0 then Revalidate;
end;

procedure TAdminNewRequestForm.DepartmentsDropDown(Sender: TObject);
begin
  RebuildDepartments;
end;

function TAdminNewRequestForm.FindProblem(out AStep: Integer): string;
begin
  AStep := -1;
  FProblemControl := nil;
  Result := '';
  if Trim(TitleBox.Text) = '' then
  begin
    AStep := 0;
    FProblemControl := TitleBox;
    Exit(rsNeedTitle);
  end;
  if AmountBox.Value <= 0 then
  begin
    AStep := 0;
    FProblemControl := AmountBox;
    Exit(rsNeedAmount);
  end;
  if FDepartmentID = 0 then
  begin
    AStep := 1;
    FProblemControl := DepartmentBox;
    Exit(rsNeedDepartment);
  end;
  if ApproversBox.Selected.Count = 0 then
  begin
    AStep := 1;
    FProblemControl := ApproversBox;
    Exit(rsNeedApprovers);
  end;
end;

procedure TAdminNewRequestForm.Revalidate;
var
  Step: Integer;
  Problem: string;
begin
  Problem := FindProblem(Step);
  { The mark follows the first step that still needs work, wherever the requester is. }
  FlowSteps.ErrorIndex := Step;
  SubmitAlert.Visible := Step >= 0;
  if Step >= 0 then
  begin
    SubmitAlert.Message := rsNotReady;
    SubmitAlert.Description := Problem;
  end;
end;

procedure TAdminNewRequestForm.BackClicked(Sender: TObject);
begin
  if FlowSteps.StepIndex > 0 then FlowSteps.StepIndex := FlowSteps.StepIndex - 1;
end;

procedure TAdminNewRequestForm.NextClicked(Sender: TObject);
begin
  if FlowSteps.StepIndex < FlowSteps.Count - 1 then
    FlowSteps.StepIndex := FlowSteps.StepIndex + 1;
end;

procedure TAdminNewRequestForm.SubmitClicked(Sender: TObject);
var
  Entry: TRequestEntry;
  Index: Integer;
begin
  Revalidate;
  if FlowSteps.ErrorIndex >= 0 then Exit;
  Entry := Default(TRequestEntry);
  Entry.ID := FBook.NextID;
  Entry.Title := Trim(TitleBox.Text);
  Entry.Kind := TRequestKind(Max(0, KindBox.ItemIndex));
  Entry.Amount := AmountBox.Value;
  Entry.DepartmentID := FDepartmentID;
  Entry.Location := LocationBox.Text;
  for Index := 0 to ApproversBox.Selected.Count - 1 do
  begin
    if Entry.Approvers <> '' then Entry.Approvers := Entry.Approvers + rsNameSeparator;
    Entry.Approvers := Entry.Approvers + ApproversBox.Selected[Index];
  end;
  Entry.Note := Trim(NoteBox.Text);
  Entry.Submitted := DemoToday + Frac(Now);
  Entry.Changed := Entry.Submitted;
  Entry.Due := DueBox.Date;
  Entry.Status := rqInReview;
  Entry.Stage := 1;
  Entry.Urgent := UrgentSwitch.Checked;
  Entry.LabelColor := ColorBox.SelectedColor;
  Entry.Priority := PriorityBar.Position;
  if NotifyCheck.Checked and (ChannelGroup.ItemIndex >= 0) then
    Entry.NotifyBy := ChannelGroup.Items[ChannelGroup.ItemIndex];
  FBook.Add(Entry);
  DoneNote.Caption := Format(rsDoneNote, [RequestCode(Entry.ID), StageName(Entry.Stage)]);
  if Entry.NotifyBy <> '' then
    DoneNote.Caption := DoneNote.Caption + Format(rsDoneNotify, [Entry.NotifyBy]);
  SubmitToast.Message := Format(rsSubmittedToast,
    [RequestCode(Entry.ID), Entry.Title, StageName(Entry.Stage)]);
  SubmitToast.Show;
  { One past the last step: every step is done, which is what a sent request is. }
  FlowSteps.StepIndex := FlowSteps.Count;
end;

procedure TAdminNewRequestForm.ResetClicked(Sender: TObject);
begin
  FUpdating := True;
  try
    TitleBox.Text := '';
    KindBox.ItemIndex := 0;
    AmountBox.Value := 0;
    DueBox.Date := DemoToday + 14;
    PriorityBar.Position := 60;
    UrgentSwitch.Checked := False;
    ColorBox.SelectedColor := DefaultLabelColor;
    FDepartmentID := 0;
    DepartmentBox.ClearSelection;
    LocationBox.Clear;
    RebuildApprovers(True);
    NoteBox.Clear;
    NotifyCheck.Checked := True;
    ChannelGroup.ItemIndex := 0;
    SubmitAlert.Visible := False;
    FlowSteps.ErrorIndex := -1;
  finally
    FUpdating := False;
  end;
  UpdateSummary;
  FlowSteps.StepIndex := 0;
  ShowStep;
end;

procedure TAdminNewRequestForm.ViewRequestsClicked(Sender: TObject);
begin
  if Assigned(FOnOpenRequests) then FOnOpenRequests(Self);
end;

procedure TAdminNewRequestForm.ToastArea(Sender: TObject; var AArea: TRect);
var
  PageTop: Integer;
begin
  { Pop-ups stack over the page, below the search bar and the tabs. }
  if not RequestArea.IsVisible then Exit;
  PageTop := RequestArea.ClientToScreen(Point(0, 0)).Y;
  if PageTop > AArea.Top then AArea.Top := PageTop;
end;

end.
