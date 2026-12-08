{ tyControls.ShellChangeNotifier.Linux.inc -- the Linux worker (#448): inotify, one watch per
  folder (Root, and with WatchSubTree every folder under it, new ones as they come), and a
  pipe the main thread writes to when the worker is to stop. Included by
  tyControls.ShellChangeNotifier on Linux only.

  Compiled for Linux but run only there: keep it small. }

const
  { No more watches than this per notifier: the system-wide limit (fs.inotify.max_user_watches)
    is shared with every other program, and a tree that big is better watched from above. }
  TyInotifyMaxWatches = 8192;

type
  TTyInotifyWatch = record
    Wd: cint;
    Path: string;
  end;

  TTyInotifyShellWatcher = class(TTyShellWatcher)
  private
    FFd: cint;
    FPipe: TFilDes;
    FHavePipe: Boolean;
    FWatches: array of TTyInotifyWatch;
    FMask: cuint32;
    FMovedFrom: string;
    FMovedCookie: cuint32;
    procedure AddWatch(const APath: string; ARecurse: Boolean);
    function PathOfWd(AWd: cint): string;
    procedure DropWd(AWd: cint);
    procedure Parse(ABuf: PByte; ALen: PtrInt);
    function Wanted(AIsDir: Boolean): Boolean;
  protected
    procedure Execute; override;
    procedure Wake; override;
  public
    destructor Destroy; override;
  end;

destructor TTyInotifyShellWatcher.Destroy;
begin
  if FHavePipe then
  begin
    fpClose(FPipe[0]);
    fpClose(FPipe[1]);
  end;
  inherited Destroy;
end;

procedure TTyInotifyShellWatcher.Wake;
var
  b: Byte;
begin
  b := 1;
  if FHavePipe then fpWrite(FPipe[1], b, 1);
end;

function TTyInotifyShellWatcher.Wanted(AIsDir: Boolean): Boolean;
begin
  if AIsDir then Result := nfDirNameChange in FFilters
  else Result := nfFileNameChange in FFilters;
end;

procedure TTyInotifyShellWatcher.AddWatch(const APath: string; ARecurse: Boolean);
var
  wd: cint;
  n: Integer;
  sr: TSearchRec;
  st: Stat;
begin
  if Length(FWatches) >= TyInotifyMaxWatches then Exit;
  wd := inotify_add_watch(FFd, PChar(APath), FMask);
  if wd < 0 then Exit;
  n := Length(FWatches);
  SetLength(FWatches, n + 1);
  FWatches[n].Wd := wd;
  FWatches[n].Path := ChompPathDelim(APath);
  if not ARecurse then Exit;
  if FindFirst(AppendPathDelim(APath) + '*', faAnyFile, sr) = 0 then
    try
      repeat
        if (sr.Name = '.') or (sr.Name = '..') then Continue;
        if (sr.Attr and faDirectory) = 0 then Continue;
        { A link to a folder is not followed: it can point back up the tree. }
        if (fpLStat(AppendPathDelim(APath) + sr.Name, st) = 0) and fpS_ISLNK(st.st_mode) then
          Continue;
        AddWatch(AppendPathDelim(APath) + sr.Name, True);
      until (FindNext(sr) <> 0) or (Length(FWatches) >= TyInotifyMaxWatches);
    finally
      FindClose(sr);
    end;
end;

function TTyInotifyShellWatcher.PathOfWd(AWd: cint): string;
var
  i: Integer;
begin
  for i := 0 to High(FWatches) do
    if FWatches[i].Wd = AWd then Exit(FWatches[i].Path);
  Result := '';
end;

procedure TTyInotifyShellWatcher.DropWd(AWd: cint);
var
  i: Integer;
begin
  for i := 0 to High(FWatches) do
    if FWatches[i].Wd = AWd then
    begin
      FWatches[i] := FWatches[High(FWatches)];
      SetLength(FWatches, Length(FWatches) - 1);
      Exit;
    end;
end;

procedure TTyInotifyShellWatcher.Parse(ABuf: PByte; ALen: PtrInt);
var
  p, stop: PByte;
  ev: Pinotify_event;
  dir, path: string;
  isDir: Boolean;
  head: PtrUInt;
begin
  p := ABuf;
  stop := ABuf + ALen;
  while p < stop do
  begin
    ev := Pinotify_event(p);
    head := PtrUInt(@ev^.name) - PtrUInt(ev);
    dir := PathOfWd(ev^.wd);
    if ev^.len > 0 then
      path := AppendPathDelim(dir) + StrPas(PChar(@ev^.name))
    else
      path := dir;
    isDir := (ev^.mask and IN_ISDIR) <> 0;
    if (ev^.mask and IN_Q_OVERFLOW) <> 0 then
      Note(sckChanged, FRoot)
    else if (ev^.mask and IN_IGNORED) <> 0 then
      DropWd(ev^.wd)
    else if dir <> '' then
    begin
      if (ev^.mask and IN_CREATE) <> 0 then
      begin
        if isDir and FSubTree then AddWatch(path, True);
        if Wanted(isDir) then Note(sckAdded, path);
      end;
      if (ev^.mask and IN_DELETE) <> 0 then
        if Wanted(isDir) then Note(sckRemoved, path);
      if (ev^.mask and IN_MOVED_FROM) <> 0 then
      begin
        if FMovedFrom <> '' then Note(sckRemoved, FMovedFrom);
        FMovedFrom := path;
        FMovedCookie := ev^.cookie;
      end;
      if (ev^.mask and IN_MOVED_TO) <> 0 then
      begin
        if isDir and FSubTree then AddWatch(path, True);
        if Wanted(isDir) then
          if (FMovedFrom <> '') and (FMovedCookie = ev^.cookie) then
            Note(sckRenamed, path, FMovedFrom)
          else
            Note(sckAdded, path);
        FMovedFrom := '';
      end;
      if (ev^.mask and (IN_MODIFY or IN_ATTRIB)) <> 0 then
        Note(sckModified, path);
      if (ev^.mask and (IN_DELETE_SELF or IN_MOVE_SELF)) <> 0 then
        Note(sckChanged, dir);
    end;
    Inc(p, head + PtrUInt(ev^.len));
  end;
  { The other half of a move never came: it went out of the watched tree. }
  if FMovedFrom <> '' then
  begin
    Note(sckRemoved, FMovedFrom);
    FMovedFrom := '';
  end;
end;

procedure TTyInotifyShellWatcher.Execute;
var
  fds: array[0..1] of pollfd;
  buf: array[0..16383] of Byte;
  n: TSsize;
  r: cint;
begin
  FHavePipe := fpPipe(FPipe) = 0;
  FMask := IN_CREATE or IN_DELETE or IN_MOVED_FROM or IN_MOVED_TO or IN_DELETE_SELF
    or IN_MOVE_SELF or IN_ONLYDIR or IN_DONT_FOLLOW;
  if FFilters * [nfSizeChange, nfWriteChange] <> [] then FMask := FMask or IN_MODIFY;
  if FFilters * [nfAttributeChange, nfSecurityChange] <> [] then FMask := FMask or IN_ATTRIB;
  FFd := inotify_init1(IN_CLOEXEC);
  if (FFd >= 0) and FHavePipe then AddWatch(FRoot, FSubTree);
  SignalReady(Length(FWatches) > 0);
  if Length(FWatches) = 0 then
  begin
    if FFd >= 0 then fpClose(FFd);
    Exit;
  end;
  try
    while not Terminated do
    begin
      fds[0].fd := FFd;
      fds[0].events := POLLIN;
      fds[0].revents := 0;
      fds[1].fd := FPipe[0];
      fds[1].events := POLLIN;
      fds[1].revents := 0;
      r := fpPoll(@fds[0], 2, WaitMs);
      if Terminated then Break;
      if r < 0 then
      begin
        if fpgeterrno = ESysEINTR then Continue;
        Break;
      end;
      if r = 0 then
      begin
        FlushIfDue;
        Continue;
      end;
      if (fds[1].revents and POLLIN) <> 0 then Break;
      if (fds[0].revents and POLLIN) <> 0 then
      begin
        n := fpRead(FFd, buf, SizeOf(buf));
        if n > 0 then Parse(@buf[0], n);
      end;
      FlushIfDue;
    end;
  finally
    fpClose(FFd);
    FWatching := False;
  end;
end;
