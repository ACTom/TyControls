unit test.win32.maxclient;

{$mode objfpc}{$H+}

{ #327: a maximized TTyForm that Constraints.MaxWidth / MaxHeight keep smaller than the work area
  has the window it got as its client, never the whole work area. Windows only: the client is
  what WM_NCCALCSIZE in tyControls.Win32WS makes it. The forms are real, shown windows.

  #375: the engine's maximize gives the window the work area, and its restore -- and a roll-down
  -- gives back the window it had, with the shadow on and with window-shadow: false; the size a
  shown form reads is what it read before. }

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
    procedure TestAShownFormReadsTheSizeItReadBefore;
    procedure TestTheEnginesRestoreGivesBackTheWindow;
    procedure TestTheEnginesMaximizeGivesTheWindowTheWorkArea;
    procedure TestAFormShownMaximizedRestoresToItsWindow;
    procedure TestTheUnrollGivesBackTheWindow;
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

{ A shown form with a title bar, off the screen, 460 x 300, at most 600 x 400 when AMaxSize. }
function NewForm(const ACss: string; AMaxSize: Boolean = True): TMcForm;
begin
  Result := TMcForm.CreateNew(nil);
  TTyTitleBar.Create(Result);
  if ACss <> '' then Result.StyleOverride := ACss;
  if AMaxSize then
  begin
    Result.Constraints.MaxWidth := 600;
    Result.Constraints.MaxHeight := 400;
  end;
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

procedure TWin32MaximizedClientTest.TestAShownFormReadsTheSizeItReadBefore;
var
  i: Integer;
  f: TMcForm;
  w: TRect;
  fr: Windows.RECT;
  tag: string;
begin
  // #375. A pin: the fix leaves alone the size a shown form reads. Its window is the 460 x 300
  // it was given. With window-shadow: false, Width x Height read that, 460 x 300; with the shadow
  // on, the window less the frame its styles imply (444 x 261 at 96 PPI) -- both as on 3.0.4.
  // Red if the LCL is made to read its size again when the window gets its frame (the first fix
  // tried for #375 did, and window-shadow: false then read 446 x 286).
  for i := Low(Models) to High(Models) do
  begin
    tag := Format('[%s] ', [Models[i]]);
    f := NewForm(Models[i], False);
    try
      Pump;
      w := WinRect(f.Handle);
      AssertEquals(tag + 'setup: the window''s width', 460, w.Right - w.Left);
      AssertEquals(tag + 'setup: the window''s height', 300, w.Bottom - w.Top);
      if Models[i] = '' then
      begin
        fr := Default(Windows.RECT);
        AdjustWindowRectEx(@fr, GetWindowLongPtr(f.Handle, GWL_STYLE), False,
          GetWindowLongPtr(f.Handle, GWL_EXSTYLE));
        AssertEquals(tag + 'Width', 460 - (fr.Right - fr.Left), f.Width);
        AssertEquals(tag + 'Height', 300 - (fr.Bottom - fr.Top), f.Height);
      end
      else
      begin
        AssertEquals(tag + 'Width', 460, f.Width);
        AssertEquals(tag + 'Height', 300, f.Height);
      end;
    finally
      f.Free;
      Pump;
    end;
  end;
end;

procedure TWin32MaximizedClientTest.TestTheEnginesRestoreGivesBackTheWindow;
var
  i, m, round: Integer;
  f: TMcForm;
  r0, r: TRect;
  cw0, ch0: Integer;
  tag: string;
begin
  // #375. Red if the engine's restore (the caption button, the title-bar double-click) puts a
  // window back at another size than the one it was maximized from: with window-shadow: false a
  // 460 x 300 window came back 474 x 314 (on the first round; later rounds kept that). The
  // window's rect and its client size are what they were before the first maximize, after each
  // of two rounds, with the shadow on (a guard) and off, with and without a maximum size. (What
  // Width x Height read afterwards is the window less its frame, as after any resize.)
  for i := Low(Models) to High(Models) do
    for m := 0 to 1 do
    begin
      tag := Format('[%s, max size %s] ', [Models[i], BoolToStr(m = 1, True)]);
      f := NewForm(Models[i], m = 1);
      try
        Pump;
        r0 := WinRect(f.Handle);
        cw0 := f.ClientWidth;
        ch0 := f.ClientHeight;
        for round := 1 to 2 do
        begin
          f.Engine.ToggleMaximize;
          Pump;
          AssertTrue(tag + Format('round %d setup: the engine maximized it', [round]), f.Engine.Maximized);
          f.Engine.ToggleMaximize;
          Pump;
          AssertFalse(tag + Format('round %d setup: the engine restored it', [round]), f.Engine.Maximized);
          r := WinRect(f.Handle);
          AssertTrue(tag + Format('round %d: the window is back, %s vs %s', [round, RectStr(r0), RectStr(r)]),
            SameRect(r0, r));
          AssertEquals(tag + Format('round %d: ClientWidth', [round]), cw0, f.ClientWidth);
          AssertEquals(tag + Format('round %d: ClientHeight', [round]), ch0, f.ClientHeight);
        end;
      finally
        f.Free;
        Pump;
      end;
    end;
end;

procedure TWin32MaximizedClientTest.TestTheEnginesMaximizeGivesTheWindowTheWorkArea;
var
  i: Integer;
  f: TMcForm;
  wa, w: TRect;
  tag: string;
