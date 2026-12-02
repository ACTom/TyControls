unit files_window;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, LCLType,
  tyControls.Types, tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.GlyphButtons, tyControls.Icons.Lucide, tyControls.CharImage,
  tyControls.ComboBox, tyControls.TabSet, tyControls.Breadcrumb,
  tyControls.Segmented, tyControls.ShellTreeView, tyControls.ShellListView,
  tyControls.ListView, tyControls.ListView.Layout, tyControls.FileSystem, tyControls.ImageView,
  tyControls.Memo,
  tyControls.Controller;

type
  TFolderTab = class
  private
    FHistory: TStringList;
    FPosition: Integer;
    function GetDirectory: string;
  public
    Selection: string;
    ViewStyle: TTyListViewStyle;
    constructor Create(const ADirectory: string);
    destructor Destroy; override;
    procedure Visit(const ADirectory: string);
    function HistoryIndex(ADirection: Integer): Integer;
    property Directory: string read GetDirectory;
  end;

  TFilesForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    ThemeModeButton: TTyGlyphButton;
    AccentPicker: TTyComboBox;
    TabsBar: TTyPanel;
    FolderTabs: TTyTabSet;
    AddTabButton: TTyGlyphButton;
    NavigationBar: TTyPanel;
    BackButton: TTyGlyphButton;
    ForwardButton: TTyGlyphButton;
    UpButton: TTyGlyphButton;
    ReloadButton: TTyGlyphButton;
    PathWell: TTyPanel;
    PathGlyph: TTyCharImage;
    FolderPath: TTyBreadcrumb;
    CopyPathButton: TTyGlyphButton;
    PreviewButton: TTyGlyphButton;
    Workspace: TTyPanel;
    Sidebar: TTyPanel;
    SidebarRule: TTyPanel;
    SidebarTitle: TTyLabel;
    SidebarHeader: TTyPanel;
    FolderTree: TTyShellTreeView;
    BrowserPane: TTyPanel;
    FolderHeader: TTyPanel;
    FolderTitle: TTyLabel;
    ViewMode: TTySegmented;
    FileList: TTyShellListView;
    PreviewPane: TTyPanel;
    PreviewRule: TTyPanel;
    PreviewHeader: TTyPanel;
    PreviewTitle: TTyLabel;
    FitButton: TTyGlyphButton;
    ClosePreviewButton: TTyGlyphButton;
    PreviewMedia: TTyPanel;
    ImagePreview: TTyImageView;
    TextPreview: TTyMemo;
    PreviewFallback: TTyPanel;
    PreviewGlyph: TTyCharImage;
    PreviewMessage: TTyLabel;
    PreviewInfo: TTyPanel;
    PreviewName: TTyLabel;
    MetadataRule: TTyPanel;
    TypeLabel: TTyLabel;
    TypeValue: TTyLabel;
    SizeLabel: TTyLabel;
    SizeValue: TTyLabel;
    ModifiedLabel: TTyLabel;
    ModifiedValue: TTyLabel;
    DimensionsLabel: TTyLabel;
    DimensionsValue: TTyLabel;
    StatusBar: TTyPanel;
    StatusRule: TTyPanel;
    ItemStatus: TTyLabel;
    SelectionStatus: TTyLabel;
    LucideIcons: TTyLucideIconFont;
    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ToggleAppearance(Sender: TObject);
    procedure AccentChanged(Sender: TObject);
    procedure AddTabClick(Sender: TObject);
    procedure TabChanged(Sender: TObject);
    procedure TabClosing(Sender: TObject; AIndex: Integer; var AllowClose: Boolean);
    procedure BackClick(Sender: TObject);
    procedure ForwardClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure ReloadClick(Sender: TObject);
    procedure CrumbClick(Sender: TObject; AIndex: Integer);
    procedure CopyPathClick(Sender: TObject);
    procedure TogglePreview(Sender: TObject);
    procedure FitClick(Sender: TObject);
    procedure TreePathChanged(Sender: TObject);
    procedure ListDirectoryChanged(Sender: TObject);
    procedure ListChanged(Sender: TObject; AIndex: Integer; AChange: TTyItemChange);
    procedure FileActivated(Sender: TObject; AIndex: Integer);
    procedure ViewChanged(Sender: TObject);
  private
    FSampleRoot: string;
    FCrumbPaths: TStringArray;
    FPreviewPath: string;
    FUpdating: Boolean;
    FAppearanceReady: Boolean;
    procedure InitializeAppearance;
    procedure UpdateAppearanceButton;
    procedure StartSample;
    procedure AddTab(const ADirectory: string; const ASelection: string = '');
    function CurrentTab: TFolderTab;
    function FolderAvailable(const ADirectory: string): Boolean;
    procedure Navigate(const ADirectory: string);
    procedure MoveInHistory(ADirection: Integer);
    procedure LoadActiveTab;
    procedure UpdateDirectory;
    procedure UpdateSelection;
    procedure UpdateBreadcrumb;
    procedure SetPreviewVisible(AVisible: Boolean);
    procedure UpdatePreview(AIndex: Integer);
    function LoadImagePreview(const APath: string): Boolean;
    function LoadTextPreview(const APath: string): Boolean;
  public
    procedure AfterConstruction; override;
  end;

