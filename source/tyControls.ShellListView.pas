unit tyControls.ShellListView;
{$mode objfpc}{$H+}
{ TTyShellListView -- a file-system-backed list view (a TTyCustomListView descendant).

  Design: docs/superpowers/specs/2026-07-11-phase7-shell-filedialogs-design.md
  Plan  : docs/superpowers/plans/2026-07-11-phase7-shelllistview.md

  This is a PURE ADAPTER. It is a TTyCustomListView in OwnerData mode whose sole backing
  store is a TTyFsEntryArray from tyControls.FileSystem: item index == index into
  FEntries. It overrides only the five data accessors, CommitEdit (the F2-rename
  seam) and DoCompare (raw-value sort), plus the directory/mask/hidden plumbing.
  Paint, scroll, hit-test, marquee, multi-select, type-ahead, header-sort, the F2
  editor, the columns and grouping are all inherited untouched. Theming is inherited
  too (GetStyleTypeKey = 'TyListView' and the TyListView* parts): an adapter that
  draws nothing of its own must not claim a key of its own.

  THE SORTING TRAP (spec + plan both flag it): TTyListView.FSortKind is a single
  scalar shared across columns that parses the DISPLAY string, so a Size column
  showing '10 KB' would sort lexically ('1' < '9' => '10 KB' before '9 KB', WRONG).
  We therefore sort exclusively through OnCompare -> TyFsCompareEntries over the RAW
  Size:Int64 / Modified:TDateTime. See DoCompare for the one subtlety the plan's
  pseudocode omitted (the base re-applies direction to an OnCompare result). }

interface

uses
  Classes, SysUtils, Math, Graphics, LCLType, LazFileUtils, FileUtil,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Columns, tyControls.ImageCollection, tyControls.FileSystem,
  tyControls.ListView, tyControls.TreeView, tyControls.StrConsts, tyControls.ShellIcons,
  tyControls.ShellChangeNotifier;

