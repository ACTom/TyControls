
unit board_window;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, Types, Math, Forms, Controls, Graphics, LCLType, LazUTF8,
  tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.Edit, tyControls.ComboBox, tyControls.GlyphButtons, tyControls.Icons.Lucide,
  tyControls.Grid, tyControls.Grid.Layout, tyControls.Painter, tyControls.Types,
  tyControls.Controller, board_data;

type
  TBoardForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    ModeButton, AddButton: TTyGlyphButton;
    AccentPicker, LabelFilter: TTyComboBox;
    Surface, HeaderPanel, FooterPanel, FooterRule: TTyPanel;
    ProjectTitle, StatusLabel: TTyLabel;
    SearchEdit: TTyEdit;
    BoardGrid: TTyStringGrid;
    Icons: TTyLucideIconFont;
    procedure FormCreate(Sender: TObject);
    procedure ModeClick(Sender: TObject);
    procedure AccentChange(Sender: TObject);
    procedure SearchChange(Sender: TObject);
    procedure AddClick(Sender: TObject);
    procedure BoardDraw(Sender: TObject; ACol, ARow: Integer; const ARect: TRect;
      APainter: TTyPainter; var AHandled: Boolean);
    procedure BoardMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure BoardMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure BoardMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure BoardDoubleClick(Sender: TObject);
    procedure BoardKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FTasks: TBoardTasks;
    FVisible: array[TBoardLane] of array of Integer;
    FReady, FDragging: Boolean;
    FSelected, FDownTask, FDropColumn: Integer;
    FPressPoint: TPoint;
    procedure RefreshBoard;
    procedure UpdateStatus;
    procedure UpdateModeButton;
    procedure EditTaskAt(Index: Integer);
    function TaskAt(ACol, ARow: Integer): Integer;
    function ColumnAt(X, Y: Integer): Integer;
    function PaletteColor(const Token: string): TTyColor;
  public
    procedure AfterConstruction; override;
  end;

var
  BoardForm: TBoardForm;

implementation

uses
  board_task_dialog, modern_design_theme;

{$R *.lfm}

resourcestring
  rsAllLabels = 'All tags';
  rsDefaultAccent = 'Default';
  rsOceanAccent = 'Ocean';
  rsFernAccent = 'Fern';
  rsPlumAccent = 'Plum';
  rsUseLight = 'Switch to light mode';
  rsUseDark = 'Switch to dark mode';
  rsLaneWithCount = '%s (%d)';
  rsCounts = '%d tasks · %d complete';
  rsOneTask = '1 task · %d complete';
  rsDropHint = 'Move to %s';
  rsNoResults = 'No tasks match the filters';

const
  LightAccents: array[0..3] of string = ('', '#27678D', '#2B725A', '#7951A0');
  DarkAccents: array[0..3] of string = ('', '#87C9F0', '#80D4AA', '#D0A8EF');
  LabelTokens: array[TBoardTag] of string = ('--design', '--content', '--engineering');

function SolidFill(Color: TTyColor): TTyFill;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkSolid;
  Result.Color := Color;
end;

procedure TBoardForm.FormCreate(Sender: TObject);
var
  LabelTag: TBoardTag;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(Controller);
  FSelected := -1;
  FDownTask := -1;
  FDropColumn := -1;
  FTasks := SampleTasks;
  LabelFilter.Items.Add(rsAllLabels);
  for LabelTag := Low(TBoardTag) to High(TBoardTag) do LabelFilter.Items.Add(TagName(LabelTag));
  LabelFilter.ItemIndex := 0;
  AccentPicker.Items.Add(rsDefaultAccent);
  AccentPicker.Items.Add(rsOceanAccent);
  AccentPicker.Items.Add(rsFernAccent);
  AccentPicker.Items.Add(rsPlumAccent);
  AccentPicker.ItemIndex := 0;
  FReady := True;
  UpdateModeButton;
  RefreshBoard;
  ActiveControl := SearchEdit;
end;

procedure TBoardForm.UpdateModeButton;
begin
  if Controller.Mode = 'light' then
  begin
    ModeButton.GlyphName := 'moon';
    ModeButton.Hint := rsUseDark;
  end
  else
  begin
    ModeButton.GlyphName := 'sun';
    ModeButton.Hint := rsUseLight;
  end;
  ModeButton.AccessibleName := ModeButton.Hint;
