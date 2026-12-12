unit test.numberbox;
{$mode objfpc}{$H+}

{ #437: the number box's VCL TNumberBox capabilities on TTyNumericEdit (and through it the
  currency and float spin edits), and the step pieces on TTySpinEdit -- typed expressions,
  small and large steps, wrap-around, the empty value, the display format. Headless: no real
  focus, so the focus-in / blur reformats are driven directly. }

interface

uses
  Classes, SysUtils, TypInfo, Types, LCLType, fpcunit, testregistry,
  tyControls.Edit, tyControls.NumericEdit, tyControls.CurrencyEdit, tyControls.FloatSpinEdit,
  tyControls.SpinEdit;

type
  TNumberBoxTest = class(TTestCase)
  private
    FChanges, FInvalid: Integer;
    procedure CountChange(Sender: TObject);
    procedure CountInvalid(Sender: TObject);
    procedure VetoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
  protected
    procedure SetUp; override;
  published
    procedure TestTheEvaluatorReadsArithmetic;
    procedure TestTheEvaluatorRefusesWhatIsNoExpression;
    procedure TestOperatorsAreTypedOnlyWithAcceptExpressions;
    procedure TestValueReadsTheExpressionWhileTyping;
    procedure TestEnterAndLeavingShowTheResult;
    procedure TestABadExpressionKeepsTheValueAndSignals;
    procedure TestNoStepUntilSmallStepIsSet;
    procedure TestSmallAndLargeSteps;
    procedure TestAKeyHandlerVetoesTheStep;
    procedure TestTheWheelStepsAFocusedBoxOnly;
    procedure TestWrapGoesRoundAtTheEnds;
    procedure TestRoundingAnInteriorStepDoesNotWrap;
    procedure TestAnIntegerStepStopsAtTheEndsWithoutOverflow;
    procedure TestTheDisplayFormatShowsUnfocused;
    procedure TestTheDisplayFormatTextReadsAsItsValue;
    procedure TestEmptyAllowedIsPublishedAndIsEmptyTellsIt;
    procedure TestTheNewPropertiesStreamOnlyWhenSet;
    procedure TestTheFloatSpinEditsIncrementIsTheSmallStep;
    procedure TestTheSpinEditsLargeStepAndWrap;
    procedure TestTheCurrencyEditTakesTheDisplayFormat;
  end;

implementation

type
  TNumX = class(TTyNumericEdit)
  public
    FWheel: Boolean;
    procedure DoEnterNow;
    procedure DoExitNow;
    procedure DoKey(AKey: Word; AShift: TShiftState = []);
    function DoKeyKept(AKey: Word): Word;
    procedure TypeText(const S: string);
    function Wheel(ADelta: Integer): Boolean;
    function WheelSteps: Boolean; override;
  end;

  TFloatX = class(TTyFloatSpinEdit)
  public
    procedure DoKey(AKey: Word);
    function Wheel(ADelta: Integer): Boolean;
  end;

  TSpinX = class(TTySpinEdit)
  public
    procedure DoKey(AKey: Word);
  end;

  TCurX = class(TTyCurrencyEdit)
  public
    procedure DoEnterNow;
    procedure DoExitNow;
  end;

procedure TNumX.DoEnterNow;
begin
  DoEnter;
end;

procedure TNumX.DoExitNow;
begin
  DoExit;
end;

