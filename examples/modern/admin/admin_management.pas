unit admin_management;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, Forms, Controls, LCLType, admin_data, admin_record_dialog,
  tyControls.Frame, tyControls.Panel, tyControls.Card, tyControls.TyLabel,
  tyControls.TreeView, tyControls.Edit, tyControls.ComboBox, tyControls.Button,
  tyControls.DateTimePicker, tyControls.Grid, tyControls.Pagination, tyControls.Empty,
  tyControls.Controller;

type
  TAdminManagementFrame = class(TTyFrame)
    PreviewTheme: TTyStyleController;
    Surface, Body: TTyPanel;
    PageTitle, PageDescription, TreeTitle, DateLabel, Feedback, ResultCount: TTyLabel;
    StorageButton, ExpandButton, CollapseButton, SearchButton, ResetButton,
      NewButton, EditButton, DeleteButton, StateButton, RefreshButton, ExportButton: TTyButton;
    Hierarchy, ListCard: TTyCard;
    TreeSearch, SearchBox: TTyEdit;
    RecordTree: TTyTreeView;
    StatusBox: TTyComboBox;
    DateBox: TTyDateTimePicker;
    RecordsGrid: TTyStringGrid;
    RecordsEmpty: TTyEmpty;
    Pager: TTyPagination;
    procedure ChangeTreeFilter(Sender: TObject);
    procedure ChangeSection(Sender: TTyCustomTreeView; ANode: PTyTreeNode);
    procedure ExpandTree(Sender: TObject);
    procedure CollapseTree(Sender: TObject);
    procedure RunSearch(Sender: TObject);
    procedure ResetSearch(Sender: TObject);
    procedure SearchKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure PageRecords(Sender: TObject);
    procedure SelectRecord(Sender: TObject; ACol, ARow: Integer; var ACanSelect: Boolean);
    procedure RowAction(Sender: TObject; ACol, ARow: Integer);
    procedure DenyGridEdit(Sender: TObject; ACol, ARow: Integer; var AAllow: Boolean);
    procedure AddRecord(Sender: TObject);
    procedure EditRecord(Sender: TObject);
    procedure DeleteRecord(Sender: TObject);
    procedure ChangeState(Sender: TObject);
    procedure RefreshRecords(Sender: TObject);
    procedure ExportRecords(Sender: TObject);
    procedure OpenStorage(Sender: TObject);
  private
    FPage: TManagementPage;
    FEntries, FTreeEntries, FStorage: PManagementEntries;
    FMatches: TRowIndexes;
    FStatus, FSection, FSelectedID: Integer;
    FNeedle, FTreeRoot: string;
    FDate: TDateTime;
    FUpdating: Boolean;
    FEditor: TAdminRecordDialog;
    FEditorID: Integer;
    FParentIDs: TRowIndexes;
    function ReadOnlyPage: Boolean;
    function NameOfDepartment(AID: Integer): string;
    function StateText(const Entry: TManagementEntry): string;
    function DisplayValue(const Entry: TManagementEntry; ACol: Integer): string;
    function EntryIndex(ARow: Integer): Integer;
    function ChosenIndex: Integer;
    procedure SetColumns(const AName, AKey, ADetail: string;
      const AExtra: string = ''; const AWhen: string = '');
    procedure UpdateActions(AIndex: Integer);
    procedure RebuildTree;
    procedure ApplyFilters(AFirstPage: Boolean);
    procedure RenderRecords;
    procedure EditItem(AIndex: Integer);
    procedure ValidateEdit(Sender: TObject);
    procedure UploadFile(AImagesOnly: Boolean);
    procedure NotifyChange;
  public
    OnChanged, OnOpenStorage: TNotifyEvent;
    function CanDelete(AID: Integer): Boolean;
    procedure Configure(APage: TManagementPage; const ATitle: string;
      AEntries, ADepartments, AStorage: PManagementEntries);
    procedure Reload;
    procedure AfterConstruction; override;
  end;

procedure BuildSectionTree(ATree: TTyTreeView; const AEntries: TManagementEntries;
  const ARoot, AFilter: string; var ASelected: Integer; ATypesOnly: Boolean = False);
function TreeSectionID(ATree: TTyTreeView; ANode: PTyTreeNode): Integer;

implementation

uses
  SysUtils, Math, Dialogs, LazUTF8, LazFileUtils, CSVDocument, admin_confirm_dialog,
  modern_design_theme, tyControls.Columns, tyControls.Dialogs.FileDialog;

{$R *.lfm}

const
  RowsPerPage = 9;
  ColName = 0;
  ColCode = 1;
  ColDetail = 2;
  ColExtra = 3;
  ColWhen = 4;
  ColState = 5;
  ColAction = 6;