begin
  // #375. Red if the engine's maximize makes the WINDOW larger than the work area: the LCL's
  // size of a form leaves out the frame the window's styles imply, so the work area given as
  // that size made a window 16 x 39 px larger with the shadow on (1936 x 1079 on a 1920 x 1040
  // work area) and 14 x 14 px larger with it off -- hung off the right and bottom edges only,
  // and drawn there (DWM's frame bounds reached 9 px past the right edge and 32 px past the
  // bottom) and hit-tested as client: a sliver on a monitor to the right, or below. Not the
  // invisible frame the system's maximize hangs evenly off every edge. The client stays the work
  // area, as before.
  for i := Low(Models) to High(Models) do
  begin
    tag := Format('[%s] ', [Models[i]]);
    f := NewForm(Models[i], False);
    try
      Pump;
      f.Engine.ToggleMaximize;
      Pump;
      AssertTrue(tag + 'setup: the engine maximized it', f.Engine.Maximized);
      AssertFalse(tag + 'setup: not the system', IsZoomed(f.Handle));
      wa := Screen.MonitorFromWindow(f.Handle).WorkareaRect;
      w := WinRect(f.Handle);
      AssertTrue(tag + 'the window is the work area, ' + RectStr(wa) + ': ' + RectStr(w), SameRect(w, wa));
      AssertTrue(tag + 'the client is the work area, ' + RectStr(wa) + ': ' + RectStr(ClientOnScreen(f.Handle)),
        SameRect(ClientOnScreen(f.Handle), wa));
    finally
      f.Free;
      Pump;
    end;
  end;
end;

procedure TWin32MaximizedClientTest.TestAFormShownMaximizedRestoresToItsWindow;
var
  i, round: Integer;
  f: TMcForm;
  r0, r: TRect;
  tag: string;
begin
  // #375. Red if a form shown maximized (WindowState = wsMaximized in the .lfm) comes back larger
  // than its designed window: the engine took the bounds to restore to while the window was
  // still the frameless WS_POPUP the LCL made, and restored them once the window had its frame
  // -- 476 x 339 for a 460 x 300 window with the shadow on, 474 x 314 with it off.
  r0 := Rect(-4000, -4000, -4000 + 460, -4000 + 300);
  for i := Low(Models) to High(Models) do
  begin
    tag := Format('[%s] ', [Models[i]]);
    f := TMcForm.CreateNew(nil);
    try
      TTyTitleBar.Create(f);
      if Models[i] <> '' then f.StyleOverride := Models[i];
      f.SetBounds(r0.Left, r0.Top, r0.Right - r0.Left, r0.Bottom - r0.Top);
      f.WindowState := wsMaximized;
      f.Visible := True;
      Pump;
      AssertTrue(tag + 'setup: shown maximized by the engine', f.Engine.Maximized and not IsZoomed(f.Handle));
      for round := 1 to 2 do
      begin
        f.Engine.ToggleMaximize;
        Pump;
        AssertFalse(tag + Format('round %d setup: the engine restored it', [round]), f.Engine.Maximized);
        r := WinRect(f.Handle);
        AssertTrue(tag + Format('round %d: the designed window, %s vs %s', [round, RectStr(r0), RectStr(r)]),
          SameRect(r0, r));
        f.Engine.ToggleMaximize;
        Pump;
        AssertTrue(tag + Format('round %d setup: the engine maximized it', [round]), f.Engine.Maximized);
      end;
    finally
      f.Free;
      Pump;
    end;
  end;
end;

procedure TWin32MaximizedClientTest.TestTheUnrollGivesBackTheWindow;
var
  i, resized: Integer;
  f: TMcForm;
  r0, r: TRect;
  tag: string;
begin
  // #375, the same cause by another way: a window rolled up keeps its place and width at the
  // title bar's height, and rolled down again is the window it was. Red with window-shadow:
  // false: rolled down from the first show, a 460 x 300 window came back 474 x 314 (the height
  // it saved, written back into the LCL as the restore wrote its bounds); rolled up after a
  // maximize and restore -- once the form reads its size less the frame, as after any resize --
  // it went 14 px narrower. The window takes the frame on and off under the LCL's size there.
  for i := Low(Models) to High(Models) do
    for resized := 0 to 1 do
    begin
      tag := Format('[%s, %s] ', [Models[i], BoolToStr(resized = 1, 'after a maximize', 'as shown')]);
      f := NewForm(Models[i], False);
      try
        Pump;
        if resized = 1 then
        begin
          f.Engine.ToggleMaximize;
          Pump;
          f.Engine.ToggleMaximize;
          Pump;
        end;
        r0 := WinRect(f.Handle);
        f.ToggleRollUp;
        Pump;
        AssertTrue(tag + 'setup: rolled up', f.RolledUp);
        r := WinRect(f.Handle);
        AssertTrue(tag + Format('rolled up: in place, as wide, the title bar high: %s from %s',
          [RectStr(r), RectStr(r0)]),
          (r.Left = r0.Left) and (r.Top = r0.Top) and (r.Right = r0.Right)
          and (r.Bottom - r.Top = f.TitleHeight));
        f.ToggleRollUp;
        Pump;
        AssertFalse(tag + 'setup: rolled down', f.RolledUp);
        r := WinRect(f.Handle);
        AssertTrue(tag + Format('the window is back, %s vs %s', [RectStr(r0), RectStr(r)]), SameRect(r0, r));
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
