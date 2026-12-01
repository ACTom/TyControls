unit tyControls.QtWS;
{$mode objfpc}{$H+}

{ Qt-only window helpers for the Linux widgetset fixes. The whole unit is gated on
  {$IF defined(LCLQT6) or defined(LCLQT5)}: off Qt it is an EMPTY unit (no code, no cross-platform
  stubs), and tyControls.PlatformWS references these functions only from inside its own Qt IFDEF, so
  nothing off Qt ever names them. Rationale (confirmed against the on-disk C:\lazarus LCL-Qt source):
   - A borderless TForm popup is shown as an ordinary frameless window: the X11 WM then CENTERS it
     over its parent and refuses the mouse grab ("This plugin supports grabbing the mouse only for
     popup windows"). Re-typing the window as Qt::Popup makes it app-positioned + grab-capable.
   - A borderless window can't be dragged by setting Left/Top — the WM ignores programmatic move()
     during a button grab. QWindow.startSystemMove() hands the drag to the WM (Qt6 only; the Qt5
     pas binding doesn't export it).
   - Rounding a popup's corners: the cross-platform SetWindowRgn masks ONLY the top-level QWidget,
     but with QTSCROLLABLEFORMS (the Qt6 default) the painted surface is the form's scroll-area
     VIEWPORT plus the alClient windowed content control's own native widget — a Qt mask does not
     reach child QWidgets, so those keep square opaque corners. TyQtMaskWindowDeep re-applies the
     SAME region to every native surface; TyQtClearWindowMaskDeep removes them (SetWindowRgn(.,0) is
     a no-op on Qt, so a radius-0 theme must clear explicitly).
   - A borderless form has no frame to resize it by: TyQtSetResizeEdges makes the window's outer
     zone do it (#304), see the section at its implementation. }

interface

{$IF defined(LCLQT6) or defined(LCLQT5)}
uses Types, Forms, Controls, LCLType, tyControls.Types;   // tyControls.Types: TTyImeCommitEvent / TTyImeCaretQuery

{ True iff this is a Qt build (so a caller can branch on it without its own IFDEFs). }
function TyIsQt: Boolean;

{ True iff running under the Qt WAYLAND platform plugin. Wayland has NO client-side window shaping
  (no XShape), so SetWindowRgn/setMask is silently ignored there — a popup must instead be drawn with
  SQUARE corners to match its un-shaped window (rounded corners on Wayland need a translucent surface,
  which LCL-Qt does not plumb). Always False off Qt / on X11 (xcb). Cached after the first query. }
function TyQtIsWayland: Boolean;

{ Re-type AForm's native window as a Qt POPUP (Qt::Popup | FramelessWindowHint). Call BEFORE the
  caller's Show (it HandleNeeds an invisible window, so Show then maps it app-positioned with no
  top-left flash). No-op off Qt / when no handle. }
procedure TyQtMakePopup(AForm: TCustomForm);

{ Begin a WM-driven interactive move of AForm's window (call from a mouse-DOWN handler while the
  button is held). Returns True if the system move started — then the caller must NOT do its own
  per-move repositioning. Qt6 only; returns False elsewhere so the caller keeps its fallback. }
function TyQtStartSystemMove(AForm: TCustomForm): Boolean;

{ Apply the rounded region ARgn (an LCL HRGN whose Qt backing is a live QRegion) to ALL the native
  QWidget surfaces of AForm's popup so the square corners are actually clipped on Qt6/X11 with
  QTSCROLLABLEFORMS: the form top-level + its container/viewport, AND the alClient content control's
  own widget + container/viewport. Call this WHILE ARgn is still a live HRGN (just before handing it
  to SetWindowRgn, which on Qt only masks the top-level and does not consume the HRGN). ContentCtl
  may be nil. No-op off Qt / when no handle. }
procedure TyQtMaskWindowDeep(AForm: TCustomForm; AContentCtl: TWinControl; ARgn: HRGN);

{ Clear the masks TyQtMaskWindowDeep set on all of AForm's native surfaces. Needed on Qt because
  SetWindowRgn(handle, 0, True) is a no-op there (it early-exits on a 0 region), so a reused popup
  switching to a 0-radius theme would otherwise keep a stale rounded mask. No-op off Qt. }
procedure TyQtClearWindowMaskDeep(AForm: TCustomForm; AContentCtl: TWinControl);

{ Install a Qt input-method interceptor on AControl's native widget. Two jobs (custom-drawn controls
  get neither from LCL-Qt6):
   1. COMMIT: a commit reaches a TWinControl only via UTF8KeyPress, whose TUTF8Char (String[7])
      truncates any commit over ~2 CJK chars. We read the FULL QInputMethodEvent.commitString, hand
      it to AOnCommit, and EAT the event so LCL's truncated insert never runs.
   2. CARET: LCL-Qt6 never answers inputMethodQuery, so the candidate window sits at the widget
      corner. We answer QInputMethodQueryEvent's ImCursorRectangle from ACaretQuery so it follows the
      caret. Fail-safe: if ACaretQuery returns an empty rect we do NOT consume the query (Qt's default
      stands), so a bad/absent caret rect can never disable the IME.
  ACaretQuery may be nil (commit-only). Returns an opaque handle, nil off Qt; the owning control
  frees it via the PlatformWS facade's TyImeUninstall (each hook's destructor removes its own Qt
  event filter). }
