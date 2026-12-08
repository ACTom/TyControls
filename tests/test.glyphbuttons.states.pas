unit test.glyphbuttons.states;
{$mode objfpc}{$H+}

{ #418: a glyph button's pictures per state (HotImageName / HotImageIndex, Pressed..., Disabled...,
  Selected...). #419: TTyGlyphButton.Kind and DefaultCaption. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms, ImgList, LCLType, Buttons,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.Button, tyControls.GlyphButtons, tyControls.StrConsts;

type
  TGlyphButtonStateImagesTest = class(TTestCase)
  published
    procedure TestEachStateShowsItsPicture;
    procedure TestPressedOutranksDownWhichOutranksHover;
    procedure TestDisabledOutranksEveryOtherState;
    procedure TestAStateWithoutAPictureShowsTheNormalOne;
    procedure TestTheIndexIsAViewOfTheName;
    procedure TestAnIndexWrittenBeforeTheListIsKept;
    procedure TestAStatePictureGivesNoIconToAButtonWithout;
    procedure TestTheHotPictureIsPainted;
    procedure TestTheDisabledPictureIsNotFaded;
    procedure TestTheStatePicturesStream;
    procedure TestAListWithoutNamesStreamsTheIndex;
    procedure TestAFreedListLetsTheStatesGo;
    procedure TestEveryGlyphButtonPublishesThem;
  end;

  { #417: a coloured image keeps its colours on every glyph button -- the rule #308 set (the
    button no longer tints an image to its text colour; the list decides, TintImages). Pinned
    here for each of the three buttons and for both kinds of list. }
  TGlyphButtonColourImagesTest = class(TTestCase)
  published
    procedure TestEveryGlyphButtonKeepsAnImagesColours;
    procedure TestAPlainLCLListKeepsItsColours;
    procedure TestTintImagesStillTakesTheInk;
  end;

  TGlyphButtonKindTest = class(TTestCase)
  published
    procedure TestKindSetsCaptionModalResultAndRoles;
    procedure TestEveryKindHasACaption;
    procedure TestEveryKindDrawsAnIcon;
    procedure TestAnImageOfItsOwnWinsOverTheKindsIcon;
    procedure TestCustomChangesNothing;
    procedure TestTheKindsCaptionIsNotStoredAndComesBack;
    procedure TestTheKindsCaptionComesBackWhicheverIsReadFirst;
    procedure TestTheRingedKindsMarkTheirMiddle;
    procedure TestAHandWrittenCaptionIsStored;
    procedure TestDefaultCaptionPutsTheKindsCaptionBack;
    procedure TestReadingAFormKeepsItsOwnValues;
    procedure TestCloseClosesTheFormInsteadOfClicking;
    procedure TestHelpWithAHandlerClicks;
    { Review round. }
    procedure TestHelpWithoutAHandlerShowsHelp;
    procedure TestADefaultCaptionOnACustomButtonIsKept;
    procedure TestKindCaptionsCarryLCLsAccessKeys;
  end;

implementation

const
  GREEN: TBGRAPixel = (blue: 0; green: 200; red: 0; alpha: 255);
  BLUE: TBGRAPixel = (blue: 220; green: 0; red: 0; alpha: 255);
  CTheme = 'TyButton { background: #000000; color: #FF0000; border-width: 0px; ' +
    'padding: 4px; font-size: 12px; } TyButton:disabled { color: #FF0000; opacity: 1; } ' +
    'TyButton:hover { background: #000000; } TyButton:active { background: #000000; }';

type
  TStateButton = class(TTyGlyphButton)
  public
    Clicks: Integer;
    Helps: Integer;
    { Counts instead of asking the application for help. }
    procedure ShowHelp; override;
    function Source(AStates: TTyStateSet): TTyGlyphSource;
    procedure Render(ACanvas: TCanvas; W, H: Integer);
    procedure Hover;
    procedure CountClick(Sender: TObject);
  end;

  { Reaches RenderTo of any glyph button. }
  TRenderCrack = class(TTyGlyphButtonBase);

  TCloseWatch = class
    Queries: Integer;
    procedure Query(Sender: TObject; var CanClose: Boolean);
  end;

function TStateButton.Source(AStates: TTyStateSet): TTyGlyphSource;
begin
  Result := GetGlyphSource(AStates);
end;

procedure TStateButton.Render(ACanvas: TCanvas; W, H: Integer);
begin
  RenderTo(ACanvas, Rect(0, 0, W, H), 96);
end;

procedure TStateButton.Hover;
begin
  MouseEnter;
end;

procedure TStateButton.CountClick(Sender: TObject);
begin
  Inc(Clicks);
end;

procedure TStateButton.ShowHelp;
begin
  Inc(Helps);
end;

procedure TCloseWatch.Query(Sender: TObject; var CanClose: Boolean);
begin
  Inc(Queries);
  CanClose := False;   // the test form stays
