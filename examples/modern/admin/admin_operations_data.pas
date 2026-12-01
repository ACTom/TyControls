unit admin_operations_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TOpsSession = record
    Account, Client, Address, Location: string;
    SignedIn: TDateTime;
    Active: Boolean;
  end;

  TOpsJob = record
    Name, GroupName, Schedule, Target: string;
    Enabled: Boolean;
    Runs: array of TDateTime;
  end;

  TOpsCache = record
    Name, Prefix, Description: string;
    TTL: Integer;
    Keys: array of string;
  end;

  TOpsSchemaSource = (ssWorkspace, ssReporting);
  TOpsColumnKind = (ckId, ckText, ckBoolean, ckTimestamp, ckAmount);
  TOpsField = record
    Name: string;
    Kind: TOpsColumnKind;
  end;
  TOpsSchema = record
    Source: TOpsSchemaSource;
    TableName, Description: string;
    Fields: array of TOpsField;
    Imported: Boolean;
  end;

  TOpsApi = record
    Name, Method, Path, Description, RequestBody, Schema, ResponseBody: string;
    StatusCode: Integer;
  end;

  TOpsFlowCategory = (fcOperations, fcFinance, fcAccess);
  TOpsFlow = record
    Name, Key: string;
    Category: TOpsFlowCategory;
    Version: Integer;
    Enabled: Boolean;
    Steps: array of string;
  end;

  TOpsTaskStatus = (tsPending, tsApproved, tsRejected);
  TOpsTask = record
    Subject, Requester, Details, Note: string;
    FlowIndex: Integer;
    Submitted, Resolved: TDateTime;
    Status: TOpsTaskStatus;
  end;

  TOpsData = record
    Sessions: array of TOpsSession;
    Jobs: array of TOpsJob;
    Caches: array of TOpsCache;
    Schemas: array of TOpsSchema;
    Apis: array of TOpsApi;
    Flows: array of TOpsFlow;
    Tasks: array of TOpsTask;
  end;

  TOpsServerSample = record
    Cpu, Memory, Disk, Requests: Integer;
  end;

const
  OpsServerSamples: array[0..5] of TOpsServerSample = (
    (Cpu: 22; Memory: 46; Disk: 35; Requests: 105),
    (Cpu: 34; Memory: 49; Disk: 35; Requests: 124),
    (Cpu: 27; Memory: 50; Disk: 36; Requests: 116),
    (Cpu: 43; Memory: 54; Disk: 37; Requests: 158),
    (Cpu: 37; Memory: 53; Disk: 37; Requests: 142),
    (Cpu: 29; Memory: 51; Disk: 38; Requests: 131));

procedure SeedOperations(out AData: TOpsData);
procedure RunOpsJob(var AJob: TOpsJob; ATime: TDateTime);
function OpsSourceName(ASource: TOpsSchemaSource): string;
function OpsCategoryName(ACategory: TOpsFlowCategory): string;
function OpsTaskStatus(AStatus: TOpsTaskStatus): string;
function OpsSchemaCode(const ASchema: TOpsSchema; ASQL: Boolean): string;
function FindOpsFlow(const AData: TOpsData; const AKey: string): Integer;
function AddOpsFlow(var AData: TOpsData; const AName: string): Integer;
function ImportOpsFlow(var AData: TOpsData; const AJson: string): Integer;
function StartOpsTask(var AData: TOpsData; AFlowIndex: Integer;
  ATime: TDateTime): Integer;
function ResolveOpsTask(var AData: TOpsData; AIndex: Integer;
  AStatus: TOpsTaskStatus; ATime: TDateTime; const ANote: string): Boolean;

implementation

uses
  SysUtils, DateUtils, LazUTF8, fpjson, jsonparser;

