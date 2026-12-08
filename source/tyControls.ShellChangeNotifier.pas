unit tyControls.ShellChangeNotifier;
{$mode objfpc}{$H+}

{ #448. TTyShellChangeNotifier -- a non-visual component that watches a folder and says, on
  the main thread, when something in it changed: VCL's TShellChangeNotifier, and the watcher
  the shell list and tree refresh themselves from (their AutoRefresh).

  One worker thread per active notifier waits on the platform's own facility:
    Windows     ReadDirectoryChangesW            names each entry and what happened to it
    Linux       inotify                          the same
    macOS, BSD  kqueue on the folder's vnode     only that the folder changed
  Elsewhere there is no backend: the notifier is never Watching and never fires.

  The worker gathers what the platform reports for Latency milliseconds after the first of it,
  merges repeats, and queues ONE delivery to the main thread (TThread.Queue); OnChange then
  gets the whole batch. So a copy of a thousand files is a handful of events, not a thousand,
  and a handler never runs on the worker. The main thread must be pumping (an LCL program's
  message loop is; a console program calls CheckSynchronize).

  The backends are in the include files beside this unit, one per platform. Only the Windows
  one runs on the machine this library is developed on; the Linux and BSD ones are compiled
  for those targets and kept small on purpose. }

interface

uses
  Classes, SysUtils, SyncObjs,
  tyControls.Component;

