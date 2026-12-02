unit admin_operations;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.TabSheet, tyControls.Card, tyControls.Edit, tyControls.ComboBox,
  tyControls.Button, tyControls.Grid, tyControls.Empty, tyControls.Memo,
  tyControls.ListBox, tyControls.GridPanel, tyControls.Chart,
  tyControls.ProgressBar, tyControls.Dialogs.FileDialog, admin_operations_data,
  tyControls.Controller;

type
  TAdminOpsPage = (opOnlineUsers, opScheduledJobs, opCache, opServer, opCodegen,
    opApiDocs, opFlows, opPending, opCompleted);

  TAdminOperationsForm = class;
  TAdminOperationsState = class(TComponent)
  private
    FData: TOpsData;
    FViews: array[TAdminOpsPage] of TAdminOperationsForm;
    procedure Bind(AKind: TAdminOpsPage; AView: TAdminOperationsForm);
    procedure SyncTasks(ACompletedIndex: Integer = -1);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TOpsIndexes = array of Integer;
  TOpsGridRow = array[0..4] of string;

  TAdminOperationsForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    OperationsArea: TTyPanel;
    PageTitle: TTyLabel;
    PageSubtitle: TTyLabel;
    PageAction: TTyButton;
    ContentHost: TTyPanel;
    RecordView: TTyPanel;
    CacheSummary: TTyCard;
    CacheTitle: TTyLabel;
    CacheFacts: TTyGridPanel;
    CacheCol1: TTyGridCell;
    CacheCol2: TTyGridCell;
    CacheCol3: TTyGridCell;
    CacheCol4: TTyGridCell;
    CacheStatus: TTyLabel;
    CacheMode: TTyLabel;
    CacheClients: TTyLabel;
    CacheUptime: TTyLabel;
    CacheKeys: TTyLabel;
    CacheMemory: TTyLabel;
    CacheCpu: TTyLabel;
    CacheThroughput: TTyLabel;
    RecordCard: TTyCard;
    RecordSearch: TTyEdit;
    RecordAdvanced: TTyEdit;
    RecordFilter: TTyComboBox;
    RecordSecondary: TTyButton;
    RecordAction: TTyButton;
    RecordsGrid: TTyStringGrid;
    RecordsEmpty: TTyEmpty;
    RecordCount: TTyLabel;
    RecordFeedback: TTyLabel;
    DetailCard: TTyCard;
    DetailTitle: TTyLabel;
    DetailMeta: TTyLabel;
    DetailMain: TTyButton;
    DetailAlt: TTyButton;
    DetailMore: TTyButton;
    DetailBody: TTyPanel;
    DetailMemo: TTyMemo;
    CacheUsage: TTyPanel;
    CacheUsageTitle: TTyLabel;
    CacheChart: TTyChart;
    CacheGauge: TTyProgressBar;
    ServerView: TTyPanel;
    ServerMetrics: TTyGridPanel;
    CpuCell: TTyGridCell;
    MemoryCell: TTyGridCell;
    DiskCell: TTyGridCell;
    CpuCard: TTyCard;
    MemoryCard: TTyCard;
    DiskCard: TTyCard;
    CpuLabel: TTyLabel;
    MemoryLabel: TTyLabel;
    DiskLabel: TTyLabel;
    CpuValue: TTyLabel;
    MemoryValue: TTyLabel;
    DiskValue: TTyLabel;
    CpuGauge: TTyProgressBar;
    MemoryGauge: TTyProgressBar;
    DiskGauge: TTyProgressBar;
    ServerProfile: TTyCard;
    ServerHostTitle: TTyLabel;
    ServerGrid: TTyStringGrid;
    ServerTimeline: TTyCard;
    ServerHistoryTitle: TTyLabel;
    ServerTimestamp: TTyLabel;
    ServerChart: TTyChart;
    TaskView: TTyPanel;
    InboxCard: TTyCard;
    InboxTitle: TTyLabel;
    InboxCount: TTyLabel;
    InboxSearch: TTyEdit;
    InboxList: TTyListBox;
    InboxEmpty: TTyEmpty;
    TaskCard: TTyCard;
    TaskTitle: TTyLabel;
    TaskMeta: TTyLabel;
    TaskSummary: TTyLabel;
    TaskHistoryLabel: TTyLabel;
    TaskHistory: TTyStringGrid;
    TaskActions: TTyPanel;
    TaskNote: TTyEdit;
    TaskDecisionNote: TTyLabel;
    ApproveButton: TTyButton;
    RejectButton: TTyButton;
    TaskFeedback: TTyLabel;
    ProcessFile: TTyOpenDialog;
    procedure FilterRecords(Sender: TObject);
    procedure RecordSelectionChanged(Sender: TObject);
    procedure RecordActionClicked(Sender: TObject);
    procedure RecordSecondaryClicked(Sender: TObject);
    procedure DetailClicked(Sender: TObject);
    procedure RefreshServerClicked(Sender: TObject);
    procedure FilterTasks(Sender: TObject);
    procedure TaskSelectionChanged(Sender: TObject);
    procedure DecideTask(Sender: TObject);
  private
    FKind: TAdminOpsPage;
    FState: TAdminOperationsState;
    FRecordIndexes, FTaskIndexes: TOpsIndexes;
    FCurrentRecord, FCurrentTask: Integer;
    FUpdating, FShowCatalog, FPreviewSQL, FTryExample: Boolean;
    FSample: Integer;
    procedure Mount(AState: TAdminOperationsState; APage: TTyTabSheet;
      AKind: TAdminOpsPage);
    procedure ConfigureRecords;
    procedure ResetRecordFilters;
    function BuildRecordRow(AIndex: Integer; out ARow: TOpsGridRow;
      out AExtra: string): Boolean;
    procedure RefreshRecords(APreferred: Integer = -1);
    procedure UpdateInspector;
    procedure UpdateCache;
    procedure UpdateServer;
    procedure NewFlow;
    procedure ImportFlow;
    procedure RefreshTasks(APreferred: Integer = -1);
    procedure UpdateTask;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    procedure AfterConstruction; override;
  end;