var
  FilesForm: TFilesForm;

function FilesExampleDirectory: string;

implementation

uses
  Math, Clipbrd, LazFileUtils, LazUTF8, BGRABitmap,
  modern_design_theme;

{$R *.lfm}

type
  TFilesAccent = (faDefault, faBlue, faJade, faViolet, faAmber);

const
  LightAccents: array[TFilesAccent] of string =
    ('#31558A', '#275BAD', '#267059', '#6850A5', '#91560B');
  DarkAccents: array[TFilesAccent] of string =
    ('#9EC2FC', '#86B8FF', '#72D6B4', '#C3AEFC', '#F2C27A');
  TextPreviewLimit = 64 * 1024;
  ImagePreviewLimit = 32 * 1024 * 1024;
  SamplePhoto = 'Larch Basin.jpg';

resourcestring
  rsAccentDefault = 'Default';
  rsAccentBlue = 'Blue';
  rsAccentJade = 'Jade';
  rsAccentViolet = 'Violet';
  rsAccentAmber = 'Amber';
  rsSwitchToDark = 'Switch to dark mode';
  rsSwitchToLight = 'Switch to light mode';
  rsDetails = 'Details';
  rsIcons = 'Icons';
  rsColumnName = 'Name';
  rsColumnSize = 'Size';
  rsColumnType = 'Type';
  rsColumnModified = 'Modified';
  rsFolderKind = 'Folder';
  rsFileKind = 'File';
  rsExtensionKind = '%s File';
  rsEmptyFolder = 'This folder is empty';
  rsOneItem = '1 item';
  rsItemCount = '%d items';
  rsSelected = '%s selected';
  rsChooseItem = 'Select a file or folder to preview it.';
  rsOpenFolder = 'Double-click to open this folder.';
  rsNoPreview = 'Inline preview is unavailable for this file type.';
  rsPreviewTooLarge = 'This file is too large to preview.';
  rsFileReadError = 'This file could not be read.';
  rsImageReadError = 'This image could not be displayed.';
  rsTextEncoding = 'This text file uses an unsupported encoding.';
  rsEmptyFile = 'This text file is empty.';
  rsDimensions = '%d × %d px';
  rsPathCopied = 'Path copied';
  rsFolderUnavailable = 'This folder is unavailable.';
  rsSamplesMissing = 'Sample files unavailable';
  rsFindSamples = 'Keep the samples folder with this Lazarus project.';

function FilesExampleDirectory: string;
var
  Directory: string;
  Level: Integer;
begin
  Result := ExtractFilePath(ExpandFileNameUTF8(ParamStrUTF8(0)));
  Directory := Result;
  for Level := 1 to 8 do
  begin
    if FileExistsUTF8(Directory + 'files.lpi') then Exit(Directory);
    Directory := ExtractFilePath(ExcludeTrailingPathDelimiter(Directory));
    if Directory = '' then Break;
  end;
end;

function DirectoryName(const ADirectory: string): string;
begin
  Result := ExtractFileName(ExcludeTrailingPathDelimiter(ADirectory));
end;

function TabCaption(const ADirectory: string): string;
begin
  Result := StringReplace(DirectoryName(ADirectory), '&', '&&', [rfReplaceAll]);
end;