resourcestring
  rsShuyan = 'Shuyan Lin';
  rsQinghe = 'Qinghe Gu';
  rsZhiqiu = 'Zhiqiu Ye';
  rsTinglan = 'Tinglan Shen';
  rsYunchuan = 'Yunchuan Song';
  rsQingyue = 'Qingyue Lu';
  rsShanghai = 'Shanghai';
  rsHangzhou = 'Hangzhou';
  rsShenzhen = 'Shenzhen';
  rsDesktop = 'Desktop client';
  rsCleanup = 'Purge expired sessions';
  rsSummaries = 'Roll up visit metrics';
  rsSettlement = 'Reconcile settlements';
  rsSnapshots = 'Archive workspace snapshots';
  rsNotifications = 'Send approval reminders';
  rsMaintenance = 'Maintenance';
  rsOperations = 'Operations';
  rsFinance = 'Finance';
  rsAccess = 'Access management';
  rsWorkspace = 'Workspace';
  rsReporting = 'Reporting';
  rsSessionCache = 'Session tokens';
  rsSessionCacheNote = 'Short-lived session identifiers.';
  rsPermissions = 'Role permissions';
  rsPermissionsNote = 'Effective permissions for role assignments.';
  rsOverview = 'Overview metrics';
  rsOverviewNote = 'Aggregates for the overview dashboard.';
  rsLookups = 'Lookup values';
  rsLookupsNote = 'Shared labels and statuses used by the workspace.';
  rsUserTable = 'Workspace user accounts';
  rsRoleTable = 'Roles and access scopes';
  rsJobTable = 'Scheduled task definitions';
  rsVisitsTable = 'Daily visit rollups';
  rsTaskTable = 'Workflow approval requests';
  rsListUsers = 'List users';
  rsListUsersNote = 'Returns a page of workspace accounts.';
  rsGetRole = 'Read a role';
  rsGetRoleNote = 'Returns a role and its access scope.';
  rsGetMetrics = 'Read overview metrics';
  rsGetMetricsNote = 'Returns aggregate visit and order counts.';
  rsListTasks = 'List pending tasks';
  rsListTasksNote = 'Returns pending requests for the signed-in reviewer.';
  rsCreateTask = 'Submit an access request';
  rsCreateTaskNote = 'Creates a request for a role assignment.';
  rsExpenseFlow = 'Expense reimbursement';
  rsAccessFlow = 'Role access request';
  rsPublishFlow = 'Content publication';
  rsSnapshotFlow = 'Snapshot review';
  rsSubmitRequest = 'Submit request';
  rsTeamReview = 'Team review';
  rsFinanceReview = 'Finance review';
  rsSecurityReview = 'Access review';
  rsPublishContent = 'Publish content';
  rsResolve = 'Resolve request';
  rsPending = 'Pending';
  rsApproved = 'Approved';
  rsRejected = 'Rejected';
  rsExpenseRequest = 'November travel reimbursement';
  rsExpenseDetails = 'Reimburse 1,280 CNY for rail travel and the hotel for the November operations review.';
  rsAccessRequest = 'Reporting workspace access';
  rsAccessDetails = 'Grant the Data Analyst role in the reporting workspace for the December planning cycle.';
  rsPublishRequest = 'Publish the winter catalog';
  rsPublishDetails = 'Review the winter catalog copy and schedule publication for December 5.';
  rsSnapshotRequest = 'Review November snapshots';
  rsSnapshotDetails = 'Verify the November workspace archive before it is moved to long-term storage.';
  rsTrainingRequest = 'Customer support workshop';
  rsTrainingDetails = 'Reimburse 680 CNY for the November customer support workshop registration.';
  rsGuestRequest = 'Guest editor access';
  rsGuestDetails = 'Grant a temporary Content Editor role for the partner help center.';
  rsTrainingNote = 'The registration matches the training budget.';
  rsGuestNote = 'Please request the read-only role for the review.';
  rsNewTaskDetails = 'Sample request for the %s workflow.';