procedure MountAdminOperations(AOwner: TComponent; APage: TTyTabSheet;
  AKind: TAdminOpsPage);

implementation

uses
  SysUtils, DateUtils, Controls, Clipbrd, LazUTF8, fpjson, tyControls.Columns,
  tyControls.Dialogs,
  modern_design_theme;

{$R *.lfm}

resourcestring
  rsOnlineHelp = 'Find active sessions and end demo sign-ins.';
  rsJobsHelp = 'Inspect schedules, run a job, and review its execution history.';
  rsCacheHelp = 'Inspect a sample Redis instance and clear keys by namespace.';
  rsServerHelp = 'Inspect resource usage and history for a sample application host.';
  rsCodeHelp = 'Import sample schemas and preview Pascal records or SQL.';
  rsApiHelp = 'Explore local endpoint documentation and example responses.';
  rsFlowHelp = 'Manage process definitions and start sample requests.';
  rsPendingHelp = 'Review assigned requests and add an optional decision note.';
  rsCompletedHelp = 'Review resolved requests and their approval history.';
  rsFindAccount = 'Find an account';
  rsFindAddress = 'Filter by IP address';
  rsFindJob = 'Find a job';
  rsFindCache = 'Find a namespace';
  rsFindTable = 'Filter by table name';
  rsFindDescription = 'Filter by description';
  rsFindEndpoint = 'Find an endpoint';
  rsFindProcess = 'Filter by process name';
  rsFindProcessKey = 'Filter by process key';
  rsAllStatuses = 'All statuses';
  rsAllSources = 'All data sources';
  rsAllMethods = 'All methods';
  rsAllCategories = 'All categories';
  rsAccount = 'Account';
  rsClient = 'Client';
  rsAddress = 'IP address';
  rsLocation = 'Location';
  rsSignedIn = 'Signed in';
  rsJob = 'Job';
  rsGroup = 'Group';
  rsSchedule = 'Cron expression';
  rsLastRun = 'Last run';
  rsStatus = 'Status';
  rsNamespace = 'Namespace';
  rsPrefix = 'Key prefix';
  rsKeys = 'Keys';
  rsLifetime = 'TTL';
  rsTable = 'Table';
  rsSource = 'Data source';
  rsTableDescription = 'Table description';
  rsFieldCount = 'Fields';
  rsMethod = 'Method';
  rsEndpoint = 'Endpoint';
  rsOperation = 'Operation';
  rsResponse = 'Response';
  rsProcess = 'Process';
  rsKey = 'Key';
  rsCategory = 'Category';
  rsVersion = 'Version';
  rsActivity = 'Activity';
  rsActor = 'By';
  rsTime = 'Time';
  rsProperty = 'Property';
  rsValue = 'Value';
  rsEnabled = 'Enabled';
  rsPaused = 'Paused';
  rsActive = 'Active';
  rsSuspended = 'Suspended';
  rsRefreshed = 'Snapshot refreshed.';
  rsEndSession = 'End session';
  rsSessionEnded = 'Ended the session for %s.';
  rsSessionDetail = 'Session %s';
  rsRunJob = 'Run now';
  rsPauseJob = 'Pause';
  rsResumeJob = 'Resume';
  rsJobRan = 'Ran %s successfully.';
  rsJobStatusChanged = '%s is now %s.';
  rsJobRunHistory = 'Execution history';
  rsJobTarget = 'Target %s';
  rsSuccess = 'Succeeded';
  rsClearCache = 'Clear keys';
  rsCacheCleared = 'Cleared %d keys from %s.';
  rsCacheNoKeys = 'This namespace has no keys.';
  rsCacheStatus = 'Status  Connected';
  rsCacheMode = 'Mode  Standalone';
  rsCacheClients = 'Clients  5';
  rsCacheUptime = 'Uptime  5d 12h';
  rsCacheKeys = 'Keys  %d';
  rsCacheMemory = 'Memory  %.1f of 4 MiB';
  rsCacheCpu = 'CPU  %.1f%%';
  rsCacheThroughput = 'Throughput  %d ops/s';
  rsCacheMemoryGauge = '%p%% of memory limit';
  rsCacheCommands = 'Commands per second';
  rsBrowseSchemas = 'Browse schemas';
  rsImportedTables = 'Imported tables';
  rsSchemaImported = 'Imported';
  rsSchemaAvailable = 'Available';
  rsImportTable = 'Import table';
  rsRemoveTable = 'Remove table';
  rsTableImported = 'Imported %s.';
  rsTableRemoved = 'Removed %s from imported tables.';
  rsShowSQL = 'Show SQL';
  rsShowPascal = 'Show Pascal';
  rsCopyCode = 'Copy code';
  rsCodeCopied = 'Copied the preview.';
  rsPascalPreview = 'Pascal record';
  rsSQLPreview = 'SQL definition';
  rsRunExample = 'Run example';
  rsShowSchema = 'Show schema';
  rsExampleReady = 'Loaded the local response.';
  rsRequestBody = 'Example request';
  rsResponseSchema = 'Response schema';
  rsLocalResponse = 'Local response';
  rsNewProcess = 'New process';
  rsProcessPrompt = 'Enter a process name.';
  rsInvalidProcessName = 'Enter a process name of up to 80 characters.';
  rsProcessAdded = 'Added %s.';
  rsImportJSON = 'Import JSON';
  rsProcessFilter = 'JSON definitions|*.json';
  rsBadProcessFile = 'Use a JSON object with a unique key, a name, and a nonempty steps array.';
  rsProcessImported = 'Imported %s.';
  rsStartSample = 'Start sample';
  rsSuspendFlow = 'Suspend';
  rsActivateFlow = 'Activate';
  rsSampleStarted = 'Added a request to Pending.';
  rsProcessStatusChanged = '%s is now %s.';
  rsRecords = '%d matching records';
  rsOneRecord = '1 matching record';
  rsRequests = '%d requests';
  rsOneRequest = '1 request';
  rsSelectRecord = 'No record selected';
  rsSelectTask = 'No request selected';
  rsRequestSubmitted = 'Submitted';
  rsReviewer = 'Shuyan Lin';
  rsDecisionNote = 'Decision note  %s';
  rsTaskDecided = '%s moved to Completed.';
  rsServerCpu = 'CPU';
  rsServerMemory = 'Memory';
  rsServerDisk = 'Disk';
  rsServerHost = 'Hostname';
  rsServerSystem = 'Operating system';
  rsServerUptime = 'Uptime';
  rsServerCores = 'CPU cores';
  rsServerCapacity = 'Total memory';
  rsServerStorage = 'Total disk';
  rsServerUptimeValue = '12d 4h';
  rsCaptured = 'Sample captured at %s';