end;

{ A list over a collection of one AColor square per name, plus BLUE squares for ABlue. }
function MakeList(const ANames: array of string; AColor: TBGRAPixel;
  const ABlue: array of string): TTyVirtualImageList;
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
    for i := 0 to High(ABlue) do coll.AddBitmap(ABlue[i], b);
  finally
    b.Free;
    m.Free;
  end;
  Result := TTyVirtualImageList.Create(nil);
  Result.Collection := coll;
  for i := 0 to High(ANames) do Result.Names.Add(ANames[i]);
  for i := 0 to High(ABlue) do Result.Names.Add(ABlue[i]);
end;

procedure FreeList(AList: TTyVirtualImageList);
begin
  if AList = nil then Exit;
  AList.Collection.Free;
  AList.Free;
end;

function NewButton(ACtl: TTyStyleController): TStateButton;
begin
  Result := TStateButton.Create(nil);
  Result.Controller := ACtl;
  Result.Font.PixelsPerInch := 96;
  Result.ShowCaption := False;
  Result.GlyphSize := 16;
  Result.SetBounds(0, 0, 40, 28);
end;

function RenderOf(B: TStateButton): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(B.Width, B.Height);
    bmp.Canvas.Brush.Color := clBlack;
    bmp.Canvas.FillRect(0, 0, B.Width, B.Height);
    B.Render(bmp.Canvas, B.Width, B.Height);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function CountNear(AImg: TBGRABitmap; R, G, B: Byte; ATol: Integer = 30): Integer;
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  Result := 0;
  for y := 0 to AImg.Height - 1 do
    for x := 0 to AImg.Width - 1 do
    begin
      p := AImg.GetPixel(x, y);
      if (Abs(p.red - R) < ATol) and (Abs(p.green - G) < ATol) and (Abs(p.blue - B) < ATol) then
        Inc(Result);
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

