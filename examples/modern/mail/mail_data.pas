unit mail_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  SysUtils, Contnrs;

type
  TMailFolder = (mfInbox, mfStarred, mfDrafts, mfSent, mfArchive, mfTrash);

  TMailFields = record
    Address, Subject, Body: string;
  end;

  TMailMessage = class
    Folder, PreviousFolder: TMailFolder;
    SenderName, SenderAddress, Tone: string;
    Fields: TMailFields;
    Stamp: TDateTime;
    Unread, Starred: Boolean;
  end;

  TMailStore = class
  private
    FItems: TFPObjectList;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TMailMessage;
    procedure SeedDemo;
    function StoreOutgoing(ADraft: TMailMessage; const AFields: TMailFields;
      AFolder: TMailFolder): TMailMessage;
  public
    constructor Create;
    destructor Destroy; override;
    function CountOf(AFolder: TMailFolder): Integer;
    function UnreadOf(AFolder: TMailFolder): Integer;
    procedure Archive(AMessage: TMailMessage);
    procedure Trash(AMessage: TMailMessage);
    procedure Restore(AMessage: TMailMessage);
    function SaveDraft(ADraft: TMailMessage; const AFields: TMailFields): TMailMessage;
    function SendDraft(ADraft: TMailMessage; const AFields: TMailFields): TMailMessage;

    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TMailMessage read GetItem;
  end;

const
  AccountAddress = 'linting@example.com';

resourcestring
  AccountName = 'Ting Lin';

function MatchesMail(AMessage: TMailMessage; AFolder: TMailFolder;
  const AQuery: string; AUnreadOnly: Boolean): Boolean;
function MailAddressValid(const AAddress: string): Boolean;
function HasDraftContent(const AFields: TMailFields): Boolean;
function MailPreview(AMessage: TMailMessage): string;
function MailSubject(AMessage: TMailMessage): string;
function MailBody(AMessage: TMailMessage): string;
function ReplySubject(const ASubject: string): string;

implementation

uses
  LazUTF8;

resourcestring
  rsNoBody = '(No message text)';
  rsNoSubject = '(No subject)';
  rsQingXu = 'Qing Xu';
  rsBookSubject = 'Riverside Book Club · December invite';
  rsBookBody = 'Hi Ting,'#10#10 +
    'I finished laying out the December invitation. I moved the opening talk to the second slot so newcomers have time to introduce themselves.'#10#10 +
    'Thursday at 7:00 p.m. · Riverside Books, second floor'#10 +
    'Theme · Making walks part of everyday life'#10#10 +
    'Could you check the theme and time before you leave today?'#10 +
    'Once you confirm, I’ll send the invitation on Friday morning.'#10#10 +
    'Thanks!'#10 +
    'Qing';
  rsAnChen = 'An Chen';
  rsInterviewSubject = 'Confirming Friday’s interview';
  rsInterviewBody = 'Friday at 2:00 works for me. We can meet at the café on Wutong Road or talk online if that’s easier.'#10#10 +
    'I’ll bring a small print of the old street photo we discussed. Do you have an interview outline you’d like to send ahead?';
  rsSouthWindow = 'South Window Studio';
  rsCatalogSubject = 'The revised catalog is ready';
  rsCatalogBody = 'We’ve checked all the page numbers, section names, and author credits in the revised catalog.'#10#10 +
    'If anything else needs changing, reply by tonight with the page number and the corrected text. We’ll close the issue tomorrow at 10:00 a.m.';
  rsShengLin = 'Sheng Lin';
  rsGardenSubject = 'A winter route through the botanical garden';
  rsGardenBody = 'The path from the greenhouse to the bamboo grove reopened this week. If the weather holds next week, we can enter at the north gate and follow the lake until around eleven before lunch.'#10#10 +
    'Let me know how many people are coming if you’d like me to book tickets.';
  rsCityLibrary = 'City Library';
  rsLibrarySubject = 'Library loan due Friday';
  rsLibraryBody = 'Your copy of The Folds of Time is due this Friday.'#10#10 +
    'To renew it, contact the library desk before the due date. If you’ve already returned the book, you’re all set.';
  rsXiaoGu = 'Xiao Gu';
  rsMeetingSubject = 'Meeting notes and plans for next week';
  rsMeetingBody = 'We agreed on three things today: publish the sample pages first, move the submission deadline back a week, and keep the old index available to readers.'#10#10 +
    'Please send me your sample pages by next Wednesday.';
  rsYuZhang = 'Yu Zhang';
  rsExhibitSubject = 'Community exhibition setup checklist';
  rsExhibitBody = 'We’ve checked the stands, lighting, and artwork labels. Please bring everything in through the back door on Saturday morning. Someone will be there to show you where to go.'#10#10 +
    'If you can arrive half an hour early, we can decide together how to hang the pieces on the entrance wall.';
  rsHeSong = 'He Song';
  rsConcertSubject = 'Your concert seats are confirmed';
  rsConcertBody = 'All three seats are in the same row. Doors open at seven. Let’s meet by the west entrance.';
  rsWalkSubject = 'An idea for the city walking route';
  rsWalkBody = 'Hi An,'#10#10 +
    'I marked the side streets we took last time. I’d like to make the old post office our second stop.';
  rsVolunteersSubject = 'Volunteers for the exhibition';
  rsVolunteersBody = 'Hi Yu,'#10#10 +
    'Six of us can make it on Saturday morning. I’ll arrive early to get the name badges ready.';
  rsNingYang = 'Ning Yang';
  rsAutumnIssueSubject = 'Delivery of the autumn issue proofs';
  rsAutumnIssueBody = 'The samples arrived and the cover color matches the proof. Thanks for coordinating with the printer!';
  rsWestBridge = 'West Bridge Community';
  rsBookingSubject = 'October venue booking confirmation';
  rsBookingBody = 'The October readers’ meetup has wrapped up. Thank you for working with us. We’ve filed the venue booking record.';
  rsNewsletter = 'Old Town Newsletter';
  rsNovemberSubject = 'November events preview';
  rsNovemberBody = 'This month’s public events run until the end of November. Check-in is open as usual.';