const
  { The default filter: every file (directories are always shown regardless). }
  TyShellAllFilesMask = '*';
  { FoldersFirst's published default -- a compile-time constant so the `default`
    directive is visible where the property is declared (FPC gotcha). }
  TyShellFoldersFirst = True;
  { AutoSizeColumns' default. True, matching LCL (shellctrls.pas:296). }
  TyShellAutoSizeColumns = True;
  { UseBuiltInIcons' default. True, matching LCL (shellctrls.pas:302). }
  TyShellUseBuiltInIcons = True;
  { #445. How many columns the list makes itself (Name, Size, Type, Modified); a column
    from this index on is the application's (OnGetColumnText). }
  TyShellBuiltInColumns = 4;

type
  { The kind buckets a file/folder is classified into. The ordinal doubles as the
    glyph index in the built-in image list AND as the canonical group order, so the
    two must stay in lockstep with the Names list built in BuildGlyphs. }
  TTyShellKind = (skFolder, skText, skImage, skSheet, skExecutable, skFile);

  { #445. The text of one cell of the list: AText arrives holding what the list shows there
    itself -- the name, size, type or date in the four columns it makes, '' in a column an
    application added -- and the handler may replace it. AColumn is the column's index in
    Header.Columns. }
  TTyShellColumnTextEvent = procedure(Sender: TObject; const AEntry: TTyFsEntry;
    AColumn: Integer; var AText: string) of object;

  { The seam a shell TREE exposes to its companion list.

    Declared here rather than in tyControls.ShellTreeView purely so the two
    controls can point at each other: Pascal has no mutual interface-section uses,
    and LCL sidesteps the problem by putting both classes in one unit with forward
    declarations. tyControls.ShellTreeView already uses THIS unit (its
    ShellListView property needs the list's type), so the seam has to travel in
    this direction. Its one direct descendant is TTyCustomShellTreeView, which the
    library's TTyShellTreeView and a third party's shell tree both derive from;
    derive from that, not from the seam, which is never registered on the palette.

    The methods are protected: TTyShellListView is declared in the same unit and
    can therefore reach them, while application code cannot mistake them for the
    tree's public API (Directory / SelectPath / UpdateView are that). }
  TTyShellTreeLink = class(TTyCustomTreeView)
  protected
    { Move the tree's selection to APath. Must not push back to the list. }
    procedure ShellLinkSelect(const APath: string); virtual; abstract;
    { Re-read the tree, or just the AStartDir subtree. }
    procedure ShellLinkUpdate(const AStartDir: string); virtual; abstract;
    { #445. Puts AEditing / ANewText in the tree's own OnEditing / OnNewText slots. A shell
      tree redeclares those two names for the application's handlers and keeps its own in
      the base's slots; past the redeclaration they can only be reached from here, where
      the inherited names still mean the base's. }
    procedure SetBaseEditHandlers(AEditing: TTyTreeEditingEvent;
      ANewText: TTyTreeNewTextEvent);
  end;

  { ===================================================================
    TTyShellListView
    =================================================================== }
  TTyCustomShellListView = class(TTyCustomListView)
  private
    FDirectory:    string;
    FEntries:      TTyFsEntryArray;      { the ONLY backing store; item index == subscript }
    FMask:         string;               { current file filter, default '*' }
    FMaskCase:     TTyMaskCaseSensitivity;
    FObjectTypes:  TTyFsObjectTypes;     { default [fotFolders, fotFiles] }
    FFoldersFirst: Boolean;              { default True }
    FShowHidden:   Boolean;              { mirror of the fotHidden bit in FObjectTypes }
    FGroupByKind:  Boolean;
    FAutoSizeCols: Boolean;
    FColWeights:   array of Integer;     { the authored proportions AutoSizeColumns scales }
    FUseBuiltIn:   Boolean;
    FIcons:        TTyImageCollection;   { owned; the kind-glyph masters (freed in destructor) }
    FImages:       TTyVirtualImageList;  { owned; exposes FIcons as Small/LargeImages }
    FGroupTypes:   TStringList;   { distinct TypeName -> group index (= list position). Grouping
                                    is BY TYPE (matching the Type column), not by the coarser kind
                                    bucket that drives the glyphs -- so a .txt and a .md, which the
                                    Type column shows as different, are different groups too. }
    FOnFileActivate: TTyListItemEvent;
    FOnDirectoryChange: TNotifyEvent;
    FOnAddItem: TTyFsAddItemEvent;
    FOnGetColumnText: TTyShellColumnTextEvent;
    { #445: the attributes of FileType that ObjectTypes does not already hold (all but
      ftHidden and ftDirectory, which are views of fotHidden and fotFolders). }
    FFileAttrs:    TTyFsFileType;
    { #446: the system's pictures, beside the kind glyphs in FIcons / FImages. }
    FUseSystemIcons: Boolean;
    FSysPictures:  TTyShellSystemPictures;   { owned; made the first time it is needed }
    FSysIcon:      array of Integer;         { per entry: its system picture, -1 none }
    { #448: AutoRefresh's watcher, owned; nil while AutoRefresh is off. }
    FAutoRefresh:  Boolean;
    FNotifier:     TTyShellChangeNotifier;
    FAutoContextMenus: Boolean;              { #447 }
    FShellTreeView: TTyShellTreeLink;
    { >0 while this control is pushing a change INTO its companion tree. The tree
      pushes back on selection, so without it the pair would recurse forever --
      LCL guards the same cascade with FLockUpdate (shellctrls.pas:2003-2011). }
    FLinkLock: Integer;

    procedure BuildColumns;
    procedure BuildGlyphs;
    { The one real directory read: fills FEntries then ItemsChanged. Self-guards the
      streaming / designer states so it never touches disk mid-stream or in the IDE. }
    procedure ReloadEntries;
    { Drop the entries OnAddItem vetoed. A separate pass rather than a callback threaded
      through TyFsReadDirectory: the model unit stays a pure enumerator, and the veto sees
      the fully decoded entry (IsDir / IsHidden / TypeName) instead of a raw TSearchRec. }
    procedure ApplyAddItemVeto;
    { #445: drop the entries FileType does not keep (nothing to do while it holds ftNormal). }
    procedure ApplyFileTypeFilter;
    function  GetFileType: TTyFsFileType;
    procedure SetFileType(AValue: TTyFsFileType);
    { #446: FSysIcon for the current FEntries (all -1 while UseSystemIcons is off). }
    procedure MapSystemIcons;
    procedure SetUseSystemIcons(AValue: Boolean);
    { #448: point the watcher at Directory, or drop it when there is nothing to watch. }
    procedure WatchDirectory;
    procedure SetAutoRefresh(AValue: Boolean);
    procedure NotifierChange(Sender: TObject; const AChanges: TTyShellChanges);
    procedure RebuildKindGroups;
    { Snapshot / re-apply the selection BY PATH across a re-read (see UpdateView). }
    function  SnapshotSelectedPaths(out AFocused: string): TStringList;
    procedure RestoreSelectedPaths(APaths: TStringList; const AFocused: string);
    procedure CaptureColumnWeights;
    procedure ApplyAutoSizeColumns;
    procedure ShellCompare(AIndex1, AIndex2, AColumn: Integer;
      var ACompare: Integer);
    procedure ShellActivate(AIndex: Integer);
    procedure SetMask(const AValue: string);
    procedure SetMaskCaseSensitivity(AValue: TTyMaskCaseSensitivity);
    procedure SetObjectTypes(AValue: TTyFsObjectTypes);
    procedure SetShowHidden(AValue: Boolean);
    procedure SetFoldersFirst(AValue: Boolean);
    procedure SetGroupByKind(AValue: Boolean);
    procedure SetAutoSizeColumns(AValue: Boolean);
    procedure SetUseBuiltInIcons(AValue: Boolean);
    procedure SetShellTreeView(AValue: TTyShellTreeLink);
    { Push the current directory into the linked tree, guarded against the
      push-back it will provoke. }
    procedure PushToTree;
  protected
    procedure Resize; override;
    { Nils a link whose partner is being freed -- otherwise the next navigation
      walks a dead pointer. }
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { True while a partner control is driving this one, so a push must not bounce. }
    function  ShellLinkBusy: Boolean;
    { #448. The folder changed on disk (AutoRefresh): read it again -- UpdateView, which keeps
      the selection on the same files and the scroll position. Virtual: a descendant can look
      at what changed and do less. }
    procedure FolderChanged(const AChanges: TTyShellChanges); virtual;
    { #447: with AutoContextMenus, a right-click on an entry shows Explorer's menu for the
      selection (the application's OnContextPopup is asked first and may take it). }
    procedure DoContextPopup(MousePos: TPoint; var Handled: Boolean); override;
    { #447: whether the Explorer menu of entry AIndex offers Rename -- only when the list can
      rename it in place (ReadOnly False). }
    function ContextMenuCanRename(AIndex: Integer): Boolean; virtual;
    { The shell's ordering and activation, as overrides of the base virtuals. }
    function  CompareItems(AItemA, AItemB: Integer): Integer; override;
    procedure DoItemActivate(AIndex: Integer); override;
    function  ItemActivates(AIndex: Integer): Boolean; override;
    { The five inherited data accessors, all backed by FEntries -- never disk. }
    function GetItemCount: Integer; override;
    function GetItemText(AIndex, AColumn: Integer): string; override;
    function GetItemImageIndex(AIndex, AColumn: Integer): Integer; override;
    function GetItemGroup(AItemIndex: Integer): Integer; override;
    { The F2-rename seam: OwnerData's base default writes nowhere, so override it to
      rename on disk. Abandons on a blank / unchanged / path-bearing name. }
    procedure CommitEdit(AIndex: Integer; const AText: string); override;
    { The rename itself, once the name is checked and free: RenameFileUTF8. Virtual so a
      descendant can rename another way (through the shell, with undo) -- and a test can see
      whether it was reached. }
    function RenameOnDisk(const AOldPath, ANewPath: string): Boolean; virtual;
    procedure Loaded; override;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property SortColumn default 0;
    { #192: OwnerData, ItemCount, Items and the owner-data hooks -- the view lists the folder
      itself. 4.0 does not publish them; a value a form saved by 3.x holds is read past. }
    procedure DefineProperties(Filer: TFiler); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { Read APath from disk into FEntries and refresh (re-sorts under AutoSort). }
    procedure LoadDirectory(const APath: string);
    { Re-read the current directory from disk, KEEPING the selection on the same files.

      BREAKING: this used to be called Refresh, with `reintroduce` hiding TControl.Refresh.
      Refresh means "repaint now" (Invalidate + Update) on every other control in the LCL
      and in this library, so a shell list was the one control where a routine repaint call
      hit the filesystem -- and a caller who wanted a repaint had no way to ask for one.
      UpdateView is LCL's own name for the re-enumerate, and Refresh now means what it
      means everywhere else.

      The selection is re-applied BY PATH. It used to survive as a row INDEX, because
      ItemsChanged only resizes the selection array, so a file created or deleted above the
      selected row silently moved the highlight onto a different file -- the dialog then
      returned a name the user never picked. LCL restores by caption (shellctrls.pas:1996-
      1999); by path is the same idea and also correct when a rename is what changed. A
      selected file that is GONE simply loses its selection rather than sliding onto a
      survivor. }
    procedure UpdateView;
    { The focused entry's FullPath, or '' when nothing is focused. }
    function  SelectedFile: string;
    { The FullPath of the entry at ITEM index AIndex, or '' when out of range. }
    function  FileAt(AIndex: Integer): string;
    { The raw backing array, read-only -- a dialog reads the selected set from it. }
    property  Entries: TTyFsEntryArray read FEntries;
    { LCL's name for the listed directory (shellctrls.pas:300), same storage as
      Directory. PUBLIC and not published on purpose: two published names over one
      field would put the same path in every .lfm twice and give the Object
      Inspector two rows that overwrite each other. This exists so ported code that
      says `List.Root := Dir` compiles and means what it says. }
    property Root: string read FDirectory write LoadDirectory;
    { Setting Directory reads that path from disk (LoadDirectory). }
    property Directory: string read FDirectory write LoadDirectory;
    { The file filter (';'-separated masks). Changing it re-reads. }
    property Mask: string read FMask write SetMask;
    { How Mask is matched.

      DELIBERATE DEVIATION: LCL defaults to mcsPlatformDefault (shellctrls.pas:298),
      which is case-SENSITIVE on Linux. This library has always matched
      case-insensitively everywhere -- the file-dialog convention, and documented as
      such in tyControls.FileSystem -- so adopting LCL's default would silently
      re-filter every existing Unix host. The default stays mcsCaseInsensitive; what
      was missing, and is now here, is the ability to ASK for either of the others. }
    property MaskCaseSensitivity: TTyMaskCaseSensitivity
      read FMaskCase write SetMaskCaseSensitivity default mcsCaseInsensitive;
    { Which kinds of entry are listed. Changing it re-reads.

      DELIBERATE DEVIATION: LCL defaults to [otNonFolders] -- a files-only pane
      (shellctrls.pas:299). Ours has always shown both, and a file list that
      suddenly lost its folders would break every existing host, so the default
      stays [fotFolders, fotFiles]. This used to be a private field fixed in the
      constructor, so a files-only or folders-only pane was unconfigurable.
      fotHidden and ShowHidden are two views of one bit and stay in step. }
    property ObjectTypes: TTyFsObjectTypes read FObjectTypes write SetObjectTypes
      default [fotFolders, fotFiles];
    { #445. Which entries are listed by their file attributes -- LCL's and VCL's
      TFileListBox.FileType, the same set under the same names. With ftNormal every entry
      ObjectTypes lets through is listed; without it only those carrying at least one of the
      attributes named: [ftReadOnly] lists the read-only files alone.

      Two of the seven are views of ObjectTypes, as ShowHidden is: ftHidden IS fotHidden and
      ftDirectory IS fotFolders, read and written as one bit. So the default reads
      [ftNormal, ftDirectory] -- files and folders, as the list always showed -- and a ported
      [ftNormal] (VCL's default) lists the files alone, as it did there.

      One difference from VCL: a system file is listed like any other file. VCL's search
      skipped one unless ftSystem was in the set; the list has never left them out, and
      [ftSystem] still lists them alone. Changing it re-reads. }
    property FileType: TTyFsFileType read GetFileType write SetFileType
      default [ftNormal, ftDirectory];
    { Whether hidden entries are enumerated (toggles the fotHidden bit + re-reads). }
    property ShowHidden: Boolean read FShowHidden write SetShowHidden default False;
    { Redistribute the column widths across the client width on every resize.

      Widths are scaled from the proportions the columns were AUTHORED with (the
      constructor's 220/90/120/140, or whatever a designer left behind when the
      switch was turned on), so this fills the pane without inventing a layout of
      its own. Off leaves every width exactly as set. LCL: shellctrls.pas:296 +
      AdjustColWidths (1913-1945). }
    property AutoSizeColumns: Boolean read FAutoSizeCols write SetAutoSizeColumns
      default TyShellAutoSizeColumns;
    { Whether the control's own kind glyphs are used. Off detaches the built-in
      image lists and stops claiming an image index, which is how a compact
      text-only pane is asked for (LCL: shellctrls.pas:302). An app that assigns
      its own SmallImages/LargeImages keeps them either way -- turning this back on
      only re-attaches the built-in list. }
    property UseBuiltInIcons: Boolean read FUseBuiltIn write SetUseBuiltInIcons
      default TyShellUseBuiltInIcons;
    { #446. Show the system's own pictures of files and folders -- Explorer's on Windows,
      the Finder's on macOS -- instead of the library's kind glyphs. Linux and the other
      platforms keep the library's, as does any entry the system has no picture for.

      Off by default, and that is the library's look on purpose: the kind glyphs are drawn to
      sit in every theme and skin alike, and a form keeps looking as it did. Turn it on for an
      application that wants to look like the system's file manager.

      The system is asked once per KIND of entry -- per extension, and once for folders --
      and the answer is kept for the whole program; a file's own picture (an .exe's icon) is
      not looked up. Each picture comes at every size the system draws, so the list takes the
      one that fits its icon size and the screen's scaling. UseBuiltInIcons False still means
      no pictures at all. }
    property UseSystemIcons: Boolean read FUseSystemIcons write SetUseSystemIcons
      default False;
    { #448. Read the folder again by itself when something in it changes on disk -- a file
      made, deleted, renamed, written -- as VCL's AutoRefresh does. The selection stays on
      the same files and the scroll position stays put. A TTyShellChangeNotifier watches
      Directory (not the folders under it) and hands over its changes on the main thread,
      gathered for a tenth of a second, so a copy of many files is one re-read.

      Off by default, as VCL's: it keeps a thread per list and the folder's handle open, and
      a form that never asked for either should not get them. Never in the designer. On
      Windows, while it watches, no folder above Directory can be renamed or moved.
      Windows and Linux say which entries changed; macOS only that the folder did -- the
      list reads it again either way. }
    property AutoRefresh: Boolean read FAutoRefresh write SetAutoRefresh default False;
    { #448. The watcher AutoRefresh uses -- to read Watching, or to tune NotifyFilters or
      Latency. nil while AutoRefresh is off. Owned by the list. }
    property ChangeNotifier: TTyShellChangeNotifier read FNotifier;
    { #447. A right-click on a file or folder shows Explorer's own context menu for the
      selection -- Open, Open with, Send to, Cut, Copy, Delete, Properties, and what the
      installed shell extensions add -- and carries out what is picked; its Rename is the
      list's own rename in place (F2). A right-click on empty space shows PopupMenu as
      before. VCL's AutoContextMenus, under its name.

      WINDOWS ONLY: elsewhere there is no such menu and this does nothing. Off by default --
      VCL's is on, but a list on an existing form keeps showing its own PopupMenu. The list
      reads its folder again after a command, since most of them change it. }
    property AutoContextMenus: Boolean read FAutoContextMenus write FAutoContextMenus
      default False;
    { Whether folders sort ahead of files in BOTH directions. }
    property FoldersFirst: Boolean read FFoldersFirst write SetFoldersFirst default TyShellFoldersFirst;
    { Partition the view into one collapsible band per kind present. Off by default. }
    property GroupByKind: Boolean read FGroupByKind write SetGroupByKind default False;
    { Fires on Enter / double-click over a FILE (folders navigate instead). }
    property OnFileActivate: TTyListItemEvent read FOnFileActivate write FOnFileActivate;
    { Fires after LoadDirectory (re)loads a directory -- the seam a host uses to keep a
      path box / companion tree in sync when the list navigates into a folder itself. }
    property OnDirectoryChange: TNotifyEvent read FOnDirectoryChange write FOnDirectoryChange;
    { Per-entry veto, raised once for every entry the enumeration produced: set
      ACanAdd False to drop it. The only filters before this were Mask (files, by
      name), ShowHidden and ObjectTypes, so filtering by size, date, attribute or an
      app blocklist had no seam at all -- Entries is read-only and is the sole
      backing store. LCL: shellctrls.pas:303. }
    property OnAddItem: TTyFsAddItemEvent read FOnAddItem write FOnAddItem;
    { #445. The text of a cell, asked each time the list shows one -- the way an application
      fills columns of its own. Add the columns to Header.Columns (in the Object Inspector or
      in code) and answer here for them; a column the list does not make shows '' until this
      says otherwise. It is asked for the list's own four columns too, with their text already
      in AText, so a date or size can be written another way.

      Why an event and not LCL's OnFileAdded (which hands over each new TListItem to fill its
      SubItems): this list holds no items -- it is an owner-data view of Entries -- so there is
      nothing to fill once; the cell is asked for when it is drawn, as any owner-data list asks.
      Keep the handler cheap: it runs on every paint of every visible row.

      Sorting by an added column orders by the text this gives (case-insensitively, folders
      still first); an order of another kind is OnCompare's. }
    property OnGetColumnText: TTyShellColumnTextEvent read FOnGetColumnText
      write FOnGetColumnText;
    { A companion shell tree, assignable in the Object Inspector: diving into a
      folder here moves the tree to it. Without it the pair could not be connected
      in the designer at all and the app had to hand-write the OnDirectoryChange
      glue. LCL: shellctrls.pas:301, cascaded from UpdateView (2003-2011).

      The declared type is the abstract seam, not TTyShellTreeView, because the two
      units cannot both name each other's class -- see TTyShellTreeLink. The Object
      Inspector still offers every shell tree on the form: the library's and a third
      party's TTyCustomShellTreeView descendants all descend from the seam. }
    property ShellTreeView: TTyShellTreeLink read FShellTreeView write SetShellTreeView;
    { #108: the value the constructor sets, so the designer can store the other ones. }
    property OwnerData default True;
  end;

  { TTyShellListView publishes TTyCustomShellListView's properties; everything lives in TTyCustomShellListView. }
  TTyShellListView = class(TTyCustomShellListView)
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
    property ViewStyle;
    property RowHeight;
    property Header;
    property ShowColumnHeaders;
    property GridLines;
    property RowSelect;
    property HotTrack;
    property MultiSelect;
    property SortColumn;
    property SortDirection;
    property SortKind;
    property AutoSort;
    property LargeImages;
    property SmallImages;
    property Checkboxes;
    property ReadOnly;
    property GroupView;
    property Groups;
    property ScrollBarAutoHide;
    property OnGetItemState;
    property OnCompare;
    property OnColumnClick;
    property OnItemActivate;
    property OnSelectItem;
    property OnChange;
    property OnChanging;
    property OnItemChecked;
    property OnInsert;
    property OnDeletion;
    property OnEditing;
    property OnEdited;
    property OnGroupCollapsed;
    property Align;
    property Anchors;
    property Directory;
    property Mask;
    property MaskCaseSensitivity;
    property ObjectTypes;
    property ShowHidden;
    property AutoSizeColumns;
    property UseBuiltInIcons;
    property FoldersFirst;
    property GroupByKind;
    property OnFileActivate;
    property OnDirectoryChange;
    property OnAddItem;
    property ShellTreeView;
    property FileType;
    property OnGetColumnText;
    property UseSystemIcons;
    property AutoRefresh;
    property AutoContextMenus;
    property OwnerDraw;
    property OnDrawItem;
    property OnCustomDraw;
    property OnCustomDrawItem;
    property OnCustomDrawSubItem;
    property OnAdvancedCustomDraw;
    property OnAdvancedCustomDrawItem;
    property OnAdvancedCustomDrawSubItem;
    property StateImages;
    property OnGetItemStateIndex;
    property OnGetItemOverlayIndex;
    property OnGetItemIndent;
    property HideSelection;
    property TileSubLineCount;
    property GroupHeaderImages;
    property OnInfoTip;
    property OnColumnRightClick;
  end;

{ bytes -> '512 B' / '1.2 KB' / '3.4 MB' / ... . Pure and exported: the unit words come
  from the resourcestring table, and a test that cannot call this cannot prove they are
  actually used rather than merely declared. }
function TyFormatFileSize(ABytes: Int64): string;

implementation

uses
  tyControls.Types, tyControls.ShellSystem;

{ ---------------------------------------------------------------------------
  Local helpers -- size formatter + kind classification
  --------------------------------------------------------------------------- }

{ One-decimal scaled size, locale-independent (built by hand rather than via
  FormatFloat so the decimal separator is always '.'). }
function TyFmtScaled(AValue, AUnit: Int64; const ASuffix: string): string;
var
  whole, frac: Int64;
begin
  whole := AValue div AUnit;
  frac  := ((AValue mod AUnit) * 10) div AUnit;   { one decimal, truncated }
  Result := IntToStr(whole) + '.' + IntToStr(frac) + ' ' + ASuffix;
end;

{ bytes -> '512 B' / '1.2 KB' / '3.4 MB' / ... . LazFileUtils has no FormatFileSize,
  so this is the unit's tiny local formatter. }
function TyFormatFileSize(ABytes: Int64): string;
const
  KB = Int64(1024);
  MB = KB * 1024;
  GB = MB * 1024;
  TB = GB * 1024;
begin
  { The unit words are USER-FACING TEXT and were hard-coded English, so a Chinese or
    German build showed '1.2 KB' in a column of otherwise translated headers. LCL renders
    this column through LCLStrConsts for the same reason. }
  if ABytes < 0 then ABytes := 0;
  if ABytes < KB then Result := IntToStr(ABytes) + ' ' + rsTyFileSizeBytes
  else if ABytes < MB then Result := TyFmtScaled(ABytes, KB, rsTyFileSizeKB)
  else if ABytes < GB then Result := TyFmtScaled(ABytes, MB, rsTyFileSizeMB)
  else if ABytes < TB then Result := TyFmtScaled(ABytes, GB, rsTyFileSizeGB)
  else                     Result := TyFmtScaled(ABytes, TB, rsTyFileSizeTB);
end;

{ True when AExt (lowercase, no leading dot) is in AList (space-separated, lowercase). }
function TyExtInList(const AExt, AList: string): Boolean;
begin
  Result := (AExt <> '') and (Pos(' ' + AExt + ' ', ' ' + AList + ' ') > 0);
end;

const
  { Extension buckets. Deliberately modest and cross-platform; anything unmatched is
    a generic file (skFile). Scripts/binaries live under skExecutable, not skText. }
  TextExts  = 'txt md markdown log ini cfg conf xml json yaml yml csv tsv rtf tex ' +
              'pas pp inc lpr lfm dpr c h cpp hpp cc py js ts html htm css sql';
  ImageExts = 'png jpg jpeg gif bmp ico svg webp tif tiff heic';
  SheetExts = 'xls xlsx xlsm xlsb ods numbers';
  ExecExts  = 'exe msi com bat cmd ps1 sh app dll so dylib bin run';

function TyShellKindOf(const AEntry: TTyFsEntry): TTyShellKind;
var
  ext: string;
begin
  if AEntry.IsDir then Exit(skFolder);
  ext := LowerCase(ExtractFileExt(AEntry.Name));
  if (ext <> '') and (ext[1] = '.') then Delete(ext, 1, 1);
  if      TyExtInList(ext, TextExts)  then Result := skText
  else if TyExtInList(ext, ImageExts) then Result := skImage
  else if TyExtInList(ext, SheetExts) then Result := skSheet
  else if TyExtInList(ext, ExecExts)  then Result := skExecutable
  else                                     Result := skFile;
end;

{ Column index -> the raw field its sort keys on. Getting this map wrong (or dropping
  it) is the silent mis-sort the spec warns about. }
function TyColumnSortKey(AColumn: Integer): TTyFsSortKey;
begin
  case AColumn of
    1: Result := fskSize;
    2: Result := fskType;
    3: Result := fskModified;
  else
    Result := fskName;      { column 0, and any stray index }
  end;
end;

{ TTyShellTreeLink }

procedure TTyShellTreeLink.SetBaseEditHandlers(AEditing: TTyTreeEditingEvent;
  ANewText: TTyTreeNewTextEvent);
begin
  OnEditing := AEditing;
  OnNewText := ANewText;
end;

{ ---------------------------------------------------------------------------
  Lifecycle
  --------------------------------------------------------------------------- }

procedure TTyCustomShellListView.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  TyDefineRetiredProperties(Filer, ['OwnerData', 'ItemCount', 'Items',
    'OnGetItemText', 'OnGetItemImage', 'OnGetItemGroup']);
end;

constructor TTyCustomShellListView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FMask         := TyShellAllFilesMask;
  FMaskCase     := mcsCaseInsensitive;
  FShowHidden   := False;
  FObjectTypes  := [fotFolders, fotFiles];
  FFileAttrs    := [ftNormal];
  FFoldersFirst := TyShellFoldersFirst;
  FGroupByKind  := False;
  FAutoSizeCols := TyShellAutoSizeColumns;
  FUseBuiltIn   := TyShellUseBuiltInIcons;
  SetLength(FEntries, 0);
  FGroupTypes := TStringList.Create;

  OwnerData := True;

  BuildColumns;
  CaptureColumnWeights;
  Header.Options := [hoVisible, hoColumnResize, hoShowSortGlyphs, hoHeaderClickAutoSort];

  { Sorting and activation are OVERRIDES now (CompareItems / DoItemActivate), not handlers
    wired to the published OnCompare / OnItemActivate slots. Claiming those slots meant an
    application that assigned either one silently replaced the shell behaviour -- the list
    stopped sorting folders first, or stopped navigating on double-click -- with nothing to
    indicate the two uses were fighting over one slot. }

  BuildGlyphs;

  { Default to a name-ascending view. TyFsReadDirectory returns entries in raw FS order,
    which is not a sensible default for a file list; the plan's constructor list did not
    pin this, so we choose Name/ascending (documented as a deviation). }
  SortColumn    := 0;
  SortDirection := sdAscending;
end;

destructor TTyCustomShellListView.Destroy;
begin
  { FImages/FIcons are created with no owner (see BuildGlyphs) so we free them. Freeing
    FImages fires its FreeNotification, which nils the inherited Small/LargeImages refs. }
  FreeAndNil(FNotifier);   { stops its thread before anything it reports to goes }
  FSysPictures.Free;   { borrows FIcons / FImages.Names: goes first }
  FImages.Free;
  FIcons.Free;
  FGroupTypes.Free;
  inherited Destroy;
end;

procedure TTyCustomShellListView.BuildColumns;

  procedure AddCol(const AText: string; AWidth: Integer; AAlign: TAlignment);
  var
    c: TTyColumn;
  begin
    c := Header.Columns.Add as TTyColumn;
    c.Text      := AText;
    c.Width     := AWidth;
    c.Alignment := AAlign;
  end;

begin
  { These are the AUTHORED proportions AutoSizeColumns scales across the pane (not fixed
    widths): Name is weighted to take the bulk so a wide pane -- e.g. the widened file
    dialog -- grows the Name column rather than leaving Size/Type/Modified looking empty. }
  { #249: the headers are the catalogue's words, read when the list is built. They were
    literals, so a translated application kept this row in English. A column's Text is the
    application's to change afterwards, as it always was. }
  AddCol(rsFdColName,     320, taLeftJustify);
  AddCol(rsFdColSize,      90, taRightJustify);
  AddCol(rsFdColType,     110, taLeftJustify);
  AddCol(rsFdColModified, 150, taLeftJustify);
end;

{ Build a small set of BGRA kind glyphs at a 128px master (downsampling stays crisp;
  see the icon-cache lesson) and expose them as the Small + Large image lists.

  THEME EXEMPTION (deliberate, documented, and consistent with examples/classic/listview): these
  glyphs use a FIXED tasteful palette rather than theme tokens. They are CONTENT (file
  kinds), not control chrome, and the constructor runs before the Controller/theme is
  resolved -- theming them would introduce a "no theme at construct time + rebuild on
  theme change" complexity that is not worth it for what is really content. An app can
  override the whole set via SmallImages/LargeImages. }
procedure TTyCustomShellListView.BuildGlyphs;
const
  G = 128;   { master edge, px }

  function Shade(const C: TBGRAPixel; AFactor: Single): TBGRAPixel;
  begin
    Result := BGRA(Round(C.red * AFactor), Round(C.green * AFactor),
                   Round(C.blue * AFactor), C.alpha);
  end;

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

  { A page with a folded top-right corner; AKind selects the content overlay:
    0 blank, 1 text lines, 2 image, 3 grid, 4 executable chevron. }
  procedure AddPage(const AName: string; ABody: TBGRAPixel; AKind: Integer);
  const
    L = 22; T = 8; R = 106; B = 120; Fold = 26;
  var
    bmp: TBGRABitmap;
    i, y: Integer;
  begin
    bmp := TBGRABitmap.Create(G, G, BGRAPixelTransparent);
    try
      bmp.FillPolyAntialias([PointF(L, T), PointF(R - Fold, T), PointF(R, T + Fold),
                             PointF(R, B), PointF(L, B)], ABody);
      bmp.FillPolyAntialias([PointF(R - Fold, T), PointF(R, T + Fold),
                             PointF(R - Fold, T + Fold)], Shade(ABody, 0.72));
      case AKind of
        1:  { text: a few lines }
          for i := 0 to 3 do
          begin
            y := 52 + i * 14;
            bmp.FillRectAntialias(36, y, 92 - i * 14, y + 6,
              BGRA(255, 255, 255, 200 - i * 30));
          end;
        2:  { image: a sun over two peaks }
          begin
            bmp.FillEllipseAntialias(50, 60, 9, 9, BGRA(255, 255, 255, 220));
            bmp.FillPolyAntialias([PointF(34, 104), PointF(60, 70), PointF(86, 104)],
              BGRA(255, 255, 255, 190));
            bmp.FillPolyAntialias([PointF(60, 104), PointF(78, 82), PointF(96, 104)],
              BGRA(255, 255, 255, 140));
          end;
        3:  { sheet: a small grid }
          begin
            bmp.FillRectAntialias(36, 50, 92, 100, BGRA(255, 255, 255, 60));
            for i := 0 to 2 do
              bmp.FillRectAntialias(36, 50 + i * 17, 92, 52 + i * 17, BGRA(255, 255, 255, 190));
            for i := 0 to 2 do
              bmp.FillRectAntialias(36 + i * 19, 50, 38 + i * 19, 100, BGRA(255, 255, 255, 190));
          end;
        4:  { executable: a terminal chevron '>_' }
          begin
            bmp.FillPolyAntialias([PointF(38, 58), PointF(58, 74), PointF(38, 90),
                                   PointF(38, 82), PointF(48, 74), PointF(38, 66)],
              BGRA(255, 255, 255, 210));
            bmp.FillRectAntialias(62, 84, 88, 90, BGRA(255, 255, 255, 210));
          end;
      end;
      FIcons.AddBitmap(AName, bmp);
    finally
      bmp.Free;
    end;
  end;

begin
  FIcons := TTyImageCollection.Create(nil);
  { Order MUST match Ord(TTyShellKind): folder, text, image, sheet, exec, file. }
  AddFolder('folder', BGRA(226, 176, 66));      // 0 skFolder
  AddPage('text',  BGRA(72, 128, 200), 1);      // 1 skText
  AddPage('image', BGRA(190, 96, 176), 2);      // 2 skImage
  AddPage('sheet', BGRA(72, 160, 100), 3);      // 3 skSheet
  AddPage('exec',  BGRA(120, 128, 140), 4);     // 4 skExecutable
  AddPage('file',  BGRA(150, 156, 164), 0);     // 5 skFile (blank page)

  FImages := TTyVirtualImageList.Create(nil);
  FImages.Collection := FIcons;
  FImages.Names.Text := 'folder' + LineEnding + 'text'  + LineEnding +
                        'image'  + LineEnding + 'sheet' + LineEnding +
                        'exec'   + LineEnding + 'file';

  { One list serves both sizes: the collection scales + caches per requested size. }
  SmallImages := FImages;
  LargeImages := FImages;
end;

procedure TTyCustomShellListView.Loaded;
begin
  inherited Loaded;
  { Do the deferred initial read now that every streamed property is in place. }
  ReloadEntries;
  WatchDirectory;   { #448: AutoRefresh read from the form starts watching now }
  { #165: a linked tree opens on this folder, as a load from code would have it -- the pair
    came up out of step. }
  PushToTree;
end;

{ ---------------------------------------------------------------------------
  Directory intake
  --------------------------------------------------------------------------- }

procedure TTyCustomShellListView.ReloadEntries;
begin
  { Never touch disk mid-stream (properties arrive in arbitrary order -> Loaded does the
    one real read) or in the IDE designer. At runtime neither flag is set, so a code
    LoadDirectory / property write reads immediately. }
  if ComponentState * [csLoading, csDesigning] <> [] then Exit;
  FEntries := TyFsReadDirectory(FDirectory, FMask, FObjectTypes,
                                TyFsMaskCaseSensitive(FMaskCase));
  ApplyFileTypeFilter;
  ApplyAddItemVeto;
  MapSystemIcons;
  { Grouped view: the set of present kinds may have changed, so rebuild the group
    collection + kind->group map BEFORE ItemsChanged rebuilds the (grouped) order. }
  if FGroupByKind then
    RebuildKindGroups;
  ItemsChanged;   { inherited: resizes order/rank/selection, re-sorts under AutoSort }
end;

procedure TTyCustomShellListView.ApplyAddItemVeto;
var
  i, n: Integer;
  keep: TTyFsEntryArray;
  can: Boolean;
begin
  if not Assigned(FOnAddItem) then Exit;   { the common case pays nothing }
  SetLength(keep, Length(FEntries));
  n := 0;
  for i := 0 to High(FEntries) do
  begin
    can := True;
    FOnAddItem(Self, FDirectory, FEntries[i], can);
    if can then
    begin
      keep[n] := FEntries[i];
      Inc(n);
    end;
  end;
  SetLength(keep, n);
  FEntries := keep;
end;

procedure TTyCustomShellListView.ApplyFileTypeFilter;
var
  i, n: Integer;
  ft: TTyFsFileType;
begin
  if ftNormal in FFileAttrs then Exit;   { the default keeps everything: nothing to pay }
  ft := GetFileType;
  n := 0;
  for i := 0 to High(FEntries) do
    if TyFsFileTypeKeeps(FEntries[i], ft) then
    begin
      if n <> i then FEntries[n] := FEntries[i];
      Inc(n);
    end;
  SetLength(FEntries, n);
end;

function TTyCustomShellListView.GetFileType: TTyFsFileType;
begin
  Result := FFileAttrs;
  if fotHidden in FObjectTypes then Include(Result, ftHidden);
  if fotFolders in FObjectTypes then Include(Result, ftDirectory);
end;

procedure TTyCustomShellListView.SetFileType(AValue: TTyFsFileType);
var
  types: TTyFsObjectTypes;
  attrs: TTyFsFileType;
begin
  types := FObjectTypes;
  if ftHidden in AValue then Include(types, fotHidden) else Exclude(types, fotHidden);
  if ftDirectory in AValue then Include(types, fotFolders) else Exclude(types, fotFolders);
  attrs := AValue - [ftHidden, ftDirectory];
  if (types = FObjectTypes) and (attrs = FFileAttrs) then Exit;
  FFileAttrs := attrs;
  FObjectTypes := types;
  FShowHidden := fotHidden in FObjectTypes;   { the third view of the same bit }
  UpdateView;   { #141: see SetMask }
end;

{ The selected FILES, captured before a re-read frees the array they indexed.
  Returns a caller-owned list of FullPaths (sorted, so the restore is a binary
  search rather than a scan per row) and, separately, the focused one -- focus and
  selection are different things and both have to come back. }
function TTyCustomShellListView.SnapshotSelectedPaths(out AFocused: string): TStringList;
var
  i: Integer;
begin
  AFocused := SelectedFile;
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  { CompareFilenames is the OS case rule; a sorted TStringList compares with its own,
    so keep it case-insensitive on the hosts where filenames are. }
  Result.CaseSensitive := FilenamesCaseSensitive;
  for i := 0 to High(FEntries) do
    if Selected[i] then
      Result.Add(FEntries[i].FullPath);
end;

procedure TTyCustomShellListView.RestoreSelectedPaths(APaths: TStringList;
  const AFocused: string);
var
  i, focusRow: Integer;
begin
  focusRow := -1;
  if AFocused <> '' then
    for i := 0 to High(FEntries) do
      if SameFileName(FEntries[i].FullPath, AFocused) then
      begin
        focusRow := i;
        Break;
      end;

  ClearSelection;
  { FOCUS FIRST, THEN THE BITS. SetItemIndex re-establishes a SINGLE selection, so
    writing it after the bits collapses a restored multi-selection back to one row --
    which is exactly what this method exists to prevent.
    -1 when the focused file is gone: that is the answer, not a fallback. Leaving the
    focus where it was would report a file the user never picked. }
  ItemIndex := focusRow;
  for i := 0 to High(FEntries) do
    if APaths.IndexOf(FEntries[i].FullPath) >= 0 then
      Selected[i] := True;
end;

procedure TTyCustomShellListView.LoadDirectory(const APath: string);
begin
  FDirectory := APath;
  ReloadEntries;
  WatchDirectory;   { #448 }
  { Entering a directory starts with NOTHING selected. ItemsChanged only resizes the
    selection arrays, so without this the focus/selection would linger at the position
    of the just-double-clicked folder and auto-pick the same-row item in the new dir.
    (Refresh re-reads the same dir via ReloadEntries directly, so it keeps its selection.) }
  ClearSelection;
  ItemIndex := -1;
  { One sync point for consumers: fires whether the load came from a property write,
    a tree-driven LoadDirectory, or the user diving into a folder (ShellActivate).
    A file dialog keeps its path box / tree in step from here. }
  if Assigned(FOnDirectoryChange) then
    FOnDirectoryChange(Self);
  { ...and the designer-wired companion tree, which needs no glue at all. }
  PushToTree;
end;

procedure TTyCustomShellListView.PushToTree;
begin
  if (FShellTreeView = nil) or (FLinkLock > 0) then Exit;
  if FDirectory = '' then Exit;
  if ComponentState * [csLoading, csDesigning] <> [] then Exit;
  Inc(FLinkLock);
  try
    FShellTreeView.ShellLinkSelect(FDirectory);
  finally
    Dec(FLinkLock);
  end;
end;

function TTyCustomShellListView.ShellLinkBusy: Boolean;
begin
  Result := FLinkLock > 0;
end;

procedure TTyCustomShellListView.SetShellTreeView(AValue: TTyShellTreeLink);
begin
  if FShellTreeView = AValue then Exit;
  FShellTreeView := AValue;
  { So Notification fires even when the partner has a different owner. }
  if AValue <> nil then
    AValue.FreeNotification(Self);
end;

procedure TTyCustomShellListView.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FShellTreeView) then
    FShellTreeView := nil;
end;

procedure TTyCustomShellListView.UpdateView;
var
  paths: TStringList;
  focusPath: string;   { not `focused`: TWinControl.Focused is already that name }
begin
  paths := SnapshotSelectedPaths(focusPath);
  try
    ReloadEntries;
    RestoreSelectedPaths(paths, focusPath);
  finally
    paths.Free;
  end;
end;

{ ---------------------------------------------------------------------------
  The five data accessors -- FEntries only, never disk
  --------------------------------------------------------------------------- }

function TTyCustomShellListView.GetItemCount: Integer;
begin
  { Called every paint / scroll / sort: it MUST stay O(1) and disk-free. }
  Result := Length(FEntries);
end;

function TTyCustomShellListView.GetItemText(AIndex, AColumn: Integer): string;
begin
  Result := '';
  if (AIndex < 0) or (AIndex > High(FEntries)) then Exit;
  case AColumn of
    0: Result := FEntries[AIndex].Name;
    1: if not FEntries[AIndex].IsDir then
         Result := TyFormatFileSize(FEntries[AIndex].Size);   { folders have no size }
    2: Result := FEntries[AIndex].TypeName;
    3: if FEntries[AIndex].Modified <> 0 then
         Result := FormatDateTime('yyyy-mm-dd hh:nn', FEntries[AIndex].Modified);
  end;
  { #445: the application's word, last -- its own columns, or a rewrite of the list's. }
  if Assigned(FOnGetColumnText) then
    FOnGetColumnText(Self, FEntries[AIndex], AColumn, Result);
end;

function TTyCustomShellListView.GetItemImageIndex(AIndex, AColumn: Integer): Integer;
begin
  { The kind glyph lives in the main column only; other columns carry no icon. }
  if AColumn > 0 then Exit(-1);
  { With the built-in icons off, claim no index at all. Detaching the image lists
    alone would not be enough: the row still reserves the glyph slot for whatever
    list is attached, so a text-only pane has to stop asking as well. }
  if not FUseBuiltIn then Exit(-1);
  if (AIndex < 0) or (AIndex > High(FEntries)) then Exit(-1);
  { #446: the system's picture where it gave one; the kind glyph where it did not. }
  if FUseSystemIcons and (AIndex <= High(FSysIcon)) and (FSysIcon[AIndex] >= 0) then
    Exit(FSysIcon[AIndex]);
  Result := Ord(TyShellKindOf(FEntries[AIndex]));
end;

procedure TTyCustomShellListView.MapSystemIcons;
var
  i: Integer;
begin
  SetLength(FSysIcon, Length(FEntries));
  for i := 0 to High(FSysIcon) do FSysIcon[i] := -1;
  { The platform's cost stays where it is wanted: off, or where the system has no pictures,
    nothing is asked and nothing made. }
  if not FUseSystemIcons or not TySystemIconsAvailable then Exit;
  if FSysPictures = nil then
    FSysPictures := TTyShellSystemPictures.Create(FIcons, FImages.Names);
  FSysPictures.BeginBatch;
  try
    for i := 0 to High(FEntries) do
      FSysIcon[i] := FSysPictures.IndexFor(FEntries[i].Name, FEntries[i].IsDir);
  finally
    FSysPictures.EndBatch;
  end;
end;

procedure TTyCustomShellListView.WatchDirectory;
begin
  if not FAutoRefresh or (FDirectory = '')
     or (ComponentState * [csLoading, csDesigning, csDestroying] <> []) then
  begin
    FreeAndNil(FNotifier);
    Exit;
  end;
  if FNotifier = nil then
  begin
    FNotifier := TTyShellChangeNotifier.Create(nil);
    FNotifier.Active := False;   { one start, below, with everything set }
    FNotifier.WatchSubTree := False;
    { What the list shows: names, and the size, date and attributes in its columns. }
    FNotifier.NotifyFilters := [nfFileNameChange, nfDirNameChange, nfAttributeChange,
      nfSizeChange, nfWriteChange];
    FNotifier.OnChange := @NotifierChange;
  end;
  FNotifier.Root := FDirectory;
  FNotifier.Active := True;
end;

procedure TTyCustomShellListView.SetAutoRefresh(AValue: Boolean);
begin
  if FAutoRefresh = AValue then Exit;
  FAutoRefresh := AValue;
  WatchDirectory;
end;

procedure TTyCustomShellListView.NotifierChange(Sender: TObject;
  const AChanges: TTyShellChanges);
begin
  FolderChanged(AChanges);
end;

procedure TTyCustomShellListView.FolderChanged(const AChanges: TTyShellChanges);
begin
  { UpdateView keeps the selection by path and leaves the scroll position alone, so the rows
    the user was looking at stay where they were. }
  UpdateView;
end;

function TTyCustomShellListView.ContextMenuCanRename(AIndex: Integer): Boolean;
begin
  Result := not ReadOnly and (AIndex >= 0) and (AIndex <= High(FEntries));
end;

procedure TTyCustomShellListView.DoContextPopup(MousePos: TPoint; var Handled: Boolean);
var
  idx, i, n: Integer;
  paths: array of string;
  pt: TPoint;
  verb: string;
begin
  inherited DoContextPopup(MousePos, Handled);
  if Handled or not FAutoContextMenus or not TyShellContextMenuAvailable then Exit;
  if not HandleAllocated then Exit;
  if (MousePos.X = -1) and (MousePos.Y = -1) then
  begin
    { From the keyboard (the menu key, Shift+F10): the focused entry. }
    idx := ItemIndex;
    pt := ClientToScreen(Point(0, 0));
  end
  else
  begin
    idx := GetItemAt(MousePos.X, MousePos.Y);
    pt := ClientToScreen(MousePos);
  end;
  if (idx < 0) or (idx > High(FEntries)) then Exit;   { empty space: PopupMenu, as before }
  { A right-click on an entry outside the selection makes it the selection, as Explorer's. }
  if not Selected[idx] then ItemIndex := idx;
  n := 0;
  SetLength(paths, Length(FEntries));
  for i := 0 to High(FEntries) do
    if Selected[i] then
    begin
      paths[n] := FEntries[i].FullPath;
      Inc(n);
    end;
  SetLength(paths, n);
  if n = 0 then Exit;
  if ContextMenuCanRename(idx) then
  begin
    if not TyShellContextMenuPopup(Handle, paths, pt, ['rename'], verb) then Exit;
  end
  else if not TyShellContextMenuPopup(Handle, paths, pt, [], verb) then Exit;
  Handled := True;
  if SameText(verb, 'rename') then
    BeginEdit(idx)
  else if verb <> '' then
    UpdateView;
end;

procedure TTyCustomShellListView.SetUseSystemIcons(AValue: Boolean);
begin
  if FUseSystemIcons = AValue then Exit;
  FUseSystemIcons := AValue;
  MapSystemIcons;   { the entries stay; only their pictures change }
  Invalidate;
end;

function TTyCustomShellListView.GetItemGroup(AItemIndex: Integer): Integer;
begin
  { Only consulted while GroupByKind is on; returns the group index of this entry's TYPE
    (its Type-column value), or -1 for the implicit bucket if the type has no group. }
  Result := -1;
  if not FGroupByKind then Exit;
  if (AItemIndex < 0) or (AItemIndex > High(FEntries)) then Exit;
  { The group of an entry is its Type-column value, looked up in the rebuilt group list. }
  Result := FGroupTypes.IndexOf(FEntries[AItemIndex].TypeName);
end;

{ ---------------------------------------------------------------------------
  F2 rename -> RenameFileUTF8
  --------------------------------------------------------------------------- }

function TTyCustomShellListView.RenameOnDisk(const AOldPath, ANewPath: string): Boolean;
begin
  Result := RenameFileUTF8(AOldPath, ANewPath);
end;

procedure TTyCustomShellListView.CommitEdit(AIndex: Integer; const AText: string);
var
  newPath, s: string;
  i: Integer;
begin
  { OwnerData's base default writes nowhere; this is where a rename actually lands, on disk.
    #165: OnEdited is asked first, as the base asks it -- the handler may rewrite the name,
    or blank it to abandon -- and a rename done is an OnChange(ctText); neither fired. }
  if (AIndex < 0) or (AIndex > High(FEntries)) then Exit;
  s := AText;
  if Assigned(OnEdited) then OnEdited(Self, AIndex, s);
  if s = '' then Exit;                                 { blank -> abandon }
  if s = FEntries[AIndex].Name then Exit;              { unchanged (case-sensitive, so a
                                                         case-only rename is allowed) }
  { A rename must stay a leaf name: reject anything carrying a path separator (it would
    move the file, or escape the directory). RenameFileUTF8 handles other illegal chars
    by failing, in which case we simply do not refresh. }
  if (Pos('/', s) > 0) or (Pos('\', s) > 0) then Exit;
  newPath := AppendPathDelim(FDirectory) + s;
  { A name already taken is refused here, on every platform: Windows refuses it anyway, but
    the POSIX rename of Linux and macOS replaces an existing file or empty folder silently. }
  if not TyFsRenameIsFree(FEntries[AIndex].FullPath, newPath) then Exit;
  if not RenameOnDisk(FEntries[AIndex].FullPath, newPath) then Exit;
    { UpdateView, not Refresh. This said Refresh, and when Refresh stopped being the
      re-read and went back to meaning "repaint" it silently became one: the file was
      renamed on disk and the row kept showing the old name until something else
      happened to re-enumerate. The rename test could not see it -- it called the
      re-read itself. }
  UpdateView;   { re-read; the row may move under the active sort }
  for i := 0 to High(FEntries) do
    if SameFileName(FEntries[i].FullPath, newPath) then
    begin
      DoChange(i, ctText);   { the row's index after the re-read }
      Break;
    end;
end;

{ ---------------------------------------------------------------------------
  Sort -- RAW values through TyFsCompareEntries
  --------------------------------------------------------------------------- }

{ Sort on the RAW values, never the display strings (the whole point of the adapter). }
function TTyCustomShellListView.CompareItems(AItemA, AItemB: Integer): Integer;
begin
  { An application handler wins: it is the caller's ordering, and the whole point of
    taking the event slot back from the constructor was that the app owns it. Without
    this the slot was published, assignable, and unreachable -- the exact defect the
    override was meant to remove, reintroduced one level down. }
  if Assigned(OnCompare) then
    Exit(inherited CompareItems(AItemA, AItemB));
  Result := 0;
  ShellCompare(AItemA, AItemB, SortColumn, Result);
  { The base's stable tie-break, which an override replaces and therefore has to redo:
    equal keys must fall back to item index or the merge sort is not stable and two
    same-named entries can swap places between sorts. }
  if Result = 0 then
    Result := AItemA - AItemB;
end;

{ A folder navigates; a file fires OnFileActivate. inherited last, so an application that
  also wants the raw OnItemActivate still gets it. }
procedure TTyCustomShellListView.DoItemActivate(AIndex: Integer);
begin
  ShellActivate(AIndex);
  inherited DoItemActivate(AIndex);
end;

function TTyCustomShellListView.ItemActivates(AIndex: Integer): Boolean;
begin
  { A folder opens; a file does something only with a handler. }
  Result := inherited ItemActivates(AIndex) or Assigned(FOnFileActivate)
    or ((AIndex >= 0) and (AIndex <= High(FEntries)) and FEntries[AIndex].IsDir);
end;

procedure TTyCustomShellListView.ShellCompare(AIndex1, AIndex2,
  AColumn: Integer; var ACompare: Integer);
var
  asc: Boolean;
begin
  if (AIndex1 < 0) or (AIndex1 > High(FEntries)) or
     (AIndex2 < 0) or (AIndex2 > High(FEntries)) then
  begin
    ACompare := 0;
    Exit;
  end;
  asc := SortDirection = sdAscending;
  { #445: a column the application added has no raw value of the list's own -- it orders
    by the text OnGetColumnText gives it, folders still first in both directions. }
  if AColumn > TyShellBuiltInColumns - 1 then
  begin
    if FFoldersFirst and (FEntries[AIndex1].IsDir <> FEntries[AIndex2].IsDir) then
    begin
      if FEntries[AIndex1].IsDir then ACompare := -1 else ACompare := 1;
      Exit;
    end;
    ACompare := CompareText(GetItemText(AIndex1, AColumn), GetItemText(AIndex2, AColumn));
    if not asc then ACompare := -ACompare;
    Exit;
  end;
  { TyFsCompareEntries already applies folders-first (immune to direction) AND the
    direction itself. }
  ACompare := TyFsCompareEntries(FEntries[AIndex1], FEntries[AIndex2],
                TyColumnSortKey(AColumn), asc, FFoldersFirst);
  { There used to be a pre-negation here, cancelling a flip the base applied to any
    OnCompare result on the assumption that a user handler is direction-agnostic. Ours is
    not -- TyFsCompareEntries honours the direction itself and its folders-first placement
    has to survive it. Now that this is reached through a CompareItems OVERRIDE there is no
    base flip to cancel, so the cancellation is gone with it. Leaving it in double-flipped
    descending: folders fell to the bottom and files came out ascending. }
end;

{ ---------------------------------------------------------------------------
  Activation -- folder navigates, file fires OnFileActivate
  --------------------------------------------------------------------------- }

procedure TTyCustomShellListView.ShellActivate(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(FEntries)) then Exit;
  if FEntries[AIndex].IsDir then
    LoadDirectory(FEntries[AIndex].FullPath)
  else if Assigned(FOnFileActivate) then
    FOnFileActivate(Self, AIndex);
end;

{ ---------------------------------------------------------------------------
  Grouping by kind
  --------------------------------------------------------------------------- }

{ Rebuild the inherited Groups collection to one band per kind PRESENT in FEntries (in
  canonical kind order) and record the kind->group-index map GetItemGroup reads. }
procedure TTyCustomShellListView.RebuildKindGroups;
var
  i, gi: Integer;
  fileTypes: TStringList;
  folderLabel: string;
begin
  { Groups are BY TYPE (the Type column's value), not by the coarse kind bucket that drives
    the glyphs: a .txt and a .md are shown as different types, so they group separately.
    Folders share one 'Folder' group, placed first; the remaining file types follow in
    alphabetical order so the group order is stable across re-sorts. }
  FGroupTypes.Clear;
  folderLabel := '';
  fileTypes := TStringList.Create;
  try
    fileTypes.Sorted := True;
    fileTypes.Duplicates := dupIgnore;
    for i := 0 to High(FEntries) do
      if FEntries[i].IsDir then
        folderLabel := FEntries[i].TypeName   { the shared 'Folder' label }
      else
        fileTypes.Add(FEntries[i].TypeName);

    if folderLabel <> '' then
      FGroupTypes.Add(folderLabel);           { group 0 }
    for i := 0 to fileTypes.Count - 1 do
      FGroupTypes.Add(fileTypes[i]);
  finally
    fileTypes.Free;
  end;

  Groups.Clear;
  for gi := 0 to FGroupTypes.Count - 1 do
    Groups.Add.Caption := FGroupTypes[gi];
end;

{ ---------------------------------------------------------------------------
  Public queries
  --------------------------------------------------------------------------- }

function TTyCustomShellListView.SelectedFile: string;
begin
  Result := FileAt(ItemIndex);
end;

function TTyCustomShellListView.FileAt(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex <= High(FEntries)) then
    Result := FEntries[AIndex].FullPath
  else
    Result := '';
end;

{ ---------------------------------------------------------------------------
  Setters
  --------------------------------------------------------------------------- }

procedure TTyCustomShellListView.SetMask(const AValue: string);
begin
  if FMask = AValue then Exit;
  FMask := AValue;
  { #141: UpdateView, not ReloadEntries -- the selection is kept by path. Kept by row, it moved
    onto another file, which an open dialog then returned on OK. }
  UpdateView;
end;

procedure TTyCustomShellListView.SetMaskCaseSensitivity(AValue: TTyMaskCaseSensitivity);
begin
  if FMaskCase = AValue then Exit;
  FMaskCase := AValue;
  { Two settings can mean the same thing on this host (mcsPlatformDefault is
    mcsCaseInsensitive on Windows), so re-read unconditionally rather than trying
    to be clever about when the effective rule actually changed. }
  UpdateView;   { #141: see SetMask }
end;

procedure TTyCustomShellListView.SetObjectTypes(AValue: TTyFsObjectTypes);
begin
  if FObjectTypes = AValue then Exit;
  FObjectTypes := AValue;
  { ShowHidden is a VIEW of the fotHidden bit, not a second copy of it: writing the
    set has to move it too, or the two properties disagree about the same state and
    a 'Show hidden' checkbox bound to ShowHidden reads back a lie. }
  FShowHidden := fotHidden in FObjectTypes;
  UpdateView;   { #141: see SetMask }
end;

procedure TTyCustomShellListView.SetShowHidden(AValue: Boolean);
begin
  if FShowHidden = AValue then Exit;
  FShowHidden := AValue;
  if AValue then
    Include(FObjectTypes, fotHidden)
  else
    Exclude(FObjectTypes, fotHidden);
  UpdateView;   { #141: see SetMask }
end;

procedure TTyCustomShellListView.SetAutoSizeColumns(AValue: Boolean);
begin
  if FAutoSizeCols = AValue then Exit;
  FAutoSizeCols := AValue;
  if AValue then
  begin
    { Adopt whatever proportions the columns carry RIGHT NOW as the ones to scale --
      a designer's widths, or a user's drag. Turning the switch on must not silently
      restore the constructor's ratios. }
    CaptureColumnWeights;
    ApplyAutoSizeColumns;
  end;
end;

procedure TTyCustomShellListView.SetUseBuiltInIcons(AValue: Boolean);
begin
  if FUseBuiltIn = AValue then Exit;
  FUseBuiltIn := AValue;
  if AValue then
  begin
    SmallImages := FImages;
    LargeImages := FImages;
  end
  else
  begin
    { Detach rather than free: the switch is a toggle, and FImages/FIcons stay owned
      by this control either way (the destructor frees them). }
    SmallImages := nil;
    LargeImages := nil;
  end;
  Invalidate;
end;

{ ---------------------------------------------------------------------------
  Column auto-size
  --------------------------------------------------------------------------- }

procedure TTyCustomShellListView.CaptureColumnWeights;
var
  i: Integer;
begin
  SetLength(FColWeights, Header.Columns.Count);
  for i := 0 to Header.Columns.Count - 1 do
    FColWeights[i] := Max(1, TTyColumn(Header.Columns.Items[i]).Width);
end;

procedure TTyCustomShellListView.ApplyAutoSizeColumns;
var
  i, n, sum, avail, used, w: Integer;
begin
  if not FAutoSizeCols then Exit;
  n := Header.Columns.Count;
  if n = 0 then Exit;
  { #445: a column was added or taken away (an application's own, in code or from a form
    file) -- the proportions are the columns' as they now stand. This used to give up on any
    count but the four it was made with, so one added column switched the fitting off. }
  if n <> Length(FColWeights) then CaptureColumnWeights;
  { A column's Width is LOGICAL px -- the list scales it where it lays the columns out --
    and the pane is device px. Shared out in device px, the columns were scaled a second
    time when they were used: at 175% the first column alone took most of the pane and the
    last two were pushed out of it. }
  { #165: the rows' width -- the vertical bar, when it shows, takes its own off the client. }
  avail := ClientWidth;
  if (VScrollBar <> nil) and VScrollBar.Visible then Dec(avail, VScrollBar.Width);
  avail := MulDiv(avail, 96, Font.PixelsPerInch);
  if avail <= 0 then Exit;      { not laid out yet -- the next Resize will do it }

  sum := 0;
  for i := 0 to n - 1 do
    Inc(sum, FColWeights[i]);
  if sum <= 0 then Exit;

  used := 0;
  for i := 0 to n - 2 do
  begin
    w := (avail * FColWeights[i]) div sum;
    TTyColumn(Header.Columns.Items[i]).Width := w;
    { Read the width BACK: TTyColumn.SetWidth clamps to [MinWidth, MaxWidth], so the
      remainder has to be computed from what the column actually took, not from what
      it was offered. }
    Inc(used, TTyColumn(Header.Columns.Items[i]).Width);
  end;
  { The last column absorbs the division remainder, so the row always ends exactly at
    the client edge instead of one or two pixels short. }
  TTyColumn(Header.Columns.Items[n - 1]).Width := avail - used;
end;

procedure TTyCustomShellListView.Resize;
begin
  inherited Resize;
  ApplyAutoSizeColumns;
end;

procedure TTyCustomShellListView.SetFoldersFirst(AValue: Boolean);
begin
  if FFoldersFirst = AValue then Exit;
  FFoldersFirst := AValue;
  { Folders-first is applied inside the comparator, so a re-sort is enough (FEntries is
    unchanged). Falls back to a repaint when no sort column is active. }
  if SortColumn >= 0 then Sort else Invalidate;
end;

procedure TTyCustomShellListView.SetGroupByKind(AValue: Boolean);
begin
  if FGroupByKind = AValue then Exit;
  FGroupByKind := AValue;
  if AValue then
  begin
    { Populate Groups + the kind map BEFORE enabling grouped layout: GroupView's setter
      immediately rebuilds the grouped order, which reads both. }
    RebuildKindGroups;
    GroupView := True;
  end
  else
  begin
    GroupView := False;
    Groups.Clear;
  end;
end;

initialization
  { So a .lfm that streams a TTyShellListView resolves the class. Header/Columns already
    register themselves in tyControls.Columns. }
  RegisterClass(TTyShellListView);

end.
