unit tyControls.ImageCollection;
{$mode objfpc}{$H+}

{ TTyImageCollection + TTyVirtualImageList — the RASTER companion to the icon
  font (tyControls.IconFont), and the one image list every control here takes.

  TTyImageCollection is a DPI-aware NAMED raster image store. You Add named
  images from a TBGRABitmap or a TPicture; the collection keeps each as one or
  more master bitmaps. Consumers then ask for a name at a target PIXEL size and
  get a bitmap scaled to that size (aspect preserved, centered on a transparent
  square) — so one master serves every DPI without the caller juggling per-size
  raster sets, and where several masters are authored for a name the closest one
  is picked before scaling. It is a plain non-visual TComponent; headless-safe,
  no timers. It complements the vector icon font: photos / true-colour PNGs live
  here, monochrome scalable glyphs live in the icon font.

  §STORAGE / .lfm — the masters live in the published `Images` collection, and
  that collection IS the store: each TTyImageItem holds its pixels as a PNG in
  `PngBase64`, and the decoded TBGRABitmap hanging off it is a derived cache.
  So images dropped in at design time are saved into the .lfm and come back at
  run time, which is the whole point — before this the pixels lived only in a
  private TStringList and nothing survived a save.

  Why base64-PNG text and not LCL's binary blob. TCustomImageList streams its
  pixels through DefineProperties (imglist.pp:314) as an opaque `Bitmap`/`Data`
  hex run. We deliberately do not, for the same reason TTyTreeView's Items does
  not (commit a8d98b7): a pseudo-property is INVISIBLE TO THE IDE. Lazarus's LFM
  checker resolves every identifier in a .lfm against the class's published RTTI,
  and DefineProperties adds no RTTI — so the IDE rejects the whole form with
  "identifier Data not found in class ..." and offers to strip it. This library
  has already been bitten: examples/classic/demo/mainform.pas builds its NATIVE LCL tree
  in code, with a comment saying exactly that, because the streamed form would
  not open. Every property in this unit's streaming path is therefore a real
  published property with real RTTI, and nothing anywhere calls DefineProperties.
  The cost is size — base64 is 4/3 of the PNG, and an icon set is not three tree
  nodes — and the gain is a form that opens, an item-level diff that shows WHICH
  icon changed, and the stock collection editor for free.

  §MULTI-RESOLUTION — a name may appear on SEVERAL items, each a master authored
  at a different size; the format is identical whether a name has one master or
  five, so nothing about the .lfm changes when a second resolution is added. At
  render time GetBitmap picks the smallest master that is still at least the
  requested size (falling back to the largest available), then scales THAT. This
  is what makes a HiDPI render sharp: a 32px request against a 16px and a 48px
  master downsamples the 48 rather than doubling the 16. `Count` counts distinct
  NAMES, not masters — Images.Count is the master count.

  Scaled renders are CACHED per (name, sizePx), bounded by CacheCapacity with LRU
  eviction, and invalidated whenever ChangeStamp changes (every mutation bumps it). Two
  accessors sit on that cache:
    * GetBitmap       — a caller-OWNED copy. Free it; mutating it (e.g. tinting via
                        TyTintBitmapAlpha) is safe and cannot reach the cache.
    * GetCachedBitmap — a BORROWED reference. Never free it, never mutate it, don't
                        hold it across another call. Allocation-free, so this is the
                        one paint code should use to blit an icon.
  Neither is thread-safe; both assume the LCL main thread, like the controls that
  consume them.

  §THREE LAYERS — a store holds artwork (TTyImageCollection here, TTyIconFont and
  the bundled packs for vector glyphs); a LIST puts names over a store in an order
  (TTyVirtualImageList, below); a control's `Images` points at a list and picks an
  icon by ImageName or ImageIndex. Controls never point at a store.

  TTyVirtualImageList is that list: ordered names that REFERENCE a collection
  and/or an icon font, each item rendered on demand at the consumer's exact pixel
  size. It IS a TCustomImageList (see the class comment), so a stock LCL control
  takes it too; for those it also keeps a baked raster set. AutoFill makes it
  expose every name of its collection, in collection order. It observes both
  sources: an image added, renamed, re-drawn or removed in the collection, or an
  edited font, reaches the list and, through the list's TChangeLink, every control
  showing it -- no Refill by hand. A FreeNotification nils a reference to a source
  that is freed first. }

interface

uses
  Classes, SysUtils, Graphics, ImgList, LCLType, base64, LazMethodList,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Component, tyControls.IconFont, tyControls.StrConsts;

{ Recolor a BGRA icon bitmap's RGB to AColor while KEEPING its alpha (antialiased edges
  included), so an icon authored as an opaque alpha mask takes on any theme text color.
  In-place; a nil / empty bitmap is a no-op. }
procedure TyTintBitmapAlpha(ABmp: TBGRABitmap; AColor: TTyColor);

{ The .lfm payload codec, exported because the design-time editor encodes with it and
  because a round trip is only assertable if both halves are reachable from a test.
  Both are BGRA-native (SaveToStreamAsPng / LoadFromStream) and neither touches TPicture
  — see the black-bitmap note on TTyImageItem.

  Encode ABmp as a base64 PNG; '' for a nil / empty bitmap. }
function TyBitmapToPngBase64(ABmp: TBGRABitmap): string;
{ Decode a base64 PNG into a NEW caller-owned bitmap; nil when AText is empty or does
  not decode. Never raises — a mangled .lfm payload must not stop a form from loading. }
function TyPngBase64ToBitmap(const AText: string): TBGRABitmap;

