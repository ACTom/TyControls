unit tyControls.StyleModel;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types,
  tyControls.Types, tyControls.Css.Parser, tyControls.Css.Values,
  tyControls.DefaultTheme, tyControls.ThemeBundle, tyControls.SystemTheme,
  tyControls.StrConsts;

type
  { P4 (A5 / D8). Resolver hooks for the dynamic OS tokens. RebuildMergedVars
    post-processes the merged var set: any var whose VALUE is exactly 'system-accent'
    is replaced by TySystemAccentHook (a '#RRGGBB' string) and any whose value is
    exactly 'system-mode' by TySystemModeHook ('light'/'dark'/''). The hooks default
    to the real OS probes (tyControls.SystemTheme) but are swappable so tests can
    inject a deterministic accent/mode without touching the registry. }
  TTySystemAccentHook = function: string;
  TTySystemModeHook = function: string;

var
  { Default = live OS detection. A test may point these at a stub for determinism. }
  TySystemAccentHook: TTySystemAccentHook;
  TySystemModeHook: TTySystemModeHook;

type
  { One parsed rule: selector match + its RAW declarations (Prop, RawValue), kept
    unevaluated so ResolveStyle evaluates them against the merged var set (D2). }
  TTyStyleRuleEntry = class
    TypeName: string;
    Variant: string;
    HasState: Boolean;
    State: TTyState;
    Decls: array of TTyCssDeclaration;
    { #14: which properties Decls write, worked out once (TTyStyleModel.EntryProps). It
      depends on the property NAMES and the shape of the raw values, never on a var's
      value, so it holds for the entry's whole life. }
    PropsKnown: Boolean;
    Props: TTyPropSet;
  end;

  { ===== a6256 / DPI-storm fix: one boxed resolve result, so the cascade below can be
    memoised. ResolveStyle is a PURE function of (FVersion, FPropertyCascade, typeKey,
    styleClass, states) — every input that can change resolution bumps FVersion (load,
    Clear, SetMode, RefreshSystemTokens, the var-override setters) or is the cascade flag,
    which now bumps it too. So a version-keyed memo cannot serve a stale style. }
  TTyResolvedStyle = class
    Value: TTyStyleSet;
  end;

  TTyStyleModel = class
  private
    FRules: TFPList;          // user layer — owns TTyStyleRuleEntry
    FVars: TStringList;       // user :root vars, name=value (no leading --)
    FBaseRules: TFPList;      // built-in default layer — owns TTyStyleRuleEntry
    FBaseVars: TStringList;   // built-in :root vars
    FMergedVars: TStringList; // FBaseVars (+) FVars (+) active @mode vars; rebuilt on load/clear/SetMode
    FThemeBaseDir: string;    // dir of the loaded theme file; restored into GThemeBaseDir at resolve so url() assets resolve (merge-then-resolve evaluates url() at resolve time, not load time)
    FVersion: Cardinal;       // bumped on every load/clear; the §3.8 switch/cache anchor
    FPropertyCascade: Boolean; // A7: False=all-or-nothing (default, golden); True=base->user per-prop merge
    FMode: string;            // P3 (D7): active @mode name ('' = no mode override)
    FModeVars: TStringList;   // loaded @mode blocks: Names[i]=lower(mode), Objects[i]=owned TStringList of that mode's vars
    FBaseModeVars: TStringList; // the BUILT-IN base's @mode blocks, snapshot once + NEVER cleared. Layered UNDER a
                              // dual-mode user theme so a skin that omits a per-mode token (e.g. --on-surface) inherits
                              // the base's readable per-mode value for the controls it does not restyle.
    FVarOverrides: TStringList; // v3/A: runtime var overrides (accent picker). TOP merge layer — above @mode + system tokens. name=value, no leading '--'. Cleared on REPLACE load / Clear.
    { ===== a6256 / DPI-storm fix ==============================================
      Memo for ResolveStyle, keyed on typeKey|styleClass|states and ANCHORED on
      FVersion. Measured before this existed: one ResolveStyle('TyButton') cost
      0.576 ms, because every call re-scanned both rule layers and re-EVALUATED
      every declaration (var() lookups, darken()/lighten(), gradient parsing).
      With the memo it is below the timer floor -- a 20x+ win per call.

      SCOPE OF THE CLAIM, because it is easy to overstate: this was found while
      chasing the PerMonitorV2 DPI stall, but a controlled A/B (3 samples per arm,
      same load window) showed it does NOT measurably shorten that stall -- 73% of
      a WM_DPICHANGED is inside LCL's synchronous per-control pass, and
      TTyPaintCache already blits unchanged controls instead of re-resolving them.
      It is kept because 0.576 ms for a style lookup is indefensible on any path
      that does many (theme switching, first paint, layout arithmetic), NOT because
      it cured the stall. See plans/2026-08-08-permonitor-dpi.md §2 for the numbers
      and for the next lever (per-control caption re-measurement).

      No PPI in the key: ResolveStyle returns LOGICAL values and every call site
      scales them with MulDiv, so the resolve is PPI-independent.

      FCacheVer <> FVersion is the ONLY invalidation, and every mutator bumps
      FVersion, so a theme switch after a DPI change still restyles.

      INVARIANT A CALLER MUST NOT BREAK: a cached TTyStyleSet is handed out BY
      VALUE, but TTyFill.GradStops is a dynamic array, so the copy SHARES that
      array with the cache. Assigning whole records/fields is fine (it replaces
      the reference); writing GradStops[i] of a resolved style in place would
      corrupt every later reader. Nothing does today -- TyRebaseGradient nils the
      array before rebuilding it for exactly this reason -- and nothing may start.
      Audited at the time this cache landed: tyControls.Base.pas:803 (nils first),
      Painter/Base gradient scanners (read-only), StyleModel's parser (builds into
      its own fresh local). }
    FResolveCache: TStringList;   // sorted; Objects[] own TTyResolvedStyle
    FCacheVer: Cardinal;          // FVersion the cache was built against
    FCacheVerValid: Boolean;      // False until the first fill (FVersion 0 is a legal version)
    FCacheChainStamp: Cardinal;   // #14: the type key chain registry stamp the cache was built against
    { Same story for the named length metrics. ResolveMetric measured 0.096 ms/call: the
      FMergedVars.Values[] lookup is a LINEAR scan that splits 'name=value' on every entry,
      and TyEvalLength then re-parses the result. Controls pull several metrics per layout
      AND per paint, so this rides the same storm. Same FVersion anchor, same key shape;
      the value is a plain Integer stashed in Objects[] (no box to free). }
    FMetricCache: TStringList;
    { #203. And for the word and colour tokens, which had been left out: each answer walked
      FMergedVars the same way, about 0.2 ms with the built-in theme's variables, and the grid
      reads two dozen of them on every frame (one per header section among them), so a scroll
      that repaints an 8-pixel strip paid 5 ms for them. Same FVersion anchor. A text is kept in
      FTokenTexts, the cache's Objects[] holding its index there; a colour is the plain value,
      keyed with the caller's default for the reason ResolveMetric's is. }
    FTokenCache: TStringList;
    FTokenTexts: TStringList;
    FColorTokenCache: TStringList;
    { #204. And for RawVar, which every chevron, check mark and sort mark calls to ask whether
      the theme replaces it with an icon-font glyph: a tree paid 8 ms a paint for its expanders.
      Its own list, as it answers the text the theme wrote where ResolveToken follows a
      reference; the text is kept in FTokenTexts the same way. }
    FRawVarCache: TStringList;
    FTokenLookups: Integer;       // token reads that walked FMergedVars; see TokenLookupsForTest
    FOverrideParses: Integer;     // override texts parsed for one token; see OverrideParsesForTest
    procedure InvalidateResolveCache;
    { #14. The memo is current when it was built against THIS theme version AND this state of
      the process-wide type key chain registry. ReanchorCache drops it and records both. }
    function CacheCurrent: Boolean; inline;
    procedure ReanchorCache;
    { #98/#99. The merged vars with an override block's '--' declarations laid over them,
      or nil when the block declares none (the caller then uses FMergedVars). }
    function OverrideVarsOver(const ADecls: TTyCssDeclarationArray): TStringList;
    function ResolveCacheKey(const ATypeKey, AStyleClass: string; AStates: TTyStateSet): string;
    procedure SetPropertyCascade(AValue: Boolean);
    procedure ClearList(ARules: TFPList);
    procedure ClearModeVars;
    procedure ClearBaseModeVars;
    procedure SnapshotBaseModeVars;
    function BaseModeVarsFor(const AMode: string): TStringList;
    function ModeVarsFor(const AMode: string): TStringList;
    procedure RebuildMergedVars;
    procedure ValidateRules(ARules: TFPList; AVars: TStrings);
    procedure LoadInto(ARules: TFPList; AVars: TStrings; const ASource: string;
      AReplace: Boolean = True);
    procedure ExpandSheet(ASheet: TTyCssStylesheet; ATmpRules: TFPList;
      ATmpVars, ATmpModes: TStrings; const ABaseDir: string; AActive, ADone: TStrings; ADepth: Integer);
    procedure AddSheetInto(ASheet: TTyCssStylesheet; ATmpRules: TFPList; ATmpVars, ATmpModes: TStrings);
    procedure AddEntryTo(ARules: TFPList; const ATypeName, AVariant: string;
      AHasState: Boolean; AState: TTyState; const ADecls: array of TTyCssDeclaration);
    procedure ApplyAllMatching(ARules: TFPList; const ATypeName, AVariant: string;
      AHasState: Boolean; AState: TTyState; var AResult: TTyStyleSet);
    procedure ApplyEntry(var AResult: TTyStyleSet; AEntry: TTyStyleRuleEntry);
    procedure ResolveLayer(ARules: TFPList; const ATypeKey, AStyleClass: string;
      AStates: TTyStateSet; var AResult: TTyStyleSet);
    { #14 stage interleave (see LayerChainChildren). }
    function EntryProps(AEntry: TTyStyleRuleEntry): TTyPropSet;
    procedure ForTier(ARules: TFPList; const AKey: string; AVariants: TStrings;
      AStates: TTyStateSet; ATier: Integer; AApply: Boolean; var AResult: TTyStyleSet;
      var AProps: TTyPropSet; var ALastTier: array of Integer);
    procedure LayerChainChildren(const AChain: TStringArray; const AStyleClass: string;
      AStates: TTyStateSet; var AResult: TTyStyleSet);
    function UserHasTypeKey(const ATypeKey: string): Boolean;
    procedure AdoptBaseRules(ANewRules: TFPList);
    { Loads ACss as the base layer on fresh lists, as a new model does. AKeep: it replaces the
      base; otherwise it is a trial and the old base goes back. The user layer goes back either
      way, and on a failure so does the old base before the exception goes on. }
    procedure LoadBase(const ACss: string; AKeep: Boolean);
    function DropBrokenAddOns: string;
  public
    constructor Create;
    destructor Destroy; override;
    { Rebuilds the built-in base layer from the default skin, the tycss every add-on has
      registered (tyControls.Css.AddOns) and the base's per-mode snippet, then bumps
      ThemeVersion, so every memoised answer (styles, metrics, tokens, colour tokens, raw reads)
      is dropped at its next read. The user layer stays as it is: a loaded theme's rules, :root
      and @mode blocks, the active mode, the runtime var overrides and the folder the theme's
      assets resolve against. Create calls it, and every registration calls it on every model
      alive. A control picks the change up at its next paint; nothing here invalidates one.
      Raises, the previous base intact, when the text does not load. When add-ons are
      registered it then finds which of them do not load, unregisters those and raises one
      ETyCssError naming them all, so the next model loads with the good ones. Only that rare
      path loads more: the base alone, then once per add-on; a load that succeeds does nothing
      extra.
      Two things it does not redo. The user layer is not validated again against the new base:
      a user rule that used a var the new base no longer defines (an add-on re-registered
      without it) raises when it is resolved, not here. And the copies of base rules an
      additive load took into the user layer (AdoptBaseRules, #106) before a late registration
      stay copies of the old base rules. }
    procedure ReseedBase;
    procedure Clear;
    procedure LoadFromCss(const ASource: string);          // raises ETyCssError (replaces user layer)
    procedure LoadFromCssAdditive(const ASource: string);  // appends rules + merges vars (A6)
    procedure LoadFromFile(const AFileName: string);
    { C (Phase 2): load a theme from a bundle SOURCE (directory or zip), the §3.8 REPLACE
      path. RootCss is the entry stylesheet; url()/@import resolve relative to the bundle
      root. For a DIRECTORY source (AssetBaseDir<>'') resolution reuses the existing
      file-based path (GThemeBaseDir), so a dir bundle is byte-identical to
      LoadFromFile(<dir>/theme.tycss). For a ZIP source (AssetBaseDir='') the CSS text is
      loaded directly; zipped IMAGE assets are a documented follow-up (not yet resolved). }
    procedure LoadFromSource(ASource: ITyThemeSource);
    function ResolveStyle(const ATypeKey, AStyleClass: string; AStates: TTyStateSet): TTyStyleSet;
    { Distinct non-empty variant names defined for ATypeKey across the base + user layers
      (ignores :state). Powers the design-time StyleClass dropdown so it lists exactly the
      classes the active theme defines for THIS control type. Exact-case dedupe. }
    procedure GetVariantsForType(const ATypeKey: string; AList: TStrings);
    { A9 per-instance StyleOverride (§3.1 layer 2). Parse a bare declaration block (no
      selector) and evaluate each declaration against the LIVE merged var set, so a
      'var(--accent)' in an override binds to the active theme (and re-binds after a
      switch, since the override cache is keyed by ThemeVersion on the control side).
      Returns a TTyStyleSet whose Present flags cover only the properties the override
      mentions; TyMergeStyleSet then overlays those on top of the resolved theme style.
      Bad-value tolerant: a parse failure yields EmptyStyleSet; a single bad declaration
      (e.g. var(--undefined)) is skipped (try/except) so an override never crashes paint. }
    function ResolveOverride(const ASource: string): TTyStyleSet;
    { #98/#99. A theme length token as a control's own StyleOverride sets it. The block's
      '--' declarations are laid over the merged vars, so one may name another or a theme
      var, and AName is evaluated there. AFound is False when the block does not declare
      AName or its value does not evaluate: the caller then asks the theme (ResolveMetric).
      Not memoised here -- the control caches what it read, keyed on its text and on
      ThemeVersion. }
    function ResolveOverrideMetric(const ASource, AName: string; ADefault: Integer;
      out AFound: Boolean): Integer;
    { #101. A token's TEXT as a control's own StyleOverride sets it: the block's '--'
      declarations laid over the merged vars, and a value that is nothing but a reference
      (var(--x), --x) followed through them. AFound is False when the block does not declare
      AName or its value leads nowhere: the caller then asks the theme (ResolveToken). }
    function ResolveOverrideToken(const ASource, AName: string; out AFound: Boolean): string;
    { #101. A colour token as a control's own StyleOverride sets it, evaluated against the
      block's vars over the theme's. AFound is False when the block does not declare it or it
      is not a colour. }
    function ResolveOverrideColor(const ASource, AName: string; ADefault: TTyColor;
      out AFound: Boolean): TTyColor;
    { #101. A token's text in the theme, a value that is only a reference followed; '' when
      it is unset or leads nowhere. }
    function ResolveToken(const AName: string): string;
    { #101. A colour token in the theme, evaluated; ADefault when unset or not a colour. }
    function ResolveColorToken(const AName: string; ADefault: TTyColor): TTyColor;
    { FOR THE TESTS: how many token reads (ResolveToken, ResolveColorToken, ResolveMetric,
      RawVar) have walked the theme's variables to find their answer, since the model was made. }
    function TokenLookupsForTest: Integer;
    { FOR THE TESTS (#224): how many times a control's own StyleOverride has been parsed to
      answer one token (ResolveOverrideMetric, ResolveOverrideToken, ResolveOverrideColor),
      since the model was made. }
    function OverrideParsesForTest: Integer;
    function MaxGlassBlur: Integer;   // largest glass-blur any active rule requests (0 = none)
    { P3 (D7) single-file dual-mode. Select which loaded '@mode NAME' (its inner :root)
      block's vars overlay the user :root in the merged var set. SetMode re-runs the merge
      and bumps ThemeVersion so the §3.8 cache key changes and controls re-resolve. An
      unknown/empty mode applies NO mode vars (graceful): the theme resolves as if it had
      only its shared body + plain :root. }
    procedure SetMode(const AMode: string);
    { P4 (D8). Re-run RebuildMergedVars (re-resolving the 'system-accent'/'system-mode'
      sentinels to the CURRENT OS state via the hooks) and bump ThemeVersion, WITHOUT a
      mode switch — for a live OS ACCENT change where the light/dark scheme is unchanged.
      Inert for themes that use no sentinel (the merge is identical), but always bumps the
      version + lets the caller repaint. }
    procedure RefreshSystemTokens;
    { Theme-system v3 · Phase A. Runtime var-override layer, applied as the TOP of the
      merge — ABOVE the active @mode block AND above the OS 'system-accent'/'system-mode'
      sentinels — so a user-picked accent wins over both and survives a light/dark flip.
      Names are stored WITHOUT a leading '--' (SetVarOverride normalises). Each mutator
      re-merges and bumps ThemeVersion (the §3.8 cache anchor). The whole layer is CLEARED
      on a REPLACE theme load and on Clear (a new theme is a curated whole); an additive
      load and SetMode KEEP it. VarOverride returns '' for a name that is not overridden. }
    procedure SetVarOverride(const AName, AValue: string);
    procedure ClearVarOverride(const AName: string);
    procedure ClearVarOverrides;
    function VarOverride(const AName: string): string;
    { v3/C. Resolve a named LENGTH metric (e.g. '--checkbox-size') from the merged vars, so a
      skin can retune a control's intrinsic geometry (indicator size, caption-band height, …)
      without a general width/height/margin vocabulary. Returns ADefault (a logical-px value)
      when the var is absent or unparseable — a theme that doesn't set it keeps the built-in
      constant, so the golden is unaffected. Value may be '16', '16px' or a var(). }
    function ResolveMetric(const AName: string; ADefault: Integer): Integer;
    { v3/C5. Raw (un-evaluated) merged-var value for AName, '' if unset. Used to read
      STRUCTURED tokens the value grammar doesn't parse — e.g. a glyph override
      '"Family" "\e5ca"'. Names may be passed with or without the leading '--'. }
    function RawVar(const AName: string): string;
    property Mode: string read FMode write SetMode;
    { The mode a follower should adopt when the OS scheme is unreadable (e.g. Linux has no registry
      hook): 'light' if a light @mode exists, else the first declared @mode, else '' (single-mode).
      Lets a host keep a dual-mode theme from being left mode-less — its @mode-only vars would
      otherwise be undefined at resolve. Pure query; does NOT change the active mode. }
    function DefaultModeName: string;
    { Every @mode name this model declares (lower-cased, in declaration order); [] for a
      single-mode theme. Lets a host/tool enumerate a theme's modes (e.g. to resolve/validate
      each). Pure query. }
    function ModeNames: TStringArray;
    property ThemeVersion: Cardinal read FVersion;  // bumps on every load/clear
    { A7 property cascade. False (default) = today's all-or-nothing: a user rule for a
      typeKey suppresses the ENTIRE built-in layer for that typeKey (golden baseline).
      True = ResolveStyle ALWAYS applies the base layer then the user layer, so a thin
      theme that sets only one property inherits the base's other properties (omitted
      = inherited, D4). Default stays False so the golden is byte-identical until a theme opts in.

      a6256: this now goes through a SETTER that bumps ThemeVersion. It is the one resolve
      input that is not a var/rule load, so a bare field write would leave the ResolveStyle
      memo (keyed on ThemeVersion) serving pre-flip results. }
    property PropertyCascade: Boolean read FPropertyCascade write SetPropertyCascade;
  end;

procedure TyMergeStyleSet(var ABase: TTyStyleSet; const AOver: TTyStyleSet);

// Apply one CSS declaration (prop name + raw value) to a style set, resolving
// values against Vars, and set the matching Present flag. Returns False for
// unknown property names (caller may ignore).
function TyApplyDeclaration(var AStyle: TTyStyleSet; const AProp, ARawValue: string;
  Vars: TStrings): Boolean;

const
  { The tycss declaration properties the resolver recognises -- an enumerable MIRROR of the
    if-chain in TyApplyDeclaration (this unit). That chain is the source of truth, not this list;
    test.css.catalog cross-checks the two, so a drift is a red test rather than a silent gap.
    The catalog generator and the StyleOverride editor read this. NOTE: 'background-color' is an
    accepted ALIAS of 'background' (same branch) -- the editor offers it, but it is not a distinct
    property here. }
  TyKnownStyleProps: array[0..23] of string = (
    'background', 'background-image', 'background-size', 'background-blur',
    'glass-blur', 'glass-tint', 'background-under-titlebar', 'window-shadow', 'window-frame', 'shadow',
    'color', 'border', 'border-color', 'border-width', 'border-radius', 'border-style',
    'render-style', 'padding', 'font-family', 'font-size', 'font-weight',
    'outline', 'outline-offset', 'opacity');

{ Value SUGGESTIONS for AProp, appended to ADest (not cleared). Empty for open-valued properties
  (lengths, url(), arbitrary colours) -- those are free text. Kept beside the resolver so the
  closed keyword sets stay in step; test.css.catalog asserts each suggestion is actually accepted
  by TyApplyDeclaration. The editor uses this to fill its value-completion list. }
procedure TyStyleValueHints(const AProp: string; ADest: TStrings);

{ ===== #14: the type key chain =================================================

  A control subclass that reports its own typeKey (say 'TagButton') registers the key it
  derives from ('TyButton'). ResolveStyle then resolves the parent exactly as it resolves
  'TyButton' itself and lays the child's own rules over the result, property by property,
  stage by stage: the child's plain rules beat the parent's plain rules, its variant rules
  beat the parent's variant rules, its :state rules the parent's same-state rules -- but a
  parent rule from a LATER stage still beats a child rule from an earlier one (a plain
  child background does not swallow the parent's :hover). A theme that never mentions
  'TagButton' therefore draws it exactly like a button; one that does only writes the
  differences. Chains may be several links long (FancyTag -> TagButton -> TyButton).

  The registry is PROCESS-WIDE and keyed on the typeKey, not on a control instance: every
  path that resolves a key -- CurrentStyle, the thirty-odd direct ResolveStyle(GetStyleTypeKey)
  calls, a parent resolving a child's key, lint and completion, which have no control at
  all -- follows the chain without being told. Register in the unit's `initialization`,
  before any control is created; a running control is not repainted by a registration.

  A typeKey nobody registered resolves exactly as before. Names compare case-insensitively,
  like rule type names. Raises ETyCssError for an invalid name, a cycle (including a key
  that is its own parent), a chain longer than TyMaxTypeKeyChain keys, or a key that is
  already registered with a DIFFERENT parent (registering the same link again is a no-op). }
const
  TyMaxTypeKeyChain = 8;   // keys in one chain, the key itself included

procedure TyRegisterTypeKeyParent(const ATypeKey, AParentKey: string);
{ TyRegisterTypeKeyParent without the exception: False when it would have raised (the
  registry is then unchanged), True when the link is registered or already was. For a
  package's `initialization`, where an exception aborts the program before it starts -- two
  packages that both register the same key with different parents would otherwise take the
  application down with them; with this the later one simply goes without the chain. }
function TyTryRegisterTypeKeyParent(const ATypeKey, AParentKey: string): Boolean;
procedure TyUnregisterTypeKeyParent(const ATypeKey: string);   // no-op if not registered
{ The registered parent of ATypeKey, '' when it has none. }
function TyTypeKeyParent(const ATypeKey: string): string;
{ [ATypeKey, its parent, the parent's parent, ...]; just [ATypeKey] when unregistered. }
function TyTypeKeyChain(const ATypeKey: string): TStringArray;
{ Appends every registered CHILD key (as registered) to AList. }
procedure TyGetRegisteredTypeKeys(AList: TStrings);

{ FOR TESTS: how many TTyStyleModel are alive, i.e. how many an add-on registration reseeds. }
function TyLiveStyleModelCountForTest: Integer;
{ FOR TESTS: how many times the process has loaded a base layer (a model's seed or reseed, and
  each load of the rare path that finds a broken add-on). }
function TyBaseLoadsForTest: Integer;

implementation

uses
  tyControls.Css.AddOns;

{ P4 (A5 / D8). Swap any var whose VALUE is exactly the sentinel 'system-accent' /
  'system-mode' for the live OS state (a '#RRGGBB' hex / 'light'|'dark'|''). Used by
  both RebuildMergedVars (the resolve-time var set) and LoadInto's validation set, so
  a theme seeded with 'system-accent' validates AND resolves to a concrete colour. }
procedure ApplySystemTokens(AVars: TStrings);
var i: Integer; val, repl: string; hit: Boolean;
begin
  if AVars = nil then Exit;
  for i := 0 to AVars.Count - 1 do
  begin
    val := LowerCase(Trim(AVars.ValueFromIndex[i]));
    hit := True;
    if (val = 'system-accent') and Assigned(TySystemAccentHook) then
      repl := TySystemAccentHook()
    else if (val = 'system-mode') and Assigned(TySystemModeHook) then
      repl := TySystemModeHook()
    else
      hit := False;
    { Rewrite the whole 'name=value' line -- NOT ValueFromIndex[], whose setter DELETES the
      entry when the new value is '' (FPC stringl.inc). The mode hook returns exactly that
      wherever the OS has no scheme probe (Linux), so the write used to shrink the list under
      a for-bound Pascal had already evaluated -- the final iteration read a gone index -- and
      to shift the next var into a slot the loop had passed, leaving ITS sentinel unswapped.
      Keeping the key with an empty value is also what the readers expect: ModeOf documents
      '' as "unset" and elevate()/on() fall back by luminance. }
    if hit then
      AVars[i] := AVars.Names[i] + AVars.NameValueSeparator + repl;
  end;
end;

{ AFill with AFrom's glass. Glass rides the Background record but is its own declaration
  family: a background / background-image declaration replaces the fill, not the glass.
  Replacing the whole record zeroed glass-tint written earlier in the same rule, and a
  later rule or StyleOverride that set only a background did the same at merge time --
  the frosted pane lost its tint. }
function TyFillWithGlassOf(const AFill, AFrom: TTyFill): TTyFill;
begin
  Result := AFill;
  Result.GlassBlur := AFrom.GlassBlur;
  Result.GlassTint := AFrom.GlassTint;
end;

procedure TyMergeStyleSet(var ABase: TTyStyleSet; const AOver: TTyStyleSet);
begin
  { the fill only: an overlay that names glass itself brings it in the tpGlass step below }
  if tpBackground in AOver.Present then
    ABase.Background := TyFillWithGlassOf(AOver.Background, ABase.Background);
  if tpTextColor    in AOver.Present then ABase.TextColor    := AOver.TextColor;
  if tpBorderColor  in AOver.Present then ABase.BorderColor  := AOver.BorderColor;
  if tpBorderWidth  in AOver.Present then ABase.BorderWidth  := AOver.BorderWidth;
  if tpBorderStyle  in AOver.Present then ABase.BorderStyle  := AOver.BorderStyle;
  if tpBorderRadius in AOver.Present then
  begin
    ABase.BorderRadius := AOver.BorderRadius;
    ABase.Radius       := AOver.Radius;
  end;
  if tpPadding      in AOver.Present then ABase.Padding      := AOver.Padding;
  if tpFontName     in AOver.Present then ABase.FontName     := AOver.FontName;
  if tpFontSize     in AOver.Present then ABase.FontSize     := AOver.FontSize;
  if tpFontWeight   in AOver.Present then ABase.FontWeight   := AOver.FontWeight;
  if tpOpacity      in AOver.Present then ABase.Opacity      := AOver.Opacity;
  if tpShadow       in AOver.Present then
  begin
    ABase.ShadowColor  := AOver.ShadowColor;
    ABase.ShadowBlur   := AOver.ShadowBlur;
    ABase.ShadowOffset := AOver.ShadowOffset;
  end;
  if tpOutline in AOver.Present then
  begin
    ABase.OutlineColor  := AOver.OutlineColor;
    ABase.OutlineWidth  := AOver.OutlineWidth;
    ABase.OutlineOffset := AOver.OutlineOffset;
  end;
  // Glass rides Background but merges NARROWLY: a ':hover { glass-tint: ... }' rule
  // with no background: must not blank the base Background (only tpBackground does that).
  if tpGlass in AOver.Present then
  begin
    ABase.Background.GlassBlur := AOver.Background.GlassBlur;
    ABase.Background.GlassTint := AOver.Background.GlassTint;
  end;
  if tpBgUnderTitle in AOver.Present then
    ABase.BackgroundUnderTitlebar := AOver.BackgroundUnderTitlebar;
  if tpWindowShadow in AOver.Present then
    ABase.WindowShadow := AOver.WindowShadow;
  if tpWindowFrame in AOver.Present then
    ABase.WindowFrame := AOver.WindowFrame;
  ABase.Present := ABase.Present + AOver.Present;
end;

// Parse 'a b c d' (space-separated logical px) into a TRect (Left Top Right Bottom);
// 1 value = all sides, 2 = vert/horiz, 4 = explicit.
function ParsePadding(const ARaw: string; Vars: TStrings): TRect;
var
  parts: TStringList;
  v: array[0..3] of Integer;
  i: Integer;
begin
  parts := TStringList.Create;
  try
    parts.Delimiter := ' ';
    parts.StrictDelimiter := True;
    { **先展开 var() 再按空格切分。** 顺序反了的话,值含空格的令牌
      (--pad-tooltip: 5px 9px)会被当成单个长度求值,'5px 9' 解析不出
      浮点数 —— 抛出去之后整份样式表加载失败。
      padding / box-shadow / border-radius 三处同一形状,一起修。 }
    parts.DelimitedText := Trim(TyExpandVars(ARaw, Vars));
    // drop empties produced by multiple spaces
    for i := parts.Count - 1 downto 0 do
      if Trim(parts[i]) = '' then parts.Delete(i);
    for i := 0 to 3 do v[i] := 0;
    case parts.Count of
      1:
        begin
          v[0] := TyEvalLength(parts[0], Vars);
          v[1] := v[0]; v[2] := v[0]; v[3] := v[0];
        end;
      2:
        begin
          v[1] := TyEvalLength(parts[0], Vars); // top
          v[3] := v[1];                          // bottom
          v[0] := TyEvalLength(parts[1], Vars); // left
          v[2] := v[0];                          // right
        end;
      3:
        begin
          v[1] := TyEvalLength(parts[0], Vars); // top
          v[0] := TyEvalLength(parts[1], Vars); // left
          v[2] := v[0];                          // right
          v[3] := TyEvalLength(parts[2], Vars); // bottom
        end;
      4:
        begin
          v[1] := TyEvalLength(parts[0], Vars); // top
          v[2] := TyEvalLength(parts[1], Vars); // right
          v[3] := TyEvalLength(parts[2], Vars); // bottom
          v[0] := TyEvalLength(parts[3], Vars); // left
        end;
    else
      raise Exception.CreateFmt(rsSmInvalidPadding, [ARaw]);
    end;
    Result := Rect(v[0], v[1], v[2], v[3]);
  finally
    parts.Free;
  end;
end;

// A colour-stop's optional trailing position: a number or percentage. Returns False (and
// leaves the whole token as the colour) when the last paren-depth-0 token isn't a position.
function TryParsePos(const AText: string; out APos: Single): Boolean;
var t: string; fmt: TFormatSettings; v: Double; isPct: Boolean;
begin
  Result := False;
  t := Trim(AText);
  if t = '' then Exit;
  isPct := t[Length(t)] = '%';
  if isPct then t := Trim(Copy(t, 1, Length(t) - 1));
  fmt := DefaultFormatSettings; fmt.DecimalSeparator := '.';
  if TryStrToFloat(t, v, fmt) then
  begin
    if isPct then APos := v / 100 else APos := v;
    if APos < 0 then APos := 0;
    if APos > 1 then APos := 1;
    Result := True;
  end;
end;

// Split 'colorExpr [pos]' — the position is the LAST paren-depth-0 token when it parses as a
// number/percentage (so 'lighten(--a, 10%) 50%' splits, but 'lighten(--a, 10%)' does not).
procedure SplitStopColorPos(const AStop: string; out AColor: string; out APos: Single; out AHasPos: Boolean);
var s: string; depth, i, sp: Integer;
begin
  s := Trim(AStop);
  AColor := s; APos := 0; AHasPos := False;
  depth := 0; sp := 0;
  for i := 1 to Length(s) do
    case s[i] of
      '(': Inc(depth);
      ')': if depth > 0 then Dec(depth);
      ' ', #9: if depth = 0 then sp := i;   // remember the LAST depth-0 whitespace
    end;
  if sp = 0 then Exit;   // no depth-0 space -> the whole token is the colour
  if TryParsePos(Copy(s, sp + 1, Length(s) - sp), APos) then
  begin
    AHasPos := True;
    AColor := Trim(Copy(s, 1, sp - 1));
  end;
end;

// Parse 'linear-gradient(<angle>deg, <stop1>, <stop2>[, ...])' into a gradient fill. Each stop
// is 'color [pos]'; N>=2 stops are supported (v3/B1). Missing positions are CSS-normalised
// (first->0, last->1, interior interpolated between defined anchors) and forced non-decreasing.
// GradFrom/GradTo mirror the first/last stop so the 2-stop painter fast path stays byte-identical.
function ParseLinearGradient(const ARaw: string; Vars: TStrings): TTyFill;
var
  inner, angleTok, colTok: string;
  p, q, i, k, n: Integer;
  parts: TStringList;
  fmt: TFormatSettings;
  hasPos: array of Boolean;
begin
  { Every field from Default, as ParsePlainImage and the solid / none branches do: FPC clears
    only the managed fields of a function result, so SliceRepeat, ImageMode, Blur, GlassBlur
    and GlassTint came back as whatever the stack held -- one gradient parsed twice compared
    unequal, and a rule pairing it with glass-blur but no glass-tint tinted the glass with it. }
  Result := Default(TTyFill);
  Result.Kind := tfkLinearGradient;
  Result.Color := tyTransparent;
  p := Pos('(', ARaw);
  q := Length(ARaw);
  while (q > p) and (ARaw[q] <> ')') do Dec(q);
  inner := Copy(ARaw, p + 1, q - p - 1);
  parts := TStringList.Create;
  try
    // angle, then >=2 colour stops; nested-paren-aware so function color args with inner
    // commas (e.g. 'lighten(--accent, 16%)') are not mis-split.
    SplitArgs(inner, parts);
    if parts.Count < 3 then
      raise Exception.CreateFmt(rsSmInvalidLinearGradient, [ARaw]);
    angleTok := LowerCase(Trim(parts[0]));
    if (Length(angleTok) >= 3) and (Copy(angleTok, Length(angleTok) - 2, 3) = 'deg') then
      angleTok := Trim(Copy(angleTok, 1, Length(angleTok) - 3));
    fmt := DefaultFormatSettings;
    fmt.DecimalSeparator := '.';
    Result.GradAngleDeg := StrToFloat(angleTok, fmt);
    n := parts.Count - 1;
    SetLength(Result.GradStops, n);
    SetLength(hasPos, n);
    for i := 0 to n - 1 do
    begin
      SplitStopColorPos(Trim(parts[i + 1]), colTok, Result.GradStops[i].Pos, hasPos[i]);
      Result.GradStops[i].Color := TyEvalColor(colTok, Vars);
    end;
    // Normalise positions (CSS): the first defaults to 0, the last to 1, and any interior gap
    // is spread evenly between the nearest defined anchors.
    if not hasPos[0] then begin Result.GradStops[0].Pos := 0; hasPos[0] := True; end;
    if not hasPos[n - 1] then begin Result.GradStops[n - 1].Pos := 1; hasPos[n - 1] := True; end;
    i := 1;
    while i < n do
    begin
      if hasPos[i] then begin Inc(i); Continue; end;
      k := i + 1;
      while (k < n) and not hasPos[k] do Inc(k);   // next defined anchor (k, n-1 is always defined)
      for p := i to k - 1 do
        Result.GradStops[p].Pos := Result.GradStops[i - 1].Pos +
          (Result.GradStops[k].Pos - Result.GradStops[i - 1].Pos) * (p - (i - 1)) / (k - (i - 1));
      i := k;
    end;
    // Positions must be non-decreasing (a lower one is clamped up to its predecessor).
    for i := 1 to n - 1 do
      if Result.GradStops[i].Pos < Result.GradStops[i - 1].Pos then
        Result.GradStops[i].Pos := Result.GradStops[i - 1].Pos;
    Result.GradFrom := Result.GradStops[0].Color;
    Result.GradTo := Result.GradStops[n - 1].Color;
  finally
    parts.Free;
  end;
end;

const
  cMaxImportDepth = 32;  // hard backstop against runaway @import recursion

var
  GThemeBaseDir: string = '';  // set by LoadFromFile so url() resolves vs the theme dir

{ Resolve a url() asset path. Strips spaces (the lexer can insert them around dots),
  and when the model was loaded from a FILE, falls back to a path relative to the
  theme file's directory if the raw path doesn't exist as-is. }
function ResolveAssetPath(const APath: string): string;
var p: string;
begin
  p := StringReplace(APath, ' ', '', [rfReplaceAll]);
  Result := p;
  if (p <> '') and (GThemeBaseDir <> '') and not FileExists(p)
     and FileExists(GThemeBaseDir + p) then
    Result := GThemeBaseDir + p;
end;

// Parse 'url(path) slice(t r b l)' into a nine-slice fill.
function ParseNineSlice(const ARaw: string): TTyFill;
var
  lo, urlInner, sliceInner: string;
  pu, qu, ps, qs: Integer;
  nums: TStringList;
  t, r, b, l: Integer;
begin
  { Every field from Default -- see ParseLinearGradient: GradFrom, GradTo, ImageMode, Blur and
    the glass fields were left as the stack held them. }
  Result := Default(TTyFill);
  Result.Kind := tfkNineSlice;
  Result.Color := tyTransparent;
  lo := ARaw;
  pu := Pos('url(', LowerCase(lo));
  if pu = 0 then raise Exception.CreateFmt(rsSmBackgroundImageNeedsUrl, [ARaw]);
  qu := pu + 4;
  while (qu <= Length(lo)) and (lo[qu] <> ')') do Inc(qu);
  urlInner := Trim(Copy(lo, pu + 4, qu - (pu + 4)));
  // strip optional quotes
  if (Length(urlInner) >= 2) and ((urlInner[1] = '''') or (urlInner[1] = '"')) then
    urlInner := Copy(urlInner, 2, Length(urlInner) - 2);
  // The CSS lexer may insert spaces around '.' in unquoted URL paths (e.g.
  // 'panel. png' for 'panel.png'); remove them so the path round-trips correctly.
  // v1 limitation: url() asset paths must not contain spaces, because spaces
  // are stripped unconditionally here to reconstruct dotted filenames (e.g. foo.png).
  Result.ImagePath := ResolveAssetPath(urlInner);
  ps := Pos('slice(', LowerCase(lo));
  if ps = 0 then raise Exception.CreateFmt(rsSmBackgroundImageNeedsSlice, [ARaw]);
  qs := ps + 6;
  while (qs <= Length(lo)) and (lo[qs] <> ')') do Inc(qs);
  sliceInner := Trim(Copy(lo, ps + 6, qs - (ps + 6)));
  nums := TStringList.Create;
  try
    nums.Delimiter := ' ';
    nums.StrictDelimiter := False; // collapse runs of spaces
    nums.DelimitedText := sliceInner;
    if nums.Count <> 4 then
      raise Exception.CreateFmt(rsSmSliceNeeds4Values, [ARaw]);
    t := StrToInt(Trim(nums[0]));
    r := StrToInt(Trim(nums[1]));
    b := StrToInt(Trim(nums[2]));
    l := StrToInt(Trim(nums[3]));
    Result.SliceInsets := Rect(l, t, r, b); // TRect = Left,Top,Right,Bottom
  finally
    nums.Free;
  end;
  // v3/B3: an optional trailing 'repeat' after slice(...) tiles the edges/center.
  Result.SliceRepeat := Pos('repeat', Copy(LowerCase(lo), qs + 1, Length(lo))) > 0;
end;

// Parse 'url(path)' into a plain image fill (no slice). Mode defaults to cover and
// is overridden by background-size; blur by background-blur.
function ParsePlainImage(const ARaw: string): TTyFill;
var
  lo, urlInner: string;
  pu, qu: Integer;
begin
  Result := Default(TTyFill);
  Result.Kind := tfkImage;
  Result.ImageMode := timCover;
  lo := ARaw;
  pu := Pos('url(', LowerCase(lo));
  if pu = 0 then raise Exception.CreateFmt(rsSmBackgroundImageNeedsUrl, [ARaw]);
  qu := pu + 4;
  while (qu <= Length(lo)) and (lo[qu] <> ')') do Inc(qu);
  urlInner := Trim(Copy(lo, pu + 4, qu - (pu + 4)));
  if (Length(urlInner) >= 2) and ((urlInner[1] = '''') or (urlInner[1] = '"')) then
    urlInner := Copy(urlInner, 2, Length(urlInner) - 2);
  Result.ImagePath := ResolveAssetPath(urlInner);
end;

// Parse 'shadow: <offX> <offY> <blur> <color>' (logical px + color expr).
procedure ApplyShadow(var AStyle: TTyStyleSet; const ARaw: string; Vars: TStrings);
var
  parts: TStringList;
  i: Integer;
begin
  parts := TStringList.Create;
  try
    parts.Delimiter := ' ';
    parts.StrictDelimiter := False;
    { **先展开 var() 再按空格切分。** 顺序反了的话,值含空格的令牌
      (--pad-tooltip: 5px 9px)会被当成单个长度求值,'5px 9' 解析不出
      浮点数 —— 抛出去之后整份样式表加载失败。
      padding / box-shadow / border-radius 三处同一形状,一起修。 }
    parts.DelimitedText := Trim(TyExpandVars(ARaw, Vars));
    for i := parts.Count - 1 downto 0 do
      if Trim(parts[i]) = '' then parts.Delete(i);
    if parts.Count <> 4 then
      raise Exception.CreateFmt(rsSmInvalidShadow, [ARaw]);
    AStyle.ShadowOffset.X := TyEvalLength(parts[0], Vars);
    AStyle.ShadowOffset.Y := TyEvalLength(parts[1], Vars);
    AStyle.ShadowBlur := TyEvalLength(parts[2], Vars);
    AStyle.ShadowColor := TyEvalColor(parts[3], Vars);
  finally
    parts.Free;
  end;
end;

// Map a border-style keyword to TTyBorderStyle. solid/none plus the v3/B2 two-tone bevels
// outset/inset. Returns False for anything else (caller decides the default).
function TyParseBorderStyleKw(const ALc: string; out AResult: TTyBorderStyle): Boolean;
begin
  Result := True;
  if ALc = 'none' then AResult := tbsNone
  else if ALc = 'solid' then AResult := tbsSolid
  else if ALc = 'outset' then AResult := tbsOutset
  else if ALc = 'inset' then AResult := tbsInset
  else Result := False;
end;

// Parse the 'border' shorthand: 'border: <width> [style] <color>'. Tokens are
// split on TOP-LEVEL whitespace but paren-aware, so function/var() values such
// as 'var(--a)' or 'rgb(0, 0, 0)' survive as a single token despite inner
// spaces and commas. Each token is classified by shape: solid/none/outset/inset -> style;
// a leading digit -> width; anything else -> color. A border shorthand always
// implies a style, so an omitted style defaults to solid (and is marked present).
procedure ApplyBorderShorthand(var AStyle: TTyStyleSet; const ARaw: string; Vars: TStrings);
var
  toks: TStringList;
  i, depth, start: Integer;
  ch: Char;
  tok, lc: string;
  bs: TTyBorderStyle;
begin
  toks := TStringList.Create;
  try
    depth := 0; start := 1;
    for i := 1 to Length(ARaw) do
    begin
      ch := ARaw[i];
      if ch = '(' then Inc(depth)
      else if ch = ')' then Dec(depth)
      else if (ch in [' ', #9]) and (depth = 0) then
      begin
        tok := Trim(Copy(ARaw, start, i - start));
        if tok <> '' then toks.Add(tok);
        start := i + 1;
      end;
    end;
    tok := Trim(Copy(ARaw, start, Length(ARaw) - start + 1));
    if tok <> '' then toks.Add(tok);
    for i := 0 to toks.Count - 1 do
    begin
      tok := toks[i];
      lc := LowerCase(tok);
      if TyParseBorderStyleKw(lc, bs) then
      begin
        AStyle.BorderStyle := bs;
        Include(AStyle.Present, tpBorderStyle);
      end
      else if (tok <> '') and (tok[1] in ['0'..'9']) then
      begin
        AStyle.BorderWidth := TyEvalLength(tok, Vars);
        Include(AStyle.Present, tpBorderWidth);
      end
      else
      begin
        AStyle.BorderColor := TyEvalColor(tok, Vars);
        Include(AStyle.Present, tpBorderColor);
      end;
    end;
    // shorthand implies a style even if omitted -> default solid present
    if not (tpBorderStyle in AStyle.Present) then
    begin
      AStyle.BorderStyle := tbsSolid;
      Include(AStyle.Present, tpBorderStyle);
    end;
  finally
    toks.Free;
  end;
end;

// Parse 'border-radius': 1 value (all corners) or 4 values (TL TR BR BL).
procedure ApplyBorderRadius(var AStyle: TTyStyleSet; const ARaw: string; Vars: TStrings);
var
  parts: TStringList;
  i, mx: Integer;
  v: array[0..3] of Integer;
begin
  parts := TStringList.Create;
  try
    parts.Delimiter := ' ';
    parts.StrictDelimiter := True;
    { **先展开 var() 再按空格切分。** 顺序反了的话,值含空格的令牌
      (--pad-tooltip: 5px 9px)会被当成单个长度求值,'5px 9' 解析不出
      浮点数 —— 抛出去之后整份样式表加载失败。
      padding / box-shadow / border-radius 三处同一形状,一起修。 }
    parts.DelimitedText := Trim(TyExpandVars(ARaw, Vars));
    for i := parts.Count - 1 downto 0 do
      if Trim(parts[i]) = '' then parts.Delete(i);
    case parts.Count of
      1:
        begin
          v[0] := TyEvalLength(parts[0], Vars);
          AStyle.Radius := TyCorners(v[0], v[0], v[0], v[0]);
          AStyle.BorderRadius := v[0];
        end;
      4:
        begin
          v[0] := TyEvalLength(parts[0], Vars); // TL
          v[1] := TyEvalLength(parts[1], Vars); // TR
          v[2] := TyEvalLength(parts[2], Vars); // BR
          v[3] := TyEvalLength(parts[3], Vars); // BL
          AStyle.Radius := TyCorners(v[0], v[1], v[2], v[3]);
          // uniform fallback for legacy consumers (e.g. DropShadow): the max corner
          mx := v[0];
          for i := 1 to 3 do if v[i] > mx then mx := v[i];
          AStyle.BorderRadius := mx;
        end;
    else
      raise Exception.CreateFmt(rsSmBorderRadiusNeeds1Or4, [ARaw]);
    end;
    Include(AStyle.Present, tpBorderRadius);
  finally
    parts.Free;
  end;
end;

// Parse 'outline: <width> <color>'. Paren-aware top-level whitespace split (so a
// var()/rgb() color survives). Leading-digit token = width; the rest = color.
procedure ApplyOutline(var AStyle: TTyStyleSet; const ARaw: string; Vars: TStrings);
var
  toks: TStringList;
  i, depth, start: Integer;
  ch: Char;
  tok: string;
begin
  toks := TStringList.Create;
  try
    depth := 0; start := 1;
    for i := 1 to Length(ARaw) do
    begin
      ch := ARaw[i];
      if ch = '(' then Inc(depth)
      else if ch = ')' then Dec(depth)
      else if (ch in [' ', #9]) and (depth = 0) then
      begin
        tok := Trim(Copy(ARaw, start, i - start));
        if tok <> '' then toks.Add(tok);
        start := i + 1;
      end;
    end;
    tok := Trim(Copy(ARaw, start, Length(ARaw) - start + 1));
    if tok <> '' then toks.Add(tok);
    for i := 0 to toks.Count - 1 do
    begin
      tok := toks[i];
      if (tok <> '') and (tok[1] in ['0'..'9']) then
        AStyle.OutlineWidth := TyEvalLength(tok, Vars)
      else
        AStyle.OutlineColor := TyEvalColor(tok, Vars);
    end;
    Include(AStyle.Present, tpOutline);
  finally
    toks.Free;
  end;
end;

function TyFollowVarRef(const AValue: string; AVars: TStrings): string; forward;

function TyApplyDeclaration(var AStyle: TTyStyleSet; const AProp, ARawValue: string;
  Vars: TStrings): Boolean;
var
  prop, raw, followed: string;
  fill: TTyFill;
begin
  Result := True;
  prop := LowerCase(Trim(AProp));
  raw := Trim(ARawValue);
  { #197: a value that is only a reference may name any form the property has -- 'none' or a
    gradient for a background -- and another reference: --grid-header-font-size: var(--font-size-base). }
  followed := TyFollowVarRef(raw, Vars);
  if followed <> '' then raw := followed;
  if (prop = 'background') or (prop = 'background-color') then
  begin
    if LowerCase(raw) = 'none' then
    begin
      // explicit empty background (D4): no fill drawn
      fill := Default(TTyFill);
      fill.Kind := tfkNone;
      AStyle.Background := TyFillWithGlassOf(fill, AStyle.Background);
    end
    else if LowerCase(Copy(raw, 1, 16)) = 'linear-gradient(' then
      AStyle.Background := TyFillWithGlassOf(ParseLinearGradient(raw, Vars), AStyle.Background)
    else
    begin
      fill := Default(TTyFill);
      fill.Kind := tfkSolid;
      fill.Color := TyEvalColor(raw, Vars);
      AStyle.Background := TyFillWithGlassOf(fill, AStyle.Background);
    end;
    Include(AStyle.Present, tpBackground);
  end
  else if prop = 'background-image' then
  begin
    if Pos('slice(', LowerCase(raw)) > 0 then      // url(...) slice(t r b l) -> 9-slice
      AStyle.Background := TyFillWithGlassOf(ParseNineSlice(raw), AStyle.Background)
    else                                           // url(...) -> plain image (cover)
      AStyle.Background := TyFillWithGlassOf(ParsePlainImage(raw), AStyle.Background);
    Include(AStyle.Present, tpBackground);
  end
  else if prop = 'background-size' then
  begin
    if LowerCase(raw) = 'stretch' then AStyle.Background.ImageMode := timStretch
    else if LowerCase(raw) = 'center' then AStyle.Background.ImageMode := timCenter
    else AStyle.Background.ImageMode := timCover;
  end
  else if prop = 'background-blur' then
    AStyle.Background.Blur := StrToIntDef(
      Trim(StringReplace(LowerCase(raw), 'px', '', [rfReplaceAll])), 0)
  else if prop = 'glass-blur' then
  begin
    AStyle.Background.GlassBlur := TyEvalLength(raw, Vars);
    Include(AStyle.Present, tpGlass);
  end
  else if prop = 'glass-tint' then
  begin
    AStyle.Background.GlassTint := TyEvalColor(raw, Vars);
    Include(AStyle.Present, tpGlass);
  end
  else if prop = 'background-under-titlebar' then
  begin
    AStyle.BackgroundUnderTitlebar := (LowerCase(raw) = 'true');
    Include(AStyle.Present, tpBgUnderTitle);
  end
  else if prop = 'window-shadow' then
  begin
    // TyForm only: toggle the OS-native window drop shadow (on/off; the OS owns the look)
    AStyle.WindowShadow := (LowerCase(raw) = 'true');
    Include(AStyle.Present, tpWindowShadow);
  end
  else if prop = 'window-frame' then
  begin
    { TyForm only (#313): 'system' asks for the system's frame back -- the top-only model on
      every Windows version; 'auto' lets the library choose. Anything else is ignored, so a
      typo cannot quietly switch a theme's frame. That differs on purpose from window-shadow
      above, which reads every value but 'true' as false: a boolean has one wrong answer to fall
      to, and its typo shows at once (no shadow). A keyword with more values may get more, and
      a value this version does not know should leave the frame the theme below chose, not
      pick one of the two it happens to know. }
    if SameText(raw, 'system') then
    begin
      AStyle.WindowFrame := wfmSystem;
      Include(AStyle.Present, tpWindowFrame);
    end
    else if SameText(raw, 'auto') then
    begin
      AStyle.WindowFrame := wfmAuto;
      Include(AStyle.Present, tpWindowFrame);
    end;
  end
  else if prop = 'shadow' then
  begin
    // shadow: <offsetX> <offsetY> <blur> <color>  (logical px)
    ApplyShadow(AStyle, raw, Vars);
    Include(AStyle.Present, tpShadow);
  end
  else if prop = 'color' then
  begin
    AStyle.TextColor := TyEvalColor(raw, Vars);
    Include(AStyle.Present, tpTextColor);
  end
  else if prop = 'border' then
  begin
    // shorthand: border: <width> [style] <color>
    ApplyBorderShorthand(AStyle, raw, Vars);
  end
  else if prop = 'border-color' then
  begin
    AStyle.BorderColor := TyEvalColor(raw, Vars);
    Include(AStyle.Present, tpBorderColor);
  end
  else if prop = 'border-width' then
  begin
    AStyle.BorderWidth := TyEvalLength(raw, Vars);
    Include(AStyle.Present, tpBorderWidth);
  end
  else if prop = 'border-radius' then
  begin
    ApplyBorderRadius(AStyle, raw, Vars);
  end
  else if prop = 'border-style' then
  begin
    if not TyParseBorderStyleKw(LowerCase(raw), AStyle.BorderStyle) then
      AStyle.BorderStyle := tbsSolid;
    Include(AStyle.Present, tpBorderStyle);
  end
  else if prop = 'render-style' then
  begin
    // v3/D: a family preset. bevel3d/inset3d, else flat.
    if LowerCase(Trim(raw)) = 'bevel3d' then AStyle.RenderStyle := trsBevel3D
    else if LowerCase(Trim(raw)) = 'inset3d' then AStyle.RenderStyle := trsInset3D
    else AStyle.RenderStyle := trsFlat;
    Include(AStyle.Present, tpRenderStyle);
  end
  else if prop = 'padding' then
  begin
    AStyle.Padding := ParsePadding(raw, Vars);
    Include(AStyle.Present, tpPadding);
  end
  else if prop = 'font-family' then
  begin
    AStyle.FontName := raw;
    Include(AStyle.Present, tpFontName);
  end
  else if prop = 'font-size' then
  begin
    AStyle.FontSize := TyEvalLength(raw, Vars);
    Include(AStyle.Present, tpFontSize);
  end
  else if prop = 'font-weight' then
  begin
    if LowerCase(raw) = 'bold' then
      AStyle.FontWeight := 700
    else if LowerCase(raw) = 'normal' then
      AStyle.FontWeight := 400
    else
      AStyle.FontWeight := TyEvalLength(raw, Vars);
    Include(AStyle.Present, tpFontWeight);
  end
  else if prop = 'outline' then
  begin
    ApplyOutline(AStyle, raw, Vars);
  end
  else if prop = 'outline-offset' then
  begin
    AStyle.OutlineOffset := TyEvalLength(raw, Vars);
    // offset is meaningful only alongside 'outline'; it does not itself set tpOutline
  end
  else if prop = 'opacity' then
  begin
    AStyle.Opacity := TyEvalFloat(raw, Vars);
    Include(AStyle.Present, tpOpacity);
  end
  else
    Result := False;
end;

procedure TyStyleValueHints(const AProp: string; ADest: TStrings);
  procedure Add(const AItems: array of string);
  var s: string;
  begin
    for s in AItems do ADest.Add(s);
  end;
var
  p: string;
begin
  if ADest = nil then Exit;
  p := LowerCase(Trim(AProp));
  { Closed keyword sets, mirroring the branches in TyApplyDeclaration above. }
  if p = 'border-style' then Add(['none', 'solid', 'outset', 'inset'])
  else if p = 'background-size' then Add(['stretch', 'center', 'cover'])
  else if p = 'render-style' then Add(['bevel3d', 'inset3d', 'flat'])
  else if p = 'font-weight' then Add(['normal', 'bold'])
  else if (p = 'window-shadow') or (p = 'background-under-titlebar') then Add(['true', 'false'])
  else if p = 'window-frame' then Add(['auto', 'system'])
  else if p = 'background' then Add(['none', 'linear-gradient(', 'transparent'])
  { Colour-valued props: suggest the colour vocabulary (functions + keyword). Open beyond this. }
  else if (p = 'color') or (p = 'border-color') or (p = 'glass-tint') then
    Add(['transparent', 'var(', 'lighten(', 'darken(', 'alpha(', 'mix(', 'elevate(']);
  { Everything else (lengths, url(), font-family, opacity, ...) is free text: no hints. }
end;

{ ── #14 type key chain registry ──────────────────────────────────────────────── }

var
  { 'child=parent' lines; Names compare case-insensitively (CaseSensitive False), like the
    SameText rule matching. Small (a handful of third-party keys), so a linear IndexOfName
    is fine -- and it runs only on a ResolveStyle MISS, never on the memo hit path. }
  GTypeKeyParents: TStringList = nil;
  { Bumped on every registration change. Part of TTyStyleModel's memo anchor (CacheCurrent):
    a chain change re-resolves every key in every model, which is what "the cache key holds
    the whole chain" needs, at the cost of one integer compare on the hit path. }
  GTypeKeyChainStamp: Cardinal = 0;

function IsTypeKeyName(const S: string): Boolean;
var i: Integer;
begin
  Result := (S <> '') and (S[1] in ['A'..'Z', 'a'..'z', '_']);
  if Result then
    for i := 2 to Length(S) do
      if not (S[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) then
        Exit(False);
end;

function TyTypeKeyParent(const ATypeKey: string): string;
var idx: Integer;
begin
  Result := '';
  if (GTypeKeyParents = nil) or (GTypeKeyParents.Count = 0) then Exit;
  idx := GTypeKeyParents.IndexOfName(ATypeKey);
  if idx >= 0 then
    Result := GTypeKeyParents.ValueFromIndex[idx];
end;

function TyTypeKeyChain(const ATypeKey: string): TStringArray;
var
  k: string;
  n: Integer;
begin
  Result := nil;
  SetLength(Result, 1);
  Result[0] := ATypeKey;
  if (GTypeKeyParents = nil) or (GTypeKeyParents.Count = 0) then Exit;
  n := 1;
  k := TyTypeKeyParent(ATypeKey);
  { Registration already refuses cycles and over-long chains; the bound is a backstop so a
    walk can never spin. }
  while (k <> '') and (n < TyMaxTypeKeyChain) do
  begin
    SetLength(Result, n + 1);
    Result[n] := k;
    Inc(n);
    k := TyTypeKeyParent(k);
  end;
end;

{ Number of keys in AKey's chain, counted without the TyMaxTypeKeyChain cap (but stopping
  one past it, so a loop cannot spin). }
function ChainLength(const AKey: string): Integer;
var k: string;
begin
  Result := 1;
  k := TyTypeKeyParent(AKey);
  while (k <> '') and (Result <= TyMaxTypeKeyChain) do
  begin
    Inc(Result);
    k := TyTypeKeyParent(k);
  end;
end;

procedure TyRegisterTypeKeyParent(const ATypeKey, AParentKey: string);
var
  idx, i, steps: Integer;
  k: string;
begin
  if not IsTypeKeyName(ATypeKey) then
    raise ETyCssError.CreateFmt(rsSmTypeKeyInvalidName, [ATypeKey]);
  if not IsTypeKeyName(AParentKey) then
    raise ETyCssError.CreateFmt(rsSmTypeKeyInvalidName, [AParentKey]);
  if GTypeKeyParents = nil then
  begin
    GTypeKeyParents := TStringList.Create;
    GTypeKeyParents.CaseSensitive := False;
  end;
  idx := GTypeKeyParents.IndexOfName(ATypeKey);
  if idx >= 0 then
  begin
    if SameText(GTypeKeyParents.ValueFromIndex[idx], AParentKey) then
      Exit;   // the same link again: nothing changes, nothing to invalidate
    raise ETyCssError.CreateFmt(rsSmTypeKeyConflict,
      [ATypeKey, GTypeKeyParents.ValueFromIndex[idx], AParentKey]);
  end;
  { Cycle: walking up from the new parent must never reach the new child. The registry is
    acyclic before this call, so the walk ends; the step bound is a backstop. }
  k := AParentKey;
  steps := 0;
  while (k <> '') and (steps <= GTypeKeyParents.Count) do
  begin
    if SameText(k, ATypeKey) then
      raise ETyCssError.CreateFmt(rsSmTypeKeyCycle, [ATypeKey, AParentKey]);
    k := TyTypeKeyParent(k);
    Inc(steps);
  end;
  GTypeKeyParents.Add(ATypeKey + '=' + AParentKey);
  { Depth: the new link can lengthen the chain of every key below ATypeKey, not just its
    own, so check them all and withdraw the link if any goes over. }
  for i := 0 to GTypeKeyParents.Count - 1 do
    if ChainLength(GTypeKeyParents.Names[i]) > TyMaxTypeKeyChain then
    begin
      k := GTypeKeyParents.Names[i];
      GTypeKeyParents.Delete(GTypeKeyParents.Count - 1);
      raise ETyCssError.CreateFmt(rsSmTypeKeyTooDeep, [TyMaxTypeKeyChain, k]);
    end;
  Inc(GTypeKeyChainStamp);
end;

function TyTryRegisterTypeKeyParent(const ATypeKey, AParentKey: string): Boolean;
begin
  try
    TyRegisterTypeKeyParent(ATypeKey, AParentKey);
    Result := True;
  except
    on ETyCssError do Result := False;
  end;
end;

procedure TyUnregisterTypeKeyParent(const ATypeKey: string);
var idx: Integer;
begin
  if GTypeKeyParents = nil then Exit;
  idx := GTypeKeyParents.IndexOfName(ATypeKey);
  if idx < 0 then Exit;
  GTypeKeyParents.Delete(idx);
  Inc(GTypeKeyChainStamp);
end;

procedure TyGetRegisteredTypeKeys(AList: TStrings);
var i: Integer;
begin
  if (AList = nil) or (GTypeKeyParents = nil) then Exit;
  for i := 0 to GTypeKeyParents.Count - 1 do
    AList.Add(GTypeKeyParents.Names[i]);
end;

const
  cAddOnsDropped = 'add-on tycss that does not load was unregistered: %s';

var
  { Every TTyStyleModel alive, so a registration reaches the models made before it. }
  GLiveModels: TFPList = nil;
  GBaseLoads: Integer = 0;   // see TyBaseLoadsForTest

{ The add-on registry's listener (registered in this unit's initialization). With models alive
  it reseeds them; the first reseed raises when the registered text does not load (leaving its
  model as it was), and the registry then refuses the registration. With none alive, the usual
  case in an add-on's initialization, it loads nothing: start-up pays for no extra base load,
  and the next TTyStyleModel.Create, which loads the base anyway, finds a broken text. }
procedure ReseedLiveModels;
var
  i: Integer;
begin
  if GLiveModels = nil then Exit;
  for i := 0 to GLiveModels.Count - 1 do
    TTyStyleModel(GLiveModels[i]).ReseedBase;
end;

function TyLiveStyleModelCountForTest: Integer;
begin
  if GLiveModels = nil then
    Result := 0
  else
    Result := GLiveModels.Count;
end;

function TyBaseLoadsForTest: Integer;
begin
  Result := GBaseLoads;
end;

constructor TTyStyleModel.Create;
begin
  inherited Create;
  FRules := TFPList.Create;
  FVars := TStringList.Create;
  FBaseRules := TFPList.Create;
  FBaseVars := TStringList.Create;
  FMergedVars := TStringList.Create;
  FModeVars := TStringList.Create;
  FBaseModeVars := TStringList.Create;
  FVarOverrides := TStringList.Create;
  { a6256: the ResolveStyle memo. SORTED so IndexOf is a binary search (an unsorted
    IndexOf would be a linear scan and would give most of the win straight back), and
    CASE-SENSITIVE so the compare is a plain byte compare — two differently-cased
    spellings of the same typeKey simply memoise twice with identical values. }
  FResolveCache := TStringList.Create;
  FResolveCache.CaseSensitive := True;
  FResolveCache.Sorted := True;
  FResolveCache.Duplicates := dupIgnore;
  FMetricCache := TStringList.Create;
  FMetricCache.CaseSensitive := True;
  FMetricCache.Sorted := True;
  FMetricCache.Duplicates := dupIgnore;
  FTokenCache := TStringList.Create;
  FTokenCache.CaseSensitive := True;
  FTokenCache.Sorted := True;
  FTokenCache.Duplicates := dupIgnore;
  FTokenTexts := TStringList.Create;
  FColorTokenCache := TStringList.Create;
  FColorTokenCache.CaseSensitive := True;
  FColorTokenCache.Sorted := True;
  FColorTokenCache.Duplicates := dupIgnore;
  FRawVarCache := TStringList.Create;
  FRawVarCache.CaseSensitive := True;
  FRawVarCache.Sorted := True;
  FRawVarCache.Duplicates := dupIgnore;
  { Seed the built-in default skin. It is never cleared by user theme loads — it only applies
    (per-typeKey) when the user layer is silent. A registration reseeds it (ReseedBase). }
  ReseedBase;
  if GLiveModels = nil then
    GLiveModels := TFPList.Create;
  GLiveModels.Add(Self);
end;

destructor TTyStyleModel.Destroy;
begin
  if GLiveModels <> nil then
    GLiveModels.Remove(Self);
  ClearList(FRules);
  ClearList(FBaseRules);
  ClearModeVars;
  ClearBaseModeVars;
  InvalidateResolveCache;   // a6256: free the boxed styles before the list itself
  FResolveCache.Free;
  FMetricCache.Free;
  FTokenCache.Free;
  FTokenTexts.Free;
  FColorTokenCache.Free;
  FRawVarCache.Free;
  FRules.Free;
  FBaseRules.Free;
  FVars.Free;
  FBaseVars.Free;
  FMergedVars.Free;
  FModeVars.Free;
  FBaseModeVars.Free;
  FVarOverrides.Free;
  inherited Destroy;
end;

procedure TTyStyleModel.ClearModeVars;
{ Free every owned per-mode TStringList, then clear the index list. }
var i: Integer;
begin
  for i := 0 to FModeVars.Count - 1 do
    FModeVars.Objects[i].Free;
  FModeVars.Clear;
end;

function TTyStyleModel.ModeVarsFor(const AMode: string): TStringList;
{ The loaded vars for AMode (case-insensitive), or nil if there is no such @mode block. }
var idx: Integer;
begin
  Result := nil;
  if AMode = '' then Exit;
  idx := FModeVars.IndexOf(LowerCase(Trim(AMode)));
  if idx >= 0 then
    Result := TStringList(FModeVars.Objects[idx]);
end;

procedure TTyStyleModel.ClearBaseModeVars;
var i: Integer;
begin
  for i := 0 to FBaseModeVars.Count - 1 do
    FBaseModeVars.Objects[i].Free;
  FBaseModeVars.Clear;
end;

procedure TTyStyleModel.SnapshotBaseModeVars;
{ Deep-copy the base's currently-loaded @mode blocks (just seeded, so FModeVars holds ONLY the
  base) into FBaseModeVars, which survives later user loads that clear FModeVars. }
var i: Integer; dst: TStringList;
begin
  ClearBaseModeVars;
  for i := 0 to FModeVars.Count - 1 do
  begin
    dst := TStringList.Create;
    dst.Assign(TStringList(FModeVars.Objects[i]));
    FBaseModeVars.AddObject(FModeVars[i], dst);
  end;
end;

function TTyStyleModel.BaseModeVarsFor(const AMode: string): TStringList;
{ The base's @mode vars for AMode (case-insensitive), or nil. }
var idx: Integer;
begin
  Result := nil;
  if AMode = '' then Exit;
  idx := FBaseModeVars.IndexOf(LowerCase(Trim(AMode)));
  if idx >= 0 then
    Result := TStringList(FBaseModeVars.Objects[idx]);
end;

function TTyStyleModel.DefaultModeName: string;
{ Prefer a 'light' @mode (the convention); else the first declared @mode; else '' (single-mode). }
begin
  if FModeVars.Count = 0 then Result := ''
  else if FModeVars.IndexOf('light') >= 0 then Result := 'light'
  else Result := FModeVars[0];
end;

function TTyStyleModel.ModeNames: TStringArray;
var i: Integer;
begin
  SetLength(Result, FModeVars.Count);
  for i := 0 to FModeVars.Count - 1 do
    Result[i] := FModeVars[i];
end;

procedure TTyStyleModel.LoadBase(const ACss: string; AKeep: Boolean);
var
  oldRules: TFPList;
  oldVars, userModes, userOverrides: TStringList;
  userBaseDir: string;
  loaded: Boolean;
begin
  Inc(GBaseLoads);
  { LoadInto is a REPLACE load. Besides the layer it fills it resets the @mode blocks, the
    runtime var overrides and the asset folder, which belong to the user layer, and it
    validates against the base vars already there. So it gets fresh lists for all of them,
    exactly as in a new model, and the user's go back afterwards. }
  oldRules := FBaseRules;
  oldVars := FBaseVars;
  userModes := FModeVars;
  userOverrides := FVarOverrides;
  userBaseDir := FThemeBaseDir;
  FBaseRules := TFPList.Create;
  FBaseVars := TStringList.Create;
  FModeVars := TStringList.Create;
  FVarOverrides := TStringList.Create;
  loaded := False;
  try
    LoadInto(FBaseRules, FBaseVars, ACss);
    loaded := True;
    { Snapshot those base @mode blocks so they survive later (clearing) user loads and can be
      layered under a dual-mode user theme's own @mode. They are dropped from FModeVars below:
      the base @mode must NOT be the ACTIVE user @mode layer (only the preserved fallback). }
    if AKeep then
      SnapshotBaseModeVars;
  finally
    ClearModeVars;
    FModeVars.Free;
    FVarOverrides.Free;
    FModeVars := userModes;
    FVarOverrides := userOverrides;
    FThemeBaseDir := userBaseDir;
    if loaded and AKeep then
    begin
      ClearList(oldRules);
      oldRules.Free;
      oldVars.Free;
    end
    else
    begin
      ClearList(FBaseRules);
      FBaseRules.Free;
      FBaseVars.Free;
      FBaseRules := oldRules;
      FBaseVars := oldVars;
    end;
    { A load that succeeded bumped FVersion, the anchor every memo checks, and merged over the
      fresh lists; merge again over the user's. A failed one changed neither. }
    if loaded then
      RebuildMergedVars;
  end;
end;

function BaseCssWith(const AAddOnCss: string): string;
{ The light base, then what the add-ons registered, then the per-mode contrast snippet, so the
  base picks up its per-mode --on-surface/--surface/--border. (TyBuiltinThemeCss alone is
  single-mode — it is byte-synced to light.tycss and must not change; the @mode lives in a
  separate constant.) }
begin
  Result := TyBuiltinThemeCss + LineEnding + AAddOnCss + LineEnding + TyBuiltinBaseModeCss;
end;

function TTyStyleModel.DropBrokenAddOns: string;
{ The rare path, after the base did not load with every add-on's text. If the base loads with
  none, the add-ons are tried one at a time in registration order, each on top of those that
  loaded (an add-on may build on one registered before it); each that does not load is
  unregistered. Returns '"name": message' for each dropped one, joined by '; ', or '' when none
  is at fault (nothing is dropped then). Every load here is a trial: the base stays as it was. }
var
  names: TStringArray;
  kept, candidate: string;
  i: Integer;
begin
  Result := '';
  try
    LoadBase(BaseCssWith(''), False);
  except
    Exit;   // the base itself does not load: not an add-on's fault
  end;
  names := TyAddOnNames;
  kept := '';
  for i := 0 to High(names) do
  begin
    if kept = '' then
      candidate := TyAddOnCssOf(names[i])
    else
      candidate := kept + LineEnding + TyAddOnCssOf(names[i]);
    try
      LoadBase(BaseCssWith(candidate), False);
      kept := candidate;
    except
      on E: Exception do
      begin
        TyUnregisterAddOnCssSilently(names[i]);   // the listeners would reseed this model inside its own seed
        if Result <> '' then
          Result := Result + '; ';
        Result := Result + '"' + names[i] + '": ' + E.Message;
      end;
    end;
  end;
end;

procedure TTyStyleModel.ReseedBase;
var
  dropped: string;
begin
  try
    LoadBase(BaseCssWith(TyAddOnCss), True);
    Exit;
  except
    if Length(TyAddOnNames) = 0 then
      raise;
  end;
  { Outside the handler, so the trial loads raise and catch their own exceptions on their own. }
  dropped := DropBrokenAddOns;
  if dropped <> '' then
    raise ETyCssError.CreateFmt(cAddOnsDropped, [dropped]);
  { no add-on is at fault: load again and let it raise what it raised }
  LoadBase(BaseCssWith(TyAddOnCss), True);
end;

procedure TTyStyleModel.Clear;
{ Clears only the USER layer (rules + :root vars + @mode blocks); the built-in base
  layer is permanent. The active FMode name is kept (a re-load may bring it back), but
  with no mode blocks it simply contributes nothing. }
begin
  ClearList(FRules);
  FVars.Clear;
  ClearModeVars;
  FVarOverrides.Clear;   // v3/A: a full clear drops the runtime accent override too
  FThemeBaseDir := '';   // no user theme -> no asset base dir
  RebuildMergedVars;
  Inc(FVersion);
end;

procedure TTyStyleModel.ClearList(ARules: TFPList);
var i: Integer;
begin
  for i := 0 to ARules.Count - 1 do
    TObject(ARules[i]).Free;
  ARules.Clear;
end;

procedure TTyStyleModel.SetMode(const AMode: string);
{ P3 (D7). Switch the active @mode and re-merge so the new mode's :root overrides win.
  Bumps ThemeVersion (the §3.8 switch/cache anchor) so override caches and any
  version-keyed consumers re-resolve. No-ops on an unchanged mode. }
begin
  if FMode = AMode then Exit;
  FMode := AMode;
  RebuildMergedVars;
  Inc(FVersion);
end;

procedure TTyStyleModel.RefreshSystemTokens;
{ P4 (D8). Re-merge (re-resolving system-* sentinels via the hooks) + bump version,
  with no mode change — the live-accent-change path. See the interface comment. }
begin
  RebuildMergedVars;
  Inc(FVersion);
end;

function TyNormVarName(const AName: string): string;
{ Trim + drop a leading '--' so callers may pass either '--accent' or 'accent';
  the merged var set keys custom properties WITHOUT the leading '--' (see FVars). }
begin
  Result := Trim(AName);
  if (Length(Result) >= 2) and (Result[1] = '-') and (Result[2] = '-') then
    Delete(Result, 1, 2);
end;

procedure TTyStyleModel.SetVarOverride(const AName, AValue: string);
{ v3/A. Set/replace a top-layer var override and re-resolve. The value is FAIL-FAST
  validated (trial-resolved as a colour against the live vars) BEFORE it is committed, so
  a bad value raises HERE with the prior state intact — NOT committed to then crash every
  subsequent paint (the main resolve path is unguarded, unlike ResolveOverride). An empty
  value folds into ClearVarOverride (the TStringList delete-on-empty quirk made bare). The
  colour-only check matches Phase A's scope (only --accent is overridden today). }
var n: string;
begin
  n := TyNormVarName(AName);
  if n = '' then Exit;
  if Trim(AValue) = '' then begin ClearVarOverride(n); Exit; end;
  TyEvalColor(AValue, FMergedVars);   // trial-resolve; raises on a bad value -> reject, prior state intact
  FVarOverrides.Values[n] := AValue;
  RebuildMergedVars;
  Inc(FVersion);
end;

procedure TTyStyleModel.ClearVarOverride(const AName: string);
{ v3/A. Drop one override (no-op if it was not set). }
var idx: Integer;
begin
  idx := FVarOverrides.IndexOfName(TyNormVarName(AName));
  if idx < 0 then Exit;
  FVarOverrides.Delete(idx);
  RebuildMergedVars;
  Inc(FVersion);
end;

procedure TTyStyleModel.ClearVarOverrides;
{ v3/A. Drop every override (no-op if none). }
begin
  if FVarOverrides.Count = 0 then Exit;
  FVarOverrides.Clear;
  RebuildMergedVars;
  Inc(FVersion);
end;

function TTyStyleModel.VarOverride(const AName: string): string;
{ v3/A. The current override value for AName, or '' if not overridden. }
begin
  Result := FVarOverrides.Values[TyNormVarName(AName)];
end;

function TTyStyleModel.ResolveMetric(const AName: string; ADefault: Integer): Integer;
{ v3/C. Named length metric from the merged vars; ADefault when absent/unparseable.
  a6256: memoised on the same FVersion anchor as ResolveStyle — see FMetricCache. The
  DEFAULT is part of the key: the same token is legitimately asked for with different
  fallbacks (--caption-button-width defaults to 46 on the bar and to a skin value
  elsewhere), and an unset token returns the caller's default, so keying on the name
  alone would hand one caller another caller's fallback. }
var
  v, key: string;
  idx: Integer;
begin
  if CacheCurrent then
  begin
    key := AName + '|' + IntToStr(ADefault);
    idx := FMetricCache.IndexOf(key);
    if idx >= 0 then
      Exit(Integer(PtrInt(FMetricCache.Objects[idx])));
  end
  else
  begin
    ReanchorCache;
    key := AName + '|' + IntToStr(ADefault);
  end;

  Result := ADefault;
  Inc(FTokenLookups);
  v := Trim(FMergedVars.Values[TyNormVarName(AName)]);
  if v <> '' then
    try
      Result := TyEvalLength(v, FMergedVars);
    except
      Result := ADefault;
    end;
  FMetricCache.AddObject(key, TObject(PtrInt(Result)));
end;

function TTyStyleModel.RawVar(const AName: string): string;
{ v3/C5. Raw merged-var value ('' if unset). No evaluation.
  #204: memoised on the FVersion anchor, as ResolveToken is -- see FRawVarCache. }
var
  key: string;
  idx: Integer;
begin
  key := TyNormVarName(AName);
  if FCacheVerValid and (FCacheVer = FVersion) then
  begin
    idx := FRawVarCache.IndexOf(key);
    if idx >= 0 then
      Exit(FTokenTexts[PtrInt(FRawVarCache.Objects[idx])]);
  end
  else
  begin
    InvalidateResolveCache;
    FCacheVer := FVersion;
    FCacheVerValid := True;
  end;

  Inc(FTokenLookups);
  Result := FMergedVars.Values[key];
  FRawVarCache.AddObject(key, TObject(PtrInt(FTokenTexts.Add(Result))));
end;

procedure TTyStyleModel.RebuildMergedVars;
{ Merge the token layers ONCE per load/mode-switch: base derives first, the user :root
  overrides same-named vars, then the ACTIVE @mode block's vars overlay on top (so a
  dual-mode theme's per-mode :root wins, P3/D7). ResolveStyle evaluates every rule
  against this set, so overriding a SEED re-derives the whole family (var-on-var resolves
  through TyEvalColor at resolve time). An unset/unknown FMode contributes nothing. }
var i: Integer; mv, bmv: TStringList;
begin
  FMergedVars.Clear;
  FMergedVars.Assign(FBaseVars);
  { Base @mode UNDER the user layer (only when the USER theme itself is dual-mode). A skin's
    @mode blocks otherwise carry ONLY the tokens it overrides, so per-mode base tokens it omits
    (notably --on-surface) would fall back to the mode-less default and render dark ink on a dark
    surface. Layering the base's per-mode vars here fixes the controls a skin does not restyle
    (menu/tree/tabset/…), while the user :root + user @mode below still WIN for anything the skin
    sets (its accent, radius, surfaces), so identity is preserved. A single-mode theme (no @mode)
    keeps its one look — the guard skips this layer. }
  if FModeVars.Count > 0 then
  begin
    bmv := BaseModeVarsFor(FMode);
    if bmv <> nil then
      for i := 0 to bmv.Count - 1 do
        FMergedVars.Values[bmv.Names[i]] := bmv.ValueFromIndex[i];
  end;
  for i := 0 to FVars.Count - 1 do
    FMergedVars.Values[FVars.Names[i]] := FVars.ValueFromIndex[i];
  mv := ModeVarsFor(FMode);
  if mv <> nil then
    for i := 0 to mv.Count - 1 do
      FMergedVars.Values[mv.Names[i]] := mv.ValueFromIndex[i];
  { P4 (A5 / D8) dynamic OS tokens. AFTER the merge, swap any 'system-accent' /
    'system-mode' sentinel VALUE for the live OS state, so '--accent: system-accent;'
    resolves to the OS accent and ResolveStyle sees a concrete hex/mode. }
  ApplySystemTokens(FMergedVars);
  { v3/A runtime overrides — the TOP layer. Applied AFTER the @mode overlay AND after
    ApplySystemTokens, so a user-picked --accent beats both the theme's per-mode accent
    and the live OS accent, and survives a light/dark flip (the override outranks @mode). }
  for i := 0 to FVarOverrides.Count - 1 do
    FMergedVars.Values[FVarOverrides.Names[i]] := FVarOverrides.ValueFromIndex[i];
end;

procedure TTyStyleModel.ValidateRules(ARules: TFPList; AVars: TStrings);
{ Load-time fail-fast: try-evaluate every declaration against AVars once, BEFORE the
  load commits, so a bad value (undefined var / malformed expression) raises with the
  PREVIOUS theme intact — preserving the old eager-bake's "broken load throws + keeps
  the old theme" contract now that real evaluation is deferred to resolve time. }
var i, di: Integer; e: TTyStyleRuleEntry; dummy: TTyStyleSet;
begin
  for i := 0 to ARules.Count - 1 do
  begin
    e := TTyStyleRuleEntry(ARules[i]);
    dummy := EmptyStyleSet;
    for di := 0 to High(e.Decls) do
      TyApplyDeclaration(dummy, e.Decls[di].Prop, e.Decls[di].RawValue, AVars);
  end;
end;

procedure TTyStyleModel.AddEntryTo(ARules: TFPList; const ATypeName, AVariant: string;
  AHasState: Boolean; AState: TTyState; const ADecls: array of TTyCssDeclaration);
var e: TTyStyleRuleEntry; i: Integer;
begin
  e := TTyStyleRuleEntry.Create;
  e.TypeName := ATypeName;
  e.Variant := AVariant;
  e.HasState := AHasState;
  e.State := AState;
  SetLength(e.Decls, Length(ADecls));
  for i := 0 to High(ADecls) do e.Decls[i] := ADecls[i];
  ARules.Add(e);
end;

procedure TTyStyleModel.ApplyAllMatching(ARules: TFPList; const ATypeName, AVariant: string;
  AHasState: Boolean; AState: TTyState; var AResult: TTyStyleSet);
{ Apply EVERY matching entry's decls in list (FORWARD) order, so a later-appended
  entry (additive load / @import / a duplicate rule) overwrites only the properties it
  sets — per-property merge within a layer. Single-load themes have one entry per slot,
  so this degenerates to apply-one (golden unchanged); TestDuplicateRuleLastWins still
  passes (both entries apply forward, the later overwrites the field). }
var
  i: Integer;
  e: TTyStyleRuleEntry;
begin
  for i := 0 to ARules.Count - 1 do
  begin
    e := TTyStyleRuleEntry(ARules[i]);
    if SameText(e.TypeName, ATypeName) and SameText(e.Variant, AVariant)
       and (e.HasState = AHasState) and ((not AHasState) or (e.State = AState)) then
      ApplyEntry(AResult, e);
  end;
end;

procedure TTyStyleModel.ApplyEntry(var AResult: TTyStyleSet; AEntry: TTyStyleRuleEntry);
{ Apply a matched rule's raw declarations IN ORDER onto AResult, evaluating each
  against the merged vars. In-order application reproduces the eager bake exactly
  (overwrite-by-field; shorthands expand the same), so the pixel baseline holds. }
var di: Integer;
begin
  for di := 0 to High(AEntry.Decls) do
    TyApplyDeclaration(AResult, AEntry.Decls[di].Prop, AEntry.Decls[di].RawValue, FMergedVars);
end;

function TTyStyleModel.UserHasTypeKey(const ATypeKey: string): Boolean;
{ True if the user layer supplies a BASE rule for this typeKey — variant-less and
  state-less, i.e. a rule that can stand as the control's plain look. That single match
  suppresses the ENTIRE built-in layer for the typeKey, including base-state defaults the
  user didn't override: the theme owns the control's look once it dresses it, and no
  built-in property bleeds in.

  WHY the base-rule requirement rather than "any rule at all": a variant-only or state-only
  block is an ADD-ON to a look the theme never defined, so suppressing on it left the
  control with NOTHING — no fill, no border, no ink. That is not hypothetical; e0e8d7c gave
  14 built-in skins a `TyToggleSwitch.on-titlebar { color: … }` ink tweak and thereby
  erased their toggle switches everywhere, which rendered as a blank white patch on the
  Ant Design title bar. Every repo theme ships a base rule for the typeKeys it actually
  dresses, so this narrowing is a no-op for them and only restores the base layer for the
  add-on-only case.

  Only a THEME takes a key over this way. An additive load copies the base rules for a key in
  ahead of its own plain rule for it (AdoptBaseRules), so a patch never does. }
var
  i: Integer;
  e: TTyStyleRuleEntry;
begin
  Result := False;
  for i := 0 to FRules.Count - 1 do
  begin
    e := TTyStyleRuleEntry(FRules[i]);
    if SameText(e.TypeName, ATypeKey) and (e.Variant = '') and (not e.HasState) then
      Exit(True);
  end;
end;

procedure TTyStyleModel.AdoptBaseRules(ANewRules: TFPList);
{ #106. An additive load calls this just before it appends ANewRules to the user layer. A plain
  rule there makes UserHasTypeKey true for its key, and ResolveStyle then drops every base rule
  for that key. That is right for a theme, which dresses the control itself, and wrong for a patch
  on a key the theme leaves to the base layer: on the default theme a padding-only TyCascader rule
  erased the cascader's fill, border and ink, while the same rule on TyEdit, which the theme does
  dress, only moved the padding.

  So for every key the new rules give a plain rule and the user layer does not own yet, copy the
  base rules for it to the FRONT of the user layer, in base order. The key then resolves as if
  the theme had written those rules: the patch, appended after them, changes only what it
  declares, and the :hover/:focus rules still apply over it, as a theme's own do on TyEdit. }
var
  keys: TStringList;
  i, ins: Integer;
  e: TTyStyleRuleEntry;
begin
  keys := TStringList.Create;   // case-insensitive, like UserHasTypeKey's SameText
  try
    keys.Sorted := True;
    keys.Duplicates := dupIgnore;
    for i := 0 to ANewRules.Count - 1 do
    begin
      e := TTyStyleRuleEntry(ANewRules[i]);
      if (e.Variant = '') and (not e.HasState) and (not UserHasTypeKey(e.TypeName)) then
        keys.Add(e.TypeName);
    end;
    if keys.Count = 0 then Exit;
    ins := 0;
    for i := 0 to FBaseRules.Count - 1 do
    begin
      e := TTyStyleRuleEntry(FBaseRules[i]);
      if keys.IndexOf(e.TypeName) < 0 then Continue;
      AddEntryTo(FRules, e.TypeName, e.Variant, e.HasState, e.State, e.Decls);
      FRules.Move(FRules.Count - 1, ins);
      Inc(ins);
    end;
  finally
    keys.Free;
  end;
end;

procedure TTyStyleModel.AddSheetInto(ASheet: TTyCssStylesheet; ATmpRules: TFPList;
  ATmpVars, ATmpModes: TStrings);
{ Append ONE parsed sheet's own vars (over, new wins) + rules (after, so later wins via
  apply-all-forward) + @mode blocks into the accumulating tmp lists. Imports are NOT
  handled here — the recursive ExpandSheet has already spliced them in BEFORE calling
  this. @mode blocks accumulate into ATmpModes (Names[i]=lower(mode), Objects[i]=owned
  TStringList); a later sheet's same-mode vars override earlier ones (importer wins). }
var
  ri, si, vi, mi, idx: Integer;
  rule: TTyCssRule;
  sel: TTyCssSelector;
  mb: TTyCssModeBlock;
  dest: TStringList;
begin
  for vi := 0 to ASheet.RootVars.Count - 1 do
    ATmpVars.Values[ASheet.RootVars.Names[vi]] := ASheet.RootVars.ValueFromIndex[vi];
  for ri := 0 to ASheet.Rules.Count - 1 do
  begin
    rule := TTyCssRule(ASheet.Rules[ri]);
    for si := 0 to High(rule.Selectors) do
    begin
      sel := rule.Selectors[si];
      // store the RAW declarations; evaluation is deferred to ResolveStyle (D2)
      AddEntryTo(ATmpRules, sel.TypeName, sel.Variant, sel.HasState, sel.State,
                 rule.Declarations);
    end;
  end;
  // @mode blocks: merge into the per-mode accumulator (copy out before the sheet frees).
  for mi := 0 to ASheet.ModeBlocks.Count - 1 do
  begin
    mb := TTyCssModeBlock(ASheet.ModeBlocks[mi]);
    idx := ATmpModes.IndexOf(LowerCase(Trim(mb.Mode)));
    if idx < 0 then
    begin
      dest := TStringList.Create;
      ATmpModes.AddObject(LowerCase(Trim(mb.Mode)), dest);
    end
    else
      dest := TStringList(ATmpModes.Objects[idx]);
    for vi := 0 to mb.Vars.Count - 1 do
      dest.Values[mb.Vars.Names[vi]] := mb.Vars.ValueFromIndex[vi];
  end;
end;

procedure TTyStyleModel.ExpandSheet(ASheet: TTyCssStylesheet; ATmpRules: TFPList;
  ATmpVars, ATmpModes: TStrings; const ABaseDir: string; AActive, ADone: TStrings; ADepth: Integer);
{ Recursively flatten ASheet into (ATmpRules, ATmpVars): each @import target is loaded,
  parsed and expanded FIRST (so its rules/vars are the LOWER layer), then THIS sheet's own
  vars/rules are appended on top (so the importer overrides — same-name var override + a
  later-appended rule wins via ApplyAllMatching forward order). base-dir is a STACK
  (ABaseDir is this sheet's own dir; each child uses its OWN dir) for nested relative
  resolution. Cycle guard: AActive = ancestor stack (re-entry on it = cycle -> raise);
  ADone = permanently-seen set (idempotent diamond: a shared base loads ONCE). A hard
  depth cap is the backstop. All file I/O lives here; the parser stays pure. }
var
  ii: Integer;
  rawPath, resolved, canon, childDir: string;
  childSheet: TTyCssStylesheet;
  parser: TTyCssParser;
  sl: TStringList;
begin
  if ADepth > cMaxImportDepth then
    raise ETyCssError.CreateFmt(rsSmImportNestingTooDeep, [cMaxImportDepth]);
  for ii := 0 to High(ASheet.Imports) do
  begin
    rawPath := Trim(ASheet.Imports[ii]);
    if rawPath = '' then
      raise ETyCssError.Create(rsSmImportEmptyPath);
    // Resolve relative to THIS sheet's directory (the bundle/theme root). An absolute or
    // already-existing path is used as-is; otherwise fall back to ABaseDir + path.
    resolved := rawPath;
    if (ABaseDir <> '') and not FileExists(resolved)
       and FileExists(ABaseDir + rawPath) then
      resolved := ABaseDir + rawPath;
    if not FileExists(resolved) then
      raise ETyCssError.CreateFmt(rsSmImportTargetNotFound, [rawPath]);
    canon := LowerCase(ExpandFileName(resolved));   // win32: case-insensitive canonical key
    if AActive.IndexOf(canon) >= 0 then
      raise ETyCssError.CreateFmt(rsSmImportCycleDetected, [rawPath]);
    if ADone.IndexOf(canon) >= 0 then
      Continue;   // diamond: this file was already spliced in once — skip (idempotent)

    sl := TStringList.Create;
    try
      sl.LoadFromFile(resolved);
      parser := TTyCssParser.Create(sl.Text);
      try
        childSheet := parser.Parse;
        try
          AActive.Add(canon);
          ADone.Add(canon);
          try
            childDir := ExtractFilePath(ExpandFileName(resolved));
            ExpandSheet(childSheet, ATmpRules, ATmpVars, ATmpModes, childDir,
                        AActive, ADone, ADepth + 1);
          finally
            AActive.Delete(AActive.IndexOf(canon));   // pop active stack (keep ADone)
          end;
        finally
          childSheet.Free;
        end;
      finally
        parser.Free;
      end;
    finally
      sl.Free;
    end;
  end;
  // THEN this sheet's own content, on top of everything it imported.
  AddSheetInto(ASheet, ATmpRules, ATmpVars, ATmpModes);
end;

procedure TTyStyleModel.LoadInto(ARules: TFPList; AVars: TStrings; const ASource: string;
  AReplace: Boolean);

  // Free every owned per-mode TStringList in a tmp mode accumulator, then the list.
  procedure FreeModeAccum(AModes: TStringList);
  var k: Integer;
  begin
    if AModes = nil then Exit;
    for k := 0 to AModes.Count - 1 do
      AModes.Objects[k].Free;
    AModes.Free;
  end;

var
  parser: TTyCssParser; sheet: TTyCssStylesheet;
  tmpRules: TFPList; tmpVars, tmpMerged, active, done, tmpModes: TStringList;
  ri, mi, vi, idx: Integer;
  mv, dest: TStringList;
begin
  tmpRules := TFPList.Create;
  tmpVars := TStringList.Create;
  tmpMerged := TStringList.Create;
  active := TStringList.Create;
  done := TStringList.Create;
  tmpModes := TStringList.Create;   // Names[i]=lower(mode), Objects[i]=owned TStringList
  try
    parser := TTyCssParser.Create(ASource);
    try
      sheet := parser.Parse;
      try
        // Recursively expand @import targets first (lower layer), then this sheet on top.
        // The top-level base dir is the active theme-file dir (GThemeBaseDir, set by
        // LoadFromFile; empty for LoadFromCss -> relative @import that doesn't exist errors).
        ExpandSheet(sheet, tmpRules, tmpVars, tmpModes, GThemeBaseDir, active, done, 0);
      finally
        sheet.Free;
      end;
    finally
      parser.Free;
    end;
    // Fail-fast on bad VALUES before committing (against base (+) this layer), so a
    // broken theme raises with the previous theme still active. A dual-mode theme's
    // SHARED body may reference vars defined ONLY inside @mode blocks (e.g. a per-mode
    // transparent-fill); union EVERY loaded mode's vars into the validation set so such
    // mode-conditional vars resolve here (a var defined in at least one mode is valid).
    tmpMerged.Assign(FBaseVars);
    if not AReplace then   // additive: the new rules also see the EXISTING user vars
      for ri := 0 to AVars.Count - 1 do
        tmpMerged.Values[AVars.Names[ri]] := AVars.ValueFromIndex[ri];
    for ri := 0 to tmpVars.Count - 1 do
      tmpMerged.Values[tmpVars.Names[ri]] := tmpVars.ValueFromIndex[ri];
    for mi := 0 to tmpModes.Count - 1 do
    begin
      mv := TStringList(tmpModes.Objects[mi]);
      for vi := 0 to mv.Count - 1 do
        tmpMerged.Values[mv.Names[vi]] := mv.ValueFromIndex[vi];
    end;
    // P4: resolve 'system-accent'/'system-mode' sentinels so a theme seeded with them
    // validates against a concrete OS colour/mode (not the unparseable literal token).
    ApplySystemTokens(tmpMerged);
    ValidateRules(tmpRules, tmpMerged);
    // Commit. Replace clears first; additive appends rules + merges vars (new wins) so
    // the appended entries sort LAST (importer/override wins via ApplyAllMatching order).
    // An additive load first brings in the base rules for a key it would take over (#106).
    if (not AReplace) and (ARules = FRules) then
      AdoptBaseRules(tmpRules);
    if AReplace then
    begin
      ClearList(ARules);
      AVars.Clear;
      ClearModeVars;
      FVarOverrides.Clear;   // v3/A (D2): a REPLACE theme load resets the runtime accent override
      // §3.8 REPLACE adopts the new theme's asset base dir (set by LoadFromFile/
      // LoadFromSource via the GThemeBaseDir global; '' for a pure-string load).
      // Additive loads keep the current theme's dir (compose onto the active theme).
      FThemeBaseDir := GThemeBaseDir;
    end;
    for ri := 0 to tmpRules.Count - 1 do ARules.Add(tmpRules[ri]);
    tmpRules.Clear;   // ownership transferred to ARules; clear list only (do NOT free entries)
    if AReplace then
      AVars.Assign(tmpVars)
    else
      for ri := 0 to tmpVars.Count - 1 do
        AVars.Values[tmpVars.Names[ri]] := tmpVars.ValueFromIndex[ri];
    // Commit @mode blocks into model storage (replace cleared FModeVars above; additive
    // merges per-mode, new wins). The tmp per-mode lists are COPIED, not transferred.
    for mi := 0 to tmpModes.Count - 1 do
    begin
      mv := TStringList(tmpModes.Objects[mi]);
      idx := FModeVars.IndexOf(tmpModes[mi]);
      if idx < 0 then
      begin
        dest := TStringList.Create;
        FModeVars.AddObject(tmpModes[mi], dest);
      end
      else
        dest := TStringList(FModeVars.Objects[idx]);
      for vi := 0 to mv.Count - 1 do
        dest.Values[mv.Names[vi]] := mv.ValueFromIndex[vi];
    end;
  except
    ClearList(tmpRules);  // free entries built before the failure
    tmpRules.Free; tmpVars.Free; tmpMerged.Free; active.Free; done.Free;
    FreeModeAccum(tmpModes);
    raise;
  end;
  tmpRules.Free; tmpVars.Free; tmpMerged.Free; active.Free; done.Free;
  FreeModeAccum(tmpModes);
  RebuildMergedVars;   // base (+) user (+) active @mode, for resolve-time evaluation
  Inc(FVersion);       // §3.8: every load bumps the version (cache/switch anchor)
end;

procedure TTyStyleModel.LoadFromCss(const ASource: string);
begin
  LoadInto(FRules, FVars, ASource, True);
end;

procedure TTyStyleModel.LoadFromCssAdditive(const ASource: string);
begin
  LoadInto(FRules, FVars, ASource, False);
end;

function TTyStyleModel.MaxGlassBlur: Integer;

  function ScanLayer(ARules: TFPList; ASkipUserKeys: Boolean): Integer;
  var
    i, di, gb: Integer;
    e: TTyStyleRuleEntry;
  begin
    Result := 0;
    for i := 0 to ARules.Count - 1 do
    begin
      e := TTyStyleRuleEntry(ARules[i]);
      // Honour the user-suppresses-base rule: skip base entries for typeKeys the
      // user theme defines (their base glass tokens are suppressed by ResolveStyle).
      if ASkipUserKeys and UserHasTypeKey(e.TypeName) then Continue;
      // Entries now hold raw decls; evaluate any glass-blur against the merged vars.
      for di := 0 to High(e.Decls) do
        if LowerCase(Trim(e.Decls[di].Prop)) = 'glass-blur' then
        begin
          gb := TyEvalLength(e.Decls[di].RawValue, FMergedVars);
          if gb > Result then Result := gb;
        end;
    end;
  end;

var
  u, b: Integer;
begin
  u := ScanLayer(FRules, False);
  // A7: with property cascade ON, base entries are NOT suppressed by a user typeKey
  // (ResolveStyle always applies the base layer), so base glass-blur must count too.
  b := ScanLayer(FBaseRules, not FPropertyCascade);
  if u > b then Result := u else Result := b;
end;

procedure TTyStyleModel.LoadFromFile(const AFileName: string);
var sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(AFileName);
    // Resolve url() assets relative to the theme file's folder while parsing.
    GThemeBaseDir := ExtractFilePath(ExpandFileName(AFileName));
    try
      LoadFromCss(sl.Text);
    finally
      GThemeBaseDir := '';
    end;
  finally
    sl.Free;
  end;
end;

procedure TTyStyleModel.LoadFromSource(ASource: ITyThemeSource);
var
  baseDir: string;
begin
  if ASource = nil then
    raise ETyCssError.Create('LoadFromSource: nil theme source');
  // A directory bundle carries an on-disk root; reuse the existing file-based url()/
  // @import resolution (GThemeBaseDir) so it is byte-identical to LoadFromFile of the
  // entry sheet (the golden guard). A zip bundle has no dir -> empty base (relative
  // file url()/@import won't resolve; that is the documented zipped-image follow-up).
  baseDir := ASource.AssetBaseDir;
  if baseDir <> '' then
    GThemeBaseDir := ExtractFilePath(ExpandFileName(IncludeTrailingPathDelimiter(baseDir)));
  try
    LoadFromCss(ASource.RootCss);
  finally
    GThemeBaseDir := '';
  end;
end;

procedure TTyStyleModel.ResolveLayer(ARules: TFPList; const ATypeKey, AStyleClass: string;
  AStates: TTyStateSet; var AResult: TTyStyleSet);
const
  // fixed state application order: selected (resting layer) first, then the
  // transient feedback states, then disabled last (highest precedence). selected
  // goes first so hover/active can override its conflicting props per-property
  // while selected-only props (e.g. a border-color) survive.
  cStateOrder: array[0..4] of TTyState = (tysSelected, tysHover, tysFocused, tysActive, tysDisabled);
var
  variants: TStringList;
  vi, si: Integer;
  v: string;
  st: TTyState;
begin
  variants := TStringList.Create;
  try
    variants.Delimiter := ' ';
    variants.StrictDelimiter := False; // collapse multiple spaces
    variants.DelimitedText := Trim(AStyleClass);
    // 1) type base rule (no variant, no state)
    ApplyAllMatching(ARules, ATypeKey, '', False, tysNormal, AResult);
    // 2) each variant token, in textual order, base-state rule (TypeName.variant)
    for vi := 0 to variants.Count - 1 do
    begin
      v := Trim(variants[vi]);
      if v = '' then Continue;
      ApplyAllMatching(ARules, ATypeKey, v, False, tysNormal, AResult);
    end;
    // 3) state layers present in AStates, in fixed order;
    //    for each state apply TypeName:state then each TypeName.variant:state
    for si := 0 to High(cStateOrder) do
    begin
      st := cStateOrder[si];
      if not (st in AStates) then Continue;
      ApplyAllMatching(ARules, ATypeKey, '', True, st, AResult);
      for vi := 0 to variants.Count - 1 do
      begin
        v := Trim(variants[vi]);
        if v = '' then Continue;
        ApplyAllMatching(ARules, ATypeKey, v, True, st, AResult);
      end;
    end;
  finally
    variants.Free;
  end;
end;

{ ===== #14: stage interleave for the keys below a chain's root ====================

  Stages ("tiers"), in the order ResolveLayer applies them inside one layer:
    0 = the plain Key rule, 1 = Key.variant (StyleClass order), 2.. = one per state in
    cTierStates (Key:state, then Key.variant:state).
  A child's rules at tier T beat whatever its ancestors last wrote at a tier <= T, and lose
  to what they last wrote at a tier > T: a plain TagButton background does not swallow the
  parent's :hover / :disabled, TagButton:hover beats TyButton:hover, TagButton.primary beats
  TyButton.primary, TyButton:hover still beats TagButton.primary. Within a tier the
  ancestor goes first and the child second, so ties go to the child; several links stack the
  same way, root to leaf.

  "Last wrote" is literal: the root's own resolution is the unchanged layer-major one (built-in
  layer, all tiers, then the user layer, all tiers), so a user-layer plain rule that already
  overrode a built-in :hover in the PARENT'S OWN result counts as tier 0 -- the child sees the
  parent exactly as the parent looks. With no child rules nothing is written below the root
  and the result is the parent's, byte for byte. }
const
  cTierStates: array[0..4] of TTyState =   // = ResolveLayer's cStateOrder; keep in step
    (tysSelected, tysHover, tysFocused, tysActive, tysDisabled);
  cTierCount = 7;   // tier 0, tier 1, then the five cTierStates

function TTyStyleModel.EntryProps(AEntry: TTyStyleRuleEntry): TTyPropSet;
{ The properties AEntry writes. Its Present flags, plus the three sub-field declarations that
  write a field without raising a flag of their own. }
var
  s: TTyStyleSet;
  di: Integer;
  n: string;
begin
  if AEntry.PropsKnown then Exit(AEntry.Props);
  s := EmptyStyleSet;
  Result := [];
  for di := 0 to High(AEntry.Decls) do
  begin
    TyApplyDeclaration(s, AEntry.Decls[di].Prop, AEntry.Decls[di].RawValue, FMergedVars);
    n := LowerCase(Trim(AEntry.Decls[di].Prop));
    if (n = 'background-size') or (n = 'background-blur') then Include(Result, tpBackground)
    else if n = 'outline-offset' then Include(Result, tpOutline);
  end;
  Result := Result + s.Present;
  AEntry.Props := Result;
  AEntry.PropsKnown := True;
end;

procedure TTyStyleModel.ForTier(ARules: TFPList; const AKey: string; AVariants: TStrings;
  AStates: TTyStateSet; ATier: Integer; AApply: Boolean; var AResult: TTyStyleSet;
  var AProps: TTyPropSet; var ALastTier: array of Integer);
{ Visit the rules of ONE tier of AKey in ResolveLayer's order. AApply: apply each into AResult
  and add what it writes to AProps. Otherwise: only record ATier as the last writer tier of
  every property each rule writes (ALastTier is indexed by Ord(TTyProp)). }

  procedure Cell(const AVariant: string; AHasState: Boolean; AState: TTyState);
  var
    i: Integer;
    e: TTyStyleRuleEntry;
    ps: TTyPropSet;
    p: TTyProp;
  begin
    for i := 0 to ARules.Count - 1 do
    begin
      e := TTyStyleRuleEntry(ARules[i]);
      if SameText(e.TypeName, AKey) and SameText(e.Variant, AVariant)
         and (e.HasState = AHasState) and ((not AHasState) or (e.State = AState)) then
      begin
        ps := EntryProps(e);
        if AApply then
        begin
          ApplyEntry(AResult, e);
          AProps := AProps + ps;
        end
        else
          for p := Low(TTyProp) to High(TTyProp) do
            if p in ps then ALastTier[Ord(p)] := ATier;
      end;
    end;
  end;

var
  vi: Integer;
  st: TTyState;
begin
  if ATier = 0 then
    Cell('', False, tysNormal)
  else if ATier = 1 then
  begin
    for vi := 0 to AVariants.Count - 1 do
      if Trim(AVariants[vi]) <> '' then Cell(Trim(AVariants[vi]), False, tysNormal);
  end
  else
  begin
    st := cTierStates[ATier - 2];
    if not (st in AStates) then Exit;
    Cell('', True, st);
    for vi := 0 to AVariants.Count - 1 do
      if Trim(AVariants[vi]) <> '' then Cell(Trim(AVariants[vi]), True, st);
  end;
end;

{ Put back the properties in AProps from ASrc (what they were before a child tier wrote them).
  Field groups mirror TyMergeStyleSet, plus RenderStyle; Background is copied whole except the
  glass pair, which travels with tpGlass. Present is untouched: every restored property was
  already present in ASrc. }
procedure RestoreProps(var ADst: TTyStyleSet; const ASrc: TTyStyleSet; AProps: TTyPropSet);
var gb: Integer; gt: TTyColor;
begin
  if tpBackground in AProps then
  begin
    gb := ADst.Background.GlassBlur; gt := ADst.Background.GlassTint;
    ADst.Background := ASrc.Background;
    ADst.Background.GlassBlur := gb; ADst.Background.GlassTint := gt;
  end;
  if tpGlass in AProps then
  begin
    ADst.Background.GlassBlur := ASrc.Background.GlassBlur;
    ADst.Background.GlassTint := ASrc.Background.GlassTint;
  end;
  if tpTextColor    in AProps then ADst.TextColor    := ASrc.TextColor;
  if tpBorderColor  in AProps then ADst.BorderColor  := ASrc.BorderColor;
  if tpBorderWidth  in AProps then ADst.BorderWidth  := ASrc.BorderWidth;
  if tpBorderStyle  in AProps then ADst.BorderStyle  := ASrc.BorderStyle;
  if tpRenderStyle  in AProps then ADst.RenderStyle  := ASrc.RenderStyle;
  if tpBorderRadius in AProps then
  begin
    ADst.BorderRadius := ASrc.BorderRadius;
    ADst.Radius := ASrc.Radius;
  end;
  if tpPadding      in AProps then ADst.Padding      := ASrc.Padding;
  if tpFontName     in AProps then ADst.FontName     := ASrc.FontName;
  if tpFontSize     in AProps then ADst.FontSize     := ASrc.FontSize;
  if tpFontWeight   in AProps then ADst.FontWeight   := ASrc.FontWeight;
  if tpOpacity      in AProps then ADst.Opacity      := ASrc.Opacity;
  if tpShadow in AProps then
  begin
    ADst.ShadowColor := ASrc.ShadowColor;
    ADst.ShadowBlur := ASrc.ShadowBlur;
    ADst.ShadowOffset := ASrc.ShadowOffset;
  end;
  if tpOutline in AProps then
  begin
    ADst.OutlineColor := ASrc.OutlineColor;
    ADst.OutlineWidth := ASrc.OutlineWidth;
    ADst.OutlineOffset := ASrc.OutlineOffset;
  end;
  if tpBgUnderTitle in AProps then ADst.BackgroundUnderTitlebar := ASrc.BackgroundUnderTitlebar;
  if tpWindowShadow in AProps then ADst.WindowShadow := ASrc.WindowShadow;
  if tpWindowFrame in AProps then ADst.WindowFrame := ASrc.WindowFrame;
end;

procedure TTyStyleModel.LayerChainChildren(const AChain: TStringArray; const AStyleClass: string;
  AStates: TTyStateSet; var AResult: TTyStyleSet);
{ AResult holds the chain root, resolved the ordinary way. Lay every key below it on top, one
  tier at a time (see the block comment above). }
var
  variants: TStringList;
  lastTier: array[0..Ord(High(TTyProp))] of Integer;   // tier of each property's last writer
  p: TTyProp;
  ci, t: Integer;
  root: string;
  useBase: Boolean;
  wrote, keep, none: TTyPropSet;
  before: TTyStyleSet;
begin
  variants := TStringList.Create;
  try
    variants.Delimiter := ' ';
    variants.StrictDelimiter := False;
    variants.DelimitedText := Trim(AStyleClass);
    for ci := 0 to High(lastTier) do lastTier[ci] := -1;
    none := [];
    { Replay the root's resolution (same layers, same order) recording who wrote last. }
    root := AChain[High(AChain)];
    if FPropertyCascade or not UserHasTypeKey(root) then
      for t := 0 to cTierCount - 1 do
        ForTier(FBaseRules, root, variants, AStates, t, False, AResult, none, lastTier);
    for t := 0 to cTierCount - 1 do
      ForTier(FRules, root, variants, AStates, t, False, AResult, none, lastTier);
    { Each key below the root, root-most first; inside a key, tier by tier. }
    for ci := High(AChain) - 1 downto 0 do
    begin
      useBase := FPropertyCascade or not UserHasTypeKey(AChain[ci]);
      for t := 0 to cTierCount - 1 do
      begin
        before := AResult;
        wrote := [];
        if useBase then
          ForTier(FBaseRules, AChain[ci], variants, AStates, t, True, AResult, wrote, lastTier);
        ForTier(FRules, AChain[ci], variants, AStates, t, True, AResult, wrote, lastTier);
        if wrote = [] then Continue;
        keep := [];
        for p := Low(TTyProp) to High(TTyProp) do
          if p in wrote then
          begin
            if lastTier[Ord(p)] > t then
              Include(keep, p)                 // an ancestor wrote it at a later stage: it stays
            else
              lastTier[Ord(p)] := t;           // the child's value stands, at this stage
          end;
        if keep <> [] then
          RestoreProps(AResult, before, keep);
      end;
    end;
  finally
    variants.Free;
  end;
end;

procedure TTyStyleModel.InvalidateResolveCache;
{ a6256. Drop every memoised style. Called from the ONE place that can serve a stale
  entry — a FVersion mismatch seen at lookup time — so no mutator has to remember to
  call it; forgetting one is exactly how a cache turns into a wrong-colour bug. }
var i: Integer;
begin
  if FResolveCache = nil then Exit;
  for i := 0 to FResolveCache.Count - 1 do
    FResolveCache.Objects[i].Free;
  FResolveCache.Clear;
  FMetricCache.Clear;   // metrics ride the same FVersion anchor; Objects[] are plain ints
  FTokenCache.Clear;    // #203: so do the word and colour tokens
  FTokenTexts.Clear;
  FColorTokenCache.Clear;
  FRawVarCache.Clear;   // #204: and the raw reads
end;

function TTyStyleModel.CacheCurrent: Boolean; inline;
begin
  Result := FCacheVerValid and (FCacheVer = FVersion)
    and (FCacheChainStamp = GTypeKeyChainStamp);
end;

procedure TTyStyleModel.ReanchorCache;
{ Everything memoised was resolved against an older theme or an older chain registry: drop it
  all and record what the next fills are resolved against. Metrics do not depend on the
  chain; dropping them on a (rare, initialization-time) registration is harmless. }
begin
  InvalidateResolveCache;
  FCacheVer := FVersion;
  FCacheChainStamp := GTypeKeyChainStamp;
  FCacheVerValid := True;
end;

function TTyStyleModel.ResolveCacheKey(const ATypeKey, AStyleClass: string;
  AStates: TTyStateSet): string;
{ The full identity of a resolve request. States are a set of at most 8 members, so a
  byte carries them exactly; '|' cannot occur in a typeKey or a class token. }
var b: Byte; st: TTyState;
begin
  b := 0;
  for st := Low(TTyState) to High(TTyState) do
    if st in AStates then b := b or (1 shl Ord(st));
  Result := ATypeKey + '|' + AStyleClass + '|' + IntToStr(b);
end;

procedure TTyStyleModel.SetPropertyCascade(AValue: Boolean);
{ a6256. Flipping the cascade changes what ResolveStyle returns for every typeKey the
  user theme defines, so it must bump the memo's anchor exactly like a theme load does. }
begin
  if FPropertyCascade = AValue then Exit;
  FPropertyCascade := AValue;
  Inc(FVersion);
end;

function TTyStyleModel.ResolveStyle(const ATypeKey, AStyleClass: string;
  AStates: TTyStateSet): TTyStyleSet;
var
  savedBaseDir: string;
  key: string;
  idx: Integer;
  box: TTyResolvedStyle;
  chain: TStringArray;
  root: string;
begin
  { a6256 / DPI-storm fix. Serve from the memo when the theme has not changed since it
    was filled. See the FResolveCache declaration for the measured cost this removes.
    #14: nor the type key chain registry (CacheCurrent). }
  if CacheCurrent then
  begin
    key := ResolveCacheKey(ATypeKey, AStyleClass, AStates);
    idx := FResolveCache.IndexOf(key);
    if idx >= 0 then
      Exit(TTyResolvedStyle(FResolveCache.Objects[idx]).Value);
  end
  else
  begin
    { Version moved (or first call): everything memoised was resolved against the OLD
      theme. Drop it all and re-anchor. }
    ReanchorCache;
    key := ResolveCacheKey(ATypeKey, AStyleClass, AStates);
  end;

  Result := EmptyStyleSet;
  { merge-then-resolve evaluates raw decls HERE, so a background-image url() is resolved
    now — long after LoadFromFile cleared the GThemeBaseDir global. Restore the loaded
    theme's dir for the duration of the resolve so ResolveAssetPath finds the asset. }
  savedBaseDir := GThemeBaseDir;
  GThemeBaseDir := FThemeBaseDir;
  try
    { A7. With PropertyCascade OFF (default) the built-in default layer applies only
      when the user theme defines NO rule for this typeKey — all-or-nothing: a fully-
      themed control gets no base bleed; the golden baseline. With PropertyCascade ON
      the base layer ALWAYS applies first, then the user layer overwrites per-property
      (omitted user props inherit the base; omission = inheritance, D4). Both layers' raw declarations
      evaluate against the MERGED vars, so overriding a seed reaches base rules (D2).

      #14. The ROOT of the type key chain -- the key itself when nothing is registered --
      gets exactly that treatment, so an unregistered key is unchanged byte for byte. The
      keys below the root are then interleaved by stage (LayerChainChildren). }
    chain := TyTypeKeyChain(ATypeKey);
    root := chain[High(chain)];
    if FPropertyCascade or not UserHasTypeKey(root) then
      ResolveLayer(FBaseRules, root, AStyleClass, AStates, Result);
    ResolveLayer(FRules, root, AStyleClass, AStates, Result);
    if Length(chain) > 1 then
      LayerChainChildren(chain, AStyleClass, AStates, Result);
  finally
    GThemeBaseDir := savedBaseDir;
  end;

  { Memoise. Only reached on a miss, and only with FCacheVer already equal to FVersion
    (the else-branch above re-anchors before computing), so what goes in matches what
    the key promises. }
  box := TTyResolvedStyle.Create;
  box.Value := Result;
  FResolveCache.AddObject(key, box);
end;

procedure TTyStyleModel.GetVariantsForType(const ATypeKey: string; AList: TStrings);

  procedure ScanLayer(ARules: TFPList; const AKey: string);
  var i: Integer; e: TTyStyleRuleEntry;
  begin
    for i := 0 to ARules.Count - 1 do
    begin
      e := TTyStyleRuleEntry(ARules[i]);
      if SameText(e.TypeName, AKey) and (e.Variant <> '')
         and (AList.IndexOf(e.Variant) < 0) then
        AList.Add(e.Variant);
    end;
  end;

var
  chain: TStringArray;
  ci: Integer;
begin
  if AList = nil then Exit;
  { #14: a parent's variants reach the child through the chain (ResolveStyle applies them),
    so they belong in the child's list too -- root first, like the resolve. }
  chain := TyTypeKeyChain(ATypeKey);
  for ci := High(chain) downto 0 do
  begin
    ScanLayer(FBaseRules, chain[ci]);   // built-in defaults (always present)
    ScanLayer(FRules, chain[ci]);       // user theme layer
  end;
end;

function TTyStyleModel.ResolveOverride(const ASource: string): TTyStyleSet;
{ §3.1 layer 2. Parse the bare override block, then apply each declaration against the
  MERGED var set (so var(--...) resolves through the active theme — the §3.8 token rule).
  Each declaration is guarded individually so one bad value (undefined var, malformed
  expression) is skipped, not fatal: an override must never crash painting (unlike a
  theme LOAD, which fails fast). A parse failure leaves the result empty (no overlay). }
var
  decls: TTyCssDeclarationArray;
  i: Integer;
  savedBaseDir: string;
  local: TStringList;
  vars: TStrings;
begin
  Result := EmptyStyleSet;
  if not TyParseOverride(ASource, decls) then
    Exit;   // malformed fragment -> empty override (no Present flags -> overlays nothing)
  { #98/#99: the block's own '--' declarations are variables for the rest of it, as custom
    properties on an element are in CSS -- and they are not style properties themselves. }
  local := OverrideVarsOver(decls);
  if local <> nil then vars := local else vars := FMergedVars;
  savedBaseDir := GThemeBaseDir;   // an override may set a background-image; resolve its url() vs the theme dir too
  GThemeBaseDir := FThemeBaseDir;
  try
    for i := 0 to High(decls) do
    begin
      if Copy(Trim(decls[i].Prop), 1, 2) = '--' then Continue;
      try
        TyApplyDeclaration(Result, decls[i].Prop, decls[i].RawValue, vars);
      except
        on E: Exception do
          ; // skip a bad declaration; keep the other (good) override props
      end;
    end;
  finally
    GThemeBaseDir := savedBaseDir;
    local.Free;
  end;
end;

{ #101. A value that is nothing but a reference -- var(--x) or a bare --x -- is the value it
  names in AVars, followed as far as it goes; '' when one names nothing or the chain runs in a
  circle. Any other value comes back as written, trimmed: 'var(--x) 2px' is a list, not a
  reference. }
function TyFollowVarRef(const AValue: string; AVars: TStrings): string;
var
  step: Integer;
  key: string;
begin
  Result := Trim(AValue);
  for step := 0 to 16 do
  begin
    if (Length(Result) > 5) and SameText(Copy(Result, 1, 4), 'var(')
       and (Result[Length(Result)] = ')') then
      key := Trim(Copy(Result, 5, Length(Result) - 5))
    else if Copy(Result, 1, 2) = '--' then
      key := Result
    else
      Exit;
    if (Pos(' ', key) > 0) or (Pos('(', key) > 0) or (Pos(')', key) > 0) then
      Exit;   // not one reference but an expression or a list
    if step = 16 then Exit('');
    key := TyNormVarName(key);
    if (AVars = nil) or (AVars.IndexOfName(key) < 0) then Exit('');
    Result := Trim(AVars.Values[key]);
  end;
end;

{ #98/#99/#101. Whether an override block declares the custom property AWant (a name
  without its '--'). Only a token the block declares is the block's answer. }
function TyDeclaresVar(const ADecls: TTyCssDeclarationArray; const AWant: string): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(ADecls) do
    if (Copy(Trim(ADecls[i].Prop), 1, 2) = '--')
       and SameText(TyNormVarName(ADecls[i].Prop), AWant) then
      Exit(True);
  Result := False;
end;

function TTyStyleModel.ResolveOverrideToken(const ASource, AName: string;
  out AFound: Boolean): string;
var
  decls: TTyCssDeclarationArray;
  vars: TStringList;
  want: string;
begin
  Result := '';
  AFound := False;
  if Trim(ASource) = '' then Exit;
  Inc(FOverrideParses);
  if not TyParseOverride(ASource, decls) then Exit;
  want := TyNormVarName(AName);
  if not TyDeclaresVar(decls, want) then Exit;
  vars := OverrideVarsOver(decls);
  try
    Result := TyFollowVarRef(vars.Values[want], vars);
    AFound := Result <> '';
  finally
    vars.Free;
  end;
end;

function TTyStyleModel.ResolveOverrideColor(const ASource, AName: string; ADefault: TTyColor;
  out AFound: Boolean): TTyColor;
var
  decls: TTyCssDeclarationArray;
  vars: TStringList;
  want, v: string;
begin
  Result := ADefault;
  AFound := False;
  if Trim(ASource) = '' then Exit;
  Inc(FOverrideParses);
  if not TyParseOverride(ASource, decls) then Exit;
  want := TyNormVarName(AName);
  if not TyDeclaresVar(decls, want) then Exit;
  vars := OverrideVarsOver(decls);
  try
    v := Trim(vars.Values[want]);
    if v = '' then Exit;
    try
      Result := TyEvalColor(v, vars);
      AFound := True;
    except
      Result := ADefault;   // not a colour: the theme answers instead
    end;
  finally
    vars.Free;
  end;
end;

function TTyStyleModel.ResolveToken(const AName: string): string;
{ #203: memoised on the FVersion anchor, as ResolveMetric is -- see FTokenCache. }
var
  key: string;
  idx: Integer;
begin
  key := TyNormVarName(AName);
  if FCacheVerValid and (FCacheVer = FVersion) then
  begin
    idx := FTokenCache.IndexOf(key);
    if idx >= 0 then
      Exit(FTokenTexts[PtrInt(FTokenCache.Objects[idx])]);
  end
  else
  begin
    InvalidateResolveCache;
    FCacheVer := FVersion;
    FCacheVerValid := True;
  end;

  Inc(FTokenLookups);
  Result := TyFollowVarRef(FMergedVars.Values[key], FMergedVars);
  FTokenCache.AddObject(key, TObject(PtrInt(FTokenTexts.Add(Result))));
end;

function TTyStyleModel.OverrideParsesForTest: Integer;
begin
  Result := FOverrideParses;
end;

function TTyStyleModel.TokenLookupsForTest: Integer;
begin
  Result := FTokenLookups;
end;

function TTyStyleModel.ResolveColorToken(const AName: string; ADefault: TTyColor): TTyColor;
{ #203: memoised on the FVersion anchor, as ResolveMetric is -- see FTokenCache. }
var
  v, key: string;
  idx: Integer;
begin
  key := TyNormVarName(AName) + '|' + IntToStr(ADefault);
  if FCacheVerValid and (FCacheVer = FVersion) then
  begin
    idx := FColorTokenCache.IndexOf(key);
    if idx >= 0 then
      Exit(TTyColor(PtrUInt(FColorTokenCache.Objects[idx])));
  end
  else
  begin
    InvalidateResolveCache;
    FCacheVer := FVersion;
    FCacheVerValid := True;
  end;

  Inc(FTokenLookups);
  Result := ADefault;
  v := Trim(FMergedVars.Values[TyNormVarName(AName)]);
  if v <> '' then
    try
      Result := TyEvalColor(v, FMergedVars);
    except
      Result := ADefault;
    end;
  FColorTokenCache.AddObject(key, TObject(PtrUInt(Result)));
end;

function TTyStyleModel.OverrideVarsOver(const ADecls: TTyCssDeclarationArray): TStringList;
var
  i: Integer;
  p: string;
begin
  Result := nil;
  for i := 0 to High(ADecls) do
  begin
    p := Trim(ADecls[i].Prop);
    if Copy(p, 1, 2) <> '--' then Continue;
    if Result = nil then
    begin
      Result := TStringList.Create;
      Result.Assign(FMergedVars);
    end;
    Result.Values[TyNormVarName(p)] := Trim(ADecls[i].RawValue);
  end;
end;

function TTyStyleModel.ResolveOverrideMetric(const ASource, AName: string; ADefault: Integer;
  out AFound: Boolean): Integer;
var
  decls: TTyCssDeclarationArray;
  vars: TStringList;
  want, v: string;
begin
  Result := ADefault;
  AFound := False;
  if Trim(ASource) = '' then Exit;
  Inc(FOverrideParses);
  if not TyParseOverride(ASource, decls) then Exit;
  { only a token the BLOCK declares is the block's answer; a theme-only name is the theme's }
  want := TyNormVarName(AName);
  if not TyDeclaresVar(decls, want) then Exit;
  vars := OverrideVarsOver(decls);
  try
    v := Trim(vars.Values[want]);
    if v = '' then Exit;
    try
      Result := TyEvalLength(v, vars);
      AFound := True;
    except
      Result := ADefault;   // a value that does not evaluate: the theme answers instead
    end;
  finally
    vars.Free;
  end;
end;

{ ── default dynamic-token hooks (live OS detection) ──────────────────────────── }

function DefaultSystemAccentHook: string;
{ The detected OS accent as a '#RRGGBB' literal (alpha implied FF, which TyParseColor
  applies). Detection never raises; on failure TyDetectSystemAccent leaves a sensible
  fallback in c, so this always returns a parseable hex. }
var c: TTyColor;
begin
  TyDetectSystemAccent(c);   // True/False both leave a usable colour in c
  Result := Format('#%.2x%.2x%.2x', [TyRedOf(c), TyGreenOf(c), TyBlueOf(c)]);
end;

function DefaultSystemModeHook: string;
{ The detected OS scheme as 'light'/'dark', or '' when unknown (no override). }
begin
  Result := TySchemeToMode(TyDetectSystemScheme);
end;

initialization
  TySystemAccentHook := @DefaultSystemAccentHook;
  TySystemModeHook := @DefaultSystemModeHook;
  TyAddAddOnCssListener(@ReseedLiveModels);

finalization
  TyRemoveAddOnCssListener(@ReseedLiveModels);
  FreeAndNil(GLiveModels);
  FreeAndNil(GTypeKeyParents);

end.
