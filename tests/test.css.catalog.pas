unit test.css.catalog;
{$mode objfpc}{$H+}

{ The tycss VOCABULARY catalog, pinned to its sources of truth so it cannot drift.

  There is no single machine-readable vocabulary in the codebase -- property recognition lives as
  an if/else chain in TyApplyDeclaration, tokens live in themes/light.tycss, colour functions in
  Css.Values' dispatch, pseudo-states in the parser. The StyleOverride editor needs an enumerable
  mirror of all of these. These tests are the guard that each mirror still matches the source: add
  a property branch to the resolver and forget to add the name here (or vice versa) and a test
  goes red instead of the editor silently missing / over-offering a completion. }

interface

uses
  Classes, SysUtils, fpcunit, testregistry;

type
  TCssCatalogTest = class(TTestCase)
  published
    procedure EveryKnownPropIsRecognisedAndUnknownIsDropped;
    procedure NoRecognisedPropIsMissingFromTheList;
    procedure ClosedKeywordHintsMatchTheResolverEffect;
    procedure KnownColorFnsResolveAndUnknownRaises;
    procedure KnownPseudoStatesParseAndUnknownFails;
    procedure GeneratedTokenCatalogMatchesLightTycss;
    procedure GeneratedTypeKeyCatalogIsSaneAndSorted;
    procedure CompletionSuggestsByContext;
    procedure TestCompletionOffersAnAddOnToken;
    procedure TestCompletionWithoutAddOnsIsUnchanged;
    procedure UnknownPropsAreFlaggedKnownOnesAreNot;
    procedure PropertyTemplateCarriesADefault;
    procedure ValidateCatchesBadTycss;
    procedure FormatTidiesAndIsIdempotent;
    procedure FormatLineKeepsIndentAndAddsNoNewlines;
    procedure PropertyDefaultSerialisesScalarValues;
  end;

implementation

uses
  tyControls.Types, tyControls.StyleModel, tyControls.Css.Values, tyControls.Css.Parser,
  tyControls.Css.Catalog, tyControls.Css.Complete, tyControls.Css.AddOns, test.css.addons;

{ True when the resolver RECOGNISES AProp -- it entered a branch. A clean False means "unknown
  property" (the else Result:=False). A raise means it entered a branch but disliked the value,
  which still counts as recognised -- so recognition is robust to whatever sample value we pass. }
function IsRecognised(const AProp, AVal: string): Boolean;
var
  ss: TTyStyleSet;
  vars: TStringList;
begin
  ss := EmptyStyleSet;
  vars := TStringList.Create;
  try
    try
      Result := TyApplyDeclaration(ss, AProp, AVal, vars);
    except
      Result := True;   // entered a branch, value was bad -> still recognised
    end;
  finally
    vars.Free;
  end;
end;

procedure TCssCatalogTest.EveryKnownPropIsRecognisedAndUnknownIsDropped;
var
  i: Integer;
begin
  for i := 0 to High(TyKnownStyleProps) do
    AssertTrue(TyKnownStyleProps[i] + ' should be recognised by the resolver',
      IsRecognised(TyKnownStyleProps[i], 'inherit'));
  { The alias is recognised too (same branch as background). }
  AssertTrue('background-color alias should be recognised',
    IsRecognised('background-color', '#fff'));
  { An unknown property returns False cleanly (no branch, no raise) -- this is the silent-drop the
    editor exists to warn about. }
  AssertFalse('an unknown property is dropped (returns False)',
    IsRecognised('zznot-a-real-prop', 'x'));
  AssertFalse('a misspelling is dropped too',
    IsRecognised('bordr-radius', '4px'));
end;

procedure TCssCatalogTest.NoRecognisedPropIsMissingFromTheList;
  function InList(const AName: string): Boolean;
  var i: Integer;
  begin
    Result := False;
    for i := 0 to High(TyKnownStyleProps) do
      if TyKnownStyleProps[i] = AName then Exit(True);
  end;
