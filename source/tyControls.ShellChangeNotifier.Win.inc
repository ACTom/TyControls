{ tyControls.ShellChangeNotifier.Win.inc -- the Windows worker (#448): ReadDirectoryChangesW
  on the folder, overlapped, so the thread can wait on it and on its stop signal at once.
  Included by tyControls.ShellChangeNotifier on Windows only. }

const
  TyFileListDirectory = $0001;
  { winnt.h FILE_NOTIFY_CHANGE_*, in TTyNotifyFilter's order. }
  cTyNotifyMask: array[TTyNotifyFilter] of DWORD = ($001, $002, $004, $008, $010, $100);
  TyFileActionAdded         = 1;
  TyFileActionRemoved       = 2;
  TyFileActionModified      = 3;
  TyFileActionRenamedOld    = 4;
  TyFileActionRenamedNew    = 5;
  { 64 KB: the most ReadDirectoryChangesW takes for a folder on a network share. }
  TyWatchBufferDWords       = 16384;

type
  TTyFileNotifyInformation = record
    NextEntryOffset: DWORD;
    Action: DWORD;
    FileNameLength: DWORD;               { in bytes }
    FileName: array[0..0] of WideChar;
  end;
  PTyFileNotifyInformation = ^TTyFileNotifyInformation;

  TTyWinShellWatcher = class(TTyShellWatcher)
  private
    FDir: THandle;
    FStop: THandle;
    FIoEvent: THandle;
    FOverlapped: TOverlapped;
    FBuffer: array of DWORD;             { DWORD-aligned, as the call requires }
    FMask: DWORD;
    FIssued: Boolean;                    { a read is outstanding }
    FOldName: string;                    { the first half of a rename, until its second }
    function Issue: Boolean;
    procedure Parse(ABytes: DWORD);
  protected
    procedure Execute; override;
    procedure Wake; override;
  public
    destructor Destroy; override;
  end;

function TyReadDirectoryChangesW(hDirectory: THandle; lpBuffer: Pointer; nBufferLength: DWORD;
  bWatchSubtree: BOOL; dwNotifyFilter: DWORD; lpBytesReturned: PDWORD;
  lpOverlapped: POverlapped; lpCompletionRoutine: Pointer): BOOL; stdcall;
  external 'kernel32.dll' name 'ReadDirectoryChangesW';

destructor TTyWinShellWatcher.Destroy;
begin
  if FStop <> 0 then CloseHandle(FStop);
  inherited Destroy;
end;

procedure TTyWinShellWatcher.Wake;
begin
  if FStop <> 0 then SetEvent(FStop);
end;

function TTyWinShellWatcher.Issue: Boolean;
begin
  ResetEvent(FIoEvent);
  FillChar(FOverlapped, SizeOf(FOverlapped), 0);
  FOverlapped.hEvent := FIoEvent;
  Result := TyReadDirectoryChangesW(FDir, @FBuffer[0], Length(FBuffer) * SizeOf(DWORD),
    FSubTree, FMask, nil, @FOverlapped, nil);
  FIssued := Result;
end;

procedure TTyWinShellWatcher.Parse(ABytes: DWORD);
var
  p: PByte;
  info: PTyFileNotifyInformation;
  ws: UnicodeString;
  path, base: string;
begin
  base := AppendPathDelim(FRoot);
  p := @FBuffer[0];
  repeat
    info := PTyFileNotifyInformation(p);
    SetString(ws, PWideChar(@info^.FileName[0]), info^.FileNameLength div SizeOf(WideChar));
    path := base + UTF8Encode(ws);
    case info^.Action of
      TyFileActionAdded:    Note(sckAdded, path);
      TyFileActionRemoved:  Note(sckRemoved, path);
      TyFileActionModified: Note(sckModified, path);
      TyFileActionRenamedOld:
        FOldName := path;
      TyFileActionRenamedNew:
        begin
          { The second half without the first is something moved in from outside. }
          if FOldName <> '' then Note(sckRenamed, path, FOldName) else Note(sckAdded, path);
          FOldName := '';
        end;
    end;
    if info^.NextEntryOffset = 0 then Break;
    Inc(p, info^.NextEntryOffset);
  until PtrUInt(p) >= PtrUInt(@FBuffer[0]) + ABytes;
end;

procedure TTyWinShellWatcher.Execute;
var
  handles: array[0..1] of THandle;
  r, bytes, timeout: DWORD;
  f: TTyNotifyFilter;
  wait: Integer;
begin
  FStop := CreateEventW(nil, True, False, nil);
  FIoEvent := CreateEventW(nil, True, False, nil);
  FMask := 0;
  for f := Low(TTyNotifyFilter) to High(TTyNotifyFilter) do
    if f in FFilters then FMask := FMask or cTyNotifyMask[f];
  SetLength(FBuffer, TyWatchBufferDWords);
  { Every share mode: watching a folder must not stop anyone renaming or deleting it. }
  FDir := CreateFileW(PWideChar(UTF8Decode(FRoot)), TyFileListDirectory,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE, nil, OPEN_EXISTING,
    FILE_FLAG_BACKUP_SEMANTICS or FILE_FLAG_OVERLAPPED, 0);
  try
    { The first read is issued before the constructor is let go: what changes from then on is
      buffered by the system, even before this thread waits. }
    SignalReady((FDir <> INVALID_HANDLE_VALUE) and (FStop <> 0) and (FIoEvent <> 0) and Issue);
    if not FIssued then Exit;
    handles[0] := FIoEvent;
    handles[1] := FStop;
    while not Terminated do
    begin
      wait := WaitMs;
      if wait < 0 then timeout := INFINITE else timeout := DWORD(wait);
      r := WaitForMultipleObjects(2, @handles[0], False, timeout);
      if Terminated or (r = WAIT_OBJECT_0 + 1) then Break;
      if r = WAIT_TIMEOUT then
      begin
        FlushIfDue;
        Continue;
      end;
      if r <> WAIT_OBJECT_0 then Break;   { WAIT_FAILED }
      bytes := 0;
      FIssued := False;
      if not GetOverlappedResult(FDir, FOverlapped, bytes, False) then
      begin
        { The folder itself went away, or the handle broke: say the folder changed and stop. }
        Note(sckChanged, FRoot);
        FlushIfDue(True);
        Break;
      end;
      if bytes = 0 then
        Note(sckChanged, FRoot)   { more changed than the buffer held: look again }
      else
        Parse(bytes);
      FlushIfDue;
      if not Issue then
      begin
        Note(sckChanged, FRoot);
        FlushIfDue(True);
        Break;
      end;
    end;
  finally
    if FIssued then
    begin
      { The read was issued by this thread, so CancelIo reaches it; then wait for it to be
        done with the buffer before the buffer goes. }
      CancelIo(FDir);
      bytes := 0;
      GetOverlappedResult(FDir, FOverlapped, bytes, True);
      FIssued := False;
    end;
    if FDir <> INVALID_HANDLE_VALUE then CloseHandle(FDir);
    if FIoEvent <> 0 then CloseHandle(FIoEvent);
    FDir := INVALID_HANDLE_VALUE;
    FIoEvent := 0;
    FWatching := False;   { the folder went away, or the watch was stopped }
  end;
end;
