program tyenginecheck;
{ #227: the theme engine with no LCL.

  This project asks for no package -- not the LCL, not BGRABitmap -- and has only ../../source
  on its unit path, so it builds only while every unit named below, and all they use, takes
  nothing but FPC's run-time library and FCL. It then does what a host of another kind would:
  loads every built-in theme, resolves styles in each of its modes, and answers for the
  desktop's palette in the LCL's place.

      lazbuild tests/nolcl/tyenginecheck.lpi
      tests/nolcl/tyenginecheck            (exit code 0, last line "ok")

  or straight with the compiler:  fpc -Fu../../source -FUlib tyenginecheck.lpr

  tests/test.engine.nolcl.pas holds the same list of units and reads their uses clauses, which
  is the quick answer inside the test suite; this is the proof. }
{$mode objfpc}{$H+}

uses
  Classes, SysUtils,
  tyControls.Types, tyControls.StrConsts,
  tyControls.Css.Tokens, tyControls.Css.Lexer, tyControls.Css.Values, tyControls.Css.Parser,
  tyControls.Css.Catalog, tyControls.Css.AddOns, tyControls.Css.Complete,
  tyControls.StyleModel, tyControls.DefaultTheme, tyControls.ThemeBundle,
  tyControls.SystemTheme, tyControls.ThemeRegistry,
  tyControls.BuiltinThemes, tyControls.BuiltinThemeData,
  tyControls.ThemeLint, tyControls.DensityPack, tyControls.FontUnits;

var
  Failures: Integer = 0;

procedure Check(ACondition: Boolean; const AWhat: string);
begin
  if ACondition then Exit;
  Inc(Failures);
  WriteLn('FAILED: ', AWhat);
end;

{ A host's palette: a dark window, light text, a selection colour of its own. }
function HostPalette(out AWindow, AWindowText, AHighlight: TTyColor): Boolean;
begin
  AWindow := TyRGB($20, $20, $20);
  AWindowText := TyRGB($F0, $F0, $F0);
  AHighlight := TyRGB($12, $34, $56);
  Result := True;
end;

procedure CheckTheme(const AName: string);
var
  model: TTyStyleModel;
  modes: TStringArray;
  s: TTyStyleSet;
  m: Integer;
begin
  model := TTyStyleModel.Create;
  try
    try
      model.LoadFromCss(TyBuiltinThemeCss(AName));
      modes := model.ModeNames;
      m := 0;
      repeat
        if m < Length(modes) then model.SetMode(modes[m]);
        s := model.ResolveStyle('TyButton', '', []);
        Check(tpBackground in s.Present, AName + ': a button has a background');
        s := model.ResolveStyle('TyButton', 'primary', [tysHover]);
        Check(tpTextColor in s.Present, AName + ': a primary button under the pointer has a text colour');
        s := model.ResolveStyle('TyEdit', '', [tysFocused, tysDisabled]);
        Check(tpTextColor in s.Present, AName + ': a disabled edit has a text colour');
        Inc(m);
      until m >= Length(modes);
      WriteLn(Format('  %-12s %d mode(s)', [AName, Length(modes)]));
    except
      on E: Exception do
        Check(False, AName + ': ' + E.ClassName + ': ' + E.Message);
    end;
  finally
    model.Free;
  end;
end;

var
  names: TStringArray;
  accent: TTyColor;
  css: string;
  i: Integer;
begin
  { No LCL in this program, so nobody has answered for the desktop's palette. }
  Check(not Assigned(TyHostPaletteProbe), 'with no host there is no palette probe');
  Check(TyPaletteScheme = tssUnknown, 'and the palette says nothing of light or dark');
  Check(not TyPaletteAccent(accent), 'nor of an accent');

  TyHostPaletteProbe := @HostPalette;
  Check(TyPaletteScheme = tssDark, 'a host''s dark palette is read as dark');
  Check(TyPaletteAccent(accent) and (accent = TyRGB($12, $34, $56)),
    'and its selection colour as the accent');
  TyHostPaletteProbe := nil;

  Check(TyColorToLCL(TyRGB($12, $34, $56)) = $563412, 'a theme colour as $00BBGGRR');

  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  Check(Length(names) >= 2, 'the built-in themes are there');
  WriteLn('built-in themes: ', Length(names));
  for i := 0 to High(names) do
  begin
    Check(TyResolveThemeCss(names[i], css) and (css <> ''), names[i] + ' is registered');
    CheckTheme(names[i]);
  end;

  Check(TyDensityModernCss <> '', 'the modern density pack is there');
  Check(TyFontPxOf(TyFontSizeFromPx(16)) = 16, 'a size in pixels comes back as it went in');

  if Failures = 0 then
    WriteLn('ok')
  else
    WriteLn(Failures, ' failure(s)');
  Halt(Ord(Failures <> 0));
end.
