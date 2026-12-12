unit test.hotkey;
{$mode objfpc}{$H+}

{ #436: TTyHotKey, VCL's THotKey -- a field the user sets a shortcut in by pressing it. }

interface

uses
  Classes, SysUtils, TypInfo, LCLType, LCLProc, LCLStrConsts, fpcunit, testregistry,
  tyControls.Edit, tyControls.HotKey, tyControls.StrConsts;

type
  THotKeyTest = class(TTestCase)
  private
    FChanges: Integer;
    procedure CountChange(Sender: TObject);
    procedure VetoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
  protected
    procedure SetUp; override;
  published
    procedure TestDefaultsAreTheConstructorValues;
    procedure TestAShortcutIsTakenAsPressed;
    procedure TestAnInvalidCombinationGetsTheModifiers;
    procedure TestTabMovesOnAsInVcl;
    procedure TestBackspaceClears;
    procedure TestModifiersShowWhileHeld;
    procedure TestNothingIsTyped;
    procedure TestReadOnlyAndAVetoTakeNothing;
    procedure TestHotKeyStreams;
  end;

implementation

type
  THkX = class(TTyHotKey)
  public
    function Press(AKey: Word; AShift: TShiftState = []): Word;
    function Release(AKey: Word; AShift: TShiftState = []): Word;
    procedure TypeChar(const C: TUTF8Char);
    function TypeKey: string;
    function ReadClipboardText: string; override;
  end;

  THolder = class(TComponent)
  public
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
  end;

function THkX.Press(AKey: Word; AShift: TShiftState): Word;
begin
  Result := AKey;
  KeyDown(Result, AShift);
end;

function THkX.Release(AKey: Word; AShift: TShiftState): Word;
begin
  Result := AKey;
  KeyUp(Result, AShift);
end;

procedure THkX.TypeChar(const C: TUTF8Char);
var
  k: TUTF8Char;
begin
  k := C;
  UTF8KeyPress(k);
end;

function THkX.TypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

function THkX.ReadClipboardText: string;
begin
  Result := 'pasted';   // never the real clipboard
end;

procedure THolder.GetChildren(Proc: TGetChildProc; Root: TComponent);
var
  i: Integer;
begin
  for i := 0 to ComponentCount - 1 do Proc(Components[i]);
end;

{ THotKeyTest }

procedure THotKeyTest.SetUp;
begin
  FChanges := 0;
end;

procedure THotKeyTest.CountChange(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure THotKeyTest.VetoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Key := 0;
end;

procedure THotKeyTest.TestDefaultsAreTheConstructorValues;
var
  h: THkX;
  pi: PPropInfo;
begin
  h := THkX.Create(nil);
  try
    pi := GetPropInfo(h, 'HotKey');
    AssertNotNull('HotKey is published', pi);
    AssertEquals('HotKey: declared default', pi^.Default, GetOrdProp(h, pi));
    AssertEquals('no shortcut', 0, h.HotKey);
    pi := GetPropInfo(h, 'InvalidKeys');
    AssertEquals('InvalidKeys: declared default', pi^.Default, GetOrdProp(h, pi));
    AssertTrue('InvalidKeys: VCL''s', h.InvalidKeys = [hcNone, hcShift]);
    pi := GetPropInfo(h, 'Modifiers');
    AssertEquals('Modifiers: declared default', pi^.Default, GetOrdProp(h, pi));
    AssertTrue('Modifiers: VCL''s', h.Modifiers = [hkAlt]);
    AssertNotNull('OnChange is published', GetPropInfo(h, 'OnChange'));
    AssertNull('Text is not: the shortcut is the value', GetPropInfo(h, 'Text'));
    AssertEquals('nothing set: the field is empty', '', h.Text);
    AssertEquals('and shows "None"', rsTyHotKeyNone, h.TextHint);
    AssertTrue('a tab stop', h.TabStop);
    AssertEquals('it looks like an edit', 'TyEdit', h.TypeKey);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestAShortcutIsTakenAsPressed;
var
  h: THkX;
begin
  h := THkX.Create(nil);
  try
    h.OnChange := @CountChange;
    AssertEquals('the key is taken: the form''s shortcuts do not see it', 0,
      h.Press(VK_S, [ssCtrl]));
    AssertEquals('Ctrl+S', scCtrl or VK_S, h.HotKey);
    AssertEquals('shown as LCL writes it, in the running language', ShortCutToText(scCtrl or VK_S),
      h.Text);
    AssertEquals('OnChange once', 1, FChanges);
    h.Press(VK_S, [ssCtrl]);
    AssertEquals('the same again is no change', 1, FChanges);
    h.Press(VK_F5, [ssCtrl, ssShift]);
    AssertEquals('Shift+Ctrl+F5', scShift or scCtrl or VK_F5, h.HotKey);
    h.Press(VK_Q, [ssMeta]);
    AssertEquals('Meta+Q (Meta is not in the rule)', scMeta or VK_Q, h.HotKey);
    h.HotKey := scAlt or VK_X;
    AssertEquals('from code: shown', ShortCutToText(scAlt or VK_X), h.Text);
    AssertEquals('and OnChange', 4, FChanges);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestAnInvalidCombinationGetsTheModifiers;
var
  h: THkX;
begin
  h := THkX.Create(nil);
  try
    h.Press(VK_A);
    AssertEquals('a bare key is invalid: it gets Modifiers (Alt)', scAlt or VK_A, h.HotKey);
    h.Press(VK_A, [ssShift]);
    AssertEquals('Shift alone too: Alt instead', scAlt or VK_A, h.HotKey);
    h.Press(VK_A, [ssCtrl, ssAlt]);
    AssertEquals('Ctrl+Alt is valid: kept', scCtrl or scAlt or VK_A, h.HotKey);
    h.Modifiers := [hkCtrl, hkShift];
    h.Press(VK_B);
    AssertEquals('other Modifiers', scShift or scCtrl or VK_B, h.HotKey);
    h.InvalidKeys := [];
    h.Press(VK_B);
    AssertEquals('nothing invalid: the bare key', VK_B, h.HotKey);
    h.InvalidKeys := [hcCtrlAlt];
    h.Modifiers := [hkCtrl];
    h.Press(VK_C, [ssCtrl, ssAlt]);
    AssertEquals('Ctrl+Alt listed: Ctrl instead', scCtrl or VK_C, h.HotKey);
    h.Press(VK_C, [ssCtrl, ssAlt, ssShift]);
    AssertEquals('Shift+Ctrl+Alt is not listed: kept', scShift or scCtrl or scAlt or VK_C, h.HotKey);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestTabMovesOnAsInVcl;
var
  h: THkX;
begin
  h := THkX.Create(nil);
  try
    h.HotKey := scCtrl or VK_S;
    AssertEquals('Tab is left to the form', VK_TAB, h.Press(VK_TAB));
    AssertEquals('Shift+Tab too', VK_TAB, h.Press(VK_TAB, [ssShift]));
    AssertEquals('the hot key stays', scCtrl or VK_S, h.HotKey);
    AssertEquals('Ctrl+Tab is a shortcut', 0, h.Press(VK_TAB, [ssCtrl]));
    AssertEquals('taken', scCtrl or VK_TAB, h.HotKey);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestBackspaceClears;
var
  h: THkX;
begin
  h := THkX.Create(nil);
  try
    h.HotKey := scCtrl or VK_S;
    h.OnChange := @CountChange;
    AssertEquals('Backspace is taken', 0, h.Press(VK_BACK));
    AssertEquals('and clears', 0, h.HotKey);
    AssertEquals('the field shows "None" again', '', h.Text);
    AssertEquals('OnChange', 1, FChanges);
    h.Press(VK_BACK, [ssCtrl]);
    AssertEquals('with a modifier it is a key', scCtrl or VK_BACK, h.HotKey);
    h.Press(VK_DELETE, [ssCtrl]);
    AssertEquals('Ctrl+Delete too', scCtrl or VK_DELETE, h.HotKey);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestModifiersShowWhileHeld;
var
  h: THkX;
begin
  h := THkX.Create(nil);
  try
    h.HotKey := scAlt or VK_X;
    h.OnChange := @CountChange;
    AssertEquals('a modifier alone is taken', 0, h.Press(VK_CONTROL, [ssCtrl]));
    AssertEquals('and shown', SmkcCtrl, h.Text);
    h.Press(VK_SHIFT, [ssCtrl, ssShift]);
    AssertEquals('both, in LCL''s order', SmkcShift + SmkcCtrl, h.Text);
    AssertEquals('the hot key is not changed by them', scAlt or VK_X, h.HotKey);
    AssertEquals('nor is OnChange fired', 0, FChanges);
    h.Release(VK_SHIFT, [ssCtrl, ssShift]);
    AssertEquals('Shift let go: Ctrl still held', SmkcCtrl, h.Text);
    h.Release(VK_CONTROL, [ssCtrl]);
    AssertEquals('all let go: the shortcut again', ShortCutToText(scAlt or VK_X), h.Text);
    h.Press(VK_CONTROL, [ssCtrl]);
    h.Press(VK_K, [ssCtrl]);
    AssertEquals('then a key: the shortcut', ShortCutToText(scCtrl or VK_K), h.Text);
    h.Release(VK_CONTROL, [ssCtrl]);
    AssertEquals('letting go after it keeps it', ShortCutToText(scCtrl or VK_K), h.Text);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestNothingIsTyped;
var
  h: THkX;
begin
  h := THkX.Create(nil);
  try
    h.HotKey := scCtrl or VK_S;
    h.TypeChar('a');
    AssertEquals('a character goes nowhere', ShortCutToText(scCtrl or VK_S), h.Text);
    h.SelectAll;
    h.PasteFromClipboard;
    AssertEquals('nor does a paste', ShortCutToText(scCtrl or VK_S), h.Text);
    AssertEquals('the value is untouched', scCtrl or VK_S, h.HotKey);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestReadOnlyAndAVetoTakeNothing;
var
  h: THkX;
begin
  h := THkX.Create(nil);
  try
    h.ReadOnly := True;
    AssertEquals('read-only: the key goes on to the form', VK_S, h.Press(VK_S, [ssCtrl]));
    AssertEquals('and sets nothing', 0, h.HotKey);
    h.ReadOnly := False;
    h.OnKeyDown := @VetoKey;
    h.Press(VK_S, [ssCtrl]);
    AssertEquals('an OnKeyDown that zeroes the key keeps it', 0, h.HotKey);
  finally
    h.Free;
  end;
end;

procedure THotKeyTest.TestHotKeyStreams;
var
  src, dst: THolder;
  h, r: TTyHotKey;
  ms: TMemoryStream;
  txt: TStringStream;
begin
  src := THolder.Create(nil);
  dst := THolder.Create(nil);
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    src.Name := 'H';
    dst.Name := 'H';
    h := TTyHotKey.Create(src);
    h.Name := 'K';
    h.HotKey := scCtrl or scShift or VK_N;
    h.InvalidKeys := [hcNone];
    h.Modifiers := [hkCtrl];
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    AssertEquals('no Text is written: ' + txt.DataString, 0, Pos('Text', txt.DataString));
    ms.Position := 0;
    ms.ReadComponent(dst);
    r := dst.FindComponent('K') as TTyHotKey;
    AssertEquals('HotKey read', scCtrl or scShift or VK_N, r.HotKey);
    AssertTrue('InvalidKeys read', r.InvalidKeys = [hcNone]);
    AssertTrue('Modifiers read', r.Modifiers = [hkCtrl]);
    AssertEquals('and shown once read', ShortCutToText(scCtrl or scShift or VK_N), r.Text);
  finally
    txt.Free;
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

initialization
  RegisterClass(TTyHotKey);
  RegisterTest(THotKeyTest);

end.