resourcestring
  rsMenusHelp = 'Edit navigation labels, routes, hierarchy, and visibility.';
  rsDepartmentsHelp = 'Maintain the organization tree and department leads.';
  rsPositionsHelp = 'Find and manage positions by department, code, or status.';
  rsDictionariesHelp = 'Select a dictionary type to manage the values it contains.';
  rsSettingsHelp = 'Manage workspace parameters and review system-owned keys.';
  rsAnnouncementsHelp = 'Review drafts and publish workspace announcements.';
  rsOperationLogsHelp = 'Review operations by module, actor, IP, or outcome.';
  rsLoginLogsHelp = 'Review account sign-ins by account, IP, or outcome.';
  rsFilesHelp = 'Register local files, preview images, and review file metadata.';
  rsStorageHelp = 'Manage demo storage profiles and choose the default bucket.';
  rsClientsHelp = 'Manage application client keys and access scopes.';
  rsMenu = 'Menu';
  rsRoute = 'Route';
  rsIcon = 'Icon';
  rsDepartment = 'Department';
  rsDepartmentLead = 'Department lead';
  rsPosition = 'Position';
  rsCode = 'Code';
  rsDetails = 'Details';
  rsType = 'Type';
  rsValue = 'Value';
  rsDescription = 'Description';
  rsSetting = 'Setting';
  rsKey = 'Key';
  rsTitle = 'Title';
  rsPublisher = 'Publisher';
  rsSummary = 'Summary';
  rsUpdated = 'Updated';
  rsOperation = 'Operation';
  rsOperator = 'Operator';
  rsModule = 'Module';
  rsOperationType = 'Action type';
  rsTimestamp = 'Time';
  rsAccount = 'Account';
  rsIPAddress = 'IP address';
  rsClient = 'Client';
  rsMethod = 'Method';
  rsFileName = 'Display name';
  rsOriginalName = 'Original name';
  rsExtension = 'Extension';
  rsSize = 'Size';
  rsStorageName = 'Storage name';
  rsBucket = 'Bucket';
  rsProvider = 'Provider';
  rsClientKey = 'Client key';
  rsScopes = 'Access scopes';
  rsStatus = 'Status';
  rsActions = 'Actions';
  rsResult = 'Result';
  rsOwnership = 'Ownership';
  rsSearchNameCode = 'Name, code, or details';
  rsSearchLogs = 'Account, IP, or activity';
  rsSearchFiles = 'File name or extension';
  rsSearchNotice = 'Title or publisher';
  rsAllStatuses = 'All statuses';
  rsAllResults = 'All results';
  rsAllOwnership = 'All ownership';
  rsActive = 'Enabled';
  rsSucceeded = 'Succeeded';
  rsFailed = 'Failed';
  rsPublished = 'Published';
  rsDraft = 'Draft';
  rsAvailable = 'Available';
  rsArchived = 'Archived';
  rsDefault = 'Default';
  rsAlternate = 'Alternate';
  rsSystem = 'System';
  rsCustom = 'Custom';
  rsMenuTree = 'Menu tree';
  rsOrganization = 'Organization';
  rsDictionaryTypes = 'Dictionary types';
  rsAllMenus = 'All menus';
  rsAllDepartments = 'All departments';
  rsAllTypes = 'All types';
  rsRoot = 'Top level';
  rsUnassigned = 'Unassigned';
  rsParent = 'Parent';
  rsAddType = 'Add type';
  rsAddValue = 'Add value';
  rsEdit = 'Edit';
  rsEnable = 'Enable';
  rsDisable = 'Disable';
  rsPublish = 'Publish';
  rsUnpublish = 'Unpublish';
  rsShow = 'Show';
  rsHide = 'Hide';
  rsSetDefault = 'Set default';
  rsUpload = 'Upload';
  rsUploadImage = 'Upload image';
  rsPreview = 'Preview';
  rsEditRecord = 'Edit record';
  rsRecordDetails = 'Record details';
  rsClose = 'Close';
  rsRequired = 'Enter a name and a key.';
  rsParentRequired = 'Choose a parent or department.';
  rsDuplicateKey = 'That key already exists in this list.';
  rsDeleteTitle = 'Delete record';
  rsDeletePrompt = 'Delete "%s" from this local list?';
  rsDelete = 'Delete';
  rsDeleteChildren = 'Move or remove child records first.';
  rsProtected = 'This record is used by the workspace.';
  rsSaved = 'Saved "%s".';
  rsRemoved = 'Deleted "%s".';
  rsAdded = 'Added "%s".';
  rsRefreshed = 'List refreshed.';
  rsDefaultChanged = 'Default storage set to "%s".';
  rsStateSaved = 'Updated "%s".';
  rsNoRecords = 'No records';
  rsOneRecord = '1 record';
  rsRecords = '%d records, showing %d–%d';
  rsExportTitle = 'Export records';
  rsCSVFiles = 'CSV files|*.csv';
  rsExported = 'Exported %d records.';
  rsExportFailed = 'Could not save the CSV file.';
  rsImageFiles = 'Image files|*.png;*.jpg;*.jpeg;*.bmp;*.gif';
  rsAllFiles = 'All files|*.*';
  rsReadFailed = 'Could not open the selected file.';
  rsFileExists = 'That file is already registered.';
  rsNoBackingFile = 'This example record contains metadata only.';
  rsFilePath = 'Path';
  rsStorage = 'Storage';

function TreeSectionID(ATree: TTyTreeView; ANode: PTyTreeNode): Integer;
var
  I: Integer;
begin
  if ANode <> nil then
    for I := 0 to ATree.Items.Count - 1 do
      if ATree.Items[I].Node = ANode then Exit(PtrUInt(ATree.Items[I].Data));
  Result := 0;
end;