constructor TFolderTab.Create(const ADirectory: string);
begin
  inherited Create;
  FHistory := TStringList.Create;
  FHistory.Add(ADirectory);
  ViewStyle := lvsReport;
end;

destructor TFolderTab.Destroy;
begin
  FHistory.Free;
  inherited Destroy;
end;

function TFolderTab.GetDirectory: string;
begin
  Result := FHistory[FPosition];
end;

procedure TFolderTab.Visit(const ADirectory: string);
begin
  if CompareFilenames(Directory, ADirectory) = 0 then Exit;
  while FHistory.Count > FPosition + 1 do
    FHistory.Delete(FHistory.Count - 1);
  FPosition := FHistory.Add(ADirectory);
  Selection := '';
end;

function TFolderTab.HistoryIndex(ADirection: Integer): Integer;
begin
  Result := FPosition + ADirection;
  while (Result >= 0) and (Result < FHistory.Count) do
  begin
    if DirectoryExistsUTF8(FHistory[Result]) then Exit;
    Inc(Result, ADirection);
  end;
  Result := -1;
end;

procedure TFilesForm.FormCreate(Sender: TObject);
var
  WorkArea: TRect;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(Controller);
  AutoScale;
  WorkArea := Screen.WorkAreaRect;
  Constraints.MinWidth := Min(Constraints.MinWidth,
    Max(1, WorkArea.Width - Scale96ToForm(48)));
  Constraints.MinHeight := Min(Constraints.MinHeight,
    Max(1, WorkArea.Height - Scale96ToForm(40)));
  ClientWidth := Min(ClientWidth, Max(1, WorkArea.Width - Scale96ToForm(48)));
  ClientHeight := Min(ClientHeight, Max(1, WorkArea.Height - Scale96ToForm(40)));

  InitializeAppearance;
  FUpdating := True;
  try
    ViewMode.Items[0] := rsDetails;
    ViewMode.Items[1] := rsIcons;
    FileList.Column[0].Text := rsColumnName;
    FileList.Column[1].Text := rsColumnSize;
    FileList.Column[2].Text := rsColumnType;
    FileList.Column[3].Text := rsColumnModified;
    FolderTabs.Tabs.Clear;
    TStringList(FolderTabs.Tabs).OwnsObjects := True;
    StartSample;
  finally
    FUpdating := False;
  end;
  if CurrentTab <> nil then LoadActiveTab
  else
  begin
    FolderTitle.Caption := rsSamplesMissing;
    FolderPath.Items.Clear;
    ItemStatus.Caption := rsFindSamples;
    PreviewMessage.Caption := rsChooseItem;
  end;
  if FileList.CanFocus then ActiveControl := FileList;
end;

procedure TFilesForm.InitializeAppearance;
begin
  AccentPicker.Items[0] := rsAccentDefault;
  AccentPicker.Items[1] := rsAccentBlue;
  AccentPicker.Items[2] := rsAccentJade;
  AccentPicker.Items[3] := rsAccentViolet;
  AccentPicker.Items[4] := rsAccentAmber;
  AccentPicker.ItemIndex := 0;
  AccentPicker.AccessibleName := AccentPicker.Hint;
  BackButton.AccessibleName := BackButton.Hint;
  ForwardButton.AccessibleName := ForwardButton.Hint;
  UpButton.AccessibleName := UpButton.Hint;
  ReloadButton.AccessibleName := ReloadButton.Hint;
  CopyPathButton.AccessibleName := CopyPathButton.Hint;
  PreviewButton.AccessibleName := PreviewButton.Hint;
  FitButton.AccessibleName := FitButton.Hint;
  ClosePreviewButton.AccessibleName := ClosePreviewButton.Hint;
  ViewMode.AccessibleName := ViewMode.Hint;
  ImagePreview.AccessibleName := ImagePreview.Hint;
  FAppearanceReady := True;
  UpdateAppearanceButton;
end;

procedure TFilesForm.UpdateAppearanceButton;
begin
  if Controller.Mode = 'light' then
  begin
    ThemeModeButton.GlyphName := 'moon';
    ThemeModeButton.Hint := rsSwitchToDark;
  end
  else
  begin
    ThemeModeButton.GlyphName := 'sun';
    ThemeModeButton.Hint := rsSwitchToLight;
  end;
  ThemeModeButton.AccessibleName := ThemeModeButton.Hint;
