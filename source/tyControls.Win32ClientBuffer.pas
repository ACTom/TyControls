unit tyControls.Win32ClientBuffer;
{$mode objfpc}{$H+}

{ Win32 only: paint a TTyForm through a buffer the size of its REAL client area.

  The LCL double-buffers a form's WM_PAINT (when TWSWinControl.GetDoubleBuffered says so -- by
  default on a local session, not over Remote Desktop) in win32callback.inc's PrepareDoubleBuffer,
  which sizes its bitmap with GetWindowSize. For a top-level window that is the window rectangle
  less a frame worked out from the window's STYLE bits (AdjustFormClientToWindowSize), as if
  WM_NCCALCSIZE were the default one. A TTyForm answers WM_NCCALCSIZE itself (tyControls.Win32WS):
  measured on Windows 10 for a 460 x 300 resizable form (before #313), the real client was
  444 x 292 with the window shadow (top-only frame) and 460 x 300 without it, while GetWindowSize
  answered 444 x 261 and 446 x 286. The LCL blits only its own size, so the rows and columns beyond
  it -- the form's own background and every windowless control there -- were never painted. A
  child window has no frame to subtract, which is the only reason TTyFormSurface reached the edge.
  Since #313 GetWindowSize answers a TTyForm's VISIBLE window (TTyWin32WidgetSet in
  tyControls.Win32WS), which is never less than its client; this buffer still serves an
  application whose own widgetset keeps the LCL's reading, and a paint it cannot take.

  TyWin32PaintBuffered takes over such a WM_PAINT in the form's subclass procedure and does what
  the LCL does, with the right size:
    1. BeginPaint, with WM_ERASEBKGND swallowed while it runs: the class background must not
       reach the screen before the picture does (TyWin32PaintBufferErasing). An empty clip box
       (a window whose children cover it -- a form with a TTyFormSurface) ends the paint here,
       and no bitmap is made or kept for it;
    2. make sure the bitmap kept for the window is at least the client's size (see EnsureBuffer
       for the policy); if none can be had, the update is painted straight onto the paint DC;
    3. give the memory DC the paint DC's layout (a WS_EX_LAYOUTRTL window paints mirrored; with
       both DCs alike the blit copies straight), fill the update box with COLOR_BTNFACE as the
       LCL fills its own buffer, and clip it to that box;
    4. hand the previous window procedure WM_PAINT with the memory DC in wParam. The LCL then
       paints the form and its windowless controls into it (SendPaintMessage's ControlDC branch):
       no BeginPaint of its own, no buffer of its own, and the form's erase goes into this DC.
       That branch takes rcPaint from GetUpdateRect, which is empty once BeginPaint has
       validated the region; nothing in the LCL's paint path reads rcPaint, so what limits the
       painting is the clip set in step 3 and nothing else;
    5. BitBlt the update box to the paint DC (whose clip is the update region less the child
       windows, WS_CLIPCHILDREN) and EndPaint.
  The buffer is kept per window and released when the window is hidden, minimised or destroyed
  (TyWin32ReleasePaintBuffer, from Win32WS); the next paint makes it again. A re-created window
  is a new HWND and starts with none. WM_PAINT with a DC already in wParam,
  WM_PRINT / WM_PRINTCLIENT (PaintTo) and a form the LCL would not double-buffer never come here.

  The whole unit is under LCLWin32: on every other widgetset it is empty. }

interface

{$IFDEF LCLWin32}
uses
  Windows, Types;

{ Paint Wnd's client through a buffer at least GetClientRect's size by handing APrevProc a
  WM_PAINT with a memory DC (see the unit comment). Returns False when it did not take the
  paint -- no client area, or a BeginPaint that gave no DC -- and then no BeginPaint is left
  open: the caller lets the message through unchanged. A paint that arrives while one is running
  for Wnd is painted straight onto its paint DC (see the implementation). }
function TyWin32PaintBuffered(Wnd: HWND; APrevProc: WNDPROC): Boolean;
{ True when the LCL would double-buffer Wnd's WM_PAINT itself: the window belongs to a control
  whose widgetset class says GetDoubleBuffered (the question SendPaintMessage asks). }