procedure BuildSectionTree(ATree: TTyTreeView; const AEntries: TManagementEntries;
  const ARoot, AFilter: string; var ASelected: Integer; ATypesOnly: Boolean);
var
  Root, SelectedItem: TTyTreeNodeItem;
  Filter: string;

  function Included(const Entry: TManagementEntry): Boolean;
  var
    Other: TManagementEntry;
  begin
    if Filter = '' then Exit(True);
    for Other in AEntries do
      if SectionContains(AEntries, Entry.ID, Other.ID) and
        (Pos(Filter, UTF8LowerCase(Other.Name + ' ' + Other.Code)) > 0) then Exit(True);
    Result := False;
  end;

  procedure AddChildren(AParent: TTyTreeNodeItem; AParentID: Integer);
  var
    Entry: TManagementEntry;
    Child: TTyTreeNodeItem;
  begin
    for Entry in AEntries do
      if (Entry.ParentID = AParentID) and Included(Entry) then
      begin
        Child := ATree.Items.AddChild(AParent, Entry.Name);
        Child.Data := Pointer(PtrUInt(Entry.ID));
        Child.Expanded := True;
        if Entry.ID = ASelected then SelectedItem := Child;
        if not ATypesOnly then AddChildren(Child, Entry.ID);
      end;
  end;

begin
  Filter := UTF8LowerCase(Trim(AFilter));
  ATree.Items.BeginUpdate;
  try
    ATree.Items.Clear;
    Root := ATree.Items.AddChild(nil, ARoot);
    Root.Expanded := True;
    SelectedItem := Root;
    AddChildren(Root, 0);
  finally
    ATree.Items.EndUpdate;
  end;
  ATree.FocusedNode := SelectedItem.Node;
  ASelected := PtrUInt(SelectedItem.Data);
end;

function TAdminManagementFrame.ReadOnlyPage: Boolean;
begin
  Result := FPage in [apOperationLogs, apLoginLogs];
end;

procedure TAdminManagementFrame.SetColumns(const AName, AKey, ADetail: string;
  const AExtra: string; const AWhen: string);
begin
  RecordsGrid.Header.Columns[ColName].Text := AName;
  RecordsGrid.Header.Columns[ColCode].Text := AKey;
  RecordsGrid.Header.Columns[ColDetail].Text := ADetail;
  RecordsGrid.Header.Columns[ColExtra].Text := AExtra;
  RecordsGrid.Header.Columns[ColWhen].Text := AWhen;
  if AExtra = '' then
    RecordsGrid.Header.Columns[ColExtra].Options := [];
  if AWhen = '' then
    RecordsGrid.Header.Columns[ColWhen].Options := [];
end;

procedure TAdminManagementFrame.Configure(APage: TManagementPage; const ATitle: string;
  AEntries, ADepartments, AStorage: PManagementEntries);
var
  AllLabel: string;
  Entry: TManagementEntry;
begin
  FPage := APage;
  FEntries := AEntries;
  FStorage := AStorage;
  PageTitle.Caption := ATitle;
  RecordsGrid.Header.Columns[ColState].Text := rsStatus;
  RecordsGrid.Header.Columns[ColAction].Text := rsActions;
  SearchBox.TextHint := rsSearchNameCode;
  AllLabel := rsAllStatuses;
  case FPage of
    apMenus:
      begin
        PageDescription.Caption := rsMenusHelp;
        SetColumns(rsMenu, rsRoute, rsIcon);
        TreeTitle.Caption := rsMenuTree;
        FTreeRoot := rsAllMenus;
        FTreeEntries := FEntries;
      end;
    apDepartments, apPositions:
      begin
        TreeTitle.Caption := rsOrganization;
        FTreeRoot := rsAllDepartments;
        FTreeEntries := ADepartments;
        if FPage = apDepartments then
        begin
          PageDescription.Caption := rsDepartmentsHelp;
          SetColumns(rsDepartment, rsCode, rsDepartmentLead);
        end
        else
        begin
          PageDescription.Caption := rsPositionsHelp;
          SetColumns(rsPosition, rsCode, rsDepartment);
        end;
      end;
    apDictionaries:
      begin
        PageDescription.Caption := rsDictionariesHelp;
        SetColumns(rsType, rsKey, rsDescription);
        TreeTitle.Caption := rsDictionaryTypes;
        FTreeRoot := rsAllTypes;
        FTreeEntries := FEntries;
      end;
    apSettings:
      begin
        PageDescription.Caption := rsSettingsHelp;
        SetColumns(rsSetting, rsKey, rsValue);
        RecordsGrid.Header.Columns[ColState].Text := rsOwnership;
        AllLabel := rsAllOwnership;
        StateButton.Visible := False;
      end;
    apAnnouncements:
      begin
        PageDescription.Caption := rsAnnouncementsHelp;
        SearchBox.TextHint := rsSearchNotice;
        SetColumns(rsTitle, rsPublisher, rsSummary, '', rsUpdated);
      end;
    apOperationLogs:
      begin
        PageDescription.Caption := rsOperationLogsHelp;
        SetColumns(rsOperation, rsOperator, rsModule, rsIPAddress, rsTimestamp);
      end;
    apLoginLogs:
      begin
        PageDescription.Caption := rsLoginLogsHelp;
        SetColumns(rsAccount, rsIPAddress, rsClient, rsMethod, rsTimestamp);
      end;
    apFiles:
      begin
        PageDescription.Caption := rsFilesHelp;
        SearchBox.TextHint := rsSearchFiles;
        SetColumns(rsFileName, rsOriginalName, rsExtension, rsSize, rsUpdated);
        StorageButton.Visible := True;
        NewButton.Caption := rsUpload;
        EditButton.Caption := rsPreview;
        StateButton.Caption := rsUploadImage;
      end;
    apStorage:
      begin
        PageDescription.Caption := rsStorageHelp;
        SetColumns(rsStorageName, rsBucket, rsProvider);
        StateButton.Caption := rsSetDefault;
      end;
    apClients:
      begin
        PageDescription.Caption := rsClientsHelp;
        SetColumns(rsClient, rsClientKey, rsScopes);
      end;
  end;
  if ReadOnlyPage then
  begin
    RecordsGrid.Header.Columns[ColState].Text := rsResult;
    SearchBox.TextHint := rsSearchLogs;
    EditButton.Caption := rsDetails;
    NewButton.Visible := False;
    StateButton.Visible := False;
    AllLabel := rsAllResults;
  end;
  Hierarchy.Visible := Assigned(FTreeEntries);
  DateBox.Visible := FPage in [apAnnouncements, apOperationLogs, apLoginLogs, apFiles];
  DateLabel.Visible := DateBox.Visible;
  DateBox.Date := EncodeDate(2025, 11, 29);
  Entry := Default(TManagementEntry);
  Entry.Active := True;
  Entry.Flagged := True;
  StatusBox.Items.Add(AllLabel);
  StatusBox.Items.Add(StateText(Entry));
  Entry.Active := False;
  Entry.Flagged := False;
  StatusBox.Items.Add(StateText(Entry));
  StatusBox.ItemIndex := 0;
  Reload;