const
  Sep = '  /  ';
  NL = LineEnding;

function DateStamp(ATime: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn', ATime);
end;

function ContainsText(const AText, AQuery: string): Boolean;
begin
  Result := (AQuery = '') or (Pos(AQuery, UTF8LowerCase(AText)) > 0);
end;

function StateText(AEnabled: Boolean; const AEnabledText, APausedText: string): string;
begin
  if AEnabled then Result := AEnabledText
  else Result := APausedText;
end;

procedure GridHeadings(AGrid: TTyStringGrid; const ALabels: array of string;
  const AWidths: array of Integer);
var
  Index: Integer;
  Column: TTyColumn;
begin
  AGrid.BeginUpdate;
  try
    AGrid.Header.Columns.Clear;
    for Index := Low(ALabels) to High(ALabels) do
    begin
      Column := AGrid.Header.Columns.Add as TTyColumn;
      Column.Text := ALabels[Index];
      Column.Width := AWidths[Index];
      Column.SizePriority := 1;
    end;
  finally
    AGrid.EndUpdate;
  end;
end;

constructor TAdminOperationsState.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  SeedOperations(FData);
end;

procedure TAdminOperationsState.Bind(AKind: TAdminOpsPage; AView: TAdminOperationsForm);
begin
  FViews[AKind] := AView;
  AView.FreeNotification(Self);
end;

procedure TAdminOperationsState.Notification(AComponent: TComponent; Operation: TOperation);
var
  Kind: TAdminOpsPage;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  for Kind := Low(TAdminOpsPage) to High(TAdminOpsPage) do
    if FViews[Kind] = AComponent then FViews[Kind] := nil;
end;

procedure TAdminOperationsState.SyncTasks(ACompletedIndex: Integer);
begin
  if FViews[opPending] <> nil then FViews[opPending].RefreshTasks;
  if FViews[opCompleted] <> nil then FViews[opCompleted].RefreshTasks(ACompletedIndex);
end;

procedure TAdminOperationsForm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FState) then FState := nil;
end;

procedure MountAdminOperations(AOwner: TComponent; APage: TTyTabSheet;
  AKind: TAdminOpsPage);
var
  ComponentIndex: Integer;
  State: TAdminOperationsState;
  View: TAdminOperationsForm;
begin
  for ComponentIndex := 0 to APage.ComponentCount - 1 do
    if APage.Components[ComponentIndex] is TAdminOperationsForm then Exit;
  State := nil;
  for ComponentIndex := 0 to AOwner.ComponentCount - 1 do
    if AOwner.Components[ComponentIndex] is TAdminOperationsState then
    begin
      State := TAdminOperationsState(AOwner.Components[ComponentIndex]);
      Break;
    end;
  if State = nil then State := TAdminOperationsState.Create(AOwner);

  View := TAdminOperationsForm.Create(APage);
  try
    View.Mount(State, APage, AKind);
    State.Bind(AKind, View);
  except
    View.Free;
    raise;
  end;
end;

procedure TAdminOperationsForm.Mount(AState: TAdminOperationsState; APage: TTyTabSheet;
  AKind: TAdminOpsPage);
var
  PPI: Integer;
begin
  FKind := AKind;
  FState := AState;
  FState.FreeNotification(Self);
  FCurrentRecord := -1;
  FCurrentTask := -1;
  FUpdating := True;
  FSample := High(OpsServerSamples);

  PageTitle.Caption := APage.Caption;
  PageAction.Visible := AKind = opServer;
  ServerView.Visible := AKind = opServer;
  TaskView.Visible := AKind in [opPending, opCompleted];
  RecordView.Visible := not (AKind in [opServer, opPending, opCompleted]);
  CacheSummary.Visible := AKind = opCache;
  CacheUsage.Visible := AKind = opCache;
  DetailMemo.WordWrap := not (AKind in [opCodegen, opApiDocs]);

  case AKind of
    opOnlineUsers: PageSubtitle.Caption := rsOnlineHelp;
    opScheduledJobs: PageSubtitle.Caption := rsJobsHelp;
    opCache: PageSubtitle.Caption := rsCacheHelp;
    opServer: PageSubtitle.Caption := rsServerHelp;
    opCodegen: PageSubtitle.Caption := rsCodeHelp;
    opApiDocs: PageSubtitle.Caption := rsApiHelp;
    opFlows: PageSubtitle.Caption := rsFlowHelp;
    opPending: PageSubtitle.Caption := rsPendingHelp;
    opCompleted: PageSubtitle.Caption := rsCompletedHelp;
  end;

  AutoScale;
  if AKind = opCache then
  begin
    PPI := PixelsPerInch;
    DetailCard.BorderSpacing.Top := 0;
    DetailCard.BorderSpacing.Left := Round(12 * PPI / 96);
    DetailCard.Align := alRight;
    DetailCard.Width := Round(318 * PPI / 96);
    DetailTitle.Width := Round(174 * PPI / 96);
    RecordSearch.Width := Round(150 * PPI / 96);
    CacheUsage.BorderSpacing.Left := 0;
    CacheUsage.BorderSpacing.Top := Round(10 * PPI / 96);
    CacheUsage.Align := alBottom;
    CacheUsage.Height := Round(137 * PPI / 96);
  end;
  { Align within the tab while the hidden form keeps its streamed controls and events. }
  OperationsArea.Parent := APage;
  case AKind of
    opServer:
      begin
        GridHeadings(ServerGrid, [rsProperty, rsValue], [114, 132]);
        UpdateServer;
      end;
    opPending, opCompleted:
      begin
        GridHeadings(TaskHistory, [rsActivity, rsActor, rsTime], [125, 119, 133]);
        RefreshTasks;
      end;
    else
      begin
        ConfigureRecords;
        RefreshRecords;
      end;
  end;