begin
  { The other direction: a spot-check that the property NAMES the resolver handles are all present
    in the list. If someone adds a branch to TyApplyDeclaration, they must add the name here; these
    assertions (one per resolver branch, kept in lockstep) fail loudly until they do. }
  AssertTrue('background', InList('background'));
  AssertTrue('background-image', InList('background-image'));
  AssertTrue('background-size', InList('background-size'));
  AssertTrue('background-blur', InList('background-blur'));
  AssertTrue('glass-blur', InList('glass-blur'));
  AssertTrue('glass-tint', InList('glass-tint'));
  AssertTrue('background-under-titlebar', InList('background-under-titlebar'));
  AssertTrue('window-shadow', InList('window-shadow'));
  AssertTrue('window-frame', InList('window-frame'));
  AssertTrue('shadow', InList('shadow'));
  AssertTrue('color', InList('color'));
  AssertTrue('border', InList('border'));
  AssertTrue('border-color', InList('border-color'));
  AssertTrue('border-width', InList('border-width'));
  AssertTrue('border-radius', InList('border-radius'));
  AssertTrue('border-style', InList('border-style'));
  AssertTrue('render-style', InList('render-style'));
  AssertTrue('padding', InList('padding'));
  AssertTrue('font-family', InList('font-family'));
  AssertTrue('font-size', InList('font-size'));
  AssertTrue('font-weight', InList('font-weight'));
  AssertTrue('outline', InList('outline'));
  AssertTrue('outline-offset', InList('outline-offset'));
  AssertTrue('opacity', InList('opacity'));
  AssertEquals('exactly the 24 distinct properties, no more', 24, Length(TyKnownStyleProps));
end;

procedure TCssCatalogTest.ClosedKeywordHintsMatchTheResolverEffect;
var
  vars: TStringList;

  function Apply(const AProp, AVal: string): TTyStyleSet;
  begin
    Result := EmptyStyleSet;
    TyApplyDeclaration(Result, AProp, AVal, vars);
  end;

  function Offers(const AProp, AKeyword: string): Boolean;
  var hints: TStringList; i: Integer;
  begin
    Result := False;
    hints := TStringList.Create;
    try
      TyStyleValueHints(AProp, hints);
      for i := 0 to hints.Count - 1 do
        if hints[i] = AKeyword then Exit(True);
    finally
      hints.Free;
    end;
  end;