function InFolder(AMessage: TMailMessage; AFolder: TMailFolder): Boolean;
begin
  if AFolder = mfStarred then
    Result := AMessage.Starred and (AMessage.Folder <> mfTrash)
  else
    Result := AMessage.Folder = AFolder;
end;

function MatchesMail(AMessage: TMailMessage; AFolder: TMailFolder;
  const AQuery: string; AUnreadOnly: Boolean): Boolean;
var
  Query: string;
begin
  if not InFolder(AMessage, AFolder) or (AUnreadOnly and not AMessage.Unread) then
    Exit(False);
  Query := UTF8LowerCase(Trim(AQuery));
  if Query = '' then Exit(True);
  with AMessage do
    Result := Pos(Query, UTF8LowerCase(SenderName + #10 + SenderAddress + #10 +
      Fields.Address + #10 + Fields.Subject + #10 + Fields.Body)) > 0;
end;

function MailAddressValid(const AAddress: string): Boolean;
var
  Address, Host: string;
  AtIndex, I, DotIndex: Integer;
begin
  Address := Trim(AAddress);
  AtIndex := Pos('@', Address);
  if (AtIndex < 2) or (AtIndex = Length(Address)) then Exit(False);
  for I := 1 to Length(Address) do
    if (Address[I] <= ' ') or (Address[I] in [',', ';', '<', '>']) then Exit(False);
  Host := Copy(Address, AtIndex + 1, MaxInt);
  DotIndex := Pos('.', Host);
  Result := (Pos('@', Host) = 0) and (DotIndex > 1) and (Host[Length(Host)] <> '.');
end;

function HasDraftContent(const AFields: TMailFields): Boolean;
begin
  Result := (Trim(AFields.Address) <> '') or (Trim(AFields.Subject) <> '') or
    (Trim(AFields.Body) <> '');
end;

function MailPreview(AMessage: TMailMessage): string;
var
  Cursor: PChar;
  Size, Characters: Integer;
  Glyph: string;
begin
  Result := '';
  Characters := 0;
  Cursor := PChar(AMessage.Fields.Body);
  while (Cursor^ <> #0) and (Characters < 72) do
  begin
    Size := UTF8CodepointSize(Cursor);
    if Cursor^ > ' ' then
    begin
      SetString(Glyph, Cursor, Size);
      Result := Result + Glyph;
      Inc(Characters);
    end
    else if (Result <> '') and (Result[Length(Result)] <> ' ') then
    begin
      Result := Result + ' ';
      Inc(Characters);
    end;
    Inc(Cursor, Size);
  end;
  Result := TrimRight(Result);
  if Result = '' then Result := rsNoBody;
end;

function MailSubject(AMessage: TMailMessage): string;
begin
  Result := AMessage.Fields.Subject;
  if Result = '' then Result := rsNoSubject;
end;

function MailBody(AMessage: TMailMessage): string;
begin
  Result := AMessage.Fields.Body;
  if Trim(Result) = '' then Result := rsNoBody;
end;

function ReplySubject(const ASubject: string): string;
begin
  if SameText(Copy(ASubject, 1, 3), 'Re:') then Exit(ASubject);
  Result := 'Re: ' + ASubject;
end;

constructor TMailStore.Create;
begin
  inherited Create;
  FItems := TFPObjectList.Create(True);
  SeedDemo;
end;

destructor TMailStore.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TMailStore.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TMailStore.GetItem(AIndex: Integer): TMailMessage;
begin
  Result := TMailMessage(FItems[AIndex]);
end;

function TMailStore.CountOf(AFolder: TMailFolder): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if InFolder(Items[I], AFolder) then Inc(Result);
end;

function TMailStore.UnreadOf(AFolder: TMailFolder): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if InFolder(Items[I], AFolder) and Items[I].Unread then Inc(Result);
end;

procedure TMailStore.Archive(AMessage: TMailMessage);
begin
  if AMessage.Folder = mfInbox then AMessage.Folder := mfArchive;
end;

procedure TMailStore.Trash(AMessage: TMailMessage);
begin
  if AMessage.Folder = mfTrash then Exit;
  AMessage.PreviousFolder := AMessage.Folder;
  AMessage.Folder := mfTrash;
end;

procedure TMailStore.Restore(AMessage: TMailMessage);
begin
  case AMessage.Folder of
    mfArchive: AMessage.Folder := mfInbox;
    mfTrash: AMessage.Folder := AMessage.PreviousFolder;
  end;
end;

function TMailStore.StoreOutgoing(ADraft: TMailMessage; const AFields: TMailFields;
  AFolder: TMailFolder): TMailMessage;
begin
  if ADraft = nil then
  begin
    Result := TMailMessage.Create;
    FItems.Insert(0, Result);
  end
  else
  begin
    Result := ADraft;
    FItems.Move(FItems.IndexOf(Result), 0);
  end;
  Result.Folder := AFolder;
  Result.SenderName := AccountName;
  Result.SenderAddress := AccountAddress;
  Result.Tone := 'mint';
  Result.Stamp := Now;
  Result.Fields := AFields;
  Result.Fields.Address := Trim(AFields.Address);
  Result.Fields.Subject := Trim(AFields.Subject);
end;

function TMailStore.SaveDraft(ADraft: TMailMessage; const AFields: TMailFields): TMailMessage;
begin
  if not HasDraftContent(AFields) then Exit(nil);
  Result := StoreOutgoing(ADraft, AFields, mfDrafts);
end;

function TMailStore.SendDraft(ADraft: TMailMessage; const AFields: TMailFields): TMailMessage;
begin
  if not MailAddressValid(AFields.Address) or (Trim(AFields.Subject) = '') then Exit(nil);
  Result := StoreOutgoing(ADraft, AFields, mfSent);
end;

procedure TMailStore.SeedDemo;
var
  Today: TDateTime;

  procedure Add(AFolder: TMailFolder; const AName, AAddress, ATone,
    ASubject, ABody: string; ADays, AHour, AMinute: Word;
    AUnread: Boolean = False; AStarred: Boolean = False);
  var
    Message: TMailMessage;
  begin
    Message := TMailMessage.Create;
    Message.Folder := AFolder;
    Message.PreviousFolder := mfInbox;
    Message.SenderName := AName;
    Message.SenderAddress := AAddress;
    Message.Tone := ATone;
    Message.Fields.Address := AccountAddress;
    Message.Fields.Subject := ASubject;
    Message.Fields.Body := ABody;
    Message.Stamp := Today - ADays + EncodeTime(AHour, AMinute, 0, 0);
    Message.Unread := AUnread;
    Message.Starred := AStarred;
    FItems.Add(Message);
  end;

begin
  Today := Date;
  Add(mfInbox, rsQingXu, 'xuqing@example.com', 'mint', rsBookSubject, rsBookBody, 0, 10, 42, False, True);
  Add(mfInbox, rsAnChen, 'chenan@example.com', 'sky', rsInterviewSubject, rsInterviewBody, 0, 9, 18, True);
  Add(mfInbox, rsSouthWindow, 'studio@example.com', 'peach', rsCatalogSubject, rsCatalogBody, 0, 8, 36, True, True);
  Add(mfInbox, rsShengLin, 'linsheng@example.com', 'lavender', rsGardenSubject, rsGardenBody, 1, 16, 25);
  Add(mfInbox, rsCityLibrary, 'library@example.com', 'gold', rsLibrarySubject, rsLibraryBody, 1, 12, 5, True);
  Add(mfInbox, rsXiaoGu, 'guxiao@example.com', 'sky', rsMeetingSubject, rsMeetingBody, 1, 9, 40);
  Add(mfInbox, rsYuZhang, 'zhangyu@example.com', 'mint', rsExhibitSubject, rsExhibitBody, 2, 14, 12);
  Add(mfInbox, rsHeSong, 'songhe@example.com', 'peach', rsConcertSubject, rsConcertBody, 3, 17, 9);
  Add(mfDrafts, AccountName, AccountAddress, 'mint', rsWalkSubject, rsWalkBody, 1, 18, 0);
  Items[Count - 1].Fields.Address := 'chenan@example.com';
  Add(mfSent, AccountName, AccountAddress, 'mint', rsVolunteersSubject, rsVolunteersBody, 2, 10, 30);
  Items[Count - 1].Fields.Address := 'zhangyu@example.com';
  Add(mfArchive, rsNingYang, 'yangning@example.com', 'lavender', rsAutumnIssueSubject, rsAutumnIssueBody,
    5, 11, 16, False, True);
  Add(mfArchive, rsWestBridge, 'westbridge@example.com', 'gold', rsBookingSubject, rsBookingBody, 8, 16, 0);
  Add(mfTrash, rsNewsletter, 'newsletter@example.com', 'sky', rsNovemberSubject, rsNovemberBody, 7, 10, 0);
end;

end.