end;

function TAdminManagementFrame.StateText(const Entry: TManagementEntry): string;
begin
  case FPage of
    apSettings: if Entry.Flagged then Result := rsSystem else Result := rsCustom;
    apAnnouncements: if Entry.Active then Result := rsPublished else Result := rsDraft;
    apOperationLogs, apLoginLogs: if Entry.Active then Result := rsSucceeded else Result := rsFailed;
    apFiles: if Entry.Active then Result := rsAvailable else Result := rsArchived;
    apStorage: if Entry.Flagged then Result := rsDefault else Result := rsAlternate;
  else
    Result := StatusName(Entry.Active);
  end;
end;

function TAdminManagementFrame.NameOfDepartment(AID: Integer): string;
var
  I: Integer;
begin
  I := ManagementIndex(FTreeEntries^, AID);
  if I < 0 then Result := rsUnassigned
  else Result := FTreeEntries^[I].Name;
end;

function TAdminManagementFrame.DisplayValue(const Entry: TManagementEntry; ACol: Integer): string;
begin
  Result := '';
  case ACol of
    ColName: Result := Entry.Name;
    ColCode: Result := Entry.Code;
    ColDetail:
      if FPage = apPositions then Result := NameOfDepartment(Entry.ParentID)
      else Result := Entry.Detail;
    ColExtra:
      if FPage = apOperationLogs then Result := Entry.Location
      else Result := Entry.Extra;
    ColWhen: if Entry.ChangedOn > 0 then Result := FormatDateTime('yyyy-mm-dd hh:nn', Entry.ChangedOn);
    ColState: Result := StateText(Entry);
    ColAction:
      if FPage = apFiles then Result := rsPreview
      else if ReadOnlyPage then Result := rsDetails
      else Result := rsEdit;
  end;
end;

function TAdminManagementFrame.EntryIndex(ARow: Integer): Integer;
var
  I: Integer;
begin
  I := Pager.PageIndex * RowsPerPage + ARow;
  if (ARow >= 0) and (ARow < RowsPerPage) and (I < Length(FMatches)) then
    Exit(FMatches[I]);
  Result := -1;
end;

function TAdminManagementFrame.ChosenIndex: Integer;
begin
  Result := EntryIndex(RecordsGrid.Row);
end;

procedure TAdminManagementFrame.UpdateActions(AIndex: Integer);
var
  Entry: TManagementEntry;
begin
  EditButton.Enabled := AIndex >= 0;
  DeleteButton.Enabled := AIndex >= 0;
  StateButton.Enabled := (FPage = apFiles) or (AIndex >= 0);
  ExportButton.Enabled := Length(FMatches) > 0;
  if FPage = apDictionaries then
  begin
    if FSection = 0 then NewButton.Caption := rsAddType
    else NewButton.Caption := rsAddValue;
  end;
  if AIndex < 0 then Exit;
  Entry := FEntries^[AIndex];
  if FPage in [apSettings, apStorage] then
    DeleteButton.Enabled := not Entry.Flagged;
  case FPage of
    apStorage: StateButton.Enabled := not Entry.Flagged;
    apAnnouncements:
      if Entry.Active then StateButton.Caption := rsUnpublish else StateButton.Caption := rsPublish;
    apMenus:
      if Entry.Active then StateButton.Caption := rsHide else StateButton.Caption := rsShow;
    apDepartments, apPositions, apDictionaries, apClients:
      if Entry.Active then StateButton.Caption := rsDisable else StateButton.Caption := rsEnable;
  end;
