unit umain;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, ExtCtrls, Dialogs, LCLType, DB,
  BufDataset, LazUTF8, LConvEncoding,
  tyControls.Controller, tyControls.Form, tyControls.BuiltinThemes,
  tyControls.Button, tyControls.TyLabel, tyControls.ComboBox, tyControls.ToggleSwitch,
  tyControls.CheckBox, tyControls.Edit, tyControls.EditButton, tyControls.SearchBox,
  tyControls.HotKey, tyControls.NumericEdit, tyControls.PageControl, tyControls.TabSheet,
  tyControls.GroupBox, tyControls.Panel, tyControls.FlowPanel, tyControls.StackPanel,
  tyControls.RelativePanel, tyControls.GridPanel, tyControls.SplitView,
  tyControls.NavigationView, tyControls.Icons.Lucide, tyControls.ControlList,
  tyControls.PageScroller, tyControls.ToolBar, tyControls.ListBox, tyControls.Memo,
  tyControls.DB.Navigator, tyControls.DB.Edits, tyControls.DB.CtrlGrid,
  tyControls.DB.RichEdit, tyControls.Dialogs.TextFile, tyControls.Dialogs.TaskDialog,
  tyControls.ShellChangeNotifier;

type
  TMainForm = class(TTyForm)
    FormBar: TTyTitleBar;
    DarkSwitch: TTyToggleSwitch;
    ThemeBox: TTyComboBox;
    Pages: TTyPageControl;
    LayoutPage: TTyTabSheet;
    FlowGroup: TTyGroupBox;
    FlowDirection: TTyButton;
    AutoWrap: TTyCheckBox;
    Flow: TTyFlowPanel;
    FlowInbox: TTyButton;
    FlowReview: TTyButton;
    FlowExport: TTyButton;
    FlowSort: TTyButton;
    FlowShare: TTyButton;
    FlowArchive: TTyButton;
    FlowSettings: TTyButton;
    StackGroup: TTyGroupBox;
    Stack: TTyStackPanel;
    StackHint: TTyLabel;
    StackField: TTyEdit;
    StackOption: TTyCheckBox;
    StackAlign: TTyButton;
    RelativeGroup: TTyGroupBox;
    Relative: TTyRelativePanel;
    RelativeField: TTyEdit;
    RelativeHint: TTyLabel;
    RelativeButton: TTyButton;
    GridGroup: TTyGroupBox;
    Grid: TTyGridPanel;
    GridHeading: TTyGridCell;
    GridHeadingText: TTyLabel;
    GridCell0: TTyGridCell;
    GridText0: TTyLabel;
    GridCell1: TTyGridCell;
    GridText1: TTyLabel;
    GridCell2: TTyGridCell;
    GridText2: TTyLabel;
    LayoutResult: TTyLabel;
    NavigationPage: TTyTabSheet;
    NavToggle: TTyButton;
    NavOverlay: TTyCheckBox;
    NavNarrow: TTyCheckBox;
    NavStage: TTyPanel;
    NavOverview: TTyPanel;
    NavOverviewTitle: TTyLabel;
    NavOverviewText: TTyLabel;
    NavActivity: TTyPanel;
    NavActivityTitle: TTyLabel;
    NavActivityText: TTyLabel;
    NavNotes: TTyPanel;
    NavNotesTitle: TTyLabel;
    NavNotesText: TTyLabel;
    Split: TTySplitView;
    Navigation: TTyNavigationView;
    ListsPage: TTyTabSheet;
    ListHint: TTyLabel;
    JumpButton: TTyButton;
    WorkList: TTyControlList;
    RowTitle: TTyLabel;
    RowDetail: TTyLabel;
    RowPin: TTyControlListButton;
    ListResult: TTyLabel;
    ScrollerHint: TTyLabel;
    Scroller: TTyPageScroller;
    ScrollerToolbar: TTyToolBar;
    ScrollTool0: TTyToolButton;
    ScrollTool1: TTyToolButton;
    ScrollTool2: TTyToolButton;
    ScrollTool3: TTyToolButton;
    ScrollTool4: TTyToolButton;
    ScrollTool5: TTyToolButton;
    ScrollTool6: TTyToolButton;
    ScrollTool7: TTyToolButton;
    ScrollTool8: TTyToolButton;
    ScrollTool9: TTyToolButton;
    ScrollTool10: TTyToolButton;
    ScrollTool11: TTyToolButton;
    EditingPage: TTyTabSheet;
    SearchGroup: TTyGroupBox;
    FindBox: TTySearchBox;
    SearchResults: TTyListBox;
    SearchResult: TTyLabel;
    HotKeyGroup: TTyGroupBox;
    HotKey: TTyHotKey;
    HotKeyResult: TTyLabel;
    EditButtonGroup: TTyGroupBox;
    TwoButtons: TTyEditButton;
    EditResult: TTyLabel;
    NumberGroup: TTyGroupBox;
    NumberEdit: TTyNumericEdit;
    NumberExample: TTyButton;
    NumberHint: TTyLabel;
    NumberRange: TTyLabel;
    NumberResult: TTyLabel;
    DataPage: TTyTabSheet;
    DataHint: TTyLabel;
    DataNav: TTyDBNavigator;
    CardsGroup: TTyGroupBox;
    RecordsGrid: TTyDBCtrlGrid;
    RecordName: TTyDBEdit;
    RecordRole: TTyDBText;
    NoteGroup: TTyGroupBox;
    RecordNote: TTyDBRichEdit;
    DialogsPage: TTyTabSheet;
    TaskButton: TTyButton;
    TaskResult: TTyLabel;
    OpenTextButton: TTyButton;
    SaveTextButton: TTyButton;
    TextMemo: TTyMemo;
    TextResult: TTyLabel;
    ShellPage: TTyTabSheet;
    WatchHint: TTyLabel;
    WatchStart: TTyButton;
    WatchCreate: TTyButton;
    WatchRename: TTyButton;
    WatchRemove: TTyButton;
    WatchStatus: TTyLabel;
    WatchLog: TTyMemo;
    ContactSource: TDataSource;
    NavIcons: TTyLucideImageList;
    TaskDialog: TTyTaskDialog;
    TextOpen: TTyOpenTextFileDialog;
    TextSave: TTySaveTextFileDialog;
    Watch: TTyShellChangeNotifier;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure ThemeBoxChange(Sender: TObject);
    procedure DarkSwitchChange(Sender: TObject);
    procedure FlowDirectionClick(Sender: TObject);
    procedure AutoWrapChange(Sender: TObject);
    procedure StackAlignClick(Sender: TObject);
    procedure LayoutExampleClick(Sender: TObject);
    procedure NavToggleClick(Sender: TObject);
    procedure NavOverlayChange(Sender: TObject);
    procedure NavNarrowChange(Sender: TObject);
    procedure WorkListBeforeDrawItem(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure WorkListChange(Sender: TObject);
    procedure RowPinClick(Sender: TObject);
    procedure JumpButtonClick(Sender: TObject);
    procedure ScrollerActionClick(Sender: TObject);
    procedure FindBoxInvokeSearch(Sender: TObject);
    procedure HotKeyChange(Sender: TObject);
    procedure UseLabelClick(Sender: TObject);
    procedure ClearLabelClick(Sender: TObject);
    procedure NumberExampleClick(Sender: TObject);
    procedure NumberEditingDone(Sender: TObject);
    procedure NumberInvalidExpression(Sender: TObject);
    procedure TaskButtonClick(Sender: TObject);
    procedure OpenTextButtonClick(Sender: TObject);
    procedure SaveTextButtonClick(Sender: TObject);
    procedure WatchStartClick(Sender: TObject);
    procedure WatchCreateClick(Sender: TObject);
    procedure WatchRenameClick(Sender: TObject);
    procedure WatchRemoveClick(Sender: TObject);
    procedure WatchChange(Sender: TObject; const AChanges: TTyShellChanges);
  private
    FPinned: array of Boolean;
    FTitles: TStringArray;
    FContacts: TBufDataset;
    FWatchDir: string;
    FInvalidNumber: Boolean;
    FRememberedFormat: Integer;
    procedure LoadData;
    procedure ConfigureTaskDialog;
    function SamplePath(const AName: string): string;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

resourcestring
  rsLayoutPicked = 'Selected: %s';
  rsWorkItem = 'Work item %d';
  rsReady = 'Ready for review';
  rsPinned = 'Flagged';
  rsPin = 'Flag';
  rsUnpin = 'Unflag';
  rsSelectedRow = 'Selected row %d';
  rsDesignNotes = 'Design notes';
  rsReleasePlan = 'Release plan';
  rsSupportRequests = 'Support requests';
  rsMeetingAgenda = 'Meeting agenda';
  rsResults = '%d matching titles';
  rsShortcut = 'Captured shortcut: %s';
  rsNoShortcut = 'Shortcut cleared.';
  rsLabelUsed = 'Label: %s';
  rsLabelCleared = 'Label cleared.';
  rsNumericResult = 'Value: %s';
  rsBadExpression = 'Invalid expression. The last value was kept.';
  rsDesigner = 'Designer';
  rsReviewer = 'Reviewer';
  rsEngineer = 'Engineer';
  rsCoordinator = 'Coordinator';
  rsDemoNote = 'Select text and edit this note. It follows the selected contact record.';
  rsTaskCaption = 'Review options';
  rsTaskTitle = 'How should this example finish?';
  rsTaskBody = 'Choose an output format, then select an action.';
  rsTaskDetails = 'This demonstration changes no files. The choice is shown on the previous page.';
  rsTaskVerify = 'Remember this choice';
  rsTaskUse = 'Use selection';
  rsTaskUseHint = 'Return to the example and report the result.';
  rsTaskSkip = 'Skip for now';
  rsTaskSkipHint = 'Return without using the current choice.';
  rsTaskPlain = 'Plain text';
  rsTaskFormatted = 'Formatted text';
  rsTaskChosen = 'Selected format: %s';
  rsTaskRemembered = 'Selected format: %s (remembered)';
  rsTaskCancelled = 'No selection was applied.';
  rsTextSample = 'Edit this text, then save it with a chosen encoding. You can open the result to compare.';
  rsTextOpen = 'Opened %s (%s)';
  rsTextSave = 'Saved %s (%s)';
  rsTextError = 'Could not read or write the text: %s';
  rsWatching = 'Watching: %s';
  rsWatchUnsupported = 'Could not watch the temporary folder.';
  rsWatchDirError = 'Could not create the temporary folder.';
  rsSamplePresent = 'Remove the existing sample before creating another one.';
  rsWatchCreateError = 'Could not create the sample: %s';
  rsWatchRenameError = 'Create the sample first, or remove the renamed sample.';
  rsWatchRemoveError = 'There is no sample to remove.';
  rsAdded = 'Added %s';
  rsRemoved = 'Removed %s';
  rsUpdated = 'Updated %s';
  rsRenamed = 'Renamed %s to %s';
  rsFolderChanged = 'The watched folder changed.';

const
  SampleName = 'sample.txt';
  RenamedSampleName = 'renamed.txt';

procedure TMainForm.FormCreate(Sender: TObject);
var
  theme: string;
begin
  TyRegisterBuiltinThemes;
  for theme in TyBuiltinThemeNames do ThemeBox.Items.Add(theme);
  ThemeBox.ItemIndex := ThemeBox.Items.IndexOf('default');
  ThemeBoxChange(ThemeBox);
  DarkSwitchChange(DarkSwitch);

  NavIcons.Names.Add('house');
  NavIcons.Names.Add('activity');
  NavIcons.Names.Add('file-text');
  SetLength(FPinned, WorkList.ItemCount);
  FTitles := TStringArray.Create(rsDesignNotes, rsReleasePlan, rsSupportRequests, rsMeetingAgenda);
  FindBoxInvokeSearch(FindBox);
  NumberEditingDone(NumberEdit);
  TextMemo.Text := rsTextSample;
  FRememberedFormat := 0;
  ConfigureTaskDialog;
  LoadData;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  Watch.Active := False;
  if FWatchDir = '' then Exit;
  DeleteFile(SamplePath(SampleName));
  DeleteFile(SamplePath(RenamedSampleName));
  RemoveDir(FWatchDir);
end;

procedure TMainForm.ThemeBoxChange(Sender: TObject);
begin
  if ThemeBox.ItemIndex < 0 then Exit;
  TyDefaultController.ThemeName := ThemeBox.Items[ThemeBox.ItemIndex];
  ApplyChromeTheme(TyDefaultController);
end;

procedure TMainForm.DarkSwitchChange(Sender: TObject);
begin
  if DarkSwitch.Checked then TyDefaultController.Mode := 'dark'
  else TyDefaultController.Mode := 'light';
  ApplyChromeTheme(TyDefaultController);
end;

procedure TMainForm.FlowDirectionClick(Sender: TObject);
begin
  if Flow.FlowStyle = fsLeftRightTopBottom then Flow.FlowStyle := fsRightLeftTopBottom
  else Flow.FlowStyle := fsLeftRightTopBottom;
end;

procedure TMainForm.AutoWrapChange(Sender: TObject);
begin
  Flow.AutoWrap := AutoWrap.Checked;
end;

procedure TMainForm.StackAlignClick(Sender: TObject);
begin
  if Stack.ControlHorizontalPositioning[StackAlign] = sphpRight then
    Stack.ControlHorizontalPositioning[StackAlign] := sphpCenter
  else
    Stack.ControlHorizontalPositioning[StackAlign] := sphpRight;
end;

procedure TMainForm.LayoutExampleClick(Sender: TObject);
begin
  LayoutResult.Caption := Format(rsLayoutPicked, [TTyButton(Sender).Caption]);
end;

procedure TMainForm.NavToggleClick(Sender: TObject);
begin
  Split.Toggle;
end;

procedure TMainForm.NavOverlayChange(Sender: TObject);
begin
  if NavOverlay.Checked then Split.DisplayMode := svmOverlay
  else Split.DisplayMode := svmDocked;
end;

procedure TMainForm.NavNarrowChange(Sender: TObject);
begin
  if NavNarrow.Checked then
  begin
    Navigation.CollapsedMode := nvmNarrow;
    Split.CompactWidth := 75;
  end
  else
  begin
    Navigation.CollapsedMode := nvmCompact;
    Split.CompactWidth := 58;
  end;
  if Split.State = svsClosed then Navigation.Mode := Navigation.CollapsedMode;
end;

procedure TMainForm.WorkListBeforeDrawItem(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  RowTitle.Caption := Format(rsWorkItem, [Index + 1]);
  if FPinned[Index] then
  begin
    RowDetail.Caption := rsPinned;
    RowPin.Caption := rsUnpin;
  end
  else
  begin
    RowDetail.Caption := rsReady;
    RowPin.Caption := rsPin;
  end;
end;

procedure TMainForm.WorkListChange(Sender: TObject);
begin
  if WorkList.ItemIndex >= 0 then
    ListResult.Caption := Format(rsSelectedRow, [WorkList.ItemIndex + 1])
  else
    ListResult.Caption := '';
end;

procedure TMainForm.RowPinClick(Sender: TObject);
var
  index: Integer;
begin
  index := WorkList.ItemIndex;
  if index < 0 then Exit;
  FPinned[index] := not FPinned[index];
  WorkList.UpdateItem(index);
end;

procedure TMainForm.JumpButtonClick(Sender: TObject);
begin
  WorkList.ItemIndex := 249;
  WorkList.MakeItemVisible(249);
end;

procedure TMainForm.ScrollerActionClick(Sender: TObject);
begin
  ListResult.Caption := Format(rsLayoutPicked, [TTyToolButton(Sender).Caption]);
end;

procedure TMainForm.FindBoxInvokeSearch(Sender: TObject);
var
  query, title: string;
begin
  query := UTF8LowerCase(Trim(FindBox.Text));
  SearchResults.Items.BeginUpdate;
  try
    SearchResults.Items.Clear;
    for title in FTitles do
      if (query = '') or (Pos(query, UTF8LowerCase(title)) > 0) then SearchResults.Items.Add(title);
  finally
    SearchResults.Items.EndUpdate;
  end;
  SearchResult.Caption := Format(rsResults, [SearchResults.Items.Count]);
end;

procedure TMainForm.HotKeyChange(Sender: TObject);
begin
  if HotKey.HotKey = 0 then HotKeyResult.Caption := rsNoShortcut
  else HotKeyResult.Caption := Format(rsShortcut, [TTyHotKey.ShortCutText(HotKey.HotKey)]);
end;

procedure TMainForm.UseLabelClick(Sender: TObject);
begin
  EditResult.Caption := Format(rsLabelUsed, [TwoButtons.Text]);
end;

procedure TMainForm.ClearLabelClick(Sender: TObject);
begin
  TwoButtons.Clear;
  EditResult.Caption := rsLabelCleared;
end;

procedure TMainForm.NumberExampleClick(Sender: TObject);
begin
  NumberEdit.Text := '(6+3)*4';
  NumberEdit.EditingDone;
end;

procedure TMainForm.NumberInvalidExpression(Sender: TObject);
begin
  FInvalidNumber := True;
  NumberResult.Caption := rsBadExpression;
end;

procedure TMainForm.NumberEditingDone(Sender: TObject);
begin
  if not FInvalidNumber then NumberResult.Caption := Format(rsNumericResult, [FloatToStr(NumberEdit.Value)]);
  FInvalidNumber := False;
end;

procedure TMainForm.LoadData;

  procedure AddContact(const AName, ARole: string);
  var
    note: UnicodeString;
    ch: WideChar;
    rtf: string;
  begin
    { RTF stores the localized note as signed UTF-16 escapes, independent of the OS code page. }
    note := UTF8Decode(rsDemoNote);
    rtf := '{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}}\f0\fs22\b ' + AName + '\b0\par\par ';
    for ch in note do rtf := rtf + '\u' + IntToStr(SmallInt(Ord(ch))) + '?';
    FContacts.Append;
    FContacts.FieldByName('Name').AsString := AName;
    FContacts.FieldByName('Role').AsString := ARole;
    FContacts.FieldByName('Note').AsString := rtf + '}';
    FContacts.Post;
  end;

begin
  FContacts := TBufDataset.Create(Self);
  FContacts.FieldDefs.Add('Name', ftString, 120);
  FContacts.FieldDefs.Add('Role', ftString, 120);
  FContacts.FieldDefs.Add('Note', ftMemo);
  FContacts.CreateDataset;
  AddContact('Ada Chen', rsDesigner);
  AddContact('Ben Evans', rsReviewer);
  AddContact('Carla Rossi', rsEngineer);
  AddContact('Diego Silva', rsCoordinator);
  FContacts.First;
  ContactSource.DataSet := FContacts;
end;

procedure TMainForm.ConfigureTaskDialog;
begin
  TaskDialog.Title := rsTaskTitle;
  TaskDialog.Caption := rsTaskCaption;
  TaskDialog.Text := rsTaskBody;
  TaskDialog.ExpandedText := rsTaskDetails;
  TaskDialog.VerificationText := rsTaskVerify;
  TaskDialog.CommonButtons := [tcbCancel];
  TaskDialog.Flags := [tfAllowDialogCancellation, tfUseCommandLinks, tfPositionRelativeToWindow];
  with TTyTaskDialogButtonItem(TaskDialog.Buttons.Add) do
  begin
    Caption := rsTaskUse;
    CommandLinkHint := rsTaskUseHint;
    ModalResult := mrOK;
    Default := True;
  end;
  with TTyTaskDialogButtonItem(TaskDialog.Buttons.Add) do
  begin
    Caption := rsTaskSkip;
    CommandLinkHint := rsTaskSkipHint;
    ModalResult := mrNo;
  end;
  TaskDialog.RadioButtons.Add.Caption := rsTaskPlain;
  TaskDialog.RadioButtons.Add.Caption := rsTaskFormatted;
end;

procedure TMainForm.TaskButtonClick(Sender: TObject);
var
  item: TTyTaskDialogBaseButtonItem;
  messageText: string;
begin
  TaskDialog.RadioButtons[FRememberedFormat].Default := True;
  if TaskDialog.Execute and (TaskDialog.ModalResult = mrOK) then
  begin
    item := TaskDialog.RadioButton;
    if tfVerificationFlagChecked in TaskDialog.Flags then
    begin
      FRememberedFormat := item.Index;
      messageText := rsTaskRemembered;
    end
    else
      messageText := rsTaskChosen;
    TaskResult.Caption := Format(messageText, [item.Caption]);
  end
  else
    TaskResult.Caption := rsTaskCancelled;
end;

procedure TMainForm.OpenTextButtonClick(Sender: TObject);
var
  buffer: TStringStream;
  index: Integer;
begin
  if not TextOpen.Execute then Exit;
  index := TextOpen.EncodingIndex;
  if (index < Low(TyTextFileEncodingIds)) or (index > High(TyTextFileEncodingIds)) then Exit;
  buffer := TStringStream.Create('');
  try
    try
      buffer.LoadFromFile(TextOpen.FileName);
      TextMemo.Text := ConvertEncoding(buffer.DataString, TyTextFileEncodingIds[index], EncodingUTF8);
      TextSave.EncodingIndex := index;
      TextResult.Caption := Format(rsTextOpen, [ExtractFileName(TextOpen.FileName), TextOpen.Encodings[index]]);
    except
      on E: Exception do TextResult.Caption := Format(rsTextError, [E.Message]);
    end;
  finally
    buffer.Free;
  end;
end;

procedure TMainForm.SaveTextButtonClick(Sender: TObject);
var
  buffer: TStringStream;
  index: Integer;
begin
  if not TextSave.Execute then Exit;
  index := TextSave.EncodingIndex;
  if (index < Low(TyTextFileEncodingIds)) or (index > High(TyTextFileEncodingIds)) then Exit;
  buffer := TStringStream.Create(ConvertEncoding(TextMemo.Text, EncodingUTF8, TyTextFileEncodingIds[index]));
  try
    try
      buffer.SaveToFile(TextSave.FileName);
      TextResult.Caption := Format(rsTextSave, [ExtractFileName(TextSave.FileName), TextSave.Encodings[index]]);
    except
      on E: Exception do TextResult.Caption := Format(rsTextError, [E.Message]);
    end;
  finally
    buffer.Free;
  end;
end;

function TMainForm.SamplePath(const AName: string): string;
begin
  Result := IncludeTrailingPathDelimiter(FWatchDir) + AName;
end;

procedure TMainForm.WatchStartClick(Sender: TObject);
var
  id: TGUID;
  folder: string;
begin
  if FWatchDir = '' then
  begin
    if CreateGUID(id) <> 0 then
    begin
      WatchStatus.Caption := rsWatchDirError;
      Exit;
    end;
    folder := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tycontrols-watch-' + GUIDToString(id);
    if not CreateDir(folder) then
    begin
      WatchStatus.Caption := rsWatchDirError;
      Exit;
    end;
    FWatchDir := folder;
  end;
  Watch.Root := FWatchDir;
  Watch.Active := True;
  if Watch.Watching then
  begin
    WatchStatus.Caption := Format(rsWatching, [FWatchDir]);
    WatchStart.Enabled := False;
    WatchCreate.Enabled := True;
    WatchRename.Enabled := True;
    WatchRemove.Enabled := True;
  end
  else
    WatchStatus.Caption := rsWatchUnsupported;
end;

procedure TMainForm.WatchCreateClick(Sender: TObject);
var
  stream: TFileStream;
begin
  if FileExists(SamplePath(SampleName)) or FileExists(SamplePath(RenamedSampleName)) then
  begin
    WatchLog.Lines.Add(rsSamplePresent);
    Exit;
  end;
  try
    stream := TFileStream.Create(SamplePath(SampleName), fmCreate);
    stream.Free;
  except
    on E: Exception do WatchLog.Lines.Add(Format(rsWatchCreateError, [E.Message]));
  end;
end;

procedure TMainForm.WatchRenameClick(Sender: TObject);
begin
  if FileExists(SamplePath(RenamedSampleName)) or
    not RenameFile(SamplePath(SampleName), SamplePath(RenamedSampleName)) then
    WatchLog.Lines.Add(rsWatchRenameError);
end;

procedure TMainForm.WatchRemoveClick(Sender: TObject);
begin
  if not DeleteFile(SamplePath(RenamedSampleName)) and not DeleteFile(SamplePath(SampleName)) then
    WatchLog.Lines.Add(rsWatchRemoveError);
end;

procedure TMainForm.WatchChange(Sender: TObject; const AChanges: TTyShellChanges);
var
  entry: TTyShellChange;
  leaf: string;
begin
  for entry in AChanges do
  begin
    leaf := ExtractFileName(entry.Path);
    case entry.Kind of
      sckAdded: WatchLog.Lines.Add(Format(rsAdded, [leaf]));
      sckRemoved: WatchLog.Lines.Add(Format(rsRemoved, [leaf]));
      sckModified: WatchLog.Lines.Add(Format(rsUpdated, [leaf]));
      sckRenamed: WatchLog.Lines.Add(Format(rsRenamed, [ExtractFileName(entry.OldPath), leaf]));
      sckChanged: WatchLog.Lines.Add(rsFolderChanged);
    end;
  end;
end;

end.