end;

procedure TAdminOperationsForm.ConfigureRecords;
var
  Source: TOpsSchemaSource;
  Category: TOpsFlowCategory;
begin
  RecordAdvanced.Visible := FKind in [opOnlineUsers, opCodegen, opFlows];
  RecordFilter.Visible := FKind in [opScheduledJobs, opCodegen, opApiDocs, opFlows];
  if not RecordAdvanced.Visible then RecordFilter.Left := RecordAdvanced.Left;

  case FKind of
    opOnlineUsers:
      begin
        RecordSearch.TextHint := rsFindAccount;
        RecordAdvanced.TextHint := rsFindAddress;
        GridHeadings(RecordsGrid, [rsAccount, rsClient, rsAddress, rsLocation,
          rsSignedIn], [136, 132, 121, 122, 136]);
      end;
    opScheduledJobs:
      begin
        RecordSearch.TextHint := rsFindJob;
        RecordFilter.Items.Add(rsAllStatuses);
        RecordFilter.Items.Add(rsEnabled);
        RecordFilter.Items.Add(rsPaused);
        GridHeadings(RecordsGrid, [rsJob, rsGroup, rsSchedule, rsLastRun,
          rsStatus], [191, 108, 118, 129, 88]);
      end;
    opCache:
      begin
        RecordSearch.TextHint := rsFindCache;
        GridHeadings(RecordsGrid, [rsNamespace, rsPrefix, rsKeys, rsLifetime],
          [122, 120, 65, 72]);
        CacheChart.Series[0].Name := rsCacheCommands;
      end;
    opCodegen:
      begin
        RecordSearch.TextHint := rsFindTable;
        RecordAdvanced.TextHint := rsFindDescription;
        RecordAction.Caption := rsBrowseSchemas;
        RecordFilter.Items.Add(rsAllSources);
        for Source := Low(TOpsSchemaSource) to High(TOpsSchemaSource) do
          RecordFilter.Items.Add(OpsSourceName(Source));
        GridHeadings(RecordsGrid, [rsTable, rsSource, rsTableDescription,
          rsFieldCount, rsStatus], [149, 118, 200, 64, 75]);
      end;
    opApiDocs:
      begin
        RecordSearch.TextHint := rsFindEndpoint;
        RecordFilter.Items.Add(rsAllMethods);
        RecordFilter.Items.Add('GET');
        RecordFilter.Items.Add('POST');
        GridHeadings(RecordsGrid, [rsMethod, rsEndpoint, rsOperation,
          rsResponse], [72, 252, 202, 75]);
      end;
    opFlows:
      begin
        RecordSearch.TextHint := rsFindProcess;
        RecordAdvanced.TextHint := rsFindProcessKey;
        RecordAction.Caption := rsNewProcess;
        RecordSecondary.Caption := rsImportJSON;
        RecordFilter.Items.Add(rsAllCategories);
        for Category := Low(TOpsFlowCategory) to High(TOpsFlowCategory) do
          RecordFilter.Items.Add(OpsCategoryName(Category));
        GridHeadings(RecordsGrid, [rsProcess, rsKey, rsCategory, rsVersion,
          rsStatus], [153, 163, 129, 67, 87]);
      end;
  end;

  if RecordFilter.Items.Count > 0 then RecordFilter.ItemIndex := 0;
end;

function TAdminOperationsForm.BuildRecordRow(AIndex: Integer; out ARow: TOpsGridRow;
  out AExtra: string): Boolean;
var
  Filter: Integer;
begin
  Result := True;
  ARow := Default(TOpsGridRow);
  AExtra := '';
  Filter := RecordFilter.ItemIndex;
  case FKind of
    opOnlineUsers:
      with FState.FData.Sessions[AIndex] do
      begin
        Result := Active;
        ARow[0] := Account;
        ARow[1] := Client;
        ARow[2] := Address;
        ARow[3] := Location;
        ARow[4] := DateStamp(SignedIn);
        AExtra := Address;
      end;
    opScheduledJobs:
      with FState.FData.Jobs[AIndex] do
      begin
        Result := (Filter <= 0) or (Enabled = (Filter = 1));
        ARow[0] := Name;
        ARow[1] := GroupName;
        ARow[2] := Schedule;
        if Length(Runs) > 0 then ARow[3] := DateStamp(Runs[High(Runs)]);
        ARow[4] := StateText(Enabled, rsEnabled, rsPaused);
      end;
    opCache:
      with FState.FData.Caches[AIndex] do
      begin
        ARow[0] := Name;
        ARow[1] := Prefix;
        ARow[2] := IntToStr(Length(Keys));
        ARow[3] := IntToStr(TTL) + ' s';
      end;
    opCodegen:
      with FState.FData.Schemas[AIndex] do
      begin
        Result := (FShowCatalog or Imported) and
          ((Filter <= 0) or (Filter = Ord(Source) + 1));
        ARow[0] := TableName;
        ARow[1] := OpsSourceName(Source);
        ARow[2] := Description;
        ARow[3] := IntToStr(Length(Fields));
        ARow[4] := StateText(Imported, rsSchemaImported, rsSchemaAvailable);
        AExtra := Description;
      end;
    opApiDocs:
      with FState.FData.Apis[AIndex] do
      begin
        Result := (Filter <= 0) or (Method = RecordFilter.Items[Filter]);
        ARow[0] := Method;
        ARow[1] := Path;
        ARow[2] := Name;
        ARow[3] := IntToStr(StatusCode);
      end;
    opFlows:
      with FState.FData.Flows[AIndex] do
      begin
        Result := (Filter <= 0) or (Filter = Ord(Category) + 1);
        ARow[0] := Name;
        ARow[1] := Key;
        ARow[2] := OpsCategoryName(Category);
        ARow[3] := IntToStr(Version);
        ARow[4] := StateText(Enabled, rsActive, rsSuspended);
        AExtra := Key;
      end;
  end;
