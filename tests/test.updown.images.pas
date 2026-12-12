unit test.updown.images;
{$mode objfpc}{$H+}

{ #484: TTyUpDown's halves show a picture of the program's (Images + UpImageName /
  UpImageIndex + DownImageName / DownImageIndex) instead of the built-in arrows -- VCL
  TSpinButton's UpGlyph / DownGlyph. Rendered offscreen through RenderTo. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, ImgList, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.UpDown;

type
  TUpDownImagesTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FOwner: TComponent;
    FUd: TTyUpDown;
    FList: TTyVirtualImageList;
    procedure Build;
    { Pixels of the magenta test picture in the top half and the bottom half. }
    procedure CountMagenta(out ATop, ABottom: Integer);
    function AnyMagentaTone(out AFaded: Boolean): Boolean;
  protected
    procedure TearDown; override;
  published
    procedure TestNoPictureKeepsTheArrows;
    procedure TestTheUpPictureIsDrawnOnTheUpHalf;
    procedure TestTheDownPictureIsDrawnOnTheDownHalf;
    procedure TestOneListServesBothHalves;
    procedure TestAFreedListIsDroppedByBoth;
    procedure TestTheNamesStream;
    procedure TestADisabledPictureIsFaded;
  end;

implementation

type
  TUdX = class(TTyUpDown)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect);
  end;

  THolder = class(TComponent)
  public
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
  end;

procedure TUdX.Render(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

procedure THolder.GetChildren(Proc: TGetChildProc; Root: TComponent);
var
  i: Integer;
begin
  for i := 0 to ComponentCount - 1 do Proc(Components[i]);
end;

const
  cCss =
    'TyButton, TyUpDown { background: #FFFFFF; color: #000000; border-color: #808080; ' +
      'border-width: 1px; border-radius: 0px; }';

{ TUpDownImagesTest }

procedure TUpDownImagesTest.Build;
var
  coll: TTyImageCollection;
  m: TBGRABitmap;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cCss);
  FOwner := TComponent.Create(nil);
  coll := TTyImageCollection.Create(FOwner);
  m := TBGRABitmap.Create(32, 32, BGRA(255, 0, 255));
  try
    coll.AddBitmap('plus', m);
    coll.AddBitmap('minus', m);
  finally
    m.Free;
  end;
  FList := TTyVirtualImageList.Create(FOwner);
  FList.Collection := coll;
  FList.Names.Add('plus');
  FList.Names.Add('minus');
  FUd := TUdX.Create(FOwner);
  FUd.Controller := FCtl;
  FUd.SetBounds(0, 0, 24, 48);
end;

procedure TUpDownImagesTest.TearDown;
begin
  FreeAndNil(FOwner);
  FreeAndNil(FCtl);
  FUd := nil;
  FList := nil;
end;

procedure TUpDownImagesTest.CountMagenta(out ATop, ABottom: Integer);
var
  bmp: TBitmap;
  px: TBGRABitmap;
  x, y: Integer;
  c: TBGRAPixel;
begin
  ATop := 0;
  ABottom := 0;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(FUd.Width, FUd.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, FUd.Width, FUd.Height);
    TUdX(FUd).Render(bmp.Canvas, Rect(0, 0, FUd.Width, FUd.Height));
    px := TBGRABitmap.Create(bmp);
    try
      for y := 0 to px.Height - 1 do
        for x := 0 to px.Width - 1 do
        begin
          c := px.GetPixel(x, y);
          if (c.red > 200) and (c.green < 60) and (c.blue > 200) then
            if y < px.Height div 2 then Inc(ATop) else Inc(ABottom);
        end;
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
end;