procedure SeedOperations(out AData: TOpsData);
var
  Snapshot: TDateTime;

  procedure Session(const AName, AClient, AAddress, ALocation: string;
    AMinutes: Integer);
  var
    Index: Integer;
  begin
    Index := Length(AData.Sessions);
    SetLength(AData.Sessions, Index + 1);
    with AData.Sessions[Index] do
    begin
      Account := AName;
      Client := AClient;
      Address := AAddress;
      Location := ALocation;
      SignedIn := IncMinute(Snapshot, -AMinutes);
      Active := True;
    end;
  end;

  procedure Job(const AName, AGroup, ASchedule, ATarget: string;
    AEnabled: Boolean; ALastRunHours: Integer);
  var
    Index: Integer;
  begin
    Index := Length(AData.Jobs);
    SetLength(AData.Jobs, Index + 1);
    with AData.Jobs[Index] do
    begin
      Name := AName;
      GroupName := AGroup;
      Schedule := ASchedule;
      Target := ATarget;
      Enabled := AEnabled;
    end;
    RunOpsJob(AData.Jobs[Index], IncHour(Snapshot, -ALastRunHours - 24));
    RunOpsJob(AData.Jobs[Index], IncHour(Snapshot, -ALastRunHours));
  end;

  procedure Cache(const AName, APrefix, ADescription: string; ATTL: Integer;
    const AKeys: array of string);
  var
    Index, KeyIndex: Integer;
  begin
    Index := Length(AData.Caches);
    SetLength(AData.Caches, Index + 1);
    with AData.Caches[Index] do
    begin
      Name := AName;
      Prefix := APrefix;
      Description := ADescription;
      TTL := ATTL;
      SetLength(Keys, Length(AKeys));
      for KeyIndex := 0 to High(AKeys) do
        Keys[KeyIndex] := APrefix + AKeys[KeyIndex];
    end;
  end;

  procedure Schema(ASource: TOpsSchemaSource; const ATable, ADescription: string;
    AImported: Boolean; const ANames: array of string;
    const AKinds: array of TOpsColumnKind);
  var
    Index, FieldIndex: Integer;
  begin
    Index := Length(AData.Schemas);
    SetLength(AData.Schemas, Index + 1);
    with AData.Schemas[Index] do
    begin
      Source := ASource;
      TableName := ATable;
      Description := ADescription;
      Imported := AImported;
      SetLength(Fields, Length(ANames));
      for FieldIndex := 0 to High(Fields) do
      begin
        Fields[FieldIndex].Name := ANames[FieldIndex];
        Fields[FieldIndex].Kind := AKinds[FieldIndex];
      end;
    end;
  end;

  procedure Api(const AName, AMethod, APath, ADescription, ARequestBody,
    ASchema, AResponseBody: string; AStatusCode: Integer);
  var
    Index: Integer;
  begin
    Index := Length(AData.Apis);
    SetLength(AData.Apis, Index + 1);
    with AData.Apis[Index] do
    begin
      Name := AName;
      Method := AMethod;
      Path := APath;
      Description := ADescription;
      RequestBody := ARequestBody;
      Schema := ASchema;
      ResponseBody := AResponseBody;
      StatusCode := AStatusCode;
    end;
  end;

  procedure Flow(const AName, AKey: string; ACategory: TOpsFlowCategory;
    AVersion: Integer; AEnabled: Boolean; const ASteps: array of string);
  var
    Index, StepIndex: Integer;
  begin
    Index := Length(AData.Flows);
    SetLength(AData.Flows, Index + 1);
    with AData.Flows[Index] do
    begin
      Name := AName;
      Key := AKey;
      Category := ACategory;
      Version := AVersion;
      Enabled := AEnabled;
      SetLength(Steps, Length(ASteps));
      for StepIndex := 0 to High(ASteps) do Steps[StepIndex] := ASteps[StepIndex];
    end;
  end;

  procedure Task(const ASubject, ARequester, ADetails, ANote: string;
    AFlowIndex, AHours: Integer; AStatus: TOpsTaskStatus);
  var
    Index: Integer;
  begin
    Index := Length(AData.Tasks);
    SetLength(AData.Tasks, Index + 1);
    with AData.Tasks[Index] do
    begin
      Subject := ASubject;
      Requester := ARequester;
      Details := ADetails;
      Note := ANote;
      FlowIndex := AFlowIndex;
      Submitted := IncHour(Snapshot, -AHours);
      Status := AStatus;
      if AStatus <> tsPending then Resolved := IncHour(Submitted, 1);
    end;
  end;

