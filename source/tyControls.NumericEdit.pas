unit tyControls.NumericEdit;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, LCLType,
  tyControls.Edit;

{ Format AValue with ADecimals fixed places, using ADecimalSep for the point and
  (when AUseThousands) AThousands to group the integer part in threes. Locale-safe
  (never leaks the system separators). Pure — unit-tested. }
function TyFormatNumber(AValue: Double; ADecimals: Integer;
  AThousands, ADecimalSep: Char; AUseThousands: Boolean): string;
{ Parse a possibly-grouped/formatted numeric string to a Double: drop AThousands,
  treat ADecimalSep as the decimal point. Returns False (AValue:=0) on no number. }
function TyParseNumber(const AText: string; AThousands, ADecimalSep: Char;
  out AValue: Double): Boolean;
{ #437. Evaluate AExpr: numbers with '.' for the point, + - * /, unary signs and parentheses,
  the usual precedence. False for anything else -- an unbalanced or empty parenthesis, a
  number written against a parenthesis ('2(3)'), a division by zero, an overflow -- with
  AValue 0. TyEvalExpr (the calculator's) does each parenthesis-free part. Pure. }
function TyEvalNumberExpr(const AExpr: string; out AValue: Double): Boolean;

type
  { A numeric edit: descends from TTyCustomEdit and reuses its whole text engine + the 'TyEdit'
    theme. Input is filtered to digits / sign / decimal separator. The field is edited
    RAW (no grouping) while focused and re-displayed GROUPED on blur, so the caret never
    fights a live-reformatted string. Value is the typed accessor; MinValue/MaxValue
    clamp on blur (only when MaxValue > MinValue). }
  TTyCustomNumericEdit = class(TTyCustomEdit)
  private
    FDecimals: Integer;
    FThousands: Char;
    FDecimalSep: Char;
    FUseThousands: Boolean;
    FMinValue, FMaxValue: Double;
    { A Value streamed in while the component is loading, applied in Loaded (see SetValue). }
    FPendingValue: Double;
    FHasPendingValue: Boolean;
    FEmptyAllowed: Boolean;
    { #159: the last value the field showed -- what malformed text reads as. }
    FLastValue: Double;
    { #437 }
    FAcceptExpressions: Boolean;
    FSmallStep, FLargeStep: Double;
    FWrap: Boolean;
    FDisplayFormat: string;
    { The text DisplayFormat's display last wrote, '' while the field shows anything else, and
      the value it stands for: a formatted text need not read back as its number ('1.2E+03',
      '(12.50)'), so the field remembers what it showed. }
    FDisplayShown: string;
    FDisplayValue: Double;
    FOnInvalidExpression: TNotifyEvent;
    function GetValue: Double;
    procedure SetValue(const AValue: Double);
    procedure SetDecimals(const AValue: Integer);
    procedure SetUseThousands(const AValue: Boolean);
    procedure SetMinValue(const AValue: Double);
    procedure SetMaxValue(const AValue: Double);
    function ClampVal(AValue: Double): Double;
    function AcceptsChar(C: Char): Boolean;   // digits, the sign, the separator with decimals
    procedure SetDisplayFormat(const AValue: string);
    function SmallStepStored: Boolean;
    function LargeStepStored: Boolean;
    { What the field shows for AValue: DisplayFormat's text for the grouped (unfocused) form when
      one is set, else Formatted. }
    function ShowForm(AValue: Double; AGroup: Boolean): string;
    { AValue rounded as the field holds it: to Decimals. }
    function HeldValue(AValue: Double): Double;
    { Remember AText as DisplayFormat's display of AValue, or forget it (any other text). Before
      the text is written: OnChange may read Value. }
    procedure NoteDisplay(const AText: string; AValue: Double; AGroup: Boolean);
    { The number in AText: DisplayFormat's display, an expression (AcceptExpressions), or a
      number. False for no number. }
    function ReadNumber(const AText: string; out AValue: Double): Boolean;
  protected
    { #130: reads past the values a 3.x form holds for properties no longer published. }
    procedure DefineProperties(Filer: TFiler); override;
    // Re-derive the displayed text from the current value (AGroup = grouped display form).
    // Protected so a subclass can refresh after changing a display-affecting property.
    procedure Reformat(AGroup: Boolean);
    { Display AValue (AGroup = the grouped blur form), keeping Modified as it was. Does nothing
      while the form is being read: Loaded displays once, when every property has arrived. }
    procedure ShowValue(AValue: Double; AGroup: Boolean);
    { #159: AValue set by a gesture of the control's own -- the track edit's slider: shown as
      the user's edit (Modified, OnChange) when the text moves. ANewStep: take an undo step
      first, once per gesture. True when the text moved. }
    function ApplyUserValue(AValue: Double; ANewStep: Boolean): Boolean;
    { The number in a displayed text: AText without what Formatted put around it. The base adds
      nothing; TTyCurrencyEdit takes its symbol off. }
    function StripDecoration(const AText: string): string; virtual;
    // Format AValue for display. AGroup = the blur/display form (grouped); False = the
    // focused raw-edit form. Virtual so TTyCurrencyEdit can wrap it with a currency symbol
    // (only on the grouped form, so the raw-edit form stays a clean editable number).
    function Formatted(AValue: Double; AGroup: Boolean): string; virtual;
    procedure UTF8KeyPress(var UTF8Key: TUTF8Char); override;
    { #122: a paste and an input-method commit take the typed key's filter -- what it would
      refuse is dropped, so pasting "1,234.50 kg" leaves the number. }
    function FilterInsert(const AText: string): string; override;
    procedure DoEnter; override;   // show RAW (ungrouped) for editing
    procedure DoExit; override;    // clamp + re-display GROUPED on blur
    procedure Loaded; override;
    { #437. Up / Down step by SmallStep, Page Up / Page Down by LargeStep (a step of 0 leaves the
      key to the edit), after the application's OnKeyDown -- which may zero the key to keep it. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { #437. A notch steps by SmallStep where WheelSteps says so; read-only, a step of 0 or a
      field that does not take the wheel leave the notch to the parent. }
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    { Whether the wheel steps the value: while the field has the focus, so a form scrolled under
      the pointer does not change it. TTyFloatSpinEdit answers True, as LCL's spin edit. }
    function WheelSteps: Boolean; virtual;
    { #437. The value of an expression typed with AcceptExpressions, '.' its decimal point:
      TyEvalNumberExpr. Virtual for an evaluator of one's own (functions, units ...). }
    function EvaluateExpression(const AExpression: string; out AValue: Double): Boolean; virtual;
    { #437. The text could not be read on a commit with AcceptExpressions: fires
      OnInvalidExpression. The field shows its last value again. }
    procedure InvalidExpression; virtual;
    { #437. With AcceptExpressions, what is typed is checked on the commit (Enter, leaving the
      field) and InvalidExpression runs when it is no number. }
    procedure CommitExpression;
    { False (the default): an empty field is a zero, and leaving it shows 0.00. True: empty
      stays empty -- no reformat fills it in, and Value reads 0 -- so the field can stand
      for "no value" (the data-aware numeric edits map it to NULL); IsEmpty tells it. }
    property EmptyAllowed: Boolean read FEmptyAllowed write FEmptyAllowed default False;
    { #437. Typed arithmetic: + - * / and parentheses ('12*3+4', '(1+2)/3') are taken while
      typing and the result replaces them on the commit (Enter, leaving the field); Value reads
      the result meanwhile. Text that is no number then keeps the last value, and
      OnInvalidExpression fires. VCL TNumberBox.AcceptExpressions. }
    property AcceptExpressions: Boolean read FAcceptExpressions write FAcceptExpressions
      default False;
    { #437. What Up / Down and the wheel step by (Page Up / Down: LargeStep); 0 = they do not. A
      plain number box does not step unless it is set. VCL TNumberBox.SmallStep / LargeStep. }
    property SmallStep: Double read FSmallStep write FSmallStep stored SmallStepStored;
    property LargeStep: Double read FLargeStep write FLargeStep stored LargeStepStored;
    { #437. A step from MaxValue goes to MinValue, and from MinValue to MaxValue, as VCL
      TNumberBox.Wrap: a step that would pass the end stops there first. Needs a range
      (MaxValue > MinValue). }
    property Wrap: Boolean read FWrap write FWrap default False;
    { #437. FormatFloat's format for the field while it does not have the focus ('#,##0.00 kg',
      '0.0%', '0.00;(0.00)'); the focused field shows the plain number to edit. '' = the
      grouped number (UseThousands, Decimals). The format's text is display only: Value is the
      number shown. }
    property DisplayFormat: string read FDisplayFormat write SetDisplayFormat;
    property OnInvalidExpression: TNotifyEvent read FOnInvalidExpression write FOnInvalidExpression;
  public
    constructor Create(AOwner: TComponent); override;
    { #437. Move the value by ADelta, the way the USER moves it: refused while ReadOnly, and it
      marks the field Modified. With Wrap, a step at an end of the range goes to the other end.
      Every key, wheel notch and spin button goes through here. }
    procedure StepValue(ADelta: Double); virtual;
    { #437. Commits a typed expression first (AcceptExpressions), so OnEditingDone sees the
      value. }
    procedure EditingDone; override;
    { #437. The field holds no number: empty (EmptyAllowed's "no value"). }
    function IsEmpty: Boolean;
    property Value: Double read GetValue write SetValue;
    property Decimals: Integer read FDecimals write SetDecimals default 2;
    property UseThousands: Boolean read FUseThousands write SetUseThousands default True;
    property MinValue: Double read FMinValue write SetMinValue;
    property MaxValue: Double read FMaxValue write SetMaxValue;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property Alignment default taRightJustify;
  end;

  { TTyNumericEdit publishes TTyCustomNumericEdit's properties; everything lives in TTyCustomNumericEdit. }
  TTyNumericEdit = class(TTyCustomNumericEdit)
  published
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
    property Text;
    property ReadOnly;
    property MaxLength;
    property PasswordChar;
    property EchoMode;
    property HideSelection;
    property AutoSelect;
    property TextHint;
    property Alignment;
    property NumbersOnly;
    property Align;
    property Anchors;
    property OnChange;
    property Decimals;
    property UseThousands;
    property MinValue;
    property MaxValue;
    property AcceptExpressions;
    property DisplayFormat;
    property EmptyAllowed;
    property LargeStep;
    property SmallStep;
    property Wrap;
    property OnInvalidExpression;
  end;

implementation

uses
  Math, tyControls.Types, tyControls.UndoStack, tyControls.Calculator;

{ The sign runs of an expression in the one form TyEvalExpr reads: a binary operator, then at
  most one unary minus ('2--3' -> '2+3', '2*-+3' -> '2*-3', '--3' -> '3'). A number's
  exponent ('1E-5') is the number's. }
function NormalizeSigns(const S: string): string;
var
  i, n: Integer;
  c: Char;
  expectOperand, neg: Boolean;
begin
  Result := '';
  n := Length(S);
  i := 1;
  expectOperand := True;
  while i <= n do
  begin
    c := S[i];
    if c in ['0'..'9', '.'] then
    begin
      while (i <= n) and (S[i] in ['0'..'9', '.']) do
      begin
        Result := Result + S[i];
        Inc(i);
      end;
      if (i <= n) and (S[i] in ['e', 'E']) then
      begin
        Result := Result + S[i];
        Inc(i);
        if (i <= n) and (S[i] in ['+', '-']) then
        begin
          Result := Result + S[i];
          Inc(i);
        end;
        while (i <= n) and (S[i] in ['0'..'9']) do
        begin
          Result := Result + S[i];
          Inc(i);
        end;
      end;
      expectOperand := False;
    end
    else if c in ['+', '-'] then
    begin
      neg := False;
      if not expectOperand then
      begin
        neg := c = '-';   // the binary operator
        Inc(i);
      end;
      while (i <= n) and (S[i] in ['+', '-']) do
      begin
        if S[i] = '-' then neg := not neg;
        Inc(i);
      end;
      if expectOperand then
      begin
        if neg then Result := Result + '-';
      end
      else
      begin
        if neg then Result := Result + '-' else Result := Result + '+';
        expectOperand := True;
      end;
    end
    else
    begin
      Result := Result + c;
      expectOperand := c in ['*', '/'];   // anything else TyEvalExpr refuses
      Inc(i);
    end;
  end;
end;

function TyEvalNumberExpr(const AExpr: string; out AValue: Double): Boolean;
var
  s, inner: string;
  open, close: Integer;
  v: Double;
  fs: TFormatSettings;
begin
  Result := False;
  AValue := 0;
  s := StringReplace(StringReplace(AExpr, ' ', '', [rfReplaceAll]), #9, '', [rfReplaceAll]);
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  fs.ThousandSeparator := #0;
  { Innermost parenthesis first: the last '(' and the ')' after it hold none. Its value takes
    its place, written so TyEvalExpr reads it back exactly (17 digits). }
  repeat
    open := LastDelimiter('(', s);
    if open = 0 then Break;
    close := Pos(')', Copy(s, open + 1, MaxInt));
    if close = 0 then Exit;   // '(' never closed
    close := close + open;
    { No implicit multiplication: '2(3)', '(2)3' and ')(' are no expression. }
    if (open > 1) and not (s[open - 1] in ['+', '-', '*', '/', '(']) then Exit;
    if (close < Length(s)) and not (s[close + 1] in ['+', '-', '*', '/', ')']) then Exit;
    inner := Copy(s, open + 1, close - open - 1);
    if not TyEvalExpr(NormalizeSigns(inner), v) then Exit;
    s := Copy(s, 1, open - 1) + FloatToStrF(v, ffGeneral, 17, 0, fs) + Copy(s, close + 1, MaxInt);
  until False;
  if Pos(')', s) > 0 then Exit;   // ')' never opened
  Result := TyEvalExpr(NormalizeSigns(s), AValue);
  if not Result then AValue := 0;
end;

{ Whether a typed text is an expression rather than a number: an operator or a parenthesis
  anywhere, or a minus past the sign. }
function IsExpressionText(const AText: string): Boolean;
var
  s: string;
  i: Integer;
begin
  s := Trim(AText);
  for i := 1 to Length(s) do
    if (s[i] in ['+', '*', '/', '(', ')']) or ((s[i] = '-') and (i > 1)) then Exit(True);
  Result := False;
end;

procedure TTyCustomNumericEdit.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  { #130: CharCase was published on every numeric edit (TTyNumericEdit, TTyCurrencyEdit,
    TTyCalcEdit, TTyFloatSpinEdit, TTyTrackEdit and the DB ones). }
  TyDefineRetiredProperties(Filer, ['CharCase']);
end;

function TyFormatNumber(AValue: Double; ADecimals: Integer;
  AThousands, ADecimalSep: Char; AUseThousands: Boolean): string;
var
  fs: TFormatSettings;
  s, intPart, fracPart, grp: string;
  dot, i, cnt: Integer;
  neg: Boolean;
begin
  if ADecimals < 0 then ADecimals := 0;
  neg := AValue < 0;
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  fs.ThousandSeparator := #0;
  s := FloatToStrF(Abs(AValue), ffFixed, 15, ADecimals, fs);
  dot := Pos('.', s);
  if dot > 0 then
  begin
    intPart := Copy(s, 1, dot - 1);
    fracPart := Copy(s, dot + 1, MaxInt);
  end
  else
  begin
    intPart := s;
    fracPart := '';
  end;
  if AUseThousands and (AThousands <> #0) then
  begin
    grp := '';
    cnt := 0;
    for i := Length(intPart) downto 1 do
    begin
      grp := intPart[i] + grp;
      Inc(cnt);
      if (cnt mod 3 = 0) and (i > 1) then grp := AThousands + grp;
    end;
    intPart := grp;
  end;
  Result := intPart;
  if ADecimals > 0 then Result := Result + ADecimalSep + fracPart;
  if neg and (Result <> '0') then Result := '-' + Result;
end;

function TyParseNumber(const AText: string; AThousands, ADecimalSep: Char;
  out AValue: Double): Boolean;
var
  fs: TFormatSettings;
  s: string;
  i: Integer;
  c: Char;
begin
  s := '';
  for i := 1 to Length(AText) do
  begin
    c := AText[i];
    if c = AThousands then Continue;
    if c = ADecimalSep then c := '.';
    if c in ['0'..'9', '.', '-', '+'] then s := s + c;
  end;
  fs := DefaultFormatSettings;
  fs.DecimalSeparator := '.';
  Result := TryStrToFloat(s, AValue, fs);
  if not Result then AValue := 0;
end;

{ TTyCustomNumericEdit }

constructor TTyCustomNumericEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FDecimals := 2;
  FThousands := ',';
  FDecimalSep := '.';
  FUseThousands := True;
  FMinValue := 0;
  FMaxValue := 0;
  Alignment := taRightJustify;   // numbers read right-aligned
  Text := Formatted(0, True);
end;

function TTyCustomNumericEdit.ClampVal(AValue: Double): Double;
begin
  Result := AValue;
  if FMaxValue > FMinValue then
  begin
    if Result < FMinValue then Result := FMinValue
    else if Result > FMaxValue then Result := FMaxValue;
  end;
end;

function TTyCustomNumericEdit.Formatted(AValue: Double; AGroup: Boolean): string;
begin
  Result := TyFormatNumber(AValue, FDecimals, FThousands, FDecimalSep,
    AGroup and FUseThousands);
end;

function TTyCustomNumericEdit.GetValue: Double;
var
  s: string;
begin
  if FHasPendingValue then Exit(FPendingValue);   // still loading: what was streamed in
  { The decoration comes off first, as text, before the character filter: a symbol such as
    'Fr.', 'kr.' or 'US$1' carries characters the filter keeps, and 'Fr.1,234.50' filtered
    whole is '.1234.50' -- not a number, so the value read 0, and the next reformat (focusing
    the field is one) wrote that 0 back. (ReadNumber.) }
  s := StripDecoration(Text);
  if ReadNumber(Text, Result) then
    Result := ClampVal(Result)
  else if Trim(s) = '' then
    Result := ClampVal(0)       { an emptied field is 0, as it always was }
  else
    { #159: malformed text such as '1.2.3' or '-' is no number: the field keeps the last
      value it showed, as LCL's spin edits go back to theirs. It read 0, and the reformat on
      blur wrote that 0 over the user's value. }
    Result := FLastValue;
end;

procedure TTyCustomNumericEdit.SetValue(const AValue: Double);
var
  s: string;
begin
  { While a form is loading, hold the value until Loaded. Value is kept as the text it formats
    to, so a Value read before Decimals, MinValue or MaxValue would be rounded to the default 2
    places, or clamped by half a range, for good. TTyNumericEdit streams Text and not Value,
    but a descendant of the custom class may publish Value in any order (issue #8); this
    makes the order not matter. }
  if csLoading in ComponentState then
  begin
    FPendingValue := AValue;
    FHasPendingValue := True;
    Exit;
  end;
  FLastValue := ClampVal(AValue);
  s := ShowForm(FLastValue, not Focused);
  NoteDisplay(s, FLastValue, not Focused);
  Text := s;
end;

procedure TTyCustomNumericEdit.Loaded;
begin
  inherited Loaded;
  if FHasPendingValue then
  begin
    FHasPendingValue := False;
    SetValue(FPendingValue);
  end
  else
    { The one display the setters skipped while the form was read: grouped, clamped, decorated
      under the properties as they finally are. }
    if not Focused then Reformat(True);
end;

procedure TTyCustomNumericEdit.Reformat(AGroup: Boolean);
begin
  if FEmptyAllowed and (Trim(Text) = '') then Exit;   { "no value" is not a zero }
  { Re-deriving the DISPLAY from the value the field already holds is the control's own
    bookkeeping, not the program overwriting the user's work — but it goes through the
    published Text setter, whose contract is to clear Modified. So save and restore the
    dirty flag around it: otherwise tabbing out of a numeric field silently un-marks the
    value the user had just finished typing, which is exactly the field an enable-Save
    reads. TTySpinEdit.CommitEdit does the same around its own reformat, and the two
    spin-shaped controls have to answer "did the user touch this" the same way. }
  ShowValue(GetValue, AGroup);
end;

procedure TTyCustomNumericEdit.ShowValue(AValue: Double; AGroup: Boolean);
var
  WasModified, same: Boolean;
  s: string;
  was, now: Double;
begin
  { While a form is read, Text arrives before the properties that shape it (Decimals, the
    currency symbol ...), so a text parsed then would be parsed under the defaults: 'Fr.1,234.50'
    read before CurrencySymbol = 'Fr.' came out 0. }
  if csLoading in ComponentState then Exit;
  FLastValue := AValue;
  s := ShowForm(AValue, AGroup);
  { #159: the same number shown another way -- grouped on the blur, plain on the focus -- is no
    change. It went through Text :=, so taking or leaving the focus fired OnChange and took an
    undo step. A number that moved (clamped, rounded, an emptied field read as 0) still is.
    #437: DisplayFormat's text stands for the held value whatever it reads as, and an
    evaluated expression is its result shown as a number. }
  same := ReadNumber(Text, was);
  if same then
  begin
    if AGroup and (FDisplayFormat <> '') then now := HeldValue(AValue)
    else same := TyParseNumber(StripDecoration(s), FThousands, FDecimalSep, now);
    same := same and (was = now);
  end;
  NoteDisplay(s, AValue, AGroup);
  if same then
    SetDisplayText(s)
  else
  begin
    WasModified := Modified;
    Text := s;
    Modified := WasModified;
  end;
end;

function TTyCustomNumericEdit.ApplyUserValue(AValue: Double; ANewStep: Boolean): Boolean;
var
  s: string;
begin
  FLastValue := ClampVal(AValue);
  s := ShowForm(FLastValue, not Focused);
  Result := s <> Text;
  if not Result then Exit;
  if ANewStep then BeginUndoStep(uskNone);   // a step of its own
  NoteDisplay(s, FLastValue, not Focused);
  SetDisplayText(s);
  DoChange;   // not by code: Modified, OnChange
end;

function TTyCustomNumericEdit.StripDecoration(const AText: string): string;
begin
  Result := AText;
end;

procedure TTyCustomNumericEdit.SetDecimals(const AValue: Integer);
var v: Integer;
begin
  v := AValue;
  if v < 0 then v := 0;
  if FDecimals = v then Exit;
  FDecimals := v;
  if not Focused then Reformat(True);
end;

procedure TTyCustomNumericEdit.SetUseThousands(const AValue: Boolean);
begin
  if FUseThousands = AValue then Exit;
  FUseThousands := AValue;
  if not Focused then Reformat(True);
end;

procedure TTyCustomNumericEdit.SetMinValue(const AValue: Double);
begin
  if FMinValue = AValue then Exit;
  FMinValue := AValue;
  if not Focused then Reformat(True);
end;

procedure TTyCustomNumericEdit.SetMaxValue(const AValue: Double);
begin
  if FMaxValue = AValue then Exit;
  FMaxValue := AValue;
  if not Focused then Reformat(True);
end;

function TTyCustomNumericEdit.AcceptsChar(C: Char): Boolean;
begin
  Result := (C in ['0'..'9']) or (C = '-') or ((C = FDecimalSep) and (FDecimals > 0))
    or (FAcceptExpressions and (C in ['+', '*', '/', '(', ')', ' ']));
end;

procedure TTyCustomNumericEdit.UTF8KeyPress(var UTF8Key: TUTF8Char);
begin
  if Length(UTF8Key) = 1 then
  begin
    if AcceptsChar(UTF8Key[1]) then
      inherited UTF8KeyPress(UTF8Key)
    else
      UTF8Key := '';   // reject any other printable char
  end
  else
    UTF8Key := '';      // reject multi-byte (non-numeric) input
end;

function TTyCustomNumericEdit.FilterInsert(const AText: string): string;
var
  s: string;
  i: Integer;
begin
  s := inherited FilterInsert(AText);
  Result := '';
  { Byte by byte: every byte of a multi-byte character is >= $80, so none is accepted and a
    character is dropped whole. }
  for i := 1 to Length(s) do
    if AcceptsChar(s[i]) then
      Result := Result + s[i];
end;

procedure TTyCustomNumericEdit.DoEnter;
begin
  Reformat(False);      // strip grouping so the raw number is easy to edit
  inherited DoEnter;
end;

procedure TTyCustomNumericEdit.DoExit;
begin
  { GetValue already clamps, so this IS Reformat(True) — routed through it rather than
    spelled out again so the blur re-display gets the same dirty-flag treatment as every
    other reformat here, and cannot drift from it later. }
  CommitExpression;
  Reformat(True);   // clamp + regroup on blur
  inherited DoExit;
end;

{ ---- #437 ---- }

procedure TTyCustomNumericEdit.SetDisplayFormat(const AValue: string);
begin
  if FDisplayFormat = AValue then Exit;
  FDisplayFormat := AValue;
  if not Focused then Reformat(True);
end;

function TTyCustomNumericEdit.SmallStepStored: Boolean;
begin
  Result := FSmallStep <> 0;
end;

function TTyCustomNumericEdit.LargeStepStored: Boolean;
begin
  Result := FLargeStep <> 0;
end;

function TTyCustomNumericEdit.HeldValue(AValue: Double): Double;
begin
  if not TyParseNumber(Formatted(AValue, False), FThousands, FDecimalSep, Result) then
    Result := AValue;
end;

function TTyCustomNumericEdit.ShowForm(AValue: Double; AGroup: Boolean): string;
var
  fs: TFormatSettings;
begin
  if AGroup and (FDisplayFormat <> '') then
  begin
    fs := DefaultFormatSettings;
    fs.DecimalSeparator := FDecimalSep;
    fs.ThousandSeparator := FThousands;
    Result := FormatFloat(FDisplayFormat, HeldValue(AValue), fs);
  end
  else
    Result := Formatted(AValue, AGroup);
end;

procedure TTyCustomNumericEdit.NoteDisplay(const AText: string; AValue: Double; AGroup: Boolean);
begin
  if AGroup and (FDisplayFormat <> '') then
  begin
    FDisplayShown := AText;
    FDisplayValue := HeldValue(AValue);
  end
  else
    FDisplayShown := '';
end;

function TTyCustomNumericEdit.ReadNumber(const AText: string; out AValue: Double): Boolean;
var
  s, e: string;
  i: Integer;
begin
  if (FDisplayShown <> '') and (AText = FDisplayShown) then
  begin
    AValue := FDisplayValue;
    Exit(True);
  end;
  s := StripDecoration(AText);
  if FAcceptExpressions and IsExpressionText(s) then
  begin
    { The field's separators to the evaluator's: no grouping, '.' for the point. }
    e := '';
    for i := 1 to Length(s) do
      if s[i] = FThousands then Continue
      else if s[i] = FDecimalSep then e := e + '.'
      else e := e + s[i];
    Result := EvaluateExpression(e, AValue);
  end
  else
    Result := TyParseNumber(s, FThousands, FDecimalSep, AValue);
end;

function TTyCustomNumericEdit.EvaluateExpression(const AExpression: string;
  out AValue: Double): Boolean;
begin
  Result := TyEvalNumberExpr(AExpression, AValue);
end;

procedure TTyCustomNumericEdit.InvalidExpression;
begin
  if Assigned(FOnInvalidExpression) then FOnInvalidExpression(Self);
end;

procedure TTyCustomNumericEdit.CommitExpression;
var
  v: Double;
begin
  if not FAcceptExpressions then Exit;
  if ComponentState * [csLoading, csDestroying] <> [] then Exit;
  if Trim(StripDecoration(Text)) = '' then Exit;
  if not ReadNumber(Text, v) then InvalidExpression;
end;

procedure TTyCustomNumericEdit.EditingDone;
begin
  if FAcceptExpressions and not IsEmpty then
  begin
    CommitExpression;
    { The result in place of what was typed: the plain number, as the focused field shows. }
    Reformat(not Focused);
  end;
  inherited EditingDone;
end;

function TTyCustomNumericEdit.IsEmpty: Boolean;
begin
  Result := Trim(StripDecoration(Text)) = '';
end;

procedure TTyCustomNumericEdit.StepValue(ADelta: Double);
var
  prev, next: Double;
begin
  { ReadOnly locks the value entirely -- the arrows included, as LCL's spin edits. }
  if ReadOnly or (ADelta = 0) then Exit;
  prev := Value;
  next := ClampVal(prev + ADelta);
  { A step from a boundary wraps. An interior step may round to the current value. }
  if FWrap and (FMaxValue > FMinValue) then
    if (ADelta > 0) and (prev >= FMaxValue) then next := FMinValue
    else if (ADelta < 0) and (prev <= FMinValue) then next := FMaxValue;
  Value := next;
  { The arrows are the user editing, exactly like typing -- and the Value write above went
    through the published Text setter, whose contract is to CLEAR Modified. }
  Modified := True;
end;

procedure TTyCustomNumericEdit.KeyDown(var Key: Word; Shift: TShiftState);
var
  d: Double;
begin
  { inherited FIRST, and the keys are read out of Key AFTERWARDS: the application's OnKeyDown
    runs inside it, so a handler that zeroes Key vetoes the step and one that remaps it is
    obeyed. }
  inherited KeyDown(Key, Shift);
  if not IsEnabled then Exit;
  case Key of
    VK_UP: d := FSmallStep;
    VK_DOWN: d := -FSmallStep;
    VK_PRIOR: d := FLargeStep;
    VK_NEXT: d := -FLargeStep;
  else
    d := 0;
  end;
  if d <> 0 then
  begin
    StepValue(d);
    Key := 0;
  end;
end;

function TTyCustomNumericEdit.WheelSteps: Boolean;
begin
  Result := Focused;
end;

function TTyCustomNumericEdit.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
begin
  if not IsEnabled then Exit(False);
  // The application's OnMouseWheel runs first; if it consumed the notch, stop.
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  { Read-only, no step, or a field that does not take the wheel: the notch stays UNHANDLED so
    an enclosing scroll box still gets it. }
  if ReadOnly or (FSmallStep = 0) or (WheelDelta = 0) or not WheelSteps then Exit(False);
  if WheelDelta > 0 then
    StepValue(FSmallStep)
  else
    StepValue(-FSmallStep);
  Result := True;
end;

end.
