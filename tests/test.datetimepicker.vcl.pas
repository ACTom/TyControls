unit test.datetimepicker.vcl;
{$mode objfpc}{$H+}

{ TTyDateTimePicker's VCL-replacement batch: the time drop-down and the minute step (#460), typing
  a whole date and the drop-down's edge (#461). The drop-down itself needs a screen, so -- as the
  calendar's tests do -- the picker's half of it is driven headlessly: the wheel is created and
  seeded the way opening does it, and its OK / Cancel are pressed through the wheel. }

interface

uses
  Classes, SysUtils, Types, DateUtils, Graphics, Forms, Controls, LCLType, LazUTF8,
  fpcunit, testregistry, BGRABitmap,
  tyControls.Types, tyControls.Controller, tyControls.Painter, tyControls.Base,
  tyControls.StrConsts,
  tyControls.DateTimePicker, tyControls.TimeWheel;

type
  TDtpVclProbe = class(TTyDateTimePicker)
  public
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure Type_(const AText: string);
    procedure Leave;
    procedure Step(ADelta: Integer);
    procedure Render;
    function  Shown: string;
    procedure MakeWheel;
    function  DropRight: Boolean;
    procedure Down(X, Y: Integer);
  end;

  TWheelProbe = class(TTyTimeWheel)
  public
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure Down(X, Y: Integer);
    procedure Up(X, Y: Integer);
    function  Wheel(ADelta: Integer; X, Y: Integer): Boolean;
  end;

  { #461: the drop-down's edge. }
  TDateTimeDropAlignTest = class(TTestCase)
  published
    procedure TheEdgeTable;
    procedure ThePickerAsksItsCalAlignment;
  end;

  { #460: the minute step, and the wheel. }
  TDateTimeMinuteStepTest = class(TTestCase)
  private
    FPicker: TDtpVclProbe;
    FForm: TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure StepMinuteGoesToTheGrid;
    procedure TheMinuteFieldStepsByTheIncrement;
    procedure TheIncrementStaysInsideOneToThirty;
    procedure OtherFieldsStepByOne;
  end;

  TTimeDropDownTest = class(TTestCase)
  private
    FForm: TForm;
    FPicker: TDtpVclProbe;
    FChanges, FAccepts, FCancels: Integer;
    procedure Changed(Sender: TObject);
    procedure Accepted(Sender: TObject);
    procedure Cancelled(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ATimeFieldSpinsUnlessAskedToDrop;
    procedure TheColumnsFollowTheFormat;
    procedure TheWheelStartsOnTheValue;
    procedure OkTakesTheTimeAndKeepsTheDay;
    procedure CancelChangesNothing;
    procedure TheMinuteColumnHasTheIncrementsValues;
    procedure TheHourColumnOfTwelveKeepsTheMeridiem;
    procedure AmPmStopsAtItsEnds;
    procedure TheKeysWorkTheWheel;
    procedure AClickBringsARowIntoTheBand;
    procedure AButtonActsWhenReleasedOverIt;
    procedure TheMouseWheelTurnsTheColumnUnderIt;
    procedure ItFitsItsTextAtEveryScale;
    procedure AMirroredPickerDropsAMirroredWheel;
  end;

  { #461: typing a whole date. }
  TDateTimeParseInputTest = class(TTestCase)
  private
    FForm: TForm;
    FPicker: TDtpVclProbe;
    FChanges: Integer;
    FHeard: string;
    FAnswer: TDateTime;
    FAllow: Boolean;
    procedure Changed(Sender: TObject);
    procedure UserInput(Sender: TObject; const UserString: string;
      var DateAndTime: TDateTime; var AllowChange: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure F2DoesNothingWithoutParseInput;
    procedure F2OpensTheTextForTyping;
    procedure TheFieldsOwnFormatParses;
    procedure TheApplicationParsesWhatItWants;
    procedure ARefusalKeepsTheValueAndTheText;
    procedure EscapeGivesUpTheText;
    procedure LeavingTheFieldGivesUpUnparsedText;
    procedure ADateFieldKeepsItsTime;
    procedure ATimeFieldKeepsItsDay;
    procedure BackspaceEditsTheText;
    procedure ALetterStartsTypingAndNNoLongerEmpties;
    procedure ReadOnlyTypesNothing;
    procedure TheNamesTheFieldShowsParse;
  end;

implementation

{ TDtpVclProbe }

procedure TDtpVclProbe.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

procedure TDtpVclProbe.Type_(const AText: string);
var
  p: PChar;
  n: Integer;
  ch: TUTF8Char;
begin
  p := PChar(AText);
  while p^ <> #0 do
  begin
    n := UTF8CodepointSize(p);
    ch := Copy(p, 1, n);
    UTF8KeyPress(ch);
    Inc(p, n);
  end;
end;

procedure TDtpVclProbe.Leave;
begin
  DoExit;
end;

procedure TDtpVclProbe.Step(ADelta: Integer);
begin
  StepActiveSeg(ADelta);
end;

procedure TDtpVclProbe.Render;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.SetSize(Width, Height);
    RenderTo(bmp.Canvas, Rect(0, 0, Width, Height), 96);
  finally
    bmp.Free;
  end;
end;

function TDtpVclProbe.Shown: string;
begin
  Render;
  Result := PaintedText;
end;

procedure TDtpVclProbe.MakeWheel;
begin
  EnsureTimePopup;
  SeedTimeWheel;
end;

function TDtpVclProbe.DropRight: Boolean;
begin
  Result := DropDownRightAligned;
end;

procedure TDtpVclProbe.Down(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

{ TWheelProbe }

procedure TWheelProbe.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

procedure TWheelProbe.Down(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TWheelProbe.Up(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

function TWheelProbe.Wheel(ADelta: Integer; X, Y: Integer): Boolean;
begin
  Result := DoMouseWheel([], ADelta, Point(X, Y));
end;

{ TDateTimeDropAlignTest }

procedure TDateTimeDropAlignTest.TheEdgeTable;
begin
  AssertFalse('left, left to right', TyDTDropRightAligned(dtaLeft, False));
  AssertFalse('left stays left when mirrored', TyDTDropRightAligned(dtaLeft, True));
  AssertTrue('right', TyDTDropRightAligned(dtaRight, False));
  AssertTrue('right, mirrored', TyDTDropRightAligned(dtaRight, True));
  AssertFalse('default reads from the left', TyDTDropRightAligned(dtaDefault, False));
  AssertTrue('default reads from the right when mirrored', TyDTDropRightAligned(dtaDefault, True));
end;

procedure TDateTimeDropAlignTest.ThePickerAsksItsCalAlignment;
var
  p: TDtpVclProbe;
begin
  p := TDtpVclProbe.Create(nil);
  try
    AssertEquals('dtaDefault by default', Ord(dtaDefault), Ord(p.CalAlignment));
    AssertFalse('so from the left', p.DropRight);
    p.CalAlignment := dtaRight;
    AssertTrue('dtaRight', p.DropRight);
    p.CalAlignment := dtaDefault;
    p.BiDiMode := bdRightToLeft;
    AssertTrue('default, mirrored', p.DropRight);
    p.CalAlignment := dtaLeft;
    AssertFalse('left wins over the mirroring', p.DropRight);
  finally
    p.Free;
  end;
end;

{ TDateTimeMinuteStepTest }

procedure TDateTimeMinuteStepTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FPicker := TDtpVclProbe.Create(FForm);
  FPicker.Parent := FForm;
  FPicker.Kind := dtkTime;
  FPicker.TimeFormat := 'hh:nn';
  FPicker.DateTime := EncodeDateTime(2026, 12, 9, 10, 7, 0, 0);
end;

procedure TDateTimeMinuteStepTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TDateTimeMinuteStepTest.StepMinuteGoesToTheGrid;
begin
  AssertEquals('7 up to 15', 15, TyStepMinute(7, 15, 1));
  AssertEquals('15 up to 30', 30, TyStepMinute(15, 15, 1));
  AssertEquals('50 up goes round to 0', 0, TyStepMinute(50, 15, 1));
  AssertEquals('7 down to 0', 0, TyStepMinute(7, 15, -1));
  AssertEquals('15 down to 0', 0, TyStepMinute(15, 15, -1));
  AssertEquals('0 down goes round to 45', 45, TyStepMinute(0, 15, -1));
  AssertEquals('two steps', 30, TyStepMinute(7, 15, 2));
  AssertEquals('a step of 7 ends on 56', 0, TyStepMinute(56, 7, 1));
  AssertEquals('and comes back to it', 56, TyStepMinute(0, 7, -1));
  AssertEquals('a step of 1', 0, TyStepMinute(59, 1, 1));
  AssertEquals('a step of 1 down', 59, TyStepMinute(0, 1, -1));
end;

procedure TDateTimeMinuteStepTest.TheMinuteFieldStepsByTheIncrement;
begin
  FPicker.MinuteIncrement := 15;
  FPicker.Key(VK_RIGHT);   // to the minutes
  FPicker.Key(VK_UP);
  AssertEquals('10:07 up is 10:15', EncodeDateTime(2026, 12, 9, 10, 15, 0, 0),
    FPicker.DateTime, 1e-9);
  FPicker.Key(VK_UP);
  FPicker.Key(VK_UP);
  FPicker.Key(VK_UP);
  AssertEquals('round to :00, the hour stays', EncodeDateTime(2026, 12, 9, 10, 0, 0, 0),
    FPicker.DateTime, 1e-9);
  FPicker.Key(VK_DOWN);
  AssertEquals('down to :45', EncodeDateTime(2026, 12, 9, 10, 45, 0, 0), FPicker.DateTime, 1e-9);
end;

procedure TDateTimeMinuteStepTest.TheIncrementStaysInsideOneToThirty;
begin
  FPicker.MinuteIncrement := 0;
  AssertEquals('at least 1', 1, FPicker.MinuteIncrement);
  FPicker.MinuteIncrement := 45;
  AssertEquals('at most 30', 30, FPicker.MinuteIncrement);
end;

procedure TDateTimeMinuteStepTest.OtherFieldsStepByOne;
begin
  FPicker.MinuteIncrement := 15;
  FPicker.Key(VK_UP);   // the hours
  AssertEquals('the hour steps one', EncodeDateTime(2026, 12, 9, 11, 7, 0, 0),
    FPicker.DateTime, 1e-9);
end;

{ TTimeDropDownTest }

procedure TTimeDropDownTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FPicker := TDtpVclProbe.Create(FForm);
  FPicker.Parent := FForm;
  FPicker.Kind := dtkTime;
  FPicker.TimeFormat := 'hh:nn:ss';
  FPicker.TimeDropDown := True;
  FPicker.DateTime := EncodeDateTime(2026, 12, 9, 14, 37, 20, 0);
  FPicker.OnChange := @Changed;
  FChanges := 0;
  FAccepts := 0;
  FCancels := 0;
end;

procedure TTimeDropDownTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TTimeDropDownTest.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TTimeDropDownTest.Accepted(Sender: TObject);
begin
  Inc(FAccepts);
end;

procedure TTimeDropDownTest.Cancelled(Sender: TObject);
begin
  Inc(FCancels);
end;

procedure TTimeDropDownTest.ATimeFieldSpinsUnlessAskedToDrop;
var
  r: TRect;
  spinW: Integer;
begin
  FPicker.SetBounds(0, 0, 160, 28);
  FPicker.TimeDropDown := False;
  FPicker.Render;
  r := FPicker.PaintedRects.ButtonUp;
  FPicker.Down((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertEquals('the up half spins the hour', 15, HourOf(FPicker.DateTime));
  FPicker.Key(VK_F4);
  AssertFalse('F4 drops nothing', FPicker.DroppedDown);
  AssertNull('no wheel was made', FPicker.TimeWheel);
  spinW := FPicker.PaintedRects.Button.Right - FPicker.PaintedRects.Button.Left;
  FPicker.TimeDropDown := True;
  FPicker.Render;
  AssertTrue('a drop field''s button column, wider than the spin pair''s',
    FPicker.PaintedRects.Button.Right - FPicker.PaintedRects.Button.Left > spinW);
  r := FPicker.PaintedRects.ButtonUp;
  FPicker.Down((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertEquals('a drop button: the press spins nothing', 15, HourOf(FPicker.DateTime));
end;

procedure TTimeDropDownTest.TheColumnsFollowTheFormat;
var
  c: TTyTimeWheelColumns;
begin
  FPicker.MakeWheel;
  c := FPicker.TimeWheel.Columns;
  AssertEquals('hh:nn:ss: three', 3, Length(c));
  AssertEquals('hours', Ord(twcHour), Ord(c[0]));
  AssertEquals('seconds last', Ord(twcSecond), Ord(c[2]));
  FPicker.TimeFormat := 'AM/PM hh:nn';
  FPicker.MakeWheel;
  c := FPicker.TimeWheel.Columns;
  AssertEquals('AM/PM hh:nn: three', 3, Length(c));
  AssertEquals('AM/PM where the format has it', Ord(twcAMPM), Ord(c[0]));
  AssertEquals('as the format writes it', 'PM', FPicker.TimeWheel.ValueText(0, 1));
  FPicker.TimeFormat := 'h:nn am/pm';
  FPicker.MakeWheel;
  AssertEquals('lower case', 'am', FPicker.TimeWheel.ValueText(2, 0));
  AssertEquals('a twelve-hour clock', 12, FPicker.TimeWheel.ValueCount(0));
end;

procedure TTimeDropDownTest.TheWheelStartsOnTheValue;
var
  w: TTyTimeWheel;
begin
  FPicker.MakeWheel;
  w := FPicker.TimeWheel;
  AssertEquals('hour 14', 14, w.ValueIndex(0));
  AssertEquals('minute 37', 37, w.ValueIndex(1));
  AssertEquals('second 20', 20, w.ValueIndex(2));
  FPicker.MinuteIncrement := 15;
  FPicker.MakeWheel;
  AssertEquals('37 on a 15-minute grid sits on 30', '30', w.ValueText(1, w.ValueIndex(1)));
end;

procedure TTimeDropDownTest.OkTakesTheTimeAndKeepsTheDay;
begin
  FPicker.MakeWheel;
  FPicker.TimeWheel.StepColumn(0, 1);
  FPicker.TimeWheel.StepColumn(1, -7);
  FPicker.TimeWheel.Accept;
  AssertEquals('15:30:20, the same day', EncodeDateTime(2026, 12, 9, 15, 30, 20, 0),
    FPicker.DateTime, 1e-9);
  AssertEquals('one change', 1, FChanges);
end;

procedure TTimeDropDownTest.CancelChangesNothing;
begin
  FPicker.MakeWheel;
  FPicker.TimeWheel.StepColumn(0, 3);
  FPicker.TimeWheel.Cancel;
  AssertEquals('as it was', EncodeDateTime(2026, 12, 9, 14, 37, 20, 0), FPicker.DateTime, 1e-9);
  AssertEquals('no change', 0, FChanges);
end;

procedure TTimeDropDownTest.TheMinuteColumnHasTheIncrementsValues;
var
  w: TTyTimeWheel;
begin
  w := TTyTimeWheel.Create(nil);
  try
    w.MinuteIncrement := 15;
    AssertEquals('00 15 30 45', 4, w.ValueCount(1));
    AssertEquals('the last', '45', w.ValueText(1, 3));
    w.MinuteIncrement := 7;
    AssertEquals('0..56 by 7', 9, w.ValueCount(1));
    w.LeadingZeros := False;
    w.Time := EncodeTime(9, 0, 0, 0);
    AssertEquals('an unpadded hour', '9', w.ValueText(0, w.ValueIndex(0)));
    AssertEquals('the minutes stay padded', '07', w.ValueText(1, 1));
  finally
    w.Free;
  end;
end;

procedure TTimeDropDownTest.TheHourColumnOfTwelveKeepsTheMeridiem;
var
  w: TTyTimeWheel;
begin
  w := TTyTimeWheel.Create(nil);
  try
    w.SetColumns([twcHour, twcMinute, twcAMPM]);
    w.Time := EncodeTime(23, 15, 0, 0);
    AssertEquals('11 PM shows 11', '11', w.ValueText(0, w.ValueIndex(0)));
    w.StepColumn(0, 1);
    AssertEquals('the hour turns to 12, still PM: noon', 12, HourOf(w.Time));
    AssertEquals('shown as 12', '12', w.ValueText(0, w.ValueIndex(0)));
    w.StepColumn(2, -1);
    AssertEquals('AM takes twelve off', 0, HourOf(w.Time));
  finally
    w.Free;
  end;
end;

procedure TTimeDropDownTest.AmPmStopsAtItsEnds;
var
  w: TTyTimeWheel;
begin
  w := TTyTimeWheel.Create(nil);
  try
    w.SetColumns([twcHour, twcAMPM]);
    w.Time := EncodeTime(15, 0, 0, 0);
    w.StepColumn(1, 1);
    AssertEquals('past PM stays PM', 15, HourOf(w.Time));
    w.StepColumn(0, 9);
    AssertEquals('the hour goes round inside PM', 12, HourOf(w.Time));
  finally
    w.Free;
  end;
end;

procedure TTimeDropDownTest.TheKeysWorkTheWheel;
var
  w: TWheelProbe;
begin
  w := TWheelProbe.Create(nil);
  try
    w.SetColumns([twcHour, twcMinute]);
    w.Time := EncodeTime(10, 30, 0, 0);
    w.OnAccept := @Accepted;
    w.OnCancel := @Cancelled;
    w.Key(VK_DOWN);
    AssertEquals('Down: the next hour', 11, HourOf(w.Time));
    w.Key(VK_RIGHT);
    AssertEquals('Right: the minutes', 1, w.FocusColumn);
    w.Key(VK_UP);
    AssertEquals('Up: the minute before', 29, MinuteOf(w.Time));
    w.Key(VK_END);
    AssertEquals('End: 59', 59, MinuteOf(w.Time));
    w.Key(VK_HOME);
    AssertEquals('Home: 0', 0, MinuteOf(w.Time));
    w.Key(VK_NEXT);
    AssertEquals('Page Down: three on', 3, MinuteOf(w.Time));
    w.Key(VK_RIGHT);
    AssertEquals('Right from the last column: the first', 0, w.FocusColumn);
    w.Key(VK_RETURN);
    AssertEquals('Enter is OK', 1, FAccepts);
    w.Key(VK_ESCAPE);
    AssertEquals('Escape is Cancel', 1, FCancels);
  finally
    w.Free;
  end;
end;

procedure TTimeDropDownTest.AClickBringsARowIntoTheBand;
var
  w: TWheelProbe;
  L: TTyTimeWheelLayout;
  sz: TSize;
begin
  w := TWheelProbe.Create(nil);
  try
    w.Font.PixelsPerInch := 96;
    w.SetColumns([twcHour, twcMinute]);
    w.Time := EncodeTime(10, 30, 0, 0);
    sz := w.PreferredSize(96);
    w.SetBounds(0, 0, sz.cx, sz.cy);
    L := w.LayoutFor(Rect(0, 0, sz.cx, sz.cy), 96);
    { the top row of the minutes: three above the band }
    w.Down((L.Cols[1].Left + L.Cols[1].Right) div 2, L.Body.Top + L.RowH div 2);
    AssertEquals('27 comes into the band', 27, MinuteOf(w.Time));
    AssertEquals('and the minutes take the keys', 1, w.FocusColumn);
    w.Down((L.Cols[0].Left + L.Cols[0].Right) div 2, L.Body.Top + 5 * L.RowH + L.RowH div 2);
    AssertEquals('two below: noon', 12, HourOf(w.Time));
  finally
    w.Free;
  end;
end;

procedure TTimeDropDownTest.AButtonActsWhenReleasedOverIt;
var
  w: TWheelProbe;
  L: TTyTimeWheelLayout;
  sz: TSize;
  okC, cancelC: TPoint;
begin
  w := TWheelProbe.Create(nil);
  try
    w.Font.PixelsPerInch := 96;
    w.OnAccept := @Accepted;
    w.OnCancel := @Cancelled;
    sz := w.PreferredSize(96);
    w.SetBounds(0, 0, sz.cx, sz.cy);
    L := w.LayoutFor(Rect(0, 0, sz.cx, sz.cy), 96);
    okC := Point((L.Ok.Left + L.Ok.Right) div 2, (L.Ok.Top + L.Ok.Bottom) div 2);
    cancelC := Point((L.Cancel.Left + L.Cancel.Right) div 2,
      (L.Cancel.Top + L.Cancel.Bottom) div 2);
    AssertTrue('OK on the left', L.Ok.Right <= L.Cancel.Left);
    AssertTrue('below the rows', L.Ok.Top >= L.Body.Bottom);
    w.Down(okC.X, okC.Y);
    AssertEquals('nothing on the press', 0, FAccepts);
    w.Up(okC.X, okC.Y);
    AssertEquals('OK on the release', 1, FAccepts);
    w.Down(cancelC.X, cancelC.Y);
    w.Up(okC.X, okC.Y);
    AssertEquals('released elsewhere: nothing', 0, FCancels);
    AssertEquals('not even the other button', 1, FAccepts);
    w.Down(cancelC.X, cancelC.Y);
    w.Up(cancelC.X, cancelC.Y);
    AssertEquals('Cancel', 1, FCancels);
  finally
    w.Free;
  end;
end;

procedure TTimeDropDownTest.TheMouseWheelTurnsTheColumnUnderIt;
var
  w: TWheelProbe;
  L: TTyTimeWheelLayout;
  sz: TSize;
begin
  w := TWheelProbe.Create(nil);
  try
    w.Font.PixelsPerInch := 96;
    w.Time := EncodeTime(10, 30, 0, 0);
    sz := w.PreferredSize(96);
    w.SetBounds(0, 0, sz.cx, sz.cy);
    L := w.LayoutFor(Rect(0, 0, sz.cx, sz.cy), 96);
    AssertTrue('handled', w.Wheel(-120, (L.Cols[1].Left + L.Cols[1].Right) div 2, L.Body.Top + 5));
    AssertEquals('down brings the next minute', 31, MinuteOf(w.Time));
    AssertEquals('the hour stays', 10, HourOf(w.Time));
    w.Wheel(120, (L.Cols[0].Left + L.Cols[0].Right) div 2, L.Body.Top + 5);
    AssertEquals('up, over the hours: the hour before', 9, HourOf(w.Time));
  finally
    w.Free;
  end;
end;

procedure TTimeDropDownTest.ItFitsItsTextAtEveryScale;
{ Measured here with the theme's own cell font, not asked of the wheel: the column must hold
  the widest value at every scale -- a long meridiem, as some languages have, included. }
var
  w: TTyTimeWheel;
  ppi, i, j, fs, tw: Integer;
  sz: TSize;
  L: TTyTimeWheelLayout;
  st: TTyStyleSet;
  bmp: TBGRABitmap;
begin
  w := TTyTimeWheel.Create(nil);
  bmp := TBGRABitmap.Create(1, 1);
  try
    w.SetColumns([twcHour, twcMinute, twcSecond, twcAMPM]);
    w.AMText := 'Vormittag';
    w.PMText := 'Nachmittag';
    st := TyDefaultController.Model.ResolveStyle('TyCalendarCell', '', [tysSelected]);
    fs := st.FontSize;
    if fs <= 0 then fs := TyDefaultController.Model.ResolveStyle('TyCalendar', '', []).FontSize;
    if fs <= 0 then fs := TyFallbackFontSize;
    for ppi in [96, 120, 144, 168, 192] do
    begin
      w.Font.PixelsPerInch := ppi;
      sz := w.PreferredSize(ppi);
      L := w.LayoutFor(Rect(0, 0, sz.cx, sz.cy), ppi);
      TyConfigureTextFont(bmp, st.FontName, fs, 400, ppi);
      for i := 0 to High(L.Cols) do
        for j := 0 to w.ValueCount(i) - 1 do
        begin
          tw := bmp.TextSize(w.ValueText(i, j)).cx;
          AssertTrue(Format('%d ppi, column %d holds "%s" (%d in %d)',
            [ppi, i, w.ValueText(i, j), tw, L.Cols[i].Right - L.Cols[i].Left]),
            L.Cols[i].Right - L.Cols[i].Left >= tw);
        end;
      AssertTrue(Format('%d ppi: the long meridiem gets a wider column than the minutes', [ppi]),
        L.Cols[3].Right - L.Cols[3].Left > L.Cols[1].Right - L.Cols[1].Left);
      AssertTrue(Format('%d ppi: rows of a scaled height', [ppi]), L.RowH >= MulDiv(20, ppi, 96));
      AssertTrue(Format('%d ppi: the buttons fit under the rows', [ppi]),
        (L.Ok.Top >= L.Body.Bottom) and (L.Ok.Bottom <= sz.cy));
    end;
  finally
    bmp.Free;
    w.Free;
  end;
end;

procedure TTimeDropDownTest.AMirroredPickerDropsAMirroredWheel;
var
  f: TForm;
  p: TDtpVclProbe;
  L: TTyTimeWheelLayout;
  sz: TSize;
begin
  f := TForm.CreateNew(nil);
  try
    f.BiDiMode := bdRightToLeft;
    p := TDtpVclProbe.Create(f);
    p.Parent := f;
    p.Kind := dtkTime;
    p.TimeFormat := 'hh:nn';
    p.TimeDropDown := True;
    AssertTrue('setup: the picker reads right to left', p.IsRightToLeft);
    p.MakeWheel;
    AssertTrue('so does its wheel', p.TimeWheel.IsRightToLeft);
    sz := p.TimeWheel.PreferredSize(96);
    L := p.TimeWheel.LayoutFor(Rect(0, 0, sz.cx, sz.cy), 96);
    AssertTrue('the hours on the right, the minutes to their left',
      L.Cols[0].Left > L.Cols[1].Left);
  finally
    f.Free;
  end;
end;

{ TDateTimeParseInputTest }

procedure TDateTimeParseInputTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FPicker := TDtpVclProbe.Create(FForm);
  FPicker.Parent := FForm;
  FPicker.SetBounds(0, 0, 200, 24);
  FPicker.DateFormat := 'yyyy-mm-dd';
  FPicker.DateTime := EncodeDateTime(2026, 12, 9, 8, 30, 0, 0);
  FPicker.ParseInput := True;
  FPicker.OnChange := @Changed;
  FChanges := 0;
  FHeard := '';
  FAnswer := 0;
  FAllow := True;
end;

procedure TDateTimeParseInputTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TDateTimeParseInputTest.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TDateTimeParseInputTest.UserInput(Sender: TObject; const UserString: string;
  var DateAndTime: TDateTime; var AllowChange: Boolean);
begin
  FHeard := UserString;
  if FAnswer <> 0 then DateAndTime := FAnswer;
  AllowChange := FAllow;
end;

procedure TDateTimeParseInputTest.F2DoesNothingWithoutParseInput;
begin
  FPicker.ParseInput := False;
  FPicker.Key(VK_F2);
  AssertFalse('no typing', FPicker.TextEntry);
  AssertEquals('the date as it is', '2026-12-09', FPicker.Shown);
end;

procedure TDateTimeParseInputTest.F2OpensTheTextForTyping;
begin
  FPicker.Key(VK_F2);
  AssertTrue('typing', FPicker.TextEntry);
  AssertEquals('the text is there to replace', '2026-12-09', FPicker.Shown);
  FPicker.Type_('2');
  AssertEquals('the first key replaces it', '2', FPicker.Shown);
end;

procedure TDateTimeParseInputTest.TheFieldsOwnFormatParses;
begin
  FPicker.Key(VK_F2);
  FPicker.Type_('2027-01-31');
  FPicker.Key(VK_RETURN);
  AssertFalse('done typing', FPicker.TextEntry);
  AssertEquals('the date typed', EncodeDate(2027, 1, 31), DateOf(FPicker.DateTime), 0);
  AssertEquals('one change', 1, FChanges);
end;

procedure TDateTimeParseInputTest.TheApplicationParsesWhatItWants;
begin
  FPicker.OnUserInput := @UserInput;
  FAnswer := EncodeDate(2026, 12, 11);
  FPicker.Type_('next friday');
  AssertTrue('a letter starts typing', FPicker.TextEntry);
  AssertEquals('what is typed shows', 'next friday', FPicker.Shown);
  FPicker.Key(VK_RETURN);
  AssertEquals('the handler heard it', 'next friday', FHeard);
  AssertEquals('and its date was taken', EncodeDate(2026, 12, 11), DateOf(FPicker.DateTime), 0);
  AssertEquals('one change', 1, FChanges);
end;

procedure TDateTimeParseInputTest.ARefusalKeepsTheValueAndTheText;
begin
  FPicker.OnUserInput := @UserInput;
  FAllow := False;
  FPicker.Key(VK_F2);
  FPicker.Type_('2027-01-31');
  FPicker.Key(VK_RETURN);
  AssertEquals('the value stays', EncodeDate(2026, 12, 9), DateOf(FPicker.DateTime), 0);
  AssertTrue('the text stays, to be put right', FPicker.TextEntry);
  AssertEquals('as typed', '2027-01-31', FPicker.Shown);
  AssertEquals('no change', 0, FChanges);
end;

procedure TDateTimeParseInputTest.EscapeGivesUpTheText;
begin
  FPicker.Key(VK_F2);
  FPicker.Type_('2027-01-31');
  FPicker.Key(VK_ESCAPE);
  AssertFalse('not typing', FPicker.TextEntry);
  AssertEquals('the date as it was', '2026-12-09', FPicker.Shown);
  AssertEquals('no change', 0, FChanges);
end;

procedure TDateTimeParseInputTest.LeavingTheFieldGivesUpUnparsedText;
begin
  FPicker.Key(VK_F2);
  FPicker.Type_('nonsense');
  FPicker.Leave;
  AssertFalse('not typing after leaving', FPicker.TextEntry);
  AssertEquals('the value stays', EncodeDate(2026, 12, 9), DateOf(FPicker.DateTime), 0);
  FPicker.Key(VK_F2);
  FPicker.Type_('2027-02-02');
  FPicker.Leave;
  AssertEquals('text that parses is taken on the way out', EncodeDate(2027, 2, 2),
    DateOf(FPicker.DateTime), 0);
end;

procedure TDateTimeParseInputTest.ADateFieldKeepsItsTime;
begin
  FPicker.Key(VK_F2);
  FPicker.Type_('2026-12-24');
  FPicker.Key(VK_RETURN);
  AssertEquals('the day typed, the time kept', EncodeDateTime(2026, 12, 24, 8, 30, 0, 0),
    FPicker.DateTime, 1e-9);
end;

procedure TDateTimeParseInputTest.ATimeFieldKeepsItsDay;
begin
  FPicker.Kind := dtkTime;
  FPicker.TimeFormat := 'hh:nn';
  FPicker.Key(VK_F2);
  FPicker.Type_('17:45');
  FPicker.Key(VK_RETURN);
  AssertEquals('the time typed, the day kept', EncodeDateTime(2026, 12, 9, 17, 45, 0, 0),
    FPicker.DateTime, 1e-9);
end;

procedure TDateTimeParseInputTest.BackspaceEditsTheText;
begin
  FPicker.Key(VK_F2);
  FPicker.Key(VK_BACK);
  AssertEquals('Backspace on the whole text clears it', '', FPicker.Shown);
  FPicker.Type_('ab');
  FPicker.Key(VK_BACK);
  AssertEquals('then takes one character', 'a', FPicker.Shown);
end;

procedure TDateTimeParseInputTest.ALetterStartsTypingAndNNoLongerEmpties;
begin
  FPicker.Key(VK_N);
  AssertFalse('N does not empty the field', FPicker.DateIsNull);
  FPicker.Type_('n');
  AssertTrue('it starts typing', FPicker.TextEntry);
  FPicker.Key(VK_ESCAPE);
  FPicker.Key(VK_DELETE);
  AssertTrue('Delete still empties it', FPicker.DateIsNull);
end;

procedure TDateTimeParseInputTest.TheNamesTheFieldShowsParse;
{ The field shows the library's English names (dnTranslation); the machine is German. What
  is on screen must go back in -- and the machine's own words still do. }
const
  DE: array[1..12] of string = ('Januar', 'Februar', 'Maerz', 'April', 'Mai', 'Juni', 'Juli',
    'August', 'September', 'Oktober', 'November', 'Dezember');
var
  savedFmt: TFormatSettings;
  savedSrc: TTyDateTimeNameSource;
  i: Integer;
begin
  savedFmt := DefaultFormatSettings;
  savedSrc := TyDateTimeNameSource;
  try
    TyDateTimeNameSource := dnTranslation;
    for i := 1 to 12 do
    begin
      DefaultFormatSettings.LongMonthNames[i] := DE[i];
      DefaultFormatSettings.ShortMonthNames[i] := Copy(DE[i], 1, 3);
    end;
    FPicker.DateFormat := 'dd mmmm yyyy';
    AssertEquals('setup: the field shows English', '09 December 2026', FPicker.Shown);
    FPicker.Key(VK_F2);
    FPicker.Type_('15 December 2027');
    FPicker.Key(VK_RETURN);
    AssertEquals('what the field shows parses', EncodeDate(2027, 12, 15),
      DateOf(FPicker.DateTime), 0);
    FPicker.Key(VK_F2);
    FPicker.Type_('16 Dezember 2027');
    FPicker.Key(VK_RETURN);
    AssertEquals('the machine''s own words too', EncodeDate(2027, 12, 16),
      DateOf(FPicker.DateTime), 0);
  finally
    DefaultFormatSettings := savedFmt;
    TyDateTimeNameSource := savedSrc;
  end;
end;

procedure TDateTimeParseInputTest.ReadOnlyTypesNothing;
begin
  FPicker.ReadOnly := True;
  FPicker.Key(VK_F2);
  FPicker.Type_('x');
  AssertFalse('no typing', FPicker.TextEntry);
end;

initialization
  RegisterTest(TDateTimeDropAlignTest);
  RegisterTest(TDateTimeMinuteStepTest);
  RegisterTest(TTimeDropDownTest);
  RegisterTest(TDateTimeParseInputTest);
end.
