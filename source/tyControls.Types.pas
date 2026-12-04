unit tyControls.Types;

{$mode objfpc}{$H+}

interface

{ #227: this unit and the rest of the theme engine take nothing from the LCL, so that a host
  which is not the LCL can use them (tests/test.engine.nolcl.pas holds the list of units and
  keeps it so). System.UITypes is FPC's own; it is named first so that it shadows nothing. }
uses
  System.UITypes, Classes, SysUtils, Types;

type
  TTyColor = type Cardinal;            // $AARRGGBB

  TTyRectArray = array of TRect;

  // Input-method (IME) callbacks shared by the Qt/GTK2 widgetset helpers (tyControls.QtWS/.Gtk2WS)
  // and the controls that opt in (Edit/Memo). Kept here in the common types unit so neither
  // widgetset helper has to depend on the other.
  TTyImeCommitEvent = procedure(const ACommitUtf8: string) of object;   // full committed UTF-8 text
  TTyImeCaretQuery = function: TRect of object;                         // caret rect, client device px

  { How a Wayland popup snaps to its anchor rect: drop directly BELOW it (dropdowns, bar cells,
    context menus) or fly out to one SIDE of it (a submenu cascade -- LTR opens right, mirrored
    opens left). In the shared types unit so the neutral PlatformWS facade + the GTK3 helper can
    both name it without either depending on the other. Only GTK3 acts on it. }
  TTyPopupAnchorMode = (pamBelow, pamRightOf, pamLeftOf);

