unit tyControls.ImageDraw;
{$mode objfpc}{$H+}

{ The ONE two-path image draw. Every image-list property in this library is typed
  TCustomImageList now, so a list may be OURS (TTyVirtualImageList -- renders on demand at any
  pixel size) or anything else (a baked LCL list -- serves its registered resolutions). This is
  the single place that tells the two apart, written once because each of the traps below cost
  this library a shipped bug when it was written per call site:

  * the polarity trap. Ghosted and Enabled are negations, both Boolean, and an overload
    differing only in the sense of one has shipped the "every icon disabled" bug twice
    (ImageCollection.pas, TreeView, Menu). Encoded here as a TABLE indexed by Ghosted, so there
    is no `not` left to drop.

  * the EndPaint ordering rule. The baked branch is a GDI blit; TTyPainter.EndPaint alpha-blits
    the whole BGRA layer over the canvas afterwards and erases anything drawn to the DC before
    it. So TyDrawImage is a POST-EndPaint call. TyPutImage is the in-layer fast path for the Ty
    branch during the paint, and its Boolean result tells the caller when a baked icon is still
    owed to the post-EndPaint pass.

  * the measure trap. TCustomImageList's ResolutionForPPI/SizeForPPI CREATE a scaled resolution
    for any width they do not already have -- so a layout pass written the obvious way grows the
    host's image list, permanently, once per distinct pixel size a control ever computes
    (measured 4 -> 5 for one 20px request against [16,24,32,48]). The measure helper here only
    ever reads (WidthForPPI/HeightForPPI bottom out in FData.Find), and the DRAW helper routes
    through FindResolution -- it never hands a raw pixel size to ResolutionForPPI.

  * the ink. An icon-font glyph of our list has no colour of its own (GlyphColor left at
    TyGlyphColorDefault): it is drawn in AInk, the colour of the text the caller draws beside
    it for that row's state -- normal, selected, hot, disabled. Every draw here takes it, last
    and optional, so the rule is written once: an image from a collection keeps its own colours
    unless its list has TintImages (then it is a mask and takes the ink exactly as a glyph
    does -- the list answers that through TakesHostInk, nothing here asks where an item came
    from), a glyph whose list names a GlyphColor keeps that colour in every host, and without an ink
    (the default, and always for a baked list) such a glyph is opaque black. A glyph drawn in
    the ink is not faded by AGhosted as well -- the ink of an unavailable row is already its
    unavailable ink; where the row is ghosted and its text is not (a cut item), pass
    TyGhostInk of the text colour.

  * the disabled look (#421). AGhosted draws what the LIST says a disabled host shows:
    TTyVirtualImageList.RenderDisabledIndex -- its paired picture (DisabledSuffix) as it is, or
    the image faded to its DisabledOpacity and grey with DisabledGrayscale. So one list set up
    once disables the same way in every control that draws it. A foreign list keeps LCL's own
    disabled effect (gdeDisabled). }

interface

uses
  Classes, SysUtils, Types, Graphics, ImgList, GraphType, LCLType,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.ImageCollection, tyControls.Painter;

const
  { LCL's EffectMap (imglist.inc) written BACKWARDS: it indexes by Enabled, this library carries
    Ghosted, and the two are negations. A table, not a `not`, is the whole point. }
  TyGhostEffect: array[Boolean] of TGraphicsDrawEffect = (gdeNormal, gdeDisabled);

{ True when AList is a BAKED list (a stock LCL TImageList, TLCLGlyphs -- anything not ours).
  nil is not baked: there is nothing to defer to a post-EndPaint pass. Ask once per paint. }
function TyImageIsBaked(AList: TCustomImageList): Boolean;

{ How many indices AList has, asked of the branch that will draw it: Names.Count for ours, the
  baked slot count otherwise. 0 for nil. Use this to bounds-check, never the raw .Count -- the
  two disagree during the window before a bake completes. }
function TyImageCount(AList: TCustomImageList): Integer;

{ Name <-> index resolution, the SINGLE place that judges the list's type for it. Names live only
  on ours: TTyVirtualImageList carries an ordered Names list and a name outlives a reorder, which
  is why a control keeps the NAME as its durable icon state and treats the index as a view. A
  foreign TCustomImageList has no names, so both helpers are inert against one -- IndexOfName
  returns -1 and NameOfIndex returns '', and a control that only ever set an index keeps working
  by index. Case-sensitive, matching TTyVirtualImageList.IndexOf. }
function TyImageIndexOfName(AList: TCustomImageList; const AName: string): Integer;
function TyImageNameOfIndex(AList: TCustomImageList; AIndex: Integer): string;

{ The size an icon will ACTUALLY occupy in device px if you ask for APreferredPx at APPI.
  (0,0) means reserve no slot: nil, or a baked list with no images. NON-MUTATING -- this is
  why it uses WidthForPPI/HeightForPPI and never SizeForPPI. Safe from a layout pass. }
function TyImageSizePx(AList: TCustomImageList; APreferredPx, APPI: Integer): TSize;

{ THE helper. Draw item AIndex of AList onto ACanvas, centred in the ASizePx square at (AX,AY).
  MUST be called AFTER TTyPainter.EndPaint (the baked branch is a GDI blit EndPaint would
  erase). AGhosted, never AEnabled. AInk: the unit header, "the ink". Guards nil canvas, nil
  list, bad index, empty slot, zero slot; never raises. }
procedure TyDrawImage(ACanvas: TCanvas; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx, APPI: Integer; AGhosted: Boolean; AInk: TTyColor = TyGlyphColorDefault);

{ The in-layer fast path, for the paint pass BEFORE EndPaint -- composited into ADest (pass
  P.Bitmap) with no GDI. RESULT IS NOT DECORATION: False means AList is baked and this icon is
  STILL UNDRAWN, so collect it and hand it to TyDrawImage after EndPaint. True means done,
  including the legitimate "nothing to draw" cases. }
function TyPutImage(ADest: TBGRABitmap; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx: Integer; AGhosted: Boolean; AInk: TTyColor = TyGlyphColorDefault): Boolean;

{ Draw item AIndex into ADest during the paint, BOTH branches in-layer -- for a control that
  has no post-EndPaint pass and would rather materialise a foreign list than grow a deferral
  array. See the body for the alpha caveat materialising carries (our own list never hits it).
  Centres in the ASizePx slot; guards everything; never raises. }
procedure TyBlitImage(ADest: TBGRABitmap; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx, APPI: Integer; AGhosted: Boolean; AInk: TTyColor = TyGlyphColorDefault);
{ TyBlitImage onto a painter's layer, with the position and size in LAYOUT pixels: they are
  mapped by the painter's device scale and the icon is taken at its raster PPI, so it stays
  sharp on a Retina layer (#83). At S = 1 it is TyBlitImage(P.Bitmap, ..., P.PPI, ...). }
procedure TyBlitImageScaled(P: TTyPainter; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx: Integer; AGhosted: Boolean; AInk: TTyColor = TyGlyphColorDefault);

{ AInk at the ghosted strength, for a row that is ghosted while its text is not (a cut item):
  a glyph drawn in the ink is not faded by AGhosted, so the fade goes into the ink and the
  glyph dims by as much as the images beside it. }
function TyGhostInk(AInk: TTyColor): TTyColor;
{ ARes's item AIndex into ADst (LAYOUT pixels) on ACanvas, drawing with AEffect. At S = 1 it is
  ARes.Draw at ADst's corner. At a device scale ARes is the resolution the caller picked for the
  raster PPI; an item not S times ADst's size is stretched to it (an unscaled list hands back
  its one size), and the result goes into ADst on a canvas in layout units, 1:1 at S times the
  place on one in device units (#83). }
procedure TyDrawResolutionScaled(ACanvas: TCanvas; const ARes: TScaledImageListResolution;
  AIndex: Integer; const ADst: TRect; AEffect: TGraphicsDrawEffect);
{ FOR THE TESTS: how many LCL-list icons have been scaled for a device scale, and how many are
  kept now. }
function TyForeignScaledBuildCount: Integer;
function TyForeignScaledCacheCount: Integer;

{ A fresh, CALLER-OWNED BGRABitmap of item AIndex at ASizePx, for a control that owns its own
  compositing (scales the image to fit, tiles it, ...) rather than blitting at a slot. Our list
  renders the vector; a foreign list is materialised. nil when there is nothing to draw. The
  caller frees it. }
function TyRenderImage(AList: TCustomImageList; AIndex, ASizePx, APPI: Integer;
  AGhosted: Boolean; AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap;
{ TyRenderImage for a painter's layer: ASizePx in LAYOUT pixels, the result in raster pixels --
  DeviceScale times the size the image has at S = 1 (#83). Our list renders the vector at that
  size; a foreign list hands its resolution for that size when it has one, else its S = 1
  bitmap stretched (the right size, if not the sharpest). The caller frees it. }
function TyRenderImageScaled(P: TTyPainter; AList: TCustomImageList; AIndex, ASizePx: Integer;
  AGhosted: Boolean; AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap;

{ The wrong-class guard of an image-list SETTER, asked before the value is touched as a list.
  A form file names a component for a TCustomImageList property, and FPC's reader assigns it
  WITHOUT checking its class (TReader.DoFixupReferences -> SetObjectProp): a 3.x form whose
  tool bar or glyph button says `Images = ImageCollection1` hands the setter a
  TTyImageCollection typed as an image list, and the first non-virtual TCustomImageList call on
  it (RegisterChanges) writes into a layout it does not have.

  True: AValue is nil or really a TCustomImageList, and the setter goes on. False: it is not,
  and the setter must leave the property as it is -- not store the reference, not register
  anything on it. At design time the refusal is noted for TyImageListWarningProc, which is
  called once per form, after the form is read, with every reference it refused (the text says
  what to do instead: a TTyVirtualImageList over that collection). At run time, or with no hook,
  the reference is dropped without a word. AHost is the component whose property it is, AProp
  the property's name, both only for the message. }
function TyAcceptImageList(AHost: TComponent; AValue: TObject; const AProp: string): Boolean;
{ For the Loaded of a component whose setters call TyAcceptImageList: the form it is in has
  been read, so the references refused in that form are handed to TyImageListWarningProc now
  (once; a second call for the same form finds nothing left). }
procedure TyImageListGuardLoaded(AHost: TComponent);

type
  { Told about the wrong-class image-list references refused while ARoot (a form, a frame, a
    data module in the designer) was read; AText is the whole message. }
  TTyImageListWarningProc = procedure(ARoot: TComponent; const AText: string);

var
  { Who shows the message about refused references -- design time only, and never this unit:
    it draws and must not open dialogs. tyControls.Form installs a handler for a TTyForm (its
    ShowDesignWarning) and the design-time package one for every other root; each passes on what
    it does not handle to the handler it replaced. nil = nobody, and the references are dropped
    without a word. }
  TyImageListWarningProc: TTyImageListWarningProc = nil;

type
  { #334. The icon a control keeps for itself, the 4.0 way (#308): Images + ImageName +
    ImageIndex. Written once for the glyph buttons and the edit button, which must agree on
    every rule below, rather than copied into each.

    The NAME is the durable state and the index is a view of it: reading ImageIndex answers
    ImageName's position in the list when the list knows the name, else the index last written.
    A written name supersedes any index written before it. An index written before there is a
    list to look it up in (a form read before the list is fixed up) stays PENDING and becomes a
    name once a list arrives -- or, for a list of ours with no name there yet, once that list
    changes. A list without names never gives one, and keeps drawing by the index.

    The host creates it BEFORE its inherited constructor (a paint or a layout pass may ask what
    is drawn while the control is being built), forwards Notification, calls Unlink before its
    inherited destructor and frees it after, and calls TyImageListGuardLoaded from Loaded.
    AOnChange runs whenever what is drawn may have changed; the host repaints. }
  TTyImageRef = class
  private
    FHost: TComponent;
    FOnChange: TNotifyEvent;
    FImages: TCustomImageList;
    FLink: TChangeLink;
    FImageName: string;
    { The index LAST WRITTEN. Not the icon while ImageName names one the list knows. }
    FImageIndex: Integer;
    { An ImageIndex write not yet turned into an ImageName. Cleared by a later ImageName write
      (the later write wins), so a later list can never overwrite a name. }
    FPending: Boolean;
    procedure Changed;
    procedure ListChanged(Sender: TObject);
    procedure SetImages(AValue: TCustomImageList);
    procedure SetImageName(const AValue: string);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
  public
    constructor Create(AHost: TComponent; AOnChange: TNotifyEvent);
    destructor Destroy; override;
    { FImageName := AValue without touching the index (the index-to-name path); True when it
      changed. }
    function AssignName(const AValue: string): Boolean;
    { Turn a pending ImageIndex into an ImageName once a list is there to look it up in. }
    procedure Resolve;
    { Whether ImageIndex is written to a form: only as the fallback a name cannot hold. }
    function IndexIsStored: Boolean;
    { The item of Images that is drawn, or -1: no list, or no such item in it. }
    function DrawnIndex: Integer;
    { The host's Notification: drops the list when it goes. }
    procedure Notification(AComponent: TComponent; Operation: TOperation);
    { Off the list's change links, for the host's destructor (before its inherited Destroy). }
    procedure Unlink;
    property Images: TCustomImageList read FImages write SetImages;
    property ImageName: string read FImageName write SetImageName;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex;
  end;

implementation

uses
  tyControls.StrConsts;

type
  { The wrong-class references refused while forms are read at design time, gathered per form
    and handed to TyImageListWarningProc together once the read is over (TyImageListGuardLoaded):
    one message per form, never one per reference in the middle of the stream. A form freed
    before then is forgotten (FreeNotification). No Forms, no Dialogs: this unit draws. }
  TTyImageListRefusals = class(TComponent)
  private
    FLines: TStringList;   // one line per reference; Objects = the form it was read into
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Add(ARoot: TComponent; const ALine: string);
    { Hands ARoot's lines to the hook, as one text, and forgets them. }
    procedure Deliver(ARoot: TComponent);
  end;

var
  GImageListRefusals: TTyImageListRefusals = nil;

constructor TTyImageListRefusals.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLines := TStringList.Create;
end;

destructor TTyImageListRefusals.Destroy;
begin
  FLines.Free;
  inherited Destroy;
end;

procedure TTyImageListRefusals.Add(ARoot: TComponent; const ALine: string);
begin
  if FLines.IndexOfObject(ARoot) < 0 then ARoot.FreeNotification(Self);
  FLines.AddObject(ALine, ARoot);
end;

procedure TTyImageListRefusals.Notification(AComponent: TComponent; Operation: TOperation);
var
  i: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  for i := FLines.Count - 1 downto 0 do
    if FLines.Objects[i] = AComponent then FLines.Delete(i);
end;

procedure TTyImageListRefusals.Deliver(ARoot: TComponent);
var
  i: Integer;
  text: string;
  hook: TTyImageListWarningProc;
begin
  { The form's lines are taken off BEFORE the hook runs: a handler may show something modal,
    and a form read meanwhile adds lines of its own. }
  text := '';
  for i := FLines.Count - 1 downto 0 do
    if FLines.Objects[i] = ARoot then
    begin
      text := '  ' + FLines[i] + LineEnding + text;
      FLines.Delete(i);
    end;
  if text = '' then Exit;
  ARoot.RemoveFreeNotification(Self);
  hook := TyImageListWarningProc;
  if Assigned(hook) then
    hook(ARoot, Format(rsTyImagesNeedImageList, [TrimRight(text)]));
end;

{ The component a message about AHost belongs to: the form, frame or data module being
  designed -- the topmost owner that is itself designed (Application, owning every form, is
  not). }
function DesignRootOf(AHost: TComponent): TComponent;
begin
  Result := AHost;
  while (Result.Owner <> nil) and (csDesigning in Result.Owner.ComponentState) do
    Result := Result.Owner;
end;

function TyAcceptImageList(AHost: TComponent; AValue: TObject; const AProp: string): Boolean;
var
  root: TComponent;
  line: string;
begin
  { `is` reads the VMT the object really has, so it is safe on a reference of the wrong class:
    nothing here touches AValue as a list. }
  Result := (AValue = nil) or (AValue is TCustomImageList);
  if Result or (AHost = nil) or not (csDesigning in AHost.ComponentState) then Exit;
  if not Assigned(TyImageListWarningProc) then Exit;   // nobody to tell: dropped silently
  root := DesignRootOf(AHost);
  if AValue is TComponent then
    line := Format('%s.%s = %s (%s)', [AHost.Name, AProp, TComponent(AValue).Name, AValue.ClassName])
  else
    line := Format('%s.%s (%s)', [AHost.Name, AProp, AValue.ClassName]);
  if GImageListRefusals = nil then GImageListRefusals := TTyImageListRefusals.Create(nil);
  GImageListRefusals.Add(root, line);
  { Not refused while a form is read (a reference fixed up from another form, read earlier):
    no Loaded follows to deliver it, so it goes now. }
  if not (csLoading in AHost.ComponentState) then GImageListRefusals.Deliver(root);
end;

procedure TyImageListGuardLoaded(AHost: TComponent);
begin
  { Every reference of a form is fixed up before the first Loaded of that form runs, so the
    first host to load delivers them all; the rest find nothing. }
  if (GImageListRefusals = nil) or (AHost = nil) then Exit;
  if GImageListRefusals.FLines.Count = 0 then Exit;
  GImageListRefusals.Deliver(DesignRootOf(AHost));
end;

function TyGhostInk(AInk: TTyColor): TTyColor;
begin
  Result := (AInk and $00FFFFFF)
    or (TTyColor((TyAlphaOf(AInk) * TyGhostedAlpha) div 255) shl 24);
end;


function TyImageIsBaked(AList: TCustomImageList): Boolean;
begin
  Result := (AList <> nil) and not (AList is TTyCustomVirtualImageList);
end;

function TyImageCount(AList: TCustomImageList): Integer;
begin
  if AList = nil then Exit(0);
  if AList is TTyCustomVirtualImageList then
    { The NAME index, which is what RenderIndex/CachedIndex address. After the reparent this is
      also the baked count, but Names.Count is the one that is right during a load, before the
      first bake, so it is the one asked for here. }
    Result := TTyCustomVirtualImageList(AList).Names.Count
  else
    Result := AList.Count;
end;

function TyImageIndexOfName(AList: TCustomImageList; const AName: string): Integer;
begin
  if (AList <> nil) and (AName <> '') and (AList is TTyCustomVirtualImageList) then
    Result := TTyCustomVirtualImageList(AList).IndexOf(AName)
  else
    Result := -1;
end;

function TyImageNameOfIndex(AList: TCustomImageList; AIndex: Integer): string;
begin
  if (AList <> nil) and (AIndex >= 0) and (AList is TTyCustomVirtualImageList) then
    Result := TTyCustomVirtualImageList(AList).NameOf(AIndex)
  else
    Result := '';
end;

{ Device-pixel slot -> the 96-PPI width LCL's read-only accessors speak, snapped to a REGISTERED
  width when one is within a pixel. Two reasons for the snap, both measured: an unsnapped width
  that GetResolution has never seen would MINT a resolution (mutation from a measure), and a
  slot derived from a row height drifts a pixel between themes and DPIs, so without the snap
  every distinct drifting value sprays a new resolution into a list this library does not own. }
function TyLclWidth96(AList: TCustomImageList; ASizePx, APPI: Integer): Integer;
var
  want, i, best, bestDelta, d: Integer;
  res: TCustomImageListResolution;
begin
  if ASizePx < 1 then Exit(0);       { 0 = "the list's own width" to LCL }
  if APPI <= 0 then APPI := 96;
  want := MulDiv(ASizePx, 96, APPI);
  { The list's own base width first -- the natural case, and FindResolution never mints. }
  if Abs(want - AList.Width) <= 1 then Exit(0);
  if AList.FindResolution(want, res) then Exit(want);
  { Otherwise snap to the nearest ALREADY-REGISTERED width, so nothing is created. Reading
    ResolutionByIndex is a plain array index (FData[i]); it does not create. }
  best := 0; bestDelta := MaxInt;
  for i := 0 to AList.ResolutionCount - 1 do
  begin
    d := Abs(AList.ResolutionByIndex[i].Width - want);
    if d < bestDelta then begin bestDelta := d; best := AList.ResolutionByIndex[i].Width; end;
  end;
  if best > 0 then Result := best else Result := 0;
end;

function TyImageSizePx(AList: TCustomImageList; APreferredPx, APPI: Integer): TSize;
var
  w96: Integer;
begin
  Result.cx := 0;
  Result.cy := 0;
  if (AList = nil) or (TyImageCount(AList) = 0) then Exit;
  if APPI <= 0 then APPI := 96;

  if AList is TTyCustomVirtualImageList then
  begin
    { On demand: we get exactly what we ask for, so the answer is the question. The only thing
      this branch imposes is the floor. }
    if APreferredPx < 1 then APreferredPx := 1;
    Result.cx := APreferredPx;
    Result.cy := APreferredPx;
    Exit;
  end;

  { Baked: the LIST answers. WidthForPPI/HeightForPPI only LOOK (FData.Find); they never create
    the way SizeForPPI/ResolutionForPPI do, so this is safe from a layout pass. w96 = 0 means
    "the list's own", which is what an unregistered near-natural slot snaps to. }
  w96 := TyLclWidth96(AList, APreferredPx, APPI);
  Result.cx := AList.WidthForPPI[w96, APPI];
  Result.cy := AList.HeightForPPI[w96, APPI];
end;

{ The Ty branch of both draw entry points. Returns the bitmap to blit; ADim is a bitmap the
  caller must free (nil when the borrowed one is used directly). CachedIndex hands back the
  collection's OWN cache entry -- borrowed -- so fading it in place would ghost that icon in
  every control that draws it. Ghosted, the picture is the LIST's disabled one (#421:
  RenderDisabledIndex -- its paired picture, or a faded / greyed copy as its DisabledOpacity
  and DisabledGrayscale say), always an owned copy. A glyph drawn in AInk comes from the list
  in that colour and is not ghosted on top of it. }
function TyTakeVectorBitmap(AList: TTyCustomVirtualImageList; AIndex, ASizePx: Integer;
  AGhosted: Boolean; AInk: TTyColor; out ADim: TBGRABitmap): TBGRABitmap;
begin
  ADim := nil;
  Result := nil;
  if (AIndex < 0) or (AIndex >= AList.Names.Count) then Exit;
  if not AGhosted then
    Exit(AList.CachedIndex(AIndex, ASizePx, AInk));   { borrowed; nil = nothing to draw }
  ADim := AList.RenderDisabledIndex(AIndex, ASizePx, AInk);   { owned; nil = nothing to draw }
  Result := ADim;
end;

{ Item AIndex of a foreign list for a layer or canvas at AScale -- BORROWED, kept by the cache
  below: do not free it. }
function ForeignScaled(AList: TCustomImageList; AIndex, ASizePx, APPI, AScale: Integer;
  AGhosted: Boolean; out ALogicalW, ALogicalH: Integer): TBGRABitmap; forward;

{ ABmp, S times ADst's size, onto ACanvas at device scale AScale: into the layout rectangle ADst on
  a canvas in layout units -- the system puts each layout pixel back on S device pixels -- and
  1:1 at S times the place on a canvas in device units. Alpha-blended. }
procedure PutOnCanvas(ACanvas: TCanvas; ABmp: TBGRABitmap; const ADst: TRect;
  const AScale: TTyCanvasScale);
begin
  if AScale.DeviceUnits then
    ABmp.Draw(ACanvas, ADst.Left * AScale.Scale, ADst.Top * AScale.Scale, False)
  else
    ABmp.Draw(ACanvas, ADst, False);
end;

procedure TyDrawImage(ACanvas: TCanvas; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx, APPI: Integer; AGhosted: Boolean; AInk: TTyColor);
var
  bmp, dim: TBGRABitmap;
  res: TScaledImageListResolution;
  w96, lw, lh: Integer;
  sc: TTyCanvasScale;
begin
  { ASizePx < 1 EXITS rather than clamping: a zero slot means the layout gave the icon no room,
    and drawing nothing is the honest answer, not a 1px smudge. }
  if (ACanvas = nil) or (AList = nil) or (AIndex < 0) or (ASizePx < 1) then Exit;
  if APPI <= 0 then APPI := 96;

  { A canvas at a device scale (#83): the icon is taken at S times its size -- our list renders
    the vector there, a foreign list hands its resolution for it or its S = 1 bitmap stretched --
    and put into its layout place. }
  sc := TyCanvasDeviceScale(ACanvas);
  if sc.Scale > 1 then
  begin
    dim := nil;
    if AList is TTyCustomVirtualImageList then
    begin
      bmp := TyTakeVectorBitmap(TTyCustomVirtualImageList(AList), AIndex, ASizePx * sc.Scale,
        AGhosted, AInk, dim);
      lw := ASizePx;
      lh := ASizePx;
    end
    else
    begin
      bmp := ForeignScaled(AList, AIndex, ASizePx, APPI, sc.Scale, AGhosted, lw, lh);   // borrowed
    end;
    try
      if bmp <> nil then
        PutOnCanvas(ACanvas, bmp, Rect(AX + (ASizePx - lw) div 2, AY + (ASizePx - lh) div 2,
          AX + (ASizePx - lw) div 2 + lw, AY + (ASizePx - lh) div 2 + lh), sc);
    finally
      dim.Free;
    end;
    Exit;
  end;

  if AList is TTyCustomVirtualImageList then
  begin
    dim := nil;
    try
      bmp := TyTakeVectorBitmap(TTyCustomVirtualImageList(AList), AIndex, ASizePx, AGhosted,
        AInk, dim);
      if bmp = nil then Exit;
      { The square is already ASizePx (RenderMaster centres the aspect-preserved master in it),
        so no second centring. False = blend with alpha, do not paint opaque. }
      bmp.Draw(ACanvas, AX, AY, False);
    finally
      dim.Free;
    end;
    Exit;
  end;

  if AIndex >= AList.Count then Exit;
  { Canvas factor 1, deliberately: our controls composite at device pixels and EndPaint blits
    the layer 1:1, so there is no scaled backing store to compensate for -- and a factor <> 1
    turns Draw into a NON-virtual StretchDraw (the hi-DPI trap). w96 is already snapped to a
    registered width, so this ResolutionForPPI does not mint. }
  w96 := TyLclWidth96(AList, ASizePx, APPI);
  res := AList.ResolutionForPPI[w96, APPI, 1];
  if not res.Valid then Exit;
  { ASizePx is a SLOT here, not a size: a baked list has the widths it has. Centre what it
    gives; never stretch. }
  res.Draw(ACanvas,
           AX + (ASizePx - res.Width) div 2,
           AY + (ASizePx - res.Height) div 2,
           AIndex, TyGhostEffect[AGhosted]);
end;

function TyPutImage(ADest: TBGRABitmap; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx: Integer; AGhosted: Boolean; AInk: TTyColor): Boolean;
var
  bmp, dim: TBGRABitmap;
begin
  { True = nothing left for the post-EndPaint pass. The ONLY False is a baked list. ADest is
    nil after EndPaint (the layer bitmap is gone), so a call made too late reports True and
    draws nothing -- TyDrawImage is the one to reach for outside a paint pass. }
  Result := True;
  if (ADest = nil) or (AList = nil) or (AIndex < 0) or (ASizePx < 1) then Exit;
  if not (AList is TTyCustomVirtualImageList) then Exit(False);

  dim := nil;
  try
    bmp := TyTakeVectorBitmap(TTyCustomVirtualImageList(AList), AIndex, ASizePx, AGhosted,
      AInk, dim);
    if bmp = nil then Exit;
    ADest.PutImage(AX, AY, bmp, dmDrawWithTransparency);
  finally
    dim.Free;
  end;
end;

procedure TyBlitImage(ADest: TBGRABitmap; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx, APPI: Integer; AGhosted: Boolean; AInk: TTyColor);
var
  bmp, dim, wrap: TBGRABitmap;
  res: TScaledImageListResolution;
  tmp: TBitmap;
  w96: Integer;
begin
  { The in-layer draw for a control that has NO post-EndPaint pass. Both branches composite
    into ADest during the paint, so a simple control does not have to grow a deferral array
    just to accept a foreign list. The Ty branch is the free, exact one; a baked list is
    MATERIALISED into BGRA here.

    The cost of materialising, said once: LCL's GetBitmap goes through the widgetset, and on a
    widgetset that cannot hand back a 32-bit image it drops to a device format and loses the
    alpha edges (imglist.inc). Modern Win/GTK/Qt/Cocoa all do 32-bit; the degradation is on
    ancient targets only, and only for a FOREIGN list on one of these simple controls -- our
    own list never takes this branch. A control that draws MANY icons per paint (a tree) uses
    the GDI TyDrawImage path instead, which neither allocates per icon nor round-trips alpha. }
  if (ADest = nil) or (AList = nil) or (AIndex < 0) or (ASizePx < 1) then Exit;
  if APPI <= 0 then APPI := 96;

  if AList is TTyCustomVirtualImageList then
  begin
    dim := nil;
    try
      bmp := TyTakeVectorBitmap(TTyCustomVirtualImageList(AList), AIndex, ASizePx, AGhosted,
        AInk, dim);
      if bmp = nil then Exit;
      ADest.PutImage(AX, AY, bmp, dmDrawWithTransparency);
    finally
      dim.Free;
    end;
    Exit;
  end;

  if AIndex >= AList.Count then Exit;
  w96 := TyLclWidth96(AList, ASizePx, APPI);
  res := AList.ResolutionForPPI[w96, APPI, 1];
  if not res.Valid then Exit;
  tmp := TBitmap.Create;
  try
    tmp.PixelFormat := pf32bit;
    tmp.SetSize(res.Width, res.Height);
    res.GetBitmap(AIndex, tmp, TyGhostEffect[AGhosted]);
    wrap := TBGRABitmap.Create(tmp);
    try
      { Centre what the list gave in the ASizePx slot; never stretch. }
      ADest.PutImage(AX + (ASizePx - res.Width) div 2,
                     AY + (ASizePx - res.Height) div 2, wrap, dmDrawWithTransparency);
    finally
      wrap.Free;
    end;
  finally
    tmp.Free;
  end;
end;

function TyRenderImage(AList: TCustomImageList; AIndex, ASizePx, APPI: Integer;
  AGhosted: Boolean; AInk: TTyColor): TBGRABitmap;
var
  res: TScaledImageListResolution;
  tmp: TBitmap;
  w96: Integer;
begin
  Result := nil;
  if (AList = nil) or (AIndex < 0) or (ASizePx < 1) then Exit;
  if APPI <= 0 then APPI := 96;

  if AList is TTyCustomVirtualImageList then
  begin
    if AIndex >= TTyCustomVirtualImageList(AList).Names.Count then Exit;
    { RenderIndex returns a caller-owned square; that IS the contract here. Ghosted, the list's
      own disabled picture (#421: its pair, or a faded / greyed copy), which is never a glyph
      drawn in the ink faded again. }
    if AGhosted then
      Result := TTyCustomVirtualImageList(AList).RenderDisabledIndex(AIndex, ASizePx, AInk)
    else
      Result := TTyCustomVirtualImageList(AList).RenderIndex(AIndex, ASizePx, AInk);
    Exit;
  end;

  if AIndex >= AList.Count then Exit;
  w96 := TyLclWidth96(AList, ASizePx, APPI);
  res := AList.ResolutionForPPI[w96, APPI, 1];
  if not res.Valid then Exit;
  tmp := TBitmap.Create;
  try
    tmp.PixelFormat := pf32bit;
    tmp.SetSize(res.Width, res.Height);
    res.GetBitmap(AIndex, tmp, TyGhostEffect[AGhosted]);
    Result := TBGRABitmap.Create(tmp);   { caller owns; see the alpha caveat on TyBlitImage }
  finally
    tmp.Free;
  end;
end;

{ ---- On a painter's layer at a device scale (#83) ------------------------------------------ }

{ Item AIndex of a FOREIGN list as a caller-owned bitmap for a layer at AScale: S times the size
  the list gives at S = 1 for ASizePx at APPI (returned as ALogicalW/H). The list's own
  resolution for the raster size when it has one at exactly that size (a list carrying 2x
  bitmaps, or a Scaled one); otherwise the S = 1 bitmap stretched -- an unscaled 16 px list must
  still show 16 points, not 16 device pixels. nil when there is nothing to draw. }
type
  TTyForeignIcon = class
    Bmp: TBGRABitmap;
    LW, LH: Integer;
    destructor Destroy; override;
  end;

const
  CForeignIconCap = 512;

var
  GForeignBuilds: Integer = 0;
  { The LCL-list icons scaled for a device scale, kept so a repaint does not scale them again
    (#83). Keyed by the picture itself -- a checksum of the list's pixels for the item -- not by
    the list: TCustomImageList.Replace notifies nobody, and a freed list's address goes to the
    next one. key -> TTyForeignIcon, owned. }
  GForeignIcons: TStringList = nil;

destructor TTyForeignIcon.Destroy;
begin
  Bmp.Free;
  inherited Destroy;
end;

{ FNV-1a over ARes's pixels for item AIndex, in hex, with the size: the picture, not its owner. }
function ForeignPictureKey(const ARes: TScaledImageListResolution; AIndex: Integer): string;
var
  raw: TRawImage;
  h: QWord;
  p: PByte;
  i: PtrUInt;
begin
  ARes.Resolution.GetRawImage(AIndex, raw);
  h := QWord($CBF29CE484222325);
  p := PByte(raw.Data);
  if p <> nil then
    for i := 0 to raw.DataSize - 1 do
    begin
      h := (h xor p[i]) * QWord($100000001B3);
    end;
  Result := IntToStr(ARes.Width) + 'x' + IntToStr(ARes.Height) + ':' + IntToHex(h, 16);
end;

function TyForeignScaledBuildCount: Integer;
begin
  Result := GForeignBuilds;
end;

function TyForeignScaledCacheCount: Integer;
begin
  if GForeignIcons = nil then Result := 0 else Result := GForeignIcons.Count;
end;

function BuildForeignScaled(AList: TCustomImageList; AIndex, ASizePx, APPI, AScale: Integer;
  AGhosted: Boolean; out ALogicalW, ALogicalH: Integer): TBGRABitmap;
var
  res1, res2: TScaledImageListResolution;
  tmp: TBitmap;
  one: TBGRABitmap;
begin
  Inc(GForeignBuilds);
  Result := nil;
  ALogicalW := 0;
  ALogicalH := 0;
  if (AList = nil) or (AIndex < 0) or (AIndex >= AList.Count) or (ASizePx < 1) then Exit;
  if APPI <= 0 then APPI := 96;
  res1 := AList.ResolutionForPPI[TyLclWidth96(AList, ASizePx, APPI), APPI, 1];
  if not res1.Valid then Exit;
  ALogicalW := res1.Width;
  ALogicalH := res1.Height;
  res2 := AList.ResolutionForPPI[TyLclWidth96(AList, ASizePx * AScale, APPI * AScale),
    APPI * AScale, 1];
  if not (res2.Valid and (res2.Width = res1.Width * AScale) and (res2.Height = res1.Height * AScale)) then
    res2 := res1;
  tmp := TBitmap.Create;
  try
    tmp.PixelFormat := pf32bit;
    tmp.SetSize(res2.Width, res2.Height);
    res2.GetBitmap(AIndex, tmp, TyGhostEffect[AGhosted]);
    one := TBGRABitmap.Create(tmp);
  finally
    tmp.Free;
  end;
  if (one.Width = res1.Width * AScale) and (one.Height = res1.Height * AScale) then
    Result := one
  else
  begin
    Result := one.Resample(res1.Width * AScale, res1.Height * AScale, rmSimpleStretch) as TBGRABitmap;
    one.Free;
  end;
end;

{ BuildForeignScaled, kept: the bitmap is BORROWED -- do not free it, do not change it. }
function ForeignScaled(AList: TCustomImageList; AIndex, ASizePx, APPI, AScale: Integer;
  AGhosted: Boolean; out ALogicalW, ALogicalH: Integer): TBGRABitmap;
var
  res1, res2: TScaledImageListResolution;
  key: string;
  i: Integer;
  icon: TTyForeignIcon;
begin
  Result := nil;
  ALogicalW := 0;
  ALogicalH := 0;
  if (AList = nil) or (AIndex < 0) or (AIndex >= AList.Count) or (ASizePx < 1) then Exit;
  if APPI <= 0 then APPI := 96;
  { The same two resolutions BuildForeignScaled picks: the key is what it would draw from. }
  res1 := AList.ResolutionForPPI[TyLclWidth96(AList, ASizePx, APPI), APPI, 1];
  if not res1.Valid then Exit;
  res2 := AList.ResolutionForPPI[TyLclWidth96(AList, ASizePx * AScale, APPI * AScale),
    APPI * AScale, 1];
  key := ForeignPictureKey(res1, AIndex);
  if res2.Valid and (res2.Width = res1.Width * AScale) and (res2.Height = res1.Height * AScale) then
    key := key + '|' + ForeignPictureKey(res2, AIndex);
  key := key + '|' + IntToStr(AScale) + '|' + IntToStr(Ord(AGhosted));
  if GForeignIcons = nil then
  begin
    GForeignIcons := TStringList.Create;
    GForeignIcons.Sorted := True;
    GForeignIcons.OwnsObjects := True;
  end;
  i := GForeignIcons.IndexOf(key);
  if i >= 0 then
    icon := TTyForeignIcon(GForeignIcons.Objects[i])
  else
  begin
    icon := TTyForeignIcon.Create;
    icon.Bmp := BuildForeignScaled(AList, AIndex, ASizePx, APPI, AScale, AGhosted, icon.LW, icon.LH);
    if icon.Bmp = nil then
    begin
      icon.Free;
      Exit;
    end;
    if GForeignIcons.Count >= CForeignIconCap then GForeignIcons.Clear;
    GForeignIcons.AddObject(key, icon);
  end;
  ALogicalW := icon.LW;
  ALogicalH := icon.LH;
  Result := icon.Bmp;
end;

procedure TyBlitImageScaled(P: TTyPainter; AList: TCustomImageList; AIndex: Integer;
  AX, AY, ASizePx: Integer; AGhosted: Boolean; AInk: TTyColor);
var
  bmp: TBGRABitmap;
  lw, lh: Integer;
begin
  if (P.DeviceScale <= 1) or (AList is TTyCustomVirtualImageList) then
  begin
    { S = 1 is TyBlitImage exactly; our own list renders the vector at the raster size. }
    TyBlitImage(P.Bitmap, AList, AIndex, P.Dev(AX), P.Dev(AY), P.Dev(ASizePx), P.RasterPPI,
      AGhosted, AInk);
    Exit;
  end;
  if P.Bitmap = nil then Exit;
  bmp := ForeignScaled(AList, AIndex, ASizePx, P.PPI, P.DeviceScale, AGhosted, lw, lh);   // borrowed
  if bmp = nil then Exit;
  { Centred in the ASizePx slot by its S = 1 size, as TyBlitImage centres it -- never stretched to
    the slot. }
  P.Bitmap.PutImage(P.Dev(AX + (ASizePx - lw) div 2), P.Dev(AY + (ASizePx - lh) div 2), bmp,
    dmDrawWithTransparency);
end;

procedure TyDrawResolutionScaled(ACanvas: TCanvas; const ARes: TScaledImageListResolution;
  AIndex: Integer; const ADst: TRect; AEffect: TGraphicsDrawEffect);
var
  sc: TTyCanvasScale;
  tmp: TBitmap;
  one, big: TBGRABitmap;
  w, h: Integer;
begin
  if (ACanvas = nil) or not ARes.Valid then Exit;
  sc := TyCanvasDeviceScale(ACanvas);
  if sc.Scale <= 1 then
  begin
    ARes.Draw(ACanvas, ADst.Left, ADst.Top, AIndex, AEffect);
    Exit;
  end;
  w := (ADst.Right - ADst.Left) * sc.Scale;
  h := (ADst.Bottom - ADst.Top) * sc.Scale;
  if (w <= 0) or (h <= 0) then Exit;
  tmp := TBitmap.Create;
  try
    tmp.PixelFormat := pf32bit;
    tmp.SetSize(ARes.Width, ARes.Height);
    ARes.GetBitmap(AIndex, tmp, AEffect);
    one := TBGRABitmap.Create(tmp);
  finally
    tmp.Free;
  end;
  try
    if (one.Width <> w) or (one.Height <> h) then
    begin
      big := one.Resample(w, h, rmSimpleStretch) as TBGRABitmap;
      one.Free;
      one := big;
    end;
    PutOnCanvas(ACanvas, one, ADst, sc);
  finally
    one.Free;
  end;
end;

function TyRenderImageScaled(P: TTyPainter; AList: TCustomImageList; AIndex, ASizePx: Integer;
  AGhosted: Boolean; AInk: TTyColor): TBGRABitmap;
var
  lw, lh: Integer;
begin
  if (P.DeviceScale <= 1) or (AList is TTyCustomVirtualImageList) then
    Exit(TyRenderImage(AList, AIndex, P.Dev(ASizePx), P.RasterPPI, AGhosted, AInk));
  Result := ForeignScaled(AList, AIndex, ASizePx, P.PPI, P.DeviceScale, AGhosted, lw, lh);
  if Result <> nil then Result := Result.Duplicate as TBGRABitmap;   // the caller's to free
end;

{ TTyImageRef }

constructor TTyImageRef.Create(AHost: TComponent; AOnChange: TNotifyEvent);
begin
  inherited Create;
  FHost := AHost;
  FOnChange := AOnChange;
  FImageIndex := -1;
  FPending := False;
  FLink := TChangeLink.Create;
  FLink.OnChange := @ListChanged;
end;

destructor TTyImageRef.Destroy;
begin
  Unlink;
  FreeAndNil(FLink);
  inherited Destroy;
end;

procedure TTyImageRef.Unlink;
begin
  if (FImages <> nil) and (FLink <> nil) then FImages.UnRegisterChanges(FLink);
  { And let go of it: the host frees its own components after this (an image list it owns
    among them, freed without a notification) and this reference after that, whose destructor
    unlinks again -- from a list that may be gone by then. }
  FImages := nil;
end;

procedure TTyImageRef.Changed;
begin
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TTyImageRef.SetImages(AValue: TCustomImageList);
begin
  { A 3.x form names an image collection here, and the reader hands it over unchecked: it is
    refused before anything treats it as a list (see TyAcceptImageList). }
  if not TyAcceptImageList(FHost, TObject(AValue), 'Images') then Exit;
  if FImages = AValue then Exit;
  if FImages <> nil then
  begin
    FImages.UnRegisterChanges(FLink);
    FImages.RemoveFreeNotification(FHost);
  end;
  FImages := AValue;
  if FImages <> nil then
  begin
    FImages.FreeNotification(FHost);
    FImages.RegisterChanges(FLink);
  end;
  { A list arriving is when a remembered ImageIndex can become a name -- the host's own list
    fixed up after the .lfm was read, or one a container lends. }
  Resolve;
  Changed;
end;

procedure TTyImageRef.ListChanged(Sender: TObject);
begin
  { Names added, removed, re-ordered or re-drawn: the picture may differ. }
  if csDestroying in FHost.ComponentState then Exit;
  Resolve;   // an index the list could not name yet may have a name now
  Changed;
end;

procedure TTyImageRef.SetImageName(const AValue: string);
var
  hadIndex: Boolean;
begin
  { A written name is the whole truth: it supersedes any index written before it -- pending or
    remembered -- so '' shows no image and a name the list lacks shows none either, instead of
    the item the older index pointed at. (Resolve, turning an index into a name, goes through
    AssignName and keeps the index.) }
  FPending := False;
  hadIndex := FImageIndex <> -1;
  FImageIndex := -1;
  if not AssignName(AValue) and hadIndex then Changed;
end;

function TTyImageRef.AssignName(const AValue: string): Boolean;
begin
  Result := FImageName <> AValue;
  if not Result then Exit;
  FImageName := AValue;
  Changed;
end;

function TTyImageRef.GetImageIndex: Integer;
var
  n: Integer;
begin
  { DERIVED whenever it can be: ImageName is the state, this is a view of it. That is what
    makes "set the name, read the index" and "set the index, read the name" agree without a
    precedence rule. }
  if (FImages <> nil) and (FImageName <> '') then
  begin
    n := TyImageIndexOfName(FImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  // Nothing resolvable (no list yet, no name, or a name this list does not carry) -> report
  // what was last asked for.
  Result := FImageIndex;
end;

procedure TTyImageRef.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;   // one "no icon" value, not a range of them
  FImageIndex := AValue;
  // Mark FIRST: the request exists whether or not it can be served right now, and marking it
  // only when it can be served is how a streamed ImageIndex would silently vanish.
  FPending := True;
  Resolve;
  Changed;   // a list without names draws by this index
end;

procedure TTyImageRef.Resolve;
var
  n: string;
begin
  if not FPending then Exit;     // nothing outstanding: never touch a host's ImageName
  if FImages = nil then Exit;    // still not resolvable; a list arriving retries
  { The name to keep: the index's name in the list -- '' for a list that has no names, which
    then keeps drawing by FImageIndex. -1 clears the icon, as LCL's does. }
  if FImageIndex < 0 then n := '' else n := TyImageNameOfIndex(FImages, FImageIndex);
  AssignName(n);   // keeps FImageIndex: it is what is drawn until a name stands for it
  { A list of ours that has no name there YET -- an AutoFill list whose collection is read later
    in the form, so it is empty when this index is fixed up -- keeps the request open: its next
    change (ListChanged) turns the index into the name, and the name is what is saved. A list
    without names never will, so the request is done with. }
  FPending := (n = '') and (FImageIndex >= 0) and not TyImageIsBaked(FImages);
end;

function TTyImageRef.IndexIsStored: Boolean;
begin
  // The NAME is the durable state; the index streams only as the fallback a name cannot hold
  // -- a list with no names, or plain index-only use. When a name IS set, streaming the index
  // alongside would let a stale index clobber the name after a reorder.
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

function TTyImageRef.DrawnIndex: Integer;
begin
  Result := -1;
  if FImages = nil then Exit;
  Result := GetImageIndex;
  if (Result < 0) or (Result >= TyImageCount(FImages)) then Result := -1;
end;

procedure TTyImageRef.Notification(AComponent: TComponent; Operation: TOperation);
begin
  if (Operation = opRemove) and (AComponent = FImages) and (AComponent <> nil) then
  begin
    { Off the list's links BEFORE the field goes: opRemove also comes from RemoveComponent, and
      then the list lives on -- a link left on it would call into the host after it is freed,
      since the destructor, finding no list, unregisters nothing. A list that is being destroyed
      still has its link table here (TCustomImageList.Destroy clears it after inherited Destroy). }
    FImages.UnRegisterChanges(FLink);
    FImages := nil;
    if not (csDestroying in FHost.ComponentState) then Changed;
  end;
end;

finalization
  FreeAndNil(GForeignIcons);
  FreeAndNil(GImageListRefusals);

end.
