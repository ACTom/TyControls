unit admin_requests_data;

{$mode objfpc}{$H+}{$codepage utf8}

{ Purchase and service requests: what New request submits and My requests lists.
  The book is shared by both pages, so a request submitted on one shows on the other. }

interface

uses
  Classes, SysUtils, tyControls.Types, admin_data;

type
  TRequestStatus = (rqDraft, rqInReview, rqApproved, rqReturned);
  TRequestKind = (rkPurchase, rkReimbursement, rkService, rkOther);

  TRequestEntry = record
    ID: Integer;
    Title, Location, Approvers, Note: string;
    Labels: array[0..1] of string;
    Kind: TRequestKind;
    Amount: Double;
    DepartmentID: Integer;
    Submitted, Due, Changed: TDateTime;
    Status: TRequestStatus;
    { The approval stage the request is at: 0 submitted, 1 manager review, 2 finance
      review. A returned request keeps the stage that returned it. }
    Stage: Integer;
    Urgent: Boolean;
    Rating: Double;
    { What New request asks for beyond the essentials. The sample requests leave them at
      zero: no label colour (fully transparent), no priority, no progress notices. }
    LabelColor: TTyColor;
    Priority: Integer;
    NotifyBy: string;
  end;
  TRequestEntries = array of TRequestEntry;
  PDirectoryEntries = ^TDirectoryEntries;

  TAdminRequestBook = class(TComponent)
  private
    FEntries: TRequestEntries;
    FDepartments: PManagementEntries;
    FUsers: PDirectoryEntries;
    FOnChanged: TNotifyEvent;
  public
    constructor Create(AOwner: TComponent); override;
    procedure Bind(ADepartments: PManagementEntries; AUsers: PDirectoryEntries);
    function Add(const AEntry: TRequestEntry): Integer;
    procedure Update(AIndex: Integer; const AEntry: TRequestEntry; ANotify: Boolean = True);
    function NextID: Integer;
    procedure Changed;
    function DepartmentName(AID: Integer): string;
    function CountWith(AStatus: TRequestStatus): Integer;
    property Entries: TRequestEntries read FEntries write FEntries;
    property Departments: PManagementEntries read FDepartments;
    property Users: PDirectoryEntries read FUsers;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;

const
  StageCount = 4;

resourcestring
  rsNameSeparator = ', ';