function TyWin32WantsPaintBuffer(Wnd: HWND): Boolean;
{ True while TyWin32PaintBuffered is inside BeginPaint for Wnd: the WM_ERASEBKGND that BeginPaint
  sends then carries the screen DC and is answered "erased" without reaching the LCL. }
function TyWin32PaintBufferErasing(Wnd: HWND): Boolean;
{ Forget and free what is kept for Wnd (hidden, minimised, WM_NCDESTROY). Safe for a window
  that has none. }
procedure TyWin32ReleasePaintBuffer(Wnd: HWND);
{ For tests: the size of the bitmap kept for Wnd (at least its client, see EnsureBuffer), (0,0)
  when none. }
function TyWin32PaintBufferSize(Wnd: HWND): TSize;

type
  TTyWin32BeginPaintFn = function(Wnd: HWND; var PS: TPaintStruct): HDC;
  TTyWin32EndPaintFn = procedure(Wnd: HWND; var PS: TPaintStruct);
  TTyWin32CreateBitmapFn = function(DC: HDC; AWidth, AHeight: Integer): HBITMAP;

var
  { Seams for the tests: a window a test can paint is not on the screen, and its own paint DC
    clips everything away. The defaults are BeginPaint, EndPaint and CreateCompatibleBitmap. }
  TyWin32BufferBeginPaint: TTyWin32BeginPaintFn;
  TyWin32BufferEndPaint: TTyWin32EndPaintFn;
  TyWin32BufferCreateBitmap: TTyWin32CreateBitmapFn;
{$ENDIF}

implementation

{$IFDEF LCLWin32}
uses
  Classes, Controls, WSControls;

type
  PBufState = ^TBufState;
  TBufState = record
    Wnd: HWND;
    DC: HDC;              // memory DC, kept with the bitmap selected
    Bitmap: HBITMAP;
    OldBitmap: HGDIOBJ;   // the DC's own 1x1 bitmap, selected back before the DC goes
    Width, Height, Bits: Integer;
    Painting: Boolean;    // inside TyWin32PaintBuffered for this window
    BeginningPaint: Boolean;
    Released: Boolean;    // released while painting: freed when the paint unwinds
  end;

var
  GBuffers: array of PBufState;

function GdiGetLayout(ADC: HDC): DWORD; stdcall; external 'gdi32.dll' name 'GetLayout';
function GdiSetLayout(ADC: HDC; ALayout: DWORD): DWORD; stdcall; external 'gdi32.dll' name 'SetLayout';

function DefaultBeginPaint(Wnd: HWND; var PS: TPaintStruct): HDC;
begin
  Result := Windows.BeginPaint(Wnd, PS);
end;

procedure DefaultEndPaint(Wnd: HWND; var PS: TPaintStruct);
begin
  Windows.EndPaint(Wnd, PS);
end;

function DefaultCreateBitmap(DC: HDC; AWidth, AHeight: Integer): HBITMAP;
begin
  Result := Windows.CreateCompatibleBitmap(DC, AWidth, AHeight);
end;

function FindBuf(Wnd: HWND): PBufState;
var i: Integer;
begin
  for i := 0 to High(GBuffers) do
    if GBuffers[i]^.Wnd = Wnd then Exit(GBuffers[i]);
  Result := nil;
end;

procedure FreeGdi(st: PBufState);
begin
  if st^.DC <> 0 then
  begin
    if st^.Bitmap <> 0 then
    begin
      SelectObject(st^.DC, st^.OldBitmap);
      DeleteObject(st^.Bitmap);
    end;
    DeleteDC(st^.DC);
  end;
  st^.DC := 0;
  st^.Bitmap := 0;
  st^.OldBitmap := 0;
  st^.Width := 0;
  st^.Height := 0;
  st^.Bits := 0;
end;

procedure DropBuf(st: PBufState);
var i, last: Integer;
begin
  FreeGdi(st);
  for i := 0 to High(GBuffers) do
    if GBuffers[i] = st then
    begin
      last := High(GBuffers);
      GBuffers[i] := GBuffers[last];   // swap-remove (order irrelevant)
      SetLength(GBuffers, last);
      Break;
    end;
  Dispose(st);
