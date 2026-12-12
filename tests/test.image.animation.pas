unit test.image.animation;
{$mode objfpc}{$H+}
{ #454. TTyImage playing an animated GIF / PNG: the frame count read from the file's blocks,
  the decoding, the composing of frames (disposals included), the timing and loop rules, and the
  control's Animate / AnimationLoopCount / AnimationSpeed / OnAnimationEnd. The fixtures are
  8 x 8 pictures written by Pillow: GifOnce red, green, blue at 100 / 200 / 300 ms with no loop
  extension; GifForever the same with loop 0; GifTwice red, green with loop 1 (two plays);
  ApngForever red, green at 100 ms, num_plays 0. }
interface
uses
  Classes, SysUtils, Types, Math, fpcunit, testregistry, Graphics, Controls, LCLType, LMessages,
  Forms, BGRABitmap, BGRABitmapTypes, BGRAAnimatedGif, tyControls.Image, tyControls.ImageCollection,
  tyControls.ImageView;

type
  TImageAnimationTest = class(TTestCase)
  private
    FEnds: Integer;
    procedure CountEnd(Sender: TObject);
  protected
    procedure SetUp; override;
  published
    procedure TestFrameCountFromTheBlocks;
    procedure TestLoadGif;
    procedure TestStillPicturesDoNotLoad;
    procedure TestLoadApng;
    procedure TestSeekComposesForwardAndBack;
    procedure TestDisposeBackgroundClearsTheFrame;
    procedure TestDisposePreviousPutsItBack;
    procedure TestShortDelaysAreTakenAs100;
    procedure TestStepWithinAFrameAndAcross;
    procedure TestStepEndsOnTheLastFrame;
    procedure TestStepForeverWraps;
    procedure TestGraphicsThatHoldAnAnimation;
    procedure TestAnimateOffIsStill;
    procedure TestPlaysAndEnds;
    procedure TestLoopCountOverridesTheFile;
    procedure TestSpeedScalesTheClock;
    procedure TestFrameCanBeSet;
    procedure TestNewPictureStartsAgain;
    procedure TestPaintShowsTheFrame;
    procedure TestPngPictureAnimates;
    procedure TestMalformedApngLeaksNothing;
  end;

  { Review of #454: TPicture loads a .gif as TTyAnimatedGif, which every existing consumer of a
    picture -- TBitmap.Assign, a PNG, the image collection, the image view -- must be able to
    take as it took LCL's TGIFImage: the first frame, opaque where the GIF is. }
  TAnimatedGifConsumerTest = class(TTestCase)
  private
    FPic: TPicture;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestGifLoadsAsTheTyClass;
    procedure TestBitmapAssignGetsTheFirstFrameOpaque;
    procedure TestPngAssignTakesTheFirstFrame;
    procedure TestImageCollectionMasterIsOpaque;
    procedure TestImageViewShowsIt;
    procedure TestBothClassesAnimate;
    procedure TestStreamedClassesReadBack;
  end;

implementation

const
  CGifOnce =
    '47494638396108000800810000FF000000000000000000000021F904040A0000002C000000000800' +
    '080000080F0001081C48B0A0C18308132A4C18100021F90405140001002C00000000080008008100' +
    'FF00000000000000000000080F0001081C48B0A0C18308132A4C18100021F904051E0001002C0000' +
    '000008000800810000FF000000000000000000080F0001081C48B0A0C18308132A4C1810003B';
  CGifForever =
    '47494638396108000800810000FF000000000000000000000021FF0B4E45545343415045322E3003' +
    '0100000021F904040A0000002C000000000800080000080F0001081C48B0A0C18308132A4C181000' +
    '21F90405140001002C00000000080008008100FF00000000000000000000080F0001081C48B0A0C1' +
    '8308132A4C18100021F904051E0001002C0000000008000800810000FF000000000000000000080F' +
    '0001081C48B0A0C18308132A4C1810003B';
  CGifTwice =
    '47494638396108000800810000FF000000000000000000000021FF0B4E45545343415045322E3003' +
    '0101000021F904040A0000002C000000000800080000080F0001081C48B0A0C18308132A4C181000' +
    '21F904050A0001002C00000000080008008100FF00000000000000000000080F0001081C48B0A0C1' +
    '8308132A4C1810003B';
  CApngForever =
    '89504E470D0A1A0A0000000D4948445200000008000000080806000000C40FBE8B00000008616354' +
    '4C0000000200000000F38D93700000001A6663544C00000000000000080000000800000000000000' +
    '000001000A0000F24EBA620000001649444154789C63FCCFC0F09F010F60C227397C140000125B02' +
    '0E1F4A495D0000001A6663544C00000001000000080000000800000000000000000001000A000069' +
    '3D50B60000001A6664415400000002789C6364F8CFF09F010F60C227397C140000115C020E7D2E49' +
    '010000000049454E44AE426082';
  CGifStill =
    '47494638376108000800810000FF00000000000000000000002C000000000800080000080F000108' +
    '1C48B0A0C18308132A4C1810003B';
  { CApngForever with its second frame's image data (fdAT) replaced by garbage, the chunk's CRC
    made right again: the file reads, the frame does not decode. }
  CApngBadFrame =
    '89504E470D0A1A0A0000000D4948445200000008000000080806000000C40FBE8B00000008616354' +
    '4C0000000200000000F38D93700000001A6663544C00000000000000080000000800000000000000' +
    '000001000A0000F24EBA620000001649444154789C63FCCFC0F09F010F60C227397C140000125B02' +
    '0E1F4A495D0000001A6663544C00000001000000080000000800000000000000000001000A000069' +
    '3D50B60000001A6664415400000002789CFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFA4B10E' +
    'CE0000000049454E44AE426082';
  CPngStill =
    '89504E470D0A1A0A0000000D49484452000000080000000808020000004B6D29DC00000012494441' +
    '54789C63FCCF801D30E1101FA41200CD41010FE841E26F0000000049454E44AE426082';

function HexStream(const AHex: string): TMemoryStream;
var
  i: Integer;
  b: Byte;
begin
  Result := TMemoryStream.Create;
  i := 1;
  while i < Length(AHex) do
  begin
    b := StrToInt('$' + Copy(AHex, i, 2));
    Result.WriteBuffer(b, 1);
    Inc(i, 2);
  end;
  Result.Position := 0;
end;

function LoadAnim(const AHex: string): TTyImageAnimation;
var
  ms: TMemoryStream;
begin
  ms := HexStream(AHex);
  try
    Result := TyLoadImageAnimation(ms);
  finally
    ms.Free;
  end;
end;

procedure LoadPicture(AImg: TTyImage; const AHex, AExt: string);
var
  ms: TMemoryStream;
begin
  ms := HexStream(AHex);
  try
    AImg.Picture.LoadFromStreamWithFileExt(ms, AExt);
  finally
    ms.Free;
  end;
end;

function IsRed(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 200) and (P.green < 60) and (P.blue < 60) and (P.alpha > 200);
end;

function IsGreen(const P: TBGRAPixel): Boolean;
begin
  Result := (P.green > 200) and (P.red < 60) and (P.blue < 60) and (P.alpha > 200);
end;

function IsBlue(const P: TBGRAPixel): Boolean;
begin
  Result := (P.blue > 200) and (P.red < 60) and (P.green < 60) and (P.alpha > 200);
end;

{ The colour of a pixel of a screenshot: a GDI canvas leaves its alpha byte to chance. }
function Rgb(const P: TBGRAPixel): string;
begin
  Result := Format('%d,%d,%d', [P.red, P.green, P.blue]);
end;

function ShotIs(const P: TBGRAPixel; R, G, B: Byte): Boolean;
begin
  Result := (Abs(P.red - R) < 60) and (Abs(P.green - G) < 60) and (Abs(P.blue - B) < 60);
end;

procedure TImageAnimationTest.SetUp;
begin
  Forms.Application.Initialize;
  FEnds := 0;
end;

procedure TImageAnimationTest.CountEnd(Sender: TObject);
begin
  Inc(FEnds);
end;

procedure TImageAnimationTest.TestFrameCountFromTheBlocks;
var
  ms: TMemoryStream;
begin
  ms := HexStream(CGifOnce);
  try
    ms.Position := 3;
    AssertEquals('not at the start: not a picture', 0, TyImageStreamFrameCount(ms));
    AssertEquals('the position is restored', 3, ms.Position);
    ms.Position := 0;
    AssertEquals('three GIF frames', 3, TyImageStreamFrameCount(ms));
  finally
    ms.Free;
  end;
  ms := HexStream(CGifStill);
  try AssertEquals('still GIF', 1, TyImageStreamFrameCount(ms)); finally ms.Free; end;
  ms := HexStream(CApngForever);
  try AssertEquals('APNG', 2, TyImageStreamFrameCount(ms)); finally ms.Free; end;
  ms := HexStream(CPngStill);
  try AssertEquals('still PNG', 1, TyImageStreamFrameCount(ms)); finally ms.Free; end;
  ms := HexStream('00112233445566778899');
  try AssertEquals('anything else', 0, TyImageStreamFrameCount(ms)); finally ms.Free; end;
  AssertEquals('nil', 0, TyImageStreamFrameCount(nil));
end;

procedure TImageAnimationTest.TestLoadGif;
var
  a: TTyImageAnimation;
begin
  a := LoadAnim(CGifOnce);
  try
    AssertNotNull('loaded', a);
    AssertEquals('frames', 3, a.FrameCount);
    AssertEquals('width', 8, a.Width);
    AssertEquals('delay 0', 100, a.FrameDelayMs[0]);
    AssertEquals('delay 1', 200, a.FrameDelayMs[1]);
    AssertEquals('delay 2', 300, a.FrameDelayMs[2]);
    AssertEquals('no loop extension: one play', 1, a.LoopCount);
  finally
    a.Free;
  end;
  a := LoadAnim(CGifForever);
  try AssertEquals('loop 0: for ever', 0, a.LoopCount); finally a.Free; end;
  a := LoadAnim(CGifTwice);
  try AssertEquals('loop 1: two plays', 2, a.LoopCount); finally a.Free; end;
end;

procedure TImageAnimationTest.TestStillPicturesDoNotLoad;
var
  a: TTyImageAnimation;
begin
  a := LoadAnim(CGifStill);
  AssertNull('still GIF', a);
  a := LoadAnim(CPngStill);
  AssertNull('still PNG', a);
  a := LoadAnim('47494638396108000800');    // a GIF cut short
  AssertNull('broken', a);
  AssertNull('nil', TyLoadImageAnimation(nil));
end;

procedure TImageAnimationTest.TestLoadApng;
var
  a: TTyImageAnimation;
begin
  {$IF BGRABitmapVersion >= 11050700}
  a := LoadAnim(CApngForever);
  try
    AssertNotNull('loaded', a);
    AssertEquals('frames', 2, a.FrameCount);
    AssertEquals('for ever', 0, a.LoopCount);
    AssertEquals('delay', 100, a.FrameDelayMs[1]);
    a.Seek(0);
    AssertTrue('frame 0 red', IsRed(a.Picture.GetPixel(4, 4)));
    a.Seek(1);
    AssertTrue('frame 1 green', IsGreen(a.Picture.GetPixel(4, 4)));
  finally
    a.Free;
  end;
  {$ELSE}
  a := LoadAnim(CApngForever);
  AssertNull('this BGRABitmap reads no APNG', a);
  {$ENDIF}
end;

procedure TImageAnimationTest.TestSeekComposesForwardAndBack;
var
  a: TTyImageAnimation;
begin
  a := LoadAnim(CGifOnce);
  try
    AssertEquals('nothing composed yet', -1, a.Current);
    AssertNull('no picture yet', a.Picture);
    a.Seek(0);
    AssertTrue('red', IsRed(a.Picture.GetPixel(4, 4)));
    a.Seek(2);
    AssertTrue('blue', IsBlue(a.Picture.GetPixel(4, 4)));
    a.Seek(1);
    AssertTrue('back to green', IsGreen(a.Picture.GetPixel(4, 4)));
    AssertEquals('current', 1, a.Current);
    a.Seek(99);
    AssertEquals('clamped', 2, a.Current);
  finally
    a.Free;
  end;
end;

function Solid(AW, AH: Integer; AColor: TBGRAPixel): TBGRABitmap;
begin
  Result := TBGRABitmap.Create(AW, AH, AColor);
end;

procedure TImageAnimationTest.TestDisposeBackgroundClearsTheFrame;
var
  a: TTyImageAnimation;
begin
  a := TTyImageAnimation.Create(4, 4, 1);
  try
    a.AddFrame(Solid(4, 4, BGRA(255, 0, 0)), 0, 0, 100, dmSet, tfdNone);
    a.AddFrame(Solid(2, 2, BGRA(0, 255, 0)), 0, 0, 100, dmSet, tfdBackground);
    a.AddFrame(Solid(1, 1, BGRA(0, 0, 255)), 3, 3, 100, dmSet, tfdNone);
    a.Seek(1);
    AssertTrue('frame 1 drawn', IsGreen(a.Picture.GetPixel(0, 0)));
    a.Seek(2);
    AssertEquals('its area cleared', 0, a.Picture.GetPixel(0, 0).alpha);
    AssertEquals('its area cleared too', 0, a.Picture.GetPixel(1, 1).alpha);
    AssertTrue('the rest kept', IsRed(a.Picture.GetPixel(2, 2)));
    AssertTrue('the new frame', IsBlue(a.Picture.GetPixel(3, 3)));
  finally
    a.Free;
  end;
end;

procedure TImageAnimationTest.TestDisposePreviousPutsItBack;
var
  a: TTyImageAnimation;
begin
  a := TTyImageAnimation.Create(4, 4, 1);
  try
    a.AddFrame(Solid(4, 4, BGRA(255, 0, 0)), 0, 0, 100, dmSet, tfdNone);
    a.AddFrame(Solid(2, 2, BGRA(0, 255, 0)), 0, 0, 100, dmSet, tfdPrevious);
    a.AddFrame(Solid(1, 1, BGRA(0, 0, 255)), 3, 3, 100, dmSet, tfdNone);
    a.Seek(2);
    AssertTrue('what was under frame 1 is back', IsRed(a.Picture.GetPixel(0, 0)));
    AssertTrue('the new frame', IsBlue(a.Picture.GetPixel(3, 3)));
    // a transparent pixel of a GIF frame leaves what is under it
    a.AddFrame(Solid(4, 4, BGRAPixelTransparent), 0, 0, 100, dmSetExceptTransparent, tfdNone);
    a.Seek(3);
    AssertTrue('transparent pixels keep the picture', IsRed(a.Picture.GetPixel(1, 1)));
  finally
    a.Free;
  end;
end;

procedure TImageAnimationTest.TestShortDelaysAreTakenAs100;
var
  a: TTyImageAnimation;
begin
  a := TTyImageAnimation.Create(1, 1, 0);
  try
    a.AddFrame(nil, 0, 0, 0, dmSet, tfdNone);
    a.AddFrame(nil, 0, 0, 10, dmSet, tfdNone);
    a.AddFrame(nil, 0, 0, 20, dmSet, tfdNone);
    AssertEquals('0', 100, a.FrameDelayMs[0]);
    AssertEquals('10', 100, a.FrameDelayMs[1]);
    AssertEquals('20 stays', 20, a.FrameDelayMs[2]);
  finally
    a.Free;
  end;
end;

procedure TImageAnimationTest.TestStepWithinAFrameAndAcross;
var
  f, e, p: Integer;
begin
  f := 0; e := 0; p := 0;
  AssertFalse('within', TyAnimationStep([100, 200, 300], f, e, p, 50, 1));
  AssertEquals('frame', 0, f);
  AssertEquals('elapsed', 50, e);
  TyAnimationStep([100, 200, 300], f, e, p, 60, 1);
  AssertEquals('across', 1, f);
  AssertEquals('into the next', 10, e);
  TyAnimationStep([100, 200, 300], f, e, p, 200, 1);
  AssertEquals('two at once', 2, f);
  AssertEquals('ten in', 10, e);
end;

procedure TImageAnimationTest.TestStepEndsOnTheLastFrame;
var
  f, e, p: Integer;
begin
  f := 0; e := 0; p := 0;
  AssertTrue('ends', TyAnimationStep([100, 200, 300], f, e, p, 5000, 1));
  AssertEquals('on the last frame', 2, f);
  AssertEquals('elapsed reset', 0, e);
  AssertEquals('one play', 1, p);
  AssertFalse('ends once', TyAnimationStep([100, 200, 300], f, e, p, 5000, 1));
  AssertEquals('stays', 2, f);
  // two plays: the first wraps, the second ends
  f := 0; e := 0; p := 0;
  AssertFalse('first play wraps', TyAnimationStep([100, 100], f, e, p, 250, 2));
  AssertEquals('wrapped to frame 0', 0, f);
  AssertEquals('one play done', 1, p);
  AssertTrue('second play ends', TyAnimationStep([100, 100], f, e, p, 200, 2));
  AssertEquals('on the last frame', 1, f);
end;

procedure TImageAnimationTest.TestStepForeverWraps;
var
  f, e, p: Integer;
begin
  f := 2; e := 290; p := 0;
  AssertFalse('never ends', TyAnimationStep([100, 200, 300], f, e, p, 20, 0));
  AssertEquals('wrapped', 0, f);
  AssertEquals('10 in', 10, e);
  AssertEquals('counted', 1, p);
  AssertFalse('a long run', TyAnimationStep([100, 200, 300], f, e, p, 600000, 0));
end;

procedure TImageAnimationTest.TestGraphicsThatHoldAnAnimation;
var
  pic: TPicture;
  ms: TMemoryStream;
  bmp: TBitmap;
  lcl: TGIFImage;
  a: TTyImageAnimation;
begin
  pic := TPicture.Create;
  bmp := TBitmap.Create;
  lcl := TGIFImage.Create;
  try
    ms := HexStream(CGifOnce);
    try
      pic.LoadFromStreamWithFileExt(ms, 'gif');
      ms.Position := 0;
      lcl.LoadFromStream(ms);
    finally
      ms.Free;
    end;
    // a .gif reads as BGRABitmap's animated GIF, as in the IDE: all its frames are kept
    AssertTrue('TPicture reads a GIF as TBGRAAnimatedGif', pic.Graphic is TBGRAAnimatedGif);
    AssertEquals('frames, without decoding', 3, TyGraphicFrameCount(pic.Graphic));
    a := TyImageAnimationOf(pic.Graphic);
    try
      AssertNotNull('an animation', a);
      AssertEquals('its frames', 3, a.FrameCount);
      AssertEquals('its delays', 300, a.FrameDelayMs[2]);
      AssertEquals('its loops', 1, a.LoopCount);
      a.Seek(2);
      AssertTrue('composed', IsBlue(a.Picture.GetPixel(4, 4)));
    finally
      a.Free;
    end;
    // LCL's own GIF keeps the first frame's bytes alone
    AssertEquals('LCL GIF: one frame', 1, TyGraphicFrameCount(lcl));
    AssertNull('LCL GIF: no animation', TyImageAnimationOf(lcl));
    // a PNG keeps all its bytes
    ms := HexStream(CApngForever);
    try
      pic.LoadFromStreamWithFileExt(ms, 'png');
    finally
      ms.Free;
    end;
    AssertTrue('LCL reads a .png', pic.Graphic is TPortableNetworkGraphic);
    AssertEquals('APNG frames', 2, TyGraphicFrameCount(pic.Graphic));
    a := TyImageAnimationOf(pic.Graphic);
    try
      {$IF BGRABitmapVersion >= 11050700}
      AssertNotNull('an APNG animation', a);
      AssertEquals('APNG: its frames', 2, a.FrameCount);
      {$ELSE}
      AssertNull('this BGRABitmap reads no APNG', a);
      {$ENDIF}
    finally
      a.Free;
    end;
    bmp.SetSize(4, 4);
    bmp.Canvas.Brush.Color := clRed;
    bmp.Canvas.FillRect(0, 0, 4, 4);
    AssertEquals('a bitmap: one frame', 1, TyGraphicFrameCount(bmp));
    AssertNull('a bitmap: none', TyImageAnimationOf(bmp));
    AssertEquals('nil: none', 0, TyGraphicFrameCount(nil));
    AssertNull('nil gives none', TyImageAnimationOf(nil));
  finally
    lcl.Free;
    bmp.Free;
    pic.Free;
  end;
end;

procedure TImageAnimationTest.TestAnimateOffIsStill;
var
  img: TTyImage;
begin
  img := TTyImage.Create(nil);
  try
    LoadPicture(img, CGifOnce, 'gif');
    AssertFalse('off by default', img.Animate);
    AssertEquals('three frames, read without Animate', 3, img.AnimationFrameCount);
    AssertFalse('does not step', img.AdvanceAnimation(500));
    AssertEquals('frame 0', 0, img.AnimationFrame);
    AssertFalse('not playing', img.AnimationPlaying);
  finally
    img.Free;
  end;
end;

procedure TImageAnimationTest.TestPlaysAndEnds;
var
  img: TTyImage;
begin
  img := TTyImage.Create(nil);
  try
    img.OnAnimationEnd := @CountEnd;
    LoadPicture(img, CGifOnce, 'gif');
    img.Animate := True;
    AssertTrue('steps', img.AdvanceAnimation(150));
    AssertEquals('frame 1', 1, img.AnimationFrame);
    AssertTrue('playing', img.AnimationPlaying);
    AssertEquals('no end yet', 0, FEnds);
    img.AdvanceAnimation(10000);
    AssertEquals('ended once', 1, FEnds);
    AssertEquals('on the last frame', 2, img.AnimationFrame);
    AssertFalse('not playing', img.AnimationPlaying);
    AssertFalse('stays', img.AdvanceAnimation(10000));
    AssertEquals('no second end', 1, FEnds);
    img.RestartAnimation;
    AssertEquals('again from 0', 0, img.AnimationFrame);
    AssertTrue('playing again', img.AnimationPlaying);
    img.AdvanceAnimation(10000);
    AssertEquals('and ends again', 2, FEnds);
  finally
    img.Free;
  end;
end;

procedure TImageAnimationTest.TestLoopCountOverridesTheFile;
var
  img: TTyImage;
begin
  img := TTyImage.Create(nil);
  try
    img.OnAnimationEnd := @CountEnd;
    LoadPicture(img, CGifOnce, 'gif');
    img.Animate := True;
    img.AnimationLoopCount := 0;           // for ever, whatever the file says
    img.AdvanceAnimation(100000);
    AssertEquals('never ends', 0, FEnds);
    AssertTrue('playing', img.AnimationPlaying);
    img.AnimationLoopCount := 2;
    img.RestartAnimation;
    img.AdvanceAnimation(700);             // one play is 600 ms
    AssertEquals('first play over, not the second', 0, FEnds);
    img.AdvanceAnimation(600);
    AssertEquals('two plays', 1, FEnds);
    img.AnimationLoopCount := -1;
    AssertEquals('as the file says', -1, img.AnimationLoopCount);
    img.AnimationLoopCount := -7;
    AssertEquals('below -1 is -1', -1, img.AnimationLoopCount);
  finally
    img.Free;
  end;
end;

procedure TImageAnimationTest.TestSpeedScalesTheClock;
var
  img: TTyImage;
begin
  img := TTyImage.Create(nil);
  try
    LoadPicture(img, CGifForever, 'gif');
    img.Animate := True;
    img.AnimationSpeed := 200;
    AssertTrue('100 ms of frame in 50', img.AdvanceAnimation(50));
    AssertEquals('frame 1', 1, img.AnimationFrame);
    img.AnimationSpeed := 50;
    img.AdvanceAnimation(200);             // 100 ms of the 200 ms frame
    AssertEquals('still frame 1', 1, img.AnimationFrame);
    img.AdvanceAnimation(200);
    AssertEquals('frame 2', 2, img.AnimationFrame);
    img.AnimationSpeed := 0;
    AssertEquals('at least 1', 1, img.AnimationSpeed);
    img.AnimationSpeed := 5000;
    AssertEquals('at most 1000', 1000, img.AnimationSpeed);
  finally
    img.Free;
  end;
end;

procedure TImageAnimationTest.TestFrameCanBeSet;
var
  img: TTyImage;
begin
  img := TTyImage.Create(nil);
  try
    LoadPicture(img, CGifForever, 'gif');
    img.AnimationFrame := 2;
    AssertEquals('off: nothing to seek', 0, img.AnimationFrame);
    img.Animate := True;
    img.AnimationFrame := 2;
    AssertEquals('on: seeks', 2, img.AnimationFrame);
    img.AdvanceAnimation(300);
    AssertEquals('plays on from there', 0, img.AnimationFrame);
    img.AnimationFrame := 9;
    AssertEquals('clamped', 2, img.AnimationFrame);
    img.Animate := False;
    AssertEquals('off again: the still picture', 0, img.AnimationFrame);
  finally
    img.Free;
  end;
end;

procedure TImageAnimationTest.TestNewPictureStartsAgain;
var
  img: TTyImage;
begin
  img := TTyImage.Create(nil);
  try
    LoadPicture(img, CGifForever, 'gif');
    img.Animate := True;
    img.AdvanceAnimation(150);
    AssertEquals('frame 1', 1, img.AnimationFrame);
    LoadPicture(img, CGifStill, 'gif');
    AssertEquals('one frame', 1, img.AnimationFrameCount);
    AssertFalse('a still picture does not step', img.AdvanceAnimation(500));
    AssertFalse('not playing', img.AnimationPlaying);
    LoadPicture(img, CGifTwice, 'gif');
    AssertEquals('two frames', 2, img.AnimationFrameCount);
    AssertEquals('from the start', 0, img.AnimationFrame);
    img.Picture.Clear;
    AssertEquals('none', 0, img.AnimationFrameCount);
  finally
    img.Free;
  end;
end;

function Shoot(AImg: TTyImage): TBGRABitmap;
var
  b: TBitmap;
begin
  b := TBitmap.Create;
  try
    b.PixelFormat := pf32bit;
    b.SetSize(8, 8);
    b.Canvas.Brush.Color := clWhite;
    b.Canvas.FillRect(0, 0, 8, 8);
    AImg.Perform(LM_PAINT, WParam(b.Canvas.Handle), 0);
    Result := TBGRABitmap.Create(b);
  finally
    b.Free;
  end;
end;

procedure TImageAnimationTest.TestPaintShowsTheFrame;
var
  img: TTyImage;
  shot: TBGRABitmap;
begin
  img := TTyImage.Create(nil);
  shot := nil;
  try
    img.SetBounds(0, 0, 8, 8);
    img.Transparent := True;
    LoadPicture(img, CGifForever, 'gif');
    shot := Shoot(img);
    AssertTrue('still: the first frame ' + Rgb(shot.GetPixel(4, 4)), ShotIs(shot.GetPixel(4, 4), 255, 0, 0));
    FreeAndNil(shot);
    Sleep(150);     // BGRABitmap's own clock would have moved on by now; it is paused
    shot := Shoot(img);
    AssertTrue('still: still the first frame ' + Rgb(shot.GetPixel(4, 4)), ShotIs(shot.GetPixel(4, 4), 255, 0, 0));
    FreeAndNil(shot);
    img.Animate := True;
    img.AdvanceAnimation(150);
    shot := Shoot(img);
    AssertTrue('playing: frame 1 ' + Rgb(shot.GetPixel(4, 4)), ShotIs(shot.GetPixel(4, 4), 0, 255, 0));
    FreeAndNil(shot);
    img.AdvanceAnimation(200);
    shot := Shoot(img);
    AssertTrue('frame 2 ' + Rgb(shot.GetPixel(4, 4)), ShotIs(shot.GetPixel(4, 4), 0, 0, 255));
  finally
    shot.Free;
    img.Free;
  end;
end;

procedure TImageAnimationTest.TestPngPictureAnimates;
var
  img: TTyImage;
begin
  img := TTyImage.Create(nil);
  try
    LoadPicture(img, CApngForever, 'png');
    AssertTrue('LCL reads it as its own PNG', img.Picture.Graphic is TPortableNetworkGraphic);
    AssertEquals('two frames', 2, img.AnimationFrameCount);
    img.Animate := True;
    {$IF BGRABitmapVersion >= 11050700}
    AssertTrue('steps', img.AdvanceAnimation(120));
    AssertEquals('frame 1', 1, img.AnimationFrame);
    {$ELSE}
    AssertFalse('this BGRABitmap reads no APNG', img.AdvanceAnimation(120));
    {$ENDIF}
  finally
    img.Free;
  end;
end;

procedure TImageAnimationTest.TestMalformedApngLeaksNothing;
var
  i: Integer;
  before, after: PtrUInt;
  a: TTyImageAnimation;
begin
  { A frame that cannot be decoded: no animation, and nothing left behind -- neither the frame
    being read nor the animation built so far. Measured on this thread's heap over many reads,
    so one leaked frame (an object and its pixels) shows as thousands of bytes. }
  a := LoadAnim(CApngBadFrame);     // once first: whatever is allocated once and kept is not a leak
  AssertNull('a frame that does not decode is no animation', a);
  before := GetFPCHeapStatus.CurrHeapUsed;
  for i := 1 to 50 do
  begin
    a := LoadAnim(CApngBadFrame);
    a.Free;
  end;
  after := GetFPCHeapStatus.CurrHeapUsed;
  AssertTrue(Format('no leak (%d bytes more after 50 reads)', [PtrInt(after) - PtrInt(before)]),
    PtrInt(after) - PtrInt(before) < 2000);
end;

{ ---- TAnimatedGifConsumerTest ---- }

procedure TAnimatedGifConsumerTest.SetUp;
var
  ms: TMemoryStream;
begin
  Forms.Application.Initialize;
  FPic := TPicture.Create;
  ms := HexStream(CGifOnce);
  try
    FPic.LoadFromStreamWithFileExt(ms, 'gif');
  finally
    ms.Free;
  end;
end;

procedure TAnimatedGifConsumerTest.TearDown;
begin
  FreeAndNil(FPic);
end;

procedure TAnimatedGifConsumerTest.TestGifLoadsAsTheTyClass;
begin
  AssertEquals('the class TPicture uses for .gif', 'TTyAnimatedGif', FPic.Graphic.ClassName);
  AssertTrue('a BGRABitmap animated GIF', FPic.Graphic is TBGRAAnimatedGif);
  AssertEquals('all its frames', 3, TBGRAAnimatedGif(FPic.Graphic).Count);
end;

procedure TAnimatedGifConsumerTest.TestBitmapAssignGetsTheFirstFrameOpaque;
var
  bmp: Graphics.TBitmap;
  img: TBGRABitmap;
  px: TBGRAPixel;
begin
  bmp := Graphics.TBitmap.Create;
  img := nil;
  try
    bmp.Assign(FPic.Graphic);
    AssertEquals('8 wide', 8, bmp.Width);
    img := TBGRABitmap.Create(bmp);
    px := img.GetPixel(3, 3);
    AssertTrue(Format('the first frame, red and opaque (%d,%d,%d,%d)',
      [px.red, px.green, px.blue, px.alpha]), IsRed(px));
  finally
    img.Free;
    bmp.Free;
  end;
end;

procedure TAnimatedGifConsumerTest.TestPngAssignTakesTheFirstFrame;
var
  png: TPortableNetworkGraphic;
  ms: TMemoryStream;
  img: TBGRABitmap;
  px: TBGRAPixel;
begin
  png := TPortableNetworkGraphic.Create;
  ms := TMemoryStream.Create;
  img := nil;
  try
    png.Assign(FPic.Graphic);     // what the rich edit does with a picture that is not PNG / JPEG
    AssertEquals('8 wide', 8, png.Width);
    png.SaveToStream(ms);
    ms.Position := 0;
    img := TBGRABitmap.Create(ms);
    px := img.GetPixel(3, 3);
    AssertTrue(Format('red and opaque in the PNG (%d,%d,%d,%d)',
      [px.red, px.green, px.blue, px.alpha]), IsRed(px));
  finally
    img.Free;
    ms.Free;
    png.Free;
  end;
end;

procedure TAnimatedGifConsumerTest.TestImageCollectionMasterIsOpaque;
var
  coll: TTyImageCollection;
  m: TBGRABitmap;
  px: TBGRAPixel;
begin
  coll := TTyImageCollection.Create(nil);
  m := nil;
  try
    coll.AddPicture('a', FPic);
    AssertEquals('added', 1, coll.Count);
    m := coll.GetBitmap('a', 8);
    AssertNotNull('a master', m);
    px := m.GetPixel(3, 3);
    AssertTrue(Format('red and opaque (%d,%d,%d,%d)', [px.red, px.green, px.blue, px.alpha]), IsRed(px));
  finally
    m.Free;
    coll.Free;
  end;
end;

type
  TImageViewCrack = class(TTyImageView);

procedure TAnimatedGifConsumerTest.TestImageViewShowsIt;
var
  v: TImageViewCrack;
  bmp: Graphics.TBitmap;
  img: TBGRABitmap;
  x, y, reds: Integer;
begin
  v := TImageViewCrack.Create(nil);
  bmp := Graphics.TBitmap.Create;
  img := nil;
  try
    v.SetBounds(0, 0, 32, 32);
    v.Font.PixelsPerInch := 96;
    v.Picture.Assign(FPic);
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(32, 32);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, 32, 32);
    v.RenderTo(bmp.Canvas, Rect(0, 0, 32, 32), 96);
    img := TBGRABitmap.Create(bmp);
    reds := 0;
    for y := 0 to 31 do
      for x := 0 to 31 do
        with img.GetPixel(x, y) do
          if (red > 200) and (green < 60) and (blue < 60) then Inc(reds);
    AssertTrue('the picture shows (' + IntToStr(reds) + ' red pixels)', reds > 0);
  finally
    img.Free;
    bmp.Free;
    v.Free;
  end;
