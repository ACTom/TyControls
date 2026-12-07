unit admin_requests;

{$mode objfpc}{$H+}{$codepage utf8}

{ My requests: the requests a user raised, filtered by status or label, with the
  selected one's approval progress beside the list. }

interface

uses
  Classes, Types, Controls, Forms, tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.GlyphButtons, tyControls.Icons.Lucide, tyControls.GridPanel, tyControls.Card,
  tyControls.Sparkline, tyControls.Tag, tyControls.Steps, tyControls.Rating,
  tyControls.Button, tyControls.Segmented, tyControls.Grid, tyControls.Empty,
  tyControls.Pagination, tyControls.Notification, tyControls.TabSheet, tyControls.Painter,
  tyControls.Controller, admin_requests_data;

type
  TAdminRequestsForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    RequestsArea: TTyPanel;
    PageTitle: TTyLabel;
    PageSubtitle: TTyLabel;
    NewRequestButton: TTyGlyphButton;
    ContentHost: TTyPanel;
    MetricsLayout: TTyGridPanel;
    OpenCell, ApprovedCell, TurnaroundCell, ReturnedCell: TTyGridCell;
    OpenCard, ApprovedCard, TurnaroundCard, ReturnedCard: TTyCard;
    OpenLabel, OpenValue, OpenNote: TTyLabel;
    ApprovedLabel, ApprovedValue, ApprovedNote: TTyLabel;
    TurnaroundLabel, TurnaroundValue, TurnaroundNote: TTyLabel;
    ReturnedLabel, ReturnedValue, ReturnedNote: TTyLabel;
    OpenSpark, ApprovedSpark, TurnaroundSpark, ReturnedSpark: TTySparkline;
    DetailCard: TTyCard;
    DetailTitle: TTyLabel;
    DetailMeta: TTyLabel;
    StatusTag, UrgentTag, LabelTag1, LabelTag2: TTyTag;
    DetailRule1, DetailRule2, DetailRule3: TTyPanel;
    ProgressLabel: TTyLabel;
    ProgressSteps: TTySteps;
    StageNote: TTyLabel;
    AmountKey, AmountValue, DueKey, DueValue: TTyLabel;
    LocationKey, LocationValue, ApproversKey, ApproversValue: TTyLabel;
    NextLabel: TTyLabel;
    ActionButton: TTyButton;
    RatingStars: TTyRating;
    ActionNote: TTyLabel;
    ListCard: TTyCard;
    StatusFilter: TTySegmented;
    LabelFilterTag: TTyTag;
    RequestsGrid: TTyStringGrid;
    RequestsEmpty: TTyEmpty;
    ListFooter: TTyPanel;
    ResultCount: TTyLabel;
    RequestsPager: TTyPagination;
    RequestToast: TTyNotification;
    ActionIcons: TTyLucideIconFont;
    procedure NewRequestClicked(Sender: TObject);
    procedure FilterChanged(Sender: TObject);
    procedure PageChanged(Sender: TObject);
    procedure RequestSelected(Sender: TObject);
    procedure DrawRequestCell(Sender: TObject; ACol, ARow: Integer;
      const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
    procedure DenyEditing(Sender: TObject; ACol, ARow: Integer; var AAllow: Boolean);
    procedure LabelTagClicked(Sender: TObject);
    procedure LabelTagClosed(Sender: TObject; var AllowClose: Boolean);
    procedure LabelFilterClosed(Sender: TObject; var AllowClose: Boolean);
    procedure ActionClicked(Sender: TObject);
    procedure RatingChanged(Sender: TObject);
    procedure ToastArea(Sender: TObject; var AArea: TRect);
  private
    FBook: TAdminRequestBook;
    FMatches: array of Integer;
    FCurrent, FCurrentID: Integer;
    FLabelFilter: string;
    FRefreshing: Boolean;
    FOnNewRequest: TNotifyEvent;
    procedure LocalizeLists;
    procedure BookChanged(Sender: TObject);
    procedure UpdateMetrics;
    procedure ApplyFilter(AFirstPage: Boolean);
    procedure RenderPage;
    procedure ShowDetail(AIndex: Integer);
    procedure LayoutTags;
    function EntryAtRow(ARow: Integer): Integer;
  public
    procedure AfterConstruction; override;
    procedure Mount(ABook: TAdminRequestBook; APage: TTyTabSheet; AHost: TCustomForm);
    property OnNewRequest: TNotifyEvent read FOnNewRequest write FOnNewRequest;
  end;

function MountRequests(AOwner: TComponent; ABook: TAdminRequestBook;
  APage: TTyTabSheet; AHost: TCustomForm): TAdminRequestsForm;

implementation

uses
  SysUtils, Math, DateUtils, Graphics, LazUTF8, tyControls.Types, tyControls.StyleModel,
  tyControls.FontUnits, tyControls.Alert, modern_design_theme;

{$R *.lfm}

const
  RowsPerPage = 8;
  ColRequest = 0;
  ColAmount = 1;
  ColStatus = 2;
  ColSubmitted = 3;
  StatusClasses: array[TRequestStatus] of string = (
    'admin-tag', 'admin-tag admin-blue', 'admin-tag admin-teal', 'admin-tag admin-red');

resourcestring
  rsFilterAll = 'All';
  rsFilterInReview = 'In review';
  rsFilterReturned = 'Returned';
  rsFilterApproved = 'Approved';
  rsFilterDrafts = 'Drafts';
  rsColumnRequest = 'Request';
  rsColumnAmount = 'Amount';
  rsColumnStatus = 'Status';
  rsColumnSubmitted = 'Submitted on';
  rsNoRequests = 'No requests';
  rsOneRequest = 'One request';
  rsRequestRange = '%d requests, showing %d–%d';
  rsLabelFilter = 'Label: %s';
  rsMeta = '%s · %s · %s';
  rsMetaPriority = ' · priority %d';
  rsCodeKind = '%s · %s';
  rsNoneSelected = 'Select a request';
  rsNotSet = 'Not set';
  rsDraftNote = 'Not submitted yet. Submit it to start the approval.';
  rsWaitingNote = 'Waiting for %s since %s.';
  rsReturnedNote = '%s returned it on %s: %s';
  rsApprovedNote = 'Approved on %s. Purchasing has the go-ahead.';
  rsNextStep = 'Next step';
  rsRateTitle = 'How was it handled?';
  rsRateHint = 'Your rating helps approvers improve.';
  rsRated = 'Thanks. You rated it %.1f of 5.';
  rsSubmitAction = 'Submit for approval';
  rsRemindAction = 'Send a reminder';
  rsResubmitAction = 'Resubmit';
  rsSubmittedTitle = 'Request submitted';
  rsSubmittedMessage = '%s is waiting for %s.';
  rsReminderTitle = 'Reminder sent';
  rsReminderMessage = '%s will get a reminder about %s.';
  rsReminderNote = 'Reminder sent just now.';
  rsResubmittedTitle = 'Request resubmitted';
  rsLabelRemoved = 'Removed the label "%s".';

function MountRequests(AOwner: TComponent; ABook: TAdminRequestBook;
  APage: TTyTabSheet; AHost: TCustomForm): TAdminRequestsForm;
begin
  Result := TAdminRequestsForm.Create(AOwner);
  try
    Result.Mount(ABook, APage, AHost);
  except
    Result.Free;
    raise;
  end;
end;

function DateText(ATime: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd', ATime);
end;

function ApproverAt(const AEntry: TRequestEntry; AStage: Integer): string;
var
  Names: TStringArray;
begin
  Names := ApproverNames(AEntry.Approvers);
  if Length(Names) = 0 then Exit('');
  { Stage one is the first approver; Finance is the last one on the list. }
  if AStage <= 1 then Result := Names[0]
  else Result := Names[High(Names)];
end;

procedure TAdminRequestsForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

procedure TAdminRequestsForm.Mount(ABook: TAdminRequestBook; APage: TTyTabSheet;
  AHost: TCustomForm);
const
  Opened: array[0..11] of Double = (5, 7, 6, 8, 6, 9, 7, 6, 8, 5, 6, 4);
  Approved: array[0..11] of Double = (21, 24, 19, 27, 25, 30, 28, 26, 31, 29, 33, 37);
  Turnaround: array[0..11] of Double = (2.6, 2.4, 2.5, 2.2, 2.3, 2.1, 2.0, 2.2, 1.9, 2.0, 1.9, 1.8);
  Returned: array[0..11] of Double = (3, 2, 4, 1, 3, 2, 2, 3, 1, 2, 2, 1);
begin
  FBook := ABook;
  FCurrent := -1;
  FCurrentID := -1;
  LocalizeLists;
  AutoScale;
  { Align within the tab while the hidden form keeps its streamed controls and events. }
  RequestsArea.Parent := APage;
  RequestToast.HostForm := AHost;
  { Weekly samples: a sparkline takes its values from code, not from the form file. }
  OpenSpark.SetValues(Opened);
  ApprovedSpark.SetValues(Approved);
  TurnaroundSpark.SetValues(Turnaround);
  ReturnedSpark.SetValues(Returned);
  FBook.OnChanged := @BookChanged;
  UpdateMetrics;
  ApplyFilter(True);
end;

procedure TAdminRequestsForm.LocalizeLists;

  procedure TranslateItem(AItems: TStrings; const AOriginal, ATranslation: string);
  var
    Index: Integer;
  begin
    if AOriginal = ATranslation then Exit;
    Index := AItems.IndexOf(AOriginal);
    if Index >= 0 then AItems[Index] := ATranslation;
  end;

  procedure TranslateColumn(AIndex: Integer; const AOriginal, ATranslation: string);
  begin
    if (AOriginal <> ATranslation) and (AIndex < RequestsGrid.Header.Columns.Count) and
      (RequestsGrid.Header.Columns[AIndex].Text = AOriginal) then
      RequestsGrid.Header.Columns[AIndex].Text := ATranslation;
  end;

begin
  TranslateItem(StatusFilter.Items, 'All', rsFilterAll);
  TranslateItem(StatusFilter.Items, 'In review', rsFilterInReview);
  TranslateItem(StatusFilter.Items, 'Returned', rsFilterReturned);
  TranslateItem(StatusFilter.Items, 'Approved', rsFilterApproved);
  TranslateItem(StatusFilter.Items, 'Drafts', rsFilterDrafts);
  TranslateItem(ProgressSteps.Items, 'Submitted', StageStepTitle(0));
  TranslateItem(ProgressSteps.Items, 'Manager', StageStepTitle(1));
  TranslateItem(ProgressSteps.Items, 'Finance', StageStepTitle(2));
  TranslateItem(ProgressSteps.Items, 'Done', StageStepTitle(3));
  TranslateColumn(ColRequest, 'Request', rsColumnRequest);
  TranslateColumn(ColAmount, 'Amount', rsColumnAmount);
  TranslateColumn(ColStatus, 'Status', rsColumnStatus);
  TranslateColumn(ColSubmitted, 'Submitted on', rsColumnSubmitted);
end;

procedure TAdminRequestsForm.BookChanged(Sender: TObject);
begin
  UpdateMetrics;
  ApplyFilter(False);
end;

procedure TAdminRequestsForm.UpdateMetrics;
var
  Entry: TRequestEntry;
  Count: Integer;
begin
  OpenValue.Caption := IntToStr(FBook.CountWith(rqInReview));
  ReturnedValue.Caption := IntToStr(FBook.CountWith(rqReturned));
  Count := 0;
  for Entry in FBook.Entries do
    if (Entry.Status = rqApproved) and (Entry.Changed >= EncodeDate(2025, 11, 1)) then
      Inc(Count);
  ApprovedValue.Caption := IntToStr(Count);
end;

procedure TAdminRequestsForm.ApplyFilter(AFirstPage: Boolean);
var
  Index, Count: Integer;
  Entry: TRequestEntry;
  Wanted: Boolean;
begin
  SetLength(FMatches, Length(FBook.Entries));
  Count := 0;
  for Index := 0 to High(FBook.Entries) do
  begin
    Entry := FBook.Entries[Index];
    case StatusFilter.ItemIndex of
      1: Wanted := Entry.Status = rqInReview;
      2: Wanted := Entry.Status = rqReturned;
      3: Wanted := Entry.Status = rqApproved;
      4: Wanted := Entry.Status = rqDraft;
    else
      Wanted := True;
    end;
    if Wanted and (FLabelFilter <> '') then
      Wanted := (Entry.Labels[0] = FLabelFilter) or (Entry.Labels[1] = FLabelFilter);
    if not Wanted then Continue;
    FMatches[Count] := Index;
    Inc(Count);
  end;
  SetLength(FMatches, Count);
  FRefreshing := True;
  try
    RequestsPager.PageCount := Max(1, (Count + RowsPerPage - 1) div RowsPerPage);
    if AFirstPage then RequestsPager.PageIndex := 0;
  finally
    FRefreshing := False;
  end;
  RenderPage;
end;

function TAdminRequestsForm.EntryAtRow(ARow: Integer): Integer;
var
  Match: Integer;
begin
  Result := -1;
  Match := RequestsPager.PageIndex * RowsPerPage + ARow;
  if (ARow >= 0) and (ARow < RowsPerPage) and (Match < Length(FMatches)) then
    Result := FMatches[Match];
end;

procedure TAdminRequestsForm.RenderPage;
var
  Start, Count, Row, Selected: Integer;
  Entry: TRequestEntry;
begin
  Start := RequestsPager.PageIndex * RowsPerPage;
  Count := Min(RowsPerPage, Max(0, Length(FMatches) - Start));
  Selected := 0;
  FRefreshing := True;
  try
    RequestsGrid.BeginUpdate;
    try
      RequestsGrid.RowCount := Count;
      for Row := 0 to Count - 1 do
      begin
        Entry := FBook.Entries[EntryAtRow(Row)];
        if Entry.ID = FCurrentID then Selected := Row;
        RequestsGrid.Cells[ColRequest, Row] := Entry.Title;
        RequestsGrid.Cells[ColAmount, Row] := MoneyText(Entry.Amount);
        RequestsGrid.Cells[ColStatus, Row] := RequestStatusName(Entry.Status);
        RequestsGrid.Cells[ColSubmitted, Row] := DateText(Entry.Submitted);
      end;
    finally
      RequestsGrid.EndUpdate;
    end;
    RequestsGrid.Visible := Count > 0;
    RequestsEmpty.Visible := Count = 0;
    if Count > 0 then RequestsGrid.Row := Selected;
  finally
    FRefreshing := False;
  end;
  RequestsPager.Visible := RequestsPager.PageCount > 1;
  if Count = 0 then ResultCount.Caption := rsNoRequests
  else if Length(FMatches) = 1 then ResultCount.Caption := rsOneRequest
  else ResultCount.Caption := Format(rsRequestRange, [Length(FMatches), Start + 1, Start + Count]);
  if Count > 0 then ShowDetail(EntryAtRow(Selected))
  else ShowDetail(-1);
end;

procedure TAdminRequestsForm.FilterChanged(Sender: TObject);
begin
  ApplyFilter(True);
end;

procedure TAdminRequestsForm.PageChanged(Sender: TObject);
begin
  if not FRefreshing then RenderPage;
end;

procedure TAdminRequestsForm.RequestSelected(Sender: TObject);
begin
  if FRefreshing then Exit;
  ShowDetail(EntryAtRow(RequestsGrid.Row));
end;

procedure TAdminRequestsForm.DenyEditing(Sender: TObject; ACol, ARow: Integer;
  var AAllow: Boolean);
begin
  AAllow := False;
end;

procedure TAdminRequestsForm.DrawRequestCell(Sender: TObject; ACol, ARow: Integer;
  const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
var
  Index, Pad, Center, Size, TextX: Integer;
  Entry: TRequestEntry;
  Palette: TTyStyleModel;
  Fill: TTyFill;
  Ink: TTyColor;
  Box: TRect;
  Tint, InkToken: string;
begin
  if not (ACol in [ColRequest, ColStatus]) then Exit;
  Index := EntryAtRow(ARow);
  if Index < 0 then Exit;
  Entry := FBook.Entries[Index];
  Palette := TyDefaultController.Model;
  Pad := APainter.Scale(8);
  Center := (ARect.Top + ARect.Bottom) div 2;
  Fill := Default(TTyFill);
  Fill.Kind := tfkSolid;
  if ACol = ColRequest then
  begin
    { The kind's initial on a tinted tile, the way Users marks an account. }
    case Entry.Kind of
      rkPurchase: begin Tint := '--admin-blue-tint'; InkToken := '--admin-blue-ink'; end;
      rkReimbursement: begin Tint := '--admin-teal-tint'; InkToken := '--admin-teal-ink'; end;
      rkService: begin Tint := '--admin-violet-tint'; InkToken := '--admin-violet-ink'; end;
    else
      begin Tint := '--admin-amber-tint'; InkToken := '--admin-amber-ink'; end;
    end;
    Size := APainter.Scale(26);
    Box := Rect(ARect.Left + Pad, Center - Size div 2, ARect.Left + Pad + Size,
      Center - Size div 2 + Size);
    Fill.Color := Palette.ResolveColorToken(Tint, TyRGB(234, 241, 255));
    APainter.FillBackground(Box, Fill, 7);
    { The label colour picked on New request: a bar along the row's leading edge. }
    if (Entry.LabelColor shr 24) <> 0 then
    begin
      Fill.Color := Entry.LabelColor;
      APainter.FillBackground(Rect(ARect.Left + APainter.Scale(2), ARect.Top + APainter.Scale(6),
        ARect.Left + APainter.Scale(5), ARect.Bottom - APainter.Scale(6)), Fill, 2);
    end;
    APainter.DrawText(Box, UTF8Copy(RequestKindName(Entry.Kind), 1, 1), '',
      TyFontSizeFromPx(13), 700, Palette.ResolveColorToken(InkToken, TyRGB(36, 95, 199)),
      taCenter, tlCenter, True);
    TextX := Box.Right + APainter.Scale(8);
    APainter.DrawText(Rect(TextX, ARect.Top + APainter.Scale(3), ARect.Right - Pad,
      Center + APainter.Scale(1)), Entry.Title, '', TyFontSizeFromPx(14), 600,
      Palette.ResolveColorToken('--on-surface', TyRGB(23, 45, 73)), taLeftJustify, tlCenter, True);
    APainter.DrawText(Rect(TextX, Center + APainter.Scale(1), ARect.Right - Pad,
      ARect.Bottom - APainter.Scale(3)), Format(rsCodeKind, [RequestCode(Entry.ID),
      RequestKindName(Entry.Kind)]), '', TyFontSizeFromPx(11), 400,
      Palette.ResolveColorToken('--muted', TyRGB(88, 111, 140)), taLeftJustify, tlCenter, True);
  end
  else
  begin
    case Entry.Status of
      rqDraft: begin Tint := '--admin-status-disabled'; InkToken := '--muted'; end;
      rqInReview: begin Tint := '--admin-blue-tint'; InkToken := '--admin-blue-ink'; end;
      rqApproved: begin Tint := '--admin-status-enabled'; InkToken := '--success'; end;
    else
      begin Tint := '--admin-red-tint'; InkToken := '--admin-red-ink'; end;
    end;
    Fill.Color := Palette.ResolveColorToken(Tint, TyRGB(240, 243, 247));
    Ink := Palette.ResolveColorToken(InkToken, TyRGB(88, 111, 140));
    Box := Rect(ARect.Left + Pad, Center - APainter.Scale(10),
      Min(ARect.Right - Pad, ARect.Left + Pad + APainter.Scale(70)), Center + APainter.Scale(10));
    APainter.FillBackground(Box, Fill, 4);
    APainter.DrawText(Box, RequestStatusName(Entry.Status), '', TyFontSizeFromPx(11), 600,
      Ink, taCenter, tlCenter, True);
  end;
  AHandled := True;
end;

procedure TAdminRequestsForm.LayoutTags;
var
  Tags: array[0..3] of TTyTag;
  Chip: TTyTag;
  X, Gap, W, H: Integer;
begin
  Tags[0] := StatusTag;
  Tags[1] := UrgentTag;
  Tags[2] := LabelTag1;
  Tags[3] := LabelTag2;
  Gap := (6 * StatusTag.Font.PixelsPerInch + 48) div 96;
  X := DetailTitle.Left;
  for Chip in Tags do
    if Chip.Visible then
    begin
      { Ask the chip for the width its new caption needs: AdjustSize is deferred while the
        page lays itself out, so Width would still be the old caption's. }
      W := 0;
      H := 0;
      Chip.GetPreferredSize(W, H, True, False);
      Chip.SetBounds(X, Chip.Top, W, Chip.Height);
      Inc(X, W + Gap);
    end;
end;

procedure TAdminRequestsForm.ShowDetail(AIndex: Integer);
var
  Entry: TRequestEntry;
  Index: Integer;
  Control: TControl;
begin
  FCurrent := AIndex;
  { The book inserts new requests at the front, which moves every index: the list finds
    the shown request again by its ID. }
  if AIndex >= 0 then FCurrentID := FBook.Entries[AIndex].ID
  else FCurrentID := -1;
  for Index := 0 to DetailCard.ControlCount - 1 do
  begin
    Control := DetailCard.Controls[Index];
    if Control <> DetailTitle then Control.Visible := AIndex >= 0;
  end;
  if AIndex < 0 then
  begin
    DetailTitle.Caption := rsNoneSelected;
    Exit;
  end;
  Entry := FBook.Entries[AIndex];
  FRefreshing := True;
  try
    DetailTitle.Caption := Entry.Title;
    DetailMeta.Caption := Format(rsMeta, [RequestCode(Entry.ID), RequestKindName(Entry.Kind),
      FBook.DepartmentName(Entry.DepartmentID)]);
    if Entry.Priority > 0 then
      DetailMeta.Caption := DetailMeta.Caption + Format(rsMetaPriority, [Entry.Priority]);
    StatusTag.Caption := RequestStatusName(Entry.Status);
    StatusTag.StyleClass := StatusClasses[Entry.Status];
    UrgentTag.Visible := Entry.Urgent;
    LabelTag1.Caption := Entry.Labels[0];
    LabelTag1.Visible := Entry.Labels[0] <> '';
    LabelTag2.Caption := Entry.Labels[1];
    LabelTag2.Visible := Entry.Labels[1] <> '';
    LayoutTags;

    { The progress rail reads straight from the request: a draft has not started (-1),
      an approved request is past its last step (Count), and a returned one keeps the
      step that sent it back marked as failed. }
    case Entry.Status of
      rqDraft:
        begin
          ProgressSteps.ErrorIndex := -1;
          ProgressSteps.StepIndex := -1;
          StageNote.Caption := rsDraftNote;
        end;
      rqInReview:
        begin
          ProgressSteps.ErrorIndex := -1;
          ProgressSteps.StepIndex := Entry.Stage;
          StageNote.Caption := Format(rsWaitingNote, [StageName(Entry.Stage), DateText(Entry.Changed)]);
        end;
      rqReturned:
        begin
          ProgressSteps.StepIndex := Entry.Stage;
          ProgressSteps.ErrorIndex := Entry.Stage;
          StageNote.Caption := Format(rsReturnedNote, [StageName(Entry.Stage),
            DateText(Entry.Changed), Entry.Note]);
        end;
    else
      begin
        ProgressSteps.ErrorIndex := -1;
        ProgressSteps.StepIndex := ProgressSteps.Count;
        StageNote.Caption := Format(rsApprovedNote, [DateText(Entry.Changed)]);
      end;
    end;

    AmountValue.Caption := MoneyText(Entry.Amount);
    DueValue.Caption := DateText(Entry.Due);
    if Entry.Location <> '' then LocationValue.Caption := Entry.Location
    else LocationValue.Caption := rsNotSet;
    ApproversValue.Caption := Entry.Approvers;

    RatingStars.Visible := Entry.Status = rqApproved;
    ActionButton.Visible := Entry.Status <> rqApproved;
    if Entry.Status = rqApproved then
    begin
      NextLabel.Caption := rsRateTitle;
      RatingStars.Value := Entry.Rating;
      if Entry.Rating > 0 then ActionNote.Caption := Format(rsRated, [Entry.Rating])
      else ActionNote.Caption := rsRateHint;
    end
    else
    begin
      NextLabel.Caption := rsNextStep;
      ActionNote.Caption := '';
      case Entry.Status of
        rqDraft:
          begin
            ActionButton.Caption := rsSubmitAction;
            ActionButton.StyleClass := 'admin-primary';
          end;
        rqInReview:
          begin
            ActionButton.Caption := rsRemindAction;
            ActionButton.StyleClass := 'admin-quiet';
          end;
      else
        begin
          ActionButton.Caption := rsResubmitAction;
          ActionButton.StyleClass := 'admin-primary';
        end;
      end;
    end;
  finally
    FRefreshing := False;
  end;
end;

procedure TAdminRequestsForm.NewRequestClicked(Sender: TObject);
begin
  if Assigned(FOnNewRequest) then FOnNewRequest(Self);
end;

procedure TAdminRequestsForm.LabelTagClicked(Sender: TObject);
begin
  FLabelFilter := TTyTag(Sender).Caption;
  LabelFilterTag.Caption := Format(rsLabelFilter, [FLabelFilter]);
  LabelFilterTag.Visible := True;
  ApplyFilter(True);
end;

procedure TAdminRequestsForm.LabelTagClosed(Sender: TObject; var AllowClose: Boolean);
var
  Entry: TRequestEntry;
  Removed: string;
  Slot: Integer;
begin
  { Take the label off the request here, then lay the remaining tags out again:
    the tag hides itself only after this handler, so veto that and hide it now. }
  AllowClose := False;
  if FCurrent < 0 then Exit;
  Entry := FBook.Entries[FCurrent];
  Removed := TTyTag(Sender).Caption;
  if Sender = LabelTag1 then Slot := 0 else Slot := 1;
  Entry.Labels[Slot] := '';
  FBook.Update(FCurrent, Entry, False);
  TTyTag(Sender).Visible := False;
  LayoutTags;
  ActionNote.Caption := Format(rsLabelRemoved, [Removed]);
  if Removed = FLabelFilter then ApplyFilter(False);
end;

procedure TAdminRequestsForm.LabelFilterClosed(Sender: TObject; var AllowClose: Boolean);
begin
  AllowClose := True;
  FLabelFilter := '';
  ApplyFilter(True);
end;

procedure TAdminRequestsForm.ActionClicked(Sender: TObject);
var
  Entry: TRequestEntry;
begin
  if FCurrent < 0 then Exit;
  Entry := FBook.Entries[FCurrent];
  case Entry.Status of
    rqDraft, rqReturned:
      begin
        if Entry.Status = rqDraft then
        begin
          Entry.Stage := 1;
          RequestToast.Title := rsSubmittedTitle;
        end
        else
          RequestToast.Title := rsResubmittedTitle;
        Entry.Status := rqInReview;
        Entry.Note := '';
        Entry.Changed := DemoToday + Frac(Now);
        RequestToast.NotificationType := atSuccess;
        RequestToast.Message := Format(rsSubmittedMessage,
          [RequestCode(Entry.ID), StageName(Entry.Stage)]);
        RequestToast.Show;
        FBook.Update(FCurrent, Entry);
      end;
    rqInReview:
      begin
        RequestToast.NotificationType := atInfo;
        RequestToast.Title := rsReminderTitle;
        RequestToast.Message := Format(rsReminderMessage,
          [ApproverAt(Entry, Entry.Stage), RequestCode(Entry.ID)]);
        RequestToast.Show;
        ActionNote.Caption := rsReminderNote;
      end;
  end;
end;

procedure TAdminRequestsForm.RatingChanged(Sender: TObject);
var
  Entry: TRequestEntry;
begin
  if FRefreshing or (FCurrent < 0) then Exit;
  Entry := FBook.Entries[FCurrent];
  Entry.Rating := RatingStars.Value;
  FBook.Update(FCurrent, Entry, False);
  if Entry.Rating > 0 then ActionNote.Caption := Format(rsRated, [Entry.Rating])
  else ActionNote.Caption := rsRateHint;
end;

procedure TAdminRequestsForm.ToastArea(Sender: TObject; var AArea: TRect);
var
  PageTop: Integer;
begin
  { Pop-ups stack over the page, below the search bar and the tabs. }
  if not RequestsArea.IsVisible then Exit;
  PageTop := RequestsArea.ClientToScreen(Point(0, 0)).Y;
  if PageTop > AArea.Top then AArea.Top := PageTop;
end;

end.