end;

procedure TAdminOperationsForm.RefreshRecords(APreferred: Integer);
var
  Index, Column, Count, Matched, Selection: Integer;
  Row: TOpsGridRow;
  Query, ExtraQuery, Extra, Searchable: string;
begin
  if (FState = nil) or (csDestroying in ComponentState) then Exit;
  Count := 0;
  case FKind of
    opOnlineUsers: Count := Length(FState.FData.Sessions);
    opScheduledJobs: Count := Length(FState.FData.Jobs);
    opCache: Count := Length(FState.FData.Caches);
    opCodegen: Count := Length(FState.FData.Schemas);
    opApiDocs: Count := Length(FState.FData.Apis);
    opFlows: Count := Length(FState.FData.Flows);
  end;

  if APreferred < 0 then APreferred := FCurrentRecord;
  Query := UTF8LowerCase(Trim(RecordSearch.Text));
  ExtraQuery := UTF8LowerCase(Trim(RecordAdvanced.Text));
  FUpdating := True;
  RecordsGrid.BeginUpdate;
  try
    SetLength(FRecordIndexes, Count);
    RecordsGrid.RowCount := Count;
    Matched := 0;
    Selection := 0;
    for Index := 0 to Count - 1 do
    begin
      if not BuildRecordRow(Index, Row, Extra) then Continue;
      Searchable := Row[0];
      if FKind in [opScheduledJobs, opCache, opApiDocs] then
        Searchable := Searchable + ' ' + Row[1] + ' ' + Row[2];
      if not ContainsText(Searchable, Query) or not ContainsText(Extra, ExtraQuery) then Continue;
      if Index = APreferred then Selection := Matched;
      FRecordIndexes[Matched] := Index;
      for Column := 0 to RecordsGrid.Header.Columns.Count - 1 do
        RecordsGrid.Cells[Column, Matched] := Row[Column];
      Inc(Matched);
    end;
    SetLength(FRecordIndexes, Matched);
    RecordsGrid.RowCount := Matched;
  finally
    RecordsGrid.EndUpdate;
    FUpdating := False;
  end;
  RecordsEmpty.Visible := Matched = 0;
  RecordsGrid.Visible := Matched > 0;
  if Matched = 1 then RecordCount.Caption := rsOneRecord
  else RecordCount.Caption := Format(rsRecords, [Matched]);
  if Matched > 0 then
  begin
    RecordsGrid.Row := Selection;
    RecordSelectionChanged(RecordsGrid);
  end
  else
  begin
    FCurrentRecord := -1;
    UpdateInspector;
  end;
  if FKind = opCache then UpdateCache;
end;

procedure TAdminOperationsForm.RecordSelectionChanged(Sender: TObject);
var
  Row, Index: Integer;
begin
  if FUpdating or (FState = nil) or (csDestroying in ComponentState) then Exit;
  Row := RecordsGrid.Row;
  if (Row < 0) or (Row > High(FRecordIndexes)) then Exit;
  Index := FRecordIndexes[Row];
  if Index <> FCurrentRecord then
  begin
    FCurrentRecord := Index;
    FPreviewSQL := False;
    FTryExample := False;
  end;
  UpdateInspector;
end;

function FormattedJson(const AJson: string): string;
var
  Json: TJSONData;
begin
  Json := GetJSON(AJson);
  try
    Result := Json.FormatJSON([foSingleLineArray], 2);
  finally
    Json.Free;
  end;
end;

procedure TAdminOperationsForm.UpdateInspector;
var
  Index: Integer;
  MemoContent, Preview: string;
