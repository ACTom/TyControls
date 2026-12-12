unit tyControls.DB.Image;
{$mode objfpc}{$H+}
{ The data-aware image (issue #34): LCL's TDBImage, split like the rest -- TTyCustomDBImage holds
  the data link and all the code, TTyDBImage publishes the image's list and the data properties
  after it, in LCL's order.

  A WINDOWED CONTROL (#466). VCL's TDBImage takes the focus: it is a tab stop, draws a focus ring
  and has keys and the clipboard (below). A graphic control can do none of that, so since 4.0
  TTyCustomDBImage is a TTyCustomControl, no longer a TTyCustomImage: the picture and the
  image-list reference live in an image the control keeps to itself (never shown, never
  parented), and every property of TTyImage's is the control's own with the same name, type,
  default and meaning (Picture, Stretch, Proportional, Center, Transparent, StretchOutEnabled,
  StretchInEnabled, KeepOriginXWhenClipped, KeepOriginYWhenClipped, AntialiasingMode, Images,
  ImageName, ImageIndex, ImageWidth, OnPictureChanged, HasGraphic, ImageSize). The picture is
  drawn the way TTyImage draws it; the frame (border, focus ring) goes over it, so the focus
  ring shows also over a picture that fills the control. Transparent: no surface and no border,
  what lies under the control shows round the picture, and the focus ring alone is drawn.

  KEYS AND THE CLIPBOARD, as VCL's TDBImage: Ctrl+C and Ctrl+Insert copy the picture
  (CopyToClipboard), Ctrl+X and Shift+Delete cut it (CutToClipboard), Ctrl+V and Shift+Insert
  paste one (PasteFromClipboard); Delete clears it (VCL has no key for that: Delete here does
  what Cut does without the clipboard); Enter, or a double click, loads a picture AutoDisplay
  left unloaded (LoadPicture). Cmd stands for Ctrl on macOS. A cut, a paste and Delete change
  the field, so they do nothing when it cannot be changed (ReadOnly, a read-only field, AutoEdit
  off with nobody editing, a picture not loaded yet) -- asked before anything changes, as VCL's
  FDataLink.Edit is. Escape is left to the form: the picture is in the record already (below).
  The clipboard is reached through three protected virtual methods (ClipboardHasPicture,
  ReadClipboardPicture, WriteClipboardPicture), which a descendant replaces -- a test does.

  WHAT IS IN THE BLOB. A picture is stored as the graphic's own file format (PNG, BMP, JPEG...).
  By default the format's extension goes first, written the way LCL's TDBImage writes it --
  TStream.WriteAnsiString: a four-byte length and the characters -- so a blob written by either
  control reads in the other. WriteHeader False leaves the extension out; OnDBImageWrite puts the
  application's own header there instead. Reading takes the extension header when there is one
  (OnDBImageRead reads the application's header instead and names the format), and otherwise
  tells the format from the data itself: a blob written with any of these settings, or by a
  program that knows nothing of headers, reads back.

  The header is checked before it is believed: its length must be a short extension's and its
  characters an extension's, and a graphic class must exist for it. The first four bytes of a
  PNG, or of a memo's text, read as a length of hundreds of megabytes; LCL's ReadAnsiString would
  try to allocate that much before failing.

  WHAT IS AN EDIT. The picture changing outside a load -- a paste, a cut, Delete, or the program
  assigning, loading or clearing it for the user -- is the user's edit. It is written into the
  record at once, as a choice is. When the dataset cannot be edited (ReadOnly, a read-only field,
  AutoEdit off with nobody editing) the picture goes back to the field's. A cleared picture
  writes NULL. Changing Transparent re-masks the graphic, which the picture reports as a change;
  that is the program's doing, not an edit.

  AutoDisplay False leaves the picture empty after a load until LoadPicture (Enter, a double
  click, or AutoDisplay True) reads it -- for a form that shows many records and large pictures;
  meanwhile the control shows the field's DisplayLabel in brackets, as VCL's does. QuickDraw is
  published for form compatibility with LCL's TDBImage, where it has no effect either. The
  Picture is not stored in a form file: the field is where it lives. }
interface

uses
  Classes, SysUtils, Types, Controls, Graphics, ImgList, LCLType, LMessages, DB, DBCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Image,
  tyControls.DB.Common;

type
  { The two hooks take LCL's event types (DBCtrls declares them for TDBImage), so a handler
    written for TDBImage fits as it is. }
  TTyCustomDBImage = class(TTyCustomControl)
  private
    FImage: TTyCustomImage;   // the picture and the image-list reference; never shown
    FDataLink: TFieldDataLink;
    FLoading: Boolean;
    FInUserEdit: Boolean;
    FAutoDisplay: Boolean;
    FQuickDraw: Boolean;
    FWriteHeader: Boolean;
    { The picture shows the field (or the field's NULL); False after a load AutoDisplay left
      undone. LCL's PictureLoaded. }
    FPictureLoaded: Boolean;
    FOnDBImageRead: TOnDBImageRead;
    FOnDBImageWrite: TOnDBImageWrite;
    FOnPictureChanged: TNotifyEvent;
    function GetDataField: string;
    function GetDataSource: TDataSource;
    function GetField: TField;
    function GetReadOnly: Boolean;
    function GetPicture: TPicture;
    function GetStretch: Boolean;
    function GetProportional: Boolean;
    function GetCenter: Boolean;
    function GetTransparent: Boolean;
    function GetStretchOutEnabled: Boolean;
    function GetStretchInEnabled: Boolean;
    function GetKeepOriginX: Boolean;
    function GetKeepOriginY: Boolean;
    function GetAntialiasingMode: TAntialiasingMode;
    function GetImages: TCustomImageList;
    function GetImageName: string;
    function GetImageIndex: Integer;
    function GetImageWidth: Integer;
    function GetHasGraphic: Boolean;
    function GetImageSize: Integer;
    function ImageIndexIsStored: Boolean;
    procedure SetDataField(const AValue: string);
    procedure SetDataSource(AValue: TDataSource);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetAutoDisplay(AValue: Boolean);
    procedure SetPicture(AValue: TPicture);
    procedure SetStretch(AValue: Boolean);
    procedure SetProportional(AValue: Boolean);
    procedure SetCenter(AValue: Boolean);
    procedure SetTransparent(AValue: Boolean);
    procedure SetStretchOutEnabled(AValue: Boolean);
    procedure SetStretchInEnabled(AValue: Boolean);
    procedure SetKeepOriginX(AValue: Boolean);
    procedure SetKeepOriginY(AValue: Boolean);
    procedure SetAntialiasingMode(AValue: TAntialiasingMode);
    procedure SetImages(AValue: TCustomImageList);
    procedure SetImageName(const AValue: string);
    procedure SetImageIndex(AValue: Integer);
    procedure SetImageWidth(AValue: Integer);
    { The kept image's picture changed (its own Picture.OnChange). }
    procedure ImagePictureChanged;
    { Fill the picture from AStream, positioned at the start of the blob. }
    procedure ReadPicture(AStream: TStream);
    { A cut, a paste or Delete may change the picture: the field can be changed and the dataset
      is in dsEdit now. VCL asks FDataLink.Edit the same way, before anything changes. }
    function UserMayChangePicture: Boolean;
    { The image-list entry's edge at APPI: ImageWidth, else the list's width, scaled. }
    function ImageEdgeAt(APPI: Integer): Integer;
    procedure DrawPicture(P: TTyPainter; const AClient: TRect; const AStyle: TTyStyleSet;
      APPI: Integer);
    procedure DataChange(Sender: TObject);
    procedure UpdateData(Sender: TObject);
    procedure CMGetDataLink(var Message: TLMessage); message CM_GETDATALINK;
  protected
    function GetStyleTypeKey: string; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    { The picture changed outside a load: written into the record (see the unit comment). Then
      OnPictureChanged. }
    procedure DoPictureChanged; virtual;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Paint; override;
    { The keys of the unit comment, after OnKeyDown. }
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DblClick; override;
    { The focus leaving with the record in edit writes it, as VCL's CMExit does. }
    procedure DoExit; override;
    { The clipboard, as the keys reach it: is there a picture on it, put the one there into
      APicture, put APicture on it. LCL's Clipboard (Clipbrd) here. }
    function ClipboardHasPicture: Boolean; virtual;
    procedure ReadClipboardPicture(APicture: TPicture); virtual;
    procedure WriteClipboardPicture(APicture: TPicture); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Read the field into the picture, if a load has not already (AutoDisplay False). }
    procedure LoadPicture; virtual;
    { VCL's TDBImage's three: copy the picture to the clipboard (nothing when there is none);
      cut it (copy, then clear it -- an edit, so only when the field can be changed); paste the
      clipboard's picture in place of it (an edit too; nothing when the clipboard holds none). }
    procedure CopyToClipboard;
    procedure CutToClipboard;
    procedure PasteFromClipboard;
    function ExecuteAction(AAction: TBasicAction): Boolean; override;
    function UpdateAction(AAction: TBasicAction): Boolean; override;
    property Field: TField read GetField;
    property DataField: string read GetDataField write SetDataField;
    property DataSource: TDataSource read GetDataSource write SetDataSource;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default False;
    property AutoDisplay: Boolean read FAutoDisplay write SetAutoDisplay default True;
    { No effect, as in LCL; kept so a form written for TDBImage reads. }
    property QuickDraw: Boolean read FQuickDraw write FQuickDraw default True;
    { Put the graphic's extension in front of the data (LCL's format). }
    property WriteHeader: Boolean read FWriteHeader write FWriteHeader default True;
    property PictureLoaded: Boolean read FPictureLoaded;
    { The application reads its own header from the stream and names the graphic's format
      (an extension, e.g. 'png'); a name no graphic class answers to leaves the format to be
      told from the data that follows. }
    property OnDBImageRead: TOnDBImageRead read FOnDBImageRead write FOnDBImageRead;
    { The application writes its own header in place of the extension; the graphic follows. }
    property OnDBImageWrite: TOnDBImageWrite read FOnDBImageWrite write FOnDBImageWrite;
    { A tab stop, as VCL's TDBImage. }
    property TabStop default True;
    { --- TTyImage's, with its names, defaults and meanings (tyControls.Image) --- }
    property HasGraphic: Boolean read GetHasGraphic;
    property ImageSize: Integer read GetImageSize;
    property Picture: TPicture read GetPicture write SetPicture stored False;
    property Stretch: Boolean read GetStretch write SetStretch default False;
    property Proportional: Boolean read GetProportional write SetProportional default False;
    property Center: Boolean read GetCenter write SetCenter default False;
    { As TTyImage's; set from code it is not an edit of the picture. }
    property Transparent: Boolean read GetTransparent write SetTransparent default False;
    property StretchOutEnabled: Boolean read GetStretchOutEnabled write SetStretchOutEnabled
      default True;
    property StretchInEnabled: Boolean read GetStretchInEnabled write SetStretchInEnabled
      default True;
    property KeepOriginXWhenClipped: Boolean read GetKeepOriginX write SetKeepOriginX
      default False;
    property KeepOriginYWhenClipped: Boolean read GetKeepOriginY write SetKeepOriginY
      default False;
    property AntialiasingMode: TAntialiasingMode read GetAntialiasingMode
      write SetAntialiasingMode default amDontCare;
    property Images: TCustomImageList read GetImages write SetImages;
    property ImageName: string read GetImageName write SetImageName;
    property ImageIndex: Integer read GetImageIndex write SetImageIndex
      stored ImageIndexIsStored default -1;
    property ImageWidth: Integer read GetImageWidth write SetImageWidth default 0;
    property OnPictureChanged: TNotifyEvent read FOnPictureChanged write FOnPictureChanged;
  end;

  { TTyDBImage publishes TTyCustomDBImage's properties; everything lives in TTyCustomDBImage. }
  TTyDBImage = class(TTyCustomDBImage)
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
    property OnPictureChanged;
    property Align;
    property Anchors;
    property AutoDisplay;
    property DataField;
    property DataSource;
    property QuickDraw;
    property ReadOnly;
    property WriteHeader;
    property OnDBImageRead;
    property OnDBImageWrite;
  end;

implementation

uses
  Clipbrd, BGRABitmap, BGRABitmapTypes,
  tyControls.StyleModel, tyControls.ImageDraw;

const
  { Longer than any graphic file extension; a "length" past it is the data, not a header. }
  CMaxExtLength = 16;

type
  { The image the control keeps: TTyImage's picture, flags and image-list reference, never
    parented. It tells the control when its picture changes. }
  TKeptImage = class(TTyCustomImage)
  private
    FHost: TTyCustomDBImage;
  protected
    procedure DoPictureChanged; override;
  end;

procedure TKeptImage.DoPictureChanged;
begin
  inherited DoPictureChanged;
  if FHost <> nil then FHost.ImagePictureChanged;
end;

{ The extension header LCL's TDBImage writes (TStream.WriteAnsiString), if AStream holds one at
  its position: AStream is left after it. Otherwise '' and AStream is where it was. }
function ReadExtHeader(AStream: TStream): string;
var
  start: Int64;
  len: LongInt;
  i: Integer;
begin
  Result := '';
  start := AStream.Position;
  len := 0;
  if AStream.Size - start > SizeOf(len) then
  begin
    AStream.ReadBuffer(len, SizeOf(len));
    if (len >= 1) and (len <= CMaxExtLength) and (len <= AStream.Size - AStream.Position) then
    begin
      SetLength(Result, len);
      AStream.ReadBuffer(Result[1], len);
      for i := 1 to len do
        if not (Result[i] in ['a'..'z', 'A'..'Z', '0'..'9']) then
        begin
          Result := '';
          Break;
        end;
      if (Result <> '') and (GetGraphicClassForFileExtension(Result) = nil) then Result := '';
    end;
  end;
  if Result = '' then AStream.Position := start;
end;

{ ====================================================================== TTyCustomDBImage == }

constructor TTyCustomDBImage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csReplicatable] - [csAcceptsControls, csSetCaption];
  FImage := TKeptImage.Create(nil);
  TKeptImage(FImage).FHost := Self;
  TabStop := True;
  FAutoDisplay := True;
  FQuickDraw := True;
  FWriteHeader := True;
  FDataLink := TFieldDataLink.Create;
  FDataLink.Control := Self;
  FDataLink.OnDataChange := @DataChange;
  FDataLink.OnUpdateData := @UpdateData;
  SetInitialBounds(0, 0, 90, 90);   // TTyImage's drop size
end;

destructor TTyCustomDBImage.Destroy;
begin
  FDataLink.OnDataChange := nil;
  FDataLink.OnUpdateData := nil;
  FreeAndNil(FDataLink);
  TKeptImage(FImage).FHost := nil;
  FreeAndNil(FImage);
  inherited Destroy;
end;

function TTyCustomDBImage.GetStyleTypeKey: string;
begin
  Result := 'TyDBImage';
end;

function TTyCustomDBImage.GetDataField: string;
begin
  Result := FDataLink.FieldName;
end;

function TTyCustomDBImage.GetDataSource: TDataSource;
begin
  Result := FDataLink.DataSource;
end;

function TTyCustomDBImage.GetField: TField;
begin
  Result := FDataLink.Field;
end;

function TTyCustomDBImage.GetReadOnly: Boolean;
begin
  Result := FDataLink.ReadOnly;
end;

procedure TTyCustomDBImage.SetDataField(const AValue: string);
begin
  FDataLink.FieldName := AValue;
end;

procedure TTyCustomDBImage.SetDataSource(AValue: TDataSource);
begin
  ChangeDataSource(Self, FDataLink, AValue);
end;

procedure TTyCustomDBImage.SetReadOnly(AValue: Boolean);
begin
  FDataLink.ReadOnly := AValue;
end;

procedure TTyCustomDBImage.SetAutoDisplay(AValue: Boolean);
begin
  if FAutoDisplay = AValue then Exit;
  FAutoDisplay := AValue;
  if FAutoDisplay then LoadPicture;
end;

{ ---- TTyImage's properties, kept by FImage ---------------------------------------------- }

function TTyCustomDBImage.GetPicture: TPicture;
begin
  Result := FImage.Picture;
end;

procedure TTyCustomDBImage.SetPicture(AValue: TPicture);
begin
  FImage.Picture := AValue;   // its OnChange: ImagePictureChanged
end;

function TTyCustomDBImage.GetStretch: Boolean;
begin
  Result := FImage.Stretch;
end;

procedure TTyCustomDBImage.SetStretch(AValue: Boolean);
begin
  FImage.Stretch := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetProportional: Boolean;
begin
  Result := FImage.Proportional;
end;

procedure TTyCustomDBImage.SetProportional(AValue: Boolean);
begin
  FImage.Proportional := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetCenter: Boolean;
begin
  Result := FImage.Center;
end;

procedure TTyCustomDBImage.SetCenter(AValue: Boolean);
begin
  FImage.Center := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetTransparent: Boolean;
begin
  Result := FImage.Transparent;
end;

{ The image pushes Transparent into the graphic's mask, and the graphic reports that as a change
  of the picture. }
procedure TTyCustomDBImage.SetTransparent(AValue: Boolean);
var
  was: Boolean;
begin
  was := FLoading;
  FLoading := True;
  try
    FImage.Transparent := AValue;
  finally
    FLoading := was;
  end;
  Invalidate;
end;

function TTyCustomDBImage.GetStretchOutEnabled: Boolean;
begin
  Result := FImage.StretchOutEnabled;
end;

procedure TTyCustomDBImage.SetStretchOutEnabled(AValue: Boolean);
begin
  FImage.StretchOutEnabled := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetStretchInEnabled: Boolean;
begin
  Result := FImage.StretchInEnabled;
end;

procedure TTyCustomDBImage.SetStretchInEnabled(AValue: Boolean);
begin
  FImage.StretchInEnabled := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetKeepOriginX: Boolean;
begin
  Result := FImage.KeepOriginXWhenClipped;
end;

procedure TTyCustomDBImage.SetKeepOriginX(AValue: Boolean);
begin
  FImage.KeepOriginXWhenClipped := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetKeepOriginY: Boolean;
begin
  Result := FImage.KeepOriginYWhenClipped;
end;

procedure TTyCustomDBImage.SetKeepOriginY(AValue: Boolean);
begin
  FImage.KeepOriginYWhenClipped := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetAntialiasingMode: TAntialiasingMode;
begin
  Result := FImage.AntialiasingMode;
end;

procedure TTyCustomDBImage.SetAntialiasingMode(AValue: TAntialiasingMode);
begin
  FImage.AntialiasingMode := AValue;
  Invalidate;
end;

function TTyCustomDBImage.GetImages: TCustomImageList;
begin
  Result := FImage.Images;
end;

procedure TTyCustomDBImage.SetImages(AValue: TCustomImageList);
begin
  if FImage.Images = AValue then Exit;
  { FImage holds its own free notification on the list; this control needs one too, to show
    the list going away. }
  if FImage.Images <> nil then FImage.Images.RemoveFreeNotification(Self);
  FImage.Images := AValue;
  if AValue <> nil then AValue.FreeNotification(Self);
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

function TTyCustomDBImage.GetImageName: string;
begin
  Result := FImage.ImageName;
end;

procedure TTyCustomDBImage.SetImageName(const AValue: string);
begin
  FImage.ImageName := AValue;
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

function TTyCustomDBImage.GetImageIndex: Integer;
begin
  Result := FImage.ImageIndex;
end;

procedure TTyCustomDBImage.SetImageIndex(AValue: Integer);
begin
  FImage.ImageIndex := AValue;
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

{ TTyImage's rule: the name is the durable state; the index streams only when no name holds
  the choice. }
function TTyCustomDBImage.ImageIndexIsStored: Boolean;
begin
  Result := (FImage.ImageName = '') and (FImage.ImageIndex >= 0);
end;

function TTyCustomDBImage.GetImageWidth: Integer;
begin
  Result := FImage.ImageWidth;
end;

procedure TTyCustomDBImage.SetImageWidth(AValue: Integer);
begin
  FImage.ImageWidth := AValue;
  InvalidatePreferredSize;
  if AutoSize then AdjustSize;
  Invalidate;
end;

function TTyCustomDBImage.GetHasGraphic: Boolean;
begin
  Result := FImage.HasGraphic;
end;

function TTyCustomDBImage.GetImageSize: Integer;
begin
  Result := ImageEdgeAt(Font.PixelsPerInch);
end;

function TTyCustomDBImage.ImageEdgeAt(APPI: Integer): Integer;
begin
  if FImage.Images = nil then Exit(0);
  if APPI <= 0 then APPI := 96;
  if FImage.ImageWidth > 0 then
    Result := FImage.ImageWidth
  else
    Result := FImage.Images.Width;
  Result := MulDiv(Result, APPI, 96);
  if Result < 1 then Result := 1;
end;

procedure TTyCustomDBImage.ImagePictureChanged;
begin
  if AutoSize then
  begin
    InvalidatePreferredSize;
    AdjustSize;
  end;
  Invalidate;
  DoPictureChanged;
  if Assigned(FOnPictureChanged) then FOnPictureChanged(Self);
end;

procedure TTyCustomDBImage.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
begin
  { TTyImage's: the picture's own size, else the image-list entry's square at this PPI; with
    nothing to show, 0 x 0 (LCL keeps the bounds). }
  PreferredWidth := 0;
  PreferredHeight := 0;
  if (Picture.Graphic <> nil) and not Picture.Graphic.Empty then
  begin
    PreferredWidth := Picture.Width;
    PreferredHeight := Picture.Height;
  end
  else if (FImage.Images <> nil) and (FImage.ImageIndex >= 0)
    and (FImage.ImageIndex < TyImageCount(FImage.Images)) then
  begin
    PreferredWidth := ImageEdgeAt(Font.PixelsPerInch);
    PreferredHeight := PreferredWidth;
  end;
end;

{ ---- the data ---------------------------------------------------------------------------- }

procedure TTyCustomDBImage.ReadPicture(AStream: TStream);
var
  ext: string;
  gc: TGraphicClass;
  g: TGraphic;
  dataPos: Int64;
begin
  ext := '';
  if Assigned(FOnDBImageRead) then
    FOnDBImageRead(Self, AStream, ext)
  else
    ext := ReadExtHeader(AStream);
  gc := nil;
  if ext <> '' then gc := GetGraphicClassForFileExtension(ext);
  dataPos := AStream.Position;
  if gc <> nil then
  begin
    g := gc.Create;
    try
      try
        g.LoadFromStream(AStream);
        Picture.Assign(g);
        Exit;
      except
        on Exception do
          AStream.Position := dataPos;   // the header named the wrong format: ask the data
      end;
    finally
      g.Free;
    end;
  end;
  try
    Picture.LoadFromStream(AStream);
  except
    on Exception do
      Picture.Clear;   // not a picture this program can read
  end;
end;

procedure TTyCustomDBImage.LoadPicture;
var
  f: TField;
  s: TStream;
  was: Boolean;
begin
  if FPictureLoaded then Exit;
  was := FLoading;
  FLoading := True;
  try
    f := FDataLink.Field;
    if (f is TBlobField) and not f.IsNull then
    begin
      s := f.DataSet.CreateBlobStream(f, bmRead);
      try
        if (s = nil) or (s.Size = 0) then
          Picture.Clear
        else
          ReadPicture(s);
      finally
        s.Free;
      end;
    end
    else
      Picture.Clear;
    FPictureLoaded := True;
  finally
    FLoading := was;
  end;
  Invalidate;   // the '(label)' stand-in goes, also when the picture stayed empty
end;

procedure TTyCustomDBImage.DataChange(Sender: TObject);
var
  was: Boolean;
begin
  if FInUserEdit then Exit;   // the dataset entering dsEdit for the user's picture: keep it
  FPictureLoaded := False;
  if FAutoDisplay then
    LoadPicture
  else
  begin
    was := FLoading;
    FLoading := True;
    try
      Picture.Clear;
    finally
      FLoading := was;
    end;
    Invalidate;
  end;
end;

procedure TTyCustomDBImage.UpdateData(Sender: TObject);
var
  f: TField;
  s: TStream;
  ext: string;
  p: Integer;
begin
  f := FDataLink.Field;
  if (Picture.Graphic = nil) or Picture.Graphic.Empty then
  begin
    f.Clear;
    Exit;
  end;
  ext := Picture.Graphic.GetFileExtensions;   // e.g. 'jpg;jpeg;jpe;jfif': the first one
  p := Pos(';', ext);
  if p > 0 then ext := Copy(ext, 1, p - 1);
  s := f.DataSet.CreateBlobStream(f, bmWrite);
  try
    if Assigned(FOnDBImageWrite) then
      FOnDBImageWrite(Self, s, ext)
    else if FWriteHeader then
      s.WriteAnsiString(ext);
    Picture.Graphic.SaveToStream(s);
  finally
    s.Free;
  end;
end;

procedure TTyCustomDBImage.DoPictureChanged;
begin
  if FLoading or FInUserEdit or (FDataLink = nil) or (FDataLink.Field = nil)
    or (csLoading in ComponentState) or (csDestroying in ComponentState) then Exit;
  if not (FDataLink.Field is TBlobField) then
  begin
    FDataLink.Reset;   // a picture has nowhere to go in this field: show the field again
    Exit;
  end;
  FPictureLoaded := True;   // the picture is the user's now, and what the record will hold
  TyDBChoiceChanged(FDataLink, FInUserEdit);
end;

function TTyCustomDBImage.UserMayChangePicture: Boolean;
begin
  if (FDataLink.Field = nil) or not (FDataLink.Field is TBlobField) then
    Exit(FDataLink.Field = nil);   // unbound: the picture is the program's to change
  { A picture not loaded yet (AutoDisplay off) is not the field's: nothing replaces it. }
  Result := FPictureLoaded and TyDBEditAllowed(FDataLink, FInUserEdit);
end;

procedure TTyCustomDBImage.CMGetDataLink(var Message: TLMessage);
begin
  Message.Result := PtrUInt(FDataLink);
end;

procedure TTyCustomDBImage.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if Operation <> opRemove then Exit;
  if (FDataLink <> nil) and (AComponent = DataSource) then
    DataSource := nil;
  { FImage forgets the list itself (its own notification); here it is only shown. }
  if (FImage <> nil) and (AComponent is TCustomImageList) then
    Invalidate;
end;

function TTyCustomDBImage.ExecuteAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited ExecuteAction(AAction)
    or ((FDataLink <> nil) and FDataLink.ExecuteAction(AAction));
end;

function TTyCustomDBImage.UpdateAction(AAction: TBasicAction): Boolean;
begin
  Result := inherited UpdateAction(AAction)
    or ((FDataLink <> nil) and FDataLink.UpdateAction(AAction));
end;

{ ---- the clipboard and the keys ---------------------------------------------------------- }

function TTyCustomDBImage.ClipboardHasPicture: Boolean;
begin
  Result := Clipboard.HasPictureFormat;
end;

procedure TTyCustomDBImage.ReadClipboardPicture(APicture: TPicture);
begin
  APicture.Assign(Clipboard);
end;

procedure TTyCustomDBImage.WriteClipboardPicture(APicture: TPicture);
begin
  Clipboard.Assign(APicture);
end;

procedure TTyCustomDBImage.CopyToClipboard;
begin
  if (Picture.Graphic <> nil) and not Picture.Graphic.Empty then
    WriteClipboardPicture(Picture);
end;

procedure TTyCustomDBImage.CutToClipboard;
begin
  if (Picture.Graphic = nil) or Picture.Graphic.Empty then Exit;
  if not UserMayChangePicture then Exit;
  CopyToClipboard;
  Picture.Clear;   // an edit: DoPictureChanged writes NULL
end;

procedure TTyCustomDBImage.PasteFromClipboard;
var
  pic: TPicture;
begin
  if not ClipboardHasPicture then Exit;
  pic := TPicture.Create;
  try
    ReadClipboardPicture(pic);
    if (pic.Graphic = nil) or pic.Graphic.Empty then Exit;
    if not UserMayChangePicture then Exit;
    Picture.Assign(pic);   // an edit: DoPictureChanged writes it
  finally
    pic.Free;
  end;
end;

procedure TTyCustomDBImage.KeyDown(var Key: Word; Shift: TShiftState);
var
  handled: Boolean;
begin
  inherited KeyDown(Key, Shift);   // OnKeyDown first; it may take the key
  if Key = 0 then Exit;
  handled := True;
  if Shift = [ssModifier] then
    case Key of
      VK_C, VK_INSERT: CopyToClipboard;
      VK_X: CutToClipboard;
      VK_V: PasteFromClipboard;
    else
      handled := False;
    end
  else if Shift = [ssShift] then
    case Key of
      VK_INSERT: PasteFromClipboard;
      VK_DELETE: CutToClipboard;
    else
      handled := False;
    end
  else if Shift = [] then
    case Key of
      VK_DELETE:
        if (Picture.Graphic <> nil) and not Picture.Graphic.Empty and UserMayChangePicture then
          Picture.Clear;
      VK_RETURN:
        if FPictureLoaded then handled := False   // nothing to load: Enter is the form's
        else LoadPicture;
    else
      handled := False;
    end
  else
    handled := False;
  if handled then Key := 0;
end;

procedure TTyCustomDBImage.DblClick;
begin
  LoadPicture;
  inherited DblClick;
end;

procedure TTyCustomDBImage.DoExit;
begin
  inherited DoExit;
  if (FDataLink <> nil) and FDataLink.Editing and not (csDestroying in ComponentState) then
    FDataLink.UpdateRecord;
end;

{ ---- painting ---------------------------------------------------------------------------- }

{ TTyImage's picture drawing (tyControls.Image, RenderTo): the picture wins over the image
  list; the fit is decided in layout pixels and mapped onto the layer's device pixels. }
procedure TTyCustomDBImage.DrawPicture(P: TTyPainter; const AClient: TRect;
  const AStyle: TTyStyleSet; APPI: Integer);
var
  FitR: TRect;
  src, scaled: TBGRABitmap;
  tmp: TBitmap;
  cw, ch: Integer;
  hasPic: Boolean;
  pic: TPicture;
begin
  pic := FImage.Picture;
  hasPic := (pic.Graphic <> nil) and not pic.Graphic.Empty
    and (pic.Width > 0) and (pic.Height > 0);
  if not (hasPic or FImage.HasGraphic) then Exit;
  cw := AClient.Right - AClient.Left;
  ch := AClient.Bottom - AClient.Top;
  src := nil;
  tmp := nil;
  try
    if hasPic then
    begin
      tmp := TBitmap.Create;
      tmp.Assign(pic.Graphic);
      src := TBGRABitmap.Create(tmp);
    end
    else
      src := TyRenderImageScaled(P, FImage.Images, FImage.ImageIndex, ImageEdgeAt(APPI),
        False, AStyle.TextColor);
    if (src = nil) or (src.Width <= 0) or (src.Height <= 0) then Exit;
    if hasPic then
      FitR := TyImageFitRect(src.Width, src.Height, cw, ch,
        FImage.Stretch, FImage.Proportional, FImage.Center,
        FImage.StretchInEnabled, FImage.StretchOutEnabled,
        FImage.KeepOriginXWhenClipped, FImage.KeepOriginYWhenClipped)
    else
      FitR := TyImageFitRect(src.Width div P.DeviceScale, src.Height div P.DeviceScale, cw, ch,
        FImage.Stretch, FImage.Proportional, FImage.Center,
        FImage.StretchInEnabled, FImage.StretchOutEnabled,
        FImage.KeepOriginXWhenClipped, FImage.KeepOriginYWhenClipped);
    if (FitR.Right <= FitR.Left) or (FitR.Bottom <= FitR.Top) then Exit;
    OffsetRect(FitR, AClient.Left, AClient.Top);
    FitR := P.Dev(FitR);
    if ((FitR.Right - FitR.Left) = src.Width) and ((FitR.Bottom - FitR.Top) = src.Height) then
      P.Bitmap.PutImage(FitR.Left, FitR.Top, src, dmDrawWithTransparency)
    else if FImage.AntialiasingMode = amOn then
    begin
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
      P.Bitmap.StretchPutImage(FitR, src, dmDrawWithTransparency);
  finally
    src.Free;
    tmp.Free;
  end;
end;

procedure TTyCustomDBImage.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, SUnder, SOver: TTyStyleSet;
  R: TRect;
  lbl: string;
begin
  P := TTyPainter.Create;
  try
    R := Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    { Under the picture: what lies under the control and the surface (Transparent: no surface);
      over it: the border (Transparent: none) and the focus ring, so the ring shows also over a
      picture that fills the control. }
    SUnder := S;
    SUnder.Present := SUnder.Present - [tpOutline];
    SUnder.BorderWidth := 0;
    SOver := S;
    SOver.Present := SOver.Present - [tpBackground, tpShadow];
    if FImage.Transparent then
    begin
      SUnder.Present := SUnder.Present - [tpBackground, tpShadow];
      SOver.BorderWidth := 0;
    end;
    DrawFrame(P, R, SUnder);
    DrawPicture(P, R, S, APPI);
    if TyFrameHasChrome(SOver) then
      TyDrawFrameChrome(Self, P, R, SOver);
    { AutoDisplay left the field unloaded: VCL's '(label)' stand-in. In the designer an image
      with nothing to show is named in it, so it can be found. }
    if not FPictureLoaded and ((FDataLink.Field <> nil) or (csDesigning in ComponentState)) then
    begin
      if FDataLink.Field <> nil then lbl := FDataLink.Field.DisplayLabel else lbl := Name;
      P.DrawText(R, '(' + lbl + ')', S.FontName, S.FontSize, S.FontWeight, S.TextColor,
        taCenter, tlCenter, True);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyCustomDBImage.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

initialization
  TyTryRegisterTypeKeyParent('TyDBImage', 'TyImage');

finalization
  TyUnregisterTypeKeyParent('TyDBImage');

end.
