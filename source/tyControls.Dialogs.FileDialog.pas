unit tyControls.Dialogs.FileDialog;
{$mode objfpc}{$H+}

{ Phase 7 batch 5 -- the four themed file dialogs.

  Design: docs/superpowers/specs/2026-07-11-phase7-shell-filedialogs-design.md
  Plan  : docs/superpowers/plans/2026-07-11-phase7-filedialogs.md

  ONE form -- TTyFileDialogForm(TTyDialog) -- parameterised by two flags:
    * SaveMode    Save (editable name + save-name resolve + overwrite confirm) vs
                  Open (reflects the selection, may multi-select).
    * PreviewMode picture variant (right-hand TTyImage preview + an image default
                  filter) vs a plain file dialog.
  The four public dialogs are thin component wrappers over the two-flag form:
    TTyOpenDialog / TTySaveDialog / TTyOpenPictureDialog / TTySavePictureDialog.

  It COMPOSES the already-shipped shell controls (tree / list / look-in combo /
  filter combo) plus a name edit + Up / New-Folder buttons; it does NOT modify any
  of them, nor the TTyDialog base, nor any theme token.

  The form can be built headless (the dialog-fit scan does), but OK runs through
  TyMessageDlg, which is modal -- so "what path does OK return" and "may OK go through"
  are pure functions (TyFileDialogResolveName, TyFileDialogCheck), and the component's
  Execute is BuildForm + ShowModal + ApplyResult, the outer two testable on their own.

  Options are LCL's TOpenOptions (#28). The 3.0 names a form file may still carry
  (fdoOverwritePrompt, fdoFileMustExist, fdoPathMustExist, fdoAllowMultiSelect) are
  registered as aliases of TOpenOption's values in this unit's initialization, so the
  reader maps them; the IDE writes the of* names the next time the form is saved. }

interface

uses
  Classes, SysUtils, Types, Controls, Dialogs, Forms, Graphics, LCLType,
  LazFileUtils,
  tyControls.Dialogs, tyControls.Controller, tyControls.ShellTreeView, tyControls.ShellListView,
  tyControls.ShellComboBox, tyControls.FilterComboBox,
  tyControls.Edit, tyControls.Button, tyControls.GlyphButtons, tyControls.Painter,
  tyControls.TyLabel, tyControls.PreviewBox, tyControls.ComboBox,
  tyControls.Panel, tyControls.Splitter,
  tyControls.ListView, tyControls.ListView.Layout, tyControls.FileSystem, tyControls.ShellChangeNotifier,
  tyControls.ShellPlaces, tyControls.ShellPlacesView,
  tyControls.Component, tyControls.StrConsts;

{ ---------------------------------------------------------------------------
  The pure resolver -- the OK path the dialog returns. UNIT-TESTED headless.

  Save : = TyFsResolveSaveName(ADir, ATyped, ADefaultExt) -- a bare typed name is
         expanded against ADir; a default ext is appended only when the resolved
         name has none; an empty ATyped -> ''.
  Open : a path-bearing ATyped verbatim; else the focused item ASelected; else a
         bare ATyped expanded against ADir; else ''.
  --------------------------------------------------------------------------- }
function TyFileDialogResolveName(ASaveMode: Boolean;
  const ADir, ATyped, ASelected, ADefaultExt: string): string;

type
  { 3.0's own four-value option set is LCL's TOpenOptions since 4.0. The old names still
    compile (with a warning) and still load from a form file (see the unit header). }
  TTyFileDialogOption  = TOpenOption deprecated 'use LCL''s TOpenOption (unit Dialogs)';
  TTyFileDialogOptions = TOpenOptions deprecated 'use LCL''s TOpenOptions (unit Dialogs)';

const
  fdoOverwritePrompt  = ofOverwritePrompt deprecated 'use ofOverwritePrompt';
  fdoFileMustExist    = ofFileMustExist deprecated 'use ofFileMustExist';
  fdoPathMustExist    = ofPathMustExist deprecated 'use ofPathMustExist';
  fdoAllowMultiSelect = ofAllowMultiSelect deprecated 'use ofAllowMultiSelect';

