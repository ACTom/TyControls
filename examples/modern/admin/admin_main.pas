unit admin_main;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, Types, Forms, Controls,
  admin_data, admin_entry_dialog,
  tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.GlyphButtons, tyControls.Icons.Lucide, tyControls.Image,
  tyControls.ListGroupPanel, tyControls.Breadcrumb, tyControls.PageControl,
  tyControls.TabSheet, tyControls.Edit, tyControls.ComboBox, tyControls.Card,
  tyControls.Chart, tyControls.Segmented, tyControls.Grid, tyControls.GridPanel,
  tyControls.Pagination, tyControls.Empty, tyControls.Painter,
  tyControls.TreeView, tyControls.CheckListBox, tyControls.ListBox, tyControls.DateTimePicker,
  admin_management,
  tyControls.ScrollBox, tyControls.ScrollContent, tyControls.CheckBox, tyControls.ProgressBar,
  tyControls.Badge, tyControls.Controller, admin_request_form;

type
  TDirectoryView = record
    SearchBox: TTyEdit;
    StatusFilter: TTyComboBox;
    SelectedCount, Feedback, ResultCount: TTyLabel;
    DisableSelected, ClearSelected: TTyButton;
    Grid: TTyStringGrid;
    Empty: TTyEmpty;
    Pager: TTyPagination;
    Matches: TRowIndexes;
    Keyword: string;
    StatusIndex: Integer;
  end;

  TAdminMainForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowTitleBar: TTyTitleBar;
    ThemeModeButton: TTyGlyphButton;
    AccentPicker: TTyComboBox;
    Sidebar: TTyPanel;
    Brand: TTyPanel;
    BrandMark: TTyPanel;
    BrandIcon: TTyImage;
    BrandName: TTyLabel;
    SidebarFooter: TTyPanel;
    SidebarStatus: TTyPanel;
    SidebarNote: TTyLabel;
    Nav: TTyListGroupPanel;
    SidebarRule: TTyPanel;
    Workspace: TTyPanel;
    UtilityBar: TTyPanel;
    Breadcrumb: TTyBreadcrumb;
    QuickSearch: TTyEdit;
    QuickSearchButton: TTyGlyphButton;
    BellButton: TTyGlyphButton;
    BellBadge: TTyBadge;
    WorkspacePages: TTyPageControl;
    OverviewPage: TTyTabSheet;
    OverviewArea: TTyPanel;
    OverviewScroll: TTyScrollBox;
    OverviewViewport: TTyScrollContent;
    ActivityTitle: TTyLabel;
    WeeklyActivityChart: TTyChart;
    ActivityCard: TTyCard;
    ActivityCell: TTyGridCell;
    ProgressTitle: TTyLabel;
    ProgressName1: TTyLabel;
    ProgressValue1: TTyLabel;
    ProgressBar1: TTyProgressBar;
    ProgressName2: TTyLabel;
    ProgressValue2: TTyLabel;
    ProgressBar2: TTyProgressBar;
    ProgressName3: TTyLabel;
    ProgressValue3: TTyLabel;
    ProgressBar3: TTyProgressBar;
    ProgressName4: TTyLabel;
    ProgressValue4: TTyLabel;
    ProgressBar4: TTyProgressBar;
    ProgressCard: TTyCard;
    ProgressCell: TTyGridCell;
    OverviewDetailLayout: TTyGridPanel;
    TaskListTitle: TTyLabel;
    TaskListSummary: TTyLabel;
    OverviewTask1: TTyCheckBox;
    OverviewTask2: TTyCheckBox;
    OverviewTask3: TTyCheckBox;
    OverviewTask4: TTyCheckBox;
    TaskListCard: TTyCard;
    OverviewContent: TTyPanel;
    OverviewBanner: TTyCard;
    BannerTitle: TTyLabel;
    BannerNote: TTyLabel;
    BannerDate: TTyLabel;
    BannerCaption: TTyLabel;
    MetricsLayout: TTyGridPanel;
    VisitsCell: TTyGridCell;
    VisitsCard: TTyCard;
    VisitsLabel: TTyLabel;
    VisitsValue: TTyLabel;
    VisitsDelta: TTyLabel;
    VisitsDeltaNote: TTyLabel;
    VisitsIconTile: TTyPanel;
    VisitsIcon: TTyImage;
    ActiveCell: TTyGridCell;
    ActiveCard: TTyCard;
    ActiveLabel: TTyLabel;
    ActiveValue: TTyLabel;
    ActiveDelta: TTyLabel;
    ActiveDeltaNote: TTyLabel;
    ActiveIconTile: TTyPanel;
    ActiveIcon: TTyImage;
    OrdersCell: TTyGridCell;
    OrdersCard: TTyCard;
    OrdersLabel: TTyLabel;
    OrdersValue: TTyLabel;
    OrdersDelta: TTyLabel;
    OrdersDeltaNote: TTyLabel;
    OrdersIconTile: TTyPanel;
    OrdersIcon: TTyImage;
    RevenueCell: TTyGridCell;
    RevenueCard: TTyCard;
    RevenueLabel: TTyLabel;
    RevenueValue: TTyLabel;
    RevenueDelta: TTyLabel;
    RevenueDeltaNote: TTyLabel;
    RevenueIconTile: TTyPanel;
    RevenueIcon: TTyImage;
    ChartsLayout: TTyGridPanel;
    TrendCell: TTyGridCell;
    TrendCard: TTyCard;
    TrendTitle: TTyLabel;
    TrendCaption: TTyLabel;
    TrendRange: TTySegmented;
    TrendChart: TTyChart;
    TrafficCell: TTyGridCell;
    TrafficCard: TTyCard;
    TrafficTitle: TTyLabel;
    TrafficCaption: TTyLabel;
    TrafficBody: TTyPanel;
    TrafficLegend: TTyPanel;
    TrafficLegendRows: TTyPanel;
    DirectDot: TTyPanel;
    DirectSource: TTyLabel;
    DirectShare: TTyLabel;
    SearchDot: TTyPanel;
    SearchSource: TTyLabel;
    SearchShare: TTyLabel;
    ReferralDot: TTyPanel;
    ReferralSource: TTyLabel;
    ReferralShare: TTyLabel;
    SocialDot: TTyPanel;
    SocialSource: TTyLabel;
    SocialShare: TTyLabel;
    TrafficChart: TTyChart;
    UsersPage: TTyTabSheet;
    UsersArea: TTyPanel;
    UsersTitle: TTyLabel;
    UsersSubtitle: TTyLabel;
    UsersNewButton: TTyGlyphButton;
    UsersWork: TTyPanel;
    UsersDepartmentCard: TTyCard;
    UsersDepartmentTitle, UsersFromLabel, UsersToLabel: TTyLabel;
    UsersDepartmentSearch, UsersAccountFilter, UsersPhoneFilter: TTyEdit;
    UsersDepartmentTree: TTyTreeView;
    UsersDateFrom, UsersDateTo: TTyDateTimePicker;
    UsersExpandTree, UsersCollapseTree, UsersDeleteButton, UsersImportButton,
      UsersExportButton, UsersRefreshButton: TTyButton;
    UsersCard: TTyCard;
    UsersSearchBox: TTyEdit;
    UsersStatusFilter: TTyComboBox;
    UsersSearchButton: TTyButton;
    UsersResetButton: TTyButton;
    UsersSelectedCount: TTyLabel;
    UsersDisableSelected: TTyButton;
    UsersClearSelected: TTyButton;
    UsersFeedback: TTyLabel;
    UsersGrid: TTyStringGrid;
    UsersEmpty: TTyEmpty;
    UsersFooter: TTyPanel;
    UsersResultCount: TTyLabel;
    UsersPager: TTyPagination;
    RolesPage: TTyTabSheet;
    RolesArea: TTyPanel;
    RolesTitle: TTyLabel;
    RolesSubtitle: TTyLabel;
    RolesNewButton: TTyGlyphButton;
    RolesWork: TTyPanel;
    RoleGrantsCard: TTyCard;
    GrantsTitle, GrantRoleName, GrantsFeedback: TTyLabel;
    GrantsList: TTyCheckListBox;
    GrantAllButton, RevokeAllButton: TTyButton;
    RoleDetailMode: TTySegmented;
    MembersList: TTyListBox;
    MemberCandidates: TTyComboBox;
    AssignMemberButton, RevokeMemberButton: TTyButton;
    RolesCard: TTyCard;
    RolesSearchBox: TTyEdit;
    RolesStatusFilter: TTyComboBox;
    RolesSearchButton: TTyButton;
    RolesResetButton: TTyButton;
    RolesSelectedCount: TTyLabel;
    RolesDisableSelected: TTyButton;
    RolesClearSelected: TTyButton;
    RolesFeedback: TTyLabel;
    RolesGrid: TTyStringGrid;
    RolesEmpty: TTyEmpty;
    RolesFooter: TTyPanel;
    RolesResultCount: TTyLabel;
    RolesPager: TTyPagination;
    MenusPage: TTyTabSheet;
    DepartmentsPage: TTyTabSheet;
    PositionsPage: TTyTabSheet;
    DictionariesPage: TTyTabSheet;
    ParametersPage: TTyTabSheet;
    AnnouncementsPage: TTyTabSheet;
    OperationLogsPage: TTyTabSheet;
    LoginLogsPage: TTyTabSheet;
    FilesPage: TTyTabSheet;
    StoragePage: TTyTabSheet;
    ClientsPage: TTyTabSheet;
    OnlineUsersPage: TTyTabSheet;
    ScheduledJobsPage: TTyTabSheet;
    CachePage: TTyTabSheet;
    ServerPage: TTyTabSheet;
    CodegenPage: TTyTabSheet;
    ApiDocsPage: TTyTabSheet;
    FlowsPage: TTyTabSheet;
    PendingPage: TTyTabSheet;
    CompletedPage: TTyTabSheet;
    NewRequestPage: TTyTabSheet;
    RequestsPage: TTyTabSheet;
    AlertsPage: TTyTabSheet;
    ActionIcons: TTyLucideIconFont;
    NavIcons: TTyLucideImageList;
    BrandIcons: TTyLucideImageList;
    VisitsIcons: TTyLucideImageList;
    ActiveIcons: TTyLucideImageList;
    OrdersIcons: TTyLucideImageList;
    RevenueIcons: TTyLucideImageList;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure ToggleAppearance(Sender: TObject);
    procedure ChangeAccent(Sender: TObject);
    procedure ChangeSidebarWidth(Sender: TObject);
    procedure Navigate(Sender: TObject; AGroup, AItem: Integer);
    procedure PageChanged(Sender: TObject);
    procedure ClosePage(Sender: TObject; AIndex: Integer; var AAllow: Boolean);
    procedure CrumbClicked(Sender: TObject; AIndex: Integer);
    procedure SearchEntered(Sender: TObject; var AKey: Word; AShift: TShiftState);
    procedure QuickSearchChanged(Sender: TObject);
    procedure RunQuickSearch(Sender: TObject);
    procedure ChangeRange(Sender: TObject);
    procedure ChecklistChanged(Sender: TObject);
    procedure SearchDirectory(Sender: TObject);
    procedure ResetDirectory(Sender: TObject);
    procedure PageDirectory(Sender: TObject);
    procedure DrawDirectoryCell(Sender: TObject; ACol, ARow: Integer;
      const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
    procedure DenyGridEditing(Sender: TObject; ACol, ARow: Integer; var AAllow: Boolean);
    procedure CheckDirectoryRow(Sender: TObject; ACol, ARow: Integer; AChecked: Boolean);
    procedure ClearSelection(Sender: TObject);
    procedure DisableSelection(Sender: TObject);
    procedure DirectoryRowAction(Sender: TObject; ACol, ARow: Integer);
    procedure CreateEntry(Sender: TObject);
    procedure FilterDepartments(Sender: TObject);
    procedure SelectDepartment(Sender: TTyCustomTreeView; ANode: PTyTreeNode);
    procedure ExpandDepartmentTree(Sender: TObject);
    procedure CollapseDepartmentTree(Sender: TObject);
    procedure SelectRole(Sender: TObject; ACol, ARow: Integer; var ACanSelect: Boolean);
    procedure ChangeRoleGrants(Sender: TObject);
    procedure GrantAll(Sender: TObject);
    procedure RevokeAll(Sender: TObject);
    procedure ChangeRoleDetailMode(Sender: TObject);
    procedure ChangeMemberSelection(Sender: TObject);
    procedure AssignRoleMember(Sender: TObject);
    procedure RevokeRoleMember(Sender: TObject);
    procedure DeleteUsers(Sender: TObject);
    procedure ImportUsers(Sender: TObject);
    procedure ExportUsers(Sender: TObject);
    procedure RefreshUsers(Sender: TObject);
    procedure OpenAlerts(Sender: TObject);
  private
    FPages: array[TAdminPage] of TTyTabSheet;
    FMounted: array[TAdminPage] of Boolean;
    FManagement: TManagementCatalogs;
    FManagementFrames: array[TManagementPage] of TAdminManagementFrame;
    FNewRequest: TAdminNewRequestForm;
    FUserFilters: TUserFilters;
    FEntryDepartmentIDs: TRowIndexes;
    FMemberIndexes, FCandidateIndexes: TRowIndexes;
    FNextUserID, FGrantRoleIndex: Integer;
    FSyncDepartments: Boolean;
    FViews: array[TDirectoryPage] of TDirectoryView;
    FData: TDirectory;
    FEntryDialog: TAdminEntryDialog;
    FEditingPage: TDirectoryPage;
    FEditingIndex: Integer;
    FHomeCrumb, FWeekCaption: string;
    FWeekCategories: TStringList;
    FWeekSeries: array[0..1] of string;
    FExpandedSidebarWidth: Integer;
    FReady, FSyncNavigation, FRefreshing: Boolean;
    procedure ApplyAppearance(ADark: Boolean);
    procedure BindDirectories;
    procedure LocalizeLists;
    procedure FitToWorkArea;
    procedure OpenPage(APage: TAdminPage);
    procedure MountPage(APage: TAdminPage);
    procedure OpenStorageSettings(Sender: TObject);
    procedure HideStrayPopovers;
    procedure OpenNewRequest(Sender: TObject);
    procedure OpenRequests(Sender: TObject);
    procedure ManagementChanged(Sender: TObject);
    procedure RebuildDepartmentTree;
    procedure ResetUserFilters;
    procedure ShowRoleGrants(AIndex: Integer);
    procedure SaveRoleGrants(AValue: TAdminPermissions);
    procedure ShowRoleMembers;
    procedure RefreshRoleMembership(AUser: Integer; AAssign: Boolean);
    procedure ApplyFilters(APage: TDirectoryPage);
    procedure RefreshDirectory(APage: TDirectoryPage; AFirstPage: Boolean = False);
    procedure RenderDirectory(APage: TDirectoryPage);
    function EntryIndex(APage: TDirectoryPage; ARow: Integer): Integer;
    procedure UpdateSelection(APage: TDirectoryPage);
    procedure EditEntry(APage: TDirectoryPage; AIndex: Integer);
    procedure ValidateEntry(Sender: TObject);
    function ConfirmDisable(const AMessage: string): Boolean;
  public
    procedure AfterConstruction; override;
  end;

var
  AdminMainForm: TAdminMainForm;

implementation

uses
  Math, SysUtils, DateUtils, Graphics, Dialogs, LCLType, LazUTF8, CSVDocument,
  admin_confirm_dialog, admin_operations, admin_requests_data, admin_requests, admin_alerts,
  tyControls.Dialogs.FileDialog, tyControls.Popover,
  tyControls.Types, modern_design_theme, tyControls.StyleModel, tyControls.FontUnits;

{$R *.lfm}

const
  AppearanceModes: array[Boolean] of string = ('light', 'dark');
  AccentColors: array[Boolean, 1..4] of string = (
    ('#225EB4', '#087763', '#6848B5', '#8D5312'),
    ('#82B4FA', '#76D6B8', '#C2ABFA', '#F6C078'));
  RowsPerPage = 8;
  UserCSVColumns: array[0..7] of string = ('account', 'name', 'email', 'phone',
    'department_id', 'role_id', 'enabled', 'created_on');
  EnglishPages: array[TAdminPage] of string = (
    'Analytics', 'Users', 'Roles', 'Menus', 'Departments', 'Positions', 'Dictionaries', 'Parameters', 'Announcements', 'Operation logs', 'Login logs', 'Files', 'Storage settings', 'Clients', 'Online users', 'Scheduled jobs', 'Cache monitoring', 'Server monitoring', 'Code generation', 'API docs', 'Definitions', 'Pending', 'Completed', 'New request', 'My requests', 'Alerts');
  ColSelect = 0;
  ColIdentity = 1;
  ColRoleOrScope = 2;
  ColActivity = 3;
  ColStatus = 4;
  ColEdit = 5;
  ColToggle = 6;

resourcestring
  rsOverviewAlias = 'overview';
  rsUsersAlias = 'users';
  rsRolesAlias = 'roles';
  rsWorkspace = 'Workspace';
  rsAllStatuses = 'All statuses';
  rsUserColumn = 'User';
  rsRoleColumn = 'Role';
  rsMembersColumn = 'Members';
  rsStatusColumn = 'Status';
  rsActionsColumn = 'Actions';
  rsSevenDays = '7 days';
  rsFourWeeks = '4 weeks';
  rsMon = 'Mon';
  rsTue = 'Tue';
  rsWed = 'Wed';
  rsThu = 'Thu';
  rsFri = 'Fri';
  rsSat = 'Sat';
  rsSun = 'Sun';
  rsTrendCurrent = 'Current period';
  rsTrendPrevious = 'Previous period';
  rsDirect = 'Direct';
  rsOrganic = 'Organic';
  rsReferrals = 'Referrals';
  rsSocial = 'Social';
  rsTrafficShare = 'Share of visits';
  rsNov3 = 'Nov 3';
  rsNov10 = 'Nov 10';
  rsNov17 = 'Nov 17';
  rsNov24 = 'Nov 24';
  rsTrendWeekly = 'Visits by week';
  rsMemberCount = '%d';
  rsEdit = 'Edit';
  rsDisable = 'Disable';
  rsEnable = 'Enable';
  rsNoRecords = 'No records';
  rsOneRecord = '1 record';
  rsRecordRange = '%d records, showing %d–%d';
  rsSelectedCount = 'Selected: %d';
  rsConfirmBatchDisable = 'Disable selected records (%d)?';
  rsBatchDisabled = 'Disabled records: %d';
  rsConfirmDisable = 'Disable "%s"?';
  rsStatusChanged = '%s "%s".';
  rsNewUser = 'New user';
  rsEditUser = 'Edit user';
  rsNewRole = 'New role';
  rsEditRole = 'Edit role';
  rsRoleName = 'Role name';
  rsRoleNameHint = 'Enter a role name';
  rsRoleDescription = 'Description';
  rsRoleDescriptionHint = 'Enter a role description';
  rsAccessScope = 'Access scope';
  rsEnableRole = 'Enable this role';
  rsNeverSignedIn = 'Never';
  rsCreated = 'Created "%s".';
  rsSaved = 'Saved "%s".';
  rsNameRequired = 'Enter a name.';
  rsEmailRequired = 'Enter an email address.';
  rsRoleDescriptionRequired = 'Enter a role description.';
  rsChooseRoleOrScope = 'Choose a role or access scope.';
  rsInvalidEmail = 'Enter a valid email address.';
  rsDuplicateEmail = 'Another account uses this email address.';
  rsDuplicateRoleName = 'This role name already exists.';
  rsCreatedColumn = 'Created';
  rsScopeColumn = 'Scope';
  rsAllDepartments = 'All departments';
  rsUnassigned = 'Unassigned';
  rsNoRole = 'Select a role';
  rsGrantSummary = '%d grants saved.';
  rsBadDateRange = 'The start date must be before the end date.';
  rsRefreshed = 'List refreshed.';
  rsDeleteTitle = 'Delete accounts';
  rsDeleteSelected = 'Delete the selected accounts (%d)?';
  rsDelete = 'Delete';
  rsDeleted = 'Deleted accounts: %d';
  rsExportUsers = 'Export accounts';
  rsImportUsers = 'Import accounts';
  rsUserCSVFilter = 'CSV files|*.csv';
  rsExportedUsers = 'Exported %d accounts.';
  rsImportedUsers = 'Imported %d accounts.';
  rsExportFailed = 'Could not save the CSV file.';
  rsInvalidImport = 'CSV headers must match the exported file.';
  rsInvalidImportRow = 'Row %d contains invalid or duplicate account data.';
  rsImportReadFailed = 'Could not open the CSV file.';
  rsAccountRequired = 'Enter an account ID.';
  rsDuplicateAccount = 'This account ID already exists.';
  rsNoImportRows = 'The CSV file has no account rows.';
  rsConfirmDeactivation = 'Confirm deactivation';
  rsPermissionTab = 'Permissions';
  rsAccountTab = 'Accounts';
  rsChooseAccount = 'Select an account';
  rsMemberAssigned = 'Assigned "%s" to this role.';
  rsMemberRevoked = 'Revoked this role from "%s".';

resourcestring
  rsChecklistCount = '%d of %d completed';
  rsActivitySeries = 'Session activity';
  rsSwitchDark = 'Switch to dark mode';
  rsSwitchLight = 'Switch to light mode';
  rsAccentHint = 'Accent color';
  rsAccentDefault = 'Default';
  rsAccentBlue = 'Blue';
  rsAccentJade = 'Jade';
  rsAccentViolet = 'Violet';
  rsAccentAmber = 'Amber';

procedure TAdminMainForm.FormCreate(Sender: TObject);
var
  I, PPI: Integer;
  Sheet: TTyTabSheet;
  Permission: TAdminPermission;
begin
  AutoScale;
  PPI := Max(1, Font.PixelsPerInch);
  FExpandedSidebarWidth := (Sidebar.Width * 96 + PPI div 2) div PPI;
  for I := 0 to WorkspacePages.PageCount - 1 do
  begin
    Sheet := TTyTabSheet(WorkspacePages.Pages[I]);
    FPages[TAdminPage(Sheet.Tag)] := Sheet;
  end;
  LocalizeLists;
  if Breadcrumb.Items.Count > 0 then FHomeCrumb := Breadcrumb.Items[0];

  FWeekCategories := TStringList.Create;
  FWeekCategories.Assign(TrendChart.Categories);
  WeeklyActivityChart.Categories.Assign(FWeekCategories);
  if WeeklyActivityChart.Series.Count > 0 then
    WeeklyActivityChart.Series[0].Name := rsActivitySeries;
  ChecklistChanged(nil);
  if TrendChart.Series.Count >= 2 then
  begin
    FWeekSeries[0] := TrendChart.Series[0].Values;
    FWeekSeries[1] := TrendChart.Series[1].Values;
  end;
  FWeekCaption := TrendCaption.Caption;
  SeedDirectory(FData);
  SeedManagement(FManagement);
  FNextUserID := FData[apUsers][High(FData[apUsers])].ID + 1;
  FGrantRoleIndex := -1;
  for Permission := Low(TAdminPermission) to High(TAdminPermission) do
    GrantsList.Items.Add(PermissionName(Permission));
  UsersDateFrom.Date := EncodeDate(2025, 11, 1);
  UsersDateTo.Date := EncodeDate(2025, 11, 30);
  RebuildDepartmentTree;
  BindDirectories;
  ApplyAppearance(TyDefaultController.Mode = 'dark');
  FitToWorkArea;
  FReady := True;
  RefreshDirectory(apUsers);
  RefreshDirectory(apRoles);
  ChangeRange(TrendRange);
  PageChanged(WorkspacePages);
end;

procedure TAdminMainForm.FormDestroy(Sender: TObject);
begin
  FReady := False;
  FWeekCategories.Free;
end;

procedure TAdminMainForm.ApplyAppearance(ADark: Boolean);
var
  Theme: TTyCustomStyleController;
  Index: Integer;
begin
  Theme := TyDefaultController;
  Theme.Mode := AppearanceModes[ADark];
  Index := AccentPicker.ItemIndex;
  if (Index >= 1) and (Index <= High(AccentColors[ADark])) then
  begin
    if not SameText(Theme.AccentOverride, AccentColors[ADark, Index]) then
      Theme.SetAccent(AccentColors[ADark, Index]);
  end
  else if Theme.AccentOverride <> '' then
    Theme.ResetAccent;

  if ADark then
  begin
    ThemeModeButton.GlyphName := 'sun';
    ThemeModeButton.Hint := rsSwitchLight;
  end
  else
  begin
    ThemeModeButton.GlyphName := 'moon';
    ThemeModeButton.Hint := rsSwitchDark;
  end;
  AccentPicker.Hint := rsAccentHint;

  BrandIcons.GlyphColor := Theme.Model.ResolveColorToken('--on-accent', TyRGB(255, 255, 255));
  NavIcons.GlyphColor := Theme.Model.ResolveColorToken('--admin-nav-icon', TyRGB(79, 112, 154));
  VisitsIcons.GlyphColor := Theme.Model.ResolveColorToken('--admin-blue-ink', TyRGB(36, 95, 199));
  ActiveIcons.GlyphColor := Theme.Model.ResolveColorToken('--admin-teal-ink', TyRGB(8, 120, 99));
  OrdersIcons.GlyphColor := Theme.Model.ResolveColorToken('--admin-violet-ink', TyRGB(112, 78, 185));
  RevenueIcons.GlyphColor := Theme.Model.ResolveColorToken('--admin-amber-ink', TyRGB(158, 95, 12));
  if Assigned(FNewRequest) then FNewRequest.ApplyAppearance;
  ApplyChromeTheme(Theme);
end;

procedure TAdminMainForm.ToggleAppearance(Sender: TObject);
begin
  ApplyAppearance(TyDefaultController.Mode <> 'dark');
end;

procedure TAdminMainForm.ChangeAccent(Sender: TObject);
begin
  if FReady then ApplyAppearance(TyDefaultController.Mode = 'dark');
end;

procedure TAdminMainForm.BindDirectories;
begin
  with FViews[apUsers] do
  begin
    SearchBox := UsersSearchBox;
    StatusFilter := UsersStatusFilter;
    SelectedCount := UsersSelectedCount;
    Feedback := UsersFeedback;
    ResultCount := UsersResultCount;
    DisableSelected := UsersDisableSelected;
    ClearSelected := UsersClearSelected;
    Grid := UsersGrid;
    Empty := UsersEmpty;
    Pager := UsersPager;
  end;
  with FViews[apRoles] do
  begin
    SearchBox := RolesSearchBox;
    StatusFilter := RolesStatusFilter;
    SelectedCount := RolesSelectedCount;
    Feedback := RolesFeedback;
    ResultCount := RolesResultCount;
    DisableSelected := RolesDisableSelected;
    ClearSelected := RolesClearSelected;
    Grid := RolesGrid;
    Empty := RolesEmpty;
    Pager := RolesPager;
  end;
end;

procedure TAdminMainForm.LocalizeLists;

  procedure TranslateItem(AItems: TStrings; const AOriginal, ATranslation: string);
  var
    Index: Integer;
  begin
    if AOriginal = ATranslation then Exit;
    Index := AItems.IndexOf(AOriginal);
    if Index >= 0 then AItems[Index] := ATranslation;
  end;

  procedure TranslateStatuses(AItems: TStrings);
  begin
    TranslateItem(AItems, 'All statuses', rsAllStatuses);
    TranslateItem(AItems, 'Enabled', StatusName(True));
    TranslateItem(AItems, 'Disabled', StatusName(False));
  end;

  procedure TranslateSeries(AChart: TTyChart; const AOriginal, ATranslation: string);
  var
    Index: Integer;
  begin
    for Index := 0 to AChart.Series.Count - 1 do
      if AChart.Series[Index].Name = AOriginal then
        AChart.Series[Index].Name := ATranslation;
  end;

  procedure TranslateColumn(AGrid: TTyStringGrid; AIndex: Integer;
    const AOriginal, ATranslation: string);
  begin
    if (AOriginal <> ATranslation) and (AIndex < AGrid.Header.Columns.Count) and
      (AGrid.Header.Columns[AIndex].Text = AOriginal) then
      AGrid.Header.Columns[AIndex].Text := ATranslation;
  end;

begin
  { Match the source values in plain-string lists and chart series so edits
    made in the designer survive at runtime. }
  TranslateItem(Breadcrumb.Items, 'Workspace', rsWorkspace);
  TranslateItem(TrendRange.Items, '7 days', rsSevenDays);
  TranslateItem(TrendRange.Items, '4 weeks', rsFourWeeks);
  TranslateItem(TrendChart.Categories, 'Mon', rsMon);
  TranslateItem(TrendChart.Categories, 'Tue', rsTue);
  TranslateItem(TrendChart.Categories, 'Wed', rsWed);
  TranslateItem(TrendChart.Categories, 'Thu', rsThu);
  TranslateItem(TrendChart.Categories, 'Fri', rsFri);
  TranslateItem(TrendChart.Categories, 'Sat', rsSat);
  TranslateItem(TrendChart.Categories, 'Sun', rsSun);
  TranslateSeries(TrendChart, 'Current period', rsTrendCurrent);
  TranslateSeries(TrendChart, 'Previous period', rsTrendPrevious);
  TranslateItem(TrafficChart.Categories, 'Direct', rsDirect);
  TranslateItem(TrafficChart.Categories, 'Organic', rsOrganic);
  TranslateItem(TrafficChart.Categories, 'Referrals', rsReferrals);
  TranslateItem(TrafficChart.Categories, 'Social', rsSocial);
  TranslateSeries(TrafficChart, 'Share of visits', rsTrafficShare);
  TranslateStatuses(UsersStatusFilter.Items);
  TranslateStatuses(RolesStatusFilter.Items);
  TranslateItem(RoleDetailMode.Items, 'Permissions', rsPermissionTab);
  TranslateItem(RoleDetailMode.Items, 'Accounts', rsAccountTab);
  TranslateItem(AccentPicker.Items, 'Default', rsAccentDefault);
  TranslateItem(AccentPicker.Items, 'Blue', rsAccentBlue);
  TranslateItem(AccentPicker.Items, 'Jade', rsAccentJade);
  TranslateItem(AccentPicker.Items, 'Violet', rsAccentViolet);
  TranslateItem(AccentPicker.Items, 'Amber', rsAccentAmber);

  { Older TyControls headers lack the ownership path the LCL uses when
    translating nested TCaption properties. Translate their source values. }
  TranslateColumn(UsersGrid, ColIdentity, 'User', rsUserColumn);
  TranslateColumn(UsersGrid, ColRoleOrScope, 'Role', rsRoleColumn);
  TranslateColumn(UsersGrid, ColActivity, 'Created', rsCreatedColumn);
  TranslateColumn(UsersGrid, ColStatus, 'Status', rsStatusColumn);
  TranslateColumn(UsersGrid, ColEdit, 'Actions', rsActionsColumn);
  TranslateColumn(RolesGrid, ColIdentity, 'Role', rsRoleColumn);
  TranslateColumn(RolesGrid, ColRoleOrScope, 'Scope', rsScopeColumn);
  TranslateColumn(RolesGrid, ColActivity, 'Members', rsMembersColumn);
  TranslateColumn(RolesGrid, ColStatus, 'Status', rsStatusColumn);
  TranslateColumn(RolesGrid, ColEdit, 'Actions', rsActionsColumn);
end;

procedure TAdminMainForm.FitToWorkArea;
var
  Margin, TargetWidth, TargetHeight: Integer;
begin
  Margin := (24 * Font.PixelsPerInch + 48) div 96;
  TargetWidth := Min(ClientWidth, Max(1, Screen.WorkAreaWidth - 2 * Margin));
  TargetHeight := Min(ClientHeight, Max(1, Screen.WorkAreaHeight - 2 * Margin));
  Constraints.MinWidth := Min(Constraints.MinWidth, TargetWidth);
  Constraints.MinHeight := Min(Constraints.MinHeight, TargetHeight);
  ClientWidth := TargetWidth;
  ClientHeight := TargetHeight;
end;

procedure TAdminMainForm.ChangeSidebarWidth(Sender: TObject);
var
  ShowLabels: Boolean;
  LogicalWidth: Integer;
begin
  if not FReady then Exit;
  ShowLabels := not Nav.Collapsed;
  if ShowLabels then
    LogicalWidth := FExpandedSidebarWidth
  else
    LogicalWidth := TyDefaultController.Metric('--listgroup-collapsed-width', Nav.CollapsedWidth);
  Sidebar.Width := (LogicalWidth * Font.PixelsPerInch + 48) div 96;
  BrandName.Visible := ShowLabels;
  SidebarNote.Visible := ShowLabels;
  SidebarStatus.Visible := ShowLabels;
end;

procedure TAdminMainForm.OpenPage(APage: TAdminPage);
begin
  MountPage(APage);
  FPages[APage].TabVisible := True;
  if WorkspacePages.ActivePage = FPages[APage] then
    PageChanged(WorkspacePages)
  else
    WorkspacePages.ActivePage := FPages[APage];
end;

procedure TAdminMainForm.MountPage(APage: TAdminPage);
var
  Frame: TAdminManagementFrame;
  Kind: TAdminOpsPage;
  Book: TAdminRequestBook;
begin
  if FMounted[APage] or (APage in [apOverview, apUsers, apRoles]) then Exit;
  if APage in [apNewRequest, apRequests] then
  begin
    { Both request pages share one book; it reads the live department and user lists. }
    Book := RequestBook(Self);
    Book.Bind(@FManagement[apDepartments], @FData[apUsers]);
    if APage = apNewRequest then
    begin
      FNewRequest := MountNewRequest(Self, Book, FPages[APage], Self);
      FNewRequest.OnOpenRequests := @OpenRequests;
    end
    else
      MountRequests(Self, Book, FPages[APage], Self).OnNewRequest := @OpenNewRequest;
  end
  else if APage = apAlerts then
    MountAlerts(Self, FPages[APage], Self)
  else if APage in [Low(TManagementPage)..High(TManagementPage)] then
  begin
    Frame := TAdminManagementFrame.Create(FPages[APage]);
    try
      Frame.Configure(TManagementPage(APage), FPages[APage].Caption,
        @FManagement[APage], @FManagement[apDepartments], @FManagement[apStorage]);
      Frame.OnChanged := @ManagementChanged;
      Frame.OnOpenStorage := @OpenStorageSettings;
      Frame.Parent := FPages[APage];
      FManagementFrames[APage] := Frame;
    except
      Frame.Free;
      raise;
    end;
  end
  else
  begin
    case APage of
      apOnlineUsers: Kind := opOnlineUsers;
      apScheduledJobs: Kind := opScheduledJobs;
      apCache: Kind := opCache;
      apServer: Kind := opServer;
      apCodegen: Kind := opCodegen;
      apApiDocs: Kind := opApiDocs;
      apFlows: Kind := opFlows;
      apPending: Kind := opPending;
      apCompleted: Kind := opCompleted;
    else
      Exit;
    end;
    MountAdminOperations(Self, FPages[APage], Kind);
  end;
  FMounted[APage] := True;
end;

procedure TAdminMainForm.OpenStorageSettings(Sender: TObject);
begin
  OpenPage(apStorage);
end;

procedure TAdminMainForm.HideStrayPopovers;
var
  FormIndex, Index: Integer;
  Page: TComponent;
  Popover: TTyPopover;
begin
  { A pop-over belongs to its page. One that waits for an answer stays up when the user
    clicks elsewhere on the page, but not once the page itself is gone. }
  for FormIndex := 0 to ComponentCount - 1 do
    if Components[FormIndex] is TCustomForm then
    begin
      Page := Components[FormIndex];
      for Index := 0 to Page.ComponentCount - 1 do
        if Page.Components[Index] is TTyPopover then
        begin
          Popover := TTyPopover(Page.Components[Index]);
          if Popover.Showing and (Popover.Target <> nil) and not Popover.Target.IsVisible then
            Popover.Hide;
        end;
    end;
end;

procedure TAdminMainForm.OpenNewRequest(Sender: TObject);
begin
  OpenPage(apNewRequest);
end;

procedure TAdminMainForm.OpenRequests(Sender: TObject);
begin
  OpenPage(apRequests);
end;

procedure TAdminMainForm.OpenAlerts(Sender: TObject);
begin
  OpenPage(apAlerts);
end;

procedure TAdminMainForm.ManagementChanged(Sender: TObject);
var
  I: Integer;
begin
  if Sender <> FManagementFrames[apDepartments] then Exit;
  for I := 0 to High(FData[apUsers]) do
    if ManagementIndex(FManagement[apDepartments], FData[apUsers][I].DepartmentID) < 0 then
      FData[apUsers][I].DepartmentID := 0;
  for I := 0 to High(FManagement[apPositions]) do
    if ManagementIndex(FManagement[apDepartments], FManagement[apPositions][I].ParentID) < 0 then
      FManagement[apPositions][I].ParentID := 0;
  RebuildDepartmentTree;
  RefreshDirectory(apUsers);
  if Assigned(FManagementFrames[apPositions]) then FManagementFrames[apPositions].Reload;
end;

procedure TAdminMainForm.Navigate(Sender: TObject; AGroup, AItem: Integer);
var
  PageTag: PtrInt;
begin
  if not FReady or FSyncNavigation then Exit;
  PageTag := Nav.Groups[AGroup].Items[AItem].Tag;
  if (PageTag >= Ord(Low(TAdminPage))) and (PageTag <= Ord(High(TAdminPage))) then
    OpenPage(TAdminPage(PageTag));
end;

procedure TAdminMainForm.PageChanged(Sender: TObject);
var
  Page, NavPage: TAdminPage;
  GroupIndex, ItemIndex, OpenCount, ActiveGroup, ActiveItem: Integer;
begin
  if not FReady or (WorkspacePages.ActivePage = nil) then Exit;
  HideStrayPopovers;
  OpenCount := 0;
  for Page := Low(TAdminPage) to High(TAdminPage) do
    if FPages[Page].TabVisible then Inc(OpenCount);
  WorkspacePages.TabsClosable := OpenCount > 1;

  Page := TAdminPage(WorkspacePages.ActivePage.Tag);
  { Seeing the alerts marks the notifications read, whichever way the page was opened. }
  if Page = apAlerts then BellBadge.Value := 0;
  NavPage := Page;
  if Page = apStorage then NavPage := apFiles;
  ActiveGroup := -1;
  ActiveItem := -1;
  for GroupIndex := 0 to Nav.Groups.Count - 1 do
    for ItemIndex := 0 to Nav.Groups[GroupIndex].Items.Count - 1 do
      if Nav.Groups[GroupIndex].Items[ItemIndex].Tag = Ord(NavPage) then
      begin
        ActiveGroup := GroupIndex;
        ActiveItem := ItemIndex;
      end;
  FSyncNavigation := True;
  try
    for GroupIndex := 0 to Nav.Groups.Count - 1 do
      Nav.Expanded[GroupIndex] := GroupIndex = ActiveGroup;
    Nav.SelectItem(ActiveGroup, ActiveItem);
  finally
    FSyncNavigation := False;
  end;

  Breadcrumb.Items.BeginUpdate;
  try
    Breadcrumb.Items.Clear;
    if FHomeCrumb <> '' then Breadcrumb.Items.Add(FHomeCrumb);
    if (Page <> apOverview) and (Nav.SelectedGroup >= 0) then
      Breadcrumb.Items.Add(Nav.Groups[Nav.SelectedGroup].Caption);
    if Page = apStorage then Breadcrumb.Items.Add(FPages[apFiles].Caption);
    Breadcrumb.Items.Add(WorkspacePages.ActivePage.Caption);
  finally
    Breadcrumb.Items.EndUpdate;
  end;
end;

procedure TAdminMainForm.ClosePage(Sender: TObject; AIndex: Integer; var AAllow: Boolean);
begin
  if (AIndex < 0) or (AIndex >= WorkspacePages.PageCount) then Exit;
  AAllow := False;
  if not WorkspacePages.TabsClosable then Exit;
  { Hide the tab and retain the directory's filters and selection for reopening. }
  WorkspacePages.Pages[AIndex].TabVisible := False;
  PageChanged(WorkspacePages);
end;

procedure TAdminMainForm.CrumbClicked(Sender: TObject; AIndex: Integer);
var
  Page: TAdminPage;
begin
  if AIndex = 0 then OpenPage(apOverview)
  else if (AIndex = 1) and (Nav.SelectedGroup >= 0) then
  begin
    Page := TAdminPage(Nav.Groups[Nav.SelectedGroup].Items[0].Tag);
    OpenPage(Page);
  end
  else if (AIndex = 2) and (WorkspacePages.ActivePage = FPages[apStorage]) then
  begin
    OpenPage(apFiles);
  end;
end;

procedure TAdminMainForm.SearchEntered(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if AKey <> VK_RETURN then Exit;
  AKey := 0;
  if Sender = QuickSearch then RunQuickSearch(Sender)
  else SearchDirectory(Sender);
end;

procedure TAdminMainForm.QuickSearchChanged(Sender: TObject);
begin
  if Assigned(QuickSearchButton) then QuickSearchButton.Enabled := Trim(QuickSearch.Text) <> '';
end;

procedure TAdminMainForm.RunQuickSearch(Sender: TObject);
var
  Query, SearchKey: string;
  Destination: TAdminPage;
  Page: TDirectoryPage;
  UserHits, RoleHits: Integer;
begin
  Query := Trim(QuickSearch.Text);
  if Query = '' then Exit;
  SearchKey := UTF8LowerCase(Query);
  for Destination := Low(TAdminPage) to High(TAdminPage) do
    if (SearchKey = UTF8LowerCase(EnglishPages[Destination])) or
      (SearchKey = UTF8LowerCase(FPages[Destination].Caption)) then
    begin
      OpenPage(Destination);
      QuickSearch.Clear;
      Exit;
    end;
  if (SearchKey = UTF8LowerCase(rsOverviewAlias)) or
    (SearchKey = UTF8LowerCase(FPages[apOverview].Caption)) then OpenPage(apOverview)
  else if (SearchKey = UTF8LowerCase(rsUsersAlias)) or
    (SearchKey = UTF8LowerCase(FPages[apUsers].Caption)) then OpenPage(apUsers)
  else if (SearchKey = UTF8LowerCase(rsRolesAlias)) or
    (SearchKey = UTF8LowerCase(FPages[apRoles].Caption)) then OpenPage(apRoles)
  else
  begin
    if WorkspacePages.ActivePage = FPages[apRoles] then Page := apRoles
    else Page := apUsers;
    UserHits := Length(FindEntries(FData, apUsers, Query, 0));
    RoleHits := Length(FindEntries(FData, apRoles, Query, 0));
    if (RoleHits > 0) and (UserHits = 0) then Page := apRoles;
    if (UserHits > 0) and (RoleHits = 0) then Page := apUsers;
    OpenPage(Page);
    if Page = apUsers then ResetUserFilters;
    FViews[Page].SearchBox.Text := Query;
    FViews[Page].StatusFilter.ItemIndex := 0;
    ApplyFilters(Page);
  end;
  QuickSearch.Text := '';
end;

procedure TAdminMainForm.ChecklistChanged(Sender: TObject);
var
  Index, Count, Completed: Integer;
  Task: TControl;
begin
  if (TaskListCard = nil) or (TaskListSummary = nil) then Exit;
  Count := 0;
  Completed := 0;
  for Index := 0 to TaskListCard.ControlCount - 1 do
  begin
    Task := TaskListCard.Controls[Index];
    if Task is TTyCheckBox then
    begin
      Inc(Count);
      if TTyCheckBox(Task).Checked then Inc(Completed);
    end;
  end;
  TaskListSummary.Caption := Format(rsChecklistCount, [Completed, Count]);
end;

procedure TAdminMainForm.ChangeRange(Sender: TObject);
begin
  if not FReady or (TrendChart.Series.Count < 2) then Exit;
  TrendChart.Categories.BeginUpdate;
  try
    if TrendRange.ItemIndex = 0 then
    begin
      TrendChart.Categories.Assign(FWeekCategories);
      TrendChart.Series[0].Values := FWeekSeries[0];
      TrendChart.Series[1].Values := FWeekSeries[1];
      TrendCaption.Caption := FWeekCaption;
    end
    else
    begin
      TrendChart.Categories.Clear;
      TrendChart.Categories.Add(rsNov3);
      TrendChart.Categories.Add(rsNov10);
      TrendChart.Categories.Add(rsNov17);
      TrendChart.Categories.Add(rsNov24);
      TrendChart.Series[0].Values := '67140,74620,73800,82416';
      TrendChart.Series[1].Values := '59810,63520,69840,71460';
      TrendCaption.Caption := rsTrendWeekly;
    end;
  finally
    TrendChart.Categories.EndUpdate;
  end;
end;

procedure TAdminMainForm.SearchDirectory(Sender: TObject);
begin
  ApplyFilters(TDirectoryPage(TControl(Sender).Tag));
end;

procedure TAdminMainForm.ResetDirectory(Sender: TObject);
var
  Page: TDirectoryPage;
begin
  Page := TDirectoryPage(TControl(Sender).Tag);
  if Page = apUsers then ResetUserFilters;
  FViews[Page].SearchBox.Text := '';
  FViews[Page].StatusFilter.ItemIndex := 0;
  ApplyFilters(Page);
end;

procedure TAdminMainForm.ApplyFilters(APage: TDirectoryPage);
var
  I: Integer;
  FromDate, ToDate: TDateTime;
begin
  if APage = apUsers then
  begin
    FromDate := 0;
    ToDate := 0;
    if UsersDateFrom.Checked then FromDate := UsersDateFrom.Date;
    if UsersDateTo.Checked then ToDate := UsersDateTo.Date;
    if (FromDate <> 0) and (ToDate <> 0) and (FromDate > ToDate) then
    begin
      UsersFeedback.Caption := rsBadDateRange;
      Exit;
    end;
    FUserFilters.Account := UTF8LowerCase(Trim(UsersAccountFilter.Text));
    FUserFilters.Phone := UTF8LowerCase(Trim(UsersPhoneFilter.Text));
    FUserFilters.FromDate := FromDate;
    FUserFilters.ToDate := ToDate;
  end;
  for I := 0 to High(FData[APage]) do FData[APage][I].Selected := False;
  FViews[APage].Feedback.Caption := '';
  FViews[APage].Keyword := Trim(FViews[APage].SearchBox.Text);
  FViews[APage].StatusIndex := FViews[APage].StatusFilter.ItemIndex;
  RefreshDirectory(APage, True);
end;

procedure TAdminMainForm.RefreshDirectory(APage: TDirectoryPage; AFirstPage: Boolean);
var
  View: ^TDirectoryView;
  Entry: TDirectoryEntry;
  I, Count: Integer;
begin
  View := @FViews[APage];
  View^.Matches := FindEntries(FData, APage, View^.Keyword, View^.StatusIndex);
  if APage = apUsers then
  begin
    Count := 0;
    for I in View^.Matches do
    begin
      Entry := FData[apUsers][I];
      if not SectionContains(FManagement[apDepartments], FUserFilters.DepartmentID,
        Entry.DepartmentID) then Continue;
      if (FUserFilters.Account <> '') and (Pos(FUserFilters.Account,
        UTF8LowerCase(Entry.Account + ' ' + IntToStr(Entry.ID))) = 0) then Continue;
      if (FUserFilters.Phone <> '') and (Pos(FUserFilters.Phone, UTF8LowerCase(Entry.Phone)) = 0) then Continue;
      if (FUserFilters.FromDate <> 0) and (Entry.CreatedOn < FUserFilters.FromDate) then Continue;
      if (FUserFilters.ToDate <> 0) and (Entry.CreatedOn > FUserFilters.ToDate) then Continue;
      View^.Matches[Count] := I;
      Inc(Count);
    end;
    SetLength(View^.Matches, Count);
  end;
  FRefreshing := True;
  try
    View^.Pager.PageCount := Max(1, (Length(View^.Matches) + RowsPerPage - 1) div RowsPerPage);
    if AFirstPage then View^.Pager.PageIndex := 0;
  finally
    FRefreshing := False;
  end;
  RenderDirectory(APage);
end;

function TAdminMainForm.EntryIndex(APage: TDirectoryPage; ARow: Integer): Integer;
var
  MatchIndex: Integer;
begin
  Result := -1;
  MatchIndex := FViews[APage].Pager.PageIndex * RowsPerPage + ARow;
  if (ARow >= 0) and (ARow < RowsPerPage) and
    (MatchIndex < Length(FViews[APage].Matches)) then
    Result := FViews[APage].Matches[MatchIndex];
end;

procedure TAdminMainForm.RenderDirectory(APage: TDirectoryPage);
var
  View: ^TDirectoryView;
  Row, Count, Start: Integer;
  Entry: TDirectoryEntry;
begin
  View := @FViews[APage];
  Start := View^.Pager.PageIndex * RowsPerPage;
  Count := Min(RowsPerPage, Max(0, Length(View^.Matches) - Start));
  View^.Grid.BeginUpdate;
  try
    View^.Grid.RowCount := Count;
    for Row := 0 to Count - 1 do
    begin
      Entry := FData[APage][EntryIndex(APage, Row)];
      if Entry.Selected then View^.Grid.Cells[ColSelect, Row] := '1'
      else View^.Grid.Cells[ColSelect, Row] := '';
      View^.Grid.Cells[ColIdentity, Row] := Entry.Name;
      if APage = apUsers then
      begin
        View^.Grid.Cells[ColRoleOrScope, Row] := RoleName(FData, Entry.RoleID);
        View^.Grid.Cells[ColActivity, Row] := FormatDateTime('yyyy-mm-dd', Entry.CreatedOn);
      end
      else
      begin
        View^.Grid.Cells[ColRoleOrScope, Row] := ScopeName(Entry.Scope);
        View^.Grid.Cells[ColActivity, Row] := Format(rsMemberCount, [RoleMembers(FData, Entry.ID)]);
      end;
      View^.Grid.Cells[ColStatus, Row] := StatusName(Entry.Active);
      View^.Grid.Cells[ColEdit, Row] := rsEdit;
      if Entry.Active then View^.Grid.Cells[ColToggle, Row] := rsDisable
      else View^.Grid.Cells[ColToggle, Row] := rsEnable;
    end;
  finally
    View^.Grid.EndUpdate;
  end;
  View^.Grid.Row := 0;
  View^.Grid.ClearSelection;
  View^.Grid.Visible := Count > 0;
  View^.Empty.Visible := Count = 0;
  View^.Pager.Visible := View^.Pager.PageCount > 1;
  if Count = 0 then View^.ResultCount.Caption := rsNoRecords
  else if Length(View^.Matches) = 1 then View^.ResultCount.Caption := rsOneRecord
  else View^.ResultCount.Caption := Format(rsRecordRange,
    [Length(View^.Matches), Start + 1, Start + Count]);
  UpdateSelection(APage);
  if APage = apRoles then ShowRoleGrants(EntryIndex(apRoles, View^.Grid.Row));
end;

procedure TAdminMainForm.PageDirectory(Sender: TObject);
begin
  if FReady and not FRefreshing then RenderDirectory(TDirectoryPage(TControl(Sender).Tag));
end;

procedure TAdminMainForm.DrawDirectoryCell(Sender: TObject; ACol, ARow: Integer;
  const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
var
  Page: TDirectoryPage;
  Index, TextLeft, Center, Pad, Size, TextX: Integer;
  Entry: TDirectoryEntry;
  Fill: TTyFill;
  Ink: TTyColor;
  Palette: TTyStyleModel;
  TextRect: TRect;
  Mark: string;
begin
  if not (ACol in [ColIdentity, ColStatus]) then Exit;
  Page := TDirectoryPage(TControl(Sender).Tag);
  Index := EntryIndex(Page, ARow);
  if Index < 0 then Exit;
  Entry := FData[Page][Index];
  Palette := TyDefaultController.Model;
  Pad := APainter.Scale(8);
  TextLeft := ARect.Left + Pad;
  Center := (ARect.Top + ARect.Bottom) div 2;
  Fill := Default(TTyFill);
  Fill.Kind := tfkSolid;

  if ACol = ColIdentity then
  begin
    TextX := TextLeft;
    if ARect.Right - ARect.Left >= APainter.Scale(207) then
    begin
      Size := APainter.Scale(26);
      case Entry.ID mod 3 of
        0:
          begin
            Fill.Color := Palette.ResolveColorToken('--admin-blue-tint', TyRGB(226, 239, 255));
            Ink := Palette.ResolveColorToken('--admin-blue-ink', TyRGB(34, 87, 176));
          end;
        1:
          begin
            Fill.Color := Palette.ResolveColorToken('--admin-teal-tint', TyRGB(223, 245, 239));
            Ink := Palette.ResolveColorToken('--admin-teal-ink', TyRGB(10, 112, 95));
          end;
      else
        begin
          Fill.Color := Palette.ResolveColorToken('--admin-violet-tint', TyRGB(239, 234, 251));
          Ink := Palette.ResolveColorToken('--admin-violet-ink', TyRGB(102, 74, 174));
        end;
      end;
      TextRect := Rect(TextLeft, Center - Size div 2, TextLeft + Size, Center + Size div 2);
      APainter.FillBackground(TextRect, Fill, 7);
      Mark := UTF8Copy(Entry.Name, 1, 1);
      APainter.DrawText(TextRect, Mark, '', TyFontSizeFromPx(13), 700,
        Ink, taCenter, tlCenter, True);
      TextX := TextLeft + Size + APainter.Scale(8);
    end;
    APainter.DrawText(Rect(TextX, ARect.Top + APainter.Scale(3), ARect.Right - Pad,
      Center + APainter.Scale(1)), Entry.Name, '', TyFontSizeFromPx(14), 600,
      Palette.ResolveColorToken('--on-surface', TyRGB(23, 45, 73)), taLeftJustify, tlCenter, True);
    APainter.DrawText(Rect(TextX, Center + APainter.Scale(1), ARect.Right - Pad,
      ARect.Bottom - APainter.Scale(3)), Entry.Detail, '', TyFontSizeFromPx(11), 400,
      Palette.ResolveColorToken('--muted', TyRGB(91, 110, 132)), taLeftJustify, tlCenter, True);
  end
  else
  begin
    if Entry.Active then
    begin
      Fill.Color := Palette.ResolveColorToken('--admin-status-enabled', TyRGB(226, 245, 236));
      Ink := Palette.ResolveColorToken('--success', TyRGB(15, 111, 83));
    end
    else
    begin
      Fill.Color := Palette.ResolveColorToken('--admin-status-disabled', TyRGB(240, 243, 247));
      Ink := Palette.ResolveColorToken('--muted', TyRGB(90, 105, 125));
    end;
    TextRect := Rect(TextLeft, Center - APainter.Scale(9), TextLeft + APainter.Scale(49),
      Center + APainter.Scale(9));
    APainter.FillBackground(TextRect, Fill, 4);
    APainter.DrawText(TextRect, StatusName(Entry.Active), '', TyFontSizeFromPx(11), 600,
      Ink, taCenter, tlCenter, True);
  end;
  AHandled := True;
end;

procedure TAdminMainForm.DenyGridEditing(Sender: TObject; ACol, ARow: Integer; var AAllow: Boolean);
begin
  { A checkbox uses OnCheckBoxChange. Keep cut, paste and fill from editing cells. }
  AAllow := False;
end;

procedure TAdminMainForm.UpdateSelection(APage: TDirectoryPage);
var
  Count, ActiveCount: Integer;
  Entry: TDirectoryEntry;
begin
  Count := 0;
  ActiveCount := 0;
  for Entry in FData[APage] do
    if Entry.Selected then
    begin
      Inc(Count);
      if Entry.Active then Inc(ActiveCount);
    end;
  FViews[APage].SelectedCount.Caption := Format(rsSelectedCount, [Count]);
  FViews[APage].ClearSelected.Enabled := Count > 0;
  FViews[APage].DisableSelected.Enabled := ActiveCount > 0;
  if APage = apUsers then UsersDeleteButton.Enabled := Count > 0;
end;

procedure TAdminMainForm.CheckDirectoryRow(Sender: TObject; ACol, ARow: Integer;
  AChecked: Boolean);
var
  Page: TDirectoryPage;
  Index: Integer;
begin
  if ACol <> ColSelect then Exit;
  Page := TDirectoryPage(TControl(Sender).Tag);
  Index := EntryIndex(Page, ARow);
  if Index < 0 then Exit;
  FData[Page][Index].Selected := AChecked;
  FViews[Page].Feedback.Caption := '';
  UpdateSelection(Page);
end;

procedure TAdminMainForm.ClearSelection(Sender: TObject);
var
  Page: TDirectoryPage;
  I: Integer;
begin
  Page := TDirectoryPage(TControl(Sender).Tag);
  for I := 0 to High(FData[Page]) do FData[Page][I].Selected := False;
  FViews[Page].Feedback.Caption := '';
  RenderDirectory(Page);
end;

procedure TAdminMainForm.DisableSelection(Sender: TObject);
var
  Page: TDirectoryPage;
  I, Count: Integer;
  Entry: TDirectoryEntry;
begin
  Page := TDirectoryPage(TControl(Sender).Tag);
  Count := 0;
  for Entry in FData[Page] do
    if Entry.Selected and Entry.Active then Inc(Count);
  if Count = 0 then Exit;
  if not ConfirmDisable(Format(rsConfirmBatchDisable, [Count])) then Exit;
  for I := 0 to High(FData[Page]) do
    if FData[Page][I].Selected then
    begin
      FData[Page][I].Active := False;
      FData[Page][I].Selected := False;
    end;
  FViews[Page].Feedback.Caption := Format(rsBatchDisabled, [Count]);
  RefreshDirectory(Page);
end;

procedure TAdminMainForm.DirectoryRowAction(Sender: TObject; ACol, ARow: Integer);
var
  Page: TDirectoryPage;
  Index: Integer;
  Entry: TDirectoryEntry;
begin
  Page := TDirectoryPage(TControl(Sender).Tag);
  Index := EntryIndex(Page, ARow);
  if Index < 0 then Exit;
  case ACol of
    ColEdit: EditEntry(Page, Index);
    ColToggle:
      begin
        Entry := FData[Page][Index];
        if Entry.Active and not ConfirmDisable(Format(rsConfirmDisable, [Entry.Name])) then Exit;
        FData[Page][Index].Active := not Entry.Active;
        FData[Page][Index].Selected := False;
        FViews[Page].Feedback.Caption := Format(rsStatusChanged, [StatusName(not Entry.Active), Entry.Name]);
        RefreshDirectory(Page);
      end;
  end;
end;

procedure TAdminMainForm.CreateEntry(Sender: TObject);
begin
  EditEntry(TDirectoryPage(TControl(Sender).Tag), -1);
end;

function TAdminMainForm.ConfirmDisable(const AMessage: string): Boolean;
begin
  Result := ConfirmAdminAction(Self, rsConfirmDeactivation, AMessage, rsDisable);
end;

function EmailIsValid(const AEmail: string): Boolean;
var
  AtIndex: Integer;
begin
  AtIndex := Pos('@', AEmail);
  Result := (AtIndex > 1) and (AtIndex < Length(AEmail)) and (Pos(' ', AEmail) = 0) and
    (Pos('@', Copy(AEmail, AtIndex + 1, MaxInt)) = 0);
end;

function AccountID(const AAccount, AEmail: string): string;
begin
  Result := Trim(AAccount);
  if Result = '' then Result := Copy(AEmail, 1, Pos('@', AEmail) - 1);
end;

procedure TAdminMainForm.EditEntry(APage: TDirectoryPage; AIndex: Integer);
var
  Entry: TDirectoryEntry;
  Dialog: TAdminEntryDialog;
  IsNew: Boolean;
  I: Integer;
  Department: TManagementEntry;
begin
  IsNew := AIndex < 0;
  Entry := Default(TDirectoryEntry);
  Entry.Active := True;
  if not IsNew then Entry := FData[APage][AIndex];

  Dialog := TAdminEntryDialog.Create(Self);
  FEntryDialog := Dialog;
  FEditingPage := APage;
  FEditingIndex := AIndex;
  try
    if APage = apUsers then
    begin
      if IsNew then Dialog.Caption := rsNewUser
      else Dialog.Caption := rsEditUser;
      Dialog.ClientHeight := Dialog.ClientHeight + Dialog.ExtraUserFields.Height;
      Dialog.EntryActive.Top := Dialog.EntryActive.Top + Dialog.ExtraUserFields.Height;
      Dialog.EntryError.Top := Dialog.EntryError.Top + Dialog.ExtraUserFields.Height;
      Dialog.ExtraUserFields.Visible := True;
      Dialog.AccountBox.Text := Entry.Account;
      Dialog.PhoneBox.Text := Entry.Phone;
      Dialog.DepartmentBox.Items.Add(rsUnassigned);
      Dialog.DepartmentBox.ItemIndex := 0;
      SetLength(FEntryDepartmentIDs, Length(FManagement[apDepartments]) + 1);
      FEntryDepartmentIDs[0] := 0;
      if IsNew then Entry.DepartmentID := FUserFilters.DepartmentID;
      for Department in FManagement[apDepartments] do
      begin
        I := Dialog.DepartmentBox.Items.Add(Department.Name);
        FEntryDepartmentIDs[I] := Department.ID;
        if Department.ID = Entry.DepartmentID then Dialog.DepartmentBox.ItemIndex := I;
      end;
    end
    else
    begin
      if IsNew then Dialog.Caption := rsNewRole
      else Dialog.Caption := rsEditRole;
      Dialog.NameLabel.Caption := rsRoleName;
      Dialog.NameBox.TextHint := rsRoleNameHint;
      Dialog.DetailLabel.Caption := rsRoleDescription;
      Dialog.DetailBox.TextHint := rsRoleDescriptionHint;
      Dialog.RoleOrScopeLabel.Caption := rsAccessScope;
      Dialog.EntryActive.Caption := rsEnableRole;
    end;
    Dialog.DialogTitleBar.Caption := Dialog.Caption;
    Dialog.ApplyChromeTheme(TyDefaultController);
    Dialog.SaveButton.OnClick := @ValidateEntry;

    Dialog.NameBox.Text := Entry.Name;
    Dialog.DetailBox.Text := Entry.Detail;
    Dialog.RoleOrScope.Items.Clear;
    if APage = apUsers then
    begin
      for I := 0 to High(FData[apRoles]) do
      begin
        Dialog.RoleOrScope.Items.Add(FData[apRoles][I].Name);
        if FData[apRoles][I].ID = Entry.RoleID then Dialog.RoleOrScope.ItemIndex := I;
      end;
      I := Dialog.RoleOrScope.Items.Add(rsUnassigned);
      if IsNew then Dialog.RoleOrScope.ItemIndex := Min(2, Max(0, I - 1))
      else if Entry.RoleID = 0 then Dialog.RoleOrScope.ItemIndex := I;
    end
    else
    begin
      for I := 0 to ScopeCount - 1 do Dialog.RoleOrScope.Items.Add(ScopeName(I));
      Dialog.RoleOrScope.ItemIndex := Entry.Scope;
    end;
    Dialog.EntryActive.Checked := Entry.Active;

    if Dialog.ShowModal <> mrOk then Exit;
    Entry.Name := Trim(Dialog.NameBox.Text);
    Entry.Detail := Trim(Dialog.DetailBox.Text);
    Entry.Active := Dialog.EntryActive.Checked;
    Entry.Selected := False;
    if APage = apUsers then
    begin
      if Dialog.RoleOrScope.ItemIndex < Length(FData[apRoles]) then
        Entry.RoleID := FData[apRoles][Dialog.RoleOrScope.ItemIndex].ID
      else
        Entry.RoleID := 0;
      Entry.Account := AccountID(Dialog.AccountBox.Text, Entry.Detail);
      Entry.Phone := Trim(Dialog.PhoneBox.Text);
      Entry.DepartmentID := FEntryDepartmentIDs[Max(0, Dialog.DepartmentBox.ItemIndex)];
      if IsNew then
      begin
        Entry.LastSeen := rsNeverSignedIn;
        Entry.CreatedOn := Date;
      end;
    end
    else Entry.Scope := Dialog.RoleOrScope.ItemIndex;
    if IsNew then
    begin
      AIndex := Length(FData[APage]);
      if APage = apUsers then
      begin
        Entry.ID := FNextUserID;
        Inc(FNextUserID);
      end
      else
        Entry.ID := FData[APage][AIndex - 1].ID + 1;
      SetLength(FData[APage], AIndex + 1);
    end;
    FData[APage][AIndex] := Entry;
  finally
    FEntryDialog := nil;
    Dialog.Free;
  end;

  if IsNew then
  begin
    if APage = apUsers then ResetUserFilters;
    FViews[APage].SearchBox.Text := '';
    FViews[APage].StatusFilter.ItemIndex := 0;
    ApplyFilters(APage);
    FViews[APage].Pager.PageIndex := FViews[APage].Pager.PageCount - 1;
    FViews[APage].Feedback.Caption := Format(rsCreated, [Entry.Name]);
  end
  else
  begin
    FViews[APage].Feedback.Caption := Format(rsSaved, [Entry.Name]);
    RefreshDirectory(APage);
  end;
  { The user table shows role names and the role table counts assigned users. }
  if APage = apUsers then RefreshDirectory(apRoles)
  else RefreshDirectory(apUsers);
end;

procedure TAdminMainForm.ValidateEntry(Sender: TObject);
var
  EntryName, Detail, MessageText, Account: string;
  I: Integer;
begin
  EntryName := Trim(FEntryDialog.NameBox.Text);
  Detail := Trim(FEntryDialog.DetailBox.Text);
  MessageText := '';
  if EntryName = '' then MessageText := rsNameRequired
  else if Detail = '' then
  begin
    if FEditingPage = apUsers then MessageText := rsEmailRequired
    else MessageText := rsRoleDescriptionRequired;
  end
  else if FEntryDialog.RoleOrScope.ItemIndex < 0 then MessageText := rsChooseRoleOrScope;
  if (MessageText = '') and (FEditingPage = apUsers) then
  begin
    if not EmailIsValid(Detail) then MessageText := rsInvalidEmail;
    Account := AccountID(FEntryDialog.AccountBox.Text, Detail);
    if (MessageText = '') and (Account = '') then MessageText := rsAccountRequired;
  end;
  if MessageText = '' then
    for I := 0 to High(FData[FEditingPage]) do
    begin
      if I = FEditingIndex then Continue;
      if (FEditingPage = apUsers) and
        (UTF8LowerCase(Detail) = UTF8LowerCase(FData[apUsers][I].Detail)) then
        MessageText := rsDuplicateEmail
      else if (FEditingPage = apUsers) and
        (UTF8LowerCase(Account) = UTF8LowerCase(FData[apUsers][I].Account)) then
        MessageText := rsDuplicateAccount;
      if (FEditingPage = apRoles) and
        (UTF8LowerCase(EntryName) = UTF8LowerCase(FData[apRoles][I].Name)) then
        MessageText := rsDuplicateRoleName;
    end;
  FEntryDialog.EntryError.Caption := MessageText;
  if MessageText <> '' then FEntryDialog.ModalResult := mrNone;
end;

procedure TAdminMainForm.RebuildDepartmentTree;
var
  WasSyncing: Boolean;
begin
  WasSyncing := FSyncDepartments;
  FSyncDepartments := True;
  try
    BuildSectionTree(UsersDepartmentTree, FManagement[apDepartments], rsAllDepartments,
      UsersDepartmentSearch.Text, FUserFilters.DepartmentID);
  finally
    FSyncDepartments := WasSyncing;
  end;
end;

procedure TAdminMainForm.FilterDepartments(Sender: TObject);
begin
  if not FReady or FSyncDepartments then Exit;
  RebuildDepartmentTree;
  RefreshDirectory(apUsers, True);
end;

procedure TAdminMainForm.SelectDepartment(Sender: TTyCustomTreeView; ANode: PTyTreeNode);
begin
  if not FReady or FSyncDepartments then Exit;
  FUserFilters.DepartmentID := TreeSectionID(UsersDepartmentTree, ANode);
  RefreshDirectory(apUsers, True);
end;

procedure TAdminMainForm.ExpandDepartmentTree(Sender: TObject);
begin
  UsersDepartmentTree.FullExpand;
end;

procedure TAdminMainForm.CollapseDepartmentTree(Sender: TObject);
begin
  UsersDepartmentTree.FullCollapse;
end;

procedure TAdminMainForm.ResetUserFilters;
begin
  FSyncDepartments := True;
  try
    UsersDepartmentSearch.Clear;
    UsersAccountFilter.Clear;
    UsersPhoneFilter.Clear;
    UsersDateFrom.Checked := False;
    UsersDateTo.Checked := False;
    FUserFilters := Default(TUserFilters);
    RebuildDepartmentTree;
  finally
    FSyncDepartments := False;
  end;
end;

procedure TAdminMainForm.RefreshUsers(Sender: TObject);
begin
  RefreshDirectory(apUsers);
  UsersFeedback.Caption := rsRefreshed;
end;

procedure TAdminMainForm.ShowRoleGrants(AIndex: Integer);
var
  Permission: TAdminPermission;
  Value: TAdminPermissions;
begin
  if FGrantRoleIndex <> AIndex then GrantsFeedback.Caption := '';
  FGrantRoleIndex := AIndex;
  Value := [];
  GrantsList.Enabled := AIndex >= 0;
  GrantAllButton.Enabled := AIndex >= 0;
  RevokeAllButton.Enabled := AIndex >= 0;
  if AIndex >= 0 then
  begin
    GrantRoleName.Caption := FData[apRoles][AIndex].Name;
    Value := FData[apRoles][AIndex].Permissions;
  end
  else
    GrantRoleName.Caption := rsNoRole;
  for Permission := Low(TAdminPermission) to High(TAdminPermission) do
    GrantsList.Checked[Ord(Permission)] := Permission in Value;
  ShowRoleMembers;
end;

procedure TAdminMainForm.SelectRole(Sender: TObject; ACol, ARow: Integer;
  var ACanSelect: Boolean);
begin
  if FReady and not FRefreshing then ShowRoleGrants(EntryIndex(apRoles, ARow));
end;

procedure TAdminMainForm.SaveRoleGrants(AValue: TAdminPermissions);
begin
  if FGrantRoleIndex < 0 then Exit;
  FData[apRoles][FGrantRoleIndex].Permissions := AValue;
  ShowRoleGrants(FGrantRoleIndex);
  GrantsFeedback.Caption := Format(rsGrantSummary, [GrantsList.CheckedCount]);
end;

procedure TAdminMainForm.ChangeRoleGrants(Sender: TObject);
var
  Permission: TAdminPermission;
  Value: TAdminPermissions;
begin
  Value := [];
  for Permission := Low(TAdminPermission) to High(TAdminPermission) do
    if GrantsList.Checked[Ord(Permission)] then Include(Value, Permission);
  SaveRoleGrants(Value);
end;

procedure TAdminMainForm.GrantAll(Sender: TObject);
begin
  SaveRoleGrants([Low(TAdminPermission)..High(TAdminPermission)]);
end;

procedure TAdminMainForm.RevokeAll(Sender: TObject);
begin
  SaveRoleGrants([]);
end;

procedure TAdminMainForm.ChangeRoleDetailMode(Sender: TObject);
var
  ShowMembers: Boolean;
begin
  if not Assigned(MembersList) then Exit;
  ShowMembers := RoleDetailMode.ItemIndex = 1;
  GrantsList.Visible := not ShowMembers;
  GrantAllButton.Visible := not ShowMembers;
  RevokeAllButton.Visible := not ShowMembers;
  MemberCandidates.Visible := ShowMembers;
  AssignMemberButton.Visible := ShowMembers;
  MembersList.Visible := ShowMembers;
  RevokeMemberButton.Visible := ShowMembers;
  GrantsFeedback.Caption := '';
  ShowRoleMembers;
end;

procedure TAdminMainForm.ShowRoleMembers;
var
  I, RoleID, Index: Integer;
begin
  if not Assigned(MembersList) then Exit;
  MembersList.Items.BeginUpdate;
  MemberCandidates.Items.BeginUpdate;
  try
    MembersList.Items.Clear;
    MemberCandidates.Items.Clear;
    MemberCandidates.Items.Add(rsChooseAccount);
    FMemberIndexes := nil;
    FCandidateIndexes := nil;
    if FGrantRoleIndex < 0 then Exit;
    RoleID := FData[apRoles][FGrantRoleIndex].ID;
    for I := 0 to High(FData[apUsers]) do
      if FData[apUsers][I].RoleID = RoleID then
      begin
        Index := MembersList.Items.Add(FData[apUsers][I].Name);
        SetLength(FMemberIndexes, Index + 1);
        FMemberIndexes[Index] := I;
      end
      else
      begin
        Index := MemberCandidates.Items.Add(FData[apUsers][I].Name) - 1;
        SetLength(FCandidateIndexes, Index + 1);
        FCandidateIndexes[Index] := I;
      end;
  finally
    MembersList.Items.EndUpdate;
    MemberCandidates.Items.EndUpdate;
    MemberCandidates.ItemIndex := 0;
    MembersList.ItemIndex := -1;
    ChangeMemberSelection(Self);
  end;
end;

procedure TAdminMainForm.ChangeMemberSelection(Sender: TObject);
begin
  if not Assigned(MembersList) or not Assigned(RevokeMemberButton) then Exit;
  MemberCandidates.Enabled := (FGrantRoleIndex >= 0) and (Length(FCandidateIndexes) > 0);
  AssignMemberButton.Enabled := MemberCandidates.ItemIndex > 0;
  RevokeMemberButton.Enabled := MembersList.ItemIndex >= 0;
end;

procedure TAdminMainForm.RefreshRoleMembership(AUser: Integer; AAssign: Boolean);
var
  RoleIndex, RoleRow: Integer;
begin
  RoleRow := RolesGrid.Row;
  RoleIndex := FGrantRoleIndex;
  if AAssign then FData[apUsers][AUser].RoleID := FData[apRoles][RoleIndex].ID
  else FData[apUsers][AUser].RoleID := 0;
  RefreshDirectory(apUsers);
  RefreshDirectory(apRoles);
  RolesGrid.Row := RoleRow;
  ShowRoleGrants(RoleIndex);
  if AAssign then GrantsFeedback.Caption := Format(rsMemberAssigned, [FData[apUsers][AUser].Name])
  else GrantsFeedback.Caption := Format(rsMemberRevoked, [FData[apUsers][AUser].Name]);
end;

procedure TAdminMainForm.AssignRoleMember(Sender: TObject);
var
  I: Integer;
begin
  I := MemberCandidates.ItemIndex - 1;
  if (FGrantRoleIndex >= 0) and (I >= 0) and (I < Length(FCandidateIndexes)) then
    RefreshRoleMembership(FCandidateIndexes[I], True);
end;

procedure TAdminMainForm.RevokeRoleMember(Sender: TObject);
var
  I: Integer;
begin
  I := MembersList.ItemIndex;
  if (FGrantRoleIndex >= 0) and (I >= 0) and (I < Length(FMemberIndexes)) then
    RefreshRoleMembership(FMemberIndexes[I], False);
end;

procedure TAdminMainForm.DeleteUsers(Sender: TObject);
var
  Entry: TDirectoryEntry;
  Count, Index, WriteAt: Integer;
begin
  Count := 0;
  for Entry in FData[apUsers] do
    if Entry.Selected then Inc(Count);
  if Count = 0 then Exit;
  if not ConfirmAdminAction(Self, rsDeleteTitle, Format(rsDeleteSelected, [Count]), rsDelete) then Exit;
  WriteAt := 0;
  for Index := 0 to High(FData[apUsers]) do
    if not FData[apUsers][Index].Selected then
    begin
      FData[apUsers][WriteAt] := FData[apUsers][Index];
      Inc(WriteAt);
    end;
  SetLength(FData[apUsers], WriteAt);
  RefreshDirectory(apUsers);
  RefreshDirectory(apRoles);
  UsersFeedback.Caption := Format(rsDeleted, [Count]);
end;

procedure TAdminMainForm.ExportUsers(Sender: TObject);
var
  Dialog: TTySaveDialog;
  Document: TCSVDocument;
  Index, Row, Count: Integer;
  Cell: string;
  Entry: TDirectoryEntry;
begin
  Dialog := TTySaveDialog.Create(Self);
  Document := TCSVDocument.Create;
  try
    Dialog.Title := rsExportUsers;
    Dialog.Filter := rsUserCSVFilter;
    Dialog.DefaultExt := 'csv';
    Dialog.FileName := 'users.csv';
    Dialog.Options := [ofOverwritePrompt, ofPathMustExist, ofNoChangeDir];
    if not Dialog.Execute then Exit;
    Document.AddRow;
    for Cell in UserCSVColumns do Document.AddCell(0, Cell);
    for Index in FViews[apUsers].Matches do
    begin
      Entry := FData[apUsers][Index];
      Row := Document.RowCount;
      Document.AddRow(Entry.Account);
      Document.AddCell(Row, Entry.Name);
      Document.AddCell(Row, Entry.Detail);
      Document.AddCell(Row, Entry.Phone);
      Document.AddCell(Row, IntToStr(Entry.DepartmentID));
      Document.AddCell(Row, IntToStr(Entry.RoleID));
      Document.AddCell(Row, BoolToStr(Entry.Active, True));
      Document.AddCell(Row, FormatDateTime('yyyy-mm-dd', Entry.CreatedOn));
    end;
    Count := Length(FViews[apUsers].Matches);
    try
      Document.SaveToFile(Dialog.FileName);
      UsersFeedback.Caption := Format(rsExportedUsers, [Count]);
    except
      UsersFeedback.Caption := rsExportFailed;
    end;
  finally
    Document.Free;
    Dialog.Free;
  end;
end;

procedure TAdminMainForm.ImportUsers(Sender: TObject);
var
  Dialog: TTyOpenDialog;
  Document: TCSVDocument;
  Queued: TDirectoryEntries;
  Entry: TDirectoryEntry;
  Col, Row, I, Count: Integer;
  ErrorText: string;

  function RoleExists(AID: Integer): Boolean;
  var
    Role: TDirectoryEntry;
  begin
    if AID = 0 then Exit(True);
    for Role in FData[apRoles] do
      if Role.ID = AID then Exit(True);
    Result := False;
  end;

  function Duplicate(const Records: TDirectoryEntries; const Candidate: TDirectoryEntry): Boolean;
  var
    RecordEntry: TDirectoryEntry;
  begin
    for RecordEntry in Records do
      if (UTF8LowerCase(RecordEntry.Detail) = UTF8LowerCase(Candidate.Detail)) or
        (UTF8LowerCase(RecordEntry.Account) = UTF8LowerCase(Candidate.Account)) then Exit(True);
    Result := False;
  end;

  function ReadRow(ARow: Integer; out Candidate: TDirectoryEntry): Boolean;
  var
    CreatedDate: string;
  begin
    Candidate := Default(TDirectoryEntry);
    Candidate.Account := Trim(Document.Cells[0, ARow]);
    Candidate.Name := Trim(Document.Cells[1, ARow]);
    Candidate.Detail := Trim(Document.Cells[2, ARow]);
    Candidate.Phone := Trim(Document.Cells[3, ARow]);
    Candidate.LastSeen := rsNeverSignedIn;
    CreatedDate := Trim(Document.Cells[7, ARow]);
    Result := (Document.ColCount[ARow] = Length(UserCSVColumns)) and
      (Candidate.Account <> '') and (Candidate.Name <> '') and EmailIsValid(Candidate.Detail) and
      TryStrToInt(Trim(Document.Cells[4, ARow]), Candidate.DepartmentID) and
      ((Candidate.DepartmentID = 0) or (ManagementIndex(FManagement[apDepartments],
        Candidate.DepartmentID) >= 0)) and
      TryStrToInt(Trim(Document.Cells[5, ARow]), Candidate.RoleID) and RoleExists(Candidate.RoleID) and
      TryStrToBool(Trim(Document.Cells[6, ARow]), Candidate.Active) and
      (Length(CreatedDate) = 10) and
      TryISO8601ToDate(CreatedDate + 'T00:00:00', Candidate.CreatedOn) and
      not Duplicate(FData[apUsers], Candidate) and not Duplicate(Queued, Candidate);
    Candidate.CreatedOn := Trunc(Candidate.CreatedOn);
  end;

begin
  Queued := nil;
  Dialog := TTyOpenDialog.Create(Self);
  Document := TCSVDocument.Create;
  try
    Dialog.Title := rsImportUsers;
    Dialog.Filter := rsUserCSVFilter;
    Dialog.Options := [ofFileMustExist, ofPathMustExist, ofNoChangeDir];
    if not Dialog.Execute then Exit;
    try
      Document.LoadFromFile(Dialog.FileName);
    except
      UsersFeedback.Caption := rsImportReadFailed;
      Exit;
    end;
    ErrorText := '';
    if Document.RowCount = 0 then ErrorText := rsInvalidImport
    else if Document.ColCount[0] <> Length(UserCSVColumns) then ErrorText := rsInvalidImport
    else
      for Col := Low(UserCSVColumns) to High(UserCSVColumns) do
        if Document.Cells[Col, 0] <> UserCSVColumns[Col] then ErrorText := rsInvalidImport;
    if (ErrorText = '') and (Document.RowCount < 2) then ErrorText := rsNoImportRows;
    if ErrorText = '' then
      for Row := 1 to Document.RowCount - 1 do
      begin
        if not ReadRow(Row, Entry) then
        begin
          ErrorText := Format(rsInvalidImportRow, [Row + 1]);
          Break;
        end;
        I := Length(Queued);
        SetLength(Queued, I + 1);
        Queued[I] := Entry;
      end;
    if ErrorText <> '' then
    begin
      UsersFeedback.Caption := ErrorText;
      Exit;
    end;
    Count := Length(FData[apUsers]);
    SetLength(FData[apUsers], Count + Length(Queued));
    for I := 0 to High(Queued) do
    begin
      Queued[I].ID := FNextUserID;
      Inc(FNextUserID);
      FData[apUsers][Count + I] := Queued[I];
    end;
    ResetUserFilters;
    UsersSearchBox.Clear;
    UsersStatusFilter.ItemIndex := 0;
    ApplyFilters(apUsers);
    UsersPager.PageIndex := UsersPager.PageCount - 1;
    RefreshDirectory(apRoles);
    UsersFeedback.Caption := Format(rsImportedUsers, [Length(Queued)]);
  finally
    Document.Free;
    Dialog.Free;
  end;
end;

procedure TAdminMainForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
