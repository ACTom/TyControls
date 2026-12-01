unit chat_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TChatId = (chScreening, chYao, chWeekend, chHe, chLin, chZhou, chZhu, chMan);
  TContactGroup = (cgNone, cgStudio, cgFriends, cgFamily);

  TChatMessage = record
    Author, Initial, Tone, Stamp, Text: string;
    Mine: Boolean;
  end;

  TChat = record
    Id: TChatId;
    Name, Initial, Tone, Details, Draft: string;
    ContactGroup: TContactGroup;
    Unread: Integer;
    InRecents: Boolean;
    Messages: array of TChatMessage;
  end;

  PChat = ^TChat;
  TChats = array[TChatId] of TChat;

const
  ToneFern = '--chat-fern';
  ToneBlue = '--chat-blue';
  TonePeach = '--chat-peach';
  ToneLilac = '--chat-lilac';
  ToneGold = '--chat-gold';

resourcestring
  rsSelfName = 'Rowan';
  rsSelfInitial = 'R';

procedure SeedChats(out AChats: TChats);
procedure AddMessage(var AChat: TChat; const AAuthor, AInitial, ATone, AStamp,
  AText: string; AMine: Boolean = False);
function Preview(const AChat: TChat): string;
function ContactGroupName(AGroup: TContactGroup): string;

implementation

uses SysUtils;

resourcestring
  rsStudio = 'Studio';
  rsFriends = 'Friends';
  rsFamily = 'Family';
  rsGroupDetails = 'Group chat, %d members';
  rsStartChat = 'Start chatting';
  rsOwnPreview = 'Me: %s';
  rsGroupPreview = '%s: %s';

  rsScreeningName = 'Trailside Film Club';
  rsScreeningInitial = 'F';
  rsWeekendName = 'Weekend Walks';
  rsWeekendInitial = 'W';
  rsYaoName = 'Maya';
  rsYaoInitial = 'M';
  rsHeName = 'Ellis';
  rsHeInitial = 'E';
  rsLinName = 'Drew';
  rsLinInitial = 'D';
  rsZhouName = 'Avery';
  rsZhouInitial = 'A';
  rsZhuName = 'Ivy';
  rsZhuInitial = 'I';
  rsManName = 'Sam';
  rsManInitial = 'S';

  rsScreeningAsk = 'Is anyone passing the old station this afternoon? Our roll of film is ready for pickup.';
  rsScreeningPickup = 'I''ll pass by at two. Send me the pickup code.';
  rsScreeningBench = 'I''m nearby too. Let''s meet at the bench outside after you pick it up.';
  rsScreeningPhotos = 'Sounds good. The prints from last time are ready. I''ll bring them.';
  rsYaoBooklet = 'I finished the booklet you lent me.';
  rsYaoReturn = 'I''ll bring it on Thursday after work.';
  rsWeekendRoute = 'I''d like to take the north trail on Saturday.';
  rsWeekendGate = 'Let''s meet at the east gate instead. See you at nine.';
  rsHeMusic = 'I put the music at the start of the second scene for now. We can adjust it after everyone has a listen.';
  rsLinSeat = 'I saved you a seat by the window.';
  rsZhouBookshop = 'The new bookshop is next to the old post office.';

function ContactGroupName(AGroup: TContactGroup): string;
begin
  case AGroup of
    cgStudio: Result := rsStudio;
    cgFriends: Result := rsFriends;
    cgFamily: Result := rsFamily;
  else
    Result := '';
  end;
end;

procedure AddMessage(var AChat: TChat; const AAuthor, AInitial, ATone, AStamp,
  AText: string; AMine: Boolean);
begin
  SetLength(AChat.Messages, Length(AChat.Messages) + 1);
  with AChat.Messages[High(AChat.Messages)] do
  begin
    Author := AAuthor;
    Initial := AInitial;
    Tone := ATone;
    Stamp := AStamp;
    Text := AText;
    Mine := AMine;
  end;
end;

function Preview(const AChat: TChat): string;
var
  Last: TChatMessage;
begin
  if Length(AChat.Messages) = 0 then Exit(rsStartChat);
  Last := AChat.Messages[High(AChat.Messages)];
  Result := StringReplace(Last.Text, #13, '', [rfReplaceAll]);
  Result := StringReplace(Result, #10, ' ', [rfReplaceAll]);
  if Last.Mine then
    Result := Format(rsOwnPreview, [Result])
  else if AChat.ContactGroup = cgNone then
    Result := Format(rsGroupPreview, [Last.Author, Result]);
end;

procedure SeedChats(out AChats: TChats);
  procedure DefineChat(AId: TChatId; const AName, AInitial, ATone, ADetails: string;
    AGroup: TContactGroup; AUnread: Integer; AInRecents: Boolean = True);
  begin
    AChats[AId].Id := AId;
    AChats[AId].Name := AName;
    AChats[AId].Initial := AInitial;
    AChats[AId].Tone := ATone;
    AChats[AId].Details := ADetails;
    AChats[AId].ContactGroup := AGroup;
    AChats[AId].Unread := AUnread;
    AChats[AId].InRecents := AInRecents;
  end;

  procedure DirectMessage(AId: TChatId; const AStamp, AText: string);
  begin
    with AChats[AId] do
      AddMessage(AChats[AId], Name, Initial, Tone, AStamp, AText);
  end;

begin
  DefineChat(chScreening, rsScreeningName, rsScreeningInitial, ToneFern,
    Format(rsGroupDetails, [6]), cgNone, 0);
  AddMessage(AChats[chScreening], rsYaoName, rsYaoInitial, TonePeach, '09:36', rsScreeningAsk);
  AddMessage(AChats[chScreening], rsHeName, rsHeInitial, ToneBlue, '09:38', rsScreeningPickup);
  AddMessage(AChats[chScreening], rsSelfName, rsSelfInitial, ToneFern, '09:40', rsScreeningBench, True);
  AddMessage(AChats[chScreening], rsYaoName, rsYaoInitial, TonePeach, '09:42', rsScreeningPhotos);

  DefineChat(chYao, rsYaoName, rsYaoInitial, TonePeach, rsStudio, cgStudio, 2);
  DirectMessage(chYao, '09:16', rsYaoBooklet);
  DirectMessage(chYao, '09:25', rsYaoReturn);

  DefineChat(chWeekend, rsWeekendName, rsWeekendInitial, ToneGold,
    Format(rsGroupDetails, [9]), cgNone, 3);
  AddMessage(AChats[chWeekend], rsLinName, rsLinInitial, ToneLilac, '08:50', rsWeekendRoute);
  AddMessage(AChats[chWeekend], rsZhuName, rsZhuInitial, ToneFern, '09:02', rsWeekendGate);

  DefineChat(chHe, rsHeName, rsHeInitial, ToneBlue, rsStudio, cgStudio, 0);
  DirectMessage(chHe, '08:47', rsHeMusic);

  DefineChat(chLin, rsLinName, rsLinInitial, ToneLilac, rsFriends, cgFriends, 0);
  DirectMessage(chLin, '08:32', rsLinSeat);

  DefineChat(chZhou, rsZhouName, rsZhouInitial, ToneGold, rsFriends, cgFriends, 0);
  DirectMessage(chZhou, '08:14', rsZhouBookshop);

  DefineChat(chZhu, rsZhuName, rsZhuInitial, ToneFern, rsFriends, cgFriends, 0, False);
  DefineChat(chMan, rsManName, rsManInitial, TonePeach, rsFamily, cgFamily, 0, False);
end;

end.
