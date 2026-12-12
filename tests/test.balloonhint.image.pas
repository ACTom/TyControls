unit test.balloonhint.image;
{$mode objfpc}{$H+}
{ #456. TTyBalloonHint's own image (Images + ImageName / ImageIndex) and its Delay. No window
  is put up: ShowNow is overridden to record, the delay timer's tick is DelayElapsed. }
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, ImgList, Controls, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, tyControls.BalloonHint, tyControls.ImageCollection;

type
  TBalloonHintImageTest = class(TTestCase)
  private
    FColl: TTyImageCollection;
    FList: TTyVirtualImageList;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaults;
    procedure TestNoDelayShowsAtOnce;
    procedure TestDelayWaitsThenShows;
    procedure TestHideHintCancelsAWaitingBalloon;
    procedure TestASecondShowAtTakesTheNewTarget;
    procedure TestAutoHideLeavesAWaitingBalloon;
    procedure TestImageNameIsTheKey;
    procedure TestImageIndexOfAListWithNoNames;
    procedure TestImageTakesTheListSizeAndTheDpi;
    procedure TestImageWidensTheBody;
    procedure TestImageIsDrawnInTheIconsPlace;
    procedure TestFreedListIsLetGo;
  end;

implementation

type
  TBalloonProbe = class(TTyBalloonHint)
  public
    Shown: Integer;
    LastTarget: TRect;
    procedure ShowNow(const ATargetScreen: TRect); override;
    procedure Elapse;
    procedure AutoHide;
    function Slot(APPI: Integer): Integer;
    function HasImg: Boolean;
    function BodyWidth: Integer;
    procedure Render(ACanvas: TCanvas; AW, AH: Integer; const APlacement: TTyBalloonPlacement;
      APointerH: Integer);
  end;

procedure TBalloonProbe.ShowNow(const ATargetScreen: TRect);
begin
  Inc(Shown);
  LastTarget := ATargetScreen;
end;

procedure TBalloonProbe.Elapse;
begin
  DelayElapsed;
end;

procedure TBalloonProbe.AutoHide;
begin
  AutoHideElapsed;
end;

function TBalloonProbe.Slot(APPI: Integer): Integer;
begin
  Result := IconSlotPx(APPI);
end;

function TBalloonProbe.HasImg: Boolean;
begin
  Result := HasImage;
end;

function TBalloonProbe.BodyWidth: Integer;
var
  pl: TTyBalloonPlacement;
  ptr: Integer;
begin
  pl := PlaceAt(Rect(400, 100, 480, 120), 96, 2000, 2000, ptr);
  Result := pl.Body.Right - pl.Body.Left;
end;

procedure TBalloonProbe.Render(ACanvas: TCanvas; AW, AH: Integer;
  const APlacement: TTyBalloonPlacement; APointerH: Integer);
begin
  RenderTo(ACanvas, AW, AH, 96, APlacement, APointerH);
end;

procedure AddImg(AColl: TTyImageCollection; const AName: string; AColor: TBGRAPixel);
var
  bmp: TBGRABitmap;
begin
  bmp := TBGRABitmap.Create(24, 24, AColor);
  try
    AColl.AddBitmap(AName, bmp);
  finally
    bmp.Free;
  end;
end;

procedure TBalloonHintImageTest.SetUp;
begin
  Forms.Application.Initialize;
  FColl := TTyImageCollection.Create(nil);
  AddImg(FColl, 'red', BGRA(255, 0, 0, 255));
  AddImg(FColl, 'green', BGRA(0, 255, 0, 255));
  FList := TTyVirtualImageList.Create(nil);
  FList.Collection := FColl;
  FList.Names.Text := 'red' + LineEnding + 'green';
  FList.DefaultSize := 24;
end;

procedure TBalloonHintImageTest.TearDown;
begin
  FreeAndNil(FList);
  FreeAndNil(FColl);
end;

procedure TBalloonHintImageTest.TestDefaults;
var
  b: TTyBalloonHint;
begin
  b := TTyBalloonHint.Create(nil);
  try
    AssertEquals('no delay', 0, b.Delay);
    AssertEquals('no image', -1, b.ImageIndex);
    AssertEquals('no name', '', b.ImageName);
    AssertTrue('no list', b.Images = nil);
    AssertFalse('nothing waiting', b.Pending);
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestNoDelayShowsAtOnce;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.ShowAt(Rect(1, 2, 3, 4));
    AssertEquals('shown at once', 1, b.Shown);
    AssertFalse('nothing waiting', b.Pending);
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestDelayWaitsThenShows;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.Delay := 300;
    b.ShowAt(Rect(10, 20, 30, 40));
    AssertEquals('not yet', 0, b.Shown);
    AssertTrue('waiting', b.Pending);
    b.Elapse;
    AssertEquals('shown once the delay is over', 1, b.Shown);
    AssertTrue('at the target it was given', EqualRect(Rect(10, 20, 30, 40), b.LastTarget));
    AssertFalse('no longer waiting', b.Pending);
    b.Elapse;
    AssertEquals('a stray tick shows nothing', 1, b.Shown);
    b.Delay := -5;
    AssertEquals('a negative delay is none', 0, b.Delay);
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestHideHintCancelsAWaitingBalloon;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.Delay := 300;
    b.ShowAt(Rect(10, 20, 30, 40));
    b.HideHint;
    AssertFalse('no longer waiting', b.Pending);
    b.Elapse;
    AssertEquals('never shown', 0, b.Shown);
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestASecondShowAtTakesTheNewTarget;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.Delay := 300;
    b.ShowAt(Rect(10, 20, 30, 40));
    b.ShowAt(Rect(50, 60, 70, 80));
    b.Elapse;
    AssertEquals('shown once', 1, b.Shown);
    AssertTrue('at the second target', EqualRect(Rect(50, 60, 70, 80), b.LastTarget));
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestAutoHideLeavesAWaitingBalloon;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.Delay := 300;
    b.ShowAt(Rect(10, 20, 30, 40));
    AssertTrue('waiting', b.Pending);
    // the balloon shown before comes down on its own; the one waiting is not cancelled
    b.AutoHide;
    AssertTrue('still waiting', b.Pending);
    b.Elapse;
    AssertEquals('the waiting balloon shows', 1, b.Shown);
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestImageNameIsTheKey;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.Images := FList;
    b.ImageIndex := 1;
    AssertEquals('an index becomes the name', 'green', b.ImageName);
    AssertTrue('has the image', b.HasImg);
    FList.Names.Text := 'green' + LineEnding + 'red';     // reorder
    AssertEquals('the index follows the name', 0, b.ImageIndex);
    b.ImageName := 'nope';
    AssertFalse('a name the list lacks is no image', b.HasImg);
    b.ImageName := '';
    b.ImageIndex := -1;
    AssertFalse('none', b.HasImg);
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestImageIndexOfAListWithNoNames;
var
  b: TBalloonProbe;
  il: TImageList;
  bmp: TBitmap;
begin
  b := TBalloonProbe.Create(nil);
  il := TImageList.Create(nil);
  bmp := TBitmap.Create;
  try
    il.Width := 16; il.Height := 16;
    bmp.SetSize(16, 16);
    bmp.Canvas.Brush.Color := clRed;
    bmp.Canvas.FillRect(0, 0, 16, 16);
    il.Add(bmp, nil);
    b.ImageIndex := 0;          // before the list: kept
    b.Images := il;
    AssertEquals('no names', '', b.ImageName);
    AssertEquals('index kept', 0, b.ImageIndex);
    AssertTrue('has the image', b.HasImg);
    b.ImageIndex := 5;
    AssertFalse('past the end is none', b.HasImg);
  finally
    b.Free;
    il.Free;
    bmp.Free;
  end;
end;

procedure TBalloonHintImageTest.TestImageTakesTheListSizeAndTheDpi;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    AssertEquals('no icon, no slot', 0, b.Slot(96));
    b.Icon := biInfo;
    AssertEquals('the built-in icon', 16, b.Slot(96));
    b.Images := FList;
    b.ImageName := 'red';
    AssertEquals('the list''s size', 24, b.Slot(96));
    AssertEquals('scaled', 36, b.Slot(144));
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestImageWidensTheBody;
var
  b: TBalloonProbe;
  w0, w1: Integer;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.Title := 'Title';
    b.Description := 'Some text';
    w0 := b.BodyWidth;
    b.Images := FList;
    b.ImageName := 'red';
    w1 := b.BodyWidth;
    AssertEquals('the slot and its gap', 24 + 6, w1 - w0);
  finally
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestImageIsDrawnInTheIconsPlace;
var
  b: TBalloonProbe;
  bmp: TBitmap;
  img: TBGRABitmap;
  pl: TTyBalloonPlacement;
  px: TBGRAPixel;
begin
  b := TBalloonProbe.Create(nil);
  bmp := TBitmap.Create;
  img := nil;
  try
    b.Title := 'Title';
    b.Description := 'Some text';
    b.Icon := biError;
    b.Images := FList;
    b.ImageName := 'green';
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(200, 80);
    bmp.Canvas.Brush.Color := clBlack;
    bmp.Canvas.FillRect(0, 0, 200, 80);
    pl.Body := Rect(0, 8, 200, 80);
    pl.Below := True;
    pl.TipX := 100;
    pl.TipY := 0;
    b.Render(bmp.Canvas, 200, 80, pl, 8);
    img := TBGRABitmap.Create(bmp);
    // the image's centre: the theme's padding (5px 9px) + half the 24 px slot, below the
    // 8 px pointer strip
    px := img.GetPixel(9 + b.Slot(96) div 2, 8 + 5 + b.Slot(96) div 2);
    AssertTrue(Format('green image, not the error disc (%d,%d,%d)', [px.red, px.green, px.blue]),
      (px.green > 200) and (px.red < 60));
  finally
    img.Free;
    bmp.Free;
    b.Free;
  end;
end;

procedure TBalloonHintImageTest.TestFreedListIsLetGo;
var
  b: TBalloonProbe;
begin
  b := TBalloonProbe.Create(nil);
  try
    b.Images := FList;
    FreeAndNil(FList);
    AssertTrue('let go', b.Images = nil);
    AssertFalse('no image', b.HasImg);
  finally
    b.Free;
  end;
end;

initialization
  RegisterTest(TBalloonHintImageTest);
end.
