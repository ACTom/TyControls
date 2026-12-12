unit test.db.imagekeys;
{$mode objfpc}{$H+}

{ #466: the data-aware image takes the focus, has keys and the clipboard, as VCL's TDBImage.

  * it is a windowed control and a tab stop; a fresh one writes no TabStop;
  * Ctrl+C / Ctrl+Insert copy, Ctrl+X / Shift+Delete cut, Ctrl+V / Shift+Insert paste,
    Delete clears, Enter and a double click load a picture AutoDisplay left unloaded;
  * a cut, a paste and Delete are edits: written into the record at once, and refused -- before
    anything changes, the clipboard included -- when the field cannot be changed;
  * the focus ring: the base theme gives the image one in every built-in theme, and it is drawn
    over the picture, also over one that fills the control; Transparent draws no surface and no
    border.

  The clipboard is the probe's (TProbeDBImage overrides the three clipboard methods): a test
  never touches the system's. Keys go to KeyDown, as the widgetset sends them; the focus a ring
  is drawn for is the probe's ForceFocused (a test cannot give a window the real focus on a
  hidden desktop). }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, DB, DBCtrls,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.BuiltinThemes,
  dbfixtures, tyControls.DB.Image;

type
  TProbeDBImage = class(TTyDBImage)
  protected
    function ClipboardHasPicture: Boolean; override;
    procedure ReadClipboardPicture(APicture: TPicture); override;
    procedure WriteClipboardPicture(APicture: TPicture); override;
  public
    Clip: TPicture;
    ClipReads, ClipWrites: Integer;
    ForceFocused: Boolean;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function CurrentStates: TTyStateSet; override;
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

  TDBImageKeysTest = class(TTestCase)
  private
    FForm: TForm;
    FFix: TDbFixture;
    FImg: TProbeDBImage;
    FTheme: TTyStyleController;
    FSwallow: Boolean;
    procedure Key(AKey: Word; AShift: TShiftState = []);
    function KeyLeft(AKey: Word; AShift: TShiftState = []): Word;
    procedure Bind;
    function FieldSignature: string;
    procedure PutOnClipboard(AW, AH: Integer; ASeed: Byte);
    procedure AssertBrowsing(const AWhen: string);
    procedure SwallowKeys(Sender: TObject; var AKey: Word; AShift: TShiftState);
    { The image rendered on a fuchsia sentinel under ACss (a theme of its own). }
    function Render(const ACss: string; AW, AH: Integer): TBGRABitmap;
    function Count(ABmp: TBGRABitmap; R, G, B: Byte): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestIsAWindowedTabStop;
    procedure TestAFreshImageWritesNoTabStop;
    procedure TestCtrlCCopiesThePicture;
    procedure TestCtrlInsertCopiesToo;
    procedure TestCopyWithNoPictureLeavesTheClipboard;
    procedure TestCtrlVPastesAndWritesIt;
    procedure TestShiftInsertPastesToo;
    procedure TestPasteWithNothingOnTheClipboardDoesNothing;
    procedure TestCtrlXCutsAndWritesNull;
    procedure TestShiftDeleteCutsToo;
    procedure TestDeleteClearsWithoutTheClipboard;
    procedure TestReadOnlyRefusesPasteCutAndDelete;
    procedure TestAutoEditOffRefusesThem;
    procedure TestNoEditIntoAPictureNotLoaded;
    procedure TestEnterLoadsAPictureNotLoaded;
    procedure TestEnterOnALoadedPictureIsTheForms;
    procedure TestDoubleClickLoads;
    procedure TestOnKeyDownComesFirst;
    procedure TestTheMethodsWorkFromCode;
    procedure TestUnboundImageTakesAPaste;
    procedure TestEveryBuiltInThemeGivesItAFocusRing;
    procedure TestTheFocusRingIsDrawnOverAFillingPicture;
    procedure TestNoRingWithoutTheFocus;
    procedure TestTransparentDrawsNoSurfaceAndNoBorder;
  end;

implementation

uses
  FPImage, FPWritePNG, test.db.edits, test.db.image;

type
  TInputAccess = class(TWinControl);

{ ================================================================== TProbeDBImage ===== }

constructor TProbeDBImage.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Clip := TPicture.Create;
end;

