unit test.calendar.vcl;
{$mode objfpc}{$H+}

{ TTyCalendar's VCL-replacement batch: weeks per month and several months (#459), owner-draw
  items (#457), selection modes (#458) and marked dates (#459).

  Expected values are worked out here from the geometry and the dates, not read back from the
  control's own layout functions: a test that asks the control where a day is and then finds it
  there proves only that the control agrees with itself. FirstDayOfWeek is pinned to Monday so
  the grids below do not follow the machine. }

interface

uses
  Classes, SysUtils, Types, DateUtils, TypInfo, Graphics, Forms, Controls, LCLType,
  fpcunit, testregistry, BGRABitmap, Translations,
  tyControls.Types, tyControls.Controller, tyControls.Painter, tyControls.Base,
  tyControls.StrConsts, tyControls.Calendar;

type
  TCalVclProbe = class(TTyCalendar)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Down(X, Y: Integer; AShift: TShiftState = []);
    procedure Move(X, Y: Integer; AShift: TShiftState = []);
    procedure Up(X, Y: Integer);
    procedure Leave;
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure LoseCapture;
  end;

  { Records every owner-draw call. }
  TCalDrawLog = class
  public
    Dates: array of TDateTime;
    Rects: array of TRect;
    States: array of TTyCalendarItemStates;
    Fill: TColor;              // clNone = draw nothing
    Spill: Integer;            // fill this much past the rect on every side
    KeepDefault: Boolean;      // the custom-draw answer
    procedure Clear;
    function IndexOf(ADate: TDateTime): Integer;
    procedure Owner(Sender: TObject; ACanvas: TCanvas; ADate: TDateTime; ARect: TRect;
      AState: TTyCalendarItemStates);
    procedure Custom(Sender: TObject; ACanvas: TCanvas; ADate: TDateTime; ARect: TRect;
      AState: TTyCalendarItemStates; var DefaultDraw: Boolean);
  end;

  { #459: weeks per month panel, and several month panels. }
  TCalendarWeeksPanelsTest = class(TTestCase)
  private
    FForm: TForm;
    FCal: TCalVclProbe;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure GridStartFollowsTheFocusDownWholeWeeks;
    procedure GridStartIgnoresAFocusInAnotherMonth;
    procedure SixWeeksAndOnePanelIsTheClassicBox;
    procedure PanelsAndTheirGapAddUp;
    procedure PanelRectsTileTheClient;
    procedure FourWeeksMakeFourTallerRows;
    procedure WeeksStayInsideTwoToEight;
    procedure TheSecondPanelShowsTheNextMonth;
    procedure ASpillDayIsOnScreenOnce;
    procedure TheArrowsSitOnTheOuterPanels;
    procedure PagingMovesTheWholeBlock;
    procedure FewerPanelsBringTheDayBack;
    procedure WalkingIntoTheSecondPanelKeepsTheView;
    procedure WalkingPastTheLastPanelMovesTheViewOnlyThatFar;
    procedure PreferredSizeCountsWeeksAndPanels;
    procedure HomeWalksTheKeyboardDaysMonth;
  end;

  { #457: owner-draw and custom-draw items. }
  TCalendarOwnerDrawTest = class(TTestCase)
  private
    FForm: TForm;
    FCal: TCalVclProbe;
    FLog: TCalDrawLog;
    FCtl: TTyStyleController;
    FBmp: TBitmap;
    procedure Paint;
    function CellCenter(ADate: TDateTime): TPoint;
    function CountPixels(const R: TRect; AColor: TColor): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure EveryShownDayIsHandedOverOnce;
    procedure TheHandlerGetsTheCellsClientRect;
    procedure TheStatesAreTold;
    procedure TheHotDayFollowsThePointer;
    procedure TheHoverLookIsPainted;
    procedure OwnerDrawReplacesTheDefault;
    procedure TheHandlersDrawingStaysOnTheCanvas;
    procedure TheRectIsInTheCanvasesCoordinates;
    procedure CustomDrawPaintsTheBackgroundFirst;
    procedure CustomDrawKeepsTheContentWhenAsked;
    procedure CustomDrawDropsTheContentWhenTold;
    procedure DefaultDrawDayItemPaintsTheLookOfTheState;
    procedure MonthItemsAreHandedOver;
    procedure YearAndDecadeItemsAreHandedOver;
  end;

  { #458: selection modes. }
  TCalendarSelectionTest = class(TTestCase)
  private
    FForm: TForm;
    FCal: TCalVclProbe;
    FLog: TCalDrawLog;
    FSelEvents, FChanges, FAccepts: Integer;
    procedure SelChanged(Sender: TObject);
    procedure Changed(Sender: TObject);
    procedure Accepted(Sender: TObject);
    procedure ClickDay(ADay: Word; AShift: TShiftState = []);
    function Selected: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SingleIsTheDefault;
    procedure ARangeIsAClickAndAShiftClick;
    procedure ARangeRunsEitherWay;
    procedure ShiftArrowsExtendTheRunAndArrowsCollapseIt;
    procedure MaxSelectRangeCapsTheRun;
    procedure ADragCarriesTheRun;
    procedure AClickTurnsADayOnAndOff;
    procedure AShiftClickAddsTheDaysBetween;
    procedure SpaceTurnsTheKeyboardDayOnAndOff;
    procedure OnSelectionChangeIsTheUsersOnly;
    procedure NoneSelectsNothing;
    procedure DateCollapsesTheSelection;
    procedure TheBoundsTrimTheSelection;
    procedure SelectRangeFromCode;
    procedure AddAndRemove;
    procedure TheRangeStatesAreTold;
    procedure ADragOntoASpillDayKeepsTheView;
    procedure NoMonthChangeStopsADragAtTheMonth;
    procedure ALostCaptureEndsTheDrag;
    procedure APressOffTheDaysEndsAnOldDrag;
    procedure ADateFromCodeEndsTheDrag;
  end;

  { The weekday names must fit their columns, at both densities and at every scaling -- the
    calendar's own size, the drop-down's, and AutoSize all ask PreferredSize, so that is the
    box asked here. Measured with the theme's weekday font, not asked of the calendar. Found at
    modern density: the Chinese short names (周一 ...) filled their columns edge to edge. }
  TCalendarWeekdayFitTest = class(TTestCase)
  private
    FSavedSource: TTyDateTimeNameSource;
    FSavedFmt: TFormatSettings;
    FDensity: TTyDensity;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TheWeekdayNamesFitTheirColumns;
  end;

  { #459: marked dates. }
  TCalendarMarksTest = class(TTestCase)
  private
    FForm: TForm;
    FCal: TCalVclProbe;
    FLog: TCalDrawLog;
    FAsked: Integer;
    procedure MonthInfo(Sender: TObject; AYear, AMonth: Word; var AMarkedDays: TTyCalendarDays);
    procedure Paint;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AMarkedDateIsMarked;
    procedure AnAnnualMarkFallsEveryYear;
    procedure TheEventIsAskedOncePerMonthOnScreen;
    procedure OtherMonthsOnScreenAskAgain;
    procedure RefreshMonthInfoAsksAgain;
    procedure TheMarkedStateIsTold;
    procedure TheDotIsTheThemesBackground;
    procedure TheNumberTakesTheThemesWeight;
    procedure AnEmptyCollectionIsNotStored;
    procedure TheMarksStreamThroughAForm;
    procedure TheAnnualNameIsTranslatable;
  end;

implementation

const
  SENTINEL = $00FF00FF;   // magenta, never a theme colour
  ACCENT   = $00F6823B;   // #3B82F6 as a TColor (BGR)

{ TCalVclProbe }

procedure TCalVclProbe.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

procedure TCalVclProbe.Down(X, Y: Integer; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift + [ssLeft], X, Y);
end;

procedure TCalVclProbe.Move(X, Y: Integer; AShift: TShiftState);
begin
  MouseMove(AShift, X, Y);
end;

procedure TCalVclProbe.Up(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TCalVclProbe.Leave;
begin
  MouseLeave;
end;

procedure TCalVclProbe.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

procedure TCalVclProbe.LoseCapture;
begin
  CaptureChanged;
end;

{ TCalDrawLog }

procedure TCalDrawLog.Clear;
begin
  Dates := nil;
  Rects := nil;
  States := nil;
end;

function TCalDrawLog.IndexOf(ADate: TDateTime): Integer;
var
  i: Integer;
begin
  for i := 0 to High(Dates) do
    if DateOf(Dates[i]) = DateOf(ADate) then Exit(i);
  Result := -1;
end;

procedure TCalDrawLog.Owner(Sender: TObject; ACanvas: TCanvas; ADate: TDateTime; ARect: TRect;
  AState: TTyCalendarItemStates);
var
  n: Integer;
begin
  n := Length(Dates);
  SetLength(Dates, n + 1);
  SetLength(Rects, n + 1);
  SetLength(States, n + 1);
  Dates[n] := ADate;
  Rects[n] := ARect;
  States[n] := AState;
  if Fill <> clNone then
  begin
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := Fill;
    ACanvas.FillRect(Rect(ARect.Left - Spill, ARect.Top - Spill,
      ARect.Right + Spill, ARect.Bottom + Spill));
  end;
end;

procedure TCalDrawLog.Custom(Sender: TObject; ACanvas: TCanvas; ADate: TDateTime; ARect: TRect;
  AState: TTyCalendarItemStates; var DefaultDraw: Boolean);
begin
  Owner(Sender, ACanvas, ADate, ARect, AState);
  DefaultDraw := KeepDefault;
end;

{ TCalendarWeeksPanelsTest }

procedure TCalendarWeeksPanelsTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FCal := TCalVclProbe.Create(FForm);
  FCal.Parent := FForm;
  FCal.Font.PixelsPerInch := 96;
  FCal.FirstDayOfWeek := wdMonday;
  FCal.SetBounds(0, 0, 240, 220);   // classic box: header 28, weekday row 20
  FCal.Date := EncodeDate(2026, 12, 15);
end;

procedure TCalendarWeeksPanelsTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TCalendarWeeksPanelsTest.GridStartFollowsTheFocusDownWholeWeeks;
{ December 2026 starts on a Tuesday, so a Monday-first grid opens on Monday 30 November.
  Four rows reach Sunday 27 December; the 30th is one week further down. }
begin
  AssertEquals('focus inside the four rows: the week of the 1st',
    EncodeDate(2026, 11, 30),
    TyCalendarGridStart(2026, 12, wdMonday, 4, EncodeDate(2026, 12, 15)), 0);
  AssertEquals('the 30th pulls the start one week down',
    EncodeDate(2026, 12, 7),
    TyCalendarGridStart(2026, 12, wdMonday, 4, EncodeDate(2026, 12, 30)), 0);
  AssertEquals('a two-week view follows the 30th three weeks down',
    EncodeDate(2026, 12, 21),
    TyCalendarGridStart(2026, 12, wdMonday, 2, EncodeDate(2026, 12, 30)), 0);
  AssertEquals('six rows never move',
    EncodeDate(2026, 11, 30),
    TyCalendarGridStart(2026, 12, wdMonday, 6, EncodeDate(2026, 12, 31)), 0);
end;

procedure TCalendarWeeksPanelsTest.GridStartIgnoresAFocusInAnotherMonth;
begin
  AssertEquals('a January focus does not move a December panel',
    EncodeDate(2026, 11, 30),
    TyCalendarGridStart(2026, 12, wdMonday, 2, EncodeDate(2027, 1, 20)), 0);
end;

procedure TCalendarWeeksPanelsTest.SixWeeksAndOnePanelIsTheClassicBox;
var
  saved: TTyDensity;
  a, b: TSize;
begin
  saved := TyDefaultController.Density;
  try
    TyDefaultController.Density := tdClassic;
    a := TyCalendarSizeForLayout(TyDefaultController, 6, 1, 1);
    AssertEquals('classic width', TyCalendarClassicW, a.cx);
    AssertEquals('classic height', TyCalendarClassicH, a.cy);
    AssertEquals('four classic weeks: 48 + 172 * 4 / 6, rounded', 48 + 115,
      TyCalendarSizeForLayout(TyDefaultController, 4, 1, 1).cy);
    TyDefaultController.Density := tdModern;
    a := TyCalendarSizeForLayout(TyDefaultController, 6, 1, 1);
    b := TyCalendarSizeFor(TyDefaultController);
    AssertEquals('modern width', b.cx, a.cx);
    AssertEquals('modern height', b.cy, a.cy);
  finally
    TyDefaultController.Density := saved;
  end;
end;

procedure TCalendarWeeksPanelsTest.PanelsAndTheirGapAddUp;
var
  saved: TTyDensity;
  s: TSize;
  gap: Integer;
begin
  saved := TyDefaultController.Density;
  try
    TyDefaultController.Density := tdClassic;
    gap := TyDefaultController.Metric('--calendar-month-gap', TyCalendarMonthGapDefault);
    s := TyCalendarSizeForLayout(TyDefaultController, 6, 3, 2);
    AssertEquals('three panels across, two gaps', 3 * 240 + 2 * gap, s.cx);
    AssertEquals('two panels down, one gap', 2 * 220 + gap, s.cy);
  finally
    TyDefaultController.Density := saved;
  end;
end;

procedure TCalendarWeeksPanelsTest.PanelRectsTileTheClient;
var
  r: TRect;
begin
  // 500 wide, two columns 10 apart: (500 - 10) div 2 = 245 each
  r := TyCalendarPanelRect(Rect(0, 0, 500, 401), 2, 2, 10, 0);
  AssertEquals('first panel left', 0, r.Left);
  AssertEquals('first panel right', 245, r.Right);
  AssertEquals('first panel bottom', 195, r.Bottom);
  r := TyCalendarPanelRect(Rect(0, 0, 500, 401), 2, 2, 10, 3);
  AssertEquals('last panel left: one panel and one gap in', 255, r.Left);
  AssertEquals('last panel top', 205, r.Top);
  AssertEquals('last panel takes the right edge', 500, r.Right);
  AssertEquals('last panel takes the leftover pixel', 401, r.Bottom);
end;

procedure TCalendarWeeksPanelsTest.FourWeeksMakeFourTallerRows;
{ 240 x 220 classic: the rows share 220 - 28 - 20 = 172 px. Six rows are 28 tall, four 43. }
var
  r: TRect;
  d: TDateTime;
begin
  FCal.NumberOfWeeksInView := 4;
  r := FCal.DayItemRect(EncodeDate(2026, 12, 15));   // row 2 (week of 14 Dec), column 1
  AssertEquals('row 2 top', 48 + 2 * 43, r.Top);
  AssertEquals('row height', 43, r.Bottom - r.Top);
  AssertEquals('column 1 left', 34, r.Left);
  AssertTrue('a point in the last row is a day',
    FCal.DateAt(Point(50, 48 + 3 * 43 + 20), d));
  AssertEquals('the last row is the week of 21 December', EncodeDate(2026, 12, 22), d, 0);
  AssertTrue('the 28th is below the four rows',
    IsRectEmpty(FCal.DayItemRect(EncodeDate(2026, 12, 28))));
end;

procedure TCalendarWeeksPanelsTest.WeeksStayInsideTwoToEight;
begin
  FCal.NumberOfWeeksInView := 1;
  AssertEquals('below two', TyCalendarMinWeeks, FCal.NumberOfWeeksInView);
  FCal.NumberOfWeeksInView := 20;
  AssertEquals('above eight', TyCalendarMaxWeeks, FCal.NumberOfWeeksInView);
end;

procedure TCalendarWeeksPanelsTest.TheSecondPanelShowsTheNextMonth;
{ Two panels in 500 x 220, 12 apart (the classic theme names no gap): 244 each, the second
  from x = 256. Its first column is 244 div 7 = 34 wide; row 1 of January 2027 (Monday-first,
  1 Jan is a Friday) is the week of Monday 4 January. }
var
  d: TDateTime;
begin
  FCal.MonthColumns := 2;
  FCal.SetBounds(0, 0, 500, 220);
  AssertTrue('a day', FCal.DateAt(Point(256 + 10, 48 + 28 + 10), d));
  AssertEquals('the second panel is January', EncodeDate(2027, 1, 4), d, 0);
  AssertTrue('the first panel is still December', FCal.DateAt(Point(10, 48 + 28 + 10), d));
  AssertEquals('December row 1', EncodeDate(2026, 12, 7), d, 0);
end;

procedure TCalendarWeeksPanelsTest.ASpillDayIsOnScreenOnce;
var
  r: TRect;
  d: TDateTime;
begin
  FCal.MonthColumns := 2;
  FCal.SetBounds(0, 0, 500, 220);
  r := FCal.DayItemRect(EncodeDate(2026, 12, 31));
  AssertTrue('31 December is in the first panel', r.Right <= 250);
  { January's first row starts on Monday 28 December: that cell stays blank }
  AssertFalse('the second panel leaves 28 December blank',
    FCal.DateAt(Point(256 + 10, 48 + 10), d));
  AssertTrue('1 January is in the second panel',
    FCal.DayItemRect(EncodeDate(2027, 1, 1)).Left >= 256);
  { The first panel's own spill-over after the 31st is January's: blank there too }
  AssertFalse('the first panel leaves 1 January blank',
    FCal.DateAt(Point(4 * 34 + 10, 48 + 4 * 28 + 10), d));
end;

procedure TCalendarWeeksPanelsTest.TheArrowsSitOnTheOuterPanels;
begin
  FCal.MonthColumns := 2;
  FCal.SetBounds(0, 0, 500, 220);
  AssertEquals('the second panel''s leading edge is title, not an arrow',
    Ord(cpTitle), Ord(FCal.HitTest(Point(256 + 5, 10))));
  AssertEquals('the first panel''s trailing edge is title',
    Ord(cpTitle), Ord(FCal.HitTest(Point(244 - 5, 10))));
  FCal.Down(495, 10);
  AssertEquals('the far arrow moves the whole block: two months on', 2, FCal.ViewMonth);
  AssertEquals('into 2027', 2027, FCal.ViewYear);
  FCal.Down(5, 10);
  AssertEquals('the near arrow moves it back', 12, FCal.ViewMonth);
  AssertEquals('to 2026', 2026, FCal.ViewYear);
end;

procedure TCalendarWeeksPanelsTest.PagingMovesTheWholeBlock;
begin
  FCal.MonthColumns := 3;
  FCal.MonthRows := 2;
  FCal.SetBounds(0, 0, 760, 460);
  FCal.Down(755, 10);   // the top row's last panel: the on arrow
  AssertEquals('six months on', 6, FCal.ViewMonth);
  AssertEquals('of 2027', 2027, FCal.ViewYear);
  FCal.SelectionMode := smNone;   // there Page Up / Down page the view
  FCal.Key(VK_PRIOR);
  AssertEquals('Page Up: six back', 12, FCal.ViewMonth);
  AssertEquals('to 2026', 2026, FCal.ViewYear);
  FCal.MonthRows := 1;
  FCal.MonthColumns := 1;
  FCal.Key(VK_NEXT);
  AssertEquals('one panel pages one month', 1, FCal.ViewMonth);
end;

procedure TCalendarWeeksPanelsTest.WalkingIntoTheSecondPanelKeepsTheView;
begin
  FCal.MonthColumns := 2;
  FCal.Date := EncodeDate(2026, 12, 31);
  FCal.Key(VK_RIGHT);
  AssertEquals('moved to 1 January', EncodeDate(2027, 1, 1), FCal.Date, 0);
  AssertEquals('December is still the first panel', 12, FCal.ViewMonth);
  AssertEquals('of 2026', 2026, FCal.ViewYear);
end;

procedure TCalendarWeeksPanelsTest.WalkingPastTheLastPanelMovesTheViewOnlyThatFar;
begin
  FCal.MonthColumns := 2;
  FCal.Date := EncodeDate(2027, 1, 31);   // first panel December, from the 15th
  AssertEquals('no move while January shows', 12, FCal.ViewMonth);
  FCal.Key(VK_RIGHT);                      // 1 February
  AssertEquals('February takes the last panel: January first', 1, FCal.ViewMonth);
  AssertEquals('of 2027', 2027, FCal.ViewYear);
  FCal.Date := EncodeDate(2026, 6, 1);
  AssertEquals('a date before the view: the first panel', 6, FCal.ViewMonth);
end;

procedure TCalendarWeeksPanelsTest.PreferredSizeCountsWeeksAndPanels;
var
  s, e: TSize;
begin
  FCal.MonthColumns := 3;
  FCal.NumberOfWeeksInView := 5;
  s := FCal.PreferredSize(96);
  e := TyCalendarSizeForLayout(FCal.ActiveController, 5, 3, 1);
  AssertEquals('width: three panels', e.cx, s.cx);
  AssertEquals('height: five weeks', e.cy, s.cy);
  AssertTrue('wider than one panel', s.cx > 2 * TyCalendarClassicW);
end;

procedure TCalendarWeeksPanelsTest.HomeWalksTheKeyboardDaysMonth;
begin
  FCal.MonthColumns := 2;
  FCal.Date := EncodeDate(2027, 1, 20);   // shows in the second panel
  FCal.Key(VK_HOME);
  AssertEquals('Home goes to 1 January, not 1 December', EncodeDate(2027, 1, 1), FCal.Date, 0);
end;

{ TCalendarOwnerDrawTest }

procedure TCalendarOwnerDrawTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(
    'TyCalendar { background: #FFFFFF; color: #111111; }' +
    'TyCalendarCell:hover { background: #00C000; }' +
    'TyCalendarCell:selected { background: #3B82F6; color: #FFFFFF; }');
  FCal := TCalVclProbe.Create(FForm);
  FCal.Parent := FForm;
  FCal.Controller := FCtl;
  FCal.Font.PixelsPerInch := 96;
  FCal.FirstDayOfWeek := wdMonday;
  FCal.SetBounds(0, 0, 240, 220);
  FCal.Date := EncodeDate(2026, 12, 15);
  FLog := TCalDrawLog.Create;
  FLog.Fill := clNone;
  FBmp := TBitmap.Create;
  FBmp.PixelFormat := pf24bit;
  FBmp.SetSize(240, 220);
end;

procedure TCalendarOwnerDrawTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
  FreeAndNil(FLog);
  FreeAndNil(FBmp);
end;

procedure TCalendarOwnerDrawTest.Paint;
begin
  FBmp.Canvas.Brush.Color := SENTINEL;
  FBmp.Canvas.FillRect(0, 0, FBmp.Width, FBmp.Height);
  FCal.Render(FBmp.Canvas, Rect(0, 0, FBmp.Width, FBmp.Height), 96);
end;

function TCalendarOwnerDrawTest.CellCenter(ADate: TDateTime): TPoint;
var
  r: TRect;
begin
  r := FCal.DayItemRect(ADate);
  Result := Point((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
end;

function TCalendarOwnerDrawTest.CountPixels(const R: TRect; AColor: TColor): Integer;
var
  x, y: Integer;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
      if FBmp.Canvas.Pixels[x, y] = AColor then Inc(Result);
end;

procedure TCalendarOwnerDrawTest.EveryShownDayIsHandedOverOnce;
var
  i: Integer;
begin
  FCal.OnDrawDayItem := @FLog.Owner;
  Paint;
  AssertEquals('six weeks of seven days', 42, Length(FLog.Dates));
  AssertEquals('starting on Monday 30 November', EncodeDate(2026, 11, 30), FLog.Dates[0], 0);
  for i := 1 to High(FLog.Dates) do
    AssertEquals('one day after the other', FLog.Dates[i - 1] + 1, FLog.Dates[i], 0);
end;

procedure TCalendarOwnerDrawTest.TheHandlerGetsTheCellsClientRect;
var
  i: Integer;
  r: TRect;
begin
  FCal.OnDrawDayItem := @FLog.Owner;
  Paint;
  i := FLog.IndexOf(EncodeDate(2026, 12, 15));   // row 2, column 1 of 240 x 220
  AssertTrue('15 December drawn', i >= 0);
  r := FLog.Rects[i];
  AssertEquals('left', 34, r.Left);
  AssertEquals('top', 48 + 2 * 28, r.Top);
  AssertEquals('right', 68, r.Right);
  AssertEquals('bottom', 48 + 3 * 28, r.Bottom);
end;

procedure TCalendarOwnerDrawTest.TheStatesAreTold;
var
  i: Integer;
begin
  FCal.MinDate := EncodeDate(2026, 12, 3);
  FCal.OnDrawDayItem := @FLog.Owner;
  Paint;
  i := FLog.IndexOf(EncodeDate(2026, 12, 15));
  AssertTrue('the date is selected', cisSelected in FLog.States[i]);
  AssertFalse('a selected day is not out of its month', cisOtherMonth in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 16));
  AssertFalse('the next day is not', cisSelected in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 11, 30));
  AssertTrue('30 November is another month', cisOtherMonth in FLog.States[i]);
  AssertTrue('and below MinDate', cisDisabled in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 2));
  AssertTrue('2 December is below MinDate', cisDisabled in FLog.States[i]);
  AssertFalse('but of the month', cisOtherMonth in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 3));
  AssertFalse('MinDate itself is not disabled', cisDisabled in FLog.States[i]);
  { today: show the month that holds it }
  FLog.Clear;
  FCal.MinDate := 0;
  FCal.Date := DateOf(Now);
  Paint;
  i := FLog.IndexOf(DateOf(Now));
  AssertTrue('today is today', cisToday in FLog.States[i]);
  i := FLog.IndexOf(DateOf(Now) + 1);
  if i >= 0 then
    AssertFalse('tomorrow is not', cisToday in FLog.States[i]);
end;

procedure TCalendarOwnerDrawTest.TheHotDayFollowsThePointer;
var
  p: TPoint;
  i: Integer;
begin
  FCal.OnDrawDayItem := @FLog.Owner;
  p := CellCenter(EncodeDate(2026, 12, 17));
  FCal.Move(p.X, p.Y);
  Paint;
  i := FLog.IndexOf(EncodeDate(2026, 12, 17));
  AssertTrue('the day under the pointer is hot', cisHot in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 18));
  AssertFalse('its neighbour is not', cisHot in FLog.States[i]);
  FLog.Clear;
  FCal.Leave;
  Paint;
  i := FLog.IndexOf(EncodeDate(2026, 12, 17));
  AssertFalse('leaving the control cools it', cisHot in FLog.States[i]);
  FLog.Clear;
  FCal.Move(p.X, p.Y);
  FCal.Move(5, 5);   // the header
  Paint;
  i := FLog.IndexOf(EncodeDate(2026, 12, 17));
  AssertFalse('moving off the days cools it', cisHot in FLog.States[i]);
end;

procedure TCalendarOwnerDrawTest.TheHoverLookIsPainted;
var
  r: TRect;
  p: TPoint;
begin
  r := FCal.DayItemRect(EncodeDate(2026, 12, 17));
  Paint;
  AssertEquals('no hover colour before the pointer comes', 0, CountPixels(r, $0000C000));
  p := CellCenter(EncodeDate(2026, 12, 17));
  FCal.Move(p.X, p.Y);
  Paint;
  AssertTrue('the theme''s :hover background under the pointer',
    CountPixels(r, $0000C000) > (r.Right - r.Left) * (r.Bottom - r.Top) div 2);
end;

procedure TCalendarOwnerDrawTest.OwnerDrawReplacesTheDefault;
var
  r: TRect;
begin
  r := FCal.DayItemRect(EncodeDate(2026, 12, 15));
  Paint;
  AssertTrue('the selected day is accent-filled by default', CountPixels(r, ACCENT) > 100);
  FCal.OnDrawDayItem := @FLog.Owner;   // draws nothing
  Paint;
  AssertEquals('owner-drawn: the calendar paints nothing of it', 0, CountPixels(r, ACCENT));
end;

procedure TCalendarOwnerDrawTest.TheHandlersDrawingStaysOnTheCanvas;
var
  r: TRect;
begin
  FLog.Fill := clRed;
  FLog.Spill := 20;   // the handler paints well past its cell
  FCal.OnDrawDayItem := @FLog.Owner;
  Paint;
  r := FCal.DayItemRect(EncodeDate(2026, 12, 15));
  AssertEquals('the whole cell is the handler''s red',
    (r.Right - r.Left) * (r.Bottom - r.Top), CountPixels(r, clRed));
  AssertEquals('clipped to the cell: the weekday row above the first week stays clear', 0,
    CountPixels(Rect(0, 28, 240, 48), clRed));
end;

procedure TCalendarOwnerDrawTest.TheRectIsInTheCanvasesCoordinates;
{ Painted into a rect that does not start at the origin, the handler still gets the rect
  the cell occupies on the canvas it was handed. }
var
  i: Integer;
begin
  FBmp.SetSize(260, 240);
  FCal.OnDrawDayItem := @FLog.Owner;
  FBmp.Canvas.Brush.Color := SENTINEL;
  FBmp.Canvas.FillRect(0, 0, 260, 240);
  FCal.Render(FBmp.Canvas, Rect(10, 5, 250, 225), 96);
  i := FLog.IndexOf(EncodeDate(2026, 12, 15));
  AssertEquals('left, moved with the paint', 10 + 34, FLog.Rects[i].Left);
  AssertEquals('top, moved with the paint', 5 + 48 + 2 * 28, FLog.Rects[i].Top);
end;

procedure TCalendarOwnerDrawTest.CustomDrawPaintsTheBackgroundFirst;
var
  r: TRect;
begin
  FLog.KeepDefault := False;   // the content is the handler's; the background is not
  FCal.OnCustomDrawDayItem := @FLog.Custom;
  Paint;
  r := FCal.DayItemRect(EncodeDate(2026, 12, 15));
  AssertEquals('the handler was called for every day', 42, Length(FLog.Dates));
  AssertTrue('the selected background is under the handler', CountPixels(r, ACCENT) > 100);
end;

procedure TCalendarOwnerDrawTest.CustomDrawKeepsTheContentWhenAsked;
var
  r: TRect;
  area: Integer;
begin
  FLog.Fill := clRed;
  FLog.KeepDefault := True;
  FCal.OnCustomDrawDayItem := @FLog.Custom;
  Paint;
  r := FCal.DayItemRect(EncodeDate(2026, 12, 16));
  area := (r.Right - r.Left) * (r.Bottom - r.Top);
  AssertTrue('mostly the handler''s red', CountPixels(r, clRed) > area div 2);
  AssertTrue('with the day number painted over it', CountPixels(r, clRed) < area);
end;

procedure TCalendarOwnerDrawTest.CustomDrawDropsTheContentWhenTold;
var
  r: TRect;
begin
  FLog.Fill := clRed;
  FLog.KeepDefault := False;
  FCal.OnCustomDrawDayItem := @FLog.Custom;
  Paint;
  r := FCal.DayItemRect(EncodeDate(2026, 12, 16));
  AssertEquals('only the handler''s red', (r.Right - r.Left) * (r.Bottom - r.Top),
    CountPixels(r, clRed));
end;

procedure TCalendarOwnerDrawTest.DefaultDrawDayItemPaintsTheLookOfTheState;
var
  bmp: TBitmap;
  x, y, blue: Integer;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(40, 30);
    bmp.Canvas.Brush.Color := SENTINEL;
    bmp.Canvas.FillRect(0, 0, 40, 30);
    FCal.DefaultDrawDayItem(bmp.Canvas, EncodeDate(2026, 12, 16), Rect(4, 2, 38, 30),
      [cisSelected]);
    blue := 0;
    for y := 0 to 29 do
      for x := 0 to 39 do
        if bmp.Canvas.Pixels[x, y] = ACCENT then Inc(blue);
    AssertTrue('the selected look, accent-filled', blue > 300);
    AssertEquals('inside the rect it was given', SENTINEL, bmp.Canvas.Pixels[1, 1]);
  finally
    bmp.Free;
  end;
end;

procedure TCalendarOwnerDrawTest.MonthItemsAreHandedOver;
var
  i: Integer;
begin
  FCal.OnDrawMonthItem := @FLog.Owner;
  FCal.Down(120, 10);   // the title: zoom out to the months
  AssertEquals('months view', Ord(cvmMonths), Ord(FCal.ViewMode));
  Paint;
  AssertEquals('twelve months', 12, Length(FLog.Dates));
  for i := 0 to 11 do
    AssertEquals('the first of each month', EncodeDate(2026, i + 1, 1), FLog.Dates[i], 0);
  AssertTrue('December is selected', cisSelected in FLog.States[11]);
  AssertFalse('November is not', cisSelected in FLog.States[10]);
  { a 4 x 3 grid below a 28 px header in 240 x 220: 60 x 64 cells }
  AssertEquals('June: column 1, row 1 -- left', 60, FLog.Rects[5].Left);
  AssertEquals('June: top', 28 + 64, FLog.Rects[5].Top);
end;

procedure TCalendarOwnerDrawTest.YearAndDecadeItemsAreHandedOver;
begin
  FCal.OnDrawYearItem := @FLog.Owner;
  FCal.OnDrawDecadeItem := @FLog.Owner;
  FCal.Down(120, 10);
  FCal.Down(120, 10);   // years
  AssertEquals('years view', Ord(cvmYears), Ord(FCal.ViewMode));
  Paint;
  AssertEquals('twelve years', 12, Length(FLog.Dates));
  AssertEquals('2019 leads the 2020s', 2019, YearOf(FLog.Dates[0]));
  AssertTrue('a spill year is disabled', cisDisabled in FLog.States[0]);
  AssertFalse('a year of the decade is not', cisDisabled in FLog.States[1]);
  AssertTrue('2026 is selected', cisSelected in FLog.States[7]);
  FLog.Clear;
  FCal.Down(120, 10);   // decades
  Paint;
  AssertEquals('twelve decades', 12, Length(FLog.Dates));
  AssertEquals('1990 leads the 2000s', 1990, YearOf(FLog.Dates[0]));
  AssertTrue('the 2020s are selected', cisSelected in FLog.States[3]);
end;

{ TCalendarSelectionTest }

procedure TCalendarSelectionTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FCal := TCalVclProbe.Create(FForm);
  FCal.Parent := FForm;
  FCal.Font.PixelsPerInch := 96;
  FCal.FirstDayOfWeek := wdMonday;
  FCal.SetBounds(0, 0, 240, 220);
  FCal.Date := EncodeDate(2026, 12, 15);
  FCal.OnSelectionChange := @SelChanged;
  FCal.OnChange := @Changed;
  FCal.OnAccept := @Accepted;
  FLog := TCalDrawLog.Create;
  FLog.Fill := clNone;
  FSelEvents := 0;
  FChanges := 0;
  FAccepts := 0;
end;

procedure TCalendarSelectionTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FLog);
end;

procedure TCalendarSelectionTest.SelChanged(Sender: TObject);
begin
  Inc(FSelEvents);
end;

procedure TCalendarSelectionTest.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TCalendarSelectionTest.Accepted(Sender: TObject);
begin
  Inc(FAccepts);
end;

procedure TCalendarSelectionTest.ClickDay(ADay: Word; AShift: TShiftState);
var
  r: TRect;
begin
  r := FCal.DayItemRect(EncodeDate(2026, 12, ADay));
  AssertFalse('day ' + IntToStr(ADay) + ' on screen', IsRectEmpty(r));
  FCal.Down((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2, AShift);
  FCal.Up((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
end;

{ The selected days of December 2026 as '10,11,12'. }
function TCalendarSelectionTest.Selected: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FCal.SelectionCount - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + IntToStr(DayOf(FCal.SelectedDates[i]));
  end;
end;

procedure TCalendarSelectionTest.SingleIsTheDefault;
begin
  AssertEquals('smSingle', Ord(smSingle), Ord(FCal.SelectionMode));
  AssertEquals('one day', '15', Selected);
  AssertEquals('from', EncodeDate(2026, 12, 15), FCal.DateFrom, 0);
  AssertEquals('to', EncodeDate(2026, 12, 15), FCal.DateTo, 0);
  ClickDay(10);
  AssertEquals('a click moves it', '10', Selected);
  AssertEquals('and tells', 1, FSelEvents);
end;

procedure TCalendarSelectionTest.ARangeIsAClickAndAShiftClick;
begin
  FCal.SelectionMode := smRange;
  ClickDay(10);
  ClickDay(14, [ssShift]);
  AssertEquals('10 to 14', '10,11,12,13,14', Selected);
  AssertEquals('DateFrom', EncodeDate(2026, 12, 10), FCal.DateFrom, 0);
  AssertEquals('DateTo', EncodeDate(2026, 12, 14), FCal.DateTo, 0);
  AssertTrue('the 12th is in it', FCal.IsDateSelected(EncodeDate(2026, 12, 12)));
  AssertFalse('the 15th is not', FCal.IsDateSelected(EncodeDate(2026, 12, 15)));
  AssertEquals('Date is the end that moved', EncodeDate(2026, 12, 14), FCal.Date, 0);
  ClickDay(20);
  AssertEquals('a plain click starts again', '20', Selected);
end;

procedure TCalendarSelectionTest.ARangeRunsEitherWay;
begin
  FCal.SelectionMode := smRange;
  ClickDay(14);
  ClickDay(10, [ssShift]);
  AssertEquals('backwards is the same run', '10,11,12,13,14', Selected);
  AssertEquals('Date is where it went', EncodeDate(2026, 12, 10), FCal.Date, 0);
end;

procedure TCalendarSelectionTest.ShiftArrowsExtendTheRunAndArrowsCollapseIt;
begin
  FCal.SelectionMode := smRange;
  FCal.Date := EncodeDate(2026, 12, 10);
  FCal.Key(VK_RIGHT, [ssShift]);
  FCal.Key(VK_RIGHT, [ssShift]);
  FCal.Key(VK_DOWN, [ssShift]);
  AssertEquals('Shift extends: 10 to 19', '10,11,12,13,14,15,16,17,18,19', Selected);
  FCal.Key(VK_LEFT);
  AssertEquals('an arrow alone collapses onto the day it reaches', '18', Selected);
end;

procedure TCalendarSelectionTest.MaxSelectRangeCapsTheRun;
begin
  FCal.SelectionMode := smRange;
  FCal.MaxSelectRange := 3;
  ClickDay(10);
  ClickDay(20, [ssShift]);
  AssertEquals('three days forward', '10,11,12', Selected);
  ClickDay(1, [ssShift]);
  AssertEquals('three days back', '8,9,10', Selected);
  FCal.MaxSelectRange := 0;
  ClickDay(20, [ssShift]);
  AssertEquals('no limit', 11, FCal.SelectionCount);
end;

procedure TCalendarSelectionTest.ADragCarriesTheRun;
var
  r: TRect;
begin
  FCal.SelectionMode := smRange;
  r := FCal.DayItemRect(EncodeDate(2026, 12, 10));
  FCal.Down((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  r := FCal.DayItemRect(EncodeDate(2026, 12, 13));
  FCal.Move((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2, [ssLeft]);
  AssertEquals('dragged to the 13th', '10,11,12,13', Selected);
  FCal.Up((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  r := FCal.DayItemRect(EncodeDate(2026, 12, 16));
  FCal.Move((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2, [ssLeft]);
  AssertEquals('after the release a move does nothing', '10,11,12,13', Selected);
end;

procedure TCalendarSelectionTest.AClickTurnsADayOnAndOff;
begin
  FCal.SelectionMode := smMultiple;
  AssertEquals('the standing day', '15', Selected);
  ClickDay(10);
  ClickDay(20);
  AssertEquals('two more, in order', '10,15,20', Selected);
  ClickDay(15);
  AssertEquals('a second click turns one off', '10,20', Selected);
  AssertEquals('Date is the last clicked', EncodeDate(2026, 12, 15), FCal.Date, 0);
  AssertEquals('DateFrom: the earliest', EncodeDate(2026, 12, 10), FCal.DateFrom, 0);
  AssertEquals('DateTo: the latest', EncodeDate(2026, 12, 20), FCal.DateTo, 0);
end;

procedure TCalendarSelectionTest.AShiftClickAddsTheDaysBetween;
begin
  FCal.SelectionMode := smMultiple;
  ClickDay(3);
  ClickDay(6, [ssShift]);
  AssertEquals('3 to 6 joins 15', '3,4,5,6,15', Selected);
end;

procedure TCalendarSelectionTest.SpaceTurnsTheKeyboardDayOnAndOff;
begin
  FCal.SelectionMode := smMultiple;
  FCal.Key(VK_RIGHT);
  AssertEquals('an arrow moves the keyboard''s day only', '15', Selected);
  AssertEquals('to the 16th', EncodeDate(2026, 12, 16), FCal.Date, 0);
  FCal.Key(VK_SPACE);
  AssertEquals('Space turns it on', '15,16', Selected);
  AssertEquals('and accepts nothing', 0, FAccepts);
  FCal.Key(VK_SPACE);
  AssertEquals('and off', '15', Selected);
  FCal.Key(VK_RIGHT, [ssShift]);
  AssertEquals('Shift+arrow takes the day left and the day reached', '15,16,17', Selected);
end;

procedure TCalendarSelectionTest.OnSelectionChangeIsTheUsersOnly;
begin
  FCal.SelectionMode := smRange;
  ClickDay(10);
  AssertEquals('a click that moves the run', 1, FSelEvents);
  ClickDay(14, [ssShift]);
  AssertEquals('the run grows', 2, FSelEvents);
  ClickDay(14, [ssShift]);
  AssertEquals('the same run again: nothing', 2, FSelEvents);
  FCal.SelectRange(EncodeDate(2026, 12, 1), EncodeDate(2026, 12, 3));
  FCal.Date := EncodeDate(2026, 12, 9);
  AssertEquals('code is silent', 2, FSelEvents);
  AssertTrue('OnChange still follows Date', FChanges >= 2);
end;

procedure TCalendarSelectionTest.NoneSelectsNothing;
begin
  FCal.SelectionMode := smNone;
  AssertEquals('nothing selected', 0, FCal.SelectionCount);
  AssertFalse('not even Date', FCal.IsDateSelected(FCal.Date));
  ClickDay(10);
  AssertEquals('a click picks nothing', EncodeDate(2026, 12, 15), FCal.Date, 0);
  AssertEquals('and accepts nothing', 0, FAccepts);
  FCal.Key(VK_RIGHT);
  AssertEquals('an arrow neither', EncodeDate(2026, 12, 15), FCal.Date, 0);
  FCal.Key(VK_RETURN);
  FCal.Key(VK_SPACE);
  AssertEquals('Enter and Space accept nothing', 0, FAccepts);
  FCal.Key(VK_NEXT);
  AssertEquals('Page Down still pages', 1, FCal.ViewMonth);
  AssertEquals('no event', 0, FSelEvents);
end;

procedure TCalendarSelectionTest.DateCollapsesTheSelection;
begin
  FCal.SelectionMode := smMultiple;
  ClickDay(10);
  FCal.Date := EncodeDate(2026, 12, 20);
  AssertEquals('Date := is that day alone', '20', Selected);
  FCal.SelectionMode := smRange;
  ClickDay(10);
  ClickDay(12, [ssShift]);
  FCal.Date := EncodeDate(2026, 12, 12);   // the end the run already has
  AssertEquals('even onto the day it holds', '12', Selected);
end;

procedure TCalendarSelectionTest.TheBoundsTrimTheSelection;
begin
  FCal.SelectionMode := smMultiple;
  ClickDay(10);
  ClickDay(20);
  FCal.MinDate := EncodeDate(2026, 12, 12);
  AssertEquals('the 10th is gone', '15,20', Selected);
  FCal.MinDate := 0;
  FCal.SelectionMode := smRange;
  FCal.SelectRange(EncodeDate(2026, 12, 18), EncodeDate(2026, 12, 25));
  FCal.MaxDate := EncodeDate(2026, 12, 21);
  AssertEquals('the run stops at MaxDate', '18,19,20,21', Selected);
  FCal.MaxDate := EncodeDate(2026, 12, 16);
  AssertEquals('both ends inside', '16', Selected);
end;

procedure TCalendarSelectionTest.SelectRangeFromCode;
begin
  FCal.SelectionMode := smRange;
  FCal.SelectRange(EncodeDate(2026, 12, 9), EncodeDate(2026, 12, 5));
  AssertEquals('5 to 9', '5,6,7,8,9', Selected);
  AssertEquals('Date is ATo', EncodeDate(2026, 12, 5), FCal.Date, 0);
  FCal.SelectionMode := smMultiple;
  FCal.SelectRange(EncodeDate(2026, 12, 1), EncodeDate(2026, 12, 3));
  AssertEquals('the set is the run', '1,2,3', Selected);
  FCal.SelectionMode := smSingle;
  FCal.SelectRange(EncodeDate(2026, 12, 7), EncodeDate(2026, 12, 9));
  AssertEquals('one day: AFrom', '7', Selected);
end;

procedure TCalendarSelectionTest.AddAndRemove;
begin
  FCal.SelectionMode := smMultiple;
  FCal.AddToSelectedDates(EncodeDate(2026, 12, 3));
  AssertEquals('added', '3,15', Selected);
  AssertTrue('removed', FCal.RemoveFromSelectedDates(EncodeDate(2026, 12, 15)));
  AssertFalse('not there twice', FCal.RemoveFromSelectedDates(EncodeDate(2026, 12, 15)));
  AssertEquals('left', '3', Selected);
  FCal.ClearSelection;
  AssertEquals('cleared', 0, FCal.SelectionCount);
  FCal.SelectionMode := smRange;
  FCal.AddToSelectedDates(EncodeDate(2026, 12, 18));
  AssertEquals('the run widens to it', '15,16,17,18', Selected);
end;

procedure TCalendarSelectionTest.TheRangeStatesAreTold;
var
  bmp: TBitmap;
  i: Integer;
begin
  FCal.SelectionMode := smRange;
  FCal.SelectRange(EncodeDate(2026, 12, 10), EncodeDate(2026, 12, 14));
  FCal.OnDrawDayItem := @FLog.Owner;
  bmp := TBitmap.Create;
  try
    bmp.SetSize(240, 220);
    FCal.Render(bmp.Canvas, Rect(0, 0, 240, 220), 96);
  finally
    bmp.Free;
  end;
  i := FLog.IndexOf(EncodeDate(2026, 12, 10));
  AssertTrue('an end is selected', cisSelected in FLog.States[i]);
  AssertFalse('an end is not inside', cisInRange in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 12));
  AssertTrue('the middle is selected', cisSelected in FLog.States[i]);
  AssertTrue('and inside', cisInRange in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 15));
  AssertFalse('past the run', cisSelected in FLog.States[i]);
end;

function Center(const R: TRect): TPoint;
begin
  Result := Point((R.Left + R.Right) div 2, (R.Top + R.Bottom) div 2);
end;

procedure TCalendarSelectionTest.ADragOntoASpillDayKeepsTheView;
{ December 2026, Monday-first: row 4 runs Mon 28 Dec .. Sun 3 Jan, row 5 is 4..10 Jan, all
  shown greyed in the December view. }
var
  p, q: TPoint;
  r: TRect;
begin
  FCal.SelectionMode := smRange;
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 28)));
  FCal.Down(p.X, p.Y);
  r := FCal.DayItemRect(EncodeDate(2027, 1, 2));
  q := Center(r);
  FCal.Move(q.X, q.Y, [ssLeft]);
  AssertEquals('the view stays on December', 12, FCal.ViewMonth);
  AssertEquals('of 2026', 2026, FCal.ViewYear);
  AssertEquals('the run reaches the spill-over day', EncodeDate(2027, 1, 2), FCal.DateTo, 0);
  AssertEquals('from where it started', EncodeDate(2026, 12, 28), FCal.DateFrom, 0);
  FCal.Move(q.X + 1, q.Y, [ssLeft]);
  AssertEquals('a pixel on: the same day', EncodeDate(2027, 1, 2), FCal.DateTo, 0);
  FCal.Move(q.X, q.Y + (r.Bottom - r.Top), [ssLeft]);
  AssertEquals('a row lower: 9 January, under the pointer', EncodeDate(2027, 1, 9), FCal.DateTo, 0);
  AssertEquals('and still the December view', 12, FCal.ViewMonth);
end;

procedure TCalendarSelectionTest.NoMonthChangeStopsADragAtTheMonth;
var
  p: TPoint;
begin
  FCal.DisplaySettings := FCal.DisplaySettings + [dsNoMonthChange];
  FCal.SelectionMode := smRange;
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 28)));
  FCal.Down(p.X, p.Y);
  p := Center(FCal.DayItemRect(EncodeDate(2027, 1, 2)));
  FCal.Move(p.X, p.Y, [ssLeft]);
  AssertEquals('a click there is refused, so is the drag', '28', Selected);
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 30)));
  FCal.Move(p.X, p.Y, [ssLeft]);
  AssertEquals('back inside the month it goes on', '28,29,30', Selected);
end;

procedure TCalendarSelectionTest.ALostCaptureEndsTheDrag;
var
  p: TPoint;
begin
  FCal.SelectionMode := smRange;
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 10)));
  FCal.Down(p.X, p.Y);
  FCal.LoseCapture;
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 13)));
  FCal.Move(p.X, p.Y, [ssLeft]);
  AssertEquals('the capture went elsewhere: no run', '10', Selected);
