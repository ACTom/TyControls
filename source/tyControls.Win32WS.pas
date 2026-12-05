unit tyControls.Win32WS;
{$mode objfpc}{$H+}

{ Windows-only native non-client edge-resize glue for the borderless TTyForm. The whole unit is
  gated on {$IFDEF LCLWin32}: off the Win32 widgetset it is an EMPTY unit (no code, no cross-platform
  stubs), and tyControls.PlatformWS references these routines only from inside its own
  {$IFDEF LCLWin32}, so a GTK2 / GTK3 / Qt / Cocoa build never names them — exactly the isolation
  pattern of tyControls.WindowEffects / QtWS / Gtk2WS / Gtk3WS. This unit exists (rather than living
  in Form.pas) because pulling the Windows unit into Form.pas's namespace shadows Types.Rect/Point
  and Classes.RegisterClass, which the rest of Form.pas relies on.

  Mechanism (see the B1 spike note in tyControls.Form): LCL-Win32 never lets a WndProc override
  see WM_NCCALCSIZE (absent from its dispatch) and discards a WndProc's WM_NCHITTEST result
  (it returns DefWindowProc's value), so we SUBCLASS the HWND via SetWindowLongPtr(GWLP_WNDPROC)
  after the handle exists and chain CallWindowProc for everything else. The subclass:
    - WM_NCCALCSIZE (wParam=TRUE): shapes the client per the frame model TyNcFrameFor chose
      (tyControls.WindowEffects, #313): the whole window (full-client / no-frame / fixed), the
      window less the system's sizing frame on three sides (top-only, Windows 11), or less it on
      all four (Vista / 7 with window-frame: system); a maximized window is pinned to its work area.
    - WM_NCHITTEST: screen point -> window-relative -> TyResolveNcHit (the pure composer in
      Form.pas), which keeps DefWindowProc's answer for a real sizing frame where one is left and
      maps the rest itself -> HTLEFT..HTBOTTOMRIGHT / HTCAPTION / HTCLIENT, gated by Resizable +
      maximized.
    - WM_PAINT / WM_ERASEBKGND: where the LCL would double-buffer, paint through a buffer of the
      real client size instead of the LCL's (tyControls.Win32ClientBuffer, #300).
    - WM_NCDESTROY: restore the original proc and drop the per-window state.
  WS_THICKFRAME (stripped from a bsNone form) is (re)asserted per Resizable, and a resizable
  top-level window trades LCL's WS_POPUP for WS_CAPTION where the model allows it, so the shell
  treats it as an ordinary window and gives it Aero Snap + the native maximize/minimize
  animations (see ApplyThickFrame).
  Where the resize zone lies inside the client (full-client, no-frame), every child window of
  the form lets the zone through to it (EdgeWndProc below).

  LIVE resize / DWM-corner interaction / native maximize+snap are REAL-MACHINE checkpoints —
  they cannot be verified headlessly (no window manager). This unit's contract is only that it
  compiles and installs cleanly; the pure mapper it calls is unit-tested in test.form. }

interface

{$IFDEF LCLWin32}
uses
  Windows, Classes, Forms, Controls, tyControls.Types;

{ Give AForm's window the frame model TyNcFrameFor chose (AModel / ACaption / AZoneInClient,
  #313): set WS_THICKFRAME per AResizable and WS_CAPTION or WS_POPUP per ACaption, refresh the
  frame (SetWindowPos SWP_FRAMECHANGED), and install (idempotent) or refresh the NC subclass so
  WM_NCCALCSIZE / WM_NCHITTEST follow the current model, Resizable, border zone and caption
  height.

  In the two models whose client is the whole window (nfmFullClient, nfmNoFrame) the resize zone
  is the window's own outer ABorderZone px, answered by WM_NCHITTEST's zone mapper; WS_THICKFRAME
  still makes DefWindowProc run the native resize loop on those codes. But mouse messages go to
  the innermost child window under the pointer, so wherever a child covers the zone the FORM is
  never hit-tested and its mapper never runs (measured on Win10 19044: hovering the bottom-right
  corner over an alClient child produced no WM_NCHITTEST on the form at all, and a drag there
  started nothing -- the forum report "resizing the form via mouse only works once" was this, in
  the window-shadow: false mode). So while the zone is inside the client every child window of
  the form on this thread answers HTTRANSPARENT in the zone, which per MSDN makes the system go
  on hit-testing the windows underneath -- in the end the form, whose mapper answers the edge
  code. Nothing moves and nothing is inset; only the hit test changes, and only in the zone,
  only while the window is resizable, not maximized, and no window has the mouse captured (a
  drag that began inside a child stays the child's).

  Children are adopted when the model is applied, and later through two WinEvent hooks on this
  thread: EVENT_OBJECT_CREATE (a child created, deep in a container or not, a handle recreated)
  and EVENT_OBJECT_PARENTCHANGE (a live handle moved in or out by SetParent -- the LCL itself
  destroys and recreates a handle it re-parents, but ParentWindow and foreign code do not;
  measured: the moved window gets no WM_PARENTNOTIFY, the hook fires). A child of another thread
  or process (an embedded browser) cannot be subclassed and keeps the mouse; the edge it covers
  does not resize. Safe to call repeatedly and when AForm has no handle (no-op). }
procedure TyWin32ApplyNcResize(AForm: TCustomForm; AResizable: Boolean;
  ABorderZone, ACaptionHeight: Integer; AMaximized, AAllowMaximize: Boolean;
  AModel: TTyNcFrameModel; ACaption, AZoneInClient: Boolean);

{ #314. AForm sits on another control (embedded): its window is a child window like any other
  Ty container's. The NC subclass comes off it -- or, when another subclass has gone on top of
  ours since, stays in the chain passing everything through, since pulling it from under that
  one would cut the chain -- and the window loses every frame and caption style (WS_THICKFRAME,
  WS_CAPTION, WS_SYSMENU, WS_MINIMIZEBOX, WS_MAXIMIZEBOX), so the LCL's conversion between its
  size and the window's adds nothing and the window is exactly the bounds it is given. The
  host's edge passthrough adopts the window like any other child of the host. Safe to call
  repeatedly and when AForm has no handle (no-op). }
procedure TyWin32ApplyEmbedded(AForm: TCustomForm);
{ #314. An embedded AForm's window that was shown minimized or maximized anyway -- WindowState set
  through a TCustomForm reference, which TTyForm cannot intercept -- is shown normal again, without
  activating it. No-op when it is neither, or has no handle. }
procedure TyWin32RestoreEmbedded(AForm: TCustomForm);
{ #314. AForm's window carries WS_CHILD (True without a window). }
function TyWin32IsChildWindow(AForm: TCustomForm): Boolean;
{ TEST SEAM: whether AWnd carries the NC subclass of a TTyForm (an inert one counts as off). }
function TyWin32NcHooked(AWnd: HWND): Boolean;

{ TEST SEAM: whether AWnd carries the edge-passthrough subclass, and how many windows do. }
function TyWin32EdgeHooked(AWnd: HWND): Boolean;
function TyWin32EdgeHookCount: Integer;
{ #313: TTyForm's own widgetset class (its SetBounds) and the reading side of its size, so the
  LCL's Width / Height of a TTyForm are its visible window in every frame model. Once per
  process; Form.pas calls it from TTyForm.WSRegisterClass. }
procedure TyWin32RegisterForm(AClass: TComponentClass);
{ TEST SEAM: what the LCL's size of AForm leaves out of its window (0 x 0 when nothing). }
function TyWin32FormInsetOf(AForm: TCustomForm): TSize;
{ The part of AForm's window left and above its visible rect, as laid out normally (0, 0 for
  every model but top-only, and when the size rule is not in force). Left / Top are window
  coordinates; the engine's maximize places the VISIBLE rect on the work area with it. }
function TyWin32FormInsetLeftTop(AForm: TCustomForm): TPoint;
{ TEST SEAM: put the LCL's widgetset class back (False) or ours (True), as an application with
  a widgetset of its own would have it. }
procedure TyWin32TestSwapWidgetset(AOurs: Boolean);

var
  { TEST SEAM: the DPI the invisible frame is worked out at, when > 0 (else the LCL's choice:
    the window's on a per-monitor-v2 thread, the system's otherwise). }
  TyWin32TestFrameDpi: Integer = 0;

{ TEST SEAM: whether the two WinEvent hooks are installed (only while some form adopts). }
function TyWin32EdgeEventsHooked: Boolean;

{ Begin a native top-edge resize of AForm. The flush title bar covers the top (there is no NC
  strip there), so the OS can't start a top resize itself; the title bar calls this from its top
  hot-zone via WM_NCLBUTTONDOWN/HTTOP. No-op off Windows / when AForm has no handle. }
procedure TyWin32BeginTopResize(AForm: TCustomForm);

{ Hand a title-bar drag to the OS as a native caption move (WM_NCLBUTTONDOWN/HTCAPTION) so Windows
  runs its modal move loop — which provides Aero Snap (drag to a screen edge) + the snap preview,
  and, on a window the OS itself has maximized, the restore-under-the-cursor-and-keep-dragging that
  every native title bar performs; none of it reachable from a manual Left/Top drag. Returns True
  when it took over the move (Win32 with a handle); the caller then skips its manual-drag fallback.
  Returns False off Windows / with no handle so the caller keeps its existing per-move
  repositioning. Mirrors the Qt/GTK system-move. }
function TyWin32StartSystemMove(AForm: TCustomForm): Boolean;
function TyWin32ToggleNativeMaximize(AForm: TCustomForm; ARestoreOnly: Boolean): Boolean;

{ Toggle WS_EX_NOACTIVATE on AForm's window so a passive popup (autocomplete dropdown) doesn't steal
  focus even through ShowWindow(SW_SHOW). Realizes the handle if needed; call before Show. }
procedure TyWin32SetNoActivate(AForm: TCustomForm; ANoActivate: Boolean);

{ Position the IMM32 composition (candidate) window at a client point of AControl -- the Win32
  HWND-based IME caret follow. Qt/GTK drive their own IME through TyImeInstall instead. }
procedure TyWin32SetImeCaretPos(AControl: TWinControl; AClientX, AClientY: Integer);
{$ENDIF}

implementation

{$IFDEF LCLWin32}
uses
  // Windows and Classes come from the interface section
  Math, Graphics,
  tyControls.WindowEffects,   // TyOsSizingFrameVisible
  InterfaceBase, WSLCLClasses, Win32Int, Win32WSControls, Win32WSForms,   // TTyForm's size (#313)
  Types,             // AFTER Windows (interface), so Types.Rect/Point (functions) shadow Windows' TYPES
  tyControls.Win32ClientBuffer,   // WM_PAINT at the real client size (#300)
  tyControls.Base,
  tyControls.Form;   // TyResolveNcHit / TyEdgePassthrough (pure) — implementation-section cycle, legal

type
  { Per-subclassed-window state. Keyed by HWND in a parallel array (a handful of TTyForms at
    most), so the static window proc can recover the form's current Resizable / border zone /
    caption height + the original proc to chain. }
  PNcState = ^TNcState;
  TNcState = record
    Wnd: HWND;
    OrigProc: WNDPROC;
    Resizable: Boolean;
    BorderZone: Integer;
    CaptionH: Integer;
    Maximized: Boolean;   // engine (work-area) maximize -> suppress the NC resize inset
    Model: TTyNcFrameModel;   // what WM_NCCALCSIZE does while resizable and not maximized (#313)
    ZoneInClient: Boolean;    // the zone is inside the client now: children let it through
    Adopting: Boolean;        // the model puts the zone inside the client: children are hooked
    WorkArea: TRect;      // last known monitor work area -> fallback pin for the maximized client
    { What the LCL's Width / Height leave out of the window (TyWin32FormInset): the system's
      frame where it is invisible. NormalInset for the window as it is laid out normally (from the
      model and the style, set by TyWin32ApplyNcResize), MaxInset while maximized (what the last
      maximized WM_NCCALCSIZE cut off to pin the client to the work area). }
    NormalInset: TRect;   // per side
    MaxInset: TSize;
    FirstApplyDone: Boolean;   // the frame model has been applied once to this window
    FrameStyle, FrameExStyle: PtrInt;   // styles from the last frame refresh, without transient state
    Pinned: Boolean;   // the last WM_NCCALCSIZE pinned the client to the work area (maximized)
    { #314: the form is embedded and this proc could not come off (another subclass sits on top
      of it): it passes every message through untouched until the window goes or the form is
      top-level again. The window is a child then, so TyWin32FormInset leaves its size to the
      LCL's own rule (no frame on a child with the frame styles taken off). }
    Inert: Boolean;
  end;

  { Per-hooked-CHILD state (EdgeWndProc). Separate from TNcState on purpose: it rides a child
    window, decides exactly one message, and must not be confused with the NC subclass of an
    embedded TTyForm if both land on the same handle. Found through a window property, not a
    search, because it sees every message of every child of the form. }
  PEdgeState = ^TEdgeState;
  TEdgeState = record
    Wnd: HWND;
    OrigProc: WNDPROC;   // as GetWindowLongPtrW gave it: chained with CallWindowProcW
    Root: HWND;          // the form that adopted it, 0 once released; the hit test asks GA_ROOT live
  end;

var
  GStates: array of PNcState;
  GEdges: array of PEdgeState;
  GEdgeAtom: ATOM = 0;   // the property PEdgeState hangs on

function EdgeOf(Wnd: HWND): PEdgeState; inline;
begin
  if GEdgeAtom = 0 then Exit(nil);
  Result := PEdgeState(GetPropW(Wnd, LPCWSTR(PtrUInt(GEdgeAtom))));
end;

procedure DropEdge(st: PEdgeState);
var i, last: Integer;
begin
  RemovePropW(st^.Wnd, LPCWSTR(PtrUInt(GEdgeAtom)));
  for i := 0 to High(GEdges) do
    if GEdges[i] = st then
    begin
      last := High(GEdges);
      GEdges[i] := GEdges[last];            // swap-remove (order irrelevant)
      SetLength(GEdges, last);
      Break;
    end;
  Dispose(st);
end;

function FindState(Wnd: HWND): PNcState;
var i: Integer;
begin
  for i := 0 to High(GStates) do
    if GStates[i]^.Wnd = Wnd then Exit(GStates[i]);
  Result := nil;
end;

procedure DropState(Wnd: HWND);
var i, last: Integer;
begin
  for i := 0 to High(GStates) do
    if GStates[i]^.Wnd = Wnd then
    begin
      Dispose(GStates[i]);
      last := High(GStates);
      GStates[i] := GStates[last];          // swap-remove (order irrelevant)
      SetLength(GStates, last);
      Exit;
    end;
end;

{ Which Windows does what is TyOsFrameKind's (tyControls.WindowEffects), which reads the real
  build through RtlGetVersion looked up at run time -- never a static ntdll import: a top-level
  static ntdll import breaks the Win10/11 loader ("ole.DLL not found"). }

{ #78. A TTyForm window must not carry a native menu bar. TTyForm takes a menu out of Form.Menu
  before its window is made (TTyForm.TakeFormMenu), but code can still set Form.Menu on a window
  that is already up, and LCL then attaches the TMainMenu to it (SetMenu). The window has no
  non-client strip to show the bar in -- the title bar is ours and the WM_NCCALCSIZE below hands
  the top to the client -- so the bar stays hidden until LCL redraws it: DrawMenuBar, on any
  change to a menu item (opening a TTyMenuBar dropdown makes some), and then Windows paints it
  over our pixels below the title bar, unclickable, until the next repaint covers it. Detached,
  DrawMenuBar has nothing to draw. Form.Menu itself is left alone: LCL's shortcut dispatch reads
  the TMainMenu, never the window's menu. }
procedure DetachNativeMenu(Wnd: HWND);
begin
  if Windows.GetMenu(Wnd) <> 0 then
    Windows.SetMenu(Wnd, 0);
end;

{ Whether the screen point in a WM_NCHITTEST lParam, sent to the child window AWnd, lies in the
  resize zone of AWnd's top-level form while that zone is inside the form's client and live: the
  form resizable, not maximized, and no window holding the mouse capture (a drag that began inside
  a child and crosses the edge stays the child's). The form is found live (GA_ROOT), so a window
  moved to another form, or out of every form, needs nothing undone to answer right, and an
  embedded TTyForm's own chrome never stands in for the host's. A rectangle test against the
  form's window rect through the pure TyEdgePassthrough -- no message to the form. }
function InRootZone(AWnd: HWND; LP: LPARAM): Boolean;
var
  root: HWND;
  rs: PNcState;
  wr: Windows.RECT;
begin
  Result := False;
  if GetCapture <> 0 then Exit;
  root := GetAncestor(AWnd, GA_ROOT);
  if (root = 0) or (root = AWnd) then Exit;   // a top-level window is no one's child
  rs := FindState(root);
  if (rs = nil) or (not rs^.ZoneInClient) or IsZoomed(root) then Exit;
  if not GetWindowRect(root, @wr) then Exit;
  Result := TyEdgePassthrough(Rect(wr.Left, wr.Top, wr.Right, wr.Bottom),
    Point(SmallInt(LOWORD(DWORD(LP))), SmallInt(HIWORD(DWORD(LP)))), rs^.BorderZone, True);
end;

procedure UpdateEdgeHooks; forward;
function RuleInForce: Boolean; forward;
function ModelNormalInset(Wnd: HWND; AResizable: Boolean; AModel: TTyNcFrameModel): TRect; forward;
function InsetSize(const R: TRect): TSize; forward;

{ #326 / #327. The rect the system gives a window it maximizes is right for an ordinary window --
  the work area, with the window's invisible frame hung around it -- and wrong for a TTyForm in
  two cases, where AProposed (the system's) is replaced by the rect returned in ARect (True):
    - no WS_CAPTION (window-shadow: false; XP; Vista / 7 without composition or with the system
      frame): the system covers the whole MONITOR with a captionless window, frame and all --
      measured (-7,-7,1927,1087) on a 1920 x 1040 work area, under the taskbar and onto the next
      monitor. The window has no frame to hide, so its rect is the work area.
    - a maximum size (Constraints.MaxWidth / MaxHeight, the visible window) smaller than the work
      area: the system puts that window at the frame's offset, so its left and top edges are cut
      off under the work area's own (a 600 x 400 window showed 592 x 392). The window is that size
      at the work area's corner.
  The work area is the one of the monitor the system is maximizing onto, AProposed's. }
function MaximizedWindowRect(Wnd: HWND; const AProposed: TRect; out ARect: TRect): Boolean;
var
  mon: TMonitor;
  wa: TRect;
  ctl: TWinControl;
  w, h: Integer;
begin
  Result := False;
  mon := Screen.MonitorFromRect(AProposed, mdNearest);
  if mon = nil then Exit;
  wa := mon.WorkareaRect;
  if (wa.Right <= wa.Left) or (wa.Bottom <= wa.Top) then Exit;
  w := wa.Right - wa.Left;
  h := wa.Bottom - wa.Top;
  ctl := FindControl(Wnd);
  if ctl <> nil then
    with ctl.Constraints do
    begin
      if (MaxWidth > 0) and (MaxWidth < w) then w := MaxWidth;
      if (MaxHeight > 0) and (MaxHeight < h) then h := MaxHeight;
      if MinWidth > w then w := MinWidth;
      if MinHeight > h then h := MinHeight;
    end;
  if ((GetWindowLongPtr(Wnd, GWL_STYLE) and WS_CAPTION) = WS_CAPTION)
     and (w = wa.Right - wa.Left) and (h = wa.Bottom - wa.Top) then
    Exit;   // the system's own rect is right
  ARect := Rect(wa.Left, wa.Top, wa.Left + w, wa.Top + h);
  Result := True;
end;

function NcWndProc(Wnd: HWND; Msg: UINT; WP: WPARAM; LP: LPARAM): LRESULT; stdcall;
var
  resizing: Boolean;
  st: PNcState;
  orig: WNDPROC;
  pt: TPoint;
  wr: Windows.RECT;
  ncp: PNCCalcSizeParams;
  maxed: Boolean;
  savedTop: LongInt;   // WM_NCCALCSIZE: the flush-title-bar top to restore after DefWindowProc insets
  wa: TRect;           // WM_NCCALCSIZE: work area to pin the client to while maximized
  mon: TMonitor;       // ..sourced from the monitor the window is going to
  hit: LRESULT;        // WM_NCHITTEST: what the system says, where a frame of its is left
  ctl: TWinControl;    // WM_GETMINMAXINFO: the form, for its Constraints
  ins: TSize;
  pos: PWindowPos;     // WM_WINDOWPOSCHANGING
  maxRect: TRect;      // ..the rect a maximized window is given (MaximizedWindowRect)
  seen: TRect;         // WM_NCCALCSIZE: the part of a maximized window that is seen
begin
  st := FindState(Wnd);
  if st = nil then
    // Lost our state (shouldn't happen) -> behave as the default window proc.
    Exit(DefWindowProc(Wnd, Msg, WP, LP));
  orig := st^.OrigProc;
  if st^.Inert and (Msg <> WM_NCDESTROY) then
    Exit(CallWindowProc(orig, Wnd, Msg, WP, LP));   // #314: an embedded form's, left in the chain
  case Msg of
    WM_NCCALCSIZE:
      if WP <> 0 then
      begin
        ncp := PNCCalcSizeParams(LP);
        st^.Pinned := False;
        if not st^.Resizable then
        begin
          // Fixed bsNone form: no sizing frame -> leave rgrc[0] = the whole window rect so the
          // themed client + flush title bar cover the window. Return 0 (client := window rect).
          Result := 0;
          Exit;
        end;
        maxed := st^.Maximized;          // engine (work-area) maximize
        if not maxed then maxed := IsZoomed(Wnd);   // native maximize / Aero-Snap
        if maxed then
        begin
          // Maximized: pin the client within the monitor WORK AREA (LCL-sourced) so it can never
          // overhang under the taskbar. Robust for BOTH maximize paths. A maximized window shows
          // no sizing band, so there is no edge strip to reason about here. (Empty work area ->
          // leave client = window: a safe fallback, since the engine already sized to the work area.)
          //
          // Take the work area of the monitor the window is GOING to, not the one cached at the
          // last TyWin32ApplyNcResize: the window may have been dragged to another monitor since
          // (a plain move refreshes nothing), and a NATIVE maximize — which Aero Snap now performs —
          // sends this message BEFORE the WM_SIZE that would refresh the cache. Pinning to the wrong
          // monitor's work area would put the client somewhere else entirely.
          // That monitor is the proposed rect's, rgrc[0]: this message comes inside SetWindowPos,
          // before the window has moved, so the window's own monitor is still the old one when a
          // maximized window is sent to another (Win+Shift+Arrow) -- the same monitor
          // WM_WINDOWPOSCHANGING placed it on (MaximizedWindowRect).
          mon := Screen.MonitorFromRect(Rect(ncp^.rgrc[0].Left, ncp^.rgrc[0].Top,
            ncp^.rgrc[0].Right, ncp^.rgrc[0].Bottom), mdNearest);
          if mon <> nil then wa := mon.WorkareaRect else wa := st^.WorkArea;
          if (wa.Right > wa.Left) and (wa.Bottom > wa.Top) then
          begin
            { #327: the client is the part of the window that is SEEN, not the whole work area --
              they differ where a maximum size keeps the window smaller (a 600 x 400 window read
              ClientWidth 1920 and laid its content out beyond itself). Seen: the window within
              the work area; the engine's maximize also keeps the window's invisible frame, which
              is not seen either (the system's hangs its frame off the work area). }
            seen := Rect(ncp^.rgrc[0].Left, ncp^.rgrc[0].Top, ncp^.rgrc[0].Right, ncp^.rgrc[0].Bottom);
            if not IsZoomed(Wnd) then
            begin
              Inc(seen.Left, st^.NormalInset.Left);
              Inc(seen.Top, st^.NormalInset.Top);
              Dec(seen.Right, st^.NormalInset.Right);
              Dec(seen.Bottom, st^.NormalInset.Bottom);
            end;
            seen.Left := Max(seen.Left, wa.Left);
            seen.Top := Max(seen.Top, wa.Top);
            seen.Right := Min(seen.Right, wa.Right);
            seen.Bottom := Min(seen.Bottom, wa.Bottom);
            if (seen.Right <= seen.Left) or (seen.Bottom <= seen.Top) then
              seen := wa;   // nothing of it on the work area (degenerate): the work area, as before
            // what the LCL's size of a maximized form leaves out of its window (TyWin32FormInset)
            st^.MaxInset.cx := Max(0, (ncp^.rgrc[0].Right - ncp^.rgrc[0].Left) - (seen.Right - seen.Left));
            st^.MaxInset.cy := Max(0, (ncp^.rgrc[0].Bottom - ncp^.rgrc[0].Top) - (seen.Bottom - seen.Top));
            st^.Pinned := True;
            ncp^.rgrc[0].Left   := seen.Left;
            ncp^.rgrc[0].Top    := seen.Top;
            ncp^.rgrc[0].Right  := seen.Right;
            ncp^.rgrc[0].Bottom := seen.Bottom;
            { The engine's maximize on the top-only model keeps the window's frame, and the DWM
              draws its 1 px line just outside the client: pinned to the work area, the VISIBLE
              window overhung it by that line (measured, DWMWA_EXTENDED_FRAME_BOUNDS -1,0
              1922 x 1201 on a 1920 x 1200 work area). The client gives the line room inside it.
              (The system's own maximize draws no line.) }
            if (not IsZoomed(Wnd)) and (st^.Model = nfmTopOnly)
               and ((st^.NormalInset.Left > 0) or (st^.NormalInset.Bottom > 0)) then
            begin
              if st^.NormalInset.Left > 0 then Inc(ncp^.rgrc[0].Left);
              if st^.NormalInset.Right > 0 then Dec(ncp^.rgrc[0].Right);
              if st^.NormalInset.Bottom > 0 then Dec(ncp^.rgrc[0].Bottom);
            end;
          end;
          Result := 0;
          Exit;
        end;
        if st^.Model in [nfmFullClient, nfmNoFrame] then
        begin
          // #313: no system frame at all -- the client is the whole window.
          //
          // nfmFullClient (Vista..10, the default there): the window keeps WS_THICKFRAME and
          // WS_CAPTION, so the DWM still hangs its shadow on it and the shell still snaps and
          // maximizes it; only the client is grown over the frame. Measured on Win10 19044
          // against the top-only model: the same shadow pixels below the window, no 1 px border
          // line (the boundary pixel equals the one 3 px in), and the system's resize loop on
          // every edge code the mapper below answers. Growing the client by a pixel instead
          // does not hide the line, it moves it outward.
          //
          // nfmNoFrame (window-shadow: false; XP; Vista / 7 with composition off): the frame is
          // not the DWM's to render, so any band left to the system is LEGACY-painted -- with the
          // shadow off, measured on Win10 by letting the top-only branch run and scanning inward
          // from the left edge: 1px white then a 5px 180-grey band, in both activation states.
          //
          // Either way the resize zone is now the window's own outer pixels, and a child window
          // covering them would take the mouse before this window is ever hit-tested: the
          // children let the zone through (EdgeWndProc).
          Result := 0;
          Exit;
        end;
        // nfmTopOnly (Windows 11, and window-frame: system): the Windows Terminal / Chromium
        // custom-frame model. DefWindowProc insets the client to the standard sizing frame on all
        // four edges; restore ONLY the top so the flush title bar covers it. The form paints this
        // client edge-to-edge through a buffer of its real size (WM_PAINT below, #300). The
        // left/right/bottom frame stays the system's: its invisible outer part is the resize zone
        // outside the window, and the 1 px line it draws is hidden by DWMWA_BORDER_COLOR on 11
        // (and shows on 8 / 10, which is why they use full-client unless a theme asks for this).
        // nfmSystemFrame (Vista / 7 with window-frame: system): DON'T restore the top either --
        // the thick frosted frame on three sides next to a bare flush top looked broken.
        savedTop := ncp^.rgrc[0].Top;
        CallWindowProc(orig, Wnd, Msg, WP, LP);    // DefWindowProc: standard 4-edge sizing-frame inset
        if st^.Model = nfmTopOnly then
          ncp^.rgrc[0].Top := savedTop;
        Result := 0;
        Exit;
      end;
    WM_NCHITTEST:
      begin
        // An embedded TTyForm (WS_CHILD) is a child window of its host like any other: in the
        // host's resize zone it lets the point through, whichever subclass of the two is on top
        // (its own NC subclass can go on after the host's edge hook, when its first
        // ApplyResizeStrategy comes after the host adopted its handle). Anywhere else it answers
        // as it always did.
        if ((GetWindowLongPtr(Wnd, GWL_STYLE) and WS_CHILD) <> 0) and InRootZone(Wnd, LP) then
          Exit(HTTRANSPARENT);
        pt.X := SmallInt(LOWORD(DWORD(LP)));
        pt.Y := SmallInt(HIWORD(DWORD(LP)));
        if GetWindowRect(Wnd, @wr) then
        begin
          Dec(pt.X, wr.Left);
          Dec(pt.Y, wr.Top);
          maxed := st^.Maximized;                     // engine (work-area) maximize
          if not maxed then maxed := IsZoomed(Wnd);   // native maximize / Aero Snap
          // Where a real sizing frame is left (top-only / system-frame), ask the OS FIRST: only
          // DefWindowProc knows where that frame sits — it includes the invisible outer resize
          // margin, which a mapper working from the window rect cannot see. TyResolveNcHit keeps
          // that answer for the sizing frame and maps everything else itself: the flush title bar
          // makes the top edge + caption band client (HTTOP for the top resize strip, HTCAPTION
          // for the drag band), and it DISCARDS the phantom caption / sysmenu / min / max / close
          // band DefWindowProc infers from WS_CAPTION for a caption we never draw.
          // Where the client is the whole window (#313) there is no frame to ask about: the
          // mapper alone answers, from the window's own outer BorderZone px.
          if st^.Model in [nfmFullClient, nfmNoFrame] then
            hit := TyHTCLIENT
          else
            hit := CallWindowProc(orig, Wnd, Msg, WP, LP);
          Result := TyResolveNcHit(hit,
            Rect(0, 0, wr.Right - wr.Left, wr.Bottom - wr.Top),
            pt, st^.BorderZone, st^.CaptionH, st^.Resizable, maxed);
          Exit;
        end;
        // GetWindowRect failed (degenerate): fall through to the original proc.
      end;
    WM_NCACTIVATE:
      begin
        // Frameless custom-chrome window: when a popup (dialog / combobox dropdown / menu) steals
        // focus, the main window DEACTIVATES and Win10 repaints the non-client frame in its INACTIVE
        // color — a white 1px edge that only clears when the mouse hovers an edge (which triggers a
        // per-edge NC repaint). We render the whole window ourselves (WM_NCCALCSIZE removes the frame,
        // the shadow comes from DWM sheet-of-glass), so there is NO native frame that should change on
        // (de)activation. Suppress that repaint by chaining to the original proc with lParam = -1:
        // per MSDN, an lParam of -1 tells the default handler NOT to repaint the non-client area on
        // activation-state change, while still updating the internal active/inactive state correctly.
        // WP (TRUE/FALSE = becoming active/inactive) is left untouched so state bookkeeping stays sane.
        // We route through st^.OrigProc (the captured LCL proc), NOT a raw DefWindowProc, so the
        // subclass chain is preserved exactly like the fall-through below.
        Exit(CallWindowProc(orig, Wnd, Msg, WP, LPARAM(-1)));
      end;
    WM_WINDOWPOSCHANGING:
      begin
        Result := CallWindowProc(orig, Wnd, Msg, WP, LP);
        { #326 / #327: a window the system maximizes -- SW_MAXIMIZE, WindowState := wsMaximized,
          SC_MAXIMIZE, Win+Up, a restore of a minimized maximized window, a move to another
          monitor -- is placed by MaximizedWindowRect where the system's rect is wrong for it.
          The system has already set the maximized state when it asks. }
        pos := PWindowPos(LP);
        if (pos <> nil) and ((pos^.flags and (SWP_NOSIZE or SWP_NOMOVE)) = 0)
           and st^.Resizable and IsZoomed(Wnd) and not IsIconic(Wnd)
           and ((GetWindowLongPtr(Wnd, GWL_STYLE) and WS_CHILD) = 0)
           and MaximizedWindowRect(Wnd, Rect(pos^.x, pos^.y, pos^.x + pos^.cx, pos^.y + pos^.cy), maxRect) then
        begin
          pos^.x := maxRect.Left;
          pos^.y := maxRect.Top;
          pos^.cx := maxRect.Right - maxRect.Left;
          pos^.cy := maxRect.Bottom - maxRect.Top;
        end;
        Exit;
      end;
    WM_WINDOWPOSCHANGED:
      begin
        // #78: SetMenu ends in a frame change, so a menu LCL attaches after the window is up
        // (Form.Menu assigned in code, a border style change) is caught here as it lands.
        resizing := (LP <> 0) and ((PWindowPos(LP)^.flags and SWP_NOSIZE) = 0);
        if resizing then TyBeginChromeLayout;
        try
          Result := CallWindowProc(orig, Wnd, Msg, WP, LP);
          DetachNativeMenu(Wnd);
        finally
          if resizing then TyEndChromeLayout;
        end;
        Exit;
      end;
    WM_PAINT:
      // #300: the LCL's own double buffer is sized from the window style, not from the client
      // area this proc's WM_NCCALCSIZE makes, and leaves the right / bottom rows unpainted. Where
      // the LCL would buffer, buffer here at the real client size (tyControls.Win32ClientBuffer).
      // A DC in wParam is someone else's paint (and what the buffer itself sends): let it through.
      if (WP = 0) and TyWin32WantsPaintBuffer(Wnd) and TyWin32PaintBuffered(Wnd, orig) then
        Exit(0);
    WM_SHOWWINDOW:
      // Hidden: nothing is painted until it is shown again, so the bitmap goes (#300).
      if WP = 0 then TyWin32ReleasePaintBuffer(Wnd);
    WM_SIZE:
      begin
        if WP = SIZE_MINIMIZED then TyWin32ReleasePaintBuffer(Wnd);
        TyBeginChromeLayout;
        try
          Result := CallWindowProc(orig, Wnd, Msg, WP, LP);
        finally
          TyEndChromeLayout;
        end;
        Exit;
      end;
    WM_ERASEBKGND:
      // Sent by BeginPaint inside TyWin32PaintBuffered with the SCREEN DC: the background is
      // painted into the buffer, so report it erased instead of letting it reach the screen first.
      if TyWin32PaintBufferErasing(Wnd) then
        Exit(1);
    WM_GETMINMAXINFO:
      begin
        { The LCL turns Constraints into track sizes with the frame it derives from the window
          style; for a TTyForm the size is the visible window (TyWin32FormInset), so the track
          sizes are the constraint plus the window's own invisible frame. }
        Result := CallWindowProc(orig, Wnd, Msg, WP, LP);
        ctl := FindControl(Wnd);
        if (ctl <> nil) and RuleInForce and ((GetWindowLongPtr(Wnd, GWL_STYLE) and WS_CHILD) = 0) then
          with ctl.Constraints, PMinMaxInfo(LP)^ do
          begin
            ins := InsetSize(st^.NormalInset);
            if MinWidth > 0 then ptMinTrackSize.X := MinWidth + ins.cx;
            if MinHeight > 0 then ptMinTrackSize.Y := MinHeight + ins.cy;
            if MaxWidth > 0 then ptMaxTrackSize.X := MaxWidth + ins.cx;
            if MaxHeight > 0 then ptMaxTrackSize.Y := MaxHeight + ins.cy;
          end;
        Exit;
      end;
    WM_DPICHANGED:
      // The invisible frame is DPI-sized: the inset is the new DPI's before the LCL lays the
      // window out for it (through TTyWin32WSForm.SetBounds), not after ApplyResizeStrategy.
      st^.NormalInset := ModelNormalInset(Wnd, st^.Resizable, st^.Model);
    WM_DWMCOMPOSITIONCHANGED:
      // Vista / 7 can switch composition off and on at run time, and the frame model depends on
      // it (TyNcFrameFor: off means legacy painting, so nfmNoFrame). The form chooses again,
      // after this message has gone the whole way round (posted, so not from inside it).
      PostMessage(Wnd, CM_TYNCENVIRONMENTCHANGED, 0, 0);
    WM_NCDESTROY:
      begin
        // Restore the original proc BEFORE the window dies, then chain so LCL cleans up.
        SetWindowLongPtr(Wnd, GWLP_WNDPROC, LONG_PTR(orig));
        DropState(Wnd);
        UpdateEdgeHooks;                  // the last form that adopted children: the hooks go
        TyWin32ReleasePaintBuffer(Wnd);   // a re-created window is a new HWND with a new buffer
        Exit(CallWindowProc(orig, Wnd, Msg, WP, LP));
      end;
  end;
  Result := CallWindowProc(orig, Wnd, Msg, WP, LP);
end;

procedure ApplyThickFrame(Wnd: HWND; st: PNcState;
  AResizable, AAllowMaximize, ACaption, AForceFrame: Boolean);
const
  StateStyles = WS_VISIBLE or WS_DISABLED or WS_MINIMIZE or WS_MAXIMIZE;
var oldStyle, style, frameStyle, exStyle: PtrInt;
begin
  oldStyle := GetWindowLongPtr(Wnd, GWL_STYLE);
  style := oldStyle;
  { Aero Snap, the native maximize, and the minimize/restore animations are all run by the OS's
    own move loop, and it only offers them to a window that LOOKS like an ordinary top-level
    window: WS_CAPTION present, WS_POPUP absent. LCL builds a bsNone form as a bare WS_POPUP with
    no caption — exactly the combination the shell refuses to snap, which is why dragging to the
    top edge merely RESIZED this window (the "snap up" fallback for a window it considers
    non-maximizable) instead of maximizing it, and why a maximized window could not be dragged
    back off. Trading WS_POPUP for WS_CAPTION is the standard custom-frame recipe (Chromium,
    Electron, framelesshelper all do it): nothing native is DRAWN, because WM_NCCALCSIZE above
    leaves no non-client area at the top (top-only) or none at all (full-client, #313 -- measured
    on Win10: snapping to the left half from the title bar works there too), but the window
    manager now runs its full snap / maximize / animation logic for us.

    ACaption is TyNcFrameFor's answer, and it is False for:
      - a fixed or rolled-up window: it cannot snap or maximize anyway, and WS_CAPTION would add
        the OS minimum window height that the roll-up (window-shade) deliberately sheds with
        WS_THICKFRAME, so it goes back to being a plain popup.
      - nfmSystemFrame (Vista / 7 with window-frame: system) keeps the NON-CLIENT top strip — see
        the WM_NCCALCSIZE branch above — so a WS_CAPTION there would give it a real, painted OS
        title bar sitting above ours.
      - nfmNoFrame (window-shadow: false; XP; Vista / 7 with composition off) is the case where
        "nothing native is DRAWN" stops being true. NC rendering is not the DWM's there (the
        shadow opt-out sets DWMWA_NCRENDERING_POLICY = DISABLED; XP and composition-off have no
        DWM to do it), and LEGACY rendering draws the caption of a WS_CAPTION window whenever
        its activation state changes — over our chrome, without ever sending the window a
        WM_NCPAINT (a message spy on the real window logs WM_NCACTIVATE, WM_ACTIVATE and two
        WM_NCCALCSIZE round trips on deactivation, and no paint message at all). Stripping
        WS_CAPTION is what actually stops it: verified by clearing the bit on the live window and
        watching the classic caption disappear. The cost is the shell's snap/maximise logic in
        THIS mode only, which is the right trade -- a caption Windows insists on painting is worse
        than a gesture, and an app that turns the shadow off has already opted out of OS chrome.
    And a WS_CHILD window (an embedded form) keeps its child styles whatever it is asked: a
    caption there is meaningless. }
  if (style and WS_CHILD) = 0 then
  begin
    if ACaption then
      style := (style and (not WS_POPUP)) or WS_CAPTION
    else
      style := (style and (not WS_CAPTION)) or WS_POPUP;
  end;
  if AResizable then
    style := style or WS_THICKFRAME
  else
    style := style and (not WS_THICKFRAME);
  if AAllowMaximize then
    style := style or WS_MAXIMIZEBOX
  else
    style := style and (not WS_MAXIMIZEBOX);
  // LCL can set styles such as WS_MAXIMIZEBOX before calling us. Compare the desired
  // frame to the last refresh as well as to the live style.
  frameStyle := style and (not StateStyles);
  exStyle := GetWindowLongPtr(Wnd, GWL_EXSTYLE);
  if style <> oldStyle then
    SetWindowLongPtr(Wnd, GWL_STYLE, style)
  else if not AForceFrame and (frameStyle = st^.FrameStyle) and (exStyle = st^.FrameExStyle) then
    Exit;
  st^.FrameStyle := frameStyle;
  st^.FrameExStyle := exStyle;
  SetWindowPos(Wnd, 0, 0, 0, 0, 0,
    SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  InvalidateRect(Wnd, nil, True);
end;

{ ---- children let the resize zone through (#313) ------------------------------------------- }

function EdgeWndProc(Wnd: HWND; Msg: UINT; WP: WPARAM; LP: LPARAM): LRESULT; stdcall;
var
  st: PEdgeState;
  orig: WNDPROC;
begin
  st := EdgeOf(Wnd);
  if st = nil then
    Exit(DefWindowProcW(Wnd, Msg, WP, LP));   // lost our state (shouldn't happen)
  orig := st^.OrigProc;
  case Msg of
    WM_NCHITTEST:
      if InRootZone(Wnd, LP) then
        Exit(HTTRANSPARENT);   // "not mine" -> the system asks the window underneath, in the end the form
    WM_NCDESTROY:
      begin
        // The last message this window gets: off the chain if we are on top of it (someone who
        // subclassed above us chains to us for this message and then never again).
        if PtrUInt(GetWindowLongPtrW(Wnd, GWLP_WNDPROC)) = PtrUInt(@EdgeWndProc) then
          SetWindowLongPtrW(Wnd, GWLP_WNDPROC, LONG_PTR(orig));
        DropEdge(st);
        Exit(CallWindowProcW(orig, Wnd, Msg, WP, LP));
      end;
  end;
  Result := CallWindowProcW(orig, Wnd, Msg, WP, LP);
end;

{ An entry whose window is gone without our WM_NCDESTROY -- foreign code cut our proc out of the
  chain, so the window died without calling it -- or whose HWND value now names another window
  (handles are reused) must not be used: restoring its saved proc there would install a dead one.
  Such entries are dropped here, without touching any window, before every sweep. }
procedure PruneEdges;
var
  i: Integer;
  st: PEdgeState;
begin
  for i := High(GEdges) downto 0 do
    if i <= High(GEdges) then
    begin
      st := GEdges[i];
      if (not IsWindow(st^.Wnd))
         or (PEdgeState(GetPropW(st^.Wnd, LPCWSTR(PtrUInt(GEdgeAtom)))) <> st) then
      begin
        GEdges[i] := GEdges[High(GEdges)];
        SetLength(GEdges, Length(GEdges) - 1);
        Dispose(st);
      end;
    end;
end;

{ Hook AWnd for AROOT, once. The W calls on purpose: an ANSI subclass of a Unicode window makes
  the system translate its text messages (WM_CHAR, WM_SETTEXT) through the ANSI code page on the
  way through, and an edit would lose every character outside it. }
procedure AdoptEdge(AWnd, ARoot: HWND);
var st: PEdgeState;
begin
  if (AWnd = 0) or (AWnd = ARoot) then Exit;
  if GetWindowThreadProcessId(AWnd, nil) <> GetCurrentThreadId then Exit;   // not ours to subclass
  if GEdgeAtom = 0 then GEdgeAtom := GlobalAddAtomW('TyControls.EdgePassthrough');
  st := EdgeOf(AWnd);
  if st <> nil then
  begin
    st^.Root := ARoot;
    Exit;
  end;
  New(st);
  st^.Wnd := AWnd;
  st^.Root := ARoot;
  st^.OrigProc := WNDPROC(GetWindowLongPtrW(AWnd, GWLP_WNDPROC));
  SetPropW(AWnd, LPCWSTR(PtrUInt(GEdgeAtom)), HANDLE(st));
  SetLength(GEdges, Length(GEdges) + 1);
  GEdges[High(GEdges)] := st;
  SetWindowLongPtrW(AWnd, GWLP_WNDPROC, LONG_PTR(@EdgeWndProc));
end;

{ Take the hook off AWnd. Only from the top of the chain: a proc subclassed above ours holds
  ours as its original, and pulling ours out from under it would cut the chain. A hook that
  cannot come off stays, released (Root 0) -- it answers like the window itself, because the
  hit test asks the form, live, whether its zone is inside the client -- until WM_NCDESTROY. }
procedure ReleaseEdge(st: PEdgeState);
begin
  st^.Root := 0;
  if PtrUInt(GetWindowLongPtrW(st^.Wnd, GWLP_WNDPROC)) = PtrUInt(@EdgeWndProc) then
  begin
    SetWindowLongPtrW(st^.Wnd, GWLP_WNDPROC, LONG_PTR(st^.OrigProc));
    DropEdge(st);
  end;
end;

function EnumAdopt(AWnd: HWND; ARoot: LPARAM): BOOL; stdcall;
begin
  AdoptEdge(AWnd, HWND(ARoot));
  Result := True;
end;

function EnumRelease(AWnd: HWND; AUnused: LPARAM): BOOL; stdcall;
var st: PEdgeState;
begin
  st := EdgeOf(AWnd);
  if st <> nil then ReleaseEdge(st);
  Result := True;
end;

{ Every child of ARoot hooked (it adopts), or every child released (it does not). EnumChildWindows
  walks the descendants, however deep. }
procedure SyncEdges(ARoot: HWND; AAdopt: Boolean);
var i: Integer;
begin
  PruneEdges;
  if AAdopt then
    EnumChildWindows(ARoot, @EnumAdopt, LPARAM(ARoot))
  else
    for i := High(GEdges) downto 0 do   // ReleaseEdge may swap-remove the entry at i
      if (i <= High(GEdges)) and (GEdges[i]^.Root = ARoot) then
        ReleaseEdge(GEdges[i]);
end;

const
  EVENT_OBJECT_CREATE       = $8000;
  EVENT_OBJECT_PARENTCHANGE = $800F;
  WINEVENT_OUTOFCONTEXT     = 0;
  OBJID_WINDOW_ID           = 0;
  CHILDID_SELF_ID           = 0;

type
  TTyWinEventProc = procedure(AHook: THandle; AEvent: DWORD; AWnd: HWND; AObject, AChild: LONG;
    AThread, ATime: DWORD); stdcall;

// user32, XP and later; declared here under their own names so nothing clashes with a Windows
// unit that declares them one day.
function TySetWinEventHook(AMin, AMax: DWORD; AModule: HMODULE; AProc: TTyWinEventProc;
  AProcess, AThread, AFlags: DWORD): THandle; stdcall; external 'user32.dll' name 'SetWinEventHook';
function TyUnhookWinEvent(AHook: THandle): BOOL; stdcall; external 'user32.dll' name 'UnhookWinEvent';

var
  GCreateHook: THandle = 0;
  GParentHook: THandle = 0;

{ A window was created, or got a new parent, on this thread. Out of context: delivered from the
  thread's message loop after the code that made the change has returned -- so after the LCL has
  put its own window proc on a new handle, and ours goes on top of it, like everyone else's. }
procedure EdgeWinEvent(AHook: THandle; AEvent: DWORD; AWnd: HWND; AObject, AChild: LONG;
  AThread, ATime: DWORD); stdcall;
var
  root: HWND;
  rs: PNcState;
  st: PEdgeState;
  adopting: Boolean;
begin
  if (AObject <> OBJID_WINDOW_ID) or (AChild <> CHILDID_SELF_ID) or (AWnd = 0) then Exit;
  if not IsWindow(AWnd) then Exit;
  adopting := False;
  if (GetWindowLongPtrW(AWnd, GWL_STYLE) and WS_CHILD) <> 0 then   // a top-level is no one's child
  begin
    root := GetAncestor(AWnd, GA_ROOT);
    rs := FindState(root);
    adopting := (rs <> nil) and rs^.Adopting;
  end;
  if adopting then
  begin
    AdoptEdge(AWnd, root);
    EnumChildWindows(AWnd, @EnumAdopt, LPARAM(root));   // it may have brought children with it
  end
  else if AEvent = EVENT_OBJECT_PARENTCHANGE then
  begin
    // Moved out of a form that adopts -- into one that does not, or made a top-level window
    // without being recreated: the hooks come off it and everything it carries.
    st := EdgeOf(AWnd);
    if st <> nil then ReleaseEdge(st);
    EnumChildWindows(AWnd, @EnumRelease, 0);
  end;
end;

{ The two hooks are there exactly while some form adopts children: a process without such a
  form (Windows 11, window-frame: system, every form closed) pays nothing for every window it
  creates. }
procedure UpdateEdgeHooks;
var
  i: Integer;
  any: Boolean;
begin
  any := False;
  for i := 0 to High(GStates) do
    if GStates[i]^.Adopting then
    begin
      any := True;
      Break;
    end;
  if any then
  begin
    if GCreateHook = 0 then
      GCreateHook := TySetWinEventHook(EVENT_OBJECT_CREATE, EVENT_OBJECT_CREATE, 0, @EdgeWinEvent,
        GetCurrentProcessId, GetCurrentThreadId, WINEVENT_OUTOFCONTEXT);
    if GParentHook = 0 then
      GParentHook := TySetWinEventHook(EVENT_OBJECT_PARENTCHANGE, EVENT_OBJECT_PARENTCHANGE, 0,
        @EdgeWinEvent, GetCurrentProcessId, GetCurrentThreadId, WINEVENT_OUTOFCONTEXT);
  end
  else
  begin
    if GCreateHook <> 0 then TyUnhookWinEvent(GCreateHook);
    if GParentHook <> 0 then TyUnhookWinEvent(GParentHook);
    GCreateHook := 0;
    GParentHook := 0;
  end;
end;

function TyWin32EdgeHooked(AWnd: HWND): Boolean;
var st: PEdgeState;
begin
  st := EdgeOf(AWnd);
  Result := (st <> nil) and (st^.Root <> 0);
end;

function TyWin32EdgeHookCount: Integer;
var i: Integer;
begin
  PruneEdges;
  Result := 0;
  for i := 0 to High(GEdges) do
    if GEdges[i]^.Root <> 0 then Inc(Result);
end;

function TyWin32EdgeEventsHooked: Boolean;
begin
  Result := (GCreateHook <> 0) and (GParentHook <> 0);
end;

{ ---- the LCL's size of a TTyForm is the visible window (#313) ----------------------------- }

{ The LCL's Width / Height of a form are the window less the frame it works out from the window
  STYLE: TWin32WSCustomForm.SetBounds adds AdjustWindowRectEx(style) and GetWindowSize subtracts
  it. A TTyForm answers WM_NCCALCSIZE itself, so that frame is not its frame -- in the full-client
  model there is none at all, yet WS_CAPTION | WS_THICKFRAME says 16 x 39 at 96 dpi. Measured, on
  the top-only model before #313 as much as on full-client after it: a form designed 420 x 300
  read back 404 x 261, saved and restored at the next start it came up 404 x 261 and 16 x 39
  smaller each time; Width := 800 made it 816 wide. So for a TTyForm both directions go through
  ONE rule instead, TyWin32FormInset: the size the user writes and reads is the VISIBLE window --
  the window less the part of the system's frame nobody sees. Writing is a widgetset class of
  TTyForm's own (TTyWin32WSForm.SetBounds); reading is TWin32WidgetSet.GetWindowSize, which the
  LCL asks from every place it reads a size back (WM_SIZE, WM_MOVE, its client-rect checks) and
  which has no per-class hook, so the widgetset object gets a subclass of it (TTyWin32WidgetSet)
  that answers for TTyForm windows and leaves every other window to the LCL. }

type
  { Same instance size as TWin32WidgetSet (no fields): the widgetset object's class is swapped
    for this one in place (TyWin32RegisterForm). }
  TTyWin32WidgetSet = class(TWin32WidgetSet)
  public
    function GetWindowSize(Handle: HWND; var Width, Height: Integer): Boolean; override;
  end;

  TTyWin32WSForm = class(TWin32WSForm)
  published
    class procedure SetBounds(const AWinControl: TWinControl;
      const ALeft, ATop, AWidth, AHeight: Integer); override;
  end;

type
  TTyAdjustForDpi = function(lpRect: PRect; dwStyle: DWORD; bMenu: BOOL; dwExStyle: DWORD;
    dpi: UINT): BOOL; stdcall;
  TTyDpiForWindow = function(AWnd: HWND): UINT; stdcall;
  TTyThreadDpiContext = function: THandle; stdcall;
  TTyContextsEqual = function(A, B: THandle): BOOL; stdcall;

var
  GDpiApisLoaded: Boolean = False;
  GAdjustForDpi: TTyAdjustForDpi = nil;
  GDpiForWindow: TTyDpiForWindow = nil;
  GThreadDpiContext: TTyThreadDpiContext = nil;
  GContextsEqual: TTyContextsEqual = nil;

procedure LoadDpiApis;
var u: HMODULE;
begin
  if GDpiApisLoaded then Exit;
  GDpiApisLoaded := True;
  u := GetModuleHandle('user32.dll');
  if u = 0 then Exit;
  Pointer(GAdjustForDpi) := GetProcAddress(u, 'AdjustWindowRectExForDpi');
  Pointer(GDpiForWindow) := GetProcAddress(u, 'GetDpiForWindow');
  Pointer(GThreadDpiContext) := GetProcAddress(u, 'GetThreadDpiAwarenessContext');
  Pointer(GContextsEqual) := GetProcAddress(u, 'AreDpiAwarenessContextsEqual');
end;

{ The DPI the LCL itself converts a form's size at (win32int AdjustFormClientToWindowSize): the
  window's own on a per-monitor-v2 thread, else ScreenInfo's -- the system DPI the window is
  framed at for a thread that is not per-monitor aware. }
function FrameDpi(Wnd: HWND): UINT;
const
  DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = THandle(-4);
begin
  if TyWin32TestFrameDpi > 0 then Exit(TyWin32TestFrameDpi);
  LoadDpiApis;
  if Assigned(GThreadDpiContext) and Assigned(GContextsEqual) and Assigned(GDpiForWindow)
     and GContextsEqual(GThreadDpiContext(), DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) then
    Result := GDpiForWindow(Wnd)
  else
    Result := ScreenInfo.PixelsPerInchX;
  if Result = 0 then Result := 96;
end;

{ The frame the system puts around a window of AStyle, per side, at FrameDpi. Scroll bars are not
  frame. }
function FrameOfStyle(Wnd: HWND; AStyle, AExStyle: DWORD): TRect;
var r: Windows.RECT;
begin
  LoadDpiApis;
  AStyle := AStyle and not (WS_VSCROLL or WS_HSCROLL);
  r.Left := 0; r.Top := 0; r.Right := 0; r.Bottom := 0;
  if Assigned(GAdjustForDpi) then
    GAdjustForDpi(@r, AStyle, False, AExStyle, FrameDpi(Wnd))
  else
    AdjustWindowRectEx(@r, AStyle, False, AExStyle);
  Result := Rect(-r.Left, -r.Top, r.Right, r.Bottom);
end;

{ What the visible window leaves out of the window on each side when it is laid out normally
  (not maximized), in the model AModel. Only the top-only model keeps a system frame on the
  window -- left, right and bottom -- and on 10 and 11 only the 1 px line the DWM draws on its
  inner edge is seen (measured on Win10: window 540 x 350, client 524 x 342,
  DWMWA_EXTENDED_FRAME_BOUNDS 526 x 343). On 8 / 8.1 that frame is drawn, opaque, and on Vista /
  7 it is glass (that model is nfmSystemFrame there): seen whole, nothing left out
  (TyOsSizingFrameVisible). Full-client and no-frame have no frame; a fixed window's client is the
  window. }
function ModelNormalInset(Wnd: HWND; AResizable: Boolean; AModel: TTyNcFrameModel): TRect;
var f: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if AResizable and (AModel = nfmTopOnly) and not TyOsSizingFrameVisible then
  begin
    f := FrameOfStyle(Wnd, WS_POPUP or WS_CAPTION or WS_THICKFRAME,
      DWORD(GetWindowLongPtr(Wnd, GWL_EXSTYLE)));
    if f.Left > 1 then Result.Left := f.Left - 1;
    if f.Right > 1 then Result.Right := f.Right - 1;
    if f.Bottom > 1 then Result.Bottom := f.Bottom - 1;
  end;
end;

function InsetSize(const R: TRect): TSize;
begin
  Result.cx := R.Left + R.Right;
  Result.cy := R.Top + R.Bottom;
end;

{ Whether the rule is in force: only while the widgetset object is ours, so that reading and
  writing always agree. An application that installed a widgetset of its own keeps the LCL's rule
  on both sides -- its TTyForms drift as before #313, but consistently. }
function RuleInForce: Boolean;
begin
  Result := (WidgetSet <> nil) and (WidgetSet is TTyWin32WidgetSet);
end;

{ The ONE rule: the window size the LCL's size of the TTyForm window AWnd leaves out. False for
  any other window: not a TTyForm, or an embedded one -- whose window is its size under the LCL's
  own rule, because embedding takes the frame styles off it (TyWin32ApplyEmbedded). }
function TyWin32FormInset(AWnd: HWND; out AInset: TSize): Boolean;
var st: PNcState;
begin
  AInset.cx := 0;
  AInset.cy := 0;
  st := FindState(AWnd);
  if (st = nil) or st^.Inert or ((GetWindowLongPtr(AWnd, GWL_STYLE) and WS_CHILD) <> 0) then
    Exit(False);
  // maximized: the window overhangs the work area, which is what is visible (and the client)
  // (as the window is laid out NOW -- the flags of a maximize can lag a restore by a message)
  if st^.Pinned and not IsIconic(AWnd) then
    AInset := st^.MaxInset
  else
    AInset := InsetSize(st^.NormalInset);
  Result := True;
end;

function TTyWin32WidgetSet.GetWindowSize(Handle: HWND; var Width, Height: Integer): Boolean;
var
  ins: TSize;
  wp: WINDOWPLACEMENT;
  r: Windows.RECT;
begin
  if not TyWin32FormInset(Handle, ins) then
    Exit(inherited GetWindowSize(Handle, Width, Height));
  if IsIconic(Handle) then
  begin
    // minimized: the size it will come back to, as the LCL reads it -- which is the normal
    // layout's, whatever the window was before it went
    wp.length := SizeOf(wp);
    if not GetWindowPlacement(Handle, @wp) then Exit(False);
    r := wp.rcNormalPosition;
    ins := InsetSize(FindState(Handle)^.NormalInset);
  end
  else if not Windows.GetWindowRect(Handle, @r) then
    Exit(False);
  Width := r.Right - r.Left;
  Height := r.Bottom - r.Top;
  // as the LCL does: an empty window has no frame to take off
  if (Width <> 0) and (Height <> 0) then
  begin
    Width := Max(0, Width - ins.cx);
    Height := Max(0, Height - ins.cy);
  end;
  Result := True;
end;

class procedure TTyWin32WSForm.SetBounds(const AWinControl: TWinControl;
  const ALeft, ATop, AWidth, AHeight: Integer);
var
  ins: TSize;
begin
  if (not AWinControl.HandleAllocated) or (not RuleInForce)
     or not TyWin32FormInset(AWinControl.Handle, ins) then
  begin
    // not (yet) ours, or the rule not in force: the LCL's own way, frame from the style -- the
    // window of a form not yet given its frame is still the WS_POPUP the LCL made, with none
    TWin32WSCustomForm.SetBounds(AWinControl, ALeft, ATop, AWidth, AHeight);
    Exit;
  end;
  { The reading's inset while the SYSTEM has the window maximized: a size written to it then (a
    Height := Height - 1 after Aero Snap / Win+Up) keeps it covering the work area -- with the
    normal inset it came out 16 px short, the work area's right and bottom edges showing. Every
    other write is for the window laid out normally, the engine's own maximize and restore
    included (the restore comes while the client is still pinned): the normal inset. }
  if not IsZoomed(AWinControl.Handle) then
    ins := InsetSize(FindState(AWinControl.Handle)^.NormalInset);
  TWin32WSWinControl.SetBounds(AWinControl, ALeft, ATop, AWidth + ins.cx, AHeight + ins.cy);
end;

var
  GFormWSRegistered: Boolean = False;

procedure TyWin32RegisterForm(AClass: TComponentClass);
begin
  if not GFormWSRegistered then
  begin
    GFormWSRegistered := True;
    RegisterWSComponent(AClass, TTyWin32WSForm);
  end;
  { The read side: the LCL's own GetWindowSize, answered for TTyForm windows. Only over the
    widgetset class it was written against -- an application that installed a widgetset of its
    own keeps it, and then RuleInForce keeps the LCL's rule on the writing side too. }
  if (WidgetSet <> nil) and (WidgetSet.ClassType = TWin32WidgetSet)
     and (TTyWin32WidgetSet.InstanceSize = TWin32WidgetSet.InstanceSize) then
    PPointer(WidgetSet)^ := Pointer(TTyWin32WidgetSet);
end;

procedure TyWin32TestSwapWidgetset(AOurs: Boolean);
begin
  if WidgetSet = nil then Exit;
  if AOurs and (WidgetSet.ClassType = TWin32WidgetSet) then
    PPointer(WidgetSet)^ := Pointer(TTyWin32WidgetSet)
  else if (not AOurs) and (WidgetSet.ClassType = TTyWin32WidgetSet) then
    PPointer(WidgetSet)^ := Pointer(TWin32WidgetSet);
end;

function TyWin32FormInsetOf(AForm: TCustomForm): TSize;
begin
  if (AForm = nil) or (not AForm.HandleAllocated) or not TyWin32FormInset(AForm.Handle, Result) then
  begin
    Result.cx := 0;
    Result.cy := 0;
  end;
end;

function TyWin32FormInsetLeftTop(AForm: TCustomForm): TPoint;
var st: PNcState;
begin
  Result := Point(0, 0);
  if (AForm = nil) or (not AForm.HandleAllocated) or not RuleInForce then Exit;
  st := FindState(AForm.Handle);
  if (st <> nil) and not st^.Inert then
    Result := Point(st^.NormalInset.Left, st^.NormalInset.Top);
end;

{ The window of AWnd's normal layout (the restore rect while maximized or minimized, else the
  window rect), moved and resized so that its visible rect stays where it was when the invisible
  frame changes from AOld to ANew. }
procedure KeepVisibleRect(AWnd: HWND; const AOld, ANew: TRect; ALive, AMove: Boolean);
var
  wp: WINDOWPLACEMENT;
  r: Windows.RECT;
  dl, dt: Integer;
begin
  if AMove then
  begin
    dl := ANew.Left - AOld.Left;
    dt := ANew.Top - AOld.Top;
  end
  else
  begin
    dl := 0;
    dt := 0;
  end;
  if ALive then
  begin
    if not GetWindowRect(AWnd, @r) then Exit;
    SetWindowPos(AWnd, 0, r.Left - dl, r.Top - dt,
      (r.Right - r.Left) + (ANew.Left + ANew.Right) - (AOld.Left + AOld.Right),
      (r.Bottom - r.Top) + (ANew.Top + ANew.Bottom) - (AOld.Top + AOld.Bottom),
      SWP_NOZORDER or SWP_NOACTIVATE);
  end
  else
  begin
    wp.length := SizeOf(wp);
    if not GetWindowPlacement(AWnd, @wp) then Exit;
    Dec(wp.rcNormalPosition.Left, dl);
    Dec(wp.rcNormalPosition.Top, dt);
    Inc(wp.rcNormalPosition.Right, (ANew.Left + ANew.Right) - (AOld.Left + AOld.Right) - dl);
    Inc(wp.rcNormalPosition.Bottom, (ANew.Top + ANew.Bottom) - (AOld.Top + AOld.Bottom) - dt);
    wp.flags := 0;
    // keep what it shows now: setting a placement also sets the show state
    if IsIconic(AWnd) then wp.showCmd := SW_SHOWMINNOACTIVE
    else if IsZoomed(AWnd) then wp.showCmd := SW_SHOWMAXIMIZED
    else wp.showCmd := SW_SHOWNOACTIVATE;
    SetWindowPlacement(AWnd, @wp);
  end;
end;

procedure TyWin32ApplyNcResize(AForm: TCustomForm; AResizable: Boolean;
  ABorderZone, ACaptionHeight: Integer; AMaximized, AAllowMaximize: Boolean;
  AModel: TTyNcFrameModel; ACaption, AZoneInClient: Boolean);
var
  Wnd: HWND;
  st: PNcState;
  topLevel, live, forceFrame, zoneInClient: Boolean;
  oldInset, oldWorkArea: TRect;
begin
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  Wnd := AForm.Handle;
  st := FindState(Wnd);
  if st = nil then
  begin
    // First install on this HWND: capture the prior (LCL) proc and route through ours.
    New(st);
    FillChar(st^, SizeOf(st^), 0);
    st^.Wnd := Wnd;
    st^.OrigProc := WNDPROC(GetWindowLongPtr(Wnd, GWLP_WNDPROC));
    SetLength(GStates, Length(GStates) + 1);
    GStates[High(GStates)] := st;
    SetWindowLongPtr(Wnd, GWLP_WNDPROC, LONG_PTR(@NcWndProc));
  end;
  // An embedded form (WS_CHILD) has no edges of its own to let through: it and its children are
  // the HOST's children, adopted by the host.
  topLevel := (GetWindowLongPtr(Wnd, GWL_STYLE) and WS_CHILD) = 0;
  zoneInClient := AZoneInClient and topLevel;
  // A natively resized full-client window already has the right client rectangle.
  // A model switch or a work-area maximize still needs to recalculate the frame.
  forceFrame := not st^.FirstApplyDone or st^.Inert or (AModel <> nfmFullClient) or
    (st^.Model <> AModel) or (st^.Maximized <> AMaximized) or (st^.Resizable <> AResizable) or
    (st^.BorderZone <> ABorderZone) or (st^.CaptionH <> ACaptionHeight) or
    (st^.ZoneInClient <> zoneInClient);
  oldWorkArea := st^.WorkArea;
  st^.Inert := False;   // #314: a form asked for its frame is not embedded (any more)
  // Refresh the live parameters the proc reads (Resizable / zone / caption height / model).
  st^.Resizable := AResizable;
  st^.BorderZone := ABorderZone;
  st^.CaptionH := ACaptionHeight;
  st^.Maximized := AMaximized;
  st^.Model := AModel;
  st^.ZoneInClient := zoneInClient;
  // Hooked while the model puts the zone inside the client, maximized or not (so a maximize /
  // restore does not take every hook off and put it back); a fixed or rolled-up window, or a
  // model with the zone outside, has none.
  st^.Adopting := topLevel and AResizable and (AModel in [nfmFullClient, nfmNoFrame]);
  if AForm.Monitor <> nil then
    st^.WorkArea := AForm.Monitor.WorkareaRect;   // LCL-sourced fallback for the maximized client pin
  { The size the LCL holds is the user's, the visible window (TyWin32FormInset), and Left / Top
    are the window's. A model whose invisible frame differs (top-only against full-client, a
    fixed window against a resizable one) makes the same visible rect a different window: the
    window is moved and resized by the difference, so the visible rect stays where it was --
    the live window when it is laid out normally, else the rect it is restored to (a maximized
    or minimized window). The inset is set first: a WM_SIZE on the way reads it. }
  oldInset := st^.NormalInset;
  st^.NormalInset := ModelNormalInset(Wnd, AResizable, AModel);
  ApplyThickFrame(Wnd, st, AResizable, AAllowMaximize, ACaption, forceFrame or
    not EqualRect(oldInset, st^.NormalInset) or not EqualRect(oldWorkArea, st^.WorkArea));
  if topLevel and RuleInForce and not EqualRect(oldInset, st^.NormalInset) then
  begin
    live := not (IsIconic(Wnd) or IsZoomed(Wnd) or AMaximized or st^.Pinned);
    { Laid out normally: the live window. Maximized or minimized by the system: the rect it is
      restored to. Maximized by the engine: nothing -- its restore sets the LCL's own bounds,
      which go through the new inset anyway. The first apply moves nothing: Left / Top are the
      window's coordinates, as the LCL's window was made at them. }
    if live or ((IsIconic(Wnd) or IsZoomed(Wnd)) and not (AMaximized and not IsZoomed(Wnd))) then
      KeepVisibleRect(Wnd, oldInset, st^.NormalInset, live, st^.FirstApplyDone);
  end;
  st^.FirstApplyDone := True;
  UpdateEdgeHooks;
  SyncEdges(Wnd, st^.Adopting);
end;

procedure TyWin32ApplyEmbedded(AForm: TCustomForm);
const
  FrameStyles = WS_THICKFRAME or WS_CAPTION or WS_SYSMENU or WS_MINIMIZEBOX or WS_MAXIMIZEBOX;
var
  Wnd: HWND;
  st: PNcState;
  style: PtrInt;
  before, after: Windows.RECT;
begin
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  Wnd := AForm.Handle;
  st := FindState(Wnd);
  if st <> nil then
  begin
    // Its children were hooked for a zone of its own, which an embedded form does not have.
    st^.Adopting := False;
    st^.ZoneInClient := False;
    SyncEdges(Wnd, False);
    if PtrUInt(GetWindowLongPtr(Wnd, GWLP_WNDPROC)) = PtrUInt(@NcWndProc) then
    begin
      SetWindowLongPtr(Wnd, GWLP_WNDPROC, LONG_PTR(st^.OrigProc));
      DropState(Wnd);
      TyWin32ReleasePaintBuffer(Wnd);   // painted the way any child window is, from now on
    end
    else
      st^.Inert := True;
    UpdateEdgeHooks;
  end;
  style := GetWindowLongPtr(Wnd, GWL_STYLE);
  if (style and FrameStyles) = 0 then Exit;
  GetClientRect(Wnd, @before);
  SetWindowLongPtr(Wnd, GWL_STYLE, style and not FrameStyles);
  SetWindowPos(Wnd, 0, 0, 0, 0, 0,
    SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  { A frame taken off grows the client inside the same window: put the window back at the bounds
    the LCL gave it, which no frame is added to any more (the LCL would otherwise keep the
    window frame-wide too large until something realigned it). }
  GetClientRect(Wnd, @after);
  if not EqualRect(before, after) then
    SetWindowPos(Wnd, 0, AForm.Left, AForm.Top, AForm.Width, AForm.Height,
      SWP_NOZORDER or SWP_NOACTIVATE);
  InvalidateRect(Wnd, nil, True);
end;

procedure TyWin32RestoreEmbedded(AForm: TCustomForm);
begin
  if (AForm = nil) or not AForm.HandleAllocated then Exit;
  if IsIconic(AForm.Handle) or IsZoomed(AForm.Handle) then
    ShowWindow(AForm.Handle, SW_SHOWNOACTIVATE);
end;

function TyWin32IsChildWindow(AForm: TCustomForm): Boolean;
begin
  Result := (AForm = nil) or not AForm.HandleAllocated
    or ((GetWindowLongPtr(AForm.Handle, GWL_STYLE) and WS_CHILD) <> 0);
end;

function TyWin32NcHooked(AWnd: HWND): Boolean;
var st: PNcState;
begin
  st := FindState(AWnd);
  Result := (st <> nil) and not st^.Inert;
end;

procedure TyWin32BeginTopResize(AForm: TCustomForm);
begin
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  ReleaseCapture;
  SendMessage(AForm.Handle, WM_NCLBUTTONDOWN, HTTOP, 0);
end;

function TyWin32ToggleNativeMaximize(AForm: TCustomForm; ARestoreOnly: Boolean): Boolean;
const
  MaximizeStyles = WS_CAPTION or WS_THICKFRAME or WS_MAXIMIZEBOX;
var
  Wnd: HWND;
  Style: PtrInt;
  Command: WPARAM;
begin
  Result := False;
  if (AForm = nil) or not AForm.HandleAllocated then Exit;
  Wnd := AForm.Handle;
  Style := GetWindowLongPtr(Wnd, GWL_STYLE);
  if not IsWindowVisible(Wnd) or ((Style and WS_CHILD) <> 0) then Exit;
  if IsZoomed(Wnd) then
    Command := SC_RESTORE
  else
  begin
    if ARestoreOnly then Exit;
    if ((Style and WS_POPUP) <> 0) or ((Style and MaximizeStyles) <> MaximizeStyles) then Exit;
    // The engine preserves the saved bounds of a window placed entirely off-screen.
    if Screen.MonitorFromWindow(Wnd, mdNull) = nil then Exit;
    Command := SC_MAXIMIZE;
  end;
  // LCL interprets a modal SC_RESTORE as restoring the application from the taskbar.
  // Give the command to Windows directly for a zoomed dialog; WM_SIZE still reaches LCL.
  if (Command = SC_RESTORE) and (fsModal in AForm.FormState) then
    DefWindowProc(Wnd, WM_SYSCOMMAND, Command, 0)
  else
    SendMessage(Wnd, WM_SYSCOMMAND, Command, 0);
  Result := True;
end;

function TyWin32StartSystemMove(AForm: TCustomForm): Boolean;
begin
  Result := False;
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  // Release LCL's just-set mouse capture, then let the OS run its modal caption-move loop (which
  // includes Aero Snap + the snap preview). The press originated on the title-bar child, but a
  // WM_NCLBUTTONDOWN on the FORM with HTCAPTION starts the standard window drag regardless — the
  // Chrome / VS Code custom-title-bar route. SendMessage blocks until the drag ends, so on return
  // the move is already complete; the caller clears LCL capture and Exits (no manual repositioning).
  ReleaseCapture;
  SendMessage(AForm.Handle, WM_NCLBUTTONDOWN, HTCAPTION, 0);
  Result := True;
end;

procedure TyWin32SetNoActivate(AForm: TCustomForm; ANoActivate: Boolean);
var
  exStyle: PtrInt;
begin
  if AForm = nil then Exit;
  if not AForm.HandleAllocated then AForm.HandleNeeded;
  exStyle := GetWindowLongPtr(AForm.Handle, GWL_EXSTYLE);
  if ANoActivate then
    exStyle := exStyle or WS_EX_NOACTIVATE
  else
    exStyle := exStyle and not WS_EX_NOACTIVATE;
  SetWindowLongPtr(AForm.Handle, GWL_EXSTYLE, exStyle);
end;

const
  CFS_POINT = 2;   // IMM composition-form style: absolute point (not in FPC's Windows unit)
type
  TTyImeCompForm = record
    dwStyle: LongWord;
    ptCurrentPos: TPoint;
    rcArea: TRect;
  end;
// IMM32 imports (absent from FPC's Windows unit).
function ImmGetContext(AWnd: THandle): THandle; stdcall;
  external 'imm32.dll' name 'ImmGetContext';
function ImmReleaseContext(AWnd, AImc: THandle): LongBool; stdcall;
  external 'imm32.dll' name 'ImmReleaseContext';
function ImmSetCompositionWindow(AImc: THandle; ACompForm: Pointer): LongBool; stdcall;
  external 'imm32.dll' name 'ImmSetCompositionWindow';

procedure TyWin32SetImeCaretPos(AControl: TWinControl; AClientX, AClientY: Integer);
var
  imc: THandle;
  cf: TTyImeCompForm;
begin
  if (AControl = nil) or not AControl.HandleAllocated then Exit;
  imc := ImmGetContext(AControl.Handle);
  if imc = 0 then Exit;
  try
    FillChar(cf, SizeOf(cf), 0);
    cf.dwStyle := CFS_POINT;
    cf.ptCurrentPos.X := AClientX;
    cf.ptCurrentPos.Y := AClientY;
    ImmSetCompositionWindow(imc, @cf);
  finally
    ImmReleaseContext(AControl.Handle, imc);
  end;
end;

procedure FinalizeEdges;
var i: Integer;
begin
  if GCreateHook <> 0 then TyUnhookWinEvent(GCreateHook);
  if GParentHook <> 0 then TyUnhookWinEvent(GParentHook);
  GCreateHook := 0;
  GParentHook := 0;
  // a window still up while the unit goes: no proc of ours left on top of it
  for i := High(GEdges) downto 0 do
    if i <= High(GEdges) then ReleaseEdge(GEdges[i]);
  // Global atoms outlive the process; the one reference taken is given back -- unless a hook
  // that could not come off still finds its state through it.
  if (GEdgeAtom <> 0) and (Length(GEdges) = 0) then
  begin
    GlobalDeleteAtom(GEdgeAtom);
    GEdgeAtom := 0;
  end;
end;

finalization
  FinalizeEdges;
{$ENDIF}

end.