type
  { What OK may do with one chosen file, per LCL's TOpenDialog.CheckFile order. }
  TTyFileDialogCheck = (
    fdcOK,            // accept
    fdcPathMissing,   // ofPathMustExist: its folder does not exist -> error, stay open
    fdcFileMissing,   // ofFileMustExist: it does not exist -> error, stay open
    fdcNotWritable,   // ofNoReadOnlyReturn: the file (or, for a new one, its folder) is read-only
    fdcAskCreate,     // ofCreatePrompt: it does not exist -> ask; No stays open
    fdcAskOverwrite   // ofOverwritePrompt, Save: it exists -> ask; No stays open
  );

{ The check OK runs on each chosen file: ofPathMustExist, then ofFileMustExist, then
  ofNoReadOnlyReturn, then ofCreatePrompt (missing file), then -- saving -- ofOverwritePrompt
  (existing file). The first that applies wins. Pure apart from reading the file system. }
function TyFileDialogCheck(ASaveMode: Boolean; const AFileName: string;
  AOptions: TOpenOptions): TTyFileDialogCheck;

type
  { #246. The list of places and the event that hands it over, under their own names here
    too: an OnPlaces handler the IDE writes then compiles with this unit alone, without
    tyControls.ShellPlaces having to be added to the form's uses by hand. }
  TTyFilePlaces = tyControls.ShellPlaces.TTyFilePlaces;
  TTyFilePlacesEvent = tyControls.ShellPlaces.TTyFilePlacesEvent;

  { #246. What is to the left of the file list. }
  TTyFileDialogLeftPane = (
    fdpPlaces,       // the places: the common folders, the drives, what the program pinned,
                     // where the user was last -- one click each
    fdpFolderTree,   // the folder tree, as in 3.x (the places are its top level)
    fdpNone          // nothing: the file list has the whole width
  );

  { Fires as the preview refreshes for AFileName (the focused selection; '' or a
    directory when nothing previewable is focused). Draw into APreview yourself
    (ShowImage / ShowText / ShowMessage / ShowCustom) and set AHandled := True to
    skip the built-in image/text dispatch. }
  TTyFileDialogPreviewEvent = procedure(Sender: TObject; const AFileName: string;
    APreview: TTyPreviewBox; var AHandled: Boolean) of object;

  { #442. Asked for each file and folder as the list fills, VCL's TOpenDialog.OnIncludeItem:
    AFileName is its full path; set AInclude False to leave it out of the list. }
  TTyFileDialogIncludeItemEvent = procedure(Sender: TObject; const AFileName: string;
    AIsFolder: Boolean; var AInclude: Boolean) of object;

  TTyCustomFileDialog = class;

  { ===================================================================
    TTyFileDialogForm -- the composed, two-flag file dialog form.
    =================================================================== }
  TTyFileDialogForm = class(TTyDialog)
  private
    FResultTarget: TTyCustomFileDialog;   { see ResultTarget }
    FComponentOnShow: TNotifyEvent;
    FComponentOnClose: TCloseEvent;
    FComponentOnCanClose: TCloseQueryEvent;
    FSaveMode:    Boolean;
    FPreviewMode: Boolean;
    FAutoRefresh: Boolean;
    FDialogShowing: Boolean;
    FRefreshingFromDisk: Boolean;
    FRefreshPending: Boolean;
    { Composed children (all owned by the form -> auto-freed). The mode-conditional
      one (FPreview) is created lazily by its flag setter; FBtnNewFolder is a bottom-bar
      action button built for EVERY mode in TyBuildFileDialog. }
    FLookIn:       TTyShellComboBox;
    FMidPanel:     TTyPanel;         { invisible layout host for the tree|list|preview band }
    FPlacesView:   TTyShellPlacesView;  { LeftPane = fdpPlaces; nil until asked for }
    FTree:         TTyShellTreeView;    { LeftPane = fdpFolderTree; nil until asked for }
    FSplitTree:    TTySplitter;      { drag: resize the left pane (its left neighbour) }
    FList:         TTyShellListView;
    FSplitPrev:    TTySplitter;      { drag: resize the preview (its right neighbour); PreviewMode }
    FFilter:       TTyFilterComboBox;
    FNameEdit:     TTyEdit;
    FBtnBack:      TTySpeedButton;   { history back (icon-only vector glyph) }
    FBtnFwd:       TTySpeedButton;   { history forward }
    FBtnUp:        TTySpeedButton;   { parent directory }
    FBtnNewFolder: TTyButton;
    FPreview:      TTyPreviewBox;
    FViewCombo:    TTyComboBox;   { switches the list's ViewStyle (Details/List/icons/tiles) }
    FLblName:      TTyLabel;
    FLblFilter:    TTyLabel;
    { State. }
    FSyncing:    Boolean;   { guards tree<->list<->look-in navigation from re-entering }
    FHistBack:   TStringList;   { visited directories, back stack (top = the previous dir) }
    FHistFwd:    TStringList;   { forward stack, filled by Back, cleared by a fresh navigation }
    FCurDir:     string;        { the directory the list last showed -> the one Back records }
    FInHistoryNav: Boolean;     { True while Back/Forward drives the list -> do not push history }
    FResultName: string;    { the primary OK result (a full path) }
    FDefaultExt: string;
    FFiles:      TStrings;   { the Open multi-select result set (a TStringList instance) }
    FOptions:    TOpenOptions;
    FPreviewAllowsText: Boolean;   { seeds FPreview.AllowText each refresh (picture=False) }
    FOnPreview:  TTyFileDialogPreviewEvent;
    FOnFolderChange: TNotifyEvent;
    FFolderReported: string;   { the folder OnFolderChange last reported }
    { #442: the other browse events and what they report. }
    FOnSelectionChange: TNotifyEvent;
    FOnTypeChange: TNotifyEvent;
    FOnIncludeItem: TTyFileDialogIncludeItemEvent;
    FSelReported: string;      { the selection OnSelectionChange last reported (SelectionChanged) }
    FSettingFilter: Boolean;   { Filter / FilterIndex being set in code: no OnTypeChange }
    FBtnOK: TTyButton;         { the strip's Open / Save button (BuildFileDialogFor) }
    FOkButtonLabel: string;
    FFileNameLabel: string;
    { #442: the application's own control, shown in a row below the file name while the form
      lives, and how it was before, to give it back as it was. }
    FExtraControl: TControl;
    FExtraParent: TWinControl;
    FExtraBounds: TRect;
    FExtraAlign: TAlign;
    FExtraAnchors: TAnchors;
    FExtraVisible: Boolean;
    FExtraThemed: array of TControl;                       { the Ty controls in it ... }
    FExtraControllers: array of TTyCustomStyleController;  { ... and the controller each had }
    FExtraRowReserved: Integer;   { the height the window was grown by for the extra row }
    { #246: the left pane and the places. }
    FLeftPane:   TTyFileDialogLeftPane;
    FPlaces:     TTyFilePlaces;   { the places as RefreshPlaces last listed them }
    FPinned:     TStrings;        { folders the program pins, one a line (a TStringList) }
    FShowRecent: Boolean;
    FOnPlaces:   TTyFilePlacesEvent;
    procedure SetLeftPane(AValue: TTyFileDialogLeftPane);
    procedure SetPinnedFolders(AValue: TStrings);
    { Builds the pane FLeftPane names if it is not there yet, shows it and hides the other. }
    procedure ApplyLeftPane;
    procedure PlacesSelectPath(Sender: TObject);
    { Flag setters -- create/toggle the conditional children. }
    procedure SetResultTarget(AValue: TTyCustomFileDialog);
    procedure ComponentShow(Sender: TObject);
    procedure ComponentClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure ComponentCanClose(Sender: TObject; var CanClose: Boolean);
    procedure ComponentHelpClick(Sender: TObject);
    procedure SetAutoRefresh(AValue: Boolean);
    procedure UpdateWatcher;
    procedure RefreshFromDisk(const AChanges: TTyShellChanges);
    procedure SetSaveMode(AValue: Boolean);
    procedure SetPreviewMode(AValue: Boolean);
    { Public in/out property plumbing. }
    procedure SetInitialDir(const AValue: string);
    procedure SetSeedFileName(const AValue: string);
    function  GetFilter: string;
    procedure SetFilter(const AValue: string);
    function  GetFilterIndex: Integer;
    procedure SetFilterIndex(AValue: Integer);
    procedure SetOptions(AValue: TOpenOptions);
    { Four-way wiring handlers. }
    procedure TreePathChange(Sender: TObject);
    procedure LookInSelectPath(Sender: TObject);
    procedure ListDirectoryChange(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure ListSelectItem(Sender: TObject; AIndex: Integer; ASelected: Boolean);
    procedure ListFileActivate(Sender: TObject; AIndex: Integer);
    procedure BtnUpClick(Sender: TObject);
    procedure BtnBackClick(Sender: TObject);
    procedure BtnFwdClick(Sender: TObject);
    procedure UpdateNavButtons;   { enable/disable Back+Forward from the history stacks }
    procedure ViewComboSelect(Sender: TObject);   { -> FList.ViewStyle }
    procedure NewFolderClick(Sender: TObject);
    { Navigate every view to APath (fires the list's directory-change sync). }
    procedure NavigateTo(const APath: string);
    { mrOK validation: harvest + validate; returns False to veto (keep the dialog). }
    function  AcceptSelection: Boolean;
    { TyFileDialogCheck on one file, with the message (via ReportProblem) or question it
      calls for; False refuses it. }
    function  CheckChosenFile(const AFileName: string): Boolean;
    { Load the focused image into the preview pane (PreviewMode only, crash-safe). }
    procedure RefreshPreview;
    { #442. }
    procedure ListAddItem(Sender: TObject; const ABasePath: string; const AEntry: TTyFsEntry;
      var ACanAdd: Boolean);
    procedure SetOnIncludeItem(AValue: TTyFileDialogIncludeItemEvent);
    procedure SetOkButtonLabel(const AValue: string);
    procedure SetFileNameLabel(const AValue: string);
    procedure SetExtraControl(AValue: TControl);
    procedure AttachExtraControl;
    procedure DetachExtraControl;
    { What is selected in the list now: AFocused the item the selection is about (the focused
      one when it is selected, else the first selected), AItems every selected item, files and
      folders, as full paths. }
    procedure ReadSelection(out AFocused: string; AItems: TStrings);
    { FileName and Files take what is selected, and OnSelectionChange fires when that is not
      what it last reported. }
    procedure SelectionChanged;
  protected
    procedure DoShow; override;
    procedure DoHide; override;
    procedure LayoutContent; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { #442: the row below the file name, for what the program adds to the dialog. Its height
      in device px, 0 for no row: as tall as ExtraControl, or 0 without one. A descendant that
      adds a control of its own there answers for it too. }
    function ExtraRowHeight: Integer; virtual;
    { Places what is in that row: ARow is the whole row, AFieldH the height of a field in the
      rows above. ExtraControl gets the whole row; a descendant that keeps a part of it for
      itself narrows ARow before it calls inherited. Called at the end of LayoutContent, so
      FilterBox and FileTypeLabel are already where they go. }
    procedure LayoutExtraRow(const ARow: TRect; AFieldH: Integer); virtual;
    { The row's height changed (ExtraRowHeight answers something else now): the window grows
      or shrinks by the difference, the list keeps its room, and the content is laid out again. }
    procedure ExtraRowChanged;
    { The file-type label and box of the name row, for a descendant lining something up with
      them. }
    function FileTypeLabel: TTyLabel;
    function FilterBox: TTyFilterComboBox;
    { Says why a chosen name was refused: an error box. Virtual so a test can read the message
      instead of putting a modal window up. }
    procedure ReportProblem(const AMsg: string); virtual;
    { Asks a yes / no question before a chosen name goes through (ofCreatePrompt,
      ofOverwritePrompt); True = yes. Virtual for the same reason. }
    function  ConfirmChoice(const AMsg: string): Boolean; virtual;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    destructor  Destroy; override;
    function    CloseQuery: Boolean; override;
    { = FList.Directory (the directory the list is currently showing). }
    function CurrentDirectory: string;
    // test seams: the file-name box and the file list, as the user types into and picks from them
    function NameEdit: TTyEdit;
    function ShellList: TTyShellListView;
    { nil unless LeftPane is fdpFolderTree. }
    function ShellTree: TTyShellTreeView;
    { nil unless LeftPane is fdpPlaces. }
    function PlacesView: TTyShellPlacesView;
    function LookInBox: TTyShellComboBox;
    { #246. What is left of the file list; fdpPlaces unless told otherwise. }
    property LeftPane: TTyFileDialogLeftPane read FLeftPane write SetLeftPane;
    { Folders the program pins among the places, one a line; those that do not exist are
      left out. Takes effect with the next RefreshPlaces. }
    property PinnedFolders: TStrings read FPinned write SetPinnedFolders;
    { Whether the dialog lists the recent folders (TyRecentFolders) among its places, and
      adds the folder it is accepted in to them. Takes effect with the next RefreshPlaces. }
    property ShowRecentFolders: Boolean read FShowRecent write FShowRecent;
    { The places are listed and about to be shown: the program's to change. Sender is
      ResultTarget when there is one, else this form. }
    property OnPlaces: TTyFilePlacesEvent read FOnPlaces write FOnPlaces;
    { Lists the places again -- the standard ones of this machine, PinnedFolders, the recent
      folders, then OnPlaces -- into the pane and the folder drop-down. TyBuildFileDialog and
      the dialog components call it once the form is set up; call it after changing one of
      the three on a form you built yourself. }
    procedure RefreshPlaces;
    { The places as RefreshPlaces last listed them, brought together by heading. }
    function Places: TTyFilePlaces;
    { Two-flag configuration (write = mode; read = current). SaveMode drives the OK
      caption/validation + New-Folder visibility; PreviewMode adds the preview pane. }
    property SaveMode: Boolean read FSaveMode write SetSaveMode;
    property PreviewMode: Boolean read FPreviewMode write SetPreviewMode;
    { Watch the current directory only while the dialog is shown. Default False. }
    property AutoRefresh: Boolean read FAutoRefresh write SetAutoRefresh;
    { The public in/out contract (seed before ShowModal; read on mrOK). }
    property InitialDir: string write SetInitialDir;               { write = navigate start }
    property FileName: string read FResultName write SetSeedFileName; { write = prefill; read = result }
    { #179: the component an accepted OK writes its choice into -- FileName, Files, FilterIndex --
      before OnCanClose is asked, as LCL's dialog already holds it then. Execute sets it. }
    property ResultTarget: TTyCustomFileDialog read FResultTarget write SetResultTarget;
    property Files: TStrings read FFiles;                          { read-only; Open multi-select }
    property Filter: string read GetFilter write SetFilter;
    property FilterIndex: Integer read GetFilterIndex write SetFilterIndex;
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    property Options: TOpenOptions read FOptions write SetOptions;
    { PreviewMode extras: whether the preview pane also renders text files, and a
      hook to render an unrecognised format yourself. Seeded before ShowModal. }
    property PreviewAllowsText: Boolean read FPreviewAllowsText write FPreviewAllowsText;
    property OnPreview: TTyFileDialogPreviewEvent read FOnPreview write FOnPreview;
    { #335. The list moved to another folder (LCL's TOpenDialog.OnFolderChange), the first
      folder it shows included. Sender is the form. }
    property OnFolderChange: TNotifyEvent read FOnFolderChange write FOnFolderChange;
    { #442. What is selected in the list changed (LCL's TOpenDialog.OnSelectionChange): FileName
      and Files already say what is selected now -- files and folders, full paths; FileName the
      one the selection is about, '' and Files empty when nothing is. Once per change, however
      many rows it took. Sender is ResultTarget when there is one, which holds them too. }
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    { #442. The user picked another file type (LCL's TOpenDialog.OnTypeChange); FilterIndex
      already says which. Sender as above. }
    property OnTypeChange: TNotifyEvent read FOnTypeChange write FOnTypeChange;
    { #442. Each file and folder as the list fills (VCL's TOpenDialog.OnIncludeItem). Sender as
      above. Set it before the dialog first lists a folder (InitialDir), or call
      ShellList.UpdateView. }
    property OnIncludeItem: TTyFileDialogIncludeItemEvent read FOnIncludeItem write SetOnIncludeItem;
    { #442. The caption of the Open / Save button and of the file name label (VCL's
      TFileOpenDialog.OkButtonLabel and FileNameLabel); '' is the dialog's own. }
    property OkButtonLabel: string read FOkButtonLabel write SetOkButtonLabel;
    property FileNameLabel: string read FFileNameLabel write SetFileNameLabel;
    { #442. A control of the program's own -- a panel, a frame -- shown in a row below the file
      name while the form lives, as wide as the row and as tall as it is; the window grows to
      make room. It is borrowed, not taken: when the form is freed, or another control is
      given, it goes back to its parent with its bounds, alignment, visibility and the
      controller each Ty control in it had. }
    property ExtraControl: TControl read FExtraControl write SetExtraControl;
    { test seam: the Open / Save button }
    function OkButton: TTyButton;
  end;

  { The form class a file dialog component builds (TTyCustomFileDialog.FormClass). }
  TTyFileDialogFormClass = class of TTyFileDialogForm;

{ Construct-only builder: create + set the two flags + OK/Cancel + size + layout. }
function TyBuildFileDialog(ASaveMode, APreviewMode: Boolean; const ATitle: string): TTyFileDialogForm;

{ Globals -- LCL-parity one-liners. }
function TyOpenDialog(var AFileName: string; const AFilter: string = ''): Boolean;
function TySaveDialog(var AFileName: string; const AFilter, ADefaultExt: string): Boolean;
function TyOpenPictureDialog(var AFileName: string): Boolean;
function TySavePictureDialog(var AFileName: string): Boolean;

type
  { ===================================================================
    Component wrappers -- one base + four subclasses (two flags each).
    =================================================================== }
  TTyCustomFileDialog = class(TTyComponent)
  private
    FTitle, FFileName, FInitialDir, FDefaultExt: string;
    { #340: TTranslateString, as Title is, so LCL's form translator reaches the descriptions. }
    FFilter: TTranslateString;
    FFilterIndex: Integer;
    FOptions: TOpenOptions;
    FFiles: TStrings;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
    FOnPreview: TTyFileDialogPreviewEvent;
    FOnHelpClicked: TNotifyEvent;
    FLeftPane: TTyFileDialogLeftPane;
    FPinnedFolders: TStrings;
    FShowRecentFolders: Boolean;
    FAutoRefresh: Boolean;
    FOnPlaces: TTyFilePlacesEvent;
    FOnFolderChange: TNotifyEvent;
    { #442. }
    FOnSelectionChange: TNotifyEvent;
    FOnTypeChange: TNotifyEvent;
    FOnIncludeItem: TTyFileDialogIncludeItemEvent;
    FOkButtonLabel: TTranslateString;
    FFileNameLabel: TTranslateString;
    FExtraControl: TControl;
    { What FileName, Files and FilterIndex were when BuildForm built the form: the form writes
      the live selection and file type into them while it is open, and a Cancel puts these
      back (ApplyResult). FSaved = there is something to put back. }
    FSaved: Boolean;
    FSavedFileName: string;
    FSavedFiles: TStringList;
    FSavedFilterIndex: Integer;
    procedure FormFolderChange(Sender: TObject);
    procedure SetPinnedFolders(AValue: TStrings);
    procedure SetExtraControl(AValue: TControl);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { Subclasses override to pick the variant. }
    function SaveMode: Boolean; virtual;
    function PreviewMode: Boolean; virtual;
    { PreviewMode panes: whether text files also preview (picture variants keep the
      default False -> image-only; the preview-dialog variants override True). }
    function PreviewAllowsText: Boolean; virtual;
    { The filter used when Filter is empty (picture subclasses give an image filter). }
    function DefaultFilter: string; virtual;
    { #443. The form BuildForm builds: TTyFileDialogForm, or a descendant with more in it. }
    function FormClass: TTyFileDialogFormClass; virtual;
    { #443. Called at the end of BuildForm, before the events are forwarded: a descendant puts
      its own properties into the form here. }
    procedure FormBuilt(AForm: TTyFileDialogForm); virtual;
  public
    { #179: FileName, Files and the FilterIndex the user picked, from AForm's accepted OK.
      Virtual (#443): a descendant takes what else it put into the form. }
    procedure TakeResult(AForm: TTyFileDialogForm); virtual;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The form Execute shows -- seeded from the properties, Help added under ofShowHelp, the
      three events forwarded -- without showing it. The caller frees it. }
    function BuildForm: TTyFileDialogForm;
    { What Execute does once the form has closed: takes the result on OK and applies LCL's
      after-the-fact options -- links resolved unless ofNoResolveLinks, InitialDir moved to
      the result's folder unless ofNoChangeDir, ofExtensionDifferent set or cleared. }
    procedure ApplyResult(AOK: Boolean; const AFileName: string; AFiles: TStrings);
    { BuildForm -> ShowModal -> ApplyResult -> free (leak-safe). }
    function Execute: Boolean;
  published
    { The universal properties the base classes stopped publishing in 4.0 (LCL visibility);
      RTTI order is the 3.0 order. }
    property Version;
    property Title: TCaption read FTitle write FTitle;
    property Filter: TTranslateString read FFilter write FFilter;
    property FilterIndex: Integer read FFilterIndex write FFilterIndex default DefaultFilterIndex;
    property FileName: string read FFileName write FFileName;
    property InitialDir: string read FInitialDir write FInitialDir;
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    { LCL's TOpenOptions; what each one does here is in docs/controls/filedialog.md. The
      default stays [] (not LCL's [ofEnableSizing, ofViewDetail]): the dialog is always
      resizable and always opens on the details view, and a form saved with Options would
      otherwise lose bits it never had. }
    property Options: TOpenOptions read FOptions write FOptions default [];
    property Files: TStrings read FFiles;   { read-only result set }
    { #246. What is left of the file list: the places (the default), the folder tree of 3.x,
      or nothing. }
    property LeftPane: TTyFileDialogLeftPane read FLeftPane write FLeftPane default fdpPlaces;
    { Folders of the program's own among the places, under "Pinned": one full path a line.
      A folder that does not exist is left out when the dialog opens. }
    property PinnedFolders: TStrings read FPinnedFolders write SetPinnedFolders;
    { Whether the dialog lists the folders file dialogs were last accepted in, under
      "Recent", and adds its own to them. The list is TyRecentFolders (tyControls.FileSystem):
      one for the program, kept in memory -- load and save it with your settings to keep it
      from run to run. }
    property ShowRecentFolders: Boolean read FShowRecentFolders write FShowRecentFolders default True;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
    { PreviewMode-only: render a selection into the preview pane yourself. Ignored by
      non-preview variants (no preview pane to draw into). }
    property OnPreview: TTyFileDialogPreviewEvent read FOnPreview write FOnPreview;
    { The Help button (shown with ofShowHelp) was clicked. Sender is this component. }
    property OnHelpClicked: TNotifyEvent read FOnHelpClicked write FOnHelpClicked;
    { #246. The dialog has listed its places -- the standard ones, PinnedFolders, the recent
      folders -- and is about to show them, in the left pane and in the folder drop-down:
      add to APlaces, remove from it, reorder it. Fires each time the dialog is built. }
    property OnPlaces: TTyFilePlacesEvent read FOnPlaces write FOnPlaces;
    { #335. The dialog moved to another folder, the first one it shows included -- LCL's
      TOpenDialog.OnFolderChange. Sender is this component. }
    property OnFolderChange: TNotifyEvent read FOnFolderChange write FOnFolderChange;
    { #442. What is selected in the file list changed -- LCL's TOpenDialog.OnSelectionChange.
      While the dialog is open FileName and Files say what is selected: full paths, files and
      folders, FileName the one the selection is about ('' when nothing is). A Cancel puts back
      what they held before. Sender is this component. }
    property OnSelectionChange: TNotifyEvent read FOnSelectionChange write FOnSelectionChange;
    { #442. The user picked another file type -- LCL's TOpenDialog.OnTypeChange. FilterIndex is
      already the new one (a Cancel puts the old one back). Sender is this component. }
    property OnTypeChange: TNotifyEvent read FOnTypeChange write FOnTypeChange;
    { #442. Asked for each file and folder as the list fills -- VCL's TOpenDialog.OnIncludeItem:
      set AInclude False to leave it out. Sender is this component. }
    property OnIncludeItem: TTyFileDialogIncludeItemEvent read FOnIncludeItem write FOnIncludeItem;
    { #442. The caption of the Open / Save button and of the "File name:" label -- VCL's
      TFileOpenDialog.OkButtonLabel and FileNameLabel. '' (the default) is the dialog's own,
      in the application's language. }
    property OkButtonLabel: TTranslateString read FOkButtonLabel write FOkButtonLabel;
    property FileNameLabel: TTranslateString read FFileNameLabel write FFileNameLabel;
    { #442. A control of the program's own -- typically a panel or a frame designed on the form,
      left invisible there -- that the dialog shows in a row below the file name, as wide as the
      row and as tall as it is designed. It is lent to the dialog while it is open and given
      back afterwards, where and as it was. Its controls keep their events, so they can read
      FileName and Files while the dialog is open. }
    property ExtraControl: TControl read FExtraControl write SetExtraControl;
    { Opt in to refreshing the open dialog when its current directory changes. }
    property AutoRefresh: Boolean read FAutoRefresh write FAutoRefresh default False;
  end;

  { Open a single/multiple existing file(s). }
  TTyOpenDialog = class(TTyCustomFileDialog);

  { Save to a (possibly new) file name. }
  TTySaveDialog = class(TTyCustomFileDialog)
  protected
    function SaveMode: Boolean; override;
  end;

  { Open an image with a live preview pane. }
  TTyOpenPictureDialog = class(TTyOpenDialog)
  protected
    function PreviewMode: Boolean; override;
    function DefaultFilter: string; override;
  end;

  { Save an image with a live preview pane. }
  TTySavePictureDialog = class(TTySaveDialog)
  protected
    function PreviewMode: Boolean; override;
    function DefaultFilter: string; override;
  end;

  { Open a file with a general preview pane (image AND text). }
  TTyOpenPreviewDialog = class(TTyOpenDialog)
  protected
    function PreviewMode: Boolean; override;
    function PreviewAllowsText: Boolean; override;
    function DefaultFilter: string; override;
  end;

  { Save a file with a general preview pane (image AND text). }
  TTySavePreviewDialog = class(TTySaveDialog)
  protected
    function PreviewMode: Boolean; override;
    function PreviewAllowsText: Boolean; override;
    function DefaultFilter: string; override;
  end;

{ Globals -- LCL-parity one-liners for the general preview dialogs. }
function TyOpenPreviewDialog(var AFileName: string): Boolean;
function TySavePreviewDialog(var AFileName, ADefaultExt: string): Boolean;

implementation

uses
  Math, TypInfo, tyControls.Types, tyControls.Base;

{ The rsFd* / rsPvCannotPreview strings live in tyControls.StrConsts (already in uses)
  so they share the central package .po like every other user-facing string. }

const
  Gap = 8;   { inter-control gap inside the content area }

type
  { The shell list already owns and retargets the directory watcher. The dialog
    needs to settle its other views and its live selection once per refresh. }
  TTyFileDialogShellList = class(TTyShellListView)
  protected
    procedure FolderChanged(const AChanges: TTyShellChanges); override;
  end;

  TTyFileDialogShellTreeAccess = class(TTyShellTreeView);

  { Back, Forward, Up (#264). A speed button whose mark is the navigation arrow
    (TyDrawNavArrow): one size whatever the button, in the ink of the dialog's other marks.
    A plain speed button with GlyphKind draws an arrow that fills its box -- 17 px in the
    30 px button of classic density, 24 in the 45 of modern -- two pixels thick in the full
    text colour, next to a folder box whose drop mark is 7 px wide and lighter than text. }
  TTyFileNavButton = class(TTySpeedButton)
  protected
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); override;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    function MeasureContentHeight(APPI: Integer): Integer; override;
  end;

function TTyFileNavButton.MeasureContentHeight(APPI: Integer): Integer;
begin
  { What stands in this button is the arrow. A button's floor is a line of its caption and
    the padding, and with no caption that line was still counted: at modern density the
    floor was 45 px in a row of 38, and the three stood taller than the folder box beside
    them and reached into the tree below. }
  Result := MulDiv(ActiveController.Metric('--glyph-arrow-size', TyNavArrowSize), APPI, 96);
end;

procedure TTyFileNavButton.DrawContent(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
begin
  TyDrawNavArrow(APainter, ActiveController, AContentRect, GlyphKind, AStyle.TextColor);
end;

procedure TTyFileNavButton.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi: Integer;
  pad: TRect;
begin
  { The width a glyph button asks for is its own HEIGHT, because its mark fills the box, and
    that width is the floor LCL holds it to (TTyButton.DoUpdateSizeConstraints) -- measured at
    whatever height the button had at the time: 32, as it is created. Laid out 30 square it
    stayed 32 wide until something measured it again, which a change of Enabled does: after
    the first navigation Back and Forward were 30 wide and Up still 32.
    This mark has a size of its own, so the button asks for that and its padding, whatever
    its height. No height is asked for, as in every button (see TTyButton). }
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  { The mark as MeasureContentHeight scales it, and the padding as RenderTo insets it (#331):
    one sum scaled in one go came out a pixel off at 125 % and 175 %. }
  pad := TyButtonPaddingPx(S, ppi);
  PreferredWidth := MulDiv(ActiveController.Metric('--glyph-arrow-size', TyNavArrowSize),
    ppi, 96) + pad.Left + pad.Right;
  PreferredHeight := 0;
end;

{ ---------------------------------------------------------------------------
  The pure resolver
  --------------------------------------------------------------------------- }

function TyFileDialogResolveName(ASaveMode: Boolean;
  const ADir, ATyped, ASelected, ADefaultExt: string): string;
begin
  Result := '';
  if ASaveMode then
    { Save: the FileSystem helper is the single source of truth (bare name expands
      against ADir + a default ext is appended only when missing). }
    Result := TyFsResolveSaveName(ADir, ATyped, ADefaultExt)
  else
  begin
    { Open: a non-empty typed name always wins (it is what the user sees + edits in the
      name box, which auto-fills from the selection but the user can override) -- a
      path-bearing name verbatim, a bare name expanded against the directory; only an
      EMPTY box falls back to the focused item; else nothing. }
    if ATyped <> '' then
      { Against the directory whatever it holds: a relative folder part too (#179), which was
        returned as typed and so read against the process's current folder. An absolute
        path comes back as it is. }
      Result := ExpandFileNameUTF8(ATyped, ADir)
    else if ASelected <> '' then
      Result := ASelected
    else
      Result := '';
  end;
end;

function TyFileDialogCheck(ASaveMode: Boolean; const AFileName: string;
  AOptions: TOpenOptions): TTyFileDialogCheck;
var
  exists: Boolean;
  dir: string;
begin
  Result := fdcOK;
  exists := FileExistsUTF8(AFileName);
  dir := ExtractFileDir(AFileName);
  if (ofPathMustExist in AOptions) and (dir <> '') and not DirectoryExistsUTF8(dir) then
    Exit(fdcPathMissing);
  if (ofFileMustExist in AOptions) and not exists then
    Exit(fdcFileMissing);
  if ofNoReadOnlyReturn in AOptions then
  begin
    { LCL: an existing file must be writable; a new one needs a writable folder. }
    if exists then
    begin
      if not FileIsWritable(AFileName) then Exit(fdcNotWritable);
    end
    else
    begin
      if dir = '' then dir := '.';
      if not DirectoryIsWritable(dir) then Exit(fdcNotWritable);
    end;
  end;
  if (ofCreatePrompt in AOptions) and not exists then
    Exit(fdcAskCreate);
  if ASaveMode and exists and (ofOverwritePrompt in AOptions) then
    Exit(fdcAskOverwrite);
end;

{ ---------------------------------------------------------------------------
  TTyFileDialogForm -- lifecycle
  --------------------------------------------------------------------------- }

constructor TTyFileDialogForm.CreateNew(AOwner: TComponent; Num: Integer);

  function MkLabel(const ACaption: string): TTyLabel;
  begin
    Result := TTyLabel.Create(Self);
    Result.Parent := Self;
    Result.Caption := ACaption;
  end;

begin
  inherited CreateNew(AOwner, Num);
  Resizable := True;
  { Roughly double the old ~560 min width: the right-hand file list was far too narrow
    (real-machine testing), so the whole dialog opens wide + a little taller. }
  { Every layout number in this form is a 96-PPI design number and goes through Px: see
    TTyDialog.Px. (A splitter's MinSize is the exception -- that property is logical px and
    the splitter scales it itself.) }
  Constraints.MinWidth  := Px(900);
  Constraints.MinHeight := Px(460);

  FSaveMode := False;
  FPreviewMode := False;
  FPreviewAllowsText := False;
  FSyncing := False;
  FDefaultExt := '';
  FOptions := [];
  FFiles := TStringList.Create;

  { The always-present children (mode-conditional ones are created by the flag
    setters). Create + parent only -- LayoutContent does the positioning. }
  FLblName   := MkLabel(rsFdFileNameLbl);
  FLblFilter := MkLabel(rsFdFileTypeLbl);

  FLookIn := TTyShellComboBox.Create(Self);
  FLookIn.Parent := Self;
  { The places -- Desktop, Documents, Downloads ..., the drives, pinned and recent folders --
    are one click away here too, after the levels of the current path: RefreshPlaces hands
    the drop-down the list the pane shows (#245, #246). }
  FLookIn.OnSelectPath := @LookInSelectPath;

  { The left pane | list | preview band lives inside an invisible host panel so LCL alignment
    + TTySplitter give draggable dividers. The host keeps the theme surface fill (same as
    the dialog, so it does not read as a box) but drops the panel padding + border, and the
    aligned children cover it edge-to-edge anyway. Explicit Left values order the same-align
    siblings deterministically (code-created alLeft/alRight otherwise dock in reverse order). }
  FMidPanel := TTyPanel.Create(Self);
  FMidPanel.Parent := Self;
  FMidPanel.StyleOverride := 'padding: 0; border-width: 0;';

  { The left pane itself -- the places, or the folder tree -- is built by ApplyLeftPane, at
    the end of this constructor and whenever LeftPane changes: only the one that is shown
    is ever created. }
  FSplitTree := TTySplitter.Create(Self);
  FSplitTree.Parent := FMidPanel;
  FSplitTree.Align := alLeft;
  FSplitTree.Left := Px(190);     { sorts after the left pane -> sits to its right }
  FSplitTree.Width := Px(6);
  FSplitTree.MinSize := 120;      { min width of the left pane }

  FList := TTyFileDialogShellList.Create(Self);
  FList.Parent := FMidPanel;
  FList.Align := alClient;        { fills between the tree splitter and the preview splitter }
  FList.OnDirectoryChange := @ListDirectoryChange;
  FList.OnSelectItem      := @ListSelectItem;   { selection change -> name edit + preview }
  FList.OnFileActivate    := @ListFileActivate; { double-click a file (folders navigate internally) }

  FFilter := TTyFilterComboBox.Create(Self);
  FFilter.Parent := Self;
  FFilter.OnFilterChange := @FilterChange;

  FNameEdit := TTyEdit.Create(Self);
  FNameEdit.Parent := Self;

  { Navigation toolbar: three icon-only speed buttons drawn with the painter's navigation
    arrow (so no bundled icon font is needed). Back/Forward drive the history stacks; Up goes to the parent.
    No "Look in:" label -- the arrows + address combo read as a nav bar (Vista+ / macOS idiom). }
  FHistBack := TStringList.Create;
  FHistFwd  := TStringList.Create;

  { #264: flat until the pointer is over them ('ghost'), as these three are on every desktop;
    each had a frame of its own. }
  FBtnBack := TTyFileNavButton.Create(Self);
  FBtnBack.Parent := Self;
  FBtnBack.ShowCaption := False;
  FBtnBack.StyleClass := 'ghost';
  FBtnBack.GlyphKind := tgArrowLeft;
  FBtnBack.OnClick := @BtnBackClick;

  FBtnFwd := TTyFileNavButton.Create(Self);
  FBtnFwd.Parent := Self;
  FBtnFwd.ShowCaption := False;
  FBtnFwd.StyleClass := 'ghost';
  FBtnFwd.GlyphKind := tgArrowRight;
  FBtnFwd.OnClick := @BtnFwdClick;

  FBtnUp := TTyFileNavButton.Create(Self);
  FBtnUp.Parent := Self;
  FBtnUp.ShowCaption := False;
  FBtnUp.StyleClass := 'ghost';
  FBtnUp.GlyphKind := tgArrowUp;
  FBtnUp.OnClick := @BtnUpClick;

  { View switch on the right of the nav row -- item order MUST match ViewComboSelect's case
    (TTyListViewStyle order). Starts on Details (lvsReport, the list's own default). }
  FViewCombo := TTyComboBox.Create(Self);
  FViewCombo.Parent := Self;
  FViewCombo.Items.Add(rsFdViewDetails);     { 0 -> lvsReport }
  FViewCombo.Items.Add(rsFdViewList);        { 1 -> lvsList }
  FViewCombo.Items.Add(rsFdViewSmallIcon);   { 2 -> lvsSmallIcon }
  FViewCombo.Items.Add(rsFdViewLargeIcon);   { 3 -> lvsIcon }
  FViewCombo.Items.Add(rsFdViewTile);        { 4 -> lvsTile }
  FViewCombo.ItemIndex := 0;
  FViewCombo.OnSelect := @ViewComboSelect;

  { #442: nothing selected is where the form starts, and is not news. }
  FSelReported := LineEnding;

  UpdateNavButtons;   { Back+Forward start disabled -> no history yet }

  { #246: the places, unless and until LeftPane says otherwise. }
  FPlaces := TTyFilePlaces.Create;
  FPinned := TStringList.Create;
  FShowRecent := True;
  FLeftPane := fdpPlaces;
  ApplyLeftPane;

  { #243. Tab walks the content as it is laid out -- the folder box and the view box of the
    top row, the left pane and the list, then the file name and the file type -- not as the lines
    above happen to create it (the type box before the name box left of it, the view box last
    of all). The button strip follows by itself (TTyDialog.InsertControl).
    And the dialog opens in the file name box, the open dialog as the save one: that is where
    one types. It opened on its Open button. }
  FLookIn.TabOrder := 0;
  FViewCombo.TabOrder := 1;
  FMidPanel.TabOrder := 2;
  FNameEdit.TabOrder := 3;
  FFilter.TabOrder := 4;
  ActiveControl := FNameEdit;
end;

destructor TTyFileDialogForm.Destroy;
begin
  FDialogShowing := False;
  if FList <> nil then FList.AutoRefresh := False;
  { #442: the program's control goes home before the form frees its children -- it is one of
    them while it is here. }
  DetachExtraControl;
  FFiles.Free;   { child controls are owned by the form and freed with it }
  FHistBack.Free;
  FHistFwd.Free;
  FPinned.Free;
  FPlaces.Free;
  inherited Destroy;
end;

procedure TTyFileDialogForm.DoShow;
begin
  FDialogShowing := True;
  UpdateWatcher;
  inherited DoShow;
end;

procedure TTyFileDialogForm.DoHide;
begin
  if FDialogShowing then
  begin
    FDialogShowing := False;
    UpdateWatcher;
  end;
  inherited DoHide;
end;

function FileDialogDirectoryChange(const APath: string): TTyShellChanges;
begin
  Result := nil;
  SetLength(Result, 1);
  Result[0].Kind := sckChanged;
  Result[0].Path := APath;
end;

procedure TTyFileDialogForm.SetAutoRefresh(AValue: Boolean);
begin
  if FAutoRefresh = AValue then Exit;
  FAutoRefresh := AValue;
  if AValue then
    UpdateWatcher
  else if FList <> nil then
    FList.AutoRefresh := False;
end;

procedure TTyFileDialogForm.UpdateWatcher;
var
  watch: Boolean;
begin
  if (FList = nil) or not FAutoRefresh then Exit;
  watch := FDialogShowing and
    (ComponentState * [csLoading, csDesigning, csDestroying] = []);
  if FList.AutoRefresh = watch then Exit;
  FList.AutoRefresh := watch;
  if watch and (FList.Directory <> '') then
    { Catch changes before the watch started, including while the form was hidden. }
    RefreshFromDisk(FileDialogDirectoryChange(FList.Directory));
end;

procedure TTyFileDialogShellList.FolderChanged(const AChanges: TTyShellChanges);
begin
  if TTyFileDialogForm(Owner).AutoRefresh then
    TTyFileDialogForm(Owner).RefreshFromDisk(AChanges)
  else
    { ShellList also exposes its original standalone refresh option. }
    inherited FolderChanged(AChanges);
end;

procedure TTyFileDialogForm.RefreshFromDisk(const AChanges: TTyShellChanges);
var
  changes: TTyShellChanges;
  change: TTyShellChange;
  previousPreview: string;
  updatePreview, updateTree: Boolean;
begin
  if not FDialogShowing or not FAutoRefresh or (FList.Directory = '') then Exit;
  if FRefreshingFromDisk then
  begin
    { An OnIncludeItem handler can pump messages while the list is filling. }
    FRefreshPending := True;
    Exit;
  end;

  previousPreview := FList.SelectedFile;
  updatePreview := False;
  changes := AChanges;
  FRefreshingFromDisk := True;
  try
    repeat
      FRefreshPending := False;
      FList.UpdateView;
      updateTree := False;
      for change in changes do
      begin
        if (change.Kind <> sckModified) or DirectoryExistsUTF8(change.Path) then
          updateTree := True;
        if (change.Kind = sckChanged) or
          ((previousPreview <> '') and (SameFileName(previousPreview, change.Path)
          or SameFileName(previousPreview, change.OldPath))) then
          updatePreview := True;
      end;
      if updateTree and FDialogShowing and (FTree <> nil) and
        (FLeftPane = fdpFolderTree) and not FSyncing then
      begin
        FSyncing := True;
        try
          TTyFileDialogShellTreeAccess(FTree).FoldersChanged(changes);
        finally
          FSyncing := False;
        end;
      end;
      if FRefreshPending then changes := FileDialogDirectoryChange(FList.Directory);
    until not FRefreshPending or not FDialogShowing or not FAutoRefresh;
  finally
    FRefreshingFromDisk := False;
    FRefreshPending := False;
  end;

  { The intermediate deselection and reselection are internal to UpdateView. }
  if not FDialogShowing then Exit;
  SelectionChanged;
  if FDialogShowing and
     (not SameFileName(previousPreview, FList.SelectedFile) or
      (updatePreview and (previousPreview <> ''))) then
    RefreshPreview;
end;

{ ---------------------------------------------------------------------------
  #246: the left pane and the places
  --------------------------------------------------------------------------- }

procedure TTyFileDialogForm.ApplyLeftPane;
var
  pane: TWinControl;
begin
  pane := nil;
  case FLeftPane of
    fdpPlaces:
      begin
        if FPlacesView = nil then
        begin
          FPlacesView := TTyShellPlacesView.Create(Self);
          FPlacesView.Parent := FMidPanel;
          FPlacesView.Align := alLeft;
          FPlacesView.Width := Px(180);
          FPlacesView.OnSelectPath := @PlacesSelectPath;
        end;
        pane := FPlacesView;
      end;
    fdpFolderTree:
      begin
        if FTree = nil then
        begin
          FTree := TTyShellTreeView.Create(Self);
          FTree.Parent := FMidPanel;
          FTree.Align := alLeft;
          FTree.Width := Px(190);
          FTree.ShowPlaces := True;       { #245; before the event is wired: this rebuilds the top level }
          FTree.ShowHidden := ofForceShowHidden in FOptions;
          FTree.OnPathChange := @TreePathChange;
        end;
        pane := FTree;
      end;
  end;
  if FPlacesView <> nil then FPlacesView.Visible := FLeftPane = fdpPlaces;
  if FTree <> nil then FTree.Visible := FLeftPane = fdpFolderTree;
  FSplitTree.Visible := pane <> nil;
  if pane = nil then Exit;
  { First of the band for Tab, whenever it was built. (For docking nothing is needed: a pane
    built now is at Left 0, left of the splitter, and one shown again is where it was.) }
  pane.TabOrder := 0;
  { The tree is told where the list is only while it is the pane shown -- walking a hidden
    tree down every folder the user enters reads the disk for nothing -- so it is brought up
    to date here. The places pane is told always (ListDirectoryChange): that costs nothing. }
  if FLeftPane = fdpFolderTree then
  begin
    FSyncing := True;
    try
      FTree.SelectPath(FList.Directory);
    finally
      FSyncing := False;
    end;
  end;
end;

procedure TTyFileDialogForm.SetLeftPane(AValue: TTyFileDialogLeftPane);
begin
  if FLeftPane = AValue then Exit;
  FLeftPane := AValue;
  ApplyLeftPane;
end;

procedure TTyFileDialogForm.SetPinnedFolders(AValue: TStrings);
begin
  if AValue = nil then FPinned.Clear else FPinned.Assign(AValue);
end;

procedure TTyFileDialogForm.RefreshPlaces;
var
  from: TObject;
begin
  TyFillFilePlaces(FPlaces, FPinned, FShowRecent);
  if Assigned(FOnPlaces) then
  begin
    if FResultTarget <> nil then from := FResultTarget else from := Self;
    FOnPlaces(from, FPlaces);
  end;
  FPlaces.GroupTogether;
  if FPlacesView <> nil then FPlacesView.SetPlaces(FPlaces);
  FLookIn.SetPlaces(FPlaces);
end;

function TTyFileDialogForm.Places: TTyFilePlaces;
begin
  Result := FPlaces;
end;

procedure TTyFileDialogForm.PlacesSelectPath(Sender: TObject);
begin
  { A user action, like a pick in the folder box: ListDirectoryChange brings the other
    views along. }
  NavigateTo(FPlacesView.SelectedPath);
  { A place that could not be gone to -- a drive since unplugged -- is not where we are. }
  FPlacesView.CurrentPath := FList.Directory;
end;

{ ---------------------------------------------------------------------------
  Flag setters -- create/toggle the conditional children
  --------------------------------------------------------------------------- }

procedure TTyFileDialogForm.SetSaveMode(AValue: Boolean);
begin
  FSaveMode := AValue;
  { New Folder is now a bottom-bar action button built for every mode in TyBuildFileDialog,
    so there is nothing mode-conditional to create here. SaveMode still drives the OK caption
    + save-name validation (the builder + AcceptSelection). }
  if FList <> nil then
    LayoutContent;
end;

procedure TTyFileDialogForm.SetPreviewMode(AValue: Boolean);
begin
  FPreviewMode := AValue;
  if AValue and (FPreview = nil) then
  begin
    { Right-docked preview + a splitter to its left, both in the layout host. The preview
      sorts rightmost (large Left); the splitter sorts just left of it. }
    FPreview := TTyPreviewBox.Create(Self);
    FPreview.Parent := FMidPanel;
    FPreview.Align := alRight;
    FPreview.Width := Px(220);
    FPreview.Left := 10000;

    FSplitPrev := TTySplitter.Create(Self);
    FSplitPrev.Parent := FMidPanel;
    FSplitPrev.Align := alRight;
    FSplitPrev.Left := 9990;      { sorts just left of the preview }
    FSplitPrev.Width := Px(6);
    FSplitPrev.MinSize := 140;    { min preview width }
  end;
  if FPreview <> nil then
    FPreview.Visible := AValue;
  if FSplitPrev <> nil then
    FSplitPrev.Visible := AValue;
  if FList <> nil then
    LayoutContent;
end;

{ ---------------------------------------------------------------------------
  Public in/out plumbing
  --------------------------------------------------------------------------- }

procedure TTyFileDialogForm.SetInitialDir(const AValue: string);
var
  dir: string;
begin
  dir := AValue;
  if (dir = '') or not DirectoryExistsUTF8(dir) then
    dir := GetCurrentDirUTF8;   { always land the list somewhere usable }
  NavigateTo(dir);
end;

procedure TTyFileDialogForm.SetSeedFileName(const AValue: string);
var
  dirPart: string;
begin
  FResultName := AValue;
  if AValue = '' then Exit;
  { A path-bearing seed also navigates to its directory. }
  dirPart := ExtractFileDir(AValue);
  if (dirPart <> '') and DirectoryExistsUTF8(dirPart) then
    NavigateTo(dirPart);
  if FNameEdit <> nil then
    FNameEdit.Text := ExtractFileName(AValue);
end;

function TTyFileDialogForm.GetFilter: string;
begin
  Result := FFilter.Filter;
end;

procedure TTyFileDialogForm.SetFilter(const AValue: string);
begin
  FSettingFilter := True;   { #442: set in code, not picked by the user }
  try
    FFilter.Filter := AValue;
  finally
    FSettingFilter := False;
  end;
  FList.Mask := FFilter.Mask;   { reflect the initial filter into the list at once }
end;

function TTyFileDialogForm.GetFilterIndex: Integer;
begin
  Result := FFilter.FilterIndex;
end;

procedure TTyFileDialogForm.SetFilterIndex(AValue: Integer);
begin
  { #442: the box raises its change for a FilterIndex set in code too; that is not the
    user picking a type, and OnTypeChange is about the user. }
  FSettingFilter := True;
  try
    FFilter.FilterIndex := AValue;
  finally
    FSettingFilter := False;
  end;
  FList.Mask := FFilter.Mask;
end;

procedure TTyFileDialogForm.SetOptions(AValue: TOpenOptions);
begin
  FOptions := AValue;
  { Multi-select is Open-mode only; the flag maps straight onto the list. }
  if FList <> nil then
  begin
    FList.MultiSelect := ofAllowMultiSelect in AValue;
    FList.ShowHidden := ofForceShowHidden in AValue;
  end;
  if FTree <> nil then
    FTree.ShowHidden := ofForceShowHidden in AValue;
end;

function TTyFileDialogForm.CurrentDirectory: string;
begin
  Result := FList.Directory;
end;

{ ---------------------------------------------------------------------------
  Navigation + four-way wiring (an FSyncing guard breaks the loops)
  --------------------------------------------------------------------------- }

procedure TTyFileDialogForm.NavigateTo(const APath: string);
begin
  if (APath = '') or not DirectoryExistsUTF8(APath) then Exit;
  { LoadDirectory fires OnDirectoryChange -> ListDirectoryChange keeps the tree +
    look-in combo in step. A user action (not a sync), so FSyncing stays clear. }
  FList.LoadDirectory(APath);
end;

procedure TTyFileDialogForm.TreePathChange(Sender: TObject);
begin
  if FSyncing then Exit;
  FSyncing := True;
  try
    FList.LoadDirectory(FTree.SelectedPath);
  finally
    FSyncing := False;
  end;
end;

procedure TTyFileDialogForm.LookInSelectPath(Sender: TObject);
begin
  { A user action, NOT a sync: leave FSyncing clear so ListDirectoryChange reveals the
    picked directory in the tree (it sets FSyncing itself around SelectPath, so the
    TreePathChange that fires early-exits -- no loop). Setting it here would suppress
    the tree reveal and leave the tree highlight on the old directory. }
  NavigateTo(FLookIn.SelectedPath);
end;

procedure TTyFileDialogForm.ListDirectoryChange(Sender: TObject);
begin
  { History: a directory change that did NOT come from Back/Forward records the dir being left
    on the back stack and abandons any forward trail. FCurDir is the dir shown before this
    change (seeded empty, so the first load records nothing). Back/Forward set FInHistoryNav. }
  if FHistBack <> nil then
  begin
    if (not FInHistoryNav) and (FCurDir <> '') and (FCurDir <> FList.Directory) then
    begin
      FHistBack.Add(FCurDir);
      FHistFwd.Clear;
    end;
    FCurDir := FList.Directory;
    UpdateNavButtons;
  end;
  { Pure display sync of the look-in field (its setter fires no event + guards
    re-entry). }
  FLookIn.Directory := FList.Directory;
  { New Folder needs a directory to create the subfolder under -- enable it once the list
    is actually showing one (it starts disabled, before any navigation). }
  if FBtnNewFolder <> nil then
    FBtnNewFolder.Enabled := FList.Directory <> '';
  { The place that is this directory, if it is one, is the highlighted one. }
  if FPlacesView <> nil then
    FPlacesView.CurrentPath := FList.Directory;
  { Reveal the directory in the tree -- but only when the change did NOT originate
    from a tree/look-in navigation (else FSyncing is set and this would loop). }
  if (not FSyncing) and (FTree <> nil) and (FLeftPane = fdpFolderTree) then
  begin
    FSyncing := True;
    try
      FTree.SelectPath(FList.Directory);
    finally
      FSyncing := False;
    end;
  end;
  { #335: last, so a handler sees the dialog already showing the folder. Once per folder: the
    list reports a refresh of the same one too. }
  if (FList.Directory <> FFolderReported) then
  begin
    FFolderReported := FList.Directory;
    if Assigned(FOnFolderChange) then FOnFolderChange(Self);
  end;
  { #442: a folder of its own comes with a selection of its own -- most often none, where the
    folder left may have had one. After the folder change, as the Windows dialog reports them. }
  SelectionChanged;
end;

procedure TTyFileDialogForm.FilterChange(Sender: TObject);
var
  from: TObject;
begin
  FList.Mask := FFilter.Mask;
  if FSettingFilter then Exit;   { Filter / FilterIndex set in code: not the user's pick }
  { #442: the file type the user picked is FilterIndex at once -- the component's too, as
    LCL's IntfFileTypeChanged has it before OnTypeChange. }
  if FResultTarget <> nil then FResultTarget.FFilterIndex := FFilter.FilterIndex;
  if Assigned(FOnTypeChange) then
  begin
    if FResultTarget <> nil then from := FResultTarget else from := Self;
    FOnTypeChange(from);
  end;
end;

procedure TTyFileDialogForm.ReadSelection(out AFocused: string; AItems: TStrings);
var
  i: Integer;
begin
  AFocused := '';
  AItems.Clear;
  if FList.MultiSelect then
  begin
    i := -1;
    while FList.GetNextSelected(i) do
      AItems.Add(FList.FileAt(i));
    if (FList.ItemIndex >= 0) and FList.Selected[FList.ItemIndex] then
      AFocused := FList.SelectedFile
    else if AItems.Count > 0 then
      AFocused := AItems[0];
  end
  else if FList.ItemIndex >= 0 then
  begin
    { Single selection: the selected item is the focused one (TTyCustomListView). }
    AFocused := FList.SelectedFile;
    AItems.Add(AFocused);
  end;
end;

procedure TTyFileDialogForm.SelectionChanged;
var
  cur, key: string;
  items: TStringList;
  from: TObject;
begin
  items := TStringList.Create;
  try
    ReadSelection(cur, items);
    { One user action can reach here once per row it changed -- a Shift+click, Select All --
      and each time the list already holds the whole new selection. Reporting only what
      differs from the last report makes it one event per change, and in order. }
    key := cur + LineEnding + items.Text;
    if key = FSelReported then Exit;
    FSelReported := key;
    FResultName := cur;
    FFiles.Assign(items);
  finally
    items.Free;
  end;
  if FResultTarget <> nil then
  begin
    FResultTarget.FFileName := FResultName;
    FResultTarget.FFiles.Assign(FFiles);
  end;
  if Assigned(FOnSelectionChange) then
  begin
    if FResultTarget <> nil then from := FResultTarget else from := Self;
    FOnSelectionChange(from);
  end;
end;

procedure TTyFileDialogForm.ListAddItem(Sender: TObject; const ABasePath: string;
  const AEntry: TTyFsEntry; var ACanAdd: Boolean);
var
  from: TObject;
begin
  if not Assigned(FOnIncludeItem) then Exit;
  if FResultTarget <> nil then from := FResultTarget else from := Self;
  FOnIncludeItem(from, AEntry.FullPath, AEntry.IsDir, ACanAdd);
end;

procedure TTyFileDialogForm.SetOnIncludeItem(AValue: TTyFileDialogIncludeItemEvent);
begin
  FOnIncludeItem := AValue;
  { The list asks nobody when nobody listens: the common case pays nothing per entry. }
  if Assigned(AValue) then FList.OnAddItem := @ListAddItem else FList.OnAddItem := nil;
end;

procedure TTyFileDialogForm.ListSelectItem(Sender: TObject; AIndex: Integer;
  ASelected: Boolean);
begin
  if FRefreshingFromDisk then Exit;
  { #442: a row left is a change of the selection too -- unless the list is moving to
    another folder (it has the new one already, and ListDirectoryChange has not run yet):
    that is reported after the folder change, the order the Windows dialog keeps. }
  if FList.Directory = FFolderReported then
    SelectionChanged;
  { The event now also reports the row the user just LEFT (ASelected = False). Naming a
    file the user is no longer on would overwrite the edit with the wrong name -- and in
    Save mode, with a name they had already typed over. }
  if not ASelected then Exit;
  { Reflect the focused file's name into the edit (both modes -- Save lets the user
    edit it afterwards). A folder's name is intentionally not forced in. }
  if (FNameEdit <> nil) and (AIndex >= 0) then
  begin
    if not DirectoryExistsUTF8(FList.FileAt(AIndex)) then
      FNameEdit.Text := ExtractFileName(FList.FileAt(AIndex));
  end;
  RefreshPreview;
end;

procedure TTyFileDialogForm.ListFileActivate(Sender: TObject; AIndex: Integer);
begin
  { Fires for FILES only (a folder navigates internally). Fill the name; in Open
    mode a double-click on a file also accepts the dialog. }
  if AIndex >= 0 then
    FNameEdit.Text := ExtractFileName(FList.FileAt(AIndex));
  if not FSaveMode then
    ModalResult := mrOK;
end;

procedure TTyFileDialogForm.BtnUpClick(Sender: TObject);
begin
  NavigateTo(TyFsParent(FList.Directory));
end;

procedure TTyFileDialogForm.BtnBackClick(Sender: TObject);
var target: string;
begin
  if (FHistBack = nil) or (FHistBack.Count = 0) then Exit;
  target := FHistBack[FHistBack.Count - 1];
  FHistBack.Delete(FHistBack.Count - 1);
  if FList.Directory <> '' then FHistFwd.Add(FList.Directory);   { current -> forward trail }
  FInHistoryNav := True;   { ListDirectoryChange must not re-record this move }
  try
    FList.LoadDirectory(target);
  finally
    FInHistoryNav := False;
  end;
  UpdateNavButtons;
end;

procedure TTyFileDialogForm.BtnFwdClick(Sender: TObject);
var target: string;
begin
  if (FHistFwd = nil) or (FHistFwd.Count = 0) then Exit;
  target := FHistFwd[FHistFwd.Count - 1];
  FHistFwd.Delete(FHistFwd.Count - 1);
  if FList.Directory <> '' then FHistBack.Add(FList.Directory);
  FInHistoryNav := True;
  try
    FList.LoadDirectory(target);
  finally
    FInHistoryNav := False;
  end;
  UpdateNavButtons;
end;

procedure TTyFileDialogForm.UpdateNavButtons;
begin
  if FHistBack = nil then Exit;
  if FBtnBack <> nil then FBtnBack.Enabled := FHistBack.Count > 0;
  if FBtnFwd  <> nil then FBtnFwd.Enabled  := FHistFwd.Count  > 0;
end;

procedure TTyFileDialogForm.ViewComboSelect(Sender: TObject);
begin
  if (FList = nil) or (FViewCombo = nil) then Exit;
  { Item order matches the CreateNew list (TTyListViewStyle order). }
  case FViewCombo.ItemIndex of
    1: FList.ViewStyle := lvsList;
    2: FList.ViewStyle := lvsSmallIcon;
    3: FList.ViewStyle := lvsIcon;
    4: FList.ViewStyle := lvsTile;
  else
    FList.ViewStyle := lvsReport;   { 0 (Details) or nothing selected }
  end;
end;

procedure TTyFileDialogForm.NewFolderClick(Sender: TObject);
var
  nm, full: string;
begin
  if FList.Directory = '' then Exit;   { no listed directory -> nothing to create under }
  nm := '';
  if not TyInputQuery(rsDlgNewFolder, rsDlgNewFolderPrompt, nm) then Exit;
  if nm = '' then Exit;
  full := AppendPathDelim(FList.Directory) + nm;
  if CreateDirUTF8(full) then
    { UpdateView, NOT Refresh: the shell list's Refresh now only repaints (LCL semantics);
      UpdateView re-reads the current directory from disk so the new folder actually shows. }
    FList.UpdateView
  else
    TyMessageDlg(Format(rsDlgCreateFolderErr, [full]), mtError, [mbOK]);
end;

{ ---------------------------------------------------------------------------
  Preview
  --------------------------------------------------------------------------- }

procedure TTyFileDialogForm.RefreshPreview;
var
  path: string;
  handled: Boolean;
begin
  if (not FPreviewMode) or (FPreview = nil) then Exit;
  FPreview.AllowText := FPreviewAllowsText;
  path := FList.SelectedFile;
  { Let a wired OnPreview render it (custom formats); AHandled skips the built-in. }
  handled := False;
  if Assigned(FOnPreview) then
    FOnPreview(Self, path, FPreview, handled);
  if not handled then
  begin
    if (path = '') or DirectoryExistsUTF8(path) then
      FPreview.Clear
    else
      FPreview.PreviewFile(path);   { crash-safe; unpreviewable -> a placeholder }
  end;
end;

{ ---------------------------------------------------------------------------
  OK validation -- CloseQuery -> AcceptSelection
  --------------------------------------------------------------------------- }

function TTyFileDialogForm.CloseQuery: Boolean;
begin
  { Our own validation of an OK first, and only then the program's OnCanClose -- the order the
    Windows dialog keeps: it refuses a name that fails fdoFileMustExist / fdoPathMustExist
    before CDN_FILEOK, which is where LCL raises OnCanClose. The other way round, an OnCanClose
    that had said yes, and acted on it (saved, say), could still find the dialog kept open. }
  { #179: and OnCanClose about an OK alone -- LCL raises it at CDN_FILEOK, never for a Cancel,
    which always closes -- with the choice already in the component it is asked through. }
  if ModalResult <> mrOK then
    Exit(True);
  if not AcceptSelection then
    Exit(False);               { LCL resets ModalResult, the dialog stays open }
  if FResultTarget <> nil then FResultTarget.TakeResult(Self);
  Result := inherited CloseQuery;
  { #246: accepted for good -- the folder of the choice heads the recent folders. }
  if Result and FShowRecent then
    TyNoteRecentFolder(ExtractFileDir(FResultName));
end;

function TTyFileDialogForm.CheckChosenFile(const AFileName: string): Boolean;
begin
  case TyFileDialogCheck(FSaveMode, AFileName, FOptions) of
    fdcPathMissing:
      begin
        ReportProblem(Format(rsFdPathMustExist, [ExtractFileDir(AFileName)]));
        Result := False;
      end;
    fdcFileMissing:
      begin
        ReportProblem(Format(rsFdMustExist, [AFileName]));
        Result := False;
      end;
    fdcNotWritable:
      begin
        ReportProblem(Format(rsFdNotWritable, [AFileName]));
        Result := False;
      end;
    fdcAskCreate:
      Result := ConfirmChoice(Format(rsFdCreatePrompt, [AFileName]));
    fdcAskOverwrite:
      Result := ConfirmChoice(Format(rsFdOverwritePrompt, [AFileName]));
  else
    Result := True;
  end;
end;

function TTyFileDialogForm.AcceptSelection: Boolean;
var
  i: Integer;
  f: string;
begin
  Result := False;
  if FSaveMode then
  begin
    { Save: resolve the typed name against the current directory. }
    FResultName := TyFileDialogResolveName(True, CurrentDirectory, FNameEdit.Text,
      FList.SelectedFile, FDefaultExt);
    if FResultName = '' then Exit;                       { empty name -> veto }
    if not CheckChosenFile(FResultName) then Exit;      { error or declined -> veto }
    FFiles.Clear;
    FFiles.Add(FResultName);
    Result := True;
  end
  else
  begin
    { Open: collect the selected set, then the primary result. }
    FFiles.Clear;
    if FList.MultiSelect and (FList.SelCount > 1) then
    begin
      i := -1;
      while FList.GetNextSelected(i) do
      begin
        f := FList.FileAt(i);
        if (f <> '') and not DirectoryExistsUTF8(f) then   { files only }
          FFiles.Add(f);
      end;
    end;
    FResultName := TyFileDialogResolveName(False, CurrentDirectory, FNameEdit.Text,
      FList.SelectedFile, FDefaultExt);
    if FResultName = '' then Exit;                       { nothing chosen -> veto }
    if DirectoryExistsUTF8(FResultName) then
    begin
      { A folder resolved as the result (single-clicked + empty name box) -> enter it
        and keep the dialog open, rather than returning a directory as the chosen file. }
      NavigateTo(FResultName);
      Exit;
    end;
    if FFiles.Count = 0 then
      FFiles.Add(FResultName);
    { LCL's CheckAllFiles: the typed name, then every file of a multiple selection (the
      name is not checked twice when it is one of them). }
    if (FFiles.IndexOf(FResultName) < 0) and not CheckChosenFile(FResultName) then Exit;
    for i := 0 to FFiles.Count - 1 do
      if not CheckChosenFile(FFiles[i]) then Exit;       { error or declined -> veto }
    Result := True;
  end;
end;

procedure TTyFileDialogForm.ReportProblem(const AMsg: string);
begin
  TyMessageDlg(AMsg, mtError, [mbOK]);
end;

function TTyFileDialogForm.ConfirmChoice(const AMsg: string): Boolean;
begin
  Result := TyMessageDlg(AMsg, mtConfirmation, [mbYes, mbNo]) = mrYes;
end;

function TTyFileDialogForm.NameEdit: TTyEdit;
begin
  Result := FNameEdit;
end;

function TTyFileDialogForm.ShellList: TTyShellListView;
begin
  Result := FList;
end;

function TTyFileDialogForm.ShellTree: TTyShellTreeView;
begin
  Result := FTree;
end;

function TTyFileDialogForm.PlacesView: TTyShellPlacesView;
begin
  Result := FPlacesView;
end;

function TTyFileDialogForm.LookInBox: TTyShellComboBox;
begin
  Result := FLookIn;
end;

function TTyFileDialogForm.OkButton: TTyButton;
begin
  Result := FBtnOK;
end;

function TTyFileDialogForm.FileTypeLabel: TTyLabel;
begin
  Result := FLblFilter;
end;

function TTyFileDialogForm.FilterBox: TTyFilterComboBox;
begin
  Result := FFilter;
end;

{ ---------------------------------------------------------------------------
  #442: the button and label captions, and the program's own control
  --------------------------------------------------------------------------- }

procedure TTyFileDialogForm.SetOkButtonLabel(const AValue: string);
begin
  FOkButtonLabel := AValue;
  if FBtnOK = nil then Exit;
  if AValue <> '' then
    FBtnOK.Caption := AValue
  else if FSaveMode then
    FBtnOK.Caption := rsFdBtnSave
  else
    FBtnOK.Caption := rsFdBtnOpen;
  LayoutButtonBar;   { a longer caption makes a wider button, and the strip re-places them }
end;

procedure TTyFileDialogForm.SetFileNameLabel(const AValue: string);
begin
  FFileNameLabel := AValue;
  if AValue <> '' then FLblName.Caption := AValue else FLblName.Caption := rsFdFileNameLbl;
  LayoutContent;   { the label is as wide as its caption, and the name box starts after it }
end;

procedure TTyFileDialogForm.SetResultTarget(AValue: TTyCustomFileDialog);
begin
  if FResultTarget = AValue then Exit;
  if FResultTarget <> nil then FResultTarget.RemoveFreeNotification(Self);
  FResultTarget := AValue;
  if FResultTarget <> nil then FResultTarget.FreeNotification(Self);
end;

procedure TTyFileDialogForm.ComponentShow(Sender: TObject);
begin
  if FResultTarget <> nil then FComponentOnShow(FResultTarget);
end;

procedure TTyFileDialogForm.ComponentClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  if FResultTarget <> nil then FComponentOnClose(FResultTarget, CloseAction);
end;

procedure TTyFileDialogForm.ComponentCanClose(Sender: TObject; var CanClose: Boolean);
begin
  if FResultTarget <> nil then FComponentOnCanClose(FResultTarget, CanClose);
end;

procedure TTyFileDialogForm.ComponentHelpClick(Sender: TObject);
begin
  if (FResultTarget <> nil) and Assigned(FResultTarget.FOnHelpClicked) then
    FResultTarget.FOnHelpClicked(FResultTarget);
end;

procedure TTyFileDialogForm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FResultTarget) then
  begin
    FResultTarget := nil;
    if TMethod(FOnFolderChange).Data = Pointer(AComponent) then FOnFolderChange := nil;
    if TMethod(FOnSelectionChange).Data = Pointer(AComponent) then FOnSelectionChange := nil;
    if TMethod(FOnTypeChange).Data = Pointer(AComponent) then FOnTypeChange := nil;
    if TMethod(FOnPlaces).Data = Pointer(AComponent) then FOnPlaces := nil;
    if TMethod(FOnIncludeItem).Data = Pointer(AComponent) then SetOnIncludeItem(nil);
    if TMethod(FOnPreview).Data = Pointer(AComponent) then FOnPreview := nil;
  end;
  if (Operation = opRemove) and (AComponent = FExtraControl) then
  begin
    { Freed while it was here: nothing left to give back. }
    FExtraControl := nil;
    FExtraThemed := nil;
    FExtraControllers := nil;
  end;
end;

procedure TTyFileDialogForm.SetExtraControl(AValue: TControl);
begin
  if AValue = FExtraControl then Exit;
  DetachExtraControl;
  FExtraControl := AValue;
  AttachExtraControl;
  ExtraRowChanged;
end;

procedure TTyFileDialogForm.AttachExtraControl;

  procedure Note(AControl: TControl);
  var
    i, n: Integer;
  begin
    if (AControl is TTyCustomControl) or (AControl is TTyGraphicControl) then
    begin
      n := Length(FExtraThemed);
      SetLength(FExtraThemed, n + 1);
      SetLength(FExtraControllers, n + 1);
      FExtraThemed[n] := AControl;
      if AControl is TTyCustomControl then
        FExtraControllers[n] := TTyCustomControl(AControl).Controller
      else
        FExtraControllers[n] := TTyGraphicControl(AControl).Controller;
    end;
    if AControl is TWinControl then
      for i := 0 to TWinControl(AControl).ControlCount - 1 do
        Note(TWinControl(AControl).Controls[i]);
  end;

begin
  if FExtraControl = nil then Exit;
  FExtraParent := FExtraControl.Parent;
  FExtraBounds := FExtraControl.BoundsRect;
  FExtraAlign := FExtraControl.Align;
  FExtraAnchors := FExtraControl.Anchors;
  FExtraVisible := FExtraControl.Visible;
  { The dialog themes everything in it when it is shown (TTyDialog.ApplyOwnerController), and a
    control lent to it must not come back with another controller than it left with. }
  FExtraThemed := nil;
  FExtraControllers := nil;
  Note(FExtraControl);
  FExtraControl.FreeNotification(Self);
  FExtraControl.Align := alNone;
  FExtraControl.Anchors := [akLeft, akTop];
  FExtraControl.Parent := Self;
  FExtraControl.Visible := True;
end;

procedure TTyFileDialogForm.DetachExtraControl;

  procedure Restore(AControl: TControl);
  var
    i: Integer;
  begin
    for i := 0 to High(FExtraThemed) do
      if FExtraThemed[i] = AControl then
      begin
        if AControl is TTyCustomControl then
          TTyCustomControl(AControl).Controller := FExtraControllers[i]
        else if AControl is TTyGraphicControl then
          TTyGraphicControl(AControl).Controller := FExtraControllers[i];
        Break;
      end;
    if AControl is TWinControl then
      for i := 0 to TWinControl(AControl).ControlCount - 1 do
        Restore(TWinControl(AControl).Controls[i]);
  end;

begin
  if FExtraControl = nil then Exit;
  { Walked afresh, not from the list: a control that was freed while it was here is no longer
    in the tree, and only controls that are get their controller back. }
  Restore(FExtraControl);
  FExtraControl.RemoveFreeNotification(Self);
  FExtraControl.Visible := FExtraVisible;
  FExtraControl.Parent := FExtraParent;
  FExtraControl.Align := FExtraAlign;
  FExtraControl.Anchors := FExtraAnchors;
  FExtraControl.BoundsRect := FExtraBounds;
  FExtraControl := nil;
  FExtraThemed := nil;
  FExtraControllers := nil;
end;

function TTyFileDialogForm.ExtraRowHeight: Integer;
begin
  if (FExtraControl <> nil) and FExtraControl.Visible then
    Result := FExtraControl.Height
  else
    Result := 0;
end;

procedure TTyFileDialogForm.LayoutExtraRow(const ARow: TRect; AFieldH: Integer);
begin
  if (FExtraControl <> nil) and FExtraControl.Visible then
    FExtraControl.SetBounds(ARow.Left, ARow.Top, ARow.Right - ARow.Left, ARow.Bottom - ARow.Top);
end;

procedure TTyFileDialogForm.ExtraRowChanged;
var
  want, delta, h: Integer;
begin
  want := ExtraRowHeight;
  if want > 0 then want := want + Px(Gap);   { the row, and the gap above it }
  delta := want - FExtraRowReserved;
  if delta <> 0 then
  begin
    FExtraRowReserved := want;
    { The height asked for is taken before the floor moves: a floor raised past the window
      can lift the window by itself, and the window would then grow twice. }
    h := ClientHeight + delta;
    Constraints.MinHeight := Constraints.MinHeight + delta;
    ClientHeight := h;
  end;
  LayoutContent;
end;

{ ---------------------------------------------------------------------------
  Layout
  --------------------------------------------------------------------------- }

type
  TViewBoxAccess = class(TTyComboBox);

procedure TTyFileDialogForm.LayoutContent;
const
  RowH    = 30;    { floor only -- fieldH below raises it for density and for the theme }
  LblH    = 20;
  LblW    = 64;    { floor only -- a label is as wide as its caption needs (#248) }
  NavGap  = 3;     { gap between the three square nav icon buttons }
  ViewW   = 120;   { floor only -- the view box is as wide as its longest view name needs }
  FilterW = 180;   { fixed width of the file-type combo on the shared name row }
var
  cr: TRect;
  pad, x0, w, y, lookInX: Integer;
  yRow, nameX, filterX, filterLblX, nameW, midTop, midH: Integer;
  fieldH, navX, extraH: Integer;
  viewW2, nameLblW, filterLblW, i: Integer;
begin
  if (FList = nil) or (FMidPanel = nil) then Exit;   { called during construction, before children exist }
  cr := ContentRect;
  pad := Px(TyDlgPad);
  x0 := cr.Left + pad;
  w  := (cr.Right - cr.Left) - 2 * pad;

  { Row 1: [back][fwd][up] square icon buttons on the left, then the address combo filling the
    rest. No "Look in:" label -- the arrows + combo read as a nav/address bar (Vista+/macOS). }
  y := cr.Top + pad;
  { fieldH tracks density (every other field in the app is --control-height tall under modern),
    and the three nav buttons then step by what they ACTUALLY became: a TTySpeedButton floors
    its own width on the theme, LCL enforces that inside SetBounds, and a literal
    RowH + NavGap stride left the squares overlapping by the difference. }
  fieldH := Px(TyDensityHeight(Controller, RowH));
  navX := TyRunItem(FBtnBack, x0, y, fieldH, fieldH, Px(NavGap));
  navX := TyRunItem(FBtnFwd, navX, y, fieldH, fieldH, Px(NavGap));
  navX := TyRunItem(FBtnUp, navX, y, fieldH, fieldH, Px(Gap));
  { #248: 120 px and 64 px were drawn for the classic font. At modern density "Large icons"
    lost its end to an ellipsis and "File name:" its last letters; so did "文件类型:". The
    view box now takes the width its longest name needs, each label the width of its
    caption, and the designed numbers are what they are never narrower than. }
  viewW2 := Px(ViewW);
  for i := 0 to FViewCombo.Items.Count - 1 do
    viewW2 := Math.Max(viewW2, TViewBoxAccess(FViewCombo).FieldWidthFor(FViewCombo.Items[i]));
  FViewCombo.SetBounds((cr.Right - pad) - viewW2, y, viewW2, fieldH);   { view switch on the right }
  lookInX := navX;
  FLookIn.SetBounds(lookInX, y, ((cr.Right - pad) - viewW2 - Px(Gap)) - lookInX, fieldH);

  { Bottom row -- ONE row now (Windows Open/Save idiom): the file-name edit fills the left,
    the file-type combo is a fixed-width field to its RIGHT. Collapsing what used to be two
    stacked rows hands the freed vertical space to the list. The right cluster
    ([File type:][combo]) is anchored to the right edge; the name edit stretches to meet it. }
  { #442: under it, the row for what the program adds -- when there is something to show. }
  extraH := ExtraRowHeight;
  if extraH > 0 then
    yRow := cr.Bottom - pad - extraH - Px(Gap) - fieldH
  else
    yRow := cr.Bottom - pad - fieldH;
  filterX := (cr.Right - pad) - Px(FilterW);
  FFilter.SetBounds(filterX, yRow, Px(FilterW), fieldH);
  nameLblW := WidthToShow(FLblName, LblW);
  filterLblW := WidthToShow(FLblFilter, LblW);
  filterLblX := filterX - Px(Gap) - filterLblW;
  FLblFilter.SetBounds(filterLblX, yRow + (fieldH - Px(LblH)) div 2, filterLblW, Px(LblH));
  FLblName.SetBounds(x0, yRow + (fieldH - Px(LblH)) div 2, nameLblW, Px(LblH));
  nameX := x0 + nameLblW + Px(Gap);
  nameW := (filterLblX - Px(Gap)) - nameX;
  if nameW < Px(80) then nameW := Px(80);   { never collapse the name edit even on a very narrow dialog }
  FNameEdit.SetBounds(nameX, yRow, nameW, fieldH);

  { Middle band: the host panel fills between the look-in row and the single name/type row;
    LCL alignment + the two splitters lay out left pane | list | preview inside it. }
  { Below the look-in row AS IT IS: the fields may have been raised to their own floor. }
  midTop := y + Math.Max(fieldH, FLookIn.Height) + Px(Gap);
  midH := (yRow - Px(Gap)) - midTop;
  if midH < Px(60) then midH := Px(60);
  FMidPanel.SetBounds(x0, midTop, w, midH);

  if extraH > 0 then
    LayoutExtraRow(Rect(x0, yRow + fieldH + Px(Gap), cr.Right - pad,
      yRow + fieldH + Px(Gap) + extraH), fieldH);
end;

{ ---------------------------------------------------------------------------
  Builder + globals
  --------------------------------------------------------------------------- }

{ The builder behind TyBuildFileDialog and TTyCustomFileDialog.BuildForm. ADialog -- nil for
  the former -- is the component the form is built for: what it says about the left pane and
  the places is in the form BEFORE the places are listed, so they are listed once. }
function BuildFileDialogFor(ASaveMode, APreviewMode: Boolean; const ATitle: string;
  ADialog: TTyCustomFileDialog): TTyFileDialogForm;
var
  btn: TTyButton;
begin
  if ADialog <> nil then
    Result := ADialog.FormClass.CreateNew(Application)   { #443: a descendant's own form }
  else
    Result := TTyFileDialogForm.CreateNew(Application);
  Result.SaveMode := ASaveMode;         { OK caption + save-name validation }
  Result.PreviewMode := APreviewMode;   { builds the preview pane }
  if ADialog <> nil then
  begin
    Result.ResultTarget := ADialog;     { #179; and the Sender of OnPlaces }
    Result.LeftPane := ADialog.FLeftPane;
    Result.PinnedFolders := ADialog.FPinnedFolders;
    Result.ShowRecentFolders := ADialog.FShowRecentFolders;
    Result.OnPlaces := ADialog.FOnPlaces;
  end;
  { A TTyDialog derives its title-bar text from the form Caption. }
  if ATitle <> '' then
    Result.Caption := ATitle
  else if ASaveMode then
    Result.Caption := rsFdSaveTitle
  else
    Result.Caption := rsFdOpenTitle;
  { OK/Cancel on the bottom button bar (OK caption differs by mode). }
  if ASaveMode then
    Result.FBtnOK := Result.AddButton(rsFdBtnSave, mrOK, True, False)
  else
    Result.FBtnOK := Result.AddButton(rsFdBtnOpen, mrOK, True, False);
  Result.AddButton(rsMsgBtnCancel, mrCancel, False, True);
  { #442: the program's own captions, before the window is sized to the strip. }
  if ADialog <> nil then
  begin
    if ADialog.FOkButtonLabel <> '' then Result.OkButtonLabel := ADialog.FOkButtonLabel;
    if ADialog.FFileNameLabel <> '' then Result.FileNameLabel := ADialog.FFileNameLabel;
  end;
  { New Folder: an mrNone action button (does NOT close the dialog) available in EVERY mode
    now (Open + Save), matching Windows. Added after OK/Cancel so it sits leftmost in the
    right-aligned cluster, clear of the primary buttons. Starts disabled; ListDirectoryChange
    enables it once the list is showing a directory (there must be a folder to create under).
    Same pattern as SelectPath's New-Folder button. }
  btn := Result.AddButton(rsDlgNewFolder, mrNone);
  btn.OnClick := @Result.NewFolderClick;
  btn.Enabled := False;
  Result.FBtnNewFolder := btn;
  { Sizing: open roughly twice as wide as the original (~520 -> ~950) and a little taller,
    because the file list was far too cramped. A preview pane needs room of its own ON TOP of
    that so the list is not squeezed to share the width with the preview. }
  { #246: 460 rather than 420 high -- the places pane then shows the common folders, a few
    pinned and recent ones and the first drives without scrolling. }
  { #443: plus the extra row a descendant form keeps from the start (ExtraRowChanged): the
    window is sized here, after it, and would otherwise lose it to the list. }
  if APreviewMode then
    Result.AutoSizeToContent(Result.Px(920 + 220 + 8), Result.Px(460) + Result.FExtraRowReserved)
  else
    Result.AutoSizeToContent(Result.Px(920), Result.Px(460) + Result.FExtraRowReserved);
  Result.LayoutContent;
  Result.RefreshPlaces;
end;

function TyBuildFileDialog(ASaveMode, APreviewMode: Boolean; const ATitle: string): TTyFileDialogForm;
begin
  Result := BuildFileDialogFor(ASaveMode, APreviewMode, ATitle, nil);
end;

function TyOpenDialog(var AFileName: string; const AFilter: string): Boolean;
var
  d: TTyFileDialogForm;
begin
  d := TyBuildFileDialog(False, False, '');
  try
    if AFilter <> '' then d.Filter := AFilter else d.Filter := rsFdAllFilesFilter;
    d.FileName := AFileName;
    Result := (d.ShowModal = mrOK);
    if Result then AFileName := d.FileName;
  finally
    d.Free;
  end;
end;

function TySaveDialog(var AFileName: string; const AFilter, ADefaultExt: string): Boolean;
var
  d: TTyFileDialogForm;
begin
  d := TyBuildFileDialog(True, False, '');
  try
    if AFilter <> '' then d.Filter := AFilter else d.Filter := rsFdAllFilesFilter;
    d.DefaultExt := ADefaultExt;
    d.FileName := AFileName;
    Result := (d.ShowModal = mrOK);
    if Result then AFileName := d.FileName;
  finally
    d.Free;
  end;
end;

function TyOpenPictureDialog(var AFileName: string): Boolean;
var
  d: TTyFileDialogForm;
begin
  d := TyBuildFileDialog(False, True, '');
  try
    d.Filter := rsFdPictureFilter;
    d.FileName := AFileName;
    Result := (d.ShowModal = mrOK);
    if Result then AFileName := d.FileName;
  finally
    d.Free;
  end;
end;

function TySavePictureDialog(var AFileName: string): Boolean;
var
  d: TTyFileDialogForm;
begin
  d := TyBuildFileDialog(True, True, '');
  try
    d.Filter := rsFdPictureFilter;
    d.FileName := AFileName;
    Result := (d.ShowModal = mrOK);
    if Result then AFileName := d.FileName;
  finally
    d.Free;
  end;
end;

{ ---------------------------------------------------------------------------
  TTyCustomFileDialog
  --------------------------------------------------------------------------- }

constructor TTyCustomFileDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFiles := TStringList.Create;
  FFilterIndex := DefaultFilterIndex;
  FOptions := [];
  FLeftPane := fdpPlaces;
  FPinnedFolders := TStringList.Create;
  FShowRecentFolders := True;
  FSavedFiles := TStringList.Create;
end;

destructor TTyCustomFileDialog.Destroy;
begin
  FSavedFiles.Free;
  FPinnedFolders.Free;
  FFiles.Free;
  inherited Destroy;
end;

procedure TTyCustomFileDialog.SetExtraControl(AValue: TControl);
begin
  if AValue = FExtraControl then Exit;
  if FExtraControl <> nil then FExtraControl.RemoveFreeNotification(Self);
  FExtraControl := AValue;
  if FExtraControl <> nil then FExtraControl.FreeNotification(Self);
end;

procedure TTyCustomFileDialog.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FExtraControl) then
    FExtraControl := nil;
end;

procedure TTyCustomFileDialog.SetPinnedFolders(AValue: TStrings);
begin
  if AValue = nil then FPinnedFolders.Clear else FPinnedFolders.Assign(AValue);
end;

function TTyCustomFileDialog.SaveMode: Boolean;
begin
  Result := False;
end;

function TTyCustomFileDialog.PreviewMode: Boolean;
begin
  Result := False;
end;

function TTyCustomFileDialog.PreviewAllowsText: Boolean;
begin
  Result := False;   { picture variants keep this False -> image-only preview }
end;

function TTyCustomFileDialog.DefaultFilter: string;
begin
  Result := rsFdAllFilesFilter;
end;

function TTyCustomFileDialog.BuildForm: TTyFileDialogForm;
var
  btn: TTyButton;
begin
  { #442: what a Cancel puts back -- the form writes the live selection and file type here. }
  FSaved := True;
  FSavedFileName := FFileName;
  FSavedFiles.Assign(FFiles);
  FSavedFilterIndex := FFilterIndex;
  Result := BuildFileDialogFor(SaveMode, PreviewMode, FTitle, Self);
  Result.OnFolderChange := @FormFolderChange;   { #335: before the first folder is shown }
  { #442: before the first folder is listed, too. }
  Result.OnSelectionChange := FOnSelectionChange;
  Result.OnTypeChange := FOnTypeChange;
  Result.OnIncludeItem := FOnIncludeItem;
  Result.InitialDir := FInitialDir;
  if FFilter <> '' then Result.Filter := FFilter else Result.Filter := DefaultFilter;
  Result.FilterIndex := FFilterIndex;
  Result.DefaultExt := FDefaultExt;
  Result.Options := FOptions;
  Result.PreviewAllowsText := PreviewAllowsText;   { virtual: image-only vs image+text }
  Result.OnPreview := FOnPreview;                  { custom-render hook (PreviewMode only) }
  Result.FileName := FFileName;   { seed AFTER InitialDir so a path-bearing name wins }
  if ofShowHelp in FOptions then
  begin
    btn := Result.AddButton(rsMsgBtnHelp, mrNone);   { mrNone: the dialog stays open }
    btn.OnClick := @Result.ComponentHelpClick;
  end;
  Result.ResultTarget := Self;   { #179: the form hands the choice over before OnCanClose }
  Result.AutoRefresh := FAutoRefresh;
  { #442: lent to the form, which gives it back when it is freed. }
  if FExtraControl <> nil then Result.ExtraControl := FExtraControl;
  FormBuilt(Result);
  { These relays belong to the built form, which may outlive its component. }
  Result.FComponentOnShow := FOnShow;
  Result.FComponentOnClose := FOnClose;
  Result.FComponentOnCanClose := FOnCanClose;
  if Assigned(FOnShow) then Result.OnShow := @Result.ComponentShow else Result.OnShow := nil;
  if Assigned(FOnClose) then Result.OnClose := @Result.ComponentClose else Result.OnClose := nil;
  if Assigned(FOnCanClose) then Result.OnCloseQuery := @Result.ComponentCanClose
  else Result.OnCloseQuery := nil;
end;

function TTyCustomFileDialog.FormClass: TTyFileDialogFormClass;
begin
  Result := TTyFileDialogForm;
end;

procedure TTyCustomFileDialog.FormBuilt(AForm: TTyFileDialogForm);
begin
  { nothing of its own }
end;

procedure TTyCustomFileDialog.FormFolderChange(Sender: TObject);
begin
  if Assigned(FOnFolderChange) then FOnFolderChange(Self);
end;

procedure TTyCustomFileDialog.ApplyResult(AOK: Boolean; const AFileName: string;
  AFiles: TStrings);
var
  i: Integer;
  def: string;
begin
  { LCL's TOpenDialog.DoExecute, after the widgetset has run. ofExtensionDifferent is an
    output: cleared first, set again only by this run. }
  Exclude(FOptions, ofExtensionDifferent);
  { #442: the form wrote the live selection and file type into FileName, Files and
    FilterIndex while it was open; a Cancel takes back what it wrote. }
  if FSaved then
  begin
    FSaved := False;
    if not AOK then
    begin
      FFileName := FSavedFileName;
      FFiles.Assign(FSavedFiles);
      FFilterIndex := FSavedFilterIndex;
    end;
  end;
  if not AOK then Exit;
  FFileName := AFileName;
  if AFiles <> nil then FFiles.Assign(AFiles) else FFiles.Clear;
  if not (ofNoResolveLinks in FOptions) then
  begin
    { Unix: a symbolic link becomes its target. Windows: GetPhysicalFilename returns the
      name as it is. }
    if FFileName <> '' then FFileName := GetPhysicalFilename(FFileName, pfeOriginal);
    for i := 0 to FFiles.Count - 1 do
      if FFiles[i] <> '' then FFiles[i] := GetPhysicalFilename(FFiles[i], pfeOriginal);
  end;
  if not (ofNoChangeDir in FOptions) then
  begin
    if ExtractFilePath(FFileName) <> '' then
      FInitialDir := ExtractFilePath(FFileName)
    else if (FFiles.Count > 0) and (ExtractFilePath(FFiles[0]) <> '') then
      FInitialDir := ExtractFilePath(FFiles[0]);
  end;
  { Several files: never set (LCL follows Delphi 7 there). }
  if (FFiles.Count <= 1) and (FDefaultExt <> '') then
  begin
    def := FDefaultExt;
    if def[1] <> '.' then def := '.' + def;
    if CompareFileNames(def, ExtractFileExt(FFileName)) <> 0 then
      Include(FOptions, ofExtensionDifferent);
  end;
end;

procedure TTyCustomFileDialog.TakeResult(AForm: TTyFileDialogForm);
begin
  FFileName := AForm.FileName;
  FFiles.Assign(AForm.Files);
  FFilterIndex := AForm.FilterIndex;   { #179: the filter the user picked, as LCL's }
end;

function TTyCustomFileDialog.Execute: Boolean;
var
  d: TTyFileDialogForm;
begin
  d := BuildForm;
  try
    Result := (d.ShowModal = mrOK);
    if Result then TakeResult(d);   { #179: FilterIndex too; the form took it already at OK }
    ApplyResult(Result, d.FileName, d.Files);
  finally
    d.Free;
  end;
end;

{ Subclass flag overrides }

function TTySaveDialog.SaveMode: Boolean;
begin
  Result := True;
end;

function TTyOpenPictureDialog.PreviewMode: Boolean;
begin
  Result := True;
end;

function TTyOpenPictureDialog.DefaultFilter: string;
begin
  Result := rsFdPictureFilter;
end;

function TTySavePictureDialog.PreviewMode: Boolean;
begin
  Result := True;
end;

function TTySavePictureDialog.DefaultFilter: string;
begin
  Result := rsFdPictureFilter;
end;

function TTyOpenPreviewDialog.PreviewMode: Boolean;
begin
  Result := True;
end;

function TTyOpenPreviewDialog.PreviewAllowsText: Boolean;
begin
  Result := True;
end;

function TTyOpenPreviewDialog.DefaultFilter: string;
begin
  Result := rsFdCommonFilter;
end;

function TTySavePreviewDialog.PreviewMode: Boolean;
begin
  Result := True;
end;

function TTySavePreviewDialog.PreviewAllowsText: Boolean;
begin
  Result := True;
end;

function TTySavePreviewDialog.DefaultFilter: string;
begin
  Result := rsFdCommonFilter;
end;

{ ---------------------------------------------------------------------------
  Preview-dialog globals
  --------------------------------------------------------------------------- }

function TyOpenPreviewDialog(var AFileName: string): Boolean;
var
  d: TTyFileDialogForm;
begin
  d := TyBuildFileDialog(False, True, '');
  try
    d.PreviewAllowsText := True;
    d.Filter := rsFdCommonFilter;
    d.FileName := AFileName;
    Result := (d.ShowModal = mrOK);
    if Result then AFileName := d.FileName;
  finally
    d.Free;
  end;
end;

function TySavePreviewDialog(var AFileName, ADefaultExt: string): Boolean;
var
  d: TTyFileDialogForm;
begin
  d := TyBuildFileDialog(True, True, '');
  try
    d.PreviewAllowsText := True;
    d.Filter := rsFdCommonFilter;
    d.DefaultExt := ADefaultExt;
    d.FileName := AFileName;
    Result := (d.ShowModal = mrOK);
    if Result then AFileName := d.FileName;
  finally
    d.Free;
  end;
end;

{ 3.0 wrote its own option names into form files. Registering them as aliases of the
  TOpenOption values lets the reader (GetEnumValue falls back on aliases, FPC 3.2's typinfo)
  map them; the names are unique, but a second registration of the same alias raises, which
  must not take the unit's initialization down. }
procedure RegisterLegacyOptionNames;

  procedure Alias(const AName: string; AValue: TOpenOption);
  begin
    try
      AddEnumElementAliases(TypeInfo(TOpenOption), [AName], Ord(AValue));
    except
      on EArgumentException do ;
    end;
  end;

begin
  Alias('fdoOverwritePrompt', ofOverwritePrompt);
  Alias('fdoFileMustExist', ofFileMustExist);
  Alias('fdoPathMustExist', ofPathMustExist);
  Alias('fdoAllowMultiSelect', ofAllowMultiSelect);
end;

initialization
  RegisterLegacyOptionNames;
  { So a .lfm that streams any of these resolves the class. }
  RegisterClass(TTyOpenDialog);
  RegisterClass(TTySaveDialog);
  RegisterClass(TTyOpenPictureDialog);
  RegisterClass(TTySavePictureDialog);
  RegisterClass(TTyOpenPreviewDialog);
  RegisterClass(TTySavePreviewDialog);

end.
