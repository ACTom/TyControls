unit tyControls.Gtk3WS;
{$mode objfpc}{$H+}

{ GTK3-only widgetset helpers. The whole unit is gated on {$IFDEF LCLGTK3}: on every other build it
  is an EMPTY unit (no code, no cross-platform stubs) -- tyControls.PlatformWS references these
  functions only from inside its own {$IFDEF LCLGTK3}, so nothing off GTK3 ever names them.

  This is deliberately NOT a copy of the GTK2 helpers -- only the facilities that are both needed
  and portable to GTK3 are here (WM-driven moves and resizes, Wayland popups, and the IME
  take-commit read). The library's GTK3 dependency has three tiers, and only one moves: (1) the
  LCL's cross-platform API; (2) GTK3's frozen native C entry points; (3) LCL-GTK3's INTERNAL classes,
  reached in exactly ONE place (Gtk3NativeWidget) -- so an upstream change is a one-function repair. }

interface

{$IFDEF LCLGTK3}
uses Classes, Types, Forms, Controls, tyControls.Types;   // Classes: TNotifyEvent; tyControls.Types: TRect / TTyPopupAnchorMode / IME types

{ Begin a WM-driven interactive move of AForm's window (mouse-DOWN, button held). Returns True when
  the system move started -- the caller must NOT then reposition by hand. }
function TyGtk3StartSystemMove(AForm: TCustomForm): Boolean;