begin
  DetailMain.Visible := False;
  DetailAlt.Visible := False;
  DetailMore.Visible := False;
  DetailMain.Enabled := True;
  DetailTitle.Caption := rsSelectRecord;
  DetailMeta.Caption := '';
  MemoContent := '';
  if FCurrentRecord >= 0 then
    case FKind of
      opOnlineUsers:
        with FState.FData.Sessions[FCurrentRecord] do
        begin
          DetailTitle.Caption := Account;
          DetailMeta.Caption := Client + Sep + Address + Sep + Location;
          MemoContent := Format(rsSessionDetail, ['SE-' + IntToStr(1041 + FCurrentRecord)]) + NL +
            rsSignedIn + '  ' + DateStamp(SignedIn);
          DetailMain.Caption := rsEndSession;
          DetailMain.Visible := True;
        end;
      opScheduledJobs:
        with FState.FData.Jobs[FCurrentRecord] do
        begin
          DetailTitle.Caption := Name;
          DetailMeta.Caption := GroupName + Sep + Schedule + Sep + Format(rsJobTarget, [Target]);
          MemoContent := rsJobRunHistory;
          for Index := High(Runs) downto 0 do
            MemoContent := MemoContent + NL + DateStamp(Runs[Index]) + Sep + rsSuccess;
          DetailMain.Caption := rsRunJob;
          DetailMain.Visible := True;
          DetailMain.Enabled := Enabled;
          DetailAlt.Caption := StateText(Enabled, rsPauseJob, rsResumeJob);
          DetailAlt.Visible := True;
        end;
      opCache:
        with FState.FData.Caches[FCurrentRecord] do
        begin
          DetailTitle.Caption := Name;
          DetailMeta.Caption := Description;
          if Length(Keys) = 0 then MemoContent := rsCacheNoKeys
          else
            for Index := 0 to High(Keys) do
            begin
              if Index > 0 then MemoContent := MemoContent + NL;
              MemoContent := MemoContent + Keys[Index];
            end;
          DetailMain.Caption := rsClearCache;
          DetailMain.Visible := True;
          DetailMain.Enabled := Length(Keys) > 0;
        end;
      opCodegen:
        with FState.FData.Schemas[FCurrentRecord] do
        begin
          DetailTitle.Caption := TableName;
          Preview := StateText(FPreviewSQL, rsSQLPreview, rsPascalPreview);
          DetailMeta.Caption := OpsSourceName(Source) + Sep + Description + Sep + Preview;
          MemoContent := OpsSchemaCode(FState.FData.Schemas[FCurrentRecord], FPreviewSQL);
          DetailMain.Caption := StateText(FPreviewSQL, rsShowPascal, rsShowSQL);
          DetailAlt.Caption := rsCopyCode;
          DetailMore.Caption := StateText(Imported, rsRemoveTable, rsImportTable);
          DetailMain.Visible := True;
          DetailAlt.Visible := True;
          DetailMore.Visible := True;
        end;
      opApiDocs:
        with FState.FData.Apis[FCurrentRecord] do
        begin
          DetailTitle.Caption := Method + ' ' + Path;
          DetailMeta.Caption := Description;
          if RequestBody <> '' then MemoContent := rsRequestBody + NL +
            FormattedJson(RequestBody) + NL + NL;
          if FTryExample then MemoContent := MemoContent + rsLocalResponse + '  HTTP ' +
            IntToStr(StatusCode) + NL + FormattedJson(ResponseBody)
          else MemoContent := MemoContent + rsResponseSchema + NL + FormattedJson(Schema);
          DetailMain.Caption := StateText(FTryExample, rsShowSchema, rsRunExample);
          DetailMain.Visible := True;
        end;
      opFlows:
        with FState.FData.Flows[FCurrentRecord] do
        begin
          DetailTitle.Caption := Name;
          DetailMeta.Caption := Key + Sep + OpsCategoryName(Category) + Sep + 'v' +
            IntToStr(Version);
          for Index := 0 to High(Steps) do
          begin
            if Index > 0 then MemoContent := MemoContent + NL;
            MemoContent := MemoContent + IntToStr(Index + 1) + '. ' + Steps[Index];
          end;
          DetailMain.Enabled := Enabled;
          DetailMain.Caption := rsStartSample;
          DetailMain.Visible := True;
          DetailAlt.Caption := StateText(Enabled, rsSuspendFlow, rsActivateFlow);
          DetailAlt.Visible := True;
        end;
    end;
  DetailMemo.Text := MemoContent;
end;

procedure TAdminOperationsForm.FilterRecords(Sender: TObject);
begin
  if FUpdating or (FState = nil) then Exit;
  RecordFeedback.Caption := '';
  RefreshRecords;
end;

procedure TAdminOperationsForm.RecordActionClicked(Sender: TObject);
begin
  if FState = nil then Exit;
  case FKind of
    opCodegen:
      begin
        FShowCatalog := not FShowCatalog;
        RecordAction.Caption := StateText(FShowCatalog, rsImportedTables, rsBrowseSchemas);
        RecordFeedback.Caption := '';
        RefreshRecords;
      end;
    opFlows: NewFlow;
    else
      begin
        if FKind = opCache then Inc(FSample);
        FTryExample := False;
        RefreshRecords;
        RecordFeedback.Caption := rsRefreshed;
      end;
  end;
end;

procedure TAdminOperationsForm.RecordSecondaryClicked(Sender: TObject);
begin
  if FState = nil then Exit;
  if FKind = opFlows then
  begin
    ImportFlow;
    Exit;
  end;
  ResetRecordFilters;
  RecordFeedback.Caption := '';
  RefreshRecords;
end;

procedure TAdminOperationsForm.ResetRecordFilters;
begin
  FUpdating := True;
  try
    RecordSearch.Text := '';
    RecordAdvanced.Text := '';
    if RecordFilter.Items.Count > 0 then RecordFilter.ItemIndex := 0;
  finally
    FUpdating := False;
  end;
end;

procedure TAdminOperationsForm.DetailClicked(Sender: TObject);
var
  Index, Count: Integer;
  MessageText: string;
begin
  if (FState = nil) or (FCurrentRecord < 0) then Exit;
  Index := FCurrentRecord;
  MessageText := '';
  case FKind of
    opOnlineUsers:
      with FState.FData.Sessions[Index] do
      begin
        Active := False;
        MessageText := Format(rsSessionEnded, [Account]);
      end;
    opScheduledJobs:
      with FState.FData.Jobs[Index] do
      begin
        if Sender = DetailMain then
        begin
          if not Enabled then Exit;
          RunOpsJob(FState.FData.Jobs[Index], Now);
          MessageText := Format(rsJobRan, [Name]);
        end
        else
        begin
          Enabled := not Enabled;
          MessageText := Format(rsJobStatusChanged, [Name, StateText(Enabled, rsEnabled, rsPaused)]);
        end;
      end;
    opCache:
      with FState.FData.Caches[Index] do
      begin
        Count := Length(Keys);
        if Count = 0 then Exit;
        SetLength(Keys, 0);
        MessageText := Format(rsCacheCleared, [Count, Name]);
      end;
    opCodegen:
      with FState.FData.Schemas[Index] do
      begin
        if Sender = DetailMain then FPreviewSQL := not FPreviewSQL
        else if Sender = DetailAlt then
        begin
          Clipboard.AsText := DetailMemo.Text;
          MessageText := rsCodeCopied;
        end
        else
        begin
          Imported := not Imported;
          MessageText := Format(StateText(Imported, rsTableImported, rsTableRemoved),
            [TableName]);
        end;
      end;
    opApiDocs:
      begin
        FTryExample := not FTryExample;
        if FTryExample then MessageText := rsExampleReady;
      end;
    opFlows:
      with FState.FData.Flows[Index] do
      begin
        if Sender = DetailMain then
        begin
          if StartOpsTask(FState.FData, Index, Now) < 0 then Exit;
          FState.SyncTasks;
          MessageText := rsSampleStarted;
        end
        else
        begin
          Enabled := not Enabled;
          MessageText := Format(rsProcessStatusChanged,
            [Name, StateText(Enabled, rsActive, rsSuspended)]);
        end;
      end;
  end;
  RefreshRecords;
  RecordFeedback.Caption := MessageText;