const
  { Default number of (name, sizePx) renders the collection keeps alive. Icons are
    small (16-48px is the norm), so this bounds a few hundred KB; a control that
    walks many sizes evicts rather than growing without limit. }
  TyImageCacheDefaultCapacity = 64;

  { How many rendered icon-font glyphs a TTyVirtualImageList keeps, each one (name, size,
    colour). Sized for a screenful of rows in a few states over a couple of controls; past
    it the least recently used is rendered again when next asked for. }
  TyGlyphCacheCapacity = 64;

  { How much of an icon's alpha survives the ghosted draw. 96/255 is faint enough to read
    as "unavailable" and solid enough that the glyph is still identifiable -- an icon you
    cannot recognise says "broken", not "disabled". The default of
    TTyVirtualImageList.DisabledOpacity (#421), which a list can change for its own images. }
  TyGhostedAlpha = 96;

type
  TTyImageCollection = class;
  TTyCustomImageCollection = class;

  { ONE authored master: a name plus its pixels, held as a base64-encoded PNG.
    PngBase64 is the single source of truth — Master is decoded FROM it and
    cached, never the other way round, so what a running program draws is
    byte-for-byte what a save would write. (Seeding the decoded bitmap straight
    from the caller's TBGRABitmap would be faster and would let in-memory and
    post-load pixels drift apart if the codec were ever not an identity; one
    source of truth costs an encode+decode per Add, which is not a hot path.) }
  TTyImageItem = class(TCollectionItem)
  private
    FImageName: string;
    FPngBase64: string;
    FMaster: TBGRABitmap;   // owned; decoded from FPngBase64 on demand, nil until then
    FDecoded: Boolean;      // True once decoding has been ATTEMPTED (success or not)
    procedure SetImageName(const AValue: string);
    procedure SetPngBase64(const AValue: string);
    procedure DropDecoded;
    function GetMaster: TBGRABitmap;
    { Tell the owning collection that what AName draws may have changed. }
    procedure NoteNameTouched(const AName: string);
    { The collection component this item belongs to, or nil. }
    function OwnerCollection: TTyCustomImageCollection;
  protected
    function GetDisplayName: string; override;
    { Moving a master can change which of two same-size masters a name picks. }
    procedure SetIndex(Value: Integer); override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;

    { Replace this master's pixels from ABmp. A PNG copy is encoded, so the caller
      keeps ownership of theirs. A nil / empty ABmp clears the payload. }
    procedure SetBitmap(ABmp: TBGRABitmap);

    { The decoded master — a BORROWED reference owned by this item. nil when the
      payload is empty OR could not be decoded. Do not free it; it dies with the
      item or when PngBase64 is reassigned. }
    property Master: TBGRABitmap read GetMaster;

    { A pure query: True when PngBase64 is non-empty AND decodes to a usable bitmap.
      It is False for BOTH "empty" and "corrupt" — so it does not separate them on its
      own; the PAIR does. `PngBase64 <> ''` with IsDecodable False means a MANGLED
      payload (a .lfm whose base64 a bad merge or a hand edit broke), which renders as
      a blank square rather than raising and is otherwise completely invisible. Master
      cannot be used for this: it returns nil in both cases. Decodes on first call. }
    function IsDecodable: Boolean;

    { Master's edge in pixels — Max(Width, Height), which is what the resolution
      pick compares. 0 when there is no usable master. }
    function MasterSize: Integer;
  published
    { The image key. NOT unique: several items may share a name, one per authored
      resolution (see §MULTI-RESOLUTION). Case-sensitive, like every lookup here. }
    property ImageName: string read FImageName write SetImageName;
    { The master's pixels: a PNG, base64-encoded. Readable and diffable in the
      .lfm on purpose — see the format note in the unit header. }
    property PngBase64: string read FPngBase64 write SetPngBase64;
  end;

  { The masters. Order is authoring order; Count is the number of MASTERS, which
    is only the number of images when every name has exactly one. }
  TTyImageItems = class(TCollection)
  private
    FOwner: TTyCustomImageCollection;
    function GetItem(AIndex: Integer): TTyImageItem;
    procedure SetItem(AIndex: Integer; AValue: TTyImageItem);
  protected
    function GetOwner: TPersistent; override;
    { Both funnel into the owner's Changed, so ANY route into the store — the
      Object Inspector, the .lfm reader, Add/Clear, a direct Items[i].PngBase64 —
      invalidates the render cache and the name index. }
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TTyCustomImageCollection);
    { Bracket the owner too, so Assign (the collection editor's commit), the .lfm reader and
      a caller's own batch tell the owner's observers once, at the end, rather than per item. }
    procedure BeginUpdate; override;
    procedure EndUpdate; override;
    function Add: TTyImageItem;
    property Items[AIndex: Integer]: TTyImageItem read GetItem write SetItem; default;
  end;

  { Internal wrapper: owns one scaled render plus its LRU stamp. }
  TTyImageCacheEntry = class(TObject)
  private
    FBmp: TBGRABitmap;   // owned; the master scaled to one (name, sizePx)
    FTick: Int64;        // last-used stamp; the smallest is evicted first
  public
    constructor Create(AOwnedBmp: TBGRABitmap; ATick: Int64);
    destructor Destroy; override;
  end;

  TTyCustomImageCollection = class(TTyComponent)
  private
    FImages: TTyImageItems;   // THE store: every master, streamed to the .lfm
    FNames: TStringList;      // distinct names in first-appearance order; lazy
    FNamesStamp: Cardinal;    // the FChangeStamp FNames was built at
    FChangeStamp: Cardinal;   // bumped by every mutation; see Changed
    { Per name, the FChangeStamp of the last mutation that could change what that name draws.
      ChangeStamp alone cannot answer "is this baked slot still right?": adding a NEW image bumps
      it too, and a list refilled every time that happened would be quadratic in the natural loop
      of adding an image and then its name. Sorted, byte order; Objects hold the stamp. }
    FNameStamps: TStringList;
    FCache: TStringList;   // 'name'#1'sizePx' -> TTyImageCacheEntry (OwnsObjects, Sorted)
    FCacheStamp: Cardinal;
    FCacheCapacity: Integer;
    FTick: Int64;          // monotonic LRU clock
    { Observers (a TTyVirtualImageList over this collection). ChangeStamp alone made every
      consumer poll, so a list filled before an image was added or re-drawn kept showing the
      old set until something else happened to it -- at design time, until the form was
      reopened. Multicast for the reason TTyIconFont gives. }
    FChangeHandlers: TMethodList;
    FUpdateDepth: Integer;      // BeginUpdate nesting; observers hear at the outermost EndUpdate
    FChangePending: Boolean;    // a change happened while bracketed or loading
    { Tell the observers, unless inside a bracket or a load: then remember it. }
    procedure NotifyChange;
    procedure SetImages(AValue: TTyImageItems);
    { Rebuild FNames from FImages when a mutation has staled it. }
    procedure SyncNames;
    { Delete every master carrying AName. Returns how many went. }
    function RemoveMasters(const AName: string): Integer;
    { The master to scale for (AName, ASizePx): the SMALLEST authored master whose
      edge is still >= ASizePx, else the largest available. Borrowed; nil when the
      name has no usable master. See §MULTI-RESOLUTION. }
    function PickMaster(const AName: string; ASizePx: Integer): TBGRABitmap;
    { Scale the picked master for AName into an ASizePx square. Caller owns the
      result. Assumes ASizePx >= 1. }
    function RenderMaster(const AName: string; ASizePx: Integer): TBGRABitmap;
    { The composite cache key for (AName, ASizePx). }
    class function CacheKey(const AName: string; ASizePx: Integer): string; static;
    { Drop every cached render and re-sync to the current version. }
    procedure FlushCache;
    { Drop stale renders when a mutation has bumped Version since we last looked. }
    procedure SyncCache;
    { Evict least-recently-used entries until at most AMax remain. }
    procedure TrimCacheTo(AMax: Integer);
    procedure SetCacheCapacity(AValue: Integer);
    { Record a mutation that can change what AName draws. Bumps ChangeStamp as well. }
    procedure NameTouched(const AName: string);
    { True when something may have changed what AName draws since ChangeStamp was AStamp. }
    function NameChangedSince(const AName: string; AStamp: Cardinal): Boolean;
  protected
    { Invalidates the render cache (lazily, via ChangeStamp) and tells the observers (see
      AddHandlerOnChange). Call after any change to the stored masters; descendants
      overriding this must call inherited. }
    procedure Changed; virtual;
    { A change made while the .lfm was being read is announced once, here. }
    procedure Loaded; override;
    { A freed observer leaves the change list (it asked for a free notification). }
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { Observe changes to what this collection holds: an image added, removed, renamed or given
      new pixels, Clear. A TTyVirtualImageList over the collection subscribes itself; that is
      how a list follows an edited collection without a Refill. Fired once per change, or once
      per BeginUpdate/EndUpdate bracket, and once after a load. An observer that is a
      TComponent should also call FreeNotification on the collection, so a freed observer is
      taken off; or remove itself in its destructor. }
    procedure AddHandlerOnChange(const AHandler: TNotifyEvent; AsFirst: Boolean = False);
    procedure RemoveHandlerOnChange(const AHandler: TNotifyEvent);
    procedure RemoveAllHandlersOfObject(AnObject: TObject);
    { Bracket a batch of changes so observers hear about it once, at the outermost EndUpdate.
      AddBitmap, AddMasterBitmap, AddPicture, Clear and Images.Assign bracket themselves. }
    procedure BeginUpdate;
    procedure EndUpdate;

    { Add (or replace) the image AName from ABmp. Replaces EVERY master carrying
      AName, so a name added this way ends up single-resolution — that is the old
      contract and the common case. Use AddMasterBitmap to add a resolution rather
      than replace the name. The pixels are copied (encoded to PNG), so the caller
      keeps ownership of theirs. No-op when AName is '' or ABmp nil. A replaced name
      keeps its place in the collection's order (an AutoFill list's indices do not
      move); a new one goes at the end. AddMasterBitmap and AddPicture do the same. }
    procedure AddBitmap(const AName: string; ABmp: TBGRABitmap);

    { Add ABmp as an ADDITIONAL master for AName, keeping any already there, so a
      name can carry several authored resolutions. Order does not matter: the pick
      is by size, not by position. A master whose edge equals one already stored
      REPLACES it — two masters at the same size are indistinguishable to the pick
      and would just waste .lfm. The pixels are copied. No-op when AName is '' or
      ABmp nil. }
    procedure AddMasterBitmap(const AName: string; ABmp: TBGRABitmap);

    { How many authored masters carry AName. 0 when the name is absent. }
    function MasterCount(const AName: string): Integer;
    { The edge (Max(W,H)) of the master that a request for ASizePx would scale,
      or 0 when there is nothing to draw. This is the only external way to observe
      WHICH master was picked — the rendered square is ASizePx either way, so a
      pick regression is otherwise invisible. }
    function PickedMasterSize(const AName: string; ASizePx: Integer): Integer;
    { Add (or replace) the image AName built from APicture's current graphic. The
      caller keeps ownership of APicture. No-op when AName is '' or the picture is
      empty / has no graphic. }
    procedure AddPicture(const AName: string; APicture: TPicture);
    { Drop all images (frees every master). }
    procedure Clear;

    { Number of stored images. }
    function Count: Integer;
    { The name at AIndex, or '' when AIndex is out of range. }
    function NameOf(AIndex: Integer): string;
    { Index of the (case-sensitive) name AName, or -1 when absent. }
    function IndexOf(const AName: string): Integer;
    { True when AName is stored. }
    function Contains(const AName: string): Boolean;

    { Return a NEW caller-owned bitmap: the master for AName scaled to fit an
      ASizePx square (aspect preserved, centered on a transparent background).
      Returns an empty transparent square when AName is missing (never nil, never
      raises). ASizePx <= 0 is clamped to a 1px square.

      The scale is served from the render cache, so repeated calls cost one
      allocation + copy rather than a fresh rmFineResample. The COPY is what makes
      it safe to mutate the result in place (see TyTintBitmapAlpha). When you only
      need to blit, prefer GetCachedBitmap and skip the copy entirely. }
    function GetBitmap(const AName: string; ASizePx: Integer): TBGRABitmap;

    { The cached render of AName at ASizePx — a BORROWED reference owned by this
      collection. The caller must NOT Free it and must NOT modify its pixels; it
      stays valid until the next mutation (Version bump) or until evicted by a
      later GetCachedBitmap / CacheCapacity change, so blit it and drop it.

      Returns nil when there is nothing to draw (AName missing). Unlike GetBitmap
      this allocates nothing on a cache hit, which is the point: a repaint that
      blits N icons does no per-icon allocation and no per-icon resample.
      ASizePx <= 0 is clamped to a 1px square. }
    function GetCachedBitmap(const AName: string; ASizePx: Integer): TBGRABitmap;

    { Number of cached (name, sizePx) renders currently held. Diagnostics / tests. }
    function CacheCount: Integer;
    { True when (AName, ASizePx) is currently cached. A pure query: unlike
      GetCachedBitmap it does NOT count as a use, so it cannot disturb the LRU
      order. Diagnostics / tests. }
    function IsCached(const AName: string; ASizePx: Integer): Boolean;

    { Bumped on every mutation (AddBitmap / AddPicture / Clear). Consumers that
      cache anything derived from this collection can compare it to detect staleness.
      Wraps at 2^32 mutations.
      Named ChangeStamp, not Version: TTyComponent publishes `Version: string` = the
      LIBRARY version, and one name carrying two unrelated meanings on the same class
      is a trap — code would read the counter while the Object Inspector showed the
      library string. (Was `Version: Cardinal` up to 2.2.x.) }
    property ChangeStamp: Cardinal read FChangeStamp;
    { Upper bound on cached renders; least-recently-used entries are evicted past
      it. Lowering it evicts immediately. Values < 1 clamp to 1 (a cap of 0 would
      evict the very entry GetCachedBitmap is about to return). Public, not
      published: it is a memory knob with no visual effect, and publishing it would
      put a number in every .lfm that nobody authored. }
    property CacheCapacity: Integer read FCacheCapacity write SetCacheCapacity;
    { The masters, and the .lfm's whole picture payload. The setter looks redundant
      — nothing "assigns a collection" — but TWriter.WriteProperty SKIPS a property
      with no setter, so without it the designer would save a form with no images
      at all and no error to explain it. That exact bug shipped once here already
      (commit 7d2c03d, the grid's Columns). The reader does not use the setter:
      vaCollection goes through ReadCollection. }
    property Images: TTyImageItems read FImages write SetImages;
  end;

  { TTyImageCollection publishes TTyCustomImageCollection's properties; everything lives in TTyCustomImageCollection. }
  TTyImageCollection = class(TTyCustomImageCollection)
  published
    property Version;
    property Images;
  end;

  { An ordered, NAME-keyed selection of icons -- and, because it descends from LCL's
    TCustomImageList, something a stock LCL control can consume directly.

    TWO HALVES, and both are needed. Its own consumers render ON DEMAND: RenderIndex(i, anyPx)
    rasterises a vector at exactly the size the paint asked for, at any DPI and any row height.
    LCL's interface cannot express that -- Count is a non-virtual property over a private field,
    the deepest Draw is bypassed whenever the canvas scale factor is not 1, and several
    consumers take the native handle instead of drawing at all -- so for LCL it ALSO keeps a
    baked set of rasters at registered widths. Descending costs the on-demand path nothing; the
    two are additive, which is the whole point.

    THREE INVARIANTS, each measured on a patched build rather than reasoned about:

    * Count means ONE thing. This class used to declare `function Count` returning Names.Count,
      which HIDES the inherited property with no diagnostic at all -- the same object answered
      2 through a TTyVirtualImageList reference and 0 through a TCustomImageList one. It is
      gone. The baked count is the count; where the NAME list is meant, Names.Count is spelled
      out.

    * The base width is registered FIRST. Count routes through GetResolution(FWidth), and
      GetResolution CREATES a resolution when that width is not registered -- one bounds check
      would then rescale every image (measured: ResolutionCount 2 -> 3 from a single Count).
      ApplySize registers the base width first, which makes Count a read.

    * DefaultSize and Width are the SAME state. They were two fields, and a patched build drew
      the same object at 20px through one reference type and 16px through the other -- silently,
      in the size a user actually sees. DefaultSize is now a view of Width. }
  TTyCustomVirtualImageList = class(TCustomImageList)
  private
    type
      { One rendered glyph: what it shows (name, size, colour) and when it was last asked for. }
      TGlyphSlot = record
        Bmp: TBGRABitmap;   // owned
        Name: string;
        Size: Integer;
        Color: TTyColor;
        Source: Integer;    // ResolveSource's answer: 1 = a tinted collection image, 2 = a font glyph
        Tick: Int64;
      end;
  private
    FCollection: TTyCustomImageCollection;
    FIconFont: TTyCustomIconFont;
    FNames: TStrings;          // ordered image NAMES to expose (a TStringList)
    FBaseSize: Integer;        // the authoritative logical edge; Width mirrors it
    FMultiResolution: Boolean;
    { True while Refill runs, up to and including the EndUpdate that tells the consumers: a
      Refill asked for from in there is not run inside it (see Refill). }
    FFilling: Boolean;
    { A Refill asked for during a fill that needs one: run again once the fill is over. }
    FRefillAgain: Boolean;
    FFillCount: Integer;
    FGlyphColor: TTyColor;
    { The borrowed-bitmap contract of CachedIndex has to hold for glyphs too, and an icon
      font has no cache of its own to borrow from -- RenderGlyph mints a new bitmap every
      call. A few slots keyed on (name, size, colour), the least recently used going first: a
      tree draws a handful of different glyphs per frame, each in the ink of its row's state,
      and with one slot every row of every frame went back to the font. All of them belong to
      one font ChangeStamp and are dropped together when it moves. }
    FGlyphCache: array of TGlyphSlot;
    FGlyphCacheCount: Integer;
    FGlyphCacheTick: Int64;
    FGlyphCacheVersion: Integer;
    { The collection ChangeStamp the TINTED images in the same cache belong to (TintImages):
      a collection edit drops them, as a font edit drops the glyphs. }
    FTintCacheStamp: Cardinal;
    FAutoFill: Boolean;
    FTintImages: Boolean;
    { #421. How a disabled host shows this list's images: VCL TVirtualImageList's three. }
    FDisabledGrayscale: Boolean;
    FDisabledOpacity: Byte;
    FDisabledSuffix: string;
    { True while this list writes FNames itself (AutoFill): NamesChanged then knows the change
      is the collection's and not a caller's write it has to undo. }
    FSyncingNames: Boolean;
    { True while FNames is written by a caller that rebuilds everything itself right after
      (Loaded, SetCollection): NamesChanged then bakes nothing, so the list is filled once. }
    FQuietNames: Boolean;
    { What the baked side holds, so that a name added at the end can render on its own instead of
      clearing and rendering the whole list. That rebuild made a loop of N adds cost 2N^2 renders
      (#202). FBakeValid is False from the start of a fill until it finishes, and after a source
      is freed: the slots then cannot be trusted and the next change rebuilds them. }
    FBakeValid: Boolean;
    FBakedNames: array of string;
    FBakedStamp: Cardinal;        // the collection's ChangeStamp when the slots were baked
    FBakedFontVersion: Integer;   // the font's Version when the slots were baked
    { Observers. This list had NO change notification of any kind, and its FNames was a bare
      TStringList with no OnChange -- so anything holding rendered copies of these icons (the
      LCL bridge is the first, but a cache in a control is the same shape) had no way to learn
      that Names, Collection or IconFont had moved under it. Multicast rather than a single
      published OnChange, and for the reason TTyEdit records: a control assigning the published
      event would silently overwrite whatever the application had put there. }
    FChangeHandlers: TMethodList;
    procedure NamesChanged(Sender: TObject);
    procedure Changed;
    function GetDefaultSize: Integer;
    procedure SetDefaultSize(AValue: Integer);
    procedure SetMultiResolution(AValue: Boolean);
    function GetTyVersion: string;
    procedure ApplySize;
    procedure ReadDesignLeft(Reader: TReader);
    procedure WriteDesignLeft(Writer: TWriter);
    procedure ReadDesignTop(Reader: TReader);
    procedure WriteDesignTop(Writer: TWriter);
    procedure SwallowLegacyBlob(AStream: TStream);
    procedure SetCollection(AValue: TTyCustomImageCollection);
    procedure SetIconFont(AValue: TTyCustomIconFont);
    procedure SetGlyphColor(AValue: TTyColor);
    procedure SetNames(AValue: TStrings);
    procedure SetAutoFill(AValue: Boolean);
    procedure SetTintImages(AValue: Boolean);
    procedure SetDisabledGrayscale(AValue: Boolean);
    procedure SetDisabledOpacity(AValue: Byte);
    procedure SetDisabledSuffix(const AValue: string);
    { What the hosts drawing this list are told when only the disabled look changed: the
      baked rasters do not hold it, so nothing is re-baked. }
    procedure DisabledLookChanged;
    function NamesIsStored: Boolean;
    { AutoFill: make Names the collection's names, in its order. True when Names changed. }
    function SyncAutoFill: Boolean;
    { The collection or the icon font announced a change (their multicast change lists). }
    procedure SourceChanged(Sender: TObject);
    procedure DropGlyphCache;
    { The colour a font glyph is drawn in for a host that passes AInk: GlyphColor when it
      names one, else the host's ink, else opaque black. }
    function GlyphInk(AInk: TTyColor): TTyColor;
    { The font glyph (ASource = 2) or the tinted collection image (ASource = 1) AName at
      ASizePx in AColor, from the glyph cache. Borrowed. }
    function CachedGlyph(ASource: Integer; const AName: string; ASizePx: Integer;
      AColor: TTyColor): TBGRABitmap;
    { True when every baked slot is still what its name draws, and the names only grew at the end. }
    function BakedSlotsStillStand: Boolean;
    { Render the names from AFrom on into new slots. }
    procedure BakeSlots(AFrom: Integer);
    { Record what the slots now hold. AFrom: names before it are already recorded. }
    procedure NoteBaked(AFrom: Integer);
    { Which source owns AIndex: the collection when it HAS the name, else the icon font when
      it has the glyph. Returns '' in ASourceName when neither does. }
    function ResolveSource(AIndex: Integer; out AName: string): Integer;
    { The same question for a picture by NAME: 1 = the collection has it, 2 = the icon font
      does, 0 = neither. ResolveSource asks it for the item's name. }
    function SourceOfName(const AName: string): Integer;
    { The picture AName of source ASource (SourceOfName's answer) at ASizePx, as CachedIndex
      hands an item: in the host's ink where that source takes it. BORROWED; nil for none. }
    function CachedByName(ASource: Integer; const AName: string; ASizePx: Integer;
      AInk: TTyColor): TBGRABitmap;
    { True when a picture of source ASource is drawn in the host's ink AInk (TakesHostInk's
      rule, by source). }
    function SourceTakesInk(ASource: Integer; AInk: TTyColor): Boolean;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    { The pixel blob TCustomImageList would stream, dropped outright rather than emptied --
      the body says why that distinction decides whether existing .lfm files get rewritten. }
    procedure DefineProperties(Filer: TFiler); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { The image name at AIndex, or '' when AIndex is out of range. }
    function NameOf(AIndex: Integer): string;
    { Index of the (case-sensitive) name AName, or -1 when absent. }
    function IndexOf(const AName: string): Integer;
    { Render item AIndex from the Collection into an ASizePx square (aspect
      preserved, centered on transparent). Caller OWNS the returned bitmap. Never
      nil: an empty transparent square when Collection is unset, AIndex is out of
      range, or the name is missing. ASizePx <= 0 is clamped to a 1px square. }
    function RenderIndex(AIndex, ASizePx: Integer;
      AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap;
    { The Collection's cached render of item AIndex at ASizePx — a BORROWED
      reference: do NOT Free it, do NOT modify its pixels, and do not hold it
      across another CachedIndex call. Returns nil when there is nothing to draw
      (no Collection, AIndex out of range, or the name is missing). This is the
      allocation-free path for paint code; use RenderIndex when you need to own or
      mutate the bitmap. ASizePx <= 0 is clamped to a 1px square.

      AInk, here and on RenderIndex and DrawIndex, is the ink of whoever is drawing: the
      colour of the text the icon sits beside, for that row's state. Only an item that
      TakesHostInk is drawn in it; every other item, and every item when AInk is left at
      TyGlyphColorDefault, comes out exactly as without it. }
    function CachedIndex(AIndex, ASizePx: Integer;
      AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap;
    { True when item AIndex is drawn in the ink its host passes: an icon-font glyph -- or,
      with TintImages, an image from the Collection -- while GlyphColor is left at
      TyGlyphColorDefault. False for a Collection image without TintImages (it carries its
      own colours), for anything once GlyphColor names a colour, and for an index that draws
      nothing. }
    function TakesHostInk(AIndex: Integer): Boolean;
    { #421. The PAIRED disabled picture of item AIndex: its name with DisabledSuffix appended,
      when the Collection or the IconFont has a picture by that name ('save' ->
      'save_Disabled' for the suffix '_Disabled'); '' when there is none, when DisabledSuffix
      is '' (the default), or for an index out of range. The pair need not be in Names. }
    function DisabledNameOf(AIndex: Integer): string;
    { #421. Item AIndex as a DISABLED host shows it, an ASizePx square the caller owns; nil
      when there is nothing to draw. Every Ty control that draws an image of this list for a
      disabled (ghosted) row, item or button comes here, through the tyControls.ImageDraw
      helpers. In this order:
        * the paired picture (DisabledNameOf), drawn as it is -- it IS the disabled art --
          and in the host's ink where its source takes the ink (a font glyph, or a collection
          image with TintImages);
        * an item drawn in the host's ink AInk (TakesHostInk) as it is: the ink of a disabled
          row is already its disabled ink;
        * any other item faded to DisabledOpacity, and grey with DisabledGrayscale
          (TyDisableBitmap). }
    function RenderDisabledIndex(AIndex, ASizePx: Integer;
      AInk: TTyColor = TyGlyphColorDefault): TBGRABitmap;
    { Paint item AIndex onto ACanvas at (AX, AY) at the list's DefaultSize.

      DELIBERATELY LCL's signature, argument for argument (imglist.pp:356
      `Draw(ACanvas: TCanvas; AX, AY, AIndex: Integer; AEnabled: Boolean = True)`).
      This method used to be Draw(ACanvas, AIndex, AX, AY, ASizePx) -- LCL's NAME with
      the index and the coordinates TRANSPOSED and a size appended. Every argument is an
      Integer, so the natural port of `Images.Draw(C, X, Y, Idx)` was to add the size and
      get `Draw(C, X, Y, Idx, 16)`, which compiled and drew image number X at (Y, Idx).
      The size-carrying form still exists as DrawIndex; the 4-Integer shape no longer
      does, so the old call site fails to COMPILE rather than transposing in silence.

      AEnabled=False draws the icon DIMMED -- the cut / unavailable / disabled look.
      NOTE that it is ENABLED, not Ghosted: the two are negations of one another and
      both are Booleans, so the wrong polarity compiles cleanly and draws every icon
      disabled. That bug has already shipped once in this library. By default alpha only:
      the icon keeps its colours and loses its presence, which is what "unavailable" should
      look like -- recolouring would say "different", not "faded". DisabledGrayscale,
      DisabledOpacity and DisabledSuffix change that per list (RenderDisabledIndex, #421).

      Guards every edge case (nil canvas/Collection, bad index) so it never raises. }
    procedure Draw(ACanvas: TCanvas; AX, AY, AIndex: Integer;
      AEnabled: Boolean = True);
    { The size-carrying form: (AIndex, AX, AY, ASizePx), as Draw used to be. Renamed so
      that the two orders cannot be confused -- paint code in this library needs an
      explicit pixel size (it scales with DPI and with the row height), and LCL's Draw
      has nowhere to put one. AGhosted is the NEGATION of Draw's AEnabled, kept in that
      polarity because that is what the callers upstream of it carry. An item drawn in AInk
      (see CachedIndex) is not dimmed by AGhosted: an unavailable row's ink is already its
      unavailable ink. }
    procedure DrawIndex(ACanvas: TCanvas; AIndex, AX, AY, ASizePx: Integer;
      AGhosted: Boolean = False; AInk: TTyColor = TyGlyphColorDefault);
    { Re-render every BAKED slot from the names. Automatic on load and whenever a change can reach
      a slot that is already baked -- including an edit of the Collection or the IconFont, which
      this list observes; names added at the end render on their own. An explicit call is only
      for a source this component cannot observe. }
    procedure Refill;
    { How many times the whole list has been rebuilt. Count cannot tell a rebuild from none. Names
      added at the end do not count: they render without touching the other slots. }
    property FillCount: Integer read FFillCount;
    { Subscribe to "something about this list changed": Names, Collection, IconFont,
      DefaultSize, GlyphColor, TintImages, or an edit inside the collection or the font that
      reached a baked slot. Remove in your destructor. A control normally uses LCL's
      RegisterChanges(TChangeLink) instead, which hears every rebuild. }
    procedure AddHandlerOnChange(const AHandler: TNotifyEvent; AsFirst: Boolean = False);
    procedure RemoveHandlerOnChange(const AHandler: TNotifyEvent);
    { override, not a new method: TLCLComponent declares this virtual (lclclasses.pp:57), and
      hiding it would give the wrong answer to anyone holding the list as a TLCLComponent. }
    procedure RemoveAllHandlersOfObject(AnObject: TObject); override;
    { The raster image source. Setting it registers a FreeNotification so the
      reference is nil'd automatically if the collection is freed first, and subscribes to
      the collection's changes: an image added, removed, renamed or given new pixels re-bakes
      what it reaches (or, with AutoFill, re-fills the names) and tells this list's
      consumers. }
    property Collection: TTyCustomImageCollection read FCollection write SetCollection;
    { A SECOND source: an icon font, so the same list can expose vector glyphs by name.

      This is what puts icon-font icons on a tree, a menu or a toolbar at all: every Images
      property in this library is a TCustomImageList, and this list is one; an icon font is
      not, so it always reaches a control through a list.

        VirtualImageList1.IconFont   := LucideIconFont1;
        VirtualImageList1.Names.Text := 'house'#13'settings'#13'search';
        TreeView1.Images := VirtualImageList1;

      The list subscribes to the font's change list too, so an edit of its Glyphs or a new
      FontFamily / FontFile re-bakes the list and repaints its consumers.

      BOTH sources may be set. Per NAME, the collection is asked first and the font second,
      so a list can mix hand-drawn raster art with font glyphs. Deliberately per name and not
      "collection wins outright": an outright winner would make the other property silently
      inert, which is the defect class this library spends the most effort on. }
    property IconFont: TTyCustomIconFont read FIconFont write SetIconFont;
    { The ordered image NAMES, one per line — a key into Collection, or a glyph name in
      IconFont. With AutoFill on, the list writes this itself and it is not streamed: see
      AutoFill for what happens to a write. }
    property Names: TStrings read FNames write SetNames stored NamesIsStored;
    { Expose every image of Collection, in the collection's order (Delphi's
      TVirtualImageList.AutoFill). Names then follows the collection by itself -- an image
      added, renamed or removed there is added, renamed or removed here -- and is not written
      to the .lfm.

      While it is on, Names belongs to the collection: a write to it is undone at run time
      (Names.Add, Names.Text := ... leave Names as the collection has it), and assigning it in
      the Object Inspector is refused with a message that says to turn AutoFill off first.
      Turning AutoFill off keeps the names it had filled in; from then on they are this list's
      own and are streamed.

      An IconFont is NEVER auto-filled: a bundled pack has thousands of glyphs, and baking them
      all for the native controls takes seconds. Font glyphs are named in Names, which needs
      AutoFill off; with AutoFill on a list over only a font is empty. Since an index is a
      position in the collection, re-ordering the collection moves an AutoFill list's indices:
      a control that keeps an ImageName keeps its icon, one that keeps only an index does not. }
    property AutoFill: Boolean read FAutoFill write SetAutoFill default False;
    { Default item edge in LOGICAL px, used by consumers that don't pass a size. }
    property DefaultSize: Integer read GetDefaultSize write SetDefaultSize default 16;
    { Bake the 1.5x / 2x / 3x rasters too, so a stock consumer picks a crisp one per monitor
      instead of stretching the base. Turn it off for a consumer that only ever pulls the base
      width -- TTyTreeView paints through Images.Draw -> GetResolution(FWidth) and does exactly
      that, so for a tree the other three are rendered for nothing. }
    property MultiResolution: Boolean read FMultiResolution write SetMultiResolution default True;
    { TCustomImageList publishes NOTHING, so the library-wide version property is re-declared
      here rather than inherited. test.version requires it of every registered component, and
      its editor is registered for this class explicitly in tyControls.Design. }
    property Version: string read GetTyVersion stored False;
    { Ink for glyphs taken from IconFont, and for Collection images when TintImages is on.
      Raster images otherwise carry their own colour and ignore it.

      TyGlyphColorDefault (the default) names no colour: the glyph takes the ink of whoever
      draws it. A Ty control passes the colour of the text the icon sits beside, for that
      row's state, so the icons of a tree follow the theme, the selection and a disabled row.
      Where nothing supplies an ink -- an LCL control drawing the baked rasters, a caller
      that passes none -- such a glyph is opaque black; it is never invisible.

      Any other value is that colour, in every host and every row state. }
    property GlyphColor: TTyColor read FGlyphColor write SetGlyphColor default TyGlyphColorDefault;
    { Treat the Collection's images as MASKS: keep each pixel's alpha and draw it in the ink a
      font glyph would get (GlyphColor's rule above: GlyphColor when set, else the host's ink,
      else opaque black -- which is also what the baked rasters for an LCL control get). For a
      set of monochrome icons drawn in one colour, so they follow the theme, the selection and
      a disabled row the way font glyphs do. TakesHostInk answers True for them.

      Off (the default), an image keeps its own colours in every host. Font glyphs are drawn
      in the ink either way. }
    property TintImages: Boolean read FTintImages write SetTintImages default False;
    { #421, VCL TVirtualImageList.DisabledGrayscale. On, an image a disabled host shows is
      grey as well as faded: its colours become their brightness, so a coloured icon reads as
      unavailable and not merely paler. Off (the default) it keeps its colours. Not for a
      picture drawn in the host's ink (a font glyph, a TintImages mask: that ink is already
      the disabled ink) nor for a paired disabled picture (DisabledSuffix), which are drawn as
      they are. }
    property DisabledGrayscale: Boolean read FDisabledGrayscale write SetDisabledGrayscale default False;
    { #421, VCL TVirtualImageList.DisabledOpacity: how much of an image's alpha a disabled host
      keeps, 0..255. 96 (the default, TyGhostedAlpha) is the library's one "unavailable" look,
      the fade every disabled image has always had; VCL's default is 125. 255 leaves the alpha
      alone (with DisabledGrayscale, a grey image at full strength). The same exceptions as
      DisabledGrayscale. }
    property DisabledOpacity: Byte read FDisabledOpacity write SetDisabledOpacity default TyGhostedAlpha;
    { #421, after VCL TVirtualImageList.DisabledSuffix: names the PAIRED disabled picture. With
      it set (say '_Disabled'), a disabled host showing the item 'save' shows the picture
      'save_Disabled' instead, when the Collection or the IconFont has one by that name --
      drawn as it is, not faded or greyed again; without one, the item is faded
      (DisabledOpacity, DisabledGrayscale). The pair need not be listed in Names. '' (the
      default) pairs nothing, so a collection that happens to hold such names draws as it
      always did. VCL's default is '_Disabled', and there it only names the disabled copies the
      list makes of its own items. Names are case-sensitive, as everywhere in this list. }
    property DisabledSuffix: string read FDisabledSuffix write SetDisabledSuffix;
  end;

  { TTyVirtualImageList publishes TTyCustomVirtualImageList's properties; everything lives in TTyCustomVirtualImageList. }
  TTyVirtualImageList = class(TTyCustomVirtualImageList)
  published
    property Collection;
    property AutoFill;
    property IconFont;
    property Names;
    property DefaultSize;
    property MultiResolution;
    property Version;
    property GlyphColor;
    property TintImages;
    property DisabledGrayscale;
    property DisabledOpacity;
    property DisabledSuffix;
  end;

{ Scale every pixel's alpha by AFactor/255. Exported because the ghosted draw is the
  library's one "unavailable" look and other painters should reach for the same one. }
procedure TyFadeBitmapAlpha(ABmp: TBGRABitmap; AFactor: Byte);
{ #421. The disabled look of a picture, in place: every pixel's alpha scaled by AOpacity/255
  (255 leaves it), and with AGrayscale its colour replaced by its luma (VCL's weights,
  0.299 R + 0.587 G + 0.114 B), so the picture keeps its shading and loses its hue. What
  TTyVirtualImageList.RenderDisabledIndex applies with the list's DisabledOpacity and
  DisabledGrayscale. A nil / empty bitmap is a no-op. }
procedure TyDisableBitmap(ABmp: TBGRABitmap; AOpacity: Byte; AGrayscale: Boolean);

implementation

{ Scale every pixel's alpha by AFactor/255, so a masked icon fades evenly and its
  antialiased edges fade with it. }
procedure TyFadeBitmapAlpha(ABmp: TBGRABitmap; AFactor: Byte);
var
  p: PBGRAPixel;
  i: Integer;
begin
  if (ABmp = nil) or (ABmp.NbPixels <= 0) then Exit;
  p := ABmp.Data;
  for i := 0 to ABmp.NbPixels - 1 do
  begin
    p^.alpha := (p^.alpha * AFactor) div 255;
    Inc(p);
  end;
  ABmp.InvalidateBitmap;
end;

procedure TyDisableBitmap(ABmp: TBGRABitmap; AOpacity: Byte; AGrayscale: Boolean);
var
  p: PBGRAPixel;
  i: Integer;
  g: Byte;
begin
  if (ABmp = nil) or (ABmp.NbPixels <= 0) then Exit;
  if AOpacity < 255 then TyFadeBitmapAlpha(ABmp, AOpacity);
  if not AGrayscale then Exit;
  p := ABmp.Data;
  for i := 0 to ABmp.NbPixels - 1 do
  begin
    { Integer weights summing to 1000, rounded: VCL's 0.299 / 0.587 / 0.114. }
    g := (299 * p^.red + 587 * p^.green + 114 * p^.blue + 500) div 1000;
    p^.red := g;
    p^.green := g;
    p^.blue := g;
    Inc(p);
  end;
  ABmp.InvalidateBitmap;
end;

procedure TyTintBitmapAlpha(ABmp: TBGRABitmap; AColor: TTyColor);
var
  p: PBGRAPixel;
  i: Integer;
  r, g, b: Byte;
begin
  if (ABmp = nil) or (ABmp.NbPixels <= 0) then Exit;
  r := TyRedOf(AColor);
  g := TyGreenOf(AColor);
  b := TyBlueOf(AColor);
  p := ABmp.Data;
  for i := 0 to ABmp.NbPixels - 1 do
  begin
    // Keep the mask's alpha (incl. antialiased edges); replace only the RGB.
    p^.red := r; p^.green := g; p^.blue := b;
    Inc(p);
  end;
  ABmp.InvalidateBitmap;
end;

{ ---- PNG <-> base64 ---- }

type
  { Scratch buffer for the decode loop. 8 KB is well past a typical icon PNG, so
    most payloads come out in one or two reads. }
  TTyB64Buf = array[0..8191] of Byte;

{ Encode ABmp as a PNG and return it base64-encoded. '' for a nil / empty bitmap.
  Deliberately BGRA-native (TBGRABitmap.SaveToStreamAsPng): the pixels never pass
  through TPicture or MakeBitmapCopy, which is the round trip that has already
  turned a runtime BGRA bitmap ENTIRELY BLACK in this library. }
function TyBitmapToPngBase64(ABmp: TBGRABitmap): string;
var
  raw: TMemoryStream;
  b64: TStringStream;
  enc: TBase64EncodingStream;
begin
  Result := '';
  if (ABmp = nil) or (ABmp.Width <= 0) or (ABmp.Height <= 0) then Exit;
  raw := TMemoryStream.Create;
  try
    ABmp.SaveToStreamAsPng(raw);
    raw.Position := 0;
    b64 := TStringStream.Create('');
    try
      enc := TBase64EncodingStream.Create(b64);
      try
        enc.CopyFrom(raw, raw.Size);
      finally
        enc.Free;   // flushes the tail; MUST precede reading b64
      end;
      Result := b64.DataString;
    finally
      b64.Free;
    end;
  finally
    raw.Free;
  end;
end;

{ Decode a base64 PNG back into a NEW caller-owned TBGRABitmap, or nil when the
  text is empty or does not decode. Never raises: a hand-edited .lfm with a
  mangled payload must leave the icon blank, not stop the form from loading. }
function TyPngBase64ToBitmap(const AText: string): TBGRABitmap;
var
  b64: TStringStream;
  dec: TBase64DecodingStream;
  raw: TMemoryStream;
  bmp: TBGRABitmap;
  buf: TTyB64Buf;
  n: LongInt;
begin
  Result := nil;
  if AText = '' then Exit;
  try
    b64 := TStringStream.Create(AText);
    try
      dec := TBase64DecodingStream.Create(b64);
      try
        raw := TMemoryStream.Create;
        try
          // Read until the decoder runs dry, rather than CopyFrom(dec, 0): that
          // overload seeks the SOURCE to 0 and trusts its Size, and a base64
          // decoding stream knows neither reliably.
          buf := Default(TTyB64Buf);
          repeat
            n := dec.Read(buf, SizeOf(buf));
            if n > 0 then raw.WriteBuffer(buf, n);
          until n <= 0;
          if raw.Size <= 0 then Exit;
          raw.Position := 0;
          bmp := TBGRABitmap.Create;
          try
            bmp.LoadFromStream(raw);
          except
            bmp.Free;
            raise;
          end;
          if (bmp.Width <= 0) or (bmp.Height <= 0) then
          begin
            bmp.Free;
            Exit;
          end;
          Result := bmp;
        finally
          raw.Free;
        end;
      finally
        dec.Free;
      end;
    finally
      b64.Free;
    end;
  except
    // Corrupt base64 or corrupt PNG. Swallowed on purpose (see above); the item's
    // IsDecodable is how a caller tells "corrupt" from "empty".
    Result := nil;
  end;
end;

{ ---- TTyImageItem ---- }

constructor TTyImageItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FImageName := '';
  FPngBase64 := '';
  FMaster := nil;
  FDecoded := False;
end;

destructor TTyImageItem.Destroy;
var
  coll: TTyCustomImageCollection;
begin
  { The inherited destructor takes the item out of its collection, and that is a change the
    collection's observers hear -- after the item has left, not while it is still listed with
    its master already freed (a list re-baking right then would draw from freed pixels). }
  coll := OwnerCollection;
  if coll <> nil then coll.BeginUpdate;
  try
    FreeAndNil(FMaster);
    FDecoded := True;   // nothing to decode any more
    inherited Destroy;
  finally
    if coll <> nil then coll.EndUpdate;
  end;
end;

procedure TTyImageItem.DropDecoded;
begin
  FreeAndNil(FMaster);
  FDecoded := False;
end;

function TTyImageItem.GetMaster: TBGRABitmap;
begin
  if not FDecoded then
  begin
    // Decode once per payload, success or failure; a corrupt payload must not be
    // re-decoded on every paint.
    FMaster := TyPngBase64ToBitmap(FPngBase64);
    FDecoded := True;
  end;
  Result := FMaster;
end;

function TTyImageItem.IsDecodable: Boolean;
begin
  Result := GetMaster <> nil;
end;

function TTyImageItem.MasterSize: Integer;
var
  m: TBGRABitmap;
begin
  m := GetMaster;
  if m = nil then Exit(0);
  if m.Width >= m.Height then
    Result := m.Width
  else
    Result := m.Height;
end;

function TTyImageItem.GetDisplayName: string;
begin
  // What the stock collection editor lists. The size makes a multi-resolution
  // name readable at a glance ('save (48)' next to 'save (16)') instead of two
  // identical rows.
  if FImageName = '' then
    Result := inherited GetDisplayName
  else if MasterSize > 0 then
    Result := FImageName + ' (' + IntToStr(MasterSize) + ')'
  else
    Result := FImageName + ' (empty)';
end;

function TTyImageItem.OwnerCollection: TTyCustomImageCollection;
begin
  if Collection is TTyImageItems then
    Result := TTyImageItems(Collection).FOwner
  else
    Result := nil;
end;

procedure TTyImageItem.NoteNameTouched(const AName: string);
var
  coll: TTyCustomImageCollection;
begin
  coll := OwnerCollection;
  if coll <> nil then coll.NameTouched(AName);
end;

{ Each setter below makes two or three changes in a row (the old name, the new one, the item).
  Bracketed so an observer hears the finished edit once, not each half of it. }

procedure TTyImageItem.SetIndex(Value: Integer);
var
  coll: TTyCustomImageCollection;
begin
  coll := OwnerCollection;
  if coll <> nil then coll.BeginUpdate;
  try
    inherited SetIndex(Value);
    NoteNameTouched(FImageName);
  finally
    if coll <> nil then coll.EndUpdate;
  end;
end;

procedure TTyImageItem.SetImageName(const AValue: string);
var
  coll: TTyCustomImageCollection;
begin
  if FImageName = AValue then Exit;
  coll := OwnerCollection;
  if coll <> nil then coll.BeginUpdate;
  try
    NoteNameTouched(FImageName);   // the old name just lost a master
    FImageName := AValue;
    NoteNameTouched(FImageName);
    Changed(False);   // -> TTyImageItems.Update -> the owner's Changed
  finally
    if coll <> nil then coll.EndUpdate;
  end;
end;

procedure TTyImageItem.SetPngBase64(const AValue: string);
var
  coll: TTyCustomImageCollection;
begin
  if FPngBase64 = AValue then Exit;
  coll := OwnerCollection;
  if coll <> nil then coll.BeginUpdate;
  try
    FPngBase64 := AValue;
    DropDecoded;      // the cached bitmap belongs to the OLD payload
    NoteNameTouched(FImageName);
    Changed(False);
  finally
    if coll <> nil then coll.EndUpdate;
  end;
end;

procedure TTyImageItem.SetBitmap(ABmp: TBGRABitmap);
begin
  SetPngBase64(TyBitmapToPngBase64(ABmp));
end;

procedure TTyImageItem.Assign(ASource: TPersistent);
var
  coll: TTyCustomImageCollection;
begin
  if ASource is TTyImageItem then
  begin
    coll := OwnerCollection;
    if coll <> nil then coll.BeginUpdate;
    try
      NoteNameTouched(FImageName);
      FImageName := TTyImageItem(ASource).FImageName;
      // Copy the PAYLOAD, not the decoded bitmap: two items must never share one
      // TBGRABitmap, and the payload is the source of truth anyway.
      FPngBase64 := TTyImageItem(ASource).FPngBase64;
      DropDecoded;
      NoteNameTouched(FImageName);
      Changed(False);
    finally
      if coll <> nil then coll.EndUpdate;
    end;
  end
  else
    inherited Assign(ASource);
end;

{ ---- TTyImageItems ---- }

constructor TTyImageItems.Create(AOwner: TTyCustomImageCollection);
begin
  inherited Create(TTyImageItem);
  FOwner := AOwner;
end;

function TTyImageItems.GetOwner: TPersistent;
begin
  Result := FOwner;   // makes the collection editor and the streamer find the component
end;

function TTyImageItems.GetItem(AIndex: Integer): TTyImageItem;
begin
  Result := TTyImageItem(inherited Items[AIndex]);
end;

procedure TTyImageItems.SetItem(AIndex: Integer; AValue: TTyImageItem);
begin
  inherited Items[AIndex] := AValue;
end;

function TTyImageItems.Add: TTyImageItem;
begin
  Result := TTyImageItem(inherited Add);
end;

procedure TTyImageItems.BeginUpdate;
begin
  inherited BeginUpdate;
  if FOwner <> nil then FOwner.BeginUpdate;
end;

procedure TTyImageItems.EndUpdate;
begin
  { The inherited one first: it ends in Update(nil) -> the owner's Changed, which must still land
    inside the owner's bracket to be announced with the rest. }
  try
    inherited EndUpdate;
  finally
    if FOwner <> nil then FOwner.EndUpdate;
  end;
end;

procedure TTyImageItems.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  inherited Notify(AItem, AAction);
  { TCollection.Delete announces cnDeleting and then frees the item, whose destructor announces
    cnExtracting; that second one is heard once the item is gone, so it is the one that counts. }
  if AAction = cnDeleting then Exit;
  if FOwner <> nil then
    FOwner.NameTouched(TTyImageItem(AItem).ImageName);   // add / delete / extract all stale the name index and cache
end;

procedure TTyImageItems.Update(AItem: TCollectionItem);
begin
  inherited Update(AItem);
  if FOwner <> nil then
    FOwner.Changed;   // an item's ImageName / PngBase64 changed
end;

{ ---- TTyImageCacheEntry ---- }

constructor TTyImageCacheEntry.Create(AOwnedBmp: TBGRABitmap; ATick: Int64);
begin
  inherited Create;
  FBmp := AOwnedBmp;   // takes ownership
  FTick := ATick;
end;

destructor TTyImageCacheEntry.Destroy;
begin
  FBmp.Free;
  inherited Destroy;
end;

{ ---- TTyCustomImageCollection ---- }

constructor TTyCustomImageCollection.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FImages := TTyImageItems.Create(Self);
  FNames := TStringList.Create;
  FNames.CaseSensitive := True;  // names are case-sensitive keys (per the contract)
  FNamesStamp := FChangeStamp;   // both start empty, so the snapshot starts valid
  FNameStamps := TStringList.Create;
  FNameStamps.CaseSensitive := True;   // must precede Sorted: it selects the compare
  FNameStamps.UseLocale := False;      // a lookup, not a display order
  FNameStamps.Sorted := True;

  FCache := TStringList.Create;
  FCache.OwnsObjects := True;    // frees each TTyImageCacheEntry (and its render)
  FCache.CaseSensitive := True;  // must precede Sorted: it selects the compare
  FCache.Sorted := True;         // binary-search lookup on the composite key
  FCache.Duplicates := dupError;
  FCacheCapacity := TyImageCacheDefaultCapacity;
  FCacheStamp := FChangeStamp;
end;

destructor TTyCustomImageCollection.Destroy;
begin
  { Nil first, not just freed: nobody is to hear about a collection being taken apart (the
    observers are told by the free notification instead), and the inherited destructor's
    broadcast reaches Notification, which must find no list to search. }
  FreeAndNil(FChangeHandlers);
  FCache.Free;    // OwnsObjects frees every cached render
  // Detach first: TCollection.Clear notifies per item, and each notification would
  // otherwise call Changed on a half-destroyed component.
  FImages.FOwner := nil;
  FImages.Free;   // frees every item -> every decoded master
  FNames.Free;
  FNameStamps.Free;
  inherited Destroy;
end;

procedure TTyCustomImageCollection.NameTouched(const AName: string);
var
  i: Integer;
begin
  { Bracketed: Changed would otherwise tell the observers BEFORE the name's stamp below is
    written, and a list asking "did a name I baked change?" right then would answer no and keep
    the old picture for good. }
  BeginUpdate;
  try
    Changed;
    if AName = '' then Exit;   // an item not named yet: nothing can have baked it
    if FNameStamps.Find(AName, i) then
      FNameStamps.Objects[i] := TObject(PtrUInt(FChangeStamp))
    else
      FNameStamps.AddObject(AName, TObject(PtrUInt(FChangeStamp)));
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomImageCollection.AddHandlerOnChange(const AHandler: TNotifyEvent;
  AsFirst: Boolean);
begin
  if FChangeHandlers = nil then FChangeHandlers := TMethodList.Create;
  FChangeHandlers.Add(TMethod(AHandler), not AsFirst);
end;

procedure TTyCustomImageCollection.RemoveHandlerOnChange(const AHandler: TNotifyEvent);
begin
  if FChangeHandlers <> nil then FChangeHandlers.Remove(TMethod(AHandler));
end;

procedure TTyCustomImageCollection.RemoveAllHandlersOfObject(AnObject: TObject);
begin
  if FChangeHandlers <> nil then FChangeHandlers.RemoveAllMethodsOfObject(AnObject);
end;

procedure TTyCustomImageCollection.BeginUpdate;
begin
  Inc(FUpdateDepth);
end;

procedure TTyCustomImageCollection.EndUpdate;
begin
  if FUpdateDepth > 0 then Dec(FUpdateDepth);
  if (FUpdateDepth = 0) and FChangePending and not (csLoading in ComponentState) then
    NotifyChange;
end;

procedure TTyCustomImageCollection.NotifyChange;
begin
  FChangePending := False;
  if FChangeHandlers <> nil then FChangeHandlers.CallNotifyEvents(Self);
end;

procedure TTyCustomImageCollection.Loaded;
begin
  inherited Loaded;
  { Every item the reader delivered was a change nobody heard (see Changed). }
  if FChangePending and (FUpdateDepth = 0) then NotifyChange;
end;

procedure TTyCustomImageCollection.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then RemoveAllHandlersOfObject(AComponent);
end;

function TTyCustomImageCollection.NameChangedSince(const AName: string; AStamp: Cardinal): Boolean;
var
  i: Integer;
begin
  Result := FNameStamps.Find(AName, i)
    and (Cardinal(PtrUInt(FNameStamps.Objects[i])) > AStamp);
end;

class function TTyCustomImageCollection.CacheKey(const AName: string; ASizePx: Integer): string;
begin
  // #1 cannot appear in a practical image name, so it separates the two parts
  // without a collision between e.g. ('a', 11) and ('a1', 1).
  Result := AName + #1 + IntToStr(ASizePx);
end;

procedure TTyCustomImageCollection.Changed;
begin
  // Monotonic; SyncCache compares it lazily on the next read, so a mutation that
  // forgets to flush still cannot serve a stale render.
  Inc(FChangeStamp);
  { Observers hear it now, or at the end of the bracket or the load it is part of: during a
    load every item read is a change, and a list told per item would rebuild per item. }
  if (FUpdateDepth > 0) or (csLoading in ComponentState) then
    FChangePending := True
  else
    NotifyChange;
end;

procedure TTyCustomImageCollection.FlushCache;
begin
  FCache.Clear;   // OwnsObjects frees every render
  FCacheStamp := FChangeStamp;
end;

procedure TTyCustomImageCollection.SyncCache;
begin
  if FCacheStamp <> FChangeStamp then
    FlushCache;
end;

procedure TTyCustomImageCollection.TrimCacheTo(AMax: Integer);
var
  i, victim: Integer;
  oldest: Int64;
begin
  if AMax < 0 then AMax := 0;
  while FCache.Count > AMax do
  begin
    // Linear scan for the least-recently-used entry. The cache is small (capacity
    // entries) and this only runs on insert-when-full, so it stays cheaper than
    // maintaining an intrusive LRU order.
    victim := 0;
    oldest := TTyImageCacheEntry(FCache.Objects[0]).FTick;
    for i := 1 to FCache.Count - 1 do
      if TTyImageCacheEntry(FCache.Objects[i]).FTick < oldest then
      begin
        oldest := TTyImageCacheEntry(FCache.Objects[i]).FTick;
        victim := i;
      end;
    FCache.Delete(victim);   // OwnsObjects frees the entry + its render
  end;
end;

procedure TTyCustomImageCollection.SetCacheCapacity(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FCacheCapacity = AValue then Exit;
  FCacheCapacity := AValue;
  TrimCacheTo(FCacheCapacity);   // shrink now rather than at the next read
end;

function TTyCustomImageCollection.CacheCount: Integer;
begin
  Result := FCache.Count;
end;

function TTyCustomImageCollection.IsCached(const AName: string; ASizePx: Integer): Boolean;
begin
  if ASizePx < 1 then ASizePx := 1;
  SyncCache;   // a mutation since the last read means nothing is really cached
  Result := FCache.IndexOf(CacheKey(AName, ASizePx)) >= 0;
end;

procedure TTyCustomImageCollection.SetImages(AValue: TTyImageItems);
begin
  // Assign, never take the instance: the collection is ours for our whole life.
  // Only here so TWriter.WriteProperty does not skip Images — see the property.
  FImages.Assign(AValue);
end;

procedure TTyCustomImageCollection.SyncNames;
var
  i: Integer;
  nm: string;
begin
  if FNamesStamp = FChangeStamp then Exit;
  FNames.Clear;
  for i := 0 to FImages.Count - 1 do
  begin
    nm := FImages[i].ImageName;
    // Skip unnamed masters (a freshly-added OI row before it is filled in) and
    // fold a name's several resolutions into ONE entry: Count counts images.
    if (nm <> '') and (FNames.IndexOf(nm) < 0) then
      FNames.Add(nm);
  end;
  FNamesStamp := FChangeStamp;
end;

function TTyCustomImageCollection.RemoveMasters(const AName: string): Integer;
var
  i: Integer;
begin
  Result := 0;
  // Backwards: deleting shifts every later index down, and a forward loop would
  // step over the item that slid into the hole.
  for i := FImages.Count - 1 downto 0 do
    if FImages[i].ImageName = AName then
    begin
      FImages.Delete(i);
      Inc(Result);
    end;
end;

{ Where a new master of AName goes: the place of the name's first master, so that a REPLACED
  image keeps its position in the collection's order (Names / IndexOf are first-appearance
  order). At the end only when the name is new. Index-keyed controls over an AutoFill list
  address images by that position: a replace that moved the name to the end showed them the
  wrong picture. }
function NewMasterAt(AItems: TTyImageItems; AAt: Integer): TTyImageItem;
begin
  if (AAt >= 0) and (AAt < AItems.Count) then
    Result := TTyImageItem(AItems.Insert(AAt))
  else
    Result := AItems.Add;
end;

function FirstMasterOf(AItems: TTyImageItems; const AName: string): Integer;
begin
  for Result := 0 to AItems.Count - 1 do
    if AItems[Result].ImageName = AName then Exit;
  Result := -1;
end;

procedure TTyCustomImageCollection.AddBitmap(const AName: string; ABmp: TBGRABitmap);
var
  it: TTyImageItem;
  at: Integer;
begin
  if (AName = '') or (ABmp = nil) then Exit;
  BeginUpdate;   // observers hear the replaced image, not "gone", "unnamed", "blank"
  try
    at := FirstMasterOf(FImages, AName);   // nothing before it has this name, so it stays put
    RemoveMasters(AName);   // replace the NAME, not just one resolution
    it := NewMasterAt(FImages, at);
    it.ImageName := AName;
    it.SetBitmap(ABmp);     // encodes a PNG copy; the caller keeps theirs
    // Each of those already called Changed through the collection's Notify/Update.
  finally
    EndUpdate;
  end;
end;

procedure TTyCustomImageCollection.AddMasterBitmap(const AName: string; ABmp: TBGRABitmap);
var
  i, edge, at: Integer;
  it: TTyImageItem;
begin
  if (AName = '') or (ABmp = nil) then Exit;
  if ABmp.Width >= ABmp.Height then edge := ABmp.Width else edge := ABmp.Height;
  BeginUpdate;
  try
    at := FirstMasterOf(FImages, AName);
    // A same-size master would be unreachable — the pick compares sizes — so replace
    // it rather than leaving a second copy nothing can ever choose.
    for i := FImages.Count - 1 downto 0 do
      if (FImages[i].ImageName = AName) and (FImages[i].MasterSize = edge) then
        FImages.Delete(i);
    { The name keeps its place (see NewMasterAt): a master of another size still standing holds
      it, and the new one goes at the end as before; when the replaced one was its only master,
      the new one takes that master's place. A NEW name goes at the end. }
    if FirstMasterOf(FImages, AName) >= 0 then at := -1;
    it := NewMasterAt(FImages, at);
    it.ImageName := AName;
    it.SetBitmap(ABmp);
  finally
    EndUpdate;
  end;
end;

function TTyCustomImageCollection.MasterCount(const AName: string): Integer;
var
  i: Integer;
begin
  Result := 0;
  if AName = '' then Exit;
  for i := 0 to FImages.Count - 1 do
    if FImages[i].ImageName = AName then
      Inc(Result);
end;

function TTyCustomImageCollection.PickMaster(const AName: string; ASizePx: Integer): TBGRABitmap;
var
  i, edge, bestFitEdge, largestEdge: Integer;
  m, bestFit, largest: TBGRABitmap;
begin
  bestFit := nil; bestFitEdge := 0;
  largest := nil; largestEdge := 0;
  for i := 0 to FImages.Count - 1 do
  begin
    if FImages[i].ImageName <> AName then Continue;
    m := FImages[i].Master;          // decodes on demand; nil when empty / corrupt
    if m = nil then Continue;
    edge := FImages[i].MasterSize;
    if edge <= 0 then Continue;
    // The smallest master that still covers the request: downscaling keeps detail,
    // upscaling invents it. Ties keep the first, which is authoring order.
    if (edge >= ASizePx) and ((bestFit = nil) or (edge < bestFitEdge)) then
    begin
      bestFit := m; bestFitEdge := edge;
    end;
    if edge > largestEdge then
    begin
      largest := m; largestEdge := edge;
    end;
  end;
  // Nothing big enough -> the largest there is, which is the least bad upscale.
  if bestFit <> nil then Result := bestFit else Result := largest;
end;

function TTyCustomImageCollection.PickedMasterSize(const AName: string; ASizePx: Integer): Integer;
var
  m: TBGRABitmap;
begin
  if ASizePx < 1 then ASizePx := 1;
  m := PickMaster(AName, ASizePx);
  if m = nil then Exit(0);
  if m.Width >= m.Height then Result := m.Width else Result := m.Height;
end;

procedure TTyCustomImageCollection.AddPicture(const AName: string; APicture: TPicture);
var
  master: TBGRABitmap;
  tmp: TBitmap;
begin
  if (AName = '') or (APicture = nil) or (APicture.Graphic = nil)
    or APicture.Graphic.Empty then Exit;
  // Rasterize the picture's graphic (any LCL graphic — PNG/BMP/JPG, alpha kept
  // for 32-bit sources) onto an owned TBitmap, then build the master from it via
  // the TBitmap constructor overload — no dependency on a TGraphic-typed Create.
  tmp := TBitmap.Create;
  try
    tmp.Assign(APicture.Graphic);   // convert/copy the graphic into a bitmap
    if (tmp.Width <= 0) or (tmp.Height <= 0) then Exit;
    master := TBGRABitmap.Create(tmp);
  finally
    tmp.Free;
  end;
  try
    AddBitmap(AName, master);   // encodes the PNG payload; keeps its own copy
  finally
    master.Free;                // ...so this intermediate is ours to release
  end;
end;

procedure TTyCustomImageCollection.Clear;
begin
  BeginUpdate;
  try
    FImages.Clear;  // frees every item -> every decoded master; Notify -> Changed
    // Unconditionally, NOT just via the per-item Notify: clearing an already-empty
    // collection notifies nothing, and a consumer that keyed anything off ChangeStamp
    // would keep serving what it had. (ChangeStampBumpsOnClear pins exactly this.)
    Changed;
    FlushCache;     // "drop everything" should release the render memory now, not lazily
  finally
    EndUpdate;
  end;
end;

function TTyCustomImageCollection.Count: Integer;
begin
  SyncNames;
  Result := FNames.Count;
end;

function TTyCustomImageCollection.NameOf(AIndex: Integer): string;
begin
  SyncNames;
  if (AIndex >= 0) and (AIndex < FNames.Count) then
    Result := FNames[AIndex]
  else
    Result := '';
end;

function TTyCustomImageCollection.IndexOf(const AName: string): Integer;
begin
  SyncNames;
  Result := FNames.IndexOf(AName);
end;

function TTyCustomImageCollection.Contains(const AName: string): Boolean;
begin
  Result := IndexOf(AName) >= 0;
end;

function TTyCustomImageCollection.RenderMaster(const AName: string; ASizePx: Integer): TBGRABitmap;
var
  dw, dh, ox, oy: Integer;
  master, scaled: TBGRABitmap;
  sc: Double;
begin
  // Always a non-nil transparent square of the requested size; we paint the scaled
  // master (if any) centered onto it, so consumers can blit unconditionally.
  Result := TBGRABitmap.Create(ASizePx, ASizePx, BGRAPixelTransparent);
  // Borrowed from the item that owns it — never freed here.
  master := PickMaster(AName, ASizePx);
  if (master = nil) or (master.Width <= 0) or (master.Height <= 0) then Exit;

  // Fit the master into the square, preserving aspect (contain).
  sc := ASizePx / master.Width;
  if (ASizePx / master.Height) < sc then
    sc := ASizePx / master.Height;
  dw := Round(master.Width * sc);
  dh := Round(master.Height * sc);
  if dw < 1 then dw := 1;
  if dh < 1 then dh := 1;

  // Guard the always-created Result across the scale/composite so it is freed (not
  // leaked) if Resample or PutImage raises (e.g. under allocation failure).
  try
    scaled := master.Resample(dw, dh, rmFineResample) as TBGRABitmap;
    try
      ox := (ASizePx - dw) div 2;
      oy := (ASizePx - dh) div 2;
      Result.PutImage(ox, oy, scaled, dmDrawWithTransparency);
    finally
      scaled.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TTyCustomImageCollection.GetCachedBitmap(const AName: string; ASizePx: Integer): TBGRABitmap;
var
  key: string;
  idx: Integer;
  entry: TTyImageCacheEntry;
  rendered: TBGRABitmap;
begin
  Result := nil;
  if ASizePx < 1 then ASizePx := 1;
  SyncCache;                                // drop renders staled by a mutation
  if IndexOf(AName) < 0 then Exit;          // unknown name -> nothing to draw

  key := CacheKey(AName, ASizePx);
  idx := FCache.IndexOf(key);
  if idx >= 0 then
  begin
    entry := TTyImageCacheEntry(FCache.Objects[idx]);
    Inc(FTick);
    entry.FTick := FTick;   // touch: this is now the most recently used
    Exit(entry.FBmp);
  end;

  // Miss. Make room BEFORE inserting, so we can never evict the entry we are about
  // to hand back (capacity is clamped to >= 1, so this leaves at least one slot).
  TrimCacheTo(FCacheCapacity - 1);
  rendered := RenderMaster(AName, ASizePx);
  Inc(FTick);
  entry := TTyImageCacheEntry.Create(rendered, FTick);   // takes ownership
  try
    FCache.AddObject(key, entry);
  except
    entry.Free;   // frees the render too
    raise;
  end;
  Result := entry.FBmp;
end;

function TTyCustomImageCollection.GetBitmap(const AName: string; ASizePx: Integer): TBGRABitmap;
var
  cached: TBGRABitmap;
begin
  if ASizePx < 1 then ASizePx := 1;
  cached := GetCachedBitmap(AName, ASizePx);
  if cached <> nil then
    // Copy, never the cache entry itself: callers tint the result in place.
    Result := cached.Duplicate as TBGRABitmap
  else
    Result := TBGRABitmap.Create(ASizePx, ASizePx, BGRAPixelTransparent);
end;

{ ---- TTyCustomVirtualImageList ---- }

procedure TTyCustomVirtualImageList.AddHandlerOnChange(const AHandler: TNotifyEvent;
  AsFirst: Boolean);
begin
  if FChangeHandlers = nil then FChangeHandlers := TMethodList.Create;
  FChangeHandlers.Add(TMethod(AHandler), not AsFirst);
end;

procedure TTyCustomVirtualImageList.RemoveHandlerOnChange(const AHandler: TNotifyEvent);
begin
  if FChangeHandlers <> nil then FChangeHandlers.Remove(TMethod(AHandler));
end;

procedure TTyCustomVirtualImageList.RemoveAllHandlersOfObject(AnObject: TObject);
begin
  if FChangeHandlers <> nil then FChangeHandlers.RemoveAllMethodsOfObject(AnObject);
end;

procedure TTyCustomVirtualImageList.Changed;
begin
  if FChangeHandlers <> nil then FChangeHandlers.CallNotifyEvents(Self);
end;

procedure TTyCustomVirtualImageList.NamesChanged(Sender: TObject);
begin
  { FNames was a bare TStringList with no OnChange, so `List.Names.Add('x')` -- the ordinary
    way to use this component -- changed what it exposes and told nobody. }
  DropGlyphCache;
  { The caller rebuilds everything itself right after. }
  if FQuietNames then Exit;
  { AutoFill owns Names: a caller's write is put back to what the collection holds (the write
    was not ours, and the names differ). A write that changed nothing goes on as any change. }
  if FAutoFill and not FSyncingNames and not (csLoading in ComponentState)
     and SyncAutoFill then
    Exit;   // the nested NamesChanged of that sync has baked and announced
  { Not during a load: Loaded rebuilds from everything the reader delivered, so whatever is baked
    now would be thrown away. }
  if (csLoading in ComponentState) or not BakedSlotsStillStand then
    Refill
  else if FNames.Count > Length(FBakedNames) then
  begin
    BakeSlots(Length(FBakedNames));
    NoteBaked(Length(FBakedNames));
    { AddSlice tells nobody, and a rebuild only tells consumers from inside its Clear. }
    MarkAsChanged;
    Change;
  end;
  Changed;
end;

function TTyCustomVirtualImageList.BakedSlotsStillStand: Boolean;
var
  i: Integer;
begin
  Result := False;
  if not FBakeValid then Exit;
  if FNames.Count < Length(FBakedNames) then Exit;
  { Width and Height are public, and writing either empties the list. Width first: Count routes
    through it, and asking at a width that is not registered creates one (see the class comment). }
  if (Width <> FBaseSize) or (Height <> FBaseSize) then Exit;
  if Count <> Length(FBakedNames) then Exit;
  if (FIconFont <> nil) and (FIconFont.ChangeStamp <> FBakedFontVersion) then Exit;
  for i := 0 to High(FBakedNames) do
    if FNames[i] <> FBakedNames[i] then Exit;
  { Per name, not "the collection changed": see FNameStamps. }
  if (FCollection <> nil) and (FCollection.ChangeStamp <> FBakedStamp) then
    for i := 0 to High(FBakedNames) do
      if FCollection.NameChangedSince(FBakedNames[i], FBakedStamp) then Exit;
  Result := True;
end;

procedure TTyCustomVirtualImageList.NoteBaked(AFrom: Integer);
var
  i: Integer;
begin
  SetLength(FBakedNames, FNames.Count);
  for i := AFrom to FNames.Count - 1 do
    FBakedNames[i] := FNames[i];
  if FCollection <> nil then FBakedStamp := FCollection.ChangeStamp;
  if FIconFont <> nil then FBakedFontVersion := FIconFont.ChangeStamp;
  FBakeValid := True;
end;

constructor TTyCustomVirtualImageList.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FNames := TStringList.Create;
  TStringList(FNames).OnChange := @NamesChanged;
  FBaseSize := 16;
  FMultiResolution := True;
  { Lets LCL pick a registered resolution per monitor instead of stretching the base one. }
  Scaled := True;
  FGlyphColor := TyGlyphColorDefault;   { the ink of whoever draws -- see the property's note }
  FGlyphCacheVersion := -1;
  FDisabledGrayscale := False;               { #421 }
  FDisabledOpacity := TyGhostedAlpha;
  FDisabledSuffix := '';
end;

destructor TTyCustomVirtualImageList.Destroy;
begin
  { Off the sources' change lists. The free notification would take us off too, but a source
    can outlive every form -- the bundled Lucide font is a process-wide singleton. }
  if FCollection <> nil then FCollection.RemoveHandlerOnChange(@SourceChanged);
  if FIconFont <> nil then FIconFont.RemoveHandlerOnChange(@SourceChanged);
  DropGlyphCache;
  TStringList(FNames).OnChange := nil;   { must not fire into a half-freed component }
  FNames.Free;
  { Nil, not just freed: the owner's broadcast reaches this list's own Notification during the
    inherited destructor, and that takes a dying watcher's methods off FChangeHandlers. }
  FreeAndNil(FChangeHandlers);
  inherited Destroy;
end;

procedure TTyCustomVirtualImageList.DropGlyphCache;
var
  i: Integer;
begin
  for i := 0 to FGlyphCacheCount - 1 do
    FreeAndNil(FGlyphCache[i].Bmp);
  FGlyphCacheCount := 0;
end;

const
  { What a glyph left at TyGlyphColorDefault is drawn in when no host supplies an ink: the
    baked rasters an LCL control draws, a caller that passes none. Opaque, so it is never
    invisible. }
  GlyphInkWithoutHost = TTyColor($FF000000);

function TTyCustomVirtualImageList.GlyphInk(AInk: TTyColor): TTyColor;
begin
  if FGlyphColor <> TyGlyphColorDefault then
    Result := FGlyphColor
  else if AInk <> TyGlyphColorDefault then
    Result := AInk
  else
    Result := GlyphInkWithoutHost;
end;

{ An image from the collection as a mask in AInk: its alpha kept, its colour replaced, and an
  ink that is itself translucent (a ghosted row's) fading it as much as it fades a font glyph. }
procedure TintAsMask(ABmp: TBGRABitmap; AInk: TTyColor);
begin
  TyTintBitmapAlpha(ABmp, AInk);
  if TyAlphaOf(AInk) < 255 then TyFadeBitmapAlpha(ABmp, TyAlphaOf(AInk));
end;

function TTyCustomVirtualImageList.CachedGlyph(ASource: Integer; const AName: string;
  ASizePx: Integer; AColor: TTyColor): TBGRABitmap;
var
  i, slot: Integer;
  src: TBGRABitmap;
begin
  { The sources' ChangeStamps are part of the key: editing the font's Glyphs or swapping its
    file, or new pixels for a tinted image, changes what a name draws, and a cache that ignored
    that would keep serving the old picture. }
  if (FIconFont <> nil) and (FGlyphCacheVersion <> FIconFont.ChangeStamp) then
  begin
    DropGlyphCache;
    FGlyphCacheVersion := FIconFont.ChangeStamp;
  end;
  if (FCollection <> nil) and (FTintCacheStamp <> FCollection.ChangeStamp) then
  begin
    DropGlyphCache;
    FTintCacheStamp := FCollection.ChangeStamp;
  end;
  Inc(FGlyphCacheTick);
  for i := 0 to FGlyphCacheCount - 1 do
    if (FGlyphCache[i].Size = ASizePx) and (FGlyphCache[i].Color = AColor)
       and (FGlyphCache[i].Source = ASource) and (FGlyphCache[i].Name = AName) then
    begin
      FGlyphCache[i].Tick := FGlyphCacheTick;
      Exit(FGlyphCache[i].Bmp);
    end;
  { Rendered before a slot is touched, so a render that raises leaves the cache as it was. }
  if ASource = 1 then
  begin
    src := FCollection.GetCachedBitmap(AName, ASizePx);   // borrowed
    if src = nil then Exit(nil);
    Result := src.Duplicate as TBGRABitmap;
    TintAsMask(Result, AColor);
  end
  else
    Result := FIconFont.RenderGlyph(AName, ASizePx, AColor);
  if FGlyphCacheCount < TyGlyphCacheCapacity then
  begin
    if FGlyphCacheCount = Length(FGlyphCache) then
      SetLength(FGlyphCache, FGlyphCacheCount + 8);
    slot := FGlyphCacheCount;
    Inc(FGlyphCacheCount);
  end
  else
  begin
    slot := 0;
    for i := 1 to FGlyphCacheCount - 1 do
      if FGlyphCache[i].Tick < FGlyphCache[slot].Tick then slot := i;
    FGlyphCache[slot].Bmp.Free;
  end;
  FGlyphCache[slot].Bmp := Result;
  FGlyphCache[slot].Name := AName;
  FGlyphCache[slot].Size := ASizePx;
  FGlyphCache[slot].Color := AColor;
  FGlyphCache[slot].Source := ASource;
  FGlyphCache[slot].Tick := FGlyphCacheTick;
end;

procedure TTyCustomVirtualImageList.SetCollection(AValue: TTyCustomImageCollection);
begin
  if FCollection = AValue then Exit;
  if FCollection <> nil then
  begin
    FCollection.RemoveHandlerOnChange(@SourceChanged);
    FCollection.RemoveFreeNotification(Self);
  end;
  FCollection := AValue;
  if FCollection <> nil then
  begin
    FCollection.FreeNotification(Self);
    FCollection.AddHandlerOnChange(@SourceChanged);
  end;
  { Tinted images of the old collection; two collections' stamps can coincide. }
  DropGlyphCache;
  if not (csLoading in ComponentState) then
  begin
    { Quiet: the Refill below rebuilds everything once. }
    FQuietNames := True;
    try
      SyncAutoFill;
    finally
      FQuietNames := False;
    end;
  end;
  Refill;
  Changed;
end;

procedure TTyCustomVirtualImageList.SetIconFont(AValue: TTyCustomIconFont);
begin
  if FIconFont = AValue then Exit;
  if FIconFont <> nil then
  begin
    FIconFont.RemoveHandlerOnChange(@SourceChanged);
    FIconFont.RemoveFreeNotification(Self);
  end;
  FIconFont := AValue;
  if FIconFont <> nil then
  begin
    FIconFont.FreeNotification(Self);
    FIconFont.AddHandlerOnChange(@SourceChanged);
  end;
  DropGlyphCache;
  Refill;
  Changed;
end;

procedure TTyCustomVirtualImageList.SourceChanged(Sender: TObject);
begin
  { A load ends in Loaded, which rebuilds from everything; a list being freed has nobody to
    show anything to. }
  if ([csLoading, csDestroying] * ComponentState) <> [] then Exit;
  { AutoFill: the collection's names first. A change there goes through NamesChanged, which
    bakes only what moved and tells the consumers. }
  if (Sender = FCollection) and SyncAutoFill then Exit;
  { An image re-drawn, renamed or removed under a name this list shows, or the font edited:
    the slots that show it are stale. A change that reaches no baked slot (an image added
    under a name this list does not show) costs nothing. }
  if BakedSlotsStillStand then Exit;
  Refill;   // its Clear tells every TChangeLink
  Changed;
end;

function TTyCustomVirtualImageList.SyncAutoFill: Boolean;
var
  fresh: TStringList;
  i, n: Integer;
begin
  Result := False;
  if not FAutoFill then Exit;
  fresh := TStringList.Create;
  try
    if FCollection <> nil then
    begin
      n := FCollection.Count;
      for i := 0 to n - 1 do
        fresh.Add(FCollection.NameOf(i));
    end;
    { Compared first, so a change that leaves the names as they were (new pixels under an old
      name) is not also a change of Names. }
    if fresh.Count = FNames.Count then
    begin
      i := 0;
      while (i < fresh.Count) and (fresh[i] = FNames[i]) do Inc(i);
      if i = fresh.Count then Exit;
    end;
    FSyncingNames := True;
    try
      FNames.Assign(fresh);
    finally
      FSyncingNames := False;
    end;
    Result := True;
  finally
    fresh.Free;
  end;
end;

procedure TTyCustomVirtualImageList.SetAutoFill(AValue: Boolean);
begin
  if FAutoFill = AValue then Exit;
  FAutoFill := AValue;
  { On: the names become the collection's (NamesChanged bakes what moved). Off: the names it
    filled in stay, and from now on they are this list's own. During a load Loaded does it. }
  if FAutoFill and not (csLoading in ComponentState) then SyncAutoFill;
end;

function TTyCustomVirtualImageList.NamesIsStored: Boolean;
begin
  { The collection is the record of an AutoFill list's names; writing them as well would put a
    second copy in the .lfm that goes stale the moment the collection is edited. }
  Result := not FAutoFill;
end;

procedure TTyCustomVirtualImageList.SetTintImages(AValue: Boolean);
begin
  if FTintImages = AValue then Exit;
  FTintImages := AValue;
  DropGlyphCache;
  Refill;   // the baked side draws the images as masks now, or no longer does
  Changed;
end;

procedure TTyCustomVirtualImageList.DisabledLookChanged;
begin
  { The baked rasters are the ENABLED pictures (an LCL control fades them itself), so there is
    nothing to re-bake: the hosts that draw a disabled image are told to repaint. }
  if ([csLoading, csDestroying] * ComponentState) <> [] then Exit;
  MarkAsChanged;   // Change tells the links only once something is marked
  Change;          // every TChangeLink -- the controls showing this list
  Changed;
end;

procedure TTyCustomVirtualImageList.SetDisabledGrayscale(AValue: Boolean);
begin
  if FDisabledGrayscale = AValue then Exit;
  FDisabledGrayscale := AValue;
  DisabledLookChanged;
end;

procedure TTyCustomVirtualImageList.SetDisabledOpacity(AValue: Byte);
begin
  if FDisabledOpacity = AValue then Exit;
  FDisabledOpacity := AValue;
  DisabledLookChanged;
end;

procedure TTyCustomVirtualImageList.SetDisabledSuffix(const AValue: string);
begin
  if FDisabledSuffix = AValue then Exit;
  FDisabledSuffix := AValue;
  DisabledLookChanged;
end;

procedure TTyCustomVirtualImageList.SetGlyphColor(AValue: TTyColor);
begin
  if FGlyphColor = AValue then Exit;
  FGlyphColor := AValue;
  DropGlyphCache;
  Refill;
  Changed;
end;

procedure TTyCustomVirtualImageList.SetNames(AValue: TStrings);
var
  i: Integer;
  same: Boolean;
begin
  if FAutoFill then
  begin
    { The Object Inspector's Names editor lands here -- on OK even when nothing was edited, and
      that is no attempt to change anything. Only a real change is refused out loud, which beats
      an OK that silently snaps back; in code the write is just ignored (see AutoFill). }
    if AValue = nil then
      same := FNames.Count = 0
    else
      same := AValue.Count = FNames.Count;
    if same and (AValue <> nil) then
      for i := 0 to FNames.Count - 1 do
        if AValue[i] <> FNames[i] then
        begin
          same := False;
          Break;
        end;
    if not same and (csDesigning in ComponentState) and not (csLoading in ComponentState) then
      raise EInvalidOperation.Create(rsTyVirtualImageListAutoFillNames);
    Exit;
  end;
  FNames.Assign(AValue);   { fires NamesChanged, which drops the cache and announces }
end;

procedure TTyCustomVirtualImageList.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  { A watcher on the change list that is freed leaves it, the rule TTyIconFont follows. }
  if Operation = opRemove then RemoveAllHandlersOfObject(AComponent);
  if (Operation = opRemove) and (AComponent = FCollection) then
  begin
    { Off its change list before the field goes: opRemove also comes from RemoveComponent, the
      collection then lives on and would keep calling SourceChanged -- into this list after it is
      freed, since the destructor, finding nil, takes nothing off. (A collection being destroyed
      has already dropped its change list; RemoveHandlerOnChange is a no-op then.) }
    FCollection.RemoveHandlerOnChange(@SourceChanged);
    FCollection := nil;
    FBakeValid := False;   // the slots show a source that no longer exists
    DropGlyphCache;        // tinted images of it
    { An AutoFill list follows its collection into having no names, and its slots go with them,
      so Count and Names.Count agree and a consumer is told once. Not while this list or its
      owner is being taken apart: nobody is left to show anything to, and a rebuild then would
      only be thrown away. }
    if FAutoFill and not (csDestroying in ComponentState)
       and not ((Owner <> nil) and (csDestroying in Owner.ComponentState)) then
    begin
      FQuietNames := True;   // the Refill below rebuilds once
      try
        FNames.Clear;
      finally
        FQuietNames := False;
      end;
      Refill;    // its EndUpdate tells every TChangeLink
      Changed;
    end;
  end;
  if (Operation = opRemove) and (AComponent = FIconFont) then
  begin
    FIconFont.RemoveHandlerOnChange(@SourceChanged);   // as for the collection above
    FIconFont := nil;
    FBakeValid := False;
    { The cached glyph belongs to a font that is going away. }
    DropGlyphCache;
  end;
end;

{ 0 = nothing, 1 = the collection, 2 = the icon font. }
function TTyCustomVirtualImageList.ResolveSource(AIndex: Integer; out AName: string): Integer;
begin
  AName := NameOf(AIndex);
  Result := SourceOfName(AName);
end;

function TTyCustomVirtualImageList.SourceOfName(const AName: string): Integer;
begin
  Result := 0;
  if AName = '' then Exit;
  if (FCollection <> nil) and (FCollection.IndexOf(AName) >= 0) then Exit(1);
  if (FIconFont <> nil) and FIconFont.HasGlyph(AName) then Exit(2);
end;

function TTyCustomVirtualImageList.CachedByName(ASource: Integer; const AName: string;
  ASizePx: Integer; AInk: TTyColor): TBGRABitmap;
begin
  Result := nil;
  if ASizePx < 1 then ASizePx := 1;
  case ASource of
    1:
      if FTintImages then
        // Borrowed: the tinted copy lives in this list's cache, keyed by the ink.
        Result := CachedGlyph(1, AName, ASizePx, GlyphInk(AInk))
      else
        // Borrowed: owned by the collection's render cache (nil when the name is missing).
        Result := FCollection.GetCachedBitmap(AName, ASizePx);
    2:
      // Borrowed: the font has no cache of its own, so the list keeps the glyphs it rendered.
      Result := CachedGlyph(2, AName, ASizePx, GlyphInk(AInk));
  end;
end;

function TTyCustomVirtualImageList.SourceTakesInk(ASource: Integer; AInk: TTyColor): Boolean;
begin
  if (AInk = TyGlyphColorDefault) or (FGlyphColor <> TyGlyphColorDefault) then Exit(False);
  case ASource of
    1: Result := FTintImages;
    2: Result := True;
  else
    Result := False;
  end;
end;

function TTyCustomVirtualImageList.DisabledNameOf(AIndex: Integer): string;
begin
  Result := '';
  if FDisabledSuffix = '' then Exit;
  Result := NameOf(AIndex);
  if Result = '' then Exit;
  Result := Result + FDisabledSuffix;
  if SourceOfName(Result) = 0 then Result := '';
end;

function TTyCustomVirtualImageList.RenderDisabledIndex(AIndex, ASizePx: Integer;
  AInk: TTyColor): TBGRABitmap;
var
  nm: string;
  src: Integer;
  bmp: TBGRABitmap;
begin
  Result := nil;
  if ASizePx < 1 then ASizePx := 1;
  { The pair first: authored disabled art, drawn as it is. }
  nm := DisabledNameOf(AIndex);
  if nm <> '' then
  begin
    bmp := CachedByName(SourceOfName(nm), nm, ASizePx, AInk);   // borrowed
    if bmp <> nil then Exit(bmp.Duplicate as TBGRABitmap);
  end;
  src := ResolveSource(AIndex, nm);
  if src = 0 then Exit;
  bmp := CachedByName(src, nm, ASizePx, AInk);   // borrowed: the copy below is ours to change
  if bmp = nil then Exit;
  Result := bmp.Duplicate as TBGRABitmap;
  { Drawn in the host's ink: that is a disabled row's ink already, faded or greyed by the
    theme as the text beside it is. }
  if SourceTakesInk(src, AInk) then Exit;
  TyDisableBitmap(Result, FDisabledOpacity, FDisabledGrayscale);
end;

function TTyCustomVirtualImageList.GetDefaultSize: Integer;
begin
  { FBaseSize, not Width: they are the same after every Refill, but Width is public and
    writable and writing it CLEARS the list (SetWidth -> SetWidthHeight -> Clear). Reporting
    the size this list will actually rebuild at is the honest answer; the next Refill restores
    Width to match. }
  Result := FBaseSize;
end;

procedure TTyCustomVirtualImageList.SetDefaultSize(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if FBaseSize = AValue then Exit;
  FBaseSize := AValue;
  { One path: Refill -> ApplySize -> SetWidthHeight, so Width can never disagree with the size
    this property reports. }
  Refill;
end;

procedure TTyCustomVirtualImageList.SetMultiResolution(AValue: Boolean);
begin
  if FMultiResolution = AValue then Exit;
  FMultiResolution := AValue;
  Refill;
end;

function TTyCustomVirtualImageList.GetTyVersion: string;
begin
  Result := TyVersion;
end;

procedure TTyCustomVirtualImageList.ApplySize;
var
  w: Integer;
begin
  w := FBaseSize;
  if w < 1 then w := 1;
  { SetWidthHeight CLEARS the list. Harmless here and only here, because Refill calls this
    before it adds anything. }
  SetWidthHeight(w, w);
  { The BASE WIDTH FIRST -- see the class comment. Count routes through GetResolution(FWidth)
    and GetResolution creates a resolution for a width that is not registered, so a plain
    bounds check would rescale every image in the list. }
  if FMultiResolution then
    RegisterResolutions([w, MulDiv(w, 3, 2), w * 2, w * 3])
  else
    RegisterResolutions([w]);
end;

procedure TTyCustomVirtualImageList.Loaded;
begin
  inherited Loaded;
  { AutoFill: the names come from the collection, which the reader has delivered by now (a
    collection on a form read later announces itself from its own Loaded). Quiet: the Refill
    below bakes them once. }
  FQuietNames := True;
  try
    SyncAutoFill;
  finally
    FQuietNames := False;
  end;
  { Not the constructor: the .lfm has not delivered Names/Collection/IconFont yet there. }
  Refill;
end;

procedure TTyCustomVirtualImageList.DefineProperties(Filer: TFiler);
var
  di, ancDi: LongInt;
begin
  { `inherited` is deliberately NOT called, and the whole chain is accounted for:
      TPersistent.DefineProperties        - empty
      TLCLComponent                       - does not override
      TComponent.DefineProperties         - defines only Left/Top from DesignInfo, re-done below
      TCustomImageList.DefineProperties   - defines only Bitmap/BitmapAdv, dropped on purpose
    Dropping the blob outright rather than emptying it through WriteData is what keeps an
    EXISTING .lfm byte-identical: empty overrides still leave `Bitmap = { }` and
    `BitmapAdv = { }` behind, which rewrites every form holding one of these the first time the
    IDE saves it. The blob is stale by construction anyway -- rasters baked on whatever machine
    last saved the form, at that machine's DPI, discarded and rebuilt by Loaded. }
  di := DesignInfo;
  ancDi := 0;
  if Filer.Ancestor is TComponent then ancDi := TComponent(Filer.Ancestor).DesignInfo;
  Filer.DefineProperty('Left', @ReadDesignLeft, @WriteDesignLeft,
    LongRec(di).Lo <> LongRec(ancDi).Lo);
  Filer.DefineProperty('Top', @ReadDesignTop, @WriteDesignTop,
    LongRec(di).Hi <> LongRec(ancDi).Hi);
  { Read-only tolerance for an .lfm written by a build that DID emit the blob: the reader
    ignores HasData and fires on a name match, so these consume and discard rather than
    failing to load the form. }
  Filer.DefineBinaryProperty('Bitmap', @SwallowLegacyBlob, nil, False);
  Filer.DefineBinaryProperty('BitmapAdv', @SwallowLegacyBlob, nil, False);
end;

procedure TTyCustomVirtualImageList.ReadDesignLeft(Reader: TReader);
var di: LongInt;
begin
  di := DesignInfo;
  LongRec(di).Lo := Reader.ReadInteger;
  DesignInfo := di;
end;

procedure TTyCustomVirtualImageList.WriteDesignLeft(Writer: TWriter);
var di: LongInt;
begin
  di := DesignInfo;
  Writer.WriteInteger(LongRec(di).Lo);
end;

procedure TTyCustomVirtualImageList.ReadDesignTop(Reader: TReader);
var di: LongInt;
begin
  di := DesignInfo;
  LongRec(di).Hi := Reader.ReadInteger;
  DesignInfo := di;
end;

procedure TTyCustomVirtualImageList.WriteDesignTop(Writer: TWriter);
var di: LongInt;
begin
  di := DesignInfo;
  Writer.WriteInteger(LongRec(di).Hi);
end;

procedure TTyCustomVirtualImageList.SwallowLegacyBlob(AStream: TStream);
begin
  if AStream <> nil then AStream.Seek(0, soEnd);
end;

procedure TTyCustomVirtualImageList.Refill;
begin
  if csLoading in ComponentState then Exit;
  { Asked again while a fill runs -- a consumer's change handler, called from the EndUpdate
    below. A second fill from there would end in its own EndUpdate, tell the same handler again,
    and so on without end. So it is not run there: when the slots still stand (the handler only
    asked, nothing changed since they were baked) it is dropped; when the handler changed Names
    in a way that needs a rebuild, the fill runs once more after this one. }
  if FFilling then
  begin
    if not BakedSlotsStillStand then FRefillAgain := True;
    Exit;
  end;
  repeat
    FRefillAgain := False;
    FFilling := True;
    try
      FBakeValid := False;
      { Bracketed, so the consumers' TChangeLinks fire once, at the end, with every slot in
        place. Unbracketed they heard it from inside Clear, with the list empty: harmless for a
        control that only invalidates, wrong for one that measures in its handler -- and since
        #309 a collection edit rebuilds the list while the controls showing it are live. }
      BeginUpdate;
      try
        Clear;
        ApplySize;
        if FNames.Count > 0 then
        begin
          BakeSlots(0);
          Inc(FFillCount);
        end;
        NoteBaked(0);
      finally
        EndUpdate;
      end;
    finally
      FFilling := False;
    end;
  until not FRefillAgain;
end;

procedure TTyCustomVirtualImageList.BakeSlots(AFrom: Integer);
var
  widths: array of Integer;
  i, k, w: Integer;
  src: TBGRABitmap;
  bmp: TBitmap;
begin
  w := FBaseSize;
  if w < 1 then w := 1;
  if FMultiResolution then
  begin
    SetLength(widths, 4);
    widths[0] := w; widths[1] := MulDiv(w, 3, 2); widths[2] := w * 2; widths[3] := w * 3;
  end
  else
  begin
    SetLength(widths, 1);
    widths[0] := w;
  end;
  for i := AFrom to FNames.Count - 1 do
    for k := 0 to High(widths) do
    begin
      { RenderIndex never returns nil and always returns the requested square, so a name that
        resolves to nothing lands as a blank slot and index i stays index i. Several controls
        here carry hand-written index constants; a fill that skipped a bad name would
        renumber everything after it. }
      src := RenderIndex(i, widths[k]);
      try
        bmp := src.Bitmap;    { owned by src -- not freed separately }
        if k = 0 then
          AddSlice(bmp, Rect(0, 0, bmp.Width, bmp.Height))
        else
          ReplaceSliceCentered(i, widths[k], bmp, False);
      finally
        src.Free;
      end;
    end;
end;

function TTyCustomVirtualImageList.NameOf(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FNames.Count) then
    Result := FNames[AIndex]
  else
    Result := '';
end;

function TTyCustomVirtualImageList.IndexOf(const AName: string): Integer;
begin
  Result := FNames.IndexOf(AName);
end;

function TTyCustomVirtualImageList.RenderIndex(AIndex, ASizePx: Integer;
  AInk: TTyColor): TBGRABitmap;
var
  nm: string;
begin
  if ASizePx < 1 then ASizePx := 1;
  // Neither source has it (no source at all, index out of range, unknown name) -> an empty
  // transparent square of the requested size. Never nil, as before.
  case ResolveSource(AIndex, nm) of
    1:
      begin
        Result := FCollection.GetBitmap(nm, ASizePx);   // a copy: ours to tint
        if FTintImages then TintAsMask(Result, GlyphInk(AInk));
      end;
    2: Result := FIconFont.RenderGlyph(nm, ASizePx, GlyphInk(AInk));
  else
    Result := TBGRABitmap.Create(ASizePx, ASizePx, BGRAPixelTransparent);
  end;
end;

function TTyCustomVirtualImageList.CachedIndex(AIndex, ASizePx: Integer;
  AInk: TTyColor): TBGRABitmap;
var
  nm: string;
  src: Integer;
begin
  src := ResolveSource(AIndex, nm);
  Result := CachedByName(src, nm, ASizePx, AInk);   // borrowed; nil for nothing
end;

function TTyCustomVirtualImageList.TakesHostInk(AIndex: Integer): Boolean;
var
  nm: string;
begin
  if FGlyphColor <> TyGlyphColorDefault then Exit(False);
  case ResolveSource(AIndex, nm) of
    1: Result := FTintImages;
    2: Result := True;
  else
    Result := False;
  end;
end;

procedure TTyCustomVirtualImageList.Draw(ACanvas: TCanvas; AX, AY, AIndex: Integer;
  AEnabled: Boolean);
begin
  // The one place the two polarities meet. Named here rather than at each call site so
  // there is exactly one `not` to get wrong, and it is under a test.
  DrawIndex(ACanvas, AIndex, AX, AY, FBaseSize, not AEnabled);
end;

procedure TTyCustomVirtualImageList.DrawIndex(ACanvas: TCanvas; AIndex, AX, AY, ASizePx: Integer;
  AGhosted: Boolean; AInk: TTyColor);
var
  bmp, dim: TBGRABitmap;
begin
  if ACanvas = nil then Exit;
  if ASizePx < 1 then ASizePx := 1;
  if not AGhosted then
  begin
    // Borrowed, so nothing to free. nil means "nothing to draw" (no Collection / bad
    // index / missing name) — where we previously blitted a fully transparent square,
    // which was a visual no-op anyway. The False keeps the icon's alpha.
    bmp := CachedIndex(AIndex, ASizePx, AInk);
    if bmp <> nil then bmp.Draw(ACanvas, AX, AY, False);
    Exit;
  end;
  { The disabled picture (#421): the pair, or a copy faded / greyed -- never the SHARED cached
    bitmap dimmed in place, which would ghost the icon everywhere it is drawn from then on. A
    glyph drawn in the host's ink is not dimmed as well: see the declaration. }
  dim := RenderDisabledIndex(AIndex, ASizePx, AInk);
  try
    if dim <> nil then dim.Draw(ACanvas, AX, AY, False);
  finally
    dim.Free;
  end;
end;

initialization
  { Required for the .lfm half of the streaming to work at RUN time: the reader
    instantiates a child component by looking its class name up in this registry,
    so without it a form carrying an image collection fails to load with "Class
    TTyImageCollection not found" — the design-time pixels would stream out and
    never come back. TTyTreeView registers itself the same way. }
  RegisterClass(TTyImageCollection);
  RegisterClass(TTyVirtualImageList);

end.
