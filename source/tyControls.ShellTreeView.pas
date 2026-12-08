unit tyControls.ShellTreeView;
{$mode objfpc}{$H+}
{ TTyShellTreeView -- a file-system-backed tree view (a TTyCustomTreeView descendant).

  Design: docs/superpowers/specs/2026-07-11-phase7-shell-filedialogs-design.md
  Plan  : docs/superpowers/plans/2026-07-11-phase7-shelltreeview.md

  This is a LAZY directory tree. By default its roots are the portable "places"
  from tyControls.FileSystem.TyFsRoots (drives on Windows; '/', home, mounted
  volumes on Unix), and Root scopes it to a single directory instead. A node's
  children are enumerated on expand via TyFsReadDirectory(path, '*', ObjectTypes);
  ObjectTypes decides whether files appear as leaves alongside the folders.

  The shell behaviour lives in OVERRIDES of the base's virtuals (DoGetText,
  DoInitNode, DoExpanding, DoGetImageIndex, DoTreeChange), never in the published
  event slots: a node stores a single Integer index into an FNodes table,
  DoGetText renders the leaf name (or a root's curated Display), DoInitNode stamps
  the has-children arrow via the cheap TyFsHasEntry probe, DoExpanding populates
  children, DoGetImageIndex picks a drive/folder/file glyph, and DoTreeChange
  caches the focused path + fires OnPathChange (the seam a file dialog uses to
  drive its file list off the tree selection). Each calls inherited, so an
  application handler still runs.

  It reuses the tree theme tokens (GetStyleTypeKey = 'TyTreeView', inherited);
  zero new theme tokens. }

interface

uses
  Classes, SysUtils, Math, TypInfo, Graphics, Controls, ImgList, ExtCtrls, LCLType, LCLIntf,
  LazFileUtils,
  BGRABitmap, BGRABitmapTypes,
  tyControls.TreeView, tyControls.ImageCollection, tyControls.FileSystem,
  tyControls.ShellListView, tyControls.ShellIcons, tyControls.ShellChangeNotifier;

