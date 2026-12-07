unit test.win32.maxclient;

{$mode objfpc}{$H+}

{ #327: a maximized TTyForm that Constraints.MaxWidth / MaxHeight keep smaller than the work area
  has the window it got as its client, never the whole work area. Windows only: the client is
  what WM_NCCALCSIZE in tyControls.Win32WS makes it. The forms are real, shown windows. }

interface

{$IFDEF LCLWin32}
uses
  Classes, SysUtils, Windows, Types, Math, Controls, Forms, fpcunit, testregistry,
  tyControls.Form;

type
  TWin32MaximizedClientTest = class(TTestCase)
  private
    procedure Pump;
  protected
    procedure SetUp; override;
  published
    procedure TestTheEnginesMaximizeGivesTheClientTheWindow;
    procedure TestTheSystemsMaximizeKeepsTheClientInTheWindow;
  end;
{$ENDIF}

implementation

{$IFDEF LCLWin32}
type
  TMcForm = class(TTyForm)
  public
    function Engine: TTyChromeEngine;
  end;

function TMcForm.Engine: TTyChromeEngine;
begin
  Result := FEngine;
end;

var
  WidgetSetReady: Boolean = False;

procedure TWin32MaximizedClientTest.SetUp;
begin
  if not WidgetSetReady then
  begin
    Forms.Application.Initialize;
    WidgetSetReady := True;
  end;
end;

procedure TWin32MaximizedClientTest.Pump;
var i: Integer;
begin
  for i := 1 to 3 do Application.ProcessMessages;
end;

const
  Models: array[0..1] of string = ('', 'window-shadow: false');

{ A shown form with a title bar, off the screen, 460 x 300, at most 600 x 400. }
function NewForm(const ACss: string): TMcForm;
begin
  Result := TMcForm.CreateNew(nil);
  TTyTitleBar.Create(Result);
  if ACss <> '' then Result.StyleOverride := ACss;
  Result.Constraints.MaxWidth := 600;
  Result.Constraints.MaxHeight := 400;
  Result.SetBounds(-4000, -4000, 460, 300);
  Result.Visible := True;
end;

function WinRect(AWnd: HWND): TRect;
var r: Windows.RECT;
begin
  GetWindowRect(AWnd, @r);
  Result := Rect(r.Left, r.Top, r.Right, r.Bottom);
end;

{ The client in screen coordinates. }
function ClientOnScreen(AWnd: HWND): TRect;
var
  r: Windows.RECT;
  p: Windows.POINT;
begin
  GetClientRect(AWnd, @r);
  p.X := 0;
  p.Y := 0;
  Windows.ClientToScreen(AWnd, p);
  Result := Rect(p.X, p.Y, p.X + r.Right, p.Y + r.Bottom);
end;

function SameRect(const A, B: TRect): Boolean;
begin
  Result := (A.Left = B.Left) and (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom);
end;

function RectStr(const R: TRect): string;
begin
  Result := Format('%d,%d %dx%d', [R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top]);
end;

{ The part of window AWin that is on work area AWa. }
function SeenPart(const AWin, AWa: TRect): TRect;
begin
  Result := Rect(Max(AWin.Left, AWa.Left), Max(AWin.Top, AWa.Top), Min(AWin.Right, AWa.Right),
    Min(AWin.Bottom, AWa.Bottom));
end;

{ The window is kept smaller than the work area -- what makes the two differ at all. }
procedure AssertSmallerThan(const ATag: string; const AWin, AWa: TRect);
begin
  TAssert.AssertTrue(ATag + 'setup: the maximum size keeps the window (' + RectStr(AWin)
    + ') smaller than the work area (' + RectStr(AWa) + ')',
    (AWin.Right - AWin.Left < AWa.Right - AWa.Left) and (AWin.Bottom - AWin.Top < AWa.Bottom - AWa.Top));
end;