destructor TProbeDBImage.Destroy;
begin
  FreeAndNil(Clip);
  inherited Destroy;
end;

function TProbeDBImage.ClipboardHasPicture: Boolean;
begin
  Result := (Clip.Graphic <> nil) and not Clip.Graphic.Empty;
end;

procedure TProbeDBImage.ReadClipboardPicture(APicture: TPicture);
begin
  Inc(ClipReads);
  APicture.Assign(Clip);
end;

procedure TProbeDBImage.WriteClipboardPicture(APicture: TPicture);
begin
  Inc(ClipWrites);
  Clip.Assign(APicture);
end;

function TProbeDBImage.CurrentStates: TTyStateSet;
begin
  Result := inherited CurrentStates;
  if ForceFocused then
    Result := Result - [tysNormal] + [tysFocused];
end;

procedure TProbeDBImage.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

{ =============================================================== TDBImageKeysTest ===== }

procedure TDBImageKeysTest.SetUp;
begin
  NeedDBWidgetSet;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FFix := NewDbFixture(nil);
  FImg := TProbeDBImage.Create(FForm);
  FImg.Parent := FForm;
  FImg.SetBounds(8, 8, 120, 90);
end;

procedure TDBImageKeysTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FFix);
  FreeAndNil(FTheme);
end;

procedure TDBImageKeysTest.Bind;
begin
  FImg.DataSource := FFix.Src;
  FImg.DataField := 'Pic';
end;

procedure TDBImageKeysTest.Key(AKey: Word; AShift: TShiftState);
begin
  KeyLeft(AKey, AShift);
end;

function TDBImageKeysTest.KeyLeft(AKey: Word; AShift: TShiftState): Word;
begin
  Result := AKey;
  TInputAccess(FImg).KeyDown(Result, AShift);
end;

function TDBImageKeysTest.FieldSignature: string;
var
  f: TField;
  ms: TMemoryStream;
  pic: TPicture;
  len: LongInt;
begin
  f := FFix.DS.FieldByName('Pic');
  if f.IsNull then Exit('');
  ms := TMemoryStream.Create;
  pic := TPicture.Create;
  try
    TBlobField(f).SaveToStream(ms);
    ms.Position := 0;
    len := 0;
    ms.ReadBuffer(len, SizeOf(len));
    if (len >= 1) and (len <= 16) then ms.Position := SizeOf(len) + len else ms.Position := 0;
    pic.LoadFromStream(ms);
    Result := Signature(pic);
  finally
    pic.Free;
    ms.Free;
  end;
end;

procedure TDBImageKeysTest.PutOnClipboard(AW, AH: Integer; ASeed: Byte);
var
  b: TBytes;
  ms: TMemoryStream;
begin
  b := PatternPng(AW, AH, ASeed);
  ms := TMemoryStream.Create;
  try
    ms.WriteBuffer(b[0], Length(b));
    ms.Position := 0;
    FImg.Clip.LoadFromStream(ms);
  finally
    ms.Free;
  end;
end;

procedure TDBImageKeysTest.AssertBrowsing(const AWhen: string);
begin
  AssertTrue(AWhen + ': the dataset stays in dsBrowse', FFix.DS.State = dsBrowse);
end;

