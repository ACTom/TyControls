unit message_window;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, Types, Forms, Controls, Graphics, LCLType, ExtCtrls, BGRABitmap,
  tyControls.Form, tyControls.Panel, tyControls.TyLabel,
  tyControls.Button, tyControls.GlyphButtons, tyControls.CharImage,
  tyControls.Badge, tyControls.Edit, tyControls.Memo, tyControls.ComboBox, tyControls.ScrollBox,
  tyControls.ScrollContent, tyControls.TreeView, tyControls.Image,
  tyControls.PageControl, tyControls.TabSheet, tyControls.Icons.Lucide,
  tyControls.Dialogs.FileDialog, tyControls.ProgressBar, message_data,
  tyControls.Controller;

type
  TMessageSection = (wsChat, wsContacts, wsFavorites, wsDiscover);
  TMessageAccent = (maDefault, maBlue, maJade, maViolet, maAmber);

  TDiscoverSection = (dsMoments, dsChannels, dsSearch, dsGames, dsMiniApps);
  TIndexOrder = array of SizeInt;

  TSession = record
    Messages: array of TMessage;
    Preview, Time, Draft: string;
    Unread: Integer;
    InRecents: Boolean;
  end;

  TSessionRow = record
    Button: TTyButton;
    Title, Preview, Time: TTyLabel;
    Count: TTyBadge;
  end;

  TMessageForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    ThemeModeButton: TTyGlyphButton;
    AccentPicker: TTyComboBox;
    Surface: TTyPanel;
    NavigationRail: TTyPanel;
    LogoTile: TTyLabel;
    LogoGlyph: TTyCharImage;
    RailRule: TTyPanel;
    ChatNav: TTyGlyphContainerButton;
    ContactsNav: TTyGlyphContainerButton;
    FavoritesNav: TTyGlyphContainerButton;
    DiscoverNav: TTyGlyphContainerButton;
    Account: TTyLabel;
    Sidebar: TTyPanel;
    SidebarRule: TTyPanel;
    SectionHeader: TTyPanel;
    SectionTitle: TTyLabel;
    SearchPanel: TTyPanel;
    SearchEdit: TTyEdit;
    SearchStatus: TTyLabel;
    SidebarPages: TTyPageControl;
    SessionPage: TTyTabSheet;
    SessionScroll: TTyScrollBox;
    SessionViewport: TTyScrollContent;
    SessionStack: TTyPanel;
    EmptySessions: TTyLabel;
    ContactListPage: TTyTabSheet;
    ContactToolbar: TTyPanel;
    ContactSearch: TTyEdit;
    ManageContactsButton: TTyGlyphButton;
    ContactToolbarRule: TTyPanel;
    ContactList: TTyTreeView;
    FavoriteFiltersPage: TTyTabSheet;
    FavoriteSearch: TTyEdit;
    FavoriteWriteNote: TTyGlyphButton;
    FavoriteFilterRule: TTyPanel;
    FavoriteAll: TTyGlyphButton;
    FavoriteRecent: TTyGlyphButton;
    FavoriteLinks: TTyGlyphButton;
    FavoritePhoto: TTyGlyphButton;
    FavoriteNoteFilter: TTyGlyphButton;
    FavoriteFile: TTyGlyphButton;
    FavoriteChat: TTyGlyphButton;
    FavoriteVoice: TTyGlyphButton;
    FavoriteLocation: TTyGlyphButton;
    DiscoverFiltersPage: TTyTabSheet;
    DiscoverMoments: TTyGlyphButton;
    DiscoverChannels: TTyGlyphButton;
    DiscoverSearch: TTyGlyphButton;
    DiscoverGames: TTyGlyphButton;
    DiscoverMiniApps: TTyGlyphButton;
    WorkspacePages: TTyPageControl;
    ThreadPage: TTyTabSheet;
    ThreadHeader: TTyPanel;
    ChatAvatar: TTyLabel;
    ChatName: TTyLabel;
    ChatHandle: TTyLabel;
    DetailsButton: TTyGlyphButton;
    ThreadHeaderRule: TTyPanel;
    ComposerBox: TTyPanel;
    ComposerRule: TTyPanel;
    Composer: TTyMemo;
    ComposerHint: TTyLabel;
    SendButton: TTyGlyphButton;
    ChatScroll: TTyScrollBox;
    ChatViewport: TTyScrollContent;
    ChatStack: TTyPanel;
    ContactPage: TTyTabSheet;
    ContactScroll: TTyScrollBox;
    ContactViewport: TTyScrollContent;
    ContactContent: TTyPanel;
    ContactProfile: TTyPanel;
    ContactHero: TTyPanel;
    ContactAvatar: TTyLabel;
    ContactName: TTyLabel;
    ContactHandle: TTyLabel;
    ContactMoreButton: TTyGlyphButton;
    ContactDetail: TTyLabel;
    ContactFriendSection: TTyPanel;
    ContactFriendRule: TTyPanel;
    ContactFriendHeading: TTyLabel;
    ContactNoteLabel: TTyLabel;
    ContactNoteButton: TTyGlyphButton;
    ContactPermissionsLabel: TTyLabel;
    ContactPermissionsButton: TTyGlyphButton;
    ContactMomentsSection: TTyPanel;
    ContactMomentsRule: TTyPanel;
    ContactMomentsHeading: TTyLabel;
    ContactMomentPhoto: TTyImage;
    ContactMomentSummary: TTyLabel;
    ContactMomentsButton: TTyGlyphButton;
    ContactMore: TTyPanel;
    ContactMoreRule: TTyPanel;
    ContactMoreHeading: TTyLabel;
    ContactSourceLabel: TTyLabel;
    ContactSourceValue: TTyLabel;
    ContactAddedLabel: TTyLabel;
    ContactAddedValue: TTyLabel;
    ContactActions: TTyPanel;
    ContactActionsRule: TTyPanel;
    StartChatButton: TTyGlyphContainerButton;
    ContactVoiceButton: TTyGlyphContainerButton;
    ContactVideoButton: TTyGlyphContainerButton;
    ContactServiceButton: TTyGlyphButton;
    ContactOverview: TTyPanel;
    ContactOverviewTitle: TTyLabel;
    ContactOverviewRule: TTyPanel;
    ContactOverviewText: TTyLabel;
    ContactOverviewAction: TTyGlyphButton;
    FavoritesPage: TTyTabSheet;
    FavoritesHeader: TTyPanel;
    FavoritesHeaderTitle: TTyLabel;
    FavoritesHeaderSubtitle: TTyLabel;
    FavoritesHeaderRule: TTyPanel;
    FavoriteScroll: TTyScrollBox;
    FavoriteViewport: TTyScrollContent;
    FavoriteContent: TTyPanel;
    FavoriteStack: TTyPanel;
    FavoriteEmpty: TTyLabel;
    FavoriteNoteEditor: TTyPanel;
    FavoriteNoteHint: TTyLabel;
    FavoriteNoteMemo: TTyMemo;
    FavoriteNoteCancel: TTyButton;
    FavoriteNoteSave: TTyButton;
    DiscoverPage: TTyTabSheet;
    DiscoverHeader: TTyPanel;
    DiscoverHeaderTitle: TTyLabel;
    DiscoverHeaderRule: TTyPanel;
    DiscoverPages: TTyPageControl;
    MomentsPage: TTyTabSheet;
    MomentScroll: TTyScrollBox;
    MomentViewport: TTyScrollContent;
    MomentContent: TTyPanel;
    MomentCoverPanel: TTyPanel;
    MomentCover: TTyImage;
    MomentCoverMissing: TTyLabel;
    MomentProfileName: TTyLabel;
    MomentProfileAvatar: TTyLabel;
    MomentStack: TTyPanel;
    ChannelsPage: TTyTabSheet;
    ChannelTabPanel: TTyPanel;
    ChannelLive: TTyButton;
    ChannelFollowing: TTyButton;
    ChannelFriends: TTyButton;
    ChannelForYou: TTyButton;
    ChannelScroll: TTyScrollBox;
    ChannelViewport: TTyScrollContent;
    ChannelContent: TTyPanel;
    ChannelPlayer: TTyPanel;
    ChannelPoster: TTyImage;
    ChannelMode: TTyLabel;
    ChannelMissingPhoto: TTyLabel;
    ChannelPlay: TTyGlyphButton;
    ChannelProgress: TTyProgressBar;
    ChannelTime: TTyLabel;
    ChannelTitle: TTyLabel;
    ChannelPresenter: TTyLabel;
    ChannelDetails: TTyLabel;
    ChannelFollow: TTyGlyphButton;
    ChannelLike: TTyGlyphButton;
    ChannelEmpty: TTyLabel;
    DiscoverSearchPage: TTyTabSheet;
    DiscoverSearchBar: TTyPanel;
    DiscoverSearchEdit: TTyEdit;
    DiscoverSearchButton: TTyGlyphButton;
    DiscoverResultScroll: TTyScrollBox;
    DiscoverResultViewport: TTyScrollContent;
    DiscoverResultContent: TTyPanel;
    DiscoverResultStack: TTyPanel;
    DiscoverSearchEmpty: TTyLabel;
    GamesPage: TTyTabSheet;
    GameScroll: TTyScrollBox;
    GameViewport: TTyScrollContent;
    GameStack: TTyPanel;
    GamePlayPanel: TTyPanel;
    GameBack: TTyGlyphButton;
    GameTitle: TTyLabel;
    GameQuestion: TTyLabel;
    GameChoice0: TTyButton;
    GameChoice1: TTyButton;
    GameChoice2: TTyButton;
    GameFeedback: TTyLabel;
    GamePhoto: TTyImage;
    MiniAppsPage: TTyTabSheet;
    MiniAppsScroll: TTyScrollBox;
    MiniAppsViewport: TTyScrollContent;
    MiniAppsContent: TTyPanel;
    MiniRecentTitle: TTyLabel;
    MiniRecentEmpty: TTyLabel;
    MiniRecentStack: TTyPanel;
    MiniRecommendedTitle: TTyLabel;
    MiniRecommendedStack: TTyPanel;
    ChannelTimer: TTimer;
    LucideIcons: TTyLucideIconFont;
    SaveAttachmentDialog: TTySaveDialog;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure ToggleAppearance(Sender: TObject);
    procedure AccentChanged(Sender: TObject);
    procedure NavigationClick(Sender: TObject);
    procedure SearchChanged(Sender: TObject);
    procedure ContactChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure ContactSearchChanged(Sender: TObject);
    procedure ContactSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ContactMeasureItem(Sender: TTyCustomTreeView; ACanvas: TCanvas;
      Node: PTyTreeNode; var ANodeHeight: Integer);
    procedure DrawContactItem(Sender: TTyCustomTreeView; ACanvas: TCanvas;
      Node: PTyTreeNode; Column: Integer; const ACellRect: TRect);
    procedure ContactExpansionChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure ContactNodeClick(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure ContactKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ContactContentResize(Sender: TObject);
    procedure ManageContactsClick(Sender: TObject);
    procedure ContactNoteClick(Sender: TObject);
    procedure ContactPermissionsClick(Sender: TObject);
    procedure ContactMoreClick(Sender: TObject);
    procedure ContactMomentsClick(Sender: TObject);
    procedure ContactVoiceClick(Sender: TObject);
    procedure ContactVideoClick(Sender: TObject);
    procedure ContactServiceClick(Sender: TObject);
    procedure ShowChatContact(Sender: TObject);
    procedure StartChat(Sender: TObject);
    procedure ComposerChanged(Sender: TObject);
    procedure ComposerKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SendClick(Sender: TObject);
    procedure FavoriteFilterClick(Sender: TObject);
    procedure FavoriteSearchChanged(Sender: TObject);
    procedure FavoriteWriteNoteClick(Sender: TObject);
    procedure FavoriteNoteChanged(Sender: TObject);
    procedure FavoriteNoteCancelClick(Sender: TObject);
    procedure FavoriteNoteSaveClick(Sender: TObject);
    procedure DiscoverFilterClick(Sender: TObject);
    procedure MomentCoverResize(Sender: TObject);
    procedure ChannelTabClick(Sender: TObject);
    procedure ChannelPlayClick(Sender: TObject);
    procedure ChannelTimerTick(Sender: TObject);
    procedure ChannelFollowClick(Sender: TObject);
    procedure ChannelLikeClick(Sender: TObject);
    procedure DiscoverSearchClick(Sender: TObject);
    procedure DiscoverSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure GameBackClick(Sender: TObject);
    procedure GameChoiceClick(Sender: TObject);
  private
    FSection: TMessageSection;
    FNav: array[TMessageSection] of TTyGlyphContainerButton;
    FSidePages, FWorkspacePages: array[TMessageSection] of TTyTabSheet;
    FSessions: array[TContactId] of TSession;
    FSessionRows: array[TContactId] of TSessionRow;
    FSessionOrder: array[TContactId] of TContactId;
    FChat, FContact: TContactId;
    FChatQuery: string;
    FDirectorySelection: PtrInt;
    FDirectoryExpanded: array[TContactSection] of Boolean;
    FDirectoryTotals: array[TContactSection] of Integer;
    FContactNotes: array[TContactId] of string;
    FContactRestricted: array[TContactId] of Boolean;
    FAlphabetExpanded, FAddedLookupContact: Boolean;
    FAppearanceReady: Boolean;
    FFavoriteCategory: TFavoriteCategory;
    FFavoriteFilters: array[TFavoriteCategory] of TTyGlyphButton;
    FFavoriteItems: array of TFavorite;
    FFavoriteRecent, FToolRecent: TIndexOrder;
    FFavoriteEditing: Boolean;
    FDiscoverSection: TDiscoverSection;
    FDiscoverFilters: array[TDiscoverSection] of TTyGlyphButton;
    FDiscoverPages: array[TDiscoverSection] of TTyTabSheet;
    FLiked: array[TMomentId] of Boolean;
    FChannelTab: TChannelTab;
    FChannelTabs: array[TChannelTab] of TTyButton;
    FChannelFollowed, FChannelLiked: array[TChannelId] of Boolean;
    FChannelElapsed: array[TChannelId] of Integer;
    FChannelActive, FChannelFrame: Integer;
    FChannelStartedAt: QWord;
    FForYouChannel: TChannelId;
    FSearchQuery: string;
    FGame: TGameId;
    FGameChoices: array[0..2] of TTyButton;
    FUpdatingSearch, FUpdatingContacts, FRestoringDraft: Boolean;
    FPhoto: TPicture;
    FSourcePhoto: TBGRABitmap;
    FMomentPhotos, FChannelFrames: array[0..2] of TPicture;
    procedure SeedConversations;
    procedure BuildSessionRows;
    procedure LayoutSessionRow(AId: TContactId);
    procedure SessionRowResize(Sender: TObject);
    procedure SetSection(ASection: TMessageSection);
    procedure RefreshSidebar;
    procedure RefreshSessions;
    procedure InitializeContacts;
    procedure InitializeAppearance;
    procedure UpdateAppearanceButton;
    procedure RefreshContacts;
    procedure ShowContactSection(ASection: TContactSection);
    procedure ShowContactOverview(const ATitle, AText: string; ACanAdd: Boolean);
    procedure SetContactProfileValues;
    procedure OpenContactLookup(AData: PtrInt);
    function LatestContactMoment: Integer;
    procedure SelectChat(AChat: TContactId);
    procedure AddMessage(AChat: TContactId; AKind: TMessageKind;
      AOutgoing: Boolean; const AText: string);
    procedure PromoteChat(AChat: TContactId);
    procedure RefreshThread;
    procedure AppendMessage(const AMessage: TMessage; var ATop: Integer);
    procedure RefreshContactDetails;
    procedure RefreshFavorites;
    procedure BuildFavoriteRow(AIndex: SizeInt; var ATop: Integer);
    procedure SetNoteEditor(AEditing: Boolean);
    procedure InitializeDiscover;
    procedure LoadPhotoPreviews(const APath: string);
    procedure SetDiscoverSection(ASection: TDiscoverSection);
    procedure BuildMoments;
    procedure LayoutMomentPhotos(Sender: TObject);
    procedure OpenMomentPhoto(Sender: TObject);
    procedure LikeClick(Sender: TObject);
    procedure PauseChannel;
    procedure RefreshChannels;
    procedure UpdateChannelPlayer;
    procedure RefreshDiscoverResults;
    procedure OpenSearchResult(Sender: TObject);
    procedure BuildGames;
    procedure OpenGame(Sender: TObject);
    procedure RefreshMiniApps;
    procedure OpenToolClick(Sender: TObject);
    procedure OpenLocalTool(AIndex: PtrInt);
    procedure ShowFavorite(AItemIndex: PtrInt);
    procedure SaveFile;
    procedure ShowNotice(const ATitle, AText: string);
    procedure SessionClick(Sender: TObject);
    procedure OpenFavoriteClick(Sender: TObject);
  public
    procedure AfterConstruction; override;
  end;

var
  MessageForm: TMessageForm;

implementation

uses
  FileUtil, LazFileUtils, LazUTF8,
  modern_design_theme, tyControls.Painter, tyControls.Types,
  message_preview, message_contact_dialog;

{$R *.lfm}

const
  SessionHeight = 58;
  SessionSpacing = 4;
  SessionInset = 12;
  WorkspaceInset = 24;
  ChannelDuration = 18000;
  ChannelFrameDuration = 6000;
  NoteEllipsis: string = '…';
  ContactAlphabetKey = -Ord(High(TContactSection)) - 2;
  DarkAccentValues: array[TMessageAccent] of string =
    ('', '#8EBDF6', '#80D3AB', '#BEADF0', '#F0C37A');
  LightAccentValues: array[TMessageAccent] of string =
    ('', '#2F64AE', '#267455', '#6B52AE', '#895B23');

resourcestring
  rsSwitchToLight = 'Switch to light mode';
  rsSwitchToDark = 'Switch to dark mode';
  rsAccentHint = 'Accent color';
  rsAccentDefault = 'Default';
  rsAccentBlue = 'Blue';
  rsAccentJade = 'Jade';
  rsAccentViolet = 'Violet';
  rsAccentAmber = 'Amber';

function AssetPath(const AFileName: string): string;
var
  Directory: string;
  Level: Integer;
begin
  Directory := ExtractFilePath(ExpandFileName(ParamStr(0)));
  for Level := 1 to 8 do
  begin
    Result := Directory + 'assets' + PathDelim + AFileName;
    if FileExistsUTF8(Result) then Exit;
    Directory := ExtractFilePath(ExcludeTrailingPathDelimiter(Directory));
    if Directory = '' then Break;
  end;
  Result := '';
end;

procedure Place(AControl: TControl; X, Y, W, H: Integer);
begin
  AControl.SetBounds(AControl.Scale96ToForm(X), AControl.Scale96ToForm(Y),
    AControl.Scale96ToForm(W), AControl.Scale96ToForm(H));
end;

procedure StretchRight(AControl: TControl; APadding: Integer);
begin
  AControl.Width := Max(1, AControl.Parent.ClientWidth - AControl.Left -
    AControl.Scale96ToForm(APadding));
  AControl.Anchors := [akTop, akLeft, akRight];
end;

procedure AnchorRight(AControl: TControl; APadding: Integer);
begin
  AControl.Left := AControl.Parent.ClientWidth - AControl.Width -
    AControl.Scale96ToForm(APadding);
  AControl.Anchors := [akTop, akRight];
end;

function PlainCaption(const AText: string): string;
begin
  Result := StringReplace(AText, '&', '&&', [rfReplaceAll]);
end;

function NewPanel(AParent: TWinControl; const AStyle: string): TTyPanel;
begin
  Result := TTyPanel.Create(AParent);
  Result.Parent := AParent;
  Result.StyleClass := AStyle;
  Result.Caption := '';
end;

function NewLabel(AParent: TWinControl; const AText, AStyle: string;
  X, Y, W, H: Integer; AWrap: Boolean = False): TTyLabel;
begin
  Result := TTyLabel.Create(AParent);
  Result.Parent := AParent;
  Result.StyleClass := AStyle;
  Result.WordWrap := AWrap;
  Result.Caption := PlainCaption(AText);
  Place(Result, X, Y, W, H);
end;

function NewAvatar(AParent: TWinControl; const AMonogram, ATone: string;
  X, Y, ASize: Integer): TTyLabel;
begin
  Result := NewLabel(AParent, AMonogram, 'avatar-' + ATone, X, Y, ASize, ASize);
  Result.Transparent := False;
  Result.Alignment := taCenter;
end;

function NewIcon(AParent: TWinControl; const AGlyph, AStyle: string;
  X, Y, W, H, ASize: Integer): TTyCharImage;
begin
  Result := TTyCharImage.Create(AParent);
  Result.Parent := AParent;
  Result.StyleClass := AStyle;
  Result.IconFont := TyLucideFont;
  Result.GlyphName := AGlyph;
  Result.GlyphSize := ASize;
  Place(Result, X, Y, W, H);
end;

function NewCommand(AParent: TWinControl; const AText, AGlyph, AStyle: string;
  X, Y, W, H: Integer; AClick: TNotifyEvent): TTyGlyphButton;
begin
  Result := TTyGlyphButton.Create(AParent);
  Result.Parent := AParent;
  Result.StyleClass := AStyle;
  Result.Caption := PlainCaption(AText);
  Result.IconFont := TyLucideFont;
  Result.GlyphName := AGlyph;
  Result.GlyphSize := 16;
  Result.Cursor := crHandPoint;
  Result.OnClick := AClick;
  Place(Result, X, Y, W, H);
end;

function NewPhoto(AParent: TWinControl; ASource: TPicture; X, Y, W, H: Integer): TTyImage;
begin
  Result := TTyImage.Create(AParent);
  Result.Parent := AParent;
  Result.StyleClass := 'photo';
  Result.Stretch := True;
  Result.Proportional := True;
  Result.Center := True;
  Result.Picture.Assign(ASource);
  Result.AccessibleName := PhotoTitle;
  Place(Result, X, Y, W, H);
  if ASource.Graphic = nil then
    NewLabel(AParent, rsPhotoUnavailable, 'small', X + 12, Y + 12, W - 24, 26);
end;

function Matches(const AQuery, AText: string): Boolean;
begin
  Result := (AQuery = '') or (Pos(AQuery, UTF8LowerCase(AText)) > 0);
end;

function PreviewOf(const AText: string): string;
begin
  Result := StringReplace(AText, #13, '', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
end;

procedure SetFittedCaption(ALabel: TTyLabel; const AText: string);
var
  Measure: TBGRABitmap;
  Style: TTyStyleSet;
  Fitted: string;
begin
  Style := TyDefaultController.Model.ResolveStyle('TyLabel', ALabel.StyleClass, []);
  Measure := TBGRABitmap.Create(1, 1);
  try
    TyConfigureTextFont(Measure, Style.FontName, Style.FontSize, Style.FontWeight,
      ALabel.Font.PixelsPerInch);
    Fitted := TyEllipsisFit(Measure, AText, ALabel.Width);
  finally
    Measure.Free;
  end;
  ALabel.Caption := PlainCaption(Fitted);
  ALabel.Hint := AText;
  ALabel.ShowHint := Fitted <> AText;
end;

procedure ClearStack(AScroll: TTyScrollBox; AStack: TTyPanel);
begin
  AScroll.ScrollTo(0, 0);
  while AStack.ControlCount > 0 do
    AStack.Controls[AStack.ControlCount - 1].Free;
end;

procedure StretchRow(AParent: TWinControl; ARow: TControl; X, ATop, AHeight: Integer);
begin
  ARow.SetBounds(ARow.Scale96ToForm(X), ATop, Max(1, AParent.ClientWidth -
    ARow.Scale96ToForm(2 * X)), ARow.Scale96ToForm(AHeight));
  ARow.Anchors := [akTop, akLeft, akRight];
end;

procedure PromoteIndex(var AOrder: TIndexOrder; AIndex: SizeInt);
var
  Position: SizeInt;
begin
  Position := 0;
  while (Position < Length(AOrder)) and (AOrder[Position] <> AIndex) do
    Inc(Position);
  if Position = Length(AOrder) then SetLength(AOrder, Position + 1);
  while Position > 0 do
  begin
    AOrder[Position] := AOrder[Position - 1];
    Dec(Position);
  end;
  AOrder[0] := AIndex;
end;

procedure MarkInteractive(AControl: TControl; AIndex: SizeInt);
begin
  AControl.Tag := AIndex;
  AControl.Cursor := crHandPoint;
end;

procedure AddDiscoveryRow(AParent: TTyPanel; var ATop: Integer; AIndex: SizeInt;
  const ATitle, ASummary, AGlyph, AAction: string; AClick: TNotifyEvent);
var
  Row: TTyPanel;
  Action: TTyGlyphButton;
begin
  Row := NewPanel(AParent, 'discovery-row');
  StretchRow(AParent, Row, WorkspaceInset, ATop, 70);
  NewIcon(Row, AGlyph, 'accent', 13, 15, 40, 40, 21);
  StretchRight(NewLabel(Row, ATitle, 'row-title', 65, 9, 250, 25), 128);
  StretchRight(NewLabel(Row, ASummary, 'metadata', 65, 36, 250, 24, True), 128);
  Action := NewCommand(Row, AAction, 'chevron-right', 'secondary', 0, 18, 94, 34, AClick);
  Action.Tag := AIndex;
  Action.GlyphLayout := glRight;
  AnchorRight(Action, 15);
  Inc(ATop, Row.Height + Row.Scale96ToForm(8));
end;

procedure AssignPhotoPart(ASource: TBGRABitmap; ATarget: TPicture; const APart: TRect);
var
  Crop: TBGRABitmap;
  Stream: TMemoryStream;
begin
  Crop := ASource.GetPart(APart) as TBGRABitmap;
  Stream := TMemoryStream.Create;
  try
    Crop.SaveToStreamAsPng(Stream);
    Stream.Position := 0;
    ATarget.LoadFromStream(Stream);
  finally
    Stream.Free;
    Crop.Free;
  end;
end;

procedure TMessageForm.FormCreate(Sender: TObject);
var
  Item: TFavoriteId;
  WorkArea: TRect;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(TyDefaultController);
  AutoScale;
  WorkArea := Screen.WorkAreaRect;
  Constraints.MinWidth := Min(Constraints.MinWidth,
    Max(1, WorkArea.Width - Scale96ToForm(48)));
  Constraints.MinHeight := Min(Constraints.MinHeight,
    Max(1, WorkArea.Height - Scale96ToForm(40)));
  ClientWidth := Min(ClientWidth, Max(1, WorkArea.Width - Scale96ToForm(48)));
  ClientHeight := Min(ClientHeight, Max(1, WorkArea.Height - Scale96ToForm(40)));
  InitializeAppearance;

  FNav[wsChat] := ChatNav;
  FNav[wsContacts] := ContactsNav;
  FNav[wsFavorites] := FavoritesNav;
  FNav[wsDiscover] := DiscoverNav;
  FSidePages[wsChat] := SessionPage;
  FSidePages[wsContacts] := ContactListPage;
  FSidePages[wsFavorites] := FavoriteFiltersPage;
  FSidePages[wsDiscover] := DiscoverFiltersPage;
  FWorkspacePages[wsChat] := ThreadPage;
  FWorkspacePages[wsContacts] := ContactPage;
  FWorkspacePages[wsFavorites] := FavoritesPage;
  FWorkspacePages[wsDiscover] := DiscoverPage;
  FFavoriteFilters[fcAll] := FavoriteAll;
  FFavoriteFilters[fcRecent] := FavoriteRecent;
  FFavoriteFilters[fcLink] := FavoriteLinks;
  FFavoriteFilters[fcPhoto] := FavoritePhoto;
  FFavoriteFilters[fcNote] := FavoriteNoteFilter;
  FFavoriteFilters[fcFile] := FavoriteFile;
  FFavoriteFilters[fcChat] := FavoriteChat;
  FFavoriteFilters[fcVoice] := FavoriteVoice;
  FFavoriteFilters[fcLocation] := FavoriteLocation;

  { Keep tabs available in the designer. The navigation buttons select pages at runtime. }
  SidebarPages.TabHeight := 0;
  WorkspacePages.TabHeight := 0;
  LoadSampleData;
  SetLength(FFavoriteItems, Length(Favorites));
  for Item := Low(TFavoriteId) to High(TFavoriteId) do
    FFavoriteItems[Ord(Item)] := Favorites[Item];
  LoadPhotoPreviews(AssetPath('field.jpg'));
  InitializeDiscover;
  Composer.AccessibleName := rsWriteMessage;
  InitializeContacts;

  Account.Caption := Me;
  Account.Hint := rsAccountName;
  SaveAttachmentDialog.Title := rsSaveAttachment;
  SaveAttachmentDialog.Filter := rsPDFFilter;
  SeedConversations;
  BuildSessionRows;
  SelectChat(FirstConversation);
  SetSection(wsChat);
end;

procedure TMessageForm.FormDestroy(Sender: TObject);
var
  Index: Integer;
begin
  if Assigned(ChannelTimer) then ChannelTimer.Enabled := False;
  Application.RemoveAsyncCalls(Self);
  for Index := Low(FMomentPhotos) to High(FMomentPhotos) do
  begin
    FMomentPhotos[Index].Free;
    FChannelFrames[Index].Free;
  end;
  FSourcePhoto.Free;
  FPhoto.Free;
end;

procedure TMessageForm.InitializeAppearance;
begin
  AccentPicker.Items.BeginUpdate;
  try
    AccentPicker.Items[Ord(maDefault)] := rsAccentDefault;
    AccentPicker.Items[Ord(maBlue)] := rsAccentBlue;
    AccentPicker.Items[Ord(maJade)] := rsAccentJade;
    AccentPicker.Items[Ord(maViolet)] := rsAccentViolet;
    AccentPicker.Items[Ord(maAmber)] := rsAccentAmber;
  finally
    AccentPicker.Items.EndUpdate;
  end;
  AccentPicker.ItemIndex := Ord(maDefault);
  AccentPicker.AccessibleName := rsAccentHint;
  AccentPicker.Hint := rsAccentHint;
  FAppearanceReady := True;
  UpdateAppearanceButton;
end;

procedure TMessageForm.UpdateAppearanceButton;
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

procedure TMessageForm.ToggleAppearance(Sender: TObject);
begin
  if Controller.Mode = 'light' then Controller.Mode := 'dark'
  else Controller.Mode := 'light';
  AccentChanged(AccentPicker);
  UpdateAppearanceButton;
end;

procedure TMessageForm.AccentChanged(Sender: TObject);
var
  Selection: Integer;
begin
  if not FAppearanceReady then Exit;
  Selection := AccentPicker.ItemIndex;
  if (Selection <= Ord(maDefault)) or (Selection > Ord(High(TMessageAccent))) then
    Controller.ResetAccent
  else if Controller.Mode = 'light' then
    Controller.SetAccent(LightAccentValues[TMessageAccent(Selection)])
  else
    Controller.SetAccent(DarkAccentValues[TMessageAccent(Selection)]);
  ApplyChromeTheme(Controller);
end;

procedure TMessageForm.SeedConversations;
var
  ID: TContactId;
  Message: TMessage;
begin
  for ID := Low(TContactId) to High(TContactId) do
  begin
    FSessions[ID].Preview := SessionSeeds[ID].Preview;
    FSessions[ID].Time := SessionSeeds[ID].Time;
    FSessions[ID].Unread := SessionSeeds[ID].Unread;
    FSessionOrder[ID] := ID;
    FSessions[ID].InRecents := ID <= LastInitialChat;
    if (ID <> FirstConversation) and (SessionSeeds[ID].Preview <> '') then
      AddMessage(ID, mkText, False, SessionSeeds[ID].Preview);
  end;
  for Message in OpeningMessages do
    AddMessage(FirstConversation, Message.Kind, Message.Outgoing, Message.Text);
end;

procedure TMessageForm.BuildSessionRows;
var
  ID: TContactId;
  SessionButton: TTyButton;

  procedure BindLabel(ALabel: TTyLabel);
  begin
    ALabel.Tag := ID;
    ALabel.Cursor := crHandPoint;
    ALabel.OnClick := @SessionClick;
  end;

begin
  for ID := Low(TContactId) to High(TContactId) do
  begin
    if Contacts[ID].Kind = ckService then Continue;
    SessionButton := TTyButton.Create(SessionStack);
    SessionButton.Parent := SessionStack;
    SessionButton.StyleClass := 'session';
    SessionButton.AccessibleName := Contacts[ID].Name;
    SessionButton.Tag := ID;
    SessionButton.Cursor := crHandPoint;
    SessionButton.OnClick := @SessionClick;
    Place(SessionButton, 9, 0, 264, SessionHeight);
    StretchRight(SessionButton, 10);
    FSessionRows[ID].Button := SessionButton;

    BindLabel(NewAvatar(SessionButton, Contacts[ID].Monogram, Contacts[ID].Tone, 10, 11, 36));
    with FSessionRows[ID] do
    begin
      Title := NewLabel(SessionButton, '', 'session-title', 56, 9, 1, 20);
      Preview := NewLabel(SessionButton, '', 'session-preview', 56, 31, 1, 17);
      Time := NewLabel(SessionButton, '', 'session-time', 0, 10, 1, 18);
      Time.Alignment := taRightJustify;
      BindLabel(Title);
      BindLabel(Preview);
      BindLabel(Time);
      Count := TTyBadge.Create(SessionButton);
      Count.Target := SessionButton;
      Count.Position := bpBottomRight;
    end;
    SessionButton.OnResize := @SessionRowResize;
  end;
end;

procedure TMessageForm.LayoutSessionRow(AId: TContactId);
var
  RightEdge, Gap, TimeWidth, TextHeight, PreviewEdge: Integer;
begin
  with FSessionRows[AId] do
  begin
    RightEdge := Button.ClientWidth - Button.Scale96ToForm(SessionInset);
    Gap := Button.Scale96ToForm(9);
    Time.Caption := PlainCaption(FSessions[AId].Time);
    Time.MeasureCaption(Time.Font.PixelsPerInch, 0, TimeWidth, TextHeight);
    Time.Width := Max(1, TimeWidth + 2);
    Time.Left := RightEdge - Time.Width;
    Title.Width := Max(1, Time.Left - Gap - Title.Left);

    PreviewEdge := RightEdge;
    if Count.Value > 0 then Dec(PreviewEdge, Count.Width + Gap);
    Preview.Width := Max(1, PreviewEdge - Preview.Left);
    SetFittedCaption(Title, Contacts[AId].Name);
    SetFittedCaption(Preview, PreviewOf(FSessions[AId].Preview));
  end;
end;

procedure TMessageForm.SessionRowResize(Sender: TObject);
begin
  LayoutSessionRow(TContactId(TControl(Sender).Tag));
end;

procedure TMessageForm.SetSection(ASection: TMessageSection);
var
  Section: TMessageSection;
begin
  if (FSection = wsDiscover) and (ASection <> wsDiscover) then PauseChannel;
  FSection := ASection;
  for Section := Low(TMessageSection) to High(TMessageSection) do
    FNav[Section].Down := Section = FSection;
  SidebarPages.ActivePage := FSidePages[FSection];
  WorkspacePages.ActivePage := FWorkspacePages[FSection];
  RefreshSidebar;
  case FSection of
    wsContacts: RefreshContacts;
    wsFavorites: RefreshFavorites;
    wsDiscover: SetDiscoverSection(FDiscoverSection);
  end;
end;

procedure TMessageForm.RefreshSidebar;
begin
  SectionTitle.Caption := FSidePages[FSection].Caption;
  SectionHeader.Visible := FSection <> wsContacts;
  SearchPanel.Visible := FSection = wsChat;
  if FSection <> wsChat then Exit;
  FUpdatingSearch := True;
  try
    SearchEdit.TextHint := rsSearchChats;
    SearchEdit.AccessibleName := SearchEdit.TextHint;
    SearchEdit.Text := FChatQuery;
  finally
    FUpdatingSearch := False;
  end;
  RefreshSessions;
end;

procedure TMessageForm.NavigationClick(Sender: TObject);
begin
  SetSection(TMessageSection(TControl(Sender).Tag));
end;

procedure TMessageForm.SearchChanged(Sender: TObject);
begin
  if FUpdatingSearch or (FSection <> wsChat) then Exit;
  FChatQuery := SearchEdit.Text;
  RefreshSessions;
end;

procedure TMessageForm.RefreshSessions;
var
  ID: TContactId;
  Message: TMessage;
  Query: string;
  Y, Count: Integer;
  ShowRow: Boolean;
begin
  Query := UTF8LowerCase(Trim(FChatQuery));
  Y := 0;
  Count := 0;
  SessionScroll.ScrollTo(0, 0);
  SessionStack.DisableAlign;
  try
    for ID in FSessionOrder do
    begin
      if FSessionRows[ID].Button = nil then Continue;
      if not FSessions[ID].InRecents then
      begin
        FSessionRows[ID].Button.Visible := False;
        Continue;
      end;
      ShowRow := Matches(Query, Contacts[ID].Name + ' ' + Contacts[ID].Handle);
      if not ShowRow then
        for Message in FSessions[ID].Messages do
          if Matches(Query, Message.Text) then
          begin
            ShowRow := True;
            Break;
          end;
      FSessionRows[ID].Button.Visible := ShowRow;
      if not ShowRow then Continue;
      FSessionRows[ID].Button.Top := Y;
      FSessionRows[ID].Button.Down := ID = FChat;
      FSessionRows[ID].Count.Value := FSessions[ID].Unread;
      LayoutSessionRow(ID);
      Inc(Y, SessionStack.Scale96ToForm(SessionHeight + SessionSpacing));
      Inc(Count);
    end;
    EmptySessions.Visible := Count = 0;
    SessionStack.Height := Max(Y, SessionStack.Scale96ToForm(36));
  finally
    SessionStack.EnableAlign;
  end;
  SessionScroll.UpdateScrollRange;
  if FSection = wsChat then
    SearchStatus.Caption := Format(rsChatCount, [Count]);
end;

function ContactSectionCaption(ASection: TContactSection): string;
begin
  case ASection of
    csNewFriends: Result := rsNewFriends;
    csGroups: Result := rsGroupChats;
    csServices: Result := rsSubscriptions;
    csOrgContacts: Result := rsOrganizationContacts;
    csMyOrganizations: Result := rsMyOrganizations;
    csContacts: Result := rsContactsName;
  end;
end;

function SectionForContact(AContact: TContactId): TContactSection;
begin
  case Contacts[AContact].Kind of
    ckPerson: Result := csContacts;
    ckGroup: Result := csGroups;
    ckService: Result := csServices;
  end;
end;

function ContactIdentity(AContact: TContactId): string;
begin
  if Contacts[AContact].Kind = ckGroup then Result := Contacts[AContact].Handle
  else Result := Format(rsContactID, [Contacts[AContact].Handle]);
end;

function ContactItemKey(ATree: TTyCustomTreeView; ANode: PTyTreeNode): PtrInt;
var
  Item: TTyTreeNodeItem;
begin
  Result := 0;
  if ANode = nil then Exit;
  Item := ATree.NodeItem[ANode];
  if Item <> nil then Result := PtrInt(Item.Data);
end;

procedure TMessageForm.InitializeContacts;
begin
  ContactSearch.AccessibleName := rsSearchPeople;
  ContactList.AccessibleName := rsContactsName;
  ContactList.EmptyListMessage := rsContactNoResults;
  ContactMoreButton.AccessibleName := ContactMoreButton.Hint;
  FDirectorySelection := FirstConversation + 1;
  FDirectoryExpanded[csContacts] := True;
  FAlphabetExpanded := True;
  ContactMomentPhoto.Picture.Assign(FPhoto);
  ContactMomentPhoto.AccessibleName := PhotoTitle;
end;

procedure TMessageForm.ContactSearchChanged(Sender: TObject);
begin
  if (FSection = wsContacts) and not FUpdatingContacts then RefreshContacts;
end;

procedure TMessageForm.ContactSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and (ContactSearch.Text <> '') then
  begin
    ContactSearch.Text := '';
    Key := 0;
  end
  else if (Key in [VK_DOWN, VK_RETURN]) and (ContactList.Items.Count > 0) then
  begin
    if ContactList.CanFocus then ContactList.SetFocus;
    Key := 0;
  end;
end;

procedure TMessageForm.RefreshContacts;
var
  ID: TContactId;
  Section: TContactSection;
  Head, Alphabet, ParentItem, Preferred, FirstMatch: TTyTreeNodeItem;
  Included: array[TContactId] of Boolean;
  Query, SectionCaption, SearchText: string;

  function AddItem(AParent: TTyTreeNodeItem; const AText: string; AKey: PtrInt): TTyTreeNodeItem;
  begin
    Result := ContactList.Items.AddChild(AParent, AText);
    Result.Data := Pointer(AKey);
    if AKey = FDirectorySelection then Preferred := Result;
    if (AKey > 0) and (FirstMatch = nil) then FirstMatch := Result;
  end;

begin
  Query := UTF8LowerCase(Trim(ContactSearch.Text));
  FillChar(FDirectoryTotals, SizeOf(FDirectoryTotals), 0);
  for ID in DirectoryOrder do
  begin
    Section := SectionForContact(ID);
    SearchText := Contacts[ID].Name + ' ' + Contacts[ID].Handle + ' ' +
      FContactNotes[ID] + ' ' + ContactSectionCaption(Section);
    Included[ID] := ((ID <> LookupContact) or FAddedLookupContact) and Matches(Query, SearchText);
    if Included[ID] then Inc(FDirectoryTotals[Section]);
  end;

  Preferred := nil;
  FirstMatch := nil;
  FUpdatingContacts := True;
  try
    ContactList.Items.BeginUpdate;
    try
      ContactList.Items.Clear;
      for Section := Low(TContactSection) to High(TContactSection) do
      begin
        if (Query <> '') and (FDirectoryTotals[Section] = 0) then Continue;
        SectionCaption := ContactSectionCaption(Section);
        if Section <> csNewFriends then
          SectionCaption := Format('%s (%d)', [SectionCaption, FDirectoryTotals[Section]]);
        Head := AddItem(nil, SectionCaption, -1 - Ord(Section));
        Head.Expanded := (Query <> '') or FDirectoryExpanded[Section];
        ParentItem := Head;
        if (Section = csContacts) and (FDirectoryTotals[Section] > 0) then
        begin
          Alphabet := AddItem(Head, rsContactAlphabet, ContactAlphabetKey);
          Alphabet.Expanded := (Query <> '') or FAlphabetExpanded;
          ParentItem := Alphabet;
        end;
        for ID in DirectoryOrder do
          if Included[ID] and (SectionForContact(ID) = Section) then
            AddItem(ParentItem, Contacts[ID].Name, Ord(ID) + 1);
      end;
    finally
      ContactList.Items.EndUpdate;
    end;

    if Preferred = nil then Preferred := FirstMatch;
    if Preferred <> nil then
    begin
      ParentItem := Preferred.Parent;
      while ParentItem <> nil do
      begin
        if not ParentItem.Expanded then Preferred := ParentItem;
        ParentItem := ParentItem.Parent;
      end;
      ContactList.Selected := Preferred.Node;
      ContactList.FocusedNode := Preferred.Node;
      ContactList.ScrollIntoView(Preferred.Node);
    end;
  finally
    FUpdatingContacts := False;
  end;
  ContactChanged(ContactList, ContactList.Selected);
end;

procedure TMessageForm.ContactMeasureItem(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; var ANodeHeight: Integer);
var
  ItemKey: PtrInt;
begin
  ItemKey := ContactItemKey(Sender, Node);
  if ItemKey > 0 then ANodeHeight := Scale96ToForm(58)
  else if ItemKey = ContactAlphabetKey then ANodeHeight := Scale96ToForm(28)
  else ANodeHeight := Scale96ToForm(38);
end;

procedure TMessageForm.DrawContactItem(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect);
var
  Item: TTyTreeNodeItem;
  ItemKey: PtrInt;
  Section: TContactSection;
  ID: TContactId;
  Painter: TTyPainter;
  Bounds: TRect;
  AvatarStyle: TTyStyleSet;
  DefaultInk, MutedInk: TTyColor;
  X, W, H: Integer;
  Secondary: string;
begin
  if Node = nil then Exit;
  Item := Sender.NodeItem[Node];
  if Item = nil then Exit;
  ItemKey := PtrInt(Item.Data);
  DefaultInk := Controller.Model.ResolveStyle('TyTreeView', 'contact-list', []).TextColor;
  MutedInk := Controller.Model.ResolveColorToken('--muted', DefaultInk);
  Painter := TTyPainter.Create;
  try
    Painter.BeginPaint(ACanvas, ACellRect, Sender.Font.PixelsPerInch);
    W := ACellRect.Right - ACellRect.Left;
    H := ACellRect.Bottom - ACellRect.Top;
    X := Painter.Scale(25 + Item.Level * ContactList.Indent);
    if ItemKey > 0 then
    begin
      ID := TContactId(ItemKey - 1);
      AvatarStyle := TyDefaultController.Model.ResolveStyle('TyLabel', 'avatar-' + Contacts[ID].Tone, []);
      Bounds := Rect(X, (H - Painter.Scale(35)) div 2, X + Painter.Scale(35),
        (H + Painter.Scale(35)) div 2);
      Painter.FillBackground(Bounds, AvatarStyle.Background, 8);
      Painter.DrawText(Bounds, Contacts[ID].Monogram, 'Segoe UI', 12, 700,
        AvatarStyle.TextColor, taCenter, tlCenter, False);
      Inc(X, Painter.Scale(47));
      Secondary := Contacts[ID].Handle;
      if FContactNotes[ID] <> '' then Secondary := FContactNotes[ID];
      Painter.DrawText(Rect(X, Painter.Scale(8), W - Painter.Scale(14), Painter.Scale(31)),
        Contacts[ID].Name, 'Segoe UI', 11, 600, DefaultInk, taLeftJustify, tlCenter, True);
      Painter.DrawText(Rect(X, Painter.Scale(30), W - Painter.Scale(14), Painter.Scale(50)),
        Secondary, 'Segoe UI', 10, 400, MutedInk, taLeftJustify, tlCenter, True);
    end
    else if ItemKey = ContactAlphabetKey then
      Painter.DrawText(Rect(X, 0, W - Painter.Scale(14), H), rsContactAlphabet,
        'Segoe UI', 10, 600, MutedInk, taLeftJustify, tlCenter, False)
    else if ItemKey < 0 then
    begin
      Section := TContactSection(-ItemKey - 1);
      Painter.DrawText(Rect(X, 0, W - Painter.Scale(43), H), ContactSectionCaption(Section),
        'Segoe UI', 11, 600, DefaultInk, taLeftJustify, tlCenter, True);
      if Section <> csNewFriends then
        Painter.DrawText(Rect(W - Painter.Scale(42), 0, W - Painter.Scale(16), H),
          IntToStr(FDirectoryTotals[Section]), 'Segoe UI', 10, 400, MutedInk,
          taRightJustify, tlCenter, False);
    end;
    Painter.EndPaint;
  finally
    Painter.Free;
  end;
end;

procedure TMessageForm.ContactExpansionChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
var
  ItemKey: PtrInt;
begin
  if FUpdatingContacts or (Trim(ContactSearch.Text) <> '') then Exit;
  ItemKey := ContactItemKey(Sender, Node);
  if ItemKey = ContactAlphabetKey then FAlphabetExpanded := Sender.Expanded[Node]
  else if ItemKey < 0 then FDirectoryExpanded[TContactSection(-ItemKey - 1)] := Sender.Expanded[Node];
end;

procedure TMessageForm.ContactChanged(Sender: TTyCustomTreeView; Node: PTyTreeNode);
var
  ItemKey: PtrInt;
begin
  if FUpdatingContacts then Exit;
  ItemKey := ContactItemKey(Sender, Node);
  if ItemKey = 0 then
  begin
    ShowContactOverview(rsContactNoResults, rsContactSearchPrompt, False);
    Exit;
  end;
  FDirectorySelection := ItemKey;
  if ItemKey > 0 then
  begin
    FContact := TContactId(ItemKey - 1);
    RefreshContactDetails;
  end
  else if ItemKey = ContactAlphabetKey then ShowContactSection(csContacts)
  else ShowContactSection(TContactSection(-ItemKey - 1));
end;

procedure TMessageForm.ContactNodeClick(Sender: TTyCustomTreeView; Node: PTyTreeNode);
begin
  if ContactItemKey(Sender, Node) = -1 - Ord(csNewFriends) then ManageContactsClick(Sender);
end;

procedure TMessageForm.ContactKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Node: PTyTreeNode;
  Item: TTyTreeNodeItem;
begin
  if Key <> VK_RETURN then Exit;
  Node := ContactList.FocusedNode;
  if Node = nil then Exit;
  Item := ContactList.NodeItem[Node];
  if Item = nil then Exit;
  if ContactItemKey(ContactList, Node) = -1 - Ord(csNewFriends) then ManageContactsClick(Sender)
  else if Item.HasChildren then ContactList.Expanded[Node] := not ContactList.Expanded[Node]
  else ContactChanged(ContactList, Node);
  Key := 0;
end;

procedure TMessageForm.ShowContactSection(ASection: TContactSection);
var
  Description: string;
begin
  case ASection of
    csNewFriends: Description := rsContactFindFriends;
    csGroups: Description := rsContactChooseGroup;
    csServices: Description := rsContactChooseService;
    csOrgContacts: Description := rsContactEmptyOrgContacts;
    csMyOrganizations: Description := rsContactEmptyOrganizations;
    csContacts: Description := rsContactChoosePerson;
  end;
  ShowContactOverview(ContactSectionCaption(ASection), Description, ASection = csNewFriends);
end;

procedure TMessageForm.ShowContactOverview(const ATitle, AText: string; ACanAdd: Boolean);
begin
  ContactScroll.ScrollTo(0, 0);
  ContactOverviewTitle.Caption := PlainCaption(ATitle);
  ContactOverviewText.Caption := PlainCaption(AText);
  ContactOverviewAction.Visible := ACanAdd;
  ContactProfile.Visible := False;
  ContactOverview.Visible := True;
  ContactContent.Height := ContactOverview.Top + ContactOverview.Height + Scale96ToForm(24);
  ContactContentResize(ContactContent);
  ContactScroll.UpdateScrollRange;
end;

procedure TMessageForm.ContactContentResize(Sender: TObject);
var
  ProfileWidth, Inset, Gap, ActionWidth, ActionStart: Integer;
begin
  Inset := Scale96ToForm(24);
  ProfileWidth := Max(1, Min(Scale96ToForm(458), ContactContent.ClientWidth - 2 * Inset));
  ContactProfile.Width := ProfileWidth;
  ContactOverview.Width := ProfileWidth;
  ContactProfile.Left := (ContactContent.ClientWidth - ProfileWidth) div 2;
  ContactOverview.Left := ContactProfile.Left;
  if ContactMomentSummary.Hint <> '' then
    SetFittedCaption(ContactMomentSummary, ContactMomentSummary.Hint);
  ContactServiceButton.Left := Max(0, (ProfileWidth - ContactServiceButton.Width) div 2);
  if not ContactVoiceButton.Visible then
  begin
    StartChatButton.Left := Max(0, (ProfileWidth - StartChatButton.Width) div 2);
    Exit;
  end;
  Gap := Scale96ToForm(13);
  ActionWidth := StartChatButton.Width + ContactVoiceButton.Width + ContactVideoButton.Width + 2 * Gap;
  ActionStart := Max(0, (ProfileWidth - ActionWidth) div 2);
  StartChatButton.Left := ActionStart;
  ContactVoiceButton.Left := StartChatButton.Left + StartChatButton.Width + Gap;
  ContactVideoButton.Left := ContactVoiceButton.Left + ContactVoiceButton.Width + Gap;
end;

function TMessageForm.LatestContactMoment: Integer;
var
  ID: TMomentId;
begin
  for ID := Low(TMomentId) to High(TMomentId) do
    if Moments[ID].Author = FContact then Exit(ID);
  Result := -1;
end;

procedure TMessageForm.RefreshContactDetails;
var
  Entry: TContact;
  MomentSummary: string;
  IsPerson, IsService, HasMoment: Boolean;
  MomentIndex, NewHeight: Integer;
begin
  Entry := Contacts[FContact];
  IsPerson := Entry.Kind = ckPerson;
  IsService := Entry.Kind = ckService;
  ContactScroll.ScrollTo(0, 0);
  ContactAvatar.Caption := Entry.Monogram;
  ContactAvatar.StyleClass := 'avatar-' + Entry.Tone;
  ContactName.Caption := PlainCaption(Entry.Name);
  ContactHandle.Caption := PlainCaption(ContactIdentity(FContact));
  ContactDetail.Caption := PlainCaption(Entry.Detail);
  ContactSourceValue.Caption := PlainCaption(Entry.Source);
  ContactAddedValue.Caption := Entry.AddedOn;

  ContactFriendSection.Visible := IsPerson;
  ContactMomentsSection.Visible := IsPerson;
  ContactVoiceButton.Visible := IsPerson;
  ContactVideoButton.Visible := IsPerson;
  StartChatButton.Visible := not IsService;
  ContactServiceButton.Visible := IsService;
  SetContactProfileValues;

  MomentIndex := LatestContactMoment;
  HasMoment := IsPerson and not FContactRestricted[FContact] and (MomentIndex >= 0);
  ContactMomentsButton.Enabled := HasMoment;
  ContactMomentPhoto.Visible := HasMoment and Moments[MomentIndex].HasPhotos and ContactMomentPhoto.HasGraphic;
  if ContactMomentPhoto.Visible then ContactMomentSummary.Left := Scale96ToForm(76)
  else ContactMomentSummary.Left := Scale96ToForm(1);
  StretchRight(ContactMomentSummary, 104);
  if FContactRestricted[FContact] then MomentSummary := rsContactHiddenMoments
  else if HasMoment then MomentSummary := Moments[MomentIndex].Text
  else MomentSummary := rsContactNoMoments;
  SetFittedCaption(ContactMomentSummary, MomentSummary);

  NewHeight := ContactHero.Height + ContactMore.Height + ContactActions.Height;
  if IsPerson then Inc(NewHeight, ContactFriendSection.Height + ContactMomentsSection.Height);
  ContactProfile.Height := NewHeight;
  ContactOverview.Visible := False;
  ContactProfile.Visible := True;
  ContactContent.Height := ContactProfile.Top + NewHeight + Scale96ToForm(24);
  ContactContentResize(ContactContent);
  ContactScroll.UpdateScrollRange;
end;

procedure TMessageForm.SetContactProfileValues;
begin
  if FContactNotes[FContact] = '' then ContactNoteButton.Caption := rsContactNoNote
  else ContactNoteButton.Caption := PlainCaption(FContactNotes[FContact]);
  if FContactRestricted[FContact] then ContactPermissionsButton.Caption := rsContactChatOnly
  else ContactPermissionsButton.Caption := rsContactAllowMoments;
end;

procedure TMessageForm.ManageContactsClick(Sender: TObject);
begin
  Application.QueueAsyncCall(@OpenContactLookup, 0);
end;

procedure TMessageForm.OpenContactLookup(AData: PtrInt);
var
  Dialog: TMessageContactDialog;
  Added: Boolean;
begin
  Dialog := TMessageContactDialog.Create(Self);
  try
    Added := Dialog.AddContact(FAddedLookupContact);
  finally
    Dialog.Free;
  end;
  if not Added then Exit;
  FAddedLookupContact := True;
  Contacts[LookupContact].AddedOn := FormatDateTime('yyyy-mm-dd', Date);
  FDirectoryExpanded[csContacts] := True;
  FAlphabetExpanded := True;
  FDirectorySelection := LookupContact + 1;
  FUpdatingContacts := True;
  try
    ContactSearch.Text := '';
  finally
    FUpdatingContacts := False;
  end;
  RefreshContacts;
end;

procedure TMessageForm.ContactNoteClick(Sender: TObject);
var
  Dialog: TMessageContactDialog;
  EditedNote: string;
begin
  Dialog := TMessageContactDialog.Create(Self);
  try
    if not Dialog.EditNote(Contacts[FContact].Name, FContactNotes[FContact], EditedNote) then Exit;
    FContactNotes[FContact] := EditedNote;
  finally
    Dialog.Free;
  end;
  RefreshContacts;
end;

procedure TMessageForm.ContactPermissionsClick(Sender: TObject);
var
  Dialog: TMessageContactDialog;
  Restricted: Boolean;
begin
  Dialog := TMessageContactDialog.Create(Self);
  try
    if not Dialog.EditPermissions(Contacts[FContact].Name, FContactRestricted[FContact], Restricted) then Exit;
    FContactRestricted[FContact] := Restricted;
  finally
    Dialog.Free;
  end;
  RefreshContactDetails;
end;

procedure TMessageForm.ContactMoreClick(Sender: TObject);
var
  Dialog: TMessageContactDialog;
  ID: TContactId;
  Shared, Note: string;
  OpenChat: Boolean;
begin
  Shared := '';
  for ID in Contacts[FContact].SharedGroups do
  begin
    if Shared <> '' then Shared := Shared + ', ';
    Shared := Shared + Contacts[ID].Name;
  end;
  if Shared = '' then Shared := rsContactNoGroups;
  Note := FContactNotes[FContact];
  if Note = '' then Note := rsContactNoValue;
  Dialog := TMessageContactDialog.Create(Self);
  try
    OpenChat := Dialog.OpenProfile(Contacts[FContact], ContactIdentity(FContact), Note, Shared);
  finally
    Dialog.Free;
  end;
  if OpenChat then StartChat(Sender);
end;

procedure TMessageForm.ContactMomentsClick(Sender: TObject);
var
  MomentIndex: Integer;
begin
  MomentIndex := LatestContactMoment;
  if FContactRestricted[FContact] or (MomentIndex < 0) then Exit;
  ShowNotice(Contacts[FContact].Name + MetadataSeparator + DiscoverMoments.Caption,
    Moments[MomentIndex].Text + LineEnding + LineEnding + Moments[MomentIndex].Time);
end;

procedure TMessageForm.ContactVoiceClick(Sender: TObject);
begin
  ShowNotice(Format(rsContactVoiceTitle, [Contacts[FContact].Name]), rsContactVoiceText);
end;

procedure TMessageForm.ContactVideoClick(Sender: TObject);
var
  Dialog: TMessagePreviewForm;
begin
  Dialog := TMessagePreviewForm.Create(Self);
  try
    Dialog.ShowPhoto(Format(rsContactVideoTitle, [Contacts[FContact].Name]), rsContactVideoText, FPhoto);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TMessageForm.ContactServiceClick(Sender: TObject);
var
  UpdateText: string;
begin
  if FContact = TrailServiceContact then UpdateText := rsContactTrailServiceUpdate
  else UpdateText := rsContactLibraryUpdate;
  ShowNotice(Contacts[FContact].Name, UpdateText);
end;

procedure TMessageForm.ShowChatContact(Sender: TObject);
begin
  FContact := FChat;
  FDirectorySelection := Ord(FContact) + 1;
  FDirectoryExpanded[SectionForContact(FContact)] := True;
  FAlphabetExpanded := True;
  ContactSearch.Text := '';
  SetSection(wsContacts);
end;

procedure TMessageForm.StartChat(Sender: TObject);
begin
  if Contacts[FContact].Kind = ckService then Exit;
  FChatQuery := '';
  SetSection(wsChat);
  SelectChat(FContact);
  if Visible and Composer.CanFocus then Composer.SetFocus;
end;

procedure TMessageForm.SessionClick(Sender: TObject);
begin
  SelectChat(TContactId(TControl(Sender).Tag));
end;

procedure TMessageForm.SelectChat(AChat: TContactId);
begin
  FChat := AChat;
  if not FSessions[AChat].InRecents then
  begin
    FSessions[AChat].InRecents := True;
    PromoteChat(AChat);
  end;
  FSessions[AChat].Unread := 0;
  ChatAvatar.Caption := Contacts[AChat].Monogram;
  ChatAvatar.StyleClass := 'avatar-' + Contacts[AChat].Tone;
  ChatName.Caption := Contacts[AChat].Name;
  ChatHandle.Caption := Contacts[AChat].Handle;
  FRestoringDraft := True;
  try
    Composer.Text := FSessions[AChat].Draft;
  finally
    FRestoringDraft := False;
  end;
  SendButton.Enabled := Trim(Composer.Text) <> '';
  RefreshSessions;
  RefreshThread;
end;

procedure TMessageForm.AddMessage(AChat: TContactId; AKind: TMessageKind;
  AOutgoing: Boolean; const AText: string);
var
  Index: Integer;
begin
  Index := Length(FSessions[AChat].Messages);
  SetLength(FSessions[AChat].Messages, Index + 1);
  FSessions[AChat].Messages[Index].Kind := AKind;
  FSessions[AChat].Messages[Index].Outgoing := AOutgoing;
  FSessions[AChat].Messages[Index].Text := AText;
end;

procedure TMessageForm.PromoteChat(AChat: TContactId);
var
  Index: Integer;
begin
  Index := Low(TContactId);
  while FSessionOrder[Index] <> AChat do Inc(Index);
  while Index > Low(TContactId) do
  begin
    FSessionOrder[Index] := FSessionOrder[Index - 1];
    Dec(Index);
  end;
  FSessionOrder[Low(TContactId)] := AChat;
end;

procedure TMessageForm.ComposerChanged(Sender: TObject);
begin
  if FRestoringDraft then Exit;
  FSessions[FChat].Draft := Composer.Text;
  if SendButton <> nil then SendButton.Enabled := Trim(Composer.Text) <> '';
end;

procedure TMessageForm.ComposerKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    SendClick(Sender);
  end;
end;

procedure TMessageForm.SendClick(Sender: TObject);
var
  MessageText: string;
begin
  MessageText := Trim(Composer.Text);
  if MessageText = '' then Exit;
  AddMessage(FChat, mkText, True, MessageText);
  FSessions[FChat].Preview := MessageText;
  FSessions[FChat].Time := FormatDateTime('hh:nn', Now);
  Composer.Text := '';
  PromoteChat(FChat);
  RefreshSessions;
  RefreshThread;
  if Visible and Composer.CanFocus then Composer.SetFocus;
end;

procedure TMessageForm.RefreshThread;
var
  DateLabel: TTyLabel;
  Heading: string;
  Message: TMessage;
  Y: Integer;
begin
  ClearStack(ChatScroll, ChatStack);
  if FChat = FirstConversation then Heading := rsOpeningTime
  else Heading := SessionSeeds[FChat].Time;
  DateLabel := NewLabel(ChatStack, Heading, 'small', 24, 12, 200, 20);
  DateLabel.Alignment := taCenter;
  StretchRight(DateLabel, 24);
  Y := ChatStack.Scale96ToForm(43);
  for Message in FSessions[FChat].Messages do AppendMessage(Message, Y);
  ChatStack.Height := Y + ChatStack.Scale96ToForm(14);
  ChatScroll.UpdateScrollRange;
  ChatScroll.ScrollTo(0, ChatStack.Height);
end;

procedure TMessageForm.AppendMessage(const AMessage: TMessage; var ATop: Integer);
var
  Row, Bubble: TTyPanel;
  Avatar, TextLabel, Meta: TTyLabel;
  Photo: TTyImage;
  FileButton: TTyButton;
  PhotoButton: TTyGlyphButton;
  FileGlyph: TTyCharImage;
  TextWidth, TextHeight, BubbleWidth, Pad: Integer;
begin
  Row := NewPanel(ChatStack, '');
  StretchRow(ChatStack, Row, 0, ATop, 34);
  if AMessage.Outgoing then
  begin
    Avatar := NewAvatar(Row, Me, 'me', 0, 2, 30);
    AnchorRight(Avatar, 24);
  end
  else
    NewAvatar(Row, Contacts[FChat].Monogram, Contacts[FChat].Tone, 24, 2, 30);

  case AMessage.Kind of
    mkText:
      begin
        if AMessage.Outgoing then Bubble := NewPanel(Row, 'outgoing')
        else Bubble := NewPanel(Row, 'incoming');
        TextLabel := NewLabel(Bubble, AMessage.Text, '', 12, 6, 200, 22, True);
        if AMessage.Outgoing then TextLabel.StyleClass := 'outgoing-text';
        TextLabel.Layout := tlTop;
        Pad := TextLabel.Scale96ToForm(12);
        TextLabel.MeasureCaption(TextLabel.Font.PixelsPerInch, 0, TextWidth, TextHeight);
        BubbleWidth := EnsureRange(TextWidth + Pad * 2,
          Bubble.Scale96ToForm(64), Bubble.Scale96ToForm(366));
        TextLabel.MeasureCaption(TextLabel.Font.PixelsPerInch, BubbleWidth - Pad * 2,
          TextWidth, TextHeight);
        TextLabel.Width := BubbleWidth - Pad * 2;
        TextLabel.Height := TextHeight;
        Bubble.SetBounds(Bubble.Scale96ToForm(64), 0, BubbleWidth,
          Max(Bubble.Scale96ToForm(34), TextHeight + Bubble.Scale96ToForm(12)));
        if AMessage.Outgoing then AnchorRight(Bubble, 64);
        Row.Height := Bubble.Height;
      end;
    mkPhoto:
      begin
        Photo := NewPhoto(Row, FPhoto, 64, 0, 274, 146);
        Photo.Tag := Ord(fiPhoto);
        Photo.Cursor := crHandPoint;
        Photo.OnClick := @OpenFavoriteClick;
        PhotoButton := NewCommand(Row, PhotoTitle, 'image', 'link',
          64, 148, 150, 26, @OpenFavoriteClick);
        PhotoButton.Alignment := taLeftJustify;
        PhotoButton.GlyphSize := 13;
        PhotoButton.Tag := Ord(fiPhoto);
        Row.Height := Row.Scale96ToForm(174);
      end;
    mkFile:
      begin
        FileButton := TTyButton.Create(Row);
        FileButton.Parent := Row;
        FileButton.StyleClass := 'attachment';
        FileButton.AccessibleName := AMessage.Text;
        FileButton.Tag := Ord(fiFile);
        FileButton.Cursor := crHandPoint;
        FileButton.OnClick := @OpenFavoriteClick;
        Place(FileButton, 64, 0, 274, 60);
        FileGlyph := NewIcon(FileButton, 'file-text', 'document', 12, 11, 36, 36, 22);
        FileGlyph.Tag := Ord(fiFile);
        FileGlyph.Cursor := crHandPoint;
        FileGlyph.OnClick := @OpenFavoriteClick;
        TextLabel := NewLabel(FileButton, AMessage.Text, 'name', 59, 10, 200, 21);
        TextLabel.Tag := Ord(fiFile);
        TextLabel.Cursor := crHandPoint;
        TextLabel.OnClick := @OpenFavoriteClick;
        Meta := NewLabel(FileButton, rsPDFInfo, 'small', 59, 33, 200, 17);
        Meta.Tag := Ord(fiFile);
        Meta.Cursor := crHandPoint;
        Meta.OnClick := @OpenFavoriteClick;
        Row.Height := Row.Scale96ToForm(60);
      end;
  end;
  Inc(ATop, Row.Height + Row.Scale96ToForm(11));
end;

procedure TMessageForm.FavoriteFilterClick(Sender: TObject);
begin
  FFavoriteCategory := TFavoriteCategory(TControl(Sender).Tag);
  SetNoteEditor(False);
end;

procedure TMessageForm.FavoriteSearchChanged(Sender: TObject);
begin
  if FSection = wsFavorites then SetNoteEditor(False);
end;

procedure TMessageForm.SetNoteEditor(AEditing: Boolean);
begin
  FFavoriteEditing := AEditing;
  RefreshFavorites;
end;

procedure TMessageForm.FavoriteWriteNoteClick(Sender: TObject);
begin
  SetNoteEditor(True);
  if FavoriteNoteMemo.CanFocus then FavoriteNoteMemo.SetFocus;
end;

procedure TMessageForm.FavoriteNoteChanged(Sender: TObject);
begin
  FavoriteNoteSave.Enabled := Trim(FavoriteNoteMemo.Text) <> '';
end;

procedure TMessageForm.FavoriteNoteCancelClick(Sender: TObject);
begin
  FavoriteNoteMemo.Text := '';
  SetNoteEditor(False);
end;

procedure TMessageForm.FavoriteNoteSaveClick(Sender: TObject);
var
  NewIndex, NewLine: SizeInt;
  NoteText, NoteTitle: string;
begin
  NoteText := Trim(FavoriteNoteMemo.Text);
  if (not FFavoriteEditing) or (NoteText = '') then Exit;
  NewLine := Pos(#10, NoteText);
  if NewLine > 0 then NoteTitle := Trim(Copy(NoteText, 1, NewLine - 1))
  else NoteTitle := NoteText;
  if UTF8Length(NoteTitle) > 64 then NoteTitle := UTF8Copy(NoteTitle, 1, 61) + NoteEllipsis;
  NewIndex := Length(FFavoriteItems);
  SetLength(FFavoriteItems, NewIndex + 1);
  FFavoriteItems[NewIndex] := Favorite(fcNote, NoteTitle, PreviewOf(NoteText),
    rsPersonalNote, rsSavedToday, 'notebook-pen', NoteText);
  FavoriteNoteMemo.Text := '';
  FFavoriteCategory := fcNote;
  FavoriteSearch.Text := '';
  SetNoteEditor(False);
end;

procedure TMessageForm.RefreshFavorites;
var
  Category: TFavoriteCategory;
  Index, Count: SizeInt;
  Y: Integer;
  Query: string;

  procedure AppendIfMatched(AIndex: SizeInt);
  var
    Item: TFavorite;
  begin
    Item := FFavoriteItems[AIndex];
    if not Item.Saved then Exit;
    if (FFavoriteCategory <> fcAll) and (FFavoriteCategory <> fcRecent) and
      (Item.Category <> FFavoriteCategory) then Exit;
    if not Matches(Query, Item.Title + ' ' + Item.Summary + ' ' + Item.Source +
      ' ' + Item.Content) then Exit;
    BuildFavoriteRow(AIndex, Y);
    Inc(Count);
  end;

begin
  for Category := Low(TFavoriteCategory) to High(TFavoriteCategory) do
    FFavoriteFilters[Category].Down := Category = FFavoriteCategory;
  FavoriteScroll.Visible := not FFavoriteEditing;
  FavoriteNoteEditor.Visible := FFavoriteEditing;
  FavoritesHeaderSubtitle.Visible := not FFavoriteEditing;
  if FFavoriteEditing then
  begin
    FavoritesHeaderTitle.Caption := FavoriteWriteNote.Caption;
    Exit;
  end;

  FavoritesHeaderTitle.Caption := FFavoriteFilters[FFavoriteCategory].Caption;
  Query := UTF8LowerCase(Trim(FavoriteSearch.Text));
  ClearStack(FavoriteScroll, FavoriteStack);
  Y := FavoriteStack.Scale96ToForm(16);
  Count := 0;
  if FFavoriteCategory = fcRecent then
    for Index in FFavoriteRecent do AppendIfMatched(Index)
  else
    for Index := 0 to High(FFavoriteItems) do AppendIfMatched(Index);
  FavoritesHeaderSubtitle.Caption := Format(rsSavedCount, [Count]);
  FavoriteEmpty.Visible := Count = 0;
  if Query <> '' then FavoriteEmpty.Caption := rsNoFavoriteMatches
  else if FFavoriteCategory = fcRecent then FavoriteEmpty.Caption := rsNoRecentFavorites
  else FavoriteEmpty.Caption := rsNothingSaved;
  FavoriteStack.Height := Y;
  FavoriteContent.Height := Max(Y, FavoriteContent.Scale96ToForm(60));
  FavoriteScroll.UpdateScrollRange;
end;

procedure TMessageForm.BuildFavoriteRow(AIndex: SizeInt; var ATop: Integer);
var
  Item: TFavorite;
  Row: TTyButton;
  Thumb: TTyPanel;
  RowGlyph: TTyCharImage;
  Photo: TTyImage;

  procedure AddText(const AValue, AStyle: string; ATop, AHeight, ARight: Integer);
  var
    Text: TTyLabel;
  begin
    Text := NewLabel(Row, AValue, AStyle, 15, ATop, 260, AHeight);
    StretchRight(Text, ARight);
    SetFittedCaption(Text, AValue);
    MarkInteractive(Text, AIndex);
    Text.OnClick := @OpenFavoriteClick;
  end;

begin
  Item := FFavoriteItems[AIndex];
  Row := TTyButton.Create(FavoriteStack);
  Row.Parent := FavoriteStack;
  Row.StyleClass := 'saved-row';
  Row.AccessibleName := Item.Title;
  Row.TabStop := True;
  MarkInteractive(Row, AIndex);
  Row.OnClick := @OpenFavoriteClick;
  if Item.Category = fcPhoto then
  begin
    StretchRow(FavoriteStack, Row, WorkspaceInset, ATop, 178);
    Photo := NewPhoto(Row, FPhoto, 15, 12, 208, 112);
    MarkInteractive(Photo, AIndex);
    Photo.OnClick := @OpenFavoriteClick;
    AddText(Item.Title, 'row-title', 127, 22, 54);
    AddText(Item.Source + MetadataSeparator + Item.SavedAt, 'metadata', 149, 21, 54);
    RowGlyph := NewIcon(Row, 'chevron-right', 'accent', 0, 131, 28, 27, 16);
    AnchorRight(RowGlyph, 13);
  end
  else
  begin
    StretchRow(FavoriteStack, Row, WorkspaceInset, ATop, 96);
    AddText(Item.Title, 'row-title', 10, 27, 98);
    AddText(Item.Summary, '', 38, 21, 98);
    AddText(Item.Source + MetadataSeparator + Item.SavedAt, 'metadata', 64, 19, 98);
    Thumb := NewPanel(Row, 'document-thumb');
    Place(Thumb, 0, 13, 67, 70);
    AnchorRight(Thumb, 14);
    MarkInteractive(Thumb, AIndex);
    Thumb.OnClick := @OpenFavoriteClick;
    RowGlyph := NewIcon(Thumb, Item.Glyph, 'document', 13, 15, 41, 40, 26);
  end;
  MarkInteractive(RowGlyph, AIndex);
  RowGlyph.OnClick := @OpenFavoriteClick;
  Inc(ATop, Row.Height + Row.Scale96ToForm(9));
end;

procedure TMessageForm.OpenFavoriteClick(Sender: TObject);
begin
  { Refreshing the list can free the control that opened the preview. }
  Application.QueueAsyncCall(@ShowFavorite, TControl(Sender).Tag);
end;

procedure TMessageForm.ShowFavorite(AItemIndex: PtrInt);
var
  Dialog: TMessagePreviewForm;
  Answer: TModalResult;
begin
  if (AItemIndex < 0) or (AItemIndex >= Length(FFavoriteItems)) then Exit;
  if FFavoriteItems[AItemIndex].Saved then PromoteIndex(FFavoriteRecent, AItemIndex);
  Dialog := TMessagePreviewForm.Create(Self);
  try
    Dialog.ShowFavorite(FFavoriteItems[AItemIndex], FPhoto);
    Answer := Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
  if Answer = mrRetry then
  begin
    FFavoriteItems[AItemIndex].Saved := not FFavoriteItems[AItemIndex].Saved;
    if FFavoriteItems[AItemIndex].Saved then PromoteIndex(FFavoriteRecent, AItemIndex);
  end;
  if (FSection = wsFavorites) and
    ((Answer = mrRetry) or (FFavoriteCategory = fcRecent)) then RefreshFavorites;
  if Answer = mrYes then SaveFile;
end;

procedure TMessageForm.ShowNotice(const ATitle, AText: string);
var
  Dialog: TMessagePreviewForm;
begin
  Dialog := TMessagePreviewForm.Create(Self);
  try
    Dialog.ShowText(ATitle, AText);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TMessageForm.SaveFile;
var
  Source: string;
begin
  Source := AssetPath('hillside-walk.pdf');
  if Source = '' then
  begin
    ShowNotice(rsFileUnavailable, rsMissingAttachment);
    Exit;
  end;
  SaveAttachmentDialog.FileName := FileTitle;
  if not SaveAttachmentDialog.Execute then Exit;
  if CompareFilenames(Source, ExpandFileNameUTF8(SaveAttachmentDialog.FileName)) = 0 then Exit;
  if not CopyFile(Source, SaveAttachmentDialog.FileName) then
    ShowNotice(rsSaveFailed, rsSaveFailureDetails);
end;

procedure TMessageForm.InitializeDiscover;
begin
  DiscoverPages.TabHeight := 0;
  FDiscoverSection := dsMoments;
  FDiscoverFilters[dsMoments] := DiscoverMoments;
  FDiscoverFilters[dsChannels] := DiscoverChannels;
  FDiscoverFilters[dsSearch] := DiscoverSearch;
  FDiscoverFilters[dsGames] := DiscoverGames;
  FDiscoverFilters[dsMiniApps] := DiscoverMiniApps;
  FDiscoverPages[dsMoments] := MomentsPage;
  FDiscoverPages[dsChannels] := ChannelsPage;
  FDiscoverPages[dsSearch] := DiscoverSearchPage;
  FDiscoverPages[dsGames] := GamesPage;
  FDiscoverPages[dsMiniApps] := MiniAppsPage;
  FChannelTabs[ctLive] := ChannelLive;
  FChannelTabs[ctFollowing] := ChannelFollowing;
  FChannelTabs[ctFriends] := ChannelFriends;
  FChannelTabs[ctForYou] := ChannelForYou;
  FChannelTab := ctForYou;
  FForYouChannel := ciTrail;
  FChannelActive := -1;
  FChannelFrame := -1;
  FChannelFollowed[ciMorning] := True;
  FGameChoices[0] := GameChoice0;
  FGameChoices[1] := GameChoice1;
  FGameChoices[2] := GameChoice2;
  FavoriteSearch.AccessibleName := FavoriteSearch.TextHint;
  FavoriteNoteMemo.AccessibleName := FavoriteWriteNote.Caption;
  DiscoverSearchEdit.AccessibleName := DiscoverSearchEdit.TextHint;
  ChannelProgress.AccessibleName := rsPlaybackProgress;
  MomentProfileName.Caption := rsAccountName;
  MomentProfileAvatar.Caption := Me;
  MomentCover.AccessibleName := PhotoTitle;
  GamePhoto.AccessibleName := PhotoTitle;
  GamePhoto.Picture.Assign(FPhoto);
  MomentCoverMissing.Visible := FSourcePhoto = nil;
  MomentCoverResize(MomentCover);
end;

procedure TMessageForm.LoadPhotoPreviews(const APath: string);
var
  Index, W, H, Edge, X, Y, FrameWidth, FrameHeight: Integer;
begin
  FPhoto := TPicture.Create;
  for Index := Low(FMomentPhotos) to High(FMomentPhotos) do
  begin
    FMomentPhotos[Index] := TPicture.Create;
    FChannelFrames[Index] := TPicture.Create;
  end;
  if APath = '' then Exit;
  FPhoto.LoadFromFile(APath);
  FSourcePhoto := TBGRABitmap.Create(APath);
  W := FSourcePhoto.Width;
  H := FSourcePhoto.Height;
  Edge := Min(W div 3, H div 2);
  if Edge < 1 then Exit;
  for Index := Low(FMomentPhotos) to High(FMomentPhotos) do
  begin
    X := (W - Edge) * (Index + 1) div 4;
    Y := (H - Edge) * (3 - Index) div 4;
    if Index = 1 then Y := (H - Edge) * 3 div 4;
    AssignPhotoPart(FSourcePhoto, FMomentPhotos[Index], Rect(X, Y, X + Edge, Y + Edge));
  end;
  FrameWidth := W * 3 div 4;
  FrameHeight := Min(H, FrameWidth * 9 div 16);
  for Index := Low(FChannelFrames) to High(FChannelFrames) do
  begin
    X := (W - FrameWidth) * Index div 2;
    Y := (H - FrameHeight) * (Index + 2) div 4;
    AssignPhotoPart(FSourcePhoto, FChannelFrames[Index], Rect(X, Y,
      X + FrameWidth, Y + FrameHeight));
  end;
end;

procedure TMessageForm.DiscoverFilterClick(Sender: TObject);
begin
  SetDiscoverSection(TDiscoverSection(TControl(Sender).Tag));
end;

procedure TMessageForm.SetDiscoverSection(ASection: TDiscoverSection);
var
  Section: TDiscoverSection;
begin
  if (FDiscoverSection = dsChannels) and (ASection <> dsChannels) then PauseChannel;
  FDiscoverSection := ASection;
  for Section := Low(TDiscoverSection) to High(TDiscoverSection) do
    FDiscoverFilters[Section].Down := Section = ASection;
  DiscoverPages.ActivePage := FDiscoverPages[ASection];
  DiscoverHeaderTitle.Caption := FDiscoverFilters[ASection].Caption;
  case ASection of
    dsMoments: if MomentStack.ControlCount = 0 then BuildMoments;
    dsChannels: RefreshChannels;
    dsSearch: RefreshDiscoverResults;
    dsGames: if GameStack.ControlCount = 0 then BuildGames;
    dsMiniApps: RefreshMiniApps;
  end;
end;

procedure TMessageForm.MomentCoverResize(Sender: TObject);
var
  SourceWidth, SourceHeight, CropWidth, CropHeight, X, Y: Integer;
begin
  if (FSourcePhoto = nil) or (MomentCover.Width < 1) or (MomentCover.Height < 1) then Exit;
  SourceWidth := FSourcePhoto.Width;
  SourceHeight := FSourcePhoto.Height;
  CropWidth := Min(SourceWidth, SourceHeight * MomentCover.Width div MomentCover.Height);
  CropHeight := Min(SourceHeight, SourceWidth * MomentCover.Height div MomentCover.Width);
  if (CropWidth < 1) or (CropHeight < 1) then Exit;
  X := (SourceWidth - CropWidth) div 2;
  Y := EnsureRange(SourceHeight * 58 div 100 - CropHeight div 2, 0, SourceHeight - CropHeight);
  AssignPhotoPart(FSourcePhoto, MomentCover.Picture, Rect(X, Y, X + CropWidth, Y + CropHeight));
end;

procedure TMessageForm.BuildMoments;
var
  ID: TMomentId;
  Post: TMoment;
  Card, Photos: TTyPanel;
  Button: TTyGlyphButton;
  Photo: TTyImage;
  Y, CardHeight, FooterY, Index: Integer;
begin
  Y := 0;
  for ID := Low(TMomentId) to High(TMomentId) do
  begin
    Post := Moments[ID];
    FooterY := 89;
    if Post.HasPhotos then Inc(FooterY, 117);
    CardHeight := FooterY + 43;
    if Post.Comment <> '' then Inc(CardHeight, 37);
    Card := NewPanel(MomentStack, 'moment-card');
    StretchRow(MomentStack, Card, WorkspaceInset, Y, CardHeight);
    NewAvatar(Card, Contacts[Post.Author].Monogram, Contacts[Post.Author].Tone, 16, 15, 36);
    StretchRight(NewLabel(Card, Contacts[Post.Author].Name, 'row-title', 63, 17, 260, 29), 16);
    StretchRight(NewLabel(Card, Post.Text, '', 63, 48, 400, 35, True), 16);
    if Post.HasPhotos then
    begin
      if FSourcePhoto <> nil then
      begin
        Photos := NewPanel(Card, 'moment-card');
        Place(Photos, 63, 89, 512, 107);
        StretchRight(Photos, 16);
        for Index := Low(FMomentPhotos) to High(FMomentPhotos) do
        begin
          Photo := NewPhoto(Photos, FMomentPhotos[Index], 0, 0, 100, 107);
          Photo.AccessibleName := MomentPhotoTitles[Index];
          Photo.Hint := MomentPhotoTitles[Index];
          Photo.ShowHint := True;
          MarkInteractive(Photo, Index);
          Photo.OnClick := @OpenMomentPhoto;
        end;
        Photos.OnResize := @LayoutMomentPhotos;
        LayoutMomentPhotos(Photos);
      end
      else
        NewLabel(Card, rsPhotoUnavailable, 'small', 63, 110, 280, 30);
    end;
    NewLabel(Card, Post.Time, 'metadata', 63, FooterY, 232, 30);
    Button := NewCommand(Card, '', 'heart', 'link', 0, FooterY, 102, 30, @LikeClick);
    Button.Tag := ID;
    Button.Down := FLiked[ID];
    if FLiked[ID] then Button.Caption := Format(rsLiked, [Post.Likes + 1])
    else Button.Caption := Format(rsLike, [Post.Likes]);
    AnchorRight(Button, 14);
    if Post.Comment <> '' then
      StretchRight(NewLabel(Card, Post.Comment, 'comment', 63, FooterY + 37, 400, 28, True), 16);
    Inc(Y, Card.Height + Card.Scale96ToForm(11));
  end;
  MomentStack.Height := Y;
  MomentContent.Height := MomentStack.Top + Y;
  MomentScroll.UpdateScrollRange;
end;

procedure TMessageForm.LayoutMomentPhotos(Sender: TObject);
var
  Stack: TTyPanel;
  Index, Space, TileWidth, X: Integer;
begin
  Stack := TTyPanel(Sender);
  Space := Stack.Scale96ToForm(8);
  TileWidth := Min(Max(1, (Stack.ClientWidth - 2 * Space) div 3), Stack.ClientHeight);
  X := 0;
  for Index := 0 to Stack.ControlCount - 1 do
  begin
    Stack.Controls[Index].SetBounds(X, 0, TileWidth, Stack.ClientHeight);
    Inc(X, TileWidth + Space);
  end;
end;

procedure TMessageForm.OpenMomentPhoto(Sender: TObject);
var
  Index: Integer;
  Dialog: TMessagePreviewForm;
begin
  Index := TControl(Sender).Tag;
  Dialog := TMessagePreviewForm.Create(Self);
  try
    Dialog.ShowPhoto(MomentPhotoTitles[Index], Moments[0].Text, FMomentPhotos[Index]);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TMessageForm.LikeClick(Sender: TObject);
var
  ID: TMomentId;
  Button: TTyGlyphButton;
begin
  Button := TTyGlyphButton(Sender);
  ID := TMomentId(Button.Tag);
  FLiked[ID] := not FLiked[ID];
  Button.Down := FLiked[ID];
  if FLiked[ID] then Button.Caption := Format(rsLiked, [Moments[ID].Likes + 1])
  else Button.Caption := Format(rsLike, [Moments[ID].Likes]);
end;

procedure TMessageForm.ChannelTabClick(Sender: TObject);
begin
  PauseChannel;
  FChannelTab := TChannelTab(TControl(Sender).Tag);
  RefreshChannels;
end;

procedure TMessageForm.RefreshChannels;
var
  Tab: TChannelTab;
  ID: TChannelId;
begin
  for Tab := Low(TChannelTab) to High(TChannelTab) do
    FChannelTabs[Tab].Down := Tab = FChannelTab;
  case FChannelTab of
    ctLive: FChannelActive := Ord(ciMorning);
    ctFollowing:
      begin
        FChannelActive := -1;
        for ID := Low(TChannelId) to High(TChannelId) do
          if FChannelFollowed[ID] then
          begin
            FChannelActive := Ord(ID);
            Break;
          end;
      end;
    ctFriends: FChannelActive := Ord(ciBridge);
    ctForYou: FChannelActive := Ord(FForYouChannel);
  end;
  ChannelScroll.ScrollTo(0, 0);
  ChannelPlayer.Visible := FChannelActive >= 0;
  ChannelEmpty.Visible := not ChannelPlayer.Visible;
  FChannelFrame := -1;
  UpdateChannelPlayer;
end;

procedure TMessageForm.UpdateChannelPlayer;
var
  ID: TChannelId;
  Frame, Elapsed: Integer;
begin
  if FChannelActive < 0 then Exit;
  ID := TChannelId(FChannelActive);
  Elapsed := FChannelElapsed[ID];
  Frame := (Channels[ID].FirstFrame + Min(Elapsed div ChannelFrameDuration, 2)) mod 3;
  if Frame <> FChannelFrame then
  begin
    ChannelPoster.Picture.Assign(FChannelFrames[Frame]);
    FChannelFrame := Frame;
  end;
  ChannelPoster.AccessibleName := Channels[ID].Title;
  ChannelTitle.Caption := PlainCaption(Channels[ID].Title);
  ChannelPresenter.Caption := PlainCaption(Contacts[Channels[ID].Author].Name);
  ChannelDetails.Caption := PlainCaption(Channels[ID].Detail);
  ChannelPlay.Enabled := ChannelPoster.HasGraphic;
  ChannelMissingPhoto.Visible := not ChannelPoster.HasGraphic;
  ChannelProgress.Position := Elapsed * ChannelProgress.Max div ChannelDuration;
  ChannelTime.Caption := Format('%.2d:%.2d / 00:18', [Elapsed div 60000, (Elapsed div 1000) mod 60]);
  if ChannelTimer.Enabled then
  begin
    ChannelPlay.Caption := rsPausePreview;
    ChannelPlay.GlyphName := 'pause';
  end
  else if Elapsed >= ChannelDuration then
  begin
    ChannelPlay.Caption := rsReplayPreview;
    ChannelPlay.GlyphName := 'rotate-ccw';
  end
  else
  begin
    ChannelPlay.Caption := rsPlayPreview;
    ChannelPlay.GlyphName := 'play';
  end;
  ChannelFollow.Down := FChannelFollowed[ID];
  if ChannelFollow.Down then
  begin
    ChannelFollow.Caption := rsFollowing;
    ChannelFollow.GlyphName := 'check';
  end
  else
  begin
    ChannelFollow.Caption := rsFollow;
    ChannelFollow.GlyphName := 'plus';
  end;
  ChannelLike.Down := FChannelLiked[ID];
  if ChannelLike.Down then ChannelLike.Caption := Format(rsLiked, [Channels[ID].Likes + 1])
  else ChannelLike.Caption := Format(rsLike, [Channels[ID].Likes]);
end;

procedure TMessageForm.ChannelPlayClick(Sender: TObject);
var
  ID: TChannelId;
begin
  if (FChannelActive < 0) or (not ChannelPlay.Enabled) then Exit;
  if ChannelTimer.Enabled then
  begin
    PauseChannel;
    Exit;
  end;
  ID := TChannelId(FChannelActive);
  if FChannelElapsed[ID] >= ChannelDuration then FChannelElapsed[ID] := 0;
  FChannelStartedAt := GetTickCount64 - QWord(FChannelElapsed[ID]);
  ChannelTimer.Enabled := True;
  UpdateChannelPlayer;
end;

procedure TMessageForm.ChannelTimerTick(Sender: TObject);
var
  ID: TChannelId;
  Elapsed: QWord;
begin
  if FChannelActive < 0 then Exit;
  ID := TChannelId(FChannelActive);
  Elapsed := GetTickCount64 - FChannelStartedAt;
  if Elapsed >= ChannelDuration then
  begin
    Elapsed := ChannelDuration;
    ChannelTimer.Enabled := False;
  end;
  FChannelElapsed[ID] := Integer(Elapsed);
  UpdateChannelPlayer;
end;

procedure TMessageForm.PauseChannel;
begin
  if not ChannelTimer.Enabled then Exit;
  ChannelTimer.Enabled := False;
  ChannelTimerTick(ChannelTimer);
end;

procedure TMessageForm.ChannelFollowClick(Sender: TObject);
var
  ID: TChannelId;
begin
  if FChannelActive < 0 then Exit;
  ID := TChannelId(FChannelActive);
  FChannelFollowed[ID] := not FChannelFollowed[ID];
  if FChannelTab = ctFollowing then
  begin
    PauseChannel;
    RefreshChannels;
  end
  else UpdateChannelPlayer;
end;

procedure TMessageForm.ChannelLikeClick(Sender: TObject);
var
  ID: TChannelId;
begin
  if FChannelActive < 0 then Exit;
  ID := TChannelId(FChannelActive);
  FChannelLiked[ID] := not FChannelLiked[ID];
  UpdateChannelPlayer;
end;

procedure TMessageForm.DiscoverSearchClick(Sender: TObject);
begin
  FSearchQuery := DiscoverSearchEdit.Text;
  RefreshDiscoverResults;
end;

procedure TMessageForm.DiscoverSearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then Exit;
  Key := 0;
  DiscoverSearchClick(Sender);
end;

procedure TMessageForm.RefreshDiscoverResults;
var
  ID: TSearchResultId;
  Entry: TSearchResult;
  Y, Count: Integer;
  Query, Kind, Glyph, ActionText: string;
begin
  Query := UTF8LowerCase(Trim(FSearchQuery));
  Y := DiscoverResultStack.Scale96ToForm(6);
  Count := 0;
  ClearStack(DiscoverResultScroll, DiscoverResultStack);
  for ID := Low(TSearchResultId) to High(TSearchResultId) do
  begin
    Entry := DiscoverResults[ID];
    case Entry.Kind of
      rkArticle: begin Kind := rsResultArticle; Glyph := 'scroll-text'; ActionText := rsRead; end;
      rkChannel: begin Kind := rsResultVideo; Glyph := 'circle-play'; ActionText := rsWatch; end;
      rkTool: begin Kind := rsResultTool; Glyph := LocalTools[TToolId(Entry.Target)].Glyph; ActionText := rsOpen; end;
    end;
    if not Matches(Query, Entry.Title + ' ' + Entry.Summary + ' ' + Kind) then Continue;
    AddDiscoveryRow(DiscoverResultStack, Y, Ord(ID), Entry.Title,
      Kind + MetadataSeparator + Entry.Summary, Glyph, ActionText, @OpenSearchResult);
    Inc(Count);
  end;
  DiscoverResultStack.Height := Y;
  DiscoverResultContent.Height := Max(Y, DiscoverResultContent.Scale96ToForm(56));
  DiscoverSearchEmpty.Visible := Count = 0;
  DiscoverResultScroll.UpdateScrollRange;
end;

procedure TMessageForm.OpenSearchResult(Sender: TObject);
var
  Entry: TSearchResult;
begin
  Entry := DiscoverResults[TSearchResultId(TControl(Sender).Tag)];
  case Entry.Kind of
    rkArticle: ShowNotice(Entry.Title, RouteArticle);
    rkChannel:
      begin
        PauseChannel;
        FChannelTab := ctForYou;
        FForYouChannel := TChannelId(Entry.Target);
        SetDiscoverSection(dsChannels);
      end;
    rkTool:
      begin
        SetDiscoverSection(dsMiniApps);
        OpenLocalTool(Entry.Target);
      end;
  end;
end;

procedure TMessageForm.BuildGames;
var
  ID: TGameId;
  Y: Integer;
begin
  Y := GameStack.Scale96ToForm(15);
  for ID := Low(TGameId) to High(TGameId) do
    AddDiscoveryRow(GameStack, Y, Ord(ID), Games[ID].Title, Games[ID].Summary,
      'gamepad-2', rsPlay, @OpenGame);
  GameStack.Height := Y;
  GameScroll.UpdateScrollRange;
end;

procedure TMessageForm.OpenGame(Sender: TObject);
var
  Choice: Integer;
begin
  FGame := TGameId(TControl(Sender).Tag);
  GameTitle.Caption := PlainCaption(Games[FGame].Title);
  GameQuestion.Caption := PlainCaption(Games[FGame].Question);
  GameFeedback.Caption := '';
  GamePhoto.Visible := (FGame = giLandmark) and GamePhoto.HasGraphic;
  for Choice := Low(FGameChoices) to High(FGameChoices) do
  begin
    FGameChoices[Choice].Caption := PlainCaption(Games[FGame].Choices[Choice]);
    FGameChoices[Choice].Down := False;
  end;
  GameScroll.Visible := False;
  GamePlayPanel.Visible := True;
  if GameBack.CanFocus then GameBack.SetFocus;
end;

procedure TMessageForm.GameBackClick(Sender: TObject);
begin
  GamePlayPanel.Visible := False;
  GameScroll.Visible := True;
end;

procedure TMessageForm.GameChoiceClick(Sender: TObject);
var
  Answer, Choice: Integer;
begin
  Answer := TControl(Sender).Tag;
  for Choice := Low(FGameChoices) to High(FGameChoices) do
    FGameChoices[Choice].Down := Choice = Answer;
  if Answer = Games[FGame].Correct then
  begin
    GameFeedback.Caption := rsGameCorrect;
    GameFeedback.StyleClass := 'feedback-good';
  end
  else
  begin
    GameFeedback.Caption := rsGameRetry;
    GameFeedback.StyleClass := 'feedback-retry';
  end;
end;

procedure TMessageForm.RefreshMiniApps;
var
  ID: TToolId;
  Index: SizeInt;
  Y: Integer;

  procedure AppendTool(AStack: TTyPanel; ATool: TToolId);
  begin
    AddDiscoveryRow(AStack, Y, Ord(ATool), LocalTools[ATool].Title,
      LocalTools[ATool].Summary, LocalTools[ATool].Glyph, rsOpen, @OpenToolClick);
  end;

begin
  ClearStack(MiniAppsScroll, MiniRecentStack);
  ClearStack(MiniAppsScroll, MiniRecommendedStack);
  Y := 0;
  for Index in FToolRecent do AppendTool(MiniRecentStack, TToolId(Index));
  MiniRecentStack.Height := Max(Y, MiniRecentStack.Scale96ToForm(31));
  MiniRecentEmpty.Visible := Length(FToolRecent) = 0;
  MiniRecommendedTitle.Top := MiniRecentStack.Top + MiniRecentStack.Height +
    MiniRecommendedTitle.Scale96ToForm(12);
  MiniRecommendedStack.Top := MiniRecommendedTitle.Top + MiniRecommendedTitle.Height +
    MiniRecommendedStack.Scale96ToForm(8);
  Y := 0;
  for ID := Low(TToolId) to High(TToolId) do AppendTool(MiniRecommendedStack, ID);
  MiniRecommendedStack.Height := Y;
  MiniAppsContent.Height := MiniRecommendedStack.Top + Y;
  MiniAppsScroll.UpdateScrollRange;
end;

procedure TMessageForm.OpenToolClick(Sender: TObject);
begin
  Application.QueueAsyncCall(@OpenLocalTool, TControl(Sender).Tag);
end;

procedure TMessageForm.OpenLocalTool(AIndex: PtrInt);
begin
  PromoteIndex(FToolRecent, AIndex);
  RefreshMiniApps;
  case TToolId(AIndex) of
    tiNotes:
      begin
        FFavoriteEditing := False;
        FFavoriteCategory := fcNote;
        FavoriteSearch.Text := '';
        SetSection(wsFavorites);
      end;
    tiRoute: ShowFavorite(Ord(fiFile));
    tiLocation: ShowNotice(Favorites[fiLocation].Title, Favorites[fiLocation].Content);
  end;
end;

procedure TMessageForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