end;

procedure TCalendarSelectionTest.APressOffTheDaysEndsAnOldDrag;
var
  p: TPoint;
begin
  FCal.SelectionMode := smRange;
  FCal.DisplaySettings := FCal.DisplaySettings + [dsShowWeekNumbers];
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 10)));
  FCal.Down(p.X, p.Y);   // a drag starts; its button-up never comes
  FCal.Down(5, 48 + 2 * 28 + 10);   // a press on the week-number column
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 17)));
  FCal.Move(p.X, p.Y, [ssLeft]);
  AssertEquals('the old drag does not come back', '10', Selected);
end;

procedure TCalendarSelectionTest.ADateFromCodeEndsTheDrag;
var
  p: TPoint;
begin
  FCal.SelectionMode := smRange;
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 10)));
  FCal.Down(p.X, p.Y);
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 13)));
  FCal.Move(p.X, p.Y, [ssLeft]);
  FCal.Date := EncodeDate(2026, 12, 20);
  p := Center(FCal.DayItemRect(EncodeDate(2026, 12, 14)));
  FCal.Move(p.X, p.Y, [ssLeft]);
  AssertEquals('the date from code stands; the drag is over', '20', Selected);
end;

procedure TCalendarWeeksPanelsTest.FewerPanelsBringTheDayBack;
begin
  FCal.MonthColumns := 3;
  FCal.SetBounds(0, 0, 760, 220);
  FCal.Date := EncodeDate(2027, 2, 10);
  AssertEquals('three panels: December leads', 12, FCal.ViewMonth);
  FCal.MonthColumns := 1;
  FCal.SetBounds(0, 0, 240, 220);
  AssertEquals('one panel: the day''s month', 2, FCal.ViewMonth);
  AssertEquals('of 2027', 2027, FCal.ViewYear);
  AssertFalse('on screen', IsRectEmpty(FCal.DayItemRect(FCal.Date)));