{ ---- #418 ------------------------------------------------------------------- }

{ The list n, h, p, d, s and a button showing n, with h / p / d / s for the four states. }
function StateSetup(out AList: TTyVirtualImageList): TStateButton;
begin
  AList := MakeList(['n', 'h', 'p', 'd', 's'], GREEN, []);
  Result := TStateButton.Create(nil);
  Result.Images := AList;
  Result.ImageName := 'n';
  Result.HotImageName := 'h';
  Result.PressedImageName := 'p';
  Result.DisabledImageName := 'd';
  Result.SelectedImageName := 's';
end;

procedure TGlyphButtonStateImagesTest.TestEachStateShowsItsPicture;
var
  list: TTyVirtualImageList;
  b: TStateButton;
  src: TTyGlyphSource;
begin
  b := StateSetup(list);
  try
    AssertEquals('at rest', 'n', b.Source([tysNormal]).ImageName);
    AssertEquals('at rest: the index', 0, b.Source([tysNormal]).ImageIndex);
    src := b.Source([tysHover]);
    AssertEquals('hot', 'h', src.ImageName);
    AssertEquals('hot: the index the list has it at', 1, src.ImageIndex);
    AssertTrue('hot: from the button''s list', src.Images = list);
    AssertFalse('hot art is drawn as the normal image is', src.StateArt);
    AssertEquals('pressed', 'p', b.Source([tysActive]).ImageName);
    AssertEquals('Down', 's', b.Source([tysSelected]).ImageName);
    src := b.Source([tysDisabled]);
    AssertEquals('disabled', 'd', src.ImageName);
    AssertEquals('disabled: the index', 3, src.ImageIndex);
    AssertTrue('the disabled picture is the disabled art', src.StateArt);
    AssertEquals('focused is no state of its own', 'n', b.Source([tysFocused]).ImageName);
  finally
    b.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestPressedOutranksDownWhichOutranksHover;
var
  list: TTyVirtualImageList;
  b: TStateButton;
begin
  b := StateSetup(list);
  try
    AssertEquals('pressed over hover', 'p', b.Source([tysHover, tysActive]).ImageName);
    AssertEquals('pressed over Down', 'p', b.Source([tysSelected, tysActive, tysHover]).ImageName);
    AssertEquals('Down over hover', 's', b.Source([tysSelected, tysHover]).ImageName);
    b.PressedImageName := '';
    AssertEquals('no pressed picture: Down''s', 's', b.Source([tysSelected, tysActive]).ImageName);
    b.SelectedImageName := '';
    AssertEquals('then hover''s', 'h', b.Source([tysSelected, tysActive, tysHover]).ImageName);
  finally
    b.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestDisabledOutranksEveryOtherState;
var
  list: TTyVirtualImageList;
  b: TStateButton;
begin
  b := StateSetup(list);
  try
    AssertEquals('disabled over all', 'd',
      b.Source([tysDisabled, tysHover, tysActive, tysSelected]).ImageName);
    b.DisabledImageName := '';
    AssertEquals('without a disabled picture, the normal one -- not hover''s', 'n',
      b.Source([tysDisabled, tysHover]).ImageName);
    AssertFalse('and faded as ever', b.Source([tysDisabled, tysHover]).StateArt);
  finally
    b.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestAStateWithoutAPictureShowsTheNormalOne;
var
  list: TTyVirtualImageList;
  b: TStateButton;
begin
  list := MakeList(['n', 'h'], GREEN, []);
  b := TStateButton.Create(nil);
  try
    b.Images := list;
    b.ImageName := 'n';
    AssertEquals('none given: the normal one', 'n', b.Source([tysHover]).ImageName);
    AssertEquals('-1 by default', -1, b.HotImageIndex);
    AssertEquals(''''' by default', '', b.HotImageName);
    b.HotImageName := 'missing';
    AssertEquals('a name the list lacks: the normal one', 'n', b.Source([tysHover]).ImageName);
    b.HotImageIndex := 7;
    AssertEquals('an index past the list: the normal one', 'n', b.Source([tysHover]).ImageName);
  finally
    b.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestTheIndexIsAViewOfTheName;
var
  list: TTyVirtualImageList;
  b: TStateButton;
begin
  list := MakeList(['n', 'a', 'b'], GREEN, []);
  b := TStateButton.Create(nil);
  try
    b.Images := list;
    b.ImageName := 'n';
    b.PressedImageIndex := 2;
    AssertEquals('the index became the name', 'b', b.PressedImageName);
    list.Names.Exchange(1, 2);
    AssertEquals('the name survives a reorder', 'b', b.PressedImageName);
    AssertEquals('and the index follows it', 1, b.PressedImageIndex);
    AssertEquals('so does the picture', 1, b.Source([tysActive]).ImageIndex);
    b.PressedImageName := 'a';
    AssertEquals('a name written: its index', 2, b.PressedImageIndex);
    b.PressedImageName := '';
    AssertEquals('cleared', -1, b.PressedImageIndex);
    AssertEquals('pressed shows the normal picture again', 'n', b.Source([tysActive]).ImageName);
  finally
    b.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestAnIndexWrittenBeforeTheListIsKept;
var
  list: TTyVirtualImageList;
  b: TStateButton;
begin
  list := MakeList(['n', 'a', 'b'], GREEN, []);
  b := TStateButton.Create(nil);
  try
    b.SelectedImageIndex := 1;    // no list yet: remembered
    AssertEquals('remembered', 1, b.SelectedImageIndex);
    b.ImageIndex := 0;
    b.Images := list;             // the list arrives
    AssertEquals('it became the name', 'a', b.SelectedImageName);
    AssertEquals('Down shows it', 'a', b.Source([tysSelected]).ImageName);
  finally
    b.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestAStatePictureGivesNoIconToAButtonWithout;
var
  list: TTyVirtualImageList;
  b: TStateButton;
begin
  list := MakeList(['n', 'h'], GREEN, []);
  b := TStateButton.Create(nil);
  try
    b.Images := list;
    b.HotImageName := 'h';
    AssertFalse('a hot picture alone is no icon: the size cannot move with the pointer',
      b.CanShowGlyph);
  finally
    b.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestTheHotPictureIsPainted;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TStateButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  list := MakeList(['n'], GREEN, ['h']);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewButton(ctl);
    b.AnimationsEnabled := False;
    b.Images := list;
    b.ImageName := 'n';
    b.HotImageName := 'h';
    img := RenderOf(b);
    AssertTrue('at rest: green', CountNear(img, 0, 200, 0) >= 200);
    AssertEquals('at rest: no blue', 0, CountNear(img, 0, 0, 220));
    FreeAndNil(img);
    b.Hover;
    img := RenderOf(b);
    AssertTrue('under the pointer: blue', CountNear(img, 0, 0, 220) >= 200);
    AssertEquals('under the pointer: no green', 0, CountNear(img, 0, 200, 0));
  finally
    img.Free;
    b.Free;
    FreeList(list);
    ctl.Free;
  end;
end;

procedure TGlyphButtonStateImagesTest.TestTheDisabledPictureIsNotFaded;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TStateButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  list := MakeList(['n'], GREEN, ['d']);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewButton(ctl);
    b.Images := list;
    b.ImageName := 'n';
    b.DisabledImageName := 'd';
    b.Enabled := False;
    img := RenderOf(b);
    AssertTrue('the disabled art at full strength', CountNear(img, 0, 0, 220, 10) >= 200);
    AssertEquals('no green', 0, CountNear(img, 0, 200, 0));
  finally
    img.Free;
    b.Free;
    FreeList(list);
    ctl.Free;
  end;
end;

procedure TGlyphButtonStateImagesTest.TestTheStatePicturesStream;
var
  list: TTyVirtualImageList;
  owner: TComponent;
  b, c: TStateButton;
  txt: string;
begin
  list := MakeList(['n', 'h', 'p', 'd', 's'], GREEN, []);
  owner := TComponent.Create(nil);
  b := TStateButton.Create(nil);
  c := TStateButton.Create(nil);
  try
    txt := StreamToText(b);
    AssertEquals('none written by default', 0, Pos('ImageName', txt) + Pos('ImageIndex', txt));
    b.Images := list;
    b.ImageName := 'n';
    b.HotImageName := 'h';
    b.PressedImageIndex := 2;    // becomes 'p'
    b.DisabledImageName := 'd';
    b.SelectedImageName := 's';
    txt := StreamToText(b);
    AssertTrue('HotImageName written: ' + txt, Pos('HotImageName = ''h''', txt) > 0);
    AssertTrue('PressedImageName written', Pos('PressedImageName = ''p''', txt) > 0);
    AssertTrue('DisabledImageName written', Pos('DisabledImageName = ''d''', txt) > 0);
    AssertTrue('SelectedImageName written', Pos('SelectedImageName = ''s''', txt) > 0);
    AssertEquals('no index beside a name', 0, Pos('PressedImageIndex', txt));
    ReadFromText(txt, c);
    AssertEquals('hot read back', 'h', c.HotImageName);
    AssertEquals('pressed read back', 'p', c.PressedImageName);
    AssertEquals('disabled read back', 'd', c.DisabledImageName);
    AssertEquals('selected read back', 's', c.SelectedImageName);
  finally
    c.Free;
    b.Free;
    owner.Free;
    FreeList(list);
  end;
