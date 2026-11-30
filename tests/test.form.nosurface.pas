unit test.form.nosurface;
{$mode objfpc}{$H+}

{ #301: a TTyForm that holds its controls directly, without a TTyFormSurface.

  WHAT THE SURFACE DID BESIDES REACHING THE EDGE (#300 does that now). With window-shadow:false
  the client is the whole window, so the resize band is client area. The Surface stays edge to
  edge and answers HTTRANSPARENT there (TyWin32SetEdgePassthrough); a form without one insets its
  client rect by the border zone in that mode, so its aligned children stop short of the band,
  the band is the form's (hit-tested by its WM_NCHITTEST zone mapper) and shows its background.
  The Win32-only part is under LCLWin32; the pictures and the erase colour hold everywhere.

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
    procedure TestNoShadowInsetsTheClientByTheZone;
    procedure TestNoShadowBandBelongsToTheFormAndResizes;
    procedure TestWithTheShadowNothingIsInset;
    procedure TestASurfaceFormIsNotInsetAndKeepsThePassthrough;
    procedure TestTurningTheShadowBackOnDropsTheInset;
    {$ENDIF}
    procedure TestTheSolidBackgroundPicturesAreTheSame;
    procedure TestTheGradientBackgroundPicturesAreTheSame;
    procedure TestAWindowedChildErasesToTheSameThemedColour;
  end;

implementation

uses
  {$IFDEF LCLWin32}Windows,{$ENDIF}
  Types, Controls, Forms, Graphics, ExtCtrls, LCLType, LCLIntf, LMessages,
  tyControls.Types, tyControls.Base, tyControls.Controller, tyControls.Form, tyControls.FormSurface,
  tyControls.Panel, tyControls.Button;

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
  s: TTyFormSurface;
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
    s := TTyFormSurface.Create(f);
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

procedure TFormNoSurfaceTest.TestNoShadowInsetsTheClientByTheZone;
var
  f: TNsForm;
  z: Integer;
begin
  // Red without TTyForm.AdjustClientRect on Win32: the panel then covers the whole client.
  f := TNsForm(NewForm(False, False));
  AddPanel(f);
  z := f.Zone;
  AssertTrue('setup: a zone', z > 0);
  AssertEquals('left', z, f.Panel.Left);
  AssertEquals('top', z, f.Panel.Top);
  AssertEquals('right', f.ClientWidth - z, f.Panel.Left + f.Panel.Width);
  AssertEquals('bottom', f.ClientHeight - z, f.Panel.Top + f.Panel.Height);
end;

procedure TFormNoSurfaceTest.TestNoShadowBandBelongsToTheFormAndResizes;
var
  f: TNsForm;
  w, h: Integer;
  mid: Windows.POINT;

  procedure Check(const AName: string; AX, AY: Integer; AHit: LRESULT);
  var cp: Windows.POINT;
  begin
    cp.X := AX;
    cp.Y := AY;
    AssertTrue(AName + ': no child under the band',
      ChildWindowFromPointEx(f.Handle, cp, CWP_SKIPINVISIBLE) = f.Handle);
    AssertEquals(AName + ': the form''s hit test', AHit,
      SendMessage(f.Handle, WM_NCHITTEST, 0, ScreenLParam(f, AX, AY)));
  end;

begin
  // Red without the inset: the panel's window is then under every one of these points.
  f := TNsForm(NewForm(False, False));
  AddPanel(f);
  w := f.ClientWidth;
  h := f.ClientHeight;
  Check('left', 1, h div 2, HTLEFT);
  Check('right', w - 2, h div 2, HTRIGHT);
  Check('top', w div 2, 1, HTTOP);
  Check('bottom', w div 2, h - 2, HTBOTTOM);
  Check('top-left', 1, 1, HTTOPLEFT);
  Check('top-right', w - 2, 1, HTTOPRIGHT);
  Check('bottom-left', 1, h - 2, HTBOTTOMLEFT);
  Check('bottom-right', w - 2, h - 2, HTBOTTOMRIGHT);
  mid.X := w div 2;
  mid.Y := h div 2;
  AssertTrue('the middle is the panel''s',
    ChildWindowFromPointEx(f.Handle, mid, CWP_SKIPINVISIBLE) = f.Panel.Handle);
end;

procedure TFormNoSurfaceTest.TestWithTheShadowNothingIsInset;
var
  f: TNsForm;
begin
  // Red if the inset also applies with the shadow on (the band is OS frame then).
  f := TNsForm(NewForm(True, False));
  AddPanel(f);
  AssertEquals('left', 0, f.Panel.Left);
  AssertEquals('top', 0, f.Panel.Top);
  AssertEquals('width', f.ClientWidth, f.Panel.Width);
  AssertEquals('height', f.ClientHeight, f.Panel.Height);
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

procedure TFormNoSurfaceTest.TestTurningTheShadowBackOnDropsTheInset;
var
  f: TNsForm;
begin
  // Red without the ReAlign when the mode changes: the panel keeps the old inset.
  f := TNsForm(NewForm(False, False));
  AddPanel(f);
  AssertTrue('setup: inset', f.Panel.Left > 0);
  f.StyleOverride := '';
  Pump;
  AssertEquals('left', 0, f.Panel.Left);
  AssertEquals('width', f.ClientWidth, f.Panel.Width);
  f.StyleOverride := 'window-shadow: false';
  Pump;
  AssertEquals('and back', f.Zone, f.Panel.Left);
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