begin
  AData := Default(TOpsData);
  Snapshot := EncodeDateTime(2025, 11, 30, 10, 30, 0, 0);
  Session(rsShuyan, 'Edge 131', '192.0.2.18', rsShanghai, 14);
  Session(rsQinghe, rsDesktop, '192.0.2.54', rsHangzhou, 26);
  Session(rsZhiqiu, 'Firefox 133', '198.51.100.27', rsShenzhen, 31);
  Session(rsTinglan, 'Chrome 131', '203.0.113.42', rsShanghai, 47);
  Session(rsYunchuan, rsDesktop, '192.0.2.83', rsShanghai, 68);
  Session(rsQingyue, 'Edge 131', '198.51.100.82', rsHangzhou, 84);

  Job(rsCleanup, rsMaintenance, '*/15 * * * *', 'sessions.purge_expired', True, 1);
  Job(rsSummaries, rsReporting, '0 2 * * *', 'metrics.rollup_visits', True, 8);
  Job(rsSettlement, rsFinance, '30 3 * * *', 'finance.reconcile', True, 7);
  Job(rsSnapshots, rsMaintenance, '0 5 * * 1', 'workspace.archive', False, 144);
  Job(rsNotifications, rsOperations, '0 9 * * 1-5', 'workflow.send_reminders', True, 48);

  Cache(rsSessionCache, 'auth:session:', rsSessionCacheNote, 1800,
    ['1041', '1042', '1043', '1044', '1045', '1046']);
  Cache(rsPermissions, 'auth:role:', rsPermissionsNote, 900,
    ['201', '202', '203', '204', '205']);
  Cache(rsOverview, 'overview:', rsOverviewNote, 600,
    ['visits:day', 'visits:week', 'traffic', 'orders']);
  Cache(rsLookups, 'lookup:', rsLookupsNote, 3600,
    ['order_status', 'scope', 'workflow_state']);

  Schema(ssWorkspace, 'workspace_user', rsUserTable, True,
    ['id', 'display_name', 'email', 'active', 'last_sign_in'],
    [ckId, ckText, ckText, ckBoolean, ckTimestamp]);
  Schema(ssWorkspace, 'workspace_role', rsRoleTable, True,
    ['id', 'name', 'scope', 'enabled'], [ckId, ckText, ckText, ckBoolean]);
  Schema(ssWorkspace, 'scheduled_job', rsJobTable, False,
    ['id', 'name', 'cron_expression', 'enabled'], [ckId, ckText, ckText, ckBoolean]);
  Schema(ssReporting, 'daily_visit', rsVisitsTable, True,
    ['id', 'sample_date', 'channel', 'conversion_rate'],
    [ckId, ckTimestamp, ckText, ckAmount]);
  Schema(ssReporting, 'approval_request', rsTaskTable, False,
    ['id', 'subject', 'status', 'submitted_at'], [ckId, ckText, ckText, ckTimestamp]);

  Api(rsListUsers, 'GET', '/api/users?limit=2', rsListUsersNote, '',
    '{"items":[{"id":"integer","name":"string"}],"total":"integer"}',
    '{"items":[{"id":1001,"name":"Shuyan Lin"},{"id":1002,"name":"Qinghe Gu"}],"total":18}', 200);
  Api(rsGetRole, 'GET', '/api/roles/204', rsGetRoleNote, '',
    '{"id":"integer","name":"string","scope":"string"}',
    '{"id":204,"name":"Data Analyst","scope":"team"}', 200);
  Api(rsGetMetrics, 'GET', '/api/overview', rsGetMetricsNote, '',
    '{"visits":"integer","orders":"integer","period":"string"}',
    '{"visits":84260,"orders":1248,"period":"2025-W48"}', 200);
  Api(rsListTasks, 'GET', '/api/tasks?status=pending', rsListTasksNote, '',
    '{"items":[{"id":"integer","subject":"string","status":"string"}]}',
    '{"items":[{"id":4101,"subject":"Travel reimbursement","status":"pending"}]}', 200);
  Api(rsCreateTask, 'POST', '/api/tasks', rsCreateTaskNote,
    '{"flow":"role_access","subject":"Reporting access"}',
    '{"id":"integer","status":"string"}', '{"id":4110,"status":"pending"}', 201);

  Flow(rsExpenseFlow, 'expense_reimbursement', fcFinance, 3, True,
    [rsSubmitRequest, rsTeamReview, rsFinanceReview, rsResolve]);
  Flow(rsAccessFlow, 'role_access', fcAccess, 2, True,
    [rsSubmitRequest, rsTeamReview, rsSecurityReview, rsResolve]);
  Flow(rsPublishFlow, 'content_publication', fcOperations, 5, True,
    [rsSubmitRequest, rsTeamReview, rsPublishContent]);
  Flow(rsSnapshotFlow, 'snapshot_review', fcOperations, 1, False,
    [rsSubmitRequest, rsTeamReview, rsResolve]);

  Task(rsGuestRequest, rsTinglan, rsGuestDetails, rsGuestNote, 1, 72, tsRejected);
  Task(rsTrainingRequest, rsQingyue, rsTrainingDetails, rsTrainingNote, 0, 48, tsApproved);
  Task(rsSnapshotRequest, rsYunchuan, rsSnapshotDetails, '', 3, 29, tsPending);
  Task(rsPublishRequest, rsTinglan, rsPublishDetails, '', 2, 24, tsPending);
  Task(rsAccessRequest, rsZhiqiu, rsAccessDetails, '', 1, 10, tsPending);
  Task(rsExpenseRequest, rsQinghe, rsExpenseDetails, '', 0, 5, tsPending);