end;

const
  cBufferStep = 64;   // the bitmap's sides are rounded up to a multiple of this

function RoundUpStep(AValue: Integer): Integer;
begin
  Result := ((AValue + cBufferStep - 1) div cBufferStep) * cBufferStep;
end;

{ A bitmap at least AWidth x AHeight, at the paint DC's depth, in st's memory DC. The policy:
  kept while it is at least the client's size and the client's area is at least half its own;
  otherwise made again with each side rounded up to a multiple of 64 px -- so an edge drag
  re-creates it once every 64 px of growth, not at every step, and a window shrunk to less than
  half the area gives the memory back. A change of the paint DC's depth (another monitor) makes
  it again too. On failure everything kept is freed, so that the size reported is the truth and
  the next paint tries again from nothing. }
function EnsureBuffer(st: PBufState; AWidth, AHeight: Integer; ATarget: HDC): Boolean;
var
  bits, w, h: Integer;
  bmp: HBITMAP;
  old: HGDIOBJ;
begin
  Result := False;
  bits := GetDeviceCaps(ATarget, BITSPIXEL) * GetDeviceCaps(ATarget, PLANES);
  if (st^.Bitmap <> 0) and (st^.Bits = bits)
     and (st^.Width >= AWidth) and (st^.Height >= AHeight)
     and (Int64(AWidth) * AHeight * 2 >= Int64(st^.Width) * st^.Height) then
    Exit(True);
  w := RoundUpStep(AWidth);
  h := RoundUpStep(AHeight);
  if st^.DC = 0 then
    st^.DC := CreateCompatibleDC(ATarget);
  if st^.DC <> 0 then
    bmp := TyWin32BufferCreateBitmap(ATarget, w, h)
  else
    bmp := 0;
  if bmp = 0 then
  begin
    FreeGdi(st);
    Exit;
  end;
  old := SelectObject(st^.DC, bmp);
  if (old = 0) or (old = HGDIOBJ(PtrInt(-1))) then   // NULL or HGDI_ERROR
  begin
    DeleteObject(bmp);
    FreeGdi(st);
    Exit;
  end;
  if st^.Bitmap = 0 then
    st^.OldBitmap := old
  else
    DeleteObject(st^.Bitmap);   // the previous one; `old` is that bitmap
  st^.Bitmap := bmp;
  st^.Width := w;
  st^.Height := h;
  st^.Bits := bits;
  Result := True;
end;

function TyWin32WantsPaintBuffer(Wnd: HWND): Boolean;
var
  ctl: TWinControl;
begin
  ctl := FindControl(Wnd);
  Result := (ctl <> nil) and not (csDesigning in ctl.ComponentState)
    and TWSWinControlClass(ctl.WidgetSetClass).GetDoubleBuffered(ctl);
end;

function TyWin32PaintBufferErasing(Wnd: HWND): Boolean;
var
  st: PBufState;
begin
  st := FindBuf(Wnd);
  Result := (st <> nil) and st^.BeginningPaint;
end;

function TyWin32PaintBuffered(Wnd: HWND; APrevProc: WNDPROC): Boolean;
var
  st: PBufState;
  client, dirty: Windows.RECT;
  ps: TPaintStruct;
  target: HDC;
  kind, saved: Integer;
  layout: DWORD;
