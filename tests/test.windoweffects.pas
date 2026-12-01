unit test.windoweffects;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, fpcunit, testregistry, Forms,
  {$IFDEF LCLWin32}Windows, Registry,{$ENDIF}
  tyControls.Types, tyControls.StyleModel, tyControls.WindowEffects;
type
  { The Win32 frame model (#313), pinned on its own: the platform code that carries it out is
    tested on real windows in test.win32.fullclient, but the RULE is a table. }
  TNcFrameModelTest = class(TTestCase)
  published
    procedure TestTheModelTable;
    procedure TestTheFrameModeIsAToken;
    procedure TestThisWindowsIsToldApart;
  end;

  TWindowEffectsTest = class(TTestCase)
  published
    procedure TestWindowShadowParsesTrue;
    procedure TestWindowShadowAbsentIsNotPresent;
    procedure TestRadiusToCornerPref;
    procedure TestApplyIsNoOpWhenNoHandle;
    procedure TestDefaultsOnWhenTokensAbsent;
    procedure TestBorderRadiusZeroTurnsCornersOff;
    procedure TestWindowShadowFalseTurnsShadowOff;
    procedure TestMergeCopiesWindowShadowValue;
    { The TyLastWindowEffect/TyWindowEffectApplies seam: records REAL applies only (a window
      handle existed), verbatim. This is what lets the form-level tests in test.form pin that a
      theme's / StyleOverride's window-shadow + border-radius actually reach the platform apply
      layer — the exact seam the forum "window-shadow: false is ignored" bug slipped past. }
    procedure TestApplySeamSkipsWhenNoHandle;
    procedure TestApplySeamRecordsEffectVerbatim;
    { Windows only (Ignore elsewhere): read DWMWA_NCRENDERING_ENABLED back from the REAL HWND
      after each apply. This pins the actual DWM mechanism of the fix — window-shadow:false must
      DISABLE per-window NC rendering (the standard frame shadow of a resizable TTyForm ignores
      the DwmExtendFrameIntoClientArea margins entirely), and a later shadow-on flip must
      re-enable it on the SAME window. Without this read-back, deleting the
      DWMWA_NCRENDERING_POLICY call would survive every headless test and only die on a real
      screenshot. }
    procedure TestShadowTogglesNcRenderingOnRealWindow;
  end;
implementation

{ The console runner never calls Application.Initialize, so widget window classes are
  unregistered and CreateHandle fails with 1407. Lazy one-shot init, only for the tests that
  need a REAL native window — the same pattern (and reasoning) as test.base's NeedWidgetSet. }
var
  WidgetSetReady: Boolean = False;

procedure NeedWidgetSet;
begin
  if WidgetSetReady then Exit;
  Forms.Application.Initialize;
  WidgetSetReady := True;
end;

procedure TNcFrameModelTest.TestTheModelTable;
{ #313. The whole Win32 frame policy, pinned as a table rather than re-derived: for every OS kind,
  composition state, shadow and window-frame value the model; and for each of those, with and
  without Resizable and maximize, whether the window carries WS_CAPTION and whether its resize
  zone lies inside the client (the children then let it through).

  The model column, row by row:
    - window-shadow: false -> no frame, whatever else (the DWM does not render the frame then);
    - XP (no DWM) -> no frame, whatever else;
    - window-frame: system -> the system frame of before #313: top-only, all four on Vista / 7;
    - auto -> top-only on 11; full-client on Vista..10 with composition; no frame on Vista / 7
      with composition off (8 / 10 cannot switch it off -- the row is there for completeness). }
const
  M: array[TTyOsFrameKind, Boolean {composition}, Boolean {shadow}, TTyWindowFrameMode] of TTyNcFrameModel = (
    // ofkNoDwm (XP)
    ( ( (nfmNoFrame, nfmNoFrame), (nfmNoFrame, nfmNoFrame) ),       // composition off: shadow off / on
      ( (nfmNoFrame, nfmNoFrame), (nfmNoFrame, nfmNoFrame) ) ),     // composition on
    // ofkAeroGlass (Vista / 7)
    ( ( (nfmNoFrame, nfmNoFrame), (nfmNoFrame, nfmSystemFrame) ),
      ( (nfmNoFrame, nfmNoFrame), (nfmFullClient, nfmSystemFrame) ) ),
    // ofkThinFrame (8 / 10)
    ( ( (nfmNoFrame, nfmNoFrame), (nfmNoFrame, nfmTopOnly) ),
      ( (nfmNoFrame, nfmNoFrame), (nfmFullClient, nfmTopOnly) ) ),
    // ofkHiddenBorder (11)
    ( ( (nfmNoFrame, nfmNoFrame), (nfmTopOnly, nfmTopOnly) ),
      ( (nfmNoFrame, nfmNoFrame), (nfmTopOnly, nfmTopOnly) ) ));
  ModelName: array[TTyNcFrameModel] of string = ('system-frame', 'top-only', 'full-client', 'no-frame');
var
  os: TTyOsFrameKind;
  comp, shadow, resiz, maxed: Boolean;
  mode: TTyWindowFrameMode;
  f: TTyNcFrame;
  row: string;
begin
  for os := Low(TTyOsFrameKind) to High(TTyOsFrameKind) do
    for comp := False to True do
      for shadow := False to True do
        for mode := Low(TTyWindowFrameMode) to High(TTyWindowFrameMode) do
          for resiz := False to True do
            for maxed := False to True do
            begin
              f := TyNcFrameFor(os, comp, shadow, resiz, maxed, mode);
              row := Format('os=%d comp=%s shadow=%s mode=%d resizable=%s maximized=%s: ',
                [Ord(os), BoolToStr(comp, True), BoolToStr(shadow, True), Ord(mode),
                 BoolToStr(resiz, True), BoolToStr(maxed, True)]);
              AssertEquals(row + 'model', ModelName[M[os, comp, shadow, mode]], ModelName[f.Model]);
              AssertEquals(row + 'caption',
                resiz and (f.Model in [nfmTopOnly, nfmFullClient]), f.Caption);
              AssertEquals(row + 'zone in the client',
                resiz and (not maxed) and (f.Model in [nfmFullClient, nfmNoFrame]), f.ZoneInClient);
            end;
end;

procedure TNcFrameModelTest.TestTheFrameModeIsAToken;
var
  Ms: TTyStyleModel;
  S: TTyStyleSet;
begin
  // Red if window-frame stops parsing, or an unknown value is taken for one of the two.
  Ms := TTyStyleModel.Create;
  try
    Ms.LoadFromCss('TyForm { window-frame: system; } A { window-frame: auto; } B { window-frame: frame; }');
    S := Ms.ResolveStyle('TyForm', '', []);
    AssertTrue('system: present', tpWindowFrame in S.Present);
    AssertTrue('system', S.WindowFrame = wfmSystem);
    AssertTrue('resolves to the effect', TyResolveWindowEffect(S, False).FrameMode = wfmSystem);
    S := Ms.ResolveStyle('A', '', []);
    AssertTrue('auto: present', tpWindowFrame in S.Present);
    AssertTrue('auto', S.WindowFrame = wfmAuto);
    S := Ms.ResolveStyle('B', '', []);
    AssertFalse('an unknown value is not taken', tpWindowFrame in S.Present);
    AssertTrue('absent -> auto', TyResolveWindowEffect(S, False).FrameMode = wfmAuto);
  finally
    Ms.Free;
  end;
end;

{$IFDEF LCLWin32}
{ The running Windows' build as the registry has it -- a different source from the
  RtlGetVersion the library reads, and one compatibility shims do not rewrite. 0 when unreadable. }
function RegistryBuild: Integer;
var
  r: TRegistry;
begin
  Result := 0;
  r := TRegistry.Create(KEY_READ);
  try
    r.RootKey := HKEY_LOCAL_MACHINE;
    if r.OpenKeyReadOnly('SOFTWARE\Microsoft\Windows NT\CurrentVersion') then
      Result := StrToIntDef(r.ReadString('CurrentBuildNumber'), 0);
  finally
    r.Free;
  end;
end;
{$ENDIF}

procedure TNcFrameModelTest.TestThisWindowsIsToldApart;
begin
  // Red if the build check goes wrong either way: a detection that always says 11 turns the
  // feature off for everyone, one that never does gives 11 the wrong model. The expected kind
  // comes from a source the detection does not read -- the registry's CurrentBuildNumber, not
  // RtlGetVersion -- and only for 8 and later (the RTL's own version is truthful below its cap).
  {$IFDEF LCLWin32}
  if (Win32MajorVersion > 6) or ((Win32MajorVersion = 6) and (Win32MinorVersion >= 2)) then
  begin
    if RegistryBuild >= 22000 then
      AssertTrue('Windows 11 by the registry: ofkHiddenBorder', TyOsFrameKind = ofkHiddenBorder)
    else
    begin
      AssertTrue('setup: the registry has a build', RegistryBuild >= 9200);
      AssertTrue('Windows 8 / 10 by the registry (build ' + IntToStr(RegistryBuild) + '): ofkThinFrame',
        TyOsFrameKind = ofkThinFrame);
    end;
    AssertTrue('composition is on from 8 on', TyDwmComposition);
  end;
  {$ENDIF}
  TyTestOsFrame.Active := True;
  try
    TyTestOsFrame.Kind := ofkAeroGlass;
    TyTestOsFrame.Composition := False;
    AssertTrue('the seam answers the kind', TyOsFrameKind = ofkAeroGlass);
    AssertFalse('the seam answers the composition', TyDwmComposition);
  finally
    TyTestOsFrame.Active := False;
  end;
end;

procedure TWindowEffectsTest.TestWindowShadowParsesTrue;
var M: TTyStyleModel; S: TTyStyleSet;
begin
  M := TTyStyleModel.Create;
  try
    M.LoadFromCss('TyForm { window-shadow: true; }');
    S := M.ResolveStyle('TyForm', '', []);
    AssertTrue('tpWindowShadow present', tpWindowShadow in S.Present);
    AssertTrue('WindowShadow = true', S.WindowShadow);
  finally M.Free; end;
end;
procedure TWindowEffectsTest.TestWindowShadowAbsentIsNotPresent;
var M: TTyStyleModel; S: TTyStyleSet;
begin
  M := TTyStyleModel.Create;
  try
    M.LoadFromCss('TyForm { background: #FFFFFF; }');
    S := M.ResolveStyle('TyForm', '', []);
    AssertFalse('tpWindowShadow not present', tpWindowShadow in S.Present);
  finally M.Free; end;
end;
procedure TWindowEffectsTest.TestRadiusToCornerPref;
begin
  // 0 -> 1 (DONOTROUND), 1..5 -> 3 (ROUNDSMALL), >5 -> 2 (ROUND)
  AssertEquals('0 -> donotround', 1, TyRadiusToCornerPref(0, False));
  AssertEquals('4 -> roundsmall', 3, TyRadiusToCornerPref(4, False));
  AssertEquals('8 -> round', 2, TyRadiusToCornerPref(8, False));
  AssertEquals('maximized -> donotround', 1, TyRadiusToCornerPref(8, True));
end;
procedure TWindowEffectsTest.TestApplyIsNoOpWhenNoHandle;
var F: TForm; E: TTyWindowEffect;
begin
  F := TForm.CreateNew(nil);   // no Show -> HandleAllocated False (headless)
  try
    E.RadiusPx := 8; E.Shadow := True; E.Maximized := False;
    TyApplyWindowEffects(F, E);   // must NOT raise
    AssertTrue('no-op safe with no handle', True);
  finally F.Free; end;
end;
procedure TWindowEffectsTest.TestDefaultsOnWhenTokensAbsent;
var M: TTyStyleModel; E: TTyWindowEffect;
begin
  M := TTyStyleModel.Create;
  try
    M.LoadFromCss('TyForm { background: #FFFFFF; }');     // no radius, no window-shadow
    E := TyResolveWindowEffect(M.ResolveStyle('TyForm', '', []), False);
    AssertEquals('default radius on', TyDefaultWindowRadiusPx, E.RadiusPx);
    AssertTrue('default shadow on', E.Shadow);
  finally M.Free; end;
end;
procedure TWindowEffectsTest.TestBorderRadiusZeroTurnsCornersOff;
var M: TTyStyleModel; E: TTyWindowEffect;
begin
  M := TTyStyleModel.Create;
  try
    M.LoadFromCss('TyForm { border-radius: 0; }');        // present-with-0 -> opt out
    E := TyResolveWindowEffect(M.ResolveStyle('TyForm', '', []), False);
    AssertEquals('corners off via border-radius:0', 0, E.RadiusPx);
  finally M.Free; end;
end;
procedure TWindowEffectsTest.TestWindowShadowFalseTurnsShadowOff;
var M: TTyStyleModel; E: TTyWindowEffect;
begin
  M := TTyStyleModel.Create;
  try
    M.LoadFromCss('TyForm { window-shadow: false; }');
    E := TyResolveWindowEffect(M.ResolveStyle('TyForm', '', []), False);
    AssertFalse('shadow off via window-shadow:false', E.Shadow);
  finally M.Free; end;
end;
procedure TWindowEffectsTest.TestMergeCopiesWindowShadowValue;
var M: TTyStyleModel; base, over: TTyStyleSet;
begin
  // Regression: TyMergeStyleSet must copy the WindowShadow VALUE under tpWindowShadow,
  // not just union the present-flag (else a per-instance window-shadow:false is lost).
  M := TTyStyleModel.Create;
  try
    M.LoadFromCss('A { window-shadow: true; } B { window-shadow: false; }');
    base := M.ResolveStyle('A', '', []);
    over := M.ResolveStyle('B', '', []);
    TyMergeStyleSet(base, over);
    AssertTrue('tpWindowShadow present after merge', tpWindowShadow in base.Present);
    AssertFalse('override window-shadow:false copied into base', base.WindowShadow);
  finally M.Free; end;
end;
procedure TWindowEffectsTest.TestApplySeamSkipsWhenNoHandle;
var F: TForm; E: TTyWindowEffect; c0: Cardinal;
begin
  F := TForm.CreateNew(nil);   // no handle -> the guard exits BEFORE the seam records
  try
    E.RadiusPx := 3; E.Shadow := False; E.Maximized := False; E.BorderColorRGB := 0;
    c0 := TyWindowEffectApplies;
    TyApplyWindowEffects(F, E);
    AssertEquals('no-handle apply must not count as a real apply', c0, TyWindowEffectApplies);
  finally F.Free; end;
end;
procedure TWindowEffectsTest.TestApplySeamRecordsEffectVerbatim;
var F: TForm; E: TTyWindowEffect; c0: Cardinal;
begin
  NeedWidgetSet;
  F := TForm.CreateNew(nil);
  try
    F.HandleNeeded;   // real HWND, no Show needed
    AssertTrue('precondition: handle allocated', F.HandleAllocated);
    E.RadiusPx := 5; E.Shadow := False; E.Maximized := True; E.BorderColorRGB := TyDwmColorNone;
    c0 := TyWindowEffectApplies;
    TyApplyWindowEffects(F, E);
    AssertEquals('one real apply counted', c0 + 1, TyWindowEffectApplies);
    AssertEquals('radius recorded verbatim', 5, TyLastWindowEffect.RadiusPx);
    AssertFalse('shadow recorded verbatim', TyLastWindowEffect.Shadow);
    AssertTrue('maximized recorded verbatim', TyLastWindowEffect.Maximized);
  finally F.Free; end;
end;
procedure TWindowEffectsTest.TestShadowTogglesNcRenderingOnRealWindow;
{$IFDEF LCLWin32}
type
  TDwmGetAttr = function(h: HWND; a: DWORD; pv: Pointer; cb: DWORD): HRESULT; stdcall;
const
  DWMWA_NCRENDERING_ENABLED = 1;   // read-only query: is DWM rendering this window's NC?
var
  F: TForm; E: TTyWindowEffect;
  lib: HMODULE; GetAttr: TDwmGetAttr;
  en: BOOL;
begin
  NeedWidgetSet;
  lib := LoadLibrary('dwmapi.dll');
  if lib = 0 then begin Ignore('no dwmapi.dll (pre-Vista)'); Exit; end;
  try
    Pointer(GetAttr) := GetProcAddress(lib, 'DwmGetWindowAttribute');
    if not Assigned(GetAttr) then begin Ignore('no DwmGetWindowAttribute'); Exit; end;
    F := TForm.CreateNew(nil);
    try
      F.HandleNeeded;
      E.RadiusPx := 8; E.Maximized := False; E.BorderColorRGB := TyDwmColorNone;
      // OFF: the shadow of a frame window is DWM NC rendering — margins can't remove it,
      // the policy must. Read the LIVE state back from the window.
      E.Shadow := False;
      TyApplyWindowEffects(F, E);
      en := True;
      if GetAttr(F.Handle, DWMWA_NCRENDERING_ENABLED, @en, SizeOf(en)) <> 0 then
        begin Ignore('DwmGetWindowAttribute failed (no composition?)'); Exit; end;
      AssertFalse('window-shadow:false must DISABLE DWM NC rendering on the window', en);
      // ON again, SAME window: the flip back must re-enable it (a granted opt-out is undoable).
      E.Shadow := True;
      TyApplyWindowEffects(F, E);
      en := False;
      GetAttr(F.Handle, DWMWA_NCRENDERING_ENABLED, @en, SizeOf(en));
      AssertTrue('window-shadow:true must re-enable DWM NC rendering live', en);
      // And OFF once more — the ordering never wedges.
      E.Shadow := False;
      TyApplyWindowEffects(F, E);
      en := True;
      GetAttr(F.Handle, DWMWA_NCRENDERING_ENABLED, @en, SizeOf(en));
      AssertFalse('second opt-out still lands', en);
    finally F.Free; end;
  finally
    FreeLibrary(lib);
  end;
end;
{$ELSE}
begin
  Ignore('DWM NC rendering is a Win32-only mechanism');
end;
{$ENDIF}

initialization
  RegisterTest(TNcFrameModelTest);
  RegisterTest(TWindowEffectsTest);
end.