function TyQtInstallIme(AControl: TWinControl; AOnCommit: TTyImeCommitEvent;
  ACaretQuery: TTyImeCaretQuery): TObject;

{ Poke Qt to RE-QUERY the input cursor rectangle (Qt asks ImCursorRectangle only once at composition
  start otherwise, so the candidate window freezes at the first caret position). Call when the caret
  moves. Qt6 only (the binding is declared locally against the Qt6Pas C export); no-op on Qt5/non-Qt. }
procedure TyQtImeUpdateCaret;

{ #304: the resize zone along a borderless top-level form's window edges -- see TySetResizeEdges
  in tyControls.PlatformWS for the contract. }
function TyQtSetResizeEdges(AForm: TCustomForm; AZone: Integer;
  AOnMouse: TTyEdgeMouseEvent): TTyEdgeZoneMode;
{$IFEND}

implementation

{$IF defined(LCLQT6) or defined(LCLQT5)}
uses
  SysUtils, LazUTF8,
  {$IFDEF LCLQT6} qt6, {$ELSE} qt5, {$ENDIF}
  qtwidgets, qtobjects,
  tyControls.PlatformWS;   // TyEdgeZoneAction (implementation-section cycle, legal)

{$IFDEF LCLQT6}
// Exported by the Qt6Pas C bindings (cbindings/src/qinputmethod_c.cpp) but NOT declared in qt62.pas;
// declare it here so we can poke Qt to re-query the cursor rectangle when the caret moves.
procedure QInputMethod_update(handle: QInputMethodH; queries: QtInputMethodQueries); cdecl;
  external Qt6PasLib name 'QInputMethod_update';
{$ENDIF}

procedure TyQtImeUpdateCaret;
begin
  {$IFDEF LCLQT6}
  QInputMethod_update(QGuiApplication_inputMethod, QtImCursorRectangle);
  {$ENDIF}
  // Qt5: the C export isn't wired here, so the candidate is positioned at composition start only.
end;

type
  { Owns a Qt event filter on a widget that turns a full QInputMethodEvent commit into AOnCommit. }
  TTyQtImeHook = class
  private
    FHook: QObject_hookH;
    FOnCommit: TTyImeCommitEvent;
    FCaretQuery: TTyImeCaretQuery;
    function EventFilter(Sender: QObjectH; Event: QEventH): Boolean; cdecl;
    function AnswerCaretQuery(Ev: QInputMethodQueryEventH): Boolean;
  public
    constructor Create(AWidget: QWidgetH; AOnCommit: TTyImeCommitEvent; ACaretQuery: TTyImeCaretQuery);
    destructor Destroy; override;
  end;