begin
  Result := False;
  if not Windows.GetClientRect(Wnd, @client) or (client.Right <= 0) or (client.Bottom <= 0) then
    Exit;
  st := FindBuf(Wnd);
  if st = nil then
  begin
    New(st);
    FillChar(st^, SizeOf(st^), 0);
    st^.Wnd := Wnd;
    SetLength(GBuffers, Length(GBuffers) + 1);
    GBuffers[High(GBuffers)] := st;
  end;
  if st^.Painting then
  begin
    { A paint inside our own paint (a control that calls Update or ProcessMessages from its
      Paint). The bitmap is in use; handed back with wParam = 0 the LCL would paint it through
      its own too-small buffer and leave the right and bottom rows. So: BeginPaint, the paint DC
      itself to the LCL -- unbuffered but complete -- and EndPaint. }
    st^.BeginningPaint := True;
    try
      target := TyWin32BufferBeginPaint(Wnd, ps);
    finally
      st^.BeginningPaint := False;
    end;
    if target = 0 then Exit;
    Result := True;
    try
      CallWindowProc(APrevProc, Wnd, WM_PAINT, WPARAM(target), 0);
    finally
      TyWin32BufferEndPaint(Wnd, ps);
    end;
    Exit;
  end;

  st^.Painting := True;
  try
    st^.BeginningPaint := True;
    try
      target := TyWin32BufferBeginPaint(Wnd, ps);
    finally
      st^.BeginningPaint := False;
    end;
    if target = 0 then Exit;
    Result := True;
    try
      kind := GetClipBox(target, @dirty);
      if kind = NULLREGION then
      begin
        { Nothing of the window shows -- its children cover it, or it is off the screen: no
          bitmap. The paint still goes to the window, onto the paint DC (which clips all of it
          away), so that it runs as it does unbuffered: a form gets every WM_PAINT, and its
          OnPaint fires for each (#316). What it would render is skipped there (#303). }
        CallWindowProc(APrevProc, Wnd, WM_PAINT, WPARAM(target), 0);
        Exit;
      end;
      // Only now, with something to paint, is a bitmap made or kept. Without one the update
      // is painted straight onto the paint DC below.
      if (kind <> ERROR) and EnsureBuffer(st, client.Right, client.Bottom, target) then
      begin
        layout := GdiGetLayout(target);
        if layout = GDI_ERROR then layout := 0;
        GdiSetLayout(st^.DC, layout);
        saved := SaveDC(st^.DC);
        try
          SelectClipRgn(st^.DC, 0);
          IntersectClipRect(st^.DC, dirty.Left, dirty.Top, dirty.Right, dirty.Bottom);
          FillRect(st^.DC, dirty, GetSysColorBrush(COLOR_BTNFACE));
          CallWindowProc(APrevProc, Wnd, WM_PAINT, WPARAM(st^.DC), 0);
        finally
          RestoreDC(st^.DC, saved);
        end;
        // The window was destroyed (or released) by its own paint: nothing to show, and the
        // previous procedure must not be called for it again. Only the paint is ended.
        if st^.Released then Exit;
        if BitBlt(target, dirty.Left, dirty.Top, dirty.Right - dirty.Left,
             dirty.Bottom - dirty.Top, st^.DC, dirty.Left, dirty.Top, SRCCOPY) then
          Exit;
      end;
      if st^.Released then Exit;
      // No clip box, no bitmap or no copy: paint the update straight onto the paint DC.
      CallWindowProc(APrevProc, Wnd, WM_PAINT, WPARAM(target), 0);
    finally
      TyWin32BufferEndPaint(Wnd, ps);
    end;
  finally
    st^.Painting := False;
    if st^.Released then DropBuf(st);
  end;
end;

procedure TyWin32ReleasePaintBuffer(Wnd: HWND);
var
  st: PBufState;
begin
  st := FindBuf(Wnd);
  if st = nil then Exit;
  if st^.Painting then
    st^.Released := True   // the paint on the stack frees it as it unwinds
  else
    DropBuf(st);
end;

function TyWin32PaintBufferSize(Wnd: HWND): TSize;
var
  st: PBufState;
begin
  st := FindBuf(Wnd);
  if (st <> nil) and (st^.Bitmap <> 0) and not st^.Released then
  begin
    Result.cx := st^.Width;
    Result.cy := st^.Height;
  end
  else
  begin
    Result.cx := 0;
    Result.cy := 0;
  end;
end;

initialization
  TyWin32BufferBeginPaint := @DefaultBeginPaint;
  TyWin32BufferEndPaint := @DefaultEndPaint;
  TyWin32BufferCreateBitmap := @DefaultCreateBitmap;

finalization
  while Length(GBuffers) > 0 do
    DropBuf(GBuffers[High(GBuffers)]);
{$ENDIF}

end.