end;

procedure TAdminManagementFrame.ApplyFilters(AFirstPage: Boolean);
var
  Entry: TManagementEntry;
  I, Count, TargetPage: Integer;
  IsPositive: Boolean;
  SearchText: string;
begin
  if not Assigned(FEntries) then Exit;
  Count := 0;
  TargetPage := -1;
  SetLength(FMatches, Length(FEntries^));
  for I := 0 to High(FEntries^) do
  begin
    Entry := FEntries^[I];
    if FPage = apDictionaries then
    begin
      if Entry.ParentID <> FSection then Continue;
    end
    else if FSection <> 0 then
    begin
      if FPage = apPositions then
      begin
        if not SectionContains(FTreeEntries^, FSection, Entry.ParentID) then Continue;
      end
      else if not SectionContains(FTreeEntries^, FSection, Entry.ID) then Continue;
    end;
    if FPage in [apSettings, apStorage] then IsPositive := Entry.Flagged
    else IsPositive := Entry.Active;
    if ((FStatus = 1) and not IsPositive) or ((FStatus = 2) and IsPositive) then Continue;
    if (FDate <> 0) and (Trunc(Entry.ChangedOn) <> Trunc(FDate)) then Continue;
    SearchText := Entry.Name + #9 + Entry.Code + #9 + Entry.Detail + #9 + Entry.Extra +
      #9 + Entry.Location + #9 + DisplayValue(Entry, ColWhen);
    if (FNeedle <> '') and (Pos(FNeedle, UTF8LowerCase(SearchText)) = 0) then Continue;
    FMatches[Count] := I;
    if Entry.ID = FSelectedID then TargetPage := Count div RowsPerPage;
    Inc(Count);
  end;
  SetLength(FMatches, Count);
  FUpdating := True;
  try
    Pager.PageCount := Max(1, (Count + RowsPerPage - 1) div RowsPerPage);
    if AFirstPage then Pager.PageIndex := 0
    else if TargetPage >= 0 then Pager.PageIndex := TargetPage;
  finally
    FUpdating := False;
  end;
  RenderRecords;
end;

procedure TAdminManagementFrame.RenderRecords;
var
  First, Count, Row, Col, Index, SelectedRow: Integer;
begin
  First := Pager.PageIndex * RowsPerPage;
  Count := Min(RowsPerPage, Max(0, Length(FMatches) - First));
  SelectedRow := 0;
  FUpdating := True;
  try
    RecordsGrid.BeginUpdate;
    try
      RecordsGrid.RowCount := Count;
      for Row := 0 to Count - 1 do
      begin
        Index := EntryIndex(Row);
        if FEntries^[Index].ID = FSelectedID then SelectedRow := Row;
        for Col := ColName to ColAction do
          RecordsGrid.Cells[Col, Row] := DisplayValue(FEntries^[Index], Col);
      end;
    finally
      RecordsGrid.EndUpdate;
    end;
    RecordsGrid.Row := SelectedRow;
    RecordsGrid.Visible := Count > 0;
    RecordsEmpty.Visible := Count = 0;
    Pager.Visible := Pager.PageCount > 1;
  finally
    FUpdating := False;
  end;
  if Count = 0 then ResultCount.Caption := rsNoRecords
  else if Length(FMatches) = 1 then ResultCount.Caption := rsOneRecord
  else ResultCount.Caption := Format(rsRecords, [Length(FMatches), First + 1, First + Count]);
  UpdateActions(ChosenIndex);
end;

procedure TAdminManagementFrame.RebuildTree;
begin
  if not Assigned(FTreeEntries) then Exit;
  FUpdating := True;
  try
    BuildSectionTree(RecordTree, FTreeEntries^, FTreeRoot, TreeSearch.Text,
      FSection, FPage = apDictionaries);
  finally
    FUpdating := False;
  end;
  if FPage = apDictionaries then
    if FSection = 0 then RecordsGrid.Header.Columns[ColName].Text := rsType
    else RecordsGrid.Header.Columns[ColName].Text := rsValue;
end;

procedure TAdminManagementFrame.Reload;
begin
  RebuildTree;
  ApplyFilters(False);
end;

procedure TAdminManagementFrame.ChangeTreeFilter(Sender: TObject);
begin
  if not Assigned(FTreeEntries) then Exit;
  RebuildTree;
  ApplyFilters(True);
end;

procedure TAdminManagementFrame.ChangeSection(Sender: TTyCustomTreeView; ANode: PTyTreeNode);
begin
  if FUpdating or not Assigned(FEntries) then Exit;
  FSection := TreeSectionID(RecordTree, ANode);
  if FPage = apDictionaries then
    if FSection = 0 then RecordsGrid.Header.Columns[ColName].Text := rsType
    else RecordsGrid.Header.Columns[ColName].Text := rsValue;
  ApplyFilters(True);
end;

procedure TAdminManagementFrame.ExpandTree(Sender: TObject);
begin
  RecordTree.FullExpand;
end;

procedure TAdminManagementFrame.CollapseTree(Sender: TObject);
begin
  RecordTree.FullCollapse;
end;

