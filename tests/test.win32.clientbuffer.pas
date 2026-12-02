unit test.win32.clientbuffer;
{$mode objfpc}{$H+}

{ #300: on Win32 a TTyForm paints through a buffer of its REAL client size
  (tyControls.Win32ClientBuffer, hooked in tyControls.Win32WS's subclass).

  THE PREMISE. The LCL's own double buffer is sized with GetWindowSize, which takes a frame
  worked out from the window style off the window rectangle; TyControls' WM_NCCALCSIZE makes the
  client larger than that (with the shadow the caption is not taken, without it no frame is).
  TestTheLclSizesItsBufferSmallerThanTheClient holds that the two differ for both modes -- if they
  ever agree, every other test here passes without the feature and proves nothing.

  HOW THE PAINTS ARE REAL. The forms are shown off screen (-4000,-4000, as the other suites do),
  so their windows exist, are subclassed, are double-buffered (DoubleBuffered := True: this
  machine's session may be remote, where the LCL's default is not to buffer) and get real
  WM_PAINTs through RedrawWindow. An off-screen window's own paint DC clips everything away, so
  the BeginPaint the buffer calls is replaced through the unit's seam: the real BeginPaint still
  runs (it validates the update region and may send its erase), and the DC handed back is a 32-bit
  DIB of the client's size, filled with a marker colour, clipped to the update box a test chooses
  -- what BeginPaint gives on a screen. Everything after that is the production path: the buffer
  allocation, the LCL painting the form and its windowless controls into the memory DC, the blit.
  What is NOT covered here and is checked on a real desktop instead: that the screen DC's clip
  keeps the blit off child windows (WS_CLIPCHILDREN), and the DWM shadow. }

interface

uses
  Classes, SysUtils, fpcunit, testregistry;

{$IFDEF LCLWin32}
type
  TWin32ClientBufferTest = class(TTestCase)
  private
    FForms: TList;
    procedure Pump;
    function NewForm(AShadow: Boolean; AWidth: Integer = 460; AHeight: Integer = 300): TObject;
    procedure PaintNow(AForm: TObject);
    procedure MakeFake(AWidth, AHeight: Integer);
    procedure FreeFake;
    function FakePixel(AX, AY: Integer): Cardinal;
    procedure CheckTheBufferCoversTheClient(AShadow: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheLclSizesItsBufferSmallerThanTheClient;
    procedure TestTheBufferIsTheRealClientSize;
    procedure TestTheBufferIsTheRealClientSizeWithoutTheShadow;
    procedure TestTheLastColumnAndRowAreTheFormsBackground;
    procedure TestWindowlessControlsAtTheRightAndBottomEdgesArePainted;
    procedure TestTheBufferFollowsAResize;
    procedure TestASmallResizeReusesTheBitmap;
    procedure TestAMuchSmallerClientGivesTheMemoryBack;
    procedure TestHidingOrMinimisingReleasesTheBitmap;
    procedure TestNothingIsKeptForAPaintWithNothingToPaint;
    procedure TestAnEmptyClientIsLeftToTheLcl;
    procedure TestAWindowDestroyedByItsOwnPaintOnlyEndsThePaint;
    procedure TestANestedPaintIsCompleteAndUnbuffered;
    procedure TestOnlyTheUpdateRegionIsCopiedNotItsBox;
    procedure TestARightToLeftFormPaintsWhatTheLclPaints;
    procedure TestARecreatedWindowDropsItsBufferAndTheNewOnePaints;
    procedure TestOnlyTheUpdateBoxIsPainted;
    procedure TestAnEmptyUpdateRegionPaintsNothingAndStillEnds;
    procedure TestANotDoubleBufferedFormPaintsTheLclWay;
    procedure TestTheLclPaintsIntoTheBufferAndGetsNoPaintRect;
    procedure TestNoEraseReachesTheScreenWhileBeginPaintRuns;
    procedure TestPaintToIsLeftToTheLclAndPrintClientMatches;
    procedure TestAnAllocationFailureLeavesThePaintToTheLcl;
    procedure TestAWindowLaidOutRightToLeftIsNotMirroredTwice;
  end;
{$ENDIF}

implementation

{$IFDEF LCLWin32}
uses
  Windows, Types, Math, Controls, Forms, Graphics, ExtCtrls, StdCtrls, LCLType, LMessages, LCLIntf,
  tyControls.Form, tyControls.Win32ClientBuffer;

const
  cBg = TColor($0050A030);        // the form's colour: not clBtnFace, which the LCL fills with
  cMarker = $00FF00FF;            // the fake screen before a paint ($00RRGGBB as the DIB holds it)
  cRight = TColor($00C04010);
  cBottom = TColor($0010C0E0);
  cLeft = TColor($00800080);

type
  TBufForm = class(TTyForm)
  public
    Paints: Integer;
    PaintClip: TRect;        // Canvas.ClipRect in the form's Paint
    PaintDC: HDC;            // the DC in the LM_PAINT the LCL delivers
    PaintRc: TRect;          // that message's PaintStruct^.rcPaint
    EraseDCs: array of HDC;  // every LM_ERASEBKGND's DC
    PaintDCs: array of HDC;  // every LM_PAINT's DC, in order
    RecreateInPaint: Boolean;   // the next Paint destroys this window (RecreateWnd)
  protected
    procedure Paint; override;
    procedure WMPaint(var Msg: TLMPaint); message LM_PAINT;
    procedure WMEraseBkgnd(var Msg: TLMEraseBkgnd); message LM_ERASEBKGND;
  end;

var
  GFakeDC: HDC;
  GFakeBmp: HBITMAP;
  GFakeOld: HGDIOBJ;
  GFakeBits: PCardinal;
  GFakeW, GFakeH: Integer;
  GClip: TRect;
  GRtl, GSendErase: Boolean;
  GBegins, GEnds: Integer;
  GRealPS: Windows.TPaintStruct;
  GSavedBegin: TTyWin32BeginPaintFn;
  GSavedEnd: TTyWin32EndPaintFn;
  GSavedCreate: TTyWin32CreateBitmapFn;

function GdiSetLayout(ADC: HDC; ALayout: DWORD): DWORD; stdcall; external 'gdi32.dll' name 'SetLayout';

procedure TBufForm.Paint;
begin
  Inc(Paints);
  PaintClip := Canvas.ClipRect;
  inherited Paint;
  if RecreateInPaint then
  begin
    RecreateInPaint := False;
    RecreateWnd(Self);   // the window this paint is for is destroyed under it
  end;
end;

type
  { A windowless control that, once armed, makes its form paint again from inside its own Paint
    (Invalidate + Update): a nested WM_PAINT for the form while the buffered one runs. }
  TNestingShape = class(TGraphicControl)
  public
    Armed: Boolean;
    Nested: Boolean;
    Probe: Cardinal;   // the fake screen's bottom-right pixel right after the nested paint
  protected
    procedure Paint; override;
  end;

procedure TNestingShape.Paint;
begin
  Canvas.Brush.Color := clNavy;
  Canvas.FillRect(ClientRect);
  if Armed then
  begin
    Armed := False;
    Nested := True;
    Windows.InvalidateRect(Parent.Handle, nil, False);
    Parent.Update;
    Probe := GFakeBits[(GFakeH - 1) * GFakeW + GFakeW - 1] and $FFFFFF;
  end;
end;

procedure TBufForm.WMPaint(var Msg: TLMPaint);
begin
  PaintDC := Msg.DC;
  SetLength(PaintDCs, Length(PaintDCs) + 1);
  PaintDCs[High(PaintDCs)] := Msg.DC;
  if Msg.PaintStruct <> nil then
    PaintRc := Msg.PaintStruct^.rcPaint
  else
    PaintRc := Rect(-1, -1, -1, -1);
  inherited;
end;

procedure TBufForm.WMEraseBkgnd(var Msg: TLMEraseBkgnd);
begin
  SetLength(EraseDCs, Length(EraseDCs) + 1);
  EraseDCs[High(EraseDCs)] := Msg.DC;
  inherited;
end;

{ What BeginPaint gives on a screen, for a window that is not on one: the real BeginPaint runs
  (it validates the update region), the DC returned is the fake screen clipped to GClip. }
function FakeBeginPaint(Wnd: HWND; var PS: Windows.TPaintStruct): HDC;
var
  rgn: HRGN;
begin
  if GFakeDC = 0 then Exit(0);   // no fake screen yet: as a BeginPaint that failed
  Inc(GBegins);
  // The update region as it is before BeginPaint validates it: a screen paint DC is clipped to
  // the REGION, not to its bounding box. (A paint asked for with RDW_INTERNALPAINT alone has an
  // empty one; then GClip alone stands for it.)
  rgn := CreateRectRgn(0, 0, 0, 0);
  if GetUpdateRgn(Wnd, rgn, False) <= NULLREGION then
  begin
    DeleteObject(rgn);
    rgn := 0;
  end;
  Windows.BeginPaint(Wnd, GRealPS);
  if GRtl then GdiSetLayout(GFakeDC, LAYOUT_RTL) else GdiSetLayout(GFakeDC, 0);
  SelectClipRgn(GFakeDC, rgn);
  if rgn <> 0 then DeleteObject(rgn);
  IntersectClipRect(GFakeDC, GClip.Left, GClip.Top, GClip.Right, GClip.Bottom);
  if GSendErase then
    // what BeginPaint does when the update region is marked for erasing
    SendMessage(Wnd, WM_ERASEBKGND, WPARAM(GFakeDC), 0);
  PS := GRealPS;
  PS.hdc := GFakeDC;
  Result := GFakeDC;
end;

procedure FakeEndPaint(Wnd: HWND; var PS: Windows.TPaintStruct);
begin
  Inc(GEnds);
  Windows.EndPaint(Wnd, GRealPS);
end;

function FailingCreateBitmap(DC: HDC; AWidth, AHeight: Integer): HBITMAP;
begin
  Result := 0;
end;

{ A top-down 32-bit DIB of AWidth x AHeight in a memory DC, every pixel AFill. }
function NewDib(AWidth, AHeight: Integer; AFill: Cardinal; out ADC: HDC; out AOld: HGDIOBJ;
  out ABits: PCardinal): HBITMAP;
var
  bi: Windows.BITMAPINFO;
  p: Pointer;
  i: Integer;
begin
  FillChar(bi, SizeOf(bi), 0);
  bi.bmiHeader.biSize := SizeOf(bi.bmiHeader);
  bi.bmiHeader.biWidth := AWidth;
  bi.bmiHeader.biHeight := -AHeight;
  bi.bmiHeader.biPlanes := 1;
  bi.bmiHeader.biBitCount := 32;
  bi.bmiHeader.biCompression := BI_RGB;
  ADC := CreateCompatibleDC(0);
  p := nil;
  Result := Windows.CreateDIBSection(ADC, bi, DIB_RGB_COLORS, p, 0, 0);
  ABits := PCardinal(p);
  AOld := SelectObject(ADC, Result);
  for i := 0 to AWidth * AHeight - 1 do
    ABits[i] := AFill;
end;

function Rgb24(AColor: TColor): Cardinal;
var c: Cardinal;
begin
  c := Cardinal(ColorToRGB(AColor));
  // TColor is $00BBGGRR, a DIB pixel $00RRGGBB
  Result := ((c and $FF) shl 16) or (c and $FF00) or ((c shr 16) and $FF);
end;

function Hex(A: Cardinal): string;
begin
  Result := '$' + IntToHex(A and $FFFFFF, 6);
end;

procedure TWin32ClientBufferTest.Pump;
begin
  Application.ProcessMessages;
  Application.ProcessMessages;
end;

procedure TWin32ClientBufferTest.SetUp;
begin
  FForms := TList.Create;
  GSavedBegin := TyWin32BufferBeginPaint;
  GSavedEnd := TyWin32BufferEndPaint;
  GSavedCreate := TyWin32BufferCreateBitmap;
  TyWin32BufferBeginPaint := @FakeBeginPaint;
  TyWin32BufferEndPaint := @FakeEndPaint;
  GBegins := 0;
  GEnds := 0;
  GRtl := False;
  GSendErase := False;
  GFakeDC := 0;
end;

procedure TWin32ClientBufferTest.TearDown;
var i: Integer;
begin
  for i := FForms.Count - 1 downto 0 do
    TObject(FForms[i]).Free;
  FForms.Free;
  Pump;
  TyWin32BufferBeginPaint := GSavedBegin;
  TyWin32BufferEndPaint := GSavedEnd;
  TyWin32BufferCreateBitmap := GSavedCreate;
  FreeFake;
end;

function TWin32ClientBufferTest.NewForm(AShadow: Boolean; AWidth, AHeight: Integer): TObject;
var
  f: TBufForm;
begin
  f := TBufForm.CreateNew(nil);
  FForms.Add(f);
  f.DoubleBuffered := True;
  if not AShadow then f.StyleOverride := 'window-shadow: false';
  f.Color := cBg;
  f.SetBounds(-4000, -4000, AWidth, AHeight);
  f.Visible := True;
  Pump;
  Result := f;
end;

procedure TWin32ClientBufferTest.MakeFake(AWidth, AHeight: Integer);
begin
  FreeFake;
  GFakeW := AWidth;
  GFakeH := AHeight;
  GFakeBmp := NewDib(AWidth, AHeight, cMarker, GFakeDC, GFakeOld, GFakeBits);
  GClip := Rect(0, 0, AWidth, AHeight);
end;

procedure TWin32ClientBufferTest.FreeFake;
begin
  if GFakeDC = 0 then Exit;
  SelectObject(GFakeDC, GFakeOld);
  DeleteObject(GFakeBmp);
  DeleteDC(GFakeDC);
  GFakeDC := 0;
end;

function TWin32ClientBufferTest.FakePixel(AX, AY: Integer): Cardinal;
begin
  Result := GFakeBits[AY * GFakeW + AX] and $FFFFFF;
end;

{ A fake screen of the client's size, then a real WM_PAINT. }
procedure TWin32ClientBufferTest.PaintNow(AForm: TObject);
var
  f: TBufForm;
  cr: Windows.RECT;
begin
  f := TBufForm(AForm);
  Windows.GetClientRect(f.Handle, @cr);
  if (GFakeDC = 0) or (GFakeW <> cr.Right) or (GFakeH <> cr.Bottom) then
    MakeFake(cr.Right, cr.Bottom);
  RedrawWindow(f.Handle, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
end;

{ ---- the premise ---- }

{ The size the LCL's own rule gives a window: its rect less the frame AdjustWindowRectEx works
  out from its style (win32 GetWindowSize / ExcludeBorder). Since #313 TTyForm's windows are
  read through a rule of their own -- but an application that installs a widgetset of its own
  keeps the LCL's, and the LCL sizes its double buffer from that reading. }
procedure LclRuleSize(AWnd: HWND; out AW, AH: Integer);
var wr, fr: Windows.RECT;
begin
  Windows.GetWindowRect(AWnd, @wr);
  fr.Left := 0; fr.Top := 0; fr.Right := 0; fr.Bottom := 0;
  Windows.AdjustWindowRectEx(@fr, DWORD(GetWindowLongPtr(AWnd, GWL_STYLE)), False,
    DWORD(GetWindowLongPtr(AWnd, GWL_EXSTYLE)));
  AW := (wr.Right - wr.Left) - (fr.Right - fr.Left);
  AH := (wr.Bottom - wr.Top) - (fr.Bottom - fr.Top);
end;

procedure TWin32ClientBufferTest.TestTheLclSizesItsBufferSmallerThanTheClient;
var
  f: TBufForm;
  cr: Windows.RECT;
  w, h: Integer;
begin
  // Premise of every test below, not a product change: turns red if the frame model ever
  // makes the LCL's own size rule agree with the client, and then the rest would prove nothing.
  f := TBufForm(NewForm(True));
  Windows.GetClientRect(f.Handle, @cr);
  LclRuleSize(f.Handle, w, h);
  AssertTrue(Format('shadow: client %dx%d is taller than the LCL rule''s %dx%d',
    [cr.Right, cr.Bottom, w, h]), cr.Bottom > h);
  f := TBufForm(NewForm(False));
  Windows.GetClientRect(f.Handle, @cr);
  LclRuleSize(f.Handle, w, h);
  AssertTrue(Format('no shadow: client %dx%d is wider than the LCL rule''s %dx%d',
    [cr.Right, cr.Bottom, w, h]), cr.Right > w);
  AssertTrue(Format('no shadow: client %dx%d is taller than the LCL rule''s %dx%d',
    [cr.Right, cr.Bottom, w, h]), cr.Bottom > h);
end;

{ ---- size ---- }

{ A full paint onto a fake screen 40 px larger than the client, clipped to the client as a screen
  DC is: the bitmap kept is at least the client and more than the LCL's GetWindowSize, the last
  column and row are the form's, and nothing beyond the client is touched. }
procedure TWin32ClientBufferTest.CheckTheBufferCoversTheClient(AShadow: Boolean);
var
  f: TBufForm;
  cr: Windows.RECT;
  sz: TSize;
  w, h: Integer;
begin
  f := TBufForm(NewForm(AShadow));
  Windows.GetClientRect(f.Handle, @cr);
  LCLIntf.GetWindowSize(f.Handle, w, h);
  MakeFake(cr.Right + 40, cr.Bottom + 40);
  GClip := Rect(0, 0, cr.Right, cr.Bottom);
  RedrawWindow(f.Handle, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
  sz := TyWin32PaintBufferSize(f.Handle);
  AssertEquals('one buffered paint', 1, GBegins);
  AssertTrue(Format('bitmap %dx%d at least the client %dx%d', [sz.cx, sz.cy, cr.Right, cr.Bottom]),
    (sz.cx >= cr.Right) and (sz.cy >= cr.Bottom));
  AssertTrue(Format('bitmap height %d more than the LCL''s %d', [sz.cy, h]), sz.cy > h);
  if not AShadow then
    AssertTrue(Format('bitmap width %d more than the LCL''s %d', [sz.cx, w]), sz.cx > w);
  AssertEquals('last column', Hex(Rgb24(cBg)), Hex(FakePixel(cr.Right - 1, cr.Bottom div 2)));
  AssertEquals('last row', Hex(Rgb24(cBg)), Hex(FakePixel(cr.Right div 2, cr.Bottom - 1)));
  AssertEquals('one past the last column: not blitted', Hex(cMarker),
    Hex(FakePixel(cr.Right, cr.Bottom div 2)));
  AssertEquals('one past the last row: not blitted', Hex(cMarker),
    Hex(FakePixel(cr.Right div 2, cr.Bottom)));
end;

procedure TWin32ClientBufferTest.TestTheBufferIsTheRealClientSize;
begin
  // Red without the WM_PAINT hook in Win32WS (no buffer is ever made: 0 x 0), or with a blit
  // of the bitmap's size instead of the update box.
  CheckTheBufferCoversTheClient(True);
end;

procedure TWin32ClientBufferTest.TestTheBufferIsTheRealClientSizeWithoutTheShadow;
begin
  // Red if the buffer is sized like the LCL's (GetWindowSize) instead of GetClientRect.
  CheckTheBufferCoversTheClient(False);
end;

{ ---- the edge ---- }

procedure TWin32ClientBufferTest.TestTheLastColumnAndRowAreTheFormsBackground;
var
  f: TBufForm;
  shadow: Boolean;
begin
  // Red without the buffer (the fake screen keeps its marker), or with a buffer the LCL's size.
  for shadow := False to True do
  begin
    f := TBufForm(NewForm(shadow));
    PaintNow(f);
    AssertEquals(Format('shadow=%s: last column', [BoolToStr(shadow, True)]),
      Hex(Rgb24(cBg)), Hex(FakePixel(GFakeW - 1, GFakeH div 2)));
    AssertEquals(Format('shadow=%s: last row', [BoolToStr(shadow, True)]),
      Hex(Rgb24(cBg)), Hex(FakePixel(GFakeW div 2, GFakeH - 1)));
    AssertEquals(Format('shadow=%s: corner', [BoolToStr(shadow, True)]),
      Hex(Rgb24(cBg)), Hex(FakePixel(GFakeW - 1, GFakeH - 1)));
    f.Free;
    FForms.Remove(f);
  end;
end;

procedure TWin32ClientBufferTest.TestWindowlessControlsAtTheRightAndBottomEdgesArePainted;
var
  f: TBufForm;
  r, b: TShape;
begin
  // Red without the buffer: the windowless controls at the edge are what the Surface was for.
  f := TBufForm(NewForm(True));
  b := TShape.Create(f);
  b.Align := alBottom;
  b.Height := 20;
  b.Brush.Color := cBottom;
  b.Pen.Color := cBottom;
  b.Parent := f;
  r := TShape.Create(f);
  r.Align := alRight;
  r.Width := 30;
  r.Brush.Color := cRight;
  r.Pen.Color := cRight;
  r.Parent := f;
  Pump;
  PaintNow(f);
  AssertEquals('the label aligned right reaches the last column',
    Hex(Rgb24(cRight)), Hex(FakePixel(GFakeW - 1, 40)));
  AssertEquals('the label aligned bottom reaches the last row',
    Hex(Rgb24(cBottom)), Hex(FakePixel(40, GFakeH - 1)));
end;

procedure TWin32ClientBufferTest.TestTheBufferFollowsAResize;
var
  f: TBufForm;
  cr: Windows.RECT;
  before, after: TSize;
begin
  // Red if the buffer is kept at its first size when the client outgrows it.
  f := TBufForm(NewForm(True));
  PaintNow(f);
  before := TyWin32PaintBufferSize(f.Handle);
  f.SetBounds(-4000, -4000, 520, 341);
  Pump;
  PaintNow(f);
  after := TyWin32PaintBufferSize(f.Handle);
  Windows.GetClientRect(f.Handle, @cr);
  AssertTrue('setup: the client outgrew the bitmap', before.cy < cr.Bottom);
  AssertTrue('width follows', after.cx >= cr.Right);
  AssertTrue('height follows', after.cy >= cr.Bottom);
  AssertEquals('and the new last row is painted', Hex(Rgb24(cBg)),
    Hex(FakePixel(GFakeW div 2, GFakeH - 1)));
end;

procedure TWin32ClientBufferTest.TestASmallResizeReusesTheBitmap;
var
  f: TBufForm;
  cr: Windows.RECT;
  before, after: TSize;
  grownBy: Integer;
begin
  // Red if the bitmap is made again at every size change (each step of an edge drag).
  f := TBufForm(NewForm(True));
  PaintNow(f);
  before := TyWin32PaintBufferSize(f.Handle);
  Windows.GetClientRect(f.Handle, @cr);
  AssertTrue(Format('setup: room to grow (%dx%d in %dx%d)', [cr.Right, cr.Bottom, before.cx, before.cy]),
    (before.cx >= cr.Right + 3) and (before.cy >= cr.Bottom + 20));
  grownBy := cr.Bottom;
  f.SetBounds(-4000, -4000, f.Width + 3, f.Height + 20);
  Pump;
  PaintNow(f);
  Windows.GetClientRect(f.Handle, @cr);
  after := TyWin32PaintBufferSize(f.Handle);
  AssertEquals('setup: the client grew', grownBy + 20, cr.Bottom);
  AssertEquals('the same bitmap: width', before.cx, after.cx);
  AssertEquals('the same bitmap: height', before.cy, after.cy);
  AssertEquals('and the new last row is painted', Hex(Rgb24(cBg)),
    Hex(FakePixel(GFakeW div 2, GFakeH - 1)));
end;

procedure TWin32ClientBufferTest.TestAMuchSmallerClientGivesTheMemoryBack;
var
  f: TBufForm;
  cr: Windows.RECT;
  before, after: TSize;
begin
  // Red if a bitmap more than twice the client's area is kept.
  f := TBufForm(NewForm(True));
  PaintNow(f);
  before := TyWin32PaintBufferSize(f.Handle);
  f.SetBounds(-4000, -4000, 220, 140);
  Pump;
  PaintNow(f);
  Windows.GetClientRect(f.Handle, @cr);
  after := TyWin32PaintBufferSize(f.Handle);
  AssertTrue(Format('smaller: %dx%d after %dx%d', [after.cx, after.cy, before.cx, before.cy]),
    Int64(after.cx) * after.cy < Int64(before.cx) * before.cy);
  AssertTrue('still the client', (after.cx >= cr.Right) and (after.cy >= cr.Bottom));
end;

procedure TWin32ClientBufferTest.TestHidingOrMinimisingReleasesTheBitmap;
var
  f: TBufForm;
begin
  // Red if a hidden or minimised window keeps its bitmap.
  f := TBufForm(NewForm(True));
  PaintNow(f);
  AssertTrue('setup: a bitmap', TyWin32PaintBufferSize(f.Handle).cx > 0);
  f.Visible := False;
  Pump;
  AssertEquals('hidden: none', 0, TyWin32PaintBufferSize(f.Handle).cx);
  f.Visible := True;
  Pump;
  PaintNow(f);
  AssertTrue('shown and painted: back', TyWin32PaintBufferSize(f.Handle).cx > 0);
  SendMessage(f.Handle, WM_SIZE, SIZE_MINIMIZED, 0);
  AssertEquals('minimised: none', 0, TyWin32PaintBufferSize(f.Handle).cx);
end;

procedure TWin32ClientBufferTest.TestNothingIsKeptForAPaintWithNothingToPaint;
var
  f: TBufForm;
begin
  // Red if the bitmap is made before BeginPaint has shown a non-empty clip: a form whose
  // children cover it (a form with a Surface) would keep one it never draws into.
  f := TBufForm(NewForm(True));
  MakeFake(10, 10);
  GClip := Rect(0, 0, 0, 0);
  RedrawWindow(f.Handle, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
  AssertEquals('a paint was begun', 1, GBegins);
  AssertEquals('and no bitmap kept', 0, TyWin32PaintBufferSize(f.Handle).cx);
end;

procedure TWin32ClientBufferTest.TestAnEmptyClientIsLeftToTheLcl;
var
  w: HWND;
begin
  // Red if a window with no client area is taken (BeginPaint would be called for nothing).
  w := CreateWindowEx(0, 'STATIC', nil, WS_POPUP, 0, 0, 0, 0, 0, 0, HInstance, nil);
  try
    MakeFake(10, 10);
    AssertFalse('not taken', TyWin32PaintBuffered(w, WNDPROC(@DefWindowProc)));
    AssertEquals('no BeginPaint', 0, GBegins);
  finally
    DestroyWindow(w);
  end;
end;

procedure TWin32ClientBufferTest.TestARecreatedWindowDropsItsBufferAndTheNewOnePaints;
var
  f: TBufForm;
  old: HWND;
  cr: Windows.RECT;
  sz: TSize;
begin
  // Red if WM_NCDESTROY does not release the buffer, or if the new HWND goes unbuffered.
  f := TBufForm(NewForm(True));
  PaintNow(f);
  old := f.Handle;
  AssertTrue('setup: the first window has a buffer', TyWin32PaintBufferSize(old).cx > 0);
  RecreateWnd(f);
  Pump;
  AssertTrue('a new window', f.Handle <> old);
  AssertEquals('the old window''s buffer is gone', 0, TyWin32PaintBufferSize(old).cx);
  GBegins := 0;
  PaintNow(f);
  Windows.GetClientRect(f.Handle, @cr);
  sz := TyWin32PaintBufferSize(f.Handle);
  AssertEquals('the new window paints buffered', 1, GBegins);
  AssertTrue('at least its client width', sz.cx >= cr.Right);
  AssertTrue('at least its client height', sz.cy >= cr.Bottom);
end;

{ ---- the update region ---- }

procedure TWin32ClientBufferTest.TestOnlyTheUpdateBoxIsPainted;
var
  f: TBufForm;
  box: TRect;
begin
  // Red without the explicit clip on the memory DC: the LCL then paints the whole client.
  f := TBufForm(NewForm(True));
  PaintNow(f);                     // allocate the fake screen at the client size
  MakeFake(GFakeW, GFakeH);        // fresh marker
  box := Rect(100, 50, 200, 120);
  GClip := box;
  RedrawWindow(f.Handle, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
  AssertEquals('the form painted the update box only: left', box.Left, f.PaintClip.Left);
  AssertEquals('top', box.Top, f.PaintClip.Top);
  AssertEquals('right', box.Right, f.PaintClip.Right);
  AssertEquals('bottom', box.Bottom, f.PaintClip.Bottom);
  AssertEquals('inside the box: the background', Hex(Rgb24(cBg)), Hex(FakePixel(150, 80)));
  AssertEquals('outside: untouched', Hex(cMarker), Hex(FakePixel(10, 10)));
  AssertEquals('outside, right edge: untouched', Hex(cMarker), Hex(FakePixel(GFakeW - 1, GFakeH - 1)));
end;

procedure TWin32ClientBufferTest.TestAnEmptyUpdateRegionPaintsNothingAndStillEnds;
var
  f: TBufForm;
  before, renders: Integer;
begin
  // Red if an empty region is NOT handed to the form (#316: it gets every WM_PAINT, as it does
  // unbuffered, so its OnPaint fires), if anything is rendered for it, or if EndPaint is
  // skipped on that path.
  f := TBufForm(NewForm(True));
  PaintNow(f);
  before := f.Paints;
  renders := f.BackgroundRenders;
  GBegins := 0;
  GEnds := 0;
  GClip := Rect(0, 0, 0, 0);
  RedrawWindow(f.Handle, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
  AssertEquals('BeginPaint once', 1, GBegins);
  AssertEquals('EndPaint once', 1, GEnds);
  AssertEquals('the form was asked to paint, once', before + 1, f.Paints);
  AssertEquals('and rendered nothing (#303)', renders, f.BackgroundRenders);
end;

{ ---- what is not taken ---- }

procedure TWin32ClientBufferTest.TestANotDoubleBufferedFormPaintsTheLclWay;
var
  f: TBufForm;
  before: Integer;
begin
  // Red if the hook buffers a form the LCL would not buffer (the GetDoubleBuffered gate).
  f := TBufForm(NewForm(True));
  f.DoubleBuffered := False;
  Pump;
  before := f.Paints;
  PaintNow(f);
  AssertEquals('the buffer was not used', 0, GBegins);
  AssertEquals('no buffer kept', 0, TyWin32PaintBufferSize(f.Handle).cx);
  AssertTrue('the LCL painted the form itself', f.Paints > before);
end;

procedure TWin32ClientBufferTest.TestTheLclPaintsIntoTheBufferAndGetsNoPaintRect;
var
  f: TBufForm;
begin
  // Red without the hook (the LCL then delivers its own DC). The empty rcPaint is the LCL's
  // reading of GetUpdateRect after BeginPaint: why the clip on the memory DC must be explicit.
  f := TBufForm(NewForm(True));
  PaintNow(f);
  AssertTrue('the LCL painted into a memory DC', GetObjectType(f.PaintDC) = OBJ_MEMDC);
  AssertTrue('not into the screen DC', f.PaintDC <> GFakeDC);
  AssertTrue('the LCL''s rcPaint is empty: ' + Format('%d,%d,%d,%d',
    [f.PaintRc.Left, f.PaintRc.Top, f.PaintRc.Right, f.PaintRc.Bottom]), IsRectEmpty(f.PaintRc));
end;

procedure TWin32ClientBufferTest.TestNoEraseReachesTheScreenWhileBeginPaintRuns;
var
  f: TBufForm;
  i: Integer;
  intoBuffer: Boolean;
begin
  // Red without the WM_ERASEBKGND answer in Win32WS: the LCL then erases the screen DC.
  f := TBufForm(NewForm(True));
  SetLength(f.EraseDCs, 0);
  GSendErase := True;
  PaintNow(f);
  intoBuffer := False;
  for i := 0 to High(f.EraseDCs) do
  begin
    AssertTrue('no erase on the screen DC', f.EraseDCs[i] <> GFakeDC);
    if f.EraseDCs[i] = f.PaintDC then intoBuffer := True;
  end;
  AssertTrue('the form''s erase went into the buffer', intoBuffer);
  AssertEquals('and the picture is complete', Hex(Rgb24(cBg)), Hex(FakePixel(GFakeW - 1, GFakeH - 1)));
end;

procedure TWin32ClientBufferTest.TestPaintToIsLeftToTheLclAndPrintClientMatches;
var
  f: TBufForm;
  r, b: TShape;
  wr: Windows.RECT;
  dc: HDC;
  old: HGDIOBJ;
  bmp: HBITMAP;
  bits: PCardinal;
  x, y, diffs: Integer;
begin
  // Red if the buffer takes WM_PRINT / WM_PRINTCLIENT (PaintTo) or paints a different picture.
  f := TBufForm(NewForm(True));
  b := TShape.Create(f);
  b.Align := alBottom;
  b.Height := 20;
  b.Brush.Color := cBottom;
  b.Pen.Color := cBottom;
  b.Parent := f;
  r := TShape.Create(f);
  r.Align := alRight;
  r.Width := 30;
  r.Brush.Color := cRight;
  r.Pen.Color := cRight;
  r.Parent := f;
  Pump;
  PaintNow(f);
  // PaintTo itself (WM_PRINT with the non-client part) is left to the LCL and Windows. It places
  // the client a caption's height low, because DefWindowProc lays the frame out from the style
  // (WS_CAPTION) -- that is as it was before the buffer and is not compared here.
  Windows.GetWindowRect(f.Handle, @wr);
  bmp := NewDib(wr.Right - wr.Left, wr.Bottom - wr.Top, cMarker, dc, old, bits);
  try
    GBegins := 0;
    f.PaintTo(dc, 0, 0);
    AssertEquals('PaintTo does not go through the buffer', 0, GBegins);
  finally
    SelectObject(dc, old);
    DeleteObject(bmp);
    DeleteDC(dc);
  end;
  // Its client part, WM_PRINTCLIENT, paints what the buffer paints.
  bmp := NewDib(GFakeW, GFakeH, cMarker, dc, old, bits);
  try
    SendMessage(f.Handle, WM_PRINTCLIENT, WPARAM(dc), PRF_CLIENT);
    AssertEquals('WM_PRINTCLIENT does not go through the buffer', 0, GBegins);
    diffs := 0;
    for y := 0 to GFakeH - 1 do
      for x := 0 to GFakeW - 1 do
        if (bits[y * GFakeW + x] and $FFFFFF) <> FakePixel(x, y) then
          Inc(diffs);
    AssertEquals('WM_PRINTCLIENT = the buffered picture, pixels that differ', 0, diffs);
  finally
    SelectObject(dc, old);
    DeleteObject(bmp);
    DeleteDC(dc);
  end;
end;

procedure TWin32ClientBufferTest.TestAnAllocationFailureLeavesThePaintToTheLcl;
var
  f: TBufForm;
  before: Integer;
begin
  // Red if a bitmap that cannot be made (after BeginPaint) leaves the update unpainted or raises:
  // it is painted straight onto the paint DC, complete.
  f := TBufForm(NewForm(True));
  TyWin32BufferCreateBitmap := @FailingCreateBitmap;
  before := f.Paints;
  PaintNow(f);
  AssertEquals('the paint was begun', 1, GBegins);
  AssertEquals('and ended', 1, GEnds);
  AssertEquals('no buffer kept', 0, TyWin32PaintBufferSize(f.Handle).cx);
  AssertTrue('the form painted', f.Paints > before);
  AssertTrue('straight onto the paint DC', f.PaintDC = GFakeDC);
  AssertEquals('to the last column', Hex(Rgb24(cBg)), Hex(FakePixel(GFakeW - 1, GFakeH - 1)));
end;

procedure TWin32ClientBufferTest.TestAWindowDestroyedByItsOwnPaintOnlyEndsThePaint;
var
  f: TBufForm;
  old: HWND;
begin
  // Red if a paint whose window was destroyed under it still blits (or paints) onto it.
  f := TBufForm(NewForm(True));
  PaintNow(f);                      // a bitmap, a fake screen of the client's size
  MakeFake(GFakeW, GFakeH);         // fresh marker
  old := f.Handle;
  GBegins := 0;
  GEnds := 0;
  f.RecreateInPaint := True;
  RedrawWindow(old, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
  AssertTrue('setup: the window was re-created in the paint', f.Handle <> old);
  AssertEquals('the paint was begun once', 1, GBegins);
  AssertEquals('and ended once', 1, GEnds);
  AssertEquals('nothing was copied onto the destroyed window', Hex(cMarker),
    Hex(FakePixel(GFakeW div 2, GFakeH div 2)));
  AssertEquals('its bitmap is gone', 0, TyWin32PaintBufferSize(old).cx);
end;

procedure TWin32ClientBufferTest.TestANestedPaintIsCompleteAndUnbuffered;
var
  f: TBufForm;
  s: TNestingShape;
  mem: HDC;
begin
  // Red without the nested-paint branch (the re-entrancy guard handing the paint to the LCL, or
  // no guard at all): the nested paint then does not reach the paint DC, or goes into the bitmap
  // the outer paint is using.
  f := TBufForm(NewForm(True));
  s := TNestingShape.Create(f);
  s.SetBounds(20, 20, 40, 40);
  s.Parent := f;
  Pump;
  PaintNow(f);
  MakeFake(GFakeW, GFakeH);         // fresh marker
  SetLength(f.PaintDCs, 0);
  GBegins := 0;
  s.Armed := True;
  RedrawWindow(f.Handle, nil, 0, RDW_INVALIDATE or RDW_INTERNALPAINT or RDW_UPDATENOW or RDW_NOCHILDREN);
  AssertTrue('setup: the nested paint was asked for', s.Nested);
  AssertEquals('two paints begun: the outer and the nested', 2, GBegins);
  AssertEquals('the form painted twice', 2, Length(f.PaintDCs));
  mem := f.PaintDCs[0];
  AssertTrue('the outer paint went into the bitmap', (mem <> GFakeDC) and (GetObjectType(mem) = OBJ_MEMDC));
  AssertTrue('the nested paint went straight onto the paint DC', f.PaintDCs[1] = GFakeDC);
  AssertEquals('right after the nested paint, the bottom-right pixel is the form''s',
    Hex(Rgb24(cBg)), Hex(s.Probe));
  AssertEquals('and after the outer one', Hex(Rgb24(cBg)), Hex(FakePixel(GFakeW - 1, GFakeH - 1)));
end;

procedure TWin32ClientBufferTest.TestOnlyTheUpdateRegionIsCopiedNotItsBox;
var
  f: TBufForm;
  r1, r2: Windows.RECT;
begin
  // Red if the blit ignores the paint DC's clip region (copies the whole bounding box), or if
  // the memory DC is not painted over that box.
  f := TBufForm(NewForm(True));
  PaintNow(f);
  MakeFake(GFakeW, GFakeH);         // fresh marker, GClip = the client
  r1 := Classes.Rect(20, 30, 60, 70);
  r2 := Classes.Rect(200, 150, 260, 190);
  Windows.InvalidateRect(f.Handle, @r1, False);
  Windows.InvalidateRect(f.Handle, @r2, False);
  UpdateWindow(f.Handle);
  AssertEquals('in the first rectangle: the background', Hex(Rgb24(cBg)), Hex(FakePixel(40, 50)));
  AssertEquals('in the second', Hex(Rgb24(cBg)), Hex(FakePixel(230, 170)));
  AssertEquals('in the box between them: untouched', Hex(cMarker), Hex(FakePixel(130, 100)));
  AssertEquals('in the box, beside the first: untouched', Hex(cMarker), Hex(FakePixel(40, 170)));
  AssertEquals('outside the box: untouched', Hex(cMarker), Hex(FakePixel(5, 5)));
end;

procedure TWin32ClientBufferTest.TestARightToLeftFormPaintsWhatTheLclPaints;
var
  f: TBufForm;
  l: TShape;
  t: TLabel;
  dc: HDC;
  old: HGDIOBJ;
  bmp: HBITMAP;
  bits: PCardinal;
  x, y, diffs: Integer;
begin
  // Red if the buffered picture of a BiDiMode = bdRightToLeft form differs from the LCL's own
  // painting of it (aligned and windowless controls, right-to-left text).
  f := TBufForm(NewForm(True));
  f.BiDiMode := bdRightToLeft;
  l := TShape.Create(f);
  l.Align := alLeft;
  l.Width := 30;
  l.Brush.Color := cLeft;
  l.Pen.Color := cLeft;
  l.Parent := f;
  t := TLabel.Create(f);
  t.Caption := 'FPL7 abc';
  t.Font.Height := -24;
  t.Font.Color := clBlack;
  t.Align := alTop;
  t.Parent := f;
  Pump;
  AssertTrue('setup: right to left', f.UseRightToLeftAlignment);
  GBegins := 0;
  PaintNow(f);
  AssertEquals('setup: buffered', 1, GBegins);
  bmp := NewDib(GFakeW, GFakeH, cMarker, dc, old, bits);
  try
    SendMessage(f.Handle, WM_PRINTCLIENT, WPARAM(dc), PRF_CLIENT);
    diffs := 0;
    for y := 0 to GFakeH - 1 do
      for x := 0 to GFakeW - 1 do
        if (bits[y * GFakeW + x] and $FFFFFF) <> FakePixel(x, y) then
          Inc(diffs);
    AssertEquals('the buffered picture = the LCL''s, pixels that differ', 0, diffs);
  finally
    SelectObject(dc, old);
    DeleteObject(bmp);
    DeleteDC(dc);
  end;
end;

{ A guard for a DC layout the LCL does not produce today: it gives a right-to-left form
  WS_EX_RTLREADING / WS_EX_RIGHT, never WS_EX_LAYOUTRTL. A window that has it (set by an
  application) gets a mirrored paint DC, and the memory DC must take that layout. }
procedure TWin32ClientBufferTest.TestAWindowLaidOutRightToLeftIsNotMirroredTwice;
var
  f: TBufForm;
  l: TShape;
  t: TLabel;
  dc: HDC;
  old: HGDIOBJ;
  bmp: HBITMAP;
  bits: PCardinal;
  x, y, diffs: Integer;
begin
  // Red if the memory DC does not take the paint DC's layout: the blit then mirrors the picture.
  f := TBufForm(NewForm(True));
  l := TShape.Create(f);
  l.Align := alLeft;
  l.Width := 30;
  l.Brush.Color := cLeft;
  l.Pen.Color := cLeft;
  l.Parent := f;
  // Text is what a mirrored DC draws differently from a mirrored copy of a plain one: the glyphs
  // stay readable. A shape alone comes out the same either way.
  t := TLabel.Create(f);
  t.Caption := 'FPL7';
  t.Font.Height := -28;
  t.Font.Color := clBlack;
  t.SetBounds(80, 60, 160, 40);
  t.Parent := f;
  SetWindowLong(f.Handle, GWL_EXSTYLE, GetWindowLong(f.Handle, GWL_EXSTYLE) or WS_EX_LAYOUTRTL);
  Pump;
  GRtl := True;
  GBegins := 0;
  PaintNow(f);
  AssertEquals('setup: buffered', 1, GBegins);
  // The reference: the LCL painting the same window straight into a mirrored DC.
  bmp := NewDib(GFakeW, GFakeH, cMarker, dc, old, bits);
  try
    GdiSetLayout(dc, LAYOUT_RTL);
    SendMessage(f.Handle, WM_PRINTCLIENT, WPARAM(dc), PRF_CLIENT);
    AssertEquals('setup: the reference has the shape at the right', Hex(Rgb24(cLeft)),
      Hex(bits[10 * GFakeW + GFakeW - 5] and $FFFFFF));
    diffs := 0;
    for y := 0 to GFakeH - 1 do
      for x := 0 to GFakeW - 1 do
        if (bits[y * GFakeW + x] and $FFFFFF) <> FakePixel(x, y) then
          Inc(diffs);
    AssertEquals('the buffered picture = the direct one, pixels that differ', 0, diffs);
  finally
    SelectObject(dc, old);
    DeleteObject(bmp);
    DeleteDC(dc);
  end;
end;

initialization
  RegisterTest(TWin32ClientBufferTest);
{$ENDIF}

end.
