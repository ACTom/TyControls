unit test.win32.fullclient;
{$mode objfpc}{$H+}

{ #313: on Windows 10 and older a TTyForm has no system frame -- its client is the whole window,
  and the resize zone is the window's own outer BorderZone px, which every child window lets
  through to the form.

  HOW. Real windows, shown off screen (-4000,-4000) as the other suites do; the running Windows is
  put through each frame model with the TyTestOsFrame seam (this machine is Windows 10, so the
  default is the full-client model anyway). Hit tests are real WM_NCHITTEST messages sent to the
  form's and the children's window procedures. What cannot be seen from here -- the DWM shadow,
  the border line, a real drag -- is checked on a real desktop by the probe in the report. }

interface

uses
  Classes, SysUtils, fpcunit, testregistry;

{$IFDEF LCLWin32}
type
  TWin32FullClientTest = class(TTestCase)
  private
    FForms: TList;
    procedure Pump;
    function NewForm(const ACss: string = ''; AShow: Boolean = True): TObject;
    function NewOnScreen(const ACss: string): TObject;
    procedure UseOs(AKind: Integer; AComposition: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestOnWindows10TheClientIsTheWholeWindow;
    procedure TestOnWindows11TheTopOnlyInsetStays;
    procedure TestWindowFrameSystemBringsTheFrameBack;
    procedure TestVista7FramesOrDropsTheCaptionByComposition;
    procedure TestTheFormAnswersTheEdgeCodesFromInside;
    procedure TestAChildLetsTheZoneThroughAndKeepsTheRest;
    procedure TestAChildWithTheMouseCapturedKeepsTheZone;
    procedure TestAChildCreatedLaterDeepInsideIsCovered;
    procedure TestARecreatedHandleIsCovered;
    procedure TestARawChildWindowIsCovered;
    procedure TestAHandleMovedInIsCoveredAndMovedOutIsReleased;
    procedure TestLeavingTheModelTakesTheHooksOff;
    procedure TestMaximizedAndFixedWindowsHaveNoZone;
    procedure TestDestroyingTheFormLeavesNoHook;
    procedure TestAnEmbeddedTyFormIsTheHostsChild;
    procedure TestTop11ModelHooksNothing;
    procedure TestAnEmbeddedTyFormAdoptedBeforeItsOwnFrameNeverTakesTheHostsEdge;
    procedure TestTheChildAndTheFormAgreeOnEveryZonePixel;
    procedure TestTheLclSizeIsTheVisibleWindowOnEveryModel;
    procedure TestAWriteWhileNativelyMaximizedKeepsTheWorkArea;
    procedure TestAnEmbeddedResizableFormIsItsSize;
    procedure TestTheTopOnlyInsetIsTheFrameAtTheWindowsDpi;
    procedure TestOn8TheSystemFrameIsSeen;
    procedure TestAMinimizedFormReadsItsNormalSize;
    procedure TestADesigningFormKeepsTheLclRule;
    procedure TestTheMaxTrackSizeIsTheVisibleSize;
    procedure TestAModelChangeWhileMaximizedOrMinimizedKeepsTheRestoredSize;
    procedure TestWithoutTheSwapBothSidesKeepTheLclRule;
    procedure TestAModelChangeKeepsTheVisibleTopLeft;
    procedure TestTheEnginePutsTheVisibleRectOnTheWorkArea;
    procedure TestAnEmptyWindowReadsAsEmpty;
    procedure TestADpiChangeLandsOnTheSuggestedRect;
    procedure TestTheCompositionMessageMakesTheFormChooseAgain;
    procedure TestAnEntryCutOutOfTheChainIsDroppedWithItsWindow;
    procedure TestAChildMadeTopLevelInPlaceIsReleased;
    procedure TestTheEventHooksLiveOnlyWhileAFormAdopts;
    procedure TestACodeMaximizeWithoutAFramePutsTheVisibleRectOnTheWorkArea;
    procedure TestAMaximizedClientIsTheWindowItGot;
    procedure TestTheTitleBarsMaximizeOnScreenOnEveryModel;
  end;
{$ENDIF}

implementation

{$IFDEF LCLWin32}
uses
  LCLIntf, Windows, Types, Controls, Forms, Graphics, StdCtrls, ExtCtrls,
  tyControls.Types, tyControls.Form, tyControls.WindowEffects, tyControls.Win32WS;

type
  TFcForm = class(TTyForm)
  public
    function Zone: Integer;
    procedure EngineToggleMaximize;
    procedure Designing;
  end;

function TFcForm.Zone: Integer;
begin
  Result := FEngine.BorderZonePx;
end;

procedure TFcForm.Designing;
begin
  SetDesigning(True, False);
end;

procedure TFcForm.EngineToggleMaximize;
begin
  FEngine.ToggleMaximize;
end;

procedure TWin32FullClientTest.Pump;
var i: Integer;
begin
  for i := 1 to 3 do Application.ProcessMessages;
end;

procedure TWin32FullClientTest.UseOs(AKind: Integer; AComposition: Boolean);
begin
  TyTestOsFrame.Active := True;
  TyTestOsFrame.Kind := TTyOsFrameKind(AKind);
  TyTestOsFrame.Composition := AComposition;
end;

procedure TWin32FullClientTest.SetUp;
begin
  FForms := TList.Create;
  UseOs(Ord(ofkThinFrame), True);   // Windows 10, whatever this machine is
end;

procedure TWin32FullClientTest.TearDown;
var i: Integer;
begin
  for i := FForms.Count - 1 downto 0 do
    TObject(FForms[i]).Free;
  FForms.Free;
  Pump;
  TyTestOsFrame.Active := False;
end;

function TWin32FullClientTest.NewForm(const ACss: string; AShow: Boolean): TObject;
var f: TFcForm;
begin
  f := TFcForm.CreateNew(nil);
  FForms.Add(f);
  if ACss <> '' then f.StyleOverride := ACss;
  f.SetBounds(-4000, -4000, 460, 300);
  if AShow then
  begin
    f.Visible := True;
    Pump;
  end;
  Result := f;
end;

function WinRect(AWnd: HWND): TRect;
var r: Windows.RECT;
begin
  GetWindowRect(AWnd, @r);
  Result := Rect(r.Left, r.Top, r.Right, r.Bottom);
end;

function ClientSize(AWnd: HWND): TPoint;
var r: Windows.RECT;
begin
  GetClientRect(AWnd, @r);
  Result := Point(r.Right - r.Left, r.Bottom - r.Top);
end;

function ClientTopOnScreen(AWnd: HWND): Integer;
var p: Windows.POINT;
begin
  p.X := 0;
  p.Y := 0;
  Windows.ClientToScreen(AWnd, p);
  Result := p.Y;
end;

function WinW(AForm: TWinControl): Integer;
begin
  Result := WinRect(AForm.Handle).Width;
end;

function WinH(AForm: TWinControl): Integer;
begin
  Result := WinRect(AForm.Handle).Height;
end;

function SameRect(const A, B: TRect): Boolean;
begin
  Result := (A.Left = B.Left) and (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom);
end;

function RectStr(const R: TRect): string;
begin
  Result := Format('%d,%d %dx%d', [R.Left, R.Top, R.Width, R.Height]);
end;

function HasStyle(AWnd: HWND; AStyle: PtrInt): Boolean;
begin
  Result := (GetWindowLongPtr(AWnd, GWL_STYLE) and AStyle) = AStyle;
end;

{ WM_NCHITTEST sent to AWnd for the point (AX, AY) of AForm's WINDOW (not client). }
function HitAt(AWnd, AForm: HWND; AX, AY: Integer): LRESULT;
var r: TRect;
begin
  r := WinRect(AForm);
  Result := SendMessage(AWnd, WM_NCHITTEST, 0,
    LPARAM(DWORD(Word(SmallInt(r.Left + AX))) or (DWORD(Word(SmallInt(r.Top + AY))) shl 16)));
end;

function AddPanel(AParent: TWinControl): TPanel;
begin
  Result := TPanel.Create(AParent);
  Result.BevelOuter := bvNone;
  Result.Align := alClient;
  Result.Parent := AParent;
  Result.HandleNeeded;
end;

procedure TWin32FullClientTest.TestOnWindows10TheClientIsTheWholeWindow;
var
  f: TFcForm;
  r: TRect;
  c: TPoint;
begin
  // Red if the full-client branch of WM_NCCALCSIZE goes (the top-only inset comes back), or if
  // WS_CAPTION is dropped from the model (no snap, no maximize from the shell).
  f := TFcForm(NewForm);
  r := WinRect(f.Handle);
  c := ClientSize(f.Handle);
  AssertEquals('client width = window width', r.Width, c.X);
  AssertEquals('client height = window height', r.Height, c.Y);
  AssertEquals('the window keeps the width it was given', 460, r.Width);
  AssertEquals('and the height', 300, r.Height);
  AssertTrue('WS_THICKFRAME kept (the native resize loop)', HasStyle(f.Handle, WS_THICKFRAME));
  AssertTrue('WS_CAPTION kept (shadow, snap)', HasStyle(f.Handle, WS_CAPTION));
end;

procedure TWin32FullClientTest.TestOnWindows11TheTopOnlyInsetStays;
var
  f: TFcForm;
  r: TRect;
  c: TPoint;
begin
  // Red if Windows 11 is given the full-client model (it would lose its outer resize zone).
  UseOs(Ord(ofkHiddenBorder), True);
  f := TFcForm(NewForm);
  r := WinRect(f.Handle);
  c := ClientSize(f.Handle);
  AssertTrue('the sides are inset', c.X < r.Width);
  AssertTrue('the bottom is inset', c.Y < r.Height);
  AssertEquals('the top is not', r.Top, ClientTopOnScreen(f.Handle));
  AssertTrue('WS_CAPTION', HasStyle(f.Handle, WS_CAPTION));
end;

procedure TWin32FullClientTest.TestWindowFrameSystemBringsTheFrameBack;
var
  f: TFcForm;
  r: TRect;
  c: TPoint;
begin
  // Red if window-frame: system is not honoured through StyleOverride, or not live.
  f := TFcForm(NewForm('window-frame: system'));
  r := WinRect(f.Handle);
  c := ClientSize(f.Handle);
  AssertTrue('system: the sides are inset', c.X < r.Width);
  AssertEquals('system: the top is not', r.Top, ClientTopOnScreen(f.Handle));
  f.StyleOverride := 'window-frame: auto';
  Pump;
  r := WinRect(f.Handle);
  c := ClientSize(f.Handle);
  AssertEquals('auto again, live: the whole window', r.Width, c.X);
end;

procedure TWin32FullClientTest.TestVista7FramesOrDropsTheCaptionByComposition;
var
  f: TFcForm;
  r: TRect;
  c: TPoint;
begin
  // Red if Vista / 7 keep their glass frame by default, if composition off keeps WS_CAPTION
  // (legacy painting would draw a classic caption over ours), or if window-frame: system there
  // stops framing the top too.
  UseOs(Ord(ofkAeroGlass), True);
  f := TFcForm(NewForm);
  AssertEquals('7, composition on: the whole window', WinRect(f.Handle).Width, ClientSize(f.Handle).X);
  AssertTrue('7, composition on: WS_CAPTION', HasStyle(f.Handle, WS_CAPTION));

  UseOs(Ord(ofkAeroGlass), False);
  f.Perform(CM_TYNCENVIRONMENTCHANGED, 0, 0);   // what WM_DWMCOMPOSITIONCHANGED posts
  Pump;
  AssertEquals('7, composition off: still the whole window', WinRect(f.Handle).Width, ClientSize(f.Handle).X);
  AssertFalse('7, composition off: no WS_CAPTION', HasStyle(f.Handle, WS_CAPTION));
  AssertTrue('7, composition off: still resizable', HasStyle(f.Handle, WS_THICKFRAME));

  UseOs(Ord(ofkAeroGlass), True);
  f.StyleOverride := 'window-frame: system';
  Pump;
  r := WinRect(f.Handle);
  c := ClientSize(f.Handle);
  AssertTrue('7, system: the top is framed too', ClientTopOnScreen(f.Handle) > r.Top);
  AssertTrue('7, system: the sides', c.X < r.Width);
  AssertFalse('7, system: no WS_CAPTION (it would paint a caption above ours)', HasStyle(f.Handle, WS_CAPTION));
end;

procedure TWin32FullClientTest.TestTheFormAnswersTheEdgeCodesFromInside;
var
  f: TFcForm;
  w, h, z: Integer;
begin
  // Red if the form's hit test asks the system first in the full-client model and keeps a
  // phantom answer, or stops mapping its own outer zone.
  f := TFcForm(NewForm);
  w := WinW(f);
  h := WinH(f);
  z := f.Zone;
  AssertTrue('setup: a zone', z > 0);
  AssertEquals('left', HTLEFT, HitAt(f.Handle, f.Handle, 0, h div 2));
  AssertEquals('left, last px of the zone', HTLEFT, HitAt(f.Handle, f.Handle, z - 1, h div 2));
  AssertEquals('right', HTRIGHT, HitAt(f.Handle, f.Handle, w - 1, h div 2));
  AssertEquals('top', HTTOP, HitAt(f.Handle, f.Handle, w div 2, 0));
  AssertEquals('bottom', HTBOTTOM, HitAt(f.Handle, f.Handle, w div 2, h - 1));
  AssertEquals('top-left', HTTOPLEFT, HitAt(f.Handle, f.Handle, 0, 0));
  AssertEquals('top-right', HTTOPRIGHT, HitAt(f.Handle, f.Handle, w - 1, 0));
  AssertEquals('bottom-left', HTBOTTOMLEFT, HitAt(f.Handle, f.Handle, 0, h - 1));
  AssertEquals('bottom-right', HTBOTTOMRIGHT, HitAt(f.Handle, f.Handle, w - 1, h - 1));
  AssertEquals('just off the zone', HTCLIENT, HitAt(f.Handle, f.Handle, z, h div 2));
end;

procedure TWin32FullClientTest.TestAChildLetsTheZoneThroughAndKeepsTheRest;
var
  f: TFcForm;
  p, inner: TPanel;
  w, h, z: Integer;
begin
  // Red if the children are not hooked when the model is applied (the zone over them is theirs
  // and nothing resizes), or if they let through points off the zone (clicks stop reaching them).
  f := TFcForm(NewForm('', False));
  p := AddPanel(f);            // present when the model is first applied, at the show
  inner := AddPanel(p);
  f.Visible := True;
  Pump;
  w := WinW(f);
  h := WinH(f);
  z := f.Zone;
  AssertTrue('setup: the inner panel covers the right edge',
    WinRect(inner.Handle).Right = WinRect(f.Handle).Right);
  AssertTrue('hooked', TyWin32EdgeHooked(inner.Handle));
  AssertEquals('right edge: through', HTTRANSPARENT, HitAt(inner.Handle, f.Handle, w - 1, h div 2));
  AssertEquals('left edge: through', HTTRANSPARENT, HitAt(inner.Handle, f.Handle, 0, h div 2));
  AssertEquals('bottom-right: through', HTTRANSPARENT, HitAt(inner.Handle, f.Handle, w - 1, h - 1));
  AssertEquals('top edge: through', HTTRANSPARENT, HitAt(p.Handle, f.Handle, w div 2, 0));
  AssertEquals('off the zone: the child''s', HTCLIENT, HitAt(inner.Handle, f.Handle, z, h div 2));
  AssertEquals('the middle: the child''s', HTCLIENT, HitAt(inner.Handle, f.Handle, w div 2, h div 2));
end;

procedure TWin32FullClientTest.TestAChildWithTheMouseCapturedKeepsTheZone;
var
  f: TFcForm;
  p: TPanel;
begin
  // Red if the capture check goes: a drag that began in a child (a selection) and crosses the
  // edge would be handed to the form halfway.
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  Windows.SetCapture(p.Handle);
  try
    AssertEquals('captured: the child''s', HTCLIENT, HitAt(p.Handle, f.Handle, WinW(f) - 1, WinH(f) div 2));
  finally
    Windows.ReleaseCapture;
  end;
  AssertEquals('released: through again', HTTRANSPARENT, HitAt(p.Handle, f.Handle, WinW(f) - 1, WinH(f) div 2));
end;

procedure TWin32FullClientTest.TestAChildCreatedLaterDeepInsideIsCovered;
var
  f: TFcForm;
  p, inner: TPanel;
  e: TEdit;
begin
  // Red if creation is not watched (EVENT_OBJECT_CREATE): only what existed at the apply would
  // let the zone through.
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  inner := AddPanel(p);
  e := TEdit.Create(f);
  e.Parent := inner;
  e.AutoSize := False;
  e.SetBounds(inner.ClientWidth - 120, 40, 120, 24);
  e.HandleNeeded;
  Pump;
  AssertTrue('the panel made after the apply', TyWin32EdgeHooked(inner.Handle));
  AssertTrue('the edit inside it', TyWin32EdgeHooked(e.Handle));
  AssertEquals('the edit''s outer pixel: through', HTTRANSPARENT,
    HitAt(e.Handle, f.Handle, WinW(f) - 1, WinRect(e.Handle).Top - WinRect(f.Handle).Top + 5));
  AssertEquals('the edit''s body: the edit''s', HTCLIENT,
    HitAt(e.Handle, f.Handle, WinW(f) - 60, WinRect(e.Handle).Top - WinRect(f.Handle).Top + 5));
end;

procedure TWin32FullClientTest.TestARecreatedHandleIsCovered;
var
  f: TFcForm;
  e: TEdit;
  old: HWND;
begin
  // Red if a recreated handle is not picked up (the hook dies with the old one).
  f := TFcForm(NewForm);
  e := TEdit.Create(f);
  e.Parent := f;
  e.SetBounds(f.ClientWidth - 120, 40, 120, 24);
  e.HandleNeeded;
  Pump;
  old := e.Handle;
  AssertTrue('setup: hooked', TyWin32EdgeHooked(old));
  RecreateWnd(e);
  e.HandleNeeded;
  Pump;
  AssertTrue('a new handle', e.Handle <> old);
  AssertTrue('the new handle is hooked', TyWin32EdgeHooked(e.Handle));
  AssertFalse('the old one is gone from the list', TyWin32EdgeHooked(old));
end;

procedure TWin32FullClientTest.TestARawChildWindowIsCovered;
var
  f: TFcForm;
  p: TPanel;
  w: HWND;
begin
  // Red if creation itself is not watched (EVENT_OBJECT_CREATE). Every LCL handle is also
  // SetParent'ed once it exists (TWin32WSWinControl.AddControl), so the parent-change hook alone
  // catches those; a window made straight with CreateWindowEx under the form -- what foreign code
  // and native controls' own inner windows do -- gets no SetParent.
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  w := CreateWindowExW(0, 'STATIC', nil, WS_CHILD or WS_VISIBLE, p.ClientWidth - 80, 20, 80, 30,
    p.Handle, 0, HInstance, nil);
  try
    Pump;
    AssertTrue('a raw child is hooked', TyWin32EdgeHooked(w));
  finally
    DestroyWindow(w);
  end;
  AssertFalse('and dropped with its window', TyWin32EdgeHooked(w));
end;

procedure TWin32FullClientTest.TestAHandleMovedInIsCoveredAndMovedOutIsReleased;
var
  f: TFcForm;
  other: TForm;
  p: TPanel;
  e: TEdit;
begin
  // Red if a live handle moved in with SetParent is not caught (the LCL itself recreates the
  // handle on a re-parent, but ParentWindow and foreign code do not), or if one moved out keeps
  // the hook.
  f := TFcForm(NewForm);
  p := AddPanel(f);
  other := TForm.CreateNew(nil);
  FForms.Add(other);
  other.SetBounds(-4000, -3000, 300, 200);
  other.Visible := True;
  e := TEdit.Create(other);
  e.Parent := other;
  e.HandleNeeded;
  Pump;
  AssertFalse('setup: not hooked on a plain form', TyWin32EdgeHooked(e.Handle));
  Windows.SetParent(e.Handle, p.Handle);
  Pump;
  AssertTrue('moved in: hooked', TyWin32EdgeHooked(e.Handle));
  Windows.SetParent(e.Handle, other.Handle);
  Pump;
  AssertFalse('moved out: released', TyWin32EdgeHooked(e.Handle));
end;

procedure TWin32FullClientTest.TestLeavingTheModelTakesTheHooksOff;
var
  f: TFcForm;
  p: TPanel;
begin
  // Red if leaving the full-client model leaves the children hooked, or coming back does not
  // hook them again.
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  f.Resizable := False;
  f.Resizable := True;
  AssertTrue('setup: hooked', TyWin32EdgeHooked(p.Handle));
  f.StyleOverride := 'window-frame: system';
  Pump;
  AssertFalse('system frame: released', TyWin32EdgeHooked(p.Handle));
  f.StyleOverride := '';
  Pump;
  AssertTrue('auto: hooked again', TyWin32EdgeHooked(p.Handle));
  f.Resizable := False;
  AssertFalse('fixed: released', TyWin32EdgeHooked(p.Handle));
  AssertTrue('fixed: the child keeps its edge', HTTRANSPARENT <> HitAt(p.Handle, f.Handle, WinW(f) - 1, WinH(f) div 2));
  f.Resizable := True;
  AssertTrue('resizable: hooked again', TyWin32EdgeHooked(p.Handle));
end;

procedure TWin32FullClientTest.TestMaximizedAndFixedWindowsHaveNoZone;
var
  f: TFcForm;
  p: TPanel;

  function RightMid(AWnd: HWND): LRESULT;
  var r: TRect;
  begin
    r := WinRect(f.Handle);
    Result := HitAt(AWnd, f.Handle, r.Width - 1, r.Height div 2);
  end;

begin
  // Red if a maximized or fixed window keeps the zone (its outer pixels would resize nothing,
  // or a maximized window's edge would start a resize).
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  f.WindowState := wsMaximized;
  Pump;
  AssertTrue('setup: maximized', f.WindowState = wsMaximized);
  AssertTrue('maximized: the child keeps the edge', HTTRANSPARENT <> RightMid(p.Handle));
  AssertTrue('maximized: the form answers no edge code', RightMid(f.Handle) in [HTCLIENT, HTCAPTION]);
  f.WindowState := wsNormal;
  Pump;
  AssertEquals('restored: through again', HTTRANSPARENT, RightMid(p.Handle));
  AssertEquals('restored: the form''s edge', HTRIGHT, RightMid(f.Handle));
  f.Resizable := False;
  AssertTrue('fixed: the form answers no edge code', RightMid(f.Handle) in [HTCLIENT, HTCAPTION]);
  // a fixed window's child keeps its edge pixels: its own cursor and its own clicks there
  AssertTrue('fixed: the child keeps the edge', HTTRANSPARENT <> RightMid(p.Handle));
end;

procedure TWin32FullClientTest.TestDestroyingTheFormLeavesNoHook;
var
  f: TFcForm;
  p, inner: TPanel;
  before: Integer;
begin
  // Red if a destroyed child's hook state is not dropped (a stale entry, a dangling window).
  before := TyWin32EdgeHookCount;
  f := TFcForm(NewForm);
  p := AddPanel(f);
  inner := AddPanel(p);
  Pump;
  AssertTrue('setup: hooked', TyWin32EdgeHooked(inner.Handle));
  AssertTrue('setup: counted', TyWin32EdgeHookCount >= before + 2);
  inner.Free;                       // a child first
  AssertEquals('one child gone', before + 1, TyWin32EdgeHookCount);
  FForms.Remove(f);
  f.Free;                           // then the form with the rest
  Pump;
  AssertEquals('nothing left', before, TyWin32EdgeHookCount);
end;

procedure TWin32FullClientTest.TestAnEmbeddedTyFormIsTheHostsChild;
var
  host: TFcForm;
  p: TPanel;
  inner: TFcForm;
  innerPanel: TPanel;
begin
  // Red if an embedded TTyForm's own model is taken for the host's: its children must let the
  // HOST's zone through, and only that.
  host := TFcForm(NewForm);
  p := AddPanel(host);
  inner := TFcForm.CreateNew(nil);
  FForms.Insert(0, inner);   // freed after the host has let go of it
  inner.Parent := p;
  inner.BorderStyle := bsNone;
  inner.Align := alRight;
  inner.Width := 150;
  inner.Visible := True;
  innerPanel := AddPanel(inner);
  Pump;
  AssertTrue('setup: the embedded form is a child window', HasStyle(inner.Handle, WS_CHILD));
  AssertTrue('the embedded form is hooked by the host', TyWin32EdgeHooked(inner.Handle));
  AssertTrue('and its child', TyWin32EdgeHooked(innerPanel.Handle));
  AssertEquals('the host''s right edge: through', HTTRANSPARENT,
    HitAt(innerPanel.Handle, host.Handle, WinW(host) - 1, WinH(host) div 2));
  AssertTrue('the embedded form''s own left edge, mid-host: the child''s',
    HTTRANSPARENT <> HitAt(innerPanel.Handle, host.Handle, WinW(host) - 150, WinH(host) div 2));
  AssertEquals('the embedded form itself at the host''s right edge: through', HTTRANSPARENT,
    HitAt(inner.Handle, host.Handle, WinW(host) - 1, WinH(host) div 2));
  inner.Parent := nil;
end;

procedure TWin32FullClientTest.TestAnEmbeddedTyFormAdoptedBeforeItsOwnFrameNeverTakesTheHostsEdge;
var
  host, inner: TFcForm;
  p: TPanel;
begin
  // Red if the embedded form's own NC subclass, put on after the host adopted its handle (so on
  // top of the edge hook), answers the host's edge itself: HTRIGHT there resizes the embedded
  // form inside the host instead of the host.
  host := TFcForm(NewForm);
  p := AddPanel(host);
  Pump;
  inner := TFcForm.CreateNew(nil);
  FForms.Insert(0, inner);
  inner.BorderStyle := bsNone;
  inner.Parent := p;
  inner.Align := alRight;
  inner.Width := 150;
  inner.HandleNeeded;
  Pump;                        // adopted by the host here ...
  AssertTrue('setup: adopted before it was shown', TyWin32EdgeHooked(inner.Handle));
  inner.Visible := True;       // ... and its own frame applied after
  Pump;
  AssertEquals('right edge, middle: through', HTTRANSPARENT,
    HitAt(inner.Handle, host.Handle, WinW(host) - 1, WinH(host) div 2));
  AssertEquals('top-right corner: through', HTTRANSPARENT,
    HitAt(inner.Handle, host.Handle, WinW(host) - 1, 3));
  AssertTrue('its left edge, mid-host: not the host''s zone',
    HTTRANSPARENT <> HitAt(inner.Handle, host.Handle, WinW(host) - 150, WinH(host) div 2));
  inner.Parent := nil;
end;

procedure TWin32FullClientTest.TestTop11ModelHooksNothing;
var
  f: TFcForm;
  p: TPanel;
begin
  // Red if the hooks go on where the zone is outside the window (11): every child would pay for
  // a check that never answers.
  UseOs(Ord(ofkHiddenBorder), True);
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  AssertFalse('11: not hooked', TyWin32EdgeHooked(p.Handle));
end;

procedure TWin32FullClientTest.TestTheChildAndTheFormAgreeOnEveryZonePixel;
var
  f: TFcForm;
  p: TPanel;
  w, h, z: Integer;

  procedure Check(const AName: string; AX, AY: Integer; AFormHit: LRESULT);
  var child: LRESULT;
  begin
    child := HitAt(p.Handle, f.Handle, AX, AY);
    AssertEquals(AName + ': the form', AFormHit, HitAt(f.Handle, f.Handle, AX, AY));
    if AFormHit = HTCLIENT then
      AssertEquals(AName + ': the child keeps it', HTCLIENT, child)
    else
      AssertEquals(AName + ': the child lets it through', HTTRANSPARENT, child);
  end;

begin
  // Red if the child's zone and the form's mapper differ by a pixel anywhere (they did on the
  // right and bottom: 5 px against 6, so a click there fell through to the form as client).
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  w := WinW(f);
  h := WinH(f);
  z := f.Zone;
  Check('left, innermost zone px', z - 1, h div 2, HTLEFT);
  Check('left, first px off it', z, h div 2, HTCLIENT);
  Check('right, innermost zone px', w - z, h div 2, HTRIGHT);
  Check('right, first px off it', w - z - 1, h div 2, HTCLIENT);
  Check('top, innermost zone px', w div 2, z - 1, HTTOP);
  Check('top, first px off it', w div 2, z, HTCLIENT);
  Check('bottom, innermost zone px', w div 2, h - z, HTBOTTOM);
  Check('bottom, first px off it', w div 2, h - z - 1, HTCLIENT);
  Check('top-left corner, inner', z - 1, z - 1, HTTOPLEFT);
  Check('top-right corner, inner', w - z, z - 1, HTTOPRIGHT);
  Check('bottom-left corner, inner', z - 1, h - z, HTBOTTOMLEFT);
  Check('bottom-right corner, inner', w - z, h - z, HTBOTTOMRIGHT);
end;

type
  TDwmGetAttr = function(h: HWND; a: DWORD; pv: Pointer; cb: DWORD): HRESULT; stdcall;

var
  GDwmGetAttr: TDwmGetAttr = nil;
  GDwmTried: Boolean = False;

{ The VISIBLE window as the DWM has it (DWMWA_EXTENDED_FRAME_BOUNDS) -- a source the library
  does not read. Falls back to the window rect where the DWM gives none. }
function VisibleRect(AWnd: HWND): TRect;
var
  r: Windows.RECT;
  lib: HMODULE;
begin
  if not GDwmTried then
  begin
    GDwmTried := True;
    lib := LoadLibrary('dwmapi.dll');
    if lib <> 0 then Pointer(GDwmGetAttr) := GetProcAddress(lib, 'DwmGetWindowAttribute');
  end;
  if Assigned(GDwmGetAttr) and (GDwmGetAttr(AWnd, 9, @r, SizeOf(r)) = 0) then
    Result := Rect(r.Left, r.Top, r.Right, r.Bottom)
  else
    Result := WinRect(AWnd);
end;

procedure TWin32FullClientTest.TestTheLclSizeIsTheVisibleWindowOnEveryModel;
const
  Css: array[0..2] of string = ('', 'window-frame: system', 'window-shadow: false');
  Ppi: array[0..0] of Integer = (96);   // the runner is not DPI aware: 144 is tested through the seam
var
  i, k, round, w, h: Integer;
  f: TFcForm;
  v0, v: TRect;
  tag: string;

  function NewSized(AW, AH: Integer): TFcForm;
  begin
    Result := TFcForm.CreateNew(nil);
    FForms.Add(Result);
    if Css[i] <> '' then Result.StyleOverride := Css[i];
    Result.SetBounds(-4000, -4000, AW, AH);
    Result.Visible := True;
    Pump;
  end;

  procedure CheckSize(const AWhat: string; AW, AH: Integer);
  begin
    v := VisibleRect(f.Handle);
    AssertEquals(tag + AWhat + ': the visible window is as wide', AW, v.Width);
    AssertEquals(tag + AWhat + ': and as high', AH, v.Height);
    AssertEquals(tag + AWhat + ': Width reads it back', AW, f.Width);
    AssertEquals(tag + AWhat + ': Height reads it back', AH, f.Height);
  end;

begin
  // Red if the LCL's size of a TTyForm is anything but its visible window: before #313's fix
  // the LCL added / subtracted the frame of the window style (16 x 39 for WS_CAPTION |
  // WS_THICKFRAME at 96 dpi) that a TTyForm does not have, so a size saved on close and set on
  // the next start came up 16 x 39 smaller every time, and Width := 800 made it 816.
  for k := Low(Ppi) to High(Ppi) do
  begin
    ScreenInfo.PixelsPerInchX := Ppi[k];
    ScreenInfo.PixelsPerInchY := Ppi[k];
    try
      for i := Low(Css) to High(Css) do
      begin
        tag := Format('[%s @%d] ', [Css[i], Ppi[k]]);
        f := NewSized(420, 300);
        CheckSize('designed 420 x 300', 420, 300);

        for round := 1 to 3 do
        begin
          w := f.Width;
          h := f.Height;
          FForms.Remove(f);
          f.Free;
          Pump;
          f := NewSized(w, h);
          CheckSize(Format('saved and restored, round %d', [round]), 420, 300);
        end;

        f.Width := 800;
        Pump;
        CheckSize('Width := 800', 800, 300);

        f.ClientWidth := 600;
        Pump;
        AssertEquals(tag + 'ClientWidth := 600: the client', 600, ClientSize(f.Handle).X);
        AssertEquals(tag + 'and ClientWidth reads it back', 600, f.ClientWidth);
        AssertEquals(tag + 'and Width is the visible window', VisibleRect(f.Handle).Width, f.Width);

        f.Width := 420;
        Pump;
        f.Constraints.MinWidth := 500;
        f.Width := 400;
        Pump;
        CheckSize('MinWidth 500, Width := 400', 500, 300);
        f.Constraints.MinWidth := 0;

        v0 := WinRect(f.Handle);
        f.EngineToggleMaximize;
        Pump;
        AssertEquals(tag + 'engine-maximized: Width is the work area',
          Screen.MonitorFromWindow(f.Handle).WorkareaRect.Width, f.Width);
        f.EngineToggleMaximize;
        Pump;
        AssertTrue(tag + 'engine maximize -> restore: the same rect, ' + RectStr(v0) + ' vs ' + RectStr(WinRect(f.Handle)),
          SameRect(v0, WinRect(f.Handle)));
        CheckSize('after the engine''s restore', 500, 300);

        ShowWindow(f.Handle, SW_MAXIMIZE);
        Pump;
        ShowWindow(f.Handle, SW_RESTORE);
        Pump;
        AssertTrue(tag + 'native maximize -> restore: the same rect, ' + RectStr(v0) + ' vs ' + RectStr(WinRect(f.Handle)),
          SameRect(v0, WinRect(f.Handle)));
        CheckSize('after the native restore', 500, 300);

        FForms.Remove(f);
        f.Free;
        Pump;
      end;
    finally
      ScreenInfo.PixelsPerInchX := 96;
      ScreenInfo.PixelsPerInchY := 96;
    end;
  end;

  // A WS_CAPTION flip that keeps the client: shadow off and on again keeps the size.
  f := TFcForm(NewForm);
  f.StyleOverride := 'window-shadow: false';
  Pump;
  f.StyleOverride := '';
  Pump;
  CheckSize('shadow off -> on', 460, 300);
  // And a model change keeps the VISIBLE size: full-client -> top-only -> full-client.
  f.StyleOverride := 'window-frame: system';
  Pump;
  CheckSize('to the system frame', 460, 300);
  f.StyleOverride := '';
  Pump;
  CheckSize('and back', 460, 300);
end;

procedure TWin32FullClientTest.TestADpiChangeLandsOnTheSuggestedRect;
var
  f: TFcForm;
  r0, r: TRect;
  wr: Windows.RECT;
  wasScaled: Boolean;
begin
  // Red if a DPI change is converted with a stale frame. The LCL does not take the rect the
  // system suggests: it scales its own (frameless) size and converts that back to a window with
  // the frame of the window's style -- so with a stale style the window grows by that frame on
  // every change. A change to 144 dpi and back must land the window where it was, and the 144 dpi
  // window must be one and a half times it (within the rounding of the frame).
  wasScaled := Application.Scaled;
  Application.Scaled := True;
  try
    f := TFcForm(NewForm);
    r0 := WinRect(f.Handle);
    wr.Left := r0.Left; wr.Top := r0.Top;
    wr.Right := r0.Left + MulDiv(r0.Width, 144, 96); wr.Bottom := r0.Top + MulDiv(r0.Height, 144, 96);
    SendMessage(f.Handle, WM_DPICHANGED, MAKEWPARAM(144, 144), LPARAM(@wr));
    Pump;
    r := WinRect(f.Handle);
    AssertTrue('144 dpi: about one and a half times, ' + RectStr(r0) + ' -> ' + RectStr(r),
      (Abs(r.Width - MulDiv(r0.Width, 144, 96)) <= 12) and (Abs(r.Height - MulDiv(r0.Height, 144, 96)) <= 24));
    AssertEquals('144 dpi: the client is the window', r.Width, ClientSize(f.Handle).X);
    wr.Left := r0.Left; wr.Top := r0.Top; wr.Right := r0.Right; wr.Bottom := r0.Bottom;
    SendMessage(f.Handle, WM_DPICHANGED, MAKEWPARAM(96, 96), LPARAM(@wr));
    Pump;
    r := WinRect(f.Handle);
    AssertEquals('96 dpi again: the width it had', r0.Width, r.Width);
    AssertEquals('and the height', r0.Height, r.Height);
  finally
    Application.Scaled := wasScaled;
  end;
end;

procedure TWin32FullClientTest.TestTheCompositionMessageMakesTheFormChooseAgain;
var
  f: TFcForm;
begin
  // Red if WM_DWMCOMPOSITIONCHANGED is not turned into a new choice of model (Vista / 7 switching
  // composition off would keep a WS_CAPTION that legacy painting draws a caption for).
  UseOs(Ord(ofkAeroGlass), True);
  f := TFcForm(NewForm);
  AssertTrue('composition on: WS_CAPTION', HasStyle(f.Handle, WS_CAPTION));
  UseOs(Ord(ofkAeroGlass), False);
  SendMessage(f.Handle, WM_DWMCOMPOSITIONCHANGED, 0, 0);
  Pump;
  AssertFalse('composition off: no WS_CAPTION', HasStyle(f.Handle, WS_CAPTION));
  UseOs(Ord(ofkAeroGlass), True);
  SendMessage(f.Handle, WM_DWMCOMPOSITIONCHANGED, 0, 0);
  Pump;
  AssertTrue('on again: WS_CAPTION again', HasStyle(f.Handle, WS_CAPTION));
end;

procedure TWin32FullClientTest.TestAnEntryCutOutOfTheChainIsDroppedWithItsWindow;
var
  f: TFcForm;
  p: TPanel;
  e: TEdit;
  w: HWND;
  lclProc: LONG_PTR;
  before: Integer;
begin
  // Red if an entry whose window died without our WM_NCDESTROY -- foreign code put back the proc
  // it saw, cutting ours out -- stays in the list (a reused HWND value would later get a dead
  // proc restored on it).
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  before := TyWin32EdgeHookCount;
  e := TEdit.Create(f);
  e.Parent := p;
  e.HandleNeeded;
  w := e.Handle;
  lclProc := GetWindowLongPtrW(w, GWLP_WNDPROC);   // the LCL's, before we adopt it
  Pump;
  AssertTrue('setup: adopted', TyWin32EdgeHooked(w));
  SetWindowLongPtrW(w, GWLP_WNDPROC, lclProc);      // foreign code cuts us out
  e.Free;
  Pump;
  AssertEquals('the dead entry is gone', before, TyWin32EdgeHookCount);
end;

procedure TWin32FullClientTest.TestAChildMadeTopLevelInPlaceIsReleased;
var
  f: TFcForm;
  p: TPanel;
  w: HWND;
  st: PtrInt;
begin
  // Red if a hooked child that foreign code turns into a top-level window without recreating it
  // keeps the edge hook (the event filter used to drop it before the release).
  f := TFcForm(NewForm);
  p := AddPanel(f);
  Pump;
  w := CreateWindowExW(0, 'STATIC', nil, WS_CHILD or WS_VISIBLE, 0, 0, 50, 50, p.Handle, 0, HInstance, nil);
  try
    Pump;
    AssertTrue('setup: hooked', TyWin32EdgeHooked(w));
    st := GetWindowLongPtr(w, GWL_STYLE);
    SetWindowLongPtr(w, GWL_STYLE, (st and not WS_CHILD) or WS_POPUP);
    Windows.SetParent(w, 0);
    Pump;
    AssertFalse('a top-level now: released', TyWin32EdgeHooked(w));
  finally
    DestroyWindow(w);
  end;
end;

procedure TWin32FullClientTest.TestTheEventHooksLiveOnlyWhileAFormAdopts;
var
  f: TFcForm;
begin
  // Red if the WinEvent hooks outlive the last form that adopts children (every window the
  // process creates would go on paying for them), or are not back for the next one.
  f := TFcForm(NewForm);
  AssertTrue('a full-client form: hooked', TyWin32EdgeEventsHooked);
  FForms.Remove(f);
  f.Free;
  Pump;
  AssertFalse('the last one gone: unhooked', TyWin32EdgeEventsHooked);
  UseOs(Ord(ofkHiddenBorder), True);
  f := TFcForm(NewForm);
  AssertFalse('a top-only form alone: none', TyWin32EdgeEventsHooked);
  UseOs(Ord(ofkThinFrame), True);
  f.StyleOverride := 'border-radius: 0';   // any re-apply chooses the model again
  Pump;
  AssertTrue('the same form full-client: hooked again', TyWin32EdgeEventsHooked);
end;

function WorkArea(f: TFcForm): TRect;
begin
  Result := Screen.MonitorFromWindow(f.Handle).WorkareaRect;
end;

procedure TWin32FullClientTest.TestAWriteWhileNativelyMaximizedKeepsTheWorkArea;
var
  f: TFcForm;
  wa, v: TRect;
begin
  // Red if a size written to a window the system maximized uses the normal inset while the
  // reading uses the maximized one: Height := Height - 1 left the work area's right 8 px and
  // bottom 9 px uncovered.
  f := TFcForm(NewForm);
  ShowWindow(f.Handle, SW_MAXIMIZE);
  Pump;
  wa := WorkArea(f);
  AssertTrue('setup: maximized by the system', IsZoomed(f.Handle));
  f.Height := f.Height - 1;
  Pump;
  v := VisibleRect(f.Handle);
  // still maximized: it keeps covering the work area, every edge of it
  AssertTrue('setup: still maximized', IsZoomed(f.Handle));
  AssertTrue('the visible window is the work area: ' + RectStr(v) + ' vs ' + RectStr(wa), SameRect(v, wa));
  ShowWindow(f.Handle, SW_RESTORE);
  Pump;
end;

procedure TWin32FullClientTest.TestAnEmbeddedResizableFormIsItsSize;
var
  host, inner: TFcForm;
  p: TPanel;
  r: TRect;
begin
  // Red if an embedded resizable TTyForm keeps a frame style: the LCL then adds that frame to the
  // size it is given (Width := 400 made a 414 x 314 window).
  host := TFcForm(NewForm);
  p := AddPanel(host);
  inner := TFcForm.CreateNew(nil);
  FForms.Insert(0, inner);
  inner.Parent := p;
  inner.Visible := True;
  Pump;
  AssertTrue('setup: resizable', inner.Resizable);
  inner.Width := 400;
  inner.Height := 300;
  Pump;
  r := WinRect(inner.Handle);
  AssertEquals('window width', 400, r.Width);
  AssertEquals('window height', 300, r.Height);
  AssertEquals('client width', 400, ClientSize(inner.Handle).X);
  AssertEquals('client height', 300, ClientSize(inner.Handle).Y);
  AssertEquals('Width', 400, inner.Width);
  AssertEquals('Height', 300, inner.Height);
  inner.Parent := nil;
end;

type
  TTyAdjustForDpiFn = function(lpRect: PRect; dwStyle: DWORD; bMenu: BOOL; dwExStyle: DWORD;
    dpi: UINT): BOOL; stdcall;

procedure TWin32FullClientTest.TestTheTopOnlyInsetIsTheFrameAtTheWindowsDpi;
var
  f: TFcForm;
  adj: TTyAdjustForDpiFn;
  r: Windows.RECT;
  ins: TSize;
begin
  // Red if the invisible frame is not worked out at the DPI the window is framed at: here 144,
  // through the seam -- the runner itself is not DPI aware, so a "144 dpi" run is a 96 one.
  Pointer(adj) := GetProcAddress(GetModuleHandle('user32.dll'), 'AdjustWindowRectExForDpi');
  if not Assigned(adj) then begin Ignore('no AdjustWindowRectExForDpi before 10 1607'); Exit; end;
  r.Left := 0; r.Top := 0; r.Right := 0; r.Bottom := 0;
  adj(@r, WS_POPUP or WS_CAPTION or WS_THICKFRAME, False, 0, 144);
  TyWin32TestFrameDpi := 144;
  try
    f := TFcForm(NewForm('window-frame: system'));
    ins := TyWin32FormInsetOf(f);
    AssertEquals('width: left and right frame at 144 less the visible line each',
      (-r.Left - 1) + (r.Right - 1), ins.cx);
    AssertEquals('height: the bottom frame at 144 less the line', r.Bottom - 1, ins.cy);
  finally
    TyWin32TestFrameDpi := 0;
  end;
end;

procedure TWin32FullClientTest.TestOn8TheSystemFrameIsSeen;
var
  f: TFcForm;
  ins: TSize;
begin
  // Red if Windows 8 / 8.1's opaque sizing frame is taken for invisible: window-frame: system
  // would then make the window look 14 x 7 smaller than its Width / Height there.
  UseOs(Ord(ofkThinFrame), True);
  TyTestOsFrame.SizingFrameVisible := True;
  try
    f := TFcForm(NewForm('window-frame: system'));
    ins := TyWin32FormInsetOf(f);
    AssertEquals('8: nothing left out of the width', 0, ins.cx);
    AssertEquals('nor the height', 0, ins.cy);
    AssertEquals('so the window is Width wide', f.Width, WinW(f));
  finally
    TyTestOsFrame.SizingFrameVisible := False;
  end;
  f := TFcForm(NewForm('window-frame: system'));
  AssertTrue('10: the invisible frame is left out', TyWin32FormInsetOf(f).cx > 0);
end;

procedure TWin32FullClientTest.TestAMinimizedFormReadsItsNormalSize;
var
  f: TFcForm;
  w, h: Integer;
begin
  // Red if a minimized window is read from its iconic rect (or with the wrong inset) instead of
  // the rect it comes back to.
  f := TFcForm(NewForm('window-frame: system'));
  ShowWindow(f.Handle, SW_MINIMIZE);
  Pump;
  AssertTrue('setup: minimized', IsIconic(f.Handle));
  LCLIntf.GetWindowSize(f.Handle, w, h);
  AssertEquals('the size it comes back to: width', 460, w);
  AssertEquals('height', 300, h);
  ShowWindow(f.Handle, SW_RESTORE);
  Pump;
  AssertEquals('restored: Width', 460, f.Width);
end;

procedure TWin32FullClientTest.TestADesigningFormKeepsTheLclRule;
var
  f: TFcForm;
  w, h: Integer;
  r: TRect;
  fr: Windows.RECT;
begin
  // Red if a TTyForm on the design surface is sized by the new rule: the IDE writes its
  // Width / Height into every .lfm, and must read and write them as it does a TForm's.
  f := TFcForm.CreateNew(nil);
  FForms.Add(f);
  f.Designing;
  f.SetBounds(-4000, -4000, 420, 300);
  f.HandleNeeded;
  Pump;
  r := WinRect(f.Handle);
  fr.Left := 0; fr.Top := 0; fr.Right := 0; fr.Bottom := 0;
  AdjustWindowRectEx(@fr, DWORD(GetWindowLongPtr(f.Handle, GWL_STYLE)), False,
    DWORD(GetWindowLongPtr(f.Handle, GWL_EXSTYLE)));
  AssertEquals('the window is the size plus the style''s frame, as a TForm''s',
    420 + (fr.Right - fr.Left), r.Width);
  AssertEquals('height too', 300 + (fr.Bottom - fr.Top), r.Height);
  LCLIntf.GetWindowSize(f.Handle, w, h);
  AssertEquals('and reads back 420', 420, w);
  AssertEquals('and 300', 300, h);
end;

procedure TWin32FullClientTest.TestTheMaxTrackSizeIsTheVisibleSize;
var
  f: TFcForm;
  mmi: TMinMaxInfo;
  ins: TSize;
  i: Integer;
const
  Css: array[0..1] of string = ('', 'window-frame: system');
begin
  // Red if Constraints.MaxWidth / MaxHeight are turned into track sizes with the style's frame.
  for i := Low(Css) to High(Css) do
  begin
    f := TFcForm(NewForm(Css[i]));
    f.Constraints.MaxWidth := 600;
    f.Constraints.MaxHeight := 400;
    ins := TyWin32FormInsetOf(f);
    FillChar(mmi, SizeOf(mmi), 0);
    SendMessage(f.Handle, WM_GETMINMAXINFO, 0, LPARAM(@mmi));
    AssertEquals(Css[i] + ': max track width', 600 + ins.cx, mmi.ptMaxTrackSize.X);
    AssertEquals(Css[i] + ': max track height', 400 + ins.cy, mmi.ptMaxTrackSize.Y);
  end;
end;

procedure TWin32FullClientTest.TestAModelChangeWhileMaximizedOrMinimizedKeepsTheRestoredSize;
var
  f: TFcForm;
  v: TRect;
begin
  // Red if a model change while the system has the window maximized or minimized leaves the
  // rect it is restored to as it was: the visible size then changes once, on the restore, by the
  // difference of the invisible frames.
  f := TFcForm(NewForm);
  ShowWindow(f.Handle, SW_MAXIMIZE);
  Pump;
  f.StyleOverride := 'window-frame: system';
  Pump;
  ShowWindow(f.Handle, SW_RESTORE);
  Pump;
  v := VisibleRect(f.Handle);
  AssertEquals('maximized, then restored: the visible width', 460, v.Width);
  AssertEquals('and height', 300, v.Height);
  AssertEquals('Width', 460, f.Width);

  ShowWindow(f.Handle, SW_MINIMIZE);
  Pump;
  f.StyleOverride := '';
  Pump;
  ShowWindow(f.Handle, SW_RESTORE);
  Pump;
  v := VisibleRect(f.Handle);
  AssertEquals('minimized, then restored: the visible width', 460, v.Width);
  AssertEquals('and height', 300, v.Height);
  AssertEquals('Height', 300, f.Height);
end;

procedure TWin32FullClientTest.TestWithoutTheSwapBothSidesKeepTheLclRule;
var
  f: TFcForm;
  w, h: Integer;
  fr: Windows.RECT;
begin
  // Red if, with a widgetset of the application's own (the class swap skipped), the writing side
  // keeps the new rule while the reading is the LCL's: Width then drifts on every write.
  TyWin32TestSwapWidgetset(False);
  try
    f := TFcForm(NewForm);
    f.Width := 500;
    Pump;
    AssertEquals('Width reads back what was written', 500, f.Width);
    fr.Left := 0; fr.Top := 0; fr.Right := 0; fr.Bottom := 0;
    AdjustWindowRectEx(@fr, DWORD(GetWindowLongPtr(f.Handle, GWL_STYLE)), False,
      DWORD(GetWindowLongPtr(f.Handle, GWL_EXSTYLE)));
    AssertEquals('and the window is it plus the style''s frame: the LCL''s rule on the writing side too',
      500 + (fr.Right - fr.Left), WinW(f));
    w := f.Width;
    h := f.Height;
    FForms.Remove(f);
    f.Free;
    Pump;
    f := TFcForm(NewForm);
    f.SetBounds(-4000, -4000, w, h);
    Pump;
    AssertEquals('saved and restored: the same Width', w, f.Width);
    AssertEquals('and Height', h, f.Height);
  finally
    TyWin32TestSwapWidgetset(True);
  end;
end;

procedure TWin32FullClientTest.TestAModelChangeKeepsTheVisibleTopLeft;
var
  f: TFcForm;
  v0, v: TRect;
begin
  // Red if a model change keeps the window's left where it was instead of the visible one: the
  // visible window jumped right by the invisible left frame (-3000 -> -2993).
  f := TFcForm(NewForm);
  v0 := VisibleRect(f.Handle);
  f.StyleOverride := 'window-frame: system';
  Pump;
  v := VisibleRect(f.Handle);
  AssertEquals('to the system frame: the visible left', v0.Left, v.Left);
  AssertEquals('the visible top', v0.Top, v.Top);
  AssertEquals('the visible width', v0.Width, v.Width);
  f.Resizable := False;
  f.Resizable := True;
  Pump;
  v := VisibleRect(f.Handle);
  AssertEquals('Resizable off and on: the visible left', v0.Left, v.Left);
  f.StyleOverride := '';
  Pump;
  v := VisibleRect(f.Handle);
  AssertEquals('and back: the visible left', v0.Left, v.Left);
  AssertEquals('the visible width', v0.Width, v.Width);
end;

procedure TWin32FullClientTest.TestTheEnginePutsTheVisibleRectOnTheWorkArea;
const
  Css: array[0..2] of string = ('', 'window-frame: system', 'window-shadow: false');
var
  i: Integer;
  f: TFcForm;
  wa, v: TRect;
begin
  // Red if the engine's maximize places the window rect on the work area: on the top-only model
  // the visible window then overhung it by the invisible frame (1927 x 1201 on 1920 x 1200).
  for i := Low(Css) to High(Css) do
  begin
    f := TFcForm(NewForm(Css[i]));
    f.EngineToggleMaximize;
    Pump;
    wa := WorkArea(f);
    v := VisibleRect(f.Handle);
    AssertTrue('[' + Css[i] + '] the visible rect is the work area: ' + RectStr(v) + ' vs ' + RectStr(wa),
      SameRect(v, wa));
    f.EngineToggleMaximize;
    Pump;
  end;
end;

procedure TWin32FullClientTest.TestAnEmptyWindowReadsAsEmpty;
var
  f: TFcForm;
  w, h: Integer;
  r: TRect;
begin
  // Red if the inset is taken off an empty window (the LCL's own reading does not): its size
  // would read negative.
  f := TFcForm(NewForm('window-frame: system'));
  f.Constraints.MinWidth := 0;
  f.Constraints.MinHeight := 0;
  SetWindowPos(f.Handle, 0, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE);
  r := WinRect(f.Handle);
  if (r.Width <> 0) or (r.Height <> 0) then
  begin
    Ignore('the system kept a size for the window: ' + RectStr(r));
    Exit;
  end;
  LCLIntf.GetWindowSize(f.Handle, w, h);
  AssertEquals('width', 0, w);
  AssertEquals('height', 0, h);
end;

{ A shown form ON the screen (the runner's desktop): the native maximize only runs there -- off
  the screen the title bar's maximize falls back to the engine's. }
function TWin32FullClientTest.NewOnScreen(const ACss: string): TObject;
var
  f: TFcForm;
  wa: TRect;
begin
  f := TFcForm.CreateNew(nil);
  FForms.Add(f);
  if ACss <> '' then f.StyleOverride := ACss;
  wa := Screen.PrimaryMonitor.WorkareaRect;
  f.SetBounds(wa.Left + 64, wa.Top + 64, 460, 300);
  f.Visible := True;
  Pump;
  Result := f;
end;

procedure TWin32FullClientTest.TestACodeMaximizeWithoutAFramePutsTheVisibleRectOnTheWorkArea;
const
  Css: array[0..3] of string = ('window-shadow: false', '', 'window-frame: system', 'window-shadow: false');
var
  i: Integer;
  f: TFcForm;
  wa, v, r0: TRect;
  tag: string;
begin
  // #326. Red if a maximize the SYSTEM runs on the window without a frame (no WS_CAPTION) gives it
  // the system's rect for a captionless window: the whole monitor and the frame around it --
  // measured (-7,-7,1927,1087) on a 1920 x 1040 work area, under the taskbar and onto the next
  // monitor. WindowState := wsMaximized in code is such a maximize, and so is SW_MAXIMIZE.
  for i := Low(Css) to High(Css) do
  begin
    tag := Format('[%s #%d] ', [Css[i], i]);
    f := TFcForm(NewOnScreen(Css[i]));
    r0 := WinRect(f.Handle);
    if i = High(Css) then
      ShowWindow(f.Handle, SW_MAXIMIZE)
    else
      f.WindowState := wsMaximized;
    Pump;
    wa := WorkArea(f);
    v := VisibleRect(f.Handle);
    AssertTrue(tag + 'maximized by the system', IsZoomed(f.Handle));
    AssertTrue(tag + 'the visible rect is the work area: ' + RectStr(v) + ' vs ' + RectStr(wa),
      SameRect(v, wa));
    AssertEquals(tag + 'Width', wa.Width, f.Width);
    AssertEquals(tag + 'Height', wa.Height, f.Height);
    AssertEquals(tag + 'ClientWidth', wa.Width, f.ClientWidth);
    f.WindowState := wsNormal;
    Pump;
    AssertTrue(tag + 'restored: the same rect, ' + RectStr(r0) + ' vs ' + RectStr(WinRect(f.Handle)),
      SameRect(r0, WinRect(f.Handle)));
    AssertEquals(tag + 'restored: Width', 460, f.Width);
    AssertEquals(tag + 'restored: Height', 300, f.Height);
  end;
end;

procedure TWin32FullClientTest.TestAMaximizedClientIsTheWindowItGot;
const
  Css: array[0..2] of string = ('', 'window-frame: system', 'window-shadow: false');
var
  i, path: Integer;
  f: TFcForm;
  wa, v, r0, c: TRect;
  p: Windows.POINT;
  cr: Windows.RECT;
  tag: string;
begin
  // #327. Red if a maximized window that Constraints.MaxWidth / MaxHeight keep smaller than the
  // work area has its client pinned to the whole work area: a 600 x 400 window read ClientWidth
  // 1920 and laid its content out beyond itself. The client is the window it got -- 600 x 400 at
  // the work area's corner -- on every model, through the title bar's maximize (the system's
  // where the window has a caption, the engine's without one) and through the engine's own
  // (a window off the screen).
  for path := 0 to 1 do
    for i := Low(Css) to High(Css) do
    begin
      tag := Format('[%s, %s] ', [Css[i], BoolToStr(path = 0, 'on screen', 'off screen')]);
      if path = 0 then
        f := TFcForm(NewOnScreen(Css[i]))
      else
        f := TFcForm(NewForm(Css[i]));
      f.Constraints.MaxWidth := 600;
      f.Constraints.MaxHeight := 400;
      Pump;
      r0 := WinRect(f.Handle);
      f.EngineToggleMaximize;
      Pump;
      wa := WorkArea(f);
      v := VisibleRect(f.Handle);
      AssertTrue(tag + 'the visible window is the maximum size at the work area''s corner: ' + RectStr(v),
        SameRect(v, Rect(wa.Left, wa.Top, wa.Left + 600, wa.Top + 400)));
      GetClientRect(f.Handle, @cr);
      p.X := 0;
      p.Y := 0;
      Windows.ClientToScreen(f.Handle, p);
      c := Rect(p.X, p.Y, p.X + cr.Right, p.Y + cr.Bottom);
      { the top-only model's engine maximize gives the DWM's 1 px line room inside the client }
      if (path = 1) and (Css[i] = 'window-frame: system') then
        InflateRect(c, 1, 0);
      if (path = 1) and (Css[i] = 'window-frame: system') then
        Inc(c.Bottom);
      AssertTrue(tag + 'the client is that window: ' + RectStr(c), SameRect(c, v));
      AssertEquals(tag + 'ClientWidth', cr.Right, f.ClientWidth);
      AssertEquals(tag + 'ClientHeight', cr.Bottom, f.ClientHeight);
      AssertEquals(tag + 'Width', 600, f.Width);
      AssertEquals(tag + 'Height', 400, f.Height);
      f.EngineToggleMaximize;
      Pump;
      AssertTrue(tag + 'restored: the same rect, ' + RectStr(r0) + ' vs ' + RectStr(WinRect(f.Handle)),
        SameRect(r0, WinRect(f.Handle)));
      AssertEquals(tag + 'restored: Width', 460, f.Width);
    end;
end;

procedure TWin32FullClientTest.TestTheTitleBarsMaximizeOnScreenOnEveryModel;
const
  Kinds: array[0..3] of TTyOsFrameKind = (ofkThinFrame, ofkThinFrame, ofkHiddenBorder, ofkThinFrame);
  Css: array[0..3] of string = ('', 'window-frame: system', '', 'window-shadow: false');
  Native: array[0..3] of Boolean = (True, True, True, False);
var
  i: Integer;
  f: TFcForm;
  wa, v, r0: TRect;
  tag: string;

  procedure CheckRestored(const AWhat: string);
  begin
    AssertFalse(tag + AWhat + ': not maximized by the system', IsZoomed(f.Handle));
    AssertTrue(tag + AWhat + ': WindowState', f.WindowState = wsNormal);
    AssertTrue(tag + AWhat + ': the same window rect, ' + RectStr(r0) + ' vs ' + RectStr(WinRect(f.Handle)),
      SameRect(r0, WinRect(f.Handle)));
    AssertEquals(tag + AWhat + ': Width', 460, f.Width);
    AssertEquals(tag + AWhat + ': Height', 300, f.Height);
  end;

begin
  // #330. The #313 assertions (TestTheEnginePutsTheVisibleRectOnTheWorkArea,
  // TestTheLclSizeIsTheVisibleWindowOnEveryModel) for the path users take: a form ON the screen,
  // maximized through the title bar's maximize. Every other test puts its form off the screen,
  // where that maximize falls back to the engine's; on the screen it is the system's wherever
  // the window has a caption (full-client, window-frame: system, Windows 11's top-only), and the
  // engine's without one (window-shadow: false).
  for i := Low(Css) to High(Css) do
  begin
    UseOs(Ord(Kinds[i]), True);
    tag := Format('[kind %d, %s] ', [Ord(Kinds[i]), Css[i]]);
    f := TFcForm(NewOnScreen(Css[i]));
    r0 := WinRect(f.Handle);
    f.EngineToggleMaximize;
    Pump;
    wa := WorkArea(f);
    AssertEquals(tag + 'the system''s maximize exactly where the window has a caption',
      Native[i], IsZoomed(f.Handle));
    AssertTrue(tag + 'WindowState', f.WindowState = wsMaximized);
    v := VisibleRect(f.Handle);
    AssertTrue(tag + 'the visible rect is the work area: ' + RectStr(v) + ' vs ' + RectStr(wa),
      SameRect(v, wa));
    AssertEquals(tag + 'Width is the work area', wa.Width, f.Width);
    AssertEquals(tag + 'Height is the work area', wa.Height, f.Height);
    AssertEquals(tag + 'ClientHeight', wa.Height, f.ClientHeight);
    f.EngineToggleMaximize;
    Pump;
    CheckRestored('restored by the title bar');
    f.EngineToggleMaximize;
    Pump;
    f.WindowState := wsNormal;
    Pump;
    CheckRestored('restored by WindowState');
    FForms.Remove(f);
    f.Free;
    Pump;
  end;
end;

initialization
  RegisterTest(TWin32FullClientTest);
{$ENDIF}
end.