procedure TAdminManagementFrame.RunSearch(Sender: TObject);
begin
  Feedback.Caption := '';
  FNeedle := UTF8LowerCase(Trim(SearchBox.Text));
  FStatus := StatusBox.ItemIndex;
  FDate := 0;
  if DateBox.Visible and DateBox.Checked then FDate := DateBox.Date;
  ApplyFilters(True);
end;

procedure TAdminManagementFrame.ResetSearch(Sender: TObject);
begin
  SearchBox.Clear;
  StatusBox.ItemIndex := 0;
  DateBox.Checked := False;
  RunSearch(Sender);
end;

procedure TAdminManagementFrame.SearchKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then Exit;
  Key := 0;
  RunSearch(Sender);
end;

procedure TAdminManagementFrame.PageRecords(Sender: TObject);
begin
  if not FUpdating then RenderRecords;
end;

procedure TAdminManagementFrame.SelectRecord(Sender: TObject; ACol, ARow: Integer;
  var ACanSelect: Boolean);
var
  Index: Integer;
begin
  if FUpdating then Exit;
  Index := EntryIndex(ARow);
  if Index >= 0 then FSelectedID := FEntries^[Index].ID;
  UpdateActions(Index);
end;

procedure TAdminManagementFrame.RowAction(Sender: TObject; ACol, ARow: Integer);
var
  Index: Integer;
begin
  Index := EntryIndex(ARow);
  if Index >= 0 then EditItem(Index);
end;

procedure TAdminManagementFrame.DenyGridEdit(Sender: TObject; ACol, ARow: Integer;
  var AAllow: Boolean);
begin
  AAllow := False;
end;

procedure TAdminManagementFrame.RefreshRecords(Sender: TObject);
begin
  RunSearch(Sender);
  Feedback.Caption := rsRefreshed;
end;

procedure TAdminManagementFrame.NotifyChange;
begin
  Reload;
  if Assigned(OnChanged) then OnChanged(Self);
end;

procedure TAdminManagementFrame.AddRecord(Sender: TObject);
begin
  if FPage = apFiles then UploadFile(False)
  else if not ReadOnlyPage then EditItem(-1);
end;

procedure TAdminManagementFrame.EditRecord(Sender: TObject);
var
  Index: Integer;
begin
  Index := ChosenIndex;
  if Index >= 0 then EditItem(Index);
end;

function TAdminManagementFrame.CanDelete(AID: Integer): Boolean;
var
  Entry: TManagementEntry;
begin
  Result := False;
  for Entry in FEntries^ do
    if ((FPage in [apMenus, apDepartments, apDictionaries]) and (Entry.ParentID = AID)) or
      ((FPage in [apSettings, apStorage]) and (Entry.ID = AID) and Entry.Flagged) then Exit;
  Result := True;
end;

procedure TAdminManagementFrame.DeleteRecord(Sender: TObject);
var
  Index: Integer;
  Entry: TManagementEntry;
begin
  Index := ChosenIndex;
  if Index < 0 then Exit;
  Entry := FEntries^[Index];
  if not CanDelete(Entry.ID) then
  begin
    if Entry.Flagged then Feedback.Caption := rsProtected
    else Feedback.Caption := rsDeleteChildren;
    Exit;
  end;
  if not ConfirmAdminAction(Self, rsDeleteTitle, Format(rsDeletePrompt, [Entry.Name]), rsDelete) then Exit;
  Delete(FEntries^, Index, 1);
  FSelectedID := 0;
  NotifyChange;
  Feedback.Caption := Format(rsRemoved, [Entry.Name]);
end;

procedure TAdminManagementFrame.ChangeState(Sender: TObject);
var
  Index, I: Integer;
begin
  if FPage = apFiles then
  begin
    UploadFile(True);
    Exit;
  end;
  Index := ChosenIndex;
  if Index < 0 then Exit;
  if FPage = apStorage then
  begin
    for I := 0 to High(FEntries^) do FEntries^[I].Flagged := I = Index;
    Feedback.Caption := Format(rsDefaultChanged, [FEntries^[Index].Name]);
  end
  else
  begin
    FEntries^[Index].Active := not FEntries^[Index].Active;
    Feedback.Caption := Format(rsStateSaved, [FEntries^[Index].Name]);
  end;
  NotifyChange;
end;

procedure TAdminManagementFrame.EditItem(AIndex: Integer);
var
  Entry, Candidate: TManagementEntry;
  ReadOnlyEntry, HasParentField: Boolean;
  I: Integer;
  Details: string;