end;

procedure TFilesForm.ToggleAppearance(Sender: TObject);
begin
  if Controller.Mode = 'light' then Controller.Mode := 'dark'
  else Controller.Mode := 'light';
  AccentChanged(AccentPicker);
  UpdateAppearanceButton;
end;

procedure TFilesForm.AccentChanged(Sender: TObject);
var
  Preset: Integer;
begin
  if not FAppearanceReady then Exit;
  Preset := AccentPicker.ItemIndex;
  if (Preset <= Ord(faDefault)) or (Preset > Ord(High(TFilesAccent))) then
    Controller.ResetAccent
  else if Controller.Mode = 'light' then
    Controller.SetAccent(LightAccents[TFilesAccent(Preset)])
  else
    Controller.SetAccent(DarkAccents[TFilesAccent(Preset)]);
  ApplyChromeTheme(Controller);
end;

procedure TFilesForm.StartSample;
var
  Photos, Notes: string;
  PhotoIndex: Integer;
begin
  FSampleRoot := FilesExampleDirectory + 'samples' + PathDelim + 'Fieldwork';
  if not DirectoryExistsUTF8(FSampleRoot) then
  begin
    FolderTree.Visible := False;
    AddTabButton.Enabled := False;
    ViewMode.Enabled := False;
    Exit;
  end;
  FolderTree.Root := FSampleRoot;
  AddTab(FSampleRoot);
  Photos := IncludeTrailingPathDelimiter(FSampleRoot) + 'Photos';
  Notes := IncludeTrailingPathDelimiter(FSampleRoot) + 'Expedition notes';
  PhotoIndex := -1;
  if FolderAvailable(Photos) then
  begin
    AddTab(Photos, IncludeTrailingPathDelimiter(Photos) + SamplePhoto);
    PhotoIndex := FolderTabs.TabIndex;
  end;
  if FolderAvailable(Notes) then AddTab(Notes);
  if PhotoIndex >= 0 then FolderTabs.TabIndex := PhotoIndex;
end;

function TFilesForm.CurrentTab: TFolderTab;
var
  Index: Integer;
begin
  Result := nil;
  Index := FolderTabs.TabIndex;
  if (Index >= 0) and (Index < FolderTabs.Tabs.Count) then
    Result := TFolderTab(FolderTabs.Tabs.Objects[Index]);
end;

procedure TFilesForm.AddTab(const ADirectory: string; const ASelection: string);
var
  Tab: TFolderTab;
begin
  Tab := TFolderTab.Create(ADirectory);
  Tab.Selection := ASelection;
  FolderTabs.TabIndex := FolderTabs.Tabs.AddObject(TabCaption(ADirectory), Tab);
end;

procedure TFilesForm.AddTabClick(Sender: TObject);
begin
  if CurrentTab <> nil then AddTab(CurrentTab.Directory);
end;

procedure TFilesForm.TabChanged(Sender: TObject);
begin
  if not FUpdating then LoadActiveTab;
end;

procedure TFilesForm.TabClosing(Sender: TObject; AIndex: Integer; var AllowClose: Boolean);
begin
  AllowClose := FolderTabs.Tabs.Count > 1;
end;

function TFilesForm.FolderAvailable(const ADirectory: string): Boolean;
begin
  Result := (ADirectory <> '') and DirectoryExistsUTF8(ADirectory) and
    ((CompareFilenames(FSampleRoot, ADirectory) = 0) or
      FileIsInPath(ADirectory, FSampleRoot));
end;

procedure TFilesForm.Navigate(const ADirectory: string);
begin
  if FUpdating or (CurrentTab = nil) then Exit;
  if not FolderAvailable(ADirectory) then
  begin
    ItemStatus.Caption := rsFolderUnavailable;
    Exit;
  end;
  if CompareFilenames(CurrentTab.Directory, ADirectory) <> 0 then
    FileList.LoadDirectory(ADirectory);
end;

procedure TFilesForm.LoadActiveTab;
var
  Tab: TFolderTab;
  Index: Integer;
