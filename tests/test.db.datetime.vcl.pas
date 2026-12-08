unit test.db.datetime.vcl;
{$mode objfpc}{$H+}

{ TTyDBDateTimePicker through the VCL-replacement batch's new roads to a value: typed text
  (#461) and the time drop-down (#460). Each is a user edit, so each must put the record in
  dsEdit and reach the field on Enter; Escape while typing gives up the text, not the record. }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, LCLType, DB, DateUtils, LazUTF8,
  fpcunit, testregistry,
  dbfixtures, test.db.edits, tyControls.DateTimePicker, tyControls.DB.DateTime;

type
  TProbeDBPickerVcl = class(TTyDBDateTimePicker)
  public
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure Type_(const AText: string);
    procedure Enter_;
    procedure MakeWheel;
  end;

  TDBDateTimeVclTest = class(TTestCase)
  private
    FForm: TForm;
    FFix: TDbFixture;
    FPicker: TProbeDBPickerVcl;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TypedTextIsAnEditTheRecordTakes;
    procedure EscapeGivesUpTheTextNotTheRecord;
    procedure TheTimeDropDownIsAnEdit;
  end;

implementation

procedure TProbeDBPickerVcl.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

procedure TProbeDBPickerVcl.Type_(const AText: string);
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

procedure TProbeDBPickerVcl.Enter_;
begin
  DoEnter;
end;

procedure TProbeDBPickerVcl.MakeWheel;
begin
  EnsureTimePopup;
  SeedTimeWheel;
end;

procedure TDBDateTimeVclTest.SetUp;
begin
  NeedDBWidgetSet;
  FForm := TForm.CreateNew(nil);
  FFix := NewDbFixture(nil);
  FPicker := TProbeDBPickerVcl.Create(FForm);
  FPicker.Parent := FForm;
  FPicker.SetBounds(8, 8, 200, 24);
  FPicker.DateFormat := 'yyyy-mm-dd';
  FPicker.ParseInput := True;
end;

procedure TDBDateTimeVclTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FFix);
end;

procedure TDBDateTimeVclTest.TypedTextIsAnEditTheRecordTakes;
begin
  FPicker.DataField := 'Born';
  FPicker.DataSource := FFix.Src;
  FPicker.Enter_;
  FPicker.Key(VK_F2);
  FPicker.Type_('2031-05-06');
  AssertTrue('typing is not yet an edit', FFix.DS.State = dsBrowse);
  FPicker.Key(VK_RETURN);
  AssertEquals('the field holds the day typed', EncodeDate(2031, 5, 6),
    FFix.DS.FieldByName('Born').AsDateTime, 0);
end;

procedure TDBDateTimeVclTest.EscapeGivesUpTheTextNotTheRecord;
begin
  FPicker.DataField := 'Born';
  FPicker.DataSource := FFix.Src;
  FPicker.Enter_;
  FPicker.Key(VK_UP);   // an edit: the record is being edited
  AssertTrue('editing', FFix.DS.State = dsEdit);
  FPicker.Key(VK_F2);
  FPicker.Type_('2031-05-06');
  FPicker.Key(VK_ESCAPE);
  AssertFalse('the text is given up', FPicker.TextEntry);
  AssertTrue('the record''s edit stays', FFix.DS.State = dsEdit);
  AssertEquals('with the stepped value', IncYear(FixBorn(1)), DateOf(FPicker.DateTime), 0);
end;

procedure TDBDateTimeVclTest.TheTimeDropDownIsAnEdit;
begin
  FPicker.Kind := dtkTime;
  FPicker.TimeFormat := 'hh:nn';
  FPicker.TimeDropDown := True;
  FPicker.DataField := 'At';
  FPicker.DataSource := FFix.Src;
  FPicker.Enter_;
  FPicker.MakeWheel;
  FPicker.TimeWheel.StepColumn(0, 1);
  FPicker.TimeWheel.Accept;
  AssertTrue('the OK is an edit', FFix.DS.State = dsEdit);
  FPicker.Key(VK_RETURN);
  AssertEquals('an hour later, the same day', IncHour(FixAt(1)),
    FFix.DS.FieldByName('At').AsDateTime, 1e-9);
end;

initialization
  RegisterTest(TDBDateTimeVclTest);
end.