function RequestBook(AOwner: TComponent): TAdminRequestBook;
{ The sample data's today: the rest of the workspace is dated November 2025. }
function DemoToday: TDateTime;
function RequestKindName(AKind: TRequestKind): string;
function RequestStatusName(AStatus: TRequestStatus): string;
function StageName(AStage: Integer): string;
{ A stage's title on the approval rail: shorter than StageName, so four fit a narrow card. }
function StageStepTitle(AStage: Integer): string;
function RequestCode(AID: Integer): string;
function MoneyText(AValue: Double): string;
{ The approvers of a request, in order: AEntry.Approvers split at rsNameSeparator. }
function ApproverNames(const AApprovers: string): TStringArray;

implementation

uses
  DateUtils;

resourcestring
  rsKindPurchase = 'Purchase';
  rsKindReimbursement = 'Reimbursement';
  rsKindService = 'Service';
  rsKindOther = 'Other';
  rsStatusDraft = 'Draft';
  rsStatusInReview = 'In review';
  rsStatusApproved = 'Approved';
  rsStatusReturned = 'Returned';
  rsStageSubmitted = 'Submitted';
  rsStageManager = 'Manager review';
  rsStageFinance = 'Finance review';
  rsStageDone = 'Done';
  rsStepManager = 'Manager';
  rsStepFinance = 'Finance';
  rsRequestCode = 'REQ-%d';
  rsMoney = '¥%s';
  rsRequest01 = 'Laptops for the Platform team';
  rsRequest02 = 'Conference travel to Shenzhen';
  rsRequest03 = 'Annual design tool licences';
  rsRequest04 = 'Replace the office printer';
  rsRequest05 = 'Team offsite catering';
  rsRequest06 = 'Cloud credits top-up';
  rsRequest07 = 'Customer gift boxes';
  rsRequest08 = 'Monitor arms for Support';
  rsRequest09 = 'Training course fees';
  rsRequest10 = 'Network switch maintenance';
  rsRequest11 = 'Taxi receipts for November';
  rsRequest12 = 'Booth space at the trade fair';
  rsLabelHardware = 'Hardware';
  rsLabelBudget = 'Q4 budget';
  rsLabelTravel = 'Travel';
  rsLabelSoftware = 'Software';
  rsLabelEvent = 'Event';
  rsLabelCloud = 'Cloud';
  rsLabelGifts = 'Customer care';
  rsLabelFacilities = 'Facilities';
  rsLabelTraining = 'Training';
  rsLocationHangzhou = 'East China / Zhejiang / Hangzhou';
  rsLocationNingbo = 'East China / Zhejiang / Ningbo';
  rsLocationChaoyang = 'North China / Beijing / Chaoyang';
  rsLocationShenzhen = 'South China / Guangdong / Shenzhen';
  rsLocationGuangzhou = 'South China / Guangdong / Guangzhou';
  rsApproversA = 'Qinghe Gu, Yunchuan Song';
  rsApproversB = 'Jingming Zhou, Yunchuan Song';
  rsApproversC = 'Qinghe Gu';
  rsNoteQuote = 'Attach the supplier quote and resubmit.';
  rsNoteQuantity = 'Reduce the quantity to 40 boxes.';
  rsNoteBudget = 'Split the cost across two quarters.';

constructor TAdminRequestBook.Create(AOwner: TComponent);
type
  TTemplate = record
    Kind: TRequestKind;
    Amount: Double;
    Department, Location, Approvers: Integer;
    Status: TRequestStatus;
    Stage: Integer;
    Urgent: Boolean;
    Rating: Double;
  end;
const
  Templates: array[0..11] of TTemplate = (
    (Kind: rkPurchase; Amount: 18600; Department: 5; Location: 0; Approvers: 0; Status: rqInReview; Stage: 2; Urgent: True; Rating: 0),
    (Kind: rkReimbursement; Amount: 4320; Department: 6; Location: 3; Approvers: 2; Status: rqApproved; Stage: 3; Urgent: False; Rating: 4.5),
    (Kind: rkPurchase; Amount: 9800; Department: 3; Location: 0; Approvers: 0; Status: rqReturned; Stage: 2; Urgent: False; Rating: 0),
    (Kind: rkService; Amount: 2150; Department: 4; Location: 1; Approvers: 2; Status: rqInReview; Stage: 1; Urgent: False; Rating: 0),
    (Kind: rkOther; Amount: 3600; Department: 3; Location: 0; Approvers: 2; Status: rqDraft; Stage: 0; Urgent: False; Rating: 0),
    (Kind: rkPurchase; Amount: 25000; Department: 5; Location: 2; Approvers: 1; Status: rqApproved; Stage: 3; Urgent: True; Rating: 4),
    (Kind: rkPurchase; Amount: 6480; Department: 6; Location: 4; Approvers: 0; Status: rqReturned; Stage: 1; Urgent: False; Rating: 0),
    (Kind: rkPurchase; Amount: 1890; Department: 4; Location: 1; Approvers: 2; Status: rqApproved; Stage: 3; Urgent: False; Rating: 5),
    (Kind: rkReimbursement; Amount: 3200; Department: 2; Location: 0; Approvers: 2; Status: rqInReview; Stage: 1; Urgent: False; Rating: 0),
    (Kind: rkService; Amount: 7400; Department: 1; Location: 2; Approvers: 1; Status: rqInReview; Stage: 2; Urgent: True; Rating: 0),
    (Kind: rkReimbursement; Amount: 386; Department: 7; Location: 0; Approvers: 2; Status: rqApproved; Stage: 3; Urgent: False; Rating: 3.5),
    (Kind: rkPurchase; Amount: 32000; Department: 6; Location: 4; Approvers: 0; Status: rqDraft; Stage: 0; Urgent: False; Rating: 0));
  RequestCount = 150;
  NewestID = 2156;
var
  I, T: Integer;
  Today: TDateTime;
  Entry: TRequestEntry;

  function TitleOf(AIndex: Integer): string;
  begin
    case AIndex of
      0: Result := rsRequest01;
      1: Result := rsRequest02;
      2: Result := rsRequest03;
      3: Result := rsRequest04;
      4: Result := rsRequest05;
      5: Result := rsRequest06;
      6: Result := rsRequest07;
      7: Result := rsRequest08;
      8: Result := rsRequest09;
      9: Result := rsRequest10;
      10: Result := rsRequest11;
    else
      Result := rsRequest12;
    end;
  end;

  function LabelOf(AIndex, ASlot: Integer): string;
  const
    Slots: array[0..11, 0..1] of Integer = ((0, 1), (2, -1), (3, 1), (7, -1), (4, -1),
      (5, 1), (6, -1), (0, 7), (8, -1), (0, 7), (2, -1), (4, 1));
  begin
    case Slots[AIndex, ASlot] of
      0: Result := rsLabelHardware;
      1: Result := rsLabelBudget;
      2: Result := rsLabelTravel;
      3: Result := rsLabelSoftware;
      4: Result := rsLabelEvent;
      5: Result := rsLabelCloud;
      6: Result := rsLabelGifts;
      7: Result := rsLabelFacilities;
      8: Result := rsLabelTraining;
    else
      Result := '';
    end;
  end;

  function LocationOf(AIndex: Integer): string;
  begin
    case AIndex of
      0: Result := rsLocationHangzhou;
      1: Result := rsLocationNingbo;
      2: Result := rsLocationChaoyang;
      3: Result := rsLocationShenzhen;
    else
      Result := rsLocationGuangzhou;
    end;
  end;

  function ApproversOf(AIndex: Integer): string;
  begin
    case AIndex of
      0: Result := rsApproversA;
      1: Result := rsApproversB;
    else
      Result := rsApproversC;
    end;
  end;

begin
  inherited Create(AOwner);
  Today := DemoToday;
  SetLength(FEntries, RequestCount);
  for I := 0 to RequestCount - 1 do
  begin
    T := I mod Length(Templates);
    Entry := Default(TRequestEntry);
    Entry.ID := NewestID - I;
    Entry.Title := TitleOf(T);
    Entry.Kind := Templates[T].Kind;
    { Older copies of a template cost a little less each round, so a page of the
      archive does not repeat the first one. }
    Entry.Amount := Templates[T].Amount - (I div Length(Templates)) * 40;
    if Entry.Amount < 50 then Entry.Amount := Templates[T].Amount;
    Entry.DepartmentID := Templates[T].Department;
    Entry.Location := LocationOf(Templates[T].Location);
    Entry.Approvers := ApproversOf(Templates[T].Approvers);
    Entry.Labels[0] := LabelOf(T, 0);
    Entry.Labels[1] := LabelOf(T, 1);
    Entry.Urgent := Templates[T].Urgent;
    Entry.Submitted := IncHour(Today - I * 0.62, 9 + (I * 7) mod 9);
    Entry.Due := Trunc(Entry.Submitted) + 14 + T mod 5;
    { Decided some hours later, but never after the sample's today. }
    Entry.Changed := Entry.Submitted + 0.4 + (T mod 3) * 0.6;
    if Entry.Changed > Today + 0.75 then Entry.Changed := Today + 0.75;
    if I < Length(Templates) then
    begin
      Entry.Status := Templates[T].Status;
      Entry.Stage := Templates[T].Stage;
      Entry.Rating := Templates[T].Rating;
    end
    else if I mod 9 = 4 then
    begin
      { The archive: mostly approved, with the odd request sent back. }
      Entry.Status := rqReturned;
      Entry.Stage := 1 + I mod 2;
    end
    else
    begin
      Entry.Status := rqApproved;
      Entry.Stage := StageCount - 1;
      Entry.Rating := 3 + (I mod 5) * 0.5;
    end;
    if Entry.Status = rqReturned then
      case I mod 3 of
        0: Entry.Note := rsNoteQuote;
        1: Entry.Note := rsNoteQuantity;
      else
        Entry.Note := rsNoteBudget;
      end;
    if Entry.Status = rqDraft then Entry.Changed := Entry.Submitted;
    FEntries[I] := Entry;
  end;
  { The two hand-written returns keep the notes their titles call for. }
  FEntries[2].Note := rsNoteQuote;
  FEntries[6].Note := rsNoteQuantity;
end;

procedure TAdminRequestBook.Bind(ADepartments: PManagementEntries; AUsers: PDirectoryEntries);
begin
  FDepartments := ADepartments;
  FUsers := AUsers;
end;

function TAdminRequestBook.Add(const AEntry: TRequestEntry): Integer;
begin
  Insert(AEntry, FEntries, 0);
  Result := 0;
  Changed;
end;

procedure TAdminRequestBook.Update(AIndex: Integer; const AEntry: TRequestEntry;
  ANotify: Boolean);
begin
  if (AIndex < 0) or (AIndex > High(FEntries)) then Exit;
  FEntries[AIndex] := AEntry;
  if ANotify then Changed;
end;

function TAdminRequestBook.NextID: Integer;
var
  Entry: TRequestEntry;
begin
  Result := 1;
  for Entry in FEntries do
    if Entry.ID >= Result then Result := Entry.ID + 1;
end;

procedure TAdminRequestBook.Changed;
begin
  if Assigned(FOnChanged) then FOnChanged(Self);
end;

function TAdminRequestBook.DepartmentName(AID: Integer): string;
var
  Index: Integer;
begin
  Result := '';
  if FDepartments = nil then Exit;
  Index := ManagementIndex(FDepartments^, AID);
  if Index >= 0 then Result := FDepartments^[Index].Name;
end;

function TAdminRequestBook.CountWith(AStatus: TRequestStatus): Integer;
var
  Entry: TRequestEntry;
begin
  Result := 0;
  for Entry in FEntries do
    if Entry.Status = AStatus then Inc(Result);
end;

function RequestBook(AOwner: TComponent): TAdminRequestBook;
var
  Index: Integer;
begin
  for Index := 0 to AOwner.ComponentCount - 1 do
    if AOwner.Components[Index] is TAdminRequestBook then
      Exit(TAdminRequestBook(AOwner.Components[Index]));
  Result := TAdminRequestBook.Create(AOwner);
end;

function DemoToday: TDateTime;
begin
  Result := EncodeDate(2025, 11, 30);
end;

function RequestKindName(AKind: TRequestKind): string;
begin
  case AKind of
    rkPurchase: Result := rsKindPurchase;
    rkReimbursement: Result := rsKindReimbursement;
    rkService: Result := rsKindService;
  else
    Result := rsKindOther;
  end;
end;

function RequestStatusName(AStatus: TRequestStatus): string;
begin
  case AStatus of
    rqDraft: Result := rsStatusDraft;
    rqInReview: Result := rsStatusInReview;
    rqApproved: Result := rsStatusApproved;
  else
    Result := rsStatusReturned;
  end;
end;

function StageName(AStage: Integer): string;
begin
  case AStage of
    0: Result := rsStageSubmitted;
    1: Result := rsStageManager;
    2: Result := rsStageFinance;
  else
    Result := rsStageDone;
  end;
end;

function StageStepTitle(AStage: Integer): string;
begin
  case AStage of
    1: Result := rsStepManager;
    2: Result := rsStepFinance;
  else
    Result := StageName(AStage);
  end;
end;

function RequestCode(AID: Integer): string;
begin
  Result := Format(rsRequestCode, [AID]);
end;

function MoneyText(AValue: Double): string;
begin
  Result := Format(rsMoney, [FormatFloat('#,##0.00', AValue)]);
end;

function ApproverNames(const AApprovers: string): TStringArray;
var
  Rest, Separator: string;
  At: Integer;
begin
  Result := nil;
  Separator := Trim(rsNameSeparator);
  if Separator = '' then Separator := rsNameSeparator;
  Rest := AApprovers;
  while Trim(Rest) <> '' do
  begin
    At := Pos(Separator, Rest);
    if At = 0 then At := Length(Rest) + 1;
    Insert(Trim(Copy(Rest, 1, At - 1)), Result, Length(Result));
    Delete(Rest, 1, At + Length(Separator) - 1);
  end;
end;

end.
