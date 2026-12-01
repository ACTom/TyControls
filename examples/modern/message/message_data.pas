unit message_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TContactId = 0..10;
  TContactKind = (ckPerson, ckGroup, ckService);
  TContactSection = (csNewFriends, csGroups, csServices, csOrgContacts, csMyOrganizations, csContacts);

  TContact = record
    Kind: TContactKind;
    Name, Monogram, Handle, Detail, Tone, Region, Source, AddedOn: string;
    SharedGroups: set of TContactId;
  end;

  TSessionSeed = record
    Preview, Time: string;
    Unread: Integer;
  end;

  TMessageKind = (mkText, mkPhoto, mkFile);
  TMessage = record
    Kind: TMessageKind;
    Outgoing: Boolean;
    Text: string;
  end;

  TFavoriteCategory = (fcAll, fcRecent, fcLink, fcPhoto, fcNote, fcFile,
    fcChat, fcVoice, fcLocation);
  TFavoriteId = (fiLink, fiFile, fiPhoto, fiNote, fiChat, fiVoice, fiLocation);
  TFavorite = record
    Category: TFavoriteCategory;
    Title, Summary, Source, SavedAt, Glyph, Content: string;
    Saved: Boolean;
  end;

  TMomentId = 0..2;
  TMoment = record
    Author: TContactId;
    Time, Text, Comment: string;
    HasPhotos: Boolean;
    Likes: Integer;
  end;

  TChannelTab = (ctLive, ctFollowing, ctFriends, ctForYou);
  TChannelId = (ciMorning, ciTrail, ciBridge);
  TChannel = record
    Author: TContactId;
    Title, Detail: string;
    FirstFrame: Integer;
    Likes: Integer;
  end;

  TGameId = (giLandmark, giWalkTime);
  TGame = record
    Title, Summary, Question: string;
    Choices: array[0..2] of string;
    Correct: Integer;
  end;

  TToolId = (tiNotes, tiRoute, tiLocation);
  TLocalTool = record
    Title, Summary, Glyph: string;
  end;

  TSearchResultKind = (rkArticle, rkChannel, rkTool);
  TSearchResultId = (riRouteArticle, riTrailChannel, riBridgeChannel,
    riNotesTool, riRouteTool, riLocationTool);
  TSearchResult = record
    Title, Summary: string;
    Kind: TSearchResultKind;
    Target: Integer;
  end;

const
  FirstConversation = 0;
  LastInitialChat = 6;
  ReadingGroupContact = 7;
  TrailServiceContact = 8;
  LibraryServiceContact = 9;
  LookupContact = 10;
  LookupPhone = '555-0106';
  DirectoryOrder: array[TContactId] of TContactId = (1, 4, 7, 8, 9, 3, 6, 0, 10, 5, 2);
  FileTitle = 'Hillside Walk.pdf';
  MetadataSeparator: string = ' · ';

var
  Me, PhotoTitle, WalkIntro, WalkSteps, WalkNote, RouteArticle: string;
  Contacts: array[TContactId] of TContact;
  SessionSeeds: array[TContactId] of TSessionSeed;
  OpeningMessages: array[0..4] of TMessage;
  Favorites: array[TFavoriteId] of TFavorite;
  Moments: array[TMomentId] of TMoment;
  MomentPhotoTitles: array[0..2] of string;
  Channels: array[TChannelId] of TChannel;
  Games: array[TGameId] of TGame;
  LocalTools: array[TToolId] of TLocalTool;
  DiscoverResults: array[TSearchResultId] of TSearchResult;

