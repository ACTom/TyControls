
unit board_data;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TBoardLane = (blBacklog, blProgress, blReview, blDone);
  TBoardTag = (btDesign, btContent, btEngineering);
  TBoardPerson = (bpUnassigned, bpMaya, bpFelix, bpRui, bpLeah);
  TBoardCheck = (bcBrief, bcDelivery, bcReview);

  TBoardTask = record
    Title: string;
    Details: string;
    Lane: TBoardLane;
    LabelTag: TBoardTag;
    Assignee: TBoardPerson;
    Checked: set of TBoardCheck;
  end;

  TBoardTasks = array of TBoardTask;

function LaneName(Value: TBoardLane): string;
function TagName(Value: TBoardTag): string;
function PersonName(Value: TBoardPerson): string;
function CheckName(Value: TBoardCheck): string;
function TaskCheckCount(const Task: TBoardTask): Integer;
function SampleTasks: TBoardTasks;

implementation

resourcestring
  rsBacklog = 'To do';
  rsProgress = 'In progress';
  rsReview = 'In review';
  rsDone = 'Done';
  rsDesign = 'Design';
  rsContent = 'Content';
  rsEngineering = 'Engineering';
  rsNobody = 'Unassigned';
  rsMaya = 'Maya Chen';
  rsFelix = 'Felix Park';
  rsRui = 'Rui Lin';
  rsLeah = 'Leah Morgan';
  rsBrief = 'Confirm the brief';
  rsDelivery = 'Prepare the update';
  rsApprove = 'Get a second review';
  rsTask1 = 'Map the onboarding flow';
  rsTask1Detail = 'Sketch the path from opening the welcome page to completing the first project.';
  rsTask2 = 'Write the help center intro';
  rsTask2Detail = 'Draft a short introduction that points new readers to setup and account help.';
  rsTask3 = 'Review keyboard shortcuts';
  rsTask3Detail = 'Check the navigation and editor shortcuts against the latest help page.';
  rsTask4 = 'Design the pricing cards';
  rsTask4Detail = 'Use clear labels and align the plan features across all three cards.';
  rsTask5 = 'Update the navigation';
  rsTask5Detail = 'Connect the new top-level destinations and verify the selected state.';
  rsTask6 = 'Prepare launch screenshots';
  rsTask6Detail = 'Capture the setup, workspace and account screens using the sample project.';
  rsTask7 = 'Proofread release notes';
  rsTask7Detail = 'Check feature names and links before the notes go live.';
  rsTask8 = 'Verify the responsive layout';
  rsTask8Detail = 'Check the new pages at compact and wide window widths.';
  rsTask9 = 'Choose the launch palette';
  rsTask9Detail = 'Record the selected accent and the matching light and dark surfaces.';
  rsTask10 = 'Set up the demo workspace';
  rsTask10Detail = 'Load the example data and make sure the welcome path is ready to show.';

function LaneName(Value: TBoardLane): string;
begin
  case Value of
    blBacklog: Result := rsBacklog;
    blProgress: Result := rsProgress;
    blReview: Result := rsReview;
    blDone: Result := rsDone;
  end;
end;

function TagName(Value: TBoardTag): string;
begin
  case Value of
    btDesign: Result := rsDesign;
    btContent: Result := rsContent;
    btEngineering: Result := rsEngineering;
  end;
end;

function PersonName(Value: TBoardPerson): string;
begin
  case Value of
    bpUnassigned: Result := rsNobody;
    bpMaya: Result := rsMaya;
    bpFelix: Result := rsFelix;
    bpRui: Result := rsRui;
    bpLeah: Result := rsLeah;
  end;
end;

function CheckName(Value: TBoardCheck): string;
begin
  case Value of
    bcBrief: Result := rsBrief;
    bcDelivery: Result := rsDelivery;
    bcReview: Result := rsApprove;
  end;
end;

function TaskCheckCount(const Task: TBoardTask): Integer;
var
  Check: TBoardCheck;
begin
  Result := 0;
  for Check := Low(TBoardCheck) to High(TBoardCheck) do
    if Check in Task.Checked then Inc(Result);
end;

function SampleTasks: TBoardTasks;
var
  Tasks: TBoardTasks;

  procedure Add(const Title, Details: string; Lane: TBoardLane; LabelTag: TBoardTag;
    Assignee: TBoardPerson; CheckCount: Integer);
  var
    Index: Integer;
    Check: TBoardCheck;
  begin
    Index := Length(Tasks);
    SetLength(Tasks, Index + 1);
    Tasks[Index].Title := Title;
    Tasks[Index].Details := Details;
    Tasks[Index].Lane := Lane;
    Tasks[Index].LabelTag := LabelTag;
    Tasks[Index].Assignee := Assignee;
    for Check := Low(TBoardCheck) to High(TBoardCheck) do
      if Ord(Check) < CheckCount then Include(Tasks[Index].Checked, Check);
  end;

begin
  Tasks := nil;
  Add(rsTask1, rsTask1Detail, blBacklog, btDesign, bpMaya, 0);
  Add(rsTask2, rsTask2Detail, blBacklog, btContent, bpLeah, 1);
  Add(rsTask3, rsTask3Detail, blBacklog, btEngineering, bpUnassigned, 0);
  Add(rsTask4, rsTask4Detail, blProgress, btDesign, bpMaya, 1);
  Add(rsTask5, rsTask5Detail, blProgress, btEngineering, bpFelix, 2);
  Add(rsTask6, rsTask6Detail, blProgress, btContent, bpRui, 1);
  Add(rsTask7, rsTask7Detail, blReview, btContent, bpLeah, 2);
  Add(rsTask8, rsTask8Detail, blReview, btEngineering, bpFelix, 2);
  Add(rsTask9, rsTask9Detail, blDone, btDesign, bpMaya, 3);
  Add(rsTask10, rsTask10Detail, blDone, btEngineering, bpRui, 3);
  Result := Tasks;
end;

end.
