unit calendar_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  SysUtils, DateUtils;

type
  TCalendarCategory = (ccStudio, ccPersonal, ccCommunity);
  TCalendarCategories = set of TCalendarCategory;

  TPlannerEvent = record
    Title, Location, Notes: string;
    Category: TCalendarCategory;
    StartsAt, EndsAt: TDateTime;
    AllDay: Boolean;
  end;
  TPlannerEvents = array of TPlannerEvent;
  TEventIndices = array of Integer;

  TWeekBlock = record
    EventIndex, StartMinute, EndMinute, Slot, SlotCount: Integer;
  end;
  TWeekBlocks = array of TWeekBlock;

  TEventValidation = (evValid, evTitle, evRange);

const
  AllCategories = [Low(TCalendarCategory)..High(TCalendarCategory)];
  MinutesPerDay = 24 * 60;

function CategoryName(ACategory: TCalendarCategory): string;
function PlannerWeekStart(ADate: TDateTime): TDateTime;
function EventOnDay(const AEvent: TPlannerEvent; ADay: TDateTime): Boolean;
function EventsForDay(const AEvents: TPlannerEvents; ACategories: TCalendarCategories;
  ADay: TDateTime): TEventIndices;
function BuildWeekBlocks(const AEvents: TPlannerEvents; const AIndices: TEventIndices;
  ADay: TDateTime): TWeekBlocks;
function ValidateEvent(const ATitle: string; AStartDate, AStartTime, AEndDate,
  AEndTime: TDateTime; AAllDay: Boolean; out AStart, AEnd: TDateTime): TEventValidation;
function SeedCalendar(AToday: TDateTime): TPlannerEvents;

implementation

resourcestring
  rsStudio = 'Studio';
  rsPersonal = 'Personal';
  rsCommunity = 'Community';
  rsStudioPlanning = 'Studio planning';
  rsLunch = 'Lunch with Jia';
  rsLibrary = 'Library holds ready';
  rsInstall = 'Gallery installation';
  rsProofs = 'Review print proofs';
  rsFilm = 'Courtyard film night';
  rsMarket = 'Market and flowers';
  rsOpenStudio = 'Open studio';
  rsSupplyRun = 'Paper supply run';
  rsRiverWalk = 'River walk';
  rsReading = 'Reading group';
  rsWorkshop = 'Bookbinding workshop';
  rsPickup = 'Pick up library books';
  rsDraft = 'Send the first draft';
  rsCoffee = 'Coffee with Ren';
  rsMural = 'Mural volunteer shift';
  rsSwim = 'Morning swim';
  rsReview = 'Portfolio review';
  rsPotluck = 'Neighborhood potluck';
  rsPlants = 'Water the studio plants';
  rsRoom = 'Workshop 2';
  rsTeaRoom = 'Juniper Tea Room';
  rsLibraryLocation = 'East Branch Library';
  rsGalleryLocation = 'Cedar Street Gallery';
  rsPlanningNotes = 'Bring the print proofs and confirm the wall labels.';
  rsInstallNotes = 'Meet at the loading door. The studio has the hanging tools.';

function CategoryName(ACategory: TCalendarCategory): string;
begin
  case ACategory of
    ccStudio: Result := rsStudio;
    ccPersonal: Result := rsPersonal;
    ccCommunity: Result := rsCommunity;
  end;
end;

function PlannerWeekStart(ADate: TDateTime): TDateTime;
begin
  Result := StartOfTheWeek(ADate);
end;

function EventOnDay(const AEvent: TPlannerEvent; ADay: TDateTime): Boolean;
begin
  ADay := DateOf(ADay);
  Result := (DateOf(AEvent.StartsAt) <= ADay) and
    (CompareDateTime(AEvent.EndsAt, ADay) > 0);
end;

function EventPrecedes(const A, B: TPlannerEvent): Boolean;
begin
  if A.AllDay <> B.AllDay then Exit(A.AllDay);
  Result := CompareDateTime(A.StartsAt, B.StartsAt) < 0;
end;

function EventsForDay(const AEvents: TPlannerEvents; ACategories: TCalendarCategories;
  ADay: TDateTime): TEventIndices;
var
  I, Position: Integer;
begin
  Result := nil;
  for I := 0 to High(AEvents) do
    if (AEvents[I].Category in ACategories) and EventOnDay(AEvents[I], ADay) then
    begin
      Position := Length(Result);
      SetLength(Result, Position + 1);
      while (Position > 0) and EventPrecedes(AEvents[I], AEvents[Result[Position - 1]]) do
      begin
        Result[Position] := Result[Position - 1];
        Dec(Position);
      end;
      Result[Position] := I;
    end;
end;

function BlockMinute(AValue, ADay: TDateTime): Integer;
begin
  if DateOf(AValue) < ADay then Exit(0);
  if DateOf(AValue) > ADay then Exit(MinutesPerDay);
  Result := 60 * HourOf(AValue) + MinuteOf(AValue);
end;

function BuildWeekBlocks(const AEvents: TPlannerEvents; const AIndices: TEventIndices;
  ADay: TDateTime): TWeekBlocks;
var
  EventIndex, Slot, GroupStart, GroupEnd: Integer;
  SlotEnds: array of Integer;
  Event: TPlannerEvent;
  Block: TWeekBlock;

  procedure FinishGroup;
  var
    I: Integer;
  begin
    for I := GroupStart to High(Result) do
      Result[I].SlotCount := Length(SlotEnds);
    GroupStart := Length(Result);
    SetLength(SlotEnds, 0);
  end;