end;

procedure TGlyphButtonStateImagesTest.TestAListWithoutNamesStreamsTheIndex;
var
  list: TImageList;
  bmp: TBitmap;
  b, c: TStateButton;
  txt: string;
  i: Integer;
begin
  list := TImageList.Create(nil);
  b := TStateButton.Create(nil);
  c := TStateButton.Create(nil);
  bmp := TBitmap.Create;
  try
    list.Width := 16;
    list.Height := 16;
    bmp.SetSize(16, 16);
    for i := 1 to 4 do list.Add(bmp, nil);
    b.Images := list;
    b.ImageIndex := 0;
    b.HotImageIndex := 3;
    AssertEquals('no names: the index is the picture', 3, b.Source([tysHover]).ImageIndex);
    txt := StreamToText(b);
    AssertTrue('the index is written: ' + txt, Pos('HotImageIndex = 3', txt) > 0);
    ReadFromText(txt, c);
    AssertEquals('and read back', 3, c.HotImageIndex);
  finally
    bmp.Free;
    c.Free;
    b.Free;
    list.Free;
  end;
end;

procedure TGlyphButtonStateImagesTest.TestAFreedListLetsTheStatesGo;
var
  list: TTyVirtualImageList;
  b: TStateButton;
  coll: TTyCustomImageCollection;
  src: TTyGlyphSource;
begin
  b := StateSetup(list);
  try
    coll := list.Collection;
    list.Free;
    list := nil;
    coll.Free;
    AssertTrue('the button let go', b.Images = nil);
    src := b.Source([tysHover]);
    AssertTrue('so did the hot picture', src.Images = nil);
    AssertEquals('which draws nothing', -1, src.ImageIndex);
    AssertEquals('the name is kept for the next list', 'h', b.HotImageName);
  finally
    b.Free;
  end;
end;

procedure TGlyphButtonStateImagesTest.TestEveryGlyphButtonPublishesThem;
const
  Props: array[0..7] of string = ('HotImageName', 'HotImageIndex', 'PressedImageName',
    'PressedImageIndex', 'DisabledImageName', 'DisabledImageIndex', 'SelectedImageName',
    'SelectedImageIndex');
var
  i: Integer;
begin
  for i := 0 to High(Props) do
  begin
    AssertTrue('TTyGlyphButton.' + Props[i], IsPublishedProp(TTyGlyphButton, Props[i]));
    AssertTrue('TTySpeedButton.' + Props[i], IsPublishedProp(TTySpeedButton, Props[i]));
    AssertTrue('TTyGlyphContainerButton.' + Props[i],
      IsPublishedProp(TTyGlyphContainerButton, Props[i]));
  end;
  AssertTrue('Kind on the TBitBtn of the library', IsPublishedProp(TTyGlyphButton, 'Kind'));
  AssertTrue('DefaultCaption', IsPublishedProp(TTyGlyphButton, 'DefaultCaption'));
end;

