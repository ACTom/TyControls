{ tyControls.ShellChangeNotifier.Bsd.inc -- the macOS / BSD worker (#448): kqueue on the vnode
  of Root, and a pipe the main thread writes to when the worker is to stop. A vnode says THAT
  the folder changed, never what changed in it, so every change is reported as sckChanged on
  Root -- the views read the folder again -- and WatchSubTree follows Root alone. Included by
  tyControls.ShellChangeNotifier on Darwin and the BSDs only.

  Compiled for macOS but never run where this library is developed: keep it small. }

const
  {$IFDEF DARWIN}
  { O_EVTONLY: open for events only, so the watch does not keep a volume from unmounting. }
  TyWatchOpenFlags = $8000;
  {$ELSE}
  TyWatchOpenFlags = O_RDONLY;
  {$ENDIF}

type
  TTyKqueueShellWatcher = class(TTyShellWatcher)
  private
    FKq: cint;
    FDirFd: cint;
    FPipe: TFilDes;
    FHavePipe: Boolean;
  protected
    procedure Execute; override;
    procedure Wake; override;
  public
    destructor Destroy; override;
  end;

destructor TTyKqueueShellWatcher.Destroy;
begin
  if FHavePipe then
  begin
    fpClose(FPipe[0]);
    fpClose(FPipe[1]);
  end;
  inherited Destroy;
end;

procedure TTyKqueueShellWatcher.Wake;
var
  b: Byte;
begin
  b := 1;
  if FHavePipe then fpWrite(FPipe[1], b, 1);
end;

procedure TTyKqueueShellWatcher.Execute;
var
  changes: array[0..1] of TKEvent;
  events: array[0..15] of TKEvent;
  ts: TTimeSpec;
  pts: PTimeSpec;
  wait, i: Integer;
  r: cint;
  stop: Boolean;
begin
  FKq := -1;
  FDirFd := -1;
  FHavePipe := fpPipe(FPipe) = 0;
  if FHavePipe then
  begin
    FKq := kqueue;
    FDirFd := fpOpen(PChar(FRoot), TyWatchOpenFlags);
  end;
  if (FKq >= 0) and (FDirFd >= 0) then
  begin
    EV_SET(@changes[0], FDirFd, EVFILT_VNODE, EV_ADD or EV_CLEAR,
      NOTE_WRITE or NOTE_DELETE or NOTE_RENAME or NOTE_EXTEND or NOTE_ATTRIB or NOTE_LINK, 0, nil);
    EV_SET(@changes[1], FPipe[0], EVFILT_READ, EV_ADD, 0, 0, nil);
    SignalReady(kevent(FKq, @changes[0], 2, nil, 0, nil) = 0);
  end
  else
    SignalReady(False);
  try
    if not Watching then Exit;
    stop := False;
    while not (Terminated or stop) do
    begin
      wait := WaitMs;
      if wait < 0 then
        pts := nil
      else
      begin
        ts.tv_sec := wait div 1000;
        ts.tv_nsec := (wait mod 1000) * 1000000;
        pts := @ts;
      end;
      r := kevent(FKq, nil, 0, @events[0], Length(events), pts);
      if Terminated then Break;
      if r < 0 then
      begin
        if fpgeterrno = ESysEINTR then Continue;
        Break;
      end;
      for i := 0 to r - 1 do
        if events[i].Ident = PtrUInt(FPipe[0]) then
          stop := True
        else
        begin
          Note(sckChanged, FRoot);
          { Root itself was deleted or moved away: say so, and stop watching (Watching goes
            False, as on Windows). }
          if (events[i].FFlags and (NOTE_DELETE or NOTE_RENAME or NOTE_REVOKE)) <> 0 then
          begin
            FlushIfDue(True);
            stop := True;
          end;
        end;
      FlushIfDue;
    end;
  finally
    if FDirFd >= 0 then fpClose(FDirFd);
    if FKq >= 0 then fpClose(FKq);
    FWatching := False;
  end;
end;
