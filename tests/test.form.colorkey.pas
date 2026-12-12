unit test.form.colorkey;
{$mode objfpc}{$H+}
{ #452. TTyForm's colour key (VCL's TransparentColor / TransparentColorValue): the layered
  window's attributes as Windows holds them, kept across AlphaBlend changes (LCL sets the alpha
  alone) and a recreated window, and the shadow and corners a keyed window goes without. }
interface
uses
  Classes, SysUtils, Controls, Graphics, Forms, LCLType, fpcunit, testregistry,
  {$IFDEF LCLWin32}Windows,{$ENDIF}
  tyControls.Form, tyControls.WindowEffects, tyControls.Transitions;

type
  TFormColorKeyTest = class(TTestCase)
  published
    procedure TestDefaults;
    procedure TestNoWindowNoEffect;
    procedure TestKeyedWindowHasNoShadowNorCorners;
    {$IFDEF LCLWin32}
    procedure TestKeyIsOnTheWindow;
    procedure TestAlphaBlendKeepsTheKey;
    procedure TestKeyOffTakesTheLayerAway;
    procedure TestKeyOffKeepsTheAlpha;
    procedure TestValueChangesTheKey;
    procedure TestRecreatedWindowKeepsTheKey;
    procedure TestFadeKeepsTheKey;
    {$ENDIF}
  end;

implementation

type
  TFormCrack = class(TTyForm);

{$IFDEF LCLWin32}
type
  PTyColorRef = ^COLORREF;

function GetLayeredWindowAttributes(hwnd: HWND; pcrKey: PTyColorRef; pbAlpha: PByte;
  pdwFlags: PDWORD): BOOL; stdcall; external 'user32' name 'GetLayeredWindowAttributes';

procedure ReadLayer(F: TTyForm; out ALayered: Boolean; out AKey: COLORREF; out AAlpha: Byte;
  out AFlags: DWORD);
begin
  ALayered := (GetWindowLongPtrW(F.Handle, GWL_EXSTYLE) and WS_EX_LAYERED) <> 0;
  AKey := 0; AAlpha := 0; AFlags := 0;
  if ALayered then
    GetLayeredWindowAttributes(F.Handle, @AKey, @AAlpha, @AFlags);
end;
{$ENDIF}

function NewForm: TTyForm;
begin
  Forms.Application.Initialize;
  Result := TTyForm.CreateNew(nil);
end;

procedure TFormColorKeyTest.TestDefaults;
var
  f: TTyForm;
begin
  f := NewForm;
  try
    AssertFalse('off', f.TransparentColor);
    AssertEquals('black, as VCL', Integer(clBlack), Integer(f.TransparentColorValue));
    AssertFalse('no alpha', f.AlphaBlend);
    AssertEquals('opaque', 255, f.AlphaBlendValue);
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestNoWindowNoEffect;
var
  f: TTyForm;
begin
  f := NewForm;
  try
    f.TransparentColor := True;          // no window yet: kept, applied when one is made
    AssertTrue('kept', f.TransparentColor);
    AssertFalse('nothing applied without a window', TFormCrack(f).ApplyTransparentColor);
    AssertFalse('the helper refuses no window', TyApplyWindowColorKey(f, True, clFuchsia, False, 255));
    AssertFalse('nor nil', TyApplyWindowColorKey(nil, True, clFuchsia, False, 255));
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestKeyedWindowHasNoShadowNorCorners;
var
  f: TTyForm;
  c0: Cardinal;
begin
  f := NewForm;
  try
    f.HandleNeeded;
    TFormCrack(f).ApplyWindowEffects;
    AssertTrue('a shadow by default', TyLastWindowEffect.Shadow);
    AssertTrue('round corners by default', TyLastWindowEffect.RadiusPx > 0);
    c0 := TyWindowEffectApplies;
    f.TransparentColor := True;
    AssertTrue('turning the key on applied the effects again', TyWindowEffectApplies > c0);
    AssertFalse('keyed: no shadow', TyLastWindowEffect.Shadow);
    AssertEquals('keyed: square corners', 0, TyLastWindowEffect.RadiusPx);
    f.TransparentColor := False;
    AssertTrue('off: the shadow is back', TyLastWindowEffect.Shadow);
    AssertTrue('off: the corners are back', TyLastWindowEffect.RadiusPx > 0);
  finally
    f.Free;
  end;
end;

{$IFDEF LCLWin32}
procedure TFormColorKeyTest.TestKeyIsOnTheWindow;
var
  f: TTyForm;
  layered: Boolean;
  key: COLORREF;
  alpha: Byte;
  flags: DWORD;
begin
  f := NewForm;
  try
    f.HandleNeeded;
    ReadLayer(f, layered, key, alpha, flags);
    AssertFalse('not layered before', layered);
    f.TransparentColorValue := clFuchsia;
    f.TransparentColor := True;
    ReadLayer(f, layered, key, alpha, flags);
    AssertTrue('layered', layered);
    AssertTrue('the colour key', (flags and LWA_COLORKEY) <> 0);
    AssertFalse('no alpha', (flags and LWA_ALPHA) <> 0);
    AssertEquals('the key is fuchsia', $FF00FF, Integer(key));
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestAlphaBlendKeepsTheKey;
var
  f: TTyForm;
  layered: Boolean;
  key: COLORREF;
  alpha: Byte;
  flags: DWORD;
