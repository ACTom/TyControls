unit admin_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TAdminPage = (apOverview, apUsers, apRoles, apMenus, apDepartments,
    apPositions, apDictionaries, apSettings, apAnnouncements, apOperationLogs,
    apLoginLogs, apFiles, apStorage, apClients, apOnlineUsers, apScheduledJobs,
    apCache, apServer, apCodegen, apApiDocs, apFlows, apPending, apCompleted,
    apNewRequest, apRequests, apAlerts);
  TDirectoryPage = apUsers..apRoles;
  TManagementPage = apMenus..apClients;
  TAdminPermission = (pmAnalytics, pmDirectory, pmRoles, pmCatalogs, pmAudit,
    pmOperations, pmWorkflow);
  TAdminPermissions = set of TAdminPermission;

  TDirectoryEntry = record
    ID: Integer;
    Name, Detail, LastSeen, Account, Phone: string;
    RoleID, Scope, DepartmentID: Integer;
    CreatedOn: TDateTime;
    Active, Selected: Boolean;
    Permissions: TAdminPermissions;
  end;
  TDirectoryEntries = array of TDirectoryEntry;
  TDirectory = array[TDirectoryPage] of TDirectoryEntries;
  TRowIndexes = array of Integer;

  TManagementEntry = record
    ID, ParentID: Integer;
    Name, Code, Detail, Extra, Location: string;
    ChangedOn: TDateTime;
    Active, Flagged: Boolean;
  end;
  TManagementEntries = array of TManagementEntry;
  PManagementEntries = ^TManagementEntries;
  TManagementCatalogs = array[TManagementPage] of TManagementEntries;

  TUserFilters = record
    Account, Phone: string;
    DepartmentID: Integer;
    FromDate, ToDate: TDateTime;
  end;

const
  ScopeCount = 3;

procedure SeedDirectory(out AData: TDirectory);
procedure SeedManagement(out AData: TManagementCatalogs);
function ScopeName(AIndex: Integer): string;
function StatusName(AActive: Boolean): string;
function PermissionName(APermission: TAdminPermission): string;
function RoleName(const AData: TDirectory; AID: Integer): string;
function RoleMembers(const AData: TDirectory; AID: Integer): Integer;
function FindEntries(const AData: TDirectory; APage: TDirectoryPage;
  const AKeyword: string; AStatus: Integer): TRowIndexes;
function ManagementIndex(const AEntries: TManagementEntries; AID: Integer): Integer;
function SectionContains(const AEntries: TManagementEntries; AParentID, AID: Integer): Boolean;
function NextManagementID(const AEntries: TManagementEntries): Integer;

implementation

uses SysUtils, LazUTF8;

