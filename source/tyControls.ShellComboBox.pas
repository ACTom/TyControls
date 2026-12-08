unit tyControls.ShellComboBox;

{ A "look in" combo: the field shows the current directory's clean label (with its
  drive/folder glyph), and the drop-down lists the directory's breadcrumb ancestor
  chain (root -> current, indented by depth, each with a glyph) followed by the other
  roots (drives / places). Picking a row navigates the host to that directory.

  Locked to csDropDownList (pick-only): an editable csDropDown popup prefix-FILTERS its
  rows, so the visible row index would no longer line up with the model array (the
  ColorBox lesson). Each row carries its 0-based model index in Items.Objects[]
  (TObject(PtrInt(i))); the picked path is read back through it.

  ICONS: a depth-0 row is always a root (drive glyph); a deeper breadcrumb row is a
  folder (folder glyph). The glyphs are fixed-palette CONTENT icons (a folder vs a
  drive), authored in a private TTyImageCollection and index-addressed through a
  TTyVirtualImageList -- same theme-exemption rationale as TTyShellTreeView /
  TTyShellListView (the ctor runs before the Controller/theme is resolved). Hierarchy is
  shown by PIXEL indentation in the row draw, not by leading spaces in the item text. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Graphics,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter,
  tyControls.ComboBox, tyControls.ListBox, tyControls.ImageCollection,
  tyControls.FileSystem, tyControls.ShellPlaces, tyControls.ShellIcons;

