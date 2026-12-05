unit tyControls.Gtk2WS;
{$mode objfpc}{$H+}

{ GTK2-only widgetset helpers. The whole unit is gated on {$IFDEF LCLGTK2}: on every other build it
  is an EMPTY unit (no code, no cross-platform stubs) -- tyControls.PlatformWS references these
  functions only from inside its own {$IFDEF LCLGTK2}, so nothing off GTK2 ever names them.

  1. WM-driven window move (TyGtk2StartSystemMove): a borderless TForm dragged by writing Left/Top is
     repositioned with gtk_window_move(), which the WM clamps to the whole-X-screen bounding box --
     on a multi-monitor layout that is not bottom-aligned, the lower monitor's bottom is a hard
     floor. gtk_window_begin_move_drag() hands the move to the WM.

  2. Input method (TyGtk2InstallIme): stock LCL ships NO working GTK2 IME (its commit/preedit
     delivery hides behind an undefined WITH_GTK2_IM define), so composed CJK never reaches a control.
     We attach our OWN GtkIMContext: a key snooper feeds key events to it BEFORE LCL's widgets see
     them, and the context's 'commit' signal hands the FULL committed UTF-8 to the control (also
     dodging the TUTF8Char/String[7] truncation). Focus is driven from the control's DoEnter/DoExit.

  3. The resize ring around a borderless form's client (TyGtk2SetResizeRing, #304), at the end. }

interface

{$IFDEF LCLGTK2}
uses Classes, Types, Forms, Controls, tyControls.Types;   // Classes: TNotifyEvent; Types: TRect; tyControls.Types: TTyImeCommitEvent / TTyImeCaretQuery

{ Begin a WM-driven interactive move of AForm's window (call from a mouse-DOWN handler while the
  button is held). Returns True if the system move started -- then the caller must NOT do its own
  per-move repositioning. }
function TyGtk2StartSystemMove(AForm: TCustomForm): Boolean;

{ Attach our own GtkIMContext to AControl so it receives FULL composed CJK commits via AOnCommit.
  ACaretQuery (may be nil) returns the caret rect (client device px) placing the candidate window.
  Returns an opaque handle to free with the control's normal teardown, or nil on failure. }
function TyGtk2InstallIme(AControl: TWinControl; AOnCommit: TTyImeCommitEvent;
  ACaretQuery: TTyImeCaretQuery): TObject;

{ Tell a TyGtk2InstallIme handle the control gained/lost focus (drive from DoEnter/DoExit). The IM
  only composes while focused. Safe on nil / non-hook handles. }
procedure TyGtk2ImeSetFocus(AHandle: TObject; AFocused: Boolean);

{ #304: the resize ring of a borderless top-level form -- see TySetResizeEdges in
  tyControls.PlatformWS for the contract. }
function TyGtk2SetResizeRing(AForm: TCustomForm; AZone: Integer;
  AOnMouse: TTyEdgeMouseEvent): TTyEdgeZoneMode;
{$ENDIF}

implementation

{$IFDEF LCLGTK2}
uses gtk2, gdk2, glib2, Gtk2Proc,   // Gtk2Proc: GetControlWindow (the control's client GdkWindow)
  Graphics,                         // the resize ring is painted the form's Color
  tyControls.PlatformWS;            // TyEdgePressResizesInForm -- implementation-section cycle, legal

function TyGtk2StartSystemMove(AForm: TCustomForm): Boolean;
var
  W, Top: PGtkWidget;
  P: TPoint;
begin
  Result := False;
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  { A MODAL dialog can't be moved by the WM's interactive move on GTK2 -- decline it so the caller
    falls back to its manual per-move drag (a plain gtk_window_move). PROVEN on a real GTK2 session:
    the modal grab (gtk_window_set_modal) is NOT the blocker -- dropping it makes the WM re-lit the
    dimmed parent, yet begin_move_drag STILL won't move the dialog. The real block is the window
    manager's transient/dialog policy: a WM that manages modal dialogs (dims the parent, centres and
    animates the dialog) refuses _NET_WM_MOVERESIZE for its managed dialog. gtk_window_move is a direct
    configure the WM does honour (it merely animates it on such a compositor). Defeating the WM policy
    would mean stripping the dialog's transient_for/type-hint -- fighting LCL's transient wiring, the
    same dead end as the GTK3/Wayland dialog drag; not worth it. Non-modal top-levels are not managed
    this way and keep the real-time WM move below. }
  if fsModal in AForm.FormState then Exit;
  W := {%H-}PGtkWidget(AForm.Handle);
  if W = nil then Exit;
  Top := gtk_widget_get_toplevel(W);
  if (Top = nil) or not GTK_IS_WINDOW(Top) then Exit;
  P := Mouse.CursorPos;   // LCL screen coords == X11 root-window coords
  gtk_window_begin_move_drag(GTK_WINDOW(Top), 1, P.X, P.Y, gtk_get_current_event_time());
  Result := True;
