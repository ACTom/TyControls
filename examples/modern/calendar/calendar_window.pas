unit calendar_window;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  Classes, SysUtils, DateUtils, Math, Types, Forms, Controls, Graphics, LCLType,
  tyControls.Form, tyControls.Panel, tyControls.TyLabel, tyControls.Button,
  tyControls.GlyphButtons, tyControls.Icons.Lucide, tyControls.ComboBox,
  tyControls.Calendar, tyControls.CheckBox, tyControls.Segmented,
  tyControls.PageControl, tyControls.TabSheet, tyControls.Grid,
  tyControls.Grid.Layout, tyControls.Types, tyControls.Painter, calendar_data,
  tyControls.Controller;

type
  TCalendarAccent = (caDefault, caBlue, caJade, caRose, caAmber);

  TSchedulePalette = record
    Canvas, Heading, Weekend, Outside, Selected, Ink, Muted, Faded, Line: TTyColor;
    Accent, OnAccent, Agenda, AgendaHover: TTyColor;
    Events: array[TCalendarCategory] of TTyStyleSet;
  end;

  TCalendarForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    WindowBar: TTyTitleBar;
    ThemeModeButton: TTyGlyphButton;
    AccentPicker: TTyComboBox;
    Surface: TTyPanel;
    Sidebar: TTyPanel;
    SidebarRule: TTyPanel;
    MiniCalendar: TTyCalendar;
    CalendarsHeading: TTyLabel;
    StudioCheck: TTyCheckBox;
    PersonalCheck: TTyCheckBox;
    CommunityCheck: TTyCheckBox;
    AgendaRule: TTyPanel;
    AgendaHeading: TTyLabel;
    AgendaSummary: TTyLabel;
    EmptyAgenda: TTyLabel;
    AgendaGrid: TTyStringGrid;
    Workspace: TTyPanel;
    Toolbar: TTyPanel;
    PeriodTitle: TTyLabel;
    PeriodSummary: TTyLabel;
    NewButton: TTyGlyphButton;
    PreviousButton: TTyGlyphButton;
    TodayButton: TTyButton;
    NextButton: TTyGlyphButton;
    ViewSelector: TTySegmented;
    CalendarPages: TTyPageControl;
    MonthPage: TTyTabSheet;
    WeekPage: TTyTabSheet;
    MonthGrid: TTyStringGrid;
    WeekGrid: TTyStringGrid;
    LucideIcons: TTyLucideIconFont;
    procedure FormCreate(Sender: TObject);
    procedure ToggleAppearance(Sender: TObject);
    procedure AccentChanged(Sender: TObject);
    procedure MiniDateChanged(Sender: TObject);
    procedure CategoryChanged(Sender: TObject);
    procedure ViewChanged(Sender: TObject);
    procedure TodayClick(Sender: TObject);
    procedure MovePeriodClick(Sender: TObject);
    procedure NewEventClick(Sender: TObject);
    procedure MonthResized(Sender: TObject);
    procedure DrawMonthCell(Sender: TObject; ACol, ARow: Integer;
      const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
    procedure DrawWeekCell(Sender: TObject; ACol, ARow: Integer;
      const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
    procedure DrawAgendaCell(Sender: TObject; ACol, ARow: Integer;
      const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
    procedure GridPressed(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    procedure GridReleased(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer);
    procedure GridMouseMoved(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure GridMouseLeft(Sender: TObject);
    procedure GridFocusChanged(Sender: TObject);
    procedure GridKey(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FReady, FWeekOpened, FDoubleClick: Boolean;
    FFocusDate, FWeekStart: TDateTime;
    FSelectedMinute, FAgendaRow, FHoverEvent: Integer;
    FHoverGrid, FPressedGrid: TTyStringGrid;
    FEvents: TPlannerEvents;
    FFilters: TCalendarCategories;
    FChecks: array[TCalendarCategory] of TTyCheckBox;
    FMonthDays: TTyDateGrid;
    FMonthEvents: array[0..41] of TEventIndices;
    FWeekAllDay: array[0..6] of TEventIndices;
    FWeekEvents: array[0..6] of TWeekBlocks;
    FDayEvents: TEventIndices;
    FNames: TFormatSettings;
    FPalette: TSchedulePalette;
    procedure RefreshCalendar;
    procedure SelectDate(ADate: TDateTime);
    procedure ReadPalette;
    function IsWeek: Boolean;
    function FormatPeriod(AFirst, ALast: TDateTime): string;
    function FormatTime(ATime: TDateTime): string;
    function AgendaTime(const AEvent: TPlannerEvent): string;
    function ChipCount(ACount: Integer; const ARect: TRect; ATop: Integer): Integer;
    function ChipRect(const ARect: TRect; AIndex, ATop: Integer): TRect;
    function TimedRect(const ARect: TRect; const ABlock: TWeekBlock; AHour: Integer): TRect;
    function EventAt(AGrid: TTyStringGrid; const AHit: TTyGridHit;
      const APoint: TPoint): Integer;
    procedure DrawChips(APainter: TTyPainter; AGrid: TTyStringGrid;
      const ARect: TRect; const AEvents: TEventIndices; ADate: TDateTime; ATop: Integer);
    procedure DrawTimed(APainter: TTyPainter; const ARect: TRect; AColumn, AHour: Integer);
    procedure EditEvent(AIndex: Integer; AStart: TDateTime; AAllDay: Boolean);
  public
    procedure AfterConstruction; override;
  end;

var
  CalendarForm: TCalendarForm;

implementation

uses
  calendar_event_dialog, modern_design_theme, tyControls.StrConsts;

{$R *.lfm}

const
  DarkAccents: array[TCalendarAccent] of string =
    ('', '#9DC9FF', '#82D9BA', '#F0ACD4', '#EBC083');
  LightAccents: array[TCalendarAccent] of string =
    ('', '#2868A7', '#18785E', '#A23F79', '#8C571D');
  CategoryStyles: array[TCalendarCategory] of string =
    ('event-studio', 'event-personal', 'event-community');
  HeadingHeight = 38;
  WeekFirstHour = 8;
  WeekFirstTimeRow = 2;

resourcestring
  rsAccentHint = 'Accent color';
  rsAccentDefault = 'Iris';
  rsAccentBlue = 'Ocean';
  rsAccentJade = 'Jade';
  rsAccentRose = 'Rose';
  rsAccentAmber = 'Amber';
  rsSwitchToDark = 'Switch to dark mode';
  rsSwitchToLight = 'Switch to light mode';
  rsMonth = 'Month';
  rsWeek = 'Week';
  rsMonthGrid = 'Month calendar';
  rsWeekGrid = 'Week timetable';
  rsAgendaList = 'Events on the selected day';
  rsMonthPattern = 'mmmm yyyy';
  rsDayPattern = 'dddd, mmmm d';
  rsShortDatePattern = 'mmm d';
  rsYearDatePattern = 'mmm d, yyyy';
  rsWeekRange = '%s – %s';
  rsWeekSummary = 'Week %d, %s';
  rsOneEvent = '1 event';
  rsEventCount = '%d events';
  rsAllDay = 'All day';
  rsMore = '+%d more';

function EventCountText(ACount: Integer): string;
begin
  if ACount = 1 then Exit(rsOneEvent);
  Result := Format(rsEventCount, [ACount]);
end;

procedure Fill(APainter: TTyPainter; const ARect: TRect; AColor: TTyColor;
  ARadius: Integer = 0);
var
  Brush: TTyFill;
begin
  if IsRectEmpty(ARect) then Exit;
  Brush := Default(TTyFill);
  Brush.Kind := tfkSolid;
  Brush.Color := AColor;
  APainter.FillBackground(ARect, Brush, ARadius);
end;

procedure Ink(APainter: TTyPainter; const ARect: TRect; const AText: string;
  AColor: TTyColor; ASize, AWeight: Integer; AAlignment: TAlignment = taLeftJustify);
begin
  if not IsRectEmpty(ARect) then
    APainter.DrawText(ARect, AText, 'Segoe UI', ASize, AWeight, AColor,
      AAlignment, tlCenter, True);
end;

procedure TCalendarForm.FormCreate(Sender: TObject);
var
  Area: TRect;
  Category: TCalendarCategory;
begin
  Controller := TyDefaultController;
  ApplyChromeTheme(Controller);
  Area := Screen.WorkAreaRect;
  ClientWidth := Min(ClientWidth, Max(Constraints.MinWidth, Area.Width - Scale96ToForm(32)));
  ClientHeight := Min(ClientHeight, Max(Constraints.MinHeight, Area.Height - Scale96ToForm(40)));
  FNames := TyDateTimeNames;
  FChecks[ccStudio] := StudioCheck;
  FChecks[ccPersonal] := PersonalCheck;
  FChecks[ccCommunity] := CommunityCheck;
  for Category := Low(TCalendarCategory) to High(TCalendarCategory) do
    FChecks[Category].Caption := CategoryName(Category);
  FFilters := AllCategories;
  FFocusDate := Date;
  FSelectedMinute := 9 * 60;
  FEvents := SeedCalendar(FFocusDate);
  FHoverEvent := -1;

  AccentPicker.Items[Ord(caDefault)] := rsAccentDefault;
  AccentPicker.Items[Ord(caBlue)] := rsAccentBlue;
  AccentPicker.Items[Ord(caJade)] := rsAccentJade;
  AccentPicker.Items[Ord(caRose)] := rsAccentRose;
  AccentPicker.Items[Ord(caAmber)] := rsAccentAmber;
  AccentPicker.ItemIndex := Ord(caDefault);
  AccentPicker.AccessibleName := rsAccentHint;
  ThemeModeButton.AccessibleName := rsSwitchToDark;
  PreviousButton.AccessibleName := PreviousButton.Hint;
  NextButton.AccessibleName := NextButton.Hint;
  ViewSelector.Items[0] := rsMonth;
  ViewSelector.Items[1] := rsWeek;
  ViewSelector.ItemIndex := 0;
  MonthGrid.AccessibleName := rsMonthGrid;
  WeekGrid.AccessibleName := rsWeekGrid;
  AgendaGrid.AccessibleName := rsAgendaList;
  CalendarPages.TabHeight := 0;
  CalendarPages.ActivePageIndex := 0;
  MonthGrid.RowHeights[0] := HeadingHeight;
  WeekGrid.RowHeights[0] := 50;
  WeekGrid.RowHeights[1] := 49;
  FReady := True;
  ReadPalette;
  SelectDate(FFocusDate);
end;

procedure TCalendarForm.ReadPalette;
var
  Category: TCalendarCategory;
  Style: TTyStyleSet;
begin
  with Controller.Model do
  begin
    Style := ResolveStyle('TyGridCell', 'schedule', []);
    FPalette.Canvas := Style.Background.Color;
    FPalette.Ink := Style.TextColor;
    FPalette.Line := Style.BorderColor;
    Style := ResolveStyle('TyGridCell', 'schedule-header', []);
    FPalette.Heading := Style.Background.Color;
    FPalette.Muted := Style.TextColor;
    Style := ResolveStyle('TyGridCell', 'schedule-outside', []);
    FPalette.Outside := Style.Background.Color;
    FPalette.Faded := Style.TextColor;
    FPalette.Weekend := ResolveStyle('TyGridCell', 'schedule-weekend', []).Background.Color;
    FPalette.Selected := ResolveStyle('TyGridCell', 'schedule-selected', []).Background.Color;
    Style := ResolveStyle('TyGridCell', 'schedule-today', []);
    FPalette.Accent := Style.Background.Color;
    FPalette.OnAccent := Style.TextColor;
    FPalette.Agenda := ResolveStyle('TyGridCell', 'agenda', []).Background.Color;
    FPalette.AgendaHover := ResolveStyle('TyGridCell', 'agenda', [tysHover]).Background.Color;
    for Category := Low(TCalendarCategory) to High(TCalendarCategory) do
      FPalette.Events[Category] := ResolveStyle('TyGridCell', CategoryStyles[Category], []);
  end;
end;

procedure TCalendarForm.ToggleAppearance(Sender: TObject);
begin
  if Controller.Mode = 'light' then
  begin
    Controller.Mode := 'dark';
    ThemeModeButton.GlyphName := 'sun';
    ThemeModeButton.Hint := rsSwitchToLight;
  end
  else
  begin
    Controller.Mode := 'light';
    ThemeModeButton.GlyphName := 'moon';
    ThemeModeButton.Hint := rsSwitchToDark;
  end;
  ThemeModeButton.AccessibleName := ThemeModeButton.Hint;
  AccentChanged(AccentPicker);
end;

procedure TCalendarForm.AccentChanged(Sender: TObject);
var
  Accent: Integer;
begin
  if not FReady then Exit;
  Accent := AccentPicker.ItemIndex;
  if Accent <= Ord(caDefault) then Controller.ResetAccent
  else if Controller.Mode = 'light' then Controller.SetAccent(LightAccents[TCalendarAccent(Accent)])
  else Controller.SetAccent(DarkAccents[TCalendarAccent(Accent)]);
  ApplyChromeTheme(Controller);
  ReadPalette;
  MonthGrid.Invalidate;
  WeekGrid.Invalidate;
  AgendaGrid.Invalidate;
end;

function TCalendarForm.IsWeek: Boolean;
begin
  Result := CalendarPages.ActivePageIndex = 1;
end;

function TCalendarForm.FormatPeriod(AFirst, ALast: TDateTime): string;
var
  FirstPattern: string;
begin
  if YearOf(AFirst) = YearOf(ALast) then FirstPattern := rsShortDatePattern
  else FirstPattern := rsYearDatePattern;
  Result := Format(rsWeekRange, [FormatDateTime(FirstPattern, AFirst, FNames),
    FormatDateTime(rsYearDatePattern, ALast, FNames)]);
end;

function TCalendarForm.FormatTime(ATime: TDateTime): string;
begin
  Result := FormatDateTime('hh:nn', ATime, FNames);
end;

function TCalendarForm.AgendaTime(const AEvent: TPlannerEvent): string;
begin
  if AEvent.AllDay then Exit(rsAllDay);
  if DateOf(AEvent.StartsAt) < FFocusDate then Exit(FormatTime(0));
  Result := FormatTime(AEvent.StartsAt);
end;

procedure TCalendarForm.RefreshCalendar;
var
  MonthStart, FirstDay, LastDay, WeekDay: TDateTime;
  I, Count, EventIndex: Integer;
  DayEvents: TEventIndices;
begin
  if not FReady then Exit;
  MonthStart := StartOfTheMonth(FFocusDate);
  FMonthDays := TyCalendarMonthGrid(YearOf(MonthStart), MonthOf(MonthStart), wdMonday);
  FWeekStart := PlannerWeekStart(FFocusDate);
  for I := 0 to High(FMonthDays) do
    FMonthEvents[I] := EventsForDay(FEvents, FFilters, FMonthDays[I]);
  for I := 0 to High(FWeekEvents) do
  begin
    WeekDay := IncDay(FWeekStart, I);
    DayEvents := EventsForDay(FEvents, FFilters, WeekDay);
    FWeekAllDay[I] := nil;
    for EventIndex in DayEvents do
    begin
      if not FEvents[EventIndex].AllDay then Break;
      SetLength(FWeekAllDay[I], Length(FWeekAllDay[I]) + 1);
      FWeekAllDay[I][High(FWeekAllDay[I])] := EventIndex;
    end;
    FWeekEvents[I] := BuildWeekBlocks(FEvents, DayEvents, WeekDay);
  end;

  if IsWeek then
  begin
    FirstDay := FWeekStart;
    LastDay := IncDay(FWeekStart, 6);
    PeriodTitle.Caption := FormatPeriod(FirstDay, LastDay);
  end
  else
  begin
    FirstDay := MonthStart;
    LastDay := DateOf(EndOfTheMonth(MonthStart));
    PeriodTitle.Caption := FormatDateTime(rsMonthPattern, FFocusDate, FNames);
  end;
  Count := 0;
  for I := 0 to High(FEvents) do
    if (FEvents[I].Category in FFilters) and
      (DateOf(FEvents[I].StartsAt) <= LastDay) and
      (CompareDateTime(FEvents[I].EndsAt, FirstDay) > 0) then Inc(Count);
  if IsWeek then PeriodSummary.Caption := Format(rsWeekSummary, [WeekOf(FFocusDate), EventCountText(Count)])
  else PeriodSummary.Caption := EventCountText(Count);

  AgendaHeading.Caption := FormatDateTime(rsDayPattern, FFocusDate, FNames);
  FDayEvents := EventsForDay(FEvents, FFilters, FFocusDate);
  AgendaSummary.Caption := EventCountText(Length(FDayEvents));
  FAgendaRow := EnsureRange(FAgendaRow, 0, Max(0, High(FDayEvents)));
  AgendaGrid.RowCount := Length(FDayEvents);
  EmptyAgenda.Visible := Length(FDayEvents) = 0;
  AgendaGrid.Visible := not EmptyAgenda.Visible;
  FHoverGrid := nil;
  FHoverEvent := -1;
  MonthResized(MonthGrid);
  MonthGrid.Invalidate;
  WeekGrid.Invalidate;
  AgendaGrid.Invalidate;
end;

procedure TCalendarForm.SelectDate(ADate: TDateTime);
begin
  ADate := DateOf(ADate);
  if FFocusDate <> ADate then
  begin
    FFocusDate := ADate;
    FAgendaRow := 0;
    AgendaGrid.TopRow := 0;
  end;
  MiniCalendar.Date := ADate;
  RefreshCalendar;
end;

procedure TCalendarForm.MiniDateChanged(Sender: TObject);
begin
  if FReady then SelectDate(MiniCalendar.Date);
end;

procedure TCalendarForm.CategoryChanged(Sender: TObject);
var
  Category: TCalendarCategory;
begin
  if not FReady then Exit;
  FFilters := [];
  for Category := Low(TCalendarCategory) to High(TCalendarCategory) do
    if FChecks[Category].Checked then Include(FFilters, Category);
  RefreshCalendar;
end;

procedure TCalendarForm.ViewChanged(Sender: TObject);
begin
  if not FReady then Exit;
  CalendarPages.ActivePageIndex := ViewSelector.ItemIndex;
  if IsWeek and not FWeekOpened then
  begin
    FWeekOpened := True;
    WeekGrid.TopRow := WeekFirstTimeRow + WeekFirstHour;
  end;
  RefreshCalendar;
end;

procedure TCalendarForm.TodayClick(Sender: TObject);
begin
  FSelectedMinute := 9 * 60;
  SelectDate(Date);
  if IsWeek then WeekGrid.TopRow := WeekFirstTimeRow + WeekFirstHour;
end;

procedure TCalendarForm.MovePeriodClick(Sender: TObject);
var
  Delta: Integer;
begin
  Delta := TControl(Sender).Tag;
  if IsWeek then SelectDate(IncDay(FFocusDate, 7 * Delta))
  else SelectDate(IncMonth(FFocusDate, Delta));
end;

procedure TCalendarForm.NewEventClick(Sender: TObject);
begin
  EditEvent(-1, ComposeDateTime(FFocusDate, FSelectedMinute / MinutesPerDay), False);
end;

procedure TCalendarForm.EditEvent(AIndex: Integer; AStart: TDateTime; AAllDay: Boolean);
var
  Dialog: TCalendarEventDialog;
  Event: TPlannerEvent;
  Category: TCalendarCategory;
  I: Integer;
begin
  if AIndex >= 0 then Event := FEvents[AIndex]
  else
  begin
    Event := Default(TPlannerEvent);
    Event.StartsAt := AStart;
    Event.AllDay := AAllDay;
    if AAllDay then Event.EndsAt := IncDay(DateOf(AStart))
    else Event.EndsAt := IncHour(AStart);
    for Category := Low(TCalendarCategory) to High(TCalendarCategory) do
      if Category in FFilters then
      begin
        Event.Category := Category;
        Break;
      end;
  end;
  Dialog := TCalendarEventDialog.Create(Self);
  try
    Dialog.LoadEvent(Event, AIndex >= 0);
    case Dialog.ShowModal of
      mrOK:
        begin
          Event := Dialog.Draft;
          if AIndex < 0 then
          begin
            AIndex := Length(FEvents);
            SetLength(FEvents, AIndex + 1);
          end;
          FEvents[AIndex] := Event;
          FChecks[Event.Category].Checked := True;
          if Event.AllDay then FSelectedMinute := 9 * 60
          else FSelectedMinute := 60 * HourOf(Event.StartsAt) + MinuteOf(Event.StartsAt);
          SelectDate(DateOf(Event.StartsAt));
          if IsWeek and not Event.AllDay then
            WeekGrid.ScrollIntoView(DayOfTheWeek(FFocusDate), WeekFirstTimeRow + FSelectedMinute div 60);
        end;
      mrAbort:
        if AIndex >= 0 then
        begin
          for I := AIndex to High(FEvents) - 1 do FEvents[I] := FEvents[I + 1];
          SetLength(FEvents, Length(FEvents) - 1);
          RefreshCalendar;
        end;
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TCalendarForm.MonthResized(Sender: TObject);
var
  WeekRows, Available, I: Integer;
begin
  if not FReady or (MonthGrid.ClientHeight <= 0) then Exit;
  WeekRows := (DayOfTheWeek(StartOfTheMonth(FFocusDate)) - 1 +
    DaysInAMonth(YearOf(FFocusDate), MonthOf(FFocusDate)) + 6) div 7;
  Available := Max(WeekRows, ScaleFormTo96(MonthGrid.ClientHeight) - HeadingHeight);
  MonthGrid.BeginUpdate;
  try
    MonthGrid.RowCount := WeekRows + 1;
    for I := 1 to WeekRows do
      MonthGrid.RowHeights[I] := (Available * I) div WeekRows -
        (Available * (I - 1)) div WeekRows;
  finally
    MonthGrid.EndUpdate;
  end;
end;

function TCalendarForm.ChipCount(ACount: Integer; const ARect: TRect; ATop: Integer): Integer;
begin
  Result := Max(0, (ARect.Height - Scale96ToForm(ATop + 3)) div Scale96ToForm(19));
  if ACount > Result then Result := Max(0, Result - 1)
  else Result := ACount;
end;

function TCalendarForm.ChipRect(const ARect: TRect; AIndex, ATop: Integer): TRect;
var
  Y: Integer;
begin
  Y := ARect.Top + Scale96ToForm(ATop + AIndex * 19);
  Result := Rect(ARect.Left + Scale96ToForm(5), Y, ARect.Right - Scale96ToForm(5),
    Y + Scale96ToForm(17));
end;

function TCalendarForm.TimedRect(const ARect: TRect; const ABlock: TWeekBlock;
  AHour: Integer): TRect;
var
  LeftEdge, InnerWidth, TopEdge, BottomEdge: Integer;
begin
  InnerWidth := ARect.Width - Scale96ToForm(8);
  LeftEdge := ARect.Left + Scale96ToForm(4);
  TopEdge := ARect.Top + Round((ABlock.StartMinute - AHour * 60) * ARect.Height / 60);
  BottomEdge := ARect.Top + Round((ABlock.EndMinute - AHour * 60) * ARect.Height / 60);
  Result := Rect(LeftEdge + (InnerWidth * ABlock.Slot) div ABlock.SlotCount,
    TopEdge + 1, LeftEdge + (InnerWidth * (ABlock.Slot + 1)) div ABlock.SlotCount - 2,
    Max(TopEdge + Scale96ToForm(9), BottomEdge - 1));
end;

procedure TCalendarForm.DrawChips(APainter: TTyPainter; AGrid: TTyStringGrid;
  const ARect: TRect; const AEvents: TEventIndices; ADate: TDateTime; ATop: Integer);
var
  I, Shown, EventIndex: Integer;
  R, TextR: TRect;
  Event: TPlannerEvent;
  Style: TTyStyleSet;
  CaptionText: string;
begin
  Shown := ChipCount(Length(AEvents), ARect, ATop);
  for I := 0 to Shown - 1 do
  begin
    EventIndex := AEvents[I];
    Event := FEvents[EventIndex];
    Style := FPalette.Events[Event.Category];
    R := ChipRect(ARect, I, ATop);
    APainter.FillBackground(R, Style.Background, 4);
    Fill(APainter, Rect(R.Left + 2, R.Top + 4, R.Left + 5, R.Bottom - 4),
      Style.BorderColor, 1);
    TextR := R;
    Inc(TextR.Left, Scale96ToForm(9));
    Dec(TextR.Right, Scale96ToForm(3));
    CaptionText := Event.Title;
    if not Event.AllDay and (DateOf(Event.StartsAt) = ADate) then
      CaptionText := FormatTime(Event.StartsAt) + '  ' + CaptionText;
    Ink(APainter, TextR, CaptionText, Style.TextColor, 10, 600);
    if (FHoverGrid = AGrid) and (FHoverEvent = EventIndex) then
      APainter.StrokeBorder(R, 4, 1, Style.BorderColor);
  end;
  if Shown < Length(AEvents) then
  begin
    R := ChipRect(ARect, Shown, ATop);
    Inc(R.Left, Scale96ToForm(4));
    Ink(APainter, R, Format(rsMore, [Length(AEvents) - Shown]), FPalette.Muted, 10, 600);
  end;
end;

procedure TCalendarForm.DrawMonthCell(Sender: TObject; ACol, ARow: Integer;
  const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
var
  DateCell: TDateTime;
  CellIndex, S: Integer;
  Bg, TextColor: TTyColor;
  R: TRect;
begin
  AHandled := True;
  if not FReady then Exit;
  if ARow = 0 then
  begin
    Fill(APainter, ARect, FPalette.Heading);
    Ink(APainter, ARect, FormatDateTime('ddd', IncDay(FWeekStart, ACol), FNames),
      FPalette.Muted, 12, 600, taCenter);
  end
  else
  begin
    CellIndex := (ARow - 1) * 7 + ACol;
    DateCell := FMonthDays[CellIndex];
    TextColor := FPalette.Ink;
    Bg := FPalette.Canvas;
    if ACol >= 5 then Bg := FPalette.Weekend;
    if MonthOf(DateCell) <> MonthOf(FFocusDate) then
    begin
      Bg := FPalette.Outside;
      TextColor := FPalette.Faded;
    end;
    if DateCell = FFocusDate then Bg := FPalette.Selected;
    Fill(APainter, ARect, Bg);
    S := Scale96ToForm(23);
    R := Rect(ARect.Left + Scale96ToForm(6), ARect.Top + Scale96ToForm(5),
      ARect.Left + Scale96ToForm(6) + S, ARect.Top + Scale96ToForm(5) + S);
    if DateCell = Date then
    begin
      Fill(APainter, R, FPalette.Accent, 12);
      TextColor := FPalette.OnAccent;
    end;
    Ink(APainter, R, IntToStr(DayOf(DateCell)), TextColor, 12, 600, taCenter);
    DrawChips(APainter, MonthGrid, ARect, FMonthEvents[CellIndex], DateCell, 32);
    if (DateCell = FFocusDate) and MonthGrid.Focused then
      APainter.StrokeBorder(ARect, 0, 1, FPalette.Accent);
    Fill(APainter, Rect(ARect.Right - 1, ARect.Top, ARect.Right, ARect.Bottom), FPalette.Line);
  end;
  Fill(APainter, Rect(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom), FPalette.Line);
  if ACol = 0 then
    Fill(APainter, Rect(ARect.Left, ARect.Top, ARect.Left + 1, ARect.Bottom), FPalette.Line);
  if (ARow = 0) or (ACol = 6) then
    Fill(APainter, Rect(ARect.Right - 1, ARect.Top, ARect.Right, ARect.Bottom), FPalette.Line);
  if ARow = 0 then
    Fill(APainter, Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + 1), FPalette.Line);
end;

procedure TCalendarForm.DrawTimed(APainter: TTyPainter; const ARect: TRect;
  AColumn, AHour: Integer);
var
  Block: TWeekBlock;
  Event: TPlannerEvent;
  Style: TTyStyleSet;
  R, Fragment, MarkerRect, LabelRect: TRect;
  TopRadius, BottomRadius: Integer;
begin
  for Block in FWeekEvents[AColumn] do
  begin
    R := TimedRect(ARect, Block, AHour);
    if not IntersectRect(Fragment, R, ARect) then Continue;
    Event := FEvents[Block.EventIndex];
    Style := FPalette.Events[Event.Category];
    TopRadius := IfThen(R.Top >= ARect.Top, 5, 0);
    BottomRadius := IfThen(R.Bottom <= ARect.Bottom, 5, 0);
    APainter.FillBackground(Fragment, Style.Background,
      TyCorners(TopRadius, TopRadius, BottomRadius, BottomRadius));
    if IntersectRect(MarkerRect, Rect(R.Left + 2, R.Top + 3, R.Left + 5,
      R.Bottom - 3), ARect) then
      Fill(APainter, MarkerRect, Style.BorderColor);
    if (FHoverGrid = WeekGrid) and (FHoverEvent = Block.EventIndex) then
      Fill(APainter, Rect(Fragment.Right - 1, Fragment.Top, Fragment.Right,
        Fragment.Bottom), Style.BorderColor);
    if Block.StartMinute div 60 <> AHour then Continue;
    LabelRect := Rect(R.Left + Scale96ToForm(9), R.Top + 1,
      R.Right - Scale96ToForm(3), Min(Min(R.Bottom, ARect.Bottom), R.Top + Scale96ToForm(19)));
    if LabelRect.Height >= Scale96ToForm(13) then
      Ink(APainter, LabelRect, Event.Title, Style.TextColor, 11, 600);
    if Min(R.Bottom, ARect.Bottom) - R.Top >= Scale96ToForm(34) then
    begin
      LabelRect.Top := R.Top + Scale96ToForm(18);
      LabelRect.Bottom := R.Top + Scale96ToForm(34);
      Ink(APainter, LabelRect, FormatTime(Event.StartsAt), Style.TextColor, 10, 400);
    end;
  end;
end;

procedure TCalendarForm.DrawWeekCell(Sender: TObject; ACol, ARow: Integer;
  const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
var
  CellDate: TDateTime;
  Bg, TextColor: TTyColor;
  R: TRect;
  H, Y, S, NowMinute: Integer;
begin
  AHandled := True;
  if not FReady then Exit;
  CellDate := IncDay(FWeekStart, ACol - 1);
  if (ARow = 0) or (ACol = 0) then Bg := FPalette.Heading
  else if CellDate = FFocusDate then Bg := FPalette.Selected
  else if ACol >= 6 then Bg := FPalette.Weekend
  else Bg := FPalette.Canvas;
  Fill(APainter, ARect, Bg);
  Fill(APainter, Rect(ARect.Right - 1, ARect.Top, ARect.Right, ARect.Bottom), FPalette.Line);
  Fill(APainter, Rect(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom), FPalette.Line);
  if ARow = 0 then
    Fill(APainter, Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + 1), FPalette.Line);
  if ACol = 0 then
  begin
    Fill(APainter, Rect(ARect.Left, ARect.Top, ARect.Left + 1, ARect.Bottom), FPalette.Line);
    if ARow = 1 then Ink(APainter, ARect, rsAllDay, FPalette.Muted, 10, 600, taCenter)
    else if ARow >= WeekFirstTimeRow then
    begin
      R := ARect;
      R.Bottom := R.Top + Scale96ToForm(19);
      Ink(APainter, R, FormatTime((ARow - WeekFirstTimeRow) / 24), FPalette.Muted, 11, 500, taCenter);
    end;
    Exit;
  end;

  if ARow = 0 then
  begin
    R := ARect;
    R.Top := ARect.Top + Scale96ToForm(4);
    R.Bottom := R.Top + Scale96ToForm(18);
    Ink(APainter, R, FormatDateTime('ddd', CellDate, FNames), FPalette.Muted, 11, 600, taCenter);
    S := Scale96ToForm(25);
    R.Left := ARect.Left + (ARect.Width - S) div 2;
    R.Right := R.Left + S;
    R.Top := ARect.Top + Scale96ToForm(22);
    R.Bottom := R.Top + S;
    TextColor := FPalette.Ink;
    if CellDate = Date then
    begin
      Fill(APainter, R, FPalette.Accent, 13);
      TextColor := FPalette.OnAccent;
    end;
    Ink(APainter, R, IntToStr(DayOf(CellDate)), TextColor, 13, 600, taCenter);
    Exit;
  end;
  if ARow = 1 then
  begin
    DrawChips(APainter, WeekGrid, ARect, FWeekAllDay[ACol - 1], CellDate, 5);
    Exit;
  end;

  H := ARow - WeekFirstTimeRow;
  if (CellDate = FFocusDate) and WeekGrid.Focused and (FSelectedMinute div 60 = H) then
  begin
    R := ARect;
    R.Top := R.Top + (ARect.Height * (FSelectedMinute mod 60)) div 60;
    R.Bottom := Min(ARect.Bottom, R.Top + ARect.Height div 2);
    APainter.StrokeBorder(R, 0, 1, FPalette.Accent);
  end;
  DrawTimed(APainter, ARect, ACol - 1, H);
  if CellDate = Date then
  begin
    NowMinute := HourOf(Now) * 60 + MinuteOf(Now);
    if NowMinute div 60 = H then
    begin
      Y := ARect.Top + ((NowMinute mod 60) * ARect.Height) div 60;
      Fill(APainter, Rect(ARect.Left, Y, ARect.Right, Y + 1), FPalette.Accent);
      Fill(APainter, Rect(ARect.Left, Y - 2, ARect.Left + 5, Y + 3), FPalette.Accent, 3);
    end;
  end;
end;

procedure TCalendarForm.DrawAgendaCell(Sender: TObject; ACol, ARow: Integer;
  const ARect: TRect; APainter: TTyPainter; var AHandled: Boolean);
var
  EventIndex, X, Y: Integer;
  Event: TPlannerEvent;
  Detail: string;
begin
  AHandled := True;
  if not FReady or (ARow >= Length(FDayEvents)) then Exit;
  EventIndex := FDayEvents[ARow];
  Event := FEvents[EventIndex];
  X := ARect.Left;
  Y := ARect.Top;
  Fill(APainter, ARect, FPalette.Agenda);
  if ((FHoverGrid = AgendaGrid) and (FHoverEvent = EventIndex)) or
    (AgendaGrid.Focused and (ARow = FAgendaRow)) then
    Fill(APainter, ARect, FPalette.AgendaHover, 5);
  Fill(APainter, Rect(X + 1, Y + Scale96ToForm(8), X + Scale96ToForm(4),
    ARect.Bottom - Scale96ToForm(8)), FPalette.Events[Event.Category].BorderColor, 2);
  Ink(APainter, Rect(X + Scale96ToForm(11), Y, X + Scale96ToForm(58), ARect.Bottom),
    AgendaTime(Event), FPalette.Muted, 11, 500);
  Inc(X, Scale96ToForm(63));
  Ink(APainter, Rect(X, Y + Scale96ToForm(5), ARect.Right - 3, Y + Scale96ToForm(26)),
    Event.Title, FPalette.Ink, 12, 600);
  Detail := Event.Location;
  if Detail = '' then Detail := CategoryName(Event.Category);
  Ink(APainter, Rect(X, Y + Scale96ToForm(23), ARect.Right - 3, Y + Scale96ToForm(42)),
    Detail, FPalette.Muted, 11, 400);
end;

function TCalendarForm.EventAt(AGrid: TTyStringGrid; const AHit: TTyGridHit;
  const APoint: TPoint): Integer;
var
  R: TRect;
  Block: TWeekBlock;
  Items: TEventIndices;
  I, ChipTop: Integer;
begin
  Result := -1;
  if AHit.Part <> ghpCell then Exit;
  if AGrid = AgendaGrid then
  begin
    if AHit.Row < Length(FDayEvents) then Result := FDayEvents[AHit.Row];
    Exit;
  end;
  R := AGrid.CellRect(AHit.Col, AHit.Row);
  if AGrid = MonthGrid then
  begin
    if AHit.Row = 0 then Exit;
    Items := FMonthEvents[(AHit.Row - 1) * 7 + AHit.Col];
    ChipTop := 32;
  end
  else
  begin
    if (AHit.Col = 0) or (AHit.Row = 0) then Exit;
    if AHit.Row >= WeekFirstTimeRow then
    begin
      for Block in FWeekEvents[AHit.Col - 1] do
        if PtInRect(TimedRect(R, Block, AHit.Row - WeekFirstTimeRow), APoint) then
          Exit(Block.EventIndex);
      Exit;
    end;
    Items := FWeekAllDay[AHit.Col - 1];
    ChipTop := 5;
  end;
  for I := 0 to ChipCount(Length(Items), R, ChipTop) - 1 do
    if PtInRect(ChipRect(R, I, ChipTop), APoint) then Exit(Items[I]);
end;

procedure TCalendarForm.GridPressed(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if Button <> mbLeft then Exit;
  FPressedGrid := TTyStringGrid(Sender);
  FDoubleClick := ssDouble in Shift;
end;

procedure TCalendarForm.GridReleased(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  Grid: TTyStringGrid;
  Hit: TTyGridHit;
  R: TRect;
  Index: Integer;
  ClickedDate: TDateTime;
  DoubleClick, AllDay: Boolean;
begin
  Grid := TTyStringGrid(Sender);
  if (Button <> mbLeft) or (Grid <> FPressedGrid) then Exit;
  FPressedGrid := nil;
  DoubleClick := FDoubleClick;
  Hit := Grid.CellAt(X, Y);
  if Hit.Part <> ghpCell then Exit;
  Index := EventAt(Grid, Hit, Point(X, Y));
  if Index >= 0 then
  begin
    EditEvent(Index, 0, False);
    Exit;
  end;
  AllDay := False;
  if Grid = MonthGrid then
  begin
    if Hit.Row = 0 then Exit;
    ClickedDate := FMonthDays[(Hit.Row - 1) * 7 + Hit.Col];
    FSelectedMinute := 9 * 60;
  end
  else if Grid = WeekGrid then
  begin
    if Hit.Col = 0 then Exit;
    ClickedDate := IncDay(FWeekStart, Hit.Col - 1);
    AllDay := Hit.Row = 1;
    if Hit.Row >= WeekFirstTimeRow then
    begin
      R := Grid.CellRect(Hit.Col, Hit.Row);
      FSelectedMinute := (Hit.Row - WeekFirstTimeRow) * 60;
      if Y >= R.Top + R.Height div 2 then Inc(FSelectedMinute, 30);
    end;
  end
  else Exit;
  SelectDate(ClickedDate);
  if DoubleClick then
  begin
    if AllDay then EditEvent(-1, ClickedDate, True)
    else NewEventClick(Grid);
  end;
end;

procedure TCalendarForm.GridMouseMoved(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  Grid: TTyStringGrid;
  Index: Integer;
begin
  if not FReady then Exit;
  Grid := TTyStringGrid(Sender);
  Index := EventAt(Grid, Grid.CellAt(X, Y), Point(X, Y));
  if Index >= 0 then Grid.Cursor := crHandPoint
  else Grid.Cursor := crDefault;
  if (FHoverGrid = Grid) and (FHoverEvent = Index) then Exit;
  if (FHoverGrid <> nil) and (FHoverGrid <> Grid) then FHoverGrid.Invalidate;
  FHoverGrid := Grid;
  FHoverEvent := Index;
  Grid.Invalidate;
end;

procedure TCalendarForm.GridMouseLeft(Sender: TObject);
begin
  if FHoverGrid <> Sender then Exit;
  FHoverGrid.Invalidate;
  FHoverGrid := nil;
  FHoverEvent := -1;
end;

procedure TCalendarForm.GridFocusChanged(Sender: TObject);
begin
  TTyStringGrid(Sender).Invalidate;
end;

procedure TCalendarForm.GridKey(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Delta: Integer;
begin
  if Shift <> [] then Exit;
  if Sender = AgendaGrid then
  begin
    if Length(FDayEvents) = 0 then Exit;
    case Key of
      VK_UP: FAgendaRow := Max(0, FAgendaRow - 1);
      VK_DOWN: FAgendaRow := Min(High(FDayEvents), FAgendaRow + 1);
      VK_RETURN, VK_SPACE: EditEvent(FDayEvents[FAgendaRow], 0, False);
    else
      Exit;
    end;
    AgendaGrid.ScrollIntoView(0, FAgendaRow);
    AgendaGrid.Invalidate;
  end
  else
  begin
    Delta := 0;
    case Key of
      VK_LEFT: Delta := -1;
      VK_RIGHT: Delta := 1;
      VK_UP:
        if IsWeek then FSelectedMinute := Max(0, FSelectedMinute - 30) else Delta := -7;
      VK_DOWN:
        if IsWeek then FSelectedMinute := Min(MinutesPerDay - 30, FSelectedMinute + 30)
        else Delta := 7;
      VK_RETURN, VK_SPACE:
        begin
          Key := 0;
          NewEventClick(Sender);
          Exit;
        end;
    else
      Exit;
    end;
    if Delta <> 0 then SelectDate(IncDay(FFocusDate, Delta));
    if IsWeek then
    begin
      WeekGrid.ScrollIntoView(DayOfTheWeek(FFocusDate), WeekFirstTimeRow + FSelectedMinute div 60);
      WeekGrid.Invalidate;
    end;
  end;
  Key := 0;
end;

procedure TCalendarForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