end;

procedure TAdminOperationsForm.NewFlow;
var
  NameInput: string;
  Index: Integer;
begin
  NameInput := '';
  if not TyInputQuery(rsNewProcess, rsProcessPrompt, NameInput) then Exit;
  Index := AddOpsFlow(FState.FData, NameInput);
  if Index < 0 then
  begin
    RecordFeedback.Caption := rsInvalidProcessName;
    Exit;
  end;
  ResetRecordFilters;
  RefreshRecords(Index);
  RecordFeedback.Caption := Format(rsProcessAdded, [FState.FData.Flows[Index].Name]);
end;

procedure TAdminOperationsForm.ImportFlow;
const
  MaxDefinitionBytes = 64 * 1024;
var
  Input: TFileStream;
  Json: string;
  Index: Integer;
begin
  ProcessFile.Filter := rsProcessFilter;
  if not ProcessFile.Execute then Exit;
  Index := -1;
  try
    Input := TFileStream.Create(ProcessFile.FileName, fmOpenRead or fmShareDenyWrite);
    try
      if (Input.Size > 0) and (Input.Size <= MaxDefinitionBytes) then
      begin
        SetLength(Json, Input.Size);
        Input.ReadBuffer(Json[1], Length(Json));
        if Copy(Json, 1, 3) = #$EF#$BB#$BF then Delete(Json, 1, 3);
        Index := ImportOpsFlow(FState.FData, Json);
      end;
    finally
      Input.Free;
    end;
  except
    on E: Exception do Index := -1;
  end;
  if Index < 0 then
  begin
    RecordFeedback.Caption := rsBadProcessFile;
    Exit;
  end;
  ResetRecordFilters;
  RefreshRecords(Index);
  RecordFeedback.Caption := Format(rsProcessImported, [FState.FData.Flows[Index].Name]);
end;

function SampleAt(ARecent, AOffset: Integer): TOpsServerSample;
begin
  Result := OpsServerSamples[(ARecent + AOffset + 1) mod Length(OpsServerSamples)];
end;

procedure AppendSeriesValue(var AValues: string; AValue: Integer);
begin
  if AValues <> '' then AValues := AValues + ',';
  AValues := AValues + IntToStr(AValue);
end;

function UpdateSampleTimes(ACategories: TStrings; ASample: Integer): TDateTime;
var
  Index: Integer;
begin
  Result := IncMinute(EncodeTime(10, 30, 0, 0),
    (ASample - High(OpsServerSamples)) * 5);
  ACategories.BeginUpdate;
  try
    ACategories.Clear;
    for Index := Low(OpsServerSamples) to High(OpsServerSamples) do
      ACategories.Add(FormatDateTime('hh:nn', IncMinute(Result,
        (Index - High(OpsServerSamples)) * 5)));
  finally
    ACategories.EndUpdate;
  end;
end;

procedure TAdminOperationsForm.UpdateCache;
var
  Index, TotalKeys, OpsPerSecond: Integer;
  Values: string;
  MemoryMiB: Double;
begin
  TotalKeys := 0;
  for Index := 0 to High(FState.FData.Caches) do
    Inc(TotalKeys, Length(FState.FData.Caches[Index].Keys));
  OpsPerSecond := SampleAt(FSample, High(OpsServerSamples)).Requests + 18;
  CacheStatus.Caption := rsCacheStatus;
  CacheMode.Caption := rsCacheMode;
  CacheClients.Caption := rsCacheClients;
  CacheUptime.Caption := rsCacheUptime;
  CacheKeys.Caption := Format(rsCacheKeys, [TotalKeys]);
  MemoryMiB := 0.75 + TotalKeys * 0.025;
  CacheMemory.Caption := Format(rsCacheMemory, [MemoryMiB]);
  CacheCpu.Caption := Format(rsCacheCpu, [OpsPerSecond / 62]);
  CacheThroughput.Caption := Format(rsCacheThroughput, [OpsPerSecond]);
  CacheGauge.Position := Round(MemoryMiB * 25);
  CacheGauge.BarTextFormat := rsCacheMemoryGauge;
  Values := '';
  for Index := Low(OpsServerSamples) to High(OpsServerSamples) do
    AppendSeriesValue(Values, SampleAt(FSample, Index).Requests + 18);
  UpdateSampleTimes(CacheChart.Categories, FSample);
  CacheChart.Series[0].Values := Values;
end;

procedure TAdminOperationsForm.UpdateServer;
var
  Index: Integer;
  Sample: TOpsServerSample;
  CpuValues, MemoryValues, DiskValues: string;
  CaptureTime: TDateTime;
begin
  Sample := SampleAt(FSample, High(OpsServerSamples));
  CpuValue.Caption := IntToStr(Sample.Cpu) + '%';
  MemoryValue.Caption := IntToStr(Sample.Memory) + '%';
  DiskValue.Caption := IntToStr(Sample.Disk) + '%';
  CpuGauge.Position := Sample.Cpu;
  MemoryGauge.Position := Sample.Memory;
  DiskGauge.Position := Sample.Disk;

  CpuValues := '';
  MemoryValues := '';
  DiskValues := '';
  CaptureTime := UpdateSampleTimes(ServerChart.Categories, FSample);
  ServerTimestamp.Caption := Format(rsCaptured, [FormatDateTime('hh:nn', CaptureTime)]);
  for Index := Low(OpsServerSamples) to High(OpsServerSamples) do
  begin
    Sample := SampleAt(FSample, Index);
    AppendSeriesValue(CpuValues, Sample.Cpu);
    AppendSeriesValue(MemoryValues, Sample.Memory);
    AppendSeriesValue(DiskValues, Sample.Disk);
  end;
  ServerChart.Series[0].Name := rsServerCpu;
  ServerChart.Series[1].Name := rsServerMemory;
  ServerChart.Series[2].Name := rsServerDisk;
  ServerChart.Series[0].Values := CpuValues;
  ServerChart.Series[1].Values := MemoryValues;
  ServerChart.Series[2].Values := DiskValues;

  ServerGrid.BeginUpdate;
  try
    ServerGrid.RowCount := 6;
    ServerGrid.Cells[0, 0] := rsServerHost;
    ServerGrid.Cells[1, 0] := 'admin-demo-01';
    ServerGrid.Cells[0, 1] := rsServerSystem;
    ServerGrid.Cells[1, 1] := 'Linux 6.6 x86_64';
    ServerGrid.Cells[0, 2] := rsServerUptime;
    ServerGrid.Cells[1, 2] := rsServerUptimeValue;
    ServerGrid.Cells[0, 3] := rsServerCores;
    ServerGrid.Cells[1, 3] := '4';
    ServerGrid.Cells[0, 4] := rsServerCapacity;
    ServerGrid.Cells[1, 4] := '16 GiB';
    ServerGrid.Cells[0, 5] := rsServerStorage;
    ServerGrid.Cells[1, 5] := '120 GiB';
  finally
    ServerGrid.EndUpdate;
  end;