resourcestring
  rsPhotoUnavailable = 'Sample photo unavailable';
  rsWriteMessage = 'Write a message';
  rsContactsName = 'Contacts';
  rsSearchChats = 'Search chats or messages';
  rsSearchPeople = 'Search names or usernames';
  rsChatCount = '%d chats';
  rsNewFriends = 'New friends';
  rsGroupChats = 'Group chats';
  rsSubscriptions = 'Service subscriptions';
  rsOrganizationContacts = 'Organization contacts';
  rsMyOrganizations = 'My organizations';
  rsContactAlphabet = 'A–Z';
  rsContactID = 'ID: %s';
  rsContactNoNote = 'Add a note';
  rsContactAllowMoments = 'Chat and Moments';
  rsContactChatOnly = 'Chat only';
  rsContactNoMoments = 'No recent posts';
  rsContactHiddenMoments = 'Moments are hidden for this contact.';
  rsContactChooseGroup = 'Choose a group from the directory to view its details or open the chat.';
  rsContactChooseService = 'Choose a subscription from the directory to read its latest update.';
  rsContactChoosePerson = 'Choose a name in the directory to open a profile.';
  rsContactEmptyOrgContacts = 'There are no organization contacts in this directory.';
  rsContactEmptyOrganizations = 'You have no organizations in this directory.';
  rsContactFindFriends = 'Look up a local account or phone number.';
  rsContactNoResults = 'No matching contacts';
  rsContactSearchPrompt = 'Try another name, account ID or note.';
  rsContactNorthDistrict = 'North District';
  rsContactRiverside = 'Riverside';
  rsContactSourceLookup = 'Added by account lookup';
  rsContactSourceGroup = 'Met in a group chat';
  rsContactSourceInPerson = 'Met in person';
  rsContactSourceSubscribed = 'Subscribed';
  rsContactReadingGroup = 'Bridge Reading Circle';
  rsContactReadingInitial = 'R';
  rsContactReadingDescription = 'Book recommendations and meeting times for the riverside reading group.';
  rsContactReadingMessage = 'Bring a short story you’d like to share.';
  rsContactTrailService = 'North Trail Updates';
  rsContactTrailServiceInitial = 'T';
  rsContactTrailServiceDescription = 'Path notices and opening hours for the north trail.';
  rsContactTrailServiceUpdate = 'The north trail is open from the old gate to the boardwalk. Allow extra time on the wet hillside.';
  rsContactLibraryService = 'Riverside Library';
  rsContactLibraryInitial = 'RL';
  rsContactLibraryDescription = 'New releases and upcoming events at the riverside library.';
  rsContactLibraryUpdate = 'The Saturday reading table will be by the east window. Bring a book to exchange.';
  rsContactLookupName = 'Miao Jun';
  rsContactLookupInitial = 'M';
  rsContactLookupDescription = 'Reads on the train and sketches buildings around the river.';
  rsContactLookupGreeting = 'Hello! Have you walked along the river this week?';
  rsContactNoGroups = 'None';
  rsContactNoValue = 'No note';
  rsContactVoiceTitle = 'Voice preview · %s';
  rsContactVoiceText = 'Sample voice transcript: “Hi! Let’s catch up when you have time.”';
  rsContactVideoTitle = 'Video preview · %s';
  rsContactVideoText = 'Local preview frame';
  rsOpeningTime = 'Today, 10:36';
  rsPDFInfo = 'PDF · 1 page';
  rsNothingSaved = 'No saved items in this category';
  rsFileUnavailable = 'File unavailable';
  rsMissingAttachment = 'The sample attachment hillside-walk.pdf is missing.';
  rsSaveFailed = 'Could not save';
  rsSaveFailureDetails = 'Choose a different folder and try saving again.';
  rsLiked = 'Liked %d';
  rsLike = 'Like %d';
  rsUnsave = 'Unsave';
  rsSaveFavorite = 'Save';
  rsSaveAttachment = 'Save attachment';
  rsPDFFilter = 'PDF files|*.pdf';
  rsAccountName = 'Chen Yu';
  rsMe = 'C';
  rsPhotoTitle = 'Up the hillside';
  rsNote1 = 'Meet at the north gate on Sunday morning.';
  rsNote2 = 'Take the boardwalk uphill and rest under the big tree.';
  rsNote3 = 'Stop at the market for fresh bread on the way back.';
  rsWalkIntro = 'From the old gate to the hillside tree.';
  rsWalkStep1 = '10:00  Meet at the old gate';
  rsWalkStep2 = '10:20  Follow the path up the hill';
  rsWalkStep3 = '11:00  Stop by the tree for photos and tea';
  rsWalkNote = 'Bring water and shoes for the grass trail.';
  rsYesterday = 'Yesterday';
  rsMonday = 'Monday';
  rsFiveMembers = '5 members';
  rsThreeMembers = '3 members';
  rsLin = 'Lin Zhixia';
  rsLinInitial = 'L';
  rsLinAbout = 'Lives on the north side and enjoys walks and photography.';
  rsWalkers = 'Weekend Walkers';
  rsWalkersInitial = 'W';
  rsWalkersAbout = 'Find a new route when the weekend is sunny.';
  rsXu = 'Xu Zhou';
  rsXuInitial = 'X';
  rsXuAbout = 'Collects old maps and visits independent bookstores.';
  rsFang = 'Fang Ye';
  rsFangInitial = 'F';
  rsFangAbout = 'Grows three mint plants on the balcony.';
  rsBreakfast = 'Breakfast Radio';
  rsBreakfastInitial = 'B';
  rsBreakfastAbout = 'Shares breakfast finds and stories from early trains.';
  rsShen = 'Shen He';
  rsShenInitial = 'S';
  rsShenAbout = 'Writes code on weekdays and bakes bread on weekends.';
  rsGu = 'Gu Nan';
  rsGuInitial = 'G';
  rsGuAbout = 'Wants to see the sea and keep the plants healthy.';
  rsRouteMessage = 'The route’s here. See you Sunday.';
  rsTeaMessage = 'Fang Ye: I’ll bring a flask of tea.';
  rsBookshopMessage = 'The bookshop moved across the bridge.';
  rsMintMessage = 'The mint on the sill has new leaves.';
  rsRollsMessage = 'Shen He: The sesame rolls are still warm.';
  rsBreadMessage = 'I’ll save you a loaf next week.';
  rsPhotosMessage = 'Got it. I’ll send a few photos.';
  rsHillsideIntro = 'I walked the route yesterday. There’s a tree halfway up.';
  rsSundayPlan = 'Let’s go there Sunday. Did you take a photo?';
  rsPhotoFromChat = 'Photo from Lin Zhixia’s chat';
  rsFileFromChat = 'PDF from Lin Zhixia’s chat';
  rsWalkRoute = 'Weekend walking route';
  rsPersonalNote = 'Personal note';
  rsSavedCount = '%d saved';
  rsNoFavoriteMatches = 'No saved items match your search.';
  rsNoRecentFavorites = 'Open a saved item to find it here.';
  rsSavedToday = 'Today';
  rsWeekendGuide = 'A morning on the hillside';
  rsWeekendGuideSummary = 'A short guide to the path from the old gate to the hillside tree.';
  rsWeekendGuideSource = 'Weekend Walkers · Article';
  rsFavoritePhotoSummary = 'A tree above the north trail';
  rsFavoriteChat = 'Sunday plans';
  rsFavoriteChatSummary = 'The walking group is meeting at the north gate.';
  rsFavoriteChatSource = 'Weekend Walkers · Chat history';
  rsFavoriteVoice = 'The turn after the gate';
  rsFavoriteVoiceSummary = 'Lin Zhixia describes the turn onto the boardwalk.';
  rsFavoriteVoiceSource = 'Lin Zhixia · Voice transcript';
  rsFavoriteVoiceText = 'After the north gate, keep to the right until the boardwalk starts. The tree is visible when you reach the open hillside.';
  rsFavoriteLocation = 'North gate trailhead';
  rsFavoriteLocationSummary = 'Meeting point for the Sunday walk.';
  rsFavoriteLocationSource = 'Weekend Walkers · Location';
  rsFavoriteLocationText = 'Meet at the old north gate beside the trail map. Follow the boardwalk from the gate to the hillside.';
  rsPostTime1 = 'Today, 10:14';
  rsPost1 = 'I sat on the hillside for a while. All I heard was the wind under the tree.';
  rsPostTime2 = 'Yesterday, 17:30';
  rsPost2 = 'I moved the mint outside. Coming home, it smelled like summer.';
  rsPostTime3 = 'Yesterday, 12:45';
  rsPost3 = 'Found a pencil-marked map. The bookshop by the bridge is even smaller than the map.';
  rsMomentComment = 'I’ll bring a flask of tea.';
  rsMomentPhotoPath = 'The open hillside';
  rsMomentPhotoTree = 'Under the tree';
  rsMomentPhotoSky = 'Sky over the ridge';
  rsChannelMorning = 'Good morning from the hill';
  rsChannelMorningDetail = 'A recorded photo story from the morning walk.';
  rsChannelTrail = 'Along the north trail';
  rsChannelTrailDetail = 'Three views from the trail above the old gate.';
  rsChannelBridge = 'A pause before the bridge';
  rsChannelBridgeDetail = 'Xu Zhou shares three views from the hillside near the bridge.';
  rsPlaybackProgress = 'Playback progress';
  rsPlayPreview = 'Play preview';
  rsPausePreview = 'Pause';
  rsReplayPreview = 'Replay';
  rsFollow = 'Follow';
  rsFollowing = 'Following';
  rsRead = 'Read';
  rsWatch = 'Watch';
  rsResultArticle = 'Article';
  rsResultVideo = 'Video';
  rsResultTool = 'Tool';
  rsOpen = 'Open';
  rsPlay = 'Play';
  rsLandmarkGame = 'Find the landmark';
  rsLandmarkGameSummary = 'Identify the landmark in the hillside photo.';
  rsLandmarkQuestion = 'Which landmark is at the top of the trail?';
  rsLandmarkTree = 'A lone tree';
  rsLandmarkBridge = 'A stone bridge';
  rsLandmarkTower = 'A water tower';
  rsWalkGame = 'Spot the meeting time';
  rsWalkGameSummary = 'Check your memory of the Sunday walk.';
  rsWalkQuestion = 'When is the group meeting at the north gate?';
  rsGameCorrect = 'Correct!';
  rsGameRetry = 'Try another answer.';
  rsNotesTool = 'Trail notes';
  rsNotesToolSummary = 'Open your saved walking notes.';
  rsRouteTool = 'Route card';
  rsRouteToolSummary = 'Preview or save the hillside route PDF.';
  rsLocationTool = 'Meet-up pin';
  rsLocationToolSummary = 'See where the walking group meets.';

