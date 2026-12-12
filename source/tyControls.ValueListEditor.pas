unit tyControls.ValueListEditor;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, ImgList, Types, Controls, Graphics, LCLType,
  tyControls.Types, tyControls.Painter, tyControls.StyleModel, tyControls.Base,
  tyControls.Controller, tyControls.ListBox, tyControls.Edit, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.Popup, tyControls.MaskEdit;

type
  { How a row's VALUE cell is edited -- every kind is wired (see BeginEdit):
      vekText              the inline editor, free text;
      vekInteger/vekFloat  the inline editor restricted to a number ('.' is the only decimal point);
      vekBoolean/vekEnum   a pick list dropped under the cell (False/True, or EnumValues);
      vekColor             a swatch pick list whose last row opens the colour dialog;
      vekFont              read-only inline text plus a '…' that opens the font dialog;
      vekDialog            read-only inline text plus a '…' that fires OnEditRow;
      vekReadOnly          not editable (the same as TTyValueRow.ReadOnly). }
  TTyValueEditorKind = (vekText, vekInteger, vekFloat, vekBoolean, vekEnum, vekColor, vekFont,
    vekDialog, vekReadOnly);

  { One row of the property inspector: a key/value pair with optional display overrides, a value
    type, per-row styling, and CHILD rows (nesting). Owns its children. }
  TTyValueRow = class
  private
    FChildren: array of TTyValueRow;
    FParent: TTyValueRow;    // back-reference (NOT owned); nil for a root row
    { The editor's notes while its FilterText is set (TTyCustomValueListEditor.FilterText), kept
      apart from Hidden and Expanded, which are the application's: left out by the filter; looked
      at by it, with the Expanded it had before; opened by it for a match below. }
    FFilterHidden: Boolean;
    FFilterSeen: Boolean;
    FFilterOpened: Boolean;
    FPreFilterExpanded: Boolean;
    { #464: the line the row came from had no '=' (Strings, a form file's Items): it is
      written back the same way while the value stays empty, so a list read and written again
      is the list it was. }
    FNoSeparator: Boolean;
    function GetChild(AIndex: Integer): TTyValueRow;
  public
    Key: string;
    DisplayKey: string;      // shown in the key column; '' => use Key (for i18n / formatting)
    Value: string;           // the actual value (text form)
    DisplayValue: string;    // shown in the value column; '' => use Value
    EditorKind: TTyValueEditorKind;
    EnumValues: string;      // vekEnum: options, one per line
    ReadOnly: Boolean;
    { #464 (VCL's TItemProp.EditMask / MaxLength): the value of a text or number row is typed
      through this mask -- TTyMaskEdit's language; a value that leaves a required slot empty
      is not written -- and takes at most MaxLength characters (0: no limit). }
    EditMask: string;
    MaxLength: Integer;
    { #464: the text of a pick-list row (vekEnum) or a dialog row (vekDialog) can be typed too
      -- VCL's ItemProps with ReadOnly False. A pick-list row then opens as text with a drop
      button (Alt+Down / F4 drop the list, a pick writes the item); a dialog row's text is
      typed beside its '…'. False (the default): the value is only picked, or only set by the
      dialog. }
    TextEditable: Boolean;
    Bold: Boolean;           // draw the value bold
    TextColor: TColor;       // value colour; clDefault => theme
    ImageIndex: Integer;     // value cell image (via the editor's Images); -1 => none
    Expanded: Boolean;
    { Free for the application or a descendant to hang its own record on the row -- what the
      row stands for. nil by default, and NOT owned: freeing the row leaves it alone. }
    Data: Pointer;
    { A group heading (a property grid's category): the key is drawn across the whole row, bold,
      on the TyValueListEditorGroup band, with no column divider and no value; it is never edited
      (no editor opens on it, not on its key either -- whatever ReadOnly and EditorKind say), and
      Enter expands or collapses it. It can have children like any other row. False by default. }
    Heading: Boolean;
    { Left out of the list while True, together with the rows below it: not drawn, not reachable
      by the keyboard or the mouse. It keeps its place, its value and its children. Call the
      editor's UpdateRows after changing it. False by default. }
    Hidden: Boolean;
    constructor Create;
    destructor Destroy; override;
    // Append a child row (nesting). Returns it for further configuration.
    function AddChild(const AKey, AValue: string): TTyValueRow;
    function ChildCount: Integer;
    property Child[AIndex: Integer]: TTyValueRow read GetChild;
    property Parent: TTyValueRow read FParent;   // owning row (nil for a root row)
    function HasChildren: Boolean;
    function EffectiveKey: string;     // DisplayKey or Key
    function EffectiveValue: string;   // DisplayValue or Value
  end;

  { Fired after a value cell commits with a changed value. }
  TTyValueEditEvent = procedure(Sender: TObject; ARow: TTyValueRow) of object;

  { A keyUnique collision: ARow kept its old key, AKey is the name the user tried to give it.
    LCL raises a ShowMessage from inside the control (valedit.pas:1614); a control library
    must not, so the refusal is reported here and the app decides whether to say anything. }
  TTyKeyRejectedEvent = procedure(Sender: TObject; ARow: TTyValueRow; const AKey: string) of object;

  { Asked before a commit changes ARow's value, on every route a value takes into a row (the
    inline editor, a pick from a list, the colour and font dialogs, SetRowValue, Values[] and
    ValueFromIndex[]). AText is the text about to be stored: rewrite it into the form the value
    really takes ('007' into '7'), or set AAllow to False to refuse it -- the editor closes, the
    row keeps the value it had and OnValueChanged does not fire. The place for a host whose
    values live somewhere else (another process, a file, a device) to try the write first.
    The handler must not free ARow or rebuild the rows. }
  TTyValueChangingEvent = procedure(Sender: TObject; ARow: TTyValueRow; var AText: string;
    var AAllow: Boolean) of object;

  { FilterText's question about one row. AFilter is the text looked for, trimmed and in lower
    case; AMatch arrives holding the editor's own answer (the row's Key or DisplayKey holds it;
    a heading never matches by itself) and the handler may change it either way. }
  TTyFilterRowEvent = procedure(Sender: TObject; ARow: TTyValueRow; const AFilter: string;
    var AMatch: Boolean) of object;

  { The colours a colour row's list is about to offer: AColors holds them (the name in
    AColors[i], the TColor in Objects[i], as TyAddColorItem and TyBuildColorPalette in
    tyControls.ColorBox store them) and the handler may add, remove or replace entries.
    The colour the row holds is added after it returns when the list is without it, then
    "More…". }
  TTyRowColorsEvent = procedure(Sender: TObject; ARow: TTyValueRow; AColors: TStrings) of object;

  { #464 (LCL's and VCL's OnGetPickList): the items a pick-list row (vekEnum) offers, asked
    each time its list is about to drop. AValues arrives holding the row's EnumValues; the
    handler fills it, changes it or leaves it. }
  TTyValueGetPickListEvent = procedure(Sender: TObject; ARow: TTyValueRow; AValues: TStrings)
    of object;

  { Input restriction for the inline editor: vnmInteger allows only digits + a leading '-';
    vnmFloat additionally allows a single '.'. }
  TTyValueNumericMode = (vnmNone, vnmInteger, vnmFloat);

  { Which kind of pick list is currently dropped. }
  TTyValueDropKind = (dkNone, dkEnum, dkColor);

  { What the USER may do to the ROW SET at run time -- the switch that turns a read-only
    property sheet into an editable name/value list (the classic ini / environment-variable
    editor). Without it the user could change VALUES but never add, remove or rename an
    entry: rows could only be built from code.

    Identifiers are LCL's verbatim (C:\lazarus\lcl\valedit.pas:109) so
    `VLE.KeyOptions := [keyEdit, keyAdd]` ports across unchanged; the TYPE names carry the
    library's TTy prefix like every other option set here.

      keyEdit    the KEY cell is editable -- click it (or Shift+F2 on the selected row; plain
                 F2 already opens the VALUE) and the same inline editor opens over column 0,
                 committing to Row.Key.
      keyAdd     Insert (no modifiers) inserts a blank row AT the current position.
                 IMPLIES keyEdit, exactly as LCL's SetKeyOptions does (valedit.pas:1037-1038):
                 a row you can add but not name is not worth adding.
      keyDelete  Ctrl+Delete removes the current ROOT row.
      keyUnique  a rename that collides with a SIBLING's key is refused -- see
                 OnKeyRejected for the collision rule and how it differs from LCL's.

    Default [] -- every flag off, which is the behaviour this control already had.

    ORDINALS ARE API. A set property streams as a byte of bit positions, so reordering
    these renames every flag in every .lfm already written. Append only. }
  TTyKeyOption = (keyEdit, keyAdd, keyDelete, keyUnique);
  TTyKeyOptions = set of TTyKeyOption;

  TTyValueListDisplayOption = (doColumnTitles);
  TTyValueListDisplayOptions = set of TTyValueListDisplayOption;

  TTyCustomValueListEditor = class;

  { #464: how the root rows with one key are edited, set at design time (VCL's ItemProps, which
    VCL keeps to run time). Whenever a root row gets that key -- the form is read, a row is
    added or inserted, renamed, or written through Strings -- or the item changes, its values
    are copied onto the row (TTyValueRow's fields of the same names; PickList is EnumValues).
    The row is what the editor reads: code may change it afterwards, and a row renamed to a
    key no item names keeps what it had. }
  TTyValueItemProp = class(TCollectionItem)
  private
    FKeyName: string;
    FEditorKind: TTyValueEditorKind;
    FPickList: TStrings;
    FEditMask: string;
    FMaxLength: Integer;
    FReadOnly: Boolean;
    FTextEditable: Boolean;
    procedure SetKeyName(const AValue: string);
    procedure SetEditorKind(AValue: TTyValueEditorKind);
    procedure SetPickList(AValue: TStrings);
    procedure SetEditMask(const AValue: string);
    procedure SetMaxLength(AValue: Integer);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetTextEditable(AValue: Boolean);
    procedure PickListChanged(Sender: TObject);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    { Copy the item's values onto ARow. }
    procedure ApplyTo(ARow: TTyValueRow);
  published
    { The key of the rows it describes, ignoring case (as Values[] finds a key). }
    property KeyName: string read FKeyName write SetKeyName;
    property EditorKind: TTyValueEditorKind read FEditorKind write SetEditorKind default vekText;
    { The items of a vekEnum row (its EnumValues). }
    property PickList: TStrings read FPickList write SetPickList;
    property EditMask: string read FEditMask write SetEditMask;
    property MaxLength: Integer read FMaxLength write SetMaxLength default 0;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    property TextEditable: Boolean read FTextEditable write SetTextEditable default False;
  end;

  TTyValueItemProps = class(TOwnedCollection)
  private
    function GetItem(AIndex: Integer): TTyValueItemProp;
    procedure SetItem(AIndex: Integer; AValue: TTyValueItemProp);
  protected
    procedure Update(Item: TCollectionItem); override;
  public
    function Add: TTyValueItemProp;
    { The item for AKeyName, ignoring case; nil when none names it. }
    function Find(const AKeyName: string): TTyValueItemProp;
    property Items[AIndex: Integer]: TTyValueItemProp read GetItem write SetItem; default;
  end;

  { #464: the root rows as 'Key=Value' lines (VCL's and LCL's Strings): Strings[i] is root row
    i, Objects[i] its Data. Reading and writing go to the rows themselves, so the whole list
    can be read, written, saved and loaded as text; a line without '=' is a key with no value
    and is written back without one, so text read and written again is the same text. It is
    the list as data: a write replaces or adds rows and fires no row event (no
    OnValueChanging / OnValueChanged / OnKeyChanged), as AddRow and the form file do. }
  TTyValueListStrings = class(TStrings)
  private
    FEditor: TTyCustomValueListEditor;
  protected
    function Get(Index: Integer): string; override;
    function GetCount: Integer; override;
    function GetObject(Index: Integer): TObject; override;
    procedure Put(Index: Integer; const S: string); override;
    procedure PutObject(Index: Integer; AObject: TObject); override;
    procedure SetUpdateState(Updating: Boolean); override;
  public
    constructor Create(AEditor: TTyCustomValueListEditor);
    procedure Clear; override;
    procedure Delete(Index: Integer); override;
    procedure Insert(Index: Integer; const S: string); override;
  end;

  { The inline VALUE editor: a TTyEdit that can (a) restrict typing to a number and (b) show a
    trailing "…" button. The text stays freely clickable / selectable / copyable — only the "…"
    fires OnEllipsis (which opens the dialog). Reused for every editable value kind. }
  TTyValueEdit = class(TTyEdit)
  private
    FNumericMode: TTyValueNumericMode;
    FShowEllipsis: Boolean;
    FOnEllipsis: TNotifyEvent;
    FShowDropButton: Boolean;
    FOnDropDown: TNotifyEvent;
  protected
    function RightReserve(APPI: Integer): Integer; override;
    procedure PaintTrailing(APainter: TTyPainter; const AZone: TRect; const AStyle: TTyStyleSet); override;
    function FilterInsert(const AText: string): string; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  public
    property NumericMode: TTyValueNumericMode read FNumericMode write FNumericMode;
    property ShowEllipsis: Boolean read FShowEllipsis write FShowEllipsis;
    property OnEllipsis: TNotifyEvent read FOnEllipsis write FOnEllipsis;
    { #464: a trailing drop chevron (a pick-list row whose text is typed too); its click fires
      OnDropDown. }
    property ShowDropButton: Boolean read FShowDropButton write FShowDropButton;
    property OnDropDown: TNotifyEvent read FOnDropDown write FOnDropDown;
  end;

  { A property-inspector-class two-column editor: a KEY column (labels, with expand/collapse
    triangles for nested rows) and an editable VALUE column, split by a DRAGGABLE divider. Rows
    are TTyValueRow objects (Key/DisplayKey, Value/DisplayValue, a value TYPE, per-row bold/colour/
    image, and CHILD rows). Build with AddRow (returns the row to nest / type / style) or the
    simple InsertRow(key, value). Row layout, selection and scrolling come from TTyCustomListBox.

    It REUSES TTyCustomListBox's virtualised row loop but is not a list box, so it renders from its
    own keys -- see GetStyleTypeKey / GetItemStyleTypeKey / PaintItemContent. }
  TTyCustomValueListEditor = class(TTyCustomListBox)
  private
    FRoot: array of TTyValueRow;      // owned root rows
    FFlatRow: array of TTyValueRow;   // visible (expanded) rows, flattened
    FFlatLevel: array of Integer;     // indent level per flat row
    FEditor: TTyValueEdit;
    FEditFlat: Integer;               // flat index being edited, or -1
    FEditCol: Integer;                // which COLUMN that editor sits over: 0 = key, 1 = value
    FEndingEdit: Boolean;
    FRebuilding: Boolean;
    FDropMode: Boolean;               // a boolean/enum/colour dropdown is open (suppresses OnExit commit)
    FDropSeeding: Boolean;            // guard while seeding the dropdown's selection
    FDropKind: TTyValueDropKind;      // which pick list is dropped (enum text vs colour swatches)
    FDropPopup: TTyDropdownPopup;     // lazy dropdown shared by bool/enum and colour
    FEnumList: TTyListBox;            // content for vekBoolean / vekEnum
    FColorList: TTyListBox;           // content for vekColor (a TTyColorMorePopupList instance)
    FColorDlgRow: TTyValueRow;        // row awaiting the deferred "more…" colour dialog (by identity), or nil
    FCommitFont: TFont;               // the font the font dialog picked, while its commit is asked about
    FInDialog: Boolean;               // a row's dialog is running (EditingDone waits for its end)
    FKeyColumnWidth: Integer;         // logical px
    FIndent: Integer;                 // logical px per nesting level
    FReadOnly: Boolean;
    FSortRows: Boolean;               // Sorted: the root rows in key order (#124)
    FKeyOptions: TTyKeyOptions;
    FDraggingSplit: Boolean;
    FSplitCursor: TTyCursorLoan;      // crHSplit over the key/value divider (#154)
    FImages: TCustomImageList;
    FOnValueChanged: TTyValueEditEvent;
    FOnKeyChanged: TTyValueEditEvent;      // a keyEdit rename committed
    FOnKeyRejected: TTyKeyRejectedEvent;   // a keyUnique collision refused a rename
    FOnEditRow: TTyValueEditEvent;    // vekDialog: the app shows a dialog + sets ARow.Value
    FOnValueChanging: TTyValueChangingEvent;
    FOnFilterRow: TTyFilterRowEvent;
    FOnGetRowColors: TTyRowColorsEvent;
    { #464 }
    FOnGetPickList: TTyValueGetPickListEvent;
    FItemProps: TTyValueItemProps;
    FTitleCaptions: TStrings;
    FDisplayOptions: TTyValueListDisplayOptions;
    FStrings: TTyValueListStrings;
    { The editor a row with an EditMask is typed in (a TTyMaskEdit that does not raise on its
      own exit: the commit decides). }
    FMaskEditor: TTyMaskEdit;
    { What the open editor showed when it opened: a value left as it was is not written back
      (a mask shows an empty value as its skeleton). }
    FEditOpenText: string;
    { The list of a pick-list row whose text is typed too is open: closing it without a pick
      goes back to the text. }
    FDropBackToText: Boolean;
    FFilterText: string;
    FUpdateCount: Integer;            // BeginUpdate nesting
    FUpdatePending: Boolean;          // a rebuild of the visible list was put off until EndUpdate
    { The state set the row loop resolved for the row it is painting (ItemStatesFor hands it over
      just before PaintItemContent): a heading row draws its band only at rest. }
    FPaintRow: Integer;
    FPaintRowStates: TTyStateSet;
    function Dp(ALogical: Integer): Integer;
    function ContentLeftDp: Integer;
    function ContentRightDp: Integer;
    function ContentTopDp: Integer;
    function ColumnSplit(ALeft, ARight, APPI: Integer): Integer;
    function SplitXDp: Integer;
    function CellRect(AFlat, ACol: Integer): TRect;   // client px; col 0=key,1=value
    function FlatAtY(AY: Integer): Integer;           // flat index at client Y (or -1)
    function TriangleHit(AFlat, AX: Integer): Boolean;
    function OverSplit(AX: Integer): Boolean;
    { Over the divider where one is drawn: not on a heading row, which has none (#183). }
    function SplitHit(AX, AY: Integer): Boolean;
    { The visible list again from the tree. Put off while BeginUpdate holds, unless AForce: a
      caller that has just freed rows cannot leave the old list pointing at them. }
    procedure RebuildFlat(AForce: Boolean = False);
    procedure AppendFlat(ARow: TTyValueRow; ALevel: Integer);
    procedure SetFilterText(const AValue: string);
    function FilterMatch(ARow: TTyValueRow; const AFilter: string): Boolean;
    { FilterText's marks on every row, and the rows above a match opened (once each). }
    procedure MarkFilter;
    procedure FreeRows;
    function GetKey(AIndex: Integer): string;
    procedure SetKey(AIndex: Integer; const AValue: string);
    function GetRowCount: Integer;
    procedure SetRowCount(AValue: Integer);
    { Root-row index of the row the user currently has selected, or -1. Selection is a FLAT
      index, so this walks up to the owning root row. }
    function CurrentRootIndex: Integer;
    function GetValueFromIndex(AIndex: Integer): string;
    procedure SetValueFromIndex(AIndex: Integer; const AValue: string);
    function GetValue(const AKey: string): string;
    procedure SetValue(const AKey, AValue: string);
    procedure SetKeyColumnWidth(AValue: Integer);
    procedure SetKeyOptions(AValue: TTyKeyOptions);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetSortRows(AValue: Boolean);
    procedure SortRoots;
    procedure SetImages(const AValue: TCustomImageList);
    { keyUnique's collision rule: does AKey already name one of ARow's SIBLINGS? Case-insensitive
      (LCL uses AnsiCompareText, valedit.pas:1610) and blind to empty keys, like LCL's.

      SIBLINGS, not the whole list, and that is a deliberate divergence: LCL's list is flat, so
      "sibling" and "every row" are the same set over there. Ours nests, and the nesting produces
      legitimate duplicates by design -- every vekFont row grows children called 'name', 'size',
      'bold' (SeedFontFromRow), so two font rows in one sheet already hold two 'size' keys. A
      flat-global rule would declare that pre-existing tree invalid and make nested rows
      un-renameable the moment keyUnique went on. }
    function KeyCollides(ARow: TTyValueRow; const AKey: string): Boolean;
    procedure CommitEditor(AFlat: Integer; const AText: string);
    { Commit a keyEdit rename. False = keyUnique refused it (OnKeyRejected has fired and the row
      still holds its old key); the caller must not treat the edit as applied. }
    function CommitKeyEdit(ARow: TTyValueRow; const AText: string): Boolean;
    procedure CommitEditorRow(ARow: TTyValueRow; const AText: string);
    function RowExists(ARow: TTyValueRow): Boolean;
    function ChildByKey(ARow: TTyValueRow; const AKey: string): TTyValueRow;
    function StyleFlags(ARow: TTyValueRow): string;      // 'Bold Italic' from bold/italic children
    function IsStyleComposite(ARow: TTyValueRow): Boolean;
    function IsFontComposite(ARow: TTyValueRow): Boolean;
    function ComposeValue(ARow: TTyValueRow; out AValue: string): Boolean;   // font/style summary
    procedure PropagateUp(ARow: TTyValueRow);            // update composite ancestors after a child edit
    procedure RecomputeComposite(ARow: TTyValueRow);     // recompute a subtree's composite values
    procedure BeginInlineEdit(AFlat: Integer; ANumeric: TTyValueNumericMode; AEllipsis: Boolean);
    procedure BeginDropdown(AFlat: Integer; const AOptions: string);
    procedure BeginColorDropdown(AFlat: Integer);
    procedure EnsureDropPopup;
    procedure ConfigureDropCorners;
    procedure HandleDropCommit;
    procedure DeferredColorDialog(Data: PtrInt);
    procedure DropPick(Sender: TObject);
    procedure DropClick(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DropClosed(Sender: TObject);
    procedure EditorEllipsis(Sender: TObject);
    procedure EditFontRow(AFlat: Integer);
    function FontSummary(AFont: TFont): string;
    procedure SeedFontFromRow(ARow: TTyValueRow; AFont: TFont);
    procedure SyncFontChildren(ARow: TTyValueRow; AFont: TFont);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditorExit(Sender: TObject);
    procedure RepositionEditor;
    { #464 }
    function ActiveTextEditor: TTyCustomEdit;
    function ActiveEditText: string;
    procedure EditorDropDown(Sender: TObject);
    procedure ShowEnumList(AFlat: Integer);
    procedure DropTypedList;
    function GetStrings: TStrings;
    procedure SetStrings(AValue: TStrings);
    procedure SetItemProps(AValue: TTyValueItemProps);
    function IsItemPropsStored: Boolean;
    procedure SetTitleCaptions(AValue: TStrings);
    procedure TitleCaptionsChanged(Sender: TObject);
    procedure SetDisplayOptions(AValue: TTyValueListDisplayOptions);
  protected
    { Close whatever cell editor is open: ACommit applies the typed text (to the row's VALUE, or
      to its KEY when the key column is the one being edited), otherwise it is discarded.
      Protected rather than private because it is the other half of BeginEdit / BeginKeyEdit --
      a descendant that opens an editor has to be able to close one, and the guards drive the
      commit through here rather than by simulating a click somewhere else on the control. }
    procedure EndEdit(ACommit: Boolean; ARestoreFocus: Boolean = False);
    { The height the enum/colour dropdown popup opens at for ARows rows. One formula for
      both dropdowns, protected so the guards can read it headlessly -- the popup itself
      needs a real window, which is exactly what a test run does not have. }
    function DropdownHeightFor(ARows: Integer): Integer;
    { Where the '…' of a font or dialog row (vekFont / vekDialog) at flat index AFlat is painted,
      in client pixels -- a click there runs the row's dialog; an empty rect for any other row. }
    function DialogButtonRect(AFlat: Integer): TRect;
    { Asked before ANY commit changes a row's value: the inline editor (Enter / focus-out), a
      pick from the boolean / enum / colour list, the colour dialog, the font dialog, SetRowValue
      and the Values[] / ValueFromIndex[] writes. False refuses it -- the row keeps its value and
      OnValueChanged does not fire. AText may be rewritten into the form the subclass actually
      stored (a property grid writes '007' into an Integer and the row should read '7'); when the
      rewritten text equals the row's current value nothing changes and nothing fires.

      The font dialog on a row WITH child rows (name / size / style...) asks once, on that row,
      with the 'Name, Size Style' summary, and CommitFont holds the font that was picked; the
      children follow only when the answer is True. Without children the font row commits like
      any other row, 'Name, Size', with CommitFont set too.

      An override must not free ARow (or rebuild the rows) from in here. The default asks
      OnValueChanging (True when it is not assigned): an override that still wants the event
      asked calls inherited. }
    function CanCommitValue(ARow: TTyValueRow; var AText: string): Boolean; virtual;
    { The editor's own answer to "does ARow match the filter" (AFilter: trimmed, lower case):
      its Key or its DisplayKey holds the text, and a heading never matches by itself.
      OnFilterRow is asked after it, whatever a descendant makes of this. }
    function RowMatchesFilter(ARow: TTyValueRow; const AFilter: string): Boolean; virtual;
    { The font the font dialog opens on, for a font row (#183). From the row's own children by
      default; a host that holds the real font -- the property grid -- starts from that, so
      what the rows do not show (CharSet, Pitch, Quality, Orientation) is not lost on OK. }
    procedure SeedEditFont(ARow: TTyValueRow; AFont: TFont); virtual;
    { What a row whose value is made from its children reads once one of them has changed: a
      font row's 'Name, Size Bold', a style row's 'Bold, Italic'. False when ARow is no such row
      (it then keeps its value). A host whose rows stand for something else -- the property
      grid reads them from the object -- answers its own way (#183). }
    function ComposeRowValue(ARow: TTyValueRow; out AValue: string): Boolean; virtual;
    { The colours a colour row's list offers (name in AItems[i], the TColor in Objects[i], as
      TyAddColorItem stores it); "More…" is added after them. Default: the 16 basic colours. The
      property grid offers every colour identifier, as LCL's colour property editor does (#183). }
    procedure GetRowColors(ARow: TTyValueRow; AItems: TStrings); virtual;
    { The two dialogs this control opens itself, so a descendant can supply its own and a test
      can answer without a modal window. ExecuteFontDialog starts from AFont and writes the
      choice back into it; ExecuteColorDialog likewise for AColor. True = the user confirmed. }
    function ExecuteFontDialog(AFont: TFont): Boolean; virtual;
    function ExecuteColorDialog(var AColor: TColor): Boolean; virtual;
    { The pick list currently dropped (the boolean / enum list or the colour list), nil when none
      is. Protected for the same reason DropdownHeightFor is: a guard picks an entry the way the
      user's click does. }
    function DropList: TTyListBox;
    { NOT MIRRORED, and this is the whole reason TTyListBox asks per class.

      Every other member of the list-box family hit-tests rows on Y alone, so mirroring the
      row can move the paint without stranding a click. This one reads X three times -- the
      splitter drag (OverSplit), which column a click opens an editor in, and the expander
      triangle -- and it reads it from ContentLeftDp / SplitXDp / ContentRightDp, a SECOND
      computation of the geometry PaintItemContent derives from ARowRect. ContentRightDp even
      subtracts the scroll bar from the right on its own. Let the base mirror the row while
      those stay put and the splitter is grabbed a scrollbar's width from where it is drawn:
      the "painted here, answers there" bug this pass exists to remove.

      Removing this override means first collapsing those two computations into one -- the
      cell rects and the hit tests both coming from CellRect -- and mirroring THAT. Until
      then a mirrored form gets a left-to-right property inspector, which is honest. }
    function RtlRowLayout: Boolean; override;
    { No virtual mode: the editor rebuilds Items from its rows itself. }
    function AllowsVirtualStyle: Boolean; override;
    function GetStyleTypeKey: string; override;
    function GetItemStyleTypeKey: string; override;
    function HeaderHeightAt(APPI: Integer): Integer; override;
    procedure PaintHeader(P: TTyPainter; const ARect: TRect); override;
    { Unchanged states; it only notes them for PaintItemContent (see FPaintRowStates). }
    function ItemStatesFor(AIndex: Integer; ABaseStates: TTyStateSet): TTyStateSet; override;
    { A heading row (TTyValueRow.Heading) is drawn from 'TyValueListEditorGroup' (hung on
      'TyValueListEditorRow'): at rest its background is the band and its color the ink; hovered
      or selected it takes the row's own look like any other row. Its font-weight (default bold)
      applies in every state. }
    procedure PaintItemContent(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure SetController(AValue: TTyCustomStyleController); override;
    procedure SetTopIndex(const AValue: Integer); override;
    procedure Resize; override;
    procedure Paint; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { #167: the rows are what the form file keeps. The inherited Items is the view's flat key
      list, so it was saved but was no row model: 'Name=Bob' lines came back as blank rows and
      AddRow wiped them. The root rows are written in Items' own format, one 'Key=Value' line
      each, and those lines read back -- older form files' too -- become rows. }
    procedure DefineProperties(Filer: TFiler); override;
    procedure WriteRowLines(Writer: TWriter);
    function RowLines: TStringList;
    { #464: the items a pick-list row offers: its EnumValues, then OnGetPickList. A descendant
      can answer its own way and call inherited for the event. }
    procedure GetRowPickList(ARow: TTyValueRow; AItems: TStrings); virtual;
    { #464: copy the ItemProps item that names ARow's key onto it (root rows only). }
    procedure ApplyItemProps(ARow: TTyValueRow);
    procedure ItemPropsChanged(AItem: TTyValueItemProp);
    procedure Loaded; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Held back while a cell is being edited -- the control loses focus to its own editor, its
      list or its dialog when an edit starts -- and called when the edit ends instead: a commit
      from the editor, a pick from the list, a row's dialog closing. LCL's grid does the same
      (grids.pas, TCustomGrid.EditingDone and TStringCellEditor.EditingDone). #183 }
    procedure EditingDone; override;
    // Append a root row and return it (nest via its AddChild, set EditorKind / style, etc.).
    function AddRow(const AKey, AValue: string): TTyValueRow;
    { LCL's signature (valedit.pas:188 `function InsertRow(const KeyName, Value: string;
      Append: Boolean): Integer`), and its return value: the index of the row that was made.
      This used to be a two-argument PROCEDURE that always appended, so a ported call failed
      to compile on the arity and there was no insert-at-a-position on the class at all --
      AddRow appends, DeleteRow removes, and building a list in a chosen order meant
      rebuilding it wholesale.

      AAppend=False inserts BEFORE the currently selected root row, which is what LCL's
      not-Append means (it inserts at the grid's current Row). It defaults to True so the
      calls already written keep working unchanged. }
    function InsertRow(const AKey, AValue: string; AAppend: Boolean = True): Integer;
    { Insert a root row at a chosen index and return it -- the general form InsertRow's
      Boolean is a two-case shorthand for. An index past the end appends. }
    function InsertRowAt(AIndex: Integer; const AKey, AValue: string): TTyValueRow;
    procedure Clear;
    // Root row AIndex (nil out of range).
    function Row(AIndex: Integer): TTyValueRow;
    // Remove root row AIndex (frees it + its children; cancels any edit).
    procedure DeleteRow(AIndex: Integer);
    // Rebuild the visible list from the current tree. Call after adding CHILD rows via
    // TTyValueRow.AddChild (the simple AddRow / InsertRow / DeleteRow / SetExpanded rebuild
    // on their own; direct child mutation is invisible to the control until UpdateRows).
    procedure UpdateRows;
    // Expand / collapse a row (rebuilds the visible list).
    procedure SetExpanded(ARow: TTyValueRow; AExpanded: Boolean);
    // Start editing the VISIBLE row at flat index AFlat (no-op when ReadOnly / read-only row).
    procedure BeginEdit(AFlat: Integer);
    { Start editing that row's KEY -- the rename gesture keyEdit turns on, and a no-op without it
      (or while ReadOnly). Public alongside BeginEdit so a host can offer "rename" from its own
      menu instead of only through the click / Shift+F2 the control handles itself. }
    procedure BeginKeyEdit(AFlat: Integer);
    // Run the dialog editor for a vekFont / vekDialog row (what the inline "…" button triggers).
    procedure InvokeRowDialog(AFlat: Integer);
    // Set a row's value programmatically (by identity): fires OnValueChanged and propagates to
    // composite ancestors (a Font/Style parent's value re-summarises from its children).
    procedure SetRowValue(ARow: TTyValueRow; const AText: string);
    { Build many rows at the cost of one: between the two the visible list is not rebuilt for
      every AddRow / InsertRowAt / UpdateRows / SetExpanded / RestoreExpanded, only once when the
      last EndUpdate is reached. They nest. Removing rows (Clear, DeleteRow, RowCount) still
      rebuilds at once, so the list never names a row that is gone. }
    procedure BeginUpdate;
    procedure EndUpdate;
    { Where a row is, from the root: the keys joined by dots ('Font.Style.fsBold'); a key that
      starts with '[' is joined without one ('Items[0].Caption'); a heading is no part of the
      paths of the rows under it ('Caption', not '@Appearance.Caption'), and its own path is
      '@' and its key ('@Appearance'). These are the paths TTyPropertyGrid gives its rows.
      '' for nil. Rows that share a key under one parent share a path. }
    function RowPath(ARow: TTyValueRow): string; virtual;
    { The first row whose RowPath is APath, ignoring case; nil when there is none. It need not
      be on display (inside a closed row, Hidden, or left out by FilterText). }
    function FindRow(const APath: string): TTyValueRow;
    { The row at a display position -- what ItemIndex, EditingRow and BeginEdit count in -- and
      the position of a row; nil / -1 for a row that has none (inside a closed row, Hidden, or
      left out by FilterText). }
    function DisplayRow(AIndex: Integer): TTyValueRow;
    function DisplayIndexOf(ARow: TTyValueRow): Integer;
    { The row the selection is on, nil when none. }
    function SelectedRow: TTyValueRow;
    { Which rows are open, by path, kept across a rebuild of the rows. SaveExpanded brings a
      list up to date with the rows there are: an open row's path goes on it, a closed row's
      comes off, and a path no row has now stays for the next rows that do. RestoreExpanded
      opens the rows whose path is listed and closes the others. So a host that rebuilds its
      rows for another object keeps one list:

        VLE.SaveExpanded(FOpen);  VLE.BeginUpdate;  VLE.Clear;  ...AddRow...
        VLE.RestoreExpanded(FOpen);  VLE.EndUpdate;

      Only rows that have rows below them count. While FilterText is set, both deal in what was
      open before the filter (what the rows go back to when it is cleared), not in what the
      filter has opened. }
    procedure SaveExpanded(APaths: TStrings);
    procedure RestoreExpanded(APaths: TStrings);
    { The font the font dialog picked, while CanCommitValue / OnValueChanging is being asked
      about it; nil at any other time. }
    property CommitFont: TFont read FCommitFont;
    { Number of rows that CURRENTLY HAVE A DISPLAY POSITION — root rows plus the descendants
      of expanded ones. A DATA metric: collapsing a node lowers it, resizing the control never
      does. This used to be called VisibleRowCount, which is a different measurement one class
      over -- see there. DisplayRowCount is the name TTyCustomGrid already uses for exactly
      this idea, so the two read alike in a log. }
    function DisplayRowCount: Integer;
    { How many rows the VIEWPORT currently holds -- a viewport metric, the same thing LCL's
      TCustomGrid.VisibleRowCount means (grids.pas:1301, body at 2274), which TValueListEditor
      inherits through TCustomStringGrid -> TCustomDrawGrid (republished public, grids.pas:1538)
      because over there this class IS a grid.

      It is NOT "how many rows are expanded". That is DisplayRowCount, and it used to be what
      this name returned here -- so paging maths ported from Lazarus compiled and computed
      garbage: with 500 expanded rows it paged 500 rows at a time. Both are Integer and both
      are public, so nothing warned anybody. This is the same collision fixed on TTyCustomGrid
      in 03c29b3; it did not land here because ours is a TTyCustomListBox, not a grid.

      Faithful to LCL down to the off-by-one: LCL answers `VisibleGrid.Bottom - VisibleGrid.Top`,
      one LESS than the number of rows touching the viewport, so a page turn leaves one row of
      overlap. The overlap is dropped when the whole list fits, exactly as LCL's
      `if GridHeight <= ClientHeight then inc(Result)` does. }
    function VisibleRowCount: Integer;
    // The visible (flat) index being edited, or -1.
    property EditingRow: Integer read FEditFlat;
    { True while the open editor sits over the KEY column (a keyEdit rename) rather than the value.
      A pure query -- EditingRow alone cannot tell the two apart, and "which cell is open" decides
      where the commit lands. }
    function IsEditingKey: Boolean;
    { Number of ROOT rows -- read/write, as LCL declares it (valedit.pas:237, a property, not
      a function, so it can be read through RTTI or a binding layer and `VLE.RowCount := 0` is
      the one-line way to empty the list). Writing grows the list with blank rows or trims it
      from the end.

      Two deliberate differences from LCL, both consequences of not being a grid: it counts
      DATA rows only (LCL's includes the fixed title row, so the same list reports one more
      over there), and it is public rather than published -- a live row count in a .lfm would
      make the designer manufacture blank rows on every load. }
    property RowCount: Integer read GetRowCount write SetRowCount;
    { Root rows, read/WRITE -- LCL's shape (valedit.pas:201 `read GetKey write SetKey`).
      The setter is the PROGRAMMATIC rename path and deliberately bypasses keyUnique --
      see SetKey's body for why that is LCL-faithful and not an oversight. }
    property Keys[AIndex: Integer]: string read GetKey write SetKey;
    { Values[] is indexed BY KEY, matching TValueListEditor on LCL / Delphi:
        property Values[const Key: string]: string read GetValue write SetValue;
      -- C:\lazarus\lcl\valedit.pas:202. It is the class's most-used member, so the identifier
      has to mean the same thing here as everywhere else. It used to be indexed by ROW NUMBER
      with the keyed form hidden as ValueOf[], so Values[0] named two different rows on the two
      libraries and every ported call site had to be rewritten (BREAKING: ValueOf[] is gone --
      it IS Values[] now, and the old Values[i] is ValueFromIndex[i]).

      The row form is deliberately NOT an overload of the same name: an Integer/string overload
      pair is exactly how a ported call lands on the wrong member and compiles. The split
      follows TStrings' own Values[Name] / ValueFromIndex[Index]. }
    property Values[const AKey: string]: string read GetValue write SetValue;
    // Root row AIndex's value -- the row-numbered form, pairing with Keys[] above.
    property ValueFromIndex[AIndex: Integer]: string read GetValueFromIndex write SetValueFromIndex;
    property InlineEditor: TTyValueEdit read FEditor;
    { #464: the editor a row with an EditMask is typed in. }
    property MaskEditor: TTyMaskEdit read FMaskEditor;
    { #464: the root rows as 'Key=Value' lines -- see TTyValueListStrings. Read it, write it
      (Strings := AList, Strings.Text := S, LoadFromFile, Add...), at run time; at design time
      the rows are Items. }
    property Strings: TStrings read GetStrings write SetStrings;
    { #464: how the rows with a given key are edited -- see TTyValueItemProp. }
    property ItemProps: TTyValueItemProps read FItemProps write SetItemProps
      stored IsItemPropsStored;
    property KeyColumnWidth: Integer read FKeyColumnWidth write SetKeyColumnWidth default 110;
    { The first two strings override the localized key and value captions. }
    property TitleCaptions: TStrings read FTitleCaptions write SetTitleCaptions;
    property DisplayOptions: TTyValueListDisplayOptions read FDisplayOptions
      write SetDisplayOptions default [];
    { Set while a cell editor is open, it closes that editor without committing it (#124). }
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    { #124: the ROOT rows in key order -- the rows the editor shows -- keeping rows that share
      a key; a rename re-sorts. TTyListBox's Sorted, which this replaces, sorted the Items
      mirror instead: the editor does not paint from it, and it dropped duplicate keys. }
    property Sorted: Boolean read FSortRows write SetSortRows default False;
    { What the user may do to the row set: rename a key, add a row, delete a row, and whether a
      rename must stay unique. See TTyKeyOption. Default [], which is the behaviour that shipped
      before this existed -- values editable, the row SET fixed.

      ReadOnly still wins over all four: it turns the whole control read-only, so a ReadOnly
      sheet with KeyOptions set neither renames nor adds nor deletes. }
    property KeyOptions: TTyKeyOptions read FKeyOptions write SetKeyOptions default [];
    property Images: TCustomImageList read FImages write SetImages;
    property OnValueChanged: TTyValueEditEvent read FOnValueChanged write FOnValueChanged;
    { A rename COMMITTED (ARow.Key already holds the new name) -- via the keyEdit gesture
      or a programmatic Keys[] write, the same two routes OnValueChanged covers for values.
      Distinct from OnValueChanged on purpose -- that one is documented as naming the row
      whose VALUE moved, and firing it for a rename would make it lie. }
    property OnKeyChanged: TTyValueEditEvent read FOnKeyChanged write FOnKeyChanged;
    { A keyUnique rename REFUSED. The row kept its old key; the app decides whether to tell the
      user (LCL pops its own ShowMessage from inside the control; we do not). }
    property OnKeyRejected: TTyKeyRejectedEvent read FOnKeyRejected write FOnKeyRejected;
    // Fires for a vekDialog row (click its value / '…'): show a custom dialog and set ARow.Value.
    property OnEditRow: TTyValueEditEvent read FOnEditRow write FOnEditRow;
    { Only the rows whose key holds this text, ignoring case ('' = every row): a row that
      neither matches, nor has a match below it, nor sits below a match is left out; the rows
      above a match are opened for it (the user can still close them), and a matching row keeps
      the rows below it. Clear it and every row is open or closed as it was before the filter.
      OnFilterRow decides what a match is.

      It leaves the rows' own Hidden and Expanded to the application: a row the application has
      hidden stays out, and is no match for the rows above it. Rows added or rebuilt while it is
      set are filtered as they come. Not published: it is the text of a search box, not a
      setting. (TTyPropertyGrid has a FilterText of its own, over property names.) }
    property FilterText: string read FFilterText write SetFilterText;
    { Asked before any commit changes a row's value; see TTyValueChangingEvent. }
    property OnValueChanging: TTyValueChangingEvent read FOnValueChanging write FOnValueChanging;
    property OnFilterRow: TTyFilterRowEvent read FOnFilterRow write FOnFilterRow;
    { The colours a colour row offers, after the editor's own (the 16 basic ones): see
      TTyRowColorsEvent. }
    property OnGetRowColors: TTyRowColorsEvent read FOnGetRowColors write FOnGetRowColors;
    { #464: the items a pick-list row offers, asked as its list drops -- see
      TTyValueGetPickListEvent. }
    property OnGetPickList: TTyValueGetPickListEvent read FOnGetPickList write FOnGetPickList;
  end;

  { TTyValueListEditor publishes TTyCustomValueListEditor's properties; everything lives in TTyCustomValueListEditor. }
  TTyValueListEditor = class(TTyCustomValueListEditor)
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
    property Items;
    property ItemIndex;
    property MultiSelect;
    property ExtendedSelect;
    property Sorted;
    property ItemHeight;
    property ScrollWidth;
    property ScrollBarAutoHide;
    property TopIndex;
    property OnChange;
    property OnSelectionChange;
    property Align;
    property Anchors;
    property KeyColumnWidth;
    property ReadOnly;
    property KeyOptions;
    property Images;
    property OnValueChanged;
    property OnKeyChanged;
    property OnKeyRejected;
    property OnEditRow;
    property OnValueChanging;
    property OnFilterRow;
    property OnGetRowColors;
    property OnGetPickList;
    property ItemProps;
    property TitleCaptions;
    property DisplayOptions;
  end;

{ Parse a 'Name, Size' font descriptor defensively. The LAST comma-separated token that is a
  pure integer is the size; everything before it rejoins as the name (so a family name that
  itself contains commas is preserved). Returns True only when a numeric size was found —
  callers must NOT force a default size when it's False, or a real stored size is silently lost. }
function TyParseFontDescriptor(const ADesc: string; out AName: string; out ASize: Integer): Boolean;

implementation

uses
  TypInfo, RTLConsts, Forms, Math, LazUTF8, BGRABitmap, BGRABitmapTypes, BGRACanvas2D, tyControls.ColorMath,
  tyControls.ColorBox, tyControls.ColorComboBox,
  tyControls.Dialogs.Color, tyControls.Dialogs.Font, tyControls.StrConsts;

{ Density-aware icon/indent slot (logical px). Mirrors TyDensityHeight: at CLASSIC density it
  returns AClassic byte-identical (--icon-size is defined in the base theme as 16 and so cannot be
  used as a fallback here without shifting the classic geometry); at MODERN density it reads the
  --icon-size token (falling back to AClassic only if the token is somehow unset). }
function TyDensityIconSlot(AController: TTyCustomStyleController; AClassic: Integer): Integer;
var c: TTyCustomStyleController;
begin
  c := AController;
  if c = nil then c := TyDefaultController;
  if c.Density = tdModern then
    Result := c.Metric('--icon-size', AClassic)
  else
    Result := AClassic;   { classic: byte-identical to the control's own constant }
end;

function TyParseFontDescriptor(const ADesc: string; out AName: string; out ASize: Integer): Boolean;
var i, p: Integer;
begin
  p := 0;
  for i := Length(ADesc) downto 1 do
    if ADesc[i] = ',' then begin p := i; Break; end;
  Result := (p > 0) and TryStrToInt(Trim(Copy(ADesc, p + 1, MaxInt)), ASize);
  if Result then
    AName := Trim(Copy(ADesc, 1, p - 1))
  else
  begin
    AName := Trim(ADesc);   // no numeric token: the whole descriptor is the name
    ASize := 0;
  end;
end;

type
  { #464: the grid's mask editor does the same -- the commit decides about an unfilled mask,
    the editor does not raise on its own way out. }
  TTyValueMaskEdit = class(TTyMaskEdit)
  public
    procedure ValidateEdit; override;
  end;

procedure TTyValueMaskEdit.ValidateEdit;
begin
end;

{ #464: a root row as its 'Key=Value' line, and a line as a row's key and value. A line
  without '=' is a key with no value (TStrings' Names gives it no name either), and is written
  back as it came while the value stays empty. }
function TyValueRowLine(ARow: TTyValueRow): string;
begin
  if ARow.FNoSeparator and (ARow.Value = '') then Result := ARow.Key
  else Result := ARow.Key + '=' + ARow.Value;
end;

procedure TySetRowFromLine(ARow: TTyValueRow; const ALine: string);
var
  p: Integer;
begin
  p := Pos('=', ALine);
  ARow.FNoSeparator := p = 0;
  if p > 0 then
  begin
    ARow.Key := Copy(ALine, 1, p - 1);
    ARow.Value := Copy(ALine, p + 1, MaxInt);
  end
  else
  begin
    ARow.Key := ALine;
    ARow.Value := '';
  end;
end;

{ ---- TTyValueItemProp ---- }

constructor TTyValueItemProp.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FEditorKind := vekText;
  FPickList := TStringList.Create;
  TStringList(FPickList).OnChange := @PickListChanged;
end;

destructor TTyValueItemProp.Destroy;
begin
  FreeAndNil(FPickList);
  inherited Destroy;
end;

procedure TTyValueItemProp.Assign(ASource: TPersistent);
var
  src: TTyValueItemProp;
begin
  if ASource is TTyValueItemProp then
  begin
    src := TTyValueItemProp(ASource);
    FKeyName := src.FKeyName;
    FEditorKind := src.FEditorKind;
    FPickList.Assign(src.FPickList);
    FEditMask := src.FEditMask;
    FMaxLength := src.FMaxLength;
    FReadOnly := src.FReadOnly;
    FTextEditable := src.FTextEditable;
    Changed(False);
  end
  else
    inherited Assign(ASource);
end;

function TTyValueItemProp.GetDisplayName: string;
begin
  if FKeyName <> '' then Result := FKeyName else Result := inherited GetDisplayName;
end;

procedure TTyValueItemProp.ApplyTo(ARow: TTyValueRow);
begin
  if ARow = nil then Exit;
  ARow.EditorKind := FEditorKind;
  ARow.EnumValues := FPickList.Text;
  ARow.EditMask := FEditMask;
  ARow.MaxLength := FMaxLength;
  ARow.ReadOnly := FReadOnly;
  ARow.TextEditable := FTextEditable;
end;

procedure TTyValueItemProp.SetKeyName(const AValue: string);
begin
  if FKeyName = AValue then Exit;
  FKeyName := AValue;
  Changed(False);
end;

procedure TTyValueItemProp.SetEditorKind(AValue: TTyValueEditorKind);
begin
  if FEditorKind = AValue then Exit;
  FEditorKind := AValue;
  Changed(False);
end;

procedure TTyValueItemProp.SetPickList(AValue: TStrings);
begin
  FPickList.Assign(AValue);   // PickListChanged reports it
end;

procedure TTyValueItemProp.PickListChanged(Sender: TObject);
begin
  Changed(False);
end;

procedure TTyValueItemProp.SetEditMask(const AValue: string);
begin
  if FEditMask = AValue then Exit;
  FEditMask := AValue;
  Changed(False);
end;

procedure TTyValueItemProp.SetMaxLength(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FMaxLength = AValue then Exit;
  FMaxLength := AValue;
  Changed(False);
end;

procedure TTyValueItemProp.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue;
  Changed(False);
end;

procedure TTyValueItemProp.SetTextEditable(AValue: Boolean);
begin
  if FTextEditable = AValue then Exit;
  FTextEditable := AValue;
  Changed(False);
end;

{ ---- TTyValueItemProps ---- }

function TTyValueItemProps.GetItem(AIndex: Integer): TTyValueItemProp;
begin
  Result := TTyValueItemProp(inherited Items[AIndex]);
end;

procedure TTyValueItemProps.SetItem(AIndex: Integer; AValue: TTyValueItemProp);
begin
  inherited Items[AIndex] := AValue;
end;

function TTyValueItemProps.Add: TTyValueItemProp;
begin
  Result := TTyValueItemProp(inherited Add);
end;

function TTyValueItemProps.Find(const AKeyName: string): TTyValueItemProp;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if SameText(Items[i].KeyName, AKeyName) then Exit(Items[i]);
  Result := nil;
end;

procedure TTyValueItemProps.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if Owner is TTyCustomValueListEditor then
    TTyCustomValueListEditor(Owner).ItemPropsChanged(TTyValueItemProp(Item));
end;

{ ---- TTyValueListStrings ---- }

constructor TTyValueListStrings.Create(AEditor: TTyCustomValueListEditor);
begin
  inherited Create;
  FEditor := AEditor;
end;

function TTyValueListStrings.GetCount: Integer;
begin
  Result := Length(FEditor.FRoot);
end;

function TTyValueListStrings.Get(Index: Integer): string;
begin
  if (Index < 0) or (Index >= GetCount) then Error(SListIndexError, Index);
  Result := TyValueRowLine(FEditor.FRoot[Index]);
end;

procedure TTyValueListStrings.Put(Index: Integer; const S: string);
var
  r: TTyValueRow;
  oldKey: string;
begin
  if (Index < 0) or (Index >= GetCount) then Error(SListIndexError, Index);
  if FEditor.FEditFlat >= 0 then FEditor.EndEdit(False);   // the row under it changes
  r := FEditor.FRoot[Index];
  oldKey := r.Key;
  TySetRowFromLine(r, S);
  if r.Key <> oldKey then FEditor.ApplyItemProps(r);
  FEditor.RebuildFlat;   // the key column and the order may have changed
  FEditor.Invalidate;
end;

function TTyValueListStrings.GetObject(Index: Integer): TObject;
begin
  if (Index < 0) or (Index >= GetCount) then Error(SListIndexError, Index);
  Result := TObject(FEditor.FRoot[Index].Data);
end;

procedure TTyValueListStrings.PutObject(Index: Integer; AObject: TObject);
begin
  if (Index < 0) or (Index >= GetCount) then Error(SListIndexError, Index);
  FEditor.FRoot[Index].Data := Pointer(AObject);
end;

procedure TTyValueListStrings.Insert(Index: Integer; const S: string);
var
  r: TTyValueRow;
begin
  if (Index < 0) or (Index > GetCount) then Error(SListIndexError, Index);
  r := FEditor.InsertRowAt(Index, '', '');
  TySetRowFromLine(r, S);
  FEditor.ApplyItemProps(r);
  FEditor.RebuildFlat;
end;

procedure TTyValueListStrings.Delete(Index: Integer);
begin
  if (Index < 0) or (Index >= GetCount) then Error(SListIndexError, Index);
  FEditor.DeleteRow(Index);
end;

procedure TTyValueListStrings.Clear;
begin
  FEditor.Clear;
end;

procedure TTyValueListStrings.SetUpdateState(Updating: Boolean);
begin
  if Updating then FEditor.BeginUpdate else FEditor.EndUpdate;
end;

{ ---- TTyValueEdit ---- }

function TTyValueEdit.RightReserve(APPI: Integer): Integer;
begin
  { The trailing "…" (or drop) button slot: 18 logical px at classic, --icon-size at modern
    density. }
  if FShowEllipsis or FShowDropButton then
    Result := MulDiv(TyDensityIconSlot(ActiveController, 18), APPI, 96)
  else Result := 0;
end;

procedure TTyValueEdit.PaintTrailing(APainter: TTyPainter; const AZone: TRect;
  const AStyle: TTyStyleSet);
begin
  if FShowDropButton then
  begin
    APainter.DrawDropChevron(AZone, AStyle.TextColor);   { #464 }
    Exit;
  end;
  if not FShowEllipsis then Exit;
  APainter.DrawText(AZone, '…', AStyle.FontName, ResolveFontSize(AStyle) + 2, 700,
    AStyle.TextColor, taCenter, tlCenter, False);
end;

{ Scrub an insertion (typing / paste / IME) down to a valid number fragment. Called after any
  selected text is removed, so Text/CaretPos are the residual state: a '-' is accepted only at the
  very front and only once; a '.' only for vnmFloat and only once; everything non-digit is dropped. }
function TTyValueEdit.FilterInsert(const AText: string): string;
var i: Integer; ch: Char; hasDot, hasMinus, atFront: Boolean;
begin
  if FNumericMode = vnmNone then Exit(inherited FilterInsert(AText));
  Result := '';
  hasDot   := Pos('.', Text) > 0;
  hasMinus := Pos('-', Text) > 0;
  atFront  := CaretPos = 0;
  for i := 1 to Length(AText) do
  begin
    ch := AText[i];
    if (ch >= '0') and (ch <= '9') then
      Result := Result + ch
    else if (ch = '-') and atFront and (Result = '') and not hasMinus then
    begin
      Result := Result + ch; hasMinus := True;   // a single leading minus
    end
    else if (ch = '.') and (FNumericMode = vnmFloat) and not hasDot then
    begin
      Result := Result + ch; hasDot := True;      // one decimal point (float only)
    end;
    // any other character (letters, extra sign/dot, multi-byte) is dropped
  end;
end;

procedure TTyValueEdit.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FShowDropButton and (Button = mbLeft)
    and PtInRect(TrailingZone(Font.PixelsPerInch), Point(X, Y)) then
  begin
    if Assigned(FOnDropDown) then FOnDropDown(Self);   { #464 }
    Exit;
  end;
  if FShowEllipsis and (Button = mbLeft)
    and PtInRect(TrailingZone(Font.PixelsPerInch), Point(X, Y)) then
  begin
    if Assigned(FOnEllipsis) then FOnEllipsis(Self);
    Exit;   // the "…" button consumed the click — don't move the caret / select
  end;
  inherited MouseDown(Button, Shift, X, Y);
end;

{ ---- TTyValueRow ---- }

constructor TTyValueRow.Create;
begin
  inherited Create;
  EditorKind := vekText;
  TextColor := clDefault;
  ImageIndex := -1;
  Expanded := True;
end;

destructor TTyValueRow.Destroy;
var i: Integer;
begin
  for i := 0 to High(FChildren) do FChildren[i].Free;
  inherited Destroy;
end;

function TTyValueRow.GetChild(AIndex: Integer): TTyValueRow;
begin
  if (AIndex >= 0) and (AIndex <= High(FChildren)) then Result := FChildren[AIndex] else Result := nil;
end;

function TTyValueRow.AddChild(const AKey, AValue: string): TTyValueRow;
begin
  Result := TTyValueRow.Create;
  Result.Key := AKey;
  Result.Value := AValue;
  Result.FParent := Self;
  SetLength(FChildren, Length(FChildren) + 1);
  FChildren[High(FChildren)] := Result;
end;

function TTyValueRow.ChildCount: Integer;
begin
  Result := Length(FChildren);
end;

function TTyValueRow.HasChildren: Boolean;
begin
  Result := Length(FChildren) > 0;
end;

function TTyValueRow.EffectiveKey: string;
begin
  if DisplayKey <> '' then Result := DisplayKey else Result := Key;
end;

function TTyValueRow.EffectiveValue: string;
begin
  if DisplayValue <> '' then Result := DisplayValue else Result := Value;
end;

{ ---- TTyCustomValueListEditor ---- }

constructor TTyCustomValueListEditor.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { #164: its typing and dragging are its own -- the editors and the divider. }
  FTypeToFind := False;
  FDragSelect := False;
  FItemsStreamed := False;   // #167: the rows are written instead (DefineProperties)
  FEditFlat := -1;
  FPaintRow := -1;
  FEditCol := 1;      // the value column: what an edit meant before the key became editable
  FColorDlgRow := nil;
  FKeyColumnWidth := 110;
  FIndent := 14;
  FEditor := TTyValueEdit.Create(Self);
  FEditor.Parent := Self;
  FEditor.Visible := False;
  FEditor.TabStop := False;
  FEditor.ControlStyle := FEditor.ControlStyle + [csNoDesignVisible];
  FEditor.OnKeyDown := @EditorKeyDown;
  FEditor.OnExit := @EditorExit;
  FEditor.OnEllipsis := @EditorEllipsis;
  FEditor.OnDropDown := @EditorDropDown;
  { #464 }
  FMaskEditor := TTyValueMaskEdit.Create(Self);
  FMaskEditor.Parent := Self;
  FMaskEditor.Visible := False;
  FMaskEditor.TabStop := False;
  FMaskEditor.ControlStyle := FMaskEditor.ControlStyle + [csNoDesignVisible];
  FMaskEditor.OnKeyDown := @EditorKeyDown;
  FMaskEditor.OnExit := @EditorExit;
  FItemProps := TTyValueItemProps.Create(Self, TTyValueItemProp);
  FStrings := TTyValueListStrings.Create(Self);
  FTitleCaptions := TStringList.Create;
  TStringList(FTitleCaptions).OnChange := @TitleCaptionsChanged;
end;

destructor TTyCustomValueListEditor.Destroy;
begin
  Application.RemoveAsyncCalls(Self);   // cancel a pending deferred "more…" colour dialog
  FreeAndNil(FDropPopup);   // free the popup (its form) before the lists it only parented
  FreeAndNil(FEnumList);
  FreeAndNil(FColorList);
  FreeRows;
  FreeAndNil(FStrings);
  FreeAndNil(FItemProps);
  FreeAndNil(FTitleCaptions);
  inherited Destroy;
end;

procedure TTyCustomValueListEditor.EditingDone;
begin
  if (FEditFlat >= 0) or FDropMode or FInDialog then Exit;
  inherited EditingDone;
end;

procedure TTyCustomValueListEditor.FreeRows;
var i: Integer;
begin
  for i := 0 to High(FRoot) do FRoot[i].Free;
  SetLength(FRoot, 0);
  SetLength(FFlatRow, 0);
  SetLength(FFlatLevel, 0);
end;

procedure TTyCustomValueListEditor.AppendFlat(ARow: TTyValueRow; ALevel: Integer);
var i, n: Integer;
begin
  if ARow.Hidden or ARow.FFilterHidden then Exit;   // and everything below it
  n := Length(FFlatRow);
  SetLength(FFlatRow, n + 1);
  SetLength(FFlatLevel, n + 1);
  FFlatRow[n] := ARow;
  FFlatLevel[n] := ALevel;
  if ARow.Expanded then
    for i := 0 to ARow.ChildCount - 1 do
      AppendFlat(ARow.Child[i], ALevel + 1);
end;

procedure TTyCustomValueListEditor.RebuildFlat(AForce: Boolean);
var i, j, newIdx: Integer; sel: TTyValueRow; picked: array of TTyValueRow;
begin
  if FRebuilding then Exit;
  if (FUpdateCount > 0) and not AForce then
  begin
    FUpdatePending := True;   // EndUpdate does it
    Exit;
  end;
  FUpdatePending := False;
  if FEditFlat >= 0 then EndEdit(True);   // commit before the flat indices change
  FRebuilding := True;
  try
    { Remember the selected ROW OBJECT so we can re-pin the selection by identity, not by
      position: expand/collapse/add/delete renumber the flat rows, and the base only clamps
      FItemIndex on a shrink — an expand would silently leave it pointing at a different row. }
    sel := nil;
    if (ItemIndex >= 0) and (ItemIndex <= High(FFlatRow)) then
      sel := FFlatRow[ItemIndex];
    { The multi-selection the same way (#123/#124): by row object. }
    SetLength(picked, 0);
    if MultiSelect then
      for i := 0 to High(FFlatRow) do
        if Selected[i] then
        begin
          SetLength(picked, Length(picked) + 1);
          picked[High(picked)] := FFlatRow[i];
        end;
    if FSortRows then SortRoots;
    MarkFilter;
    SetLength(FFlatRow, 0);
    SetLength(FFlatLevel, 0);
    for i := 0 to High(FRoot) do
      AppendFlat(FRoot[i], 0);
    { Keep the base row count in sync (drives RowAtY / scrolling); content is drawn from FFlat. }
    Items.BeginUpdate;
    try
      Items.Clear;
      for i := 0 to High(FFlatRow) do Items.Add(FFlatRow[i].EffectiveKey);
    finally
      Items.EndUpdate;
    end;
    { Re-pin selection to the same row (or clear it if that row scrolled out of the tree,
      e.g. its parent collapsed). Silent: only the position moved, the selection set didn't. }
    newIdx := -1;
    if sel <> nil then
      for i := 0 to High(FFlatRow) do
        if FFlatRow[i] = sel then begin newIdx := i; Break; end;
    SetItemIndexSilent(newIdx);
    for j := 0 to High(picked) do
      for i := 0 to High(FFlatRow) do
        if FFlatRow[i] = picked[j] then begin SetSelectedSilent(i, True); Break; end;
  finally
    FRebuilding := False;
  end;
  Invalidate;
end;

function TTyCustomValueListEditor.Dp(ALogical: Integer): Integer;
begin
  Result := MulDiv(ALogical, Font.PixelsPerInch, 96);
end;

function TTyCustomValueListEditor.ContentLeftDp: Integer;
var r: Integer;
begin
  { RowContentBounds, what RenderTo hands PaintItemContent as the row: the hit tests and the
    editor follow ScrollWidth's sideways scroll the paint does (#124). }
  RowContentBounds(ClientWidth, Font.PixelsPerInch, Result, r);
end;

function TTyCustomValueListEditor.ContentTopDp: Integer;
begin
  Result := ContentTopOffset;
end;

function TTyCustomValueListEditor.ContentRightDp: Integer;
var l: Integer;
begin
  RowContentBounds(ClientWidth, Font.PixelsPerInch, l, Result);   // see ContentLeftDp
end;

function TTyCustomValueListEditor.ColumnSplit(ALeft, ARight, APPI: Integer): Integer;
var lo, hi: Integer;
begin
  lo := ALeft + MulDiv(24, APPI, 96);
  hi := Max(lo, ARight - MulDiv(40, APPI, 96));
  Result := EnsureRange(ALeft + MulDiv(FKeyColumnWidth, APPI, 96), lo, hi);
end;

function TTyCustomValueListEditor.SplitXDp: Integer;
begin
  Result := ColumnSplit(ContentLeftDp, ContentRightDp, Font.PixelsPerInch);
end;

function TTyCustomValueListEditor.CellRect(AFlat, ACol: Integer): TRect;
var sh, rowTop, splitX: Integer;
begin
  sh := Dp(ItemHeight);
  if sh < 1 then sh := 1;
  rowTop := ContentTopDp + (AFlat - TopIndex) * sh;
  splitX := SplitXDp;
  if ACol = 0 then
    Result := Rect(ContentLeftDp, rowTop, splitX, rowTop + sh)
  else
    Result := Rect(splitX, rowTop, ContentRightDp, rowTop + sh);
end;

function TTyCustomValueListEditor.FlatAtY(AY: Integer): Integer;
var sh: Integer;
begin
  sh := Dp(ItemHeight);
  if sh < 1 then Exit(-1);
  if (doColumnTitles in FDisplayOptions) and (AY < ContentTopDp) then Exit(-1);
  Result := TopIndex + (AY - ContentTopDp) div sh;
  if (Result < 0) or (Result > High(FFlatRow)) then Result := -1;
end;

function TTyCustomValueListEditor.TriangleHit(AFlat, AX: Integer): Boolean;
var tx, indent: Integer;
begin
  Result := False;
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  if not FFlatRow[AFlat].HasChildren then Exit;
  indent := Dp(TyDensityIconSlot(ActiveController, FIndent));
  tx := ContentLeftDp + FFlatLevel[AFlat] * indent;
  Result := (AX >= tx) and (AX < tx + indent);
end;

function TTyCustomValueListEditor.OverSplit(AX: Integer): Boolean;
begin
  Result := Abs(AX - SplitXDp) <= Dp(3);
end;

function TTyCustomValueListEditor.SplitHit(AX, AY: Integer): Boolean;
var flat: Integer;
begin
  Result := OverSplit(AX);
  if not Result then Exit;
  flat := FlatAtY(AY);
  if (flat >= 0) and FFlatRow[flat].Heading then Result := False;
end;

{ ---- data API (root rows) ---- }

function TTyCustomValueListEditor.RowLines: TStringList;
var i: Integer;
begin
  Result := TStringList.Create;
  for i := 0 to High(FRoot) do
    Result.Add(TyValueRowLine(FRoot[i]));   { #464: a line without '=' comes back as it was }
end;

procedure TTyCustomValueListEditor.WriteRowLines(Writer: TWriter);
var
  lines: TStringList;
  i: Integer;
begin
  lines := RowLines;
  try
    Writer.WriteListBegin;
    for i := 0 to lines.Count - 1 do Writer.WriteString(lines[i]);
    Writer.WriteListEnd;
  finally
    lines.Free;
  end;
end;

procedure TTyCustomValueListEditor.DefineProperties(Filer: TFiler);
var
  mine, theirs: TStringList;
  has: Boolean;
begin
  inherited DefineProperties(Filer);
  mine := RowLines;
  try
    has := mine.Count > 0;
    if Filer.Ancestor is TTyCustomValueListEditor then
    begin
      theirs := TTyCustomValueListEditor(Filer.Ancestor).RowLines;
      try
        has := not mine.Equals(theirs);
      finally
        theirs.Free;
      end;
    end;
  finally
    mine.Free;
  end;
  { Write-only under Items' own name: reading, the path walks into the published Items, whose
    lines Loaded turns into rows -- so a form file still opens in a version without this. Only
    where Items IS published: a descendant that keeps it to itself (the property grid builds its
    rows from the object it inspects) would write a path its own form file cannot read. }
  if IsPublishedProp(Self, 'Items') then
    Filer.DefineProperty('Items.Strings', nil, @WriteRowLines, has);
end;

procedure TTyCustomValueListEditor.Loaded;
var
  lines: TStringList;
  i, p: Integer;
  vr: TTyValueRow;
begin
  inherited Loaded;
  if (Items.Count = 0) or (Length(FRoot) > 0) then Exit;
  lines := TStringList.Create;
  try
    lines.Assign(Items);
    for i := 0 to lines.Count - 1 do
    begin
      vr := TTyValueRow.Create;
      TySetRowFromLine(vr, lines[i]);
      ApplyItemProps(vr);   { #464 }
      SetLength(FRoot, Length(FRoot) + 1);
      FRoot[High(FRoot)] := vr;
    end;
  finally
    lines.Free;
  end;
  RebuildFlat;
end;

function TTyCustomValueListEditor.AddRow(const AKey, AValue: string): TTyValueRow;
begin
  Result := TTyValueRow.Create;
  Result.Key := AKey;
  Result.Value := AValue;
  SetLength(FRoot, Length(FRoot) + 1);
  FRoot[High(FRoot)] := Result;
  ApplyItemProps(Result);   { #464 }
  RebuildFlat;
end;

function TTyCustomValueListEditor.InsertRowAt(AIndex: Integer;
  const AKey, AValue: string): TTyValueRow;
var
  i: Integer;
begin
  if AIndex < 0 then AIndex := 0;
  if AIndex > Length(FRoot) then AIndex := Length(FRoot);
  Result := TTyValueRow.Create;
  Result.Key := AKey;
  Result.Value := AValue;
  SetLength(FRoot, Length(FRoot) + 1);
  for i := High(FRoot) downto AIndex + 1 do FRoot[i] := FRoot[i - 1];
  FRoot[AIndex] := Result;
  ApplyItemProps(Result);   { #464 }
  RebuildFlat;
end;

function TTyCustomValueListEditor.CurrentRootIndex: Integer;
var
  r: TTyValueRow;
  i: Integer;
begin
  Result := -1;
  if (ItemIndex < 0) or (ItemIndex > High(FFlatRow)) then Exit;
  r := FFlatRow[ItemIndex];
  while (r <> nil) and (r.Parent <> nil) do r := r.Parent;
  for i := 0 to High(FRoot) do
    if FRoot[i] = r then Exit(i);
end;

function TTyCustomValueListEditor.InsertRow(const AKey, AValue: string;
  AAppend: Boolean = True): Integer;
var
  at: Integer;
begin
  if AAppend then
  begin
    AddRow(AKey, AValue);
    Exit(High(FRoot));
  end;
  at := CurrentRootIndex;
  if at < 0 then at := 0;    // nothing selected: LCL's current row on a fresh grid is the top
  InsertRowAt(at, AKey, AValue);
  Result := at;
end;

procedure TTyCustomValueListEditor.Clear;
begin
  if FEditFlat >= 0 then EndEdit(False);
  FreeRows;
  RebuildFlat(True);   // inside BeginUpdate too: the rows are gone
end;

function TTyCustomValueListEditor.GetRowCount: Integer;
begin
  Result := Length(FRoot);
end;

procedure TTyCustomValueListEditor.SetRowCount(AValue: Integer);
var
  i: Integer;
begin
  if AValue < 0 then AValue := 0;
  if AValue = Length(FRoot) then Exit;
  if FEditFlat >= 0 then EndEdit(False);
  { Trim from the END, so shrinking keeps the rows the caller built first. Each dropped row
    owns its children, so it has to be freed, not just unlinked. }
  for i := AValue to High(FRoot) do FRoot[i].Free;
  i := Length(FRoot);
  SetLength(FRoot, AValue);
  while i < AValue do
  begin
    FRoot[i] := TTyValueRow.Create;   // grown rows are blank; the caller names them
    Inc(i);
  end;
  RebuildFlat(True);   // inside BeginUpdate too: trimmed rows are gone
end;

function TTyCustomValueListEditor.DisplayRowCount: Integer;
begin
  Result := Length(FFlatRow);
end;

function TTyCustomValueListEditor.VisibleRowCount: Integer;
var
  sh, avail, touching, rest: Integer;
begin
  Result := 0;
  sh := Dp(ItemHeight);
  if sh < 1 then Exit;
  { Height, not ClientHeight -- the same headless note TTyListBox.VisibleRows carries: without
    a native handle ClientHeight lags SetBounds, and this control is borderless so at run time
    the two agree. The first row starts below the style's top padding, so that is not viewport. }
  avail := Height - ContentTopDp;
  if avail <= 0 then Exit;
  touching := (avail + sh - 1) div sh;      // a partially visible last row still touches
  rest := Length(FFlatRow) - TopIndex;      // rows left below the scroll position
  if rest < 0 then rest := 0;
  if touching > rest then touching := rest;
  { One LESS than the rows on screen (see the declaration): the overlap row that makes PageDown
    leave the seam row visible. Dropped when the whole list fits, mirroring LCL. }
  Result := touching - 1;
  if ContentTopDp + Length(FFlatRow) * sh <= Height then Inc(Result);
  if Result < 0 then Result := 0;
end;

procedure TTyCustomValueListEditor.UpdateRows;
begin
  RebuildFlat;
end;

function TTyCustomValueListEditor.Row(AIndex: Integer): TTyValueRow;
begin
  if (AIndex >= 0) and (AIndex <= High(FRoot)) then Result := FRoot[AIndex] else Result := nil;
end;

function TTyCustomValueListEditor.GetKey(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex <= High(FRoot)) then Result := FRoot[AIndex].Key else Result := '';
end;

{ The PROGRAMMATIC rename path (LCL: valedit.pas:1084, SetKey = `Cells[0,Index]:=Value`).

  It deliberately does NOT consult keyUnique, and that is LCL's shape, not an oversight:
  over there the uniqueness check lives ONLY in the editor path (ValidateEntry, :1614),
  so `VLE.Keys[i] := name` rewrites a colliding key too. keyUnique polices the USER's
  gesture (CommitKeyEdit above); the API is the host's own responsibility -- the same
  split as ReadOnly, which stops the editor but not this write (nor SetValueFromIndex's).
  Routing this through CommitKeyEdit instead would make the two flags gate the API the
  moment somebody turned them on for the UI, which is exactly the coupling LCL avoids.

  Out of range is a no-op like SetValueFromIndex, and for the same reason: the row form
  addresses EXISTING rows only, and must never manufacture one from a stray index.
  A committed rename fires OnKeyChanged whichever path it took -- programmatic value
  writes report through OnValueChanged, so a programmatic rename reporting through
  OnKeyChanged is the same contract on the other column. }
procedure TTyCustomValueListEditor.SetKey(AIndex: Integer; const AValue: string);
var sel: TTyValueRow;
begin
  if (AIndex < 0) or (AIndex > High(FRoot)) then Exit;
  if FRoot[AIndex].Key = AValue then Exit;
  FRoot[AIndex].Key := AValue;
  sel := FRoot[AIndex];
  ApplyItemProps(sel);   { #464 }
  if FSortRows then RebuildFlat;   // its place in the order moved with its name
  Invalidate;
  if Assigned(FOnKeyChanged) then FOnKeyChanged(Self, sel);
end;

function TTyCustomValueListEditor.GetValueFromIndex(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex <= High(FRoot)) then Result := FRoot[AIndex].Value else Result := '';
end;

{ The row-numbered setter addresses EXISTING rows only -- out of range is a no-op. It must NOT
  grow the list the way the keyed setter does, or a stray index would append an empty-keyed row. }
procedure TTyCustomValueListEditor.SetValueFromIndex(AIndex: Integer; const AValue: string);
var
  r: TTyValueRow;
  txt: string;
begin
  if (AIndex < 0) or (AIndex > High(FRoot)) then Exit;
  r := FRoot[AIndex];
  if r.Value = AValue then Exit;
  txt := AValue;
  if not CanCommitValue(r, txt) then begin Invalidate; Exit; end;
  if not RowExists(r) or (r.Value = txt) then begin Invalidate; Exit; end;
  r.Value := txt;
  Invalidate;
  if Assigned(FOnValueChanged) then FOnValueChanged(Self, r);
end;

{ Key matching FOLDS CASE, as on LCL: TValueListEditor resolves the key through
  Strings.IndexOfName (valedit.pas:1094), which compares with TStringList.DoCompareText on a
  list whose CaseSensitive is never set -- i.e. False. Comparing with '=' here would compile and
  then read '' for a ported Values['height'] whose row is keyed 'Height'. }
function TTyCustomValueListEditor.GetValue(const AKey: string): string;
var i: Integer;
begin
  for i := 0 to High(FRoot) do
    if SameText(FRoot[i].Key, AKey) then Exit(FRoot[i].Value);
  Result := '';
end;

{ Writing an UNKNOWN key APPENDS that row, as on LCL, where the setter falls through to
  Strings.Add (valedit.pas:1110-1114) -- ported code populates the editor by assigning to keys
  that do not exist yet, and dropping those writes would be silent data loss. The append is a
  row ADD, not a value CHANGE, so it stays silent like AddRow / InsertRow: OnValueChanged
  reports which EXISTING row changed and has no prior row to name here. }
procedure TTyCustomValueListEditor.SetValue(const AKey, AValue: string);
var i: Integer;
begin
  for i := 0 to High(FRoot) do
    if SameText(FRoot[i].Key, AKey) then begin SetValueFromIndex(i, AValue); Exit; end;
  AddRow(AKey, AValue);   // (key, value) -- see AddRow's declaration, not the other order
end;

procedure TTyCustomValueListEditor.DeleteRow(AIndex: Integer);
var i: Integer;
begin
  if (AIndex < 0) or (AIndex > High(FRoot)) then Exit;
  if FEditFlat >= 0 then EndEdit(False);
  FRoot[AIndex].Free;
  for i := AIndex to High(FRoot) - 1 do FRoot[i] := FRoot[i + 1];
  SetLength(FRoot, Length(FRoot) - 1);
  RebuildFlat(True);   // inside BeginUpdate too: the row is gone
end;

procedure TTyCustomValueListEditor.SetExpanded(ARow: TTyValueRow; AExpanded: Boolean);
begin
  if ARow = nil then Exit;
  if ARow.Expanded = AExpanded then Exit;
  ARow.Expanded := AExpanded;
  RebuildFlat;
end;

procedure TTyCustomValueListEditor.SetTitleCaptions(AValue: TStrings);
begin
  if AValue = FTitleCaptions then Exit;
  if AValue = nil then FTitleCaptions.Clear else FTitleCaptions.Assign(AValue);
end;

procedure TTyCustomValueListEditor.TitleCaptionsChanged(Sender: TObject);
begin
  if doColumnTitles in FDisplayOptions then Invalidate;
end;

procedure TTyCustomValueListEditor.SetDisplayOptions(AValue: TTyValueListDisplayOptions);
begin
  if AValue = FDisplayOptions then Exit;
  FDisplayOptions := AValue;
  UpdateScrollBar;
  RepositionEditor;
  Invalidate;
end;

procedure TTyCustomValueListEditor.SetKeyColumnWidth(AValue: Integer);
begin
  if AValue < 16 then AValue := 16;
  if FKeyColumnWidth = AValue then Exit;
  FKeyColumnWidth := AValue;
  if FEditFlat >= 0 then FEditor.BoundsRect := CellRect(FEditFlat, FEditCol);
  Invalidate;
end;

{ LCL normalises the same way (valedit.pas:1035-1039): keyAdd pulls keyEdit in with it, because a
  blank row you cannot name is not a row anybody wanted. So `KeyOptions := [keyAdd]` READS BACK as
  [keyEdit, keyAdd] -- deliberate, and pinned by a test, since a setter that silently rewrites its
  argument is exactly the kind of thing a later refactor "tidies away". }
procedure TTyCustomValueListEditor.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly = AValue then Exit;
  FReadOnly := AValue;
  { An editor already open would otherwise stay open and still commit (#124). }
  if AValue and ((FEditFlat >= 0) or FDropMode) then EndEdit(False);
end;

procedure TTyCustomValueListEditor.SetSortRows(AValue: Boolean);
begin
  if FSortRows = AValue then Exit;
  FSortRows := AValue;
  if AValue then RebuildFlat;   // switching it off keeps the order the rows are in
end;

{ Stable, so rows that share a key keep the order they were added in; case-insensitive, as a
  TStringList sorts. }
procedure TTyCustomValueListEditor.SortRoots;
var
  i, j: Integer;
  r: TTyValueRow;
begin
  for i := 1 to High(FRoot) do
  begin
    r := FRoot[i];
    j := i - 1;
    while (j >= 0) and (AnsiCompareText(FRoot[j].EffectiveKey, r.EffectiveKey) > 0) do
    begin
      FRoot[j + 1] := FRoot[j];
      Dec(j);
    end;
    FRoot[j + 1] := r;
  end;
end;

procedure TTyCustomValueListEditor.SetKeyOptions(AValue: TTyKeyOptions);
begin
  if keyAdd in AValue then Include(AValue, keyEdit);
  if FKeyOptions = AValue then Exit;
  FKeyOptions := AValue;
  { A key edit already open stops being legal the moment keyEdit goes away -- committing it
    afterwards would apply a rename through a switch the app has just turned off. }
  if (FEditFlat >= 0) and (FEditCol = 0) and not (keyEdit in FKeyOptions) then EndEdit(False);
end;

procedure TTyCustomValueListEditor.SetImages(const AValue: TCustomImageList);
begin
  if FImages = AValue then Exit;
  if FImages <> nil then FImages.RemoveFreeNotification(Self);
  FImages := AValue;
  if FImages <> nil then FImages.FreeNotification(Self);
  Invalidate;
end;

procedure TTyCustomValueListEditor.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FImages) then FImages := nil;
end;

{ ---- rows by path, expansion, filter, batch ---- }

procedure TTyCustomValueListEditor.BeginUpdate;
begin
  Inc(FUpdateCount);
end;

procedure TTyCustomValueListEditor.EndUpdate;
begin
  if FUpdateCount = 0 then Exit;   // one too many: nothing to end
  Dec(FUpdateCount);
  if (FUpdateCount = 0) and FUpdatePending then RebuildFlat;
end;

function TTyCustomValueListEditor.RowPath(ARow: TTyValueRow): string;
var p: TTyValueRow;
begin
  Result := '';
  if ARow = nil then Exit;
  if ARow.Heading then Result := '@' + ARow.Key else Result := ARow.Key;
  p := ARow.Parent;
  while p <> nil do
  begin
    { A heading groups rows; it is not one of the things they are a part of. }
    if not p.Heading then
    begin
      if Copy(Result, 1, 1) = '[' then Result := p.Key + Result   // 'Items' + '[0]'
      else Result := p.Key + '.' + Result;
    end;
    p := p.Parent;
  end;
end;

function TTyCustomValueListEditor.FindRow(const APath: string): TTyValueRow;

  function Find(R: TTyValueRow): TTyValueRow;
  var j: Integer;
  begin
    if SameText(RowPath(R), APath) then Exit(R);
    Result := nil;
    for j := 0 to R.ChildCount - 1 do
    begin
      Result := Find(R.Child[j]);
      if Result <> nil then Exit;
    end;
  end;

var i: Integer;
begin
  Result := nil;
  if APath = '' then Exit;
  for i := 0 to High(FRoot) do
  begin
    Result := Find(FRoot[i]);
    if Result <> nil then Exit;
  end;
end;

function TTyCustomValueListEditor.DisplayRow(AIndex: Integer): TTyValueRow;
begin
  if (AIndex >= 0) and (AIndex <= High(FFlatRow)) then Result := FFlatRow[AIndex]
  else Result := nil;
end;

function TTyCustomValueListEditor.DisplayIndexOf(ARow: TTyValueRow): Integer;
var i: Integer;
begin
  Result := -1;
  if ARow = nil then Exit;
  for i := 0 to High(FFlatRow) do
    if FFlatRow[i] = ARow then Exit(i);
end;

function TTyCustomValueListEditor.SelectedRow: TTyValueRow;
begin
  Result := DisplayRow(ItemIndex);
end;

procedure TTyCustomValueListEditor.SaveExpanded(APaths: TStrings);

  procedure Each(R: TTyValueRow);
  var
    j, at: Integer;
    p: string;
    open: Boolean;
  begin
    if R.HasChildren then
    begin
      p := RowPath(R);
      if p <> '' then
      begin
        { While a filter is set, what the row goes back to when it is cleared. }
        if R.FFilterSeen then open := R.FPreFilterExpanded else open := R.Expanded;
        at := APaths.IndexOf(p);
        if open then
        begin
          if at < 0 then APaths.Add(p);
        end
        else if at >= 0 then
          APaths.Delete(at);
      end;
    end;
    for j := 0 to R.ChildCount - 1 do Each(R.Child[j]);
  end;

var i: Integer;
begin
  if APaths = nil then Exit;
  APaths.BeginUpdate;
  try
    for i := 0 to High(FRoot) do Each(FRoot[i]);
  finally
    APaths.EndUpdate;
  end;
end;

procedure TTyCustomValueListEditor.RestoreExpanded(APaths: TStrings);
var filtering: Boolean;

  procedure Each(R: TTyValueRow);
  var
    j: Integer;
    p: string;
  begin
    if R.HasChildren then
    begin
      p := RowPath(R);
      if p <> '' then
      begin
        R.Expanded := APaths.IndexOf(p) >= 0;
        if filtering then
        begin
          { This is the state the filter gives back; it may still open the row for a match. }
          R.FFilterSeen := True;
          R.FPreFilterExpanded := R.Expanded;
          R.FFilterOpened := False;
        end;
      end;
    end;
    for j := 0 to R.ChildCount - 1 do Each(R.Child[j]);
  end;

var i: Integer;
begin
  if APaths = nil then Exit;
  filtering := Trim(FFilterText) <> '';
  for i := 0 to High(FRoot) do Each(FRoot[i]);
  RebuildFlat;
end;

function TTyCustomValueListEditor.RowMatchesFilter(ARow: TTyValueRow; const AFilter: string): Boolean;
begin
  Result := not ARow.Heading and ((Pos(AFilter, UTF8LowerCase(ARow.Key)) > 0)
    or (Pos(AFilter, UTF8LowerCase(ARow.DisplayKey)) > 0));
end;

function TTyCustomValueListEditor.FilterMatch(ARow: TTyValueRow; const AFilter: string): Boolean;
begin
  Result := RowMatchesFilter(ARow, AFilter);
  if Assigned(FOnFilterRow) then FOnFilterRow(Self, ARow, AFilter, Result);
end;

procedure TTyCustomValueListEditor.MarkFilter;
var
  f: string;
  i: Integer;

  { True when R or a row below it matches. }
  function Mark(R: TTyValueRow; AUnderMatch: Boolean): Boolean;
  var
    own, below: Boolean;
    j: Integer;
  begin
    { A row the application has hidden is out whatever the filter says, the rows below it
      too, and it is no match for the rows above it. }
    if R.Hidden then Exit(False);
    own := FilterMatch(R, f);
    below := False;
    for j := 0 to R.ChildCount - 1 do
      if Mark(R.Child[j], AUnderMatch or own) then below := True;
    R.FFilterHidden := not (own or below or AUnderMatch);
    { Opened for a match below it, once for each text: the user may close it again. }
    if below and not R.FFilterOpened then
    begin
      R.FFilterOpened := True;
      if not R.Expanded then
      begin
        if not R.FFilterSeen then
        begin
          R.FFilterSeen := True;   // a row made after the filter was set: closed is how it was made
          R.FPreFilterExpanded := False;
        end;
        R.Expanded := True;
      end;
    end;
    Result := own or below;
  end;

begin
  f := UTF8LowerCase(Trim(FFilterText));
  if f = '' then Exit;
  for i := 0 to High(FRoot) do Mark(FRoot[i], False);
end;

procedure TTyCustomValueListEditor.SetFilterText(const AValue: string);
var
  wasOn, nowOn: Boolean;

  procedure Each(R: TTyValueRow);
  var j: Integer;
  begin
    if nowOn then
    begin
      if not wasOn then
      begin
        R.FFilterSeen := True;   // what the row goes back to when the filter is cleared
        R.FPreFilterExpanded := R.Expanded;
      end;
      R.FFilterOpened := False;  // another text opens the rows above its matches again
    end
    else
    begin
      if R.FFilterSeen then R.Expanded := R.FPreFilterExpanded;
      R.FFilterSeen := False;
      R.FFilterOpened := False;
      R.FFilterHidden := False;
    end;
    for j := 0 to R.ChildCount - 1 do Each(R.Child[j]);
  end;

var i, at, shown: Integer;
begin
  if FFilterText = AValue then Exit;
  wasOn := Trim(FFilterText) <> '';
  nowOn := Trim(AValue) <> '';
  if not (wasOn or nowOn) then
  begin
    FFilterText := AValue;   // one blank text for another
    Exit;
  end;
  FFilterText := AValue;
  for i := 0 to High(FRoot) do Each(FRoot[i]);
  RebuildFlat;   // commits an edit in progress first, as every rebuild does
  { Another search starts at the top, with the current row in view when it is still shown. }
  TopIndex := 0;
  at := ItemIndex;
  shown := VisibleRowCount;
  if shown < 1 then shown := 1;
  if at >= shown then TopIndex := at - shown + 1;
end;

{ ---- inline editor ---- }

procedure TTyCustomValueListEditor.CommitEditor(AFlat: Integer; const AText: string);
begin
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  CommitEditorRow(FFlatRow[AFlat], AText);
end;

function TTyCustomValueListEditor.KeyCollides(ARow: TTyValueRow; const AKey: string): Boolean;
var
  i: Integer;
  p, sib: TTyValueRow;
begin
  Result := False;
  { An empty name collides with nothing -- LCL skips empty Names[] the same way. Otherwise the
    blank rows keyAdd inserts would refuse to coexist, and two of them is the normal state of a
    list somebody is filling in. }
  if (ARow = nil) or (AKey = '') then Exit;
  p := ARow.Parent;
  if p = nil then
  begin
    for i := 0 to High(FRoot) do
      if (FRoot[i] <> ARow) and (FRoot[i].Key <> '') and SameText(FRoot[i].Key, AKey) then Exit(True);
  end
  else
    for i := 0 to p.ChildCount - 1 do
    begin
      sib := p.Child[i];
      if (sib <> ARow) and (sib.Key <> '') and SameText(sib.Key, AKey) then Exit(True);
    end;
end;

function TTyCustomValueListEditor.CommitKeyEdit(ARow: TTyValueRow; const AText: string): Boolean;
begin
  Result := True;
  if ARow = nil then Exit;
  if ARow.Key = AText then Exit;                 // unchanged: not a rename, and never a collision
  if (keyUnique in FKeyOptions) and KeyCollides(ARow, AText) then
  begin
    Result := False;
    if Assigned(FOnKeyRejected) then FOnKeyRejected(Self, ARow, AText);
    Invalidate;                                  // repaint the key cell the editor was covering
    Exit;
  end;
  ARow.Key := AText;
  ApplyItemProps(ARow);   { #464 }
  if FSortRows then RebuildFlat;   // see SetKey
  if Assigned(FOnKeyChanged) then FOnKeyChanged(Self, ARow);
  Invalidate;
end;

{ Commit by row IDENTITY (not flat index) — used by the deferred colour dialog, which must survive
  the row being renumbered/scrolled across the async + modal boundary. }
procedure TTyCustomValueListEditor.CommitEditorRow(ARow: TTyValueRow; const AText: string);
var
  txt: string;
begin
  if (ARow = nil) or (ARow.Value = AText) then Exit;
  txt := AText;
  { The veto (and the descendant's chance to store the value) comes BEFORE the row moves, so a
    refusal leaves nothing to undo. Re-check the row afterwards: the hook is foreign code. }
  if not CanCommitValue(ARow, txt) then begin Invalidate; Exit; end;
  if not RowExists(ARow) or (ARow.Value = txt) then begin Invalidate; Exit; end;
  ARow.Value := txt;
  if Assigned(FOnValueChanged) then FOnValueChanged(Self, ARow);
  PropagateUp(ARow);   // a Font/Style parent re-summarises from its (now-changed) children
  Invalidate;
end;

procedure TTyCustomValueListEditor.SetRowValue(ARow: TTyValueRow; const AText: string);
begin
  CommitEditorRow(ARow, AText);
end;

function TTyCustomValueListEditor.CanCommitValue(ARow: TTyValueRow; var AText: string): Boolean;
begin
  Result := True;
  if Assigned(FOnValueChanging) then FOnValueChanging(Self, ARow, AText, Result);
end;

function TTyCustomValueListEditor.ExecuteFontDialog(AFont: TFont): Boolean;
var
  dlg: TTyFontDialog;
begin
  dlg := TTyFontDialog.Create(nil);
  try
    dlg.Font.Assign(AFont);
    Result := dlg.Execute;
    if Result then AFont.Assign(dlg.Font);
  finally
    dlg.Free;
  end;
end;

function TTyCustomValueListEditor.ExecuteColorDialog(var AColor: TColor): Boolean;
var
  a: Byte;
begin
  a := 255;
  Result := TySelectColor(rsColorButtonDialogTitle, AColor, a);   // #68: the title was a Chinese literal
end;

function TTyCustomValueListEditor.DropList: TTyListBox;
begin
  Result := nil;
  if not FDropMode then Exit;
  case FDropKind of
    dkEnum:  Result := FEnumList;
    dkColor: Result := FColorList;
  end;
end;

function TTyCustomValueListEditor.ChildByKey(ARow: TTyValueRow; const AKey: string): TTyValueRow;
var i: Integer;
begin
  Result := nil;
  if ARow = nil then Exit;
  for i := 0 to ARow.ChildCount - 1 do
    if SameText(ARow.Child[i].Key, AKey) then Exit(ARow.Child[i]);
end;

{ Space-separated enabled style words from the Bold/Italic/Underline/StrikeOut children (the four
  TFont.Style flags), in that order — e.g. '' / 'Bold' / 'Bold Underline'. }
function TTyCustomValueListEditor.StyleFlags(ARow: TTyValueRow): string;

  function On_(const AKey: string): Boolean;
  var c: TTyValueRow;
  begin
    c := ChildByKey(ARow, AKey);
    Result := (c <> nil) and SameText(Trim(c.Value), 'True');
  end;

begin
  Result := '';
  if On_('bold')      then Result := Result + 'Bold ';
  if On_('italic')    then Result := Result + 'Italic ';
  if On_('underline') then Result := Result + 'Underline ';
  if On_('strikeout') then Result := Result + 'StrikeOut ';
  Result := Trim(Result);
end;

function TTyCustomValueListEditor.IsStyleComposite(ARow: TTyValueRow): Boolean;
begin
  Result := SameText(ARow.Key, 'style') and
    ((ChildByKey(ARow, 'bold') <> nil) or (ChildByKey(ARow, 'italic') <> nil) or
     (ChildByKey(ARow, 'underline') <> nil) or (ChildByKey(ARow, 'strikeout') <> nil));
end;

function TTyCustomValueListEditor.IsFontComposite(ARow: TTyValueRow): Boolean;
begin
  Result := (ARow.EditorKind = vekFont) and ARow.HasChildren;
end;

{ The summarised value for a recognised composite row (font / style), else False. A Style node
  reads 'Regular' or e.g. 'Bold, Italic'; a Font node reads 'Name, Size' + trailing style words
  (so a Bold change is visible on the Font row too), pulling style from a nested Style child if
  present, else from direct Bold/Italic children. }
function TTyCustomValueListEditor.ComposeValue(ARow: TTyValueRow; out AValue: string): Boolean;
var nm, sz, flags: string; c, styleNode: TTyValueRow;
begin
  Result := True;
  if IsStyleComposite(ARow) then
  begin
    flags := StyleFlags(ARow);
    if flags = '' then AValue := 'Regular'
    else AValue := StringReplace(flags, ' ', ', ', [rfReplaceAll]);
  end
  else if IsFontComposite(ARow) then
  begin
    nm := ''; c := ChildByKey(ARow, 'name'); if c <> nil then nm := c.Value;
    sz := ''; c := ChildByKey(ARow, 'size'); if c <> nil then sz := c.Value;
    styleNode := ChildByKey(ARow, 'style');
    if styleNode <> nil then flags := StyleFlags(styleNode) else flags := StyleFlags(ARow);
    AValue := nm;
    if sz <> '' then AValue := AValue + ', ' + sz;
    if flags <> '' then AValue := AValue + ' ' + flags;   // e.g. 'Segoe UI, 9 Bold Italic'
  end
  else
    Result := False;
end;

function TTyCustomValueListEditor.ComposeRowValue(ARow: TTyValueRow; out AValue: string): Boolean;
begin
  Result := ComposeValue(ARow, AValue);
end;

procedure TTyCustomValueListEditor.PropagateUp(ARow: TTyValueRow);
var p, nextP: TTyValueRow; nv: string;
begin
  p := ARow.Parent;
  while p <> nil do
  begin
    nextP := p.Parent;   // capture BEFORE the OnValueChanged handler can restructure/free the tree
    if ComposeRowValue(p, nv) and (nv <> p.Value) then
    begin
      p.Value := nv;
      if Assigned(FOnValueChanged) then FOnValueChanged(Self, p);
    end;
    if (nextP <> nil) and not RowExists(nextP) then Break;   // the handler freed the ancestor chain
    p := nextP;
  end;
end;

{ Recompute composite values across a subtree, deepest first (so a Style node is summarised
  before the Font node that folds it in). Used after the font dialog writes the leaf children. }
procedure TTyCustomValueListEditor.RecomputeComposite(ARow: TTyValueRow);
var i: Integer; nv: string;
begin
  for i := 0 to ARow.ChildCount - 1 do RecomputeComposite(ARow.Child[i]);
  if ComposeRowValue(ARow, nv) and (nv <> ARow.Value) then
  begin
    ARow.Value := nv;
    if Assigned(FOnValueChanged) then FOnValueChanged(Self, ARow);
  end;
end;

{ Is ARow still somewhere in the tree? Guards the deferred colour dialog against a row freed
  (DeleteRow / Clear) while the async call / modal was pending. }
function TTyCustomValueListEditor.RowExists(ARow: TTyValueRow): Boolean;

  function InNode(ANode: TTyValueRow): Boolean;
  var i: Integer;
  begin
    if ANode = ARow then Exit(True);
    Result := False;
    for i := 0 to ANode.ChildCount - 1 do
      if InNode(ANode.Child[i]) then Exit(True);
  end;

var i: Integer;
begin
  Result := False;
  if ARow = nil then Exit;
  for i := 0 to High(FRoot) do
    if InNode(FRoot[i]) then Exit(True);
end;

procedure TTyCustomValueListEditor.BeginEdit(AFlat: Integer);
var r: TTyValueRow;
begin
  if FReadOnly then Exit;
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  r := FFlatRow[AFlat];
  if r.ReadOnly or r.Heading or (r.EditorKind = vekReadOnly) then Exit;
  { Same row AND same column: already editing this cell. A KEY edit on this row is a DIFFERENT
    cell, so clicking the value must still hand over -- without the column test the key editor
    stayed open and the click on the value did nothing. }
  if (FEditFlat = AFlat) and (FEditCol = 1) then Exit;
  if FEditFlat >= 0 then EndEdit(True);
  { EndEdit may have rebuilt or shortened the flat list (a commit handler can edit the tree). }
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  r := FFlatRow[AFlat];
  { A Font/Style COMPOSITE row's value is DERIVED from its children (see ComposeValue), so it must
    NOT be freely typed — the typed text would be overwritten by the next child edit, or left as a
    stray value if the font dialog is cancelled. A Style composite has no dialog of its own, so
    there is nothing to edit inline (the user edits its child flags). }
  if IsStyleComposite(r) then Exit;
  case r.EditorKind of
    vekBoolean: BeginDropdown(AFlat, 'False'#10'True');
    vekEnum:
      if r.TextEditable then
      begin
        { #464: typed as text, the list one drop away (its chevron, Alt+Down, F4) }
        BeginInlineEdit(AFlat, vnmNone, False);
        FEditor.ShowDropButton := True;
        FEditor.Invalidate;
      end
      else
        BeginDropdown(AFlat, '');   // the items come from GetRowPickList
    vekColor:   BeginColorDropdown(AFlat);
    vekInteger: BeginInlineEdit(AFlat, vnmInteger, False);
    vekFloat:   BeginInlineEdit(AFlat, vnmFloat, False);
    vekDialog:
      { #464: its text typed beside the '…', or read-only as before }
      begin
        BeginInlineEdit(AFlat, vnmNone, True);
        FEditor.ReadOnly := not r.TextEditable;
      end;
    vekFont:
      begin
        { The value is authoritative FROM the dialog (font picker / OnEditRow), so the inline text
          is READ-ONLY — still clickable / selectable / copyable, just edited via the "…" button
          (not free-typed). This also keeps a Font composite in sync with its children. }
        BeginInlineEdit(AFlat, vnmNone, True);
        FEditor.ReadOnly := True;
      end;
  else
    BeginInlineEdit(AFlat, vnmNone, False);              // vekText
  end;
end;

{ Show the inline text editor over the value cell. The text is freely editable / selectable /
  copyable; ANumeric restricts typing to a number; AEllipsis adds a trailing "…" button whose
  click (only) opens the row's dialog (font / custom) — see EditorEllipsis. }
procedure TTyCustomValueListEditor.BeginInlineEdit(AFlat: Integer; ANumeric: TTyValueNumericMode;
  AEllipsis: Boolean);
var
  r: TTyValueRow;
begin
  r := FFlatRow[AFlat];
  FEditFlat := AFlat;
  FEditCol := 1;
  { #464: a text or number row with an EditMask is typed through the mask. }
  if (r.EditMask <> '') and (r.EditorKind in [vekText, vekInteger, vekFloat]) then
  begin
    FMaskEditor.Controller := Controller;
    FMaskEditor.Mask := r.EditMask;
    FMaskEditor.Text := r.Value;
    FMaskEditor.BoundsRect := CellRect(AFlat, 1);
    FEditOpenText := FMaskEditor.Text;
    FMaskEditor.Visible := True;
    if CanFocus and FMaskEditor.CanFocus then FMaskEditor.SetFocus;
    Invalidate;
    Exit;
  end;
  FEditor.NumericMode := ANumeric;
  FEditor.ShowEllipsis := AEllipsis;
  FEditor.ShowDropButton := False;
  FEditor.ReadOnly := False;
  FEditor.MaxLength := r.MaxLength;   { #464 }
  FEditor.Controller := Controller;
  FEditor.Text := r.Value;
  FEditOpenText := FEditor.Text;
  FEditor.BoundsRect := CellRect(AFlat, 1);
  FEditor.Visible := True;
  if CanFocus and FEditor.CanFocus then FEditor.SetFocus;
  Invalidate;
end;

{ keyEdit: the SAME inline editor, over column 0, holding the row's Key. Plain text always -- the
  per-row EditorKind (numeric / dropdown / dialog) describes how the VALUE is edited and has
  nothing to say about the name, so a vekColor row's key is still typed, not picked. A read-only
  ROW is read-only in its value only: renaming the entry is a row-set operation, which is what
  KeyOptions governs. }
function TTyCustomValueListEditor.IsEditingKey: Boolean;
begin
  Result := (FEditFlat >= 0) and (FEditCol = 0);
end;

procedure TTyCustomValueListEditor.BeginKeyEdit(AFlat: Integer);
begin
  if FReadOnly or not (keyEdit in FKeyOptions) then Exit;
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  if FFlatRow[AFlat].Heading then Exit;   // a heading is not an entry: nothing to rename
  if (FEditFlat = AFlat) and (FEditCol = 0) then Exit;
  if FEditFlat >= 0 then EndEdit(True);
  { EndEdit can drop rows out from under us (a rejected commit repaints, a handler may edit the
    tree), so re-check before indexing. }
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  FEditFlat := AFlat;
  FEditCol := 0;
  FEditor.NumericMode := vnmNone;
  FEditor.ShowEllipsis := False;
  FEditor.ShowDropButton := False;
  FEditor.ReadOnly := False;
  FEditor.MaxLength := 0;
  FEditor.Controller := Controller;
  FEditor.Text := FFlatRow[AFlat].Key;    // the REAL key, not EffectiveKey: DisplayKey is a label
  FEditOpenText := FEditor.Text;
  FEditor.BoundsRect := CellRect(AFlat, 0);
  FEditor.Visible := True;
  if CanFocus and FEditor.CanFocus then FEditor.SetFocus;
  Invalidate;
end;

{ Create the shared dropdown popup + its two content lists (text for enum/bool, swatches for
  colour) lazily. Both lists route selection through DropPick/DropClick → HandleDropCommit. }
procedure TTyCustomValueListEditor.EnsureDropPopup;
begin
  if FDropPopup <> nil then Exit;
  FDropPopup := TTyDropdownPopup.Create;
  FDropPopup.OnClose := @DropClosed;
  FEnumList := TTyListBox.Create(nil);
  FEnumList.OnChange := @DropPick;      // a real selection change picks + closes
  FEnumList.OnMouseUp := @DropClick;    // ...and so does clicking the ALREADY-selected row
  FColorList := TTyColorMorePopupList.Create(nil);   // draws swatches; the "more…" row as text
  FColorList.OnChange := @DropPick;
  FColorList.OnMouseUp := @DropClick;
end;

{ Match the popup WINDOW's rounded region to the list's themed fill radius, else the square
  window corners show through as black outside the rounded fill. Mirrors TTyComboBox.DropDown. }
procedure TTyCustomValueListEditor.ConfigureDropCorners;
begin
  FDropPopup.Controller := ActiveController;
  { 'TyListBox' on purpose, NOT this control's key: the popup's CONTENT is a real TTyListBox
    (FEnumList / FColorList), so the window mask must match the radius that list fills with.
    Reading the inspector's own radius here would round the window to a shape its content
    does not have. }
  FDropPopup.CornerRadiusLogical := ActiveController.Model.ResolveStyle('TyListBox', '', []).BorderRadius;
end;

function TTyCustomValueListEditor.DialogButtonRect(AFlat: Integer): TRect;
var cell: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  if FFlatRow[AFlat].Heading or not (FFlatRow[AFlat].EditorKind in [vekFont, vekDialog]) then Exit;
  { PaintItemContent's: 16 px ending 4 px short of the row's right edge -- and that margin too. }
  cell := CellRect(AFlat, 1);
  Result := Rect(cell.Right - Dp(20), cell.Top, cell.Right, cell.Bottom);
end;

function TTyCustomValueListEditor.DropdownHeightFor(ARows: Integer): Integer;
var
  S: TTyStyleSet;
begin
  { Rows + the LIST's vertical padding. 'TyListBox' on purpose, exactly as
    ConfigureDropCorners reads it: the popup's content is a real TTyListBox, and it lays
    its rows into the padding-inset content area (ViewportHeight) -- a popup of bare rows
    leaves that list one row short of its own content, so a dropdown showing all its
    options grows a needless scrollbar. This replaced a flat 2px frame allowance; the
    list's border draws inside the padding band, so the padding covers it. }
  S := ActiveController.Model.ResolveStyle('TyListBox', '', []);
  Result := ARows * Dp(ItemHeight) + Dp(S.Padding.Top) + Dp(S.Padding.Bottom);
end;

{ AOptions: the items, one per line ('' for a vekEnum row: GetRowPickList gives them). }
procedure TTyCustomValueListEditor.BeginDropdown(AFlat: Integer; const AOptions: string);
var cell: TRect;
begin
  FEditFlat := AFlat;
  cell := CellRect(AFlat, 1);
  { The edit overlay is the field + the popup anchor — read-only, so the value is PICKED. }
  FEditor.NumericMode := vnmNone;
  FEditor.ShowEllipsis := False;
  FEditor.ShowDropButton := False;
  FEditor.ReadOnly := True;
  FEditor.Controller := Controller;
  FEditor.Text := FFlatRow[AFlat].Value;
  FEditOpenText := FEditor.Text;
  FEditor.BoundsRect := cell;
  FEditor.Visible := True;
  FDropBackToText := False;
  EnsureDropPopup;
  FDropSeeding := True;   // seeding the selection must not fire a pick
  try
    if FFlatRow[AFlat].EditorKind = vekEnum then
    begin
      FEnumList.Items.Clear;
      GetRowPickList(FFlatRow[AFlat], FEnumList.Items);
    end
    else
      FEnumList.Items.Text := StringReplace(AOptions, LineEnding, #10, [rfReplaceAll]);
  finally
    FDropSeeding := False;
  end;
  ShowEnumList(AFlat);
end;

{ The enum list under the open editor, the entry the editor holds selected. }
procedure TTyCustomValueListEditor.ShowEnumList(AFlat: Integer);
var cell: TRect; rows: Integer;
begin
  cell := CellRect(AFlat, 1);
  FDropMode := True;
  FDropKind := dkEnum;
  FDropPopup.SetContent(FEnumList);
  FEnumList.Controller := Controller;
  FDropSeeding := True;   // seeding the selection must not fire a pick
  FEnumList.ItemIndex := FEnumList.Items.IndexOf(FEditor.Text);
  FDropSeeding := False;
  ConfigureDropCorners;
  rows := FEnumList.Items.Count;
  if rows > 8 then rows := 8;
  if rows < 1 then rows := 1;
  FDropPopup.Popup(FEditor, cell.Right - cell.Left, DropdownHeightFor(rows));
end;

procedure TTyCustomValueListEditor.GetRowPickList(ARow: TTyValueRow; AItems: TStrings);
begin
  AItems.Text := StringReplace(ARow.EnumValues, LineEnding, #10, [rfReplaceAll]);
  if Assigned(FOnGetPickList) then FOnGetPickList(Self, ARow, AItems);
end;

{ #464: the list of a pick-list row whose text is typed too, dropped from its editor: a pick
  writes the item and ends the edit; closed without one, the typing goes on. }
procedure TTyCustomValueListEditor.DropTypedList;
begin
  if (FEditFlat < 0) or (FEditFlat > High(FFlatRow)) or FDropMode then Exit;
  if not FEditor.Visible or not FEditor.ShowDropButton then Exit;
  EnsureDropPopup;
  FDropSeeding := True;
  try
    FEnumList.Items.Clear;
    GetRowPickList(FFlatRow[FEditFlat], FEnumList.Items);
  finally
    FDropSeeding := False;
  end;
  FDropBackToText := True;
  ShowEnumList(FEditFlat);
end;

procedure TTyCustomValueListEditor.EditorDropDown(Sender: TObject);
begin
  DropTypedList;
end;

{ vekColor: a palette dropdown (swatch per colour) whose LAST row is a "more…" entry
  (TyColorMoreMarker) that opens the themed colour dialog. }
procedure TTyCustomValueListEditor.GetRowColors(ARow: TTyValueRow; AItems: TStrings);
begin
  TyAddDefaultColorPalette(AItems);
end;

procedure TTyCustomValueListEditor.BeginColorDropdown(AFlat: Integer);
var cell: TRect; rows, idx, i: Integer; cur: TColor;
begin
  FEditFlat := AFlat;
  FDropMode := True;
  FDropKind := dkColor;
  cell := CellRect(AFlat, 1);
  FEditor.NumericMode := vnmNone;
  FEditor.ShowEllipsis := False;
  FEditor.ReadOnly := True;
  FEditor.Controller := Controller;
  FEditor.Text := FFlatRow[AFlat].Value;
  FEditor.BoundsRect := cell;
  FEditor.Visible := True;
  EnsureDropPopup;
  FDropPopup.SetContent(FColorList);
  FColorList.Controller := Controller;
  FDropSeeding := True;
  FColorList.Items.Clear;
  GetRowColors(FFlatRow[AFlat], FColorList.Items);
  if Assigned(FOnGetRowColors) then FOnGetRowColors(Self, FFlatRow[AFlat], FColorList.Items);
  cur := StringToColorDef(FFlatRow[AFlat].Value, clBlack);
  { The entry that IS the value first: clDefault, clNone and a system colour have an RGB of
    another entry's (clDefault's is black's). Else by RGB, or added. }
  idx := -1;
  for i := 0 to FColorList.Items.Count - 1 do
    if TyColorOfItem(FColorList.Items, i) = cur then begin idx := i; Break; end;
  if idx < 0 then idx := TySelectColorIndex(FColorList.Items, cur);
  { #68: the translated "More…" (it was a Chinese literal), read here rather than kept from
    the constructor so a language picked later still reaches it -- as TTyColorComboBox does. }
  TyAddColorItem(FColorList.Items, rsColorComboMore, TyColorMoreMarker);   // "more…", kept LAST
  FColorList.ItemIndex := idx;
  FDropSeeding := False;
  ConfigureDropCorners;
  rows := FColorList.Items.Count;
  if rows > 10 then rows := 10;
  if rows < 1 then rows := 1;
  FDropPopup.Popup(FEditor, cell.Right - cell.Left, DropdownHeightFor(rows));
end;

{ Shared commit for both dropdown lists (fired by OnChange and by OnMouseUp — the latter so a
  click on the ALREADY-selected row still commits, since SelectItem fires no OnChange). }
procedure TTyCustomValueListEditor.HandleDropCommit;
var flat, idx: Integer;
begin
  if FDropSeeding then Exit;
  flat := FEditFlat;
  if flat < 0 then begin if FDropPopup <> nil then FDropPopup.Close; Exit; end;
  { The commit is foreign code (OnValueChanged, a descendant's CanCommitValue) and may raise: the
    list closes whatever happens, or it stays dropped over a cell no longer being edited. }
  case FDropKind of
    dkEnum:
      begin
        FDropBackToText := False;   { #464: a pick ends the edit, typed list or not }
        try
          if FEnumList.ItemIndex >= 0 then CommitEditor(flat, FEnumList.Items[FEnumList.ItemIndex]);
        finally
          if FDropPopup <> nil then FDropPopup.Close;
        end;
        EditingDone;
      end;
    dkColor:
      begin
        idx := FColorList.ItemIndex;
        if idx < 0 then begin if FDropPopup <> nil then FDropPopup.Close; Exit; end;
        if TyColorOfItem(FColorList.Items, idx) = TyColorMoreMarker then
        begin
          { "more…": close the popup, then open the modal dialog on a DEFERRED call so this
            mouse-down event (and the popup's mouse capture) fully unwinds first. Remember the row
            by IDENTITY — the flat index can shift across the async + modal boundary. }
          FColorDlgRow := FFlatRow[flat];
          if FDropPopup <> nil then FDropPopup.Close;
          Application.QueueAsyncCall(@DeferredColorDialog, 0);
        end
        else
        begin
          try
            CommitEditor(flat, ColorToString(TyColorOfItem(FColorList.Items, idx)));
          finally
            if FDropPopup <> nil then FDropPopup.Close;
          end;
          EditingDone;
        end;
      end;
  else
    if FDropPopup <> nil then FDropPopup.Close;
  end;
end;

procedure TTyCustomValueListEditor.DeferredColorDialog(Data: PtrInt);
var col: TColor; r: TTyValueRow;
begin
  r := FColorDlgRow;
  FColorDlgRow := nil;
  if (r = nil) or not RowExists(r) then Exit;   // row removed while the async call was pending
  col := StringToColorDef(r.Value, clBlack);
  FInDialog := True;
  try
    if ExecuteColorDialog(col) and RowExists(r) then   // re-check: the modal pumped messages
      CommitEditorRow(r, ColorToString(col));
  finally
    FInDialog := False;
  end;
  EditingDone;
end;

procedure TTyCustomValueListEditor.DropPick(Sender: TObject);
begin
  HandleDropCommit;
end;

{ Clicking a row that is ALREADY selected fires no OnChange (SelectItem exits early), so the pick
  would be a dead interaction — commit from MouseUp too (a safe no-op on a changing click). }
procedure TTyCustomValueListEditor.DropClick(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then HandleDropCommit;
end;

procedure TTyCustomValueListEditor.DropClosed(Sender: TObject);
begin
  FDropKind := dkNone;
  { #464: the typed list closed without a pick: back to the text being typed. }
  if FDropBackToText then
  begin
    FDropBackToText := False;
    try
      if not FEndingEdit and FEditor.Visible and CanFocus and FEditor.CanFocus then
        FEditor.SetFocus;
    finally
      FDropMode := False;
    end;
    Exit;
  end;
  if FEditor <> nil then begin FEditor.ReadOnly := False; FEditor.Visible := False; end;
  FEditFlat := -1;
  Invalidate;
  { The focus comes back while the list still counts as open: its kill-focus on the way is not
    the end of an edit (HandleDropCommit announces a pick itself). #183 }
  try
    if CanFocus then SetFocus;
  finally
    FDropMode := False;
  end;
end;

{ The inline "…" button was clicked (or InvokeRowDialog called): run the row's dialog editor. }
procedure TTyCustomValueListEditor.EditorEllipsis(Sender: TObject);
begin
  InvokeRowDialog(FEditFlat);
end;

procedure TTyCustomValueListEditor.InvokeRowDialog(AFlat: Integer);
var r: TTyValueRow;
begin
  if (AFlat < 0) or (AFlat > High(FFlatRow)) then Exit;
  r := FFlatRow[AFlat];
  if FReadOnly or r.ReadOnly or r.Heading then Exit;
  { Commit + CLOSE the inline editor before the modal opens. Otherwise the editor loses focus to
    the dialog, its OnExit commits the (stale) editor text, and that overwrites the value the
    dialog just set — the classic "font dialog changes nothing" bug. }
  FInDialog := True;   // one EditingDone, when the dialog is over
  try
    if FEditFlat = AFlat then EndEdit(True);
    case r.EditorKind of
      vekFont:   EditFontRow(AFlat);
      vekDialog: if Assigned(FOnEditRow) then begin FOnEditRow(Self, r); Invalidate; end;
    end;
  finally
    FInDialog := False;
  end;
  EditingDone;
end;

{ Seed a TFont from a Font row: from its child rows (Name/Size/Bold/Italic/Color) if it has
  them, else from its 'Name, Size' descriptor. }
procedure ApplyStyleFlag(AFont: TFont; AFlag: TFontStyle; const AValue: string);
begin
  if SameText(Trim(AValue), 'True') then AFont.Style := AFont.Style + [AFlag]
  else AFont.Style := AFont.Style - [AFlag];
end;

{ Map a child key to its TFont.Style flag (all four: bold/italic/underline/strikeout). }
function TyFontStyleKey(const AKey: string; out AFlag: TFontStyle): Boolean;
var k: string;
begin
  Result := True;
  k := LowerCase(AKey);
  { #183: and by the set's own element names, which is how the property grid names them -- the
    style of a bold font was never seeded, and OK wrote it back regular. }
  if (k = 'bold') or (k = 'fsbold') then AFlag := fsBold
  else if (k = 'italic') or (k = 'fsitalic') then AFlag := fsItalic
  else if (k = 'underline') or (k = 'fsunderline') then AFlag := fsUnderline
  else if (k = 'strikeout') or (k = 'fsstrikeout') then AFlag := fsStrikeOut
  else Result := False;
end;

procedure TTyCustomValueListEditor.SeedEditFont(ARow: TTyValueRow; AFont: TFont);
begin
  SeedFontFromRow(ARow, AFont);
end;

procedure TTyCustomValueListEditor.SeedFontFromRow(ARow: TTyValueRow; AFont: TFont);
var i, j, sz: Integer; c, g: TTyValueRow; k, nm: string; flag: TFontStyle;
begin
  if ARow.HasChildren then
  begin
    for i := 0 to ARow.ChildCount - 1 do
    begin
      c := ARow.Child[i];
      k := LowerCase(c.Key);
      if k = 'name' then begin if Trim(c.Value) <> '' then AFont.Name := c.Value; end
      else if k = 'size' then begin if StrToIntDef(c.Value, 0) > 0 then AFont.Size := StrToIntDef(c.Value, AFont.Size); end
      else if k = 'color' then AFont.Color := StringToColorDef(c.Value, AFont.Color)
      else if TyFontStyleKey(k, flag) then ApplyStyleFlag(AFont, flag, c.Value)
      else if (k = 'style') and c.HasChildren then     // OI-style Font -> Style -> Bold/Italic/...
        for j := 0 to c.ChildCount - 1 do
        begin
          g := c.Child[j];
          if TyFontStyleKey(g.Key, flag) then ApplyStyleFlag(AFont, flag, g.Value);
        end;
    end;
  end
  else if TyParseFontDescriptor(ARow.Value, nm, sz) then
  begin
    if nm <> '' then AFont.Name := nm;
    if sz > 0 then AFont.Size := sz;
  end
  else if Trim(ARow.Value) <> '' then
    AFont.Name := Trim(ARow.Value);
end;

{ After the font dialog: write the picked font back into the matching child rows so the sub-
  properties reflect the choice (each changed child fires OnValueChanged). }
function BoolStr(AOn: Boolean): string;
begin
  if AOn then Result := 'True' else Result := 'False';
end;

procedure TTyCustomValueListEditor.SyncFontChildren(ARow: TTyValueRow; AFont: TFont);
var didChange: Boolean;

  procedure SetChild(ARowc: TTyValueRow; const ANewValue: string);
  begin
    if ANewValue <> ARowc.Value then
    begin
      ARowc.Value := ANewValue;
      didChange := True;
      if Assigned(FOnValueChanged) then FOnValueChanged(Self, ARowc);
    end;
  end;

var i, j: Integer; c, g: TTyValueRow; k: string; flag: TFontStyle;
begin
  didChange := False;
  for i := 0 to ARow.ChildCount - 1 do
  begin
    c := ARow.Child[i];
    k := LowerCase(c.Key);
    if k = 'name' then SetChild(c, AFont.Name)
    else if k = 'size' then SetChild(c, IntToStr(AFont.Size))
    else if k = 'color' then SetChild(c, ColorToString(AFont.Color))
    else if TyFontStyleKey(k, flag) then SetChild(c, BoolStr(flag in AFont.Style))
    else if (k = 'style') and c.HasChildren then     // OI-style Font -> Style -> Bold/Italic/...
      for j := 0 to c.ChildCount - 1 do
      begin
        g := c.Child[j];
        if TyFontStyleKey(g.Key, flag) then SetChild(g, BoolStr(flag in AFont.Style));
      end;
  end;
  if didChange then RebuildFlat;
end;

{ 'Name, Size' plus the style words, in ComposeValue's order -- what a font row with children
  reads once its leaves follow AFont. }
function TTyCustomValueListEditor.FontSummary(AFont: TFont): string;
var flags: string;
begin
  Result := Format('%s, %d', [AFont.Name, AFont.Size]);
  flags := '';
  if fsBold in AFont.Style then flags := flags + 'Bold ';
  if fsItalic in AFont.Style then flags := flags + 'Italic ';
  if fsUnderline in AFont.Style then flags := flags + 'Underline ';
  if fsStrikeOut in AFont.Style then flags := flags + 'StrikeOut ';
  flags := Trim(flags);
  if flags <> '' then Result := Result + ' ' + flags;
end;

procedure TTyCustomValueListEditor.EditFontRow(AFlat: Integer);
var f: TFont; r: TTyValueRow; txt: string;
begin
  r := FFlatRow[AFlat];
  f := TFont.Create;
  try
    SeedEditFont(r, f);
    { By IDENTITY after the dialog: the modal pumped messages, so the row may have moved or gone. }
    if ExecuteFontDialog(f) and RowExists(r) then
    begin
      FCommitFont := f;
      try
        if r.HasChildren then
        begin
          { One question for the whole font, on the font row: the leaves below are derived from
            the answer, so they are not asked one by one. }
          txt := FontSummary(f);
          if CanCommitValue(r, txt) and RowExists(r) then
          begin
            SyncFontChildren(r, f);   // write Name/Size/Bold/Italic/Color leaves
            RecomputeComposite(r);    // re-summarise the Style node + the Font row from the leaves
            Invalidate;
          end;
        end
        else
          CommitEditorRow(r, Format('%s, %d', [f.Name, f.Size]));
      finally
        FCommitFont := nil;
      end;
    end;
  finally
    f.Free;
  end;
  if CanFocus then SetFocus;
end;

procedure TTyCustomValueListEditor.EndEdit(ACommit: Boolean; ARestoreFocus: Boolean);
var flat, col: Integer; txt: string; masked: Boolean;
begin
  if FEditor = nil then Exit;
  { #464: the list of a typed pick-list row closes back onto its text, and the text is what
    the edit ends with. }
  if FDropMode and FDropBackToText then
  begin
    FEndingEdit := True;
    try
      if (FDropPopup <> nil) and FDropPopup.IsOpen then FDropPopup.Close
      else DropClosed(nil);
    finally
      FEndingEdit := False;
    end;
  end;
  if FDropMode then
  begin
    { Normally Close -> DropClosed does the cleanup. But if the popup was never actually shown
      (e.g. seeding raised before Popup), Close is a no-op and DropClosed never fires — so run the
      cleanup ourselves rather than leaving the control stuck in FDropMode with a visible anchor. }
    if (FDropPopup <> nil) and FDropPopup.IsOpen then
      FDropPopup.Close
    else
      DropClosed(nil);
    Exit;
  end;
  if FEditFlat < 0 then Exit;
  if FEndingEdit then Exit;
  FEndingEdit := True;
  try
    flat := FEditFlat;
    col := FEditCol;
    txt := ActiveEditText;
    masked := FMaskEditor.Visible;
    { #464: a mask that leaves a required slot empty is not written, and a value left as the
      editor showed it is not written back (a mask shows an empty value as its skeleton). }
    if ACommit and masked and not FMaskEditor.IsComplete then ACommit := False;
    FEditFlat := -1;
    FEditCol := 1;
    FEditor.Visible := False;
    FMaskEditor.Visible := False;
    FEditor.ShowDropButton := False;
    if ACommit then
    begin
      { Column 0 is a RENAME, not a value change: it writes Row.Key, fires OnKeyChanged, and can
        be refused outright by keyUnique. Routing it through CommitEditor would have written the
        typed text into the row's VALUE -- the key cell's editor silently corrupting the row it
        was opened on. }
      if col = 0 then
      begin
        if (flat >= 0) and (flat <= High(FFlatRow)) then CommitKeyEdit(FFlatRow[flat], txt);
      end
      else if not (masked and (txt = FEditOpenText)) then
        CommitEditor(flat, txt);
      EditingDone;   // the edit is over (#183)
    end
    else
      Invalidate;
    if ARestoreFocus and CanFocus then SetFocus;
  finally
    FEndingEdit := False;
  end;
end;

procedure TTyCustomValueListEditor.RepositionEditor;
begin
  if FEditor = nil then Exit;
  if FEditFlat < 0 then Exit;
  if FEditFlat > High(FFlatRow) then
    EndEdit(False)
  else
    ActiveTextEditor.BoundsRect := CellRect(FEditFlat, FEditCol);
end;

function TTyCustomValueListEditor.ActiveTextEditor: TTyCustomEdit;
begin
  if FMaskEditor.Visible then Result := FMaskEditor else Result := FEditor;
end;

function TTyCustomValueListEditor.ActiveEditText: string;
begin
  Result := ActiveTextEditor.Text;
end;

procedure TTyCustomValueListEditor.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { Ctrl+Enter in the read-only text of a font or dialog row: its '…' (#183). }
  if (Key = VK_RETURN) and (Shift = [ssCtrl]) and FEditor.ShowEllipsis and (FEditFlat >= 0) then
  begin
    Key := 0;
    InvokeRowDialog(FEditFlat);
    Exit;
  end;
  { #464: Alt+Down / F4 drop the list of a pick-list row whose text is typed. }
  if FEditor.ShowDropButton and (Sender = FEditor)
    and (((Key = VK_DOWN) and (Shift = [ssAlt])) or ((Key = VK_F4) and (Shift = []))) then
  begin
    Key := 0;
    DropTypedList;
    Exit;
  end;
  { #464: Enter on a mask with a required slot still empty stays in the editor. }
  if (Key = VK_RETURN) and (Sender = FMaskEditor) and not FMaskEditor.IsComplete then
  begin
    Key := 0;
    Exit;
  end;
  case Key of
    VK_RETURN: begin EndEdit(True,  True); Key := 0; end;
    VK_ESCAPE: begin EndEdit(False, True); Key := 0; end;
  end;
end;

procedure TTyCustomValueListEditor.EditorExit(Sender: TObject);
begin
  if csDestroying in ComponentState then Exit;
  if FDropMode then Exit;   // the popup took focus; the dropdown drives commit/close, not this
  if (FEditFlat >= 0) and not FEndingEdit then EndEdit(True);
end;

procedure TTyCustomValueListEditor.SetController(AValue: TTyCustomStyleController);
begin
  inherited SetController(AValue);
  if FEditor <> nil then FEditor.Controller := AValue;
  if FMaskEditor <> nil then FMaskEditor.Controller := AValue;
end;

{ ---- #464: Strings, ItemProps ---- }

function TTyCustomValueListEditor.GetStrings: TStrings;
begin
  Result := FStrings;
end;

procedure TTyCustomValueListEditor.SetStrings(AValue: TStrings);
begin
  if AValue = FStrings then Exit;
  FStrings.Assign(AValue);
end;

procedure TTyCustomValueListEditor.SetItemProps(AValue: TTyValueItemProps);
begin
  FItemProps.Assign(AValue);
end;

function TTyCustomValueListEditor.IsItemPropsStored: Boolean;
begin
  Result := FItemProps.Count > 0;
end;

procedure TTyCustomValueListEditor.ApplyItemProps(ARow: TTyValueRow);
var
  ip: TTyValueItemProp;
begin
  if (ARow = nil) or (ARow.Parent <> nil) or (FItemProps = nil) then Exit;
  ip := FItemProps.Find(ARow.Key);
  if ip <> nil then ip.ApplyTo(ARow);
end;

procedure TTyCustomValueListEditor.ItemPropsChanged(AItem: TTyValueItemProp);
var
  i: Integer;
begin
  { Read from a form file, the rows come later (Loaded applies them). }
  if csLoading in ComponentState then Exit;
  if FEditFlat >= 0 then EndEdit(True);   // the open editor was made for the old values
  for i := 0 to High(FRoot) do
    if (AItem = nil) or SameText(FRoot[i].Key, AItem.KeyName) then ApplyItemProps(FRoot[i]);
  Invalidate;
end;

procedure TTyCustomValueListEditor.SetTopIndex(const AValue: Integer);
begin
  if (FEditFlat >= 0) and (AValue <> TopIndex) then EndEdit(True);
  inherited SetTopIndex(AValue);
end;

procedure TTyCustomValueListEditor.Resize;
begin
  inherited Resize;
  RepositionEditor;
end;

procedure TTyCustomValueListEditor.Paint;
begin
  inherited Paint;
  RepositionEditor;
end;

{ ---- painting ---- }

function TTyCustomValueListEditor.RtlRowLayout: Boolean;
begin
  { See the declaration: the x-axis hit tests here are computed a second time and would not
    follow. }
  Result := False;
end;

function TTyCustomValueListEditor.AllowsVirtualStyle: Boolean;
begin
  Result := False;
end;

function TTyCustomValueListEditor.GetStyleTypeKey: string;
begin
  { Its own key, not the ancestor's. This is a property inspector that merely reuses
    TTyListBox's row loop: it draws two COLUMNS split by a user-draggable divider, an indented
    key column, per-row expand/collapse triangles and a value column with swatches and a '…'
    dialog affordance -- none of which a list of strings has. While it rendered from
    'TyListBox'/'TyListItem' a skin could not tint the key column, colour the divider, restyle
    the expander, or make an inspector's selection read differently from a plain list's. Its
    parts are TyValueListEditor (frame), TyValueListEditorRow, -Key, -Value, -Divider,
    -Expander. }
  Result := 'TyValueListEditor';
end;

function TTyCustomValueListEditor.GetItemStyleTypeKey: string;
begin
  { The inspector's rows are not list items: this is the seam that unwelds them. }
  Result := 'TyValueListEditorRow';
end;

function TTyCustomValueListEditor.ItemStatesFor(AIndex: Integer;
  ABaseStates: TTyStateSet): TTyStateSet;
begin
  Result := inherited ItemStatesFor(AIndex, ABaseStates);
  FPaintRow := AIndex;
  FPaintRowStates := Result;
end;

function TTyCustomValueListEditor.HeaderHeightAt(APPI: Integer): Integer;
var headerStyle: TTyStyleSet;
begin
  if not (doColumnTitles in FDisplayOptions) then Exit(0);
  headerStyle := PartStyle('TyGridHeader', '', [tysNormal]);
  Result := Max(ScaledRowHeightAt(0, APPI),
    TyFieldPreferredHeight(headerStyle, ResolveFontSize(headerStyle), APPI));
end;

procedure TTyCustomValueListEditor.PaintHeader(P: TTyPainter; const ARect: TRect);
var
  headerStyle: TTyStyleSet;
  keyTitle, valueTitle: string;
  splitX, padStart, padEnd, fontSize, lineWidth: Integer;
  divider: TRect;
begin
  headerStyle := PartStyle('TyGridHeader', '', [tysNormal]);
  if tpBackground in headerStyle.Present then
    P.FillBackground(ARect, headerStyle.Background, 0);
  if (headerStyle.BorderWidth > 0) and (tpBorderColor in headerStyle.Present) then
    P.StrokeBorder(ARect, 0, headerStyle.BorderWidth, headerStyle.BorderColor);
  keyTitle := rsTyValueListKeyTitle;
  valueTitle := rsTyValueListValueTitle;
  if FTitleCaptions.Count > 0 then keyTitle := FTitleCaptions[0];
  if FTitleCaptions.Count > 1 then valueTitle := FTitleCaptions[1];
  splitX := ColumnSplit(ARect.Left, ARect.Right, P.PPI);
  lineWidth := P.Scale(headerStyle.BorderWidth);
  if (lineWidth > 0) and (tpBorderColor in headerStyle.Present) then
  begin
    divider := P.Dev(Rect(splitX, ARect.Top, splitX + lineWidth, ARect.Bottom));
    P.Bitmap.FillRect(divider, TyColorToBGRA(headerStyle.BorderColor), dmDrawWithTransparency);
  end;
  padStart := P.Scale(StyleMetric('--grid-header-padding-start', 6));
  padEnd := P.Scale(StyleMetric('--grid-header-padding-end', 4));
  fontSize := ResolveFontSize(headerStyle);
  P.DrawText(Rect(ARect.Left + padStart, ARect.Top, splitX - padEnd, ARect.Bottom),
    keyTitle, headerStyle.FontName, fontSize, headerStyle.FontWeight, headerStyle.TextColor,
    taLeftJustify, tlCenter, True);
  P.DrawText(Rect(splitX + padStart, ARect.Top, ARect.Right - padEnd, ARect.Bottom),
    valueTitle, headerStyle.FontName, fontSize, headerStyle.FontWeight, headerStyle.TextColor,
    taLeftJustify, tlCenter, True);
end;

procedure TTyCustomValueListEditor.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  r: TTyValueRow;
  level, splitX, pad, indentX, indent, sz, weight, imgSz, sw: Integer;
  keyR, valR, tri, swR: TRect;
  { Named *Sty, not *S: 'keyS' collides with the published Keys[] property (identifiers are
    case-insensitive), and the compiler reports it as a duplicate identifier. }
  expSty, keySty, divSty, valSty, grpSty: TTyStyleSet;
  divider, keyCol, valCol, valDef, triCol: TTyColor;
  keyWeight: Integer;
begin
  if (AIndex < 0) or (AIndex > High(FFlatRow)) then Exit;
  r := FFlatRow[AIndex];
  level := FFlatLevel[AIndex];
  pad := P.Scale(5);

  { The inspector's four sub-parts, each with a key a skin can reach: the expander triangle,
    the key column, the column divider and the value column. Every one falls back to what it
    took from the ROW style before, so a theme that defines none of them paints exactly as it
    did -- these are hooks, not a repaint. Colour only: the geometry (indent, divider width,
    swatch size) stays where the layout constants put it. }
  expSty := ActiveController.Model.ResolveStyle('TyValueListEditorExpander', '', []);
  keySty := PartStyle('TyValueListEditorKey', '', []);   // the editor's font (#113)
  divSty := ActiveController.Model.ResolveStyle('TyValueListEditorDivider', '', []);
  valSty := PartStyle('TyValueListEditorValue', '', []);
  if tpTextColor in expSty.Present then triCol := expSty.TextColor else triCol := AStyle.TextColor;
  if tpTextColor in keySty.Present then keyCol := keySty.TextColor else keyCol := AStyle.TextColor;
  if tpTextColor in valSty.Present then valDef := valSty.TextColor else valDef := AStyle.TextColor;

  { A heading: its band and its ink at rest; hovered or selected, the row's own look (the fill
    the row loop has just painted, the ink above) like any other row. Bold in every state. }
  keyWeight := AStyle.FontWeight;
  if r.Heading then
  begin
    grpSty := ActiveController.Model.ResolveStyle('TyValueListEditorGroup', '', [tysNormal]);
    if tpFontWeight in grpSty.Present then keyWeight := grpSty.FontWeight else keyWeight := 700;
    if not ((AIndex = FPaintRow) and (FPaintRowStates * [tysActive, tysHover] <> [])) then
    begin
      if tpBackground in grpSty.Present then
        P.FillBackground(ARowRect, grpSty.Background, TyCorners(0, 0, 0, 0));
      if tpTextColor in grpSty.Present then
      begin
        keyCol := grpSty.TextColor;
        triCol := grpSty.TextColor;
      end;
    end;
  end;

  splitX := ColumnSplit(ARowRect.Left, ARowRect.Right, P.PPI);

  indent := TyDensityIconSlot(ActiveController, FIndent);
  indentX := ARowRect.Left + level * P.Scale(indent);

  // Expand / collapse chevron for rows with children, in the 9px box at the row's indent.
  // The library's disclosure chevron, not the filled triangle this used to fill: a solid
  // triangle is the shape kept for STEPPING a value, and it was the one expander no theme
  // could reach. Through TyDrawChevron, so --glyph-chevron-down / -right replace it too.
  if r.HasChildren then
  begin
    sz := P.Scale(9);
    tri := Rect(indentX + P.Scale(2), ARowRect.Top + ((ARowRect.Bottom - ARowRect.Top) - sz) div 2,
      indentX + P.Scale(2) + sz, 0);
    tri.Bottom := tri.Top + sz;
    if r.Expanded then
      TyDrawChevron(P, ActiveController, tri, tgChevronDown, triCol)
    else
      TyDrawChevron(P, ActiveController, tri, tgChevronRight, triCol);
  end;

  { A heading's key runs across both columns; there is no divider and no value. }
  if r.Heading then
  begin
    keyR := Rect(indentX + P.Scale(indent), ARowRect.Top, ARowRect.Right - P.Scale(4),
      ARowRect.Bottom);
    P.DrawText(keyR, r.EffectiveKey, AStyle.FontName, ResolveFontSize(AStyle), keyWeight,
      keyCol, taLeftJustify, tlCenter, True);
    Exit;
  end;

  // Key label (after the triangle + indent), skipped while ITS inline editor is open -- else the
  // old name shows through beside the text being typed, exactly as the value cell would.
  if not ((AIndex = FEditFlat) and (FEditCol = 0)) then
  begin
    keyR := Rect(indentX + P.Scale(indent), ARowRect.Top, splitX - P.Scale(4), ARowRect.Bottom);
    P.DrawText(keyR, r.EffectiveKey, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
      keyCol, taLeftJustify, tlCenter, True);
  end;

  // Column divider. Its own key ('TyValueListEditorDivider') -- taking the colour from a
  // background, like every other rule/line key in the library ('TyGridLine'). Silent theme =>
  // the old derivation, the row text colour at a fixed alpha.
  if tpBackground in divSty.Present then divider := divSty.Background.Color
  else divider := (AStyle.TextColor and $00FFFFFF) or $28000000;
  P.Bitmap.Canvas2D.fillStyle(TyColorToBGRA(divider));
  P.Bitmap.Canvas2D.fillRect(splitX, ARowRect.Top + P.Scale(2), 1,
    (ARowRect.Bottom - ARowRect.Top) - P.Scale(4));

  // Value cell (skipped while ITS inline editor is open -- a KEY edit on this row leaves the
  // value cell alone, so the row still reads as the thing being renamed).
  if (AIndex <> FEditFlat) or (FEditCol <> 1) then
  begin
    valR := Rect(splitX + pad, ARowRect.Top, ARowRect.Right - P.Scale(4), ARowRect.Bottom);
    // '…' affordance for the ellipsis-dialog editors (font / custom), at the right edge. (vekColor
    // uses a dropdown, so it shows a swatch instead of a '…'.)
    if r.EditorKind in [vekFont, vekDialog] then
    begin
      P.DrawText(Rect(valR.Right - P.Scale(16), valR.Top, valR.Right, valR.Bottom), '…',
        AStyle.FontName, ResolveFontSize(AStyle) + 2, 700, valDef, taCenter, tlCenter, False);
      valR.Right := valR.Right - P.Scale(18);
    end;
    { colour swatch for a colour row -- one that HAS a colour. A row with no value (several
      objects that disagree, a value not read yet) is drawn like any other empty value:
      StringToColorDef's fallback would paint it black, which reads as "the colour is black". }
    if (r.EditorKind = vekColor) and (r.Value <> '') then
    begin
      sw := (ARowRect.Bottom - ARowRect.Top) - P.Scale(8);
      if sw < 6 then sw := 6;
      swR := Rect(valR.Left, ARowRect.Top + ((ARowRect.Bottom - ARowRect.Top) - sw) div 2,
        valR.Left + sw, ARowRect.Top + ((ARowRect.Bottom - ARowRect.Top) - sw) div 2 + sw);
      P.Bitmap.Canvas2D.fillStyle(TyColorToBGRA(TyColorFromLCL(StringToColorDef(r.Value, clBlack), 255)));
      P.Bitmap.Canvas2D.fillRect(swR.Left, swR.Top, sw, sw);
      P.StrokeBorder(swR, 0, 1, valDef);
      valR.Left := valR.Left + sw + P.Scale(5);
    end;
    // optional image
    if (FImages <> nil) and (r.ImageIndex >= 0) and (r.ImageIndex < TyImageCount(FImages)) then
    begin
      imgSz := (ARowRect.Bottom - ARowRect.Top) - P.Scale(6);
      if imgSz < 8 then imgSz := 8;
      { a font glyph of our own list in the value column's ink for this row's state }
      TyBlitImageScaled(P, FImages, r.ImageIndex, valR.Left,
        ARowRect.Top + ((ARowRect.Bottom - ARowRect.Top - imgSz) div 2), imgSz, False, valDef);
      valR.Left := valR.Left + imgSz + P.Scale(4);
    end;
    { The per-row override still wins over the theme -- an app that colours one value red
      means it, and the value column's key only supplies the DEFAULT. }
    if r.TextColor <> clDefault then valCol := TyColorFromLCL(r.TextColor, 255)
    else valCol := valDef;
    if r.Bold then weight := 700 else weight := AStyle.FontWeight;
    P.DrawText(valR, r.EffectiveValue, AStyle.FontName, ResolveFontSize(AStyle), weight,
      valCol, taLeftJustify, tlCenter, True);
  end;
end;

{ ---- mouse / keyboard ---- }

procedure TTyCustomValueListEditor.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var flat: Integer;
begin
  if (Button = mbLeft) and SplitHit(X, Y) then
  begin
    FDraggingSplit := True;
    Exit;   // start dragging the divider (don't select / edit)
  end;
  flat := FlatAtY(Y);
  if (Button = mbLeft) and TriangleHit(flat, X) then
  begin
    SetExpanded(FFlatRow[flat], not FFlatRow[flat].Expanded);
    Exit;
  end;
  inherited MouseDown(Button, Shift, X, Y);   // focus + row selection
  if (Button = mbLeft) and not FReadOnly and (flat >= 0) then
  begin
    { #183: the '…' painted at the end of a font or dialog row runs the dialog at once. It took
      a second click: the first only opened the inline text, with a '…' of its own. }
    if PtInRect(DialogButtonRect(flat), Point(X, Y)) then
    begin
      if FEditFlat >= 0 then EndEdit(True);
      if flat <= High(FFlatRow) then InvokeRowDialog(flat);
    end
    else if X >= SplitXDp then BeginEdit(flat)
    { keyEdit turns the key cell into the second editable column. Off, a click left of the
      divider keeps doing what it always did: commit whatever was open and select the row. }
    else if keyEdit in FKeyOptions then BeginKeyEdit(flat)
    else if FEditFlat >= 0 then EndEdit(True);
  end;
end;

procedure TTyCustomValueListEditor.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  if FDraggingSplit then
  begin
    SetKeyColumnWidth(Round((X - ContentLeftDp) * 96 / Font.PixelsPerInch));
    Exit;
  end;
  TyLendCursor(Self, FSplitCursor, SplitHit(X, Y), crHSplit);   { #154: the own Cursor given back }
  inherited MouseMove(Shift, X, Y);
end;

procedure TTyCustomValueListEditor.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if FDraggingSplit and (Button = mbLeft) then FDraggingSplit := False;
  inherited MouseUp(Button, Shift, X, Y);
end;

procedure TTyCustomValueListEditor.KeyDown(var Key: Word; Shift: TShiftState);
var at: Integer;
begin
  { keyAdd / keyDelete are ROW-SET gestures, so they run before the edit keys and regardless of
    whether an editor is open -- but never while the control is ReadOnly, which outranks all of
    KeyOptions. LCL: valedit.pas:1296-1312. }
  if not FReadOnly then
  begin
    { Insert with NO modifiers. LCL inserts AT the current row rather than appending
      (InsertRow('','',False), valedit.pas:1301), so the new row lands where the user is looking. }
    if (keyAdd in FKeyOptions) and (Key = VK_INSERT) and (Shift = []) then
    begin
      if FEditFlat >= 0 then EndEdit(True);
      InsertRow('', '', False);
      Key := 0;
      Exit;
    end;
    { Ctrl+Delete, not bare Delete: bare Delete belongs to the text being typed, and LCL carries
      the same note (valedit.pas:1308-1309) after testers reported Delphi's documented plain
      Delete never actually fires. }
    if (keyDelete in FKeyOptions) and (Key = VK_DELETE) and (Shift = [ssModifier]) then
    begin
      at := CurrentRootIndex;      // DeleteRow is indexed by ROOT row; selection is a flat index
      if at >= 0 then
      begin
        if FEditFlat >= 0 then EndEdit(False);   // the row is going away: do not commit into it
        DeleteRow(at);
      end;
      Key := 0;
      Exit;
    end;
  end;
  { #183: Alt+Right opens the current row, Alt+Left closes it, as in LCL's object inspector
    (objectinspector.pp, HandleStandardKeys) -- without them a row's children were reachable by
    the mouse alone. }
  if ((Key = VK_RIGHT) or (Key = VK_LEFT)) and (Shift = [ssAlt]) and (ItemIndex >= 0)
    and (ItemIndex <= High(FFlatRow)) and FFlatRow[ItemIndex].HasChildren
    and (FFlatRow[ItemIndex].Expanded <> (Key = VK_RIGHT)) then
  begin
    SetExpanded(FFlatRow[ItemIndex], Key = VK_RIGHT);
    Key := 0;
    Exit;
  end;
  { #183: Ctrl+Enter runs the dialog of a font or dialog row, as in LCL's object inspector
    (objectinspector.pp: Ctrl+Enter -> ToggleRow -> DoCallEdit). }
  if (Key = VK_RETURN) and (Shift = [ssCtrl]) and (ItemIndex >= 0)
    and (ItemIndex <= High(FFlatRow)) and not FReadOnly
    and (FFlatRow[ItemIndex].EditorKind in [vekFont, vekDialog]) then
  begin
    Key := 0;
    InvokeRowDialog(ItemIndex);
    Exit;
  end;
  { A heading has nothing to edit: Enter opens or closes it instead. }
  if (Key = VK_RETURN) and (Shift = []) and (ItemIndex >= 0) and (ItemIndex <= High(FFlatRow))
    and FFlatRow[ItemIndex].Heading and (FEditFlat < 0) then
  begin
    SetExpanded(FFlatRow[ItemIndex], not FFlatRow[ItemIndex].Expanded);
    Key := 0;
    Exit;
  end;
  if ((Key = VK_F2) or (Key = VK_RETURN)) and (Shift = []) and (ItemIndex >= 0)
    and not FReadOnly and (FEditFlat < 0) then
  begin
    BeginEdit(ItemIndex);
    Key := 0;
    Exit;
  end;
  { Shift+F2 opens the KEY cell -- F2 is already taken by the value editor, and keyEdit must be
    reachable without a mouse or the flag is only half there. }
  if (Key = VK_F2) and (Shift = [ssShift]) and (ItemIndex >= 0)
    and not FReadOnly and (keyEdit in FKeyOptions) then
  begin
    BeginKeyEdit(ItemIndex);
    Key := 0;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

initialization
  { A heading row is a row: a theme that styles the rows reaches the headings too, and
    TyValueListEditorGroup says only how a heading differs. }
  TyTryRegisterTypeKeyParent('TyValueListEditorGroup', 'TyValueListEditorRow');

finalization
  TyUnregisterTypeKeyParent('TyValueListEditorGroup');

end.