end;

type
  TTyGtkImeHook = class
  private
    FIM: PGtkIMContext;
    FWidget: PGtkWidget;
    FOnCommit: TTyImeCommitEvent;
    FCaretQuery: TTyImeCaretQuery;
    FSnooperID: guint;
    FFocused: Boolean;
    function ToplevelWin: PGdkWindow;   // the form's window (what the IM anchors to)
    procedure UpdateCursorLocation;
  public
    constructor Create(AWidget: PGtkWidget; AOnCommit: TTyImeCommitEvent; ACaretQuery: TTyImeCaretQuery);
    destructor Destroy; override;
    procedure SetFocused(AFocused: Boolean);
    procedure DoCommit(const S: string);
    function FilterKey(event: PGdkEventKey): Boolean;
  end;

{ GTK 'commit' signal: void commit(GtkIMContext*, gchar* str, gpointer data). }
procedure TyGtkImeCommitCB(context: PGtkIMContext; str: PgChar; data: gpointer); cdecl;
begin
  if (data <> nil) and (str <> nil) then
    TTyGtkImeHook(data).DoCommit(PChar(str));   // PChar -> string (auto-converts the UTF-8 bytes)
end;

{ Process-wide key snooper: see every key BEFORE widget dispatch. Only the FOCUSED control's hook
  acts; if its IM consumes the key, return nonzero so LCL never processes it. }
function TyGtkImeSnoop(grab_widget: PGtkWidget; event: PGdkEventKey; data: gpointer): gint; cdecl;
begin
  Result := 0;
  if (data <> nil) and TTyGtkImeHook(data).FilterKey(event) then
    Result := 1;
end;

constructor TTyGtkImeHook.Create(AWidget: PGtkWidget; AOnCommit: TTyImeCommitEvent; ACaretQuery: TTyImeCaretQuery);
begin
  inherited Create;
  FWidget := AWidget;
  FOnCommit := AOnCommit;
  FCaretQuery := ACaretQuery;
  FIM := gtk_im_multicontext_new;
  if ToplevelWin <> nil then
    gtk_im_context_set_client_window(FIM, ToplevelWin);
  g_signal_connect(FIM, 'commit', TGCallback(@TyGtkImeCommitCB), Self);
  FSnooperID := gtk_key_snooper_install(@TyGtkImeSnoop, Self);
end;

destructor TTyGtkImeHook.Destroy;
begin
  if FSnooperID <> 0 then
    gtk_key_snooper_remove(FSnooperID);
  if FIM <> nil then
  begin
    if FFocused then
      gtk_im_context_focus_out(FIM);
    g_object_unref(FIM);
  end;
  inherited Destroy;
end;

function TTyGtkImeHook.ToplevelWin: PGdkWindow;
var top: PGtkWidget;
begin
  // fcitx/ibus anchor the cursor location to the TOPLEVEL (form) window, not the control's window,
  // so that is what we set as the IM client window and translate the caret into.
  Result := nil;
  if FWidget = nil then Exit;
  top := gtk_widget_get_toplevel(FWidget);
  if top <> nil then
    Result := GetControlWindow(top);
end;

function TTyGtkImeHook.FilterKey(event: PGdkEventKey): Boolean;
begin
  Result := False;
  if (not FFocused) or (FIM = nil) then Exit;
  // GTK is a PUSH model (unlike Qt's pull/inputMethodQuery): re-push the caret location on every key
  // so the candidate window tracks the caret across commits, not just at focus-in.
  UpdateCursorLocation;
  // gtk_im_context_filter_keypress returns gboolean (Boolean32 in this binding) -- assign directly,
  // do NOT compare to 0 (Boolean32 vs integer won't compile).
  Result := gtk_im_context_filter_keypress(FIM, event);
end;

procedure TTyGtkImeHook.DoCommit(const S: string);
begin
  if Assigned(FOnCommit) and (S <> '') then
    FOnCommit(S);
end;

procedure TTyGtkImeHook.UpdateCursorLocation;
var
  r: TRect;
  area: TGdkRectangle;
  top: PGtkWidget;
  ax, ay: gint;
  ok: Boolean;
