unit tyControls.Image;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, ImgList, Types, Controls, Graphics, ExtCtrls, BGRABitmap, BGRABitmapTypes,
  BGRAAnimatedGif,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.ImageCollection, tyControls.ImageDraw;

type
  { #454. What becomes of a frame's area when the next frame is drawn: GIF's disposal method
    and APNG's dispose_op. tfdNone leaves it, tfdBackground clears the frame's rectangle,
    tfdPrevious puts back what was there before the frame was drawn. }
  TTyFrameDispose = (tfdNone, tfdBackground, tfdPrevious);

  { #454. One frame of an animation: its image (owned by the animation), where it goes on the
    picture, how long it shows, how its pixels go on (a GIF frame's transparent pixels leave
    what is under them, an APNG frame either blends or replaces) and what becomes of it. }
  TTyImageFrame = record
    Image: TBGRABitmap;
    X, Y: Integer;
    DelayMs: Integer;
    DrawMode: TDrawMode;
    Dispose: TTyFrameDispose;
  end;

  { #454. The frames of an animated GIF or PNG, and the picture they make at any frame. It keeps
    one picture and composes it forward frame by frame -- disposals included -- so stepping to
    the next frame draws one frame; seeking backwards composes again from the first. }
  TTyImageAnimation = class
  private
    FWidth, FHeight, FLoopCount: Integer;
    FFrames: array of TTyImageFrame;
    FPicture, FSaved: TBGRABitmap;
    FCurrent: Integer;
    function GetFrameCount: Integer;
    function GetFrameDelayMs(AIndex: Integer): Integer;
    procedure Compose(AIndex: Integer);
  public
    { ALoopCount: how many times the file says to play it, 0 = for ever. }
    constructor Create(AWidth, AHeight, ALoopCount: Integer);
    destructor Destroy; override;
    { Appends a frame; the animation owns AImage from here on. A delay of 10 ms or less is
      taken as 100 ms, as browsers take it (a GIF that says 0 means "as fast as you like"). }
    procedure AddFrame(AImage: TBGRABitmap; AX, AY, ADelayMs: Integer; ADrawMode: TDrawMode;
      ADispose: TTyFrameDispose);
    { Makes Picture the picture at frame AIndex (clamped to the frames). }
    procedure Seek(AIndex: Integer);
    property Width: Integer read FWidth;
    property Height: Integer read FHeight;
    property LoopCount: Integer read FLoopCount;
    property FrameCount: Integer read GetFrameCount;
    property FrameDelayMs[AIndex: Integer]: Integer read GetFrameDelayMs;
    { The frame Picture shows; -1 before the first Seek. }
    property Current: Integer read FCurrent;
    { The picture at Current, Width x Height; nil before the first Seek. Owned. }
    property Picture: TBGRABitmap read FPicture;
  end;

  { #454 (review). The class TPicture reads a .gif file into wherever TyControls is used -- and
    in a Lazarus IDE with TyControls installed, so a form file names it for a GIF put in at
    design time. It is BGRABitmap's TBGRAAnimatedGif, all frames kept (TTyImage plays them),
    with one thing changed: handed to a raster image -- TBitmap.Assign, TPortableNetworkGraphic.
    Assign, anything that is a TRasterImage -- it gives the FIRST frame with its own alpha, as
    LCL's TGIFImage did. BGRABitmap's own gave whatever frame its clock was at, with an alpha of
    0 on Windows (a picture made of it came out empty), and could not be assigned to a PNG at
    all. Drawn on a canvas (TGraphic.Draw, an LCL TImage) it plays as BGRABitmap's does. }
  TTyAnimatedGif = class(TBGRAAnimatedGif)
  protected
    procedure AssignTo(Dest: TPersistent); override;
  public
    { The first frame as it shows, Width x Height, transparent where the frame is; the caller
      frees it. Empty (0 x 0) for an empty picture. }
    function FirstFrame: TBGRABitmap;
  end;

  { The same for an .apng file (BGRABitmap's TBGRAAnimatedPng): it saves as a PNG. }
  TTyAnimatedPng = class(TTyAnimatedGif)
  public
    procedure SaveToStream(Stream: TStream); override; overload;
    class function GetFileExtensions: string; override;
  end;

{ #454. How many frames the GIF or PNG in AStream has, read from its blocks without decoding a
  pixel: a GIF's image descriptors, a PNG's acTL chunk (1 for a PNG without one). 0 for
  anything else or a stream it cannot read. The position is restored. }
function TyImageStreamFrameCount(AStream: TStream): Integer;

{ #454. The animation in AStream -- an animated GIF, or an animated PNG when the BGRABitmap in
  use reads them (11.5.7 and later) -- or nil: a still picture, another format, or a stream it
  cannot read. Never raises. }
function TyLoadImageAnimation(AStream: TStream): TTyImageAnimation;

{ #454. The animation AGraphic holds, or nil (a still picture, or a graphic that cannot hold
  one):
    - BGRABitmap's TBGRAAnimatedGif / TBGRAAnimatedPng (what TPicture loads a .gif or .apng file
      as, here and in a Lazarus IDE with BGRABitmap installed): its frames, copied;
    - LCL's TPortableNetworkGraphic: the APNG in the bytes it was loaded from;
    - LCL's TGIFImage keeps only its first frame's bytes, so it holds none.
  The caller frees the result. Never raises. }
function TyImageAnimationOf(AGraphic: TGraphic): TTyImageAnimation;

{ #454. How many frames AGraphic has, without decoding any: 0 for nil or an empty graphic, 1 for
  a still one. }
function TyGraphicFrameCount(AGraphic: TGraphic): Integer;

{ #454. Moves an animation on by AMs of playing time. ADelays are the frames' delays; AFrame is
  the frame showing and AElapsed how long it has shown; APlays counts the plays finished;
  ALoops is how many plays there are (0 = for ever). Steps over as many frames as AMs covers.
  At the end of the last play it stops on the last frame, with AElapsed 0, and returns True
  (once: called again after that it returns False and moves nothing). Pure, for the tests. }
function TyAnimationStep(const ADelays: array of Integer; var AFrame, AElapsed, APlays: Integer;
  AMs, ALoops: Integer): Boolean;

type
  { A themed raster image control. Shows a TPicture (any LCL graphic — PNG/BMP/JPG,
    with alpha), or one entry of a shared TTyVirtualImageList, drawn through TTyPainter
    so it composites cleanly into the themed UI. Leaf TTyGraphicControl. Three placement
    modes mirror LCL TImage:

      * Stretch=False, Proportional=False -> the image is drawn at its native size,
        top-left (Center=False, default) or centered (Center=True).
      * Stretch=True, Proportional=False  -> the image fills the client area exactly.
      * Proportional=True                 -> an OVERSIZED image is scaled down to fit
        inside the client area preserving its aspect ratio (letterboxed); a smaller one
        keeps its native size unless Stretch is also set.

    StretchInEnabled / StretchOutEnabled gate the two scaling directions independently
    (see TyImageFitRect), and KeepOriginXWhenClipped / KeepOriginYWhenClipped bias a
    centred oversized image back to the origin instead of cropping it symmetrically.

    typeKey is 'TyImage'. When Transparent NO background is drawn; when Transparent is
    False (the default, as on TImage) the TyPanel surface is painted first via
    DrawFrame, and the flag is also pushed into Picture.Graphic.Transparent so a
    masked/keyed bitmap behaves as it does under LCL. The style opacity (e.g.
    :disabled opacity 0.5) is honored in both modes so a disabled image dims. }
  TTyCustomImage = class(TTyGraphicControl)
  private
    FPicture: TPicture;
    FStretch: Boolean;
    FProportional: Boolean;
    FCenter: Boolean;
    FTransparent: Boolean;
    FStretchInEnabled: Boolean;
    FStretchOutEnabled: Boolean;
    FKeepOriginXWhenClipped: Boolean;
    FKeepOriginYWhenClipped: Boolean;
    FAntialiasingMode: TAntialiasingMode;
    FImages: TCustomImageList;
    FImageIndex: Integer;        // last written BY index; a fallback view (see ImageIndex)
    FImageName: string;          // the durable icon key: a name survives a list reorder
    FImageIndexPending: Boolean; // an ImageIndex write not yet turned into a name (list was nil)
    FImageWidth: Integer;
    FOnPictureChanged: TNotifyEvent;
    { #454: the animation -- decoded only while Animate is on and the picture animates. }
    FAnimate: Boolean;
    FAnimationLoopCount: Integer;
    FAnimationSpeed: Integer;
    FAnim: TTyImageAnimation;
    FAnimChecked: Boolean;       // FAnim is what this picture gives (nil: it does not animate)
    FAnimFrame, FAnimElapsed, FAnimPlays: Integer;
    FAnimEnded: Boolean;
    FAnimTimer: TTimer;
    FFrameCountKnown: Boolean;   // FFrameCount is this picture's
    FFrameCount: Integer;
    FOnAnimationEnd: TNotifyEvent;
    procedure SetAnimate(AValue: Boolean);
    procedure SetAnimationLoopCount(AValue: Integer);
    procedure SetAnimationSpeed(AValue: Integer);
    function GetAnimationFrame: Integer;
    procedure SetAnimationFrame(AValue: Integer);
    function GetAnimationFrameCount: Integer;
    function GetAnimationPlaying: Boolean;
    procedure DropAnimation;
    function EnsureAnimation: Boolean;
    function LoopsInForce: Integer;
    procedure UpdateAnimationRunning;
    procedure AnimationTimer(Sender: TObject);
    procedure SetPicture(AValue: TPicture);
    procedure SetStretch(AValue: Boolean);
    procedure SetProportional(AValue: Boolean);
    procedure SetCenter(AValue: Boolean);
    procedure SetTransparent(AValue: Boolean);
    procedure SetStretchInEnabled(AValue: Boolean);
    procedure SetStretchOutEnabled(AValue: Boolean);
    procedure SetKeepOriginX(AValue: Boolean);
    procedure SetKeepOriginY(AValue: Boolean);
    procedure SetAntialiasingMode(AValue: TAntialiasingMode);
    procedure SetImages(AValue: TCustomImageList);
    function GetImageIndex: Integer;
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageName(const AValue: string);
    procedure ResolveImageIndex;
    function ImageIndexIsStored: Boolean;
    procedure SetImageWidth(AValue: Integer);
    procedure ApplyTransparentToGraphic;
    procedure PictureChanged(Sender: TObject);
    function GetHasGraphic: Boolean;
    function GetImageSize: Integer;
    { #181: the image-list edge at APPI -- ImageWidth (or the list's width) is a 96-PPI size, as
      LCL's SizeForPPI[ImageWidth, PPI] takes it. }
    function ImageEdgeAt(APPI: Integer): Integer;
  protected
    function GetStyleTypeKey: string; override;   // 'TyImage'
    { Picture changed (loaded, assigned, cleared, or its graphic edited), called after the
      control has resized and invalidated and just before OnPictureChanged. Does nothing
      here; the data-aware image hears an edit of its picture through it. }
    procedure DoPictureChanged; virtual;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { #454: the animation has played its last loop: fires OnAnimationEnd. }
    procedure DoAnimationEnd; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { #454. Moves the animation on by AMs of real time (times AnimationSpeed), as the timer does
      -- the step seam for a test or an app that drives the clock itself. True when the frame
      shown changed. Nothing while Animate is off or the picture does not animate. }
    function AdvanceAnimation(AMs: Integer): Boolean;
    { #454. Plays the animation again from its first frame, all its loops. }
    procedure RestartAnimation;
    { #454. The frame showing, 0-based; set it to show another (it plays on from there). 0 while
      Animate is off: the still picture is the picture's own first frame. }
    property AnimationFrame: Integer read GetAnimationFrame write SetAnimationFrame;
    { #454. How many frames the picture has: 1 for a still picture, 0 for none. Read from the
      file's blocks, without decoding. }
    property AnimationFrameCount: Integer read GetAnimationFrameCount;
    { #454. Animate is on, the picture animates, and its last loop has not ended. }
    property AnimationPlaying: Boolean read GetAnimationPlaying;
    { #454. Plays an animated GIF or PNG in Picture -- what a VCL program used TAnimate or the
      GIF image's Animate for. The frames step on a timer only while the control can be seen,
      and not in the form designer. Off, the picture is the still first frame, as before, and
      nothing is decoded. An APNG needs BGRABitmap 11.5.7 or later and a .png file name (LCL
      registers no .apng); an image list entry does not animate. }
    property Animate: Boolean read FAnimate write SetAnimate default False;
    { #454. How many times it plays: -1 (the default) as the file says (a GIF without a loop
      count plays once), 0 for ever, N times. At the end it stays on the last frame and
      OnAnimationEnd fires. }
    property AnimationLoopCount: Integer read FAnimationLoopCount write SetAnimationLoopCount
      default -1;
    { #454. Playing speed in percent of the file's own (VCL's TGIFImage.AnimationSpeed):
      200 plays twice as fast. 1..1000. }
    property AnimationSpeed: Integer read FAnimationSpeed write SetAnimationSpeed default 100;
    { #454. The last loop has ended (never for an animation that plays for ever). }
    property OnAnimationEnd: TNotifyEvent read FOnAnimationEnd write FOnAnimationEnd;
    { True when there is anything at all to draw: a picture, OR a valid entry in the
      assigned image list. LCL's TCustomImage.HasGraphic (extctrls.pp:577) — the query
      a host uses to decide whether to show a placeholder, so it does not have to reach
      into Picture.Graphic and null/Empty-check it by hand. }
    property HasGraphic: Boolean read GetHasGraphic;
    { The EDGE, in pixels, an image-list entry is rendered at: ImageWidth when set,
      otherwise the list's own DefaultSize. LCL reaches the same number through
      Images.SizeForPPI[ImageWidth, PixelsPerInch]; this collection renders one master
      to any size on demand, so the requested edge IS the answer. 0 when no list. }
    property ImageSize: Integer read GetImageSize;
    property Picture: TPicture read FPicture write SetPicture;
    property Stretch: Boolean read FStretch write SetStretch default False;
    property Proportional: Boolean read FProportional write SetProportional default False;
    { LCL default. BREAKING vs 3.0-alpha, which defaulted to True: a .lfm converted from
      TImage carries no Center= line (it equalled TImage's default), so every
      non-stretched picture silently moved to the middle of the control. Forms that WANT
      centring must now say so — which is also what makes them portable back. }
    property Center: Boolean read FCenter write SetCenter default False;
    { LCL default. BREAKING vs 3.0-alpha, which defaulted to True. }
    property Transparent: Boolean read FTransparent write SetTransparent default False;
    { Gate on ENLARGING ("stretch the picture OUT to fill a larger control"). With it
      False a picture smaller than the control is never scaled up, whatever Stretch and
      Proportional say. }
    property StretchOutEnabled: Boolean read FStretchOutEnabled
      write SetStretchOutEnabled default True;
    { Gate on SHRINKING ("stretch the picture IN to fit a smaller control"). With it
      False an oversized picture is drawn 1:1 and clips. Combined with the one above,
      this is how "shrink big photos, never enlarge small ones" is expressed. }
    property StretchInEnabled: Boolean read FStretchInEnabled
      write SetStretchInEnabled default True;
    { When Center is on and the picture is BIGGER than the control, centring pushes the
      origin negative and cuts off the top/left. These pin that axis at 0 instead, so the
      top-left corner of an oversized map / screenshot / scan stays visible. }
    property KeepOriginXWhenClipped: Boolean read FKeepOriginXWhenClipped
      write SetKeepOriginX default False;
    property KeepOriginYWhenClipped: Boolean read FKeepOriginYWhenClipped
      write SetKeepOriginY default False;
    { Scaling quality, as LCL's TCustomImage.AntialiasingMode (which it pushes into
      Canvas.AntialiasingMode before StretchDraw).

      amDontCare (the default) leaves the existing path alone, so no existing form
      changes. amOff states that hard pixel-repeating edges are REQUIRED — pixel art,
      QR codes, sprite sheets. amOn requires an interpolating resample.

      Worth knowing which half of this was actually missing. The audit's premise was
      that our scaled draw always interpolates and so blurred pixel art; measured, that
      is false — BGRA's StretchPutImage repeats and drops whole pixels, and an explicit
      rmSimpleStretch resample was byte-identical to it. So amOff records a guarantee
      the current backend already meets. What genuinely could not be expressed at any
      setting is amOn: a SMOOTHED scale. }
    property AntialiasingMode: TAntialiasingMode read FAntialiasingMode
      write SetAntialiasingMode default amDontCare;
    { A shared image list to draw from instead of Picture. Picture WINS when both are
      set, exactly as in customimage.inc's DestRect/Paint. A FreeNotification nils the
      reference if the list is freed first. }
    property Images: TCustomImageList read FImages write SetImages;
    { Which entry of Images to show, BY NAME -- the durable key. When Images is one of ours
      (a TTyVirtualImageList), the name outlives a reorder of the list, so the icon a design
      references does not silently change to whatever slid into its old slot. Empty = none, or
      "resolve by ImageIndex instead". A foreign LCL list has no names, so there ImageName is
      inert and ImageIndex is the only key. }
    property ImageName: string read FImageName write SetImageName;
    { Which entry of Images to show, BY POSITION. It is a VIEW of ImageName: read it and, when
      the name resolves against the current list, you get that name's slot; write it and it is
      turned into the name at that slot (so the name becomes the stored state). Only when nothing
      resolves -- no list yet, or a foreign list, or a name the list does not carry -- does it
      report the last value written by index. LCL's default is 0; ours is -1, this library's
      "no icon" sentinel (HasGraphic reads it the same way GetHasGraphic does: ImageIndex >= 0).
      It streams only when a NAME cannot capture the choice (see ImageIndexIsStored) -- a name is
      the durable, reorder-safe state and takes the .lfm slot whenever one is set. }
    property ImageIndex: Integer read GetImageIndex write SetImageIndex stored ImageIndexIsStored default -1;
    { The pixel EDGE to render the list entry at; 0 = the list's DefaultSize. LCL uses
      it to pick which authored resolution to serve; this collection resamples one
      master, so it is simply the requested size. }
    property ImageWidth: Integer read FImageWidth write SetImageWidth default 0;
    { Fires whenever the picture changes — assigned, edited in place, or cleared — so a
      host can re-caption, set a dirty flag or refresh a thumbnail. TPicture.OnChange is
      claimed by the control itself (autosize depends on it), so this was the only
      seam that could exist. }
    property OnPictureChanged: TNotifyEvent read FOnPictureChanged write FOnPictureChanged;
    { TControl keeps the mouse events protected; LCL's TCustomImage promotes these eight to
      public (extctrls.pp:592-599), and so does the custom class (plan D3). }
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
  end;

  { TTyImage publishes TTyCustomImage's properties; everything lives in TTyCustomImage. }
  TTyImage = class(TTyCustomImage)
  published
    property Version;
    property Enabled;
    property Visible;
    property Font;
    property ShowHint;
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
    property StyleClass;
    property StyleOverride;
    property Controller;
    property Picture;
    property Stretch;
    property Proportional;
    property Center;
    property Transparent;
    property StretchOutEnabled;
    property StretchInEnabled;
    property KeepOriginXWhenClipped;
    property KeepOriginYWhenClipped;
    property AntialiasingMode;
    property Images;
    property ImageName;
    property ImageIndex;
    property ImageWidth;
    property Animate;
    property AnimationLoopCount;
    property AnimationSpeed;
    property OnPictureChanged;
    property OnAnimationEnd;
    property Align;
    property Anchors;
  end;

{ Pure fit-math helper (module-level, unit-tested). Computes where the image is drawn
  inside a destination area, in destination client coordinates.

    ASrcW/ASrcH  source image size (px)
    ADstW/ADstH  destination client size (px)
    AStretch/AProportional/ACenter  placement flags (as the like-named properties)

  This 7-argument form is the 11-argument one below with LCL's own defaults
  (StretchIn/Out enabled, KeepOrigin off) — kept so every existing caller is untouched.

  Rules:
    * not Stretch and not Proportional -> source size, NOT scaled; centered when
      ACenter, else placed at the top-left (0,0). May overflow if larger than dest.
    * Stretch and not Proportional     -> fills the dest exactly: Rect(0,0,ADstW,ADstH).
    * Proportional                     -> an OVERSIZED source is scaled to fit WITHIN
      the dest preserving aspect (letterbox); a smaller one keeps its native size
      unless AStretch is also set. Centered when ACenter, else top-left.

  Degenerate sizes (<=0) yield an empty rect at the origin. }
function TyImageFitRect(ASrcW, ASrcH, ADstW, ADstH: Integer;
  AStretch, AProportional, ACenter: Boolean): TRect; overload;

{ The full form, mirroring LCL's TCustomImage.DestRect (customimage.inc:186-237).

    AStretchInEnabled   gate on SHRINKING an oversized picture ("stretch it IN to fit")
    AStretchOutEnabled  gate on ENLARGING a small one    ("stretch it OUT to fill")
    AKeepOriginX/Y      when centring would push the origin NEGATIVE (the picture is
                        bigger than the dest on that axis), pin it at 0 instead

  NOTE the direction of the two gates: LCL's DestRect condition is
    (StretchOutEnabled or PicOutsidePartial) and (StretchInEnabled or PicInside)
  and for a SMALL picture (PicOutsidePartial=False) that reduces to StretchOutEnabled,
  while for an OVERSIZED one (PicInside=False) it reduces to StretchInEnabled. In / out
  are named from the PICTURE's point of view, not the control's, and the audit that
  requested these had them the other way round. }
function TyImageFitRect(ASrcW, ASrcH, ADstW, ADstH: Integer;
  AStretch, AProportional, ACenter: Boolean;
  AStretchInEnabled, AStretchOutEnabled,
  AKeepOriginX, AKeepOriginY: Boolean): TRect; overload;

implementation

uses
  Math,
  LCLType,   // MulDiv
  {$IF BGRABitmapVersion >= 11050700}BGRAReadPng, BGRAPNGComn,{$ENDIF}
  BGRAGifFormat, GraphType, IntfGraphics;

{ ---- #454 (review): the class a .gif reads into ---- }

function TTyAnimatedGif.FirstFrame: TBGRABitmap;
begin
  Result := TBGRABitmap.Create(Width, Height, BGRAPixelTransparent);
  { the first frame is drawn on a clear picture: nothing before it to dispose of }
  if (Count > 0) and (FrameImage[0] <> nil) then
    Result.PutImage(FrameImagePos[0].X, FrameImagePos[0].Y, FrameImage[0], dmSet);
end;

procedure TTyAnimatedGif.AssignTo(Dest: TPersistent);
var
  frame: TBGRABitmap;
  intf: TLazIntfImage;
begin
  if not (Dest is TRasterImage) then
  begin
    inherited AssignTo(Dest);     // what BGRABitmap's does for anything else
    Exit;
  end;
  frame := FirstFrame;
  intf := nil;
  try
    { Through an RGBA interface image, the way LCL's own raster images copy into each other:
      the alpha arrives as it is, a GIF's opaque pixels opaque. }
    intf := TLazIntfImage.Create(frame.Width, frame.Height, [riqfRGB, riqfAlpha]);
    intf.CopyPixels(frame);
    TRasterImage(Dest).LoadFromIntfImage(intf);
  finally
    intf.Free;
    frame.Free;
  end;
end;

procedure TTyAnimatedPng.SaveToStream(Stream: TStream);
begin
  SaveToStream(Stream, ifPng);
end;

class function TTyAnimatedPng.GetFileExtensions: string;
begin
  Result := 'apng';
end;

{ ---- #454: animated GIF / PNG ---- }

const
  cMinFrameDelayMs = 11;      // a delay under this is taken as cDefaultFrameDelayMs
  cDefaultFrameDelayMs = 100;
  cMinAnimTickMs = 10;

constructor TTyImageAnimation.Create(AWidth, AHeight, ALoopCount: Integer);
begin
  inherited Create;
  FWidth := Max(1, AWidth);
  FHeight := Max(1, AHeight);
  FLoopCount := Max(0, ALoopCount);
  FCurrent := -1;
end;

destructor TTyImageAnimation.Destroy;
var
  i: Integer;
begin
  for i := 0 to High(FFrames) do
    FFrames[i].Image.Free;
  FPicture.Free;
  FSaved.Free;
  inherited Destroy;
end;

function TTyImageAnimation.GetFrameCount: Integer;
begin
  Result := Length(FFrames);
end;

function TTyImageAnimation.GetFrameDelayMs(AIndex: Integer): Integer;
begin
  if (AIndex < 0) or (AIndex > High(FFrames)) then Exit(cDefaultFrameDelayMs);
  Result := FFrames[AIndex].DelayMs;
end;

procedure TTyImageAnimation.AddFrame(AImage: TBGRABitmap; AX, AY, ADelayMs: Integer;
  ADrawMode: TDrawMode; ADispose: TTyFrameDispose);
var
  n: Integer;
begin
  n := Length(FFrames);
  SetLength(FFrames, n + 1);
  FFrames[n].Image := AImage;
  FFrames[n].X := AX;
  FFrames[n].Y := AY;
  if ADelayMs < cMinFrameDelayMs then ADelayMs := cDefaultFrameDelayMs;
  FFrames[n].DelayMs := ADelayMs;
  FFrames[n].DrawMode := ADrawMode;
  FFrames[n].Dispose := ADispose;
end;

{ Draws frame AIndex onto the picture as it stands, after the previous frame's disposal. }
procedure TTyImageAnimation.Compose(AIndex: Integer);
var
  prev: Integer;
begin
  if FPicture = nil then
  begin
    FPicture := TBGRABitmap.Create(FWidth, FHeight, BGRAPixelTransparent);
    FCurrent := -1;
  end;
  if AIndex = 0 then
    FPicture.Fill(BGRAPixelTransparent)            // a new play starts on a clear picture
  else
  begin
    prev := AIndex - 1;
    case FFrames[prev].Dispose of
      tfdBackground:
        if FFrames[prev].Image <> nil then
          FPicture.EraseRect(Rect(FFrames[prev].X, FFrames[prev].Y,
            FFrames[prev].X + FFrames[prev].Image.Width,
            FFrames[prev].Y + FFrames[prev].Image.Height), 255);
      tfdPrevious:
        if FSaved <> nil then
          FPicture.PutImage(0, 0, FSaved, dmSet);
    end;
  end;
  if FFrames[AIndex].Dispose = tfdPrevious then
  begin
    if FSaved = nil then FSaved := TBGRABitmap.Create(FWidth, FHeight);
    FSaved.PutImage(0, 0, FPicture, dmSet);
  end;
  if FFrames[AIndex].Image <> nil then
    FPicture.PutImage(FFrames[AIndex].X, FFrames[AIndex].Y, FFrames[AIndex].Image,
      FFrames[AIndex].DrawMode);
  FCurrent := AIndex;
end;

procedure TTyImageAnimation.Seek(AIndex: Integer);
var
  i: Integer;
begin
  if Length(FFrames) = 0 then Exit;
  if AIndex < 0 then AIndex := 0;
  if AIndex > High(FFrames) then AIndex := High(FFrames);
  if AIndex = FCurrent then Exit;
  if (FCurrent < 0) or (AIndex < FCurrent) then
  begin
    // back (or the first time): compose again from the first frame
    for i := 0 to AIndex do Compose(i);
  end
  else
    for i := FCurrent + 1 to AIndex do Compose(i);
end;

function ReadBE32(AStream: TStream; out AValue: LongWord): Boolean;
var
  b: array[0..3] of Byte;
begin
  Result := AStream.Read(b, 4) = 4;
  if Result then
    AValue := (LongWord(b[0]) shl 24) or (LongWord(b[1]) shl 16) or (LongWord(b[2]) shl 8)
      or LongWord(b[3]);
end;

function PngFrameCount(AStream: TStream): Integer;
const
  Sig: array[0..7] of Byte = (137, 80, 78, 71, 13, 10, 26, 10);
var
  head: array[0..7] of Byte;
  len, frames: LongWord;
  t4: array[0..3] of Char;
  typ: string;
  i: Integer;
begin
  Result := 0;
  if AStream.Read(head, 8) <> 8 then Exit;
  for i := 0 to 7 do
    if head[i] <> Sig[i] then Exit;
  Result := 1;
  // walk the chunks up to the image data: an animation says so (acTL) before IDAT
  while ReadBE32(AStream, len) do
  begin
    if AStream.Read(t4, 4) <> 4 then Exit;
    typ := t4[0] + t4[1] + t4[2] + t4[3];
    if (typ = 'IDAT') or (typ = 'IEND') then Exit;
    if typ = 'acTL' then
    begin
      if ReadBE32(AStream, frames) and (frames > 1) and (frames < 100000) then
        Result := Integer(frames);
      Exit;
    end;
    if len > LongWord(AStream.Size) then Exit;
    AStream.Seek(Int64(len) + 4, soCurrent);        // the data and its CRC
  end;
end;

function GifFrameCount(AStream: TStream): Integer;
var
  head: array[0..12] of Byte;
  b, lbl, sz: Byte;
  n: Integer;

  function SkipSubBlocks: Boolean;
  begin
    Result := False;
    repeat
      if AStream.Read(sz, 1) <> 1 then Exit;
      if sz > 0 then AStream.Seek(sz, soCurrent);
    until sz = 0;
    Result := True;
  end;

  function SkipTable(AFlags: Byte): Boolean;
  begin
    if (AFlags and $80) <> 0 then
      AStream.Seek(3 * (1 shl ((AFlags and 7) + 1)), soCurrent);
    Result := AStream.Position <= AStream.Size;
  end;

var
  desc: array[0..8] of Byte;
begin
  Result := 0;
  if AStream.Read(head, 13) <> 13 then Exit;
  if (head[0] <> Ord('G')) or (head[1] <> Ord('I')) or (head[2] <> Ord('F')) then Exit;
  if not SkipTable(head[10]) then Exit;
  n := 0;
  while AStream.Read(b, 1) = 1 do
    case b of
      $2C:
        begin
          if AStream.Read(desc, 9) <> 9 then Break;
          Inc(n);
          if not SkipTable(desc[8]) then Break;
          AStream.Seek(1, soCurrent);               // the LZW minimum code size
          if not SkipSubBlocks then Break;
        end;
      $21:
        begin
          if AStream.Read(lbl, 1) <> 1 then Break;
          if not SkipSubBlocks then Break;
        end;
    else
      Break;                                        // $3B, the trailer, or anything broken
    end;
  Result := n;
end;

function TyImageStreamFrameCount(AStream: TStream): Integer;
var
  pos: Int64;
begin
  Result := 0;
  if AStream = nil then Exit;
  pos := AStream.Position;
  try
    try
      Result := GifFrameCount(AStream);
      if Result = 0 then
      begin
        AStream.Position := pos;
        Result := PngFrameCount(AStream);
      end;
    except
      Result := 0;
    end;
  finally
    AStream.Position := pos;
  end;
end;

const
  { How a GIF frame's pixels go on: its transparent ones leave what is under them. BGRABitmap
    11.5.7 carries it on each frame (APNG frames blend or replace); older ones only read GIF.
    11.5.7 is the release that brought animated PNG (its notes: "support for animated PNG in
    TBGRAAnimatedGif class"), with BGRAPNGComn and the reader's frames. }
  GifFrameDrawMode = dmSetExceptTransparent;

function LoadGif(AStream: TStream): TTyImageAnimation;
var
  data: TGIFData;
  i: Integer;
  disp: TTyFrameDispose;
begin
  Result := nil;
  data := GIFLoadFromStream(AStream);
  if Length(data.Images) < 2 then
  begin
    for i := 0 to High(data.Images) do data.Images[i].Image.Free;
    Exit;
  end;
  Result := TTyImageAnimation.Create(data.Width, data.Height, data.LoopCount);
  for i := 0 to High(data.Images) do
  begin
    case data.Images[i].DisposeMode of
      BGRAGifFormat.dmErase, BGRAGifFormat.dmEraseArea: disp := tfdBackground;
      BGRAGifFormat.dmRestore: disp := tfdPrevious;
    else
      disp := tfdNone;
    end;
    Result.AddFrame(data.Images[i].Image, data.Images[i].Position.X, data.Images[i].Position.Y,
      data.Images[i].DelayMs, GifFrameDrawMode, disp);
  end;
end;

{$IF BGRABitmapVersion >= 11050700}
function LoadApng(AStream: TStream): TTyImageAnimation;
var
  reader: TBGRAReaderPNG;
  main, frame: TBGRABitmap;
  fc: TFrameControlChunk;
  i, delay: Integer;
  disp: TTyFrameDispose;
  mode: TDrawMode;
begin
  Result := nil;
  frame := nil;
  reader := TBGRAReaderPNG.Create;
  main := TBGRABitmap.Create;
  try
    try
      main.CanvasDrawModeFP := dmSet;
      reader.ImageRead(AStream, main);
      if reader.FrameCount < 2 then Exit;
      Result := TTyImageAnimation.Create(main.Width, main.Height, reader.LoopCount);
      for i := 0 to reader.FrameCount - 1 do
      begin
        fc := reader.FrameControl[i];
        case fc.DisposeOp of
          APNG_DISPOSE_OP_BACKGROUND: disp := tfdBackground;
          APNG_DISPOSE_OP_PREVIOUS: disp := tfdPrevious;
        else
          disp := tfdNone;
        end;
        if fc.BlendOp = APNG_BLEND_OP_OVER then mode := dmDrawWithTransparency else mode := dmSet;
        // delay_den 0 means hundredths (the APNG specification)
        if fc.DelayDenom = 0 then delay := fc.DelayNum * 10
        else delay := Round(fc.DelayNum / fc.DelayDenom * 1000);
        if i = reader.MainImageFrameIndex then
        begin
          frame := main;
          main := nil;
        end
        else
        begin
          frame := TBGRABitmap.Create;
          frame.CanvasDrawModeFP := dmSet;
          reader.LoadFrame(i, frame);
        end;
        Result.AddFrame(frame, fc.OffsetX, fc.OffsetY, delay, mode, disp);
        frame := nil;                     // the animation's now
      end;
    except
      { A frame that does not decode (LoadFrame raises): neither it nor the frames read so far
        are left behind. The caller (TyLoadImageAnimation) turns the exception into nil. }
      frame.Free;
      FreeAndNil(Result);
      raise;
    end;
  finally
    main.Free;
    reader.Free;
  end;
end;
{$ENDIF}

function TyLoadImageAnimation(AStream: TStream): TTyImageAnimation;
var
  pos: Int64;
  frames: Integer;
  head: array[0..2] of Byte;
begin
  Result := nil;
  if AStream = nil then Exit;
  frames := TyImageStreamFrameCount(AStream);   // the cheap look first: most pictures are still
  if frames < 2 then Exit;
  pos := AStream.Position;
  try
    if AStream.Read(head, 3) <> 3 then Exit;
    AStream.Position := pos;
    if (head[0] = Ord('G')) and (head[1] = Ord('I')) and (head[2] = Ord('F')) then
      Result := LoadGif(AStream)
    {$IF BGRABitmapVersion >= 11050700}
    else
      Result := LoadApng(AStream)
    {$ENDIF};
  except
    FreeAndNil(Result);
  end;
  if (Result <> nil) and (Result.FrameCount < 2) then FreeAndNil(Result);
end;

function DisposeOf(AMode: BGRAGifFormat.TDisposeMode): TTyFrameDispose;
begin
  case AMode of
    BGRAGifFormat.dmErase, BGRAGifFormat.dmEraseArea: Result := tfdBackground;
    BGRAGifFormat.dmRestore: Result := tfdPrevious;
  else
    Result := tfdNone;
  end;
end;

function TyImageAnimationOf(AGraphic: TGraphic): TTyImageAnimation;
var
  g: TBGRAAnimatedGif;
  ms: TMemoryStream;
  i: Integer;
  frame: TBGRABitmap;
begin
  Result := nil;
  if (AGraphic = nil) or AGraphic.Empty then Exit;
  try
    if AGraphic is TBGRAAnimatedGif then
    begin
      { its frames as they are: saving it would encode the GIF again, and that needs a colour
        quantizer the application may not have linked }
      g := TBGRAAnimatedGif(AGraphic);
      if g.Count < 2 then Exit;
      Result := TTyImageAnimation.Create(g.Width, g.Height, g.LoopCount);
      for i := 0 to g.Count - 1 do
      begin
        frame := nil;
        if g.FrameImage[i] <> nil then frame := g.FrameImage[i].Duplicate as TBGRABitmap;
        Result.AddFrame(frame, g.FrameImagePos[i].X, g.FrameImagePos[i].Y, g.FrameDelayMs[i],
          {$IF BGRABitmapVersion >= 11050700}g.FrameDrawMode[i]{$ELSE}GifFrameDrawMode{$ENDIF},
          DisposeOf(g.FrameDisposeMode[i]));
      end;
    end
    else if AGraphic is TPortableNetworkGraphic then
    begin
      // LCL keeps the bytes a PNG was read from (TRasterImage's save stream): an APNG's too
      ms := TMemoryStream.Create;
      try
        AGraphic.SaveToStream(ms);
        ms.Position := 0;
        Result := TyLoadImageAnimation(ms);
      finally
        ms.Free;
      end;
    end;
  except
    FreeAndNil(Result);
  end;
  if (Result <> nil) and (Result.FrameCount < 2) then FreeAndNil(Result);
end;

function TyGraphicFrameCount(AGraphic: TGraphic): Integer;
var
  ms: TMemoryStream;
begin
  if (AGraphic = nil) or AGraphic.Empty then Exit(0);
  Result := 1;
  try
    if AGraphic is TBGRAAnimatedGif then
      Result := Max(1, TBGRAAnimatedGif(AGraphic).Count)
    else if AGraphic is TPortableNetworkGraphic then
    begin
      ms := TMemoryStream.Create;
      try
        AGraphic.SaveToStream(ms);
        ms.Position := 0;
        Result := Max(1, TyImageStreamFrameCount(ms));
      finally
        ms.Free;
      end;
    end;
  except
    Result := 1;
  end;
end;

function TyAnimationStep(const ADelays: array of Integer; var AFrame, AElapsed, APlays: Integer;
  AMs, ALoops: Integer): Boolean;
var
  n, d: Integer;
begin
  Result := False;
  n := Length(ADelays);
  if (n = 0) or (AMs <= 0) then Exit;
  if AFrame < 0 then AFrame := 0;
  if AFrame >= n then AFrame := n - 1;
  // the end was reached already: it stays on the last frame
  if (ALoops > 0) and (APlays >= ALoops) then Exit;
  Inc(AElapsed, AMs);
  repeat
    d := ADelays[AFrame];
    if d <= 0 then d := cDefaultFrameDelayMs;
    if AElapsed < d then Break;
    Dec(AElapsed, d);
    if AFrame < n - 1 then
      Inc(AFrame)
    else
    begin
      Inc(APlays);
      if (ALoops > 0) and (APlays >= ALoops) then
      begin
        AElapsed := 0;         // the last frame stays
        Exit(True);
      end;
      AFrame := 0;
    end;
  until False;
end;

function TyImageFitRect(ASrcW, ASrcH, ADstW, ADstH: Integer;
  AStretch, AProportional, ACenter: Boolean): TRect;
begin
  Result := TyImageFitRect(ASrcW, ASrcH, ADstW, ADstH, AStretch, AProportional,
    ACenter, True, True, False, False);
end;

function TyImageFitRect(ASrcW, ASrcH, ADstW, ADstH: Integer;
  AStretch, AProportional, ACenter: Boolean;
  AStretchInEnabled, AStretchOutEnabled,
  AKeepOriginX, AKeepOriginY: Boolean): TRect;
var
  w, h, ox, oy: Integer;
  scW, scH, sc: Double;
  PicInside, PicOutsidePartial, DoScale: Boolean;
begin
  if (ASrcW <= 0) or (ASrcH <= 0) or (ADstW <= 0) or (ADstH <= 0) then
    Exit(Rect(0, 0, 0, 0));

  PicInside := (ASrcW < ADstW) and (ASrcH < ADstH);
  PicOutsidePartial := (ASrcW > ADstW) or (ASrcH > ADstH);

  { customimage.inc's two-line condition, kept in its own shape so it can be read
    against the original. Proportional ALONE only ever shrinks: it used to scale up as
    well, so a 16x16 icon dropped on a 200x200 image control was blown up to 200x200 and
    looked like a bug in the icon rather than a property doing what it said. }
  DoScale := (AStretch or (AProportional and PicOutsidePartial))
    and (AStretchOutEnabled or PicOutsidePartial)
    and (AStretchInEnabled or PicInside);

  if not DoScale then
  begin
    // Native (unscaled) source size.
    w := ASrcW;
    h := ASrcH;
  end
  else if AProportional then
  begin
    // Contain: fit within the dest, preserving aspect.
    scW := ADstW / ASrcW;
    scH := ADstH / ASrcH;
    if scW < scH then sc := scW else sc := scH;
    w := Round(ASrcW * sc);
    h := Round(ASrcH * sc);
    if w < 1 then w := 1;
    if h < 1 then h := 1;
  end
  else
  begin
    // Fill the dest exactly.
    w := ADstW;
    h := ADstH;
  end;

  ox := 0;
  oy := 0;
  if ACenter then
  begin
    ox := (ADstW - w) div 2;
    oy := (ADstH - h) div 2;
    // Only a NEGATIVE offset is pinned. A picture that fits stays centred, or the flag
    // would quietly become "top-left align" (customimage.inc:234-235).
    if AKeepOriginX and (ox < 0) then ox := 0;
    if AKeepOriginY and (oy < 0) then oy := 0;
  end;
  Result := Rect(ox, oy, ox + w, oy + h);
end;

constructor TTyCustomImage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FPicture := TPicture.Create;
  FPicture.OnChange := @PictureChanged;
  FStretch := False;
  FProportional := False;
  FCenter := False;          // LCL's default; see the property's declaration
  FTransparent := False;     // LCL's default
  FStretchInEnabled := True;
  FStretchOutEnabled := True;
  FKeepOriginXWhenClipped := False;
  FKeepOriginYWhenClipped := False;
  FAntialiasingMode := amDontCare;
  FImageIndex := -1;
  FImageWidth := 0;
  FAnimationLoopCount := -1;
  FAnimationSpeed := 100;
  SetBounds(0, 0, 90, 90);   // sensible default drop size (mirrors CharImage's ctor)
end;

destructor TTyCustomImage.Destroy;
begin
  FreeAndNil(FAnimTimer);
  FreeAndNil(FAnim);
  FPicture.OnChange := nil;
  FPicture.Free;
  inherited Destroy;
end;

{ ---- #454: playing the picture ---- }

procedure TTyCustomImage.DropAnimation;
begin
  FreeAndNil(FAnim);
  FAnimChecked := False;
  FAnimFrame := 0;
  FAnimElapsed := 0;
  FAnimPlays := 0;
  FAnimEnded := False;
  if FAnimTimer <> nil then FAnimTimer.Enabled := False;
end;

function TTyCustomImage.EnsureAnimation: Boolean;
begin
  if not FAnimate then Exit(False);
  if not FAnimChecked then
  begin
    FAnimChecked := True;
    FreeAndNil(FAnim);
    FAnim := TyImageAnimationOf(FPicture.Graphic);
    if FAnim <> nil then
    begin
      FFrameCount := FAnim.FrameCount;
      FFrameCountKnown := True;
      if FAnimFrame >= FAnim.FrameCount then FAnimFrame := FAnim.FrameCount - 1;
      FAnim.Seek(FAnimFrame);
    end;
  end;
  Result := FAnim <> nil;
end;

function TTyCustomImage.LoopsInForce: Integer;
begin
  if FAnimationLoopCount >= 0 then Result := FAnimationLoopCount
  else if FAnim <> nil then Result := FAnim.LoopCount
  else Result := 0;
end;

procedure TTyCustomImage.UpdateAnimationRunning;
var
  ms: Integer;
begin
  { Only while it can be seen, and not in the form designer (TTyActivityIndicator, #149): a
    hidden image steps for nothing. The tick stops it; shown again, it is painted, and Paint
    starts it here. }
  if FAnimate and (FAnim <> nil) and not FAnimEnded and (Parent <> nil)
     and Parent.HandleAllocated and IsVisible and not (csDesigning in ComponentState) then
  begin
    if FAnimTimer = nil then
    begin
      FAnimTimer := TTimer.Create(Self);
      FAnimTimer.Enabled := False;
      FAnimTimer.OnTimer := @AnimationTimer;
    end;
    // what is left of the frame showing, in real time at AnimationSpeed
    ms := MulDiv(Max(1, FAnim.FrameDelayMs[FAnimFrame] - FAnimElapsed), 100, FAnimationSpeed);
    if ms < cMinAnimTickMs then ms := cMinAnimTickMs;
    if FAnimTimer.Interval <> Cardinal(ms) then FAnimTimer.Interval := ms;
    FAnimTimer.Enabled := True;
  end
  else if FAnimTimer <> nil then
    FAnimTimer.Enabled := False;
end;

procedure TTyCustomImage.AnimationTimer(Sender: TObject);
var
  ms: Integer;
begin
  FAnimTimer.Enabled := False;
  if not (FAnimate and (FAnim <> nil) and IsVisible) then Exit;
  ms := FAnimTimer.Interval;
  AdvanceAnimation(ms);
  UpdateAnimationRunning;
end;

function TTyCustomImage.AdvanceAnimation(AMs: Integer): Boolean;
var
  delays: array of Integer;
  i, before: Integer;
  ended: Boolean;
begin
  Result := False;
  if not EnsureAnimation or FAnimEnded then Exit;
  SetLength(delays, FAnim.FrameCount);
  for i := 0 to High(delays) do delays[i] := FAnim.FrameDelayMs[i];
  before := FAnimFrame;
  ended := TyAnimationStep(delays, FAnimFrame, FAnimElapsed, FAnimPlays,
    MulDiv(AMs, FAnimationSpeed, 100), LoopsInForce);
  Result := FAnimFrame <> before;
  if Result then
  begin
    FAnim.Seek(FAnimFrame);
    Invalidate;
  end;
  if ended then
  begin
    FAnimEnded := True;
    if FAnimTimer <> nil then FAnimTimer.Enabled := False;
    DoAnimationEnd;
  end;
end;

procedure TTyCustomImage.DoAnimationEnd;
begin
  if Assigned(FOnAnimationEnd) then FOnAnimationEnd(Self);
end;

procedure TTyCustomImage.RestartAnimation;
begin
  FAnimFrame := 0;
  FAnimElapsed := 0;
  FAnimPlays := 0;
  FAnimEnded := False;
  if EnsureAnimation then
  begin
    FAnim.Seek(0);
    Invalidate;
  end;
  UpdateAnimationRunning;
end;

procedure TTyCustomImage.SetAnimate(AValue: Boolean);
begin
  if FAnimate = AValue then Exit;
  FAnimate := AValue;
  // off: nothing decoded is kept, and the still picture shows; on: decoded at the next paint
  DropAnimation;
  Invalidate;
end;

procedure TTyCustomImage.SetAnimationLoopCount(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;
  if FAnimationLoopCount = AValue then Exit;
  FAnimationLoopCount := AValue;
  // an animation that had ended may have plays left now
  if FAnimEnded and ((LoopsInForce = 0) or (FAnimPlays < LoopsInForce)) then
  begin
    FAnimEnded := False;
    FAnimFrame := 0;
    FAnimElapsed := 0;
    if FAnim <> nil then FAnim.Seek(0);
    Invalidate;
  end;
  UpdateAnimationRunning;
end;

procedure TTyCustomImage.SetAnimationSpeed(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if AValue > 1000 then AValue := 1000;
  if FAnimationSpeed = AValue then Exit;
  FAnimationSpeed := AValue;
  UpdateAnimationRunning;
end;

function TTyCustomImage.GetAnimationFrame: Integer;
begin
  if FAnimate and (FAnim <> nil) then Result := FAnimFrame else Result := 0;
end;

procedure TTyCustomImage.SetAnimationFrame(AValue: Integer);
begin
  if not EnsureAnimation then Exit;
  if AValue < 0 then AValue := 0;
  if AValue >= FAnim.FrameCount then AValue := FAnim.FrameCount - 1;
  FAnimFrame := AValue;
  FAnimElapsed := 0;
  FAnim.Seek(AValue);
  Invalidate;
  UpdateAnimationRunning;
end;

function TTyCustomImage.GetAnimationFrameCount: Integer;
begin
  if not FFrameCountKnown then
  begin
    FFrameCountKnown := True;
    FFrameCount := TyGraphicFrameCount(FPicture.Graphic);
  end;
  Result := FFrameCount;
end;

function TTyCustomImage.GetAnimationPlaying: Boolean;
begin
  Result := FAnimate and (FAnim <> nil) and not FAnimEnded;
end;

function TTyCustomImage.GetStyleTypeKey: string;
begin
  { Own key rather than the borrowed 'TyPanel': in its default transparent mode it draws no panel at all, yet a theme could only reach it through TyPanel.
    Added to 'TyPanel's rule block as an extra selector, so every resolved value is
    unchanged — this opens a hook, it does not restyle anything. }
  Result := 'TyImage';
end;

procedure TTyCustomImage.SetPicture(AValue: TPicture);
begin
  FPicture.Assign(AValue);   // triggers OnChange -> PictureChanged
end;

procedure TTyCustomImage.SetStretch(AValue: Boolean);
begin
  if FStretch = AValue then Exit;
  FStretch := AValue;
  Invalidate;
end;

procedure TTyCustomImage.SetProportional(AValue: Boolean);
begin
  if FProportional = AValue then Exit;
  FProportional := AValue;
  Invalidate;
end;

procedure TTyCustomImage.SetCenter(AValue: Boolean);
begin
  if FCenter = AValue then Exit;
  FCenter := AValue;
  Invalidate;
end;

procedure TTyCustomImage.SetTransparent(AValue: Boolean);
begin
  if FTransparent = AValue then Exit;
  FTransparent := AValue;
  ApplyTransparentToGraphic;
  Invalidate;
end;

procedure TTyCustomImage.SetStretchInEnabled(AValue: Boolean);
begin
  if FStretchInEnabled = AValue then Exit;
  FStretchInEnabled := AValue;
  InvalidatePreferredSize;
  Invalidate;
end;

procedure TTyCustomImage.SetStretchOutEnabled(AValue: Boolean);
begin
  if FStretchOutEnabled = AValue then Exit;
  FStretchOutEnabled := AValue;
  InvalidatePreferredSize;
  Invalidate;
end;

procedure TTyCustomImage.SetKeepOriginX(AValue: Boolean);
begin
  if FKeepOriginXWhenClipped = AValue then Exit;
  FKeepOriginXWhenClipped := AValue;
  Invalidate;
end;

procedure TTyCustomImage.SetKeepOriginY(AValue: Boolean);
begin
  if FKeepOriginYWhenClipped = AValue then Exit;
  FKeepOriginYWhenClipped := AValue;
  Invalidate;
end;

procedure TTyCustomImage.SetAntialiasingMode(AValue: TAntialiasingMode);
begin
  if FAntialiasingMode = AValue then Exit;
  FAntialiasingMode := AValue;
  Invalidate;
end;

procedure TTyCustomImage.SetImages(AValue: TCustomImageList);
begin
  if FImages = AValue then Exit;
  // FreeNotification, or a list living on another form (or with Owner = nil) would be
  // freed without a word and leave a dangling reference the next paint dereferences.
  if FImages <> nil then FImages.RemoveFreeNotification(Self);
  FImages := AValue;
  if FImages <> nil then FImages.FreeNotification(Self);
  // A list arriving is the moment a streamed-but-unresolved ImageIndex can finally become a
  // name; and even an already-resolved icon may now sit at a different slot, so a repaint reads
  // the name against the NEW list.
  ResolveImageIndex;
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

function TTyCustomImage.GetImageIndex: Integer;
var n: Integer;
begin
  // DERIVED from the name whenever the name resolves; otherwise the last index written. This is
  // what makes "set the name, read the index" and "set the index, read the name" agree with no
  // precedence rule between the two.
  if (FImages <> nil) and (FImageName <> '') then
  begin
    n := TyImageIndexOfName(FImages, FImageName);
    if n >= 0 then Exit(n);
  end;
  Result := FImageIndex;
end;

procedure TTyCustomImage.SetImageIndex(AValue: Integer);
begin
  if AValue < -1 then AValue := -1;   // one "no icon" value, not a range of them
  FImageIndex := AValue;
  // Mark FIRST: the request exists whether or not a list can serve it yet; marking it only when
  // it can serve is how a streamed ImageIndex would silently vanish before Images is assigned.
  FImageIndexPending := True;
  ResolveImageIndex;
  // customimage.inc SetImageIndex repaints: a setter that only stored the field would leave the
  // previous icon on screen until something unrelated invalidated us.
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

procedure TTyCustomImage.SetImageName(const AValue: string);
begin
  if FImageName = AValue then Exit;
  FImageName := AValue;
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

procedure TTyCustomImage.ResolveImageIndex;
begin
  if not FImageIndexPending then Exit;   // nothing outstanding: never touch a set ImageName
  if FImages = nil then Exit;            // still unresolvable; a later SetImages retries
  FImageIndexPending := False;
  if FImageIndex < 0 then
    SetImageName('')                     // an explicit -1 clears the icon, as LCL's does
  else
    SetImageName(TyImageNameOfIndex(FImages, FImageIndex));  // '' for a foreign list / past end
end;

function TTyCustomImage.ImageIndexIsStored: Boolean;
begin
  // The NAME is the durable state; the index streams only as the fallback for a choice a name
  // cannot hold -- a foreign list with no names, or plain index-only use. When a name IS set it
  // is authoritative and reorder-safe, and streaming the index alongside would let a stale index
  // clobber the name on the next load after the list is reordered.
  Result := (FImageName = '') and (FImageIndex >= 0);
end;

procedure TTyCustomImage.SetImageWidth(AValue: Integer);
begin
  if AValue < 0 then AValue := 0;
  if FImageWidth = AValue then Exit;
  FImageWidth := AValue;
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

procedure TTyCustomImage.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FImages) then
  begin
    FImages := nil;
    Invalidate;
  end;
end;

function TTyCustomImage.GetImageSize: Integer;
begin
  Result := ImageEdgeAt(Font.PixelsPerInch);
end;

function TTyCustomImage.ImageEdgeAt(APPI: Integer): Integer;
begin
  if FImages = nil then Exit(0);
  if APPI <= 0 then APPI := 96;
  if FImageWidth > 0 then
    Result := FImageWidth
  else
    Result := FImages.Width;
  { #181: scaled for the DPI -- a 16 px icon drew 16 device pixels at 150 %. }
  Result := MulDiv(Result, APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyCustomImage.GetHasGraphic: Boolean;
begin
  // customimage.inc:270-273 — a picture, OR a list plus a usable index. Ours adds the
  // upper bound because the list is name-keyed and an index past Names.Count renders a
  // blank square rather than raising, which would otherwise read as "has a graphic".
  Result := (FPicture.Graphic <> nil) and not FPicture.Graphic.Empty;
  if Result then Exit;
  Result := (FImages <> nil) and (GetImageIndex >= 0)
    and (GetImageIndex < TyImageCount(FImages));
end;

{ On LCL, Transparent means "honour the GRAPHIC's own mask / transparent colour" and is
  pushed into Picture.Graphic.Transparent. Here it only ever meant "skip the panel surface
  so what is behind shows through", so a bitmap with a real mask was drawn opaque however
  the property was set -- the one thing a reader of the LCL docs would expect it to do.
  It now does both: the surface behaviour it always had, and the graphic's mask. }
procedure TTyCustomImage.ApplyTransparentToGraphic;
begin
  if (FPicture <> nil) and (FPicture.Graphic <> nil) then
    FPicture.Graphic.Transparent := FTransparent;
end;

procedure TTyCustomImage.PictureChanged(Sender: TObject);
begin
  { #454: another picture, another animation (or none): read again at the next paint. }
  DropAnimation;
  FFrameCountKnown := False;
  { BGRABitmap's animated GIF runs its own clock: every time it is drawn or copied it moves to
    the frame the time says. Paused, the still picture is its first frame, and this control's
    timer is the only clock (Animate). }
  if (FPicture.Graphic is TBGRAAnimatedGif) and not TBGRAAnimatedGif(FPicture.Graphic).Paused then
    TBGRAAnimatedGif(FPicture.Graphic).Pause;
  { A new graphic arrives without knowing what Transparent is set to. }
  ApplyTransparentToGraphic;
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
  { LAST, and after the control has finished reacting: the handler is app code and may
    well read Width/Height or force a repaint of its own. }
  DoPictureChanged;
  if Assigned(FOnPictureChanged) then FOnPictureChanged(Self);
end;

procedure TTyCustomImage.DoPictureChanged;
begin
end;

procedure TTyCustomImage.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  sz: Integer;
begin
  // AutoSize tracks the native picture size (LCL TImage idiom), falling back to the
  // image list's size when there is no picture — customimage.inc:256-260 does the same
  // with Images.SizeForPPI. Nothing to draw -> leave the current bounds (0,0 asks LCL
  // to keep them).
  if (FPicture.Graphic <> nil) and not FPicture.Graphic.Empty then
  begin
    PreferredWidth := FPicture.Width;
    PreferredHeight := FPicture.Height;
    Exit;
  end;
  PreferredWidth := 0;
  PreferredHeight := 0;
  if (FImages <> nil) and (GetImageIndex >= 0) and (GetImageIndex < TyImageCount(FImages)) then
  begin
    sz := GetImageSize;
    PreferredWidth := sz;
    PreferredHeight := sz;   // the collection renders into a square
  end;
end;

procedure TTyCustomImage.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S: TTyStyleSet;
  ClientR, FitR: TRect;
  src, scaled: TBGRABitmap;
  tmp: TBitmap;
  cw, ch: Integer;
  hasPic, anim: Boolean;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    ClientR := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    // When opaque, paint the TyPanel surface (fill + border). When transparent
    // (default), skip the fill so whatever is behind shows through — but still honor
    // the style opacity (e.g. :disabled { opacity: 0.5 }) so a disabled image dims.
    if not FTransparent then
      DrawFrame(P, ClientR, S)
    else if tpOpacity in S.Present then
      P.Opacity := S.Opacity;

    // Nothing to draw — headless-safe (never dereferences a nil graphic, never blits a
    // zero-size bitmap). Picture WINS over the image list, as in customimage.inc's Paint.
    hasPic := (FPicture.Graphic <> nil) and not FPicture.Graphic.Empty
      and (FPicture.Width > 0) and (FPicture.Height > 0);
    { #454: playing, the picture is the animation's frame -- decoded once, composed forward a
      frame at a time -- rather than the graphic's own first frame. }
    anim := hasPic and EnsureAnimation and (FAnim.Picture <> nil);
    if not (hasPic or HasGraphic) then
    begin
      { An empty image control drew NOTHING, which at design time means an invisible
        control: nothing to see, nothing to click, nothing to drag. LCL outlines an empty
        TImage for exactly this reason. Design time only -- at run time an empty image
        must stay invisible, because a placeholder frame in a shipped app is a defect. }
      if csDesigning in ComponentState then
        P.StrokeBorder(ClientR, 0, 1, TyRGBA(128, 128, 128, 160));
      P.EndPaint;
      Exit;
    end;

    cw := ClientR.Right - ClientR.Left;
    ch := ClientR.Bottom - ClientR.Top;

    // Build a BGRA bitmap from the source. For a picture, BGRABitmap has no
    // Create(TGraphic) overload, so bridge through a TBitmap (TBitmap.Assign accepts any
    // raster TGraphic — PNG/BMP/JPG). For the image list, the collection renders the
    // named master to the requested edge and hands back an owned copy.
    src := nil;
    tmp := nil;
    try
      if anim then
        src := FAnim.Picture.Duplicate as TBGRABitmap
      else if hasPic and (FPicture.Graphic is TBGRAAnimatedGif) then   // both classes
        { BGRABitmap's GIF, still: its own picture (paused at the first frame, see
          PictureChanged). Through a TBitmap it came out empty -- and it is a BGRA bitmap
          already. }
        src := TBGRAAnimatedGif(FPicture.Graphic).MemBitmap.Duplicate as TBGRABitmap
      else if hasPic then
      begin
        tmp := TBitmap.Create;
        tmp.Assign(FPicture.Graphic);
        src := TBGRABitmap.Create(tmp);
      end
      else
        { An image-list icon is rendered for the layer: DeviceScale times its S = 1 size (#83).
          A font glyph of our own list has no colour of its own: it takes this control's text
          colour, as TTyCharImage's glyph does. }
        src := TyRenderImageScaled(P, FImages, GetImageIndex, ImageEdgeAt(APPI), False,
          S.TextColor);
      if (src = nil) or (src.Width <= 0) or (src.Height <= 0) then
      begin
        P.EndPaint;
        Exit;
      end;

      { The fit is decided in LAYOUT pixels: a picture's own pixels count as layout pixels (it
        is the user's image, drawn at its size), a rendered icon's are DeviceScale times as many.
        The result is then mapped onto the layer, which counts device pixels (#83). }
      if hasPic then
        FitR := TyImageFitRect(src.Width, src.Height, cw, ch,
          FStretch, FProportional, FCenter,
          FStretchInEnabled, FStretchOutEnabled,
          FKeepOriginXWhenClipped, FKeepOriginYWhenClipped)
      else
        FitR := TyImageFitRect(src.Width div P.DeviceScale, src.Height div P.DeviceScale, cw, ch,
          FStretch, FProportional, FCenter,
          FStretchInEnabled, FStretchOutEnabled,
          FKeepOriginXWhenClipped, FKeepOriginYWhenClipped);
      if (FitR.Right <= FitR.Left) or (FitR.Bottom <= FitR.Top) then
      begin
        P.EndPaint;
        Exit;
      end;
      FitR := P.Dev(FitR);

      if ((FitR.Right - FitR.Left) = src.Width)
         and ((FitR.Bottom - FitR.Top) = src.Height) then
        P.Bitmap.PutImage(FitR.Left, FitR.Top, src, dmDrawWithTransparency)
      else if FAntialiasingMode = amOn then
      begin
        { The one mode that needed a second path. rmFineResample runs the source through
          an interpolating filter, which is what a downscaled photo or an enlarged logo
          wants and what nothing here could previously ask for.

          amOff is NOT a branch, deliberately: BGRA's StretchPutImage already repeats and
          drops whole pixels rather than blending them, and a resample through
          rmSimpleStretch was measured byte-for-byte identical to it on this path. Two
          spellings of the same output is a branch no test can tell apart, so amOff
          documents the default's guarantee instead of duplicating it. If a future BGRA
          starts interpolating here, this is where amOff grows its own resample. }
        src.ResampleFilter := rfLinear;
        scaled := src.Resample(FitR.Right - FitR.Left, FitR.Bottom - FitR.Top,
          rmFineResample) as TBGRABitmap;
        try
          P.Bitmap.PutImage(FitR.Left, FitR.Top, scaled, dmDrawWithTransparency);
        finally
          scaled.Free;
        end;
      end
      else
        // amDontCare (the default) and amOff: the path every form has always used, which
        // is already pixel-repeating. See above for why amOff does not fork.
        P.Bitmap.StretchPutImage(FitR, src, dmDrawWithTransparency);
    finally
      src.Free;
      tmp.Free;
    end;

    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomImage.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
  UpdateAnimationRunning;   // #454: steps once it can be seen
end;

initialization
  { BGRAAnimatedGif (used above, so initialized before this unit) has registered its own classes
    for .gif and .apng; TPicture finds the newest registration of an extension. Its classes stay
    registered by name, so a form file that names TBGRAAnimatedGif still reads. }
  TPicture.RegisterFileFormat('gif', 'Animated GIF', TTyAnimatedGif);
  TPicture.RegisterFileFormat('apng', 'Animated PNG', TTyAnimatedPng);
  RegisterClasses([TTyAnimatedGif, TTyAnimatedPng]);

finalization
  TPicture.UnregisterGraphicClass(TTyAnimatedGif);   // the PNG one too: it descends from it

end.