function Favorite(ACategory: TFavoriteCategory; const ATitle, ASummary, ASource,
  ASavedAt, AGlyph, AContent: string): TFavorite;
procedure LoadSampleData;

implementation

function Contact(const AName, AMonogram, AHandle, ADetail, ATone: string;
  AKind: TContactKind = ckPerson): TContact;
begin
  Result := Default(TContact);
  Result.Kind := AKind;
  Result.Name := AName;
  Result.Monogram := AMonogram;
  Result.Handle := AHandle;
  Result.Detail := ADetail;
  Result.Tone := ATone;
end;

function Message(AKind: TMessageKind; AOutgoing: Boolean; const AText: string): TMessage;
begin
  Result.Kind := AKind;
  Result.Outgoing := AOutgoing;
  Result.Text := AText;
end;

function Favorite(ACategory: TFavoriteCategory; const ATitle, ASummary, ASource,
  ASavedAt, AGlyph, AContent: string): TFavorite;
begin
  Result.Category := ACategory;
  Result.Title := ATitle;
  Result.Summary := ASummary;
  Result.Source := ASource;
  Result.SavedAt := ASavedAt;
  Result.Glyph := AGlyph;
  Result.Content := AContent;
  Result.Saved := True;
end;

function Moment(AAuthor: TContactId; const ATime, AText, AComment: string;
  AHasPhotos: Boolean; ALikes: Integer): TMoment;