procedure TNumX.DoKey(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
end;

function TNumX.DoKeyKept(AKey: Word): Word;
begin
  Result := AKey;
  KeyDown(Result, []);
end;

procedure TNumX.TypeText(const S: string);
var
  i: Integer;
  k: TUTF8Char;
begin
  for i := 1 to Length(S) do
  begin
    k := S[i];
    UTF8KeyPress(k);
  end;
end;

function TNumX.Wheel(ADelta: Integer): Boolean;
begin
  Result := DoMouseWheel([], ADelta, Point(1, 1));
end;

function TNumX.WheelSteps: Boolean;
begin
  if FWheel then Result := True else Result := inherited WheelSteps;
end;

procedure TFloatX.DoKey(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
end;

function TFloatX.Wheel(ADelta: Integer): Boolean;
begin
  Result := DoMouseWheel([], ADelta, Point(1, 1));
end;

procedure TSpinX.DoKey(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
end;

procedure TCurX.DoEnterNow;
begin
  DoEnter;
end;

procedure TCurX.DoExitNow;
begin
  DoExit;
end;

{ TNumberBoxTest }

procedure TNumberBoxTest.SetUp;
begin
  FChanges := 0;
  FInvalid := 0;
end;

procedure TNumberBoxTest.CountChange(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TNumberBoxTest.CountInvalid(Sender: TObject);
begin
  Inc(FInvalid);
end;

procedure TNumberBoxTest.VetoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Key := 0;
end;

procedure TNumberBoxTest.TestTheEvaluatorReadsArithmetic;

  procedure Check(const AExpr: string; AWant: Double);
  var
    v: Double;
  begin
    AssertTrue(AExpr + ' is an expression', TyEvalNumberExpr(AExpr, v));
    AssertEquals(AExpr, AWant, v, 1e-9);
  end;

begin
  Check('1+2*3', 7);
  Check('(1+2)*3', 9);
  Check('10/4', 2.5);
  Check('2*-3', -6);
  Check('2--3', 5);
  Check('2-+3', -1);
  Check('-(2-5)', 3);
  Check('-(1-3)', -2 * -1);
  Check('((4))', 4);
  Check('(1.5+0.5)*(3-1)', 4);
  Check(' 12 * ( 2 + 1 ) ', 36);
  Check('7', 7);
  Check('100/(2*(3+2))', 10);
  Check('0.1*3', 0.3);
end;

procedure TNumberBoxTest.TestTheEvaluatorRefusesWhatIsNoExpression;

  procedure Refuse(const AExpr: string);
  var
    v: Double;
  begin
    v := 99;
    AssertFalse('"' + AExpr + '" is no expression', TyEvalNumberExpr(AExpr, v));
    AssertEquals('and reads 0', 0, v, 0);
  end;

begin
  Refuse('');
  Refuse('2(3)');
  Refuse('(2)3');
  Refuse('(1)(2)');
  Refuse('(1+2');
  Refuse('1+2)');
  Refuse('()');
  Refuse('1/0');
  Refuse('1/(2-2)');
  Refuse('1+');
  Refuse('*2');
  Refuse('1.2.3');
  Refuse('abc');
  Refuse('1e400');
  Refuse('(1e400)');
  Refuse('1e308*1e10');
end;

procedure TNumberBoxTest.TestOperatorsAreTypedOnlyWithAcceptExpressions;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.Text := '';
    c.TypeText('2*(3+1)');
    AssertEquals('off: only the digits go in', '231', c.Text);
    c.AcceptExpressions := True;
    c.Text := '';
    c.TypeText('2*(3+1)');
    AssertEquals('on: the operators and parentheses too', '2*(3+1)', c.Text);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestValueReadsTheExpressionWhileTyping;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.AcceptExpressions := True;
    c.Text := '12*3+4';
    AssertEquals('Value is the result', 40, c.Value, 1e-9);
    c.Text := '2*3';
    AssertEquals('not the digits run together (23)', 6, c.Value, 1e-9);
    c.Text := '-5';
    AssertEquals('a leading minus is the sign', -5, c.Value, 1e-9);
    c.AcceptExpressions := False;
    c.Text := '2*3';
    AssertTrue('off: no expression is read', Abs(c.Value - 6) > 1e-9);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestEnterAndLeavingShowTheResult;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.AcceptExpressions := True;
    c.Decimals := 2;
    c.OnInvalidExpression := @CountInvalid;
    c.DoEnterNow;
    c.Text := '(1+2)*4';
    c.Modified := True;
    c.EditingDone;
    AssertEquals('EditingDone (Enter) puts the result in place', '12.00', c.Text);
    AssertTrue('the user''s edit stays one', c.Modified);
    c.Text := '1000/8';
    c.DoExitNow;
    AssertEquals('leaving the field too, grouped', '125.00', c.Text);
    AssertEquals('no complaint for a good one', 0, FInvalid);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestABadExpressionKeepsTheValueAndSignals;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.AcceptExpressions := True;
    c.Decimals := 0;
    c.Value := 7;
    c.OnInvalidExpression := @CountInvalid;
    c.DoEnterNow;
    c.Text := '3*(2+';
    c.EditingDone;
    AssertEquals('Enter on a bad expression: OnInvalidExpression', 1, FInvalid);
    AssertEquals('and the last value back', '7', c.Text);
    c.Text := '1/0';
    c.DoExitNow;
    AssertEquals('leaving with one: signalled too', 2, FInvalid);
    AssertEquals('the last value', 7, c.Value, 0);
    c.AcceptExpressions := False;
    c.Text := '1.2.3';
    c.DoExitNow;
    AssertEquals('without AcceptExpressions nothing signals', 2, FInvalid);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestNoStepUntilSmallStepIsSet;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.Value := 5;
    AssertEquals('SmallStep 0: Up is left to the edit', VK_UP, c.DoKeyKept(VK_UP));
    AssertEquals('and the value stays', 5, c.Value, 0);
    AssertEquals('LargeStep 0: Page Up too', VK_PRIOR, c.DoKeyKept(VK_PRIOR));
    AssertEquals('the value stays', 5, c.Value, 0);
    c.FWheel := True;
    AssertFalse('nor does the wheel step', c.Wheel(120));
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestSmallAndLargeSteps;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.Decimals := 1;
    c.Value := 5;
    c.SmallStep := 1.5;
    c.LargeStep := 10;
    AssertEquals('Up is taken', 0, c.DoKeyKept(VK_UP));
    AssertEquals('Up: SmallStep', 6.5, c.Value, 1e-9);
    AssertTrue('a step is the user''s edit', c.Modified);
    c.DoKey(VK_DOWN);
    c.DoKey(VK_DOWN);
    AssertEquals('Down: SmallStep back', 3.5, c.Value, 1e-9);
    c.DoKey(VK_PRIOR);
    AssertEquals('Page Up: LargeStep', 13.5, c.Value, 1e-9);
    c.DoKey(VK_NEXT);
    c.DoKey(VK_NEXT);
    AssertEquals('Page Down: LargeStep', -6.5, c.Value, 1e-9);
    c.MinValue := 0;
    c.MaxValue := 20;
    c.DoKey(VK_NEXT);
    AssertEquals('the range holds', 0, c.Value, 1e-9);
    c.ReadOnly := True;
    c.DoKey(VK_UP);
    AssertEquals('ReadOnly: no step', 0, c.Value, 1e-9);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestAKeyHandlerVetoesTheStep;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.Value := 5;
    c.SmallStep := 1;
    c.OnKeyDown := @VetoKey;
    c.DoKey(VK_UP);
    AssertEquals('OnKeyDown zeroed the key: no step', 5, c.Value, 0);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestTheWheelStepsAFocusedBoxOnly;
var
  c: TNumX;
  f: TFloatX;
begin
  c := TNumX.Create(nil);
  f := TFloatX.Create(nil);
  try
    c.Value := 5;
    c.SmallStep := 2;
    AssertFalse('unfocused: the notch goes on to the parent', c.Wheel(120));
    AssertEquals('and the value stays', 5, c.Value, 0);
    c.FWheel := True;   // as a focused box answers
    AssertTrue('focused: the notch is taken', c.Wheel(120));
    AssertEquals('up by SmallStep', 7, c.Value, 0);
    c.Wheel(-120);
    AssertEquals('down by SmallStep', 5, c.Value, 0);
    f.Value := 1;
    AssertTrue('the float spin edit steps under the pointer, focused or not', f.Wheel(120));
    AssertEquals('by its Increment', 2, f.Value, 0);
  finally
    f.Free;
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestWrapGoesRoundAtTheEnds;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.Decimals := 1;
    c.MinValue := 0;
    c.MaxValue := 10;
    c.SmallStep := 1;
    c.Value := 9.5;
    c.Wrap := True;
    c.DoKey(VK_UP);
    AssertEquals('a step past the end stops there first', 10, c.Value, 1e-9);
    c.DoKey(VK_UP);
    AssertEquals('then goes round to MinValue', 0, c.Value, 1e-9);
    c.DoKey(VK_DOWN);
    AssertEquals('and from MinValue to MaxValue', 10, c.Value, 1e-9);
    c.Wrap := False;
    c.DoKey(VK_UP);
    AssertEquals('Wrap off: it stays at the end', 10, c.Value, 1e-9);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestRoundingAnInteriorStepDoesNotWrap;
var
  e: TNumX;
begin
  e := TNumX.Create(nil);
  try
    e.Decimals := 12;
    e.MinValue := 0;
    e.MaxValue := 10;
    e.Value := 1;
    e.Wrap := True;
    e.StepValue(1e-17);
    AssertEquals('rounding a step in the middle does not jump to the lower end', 1, e.Value, 1e-12);
    e.StepValue(-1e-17);
    AssertEquals('nor to the upper end', 1, e.Value, 1e-12);
  finally
    e.Free;
  end;
end;

procedure TNumberBoxTest.TestAnIntegerStepStopsAtTheEndsWithoutOverflow;
var
  e: TTySpinEdit;
begin
  e := TTySpinEdit.Create(nil);
  try
    e.MinValue := Low(Integer);
    e.MaxValue := High(Integer);
    e.Wrap := True;
    e.Value := High(Integer) - 1;
    e.StepValue(10);
    AssertEquals('the upward step clips before reaching MaxValue', High(Integer), e.Value);
    e.StepValue(10);
    AssertEquals('the next upward step wraps to MinValue', Low(Integer), e.Value);
    e.Value := Low(Integer) + 1;
    e.StepValue(-10);
    AssertEquals('the downward step clips before reaching MinValue', Low(Integer), e.Value);
    e.StepValue(-10);
    AssertEquals('the next downward step wraps to MaxValue', High(Integer), e.Value);
  finally
    e.Free;
  end;
end;

procedure TNumberBoxTest.TestTheDisplayFormatShowsUnfocused;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.Decimals := 2;
    c.Value := 12.5;
    c.DisplayFormat := '0.0 "kg"';
    AssertEquals('unfocused: the format', '12.5 kg', c.Text);
    AssertEquals('Value is the number', 12.5, c.Value, 1e-9);
    c.OnChange := @CountChange;
    c.DoEnterNow;
    AssertEquals('focused: the plain number to edit', '12.50', c.Text);
    c.DoExitNow;
    AssertEquals('and the format again', '12.5 kg', c.Text);
    AssertEquals('showing it another way is no change', 0, FChanges);
    c.Value := 3;
    AssertEquals('a value written unfocused shows formatted', '3.0 kg', c.Text);
    c.DisplayFormat := '';
    AssertEquals('no format: the grouped number', '3.00', c.Text);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestTheDisplayFormatTextReadsAsItsValue;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    c.Decimals := 2;
    c.DisplayFormat := '#,##0.00;(#,##0.00)';
    c.Value := -1234.5;
    AssertEquals('the negative section', '(1,234.50)', c.Text);
    AssertEquals('Value is the number shown, not the digits of its text', -1234.5, c.Value, 1e-9);
    c.OnChange := @CountChange;
    c.DoEnterNow;
    AssertEquals('focused: the plain number', '-1234.50', c.Text);
    c.DoExitNow;
    AssertEquals('back', '(1,234.50)', c.Text);
    AssertEquals('the same number shown two ways is no change, though the text reads 1234.50',
      0, FChanges);
    c.DisplayFormat := '0.000E+00';
    AssertEquals('a value that reads back as no number keeps its value', -1234.5, c.Value, 1e-9);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestEmptyAllowedIsPublishedAndIsEmptyTellsIt;
var
  c: TNumX;
  pi: PPropInfo;
begin
  c := TNumX.Create(nil);
  try
    pi := GetPropInfo(c, 'EmptyAllowed');
    AssertNotNull('EmptyAllowed is published', pi);
    AssertEquals('declared default = the constructor''s', pi^.Default, GetOrdProp(c, pi));
    AssertFalse('a fresh box holds 0.00', c.IsEmpty);
    c.Text := '';
    AssertTrue('emptied: IsEmpty', c.IsEmpty);
    c.DoExitNow;
    AssertFalse('EmptyAllowed False: leaving it shows 0', c.IsEmpty);
    c.EmptyAllowed := True;
    c.Text := '';
    c.DoExitNow;
    AssertTrue('EmptyAllowed: it stays empty', c.IsEmpty);
    AssertEquals('and Value reads 0', 0, c.Value, 0);
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestTheNewPropertiesStreamOnlyWhenSet;
var
  c: TNumX;
begin
  c := TNumX.Create(nil);
  try
    AssertFalse('SmallStep 0: not stored', IsStoredProp(c, 'SmallStep'));
    AssertFalse('LargeStep 0: not stored', IsStoredProp(c, 'LargeStep'));
    c.SmallStep := 0.5;
    c.LargeStep := 5;
    AssertTrue('SmallStep set: stored', IsStoredProp(c, 'SmallStep'));
    AssertTrue('LargeStep set: stored', IsStoredProp(c, 'LargeStep'));
    AssertEquals('Wrap: declared default', GetPropInfo(c, 'Wrap')^.Default, GetOrdProp(c, 'Wrap'));
    AssertEquals('AcceptExpressions: declared default', GetPropInfo(c, 'AcceptExpressions')^.Default,
      GetOrdProp(c, 'AcceptExpressions'));
    AssertNotNull('DisplayFormat is published', GetPropInfo(c, 'DisplayFormat'));
    AssertNotNull('OnInvalidExpression is published', GetPropInfo(c, 'OnInvalidExpression'));
  finally
    c.Free;
  end;
end;

procedure TNumberBoxTest.TestTheFloatSpinEditsIncrementIsTheSmallStep;
var
  f: TFloatX;
begin
  f := TFloatX.Create(nil);
  try
    AssertEquals('Increment 1 by default', 1, f.Increment, 0);
    AssertNull('SmallStep is not published beside Increment', GetPropInfo(f, 'SmallStep'));
    AssertNotNull('LargeStep is', GetPropInfo(f, 'LargeStep'));
    AssertNotNull('and Wrap', GetPropInfo(f, 'Wrap'));
    AssertFalse('Increment 1 is not stored', IsStoredProp(f, 'Increment'));
    f.Decimals := 2;
    f.Increment := 0.25;
    f.Value := 1;
    f.DoKey(VK_UP);
    AssertEquals('Up by Increment', 1.25, f.Value, 1e-9);
    f.LargeStep := 10;
    f.DoKey(VK_PRIOR);
    AssertEquals('Page Up by LargeStep', 11.25, f.Value, 1e-9);
    f.MinValue := 0;
    f.MaxValue := 11.25;
    f.Wrap := True;
    f.DoKey(VK_UP);
    AssertEquals('wraps round', 0, f.Value, 1e-9);
  finally
    f.Free;
  end;
end;

procedure TNumberBoxTest.TestTheSpinEditsLargeStepAndWrap;
var
  s: TSpinX;
begin
  s := TSpinX.Create(nil);
  try
    AssertEquals('LargeStep: declared default', GetPropInfo(s, 'LargeStep')^.Default,
      GetOrdProp(s, 'LargeStep'));
    AssertEquals('Wrap: declared default', GetPropInfo(s, 'Wrap')^.Default, GetOrdProp(s, 'Wrap'));
    s.Value := 5;
    s.DoKey(VK_PRIOR);
    AssertEquals('LargeStep 0: Page Up does nothing', 5, s.Value);
    s.LargeStep := 10;
    s.DoKey(VK_PRIOR);
    AssertEquals('Page Up: LargeStep', 15, s.Value);
    s.DoKey(VK_NEXT);
    s.DoKey(VK_NEXT);
    AssertEquals('Page Down: LargeStep', -5, s.Value);
    s.MinValue := 0;
    s.MaxValue := 10;
    s.Value := 9;
    s.Wrap := True;
    s.Increment := 3;
    s.DoKey(VK_UP);
    AssertEquals('a step past the end stops there first', 10, s.Value);
    s.DoKey(VK_UP);
    AssertEquals('then goes round', 0, s.Value);
    s.DoKey(VK_DOWN);
    AssertEquals('and back', 10, s.Value);
    s.Wrap := False;
    s.DoKey(VK_UP);
    AssertEquals('Wrap off: stays', 10, s.Value);
  finally
    s.Free;
  end;
end;

procedure TNumberBoxTest.TestTheCurrencyEditTakesTheDisplayFormat;
var
  c: TCurX;
begin
  c := TCurX.Create(nil);
  try
    c.Value := 1234.5;
    AssertEquals('its own display: the symbol', '$1,234.50', c.Text);
    c.DisplayFormat := '#,##0.00 "EUR"';
    AssertEquals('a DisplayFormat is the whole display', '1,234.50 EUR', c.Text);
    AssertEquals('Value', 1234.5, c.Value, 1e-9);
    c.DoEnterNow;
    AssertEquals('focused: the plain number', '1234.50', c.Text);
    c.DoExitNow;
    AssertEquals('the format again', '1,234.50 EUR', c.Text);
  finally
    c.Free;
  end;
end;

initialization
  RegisterTest(TNumberBoxTest);

end.