const
  TyLookInIconSize   = 16;   { icon-list edge, px; 128px masters render down to this }
  TyLookInDriveGlyph = 0;    { a depth-0 row (a root) }
  TyLookInFolderGlyph = 1;   { a deeper breadcrumb row (a folder) }
  TyLookInPlaceGlyphs = 2;   { #246: the first place picture (TyPlaceIconIndex's base) }
  { #445: the first drive-kind picture (TyDriveIconIndex's base), after the nine places. }
  TyLookInDriveKindGlyphs = TyLookInPlaceGlyphs + 9;

type
  { One look-in row: a navigable Path, a friendly Display label, and its Depth in the
    breadcrumb chain (0 = a root; other roots appended after the chain are also Depth 0). }
  TTyLookInPlace = record
    Path, Display: string;
    Depth: Integer;
    { #245: one of the user's common folders, listed as a place. At Depth 0 like a root,
      but a folder: it takes the folder glyph. }
    Folder: Boolean;
    { #246: a place of a places list, with the picture it has there. fpiByKind -- the zero
      value -- on every other row: the depth and Folder decide, as before. }
    Icon: TTyFsPlaceIcon;
    { #445: what kind of drive a root row is, which picks its picture. fdtUnknown -- the zero
      value, and what the pure functions below leave -- is the plain drive; the combo fills
      it in for its own rows (TyFsDriveTypeOf). }
    DriveType: TTyFsDriveType;
  end;
  TTyLookInPlaceArray = array of TTyLookInPlace;

{ The look-in rows for directory ADir: first the breadcrumb chain (TyFsBreadcrumb, one
  row per crumb, Depth 0..N), then every TyFsRoots root whose Path differs from the
  chain's own root crumb (so the current drive/root is not listed twice), each Depth 0.

  Each crumb's Display is a friendly label: the matching TyFsRoots.Display when a root's
  Path SameFileName's the crumb; else ExtractFileName(ExcludeTrailingPathDelimiter(crumb));
  else the crumb verbatim (a bare drive root 'C:\'). ADir = '' yields only the roots. }
function TyLookInPlaces(const ADir: string): TTyLookInPlaceArray; overload;
{ #245: the same with AFolders -- the user's common folders -- listed between the chain and
  the other roots, each a Depth 0 row under its Display name and marked Folder. A folder
  that is also on the chain is listed all the same: the list of places does not change with
  the directory, so a place is always found on the same row from the end. }
function TyLookInPlaces(const ADir: string; const AFolders: TTyFsRootArray): TTyLookInPlaceArray; overload;
{ #246: the chain, and then the places of APlaces as they stand there -- each a Depth 0 row
  under its Caption and with its picture -- in place of the common folders and the roots.
  The one place left out is a drive (or the file system's root) that is the chain's own
  root: that row is there already. (A name of its own, not a third overload: a literal
  nil for the folders of the second would no longer say which one is meant.) }
function TyLookInPlacesFrom(const ADir: string; APlaces: TTyFilePlaces): TTyLookInPlaceArray;

type
  TTyCustomShellComboBox = class(TTyCustomComboBox)
  private
    FDirectory: string;             { current directory, trailing-separator-normalised }
    FPlaces: TTyLookInPlaceArray;   { the model behind the current Items; row <-> Objects[]=PtrInt(index) }
    FUpdating: Boolean;             { set while SetDirectory rebuilds Items, so DoSelect
                                      does not misfire OnSelectPath during the repopulate }
    FOnSelectPath: TNotifyEvent;
    FIcons: TTyImageCollection;     { owned; the 128px folder/drive BGRA masters }
    FImages: TTyVirtualImageList;   { owned; the glyph list the popup + field draw from }
    FShowPlaces: Boolean;           { #245: the user's common folders after the chain }
    FFolders: TTyFsRootArray;       { those folders as BuildPlaces last listed them: the field
                                      is painted from this, not from a look at the disk }
    FCustomPlaces: TTyFilePlaces;   { #246: owned; the places SetPlaces gave, nil when none }
    FShowVolumeLabels: Boolean;     { #445: 'Data (D:)' for a drive with a label }
    FUseSystemIcons: Boolean;       { #446 }
    FSysPictures: TTyShellSystemPictures;   { owned; made the first time it is needed }
    FSysIcons: array of Integer;    { per row of FPlaces: its system picture, -1 none }
    procedure SetUseSystemIcons(AValue: Boolean);
    procedure MapSystemIcons;
    procedure SetShowVolumeLabels(AValue: Boolean);
    { #445: the drive rows of FPlaces get their kind and, with ShowVolumeLabels, their label. }
    procedure DescribeDrives;
    procedure SetShowPlaces(AValue: Boolean);
    procedure SetDirectory(const AValue: string);
    { Rebuild Items from FDirectory: its breadcrumb, then the other roots. }
    procedure BuildPlaces;
    procedure BuildGlyphs;
  protected
    { A row was committed by the user. Navigate to its path (rebuild + reselect) and fire
      OnSelectPath when the path actually changed. }
    procedure DoSelect; override;
    { Draw the current directory's glyph + clean label (no indentation) into the field. }
    procedure PaintFieldContent(P: TTyPainter; const ATextRect: TRect; const AStyle: TTyStyleSet); override;
    { The drop-down list draws each row's glyph + indented label. }
    function CreatePopupList: TTyCustomListBox; override;
    { #245. The common folders the drop-down lists as places: TyFsKnownFolders with
      ShowPlaces, none without. Virtual so a descendant can list places of its own. }
    function KnownFolders: TTyFsRootArray; virtual;
    { What the closed field shows for the current directory: the name of the place it is,
      else a root's label, else the folder's own name. }
    function FieldCaption: string;
    { The picture beside it: the place's own when the directory is a place of SetPlaces,
      else a drive for a root and a folder for the rest. }
    function FieldGlyph: Integer;
    { Always pick-only -- ignore any attempt to make the field editable. }
    procedure SetStyle(AValue: TTyComboBoxStyle); override;
    { #163: the rows are the file system's, made again from Directory -- rows an older form file
      carries are dropped. }
    procedure Loaded; override;
    { #445. The kind of the drive at ARoot, and its volume label: TyFsDriveTypeOf and
      TyFsVolumeLabel. Virtual so a descendant can answer for drives the platform does not
      describe (or describes slowly) -- a network share's own name, say. }
    function DriveTypeOf(const ARoot: string): TTyFsDriveType; virtual;
    function VolumeLabelOf(const ARoot: string): string; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The Path of the currently-selected row (via Objects[] -> FPlaces), else FDirectory. }
    function SelectedPath: string;
    { The Depth of model row AModel (0 when out of range) -- the popup list reads it to
      pick each row's glyph + indentation. }
    function DepthOfModel(AModel: Integer): Integer;
    { The glyph index for a row at ADepth: a root (0) is a drive, deeper is a folder. }
    function GlyphForDepth(ADepth: Integer): Integer;
    { The glyph index of model row AModel: as GlyphForDepth says, except that a common
      folder listed as a place is a folder though it sits at depth 0 (#245). }
    function GlyphOfModel(AModel: Integer): Integer;
    { #245. List the user's common folders -- Desktop, Documents, Downloads, Pictures,
      Music, Videos, those that exist -- in the drop-down, after the levels of the current
      path and before the other roots. Off by default; the file dialogs turn it on.

      PUBLIC, not published: the 3.0 line adds no published properties. Set it in code. }
    property ShowPlaces: Boolean read FShowPlaces write SetShowPlaces;
    { #246. Lists APlaces -- a copy of it -- after the levels of the current path, in place
      of the common folders and the roots: the drop-down of a file dialog offers what its
      places pane offers. nil goes back to the folders and roots. }
    procedure SetPlaces(APlaces: TTyFilePlaces);
    { The glyph list the popup rows + the field draw from (fixed-palette folder/drive). }
    property LookInImages: TTyVirtualImageList read FImages;
    { The current directory. Writing it rebuilds the drop-down and selects the current-dir
      row; fires no event. Early-exits when the new path SameFileName's the current one
      (re-entrancy guard: DoSelect -> SetDirectory -> host navigates -> host sets Directory
      back -> must not loop). }
    property Directory: string read FDirectory write SetDirectory;
    { #445. Show a drive with its volume label, as Explorer does: 'Data (D:)' rather than
      'D:'. A drive with no label keeps its name alone; a network drive shows the share it is
      mapped to. Windows only -- a mounted volume elsewhere is already listed under its name.

      Off by default, so a combo on an existing form reads as it did. Asking a drive for its
      label touches it (the floppy drives A: and B: are never asked), so the labels are read
      when the drop-down is made again -- when Directory changes -- not on every paint. }
    property ShowVolumeLabels: Boolean read FShowVolumeLabels write SetShowVolumeLabels
      default False;
    { #446. Draw each row with the system's own picture -- a drive as Explorer or the Finder
      draws it, a common folder as itself, a folder further down as the system's folder --
      instead of the library's. Linux and the other platforms keep the library's, as does any
      row the system has no picture for. Off by default: the library's pictures are drawn to
      sit in every theme, and a form keeps its look. The system is asked once per place and
      once for folders, and the answers are kept for the whole program. }
    property UseSystemIcons: Boolean read FUseSystemIcons write SetUseSystemIcons
      default False;
    { The user picked a place -- the host navigates to SelectedPath. }
    property OnSelectPath: TNotifyEvent read FOnSelectPath write FOnSelectPath;
  end;

  { TTyShellComboBox publishes TTyCustomShellComboBox's properties; everything lives in TTyCustomShellComboBox. }
  TTyShellComboBox = class(TTyCustomShellComboBox)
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
    property Style;
    property ItemHeight;
    property ItemWidth;
    property TextHint;
    property OnDrawItem;
    property OnMeasureItem;
    property OnChange;
    property OnSelect;
    property OnDropDown;
    property OnCloseUp;
    property OnGetItems;
    property Align;
    property Anchors;
    property Directory;
    property OnSelectPath;
    property ShowVolumeLabels;
    property UseSystemIcons;
  end;

implementation

uses
  LazFileUtils;   { ChompPathDelim }

{ A friendly label for APath given a roots snapshot: a matching root's Display, else the
  leaf name, else the path verbatim. Shared by TyLookInPlaces and PaintFieldContent. }
function TyLookInLabelFor(const APath: string; const ARoots: TTyFsRootArray): string;
var
  i: Integer;
begin
  for i := 0 to High(ARoots) do
    if SameFileName(ARoots[i].Path, APath) then
      Exit(ARoots[i].Display);
  Result := ExtractFileName(ExcludeTrailingPathDelimiter(APath));
  if Result = '' then
    Result := APath;
end;

function TyLookInPlaces(const ADir: string): TTyLookInPlaceArray;
begin
  Result := TyLookInPlaces(ADir, nil);
end;

function TyLookInPlaces(const ADir: string; const AFolders: TTyFsRootArray): TTyLookInPlaceArray;
var
  crumbs: TStringArray;
  roots: TTyFsRootArray;
  i, n: Integer;
  firstCrumb: string;
begin
  Result := nil;
  n := 0;
  crumbs := TyFsBreadcrumb(ADir);
  roots := TyFsRoots;
  { 1. The breadcrumb chain: root -> current, Depth = position in the chain. }
  for i := 0 to High(crumbs) do
  begin
    SetLength(Result, n + 1);
    Result[n].Path := crumbs[i];
    Result[n].Display := TyLookInLabelFor(crumbs[i], roots);
    Result[n].Depth := i;
    Result[n].Folder := False;
    Inc(n);
  end;
  { 1b. The user's common folders (#245), by name, at the left edge. }
  for i := 0 to High(AFolders) do
  begin
    SetLength(Result, n + 1);
    Result[n].Path := AFolders[i].Path;
    Result[n].Display := AFolders[i].Display;
    Result[n].Depth := 0;
    Result[n].Folder := True;
    Inc(n);
  end;
  { 2. The other roots (Path <> the chain's own root crumb), Depth 0. }
  if Length(crumbs) > 0 then
    firstCrumb := crumbs[0]
  else
    firstCrumb := '';
  for i := 0 to High(roots) do
  begin
    if (firstCrumb <> '') and SameFileName(roots[i].Path, firstCrumb) then
      Continue;
    SetLength(Result, n + 1);
    Result[n].Path := roots[i].Path;
    Result[n].Display := roots[i].Display;
    Result[n].Depth := 0;
    Result[n].Folder := False;
    Inc(n);
  end;
end;

function TyLookInPlacesFrom(const ADir: string; APlaces: TTyFilePlaces): TTyLookInPlaceArray;
var
  crumbs: TStringArray;
  roots: TTyFsRootArray;
  i, n: Integer;
  firstCrumb: string;
  place: TTyFilePlace;
begin
  Result := nil;
  n := 0;
  crumbs := TyFsBreadcrumb(ADir);
  roots := TyFsRoots;
  { 1. The chain, as in the other two. }
  for i := 0 to High(crumbs) do
  begin
    SetLength(Result, n + 1);
    Result[n].Path := crumbs[i];
    Result[n].Display := TyLookInLabelFor(crumbs[i], roots);
    Result[n].Depth := i;
    Inc(n);
  end;
  if Length(crumbs) > 0 then firstCrumb := crumbs[0] else firstCrumb := '';
  { 2. The places. }
  if APlaces = nil then Exit;
  for i := 0 to APlaces.Count - 1 do
  begin
    place := APlaces[i];
    if (place.Icon = fpiDrive) and (firstCrumb <> '') and SameFileName(place.Path, firstCrumb) then
      Continue;
    SetLength(Result, n + 1);
    Result[n].Path := place.Path;
    Result[n].Display := place.Caption;
    Result[n].Depth := 0;
    Result[n].Folder := place.Icon <> fpiDrive;
    Result[n].Icon := place.Icon;
    Inc(n);
  end;
end;

{ Draw one look-in row into ARect on P.Bitmap: the row is indented ADepth levels, then an
  optional glyph (AGlyphIndex in AImages), then the label. The field calls this with
  ADepth = 0 (no indent) but the current dir's own glyph. Mirrors TyDrawAdvancedRow. }
procedure TyDrawLookInRow(P: TTyPainter; const ARect: TRect; const AText: string;
  AGlyphIndex, ADepth: Integer; AImages: TTyVirtualImageList; const AStyle: TTyStyleSet;
  AFontSize: Integer);
var
  x, sz, rowH, pad: Integer;
  bmp: TBGRABitmap;
  textR: TRect;
begin
  pad := P.Scale(4);
  rowH := ARect.Bottom - ARect.Top;
  x := ARect.Left + pad + ADepth * P.Scale(14);   { pixel indentation per depth level }
  if (AImages <> nil) and (AGlyphIndex >= 0) and (AGlyphIndex < AImages.Count) then
  begin
    sz := rowH - P.Scale(8);
    if sz < P.Scale(8) then sz := P.Scale(8);
    { Borrowed, do NOT free. Rendered for the layer (Dev(sz)), placed in its sz layout square. }
    bmp := AImages.CachedIndex(AGlyphIndex, P.Dev(sz));
    if bmp <> nil then
      P.DrawGlyphBitmap(Rect(x, ARect.Top + (rowH - sz) div 2, x + sz,
        ARect.Top + (rowH - sz) div 2 + sz), bmp);
    x := x + sz + pad;
  end;
  textR := Rect(x, ARect.Top, ARect.Right - pad, ARect.Bottom);
  P.DrawText(textR, AText, AStyle.FontName, AFontSize, AStyle.FontWeight,
    AStyle.TextColor, taLeftJustify, tlCenter, True);
end;

type
  { Drop-down list for TTyShellComboBox: draws each row's glyph + indented label via the
    TTyListBox.PaintItemContent hook. Its Owner is the combo (CreatePopupList does
    Create(Self)); it reads each row's model index from its own Objects[] (copied from the
    combo via Items.Assign) and asks the combo for the depth + glyph + image list. }
  TTyShellComboPopupList = class(TTyComboPopupList)
  protected
    procedure PaintItemContent(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
  end;

procedure TTyShellComboPopupList.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var
  combo: TTyCustomShellComboBox;
  model, depth: Integer;
begin
  { Owner-draw first: the glyph branch below replaces the whole row, so an inherited call
    would be too late. Inert unless the combo has both an owner-draw Style and a handler. }
  if TyComboCollectRowOwnerDraw(Self, ARowRect, AIndex) then Exit;
  if Owner is TTyCustomShellComboBox then
  begin
    combo := TTyCustomShellComboBox(Owner);
    model := PtrInt(Items.Objects[AIndex]);
    depth := combo.DepthOfModel(model);
    TyDrawLookInRow(P, ARowRect, Items[AIndex], combo.GlyphOfModel(model), depth,
      combo.LookInImages, AStyle, ResolveFontSize(AStyle));
  end
  else
    inherited PaintItemContent(P, ARowRect, AIndex, AStyle);
end;

{ TTyCustomShellComboBox }

constructor TTyCustomShellComboBox.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { #163: the rows are generated; written to the form file too they were a stale, editable
    copy of the file system. }
  FItemsStreamed := False;
  BuildGlyphs;
  { #163: Directory = '' lists the roots -- the drives -- as it does under any directory;
    SetDirectory('') finds nothing to change, so the drop-down stayed empty. }
  BuildPlaces;
end;

procedure TTyCustomShellComboBox.Loaded;
begin
  inherited Loaded;
  BuildPlaces;
end;

destructor TTyCustomShellComboBox.Destroy;
begin
  FSysPictures.Free;   { borrows FIcons / FImages.Names: goes first }
  FImages.Free;
  FIcons.Free;
  FCustomPlaces.Free;
  inherited Destroy;
end;

{ Build a folder glyph + a drive glyph as 128px BGRA masters in a private
  TTyImageCollection, exposed index-addressed through a TTyVirtualImageList. Fixed
  palette (content icons, not theme tokens); the order matches the TyLookIn*Glyph
  constants: drive (0), folder (1). }
procedure TTyCustomShellComboBox.BuildGlyphs;
const
  G = 128;

  function Shade(const C: TBGRAPixel; AFactor: Single): TBGRAPixel;
  begin
    Result := BGRA(Round(C.red * AFactor), Round(C.green * AFactor),
                   Round(C.blue * AFactor), C.alpha);
  end;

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

begin
  FIcons := TTyImageCollection.Create(nil);
  AddDrive('drive',   BGRA(96, 116, 150));    { steel blue  -> TyLookInDriveGlyph (0) }
  AddFolder('folder', BGRA(226, 176, 66));    { warm amber  -> TyLookInFolderGlyph (1) }

  FImages := TTyVirtualImageList.Create(nil);
  FImages.Collection := FIcons;
  FImages.Names.Text := 'drive' + LineEnding + 'folder';
  { #246: the place pictures after the two, from TyLookInPlaceGlyphs on. }
  TyAddPlaceIcons(FIcons, FImages.Names);
  { #445: the kinds of drive after those, from TyLookInDriveKindGlyphs on. }
  TyAddDriveIcons(FIcons, FImages.Names);
end;

function TTyCustomShellComboBox.DepthOfModel(AModel: Integer): Integer;
begin
  if (AModel >= 0) and (AModel <= High(FPlaces)) then
    Result := FPlaces[AModel].Depth
  else
    Result := 0;
end;

function TTyCustomShellComboBox.GlyphOfModel(AModel: Integer): Integer;
var
  kind: Integer;
begin
  { #446: the system's picture of the row, where it gave one. }
  if FUseSystemIcons and (AModel >= 0) and (AModel <= High(FSysIcons))
     and (FSysIcons[AModel] >= 0) then
    Exit(FSysIcons[AModel]);
  { #445: a drive of a kind with a picture of its own -- a USB stick, a network drive, an
    optical one -- is drawn as that kind, whether it is listed as a root or as a place. }
  if (AModel >= 0) and (AModel <= High(FPlaces)) and not FPlaces[AModel].Folder
     and (FPlaces[AModel].Icon in [fpiByKind, fpiDrive]) then
  begin
    kind := TyDriveIconIndex(FPlaces[AModel].DriveType, TyLookInDriveKindGlyphs);
    if kind >= 0 then Exit(kind);
  end;
  if (AModel >= 0) and (AModel <= High(FPlaces)) and (FPlaces[AModel].Icon <> fpiByKind) then
    Result := TyPlaceIconIndex(FPlaces[AModel].Icon, TyLookInPlaceGlyphs)
  else if (AModel >= 0) and (AModel <= High(FPlaces)) and FPlaces[AModel].Folder then
    Result := TyLookInFolderGlyph
  else
    Result := GlyphForDepth(DepthOfModel(AModel));
end;

function TTyCustomShellComboBox.KnownFolders: TTyFsRootArray;
begin
  if FShowPlaces then
    Result := TyFsKnownFolders
  else
    Result := nil;
end;

function TTyCustomShellComboBox.FieldCaption: string;
var
  i: Integer;
begin
  { In a place, the field says the place's name -- the one it was picked by. }
  if FCustomPlaces <> nil then
  begin
    i := FCustomPlaces.IndexOf(FDirectory);
    if i >= 0 then Exit(FCustomPlaces[i].Caption);
  end;
  for i := 0 to High(FFolders) do
    if SameFileName(FFolders[i].Path, FDirectory) then
      Exit(FFolders[i].Display);
  { #445: the current directory's row says it as the drop-down does -- with its volume label
    when it is a drive and ShowVolumeLabels is on. Read from the rows, never from the drive:
    this runs on every paint. }
  for i := 0 to High(FPlaces) do
    if SameFileName(FPlaces[i].Path, FDirectory) then
      Exit(FPlaces[i].Display);
  Result := TyLookInLabelFor(FDirectory, TyFsRoots);
end;

function TTyCustomShellComboBox.FieldGlyph: Integer;
var
  i, model: Integer;
begin
  { #446: the current row's system picture first -- the place's own included. }
  if FUseSystemIcons and (ItemIndex >= 0) and (ItemIndex < Items.Count) then
  begin
    model := PtrInt(Items.Objects[ItemIndex]);
    if (model >= 0) and (model <= High(FSysIcons)) and (FSysIcons[model] >= 0) then
      Exit(FSysIcons[model]);
  end;
  if FCustomPlaces <> nil then
  begin
    i := FCustomPlaces.IndexOf(FDirectory);
    if i >= 0 then Exit(TyPlaceIconIndex(FCustomPlaces[i].Icon, TyLookInPlaceGlyphs));
  end;
  { The current dir is always the last breadcrumb -> a valid selected row -> its depth
    (and, at a drive, the drive's kind -- #445) picks the glyph. }
  if (ItemIndex >= 0) and (ItemIndex < Items.Count) then
    Result := GlyphOfModel(PtrInt(Items.Objects[ItemIndex]))
  else
    Result := GlyphForDepth(1);   { fall back to a folder glyph }
end;

procedure TTyCustomShellComboBox.SetUseSystemIcons(AValue: Boolean);
begin
  if FUseSystemIcons = AValue then Exit;
  FUseSystemIcons := AValue;
  MapSystemIcons;
  Invalidate;
end;

procedure TTyCustomShellComboBox.MapSystemIcons;
var
  i: Integer;
begin
  SetLength(FSysIcons, Length(FPlaces));
  for i := 0 to High(FSysIcons) do FSysIcons[i] := -1;
  if not FUseSystemIcons or not TySystemIconsAvailable then Exit;
  if FSysPictures = nil then
    FSysPictures := TTyShellSystemPictures.Create(FIcons, FImages.Names);
  FSysPictures.BeginBatch;
  try
    { A row at the left edge is a drive, a place or a root: its own picture. A level of the
      current path further in is a folder like any other. }
    for i := 0 to High(FPlaces) do
      FSysIcons[i] := FSysPictures.IndexFor(FPlaces[i].Path, True, FPlaces[i].Depth = 0);
  finally
    FSysPictures.EndBatch;
  end;
end;

procedure TTyCustomShellComboBox.SetShowVolumeLabels(AValue: Boolean);
begin
  if FShowVolumeLabels = AValue then Exit;
  FShowVolumeLabels := AValue;
  BuildPlaces;
end;

procedure TTyCustomShellComboBox.DescribeDrives;
var
  roots: TTyFsRootArray;
  i, j: Integer;
  isDrive: Boolean;
begin
  roots := TyFsRoots;
  for i := 0 to High(FPlaces) do
  begin
    if (FPlaces[i].Depth <> 0) or FPlaces[i].Folder then Continue;
    isDrive := False;
    for j := 0 to High(roots) do
      if (roots[j].Kind in [rkDrive, rkRoot, rkVolume])
         and SameFileName(ChompPathDelim(roots[j].Path), ChompPathDelim(FPlaces[i].Path)) then
      begin
        isDrive := True;
        Break;
      end;
    if not isDrive then Continue;
    FPlaces[i].DriveType := DriveTypeOf(FPlaces[i].Path);
    { Only a row that shows the drive's bare name: a places list may have given it a caption
      of its own, and that stays. }
    if FShowVolumeLabels and (FPlaces[i].Display = TyFsRootName(FPlaces[i].Path)) then
      FPlaces[i].Display := TyFsVolumeCaption(FPlaces[i].Path, VolumeLabelOf(FPlaces[i].Path));
  end;
end;

function TTyCustomShellComboBox.DriveTypeOf(const ARoot: string): TTyFsDriveType;
begin
  Result := TyFsDriveTypeOf(ARoot);
end;

function TTyCustomShellComboBox.VolumeLabelOf(const ARoot: string): string;
begin
  Result := TyFsVolumeLabel(ARoot);
end;

procedure TTyCustomShellComboBox.SetPlaces(APlaces: TTyFilePlaces);
begin
  if APlaces = nil then
    FreeAndNil(FCustomPlaces)
  else
  begin
    if FCustomPlaces = nil then FCustomPlaces := TTyFilePlaces.Create;
    FCustomPlaces.Assign(APlaces);
  end;
  BuildPlaces;
end;

procedure TTyCustomShellComboBox.SetShowPlaces(AValue: Boolean);
begin
  if FShowPlaces = AValue then Exit;
  FShowPlaces := AValue;
  BuildPlaces;
end;

function TTyCustomShellComboBox.GlyphForDepth(ADepth: Integer): Integer;
begin
  if ADepth = 0 then
    Result := TyLookInDriveGlyph
  else
    Result := TyLookInFolderGlyph;
end;

function TTyCustomShellComboBox.SelectedPath: string;
var
  modelIdx: Integer;
begin
  if (ItemIndex >= 0) and (ItemIndex < Items.Count) then
  begin
    modelIdx := PtrInt(Items.Objects[ItemIndex]);
    if (modelIdx >= 0) and (modelIdx <= High(FPlaces)) then
      Exit(FPlaces[modelIdx].Path);
  end;
  Result := FDirectory;
end;

procedure TTyCustomShellComboBox.SetDirectory(const AValue: string);
var
  p2: string;
begin
  { #247. No trailing delimiter -- EXCEPT on a root, which is not a root without it: 'C:' is
    the current directory of drive C, and '/' less its slash is nothing. ExcludeTrailing-
    PathDelimiter did not make the exception, so at a drive's root the row of the current
    path was built from 'C:', matched none of the roots, and the drive was listed twice. }
  p2 := ChompPathDelim(Trim(AValue));
  { Re-entrancy guard: navigating back to the same directory must not rebuild + loop. }
  if SameFileName(p2, FDirectory) then
    Exit;
  FDirectory := p2;
  BuildPlaces;
end;

procedure TTyCustomShellComboBox.BuildPlaces;
var i, sel: Integer;
begin
  FUpdating := True;
  BeginQuietChange;   { #145: writing Directory fires no event, as the documentation says }
  try
    if FCustomPlaces <> nil then
    begin
      FFolders := nil;
      FPlaces := TyLookInPlacesFrom(FDirectory, FCustomPlaces);
    end
    else
    begin
      FFolders := KnownFolders;
      FPlaces := TyLookInPlaces(FDirectory, FFolders);
    end;
    DescribeDrives;   { #445 }
    MapSystemIcons;   { #446 }
    Items.Clear;
    { Plain Display -- hierarchy is drawn as pixel indentation from Depth (via Objects[]),
      not as leading spaces in the item text. }
    for i := 0 to High(FPlaces) do
      Items.AddObject(FPlaces[i].Display, TObject(PtrInt(i)));
    { Select the row whose Path is the current directory (the last breadcrumb); -1 if none. }
    sel := -1;
    for i := 0 to High(FPlaces) do
      if SameFileName(FPlaces[i].Path, FDirectory) then
      begin
        sel := i;
        Break;
      end;
    ItemIndex := sel;
  finally
    EndQuietChange;
    FUpdating := False;
  end;
  Invalidate;
end;

procedure TTyCustomShellComboBox.DoSelect;
var
  modelIdx: Integer;
  picked: string;
begin
  inherited DoSelect;   { preserve base OnSelect semantics }
  if FUpdating then
    Exit;
  if (ItemIndex < 0) or (ItemIndex >= Items.Count) then
    Exit;
  modelIdx := PtrInt(Items.Objects[ItemIndex]);
  if (modelIdx < 0) or (modelIdx > High(FPlaces)) then
    Exit;
  picked := FPlaces[modelIdx].Path;
  if not SameFileName(picked, FDirectory) then
  begin
    SetDirectory(picked);   { rebuild; its own early-exit prevents a second pass }
    if Assigned(FOnSelectPath) then
      FOnSelectPath(Self);
  end;
end;

procedure TTyCustomShellComboBox.PaintFieldContent(P: TTyPainter; const ATextRect: TRect;
  const AStyle: TTyStyleSet);
begin
  if FDirectory = '' then
  begin
    inherited PaintFieldContent(P, ATextRect, AStyle);
    Exit;
  end;
  { The field itself is never indented (ADepth = 0). }
  TyDrawLookInRow(P, ATextRect, FieldCaption, FieldGlyph, 0, FImages, AStyle,
    ResolveFontSize(AStyle));
end;

function TTyCustomShellComboBox.CreatePopupList: TTyCustomListBox;
begin
  Result := TTyShellComboPopupList.Create(Self);
end;

procedure TTyCustomShellComboBox.SetStyle(AValue: TTyComboBoxStyle);
begin
  { Pick-only, and ONLY pick-only: a FILTERED editable popup would desync the row<->place
    mapping, so the edit box is what has to go. Owner-draw is a different question and used
    to be lost with it, because this flattened every value to csDropDownList. }
  inherited SetStyle(TyComboStylePickOnly(AValue));
end;

initialization
  { So a .lfm that streams a TTyShellComboBox resolves the class. }
  RegisterClass(TTyShellComboBox);

end.
