unit test.db.numberbox;
{$mode objfpc}{$H+}

{ #437: the data-aware number edits publish the number box's new properties, and a step or a
  typed expression goes through the dataset as a key does: edit mode, a read-only field or
  dataset refuses it, the commit writes the number. }

interface

uses
  Classes, SysUtils, Controls, Forms, LCLType, DB, TypInfo, fpcunit, testregistry,
  dbfixtures, tyControls.DB.Edits;

type
  TDBNumberBoxTest = class(TTestCase)
  private
    FForm: TForm;
    FFix: TDbFixture;
    FInvalid, FChanges: Integer;
    procedure CountInvalid(Sender: TObject);
    procedure CountChange(Sender: TObject);
    function Bound(AControl: TWinControl; const AField: string): TWinControl;
    procedure Key(AControl: TWinControl; AKey: Word; AShift: TShiftState = []);
    procedure TypeText(AControl: TWinControl; const S: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheNewPropertiesArePublished;
    procedure TestAStepEditsTheRecord;
    procedure TestAStepOnAReadOnlyFieldIsRefused;
    procedure TestAnExpressionIsWrittenAsItsResult;
    procedure TestAnOperatorOnAReadOnlyFieldIsRefused;
    procedure TestABadExpressionWritesTheOldValue;
    procedure TestTheDisplayFormatShowsTheFieldWithoutAnEdit;
    procedure TestTheSpinEditsLargeStepAndWrapEditTheRecord;
  end;

implementation

type
  TWinAccess = class(TWinControl);

procedure TDBNumberBoxTest.SetUp;
begin
  FInvalid := 0;
  FChanges := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FFix := NewDbFixture(nil);
end;

procedure TDBNumberBoxTest.TearDown;
begin
  FreeAndNil(FForm);   // the controls first: they are bound to the fixture's data source
  FreeAndNil(FFix);
end;

procedure TDBNumberBoxTest.CountInvalid(Sender: TObject);
begin
  Inc(FInvalid);
end;

procedure TDBNumberBoxTest.CountChange(Sender: TObject);
begin
  Inc(FChanges);
end;

function TDBNumberBoxTest.Bound(AControl: TWinControl; const AField: string): TWinControl;
begin
  AControl.Parent := FForm;
  AControl.SetBounds(8, 8, 200, 28);
  SetStrProp(AControl, 'DataField', AField);
  SetObjectProp(AControl, 'DataSource', FFix.Src);
  Result := AControl;
end;

procedure TDBNumberBoxTest.Key(AControl: TWinControl; AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  TWinAccess(AControl).KeyDown(k, AShift);
end;

procedure TDBNumberBoxTest.TypeText(AControl: TWinControl; const S: string);
var
  i: Integer;
  c: TUTF8Char;
begin
  for i := 1 to Length(S) do
  begin
    c := S[i];
    TWinAccess(AControl).UTF8KeyPress(c);
  end;
end;

procedure TDBNumberBoxTest.TestTheNewPropertiesArePublished;

  procedure Check(AObj: TObject; const ANames: array of string; const AAbsent: string);
  var
    i: Integer;
  begin
    for i := 0 to High(ANames) do
      AssertNotNull(AObj.ClassName + '.' + ANames[i] + ' is published', GetPropInfo(AObj, ANames[i]));
    if AAbsent <> '' then
      AssertNull(AObj.ClassName + '.' + AAbsent + ' is not', GetPropInfo(AObj, AAbsent));
  end;

  procedure CheckEmptyDefault(AObj: TObject);
  var
    pi: PPropInfo;
  begin
    pi := GetPropInfo(AObj, 'EmptyAllowed');
    AssertEquals(AObj.ClassName + '.EmptyAllowed: declared default = the constructor''s',
      pi^.Default, GetOrdProp(AObj, pi));
    AssertEquals(AObj.ClassName + ': an empty field is NULL by default', Ord(True), GetOrdProp(AObj, pi));
  end;

var
  n: TTyDBNumericEdit;
  c: TTyDBCurrencyEdit;
  f: TTyDBFloatSpinEdit;
  s: TTyDBSpinEdit;
begin
  n := TTyDBNumericEdit.Create(FForm);
  c := TTyDBCurrencyEdit.Create(FForm);
  f := TTyDBFloatSpinEdit.Create(FForm);
  s := TTyDBSpinEdit.Create(FForm);
  Check(n, ['AcceptExpressions', 'OnInvalidExpression', 'SmallStep', 'LargeStep', 'Wrap',
    'DisplayFormat', 'EmptyAllowed'], '');
  Check(c, ['AcceptExpressions', 'OnInvalidExpression', 'SmallStep', 'LargeStep', 'Wrap',
    'DisplayFormat', 'EmptyAllowed'], '');
  Check(f, ['AcceptExpressions', 'OnInvalidExpression', 'LargeStep', 'Wrap', 'DisplayFormat',
    'EmptyAllowed', 'Increment'], 'SmallStep');
  Check(s, ['LargeStep', 'Wrap'], '');
  CheckEmptyDefault(n);
  CheckEmptyDefault(c);
  CheckEmptyDefault(f);
end;

procedure TDBNumberBoxTest.TestAStepEditsTheRecord;
var
  n: TTyDBNumericEdit;
begin
  n := TTyDBNumericEdit(Bound(TTyDBNumericEdit.Create(FForm), 'Amount'));
  n.SmallStep := 1;
  n.LargeStep := 10;
  AssertTrue('setup: browsing', FFix.DS.State = dsBrowse);
  Key(n, VK_UP);
  AssertTrue('a step puts the record in edit', FFix.DS.State = dsEdit);
  Key(n, VK_PRIOR);
  Key(n, VK_RETURN);
  AssertEquals('Enter writes the stepped number', 23.5, FFix.DS.FieldByName('Amount').AsFloat, 1e-9);
end;

procedure TDBNumberBoxTest.TestAStepOnAReadOnlyFieldIsRefused;
var
  n: TTyDBNumericEdit;
  c: TTyDBCurrencyEdit;
begin
  FFix.DS.FieldByName('Amount').ReadOnly := True;
  FFix.DS.FieldByName('Price').ReadOnly := True;
  n := TTyDBNumericEdit(Bound(TTyDBNumericEdit.Create(FForm), 'Amount'));
  n.SmallStep := 1;
  n.OnChange := @CountChange;
  Key(n, VK_UP);
  AssertEquals('a read-only field: the control does not step', 12.5, n.Value, 1e-9);
  AssertTrue('and no edit starts', FFix.DS.State = dsBrowse);
  AssertEquals('the dataset is asked first: not a moment of the stepped text', 0, FChanges);
  c := TTyDBCurrencyEdit(Bound(TTyDBCurrencyEdit.Create(FForm), 'Price'));
  c.SmallStep := 1;
  c.OnChange := @CountChange;
  Key(c, VK_DOWN);
  AssertEquals('the currency edit likewise', 3.25, c.Value, 1e-9);
  AssertTrue('no edit', FFix.DS.State = dsBrowse);
  AssertEquals('nor any change shown on the way', 0, FChanges);
end;

procedure TDBNumberBoxTest.TestAnExpressionIsWrittenAsItsResult;
var
  n: TTyDBNumericEdit;
begin
  n := TTyDBNumericEdit(Bound(TTyDBNumericEdit.Create(FForm), 'Amount'));
  n.AcceptExpressions := True;
  TWinAccess(n).DoEnter;
  n.SelectAll;
  TypeText(n, '(1+2)*4');
  AssertEquals('typed', '(1+2)*4', n.Text);
  AssertTrue('an edit', FFix.DS.State = dsEdit);
  Key(n, VK_RETURN);
  AssertEquals('Enter writes the result', 12, FFix.DS.FieldByName('Amount').AsFloat, 1e-9);
  AssertEquals('and shows it', '12.00', n.Text);
end;

procedure TDBNumberBoxTest.TestAnOperatorOnAReadOnlyFieldIsRefused;
var
  n: TTyDBNumericEdit;
begin
  FFix.DS.FieldByName('Amount').ReadOnly := True;
  n := TTyDBNumericEdit(Bound(TTyDBNumericEdit.Create(FForm), 'Amount'));
  n.AcceptExpressions := True;
  TWinAccess(n).DoEnter;
  n.SelStart := MaxInt;
  TypeText(n, '*');
  AssertEquals('a read-only field takes no operator either', '12.50', n.Text);
  AssertTrue('no edit', FFix.DS.State = dsBrowse);
end;

procedure TDBNumberBoxTest.TestABadExpressionWritesTheOldValue;
var
  n: TTyDBNumericEdit;
begin
  n := TTyDBNumericEdit(Bound(TTyDBNumericEdit.Create(FForm), 'Amount'));
  n.AcceptExpressions := True;
  n.OnInvalidExpression := @CountInvalid;
  TWinAccess(n).DoEnter;
  n.SelectAll;
  TypeText(n, '1/0');
  Key(n, VK_RETURN);
  AssertEquals('signalled', 1, FInvalid);
  AssertEquals('the field keeps its number', 12.5, FFix.DS.FieldByName('Amount').AsFloat, 1e-9);
  AssertEquals('and the control shows it', '12.50', n.Text);
end;

procedure TDBNumberBoxTest.TestTheDisplayFormatShowsTheFieldWithoutAnEdit;
var
  n: TTyDBNumericEdit;
begin
  n := TTyDBNumericEdit(Bound(TTyDBNumericEdit.Create(FForm), 'Amount'));
  n.DisplayFormat := '#,##0.00;(#,##0.00)';
  AssertEquals('row 1 in the format', '12.50', n.Text);
  AssertTrue('setup: row 2 found', FFix.DS.Locate('ID', 2, []));
  AssertEquals('row 2, its negative section', '(4.75)', n.Text);
  TWinAccess(n).DoEnter;
  AssertEquals('focused: the plain number', '-4.75', n.Text);
  TWinAccess(n).DoExit;
  AssertEquals('back to the format', '(4.75)', n.Text);
  AssertTrue('showing the field another way is no edit', FFix.DS.State = dsBrowse);
  AssertEquals('the field untouched', -4.75, FFix.DS.FieldByName('Amount').AsFloat, 1e-9);
end;

procedure TDBNumberBoxTest.TestTheSpinEditsLargeStepAndWrapEditTheRecord;
var
  s: TTyDBSpinEdit;
begin
  s := TTyDBSpinEdit(Bound(TTyDBSpinEdit.Create(FForm), 'Qty'));
  s.MinValue := 0;
  s.MaxValue := 10;
  s.LargeStep := 5;
  s.Wrap := True;
  Key(s, VK_PRIOR);
  AssertEquals('Page Up: LargeStep, stopping at the end', 10, s.Value);
  AssertTrue('an edit', FFix.DS.State = dsEdit);
  Key(s, VK_PRIOR);
  AssertEquals('then round', 0, s.Value);
  Key(s, VK_RETURN);
  AssertEquals('written', 0, FFix.DS.FieldByName('Qty').AsInteger);
  FFix.DS.FieldByName('Qty').ReadOnly := True;
  s.OnChange := @CountChange;
  Key(s, VK_NEXT);
  AssertEquals('a read-only field: Page Down refused', 0, s.Value);
  AssertEquals('before it moved anything', 0, FChanges);
end;

initialization
  RegisterTest(TDBNumberBoxTest);

end.