end;

procedure TAdminOperationsForm.RefreshServerClicked(Sender: TObject);
begin
  if FState = nil then Exit;
  Inc(FSample);
  UpdateServer;
end;

procedure TAdminOperationsForm.RefreshTasks(APreferred: Integer);
var
  Index, Count, Selection: Integer;
  Query: string;
begin
  if (FState = nil) or (csDestroying in ComponentState) then Exit;
  Query := UTF8LowerCase(Trim(InboxSearch.Text));
  if APreferred < 0 then APreferred := FCurrentTask;
  FUpdating := True;
  InboxList.Items.BeginUpdate;
  try
    InboxList.Items.Clear;
    SetLength(FTaskIndexes, Length(FState.FData.Tasks));
    Count := 0;
    Selection := 0;
    for Index := High(FState.FData.Tasks) downto 0 do
      with FState.FData.Tasks[Index] do
        if ((Status = tsPending) = (FKind = opPending)) and
          ContainsText(Subject + ' ' + Requester, Query) then
        begin
          if Index = APreferred then Selection := Count;
          InboxList.Items.Add(Subject);
          FTaskIndexes[Count] := Index;
          Inc(Count);
        end;
    SetLength(FTaskIndexes, Count);
  finally
    InboxList.Items.EndUpdate;
    FUpdating := False;
  end;
  InboxList.Visible := Count > 0;
  InboxEmpty.Visible := Count = 0;
  if Count = 1 then InboxCount.Caption := rsOneRequest
  else InboxCount.Caption := Format(rsRequests, [Count]);
  if Count > 0 then
  begin
    InboxList.ItemIndex := Selection;
    TaskSelectionChanged(InboxList);
  end
  else
  begin
    FCurrentTask := -1;
    TaskNote.Text := '';
    UpdateTask;
  end;
end;

procedure TAdminOperationsForm.FilterTasks(Sender: TObject);
begin
  if FUpdating or (FState = nil) then Exit;
  TaskFeedback.Caption := '';
  RefreshTasks;
end;

procedure TAdminOperationsForm.TaskSelectionChanged(Sender: TObject);
var
  Index: Integer;
begin
  if FUpdating or (FState = nil) or (csDestroying in ComponentState) then Exit;
  Index := InboxList.ItemIndex;
  if (Index < 0) or (Index > High(FTaskIndexes)) then Exit;
  if FCurrentTask <> FTaskIndexes[Index] then TaskNote.Text := '';
  FCurrentTask := FTaskIndexes[Index];
  UpdateTask;
end;

procedure TAdminOperationsForm.UpdateTask;
var
  HasTask, Pending: Boolean;
begin
  HasTask := FCurrentTask >= 0;
  Pending := FKind = opPending;
  TaskTitle.Caption := rsSelectTask;
  TaskMeta.Caption := '';
  TaskSummary.Caption := '';
  TaskDecisionNote.Caption := '';
  TaskHistoryLabel.Visible := HasTask;
  TaskHistory.Visible := HasTask;
  TaskNote.Visible := HasTask and Pending;
  ApproveButton.Visible := HasTask and Pending;
  RejectButton.Visible := HasTask and Pending;
  TaskDecisionNote.Visible := HasTask and not Pending;
  if not HasTask then Exit;

  with FState.FData.Tasks[FCurrentTask] do
  begin
    TaskTitle.Caption := Subject;
    TaskMeta.Caption := Requester + Sep + FState.FData.Flows[FlowIndex].Name +
      Sep + OpsTaskStatus(Status);
    TaskSummary.Caption := Details;
    if Note <> '' then TaskDecisionNote.Caption := Format(rsDecisionNote, [Note]);
    TaskHistory.BeginUpdate;
    try
      TaskHistory.RowCount := 2;
      TaskHistory.Cells[0, 0] := rsRequestSubmitted;
      TaskHistory.Cells[1, 0] := Requester;
      TaskHistory.Cells[2, 0] := DateStamp(Submitted);
      if Pending then TaskHistory.RowCount := 1
      else
      begin
        TaskHistory.Cells[0, 1] := OpsTaskStatus(Status);
        TaskHistory.Cells[1, 1] := rsReviewer;
        TaskHistory.Cells[2, 1] := DateStamp(Resolved);
      end;
    finally
      TaskHistory.EndUpdate;
    end;
  end;
end;

procedure TAdminOperationsForm.DecideTask(Sender: TObject);
var
  Index: Integer;
  NewStatus: TOpsTaskStatus;
begin
  if (FKind <> opPending) or (FState = nil) or (FCurrentTask < 0) then Exit;
  Index := FCurrentTask;
  if Sender = ApproveButton then NewStatus := tsApproved
  else NewStatus := tsRejected;
  if ResolveOpsTask(FState.FData, Index, NewStatus, Now, TaskNote.Text) then
  begin
    FState.SyncTasks(Index);
    TaskFeedback.Caption := Format(rsTaskDecided, [FState.FData.Tasks[Index].Subject]);
  end;
end;

procedure TAdminOperationsForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