const
  { The pixel edge of the tree's icon list. The 128px BGRA masters are rendered
    down into this; 16px matches the default Indent slot and the 22px row height. }
  TyShellTreeIconSize = 16;
  { The glyph indices in FImages, in the order BuildGlyphs adds them. }
  TyShellTreeFolderGlyph = 0;
  TyShellTreeDriveGlyph  = 1;
  TyShellTreeFileGlyph   = 2;

  { The mask a directory tree enumerates with. It filters FILES only (folders are
    always kept), and a tree that shows files shows all of them -- filtering the
    leaves is what OnAddItem is for. }
  TyShellTreeMask = '*';

  { UseBuiltinIcons' published default. True, matching LCL (shellctrls.pas:135). }
  TyShellTreeUseBuiltinIcons = True;

  { The ETyShellInvalidPath messages. DEVELOPER diagnostics (you assigned a path
    this tree cannot show), so they stay English rather than becoming
    resourcestrings: only tyControls.StrConsts is wired into the runtime's
    per-unit TranslateUnitResourceStrings call, and the i18n spec already keeps
    technical errors (the CSS-syntax family) English-only. }
  TyShellInvalidPathMsg = 'TTyShellTreeView.Directory: cannot select "%s" -- %s';
  TyShellInvalidRootMsg = 'TTyShellTreeView.Root: "%s" is not an existing directory';

type
  { Why a path assignment did not land on its target.

    This exists because the failure used to be UNOBSERVABLE: SelectPath returned
    nothing and Directory read back the OLD path, so "the path is wrong" and "the
    path is right and this tree simply has nothing to show" produced byte-identical
    results. LCL raises a typed EInvalidPath instead (shellctrls.pas:428 declares
    it; SetRoot:625 and SetPath:1549/1561/1580/1604 raise it) -- catchable, but it
    carries only a message, so an app that wants to BRANCH on the reason has to
    parse English. The enum is the branchable half; ETyShellInvalidPath below is
    the catchable half. }
  TTyShellPathError = (
    speNone,          { the target node was reached and focused }
    speEmptyPath,     { '' or whitespace -- nothing was asked for, nothing happened }
    speNoSuchPath,    { no such directory on this machine (the typo case) }
    speNoRoot,        { it exists, but no seeded root is a prefix of it -- e.g.
                        SelectPath before PopulateRoots, a drive TyFsRoots does not
                        enumerate, or a path outside a scoped Root }
    speUnreachable);  { a root matched but a segment was not enumerable
                        (permissions, or hidden while ShowHidden is False);
                        focus was left on the DEEPEST reachable ancestor }

  { Raised by the published Directory / Path / Root setters -- and only by them. A
    property write has no return channel, so silence there is unrecoverable;
    SelectPath, which does have one, reports through Boolean + LastPathError and
    never raises. }
  ETyShellInvalidPath = class(Exception);

  { When a node's children are re-read from disk.

    LCL's TExpandCollapseMode (shellctrls.pas:48-52) has a third value,
    ecmCollapseAndClear (drop the children on COLLAPSE). It is deliberately absent
    here rather than present and inert: TTyTreeView has no protected collapse seam
    -- SetExpanded is a non-virtual private setter and the only collapse hooks are
    the published OnCollapsing / OnCollapsed slots, which belong to the
    application. Offering an enum value that silently did nothing would be the
    exact defect this control has just finished removing. See docs. }
  TTyExpandCollapseMode = (
    ecmRefreshedExpanding,  { re-read the children on every expand (LCL's default) }
    ecmKeepChildren);       { keep an already-built child list; only a never-yet-
                              expanded node reads from disk }

  { One row of the node-data table: a node's Integer node-data is an index into it.
    IsDir is carried rather than re-probed because it decides the glyph, the
    has-children arrow and GetPathFromNode's trailing delimiter -- all of which run
    per paint, where a DirectoryExists() call per node would be a disk hit. }
  TTyShellNodeInfo = record
    Path:  string;
    IsDir: Boolean;
    { #446: the system's picture of the node in Images, -1 when there is none (or
      UseSystemIcons is off). }
    SysIcon: Integer;
  end;

  { #445. A rename in place is about to happen: APath is the folder (or file) as it is on
    disk, ANewName the leaf name the user typed. Change ANewName to rename it to something
    else; set AAllow False to leave it as it is (the node keeps its name). }
  TTyShellRenameEvent = procedure(Sender: TObject; const APath: string;
    var ANewName: string; var AAllow: Boolean) of object;

  { ===================================================================
    TTyShellTreeView
    =================================================================== }
  { The concrete descendant of the TTyShellTreeLink seam declared in
    tyControls.ShellListView -- see that declaration for why the abstract class
    lives over there rather than here. }
  TTyCustomShellTreeView = class(TTyShellTreeLink)
  private
    FNodes:        array of TTyShellNodeInfo;   { node-data index -> path + kind }
    FRoots:        TTyFsRootArray;    { the places seeded by PopulateRoots (for their Display) }
    FRoot:         string;            { '' = the machine places; else the one scoped directory }
    FShowPlaces:   Boolean;           { #245: the user's common folders above the roots }
    FStreamedDirectory: string;       { #152: a form file's Directory, selected in Loaded }
    FObjectTypes:  TTyFsObjectTypes;  { what an enumeration keeps; default [fotFolders] }
    FShowHidden:   Boolean;           { a view of the fotHidden bit in FObjectTypes }
    FFileSortType: TTyFsFileSortType;
    FExpandMode:   TTyExpandCollapseMode;
    FUseBuiltinIcons: Boolean;
    FIcons:        TTyImageCollection;{ owned; the 128px BGRA masters }
    { owned; the masters, down-rendered into something TTyTreeView.Images accepts.
      This used to be a hand-filled TImageList at a hardcoded 16px -- the shape that showed the
      library needed a general bridge in the first place. It is now just a
      TTyVirtualImageList -- which IS a TCustomImageList since the reparent, so it is both the
      name source and the image list the tree draws from, in one object. It bakes its own
      rasters (a tree pulls the base width, so MultiResolution is off) and keeps a slot per
      name, so the TyShellTree*Glyph constants below stay valid. }
    FImages:       TTyVirtualImageList;
    FSelectedPath: string;            { the focused directory, cached from DoTreeChange }
    FOnPathChange: TNotifyEvent;
    FOnAddItem:    TTyFsAddItemEvent;
    FOnSortCompare: TTyFsCompareEvent;
    FLastPathError: TTyShellPathError;
    FShellListView: TTyCustomShellListView;
    { >0 while this control is pushing a change INTO its companion list. The list
      pushes back on load, so without it the pair would recurse forever -- LCL
      guards the same cascade with FLockUpdate (shellctrls.pas:2003-2011). }
    FLinkLock:      Integer;
    { >0 while a tree walk (SelectPath / UpdateView / Refresh) is holding node
      pointers. Any refresh requested during that window is queued in
      FPendingRefresh and applied when the outermost walk unwinds -- refreshing in
      the middle would free the very nodes the walk is standing on. }
    FBusy:           Integer;
    FPendingRefresh: Boolean;
    FDraining:       Boolean;
    { #445: rename in place. The tree's own OnEditing / OnNewText slots carry the shell's
      handlers; the application's handlers live here, under the same published names. }
    FOnRenaming:     TTyShellRenameEvent;
    FAppEditing:     TTyTreeEditingEvent;
    FAppNewText:     TTyTreeNewTextEvent;
    FInDblClick:     Boolean;          { a double-click opens a folder, it does not rename it }
    FArmOnUp:        Boolean;          { the press was a plain one on the focused node's name }
    FSlowClickNode:  PTyTreeNode;      { the node a slow second click will rename }
    FSlowClickTimer: TTimer;           { made the first time a slow click is armed }
    { #446: the system's pictures, beside the library's in FIcons / FImages. }
    FUseSystemIcons: Boolean;
    FSysPictures:    TTyShellSystemPictures;   { owned; made the first time it is needed }
    { #448: AutoRefresh's watcher, owned; nil while AutoRefresh is off. }
    FAutoRefresh:    Boolean;
    FNotifier:       TTyShellChangeNotifier;
    FAutoContextMenus: Boolean;                { #447 }

    { #446: the system picture of a node of APath; -1 while UseSystemIcons is off or the
      system has none. A top-level node is a drive, a place or the scoped Root: its own. }
    function  SystemIconOf(const APath: string; AIsDir, ATopLevel: Boolean): Integer;
    procedure SetUseSystemIcons(AValue: Boolean);
    { #448: the folder the watcher is on: the selected one (a selected file's folder), else a
      scoped Root; '' for none. }
    function  WatchedFolder: string;
    { Point the watcher at WatchedFolder, or drop it. Cheap when nothing moved. }
    procedure SyncWatch;
    procedure SetAutoRefresh(AValue: Boolean);
    procedure NotifierChange(Sender: TObject; const AChanges: TTyShellChanges);

    { #445: the shell's halves of the tree's editing events. }
    procedure ShellEditing(Sender: TTyCustomTreeView; Node: PTyTreeNode; Column: Integer;
      var Allowed: Boolean);
    procedure ShellNewText(Sender: TTyCustomTreeView; Node: PTyTreeNode; Column: Integer;
      const NewText: string);
    { Every materialised node at or under AOld -- and the selected path -- now names the
      same place under ANew. The nodes stay (expanded, focused); only their paths move. }
    procedure RemapPaths(const AOld, ANew: string);
    procedure ArmSlowClick(ANode: PTyTreeNode);
    procedure DisarmSlowClick;

    { Build the fixed-palette folder + drive + file glyphs and assign them to Images. }
    procedure BuildGlyphs;
    { node data = one Integer index into FNodes. }
    function  AddPathNode(AParent: PTyTreeNode; const AFullPath: string;
      AIsDir: Boolean): PTyTreeNode;
    { The one directory read: enumerate + OnAddItem veto + FileSortType ordering. }
    function  ReadEntries(const APath: string): TTyFsEntryArray;
    { Lazy child fill: enumerate NodePath(Node)'s entries. }
    procedure PopulateChildren(Node: PTyTreeNode);
    { Drop ANode's cached children and re-stamp its has-children arrow from the
      cheap probe. SetChildCount(_, 0) also clears nsHasChildren, and SetExpanded
      bails on a node that does not carry it -- so without the re-stamp a later
      expand silently does nothing at all. }
    procedure ResetBranch(ANode: PTyTreeNode);
    { FNodes is append-only, so without this every refresh would leak the whole
      previous child set into it. Re-seeds the table from the nodes that SURVIVED
      and re-stamps their node data. }
    procedure CompactNodes;
    { The materialised node whose path is APath, or nil. Unlike SelectPath this
      expands nothing and touches no disk: it only looks at what is already there. }
    function  FindNode(const APath: string): PTyTreeNode;
    function  NodeIsDir(Node: PTyTreeNode): Boolean;
    { Resolve a possibly root-relative path to an absolute one (see SetPath). }
    function  ResolveRelative(const AValue: string): string;
    function  GetPath: string;
    procedure SetPath(const AValue: string);
    procedure SetRoot(const AValue: string);
    procedure SetShowPlaces(AValue: Boolean);
    procedure SetObjectTypes(AValue: TTyFsObjectTypes);
    procedure SetShowHidden(AValue: Boolean);
    procedure SetFileSortType(AValue: TTyFsFileSortType);
    procedure SetOnSortCompare(AValue: TTyFsCompareEvent);
    procedure SetUseBuiltinIcons(AValue: Boolean);
    procedure SetShellListView(AValue: TTyCustomShellListView);
    { Push the focused directory into the linked list, guarded against the
      push-back it will provoke. }
    procedure PushToList;
    { The published Directory setter (see ETyShellInvalidPath). }
    procedure SetDirectory(const AValue: string);
    { Apply a refresh that was queued while a walk was in progress. }
    procedure DrainPendingRefresh;
  protected
    { The TTyShellTreeLink seam the companion list drives this control through. }
    procedure ShellLinkSelect(const APath: string); override;
    procedure ShellLinkUpdate(const AStartDir: string); override;
    { Nils a link whose partner is being freed -- otherwise the next selection
      walks a dead pointer. }
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    { The shell behaviour, as OVERRIDES of the base's virtuals.

      These five used to be handlers wired to the PUBLISHED OnGetText / OnInitNode /
      OnExpanding / OnGetImageIndex / OnChange slots in the constructor, so the shell and
      the application were fighting over one slot each: assign OnGetText on a shell tree
      and it stopped showing filenames, with nothing to say why. As overrides the events
      belong to the app, which is how LCL's TShellTreeView is built. Each calls inherited,
      so an app handler runs AFTER the shell has filled its answer in and can replace it. }
    procedure DoGetText(Node: PTyTreeNode; var AText: string); override;
    procedure DoInitNode(AParent, Node: PTyTreeNode;
      var AStates: TTyNodeInitStates); override;
    procedure DoExpanding(Node: PTyTreeNode; var AAllowed: Boolean); override;
    procedure DoGetImageIndex(Node: PTyTreeNode; AKind: TTyVTImageKind; AColumn: Integer;
      var AGhosted: Boolean; var AIndex: Integer); override;
    procedure DoTreeChange(Node: PTyTreeNode); override;
    { #165: with toMultiSelect the path is the focused folder's. The selection change that
      reaches DoTreeChange there is the old folder's deselection, so SelectedPath,
      OnPathChange and the linked list followed the folder just left. }
    procedure DoFocusChanged(Node: PTyTreeNode); override;
    { The RAW absolute path a node maps to -- no trailing delimiter, whatever the
      node is. This is the internal form every comparison in this unit uses;
      GetPathFromNode is the public, LCL-shaped one. Protected so a subclass/test
      can observe the node<->path mapping. }
    function  NodePath(Node: PTyTreeNode): string;
    { #192: Items, NodeDataSize, RootNodeCount and OnInitChildren -- the tree builds its nodes from
      the file system itself. 4.0 does not publish them; a value a form saved by 3.x holds is read
      past. }
    procedure DefineProperties(Filer: TFiler); override;
    { #245. What an unscoped tree seeds its top level with, in order: TyFsRoots, and with
      ShowPlaces the user's common folders before them (TyFsPlaces). Virtual so a descendant
      can list places of its own; an entry of Kind rkPlace is shown as a folder under its
      Display name, any other as a drive. }
    function  TopLevelPlaces: TTyFsRootArray; virtual;
    { #445: the slow second click that renames, as Explorer's does. }
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure DblClick; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { The armed slow click elapsed: rename the node it was armed on, if it is still the
      focused one. The timer's handler; protected so a test can stand in for the clock. }
    procedure SlowClickElapsed(Sender: TObject);
    { The rename itself, once the name is checked and free: RenameFileUTF8. Virtual so a
      descendant can rename another way -- and a test can see whether it was reached. }
    function RenameOnDisk(const AOldPath, ANewPath: string): Boolean; virtual;
    { #448. Folders changed on disk (AutoRefresh): AChanges as the notifier gave them. The
      folders they are in that the tree shows are read again (UpdateView keeps expansion and
      selection), and the scroll position is put back. Virtual: a descendant can do less, or
      more. }
    procedure FoldersChanged(const AChanges: TTyShellChanges); virtual;
    { #447: with AutoContextMenus, a right-click on a node shows Explorer's menu for it (the
      application's OnContextPopup is asked first and may take it). }
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); override;
    { #447: whether the Explorer menu of ANode offers Rename -- only when the tree can rename
      it in place: editable (toEditable), and not a drive, a place or the scoped Root. }
    function ContextMenuCanRename(ANode: PTyTreeNode): Boolean; virtual;
    { #445: the application's handlers, under the names the tree publishes them by. The
      tree's own slots carry the shell's (ShellEditing / ShellNewText), which call these. }
    property OnEditing: TTyTreeEditingEvent read FAppEditing write FAppEditing;
    property OnNewText: TTyTreeNewTextEvent read FAppNewText write FAppNewText;
  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;

    { The platform's base path: '' on Windows (where the places are the drives),
      '/' on Unix. LCL: shellctrls.pas:125 / 964-978. }
    class function GetBasePath: string;
    { The effective root, delimiter-terminated when non-empty: Root when one is
      set, else GetBasePath. LCL: shellctrls.pas:126 / 980-987. }
    function  GetRootPath: string;
    { A static directory enumerator other classes can reuse, the way LCL's
      GetFilesInDir is reused (shellctrls.pas:127-129). Ours returns the same
      TTyFsEntryArray every view in this family is backed by, rather than filling a
      caller-supplied TStrings -- the records carry Size / Modified / Attr /
      TypeName, which a list of strings cannot. }
    class function GetFilesInDir(const ABaseDir, AMask: string;
      AObjectTypes: TTyFsObjectTypes;
      AFileSortType: TTyFsFileSortType = fstNone;
      ACaseSensitivity: TTyMaskCaseSensitivity = mcsCaseInsensitive): TTyFsEntryArray;

    { The absolute path ANode maps to, with a trailing delimiter when it is a
      DIRECTORY -- LCL's GetPathFromNode contract (shellctrls.pas:131 / 1195-1207).
      '' for nil. This is the public node -> path mapping: before it existed only
      the FOCUSED path was reachable from outside the class, so an app could not
      resolve a path from a draw handler, a drag source or a multi-selection. }
    function  GetPathFromNode(ANode: PTyTreeNode): string;

    { False: this tree owns its data. It builds its own nodes from the filesystem and
      renders their captions in DoGetText, so the base's Items collection has nothing to
      say here. Without this override, filling Items on a shell tree would still fail --
      the item layer would rebuild the tree, and then PopulateRoots would walk into the
      virtual-structure gate and raise from AddChild. Loud, but pointing at the wrong
      cause. Refusing here means RebuildFromItems says so in one sentence, and the
      design-time node editor never attaches to this control in the first place. }
    function  SupportsItemModel: Boolean; override;

    { Clear the tree and re-seed it: one node per TyFsRoots place, or the single
      Root directory when one is set. }
    procedure PopulateRoots;
    { Re-enumerate the tree against the current filesystem and settings, preserving
      which nodes are expanded and where the focus sits.

      AStartDir limits the refresh to that node's subtree (LCL's
      UpdateView(AStartDir), shellctrls.pas:134); '' refreshes every expanded node
      from the roots down. A path that names no MATERIALISED node refreshes
      nothing -- there is nothing of it on screen to bring up to date.

      This is the middle ground between "do nothing" (what ShowHidden used to do)
      and PopulateRoots (which throws the whole tree away, focus included). Only
      nodes that were ALREADY expanded are re-read -- a collapsed node was never
      enumerated, so there is nothing of it to refresh. The nodes at the top of the
      refreshed scope keep their handles; every node below them is re-created,
      which is unavoidable (the point of a refresh is that the child set may have
      changed) and is why this is a method you call, not something that happens
      behind your back.

      Focus is restored by PATH, not by pointer, and degrades: if the focused
      directory is no longer visible (you just turned ShowHidden off while standing
      under a hidden ancestor) the focus lands on the deepest ancestor that IS
      still reachable, rather than being stranded on a freed node or lost.

      Called during a walk (from an OnPathChange / OnExpanding handler, say), it
      queues itself instead and runs when the walk unwinds. }
    procedure UpdateView(const AStartDir: string = '');
    { Re-read ONE node's children, leaving the rest of the tree alone; nil re-seeds
      the roots (LCL: shellctrls.pas:133 / 1209-1247). UpdateView is the whole-tree
      version -- after the app itself creates or deletes a folder, this is the
      cheap way to bring just that branch up to date. }
    procedure Refresh(ANode: PTyTreeNode); overload;
    { The focused directory (cached from the last change), or '' when none. }
    function  SelectedPath: string;
    { Reveal APath: expand from the containing root down to the target node and
      focus it (which caches the path + fires OnPathChange).

      Returns True only when the TARGET itself was reached; False otherwise, with
      LastPathError saying which of the four ways it went wrong. It never raises
      -- a caller with a return channel does not need an exception, and a file
      dialog resolving a path the user typed is not an exceptional event. On
      speUnreachable the focus is still moved, to the deepest reachable ancestor. }
    function  SelectPath(const APath: string): Boolean;
    { Why the last SelectPath / Directory / Path write did not reach its target
      (speNone after a successful one). Read-only: nothing but a path assignment
      writes it. }
    property LastPathError: TTyShellPathError read FLastPathError;
    { The selection under LCL's name and LCL's contract: reading appends a trailing
      path delimiter for a directory, and writing accepts an absolute path OR one
      relative to GetRootPath (shellctrls.pas:142).

      PUBLIC and not published on purpose: Directory is the same selection with the
      raw, undelimited value this library has always returned, and two published
      names over one piece of state would put it in every .lfm twice and give the
      Object Inspector two rows that overwrite each other. This exists so ported
      code that says `Tree.Path := X` compiles and means what LCL means. }
    property Path: string read GetPath write SetPath;
    { #245. List the user's common folders -- Desktop, Documents, Downloads, Pictures,
      Music, Videos, those that exist -- at the top, above the drives. Each is a root like
      a drive: it expands into its subfolders, and a path inside one is shown under it,
      not under its drive. Off by default, so a tree on an application's form lists what it
      always listed; the file dialogs turn it on. Has no effect while Root scopes the tree.

      PUBLIC, not published: as it came from the 3.0 line, which adds no published properties. }
    property ShowPlaces: Boolean read FShowPlaces write SetShowPlaces;
    { The selection as a path. Reading returns SelectedPath (raw, no trailing
      delimiter); writing reveals + focuses it.

      BREAKING (deliberate): a write that cannot reach its target now raises
      ETyShellInvalidPath instead of doing nothing. A property write has no
      return value, so the old no-op left the caller holding a Directory that
      silently still read back the PREVIOUS path -- indistinguishable from
      success. Suppressed under csLoading/csDesigning so a stale path in a .lfm
      cannot break streaming or take the IDE down with it, which is the same
      carve-out LCL makes (shellctrls.pas:621-624). Assigning '' remains a
      silent no-op: no path was asked for, so none failed.

      Use SelectPath when you would rather test a Boolean than catch. }
    property Directory: string read SelectedPath write SetDirectory;
    { Scope the whole tree to one directory. '' (the default) means the machine-wide
      TyFsRoots places, which is all this control could ever show before -- so a
      chooser confined to a project folder or a document root was impossible without
      subclassing. Writing it rebuilds the tree; a path that does not exist raises
      ETyShellInvalidPath (outside csLoading/csDesigning), like LCL's SetRoot
      (shellctrls.pas:625). }
    property Root: string read FRoot write SetRoot;
    { Which kinds of entry the tree enumerates. Default [fotFolders] -- LCL's
      default too (shellctrls.pas:138), and what this control has always done.
      Adding fotFiles gives the classic Explorer left pane, with files as leaves
      that carry no expand arrow. Writing it re-enumerates the already-expanded
      nodes IMMEDIATELY (see UpdateView). fotHidden and ShowHidden are two views of
      one bit and stay in step. }
    property ObjectTypes: TTyFsObjectTypes read FObjectTypes write SetObjectTypes
      default [fotFolders];
    { Whether hidden entries are enumerated -- the fotHidden bit of ObjectTypes
      under its own name. Writing it re-enumerates immediately; it used to be
      flag-only, which meant the setting appeared to do nothing until some node
      happened to be re-expanded. LCL refreshes on the same kind of write
      (TCustomShellTreeView.SetObjectTypes -> UpdateView, shellctrls.pas:687). }
    property ShowHidden: Boolean read FShowHidden write SetShowHidden default False;
    { How a node's children are ordered. Default fstNone (LCL's default too,
      shellctrls.pas:140) = the raw filesystem order FindFirst produced, which is
      roughly alphabetical on NTFS and effectively arbitrary on ext4. fstCustom
      defers to OnSortCompare. Writing it re-enumerates. }
    property FileSortType: TTyFsFileSortType read FFileSortType write SetFileSortType
      default fstNone;
    { Whether the control's own folder/drive/file glyphs are used. Off detaches the
      built-in Images list, which is how a text-only tree (or one driven purely by
      an app's own list) is asked for -- previously the only route was to overwrite
      Images after construction, and there was no way to ask for no icons at all.
      LCL: shellctrls.pas:135. }
    property UseBuiltinIcons: Boolean read FUseBuiltinIcons write SetUseBuiltinIcons
      default TyShellTreeUseBuiltinIcons;
    { #446. Show the system's own pictures -- Explorer's on Windows, the Finder's on macOS --
      instead of the library's folder, drive and file glyphs: a drive as its kind, a special
      folder as itself. Linux and the other platforms keep the library's, as does any node
      the system has no picture for. Off by default, so a form keeps the library's look, the
      one drawn to sit in every theme.

      The system is asked once per kind -- each drive and place, once for folders, once per
      file extension -- and the answer is kept for the whole program. UseBuiltinIcons False
      still means no pictures at all. }
    property UseSystemIcons: Boolean read FUseSystemIcons write SetUseSystemIcons
      default False;
    { #448. Bring the tree up to date by itself when folders change on disk, as VCL's
      AutoRefresh does. The tree watches the folder that is selected (a selected file's
      folder; a scoped Root while nothing is): a folder made, renamed or deleted in it shows
      up there at once, with the expansion, the selection and the scroll position kept.
      Elsewhere the tree catches up when a folder is opened again -- ExpandCollapseMode
      re-reads on every expand by default -- which is also why it does not watch the whole
      disk: a thread on every drive would cost far more than it shows.

      Off by default, as VCL's: it keeps a thread and a folder handle open. Never in the
      designer. A file is watched for only when ObjectTypes lists files. On Windows, while it
      watches, no folder above the watched one can be renamed or moved. }
    property AutoRefresh: Boolean read FAutoRefresh write SetAutoRefresh default False;
    { #448. The watcher AutoRefresh uses; nil while it is off. Owned by the tree. }
    property ChangeNotifier: TTyShellChangeNotifier read FNotifier;
    { #447. A right-click on a folder, drive or file shows Explorer's own context menu for it
      and carries out what is picked; its Rename is the tree's own rename in place (when the
      tree is editable). A right-click beside the nodes shows PopupMenu as before. VCL's
      AutoContextMenus, under its name.

      WINDOWS ONLY: elsewhere this does nothing. Off by default, so a tree on an existing form
      keeps its own PopupMenu. The folder the node is in is read again after a command. }
    property AutoContextMenus: Boolean read FAutoContextMenus write FAutoContextMenus
      default False;
    { Fires whenever the focused directory changes (SelectedPath is the new path). }
    property OnPathChange: TNotifyEvent read FOnPathChange write FOnPathChange;
    { Per-entry veto, raised once for every entry a node's enumeration produced: set
      ACanAdd False to drop it. The only filter before this was the coarse hidden
      attribute, so hiding .git, a system junction or a symlink loop was impossible.
      LCL: shellctrls.pas:143. }
    property OnAddItem: TTyFsAddItemEvent read FOnAddItem write FOnAddItem;
    { A comparator over two RAW entries. Assigning it switches FileSortType to
      fstCustom and re-enumerates, exactly as LCL's SetOnSortCompare does
      (shellctrls.pas:693). The ancestor's OnCompareNodes compares NODES, i.e.
      rendered text -- ordering by extension, date or natural-numeric needs the
      file records, which is what this hands over. }
    property OnSortCompare: TTyFsCompareEvent read FOnSortCompare write SetOnSortCompare;
    { #445. Rename in place renames the folder (or file) on disk. It is on when the tree is
      editable -- toEditable in Options, i.e. ReadOnly False; off by default, as the tree
      always was -- and starts as Explorer's does: F2, or a second, slow click on the name of
      the node already selected. A double-click still opens the folder. Drives, places and a
      scoped Root are not renamed.

      This is asked first, with the name typed: change ANewName to use another, or set AAllow
      False to keep the old one. A name that is blank, unchanged or holds a path delimiter is
      dropped without asking; a rename the file system refuses (the name is taken, the folder
      is in use) leaves the node as it was. After a rename the node, the folders under it
      and the selection all carry the new path -- nothing is collapsed or re-read -- and
      OnNewText fires with the new name. }
    property OnRenaming: TTyShellRenameEvent read FOnRenaming write FOnRenaming;
    { A companion shell list, assignable in the Object Inspector: selecting a
      folder here loads it into the list. Without it the canonical two-control file
      browser could not be assembled in the designer at all, and every host had to
      hand-write the OnPathChange -> Directory plumbing. LCL: shellctrls.pas:139,
      pushed from DoSelectionChanged (1141-1163) and SetRoot (641-642).
      Any shell list, a third party's TTyCustomShellListView descendant included -- LCL types
      it TCustomShellListView too. (TTyFilterComboBox.ShellListView stays TTyShellListView,
      as LCL's TFilterComboBox.ShellListView is a TShellListView, filectrl.pp:167.) }
    property ShellListView: TTyCustomShellListView read FShellListView write SetShellListView;
  protected
    { When a node re-reads its children. Default ecmRefreshedExpanding, matching
      LCL: every expand re-enumerates, so folders created or deleted since the last
      look appear. ecmKeepChildren is the behaviour this control used to be
      hard-wired to -- a directory was enumerated exactly ONCE per control lifetime
      and never noticed a change again. }
    property ExpandCollapseMode: TTyExpandCollapseMode read FExpandMode write FExpandMode
      default ecmRefreshedExpanding;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property NodeDataSize default 4;
    property HotTrack default True;
    { How many roots this machine has when the tree is made: nothing for a form file to hold. }
    property RootNodeCount stored False;
  end;

  { TTyShellTreeView publishes TTyCustomShellTreeView's properties; everything lives in TTyCustomShellTreeView. }
  TTyShellTreeView = class(TTyCustomShellTreeView)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
    property TabOrder;
    property TabStop;
    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseWheel;
    property OnMouseWheelUp;
    property OnMouseWheelDown;
    property OnContextPopup;
    property OnResize;
    property OnChangeBounds;
    property AutoSize;
    property BorderWidth;
    property ChildSizing;
    property DragMode;
    property DragKind;
    property DragCursor;
    property OnDragOver;
    property OnDragDrop;
    property OnStartDrag;
    property OnEndDrag;
    property OnMouseWheelHorz;
    property OnMouseWheelLeft;
    property OnMouseWheelRight;
    property OnShowHint;
    property PopupMenu;
    property Constraints;
    property BorderSpacing;
    property ParentShowHint;
    property Action;
    property OnPaint;
    property OnKeyDown;
    property OnKeyUp;
    property OnKeyPress;
    property OnUTF8KeyPress;
    property OnEnter;
    property OnExit;
    property OnEditingDone;
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Options;
    property Header;
    property DefaultNodeHeight;
    property Indent;
    property Images;
    property EmptyListMessage;
    property ShowButtons;
    property ShowTreeLines;
    property ShowRoot;
    property ToggleOnDblClick;
    property HotTrack;
    property ScrollBars;
    property ScrollBarAutoHide;
    property AutoExpand;
    property RightClickSelect;
    property HideSelection;
    property ShowSeparators;
    property SearchTimeout;
    property Align;
    property Anchors;
    property OnFreeNode;
    property OnInitNode;
    property OnExpanding;
    property OnExpanded;
    property OnCollapsing;
    property OnCollapsed;
    property OnChange;
    property OnChanging;
    property OnFocusChanged;
    property OnChecking;
    property OnChecked;
    property OnSelectionChanged;
    property OnNodeClick;
    property OnNodeDblClick;
    property OnGetText;
    property OnGetTextWithType;
    property OnGetImageIndex;
    property OnPaintText;
    property OnDrawNode;
    property OnAfterCellPaint;
    property OnMeasureItem;
    property OnIncrementalSearch;
    property OnColumnResized;
    property OnColumnReorder;
    property OnCompareNodes;
    property OnHeaderClick;
    property OnEditing;
    property OnNewText;
    property OnEditCancelled;
    property OnEditingEnd;
    property OnNodeDragOver;
    property OnNodeMoved;
    property Directory;
    property Root;
    property ObjectTypes;
    property ShowHidden;
    property FileSortType;
    property ExpandCollapseMode;
    property UseBuiltinIcons;
    property OnPathChange;
    property OnAddItem;
    property OnSortCompare;
    property ShellListView;
    property OnRenaming;
    property UseSystemIcons;
    property AutoRefresh;
    property AutoContextMenus;
  end;

implementation

uses
  tyControls.Types, tyControls.ShellSystem;

{ ---------------------------------------------------------------------------
  Lifecycle
  --------------------------------------------------------------------------- }

procedure TTyCustomShellTreeView.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  TyDefineRetiredProperties(Filer, ['Items', 'NodeDataSize', 'RootNodeCount', 'OnInitChildren']);
end;

constructor TTyCustomShellTreeView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FRoot         := '';
  FObjectTypes  := [fotFolders];
  FShowHidden   := False;
  FFileSortType := fstNone;
  FExpandMode   := ecmRefreshedExpanding;
  FUseBuiltinIcons := TyShellTreeUseBuiltinIcons;
  SetLength(FNodes, 0);

  { node data = one Integer index into FNodes; no managed types in raw node memory. }
  NodeDataSize    := SizeOf(Integer);
  { No published event slot is claimed here any more -- the shell behaviour is in the
    DoXxx overrides, leaving all five events to the application. }

  { A 16px glyph needs a little more than the default 18px row; HotTrack + the
    (already-default) ShowRoot give root nodes their own expand triangle. }
  DefaultNodeHeight := 22;
  HotTrack          := True;

  BuildGlyphs;
  PopulateRoots;

  { #445: the tree's own editing slots carry the shell's handlers; the application's are
    the ones published under the same names (FAppEditing / FAppNewText), and the shell's
    call them. The seam reaches the base's slots past the redeclared properties. }
  SetBaseEditHandlers(@ShellEditing, @ShellNewText);
end;

destructor TTyCustomShellTreeView.Destroy;
begin
  FreeAndNil(FNotifier);      { stops its thread before anything it reports to goes }
  DisarmSlowClick;
  FreeAndNil(FSysPictures);   { borrows FIcons / FImages.Names: goes first }
  { FImages/FIcons are created ownerless (see BuildGlyphs). Free FImages first --
    its FreeNotification nils the inherited Images reference before we drop it. }
  FImages.Free;
  FIcons.Free;
  inherited Destroy;
end;

{ Build a folder, a drive and a file glyph as 128px BGRA masters in a private
  TTyImageCollection, render them down into a plain LCL TImageList, and assign
  that list to the inherited Images.

  WHY TWO OBJECTS: the tree paints its icons from a plain TImageList (Images:
  TImageList, drawn via TImageList.Draw); a TTyVirtualImageList is a TComponent,
  not a TImageList, so -- unlike TTyShellListView, whose base takes a virtual
  list -- it cannot be assigned to Images without editing tyControls.TreeView
  (forbidden). We therefore author the masters in a TTyImageCollection (the 128px
  BGRA + fixed-palette contract) and bridge each into the TImageList.

  THEME EXEMPTION (deliberate, documented, consistent with TTyShellListView):
  these glyphs use a FIXED tasteful palette, not theme tokens. They are CONTENT
  (a folder vs. a drive vs. a file), not control chrome, and the constructor runs
  before the Controller/theme is resolved. An app that wants themed icons can
  assign its own Images, or turn UseBuiltinIcons off. }
procedure TTyCustomShellTreeView.BuildGlyphs;
const
  G = 128;   { master edge, px }

  function Shade(const C: TBGRAPixel; AFactor: Single): TBGRAPixel;
  begin
    Result := BGRA(Round(C.red * AFactor), Round(C.green * AFactor),
                   Round(C.blue * AFactor), C.alpha);
  end;

  { A manila folder: back tab + body + a soft top lip. }
  procedure AddFolder(const AName: string; ABody: TBGRAPixel);
  var
    bmp: TBGRABitmap;
  begin
    bmp := TBGRABitmap.Create(G, G, BGRAPixelTransparent);
    try
      bmp.FillRoundRectAntialias(8, 20, 60, 46, 6, 6, Shade(ABody, 0.82));   { tab }
      bmp.FillRoundRectAntialias(8, 34, 120, 112, 8, 8, ABody);             { body }
      bmp.FillRectAntialias(8, 34, 120, 42, BGRA(255, 255, 255, 40));       { top lip }
      FIcons.AddBitmap(AName, bmp);
    finally
      bmp.Free;
    end;
  end;

  { An external-drive chassis: rounded box + a highlight band, a media slot and a
    small green activity LED. }
  procedure AddDrive(const AName: string; ABody: TBGRAPixel);
  var
    bmp: TBGRABitmap;
  begin
    bmp := TBGRABitmap.Create(G, G, BGRAPixelTransparent);
    try
      bmp.FillRoundRectAntialias(14, 40, 114, 100, 10, 10, ABody);            { chassis }
      bmp.FillRectAntialias(14, 40, 114, 66, BGRA(255, 255, 255, 30));        { top band }
      bmp.FillRoundRectAntialias(26, 78, 90, 86, 3, 3, Shade(ABody, 0.45));   { media slot }
      bmp.FillEllipseAntialias(100, 82, 5, 5, BGRA(120, 220, 140, 255));      { activity LED }
      FIcons.AddBitmap(AName, bmp);
    finally
      bmp.Free;
    end;
  end;

  { A page with a folded top-right corner -- the same shape TTyShellListView's
    generic-file glyph uses, so the two controls agree about what a file looks
    like when both are on screen. }
  procedure AddFile(const AName: string; ABody: TBGRAPixel);
  const
    L = 22; T = 8; R = 106; B = 120; Fold = 26;
  var
    bmp: TBGRABitmap;
  begin
    bmp := TBGRABitmap.Create(G, G, BGRAPixelTransparent);
    try
      bmp.FillPolyAntialias([PointF(L, T), PointF(R - Fold, T), PointF(R, T + Fold),
                             PointF(R, B), PointF(L, B)], ABody);
      bmp.FillPolyAntialias([PointF(R - Fold, T), PointF(R, T + Fold),
                             PointF(R - Fold, T + Fold)], Shade(ABody, 0.72));
      FIcons.AddBitmap(AName, bmp);
    finally
      bmp.Free;
    end;
  end;

begin
  FIcons := TTyImageCollection.Create(nil);
  { Order MUST match the TyShellTree*Glyph constants: folder (0), drive (1), file (2). It is the
    NAMES list below that fixes that order now, and the list keeps a slot per name even
    for one that will not resolve -- so the constants cannot silently shift. }
  AddFolder('folder', BGRA(226, 176, 66));    { warm amber }
  AddDrive('drive',   BGRA(96, 116, 150));    { steel blue }
  AddFile('file',     BGRA(150, 156, 164));   { neutral grey }

  FImages := TTyVirtualImageList.Create(nil);
  FImages.Collection := FIcons;
  FImages.MultiResolution := False;         { a tree only ever pulls the base width }
  FImages.DefaultSize := TyShellTreeIconSize;
  FImages.Names.Text := 'folder' + LineEnding + 'drive' + LineEnding + 'file';

  if FUseBuiltinIcons then
    Images := FImages;
end;

{ ---------------------------------------------------------------------------
  Node <-> path mapping
  --------------------------------------------------------------------------- }

function TTyCustomShellTreeView.AddPathNode(AParent: PTyTreeNode; const AFullPath: string;
  AIsDir: Boolean): PTyTreeNode;
var
  idx: Integer;
begin
  Result := AddChild(AParent);
  idx := Length(FNodes);
  SetLength(FNodes, idx + 1);
  FNodes[idx].Path  := AFullPath;
  FNodes[idx].IsDir := AIsDir;
  FNodes[idx].SysIcon := SystemIconOf(AFullPath, AIsDir, AParent = nil);
  PInteger(GetNodeData(Result))^ := idx;
  { Materialise now (headless: no paint loop to lazy-init it) so the has-children
    arrow is stamped via DoInitNode from the cheap probe. }
  InitNode(Result);
end;

function TTyCustomShellTreeView.NodePath(Node: PTyTreeNode): string;
var
  p: Pointer;
  idx: Integer;
begin
  Result := '';
  if Node = nil then Exit;
  p := GetNodeData(Node);
  if p = nil then Exit;
  idx := PInteger(p)^;
  if (idx >= 0) and (idx <= High(FNodes)) then
    Result := FNodes[idx].Path;
end;

function TTyCustomShellTreeView.NodeIsDir(Node: PTyTreeNode): Boolean;
var
  p: Pointer;
  idx: Integer;
begin
  Result := False;
  if Node = nil then Exit;
  p := GetNodeData(Node);
  if p = nil then Exit;
  idx := PInteger(p)^;
  if (idx >= 0) and (idx <= High(FNodes)) then
    Result := FNodes[idx].IsDir;
end;

function TTyCustomShellTreeView.GetPathFromNode(ANode: PTyTreeNode): string;
begin
  Result := NodePath(ANode);
  if (Result <> '') and NodeIsDir(ANode) then
    Result := AppendPathDelim(Result);
end;

function TTyCustomShellTreeView.SupportsItemModel: Boolean;
begin
  Result := False;
end;

function TTyCustomShellTreeView.FindNode(const APath: string): PTyTreeNode;
var
  n: PTyTreeNode;
  want: string;
begin
  Result := nil;
  want := ExcludeTrailingPathDelimiter(APath);
  if want = '' then Exit;
  { A structural walk: GetNext descends into collapsed children too, so this sees
    every MATERIALISED node without expanding (or reading) anything. }
  n := GetFirst;
  while n <> nil do
  begin
    if SameFileName(ExcludeTrailingPathDelimiter(NodePath(n)), want) then
      Exit(n);
    n := GetNext(n);
  end;
end;

{ ---------------------------------------------------------------------------
  Directory intake
  --------------------------------------------------------------------------- }

function TTyCustomShellTreeView.ReadEntries(const APath: string): TTyFsEntryArray;
var
  i, n: Integer;
  keep: TTyFsEntryArray;
  can: Boolean;
begin
  Result := TyFsReadDirectory(APath, TyShellTreeMask, FObjectTypes);

  { Per-entry veto. The common case (no handler) costs nothing. }
  if Assigned(FOnAddItem) then
  begin
    SetLength(keep, Length(Result));
    n := 0;
    for i := 0 to High(Result) do
    begin
      can := True;
      FOnAddItem(Self, APath, Result[i], can);
      if can then
      begin
        keep[n] := Result[i];
        Inc(n);
      end;
    end;
    SetLength(keep, n);
    Result := keep;
  end;

  { Ordering. TyFsSortEntries has been in the model unit all along; the tree simply
    never called it, so children arrived in raw FindFirst order with no way to ask
    for anything else. Both sorts are STABLE, so equal keys keep enumeration order. }
  case FFileSortType of
    fstAlphabet:     TyFsSortEntries(Result, fskName, True, False);
    fstFoldersFirst: TyFsSortEntries(Result, fskName, True, True);
    fstCustom:       TyFsSortEntriesBy(Result, FOnSortCompare);
  end;
end;

procedure TTyCustomShellTreeView.PopulateChildren(Node: PTyTreeNode);
var
  entries: TTyFsEntryArray;
  i: Integer;
begin
  entries := ReadEntries(NodePath(Node));
  for i := 0 to High(entries) do
    AddPathNode(Node, entries[i].FullPath, entries[i].IsDir);
end;

class function TTyCustomShellTreeView.GetFilesInDir(const ABaseDir, AMask: string;
  AObjectTypes: TTyFsObjectTypes; AFileSortType: TTyFsFileSortType;
  ACaseSensitivity: TTyMaskCaseSensitivity): TTyFsEntryArray;
begin
  Result := TyFsReadDirectory(ABaseDir, AMask, AObjectTypes,
                              TyFsMaskCaseSensitive(ACaseSensitivity));
  case AFileSortType of
    fstAlphabet:     TyFsSortEntries(Result, fskName, True, False);
    fstFoldersFirst: TyFsSortEntries(Result, fskName, True, True);
    { fstCustom has no comparator to defer to from a CLASS method -- there is no
      instance to read OnSortCompare from -- so it means the same as fstNone here,
      which is also what LCL's GetFilesInDirectory does with it. }
  end;
end;

{ ---------------------------------------------------------------------------
  The base's virtuals, overridden
  --------------------------------------------------------------------------- }

procedure TTyCustomShellTreeView.DoGetText(Node: PTyTreeNode; var AText: string);
var
  p: string;
  i: Integer;
begin
  p := NodePath(Node);
  { A root node renders its curated Display ('C:', '/', a volume/home name)
    rather than the bare path. FRoots is empty while Root scopes the tree, so a
    scoped root falls through to its own folder name, which reads better than an
    absolute path in a one-node header. }
  AText := '';
  { Top-level nodes only (#245). It used not to matter -- no folder further down could have
    a drive's path -- but a common folder listed as a place is ALSO a folder somewhere under
    its drive, and down there it keeps its own name. }
  if (Node <> nil) and (Node^.Parent = RootNode) then
    for i := 0 to High(FRoots) do
      { Both without a trailing delimiter (#250). A drive's node keeps the path it was
        listed with, 'C:\', and compared as it was against a root stripped to 'C:' it
        matched none: a drive never got its Display here, it fell through to the path
        below -- which read the same only while Display was 'C:\' too. }
      if SameFileName(ExcludeTrailingPathDelimiter(FRoots[i].Path),
           ExcludeTrailingPathDelimiter(p)) then
      begin
        AText := FRoots[i].Display;
        Break;
      end;
  if AText = '' then
  begin
    AText := ExtractFileName(ExcludeTrailingPathDelimiter(p));
    if AText = '' then
      AText := p;   { defensive: a rooted path that collapses to '' }
  end;
  { inherited unconditionally. The root branch used to Exit here, so on exactly the nodes
    a shell tree shows FIRST -- the drives and places -- an application's OnGetText was
    never reached. Half a fix reads worse than none: the event works on some rows and not
    others, which is harder to diagnose than not working at all. }
  inherited DoGetText(Node, AText);
end;

procedure TTyCustomShellTreeView.DoInitNode(AParent, Node: PTyTreeNode;
  var AStates: TTyNodeInitStates);
begin
  { Show an expand arrow iff this directory holds at least one entry the current
    ObjectTypes would keep. The probe stops at the first hit -- it never enumerates
    the children (that waits for the first expand). A FILE leaf is never probed:
    it has nothing below it and a disk touch per file node would be pure waste. }
  if NodeIsDir(Node) and TyFsHasEntry(NodePath(Node), FObjectTypes) then
    Include(AStates, ivsHasChildren);
  { inherited LAST so an application handler sees -- and may change -- what the shell
    decided, rather than being overwritten by it. }
  inherited DoInitNode(AParent, Node, AStates);
end;

procedure TTyCustomShellTreeView.DoExpanding(Node: PTyTreeNode; var AAllowed: Boolean);
var
  keptFocus: string;
  refound: PTyTreeNode;
begin
  AAllowed := True;
  if NodeIsDir(Node) then
  begin
    keptFocus := '';
    { ecmRefreshedExpanding (the default, and LCL's): throw the cached child list
      away so this expand reads the directory as it is NOW. The control used to be
      hard-wired to the other branch, which meant a directory was enumerated
      exactly once per control lifetime -- anything created or deleted afterwards
      never appeared, and there was no refresh short of rebuilding the tree. }
    if (FExpandMode = ecmRefreshedExpanding) and (Node^.ChildCount > 0) then
    begin
      { The nodes about to be freed may include the focused one (collapse a folder
        while standing inside it, then re-expand). DeleteNode nulls FocusedNode, but
        nothing re-derives FSelectedPath -- so without this the tree would keep
        REPORTING a directory it is no longer standing on. }
      keptFocus := FSelectedPath;
      ResetBranch(Node);
    end;
    { Lazy population. AddChild bumps ChildCount, so the base's InitChildren
      no-ops (its ChildCount>0 guard). }
    if Node^.ChildCount = 0 then
      PopulateChildren(Node);

    if (keptFocus <> '') and (FocusedNode = nil) then
    begin
      { Only the immediate children came back, so a focus that sat deeper is gone
        for good. Re-focus what we can; otherwise say the selection is empty rather
        than keep naming a freed node's path. }
      refound := FindNode(keptFocus);
      if refound <> nil then
        FocusedNode := refound
      else
      begin
        FSelectedPath := '';
        if Assigned(FOnPathChange) then
          FOnPathChange(Self);
      end;
    end;
  end;
  inherited DoExpanding(Node, AAllowed);   { an app handler may still veto }
end;

procedure TTyCustomShellTreeView.DoGetImageIndex(Node: PTyTreeNode; AKind: TTyVTImageKind;
  AColumn: Integer; var AGhosted: Boolean; var AIndex: Integer);
var
  i, idx: Integer;
  p: string;
begin
  { A file leaf gets the page glyph; a top-level node of an UNSCOPED tree is one of
    the TyFsRoots places and gets the drive glyph; everything else is a folder. The same
    glyph serves normal and selected. The shell has no overlay and no state pictures, so it
    answers only those two kinds: it used to answer every kind, and the tree drew its
    glyph a second time as the node's overlay (and would as its state image). }
  if not (AKind in [ikNormal, ikSelected]) then
  begin
    inherited DoGetImageIndex(Node, AKind, AColumn, AGhosted, AIndex);
    Exit;
  end;
  idx := -1;
  if FUseSystemIcons and (Node <> nil) and (GetNodeData(Node) <> nil) then
    idx := PInteger(GetNodeData(Node))^;
  if (idx >= 0) and (idx <= High(FNodes)) and (FNodes[idx].SysIcon >= 0) then
    AIndex := FNodes[idx].SysIcon   { #446: the system's picture }
  else if not NodeIsDir(Node) then
    AIndex := TyShellTreeFileGlyph
  else if (Node <> nil) and (Node^.Parent = RootNode) and (FRoot = '') then
  begin
    AIndex := TyShellTreeDriveGlyph;
    { #245: except a common folder listed as a place, which is a folder up here too. }
    p := NodePath(Node);
    for i := 0 to High(FRoots) do
      if (FRoots[i].Kind = rkPlace)
         and SameFileName(ExcludeTrailingPathDelimiter(FRoots[i].Path), p) then
      begin
        AIndex := TyShellTreeFolderGlyph;
        Break;
      end;
  end
  else
    AIndex := TyShellTreeFolderGlyph;
  inherited DoGetImageIndex(Node, AKind, AColumn, AGhosted, AIndex);
end;

procedure TTyCustomShellTreeView.DoTreeChange(Node: PTyTreeNode);
begin
  { Fires on every focus/selection move (mouse, keyboard, or a programmatic
    FocusedNode from SelectPath). Cache the path + notify -- in a single-select tree; a
    multi-select one takes it from the focus (DoFocusChanged). }
  if not (toMultiSelect in Options) then
  begin
    FSelectedPath := NodePath(Node);
    if Assigned(FOnPathChange) then
      FOnPathChange(Self);
    { ...and the designer-wired companion list, which needs no glue at all. }
    PushToList;
  end;
  inherited DoTreeChange(Node);            { OnChange belongs to the app now }
end;

procedure TTyCustomShellTreeView.DoFocusChanged(Node: PTyTreeNode);
var p: string;
begin
  if toMultiSelect in Options then
  begin
    p := NodePath(FocusedNode);
    if p <> FSelectedPath then
    begin
      FSelectedPath := p;
      if Assigned(FOnPathChange) then
        FOnPathChange(Self);
      PushToList;
    end;
  end;
  { #445: a slow click belongs to the node it was armed on. }
  if (FSlowClickNode <> nil) and (FocusedNode <> FSlowClickNode) then DisarmSlowClick;
  inherited DoFocusChanged(Node);
end;

{ ---------------------------------------------------------------------------
  #445: rename in place
  --------------------------------------------------------------------------- }

procedure TTyCustomShellTreeView.ShellEditing(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Column: Integer; var Allowed: Boolean);
begin
  DisarmSlowClick;
  { A double-click on a name opens the folder, as in Explorer: the base would edit it. A
    top-level node is a drive, a place or the scoped Root -- none is the tree's to rename. }
  if FInDblClick or (Node = nil) or (Node^.Parent = RootNode) or (NodePath(Node) = '') then
    Allowed := False;
  if Allowed and Assigned(FAppEditing) then FAppEditing(Sender, Node, Column, Allowed);
end;

procedure TTyCustomShellTreeView.ShellNewText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Column: Integer; const NewText: string);
var
  oldPath, newName, newPath: string;
  allow: Boolean;
begin
  oldPath := NodePath(Node);
  if oldPath = '' then Exit;
  newName := Trim(NewText);
  { A leaf name or nothing: a delimiter would move it elsewhere, and an unchanged one has
    nothing to do (case-sensitive, so a rename that only changes case goes through). Dropped
    before OnRenaming is asked, as documented -- and checked again after a handler rewrote it. }
  if not TyFsIsLeafName(newName) or (newName = ExtractFileName(oldPath)) then Exit;
  allow := True;
  if Assigned(FOnRenaming) then FOnRenaming(Self, oldPath, newName, allow);
  if not allow then Exit;
  if not TyFsIsLeafName(newName) or (newName = ExtractFileName(oldPath)) then Exit;
  newPath := AppendPathDelim(ExtractFileDir(oldPath)) + newName;
  { A name already taken is refused on every platform: the POSIX rename of Linux and macOS
    would replace an existing file or empty folder silently. }
  if not TyFsRenameIsFree(oldPath, newPath) then Exit;
  if not RenameOnDisk(oldPath, newPath) then Exit;
  RemapPaths(oldPath, newPath);
  { A linked list standing in the renamed folder's parent shows the new name now. }
  if (FShellListView <> nil) and SameFileName(ChompPathDelim(FShellListView.Directory),
       ChompPathDelim(ExtractFileDir(oldPath))) then
    FShellListView.UpdateView;
  if Assigned(FAppNewText) then FAppNewText(Sender, Node, Column, newName);
end;

function TTyCustomShellTreeView.RenameOnDisk(const AOldPath, ANewPath: string): Boolean;
begin
  Result := RenameFileUTF8(AOldPath, ANewPath);
end;

procedure TTyCustomShellTreeView.RemapPaths(const AOld, ANew: string);
var
  i: Integer;
  prefix: string;

  function Moved(const APath: string; out AResult: string): Boolean;
  begin
    Result := True;
    if SameFileName(APath, AOld) then
      AResult := ANew
    else if (Length(APath) > Length(prefix))
         and SameFileName(Copy(APath, 1, Length(prefix)), prefix) then
      AResult := AppendPathDelim(ANew) + Copy(APath, Length(prefix) + 1, MaxInt)
    else
      Result := False;
  end;

var
  moved_: string;
begin
  prefix := AppendPathDelim(AOld);
  for i := 0 to High(FNodes) do
    if Moved(FNodes[i].Path, moved_) then
    begin
      FNodes[i].Path := moved_;
      { A file renamed to another extension is another kind (#446). }
      if not FNodes[i].IsDir then
        FNodes[i].SysIcon := SystemIconOf(moved_, False, False);
    end;
  if (FSelectedPath <> '') and Moved(FSelectedPath, moved_) then
  begin
    FSelectedPath := moved_;
    if Assigned(FOnPathChange) then FOnPathChange(Self);
    PushToList;
  end;
  RequestRepaint;
end;

procedure TTyCustomShellTreeView.ArmSlowClick(ANode: PTyTreeNode);
begin
  if FSlowClickTimer = nil then
  begin
    FSlowClickTimer := TTimer.Create(Self);
    FSlowClickTimer.Enabled := False;
    FSlowClickTimer.OnTimer := @SlowClickElapsed;
  end;
  FSlowClickTimer.Enabled := False;
  { The double-click time: a second press inside it is a double-click, which opens. }
  FSlowClickTimer.Interval := Max(1, Integer(GetDoubleClickTime));
  FSlowClickNode := ANode;
  FSlowClickTimer.Enabled := True;
end;

procedure TTyCustomShellTreeView.DisarmSlowClick;
begin
  FSlowClickNode := nil;
  if FSlowClickTimer <> nil then FSlowClickTimer.Enabled := False;
end;

procedure TTyCustomShellTreeView.SlowClickElapsed(Sender: TObject);
var
  node: PTyTreeNode;
begin
  node := FSlowClickNode;
  DisarmSlowClick;
  if (node = nil) or (node <> FocusedNode) or IsEditing then Exit;
  EditNode(node, Header.MainColumn);   { toEditable and ShellEditing still decide }
end;

procedure TTyCustomShellTreeView.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  part: TTyTreeHitPart;
  node: PTyTreeNode;
begin
  DisarmSlowClick;
  FArmOnUp := False;
  { Read BEFORE the press moves the focus: only a press on the node that was already
    selected can become a slow click. }
  if (Button = mbLeft) and (Shift * [ssShift, ssCtrl, ssAlt, ssDouble] = [])
     and (toEditable in Options) and not IsEditing then
  begin
    node := GetNodeAtPoint(X, Y, part);
    FArmOnUp := (node <> nil) and (node = FocusedNode) and (part = hpLabel);
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

procedure TTyCustomShellTreeView.MouseUp(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  part: TTyTreeHitPart;
  node: PTyTreeNode;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if FArmOnUp and (Button = mbLeft) then
  begin
    FArmOnUp := False;
    node := GetNodeAtPoint(X, Y, part);
    if (node <> nil) and (node = FocusedNode) and (part = hpLabel) then
      ArmSlowClick(node);
  end;
end;

procedure TTyCustomShellTreeView.DblClick;
begin
  DisarmSlowClick;
  FArmOnUp := False;
  FInDblClick := True;
  try
    inherited DblClick;
  finally
    FInDblClick := False;
  end;
end;

procedure TTyCustomShellTreeView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  DisarmSlowClick;
  inherited KeyDown(Key, Shift);
end;

{ ---------------------------------------------------------------------------
  The design-time link to a companion shell list (any TTyCustomShellListView)
  --------------------------------------------------------------------------- }

procedure TTyCustomShellTreeView.SetShellListView(AValue: TTyCustomShellListView);
begin
  if FShellListView = AValue then Exit;
  FShellListView := AValue;
  { So Notification fires even when the partner has a different owner. }
  if AValue <> nil then
  begin
    AValue.FreeNotification(Self);
    { Adopt the current selection immediately, so wiring the pair up in the
      designer does not leave the list showing nothing until the first click. }
    PushToList;
  end;
end;

procedure TTyCustomShellTreeView.PushToList;
begin
  SyncWatch;   { #448: the watcher follows the selection, as the list does }
  if (FShellListView = nil) or (FLinkLock > 0) then Exit;
  if FSelectedPath = '' then Exit;
  if ComponentState * [csLoading, csDesigning] <> [] then Exit;
  Inc(FLinkLock);
  try
    FShellListView.Directory := FSelectedPath;
  finally
    Dec(FLinkLock);
  end;
end;

procedure TTyCustomShellTreeView.ShellLinkSelect(const APath: string);
begin
  { Driven BY the list. The lock is held for the whole walk so the change this
    provokes cannot push straight back and start the cascade over. }
  Inc(FLinkLock);
  try
    SelectPath(APath);
  finally
    Dec(FLinkLock);
  end;
end;

procedure TTyCustomShellTreeView.ShellLinkUpdate(const AStartDir: string);
begin
  Inc(FLinkLock);
  try
    UpdateView(AStartDir);
  finally
    Dec(FLinkLock);
  end;
end;

procedure TTyCustomShellTreeView.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FShellListView) then
    FShellListView := nil;
end;

{ ---------------------------------------------------------------------------
  Public API
  --------------------------------------------------------------------------- }

class function TTyCustomShellTreeView.GetBasePath: string;
begin
  {$IFDEF MSWINDOWS}
  { On Windows there is no single base: the places ARE the drive letters, which is
    why LCL returns '' here too (shellctrls.pas:966). }
  Result := '';
  {$ELSE}
  Result := '/';
  {$ENDIF}
end;

function TTyCustomShellTreeView.GetRootPath: string;
begin
  if FRoot <> '' then
    Result := FRoot
  else
    Result := GetBasePath;
  if Result <> '' then
    Result := AppendPathDelim(Result);
end;

procedure TTyCustomShellTreeView.PopulateRoots;
var
  i: Integer;
begin
  BeginUpdate;
  try
    Clear;
    SetLength(FNodes, 0);
    if FRoot = '' then
    begin
      FRoots := TopLevelPlaces;   { TyFsRoots, with the user's common folders before them if asked (#245) }
      for i := 0 to High(FRoots) do
        AddPathNode(nil, FRoots[i].Path, True);
    end
    else
    begin
      { A scoped tree has exactly one top-level node and no curated places above it. }
      SetLength(FRoots, 0);
      AddPathNode(nil, FRoot, True);
    end;
  finally
    EndUpdate;
  end;
end;

function TTyCustomShellTreeView.SelectedPath: string;
begin
  Result := FSelectedPath;
end;

function TTyCustomShellTreeView.GetPath: string;
begin
  Result := GetPathFromNode(FocusedNode);
end;

function TTyCustomShellTreeView.ResolveRelative(const AValue: string): string;
var
  base: string;
begin
  Result := Trim(AValue);
  if Result = '' then Exit;
  if FilenameIsAbsolute(Result) then Exit;
  { LCL resolves a relative Path against GetRootPath (shellctrls.pas:1536-1545).
    Ours used to match absolute root-prefixed paths only, so a relative write
    silently did nothing at all. }
  base := GetRootPath;
  if base = '' then Exit;                 { no base to resolve against -- as typed }
  Result := ExpandFileNameUTF8(base + Result);
end;

procedure TTyCustomShellTreeView.SetPath(const AValue: string);
begin
  SetDirectory(ResolveRelative(AValue));
end;

function TTyCustomShellTreeView.SelectPath(const APath: string): Boolean;

  { True when ABase is ADir itself or a parent directory of it (case-insensitive,
    component-aware so 'C:\Us' is not a prefix of 'C:\Users'). }
  function IsSelfOrAncestor(const ABase, ADir: string): Boolean;
  begin
    Result := SameFileName(ABase, ADir) or
      ((Length(ADir) > Length(ABase)) and
       SameFileName(Copy(ADir, 1, Length(ABase)), ABase) and
       (ADir[Length(ABase) + 1] = PathDelim));
  end;

var
  target, cur: string;
  node, child, match: PTyTreeNode;
begin
  Result := False;
  FLastPathError := speEmptyPath;
  target := ExcludeTrailingPathDelimiter(Trim(APath));
  if target = '' then Exit;

  { Separate "there is no such directory" from "there is, but this tree cannot
    walk to it" BEFORE touching the tree. They need different fixes -- one is a
    typo, the other is a ShowHidden/permissions problem -- and reporting a single
    undifferentiated failure for both is barely better than the old silence. }
  { AppendPathDelim, not the bare target: ExcludeTrailingPathDelimiter turns a
    Windows drive root 'C:\' into 'C:', which names the process's CURRENT
    directory on that drive rather than its root, and probing that would reject a
    perfectly good drive. }
  if not DirectoryExistsUTF8(AppendPathDelim(target)) then
  begin
    { A tree that also shows files can legitimately be asked to select one. }
    if not ((fotFiles in FObjectTypes) and FileExistsUTF8(target)) then
    begin
      FLastPathError := speNoSuchPath;
      Exit;
    end;
  end;

  Inc(FBusy);   { we are about to hold node pointers across expands }
  BeginUpdate;
  try
    { Find the root node that contains the target. }
    match := nil;
    node := GetFirst;
    while node <> nil do
    begin
      if IsSelfOrAncestor(ExcludeTrailingPathDelimiter(NodePath(node)), target) then
      begin
        match := node;
        Break;
      end;
      node := GetNextSibling(node);
    end;
    if match = nil then
    begin
      FLastPathError := speNoRoot;
      Exit;
    end;

    { Descend segment by segment: expand (lazily populates children) then pick the
      child that still contains the target. Stop at the target or deepest reachable. }
    node := match;
    while not SameFileName(ExcludeTrailingPathDelimiter(NodePath(node)), target) do
    begin
      Expanded[node] := True;
      match := nil;
      child := GetFirstChild(node);
      while child <> nil do
      begin
        cur := ExcludeTrailingPathDelimiter(NodePath(child));
        if IsSelfOrAncestor(cur, target) then
        begin
          match := child;
          Break;
        end;
        child := GetNextSibling(child);
      end;
      if match = nil then Break;   { a segment is missing (permissions / case) }
      node := match;
    end;

    FocusedNode := node;    { fires the change -> DoTreeChange caches path + OnPathChange }
    ScrollIntoView(node);   { FocusedNode does not scroll on its own }

    { Landing on an ancestor is still a FAILURE to select what was asked for --
      the focus moved, so the caller is not left nowhere, but Directory would
      read back something other than what was written. Say so. }
    if SameFileName(ExcludeTrailingPathDelimiter(NodePath(node)), target) then
    begin
      FLastPathError := speNone;
      Result := True;
    end
    else
      FLastPathError := speUnreachable;
  finally
    Dec(FBusy);
    EndUpdate;
    DrainPendingRefresh;
  end;
end;

procedure TTyCustomShellTreeView.ResetBranch(ANode: PTyTreeNode);
begin
  if ANode = nil then Exit;
  if ANode^.ChildCount = 0 then Exit;   { never enumerated -- nothing cached }
  Expanded[ANode] := False;
  SetChildCount(ANode, 0);
  { SetChildCount(_, 0) also clears nsHasChildren, and SetExpanded bails on a
    node that does not carry it -- so re-stamp the arrow from the same cheap
    probe DoInitNode uses, or a later expand silently does nothing at all and
    every previously-expanded node comes back collapsed and empty. }
  if NodeIsDir(ANode) and TyFsHasEntry(NodePath(ANode), FObjectTypes) then
    Include(ANode^.States, nsHasChildren)
  else
    Exclude(ANode^.States, nsHasChildren);
end;

procedure TTyCustomShellTreeView.CompactNodes;
var
  kept: array of TTyShellNodeInfo;
  n, idx: Integer;
  r: PTyTreeNode;
begin
  SetLength(kept, 0);
  n := 0;
  { A full pre-order walk: after a SCOPED refresh the survivors are not just the
    roots, so compaction has to see the whole structure. GetNext descends into
    collapsed children too. }
  r := GetFirst;
  while r <> nil do
  begin
    idx := PInteger(GetNodeData(r))^;
    SetLength(kept, n + 1);
    if (idx >= 0) and (idx <= High(FNodes)) then
      kept[n] := FNodes[idx]            { read the OLD row before overwriting the index }
    else
    begin
      kept[n].Path  := '';
      kept[n].IsDir := False;
      kept[n].SysIcon := -1;
    end;
    PInteger(GetNodeData(r))^ := n;
    Inc(n);
    r := GetNext(r);
  end;
  FNodes := kept;
end;

procedure TTyCustomShellTreeView.UpdateView(const AStartDir: string = '');
var
  keep: array of string;   { paths of the nodes that were expanded, pre-order }
  focus: string;
  scope, node: PTyTreeNode;

  { Collect the expanded paths of ANode and its siblings' subtrees. Expansion is
    remembered as a PATH, not a pointer: every one of those pointers is about to
    be freed. }
  procedure Remember(ANode: PTyTreeNode; AWithSiblings: Boolean);
  var
    n: Integer;
  begin
    while ANode <> nil do
    begin
      if nsExpanded in ANode^.States then
      begin
        n := Length(keep);
        SetLength(keep, n + 1);
        keep[n] := ExcludeTrailingPathDelimiter(NodePath(ANode));
        Remember(GetFirstChild(ANode), True);
      end;
      if not AWithSiblings then Break;
      ANode := GetNextSibling(ANode);
    end;
  end;

  function WasExpanded(const APath: string): Boolean;
  var
    i: Integer;
  begin
    for i := 0 to High(keep) do
      if SameFileName(keep[i], APath) then Exit(True);
    Result := False;
  end;

  { Re-expand what was expanded. Each expand runs the normal lazy path, so the
    children come back enumerated with the CURRENT settings. }
  procedure ReExpand(ANode: PTyTreeNode; AWithSiblings: Boolean);
  begin
    while ANode <> nil do
    begin
      if WasExpanded(ExcludeTrailingPathDelimiter(NodePath(ANode))) then
      begin
        Expanded[ANode] := True;
        ReExpand(GetFirstChild(ANode), True);
      end;
      if not AWithSiblings then Break;
      ANode := GetNextSibling(ANode);
    end;
  end;

begin
  if FBusy > 0 then
  begin
    { A walk is holding node pointers. Refreshing now would free them under it.
      The scope is deliberately NOT remembered: a queued refresh is a request to
      bring the view up to date, and widening it is always safe. }
    FPendingRefresh := True;
    Exit;
  end;

  scope := nil;
  if AStartDir <> '' then
  begin
    scope := FindNode(AStartDir);
    { Nothing of that path is materialised, so there is nothing on screen to bring
      up to date. Refreshing the whole tree instead would silently do far more than
      was asked. }
    if scope = nil then Exit;
  end;

  Inc(FBusy);
  BeginUpdate;
  try
    focus := FSelectedPath;
    SetLength(keep, 0);
    if scope <> nil then
      Remember(scope, False)
    else
      Remember(GetFirst, True);

    if scope <> nil then
      ResetBranch(scope)
    else
    begin
      node := GetFirst;
      while node <> nil do
      begin
        ResetBranch(node);
        node := GetNextSibling(node);
      end;
    end;
    CompactNodes;

    if scope <> nil then
      ReExpand(scope, False)
    else
      ReExpand(GetFirst, True);

    { Restore the focus by path. DeleteNode already nulled FFocusedNode when it
      freed the old node, but it does it by assigning the FIELD -- no change
      notification, so FSelectedPath still holds the pre-refresh string. }
    if focus <> '' then
      SelectPath(focus);
    if (FocusedNode = nil) and (FSelectedPath <> '') then
    begin
      { The old directory is gone from disk entirely. Do not keep reporting it:
        SelectedPath must never name a directory the tree is not standing on. }
      FSelectedPath := '';
      if Assigned(FOnPathChange) then
        FOnPathChange(Self);
    end;
  finally
    Dec(FBusy);
    EndUpdate;
    DrainPendingRefresh;
  end;
  SyncWatch;   { #448: the selection may have moved }
end;

procedure TTyCustomShellTreeView.Refresh(ANode: PTyTreeNode);
var
  wasExpanded: Boolean;
begin
  if ANode = nil then
  begin
    { LCL's Refresh(nil) re-initialises the entire tree (shellctrls.pas:1236-1240),
      expansion included -- so does ours. UpdateView is the one that preserves it. }
    PopulateRoots;
    Exit;
  end;
  if FBusy > 0 then
  begin
    { Same hazard as UpdateView: a walk is standing on the nodes this would free. }
    FPendingRefresh := True;
    Exit;
  end;

  Inc(FBusy);
  BeginUpdate;
  try
    wasExpanded := nsExpanded in ANode^.States;
    ResetBranch(ANode);
    CompactNodes;
    if wasExpanded then
      Expanded[ANode] := True;   { the normal lazy path -> children come back fresh }
  finally
    Dec(FBusy);
    EndUpdate;
    DrainPendingRefresh;
  end;
end;

procedure TTyCustomShellTreeView.DrainPendingRefresh;
begin
  if (FBusy > 0) or FDraining then Exit;   { an outer walk still owns the tree }
  if not FPendingRefresh then Exit;
  FDraining := True;
  try
    FPendingRefresh := False;
    UpdateView;
  finally
    { FDraining bounds this to ONE deferred refresh per walk. A handler that
      re-requests a refresh from inside the refresh it caused would otherwise
      recurse without end; the re-request stays queued for the next walk. }
    FDraining := False;
  end;
end;

{ ---------------------------------------------------------------------------
  Setters
  --------------------------------------------------------------------------- }

procedure TTyCustomShellTreeView.SetRoot(const AValue: string);
var
  wanted: string;
begin
  if FRoot = AValue then Exit;
  wanted := Trim(AValue);
  if wanted <> '' then
  begin
    wanted := ExcludeTrailingPathDelimiter(ExpandFileNameUTF8(wanted));
    if not DirectoryExistsUTF8(AppendPathDelim(wanted)) then
    begin
      FLastPathError := speNoSuchPath;
      { Streaming a stale .lfm Root, or typing one into the object inspector, must
        not break form loading or take the IDE down -- the same carve-out LCL makes
        at shellctrls.pas:621-624. }
      if ([csLoading, csDesigning] * ComponentState) <> [] then Exit;
      raise ETyShellInvalidPath.CreateFmt(TyShellInvalidRootMsg, [AValue]);
    end;
  end;
  FRoot := wanted;
  FSelectedPath := '';   { the node it named is about to be freed }
  PopulateRoots;
  SyncWatch;   { #448: nothing selected: the scoped Root is watched }
end;

function TTyCustomShellTreeView.TopLevelPlaces: TTyFsRootArray;
begin
  if FShowPlaces then
    Result := TyFsPlaces
  else
    Result := TyFsRoots;
end;

procedure TTyCustomShellTreeView.SetShowPlaces(AValue: Boolean);
var
  keep: string;
begin
  if FShowPlaces = AValue then Exit;
  FShowPlaces := AValue;
  if FRoot <> '' then Exit;   { a scoped tree has its one directory, whatever this says }
  { The top level is made again, as writing Root makes it again -- and the tree is put back
    in the folder it was in, which a rebuild would otherwise leave it out of. }
  keep := FSelectedPath;
  PopulateRoots;
  if keep <> '' then SelectPath(keep);
end;

procedure TTyCustomShellTreeView.SetObjectTypes(AValue: TTyFsObjectTypes);
begin
  if FObjectTypes = AValue then Exit;
  FObjectTypes := AValue;
  { ShowHidden is a VIEW of the fotHidden bit, not a second copy of it: writing the
    set has to move it too, or the two properties disagree about the same state and
    a 'Show hidden' checkbox bound to ShowHidden reads back a lie. }
  FShowHidden := fotHidden in FObjectTypes;
  UpdateView;
end;

procedure TTyCustomShellTreeView.SetShowHidden(AValue: Boolean);
begin
  if FShowHidden = AValue then Exit;
  FShowHidden := AValue;
  if AValue then
    Include(FObjectTypes, fotHidden)
  else
    Exclude(FObjectTypes, fotHidden);
  { Refresh NOW. This used to set the flag and stop, on the grounds that a
    property write must not free node handles a consumer is holding, and that on
    a host whose current directory sits under a hidden ancestor a rebuild would
    strand that path. Both hazards are real and both are handled rather than
    avoided: UpdateView defers itself while a walk is in progress (FBusy), and it
    restores the focus by path, degrading to the deepest still-reachable ancestor
    instead of stranding it. What is NOT defensible is the visible result of
    doing nothing -- the setting appeared broken until some unrelated re-expand
    happened to apply it, and TTyShellListView.ShowHidden, the sibling control in
    the same family, has always re-read on the write. }
  UpdateView;
end;

procedure TTyCustomShellTreeView.SetFileSortType(AValue: TTyFsFileSortType);
begin
  if FFileSortType = AValue then Exit;
  FFileSortType := AValue;
  UpdateView;
end;

procedure TTyCustomShellTreeView.SetOnSortCompare(AValue: TTyFsCompareEvent);
begin
  { Field-by-field: FPC has no '=' for TMethod, and in objfpc mode comparing two
    `function ... of object` values directly would try to CALL them. }
  if (TMethod(FOnSortCompare).Code = TMethod(AValue).Code) and
     (TMethod(FOnSortCompare).Data = TMethod(AValue).Data) then Exit;
  FOnSortCompare := AValue;
  { Assigning a comparator IS the request to use it, so switch to fstCustom --
    exactly what LCL's SetOnSortCompare does (shellctrls.pas:693-700). Clearing it
    drops back to unordered rather than leaving fstCustom with nothing to call. }
  if Assigned(AValue) then
    FFileSortType := fstCustom
  else if FFileSortType = fstCustom then
    FFileSortType := fstNone;
  UpdateView;
end;

procedure TTyCustomShellTreeView.SetUseBuiltinIcons(AValue: Boolean);
begin
  if FUseBuiltinIcons = AValue then Exit;
  FUseBuiltinIcons := AValue;
  if AValue then
    Images := FImages
  else
    { Detach rather than free: the switch is a toggle, and FImages/FIcons stay
      owned by this control either way (the destructor frees them). }
    Images := nil;
  RequestRepaint;
end;

{ ---------------------------------------------------------------------------
  #448: AutoRefresh
  --------------------------------------------------------------------------- }

function TTyCustomShellTreeView.WatchedFolder: string;
begin
  Result := FSelectedPath;
  if (Result <> '') and not DirectoryExistsUTF8(AppendPathDelim(Result)) then
    Result := ExtractFileDir(ChompPathDelim(Result));   { a file: its folder }
  if Result = '' then Result := FRoot;
end;

procedure TTyCustomShellTreeView.SyncWatch;
var
  folder: string;
  filters: TTyNotifyFilters;
begin
  if not FAutoRefresh or (ComponentState * [csLoading, csDesigning, csDestroying] <> []) then
  begin
    FreeAndNil(FNotifier);
    Exit;
  end;
  folder := WatchedFolder;
  if folder = '' then
  begin
    FreeAndNil(FNotifier);
    Exit;
  end;
  filters := [nfDirNameChange];
  if fotFiles in FObjectTypes then Include(filters, nfFileNameChange);
  if (FNotifier <> nil) and SameFileName(FNotifier.Root, folder)
     and (FNotifier.NotifyFilters = filters) then Exit;   { already there }
  if FNotifier = nil then
  begin
    FNotifier := TTyShellChangeNotifier.Create(nil);
    FNotifier.Active := False;
    FNotifier.WatchSubTree := False;
    FNotifier.OnChange := @NotifierChange;
  end;
  FNotifier.Active := False;
  FNotifier.NotifyFilters := filters;
  FNotifier.Root := folder;
  FNotifier.Active := True;
end;

procedure TTyCustomShellTreeView.SetAutoRefresh(AValue: Boolean);
begin
  if FAutoRefresh = AValue then Exit;
  FAutoRefresh := AValue;
  SyncWatch;
end;

procedure TTyCustomShellTreeView.NotifierChange(Sender: TObject;
  const AChanges: TTyShellChanges);
begin
  FoldersChanged(AChanges);
end;

procedure TTyCustomShellTreeView.FoldersChanged(const AChanges: TTyShellChanges);
var
  dirs: TStringList;
  i, keepTop, keepLeft: Integer;
  d: string;
  node: PTyTreeNode;
begin
  dirs := TStringList.Create;
  try
    dirs.Sorted := True;
    dirs.Duplicates := dupIgnore;
    for i := 0 to High(AChanges) do
      if AChanges[i].Kind = sckChanged then
        dirs.Add(ChompPathDelim(AChanges[i].Path))
      else
      begin
        dirs.Add(ExtractFileDir(ChompPathDelim(AChanges[i].Path)));
        if AChanges[i].Kind = sckRenamed then
          dirs.Add(ExtractFileDir(ChompPathDelim(AChanges[i].OldPath)));
      end;
    keepTop := ScrolledTop;
    keepLeft := ScrolledLeft;
    for i := 0 to dirs.Count - 1 do
    begin
      d := dirs[i];
      { A folder that went away is its parent's news: that is where its node is listed. }
      if not DirectoryExistsUTF8(AppendPathDelim(d)) then d := TyFsParent(d);
      if d = '' then Continue;
      node := FindNode(d);
      if node = nil then Continue;
      UpdateView(d);
      { A folder never opened has no children to read again, but its expand arrow is the
        news: the first folder made in an empty one has to give it one, the last one gone
        has to take it away. }
      node := FindNode(d);
      if (node <> nil) and (node^.ChildCount = 0) and NodeIsDir(node) then
      begin
        if TyFsHasEntry(NodePath(node), FObjectTypes) then
          Include(node^.States, nsHasChildren)
        else
          Exclude(node^.States, nsHasChildren);
        RequestRepaint;
      end;
    end;
    { The rows the user was looking at stay where they were. }
    ScrolledTop := keepTop;
    ScrolledLeft := keepLeft;
  finally
    dirs.Free;
  end;
  SyncWatch;   { the selection may have moved off a folder that is gone }
end;

function TTyCustomShellTreeView.ContextMenuCanRename(ANode: PTyTreeNode): Boolean;
begin
  Result := (toEditable in Options) and (ANode <> nil) and (ANode^.Parent <> RootNode)
    and (NodePath(ANode) <> '');
end;

procedure TTyCustomShellTreeView.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
var
  node: PTyTreeNode;
  pt: TPoint;
  target, verb, folder: string;
begin
  inherited DoContextPopup(MousePos, Handled);
  if Handled or not FAutoContextMenus or not TyShellContextMenuAvailable then Exit;
  if not HandleAllocated then Exit;
  if (MousePos.X = -1) and (MousePos.Y = -1) then
  begin
    node := FocusedNode;   { from the keyboard }
    pt := ClientToScreen(Point(0, 0));
  end
  else
  begin
    node := GetNodeAt(MousePos.X, MousePos.Y);
    pt := ClientToScreen(MousePos);
  end;
  if node = nil then Exit;   { beside the nodes: PopupMenu, as before }
  target := NodePath(node);
  if target = '' then Exit;
  if node <> FocusedNode then FocusedNode := node;
  if ContextMenuCanRename(node) then
  begin
    if not TyShellContextMenuPopup(Handle, [target], pt, ['rename'], verb) then Exit;
  end
  else if not TyShellContextMenuPopup(Handle, [target], pt, [], verb) then Exit;
  Handled := True;
  if SameText(verb, 'rename') then
    EditNode(node, Header.MainColumn)
  else if verb <> '' then
  begin
    { The command may have changed the folder the node is in. A drive's or a place's folder
      is not in the tree: read the tree again. }
    if node^.Parent = RootNode then folder := '' else folder := ExtractFileDir(ChompPathDelim(target));
    UpdateView(folder);
  end;
end;

function TTyCustomShellTreeView.SystemIconOf(const APath: string; AIsDir,
  ATopLevel: Boolean): Integer;
begin
  Result := -1;
  if not FUseSystemIcons or not TySystemIconsAvailable then Exit;
  if FSysPictures = nil then
    FSysPictures := TTyShellSystemPictures.Create(FIcons, FImages.Names);
  Result := FSysPictures.IndexFor(APath, AIsDir, ATopLevel);
end;

procedure TTyCustomShellTreeView.SetUseSystemIcons(AValue: Boolean);
var
  n: PTyTreeNode;
  idx: Integer;
begin
  if FUseSystemIcons = AValue then Exit;
  FUseSystemIcons := AValue;
  { The nodes stay; only their pictures change. }
  if FSysPictures <> nil then FSysPictures.BeginBatch;
  try
    n := GetFirst;
    while n <> nil do
    begin
      idx := PInteger(GetNodeData(n))^;
      if (idx >= 0) and (idx <= High(FNodes)) then
        FNodes[idx].SysIcon := SystemIconOf(FNodes[idx].Path, FNodes[idx].IsDir,
          n^.Parent = RootNode);
      n := GetNext(n);
    end;
  finally
    if FSysPictures <> nil then FSysPictures.EndBatch;
  end;
  RequestRepaint;
end;

procedure TTyCustomShellTreeView.Loaded;
begin
  inherited Loaded;
  if FStreamedDirectory <> '' then
  begin
    SelectPath(FStreamedDirectory);   // no raise: a stale saved path just selects nothing
    FStreamedDirectory := '';
  end
  { #165: no folder of its own, it opens on the linked list's, so the pair starts in step. }
  else if (FSelectedPath = '') and (FShellListView <> nil) and (FShellListView.Directory <> '') then
    ShellLinkSelect(FShellListView.Directory);
  { The list hears the tree's folder now: while the form was read, PushToList waited. }
  PushToList;
end;

procedure TTyCustomShellTreeView.SetDirectory(const AValue: string);
begin
  { #152: a form file reads Directory before Root, which then rebuilt the tree and dropped
    the selection. Kept for Loaded, where Root is in. }
  if csLoading in ComponentState then
  begin
    FStreamedDirectory := AValue;
    Exit;
  end;
  if SelectPath(AValue) then Exit;
  { '' is not a failed selection, it is an absent one. }
  if FLastPathError in [speNone, speEmptyPath] then Exit;
  { Streaming a stale .lfm path, or typing one into the object inspector, must
    not break form loading or take the IDE down -- the same carve-out LCL makes
    at shellctrls.pas:621. LastPathError still records what happened, so a
    designer-time caller is not blind either. }
  if ([csLoading, csDesigning] * ComponentState) <> [] then Exit;
  raise ETyShellInvalidPath.CreateFmt(TyShellInvalidPathMsg,
    [AValue, GetEnumName(TypeInfo(TTyShellPathError), Ord(FLastPathError))]);
end;

initialization
  { So a .lfm that streams a TTyShellTreeView resolves the class. }
  RegisterClass(TTyShellTreeView);

end.
