unit test.form.nosurface;
{$mode objfpc}{$H+}

{ #301: a TTyForm that holds its controls directly, without a TTyFormSurface.

  WHAT THE SURFACE DID BESIDES REACHING THE EDGE (#300 does that now). With window-shadow:false
  the client is the whole window, so the resize band is client area. A Surface covers every pixel
  of it, so it answered HTTRANSPARENT there to let the form's own WM_NCHITTEST answer. Since #313
  every child window of the form does that (test.win32.fullclient), a Surface being one of them;
  wherever no child window covers the edge, the form itself is under the mouse. Nothing is inset,
  in any mode, as
  at c9b89401 (an inset tried here moved aligned controls and not the others, and moved the
  resizable dialogs that never had a Surface). The Win32-only part is under LCLWin32; the
  pictures and the erase colour hold everywhere.

  HOW. Forms shown off screen (-4000,-4000), as the other suites do: real windows, real
  alignment, real WM_NCHITTEST sent to the form's subclass procedure. Pictures are taken with
  WM_PRINTCLIENT -- of the form without a Surface, and of the Surface of the form with one -- so
  each is what that window paints of the background and its windowless controls. }

interface

uses
  Classes, SysUtils, fpcunit, testregistry;

type
  TFormNoSurfaceTest = class(TTestCase)
  private
    FForms: TList;
    FCtl: TObject;
    procedure Pump;
    function NewForm(AShadow, ASurface: Boolean; ACss: string = ''): TObject;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    {$IFDEF LCLWin32}
    procedure TestNothingIsInsetInEitherMode;
    procedure TestNoShadowUncoveredEdgesAnswerTheResizeCodes;
    procedure TestNoShadowAChildAtTheEdgeTakesTheMouse;
    procedure TestASurfaceFormIsNotInsetAndKeepsThePassthrough;
    procedure TestAResizableDialogIsLaidOutEdgeToEdgeInEitherMode;
    {$ENDIF}
    {$IFDEF LCLGTK3}
    procedure TestGtk3ResizeZonesFollowWindowState;
    procedure TestGtk3SavesMovedWindowPositionOnMaximize;
    {$ENDIF}
    procedure TestPlacedControlKeepsItsOffsetFromTitleBar;
    procedure TestTheSolidBackgroundPicturesAreTheSame;
    procedure TestTheGradientBackgroundPicturesAreTheSame;
    procedure TestAWindowedChildErasesToTheSameThemedColour;
  end;

implementation

uses
  {$IFDEF LCLWin32}Windows,{$ENDIF}
  {$IFDEF LCLGTK3}LazGtk3, LazGdk3, LazGLib2, gtk3widgets, tyControls.PlatformWS,{$ENDIF}
  Types, Controls, Forms, Graphics, ExtCtrls, LCLType, LCLIntf, LMessages,
  tyControls.Types, tyControls.Base, tyControls.Controller, tyControls.Form, tyControls.FormSurface,
  tyControls.Panel, tyControls.Button, tyControls.Dialogs.Font;

const
  cSolidCss = 'TyForm { background: #2060A0; }';
  cGradientCss = 'TyForm { background: linear-gradient(90deg, #FF0000, #0000FF); }';

type
  TNsForm = class(TTyForm)
  public
    Host: TWinControl;     // the form, or its Surface
    Panel: TTyPanel;       // a windowed child aligned alClient
    function Zone: Integer;
  end;

function TNsForm.Zone: Integer;
begin
  Result := FEngine.BorderZonePx;
end;

procedure TFormNoSurfaceTest.Pump;
begin
  Application.ProcessMessages;
  Application.ProcessMessages;
end;

procedure TFormNoSurfaceTest.SetUp;
begin
  FForms := TList.Create;
  FCtl := nil;
end;

procedure TFormNoSurfaceTest.TearDown;
var i: Integer;
begin
  for i := FForms.Count - 1 downto 0 do
    TObject(FForms[i]).Free;
  FForms.Free;
  FreeAndNil(FCtl);
  Pump;
end;

{ A 460 x 300 form off screen, shown; with a Surface its controls go on the Surface. ACss loads
  a controller (a picture test); without it the form has none. APanel: an alClient TTyPanel. }
function TFormNoSurfaceTest.NewForm(AShadow, ASurface: Boolean; ACss: string): TObject;
var
  f: TNsForm;
  {$PUSH}{$WARN SYMBOL_DEPRECATED OFF}   // TTyFormSurface: deprecated (#302)
  s: TTyFormSurface;
  {$POP}
begin
  f := TNsForm.CreateNew(nil);
  FForms.Add(f);
  if ACss <> '' then
  begin
    if FCtl = nil then
    begin
      FCtl := TTyStyleController.Create(nil);
      TTyStyleController(FCtl).LoadThemeCss(ACss);
    end;
    f.Controller := TTyStyleController(FCtl);
  end;
  if not AShadow then f.StyleOverride := 'window-shadow: false';
  f.Host := f;
  if ASurface then
  begin
    {$PUSH}{$WARN SYMBOL_DEPRECATED OFF}   // TTyFormSurface: deprecated (#302)
    s := TTyFormSurface.Create(f);
    {$POP}
    s.Parent := f;
    s.Align := alClient;
    if ACss <> '' then s.Controller := TTyStyleController(FCtl);
    f.Host := s;
  end;
  f.SetBounds(-4000, -4000, 460, 300);
  f.Visible := True;
  Pump;
  Result := f;
end;

procedure TFormNoSurfaceTest.TestPlacedControlKeepsItsOffsetFromTitleBar;
var
  f: TNsForm;
  bar: TTyTitleBar;
  btn: TTyButton;
  withSurface: Boolean;
begin
  // #304: an alignment gutter moves the title bar but leaves the button behind.
  for withSurface := True downto False do
  begin
    f := TNsForm(NewForm(True, withSurface));
    bar := TTyTitleBar.Create(f);
    bar.Align := alTop;
    bar.Parent := f.Host;
    btn := TTyButton.Create(f);
    btn.Parent := f.Host;
    btn.SetBounds(10, 40, 100, 28);
    Pump;
    AssertSame(f.Host, bar.Parent);
    AssertEquals('X from the title bar', 10, btn.Left - bar.Left);
    AssertEquals('Y from the title bar', 40, btn.Top - bar.Top);
  end;
end;

{$IFDEF LCLGTK3}
procedure TFormNoSurfaceTest.TestGtk3ResizeZonesFollowWindowState;
var
  f: TNsForm;

  function EdgeCount: Integer;
  var
    top: PGtkWidget;
    edges: PGList;
  begin
    Pump;
    top := TGtk3Widget(f.Handle).Widget;
    edges := gdk_window_get_children_with_user_data(gtk_widget_get_window(top),
      gtk_bin_get_child(PGtkBin(top)));
    Result := g_list_length(edges);
    g_list_free(edges);
  end;

begin
  f := TNsForm(NewForm(True, False));
  AssertEquals('four sides and four corners', 8, EdgeCount);
  f.Resizable := False;
  AssertEquals('fixed window', 0, EdgeCount);
  f.Resizable := True;
  AssertEquals('resizable again', 8, EdgeCount);
  f.FEngine.ToggleMaximize;
  AssertEquals('maximized', 0, EdgeCount);
  f.FEngine.ToggleMaximize;
  AssertEquals('restored', 8, EdgeCount);
  RecreateWnd(f);
  AssertEquals('recreated handle', 8, EdgeCount);
end;

procedure TFormNoSurfaceTest.TestGtk3SavesMovedWindowPositionOnMaximize;
var
  f: TNsForm;
  window: PGtkWindow;
  x, y: Integer;
  deadline: QWord;
begin
  // X11 reports top-level coordinates. A left/top edge drag changes them
  // outside the LCL, just as moving the GtkWindow directly does here.
  if TyIsGtk3Wayland then Exit;
  f := TNsForm(NewForm(True, False));
  window := PGtkWindow(TGtk3Widget(f.Handle).Widget);
  gtk_window_move(window, -3600, 90);
  deadline := GetTickCount64 + 1500;
  repeat
    Pump;
    gtk_window_get_position(window, @x, @y);
    if (x = f.Left) and (y = f.Top) and (y = 90) then Break;
    Sleep(10);
  until GetTickCount64 >= deadline;
  f.FEngine.ToggleMaximize;
  AssertEquals('saved screen X', x, f.FEngine.SavedBounds.Left);
  AssertEquals('saved screen Y', y, f.FEngine.SavedBounds.Top);
  f.FEngine.ToggleMaximize;
end;
{$ENDIF}

function AddPanel(f: TNsForm): TTyPanel;
begin
  Result := TTyPanel.Create(f);
  Result.Align := alClient;
  Result.Parent := f.Host;
  f.Panel := Result;
  Application.ProcessMessages;
end;

{$IFDEF LCLWin32}
function ScreenLParam(f: TNsForm; AX, AY: Integer): LPARAM;
var p: Types.TPoint;
begin
  p := f.ClientToScreen(Types.Point(AX, AY));
  Result := LPARAM(DWORD(Word(SmallInt(p.X))) or (DWORD(Word(SmallInt(p.Y))) shl 16));
end;

function ChildAt(f: TNsForm; AX, AY: Integer): HWND;
var cp: Windows.POINT;
begin
  cp.X := AX;
  cp.Y := AY;
  Result := ChildWindowFromPointEx(f.Handle, cp, CWP_SKIPINVISIBLE);
end;

procedure TFormNoSurfaceTest.TestNothingIsInsetInEitherMode;
var
  f: TNsForm;
  bar: TTyTitleBar;
  shadow: Boolean;
begin
  // Red if a client inset comes back in either mode (the title bar then leaves 0,0).
  for shadow := False to True do
  begin
    f := TNsForm(NewForm(shadow, False));
    bar := TTyTitleBar.Create(f);
    bar.Parent := f;
    bar.Align := alTop;
    f.TitleBar := bar;
    AddPanel(f);
    Pump;
    AssertEquals(BoolToStr(shadow, 'shadow', 'no shadow') + ': title bar left', 0, bar.Left);
    AssertEquals('title bar top', 0, bar.Top);
    AssertEquals('title bar width', f.ClientWidth, bar.Width);
    AssertEquals('panel left', 0, f.Panel.Left);
    AssertEquals('panel top', bar.Height, f.Panel.Top);
    AssertEquals('panel right', f.ClientWidth, f.Panel.Left + f.Panel.Width);
    AssertEquals('panel bottom', f.ClientHeight, f.Panel.Top + f.Panel.Height);
  end;
end;

{ The window's width -- not the LCL's Width, which is the size without the frame the window
  style implies, and the client here is the whole window whatever the style says. }
function WindowWidth(f: TNsForm): Integer;
var r: Types.TRect;
begin
  LCLIntf.GetWindowRect(f.Handle, r);
  Result := r.Right - r.Left;
end;

procedure TFormNoSurfaceTest.TestNoShadowUncoveredEdgesAnswerTheResizeCodes;
var
  f: TNsForm;
  w, h: Integer;

  procedure Check(const AName: string; AX, AY: Integer; AHit: LRESULT);
  begin
    AssertTrue(AName + ': no child window there', ChildAt(f, AX, AY) = f.Handle);
    AssertEquals(AName + ': the form''s hit test', AHit,
      SendMessage(f.Handle, WM_NCHITTEST, 0, ScreenLParam(f, AX, AY)));
  end;

begin
  // Red if the form's subclass stops mapping its edge zone (WM_NCHITTEST) in the no-shadow mode.
  f := TNsForm(NewForm(False, False));
  w := f.ClientWidth;
  h := f.ClientHeight;
  AssertEquals('setup: no shadow, the client is the whole window', WindowWidth(f), w);
  Check('left', 1, h div 2, HTLEFT);
  Check('right', w - 2, h div 2, HTRIGHT);
  Check('top', w div 2, 1, HTTOP);
  Check('bottom', w div 2, h - 2, HTBOTTOM);
  Check('top-left', 1, 1, HTTOPLEFT);
  Check('top-right', w - 2, 1, HTTOPRIGHT);
  Check('bottom-left', 1, h - 2, HTBOTTOMLEFT);
  Check('bottom-right', w - 2, h - 2, HTBOTTOMRIGHT);
  AssertEquals('the middle is client', HTCLIENT,
    SendMessage(f.Handle, WM_NCHITTEST, 0, ScreenLParam(f, w div 2, h div 2)));
end;

procedure TFormNoSurfaceTest.TestNoShadowAChildAtTheEdgeTakesTheMouse;
var
  f: TNsForm;
begin
  // Red if the form's client is inset (the panel then no longer reaches the edge).
  f := TNsForm(NewForm(False, False));
  AddPanel(f);
  AssertTrue('the panel is under the left edge', ChildAt(f, 1, f.ClientHeight div 2) = f.Panel.Handle);
  AssertTrue('and under the bottom-right corner',
    ChildAt(f, f.ClientWidth - 2, f.ClientHeight - 2) = f.Panel.Handle);
end;

procedure TFormNoSurfaceTest.TestASurfaceFormIsNotInsetAndKeepsThePassthrough;
var
  f: TNsForm;
begin
  // Red if the inset is applied to a form with a Surface, or if its passthrough is dropped.
  f := TNsForm(NewForm(False, True));
  AddPanel(f);
  AssertEquals('the Surface is edge to edge: left', 0, f.Host.Left);
  AssertEquals('top', 0, f.Host.Top);
  AssertEquals('width', f.ClientWidth, f.Host.Width);
  AssertEquals('height', f.ClientHeight, f.Host.Height);
  AssertEquals('the Surface lets the band through', HTTRANSPARENT,
    SendMessage(f.Host.Handle, WM_NCHITTEST, 0, ScreenLParam(f, 1, f.ClientHeight div 2)));
  AssertTrue('but not the middle', HTTRANSPARENT <>
    SendMessage(f.Host.Handle, WM_NCHITTEST, 0, ScreenLParam(f, f.ClientWidth div 2, f.ClientHeight div 2)));
end;

procedure TFormNoSurfaceTest.TestAResizableDialogIsLaidOutEdgeToEdgeInEitherMode;
var
  d: TTyFontForm;
  i: Integer;
  c: TControl;
  shadow, top, bottom: Boolean;
begin
  // Red if a resizable TTyDialog (which never had a Surface) is inset in either mode, as it was
  // not at c9b89401: its title bar at 0,0, its button bar on the bottom edge, both full width.
  for shadow := False to True do
  begin
    d := TTyFontForm.CreateNew(nil);
    FForms.Add(d);
    AssertTrue('setup: resizable', d.Resizable);
    if not shadow then d.StyleOverride := 'window-shadow: false';
    d.SetBounds(-4000, -4000, 520, 420);
    d.Visible := True;
    Pump;
    top := False;
    bottom := False;
    for i := 0 to d.ControlCount - 1 do
    begin
      c := d.Controls[i];
      if not c.Visible then Continue;
      if c.Align = alTop then
      begin
        AssertEquals(BoolToStr(shadow, 'shadow', 'no shadow') + ': ' + c.ClassName + ' left', 0, c.Left);
        AssertEquals(c.ClassName + ' width', d.ClientWidth, c.Width);
        if c.Top = 0 then top := True;
      end;
      if c.Align = alBottom then
      begin
        AssertEquals(c.ClassName + ' left', 0, c.Left);
        AssertEquals(c.ClassName + ' width', d.ClientWidth, c.Width);
        // its own BorderSpacing below it, and nothing else
        if c.Top + c.Height + c.BorderSpacing.Around + c.BorderSpacing.Bottom = d.ClientHeight then
          bottom := True;
      end;
    end;
    AssertTrue(BoolToStr(shadow, 'shadow', 'no shadow') + ': something at the top edge', top);
    AssertTrue(BoolToStr(shadow, 'shadow', 'no shadow') + ': something at the bottom edge', bottom);
  end;
end;
{$ENDIF}

{ ---- the same picture with and without a Surface ---- }

{ What AHost paints of itself and its windowless controls, into a 32-bit bitmap. }
function PrintClient(AHost: TWinControl): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(AHost.ClientWidth, AHost.ClientHeight);
  Result.Canvas.Brush.Color := clFuchsia;
  Result.Canvas.FillRect(0, 0, Result.Width, Result.Height);
  {$IFDEF LCLWin32}
  // The client only: PaintTo on a top-level window also prints a frame laid out from the style.
  SendMessage(AHost.Handle, WM_PRINTCLIENT, WPARAM(Result.Canvas.Handle), PRF_CLIENT);
  {$ELSE}
  AHost.PaintTo(Result.Canvas, 0, 0);
  {$ENDIF}
end;

{ Windowless controls flush with the right and the bottom edge, short enough that the
  background shows along both edges too. }
function AddShapes(f: TNsForm): Integer;
var s: TShape;
begin
  s := TShape.Create(f);
  s.SetBounds(f.Host.ClientWidth - 40, 40, 40, 60);
  s.Anchors := [akTop, akRight];
  s.Brush.Color := clYellow;
  s.Parent := f.Host;
  s := TShape.Create(f);
  s.SetBounds(40, f.Host.ClientHeight - 24, 100, 24);
  s.Anchors := [akLeft, akBottom];
  s.Brush.Color := clLime;
  s.Parent := f.Host;
  Application.ProcessMessages;
  Result := 2;
end;

function CountDiffs(A, B: TBitmap): Integer;
var x, y: Integer;
begin
  Result := 0;
  if (A.Width <> B.Width) or (A.Height <> B.Height) then Exit(-1);
  for y := 0 to A.Height - 1 do
    for x := 0 to A.Width - 1 do
      if A.Canvas.Pixels[x, y] <> B.Canvas.Pixels[x, y] then Inc(Result);
end;

procedure ComparePictures(ATest: TFormNoSurfaceTest; ABare, AHosted: TNsForm; const AWhat: string);
var a, b: TBitmap;
begin
  a := PrintClient(ABare);
  b := PrintClient(AHosted.Host);
  try
    ATest.AssertEquals(AWhat + ': the sizes', a.Width, b.Width);
    ATest.AssertEquals(AWhat + ': the sizes', a.Height, b.Height);
    ATest.AssertTrue(AWhat + ': painted (not the fill colour)', a.Canvas.Pixels[10, 10] <> clFuchsia);
    ATest.AssertEquals(AWhat + ': pixels that differ', 0, CountDiffs(a, b));
  finally
    a.Free;
    b.Free;
  end;
end;

procedure TFormNoSurfaceTest.TestTheSolidBackgroundPicturesAreTheSame;
var bare, hosted: TNsForm;
begin
  // Red if the form paints its own background differently from the Surface (or not at all).
  bare := TNsForm(NewForm(True, False, cSolidCss));
  hosted := TNsForm(NewForm(True, True, cSolidCss));
  AddShapes(bare);
  AddShapes(hosted);
  ComparePictures(Self, bare, hosted, 'solid');
end;

procedure TFormNoSurfaceTest.TestTheGradientBackgroundPicturesAreTheSame;
var bare, hosted: TNsForm;
begin
  // Red if the form's gradient is laid over a different rectangle than the Surface's.
  bare := TNsForm(NewForm(True, False, cGradientCss));
  hosted := TNsForm(NewForm(True, True, cGradientCss));
  AddShapes(bare);
  AddShapes(hosted);
  ComparePictures(Self, bare, hosted, 'gradient');
end;

procedure TFormNoSurfaceTest.TestAWindowedChildErasesToTheSameThemedColour;
var
  bare, hosted: TNsForm;
  b1, b2: TTyButton;
  c1, c2: TTyColor;
begin
  // Red if a windowed child on the form resolves a different erase colour than on a Surface.
  bare := TNsForm(NewForm(True, False, cSolidCss));
  hosted := TNsForm(NewForm(True, True, cSolidCss));
  b1 := TTyButton.Create(bare);
  b1.SetBounds(20, 60, 120, 30);
  b1.Parent := bare.Host;
  b2 := TTyButton.Create(hosted);
  b2.SetBounds(20, 60, 120, 30);
  b2.Parent := hosted.Host;
  AssertTrue('on the form: resolved', TyResolveParentBg(b1, c1));
  AssertTrue('on the Surface: resolved', TyResolveParentBg(b2, c2));
  AssertEquals('the same colour', IntToHex(c2, 8), IntToHex(c1, 8));
  AssertEquals('and it is the theme''s', 'FF2060A0', IntToHex(c1, 8));
end;

initialization
  RegisterTest(TFormNoSurfaceTest);

end.