end;

procedure TBoardForm.ModeClick(Sender: TObject);
begin
  if Controller.Mode = 'light' then Controller.Mode := 'dark'
  else Controller.Mode := 'light';
  AccentChange(AccentPicker);
  UpdateModeButton;
end;

procedure TBoardForm.AccentChange(Sender: TObject);
var
  Selection: Integer;
begin
  if not FReady then Exit;
  Selection := AccentPicker.ItemIndex;
  if (Selection <= 0) or (Selection > High(LightAccents)) then Controller.ResetAccent
  else if Controller.Mode = 'light' then Controller.SetAccent(LightAccents[Selection])
  else Controller.SetAccent(DarkAccents[Selection]);
  ApplyChromeTheme(Controller);
end;

procedure TBoardForm.SearchChange(Sender: TObject);
begin
  if FReady then RefreshBoard;
end;

procedure TBoardForm.RefreshBoard;
var
  Lane: TBoardLane;
  Index, Count, MaxCount, Row: Integer;
  Query: string;
  SelectedVisible: Boolean;
begin
  Query := UTF8LowerCase(Trim(SearchEdit.Text));
  SelectedVisible := False;
  for Lane := Low(TBoardLane) to High(TBoardLane) do SetLength(FVisible[Lane], 0);
  for Index := 0 to High(FTasks) do
  begin
    if (LabelFilter.ItemIndex > 0) and (LabelFilter.ItemIndex <> Ord(FTasks[Index].LabelTag) + 1) then Continue;
    if (Query <> '') and (Pos(Query, UTF8LowerCase(FTasks[Index].Title + ' ' + FTasks[Index].Details)) = 0) then Continue;
    Lane := FTasks[Index].Lane;
    Count := Length(FVisible[Lane]);
    SetLength(FVisible[Lane], Count + 1);
    FVisible[Lane][Count] := Index;
    if Index = FSelected then SelectedVisible := True;
  end;
  if not SelectedVisible then FSelected := -1;
  MaxCount := 0;
  for Lane := Low(TBoardLane) to High(TBoardLane) do
  begin
    Count := Length(FVisible[Lane]);
    MaxCount := Max(MaxCount, Count);
    BoardGrid.Header.Columns[Ord(Lane)].Text := Format(rsLaneWithCount, [LaneName(Lane), Count]);
  end;
  BoardGrid.RowCount := Max(3, MaxCount);
  for Lane := Low(TBoardLane) to High(TBoardLane) do
    for Row := 0 to BoardGrid.RowCount - 1 do
    begin
      Index := TaskAt(Ord(Lane), Row);
      if Index < 0 then BoardGrid.Cells[Ord(Lane), Row] := ''
      else BoardGrid.Cells[Ord(Lane), Row] := FTasks[Index].Title;
    end;
  UpdateStatus;
  BoardGrid.Invalidate;
end;

procedure TBoardForm.UpdateStatus;
var
  Total: Integer;
  Lane: TBoardLane;
begin
  if FDragging and (FDropColumn >= 0) then
  begin
    StatusLabel.Caption := Format(rsDropHint, [LaneName(TBoardLane(FDropColumn))]);
    Exit;
  end;
  Total := 0;
  for Lane := Low(TBoardLane) to High(TBoardLane) do Inc(Total, Length(FVisible[Lane]));
  case Total of
    0: StatusLabel.Caption := rsNoResults;
    1: StatusLabel.Caption := Format(rsOneTask, [Length(FVisible[blDone])]);
  else
    StatusLabel.Caption := Format(rsCounts, [Total, Length(FVisible[blDone])]);
  end;
end;

function TBoardForm.TaskAt(ACol, ARow: Integer): Integer;
begin
  Result := -1;
  if (ACol < Ord(Low(TBoardLane))) or (ACol > Ord(High(TBoardLane))) then Exit;
  if (ARow >= 0) and (ARow < Length(FVisible[TBoardLane(ACol)])) then
    Result := FVisible[TBoardLane(ACol)][ARow];