procedure TDBImageKeysTest.SwallowKeys(Sender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if FSwallow then AKey := 0;
end;

function TDBImageKeysTest.Render(const ACss: string; AW, AH: Integer): TBGRABitmap;
var
  bmp: TBitmap;
begin
  FreeAndNil(FTheme);
  FTheme := TTyStyleController.Create(nil);
  FTheme.LoadThemeCss(ACss);
  FImg.Controller := FTheme;
  FImg.Font.PixelsPerInch := 96;
  FImg.SetBounds(FImg.Left, FImg.Top, AW, AH);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AW, AH);
    bmp.Canvas.Brush.Color := clFuchsia;
    bmp.Canvas.FillRect(0, 0, AW, AH);
    FImg.Render(bmp.Canvas, Rect(0, 0, AW, AH), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function TDBImageKeysTest.Count(ABmp: TBGRABitmap; R, G, B: Byte): Integer;
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  Result := 0;
  for y := 0 to ABmp.Height - 1 do
    for x := 0 to ABmp.Width - 1 do
    begin
      p := ABmp.GetPixel(x, y);
      if (Abs(p.red - R) <= 8) and (Abs(p.green - G) <= 8) and (Abs(p.blue - B) <= 8) then
        Inc(Result);
    end;
end;

{ ------------------------------------------------------------------ focus ------------ }

procedure TDBImageKeysTest.TestIsAWindowedTabStop;
var
  i: TTyDBImage;
begin
  i := TTyDBImage.Create(nil);
  try
    AssertTrue('a windowed control: it can take the focus', TObject(i) is TWinControl);
    AssertTrue('a tab stop, as VCL''s TDBImage', i.TabStop);
  finally
    i.Free;
  end;
end;

procedure TDBImageKeysTest.TestAFreshImageWritesNoTabStop;
var
  i: TTyDBImage;
  bin, txt: TMemoryStream;
  s: string;
begin
  i := TTyDBImage.Create(nil);
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(i);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(s, PChar(txt.Memory), txt.Size);
    AssertEquals('TabStop is the default', 0, Pos('TabStop', s));
    AssertEquals('nothing of the picture', 0, Pos('Picture', s));
  finally
    txt.Free;
    bin.Free;
    i.Free;
  end;
end;

{ ------------------------------------------------------------------ copy ------------- }

procedure TDBImageKeysTest.TestCtrlCCopiesThePicture;
begin
  Bind;
  AssertEquals('taken', 0, KeyLeft(VK_C, [ssModifier]));
  AssertEquals('row 1''s picture on the clipboard', Signature(FImg.Picture), Signature(FImg.Clip));
  AssertTrue('a picture', Signature(FImg.Clip) <> '');
  AssertBrowsing('a copy');
end;

procedure TDBImageKeysTest.TestCtrlInsertCopiesToo;
begin
  Bind;
  Key(VK_INSERT, [ssModifier]);
  AssertEquals('copied', 1, FImg.ClipWrites);
  AssertEquals(Signature(FImg.Picture), Signature(FImg.Clip));
end;

procedure TDBImageKeysTest.TestCopyWithNoPictureLeavesTheClipboard;
begin
  Bind;
  FFix.DS.RecNo := 3;   // every field NULL
  PutOnClipboard(2, 2, 9);
  Key(VK_C, [ssModifier]);
  AssertEquals('nothing written', 0, FImg.ClipWrites);
  AssertEquals('what was there stays', PatternSignature(2, 2, 9), Signature(FImg.Clip));
end;

{ ------------------------------------------------------------------ paste ------------ }

procedure TDBImageKeysTest.TestCtrlVPastesAndWritesIt;
begin
  Bind;
  PutOnClipboard(3, 2, 40);
  AssertEquals('taken', 0, KeyLeft(VK_V, [ssModifier]));
  AssertEquals('shown', PatternSignature(3, 2, 40), Signature(FImg.Picture));
  AssertTrue('an edit', FFix.DS.State = dsEdit);
  AssertEquals('in the record already', PatternSignature(3, 2, 40), FieldSignature);
end;

procedure TDBImageKeysTest.TestShiftInsertPastesToo;
begin
  Bind;
  PutOnClipboard(2, 3, 60);
  Key(VK_INSERT, [ssShift]);
  AssertEquals('pasted', PatternSignature(2, 3, 60), FieldSignature);
end;

procedure TDBImageKeysTest.TestPasteWithNothingOnTheClipboardDoesNothing;
var
  before: string;
begin
  Bind;
  before := Signature(FImg.Picture);
  Key(VK_V, [ssModifier]);
  AssertEquals('the picture stays', before, Signature(FImg.Picture));
  AssertBrowsing('an empty clipboard');
end;

{ ------------------------------------------------------------------ cut and delete ---- }

procedure TDBImageKeysTest.TestCtrlXCutsAndWritesNull;
var
  before: string;
begin
  Bind;
  before := Signature(FImg.Picture);
  AssertEquals('taken', 0, KeyLeft(VK_X, [ssModifier]));
  AssertEquals('on the clipboard', before, Signature(FImg.Clip));
  AssertEquals('gone from the control', '', Signature(FImg.Picture));
  AssertTrue('an edit', FFix.DS.State = dsEdit);
  AssertTrue('NULL in the record', FFix.DS.FieldByName('Pic').IsNull);
end;

procedure TDBImageKeysTest.TestShiftDeleteCutsToo;
var
  before: string;
begin
  Bind;
  before := Signature(FImg.Picture);
  Key(VK_DELETE, [ssShift]);
  AssertEquals('on the clipboard', before, Signature(FImg.Clip));
  AssertTrue('NULL in the record', FFix.DS.FieldByName('Pic').IsNull);
end;

procedure TDBImageKeysTest.TestDeleteClearsWithoutTheClipboard;
begin
  Bind;
  PutOnClipboard(2, 2, 9);
  AssertEquals('taken', 0, KeyLeft(VK_DELETE));
  AssertTrue('NULL in the record', FFix.DS.FieldByName('Pic').IsNull);
  AssertEquals('the clipboard not written', 0, FImg.ClipWrites);
  AssertEquals('and still what it was', PatternSignature(2, 2, 9), Signature(FImg.Clip));
end;

{ ------------------------------------------------------------------ refused ---------- }

procedure TDBImageKeysTest.TestReadOnlyRefusesPasteCutAndDelete;
var
  before: string;
begin
  Bind;
  FImg.ReadOnly := True;
  before := FieldSignature;
  PutOnClipboard(3, 3, 77);
  Key(VK_V, [ssModifier]);
  Key(VK_X, [ssModifier]);
  Key(VK_DELETE);
  AssertBrowsing('read-only');
  AssertEquals('the field as it was', before, FieldSignature);
  AssertEquals('the picture as it was', before, Signature(FImg.Picture));
  AssertEquals('a refused cut copies nothing either', PatternSignature(3, 3, 77),
    Signature(FImg.Clip));
  Key(VK_C, [ssModifier]);
  AssertEquals('copying works read-only', before, Signature(FImg.Clip));
end;

procedure TDBImageKeysTest.TestAutoEditOffRefusesThem;
var
  before: string;
begin
  Bind;
  FFix.Src.AutoEdit := False;
  before := FieldSignature;
  PutOnClipboard(3, 3, 77);
  Key(VK_V, [ssModifier]);
  Key(VK_DELETE);
  AssertBrowsing('AutoEdit off');
  AssertEquals('the field as it was', before, FieldSignature);
  FFix.DS.Edit;   // someone else began the edit: now it goes in
  Key(VK_V, [ssModifier]);
  AssertEquals('pasted into the edit', PatternSignature(3, 3, 77), FieldSignature);
end;

procedure TDBImageKeysTest.TestNoEditIntoAPictureNotLoaded;
begin
  FImg.AutoDisplay := False;
  Bind;
  PutOnClipboard(3, 3, 77);
  Key(VK_V, [ssModifier]);
  Key(VK_DELETE);
  AssertBrowsing('not loaded');
  AssertFalse('still not loaded', FImg.PictureLoaded);
  AssertTrue('the field kept its picture', FieldSignature <> '');
end;

{ ------------------------------------------------------------------ loading ---------- }

procedure TDBImageKeysTest.TestEnterLoadsAPictureNotLoaded;
begin
  FImg.AutoDisplay := False;
  Bind;
  AssertFalse('not loaded', FImg.PictureLoaded);
  AssertEquals('Enter taken', 0, KeyLeft(VK_RETURN));
  AssertTrue('loaded', FImg.PictureLoaded);
  AssertEquals('row 1''s picture', FieldSignature, Signature(FImg.Picture));
  AssertBrowsing('a load');
end;

procedure TDBImageKeysTest.TestEnterOnALoadedPictureIsTheForms;
begin
  Bind;
  AssertEquals('left for the form (a default button)', VK_RETURN, KeyLeft(VK_RETURN));
end;

procedure TDBImageKeysTest.TestDoubleClickLoads;
begin
  FImg.AutoDisplay := False;
  Bind;
  TInputAccess(FImg).DblClick;
  AssertTrue('loaded', FImg.PictureLoaded);
  AssertEquals(FieldSignature, Signature(FImg.Picture));
end;

procedure TDBImageKeysTest.TestOnKeyDownComesFirst;
begin
  Bind;
  FImg.OnKeyDown := @SwallowKeys;
  FSwallow := True;
  Key(VK_C, [ssModifier]);
  AssertEquals('the handler took the key', 0, FImg.ClipWrites);
end;

procedure TDBImageKeysTest.TestTheMethodsWorkFromCode;
begin
  Bind;
  FImg.CopyToClipboard;
  AssertEquals('copied', Signature(FImg.Picture), Signature(FImg.Clip));
  PutOnClipboard(2, 2, 15);
  FImg.PasteFromClipboard;
  AssertEquals('pasted', PatternSignature(2, 2, 15), FieldSignature);
  FImg.CutToClipboard;
  AssertTrue('cut', FFix.DS.FieldByName('Pic').IsNull);
  AssertEquals('cut onto the clipboard', PatternSignature(2, 2, 15), Signature(FImg.Clip));
end;

procedure TDBImageKeysTest.TestUnboundImageTakesAPaste;
begin
  PutOnClipboard(2, 2, 15);
  Key(VK_V, [ssModifier]);
  AssertEquals('a plain picture holder', PatternSignature(2, 2, 15), Signature(FImg.Picture));
end;

{ ------------------------------------------------------------------ look ------------- }

procedure TDBImageKeysTest.TestEveryBuiltInThemeGivesItAFocusRing;
var
  c: TTyStyleController;
  names: TStringArray;
  i, m: Integer;
  s: TTyStyleSet;
begin
  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  c := TTyStyleController.Create(nil);
  try
    for i := 0 to High(names) do
      for m := 0 to 1 do
      begin
        c.ThemeName := names[i];
        if m = 0 then c.Mode := 'light' else c.Mode := 'dark';
        s := c.Model.ResolveStyle('TyDBImage', '', [tysFocused]);
        AssertTrue(names[i] + '/' + c.Mode + ': a focus ring',
          (tpOutline in s.Present) and (s.OutlineWidth > 0));
        s := c.Model.ResolveStyle('TyDBImage', '', [tysNormal]);
        AssertFalse(names[i] + '/' + c.Mode + ': none at rest',
          (tpOutline in s.Present) and (s.OutlineWidth > 0));
      end;
  finally
    c.Free;
  end;
end;

const
  CLook = 'TyDBImage { background: #000000; border-width: 0px; border-radius: 0px; } '
    + 'TyDBImage:focus { outline: 2px #FF0000; } ';

procedure TDBImageKeysTest.TestTheFocusRingIsDrawnOverAFillingPicture;
var
  bmp: TBGRABitmap;
begin
  PutOnClipboard(4, 4, 0);
  FImg.Picture.Assign(FImg.Clip);   // unbound: a plain picture
  FImg.Stretch := True;             // it fills the control
  FImg.ForceFocused := True;
  bmp := Render(CLook, 40, 30);
  try
    AssertTrue('the ring shows over the picture', Count(bmp, 255, 0, 0) > 40);
  finally
    bmp.Free;
  end;
end;

procedure TDBImageKeysTest.TestNoRingWithoutTheFocus;
var
  bmp: TBGRABitmap;
begin
  bmp := Render(CLook, 40, 30);
  try
    AssertEquals('no ring', 0, Count(bmp, 255, 0, 0));
    AssertEquals('the surface everywhere', 40 * 30, Count(bmp, 0, 0, 0));
  finally
    bmp.Free;
  end;
end;

procedure TDBImageKeysTest.TestTransparentDrawsNoSurfaceAndNoBorder;
const
  CFrame = 'TyDBImage { background: #000000; border-width: 3px; border-color: #00FF00; '
    + 'border-radius: 0px; } TyDBImage:focus { outline: 2px #FF0000; } ';
var
  bmp: TBGRABitmap;
begin
  bmp := Render(CFrame, 40, 30);
  try
    AssertTrue('opaque: the surface', Count(bmp, 0, 0, 0) > 0);
    AssertTrue('opaque: the border', Count(bmp, 0, 255, 0) > 0);
  finally
    bmp.Free;
  end;
  FImg.Transparent := True;
  FImg.ForceFocused := True;
  bmp := Render(CFrame, 40, 30);
  try
    AssertEquals('transparent: no surface', 0, Count(bmp, 0, 0, 0));
    AssertEquals('transparent: no border', 0, Count(bmp, 0, 255, 0));
    AssertTrue('the focus ring still', Count(bmp, 255, 0, 0) > 0);
  finally
    bmp.Free;
  end;
end;

initialization
  RegisterTest(TDBImageKeysTest);
end.