begin
  Result.Author := AAuthor;
  Result.Time := ATime;
  Result.Text := AText;
  Result.Comment := AComment;
  Result.HasPhotos := AHasPhotos;
  Result.Likes := ALikes;
end;

function Channel(AAuthor: TContactId; const ATitle, ADetail: string;
  AFirstFrame, ALikes: Integer): TChannel;
begin
  Result.Author := AAuthor;
  Result.Title := ATitle;
  Result.Detail := ADetail;
  Result.FirstFrame := AFirstFrame;
  Result.Likes := ALikes;
end;

function Game(const ATitle, ASummary, AQuestion, AFirst, ASecond, AThird: string;
  ACorrect: Integer): TGame;
begin
  Result.Title := ATitle;
  Result.Summary := ASummary;
  Result.Question := AQuestion;
  Result.Choices[0] := AFirst;
  Result.Choices[1] := ASecond;
  Result.Choices[2] := AThird;
  Result.Correct := ACorrect;
end;

function LocalTool(const ATitle, ASummary, AGlyph: string): TLocalTool;
begin
  Result.Title := ATitle;
  Result.Summary := ASummary;
  Result.Glyph := AGlyph;
end;

function DiscoverResult(const ATitle, ASummary: string; AKind: TSearchResultKind;
  ATarget: Integer): TSearchResult;
begin
  Result.Title := ATitle;
  Result.Summary := ASummary;
  Result.Kind := AKind;
  Result.Target := ATarget;
end;

procedure LoadSampleData;
var
  ID: TContactId;