resourcestring
  rsEnabled = 'Enabled';
  rsDisabled = 'Disabled';
  rsUnassigned = 'Unassigned';
  rsScopeGlobal = 'Global';
  rsScopeTeam = 'Own team';
  rsScopeSelf = 'Self only';
  rsUser01 = 'Shuyan Lin';
  rsUser02 = 'Qinghe Gu';
  rsUser03 = 'Zhiqiu Ye';
  rsUser04 = 'Jingming Zhou';
  rsUser05 = 'Tinglan Shen';
  rsUser06 = 'Anran Xu';
  rsUser07 = 'Muyang Jiang';
  rsUser08 = 'Yunchuan Song';
  rsUser09 = 'Xingye Han';
  rsUser10 = 'Zhiqing Jiang';
  rsUser11 = 'Yizhou Cheng';
  rsUser12 = 'Qingyue Lu';
  rsUser13 = 'Yunshu Fang';
  rsUser14 = 'Nianning Su';
  rsUser15 = 'Nanqiao Tao';
  rsUser16 = 'Lezhi Bai';
  rsUser17 = 'Yutong He';
  rsUser18 = 'Jiamu Meng';
  rsRole01 = 'System Admin';
  rsRoleDetail01 = 'Manage the workspace, accounts, and access';
  rsRole02 = 'Ops Lead';
  rsRoleDetail02 = 'Manage team metrics and operations plans';
  rsRole03 = 'Ops Specialist';
  rsRoleDetail03 = 'Manage content and order operations';
  rsRole04 = 'Data Analyst';
  rsRoleDetail04 = 'View traffic and conversion data';
  rsRole05 = 'Support Agent';
  rsRoleDetail05 = 'View orders and customer details';
  rsRole06 = 'Finance Reviewer';
  rsRoleDetail06 = 'Review revenue and settlements';
  rsRole07 = 'Content Editor';
  rsRoleDetail07 = 'Maintain products and help content';
  rsRole08 = 'Partner';
  rsRoleDetail08 = 'View assigned partner projects';
  rsRole09 = 'Read-only Guest';
  rsRoleDetail09 = 'View the public workspace overview';
  rspmAnalytics = 'View analytics';
  rspmDirectory = 'Manage accounts';
  rspmRoles = 'Manage roles';
  rspmCatalogs = 'Manage system directories';
  rspmAudit = 'Review audit logs';
  rspmOperations = 'Manage system operations';
  rspmWorkflow = 'Manage workflows';
  rsCatalogMenu0 = 'Analytics';
  rsCatalogMenu1 = 'System management';
  rsCatalogMenu2 = 'Users';
  rsCatalogMenu3 = 'Roles';
  rsCatalogMenu4 = 'Menus';
  rsCatalogMenu5 = 'Departments';
  rsCatalogMenu6 = 'Positions';
  rsCatalogMenu7 = 'Audit logs';
  rsCatalogMenu8 = 'Workflow';
  rsCatalogMenu9 = 'Definitions';
  rsDepartment0 = 'Headquarters';
  rsDepartmentLead0 = 'Mei Chen';
  rsDepartment1 = 'Engineering';
  rsDepartmentLead1 = 'Yun Peng';
  rsDepartment2 = 'Operations';
  rsDepartmentLead2 = 'Qinghe Gu';
  rsDepartment3 = 'Support';
  rsDepartmentLead3 = 'Tinglan Shen';
  rsDepartment4 = 'Platform';
  rsDepartmentLead4 = 'Shuyan Lin';
  rsDepartment5 = 'Growth';
  rsDepartmentLead5 = 'Zhiqiu Ye';
  rsDepartment6 = 'Finance';
  rsDepartmentLead6 = 'Yunchuan Song';
  rsPosition0 = 'Platform engineer';
  rsPositionDetail0 = 'Maintain the internal platform';
  rsPosition1 = 'Application engineer';
  rsPositionDetail1 = 'Deliver workspace features';
  rsPosition2 = 'Operations lead';
  rsPositionDetail2 = 'Coordinate daily operations';
  rsPosition3 = 'Growth analyst';
  rsPositionDetail3 = 'Review acquisition and conversion';
  rsPosition4 = 'Support specialist';
  rsPositionDetail4 = 'Assist workspace users';
  rsPosition5 = 'Finance reviewer';
  rsPositionDetail5 = 'Review revenue and billing';
  rsPosition6 = 'Support coordinator';
  rsPositionDetail6 = 'Coordinate support schedules';
  rsPosition7 = 'Workspace administrator';
  rsPositionDetail7 = 'Maintain access and policies';
  rsPosition8 = 'Data engineer';
  rsPositionDetail8 = 'Maintain reporting pipelines';
  rsDictionary1 = 'Account status';
  rsDictionaryDetail1 = 'States used by the user directory';
  rsDictionary2 = 'Notification audience';
  rsDictionaryDetail2 = 'Audience options for announcements';
  rsDictionary3 = 'Priority';
  rsDictionaryDetail3 = 'Work item priority levels';
  rsDictionary4 = 'Enabled';
  rsDictionaryDetail4 = 'Account can sign in';
  rsDictionary5 = 'Disabled';
  rsDictionaryDetail5 = 'Account access is suspended';
  rsDictionary6 = 'Everyone';
  rsDictionaryDetail6 = 'Visible across the workspace';
  rsDictionary7 = 'Team leads';
  rsDictionaryDetail7 = 'Visible to team leads';
  rsDictionary8 = 'High';
  rsDictionaryDetail8 = 'Review first';
  rsDictionary9 = 'Normal';
  rsDictionaryDetail9 = 'Standard priority';
  rsDictionary10 = 'Low';
  rsDictionaryDetail10 = 'Review when time permits';
  rsSetting0 = 'Session lifetime';
  rsSetting1 = 'Page size';
  rsSetting2 = 'Default currency';
  rsSetting3 = 'Workspace contact';
  rsSetting4 = 'Notification digest';
  rsSetting5 = 'Report retention days';
  rsNotice0 = 'November workspace review';
  rsNoticePublisher0 = 'Mei Chen';
  rsNoticeBody0 = 'Team leads can review the month-end metrics and add context by Friday.';
  rsNotice1 = 'Planned maintenance';
  rsNoticePublisher1 = 'Shuyan Lin';
  rsNoticeBody1 = 'The reporting dashboard will be refreshed during the evening maintenance window.';
  rsNotice2 = 'Directory contact updates';
  rsNoticePublisher2 = 'Tinglan Shen';
  rsNoticeBody2 = 'Please verify team contact details before the next on-call rotation.';
  rsNotice3 = 'December rollout checklist';
  rsNoticePublisher3 = 'Qinghe Gu';
  rsNoticeBody3 = 'Draft the owners and due dates for this month’s workspace rollout.';
  rsNotice4 = 'Support schedule';
  rsNoticePublisher4 = 'Tinglan Shen';
  rsNoticeBody4 = 'The updated rotation is available from the workspace operations team.';
  rsOperation0 = 'Profile updated';
  rsOperationModule0 = 'Users';
  rsOperationType0 = 'Update';
  rsOperation1 = 'Role grant saved';
  rsOperationModule1 = 'Roles';
  rsOperationType1 = 'Update';
  rsOperation2 = 'Notice published';
  rsOperationModule2 = 'Announcements';
  rsOperationType2 = 'Publish';
  rsOperation3 = 'Department created';
  rsOperationModule3 = 'Departments';
  rsOperationType3 = 'Create';
  rsOperation4 = 'File registered';
  rsOperationModule4 = 'Files';
  rsOperationType4 = 'Create';
  rsOperation5 = 'Parameter changed';
  rsOperationModule5 = 'Parameters';
  rsOperationType5 = 'Update';
  rsOperation6 = 'Client state saved';
  rsOperationModule6 = 'Clients';
  rsOperationType6 = 'Update';
  rsOperation7 = 'Dictionary value added';
  rsOperationModule7 = 'Dictionaries';
  rsOperationType7 = 'Create';
  rsOperation8 = 'Role update rejected';
  rsOperationModule8 = 'Roles';
  rsOperationType8 = 'Update';
  rsOperation9 = 'Position created';
  rsOperationModule9 = 'Positions';
  rsOperationType9 = 'Create';
  rsLoginDesktop = 'Desktop';
  rsLoginApproval = 'Passkey';
  rsLoginBrowser = 'Browser';
  rsLoginPassword = 'Password';
  rsFile0 = 'November report';
  rsFile1 = 'Directory example';
  rsFile2 = 'Workspace banner';
  rsFile3 = 'Logo guide';
  rsFile4 = 'Ops review';
  rsFile5 = 'Team contact list';
  rsFile6 = 'Monthly snapshot';
  rsFile7 = 'Release notes';
  rsFile8 = 'Illustration pack';
  rsStorage0 = 'Workspace library';
  rsStorageLocal = 'Local demo';
  rsStorage1 = 'Report archive';
  rsStorage2 = 'Image library';
  rsClient0 = 'Desktop workspace';
  rsClient1 = 'Reporting viewer';
  rsClient2 = 'Workflow console';
  rsClient3 = 'Partner portal';
  rsClient4 = 'Operations console';