constructor TTyQtImeHook.Create(AWidget: QWidgetH; AOnCommit: TTyImeCommitEvent; ACaretQuery: TTyImeCaretQuery);
begin
  inherited Create;
  FOnCommit := AOnCommit;
  FCaretQuery := ACaretQuery;
  // Installed AFTER LCL's own event filter (the handle already exists) -> Qt calls ours FIRST, so we
  // can consume the IME commit before LCL's SlotInputMethod squeezes it through TUTF8Char (String[7]),
  // and answer the cursor-rect query before QWidget's default fills in the widget-origin rect.
  FHook := QObject_hook_create(AWidget);
  QObject_hook_hook_events(FHook, @EventFilter);
end;

destructor TTyQtImeHook.Destroy;
begin
  if FHook <> nil then
    QObject_hook_destroy(FHook);
  inherited Destroy;
end;

{ Answer the cursor-rectangle query so the candidate window follows the caret. We must CONSUME the
  query (return True) when we set ImCursorRectangle, else QWidget::event re-answers it with its
  widget-origin default and overwrites ours; so we also re-state the essentials (ImEnabled / ImHints)
  to keep the IME healthy. Only fires when the caret rect is valid -> otherwise the default stands. }
function TTyQtImeHook.AnswerCaretQuery(Ev: QInputMethodQueryEventH): Boolean;
var
  queries: QtInputMethodQueries;
  r: TRect;
  rf: QRectFH;
  v: QVariantH;
begin
  Result := False;
  if not Assigned(FCaretQuery) then Exit;
  queries := QInputMethodQueryEvent_queries(Ev);
  if (queries and QtImCursorRectangle) = 0 then Exit;   // not a positioning query -> leave to LCL
  r := FCaretQuery();
  if r.Right <= r.Left then Exit;                        // fail-safe: no caret rect -> don't consume
  // Build the cursor rect as a QRectF QVariant. (NOT QVariant_Create(typeId,ptr): that binding's first
  // arg is a Qt6 QMetaType, not an int, so passing QVariantRect segfaults. The QRectF overload is the
  // safe path; Qt reads ImCursorRectangle as a QRectF anyway.)
  rf := QRectF_Create(r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top);
  try
    v := QVariant_Create(rf);
    QInputMethodQueryEvent_setValue(Ev, QtImCursorRectangle, v);
    QVariant_Destroy(v);
  finally
    QRectF_Destroy(rf);
  end;
  if (queries and QtImEnabled) <> 0 then
  begin
    v := QVariant_Create(True);
    QInputMethodQueryEvent_setValue(Ev, QtImEnabled, v);
    QVariant_Destroy(v);
  end;
  if (queries and QtImHints) <> 0 then
  begin
    v := QVariant_Create(LongWord(0));   // Qt::ImhNone
    QInputMethodQueryEvent_setValue(Ev, QtImHints, v);
    QVariant_Destroy(v);
  end;
  Result := True;
end;

function TTyQtImeHook.EventFilter(Sender: QObjectH; Event: QEventH): Boolean; cdecl;
var
  et: QEventType;
  ws: WideString;
  s: string;
begin
  Result := False;
  et := QEvent_type(Event);
  if et = QEventInputMethod then
  begin
    QInputMethodEvent_commitString(QInputMethodEventH(Event), @ws);
    if ws = '' then Exit;   // preedit-only (still composing): let Qt/LCL handle it, don't eat
    s := UTF16ToUTF8(ws);
    if (s <> '') and Assigned(FOnCommit) then
    begin
      FOnCommit(s);
      Result := True;       // EAT: stop LCL's SlotInputMethod from inserting the 7-byte-truncated copy
    end;
  end
  else if et = QEventInputMethodQuery then
    Result := AnswerCaretQuery(QInputMethodQueryEventH(Event));
end;

function TyIsQt: Boolean;
begin
  Result := True;
end;

var
  GIsWayland: Integer = -1;   // -1 unknown, 0 no, 1 yes (platform is fixed for the process)