end;

procedure TranslateAnnual(const AValue: string);
var
  po: TPOFile;
begin
  po := TPOFile.Create(True);
  try
    po.ReadPOText(
      'msgid ""'                                            + LineEnding +
      'msgstr ""'                                           + LineEnding +
      '"Content-Type: text/plain; charset=UTF-8\n"'        + LineEnding +
      ''                                                    + LineEnding +
      '#: tycontrols.strconsts.rstycalendarmarkannual'      + LineEnding +
      'msgid "%s (annual)"'                                 + LineEnding +
      'msgstr "' + AValue + '"'                             + LineEnding);
    TranslateUnitResourceStrings('tyControls.StrConsts', po);
  finally
    po.Free;
  end;
end;

procedure TCalendarMarksTest.TheAnnualNameIsTranslatable;
var
  m: TTyCalendarMark;
begin
  m := FCal.MarkedDates.AddDate(EncodeDate(2000, 1, 1), True);
  TranslateAnnual('%s [yearly]');
  try
    AssertEquals('the catalogue''s words', DateToStr(EncodeDate(2000, 1, 1)) + ' [yearly]',
      m.DisplayName);
  finally
    TranslateAnnual('%s (annual)');
  end;
  m.Annual := False;
  AssertEquals('a one-off mark is its date', DateToStr(EncodeDate(2000, 1, 1)), m.DisplayName);