procedure SeedDirectory(out AData: TDirectory);
const
  UserNames: array[0..17] of PResStringRec = (
    @rsUser01, @rsUser02, @rsUser03,
    @rsUser04, @rsUser05, @rsUser06,
    @rsUser07, @rsUser08, @rsUser09,
    @rsUser10, @rsUser11, @rsUser12,
    @rsUser13, @rsUser14, @rsUser15,
    @rsUser16, @rsUser17, @rsUser18);
  UserHandles: array[Low(UserNames)..High(UserNames)] of string = (
    'shuyan.lin', 'qinghe.gu', 'zhiqiu.ye', 'jingming.zhou', 'tinglan.shen',
    'anran.xu', 'muyang.jiang', 'yunchuan.song', 'xingye.han', 'zhiqing.jiang',
    'yizhou.cheng', 'qingyue.lu', 'yunshu.fang', 'nianning.su', 'nanqiao.tao',
    'lezhi.bai', 'yutong.he', 'jiamu.meng');
  RoleNames: array[0..8] of PResStringRec = (
    @rsRole01, @rsRole02, @rsRole03,
    @rsRole04, @rsRole05, @rsRole06,
    @rsRole07, @rsRole08, @rsRole09);
  RoleDetails: array[0..8] of PResStringRec = (
    @rsRoleDetail01, @rsRoleDetail02, @rsRoleDetail03,
    @rsRoleDetail04, @rsRoleDetail05, @rsRoleDetail06,
    @rsRoleDetail07, @rsRoleDetail08, @rsRoleDetail09);
  RoleScopes: array[Low(RoleNames)..High(RoleNames)] of Integer = (0, 1, 1, 0, 1, 0, 1, 2, 2);
  UserRoles: array[Low(UserNames)..High(UserNames)] of Integer = (
    0, 1, 2, 3, 4, 2, 3, 5, 6, 4, 2, 1, 5, 6, 7, 8, 4, 2);
  UserDepartments: array[Low(UserNames)..High(UserNames)] of Integer = (
    5, 3, 6, 2, 4, 3, 6, 7, 3, 4, 6, 1, 7, 2, 4, 1, 4, 2);
  DefaultPermissions: array[Low(RoleNames)..High(RoleNames)] of TAdminPermissions = (
    [Low(TAdminPermission)..High(TAdminPermission)],
    [pmAnalytics, pmDirectory, pmCatalogs, pmOperations, pmWorkflow],
    [pmAnalytics, pmCatalogs, pmWorkflow], [pmAnalytics, pmAudit],
    [pmDirectory], [pmAnalytics, pmAudit], [pmCatalogs],
    [pmWorkflow], [pmAnalytics]);