function TyQtIsWayland: Boolean;
var s: WideString;
begin
  if GIsWayland >= 0 then Exit(GIsWayland = 1);
  QGuiApplication_platformName(@s);   // 'wayland' / 'xcb' / '' (before the app is up)
  if s = 'wayland' then begin GIsWayland := 1; Exit(True); end;
  if s <> '' then GIsWayland := 0;    // cache only a DEFINITIVE answer; '' -> re-query next time
  Result := False;
end;

procedure TyQtMakePopup(AForm: TCustomForm);
var w: TQtMainWindow;
begin
  if AForm = nil then Exit;
  AForm.HandleNeeded;   // ensure the native window exists (still invisible) so we can re-type it
  if not AForm.HandleAllocated then Exit;
  w := TQtMainWindow(AForm.Handle);
  if (w.windowFlags and QtWindowType_Mask) = QtPopup then Exit;   // already a popup: leave it (avoids re-hide churn)
  // MUST be called BEFORE the caller's Show: the window is still hidden, so setWindowFlags' implicit
  // hide is a no-op and the following Show maps it directly as an app-positioned Qt::Popup — no
  // top-left flash, and it grabs/releases the mouse properly (fixes the 'grab only for popup
  // windows' warning + the leaked grab from it NOT being a popup).
  w.setWindowFlags(QtPopup or QtFramelessWindowHint);
end;

function TyQtStartSystemMove(AForm: TCustomForm): Boolean;
{$IFDEF LCLQT6}
var win: QWindowH;
{$ENDIF}
begin
  Result := False;
  {$IFDEF LCLQT6}
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  win := QWidget_windowHandle(TQtMainWindow(AForm.Handle).Widget);
  if win <> nil then
    Result := QWindow_startSystemMove(win);
  {$ENDIF}
  // Qt5: QWindow_startSystemMove is not in the qt5 pas binding -> no-op (caller keeps its fallback).
end;

{ Mask AW's outer widget and (when different) its container/viewport. GetContainerWidget is public on
  TQtWidget and resolves correctly in BOTH build configs: under QTSCROLLABLEFORMS it returns the
  scroll-area viewport (where LCL reparents children / where a TQtCustomControl paints); otherwise it
  returns FCentralWidget or the widget itself. So we avoid the {$IFDEF QTSCROLLABLEFORMS}-only
  ScrollArea field entirely. }
procedure MaskWidgetDeep(AW: TQtWidget; R: QRegionH);
var cont: QWidgetH;
begin
  if AW = nil then Exit;
  if AW.Widget <> nil then
    QWidget_setMask(AW.Widget, R);
  cont := AW.GetContainerWidget;
  if (cont <> nil) and (cont <> AW.Widget) then
    QWidget_setMask(cont, R);
end;

procedure ClearWidgetDeep(AW: TQtWidget);
var cont: QWidgetH;
begin
  if AW = nil then Exit;
  if AW.Widget <> nil then
    QWidget_clearMask(AW.Widget);
  cont := AW.GetContainerWidget;
  if (cont <> nil) and (cont <> AW.Widget) then
    QWidget_clearMask(cont);
end;

procedure TyQtMaskWindowDeep(AForm: TCustomForm; AContentCtl: TWinControl; ARgn: HRGN);
var R: QRegionH;
begin
  if (AForm = nil) or (not AForm.HandleAllocated) or (ARgn = 0) then Exit;
  R := TQtRegion(ARgn).FHandle;   // live QRegionH backing the LCL HRGN (Qt copies it on setMask)
  if R = nil then Exit;
  MaskWidgetDeep(TQtWidget(AForm.Handle), R);   // form top-level + its scroll-area viewport
  if (AContentCtl <> nil) and AContentCtl.HandleAllocated then
    MaskWidgetDeep(TQtWidget(AContentCtl.Handle), R);   // alClient control's own widget + viewport
end;