end;

function TBoardForm.ColumnAt(X, Y: Integer): Integer;
begin
  Result := -1;
  if (X < 0) or (X >= BoardGrid.ClientWidth) or (Y < 0) or (Y >= BoardGrid.ClientHeight) then Exit;
  Result := BoardGrid.CellAt(X, BoardGrid.Scale96ToForm(18)).Col;
end;

function TBoardForm.PaletteColor(const Token: string): TTyColor;
begin
  Result := Controller.Model.ResolveColorToken(Token, $FF1F2937);
end;

procedure TBoardForm.BoardDraw(Sender: TObject; ACol, ARow: Integer; const ARect: TRect;
  APainter: TTyPainter; var AHandled: Boolean);
var
  Index, P, ChipWidth, CheckIndex, Checks, TrackX, TrackRight: Integer;
  Card, Badge, Track: TRect;
  Task: TBoardTask;
  Border, TrackColor: TTyColor;
  LabelText: string;
begin
  AHandled := True;
  if ACol = FDropColumn then APainter.FillBackground(ARect, SolidFill(PaletteColor('--drop')), 2);
  Index := TaskAt(ACol, ARow);
  if Index < 0 then Exit;
  Task := FTasks[Index];
  Card := ARect;
  InflateRect(Card, -APainter.Scale(7), -APainter.Scale(6));
  P := APainter.Scale(13);
  Border := PaletteColor('--border');
  if Index = FSelected then Border := PaletteColor('--accent');
  APainter.FillBackground(Card, SolidFill(PaletteColor('--card')), 12);
  APainter.StrokeBorder(Card, 12, 1, Border);

  LabelText := TagName(Task.LabelTag);
  ChipWidth := Min(Card.Right - Card.Left - 2 * P,
    APainter.MeasureText(LabelText, 'Segoe UI', 9, 600).cx + APainter.Scale(17));
  Badge := Rect(Card.Left + P, Card.Top + APainter.Scale(11), Card.Left + P + ChipWidth,
    Card.Top + APainter.Scale(33));
  APainter.FillBackground(Badge, SolidFill(PaletteColor(LabelTokens[Task.LabelTag] + '-fill')), 10);
  APainter.DrawText(Badge, LabelText, 'Segoe UI', 9, 600,
    PaletteColor(LabelTokens[Task.LabelTag] + '-ink'), taCenter, tlCenter, True);

  APainter.DrawText(Rect(Card.Left + P, Card.Top + APainter.Scale(36), Card.Right - P,
    Card.Top + APainter.Scale(78)), Task.Title, 'Segoe UI', 12, 600, PaletteColor('--ink'),
    taLeftJustify, tlCenter, True, 0, False, True);
  APainter.DrawText(Rect(Card.Left + P, Card.Bottom - APainter.Scale(31),
    Card.Right - APainter.Scale(68), Card.Bottom - APainter.Scale(8)), PersonName(Task.Assignee),
    'Segoe UI', 10, 400, PaletteColor('--muted'), taLeftJustify, tlCenter, True);

  Checks := TaskCheckCount(Task);
  TrackRight := Card.Right - P;
  TrackX := TrackRight - APainter.Scale(30);
  APainter.DrawText(Rect(TrackX, Card.Bottom - APainter.Scale(33), TrackRight,
    Card.Bottom - APainter.Scale(17)), Format('%d/3', [Checks]), 'Segoe UI', 9, 600,
    PaletteColor('--muted'), taRightJustify, tlCenter, False);
  for CheckIndex := 0 to Ord(High(TBoardCheck)) do
  begin
    Track := Rect(TrackX + APainter.Scale(CheckIndex * 11), Card.Bottom - APainter.Scale(14),
      TrackX + APainter.Scale(CheckIndex * 11 + 8), Card.Bottom - APainter.Scale(11));
    if Checks > CheckIndex then TrackColor := PaletteColor('--accent')
    else TrackColor := PaletteColor('--border');
    APainter.FillBackground(Track, SolidFill(TrackColor), 2);
  end;
end;