var
  Index: Integer;
begin
  SetLength(AData[apRoles], Length(RoleNames));
  for Index := Low(RoleNames) to High(RoleNames) do
    with AData[apRoles][Index] do
    begin
      ID := 201 + Index;
      Name := LoadResString(RoleNames[Index]);
      Detail := LoadResString(RoleDetails[Index]);
      Scope := RoleScopes[Index];
      Active := Index <> 7;
      Permissions := DefaultPermissions[Index];
    end;

  SetLength(AData[apUsers], Length(UserNames));
  for Index := Low(UserNames) to High(UserNames) do
    with AData[apUsers][Index] do
    begin
      ID := 1001 + Index;
      Name := LoadResString(UserNames[Index]);
      Account := UserHandles[Index];
      Detail := Account + '@example.com';
      Phone := Format('555-01%.2d', [Index]);
      DepartmentID := UserDepartments[Index];
      CreatedOn := EncodeDate(2025, 11, Index + 1);
      RoleID := AData[apRoles][UserRoles[Index]].ID;
      LastSeen := Format('2025-11-%d', [30 - (Index div 2)]);
      Active := (Index mod 5) <> 4;
    end;
end;

procedure SeedManagement(out AData: TManagementCatalogs);

  procedure Add(APage: TManagementPage; AID, AParentID: Integer;
    const AName, ACode, ADetail: string; const AExtra: string = '';
    ADay: Integer = 0; AActive: Boolean = True; AFlagged: Boolean = False;
    const ALocation: string = '');
  var
    Index: Integer;
  begin
    Index := Length(AData[APage]);
    SetLength(AData[APage], Index + 1);
    with AData[APage][Index] do
    begin
      ID := AID;
      ParentID := AParentID;
      Name := AName;
      Code := ACode;
      Detail := ADetail;
      Extra := AExtra;
      Location := ALocation;
      Active := AActive;
      Flagged := AFlagged;
      if ADay > 0 then
        ChangedOn := EncodeDate(2025, 11, ADay) + EncodeTime(8 + AID mod 9, AID * 17 mod 60, 0, 0);
    end;
  end;

