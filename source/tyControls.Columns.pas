unit tyControls.Columns;
{$mode objfpc}{$H+}
{ A pure, control-agnostic column model: types, a position<->index map, layout and
  hit-testing, auto-size and spring distribution, and TTyHeader owning TTyColumns.

  It depends on no control and is fully headless-testable. TTyTreeView publishes a
  Header/Columns built from it, and TTyListView's report mode does the same — which is
  why the types are named TTyColumn/TTyColumns/TTyHeader rather than TTyTreeColumn/...
  (they were, until the model was shared). The old names remain as deprecated aliases;
  the unit was called tyControls.TreeView.Columns and still exists under that name as a
  thin compatibility shim. }
interface
uses
  Classes, SysUtils, ImgList, Math, Controls, LCLType,
  tyControls.ImageCollection, tyControls.ImageDraw;

const
  NoColumn = -1;   { sentinel: "no column" / not found }

type
  { The horizontal extent of ONE column, in whatever coordinate space the caller's
    origin and PPI put it: device px for a paint, logical px for a hit test.
    Left/Right only -- the vertical extent is the caller's band (a row, the header
    strip, the whole viewport) and never belongs to the column model. }
  TTyColumnSpan = record
    Left, Right: Integer;
  end;

  { EVERYTHING a column needs in order to become an x, in one value.

    OriginX is where LOGICAL x 0 currently sits in the caller's space (a scroll offset
    already folded in, with whatever sign the caller stores it with); PPI is the density
    to scale by (96 = no scaling); RightToLeft plus the band [BandLeft, BandRight) say
    whether the finished tiling is reflected, and inside what.

    It is a RECORD and not four loose parameters for one reason: the origin/PPI pair was
    already restated at nine call sites, and mirroring would have made it a quintuple.
    Nine copies of a five-term description is nine chances to get eight of them right --
    the exact failure TyColumnSpan was extracted to end. Each host now answers it ONCE
    (TTyTreeView.ColumnAxis / TTyListView.ColumnAxis) and hands the same value to its
    paints and its hit tests, so those cannot describe different axes.

    The default-constructed record (all zeros) is a left-to-right axis at logical scale
    anchored at 0 -- which is why the legacy (AOriginX, APPI) overloads below can build
    one and produce byte-identical output to before mirroring existed. }
  TTyColumnAxis = record
    OriginX:     Integer;
    PPI:         Integer;
    RightToLeft: Boolean;
    { Only read when RightToLeft. The band the tiling is reflected in -- for both hosts
      the VIEWPORT, i.e. the strip the columns are actually painted across. }
    BandLeft:    Integer;
    BandRight:   Integer;
  end;

  { Column-level option flags (mirrors VTV's TVTColumnOption subset) }
  TTyColumnOption = (
    coVisible,       { column is shown in the header and body }
    coResizable,     { the user can drag the column's right edge to resize }
    coAllowClick,    { clicking the column header fires OnHeaderClick }
    coDraggable,     { the user can drag the column to a new position }
    coAutoSpring     { column participates in spring distribution on resize }
  );
  TTyColumnOptions = set of TTyColumnOption;

  TTyColumns = class;   { forward }
  TTyCustomHeader = class;   { forward }

  { The width a new column starts at, asked of the owner (#127); <= 0 = TTyColumn's own. }
  TTyColumnWidthQuery = function: Integer of object;
  TTyColumn = class;    { forward }
  { #344: does the owner keep AColumn out of the layout although it is Visible? }
  TTyColumnHiddenQuery = function(AColumn: TTyColumn): Boolean of object;

  { Header option flags (mirrors VTV's TVTHeaderOption subset) }
  TTyHeaderOption = (
    hoVisible,              { paint the header band above the node area }
    hoColumnResize,         { allow dragging column dividers to resize }
    hoShowSortGlyphs,       { show a sort triangle in the sort column }
    hoHeaderClickAutoSort,  { clicking a section triggers SortTree }
    hoDrag,                 { allow dragging columns to reorder }
    hoAutoResize,           { one column (AutoSizeIndex) fills remaining width }
    hoHotTrack              { highlight the hovered header section }
  );
  TTyHeaderOptions = set of TTyHeaderOption;

  { Sort direction (used by TTyHeader.SortDirection + SortTree).
    Declared here so both the header and the tree can reference it. }
  TTySortDirection = (sdAscending, sdDescending);

  { ===================================================================
    TTyColumn — one column (TCollectionItem)
    =================================================================== }
  TTyColumn = class(TCollectionItem)
  private
    FWidth:            Integer;
    FMinWidth:         Integer;
    FMaxWidth:         Integer;
    FAlignment:        TAlignment;
    FCaptionAlignment: TAlignment;
    FText:             TCaption;
    FImageIndex:       Integer;      // last written BY index; a fallback view (see ImageIndex)
    FImageName:        string;       // the durable icon key, resolved against the header's Images
    FImageIndexPending: Boolean;     // an ImageIndex write not yet turned into a name (no list yet)
    FOptions:          TTyColumnOptions;
    FSizePriority:     Integer;
    FTag:              NativeInt;
    { internal: absolute left edge set by UpdatePositions }
    FLeft:             Integer;
    { cached visual position — kept in sync by AdjustPosition }
    FPosition:         Cardinal;
    { #152: what was written while the collection updated, for EndUpdate. }
    FPendingPosition:  Cardinal;
    FHasPendingPosition: Boolean;
    FPendingWidth:     Integer;
    FHasPendingWidth:  Boolean;

    procedure SetWidth(AValue: Integer);
    procedure ApplyWidth(AValue: Integer);
    function  GetPosition: Cardinal;
    procedure SetMinWidth(AValue: Integer);
    procedure SetMaxWidth(AValue: Integer);
    procedure SetPosition(AValue: Cardinal);
    procedure SetOptions(AValue: TTyColumnOptions);
    function  GetVisible: Boolean;
    procedure SetVisible(AValue: Boolean);
    procedure SetAlignment(AValue: TAlignment);
    procedure SetCaptionAlignment(AValue: TAlignment);
    procedure SetText(const AValue: TCaption);
    function  GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    procedure ResolveImageIndex;
    function  ImageIndexIsStored: Boolean;
    function  OwnerImages: TCustomImageList;
    function  GetOwnerColumns: TTyColumns;
    procedure NotifyOwner;
  protected
    function  GetDisplayName: string; override;
    { #170: tells the owner a property of this column changed, so a descendant's setter can
      repaint it -- Changed(False) reaches no one (TTyColumns has no Update of its own). }
    procedure ColumnChanged;
    { #70. A move through Index -- the IDE's collection editor moves columns this way, and so
      does a property grid -- went unheard: TCollectionItem.SetIndex calls Changed, which
      reaches an Update that TTyColumns does not override, so the host's column geometry
      went stale. See the implementation. }
    procedure SetIndex(Value: Integer); override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
    { This column's horizontal span, scaled and placed by the caller's origin/PPI.
      A thin accessor over the unit-level TyColumnSpan (which see) -- it exists only
      so a call site reads `col.Span(cellOrigin, PPI)` rather than restating which
      two fields feed the formula. }
    function Span(AOriginX, APPI: Integer): TTyColumnSpan; overload;
    function Span(const AAxis: TTyColumnAxis): TTyColumnSpan; overload;
    { Read-only public: current absolute left edge (set by UpdatePositions).
      Note: this is NOT scroll-adjusted — paint code subtracts FOffsetX itself.
      PUBLIC and read by hosts, so its meaning is fixed: LOGICAL px, un-scrolled,
      un-scaled. Span() is the supported way to turn it into an x. }
    property Left: Integer read FLeft;
  published
    property Width:            Integer              read FWidth            write SetWidth            default 100;
    property MinWidth:         Integer              read FMinWidth         write SetMinWidth         default 10;
    property MaxWidth:         Integer              read FMaxWidth         write SetMaxWidth         default 10000;
    { #152: written while the collection updates -- a form file is read inside BeginUpdate /
      EndUpdate -- Position and Width wait for EndUpdate. Read column by column, a saved
      Position past the columns read so far was clamped (2, 1, 0 came back 2, 0, 1), and a
      Width outside 10..10000 was clamped before its own MinWidth and MaxWidth were read. }
    property Position:         Cardinal             read GetPosition       write SetPosition;
    property Alignment:        TAlignment           read FAlignment        write SetAlignment        default taLeftJustify;
    property CaptionAlignment: TAlignment           read FCaptionAlignment write SetCaptionAlignment default taLeftJustify;
    property Text:             TCaption               read FText             write SetText;
    { The header icon for this column, BY NAME -- the durable key, resolved against the owning
      TTyHeader.Images. When that list is one of ours the name outlives a reorder, so a column
      keeps its icon rather than inheriting whatever slid into the old slot. '' = none. Against a
      foreign LCL list (no names) it is inert and ImageIndex is the only key. }
    property ImageName:        string                 read FImageName        write SetImageName;
    { The header icon BY POSITION -- a VIEW of ImageName: reading resolves the name to its slot in
      the header's Images; writing turns the position into the name at that slot. Falls back to the
      last index written only when nothing resolves (no list, a foreign list, or an unknown name).
      Streams only when a name cannot capture the choice (see ImageIndexIsStored). }
    property ImageIndex:       Integer              read GetImageIndex     write SetImageIndex       stored ImageIndexIsStored default -1;
    property Options:          TTyColumnOptions read FOptions          write SetOptions;
    property Tag:              NativeInt            read FTag              write FTag                default 0;
    { Per-column visibility as its own boolean, the way LCL publishes it
      (TGridColumn.Visible, grids.pas:626). The STORAGE is still the coVisible element
      of Options -- this is a view onto it, not a second flag, so the two can never
      disagree. `stored False` for that reason: Options already streams the truth, and
      writing both into a .lfm would let a later Options= line silently undo an earlier
      Visible= line (the same reason GridLines is a stored-False alias of GridLineStyle
      over in the grid).

      Worth having anyway: `Columns[i].Visible := False` is what every ported line says,
      and in the collection editor a checkbox is findable where a set element is not. }
    property Visible:          Boolean              read GetVisible        write SetVisible          stored False default True;
    { LCL's names for the width bounds (TGridColumn.MinSize / MaxSize, grids.pas:618-619).
      Aliases of MinWidth / MaxWidth, which stay the storage and the streamed pair.

      NOTE A DEFAULT DIFFERENCE, deliberately kept: LCL's DEFMINSIZE = DEFMAXSIZE = 0,
      both meaning "unbounded", while ours are 10 and 10000. A ported column that never
      mentioned MinSize/MaxSize therefore gains a 10..10000 clamp here. Adopting 0/0
      would remove the floor that keeps a dragged column from collapsing to nothing, so
      the bounds stay; assign 0 explicitly to get LCL's unbounded behaviour. }
    property MinSize:          Integer              read FMinWidth         write SetMinWidth         stored False;
    property MaxSize:          Integer              read FMaxWidth         write SetMaxWidth         stored False;
    { Weight this column pulls when the owner distributes spare width
      (TTyCustomGrid.AutoFillColumns). LCL's TGridColumn.SizePriority
      (grids.pas:622, DEFSIZEPRIORITY = 1 at :80), same meaning and same default:

        0  -- never auto-sized; the column keeps whatever width it has.
        1  -- the default; an equal share with every other participant.
        n  -- pulls n times as hard, so 'give the description column most of the
              slack' is one number rather than an event handler.

      Nothing reads this while AutoFillColumns is off, so it costs a grid that does
      not use it exactly nothing. }
    property SizePriority:     Integer              read FSizePriority     write FSizePriority       default 1;
  end;

  { ===================================================================
    TTyColumns — ordered collection of TTyColumn
    =================================================================== }
  TTyColumns = class(TCollection)
  private
    { Maps visual Position (0-based) -> collection Index.
      Length always = Count.  Maintained by Add/Delete/AdjustPosition. }
    FPositionToIndex: array of Integer;
    { Notify hook: wired by Phase-B header.  May be nil in Phase-A tests. }
    FOnChange: TNotifyEvent;
    { Owning header (Phase B). nil in Phase-A headless tests and during raw
      LFM streaming via the parameterless Create — GetOwner returns it so the
      first-column add hook can reach the header's MainColumn. }
    FOwnerHeader: TTyCustomHeader;
    FNewColumnWidth: TTyColumnWidthQuery;
    FColumnHidden: TTyColumnHiddenQuery;

    procedure RebuildPositionMap;
    { #152: the Width and Position written while the collection updated. }
    procedure ApplyPending;
    procedure DoChange;
    function  GetColumn(AIndex: Integer): TTyColumn;
    procedure SetColumn(AIndex: Integer; AValue: TTyColumn);
  protected
    procedure Notify(Item: TCollectionItem; Action: TCollectionNotification); override;
    function  GetOwner: TPersistent; override;
  public
    constructor Create; overload;
    constructor Create(AOwnerHeader: TTyCustomHeader); overload;
    procedure EndUpdate; override;
    { Lets an owner (the grid) supply its own TTyColumn descendant, so grid-only
      column properties don't have to be pushed down into the shared TTyColumn
      that ListView/TreeView also use. Nil = plain TTyColumn. }
    constructor Create(AOwnerHeader: TTyCustomHeader;
      AItemClass: TCollectionItemClass); overload;
    { #127: what a column added from here on starts as wide as -- the grid answers with its
      DefaultColWidth, as LCL's columns follow the grid's (grids.pas GetDefaultWidth). Not
      asked of columns a form file is reading in: the grid answers 0 then. }
    property NewColumnWidth: TTyColumnWidthQuery read FNewColumnWidth write FNewColumnWidth;
    { #344: the one hook an owner has into which columns are laid out: a Visible column it
      answers True for is left out like a hidden one (its Visible is not touched). The grid
      hides the columns it groups by while HideGroupedColumns is on. }
    property ColumnHidden: TTyColumnHiddenQuery read FColumnHidden write FColumnHidden;
    { #344: AColumn takes part in the layout -- Visible, and not kept out by ColumnHidden. }
    function  Shown(AColumn: TTyColumn): Boolean;

    { Typed collection surface, matching TGridColumns (grids.pas:661 `function Add:
      TGridColumn`, :670 `property Items[Index]: TGridColumn ... default`).

      Until these existed the collection was plain TCollection, so `Items[i]` came back
      as TCollectionItem and `Columns[3].Width := 40` -- the default-array form every
      line of ported column code uses -- did not compile at all. Even our OWN code paid
      the tax: `TTyColumn(FHeader.Columns.Items[i])` appears dozens of times in the grid.

      The item class is still whatever the owner asked for (see the three-argument
      Create), so a grid's Items[] really holds TTyGridColumn; TTyColumn is the widest
      type every consumer shares, and a further cast still narrows it. }
    function  Add: TTyColumn;
    property  Items[AIndex: Integer]: TTyColumn read GetColumn write SetColumn; default;
    { Look up the column at visual position APos (0-based). }
    function  ColumnByPosition(APos: Integer): TTyColumn;
    { Find a column by its caption; nil when no column carries it. LCL's
      TGridColumns.ColumnByTitle (grids.pas:663) -- our caption field is named Text
      rather than Title, hence the parameter name, but the lookup is the same one.
      Case-insensitive: a caption is display text, and a report generator matching
      column names should not care that a designer typed 'Total' where the spec said
      'TOTAL'. First match wins when captions repeat. }
    function  ColumnByTitle(const ATitle: string): TTyColumn;

    { Recompute FLeft for every visible column (left-to-right, position order). }
    procedure UpdatePositions;

    { Sum of all visible column widths (logical px). }
    function  TotalWidth: Integer;

    { Move ACol to the new visual position ANewPos, shifting others.
      Called by TTyColumn.SetPosition and by drag-reorder. }
    procedure AdjustPosition(ACol: TTyColumn; ANewPos: Integer);

    { Return the collection Index of the column whose on-screen span contains AX.
      AX / AOriginX / APPI are the SAME three the paints hand to Span() -- device
      px and the paint PPI -- so a hit test is literally the paint's own span
      arithmetic re-run, not a second derivation of it. Returns NoColumn when AX
      is beyond all visible columns. }
    function  ColumnFromPosition(AX, AOriginX, APPI: Integer): Integer; overload;
    { The mirroring-aware form: AX is a device x in the SAME space AAxis places the
      columns in, so a mirrored strip answers on the side it now paints. }
    function  ColumnFromPosition(AX: Integer; const AAxis: TTyColumnAxis): Integer; overload;

    { Return the collection Index of a resizable column whose right screen-edge
      is within [right-ATolLeft, right+ATolRight] of AX, or NoColumn.
      Reverse-iterates so rightmost edge wins at overlapping boundaries.
      AX/AOriginX/APPI as in ColumnFromPosition; the two tolerances are LOGICAL
      px and are scaled by APPI here (see the body). }
    function  DetermineSplitterIndex(AX, AOriginX, APPI: Integer;
                                     ATolLeft: Integer = 3;
                                     ATolRight: Integer = 5): Integer; overload;
    { The mirroring-aware form. The grabbable edge is the column's TRAILING one -- its
      right when the columns run rightward, its LEFT when they are mirrored -- because
      that is the divider the user can see between this column and its successor.
      Read off the span, never recomputed, exactly as TyHeaderResizeEdgeAtX does. }
    function  DetermineSplitterIndex(AX: Integer; const AAxis: TTyColumnAxis;
                                     ATolLeft: Integer = 3;
                                     ATolRight: Integer = 5): Integer; overload;

    { Set column AAutoSizeIndex.Width so that TotalWidth = AClientWidth,
      clamped to that column's [MinWidth, MaxWidth] -- and to the owner's own limits,
      AMinWidth / AMaxWidth (0 = none), the grid's MinColWidth / MaxColWidth (#127). }
    procedure ApplyAutoSize(AClientWidth, AAutoSizeIndex: Integer;
      AMinWidth: Integer = 0; AMaxWidth: Integer = 0);

    { Distribute ADeltaWidth across all visible coAutoSpring columns
      proportionally (integral bonus-pixel remainder so widths stay whole
      and the sum of deltas is exact). }
    procedure DistributeSpring(ADeltaWidth: Integer);
    { #155: the owner's width went from ALast to AWidth (logical px): the coAutoSpring
      columns share the difference, and ALast takes AWidth. ALast <= 0 is "not laid out
      yet" -- it only takes the width. The list view, the tree view and the grid call it
      on Resize; DistributeSpring had no caller, so coAutoSpring did nothing. }
    procedure SpringTo(AWidth: Integer; var ALast: Integer);

    { Set ABSOLUTE widths so every visible column together fills AClientWidth, sharing
      the spare space by SizePriority. This is what LCL's AutoFillColumns does
      (grids.pas:1224 + CalcAutoSizeColumn at :987), and it is the multi-column
      counterpart of ApplyAutoSize, which can only fatten ONE designated column.

      Rules, in the order they matter:
        - SizePriority = 0 columns keep their current width and come out of the budget
          first: "never auto-size me" has to hold even when that leaves the others
          nothing;
        - the rest share the remaining budget in proportion to SizePriority, each
          clamped to its own [MinWidth, MaxWidth];
        - a column that hits a clamp retires and its leftover is redistributed over the
          ones still free, repeatedly. Without that pass a single narrow-MaxWidth column
          silently swallows slack it cannot use and the row comes up short;
        - integral throughout, and the last free column absorbs the rounding remainder
          so the sum is EXACT -- one pixel of gap at the right edge is precisely what a
          user notices about a "fill the width" feature.
      AMinWidth / AMaxWidth (0 = none) bound every column on top of its own limits --
      the grid's MinColWidth / MaxColWidth (#127). }
    procedure DistributeFill(AClientWidth: Integer; AMinWidth: Integer = 0;
      AMaxWidth: Integer = 0);

    { Notify hook wired by the header in Phase B. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  { The collection class a header builds (TTyHeader.Create(AColumnClass, AColumnsClass)): a
    descendant that adds typed accessors or reacts to items coming and going. It is created
    through TTyColumns.Create(AOwnerHeader, AItemClass), so it declares no constructor of
    its own. }
  TTyColumnsClass = class of TTyColumns;

  { ===================================================================
    TTyHeader — header band descriptor (Phase B)
    Owned by TTyTreeView; painted by the tree (not a windowed control).
    =================================================================== }
  TTyCustomHeader = class(TPersistent)
  private
    FHeight:        Integer;
    FHeightExplicit: Boolean;   { True once a host/.lfm sets Height; False = follow --header-height (density) }
    FColumns:       TTyColumns;
    FMainColumn:    Integer;
    FSortColumn:    Integer;
    FSortDirection: TTySortDirection;
    FAutoSizeIndex: Integer;
    FImages:        TCustomImageList;
    { Told when FImages is freed. The header is a TPersistent, so it cannot ask for the
      notice itself; without it a freed list stays referenced and the next paint uses it. }
    FImagesWatch:   TComponent;
    FOptions:       TTyHeaderOptions;
    FOnChange:      TNotifyEvent;
    FSortStored:    Boolean;
    FHost:          TComponent;

    procedure SetHeight(AValue: Integer);
    procedure SetColumns(AValue: TTyColumns);
    procedure SetMainColumn(AValue: Integer);
    procedure SetSortColumn(AValue: Integer);
    procedure SetSortDirection(AValue: TTySortDirection);
    procedure SetAutoSizeIndex(AValue: Integer);
    procedure SetImages(AValue: TCustomImageList);
    { Points FImages at AValue and moves the free notice with it. }
    procedure WatchImages(AValue: TCustomImageList);
    procedure SetOptions(AValue: TTyHeaderOptions);
    { Forwarded from FColumns.OnChange }
    procedure ColumnsChanged(Sender: TObject);
    function IsSortStored: Boolean;
  protected
    { #130: reads past the values a 3.x form holds for properties no longer published. }
    procedure DefineProperties(Filer: TFiler); override;
    { #290: the control that owns this header (nil until it sets Host). LCLTranslator walks
      GetOwner from a column up to a component to find the form a caption belongs to. }
    function GetOwner: TPersistent; override;
  public
    constructor Create; overload;
    { See TTyColumns.Create(AOwnerHeader, AItemClass). }
    constructor Create(AColumnClass: TCollectionItemClass); overload;
    { The same, with a TTyColumns descendant for the collection itself (nil: TTyColumns). }
    constructor Create(AColumnClass: TCollectionItemClass;
      AColumnsClass: TTyColumnsClass); overload;
    destructor  Destroy; override;
    procedure Assign(ASource: TPersistent); override;

    { Fire FOnChange — called by all mutating setters and by ColumnsChanged. }
    procedure Changed;

    { Hook wired by the tree so it is notified of every header/column change. }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    { True once a host/.lfm set Height explicitly. A consumer that wants the header
      band to follow the density axis reads this: while False, size the band from
      the '--header-height' token (classic 22 / modern 36); while True, honour the pin. }
    property HeightIsExplicit: Boolean read FHeightExplicit;
    { #152: for the publishing subclasses -- an explicit Height is saved, 22 included }
    function IsHeightStored: Boolean;
    { False when the owner streams the sort under its own names and keeps these two in step
      with them -- TTyListView's SortColumn / SortDirection (#125) -- so a form file carries
      the sort once, under the names it always had. }
    property SortStored: Boolean read FSortStored write FSortStored;
    { The control this header belongs to, set by that control right after it creates the header.
      Not published: it is not streamed. }
    property Host: TComponent read FHost write FHost;
    { The header's properties. TTyHeader publishes every one of them; TTyGridHeader all but
      MainColumn (#130). }
    { #152: saved whenever it was set, 22 included (the default, so it was never written). }
    property Height:        Integer              read FHeight        write SetHeight        stored IsHeightStored nodefault;
    { The setter is what makes this collection STREAM, and it is not optional.

      FPC gates both halves of streaming on SetProc being present, for every property
      kind including a TCollection:
        - TWriter.WriteProperty (writer.inc) returns immediately for a property with no
          setter unless it is a TComponent subcomponent -- so the DESIGNER silently never
          wrote Header.Columns into the .lfm, and a user's columns vanished on save;
        - TReader.ReadPropValue (reader.inc) raises EReadError('Property is read-only')
          before it looks at the kind -- so a hand-written `Header.Columns = <...>` in a
          .lfm blew up at CreateForm.
      The reader never actually CALLS this setter for a collection (it takes vaCollection
      to ReadCollection(GetObjectProp(...)) and fills the existing instance), but its mere
      presence is the gate. It still has to be correct for a direct assignment, which is
      what TTyStatusBar.Panels and TTyListView.Items already do. }
    property Columns:       TTyColumns       read FColumns       write SetColumns;
    property MainColumn:    Integer              read FMainColumn    write SetMainColumn    default 0;
    property SortColumn:    Integer              read FSortColumn    write SetSortColumn    stored IsSortStored default -1;
    property SortDirection: TTySortDirection     read FSortDirection write SetSortDirection stored IsSortStored default sdAscending;
    property AutoSizeIndex: Integer              read FAutoSizeIndex write SetAutoSizeIndex default -1;
    { Icon source for the column headers, indexed by TTyColumn.ImageIndex (or keyed by
      TTyColumn.ImageName). LCL's equivalent is TCustomHeaderControl.Images (comctrls.pp:4037).

      Any TCustomImageList: one of ours (a TTyVirtualImageList, now a real image-list descendant
      that renders on demand and carries Names, so column icons can be name-keyed) or a plain LCL
      list (drawn from its baked resolutions, no names, so its columns are index-keyed). The
      setter re-resolves every column's pending ImageIndex the moment a list is assigned. }
    property Images:        TCustomImageList     read FImages        write SetImages;
    property Options:       TTyHeaderOptions read FOptions       write SetOptions;
  end;

  { The header ListView and TreeView publish. }
  TTyHeader = class(TTyCustomHeader)
  published
    property Height;
    property Columns;
    property MainColumn;
    property SortColumn;
    property SortDirection;
    property AutoSizeIndex;
    property Images;
    property Options;
  end;

  { Names this model carried while it was tree-only. Kept so v2.2 code keeps compiling;
    they are aliases, not distinct types, so `Columns.Add as TTyTreeColumn` still works. }
  TTyTreeColumnOption  = TTyColumnOption  deprecated 'use TTyColumnOption';
  TTyTreeColumnOptions = TTyColumnOptions deprecated 'use TTyColumnOptions';
  TTyTreeColumn        = TTyColumn        deprecated 'use TTyColumn';
  TTyTreeColumns       = TTyColumns       deprecated 'use TTyColumns';
  TTyTreeHeaderOption  = TTyHeaderOption  deprecated 'use TTyHeaderOption';
  TTyTreeHeaderOptions = TTyHeaderOptions deprecated 'use TTyHeaderOptions';
  TTyTreeHeader        = TTyHeader        deprecated 'use TTyHeader';

{ ---------------------------------------------------------------------------
  The ONE place a column's Left/Width becomes an x.
  --------------------------------------------------------------------------- }

{ Turn a column's LOGICAL left/width into a span, given the x that logical 0 sits at
  (AOriginX) and the pixel density to scale by (APPI; 96 = no scaling).

  This exists because the same three-term formula
      left := origin + Scale(col.Left);  right := left + Scale(col.Width)
  used to be written out at NINE call sites -- the two hit tests below plus seven
  paints across ListView and TreeView -- each combining ScaleI/MulDiv/P.Scale, a
  scroll offset and a cell origin in its own way. Nine copies of one formula is nine
  chances to get eight of them right, and this control family has already shipped the
  failure that produces: a column that paints in one place and answers clicks in
  another. Passing the origin in (rather than a scroll offset) is deliberate -- it is
  what lets ONE function serve callers whose FOffsetX has opposite signs; see the
  comment on ColumnFromPosition.

  Callers supply the origin already in their own space -- and since the hit tests
  moved into device px there is only ONE space left, so a hit test and the paint it
  answers for pass an IDENTICAL pair:
    * TTyTreeView paint + hit tests -> ContentRect.Left + FOffsetX (FOffsetX <= 0), APPI = PPI
    * TTyListView paint + hit tests -> -FOffsetX                   (FOffsetX >= 0), APPI = Dpi
  Nothing else may compute a column x. }
function TyColumnSpan(ALogicalLeft, ALogicalWidth, AOriginX, APPI: Integer): TTyColumnSpan; overload;

{ The same thing, taking the whole axis -- which is the form every in-library caller now
  uses, because it is the form that can carry a reading direction (see TTyColumnAxis).

  Mirroring is a REFLECTION of the finished span, not a second tiling run backwards from
  the band's right edge. That is deliberate and it is what keeps the two directions in
  step: the scaling, the rounding and the origin are all decided once, above, and
  reflecting cannot round any of them differently. A reverse accumulation would be a
  second copy of the MulDiv, and the first time it changed only one copy would be edited.
  It is also why a mirrored strip cannot grow a hairline seam between two columns: a
  seamless tiling stays seamless under reflection whatever the widths are.
  LCL's BidiFlipRect (controls.pp:2966) does the arithmetic so nobody here writes the
  off-by-one -- the same call TyHeaderSectionRects makes for the same reason. }
function TyColumnSpan(ALogicalLeft, ALogicalWidth: Integer;
  const AAxis: TTyColumnAxis): TTyColumnSpan; overload;

{ Build an axis. The two-argument form is a LEFT-TO-RIGHT axis and is what the legacy
  (AOriginX, APPI) overloads construct, which is how they stay byte-identical. }
function TyColumnAxis(AOriginX, APPI: Integer): TTyColumnAxis; overload;
function TyColumnAxis(AOriginX, APPI: Integer; ARightToLeft: Boolean;
  ABandLeft, ABandRight: Integer): TTyColumnAxis; overload;

{ #372. The widest logical (96 PPI) width that, scaled to APPI the way a column is scaled
  (MulDiv(w, APPI, 96)), still fits in ADevicePx. MulDiv(ADevicePx, 96, APPI) alone can round
  UP -- at 144 PPI, 802 px gives 535, which scales back to 803 -- and columns filled to that
  width end a pixel past the space they were filling: a horizontal scroll bar for nothing,
  and with it a layout that never settles. Use this wherever columns are sized to fill. }
function TyFitLogicalWidth(ADevicePx, APPI: Integer): Integer;

implementation

uses
  tyControls.Types;

type
  { The component TTyCustomHeader.FImagesWatch holds. }
  TTyHeaderImagesWatch = class(TComponent)
  private
    FHeader: TTyCustomHeader;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  end;

procedure TTyHeaderImagesWatch.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FHeader.FImages) then
  begin
    FHeader.FImages := nil;
    FHeader.Changed;
  end;
end;

function TyColumnAxis(AOriginX, APPI: Integer): TTyColumnAxis;
begin
  Result.OriginX     := AOriginX;
  Result.PPI         := APPI;
  Result.RightToLeft := False;
  Result.BandLeft    := 0;
  Result.BandRight   := 0;
end;

function TyColumnAxis(AOriginX, APPI: Integer; ARightToLeft: Boolean;
  ABandLeft, ABandRight: Integer): TTyColumnAxis;
begin
  Result.OriginX     := AOriginX;
  Result.PPI         := APPI;
  Result.RightToLeft := ARightToLeft;
  Result.BandLeft    := ABandLeft;
  Result.BandRight   := ABandRight;
end;

function TyColumnSpan(ALogicalLeft, ALogicalWidth: Integer;
  const AAxis: TTyColumnAxis): TTyColumnSpan;
var
  r: TRect;
begin
  { MulDiv, not a hand-rolled (a*p) div 96: it is what every existing call site used
    (ScaleI, TTyPainter.Scale and the inline MulDivs are all MulDiv(n, PPI, 96)), and
    its round-half-away-from-zero differs from div's truncation on exactly the odd
    half-pixels where a column edge is most likely to land. APPI = 96 is the identity,
    which is how the logical-space hit tests get today's arithmetic unchanged. }
  Result.Left  := AAxis.OriginX + MulDiv(ALogicalLeft, AAxis.PPI, 96);
  Result.Right := Result.Left + MulDiv(ALogicalWidth, AAxis.PPI, 96);
  if not AAxis.RightToLeft then Exit;
  r := BidiFlipRect(Rect(Result.Left, 0, Result.Right, 0),
                    Rect(AAxis.BandLeft, 0, AAxis.BandRight, 0), True);
  Result.Left  := r.Left;
  Result.Right := r.Right;
end;

function TyColumnSpan(ALogicalLeft, ALogicalWidth, AOriginX, APPI: Integer): TTyColumnSpan;
begin
  Result := TyColumnSpan(ALogicalLeft, ALogicalWidth, TyColumnAxis(AOriginX, APPI));
end;

function TyFitLogicalWidth(ADevicePx, APPI: Integer): Integer;
begin
  if APPI <= 0 then APPI := 96;
  if ADevicePx <= 0 then Exit(0);
  Result := MulDiv(ADevicePx, 96, APPI);
  { At most one step back: rounding up never gains more than one logical pixel. }
  while (Result > 0) and (MulDiv(Result, APPI, 96) > ADevicePx) do Dec(Result);
end;

{ ---------------------------------------------------------------------------
  TTyColumn
  --------------------------------------------------------------------------- }

function TTyColumn.Span(AOriginX, APPI: Integer): TTyColumnSpan;
begin
  Result := TyColumnSpan(FLeft, FWidth, TyColumnAxis(AOriginX, APPI));
end;

function TTyColumn.Span(const AAxis: TTyColumnAxis): TTyColumnSpan;
begin
  Result := TyColumnSpan(FLeft, FWidth, AAxis);
end;

constructor TTyColumn.Create(ACollection: TCollection);
begin
  { NOTE: inherited Create calls SetCollection → InsertItem → Notify(cnAdded)
    BEFORE any of our field assignments below run (FWidth is still 0 at that
    point).  We re-run UpdatePositions+DoChange at the end so the owner's
    position cache and any wired OnChange handler see the correct defaults. }
  inherited Create(ACollection);
  FWidth            := 100;
  if (ACollection is TTyColumns) and Assigned(TTyColumns(ACollection).FNewColumnWidth)
     and (TTyColumns(ACollection).FNewColumnWidth() > 0) then
    FWidth := TTyColumns(ACollection).FNewColumnWidth();   // #127
  FMinWidth         := 10;
  FMaxWidth         := 10000;
  FAlignment        := taLeftJustify;
  FCaptionAlignment := taLeftJustify;
  FImageIndex       := -1;
  FOptions          := [coVisible, coResizable, coAllowClick, coDraggable];
  FSizePriority     := 1;      { DEFSIZEPRIORITY, as in LCL (grids.pas:80) }
  FLeft             := 0;
  FTag              := 0;
  { Re-notify with the correct defaults now set. }
  if Collection <> nil then
  begin
    GetOwnerColumns.UpdatePositions;
    GetOwnerColumns.DoChange;
  end;
end;

procedure TTyColumn.Assign(ASource: TPersistent);
var
  Src: TTyColumn;
begin
  if ASource is TTyColumn then
  begin
    Src := TTyColumn(ASource);
    FWidth            := Src.FWidth;
    FMinWidth         := Src.FMinWidth;
    FMaxWidth         := Src.FMaxWidth;
    FAlignment        := Src.FAlignment;
    FCaptionAlignment := Src.FCaptionAlignment;
    FText             := Src.FText;
    FImageIndex       := Src.FImageIndex;
    FImageName        := Src.FImageName;
    FImageIndexPending := Src.FImageIndexPending;
    FOptions          := Src.FOptions;
    FSizePriority     := Src.FSizePriority;
    FTag              := Src.FTag;
    { FLeft and FPosition are computed — not copied; let the owning
      collection recompute them via UpdatePositions after assignment. }
    if Collection <> nil then
      GetOwnerColumns.UpdatePositions;
  end
  else
    inherited Assign(ASource);
end;

function TTyColumn.GetDisplayName: string;
begin
  if FText <> '' then
    Result := FText
  else
    Result := inherited GetDisplayName;
end;

function TTyColumn.GetOwnerColumns: TTyColumns;
begin
  Result := Collection as TTyColumns;
end;

procedure TTyColumn.NotifyOwner;
begin
  if Collection <> nil then
    GetOwnerColumns.DoChange;
end;

procedure TTyColumn.ColumnChanged;
begin
  NotifyOwner;
end;

procedure TTyColumn.SetIndex(Value: Integer);
var
  old, newIndex, i, e, slot, target, temp: Integer;
  cols: TTyColumns;
begin
  old := Index;
  { The column takes the visual place of the one now at index Value: inserting a column at
    index 1 puts it on screen where that column stood, and in the natural order (position =
    index) moving by index and moving on screen are the same move. }
  target := -1;
  if (Collection <> nil) and (Value <> old) and (Value >= 0) and (Value < Collection.Count) then
    target := Integer(GetOwnerColumns.Items[Value].FPosition);
  inherited SetIndex(Value);
  newIndex := Index;
  if (Collection = nil) or (newIndex = old) then Exit;
  cols := GetOwnerColumns;
  { The position map holds collection indices, and the items between old and newIndex were just
    renumbered by one. Renumber the map with them -- read as it stood, it put the columns in a
    different order whenever the map was not the natural one (#111). }
  for i := 0 to Length(cols.FPositionToIndex) - 1 do
  begin
    e := cols.FPositionToIndex[i];
    if e = old then
      cols.FPositionToIndex[i] := newIndex
    else if (old < newIndex) and (e > old) and (e <= newIndex) then
      cols.FPositionToIndex[i] := e - 1
    else if (old > newIndex) and (e >= newIndex) and (e < old) then
      cols.FPositionToIndex[i] := e + 1;
  end;
  if target >= 0 then
  begin
    slot := -1;
    for i := 0 to Length(cols.FPositionToIndex) - 1 do
      if cols.FPositionToIndex[i] = newIndex then
      begin
        slot := i;
        Break;
      end;
    if (slot >= 0) and (slot <> target) then
    begin
      temp := cols.FPositionToIndex[slot];
      if slot < target then
        for i := slot to target - 1 do
          cols.FPositionToIndex[i] := cols.FPositionToIndex[i + 1]
      else
        for i := slot downto target + 1 do
          cols.FPositionToIndex[i] := cols.FPositionToIndex[i - 1];
      cols.FPositionToIndex[target] := temp;
    end;
  end;
  { Every column's Position is stamped again from the map: Position is published, and a stale
    one is what the next form file said -- loading it put the columns back where they had
    stood. Then the left edges, and the header and its host hear of it, as for any other
    change of order (AdjustPosition). }
  for i := 0 to Length(cols.FPositionToIndex) - 1 do
    cols.Items[cols.FPositionToIndex[i]].FPosition := Cardinal(i);
  cols.UpdatePositions;
  cols.DoChange;
end;

procedure TTyColumn.SetWidth(AValue: Integer);
begin
  if (Collection <> nil) and (GetOwnerColumns.UpdateCount > 0) then
  begin
    FPendingWidth := AValue;
    FHasPendingWidth := True;
  end;
  ApplyWidth(AValue);
end;

function TTyColumn.GetPosition: Cardinal;
begin
  if FHasPendingPosition then Result := FPendingPosition else Result := FPosition;
end;

procedure TTyColumn.ApplyWidth(AValue: Integer);
begin
  { Clamp to [MinWidth, MaxWidth] }
  AValue := Max(FMinWidth, Min(FMaxWidth, AValue));
  if FWidth = AValue then Exit;
  FWidth := AValue;
  if Collection <> nil then
  begin
    GetOwnerColumns.UpdatePositions;
    GetOwnerColumns.DoChange;
  end;
end;

procedure TTyColumn.SetMinWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FMinWidth = AValue then Exit;
  FMinWidth := AValue;
  { Re-clamp width if needed }
  if FWidth < FMinWidth then
    ApplyWidth(FMinWidth);
end;

procedure TTyColumn.SetMaxWidth(AValue: Integer);
begin
  if AValue < FMinWidth then AValue := FMinWidth;
  if FMaxWidth = AValue then Exit;
  FMaxWidth := AValue;
  if FWidth > FMaxWidth then
    ApplyWidth(FMaxWidth);
end;

procedure TTyColumn.SetPosition(AValue: Cardinal);
begin
  if (Collection <> nil) and (GetOwnerColumns.UpdateCount > 0) then
  begin
    FPendingPosition := AValue;   // EndUpdate places it
    FHasPendingPosition := True;
    Exit;
  end;
  if FPosition = AValue then Exit;
  if Collection <> nil then
    GetOwnerColumns.AdjustPosition(Self, AValue);
end;

procedure TTyColumn.SetOptions(AValue: TTyColumnOptions);
begin
  if FOptions = AValue then Exit;
  FOptions := AValue;
  if Collection <> nil then
  begin
    GetOwnerColumns.UpdatePositions;
    GetOwnerColumns.DoChange;
  end;
end;

function TTyColumn.GetVisible: Boolean;
begin
  Result := coVisible in FOptions;
end;

procedure TTyColumn.SetVisible(AValue: Boolean);
var
  o: TTyColumnOptions;
begin
  { Routed through SetOptions, not straight at FOptions: hiding a column has to re-run
    UpdatePositions and notify the header, and that bookkeeping lives there. Writing the
    flag directly is exactly how a "hidden column still takes up width" bug gets made. }
  o := FOptions;
  if AValue then Include(o, coVisible) else Exclude(o, coVisible);
  SetOptions(o);
end;

procedure TTyColumn.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  NotifyOwner;
end;

procedure TTyColumn.SetCaptionAlignment(AValue: TAlignment);
begin
  if FCaptionAlignment = AValue then Exit;
  FCaptionAlignment := AValue;
  NotifyOwner;
end;

procedure TTyColumn.SetText(const AValue: TCaption);
begin
  if FText = AValue then Exit;
  FText := AValue;
  NotifyOwner;
end;

function TTyColumn.OwnerImages: TCustomImageList;
var cols: TTyColumns;
begin
  Result := nil;
  cols := GetOwnerColumns;
  // FOwnerHeader is private to TTyColumns, but that class lives in this unit, so a column may
  // reach the header whose Images its ImageIndex/ImageName indexes.
  if (cols <> nil) and (cols.FOwnerHeader <> nil) then
    Result := cols.FOwnerHeader.Images;
end;

function TTyColumn.GetImageIndex: Integer;
var n: Integer;
begin
  // DERIVED from the name whenever it resolves against the header's list; otherwise the last
  // index written. Keeps "set the name, read the index" and "set the index, read the name" in
  // agreement without a precedence rule.
  if FImageName <> '' then
  begin
    n := TyImageIndexOfName(OwnerImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyColumn.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;   // one "no icon" value, not a range of them
  FImageIndex := AValue;
  // Mark FIRST: the request stands whether or not the header has a list yet; marking it only when
  // it can be served is how a streamed ImageIndex would vanish before Images is assigned.
  FImageIndexPending := True;
  ResolveImageIndex;
  NotifyOwner;
end;

procedure TTyColumn.SetImageName(const AValue: string);
begin
  if FImageName = AValue then Exit;
  FImageName := AValue;
  NotifyOwner;
end;

procedure TTyColumn.ResolveImageIndex;
begin
  if not FImageIndexPending then Exit;   // nothing outstanding: never touch a set ImageName
  if OwnerImages = nil then Exit;        // header has no list yet; SetImages retries every column
  FImageIndexPending := False;
  if FImageIndex < 0 then
    SetImageName('')                     // an explicit -1 clears the icon
  else
    SetImageName(TyImageNameOfIndex(OwnerImages, FImageIndex));  // '' for a foreign list / past end
end;

function TTyColumn.ImageIndexIsStored: Boolean;
begin
  // The NAME is the durable state; the index streams only as the fallback a name cannot hold
  // (foreign list, or index-only use). See TTyImage.ImageIndexIsStored for the full reasoning.
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

{ ---------------------------------------------------------------------------
  TTyColumns
  --------------------------------------------------------------------------- }

constructor TTyColumns.Create;
begin
  inherited Create(TTyColumn);
  SetLength(FPositionToIndex, 0);
  FOnChange    := nil;
  FOwnerHeader := nil;
end;

constructor TTyColumns.Create(AOwnerHeader: TTyCustomHeader);
begin
  Create;
  FOwnerHeader := AOwnerHeader;
end;

constructor TTyColumns.Create(AOwnerHeader: TTyCustomHeader;
  AItemClass: TCollectionItemClass);
begin
  if AItemClass = nil then AItemClass := TTyColumn;
  inherited Create(AItemClass);
  SetLength(FPositionToIndex, 0);
  FOnChange    := nil;
  FOwnerHeader := AOwnerHeader;
end;

function TTyColumns.GetOwner: TPersistent;
begin
  Result := FOwnerHeader;
end;

procedure TTyColumns.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTyColumns.RebuildPositionMap;
{ Full rebuild: assign FPosition = Index for every item (natural order),
  then mirror into FPositionToIndex. }
var
  i: Integer;
begin
  SetLength(FPositionToIndex, Count);
  for i := 0 to Count - 1 do
  begin
    FPositionToIndex[i] := i;
    (Items[i] as TTyColumn).FPosition := Cardinal(i);
  end;
end;

procedure TTyColumns.Notify(Item: TCollectionItem;
  Action: TCollectionNotification);
var
  col: TTyColumn;
  oldPos, i: Integer;
begin
  inherited Notify(Item, Action);
  col := Item as TTyColumn;
  case Action of
    cnAdded:
    begin
      { Append the new column at the last visual position. }
      SetLength(FPositionToIndex, Count);
      FPositionToIndex[Count - 1] := col.Index;
      col.FPosition := Cardinal(Count - 1);
      { Footgun guard: when the FIRST column is added and the owning header's
        MainColumn is still NoColumn (e.g. the app assigned MainColumn before
        any column existed, so the setter clamped it to -1), default it to the
        first column — VirtualTreeView does the same. Only fires on the first
        add (Count = 1), so any explicit later choice (incl. an opt-out
        MainColumn := NoColumn, or := 2) is fully respected. The assignment
        goes through SetMainColumn, which now succeeds because Count >= 1. }
      if (Count = 1) and (GetOwner is TTyCustomHeader) and
         (TTyCustomHeader(GetOwner).MainColumn = NoColumn) then
        TTyCustomHeader(GetOwner).MainColumn := 0;
      UpdatePositions;
      DoChange;
    end;
    cnDeleting:
    begin
      { Find the visual position slot for this column and remove it. }
      oldPos := -1;
      for i := 0 to Length(FPositionToIndex) - 1 do
        if FPositionToIndex[i] = col.Index then
        begin
          oldPos := i;
          Break;
        end;
      if oldPos >= 0 then
      begin
        { Shift the slot array left by one (still uses old indices). }
        for i := oldPos to Length(FPositionToIndex) - 2 do
          FPositionToIndex[i] := FPositionToIndex[i + 1];
        SetLength(FPositionToIndex, Length(FPositionToIndex) - 1);

        { Re-stamp FPosition on the surviving columns FIRST (collection still
          has the old numbering during cnDeleting, so Items[old index] works). }
        for i := 0 to Length(FPositionToIndex) - 1 do
          (Items[FPositionToIndex[i]] as TTyColumn).FPosition := Cardinal(i);

        { Now adjust stored indices for the post-delete renumbering: FPC
          decrements every item whose Index > deleted col.Index. }
        for i := 0 to Length(FPositionToIndex) - 1 do
          if FPositionToIndex[i] > col.Index then
            Dec(FPositionToIndex[i]);
      end;
      { Deletion never goes through SetMainColumn (the only other clamp site), so keep
        MainColumn valid + following the index renumber here. Otherwise a stale,
        now-out-of-range MainColumn makes RenderTo's `colIdx = MainColumn` never match
        and ALL tree chrome (expand buttons / images / main caption) silently vanishes.
        Count still includes the column being deleted, so post-delete count = Count - 1. }
      if GetOwner is TTyCustomHeader then
        with TTyCustomHeader(GetOwner) do
        begin
          if FMainColumn = col.Index then
          begin
            if Count - 1 > 0 then FMainColumn := 0 else FMainColumn := NoColumn;
          end
          else if FMainColumn > col.Index then
            Dec(FMainColumn);
          if (FMainColumn <> NoColumn) and (FMainColumn >= Count - 1) then
          begin
            if Count - 1 > 0 then FMainColumn := Count - 2 else FMainColumn := NoColumn;
          end;
        end;
      DoChange;
    end;
    cnExtracting:
      DoChange;
  end;
end;

function TTyColumns.GetColumn(AIndex: Integer): TTyColumn;
begin
  Result := TTyColumn(inherited Items[AIndex]);
end;

procedure TTyColumns.SetColumn(AIndex: Integer; AValue: TTyColumn);
begin
  inherited Items[AIndex] := AValue;
end;

function TTyColumns.Add: TTyColumn;
begin
  Result := TTyColumn(inherited Add);
end;

function TTyColumns.ColumnByTitle(const ATitle: string): TTyColumn;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if SameText(Items[i].Text, ATitle) then Exit(Items[i]);
  Result := nil;
end;

function TTyColumns.ColumnByPosition(APos: Integer): TTyColumn;
begin
  if (APos < 0) or (APos >= Length(FPositionToIndex)) then
    Result := nil
  else
    Result := Items[FPositionToIndex[APos]];
end;

procedure TTyColumns.UpdatePositions;
{ Sweep visible columns in position order; assign FLeft. }
var
  i, colIndex: Integer;
  col: TTyColumn;
  running: Integer;
begin
  { After a delete the FPositionToIndex array may reference stale indices.
    Rebuild it now to be safe. }
  if Length(FPositionToIndex) <> Count then
    RebuildPositionMap;

  running := 0;
  for i := 0 to Count - 1 do
  begin
    colIndex := FPositionToIndex[i];
    if (colIndex < 0) or (colIndex >= Count) then Continue;
    col := Items[colIndex] as TTyColumn;
    if Shown(col) then
    begin
      col.FLeft := running;
      Inc(running, col.FWidth);
    end;
  end;
end;

function TTyColumns.TotalWidth: Integer;
var
  i, colIndex: Integer;
  col: TTyColumn;
begin
  if Length(FPositionToIndex) <> Count then
    RebuildPositionMap;

  Result := 0;
  for i := 0 to Count - 1 do
  begin
    colIndex := FPositionToIndex[i];
    if (colIndex < 0) or (colIndex >= Count) then Continue;
    col := Items[colIndex] as TTyColumn;
    if Shown(col) then
      Inc(Result, col.FWidth);
  end;
end;

function TTyColumns.Shown(AColumn: TTyColumn): Boolean;
begin
  Result := (AColumn <> nil) and (coVisible in AColumn.FOptions);
  if Result and Assigned(FColumnHidden) then Result := not FColumnHidden(AColumn);
end;

function TTyCustomHeader.IsHeightStored: Boolean;
begin
  Result := FHeightExplicit;
end;

procedure TTyColumns.EndUpdate;
begin
  inherited EndUpdate;
  if UpdateCount = 0 then ApplyPending;
end;

procedure TTyColumns.ApplyPending;
var
  moves: array of TTyColumn;
  i, j, n, w: Integer;
  c: TTyColumn;
begin
  for i := 0 to Count - 1 do
  begin
    c := Items[i];
    if c.FHasPendingWidth then
    begin
      w := c.FPendingWidth;
      c.FHasPendingWidth := False;
      c.ApplyWidth(w);   // against the MinWidth and MaxWidth it has now
    end;
  end;
  { In rising order of where they go, each column moved there lands exactly there: the ones
    already placed sit below it and are not shifted. Placed one by one as they were read,
    a later move shifted an earlier one off its place. }
  n := 0;
  SetLength(moves, Count);
  for i := 0 to Count - 1 do
    if Items[i].FHasPendingPosition then
    begin
      c := Items[i];
      j := n;
      while (j > 0) and (moves[j - 1].FPendingPosition > c.FPendingPosition) do
      begin
        moves[j] := moves[j - 1];
        Dec(j);
      end;
      moves[j] := c;
      Inc(n);
    end;
  for i := 0 to n - 1 do
  begin
    w := Integer(moves[i].FPendingPosition);
    moves[i].FHasPendingPosition := False;
    AdjustPosition(moves[i], w);
  end;
end;

procedure TTyColumns.AdjustPosition(ACol: TTyColumn; ANewPos: Integer);
{ Move ACol to visual position ANewPos, shifting the others. }
var
  oldPos, newPos, i, temp: Integer;
begin
  { Clamp target }
  newPos := Max(0, Min(ANewPos, Count - 1));

  { Find ACol's current position in FPositionToIndex }
  oldPos := -1;
  for i := 0 to Length(FPositionToIndex) - 1 do
    if FPositionToIndex[i] = ACol.Index then
    begin
      oldPos := i;
      Break;
    end;
  if (oldPos < 0) or (oldPos = newPos) then Exit;

  temp := FPositionToIndex[oldPos];
  if oldPos < newPos then
  begin
    { Moving right: shift [oldPos+1 .. newPos] one slot left }
    for i := oldPos to newPos - 1 do
      FPositionToIndex[i] := FPositionToIndex[i + 1];
  end
  else
  begin
    { Moving left: shift [newPos .. oldPos-1] one slot right }
    for i := oldPos downto newPos + 1 do
      FPositionToIndex[i] := FPositionToIndex[i - 1];
  end;
  FPositionToIndex[newPos] := temp;

  { Update FPosition on every column to match the new map }
  for i := 0 to Length(FPositionToIndex) - 1 do
    (Items[FPositionToIndex[i]] as TTyColumn).FPosition := Cardinal(i);

  UpdatePositions;
  DoChange;
end;

function TTyColumns.ColumnFromPosition(AX, AOriginX, APPI: Integer): Integer;
begin
  Result := ColumnFromPosition(AX, TyColumnAxis(AOriginX, APPI));
end;

function TTyColumns.ColumnFromPosition(AX: Integer; const AAxis: TTyColumnAxis): Integer;
{ Position-order scan; return the collection Index whose on-screen span
  contains AX.

  ONE SPACE, DEVICE PX. AX, AOriginX and APPI are exactly what the caller's PAINT
  passes to Span() -- the same origin, the same PPI -- so the boundary this answers
  IS the boundary that was drawn, by construction rather than by agreement.

  这三个参数取代了旧的 (AX, AScrollOffset) 逻辑像素对。旧签名在 96 DPI 之外会把同一
  条列边界舍入两次:命中侧 MulDiv(device, 96, PPI) 向下折算,绘制侧 MulDiv(left, PPI, 96)
  向上折算,两次半像素取整不必然落回同一格。实测 PPI 120/144/168/192 × 宽度 100..109,
  50 组里有 22 组的首个可命中像素比首个绘制像素靠左一格 —— 也就是某一列的最后一个像素
  会回答成下一列。改成"只在一个空间里比较、只在边界处换算"后,差值恒为 0。

  The origin form is also what lets the two controls share this: TTyTreeView stores
  FOffsetX <= 0 and passes CR.Left + FOffsetX, TTyListView stores it >= 0 and passes
  -FOffsetX. Both mean "where logical x 0 currently sits", which is what an origin is
  -- and it is the quantity a right-to-left reflection has to mirror, so the axis is
  now expressed in the one form mirroring can consume.

  MIRRORING: nothing below computes an x. It reads the span back out of Span(AAxis),
  the identical call the paints make, so a mirrored strip cannot answer a click on the
  side it stopped painting. The half-open test [Left, Right) is direction-agnostic --
  a reflected span is still a span. }
var
  i, colIndex: Integer;
  col: TTyColumn;
  span: TTyColumnSpan;
begin
  Result := NoColumn;
  if Length(FPositionToIndex) <> Count then
    RebuildPositionMap;

  for i := 0 to Count - 1 do
  begin
    colIndex := FPositionToIndex[i];
    if (colIndex < 0) or (colIndex >= Count) then Continue;
    col := Items[colIndex] as TTyColumn;
    if not Shown(col) then Continue;

    span := col.Span(AAxis);

    if (AX >= span.Left) and (AX < span.Right) then
      Exit(colIndex);
  end;
end;

function TTyColumns.DetermineSplitterIndex(AX, AOriginX, APPI: Integer;
  ATolLeft: Integer; ATolRight: Integer): Integer;
begin
  Result := DetermineSplitterIndex(AX, TyColumnAxis(AOriginX, APPI), ATolLeft, ATolRight);
end;

function TTyColumns.DetermineSplitterIndex(AX: Integer; const AAxis: TTyColumnAxis;
  ATolLeft: Integer; ATolRight: Integer): Integer;
{ Reverse-iterate visible+resizable columns; return the Index of the one whose TRAILING
  screen-edge is within [edge-ATolLeft, edge+ATolRight] of AX.

  AX and the axis are device px (see ColumnFromPosition). THE TOLERANCES ARE NOT:
  ±3/5 describes how big the grab zone should FEEL, so it is a logical measurement
  and is scaled here. Leaving it in device px would silently halve the physical grip
  at 192 PPI -- the same class of regression as any other unscaled constant, and the
  reason the tolerance did not simply follow AX into device space when the rest did.
  At APPI = 96 the scaling is the identity, so nothing moves at the default density.

  MIRRORING: which SIDE of the span the grabbable edge is on is the whole of it. The
  edge a drag widens the column by is the one it shares with its successor -- its right
  when the columns run rightward, its LEFT when they are mirrored -- and it is read off
  the span the tiling produced, never recomputed. Same shape as TyHeaderResizeEdgeAtX
  (tyControls.HeaderControl.pas), for the same reason: the grip must be on the divider
  the user can see, not on the boundary the paint stopped drawing.
  The tolerances keep their names and are NOT swapped: ±3 left / ±5 right describes an
  asymmetric grab zone in SCREEN space (a pointer overshooting rightwards is the common
  slip in either reading direction), and swapping them would change the feel of a
  mirrored grip for no reason anyone could see. }
var
  i, colIndex, tolL, tolR, edge: Integer;
  col: TTyColumn;
  span: TTyColumnSpan;
begin
  Result := NoColumn;
  if Length(FPositionToIndex) <> Count then
    RebuildPositionMap;

  tolL := MulDiv(ATolLeft,  AAxis.PPI, 96);
  tolR := MulDiv(ATolRight, AAxis.PPI, 96);

  for i := Count - 1 downto 0 do
  begin
    colIndex := FPositionToIndex[i];
    if (colIndex < 0) or (colIndex >= Count) then Continue;
    col := Items[colIndex] as TTyColumn;
    if not Shown(col) then Continue;
    if not (coResizable in col.FOptions) then Continue;

    { The grip is the span's TRAILING edge -- read off the same span the body hit test
      and the paints use, never recomputed, so the divider can never end up beside
      the border it is supposed to be on. }
    span := col.Span(AAxis);
    if AAxis.RightToLeft then edge := span.Left else edge := span.Right;

    if (AX >= edge - tolL) and (AX <= edge + tolR) then
      Exit(colIndex);
  end;
end;

{ A column's limits with an owner's laid over them (0 = none); the owner's never widen them. }
function TyColumnLo(ACol: TTyColumn; AMinWidth: Integer): Integer;
begin
  Result := ACol.MinWidth;
  if (AMinWidth > 0) and (AMinWidth > Result) then Result := AMinWidth;
end;

function TyColumnHi(ACol: TTyColumn; AMinWidth, AMaxWidth: Integer): Integer;
begin
  Result := ACol.MaxWidth;
  if (AMaxWidth > 0) and (AMaxWidth < Result) then Result := AMaxWidth;
  if Result < TyColumnLo(ACol, AMinWidth) then Result := TyColumnLo(ACol, AMinWidth);
end;

procedure TTyColumns.ApplyAutoSize(AClientWidth, AAutoSizeIndex: Integer;
  AMinWidth: Integer; AMaxWidth: Integer);
{ Set column AAutoSizeIndex.Width so that TotalWidth becomes AClientWidth.
  Delta may be negative (column is too wide). Clamped to [MinWidth, MaxWidth]. }
var
  autoCol: TTyColumn;
  others, needed: Integer;
  i, colIndex: Integer;
  col: TTyColumn;
begin
  if (AAutoSizeIndex < 0) or (AAutoSizeIndex >= Count) then Exit;
  autoCol := Items[AAutoSizeIndex] as TTyColumn;

  { Sum widths of all visible columns except the auto-size one }
  if Length(FPositionToIndex) <> Count then
    RebuildPositionMap;

  others := 0;
  for i := 0 to Count - 1 do
  begin
    colIndex := FPositionToIndex[i];
    if (colIndex < 0) or (colIndex >= Count) then Continue;
    col := Items[colIndex] as TTyColumn;
    if not Shown(col) then Continue;
    if colIndex = AAutoSizeIndex then Continue;
    Inc(others, col.FWidth);
  end;

  needed := AClientWidth - others;
  { Clamp to the column's own limits, and the owner's }
  needed := Max(TyColumnLo(autoCol, AMinWidth),
    Min(TyColumnHi(autoCol, AMinWidth, AMaxWidth), needed));
  { Floor at MinWidth even if client is very small }
  if needed < TyColumnLo(autoCol, AMinWidth) then
    needed := TyColumnLo(autoCol, AMinWidth);

  if autoCol.FWidth <> needed then
  begin
    autoCol.FWidth := needed;
    UpdatePositions;
    DoChange;
  end;
end;

procedure TTyColumns.DistributeSpring(ADeltaWidth: Integer);
{ Share ADeltaWidth across all visible coAutoSpring columns proportionally.
  Uses bonus-pixel remainder so widths stay integral and the sum is exact. }
var
  i, colIndex: Integer;
  col: TTyColumn;
  springTotal, share, remainder: Integer;
  springCols: array of Integer;   { collection indices of spring columns }
  springCount: Integer;
begin
  if ADeltaWidth = 0 then Exit;
  if Length(FPositionToIndex) <> Count then
    RebuildPositionMap;

  { Collect visible spring columns and their total width }
  SetLength(springCols, Count);
  springCount := 0;
  springTotal := 0;
  for i := 0 to Count - 1 do
  begin
    colIndex := FPositionToIndex[i];
    if (colIndex < 0) or (colIndex >= Count) then Continue;
    col := Items[colIndex] as TTyColumn;
    if not Shown(col) then Continue;
    if not (coAutoSpring in col.FOptions) then Continue;
    springCols[springCount] := colIndex;
    Inc(springCount);
    Inc(springTotal, col.FWidth);
  end;
  SetLength(springCols, springCount);

  if (springCount = 0) or (springTotal = 0) then Exit;

  { Distribute proportionally with integral bonus-pixel remainder.
    We accumulate the real (fractional) delta per column and round at each step
    so the cumulative rounding error never exceeds 1 pixel. }
  remainder := 0;   { fractional remainder * springTotal, to avoid floats }
  for i := 0 to springCount - 1 do
  begin
    col := Items[springCols[i]] as TTyColumn;
    { Exact proportional share (scaled by springTotal to keep integer math) }
    share := (ADeltaWidth * col.FWidth + remainder) div springTotal;
    remainder := (ADeltaWidth * col.FWidth + remainder) mod springTotal;
    { Clamp (the running `remainder` accumulation already carries the fractional
      pixel forward, so the integer shares sum to ADeltaWidth). }
    col.FWidth := Max(col.FMinWidth, Min(col.FMaxWidth, col.FWidth + share));
  end;

  UpdatePositions;
  DoChange;
end;

procedure TTyColumns.SpringTo(AWidth: Integer; var ALast: Integer);
begin
  if (ALast > 0) and (AWidth <> ALast) then
    DistributeSpring(AWidth - ALast);
  ALast := AWidth;
end;

procedure TTyColumns.DistributeFill(AClientWidth: Integer; AMinWidth: Integer;
  AMaxWidth: Integer);
var
  free_: array of Integer;      { collection indices still free to move }
  freeCount, weightTotal, budget, i, colIndex, w, given, lastFree: Integer;
  col: TTyColumn;
  clamped, anyChanged: Boolean;
begin
  if Count = 0 then Exit;
  if AClientWidth < 0 then AClientWidth := 0;

  { Budget = client width minus every visible column that does NOT participate. }
  budget := AClientWidth;
  SetLength(free_, Count);
  freeCount := 0;
  weightTotal := 0;
  for i := 0 to Count - 1 do
  begin
    col := Items[i];
    if not Shown(col) then Continue;
    if col.FSizePriority <= 0 then
    begin
      Dec(budget, col.FWidth);
      Continue;
    end;
    free_[freeCount] := i;
    Inc(freeCount, 1);
    Inc(weightTotal, col.FSizePriority);
  end;
  SetLength(free_, freeCount);
  if (freeCount = 0) or (weightTotal <= 0) then Exit;
  if budget < 0 then budget := 0;
  anyChanged := False;

  { Clamp pass: hand out proportional shares, retire whatever hit a bound, repeat.
    Terminates because every round either retires a column or finds nothing to retire. }
  repeat
    clamped := False;
    for i := 0 to freeCount - 1 do
    begin
      col := Items[free_[i]];
      w := (budget * col.FSizePriority) div weightTotal;
      if w < TyColumnLo(col, AMinWidth) then w := TyColumnLo(col, AMinWidth)
      else if w > TyColumnHi(col, AMinWidth, AMaxWidth) then w := TyColumnHi(col, AMinWidth, AMaxWidth)
      else Continue;                          { still free }
      { Retire it at its clamped width and take it out of the budget. }
      if col.FWidth <> w then anyChanged := True;
      col.FWidth := w;
      Dec(budget, w);
      Dec(weightTotal, col.FSizePriority);
      free_[i] := free_[freeCount - 1];
      Dec(freeCount);
      clamped := True;
      Break;                                  { indices shifted; restart the sweep }
    end;
  until (not clamped) or (freeCount = 0) or (weightTotal <= 0);

  if budget < 0 then budget := 0;

  { Unclamped remainder: proportional shares, and the LAST one takes what is left so the
    widths sum to the budget exactly rather than one pixel short. }
  given := 0;
  lastFree := freeCount - 1;
  for i := 0 to freeCount - 1 do
  begin
    colIndex := free_[i];
    col := Items[colIndex];
    if i = lastFree then w := budget - given
    else w := (budget * col.FSizePriority) div weightTotal;
    if w < TyColumnLo(col, AMinWidth) then w := TyColumnLo(col, AMinWidth);
    if w > TyColumnHi(col, AMinWidth, AMaxWidth) then w := TyColumnHi(col, AMinWidth, AMaxWidth);
    if col.FWidth <> w then anyChanged := True;
    col.FWidth := w;
    Inc(given, w);
  end;

  { Notify ONLY when a width actually moved. This is not an optimisation: the owner's
    OnChange runs UpdateScrollBars, which is where this method is called from, so an
    unconditional DoChange recurses until the stack gives out (it did -- a segfault,
    not a hang, and with no output at all). Converging on "nothing left to change" is
    what breaks the loop, exactly as ApplyAutoSize's `if autoCol.FWidth <> needed` does. }
  if not anyChanged then Exit;
  UpdatePositions;
  DoChange;
end;

{ ---------------------------------------------------------------------------
  TTyHeader
  --------------------------------------------------------------------------- }

constructor TTyCustomHeader.Create;
begin
  Create(nil);
end;

constructor TTyCustomHeader.Create(AColumnClass: TCollectionItemClass);
begin
  Create(AColumnClass, TTyColumns);
end;

constructor TTyCustomHeader.Create(AColumnClass: TCollectionItemClass;
  AColumnsClass: TTyColumnsClass);
begin
  inherited Create;
  if AColumnsClass = nil then AColumnsClass := TTyColumns;
  FHeight        := 22;
  FHeightExplicit := False;
  FMainColumn    := 0;
  FSortColumn    := NoColumn;
  FSortDirection := sdAscending;
  FAutoSizeIndex := NoColumn;
  FImages        := nil;
  FOptions       := [hoVisible, hoColumnResize, hoShowSortGlyphs,
                     hoHeaderClickAutoSort, hoDrag];
  FColumns       := AColumnsClass.Create(Self, AColumnClass);
  FColumns.OnChange := @ColumnsChanged;
  FSortStored    := True;
end;

function TTyCustomHeader.GetOwner: TPersistent;
begin
  Result := FHost;
end;

function TTyCustomHeader.IsSortStored: Boolean;
begin
  Result := FSortStored;
end;

destructor TTyCustomHeader.Destroy;
begin
  WatchImages(nil);
  FImagesWatch.Free;
  FColumns.Free;
  inherited Destroy;
end;

procedure TTyCustomHeader.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);
  { #130: published on a grid's header (TTyHeader, of the list and tree views, still publishes
    it). }
  TyDefineRetiredProperties(Filer, ['MainColumn']);
end;

procedure TTyCustomHeader.WatchImages(AValue: TCustomImageList);
begin
  if (FImages <> nil) and (FImagesWatch <> nil) then
    FImages.RemoveFreeNotification(FImagesWatch);
  FImages := AValue;
  if FImages = nil then Exit;
  if FImagesWatch = nil then
  begin
    FImagesWatch := TTyHeaderImagesWatch.Create(nil);
    TTyHeaderImagesWatch(FImagesWatch).FHeader := Self;
  end;
  FImages.FreeNotification(FImagesWatch);
end;

procedure TTyCustomHeader.ColumnsChanged(Sender: TObject);
begin
  Changed;
end;

procedure TTyCustomHeader.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTyCustomHeader.SetHeight(AValue: Integer);
begin
  FHeightExplicit := True;
  if FHeight = AValue then Exit;
  FHeight := AValue;
  Changed;
end;

{ Direct assignment (H1.Columns := H2.Columns). TCollection.Assign clears and re-adds
  through the DESTINATION's item class, so a grid header stays full of TTyGridColumns
  even when assigned from a plain TTyColumns. Guarding against self-assign matters:
  TCollection.Assign would Clear first and hand back an empty collection. }
procedure TTyCustomHeader.SetColumns(AValue: TTyColumns);
begin
  if AValue = FColumns then Exit;
  FColumns.Assign(AValue);
end;

procedure TTyCustomHeader.SetMainColumn(AValue: Integer);
var
  maxCol: Integer;
begin
  { Clamp to [NoColumn, Columns.Count-1] }
  if FColumns.Count = 0 then
    AValue := NoColumn
  else
  begin
    maxCol := FColumns.Count - 1;
    if AValue < NoColumn then AValue := NoColumn;
    if AValue > maxCol   then AValue := maxCol;
  end;
  if FMainColumn = AValue then Exit;
  FMainColumn := AValue;
  Changed;
end;

procedure TTyCustomHeader.SetSortColumn(AValue: Integer);
begin
  if FSortColumn = AValue then Exit;
  FSortColumn := AValue;
  Changed;
end;

procedure TTyCustomHeader.SetSortDirection(AValue: TTySortDirection);
begin
  if FSortDirection = AValue then Exit;
  FSortDirection := AValue;
  Changed;
end;

procedure TTyCustomHeader.SetAutoSizeIndex(AValue: Integer);
begin
  if FAutoSizeIndex = AValue then Exit;
  FAutoSizeIndex := AValue;
  Changed;
end;

procedure TTyCustomHeader.SetImages(AValue: TCustomImageList);
var i: Integer;
begin
  if FImages = AValue then Exit;
  WatchImages(AValue);
  // A list arriving is when each column's streamed-but-unresolved ImageIndex can finally become a
  // name; ResolveImageIndex is private to TTyColumn but reachable from this unit.
  for i := 0 to FColumns.Count - 1 do
    FColumns.Items[i].ResolveImageIndex;
  Changed;
end;

procedure TTyCustomHeader.SetOptions(AValue: TTyHeaderOptions);
begin
  if FOptions = AValue then Exit;
  FOptions := AValue;
  Changed;
end;

procedure TTyCustomHeader.Assign(ASource: TPersistent);
var
  Src: TTyCustomHeader;
  i: Integer;
  srcCol, dstCol: TTyColumn;
begin
  if ASource is TTyCustomHeader then
  begin
    Src := TTyCustomHeader(ASource);
    FHeight        := Src.FHeight;
    FHeightExplicit := Src.FHeightExplicit;
    FSortColumn    := Src.FSortColumn;
    FSortDirection := Src.FSortDirection;
    FAutoSizeIndex := Src.FAutoSizeIndex;
    WatchImages(Src.FImages);
    FOptions       := Src.FOptions;
    { Rebuild columns }
    FColumns.Clear;
    for i := 0 to Src.FColumns.Count - 1 do
    begin
      srcCol := Src.FColumns.Items[i] as TTyColumn;
      dstCol := FColumns.Add as TTyColumn;
      dstCol.Assign(srcCol);
    end;
    { MainColumn AFTER the rebuild: each FColumns.Add fires Notify(cnAdded), and the
      first one auto-defaults MainColumn to 0 when it is NoColumn — which would clobber
      a copied opt-out (NoColumn). Assigning here (post-rebuild, Count = Src.Count) lets
      the opt-out and any explicit value survive. }
    FMainColumn := Src.FMainColumn;
    { The list is in place and every column's name is copied; resolve any column whose ImageIndex
      was still pending on the source so it, too, is name-keyed against this header's list. }
    for i := 0 to FColumns.Count - 1 do
      FColumns.Items[i].ResolveImageIndex;
    Changed;
  end
  else
    inherited Assign(ASource);
end;

initialization
  { Register sub-object classes so the LFM streaming system can instantiate
    them when loading a .lfm that contains a TTyTreeView with Header/Columns.
    Must be in initialization (before end.) — code after end. is dead. }
  { The aliases also register under the pre-rename names, so a .lfm written by an older
    version still resolves its class references. }
  RegisterClassAlias(TTyColumn,  'TTyTreeColumn');
  RegisterClassAlias(TTyColumns, 'TTyTreeColumns');
  RegisterClassAlias(TTyHeader,  'TTyTreeHeader');
  RegisterClass(TTyColumn);
  RegisterClass(TTyColumns);
  RegisterClass(TTyHeader);

end.