begin
  Entry := Default(TManagementEntry);
  Entry.Active := True;
  Entry.ParentID := FSection;
  if AIndex >= 0 then Entry := FEntries^[AIndex];
  ReadOnlyEntry := ReadOnlyPage or (FPage = apFiles);
  FEditor := TAdminRecordDialog.Create(Self);
  FEditorID := Entry.ID;
  try
    if ReadOnlyEntry then FEditor.Caption := rsRecordDetails
    else if AIndex >= 0 then FEditor.Caption := rsEditRecord
    else FEditor.Caption := NewButton.Caption;
    FEditor.DialogTitleBar.Caption := FEditor.Caption;
    FEditor.ApplyChromeTheme(TyDefaultController);
    FEditor.NameLabel.Caption := RecordsGrid.Header.Columns[ColName].Text;
    FEditor.CodeLabel.Caption := RecordsGrid.Header.Columns[ColCode].Text;
    FEditor.DetailLabel.Caption := RecordsGrid.Header.Columns[ColDetail].Text;
    FEditor.NameBox.Text := Entry.Name;
    FEditor.CodeBox.Text := Entry.Code;
    FEditor.DetailBox.Text := Entry.Detail;
    FEditor.ActiveBox.Caption := rsActive;
    FEditor.ActiveBox.Checked := Entry.Active;
    FEditor.ActiveBox.Visible := not ReadOnlyEntry and not (FPage in [apSettings, apStorage, apAnnouncements]);

    HasParentField := (FPage in [apMenus, apDepartments, apPositions]) or
      ((FPage = apDictionaries) and (Entry.ParentID <> 0));
    FEditor.ParentLabel.Visible := HasParentField;
    FEditor.ParentBox.Visible := HasParentField;
    FParentIDs := nil;
    if HasParentField then
    begin
      if FPage = apPositions then FEditor.ParentLabel.Caption := rsDepartment
      else if FPage = apDictionaries then FEditor.ParentLabel.Caption := rsType
      else FEditor.ParentLabel.Caption := rsParent;
      if FPage <> apDictionaries then
      begin
        if FPage = apPositions then FEditor.ParentBox.Items.Add(rsUnassigned)
        else FEditor.ParentBox.Items.Add(rsRoot);
        SetLength(FParentIDs, 1);
        FParentIDs[0] := 0;
        FEditor.ParentBox.ItemIndex := 0;
      end;
      for Candidate in FTreeEntries^ do
      begin
        if (FPage = apDictionaries) and (Candidate.ParentID <> 0) then Continue;
        if (FPage in [apMenus, apDepartments]) and (Entry.ID <> 0) and
          SectionContains(FTreeEntries^, Entry.ID, Candidate.ID) then Continue;
        I := FEditor.ParentBox.Items.Add(Candidate.Name);
        SetLength(FParentIDs, I + 1);
        FParentIDs[I] := Candidate.ID;
        if Candidate.ID = Entry.ParentID then FEditor.ParentBox.ItemIndex := I;
      end;
    end;
    if FPage = apPositions then FEditor.DetailLabel.Caption := rsDescription;
    if ReadOnlyEntry then
    begin
      FEditor.NameBox.ReadOnly := True;
      FEditor.CodeBox.ReadOnly := True;
      FEditor.DetailBox.ReadOnly := True;
      FEditor.SaveButton.Visible := False;
      FEditor.CancelButton.Caption := rsClose;
      if FPage = apFiles then
      begin
        FEditor.DetailLabel.Caption := rsDetails;
        Details := rsExtension + ': ' + Entry.Detail + LineEnding +
          rsSize + ': ' + Entry.Extra + LineEnding +
          rsUpdated + ': ' + DisplayValue(Entry, ColWhen);
        if Entry.Location = '' then Details := Details + LineEnding + rsNoBackingFile
        else Details := Details + LineEnding + rsFilePath + ': ' + Entry.Location;
        I := ManagementIndex(FStorage^, Entry.ParentID);
        if I >= 0 then
          Details := Details + LineEnding + rsStorage + ': ' + FStorage^[I].Name;
        FEditor.DetailBox.Text := Details;
        if (Entry.Location <> '') and FileExistsUTF8(Entry.Location) and
          (Pos('|' + UpperCase(Entry.Detail) + '|', '|PNG|JPG|JPEG|BMP|GIF|') > 0) then
          try
            FEditor.PreviewImage.Picture.LoadFromFile(Entry.Location);
            FEditor.PreviewImage.Visible := True;
            FEditor.DetailBox.Visible := False;
          except
            FEditor.ErrorLabel.Caption := rsReadFailed;
          end;
      end
      else
      begin
        Details := Entry.Detail + LineEnding + rsOperationType + ': ' + Entry.Extra +
          LineEnding + rsTimestamp + ': ' + DisplayValue(Entry, ColWhen) +
          LineEnding + rsResult + ': ' + StateText(Entry);
        if Entry.Location <> '' then Details := Details + LineEnding + rsIPAddress + ': ' + Entry.Location;
        FEditor.DetailBox.Text := Details;
      end;
      FEditor.ShowModal;
      Exit;
    end;
    if (FPage = apSettings) and Entry.Flagged then
    begin
      FEditor.NameBox.ReadOnly := True;
      FEditor.CodeBox.ReadOnly := True;
    end;
    FEditor.SaveButton.OnClick := @ValidateEdit;
    if FEditor.ShowModal <> mrOk then Exit;
    Entry.Name := Trim(FEditor.NameBox.Text);
    Entry.Code := Trim(FEditor.CodeBox.Text);
    Entry.Detail := Trim(FEditor.DetailBox.Text);
    if HasParentField then Entry.ParentID := FParentIDs[FEditor.ParentBox.ItemIndex];
    if FEditor.ActiveBox.Visible then Entry.Active := FEditor.ActiveBox.Checked;
    if (FPage = apAnnouncements) and (AIndex < 0) then Entry.Active := False;
    Entry.ChangedOn := Now;
    if AIndex < 0 then
    begin
      Entry.ID := NextManagementID(FEntries^);
      AIndex := Length(FEntries^);
      SetLength(FEntries^, AIndex + 1);
      if (FPage = apStorage) and (AIndex = 0) then Entry.Flagged := True;
    end;
    FEntries^[AIndex] := Entry;
  finally
    FreeAndNil(FEditor);
  end;
  FSelectedID := Entry.ID;
  NotifyChange;
  Feedback.Caption := Format(rsSaved, [Entry.Name]);
