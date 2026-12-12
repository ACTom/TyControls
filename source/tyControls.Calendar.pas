unit tyControls.Calendar;
{$mode objfpc}{$H+}
interface
uses
  { Windows comes FIRST on purpose: it declares RECT as a type, which shadows the
    Rect(l,t,r,b) constructor this unit uses everywhere if it is listed later. }
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  Classes, SysUtils, Types, DateUtils, Controls, Graphics, LCLType,
  BGRABitmap,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller;

type
  { Raised by Date/DateTime when the assigned day falls outside MinDate..MaxDate.
    LCL declares the same guard as EInvalidDate (C:/lazarus/lcl/calendar.pp:74,
    raised from CheckRange :293-304); the alias below lets `except on EInvalidDate`
    from a ported form compile unchanged. Ty-prefixed as the primary name so the two
    can coexist in a unit that still uses the LCL Calendar as well. }
  ETyInvalidDate = class(Exception);
  EInvalidDate   = ETyInvalidDate;

  { wdLocaleDefault is LCL's dowDefault (C:/lazarus/lcl/calendar.pp:71): "start the week
    where the OS says this locale starts it". It is APPENDED, not inserted, so every
    existing ordinal and every .lfm that names a weekday keeps its meaning. Resolve it
    with TyResolveFirstDayOfWeek before doing arithmetic on the ordinal -- 7 is not a
    weekday and `Ord(x) mod 7` would silently answer Sunday. }
  TTyWeekDay = (wdSunday, wdMonday, wdTuesday, wdWednesday, wdThursday,
                wdFriday, wdSaturday, wdLocaleDefault);
  TTyCalView  = (cvmDays, cvmMonths, cvmYears, cvmDecades);
  TTyDateGrid = array[0..41] of TDateTime;   // 6 rows x 7 cols

  { Which pieces of calendar chrome are drawn. LCL spells this TDisplaySetting with the
    same four member names (C:/lazarus/lcl/calendar.pp:37-46), so a ported .lfm line
    `DisplaySettings = [dsShowHeadings, dsShowDayNames]` streams in unchanged.
    Ty-prefixed as the primary type name so a unit that also uses the LCL Calendar can
    name both; the unprefixed aliases below are what ported code says. }
  TTyCalDisplaySetting = (
    dsShowHeadings,      // the [<] Month YYYY [>] band
    dsShowDayNames,      // the Su/Mo/Tu... row
    dsNoMonthChange,     // clicking a spill-over day does NOT page to its month
    dsShowWeekNumbers);  // the ISO week column
  TTyCalDisplaySettings = set of TTyCalDisplaySetting;
  TDisplaySetting  = TTyCalDisplaySetting;
  TDisplaySettings = TTyCalDisplaySettings;

  { Which region of the calendar a point falls in. LCL's TCalendarPart
    (C:/lazarus/lcl/calendar.pp:49-57), member for member. }
  TTyCalendarPart = (
    cpNoWhere,      // outside everything interesting
    cpDate,         // a grid cell (a day, or a month/year/decade in a drill-down view)
    cpWeekNumber,   // the ISO week-number column
    cpTitle,        // the title band, but not on the text or a button
    cpTitleBtn,     // one of the two navigation arrows
    cpTitleMonth,   // the month name inside the title
    cpTitleYear);   // the year inside the title
  TCalendarPart = TTyCalendarPart;

  { The drill-down level, named the way LCL names it: after the PAGE the grid shows,
    not after the cell. LCL's TCalendarView (C:/lazarus/lcl/calendar.pp:62-67).
    Note the off-by-one-level trap this exists to remove: LCL's cvMonth ("a grid of the
    days in one month") is our cvmDays, NOT our cvmMonths. }
  TTyCalendarView = (cvMonth, cvYear, cvDecade, cvCentury);
  TCalendarView   = TTyCalendarView;

  { #457: what one item -- a day, or a month / year / decade in a drill-down view -- is, as an
    owner-draw handler is told it. VCL's TCalendarView hands its handlers the same facts as
    TViewInfoProperties (vpToday, vpSelected, vpFocused, vpHighlighted).
      cisSelected    the item is selected (every day of a selected range)
      cisInRange     a day strictly between the two ends of a selected range
      cisToday       today (or the month / year / decade holding it)
      cisOtherMonth  a day of the month before or after the panel's own
      cisMarked      a marked day (MarkedDates, OnGetMonthInfo)
      cisHot         under the mouse pointer
      cisDisabled    outside MinDate..MaxDate (or a year / decade outside the page)
      cisFocused     the keyboard's day, while the calendar has the focus }
  TTyCalendarItemState = (cisSelected, cisInRange, cisToday, cisOtherMonth, cisMarked,
    cisHot, cisDisabled, cisFocused);
  TTyCalendarItemStates = set of TTyCalendarItemState;

  { #457: the application paints one item -- the owner-draw shape every control here shares
    (TTyDrawItemEvent in tyControls.ComboBox says why the canvas is a parameter): Sender, the
    canvas, the item (its date: the day, or the first day of the month / year / decade), its
    rect in client px, and its state. It REPLACES the item's painting; a handler that wants the
    default and something more calls DefaultDrawDayItem (or the month / year / decade one). }
  TTyCalendarDrawItemEvent = procedure(Sender: TObject; ACanvas: TCanvas; ADate: TDateTime;
    ARect: TRect; AState: TTyCalendarItemStates) of object;
  { #457: the pre-paint hook. It runs after the item's background is painted and before its
    content (the number or name, today's ring, the mark); leave DefaultDraw True and the
    calendar paints the content over what the handler drew, set it False and the handler's
    drawing is all there is. }
  TTyCalendarCustomDrawItemEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    ADate: TDateTime; ARect: TRect; AState: TTyCalendarItemStates;
    var DefaultDraw: Boolean) of object;

  { #458: what a click or a key selects. VCL's TCalendarView spells the first three the same
    (TSelectionMode); smRange is TMonthCalendar's MultiSelect -- one run of days, Shift
    extending it.
      smNone      nothing: the days are shown, not picked
      smSingle    one day, Date (the default, and what the calendar always did)
      smMultiple  any set of days: a click turns a day on or off
      smRange     one run of days, DateFrom..DateTo }
  TTyCalendarSelectionMode = (smNone, smSingle, smMultiple, smRange);

  { #459: the days of one month, 1..31. }
  TTyCalendarDay  = 1..31;
  TTyCalendarDays = set of TTyCalendarDay;
  { #459: the calendar asks for the marked days of each month it shows -- VCL's
    TMonthCalendar.OnGetMonthBoldInfo, with a set for the bit mask. AMarkedDays arrives empty. }
  TTyCalendarGetMonthInfoEvent = procedure(Sender: TObject; AYear, AMonth: Word;
    var AMarkedDays: TTyCalendarDays) of object;

  { #459: one marked date. Annual marks the same month and day in every year -- a holiday. }
  TTyCalendarMark = class(TCollectionItem)
  private
    FDate: TDateTime;
    FAnnual: Boolean;
    procedure SetDate(AValue: TDateTime);
    procedure SetAnnual(AValue: Boolean);
  protected
    function GetDisplayName: string; override;
  public
    procedure Assign(Source: TPersistent); override;
    { True when this mark falls on ADate. }
    function Matches(ADate: TDateTime): Boolean;
  published
    property Date: TDateTime read FDate write SetDate;
    property Annual: Boolean read FAnnual write SetAnnual default False;
  end;

  { #459: the marked dates, editable in the Object Inspector. A change repaints the owner. }
  TTyCalendarMarks = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): TTyCalendarMark;
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    function Add: TTyCalendarMark;
    { Adds a mark on ADate and returns it. }
    function AddDate(ADate: TDateTime; AAnnual: Boolean = False): TTyCalendarMark;
    { True when some mark falls on ADate. }
    function IsMarked(ADate: TDateTime): Boolean;
    property Items[AIndex: Integer]: TTyCalendarMark read GetItem; default;
  end;

  { Where a point falls, and on what: HitTest's answer with the item behind it. Panel is the
    month panel of the days view (-1 elsewhere), Cell the grid cell in it (or in the drill-down
    view's 4x3 grid; -1 off the grid), Date the day under a cpDate in the days view. ToNext
    tells which arrow a cpTitleBtn is. }
  TTyCalendarHitInfo = record
    Part: TTyCalendarPart;
    Panel: Integer;
    Cell: Integer;
    Date: TDateTime;
    ToNext: Boolean;
  end;

const
  { LCL's DefaultDisplaySettings (C:/lazarus/lcl/calendar.pp:46) verbatim. }
  TyDefaultDisplaySettings = [dsShowHeadings, dsShowDayNames];
  DefaultDisplaySettings   = TyDefaultDisplaySettings;

  { LCL's TCalDayOfWeek member names, so `Cal.FirstDayOfWeek := dowMonday` from a ported
    unit compiles here. They are our own enum's members under LCL's spelling -- not a
    second type -- so there is nothing to keep in sync. }
  dowMonday    = wdMonday;
  dowTuesday   = wdTuesday;
  dowWednesday = wdWednesday;
  dowThursday  = wdThursday;
  dowFriday    = wdFriday;
  dowSaturday  = wdSaturday;
  dowSunday    = wdSunday;
  dowDefault   = wdLocaleDefault;

var
  { The weekday the OS says a week starts on, read once at unit start. A variable and
    not a function so a test can pin it (the answer differs per machine, and a grid
    geometry assertion that moves with the developer's Control Panel is worthless). }
  TyLocaleFirstDayOfWeek: TTyWeekDay = wdSunday;

{ Resolves wdLocaleDefault to the OS's answer; every other value passes through.
  Everything that indexes by weekday must go through this -- wdLocaleDefault has
  ordinal 7 and is not a column. }
function TyResolveFirstDayOfWeek(AValue: TTyWeekDay): TTyWeekDay;


type
  { Array of 7 day-of-week indices (0=Sunday .. 6=Saturday) in display order
    starting at AFirst. }
  TTyWeekdayOrderArray = array[0..6] of Integer;

{ Returns the 7 day-of-week indices in display order starting at AFirst.
  Result[i] = (Ord(AFirst) + i) mod 7. }
function TyWeekdayOrder(AFirst: TTyWeekDay): TTyWeekdayOrderArray;

{ Builds a 42-cell (6x7) month grid for AYear/AMonth, column 0 = AFirst weekday.
  Cells before the 1st and after the last day are filled with dates from the
  adjacent months so the grid is always exactly 42 consecutive days. }
function TyCalendarMonthGrid(AYear, AMonth: Word;
  AFirst: TTyWeekDay): TTyDateGrid;

{ Returns True when DateOf(ADate) is within [AMin, AMax].
  AMin=0 means no lower bound; AMax=0 means no upper bound. }
function TyCalendarInRange(ADate, AMin, AMax: TDateTime): Boolean;

const
  { The classic calendar box. A FLOOR and a reference, not the answer: TTyCalendar.PreferredSize
    recomposes the height from the density tokens, so classic lands back on exactly these. }
  TyCalendarClassicW = 240;
  TyCalendarClassicH = 220;

{ The box a calendar wants under a given controller, in LOGICAL px.

  Classic answers TyCalendarClassicH verbatim -- byte-identical to what the control has always
  used, remainder and all. Modern composes the same three bands the layout divides the box into
  (header ~ --control-height, weekday row ~ --item-height, six day rows ~ --row-height), so the
  grid grows with the font instead of squeezing six 14px rows into a classic-sized box.

  Exported because it has TWO callers -- the control's own constructor and any dropdown host
  that has to size a popup around one -- and a second copy is how they drift apart. }
function TyCalendarSizeFor(AController: TTyCustomStyleController): TSize;

{ Clamps ADate into [AMin, AMax].
  AMin=0 / AMax=0 mean unbounded on that side. }
function TyCalendarClampDate(ADate, AMin, AMax: TDateTime): TDateTime;

{ Returns the start year of the decade containing AYear. }
function TyDecadeStart(AYear: Integer): Integer;

{ Returns the ISO 8601 week number of ADate. }
function TyISOWeekNumber(ADate: TDateTime): Integer;

{ Pure hit-test helper: returns the 0-based cell index at (X,Y) within AGridRect,
  or -1 outside. ACols=7, ARows=6 for a standard month grid. }
function TyCalendarHitCell(const AGridRect: TRect; ACols, ARows, X, Y: Integer): Integer;

{ Zoom-out: Days→Months→Years→Decades (capped at Decades). }
function TyCalendarZoomOut(AView: TTyCalView): TTyCalView;

{ Zoom-in: Decades→Years→Months→Days (capped at Days). }
function TyCalendarZoomIn(AView: TTyCalView): TTyCalView;

const
  { #459: NumberOfWeeksInView's range -- VCL's TItemsInRow (Vcl.WinXCalendars). }
  TyCalendarMinWeeks = 2;
  TyCalendarMaxWeeks = 8;
  { #459: at most this many month panels across, and down. }
  TyCalendarMaxMonthPanels = 12;
  { #459: the gap between two month panels when the theme names no --calendar-month-gap. }
  TyCalendarMonthGapDefault = 12;
  { #459: a mark's dot when the theme names no --calendar-mark-size. }
  TyCalendarMarkSizeDefault = 4;

{ #459: the first day a month panel shows. It is the start of the week holding the 1st of
  AYear/AMonth -- the top-left cell of TyCalendarMonthGrid -- unless AWeeks rows cannot reach
  AFocus: a day of that month further down moves the start whole weeks, just far enough that
  AFocus sits in the last row. So a four-week view follows the keyboard to the 31st instead of
  losing it below the grid. }
function TyCalendarGridStart(AYear, AMonth: Word; AFirst: TTyWeekDay; AWeeks: Integer;
  AFocus: TDateTime): TDateTime;

{ #459: TyCalendarSizeFor for AWeeks rows of days and AColumns x ARows month panels, the
  panels --calendar-month-gap apart; logical px. AWeeks = 6 and one panel is TyCalendarSizeFor
  exactly. }
function TyCalendarSizeForLayout(AController: TTyCustomStyleController;
  AWeeks, AColumns, ARows: Integer): TSize;

{ #459: month panel AIndex (row by row) of AColumns x ARows inside AClient, AGap px apart. The
  last column and row take the pixels the division leaves over, so the panels fill the client. }
function TyCalendarPanelRect(const AClient: TRect; AColumns, ARows, AGap, AIndex: Integer): TRect;

type
  { #458: a list of days. }
  TTyCalendarDateArray = array of TDateTime;

  { #459: what OnGetMonthInfo said about one month. }
  TTyCalendarMonthInfo = record
    Year, Month: Word;
    Days: TTyCalendarDays;
  end;

  { #457: one owner-drawn item of the paint in progress, run on the canvas after EndPaint. R is
    painter-local. Owner: OnDraw*Item (replace); False: OnCustomDraw*Item (pre-paint). }
  TTyCalendarPendingItem = record
    R: TRect;
    Date: TDateTime;
    State: TTyCalendarItemStates;
    View: TTyCalView;
    Owner: Boolean;
    Text: string;
  end;

  TTyCustomCalendar = class(TTyCustomControl)
  private
    FDate: TDateTime;
    FMinDate: TDateTime;
    FMaxDate: TDateTime;
    FFirstDayOfWeek: TTyWeekDay;
    FDisplaySettings: TTyCalDisplaySettings;
    FShowToday: Boolean;
    FReadOnly: Boolean;
    FViewYear: Word;
    FViewMonth: Word;
    FViewMode: TTyCalView;           // transient UI state, not published
    FOnChange: TNotifyEvent;
    FOnAccept: TNotifyEvent;
    FOnViewChange: TNotifyEvent;
    FOnDayChanged: TNotifyEvent;
    FOnMonthChanged: TNotifyEvent;
    FOnYearChanged: TNotifyEvent;
    { #459: rows of days per month panel, and the panels across and down. }
    FWeeksInView: Integer;
    FMonthColumns: Integer;
    FMonthRows: Integer;
    { #457: the item under the pointer -- (panel, cell) in the days view, (-1, cell) in a
      drill-down view; Cell -1 = none. }
    FHotPanel: Integer;
    FHotCell: Integer;
    { #457: the PPI of the paint in progress (0 outside one), so DefaultDraw*Item called from a
      handler paints at the scale the calendar is painting at. }
    FRenderPPI: Integer;
    { #457: the owner-draw items of the paint in progress, run on the canvas after EndPaint. }
    FPending: array of TTyCalendarPendingItem;
    FPendingCount: Integer;
    FOnDrawDayItem: TTyCalendarDrawItemEvent;
    FOnDrawMonthItem: TTyCalendarDrawItemEvent;
    FOnDrawYearItem: TTyCalendarDrawItemEvent;
    FOnDrawDecadeItem: TTyCalendarDrawItemEvent;
    FOnCustomDrawDayItem: TTyCalendarCustomDrawItemEvent;
    FOnCustomDrawMonthItem: TTyCalendarCustomDrawItemEvent;
    FOnCustomDrawYearItem: TTyCalendarCustomDrawItemEvent;
    FOnCustomDrawDecadeItem: TTyCalendarCustomDrawItemEvent;
    { #458: the selection. smRange runs from FRangeAnchor (the end that stays) to FDate (the
      end the keys and Shift+click move); smMultiple keeps its days in FSelected, ascending,
      FDate being the keyboard's day. }
    FSelectionMode: TTyCalendarSelectionMode;
    FMaxSelectRange: Integer;
    FRangeAnchor: TDateTime;
    FSelected: array of TDateTime;
    FDragSelecting: Boolean;
    { A drag extends the run onto a spill-over day without paging the view: the grid must not
      move under the pointer. ShowDateInView leaves the view alone while this is set. }
    FNoViewMove: Boolean;
    FOnSelectionChange: TNotifyEvent;
    { #459: marked days -- the collection, the event, and what the event said per month for
      the months on screen (asked again when the months on screen change). }
    FMarks: TTyCalendarMarks;
    FOnGetMonthInfo: TTyCalendarGetMonthInfoEvent;
    FMonthInfo: array of TTyCalendarMonthInfo;
    FMonthInfoKey: Integer;
    procedure SetMarks(AValue: TTyCalendarMarks);
    function  IsMarksStored: Boolean;
    procedure SetOnGetMonthInfo(AValue: TTyCalendarGetMonthInfoEvent);
    { The days of AYear/AMonth OnGetMonthInfo marks, asked once per month on screen. }
    function  MonthMarks(AYear, AMonth: Word): TTyCalendarDays;
    { Forgets the event's answers when the months on screen are no longer the ones it gave
      them for. }
    procedure CheckMonthInfoKey;
    procedure SetSelectionMode(AValue: TTyCalendarSelectionMode);
    procedure SetMaxSelectRange(AValue: Integer);
    function  GetDateFrom: TDateTime;
    function  GetDateTo: TDateTime;
    function  GetSelectionCount: Integer;
    function  GetSelectedDate(AIndex: Integer): TDateTime;
    { The selection reduced to one day, ADate -- what Date := and a plain click leave. }
    procedure CollapseSelection(ADate: TDateTime);
    { After MinDate / MaxDate moved: the range's ends inside them, the days outside dropped. }
    procedure ApplyBoundsToSelection;
    { AEnd moved no further from AAnchor than MaxSelectRange allows, inside MinDate..MaxDate. }
    function  LimitRange(AAnchor, AEnd: TDateTime): TDateTime;
    function  IndexOfSelected(ADate: TDateTime): Integer;
    procedure MultiAdd(ADate: TDateTime);
    procedure MultiAddRange(AFrom, ATo: TDateTime);
    procedure MultiToggle(ADate: TDateTime);
    { What the selection is, compact enough to compare before and after a gesture. }
    function  SelectionSnapshot: TTyCalendarDateArray;
    { Fires OnSelectionChange when the selection is no longer ABefore. }
    procedure SelectionChangedSince(const ABefore: TTyCalendarDateArray);
    { A day picked with the mouse / a key moving to ADate, done the SelectionMode's way. }
    procedure DayPicked(ADate: TDateTime; AShift: TShiftState);
    procedure KeyMoveTo(ADate: TDateTime; AShift: TShiftState);
    procedure SetWeeksInView(AValue: Integer);
    procedure SetMonthColumns(AValue: Integer);
    procedure SetMonthRows(AValue: Integer);
    { Something that changes the box the calendar wants: re-measure, then repaint. }
    procedure LayoutChanged;
    { #459: the month panels: how many, where, and what each shows. }
    function  PanelCount: Integer;
    { The narrowest a day column may be at APPI, device px: the widest weekday name the
      weekday row draws, and a gap each side. 0 when the row is hidden. }
    function  WeekdayColumnFloor(APPI: Integer): Integer;
    function  PanelGap(APPI: Integer): Integer;
    function  PanelRect(const AClient: TRect; APPI, AIndex: Integer): TRect;
    procedure PanelMonth(AIndex: Integer; out AYear, AMonth: Word);
    function  PanelStart(AIndex: Integer): TDateTime;
    { False for a spill-over day a panel leaves blank: with several months shown, only the
      first panel shows the days before its month and only the last the days after it, so no
      day is on screen twice. }
    function  PanelShows(AIndex: Integer; ADate: TDateTime): Boolean;
    { Re-anchors the view so ADate's month is on screen; leaves it alone when it already is. }
    procedure ShowDateInView(ADate: TDateTime);
    { #457: the state of a day / of a drill-down item, as painted and as told to a handler. }
    function  DayState(ADate: TDateTime; APanel, ACell: Integer): TTyCalendarItemStates;
    function  DrillState(ACell, AValue: Integer; ASpill: Boolean): TTyCalendarItemStates;
    { #457: the painted look of one item. ABack paints its background, AContent what sits on
      it. Every painter of an item goes through these -- the calendar's own paint, the content
      pass after a custom-draw handler, and DefaultDraw*Item. S is the calendar's style. }
    procedure PaintDayItem(P: TTyPainter; const S: TTyStyleSet; const R: TRect;
      ADate: TDateTime; AState: TTyCalendarItemStates; ABack, AContent: Boolean);
    procedure PaintDrillItem(P: TTyPainter; const S: TTyStyleSet; const R: TRect;
      const AText: string; AState: TTyCalendarItemStates; ABack, AContent: Boolean);
    { #457: a drill-down view's cell AIndex: its date, text, value (the month 1..12, the year,
      the decade's first year) and whether it spills outside the page. False for a cell whose
      year lies outside 1..9999: it is shown, but no handler hears of it. }
    function  DrillItem(AIndex: Integer; out ADate: TDateTime; out AText: string;
      out AValue: Integer; out ASpill: Boolean): Boolean;
    { The text a drill-down item of view AView shows for ADate. }
    function  DrillText(AView: TTyCalView; ADate: TDateTime): string;
    { HitInfo; AMeasure False skips measuring the title (a pointer move needs no month/year
      split, and the measure builds a bitmap). }
    function  DoHitInfo(APoint: TPoint; AMeasure: Boolean): TTyCalendarHitInfo;
    { The month Home / End walk: the keyboard day's, when it is on screen in its own month's
      panel, else the first panel's. }
    procedure KeyMonth(out AYear, AMonth: Word);
    { #457: queue one item for the canvas pass after EndPaint. }
    procedure AddPending(const R: TRect; ADate: TDateTime; AState: TTyCalendarItemStates;
      AView: TTyCalView; AOwner: Boolean; const AText: string);
    { #457: run the queued handlers on ACanvas (ARect = the painted rect), and paint the content
      of the custom-drawn items that kept DefaultDraw. }
    procedure RunOwnerDraw(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function  DrawEventFor(AView: TTyCalView): TTyCalendarDrawItemEvent;
    function  CustomDrawEventFor(AView: TTyCalView): TTyCalendarCustomDrawItemEvent;
    { #457: paint item ADate of view AView with its default look into ARect of ACanvas. }
    procedure DefaultDrawItem(ACanvas: TCanvas; AView: TTyCalView; ADate: TDateTime;
      const ARect: TRect; AState: TTyCalendarItemStates);
    procedure SetHot(APanel, ACell: Integer);
    procedure SetDate(AValue: TDateTime);
    { The only writer of FDate outside the user-gesture path. Takes the date AS GIVEN
      (no range check, no clamp) and re-anchors the view on it. Split out of SetDate so
      the three callers that must NOT raise -- streaming, SetDateClamped, and a
      MinDate/MaxDate move -- can store a value without going back through the guard
      that would reject the very thing they just computed. }
    procedure StoreDate(AValue: TDateTime);
    procedure SetMinDate(AValue: TDateTime);
    procedure SetMaxDate(AValue: TDateTime);
    procedure SetFirstDayOfWeek(AValue: TTyWeekDay);
    function  GetWeekNumbers: Boolean;
    procedure SetWeekNumbers(AValue: Boolean);
    procedure SetDisplaySettings(AValue: TTyCalDisplaySettings);
    procedure SetShowToday(AValue: Boolean);
    procedure SetReadOnly(AValue: Boolean);
    { Moves the view to a different month, clamping to valid year/month range.
      Fires OnMonthChanged / OnYearChanged for whichever component moved. }
    procedure SetViewMonth(AYear: Integer; AMonth: Integer);
    { Selects a cell date (used by keyboard AND the mouse), fires the per-component
      events then OnChange, in LCL's order (calendar.pp LMChanged :443-453). }
    procedure SelectDate(ANewDate: TDateTime);
    { Changes ViewMode and fires OnViewChange. }
    procedure ChangeViewMode(ANewMode: TTyCalView);
    { Computes ONE month panel's layout for its size + APPI, panel-local (0,0 = the panel's
      top-left).
      HeaderH   = arrow+title band height (device px)
      WeekdayH  = weekday-names row height (device px)
      WkNumW    = week-number column width (device px; 0 if WeekNumbers=False)
      ColW      = cell width (device px)
      RowH      = cell row height (device px)
      GridRect  = the NumberOfWeeksInView x 7 grid area }
    procedure CalcLayout(const ARect: TRect; APPI: Integer;
      out HeaderH, WeekdayH, WkNumW, ColW, RowH: Integer; out GridRect: TRect);
    { Computes a 4x3 grid rect for drill-down views (Months/Years/Decades).
      Returns the grid rect that occupies the area below the header. }
    procedure CalcLayout4x3(const ARect: TRect; APPI: Integer;
      out HeaderH, ColW, RowH: Integer; out GridRect: TRect);
    { Render one month panel of the days view (APanelRect in painter coords). }
    procedure RenderPanel(P: TTyPainter; AIndex: Integer; const APanelRect: TRect;
      APPI: Integer; const S: TTyStyleSet);
    { Render the Months / Years / Decades view: the header, then the 4x3 items. }
    procedure RenderDrillView(P: TTyPainter; const ARect: TRect; APPI: Integer;
      const S: TTyStyleSet; HeaderH, ColW, RowH: Integer; const GridRect: TRect);
    { The title a panel / the drill-down view shows -- what RenderTo draws and HitTest
      measures, from one place. }
    function  PanelTitle(AIndex: Integer): string;
    function  DrillTitle: string;
  protected
    { #114: what AutoSize asks for -- see the body. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    function GetStyleTypeKey: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    { #457: tracks the item under the pointer -- the hot state, and the theme's :hover look. }
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    { #458: ends a range drag. }
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure CaptureChanged; override;
    procedure MouseLeave; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { #459: True when ADate is marked -- by MarkedDates or by OnGetMonthInfo. }
    function IsDateMarked(ADate: TDateTime): Boolean;
    { #459: ask OnGetMonthInfo again for the months on screen -- after the data behind it
      changed. (It is asked anew by itself whenever other months come on screen.) }
    procedure RefreshMonthInfo;
    { #457: paint a day / month / year / decade item with the calendar's own look into ARect
      of ACanvas -- for an OnDraw*Item handler that wants the default and something on top.
      AState is what the handler was given (or any other state, to draw that look). }
    procedure DefaultDrawDayItem(ACanvas: TCanvas; ADate: TDateTime; const ARect: TRect;
      AState: TTyCalendarItemStates);
    procedure DefaultDrawMonthItem(ACanvas: TCanvas; ADate: TDateTime; const ARect: TRect;
      AState: TTyCalendarItemStates);
    procedure DefaultDrawYearItem(ACanvas: TCanvas; ADate: TDateTime; const ARect: TRect;
      AState: TTyCalendarItemStates);
    procedure DefaultDrawDecadeItem(ACanvas: TCanvas; ADate: TDateTime; const ARect: TRect;
      AState: TTyCalendarItemStates);
    { HitTest's answer with the item behind it: which panel, cell and day a client point is
      on. }
    function HitInfo(APoint: TPoint): TTyCalendarHitInfo;
    { #459: the day at client point APoint in the days view; False off the days, on a blank
      cell, or in a drill-down view. }
    function DateAt(APoint: TPoint; out ADate: TDateTime): Boolean;
    { #459: the client rect of day ADate's cell in the days view; empty when it is not on
      screen. With several months shown a day is in one panel only. }
    function DayItemRect(ADate: TDateTime): TRect;
    { #458: True when ADate is selected (never in smNone). }
    function IsDateSelected(ADate: TDateTime): Boolean;
    { #458: select AFrom..ATo, inside MinDate..MaxDate: smRange takes it as its run (AFrom the
      end that stays, MaxSelectRange applies), smMultiple as its set, smSingle takes AFrom.
      Like Date :=, from code: no event fires. }
    procedure SelectRange(AFrom, ATo: TDateTime);
    { #458: VCL TCalendarView's names. smMultiple adds / removes one day; smSingle takes the day;
      smRange widens its run to it. Days outside MinDate..MaxDate are ignored. No event fires. }
    procedure AddToSelectedDates(ADate: TDateTime);
    function RemoveFromSelectedDates(ADate: TDateTime): Boolean;
    { #458: smMultiple: no day selected. smRange: the run is Date alone. }
    procedure ClearSelection;
    { #458: the first and last selected day: the run in smRange, the earliest and latest in
      smMultiple, Date otherwise. }
    property DateFrom: TDateTime read GetDateFrom;
    property DateTo: TDateTime read GetDateTo;
    { #458: how many days are selected, and each of them in order (VCL TCalendarView). }
    property SelectionCount: Integer read GetSelectionCount;
    property SelectedDates[AIndex: Integer]: TDateTime read GetSelectedDate;
    { "Get as close as you can" -- the pre-3.0 behaviour of Date :=, now under a name
      that says so. Moves the selection to the nearest day inside MinDate..MaxDate and
      never raises. Use this where an out-of-range value is EXPECTED and harmless (a
      spin control walking off the end, a value seeded from a wider source); use Date :=
      where it would be a bug. Having both is the point: the caller states which one it
      meant, and the reader can see it. }
    procedure SetDateClamped(AValue: TDateTime);
    { Which region of the calendar APoint (client coords) falls in. The private layout
      maths is the only thing that can answer this, so without a public entry point a
      host wanting a per-region context menu or tooltip had to guess. LCL's
      TCustomCalendar.HitTest (C:/lazarus/lcl/calendar.pp:121, :219-225). }
    function HitTest(APoint: TPoint): TTyCalendarPart;
    { The drill-down level under LCL's name and PAGE-granularity spelling
      (C:/lazarus/lcl/calendar.pp:122). ViewMode is the same state named after the
      cell; both exist so neither reading is a guess. }
    function GetCalendarView: TTyCalendarView;
    { The size THIS calendar wants at APPI -- composed from the SAME expressions the layout
      uses, DisplaySettings collapses included, so a calendar with no headings or no week
      numbers asks for exactly the box it will fill. Device px, like the other dropdown
      owners' size helpers. A dropdown host calls this instead of typing a box. }
    function PreferredSize(APPI: Integer): TSize;
    { Expose RenderTo publicly for tests and embedding. }
    procedure RenderToPublic(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { Current drill-down view (transient UI state, not published). }
    property ViewMode: TTyCalView read FViewMode;
    { Current view anchor month (1-12, transient UI state). }
    property ViewMonth: Word read FViewMonth;
    { Current view anchor year (transient UI state). }
    property ViewYear: Word read FViewYear;
  public
    property TabStop default True;
    { NOTE the type. LCL's TCustomCalendar.Date is a STRING (calendar.pp) and its
      TDateTime twin is called DateTime -- which is the one TCalendar publishes. So
      `Cal.Date := Now` compiles here and fails there, and `Cal.DateTime` compiles
      there and fails here: the same name means different types on the two controls,
      which is the worst shape a difference can take. DateTime below is the alias that
      lets code written against either one compile against this.
      RANGE: writing a day outside MinDate..MaxDate RAISES ETyInvalidDate. It used to
      clamp in silence, which meant `Cal.Date := FromTheDatabase` could store a day the
      caller never chose and nothing anywhere said so. SetDateClamped is the clamping
      entry point for callers that want it. }
    property Date: TDateTime read FDate write SetDate;
    { LCL's name for the TDateTime accessor. Same storage as Date -- an alias, so a
      form ported from Lazarus needs no edit and neither does one written here. Not
      streamed (no stored flag would make sense for two names on one field): Date is
      the persisted one. }
    property DateTime: TDateTime read FDate write SetDate stored False;
    property MinDate: TDateTime read FMinDate write SetMinDate;
    property MaxDate: TDateTime read FMaxDate write SetMaxDate;
    { DEFAULT CHANGED in 3.0: was wdSunday, is now "ask the OS". A Monday-first locale
      -- most of Europe and Asia -- used to get a US week layout out of the box and had
      no value to set that meant "follow the system", only a hardcoded wdMonday that
      then stayed wrong if the app was relocalised. LCL has had dowDefault as its
      default all along (calendar.pp:127). Pin wdSunday explicitly if you relied on it. }
    property FirstDayOfWeek: TTyWeekDay read FFirstDayOfWeek write SetFirstDayOfWeek default wdLocaleDefault;
    { The whole chrome switch, LCL-shaped (calendar.pp:125-126). }
    property DisplaySettings: TTyCalDisplaySettings read FDisplaySettings
      write SetDisplaySettings default [dsShowHeadings, dsShowDayNames];
    { The week-number column under its old Boolean name. It is now a view onto
      DisplaySettings' dsShowWeekNumbers rather than a second copy of the same fact --
      one storage, so the two can never disagree. Not streamed (DisplaySettings is the
      persisted form); an .lfm that still carries `WeekNumbers = True` loads unchanged. }
    property WeekNumbers: Boolean read GetWeekNumbers write SetWeekNumbers stored False;
    property ShowToday: Boolean read FShowToday write SetShowToday default True;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { The three per-component events LCL fires alongside OnChange (calendar.pp:131-133,
      fired from LMChanged :443-453). OnChange alone cannot answer "did the DAY move?"
      because we never passed the previous value, so every handler that cared had to
      keep its own shadow copy. Selection changes fire year, then month, then day, then
      OnChange -- LCL's order. Paging the header arrows fires the month/year pair too:
      that is the "load this month's appointments" hook, and it used to fire nothing. }
    property OnDayChanged: TNotifyEvent read FOnDayChanged write FOnDayChanged;
    property OnMonthChanged: TNotifyEvent read FOnMonthChanged write FOnMonthChanged;
    property OnYearChanged: TNotifyEvent read FOnYearChanged write FOnYearChanged;
    { Fires when the user definitively accepts the current date (Enter/Space key
      or a day-cell mouse click). A hosting popup should close on this event, not
      on OnChange, so arrow-navigation inside the dropdown does not close it. }
    property OnAccept: TNotifyEvent read FOnAccept write FOnAccept;
    { Fires when ViewMode changes (zoom in/out). }
    property OnViewChange: TNotifyEvent read FOnViewChange write FOnViewChange;
    { #459: rows of days in a month panel, 2..8 (VCL's TCalendarView.NumberOfWeeksInView).
      Six holds any month; fewer show the weeks from the one holding the 1st, and follow the
      keyboard further down; more go on into the next month. }
    property NumberOfWeeksInView: Integer read FWeeksInView write SetWeeksInView default 6;
    { #459: month panels side by side, and one above the other, 1..12 each. Each has its own
      title; the arrows sit on the first panel (back) and the last of the top row (on), and
      turn the whole block (Windows' month calendar, VCL TMonthCalendar). ViewMonth / ViewYear
      is the first panel's month. }
    property MonthColumns: Integer read FMonthColumns write SetMonthColumns default 1;
    property MonthRows: Integer read FMonthRows write SetMonthRows default 1;
    { #457: owner draw -- see TTyCalendarDrawItemEvent. Day items in the days view, month
      items in the months view, year and decade items in the years and decades views. }
    property OnDrawDayItem: TTyCalendarDrawItemEvent read FOnDrawDayItem write FOnDrawDayItem;
    property OnDrawMonthItem: TTyCalendarDrawItemEvent read FOnDrawMonthItem write FOnDrawMonthItem;
    property OnDrawYearItem: TTyCalendarDrawItemEvent read FOnDrawYearItem write FOnDrawYearItem;
    property OnDrawDecadeItem: TTyCalendarDrawItemEvent read FOnDrawDecadeItem write FOnDrawDecadeItem;
    { #457: custom draw -- see TTyCalendarCustomDrawItemEvent. An item with both handlers is
      owner-drawn: OnDraw*Item wins. }
    property OnCustomDrawDayItem: TTyCalendarCustomDrawItemEvent read FOnCustomDrawDayItem
      write FOnCustomDrawDayItem;
    property OnCustomDrawMonthItem: TTyCalendarCustomDrawItemEvent read FOnCustomDrawMonthItem
      write FOnCustomDrawMonthItem;
    property OnCustomDrawYearItem: TTyCalendarCustomDrawItemEvent read FOnCustomDrawYearItem
      write FOnCustomDrawYearItem;
    property OnCustomDrawDecadeItem: TTyCalendarCustomDrawItemEvent read FOnCustomDrawDecadeItem
      write FOnCustomDrawDecadeItem;
    { #458: what a click or a key selects -- see TTyCalendarSelectionMode. smRange: a click
      starts a run, Shift+click, a drag or Shift+arrow moves its far end. smMultiple: a click
      or Space turns a day on or off, Shift+click adds the days from the last one clicked,
      the arrows move the keyboard's day. Date is always the keyboard's day. }
    property SelectionMode: TTyCalendarSelectionMode read FSelectionMode write SetSelectionMode
      default smSingle;
    { #458: the most days a run may hold in smRange (TMonthCalendar's MaxSelectRange); 0, the
      default, is no limit. }
    property MaxSelectRange: Integer read FMaxSelectRange write SetMaxSelectRange default 0;
    { #458: the user changed which days are selected -- in any mode, after OnChange. Not fired
      for changes made from code. }
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    { #459: dates shown with the marked look -- holidays, deadlines. The look is the theme's
      (the TyCalendarMark part: its background is the dot under the day, its font-weight and
      color the day's number), so every skin draws it its own way. Edited in the Object
      Inspector; an Annual mark falls on its month and day every year. }
    property MarkedDates: TTyCalendarMarks read FMarks write SetMarks stored IsMarksStored;
    { #459: the calendar asks for the marked days of each month it shows (VCL TMonthCalendar's
      OnGetMonthBoldInfo). Asked once per month while those months stay on screen; call
      RefreshMonthInfo when the answers change. }
    property OnGetMonthInfo: TTyCalendarGetMonthInfoEvent read FOnGetMonthInfo
      write SetOnGetMonthInfo;
  end;

  { TTyCalendar publishes TTyCustomCalendar's properties; everything lives in TTyCustomCalendar. }
  TTyCalendar = class(TTyCustomCalendar)
  published
    { The universal properties the base classes stopped publishing in 4.0 (LCL visibility);
      RTTI order is the 3.0 order. }
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property AutoSize;
    property BorderWidth;
    property ChildSizing;
    property DragMode;
    property DragKind;
    property DragCursor;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnShowHint;
    property PopupMenu;
    property Constraints;
    property BorderSpacing;
    property ParentShowHint;
    property Action;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property OnEditingDone;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Date;
    property DateTime;
    property MinDate;
    property MaxDate;
    property FirstDayOfWeek;
    property DisplaySettings;
    property WeekNumbers;
    property ShowToday;
    property ReadOnly;
    property OnChange;
    property OnDayChanged;
    property OnMonthChanged;
    property OnYearChanged;
    property OnAccept;
    property OnViewChange;
    property Align;
    property Anchors;
    property NumberOfWeeksInView;
    property MonthColumns;
    property MonthRows;
    property OnDrawDayItem;
    property OnDrawMonthItem;
    property OnDrawYearItem;
    property OnDrawDecadeItem;
    property OnCustomDrawDayItem;
    property OnCustomDrawMonthItem;
    property OnCustomDrawYearItem;
    property OnCustomDrawDecadeItem;
    property SelectionMode;
    property MaxSelectRange;
    property OnSelectionChange;
    property MarkedDates;
    property OnGetMonthInfo;
  end;

implementation

uses
  { Only for the name resourcestrings + the load sentinel; kept out of the
    interface uses so the dependency stays one-way and invisible to hosts. }
  tyControls.StrConsts,
  { IntersectClipRect for the owner-draw pass -- LCL's, after Windows, so it is the one
    every widgetset has. }
  LCLIntf;

{ TTyCalendarMark / TTyCalendarMarks (#459) }

procedure TTyCalendarMark.SetDate(AValue: TDateTime);
begin
  AValue := DateOf(AValue);
  if FDate = AValue then Exit;
  FDate := AValue;
  Changed(False);
end;

procedure TTyCalendarMark.SetAnnual(AValue: Boolean);
begin
  if FAnnual = AValue then Exit;
  FAnnual := AValue;
  Changed(False);
end;

function TTyCalendarMark.GetDisplayName: string;
begin
  Result := DateToStr(FDate);
  if FAnnual then Result := Format(rsTyCalendarMarkAnnual, [Result]);
end;

procedure TTyCalendarMark.Assign(Source: TPersistent);
begin
  if Source is TTyCalendarMark then
  begin
    FDate := TTyCalendarMark(Source).FDate;
    FAnnual := TTyCalendarMark(Source).FAnnual;
    Changed(False);
  end
  else
    inherited Assign(Source);
end;

function TTyCalendarMark.Matches(ADate: TDateTime): Boolean;
var
  y1, m1, d1, y2, m2, d2: Word;
begin
  if not FAnnual then Exit(DateOf(ADate) = FDate);
  DecodeDate(FDate, y1, m1, d1);
  DecodeDate(ADate, y2, m2, d2);
  Result := (m1 = m2) and (d1 = d2);
end;

constructor TTyCalendarMarks.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TTyCalendarMark);
end;

function TTyCalendarMarks.GetItem(AIndex: Integer): TTyCalendarMark;
begin
  Result := TTyCalendarMark(inherited Items[AIndex]);
end;

procedure TTyCalendarMarks.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TTyCustomCalendar then
    TTyCustomCalendar(Owner).Invalidate;
end;

function TTyCalendarMarks.Add: TTyCalendarMark;
begin
  Result := TTyCalendarMark(inherited Add);
end;

function TTyCalendarMarks.AddDate(ADate: TDateTime; AAnnual: Boolean): TTyCalendarMark;
begin
  BeginUpdate;
  try
    Result := Add;
    Result.Date := ADate;
    Result.Annual := AAnnual;
  finally
    EndUpdate;
  end;
end;

function TTyCalendarMarks.IsMarked(ADate: TDateTime): Boolean;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if Items[i].Matches(ADate) then Exit(True);
  Result := False;
end;

{ TyDateTimeNamesTranslated }

{ TyResolveFirstDayOfWeek }

function TyResolveFirstDayOfWeek(AValue: TTyWeekDay): TTyWeekDay;
begin
  if AValue = wdLocaleDefault then
    Result := TyLocaleFirstDayOfWeek
  else
    Result := AValue;
end;

{ TyWeekdayOrder }

function TyWeekdayOrder(AFirst: TTyWeekDay): TTyWeekdayOrderArray;
var
  i: Integer;
  First: TTyWeekDay;
begin
  { Resolve here as well as at the call sites: this is a public helper, and a caller
    that passes wdLocaleDefault straight through would otherwise get Sunday's column
    order from Ord(7) mod 7 with nothing to say it had been ignored. }
  First := TyResolveFirstDayOfWeek(AFirst);
  for i := 0 to 6 do
    Result[i] := (Ord(First) + i) mod 7;
end;

{ TyCalendarMonthGrid }

function TyCalendarMonthGrid(AYear, AMonth: Word;
  AFirst: TTyWeekDay): TTyDateGrid;
var
  FirstOfMonth: TDateTime;
  DowFirst: Integer;
  LeadCells: Integer;
  StartDate: TDateTime;
  i: Integer;
begin
  AFirst := TyResolveFirstDayOfWeek(AFirst);
  FirstOfMonth := EncodeDate(AYear, AMonth, 1);
  // DayOfWeek: 1=Sun..7=Sat  ->  0=Sun..6=Sat
  DowFirst := DayOfWeek(FirstOfMonth) - 1;
  LeadCells := (DowFirst - Ord(AFirst) + 7) mod 7;
  StartDate := IncDay(FirstOfMonth, -LeadCells);
  for i := 0 to 41 do
    Result[i] := IncDay(StartDate, i);
end;

{ TyCalendarInRange }

function TyCalendarInRange(ADate, AMin, AMax: TDateTime): Boolean;
var
  D: TDateTime;
begin
  D := DateOf(ADate);
  Result :=
    ((AMin = 0) or (D >= DateOf(AMin))) and
    ((AMax = 0) or (D <= DateOf(AMax)));
end;

{ TyCalendarClampDate }

function TyCalendarClampDate(ADate, AMin, AMax: TDateTime): TDateTime;
begin
  Result := ADate;
  if (AMin <> 0) and (DateOf(Result) < DateOf(AMin)) then
    Result := AMin;
  if (AMax <> 0) and (DateOf(Result) > DateOf(AMax)) then
    Result := AMax;
end;

{ How a bound reads inside the ETyInvalidDate message. 0 is this unit's "unbounded"
  marker everywhere else, and printing it as a date would put "30-12-1899" in front of a
  developer who never set a MinDate and send them hunting for it. }
function TyCalendarBoundText(ABound: TDateTime): string;
begin
  if ABound = 0 then
    Result := '(no limit)'
  else
    Result := DateToStr(DateOf(ABound));
end;

{ TyDecadeStart }

function TyDecadeStart(AYear: Integer): Integer;
begin
  Result := (AYear div 10) * 10;
end;

{ TyISOWeekNumber }

function TyISOWeekNumber(ADate: TDateTime): Integer;
begin
  Result := WeekOfTheYear(ADate);
end;

{ TyCalendarZoomOut }

function TyCalendarZoomOut(AView: TTyCalView): TTyCalView;
begin
  case AView of
    cvmDays:    Result := cvmMonths;
    cvmMonths:  Result := cvmYears;
    cvmYears:   Result := cvmDecades;
    cvmDecades: Result := cvmDecades;   // already at the top — cap
  else
    Result := cvmDecades;
  end;
end;

{ TyCalendarZoomIn }

function TyCalendarZoomIn(AView: TTyCalView): TTyCalView;
begin
  case AView of
    cvmDecades: Result := cvmYears;
    cvmYears:   Result := cvmMonths;
    cvmMonths:  Result := cvmDays;
    cvmDays:    Result := cvmDays;      // already at the bottom — cap
  else
    Result := cvmDays;
  end;
end;

{ TyCalendarHitCell }

function TyCalendarHitCell(const AGridRect: TRect; ACols, ARows, X, Y: Integer): Integer;
var
  gw, gh, col, row: Integer;
begin
  Result := -1;
  if (ACols <= 0) or (ARows <= 0) then Exit;
  gw := AGridRect.Right  - AGridRect.Left;
  gh := AGridRect.Bottom - AGridRect.Top;
  if (gw <= 0) or (gh <= 0) then Exit;
  if (X < AGridRect.Left) or (X >= AGridRect.Right) or
     (Y < AGridRect.Top)  or (Y >= AGridRect.Bottom) then Exit;
  col := (X - AGridRect.Left) * ACols div gw;
  row := (Y - AGridRect.Top)  * ARows div gh;
  if (col < 0) or (col >= ACols) or (row < 0) or (row >= ARows) then Exit;
  Result := row * ACols + col;
end;

{ TyCalendarGridStart (#459) }

function TyCalendarGridStart(AYear, AMonth: Word; AFirst: TTyWeekDay; AWeeks: Integer;
  AFocus: TDateTime): TDateTime;
var
  firstOfMonth, lastOfMonth, lastShown, f: TDateTime;
  lead: Integer;
begin
  AFirst := TyResolveFirstDayOfWeek(AFirst);
  firstOfMonth := EncodeDate(AYear, AMonth, 1);
  // DayOfWeek: 1=Sun..7=Sat  ->  0=Sun..6=Sat; the same lead TyCalendarMonthGrid counts
  lead := (DayOfWeek(firstOfMonth) - 1 - Ord(AFirst) + 7) mod 7;
  Result := firstOfMonth - lead;
  if AWeeks < 1 then AWeeks := 1;
  lastOfMonth := EncodeDate(AYear, AMonth, DaysInAMonth(AYear, AMonth));
  lastShown := Result + 7 * AWeeks - 1;
  f := DateOf(AFocus);
  if (f >= firstOfMonth) and (f <= lastOfMonth) and (f > lastShown) then
    Result := Result + 7 * ((Trunc(f - lastShown) + 6) div 7);
end;

{ TyCalendarPanelRect (#459) }

function TyCalendarPanelRect(const AClient: TRect; AColumns, ARows, AGap, AIndex: Integer): TRect;
var
  pw, ph, c, r: Integer;
begin
  if AColumns < 1 then AColumns := 1;
  if ARows < 1 then ARows := 1;
  if AGap < 0 then AGap := 0;
  pw := (AClient.Right - AClient.Left - (AColumns - 1) * AGap) div AColumns;
  ph := (AClient.Bottom - AClient.Top - (ARows - 1) * AGap) div ARows;
  if pw < 1 then pw := 1;
  if ph < 1 then ph := 1;
  c := AIndex mod AColumns;
  r := AIndex div AColumns;
  Result.Left := AClient.Left + c * (pw + AGap);
  Result.Top  := AClient.Top + r * (ph + AGap);
  if c = AColumns - 1 then Result.Right := AClient.Right
  else Result.Right := Result.Left + pw;
  if r = ARows - 1 then Result.Bottom := AClient.Bottom
  else Result.Bottom := Result.Top + ph;
end;

{ TTyCustomCalendar }

constructor TTyCustomCalendar.Create(AOwner: TComponent);
var
  dy, dm, dd: Word;
  sz: TSize;
begin
  inherited Create(AOwner);
  FFitsToStyle := True;   // AutoSize follows the theme (#114)
  FDate         := DateOf(Now);
  FMinDate      := 0;
  FMaxDate      := 0;
  FFirstDayOfWeek := wdLocaleDefault;
  FDisplaySettings := TyDefaultDisplaySettings;
  FShowToday    := True;
  FReadOnly     := False;
  FViewMode     := cvmDays;
  FWeeksInView  := 6;
  FMonthColumns := 1;
  FMonthRows    := 1;
  FHotPanel     := -1;
  FHotCell      := -1;
  FSelectionMode := smSingle;
  CollapseSelection(FDate);
  FMarks        := TTyCalendarMarks.Create(Self);
  FMonthInfoKey := -1;
  TabStop       := True;
  { The default size and a dropdown host's popup size are the SAME question, so they go
    through the same function -- PreferredSize, which is TyCalendarSizeFor with day columns
    at least as wide as their weekday names. At 96 PPI: the logical size, as before. }
  sz := PreferredSize(96);
  Width  := sz.cx;
  Height := sz.cy;
  DecodeDate(FDate, dy, dm, dd);
  FViewYear  := dy;
  FViewMonth := dm;
end;

destructor TTyCustomCalendar.Destroy;
begin
  FreeAndNil(FMarks);
  inherited Destroy;
end;

{ ---- #459: marked dates ---- }

procedure TTyCustomCalendar.SetMarks(AValue: TTyCalendarMarks);
begin
  FMarks.Assign(AValue);
end;

function TTyCustomCalendar.IsMarksStored: Boolean;
begin
  { an empty collection writes nothing, so a form that never marks a date keeps its text }
  Result := FMarks.Count > 0;
end;

procedure TTyCustomCalendar.SetOnGetMonthInfo(AValue: TTyCalendarGetMonthInfoEvent);
begin
  FOnGetMonthInfo := AValue;
  RefreshMonthInfo;
end;

procedure TTyCustomCalendar.RefreshMonthInfo;
begin
  FMonthInfo := nil;
  Invalidate;
end;

procedure TTyCustomCalendar.CheckMonthInfoKey;
var
  key: Integer;
begin
  { at most 9999 * 12 + 12 months, 144 panels, 8 weeks: inside 32 bits }
  key := ((Integer(FViewYear) * 12 + Integer(FViewMonth)) * 200 + PanelCount) * 16 + FWeeksInView;
  if key = FMonthInfoKey then Exit;
  FMonthInfoKey := key;
  FMonthInfo := nil;
end;

function TTyCustomCalendar.MonthMarks(AYear, AMonth: Word): TTyCalendarDays;
var
  i, n: Integer;
begin
  Result := [];
  if not Assigned(FOnGetMonthInfo) then Exit;
  CheckMonthInfoKey;
  for i := 0 to High(FMonthInfo) do
    if (FMonthInfo[i].Year = AYear) and (FMonthInfo[i].Month = AMonth) then
      Exit(FMonthInfo[i].Days);
  FOnGetMonthInfo(Self, AYear, AMonth, Result);
  n := Length(FMonthInfo);
  SetLength(FMonthInfo, n + 1);
  FMonthInfo[n].Year := AYear;
  FMonthInfo[n].Month := AMonth;
  FMonthInfo[n].Days := Result;
end;

function TTyCustomCalendar.IsDateMarked(ADate: TDateTime): Boolean;
var
  y, m, d: Word;
begin
  if FMarks.IsMarked(ADate) then Exit(True);
  if not Assigned(FOnGetMonthInfo) then Exit(False);
  DecodeDate(ADate, y, m, d);
  Result := d in MonthMarks(y, m);
end;

procedure TTyCustomCalendar.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  sz: TSize;
begin
  { The month the theme lays out (TyCalendarSizeFor), which is also its default size -- for
    as many weeks and month panels as the calendar shows (#459), with day columns as wide as
    their weekday names. }
  sz := PreferredSize(Font.PixelsPerInch);
  PreferredWidth := sz.cx;
  PreferredHeight := sz.cy;
end;

function TTyCustomCalendar.GetStyleTypeKey: string;
begin
  Result := 'TyCalendar';
end;

procedure TTyCustomCalendar.StoreDate(AValue: TDateTime);
var
  d: TDateTime;
begin
  { A date written from code ends a drag in progress: the run it was extending is gone. }
  FDragSelecting := False;
  d := DateOf(AValue);
  if DateOf(FDate) = d then Exit;
  FDate := d;
  ShowDateInView(FDate);
  Invalidate;
end;

{ One panel: the view is the date's month, as it always was. Several: the view moves only when
  the date is off screen, and then just far enough -- so walking the keyboard from the first
  panel into the second does not throw the second month into the first panel's place. }
procedure TTyCustomCalendar.ShowDateInView(ADate: TDateTime);
var
  dy, dm, dd: Word;
  idx, first, n: Integer;
begin
  if FNoViewMove then Exit;
  DecodeDate(ADate, dy, dm, dd);
  idx   := Integer(dy) * 12 + Integer(dm) - 1;
  first := Integer(FViewYear) * 12 + Integer(FViewMonth) - 1;
  n     := PanelCount;
  if (n <= 1) or (idx < first) then
    first := idx
  else if idx > first + n - 1 then
    first := idx - n + 1
  else
    Exit;
  if first < 12 then first := 12;   // year 1
  FViewYear  := first div 12;
  FViewMonth := first mod 12 + 1;
end;

{ An out-of-range write used to be clamped in SILENCE: the caller read Date back and got
  a day it never asked for, so nothing distinguished "accepted" from "quietly corrected"
  -- the whole point of MinDate/MaxDate is to reject, and it was rejecting invisibly.
  LCL raises instead (CheckRange, C:/lazarus/lcl/calendar.pp:293-304, called from
  SetDateTime :329-332) and so do we now.

  Two paths deliberately do NOT raise, and both would be bugs if they did:

  * csLoading. A .lfm carrying a date outside its own MinDate/MaxDate must still open
    the form -- one drifted date is not worth failing an entire window over, and the
    exception would surface as an unhelpful EReadError far from the cause. The IDE
    happens to stream Date BEFORE the bounds (declaration order), so the date arrives
    while the calendar is still unbounded and the bounds re-clamp it afterwards; a
    hand-edited or reordered .lfm would take the other path, and this clamp is what
    keeps both of them loading.

  * MinDate/MaxDate moves. Tightening a bound past the standing date is the caller
    changing the RULES, not passing a bad value, so those setters call StoreDate with an
    already-clamped date and never re-enter this guard. LCL clamps there too
    (ApplyLimits, calendar.pp:353-361).

  User gestures are unaffected: SelectDate still refuses an out-of-range cell in silence,
  which is what a click on a disabled day should do. }
procedure TTyCustomCalendar.SetDate(AValue: TDateTime);
begin
  if csLoading in ComponentState then
  begin
    StoreDate(TyCalendarClampDate(AValue, FMinDate, FMaxDate));
    CollapseSelection(FDate);
    Exit;
  end;
  if not TyCalendarInRange(AValue, FMinDate, FMaxDate) then
    { Name the offending date AND both bounds, as LCL's rsInvalidDateRangeHint does --
      "invalid date" alone costs the developer the same round trip the silent clamp did.
      An unset bound prints as its own "no limit" marker rather than 30-Dec-1899. }
    raise ETyInvalidDate.CreateFmt('Invalid Date: %s. Must be between %s and %s',
      [DateToStr(DateOf(AValue)), TyCalendarBoundText(FMinDate),
       TyCalendarBoundText(FMaxDate)]);
  StoreDate(AValue);
  { #458: Date := selects that day and only that day, whatever was selected before. }
  CollapseSelection(FDate);
end;

procedure TTyCustomCalendar.SetDateClamped(AValue: TDateTime);
begin
  StoreDate(TyCalendarClampDate(AValue, FMinDate, FMaxDate));
  CollapseSelection(FDate);
end;

{ Moving a bound past the standing date is the caller changing the rules, not passing a
  bad value, so it CLAMPS -- LCL does the same in ApplyLimits (calendar.pp:353-361).
  Note the call goes to StoreDate, not SetDate: routing the re-clamp back through the
  property setter would raise ETyInvalidDate on the very date this line exists to fix,
  and MinDate/MaxDate would be unusable at run time. }
procedure TTyCustomCalendar.SetMinDate(AValue: TDateTime);
begin
  if FMinDate = AValue then Exit;
  FMinDate := AValue;
  { #180: a MinDate past MaxDate takes MaxDate with it -- the two crossed, every date was out of
    range and the calendar could not be used. }
  if (FMinDate <> 0) and (FMaxDate <> 0) and (DateOf(FMinDate) > DateOf(FMaxDate)) then
    FMaxDate := FMinDate;
  StoreDate(TyCalendarClampDate(FDate, FMinDate, FMaxDate));
  ApplyBoundsToSelection;
  Invalidate;       // always repaint: enabled/disabled cell appearance changed
end;

procedure TTyCustomCalendar.SetMaxDate(AValue: TDateTime);
begin
  if FMaxDate = AValue then Exit;
  FMaxDate := AValue;
  if (FMaxDate <> 0) and (FMinDate <> 0) and (DateOf(FMaxDate) < DateOf(FMinDate)) then
    FMinDate := FMaxDate;   { #180: and the other way round }
  StoreDate(TyCalendarClampDate(FDate, FMinDate, FMaxDate));
  ApplyBoundsToSelection;
  Invalidate;       // always repaint: enabled/disabled cell appearance changed
end;

procedure TTyCustomCalendar.SetFirstDayOfWeek(AValue: TTyWeekDay);
begin
  if FFirstDayOfWeek = AValue then Exit;
  FFirstDayOfWeek := AValue;
  Invalidate;
end;

function TTyCustomCalendar.GetWeekNumbers: Boolean;
begin
  Result := dsShowWeekNumbers in FDisplaySettings;
end;

procedure TTyCustomCalendar.SetWeekNumbers(AValue: Boolean);
begin
  if AValue then
    DisplaySettings := FDisplaySettings + [dsShowWeekNumbers]
  else
    DisplaySettings := FDisplaySettings - [dsShowWeekNumbers];
end;

procedure TTyCustomCalendar.SetDisplaySettings(AValue: TTyCalDisplaySettings);
begin
  if FDisplaySettings = AValue then Exit;
  FDisplaySettings := AValue;
  Invalidate;
end;

procedure TTyCustomCalendar.SetShowToday(AValue: Boolean);
begin
  if FShowToday = AValue then Exit;
  FShowToday := AValue;
  Invalidate;
end;

procedure TTyCustomCalendar.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue;
  Invalidate;
end;

{ Paging the view is the "the user is now looking at a different month" signal, and it
  used to raise nothing at all -- the header arrows only clamped and repainted, so the
  common "fetch this month's appointments" wiring had no hook. LCL fires the same pair
  from its LMMonthChanged/LMYearChanged handlers (calendar.pp:458-478). }
procedure TTyCustomCalendar.SetViewMonth(AYear: Integer; AMonth: Integer);
var
  oldY, oldM: Word;
begin
  while AMonth < 1  do begin Dec(AYear); Inc(AMonth, 12); end;
  while AMonth > 12 do begin Inc(AYear); Dec(AMonth, 12); end;
  if AYear < 1    then AYear := 1;
  if AYear > 9999 then AYear := 9999;
  oldY := FViewYear;
  oldM := FViewMonth;
  FViewYear  := AYear;
  FViewMonth := AMonth;
  Invalidate;
  if (Word(AYear) <> oldY) and Assigned(FOnYearChanged) then FOnYearChanged(Self);
  if (Word(AMonth) <> oldM) and Assigned(FOnMonthChanged) then FOnMonthChanged(Self);
end;

procedure TTyCustomCalendar.SelectDate(ANewDate: TDateTime);
var
  d: TDateTime;
  dy, dm, dd: Word;
  oy, om, od: Word;
  oldDate: TDateTime;
begin
  if FReadOnly then Exit;
  d := DateOf(ANewDate);
  if not TyCalendarInRange(d, FMinDate, FMaxDate) then Exit;
  oldDate := DateOf(FDate);
  if oldDate = d then Exit;
  DecodeDate(oldDate, oy, om, od);
  FDate := d;
  DecodeDate(FDate, dy, dm, dd);
  ShowDateInView(FDate);
  Invalidate;
  { LCL's order, from LMChanged (calendar.pp:443-453): year, month, day, then OnChange.
    A handler chain that reloads on OnMonthChanged and then reads Date in OnChange
    depends on it, so it is not an arbitrary sequence. }
  if (oy <> dy) and Assigned(FOnYearChanged)  then FOnYearChanged(Self);
  if (om <> dm) and Assigned(FOnMonthChanged) then FOnMonthChanged(Self);
  if (od <> dd) and Assigned(FOnDayChanged)   then FOnDayChanged(Self);
  if Assigned(FOnChange) then FOnChange(Self);
  { #458: in smSingle the day IS the selection; the other modes report their own. }
  if FSelectionMode = smSingle then
  begin
    CollapseSelection(FDate);
    if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
  end;
end;

{ ---- #458: selection modes ---- }

procedure TTyCustomCalendar.SetSelectionMode(AValue: TTyCalendarSelectionMode);
begin
  if FSelectionMode = AValue then Exit;
  FSelectionMode := AValue;
  CollapseSelection(FDate);
end;

procedure TTyCustomCalendar.SetMaxSelectRange(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  FMaxSelectRange := AValue;
end;

procedure TTyCustomCalendar.CollapseSelection(ADate: TDateTime);
begin
  FRangeAnchor := DateOf(ADate);
  SetLength(FSelected, 1);
  FSelected[0] := DateOf(ADate);
  Invalidate;
end;

procedure TTyCustomCalendar.ApplyBoundsToSelection;
var
  i, n: Integer;
begin
  FRangeAnchor := TyCalendarClampDate(FRangeAnchor, FMinDate, FMaxDate);
  n := 0;
  for i := 0 to High(FSelected) do
    if TyCalendarInRange(FSelected[i], FMinDate, FMaxDate) then
    begin
      FSelected[n] := FSelected[i];
      Inc(n);
    end;
  SetLength(FSelected, n);
end;

function TTyCustomCalendar.LimitRange(AAnchor, AEnd: TDateTime): TDateTime;
begin
  Result := DateOf(AEnd);
  AAnchor := DateOf(AAnchor);
  if FMaxSelectRange > 0 then
  begin
    if Result - AAnchor >= FMaxSelectRange then
      Result := AAnchor + FMaxSelectRange - 1
    else if AAnchor - Result >= FMaxSelectRange then
      Result := AAnchor - FMaxSelectRange + 1;
  end;
  Result := TyCalendarClampDate(Result, FMinDate, FMaxDate);
end;

function TTyCustomCalendar.IndexOfSelected(ADate: TDateTime): Integer;
var
  lo, hi, mid: Integer;
  d: TDateTime;
begin
  d := DateOf(ADate);
  lo := 0;
  hi := High(FSelected);
  while lo <= hi do
  begin
    mid := (lo + hi) div 2;
    if FSelected[mid] = d then Exit(mid);
    if FSelected[mid] < d then lo := mid + 1 else hi := mid - 1;
  end;
  Result := -1;
end;

procedure TTyCustomCalendar.MultiAdd(ADate: TDateTime);
var
  d: TDateTime;
  i, n: Integer;
begin
  d := DateOf(ADate);
  if not TyCalendarInRange(d, FMinDate, FMaxDate) then Exit;
  if IndexOfSelected(d) >= 0 then Exit;
  n := Length(FSelected);
  SetLength(FSelected, n + 1);
  i := n;
  while (i > 0) and (FSelected[i - 1] > d) do
  begin
    FSelected[i] := FSelected[i - 1];
    Dec(i);
  end;
  FSelected[i] := d;
end;

procedure TTyCustomCalendar.MultiAddRange(AFrom, ATo: TDateTime);
var
  t, last: TDateTime;
begin
  t := DateOf(AFrom);
  last := DateOf(ATo);
  if t > last then
  begin
    last := t;
    t := DateOf(ATo);
  end;
  while t <= last do
  begin
    MultiAdd(t);
    t := t + 1;
  end;
end;

procedure TTyCustomCalendar.MultiToggle(ADate: TDateTime);
var
  i, j: Integer;
begin
  i := IndexOfSelected(ADate);
  if i < 0 then
  begin
    MultiAdd(ADate);
    Exit;
  end;
  for j := i to High(FSelected) - 1 do
    FSelected[j] := FSelected[j + 1];
  SetLength(FSelected, Length(FSelected) - 1);
end;

function TTyCustomCalendar.SelectionSnapshot: TTyCalendarDateArray;
begin
  case FSelectionMode of
    smNone: Result := nil;
    smRange:
      begin
        SetLength(Result, 2);
        Result[0] := GetDateFrom;
        Result[1] := GetDateTo;
      end;
    smMultiple: Result := Copy(FSelected, 0, Length(FSelected));
  else
    SetLength(Result, 1);
    Result[0] := DateOf(FDate);
  end;
end;

procedure TTyCustomCalendar.SelectionChangedSince(const ABefore: TTyCalendarDateArray);
var
  now_: TTyCalendarDateArray;
  i: Integer;
  same: Boolean;
begin
  now_ := SelectionSnapshot;
  same := Length(now_) = Length(ABefore);
  if same then
    for i := 0 to High(now_) do
      if now_[i] <> ABefore[i] then
      begin
        same := False;
        Break;
      end;
  if same then Exit;
  Invalidate;
  if Assigned(FOnSelectionChange) then FOnSelectionChange(Self);
end;

function TTyCustomCalendar.GetDateFrom: TDateTime;
begin
  case FSelectionMode of
    smRange:
      if FRangeAnchor < DateOf(FDate) then Result := FRangeAnchor else Result := DateOf(FDate);
    smMultiple:
      if Length(FSelected) > 0 then Result := FSelected[0] else Result := DateOf(FDate);
  else
    Result := DateOf(FDate);
  end;
end;

function TTyCustomCalendar.GetDateTo: TDateTime;
begin
  case FSelectionMode of
    smRange:
      if FRangeAnchor > DateOf(FDate) then Result := FRangeAnchor else Result := DateOf(FDate);
    smMultiple:
      if Length(FSelected) > 0 then Result := FSelected[High(FSelected)]
      else Result := DateOf(FDate);
  else
    Result := DateOf(FDate);
  end;
end;

function TTyCustomCalendar.GetSelectionCount: Integer;
begin
  case FSelectionMode of
    smNone:     Result := 0;
    smRange:    Result := Trunc(GetDateTo - GetDateFrom) + 1;
    smMultiple: Result := Length(FSelected);
  else
    Result := 1;
  end;
end;

function TTyCustomCalendar.GetSelectedDate(AIndex: Integer): TDateTime;
begin
  if (AIndex < 0) or (AIndex >= GetSelectionCount) then
    raise EListError.CreateFmt('Selected date index %d out of bounds (%d selected)',
      [AIndex, GetSelectionCount]);
  case FSelectionMode of
    smRange:    Result := GetDateFrom + AIndex;
    smMultiple: Result := FSelected[AIndex];
  else
    Result := DateOf(FDate);
  end;
end;

function TTyCustomCalendar.IsDateSelected(ADate: TDateTime): Boolean;
var
  d: TDateTime;
begin
  d := DateOf(ADate);
  case FSelectionMode of
    smNone:     Result := False;
    smRange:    Result := (d >= GetDateFrom) and (d <= GetDateTo);
    smMultiple: Result := IndexOfSelected(d) >= 0;
  else
    Result := d = DateOf(FDate);
  end;
end;

procedure TTyCustomCalendar.SelectRange(AFrom, ATo: TDateTime);
var
  a, b: TDateTime;
begin
  a := TyCalendarClampDate(DateOf(AFrom), FMinDate, FMaxDate);
  b := TyCalendarClampDate(DateOf(ATo), FMinDate, FMaxDate);
  case FSelectionMode of
    smNone: ;
    smSingle: SetDateClamped(a);
    smRange:
      begin
        FRangeAnchor := a;
        StoreDate(LimitRange(a, b));
        Invalidate;
      end;
    smMultiple:
      begin
        FSelected := nil;
        MultiAddRange(a, b);
        FRangeAnchor := a;
        StoreDate(b);
        Invalidate;
      end;
  end;
end;

procedure TTyCustomCalendar.AddToSelectedDates(ADate: TDateTime);
var
  d: TDateTime;
begin
  d := DateOf(ADate);
  if not TyCalendarInRange(d, FMinDate, FMaxDate) then Exit;
  case FSelectionMode of
    smNone: ;
    smSingle: SetDateClamped(d);
    smRange:
      if d < GetDateFrom then SelectRange(GetDateTo, d)
      else if d > GetDateTo then SelectRange(GetDateFrom, d);
    smMultiple:
      begin
        MultiAdd(d);
        Invalidate;
      end;
  end;
end;

function TTyCustomCalendar.RemoveFromSelectedDates(ADate: TDateTime): Boolean;
var
  i: Integer;
begin
  Result := False;
  if FSelectionMode <> smMultiple then Exit;
  i := IndexOfSelected(ADate);
  if i < 0 then Exit;
  MultiToggle(ADate);
  Invalidate;
  Result := True;
end;

procedure TTyCustomCalendar.ClearSelection;
begin
  case FSelectionMode of
    smMultiple:
      begin
        FSelected := nil;
        Invalidate;
      end;
    smRange: CollapseSelection(FDate);
  end;
end;

procedure TTyCustomCalendar.DayPicked(ADate: TDateTime; AShift: TShiftState);
var
  before: TTyCalendarDateArray;
begin
  case FSelectionMode of
    smNone: ;
    smSingle: SelectDate(ADate);
    smRange:
      begin
        before := SelectionSnapshot;
        if ssShift in AShift then
          SelectDate(LimitRange(FRangeAnchor, ADate))
        else
        begin
          FRangeAnchor := DateOf(ADate);
          SelectDate(ADate);
        end;
        SelectionChangedSince(before);
      end;
    smMultiple:
      begin
        before := SelectionSnapshot;
        if ssShift in AShift then
          MultiAddRange(FRangeAnchor, ADate)
        else
        begin
          MultiToggle(ADate);
          FRangeAnchor := DateOf(ADate);
        end;
        SelectDate(ADate);
        SelectionChangedSince(before);
      end;
  end;
end;

procedure TTyCustomCalendar.KeyMoveTo(ADate: TDateTime; AShift: TShiftState);
var
  before: TTyCalendarDateArray;
  old: TDateTime;
begin
  case FSelectionMode of
    smNone: ;
    smSingle: SelectDate(ADate);
    smRange:
      begin
        before := SelectionSnapshot;
        if ssShift in AShift then
          SelectDate(LimitRange(FRangeAnchor, ADate))
        else
        begin
          SelectDate(ADate);
          FRangeAnchor := DateOf(FDate);
        end;
        SelectionChangedSince(before);
      end;
    smMultiple:
      begin
        before := SelectionSnapshot;
        old := FDate;
        SelectDate(ADate);
        if ssShift in AShift then
        begin
          MultiAdd(old);
          MultiAdd(FDate);
        end;
        SelectionChangedSince(before);
      end;
  end;
end;

procedure TTyCustomCalendar.ChangeViewMode(ANewMode: TTyCalView);
begin
  if FViewMode = ANewMode then Exit;
  FViewMode := ANewMode;
  SetHot(-1, -1);   // the item under the pointer belonged to the other view
  Invalidate;
  if Assigned(FOnViewChange) then FOnViewChange(Self);
end;

{ ---- #459: weeks per panel, and month panels ---- }

procedure TTyCustomCalendar.LayoutChanged;
begin
  SetHot(-1, -1);
  { fewer panels can leave the day off screen: bring it back }
  ShowDateInView(FDate);
  InvalidatePreferredSize;
  AdjustSize;
  Invalidate;
end;

procedure TTyCustomCalendar.SetWeeksInView(AValue: Integer);
begin
  if AValue < TyCalendarMinWeeks then AValue := TyCalendarMinWeeks;
  if AValue > TyCalendarMaxWeeks then AValue := TyCalendarMaxWeeks;
  if FWeeksInView = AValue then Exit;
  FWeeksInView := AValue;
  LayoutChanged;
end;

procedure TTyCustomCalendar.SetMonthColumns(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if AValue > TyCalendarMaxMonthPanels then AValue := TyCalendarMaxMonthPanels;
  if FMonthColumns = AValue then Exit;
  FMonthColumns := AValue;
  LayoutChanged;
end;

procedure TTyCustomCalendar.SetMonthRows(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if AValue > TyCalendarMaxMonthPanels then AValue := TyCalendarMaxMonthPanels;
  if FMonthRows = AValue then Exit;
  FMonthRows := AValue;
  LayoutChanged;
end;

function TTyCustomCalendar.PanelCount: Integer;
begin
  Result := FMonthColumns * FMonthRows;
end;

function TTyCustomCalendar.PanelGap(APPI: Integer): Integer;
begin
  if PanelCount <= 1 then Exit(0);
  Result := MulDiv(ActiveController.Metric('--calendar-month-gap', TyCalendarMonthGapDefault),
    APPI, 96);
  if Result < 0 then Result := 0;
end;

function TTyCustomCalendar.PanelRect(const AClient: TRect; APPI, AIndex: Integer): TRect;
begin
  Result := TyCalendarPanelRect(AClient, FMonthColumns, FMonthRows, PanelGap(APPI), AIndex);
end;

procedure TTyCustomCalendar.PanelMonth(AIndex: Integer; out AYear, AMonth: Word);
var
  idx: Integer;
begin
  idx := Integer(FViewYear) * 12 + Integer(FViewMonth) - 1 + AIndex;
  if idx > 9999 * 12 + 11 then idx := 9999 * 12 + 11;
  AYear  := idx div 12;
  AMonth := idx mod 12 + 1;
end;

function TTyCustomCalendar.PanelStart(AIndex: Integer): TDateTime;
var
  y, m: Word;
begin
  PanelMonth(AIndex, y, m);
  Result := TyCalendarGridStart(y, m, FFirstDayOfWeek, FWeeksInView, FDate);
end;

function TTyCustomCalendar.PanelShows(AIndex: Integer; ADate: TDateTime): Boolean;
var
  py, pm, dy, dm, dd: Word;
begin
  PanelMonth(AIndex, py, pm);
  DecodeDate(ADate, dy, dm, dd);
  if (dy = py) and (dm = pm) then Exit(True);
  if PanelCount <= 1 then Exit(True);
  if ADate < EncodeDate(py, pm, 1) then
    Result := AIndex = 0
  else
    Result := AIndex = PanelCount - 1;
end;

function TTyCustomCalendar.PanelTitle(AIndex: Integer): string;
var
  y, m: Word;
begin
  PanelMonth(AIndex, y, m);
  { The month name goes through TyDateTimeNames, NOT the bare DefaultFormatSettings: the
    app's language wins over the machine's. HitTest measures this same string. }
  Result := FormatDateTime('mmmm yyyy', EncodeDate(y, m, 1), TyDateTimeNames);
end;

function TTyCustomCalendar.DrillTitle: string;
var
  first: Integer;
begin
  case FViewMode of
    cvmMonths: Result := IntToStr(FViewYear);
    cvmYears:
      begin
        first := TyDecadeStart(FViewYear);
        Result := IntToStr(first) + '–' + IntToStr(first + 9);
      end;
  else
    first := (Integer(FViewYear) div 100) * 100;
    Result := IntToStr(first) + '–' + IntToStr(first + 99);
  end;
end;

procedure TTyCustomCalendar.SetHot(APanel, ACell: Integer);
begin
  if ACell < 0 then APanel := -1;
  if (FHotPanel = APanel) and (FHotCell = ACell) then Exit;
  FHotPanel := APanel;
  FHotCell := ACell;
  Invalidate;
end;

procedure TTyCustomCalendar.CalcLayout4x3(const ARect: TRect; APPI: Integer;
  out HeaderH, ColW, RowH: Integer; out GridRect: TRect);
var
  W, H: Integer;
begin
  W := ARect.Right  - ARect.Left;
  H := ARect.Bottom - ARect.Top;
  { Header band follows --control-height under modern density; classic keeps 28 verbatim.
    dsShowHeadings out of DisplaySettings zeroes it, and the grid takes the space back. }
  if dsShowHeadings in FDisplaySettings then
    HeaderH := MulDiv(TyDensityHeight(ActiveController, 28), APPI, 96)
  else
    HeaderH := 0;
  ColW    := (W) div 4;
  if ColW < 1 then ColW := 1;
  RowH    := (H - HeaderH) div 3;
  if RowH < 1 then RowH := 1;
  GridRect := Rect(0, HeaderH, 4 * ColW, HeaderH + 3 * RowH);
end;

{ ---- #457: items -- their state, their look, and the owner-draw pass ---- }

function TTyCustomCalendar.DayState(ADate: TDateTime; APanel, ACell: Integer): TTyCalendarItemStates;
var
  py, pm, dy, dm, dd: Word;
  d: TDateTime;
begin
  Result := [];
  d := DateOf(ADate);
  PanelMonth(APanel, py, pm);
  DecodeDate(d, dy, dm, dd);
  if (dy <> py) or (dm <> pm) then Include(Result, cisOtherMonth);
  if not TyCalendarInRange(d, FMinDate, FMaxDate) then Include(Result, cisDisabled);
  if IsDateSelected(d) then Include(Result, cisSelected);
  if (FSelectionMode = smRange) and (d > GetDateFrom) and (d < GetDateTo) then
    Include(Result, cisInRange);
  if d = DateOf(Now) then Include(Result, cisToday);
  if IsDateMarked(d) then Include(Result, cisMarked);
  if (FViewMode = cvmDays) and (APanel = FHotPanel) and (ACell = FHotCell) then
    Include(Result, cisHot);
  if (FSelectionMode <> smNone) and (d = DateOf(FDate)) and Focused then
    Include(Result, cisFocused);
end;

function TTyCustomCalendar.DrillState(ACell, AValue: Integer; ASpill: Boolean): TTyCalendarItemStates;
var
  dy, dm, dd, ty, tm, td: Word;
begin
  Result := [];
  DecodeDate(FDate, dy, dm, dd);
  DecodeDate(Now, ty, tm, td);
  case FViewMode of
    cvmMonths:
      begin
        if (FViewYear = dy) and (AValue = dm) then Include(Result, cisSelected);
        if (FViewYear = ty) and (AValue = tm) then Include(Result, cisToday);
      end;
    cvmYears:
      begin
        if AValue = dy then Include(Result, cisSelected);
        if AValue = ty then Include(Result, cisToday);
      end;
  else
    if AValue = TyDecadeStart(dy) then Include(Result, cisSelected);
    if AValue = TyDecadeStart(ty) then Include(Result, cisToday);
  end;
  if ASpill then Include(Result, cisDisabled);
  if (FViewMode <> cvmDays) and (FHotPanel < 0) and (ACell = FHotCell) then
    Include(Result, cisHot);
  if Focused and (cisSelected in Result) then Include(Result, cisFocused);
end;

function TTyCustomCalendar.DrillItem(AIndex: Integer; out ADate: TDateTime;
  out AText: string; out AValue: Integer; out ASpill: Boolean): Boolean;
var
  first: Integer;
begin
  ADate := 0;
  ASpill := False;
  case FViewMode of
    cvmMonths:
      begin
        AValue := AIndex + 1;   // 1..12
        AText := TyDateTimeNames.ShortMonthNames[AValue];
        ADate := EncodeDate(FViewYear, AValue, 1);
        Exit(True);
      end;
    cvmYears:
      begin
        first := TyDecadeStart(FViewYear);
        AValue := first - 1 + AIndex;   // spill: leading (first-1) and trailing (first+10)
        ASpill := (AValue < first) or (AValue > first + 9);
      end;
  else
    first := (Integer(FViewYear) div 100) * 100;
    AValue := first - 10 + AIndex * 10;   // spill: leading (first-10), trailing (first+100)
    ASpill := (AValue < first) or (AValue > first + 90);
  end;
  AText := IntToStr(AValue);
  Result := (AValue >= 1) and (AValue <= 9999);
  if Result then ADate := EncodeDate(AValue, 1, 1);
end;

function TTyCustomCalendar.DrillText(AView: TTyCalView; ADate: TDateTime): string;
begin
  case AView of
    cvmMonths:  Result := TyDateTimeNames.ShortMonthNames[MonthOf(ADate)];
    cvmYears:   Result := IntToStr(YearOf(ADate));
    cvmDecades: Result := IntToStr(TyDecadeStart(YearOf(ADate)));
  else
    Result := IntToStr(DayOf(ADate));
  end;
end;

procedure TTyCustomCalendar.PaintDayItem(P: TTyPainter; const S: TTyStyleSet; const R: TRect;
  ADate: TDateTime; AState: TTyCalendarItemStates; ABack, AContent: Boolean);
var
  CellStyle, RingStyle, MarkStyle: TTyStyleSet;
  states: TTyStateSet;
  dim: Boolean;
  ringColor: TTyColor;
  weight, dot, dotL, x, y: Integer;
  dotFill: TTyFill;
begin
  dim := (cisOtherMonth in AState) or (cisDisabled in AState);
  if cisSelected in AState then
    states := [tysSelected]
  else if dim then
    states := [tysDisabled]
  else
    states := [tysNormal];
  { The theme's :hover look -- every bundled theme has had one for the day cell, and nothing
    ever painted it. A day outside MinDate..MaxDate takes no click, so it takes no hover. }
  if (cisHot in AState) and not (cisSelected in AState) and not (cisDisabled in AState) then
    states := states - [tysNormal] + [tysHover];
  CellStyle := PartStyle('TyCalendarCell', '', states);
  if CellStyle.FontSize <= 0 then
    CellStyle.FontSize := ResolveFontSize(S);
  if not (tpTextColor in CellStyle.Present) then
  begin
    if dim then
      CellStyle.TextColor := TyRGBA(TyRedOf(S.TextColor), TyGreenOf(S.TextColor),
                                    TyBlueOf(S.TextColor), 100)
    else
      CellStyle.TextColor := S.TextColor;
  end;

  if ABack and (tpBackground in CellStyle.Present) then
    P.FillBackground(R, CellStyle.Background, 0);
  if not AContent then Exit;

  // Today highlight (outline ring).
  // Color reuses the selected-state accent (var(--accent) via :selected background).
  if FShowToday and (cisToday in AState) and not (cisSelected in AState) then
  begin
    RingStyle := ActiveController.Model.ResolveStyle('TyCalendarCell', '', [tysSelected]);
    if tpBackground in RingStyle.Present then
      ringColor := RingStyle.Background.Color
    else
      ringColor := S.TextColor;
    { LOGICAL: StrokeBorder scales its width. Handed P.Scale(1) the ring was scaled
      twice -- 4 px at 175% where every other 1 px line is 2. }
    P.StrokeBorder(R, 0, 1, ringColor);
  end;

  { #458: with several days selectable the selection does not say where the keys are, so the
    keyboard's day is outlined while the calendar has the focus -- as a list box outlines its
    caret row, in the day's own ink. }
  if (cisFocused in AState) and (FSelectionMode in [smMultiple, smRange]) then
    P.StrokeBorder(R, 0, 1, CellStyle.TextColor);

  { #459: the marked look is the theme's TyCalendarMark part -- its font-weight and color for
    the number, its background for a dot under it. A selected day keeps the selection's ink
    for both, so the mark stays legible on the accent. }
  weight := S.FontWeight;
  if cisMarked in AState then
  begin
    MarkStyle := ActiveController.Model.ResolveStyle('TyCalendarMark', '', []);
    if tpFontWeight in MarkStyle.Present then weight := MarkStyle.FontWeight;
    if (tpTextColor in MarkStyle.Present) and not (cisSelected in AState) and not dim then
      CellStyle.TextColor := MarkStyle.TextColor;
    if (tpBackground in MarkStyle.Present) and (MarkStyle.Background.Kind <> tfkNone) then
    begin
      dotFill := Default(TTyFill);
      dotFill.Kind := tfkSolid;
      if cisSelected in AState then
        dotFill.Color := CellStyle.TextColor
      else
        dotFill.Color := MarkStyle.Background.Color;
      dotL := ActiveController.Metric('--calendar-mark-size', TyCalendarMarkSizeDefault);
      if dotL < 1 then dotL := 1;
      dot := P.Scale(dotL);
      if dot < 1 then dot := 1;
      x := (R.Left + R.Right - dot) div 2;
      y := R.Bottom - dot - P.Scale(2);
      P.FillBackground(Rect(x, y, x + dot, y + dot), dotFill, (dotL + 1) div 2);
    end;
  end;

  // Day number
  P.DrawText(R, IntToStr(DayOf(ADate)), CellStyle.FontName, ResolveFontSize(CellStyle),
    weight, CellStyle.TextColor, taCenter, tlCenter, False);
end;

procedure TTyCustomCalendar.PaintDrillItem(P: TTyPainter; const S: TTyStyleSet; const R: TRect;
  const AText: string; AState: TTyCalendarItemStates; ABack, AContent: Boolean);
var
  CellStyle: TTyStyleSet;
  states: TTyStateSet;
begin
  if cisSelected in AState then
    states := [tysSelected]
  else if cisDisabled in AState then
    states := [tysDisabled]
  else
    states := [tysNormal];
  if (cisHot in AState) and not (cisSelected in AState) then
    states := states - [tysNormal] + [tysHover];
  CellStyle := PartStyle('TyCalendarCell', '', states);
  if CellStyle.FontSize <= 0 then CellStyle.FontSize := ResolveFontSize(S);
  if not (tpTextColor in CellStyle.Present) then
  begin
    if cisDisabled in AState then
      CellStyle.TextColor := TyRGBA(TyRedOf(S.TextColor), TyGreenOf(S.TextColor),
                                    TyBlueOf(S.TextColor), 100)
    else
      CellStyle.TextColor := S.TextColor;
  end;
  if ABack and (tpBackground in CellStyle.Present) then
    P.FillBackground(R, CellStyle.Background, 0);
  if AContent then
    P.DrawText(R, AText, CellStyle.FontName, ResolveFontSize(CellStyle),
      S.FontWeight, CellStyle.TextColor, taCenter, tlCenter, False);
end;

function TTyCustomCalendar.DrawEventFor(AView: TTyCalView): TTyCalendarDrawItemEvent;
begin
  case AView of
    cvmDays:   Result := FOnDrawDayItem;
    cvmMonths: Result := FOnDrawMonthItem;
    cvmYears:  Result := FOnDrawYearItem;
  else
    Result := FOnDrawDecadeItem;
  end;
end;

function TTyCustomCalendar.CustomDrawEventFor(AView: TTyCalView): TTyCalendarCustomDrawItemEvent;
begin
  case AView of
    cvmDays:   Result := FOnCustomDrawDayItem;
    cvmMonths: Result := FOnCustomDrawMonthItem;
    cvmYears:  Result := FOnCustomDrawYearItem;
  else
    Result := FOnCustomDrawDecadeItem;
  end;
end;

procedure TTyCustomCalendar.AddPending(const R: TRect; ADate: TDateTime;
  AState: TTyCalendarItemStates; AView: TTyCalView; AOwner: Boolean; const AText: string);
begin
  if FPendingCount >= Length(FPending) then
    SetLength(FPending, FPendingCount + 16);
  FPending[FPendingCount].R := R;
  FPending[FPendingCount].Date := ADate;
  FPending[FPendingCount].State := AState;
  FPending[FPendingCount].View := AView;
  FPending[FPendingCount].Owner := AOwner;
  FPending[FPendingCount].Text := AText;
  Inc(FPendingCount);
end;

{ The handlers draw straight onto ACanvas AFTER EndPaint has blitted the painter's layer onto
  it: a canvas draw made DURING the paint would be painted over by that blit, which is the
  node-icon bug TTyTreeView's comment on its own owner-draw pass records. Each call is
  bracketed by SaveHandleState / RestoreHandleState and clipped to its item -- the same bracket
  the tree uses, for the same reason (RestoreDC alone leaves the canvas's cache of selected
  objects lying). The content of a custom-drawn item that kept DefaultDraw goes on last, in one
  more painter pass whose layer is transparent everywhere else. }
procedure TTyCustomCalendar.RunOwnerDraw(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  items: array of TTyCalendarPendingItem;
  keep: array of Boolean;
  i, n: Integer;
  r: TRect;
  def, any: Boolean;
  evt: TTyCalendarDrawItemEvent;
  cevt: TTyCalendarCustomDrawItemEvent;
  P: TTyPainter;
  S: TTyStyleSet;
begin
  { A copy: a handler that repaints the calendar re-enters RenderTo, which refills FPending. }
  n := FPendingCount;
  items := Copy(FPending, 0, n);
  FPendingCount := 0;
  SetLength(keep, n);
  any := False;
  for i := 0 to n - 1 do
  begin
    keep[i] := False;
    r := items[i].R;
    Types.OffsetRect(r, ARect.Left, ARect.Top);
    ACanvas.SaveHandleState;
    try
      IntersectClipRect(ACanvas.Handle, r.Left, r.Top, r.Right, r.Bottom);
      if items[i].Owner then
      begin
        evt := DrawEventFor(items[i].View);
        if Assigned(evt) then evt(Self, ACanvas, items[i].Date, r, items[i].State);
      end
      else
      begin
        def := True;
        cevt := CustomDrawEventFor(items[i].View);
        if Assigned(cevt) then cevt(Self, ACanvas, items[i].Date, r, items[i].State, def);
        keep[i] := def;
        any := any or keep[i];
      end;
    finally
      ACanvas.RestoreHandleState;
    end;
  end;
  if not any then Exit;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    for i := 0 to n - 1 do
      if keep[i] then
      begin
        if items[i].View = cvmDays then
          PaintDayItem(P, S, items[i].R, items[i].Date, items[i].State, False, True)
        else
          PaintDrillItem(P, S, items[i].R, items[i].Text, items[i].State, False, True);
      end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomCalendar.DefaultDrawItem(ACanvas: TCanvas; AView: TTyCalView;
  ADate: TDateTime; const ARect: TRect; AState: TTyCalendarItemStates);
var
  P: TTyPainter;
  ppi: Integer;
  r: TRect;
begin
  if (ACanvas = nil) or IsRectEmpty(ARect) then Exit;
  ppi := FRenderPPI;
  if ppi <= 0 then ppi := Font.PixelsPerInch;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, ppi);
    r := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    if AView = cvmDays then
      PaintDayItem(P, CurrentStyle, r, ADate, AState, True, True)
    else
      PaintDrillItem(P, CurrentStyle, r, DrillText(AView, ADate), AState, True, True);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomCalendar.DefaultDrawDayItem(ACanvas: TCanvas; ADate: TDateTime;
  const ARect: TRect; AState: TTyCalendarItemStates);
begin
  DefaultDrawItem(ACanvas, cvmDays, ADate, ARect, AState);
end;

procedure TTyCustomCalendar.DefaultDrawMonthItem(ACanvas: TCanvas; ADate: TDateTime;
  const ARect: TRect; AState: TTyCalendarItemStates);
begin
  DefaultDrawItem(ACanvas, cvmMonths, ADate, ARect, AState);
end;

procedure TTyCustomCalendar.DefaultDrawYearItem(ACanvas: TCanvas; ADate: TDateTime;
  const ARect: TRect; AState: TTyCalendarItemStates);
begin
  DefaultDrawItem(ACanvas, cvmYears, ADate, ARect, AState);
end;

procedure TTyCustomCalendar.DefaultDrawDecadeItem(ACanvas: TCanvas; ADate: TDateTime;
  const ARect: TRect; AState: TTyCalendarItemStates);
begin
  DefaultDrawItem(ACanvas, cvmDecades, ADate, ARect, AState);
end;

procedure TTyCustomCalendar.RenderDrillView(P: TTyPainter; const ARect: TRect; APPI: Integer;
  const S: TTyStyleSet; HeaderH, ColW, RowH: Integer; const GridRect: TRect);
var
  W, ArrowW, i, col, row, value: Integer;
  TitleStyle: TTyStyleSet;
  CellRect: TRect;
  st: TTyCalendarItemStates;
  d: TDateTime;
  txt: string;
  spill, valid: Boolean;
  evt: TTyCalendarDrawItemEvent;
  cevt: TTyCalendarCustomDrawItemEvent;
begin
  W      := ARect.Right - ARect.Left;
  ArrowW := HeaderH;

  { HeaderH is 0 when dsShowHeadings is out; nothing may be drawn into the collapsed
    band, and a 0x0 glyph rect is not something the painter should be asked to scale. }
  if HeaderH > 0 then
  begin
    TyDrawChevron(P, ActiveController, Rect(0, 0, ArrowW, HeaderH), tgChevronLeft, S.TextColor);
    TyDrawChevron(P, ActiveController, Rect(W - ArrowW, 0, W, HeaderH), tgChevronRight, S.TextColor);
  end;

  TitleStyle := PartStyle('TyCalendarTitle', '', [tysNormal]);
  if not (tpTextColor in TitleStyle.Present) then TitleStyle.TextColor := S.TextColor;
  if TitleStyle.FontSize <= 0 then TitleStyle.FontSize := ResolveFontSize(S);
  P.DrawText(Rect(ArrowW, 0, W - ArrowW, HeaderH), DrillTitle, TitleStyle.FontName,
    ResolveFontSize(TitleStyle), S.FontWeight, TitleStyle.TextColor, taCenter, tlCenter, False);

  // 4x3 grid
  evt  := DrawEventFor(FViewMode);
  cevt := CustomDrawEventFor(FViewMode);
  for i := 0 to 11 do
  begin
    col := i mod 4;
    row := i div 4;
    CellRect := Rect(
      GridRect.Left + col * ColW,
      GridRect.Top  + row * RowH,
      GridRect.Left + (col + 1) * ColW,
      GridRect.Top  + (row + 1) * RowH);
    valid := DrillItem(i, d, txt, value, spill);
    st := DrillState(i, value, spill);
    if valid and Assigned(evt) then
      AddPending(CellRect, d, st, FViewMode, True, txt)
    else if valid and Assigned(cevt) then
    begin
      PaintDrillItem(P, S, CellRect, txt, st, True, False);
      AddPending(CellRect, d, st, FViewMode, False, txt);
    end
    else
      PaintDrillItem(P, S, CellRect, txt, st, True, True);
  end;
end;

function TyCalendarSizeFor(AController: TTyCustomStyleController): TSize;
var rowH: Integer;
begin
  if (AController = nil) or (AController.Density <> tdModern) then
  begin
    Result.cx := TyCalendarClassicW;
    Result.cy := TyCalendarClassicH;
    Exit;
  end;
  rowH := TyDensityMetric(AController, 29, '--row-height');
  { WIDTH follows the row, not the classic 240: the layout divides the width into seven day
    columns, and at the classic width they come out 34px -- narrower than the row is tall and
    too tight for a weekday name at the modern font. Squaring the cell on --row-height is the
    one rule that keeps the grid legible whatever the density pack does to the row. }
  Result.cx := 7 * rowH;
  Result.cy := TyDensityMetric(AController, 28, '--control-height')
             + TyDensityMetric(AController, 20, '--item-height')
             + 6 * rowH;
end;

function TyCalendarSizeForLayout(AController: TTyCustomStyleController;
  AWeeks, AColumns, ARows: Integer): TSize;
var
  one: TSize;
  rowH, gap: Integer;
  c: TTyCustomStyleController;
begin
  if AWeeks < 1 then AWeeks := 1;
  if AColumns < 1 then AColumns := 1;
  if ARows < 1 then ARows := 1;
  if (AController = nil) or (AController.Density <> tdModern) then
  begin
    { Classic: the header and weekday bands keep their 28 + 20, and the six rows' 172 px
      scale with the row count -- so six rows land on TyCalendarClassicH, remainder and all. }
    one.cx := TyCalendarClassicW;
    one.cy := 48 + MulDiv(TyCalendarClassicH - 48, AWeeks, 6);
  end
  else
  begin
    rowH := TyDensityMetric(AController, 29, '--row-height');
    one.cx := 7 * rowH;
    one.cy := TyDensityMetric(AController, 28, '--control-height')
            + TyDensityMetric(AController, 20, '--item-height')
            + AWeeks * rowH;
  end;
  c := AController;
  if c = nil then c := TyDefaultController;
  gap := c.Metric('--calendar-month-gap', TyCalendarMonthGapDefault);
  if gap < 0 then gap := 0;
  Result.cx := AColumns * one.cx + (AColumns - 1) * gap;
  Result.cy := ARows * one.cy + (ARows - 1) * gap;
end;

function TTyCustomCalendar.WeekdayColumnFloor(APPI: Integer): Integer;
var
  S, st: TTyStyleSet;
  bmp: TBGRABitmap;
  names: TFormatSettings;
  i, w: Integer;
begin
  Result := 0;
  if not (dsShowDayNames in FDisplaySettings) then Exit;
  { The same style, size and weight RenderPanel draws the weekday row with. }
  S := CurrentStyle;
  st := PartStyle('TyCalendarWeekday', '', [tysNormal]);
  if st.FontSize <= 0 then st.FontSize := ResolveFontSize(S);
  names := TyDateTimeNames;
  bmp := TBGRABitmap.Create(1, 1);
  try
    TyConfigureTextFont(bmp, st.FontName, ResolveFontSize(st), S.FontWeight, APPI);
    for i := 1 to 7 do
    begin
      w := bmp.TextSize(names.ShortDayNames[i]).cx;
      if w > Result then Result := w;
    end;
  finally
    bmp.Free;
  end;
  { just enough air that two names do not touch -- not a padding: a box whose names already
    fit keeps its size (classic does, in the shipped languages) }
  Inc(Result, 2 * MulDiv(ActiveController.Metric('--pad-tight', 2), APPI, 96));
end;

function TTyCustomCalendar.PreferredSize(APPI: Integer): TSize;
var
  logical: TSize;
  col, wk, need: Integer;
begin
  logical := TyCalendarSizeForLayout(ActiveController, FWeeksInView, FMonthColumns, FMonthRows);
  Result.cx := MulDiv(logical.cx, APPI, 96);
  Result.cy := MulDiv(logical.cy, APPI, 96);
  { A day column is never narrower than the weekday name over it. The modern box squares
    the cell on --row-height, and the modern font fills it: 周一 ... ran edge to edge, so the
    weekday row read as one word. The floor is measured, from the names the row will draw. }
  col := WeekdayColumnFloor(APPI);
  if col > 0 then
  begin
    if dsShowWeekNumbers in FDisplaySettings then wk := MulDiv(24, APPI, 96) else wk := 0;
    need := FMonthColumns * (wk + 7 * col) + (FMonthColumns - 1) * PanelGap(APPI);
    if need > Result.cx then Result.cx := need;
  end;
end;

procedure TTyCustomCalendar.CalcLayout(const ARect: TRect; APPI: Integer;
  out HeaderH, WeekdayH, WkNumW, ColW, RowH: Integer; out GridRect: TRect);
var
  W, H: Integer;
begin
  { All rects are 0-origin (relative to ARect's top-left = (0,0)) -- ONE month panel, which
    with a single panel is the whole client. RenderPanel and DoHitInfo offset them by the
    panel's position. }
  W := ARect.Right  - ARect.Left;
  H := ARect.Bottom - ARect.Top;
  { Density-aware bands: header ~ --control-height, weekday-names row ~ --item-height.
    Classic returns the original constants verbatim (byte-identical); only modern density
    reads the roomier tokens. WkNumW stays a fixed classic width (no density token).
    Each band collapses to 0 when its DisplaySettings flag is out, and the day rows
    divide up whatever is left -- suppressing chrome must GIVE the space to the grid,
    not leave a hole where the band was. }
  if dsShowHeadings in FDisplaySettings then
    HeaderH := MulDiv(TyDensityHeight(ActiveController, 28), APPI, 96)
  else
    HeaderH := 0;
  if not (dsShowDayNames in FDisplaySettings) then
    WeekdayH := 0
  else if ActiveController.Density = tdModern then
    WeekdayH := MulDiv(TyDensityMetric(ActiveController, 20, '--item-height'), APPI, 96)
  else
    WeekdayH := MulDiv(20, APPI, 96);
  if dsShowWeekNumbers in FDisplaySettings then
    WkNumW := MulDiv(24, APPI, 96)
  else
    WkNumW := 0;
  ColW := (W - WkNumW) div 7;
  if ColW < 1 then ColW := 1;
  { #459: NumberOfWeeksInView rows, not a fixed six. }
  RowH := (H - HeaderH - WeekdayH) div FWeeksInView;
  if RowH < 1 then RowH := 1;
  GridRect := Rect(
    WkNumW,
    HeaderH + WeekdayH,
    WkNumW + 7 * ColW,
    HeaderH + WeekdayH + FWeeksInView * RowH);
end;

procedure TTyCustomCalendar.RenderPanel(P: TTyPainter; AIndex: Integer; const APanelRect: TRect;
  APPI: Integer; const S: TTyStyleSet);
var
  CellStyle: TTyStyleSet;
  HeaderH, WeekdayH, WkNumW, ColW, RowH, ArrowW: Integer;
  GridRect, CellRect, WkNumRect: TRect;
  L, T, i, col, row: Integer;
  start, CellDate: TDateTime;
  st: TTyCalendarItemStates;
  WeekOrderArr: TTyWeekdayOrderArray;
  Names: TFormatSettings;
  rowShown: Boolean;
  evt: TTyCalendarDrawItemEvent;
  cevt: TTyCalendarCustomDrawItemEvent;
begin
  L := APanelRect.Left;
  T := APanelRect.Top;
  Names := TyDateTimeNames;   // app language > loaded catalogue > OS locale
  CalcLayout(Rect(0, 0, APanelRect.Right - L, APanelRect.Bottom - T), APPI,
    HeaderH, WeekdayH, WkNumW, ColW, RowH, GridRect);
  Types.OffsetRect(GridRect, L, T);

  // Header band: [←] [Month YYYY] [→]   (suppressed by dsShowHeadings)
  if HeaderH > 0 then
  begin
    ArrowW := HeaderH;
    { #459: the back arrow on the first panel, the on arrow at the end of the top row -- one
      pair for the whole calendar, where the reader looks for them. }
    if AIndex = 0 then
      TyDrawChevron(P, ActiveController, Rect(L, T, L + ArrowW, T + HeaderH),
        tgChevronLeft, S.TextColor);
    if AIndex = FMonthColumns - 1 then
      TyDrawChevron(P, ActiveController,
        Rect(APanelRect.Right - ArrowW, T, APanelRect.Right, T + HeaderH),
        tgChevronRight, S.TextColor);
    CellStyle := PartStyle('TyCalendarTitle', '', [tysNormal]);
    if not (tpTextColor in CellStyle.Present) then
      CellStyle.TextColor := S.TextColor;
    if CellStyle.FontSize <= 0 then
      CellStyle.FontSize := ResolveFontSize(S);
    P.DrawText(Rect(L + ArrowW, T, APanelRect.Right - ArrowW, T + HeaderH), PanelTitle(AIndex),
      CellStyle.FontName, ResolveFontSize(CellStyle), S.FontWeight, CellStyle.TextColor,
      taCenter, tlCenter, False);
  end;

  // Weekday name row   (suppressed by dsShowDayNames)
  WeekOrderArr := TyWeekdayOrder(FFirstDayOfWeek);
  CellStyle := PartStyle('TyCalendarWeekday', '', [tysNormal]);
  if not (tpTextColor in CellStyle.Present) then
    CellStyle.TextColor := S.TextColor;
  if CellStyle.FontSize <= 0 then
    CellStyle.FontSize := ResolveFontSize(S);

  if WeekdayH > 0 then
  begin
    // Week number header label (blank area above week-number column)
    if WkNumW > 0 then
    begin
      WkNumRect := Rect(L, T + HeaderH, L + WkNumW, T + HeaderH + WeekdayH);
      P.DrawText(WkNumRect, '#', CellStyle.FontName, ResolveFontSize(CellStyle),
        S.FontWeight, CellStyle.TextColor, taCenter, tlCenter, False);
    end;
    for col := 0 to 6 do
    begin
      // ShortDayNames: 1=Sunday .. 7=Saturday, TFormatSettings order
      CellRect := Rect(GridRect.Left + col * ColW, T + HeaderH,
                       GridRect.Left + (col + 1) * ColW, T + HeaderH + WeekdayH);
      P.DrawText(CellRect, Names.ShortDayNames[WeekOrderArr[col] + 1], CellStyle.FontName,
        ResolveFontSize(CellStyle), S.FontWeight, CellStyle.TextColor, taCenter, tlCenter, False);
    end;
  end;

  // Day grid (NumberOfWeeksInView rows x 7 cols)
  start := PanelStart(AIndex);
  evt  := FOnDrawDayItem;
  cevt := FOnCustomDrawDayItem;
  for row := 0 to FWeeksInView - 1 do
  begin
    rowShown := False;
    for col := 0 to 6 do
    begin
      i := row * 7 + col;
      CellDate := start + i;
      { #459: a spill-over day another panel already shows stays blank here }
      if not PanelShows(AIndex, CellDate) then Continue;
      rowShown := True;
      CellRect := Rect(
        GridRect.Left + col * ColW,
        GridRect.Top  + row * RowH,
        GridRect.Left + (col + 1) * ColW,
        GridRect.Top  + (row + 1) * RowH);
      st := DayState(CellDate, AIndex, i);
      if Assigned(evt) then
        AddPending(CellRect, CellDate, st, cvmDays, True, '')
      else if Assigned(cevt) then
      begin
        PaintDayItem(P, S, CellRect, CellDate, st, True, False);
        AddPending(CellRect, CellDate, st, cvmDays, False, '');
      end
      else
        PaintDayItem(P, S, CellRect, CellDate, st, True, True);
    end;

    // Week number (the row's first day)
    if (WkNumW > 0) and rowShown then
    begin
      WkNumRect := Rect(L, GridRect.Top + row * RowH, L + WkNumW, GridRect.Top + (row + 1) * RowH);
      CellStyle := PartStyle('TyCalendarWeekday', '', [tysNormal]);
      if not (tpTextColor in CellStyle.Present) then
        CellStyle.TextColor := S.TextColor;
      if CellStyle.FontSize <= 0 then
        CellStyle.FontSize := ResolveFontSize(S);
      P.DrawText(WkNumRect, IntToStr(TyISOWeekNumber(start + row * 7)), CellStyle.FontName,
        ResolveFontSize(CellStyle), S.FontWeight, CellStyle.TextColor, taCenter, tlCenter, False);
    end;
  end;
end;

procedure TTyCustomCalendar.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  W, H, i: Integer;
  HdrH4, ColW4, RowH4: Integer;
  GridRect4: TRect;
begin
  FRenderPPI := APPI;
  FPendingCount := 0;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    W := ARect.Right - ARect.Left;
    H := ARect.Bottom - ARect.Top;

    // Frame (outer border + background)
    DrawFrame(P, Rect(0, 0, W, H), S);

    if FViewMode <> cvmDays then
    begin
      CalcLayout4x3(ARect, APPI, HdrH4, ColW4, RowH4, GridRect4);
      RenderDrillView(P, ARect, APPI, S, HdrH4, ColW4, RowH4, GridRect4);
    end
    else
      for i := 0 to PanelCount - 1 do
        RenderPanel(P, i, PanelRect(Rect(0, 0, W, H), APPI, i), APPI, S);

    P.EndPaint;
    { #457: the owner-draw handlers, on the canvas the layer has just landed on. }
    if FPendingCount > 0 then
      RunOwnerDraw(ACanvas, ARect, APPI);
  finally
    P.Free;
    FRenderPPI := 0;
  end;
end;

procedure TTyCustomCalendar.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomCalendar.RenderToPublic(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

function TTyCustomCalendar.GetCalendarView: TTyCalendarView;
begin
  { Deliberately a straight positional map and not a cast: the two enums count the same
    four levels but name them one level apart (LCL's cvMonth = "a grid of days in one
    month" = our cvmDays), and a cast would silently answer one level out. }
  case FViewMode of
    cvmDays:    Result := cvMonth;
    cvmMonths:  Result := cvYear;
    cvmYears:   Result := cvDecade;
    cvmDecades: Result := cvCentury;
  else
    Result := cvMonth;
  end;
end;

function TTyCustomCalendar.HitTest(APoint: TPoint): TTyCalendarPart;
begin
  Result := DoHitInfo(APoint, True).Part;
end;

function TTyCustomCalendar.HitInfo(APoint: TPoint): TTyCalendarHitInfo;
begin
  Result := DoHitInfo(APoint, True);
end;

{ The header split is measured, not guessed: the title is drawn centred, so the month
  name's pixel span depends on the resolved font and on the locale's month names, and
  the only honest way to say "you clicked the year" is to measure the same string the
  renderer draws. }
function TTyCustomCalendar.DoHitInfo(APoint: TPoint; AMeasure: Boolean): TTyCalendarHitInfo;
var
  HeaderH, WeekdayH, WkNumW, ColW, RowH, ArrowW, W, PW, PPI, i, p, x, y: Integer;
  GridRect, GridRect4, PR: TRect;
  HdrH4, ColW4, RowH4: Integer;
  S, TitleStyle: TTyStyleSet;
  TitleText, MonthPart: string;
  SpacePos, FullW, MonthW, TitleLeft, TitleW: Integer;
  Bmp: TBGRABitmap;
  d: TDateTime;
begin
  Result.Part   := cpNoWhere;
  Result.Panel  := -1;
  Result.Cell   := -1;
  Result.Date   := 0;
  Result.ToNext := False;
  W   := ClientWidth;
  PPI := Font.PixelsPerInch;

  if FViewMode <> cvmDays then
  begin
    CalcLayout4x3(ClientRect, PPI, HdrH4, ColW4, RowH4, GridRect4);
    if (HdrH4 > 0) and (APoint.Y >= 0) and (APoint.Y < HdrH4) then
    begin
      if APoint.X < HdrH4 then
        Result.Part := cpTitleBtn
      else if APoint.X >= W - HdrH4 then
      begin
        Result.Part := cpTitleBtn;
        Result.ToNext := True;
      end
      else
        Result.Part := cpTitle;
      Exit;
    end;
    Result.Cell := TyCalendarHitCell(GridRect4, 4, 3, APoint.X, APoint.Y);
    if Result.Cell >= 0 then Result.Part := cpDate;
    Exit;
  end;

  { #459: which month panel first -- everything after is panel-local. }
  p := -1;
  for i := 0 to PanelCount - 1 do
  begin
    PR := PanelRect(ClientRect, PPI, i);
    if PtInRect(PR, APoint) then
    begin
      p := i;
      Break;
    end;
  end;
  if p < 0 then Exit;
  Result.Panel := p;
  x  := APoint.X - PR.Left;
  y  := APoint.Y - PR.Top;
  PW := PR.Right - PR.Left;
  CalcLayout(Rect(0, 0, PW, PR.Bottom - PR.Top), PPI, HeaderH, WeekdayH, WkNumW, ColW, RowH,
    GridRect);
  ArrowW := HeaderH;

  if (HeaderH > 0) and (y >= 0) and (y < HeaderH) then
  begin
    { An arrow only where one is drawn: the first panel's back, the top row's last panel's
      on. Elsewhere the band is title. }
    if x < ArrowW then
    begin
      if p = 0 then Result.Part := cpTitleBtn else Result.Part := cpTitle;
      Exit;
    end;
    if x >= PW - ArrowW then
    begin
      if p = FMonthColumns - 1 then
      begin
        Result.Part := cpTitleBtn;
        Result.ToNext := True;
      end
      else
        Result.Part := cpTitle;
      Exit;
    end;
    Result.Part := cpTitle;
    if not AMeasure then Exit;
    { The SAME string RenderTo draws, from the SAME name source -- measuring the locale's
      八月 while the renderer drew 'August' would put the month/year split at the wrong
      pixel, which is the exact drift this measure exists to prevent. }
    TitleText  := PanelTitle(p);
    S          := CurrentStyle;
    TitleStyle := PartStyle('TyCalendarTitle', '', [tysNormal]);
    if TitleStyle.FontSize <= 0 then TitleStyle.FontSize := ResolveFontSize(S);
    SpacePos := Pos(' ', TitleText);
    if SpacePos > 0 then
    begin
      MonthPart := Copy(TitleText, 1, SpacePos - 1);
      Bmp := TBGRABitmap.Create(1, 1);
      try
        TyConfigureTextFont(Bmp, TitleStyle.FontName, ResolveFontSize(TitleStyle),
          S.FontWeight, PPI);
        FullW  := Bmp.TextSize(TitleText).cx;
        MonthW := Bmp.TextSize(MonthPart).cx;
      finally
        Bmp.Free;
      end;
      TitleW    := PW - 2 * ArrowW;
      TitleLeft := ArrowW + (TitleW - FullW) div 2;    // taCenter, as RenderTo draws it
      if (x >= TitleLeft) and (x < TitleLeft + FullW) then
      begin
        if x < TitleLeft + MonthW then
          Result.Part := cpTitleMonth
        else
          Result.Part := cpTitleYear;
      end;
    end;
    Exit;
  end;

  { The week-number column runs beside the day rows only -- the strip beside the
    weekday-name row is the '#' caption, which is chrome, not a week number. }
  if (WkNumW > 0) and (x >= 0) and (x < WkNumW) and
     (y >= GridRect.Top) and (y < GridRect.Bottom) then
  begin
    Result.Part := cpWeekNumber;
    Exit;
  end;

  i := TyCalendarHitCell(GridRect, 7, FWeeksInView, x, y);
  if i < 0 then Exit;
  d := PanelStart(p) + i;
  if not PanelShows(p, d) then Exit;   // a blank spill cell
  Result.Part := cpDate;
  Result.Cell := i;
  Result.Date := DateOf(d);
end;

function TTyCustomCalendar.DateAt(APoint: TPoint; out ADate: TDateTime): Boolean;
var
  h: TTyCalendarHitInfo;
begin
  ADate := 0;
  if FViewMode <> cvmDays then Exit(False);
  h := DoHitInfo(APoint, False);
  Result := h.Part = cpDate;
  if Result then ADate := h.Date;
end;

function TTyCustomCalendar.DayItemRect(ADate: TDateTime): TRect;
var
  p, idx, PPI: Integer;
  HeaderH, WeekdayH, WkNumW, ColW, RowH: Integer;
  PR, G: TRect;
  d: TDateTime;
begin
  Result := Rect(0, 0, 0, 0);
  if FViewMode <> cvmDays then Exit;
  PPI := Font.PixelsPerInch;
  d := DateOf(ADate);
  for p := 0 to PanelCount - 1 do
  begin
    idx := Trunc(d - PanelStart(p));
    if (idx < 0) or (idx >= 7 * FWeeksInView) or not PanelShows(p, d) then Continue;
    PR := PanelRect(ClientRect, PPI, p);
    CalcLayout(Rect(0, 0, PR.Right - PR.Left, PR.Bottom - PR.Top), PPI,
      HeaderH, WeekdayH, WkNumW, ColW, RowH, G);
    Result := Rect(
      PR.Left + G.Left + (idx mod 7) * ColW,
      PR.Top  + G.Top  + (idx div 7) * RowH,
      PR.Left + G.Left + (idx mod 7 + 1) * ColW,
      PR.Top  + G.Top  + (idx div 7 + 1) * RowH);
    Exit;
  end;
end;

procedure TTyCustomCalendar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  h: TTyCalendarHitInfo;
  ArrowW, cellIdx: Integer;
  W: Integer;
  CellY, CellM, dummy, py, pm: Word;
  // drill-down
  HdrH4, ColW4, RowH4: Integer;
  GridRect4: TRect;
  DS, CentStart, cellYear, cellMonth, cellDecade: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  { every press starts afresh: a drag a lost capture or a lost button-up left behind does not
    carry over to a press that is not on a day }
  FDragSelecting := False;
  if Button <> mbLeft then Exit;

  W := ClientWidth;

  // Handle non-Days views
  if FViewMode <> cvmDays then
  begin
    CalcLayout4x3(ClientRect, Font.PixelsPerInch, HdrH4, ColW4, RowH4, GridRect4);
    ArrowW := HdrH4;

    { The whole band is gone when dsShowHeadings is out; skip its three hit-tests
      rather than let them match at y=0 against a zero-height rect. }
    if HdrH4 > 0 then
    begin
      // Left arrow.  Routed through SetViewMonth (not a raw FViewYear write) so the
      // year move announces itself through OnYearChanged like every other one does.
      if (X >= 0) and (X < ArrowW) and (Y >= 0) and (Y < HdrH4) then
      begin
        case FViewMode of
          cvmMonths:  SetViewMonth(FViewYear - 1,   FViewMonth);   // ∓1 year
          cvmYears:   SetViewMonth(FViewYear - 10,  FViewMonth);   // ∓10 years (decade)
          cvmDecades: SetViewMonth(FViewYear - 100, FViewMonth);   // ∓100 years (century)
        end;
        Exit;
      end;

      // Right arrow
      if (X >= W - ArrowW) and (X < W) and (Y >= 0) and (Y < HdrH4) then
      begin
        case FViewMode of
          cvmMonths:  SetViewMonth(FViewYear + 1,   FViewMonth);
          cvmYears:   SetViewMonth(FViewYear + 10,  FViewMonth);
          cvmDecades: SetViewMonth(FViewYear + 100, FViewMonth);
        end;
        Exit;
      end;

      // Title click: zoom out another level
      if (X >= ArrowW) and (X < W - ArrowW) and (Y >= 0) and (Y < HdrH4) then
      begin
        ChangeViewMode(TyCalendarZoomOut(FViewMode));
        Exit;
      end;
    end;

    // Grid cell click: pick and zoom in
    cellIdx := TyCalendarHitCell(GridRect4, 4, 3, X, Y);
    if cellIdx < 0 then Exit;

    case FViewMode of
      { All three go through SetViewMonth rather than writing FViewYear/FViewMonth by
        hand: drilling in IS a view move, and a host listening for "which month are we
        looking at now" must not have to special-case the way the user got there. }
      cvmMonths:
        begin
          // Pick the month; zoom to Days of that month
          cellMonth  := cellIdx + 1;   // 1..12
          SetViewMonth(FViewYear, cellMonth);
          ChangeViewMode(TyCalendarZoomIn(FViewMode));
        end;
      cvmYears:
        begin
          // Pick the year (spill layout: cell 0 = DS-1)
          DS       := TyDecadeStart(FViewYear);
          cellYear := DS - 1 + cellIdx;
          SetViewMonth(cellYear, FViewMonth);
          ChangeViewMode(TyCalendarZoomIn(FViewMode));
        end;
      cvmDecades:
        begin
          // Pick a decade (spill layout: cell 0 = CentStart-10)
          CentStart   := (Integer(FViewYear) div 100) * 100;
          cellDecade  := CentStart - 10 + cellIdx * 10;
          SetViewMonth(cellDecade, FViewMonth);   // that decade's start year
          ChangeViewMode(TyCalendarZoomIn(FViewMode));
        end;
    end;
    Exit;
  end;

  // === Days view ===
  h := DoHitInfo(Point(X, Y), False);
  case h.Part of
    cpTitleBtn:
      begin
        { The arrows turn the whole block of months shown, as Windows' month calendar does
          (VCL TMonthCalendar): with one panel that is the month it always was. }
        if h.ToNext then
          SetViewMonth(FViewYear, Integer(FViewMonth) + PanelCount)
        else
          SetViewMonth(FViewYear, Integer(FViewMonth) - PanelCount);
        Exit;
      end;
    cpTitle, cpTitleMonth, cpTitleYear:
      begin
        // Title click in Days view: zoom out to Months
        ChangeViewMode(TyCalendarZoomOut(FViewMode));
        Exit;
      end;
    cpDate: ;
  else
    Exit;
  end;

  DecodeDate(h.Date, CellY, CellM, dummy);
  PanelMonth(h.Panel, py, pm);

  { A spill-over day (a greyed cell from the previous/next month) used to be dropped
    on the floor: the click did nothing and nothing said why. LCL pages to that day's
    month instead, and only refuses when dsNoMonthChange is IN DisplaySettings -- which
    it is not by default (calendar.pp:46). So the default here now matches: the click
    selects the day and SelectDate re-anchors the view onto its month.
    BEHAVIOUR CHANGE: pass dsNoMonthChange to get the old refusal back. }
  if ((CellM <> pm) or (CellY <> py)) and (dsNoMonthChange in FDisplaySettings) then Exit;
  if not TyCalendarInRange(h.Date, FMinDate, FMaxDate) then Exit;
  if FReadOnly then Exit;
  { #458: smNone shows the days; a click picks nothing, and accepts nothing. }
  if FSelectionMode = smNone then Exit;

  { SelectDate is the single writer: it re-anchors the view, fires the per-component
    events and OnChange, and no-ops when the date did not move. Duplicating that here
    is what let the mouse path drift away from the keyboard path in the first place.
    DayPicked goes through it, and adds what the selection mode does with the day. }
  DayPicked(h.Date, Shift);
  { #458: a press in smRange starts a run the drag carries on }
  FDragSelecting := FSelectionMode = smRange;

  // A day-cell click is a definitive-select gesture: always fire OnAccept
  // (even when the date didn't change, the user confirmed this date).
  if Assigned(FOnAccept) then FOnAccept(Self);
end;

procedure TTyCustomCalendar.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  h: TTyCalendarHitInfo;
  py, pm, dy, dm, dd: Word;
begin
  inherited MouseMove(Shift, X, Y);
  h := DoHitInfo(Point(X, Y), False);
  if h.Part = cpDate then
    SetHot(h.Panel, h.Cell)
  else
    SetHot(-1, -1);
  { No button held: the button-up went elsewhere, and the drag is over (TrackBar, #147). }
  if FDragSelecting and not (ssLeft in Shift) then FDragSelecting := False;
  { #458: dragging across the days moves the far end of the run }
  if FDragSelecting and (FViewMode = cvmDays) and (h.Part = cpDate)
     and not FReadOnly and TyCalendarInRange(h.Date, FMinDate, FMaxDate)
     and (DateOf(h.Date) <> DateOf(FDate)) then
  begin
    { A spill-over day: dsNoMonthChange refuses it to a drag as it does to a click. }
    PanelMonth(h.Panel, py, pm);
    DecodeDate(h.Date, dy, dm, dd);
    if ((dy <> py) or (dm <> pm)) and (dsNoMonthChange in FDisplaySettings) then Exit;
    { The run reaches the spill-over day where it is; the view stays where it is. Paging it
      would move the grid under the pointer, and every further move would land on a day
      weeks on. }
    FNoViewMove := True;
    try
      DayPicked(h.Date, [ssShift]);
    finally
      FNoViewMove := False;
    end;
  end;
end;

procedure TTyCustomCalendar.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  FDragSelecting := False;
  inherited MouseUp(Button, Shift, X, Y);
end;

{ The capture taken away mid-drag -- a dialog opened from a handler, a switch to another
  window -- means the button-up goes elsewhere, so the drag ends here (TrackBar, #147). LCL
  lets go of the capture just before MouseUp as well, which ends a drag the same way. }
procedure TTyCustomCalendar.CaptureChanged;
begin
  inherited CaptureChanged;
  FDragSelecting := False;
end;

procedure TTyCustomCalendar.MouseLeave;
begin
  inherited MouseLeave;
  SetHot(-1, -1);
end;

procedure TTyCustomCalendar.DoEnter;
begin
  inherited DoEnter;
  Invalidate;   // the keyboard's day is told it has the focus (cisFocused)
end;

procedure TTyCustomCalendar.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TTyCustomCalendar.KeyMonth(out AYear, AMonth: Word);
var
  dy, dm, dd: Word;
  p: Integer;
begin
  DecodeDate(FDate, dy, dm, dd);
  for p := 0 to PanelCount - 1 do
  begin
    PanelMonth(p, AYear, AMonth);
    if (AYear = dy) and (AMonth = dm) then Exit;
  end;
  PanelMonth(0, AYear, AMonth);
end;

procedure TTyCustomCalendar.KeyDown(var Key: Word; Shift: TShiftState);
var
  curDate, newDate: TDateTime;
  dy, dm, dd: Word;
  nm, ny: Integer;
  maxd: Byte;
  Grid: TTyDateGrid;
  i: Integer;
  firstDay, lastDay: TDateTime;
  gy, gm, gd, ky, km: Word;
  before: TTyCalendarDateArray;
begin
  inherited KeyDown(Key, Shift);
  if FReadOnly then Exit;

  { #458: smNone selects nothing from the keyboard either; Page Up / Page Down still page. }
  if FSelectionMode = smNone then
  begin
    case Key of
      VK_PRIOR: begin SetViewMonth(FViewYear, Integer(FViewMonth) - PanelCount); Key := 0; end;
      VK_NEXT:  begin SetViewMonth(FViewYear, Integer(FViewMonth) + PanelCount); Key := 0; end;
    end;
    Exit;
  end;
  { #458: in smMultiple, Space turns the keyboard's day on or off }
  if (Key = VK_SPACE) and (FSelectionMode = smMultiple) and (FViewMode = cvmDays) then
  begin
    before := SelectionSnapshot;
    MultiToggle(FDate);
    SelectionChangedSince(before);
    Key := 0;
    Exit;
  end;

  curDate := DateOf(FDate);
  newDate := curDate;

  { #180: in the months, years and decades views the arrows walk that grid -- four across, three
    down -- a month, a year or a decade at a time. They moved the day underneath it. }
  if (FViewMode <> cvmDays) and ((Key = VK_LEFT) or (Key = VK_RIGHT) or (Key = VK_UP)
     or (Key = VK_DOWN)) then
  begin
    case Key of
      VK_LEFT:  i := -1;
      VK_RIGHT: i := 1;
      VK_UP:    i := -4;
    else        i := 4;
    end;
    case FViewMode of
      cvmMonths: newDate := IncMonth(curDate, i);
      cvmYears:  newDate := IncYear(curDate, i);
    else         newDate := IncYear(curDate, 10 * i);
    end;
    KeyMoveTo(TyCalendarClampDate(newDate, FMinDate, FMaxDate), []);
    Key := 0;
    Exit;
  end;

  case Key of

    VK_LEFT:
      begin
        newDate := IncDay(curDate, -1);
        newDate := TyCalendarClampDate(newDate, FMinDate, FMaxDate);
        KeyMoveTo(newDate, Shift);
        Key := 0;
      end;

    VK_RIGHT:
      begin
        newDate := IncDay(curDate, 1);
        newDate := TyCalendarClampDate(newDate, FMinDate, FMaxDate);
        KeyMoveTo(newDate, Shift);
        Key := 0;
      end;

    VK_UP:
      begin
        newDate := IncDay(curDate, -7);
        newDate := TyCalendarClampDate(newDate, FMinDate, FMaxDate);
        KeyMoveTo(newDate, Shift);
        Key := 0;
      end;

    VK_DOWN:
      begin
        newDate := IncDay(curDate, 7);
        newDate := TyCalendarClampDate(newDate, FMinDate, FMaxDate);
        KeyMoveTo(newDate, Shift);
        Key := 0;
      end;

    VK_PRIOR:  // PageUp = previous month
      begin
        // Compute target date directly; let SelectDate set the view (no flicker).
        DecodeDate(curDate, dy, dm, dd);
        nm := Integer(dm) - 1;
        ny := Integer(dy);
        if nm < 1 then begin Dec(ny); Inc(nm, 12); end;
        maxd := MonthDays[IsLeapYear(ny), nm];
        if dd > maxd then dd := maxd;
        newDate := TyCalendarClampDate(EncodeDate(ny, nm, dd), FMinDate, FMaxDate);
        KeyMoveTo(newDate, Shift);
        Key := 0;
      end;

    VK_NEXT:  // PageDown = next month
      begin
        // Compute target date directly; let SelectDate set the view (no flicker).
        DecodeDate(curDate, dy, dm, dd);
        nm := Integer(dm) + 1;
        ny := Integer(dy);
        if nm > 12 then begin Inc(ny); Dec(nm, 12); end;
        maxd := MonthDays[IsLeapYear(ny), nm];
        if dd > maxd then dd := maxd;
        newDate := TyCalendarClampDate(EncodeDate(ny, nm, dd), FMinDate, FMaxDate);
        KeyMoveTo(newDate, Shift);
        Key := 0;
      end;

    VK_HOME:
      begin
        // First enabled day of the view month
        KeyMonth(ky, km);
        Grid     := TyCalendarMonthGrid(ky, km, FFirstDayOfWeek);
        firstDay := 0;
        for i := 0 to 41 do
        begin
          DecodeDate(Grid[i], gy, gm, gd);
          if (gm = km) and (gy = ky) and
             TyCalendarInRange(Grid[i], FMinDate, FMaxDate) then
          begin
            firstDay := Grid[i];
            Break;
          end;
        end;
        if firstDay <> 0 then KeyMoveTo(firstDay, Shift);
        Key := 0;
      end;

    VK_END:
      begin
        // Last enabled day of the view month
        KeyMonth(ky, km);
        Grid    := TyCalendarMonthGrid(ky, km, FFirstDayOfWeek);
        lastDay := 0;
        for i := 41 downto 0 do
        begin
          DecodeDate(Grid[i], gy, gm, gd);
          if (gm = km) and (gy = ky) and
             TyCalendarInRange(Grid[i], FMinDate, FMaxDate) then
          begin
            lastDay := Grid[i];
            Break;
          end;
        end;
        if lastDay <> 0 then KeyMoveTo(lastDay, Shift);
        Key := 0;
      end;

    VK_RETURN, VK_SPACE:
      begin
        // Accept: fire OnAccept (for a popup to commit+close).
        // Do NOT re-fire OnChange here — the date was already changed (and
        // OnChange already fired) by the arrow-navigation that got here.
        // (ReadOnly is already guarded at the top of KeyDown.)
        if Assigned(FOnAccept) then FOnAccept(Self);
        Key := 0;
      end;

  end;
end;

{ Reads the OS's "first day of week" once, at unit start, into TyLocaleFirstDayOfWeek.
  Win32 API and not a widgetset call, so the gate is WINDOWS, not LCLWin32. Elsewhere
  the seeded wdSunday stands: the RTL exposes no first-day-of-week and inventing one
  from the language would be a guess, so a host on those platforms sets the variable. }
procedure TyInitLocaleFirstDayOfWeek;
{$IFDEF WINDOWS}
var
  Buf: array[0..7] of WideChar;
  v: Integer;
{$ENDIF}
begin
{$IFDEF WINDOWS}
  { LOCALE_IFIRSTDAYOFWEEK is 0 = Monday .. 6 = Sunday -- a different origin from
    TTyWeekDay's 0 = Sunday, hence the rotation rather than a straight cast. }
  if GetLocaleInfoW(LOCALE_USER_DEFAULT, LOCALE_IFIRSTDAYOFWEEK, @Buf[0], Length(Buf)) > 0 then
  begin
    v := StrToIntDef(string(WideString(PWideChar(@Buf[0]))), -1);
    if (v >= 0) and (v <= 6) then
      TyLocaleFirstDayOfWeek := TTyWeekDay((v + 1) mod 7);
  end;
{$ENDIF}
end;

initialization
  TyInitLocaleFirstDayOfWeek;

end.
