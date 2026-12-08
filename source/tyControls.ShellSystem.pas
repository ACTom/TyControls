unit tyControls.ShellSystem;
{$mode objfpc}{$H+}
{$IFDEF LCLCocoa}
{$modeswitch objectivec2}
{$ENDIF}

{ The platform's own shell, for the shell controls: the system's pictures of files, folders
  and drives (#446), and on Windows the Explorer context menu of a selection (#447).

  Only the platform calls live here. What a control does with them -- which picture a row
  gets, the cache per kind, when the menu opens -- is tyControls.ShellIcons' and the
  controls' business; everything here answers "not on this platform" (nil, False, an empty
  list) where there is nothing to ask:
    Windows   SHGetFileInfo + the system image lists; IContextMenu
    macOS     NSWorkspace iconForFile / iconForFileType (Cocoa only; compiled, run on a Mac)
    elsewhere nothing: the controls keep the library's pictures. }

interface

uses
  Classes, SysUtils, Types,
  BGRABitmap, BGRABitmapTypes;

type
  { What a picture is asked for: a file of some extension (the file need not exist), a
    folder, or one particular file system object -- a drive, a place, a file whose picture
    is its own. }
  TTyShellIconKind = (sikFileType, sikFolder, sikObject);

{ True where the system has pictures to give (Windows, and macOS under Cocoa). }
function TyShellSystemIconsAvailable: Boolean;

{ The edges, in pixels, of the pictures this platform's shell draws for one object, smallest
  first: the small, large and extra-large system lists on Windows (16, 32, 48 at 100 %; the
  first two grow with the system's DPI), 16 to 128 on macOS. Empty where there are none. }
function TyShellSystemIconSizes: TIntegerDynArray;

{ The system's picture of APath at about ASize pixels, as a new bitmap the caller owns; nil
  when the system has none. For sikFileType APath is a file name whose extension counts
  ('x.txt'); it need not exist and nothing is read from disk. For sikFolder any folder will
  do (the generic one is drawn). For sikObject APath must exist: a drive's or a special
  folder's own picture. }
function TyShellSystemIcon(const APath: string; AKind: TTyShellIconKind;
  ASize: Integer): TBGRABitmap;

{ #447. True where an Explorer context menu can be shown (Windows). }
function TyShellContextMenuAvailable: Boolean;

{ #447. Shows the Explorer context menu of APaths -- all in one folder -- at AScreenPos for
  the window AOwner (a HWND), and carries out the command picked. False when it could not be
  shown (not Windows, no paths, paths in different folders, the shell said no); True when it
  was shown, whether or not a command was picked. The menu offers Rename only when 'rename' is
  one of AOwnVerbs -- the caller says so only when it can rename the item. The submenus the shell fills as they open
  (Send to, Open with) are filled: the menu is shown from a window of its own that passes
  their messages on. APicked gets the verb of the command run
  ('' when none was, or it has no verb). A command whose verb is one of AOwnVerbs ('rename',
  say) is not run: the caller gets its verb in APicked and carries it out itself. }
function TyShellContextMenuPopup(AOwner: THandle; const APaths: array of string;
  const AScreenPos: TPoint; const AOwnVerbs: array of string; out APicked: string): Boolean;

{ #447. The verbs of the Explorer context menu of APaths ('open', 'delete', 'properties',
  ...), in menu order, without showing it -- for a program that wants to know what is there,
  and for tests. Empty where there is no such menu. AOwner as above (0 is allowed);
  ACanRename puts Rename in, as the popup does for a control that can rename. }
function TyShellContextMenuVerbs(AOwner: THandle; const APaths: array of string;
  ACanRename: Boolean = False): TStringArray;

{ #447. The flags the menu is asked for: Rename among them only when ACanRename. }
function TyShellContextMenuFlags(ACanRename: Boolean): Cardinal;

{ #447. Runs the verb AVerb of APaths' context menu without showing it. False when the menu
  has no such verb or the shell refused. }
function TyShellInvokeVerb(AOwner: THandle; const APaths: array of string;
  const AVerb: string): Boolean;

implementation

{$IFDEF MSWINDOWS}
uses
  Windows, ActiveX;

const
  TySHGFI_ICON              = $000000100;
  TySHGFI_SYSICONINDEX      = $000004000;
  TySHGFI_USEFILEATTRIBUTES = $000000010;
  TySHGFI_SMALLICON         = $000000001;
  TySHIL_LARGE      = 0;
  TySHIL_SMALL      = 1;
  TySHIL_EXTRALARGE = 2;
  TyILD_TRANSPARENT = 1;
  TyIID_IImageList: TGUID = '{46EB5926-582E-4017-9FDF-E8998DAA0950}';

type
  TTySHFileInfoW = record
    hIcon: HICON;
    iIcon: Integer;
    dwAttributes: DWORD;
    szDisplayName: array[0..MAX_PATH - 1] of WideChar;
    szTypeName: array[0..79] of WideChar;
  end;

  { commoncontrols.h, as far as GetIcon: only the vtable's start is called. }
  ITyImageList = interface(IUnknown)
    ['{46EB5926-582E-4017-9FDF-E8998DAA0950}']
    function Add(hbmImage, hbmMask: HBITMAP; out pi: Integer): HRESULT; stdcall;
    function ReplaceIcon(i: Integer; hicon: HICON; out pi: Integer): HRESULT; stdcall;
    function SetOverlayImage(iImage, iOverlay: Integer): HRESULT; stdcall;
    function Replace(i: Integer; hbmImage, hbmMask: HBITMAP): HRESULT; stdcall;
    function AddMasked(hbmImage: HBITMAP; crMask: COLORREF; out pi: Integer): HRESULT; stdcall;
    function Draw(pimldp: Pointer): HRESULT; stdcall;
    function Remove(i: Integer): HRESULT; stdcall;
    function GetIcon(i: Integer; flags: UINT; out picon: HICON): HRESULT; stdcall;
  end;

  TTySHGetImageList = function(iImageList: Integer; const riid: TGUID;
    out ppvObj): HRESULT; stdcall;

function TySHGetFileInfoW(pszPath: PWideChar; dwFileAttributes: DWORD;
  var psfi: TTySHFileInfoW; cbFileInfo, uFlags: UINT): DWORD_PTR; stdcall;
  external 'shell32.dll' name 'SHGetFileInfoW';

var
  GComReady: Boolean = False;
  GGetImageList: TTySHGetImageList = nil;
  GGetImageListLooked: Boolean = False;

{ SHGetFileInfo and IContextMenu want COM on the calling thread. Once, on the main thread;
  a second initialisation of an apartment already set up is harmless (S_FALSE). }
procedure EnsureCom;
begin
  if GComReady then Exit;
  GComReady := True;
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
end;

{ SHGetImageList is exported by name only since Vista; looked up, so the library loads
  wherever shell32 lacks it, and the small and large pictures then come from SHGetFileInfo. }
function GetImageListProc: TTySHGetImageList;
var
  shell: HMODULE;
begin
  if not GGetImageListLooked then
  begin
    GGetImageListLooked := True;
    shell := GetModuleHandle('shell32.dll');
    if shell <> 0 then
      Pointer(GGetImageList) := GetProcAddress(shell, 'SHGetImageList');
  end;
  Result := GGetImageList;
end;

{ An icon's pixels with their alpha: the colour bitmap's own alpha when it has one, else the
  mask's (an icon of the old kind). nil for a monochrome icon. }
function IconToBitmap(AIcon: HICON): TBGRABitmap;
var
  ii: TIconInfo;
  bm: Windows.BITMAP;
  bi: BITMAPINFO;
  dc: HDC;
  px, mask: array of DWORD;
  w, h, i, y: Integer;
  anyAlpha: Boolean;
begin
  Result := nil;
  FillChar(ii{%H-}, SizeOf(ii), 0);
  if not GetIconInfo(AIcon, @ii) then Exit;
  try
    if ii.hbmColor = 0 then Exit;
    FillChar(bm{%H-}, SizeOf(bm), 0);
    if GetObject(ii.hbmColor, SizeOf(bm), @bm) = 0 then Exit;
    w := bm.bmWidth;
    h := bm.bmHeight;
    if (w <= 0) or (h <= 0) then Exit;
    FillChar(bi{%H-}, SizeOf(bi), 0);
    bi.bmiHeader.biSize := SizeOf(BITMAPINFOHEADER);
    bi.bmiHeader.biWidth := w;
    bi.bmiHeader.biHeight := -h;   { top-down }
    bi.bmiHeader.biPlanes := 1;
    bi.bmiHeader.biBitCount := 32;
    bi.bmiHeader.biCompression := BI_RGB;
    SetLength(px, w * h);
    dc := GetDC(0);
    try
      if GetDIBits(dc, ii.hbmColor, 0, h, @px[0], bi, DIB_RGB_COLORS) = 0 then Exit;
      anyAlpha := False;
      for i := 0 to High(px) do
        if (px[i] shr 24) <> 0 then
        begin
          anyAlpha := True;
          Break;
        end;
      if not anyAlpha then
      begin
        SetLength(mask, w * h);
        if (ii.hbmMask <> 0)
           and (GetDIBits(dc, ii.hbmMask, 0, h, @mask[0], bi, DIB_RGB_COLORS) <> 0) then
        begin
          for i := 0 to High(px) do
            if (mask[i] and $FFFFFF) <> 0 then px[i] := 0
            else px[i] := px[i] or $FF000000;
        end
        else
          for i := 0 to High(px) do px[i] := px[i] or $FF000000;
      end;
    finally
      ReleaseDC(0, dc);
    end;
    { A 32-bit DIB is B, G, R, A in memory: a TBGRAPixel on Windows. }
    Result := TBGRABitmap.Create(w, h);
    for y := 0 to h - 1 do
      Move(px[y * w], Result.ScanLine[y]^, w * SizeOf(DWORD));
    Result.InvalidateBitmap;
  finally
    if ii.hbmColor <> 0 then DeleteObject(ii.hbmColor);
    if ii.hbmMask <> 0 then DeleteObject(ii.hbmMask);
  end;
end;

{ The system image list index of APath as AKind asks for it, -1 when the shell has none. }
function SystemIndex(const APath: string; AKind: TTyShellIconKind): Integer;
var
  info: TTySHFileInfoW;
  flags, attr: DWORD;
  path: UnicodeString;
begin
  Result := -1;
  EnsureCom;
  FillChar(info{%H-}, SizeOf(info), 0);
  flags := TySHGFI_SYSICONINDEX;
  attr := 0;
  case AKind of
    sikFileType:
      begin
        flags := flags or TySHGFI_USEFILEATTRIBUTES;
        attr := FILE_ATTRIBUTE_NORMAL;
      end;
    sikFolder:
      begin
        flags := flags or TySHGFI_USEFILEATTRIBUTES;
        attr := FILE_ATTRIBUTE_DIRECTORY;
      end;
  end;
  path := UTF8Decode(APath);
  if path = '' then path := 'x';
  if TySHGetFileInfoW(PWideChar(path), attr, info, SizeOf(info), flags) <> 0 then
    Result := info.iIcon;
end;

function TyShellSystemIconsAvailable: Boolean;
begin
  Result := True;
end;

function TyShellSystemIconSizes: TIntegerDynArray;
begin
  Result := nil;
  SetLength(Result, 3);
  Result[0] := GetSystemMetrics(SM_CXSMICON);
  Result[1] := GetSystemMetrics(SM_CXICON);
  Result[2] := 48;
  if Result[2] <= Result[1] then SetLength(Result, 2);
end;

function TyShellSystemIcon(const APath: string; AKind: TTyShellIconKind;
  ASize: Integer): TBGRABitmap;
var
  idx, list: Integer;
  get: TTySHGetImageList;
  images: ITyImageList;
  icon: HICON;
  sizes: TIntegerDynArray;
  info: TTySHFileInfoW;
  path: UnicodeString;
  flags, attr: DWORD;
begin
  Result := nil;
  idx := SystemIndex(APath, AKind);
  if idx < 0 then Exit;
  sizes := TyShellSystemIconSizes;
  { The list whose pictures are nearest the size asked for, rounding up. }
  if ASize <= sizes[0] then list := TySHIL_SMALL
  else if (ASize <= sizes[1]) or (Length(sizes) < 3) then list := TySHIL_LARGE
  else list := TySHIL_EXTRALARGE;
  icon := 0;
  get := GetImageListProc;
  if Assigned(get) and Succeeded(get(list, TyIID_IImageList, images)) and (images <> nil) then
    if not Succeeded(images.GetIcon(idx, TyILD_TRANSPARENT, icon)) then icon := 0;
  if icon = 0 then
  begin
    { No image lists to ask: the small or the large icon itself. }
    FillChar(info{%H-}, SizeOf(info), 0);
    flags := TySHGFI_ICON;
    if list = TySHIL_SMALL then flags := flags or TySHGFI_SMALLICON;
    attr := 0;
    if AKind <> sikObject then
    begin
      flags := flags or TySHGFI_USEFILEATTRIBUTES;
      if AKind = sikFolder then attr := FILE_ATTRIBUTE_DIRECTORY else attr := FILE_ATTRIBUTE_NORMAL;
    end;
    path := UTF8Decode(APath);
    if TySHGetFileInfoW(PWideChar(path), attr, info, SizeOf(info), flags) <> 0 then
      icon := info.hIcon;
  end;
  if icon = 0 then Exit;
  try
    Result := IconToBitmap(icon);
  finally
    DestroyIcon(icon);
  end;
end;

{ ---------------------------------------------------------------------------
  #447: the Explorer context menu
  --------------------------------------------------------------------------- }

const
  TyCMF_NORMAL   = $00000000;
  TyCMF_EXPLORE  = $00000004;
  TyCMF_CANRENAME = $00000010;   { the menu offers Rename: the control carries it out }
  TyCmdFirst     = 1;
  TyCmdLast      = $7FFF;
  TyGCS_VERBW    = $00000004;
  TySFGAO_FILESYSTEM = $40000000;

type
  { The shell's own records, as shobjidl.h has them, so the unit does not hang on how a
    given FPC's ShlObj spells them. }
  TTyCMInvokeCommandInfo = record
    cbSize: DWORD;
    fMask: DWORD;
    hwnd: HWND;
    lpVerb: PAnsiChar;
    lpParameters: PAnsiChar;
    lpDirectory: PAnsiChar;
    nShow: Integer;
    dwHotKey: DWORD;
    hIcon: THandle;
  end;

  ITyContextMenu = interface(IUnknown)
    ['{000214E4-0000-0000-C000-000000000046}']
    function QueryContextMenu(hMenu: HMENU; indexMenu, idCmdFirst, idCmdLast,
      uFlags: UINT): HRESULT; stdcall;
    function InvokeCommand(var lpici: TTyCMInvokeCommandInfo): HRESULT; stdcall;
    function GetCommandString(idCmd: UINT_PTR; uType: UINT; pwReserved: PUINT;
      pszName: PAnsiChar; cchMax: UINT): HRESULT; stdcall;
  end;

  ITyShellFolder = interface(IUnknown)
    ['{000214E6-0000-0000-C000-000000000046}']
    function ParseDisplayName(hwndOwner: HWND; pbcReserved: Pointer; lpszDisplayName: PWideChar;
      out pchEaten: ULONG; out ppidl: Pointer; var dwAttributes: ULONG): HRESULT; stdcall;
    function EnumObjects(hwndOwner: HWND; grfFlags: DWORD; out EnumIDList: IUnknown): HRESULT; stdcall;
    function BindToObject(pidl: Pointer; pbcReserved: Pointer; const riid: TGUID; out ppvOut): HRESULT; stdcall;
    function BindToStorage(pidl: Pointer; pbcReserved: Pointer; const riid: TGUID; out ppvObj): HRESULT; stdcall;
    function CompareIDs(lParam: LPARAM; pidl1, pidl2: Pointer): HRESULT; stdcall;
    function CreateViewObject(hwndOwner: HWND; const riid: TGUID; out ppvOut): HRESULT; stdcall;
    function GetAttributesOf(cidl: UINT; var apidl: Pointer; var rgfInOut: UINT): HRESULT; stdcall;
    function GetUIObjectOf(hwndOwner: HWND; cidl: UINT; apidl: Pointer; const riid: TGUID;
      prgfInOut: Pointer; out ppvOut): HRESULT; stdcall;
  end;

  TTySHParseDisplayName = function(pszName: PWideChar; pbc: Pointer; out ppidl: Pointer;
    sfgaoIn: ULONG; psfgaoOut: PULONG): HRESULT; stdcall;
  TTySHBindToParent = function(pidl: Pointer; const riid: TGUID; out ppv;
    out ppidlLast: Pointer): HRESULT; stdcall;

procedure TyILFree(pidl: Pointer); stdcall; external 'shell32.dll' name 'ILFree';

{ The context menu of APaths, from their common folder, and the item ids it holds on to
  (freed by the caller with TyILFree, after the menu is done with). nil when there is none. }
function ContextMenuOf(AOwner: THandle; const APaths: array of string;
  var APidls: array of Pointer; out ACount: Integer): ITyContextMenu;
var
  shell: HMODULE;
  parse: TTySHParseDisplayName;
  bindParent: TTySHBindToParent;
  folder, first: ITyShellFolder;
  last: array of Pointer;
  pidl, leaf: Pointer;
  i: Integer;
  dir0: string;
begin
  Result := nil;
  ACount := 0;
  if Length(APaths) = 0 then Exit;
  if Length(APidls) < Length(APaths) then Exit;
  dir0 := ExtractFileDir(ExcludeTrailingPathDelimiter(APaths[0]));
  for i := 1 to High(APaths) do
    if not SameFileName(ExtractFileDir(ExcludeTrailingPathDelimiter(APaths[i])), dir0) then Exit;
  EnsureCom;
  shell := GetModuleHandle('shell32.dll');
  if shell = 0 then Exit;
  Pointer(parse) := GetProcAddress(shell, 'SHParseDisplayName');
  Pointer(bindParent) := GetProcAddress(shell, 'SHBindToParent');
  if not (Assigned(parse) and Assigned(bindParent)) then Exit;
  SetLength(last, Length(APaths));
  first := nil;
  for i := 0 to High(APaths) do
  begin
    pidl := nil;
    if not Succeeded(parse(PWideChar(UTF8Decode(APaths[i])), nil, pidl, 0, nil)) or (pidl = nil) then
      Break;
    APidls[ACount] := pidl;
    Inc(ACount);
    leaf := nil;
    folder := nil;
    if not Succeeded(bindParent(pidl, ITyShellFolder, folder, leaf)) then Break;
    last[i] := leaf;   { points into pidl: lives as long as it }
    if first = nil then first := folder;
  end;
  if (ACount <> Length(APaths)) or (first = nil) then Exit;
  if not Succeeded(first.GetUIObjectOf(AOwner, ACount, @last[0], ITyContextMenu, nil, Result)) then
    Result := nil;
end;

procedure FreePidls(const APidls: array of Pointer; ACount: Integer);
var
  i: Integer;
begin
  for i := 0 to ACount - 1 do
    if APidls[i] <> nil then TyILFree(APidls[i]);
end;

function VerbOf(const AMenu: ITyContextMenu; ACmd: UINT): string;
var
  buf: array[0..259] of WideChar;
begin
  Result := '';
  FillChar(buf{%H-}, SizeOf(buf), 0);
  if Succeeded(AMenu.GetCommandString(ACmd, TyGCS_VERBW, nil, PAnsiChar(@buf[0]), Length(buf))) then
    Result := UTF8Encode(UnicodeString(PWideChar(@buf[0])));
end;

function TyShellContextMenuAvailable: Boolean;
begin
  Result := True;
end;

function TyShellContextMenuFlags(ACanRename: Boolean): Cardinal;
begin
  Result := TyCMF_NORMAL;
  if ACanRename then Result := Result or TyCMF_CANRENAME;
end;

function TyShellContextMenuVerbs(AOwner: THandle; const APaths: array of string;
  ACanRename: Boolean): TStringArray;
var
  menu: ITyContextMenu;
  pidls: array of Pointer;
  count, i, n, id: Integer;
  h: HMENU;
  v: string;
begin
  Result := nil;
  SetLength(pidls, Length(APaths));
  menu := ContextMenuOf(AOwner, APaths, pidls, count);
  try
    if menu = nil then Exit;
    h := CreatePopupMenu;
    try
      if not Succeeded(menu.QueryContextMenu(h, 0, TyCmdFirst, TyCmdLast,
           TyShellContextMenuFlags(ACanRename))) then Exit;
      n := 0;
      for i := 0 to GetMenuItemCount(h) - 1 do
      begin
        id := Integer(GetMenuItemID(h, i));
        if (id < TyCmdFirst) or (id > TyCmdLast) then Continue;   { a separator or a submenu }
        v := VerbOf(menu, UINT(id - TyCmdFirst));
        if v = '' then Continue;
        SetLength(Result, n + 1);
        Result[n] := v;
        Inc(n);
      end;
    finally
      DestroyMenu(h);
    end;
  finally
    menu := nil;
    FreePidls(pidls, count);
  end;
end;

function InvokeCmd(const AMenu: ITyContextMenu; AOwner: THandle; ACmd: UINT): Boolean;
var
  ici: TTyCMInvokeCommandInfo;
begin
  FillChar(ici{%H-}, SizeOf(ici), 0);
  ici.cbSize := SizeOf(ici);
  ici.hwnd := AOwner;
  ici.lpVerb := PAnsiChar(PtrUInt(ACmd));   { MAKEINTRESOURCE: an offset, not a string }
  ici.nShow := SW_SHOWNORMAL;
  Result := Succeeded(AMenu.InvokeCommand(ici));
end;

function TyShellInvokeVerb(AOwner: THandle; const APaths: array of string;
  const AVerb: string): Boolean;
var
  menu: ITyContextMenu;
  pidls: array of Pointer;
  count, i, id: Integer;
  h: HMENU;
begin
  Result := False;
  SetLength(pidls, Length(APaths));
  menu := ContextMenuOf(AOwner, APaths, pidls, count);
  try
    if menu = nil then Exit;
    h := CreatePopupMenu;
    try
      if not Succeeded(menu.QueryContextMenu(h, 0, TyCmdFirst, TyCmdLast,
           TyShellContextMenuFlags(SameText(AVerb, 'rename')))) then Exit;
      for i := 0 to GetMenuItemCount(h) - 1 do
      begin
        id := Integer(GetMenuItemID(h, i));
        if (id < TyCmdFirst) or (id > TyCmdLast) then Continue;
        if SameText(VerbOf(menu, UINT(id - TyCmdFirst)), AVerb) then
          Exit(InvokeCmd(menu, AOwner, UINT(id - TyCmdFirst)));
      end;
    finally
      DestroyMenu(h);
    end;
  finally
    menu := nil;
    FreePidls(pidls, count);
  end;
end;

{ While the menu is up, its owner window gets the messages that fill the submenus the shell
  builds as they open (Send to, Open with) and draw their owner-drawn items. A control's own
  window would swallow them; this small window, made for the one popup, hands them to the
  menu's IContextMenu2 / IContextMenu3 and lets everything else go by. }
type
  ITyContextMenu2 = interface(ITyContextMenu)
    ['{000214F4-0000-0000-C000-000000000046}']
    function HandleMenuMsg(uMsg: UINT; wParam: WPARAM; lParam: LPARAM): HRESULT; stdcall;
  end;
  ITyContextMenu3 = interface(ITyContextMenu2)
    ['{BCFCE0A0-EC17-11D0-8D10-00A0C90F2719}']
    function HandleMenuMsg2(uMsg: UINT; wParam: WPARAM; lParam: LPARAM;
      plResult: Pointer): HRESULT; stdcall;
  end;

const
  TyMenuHostClass: UnicodeString = 'TyShellContextMenuHost';

var
  GHostMenu2: ITyContextMenu2 = nil;
  GHostMenu3: ITyContextMenu3 = nil;
  GHostClassRegistered: Boolean = False;

function MenuHostProc(hwnd: HWND; uMsg: UINT; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall;
var
  r: LRESULT;
begin
  case uMsg of
    WM_INITMENUPOPUP, WM_DRAWITEM, WM_MEASUREITEM, WM_MENUCHAR:
      begin
        r := 0;
        if (GHostMenu3 <> nil) and Succeeded(GHostMenu3.HandleMenuMsg2(uMsg, wParam, lParam, @r)) then
          Exit(r);
        if (GHostMenu2 <> nil) and Succeeded(GHostMenu2.HandleMenuMsg(uMsg, wParam, lParam)) then
          Exit(0);
      end;
  end;
  Result := DefWindowProcW(hwnd, uMsg, wParam, lParam);
end;

{ The host window for one popup, owned by AOwner; 0 when it cannot be made (the menu is then
  shown on AOwner, and only its shell-filled submenus suffer). }
function CreateMenuHost(AOwner: THandle): HWND;
var
  wc: TWndClassExW;
begin
  if not GHostClassRegistered then
  begin
    FillChar(wc{%H-}, SizeOf(wc), 0);
    wc.cbSize := SizeOf(wc);
    wc.lpfnWndProc := @MenuHostProc;
    wc.hInstance := HInstance;
    wc.lpszClassName := PWideChar(TyMenuHostClass);
    GHostClassRegistered := RegisterClassExW(wc) <> 0;
  end;
  Result := 0;
  if GHostClassRegistered then
    Result := CreateWindowExW(0, PWideChar(TyMenuHostClass), nil, WS_POPUP, 0, 0, 0, 0,
      AOwner, 0, HInstance, nil);
end;

function TyShellContextMenuPopup(AOwner: THandle; const APaths: array of string;
  const AScreenPos: TPoint; const AOwnVerbs: array of string; out APicked: string): Boolean;
var
  menu: ITyContextMenu;
  pidls: array of Pointer;
  count, i: Integer;
  h: HMENU;
  cmd: LongInt;
  host, owner: HWND;
  canRename: Boolean;
begin
  Result := False;
  APicked := '';
  SetLength(pidls, Length(APaths));
  menu := ContextMenuOf(AOwner, APaths, pidls, count);
  try
    if menu = nil then Exit;
    canRename := False;
    for i := 0 to High(AOwnVerbs) do
      if SameText(AOwnVerbs[i], 'rename') then canRename := True;
    h := CreatePopupMenu;
    try
      if not Succeeded(menu.QueryContextMenu(h, 0, TyCmdFirst, TyCmdLast,
           TyShellContextMenuFlags(canRename) or TyCMF_EXPLORE)) then Exit;
      Result := True;
      host := CreateMenuHost(AOwner);
      owner := AOwner;
      if host <> 0 then owner := host;
      GHostMenu2 := nil;
      GHostMenu3 := nil;
      if Supports(menu, ITyContextMenu3, GHostMenu3) then GHostMenu2 := GHostMenu3
      else Supports(menu, ITyContextMenu2, GHostMenu2);
      try
        { TPM_RETURNCMD: the choice comes back here, and is carried out below. The owner is made
          the foreground window first, or the menu would not close when clicked away from. }
        SetForegroundWindow(owner);
        cmd := LongInt(TrackPopupMenuEx(h, TPM_RETURNCMD or TPM_RIGHTBUTTON,
          AScreenPos.X, AScreenPos.Y, owner, nil));
      finally
        GHostMenu2 := nil;
        GHostMenu3 := nil;
        if host <> 0 then DestroyWindow(host);
      end;
      if cmd >= TyCmdFirst then
      begin
        APicked := VerbOf(menu, UINT(cmd - TyCmdFirst));
        for i := 0 to High(AOwnVerbs) do
          if (APicked <> '') and SameText(APicked, AOwnVerbs[i]) then Exit;
        InvokeCmd(menu, AOwner, UINT(cmd - TyCmdFirst));
      end;
    finally
      DestroyMenu(h);
    end;
  finally
    menu := nil;
    FreePidls(pidls, count);
  end;
end;
{$ENDIF}

{$IFDEF LCLCocoa}
uses
  Math, CocoaAll, MacOSAll;

type
  { NSBitmapImageRep's plain initialiser under a name FPC resolves: the one CocoaAll
    declares is too long for the compiler to find (LCL-Cocoa declares a category for the same
    reason, cocoa_extra.pas). }
  TyNSBitmapImageRepInit = objccategory external (NSBitmapImageRep)
    function tyInitWithPlanes(planes: PPByte; width: NSInteger; height: NSInteger;
      bps: NSInteger; spp: NSInteger; alpha: ObjCBOOL; isPlanar_: ObjCBOOL;
      colorSpaceName_: NSString; rBytes: NSInteger; pBits: NSInteger): id;
      message 'initWithBitmapDataPlanes:pixelsWide:pixelsHigh:bitsPerSample:samplesPerPixel:hasAlpha:isPlanar:colorSpaceName:bytesPerRow:bitsPerPixel:';
  end;

function TyShellSystemIconsAvailable: Boolean;
begin
  Result := True;
end;

function TyShellSystemIconSizes: TIntegerDynArray;
begin
  Result := nil;
  SetLength(Result, 4);
  Result[0] := 16;
  Result[1] := 32;
  Result[2] := 64;
  Result[3] := 128;
end;

{ NSImage is drawn at any size: render it into an RGBA bitmap of ASize and copy that over,
  taking the premultiplied alpha out. }
function TyShellSystemIcon(const APath: string; AKind: TTyShellIconKind;
  ASize: Integer): TBGRABitmap;
var
  ws: NSWorkspace;
  img: NSImage;
  rep: NSBitmapImageRep;
  ctx: NSGraphicsContext;
  data: PByte;
  p: PByte;
  q: PBGRAPixel;
  x, y, stride: Integer;
  a: Byte;
  ext: string;
  pool: NSAutoreleasePool;
begin
  Result := nil;
  if ASize <= 0 then Exit;
  pool := NSAutoreleasePool.alloc.init;
  try
    ws := NSWorkspace.sharedWorkspace;
    case AKind of
      sikFileType:
        begin
          ext := ExtractFileExt(APath);
          if (ext <> '') and (ext[1] = '.') then Delete(ext, 1, 1);
          img := ws.iconForFileType(NSString.stringWithUTF8String(PChar(ext)));
        end;
      sikFolder:
        img := ws.iconForFile(NSString.stringWithUTF8String(PChar('/System')));
    else
      img := ws.iconForFile(NSString.stringWithUTF8String(PChar(APath)));
    end;
    if img = nil then Exit;
    rep := NSBitmapImageRep(NSBitmapImageRep(NSBitmapImageRep.alloc).tyInitWithPlanes(
      nil, ASize, ASize, 8, 4, True, False, NSDeviceRGBColorSpace, ASize * 4, 32));
    if rep = nil then Exit;
    try
      NSGraphicsContext.classSaveGraphicsState;
      try
        ctx := NSGraphicsContext.graphicsContextWithBitmapImageRep(rep);
        NSGraphicsContext.setCurrentContext(ctx);
        img.drawInRect_fromRect_operation_fraction(NSMakeRect(0, 0, ASize, ASize),
          NSMakeRect(0, 0, 0, 0), NSCompositeSourceOver, 1.0);
        ctx.flushGraphics;
      finally
        NSGraphicsContext.classRestoreGraphicsState;
      end;
      data := PByte(rep.bitmapData);
      if data = nil then Exit;
      stride := rep.bytesPerRow;
      Result := TBGRABitmap.Create(ASize, ASize);
      for y := 0 to ASize - 1 do
      begin
        p := data + y * stride;
        q := Result.ScanLine[y];
        for x := 0 to ASize - 1 do
        begin
          a := p[3];
          if a = 0 then
            q^ := BGRAPixelTransparent
          else
            q^ := BGRA(Min(255, p[0] * 255 div a), Min(255, p[1] * 255 div a),
              Min(255, p[2] * 255 div a), a);
          Inc(p, 4);
          Inc(q);
        end;
      end;
      Result.InvalidateBitmap;
    finally
      rep.release;
    end;
  finally
    pool.release;
  end;
end;
{$ENDIF}

{$IF NOT DEFINED(MSWINDOWS) AND NOT DEFINED(LCLCocoa)}
function TyShellSystemIconsAvailable: Boolean;
begin
  Result := False;
end;

function TyShellSystemIconSizes: TIntegerDynArray;
begin
  Result := nil;
end;

function TyShellSystemIcon(const APath: string; AKind: TTyShellIconKind;
  ASize: Integer): TBGRABitmap;
begin
  Result := nil;
end;
{$ENDIF}

{$IFNDEF MSWINDOWS}
function TyShellContextMenuAvailable: Boolean;
begin
  Result := False;
end;

function TyShellContextMenuPopup(AOwner: THandle; const APaths: array of string;
  const AScreenPos: TPoint; const AOwnVerbs: array of string; out APicked: string): Boolean;
begin
  APicked := '';
  Result := False;
end;

function TyShellContextMenuFlags(ACanRename: Boolean): Cardinal;
begin
  Result := 0;
end;

function TyShellContextMenuVerbs(AOwner: THandle; const APaths: array of string;
  ACanRename: Boolean): TStringArray;
begin
  Result := nil;
end;

function TyShellInvokeVerb(AOwner: THandle; const APaths: array of string;
  const AVerb: string): Boolean;
begin
  Result := False;
end;
{$ENDIF}

end.