begin
  if (FIM = nil) or (not Assigned(FCaretQuery)) or (FWidget = nil) then Exit;
  r := FCaretQuery();   // caret rect in the control's CLIENT coords
  top := gtk_widget_get_toplevel(FWidget);
  if top = nil then Exit;
  // Map the caret point from the control's coords into the TOPLEVEL widget's coords -- this adds the
  // control's offset within the form even when GetControlWindow gives the SAME (shared) window for
  // both (ctrlOrigin==topOrigin, so a window-origin diff was 0). set_client_window is the toplevel.
  ax := 0; ay := 0;
  ok := gtk_widget_translate_coordinates(FWidget, top, r.Left, r.Top, @ax, @ay);
  if not ok then Exit;
  area.x := ax;
  area.y := ay;
  area.width := r.Right - r.Left;
  area.height := r.Bottom - r.Top;
  gtk_im_context_set_cursor_location(FIM, @area);
end;

procedure TTyGtkImeHook.SetFocused(AFocused: Boolean);
begin
  if (FFocused = AFocused) or (FIM = nil) then Exit;
  FFocused := AFocused;
  if AFocused then
  begin
    // (re)bind the client window now that the widget is realized, then focus + place the candidate.
    if ToplevelWin <> nil then
      gtk_im_context_set_client_window(FIM, ToplevelWin);
    gtk_im_context_focus_in(FIM);
    UpdateCursorLocation;
  end
  else
    gtk_im_context_focus_out(FIM);
end;

function TyGtk2InstallIme(AControl: TWinControl; AOnCommit: TTyImeCommitEvent;
  ACaretQuery: TTyImeCaretQuery): TObject;
var
  W: PGtkWidget;
begin
  Result := nil;
  if (AControl = nil) or (not AControl.HandleAllocated) or (not Assigned(AOnCommit)) then Exit;
  W := {%H-}PGtkWidget(AControl.Handle);
  if W = nil then Exit;
  Result := TTyGtkImeHook.Create(W, AOnCommit, ACaretQuery);
end;

procedure TyGtk2ImeSetFocus(AHandle: TObject; AFocused: Boolean);
begin
  if AHandle is TTyGtkImeHook then
    TTyGtkImeHook(AHandle).SetFocused(AFocused);
end;

{ ---- the resize ring (#304) ------------------------------------------------------------------

  LCL-GTK2 builds a form as GtkWindow -> GtkVBox -> GtkScrolledWindow -> GtkLayout, the layout
  being the client every child sits in. The window's container border width insets that whole
  chain, so the client shrinks inside the window as it would inside a native frame and LCL hears
  of it through the client's own size-allocate. The band left over belongs to the GtkWindow's own
  GdkWindow, where LCL has no mouse handlers and, the window being app-paintable, nobody paints:
  both are done here.
  LCL-GTK2 keeps a form's Width / Height the size of its client (FormClientRectFix, the way it
  keeps a menu bar out of them), so the window grows by the ring rather than the client shrinking:
  the ring sits around the size the form was given, as a native frame does on this widgetset. }

const
  TyRingDataKey = 'tycontrols-resize-ring';

type
  TTyGtk2Ring = class
    Form: TCustomForm;
    Win: PGtkWidget;
    Zone: Integer;
    OnMouse: TTyEdgeMouseEvent;
    Signals: array[0..1] of gulong;
    Dragging: Boolean;           // the form's own resize is under way (no WM resize)
    CursorEdges: TTyWindowEdges; // what the window's cursor shows now
    HasCursor: Boolean;
    procedure SetCursorFor(AEdges: TTyWindowEdges);
    function Ask(AKind: TTyEdgeMouse; AX, AY, ARootX, ARootY: Double): TTyWindowEdges;
  end;

function RingCursorType(AEdges: TTyWindowEdges): TGdkCursorType;
begin
  if AEdges = [tweLeft, tweTop] then Result := GDK_TOP_LEFT_CORNER
  else if AEdges = [tweRight, tweTop] then Result := GDK_TOP_RIGHT_CORNER
  else if AEdges = [tweLeft, tweBottom] then Result := GDK_BOTTOM_LEFT_CORNER
  else if AEdges = [tweRight, tweBottom] then Result := GDK_BOTTOM_RIGHT_CORNER
  else if AEdges = [tweLeft] then Result := GDK_LEFT_SIDE
  else if AEdges = [tweRight] then Result := GDK_RIGHT_SIDE
  else if AEdges = [tweTop] then Result := GDK_TOP_SIDE
  else Result := GDK_BOTTOM_SIDE;
end;

