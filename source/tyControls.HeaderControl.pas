unit tyControls.HeaderControl;
{$mode objfpc}{$H+}
{$modeswitch advancedrecords}
interface
uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType, LMessages, ImgList, BGRACanvas2D, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller;

const
  // Logical (96ppi) default section width, control height and the resize-grip
  // half-width (px on either side of a boundary that grabs it for a drag-resize).
  TyHeaderDefaultSectionWidth = 100;
  TyHeaderDefaultHeight       = 26;
  TyHeaderResizeGrip          = 4;
  TyHeaderMinSectionWidth     = 16;   // a section can never be dragged narrower than this
  { #427: the section icon's edge and its gap to the caption, logical px -- what
    --headercontrol-icon-size / --headercontrol-icon-gap fall back to. 16 is a small icon,
    as in the list view's header. }
  TyHeaderIconSize            = 16;
  TyHeaderIconGap             = 4;
  { #428: how far (logical px) a pressed section travels before the press is a drag to
    reorder rather than a click. The tree's and the list's headers use the same 4. }
  TyHeaderDragThreshold       = 4;

type
  { A per-section sort indicator: none, ascending (▲) or descending (▼). }
  TTyHeaderSortDirection = (hsdNone, hsdAscending, hsdDescending);

  { #427: who paints a section. hsText is the control; hsOwnerDraw hands the whole cell to
    OnDrawSection. VCL's THeaderSectionStyle, same names. }
  TTyHeaderSectionStyle = (hsText, hsOwnerDraw);

  { Three points of the sort-indicator triangle (device pixels). }
  TTyHeaderTriangle = array[0..2] of TPoint;

  { A list of section rectangles, returned by the pure tiling function. }
  TTyHeaderRectArray = array of TRect;

  TTyCustomHeaderControl = class;   { forward — the events below name the strip, as LCL's do }
  TTyHeaderSections = class;

  { 4.0, BREAKING: one header section -- LCL's THeaderSection (comctrls.pp:3956), a
    collection item, so a strip's sections are set up in the Object Inspector's collection
    editor and stream into the .lfm. It used to be a value record that only code could fill.

    The published names are LCL's where LCL has the property (Alignment, ImageIndex, MaxWidth,
    MinWidth, Text, Width, Visible) and VCL's for the rest (CheckBox, Checked, ImageName,
    Style), so a VCL form's `Sections = <item ...>` block reads where the names meet; VCL-only
    names (AllowClick, AutoSize, BiDiMode, FixedWidth, ParentBiDiMode) are not here and have to
    go. Every setter reaches the strip through Changed, so a section edited anywhere -- code,
    the inspector, a stream -- repaints it. }
  TTyHeaderSection = class(TCollectionItem)
  private
    FText: TCaption;
    FWidth: Integer;
    FMinWidth: Integer;
    FMaxWidth: Integer;
    FAlignment: TAlignment;
    FSortDirection: TTyHeaderSortDirection;
    FVisible: Boolean;
    FImageIndex: Integer;           // last written BY index; a view of ImageName (see ImageIndex)
    FImageName: string;
    FImageIndexPending: Boolean;    // an ImageIndex write not yet turned into a name (no list yet)
    FImageLayout: TLeftRight;
    FCheckBox: Boolean;
    FChecked: Boolean;
    FStyle: TTyHeaderSectionStyle;
    FOriginalIndex: Integer;
    function GetHeader: TTyCustomHeaderControl;
    procedure SetText(const AValue: TCaption);
    procedure SetWidth(AValue: Integer);
    procedure SetMinWidth(AValue: Integer);
    procedure SetMaxWidth(AValue: Integer);
    procedure SetAlignment(AValue: TAlignment);
    procedure SetSortDirection(AValue: TTyHeaderSortDirection);
    procedure SetVisible(AValue: Boolean);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    function ImageIndexIsStored: Boolean;
    procedure SetImageLayout(AValue: TLeftRight);
    procedure SetCheckBox(AValue: Boolean);
    procedure SetChecked(AValue: Boolean);
    procedure SetStyle(AValue: TTyHeaderSectionStyle);
  protected
    function GetDisplayName: string; override;
    { A move (the collection editor's, MoveSection's, a drag's) restructures the strip. }
    procedure SetIndex(Value: Integer); override;
    { The strip's Images, which ImageIndex and ImageName index; nil outside a strip. }
    function OwnerImages: TCustomImageList;
    { Turn a pending ImageIndex into an ImageName once a list is there to look it up in. }
    procedure ResolveImageIndex;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
    { AWidth clamped by this section's own MinWidth / MaxWidth (the strip-wide floor when it
      has no MinWidth of its own). One place, so the setter, Assign, the inspector and the
      live drag can never disagree about a section's limits. }
    function ClampWidth(AWidth: Integer): Integer;
    { The strip this section belongs to; nil for a section outside one. }
    property HeaderControl: TTyCustomHeaderControl read GetHeader;
    { LCL's OriginalIndex: the index this section would have if nobody had ever dragged or
      moved one -- it follows inserts and deletes and ignores moves. Not streamed: a form
      read back starts with OriginalIndex = Index, as LCL's does. }
    property OriginalIndex: Integer read FOriginalIndex;
  published
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    { #428: this section shows a check box when the strip's CheckBoxes is on (VCL's
      HDF_CHECKBOX needs HDS_CHECKBOXES); Checked is its state and a change fires the strip's
      OnSectionCheck, as VCL's THeaderSection.Checked does. }
    property CheckBox: Boolean read FCheckBox write SetCheckBox default False;
    property Checked: Boolean read FChecked write SetChecked default False;
    { #427: the icon BY NAME, resolved against the strip's Images -- the durable key, so it
      survives a reorder of a list of ours; '' = none. Against a list without names it is
      inert and ImageIndex is the key. }
    property ImageName: string read FImageName write SetImageName;
    { #427: the icon BY POSITION -- a VIEW of ImageName: reading resolves the name to its slot;
      writing stores the name at that slot. Falls back to the last index written when nothing
      resolves. Streams only when a name cannot hold the choice. -1 = none. }
    property ImageIndex: Integer read GetImageIndex write SetImageIndex stored ImageIndexIsStored default -1;
    { #427: the icon before the caption (taLeftJustify) or after it (taRightJustify, Windows'
      HDF_BITMAP_ON_RIGHT) -- a READING side, like Alignment: mirrored, "before" is the right. }
    property ImageLayout: TLeftRight read FImageLayout write SetImageLayout default taLeftJustify;
    { Resize limits in logical px. Declared before Width so a form file reads them first and
      the Width after them is clamped by the limits it was saved with.
        MinWidth = 0  -> the strip-wide floor TyHeaderMinSectionWidth (16);
        MinWidth > 0  -> that value IS the floor, above or below 16 (a 12 px check-box column);
        MaxWidth = 0  -> no cap. LCL spells "no cap" 10000; a VCL form that left it at that
                         default writes nothing, which reads here as 0 -- the same meaning. }
    property MinWidth: Integer read FMinWidth write SetMinWidth default 0;
    property MaxWidth: Integer read FMaxWidth write SetMaxWidth default 0;
    property SortDirection: TTyHeaderSortDirection read FSortDirection write SetSortDirection default hsdNone;
    { #427: hsOwnerDraw hands the cell to the strip's OnDrawSection. }
    property Style: TTyHeaderSectionStyle read FStyle write SetStyle default hsText;
    property Text: TCaption read FText write SetText;
    { Hide a section without deleting it, so a "choose columns" menu can put it back with its
      width and sort state intact. A hidden section keeps its place in the index order and
      tiles zero-wide; it is never hit-tested, never painted, its boundary cannot be grabbed. }
    property Visible: Boolean read FVisible write SetVisible default True;
    { Logical px, clamped by MinWidth / MaxWidth. }
    property Width: Integer read FWidth write SetWidth default TyHeaderDefaultSectionWidth;
  end;

  TTyHeaderSectionClass = class of TTyHeaderSection;

  { The strip's sections, LCL's THeaderSections (comctrls.pp:4004). Its owner is the
    strip, which is what streams it, opens the collection editor on it and lets LCLTranslator
    find the form a caption belongs to. }
  TTyHeaderSections = class(TCollection)
  private
    FHeader: TTyCustomHeaderControl;
    function GetItem(AIndex: Integer): TTyHeaderSection;
    procedure SetItem(AIndex: Integer; AValue: TTyHeaderSection);
  protected
    function GetOwner: TPersistent; override;
    procedure Update(Item: TCollectionItem); override;
    procedure Notify(Item: TCollectionItem; Action: TCollectionNotification); override;
  public
    constructor Create(AHeader: TTyCustomHeaderControl;
      AItemClass: TTyHeaderSectionClass = nil);
    function Add: TTyHeaderSection;
    { A new section at AIndex (past the end appends), the others shifting right; their
      OriginalIndex shifts with them, as LCL's AddItem does. }
    function Insert(AIndex: Integer): TTyHeaderSection;
    property Items[AIndex: Integer]: TTyHeaderSection read GetItem write SetItem; default;
    property HeaderControl: TTyCustomHeaderControl read FHeader;
  end;

  { Which PHASE of a divider drag an OnSectionTrack call is reporting. Values named for
    LCL's TSectionTrackState (comctrls.pp:4021) so a `case AState of tsTrackBegin..`
    lifted out of a THeaderControl handler compiles here unedited. }
  TTyHeaderTrackState = (tsTrackBegin, tsTrackMove, tsTrackEnd);

  { Fired when a section body is clicked (not a resize). AIndex is the section.

    LCL passes the THeaderSection OBJECT (comctrls.pp:4025); the events here kept the
    index they had when a section was a record, and the object is one hop away:
    AHeader.Sections[AIndex]. The first argument IS typed
    though: it used to be a bare TObject, so a handler that wanted the strip had to cast
    the one thing the event was certain about. }
  TTyHeaderSectionEvent = procedure(AHeader: TTyCustomHeaderControl; AIndex: Integer) of object;
  { Fired ONCE, when a divider drag is released. AWidth is the settled logical width.
    LCL: TCustomSectionNotifyEvent (comctrls.pp:4025), whose handler reads Section.Width
    -- AWidth is that same number, handed over directly. }
  TTyHeaderResizeEvent = procedure(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer) of object;
  { Fired at EVERY phase of a divider drag. LCL: TCustomSectionTrackEvent
    (comctrls.pp:4022), which carries the phase for the same reason we now do.

    Without AState this event could report the width stream but not its ENDS, so the one
    job a continuous event exists for -- start a live preview when the drag opens, tear it
    down when it closes -- was not expressible: a handler saw a run of identical calls and
    had to guess which was the first and which the last. }
  TTyHeaderTrackEvent = procedure(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer;
    AState: TTyHeaderTrackState) of object;
  { #428: a dragged section is about to move from AFromIndex to AToIndex (the section it was
    dropped on); AAllowDrag arrives True and False keeps the order. VCL's TSectionDragEvent,
    with indexes for the section objects -- as everywhere in this control. }
  TTyHeaderSectionDragEvent = procedure(AHeader: TTyCustomHeaderControl;
    AFromIndex, AToIndex: Integer; var AAllowDrag: Boolean) of object;

  { #427: the application paints section Index into ARect on ACanvas -- the owner-draw shape
    every list-like control here shares (TTyDrawItemEvent in tyControls.ComboBox, whose comment
    says why the canvas is a parameter). It replaces the section's painting: background, check
    box, image, caption and sort mark. DefaultDrawSection paints the default into a rect, for a
    handler that wants it and something more. AState: odHotLight under the pointer, odFocused
    the keyboard's section of a focused strip, odSelected pressed, odChecked a shown check box
    that is checked, odDisabled. }
  TTyHeaderControlDrawSectionEvent = procedure(Sender: TObject; ACanvas: TCanvas; Index: Integer;
    ARect: TRect; AState: TOwnerDrawState) of object;
  { #427: the pre-paint hook. It runs after the section's background is painted and before its
    content (check box, image, caption, sort mark); leave DefaultDraw True and the control
    paints the content over what the handler drew, set it False and the handler's drawing is
    all there is. }
  TTyHeaderControlCustomDrawSectionEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    Index: Integer; ARect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean) of object;

  { #427/#428: the pieces one section cell is laid out into (device px), by the pure
    TyHeaderSectionLayout. An empty CheckBox / Image rect is a piece that is not there. }
  TTyHeaderSectionParts = record
    CheckBox: TRect;
    Image: TRect;
    Text: TRect;
    { With an image: True when the image and the caption fit side by side -- the caption is
      then placed exactly and drawn from its reading start; False when the caption had to give
      way and is drawn with an ellipsis in what is left. Without an image the caption keeps the
      section's Alignment, as it always did. }
    TextPlaced: Boolean;
  end;

  { The measurements TyHeaderSectionLayout lays a cell out with, device px. Zero CheckBox /
    Image = no such piece. }
  TTyHeaderPartMetrics = record
    PadL, PadR: Integer;          // caption insets from the cell's reading start / end
    Gutter: Integer;              // the sort mark's gutter at the reading end (0 = unsorted)
    CheckBox, CheckGap: Integer;  // the box's edge, and the gap after it
    Image, ImageGap: Integer;     // the icon's edge, and the gap between it and the caption
  end;

  { TTyHeaderControl — a standalone column-header strip.

    An ordered list of SECTIONS, each with a caption, a logical width, a caption
    alignment and a sort state. The strip draws each section (caption + the divider it
    shares with the next section + a sort-indicator triangle when sorted) and
    hover-highlights the section under the mouse.

    Interaction:
      * click a section body  -> toggles its sort (none->asc->desc->asc...) and
        fires OnSectionClick;
      * drag a section BOUNDARY (within the resize grip) -> resizes the section that
        boundary belongs to, using MouseCapture; OnSectionTrack reports every phase of
        the drag and OnSectionResize fires once, on release;
      * click a section's check box (CheckBoxes on, the section's CheckBox on) -> toggles
        its Checked and fires OnSectionCheck, and is not a sort click (#428);
      * with DragReorder, drag a section BODY past TyHeaderDragThreshold -> it moves to the
        section it is dropped on: OnSectionDrag may refuse, OnSectionEndDrag follows a move.

    MIRRORING: BiDiMode = bdRightToLeft lays the whole strip out right-to-left -- section 0
    against the right edge, captions aligned right, divider and sort triangle on each cell's
    other side, and the drag delta inverted. The HIT TEST mirrors with it, because paint and
    both hit tests read their rects out of the one pure function TyHeaderSectionRects; see
    its comment for why nothing here may compute an x of its own.

    Uses its own 'TyHeaderControl' typeKey for the strip background/border (GetStyleTypeKey
    overrides it); each section is drawn with the 'TyTreeHeaderSection' resolved style
    (+ :hover / :selected states) — NO new .tycss. All colours are theme-driven. }

  TTyCustomHeaderControl = class(TTyCustomControl)
  private
    FSections: TTyHeaderSections;
    FHotIndex: Integer;             // section under the mouse (-1 none)
    FKeyIndex: Integer;             // #143: the keyboard's section (-1 none yet)
    FResizing: Boolean;
    FResizeIndex: Integer;          // section whose shared edge is being dragged (its right, or its left when mirrored)
    FResizeStartX: Integer;         // device X where the drag began
    FResizeStartW: Integer;         // logical width of FResizeIndex at drag start
    FOnSectionClick: TTyHeaderSectionEvent;
    FOnSectionResize: TTyHeaderResizeEvent;
    FOnSectionTrack: TTyHeaderTrackEvent;
    { A15: the hover handler used to hard-assign crDefault, which silently threw away
      whatever Cursor the caller had set on the strip. Remember it instead. }
    FSavedCursor: TCursor;
    FCursorOverridden: Boolean;
    { #427: the icon source, and its change link (a list that changes repaints the strip). }
    FImages: TCustomImageList;
    FImagesLink: TChangeLink;
    FImagesWidth: Integer;
    FCheckBoxes: Boolean;           // #428
    FDragReorder: Boolean;          // #428
    { #428: the section the left button went down on (-1 none), and whether it went down on
      that section's check box. A press on a box is only ever a check, never a sort click or
      a drag. }
    FPressIndex: Integer;
    FPressOnCheck: Boolean;
    FDragging: Boolean;             // the press travelled past the threshold: a reorder drag
    { The press was called off before its release -- Escape, another button, a lost capture, the
      sections restructured under a drag -- so the left release still to come ends nothing and
      clicks nothing. Cleared by that release or by the next press. }
    FPressCancelled: Boolean;
    { Inside LCL's own left button-up, which lets go of the capture BEFORE it calls MouseUp: the
      CaptureChanged that comes of it is this release, not a capture taken away (#253). }
    FReleasing: Boolean;
    FDragStartX: Integer;
    FDropIndex: Integer;            // the section the drag is over (where FPressIndex would go)
    FOnSectionCheck: TTyHeaderSectionEvent;
    FOnSectionDrag: TTyHeaderSectionDragEvent;
    FOnSectionEndDrag: TNotifyEvent;
    FOnDrawSection: TTyHeaderControlDrawSectionEvent;
    FOnCustomDrawSection: TTyHeaderControlCustomDrawSectionEvent;
    procedure SetResizeCursor(AOn: Boolean);
    procedure ImagesChanged(Sender: TObject);
    procedure SetImages(AValue: TCustomImageList);
    procedure SetImagesWidth(AValue: Integer);
    procedure SetCheckBoxes(AValue: Boolean);
    function GetSectionChecked(AIndex: Integer): Boolean;
    procedure SetSectionChecked(AIndex: Integer; AValue: Boolean);
    function GetSectionCheckBox(AIndex: Integer): Boolean;
    procedure SetSectionCheckBox(AIndex: Integer; AValue: Boolean);
    function GetSectionImageIndex(AIndex: Integer): Integer;
    procedure SetSectionImageIndex(AIndex: Integer; AValue: Integer);
    function GetSectionImageName(AIndex: Integer): string;
    procedure SetSectionImageName(AIndex: Integer; const AValue: string);
    function GetSectionStyle(AIndex: Integer): TTyHeaderSectionStyle;
    procedure SetSectionStyle(AIndex: Integer; AValue: TTyHeaderSectionStyle);
    { Section AIndex shows a check box: CheckBoxes on, its CheckBox on, and it is shown. }
    function CheckBoxShown(AIndex: Integer): Boolean;
    { The item of Images section AIndex draws, or -1. }
    function DrawnImageIndex(AIndex: Integer): Integer;
    { The device-px measurements section AIndex is laid out with at APPI -- ONE function for
      the paint and the check-box hit test, so the box that answers a click is the box drawn. }
    function PartMetrics(AIndex, APPI: Integer): TTyHeaderPartMetrics;
    { The check box's click zone in client px: the cell from its reading start to just past
      the box, the full height. Empty when the section shows no box. }
    function CheckZoneRect(AIndex: Integer): TRect;
    { The section is painted by OnDrawSection (Style = hsOwnerDraw and a handler). }
    function OwnerDrawn(AIndex: Integer): Boolean;
    { The section is drawn hovered: under the pointer, or the keyboard's one of a focused strip
      while the pointer is over none. }
    function SectionHot(AIndex: Integer): Boolean;
    function SectionDrawState(AIndex: Integer): TOwnerDrawState;
    { Paint pieces of a section into P. ACell and AClip are painter-local; AClip is what the
      caption may not run past (the strip). }
    procedure PaintSectionBackground(P: TTyPainter; const ACell: TRect; AHot: Boolean);
    procedure PaintSectionContent(P: TTyPainter; AIndex: Integer; const ACell, AClip: TRect;
      AHot: Boolean);
    procedure PaintCheckBox(P: TTyPainter; const ABox: TRect; AChecked: Boolean);
    { The dividers and, while a reorder drag runs, its ghost and drop mark: what goes on top of
      every section, owner-drawn ones included. }
    procedure PaintStripChrome(P: TTyPainter; const R: TRect; const ARects: TTyHeaderRectArray);
    { Section AIndex painted into ARect of ACanvas by a painter of its own -- the background
      only when ABackground. }
    procedure PaintSectionOnCanvas(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect;
      APPI: Integer; AHot, ABackground: Boolean);
    { Forget a press: the drag it may have become, its capture, and the pressed look. }
    procedure EndPress;
    procedure ToggleChecked(AIndex: Integer);
    function GetSectionCount: Integer;
    { Section AIndex, or nil out of range: what the per-facet getters read, so a bad index
      answers the default instead of raising. }
    function SectionAt(AIndex: Integer): TTyHeaderSection;
    procedure SetSections(AValue: TTyHeaderSections);
    function GetSectionFromOriginalIndex(AOriginalIndex: Integer): TTyHeaderSection;
    function GetSectionText(AIndex: Integer): string;
    procedure SetSectionText(AIndex: Integer; const AValue: string);
    function GetSectionWidth(AIndex: Integer): Integer;
    procedure SetSectionWidth(AIndex: Integer; AValue: Integer);
    function GetSortDirection(AIndex: Integer): TTyHeaderSortDirection;
    procedure SetSortDirection(AIndex: Integer; AValue: TTyHeaderSortDirection);
    function GetSectionVisible(AIndex: Integer): Boolean;
    procedure SetSectionVisible(AIndex: Integer; AValue: Boolean);
    function GetSectionMinWidth(AIndex: Integer): Integer;
    procedure SetSectionMinWidth(AIndex: Integer; AValue: Integer);
    function GetSectionMaxWidth(AIndex: Integer): Integer;
    procedure SetSectionMaxWidth(AIndex: Integer; AValue: Integer);
    { AWidth clamped by section AIndex's own limits (TTyHeaderSection.ClampWidth). }
    function ClampSectionWidth(AIndex, AWidth: Integer): Integer;
    { A section's property changed, or the collection ended an update: repaint. }
    procedure SectionsChanged(AItem: TTyHeaderSection);
    { Sections came, went or moved -- a real change of structure, never a property edit or a
      BeginUpdate/EndUpdate around one. A press or a drag in flight is called off. }
    procedure SectionsRestructured;
    { Call off the press in flight -- and a drag or a divider resize it became -- so that its
      release, if it ever comes, is no click and no drop. }
    procedure CancelPress;
    procedure WMLButtonUp(var Message: TLMLButtonUp); message LM_LBUTTONUP;
    { Device-px widths (scaled) — what the pure geometry actually tiles. }
    function DeviceWidths: TIntegerDynArray;
    function GetEffectiveSectionWidth(AIndex: Integer): Integer;
  protected
    { #114: what AutoSize asks for -- see the body. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    function GetStyleTypeKey: string; override;   // 'TyHeaderControl' — its own key: a standalone header control is not the tree's header band
    { LCL's seam (comctrls.pp:4063): the collection the strip keeps its sections in. A
      descendant that wants its own section class returns TTyHeaderSections.Create(Self,
      TMySection). }
    function CreateSections: TTyHeaderSections; virtual;
    { The three event seams, as protected virtuals — LCL's SectionClick / SectionResize /
      SectionTrack (comctrls.pp:4066-4068). Every fire site in this control goes through
      them, so a descendant can react without stealing the application's event slot (the
      published property stays the app's) and the phase/width bookkeeping lives in exactly
      one place per event instead of at each mouse handler. }
    procedure SectionClick(AIndex: Integer); virtual;
    procedure SectionResize(AIndex: Integer); virtual;
    procedure SectionTrack(AIndex: Integer; AState: TTyHeaderTrackState); virtual;
    { #428: VCL's SectionCheck / SectionDrag / SectionEndDrag seams. SectionDrag answers
      whether the move may happen (OnSectionDrag's AAllowDrag). }
    procedure SectionCheck(AIndex: Integer); virtual;
    function SectionDrag(AFromIndex, AToIndex: Integer): Boolean; virtual;
    procedure SectionEndDrag; virtual;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    { #253, as the tree and the list do: the capture taken away with the button down -- a modal
      dialog, another application, a system drag -- ends the press. A reorder drag is dropped
      where it started, a divider resize keeps the width it reached and is closed (tsTrackEnd,
      then OnSectionResize), and the release that may come later is no click. }
    procedure CaptureChanged; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    { #143: Left and Right move to the next section shown on that side (mirrored too), Home
      and End to the first and the last; the section is drawn hovered. Space clicks it, as a
      click on it does: its sort turns, and OnSectionClick. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { #428: move section AFromIndex to AToIndex, the others shifting to make room -- what a
      reorder drag does on the drop (VCL: Section.Index := ToSection.Index). Fires nothing. }
    procedure MoveSection(AFromIndex, AToIndex: Integer);
    { #427: paint section AIndex's default look -- background, check box, image, caption, sort
      mark -- into ARect of ACanvas: for an OnDrawSection handler that wants the default and
      something on top. AState picks the hover look (odHotLight or odFocused). }
    procedure DefaultDrawSection(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect;
      AState: TOwnerDrawState);
    { #428: section AIndex's check box in client px; empty when it shows none. }
    function SectionCheckBoxRect(AIndex: Integer): TRect;
    { Append a section; returns its index. }
    function AddSection(const AText: string; AWidth: Integer = TyHeaderDefaultSectionWidth): Integer;
    { Insert a section BEFORE AIndex, shifting the rest right; returns the index it landed
      at. AIndex past the end appends (so InsertSection(SectionCount, ...) == AddSection).
      LCL's THeaderSections has Insert (comctrls.pp:4016) and we had only append, so adding
      a column anywhere but the end meant appending it and then shuffling every caption,
      width and sort state down by hand. }
    function InsertSection(AIndex: Integer; const AText: string;
      AWidth: Integer = TyHeaderDefaultSectionWidth): Integer;
    procedure DeleteSection(AIndex: Integer);
    procedure ClearSections;
    { Cycle a section's sort: none -> asc -> desc -> asc. Clears every OTHER
      section's sort (single-sort strip). Fires nothing; call from your handler. }
    procedure ToggleSort(AIndex: Integer);
    { The device grip half-width at the control's PPI, for tests/hit visualisation. }
    function ScaledGrip: Integer;
    property SectionCount: Integer read GetSectionCount;
    { LCL's SectionFromOriginalIndex: the section whose OriginalIndex is AOriginalIndex, nil
      when none -- how a handler finds "the column that started third" after drags. }
    property SectionFromOriginalIndex[AOriginalIndex: Integer]: TTyHeaderSection
      read GetSectionFromOriginalIndex;
    { The sections (4.0: a collection, LCL's THeaderSections; was an indexed record). Sections[i]
      is section i. Assigning copies the other collection's sections. }
    property Sections: TTyHeaderSections read FSections write SetSections;
    { Per-facet accessors, reading and writing through Sections[AIndex]. Out of range they read
      the default and write nothing. }
    property SectionText[AIndex: Integer]: string read GetSectionText write SetSectionText;
    { The width you SET. Note it is not always the width you SEE: the last section
      absorbs any leftover client width so the strip spans the full control (LCL leaves
      the remainder bare instead). That is deliberate, but it used to be invisible --
      you set 100, 250 got painted, and reading it back said 100, so code that laid
      anything out against this value (a grid under the header, a total-width sum) was
      quietly wrong about the last column and only the last column. Read
      EffectiveSectionWidth when you need the painted number. }
    property SectionWidth[AIndex: Integer]: Integer read GetSectionWidth write SetSectionWidth;
    { The width actually PAINTED, in logical px -- equal to SectionWidth for every
      section except the last, which may be wider. Read-only: it is a consequence of
      the layout, not an input to it. }
    property EffectiveSectionWidth[AIndex: Integer]: Integer read GetEffectiveSectionWidth;
    { Per-facet accessors for the three record fields a "choose columns" / pinned-column UI
      actually drives, so the read-modify-write-the-whole-record dance is not the only way. }
    property SectionVisible[AIndex: Integer]: Boolean read GetSectionVisible write SetSectionVisible;
    property SectionMinWidth[AIndex: Integer]: Integer read GetSectionMinWidth write SetSectionMinWidth;
    property SectionMaxWidth[AIndex: Integer]: Integer read GetSectionMaxWidth write SetSectionMaxWidth;
    property Sort[AIndex: Integer]: TTyHeaderSortDirection read GetSortDirection write SetSortDirection;
    { #428: per-facet accessors for the check box. Writing SectionChecked fires OnSectionCheck
      when the state changes, as VCL's THeaderSection.Checked does -- and so does writing a
      whole record that changes it. }
    property SectionCheckBox[AIndex: Integer]: Boolean read GetSectionCheckBox write SetSectionCheckBox;
    property SectionChecked[AIndex: Integer]: Boolean read GetSectionChecked write SetSectionChecked;
    { #427: the icon, the 4.0 way: the NAME is kept, the index is a view of it. Reading
      SectionImageIndex answers the name's position in Images when the list knows it, else the
      index last written; writing it stores the name at that position too (none on a list
      without names). Writing SectionImageName clears the index: a name the list lacks shows
      no icon. }
    property SectionImageIndex[AIndex: Integer]: Integer read GetSectionImageIndex write SetSectionImageIndex;
    property SectionImageName[AIndex: Integer]: string read GetSectionImageName write SetSectionImageName;
    property SectionStyle[AIndex: Integer]: TTyHeaderSectionStyle read GetSectionStyle write SetSectionStyle;
    { #427: the section icons' source, any TCustomImageList: one of ours (a TTyVirtualImageList
      renders at the size asked and carries names) or a stock LCL list. Icon-font glyphs take
      the caption's colour; images keep their own unless the list tints them. LCL's
      THeaderControl.Images. }
    property Images: TCustomImageList read FImages write SetImages;
    { #427: the icon edge in logical px; 0 (the default) follows --headercontrol-icon-size
      (16). LCL's ImagesWidth picks a resolution of a multi-resolution list; ours asks for a
      size, as TTyTabStrip.ImagesWidth does. }
    property ImagesWidth: Integer read FImagesWidth write SetImagesWidth default 0;
    { #428: sections whose CheckBox is on show a check box. VCL's CheckBoxes. }
    property CheckBoxes: Boolean read FCheckBoxes write SetCheckBoxes default False;
    { #428: sections can be dragged to a new place. VCL's and LCL's DragReorder. }
    property DragReorder: Boolean read FDragReorder write FDragReorder default False;
    // Declared True to match the constructor, so a host's TabStop=False opt-out streams.
    property TabStop default True;
    property OnSectionClick: TTyHeaderSectionEvent read FOnSectionClick write FOnSectionClick;
    { Fires ONCE, when the drag is released, with the settled width. It used to fire on
      every mouse-move pixel as well, so a handler that did anything real (re-query, relayout
      a grid, save a setting) ran hundreds of times per drag. LCL splits the two the same
      way: OnSectionTrack is the continuous one, OnSectionResize the final one. }
    property OnSectionResize: TTyHeaderResizeEvent read FOnSectionResize write FOnSectionResize;
    { Fires through a whole divider drag -- once at tsTrackBegin when it is grabbed, once
      per width-changing move at tsTrackMove, once at tsTrackEnd when it is released (just
      before OnSectionResize). AState is what makes a live preview possible: set it up on
      Begin, redraw it on Move, tear it down on End. }
    property OnSectionTrack: TTyHeaderTrackEvent read FOnSectionTrack write FOnSectionTrack;
    { #428: a section's Checked changed -- by a click on its box, Space, or code. }
    property OnSectionCheck: TTyHeaderSectionEvent read FOnSectionCheck write FOnSectionCheck;
    { #428: a reorder drag was dropped on another section; refuse with AAllowDrag := False. }
    property OnSectionDrag: TTyHeaderSectionDragEvent read FOnSectionDrag write FOnSectionDrag;
    { #428: a reorder drag moved a section (after the move). }
    property OnSectionEndDrag: TNotifyEvent read FOnSectionEndDrag write FOnSectionEndDrag;
    { #427: paints the sections whose Style is hsOwnerDraw; see the event type. A section
      marked hsOwnerDraw with no handler is painted the default way. }
    property OnDrawSection: TTyHeaderControlDrawSectionEvent read FOnDrawSection write FOnDrawSection;
    { #427: runs for every other section between its background and its content; see the
      event type. }
    property OnCustomDrawSection: TTyHeaderControlCustomDrawSectionEvent read FOnCustomDrawSection
      write FOnCustomDrawSection;
  end;

  { TTyHeaderControl publishes TTyCustomHeaderControl's properties; everything lives in TTyCustomHeaderControl. }
  TTyHeaderControl = class(TTyCustomHeaderControl)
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
    property OnSectionClick;
    property OnSectionResize;
    property OnSectionTrack;
    property Sections;
    property Images;
    property ImagesWidth;
    property CheckBoxes;
    property DragReorder;
    property OnSectionCheck;
    property OnSectionDrag;
    property OnSectionEndDrag;
    property OnDrawSection;
    property OnCustomDrawSection;
    property Align;
    { Every sibling in this family publishes Anchors (TTyTreeView, TTyListView) and the strip
      did not, so the one layout a header strip most obviously wants -- pinned left+right+top
      at a fixed height, over a list that is NOT align-docked -- could be written in code and
      not in the designer, and never streamed to the .lfm. THeaderControl publishes it
      (comctrls.pp:4122). }
    property Anchors;
  end;

{ ── PURE, headless-tested geometry (all in DEVICE pixels) ──────────────────── }

{ ARightToLeft mirrors the section ORDER: index 0 sits against AClient's right edge and the
  strip runs leftward. It is threaded through the two hit-test functions below rather than
  applied by their callers, and that is the whole design: paint, section-at-x, resize-edge-at-x
  and EffectiveSectionWidth all get their x out of THIS function, so a mirrored strip cannot
  answer a click on the side it no longer paints. Anything that computed an x of its own would
  be a second tiling, and a second tiling is the defect (plans/2026-08-04-rtl-mirroring-scope.md
  §5). The flag defaults to False so every existing caller keeps today's geometry exactly. }

{ Tile AWidths left-to-right across AClient, each section AWidths[i] wide. The LAST
  section absorbs the remainder when the widths under-fill AClient (so the strip
  always spans the full client), but keeps its OWN width when the widths already
  meet or overrun it. Every returned rect has the client's top/bottom.
  ARightToLeft reflects the finished tiling about AClient's vertical centre. }
function TyHeaderSectionRects(const AWidths: array of Integer; const AClient: TRect;
  ARightToLeft: Boolean = False): TTyHeaderRectArray;

{ Index of the section whose horizontal span contains device X (client-relative), or -1
  when X falls outside every section. Spans are half-open [Left, Right), so an INTERIOR
  boundary belongs to the section it is the LEFT edge of -- physically the one to its right,
  in either direction (which is the later section reading rightward and the earlier one when
  mirrored). Only the strip's own OUTER edge is special-cased, to the section against it. }
function TyHeaderSectionAtX(const AWidths: array of Integer; const AClient: TRect; X: Integer;
  ARightToLeft: Boolean = False): Integer;

{ Index of the section boundary being grabbed when the mouse is within AGrip device px of an
  INTERIOR boundary — the edge each section shares with its successor, which is its right in
  a left-to-right strip and its left in a mirrored one. The strip's outer edge is the control
  edge and is never a boundary. Returns the resized section's index, or -1 when no boundary is
  within the grip. The nearest boundary wins on overlap. }
function TyHeaderResizeEdgeAtX(const AWidths: array of Integer; const AClient: TRect; X, AGrip: Integer;
  ARightToLeft: Boolean = False): Integer;

{ The three points of the sort-indicator triangle, centered in a small square zone at the
  reading END of ACellRect (before the divider) — the right in a left-to-right strip, the
  left when ARightToLeft. Up for ascending, down for descending.
  ASizeDev is the triangle's width in device px. Device pixels. }
function TyHeaderSortTriangle(const ACellRect: TRect; ADir: TTyHeaderSortDirection; ASizeDev: Integer;
  ARightToLeft: Boolean = False): TTyHeaderTriangle;

{ #427/#428. Lay one section cell out: the check box at the cell's reading start, then the
  icon and the caption -- the two as ONE group placed by AAlignment, the icon before the
  caption or after it (AImageAfter), as Windows places HDF_IMAGE with HDF_LEFT / HDF_RIGHT /
  HDF_CENTER -- and the sort gutter at the reading end. ATextWidth is the caption's measured
  width. When the group does not fit it starts at the slot's reading start and the caption
  gives way (TextPlaced False). An icon with no room at all is left out. Without an icon the
  caption slot is exactly the one the strip always drew into.
  ARightToLeft reflects the finished layout inside ACell -- the paint and the check-box hit
  test both take their rects from here, so a mirrored box cannot answer on the other side. }
function TyHeaderSectionLayout(const ACell: TRect; const AMetrics: TTyHeaderPartMetrics;
  ATextWidth: Integer; AAlignment: TAlignment; AImageAfter: Boolean;
  ARightToLeft: Boolean = False): TTyHeaderSectionParts;

{ #428. The section a reorder drag at device X is over: the section under X, else -- off the
  strip -- the shown section at the end X left by (the first on the reading-start side, the
  last on the other). -1 when no section is shown. Same tiling as the paint. }
function TyHeaderDropIndexAtX(const AWidths: array of Integer; const AClient: TRect; X: Integer;
  ARightToLeft: Boolean = False): Integer;

implementation

uses
  LCLIntf, tyControls.ImageDraw;

type
  { A section whose painting waits for the canvas pass after EndPaint: an owner-drawn one
    (Owner) or one with a custom-draw handler. R is painter-local. }
  TTyHeaderDeferredSection = record
    Index: Integer;
    R: TRect;
    State: TOwnerDrawState;
    Hot: Boolean;
    Owner: Boolean;
  end;

{ ---- pure geometry ---- }

function TyHeaderSectionRects(const AWidths: array of Integer; const AClient: TRect;
  ARightToLeft: Boolean = False): TTyHeaderRectArray;
var
  i, n, x, w, sum, clientW, absorber: Integer;
begin
  n := Length(AWidths);
  SetLength(Result, n);
  if n = 0 then Exit;
  clientW := AClient.Right - AClient.Left;
  sum := 0;
  absorber := -1;
  for i := 0 to n - 1 do
  begin
    w := AWidths[i];
    if w < 0 then w := 0;
    Inc(sum, w);
    { The remainder goes to the last section that HAS a width. A zero-width entry is how a
      hidden section is spelled (see TTyHeaderSection.Visible), and handing the leftover to
      one would have made it the widest thing on the strip -- a section the user just hid,
      reappearing as the full remaining width. }
    if w > 0 then absorber := i;
  end;
  x := AClient.Left;
  for i := 0 to n - 1 do
  begin
    w := AWidths[i];
    if w < 0 then w := 0;
    // The absorbing section takes any remainder so the strip always fills the client,
    // but never SHRINKS below its own width (a wider-than-client set just overruns).
    if (i = absorber) and (sum < clientW) then
      w := clientW - (x - AClient.Left);
    Result[i] := Rect(x, AClient.Top, x + w, AClient.Bottom);
    Inc(x, w);
  end;
  { Mirroring is a REFLECTION of the finished tiling, not a second tiling run backwards from
    AClient.Right. That is deliberate and it is what makes the rest of this unit safe: the
    absorber, the zero-width hidden sections and the overrun case are all decided once, above,
    and reflecting cannot round any of them differently. A reverse accumulation would be a
    second copy of those three rules, and the first time one of them changed only one copy
    would be edited. LCL's own five-liner does the arithmetic (controls.pp:2966) so nobody
    here writes the off-by-one that shows up as a hairline seam and nowhere else. }
  if ARightToLeft then
    for i := 0 to n - 1 do
      Result[i] := BidiFlipRect(Result[i], AClient, True);
end;

function TyHeaderSectionAtX(const AWidths: array of Integer; const AClient: TRect; X: Integer;
  ARightToLeft: Boolean = False): Integer;
var
  rects: TTyHeaderRectArray;
  i, outer: Integer;
begin
  Result := -1;
  { The SAME tiling the paint uses, mirrored the same way. Nothing below computes an x --
    it only reads the rects back -- which is why a mirrored strip cannot answer a click on
    the side it stopped painting. }
  rects := TyHeaderSectionRects(AWidths, AClient, ARightToLeft);
  for i := 0 to High(rects) do
    // Half-open [Left, Right): every interior boundary is claimed by exactly one section,
    // in either direction. The one x this leaves unclaimed is the strip's outer edge, below.
    if (X >= rects[i].Left) and (X < rects[i].Right) then
      Exit(i);
  { The strip's own outer edge still counts as the section against it, so the rightmost
    column is not one pixel short of its border. WHICH index that is follows the tiling
    direction -- the last when sections run rightward, the first when they run leftward --
    and it is chosen here rather than searched for, because with a hidden trailing section
    two rects can share the same edge and "search" would have to break the tie. }
  if Length(rects) > 0 then
  begin
    if ARightToLeft then outer := 0 else outer := High(rects);
    if X = rects[outer].Right then Result := outer;
  end;
end;

function TyHeaderResizeEdgeAtX(const AWidths: array of Integer; const AClient: TRect; X, AGrip: Integer;
  ARightToLeft: Boolean = False): Integer;
var
  rects: TTyHeaderRectArray;
  i, edge, dist, best, bestDist, lastVisible: Integer;
begin
  Result := -1;
  if AGrip < 0 then AGrip := 0;
  rects := TyHeaderSectionRects(AWidths, AClient, ARightToLeft);
  best := -1;
  bestDist := MaxInt;
  { The last section with a width. Everything past it is hidden, so ITS right edge is the
    control edge -- the boundary that is not a boundary. }
  lastVisible := -1;
  for i := 0 to High(AWidths) do
    if AWidths[i] > 0 then lastVisible := i;
  // Interior boundaries only: the edge each of sections 0..n-2 shares with its SUCCESSOR.
  // The last one's outer edge is the control edge and is not a resizable boundary.
  for i := 0 to High(rects) - 1 do
  begin
    { A zero-width (hidden) section has no grabbable edge of its own -- its "boundary" sits
      exactly on its neighbour's, and dragging it would resize something invisible. }
    if (AWidths[i] <= 0) or (i >= lastVisible) then Continue;
    { Which SIDE of the rect that shared edge is on is the whole of the mirroring here: the
      successor sits to the right in a left-to-right strip and to the left in a mirrored one.
      Read off the rect the tiling produced, never recomputed -- so the grip is always on the
      divider the user can see, rather than on a boundary the paint stopped drawing. }
    if ARightToLeft then edge := rects[i].Left
    else edge := rects[i].Right;
    dist := Abs(X - edge);
    if (dist <= AGrip) and (dist < bestDist) then
    begin
      bestDist := dist;
      best := i;
    end;
  end;
  Result := best;
end;

function TyHeaderSortTriangle(const ACellRect: TRect; ADir: TTyHeaderSortDirection; ASizeDev: Integer;
  ARightToLeft: Boolean = False): TTyHeaderTriangle;
var
  zone, half, cx, cy, margin: Integer;
begin
  zone := ASizeDev;
  if zone < 4 then zone := 4;
  if Odd(zone) then Dec(zone);       // even -> the apex lands on a pixel
  half := zone div 2;
  { Centre the glyph in a gutter at the cell's reading END, one glyph-width in from that
    edge, vertically centred. Mirroring reflects the CENTRE and nothing else: the three
    points are symmetric about cx, so a reflected triangle is the same triangle at a
    reflected centre -- same width, same apex parity, and the up/down sense of the sort
    left alone, which is a direction of ORDER and not of reading. }
  margin := zone;
  if ARightToLeft then cx := ACellRect.Left + margin
  else cx := ACellRect.Right - margin;
  cy := (ACellRect.Top + ACellRect.Bottom) div 2;
  if ADir = hsdDescending then
  begin
    // Down-pointing: base across the top, apex at bottom-centre.
    Result[0] := Point(cx - half, cy - half div 2);
    Result[1] := Point(cx + half, cy - half div 2);
    Result[2] := Point(cx,        cy + half div 2 + half);
  end
  else
  begin
    // Up-pointing (ascending, and the fallback for hsdNone though callers gate on it).
    Result[0] := Point(cx - half, cy + half div 2 + half);
    Result[1] := Point(cx + half, cy + half div 2 + half);
    Result[2] := Point(cx,        cy - half div 2);
  end;
end;

function TyHeaderSectionLayout(const ACell: TRect; const AMetrics: TTyHeaderPartMetrics;
  ATextWidth: Integer; AAlignment: TAlignment; AImageAfter: Boolean;
  ARightToLeft: Boolean): TTyHeaderSectionParts;
var
  h, x0, x1, sz, top, imgW, groupW, gx, ix: Integer;
begin
  Result := Default(TTyHeaderSectionParts);
  h := ACell.Bottom - ACell.Top;
  { Laid out reading rightward, then reflected once at the end -- the same rule as the
    tiling: one layout, never a second one written backwards. }
  x0 := ACell.Left + AMetrics.PadL;
  x1 := ACell.Right - AMetrics.PadR - AMetrics.Gutter;
  if AMetrics.CheckBox > 0 then
  begin
    sz := AMetrics.CheckBox;
    if sz > h then sz := h;
    top := ACell.Top + (h - sz) div 2;
    Result.CheckBox := Rect(x0, top, x0 + sz, top + sz);
    x0 := x0 + sz + AMetrics.CheckGap;
  end;
  imgW := AMetrics.Image;
  if imgW > h then imgW := h;
  if x1 - x0 < imgW then imgW := 0;      // no room for the icon: leave it out
  if imgW <= 0 then
    Result.Text := Rect(x0, ACell.Top, x1, ACell.Bottom)
  else
  begin
    if ATextWidth > 0 then groupW := imgW + AMetrics.ImageGap + ATextWidth
    else groupW := imgW;
    Result.TextPlaced := groupW <= x1 - x0;
    gx := x0;
    if Result.TextPlaced then
      case AAlignment of
        taRightJustify: gx := x1 - groupW;
        taCenter:       gx := x0 + (x1 - x0 - groupW) div 2;
      end;
    top := ACell.Top + (h - imgW) div 2;
    if not AImageAfter then
    begin
      Result.Image := Rect(gx, top, gx + imgW, top + imgW);
      Result.Text := Rect(gx + imgW + AMetrics.ImageGap, ACell.Top, x1, ACell.Bottom);
    end
    else
    begin
      { After the caption: right behind it when the two fit, else pinned to the slot's end
        with the caption giving way in front of it. }
      if Result.TextPlaced then ix := gx + groupW - imgW
      else ix := x1 - imgW;
      Result.Image := Rect(ix, top, ix + imgW, top + imgW);
      Result.Text := Rect(gx, ACell.Top, ix - AMetrics.ImageGap, ACell.Bottom);
    end;
  end;
  if Result.Text.Right < Result.Text.Left then Result.Text.Right := Result.Text.Left;
  if ARightToLeft then
  begin
    if not IsRectEmpty(Result.CheckBox) then
      Result.CheckBox := BidiFlipRect(Result.CheckBox, ACell, True);
    if not IsRectEmpty(Result.Image) then
      Result.Image := BidiFlipRect(Result.Image, ACell, True);
    Result.Text := BidiFlipRect(Result.Text, ACell, True);
  end;
end;

function TyHeaderDropIndexAtX(const AWidths: array of Integer; const AClient: TRect; X: Integer;
  ARightToLeft: Boolean): Integer;
var
  i, first, last: Integer;
  onLeft: Boolean;
begin
  Result := TyHeaderSectionAtX(AWidths, AClient, X, ARightToLeft);
  if Result >= 0 then Exit;
  first := -1;
  last := -1;
  for i := 0 to High(AWidths) do
    if AWidths[i] > 0 then
    begin
      if first < 0 then first := i;
      last := i;
    end;
  if first < 0 then Exit;
  { Off the strip, which is one contiguous run: X is past one of its two physical ends. The
    left end is the reading start reading rightward and the reading end when mirrored. }
  onLeft := X < (AClient.Left + AClient.Right) div 2;
  if onLeft <> ARightToLeft then Result := first else Result := last;
end;

{ ---- TTyHeaderSection ---- }

constructor TTyHeaderSection.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FWidth := TyHeaderDefaultSectionWidth;
  FAlignment := taLeftJustify;
  FImageLayout := taLeftJustify;
  FVisible := True;
  FImageIndex := -1;
  { Added at the end -- by TCollection.Add, which is also how a form file adds one -- it would
    have this index if nothing had ever moved. Insert re-stamps it (TTyHeaderSections.Insert). }
  if ACollection <> nil then FOriginalIndex := ACollection.Count - 1;
end;

function TTyHeaderSection.GetHeader: TTyCustomHeaderControl;
begin
  Result := nil;
  if Collection is TTyHeaderSections then Result := TTyHeaderSections(Collection).FHeader;
end;

procedure TTyHeaderSection.SetIndex(Value: Integer);
var
  was: Integer;
  h: TTyCustomHeaderControl;
begin
  was := Index;
  inherited SetIndex(Value);
  h := GetHeader;
  if (Index <> was) and (h <> nil) then h.SectionsRestructured;
end;

function TTyHeaderSection.GetDisplayName: string;
begin
  { The caption names the item in the collection editor, as LCL's does. }
  if FText <> '' then Result := FText else Result := inherited GetDisplayName;
end;

procedure TTyHeaderSection.Assign(ASource: TPersistent);
var
  src: TTyHeaderSection;
begin
  if ASource = Self then Exit;   // `Sections[i] := Sections[i]` (the 3.x record idiom) is a no-op
  if ASource is TTyHeaderSection then
  begin
    src := TTyHeaderSection(ASource);
    if Collection <> nil then Collection.BeginUpdate;
    try
      { Limits before the width, so the width is clamped by the limits it comes with. }
      FMinWidth := src.FMinWidth;
      FMaxWidth := src.FMaxWidth;
      Width := src.FWidth;
      Text := src.FText;
      Alignment := src.FAlignment;
      SortDirection := src.FSortDirection;
      Visible := src.FVisible;
      FImageName := src.FImageName;
      FImageIndex := src.FImageIndex;
      FImageIndexPending := src.FImageIndexPending;
      ImageLayout := src.FImageLayout;
      CheckBox := src.FCheckBox;
      Style := src.FStyle;
      Checked := src.FChecked;    // last: it may tell the strip's OnSectionCheck
      Changed(False);
    finally
      if Collection <> nil then Collection.EndUpdate;
    end;
  end
  else
    inherited Assign(ASource);
end;

function TTyHeaderSection.ClampWidth(AWidth: Integer): Integer;
var
  lo: Integer;
begin
  Result := AWidth;
  lo := FMinWidth;
  { No MinWidth of its own -> the strip-wide floor. An explicit MinWidth replaces that floor
    outright rather than being raised to meet it: a 12px checkbox column is the whole reason
    the property exists, and clamping it back up to 16 would make it inexpressible again. }
  if lo <= 0 then lo := TyHeaderMinSectionWidth;
  if lo < 1 then lo := 1;
  if (FMaxWidth > 0) and (Result > FMaxWidth) then Result := FMaxWidth;
  // Floor last, so a MinWidth above MaxWidth resolves to MinWidth (LCL's CheckConstraints
  // order too) rather than silently pinning the section at a width it declared too small.
  if Result < lo then Result := lo;
end;

procedure TTyHeaderSection.SetText(const AValue: TCaption);
begin
  if FText = AValue then Exit;
  FText := AValue;
  Changed(False);
end;

procedure TTyHeaderSection.SetWidth(AValue: Integer);
begin
  AValue := ClampWidth(AValue);
  if FWidth = AValue then Exit;
  FWidth := AValue;
  Changed(False);
end;

procedure TTyHeaderSection.SetMinWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FMinWidth = AValue then Exit;
  FMinWidth := AValue;
  // Re-apply to the current width: a floor raised past it must take effect now, not at the
  // next drag -- otherwise the section sits below its own declared minimum.
  FWidth := ClampWidth(FWidth);
  Changed(False);
end;

procedure TTyHeaderSection.SetMaxWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FMaxWidth = AValue then Exit;
  FMaxWidth := AValue;
  FWidth := ClampWidth(FWidth);
  Changed(False);
end;

procedure TTyHeaderSection.SetAlignment(AValue: TAlignment);
begin
  if FAlignment = AValue then Exit;
  FAlignment := AValue;
  Changed(False);
end;

procedure TTyHeaderSection.SetSortDirection(AValue: TTyHeaderSortDirection);
begin
  if FSortDirection = AValue then Exit;
  FSortDirection := AValue;
  Changed(False);
end;

procedure TTyHeaderSection.SetVisible(AValue: Boolean);
var
  h: TTyCustomHeaderControl;
begin
  if FVisible = AValue then Exit;
  FVisible := AValue;
  { A hidden section can no longer be the hot one -- otherwise the highlight would sit on a
    cell that is not there, and MouseLeave is the only thing that would ever clear it. }
  h := GetHeader;
  if (not AValue) and (h <> nil) and (h.FHotIndex = Index) then h.FHotIndex := -1;
  Changed(False);
end;

function TTyHeaderSection.OwnerImages: TCustomImageList;
var
  h: TTyCustomHeaderControl;
begin
  h := GetHeader;
  if h <> nil then Result := h.FImages else Result := nil;
end;

function TTyHeaderSection.GetImageIndex: Integer;
var
  n: Integer;
begin
  { DERIVED from the name whenever the list knows it, else the index last written -- the rule
    TTyColumn.ImageIndex and TTyImageRef follow, so "set the name, read the index" and "set
    the index, read the name" agree. }
  if FImageName <> '' then
  begin
    n := TyImageIndexOfName(OwnerImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyHeaderSection.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;   // one "no icon" value, not a range of them
  FImageIndex := AValue;
  { Marked first: the request stands whether or not the strip has a list yet -- a form file
    sets ImageIndex before its Images reference is fixed up, and the strip's SetImages turns
    every pending index into a name. }
  FImageIndexPending := True;
  ResolveImageIndex;
  Changed(False);
end;

procedure TTyHeaderSection.ResolveImageIndex;
begin
  if not FImageIndexPending then Exit;    // nothing outstanding: never touch a set ImageName
  if OwnerImages = nil then Exit;         // no list yet; SetImages retries every section
  FImageIndexPending := False;
  { The name at that position becomes the durable key -- '' on a list without names, and the
    index keeps drawing. }
  if FImageIndex < 0 then FImageName := ''
  else FImageName := TyImageNameOfIndex(OwnerImages, FImageIndex);
end;

procedure TTyHeaderSection.SetImageName(const AValue: string);
begin
  { A written name is the whole truth: it supersedes the index written before it, so a name
    the list lacks shows no icon rather than whatever the old index pointed at. }
  FImageIndexPending := False;
  if (FImageName = AValue) and (FImageIndex = -1) then Exit;
  FImageName := AValue;
  FImageIndex := -1;
  Changed(False);
end;

function TTyHeaderSection.ImageIndexIsStored: Boolean;
begin
  // The NAME is the durable state; the index streams only as the fallback a name cannot hold
  // (a list without names, or index-only use) -- a stale index would clobber the name.
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

procedure TTyHeaderSection.SetImageLayout(AValue: TLeftRight);
begin
  if FImageLayout = AValue then Exit;
  FImageLayout := AValue;
  Changed(False);
end;

procedure TTyHeaderSection.SetCheckBox(AValue: Boolean);
begin
  if FCheckBox = AValue then Exit;
  FCheckBox := AValue;
  Changed(False);
end;

procedure TTyHeaderSection.SetChecked(AValue: Boolean);
var
  h: TTyCustomHeaderControl;
begin
  if FChecked = AValue then Exit;
  FChecked := AValue;
  Changed(False);
  { #428: every change is reported, whichever way it came (VCL's SetChecked) -- but not one a
    form file makes while it is being read. }
  h := GetHeader;
  if (h <> nil) and not (csLoading in h.ComponentState) then h.SectionCheck(Index);
end;

procedure TTyHeaderSection.SetStyle(AValue: TTyHeaderSectionStyle);
begin
  if FStyle = AValue then Exit;
  FStyle := AValue;
  Changed(False);
end;

{ ---- TTyHeaderSections ---- }

constructor TTyHeaderSections.Create(AHeader: TTyCustomHeaderControl;
  AItemClass: TTyHeaderSectionClass);
begin
  if AItemClass = nil then AItemClass := TTyHeaderSection;
  inherited Create(AItemClass);
  FHeader := AHeader;
end;

function TTyHeaderSections.GetItem(AIndex: Integer): TTyHeaderSection;
begin
  Result := TTyHeaderSection(inherited Items[AIndex]);
end;

procedure TTyHeaderSections.SetItem(AIndex: Integer; AValue: TTyHeaderSection);
begin
  inherited Items[AIndex] := AValue;   // Assign
end;

function TTyHeaderSections.GetOwner: TPersistent;
begin
  Result := FHeader;
end;

function TTyHeaderSections.Add: TTyHeaderSection;
begin
  Result := TTyHeaderSection(inherited Add);
end;

function TTyHeaderSections.Insert(AIndex: Integer): TTyHeaderSection;
var
  i: Integer;
begin
  if AIndex < 0 then AIndex := 0;
  if AIndex > Count then AIndex := Count;
  BeginUpdate;
  try
    Result := Add;
    Result.Index := AIndex;
    { OriginalIndex keeps the value Index would have had if nothing had ever moved: the
      sections at or past the new one's original place move up one (LCL's AddItem). }
    for i := 0 to Count - 1 do
      if (Items[i] <> Result) and (Items[i].FOriginalIndex >= AIndex) then
        Inc(Items[i].FOriginalIndex);
    Result.FOriginalIndex := AIndex;
  finally
    EndUpdate;
  end;
end;

procedure TTyHeaderSections.Notify(Item: TCollectionItem; Action: TCollectionNotification);
var
  i, gone: Integer;
begin
  inherited Notify(Item, Action);
  { cnExtracting only: every way out of the list passes it (TCollection.RemoveItem -- Delete,
    Clear, an item freed or moved to another collection), and Delete sends cnDeleting first
    as well, which counted twice would close the gap twice. }
  if Action = cnExtracting then
  begin
    { The ones that came after the leaving section in the original order close the gap --
      keyed on its ORIGINAL index, not on where it sits now (LCL's Delete uses the current
      index, which goes wrong once anything has been dragged). }
    gone := TTyHeaderSection(Item).FOriginalIndex;
    for i := 0 to Count - 1 do
      if (Items[i] <> Item) and (Items[i].FOriginalIndex > gone) then
        Dec(Items[i].FOriginalIndex);
  end;
  { A section came or went: that is a change of structure, told now -- not at EndUpdate, which
    also closes batches of plain property edits and cannot tell the two apart. }
  if (FHeader <> nil) and (Action in [cnAdded, cnExtracting]) then FHeader.SectionsRestructured;
end;

procedure TTyHeaderSections.Update(Item: TCollectionItem);
begin
  inherited Update(Item);
  if FHeader <> nil then FHeader.SectionsChanged(TTyHeaderSection(Item));
end;

{ ---- TTyCustomHeaderControl ---- }

constructor TTyCustomHeaderControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFitsToStyle := True;   // AutoSize follows the theme (#114)
  FHotIndex := -1;
  FKeyIndex := -1;
  FResizeIndex := -1;
  FPressIndex := -1;
  FDropIndex := -1;
  FImagesLink := TChangeLink.Create;
  FImagesLink.OnChange := @ImagesChanged;
  FSections := CreateSections;
  Width := 300;
  Height := TyDensityHeight(ActiveController, TyHeaderDefaultHeight);
  { A standalone strip is not chrome — it is the control the user acts on: a click on a
    section cycles its sort and a drag on a boundary resizes it. So the click has to move
    focus here too (TTyCustomControl.MouseDown gates that on TabStop), which is what makes
    the sort the user just triggered show a focus ring and what lets the previously focused
    editor commit. It used to be False, which read as "a header is decoration" — true of the
    header BAND a grid/tree paints inside itself, but that band is not this control (this
    one is never embedded; every user of it drops it on a form). }
  TabStop := True;
end;

destructor TTyCustomHeaderControl.Destroy;
begin
  { The sections go first and quietly: a section being freed tells its collection, which
    would tell a strip that is half gone. }
  if FSections <> nil then FSections.FHeader := nil;
  FreeAndNil(FSections);
  if FImages <> nil then FImages.UnRegisterChanges(FImagesLink);
  FImages := nil;
  FreeAndNil(FImagesLink);
  inherited Destroy;
end;

function TTyCustomHeaderControl.CreateSections: TTyHeaderSections;
begin
  Result := TTyHeaderSections.Create(Self);
end;

procedure TTyCustomHeaderControl.SetSections(AValue: TTyHeaderSections);
begin
  { The setter is what lets the collection stream at all (FPC's writer and reader both gate
    on a property having one, TTyCustomHeader.Columns explains); it copies, never adopts. }
  if AValue <> FSections then FSections.Assign(AValue);
end;

function TTyCustomHeaderControl.SectionAt(AIndex: Integer): TTyHeaderSection;
begin
  if (FSections <> nil) and (AIndex >= 0) and (AIndex < FSections.Count) then
    Result := FSections[AIndex]
  else
    Result := nil;
end;

function TTyCustomHeaderControl.GetSectionFromOriginalIndex(AOriginalIndex: Integer): TTyHeaderSection;
var
  i: Integer;
begin
  for i := 0 to FSections.Count - 1 do
    if FSections[i].OriginalIndex = AOriginalIndex then Exit(FSections[i]);
  Result := nil;
end;

procedure TTyCustomHeaderControl.SectionsChanged(AItem: TTyHeaderSection);
begin
  { Only a repaint. Update(nil) arrives at every EndUpdate -- a caption refreshed in a batch, an
    Assign -- so it says nothing about structure; SectionsRestructured hears about that. }
  if csDestroying in ComponentState then Exit;
  Invalidate;
end;

procedure TTyCustomHeaderControl.SectionsRestructured;
begin
  if csDestroying in ComponentState then Exit;
  { The press or the drag in flight was about sections that are not where they were. A drag
    is called off rather than dropped on whatever slid under the pointer, and its release is no
    click. The pointer is over a different section now. }
  if FDragging or FResizing or (FPressIndex >= 0) then CancelPress;
  FHotIndex := -1;
  Invalidate;
end;

procedure TTyCustomHeaderControl.CancelPress;
var
  idx: Integer;
begin
  if FResizing then
  begin
    { The width the user reached stays; the drag is closed and reported in LCL's order, as a
      release closes it, so a live preview set up on tsTrackBegin is torn down. }
    FResizing := False;
    idx := FResizeIndex;
    FResizeIndex := -1;
    FPressCancelled := True;
    SectionTrack(idx, tsTrackEnd);
    SectionResize(idx);
    Exit;
  end;
  if FDragging or (FPressIndex >= 0) then FPressCancelled := True;
  EndPress;
end;

procedure TTyCustomHeaderControl.WMLButtonUp(var Message: TLMLButtonUp);
begin
  { #253, the list's and the tree's pattern: LCL lets go of the capture first and calls
    MouseUp after; the CaptureChanged in between is this release and must not cancel it. }
  FReleasing := True;
  try
    inherited;
  finally
    FReleasing := False;
  end;
end;

procedure TTyCustomHeaderControl.CaptureChanged;
begin
  inherited CaptureChanged;
  if FReleasing or (csDestroying in ComponentState) then Exit;
  CancelPress;
end;

procedure TTyCustomHeaderControl.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent <> nil) and (AComponent = FImages) then
  begin
    { Off the list's links before the field goes: opRemove also comes from RemoveComponent,
      the list then lives on, and a link left on it would call into a freed strip. }
    FImages.UnRegisterChanges(FImagesLink);
    FImages := nil;
    if not (csDestroying in ComponentState) then Invalidate;
  end;
end;

procedure TTyCustomHeaderControl.Loaded;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);   // the wrong-class Images references refused while reading
end;

procedure TTyCustomHeaderControl.ImagesChanged(Sender: TObject);
begin
  if not (csDestroying in ComponentState) then Invalidate;
end;

procedure TTyCustomHeaderControl.SetImages(AValue: TCustomImageList);
var
  i: Integer;
begin
  { A 3.x-style form can name an image collection here and the reader hands it over
    unchecked; it is refused before anything treats it as a list (TyAcceptImageList). }
  if not TyAcceptImageList(Self, TObject(AValue), 'Images') then Exit;
  if FImages = AValue then Exit;
  if FImages <> nil then
  begin
    FImages.UnRegisterChanges(FImagesLink);
    FImages.RemoveFreeNotification(Self);
  end;
  FImages := AValue;
  if FImages <> nil then
  begin
    FImages.FreeNotification(Self);
    FImages.RegisterChanges(FImagesLink);
  end;
  { A list arriving is when an ImageIndex written without one -- a form file's, read before
    its Images reference was fixed up -- becomes the name at that position. }
  for i := 0 to FSections.Count - 1 do
    FSections[i].ResolveImageIndex;
  Invalidate;
end;

procedure TTyCustomHeaderControl.SetImagesWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;   // 0 = follow the theme token; negative is not a size
  if FImagesWidth = AValue then Exit;
  FImagesWidth := AValue;
  Invalidate;
end;

procedure TTyCustomHeaderControl.SetCheckBoxes(AValue: Boolean);
begin
  if FCheckBoxes = AValue then Exit;
  FCheckBoxes := AValue;
  Invalidate;
end;

{ The per-facet accessors read and write through the section, so its setters -- clamping,
  repaint, OnSectionCheck -- are the only path. Out of range they read the default. }

function TTyCustomHeaderControl.GetSectionChecked(AIndex: Integer): Boolean;
begin
  Result := (SectionAt(AIndex) <> nil) and SectionAt(AIndex).Checked;
end;

procedure TTyCustomHeaderControl.SetSectionChecked(AIndex: Integer; AValue: Boolean);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).Checked := AValue;
end;

function TTyCustomHeaderControl.GetSectionCheckBox(AIndex: Integer): Boolean;
begin
  Result := (SectionAt(AIndex) <> nil) and SectionAt(AIndex).CheckBox;
end;

procedure TTyCustomHeaderControl.SetSectionCheckBox(AIndex: Integer; AValue: Boolean);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).CheckBox := AValue;
end;

function TTyCustomHeaderControl.GetSectionImageIndex(AIndex: Integer): Integer;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).ImageIndex else Result := -1;
end;

procedure TTyCustomHeaderControl.SetSectionImageIndex(AIndex: Integer; AValue: Integer);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).ImageIndex := AValue;
end;

function TTyCustomHeaderControl.GetSectionImageName(AIndex: Integer): string;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).ImageName else Result := '';
end;

procedure TTyCustomHeaderControl.SetSectionImageName(AIndex: Integer; const AValue: string);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).ImageName := AValue;
end;

function TTyCustomHeaderControl.GetSectionStyle(AIndex: Integer): TTyHeaderSectionStyle;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).Style else Result := hsText;
end;

procedure TTyCustomHeaderControl.SetSectionStyle(AIndex: Integer; AValue: TTyHeaderSectionStyle);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).Style := AValue;
end;

function TTyCustomHeaderControl.CheckBoxShown(AIndex: Integer): Boolean;
begin
  Result := FCheckBoxes and (SectionAt(AIndex) <> nil)
    and FSections[AIndex].CheckBox and FSections[AIndex].Visible;
end;

function TTyCustomHeaderControl.DrawnImageIndex(AIndex: Integer): Integer;
begin
  Result := -1;
  if FImages = nil then Exit;
  Result := GetSectionImageIndex(AIndex);
  if (Result < 0) or (Result >= TyImageCount(FImages)) then Result := -1;
end;

function TTyCustomHeaderControl.PartMetrics(AIndex, APPI: Integer): TTyHeaderPartMetrics;
var
  logical: Integer;
begin
  Result := Default(TTyHeaderPartMetrics);
  if APPI <= 0 then APPI := 96;
  Result.PadL := MulDiv(6, APPI, 96);
  Result.PadR := MulDiv(6, APPI, 96);
  { A sorted section keeps a gutter for the triangle at its reading end: two glyph widths. }
  if (AIndex >= 0) and (AIndex < FSections.Count)
     and (FSections[AIndex].SortDirection <> hsdNone) then
    Result.Gutter := MulDiv(9, APPI, 96) * 2;
  if CheckBoxShown(AIndex) then
  begin
    { The check box's own size and gap, so a header's box matches every other one in the skin. }
    Result.CheckBox := MulDiv(StyleMetric('--checkbox-size', TyCheckBoxBox), APPI, 96);
    Result.CheckGap := MulDiv(StyleMetric('--checkbox-gap', TyCheckBoxGap), APPI, 96);
  end;
  if DrawnImageIndex(AIndex) >= 0 then
  begin
    if FImagesWidth > 0 then logical := FImagesWidth
    else logical := StyleMetric('--headercontrol-icon-size', TyHeaderIconSize);
    if logical > 0 then
    begin
      Result.Image := MulDiv(logical, APPI, 96);
      Result.ImageGap := MulDiv(StyleMetric('--headercontrol-icon-gap', TyHeaderIconGap), APPI, 96);
    end;
  end;
end;

function TTyCustomHeaderControl.CheckZoneRect(AIndex: Integer): TRect;
var
  rects: TTyHeaderRectArray;
  parts: TTyHeaderSectionParts;
  m: TTyHeaderPartMetrics;
  cell: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not CheckBoxShown(AIndex) then Exit;
  rects := TyHeaderSectionRects(DeviceWidths, ClientRect, IsRightToLeft);
  if AIndex >= Length(rects) then Exit;
  cell := rects[AIndex];
  if cell.Right <= cell.Left then Exit;
  m := PartMetrics(AIndex, Font.PixelsPerInch);
  parts := TyHeaderSectionLayout(cell, m, 0, FSections[AIndex].Alignment,
    FSections[AIndex].ImageLayout = taRightJustify, IsRightToLeft);
  if IsRectEmpty(parts.CheckBox) then Exit;
  { Generous on purpose: from the cell's reading start to halfway into the gap after the box,
    the full height. The resize grip on the cell's edge is tested before this. }
  if IsRightToLeft then
    Result := Rect(parts.CheckBox.Left - m.CheckGap div 2, cell.Top, cell.Right, cell.Bottom)
  else
    Result := Rect(cell.Left, cell.Top, parts.CheckBox.Right + m.CheckGap div 2, cell.Bottom);
end;

function TTyCustomHeaderControl.SectionCheckBoxRect(AIndex: Integer): TRect;
var
  rects: TTyHeaderRectArray;
  parts: TTyHeaderSectionParts;
begin
  Result := Rect(0, 0, 0, 0);
  if not CheckBoxShown(AIndex) then Exit;
  rects := TyHeaderSectionRects(DeviceWidths, ClientRect, IsRightToLeft);
  if (AIndex >= Length(rects)) or (rects[AIndex].Right <= rects[AIndex].Left) then Exit;
  parts := TyHeaderSectionLayout(rects[AIndex], PartMetrics(AIndex, Font.PixelsPerInch), 0,
    FSections[AIndex].Alignment, FSections[AIndex].ImageLayout = taRightJustify, IsRightToLeft);
  Result := parts.CheckBox;
end;

function TTyCustomHeaderControl.OwnerDrawn(AIndex: Integer): Boolean;
begin
  Result := Assigned(FOnDrawSection) and (AIndex >= 0) and (AIndex < FSections.Count)
    and (FSections[AIndex].Style = hsOwnerDraw);
end;

function TTyCustomHeaderControl.SectionHot(AIndex: Integer): Boolean;
begin
  Result := (AIndex = FHotIndex) or ((FHotIndex < 0) and Focused and (AIndex = FKeyIndex));
end;

function TTyCustomHeaderControl.SectionDrawState(AIndex: Integer): TOwnerDrawState;
begin
  Result := [];
  if not IsEnabled then Include(Result, odDisabled);
  if AIndex = FHotIndex then Include(Result, odHotLight);
  if Focused and (AIndex = FKeyIndex) then Include(Result, odFocused);
  if (AIndex = FPressIndex) and not FPressOnCheck and not FDragging then
    Include(Result, odSelected);
  if CheckBoxShown(AIndex) and FSections[AIndex].Checked then Include(Result, odChecked);
end;

procedure TTyCustomHeaderControl.ToggleChecked(AIndex: Integer);
begin
  if not CheckBoxShown(AIndex) then Exit;
  FKeyIndex := AIndex;   // the keyboard goes on from the section the user checked
  SetSectionChecked(AIndex, not FSections[AIndex].Checked);
end;

procedure TTyCustomHeaderControl.EndPress;
var
  wasDragging, hadPress: Boolean;
begin
  wasDragging := FDragging;
  hadPress := FPressIndex >= 0;
  { Every piece of the press goes BEFORE the capture does: letting go of it reaches
    CaptureChanged, which must find nothing left to call off. }
  FDragging := False;
  FDropIndex := -1;
  FPressIndex := -1;
  FPressOnCheck := False;
  if wasDragging and HandleAllocated and MouseCapture then MouseCapture := False;
  { Only a strip whose handlers are told about pressed sections has a pressed look to undo. }
  if wasDragging or (hadPress and (Assigned(FOnDrawSection) or Assigned(FOnCustomDrawSection))) then
    Invalidate;
end;

procedure TTyCustomHeaderControl.MoveSection(AFromIndex, AToIndex: Integer);
begin
  if (AFromIndex < 0) or (AFromIndex >= FSections.Count) then Exit;
  if AToIndex < 0 then AToIndex := 0;
  if AToIndex > FSections.Count - 1 then AToIndex := FSections.Count - 1;
  if AFromIndex = AToIndex then Exit;
  { The collection's own move: the others shift to make room and each section keeps its
    OriginalIndex, which is what tells a handler where it started. }
  FSections[AFromIndex].Index := AToIndex;
  { The keyboard's section is a SECTION, not a slot: it moves with the one it was on. }
  if FKeyIndex = AFromIndex then FKeyIndex := AToIndex
  else if (AFromIndex < FKeyIndex) and (FKeyIndex <= AToIndex) then Dec(FKeyIndex)
  else if (AToIndex <= FKeyIndex) and (FKeyIndex < AFromIndex) then Inc(FKeyIndex);
  FHotIndex := -1;   // the pointer is over a different section now; the next move says which
  Invalidate;
end;

procedure TTyCustomHeaderControl.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  ppi, h: Integer;
begin
  { The bar's own height from the theme, or more when the font needs it; the width stays the
    form's. }
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := PartStyle('TyTreeHeaderSection', '', []);
  PreferredWidth := 0;
  PreferredHeight := MulDiv(TyDensityHeight(ActiveController, TyHeaderDefaultHeight), ppi, 96);
  h := TyFieldPreferredHeight(S, ResolveFontSize(S), ppi);
  if h > PreferredHeight then PreferredHeight := h;
end;

{ ---- event seams ---- }

procedure TTyCustomHeaderControl.SectionClick(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FSections.Count) then Exit;
  if Assigned(FOnSectionClick) then FOnSectionClick(Self, AIndex);
end;

procedure TTyCustomHeaderControl.SectionResize(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FSections.Count) then Exit;
  if Assigned(FOnSectionResize) then
    FOnSectionResize(Self, AIndex, FSections[AIndex].Width);
end;

procedure TTyCustomHeaderControl.SectionTrack(AIndex: Integer; AState: TTyHeaderTrackState);
begin
  if (AIndex < 0) or (AIndex >= FSections.Count) then Exit;
  { The width is READ here rather than passed in, exactly as LCL reads Section.FWidth
    (headercontrol.inc:167): every phase then reports the section's width AT that phase --
    the width the drag opened at, the live width, the settled width -- and no caller can
    hand over a number that disagrees with the model. }
  if Assigned(FOnSectionTrack) then
    FOnSectionTrack(Self, AIndex, FSections[AIndex].Width, AState);
end;

procedure TTyCustomHeaderControl.SectionCheck(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FSections.Count) then Exit;
  if Assigned(FOnSectionCheck) then FOnSectionCheck(Self, AIndex);
end;

function TTyCustomHeaderControl.SectionDrag(AFromIndex, AToIndex: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnSectionDrag) then FOnSectionDrag(Self, AFromIndex, AToIndex, Result);
end;

procedure TTyCustomHeaderControl.SectionEndDrag;
begin
  if Assigned(FOnSectionEndDrag) then FOnSectionEndDrag(Self);
end;

function TTyCustomHeaderControl.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyTreeHeader': a standalone header control was wearing the tree's clothes, so the same tokens meant two different things to two consumers.
    Added to 'TyTreeHeader's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyHeaderControl';
end;

function TTyCustomHeaderControl.GetSectionCount: Integer;
begin
  Result := FSections.Count;
end;

function TTyCustomHeaderControl.ClampSectionWidth(AIndex, AWidth: Integer): Integer;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).ClampWidth(AWidth)
  else Result := AWidth;
end;

function TTyCustomHeaderControl.GetSectionVisible(AIndex: Integer): Boolean;
begin
  { Out of range reads the default, which for Visible is True (THeaderSection.Visible is
    `default true`, comctrls.pp:3996). }
  Result := (SectionAt(AIndex) = nil) or SectionAt(AIndex).Visible;
end;

procedure TTyCustomHeaderControl.SetSectionVisible(AIndex: Integer; AValue: Boolean);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).Visible := AValue;
end;

function TTyCustomHeaderControl.GetSectionMinWidth(AIndex: Integer): Integer;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).MinWidth else Result := 0;
end;

procedure TTyCustomHeaderControl.SetSectionMinWidth(AIndex: Integer; AValue: Integer);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).MinWidth := AValue;
end;

function TTyCustomHeaderControl.GetSectionMaxWidth(AIndex: Integer): Integer;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).MaxWidth else Result := 0;
end;

procedure TTyCustomHeaderControl.SetSectionMaxWidth(AIndex: Integer; AValue: Integer);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).MaxWidth := AValue;
end;

function TTyCustomHeaderControl.GetEffectiveSectionWidth(AIndex: Integer): Integer;
var
  rects: TTyHeaderRectArray;
  ppi: Integer;
begin
  Result := 0;
  if SectionAt(AIndex) = nil then Exit;
  { Go through the SAME pure function the paint goes through, so the two can never
    drift: anything else here would be a second implementation of the tiling.
    The direction is passed even though a reflection preserves every width and this
    result could not change: the moment one consumer is allowed to call the tiling with
    different arguments from the others, "they cannot diverge" stops being true by
    construction and becomes something a reader has to re-derive. }
  rects := TyHeaderSectionRects(DeviceWidths, ClientRect, IsRightToLeft);
  if AIndex >= Length(rects) then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  Result := MulDiv(rects[AIndex].Right - rects[AIndex].Left, 96, ppi);
end;

function TTyCustomHeaderControl.GetSectionText(AIndex: Integer): string;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).Text else Result := '';
end;

procedure TTyCustomHeaderControl.SetSectionText(AIndex: Integer; const AValue: string);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).Text := AValue;
end;

function TTyCustomHeaderControl.GetSectionWidth(AIndex: Integer): Integer;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).Width else Result := 0;
end;

procedure TTyCustomHeaderControl.SetSectionWidth(AIndex: Integer; AValue: Integer);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).Width := AValue;
end;

function TTyCustomHeaderControl.GetSortDirection(AIndex: Integer): TTyHeaderSortDirection;
begin
  if SectionAt(AIndex) <> nil then Result := SectionAt(AIndex).SortDirection
  else Result := hsdNone;
end;

procedure TTyCustomHeaderControl.SetSortDirection(AIndex: Integer; AValue: TTyHeaderSortDirection);
begin
  if SectionAt(AIndex) <> nil then SectionAt(AIndex).SortDirection := AValue;
end;

function TTyCustomHeaderControl.DeviceWidths: TIntegerDynArray;
var
  i: Integer;
begin
  SetLength(Result, FSections.Count);
  for i := 0 to FSections.Count - 1 do
    { A hidden section tiles at ZERO width rather than being dropped from the array. Dropping
      it would make the rect index stop matching the section index, and every caller here --
      paint, hit-test, resize-edge, EffectiveSectionWidth -- indexes one by the other. Zero
      keeps the two in step and is already the "nothing to draw / nothing to hit" case. }
    if FSections[i].Visible then
      Result[i] := MulDiv(FSections[i].Width, Font.PixelsPerInch, 96)
    else
      Result[i] := 0;
end;

function TTyCustomHeaderControl.ScaledGrip: Integer;
begin
  Result := MulDiv(TyHeaderResizeGrip, Font.PixelsPerInch, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomHeaderControl.AddSection(const AText: string; AWidth: Integer): Integer;
begin
  Result := InsertSection(FSections.Count, AText, AWidth);
end;

function TTyCustomHeaderControl.InsertSection(AIndex: Integer; const AText: string;
  AWidth: Integer): Integer;
var
  s: TTyHeaderSection;
begin
  FSections.BeginUpdate;
  try
    s := FSections.Insert(AIndex);   // clamps AIndex, shifts the OriginalIndex of the rest
    s.Text := AText;
    s.Width := AWidth;               // clamped by the section's limits
    Result := s.Index;
  finally
    FSections.EndUpdate;
  end;
end;

procedure TTyCustomHeaderControl.DeleteSection(AIndex: Integer);
begin
  if SectionAt(AIndex) <> nil then FSections.Delete(AIndex);
end;

procedure TTyCustomHeaderControl.ClearSections;
begin
  FSections.Clear;
end;

procedure TTyCustomHeaderControl.ToggleSort(AIndex: Integer);
var
  i: Integer;
  cur: TTyHeaderSortDirection;
begin
  if SectionAt(AIndex) = nil then Exit;
  cur := FSections[AIndex].SortDirection;
  { Section by section, not inside Begin/EndUpdate: the collection's EndUpdate is a
    structural change and would drop the hover the click was made under. }
  // Single-sort strip: clear every other section first.
  for i := 0 to FSections.Count - 1 do
    if i <> AIndex then FSections[i].SortDirection := hsdNone;
  case cur of
    hsdNone:       FSections[AIndex].SortDirection := hsdAscending;
    hsdAscending:  FSections[AIndex].SortDirection := hsdDescending;
    hsdDescending: FSections[AIndex].SortDirection := hsdAscending;
  end;
end;

procedure TTyCustomHeaderControl.PaintSectionBackground(P: TTyPainter; const ACell: TRect;
  AHot: Boolean);
var
  secStyle, hotStyle: TTyStyleSet;
begin
  // Section styles (base + hover). :selected is available too but the strip uses
  // hover for the pointer; a sorted section is signalled by the triangle, not fill.
  secStyle := PartStyle('TyTreeHeaderSection', '', TyStatesUnlessDisabled(Self, []));   // #118
  if AHot then
  begin
    hotStyle := PartStyle('TyTreeHeaderSection', '', TyStatesUnlessDisabled(Self, [tysHover]));
    if tpBackground in hotStyle.Present then
    begin
      P.FillBackground(ACell, hotStyle.Background, 0);
      Exit;
    end;
  end;
  if tpBackground in secStyle.Present then
    P.FillBackground(ACell, secStyle.Background, 0);
end;

procedure TTyCustomHeaderControl.PaintCheckBox(P: TTyPainter; const ABox: TRect; AChecked: Boolean);
var
  cs: TTyStyleSet;
  states: TTyStateSet;
begin
  { #428: the check box every list-like control in the library draws -- the 'TyCheckBox' token,
    :active when checked (so the accent fill and its glyph colour resolve), :disabled with the
    strip -- the way TTyCheckListBox paints its rows' boxes. }
  if AChecked then states := [tysActive] else states := [tysNormal];
  if not IsEnabled then
  begin
    Exclude(states, tysNormal);
    Include(states, tysDisabled);
  end;
  cs := ActiveController.Model.ResolveStyle('TyCheckBox', '', states);
  if tpBackground in cs.Present then
    P.FillBackground(ABox, cs.Background, cs.BorderRadius,
      (tpBorderColor in cs.Present) and (cs.BorderWidth > 0));
  if (tpBorderColor in cs.Present) and (cs.BorderWidth > 0) then
    P.StrokeBorder(ABox, cs.BorderRadius, cs.BorderWidth, cs.BorderColor);
  if AChecked then
    TyDrawGlyph(P, ActiveController, ABox, '--glyph-check', tgCheck, cs.TextColor, 2);
end;

procedure TTyCustomHeaderControl.PaintSectionContent(P: TTyPainter; AIndex: Integer;
  const ACell, AClip: TRect; AHot: Boolean);
var
  S, secStyle: TTyStyleSet;
  parts: TTyHeaderSectionParts;
  m: TTyHeaderPartMetrics;
  clipR: TRect;
  sortSize, imgIdx, textW: Integer;
  tri: TTyHeaderTriangle;
  ctx: TBGRACanvas2D;
  txtColor: TTyColor;
  fontName: string;
  fontSize, fontWeight: Integer;
  sec: TTyHeaderSection;
begin
  if (AIndex < 0) or (AIndex >= FSections.Count) then Exit;
  sec := FSections[AIndex];
  S := CurrentStyle;
  secStyle := PartStyle('TyTreeHeaderSection', '', TyStatesUnlessDisabled(Self, []));   // #118

  // Resolve text facets — section style if present, else the strip style.
  if tpTextColor in secStyle.Present then
  begin
    txtColor := secStyle.TextColor;
    fontName := secStyle.FontName;
    fontSize := ResolveFontSize(secStyle);
    fontWeight := secStyle.FontWeight;
  end
  else
  begin
    txtColor := S.TextColor;
    fontName := S.FontName;
    fontSize := ResolveFontSize(S);
    fontWeight := S.FontWeight;
  end;

  sortSize := P.Scale(9);
  { The layout the check-box hit test uses too (PartMetrics + TyHeaderSectionLayout): the
    box that answers a click is the box drawn. A sorted section reserves the gutter for the
    triangle at its reading END, and the reflection puts the gutter and the glyph on the
    same side without computing either twice. }
  m := PartMetrics(AIndex, P.PPI);
  imgIdx := DrawnImageIndex(AIndex);
  textW := 0;
  if (m.Image > 0) and (sec.Text <> '') then
    textW := P.MeasureText(sec.Text, fontName, fontSize, fontWeight).cx;
  parts := TyHeaderSectionLayout(ACell, m, textW, sec.Alignment,
    sec.ImageLayout = taRightJustify, IsRightToLeft);

  if not IsRectEmpty(parts.CheckBox) then
    PaintCheckBox(P, parts.CheckBox, sec.Checked);

  { #427: the icon -- in the caption's colour when it is a glyph that takes the ink, in its own
    colours when it is a picture (tyControls.ImageDraw, "the ink"); dimmed with the strip. }
  if (imgIdx >= 0) and not IsRectEmpty(parts.Image) then
    TyBlitImageScaled(P, FImages, imgIdx, parts.Image.Left, parts.Image.Top,
      parts.Image.Right - parts.Image.Left, not IsEnabled, txtColor);

  { Clip the caption so it never bleeds past the strip. BOTH edges are clamped because
    which one an overfull strip overruns follows the direction -- the last section runs
    off the right when reading rightward and off the left when mirrored. The clamp that
    cannot fire is a no-op, not a behaviour change. }
  clipR := parts.Text;
  if clipR.Right > AClip.Right then clipR.Right := AClip.Right;
  if clipR.Left < AClip.Left then clipR.Left := AClip.Left;
  if (sec.Text <> '') and (clipR.Left < clipR.Right) then
  begin
    if IsRectEmpty(parts.Image) then
      { No icon: the caption keeps the section's Alignment in its slot, as it always did. }
      P.DrawText(clipR, sec.Text, fontName, fontSize, fontWeight,
        txtColor, sec.Alignment, tlCenter, True)
    else
      { Beside an icon the pair was placed as one group, so the caption is drawn from its
        reading start -- exactly where the layout put it, and with an ellipsis only when it had
        to give way. }
      P.DrawText(clipR, sec.Text, fontName, fontSize, fontWeight,
        txtColor, taLeftJustify, tlCenter, not parts.TextPlaced);
  end;

  // Sort-indicator triangle.
  if sec.SortDirection <> hsdNone then
  begin
    tri := TyHeaderSortTriangle(ACell, sec.SortDirection, sortSize, IsRightToLeft);
    ctx := P.Bitmap.Canvas2D;
    ctx.beginPath;
    ctx.moveTo(tri[0].X + 0.5, tri[0].Y + 0.5);
    ctx.lineTo(tri[1].X + 0.5, tri[1].Y + 0.5);
    ctx.lineTo(tri[2].X + 0.5, tri[2].Y + 0.5);
    ctx.closePath;
    ctx.fillStyle(TyColorToBGRA(txtColor));
    TyCtxFill(ctx);
  end;
end;

procedure TTyCustomHeaderControl.PaintStripChrome(P: TTyPainter; const R: TRect;
  const ARects: TTyHeaderRectArray);
var
  S: TTyStyleSet;
  i, lastVisible, dividerX, x: Integer;
  cell: TRect;
  accent: TBGRAPixel;
begin
  S := CurrentStyle;
  { The LAST section still on screen -- not necessarily the last index, once a trailing
    section can be hidden. Only it is allowed to skip its divider, because the edge it
    would draw on is the control's own. Deliberately an index in SECTION order, not a
    physical side: mirroring moves that section from the right end of the strip to the
    left, and it is still the one whose shared edge does not exist. }
  lastVisible := -1;
  for i := 0 to High(ARects) do
    if ARects[i].Right > ARects[i].Left then lastVisible := i;
  for i := 0 to lastVisible - 1 do
  begin
    cell := ARects[i];
    if cell.Right <= cell.Left then Continue;
    { The divider on the side this section shares with its successor -- its right when
      reading rightward, its left when mirrored. `i < lastVisible` needs no mirroring of
      its own: the section that skips its divider is still the LAST visible one, whose
      shared edge is the control's own edge in either direction.
      The mirrored column is Left, not Left - 1: reflecting the innermost pixel column of
      a cell (Right - 1) lands on Left, so the rule stays "the last pixel inside me". }
    if IsRightToLeft then dividerX := cell.Left
    else dividerX := cell.Right - 1;
    { One layout pixel column, which on a layer at a device scale is DeviceScale device
      pixels wide (#83). }
    P.Bitmap.FillRect(P.Dev(Rect(dividerX, cell.Top, dividerX + 1, cell.Bottom)),
      TyColorToBGRA(S.BorderColor), dmDrawWithTransparency);
  end;

  { #428: a reorder drag shows what moves and where it lands, as the tree's header does: a
    translucent accent over the dragged section where it still is, and a 2px accent bar on
    the side of the target the section will land on -- the target's leading edge when it
    moves toward the reading start, its trailing edge when it moves the other way. The
    accent is the theme's, falling back to the strip's own border colour. }
  if FDragging and (FPressIndex >= 0) and (FPressIndex < Length(ARects)) then
  begin
    accent := TyColorToBGRA(StyleColor('--accent', S.BorderColor));
    cell := ARects[FPressIndex];
    if cell.Left < R.Left then cell.Left := R.Left;
    if cell.Right > R.Right then cell.Right := R.Right;
    if cell.Left < cell.Right then
      P.Bitmap.FillRect(P.Dev(cell), BGRA(accent.red, accent.green, accent.blue, 100),
        dmDrawWithTransparency);
    if (FDropIndex >= 0) and (FDropIndex < Length(ARects)) and (FDropIndex <> FPressIndex) then
    begin
      cell := ARects[FDropIndex];
      if (FDropIndex < FPressIndex) <> IsRightToLeft then x := cell.Left
      else x := cell.Right - 2;
      if x > R.Right - 2 then x := R.Right - 2;
      if x < R.Left then x := R.Left;
      P.Bitmap.FillRect(P.Dev(Rect(x, R.Top, x + 2, R.Bottom)), accent, dmDrawWithTransparency);
    end;
  end;
end;

procedure TTyCustomHeaderControl.PaintSectionOnCanvas(ACanvas: TCanvas; AIndex: Integer;
  const ARect: TRect; APPI: Integer; AHot, ABackground: Boolean);
var
  P: TTyPainter;
  local: TRect;
begin
  if (ACanvas = nil) or (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then Exit;
  P := TTyPainter.Create;
  try
    { A layer of its own over ARect, alpha-blitted onto what the canvas already holds -- so the
      default lands on top of a handler's drawing instead of under it. }
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    local := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    if ABackground then PaintSectionBackground(P, local, AHot);
    PaintSectionContent(P, AIndex, local, local, AHot);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomHeaderControl.DefaultDrawSection(ACanvas: TCanvas; AIndex: Integer;
  const ARect: TRect; AState: TOwnerDrawState);
var
  ppi: Integer;
begin
  if (AIndex < 0) or (AIndex >= FSections.Count) then Exit;
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  PaintSectionOnCanvas(ACanvas, AIndex, ARect, ppi,
    (odHotLight in AState) or (odFocused in AState), True);
end;

procedure TTyCustomHeaderControl.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  R, cellRect, canvasR: TRect;
  rects: TTyHeaderRectArray;
  i, k, n: Integer;
  deferred: array of TTyHeaderDeferredSection;
  defaultDraw: Boolean;
begin
  n := 0;
  deferred := nil;
  R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  // Device-px widths -> tiled rects. Pure math == hit-test geometry.
  rects := TyHeaderSectionRects(DeviceWidths, R, IsRightToLeft);
  P := TTyPainter.Create;
  try
    { Arming the painter is safe here only because the GEOMETRY below mirrors too: each
      caption is drawn into a slot this method has already reflected, so the alignment the
      painter resolves and the slot it resolves it in agree. A strip that armed the painter
      without mirroring its tiling would push captions to the far side of cells that had not
      moved (tyControls.Painter.pas, BeginPaint's ARightToLeft). }
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    S := CurrentStyle;
    // Strip background + border from 'TyHeaderControl' (GetStyleTypeKey).
    DrawFrame(P, R, S);

    for i := 0 to High(rects) do
    begin
      cellRect := rects[i];
      if cellRect.Right <= cellRect.Left then Continue;
      { #427: an owner-drawn section is all the handler's, and one with a custom-draw handler
        gets its background now and the rest after the handler. Both handlers draw on the
        CANVAS, so they wait for EndPaint: a GDI draw made before it is erased by the blit. }
      if OwnerDrawn(i) or Assigned(FOnCustomDrawSection) then
      begin
        if n = Length(deferred) then SetLength(deferred, n + 8);
        deferred[n].Index := i;
        deferred[n].R := cellRect;
        deferred[n].State := SectionDrawState(i);
        deferred[n].Hot := SectionHot(i);
        deferred[n].Owner := OwnerDrawn(i);
        Inc(n);
        if not deferred[n - 1].Owner then
          PaintSectionBackground(P, cellRect, deferred[n - 1].Hot);
        Continue;
      end;
      PaintSectionBackground(P, cellRect, SectionHot(i));
      PaintSectionContent(P, i, cellRect, R, SectionHot(i));
    end;

    { The dividers and the drag marks go over every section. With no handler to wait for they
      are part of this layer, which is every strip that existed before #427. }
    if n = 0 then PaintStripChrome(P, R, rects);
    P.EndPaint;
  finally
    P.Free;
  end;
  if n = 0 then Exit;

  for k := 0 to n - 1 do
  begin
    { Painter-local rects; offset into canvas coords and clip each handler to its own cell
      within the strip, so none can bleed into its neighbour. SaveHandleState rather than raw
      SaveDC: an LCL TCanvas caches its selected objects, and RestoreDC behind its back makes
      the cache lie to the next handler (see TTyCustomComboBox.DispatchRowOwnerDraw). }
    canvasR := deferred[k].R;
    Types.OffsetRect(canvasR, ARect.Left, ARect.Top);
    defaultDraw := True;
    ACanvas.SaveHandleState;
    try
      IntersectClipRect(ACanvas.Handle, ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
      IntersectClipRect(ACanvas.Handle, canvasR.Left, canvasR.Top, canvasR.Right, canvasR.Bottom);
      if deferred[k].Owner then
        FOnDrawSection(Self, ACanvas, deferred[k].Index, canvasR, deferred[k].State)
      else
        FOnCustomDrawSection(Self, ACanvas, deferred[k].Index, canvasR, deferred[k].State,
          defaultDraw);
    finally
      ACanvas.RestoreHandleState;
    end;
    if (not deferred[k].Owner) and defaultDraw then
    begin
      { Laid out in the whole cell, as in the layer, but kept inside the strip: the last
        section of an overfull strip runs past it. }
      ACanvas.SaveHandleState;
      try
        IntersectClipRect(ACanvas.Handle, ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
        PaintSectionOnCanvas(ACanvas, deferred[k].Index, canvasR, APPI, deferred[k].Hot, False);
      finally
        ACanvas.RestoreHandleState;
      end;
    end;
  end;

  { The dividers and the drag marks once more, over what the handlers drew. }
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI, IsRightToLeft);
    PaintStripChrome(P, R, rects);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomHeaderControl.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyCustomHeaderControl.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  widths: TIntegerDynArray;
  edge, hit: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if (Button <> mbLeft) or not IsEnabled then Exit;
  EndPress;
  FPressCancelled := False;
  widths := DeviceWidths;
  // A boundary within the grip starts a resize; otherwise a plain section press.
  edge := TyHeaderResizeEdgeAtX(widths, ClientRect, X, ScaledGrip, IsRightToLeft);
  if edge < 0 then
  begin
    { #428: remember the press -- which section, and whether on its check box -- so the
      release can tell a check from a click, and a move can tell a drag from either. }
    hit := TyHeaderSectionAtX(widths, ClientRect, X, IsRightToLeft);
    if hit >= 0 then
    begin
      FPressIndex := hit;
      FPressOnCheck := PtInRect(CheckZoneRect(hit), Point(X, Y));
      FDragStartX := X;
      if Assigned(FOnDrawSection) or Assigned(FOnCustomDrawSection) then Invalidate;   // odSelected
    end;
  end
  else
  begin
    FResizing := True;
    FResizeIndex := edge;
    FResizeStartX := X;
    FResizeStartW := FSections[edge].Width;
    if HandleAllocated then MouseCapture := True;
    { Open the drag. LCL does the same on the grab (headercontrol.inc:236), BEFORE any
      movement, which is what lets a handler stand up a live preview at the width the
      section actually starts from -- computing that from the first tsTrackMove would
      already have missed the first frame. }
    SectionTrack(FResizeIndex, tsTrackBegin);
  end;
end;

procedure TTyCustomHeaderControl.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  widths: TIntegerDynArray;
  deltaLogical, newW, edge, hit, drop: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  { #428: a pressed section body that travels past the threshold is a reorder drag. A press on
    a check box never is: it is a check or nothing. }
  if FDragReorder and (FPressIndex >= 0) and (FPressIndex < FSections.Count)
     and not FPressOnCheck and (ssLeft in Shift) then
  begin
    if (not FDragging)
       and (Abs(X - FDragStartX) > MulDiv(TyHeaderDragThreshold, Font.PixelsPerInch, 96)) then
    begin
      FDragging := True;
      FDropIndex := FPressIndex;
      if HandleAllocated then MouseCapture := True;
      SetResizeCursor(False);
      Invalidate;
    end;
    if FDragging then
    begin
      drop := TyHeaderDropIndexAtX(DeviceWidths, ClientRect, X, IsRightToLeft);
      if drop < 0 then drop := FPressIndex;
      if drop <> FDropIndex then
      begin
        FDropIndex := drop;
        Invalidate;
      end;
      Exit;
    end;
  end;
  if FResizing and (FResizeIndex >= 0) and (FResizeIndex < FSections.Count) then
  begin
    { Convert the device-px drag delta to logical px and apply to the start width. The sign
      follows the tiling: a mirrored section is pinned to the strip's right edge and grows
      LEFTWARD, so the pointer moving toward smaller x is the one that widens it. Without the
      inversion the divider runs away from the pointer at twice the speed -- the strip still
      resizes, so nothing crashes and nothing looks wrong in a screenshot. }
    if IsRightToLeft then
      deltaLogical := MulDiv(FResizeStartX - X, 96, Font.PixelsPerInch)
    else
      deltaLogical := MulDiv(X - FResizeStartX, 96, Font.PixelsPerInch);
    newW := FResizeStartW + deltaLogical;
    { The drag is clamped by the SECTION's own constraints, not by the strip-wide floor
      alone. A MinWidth/MaxWidth that the setter honours and the drag ignores would be no
      constraint at all -- the user drags straight through it. }
    newW := ClampSectionWidth(FResizeIndex, newW);
    if FSections[FResizeIndex].Width <> newW then
    begin
      FSections[FResizeIndex].Width := newW;
      SectionTrack(FResizeIndex, tsTrackMove);
      Invalidate;
    end;
    Exit;
  end;
  // Not resizing: hover-track. A boundary within the grip switches the cursor to a
  // horizontal resize; otherwise track the hot section for the highlight.
  widths := DeviceWidths;
  edge := TyHeaderResizeEdgeAtX(widths, ClientRect, X, ScaledGrip, IsRightToLeft);
  SetResizeCursor(edge >= 0);
  hit := TyHeaderSectionAtX(widths, ClientRect, X, IsRightToLeft);
  if hit <> FHotIndex then
  begin
    FHotIndex := hit;
    Invalidate;
  end;
end;

procedure TTyCustomHeaderControl.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  widths: TIntegerDynArray;
  hit, movedX, pressIdx, fromIdx, toIdx: Integer;
  pressCheck: Boolean;
begin
  { #428: a reorder drag ends on ANY button-up, as a resize does; only the left one drops. The
    move is asked of OnSectionDrag first and reported by OnSectionEndDrag after -- VCL's order.
    A drag is never also a click. }
  if FDragging then
  begin
    fromIdx := FPressIndex;
    toIdx := FDropIndex;
    EndPress;
    { Another button let go mid-drag drops nothing, like Escape -- and the left release still
      to come is the end of nothing either, not a click on whatever it lands on. }
    if Button <> mbLeft then FPressCancelled := True;
    inherited MouseUp(Button, Shift, X, Y);
    if (Button = mbLeft) and (fromIdx >= 0) and (fromIdx < FSections.Count)
       and (toIdx >= 0) and (toIdx < FSections.Count) and (fromIdx <> toIdx)
       and SectionDrag(fromIdx, toIdx) then
    begin
      MoveSection(fromIdx, toIdx);
      SectionEndDrag;
    end;
    Exit;
  end;
  pressIdx := FPressIndex;
  pressCheck := FPressOnCheck;
  EndPress;
  if FPressCancelled then
  begin
    { The release that ends a press already called off -- Escape, another button, a lost
      capture, sections restructured under a drag -- is the end of nothing: no click. Only the
      LEFT release closes it: another button let go first leaves it for the left one. }
    if Button = mbLeft then FPressCancelled := False;
    inherited MouseUp(Button, Shift, X, Y);
    Exit;
  end;
  // Tear down a resize on ANY button-up (not just left): the control holds MouseCapture during the
  // drag, so a right/middle button-up is delivered here too — gating on mbLeft would leave the
  // resize armed and the mouse captured, sticking the strip in resize mode.
  if FResizing then
  begin
    FResizing := False;
    if HandleAllocated and (MouseCapture) then MouseCapture := False;
    { Close the drag, THEN report the settled size -- LCL's order (headercontrol.inc:300-301).
      It matters: a preview torn down in the tsTrackEnd handler is gone by the time the
      OnSectionResize handler relayouts, so the relayout never measures a control that is
      still wearing the preview. }
    SectionTrack(FResizeIndex, tsTrackEnd);
    // Fire the final resize once on release.
    SectionResize(FResizeIndex);
    FResizeIndex := -1;
    inherited MouseUp(Button, Shift, X, Y);
    Exit;
  end;
  inherited MouseUp(Button, Shift, X, Y);
  if (Button <> mbLeft) or not IsEnabled then Exit;
  // A plain click (no drag) on a section body toggles its sort and fires the event.
  widths := DeviceWidths;
  movedX := TyHeaderResizeEdgeAtX(widths, ClientRect, X, ScaledGrip, IsRightToLeft);
  if movedX >= 0 then Exit;   // released on a boundary, not a body click
  hit := TyHeaderSectionAtX(widths, ClientRect, X, IsRightToLeft);
  if hit < 0 then Exit;
  { #428: a release on a check box is a check -- when the press was on that same box -- and
    never a sort click. A press on a box let go elsewhere is nothing, as a button's is. }
  if pressCheck or PtInRect(CheckZoneRect(hit), Point(X, Y)) then
  begin
    if pressCheck and (pressIdx = hit) and PtInRect(CheckZoneRect(hit), Point(X, Y)) then
      ToggleChecked(hit);
    Exit;
  end;
  FKeyIndex := hit;   // the keyboard goes on from the section the user clicked
  ToggleSort(hit);
  SectionClick(hit);
end;

{ The first section shown past AFrom, stepping by AStep; -1 when there is none. }
function TyHeaderNextShown(const AWidths: TIntegerDynArray; AFrom, AStep: Integer): Integer;
begin
  Result := AFrom + AStep;
  while (Result >= 0) and (Result <= High(AWidths)) do
  begin
    if AWidths[Result] > 0 then Exit;
    Inc(Result, AStep);
  end;
  Result := -1;
end;

procedure TTyCustomHeaderControl.KeyDown(var Key: Word; Shift: TShiftState);
var
  widths: TIntegerDynArray;
  cur, i, step: Integer;
begin
  inherited KeyDown(Key, Shift);
  { #428: Escape drops a reorder drag where it started. }
  if (Key = VK_ESCAPE) and FDragging then
  begin
    EndPress;
    FPressCancelled := True;
    Key := 0;
    Exit;
  end;
  if (Key = 0) or not IsEnabled or (Shift * [ssCtrl, ssAlt] <> []) then Exit;
  widths := DeviceWidths;   // a hidden section is 0 wide
  cur := FKeyIndex;
  if (cur > High(widths)) or ((cur >= 0) and (widths[cur] <= 0)) then cur := -1;
  case Key of
    VK_LEFT, VK_RIGHT:
      begin
        { Left goes to the section on the left, which mirrored is the next one }
        if (Key = VK_RIGHT) <> IsRightToLeft then step := 1 else step := -1;
        if cur >= 0 then i := TyHeaderNextShown(widths, cur, step)
        else if step > 0 then i := TyHeaderNextShown(widths, -1, 1)
        else i := TyHeaderNextShown(widths, Length(widths), -1);
        if i >= 0 then cur := i;
      end;
    VK_HOME:
      begin
        i := TyHeaderNextShown(widths, -1, 1);
        if i >= 0 then cur := i;
      end;
    VK_END:
      begin
        i := TyHeaderNextShown(widths, Length(widths), -1);
        if i >= 0 then cur := i;
      end;
    VK_SPACE:
      begin
        if cur < 0 then cur := TyHeaderNextShown(widths, -1, 1);
        if cur >= 0 then
        begin
          FKeyIndex := cur;
          { #428: on a section with a check box Space is the box's key, as a check box's own
            is; elsewhere it clicks the section. }
          if CheckBoxShown(cur) then
            ToggleChecked(cur)
          else
          begin
            ToggleSort(cur);
            SectionClick(cur);
          end;
        end;
      end;
  else
    Exit;
  end;
  Key := 0;
  if cur <> FKeyIndex then
  begin
    FKeyIndex := cur;
    Invalidate;
  end;
end;

{ Swap in the resize cursor over a divider and put the caller's own cursor back on the
  way out -- mirrors TTyListView.SetDividerCursor. }
procedure TTyCustomHeaderControl.SetResizeCursor(AOn: Boolean);
begin
  if AOn = FCursorOverridden then Exit;
  if AOn then
  begin
    FSavedCursor := Cursor;
    Cursor := crHSplit;
  end
  else
    Cursor := FSavedCursor;
  FCursorOverridden := AOn;
end;

procedure TTyCustomHeaderControl.MouseLeave;
begin
  inherited MouseLeave;
  if FHotIndex <> -1 then
  begin
    FHotIndex := -1;
    Invalidate;
  end;
  SetResizeCursor(False);
end;

end.