end;

procedure RunOpsJob(var AJob: TOpsJob; ATime: TDateTime);
var
  Index: Integer;
begin
  Index := Length(AJob.Runs);
  SetLength(AJob.Runs, Index + 1);
  AJob.Runs[Index] := ATime;
end;

function OpsSourceName(ASource: TOpsSchemaSource): string;
begin
  case ASource of
    ssWorkspace: Result := rsWorkspace;
    ssReporting: Result := rsReporting;
  end;
end;

function OpsCategoryName(ACategory: TOpsFlowCategory): string;
begin
  case ACategory of
    fcOperations: Result := rsOperations;
    fcFinance: Result := rsFinance;
    fcAccess: Result := rsAccess;
  end;
end;

function OpsTaskStatus(AStatus: TOpsTaskStatus): string;
begin
  case AStatus of
    tsPending: Result := rsPending;
    tsApproved: Result := rsApproved;
    tsRejected: Result := rsRejected;
  end;
end;

function PascalName(const AName: string): string;
var
  C: Char;
  UpperNext: Boolean;
begin
  Result := '';
  UpperNext := True;
  for C in AName do
    if C = '_' then UpperNext := True
    else
    begin
      if UpperNext then Result := Result + UpCase(C)
      else Result := Result + C;
      UpperNext := False;
    end;
end;

function OpsSchemaCode(const ASchema: TOpsSchema; ASQL: Boolean): string;
const
  PascalTypes: array[TOpsColumnKind] of string =
    ('Int64', 'string', 'Boolean', 'TDateTime', 'Currency');
  SQLTypes: array[TOpsColumnKind] of string =
    ('BIGINT PRIMARY KEY', 'VARCHAR(255)', 'BOOLEAN', 'TIMESTAMP', 'DECIMAL(12,4)');
var
  Index: Integer;
  Field: TOpsField;
begin
  if ASQL then Result := 'CREATE TABLE ' + ASchema.TableName + ' (' + LineEnding
  else Result := 'type' + LineEnding + '  T' + PascalName(ASchema.TableName) +
    ' = record' + LineEnding;
  for Index := 0 to High(ASchema.Fields) do
  begin
    Field := ASchema.Fields[Index];
    if ASQL then
    begin
      Result := Result + '  ' + Field.Name + ' ' + SQLTypes[Field.Kind];
      if Index < High(ASchema.Fields) then Result := Result + ',';
    end
    else Result := Result + '    ' + PascalName(Field.Name) + ': ' +
      PascalTypes[Field.Kind] + ';';
    Result := Result + LineEnding;
  end;
  if ASQL then Result := Result + ');'
  else Result := Result + '  end;';
end;

function FindOpsFlow(const AData: TOpsData; const AKey: string): Integer;
begin
  for Result := 0 to High(AData.Flows) do
    if SameText(AData.Flows[Result].Key, AKey) then Exit;
  Result := -1;
end;