end;

procedure TAdminManagementFrame.ValidateEdit(Sender: TObject);
var
  Entry: TManagementEntry;
  Code, ErrorText: string;
  ParentID: Integer;
begin
  ErrorText := '';
  ParentID := 0;
  Code := UTF8LowerCase(Trim(FEditor.CodeBox.Text));
  if (Trim(FEditor.NameBox.Text) = '') or (Code = '') then ErrorText := rsRequired;
  if FEditor.ParentBox.Visible then
  begin
    if FEditor.ParentBox.ItemIndex < 0 then ErrorText := rsParentRequired
    else ParentID := FParentIDs[FEditor.ParentBox.ItemIndex];
  end;
  if not (FPage in [apAnnouncements]) then
    for Entry in FEntries^ do
      if (Entry.ID <> FEditorID) and (UTF8LowerCase(Entry.Code) = Code) and
        ((FPage <> apDictionaries) or (Entry.ParentID = ParentID)) then
      begin
        ErrorText := rsDuplicateKey;
        Break;
      end;
  FEditor.ErrorLabel.Caption := ErrorText;
  if ErrorText <> '' then FEditor.ModalResult := mrNone;
end;

procedure TAdminManagementFrame.UploadFile(AImagesOnly: Boolean);
var
  Dialog: TTyOpenDialog;
  Stream: TFileStream;
  Entry, Existing: TManagementEntry;
  Index: Integer;
begin
  Dialog := TTyOpenDialog.Create(Self);
  try
    Dialog.Options := [ofFileMustExist, ofPathMustExist, ofNoChangeDir];
    if AImagesOnly then
    begin
      Dialog.Title := rsUploadImage;
      Dialog.Filter := rsImageFiles;
    end
    else
    begin
      Dialog.Title := rsUpload;
      Dialog.Filter := rsAllFiles;
    end;
    if not Dialog.Execute then Exit;
    for Existing in FEntries^ do
      if Existing.Location = Dialog.FileName then
      begin
        Feedback.Caption := rsFileExists;
        Exit;
      end;
    Entry := Default(TManagementEntry);
    try
      Stream := TFileStream.Create(Dialog.FileName, fmOpenRead or fmShareDenyNone);
      try
        Entry.Extra := FormatFloat('0.#', Stream.Size / 1024) + ' KB';
      finally
        Stream.Free;
      end;
    except
      Feedback.Caption := rsReadFailed;
      Exit;
    end;
    Entry.Location := Dialog.FileName;
    Entry.Code := ExtractFileName(Dialog.FileName);
    Entry.Name := ChangeFileExt(Entry.Code, '');
    Entry.Detail := UpperCase(Copy(ExtractFileExt(Entry.Code), 2, MaxInt));
    Entry.ID := NextManagementID(FEntries^);
    Entry.ChangedOn := Now;
    Entry.Active := True;
    for Existing in FStorage^ do
      if Existing.Flagged then Entry.ParentID := Existing.ID;
    Index := Length(FEntries^);
    SetLength(FEntries^, Index + 1);
    FEntries^[Index] := Entry;
    FSelectedID := Entry.ID;
    NotifyChange;
    Feedback.Caption := Format(rsAdded, [Entry.Name]);
  finally
    Dialog.Free;
  end;
end;

procedure TAdminManagementFrame.ExportRecords(Sender: TObject);
var
  Dialog: TTySaveDialog;
  Document: TCSVDocument;
  Col, Index, Row: Integer;
begin
  if Length(FMatches) = 0 then Exit;
  Dialog := TTySaveDialog.Create(Self);
  Document := TCSVDocument.Create;
  try
    Dialog.Title := rsExportTitle;
    Dialog.DefaultExt := 'csv';
    Dialog.Filter := rsCSVFiles;
    Dialog.FileName := 'records.csv';
    Dialog.Options := [ofOverwritePrompt, ofPathMustExist, ofNoChangeDir];
    if not Dialog.Execute then Exit;
    Document.AddRow;
    for Col := ColName to ColState do
      if coVisible in RecordsGrid.Header.Columns[Col].Options then
        Document.AddCell(0, RecordsGrid.Header.Columns[Col].Text);
    for Index in FMatches do
    begin
      Row := Document.RowCount;
      Document.AddRow;
      for Col := ColName to ColState do
        if coVisible in RecordsGrid.Header.Columns[Col].Options then
          Document.AddCell(Row, DisplayValue(FEntries^[Index], Col));
    end;
    try
      Document.SaveToFile(Dialog.FileName);
      Feedback.Caption := Format(rsExported, [Length(FMatches)]);
    except
      Feedback.Caption := rsExportFailed;
    end;
  finally
    Document.Free;
    Dialog.Free;
  end;
end;

procedure TAdminManagementFrame.OpenStorage(Sender: TObject);
begin
  if Assigned(OnOpenStorage) then OnOpenStorage(Self);
end;

procedure TAdminManagementFrame.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