procedure TWin32MaximizedClientTest.TestTheEnginesMaximizeGivesTheClientTheWindow;
var
  i: Integer;
  f: TMcForm;
  wa, w, c, r0: TRect;
  tag: string;
begin
  // #327. Red if the engine's maximize (the caption button, the title-bar double-click) of a
  // window its maximum size keeps smaller than the work area pins the client to the whole work
  // area: a 600 x 400 window read ClientWidth 1920 and laid its content out beyond itself. The
  // engine puts the window at the work area's corner; its client is the whole window, as the
  // client of a window maximized to the whole work area is.
  for i := Low(Models) to High(Models) do
  begin
    tag := Format('[%s] ', [Models[i]]);
    f := NewForm(Models[i]);
    try
      Pump;
      r0 := WinRect(f.Handle);
      f.Engine.ToggleMaximize;
      Pump;
      AssertTrue(tag + 'setup: the engine maximized it', f.Engine.Maximized);
      AssertFalse(tag + 'setup: not the system', IsZoomed(f.Handle));
      wa := Screen.MonitorFromWindow(f.Handle).WorkareaRect;
      w := WinRect(f.Handle);
      AssertSmallerThan(tag, w, wa);
      AssertTrue(tag + 'setup: the window is at the work area''s corner: ' + RectStr(w),
        (w.Left = wa.Left) and (w.Top = wa.Top));
      c := ClientOnScreen(f.Handle);
      AssertTrue(tag + 'the client is the window it got, ' + RectStr(w) + ': ' + RectStr(c),
        SameRect(c, SeenPart(w, wa)));
      AssertEquals(tag + 'ClientWidth', c.Right - c.Left, f.ClientWidth);
      AssertEquals(tag + 'ClientHeight', c.Bottom - c.Top, f.ClientHeight);
      f.Engine.ToggleMaximize;
      Pump;
      { Not with window-shadow: false: on 3.0 that window comes back 14 px larger than it was shown,
        with or without a maximum size (its window is made before it gets WS_THICKFRAME, and the
        LCL's size is not read again) -- not this issue's. }
      if Models[i] = '' then
        AssertTrue(tag + 'restored: the same rect, ' + RectStr(r0) + ' vs ' + RectStr(WinRect(f.Handle)),
          SameRect(r0, WinRect(f.Handle)));
    finally
      f.Free;
      Pump;
    end;
  end;
end;

procedure TWin32MaximizedClientTest.TestTheSystemsMaximizeKeepsTheClientInTheWindow;
var
  i: Integer;
  f: TMcForm;
  wa, w, c, seen: TRect;
  tag: string;
begin
  // #327. Red if the system's maximize (WindowState := wsMaximized, Win+Up, Aero Snap) of a window
  // its maximum size keeps smaller than the work area pins the client to the whole work area. The
  // client is the part of the window that is on the work area. (Where the system puts the window
  // -- at its frame's offset, its left and top edges off the work area -- is not this test's.)
  for i := Low(Models) to High(Models) do
  begin
    tag := Format('[%s] ', [Models[i]]);
    f := NewForm(Models[i]);
    try
      Pump;
      f.WindowState := wsMaximized;
      Pump;
      AssertTrue(tag + 'setup: the system maximized it', IsZoomed(f.Handle));
      wa := Screen.MonitorFromWindow(f.Handle).WorkareaRect;
      w := WinRect(f.Handle);
      AssertSmallerThan(tag, w, wa);
      seen := SeenPart(w, wa);
      c := ClientOnScreen(f.Handle);
      AssertTrue(tag + 'the client is the window on the work area, ' + RectStr(seen) + ': ' + RectStr(c),
        SameRect(c, seen));
      AssertEquals(tag + 'ClientWidth', c.Right - c.Left, f.ClientWidth);
      AssertEquals(tag + 'ClientHeight', c.Bottom - c.Top, f.ClientHeight);
    finally
      f.Free;
      Pump;
    end;
  end;
end;

initialization
  RegisterTest(TWin32MaximizedClientTest);
{$ENDIF}
end.