end;

{ TCalendarMarksTest }

procedure TCalendarMarksTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FCal := TCalVclProbe.Create(FForm);
  FCal.Parent := FForm;
  FCal.Font.PixelsPerInch := 96;
  FCal.FirstDayOfWeek := wdMonday;
  FCal.SetBounds(0, 0, 240, 220);
  FCal.Date := EncodeDate(2026, 12, 15);
  FLog := TCalDrawLog.Create;
  FLog.Fill := clNone;
  FAsked := 0;
end;

procedure TCalendarMarksTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FLog);
end;

procedure TCalendarMarksTest.MonthInfo(Sender: TObject; AYear, AMonth: Word;
  var AMarkedDays: TTyCalendarDays);
begin
  Inc(FAsked);
  if (AYear = 2026) and (AMonth = 12) then AMarkedDays := [5, 20];
end;

procedure TCalendarMarksTest.Paint;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.SetSize(240, 220);
    FCal.Render(bmp.Canvas, Rect(0, 0, 240, 220), 96);
  finally
    bmp.Free;
  end;
end;

procedure TCalendarMarksTest.AMarkedDateIsMarked;
begin
  FCal.MarkedDates.AddDate(EncodeDate(2026, 12, 25));
  AssertTrue('the 25th', FCal.IsDateMarked(EncodeDate(2026, 12, 25)));
  AssertFalse('the 24th', FCal.IsDateMarked(EncodeDate(2026, 12, 24)));
  AssertFalse('not every year', FCal.IsDateMarked(EncodeDate(2027, 12, 25)));