end;

procedure TAnimatedGifConsumerTest.TestBothClassesAnimate;
var
  img: TTyImage;
  g: TBGRAAnimatedGif;
  ms: TMemoryStream;
begin
  { a form saved by an IDE before TTyAnimatedGif streams BGRABitmap's own class }
  img := TTyImage.Create(nil);
  ms := HexStream(CGifOnce);
  g := TBGRAAnimatedGif.Create;
  try
    g.LoadFromStream(ms);
    img.Picture.Graphic := g;
    AssertEquals('BGRABitmap''s own class', 'TBGRAAnimatedGif', img.Picture.Graphic.ClassName);
    img.Animate := True;
    AssertTrue('it plays', img.AdvanceAnimation(150));
    img.Picture.Assign(FPic);
    AssertEquals('the Ty class', 'TTyAnimatedGif', img.Picture.Graphic.ClassName);
    AssertTrue('it plays too', img.AdvanceAnimation(150));
  finally
    g.Free;
    ms.Free;
    img.Free;
  end;
end;

procedure TAnimatedGifConsumerTest.TestStreamedClassesReadBack;
var
  a, b: TTyImage;
  bin: TMemoryStream;
  g: TBGRAAnimatedGif;
  ms: TMemoryStream;

  procedure RoundTrip;
  begin
    bin.Clear;
    bin.WriteComponent(a);
    bin.Position := 0;
    bin.ReadComponent(b);
  end;

begin
  a := TTyImage.Create(nil);
  b := TTyImage.Create(nil);
  bin := TMemoryStream.Create;
  ms := HexStream(CGifOnce);
  g := TBGRAAnimatedGif.Create;
  try
    a.Picture.Assign(FPic);
    RoundTrip;
    AssertEquals('a form file keeps the Ty class', 'TTyAnimatedGif', b.Picture.Graphic.ClassName);
    AssertEquals('with all its frames', 3, TBGRAAnimatedGif(b.Picture.Graphic).Count);
    g.LoadFromStream(ms);
    a.Picture.Graphic := g;
    RoundTrip;
    AssertEquals('BGRABitmap''s class still reads', 'TBGRAAnimatedGif', b.Picture.Graphic.ClassName);
    AssertEquals('with its frames', 3, TBGRAAnimatedGif(b.Picture.Graphic).Count);
  finally
    g.Free;
    ms.Free;
    bin.Free;
    b.Free;
    a.Free;
  end;
end;

initialization
  RegisterTest(TImageAnimationTest);
  RegisterTest(TAnimatedGifConsumerTest);
end.