type
  { What kinds of change a notifier watches for -- VCL's TNotifyFilter, value for value (LCL
    has no watcher of its own). Only Windows tells them apart; inotify watches names, sizes,
    writes and attributes as asked, and kqueue only ever says that the folder changed. }
  TTyNotifyFilter = (nfFileNameChange, nfDirNameChange, nfAttributeChange, nfSizeChange,
    nfWriteChange, nfSecurityChange);
  TTyNotifyFilters = set of TTyNotifyFilter;

  { What happened to one entry.
      sckChanged   something in the folder Path changed and the platform did not say what --
                   kqueue's only answer, and every backend's when it lost count (a burst too
                   big for its buffer): look at the folder again.
      sckAdded     Path was made (or moved in).
      sckRemoved   Path was deleted (or moved out).
      sckModified  Path's contents, size, time or attributes changed.
      sckRenamed   OldPath is now Path. }
  TTyShellChangeKind = (sckChanged, sckAdded, sckRemoved, sckModified, sckRenamed);

  TTyShellChange = record
    Kind: TTyShellChangeKind;
    Path: string;      { the entry, as a full path; for sckChanged the folder }
    OldPath: string;   { sckRenamed: where it was; '' otherwise }
  end;
  TTyShellChanges = array of TTyShellChange;

  { The changes since the last call, in the order they happened, repeats merged. Never
    empty. }
  TTyShellChangeEvent = procedure(Sender: TObject; const AChanges: TTyShellChanges) of object;

  TTyCustomShellChangeNotifier = class;

  { The worker every backend descends from. Internal: a notifier makes and frees its own. }
  TTyShellWatcher = class(TThread)
  private
    FOwner: TTyCustomShellChangeNotifier;
    FLocal: TTyShellChanges;
    FDeadline: QWord;
    FReady: SyncObjs.TEvent;
    FWatching: Boolean;
  protected
    FRoot: string;           { the folder, no trailing delimiter }
    FSubTree: Boolean;
    FFilters: TTyNotifyFilters;
    FLatency: Integer;
    { A change seen; merged with the same one already gathered. }
    procedure Note(AKind: TTyShellChangeKind; const APath: string; const AOldPath: string = '');
    { Hand what has been gathered to the notifier once Latency has passed (or now, AForce). }
    procedure FlushIfDue(AForce: Boolean = False);
    { How long the backend may wait for the platform: forever with nothing gathered, else
      until the gathered batch is due. -1 is forever. }
    function WaitMs: Integer;
    { The backend says whether the watch is up (True) and lets the constructor return. }
    procedure SignalReady(AWatching: Boolean);
    function Stopping: Boolean;
    { Wake the worker so it can see Terminated. Called on the main thread. }
    procedure Wake; virtual; abstract;
  public
    constructor Create(AOwner: TTyCustomShellChangeNotifier);
    procedure AfterConstruction; override;
    destructor Destroy; override;
    { Terminate, wake and wait. }
    procedure Shutdown;
    property Watching: Boolean read FWatching;
  end;
  TTyShellWatcherClass = class of TTyShellWatcher;

  TTyCustomShellChangeNotifier = class(TTyComponent)
  private
    FRoot: string;
    FWatchSubTree: Boolean;
    FFilters: TTyNotifyFilters;
    FActive: Boolean;
    FLatency: Integer;
    FOnChange: TTyShellChangeEvent;
    FWatcher: TTyShellWatcher;
    FLock: SyncObjs.TCriticalSection;
    FPending: TTyShellChanges;
    FQueued: Boolean;
    FStopping: Boolean;   { a watch is being stopped: nothing it gathered is delivered }
    procedure SetRoot(const AValue: string);
    procedure SetWatchSubTree(AValue: Boolean);
    procedure SetFilters(AValue: TTyNotifyFilters);
    procedure SetActive(AValue: Boolean);
    procedure SetLatency(AValue: Integer);
    function GetWatching: Boolean;
    { Stop the worker, if any, and start one for the current settings, if they call for one. }
    procedure Restart;
    procedure StopWatcher;
    { On the main thread: take the batch and fire OnChange. }
    procedure Deliver;
  protected
    { Called by the worker: append AChanges to the pending batch and queue one delivery. }
    procedure Post(const AChanges: TTyShellChanges);
    { Fire OnChange. Virtual so a descendant (the shell views' own) can act first. }
    procedure DoChange(const AChanges: TTyShellChanges); virtual;
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { True while a worker is watching Root: Active, a Root that is a folder, a backend for
      this platform, and the platform agreed. Read it to tell "no changes" from "not
      watching". Goes False when the folder itself goes away. }
    property Watching: Boolean read GetWatching;
    { Deliver now whatever the worker has gathered and queued, without waiting for the main
      loop: for a program that is not pumping, and for tests. }
    procedure DeliverPending;
    { The folder watched. On Windows the watch holds the folder open, and while it does no
      folder ABOVE it can be renamed or moved -- not by Explorer either (VCL's notifier is the
      same). A path that is not a folder is not watched (Watching is False),
      and is not an error: it may be a drive not yet plugged in. Writing it restarts the
      watch; changes the old watch saw and had not yet delivered are dropped, as they are
      when any other setting changes or the notifier is freed. }
    property Root: string read FRoot write SetRoot;
    { Whether the folders under Root are watched too. Default True, as VCL's. Windows and
      Linux follow the whole tree (Linux adds a watch for every folder, new ones included,
      up to the system's limit); kqueue follows only Root itself. }
    property WatchSubTree: Boolean read FWatchSubTree write SetWatchSubTree default True;
    { What is watched for. Default: names of files and folders -- made, deleted, renamed --
      as VCL's. }
    property NotifyFilters: TTyNotifyFilters read FFilters write SetFilters
      default [nfFileNameChange, nfDirNameChange];
    { Whether it watches. Default True: a notifier is dropped on a form to watch, and VCL's
      has no switch at all -- it watches once it has a Root. Never in the designer. }
    property Active: Boolean read FActive write SetActive default True;
    { How long, in milliseconds, changes are gathered after the first before OnChange gets
      them all at once. Default 100; 0 delivers each batch the platform hands over as is. }
    property Latency: Integer read FLatency write SetLatency default 100;
    { Something changed under Root. On the main thread, with what changed where the platform
      says (see TTyShellChangeKind). }
    property OnChange: TTyShellChangeEvent read FOnChange write FOnChange;
  end;

  { TTyShellChangeNotifier publishes TTyCustomShellChangeNotifier's properties. }
  TTyShellChangeNotifier = class(TTyCustomShellChangeNotifier)
  published
    property Version;
    property Root;
    property WatchSubTree;
    property NotifyFilters;
    property Active;
    property Latency;
    property OnChange;
  end;

{ The worker class of this platform, nil where there is none. }
function TyShellWatcherClass: TTyShellWatcherClass;

implementation

uses
  LazFileUtils
  {$IFDEF MSWINDOWS}, Windows{$ENDIF}
  {$IFDEF LINUX}, BaseUnix, Unix, Linux{$ENDIF}
  {$IF DEFINED(DARWIN) OR DEFINED(BSD)}, BaseUnix, Unix, BSD{$ENDIF};

{$IFDEF MSWINDOWS}
  {$I tyControls.ShellChangeNotifier.Win.inc}
{$ENDIF}
{$IFDEF LINUX}
  {$I tyControls.ShellChangeNotifier.Linux.inc}
{$ENDIF}
{$IF DEFINED(DARWIN) OR DEFINED(BSD)}
  {$I tyControls.ShellChangeNotifier.Bsd.inc}
{$ENDIF}

function TyShellWatcherClass: TTyShellWatcherClass;
begin
  {$IF DEFINED(MSWINDOWS)}
  Result := TTyWinShellWatcher;
  {$ELSEIF DEFINED(LINUX)}
  Result := TTyInotifyShellWatcher;
  {$ELSEIF DEFINED(DARWIN) OR DEFINED(BSD)}
  Result := TTyKqueueShellWatcher;
  {$ELSE}
  Result := nil;
  {$ENDIF}
end;

{ ---------------------------------------------------------------------------
  TTyShellWatcher
  --------------------------------------------------------------------------- }

constructor TTyShellWatcher.Create(AOwner: TTyCustomShellChangeNotifier);
begin
  FOwner := AOwner;
  FRoot := ChompPathDelim(AOwner.FRoot);
  FSubTree := AOwner.FWatchSubTree;
  FFilters := AOwner.FFilters;
  FLatency := AOwner.FLatency;
  FReady := SyncObjs.TEvent.Create(nil, True, False, '');
  FreeOnTerminate := False;
  inherited Create(False);
end;

procedure TTyShellWatcher.AfterConstruction;
begin
  inherited AfterConstruction;   { FPC starts the thread here, not in the constructor }
  { Wait until the backend has its watch up (or failed to): a change made the moment Active
    returns is then seen, not lost to a race with the thread's start. }
  FReady.WaitFor(5000);
end;

destructor TTyShellWatcher.Destroy;
begin
  FReady.Free;
  inherited Destroy;
end;

procedure TTyShellWatcher.SignalReady(AWatching: Boolean);
begin
  FWatching := AWatching;
  FReady.SetEvent;
end;

function TTyShellWatcher.Stopping: Boolean;
begin
  Result := Terminated;
end;

procedure TTyShellWatcher.Shutdown;
begin
  Terminate;
  Wake;
  WaitFor;
end;

procedure TTyShellWatcher.Note(AKind: TTyShellChangeKind; const APath: string;
  const AOldPath: string);
var
  i, n: Integer;
begin
  { The same change twice in one batch is one change: an editor that writes a file three
    times while saving it is one "modified". }
  for i := 0 to High(FLocal) do
    if (FLocal[i].Kind = AKind) and (FLocal[i].Path = APath)
       and (FLocal[i].OldPath = AOldPath) then Exit;
  n := Length(FLocal);
  if n = 0 then FDeadline := GetTickCount64 + QWord(FLatency);   { FLatency >= 0 }
  SetLength(FLocal, n + 1);
  FLocal[n].Kind := AKind;
  FLocal[n].Path := APath;
  FLocal[n].OldPath := AOldPath;
end;

procedure TTyShellWatcher.FlushIfDue(AForce: Boolean);
begin
  if Length(FLocal) = 0 then Exit;
  if not AForce and (GetTickCount64 < FDeadline) then Exit;
  FOwner.Post(FLocal);
  FLocal := nil;
end;

function TTyShellWatcher.WaitMs: Integer;
var
  now: QWord;
begin
  if Length(FLocal) = 0 then Exit(-1);
  now := GetTickCount64;
  if now >= FDeadline then Exit(0);
  Result := Integer(FDeadline - now);
end;

{ ---------------------------------------------------------------------------
  TTyCustomShellChangeNotifier
  --------------------------------------------------------------------------- }

constructor TTyCustomShellChangeNotifier.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLock := SyncObjs.TCriticalSection.Create;
  FWatchSubTree := True;
  FFilters := [nfFileNameChange, nfDirNameChange];
  FActive := True;
  FLatency := 100;
end;

destructor TTyCustomShellChangeNotifier.Destroy;
begin
  StopWatcher;
  { A delivery queued before the stop must not run on a freed notifier. }
  TThread.RemoveQueuedEvents(@Deliver);
  FLock.Free;
  inherited Destroy;
end;

procedure TTyCustomShellChangeNotifier.Loaded;
begin
  inherited Loaded;
  Restart;
end;

function TTyCustomShellChangeNotifier.GetWatching: Boolean;
begin
  Result := (FWatcher <> nil) and FWatcher.Watching;
end;

procedure TTyCustomShellChangeNotifier.StopWatcher;
begin
  if FWatcher = nil then Exit;
  { Nothing the stopping watch gathered is delivered, and above all not from in here. Shutdown
    waits for the thread, and TThread.WaitFor runs the main thread's queued calls while it
    waits (Windows and Unix alike): a delivery queued a moment before would fire OnChange
    from inside Free, or from inside a Root / WatchSubTree / NotifyFilters / Latency write.
    It runs, finds FStopping, and drops its batch. }
  FStopping := True;
  try
    FWatcher.Shutdown;
    FreeAndNil(FWatcher);
  finally
    FStopping := False;
  end;
end;

procedure TTyCustomShellChangeNotifier.Restart;
var
  cls: TTyShellWatcherClass;
begin
  StopWatcher;
  { A form being read sets each property in turn: one start, in Loaded, once all are in. }
  if ComponentState * [csLoading, csDesigning, csDestroying] <> [] then Exit;
  if not FActive or (FRoot = '') or (FFilters = []) then Exit;
  if not DirectoryExistsUTF8(AppendPathDelim(FRoot)) then Exit;
  cls := TyShellWatcherClass;
  if cls = nil then Exit;
  FWatcher := cls.Create(Self);
  if not FWatcher.Watching then StopWatcher;   { the platform said no: nothing to keep }
end;

procedure TTyCustomShellChangeNotifier.SetRoot(const AValue: string);
begin
  if FRoot = AValue then Exit;
  FRoot := AValue;
  Restart;
end;

procedure TTyCustomShellChangeNotifier.SetWatchSubTree(AValue: Boolean);
begin
  if FWatchSubTree = AValue then Exit;
  FWatchSubTree := AValue;
  Restart;
end;

procedure TTyCustomShellChangeNotifier.SetFilters(AValue: TTyNotifyFilters);
begin
  if FFilters = AValue then Exit;
  FFilters := AValue;
  Restart;
end;

procedure TTyCustomShellChangeNotifier.SetActive(AValue: Boolean);
begin
  if FActive = AValue then Exit;
  FActive := AValue;
  Restart;
end;

procedure TTyCustomShellChangeNotifier.SetLatency(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FLatency = AValue then Exit;
  FLatency := AValue;
  Restart;
end;

procedure TTyCustomShellChangeNotifier.Post(const AChanges: TTyShellChanges);
var
  i, n: Integer;
  queue: Boolean;
begin
  FLock.Enter;
  try
    n := Length(FPending);
    SetLength(FPending, n + Length(AChanges));
    for i := 0 to High(AChanges) do
      FPending[n + i] := AChanges[i];
    queue := not FQueued;
    FQueued := True;
  finally
    FLock.Leave;
  end;
  { One delivery in flight at a time: a batch that arrives before the last was delivered
    joins it. }
  if queue then TThread.Queue(nil, @Deliver);
end;

procedure TTyCustomShellChangeNotifier.Deliver;
var
  batch: TTyShellChanges;
begin
  FLock.Enter;
  try
    batch := FPending;
    FPending := nil;
    FQueued := False;
  finally
    FLock.Leave;
  end;
  { A batch that was on its way when the watch stopped is dropped: Active False means quiet,
    and a watch being stopped -- by Free or by a setting -- says nothing more. }
  if (Length(batch) = 0) or not FActive or FStopping then Exit;
  DoChange(batch);
end;

procedure TTyCustomShellChangeNotifier.DeliverPending;
begin
  CheckSynchronize(0);
end;

procedure TTyCustomShellChangeNotifier.DoChange(const AChanges: TTyShellChanges);
begin
  if Assigned(FOnChange) then FOnChange(Self, AChanges);
end;

initialization
  { So a .lfm that streams a TTyShellChangeNotifier resolves the class. }
  Classes.RegisterClass(TTyShellChangeNotifier);

end.