function RingWindowEdge(AEdges: TTyWindowEdges): TGdkWindowEdge;
begin
  if AEdges = [tweLeft, tweTop] then Result := GDK_WINDOW_EDGE_NORTH_WEST
  else if AEdges = [tweRight, tweTop] then Result := GDK_WINDOW_EDGE_NORTH_EAST
  else if AEdges = [tweLeft, tweBottom] then Result := GDK_WINDOW_EDGE_SOUTH_WEST
  else if AEdges = [tweRight, tweBottom] then Result := GDK_WINDOW_EDGE_SOUTH_EAST
  else if AEdges = [tweLeft] then Result := GDK_WINDOW_EDGE_WEST
  else if AEdges = [tweRight] then Result := GDK_WINDOW_EDGE_EAST
  else if AEdges = [tweTop] then Result := GDK_WINDOW_EDGE_NORTH
  else Result := GDK_WINDOW_EDGE_SOUTH;
end;

procedure TTyGtk2Ring.SetCursorFor(AEdges: TTyWindowEdges);
var cur: PGdkCursor;
begin
  if (Win = nil) or (Win^.window = nil) then Exit;
  if (AEdges = CursorEdges) and (HasCursor = (AEdges <> [])) then Exit;
  CursorEdges := AEdges;
  HasCursor := AEdges <> [];
  if HasCursor then
  begin
    cur := gdk_cursor_new(RingCursorType(AEdges));
    gdk_window_set_cursor(Win^.window, cur);
    gdk_cursor_unref(cur);
  end
  else
    { nil: the window's children take their own cursor back -- one that sets none inherits
      this window's, and would show a resize cursor over the whole client }
    gdk_window_set_cursor(Win^.window, nil);
end;

function TTyGtk2Ring.Ask(AKind: TTyEdgeMouse; AX, AY, ARootX, ARootY: Double): TTyWindowEdges;
begin
  Result := [];
  if Assigned(OnMouse) then
    Result := OnMouse(AKind, Point(Trunc(AX), Trunc(AY)), Point(Trunc(ARootX), Trunc(ARootY)),
      Size(Win^.allocation.width, Win^.allocation.height));
end;

{ The ring is the window's own background: the X server fills it in wherever the window is
  exposed and no child covers it, so it needs no paint of ours -- LCL handles the window's expose
  itself, and an expose-event handler connected after LCL's is never reached. }
procedure ApplyBackground(ARing: TTyGtk2Ring);
var
  c: TGdkColor;
  rgb: TColor;
begin
  if (ARing.Win^.window = nil) or (ARing.Zone <= 0) then Exit;
  rgb := ARing.Form.GetRGBColorResolvingParent;   // clDefault: the colour the form paints with
  c.pixel := 0;
  c.red := Red(rgb) * 257;
  c.green := Green(rgb) * 257;
  c.blue := Blue(rgb) * 257;
  gdk_rgb_find_color(gdk_drawable_get_colormap(ARing.Win^.window), @c);
  gdk_window_set_background(ARing.Win^.window, @c);
  gdk_window_invalidate_rect(ARing.Win^.window, nil, False);
end;

procedure TyRingRealize(widget: PGtkWidget; data: gpointer); cdecl;
begin
  if data <> nil then ApplyBackground(TTyGtk2Ring(data));
end;

{ Connected to the generic 'event' signal, which GTK emits before the per-type ones, so a
  handler LCL keeps on those cannot take the pointer on the ring first. }
function TyRingEvent(widget: PGtkWidget; event: PGdkEvent; data: gpointer): gboolean; cdecl;
var
  ring: TTyGtk2Ring;
  edges: TTyWindowEdges;
begin
  Result := False;
  ring := TTyGtk2Ring(data);
  if (ring = nil) or (ring.Zone <= 0) or (event^.any.window <> widget^.window) then Exit;
  case event^._type of
    GDK_MOTION_NOTIFY:
      with event^.motion do
        if ring.Dragging then
        begin
          ring.Ask(emDrag, x, y, x_root, y_root);
          Result := True;
        end
        else
        begin
          edges := ring.Ask(emHover, x, y, x_root, y_root);
          ring.SetCursorFor(edges);
          Result := edges <> [];
        end;
    GDK_LEAVE_NOTIFY:
      { Into a child (the client, detail INFERIOR) or out of the window: the ring's cursor ends. }
      if not ring.Dragging then ring.SetCursorFor([]);
    GDK_BUTTON_PRESS, GDK_2BUTTON_PRESS, GDK_3BUTTON_PRESS:
      with event^.button do
      begin
        if button <> 1 then Exit;
        edges := ring.Ask(emHover, x, y, x_root, y_root);
        if edges = [] then Exit;
        Result := True;
        if _type <> GDK_BUTTON_PRESS then Exit;   // the rest of a double click: the first began it
        { The window manager's own resize, as for the title-bar move (TyGtk2StartSystemMove) --
          except for a modal dialog, which a WM that manages dialogs will not move or resize
          interactively: the form resizes that one itself, through the press's implicit pointer
          grab on this window. }
        if not TyEdgePressResizesInForm(ring.Form.FormState) then
          gtk_window_begin_resize_drag(GTK_WINDOW(widget), RingWindowEdge(edges), 1,
            Trunc(x_root), Trunc(y_root), time)
        else
        begin
          ring.Ask(emPress, x, y, x_root, y_root);
          ring.Dragging := True;
        end;
      end;
    GDK_BUTTON_RELEASE:
      with event^.button do
        if ring.Dragging and (button = 1) then
        begin
          ring.Dragging := False;
          ring.Ask(emRelease, x, y, x_root, y_root);
          Result := True;
        end;
  end;
end;

{ The window's border width, with the window grown or shrunk by the change so the client keeps
  its size -- LCL-GTK2 measures the ring as the window's allocation less the client's
  (FormClientRectFix) and would otherwise keep the old difference: a ring taken off for a
  maximize would leave the window 2 * zone larger than the work area. Laid out NOW, not on GTK's
  next resize pass, so the form finds its client where it asked for it. }
procedure SetBorder(AWin: PGtkWidget; AOld, ANew: Integer);
var a: TGtkAllocation;
begin
  gtk_container_set_border_width(GTK_CONTAINER(AWin), ANew);
  a := AWin^.allocation;
  if (a.width <= 1) or (a.height <= 1) then Exit;   // not sized yet: LCL sizes it around the client
  Inc(a.width, 2 * (ANew - AOld));
  Inc(a.height, 2 * (ANew - AOld));
  gtk_window_resize(GTK_WINDOW(AWin), a.width, a.height);
  gtk_widget_size_allocate(AWin, @a);
end;

procedure RemoveRing(ARing: TTyGtk2Ring);
var i: Integer;
begin
  for i := Low(ARing.Signals) to High(ARing.Signals) do
    if ARing.Signals[i] <> 0 then
      g_signal_handler_disconnect(ARing.Win, ARing.Signals[i]);
  if ARing.HasCursor then ARing.SetCursorFor([]);
  g_object_set_data(PGObject(ARing.Win), TyRingDataKey, nil);
  SetBorder(ARing.Win, ARing.Zone, 0);
  gtk_widget_queue_draw(ARing.Win);
  ARing.Free;
end;

function TyGtk2SetResizeRing(AForm: TCustomForm; AZone: Integer;
  AOnMouse: TTyEdgeMouseEvent): TTyEdgeZoneMode;
const
  RingEvents = GDK_POINTER_MOTION_MASK or GDK_BUTTON_PRESS_MASK or GDK_BUTTON_RELEASE_MASK
    or GDK_LEAVE_NOTIFY_MASK;
var
  W: PGtkWidget;
  ring: TTyGtk2Ring;
begin
  if AZone <= 0 then Result := ezmOutsideClient else Result := ezmNone;
  if (AForm = nil) or not AForm.HandleAllocated then Exit;
  W := {%H-}PGtkWidget(AForm.Handle);
  { Only a form that is its own top-level window: one docked as a child (the IDE's docked
    designer) is a GtkHBox, and its edges are its parent's business. }
  if (W = nil) or not GTK_IS_WINDOW(W) then Exit;
  ring := TTyGtk2Ring(g_object_get_data(PGObject(W), TyRingDataKey));
  if AZone <= 0 then
  begin
    if ring <> nil then RemoveRing(ring);
    Exit;
  end;
  if ring = nil then
  begin
    ring := TTyGtk2Ring.Create;
    ring.Form := AForm;
    ring.Win := W;
    g_object_set_data(PGObject(W), TyRingDataKey, ring);
    gtk_widget_add_events(W, RingEvents);
    if W^.window <> nil then
      gdk_window_set_events(W^.window, gdk_window_get_events(W^.window) or RingEvents);
    ring.Signals[0] := g_signal_connect(W, 'event', TGCallback(@TyRingEvent), ring);
    ring.Signals[1] := g_signal_connect_after(W, 'realize', TGCallback(@TyRingRealize), ring);
  end;
  ring.OnMouse := AOnMouse;
  if ring.Zone <> AZone then
  begin
    SetBorder(W, ring.Zone, AZone);
    ring.Zone := AZone;
  end;
  ApplyBackground(ring);   // the ring in the form's Color as it is now
  Result := ezmOutsideClient;
end;
{$ENDIF}

end.