end;

procedure TCalendarMarksTest.AnAnnualMarkFallsEveryYear;
begin
  FCal.MarkedDates.AddDate(EncodeDate(2000, 1, 1), True);
  AssertTrue('new year 2027', FCal.IsDateMarked(EncodeDate(2027, 1, 1)));
  AssertTrue('and 1999', FCal.IsDateMarked(EncodeDate(1999, 1, 1)));
  AssertFalse('not the 2nd', FCal.IsDateMarked(EncodeDate(2027, 1, 2)));
end;

procedure TCalendarMarksTest.TheEventIsAskedOncePerMonthOnScreen;
{ A Monday-first December 2026 runs from 30 November to 10 January: three months. }
begin
  FCal.OnGetMonthInfo := @MonthInfo;
  Paint;
  AssertEquals('November, December, January', 3, FAsked);
  Paint;
  AssertEquals('a second paint asks nothing', 3, FAsked);
  AssertTrue('the 20th', FCal.IsDateMarked(EncodeDate(2026, 12, 20)));
  AssertFalse('the 21st', FCal.IsDateMarked(EncodeDate(2026, 12, 21)));
  AssertEquals('answered from what was asked', 3, FAsked);
end;

procedure TCalendarMarksTest.OtherMonthsOnScreenAskAgain;
begin
  FCal.OnGetMonthInfo := @MonthInfo;
  Paint;
  FCal.Key(VK_NEXT);   // January 2027: 28 December to 7 February
  Paint;
  AssertEquals('December, January, February asked anew', 6, FAsked);