{ Input-only resize edges over the client of a top-level window (#304). A press there is the
  window manager's resize, or a modal form's own through AOnMouse (#325). }
function TyGtk3SetResizeEdges(AForm: TCustomForm; AZone: Integer;
  AOnMouse: TTyEdgeMouseEvent): TTyEdgeZoneMode;

{ #325. Tell the window manager the smallest AForm's window may be resized to (AHas), or that
  there is no such size (not AHas). LCL-GTK3 gives a borderless form no geometry hint of its own. }
procedure TyGtk3SetMinSize(AForm: TCustomForm; AHas: Boolean; const ASize: TSize);

{ True when this GTK3 build is running under a Wayland compositor. Wayland forbids a client from
  placing its own top-levels and has no shape extension, so popups must be positioned by the
  compositor and cut to square corners. }
function TyGtk3IsWayland: Boolean;

{ The FULL input-method commit the GTK3 backend just delivered, when the string the control got
  through UTF8KeyPress was a truncated (TUTF8Char = String[7]) copy of it; '' otherwise. LCL-GTK3's
  IM leaves the whole composed string in TGtk3WidgetSet.IMCommitStr; the control reads it here. }
function TyGtk3TakeImeCommit(const ATruncated: string): string;

{ Anchor APopup under AAnchor (drop below) via gdk_window_move_to_rect, so the compositor places it
  by the anchor. Call BEFORE Show. }
procedure TyGtk3MakePopup(APopup: TCustomForm; AAnchor: TControl);

{ The core the AAnchor overload builds on: anchor APopup to AParent's GdkWindow at an anchor rect
  ALREADY in AParent's client coords (never screen coords, which Wayland refuses). AMode picks
  drop-below vs fly-out-to-a-side. }
procedure TyGtk3MakePopupRect(APopup, AParent: TCustomForm; const AAnchorInParent: TRect;
  AMode: TTyPopupAnchorMode = pamBelow);

{ Drop the grab a mapped popup left behind (on hide) -- an idle-time Hide has no input event to
  release it, so the pointer stays captured by the vanished surface. }
procedure TyGtk3ReleasePopupGrab(APopup: TCustomForm);

{ Seat-grab APopup and dismiss (AOnDismiss) on a button-press outside its widget tree -- exactly how
  LCL's GtkMenu dismisses. AGroupId keeps a menu cascade's sibling levels "inside"; ASeatGrab adds
  the compositor grab (a menu passes False and rides LCL's own gtk_grab); AExcludeCtl (a menu bar)
  is treated as "inside" so clicking it switches menus instead of dismissing. }
procedure TyGtk3GrabPopup(APopup: TCustomForm; AOnDismiss: TNotifyEvent; AGroupId: Pointer = nil;
  ASeatGrab: Boolean = True; AExcludeCtl: TWinControl = nil);
{$ENDIF}

implementation

{$IFDEF LCLGTK3}
uses
  SysUtils, Math, LCLMessageGlue, LazGtk3, LazGdk3, LazGLib2, LazGObject2, gtk3int, gtk3procs, gtk3widgets,
  tyControls.PlatformWS;   // TyEdgePressResizesInForm -- implementation-section cycle, legal

{ The native GtkWidget behind an LCL handle. This is the whole of tier 3: under GTK3 the Handle is a
  TGtk3Widget INSTANCE that owns the widget, so a raw cast would read an object header as a widget. }
function Gtk3NativeWidget(AControl: TWinControl): PGtkWidget;
begin
  Result := nil;
  if (AControl = nil) or (not AControl.HandleAllocated) then Exit;
  Result := TGtk3Widget(AControl.Handle).Widget;
end;

{ TGtk3WidgetSet.IsWayland and .IMCommitStr exist only from Lazarus 4.99 (trunk) on; tycontrols.lpk
  defines TY_LCL_FROM_4_99 there (#82), and every released Lazarus takes the other branch. }
function TyGtk3IsWayland: Boolean;
{$IFNDEF TY_LCL_FROM_4_99}
var
  d: PGdkDisplay;
{$ENDIF}
begin
  {$IFDEF TY_LCL_FROM_4_99}
  { The backend already knows, and it is the same answer its own window-creation code branches on. }
  Result := (GTK3WidgetSet <> nil) and GTK3WidgetSet.IsWayland;
  {$ELSE}
  { A released backend does not say, so ask GDK what the trunk backend asks: under Wayland the
    default display is a GdkWaylandDisplay. }
  d := gdk_display_get_default;
  Result := (d <> nil)
    and (CompareText(g_type_name(PGTypeInstance(d)^.g_class^.g_type), 'GdkWaylandDisplay') = 0);
  {$ENDIF}
end;

function TyGtk3StartSystemMove(AForm: TCustomForm): Boolean;
var
  W, Top: PGtkWidget;
  P: TPoint;
begin
  { Hand the drag to the window manager instead of writing Left/Top per mouse-move, which the WM
    clamps to the whole-screen bounding box. }
  Result := False;
  W := Gtk3NativeWidget(AForm);
  if W = nil then Exit;
  Top := gtk_widget_get_toplevel(W);
  if (Top = nil) or (not Gtk3IsGtkWindow(PGObject(Top))) then Exit;
  { NOTE: a GTK_WINDOW_POPUP passes Gtk3IsGtkWindow too, and a modal dialog is mapped as an
    unmovable xdg_popup -- which is why dialogs cannot be dragged on Wayland (an LCL-GTK3 limitation,
    documented in the README). Guarding on the window type stopped the MAIN window dragging too. }
  P := Mouse.CursorPos;   // LCL screen coords == root-window coords
  gtk_window_begin_move_drag(PGtkWindow(Top), 1, P.X, P.Y, gtk_get_current_event_time());
  Result := True;
end;

{ #304. LCL-GTK3 sizes the GtkWindow by the form's Width / Height. An inset
  would cost client space. Put input-only GDK windows over the eight edges
  instead. They have cursors and receive presses but never paint or change
  the allocation of the children. GTK keeps a drag started in a child there. }
type
  TGtkEdge = GDK_WINDOW_EDGE_NORTH_WEST..GDK_WINDOW_EDGE_SOUTH_EAST;
  TTyGtk3Edges = class
    Form: TCustomForm;
    ConfigureId: gulong;
    Zone: Integer;
    Windows: array[TGtkEdge] of PGdkWindow;
    OnMouse: TTyEdgeMouseEvent;
    Dragging: Boolean;   // #325: the form's own resize is under way (no window manager resize)
    procedure Layout(Host: PGtkWidget);
    procedure Clear(Host: PGtkWidget);
    function Ask(Host: PGtkWidget; AKind: TTyEdgeMouse; AEdge: PGdkWindow;
      AX, AY, ARootX, ARootY: gdouble): TTyWindowEdges;
  end;

const
  EdgeDataKey = 'tycontrols-resize-edges';
  MinSizeDataKey = 'tycontrols-min-size';   // #325: a minimum size of ours is on the window
  EdgeCursors: array[TGtkEdge] of TGdkCursorType = (
    GDK_TOP_LEFT_CORNER, GDK_TOP_SIDE, GDK_TOP_RIGHT_CORNER,
    GDK_LEFT_SIDE, GDK_RIGHT_SIDE,
    GDK_BOTTOM_LEFT_CORNER, GDK_BOTTOM_SIDE, GDK_BOTTOM_RIGHT_CORNER);

procedure TTyGtk3Edges.Layout(Host: PGtkWidget);
var
  Top: PGtkWidget;
  Parent: PGdkWindow;
  W, H, L, R, T, B: Integer;

  procedure Place(Edge: TGtkEdge; X1, Y1, X2, Y2: Integer);
  var
    Attr: TGdkWindowAttr;
  begin
    if (X1 >= X2) or (Y1 >= Y2) then
    begin
      if Windows[Edge] <> nil then gdk_window_hide(Windows[Edge]);
      Exit;
    end;
    if Windows[Edge] = nil then
    begin
      Attr := Default(TGdkWindowAttr);
      Attr.window_type := GDK_WINDOW_CHILD;
      Attr.wclass := GDK_INPUT_ONLY;
      // the release and the held-button motion: a modal form resizes itself (#325) through the
      // press's implicit grab on this window
      Attr.event_mask := (1 shl Ord(GDK_BUTTON_PRESS_MASK)) or (1 shl Ord(GDK_BUTTON_RELEASE_MASK))
        or (1 shl Ord(GDK_BUTTON1_MOTION_MASK));
      Attr.x := X1;
      Attr.y := Y1;
      Attr.width := X2 - X1;
      Attr.height := Y2 - Y1;
      Attr.cursor := gdk_cursor_new_for_display(gdk_window_get_display(Parent), EdgeCursors[Edge]);
      Windows[Edge] := gdk_window_new(Parent, @Attr, [GDK_WA_X, GDK_WA_Y, GDK_WA_CURSOR]);
      if Attr.cursor <> nil then g_object_unref(Attr.cursor);
      gtk_widget_register_window(Host, Windows[Edge]);
    end
    else
      gdk_window_move_resize(Windows[Edge], X1, Y1, X2 - X1, Y2 - Y1);
    gdk_window_show(Windows[Edge]);
  end;

begin
  if not gtk_widget_get_mapped(Host) then Exit;
  Top := gtk_widget_get_toplevel(Host);
  Parent := gtk_widget_get_window(Top);
  W := gtk_widget_get_allocated_width(Top);
  H := gtk_widget_get_allocated_height(Top);
  L := Min(Zone, W);
  R := Max(L, W - Zone);
  T := Min(Zone, H);
  B := Max(T, H - Zone);
  Place(GDK_WINDOW_EDGE_NORTH_WEST, 0, 0, L, T);
  Place(GDK_WINDOW_EDGE_NORTH, L, 0, R, T);
  Place(GDK_WINDOW_EDGE_NORTH_EAST, R, 0, W, T);
  Place(GDK_WINDOW_EDGE_WEST, 0, T, L, B);
  Place(GDK_WINDOW_EDGE_EAST, R, T, W, B);
  Place(GDK_WINDOW_EDGE_SOUTH_WEST, 0, B, L, H);
  Place(GDK_WINDOW_EDGE_SOUTH, L, B, R, H);
  Place(GDK_WINDOW_EDGE_SOUTH_EAST, R, B, W, H);
end;

procedure TTyGtk3Edges.Clear(Host: PGtkWidget);
var
  E: TGtkEdge;
begin
  Dragging := False;
  for E := Low(TGtkEdge) to High(TGtkEdge) do
    if Windows[E] <> nil then
    begin
      gtk_widget_unregister_window(Host, Windows[E]);
      gdk_window_destroy(Windows[E]);
      Windows[E] := nil;
    end;
end;

{ #325. The form's answer for a point (AX, AY) of the edge window AEdge -- in window px for the
  form, the whole window's size alongside, as the GTK2 ring asks. }
function TTyGtk3Edges.Ask(Host: PGtkWidget; AKind: TTyEdgeMouse; AEdge: PGdkWindow;
  AX, AY, ARootX, ARootY: gdouble): TTyWindowEdges;
var
  Top: PGtkWidget;
  EX, EY: gint;
begin
  Result := [];
  if not Assigned(OnMouse) then Exit;
  EX := 0;
  EY := 0;
  if AEdge <> nil then gdk_window_get_position(AEdge, @EX, @EY);
  Top := gtk_widget_get_toplevel(Host);
  Result := OnMouse(AKind, Point(EX + Trunc(AX), EY + Trunc(AY)), Point(Trunc(ARootX), Trunc(ARootY)),
    Size(gtk_widget_get_allocated_width(Top), gtk_widget_get_allocated_height(Top)));
end;

procedure EdgeMap(Host: PGtkWidget; Data: gpointer); cdecl;
begin
  TTyGtk3Edges(Data).Layout(Host);
end;

procedure EdgeAllocate(Host: PGtkWidget; Allocation: PGtkAllocation; Data: gpointer); cdecl;
begin
  TTyGtk3Edges(Data).Layout(Host);
end;

procedure EdgeUnmap(Host: PGtkWidget; Data: gpointer); cdecl;
begin
  TTyGtk3Edges(Data).Clear(Host);
end;

procedure EdgeFree(Data: gpointer); cdecl;
begin
  TTyGtk3Edges(Data).Free;
end;

// LCL-GTK3 can report the new size without the move when the window manager
// drags the top or left edge. The next maximize would then save a stale origin.
function EdgeConfigure(Top: PGtkWidget; Event: PGdkEvent; Data: gpointer): gboolean; cdecl;
var
  F: TCustomForm;
  X, Y: gint;
begin
  Result := False;
  F := TTyGtk3Edges(g_object_get_data(PGObject(Data), EdgeDataKey)).Form;
  if (csDestroying in F.ComponentState) or not gtk_widget_get_mapped(Top) then Exit;
  gtk_window_get_position(PGtkWindow(Top), @X, @Y);
  if (X < Low(SmallInt)) or (X > High(SmallInt)) or
     (Y < Low(SmallInt)) or (Y > High(SmallInt)) then Exit;
  if (F.Left <> X) or (F.Top <> Y) then LCLSendMoveMsg(F, X, Y);
end;

{ #325: the release that ends the form's own resize can be lost -- the window manager or a popup
  takes the grab before it comes. Without this the engine would stay resizing, and the motion of
  the next drag anywhere on the form would resize it. A later left press, or a motion without the
  left button, ends it where it is (emRelease reads no point). }
procedure EndLostDrag(Host: PGtkWidget; Edges: TTyGtk3Edges);
begin
  if not Edges.Dragging then Exit;
  Edges.Dragging := False;
  Edges.Ask(Host, emRelease, nil, 0, 0, 0, 0);
end;

function EdgePress(Host: PGtkWidget; Event: PGdkEvent; Data: gpointer): gboolean; cdecl;
var
  E: TGtkEdge;
  Edges: TTyGtk3Edges;
begin
  Result := False;
  Edges := TTyGtk3Edges(Data);
  { Only a single left press: the double-click event that follows a second press on an edge
    would end the drag that press has just begun. }
  if (Event^.type_ = GDK_BUTTON_PRESS) and (Event^.button.button = 1) then
    EndLostDrag(Host, Edges);
  for E := Low(TGtkEdge) to High(TGtkEdge) do
    if Event^.button.window = Edges.Windows[E] then
    begin
      Result := True;
      if (Event^.type_ <> GDK_BUTTON_PRESS) or (Event^.button.button <> 1) then Exit;
      { #325: the window manager's resize -- except for a modal form, which a window manager that
        manages dialogs may refuse to resize interactively: that one resizes itself, as on GTK2,
        through the press's implicit grab on this window (EdgeMotion / EdgeRelease). }
      if TyEdgePressResizesInForm(Edges.Form.FormState) and Assigned(Edges.OnMouse) then
        Edges.Dragging := Edges.Ask(Host, emPress, Event^.button.window, Event^.button.x,
          Event^.button.y, Event^.button.x_root, Event^.button.y_root) <> []
      else
        gdk_window_begin_resize_drag_for_device(gtk_widget_get_window(gtk_widget_get_toplevel(Host)),
          E, gdk_event_get_device(Event), 1, Trunc(Event^.button.x_root),
          Trunc(Event^.button.y_root), Event^.button.time);
      Exit;
    end;
end;

{ #325: the form's own resize goes on while the press that began it is held. }
function EdgeMotion(Host: PGtkWidget; Event: PGdkEvent; Data: gpointer): gboolean; cdecl;
var
  Edges: TTyGtk3Edges;
begin
  Edges := TTyGtk3Edges(Data);
  if Edges.Dragging and not (GDK_BUTTON1_MASK in Event^.motion.state) then
    EndLostDrag(Host, Edges);
  Result := Edges.Dragging;
  if Result then
    Edges.Ask(Host, emDrag, nil, 0, 0, Event^.motion.x_root, Event^.motion.y_root);
end;

function EdgeRelease(Host: PGtkWidget; Event: PGdkEvent; Data: gpointer): gboolean; cdecl;
var
  Edges: TTyGtk3Edges;
begin
  Edges := TTyGtk3Edges(Data);
  Result := Edges.Dragging and (Event^.button.button = 1);
  if not Result then Exit;
  Edges.Dragging := False;
  Edges.Ask(Host, emRelease, nil, 0, 0, Event^.button.x_root, Event^.button.y_root);
end;

function TyGtk3SetResizeEdges(AForm: TCustomForm; AZone: Integer;
  AOnMouse: TTyEdgeMouseEvent): TTyEdgeZoneMode;
var
  Top, Host: PGtkWidget;
  Edges: TTyGtk3Edges;
begin
  Result := ezmNone;
  Top := Gtk3NativeWidget(AForm);
  if (Top = nil) or not Gtk3IsGtkWindow(PGObject(Top)) then Exit;
  // The GtkWindow's own 'event' handler dispatches to LCL first. Register the
  // input windows on its container so only presses on our edges stop there.
  Host := gtk_bin_get_child(PGtkBin(Top));
  if Host = nil then Exit;
  Result := ezmOverClient;
  Edges := TTyGtk3Edges(g_object_get_data(PGObject(Host), EdgeDataKey));
  if AZone <= 0 then
  begin
    if Edges = nil then Exit;
    if Edges.ConfigureId <> 0 then g_signal_handler_disconnect(PGObject(Top), Edges.ConfigureId);
    g_signal_handlers_disconnect_matched(PGObject(Host), [G_SIGNAL_MATCH_DATA], 0, 0, nil, nil, Edges);
    Edges.Clear(Host);
    g_object_set_data(PGObject(Host), EdgeDataKey, nil);
    Exit;
  end;
  if Edges = nil then
  begin
    Edges := TTyGtk3Edges.Create;
    Edges.Form := AForm;
    g_object_set_data_full(PGObject(Host), EdgeDataKey, Edges, @EdgeFree);
    // Wayland has no screen coordinates for top-level windows.
    if not TyGtk3IsWayland then
      Edges.ConfigureId := g_signal_connect_object(PGTypeInstance(Top), 'configure-event',
        TGCallback(@EdgeConfigure), PGObject(Host), []);
    g_signal_connect_data(PGObject(Host), 'map', TGCallback(@EdgeMap), Edges, nil, []);
    g_signal_connect_data(PGObject(Host), 'size-allocate', TGCallback(@EdgeAllocate), Edges, nil, []);
    g_signal_connect_data(PGObject(Host), 'unmap', TGCallback(@EdgeUnmap), Edges, nil, []);
    g_signal_connect_data(PGObject(Host), 'button-press-event', TGCallback(@EdgePress), Edges, nil, []);
    g_signal_connect_data(PGObject(Host), 'motion-notify-event', TGCallback(@EdgeMotion), Edges, nil, []);
    g_signal_connect_data(PGObject(Host), 'button-release-event', TGCallback(@EdgeRelease), Edges, nil, []);
  end;
  Edges.Zone := AZone;
  Edges.OnMouse := AOnMouse;
  Edges.Layout(Host);
end;

procedure TyGtk3SetMinSize(AForm: TCustomForm; AHas: Boolean; const ASize: TSize);
var
  Top: PGtkWidget;
  Geometry: TGdkGeometry;
begin
  Top := Gtk3NativeWidget(AForm);
  if (Top = nil) or not Gtk3IsGtkWindow(PGObject(Top)) then Exit;
  // No minimum, and none given before: the hints are left as they are, whoever set them.
  if not AHas and (g_object_get_data(PGObject(Top), MinSizeDataKey) = nil) then Exit;
  Geometry := Default(TGdkGeometry);
  Geometry.min_width := ASize.cx;
  Geometry.min_height := ASize.cy;
  if AHas then
    gtk_window_set_geometry_hints(PGtkWindow(Top), nil, @Geometry, [GDK_HINT_MIN_SIZE])
  else
    gtk_window_set_geometry_hints(PGtkWindow(Top), nil, @Geometry, []);
  g_object_set_data(PGObject(Top), MinSizeDataKey, Pointer(PtrUInt(Ord(AHas))));
end;

function TyGtk3TakeImeCommit(const ATruncated: string): string;
{$IFDEF TY_LCL_FROM_4_99}
var
  pending: string;
{$ENDIF}
begin
  Result := '';
  {$IFDEF TY_LCL_FROM_4_99}
  if GTK3WidgetSet = nil then Exit;
  { Copy out first: the backend passes this same field BY REFERENCE into DeliverIMCommit, so blanking
    the property while a caller still holds a reference would cut the string out from under them. }
  pending := GTK3WidgetSet.IMCommitStr;
  if pending = '' then Exit;
  { Staleness guard, both halves needed. Equal length => nothing was truncated. Prefix => a left-over
    value from an earlier key (the backend skips its clear while Ctrl is held without Alt) would not
    begin with what THIS keystroke delivered. }
  if Length(pending) <= Length(ATruncated) then Exit;
  if Copy(pending, 1, Length(ATruncated)) <> ATruncated then Exit;
  GTK3WidgetSet.IMCommitStr := '';   // consumed: never let the same commit arrive twice
  Result := pending;
  {$ELSE}
  { A released backend keeps no copy of the full commit: the control has what LCL delivered. }
  {$ENDIF}
end;

procedure TyGtk3MakePopupRect(APopup, AParent: TCustomForm; const AAnchorInParent: TRect;
  AMode: TTyPopupAnchorMode);
var
  popW, parentTop: PGtkWidget;
  gdkWin, parentGdkWin: PGdkWindow;
  r: TGdkRectangle;
  rectAnchor, winAnchor: TGdkGravity;
begin
  { Every step bails out silently on failure -> worst case is the pre-fix centred flyout, never a
    crash. HandleNeeded realizes the popup's window while it is still hidden, so the parent +
    move_to_rect apply before Show maps it as the xdg_popup. }
  if (APopup = nil) or (AParent = nil) then Exit;
  APopup.HandleNeeded;
  if (not APopup.HandleAllocated) or (not AParent.HandleAllocated) then Exit;
  popW := Gtk3NativeWidget(APopup);
  if popW = nil then Exit;
  popW := gtk_widget_get_toplevel(popW);
  parentTop := gtk_widget_get_toplevel(Gtk3NativeWidget(AParent));
  if (popW = nil) or (parentTop = nil)
     or (not Gtk3IsGtkWindow(PGObject(popW))) or (not Gtk3IsGtkWindow(PGObject(parentTop))) then Exit;
  gtk_window_set_transient_for(PGtkWindow(popW), PGtkWindow(parentTop));
  gtk_window_set_type_hint(PGtkWindow(popW), GDK_WINDOW_TYPE_HINT_POPUP_MENU);
  gdkWin := gtk_widget_get_window(popW);
  parentGdkWin := gtk_widget_get_window(parentTop);
  if (gdkWin = nil) or (parentGdkWin = nil) then Exit;
  { The load-bearing call. gtk_window_set_transient_for sets only the GTK/WM transient hint and does
    NOT reach the GdkWindow, so without this the popup is a "temporary window without parent" and
    gdk_window_move_to_rect (which anchors to the transient-for GdkWindow) has nothing to position
    against on Wayland. Confirmed on a real GTK3/Wayland session. }
  gdk_window_set_transient_for(gdkWin, parentGdkWin);
  { The anchor rect is already in AParent's client coords. Gravity pairs:
      pamBelow   -> popup's top-left snaps to the anchor's bottom-left (drop under it)
      pamRightOf -> popup's top-left snaps to the anchor's top-right (submenu opens right)
      pamLeftOf  -> popup's top-right snaps to the anchor's top-left (mirrored submenu opens left)
    Flip/slide let the compositor nudge it back on-screen at the edges. }
  case AMode of
    pamRightOf: begin rectAnchor := GDK_GRAVITY_NORTH_EAST; winAnchor := GDK_GRAVITY_NORTH_WEST; end;
    pamLeftOf:  begin rectAnchor := GDK_GRAVITY_NORTH_WEST; winAnchor := GDK_GRAVITY_NORTH_EAST; end;
  else          begin rectAnchor := GDK_GRAVITY_SOUTH_WEST; winAnchor := GDK_GRAVITY_NORTH_WEST; end;
  end;
  r.x := AAnchorInParent.Left; r.y := AAnchorInParent.Top;
  r.width := AAnchorInParent.Right - AAnchorInParent.Left;
  r.height := AAnchorInParent.Bottom - AAnchorInParent.Top;
  gdk_window_move_to_rect(gdkWin, @r, rectAnchor, winAnchor,
    GDK_ANCHOR_FLIP + GDK_ANCHOR_SLIDE, 0, 0);
end;

procedure TyGtk3MakePopup(APopup: TCustomForm; AAnchor: TControl);
var
  parentForm: TCustomForm;
  tl: TPoint;
begin
  if (APopup = nil) or (AAnchor = nil) then Exit;
  parentForm := GetParentForm(AAnchor);
  if parentForm = nil then Exit;
  { The whole anchor control, in the parent form's client coords, dropped below. }
  tl := AAnchor.ClientToParent(Point(0, 0), parentForm);
  TyGtk3MakePopupRect(APopup, parentForm,
    Rect(tl.x, tl.y, tl.x + AAnchor.Width, tl.y + AAnchor.Height), pamBelow);
end;

procedure TyGtk3ReleasePopupGrab(APopup: TCustomForm);
var
  disp: PGdkDisplay;
  seat: PGdkSeat;
  grabW, popTop: PGtkWidget;
begin
  if not TyGtk3IsWayland then Exit;
  disp := gdk_display_get_default;
  if disp = nil then Exit;
  { A borderless popup maps as a GTK_WINDOW_POPUP that takes an app-level GTK grab (gtk_grab_add).
    While held, an outside click is redirected to the popup rather than the window under the pointer,
    so the main form never gets it and the popup never deactivates; and a stale grab left after an
    idle-time Hide swallows the next click. Drop it, but ONLY when the current grab belongs to THIS
    popup so a legitimate grab elsewhere is untouched. }
  grabW := gtk_grab_get_current;
  if (grabW <> nil) and APopup.HandleAllocated then
  begin
    popTop := gtk_widget_get_toplevel(Gtk3NativeWidget(APopup));
    if gtk_widget_get_toplevel(grabW) = popTop then
      gtk_grab_remove(grabW);
  end;
  { And the compositor/seat grab, in case the popup took one too. }
  seat := gdk_display_get_default_seat(disp);
  if seat <> nil then gdk_seat_ungrab(seat);
  gdk_display_flush(disp);
end;

type
  PTyNotify = ^TNotifyEvent;

{ unmap-signal trampoline: the compositor dismissed the grabbing popup (or we hid it ourselves) --
  fire the stored dismiss handler. Idempotent on the LCL side, so a self-hide is harmless. }
procedure TyGtk3PopupUnmapCb(widget: PGtkWidget; data: gpointer); cdecl;
begin
  if (data <> nil) and Assigned(PTyNotify(data)^) then
    PTyNotify(data)^(nil);
end;

procedure TyGtk3PopupDismissFree(data: gpointer; closure: PGClosure); cdecl;
begin
  if data <> nil then Dispose(PTyNotify(data));
end;

{ button-press-event trampoline. While the popup holds the grab, every click is reported here. Walk
  up from the ACTUAL clicked widget: reaching the popup toplevel means INSIDE (keep it open); the
  excluded bar is also "inside"; a matching cascade group is "inside"; otherwise the click landed
  outside -> dismiss. Widget-hierarchy based (not coordinates), reliable on Wayland -- exactly how
  LCL's gtkWSPopupMenuButtonPress dismisses a GtkMenu. Never returns True. }
function TyGtk3PopupButtonPressCb(widget: PGtkWidget; event: PGdkEvent; data: gpointer): gboolean; cdecl;
var
  ew, w, top, excl: PGtkWidget;
  grpSelf, grpClick: gpointer;
begin
  Result := False;
  if event = nil then Exit;
  ew := gtk_get_event_widget(event);
  if ew = nil then Exit;
  excl := PGtkWidget(g_object_get_data(PGObject(widget), PChar('ty_popup_excl')));
  w := ew;
  while w <> nil do
  begin
    if w = widget then Exit;
    if (excl <> nil) and (w = excl) then Exit;
    w := gtk_widget_get_parent(w);
  end;
  top := gtk_widget_get_toplevel(ew);
  grpSelf := g_object_get_data(PGObject(widget), PChar('ty_popup_group'));
  if (grpSelf <> nil) and (top <> nil) then
  begin
    grpClick := g_object_get_data(PGObject(top), PChar('ty_popup_group'));
    if grpClick = grpSelf then Exit;
  end;
  if (data <> nil) and Assigned(PTyNotify(data)^) then
    PTyNotify(data)^(nil);
end;

procedure TyGtk3GrabPopup(APopup: TCustomForm; AOnDismiss: TNotifyEvent; AGroupId: Pointer;
  ASeatGrab: Boolean; AExcludeCtl: TWinControl);
var
  popW, exclW: PGtkWidget;
  gdkWin: PGdkWindow;
  disp: PGdkDisplay;
  seat: PGdkSeat;
  d, d2: PTyNotify;
begin
  if (not TyGtk3IsWayland) or (APopup = nil) or (not APopup.HandleAllocated) then Exit;
  popW := Gtk3NativeWidget(APopup);
  if popW = nil then Exit;
  popW := gtk_widget_get_toplevel(popW);
  if popW = nil then Exit;
  { Tag the cascade group + the excluded bar widget every time (a reused form may re-open at a
    different level / under a different bar). }
  g_object_set_data(PGObject(popW), PChar('ty_popup_group'), AGroupId);
  if (AExcludeCtl <> nil) and AExcludeCtl.HandleAllocated then
    exclW := Gtk3NativeWidget(AExcludeCtl)
  else
    exclW := nil;
  g_object_set_data(PGObject(popW), PChar('ty_popup_excl'), exclW);
  if ASeatGrab then
  begin
    gdkWin := gtk_widget_get_window(popW);
    disp := gdk_display_get_default;
    if (gdkWin <> nil) and (disp <> nil) then
    begin
      seat := gdk_display_get_default_seat(disp);
      if seat <> nil then
        gdk_seat_grab(seat, gdkWin, GDK_SEAT_CAPABILITY_ALL, gboolean(True), nil, nil, nil, nil);
    end;
  end;
  { Wire the dismiss handlers once per widget. destroy_data frees the heap TMethod when the widget is
    destroyed. unmap catches a compositor-driven hide; button-press catches an outside click. }
  if g_object_get_data(PGObject(popW), PChar('ty_dismiss_wired')) = nil then
  begin
    New(d);
    d^ := AOnDismiss;
    g_signal_connect_data(PGObject(popW), PChar('unmap'), TGCallback(@TyGtk3PopupUnmapCb),
      d, TGClosureNotify(@TyGtk3PopupDismissFree), []);
    New(d2);
    d2^ := AOnDismiss;
    g_signal_connect_data(PGObject(popW), PChar('button-press-event'), TGCallback(@TyGtk3PopupButtonPressCb),
      d2, TGClosureNotify(@TyGtk3PopupDismissFree), []);
    g_object_set_data(PGObject(popW), PChar('ty_dismiss_wired'), Pointer(1));
  end;
end;
{$ENDIF}

end.