procedure TyQtClearWindowMaskDeep(AForm: TCustomForm; AContentCtl: TWinControl);
begin
  if (AForm = nil) or (not AForm.HandleAllocated) then Exit;
  ClearWidgetDeep(TQtWidget(AForm.Handle));
  if (AContentCtl <> nil) and AContentCtl.HandleAllocated then
    ClearWidgetDeep(TQtWidget(AContentCtl.Handle));
end;

function TyQtInstallIme(AControl: TWinControl; AOnCommit: TTyImeCommitEvent;
  ACaretQuery: TTyImeCaretQuery): TObject;
var w: QWidgetH;
begin
  Result := nil;
  if (AControl = nil) or (not AControl.HandleAllocated) or (not Assigned(AOnCommit)) then Exit;
  w := TQtWidget(AControl.Handle).Widget;   // the widget that carries WA_InputMethodEnabled + the IME event
  if w = nil then Exit;
  Result := TTyQtImeHook.Create(w, AOnCommit, ACaretQuery);
end;

{ ---- the resize zone (#304) ------------------------------------------------------------------

  Qt draws no frame around a borderless window, so its edges are the outer BorderZonePx of the
  window itself, over whatever child lies there. The client is NOT inset to make room: LCL-Qt
  reads a form's size back from its client rect (GetWindowSize), so an inset client is taken for
  a smaller window on the next move the window manager reports -- one title-bar drag shrank a
  520 x 360 window to 460 x 300.

  One application event filter serves every form with a zone. Qt runs the filters installed on
  the application object for every event before the receiver's own filters -- LCL's among them --
  and before the receiver itself, the last one installed first; ours is installed after LCL's, so
  a mouse event in the zone is taken before any widget of the form sees it. A mouse event is
  ours only when its receiver is a widget whose window is such a form's top-level: a popup, a
  menu, a combo drop-down or a hint is a window of its own, and Qt sends a window blocked by a
  modal one no mouse events at all.

  The resize itself is the chrome engine's (emPress / emDrag / emRelease), not the window
  manager's: LCL-Qt gives a bsNone form a fixed size (TQtMainWindow.Resize, setFixedSize), which
  a system resize (QWindow::startSystemResize, in the Qt6 binding) cannot change, while the
  engine's SetBounds goes through LCL and sets that fixed size anew. The cursor is an override
  cursor, pushed while the pointer is in a zone and popped the moment it is not -- off the zone,
  onto another window, out of the window, on deactivation -- so every child's own cursor is back
  as it was, and no resize cursor is left over a window after a popup closes. }

type
  TTyQtEdgeForm = record
    Form: TCustomForm;
    Widget: QWidgetH;            // its top-level window
    OnMouse: TTyEdgeMouseEvent;
  end;

  TTyQtEdgeZones = class
  private
    FHook: QObject_hookH;
    FForms: array of TTyQtEdgeForm;
    FResizing: Integer;          // index of the form being resized by the engine, -1 = none
    FCursor: Boolean;            // our override cursor is pushed
    FCursorEdges: TTyWindowEdges;
    function IndexOfWidget(AWidget: QWidgetH): Integer;
    function IndexOfForm(AForm: TCustomForm): Integer;
    function Ask(AIndex: Integer; AKind: TTyEdgeMouse; const AGlobal: TPoint): TTyWindowEdges;
    procedure ShowCursor(AEdges: TTyWindowEdges);
    procedure DropCursor;
    function MouseEvent(Sender: QObjectH; Event: QEventH; AKind: TTyEdgePointer): Boolean;
    function EventFilter(Sender: QObjectH; Event: QEventH): Boolean; cdecl;
  public
    constructor Create;
    destructor Destroy; override;
    procedure SetForm(AForm: TCustomForm; AWidget: QWidgetH; AOnMouse: TTyEdgeMouseEvent);
    procedure RemoveForm(AForm: TCustomForm);
    function Empty: Boolean;
  end;

var
  GEdgeZones: TTyQtEdgeZones = nil;

constructor TTyQtEdgeZones.Create;
begin
  inherited Create;
  FResizing := -1;
  FHook := QObject_hook_create(QCoreApplication_instance());
  QObject_hook_hook_events(FHook, @EventFilter);
end;

destructor TTyQtEdgeZones.Destroy;
begin
  DropCursor;
  if FHook <> nil then QObject_hook_destroy(FHook);
  inherited Destroy;
end;

function TTyQtEdgeZones.IndexOfWidget(AWidget: QWidgetH): Integer;
begin
  for Result := 0 to High(FForms) do
    if FForms[Result].Widget = AWidget then Exit;
  Result := -1;
end;

function TTyQtEdgeZones.IndexOfForm(AForm: TCustomForm): Integer;
begin
  for Result := 0 to High(FForms) do
    if FForms[Result].Form = AForm then Exit;
  Result := -1;
end;

function TTyQtEdgeZones.Empty: Boolean;
begin
  Result := Length(FForms) = 0;
end;

procedure TTyQtEdgeZones.SetForm(AForm: TCustomForm; AWidget: QWidgetH;
  AOnMouse: TTyEdgeMouseEvent);
var i: Integer;
begin
  i := IndexOfForm(AForm);
  if i < 0 then
  begin
    i := Length(FForms);
    SetLength(FForms, i + 1);
  end;
  FForms[i].Form := AForm;
  FForms[i].Widget := AWidget;
  FForms[i].OnMouse := AOnMouse;
end;

procedure TTyQtEdgeZones.RemoveForm(AForm: TCustomForm);
var i: Integer;
begin
  i := IndexOfForm(AForm);
  if i < 0 then Exit;
  if FResizing = i then
    FResizing := -1   // the window goes (maximize, Resizable, a new handle): so does the resize
  else if FResizing > i then
    Dec(FResizing);
  Delete(FForms, i, 1);
  DropCursor;
end;

function TTyQtEdgeZones.Ask(AIndex: Integer; AKind: TTyEdgeMouse;
  const AGlobal: TPoint): TTyWindowEdges;
var
  o: TQtPoint;
  w: QWidgetH;
begin
  Result := [];
  if not Assigned(FForms[AIndex].OnMouse) then Exit;
  w := FForms[AIndex].Widget;
  o := QtPoint(0, 0);
  QWidget_mapToGlobal(w, @o, @o);
  Result := FForms[AIndex].OnMouse(AKind, Point(AGlobal.X - o.x, AGlobal.Y - o.y), AGlobal,
    Size(QWidget_width(w), QWidget_height(w)));
end;

procedure TTyQtEdgeZones.ShowCursor(AEdges: TTyWindowEdges);
var
  shape: QtCursorShape;
  cur: QCursorH;
begin
  if AEdges = [] then
  begin
    DropCursor;
    Exit;
  end;
  if FCursor and (AEdges = FCursorEdges) then Exit;
  if (AEdges = [tweLeft, tweTop]) or (AEdges = [tweRight, tweBottom]) then
    shape := QtSizeFDiagCursor
  else if (AEdges = [tweRight, tweTop]) or (AEdges = [tweLeft, tweBottom]) then
    shape := QtSizeBDiagCursor
  else if (tweLeft in AEdges) or (tweRight in AEdges) then
    shape := QtSizeHorCursor
  else
    shape := QtSizeVerCursor;
  cur := QCursor_Create(shape);
  try
    if FCursor then QGuiApplication_restoreOverrideCursor;   // one of ours on the stack, never two
    QGuiApplication_setOverrideCursor(cur);
  finally
    QCursor_destroy(cur);
  end;
  FCursor := True;
  FCursorEdges := AEdges;
end;

procedure TTyQtEdgeZones.DropCursor;
begin
  if not FCursor then Exit;
  FCursor := False;
  FCursorEdges := [];
  QGuiApplication_restoreOverrideCursor;
end;

function TTyQtEdgeZones.MouseEvent(Sender: QObjectH; Event: QEventH;
  AKind: TTyEdgePointer): Boolean;
var
  i: Integer;
  g: TQtPoint;
  gp: TPoint;
  left, inZone: Boolean;
  edges: TTyWindowEdges;
begin
  Result := False;
  { Only a widget's event: Qt hands the same press to the QWindow first, then to the widget under
    the pointer, and the widget is what LCL listens to. }
  if not QObject_isWidgetType(Sender) then Exit;
  if FResizing >= 0 then
    i := FResizing   // the press's implicit grab sends every move to the pressed child
  else
    i := IndexOfWidget(QWidget_window(QWidgetH(Sender)));
  if i < 0 then
  begin
    DropCursor;   // another window: a popup, a menu, a drop-down, a hint, another form
    Exit;
  end;
  QMouseEvent_globalPos(QMouseEventH(Event), @g);
  gp := Point(g.x, g.y);
  left := QMouseEvent_button(QMouseEventH(Event)) = QtLeftButton;
  edges := [];
  inZone := False;
  if FResizing < 0 then
  begin
    edges := Ask(i, emHover, gp);
    inZone := edges <> [];
  end;
  case TyEdgeZoneAction(AKind, left, QMouseEvent_buttons(QMouseEventH(Event)) <> QtNoButton,
         FResizing >= 0, inZone) of
    eaPass:
      DropCursor;
    eaHover:
      begin
        ShowCursor(edges);
        Result := True;
      end;
    eaPress:
      begin
        ShowCursor(edges);
        Ask(i, emPress, gp);
        FResizing := i;
        Result := True;
      end;
    eaDrag:
      begin
        Ask(i, emDrag, gp);
        Result := True;
      end;
    eaRelease:
      begin
        Ask(i, emRelease, gp);
        FResizing := -1;
        DropCursor;   // the next move puts it back if the pointer is still in the zone
        Result := True;
      end;
    eaSwallow:
      Result := True;
  end;
end;

function TTyQtEdgeZones.EventFilter(Sender: QObjectH; Event: QEventH): Boolean; cdecl;
var i: Integer;
begin
  Result := False;
  case QEvent_type(Event) of
    QEventMouseMove: Result := MouseEvent(Sender, Event, epMove);
    QEventMouseButtonPress: Result := MouseEvent(Sender, Event, epPress);
    QEventMouseButtonDblClick: Result := MouseEvent(Sender, Event, epDoubleClick);
    QEventMouseButtonRelease: Result := MouseEvent(Sender, Event, epRelease);
    { The pointer left a form's window, or the window or the application lost activation (a
      menu or a modal dialog opening): the zone's cursor goes. A resize under way is the button's
      to end. }
    QEventLeave, QEventWindowDeactivate:
      if (FResizing < 0) and QObject_isWidgetType(Sender) then
      begin
        i := IndexOfWidget(QWidgetH(Sender));
        if i >= 0 then DropCursor;
      end;
    QEventApplicationDeactivate:
      if FResizing < 0 then DropCursor;
  end;
end;

function TyQtSetResizeEdges(AForm: TCustomForm; AZone: Integer;
  AOnMouse: TTyEdgeMouseEvent): TTyEdgeZoneMode;
var
  w: QWidgetH;
begin
  Result := ezmOverClient;
  if AZone <= 0 then
  begin
    if GEdgeZones <> nil then
    begin
      GEdgeZones.RemoveForm(AForm);
      if GEdgeZones.Empty then FreeAndNil(GEdgeZones);   // the filter goes with the last zone
    end;
    Exit;
  end;
  Result := ezmNone;
  if (AForm = nil) or not AForm.HandleAllocated then Exit;
  w := TQtWidget(AForm.Handle).Widget;
  { Only a form that is its own top-level window: one docked or parented is laid out by its
    parent, whose edges they are. }
  if (w = nil) or not QWidget_isWindow(w) then Exit;
  if GEdgeZones = nil then GEdgeZones := TTyQtEdgeZones.Create;
  GEdgeZones.SetForm(AForm, w, AOnMouse);
  Result := ezmOverClient;
end;

{$IFEND}

end.