end;

procedure TCalendarMarksTest.RefreshMonthInfoAsksAgain;
begin
  FCal.OnGetMonthInfo := @MonthInfo;
  Paint;
  FCal.RefreshMonthInfo;
  Paint;
  AssertEquals('the same three months, asked again', 6, FAsked);
end;

procedure TCalendarMarksTest.TheMarkedStateIsTold;
var
  i: Integer;
begin
  FCal.MarkedDates.AddDate(EncodeDate(2026, 12, 25));
  FCal.OnGetMonthInfo := @MonthInfo;
  FCal.OnDrawDayItem := @FLog.Owner;
  Paint;
  i := FLog.IndexOf(EncodeDate(2026, 12, 25));
  AssertTrue('a collection mark', cisMarked in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 20));
  AssertTrue('an event mark', cisMarked in FLog.States[i]);
  i := FLog.IndexOf(EncodeDate(2026, 12, 21));
  AssertFalse('no mark', cisMarked in FLog.States[i]);
end;

procedure TCalendarMarksTest.TheDotIsTheThemesBackground;
var
  ctl: TTyStyleController;
  bmp: TBitmap;
  r: TRect;

  function RedIn(const AR: TRect): Integer;
  var
    x, y: Integer;
    c: TColor;
  begin
    Result := 0;
    for y := AR.Top to AR.Bottom - 1 do
      for x := AR.Left to AR.Right - 1 do
      begin
        c := bmp.Canvas.Pixels[x, y];
        if (Red(c) > 200) and (Green(c) < 80) and (Blue(c) < 80) then Inc(Result);
      end;
  end;