procedure TBoardForm.BoardMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Hit: TTyGridHit;
begin
  if Button <> mbLeft then Exit;
  Hit := BoardGrid.CellAt(X, Y);
  FDownTask := TaskAt(Hit.Col, Hit.Row);
  FSelected := FDownTask;
  FPressPoint := Point(X, Y);
  FDragging := False;
  FDropColumn := -1;
  BoardGrid.Invalidate;
end;

procedure TBoardForm.BoardMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  Drop: Integer;
begin
  if not (ssLeft in Shift) then
  begin
    if FDragging then
    begin
      FDragging := False;
      FDropColumn := -1;
      BoardGrid.Cursor := crDefault;
      BoardGrid.Invalidate;
      UpdateStatus;
    end;
    FDownTask := -1;
    Exit;
  end;
  if FDownTask < 0 then Exit;
  if not FDragging then
    FDragging := Max(Abs(X - FPressPoint.X), Abs(Y - FPressPoint.Y)) >= BoardGrid.Scale96ToForm(6);
  if not FDragging then Exit;
  BoardGrid.Cursor := crDrag;
  Drop := ColumnAt(X, Y);
  if Drop = FDropColumn then Exit;
  FDropColumn := Drop;
  BoardGrid.Invalidate;
  UpdateStatus;
end;

procedure TBoardForm.BoardMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Drop: Integer;
begin
  if Button <> mbLeft then Exit;
  Drop := ColumnAt(X, Y);
  if FDragging and (FDownTask >= 0) and (Drop >= 0) then
    FTasks[FDownTask].Lane := TBoardLane(Drop);
  FDragging := False;
  FDownTask := -1;
  FDropColumn := -1;
  BoardGrid.Cursor := crDefault;
  RefreshBoard;
end;

procedure TBoardForm.EditTaskAt(Index: Integer);
var
  Draft: TBoardTask;
  Dialog: TBoardTaskDialog;
  Creating: Boolean;
begin
  Creating := Index < 0;
  if Creating then Draft := Default(TBoardTask)
  else Draft := FTasks[Index];
  Dialog := TBoardTaskDialog.Create(Self);
  try
    if not Dialog.EditTask(Draft, Creating) then Exit;
  finally
    Dialog.Free;
  end;
  if Creating then
  begin
    Index := Length(FTasks);
    SetLength(FTasks, Index + 1);
  end;
  FTasks[Index] := Draft;
  FSelected := Index;
  RefreshBoard;
end;

procedure TBoardForm.AddClick(Sender: TObject);
begin
  EditTaskAt(-1);
end;

procedure TBoardForm.BoardDoubleClick(Sender: TObject);
begin
  if (FSelected >= 0) and not FDragging then EditTaskAt(FSelected);
end;

procedure TBoardForm.BoardKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Col, Row, Index: Integer;
  Lane: TBoardLane;
begin
  if Key in [VK_RETURN, VK_SPACE] then
  begin
    Key := 0;
    BoardDoubleClick(Sender);
    Exit;
  end;
  if not (Key in [VK_LEFT, VK_UP, VK_RIGHT, VK_DOWN]) then Exit;
  Col := 0;
  Row := -1;
  for Lane := Low(TBoardLane) to High(TBoardLane) do
    for Index := 0 to High(FVisible[Lane]) do
      if FVisible[Lane][Index] = FSelected then
      begin
        Col := Ord(Lane);
        Row := Index;
      end;
  if Row < 0 then
  begin
    for Lane := Low(TBoardLane) to High(TBoardLane) do
      if Length(FVisible[Lane]) > 0 then
      begin
        Col := Ord(Lane);
        Row := 0;
        Break;
      end;
  end
  else
  begin
    case Key of
      VK_LEFT: Col := Max(Col - 1, 0);
      VK_RIGHT: Col := Min(Col + 1, Ord(High(TBoardLane)));
      VK_UP: Row := Max(Row - 1, 0);
      VK_DOWN: Inc(Row);
    end;
    Row := Min(Row, High(FVisible[TBoardLane(Col)]));
  end;
  Index := TaskAt(Col, Row);
  if Index >= 0 then
  begin
    FSelected := Index;
    BoardGrid.ScrollIntoView(Col, Row);
  end;
  Key := 0;
  BoardGrid.Invalidate;
end;

procedure TBoardForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
