unit tyControls.DB.Lists;
{$mode objfpc}{$H+}
{ The data-aware lists (issue #34): TTyDBComboBox, TTyDBListBox, TTyDBLookupComboBox and
  TTyDBLookupListBox -- LCL's TDBComboBox, TDBListBox, TDBLookupComboBox and TDBLookupListBox on
  the library's own controls. Split as the rest of the library is; the lookup controls derive
  from the data-aware combo box and list box, as LCL's do, and use LCL's TDBLookup for the list
  they show.

  THE COMBO BOX AND THE LIST BOX hold a text value: they show Field.Text (selecting the item
  that has it) and write their text back with Field.Text. A change the user makes -- picking an
  item, typing in an editable combo box -- puts the dataset in dsEdit and marks the link
  modified; it is written on Enter, on EditingDone, when the control (or the combo box's
  editable field) loses focus, or by a Post made elsewhere. Escape takes it back: in the combo
  box, the whole record is cancelled when this control put it in dsEdit (LCL's EditingSource
  rule), otherwise the control goes back to the field. The combo box's own ReadOnly only
  reaches its editable field; with csDropDownList a pick from the list is undone instead, as
  any change is when the dataset cannot be edited. Setting the combo box's ItemIndex or Text
  from code is an edit too (as setting a TTyDBEdit's Text is); the list box's ItemIndex from
  code is not -- it tells a user's selection from its own.

  THE LOOKUP CONTROLS show the ListField of the ListSource rows and write the KeyField of the
  picked row into DataField -- or, for a lookup field (fkLookup), use the field's own
  definition and write its key fields. A pick is written into the record at once, as LCL's
  lookup controls write it. NullValueKey (a shortcut, 0 = none) clears the field. KeyValue is
  the selected row's key; setting it selects a row without editing the field -- it is for a
  lookup control used as a plain list, with no DataSource. EmptyValue / DisplayEmpty put a
  first row that stands for EmptyValue. The default Style of the lookup combo box is the
  library's csDropDownList (LCL's is csDropDown): a lookup can only hold a value of the list.

  SEVERAL LIST FIELDS (#465). ListField may name several fields of the list dataset, separated by
  ';' ('Name;City'). The rows then show every one of them side by side, as VCL's lookup controls
  do: in the list box, and in the combo box's drop-down; the combo box's field shows the one
  ListFieldIndex picks, which is also the text a row has in Items (and the one typed text is
  matched against). Each column is the field's DisplayWidth characters wide (the width of a '0'
  in the row's font, and a little room either side); the last one takes the rest of the row. A
  field's Alignment places its text (numbers to the right), and a line in the theme's
  '--grid-line-color' parts two columns. Right-to-left, the columns run from the right. For a
  lookup field (fkLookup) the columns are the field's LookupResultField and then the ListField
  fields of its lookup dataset. ListColumnCount, ListColumns[] and ListColumnText[] tell an
  owner-drawn list what there is to draw; DefaultDrawItem draws the columns.

  DROP-DOWN ALIGNMENT (#465). A combo box's drop-down is as wide as the field, or ItemWidth
  (VCL's DropDownWidth) when that is wider; DropDownAlign says which edges line up then: the left
  ones (daLeft, the default), the right ones (daRight), or the middle (daCenter) -- VCL's
  TDropDownAlign. Right-to-left, left and right change places, as in VCL. The drop-down stays on
  its monitor's work area. }
interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, Variants, DB, DBCtrls,
  tyControls.Types, tyControls.Painter, tyControls.ComboBox, tyControls.ListBox,
  tyControls.DB.Common;

type
  { #465: which edges of a lookup combo box's drop-down line up with the field's when the
    drop-down is wider (ItemWidth): left, right, or the middles. VCL's TDropDownAlign values. }
  TTyDropDownAlign = (daLeft, daRight, daCenter);

  { #465: one column of a lookup's rows -- a field the ListField names: its name, its title
    (DisplayLabel), its width in characters (DisplayWidth) and where its text goes in the column
    (Alignment). }
  TTyLookupColumn = record
    FieldName: string;
    Title: string;
    DisplayWidth: Integer;
    Alignment: TAlignment;
  end;
  TTyLookupColumns = array of TTyLookupColumn;

  { A combo box bound to a text field (Field.Text in, Text out). }
  TTyCustomDBComboBox = class(TTyCustomComboBox)
  private
    FDataLink: TFieldDataLink;
    FLoading: Boolean;
    FInUserEdit: Boolean;
    FLoaded: TTyDBLoadedValue;
    function GetDataField: string;
    function GetDataSource: TDataSource;
    function GetField: TField;
    function GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetReadOnly(AValue: Boolean);
    { Show AText, selecting the item that has it, as a load (not the user's change). }
    procedure ShowText(const AText: string);
    procedure CommitEdit;
    { Escape, from the combo box or its editable field: True when there was an edit to take back. }
    function UndoEdit: Boolean;
    procedure CMGetDataLink(var Message: TLMessage); message CM_GETDATALINK;
  protected
    function GetStyleTypeKey: string; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DataChange(Sender: TObject); virtual;
    procedure UpdateData(Sender: TObject); virtual;
    { The base control's one change notification: a pick, a key, typing in the field -- and
      code setting ItemIndex or Text. Ignored while the field is loaded and while the control
      itself is read from a form. }
    procedure Change; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    { With an editable field, the keys go to that child edit; Escape and Enter come on to the
      combo box here once the field is done with them. }
    function ChildKey(var Message: TLMKey): Boolean; override;
    { The editable field lost the focus. }
    procedure DoEditorCommit; override;
    procedure DoExit; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure EditingDone; override;
    function ExecuteAction(AAction: TBasicAction): Boolean; override;
    function UpdateAction(AAction: TBasicAction): Boolean; override;
    property Field: TField read GetField;
    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    { The editable field's read-only switch, and the link's: either keeps the field as it is. }
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property ItemIndex stored False;
    property Text stored False;
  end;

  { TTyDBComboBox publishes TTyCustomDBComboBox's properties; everything lives in TTyCustomDBComboBox. }
  TTyDBComboBox = class(TTyCustomDBComboBox)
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
    property Text;
    property DropDownCount;
    property Sorted;
    property MaxLength;
    property CharCase;
    property Style;
    property ItemHeight;
    property ItemWidth;
    property TextHint;
    property ReadOnly;
    property OnDrawItem;
    property OnMeasureItem;
    property OnChange;
    property OnSelect;
    property OnDropDown;
    property OnCloseUp;
    property OnGetItems;
    property Align;
    property Anchors;
    property DataField;
    property DataSource;
    property AutoFilter;
    property AutoComplete;
    property AutoCompleteText;
    property AutoDropDown;
  end;

  { A list box bound to a text field: the item whose text is Field.Text is selected; the
    user's selection is written with Field.Text. Single selection only. }
  TTyCustomDBListBox = class(TTyCustomListBox)
  private
    FDataLink: TFieldDataLink;
    FLoading: Boolean;
    FInUserEdit: Boolean;
    FLoaded: TTyDBLoadedValue;
    function GetDataField: string;
    function GetDataSource: TDataSource;
    function GetField: TField;
    function GetReadOnly: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetReadOnly(AValue: Boolean);
    { Select AIndex as a load: not the user's selection, and not reported as one. }
    procedure ShowIndex(AIndex: Integer);
    procedure CMGetDataLink(var Message: TLMessage); message CM_GETDATALINK;
  protected
    function GetStyleTypeKey: string; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure DataChange(Sender: TObject); virtual;
    procedure UpdateData(Sender: TObject); virtual;
    { AUser (the selection moved under the mouse or a key) is an edit; code is not. }
    procedure DoSelectionChange(AUser: Boolean); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    { No virtual mode: Items are the values the field is chosen among, and the field's text is
      found in them -- a list of OnData rows has none to find it in. lbVirtual acts as
      lbStandard, lbVirtualOwnerDraw as lbOwnerDrawFixed. }
    function AllowsVirtualStyle: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure EditingDone; override;
    function ExecuteAction(AAction: TBasicAction): Boolean; override;
    function UpdateAction(AAction: TBasicAction): Boolean; override;
    property Field: TField read GetField;
    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property ItemIndex stored False;
  end;

  { TTyDBListBox publishes TTyCustomDBListBox's properties; everything lives in TTyCustomDBListBox. }
  TTyDBListBox = class(TTyCustomDBListBox)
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
    property Style;
    property Items;
    property ItemIndex;
    property MultiSelect;
    property ExtendedSelect;
    property Sorted;
    property ItemHeight;
    property ScrollWidth;
    property ScrollBarAutoHide;
    property TopIndex;
    property Columns;
    property TabWidth;
    property OnChange;
    property OnSelectionChange;
    property OnDrawItem;
    property OnMeasureItem;
    property Align;
    property Anchors;
    property DataField;
    property DataSource;
    property ReadOnly;
  end;

  { A combo box that picks a row of ListSource: it shows the row's ListField and writes its
    KeyField into DataField. }
  TTyCustomDBLookupComboBox = class(TTyCustomDBComboBox)
  private
    FLookup: TDBLookup;
    { The field the list was last built for: a new DataField builds it again. }
    FLookupField: TField;
    { The row DataChange selected: two rows may show the same text, so a pick of the other
      one is told by its index. }
    FLoadedIndex: Integer;
    { #465: the rows TDBLookup fills -- with each row's column texts kept beside it -- and Items
      shows. }
    FRows: TStringList;
    FDropDownAlign: TTyDropDownAlign;
    FShowColumnHeaders: Boolean;
    function GetListColumnCount: Integer;
    function GetListColumn(AColumn: Integer): TTyLookupColumn;
    function GetListColumnText(AIndex, AColumn: Integer): string;
    procedure SetShowColumnHeaders(AValue: Boolean);
    procedure RowsChanged(Sender: TObject);
    procedure RowsResolve(AFields: TList);
    procedure AlignDropDown;
    procedure DeferredAlignDropDown(Data: PtrInt);
    function GetKeyField: string;
    function GetListField: string;
    function GetListFieldIndex: Integer;
    function GetListSource: TDataSource;
    function GetLookupCache: Boolean;
    function GetNullValueKey: TShortCut;
    function GetEmptyValue: string;
    function GetDisplayEmpty: string;
    function GetScrollListDataset: Boolean;
    function GetKeyValue: Variant;
    procedure SetKeyField(const AValue: string);
    procedure SetListField(const AValue: string);
    procedure SetListFieldIndex(AValue: Integer);
    procedure SetListSource(AValue: TDataSource);
    procedure SetLookupCache(AValue: Boolean);
    procedure SetNullValueKey(AValue: TShortCut);
    procedure SetEmptyValue(const AValue: string);
    procedure SetDisplayEmpty(const AValue: string);
    procedure SetScrollListDataset(AValue: Boolean);
    procedure SetKeyValue(const AValue: Variant);
    { Build the list from ListSource (or the lookup field) and select the field's row. }
    procedure UpdateLookup;
  protected
    function GetStyleTypeKey: string; override;
    procedure DataChange(Sender: TObject); override;
    procedure UpdateData(Sender: TObject); override;
    { A pick from the list is written into the record at once. }
    procedure Change; override;
    { The user's pick; with no field to write, ScrollListDataset moves ListSource to it. }
    procedure DoSelect; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Loaded; override;
    { #465: the drop-down's rows draw the columns. }
    function CreatePopupList: TTyCustomListBox; override;
    function PopupHeightFor(ACount, APPI: Integer): Integer; override;
    { #465: the drop-down, once open, lines up as DropDownAlign says. }
    procedure DoDropDown; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property KeyValue: Variant read GetKeyValue write SetKeyValue;
    property KeyField: string read GetKeyField write SetKeyField;
    property ListField: string read GetListField write SetListField;
    property ListFieldIndex: Integer read GetListFieldIndex write SetListFieldIndex default 0;
    property ListSource: TDataSource read GetListSource write SetListSource;
    property LookupCache: Boolean read GetLookupCache write SetLookupCache default False;
    property NullValueKey: TShortCut read GetNullValueKey write SetNullValueKey default 0;
    property EmptyValue: string read GetEmptyValue write SetEmptyValue;
    property DisplayEmpty: string read GetDisplayEmpty write SetDisplayEmpty;
    property ScrollListDataset: Boolean read GetScrollListDataset write SetScrollListDataset default False;
    { The rows come from ListSource, not from the form file. }
    property Items stored False;
    { #465: the fields the rows show (one for a single ListField; then the rows are plain text),
      each field's column, and the text row AIndex (of Items) shows in column AColumn. }
    property ListColumnCount: Integer read GetListColumnCount;
    property ListColumns[AColumn: Integer]: TTyLookupColumn read GetListColumn;
    property ListColumnText[AIndex, AColumn: Integer]: string read GetListColumnText;
    property DropDownAlign: TTyDropDownAlign read FDropDownAlign write FDropDownAlign
      default daLeft;
    property ShowColumnHeaders: Boolean read FShowColumnHeaders write SetShowColumnHeaders
      default False;
  end;

  { TTyDBLookupComboBox publishes TTyCustomDBLookupComboBox's properties; everything lives in TTyCustomDBLookupComboBox. }
  TTyDBLookupComboBox = class(TTyCustomDBLookupComboBox)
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
    property Text;
    property DropDownCount;
    property Sorted;
    property MaxLength;
    property CharCase;
    property Style;
    property ItemHeight;
    property ItemWidth;
    property TextHint;
    property ReadOnly;
    property OnDrawItem;
    property OnMeasureItem;
    property OnChange;
    property OnSelect;
    property OnDropDown;
    property OnCloseUp;
    property OnGetItems;
    property Align;
    property Anchors;
    property DataField;
    property DataSource;
    property KeyField;
    property ListField;
    property ListFieldIndex;
    property ListSource;
    property LookupCache;
    property NullValueKey;
    property EmptyValue;
    property DisplayEmpty;
    property ScrollListDataset;
    property DropDownAlign;
    property ShowColumnHeaders;
  end;

  { A list box that picks a row of ListSource: TTyDBLookupComboBox's mapping as a list. }
  TTyCustomDBLookupListBox = class(TTyCustomDBListBox)
  private
    FLookup: TDBLookup;
    FLookupField: TField;
    { #465: see TTyCustomDBLookupComboBox.FRows. }
    FRows: TStringList;
    FShowColumnHeaders: Boolean;
    function GetListColumnCount: Integer;
    function GetListColumn(AColumn: Integer): TTyLookupColumn;
    function GetListColumnText(AIndex, AColumn: Integer): string;
    procedure SetShowColumnHeaders(AValue: Boolean);
    procedure RowsChanged(Sender: TObject);
    procedure RowsResolve(AFields: TList);
    function GetKeyField: string;
    function GetListField: string;
    function GetListFieldIndex: Integer;
    function GetListSource: TDataSource;
    function GetLookupCache: Boolean;
    function GetNullValueKey: TShortCut;
    function GetEmptyValue: string;
    function GetDisplayEmpty: string;
    function GetScrollListDataset: Boolean;
    function GetKeyValue: Variant;
    procedure SetKeyField(const AValue: string);
    procedure SetListField(const AValue: string);
    procedure SetListFieldIndex(AValue: Integer);
    procedure SetListSource(AValue: TDataSource);
    procedure SetLookupCache(AValue: Boolean);
    procedure SetNullValueKey(AValue: TShortCut);
    procedure SetEmptyValue(const AValue: string);
    procedure SetDisplayEmpty(const AValue: string);
    procedure SetScrollListDataset(AValue: Boolean);
    procedure SetKeyValue(const AValue: Variant);
    procedure UpdateLookup;
  protected
    function GetStyleTypeKey: string; override;
    procedure DataChange(Sender: TObject); override;
    procedure UpdateData(Sender: TObject); override;
    { The user's pick is written into the record at once. }
    procedure DoSelectionChange(AUser: Boolean); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure Loaded; override;
    { #192: MultiSelect and ExtendedSelect -- a lookup list holds one key, and LCL does not publish
      them either. 4.0 does not publish them; a value a form saved by 3.x holds is read past. }
    procedure DefineProperties(Filer: TFiler); override;
    { #465: a row of several list fields is drawn as columns. }
    procedure PaintItemDefault(P: TTyPainter; const ARect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
    function HeaderHeightAt(APPI: Integer): Integer; override;
    procedure PaintHeader(P: TTyPainter; const ARect: TRect); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property KeyValue: Variant read GetKeyValue write SetKeyValue;
    property KeyField: string read GetKeyField write SetKeyField;
    property ListField: string read GetListField write SetListField;
    property ListFieldIndex: Integer read GetListFieldIndex write SetListFieldIndex default 0;
    property ListSource: TDataSource read GetListSource write SetListSource;
    property LookupCache: Boolean read GetLookupCache write SetLookupCache default False;
    property NullValueKey: TShortCut read GetNullValueKey write SetNullValueKey default 0;
    property EmptyValue: string read GetEmptyValue write SetEmptyValue;
    property DisplayEmpty: string read GetDisplayEmpty write SetDisplayEmpty;
    property ScrollListDataset: Boolean read GetScrollListDataset write SetScrollListDataset default False;
    property Items stored False;
    { #465: as TTyCustomDBLookupComboBox's. }
    property ListColumnCount: Integer read GetListColumnCount;
    property ListColumns[AColumn: Integer]: TTyLookupColumn read GetListColumn;
    property ListColumnText[AIndex, AColumn: Integer]: string read GetListColumnText;
    property ShowColumnHeaders: Boolean read FShowColumnHeaders write SetShowColumnHeaders
      default False;
  end;

  { TTyDBLookupListBox publishes TTyCustomDBLookupListBox's properties; everything lives in TTyCustomDBLookupListBox. }
  TTyDBLookupListBox = class(TTyCustomDBLookupListBox)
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
    property Sorted;
    property ItemHeight;
    property ScrollWidth;
    property ScrollBarAutoHide;
    property TopIndex;
    property OnChange;
    property OnSelectionChange;
    property Align;
    property Anchors;
    property DataField;
    property DataSource;
    property KeyField;
    property ListField;
    property ListFieldIndex;
    property ListSource;
    property LookupCache;
    property NullValueKey;
    property EmptyValue;
    property DisplayEmpty;
    property ReadOnly;
    property ScrollListDataset;
    property ShowColumnHeaders;
  end;

{ #465: where a drop-down APopupWidth wide goes, left edge in screen px, below a field AAnchor
  (screen rect): AAlign's edges together (ARightToLeft swaps left and right, as VCL's), then
  moved sideways to stay inside AWorkArea. }
function TyLookupDropDownLeft(const AAnchor: TRect; APopupWidth: Integer;
  AAlign: TTyDropDownAlign; ARightToLeft: Boolean; const AWorkArea: TRect): Integer;

implementation

uses
  Math, Forms, tyControls.StyleModel, tyControls.Base, tyControls.Popup;

type
  TLookupResolve = procedure(AFields: TList) of object;

  { #465: the rows TDBLookup fills (it is given this list as its control items): each row added
    is read off the list dataset's record it is added from, so every list field's text is kept
    beside it, in the same place -- also where a sorted list puts the row, and not at all for a
    duplicate a sorted list drops. Items mirrors this list. }
  TLookupRows = class(TStringList)
  private
    FResolve: TLookupResolve;
    FFields: TList;         // the list fields, resolved at the first row after a Clear
    FResolved: Boolean;
    FCols: TTyLookupColumns;
    FTexts: array of TStringArray;
    FMainColumn: Integer;   // the column whose text is the row's (ListFieldIndex's)
    { The next row added is the EmptyValue row (TDBLookup adds it first): it has no record. }
    FExpectEmpty: Boolean;
    FEmptyPending: Boolean;
    procedure Resolve;
  protected
    procedure InsertItem(Index: Integer; const S: string; O: TObject); override;
  public
    constructor Create(AResolve: TLookupResolve);
    destructor Destroy; override;
    procedure Clear; override;
    procedure Delete(Index: Integer); override;
    function ColumnCount: Integer;
    function Text(AIndex, AColumn: Integer): string;
  end;

constructor TLookupRows.Create(AResolve: TLookupResolve);
begin
  inherited Create;
  FResolve := AResolve;
  FFields := TList.Create;
end;

destructor TLookupRows.Destroy;
begin
  FreeAndNil(FFields);
  inherited Destroy;
end;

procedure TLookupRows.Resolve;
var
  i: Integer;
  f: TField;
begin
  FResolved := True;
  FFields.Clear;
  if Assigned(FResolve) then FResolve(FFields);
  SetLength(FCols, FFields.Count);
  for i := 0 to FFields.Count - 1 do
  begin
    f := TField(FFields[i]);
    FCols[i].FieldName := f.FieldName;
    FCols[i].Title := f.DisplayLabel;
    FCols[i].DisplayWidth := f.DisplayWidth;
    FCols[i].Alignment := f.Alignment;
  end;
end;

procedure TLookupRows.Clear;
begin
  inherited Clear;
  FTexts := nil;
  FResolved := False;
  FEmptyPending := FExpectEmpty;
end;

procedure TLookupRows.InsertItem(Index: Integer; const S: string; O: TObject);
var
  row: TStringArray;
  i, n: Integer;
begin
  if not FResolved then Resolve;
  row := nil;
  SetLength(row, Length(FCols));
  if FEmptyPending then
  begin
    { The EmptyValue row: DisplayEmpty in the row's column, nothing in the others. }
    FEmptyPending := False;
    if (FMainColumn >= 0) and (FMainColumn < Length(row)) then row[FMainColumn] := S;
  end
  else
    for i := 0 to FFields.Count - 1 do
      row[i] := TField(FFields[i]).DisplayText;
  inherited InsertItem(Index, S, O);
  n := Length(FTexts);
  SetLength(FTexts, n + 1);
  for i := n downto Index + 1 do
    FTexts[i] := FTexts[i - 1];
  FTexts[Index] := row;
end;

procedure TLookupRows.Delete(Index: Integer);
var
  i: Integer;
begin
  inherited Delete(Index);
  if (Index >= 0) and (Index < Length(FTexts)) then
  begin
    for i := Index to High(FTexts) - 1 do
      FTexts[i] := FTexts[i + 1];
    SetLength(FTexts, Length(FTexts) - 1);
  end;
end;

function TLookupRows.ColumnCount: Integer;
begin
  Result := Length(FCols);
end;

function TLookupRows.Text(AIndex, AColumn: Integer): string;
begin
  Result := '';
  if (AIndex < 0) or (AIndex >= Length(FTexts)) then Exit;
  if (AColumn < 0) or (AColumn >= Length(FTexts[AIndex])) then Exit;
  Result := FTexts[AIndex][AColumn];
end;

{ The list fields of a lookup control, as VCL's TDBLookupControl lists them: for a lookup field,
  the ListField fields of its lookup dataset with its LookupResultField first; otherwise the
  ListField fields of ListSource's dataset, or the first key field when ListField names none.
  Nothing while the dataset is closed. }
procedure ResolveListFields(ALink: TFieldDataLink; ALookup: TDBLookup; AFields: TList);
var
  ds: TDataSet;
  f: TField;
  keys: TList;
begin
  AFields.Clear;
  if (ALink.Field <> nil) and (ALink.Field.FieldKind = fkLookup) then
  begin
    ds := ALink.Field.LookupDataSet;
    if (ds = nil) or not ds.Active then Exit;
    if ALookup.ListField <> '' then ds.GetFieldList(AFields, ALookup.ListField);
    f := ds.FindField(ALink.Field.LookupResultField);
    if (f <> nil) and (AFields.IndexOf(f) < 0) then AFields.Insert(0, f);
    Exit;
  end;
  if ALookup.ListSource = nil then Exit;
  ds := ALookup.ListSource.DataSet;
  if (ds = nil) or not ds.Active then Exit;
  if ALookup.ListField <> '' then ds.GetFieldList(AFields, ALookup.ListField);
  if (AFields.Count = 0) and (ALookup.KeyField <> '') then
  begin
    keys := TList.Create;
    try
      ds.GetFieldList(keys, ALookup.KeyField);
      if keys.Count > 0 then AFields.Add(keys[0]);
    finally
      keys.Free;
    end;
  end;
end;

{ The column a lookup's rows show their own text in: ListFieldIndex's, the first for a lookup
  field (TDBLookup's FListField). }
function MainColumnOf(ALink: TFieldDataLink; ALookup: TDBLookup): Integer;
begin
  if (ALink.Field <> nil) and (ALink.Field.FieldKind = fkLookup) then
    Result := 0
  else
    Result := ALookup.ListFieldIndex;
end;

{ #465: one row of columns in ARect (layout px): ARows' texts of row ARow, each column its
  field's DisplayWidth characters of a '0' in the row's font and AGap either side, the last to
  the row's end; a ALine-coloured line between two; the row's padding at its two ends. ARtl
  runs the columns from the right, their alignment mirrored. }
procedure PaintLookupColumns(P: TTyPainter; const ARect: TRect; ARows: TLookupRows; ARow: Integer;
  const AStyle: TTyStyleSet; AFontPx: Integer; ARtl: Boolean; ALine: TTyColor);
var
  n, j, charW, gap, x, w, lead, trail, rowEnd: Integer;
  colR, textR: TRect;
  al: TAlignment;
  CellText: string;
begin
  n := ARows.ColumnCount;
  if n = 0 then Exit;
  charW := P.MeasureText('0', AStyle.FontName, AFontPx, AStyle.FontWeight).cx;
  gap := P.Scale(2);
  lead := P.Scale(AStyle.Padding.Left);
  trail := P.Scale(AStyle.Padding.Right);
  x := 0;                                 // from the row's leading edge
  rowEnd := ARect.Right - ARect.Left;
  for j := 0 to n - 1 do
  begin
    if x >= rowEnd then Break;
    if j < n - 1 then
      w := ARows.FCols[j].DisplayWidth * charW + 2 * gap
    else
      w := rowEnd - x;
    if (j = 0) and (j < n - 1) then Inc(w, lead);
    if x + w > rowEnd then w := rowEnd - x;
    if ARtl then
      colR := Rect(ARect.Right - x - w, ARect.Top, ARect.Right - x, ARect.Bottom)
    else
      colR := Rect(ARect.Left + x, ARect.Top, ARect.Left + x + w, ARect.Bottom);
    textR := colR;
    InflateRect(textR, -gap, 0);
    { the row's own padding at its two ends }
    if j = 0 then
      if ARtl then Dec(textR.Right, lead) else Inc(textR.Left, lead);
    if j = n - 1 then
      if ARtl then Inc(textR.Left, trail) else Dec(textR.Right, trail);
    al := ARows.FCols[j].Alignment;
    if ARtl then
      case al of
        taLeftJustify: al := taRightJustify;
        taRightJustify: al := taLeftJustify;
      end;
    if ARow < 0 then CellText := ARows.FCols[j].Title
    else CellText := ARows.Text(ARow, j);
    if textR.Right > textR.Left then
      P.DrawText(textR, CellText, AStyle.FontName, AFontPx, AStyle.FontWeight,
        AStyle.TextColor, al, tlCenter, True);
    x := x + w;
    if j < n - 1 then
    begin
      if ARtl then
        P.DrawRule(ARect.Right - x - 1, ARect.Top, ARect.Right - x - 1, ARect.Bottom,
          TyColorToBGRA(ALine))
      else
        P.DrawRule(ARect.Left + x, ARect.Top, ARect.Left + x, ARect.Bottom, TyColorToBGRA(ALine));
      Inc(x);   // the line's own pixel
    end;
  end;
end;

procedure PaintLookupHeader(P: TTyPainter; const ARect: TRect; ARows: TLookupRows;
  const AHeader, ARow: TTyStyleSet; AFontPx: Integer; ARtl: Boolean; ALine: TTyColor);
var
  TextStyle: TTyStyleSet;
begin
  P.FillBackground(ARect, AHeader.Background, TyCorners(0, 0, 0, 0));
  TextStyle := ARow;
  TextStyle.TextColor := AHeader.TextColor;
  PaintLookupColumns(P, ARect, ARows, -1, TextStyle, AFontPx, ARtl, ALine);
  P.DrawRule(ARect.Left, ARect.Bottom - 1, ARect.Right, ARect.Bottom - 1, TyColorToBGRA(ALine));
end;

function TyLookupDropDownLeft(const AAnchor: TRect; APopupWidth: Integer;
  AAlign: TTyDropDownAlign; ARightToLeft: Boolean; const AWorkArea: TRect): Integer;
begin
  if ARightToLeft then
    case AAlign of
      daLeft: AAlign := daRight;
      daRight: AAlign := daLeft;
    end;
  case AAlign of
    daRight: Result := AAnchor.Right - APopupWidth;
    daCenter: Result := AAnchor.Left - (APopupWidth - (AAnchor.Right - AAnchor.Left)) div 2;
  else
    Result := AAnchor.Left;
  end;
  if Result + APopupWidth > AWorkArea.Right then Result := AWorkArea.Right - APopupWidth;
  if Result < AWorkArea.Left then Result := AWorkArea.Left;
end;

type
  { #465: the lookup combo box's drop-down list: a row of several list fields is drawn as
    columns. Its Owner is the combo box (CreatePopupList), as every popup list's is. }
  TTyDBLookupPopupList = class(TTyComboPopupList)
  protected
    procedure PaintItemDefault(P: TTyPainter; const ARect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
    function HeaderHeightAt(APPI: Integer): Integer; override;
    procedure PaintHeader(P: TTyPainter; const ARect: TRect); override;
  end;

function TTyDBLookupPopupList.HeaderHeightAt(APPI: Integer): Integer;
var
  Combo: TTyCustomDBLookupComboBox;
begin
  Combo := Owner as TTyCustomDBLookupComboBox;
  Result := 0;
  if Combo.ShowColumnHeaders and (Combo.ListColumnCount > 0) then
    Result := MulDiv(ItemHeight, APPI, TyDesignPPI);
end;

procedure TTyDBLookupPopupList.PaintHeader(P: TTyPainter; const ARect: TRect);
var
  RowStyle, HeaderStyle: TTyStyleSet;
begin
  RowStyle := PartStyle(GetItemStyleTypeKey, '', []);
  HeaderStyle := PartStyle('TyGridHeader', StyleClass, []);
  PaintLookupHeader(P, ARect, TLookupRows(TTyCustomDBLookupComboBox(Owner).FRows),
    HeaderStyle, RowStyle, ResolveFontSize(RowStyle), RtlRowLayout,
    StyleColor('--grid-line-color', HeaderStyle.BorderColor));
end;

procedure TTyDBLookupPopupList.PaintItemDefault(P: TTyPainter; const ARect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  combo: TTyCustomDBLookupComboBox;
  rows: TLookupRows;
  src: Integer;
begin
  combo := nil;
  if Owner is TTyCustomDBLookupComboBox then combo := TTyCustomDBLookupComboBox(Owner);
  if (combo = nil) or (combo.ListColumnCount < 2) then
  begin
    inherited PaintItemDefault(P, ARect, AIndex, AStyle);
    Exit;
  end;
  { The row of the combo box's Items: the same index while the drop-down shows them all, found
    by its text while it shows the typed prefix's rows (the combo box's own RowSourceIndex). }
  src := AIndex;
  if Items.Count <> combo.Items.Count then src := combo.Items.IndexOf(Items[AIndex]);
  rows := TLookupRows(combo.FRows);
  PaintLookupColumns(P, ARect, rows, src, AStyle, ResolveFontSize(AStyle), RtlRowLayout,
    StyleColor('--grid-line-color', AStyle.BorderColor));
end;

{ NullValueKey: AKey with AShift is the shortcut. Clears the field (for a lookup field, its key
  fields) when editing can begin -- what LCL's TDBLookup.HandleNullKey does, which it keeps
  private. Unbound, it only drops the selection; that part is the caller's. Returns True when
  the key was the shortcut. }
function NullKeyPressed(ALink: TFieldDataLink; ANullKey: TShortCut; AKey: Word;
  AShift: TShiftState; var AInUserEdit: Boolean): Boolean;
var
  fields: TList;
  i: Integer;
  started: Boolean;
begin
  Result := (ANullKey <> 0) and (KeyToShortCut(AKey, AShift) = ANullKey);
  if not Result or (ALink.Field = nil) then Exit;
  AInUserEdit := True;
  try
    started := ALink.Edit;
  finally
    AInUserEdit := False;
  end;
  if not started then Exit;
  if ALink.Field.FieldKind = fkLookup then
  begin
    fields := TList.Create;
    try
      ALink.DataSet.GetFieldList(fields, ALink.Field.KeyFields);
      for i := 0 to fields.Count - 1 do
        TField(fields[i]).Clear;
    finally
      fields.Free;
    end;
  end
  else
    ALink.Field.Clear;
end;

{ A lookup control with no field to write (the master/detail idiom): ScrollListDataset moves
  ListSource's dataset to the row the user picked, as LCL's controls do for an unbound pick
  (TDBLookup.UpdateData, which is not called here: its write-back reads the control's dataset
  whenever the data source is open, field or no field). }
procedure ScrollUnboundList(ALink: TFieldDataLink; ALookup: TDBLookup; AIndex: Integer);
var
  ds: TDataSet;
begin
  if (ALink.Field <> nil) or not ALookup.ScrollListDataset or (AIndex < 0)
    or (ALookup.ListSource = nil) then Exit;
  ds := ALookup.ListSource.DataSet;
  if (ds <> nil) and ds.Active then
    ds.Locate(ALookup.KeyField, ALookup.GetKeyValue(AIndex), []);
end;

{ ================================================================== TTyCustomDBComboBox == }

constructor TTyCustomDBComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csReplicatable];
  FDataLink := TFieldDataLink.Create;
  FDataLink.Control := Self;
  FDataLink.OnDataChange := @DataChange;
  FDataLink.OnUpdateData := @UpdateData;
end;

destructor TTyCustomDBComboBox.Destroy;
begin
  FDataLink.OnDataChange := nil;
  FDataLink.OnUpdateData := nil;
  FreeAndNil(FDataLink);
  inherited Destroy;
end;

function TTyCustomDBComboBox.GetStyleTypeKey: string;
begin
  Result := 'TyDBComboBox';
end;

function TTyCustomDBComboBox.GetDataField: string;
begin
  Result := FDataLink.FieldName;
end;

function TTyCustomDBComboBox.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

function TTyCustomDBComboBox.GetField: TField;
begin
  Result := FDataLink.Field;
end;

function TTyCustomDBComboBox.GetReadOnly: Boolean;
begin
  Result := FDataLink.ReadOnly;
end;

procedure TTyCustomDBComboBox.SetDataField(const AValue: string);
begin
  FDataLink.FieldName := AValue;
end;

procedure TTyCustomDBComboBox.SetDataSource(AValue: TDataSource);
begin
  ChangeDataSource(Self, FDataLink, AValue);
end;

procedure TTyCustomDBComboBox.SetReadOnly(AValue: Boolean);
begin
  TTyCustomComboBox(Self).ReadOnly := AValue;   // the editable field refuses typing...
  FDataLink.ReadOnly := AValue;                 // ...and the link refuses to start editing
end;

procedure TTyCustomDBComboBox.ShowText(const AText: string);
var
  was: Boolean;
  i: Integer;
begin
  was := FLoading;
  FLoading := True;
  try
    { Through Text first: a value that is not one of the Items still has to show in an
      editable field, and ItemIndex can only show the ones that are. }
    ItemIndex := -1;
    Text := AText;
    i := Items.IndexOf(AText);
    if i >= 0 then ItemIndex := i;   // -1 would empty the text again
    FLoaded := TyDBLoadedText(Text);
  finally
    FLoading := was;
  end;
end;

procedure TTyCustomDBComboBox.DataChange(Sender: TObject);
begin
  if FInUserEdit then Exit;
  if FDataLink.Field = nil then ShowText('') else ShowText(FDataLink.Field.Text);
end;

procedure TTyCustomDBComboBox.UpdateData(Sender: TObject);
begin
  FDataLink.Field.Text := Text;
  FLoaded := TyDBLoadedText(Text);   // what the field holds now: changing back is an edit again
end;

procedure TTyCustomDBComboBox.Change;
begin
  inherited Change;
  if FLoading or FInUserEdit or (csLoading in ComponentState) or (FDataLink = nil)
    or (FDataLink.Field = nil) then Exit;
  if Text = FLoaded.Text then Exit;
  TyDBUserChanged(FDataLink, FInUserEdit);
end;

procedure TTyCustomDBComboBox.CommitEdit;
begin
  if (FDataLink <> nil) and FDataLink.Editing and not (csDestroying in ComponentState) then
    FDataLink.UpdateRecord;
end;

function TTyCustomDBComboBox.UndoEdit: Boolean;
begin
  Result := (FDataLink <> nil) and FDataLink.Editing;
  if not Result then Exit;
  if FDataLink.EditingSource then
    FDataLink.DataSet.Cancel   // this control put the record in dsEdit: the whole edit goes
  else
    FDataLink.Reset;
  SelectAll;
end;

procedure TTyCustomDBComboBox.KeyDown(var Key: Word; Shift: TShiftState);
var
  wasReturn: Boolean;
begin
  wasReturn := (Key = VK_RETURN) and (Shift = []);
  inherited KeyDown(Key, Shift);   // an open list takes Escape first, to close
  if (Key = VK_ESCAPE) and UndoEdit then
    Key := 0
  else if wasReturn then
    CommitEdit;
end;

function TTyCustomDBComboBox.ChildKey(var Message: TLMKey): Boolean;
begin
  case Message.CharCode of
    VK_ESCAPE:
      if UndoEdit then
      begin
        Message.CharCode := 0;
        Exit(True);
      end;
    VK_RETURN:
      CommitEdit;
  end;
  Result := inherited ChildKey(Message);
end;

procedure TTyCustomDBComboBox.DoEditorCommit;
begin
  inherited DoEditorCommit;
  CommitEdit;
end;

procedure TTyCustomDBComboBox.DoExit;
begin
  inherited DoExit;
  CommitEdit;
end;

procedure TTyCustomDBComboBox.EditingDone;
begin
  CommitEdit;
  inherited EditingDone;
end;

procedure TTyCustomDBComboBox.CMGetDataLink(var Message: TLMessage);
begin
  Message.Result := PtrUInt(FDataLink);
end;

procedure TTyCustomDBComboBox.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
    DataSource := nil;
end;

function TTyCustomDBComboBox.ExecuteAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited ExecuteAction(AAction)
    or ((FDataLink <> nil) and FDataLink.ExecuteAction(AAction));
end;

function TTyCustomDBComboBox.UpdateAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited UpdateAction(AAction)
    or ((FDataLink <> nil) and FDataLink.UpdateAction(AAction));
end;

{ =================================================================== TTyCustomDBListBox == }

constructor TTyCustomDBListBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csReplicatable];
  FDataLink := TFieldDataLink.Create;
  FDataLink.Control := Self;
  FDataLink.OnDataChange := @DataChange;
  FDataLink.OnUpdateData := @UpdateData;
end;

destructor TTyCustomDBListBox.Destroy;
begin
  FDataLink.OnDataChange := nil;
  FDataLink.OnUpdateData := nil;
  FreeAndNil(FDataLink);
  inherited Destroy;
end;

function TTyCustomDBListBox.GetStyleTypeKey: string;
begin
  Result := 'TyDBListBox';
end;

function TTyCustomDBListBox.AllowsVirtualStyle: Boolean;
begin
  Result := False;
end;

function TTyCustomDBListBox.GetDataField: string;
begin
  Result := FDataLink.FieldName;
end;

function TTyCustomDBListBox.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

function TTyCustomDBListBox.GetField: TField;
begin
  Result := FDataLink.Field;
end;

function TTyCustomDBListBox.GetReadOnly: Boolean;
begin
  Result := FDataLink.ReadOnly;
end;

procedure TTyCustomDBListBox.SetDataField(const AValue: string);
begin
  FDataLink.FieldName := AValue;
end;

procedure TTyCustomDBListBox.SetDataSource(AValue: TDataSource);
begin
  ChangeDataSource(Self, FDataLink, AValue);
end;

procedure TTyCustomDBListBox.SetReadOnly(AValue: Boolean);
begin
  FDataLink.ReadOnly := AValue;
end;

procedure TTyCustomDBListBox.ShowIndex(AIndex: Integer);
var
  was: Boolean;
begin
  was := FLoading;
  FLoading := True;
  LockSelectionChange;   // OnSelectionChange reports it as the program's, not the user's
  try
    ItemIndex := AIndex;
    FLoaded := TyDBLoadedIndex(ItemIndex);
  finally
    UnlockSelectionChange;
    FLoading := was;
  end;
end;

procedure TTyCustomDBListBox.DataChange(Sender: TObject);
begin
  if FInUserEdit then Exit;
  if FDataLink.Field = nil then ShowIndex(-1) else ShowIndex(Items.IndexOf(FDataLink.Field.Text));
end;

procedure TTyCustomDBListBox.UpdateData(Sender: TObject);
begin
  if ItemIndex >= 0 then
    FDataLink.Field.Text := Items[ItemIndex];
  FLoaded := TyDBLoadedIndex(ItemIndex);
end;

procedure TTyCustomDBListBox.DoSelectionChange(AUser: Boolean);
begin
  inherited DoSelectionChange(AUser);
  if not AUser or FLoading or FInUserEdit or (FDataLink = nil) or (FDataLink.Field = nil) then
    Exit;
  if ItemIndex = FLoaded.Index then Exit;
  TyDBUserChanged(FDataLink, FInUserEdit);
end;

procedure TTyCustomDBListBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited KeyDown(Key, Shift);
  if (Key = VK_ESCAPE) and FDataLink.Editing then
  begin
    FDataLink.Reset;
    Key := 0;
  end
  else if (Key = VK_RETURN) and (Shift = []) and FDataLink.Editing then
    FDataLink.UpdateRecord;
end;

procedure TTyCustomDBListBox.DoExit;
begin
  inherited DoExit;
  if (FDataLink <> nil) and FDataLink.Editing and not (csDestroying in ComponentState) then
    FDataLink.UpdateRecord;
end;

procedure TTyCustomDBListBox.EditingDone;
begin
  if (FDataLink <> nil) and FDataLink.Editing then
    FDataLink.UpdateRecord;
  inherited EditingDone;
end;

procedure TTyCustomDBListBox.CMGetDataLink(var Message: TLMessage);
begin
  Message.Result := PtrUInt(FDataLink);
end;

procedure TTyCustomDBListBox.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (FDataLink <> nil) and (AComponent = DataSource) then
    DataSource := nil;
end;

function TTyCustomDBListBox.ExecuteAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited ExecuteAction(AAction)
    or ((FDataLink <> nil) and FDataLink.ExecuteAction(AAction));
end;

function TTyCustomDBListBox.UpdateAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited UpdateAction(AAction)
    or ((FDataLink <> nil) and FDataLink.UpdateAction(AAction));
end;

{ ============================================================ TTyCustomDBLookupComboBox == }

constructor TTyCustomDBLookupComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLookup := TDBLookup.Create(Self);
  FRows := TLookupRows.Create(@RowsResolve);
  FRows.OnChange := @RowsChanged;
end;

destructor TTyCustomDBLookupComboBox.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  inherited Destroy;   // frees TDBLookup, which holds the rows: they go after it
  FreeAndNil(FRows);
end;

procedure TTyCustomDBLookupComboBox.RowsResolve(AFields: TList);
begin
  ResolveListFields(FDataLink, FLookup, AFields);
  TLookupRows(FRows).FMainColumn := MainColumnOf(FDataLink, FLookup);
end;

procedure TTyCustomDBLookupComboBox.RowsChanged(Sender: TObject);
begin
  { TDBLookup filled (or emptied) the rows: Items shows them, in the same order -- the keys
    TDBLookup keeps are counted in it. }
  Items.Assign(FRows);
end;

function TTyCustomDBLookupComboBox.GetListColumnCount: Integer;
begin
  Result := TLookupRows(FRows).ColumnCount;
end;

function TTyCustomDBLookupComboBox.GetListColumn(AColumn: Integer): TTyLookupColumn;
begin
  Result := TLookupRows(FRows).FCols[AColumn];
end;

function TTyCustomDBLookupComboBox.GetListColumnText(AIndex, AColumn: Integer): string;
begin
  Result := TLookupRows(FRows).Text(AIndex, AColumn);
end;

function TTyCustomDBLookupComboBox.CreatePopupList: TTyCustomListBox;
begin
  Result := TTyDBLookupPopupList.Create(Self);
end;

procedure TTyCustomDBLookupComboBox.SetShowColumnHeaders(AValue: Boolean);
begin
  if FShowColumnHeaders = AValue then Exit;
  FShowColumnHeaders := AValue;
  if PopupList <> nil then PopupList.Invalidate;
end;

function TTyCustomDBLookupComboBox.PopupHeightFor(ACount, APPI: Integer): Integer;
var
  HeaderHeight: Integer;
begin
  Result := inherited PopupHeightFor(ACount, APPI);
  if not FShowColumnHeaders or (ListColumnCount = 0) then Exit;
  if PopupList <> nil then
    HeaderHeight := PopupList.ItemHeight
  else if ItemHeight > 0 then
    HeaderHeight := ItemHeight
  else
    HeaderHeight := ActiveController.Metric('--item-height', 24);
  Inc(Result, MulDiv(HeaderHeight, APPI, TyDesignPPI));
end;

procedure TTyCustomDBLookupComboBox.AlignDropDown;
var
  f: TCustomForm;
  anchor: TRect;
  tl: TPoint;
  x: Integer;
begin
  if not DroppedDown or (PopupList = nil) or not (PopupList.Parent is TCustomForm) then Exit;
  f := TCustomForm(PopupList.Parent);
  if f.Width <= Width then Exit;   // no wider than the field: nothing to line up
  tl := ClientToScreen(Point(0, 0));
  anchor := Rect(tl.X, tl.Y, tl.X + Width, tl.Y + Height);
  x := TyLookupDropDownLeft(anchor, f.Width, FDropDownAlign, IsRightToLeft,
    TyPopupWorkArea(anchor));
  if f.Left <> x then f.Left := x;
end;

procedure TTyCustomDBLookupComboBox.DeferredAlignDropDown(Data: PtrInt);
begin
  AlignDropDown;
end;

procedure TTyCustomDBLookupComboBox.DoDropDown;
begin
  { The drop-down was placed with its leading edge on the field's (the combo box's rule);
    DropDownAlign moves it now, and again once the popup has re-asserted its place a turn of
    the loop later (some widgetsets move a frameless window as it is mapped). }
  AlignDropDown;
  if FDropDownAlign <> daLeft then
    Application.QueueAsyncCall(@DeferredAlignDropDown, 0);
  inherited DoDropDown;
end;

function TTyCustomDBLookupComboBox.GetStyleTypeKey: string;
begin
  Result := 'TyDBLookupComboBox';
end;

function TTyCustomDBLookupComboBox.GetKeyField: string;
begin
  Result := FLookup.KeyField;
end;

function TTyCustomDBLookupComboBox.GetListField: string;
begin
  Result := FLookup.ListField;
end;

function TTyCustomDBLookupComboBox.GetListFieldIndex: Integer;
begin
  Result := FLookup.ListFieldIndex;
end;

function TTyCustomDBLookupComboBox.GetListSource: TDataSource;
begin
  Result := FLookup.ListSource;
end;

function TTyCustomDBLookupComboBox.GetLookupCache: Boolean;
begin
  Result := FLookup.LookupCache;
end;

function TTyCustomDBLookupComboBox.GetNullValueKey: TShortCut;
begin
  Result := FLookup.NullValueKey;
end;

function TTyCustomDBLookupComboBox.GetEmptyValue: string;
begin
  Result := FLookup.EmptyValue;
end;

function TTyCustomDBLookupComboBox.GetDisplayEmpty: string;
begin
  Result := FLookup.DisplayEmpty;
end;

function TTyCustomDBLookupComboBox.GetScrollListDataset: Boolean;
begin
  Result := FLookup.ScrollListDataset;
end;

function TTyCustomDBLookupComboBox.GetKeyValue: Variant;
begin
  Result := FLookup.GetKeyValue(ItemIndex);
end;

procedure TTyCustomDBLookupComboBox.SetKeyField(const AValue: string);
begin
  FLookup.KeyField := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupComboBox.SetListField(const AValue: string);
begin
  FLookup.ListField := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupComboBox.SetListFieldIndex(AValue: Integer);
begin
  FLookup.ListFieldIndex := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupComboBox.SetListSource(AValue: TDataSource);
begin
  FLookup.ListSource := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupComboBox.SetLookupCache(AValue: Boolean);
begin
  FLookup.LookupCache := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupComboBox.SetNullValueKey(AValue: TShortCut);
begin
  FLookup.NullValueKey := AValue;
end;

procedure TTyCustomDBLookupComboBox.SetEmptyValue(const AValue: string);
begin
  FLookup.EmptyValue := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupComboBox.SetDisplayEmpty(const AValue: string);
begin
  FLookup.DisplayEmpty := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupComboBox.SetScrollListDataset(AValue: Boolean);
begin
  FLookup.ScrollListDataset := AValue;
end;

procedure TTyCustomDBLookupComboBox.SetKeyValue(const AValue: Variant);
var
  was: Boolean;
begin
  was := FLoading;
  FLoading := True;   // a selection, not an edit of the field
  try
    ItemIndex := FLookup.GetKeyIndex(AValue);
  finally
    FLoading := was;
  end;
end;

procedure TTyCustomDBLookupComboBox.UpdateLookup;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  { The rows sort as Items does, so Items shows them in TDBLookup's order. A sort in place
    would move the rows away from their column texts: they are emptied first. }
  if FRows.Sorted <> Items.Sorted then
  begin
    FRows.Clear;
    FRows.Sorted := Items.Sorted;
  end;
  TLookupRows(FRows).FExpectEmpty := FLookup.EmptyValue <> '';
  FLookup.Initialize(FDataLink, FRows);
  FLookupField := FDataLink.Field;
  DataChange(Self);
end;

procedure TTyCustomDBLookupComboBox.DataChange(Sender: TObject);
var
  was: Boolean;
  i: Integer;
begin
  if FInUserEdit then Exit;
  { A new field (or none), or Items sorted since the rows were built (Sorted set): build the
    list again, which loads it too. }
  if (FDataLink.Field <> FLookupField) or (FRows.Sorted <> Items.Sorted) then
  begin
    UpdateLookup;
    Exit;
  end;
  was := FLoading;
  FLoading := True;
  try
    i := FLookup.GetKeyIndex;
    { Through Text, as ShowText does, so an editable field shows the row too; then the row
      itself, by position -- two rows may show the same text. }
    ItemIndex := -1;
    if i >= 0 then Text := Items[i] else Text := '';
    ItemIndex := i;
    FLoaded := TyDBLoadedText(Text);
    FLoadedIndex := ItemIndex;
  finally
    FLoading := was;
  end;
end;

procedure TTyCustomDBLookupComboBox.UpdateData(Sender: TObject);
var
  was: Boolean;
begin
  if TyComboStyleHasEditBox(Style) then
  begin
    was := FLoading;
    FLoading := True;
    try
      ItemIndex := Items.IndexOf(Text);   // the typed text names a row, or none
    finally
      FLoading := was;
    end;
  end;
  { A text that names no row writes nothing (LCL cancels the record there, from inside the
    write); the field is shown again. }
  if ItemIndex >= 0 then
    FLookup.UpdateData(ItemIndex)
  else
    DataChange(Self);
  FLoaded := TyDBLoadedText(Text);
  FLoadedIndex := ItemIndex;
end;

procedure TTyCustomDBLookupComboBox.Change;
begin
  { Typing in an editable field resizes an open drop-down in place, on its leading edge. }
  if DroppedDown and (FDropDownAlign <> daLeft) then
    Application.QueueAsyncCall(@DeferredAlignDropDown, 0);
  inherited Change;   // a pick that shows another text is an edit there
  if FLoading or FInUserEdit or TyComboStyleHasEditBox(Style) or (FDataLink = nil) then Exit;
  if (FDataLink.Field <> nil) and (Text = FLoaded.Text) and (ItemIndex <> FLoadedIndex) then
    TyDBUserChanged(FDataLink, FInUserEdit);   // another row with the same text
  if FDataLink.Editing then FDataLink.UpdateRecord;
end;

procedure TTyCustomDBLookupComboBox.DoSelect;
begin
  ScrollUnboundList(FDataLink, FLookup, ItemIndex);
  inherited DoSelect;
end;

procedure TTyCustomDBLookupComboBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if NullKeyPressed(FDataLink, NullValueKey, Key, Shift, FInUserEdit) then
  begin
    if FDataLink.Field = nil then SetKeyValue(Null);   // a plain list: drop the selection
    Key := 0;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TTyCustomDBLookupComboBox.Loaded;
begin
  inherited Loaded;
  UpdateLookup;
end;

{ ============================================================= TTyCustomDBLookupListBox == }

procedure TTyCustomDBLookupListBox.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  TyDefineRetiredProperties(Filer, ['MultiSelect', 'ExtendedSelect']);
end;

constructor TTyCustomDBLookupListBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLookup := TDBLookup.Create(Self);
  FRows := TLookupRows.Create(@RowsResolve);
  FRows.OnChange := @RowsChanged;
end;

destructor TTyCustomDBLookupListBox.Destroy;
begin
  inherited Destroy;   // frees TDBLookup, which holds the rows: they go after it
  FreeAndNil(FRows);
end;

procedure TTyCustomDBLookupListBox.RowsResolve(AFields: TList);
begin
  ResolveListFields(FDataLink, FLookup, AFields);
  TLookupRows(FRows).FMainColumn := MainColumnOf(FDataLink, FLookup);
end;

procedure TTyCustomDBLookupListBox.RowsChanged(Sender: TObject);
begin
  Items.Assign(FRows);
end;

function TTyCustomDBLookupListBox.GetListColumnCount: Integer;
begin
  Result := TLookupRows(FRows).ColumnCount;
end;

function TTyCustomDBLookupListBox.GetListColumn(AColumn: Integer): TTyLookupColumn;
begin
  Result := TLookupRows(FRows).FCols[AColumn];
end;

function TTyCustomDBLookupListBox.GetListColumnText(AIndex, AColumn: Integer): string;
begin
  Result := TLookupRows(FRows).Text(AIndex, AColumn);
end;

procedure TTyCustomDBLookupListBox.SetShowColumnHeaders(AValue: Boolean);
begin
  if FShowColumnHeaders = AValue then Exit;
  FShowColumnHeaders := AValue;
  AdjustSize;
  UpdateScrollBar;
  Invalidate;
end;

function TTyCustomDBLookupListBox.HeaderHeightAt(APPI: Integer): Integer;
begin
  Result := 0;
  if FShowColumnHeaders and (ListColumnCount > 0) then
    Result := MulDiv(ItemHeight, APPI, TyDesignPPI);
end;

procedure TTyCustomDBLookupListBox.PaintHeader(P: TTyPainter; const ARect: TRect);
var
  RowStyle, HeaderStyle: TTyStyleSet;
begin
  RowStyle := PartStyle(GetItemStyleTypeKey, '', []);
  HeaderStyle := PartStyle('TyGridHeader', StyleClass, []);
  PaintLookupHeader(P, ARect, TLookupRows(FRows), HeaderStyle, RowStyle,
    ResolveFontSize(RowStyle), RtlRowLayout, StyleColor('--grid-line-color', HeaderStyle.BorderColor));
end;

procedure TTyCustomDBLookupListBox.PaintItemDefault(P: TTyPainter; const ARect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
begin
  if ListColumnCount < 2 then
  begin
    inherited PaintItemDefault(P, ARect, AIndex, AStyle);
    Exit;
  end;
  PaintLookupColumns(P, ARect, TLookupRows(FRows), AIndex, AStyle, ResolveFontSize(AStyle),
    RtlRowLayout, StyleColor('--grid-line-color', AStyle.BorderColor));
end;

function TTyCustomDBLookupListBox.GetStyleTypeKey: string;
begin
  Result := 'TyDBLookupListBox';
end;

function TTyCustomDBLookupListBox.GetKeyField: string;
begin
  Result := FLookup.KeyField;
end;

function TTyCustomDBLookupListBox.GetListField: string;
begin
  Result := FLookup.ListField;
end;

function TTyCustomDBLookupListBox.GetListFieldIndex: Integer;
begin
  Result := FLookup.ListFieldIndex;
end;

function TTyCustomDBLookupListBox.GetListSource: TDataSource;
begin
  Result := FLookup.ListSource;
end;

function TTyCustomDBLookupListBox.GetLookupCache: Boolean;
begin
  Result := FLookup.LookupCache;
end;

function TTyCustomDBLookupListBox.GetNullValueKey: TShortCut;
begin
  Result := FLookup.NullValueKey;
end;

function TTyCustomDBLookupListBox.GetEmptyValue: string;
begin
  Result := FLookup.EmptyValue;
end;

function TTyCustomDBLookupListBox.GetDisplayEmpty: string;
begin
  Result := FLookup.DisplayEmpty;
end;

function TTyCustomDBLookupListBox.GetScrollListDataset: Boolean;
begin
  Result := FLookup.ScrollListDataset;
end;

function TTyCustomDBLookupListBox.GetKeyValue: Variant;
begin
  Result := FLookup.GetKeyValue(ItemIndex);
end;

procedure TTyCustomDBLookupListBox.SetKeyField(const AValue: string);
begin
  FLookup.KeyField := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupListBox.SetListField(const AValue: string);
begin
  FLookup.ListField := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupListBox.SetListFieldIndex(AValue: Integer);
begin
  FLookup.ListFieldIndex := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupListBox.SetListSource(AValue: TDataSource);
begin
  FLookup.ListSource := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupListBox.SetLookupCache(AValue: Boolean);
begin
  FLookup.LookupCache := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupListBox.SetNullValueKey(AValue: TShortCut);
begin
  FLookup.NullValueKey := AValue;
end;

procedure TTyCustomDBLookupListBox.SetEmptyValue(const AValue: string);
begin
  FLookup.EmptyValue := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupListBox.SetDisplayEmpty(const AValue: string);
begin
  FLookup.DisplayEmpty := AValue;
  UpdateLookup;
end;

procedure TTyCustomDBLookupListBox.SetScrollListDataset(AValue: Boolean);
begin
  FLookup.ScrollListDataset := AValue;
end;

procedure TTyCustomDBLookupListBox.SetKeyValue(const AValue: Variant);
begin
  ShowIndex(FLookup.GetKeyIndex(AValue));   // a selection, not an edit of the field
end;

procedure TTyCustomDBLookupListBox.UpdateLookup;
begin
  if [csLoading, csDestroying] * ComponentState <> [] then Exit;
  if FRows.Sorted <> ItemsList.Sorted then
  begin
    FRows.Clear;
    FRows.Sorted := ItemsList.Sorted;
  end;
  TLookupRows(FRows).FExpectEmpty := FLookup.EmptyValue <> '';
  FLookup.Initialize(FDataLink, FRows);
  FLookupField := FDataLink.Field;
  DataChange(Self);
end;

procedure TTyCustomDBLookupListBox.DataChange(Sender: TObject);
begin
  if FInUserEdit then Exit;
  if (FDataLink.Field <> FLookupField) or (FRows.Sorted <> ItemsList.Sorted) then
  begin
    UpdateLookup;
    Exit;
  end;
  ShowIndex(FLookup.GetKeyIndex);
end;

procedure TTyCustomDBLookupListBox.UpdateData(Sender: TObject);
begin
  if ItemIndex >= 0 then FLookup.UpdateData(ItemIndex);
  FLoaded := TyDBLoadedIndex(ItemIndex);
end;

procedure TTyCustomDBLookupListBox.DoSelectionChange(AUser: Boolean);
begin
  inherited DoSelectionChange(AUser);
  if not AUser or FLoading or (FDataLink = nil) then Exit;
  if FDataLink.Editing then
    FDataLink.UpdateRecord
  else
    ScrollUnboundList(FDataLink, FLookup, ItemIndex);
end;

procedure TTyCustomDBLookupListBox.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if NullKeyPressed(FDataLink, NullValueKey, Key, Shift, FInUserEdit) then
  begin
    if FDataLink.Field = nil then ShowIndex(-1);   // a plain list: drop the selection
    Key := 0;
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TTyCustomDBLookupListBox.Loaded;
begin
  inherited Loaded;
  UpdateLookup;
end;

initialization
  { Each key falls back to its base control's (plan D8); the lookups to the data-aware ones
    they derive from, so a rule written for TyDBComboBox reaches the lookup combo box too. }
  TyTryRegisterTypeKeyParent('TyDBComboBox', 'TyComboBox');
  TyTryRegisterTypeKeyParent('TyDBLookupComboBox', 'TyDBComboBox');
  TyTryRegisterTypeKeyParent('TyDBListBox', 'TyListBox');
  TyTryRegisterTypeKeyParent('TyDBLookupListBox', 'TyDBListBox');

finalization
  TyUnregisterTypeKeyParent('TyDBComboBox');
  TyUnregisterTypeKeyParent('TyDBLookupComboBox');
  TyUnregisterTypeKeyParent('TyDBListBox');
  TyUnregisterTypeKeyParent('TyDBLookupListBox');

end.