begin
  ctl := TTyStyleController.Create(nil);
  bmp := TBitmap.Create;
  try
    ctl.LoadThemeCss('TyCalendar { background: #FFFFFF; color: #111111; }' +
      'TyCalendarMark { background: #FF0000; }');
    FCal.Controller := ctl;
    FCal.MarkedDates.AddDate(EncodeDate(2026, 12, 25));
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(240, 220);
    FCal.Render(bmp.Canvas, Rect(0, 0, 240, 220), 96);
    r := FCal.DayItemRect(EncodeDate(2026, 12, 25));
    AssertTrue('a red dot in the marked day', RedIn(r) >= 4);
    AssertTrue('in its lower part', RedIn(Rect(r.Left, (r.Top + r.Bottom) div 2 + 6, r.Right,
      r.Bottom)) >= 4);
    r := FCal.DayItemRect(EncodeDate(2026, 12, 24));
    AssertEquals('none in its neighbour', 0, RedIn(r));
    { a theme whose mark has no background draws no dot }
    ctl.LoadThemeCss('TyCalendar { background: #FFFFFF; color: #111111; }' +
      'TyCalendarMark { font-weight: 700; }');
    FCal.Render(bmp.Canvas, Rect(0, 0, 240, 220), 96);
    AssertEquals('no background, no dot', 0, RedIn(FCal.DayItemRect(EncodeDate(2026, 12, 25))));
  finally
    FCal.Controller := nil;
    bmp.Free;
    ctl.Free;
  end;