begin
  Tab := CurrentTab;
  if Tab = nil then Exit;
  if not FolderAvailable(Tab.Directory) then
  begin
    if not FolderAvailable(FSampleRoot) then
    begin
      ItemStatus.Caption := rsFolderUnavailable;
      Exit;
    end;
    Tab.Visit(FSampleRoot);
  end;
  FUpdating := True;
  try
    FileList.ViewStyle := Tab.ViewStyle;
    ViewMode.ItemIndex := Ord(Tab.ViewStyle = lvsIcon);
    FileList.LoadDirectory(Tab.Directory);
    if Tab.Selection <> '' then
      for Index := 0 to High(FileList.Entries) do
        if CompareFilenames(FileList.FileAt(Index), Tab.Selection) = 0 then
        begin
          FileList.ItemIndex := Index;
          FileList.ScrollIntoView(Index);
          Break;
        end;
    UpdateDirectory;
  finally
    FUpdating := False;
  end;
  UpdateSelection;
end;

procedure TFilesForm.UpdateDirectory;
var
  Tab: TFolderTab;
  Index: Integer;
  CaptionText: string;
begin
  Tab := CurrentTab;
  Index := FolderTabs.TabIndex;
  CaptionText := TabCaption(Tab.Directory);
  if FolderTabs.Tabs[Index] <> CaptionText then
  begin
    FolderTabs.Tabs[Index] := CaptionText;
    { Keep the active tab in place if its new folder has another tab's caption. }
    FolderTabs.TabIndex := Index;
  end;
  FolderTitle.Caption := DirectoryName(Tab.Directory);
  FolderTree.SelectPath(Tab.Directory);
  BackButton.Enabled := Tab.HistoryIndex(-1) >= 0;
  ForwardButton.Enabled := Tab.HistoryIndex(1) >= 0;
  UpButton.Enabled := CompareFilenames(Tab.Directory, FSampleRoot) <> 0;
  ReloadButton.Enabled := True;
  CopyPathButton.Enabled := True;
  UpdateBreadcrumb;
end;

procedure TFilesForm.UpdateBreadcrumb;
var
  Path: string;
  Count: Integer;
begin
  FCrumbPaths := nil;
  FolderPath.Items.BeginUpdate;
  try
    FolderPath.Items.Clear;
    for Path in TyFsBreadcrumb(FileList.Directory) do
      if (CompareFilenames(Path, FSampleRoot) = 0) or
        FileIsInPath(Path, FSampleRoot) then
      begin
        Count := Length(FCrumbPaths);
        SetLength(FCrumbPaths, Count + 1);
        FCrumbPaths[Count] := Path;
        FolderPath.Items.Add(DirectoryName(Path));
      end;
  finally
    FolderPath.Items.EndUpdate;
  end;
end;

procedure TFilesForm.MoveInHistory(ADirection: Integer);
var
  Tab: TFolderTab;
  Index: Integer;
begin
  Tab := CurrentTab;
  if Tab = nil then Exit;
  Index := Tab.HistoryIndex(ADirection);
  if Index < 0 then Exit;
  Tab.FPosition := Index;
  Tab.Selection := '';
  LoadActiveTab;
end;

procedure TFilesForm.BackClick(Sender: TObject);
begin
  MoveInHistory(-1);
end;

procedure TFilesForm.ForwardClick(Sender: TObject);
begin
  MoveInHistory(1);
end;

procedure TFilesForm.UpClick(Sender: TObject);
begin
  if UpButton.Enabled then Navigate(TyFsParent(CurrentTab.Directory));
end;

procedure TFilesForm.ReloadClick(Sender: TObject);
begin
  if CurrentTab = nil then Exit;
  if not FolderAvailable(CurrentTab.Directory) then
  begin
    LoadActiveTab;
    Exit;
  end;
  FUpdating := True;
  try
    FolderTree.UpdateView;
    FileList.UpdateView;
    FPreviewPath := '';
    UpdateDirectory;
  finally
    FUpdating := False;
  end;
  UpdateSelection;
end;

procedure TFilesForm.CrumbClick(Sender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < Length(FCrumbPaths)) then
    Navigate(FCrumbPaths[AIndex]);
end;

procedure TFilesForm.CopyPathClick(Sender: TObject);
var
  Path: string;
begin
  if CurrentTab = nil then Exit;
  Path := FileList.SelectedFile;
  if Path = '' then Path := CurrentTab.Directory;
  Clipboard.AsText := Path;
  ItemStatus.Caption := rsPathCopied;
end;

procedure TFilesForm.TreePathChanged(Sender: TObject);
begin
  if FolderTree.SelectedPath <> '' then Navigate(FolderTree.SelectedPath);
end;

procedure TFilesForm.ListDirectoryChanged(Sender: TObject);
begin
  if FUpdating or (CurrentTab = nil) then Exit;
  if not FolderAvailable(FileList.Directory) then
  begin
    LoadActiveTab;
    ItemStatus.Caption := rsFolderUnavailable;
    Exit;
  end;
  CurrentTab.Visit(FileList.Directory);
  FUpdating := True;
  try
    UpdateDirectory;
  finally
    FUpdating := False;
  end;
  UpdateSelection;
end;

procedure TFilesForm.ListChanged(Sender: TObject; AIndex: Integer; AChange: TTyItemChange);
begin
  if not FUpdating and (AChange = ctState) then UpdateSelection;
end;

procedure TFilesForm.ViewChanged(Sender: TObject);
begin
  if FUpdating or (CurrentTab = nil) then Exit;
  if ViewMode.ItemIndex = 1 then
    CurrentTab.ViewStyle := lvsIcon
  else
    CurrentTab.ViewStyle := lvsReport;
  FileList.ViewStyle := CurrentTab.ViewStyle;
  FileList.ScrollIntoView(FileList.ItemIndex);
end;

procedure TFilesForm.UpdateSelection;
var
  Tab: TFolderTab;
  SelectedIndex, Count: Integer;
begin
  Tab := CurrentTab;
  if Tab = nil then Exit;
  Count := Length(FileList.Entries);
  case Count of
    0: ItemStatus.Caption := rsEmptyFolder;
    1: ItemStatus.Caption := rsOneItem;
  else
    ItemStatus.Caption := Format(rsItemCount, [Count]);
  end;
  SelectedIndex := FileList.ItemIndex;
  Tab.Selection := FileList.FileAt(SelectedIndex);
  if Tab.Selection <> '' then
    SelectionStatus.Caption := Format(rsSelected, [ExtractFileName(Tab.Selection)])
  else
    SelectionStatus.Caption := '';
  if PreviewPane.Visible then UpdatePreview(SelectedIndex);
end;

procedure TFilesForm.SetPreviewVisible(AVisible: Boolean);
begin
  PreviewPane.Visible := AVisible;
  PreviewButton.Down := AVisible;
  if AVisible then UpdatePreview(FileList.ItemIndex);
end;

procedure TFilesForm.TogglePreview(Sender: TObject);
begin
  SetPreviewVisible(not PreviewPane.Visible);
end;

procedure TFilesForm.FitClick(Sender: TObject);
begin
  ImagePreview.ZoomToFit;
end;

procedure TFilesForm.FileActivated(Sender: TObject; AIndex: Integer);
begin
  FileList.ItemIndex := AIndex;
  SetPreviewVisible(True);
end;

procedure TFilesForm.UpdatePreview(AIndex: Integer);
var
  Entry: TTyFsEntry;
  Path, Extension: string;
begin
  Path := FileList.FileAt(AIndex);
  if (Path <> '') and (Path = FPreviewPath) then Exit;
  FPreviewPath := Path;
  ImagePreview.Visible := False;
  TextPreview.Visible := False;
  FitButton.Visible := False;
  PreviewFallback.Visible := True;
  DimensionsLabel.Visible := False;
  DimensionsValue.Visible := False;
  ImagePreview.Clear;
  TextPreview.Text := '';
  PreviewInfo.Visible := Path <> '';
  if Path = '' then
  begin
    PreviewGlyph.GlyphName := 'file-search';
    PreviewMessage.Caption := rsChooseItem;
    Exit;
  end;

  Entry := FileList.Entries[AIndex];
  PreviewName.Caption := Entry.Name;
  PreviewName.Hint := Entry.Name;
  ModifiedValue.Caption := DateTimeToStr(Entry.Modified);
  if Entry.IsDir then
  begin
    TypeValue.Caption := rsFolderKind;
    SizeValue.Caption := '—';
    PreviewGlyph.GlyphName := 'folder';
    PreviewMessage.Caption := rsOpenFolder;
    Exit;
  end;

  Extension := ExtractFileExt(Entry.Name);
  if Length(Extension) > 1 then
    TypeValue.Caption := Format(rsExtensionKind, [UTF8UpperCase(Copy(Extension, 2, MaxInt))])
  else
    TypeValue.Caption := rsFileKind;
  SizeValue.Caption := TyFormatFileSize(Entry.Size);
  PreviewGlyph.GlyphName := 'file-text';
  PreviewMessage.Caption := rsNoPreview;
  case LowerCase(Extension) of
    '.jpg', '.jpeg', '.png', '.bmp', '.gif', '.webp':
      if Entry.Size <= ImagePreviewLimit then
      begin
        if LoadImagePreview(Path) then
        begin
          PreviewFallback.Visible := False;
          ImagePreview.Visible := True;
          FitButton.Visible := True;
          DimensionsLabel.Visible := True;
          DimensionsValue.Visible := True;
        end
        else PreviewMessage.Caption := rsImageReadError;
      end
      else PreviewMessage.Caption := rsPreviewTooLarge;
    '.txt', '.md', '.csv', '.json', '.ini', '.log':
      if Entry.Size <= TextPreviewLimit then
      begin
        if LoadTextPreview(Path) then
        begin
          PreviewFallback.Visible := False;
          TextPreview.Visible := True;
        end;
      end
      else PreviewMessage.Caption := rsPreviewTooLarge;
  end;
end;

function TFilesForm.LoadImagePreview(const APath: string): Boolean;
var
  Bitmap: TBGRABitmap;
begin
  Result := False;
  try
    Bitmap := TBGRABitmap.Create(APath);
    try
      if (Bitmap.Width <= 0) or (Bitmap.Height <= 0) then Exit;
      ImagePreview.AutoFit := True;
      ImagePreview.AssignBitmap(Bitmap);
      DimensionsValue.Caption := Format(rsDimensions, [Bitmap.Width, Bitmap.Height]);
      Result := True;
    finally
      Bitmap.Free;
    end;
  except
    on E: Exception do ImagePreview.Clear;
  end;
end;

function TFilesForm.LoadTextPreview(const APath: string): Boolean;
var
  FileHandle: THandle;
  Stream: THandleStream;
  Content: string;
begin
  Result := False;
  PreviewMessage.Caption := rsFileReadError;
  FileHandle := FileOpenUTF8(APath, fmOpenRead or fmShareDenyWrite);
  if FileHandle = THandle(-1) then Exit;
  try
    Stream := THandleStream.Create(FileHandle);
    try
      try
        if (Stream.Size < 0) or (Stream.Size > TextPreviewLimit) then
        begin
          PreviewMessage.Caption := rsPreviewTooLarge;
          Exit;
        end;
        Content := '';
        SetLength(Content, Stream.Size);
        if Content <> '' then Stream.ReadBuffer(Content[1], Length(Content));
      except
        on E: EStreamError do Exit;
      end;
    finally
      Stream.Free;
    end;
  finally
    FileClose(FileHandle);
  end;
  if Copy(Content, 1, 3) = #$EF#$BB#$BF then Delete(Content, 1, 3);
  if (Pos(#0, Content) <> 0) or
    (FindInvalidUTF8Codepoint(PChar(Content), Length(Content)) >= 0) then
  begin
    PreviewMessage.Caption := rsTextEncoding;
    Exit;
  end;
  if Content = '' then
  begin
    PreviewMessage.Caption := rsEmptyFile;
    Exit;
  end;
  TextPreview.Text := Content;
  TextPreview.CaretPos := 0;
  Result := True;
end;

procedure TFilesForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Shift = [ssAlt] then
    case Key of
      VK_LEFT: BackClick(BackButton);
      VK_RIGHT: ForwardClick(ForwardButton);
      VK_UP: UpClick(UpButton);
    else
      Exit;
    end
  else if (Shift = [ssCtrl]) and (Key = VK_T) then AddTabClick(AddTabButton)
  else if (Shift = [ssCtrl, ssShift]) and (Key = VK_C) then CopyPathClick(CopyPathButton)
  else if (Shift = []) and (Key = VK_F5) then ReloadClick(ReloadButton)
  else Exit;
  Key := 0;
end;

procedure TFilesForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