function AddOpsFlow(var AData: TOpsData; const AName: string): Integer;
var
  Number: Integer;
  Flow: TOpsFlow;
begin
  Result := -1;
  Flow.Name := Trim(AName);
  if (Flow.Name = '') or (UTF8Length(Flow.Name) > 80) then Exit;
  Number := Length(AData.Flows) + 1;
  repeat
    Flow.Key := 'process_' + IntToStr(Number);
    Inc(Number);
  until FindOpsFlow(AData, Flow.Key) < 0;
  Flow.Category := fcOperations;
  Flow.Version := 1;
  Flow.Enabled := True;
  Flow.Steps := [rsSubmitRequest, rsTeamReview, rsResolve];
  Result := Length(AData.Flows);
  SetLength(AData.Flows, Result + 1);
  AData.Flows[Result] := Flow;
end;

function ImportOpsFlow(var AData: TOpsData; const AJson: string): Integer;
var
  Json, Steps: TJSONData;
  Definition: TJSONObject;
  Flow: TOpsFlow;
  Index: Integer;
  Category: string;
  C: Char;
begin
  Result := -1;
  try
    Json := GetJSON(AJson);
  except
    on E: EJSONParser do Exit;
  end;
  try
    if not (Json is TJSONObject) then Exit;
    Definition := TJSONObject(Json);
    Flow.Name := Trim(Definition.Get('name', ''));
    Flow.Key := Trim(Definition.Get('key', ''));
    if (Flow.Name = '') or (UTF8Length(Flow.Name) > 80) or
      (Length(Flow.Key) < 1) or (Length(Flow.Key) > 48) or
      not (Flow.Key[1] in ['a'..'z']) or
      (FindOpsFlow(AData, Flow.Key) >= 0) then Exit;
    for C in Flow.Key do
      if not (C in ['a'..'z', '0'..'9', '_']) then Exit;
    Category := Definition.Get('category', 'operations');
    case Category of
      'operations': Flow.Category := fcOperations;
      'finance': Flow.Category := fcFinance;
      'access': Flow.Category := fcAccess;
      else Exit;
    end;
    Flow.Version := Definition.Get('version', 1);
    if Flow.Version < 1 then Exit;
    Flow.Enabled := Definition.Get('enabled', True);
    Steps := Definition.Find('steps');
    if not (Steps is TJSONArray) or (Steps.Count = 0) or (Steps.Count > 12) then Exit;
    SetLength(Flow.Steps, Steps.Count);
    for Index := 0 to Steps.Count - 1 do
    begin
      if Steps.Items[Index].JSONType <> jtString then Exit;
      Flow.Steps[Index] := Trim(Steps.Items[Index].AsString);
      if (Flow.Steps[Index] = '') or (UTF8Length(Flow.Steps[Index]) > 80) then Exit;
    end;
    Result := Length(AData.Flows);
    SetLength(AData.Flows, Result + 1);
    AData.Flows[Result] := Flow;
  finally
    Json.Free;
  end;
end;

function StartOpsTask(var AData: TOpsData; AFlowIndex: Integer;
  ATime: TDateTime): Integer;
begin
  Result := -1;
  if (AFlowIndex < 0) or (AFlowIndex > High(AData.Flows)) or
    not AData.Flows[AFlowIndex].Enabled then Exit;
  Result := Length(AData.Tasks);
  SetLength(AData.Tasks, Result + 1);
  with AData.Tasks[Result] do
  begin
    FlowIndex := AFlowIndex;
    Subject := AData.Flows[AFlowIndex].Name;
    Details := Format(rsNewTaskDetails, [AData.Flows[AFlowIndex].Name]);
    Requester := rsShuyan;
    Submitted := ATime;
    Status := tsPending;
  end;
end;

function ResolveOpsTask(var AData: TOpsData; AIndex: Integer;
  AStatus: TOpsTaskStatus; ATime: TDateTime; const ANote: string): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex <= High(AData.Tasks)) and
    (AStatus <> tsPending) and (AData.Tasks[AIndex].Status = tsPending);
  if not Result then Exit;
  with AData.Tasks[AIndex] do
  begin
    Status := AStatus;
    Resolved := ATime;
    Note := Trim(ANote);
  end;
end;

end.