{ Whether the picture shows at all (any magenta-ish pixel), and whether its strongest pixel is
  paler than the picture's own magenta. }
function TUpDownImagesTest.AnyMagentaTone(out AFaded: Boolean): Boolean;
var
  bmp: TBitmap;
  px: TBGRABitmap;
  x, y, best: Integer;
  c: TBGRAPixel;
begin
  Result := False;
  best := 255;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(FUd.Width, FUd.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, FUd.Width, FUd.Height);
    TUdX(FUd).Render(bmp.Canvas, Rect(0, 0, FUd.Width, FUd.Height));
    px := TBGRABitmap.Create(bmp);
    try
      for y := 0 to px.Height div 2 - 1 do
        for x := 0 to px.Width - 1 do
        begin
          c := px.GetPixel(x, y);
          if (c.red > 200) and (c.blue > 200) and (c.green < 230) then
          begin
            Result := True;
            if c.green < best then best := c.green;
          end;
        end;
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
  AFaded := best > 60;
end;

procedure TUpDownImagesTest.TestNoPictureKeepsTheArrows;
var
  t, b: Integer;
  pi: PPropInfo;
begin
  Build;
  pi := GetPropInfo(FUd, 'UpImageIndex');
  AssertNotNull('UpImageIndex is published', pi);
  AssertEquals('UpImageIndex: declared default = the constructor''s', pi^.Default, GetOrdProp(FUd, pi));
  pi := GetPropInfo(FUd, 'DownImageIndex');
  AssertNotNull('DownImageIndex is published', pi);
  AssertEquals('DownImageIndex: declared default = the constructor''s', pi^.Default, GetOrdProp(FUd, pi));
  AssertNotNull('Images is published', GetPropInfo(FUd, 'Images'));
  AssertNotNull('UpImageName is published', GetPropInfo(FUd, 'UpImageName'));
  AssertNotNull('DownImageName is published', GetPropInfo(FUd, 'DownImageName'));
  FUd.Images := FList;
  CountMagenta(t, b);
  AssertEquals('a list alone puts no picture on either half', 0, t + b);
end;

procedure TUpDownImagesTest.TestTheUpPictureIsDrawnOnTheUpHalf;
var
  t, b: Integer;
begin
  Build;
  FUd.Images := FList;
  FUd.UpImageName := 'plus';
  CountMagenta(t, b);
  AssertTrue(Format('the up half shows its picture (%d px)', [t]), t > 20);
  AssertEquals('the down half keeps its arrow', 0, b);
end;

procedure TUpDownImagesTest.TestTheDownPictureIsDrawnOnTheDownHalf;
var
  t, b: Integer;
begin
  Build;
  FUd.Images := FList;
  FUd.DownImageIndex := 1;
  AssertEquals('the index becomes the name', 'minus', FUd.DownImageName);
  CountMagenta(t, b);
  AssertTrue(Format('the down half shows its picture (%d px)', [b]), b > 20);
  AssertEquals('the up half keeps its arrow', 0, t);
  FUd.Orientation := udoHorizontal;
  FUd.SetBounds(0, 0, 48, 24);
  CountMagenta(t, b);
  AssertTrue('horizontal: still drawn', t + b > 20);
end;

procedure TUpDownImagesTest.TestOneListServesBothHalves;
begin
  Build;
  FUd.UpImageIndex := 0;
  FUd.DownImageIndex := 1;
  AssertEquals('no list yet: the up index is kept', 0, FUd.UpImageIndex);
  FUd.Images := FList;
  AssertEquals('the list arrives: the up name', 'plus', FUd.UpImageName);
  AssertEquals('and the down one', 'minus', FUd.DownImageName);
  AssertFalse('a name: the index is not written', IsStoredProp(FUd, 'UpImageIndex'));
  FList.Names.Exchange(0, 1);
  AssertEquals('reordered: the name stays and the index follows', 1, FUd.UpImageIndex);
end;

procedure TUpDownImagesTest.TestAFreedListIsDroppedByBoth;
var
  t, b: Integer;
begin
  Build;
  FUd.Images := FList;
  FUd.UpImageName := 'plus';
  FUd.DownImageName := 'minus';
  FreeAndNil(FList);
  AssertTrue('the list gone', FUd.Images = nil);
  CountMagenta(t, b);
  AssertEquals('both halves back to their arrows', 0, t + b);
end;

procedure TUpDownImagesTest.TestTheNamesStream;
var
  src, dst: THolder;
  ms: TMemoryStream;
  txt: TStringStream;
  u, r: TTyUpDown;
begin
  src := THolder.Create(nil);
  dst := THolder.Create(nil);
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    src.Name := 'H';
    dst.Name := 'H';
    u := TTyUpDown.Create(src);
    u.Name := 'U';
    u.UpImageName := 'plus';
    u.DownImageName := 'minus';
    ms.WriteComponent(src);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    AssertTrue('UpImageName written: ' + txt.DataString, Pos('UpImageName = ''plus''', txt.DataString) > 0);
    AssertEquals('no index beside the name', 0, Pos('UpImageIndex', txt.DataString));
    ms.Position := 0;
    ms.ReadComponent(dst);
    r := dst.FindComponent('U') as TTyUpDown;
    AssertEquals('read back', 'plus', r.UpImageName);
    AssertEquals('both', 'minus', r.DownImageName);
  finally
    txt.Free;
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

procedure TUpDownImagesTest.TestADisabledPictureIsFaded;
var
  faded: Boolean;
begin
  Build;
  FUd.Images := FList;
  FUd.UpImageName := 'plus';
  AssertTrue('enabled: shown', AnyMagentaTone(faded));
  AssertFalse('in its own colour', faded);
  FUd.Enabled := False;
  AssertTrue('disabled: still shown', AnyMagentaTone(faded));
  AssertTrue('but faded', faded);
end;

initialization
  RegisterClass(TTyUpDown);
  RegisterTest(TUpDownImagesTest);

end.