begin
  AData := Default(TManagementCatalogs);
  Add(apMenus, 1, 0, rsCatalogMenu0, 'analytics', 'layout-dashboard');
  Add(apMenus, 2, 0, rsCatalogMenu1, 'system', 'settings');
  Add(apMenus, 3, 2, rsCatalogMenu2, 'system.users', 'users');
  Add(apMenus, 4, 2, rsCatalogMenu3, 'system.roles', 'shield-check');
  Add(apMenus, 5, 2, rsCatalogMenu4, 'system.menus', 'list-tree');
  Add(apMenus, 6, 2, rsCatalogMenu5, 'system.departments', 'building-2');
  Add(apMenus, 7, 2, rsCatalogMenu6, 'system.positions', 'briefcase');
  Add(apMenus, 8, 0, rsCatalogMenu7, 'audit', 'clipboard-list');
  Add(apMenus, 9, 0, rsCatalogMenu8, 'workflow', 'workflow');
  Add(apMenus, 10, 9, rsCatalogMenu9, 'workflow.definitions', 'git-branch');
  Add(apDepartments, 1, 0, rsDepartment0, 'HQ', rsDepartmentLead0);
  Add(apDepartments, 2, 1, rsDepartment1, 'ENG', rsDepartmentLead1);
  Add(apDepartments, 3, 1, rsDepartment2, 'OPS', rsDepartmentLead2);
  Add(apDepartments, 4, 1, rsDepartment3, 'CS', rsDepartmentLead3);
  Add(apDepartments, 5, 2, rsDepartment4, 'PLAT', rsDepartmentLead4);
  Add(apDepartments, 6, 3, rsDepartment5, 'GROWTH', rsDepartmentLead5);
  Add(apDepartments, 7, 1, rsDepartment6, 'FIN', rsDepartmentLead6);
  Add(apPositions, 1, 5, rsPosition0, 'PLAT-ENG', rsPositionDetail0);
  Add(apPositions, 2, 2, rsPosition1, 'APP-ENG', rsPositionDetail1);
  Add(apPositions, 3, 3, rsPosition2, 'OPS-LEAD', rsPositionDetail2);
  Add(apPositions, 4, 6, rsPosition3, 'GROWTH-AN', rsPositionDetail3);
  Add(apPositions, 5, 4, rsPosition4, 'SUPPORT', rsPositionDetail4);
  Add(apPositions, 6, 7, rsPosition5, 'FIN-REV', rsPositionDetail5);
  Add(apPositions, 7, 4, rsPosition6, 'CS-COORD', rsPositionDetail6, '', 0, False);
  Add(apPositions, 8, 1, rsPosition7, 'HQ-ADMIN', rsPositionDetail7);
  Add(apPositions, 9, 2, rsPosition8, 'DATA-ENG', rsPositionDetail8);
  Add(apDictionaries, 1, 0, rsDictionary1, 'account_status', rsDictionaryDetail1);
  Add(apDictionaries, 2, 0, rsDictionary2, 'notice_audience', rsDictionaryDetail2);
  Add(apDictionaries, 3, 0, rsDictionary3, 'priority', rsDictionaryDetail3);
  Add(apDictionaries, 4, 1, rsDictionary4, 'enabled', rsDictionaryDetail4);
  Add(apDictionaries, 5, 1, rsDictionary5, 'disabled', rsDictionaryDetail5);
  Add(apDictionaries, 6, 2, rsDictionary6, 'all', rsDictionaryDetail6);
  Add(apDictionaries, 7, 2, rsDictionary7, 'team_leads', rsDictionaryDetail7);
  Add(apDictionaries, 8, 3, rsDictionary8, 'high', rsDictionaryDetail8);
  Add(apDictionaries, 9, 3, rsDictionary9, 'normal', rsDictionaryDetail9);
  Add(apDictionaries, 10, 3, rsDictionary10, 'low', rsDictionaryDetail10);
  Add(apSettings, 1, 0, rsSetting0, 'session.hours', '48', '', 0, True, True);
  Add(apSettings, 2, 0, rsSetting1, 'table.page_size', '8', '', 0, True, True);
  Add(apSettings, 3, 0, rsSetting2, 'billing.currency', 'CNY', '', 0, True, True);
  Add(apSettings, 4, 0, rsSetting3, 'workspace.contact', 'support@example.com');
  Add(apSettings, 5, 0, rsSetting4, 'notifications.digest', 'weekly');
  Add(apSettings, 6, 0, rsSetting5, 'reports.retention_days', '90');
  Add(apAnnouncements, 1, 0, rsNotice0, rsNoticePublisher0, rsNoticeBody0, '', 21);
  Add(apAnnouncements, 2, 0, rsNotice1, rsNoticePublisher1, rsNoticeBody1, '', 18);
  Add(apAnnouncements, 3, 0, rsNotice2, rsNoticePublisher2, rsNoticeBody2, '', 16);
  Add(apAnnouncements, 4, 0, rsNotice3, rsNoticePublisher3, rsNoticeBody3, '', 26, False);
  Add(apAnnouncements, 5, 0, rsNotice4, rsNoticePublisher4, rsNoticeBody4, '', 14);
  Add(apOperationLogs, 1, 0, rsOperation0, 'shuyan.lin', rsOperationModule0, rsOperationType0, 29, True, False, '192.0.2.20');
  Add(apOperationLogs, 2, 0, rsOperation1, 'qinghe.gu', rsOperationModule1, rsOperationType1, 29, True, False, '192.0.2.21');
  Add(apOperationLogs, 3, 0, rsOperation2, 'tinglan.shen', rsOperationModule2, rsOperationType2, 28, True, False, '192.0.2.22');
  Add(apOperationLogs, 4, 0, rsOperation3, 'shuyan.lin', rsOperationModule3, rsOperationType3, 28, True, False, '192.0.2.23');
  Add(apOperationLogs, 5, 0, rsOperation4, 'anran.xu', rsOperationModule4, rsOperationType4, 27, True, False, '192.0.2.24');
  Add(apOperationLogs, 6, 0, rsOperation5, 'yunchuan.song', rsOperationModule5, rsOperationType5, 27, True, False, '192.0.2.25');
  Add(apOperationLogs, 7, 0, rsOperation6, 'shuyan.lin', rsOperationModule6, rsOperationType6, 26, True, False, '192.0.2.26');
  Add(apOperationLogs, 8, 0, rsOperation7, 'qinghe.gu', rsOperationModule7, rsOperationType7, 26, True, False, '192.0.2.27');
  Add(apOperationLogs, 9, 0, rsOperation8, 'yizhou.cheng', rsOperationModule8, rsOperationType8, 25, False, False, '192.0.2.28');
  Add(apOperationLogs, 10, 0, rsOperation9, 'qingyue.lu', rsOperationModule9, rsOperationType9, 25, True, False, '192.0.2.29');
  Add(apLoginLogs, 1, 0, 'shuyan.lin', '192.0.2.31', rsLoginDesktop, rsLoginApproval, 30);
  Add(apLoginLogs, 2, 0, 'qinghe.gu', '192.0.2.32', rsLoginBrowser, rsLoginPassword, 30);
  Add(apLoginLogs, 3, 0, 'zhiqiu.ye', '192.0.2.33', rsLoginBrowser, rsLoginPassword, 29);
  Add(apLoginLogs, 4, 0, 'jingming.zhou', '192.0.2.34', rsLoginDesktop, rsLoginApproval, 29);
  Add(apLoginLogs, 5, 0, 'tinglan.shen', '192.0.2.35', rsLoginBrowser, rsLoginPassword, 28, False);
  Add(apLoginLogs, 6, 0, 'anran.xu', '192.0.2.36', rsLoginBrowser, rsLoginPassword, 28);
  Add(apLoginLogs, 7, 0, 'muyang.jiang', '192.0.2.37', rsLoginDesktop, rsLoginApproval, 27);
  Add(apLoginLogs, 8, 0, 'yunchuan.song', '192.0.2.38', rsLoginBrowser, rsLoginPassword, 27);
  Add(apLoginLogs, 9, 0, 'xingye.han', '192.0.2.39', rsLoginBrowser, rsLoginPassword, 26, False);
  Add(apLoginLogs, 10, 0, 'zhiqing.jiang', '192.0.2.40', rsLoginDesktop, rsLoginApproval, 26);
  Add(apLoginLogs, 11, 0, 'yizhou.cheng', '192.0.2.41', rsLoginBrowser, rsLoginPassword, 25);
  Add(apFiles, 1, 0, rsFile0, 'november-report.pdf', 'PDF', '842 KB', 29);
  Add(apFiles, 2, 0, rsFile1, 'directory-example.csv', 'CSV', '16 KB', 28);
  Add(apFiles, 3, 0, rsFile2, 'workspace-banner.png', 'PNG', '284 KB', 27);
  Add(apFiles, 4, 0, rsFile3, 'logo-guide.pdf', 'PDF', '1.2 MB', 26);
  Add(apFiles, 5, 0, rsFile4, 'ops-review.txt', 'TXT', '6 KB', 25);
  Add(apFiles, 6, 0, rsFile5, 'team-contacts.csv', 'CSV', '8 KB', 23);
  Add(apFiles, 7, 0, rsFile6, 'monthly-snapshot.zip', 'ZIP', '3.4 MB', 20);
  Add(apFiles, 8, 0, rsFile7, 'release-notes.txt', 'TXT', '12 KB', 19);
  Add(apFiles, 9, 0, rsFile8, 'illustrations.zip', 'ZIP', '4.7 MB', 18, False);
  Add(apStorage, 1, 0, rsStorage0, 'workspace-assets', rsStorageLocal, '', 0, True, True);
  Add(apStorage, 2, 0, rsStorage1, 'reports-archive', rsStorageLocal);
  Add(apStorage, 3, 0, rsStorage2, 'image-library', rsStorageLocal);
  Add(apClients, 1, 0, rsClient0, 'desktop-workspace', 'workspace:read directory:read');
  Add(apClients, 2, 0, rsClient1, 'reporting-viewer', 'analytics:read');
  Add(apClients, 3, 0, rsClient2, 'workflow-console', 'workflow:read workflow:run');
  Add(apClients, 4, 0, rsClient3, 'partner-portal', 'workspace:read', '', 0, False);
  Add(apClients, 5, 0, rsClient4, 'operations-console', 'operations:read');