  { What the platform's own window frame does for a TTyForm (macOS frame spec 2026-10-14). The
    chrome engine and the title bar ask tyControls.PlatformWS.TyFrameTraits rather than testing
    for a widgetset. }
  TTyFrameTrait = (
    { The system window move is a loop that runs until the button comes up (Win32's caption
      move, Cocoa's performWindowDrag). It is started past a drag threshold, never on the press,
      and it carries a window the system maximized along by itself. }
    ftrModalMove,
    { The system resizes the window from its edges, so the engine's own edge resize stays off. }
    ftrNativeResize,
    { Maximize is the system's zoom (Cocoa), not the engine's work-area fill. }
    ftrNativeZoom,
    { The system draws its own caption buttons (the macOS traffic lights); a title bar leaves
      them a slot instead of showing its own. }
    ftrSystemButtons);
  TTyFrameTraits = set of TTyFrameTrait;

  { The frame TTyForm asks the platform for (tyControls.PlatformWS.TyApplyWindowFrame). }
  TTyWindowFrame = record
    Resizable: Boolean;      // the edges resize the window
    CanClose: Boolean;       // each system button's ENABLED state: one the window does not
    CanMinimize: Boolean;    // offer is greyed, not hidden, as macOS shows it
    CanMaximize: Boolean;
    SystemButtons: Boolean;  // whether the system's caption buttons show at all
    { The window is in the system's full screen, where the system slides its own title bar in
      over the content: that bar gets its own look back (opaque, titled). }
    FullScreen: Boolean;
    { The smallest the user may drag the window to, px; 0 = no minimum. }
    MinSize: TSize;
  end;

  { The system's caption buttons taken as one group, device px. }
  TTySystemButtonGroup = record
    Size: TSize;      // the three buttons with the system's own spacing between them; 0 x 0 = none
    Inset: Integer;   // how far the system's own title bar keeps the group from the window edge
  end;

  { What a double-click on the title bar does, where the platform has a setting for it. }
  TTyTitleDoubleClick = (tdcMaximize, tdcMinimize, tdcNone);

  { #304. The resize edges of a borderless GTK / Qt form (tyControls.PlatformWS.
    TySetResizeEdges): the window's outer zone, the window edges a point in it resizes -- one for
    a side, two for a corner, none off the zone or while the window does not resize -- and what
    the pointer did there. }
  TTyWindowEdge = (tweLeft, tweTop, tweRight, tweBottom);
  TTyWindowEdges = set of TTyWindowEdge;
  TTyEdgeMouse = (
    emHover,     // the pointer is in the zone (no button), or a press asks which edges are there
    emPress,     // the left button went down in the zone and the form resizes the window itself
    emDrag,      // the pointer moved with that button still down
    emRelease);  // the button came up
  { The form's answer. AWindowPt is in window px (0, 0 = the window's top-left), AScreenPt the
    same point on the screen, AWindowSize the whole window's -- which on LCL-GTK2 is not the
    form's Width x Height (see tyControls.Gtk2WS). }
  TTyEdgeMouseEvent = function(AKind: TTyEdgeMouse; const AWindowPt, AScreenPt: TPoint;
    const AWindowSize: TSize): TTyWindowEdges of object;
  { Where a widgetset keeps a borderless form's resize zone (TySetResizeEdges). }
  TTyEdgeZoneMode = (
    { Nowhere: the form keeps the zone itself, by insetting the rectangle its children are
      aligned in (TTyForm.AdjustClientRect). }
    ezmNone,
    { A ring in the window around the client, as a native frame: the client is inset by the
      zone and every child moves with it (GTK2). }
    ezmOutsideClient,
    { The window's outer zone, over whatever lies there: the client is the whole window and the
      pointer in the zone is taken before the children see it (GTK3, Qt). }
    ezmOverClient);

  // tysSelected is APPENDED last so existing ordinals (and the golden baseline)
  // are unchanged; the cascade application order is set by cStateOrder in StyleModel,
  // not by this enum order. Driven by TTyButton.Down; matched by the ':selected'
  // (alias ':checked') pseudo-class.
  TTyState = (tysNormal, tysHover, tysActive, tysFocused, tysDisabled, tysSelected);
  TTyStateSet = set of TTyState;

  TTyFillKind = (tfkNone, tfkSolid, tfkLinearGradient, tfkNineSlice, tfkImage);

  // How a plain background image (tfkImage) maps into the target rect.
  TTyImageMode = (timCover, timStretch, timCenter);

  TTyBorderStyle = (tbsSolid, tbsNone, tbsOutset, tbsInset);   // v3/B2: outset/inset = two-tone 3D bevel

  // v3/D: a control's render-style FAMILY. A one-word preset that bundles a look so a skin
  // need not spell out the individual border/radius tokens on every control.
  TTyRenderStyle = (trsFlat, trsBevel3D, trsInset3D);

  TTyCorners = record
    TL, TR, BR, BL: Integer;   // per-corner radii, logical px
  end;

  // v3/B1: one colour stop of a (multi-stop) linear gradient.
  TTyGradStop = record
    Color: TTyColor;
    Pos: Single;   // 0..1 along the gradient axis
  end;

  TTyFill = record
    Kind: TTyFillKind;
    Color: TTyColor;
    GradFrom, GradTo: TTyColor;    // 2-stop fast path (kept byte-identical; = stops[0]/[last])
    GradStops: array of TTyGradStop;  // v3/B1: >=2 stops; the painter uses a multi-stop scanner only when >2
    GradAngleDeg: Single;
    ImagePath: string;
    SliceInsets: TRect;
    SliceRepeat: Boolean;      // v3/B3: nine-slice edges/center TILE instead of stretch
    ImageMode: TTyImageMode;   // tfkImage only
    Blur: Integer;             // tfkImage Gaussian blur radius, logical px (0 = none)
    GlassBlur: Integer;        // frosted-glass: blur radius of the backdrop seen through
                               // this control, logical px (0 = opaque, no glass)
    GlassTint: TTyColor;       // translucent tint composited over the blurred slice
  end;

  TTyProp = (tpBackground, tpTextColor, tpBorderColor, tpBorderWidth, tpBorderRadius,
             tpPadding, tpFontName, tpFontSize, tpFontWeight, tpOpacity, tpShadow,
             tpBorderStyle, tpOutline, tpGlass, tpBgUnderTitle, tpWindowShadow, tpRenderStyle,
             tpWindowFrame);
  TTyPropSet = set of TTyProp;

  { TyForm's window-frame token (#313). wfmAuto: the library picks the frame per Windows version
    (none at all on 10 and older, the top-only model on 11). wfmSystem: the system keeps its frame
    on the left, right and bottom edges, on every version, as before #313. Only Windows reads it. }
  TTyWindowFrameMode = (wfmAuto, wfmSystem);

  { What a resizable, non-maximised TTyForm's window is made of on Windows (#313); chosen by
    TyNcFrameFor (tyControls.WindowEffects), carried out by tyControls.Win32WS. }
  TTyNcFrameModel = (
    nfmSystemFrame,  // the system frames all four edges (Vista / 7 with window-frame: system)
    nfmTopOnly,      // the system frames left, right and bottom; the top is the client's
    nfmFullClient,   // the client is the whole window; WS_CAPTION kept for shadow and snap
    nfmNoFrame);     // the client is the whole window; no WS_CAPTION (XP, no shadow, no DWM)

  TTyStyleSet = record
    Present: TTyPropSet;
    Background: TTyFill;
    BackgroundUnderTitlebar: Boolean;   // TyForm only: image extends under the title bar
    WindowShadow: Boolean;              // TyForm only: toggle the OS-native window drop shadow
    WindowFrame: TTyWindowFrameMode;    // TyForm only: window-frame (auto / system), Windows only
    TextColor: TTyColor;
    BorderColor: TTyColor;
    BorderWidth: Integer;
    BorderStyle: TTyBorderStyle;
    RenderStyle: TTyRenderStyle;   // v3/D: family preset (flat/bevel3d/inset3d)
    BorderRadius: Integer;
    Radius: TTyCorners;          // per-corner radii; falls back to BorderRadius when all 0.
                                 // Carried under tpBorderRadius (not a separate Present flag).
    Padding: TRect;
    FontName: string;
    FontSize: Integer;
    FontWeight: Integer;
    Opacity: Single;
    ShadowColor: TTyColor;
    ShadowBlur: Integer;
    ShadowOffset: TPoint;
    OutlineColor: TTyColor;
    OutlineWidth: Integer;
    OutlineOffset: Integer;
  end;

const
  tyTransparent = TTyColor($00000000);

  { The GlyphColor that names no colour: "the ink of whoever draws me". A fully transparent
    value can never be a visible glyph colour, so it doubles as the "not set" marker (the
    alpha 0 = unset idiom). TTyCharImage resolves it to its own text colour; a
    TTyVirtualImageList's icon-font glyphs take the ink of the row that draws them, and
    opaque black where nothing supplies one. Also the "no ink" value of the image-draw
    helpers' AInk. }
  TyGlyphColorDefault = tyTransparent;

  // Library identity — surfaced by every component's read-only `Version` property and
  // the design-time About dialog. Bump TyVersion on each release. The stable line is
  // 3-part (major.minor.patch); a pre-release appends a `-Beta`/`-RC` suffix, which is
  // DISPLAY ONLY — the .lpk <Version> stays numeric (3.0.0). 2.99.x was the 3.0 alpha
  // line (kept above every 2.2.x, below 3.0.0); 3.0.0 is now the first official release,
  // shipping first as 3.0.0-Beta; main is the 4.0 feature line, numbered 3.99 until 4.0 ships (3.0 fixes live on branch 3.0-fixes).
  TyVersion     = '3.99.0';
  TyHomepageUrl = 'https://github.com/ACTom/TyControls';

  // The same version as numbers code can compare (#206), built the way LCL builds
  // lcl_fullversion: 3.0.5 is 3000500. A project tells versions apart with
  //   {$IF DECLARED(TyFullVersion)} {$IF TyFullVersion >= 3000500} ... {$ENDIF} {$ENDIF}
  // (DECLARED: releases before 3.0.5 have no such constant). They carry no pre-release
  // label; bump them with TyVersion -- tests/test.version checks the three agree.
  TyVersionMajor   = 3;
  TyVersionMinor   = 99;
  TyVersionRelease = 0;
  TyVersionPatch   = 0;
  TyFullVersion    = ((TyVersionMajor * 100 + TyVersionMinor) * 100 + TyVersionRelease) * 100
    + TyVersionPatch;

  // Shared logical-px spacing/size constants (96-PPI baseline). Promoted from
  // duplicated hard-coded literals so they cannot silently drift; each call site
  // still scales them via MulDiv(..., APPI, 96) / TTyPainter.Scale().
  TyFieldButtonWidth = 18;   // SpinEdit up/down button width; a drop field's zone adds
                             // TyFieldDropPad on each side of it
  TyFieldDropPad     = 5;    // the extra room a drop field's V gets on EACH side of the 18px
                             // button column (--field-drop-pad): the V then sits 10px from the
                             // border where Windows 11 leaves 16, GNOME 13 and macOS 6.5-12;
                             // in the bare 18 it sat 5px from it. Spin buttons keep the 18
  TyDropChevronSize  = 7;    // the LONG side of a disclosure chevron's centre line -- a drop
                             // field's V and a tree's > alike (--glyph-chevron-size). 7 puts
                             // the ink at ~0.9x the cap height of the 9pt body text, where
                             // Windows 11, macOS and GNOME all sit (0.6-0.93x); the old 9 was
                             // 1.22x, and the tree's slot-filling > was 1.33x
  TyNavArrowSize     = 12;   // the length of a navigation arrow -- the open dialog's Back,
                             // Forward and Up (--glyph-arrow-size, #264). Windows draws
                             // these 12 px long; GNOME's and KDE's chevrons for the same
                             // commands are 12 and 14 px tall. The arrow this replaced
                             // filled its button: 17 px in a button of 30, 24 in one of 45
  TyChevronAlpha     = 200;  // a chevron's ink over its text colour's own alpha, 0..255
                             // (--glyph-chevron-alpha). Windows 11 draws drop and submenu
                             // marks in its secondary text colour (62%), GNOME dims trees and
                             // expanders to 70%, macOS greys its outline marks -- but they
                             // blend in sRGB and BGRA blends in linear light, which pales a
                             // partial alpha: black at 180 here peaks at 126, at 200 at 106,
                             // where the Windows 11 chevron's darkest pixel is (about 111)
  TyTrackThumbLength = 12;   // TrackBar thumb, along the track -- --track-thumb-length (#237)
  TyTrackThickness   = 4;    // TrackBar GROOVE thickness -- the recessed band the thumb rides,
                             // not the control height (the bar used to fill its whole client
                             // rect, which is why it read as a slab and swallowed its ticks)
  TyScrollbarSize    = 12;   // embedded vertical scrollbar width (Memo, ListBox)
  TyCheckBoxBox      = 16;   // CheckBox/RadioButton box (indicator) size
  TyCheckBoxGap      = 6;    // gap between the box and the caption
  TyTabPad           = 12;   // TabControl header horizontal padding (each side)
  TyTabMinWidth      = 48;   // TabControl header minimum width
  TyTabCloseSize     = 14;   // TabControl close-glyph slot size
  TyTabGap           = 6;    // TabControl gap between caption/close slot
  TyTabMargin        = 6;    // TabControl close-glyph right margin
  TyTabArrowBand     = 16;   // TabControl overflow scroll-arrow width
  TyTitleBarPad      = 8;    // TitleBar caption + content-zone left margin
  TyTitleBarClassicHeight = 32;   // TitleBar height under classic density (modern: --titlebar-height)
  TyTitleButtonWidth = 46;   // TitleBar caption-button (min/max/close) width

  // Badge metrics, shared by TTyButton's built-in badge and the standalone TTyBadge so
  // the two cannot drift apart. They live HERE, below both, because tyControls.Badge
  // uses tyControls.Button (for TTyBadgePosition) and so cannot lend it a constant back.
  // Each is only the FALLBACK for the theme metric token named beside it: resolve via
  // ActiveController.Metric(TyBadgeInsetVar, TyBadgeInset), then scale.
  TyBadgeInset   = 2;   // inset from the host rect's corner
  TyBadgeMinSize = 8;   // degenerate-measure floor: stay visible
  TyBadgeDotSize = 8;   // TTyBadge dot diameter (no counterpart in TTyButton)

  // The metric tokens those fallbacks back. Named constants rather than literals so a
  // typo cannot silently strand one call site on the default.
  TyBadgeInsetVar   = '--badge-inset';
  TyBadgeMinSizeVar = '--badge-min-size';
  TyBadgeDotSizeVar = '--badge-dot-size';

  // The line box a MULTI-LINE caption is laid out on, logical px. There is deliberately no
  // fallback constant beside it: the default is the FONT's own line box, which only the
  // measuring canvas knows, so the resolver returns 0 for "unset" and each consumer asks the
  // font. Any extra leading over the font's own is a visual value and therefore the theme's
  // to give -- hard-coding one here would be exactly the kind of value a skin cannot reach.
  // Resolve it with TyLineHeight(ActiveController) (tyControls.Controller).
  TyLineHeightVar   = '--line-height';

function TyRGB(R, G, B: Byte): TTyColor;
function TyRGBA(R, G, B, A: Byte): TTyColor;

const
  { A STYLE'S FontWeight CARRIES THE FONT'S STYLE (#92). Every text call in the library passes
    a style's FontWeight on as it is -- a hundred and fifty of them -- and a control's own
    Font can be italic, underlined or struck out, which a CSS weight cannot say. So those three
    ride above the weight's range (1..1000) and only the two font set-ups in tyControls.Painter
    read them. Anything that wants the weight as a number takes TyFontWeightOf first; a bare
    `FontWeight >= 600` would call an italic regular font bold (test.controlfont guards it).
    TyFontStylesOf and TyFontWeightWithStyle, which turn the flags into an LCL font's style and
    back, are in tyControls.Painter: TFontStyles is the LCL's (#227). }
  TyFontItalic     = $10000;
  TyFontUnderline  = $20000;
  TyFontStrikeOut  = $40000;
  TyFontWeightMask = $FFFF;

{ The CSS weight of a style's FontWeight, without the style flags. }
function TyFontWeightOf(AWeight: Integer): Integer;
function TyAlphaOf(c: TTyColor): Byte;
function TyRedOf(c: TTyColor): Byte;
function TyGreenOf(c: TTyColor): Byte;
function TyBlueOf(c: TTyColor): Byte;
{ c as an LCL colour: $00BBGGRR, the alpha dropped. The result is System.UITypes.TColor, which
  is the type the LCL's TColor is (or, before FPC 3.2.3, the same range of integer). }
function TyColorToLCL(c: TTyColor): System.UITypes.TColor;
function TyCorners(ATL, ATR, ABR, ABL: Integer): TTyCorners;
function TyUniformCorners(R: Integer): TTyCorners;
function TyEffectiveCorners(const AStyle: TTyStyleSet): TTyCorners;
{ True when a linear gradient has to be drawn stop by stop: three or more stops, or two that do
  not sit at 0 and 1. The two-colour scanner (first colour to last over the whole sweep) is
  exact only for two stops at 0 and 1, and is kept for exactly those, so the two-colour
  gradients every theme ships render as they always did. Used by every place that builds a
  gradient scanner, so the painter and the parent-background samplers cannot disagree. }
function TyGradientNeedsStops(const AFill: TTyFill): Boolean;
{ Caps a (theme-token) corner radius at a sub-element's half-side so a smaller
  theme radius is honored but the geometry can never exceed a perfect circle.
  ARadius and AHalf MUST be in the SAME unit (both logical or both device). }
function TyClampRadius(ARadius, AHalf: Integer): Integer;
{ True when a resolved style asks for a visible border: it needs a declared colour and a
  non-zero width, and `border-style: none` kills it outright — but only when the theme
  actually declared that property (an ABSENT border-style means "unspecified", not "none").
  Every control that strokes a border gates on this, so `border-width: 0` and
  `border-style: none` behave identically everywhere. }
function TyBorderVisible(const AStyle: TTyStyleSet): Boolean;
function EmptyStyleSet: TTyStyleSet;
{ A number through a control's ValueFormat. An integer specifier (%d, %u, %x) gets the value
  rounded -- '%d%%' is how a percentage is usually written -- and any other the value as it
  is. A format that still cannot take a number gives FloatToStr: this runs in Paint, where an
  exception would leave the control unpainted on every repaint (#138). }
function TyFormatValue(const AFormat: string; AValue: Double): string;

var
  { IDE bridge, the OwnerFormDesignerModifiedProc pattern: the designtime package points
    this at GlobalDesignHook.RefreshPropertyValues (ideintf, unreachable from here), so a
    control whose DESIGN-TIME gesture changed a published value can make the Object
    Inspector re-read what it shows. It must, because the IDE splits the concerns:
    OwnerFormDesignerModified only marks the unit dirty (TMainIDE.DesignerModified never
    touches the OI), and the OI re-reads only on the RefreshPropertyValues hook.
    nil outside the IDE. Callers gate on csDesigning themselves. }
  TyDesignerRefreshValuesProc: procedure = nil;

{ #130: properties 3.x published that 4.0 no longer does. A class lists them from its
  DefineProperties, and a form saved by 3.x still loads: each value is read past and dropped,
  where it stopped the load with "Unknown property". Nothing is written back. }
procedure TyDefineRetiredProperties(AFiler: TFiler; const ANames: array of string);

type
  { #192: the same for a property LCL saves as sub-properties -- ChildSizing goes into a form
    file as 'ChildSizing.LeftRightSpacing = 6' and so on. DefineProperties cannot read past one
    of those: the reader looks the first name up itself, and an unknown one stops the load. A
    class that no longer publishes such a property creates one of these around its inherited
    ReadState and frees it after: while it lives, each such line of AInstance's is read past and
    dropped, and every other unknown property still goes to the reader's own handler (the IDE
    asks the user about it). }
  TTyRetiredPaths = class
  private
    FReader: TReader;
    FInstance: TPersistent;
    FNames: array of string;
    FOuter: TPropertyNotFoundEvent;
    procedure PropertyNotFound(Reader: TReader; Instance: TPersistent; var PropName: string;
      IsPath: Boolean; var Handled, Skip: Boolean);
  public
    constructor Create(AReader: TReader; AInstance: TPersistent; const ANames: array of string);
    destructor Destroy; override;
  end;

{ #153: AR reflected across a box AWidth wide whose left edge is 0 -- the one move that
  mirrors a slot already laid out for reading order. Paint and hit test reflect the same
  finished layout, so they cannot disagree. An empty rect is returned as it is. }
function TyMirrorRectX(const AR: TRect; AWidth: Integer): TRect;

type
  TTyItemCarry = array of Integer;

{ #171: which of the items before an Items edit each item after it is -- Result[new] = old, or
  -1 for one that is new. An item is first known by its caption (the first unused one the same,
  so duplicates pair off in order): an insert or a delete leaves every other item what it was.
  An item whose caption matches none is a renamed one when the old item at its place matched
  none either, and is taken for it. The radio, check and button groups carry their selection
  across an edit with this: by caption alone a rename lost it, by index alone an insert moved
  it onto the next item. }
function TyCarryItems(const AOld: array of string; ANew: TStrings): TTyItemCarry;

implementation

function TyMirrorRectX(const AR: TRect; AWidth: Integer): TRect;
begin
  Result := AR;
  if AR.Right <= AR.Left then Exit;
  Result.Left := AWidth - AR.Right;
  Result.Right := AWidth - AR.Left;
end;

type
  { What TyDefineRetiredProperties hands the reader: DefineProperty takes a method. }
  TTyRetiredPropertySink = class
    procedure Skip(AReader: TReader);
  end;

var
  GRetiredSink: TTyRetiredPropertySink;

procedure TTyRetiredPropertySink.Skip(AReader: TReader);
begin
  AReader.Driver.SkipValue;
end;

procedure TyDefineRetiredProperties(AFiler: TFiler; const ANames: array of string);
var
  i: Integer;
begin
  if not (AFiler is TReader) then Exit;   // nothing is written
  if GRetiredSink = nil then GRetiredSink := TTyRetiredPropertySink.Create;
  for i := 0 to High(ANames) do
    AFiler.DefineProperty(ANames[i], @GRetiredSink.Skip, nil, False);
end;

constructor TTyRetiredPaths.Create(AReader: TReader; AInstance: TPersistent;
  const ANames: array of string);
var
  i: Integer;
begin
  inherited Create;
  FReader := AReader;
  FInstance := AInstance;
  SetLength(FNames, Length(ANames));
  for i := 0 to High(ANames) do
    FNames[i] := ANames[i];
  FOuter := AReader.OnPropertyNotFound;
  AReader.OnPropertyNotFound := @PropertyNotFound;
end;

destructor TTyRetiredPaths.Destroy;
begin
  FReader.OnPropertyNotFound := FOuter;
  inherited Destroy;
end;

procedure TTyRetiredPaths.PropertyNotFound(Reader: TReader; Instance: TPersistent;
  var PropName: string; IsPath: Boolean; var Handled, Skip: Boolean);
var
  i: Integer;
begin
  if Instance = FInstance then
    for i := 0 to High(FNames) do
      if SameText(PropName, FNames[i]) then
      begin
        Handled := True;
        Skip := True;   // the reader skips the value
        Exit;
      end;
  if Assigned(FOuter) then
    FOuter(Reader, Instance, PropName, IsPath, Handled, Skip);
end;

function TyRGB(R, G, B: Byte): TTyColor;
begin
  Result := TTyColor((Cardinal($FF) shl 24) or (Cardinal(R) shl 16) or
                     (Cardinal(G) shl 8) or Cardinal(B));
end;

function TyFontWeightOf(AWeight: Integer): Integer;
begin
  Result := AWeight and TyFontWeightMask;
end;

function TyRGBA(R, G, B, A: Byte): TTyColor;
begin
  Result := TTyColor((Cardinal(A) shl 24) or (Cardinal(R) shl 16) or
                     (Cardinal(G) shl 8) or Cardinal(B));
end;

function TyAlphaOf(c: TTyColor): Byte;
begin
  Result := Byte((Cardinal(c) shr 24) and $FF);
end;

function TyRedOf(c: TTyColor): Byte;
begin
  Result := Byte((Cardinal(c) shr 16) and $FF);
end;

function TyGreenOf(c: TTyColor): Byte;
begin
  Result := Byte((Cardinal(c) shr 8) and $FF);
end;

function TyBlueOf(c: TTyColor): Byte;
begin
  Result := Byte(Cardinal(c) and $FF);
end;

function TyColorToLCL(c: TTyColor): System.UITypes.TColor;
begin
  // LCL TColor is $00BBGGRR (alpha-less); drop the TTyColor alpha channel.
  Result := (Integer(TyBlueOf(c)) shl 16) or (Integer(TyGreenOf(c)) shl 8) or Integer(TyRedOf(c));
end;

function TyCorners(ATL, ATR, ABR, ABL: Integer): TTyCorners;
begin
  Result.TL := ATL; Result.TR := ATR; Result.BR := ABR; Result.BL := ABL;
end;

function TyUniformCorners(R: Integer): TTyCorners;
begin
  Result.TL := R; Result.TR := R; Result.BR := R; Result.BL := R;
end;

function TyClampRadius(ARadius, AHalf: Integer): Integer;
begin
  if ARadius < AHalf then Result := ARadius else Result := AHalf;
  if Result < 0 then Result := 0;
end;

function TyGradientNeedsStops(const AFill: TTyFill): Boolean;
var
  n: Integer;
begin
  n := Length(AFill.GradStops);
  Result := (n > 2) or
    ((n = 2) and ((AFill.GradStops[0].Pos <> 0) or (AFill.GradStops[1].Pos <> 1)));
end;

function TyEffectiveCorners(const AStyle: TTyStyleSet): TTyCorners;
begin
  // Per-corner Radius wins; if it was never set (all zero) but a uniform
  // BorderRadius was (e.g. a code-built style), derive uniform corners from it.
  if (AStyle.Radius.TL = 0) and (AStyle.Radius.TR = 0) and
     (AStyle.Radius.BR = 0) and (AStyle.Radius.BL = 0) and (AStyle.BorderRadius > 0) then
    Result := TyUniformCorners(AStyle.BorderRadius)
  else
    Result := AStyle.Radius;
end;

function TyBorderVisible(const AStyle: TTyStyleSet): Boolean;
begin
  Result := (tpBorderColor in AStyle.Present) and (AStyle.BorderWidth > 0)
    and not ((tpBorderStyle in AStyle.Present) and (AStyle.BorderStyle = tbsNone));
end;

function EmptyStyleSet: TTyStyleSet;
begin
  // Default() zero-initializes safely (including the managed FontName string),
  // unlike FillChar which bypasses managed-type handling. Present=[], all colors
  // and metrics 0, Background.Kind=tfkNone (first enum value); only Opacity differs.
  Result := Default(TTyStyleSet);
  Result.Opacity := 1.0;
end;

function TyFormatValue(const AFormat: string; AValue: Double): string;
var
  i, n: Integer;
  kind: Char;
begin
  { The type of the first argument specifier: '%', then index, flags, width and precision. }
  kind := #0;
  i := 1;
  n := Length(AFormat);
  while i <= n do
  begin
    if AFormat[i] = '%' then
    begin
      Inc(i);
      if (i <= n) and (AFormat[i] = '%') then
      begin
        Inc(i);
        Continue;
      end;
      while (i <= n) and (AFormat[i] in ['0'..'9', ':', '-', '.', '*']) do Inc(i);
      if i <= n then kind := UpCase(AFormat[i]);
      Break;
    end;
    Inc(i);
  end;
  try
    if kind in ['D', 'U', 'X'] then
      Result := Format(AFormat, [Int64(Round(AValue))])
    else
      Result := Format(AFormat, [AValue]);
  except
    on Exception do Result := FloatToStr(AValue);
  end;
end;


function TyCarryItems(const AOld: array of string; ANew: TStrings): TTyItemCarry;
var
  used: array of Boolean;
  i, j: Integer;
begin
  SetLength(Result, ANew.Count);
  SetLength(used, Length(AOld));
  for j := 0 to High(used) do used[j] := False;
  for i := 0 to ANew.Count - 1 do
  begin
    Result[i] := -1;
    for j := 0 to High(AOld) do
      if not used[j] and (AOld[j] = ANew[i]) then
      begin
        Result[i] := j;
        used[j] := True;
        Break;
      end;
  end;
  for i := 0 to ANew.Count - 1 do
    if (Result[i] < 0) and (i <= High(AOld)) and not used[i] then
    begin
      Result[i] := i;
      used[i] := True;
    end;
end;

finalization
  FreeAndNil(GRetiredSink);
end.