begin
  f := NewForm;
  try
    f.HandleNeeded;
    f.TransparentColorValue := clFuchsia;
    f.TransparentColor := True;
    f.AlphaBlend := True;                // LCL sets the alpha alone: the key must come back
    f.AlphaBlendValue := 200;
    ReadLayer(f, layered, key, alpha, flags);
    AssertTrue('the key survives AlphaBlend', (flags and LWA_COLORKEY) <> 0);
    AssertTrue('with the alpha', (flags and LWA_ALPHA) <> 0);
    AssertEquals('the alpha', 200, alpha);
    AssertEquals('the key', $FF00FF, Integer(key));
    f.AlphaBlend := False;               // LCL drops the layered style
    ReadLayer(f, layered, key, alpha, flags);
    AssertTrue('still layered', layered);
    AssertTrue('the key survives AlphaBlend off', (flags and LWA_COLORKEY) <> 0);
    AssertFalse('no alpha any more', (flags and LWA_ALPHA) <> 0);
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestKeyOffTakesTheLayerAway;
var
  f: TTyForm;
  layered: Boolean;
  key: COLORREF;
  alpha: Byte;
  flags: DWORD;
begin
  f := NewForm;
  try
    f.HandleNeeded;
    f.TransparentColor := True;
    f.TransparentColor := False;
    ReadLayer(f, layered, key, alpha, flags);
    AssertFalse('not layered any more', layered);
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestKeyOffKeepsTheAlpha;
var
  f: TTyForm;
  layered: Boolean;
  key: COLORREF;
  alpha: Byte;
  flags: DWORD;
begin
  f := NewForm;
  try
    f.HandleNeeded;
    f.AlphaBlend := True;
    f.AlphaBlendValue := 128;
    f.TransparentColor := True;
    f.TransparentColor := False;
    ReadLayer(f, layered, key, alpha, flags);
    AssertTrue('layered for the alpha', layered);
    AssertFalse('no key', (flags and LWA_COLORKEY) <> 0);
    AssertTrue('the alpha', (flags and LWA_ALPHA) <> 0);
    AssertEquals('its value', 128, alpha);
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestValueChangesTheKey;
var
  f: TTyForm;
  layered: Boolean;
  key: COLORREF;
  alpha: Byte;
  flags: DWORD;
begin
  f := NewForm;
  try
    f.HandleNeeded;
    f.TransparentColor := True;
    f.TransparentColorValue := RGBToColor(1, 2, 3);
    ReadLayer(f, layered, key, alpha, flags);
    AssertEquals('the new key', $030201, Integer(key));
    f.TransparentColorValue := clWindow;  // a system colour: its RGB now
    ReadLayer(f, layered, key, alpha, flags);
    AssertEquals('a system colour''s RGB', Integer(ColorToRGB(clWindow)), Integer(key));
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestFadeKeepsTheKey;
var
  f: TTyForm;
  layered: Boolean;
  key: COLORREF;
  alpha: Byte;
  flags: DWORD;
  t0: QWord;
begin
  { The library's own fade sets AlphaBlend through TCustomForm, where TTyForm's setters, which
    put the key back, never run; LCL then drops the layered style at the end of the fade. }
  f := NewForm;
  try
    f.SetBounds(100, 100, 200, 150);
    f.TransparentColorValue := clFuchsia;
    f.TransparentColor := True;
    f.HandleNeeded;
    TyFadeIn(f, 40);
    t0 := GetTickCount64;
    repeat
      Application.ProcessMessages;
      Sleep(5);
    until (GetTickCount64 - t0 > 2000) or ((GetTickCount64 - t0 > 150) and not f.AlphaBlend);
    AssertFalse('the fade is over', f.AlphaBlend);
    ReadLayer(f, layered, key, alpha, flags);
    AssertTrue('still layered', layered);
    AssertTrue('the key is back', (flags and LWA_COLORKEY) <> 0);
    AssertEquals('the key', $FF00FF, Integer(key));
    f.Hide;
  finally
    f.Free;
  end;
end;

procedure TFormColorKeyTest.TestRecreatedWindowKeepsTheKey;
var
  f: TTyForm;
  layered: Boolean;
  key: COLORREF;
  alpha: Byte;
  flags: DWORD;
  h: HWND;
begin
  f := NewForm;
  try
    f.TransparentColorValue := clLime;
    f.TransparentColor := True;          // before the window
    f.HandleNeeded;
    ReadLayer(f, layered, key, alpha, flags);
    AssertTrue('applied when the window was made', (flags and LWA_COLORKEY) <> 0);
    AssertEquals('lime', $00FF00, Integer(key));
    h := f.Handle;
    RecreateWnd(f);
    f.HandleNeeded;
    AssertTrue('a new window', h <> f.Handle);
    ReadLayer(f, layered, key, alpha, flags);
    AssertTrue('and it is keyed too', (flags and LWA_COLORKEY) <> 0);
  finally
    f.Free;
  end;
end;
{$ENDIF}

initialization
  RegisterTest(TFormColorKeyTest);
end.