end;

function PermissionName(APermission: TAdminPermission): string;
const
  Names: array[TAdminPermission] of PResStringRec = (@rspmAnalytics, @rspmDirectory, @rspmRoles, @rspmCatalogs, @rspmAudit, @rspmOperations, @rspmWorkflow);
begin
  Result := LoadResString(Names[APermission]);
end;

function ManagementIndex(const AEntries: TManagementEntries; AID: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(AEntries) do
    if AEntries[I].ID = AID then Exit(I);
  Result := -1;
end;

function SectionContains(const AEntries: TManagementEntries; AParentID, AID: Integer): Boolean;
var
  Index, Depth: Integer;
begin
  if AParentID = 0 then Exit(True);
  for Depth := 0 to High(AEntries) do
  begin
    if AParentID = AID then Exit(True);
    Index := ManagementIndex(AEntries, AID);
    if Index < 0 then Break;
    AID := AEntries[Index].ParentID;
  end;
  Result := False;
end;

function NextManagementID(const AEntries: TManagementEntries): Integer;
var
  Item: TManagementEntry;
begin
  Result := 1;
  for Item in AEntries do
    if Item.ID >= Result then Result := Item.ID + 1;
end;

function ScopeName(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := rsScopeGlobal;
    1: Result := rsScopeTeam;
    2: Result := rsScopeSelf;
  else
    Result := '';
  end;
end;

function StatusName(AActive: Boolean): string;
begin
  if AActive then Result := rsEnabled
  else Result := rsDisabled;
end;

function RoleName(const AData: TDirectory; AID: Integer): string;
var
  Entry: TDirectoryEntry;
begin
  for Entry in AData[apRoles] do
    if Entry.ID = AID then Exit(Entry.Name);
  Result := rsUnassigned;
end;

function RoleMembers(const AData: TDirectory; AID: Integer): Integer;
var
  Entry: TDirectoryEntry;
begin
  Result := 0;
  for Entry in AData[apUsers] do
    if Entry.RoleID = AID then Inc(Result);
end;

function FindEntries(const AData: TDirectory; APage: TDirectoryPage;
  const AKeyword: string; AStatus: Integer): TRowIndexes;
var
  Index, Count: Integer;
  Needle, SearchText: string;
  Entry: TDirectoryEntry;
begin
  Result := nil;
  Needle := UTF8LowerCase(Trim(AKeyword));
  Count := 0;
  SetLength(Result, Length(AData[APage]));
  for Index := 0 to High(AData[APage]) do
  begin
    Entry := AData[APage][Index];
    if ((AStatus = 1) and not Entry.Active) or ((AStatus = 2) and Entry.Active) then
      Continue;
    SearchText := Entry.Name + #9 + Entry.Detail + #9 + IntToStr(Entry.ID);
    if APage = apUsers then SearchText := SearchText + #9 + Entry.Account + #9 + Entry.Phone +
      #9 + RoleName(AData, Entry.RoleID);
    if (Needle <> '') and (Pos(Needle, UTF8LowerCase(SearchText)) = 0) then
      Continue;
    Result[Count] := Index;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

end.