begin
  Me := rsMe;
  PhotoTitle := rsPhotoTitle;
  WalkIntro := rsWalkIntro;
  WalkSteps := rsWalkStep1 + LineEnding + rsWalkStep2 + LineEnding + rsWalkStep3;
  WalkNote := rsWalkNote;
  RouteArticle := WalkIntro + LineEnding + LineEnding + WalkSteps +
    LineEnding + LineEnding + WalkNote;

  Contacts[0] := Contact(rsLin, rsLinInitial, 'lin.zhixia',
    rsLinAbout, 'sage');
  Contacts[1] := Contact(rsWalkers, rsWalkersInitial, rsFiveMembers,
    rsWalkersAbout, 'amber', ckGroup);
  Contacts[2] := Contact(rsXu, rsXuInitial, 'xu.zhou',
    rsXuAbout, 'blue');
  Contacts[3] := Contact(rsFang, rsFangInitial, 'fang.ye',
    rsFangAbout, 'rose');
  Contacts[4] := Contact(rsBreakfast, rsBreakfastInitial, rsThreeMembers,
    rsBreakfastAbout, 'gold', ckGroup);
  Contacts[5] := Contact(rsShen, rsShenInitial, 'shen.he',
    rsShenAbout, 'violet');
  Contacts[6] := Contact(rsGu, rsGuInitial, 'gu.nan',
    rsGuAbout, 'sky');
  Contacts[ReadingGroupContact] := Contact(rsContactReadingGroup, rsContactReadingInitial,
    rsThreeMembers, rsContactReadingDescription, 'blue', ckGroup);
  Contacts[TrailServiceContact] := Contact(rsContactTrailService, rsContactTrailServiceInitial,
    'trail.updates', rsContactTrailServiceDescription, 'sage', ckService);
  Contacts[LibraryServiceContact] := Contact(rsContactLibraryService, rsContactLibraryInitial,
    'riverside.library', rsContactLibraryDescription, 'violet', ckService);
  Contacts[LookupContact] := Contact(rsContactLookupName, rsContactLookupInitial,
    'miao.jun', rsContactLookupDescription, 'amber');

  for ID := Low(TContactId) to High(TContactId) do
  begin
    Contacts[ID].Region := rsContactNorthDistrict;
    Contacts[ID].Source := rsContactSourceGroup;
    Contacts[ID].AddedOn := '2025-04-19';
    if Contacts[ID].Kind = ckService then
      Contacts[ID].Source := rsContactSourceSubscribed;
  end;
  Contacts[0].SharedGroups := [1, ReadingGroupContact];
  Contacts[2].SharedGroups := [ReadingGroupContact];
  Contacts[3].SharedGroups := [1];
  Contacts[5].SharedGroups := [1, 4];
  Contacts[6].SharedGroups := [1];
  Contacts[2].Region := rsContactRiverside;
  Contacts[5].Source := rsContactSourceInPerson;
  Contacts[6].Source := rsContactSourceInPerson;
  Contacts[LibraryServiceContact].Region := rsContactRiverside;
  Contacts[LookupContact].Region := rsContactRiverside;
  Contacts[LookupContact].Source := rsContactSourceLookup;

  SessionSeeds[0].Preview := rsRouteMessage;
  SessionSeeds[0].Time := '10:42';
  SessionSeeds[1].Preview := rsTeaMessage;
  SessionSeeds[1].Time := '10:18';
  SessionSeeds[1].Unread := 2;
  SessionSeeds[2].Preview := rsBookshopMessage;
  SessionSeeds[2].Time := '09:54';
  SessionSeeds[2].Unread := 1;
  SessionSeeds[3].Preview := rsMintMessage;
  SessionSeeds[3].Time := rsYesterday;
  SessionSeeds[4].Preview := rsRollsMessage;
  SessionSeeds[4].Time := rsYesterday;
  SessionSeeds[4].Unread := 3;
  SessionSeeds[5].Preview := rsBreadMessage;
  SessionSeeds[5].Time := rsMonday;
  SessionSeeds[6].Preview := rsPhotosMessage;
  SessionSeeds[6].Time := rsMonday;
  SessionSeeds[ReadingGroupContact].Preview := rsContactReadingMessage;
  SessionSeeds[ReadingGroupContact].Time := rsMonday;
  SessionSeeds[LookupContact].Preview := rsContactLookupGreeting;
  SessionSeeds[LookupContact].Time := rsSavedToday;

  OpeningMessages[0] := Message(mkText, False, rsHillsideIntro);
  OpeningMessages[1] := Message(mkText, True, rsSundayPlan);
  OpeningMessages[2] := Message(mkPhoto, False, PhotoTitle);
  OpeningMessages[3] := Message(mkFile, False, FileTitle);
  OpeningMessages[4] := Message(mkText, False, rsRouteMessage);

  Favorites[fiLink] := Favorite(fcLink, rsWeekendGuide, rsWeekendGuideSummary,
    rsWeekendGuideSource, rsSavedToday, 'link', RouteArticle);
  Favorites[fiFile] := Favorite(fcFile, FileTitle, WalkIntro,
    rsFileFromChat, rsSavedToday, 'file-text', '');
  Favorites[fiPhoto] := Favorite(fcPhoto, PhotoTitle, rsFavoritePhotoSummary,
    rsPhotoFromChat, rsSavedToday, 'image', '');
  Favorites[fiNote] := Favorite(fcNote, rsWalkRoute, rsNote1, rsPersonalNote,
    rsYesterday, 'notebook-pen', rsNote1 + LineEnding + rsNote2 + LineEnding + rsNote3);
  Favorites[fiChat] := Favorite(fcChat, rsFavoriteChat, rsFavoriteChatSummary,
    rsFavoriteChatSource, rsYesterday, 'messages-square', rsNote1 + LineEnding + rsTeaMessage);
  Favorites[fiVoice] := Favorite(fcVoice, rsFavoriteVoice, rsFavoriteVoiceSummary,
    rsFavoriteVoiceSource, rsYesterday, 'mic', rsFavoriteVoiceText);
  Favorites[fiLocation] := Favorite(fcLocation, rsFavoriteLocation, rsFavoriteLocationSummary,
    rsFavoriteLocationSource, rsMonday, 'map-pin', rsFavoriteLocationText);

  MomentPhotoTitles[0] := rsMomentPhotoPath;
  MomentPhotoTitles[1] := rsMomentPhotoTree;
  MomentPhotoTitles[2] := rsMomentPhotoSky;
  Moments[0] := Moment(0, rsPostTime1, rsPost1,
    Contacts[3].Name + MetadataSeparator + rsMomentComment, True, 8);
  Moments[1] := Moment(3, rsPostTime2, rsPost2, '', False, 5);
  Moments[2] := Moment(2, rsPostTime3, rsPost3, '', False, 3);

  Channels[ciMorning] := Channel(4, rsChannelMorning, rsChannelMorningDetail, 2, 14);
  Channels[ciTrail] := Channel(0, rsChannelTrail, rsChannelTrailDetail, 0, 8);
  Channels[ciBridge] := Channel(2, rsChannelBridge, rsChannelBridgeDetail, 1, 5);
  Games[giLandmark] := Game(rsLandmarkGame, rsLandmarkGameSummary, rsLandmarkQuestion,
    rsLandmarkTree, rsLandmarkBridge, rsLandmarkTower, 0);
  Games[giWalkTime] := Game(rsWalkGame, rsWalkGameSummary, rsWalkQuestion,
    '09:30', '10:00', '11:00', 1);
  LocalTools[tiNotes] := LocalTool(rsNotesTool, rsNotesToolSummary, 'notebook-pen');
  LocalTools[tiRoute] := LocalTool(rsRouteTool, rsRouteToolSummary, 'file-text');
  LocalTools[tiLocation] := LocalTool(rsLocationTool, rsLocationToolSummary, 'map-pin');
  DiscoverResults[riRouteArticle] := DiscoverResult(rsWeekendGuide, rsWeekendGuideSummary, rkArticle, 0);
  DiscoverResults[riTrailChannel] := DiscoverResult(rsChannelTrail, rsChannelTrailDetail, rkChannel, Ord(ciTrail));
  DiscoverResults[riBridgeChannel] := DiscoverResult(rsChannelBridge, rsChannelBridgeDetail, rkChannel, Ord(ciBridge));
  DiscoverResults[riNotesTool] := DiscoverResult(rsNotesTool, rsNotesToolSummary, rkTool, Ord(tiNotes));
  DiscoverResults[riRouteTool] := DiscoverResult(rsRouteTool, rsRouteToolSummary, rkTool, Ord(tiRoute));
  DiscoverResults[riLocationTool] := DiscoverResult(rsLocationTool, rsLocationToolSummary, rkTool, Ord(tiLocation));
end;

end.
