unit tyControls.WindowEffects;
{$mode objfpc}{$H+}

{ Cross-platform window chrome effects for the borderless TTyForm: OS-level rounded
  corners + a native drop shadow. Form.pas never touches the platform for them: the Windows
  code lives here, everything else goes through tyControls.PlatformWS.

  - Windows: dwmapi.dll loaded DYNAMICALLY (GetProcAddress) so the binary still launches
    on XP/7 (no static import). Win11 -> DWM corner preference (anti-aliased) + free shadow +
    a pinned (COLOR_NONE) window-border so the 1px DWM frame stops flashing white/gray on
    activation; Vista..10 -> square + a top-1px DwmExtendFrameIntoClientArea for the popup-model
    shadow WITHOUT the WS_THICKFRAME activation-coloured 1px edge ring (Win10's equivalent of
    the Win11 COLOR_NONE fix; DWMWA_BORDER_COLOR is a no-op < Win11); XP -> square, no shadow.
    window-shadow: false -> DWMWA_NCRENDERING_POLICY=DISABLED, because on a RESIZABLE form the
    shadow is the STANDARD DWM frame shadow of a WS_THICKFRAME window and no margins call can
    remove that one — see ApplyWindows.
  - Which frame a Win32 window keeps at all (#313) is decided here too, as a pure rule
    (TyNcFrameFor) on what the running Windows can do (TyOsFrameKind / TyDwmComposition), and
    carried out by tyControls.Win32WS.
  - macOS (Cocoa): the window is a titled one with the system's own corners and shadow
    (TTyForm.ApplyWindowFrame), so only NSWindow.hasShadow and the light/dark NSAppearance
    are set, by tyControls.CocoaWS through TyApplyWindowAppearance.
  - Linux: documented no-op extension point (see TyApplyWindowEffects). }

interface
uses Classes, SysUtils, Controls, Forms, Graphics, tyControls.Types;
type
  { Logical (CSS) px radius, plus flags. RadiusPx is the css border-radius value (points/
    logical px); each platform scales as needed. Maximized -> always square. }
  TTyWindowEffect = record
    RadiusPx:  Integer;
    Shadow:    Boolean;
    Maximized: Boolean;
    // COLORREF (0x00BBGGRR) for the Win11 DWM window border (DWMWA_BORDER_COLOR). Resolved from the
    // theme: an explicit theme border (e.g. XP-Luna blue) shows that colour; otherwise the solid
    // background colour so the hairline blends into the client; $FFFFFFFE (COLOR_NONE) when neither
    // applies (image/gradient background). Theme-driven so the border is themeable, not hard-hidden.
    BorderColorRGB: Cardinal;
    { Whether the window's own background is dark, so the frame the system draws around it (on
      macOS the hairline border and the traffic lights) is drawn for a dark window too. }
    DarkAppearance: Boolean;
    { window-frame (#313): wfmSystem asks for the system's frame back; Windows only. }
    FrameMode: TTyWindowFrameMode;
  end;

const
  TyDwmColorNone = Cardinal($FFFFFFFE);   // DWMWA_COLOR_NONE sentinel (no visible border)

const
  TyDefaultWindowRadiusPx = 8;   // corners ON by default; a theme sets border-radius: 0 to turn them off

{ Resolve the effect from a TyForm style under the DEFAULT-ON policy: corners + shadow are ON
  unless the theme opts out (border-radius: 0 / window-shadow: false). Pure -> headless-testable. }
function TyResolveWindowEffect(const AStyle: TTyStyleSet; AMaximized: Boolean): TTyWindowEffect;

{ Pure mapping for the Win11 DWM_WINDOW_CORNER_PREFERENCE enum:
  1 = DONOTROUND, 2 = ROUND, 3 = ROUNDSMALL. (0 = DEFAULT lets DWM decide -> it ROUNDS
  top-level windows, which is NOT what we want for opt-out/maximize.) Exposed for testing. }
function TyRadiusToCornerPref(ARadiusPx: Integer; AMaximized: Boolean): Integer;

type
  { What the running Windows does with a resizable window's sizing frame (#313). }
  TTyOsFrameKind = (
    ofkNoDwm,         // XP / Server 2003: no DWM, the frame is legacy-painted
    ofkAeroGlass,     // Vista / 7: the thick glass frame; composition can be switched off
    ofkThinFrame,     // 8 / 8.1 / 10: a 1 px line in the system's colour, which cannot be hidden
    ofkHiddenBorder); // 11: DWMWA_BORDER_COLOR hides that line

  { The frame model for one window, and the two things that follow from it. }
  TTyNcFrame = record
    Model: TTyNcFrameModel;
    Caption: Boolean;       // WS_CAPTION instead of WS_POPUP: the shell's snap / maximise / animations
    ZoneInClient: Boolean;  // the resize zone lies inside the client: child windows let it through
  end;

{ True only on Windows versions with NO DWM AT ALL -- XP / Server 2003 (major < 6), where the
  non-client area is always legacy-painted. False on every non-Windows build. }
function TyOsLegacyNonClient: Boolean;

{ Which of the four kinds of frame handling the running Windows has. Windows 11 is told apart by
  the build RtlGetVersion reports (>= 22000), looked up at run time: GetVersion and the RTL's
  Win32BuildNumber are capped by the manifest (an exe without one reads 6.2 / 9200 even on 11),
  and ntdll is not imported statically on purpose (see tyControls.Win32WS). When the build cannot
  be read the answer is ofkThinFrame -- the side measured to work on 10, which on 11 merely loses
  the outer resize zone. ofkThinFrame off Windows. Honours TyTestOsFrame.
  Compatibility mode: its shims rewrite the version RtlGetVersion reads, so an exe run on 11 "in
  Windows 8 / 10 mode" is told 8 / 10 and gets the full-client model. Kept that way on purpose:
  the user asked that program to be treated as on the older Windows, the model works on 11 (the
  border line is hidden by DWMWA_BORDER_COLOR anyway; the outer zone is what it loses), and it is
  the safe side of a wrong answer. A source the shims leave alone (the registry) is used only by
  the test that checks this function. }
function TyOsFrameKind: TTyOsFrameKind;

{ Whether the system draws a sizing frame people see: Vista / 7 (glass) and 8 / 8.1 (an opaque
  frame several px wide) -- True; 10 and 11 draw only a 1 px line in it and leave the rest
  invisible -- False. The top-only model counts the frame as part of the visible window where
  it is seen (tyControls.Win32WS). False off Windows. Honours TyTestOsFrame. }
function TyOsSizingFrameVisible: Boolean;

{ DwmIsCompositionEnabled -- always True on 8 and later, switchable on Vista / 7. False without
  DWM and off Windows. Honours TyTestOsFrame. }
function TyDwmComposition: Boolean;

{ The frame model of a TTyForm's window -- the whole Win32 non-client policy in one pure
  function, every input explicit so the table is pinned by tests (test.windoweffects).

  The frame was kept for what the DWM hangs on it: the shadow, the native resize loop, Aero Snap
  and maximise. Measured on Windows 10 19044 (#313): with the client grown over the whole window
  (WM_NCCALCSIZE returning 0) and WS_THICKFRAME + WS_CAPTION kept, the DWM draws the SAME shadow
  pixels, the system still runs its resize loop on the edge codes the form's WM_NCHITTEST
  answers, and snap and maximise still work -- while the 1 px border line the system draws on
  8 / 10 is gone, as is the glass frame of Vista / 7. What the window loses is the resize zone
  OUTSIDE it: its outer AZone px take that role, and child windows there let the mouse through
  (ZoneInClient). So:
    - window-shadow: false, or no DWM (XP): nfmNoFrame. The DWM NC rendering is off (or absent),
      so whatever frame is left is legacy-painted, and a WS_CAPTION window gets a classic caption
      painted over ours on every activation change: no frame, no WS_CAPTION.
    - window-frame: system: today's model -- nfmTopOnly, or nfmSystemFrame on Vista / 7 (whose
      thick frame would leave a bare top next to glass sides).
    - auto on 11: nfmTopOnly. The system hides the line itself (DWMWA_BORDER_COLOR) and the zone
      stays outside the window.
    - auto on Vista..10 with composition on: nfmFullClient.
    - auto on Vista / 7 with composition OFF: nfmNoFrame, for the reason XP has it -- legacy
      painting would draw a classic caption over ours. (8 and later cannot turn it off.)
  AResizable False (fixed or rolled up) keeps the model but takes the caption and the zone away;
  AMaximized takes the zone away (a maximised window has no edges to drag). }
function TyNcFrameFor(AOs: TTyOsFrameKind; AComposition, AShadow, AResizable, AMaximized: Boolean;
  AMode: TTyWindowFrameMode): TTyNcFrame;

{ Apply rounded corners + native shadow to AForm's window per platform/widgetset.
  Safe to call repeatedly and when AForm has no handle (no-op). Never raises. }
procedure TyApplyWindowEffects(AForm: TCustomForm; const AEffect: TTyWindowEffect);

var
  { TEST SEAM. The last effect TyApplyWindowEffects actually applied (i.e. the handle guard
    passed), plus a monotonic apply counter. Headless tests pin the whole form -> resolve ->
    apply pipe through these — e.g. that a TTyForm.StyleOverride 'window-shadow: false' really
    reaches the platform layer, at first apply AND on a live flip AND across maximize/restore —
    without reading DWM/Cocoa state back (which headless cannot). Library code must never make
    decisions from them. }
  TyLastWindowEffect: TTyWindowEffect;
  TyWindowEffectApplies: Cardinal = 0;

  { TEST SEAM (#313). While Active, TyOsFrameKind and TyDwmComposition answer Kind and
    Composition instead of asking Windows, so a real window on this machine can be put through
    every model. Library code must never write it. }
  TyTestOsFrame: record
    Active: Boolean;
    Kind: TTyOsFrameKind;
    Composition: Boolean;
    SizingFrameVisible: Boolean;   // what TyOsSizingFrameVisible answers
  end;

{ #452. VCL's colour key on AForm's window: every pixel painted exactly AColor (its RGB; a system
  colour as it is now) is not drawn and lets clicks through. AAlpha / AAlphaValue are the form's
  AlphaBlend, which the same layered window carries: LCL sets the attributes to the alpha alone,
  so this sets both. AEnabled False takes the key off again -- the alpha stays, and with no alpha
  the layered style goes, as LCL leaves a window without AlphaBlend.
  Windows only: True when it was applied. Other widgetsets have no colour key (False); a shaped
  window there is TCustomForm.SetShape. No handle: False. Never raises. }
function TyApplyWindowColorKey(AForm: TCustomForm; AEnabled: Boolean; AColor: TColor;
  AAlpha: Boolean; AAlphaValue: Byte): Boolean;

{ #486 (review). Gives AForm's window the minimize box (WS_MINIMIZEBOX) or takes it away, so
  Windows minimizes it (Win+Down, its taskbar button) exactly when the window offers minimizing.
  LCL sets the bit from the raw BorderIcons. Windows only; nothing elsewhere or without a handle. }
procedure TyApplyMinimizeBox(AForm: TCustomForm; AAllow: Boolean);

{ True when AControl's window is an OS-resizable, non-maximized window (WS_THICKFRAME on Windows;
  False on other platforms). }
function TyWindowResizable(AControl: TControl): Boolean;
{ Hand a bottom/corner drag from a child control (e.g. a status bar that covers the form's bottom
  edge) to the OS window-resize loop. AEdge is a Win32 WM_NCHITTEST edge code (HTBOTTOM=15,
  HTBOTTOMLEFT=16, HTBOTTOMRIGHT=17; 0 = none). Returns True iff it started an OS resize (Windows,
  resizable, non-maximized); a no-op returning False otherwise. }
function TyStartNativeResize(AControl: TControl; AEdge: Integer): Boolean;

implementation

uses
  {$IFDEF LCLWin32}Windows,{$ENDIF}
  tyControls.Css.Values,   // TyLuminance
  tyControls.PlatformWS;   // TyApplyWindowAppearance

function TyToColorRef(c: TTyColor): Cardinal;   // TTyColor $AARRGGBB -> COLORREF 0x00BBGGRR
begin
  Result := Cardinal(TyRedOf(c)) or (Cardinal(TyGreenOf(c)) shl 8) or (Cardinal(TyBlueOf(c)) shl 16);
end;

{ Dark by what the window is painted with: a solid colour, or a gradient's two ends, by luma; an
  image has no one colour, so it goes by the text colour the theme puts on it -- light text means
  a dark picture. Rec.601 luma, the measure on() uses to pick ink. }
function DarkStyle(const AStyle: TTyStyleSet): Boolean;
begin
  Result := False;
  if tpBackground in AStyle.Present then
    case AStyle.Background.Kind of
      tfkSolid:
        Exit(TyLuminance(AStyle.Background.Color) < 0.5);
      tfkLinearGradient:
        Exit((TyLuminance(AStyle.Background.GradFrom) + TyLuminance(AStyle.Background.GradTo)) / 2 < 0.5);
    end;
  if tpTextColor in AStyle.Present then
    Result := TyLuminance(AStyle.TextColor) > 0.5;
end;

function TyResolveWindowEffect(const AStyle: TTyStyleSet; AMaximized: Boolean): TTyWindowEffect;
begin
  if tpBorderRadius in AStyle.Present then Result.RadiusPx := AStyle.BorderRadius
  else Result.RadiusPx := TyDefaultWindowRadiusPx;            // default-on
  if tpWindowShadow in AStyle.Present then Result.Shadow := AStyle.WindowShadow
  else Result.Shadow := True;                                // default-on
  Result.Maximized := AMaximized;
  // DWM window-border colour, theme-driven (Win11 only; harmless elsewhere):
  //  - explicit theme border (border-color + width>0) -> that colour (e.g. XP-Luna blue frame);
  //  - else a SOLID themed background -> the background colour, so the 1px DWM border blends away
  //    (COLOR_NONE was observed NOT to hide it on some machines; a matching colour is more reliable);
  //  - else (image/gradient bg, no single colour) -> COLOR_NONE.
  if (tpBorderColor in AStyle.Present) and (AStyle.BorderWidth > 0) then
    Result.BorderColorRGB := TyToColorRef(AStyle.BorderColor)
  else if (tpBackground in AStyle.Present) and (AStyle.Background.Kind = tfkSolid) then
    Result.BorderColorRGB := TyToColorRef(AStyle.Background.Color)
  else
    Result.BorderColorRGB := TyDwmColorNone;
  Result.DarkAppearance := DarkStyle(AStyle);
  if tpWindowFrame in AStyle.Present then Result.FrameMode := AStyle.WindowFrame
  else Result.FrameMode := wfmAuto;
end;

function TyNcFrameFor(AOs: TTyOsFrameKind; AComposition, AShadow, AResizable, AMaximized: Boolean;
  AMode: TTyWindowFrameMode): TTyNcFrame;
begin
  if (not AShadow) or (AOs = ofkNoDwm) then
    Result.Model := nfmNoFrame
  else if AMode = wfmSystem then
  begin
    if AOs = ofkAeroGlass then Result.Model := nfmSystemFrame
    else Result.Model := nfmTopOnly;
  end
  else if AOs = ofkHiddenBorder then
    Result.Model := nfmTopOnly
  else if AComposition then
    Result.Model := nfmFullClient
  else
    Result.Model := nfmNoFrame;
  Result.Caption := AResizable and (Result.Model in [nfmTopOnly, nfmFullClient]);
  Result.ZoneInClient := AResizable and (not AMaximized)
    and (Result.Model in [nfmFullClient, nfmNoFrame]);
end;

function TyRadiusToCornerPref(ARadiusPx: Integer; AMaximized: Boolean): Integer;
begin
  if AMaximized or (ARadiusPx <= 0) then Result := 1          // DWMWCP_DONOTROUND (1, NOT 0=DEFAULT)
  else if ARadiusPx <= 5 then Result := 3                     // DWMWCP_ROUNDSMALL
  else Result := 2;                                           // DWMWCP_ROUND
end;

{$IFDEF LCLWin32}
const
  DWMWA_NCRENDERING_POLICY       = 2;           // Vista+: force DWM non-client rendering on/off per window
  DWMNCRP_USEWINDOWSTYLE         = 0;           //   default: the window STYLE decides (frame windows render NC)
  DWMNCRP_DISABLED               = 1;           //   no DWM NC rendering: no frame visuals -> NO window shadow
  DWMNCRP_ENABLED                = 2;           //   force NC rendering even for styles that wouldn't (popup)
  DWMWA_WINDOW_CORNER_PREFERENCE = 33;
  DWMWA_BORDER_COLOR             = 34;          // Win11 22000+: the 1px DWM window-border color
  DWMWA_COLOR_NONE               = $FFFFFFFE;   // "no visible border" sentinel for DWMWA_BORDER_COLOR
  Win11Build                     = 22000;       // first Win11 build; DWMWA_BORDER_COLOR is a no-op before it
type
  TDwmMargins = record cxLeftWidth, cxRightWidth, cyTopHeight, cyBottomHeight: LongInt; end;
  TDwmSetWindowAttribute = function(h: HWND; a: DWORD; pv: Pointer; cb: DWORD): HRESULT; stdcall;
  TDwmExtendFrame = function(h: HWND; const m: TDwmMargins): HRESULT; stdcall;
  TDwmIsCompEnabled = function(out e: BOOL): HRESULT; stdcall;
var
  GLoaded: Boolean = False;
  GLib: HMODULE = 0;
  FnSetAttr: TDwmSetWindowAttribute = nil;
  FnExtend: TDwmExtendFrame = nil;
  FnCompEnabled: TDwmIsCompEnabled = nil;

procedure LoadDwm;
begin
  if GLoaded then Exit;
  GLoaded := True;
  GLib := LoadLibrary('dwmapi.dll');               // absent on XP -> 0 -> all Fn stay nil
  if GLib = 0 then Exit;
  Pointer(FnSetAttr) := GetProcAddress(GLib, 'DwmSetWindowAttribute');
  Pointer(FnExtend) := GetProcAddress(GLib, 'DwmExtendFrameIntoClientArea');
  Pointer(FnCompEnabled) := GetProcAddress(GLib, 'DwmIsCompositionEnabled');
end;

procedure ApplyWindows(AForm: TCustomForm; const E: TTyWindowEffect);
var h: HWND; ncrp, pref, bcol: DWORD; m: TDwmMargins; comp: BOOL;
begin
  LoadDwm;
  h := AForm.Handle;
  if Assigned(FnSetAttr) then       // Win11: corner preference (no-op error on <Win11)
  begin
    // window-shadow OPT-OUT — the fix for "window-shadow: false is ignored" (forum #14).
    // A RESIZABLE TTyForm is a WS_THICKFRAME window (tyControls.Win32WS), and DWM draws the
    // STANDARD frame shadow for any such window whose non-client rendering it owns -- whether
    // WM_NCCALCSIZE leaves it a real frame on three sides (the top-only model, Win11) or none at
    // all (the full-client model, Vista..10, #313: measured, the same shadow pixels). That shadow is
    // entirely independent of DwmExtendFrameIntoClientArea, so the margins={0,0,0,0} below never
    // removed it — the opt-out silently did nothing on every resizable form (the default).
    // DWMWA_NCRENDERING_POLICY=DISABLED is the canonical per-window kill switch: DWM stops
    // rendering ALL frame visuals (standard shadow, Win11 1px border, and the frame-extension
    // glass, so the popup-model shadow dies with the same stone).
    // The Shadow=True branch must EXPLICITLY set a policy (not skip the call): a live theme
    // switch / StyleOverride flip false->true has to re-enable rendering on the SAME HWND — DWM
    // keeps per-window attributes until told otherwise, exactly like the corner preference. It
    // sets ENABLED, not USEWINDOWSTYLE: for the resizable (WS_CAPTION|WS_THICKFRAME) window the
    // two are identical, but a FIXED TTyForm is a bare WS_POPUP whose style renders no NC — under
    // USEWINDOWSTYLE its DwmExtendFrameIntoClientArea glass stays inert and it never had a shadow
    // at all (observed on Win10 19044); ENABLED arms the machinery so the top-1px extension below
    // yields the popup-model shadow too.
    // COMPANION: with NC rendering disabled, any sizing band left to the system gets
    // LEGACY-painted as a classic frame ring (observed on Win10 19044), so ApplyResizeStrategy
    // resolves the same opt-out and TyNcFrameFor answers nfmNoFrame while it is active -- no NC
    // band left to paint, clean edges.
    if E.Shadow then ncrp := DWMNCRP_ENABLED else ncrp := DWMNCRP_DISABLED;
    FnSetAttr(h, DWMWA_NCRENDERING_POLICY, @ncrp, SizeOf(ncrp));
    pref := DWORD(TyRadiusToCornerPref(E.RadiusPx, E.Maximized));
    FnSetAttr(h, DWMWA_WINDOW_CORNER_PREFERENCE, @pref, SizeOf(pref));
    // Pin the 1px DWM window border so it stops showing as a hairline edge (a faint light line in a
    // dark theme) and stops flashing white (deactivated) / gray (dragging) as focus moves to a popup
    // and back. A resizable TTyForm carries WS_THICKFRAME, and Win11 draws a DWM border on such
    // windows whose color tracks active/inactive; the form has its OWN custom chrome + rounded corners
    // + shadow, so it needs no OS border. COLOR_NONE removes the visible border entirely.
    //
    // Call it UNCONDITIONALLY (no Win32BuildNumber gate): an un-manifested exe misreports
    // Win32BuildNumber as 9200 (Win8) EVEN ON Win11, so a `>= 22000` gate wrongly skips this on the
    // very OS where the border shows — the exact reported hairline. DWMWA_BORDER_COLOR is ignored
    // (errors harmlessly) on Win10 and older, so the unconditional call is safe there; and on real
    // Win11 the OS honors it regardless of the misreported build number (same as the corner
    // preference above, which is applied here and demonstrably works). If a real machine ever needs
    // visible edge separation, the fallback is a theme-matched COLORREF (0x00BBGGRR) instead of NONE.
    bcol := E.BorderColorRGB;   // theme-driven (see TyResolveWindowEffect); COLOR_NONE if unset
    FnSetAttr(h, DWMWA_BORDER_COLOR, @bcol, SizeOf(bcol));
  end;
  if Assigned(FnExtend) then        // Vista+: native shadow via frame extension
  begin
    comp := False;
    if Assigned(FnCompEnabled) then FnCompEnabled(comp);
    FillChar(m, SizeOf(m), 0);
    if E.Shadow and comp and (not E.Maximized) then
    begin
      // Canonical "borderless window WITH drop shadow": extend the frame a HAIRLINE — but ONLY on the
      // TOP. Any single non-zero margin re-enables the full native DWM drop shadow (it wraps all four
      // sides regardless of which edge is extended), so 1px on top is enough. We do NOT extend the
      // left/right/bottom: any glass extended there showed through as a ~1px light band (invisible in
      // light themes, a faint line in dark ones: the reported edge). The top is covered flush by the
      // opaque title bar, so its 1px extension is always hidden. This holds for both models
      // tyControls.Win32WS uses with a shadow (top-only and full-client, #313). (This comment
      // used to put the band down to BeginPaint's region stopping a hairline short of the client
      // edge. Measured since: the paint DC covers the whole client, and what stopped short was the
      // LCL's double buffer, sized from the window style instead of the client -- #300.)
      //
      // We also deliberately do NOT use the {-1,-1,-1,-1} "sheet of glass": -1 turns the ENTIRE window
      // into glass that shows through wherever a pixel is alpha 0, an even worse version of the same
      // edge band. On Win11 the 1px DWM border is additionally pinned to COLOR_NONE above; on Win10 a
      // faint activation-tracked edge may remain (WM_NCACTIVATE suppresses its repaint).
      m.cyTopHeight := 1;   // top-only; left/right/bottom stay 0 (see above)
    end;
    FnExtend(h, m);
  end;
end;

function TyOsLegacyNonClient: Boolean;
begin
  { Major < 6 is XP / Server 2003 and older -- the versions with no dwmapi.dll at all. Vista is
    6.0 and Win7 is 6.1. (Win32MajorVersion is the manifest-capped GetVersion value, which is
    fine here: every capped value is >= 6, so nothing modern can be mistaken for XP.) }
  Result := Win32MajorVersion < 6;
end;

type
  TRtlOsVersionInfoW = record
    dwOSVersionInfoSize, dwMajorVersion, dwMinorVersion, dwBuildNumber, dwPlatformId: DWORD;
    szCSDVersion: array[0..127] of WideChar;
  end;
  TRtlGetVersion = function(var AInfo: TRtlOsVersionInfoW): LongInt; stdcall;

var
  GOsFrame: Integer = -1;   // -1 not asked yet, else Ord(TTyOsFrameKind)
  GOsMajor: Integer = 0;    // RtlGetVersion's major version, 0 if unread

function TyOsFrameKind: TTyOsFrameKind;
var
  rtl: TRtlGetVersion;
  info: TRtlOsVersionInfoW;
  ntdll: HMODULE;
begin
  if TyTestOsFrame.Active then Exit(TyTestOsFrame.Kind);
  if GOsFrame < 0 then
  begin
    { Vista / 7 report themselves truthfully below the GetVersion cap (6.2), so the RTL globals
      settle XP and Vista / 7. Above them only the real build tells 11 from 10: RtlGetVersion
      is not capped. Measured on this Windows 10 (19044, no manifest): Win32BuildNumber 9200,
      RtlGetVersion 10.0.19044. (DwmSetWindowAttribute(DWMWA_BORDER_COLOR) was the other
      candidate; it answers E_INVALIDARG $80070057 here, but so does any attribute a version
      does not know, and DWMWA_WINDOW_CORNER_PREFERENCE gives the same, so a call that fails
      for an unrelated reason would read as "not 11" -- the build number says what it means.) }
    if Win32MajorVersion < 6 then
      GOsFrame := Ord(ofkNoDwm)
    else if (Win32MajorVersion = 6) and (Win32MinorVersion <= 1) then
      GOsFrame := Ord(ofkAeroGlass)
    else
    begin
      GOsFrame := Ord(ofkThinFrame);
      ntdll := GetModuleHandle('ntdll.dll');   // always mapped; never statically imported here
      if ntdll <> 0 then
      begin
        Pointer(rtl) := GetProcAddress(ntdll, 'RtlGetVersion');
        if Assigned(rtl) then
        begin
          FillChar(info, SizeOf(info), 0);
          info.dwOSVersionInfoSize := SizeOf(info);
          if rtl(info) = 0 then
          begin
            GOsMajor := info.dwMajorVersion;
            if (info.dwMajorVersion >= 10) and (info.dwBuildNumber >= Win11Build) then
              GOsFrame := Ord(ofkHiddenBorder);
          end;
        end;
      end;
    end;
  end;
  Result := TTyOsFrameKind(GOsFrame);
end;

function TyOsSizingFrameVisible: Boolean;
begin
  if TyTestOsFrame.Active then Exit(TyTestOsFrame.SizingFrameVisible);
  case TyOsFrameKind of
    ofkNoDwm, ofkAeroGlass: Result := True;
    ofkThinFrame: Result := (GOsMajor > 0) and (GOsMajor < 10);   // 8 / 8.1; unread -> 10
  else
    Result := False;
  end;
end;

function TyDwmComposition: Boolean;
var comp: BOOL;
begin
  if TyTestOsFrame.Active then Exit(TyTestOsFrame.Composition);
  LoadDwm;
  comp := False;
  if Assigned(FnCompEnabled) and (FnCompEnabled(comp) = 0) then
    Result := comp
  else
    Result := False;
end;
{$ELSE}
function TyOsLegacyNonClient: Boolean;
begin
  { Off Win32 nothing consumes this -- the trade it feeds is a Win32 non-client question. }
  Result := False;
end;

function TyOsFrameKind: TTyOsFrameKind;
begin
  if TyTestOsFrame.Active then Exit(TyTestOsFrame.Kind);
  Result := ofkThinFrame;
end;

function TyOsSizingFrameVisible: Boolean;
begin
  if TyTestOsFrame.Active then Exit(TyTestOsFrame.SizingFrameVisible);
  Result := False;
end;

function TyDwmComposition: Boolean;
begin
  if TyTestOsFrame.Active then Exit(TyTestOsFrame.Composition);
  Result := False;
end;
{$ENDIF}

procedure TyApplyWindowEffects(AForm: TCustomForm; const AEffect: TTyWindowEffect);
begin
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  TyLastWindowEffect := AEffect;   // test seam (see declaration): record only REAL applies,
  Inc(TyWindowEffectApplies);      // after the guard, before the platform branches
  try
    {$IFDEF LCLWin32}ApplyWindows(AForm, AEffect);{$ENDIF}
    { Every platform asks; only macOS answers (tyControls.CocoaWS): its corners are the titled
      window's own (TTyForm.ApplyWindowFrame), so what is left here is the shadow switch and
      the window's light/dark appearance. }
    TyApplyWindowAppearance(AForm, AEffect.Shadow, AEffect.DarkAppearance);
    { Linux extension point — documented no-ops for now:
      LCLQT5/LCLQT6: translucent window + AA paint + custom shadow (Qt composites
        lightweight children, so no Win32-HWND blocker) -- the promising future path.
      LCLGTK2: gdk_window_shape_combine_region gives only jagged corners -> skipped per the
        AA-only rule.  LCLGTK3: no window-shape API.  All deferred until a Linux verify rig. }
  except
    // capability/quirk failures must never crash the host app -- degrade silently
  end;
end;

function TyApplyWindowColorKey(AForm: TCustomForm; AEnabled: Boolean; AColor: TColor;
  AAlpha: Boolean; AAlphaValue: Byte): Boolean;
{$IFDEF LCLWin32}
var
  h: HWND;
  ex: LONG_PTR;
  flags: DWORD;
  rgb: TColor;
  alpha: Byte;
{$ENDIF}
begin
  Result := False;
  if (AForm = nil) or not AForm.HandleAllocated then Exit;
  {$IFDEF LCLWin32}
  try
    h := AForm.Handle;
    ex := GetWindowLongPtrW(h, GWL_EXSTYLE);
    if AEnabled then
    begin
      if (ex and WS_EX_LAYERED) = 0 then
        SetWindowLongPtrW(h, GWL_EXSTYLE, ex or WS_EX_LAYERED);
      flags := LWA_COLORKEY;
      alpha := 255;
      if AAlpha then
      begin
        flags := flags or LWA_ALPHA;
        alpha := AAlphaValue;
      end;
      rgb := ColorToRGB(AColor);
      Result := SetLayeredWindowAttributes(h, COLORREF(rgb), alpha, flags);
    end
    else
    begin
      if AAlpha then
        SetLayeredWindowAttributes(h, 0, AAlphaValue, LWA_ALPHA)   // the alpha alone, as LCL sets it
      else if (ex and WS_EX_LAYERED) <> 0 then
      begin
        SetWindowLongPtrW(h, GWL_EXSTYLE, ex and not WS_EX_LAYERED);
        RedrawWindow(h, nil, 0, RDW_ERASE or RDW_INVALIDATE or RDW_FRAME or RDW_ALLCHILDREN);
      end;
      Result := True;
    end;
  except
    Result := False;   // a window that went away under us: nothing to do
  end;
  {$ENDIF}
end;

procedure TyApplyMinimizeBox(AForm: TCustomForm; AAllow: Boolean);
{$IFDEF LCLWin32}
var
  style, want: LONG_PTR;
{$ENDIF}
begin
  if (AForm = nil) or not AForm.HandleAllocated then Exit;
  {$IFDEF LCLWin32}
  style := GetWindowLongPtrW(AForm.Handle, GWL_STYLE);
  if AAllow then want := style or WS_MINIMIZEBOX else want := style and not WS_MINIMIZEBOX;
  if want <> style then
    SetWindowLongPtrW(AForm.Handle, GWL_STYLE, want);
  {$ENDIF}
end;

function TyWindowResizable(AControl: TControl): Boolean;
{$IFDEF LCLWin32}
var frm: TCustomForm;
{$ENDIF}
begin
  Result := False;
  {$IFDEF LCLWin32}
  frm := GetParentForm(AControl);
  if (frm <> nil) and frm.HandleAllocated and (frm.WindowState <> wsMaximized) then
    Result := (GetWindowLong(frm.Handle, GWL_STYLE) and WS_THICKFRAME) <> 0;
  {$ENDIF}
end;

function TyStartNativeResize(AControl: TControl; AEdge: Integer): Boolean;
{$IFDEF LCLWin32}
var frm: TCustomForm;
{$ENDIF}
begin
  Result := False;
  if AEdge = 0 then Exit;
  {$IFDEF LCLWin32}
  frm := GetParentForm(AControl);
  if (frm <> nil) and frm.HandleAllocated and (frm.WindowState <> wsMaximized)
    and ((GetWindowLong(frm.Handle, GWL_STYLE) and WS_THICKFRAME) <> 0) then
  begin
    ReleaseCapture;                                          // release the child's mouse capture
    SendMessage(frm.Handle, WM_NCLBUTTONDOWN, WPARAM(AEdge), 0);  // OS takes over the resize drag
    Result := True;
  end;
  {$ENDIF}
end;

{$IFDEF LCLWin32}
finalization
  if GLib <> 0 then FreeLibrary(GLib);
  GLib := 0; FnSetAttr := nil; FnExtend := nil; FnCompEnabled := nil;  // no dangling procs post-unload
{$ENDIF}
end.