{ ---- #417 ------------------------------------------------------------------- }

{ AButton (any glyph button) icon-only with a 16 px icon from AList item 0, in CTheme (red text
  on black), rendered. }
function RenderIconOf(AButton: TTyGlyphButtonBase; ACtl: TTyStyleController;
  AList: TCustomImageList): TBGRABitmap;
var
  bmp: TBitmap;
begin
  AButton.Controller := ACtl;
  AButton.Font.PixelsPerInch := 96;
  AButton.ShowCaption := False;
  AButton.GlyphSize := 16;
  AButton.SetBounds(0, 0, 40, 28);
  AButton.Images := AList;
  AButton.ImageIndex := 0;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(40, 28);
    bmp.Canvas.Brush.Color := clBlack;
    bmp.Canvas.FillRect(0, 0, 40, 28);
    TRenderCrack(AButton).RenderTo(bmp.Canvas, Rect(0, 0, 40, 28), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

procedure TGlyphButtonColourImagesTest.TestEveryGlyphButtonKeepsAnImagesColours;
const
  Classes_: array[0..2] of TControlClass = (TTyGlyphButton, TTySpeedButton,
    TTyGlyphContainerButton);
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TTyGlyphButtonBase;
  img: TBGRABitmap;
  i: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  list := MakeList(['sq'], GREEN, []);
  try
    ctl.LoadThemeCss(CTheme + ' TySpeedButton { background: #000000; color: #FF0000; ' +
      'border-width: 0px; padding: 4px; } TyGlyphContainerButton { background: #000000; ' +
      'color: #FF0000; border-width: 0px; padding: 4px; }');
    for i := 0 to High(Classes_) do
    begin
      b := TTyGlyphButtonBase(Classes_[i].Create(nil));
      img := nil;
      try
        img := RenderIconOf(b, ctl, list);
        AssertTrue(b.ClassName + ': the image in its own green', CountNear(img, 0, 200, 0) >= 150);
        AssertEquals(b.ClassName + ': not in the text colour', 0, CountNear(img, 255, 0, 0));
      finally
        img.Free;
        b.Free;
      end;
    end;
  finally
    FreeList(list);
    ctl.Free;
  end;
end;

procedure TGlyphButtonColourImagesTest.TestAPlainLCLListKeepsItsColours;
const
  Classes_: array[0..2] of TControlClass = (TTyGlyphButton, TTySpeedButton,
    TTyGlyphContainerButton);
var
  ctl: TTyStyleController;
  list: TImageList;
  bmp: TBitmap;
  b: TTyGlyphButtonBase;
  img: TBGRABitmap;
  i: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  list := TImageList.Create(nil);
  bmp := TBitmap.Create;
  try
    ctl.LoadThemeCss(CTheme + ' TySpeedButton { background: #000000; color: #FF0000; ' +
      'border-width: 0px; padding: 4px; } TyGlyphContainerButton { background: #000000; ' +
      'color: #FF0000; border-width: 0px; padding: 4px; }');
    list.Width := 16;
    list.Height := 16;
    bmp.SetSize(16, 16);
    bmp.Canvas.Brush.Color := RGBToColor(0, 0, 220);
    bmp.Canvas.FillRect(0, 0, 16, 16);
    list.Add(bmp, nil);
    for i := 0 to High(Classes_) do
    begin
      b := TTyGlyphButtonBase(Classes_[i].Create(nil));
      img := nil;
      try
        img := RenderIconOf(b, ctl, list);
        AssertTrue(b.ClassName + ': the LCL image in its own blue',
          CountNear(img, 0, 0, 220) >= 150);
        AssertEquals(b.ClassName + ': not in the text colour', 0, CountNear(img, 255, 0, 0));
      finally
        img.Free;
        b.Free;
      end;
    end;
  finally
    bmp.Free;
    list.Free;
    ctl.Free;
  end;
end;

procedure TGlyphButtonColourImagesTest.TestTintImagesStillTakesTheInk;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TTyGlyphButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  list := MakeList(['sq'], GREEN, []);
  b := TTyGlyphButton.Create(nil);
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    list.TintImages := True;   // a mask: drawn in the button's ink, as a font glyph is
    img := RenderIconOf(b, ctl, list);
    AssertTrue('the mask in the text colour', CountNear(img, 255, 0, 0) >= 150);
    AssertEquals('none of its own green', 0, CountNear(img, 0, 200, 0));
  finally
    img.Free;
    b.Free;
    FreeList(list);
    ctl.Free;
  end;
end;

{ ---- #419 ------------------------------------------------------------------- }

procedure TGlyphButtonKindTest.TestKindSetsCaptionModalResultAndRoles;
var
  b: TStateButton;
begin
  b := TStateButton.Create(nil);
  try
    b.Kind := bkOK;
    AssertEquals('the OK caption', rsTyKindBtnOK, b.Caption);
    AssertEquals('mrOK', mrOK, b.ModalResult);
    AssertTrue('OK is the default button', b.Default);
    AssertFalse('and not the cancel one', b.Cancel);
    AssertTrue('the caption is the kind''s', b.DefaultCaption);
    b.Kind := bkCancel;
    AssertEquals('the Cancel caption', rsTyKindBtnCancel, b.Caption);
    AssertEquals('mrCancel', mrCancel, b.ModalResult);
    AssertFalse('Cancel is not the default button', b.Default);
    AssertTrue('Esc clicks Cancel', b.Cancel);
    AssertTrue('so the button wants Esc', b.WantsDialogKey(VK_ESCAPE));
    b.Kind := bkYes;
    AssertTrue('Yes is the default', b.Default);
    AssertFalse('Yes is no cancel', b.Cancel);
    AssertEquals('mrYes', mrYes, b.ModalResult);
    b.Kind := bkNo;
    AssertTrue('No is a cancel', b.Cancel);
    AssertEquals('mrNo', mrNo, b.ModalResult);
    b.Kind := bkClose;
    AssertEquals('mrClose, as LCL', mrClose, b.ModalResult);
    AssertFalse('Close: no default', b.Default);
    AssertFalse('Close: no cancel', b.Cancel);
    b.Kind := bkHelp;
    AssertEquals('Help closes nothing', mrNone, b.ModalResult);
    AssertEquals('the Help caption', rsTyKindBtnHelp, b.Caption);
  finally
    b.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestEveryKindHasACaption;
var
  b: TStateButton;
  k: TBitBtnKind;
begin
  b := TStateButton.Create(nil);
  try
    AssertEquals('bkCustom has none', '', b.KindCaption(bkCustom));
    for k := Succ(bkCustom) to High(TBitBtnKind) do
    begin
      b.Kind := k;
      AssertTrue('a caption for ' + IntToStr(Ord(k)), b.Caption <> '');
      AssertEquals('the kind''s', b.KindCaption(k), b.Caption);
      AssertEquals('LCL''s modal result for ' + IntToStr(Ord(k)),
        Integer(BitBtnModalResults[k]), Integer(b.ModalResult));
    end;
    AssertEquals('Retry', rsTyKindBtnRetry, b.KindCaption(bkRetry));
    AssertEquals('Abort', rsTyKindBtnAbort, b.KindCaption(bkAbort));
    AssertEquals('Ignore', rsTyKindBtnIgnore, b.KindCaption(bkIgnore));
    AssertEquals('All', rsTyKindBtnAll, b.KindCaption(bkAll));
    AssertEquals('No to all', rsTyKindBtnNoToAll, b.KindCaption(bkNoToAll));
    AssertEquals('Yes to all', rsTyKindBtnYesToAll, b.KindCaption(bkYesToAll));
    AssertEquals('No', rsTyKindBtnNo, b.KindCaption(bkNo));
    AssertEquals('Yes', rsTyKindBtnYes, b.KindCaption(bkYes));
    AssertEquals('Close', rsTyKindBtnClose, b.KindCaption(bkClose));
  finally
    b.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestEveryKindDrawsAnIcon;
var
  ctl: TTyStyleController;
  b: TStateButton;
  img: TBGRABitmap;
  k: TBitBtnKind;
  ink: Integer;
  seen: array[TBitBtnKind] of Integer;
  j: TBitBtnKind;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewButton(ctl);
    AssertFalse('bkCustom with no picture: no icon', b.CanShowGlyph);
    for k := Succ(bkCustom) to High(TBitBtnKind) do
    begin
      b.Kind := k;
      AssertTrue('an icon slot for ' + IntToStr(Ord(k)), b.CanShowGlyph);
      AssertTrue('the kind''s icon', b.KindGlyphShown);
      FreeAndNil(img);
      img := RenderOf(b);
      ink := CountNear(img, 255, 0, 0, 120);
      seen[k] := ink;
      AssertTrue(Format('kind %d draws its icon in the ink (%d px)', [Ord(k), ink]), ink >= 12);
    end;
    { Not one shape for all: the icons differ (pairs that share one are allowed). }
    for k := Succ(bkCustom) to High(TBitBtnKind) do
      for j := Succ(bkCustom) to High(TBitBtnKind) do
        if (k = bkOK) and (j in [bkCancel, bkHelp, bkRetry, bkIgnore, bkAll]) then
          AssertTrue(Format('OK and kind %d look different', [Ord(j)]), seen[k] <> seen[j]);
  finally
    img.Free;
    b.Free;
    ctl.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestAnImageOfItsOwnWinsOverTheKindsIcon;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TStateButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  list := MakeList(['sq'], GREEN, []);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewButton(ctl);
    b.Kind := bkOK;
    b.Images := list;
    b.ImageName := 'sq';
    AssertFalse('the kind''s icon gives way', b.KindGlyphShown);
    img := RenderOf(b);
    AssertTrue('the image is drawn', CountNear(img, 0, 200, 0) >= 200);
    AssertEquals('and no ink icon', 0, CountNear(img, 255, 0, 0, 120));
    b.ImageName := '';
    AssertTrue('without it the kind''s icon is back', b.KindGlyphShown);
  finally
    img.Free;
    b.Free;
    FreeList(list);
    ctl.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestCustomChangesNothing;
var
  b: TStateButton;
begin
  b := TStateButton.Create(nil);
  try
    b.Caption := 'Go';
    b.ModalResult := mrRetry;
    b.Default := True;
    b.Kind := bkOK;
    b.Kind := bkCustom;
    AssertEquals('caption kept', rsTyKindBtnOK, b.Caption);
    AssertFalse('the caption is not the kind''s any more', b.DefaultCaption);
    AssertEquals('modal result kept', mrOK, b.ModalResult);
    AssertFalse('no icon', b.KindGlyphShown);
  finally
    b.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestTheKindsCaptionIsNotStoredAndComesBack;
var
  b, c: TStateButton;
  txt: string;
begin
  b := TStateButton.Create(nil);
  c := TStateButton.Create(nil);
  try
    b.Kind := bkCancel;
    txt := StreamToText(b);
    AssertTrue('Kind written: ' + txt, Pos('Kind = bkCancel', txt) > 0);
    AssertTrue('DefaultCaption written', Pos('DefaultCaption = True', txt) > 0);
    AssertEquals('the caption is not', 0, Pos('Caption = ''', txt));
    ReadFromText(txt, c);
    AssertEquals('read back: the kind', Ord(bkCancel), Ord(c.Kind));
    AssertEquals('and the kind''s caption, in the running language', rsTyKindBtnCancel, c.Caption);
    AssertTrue('still the kind''s', c.DefaultCaption);
    AssertEquals('ModalResult', mrCancel, c.ModalResult);
    AssertTrue('Cancel', c.Cancel);
  finally
    c.Free;
    b.Free;
  end;
end;

{ A form whose DefaultCaption comes before its Kind (written by another tool, or by a class that
  publishes them the other way round): the caption is put in once the form is read (Loaded). }
procedure TGlyphButtonKindTest.TestTheKindsCaptionComesBackWhicheverIsReadFirst;
var
  c: TStateButton;
begin
  c := TStateButton.Create(nil);
  try
    ReadFromText('object B: TStateButton'#10'  DefaultCaption = True'#10'  Kind = bkRetry'#10 +
      'end'#10, c);
    AssertEquals('the kind''s caption', rsTyKindBtnRetry, c.Caption);
    AssertTrue('still the kind''s', c.DefaultCaption);
  finally
    c.Free;
  end;
end;

{ The kinds drawn as a ring carry their mark in the ring's middle (the question mark, the cross,
  the stroke through it): a ring alone would say nothing. The icon-only 16 px slot of NewButton
  is (12, 6)-(28, 22); its middle is a few pixels round (20, 14). }
procedure TGlyphButtonKindTest.TestTheRingedKindsMarkTheirMiddle;
const
  Ringed: array[0..3] of TBitBtnKind = (bkHelp, bkNo, bkAbort, bkNoToAll);
var
  ctl: TTyStyleController;
  b: TStateButton;
  img: TBGRABitmap;
  i, x, y, ink: Integer;
  p: TBGRAPixel;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewButton(ctl);
    for i := 0 to High(Ringed) do
    begin
      b.Kind := Ringed[i];
      FreeAndNil(img);
      img := RenderOf(b);
      ink := 0;
      for y := 12 to 17 do
        for x := 18 to 22 do
        begin
          p := img.GetPixel(x, y);
          if (p.red > 100) and (p.green < 100) then Inc(ink);
        end;
      AssertTrue(Format('kind %d marks the middle of its ring (%d px)', [Ord(Ringed[i]), ink]),
        ink >= 2);
    end;
  finally
    img.Free;
    b.Free;
    ctl.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestAHandWrittenCaptionIsStored;
var
  b, c: TStateButton;
  txt: string;
begin
  b := TStateButton.Create(nil);
  c := TStateButton.Create(nil);
  try
    b.Kind := bkOK;
    b.Caption := 'Go';
    AssertFalse('a caption of its own', b.DefaultCaption);
    txt := StreamToText(b);
    AssertTrue('written: ' + txt, Pos('Caption = ''Go''', txt) > 0);
    ReadFromText(txt, c);
    AssertEquals('read back', 'Go', c.Caption);
    AssertFalse('and not the kind''s', c.DefaultCaption);
  finally
    c.Free;
    b.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestDefaultCaptionPutsTheKindsCaptionBack;
var
  b: TStateButton;
begin
  b := TStateButton.Create(nil);
  try
    b.Kind := bkRetry;
    b.Caption := 'Again';
    b.DefaultCaption := True;
    AssertEquals('the kind''s caption is back', rsTyKindBtnRetry, b.Caption);
    AssertTrue('and it stays the kind''s', b.DefaultCaption);
  finally
    b.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestReadingAFormKeepsItsOwnValues;
var
  c: TStateButton;
begin
  c := TStateButton.Create(nil);
  try
    { A form that has its own ModalResult and caption beside the kind: reading the kind does
      not overwrite them (the setter sets them only outside a read). }
    ReadFromText('object B: TStateButton'#10'  Kind = bkOK'#10'  ModalResult = 4'#10 +
      '  Caption = ''Fine'''#10'end'#10, c);
    AssertEquals('the form''s ModalResult', 4, c.ModalResult);
    AssertEquals('the form''s caption', 'Fine', c.Caption);
    AssertFalse('Default as the form had it (not written: False)', c.Default);
    AssertTrue('the kind is read', c.Kind = bkOK);
  finally
    c.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestCloseClosesTheFormInsteadOfClicking;
var
  f: TForm;
  b: TStateButton;
  w: TCloseWatch;
begin
  f := TForm.CreateNew(nil);
  w := TCloseWatch.Create;
  try
    f.OnCloseQuery := @w.Query;
    b := TStateButton.Create(f);
    b.Parent := f;
    b.OnClick := @b.CountClick;
    b.Kind := bkClose;
    b.ModalResult := mrNone;
    b.Click;
    AssertEquals('the form was asked to close', 1, w.Queries);
    AssertEquals('and the button did not click', 0, b.Clicks);
    b.Kind := bkOK;
    b.Click;
    AssertEquals('another kind clicks', 1, b.Clicks);
    AssertEquals('and closes nothing itself', 1, w.Queries);
  finally
    w.Free;
    f.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestHelpWithAHandlerClicks;
var
  b: TStateButton;
begin
  b := TStateButton.Create(nil);
  try
    b.Kind := bkHelp;
    b.OnClick := @b.CountClick;
    b.Click;
    AssertEquals('a help button with a handler clicks (LCL)', 1, b.Clicks);
  finally
    b.Free;
  end;
end;

procedure TGlyphButtonKindTest.TestHelpWithoutAHandlerShowsHelp;
var
  b: TStateButton;
begin
  b := TStateButton.Create(nil);
  try
    b.Kind := bkHelp;
    b.Click;
    AssertEquals('a help button nobody handles shows the help (VCL)', 1, b.Helps);
    b.Kind := bkOK;
    b.Click;
    AssertEquals('another kind does not', 1, b.Helps);
  finally
    b.Free;
  end;
end;

{ DefaultCaption on a bkCustom button has no kind caption to put back: the button's own caption
  must still be written, or the form reloads it blank. }
procedure TGlyphButtonKindTest.TestADefaultCaptionOnACustomButtonIsKept;
var
  b, c: TStateButton;
  txt: string;
begin
  b := TStateButton.Create(nil);
  c := TStateButton.Create(nil);
  try
    b.Caption := 'Go';
    b.DefaultCaption := True;
    AssertEquals('the caption stays', 'Go', b.Caption);
    txt := StreamToText(b);
    AssertTrue('the caption is written: ' + txt, Pos('Caption = ''Go''', txt) > 0);
    ReadFromText(txt, c);
    AssertEquals('and reads back', 'Go', c.Caption);
  finally
    c.Free;
    b.Free;
  end;
end;

{ LCL's TBitBtn kinds carry access keys (lclstrconsts rsMb*); the message dialogs' captions do
  not, so the kinds have strings of their own. }
procedure TGlyphButtonKindTest.TestKindCaptionsCarryLCLsAccessKeys;
const
  Keyed: array[0..8] of TBitBtnKind = (bkOK, bkYes, bkNo, bkHelp, bkClose, bkRetry, bkIgnore,
    bkAll, bkYesToAll);
var
  b: TStateButton;
  i: Integer;
begin
  b := TStateButton.Create(nil);
  try
    for i := 0 to High(Keyed) do
      AssertTrue(Format('kind %d has an access key: %s', [Ord(Keyed[i]), b.KindCaption(Keyed[i])]),
        Pos('&', b.KindCaption(Keyed[i])) > 0);
    AssertEquals('as LCL', '&Yes', rsTyKindBtnYes);
    AssertEquals('as LCL', 'Yes to &All', rsTyKindBtnYesToAll);
    AssertEquals('the dialogs keep theirs', 'Yes', rsMsgBtnYes);
    b.Kind := bkYes;
    AssertTrue('the button answers Alt+Y', b.ShowAccelChar and (Pos('&Y', b.Caption) = 1));
  finally
    b.Free;
  end;
end;

initialization
  RegisterClass(TStateButton);
  RegisterTest(TGlyphButtonStateImagesTest);
  RegisterTest(TGlyphButtonColourImagesTest);
  RegisterTest(TGlyphButtonKindTest);
end.
