unit test.engine.nolcl;
{$mode objfpc}{$H+}

{ #227: the theme engine -- the .tycss lexer and parser, the style model, the theme registry and
  the built-in themes -- compiles with no LCL on the unit path, so a host that is not the LCL (a
  browser through WebAssembly was the request) can resolve styles with it.

  Two things keep it that way. This unit reads the uses clauses of the engine's units and takes
  only the run-time library, FCL packages and the engine itself; it is the fast answer, and it
  names the unit and the clause. tests/nolcl/tyenginecheck.lpi is the proof: a program with no
  LCL among its packages that loads every built-in theme and resolves styles with it.

  What the engine cannot know without a host is the desktop's palette, which the LCL reads from
  the widgetset. tyControls.SystemTheme asks TyHostPaletteProbe for it, and tyControls.PlatformWS
  answers for the LCL. }

interface

uses
  Classes, SysUtils, Graphics, fpcunit, testregistry, test.designregistry,
  tyControls.Types, tyControls.SystemTheme, tyControls.PlatformWS, tyControls.Painter;

type
  TEngineWithoutLclTest = class(TTestCase)
  private
    FSavedProbe: TTyHostPaletteProbe;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheUsesReaderSeesEveryClause;
    procedure TestTheEngineUnitsUseNothingOfTheLcl;
    procedure TestWithNoHostThereIsNoPalette;
    procedure TestTheHostsPaletteDecidesSchemeAndAccent;
    procedure TestAHostThatCannotSayIsNotAsked;
    procedure TestAHostThatRaisesIsNotHeard;
    procedure TestTheLclAnswersForItsWidgetset;
    procedure TestTheLclReadsItsSystemColours;
    procedure TestAThemeColourAsAnLclColour;
    procedure TestTheFontStyleOfAWeightLivesWithThePainter;
  end;

{ The units a source text names in its uses clauses, in every conditional branch. }
function TyUsedUnits(const ASource: string): TStringList;

implementation