begin
  Result := nil;
  SlotEnds := nil;
  ADay := DateOf(ADay);
  GroupStart := 0;
  GroupEnd := 0;
  for EventIndex in AIndices do
  begin
    Event := AEvents[EventIndex];
    if Event.AllDay then Continue;
    Block.EventIndex := EventIndex;
    Block.StartMinute := BlockMinute(Event.StartsAt, ADay);
    Block.EndMinute := BlockMinute(Event.EndsAt, ADay);
    if Block.StartMinute >= GroupEnd then
    begin
      FinishGroup;
      GroupEnd := 0;
    end;
    Slot := 0;
    while (Slot < Length(SlotEnds)) and (SlotEnds[Slot] > Block.StartMinute) do Inc(Slot);
    if Slot = Length(SlotEnds) then SetLength(SlotEnds, Slot + 1);
    SlotEnds[Slot] := Block.EndMinute;
    Block.Slot := Slot;
    Block.SlotCount := 1;
    if Block.EndMinute > GroupEnd then GroupEnd := Block.EndMinute;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Block;
  end;
  FinishGroup;
end;

function ValidateEvent(const ATitle: string; AStartDate, AStartTime, AEndDate,
  AEndTime: TDateTime; AAllDay: Boolean; out AStart, AEnd: TDateTime): TEventValidation;
begin
  if Trim(ATitle) = '' then Exit(evTitle);
  if AAllDay then
  begin
    if DateOf(AEndDate) < DateOf(AStartDate) then Exit(evRange);
    AStart := DateOf(AStartDate);
    AEnd := IncDay(DateOf(AEndDate));
  end
  else
  begin
    AStart := ComposeDateTime(AStartDate, AStartTime);
    AEnd := ComposeDateTime(AEndDate, AEndTime);
    if CompareDateTime(AStart, AEnd) >= 0 then Exit(evRange);
  end;
  Result := evValid;
end;

function SeedCalendar(AToday: TDateTime): TPlannerEvents;
var
  MonthStart, WeekStart: TDateTime;

  procedure Add(const ATitle: string; ACategory: TCalendarCategory; ADay: TDateTime;
    AHour, AMinute, ADuration: Integer; const ALocation: string = '';
    const ANotes: string = '');
  var
    Event: TPlannerEvent;
  begin
    Event.Title := ATitle;
    Event.Location := ALocation;
    Event.Notes := ANotes;
    Event.Category := ACategory;
    Event.AllDay := AHour < 0;
    if Event.AllDay then
    begin
      Event.StartsAt := ADay;
      Event.EndsAt := IncDay(ADay, ADuration);
    end
    else
    begin
      Event.StartsAt := ComposeDateTime(ADay, EncodeTime(AHour, AMinute, 0, 0));
      Event.EndsAt := IncMinute(Event.StartsAt, ADuration);
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Event;
  end;

begin
  Result := nil;
  AToday := DateOf(AToday);
  MonthStart := StartOfTheMonth(AToday);
  WeekStart := PlannerWeekStart(AToday);

  Add(rsLibrary, ccPersonal, AToday, -1, 0, 1, rsLibraryLocation);
  Add(rsStudioPlanning, ccStudio, AToday, 9, 0, 90, rsRoom, rsPlanningNotes);
  Add(rsLunch, ccPersonal, AToday, 12, 30, 75, rsTeaRoom);
  Add(rsFilm, ccCommunity, AToday, 17, 30, 120, rsGalleryLocation);

  Add(rsReview, ccStudio, WeekStart, 10, 30, 60, rsRoom);
  Add(rsSwim, ccPersonal, IncDay(WeekStart, 1), 8, 0, 45);
  Add(rsProofs, ccStudio, IncDay(WeekStart, 1), 14, 0, 100, rsRoom);
  Add(rsReading, ccCommunity, IncDay(WeekStart, 2), 15, 0, 90, rsLibraryLocation);
  Add(rsInstall, ccStudio, IncDay(WeekStart, 3), -1, 0, 2, rsGalleryLocation, rsInstallNotes);
  Add(rsCoffee, ccPersonal, IncDay(WeekStart, 3), 10, 0, 50, rsTeaRoom);
  Add(rsMural, ccCommunity, IncDay(WeekStart, 4), 13, 0, 125);
  Add(rsMarket, ccPersonal, IncDay(WeekStart, 5), 9, 30, 60);
  Add(rsWorkshop, ccCommunity, IncDay(WeekStart, 5), 13, 0, 130, rsRoom);
  Add(rsRiverWalk, ccPersonal, IncDay(WeekStart, 6), 11, 0, 75);

  Add(rsDraft, ccStudio, IncDay(MonthStart, 3), 10, 0, 30);
  Add(rsPickup, ccPersonal, IncDay(MonthStart, 5), 11, 30, 45, rsLibraryLocation);
  Add(rsOpenStudio, ccStudio, IncDay(MonthStart, 8), 14, 0, 120, rsRoom);
  Add(rsSupplyRun, ccStudio, IncDay(MonthStart, 11), 16, 0, 45);
  Add(rsPotluck, ccCommunity, IncDay(MonthStart, 14), 18, 0, 120);
  Add(rsPlants, ccStudio, IncDay(MonthStart, 17), -1, 0, 1);
  Add(rsRiverWalk, ccPersonal, IncDay(MonthStart, 20), 11, 0, 60);
  Add(rsReading, ccCommunity, IncDay(MonthStart, 22), 15, 30, 90, rsLibraryLocation);
  Add(rsCoffee, ccPersonal, IncDay(MonthStart, 24), 9, 30, 45, rsTeaRoom);
  Add(rsOpenStudio, ccStudio, IncDay(MonthStart, 26), 12, 30, 120, rsRoom);
end;

end.