begin
  { The weak version of this test just checked TyApplyDeclaration returned True for each hint --
    but the enum-valued props return True for ANY value (they silently default), so that proved
    nothing. This version pins each hint two ways: it IS offered by TyStyleValueHints, AND it
    produces the resolver EFFECT it claims. Change a keyword in the hints and the Offers() side
    fails; change what the resolver does with it and the Apply() side fails. }
  vars := TStringList.Create;
  try

  { border-style -> TTyBorderStyle }
  AssertTrue('offers solid',  Offers('border-style', 'solid'));
  AssertTrue('offers none',   Offers('border-style', 'none'));
  AssertTrue('offers outset', Offers('border-style', 'outset'));
  AssertTrue('offers inset',  Offers('border-style', 'inset'));
  AssertTrue('solid->tbsSolid',   Apply('border-style', 'solid').BorderStyle = tbsSolid);
  AssertTrue('none->tbsNone',     Apply('border-style', 'none').BorderStyle = tbsNone);
  AssertTrue('outset->tbsOutset', Apply('border-style', 'outset').BorderStyle = tbsOutset);
  AssertTrue('inset->tbsInset',   Apply('border-style', 'inset').BorderStyle = tbsInset);

  { background-size -> TTyImageMode }
  AssertTrue('offers stretch', Offers('background-size', 'stretch'));
  AssertTrue('offers center',  Offers('background-size', 'center'));
  AssertTrue('offers cover',   Offers('background-size', 'cover'));
  AssertTrue('stretch->timStretch', Apply('background-size', 'stretch').Background.ImageMode = timStretch);
  AssertTrue('center->timCenter',   Apply('background-size', 'center').Background.ImageMode = timCenter);
  AssertTrue('cover->timCover',     Apply('background-size', 'cover').Background.ImageMode = timCover);

  { render-style -> TTyRenderStyle }
  AssertTrue('offers bevel3d', Offers('render-style', 'bevel3d'));
  AssertTrue('offers inset3d', Offers('render-style', 'inset3d'));
  AssertTrue('offers flat',    Offers('render-style', 'flat'));
  AssertTrue('bevel3d->trsBevel3D', Apply('render-style', 'bevel3d').RenderStyle = trsBevel3D);
  AssertTrue('inset3d->trsInset3D', Apply('render-style', 'inset3d').RenderStyle = trsInset3D);
  AssertTrue('flat->trsFlat',       Apply('render-style', 'flat').RenderStyle = trsFlat);

  { font-weight -> Integer }
  AssertTrue('offers bold',   Offers('font-weight', 'bold'));
  AssertTrue('offers normal', Offers('font-weight', 'normal'));
  AssertEquals('bold->700',   700, Apply('font-weight', 'bold').FontWeight);
  AssertEquals('normal->400', 400, Apply('font-weight', 'normal').FontWeight);

  { window-shadow / background-under-titlebar -> Boolean }
  AssertTrue('offers true',  Offers('window-shadow', 'true'));
  AssertTrue('offers false', Offers('window-shadow', 'false'));
  AssertTrue('true->WindowShadow',   Apply('window-shadow', 'true').WindowShadow);
  AssertFalse('false->no shadow',    Apply('window-shadow', 'false').WindowShadow);
  { window-frame -> auto / system (#313) }
  AssertTrue('offers auto',   Offers('window-frame', 'auto'));
  AssertTrue('offers system', Offers('window-frame', 'system'));
  AssertTrue('system->wfmSystem', Apply('window-frame', 'system').WindowFrame = wfmSystem);
  AssertTrue('auto->wfmAuto',     Apply('window-frame', 'auto').WindowFrame = wfmAuto);
  AssertTrue('bg-under-titlebar true->flag',
    Apply('background-under-titlebar', 'true').BackgroundUnderTitlebar);

  finally
    vars.Free;
  end;
end;

function SampleColorCall(const AFn: string): string;
begin
  { A valid call for each known colour function, so a clean resolve means "recognised". }
  if AFn = 'var' then Result := 'var(--accent)'
  else if AFn = 'lighten' then Result := 'lighten(#ffffff, 0.1)'
  else if AFn = 'darken' then Result := 'darken(#000000, 0.1)'
  else if AFn = 'alpha' then Result := 'alpha(#ffffff, 0.5)'
  else if AFn = 'mix' then Result := 'mix(#ffffff, #000000, 0.5)'
  else if AFn = 'rgb' then Result := 'rgb(255, 0, 0)'
  else if AFn = 'rgba' then Result := 'rgba(255, 0, 0, 0.5)'
  else if AFn = 'elevate' then Result := 'elevate(#808080, 0.1)'
  else if AFn = 'on' then Result := 'on(#ffffff)'
  else Result := AFn + '(#ffffff)';
end;

procedure TCssCatalogTest.KnownColorFnsResolveAndUnknownRaises;
var
  vars: TStringList;
  i: Integer;
  raised: Boolean;
begin
  vars := TStringList.Create;
  try
    vars.Values['accent'] := '#3B82F6';
    vars.Values['ty-mode'] := 'light';   // elevate() is mode-aware
    for i := 0 to High(TyKnownColorFns) do
      { A recognised function resolves to some colour without raising. An unrecognised one raises
        rsCssUnknownColorFunction -- which is exactly why the editor must offer only these. }
      TyEvalColor(SampleColorCall(TyKnownColorFns[i]), vars);   // must not raise
    raised := False;
    try TyEvalColor('zznope(#fff)', vars); except raised := True; end;
    AssertTrue('an unknown colour function raises', raised);
  finally
    vars.Free;
  end;
end;

procedure TCssCatalogTest.KnownPseudoStatesParseAndUnknownFails;
  function SelectorParses(const AState: string): Boolean;
  var m: TTyStyleModel;
  begin
    m := TTyStyleModel.Create;
    try
      try
        m.LoadFromCss('TyButton:' + AState + ' { color: #fff; }');
        Result := True;
      except
        Result := False;   // LoadFromCss fails fast on a bad selector
      end;
    finally
      m.Free;
    end;
  end;
var
  i: Integer;
begin
  for i := 0 to High(TyKnownPseudoStates) do
    AssertTrue(':' + TyKnownPseudoStates[i] + ' should parse in a selector',
      SelectorParses(TyKnownPseudoStates[i]));
  AssertFalse('an unknown pseudo-class fails to parse',
    SelectorParses('zznope'));
end;

function InCatalog(const AArr: array of string; const AName: string): Boolean;
var i: Integer;
begin
  Result := False;
  for i := 0 to High(AArr) do
    if AArr[i] = AName then Exit(True);
end;

function LightTycssText: string;
var
  path: string;
  sl: TStringList;
begin
  path := ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'themes' + PathDelim + 'light.tycss';
  sl := TStringList.Create;
  try
    sl.LoadFromFile(path);
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure TCssCatalogTest.GeneratedTokenCatalogMatchesLightTycss;
var
  light: string;
  i, checked: Integer;
begin
  { Anti-invention: every token the generator put in the catalog must actually be DEFINED in
    themes/light.tycss (name immediately followed by ':'). A usage var(--x) has ')' after the
    name, so this specifically finds definitions -- the generator cannot have made a name up. }
  light := LightTycssText;
  AssertTrue('catalog is non-trivial', Length(TyCatalogTokens) > 100);
  checked := 0;
  for i := 0 to High(TyCatalogTokens) do
  begin
    AssertTrue(TyCatalogTokens[i] + ' must be defined in light.tycss',
      Pos(TyCatalogTokens[i] + ':', light) > 0);
    Inc(checked);
  end;
  AssertEquals('every catalog token was checked (not a vacuous pass)',
    Length(TyCatalogTokens), checked);
  { Anti-omission spot-check: a handful of tokens that MUST be present. }
  AssertTrue('--accent present',        Pos('--accent:', light) > 0);
  AssertTrue('--surface present',       Pos('--surface:', light) > 0);
  AssertTrue('--border present',        Pos('--border:', light) > 0);
  AssertTrue('--chrome-bar-bg present', Pos('--chrome-bar-bg:', light) > 0);
  { ...and that the generator captured them. }
  AssertTrue('catalog has --accent', InCatalog(TyCatalogTokens, '--accent'));
  AssertTrue('catalog has --chrome-bar-bg', InCatalog(TyCatalogTokens, '--chrome-bar-bg'));
end;

procedure TCssCatalogTest.GeneratedTypeKeyCatalogIsSaneAndSorted;
var
  i: Integer;
begin
  AssertTrue('typeKeys non-trivial', Length(TyCatalogTypeKeys) > 100);
  { Known controls are present. }
  AssertTrue('TyButton', InCatalog(TyCatalogTypeKeys, 'TyButton'));
  AssertTrue('TyEdit',   InCatalog(TyCatalogTypeKeys, 'TyEdit'));
  AssertTrue('TyForm',   InCatalog(TyCatalogTypeKeys, 'TyForm'));
  { Sorted + unique (the generator's Sort-Object -Unique contract -- a structural guarantee the
    editor can rely on for a stable, dedup'd completion list). }
  for i := 1 to High(TyCatalogTypeKeys) do
    AssertTrue('typeKeys sorted ascending, no dups at ' + IntToStr(i),
      TyCatalogTypeKeys[i - 1] < TyCatalogTypeKeys[i]);
  for i := 1 to High(TyCatalogTokens) do
    AssertTrue('tokens sorted ascending, no dups at ' + IntToStr(i),
      TyCatalogTokens[i - 1] < TyCatalogTokens[i]);
end;

procedure TCssCatalogTest.CompletionSuggestsByContext;
var
  items: TStringList;
  function Has(const AItem: string): Boolean;
  begin
    Result := items.IndexOf(AItem) >= 0;
  end;
begin
  items := TStringList.Create;
  try
    { property position: inside a rule, at the start of a declaration -> property names. }
    items.Clear;
    TyCssCompletionItems('TyButton { ', True, items);
    AssertTrue('property position offers a property', Has('border-width'));
    AssertFalse('...not a typeKey', Has('TyButton'));

    { value position: after a property colon -> that property''s value hints + colour fns. }
    items.Clear;
    TyCssCompletionItems('TyButton { border-style: ', True, items);
    AssertTrue('value position offers the property hint', Has('solid'));
    AssertTrue('...and colour functions', Has('darken'));
    AssertFalse('...not a property here', Has('border-width'));

    { typing a --token -> token names (both control and controller level). }
    items.Clear;
    TyCssCompletionItems('color: var(--acc', False, items);
    AssertTrue('a --prefix offers tokens', Has('--accent'));

    { selector position (controller level): typeKeys + pseudo-states. }
    items.Clear;
    TyCssCompletionItems('', True, items);
    AssertTrue('selector mode offers typeKeys', Has('TyButton'));
    AssertTrue('...and pseudo-states', Has('hover'));

    { control level, no selectors: outside a rule offers nothing (no selector grammar). }
    items.Clear;
    TyCssCompletionItems('', False, items);
    AssertEquals('control level has no selector suggestions', 0, items.Count);
  finally
    items.Free;
  end;
end;

procedure TCssCatalogTest.TestCompletionOffersAnAddOnToken;
const
  cName = 'zz-complete-test';
var
  items: TStringList;
  model: TTyStyleModel;
begin
  { A model alive loads the text on registration. Without one nothing loads it, and whether a
    suite that ran before left one alive would decide if a text that does not load is refused. }
  model := TTyStyleModel.Create;
  items := TStringList.Create;
  try
    TyRegisterAddOnCss(cName, ':root{--zz-gap:7px;}' + LineEnding + 'TyZzWidget{color:#ff0000;}');
    try
      TyCssCompletionItems('color: var(--', False, items);
      AssertTrue('the add-on token is offered', items.IndexOf('--zz-gap') >= 0);
      AssertTrue('the core tokens still are', items.IndexOf('--accent') >= 0);
      items.Clear;
      TyCssSelectorTypeKeys(items);
      AssertTrue('the add-on typeKey is offered', items.IndexOf('TyZzWidget') >= 0);
      AssertTrue('the core typeKeys still are', items.IndexOf('TyButton') >= 0);
    finally
      TyUnregisterAddOnCss(cName);
    end;
  finally
    items.Free;
    model.Free;
  end;
end;

procedure TCssCatalogTest.TestCompletionWithoutAddOnsIsUnchanged;
var
  items: TStringList;
  i: Integer;
  aside: TTyAddOnsAside;
begin
  aside := TySetAsideAddOns;   // a linked add-on package registers itself at start-up
  items := TStringList.Create;
  try
    AssertEquals('no add-on is registered here', 0, Length(TyAddOnNames));
    TyCssCompletionItems('--', False, items);
    AssertEquals('token count', Length(TyCatalogTokens), items.Count);
    for i := 0 to High(TyCatalogTokens) do
      AssertEquals('token ' + IntToStr(i), TyCatalogTokens[i], items[i]);
    items.Clear;
    TyCssSelectorTypeKeys(items);
    for i := 0 to High(TyCatalogTypeKeys) do
      AssertEquals('typeKey ' + IntToStr(i), TyCatalogTypeKeys[i], items[i]);
  finally
    items.Free;
    TyPutBackAddOns(aside);
  end;
end;

procedure TCssCatalogTest.UnknownPropsAreFlaggedKnownOnesAreNot;
begin
  { The editor''s only chance to warn -- the resolver silently drops unknowns. Control-level
    (bare block) and controller-level (with selectors) both scanned. }
  AssertEquals('a bare block of known props warns nothing', '',
    TyCssUnknownProps('color: #fff; border-width: 2px;'));
  AssertTrue('a misspelled bare prop is flagged',
    Pos('bordr-width', TyCssUnknownProps('color: #fff; bordr-width: 2px;')) > 0);
  AssertTrue('an unknown prop inside a selector rule is flagged',
    Pos('zznope', TyCssUnknownProps('TyButton { zznope: 1; color: #fff; }')) > 0);
  AssertEquals('the background-color alias is NOT flagged', '',
    TyCssUnknownProps('TyEdit { background-color: #fff; }'));
end;

procedure TCssCatalogTest.PropertyTemplateCarriesADefault;
begin
  { a closed-keyword prop templates with its first keyword; an open-valued one leaves a blank }
  AssertEquals('border-style: none;', TyCssPropertyTemplate('border-style'));
  AssertEquals('padding: ;', TyCssPropertyTemplate('padding'));
end;

procedure TCssCatalogTest.ValidateCatchesBadTycss;
begin
  AssertEquals('valid bare block passes', '', TyCssValidate('color: #fff; border-width: 2px;', False));
  AssertEquals('valid full tycss passes', '', TyCssValidate('TyButton { color: #fff; }', True));
  AssertTrue('a bad colour value is reported',
    TyCssValidate('color: zznope(1);', False) <> '');
  AssertTrue('a malformed selector rule is reported',
    TyCssValidate('TyButton { color: zznope(1); }', True) <> '');
end;

procedure TCssCatalogTest.FormatTidiesAndIsIdempotent;
var
  once, twice: string;
begin
  once := TyCssFormat('TyButton{color:#fff;border-width:2px;}');
  AssertTrue('a space follows the colon', Pos('color: #fff', once) > 0);
  AssertTrue('no space before the colon', Pos('color :', once) = 0);
  AssertTrue('declarations are split onto lines', Pos(';' + LineEnding, once) > 0);
  twice := TyCssFormat(once);
  AssertEquals('formatting is idempotent', once, twice);
end;

procedure TCssCatalogTest.FormatLineKeepsIndentAndAddsNoNewlines;
begin
  AssertEquals('  color: red;', TyCssFormatLine('  color:red ;'));
  AssertEquals('TyButton {', TyCssFormatLine('TyButton{'));
  AssertEquals('no newline is introduced', 0,
    Pos(#10, TyCssFormatLine('color:#fff;border-width:2px;')));
  AssertEquals('indent survives', '    padding: 4px;', TyCssFormatLine('    padding:4px;'));
end;

procedure TCssCatalogTest.PropertyDefaultSerialisesScalarValues;
var
  ss: TTyStyleSet;
  vars: TStringList;
  function Apply(const p, v: string): TTyStyleSet;
  begin
    Result := EmptyStyleSet;
    TyApplyDeclaration(Result, p, v, vars);
  end;
begin
  vars := TStringList.Create;
  try
    AssertEquals('scalar length', '7px', TyCssPropertyDefault('border-width', Apply('border-width', '7px')));
    AssertEquals('colour to hex', '#3b82f6', TyCssPropertyDefault('color', Apply('color', '#3B82F6')));
    AssertEquals('keyword', 'inset', TyCssPropertyDefault('border-style', Apply('border-style', 'inset')));
    AssertEquals('weight keyword', 'bold', TyCssPropertyDefault('font-weight', Apply('font-weight', 'bold')));
    { not present -> empty (fall back to the hint template) }
    ss := EmptyStyleSet;
    AssertEquals('absent property serialises to nothing', '', TyCssPropertyDefault('color', ss));
    { a non-scalar property (background is a TTyFill) -> empty even when present }
    AssertEquals('a background fill is not round-tripped', '',
      TyCssPropertyDefault('background', Apply('background', '#ff0000')));
  finally
    vars.Free;
  end;
end;

initialization
  RegisterTest(TCssCatalogTest);

end.
