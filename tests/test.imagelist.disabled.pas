unit test.imagelist.disabled;
{$mode objfpc}{$H+}

{ #421: how a disabled host draws the images of a TTyVirtualImageList -- the list's
  DisabledOpacity, DisabledGrayscale and DisabledSuffix (VCL TVirtualImageList's three), and
  every draw path of tyControls.ImageDraw going through the list's RenderDisabledIndex. }

interface

uses
  Classes, SysUtils, Graphics, Controls, ImgList,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.GlyphButtons, tyControls.Menu, tyControls.TabSet, tyControls.ComboBoxEx;

type
  TVirtualImageListDisabledLookTest = class(TTestCase)
  published
    procedure TestTheDefaultsAreTheOldFade;
    procedure TestDisabledOpacityIsTheListsOwn;
    procedure TestDisabledGrayscaleGreysTheImage;
    procedure TestAPairedPictureIsDrawnAsItIs;
    procedure TestTheDisabledNameNamesThePair;
    procedure TestAnEmptySuffixTurnsPairingOff;
    procedure TestAPictureInTheHostsInkIsNotFadedAgain;
    procedure TestEveryDrawHelperUsesTheListsLook;
    procedure TestTheListsOwnDrawUsesIt;
    procedure TestADisabledGlyphButtonDrawsTheListsLook;
    procedure TestChangingTheLookTellsTheHosts;
    procedure TestTheSettingsStream;
    procedure TestADisabledMenuRowUsesItsPair;
    procedure TestADisabledTabUsesItsPair;
    procedure TestADisabledComboUsesItsPair;
  end;

implementation

const
  { A colour with a hue, so grey is told from it: luma (299*200 + 587*40 + 114*40) / 1000 = 88. }
  RED: TBGRAPixel = (blue: 40; green: 40; red: 200; alpha: 255);
  BLUE: TBGRAPixel = (blue: 220; green: 0; red: 0; alpha: 255);
  RED_LUMA = 88;

type
  TMenuImageProbe = class(TTyMenuView);
  TTabImageProbe = class(TTyTabSet);
  TComboImageProbe = class(TTyComboBoxEx);

  TLinkCounter = class
    Calls: Integer;
    procedure Hear(Sender: TObject);
  end;

  TPeekButton = class(TTyGlyphButton)
  public
    procedure Render(ACanvas: TCanvas; W, H: Integer);
  end;

procedure TLinkCounter.Hear(Sender: TObject);
begin
  Inc(Calls);
end;

procedure TPeekButton.Render(ACanvas: TCanvas; W, H: Integer);
begin
  RenderTo(ACanvas, Rect(0, 0, W, H), 96);
end;

{ A list over a collection of solid squares: one AColor square per name of ANames, and, for
  each name of APairs, a BLUE square under that name -- the pairs are in the collection only,
  not in Names. }
function MakeList(const ANames: array of string; AColor: TBGRAPixel;
  const APairs: array of string): TTyVirtualImageList;
var
  coll: TTyImageCollection;
  m, b: TBGRABitmap;
  i: Integer;
begin
  coll := TTyImageCollection.Create(nil);
  m := TBGRABitmap.Create(32, 32, AColor);
  b := TBGRABitmap.Create(32, 32, BLUE);
  try
    for i := 0 to High(ANames) do coll.AddBitmap(ANames[i], m);
    for i := 0 to High(APairs) do coll.AddBitmap(APairs[i], b);
  finally
    b.Free;
    m.Free;
  end;
  Result := TTyVirtualImageList.Create(nil);
  Result.Collection := coll;
  for i := 0 to High(ANames) do Result.Names.Add(ANames[i]);
end;

procedure FreeList(AList: TTyVirtualImageList);
begin
  if AList = nil then Exit;
  AList.Collection.Free;
  AList.Free;
end;

function Centre(ABmp: TBGRABitmap): TBGRAPixel;
begin
  Result := ABmp.GetPixel(ABmp.Width div 2, ABmp.Height div 2);
end;

procedure TVirtualImageListDisabledLookTest.TestTheDefaultsAreTheOldFade;
var
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
  p: TBGRAPixel;
begin
  list := MakeList(['sq'], RED, []);
  bmp := nil;
  try
    AssertFalse('DisabledGrayscale is off', list.DisabledGrayscale);
    AssertEquals('DisabledOpacity is the library''s fade', TyGhostedAlpha, list.DisabledOpacity);
    AssertEquals('DisabledSuffix pairs nothing', '', list.DisabledSuffix);
    bmp := list.RenderDisabledIndex(0, 16);
    AssertNotNull('drawn', bmp);
    p := Centre(bmp);
    AssertEquals('faded to the alpha every disabled image always had', TyGhostedAlpha, p.alpha);
    AssertEquals('in its own colour', 200, p.red);
    AssertEquals('in its own colour (green)', 40, p.green);
  finally
    bmp.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestDisabledOpacityIsTheListsOwn;
var
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
begin
  list := MakeList(['sq'], RED, []);
  bmp := nil;
  try
    list.DisabledOpacity := 200;
    bmp := list.RenderDisabledIndex(0, 16);
    AssertEquals('the list''s opacity', 200, Centre(bmp).alpha);
    FreeAndNil(bmp);
    list.DisabledOpacity := 255;
    bmp := list.RenderDisabledIndex(0, 16);
    AssertEquals('255 leaves the alpha alone', 255, Centre(bmp).alpha);
  finally
    bmp.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestDisabledGrayscaleGreysTheImage;
var
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
  p: TBGRAPixel;
begin
  list := MakeList(['sq'], RED, []);
  bmp := nil;
  try
    list.DisabledGrayscale := True;
    bmp := list.RenderDisabledIndex(0, 16);
    p := Centre(bmp);
    AssertEquals('grey: red is the luma', RED_LUMA, p.red);
    AssertEquals('grey: green is the luma', RED_LUMA, p.green);
    AssertEquals('grey: blue is the luma', RED_LUMA, p.blue);
    AssertEquals('and still faded', TyGhostedAlpha, p.alpha);
    FreeAndNil(bmp);
    { The enabled picture is not touched: the cache the list draws from keeps its colour. }
    bmp := list.RenderIndex(0, 16);
    AssertEquals('the enabled image keeps its red', 200, Centre(bmp).red);
  finally
    bmp.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestAPairedPictureIsDrawnAsItIs;
var
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
  p: TBGRAPixel;
begin
  list := MakeList(['sq', 'other'], RED, ['sq_Disabled']);
  bmp := nil;
  try
    list.DisabledSuffix := '_Disabled';
    list.DisabledGrayscale := True;   // and still not greyed: the pair is the disabled art
    AssertEquals('the pair is not in Names', 2, list.Names.Count);
    bmp := list.RenderDisabledIndex(0, 16);
    p := Centre(bmp);
    AssertEquals('the pair is drawn: blue', 220, p.blue);
    AssertEquals('not the item: no red', 0, p.red);
    AssertEquals('not faded again', 255, p.alpha);
    FreeAndNil(bmp);
    bmp := list.RenderDisabledIndex(1, 16);
    p := Centre(bmp);
    AssertEquals('an item without a pair is greyed', RED_LUMA, p.blue);
    AssertEquals('and faded', TyGhostedAlpha, p.alpha);
  finally
    bmp.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestTheDisabledNameNamesThePair;
var
  list: TTyVirtualImageList;
begin
  list := MakeList(['sq', 'other'], RED, ['sq_Disabled', 'other_off']);
  try
    AssertEquals('no suffix (the default), no pair', '', list.DisabledNameOf(0));
    list.DisabledSuffix := '_Disabled';
    AssertEquals('sq has its pair', 'sq_Disabled', list.DisabledNameOf(0));
    AssertEquals('other has none under that suffix', '', list.DisabledNameOf(1));
    AssertEquals('out of range', '', list.DisabledNameOf(2));
    list.DisabledSuffix := '_off';
    AssertEquals('another suffix pairs another picture', 'other_off', list.DisabledNameOf(1));
    AssertEquals('and drops the old pair', '', list.DisabledNameOf(0));
  finally
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestAnEmptySuffixTurnsPairingOff;
var
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
begin
  list := MakeList(['sq'], RED, ['sq_Disabled']);
  bmp := nil;
  try
    list.DisabledSuffix := '_Disabled';
    AssertEquals('paired', 'sq_Disabled', list.DisabledNameOf(0));
    list.DisabledSuffix := '';
    AssertEquals('no pair', '', list.DisabledNameOf(0));
    bmp := list.RenderDisabledIndex(0, 16);
    AssertEquals('the item itself, faded', 200, Centre(bmp).red);
    AssertEquals('faded', TyGhostedAlpha, Centre(bmp).alpha);
  finally
    bmp.Free;
    FreeList(list);
  end;
end;

{ TintImages: the collection's images are masks drawn in the host's ink, and the ink of a
  disabled host is its disabled ink already -- not faded or greyed a second time. }
procedure TVirtualImageListDisabledLookTest.TestAPictureInTheHostsInkIsNotFadedAgain;
var
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
  p: TBGRAPixel;
begin
  list := MakeList(['sq'], RED, []);
  bmp := nil;
  try
    list.TintImages := True;
    list.DisabledGrayscale := True;
    bmp := list.RenderDisabledIndex(0, 16, TyRGB(0, 160, 0));
    p := Centre(bmp);
    AssertEquals('in the ink', 160, p.green);
    AssertEquals('in the ink (no red)', 0, p.red);
    AssertEquals('not faded', 255, p.alpha);
    FreeAndNil(bmp);
    { Without an ink (an LCL host) the mask is black and is faded. }
    bmp := list.RenderDisabledIndex(0, 16);
    AssertEquals('no ink: faded', TyGhostedAlpha, Centre(bmp).alpha);
  finally
    bmp.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestEveryDrawHelperUsesTheListsLook;
var
  list: TTyVirtualImageList;
  bmp, layer: TBGRABitmap;
  can: TBitmap;
  got: TBGRABitmap;
  p: TBGRAPixel;
begin
  list := MakeList(['sq'], RED, []);
  bmp := nil;
  layer := nil;
  can := nil;
  got := nil;
  try
    list.DisabledGrayscale := True;
    list.DisabledOpacity := 255;
    { TyRenderImage }
    bmp := TyRenderImage(list, 0, 16, 96, True);
    p := Centre(bmp);
    AssertEquals('TyRenderImage: grey', RED_LUMA, p.red);
    AssertEquals('TyRenderImage: grey (blue)', RED_LUMA, p.blue);
    { TyBlitImage and TyPutImage, into a layer }
    layer := TBGRABitmap.Create(40, 40, BGRABlack);
    TyBlitImage(layer, list, 0, 4, 4, 16, 96, True);
    p := layer.GetPixel(12, 12);
    AssertEquals('TyBlitImage: grey', RED_LUMA, p.red);
    AssertEquals('TyBlitImage: grey (green)', RED_LUMA, p.green);
    layer.Fill(BGRABlack);
    AssertTrue('TyPutImage draws our list in the layer', TyPutImage(layer, list, 0, 4, 4, 16, True));
    p := layer.GetPixel(12, 12);
    AssertEquals('TyPutImage: grey', RED_LUMA, p.red);
    AssertEquals('TyPutImage: grey (blue)', RED_LUMA, p.blue);
    { TyDrawImage, onto a canvas }
    can := TBitmap.Create;
    can.PixelFormat := pf32bit;
    can.SetSize(40, 40);
    can.Canvas.Brush.Color := clBlack;
    can.Canvas.FillRect(0, 0, 40, 40);
    TyDrawImage(can.Canvas, list, 0, 4, 4, 16, 96, True);
    got := TBGRABitmap.Create(can);
    p := got.GetPixel(12, 12);
    AssertTrue(Format('TyDrawImage: grey (%d,%d,%d)', [p.red, p.green, p.blue]),
      (Abs(p.red - RED_LUMA) <= 2) and (Abs(p.green - RED_LUMA) <= 2) and (Abs(p.blue - RED_LUMA) <= 2));
    { Not ghosted, the image keeps its colour. }
    FreeAndNil(bmp);
    bmp := TyRenderImage(list, 0, 16, 96, False);
    AssertEquals('enabled: red', 200, Centre(bmp).red);
  finally
    got.Free;
    can.Free;
    layer.Free;
    bmp.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestTheListsOwnDrawUsesIt;
var
  list: TTyVirtualImageList;
  can: TBitmap;
  got: TBGRABitmap;
  p: TBGRAPixel;
begin
  list := MakeList(['sq'], RED, ['sq_Disabled']);
  can := TBitmap.Create;
  got := nil;
  try
    list.DisabledSuffix := '_Disabled';
    can.PixelFormat := pf32bit;
    can.SetSize(40, 40);
    can.Canvas.Brush.Color := clBlack;
    can.Canvas.FillRect(0, 0, 40, 40);
    list.Draw(can.Canvas, 4, 4, 0, False);   // LCL's signature: AEnabled = False
    got := TBGRABitmap.Create(can);
    p := got.GetPixel(10, 10);
    AssertTrue(Format('Draw(Enabled = False) draws the pair (%d,%d,%d)', [p.red, p.green, p.blue]),
      (p.blue > 200) and (p.red < 20));
  finally
    got.Free;
    can.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestADisabledGlyphButtonDrawsTheListsLook;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TPeekButton;
  can: TBitmap;
  img: TBGRABitmap;
  x, y, grey, red: Integer;
  p: TBGRAPixel;
begin
  ctl := TTyStyleController.Create(nil);
  list := MakeList(['sq'], RED, []);
  b := TPeekButton.Create(nil);
  can := TBitmap.Create;
  img := nil;
  try
    ctl.LoadThemeCss('TyButton { background: #000000; color: #00FF00; border-width: 0px; ' +
      'padding: 4px; font-size: 12px; } TyButton:disabled { color: #00FF00; opacity: 1; }');
    list.DisabledGrayscale := True;
    list.DisabledOpacity := 255;
    b.Controller := ctl;
    b.Font.PixelsPerInch := 96;
    b.ShowCaption := False;
    b.GlyphSize := 16;
    b.SetBounds(0, 0, 40, 28);
    b.Images := list;
    b.ImageName := 'sq';
    b.Enabled := False;
    can.PixelFormat := pf32bit;
    can.SetSize(40, 28);
    can.Canvas.Brush.Color := clBlack;
    can.Canvas.FillRect(0, 0, 40, 28);
    b.Render(can.Canvas, 40, 28);
    img := TBGRABitmap.Create(can);
    grey := 0;
    red := 0;
    for y := 0 to img.Height - 1 do
      for x := 0 to img.Width - 1 do
      begin
        p := img.GetPixel(x, y);
        { Grey: the three channels one value, and not the black ground. The value itself is
          what a canvas read back gives (TBGRABitmap.Create(TBitmap) has its own view of the
          alpha); the exact luma is pinned on the helpers above. }
        if (p.red > 40) and (Abs(p.red - p.green) <= 3) and (Abs(p.green - p.blue) <= 3) then
          Inc(grey);
        if (p.red > p.green + 40) then Inc(red);
      end;
    p := img.GetPixel(20, 14);
    AssertTrue(Format('the disabled button draws the grey square (%d px; centre %d,%d,%d)',
      [grey, p.red, p.green, p.blue]), grey >= 200);
    AssertEquals('and no red', 0, red);
  finally
    img.Free;
    can.Free;
    b.Free;
    FreeList(list);
    ctl.Free;
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestChangingTheLookTellsTheHosts;
var
  list: TTyVirtualImageList;
  link: TChangeLink;
  counter: TLinkCounter;
  n: Integer;
begin
  list := MakeList(['sq'], RED, []);
  link := TChangeLink.Create;
  counter := TLinkCounter.Create;
  try
    link.OnChange := @counter.Hear;
    list.RegisterChanges(link);
    n := counter.Calls;
    list.DisabledGrayscale := True;
    AssertTrue('DisabledGrayscale tells the hosts', counter.Calls > n);
    n := counter.Calls;
    list.DisabledOpacity := 50;
    AssertTrue('DisabledOpacity tells the hosts', counter.Calls > n);
    n := counter.Calls;
    list.DisabledSuffix := '_x';
    AssertTrue('DisabledSuffix tells the hosts', counter.Calls > n);
    n := counter.Calls;
    list.DisabledSuffix := '_x';
    AssertEquals('the same value tells nobody', n, counter.Calls);
    list.UnRegisterChanges(link);
  finally
    counter.Free;
    link.Free;
    FreeList(list);
  end;
end;

function StreamToText(AComp: TComponent): string;
var
  ms: TMemoryStream;
  ss: TStringStream;
begin
  ms := TMemoryStream.Create;
  ss := TStringStream.Create('');
  try
    ms.WriteComponent(AComp);
    ms.Position := 0;
    ObjectBinaryToText(ms, ss);
    Result := ss.DataString;
  finally
    ss.Free;
    ms.Free;
  end;
end;

procedure ReadFromText(const AText: string; AComp: TComponent);
var
  ms: TMemoryStream;
  ss: TStringStream;
begin
  ss := TStringStream.Create(AText);
  ms := TMemoryStream.Create;
  try
    ObjectTextToBinary(ss, ms);
    ms.Position := 0;
    ms.ReadComponent(AComp);
  finally
    ms.Free;
    ss.Free;
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestTheSettingsStream;
var
  a, b: TTyVirtualImageList;
  txt: string;
begin
  a := TTyVirtualImageList.Create(nil);
  b := TTyVirtualImageList.Create(nil);
  try
    txt := StreamToText(a);
    AssertEquals('defaults write nothing: grayscale', 0, Pos('DisabledGrayscale', txt));
    AssertEquals('defaults write nothing: opacity', 0, Pos('DisabledOpacity', txt));
    AssertEquals('defaults write nothing: suffix', 0, Pos('DisabledSuffix', txt));
    a.DisabledGrayscale := True;
    a.DisabledOpacity := 200;
    a.DisabledSuffix := '_off';
    txt := StreamToText(a);
    AssertTrue('the suffix is written: ' + txt, Pos('DisabledSuffix = ''_off''', txt) > 0);
    ReadFromText(txt, b);
    AssertTrue('grayscale read back', b.DisabledGrayscale);
    AssertEquals('opacity read back', 200, b.DisabledOpacity);
    AssertEquals('the suffix read back', '_off', b.DisabledSuffix);
  finally
    b.Free;
    a.Free;
  end;
end;

function HasPair(ACanvas: TBitmap): Boolean;
var
  img: TBGRABitmap;
  x, y, pixels: Integer;
  p: TBGRAPixel;
begin
  img := TBGRABitmap.Create(ACanvas);
  try
    pixels := 0;
    for y := 0 to img.Height - 1 do
      for x := 0 to img.Width - 1 do
      begin
        p := img.GetPixel(x, y);
        if (p.blue > p.red + 60) and (p.blue > p.green + 60) then Inc(pixels);
      end;
    Result := pixels >= 16;
  finally
    img.Free;
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestADisabledMenuRowUsesItsPair;
var
  list: TTyVirtualImageList;
  menu: TMenuImageProbe;
  rows: TTyMenuRowArray;
  can: TBitmap;
begin
  list := MakeList(['sq'], RED, ['sq_off']);
  menu := TMenuImageProbe.Create(nil);
  can := TBitmap.Create;
  try
    list.DisabledSuffix := '_off';
    menu.Images := list;
    SetLength(rows, 1);
    rows[0].Kind := mrkItem;
    rows[0].Enabled := False;
    rows[0].GlyphVisible := True;
    rows[0].ImageIndex := 0;
    menu.SetRows(rows);
    can.SetSize(200, menu.MeasureHeight(96));
    menu.RenderTo(can.Canvas, Rect(0, 0, can.Width, can.Height), 96);
    AssertTrue('disabled menu artwork', HasPair(can));
  finally
    can.Free;
    menu.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestADisabledTabUsesItsPair;
var
  list: TTyVirtualImageList;
  tabs: TTabImageProbe;
  can: TBitmap;
begin
  list := MakeList(['sq'], RED, ['sq_off']);
  tabs := TTabImageProbe.Create(nil);
  can := TBitmap.Create;
  try
    list.DisabledSuffix := '_off';
    tabs.SetBounds(0, 0, 200, 36);
    tabs.Images := list;
    tabs.TabItems.Add.ImageIndex := 0;
    tabs.Enabled := False;
    can.SetSize(200, 36);
    tabs.RenderTo(can.Canvas, Rect(0, 0, 200, 36), 96);
    AssertTrue('disabled tab artwork', HasPair(can));
  finally
    can.Free;
    tabs.Free;
    FreeList(list);
  end;
end;

procedure TVirtualImageListDisabledLookTest.TestADisabledComboUsesItsPair;
var
  list: TTyVirtualImageList;
  combo: TComboImageProbe;
  can: TBitmap;
begin
  list := MakeList(['sq'], RED, ['sq_off']);
  combo := TComboImageProbe.Create(nil);
  can := TBitmap.Create;
  try
    list.DisabledSuffix := '_off';
    combo.SetBounds(0, 0, 200, 32);
    combo.Images := list;
    combo.ItemsEx.Add.ImageIndex := 0;
    combo.ItemIndex := 0;
    combo.Enabled := False;
    can.SetSize(200, 32);
    combo.RenderTo(can.Canvas, Rect(0, 0, 200, 32), 96);
    AssertTrue('disabled field artwork', HasPair(can));
  finally
    can.Free;
    combo.Free;
    FreeList(list);
  end;
end;

initialization
  RegisterTest(TVirtualImageListDisabledLookTest);
end.