const
  { The engine. A unit added here promises to stay clear of the LCL. }
  EngineUnits: array[0..18] of string = (
    'tyControls.Types', 'tyControls.StrConsts',
    'tyControls.Css.Tokens', 'tyControls.Css.Lexer', 'tyControls.Css.Values',
    'tyControls.Css.Parser', 'tyControls.Css.Catalog', 'tyControls.Css.AddOns',
    'tyControls.Css.Complete',
    'tyControls.StyleModel', 'tyControls.DefaultTheme', 'tyControls.ThemeBundle',
    'tyControls.SystemTheme', 'tyControls.ThemeRegistry',
    'tyControls.BuiltinThemes', 'tyControls.BuiltinThemeData',
    'tyControls.ThemeLint', 'tyControls.DensityPack', 'tyControls.FontUnits');

  { What the engine takes from outside itself: FPC's run-time library and FCL packages. }
  AllowedOutside: array[0..11] of string = (
    'System.UITypes', 'Classes', 'SysUtils', 'Types', 'Math', 'StrUtils',
    'fpjson', 'jsonparser', 'zipper', 'Registry', 'Windows', 'MacOSAll');

function InList(const AName: string; const AList: array of string): Boolean;
var i: Integer;
begin
  Result := False;
  for i := Low(AList) to High(AList) do
    if SameText(AName, AList[i]) then Exit(True);
end;

{ ASource with its comments and string literals blanked, so that a word in either is not read
  as code. Brace comments nest in this mode, and a compiler directive is one of them: both
  branches of an $IFDEF stay. }
function CodeOnly(const ASource: string): string;
var
  i, n, depth: Integer;
begin
  Result := ASource;
  n := Length(Result);
  i := 1;
  while i <= n do
    case Result[i] of
      '''':
        begin
          Result[i] := ' ';
          Inc(i);
          while (i <= n) and (Result[i] <> '''') do
          begin
            if not (Result[i] in [#10, #13]) then Result[i] := ' ';
            Inc(i);
          end;
          if i <= n then Result[i] := ' ';
          Inc(i);
        end;
      '{':
        begin
          depth := 0;
          repeat
            if Result[i] = '{' then Inc(depth)
            else if Result[i] = '}' then Dec(depth);
            if not (Result[i] in [#10, #13]) then Result[i] := ' ';
            Inc(i);
          until (depth = 0) or (i > n);
        end;
      '(':
        if (i < n) and (Result[i + 1] = '*') then
        begin
          while (i < n) and not ((Result[i] = '*') and (Result[i + 1] = ')')) do
          begin
            if not (Result[i] in [#10, #13]) then Result[i] := ' ';
            Inc(i);
          end;
          if i < n then
          begin
            Result[i] := ' ';
            Result[i + 1] := ' ';
          end;
          Inc(i, 2);
        end
        else
          Inc(i);
      '/':
        if (i < n) and (Result[i + 1] = '/') then
          while (i <= n) and not (Result[i] in [#10, #13]) do
          begin
            Result[i] := ' ';
            Inc(i);
          end
        else
          Inc(i);
    else
      Inc(i);
    end;
end;

function TyUsedUnits(const ASource: string): TStringList;
const
  WordChars = ['A'..'Z', 'a'..'z', '0'..'9', '_', '.'];
var
  code, word, name: string;
  i, n, start: Integer;
  inUses: Boolean;
begin
  Result := TStringList.Create;
  code := CodeOnly(ASource);
  n := Length(code);
  i := 1;
  inUses := False;
  while i <= n do
  begin
    if code[i] in WordChars then
    begin
      start := i;
      while (i <= n) and (code[i] in WordChars) do Inc(i);
      word := Copy(code, start, i - start);
      if not inUses then
        inUses := SameText(word, 'uses')
      else if SameText(word, 'in') then
        // `Name in 'file'`: the file name went with the string literals
      else
      begin
        name := word;
        if Result.IndexOf(name) < 0 then Result.Add(name);
      end;
    end
    else
    begin
      if code[i] = ';' then inUses := False;
      Inc(i);
    end;
  end;
end;

function UnitText(const AUnit: string): string;
var sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(RepoRoot + 'source' + PathDelim + AUnit + '.pas');
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

{ ---- fake hosts ---- }

var
  FakeAsked: Integer = 0;

{ Its selection colour is darker than its window: light or dark is read from the text, and a
  reading taken from the selection would call this one light. }
function DarkHost(out AWindow, AWindowText, AHighlight: TTyColor): Boolean;
begin
  Inc(FakeAsked);
  AWindow := TyRGB($20, $20, $20);
  AWindowText := TyRGB($F0, $F0, $F0);
  AHighlight := TyRGB($0A, $14, $1E);
  Result := True;
end;

function LightHost(out AWindow, AWindowText, AHighlight: TTyColor): Boolean;
begin
  Inc(FakeAsked);
  AWindow := TyRGB($FF, $FF, $FF);
  AWindowText := TyRGB($10, $10, $10);
  AHighlight := TyRGB($65, $43, $21);
  Result := True;
end;

{ A host whose colours do not follow the desktop: it leaves plausible ones behind all the same,
  which nobody may take. }
function SilentHost(out AWindow, AWindowText, AHighlight: TTyColor): Boolean;
begin
  Inc(FakeAsked);
  AWindow := TyRGB($20, $20, $20);
  AWindowText := TyRGB($F0, $F0, $F0);
  AHighlight := TyRGB($12, $34, $56);
  Result := False;
end;

function RaisingHost(out AWindow, AWindowText, AHighlight: TTyColor): Boolean;
begin
  Inc(FakeAsked);
  AWindow := TyRGB($20, $20, $20);
  AWindowText := TyRGB($F0, $F0, $F0);
  AHighlight := TyRGB($12, $34, $56);
  raise Exception.Create('no palette here');
  Result := True;
end;

{ ---- the fixture ---- }

procedure TEngineWithoutLclTest.SetUp;
begin
  FSavedProbe := TyHostPaletteProbe;
  FakeAsked := 0;
end;

procedure TEngineWithoutLclTest.TearDown;
begin
  TyHostPaletteProbe := FSavedProbe;
end;

procedure TEngineWithoutLclTest.TestTheUsesReaderSeesEveryClause;
var used: TStringList;
begin
  used := TyUsedUnits(
    'unit a.b;' + LineEnding +
    '{ uses Hidden1; a comment { nested, uses Hidden2; } still a comment, uses Hidden3; }' + LineEnding +
    'interface' + LineEnding +
    'uses' + LineEnding +
    '  Classes, {$IFDEF X} One.Two, {$ELSE} Three, {$ENDIF}  // uses Hidden4;' + LineEnding +
    '  Four in ''four uses Hidden5; .pas'';' + LineEnding +
    'const S = ''it''''s uses Hidden6; here'';' + LineEnding +
    '(* uses Hidden7; *)' + LineEnding +
    'implementation' + LineEnding +
    '{$IFDEF WINDOWS}' + LineEnding +
    'USES Five;' + LineEnding +
    '{$ENDIF}' + LineEnding +
    'procedure Reuses; begin end;' + LineEnding +
    'end.');
  try
    AssertEquals('both clauses, every branch of a conditional, and nothing from a comment or a string',
      'Classes,One.Two,Three,Four,Five', used.CommaText);
  finally
    used.Free;
  end;
end;

procedure TEngineWithoutLclTest.TestTheEngineUnitsUseNothingOfTheLcl;
var
  u, k: Integer;
  used: TStringList;
  bad: string;
begin
  bad := '';
  for u := Low(EngineUnits) to High(EngineUnits) do
  begin
    used := TyUsedUnits(UnitText(EngineUnits[u]));
    try
      for k := 0 to used.Count - 1 do
        if not (InList(used[k], EngineUnits) or InList(used[k], AllowedOutside)) then
          bad := bad + EngineUnits[u] + ' uses ' + used[k] + '; ';
    finally
      used.Free;
    end;
  end;
  AssertEquals('the theme engine takes only the run-time library, FCL and itself', '', bad);
end;

procedure TEngineWithoutLclTest.TestWithNoHostThereIsNoPalette;
var accent: TTyColor;
begin
  TyHostPaletteProbe := nil;
  AssertTrue('no host: the scheme is unknown', TyPaletteScheme = tssUnknown);
  accent := TyRGB(1, 2, 3);
  AssertFalse('and no accent is detected', TyPaletteAccent(accent));
  AssertEquals('while the documented fallback is left behind',
    Integer(TyDefaultAccent), Integer(accent));
end;

procedure TEngineWithoutLclTest.TestTheHostsPaletteDecidesSchemeAndAccent;
var accent: TTyColor;
begin
  TyHostPaletteProbe := @DarkHost;
  AssertTrue('light text on a dark window: dark', TyPaletteScheme = tssDark);
  AssertTrue('the host''s selection colour is the accent', TyPaletteAccent(accent));
  AssertEquals('as the host gave it', Integer(TyRGB($0A, $14, $1E)), Integer(accent));
  AssertEquals('each question asked the host once', 2, FakeAsked);

  TyHostPaletteProbe := @LightHost;
  AssertTrue('dark text on a light window: light', TyPaletteScheme = tssLight);
  AssertTrue(TyPaletteAccent(accent));
  AssertEquals('the other host''s accent', Integer(TyRGB($65, $43, $21)), Integer(accent));
end;

procedure TEngineWithoutLclTest.TestAHostThatCannotSayIsNotAsked;
var accent: TTyColor;
begin
  TyHostPaletteProbe := @SilentHost;
  AssertTrue('the host said it cannot tell: unknown, whatever it left in the colours',
    TyPaletteScheme = tssUnknown);
  accent := TyRGB(1, 2, 3);
  AssertFalse('and no accent', TyPaletteAccent(accent));
  AssertEquals('but the fallback, not what the host left behind',
    Integer(TyDefaultAccent), Integer(accent));
  AssertEquals('the host was asked both times', 2, FakeAsked);
end;

procedure TEngineWithoutLclTest.TestAHostThatRaisesIsNotHeard;
var
  accent: TTyColor;
  scheme: TTySystemScheme;
  got: Boolean;
begin
  TyHostPaletteProbe := @RaisingHost;
  scheme := TyPaletteScheme;          // detection never raises
  AssertTrue('a host that raises: unknown', scheme = tssUnknown);
  accent := TyRGB(1, 2, 3);
  got := TyPaletteAccent(accent);
  AssertFalse('and no accent', got);
  AssertEquals('with the fallback', Integer(TyDefaultAccent), Integer(accent));
  AssertEquals('it was asked both times', 2, FakeAsked);
end;

procedure TEngineWithoutLclTest.TestTheLclAnswersForItsWidgetset;
var w, t, h, lw, lt, lh: TTyColor;
begin
  AssertTrue('using tyControls.PlatformWS puts the LCL''s palette in place',
    FSavedProbe <> nil);
  w := 1; t := 2; h := 3;
  AssertEquals('it answers where the widgetset''s colours follow the desktop, and only there',
    TySysColorsTrackDesktop, FSavedProbe(w, t, h));
  if TySysColorsTrackDesktop then
  begin
    TyLclSystemPalette(lw, lt, lh);
    AssertEquals('with the widgetset''s window colour', Integer(lw), Integer(w));
    AssertEquals('the text on it', Integer(lt), Integer(t));
    AssertEquals('and the selection', Integer(lh), Integer(h));
  end
  else
  begin
    { Colours frozen at start-up or hardcoded must not reach a theme by any road. }
    AssertEquals('and elsewhere hands no colour over', 0, Integer(w));
    AssertEquals(0, Integer(t));
    AssertEquals(0, Integer(h));
  end;
end;

procedure TEngineWithoutLclTest.TestTheLclReadsItsSystemColours;

  function AsTy(AColor: TColor): TTyColor;
  var r, g, b: Byte;
  begin
    RedGreenBlue(ColorToRGB(AColor), r, g, b);
    Result := TyRGBA(r, g, b, $FF);
  end;

var w, t, h: TTyColor;
begin
  w := 0; t := 0; h := 0;
  TyLclSystemPalette(w, t, h);
  AssertEquals('the window colour', Integer(AsTy(clWindow)), Integer(w));
  AssertEquals('the text on it', Integer(AsTy(clWindowText)), Integer(t));
  AssertEquals('the selection', Integer(AsTy(clHighlight)), Integer(h));
  AssertEquals('opaque', $FF, Integer(TyAlphaOf(w)));
end;

procedure TEngineWithoutLclTest.TestAThemeColourAsAnLclColour;
var c: TColor;
begin
  c := TyColorToLCL(TyRGBA($12, $34, $56, $78));
  AssertEquals('red in the low byte, blue in the third, no alpha', $00563412, Integer(c));
  AssertEquals('which is the LCL''s own packing', Integer(RGBToColor($12, $34, $56)), Integer(c));
  AssertEquals(Integer(clWhite), Integer(TyColorToLCL(TyRGB($FF, $FF, $FF))));
  AssertEquals(Integer(clRed), Integer(TyColorToLCL(TyRGB($FF, 0, 0))));
  AssertEquals(Integer(clBlue), Integer(TyColorToLCL(TyRGB(0, 0, $FF))));
end;

procedure TEngineWithoutLclTest.TestTheFontStyleOfAWeightLivesWithThePainter;
{ TFontStyles is the LCL's, so the two functions that speak of it left tyControls.Types. }
begin
  AssertTrue('bold from 600, and the flags',
    tyControls.Painter.TyFontStylesOf(700 or TyFontItalic) = [fsBold, fsItalic]);
  AssertEquals('and back', 700 or TyFontUnderline,
    tyControls.Painter.TyFontWeightWithStyle(400, [fsBold, fsUnderline]));
  AssertEquals('no bold keeps the weight', 300 or TyFontStrikeOut,
    tyControls.Painter.TyFontWeightWithStyle(300 or TyFontItalic, [fsStrikeOut]));
end;

initialization
  RegisterTest(TEngineWithoutLclTest);
end.