end;

procedure TCalendarMarksTest.TheNumberTakesTheThemesWeight;
var
  ctl: TTyStyleController;
  bmp: TBitmap;
  plain, marked: Integer;

  function Ink: Integer;
  var
    r: TRect;
    x, y: Integer;
  begin
    Result := 0;
    r := FCal.DayItemRect(EncodeDate(2026, 12, 25));
    for y := r.Top to r.Bottom - 1 do
      for x := r.Left to r.Right - 1 do
        if Red(bmp.Canvas.Pixels[x, y]) < 128 then Inc(Result);
  end;

begin
  ctl := TTyStyleController.Create(nil);
  bmp := TBitmap.Create;
  try
    ctl.LoadThemeCss('TyCalendar { background: #FFFFFF; color: #000000; }' +
      'TyCalendarMark { font-weight: 700; }');
    FCal.Controller := ctl;
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(240, 220);
    FCal.Render(bmp.Canvas, Rect(0, 0, 240, 220), 96);
    plain := Ink;
    FCal.MarkedDates.AddDate(EncodeDate(2026, 12, 25));
    FCal.Render(bmp.Canvas, Rect(0, 0, 240, 220), 96);
    marked := Ink;
    AssertTrue('bold "25" carries more ink (' + IntToStr(marked) + ' vs ' + IntToStr(plain) + ')',
      marked > plain + 3);
  finally
    FCal.Controller := nil;
    bmp.Free;
    ctl.Free;
  end;
end;

procedure TCalendarMarksTest.AnEmptyCollectionIsNotStored;
begin
  AssertFalse('nothing marked, nothing written', IsStoredProp(FCal, 'MarkedDates'));
  FCal.MarkedDates.AddDate(EncodeDate(2026, 12, 25));
  AssertTrue('a mark is written', IsStoredProp(FCal, 'MarkedDates'));
end;

procedure TCalendarMarksTest.TheMarksStreamThroughAForm;
var
  s: TMemoryStream;
  c2: TTyCalendar;
begin
  FCal.MarkedDates.AddDate(EncodeDate(2026, 12, 25));
  FCal.MarkedDates.AddDate(EncodeDate(2000, 1, 1), True);
  s := TMemoryStream.Create;
  c2 := TTyCalendar.Create(nil);
  try
    s.WriteComponent(FCal);
    s.Position := 0;
    s.ReadComponent(c2);
    AssertEquals('two marks', 2, c2.MarkedDates.Count);
    AssertEquals('the date', EncodeDate(2026, 12, 25), c2.MarkedDates[0].Date, 0);
    AssertFalse('not annual', c2.MarkedDates[0].Annual);
    AssertTrue('annual', c2.MarkedDates[1].Annual);
  finally
    c2.Free;
    s.Free;
  end;
end;

{ TCalendarWeekdayFitTest }

procedure TCalendarWeekdayFitTest.SetUp;
begin
  FSavedSource := TyDateTimeNameSource;
  FSavedFmt := DefaultFormatSettings;
  FDensity := TyDefaultController.Density;
  TyDateTimeNameSource := dnLocale;   // the names below, whatever the machine's
end;

procedure TCalendarWeekdayFitTest.TearDown;
begin
  TyDateTimeNameSource := FSavedSource;
  DefaultFormatSettings := FSavedFmt;
  TyDefaultController.Density := FDensity;
end;

procedure TCalendarWeekdayFitTest.TheWeekdayNamesFitTheirColumns;
const
  ZH: array[1..7] of string = ('周日', '周一', '周二', '周三', '周四', '周五', '周六');
  EN: array[1..7] of string = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  DE: array[1..7] of string = ('So.', 'Mo.', 'Di.', 'Mi.', 'Do.', 'Fr.', 'Sa.');
  PPIS: array[0..3] of Integer = (96, 120, 144, 168);
var
  fails: TStringList;
  dens: TTyDensity;
  lang, k, i, ppi, fs, w, colW: Integer;
  st: TTyStyleSet;
  bmp: TBGRABitmap;
  cal: TTyCalendar;
  sz: TSize;
  r: TRect;
  name: string;
begin
  fails := TStringList.Create;
  bmp := TBGRABitmap.Create(1, 1);
  try
    for dens := Low(TTyDensity) to High(TTyDensity) do
    begin
      TyDefaultController.Density := dens;
      st := TyDefaultController.Model.ResolveStyle('TyCalendarWeekday', '', [tysNormal]);
      fs := st.FontSize;
      if fs <= 0 then fs := TyDefaultController.Model.ResolveStyle('TyCalendar', '', []).FontSize;
      if fs <= 0 then fs := TyFallbackFontSize;
      for lang := 0 to 2 do
      begin
        for i := 1 to 7 do
          case lang of
            0: DefaultFormatSettings.ShortDayNames[i] := ZH[i];
            1: DefaultFormatSettings.ShortDayNames[i] := EN[i];
          else
            DefaultFormatSettings.ShortDayNames[i] := DE[i];
          end;
        for k := 0 to 2 * Length(PPIS) - 1 do
        begin
          ppi := PPIS[k mod Length(PPIS)];
          cal := TTyCalendar.Create(nil);
          try
            cal.Font.PixelsPerInch := ppi;
            cal.MonthColumns := 1 + k div Length(PPIS);   // one panel, then two
            cal.FirstDayOfWeek := wdMonday;
            cal.Date := EncodeDate(2026, 12, 15);
            sz := cal.PreferredSize(ppi);
            cal.SetBounds(0, 0, sz.cx, sz.cy);
            r := cal.DayItemRect(EncodeDate(2026, 12, 15));
            colW := r.Right - r.Left;
            TyConfigureTextFont(bmp, st.FontName, fs, 400, ppi);
            for i := 1 to 7 do
            begin
              name := DefaultFormatSettings.ShortDayNames[i];
              w := bmp.TextSize(name).cx;
              { a gap on each side, or two names read as one }
              if w + 2 * MulDiv(2, ppi, 96) > colW then
                fails.Add(Format('density %d, %d ppi, %d panel(s): "%s" is %d px in a %d px column',
                  [Ord(dens), ppi, cal.MonthColumns, name, w, colW]));
            end;
          finally
            cal.Free;
          end;
        end;
      end;
    end;
    AssertEquals('weekday names that fill or overflow their column:' + LineEnding +
      fails.Text, 0, fails.Count);
  finally
    bmp.Free;
    fails.Free;
  end;
end;

initialization
  RegisterTest(TCalendarWeekdayFitTest);
  RegisterTest(TCalendarWeeksPanelsTest);
  RegisterTest(TCalendarOwnerDrawTest);
  RegisterTest(TCalendarSelectionTest);
  RegisterTest(TCalendarMarksTest);
end.
