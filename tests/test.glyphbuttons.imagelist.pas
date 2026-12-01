unit test.glyphbuttons.imagelist;
{$mode objfpc}{$H+}

{ #308: the glyph buttons, the tool bar and the ribbon backstage take their icons from an image
  list (TCustomImageList), as every other control of the library does.

  * TWrongClassReferenceTest -- what FPC's reader does with a 3.x form that names an image
    COLLECTION for one of these properties (reproduced first, on a class of the test's own),
    and the guard that keeps it out: nothing stored, nothing dangling, one message per form
    at design time.
  * TGlyphButtonImageListTest -- name and index through the list, the colours, the disabled fade,
    the list's own change notification, an action's ImageIndex.
  * TToolBarImageListTest -- the bar's Hot / Disabled lists by name and by index.
  * TBackstageImageListTest -- a name the list lacks falls back to the icon font. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms, ImgList, ActnList,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Form,
  tyControls.IconFont, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.GlyphButtons, tyControls.ToolBar, tyControls.RibbonBackstage,
  tyControls.Icons.Lucide;

type
  TWrongClassReferenceTest = class(TTestCase)
  published
    procedure TestFpcAssignsAWrongClassReferenceUnchecked;
    procedure TestA3xFormLoadsWithTheReferencesDropped;
    procedure TestAtDesignTimeTheFormIsToldOnce;
    procedure TestARealListStillLoads;
  end;

  TGlyphButtonImageListTest = class(TTestCase)
  published
    procedure TestTheNameSurvivesReorderingTheList;
    procedure TestAListWithoutNamesDrawsByIndex;
    procedure TestANameTheListLacksLeavesTheFont;
    procedure TestTheImageKeepsItsOwnColours;
    procedure TestADisabledButtonFadesTheImage;
    procedure TestAChangedListRepaintsTheButton;
    procedure TestAFreedListIsLetGo;
    procedure TestAnActionsImageIndexReachesTheButton;
    procedure TestAnIndexWrittenThenANameTheNameWins;
  end;

  TToolBarImageListTest = class(TTestCase)
  published
    procedure TestHotByNameWhenBothListsHaveNames;
    procedure TestHotByIndexOnAListWithoutNames;
    procedure TestANamedToolOnANamedListLackingItGetsNoAlternate;
    procedure TestDisabledArtIsNotFadedAgain;
  end;

  TBackstageImageListTest = class(TTestCase)
  published
    procedure TestANameTheListLacksComesFromTheFont;
  end;

implementation

const
  GREEN: TBGRAPixel = (blue: 0; green: 200; red: 0; alpha: 255);

type
  { A component of the test's own whose image-list property is a bare field: what the reader
    does with no setter in the way. }
  TRawHost = class(TComponent)
  private
    FImages: TCustomImageList;
  published
    property Images: TCustomImageList read FImages write FImages;
  end;

  { A form that counts its design-time warnings instead of showing them. }
  TWarnForm = class(TTyForm)
  protected
    procedure ShowDesignWarning(const AText: string); override;
  public
    Warnings: Integer;
    LastText: string;
    procedure Design;
  end;

  TCountingButton = class(TTyGlyphButton)
  public
    Invalidates: Integer;
    procedure Invalidate; override;
    function Source(AStates: TTyStateSet): TTyGlyphSource;
    procedure Render(ACanvas: TCanvas; W, H: Integer);
  end;

  TToolAccess = class(TTyToolButton)
  public
    function Source(AStates: TTyStateSet): TTyGlyphSource;
  end;

  TBackstageAccess = class(TTyRibbonBackstage)
  public
    procedure Render(ACanvas: TCanvas; W, H: Integer);
  end;

procedure TWarnForm.ShowDesignWarning(const AText: string);
begin
  Inc(Warnings);
  LastText := AText;
end;

procedure TWarnForm.Design;
begin
  SetDesigning(True, True);
end;

procedure TCountingButton.Invalidate;
begin
  Inc(Invalidates);
  inherited Invalidate;
end;

function TCountingButton.Source(AStates: TTyStateSet): TTyGlyphSource;
begin
  Result := GetGlyphSource(AStates);
end;

procedure TCountingButton.Render(ACanvas: TCanvas; W, H: Integer);
begin
  RenderTo(ACanvas, Rect(0, 0, W, H), 96);
end;

function TToolAccess.Source(AStates: TTyStateSet): TTyGlyphSource;
begin
  Result := GetGlyphSource(AStates);
end;

procedure TBackstageAccess.Render(ACanvas: TCanvas; W, H: Integer);
begin
  RenderTo(ACanvas, Rect(0, 0, W, H), 96);
end;

procedure ReadText(const AText: string; ARoot: TComponent);
var
  txt: TStringStream;
  bin: TMemoryStream;
begin
  txt := TStringStream.Create(AText);
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(ARoot);
  finally
    bin.Free;
    txt.Free;
  end;
end;

{ A list over a collection of solid AColor squares, one per name, in that order. }
function SquareList(AOwner: TComponent; const ANames: array of string;
  AColor: TBGRAPixel): TTyVirtualImageList;
var
  coll: TTyImageCollection;
  m: TBGRABitmap;
  i: Integer;
begin
  coll := TTyImageCollection.Create(AOwner);
  m := TBGRABitmap.Create(32, 32, AColor);
  try
    for i := 0 to High(ANames) do coll.AddBitmap(ANames[i], m);
  finally
    m.Free;
  end;
  Result := TTyVirtualImageList.Create(AOwner);
  Result.Collection := coll;
  for i := 0 to High(ANames) do Result.Names.Add(ANames[i]);
end;

{ A plain LCL list of ACount 16 px images: no names. }
function PlainList(AOwner: TComponent; ACount: Integer): TImageList;
var
  bmp: TBitmap;
  i: Integer;
begin
  Result := TImageList.Create(AOwner);
  Result.Width := 16;
  Result.Height := 16;
  bmp := TBitmap.Create;
  try
    bmp.SetSize(16, 16);
    bmp.Canvas.Brush.Color := clLime;
    bmp.Canvas.FillRect(0, 0, 16, 16);
    for i := 1 to ACount do Result.Add(bmp, nil);
  finally
    bmp.Free;
  end;
end;

const
  C3xForm =
    'object Root: TWarnForm'#10 +
    '  object Btn: TTyGlyphButton'#10 +
    '    Images = Pics'#10 +
    '    ImageName = ''save'''#10 +
    '  end'#10 +
    '  object Tool: TTyToolButton'#10 +
    '    Images = Pics'#10 +
    '  end'#10 +
    '  object Bar: TTyToolBar'#10 +
    '    Images = Pics'#10 +
    '    HotImages = Pics'#10 +
    '    DisabledImages = Pics'#10 +
    '  end'#10 +
    '  object Bs: TTyRibbonBackstage'#10 +
    '    Images = Pics'#10 +
    '  end'#10 +
    '  object Pics: TTyImageCollection'#10 +
    '  end'#10 +
    'end'#10;

{ ---- TWrongClassReferenceTest -------------------------------------------- }

{ Facts G, reproduced: the reader resolves `Images = Pics` by name and hands the component to
  the property as it is -- no `is` test anywhere on the way. A bare field ends up holding an
  image COLLECTION typed as an image list. This is what the setters have to guard against. }
procedure TWrongClassReferenceTest.TestFpcAssignsAWrongClassReferenceUnchecked;
var
  host: TRawHost;
  pics: TComponent;
begin
  host := TRawHost.Create(nil);
  try
    ReadText('object Host: TRawHost'#10'  Images = Pics'#10 +
      '  object Pics: TTyImageCollection'#10'  end'#10'end'#10, host);
    pics := host.FindComponent('Pics');
    AssertNotNull('the collection was read', pics);
    AssertTrue('and the reader put it into the image-list property unchecked',
      TObject(host.Images) = pics);
    AssertFalse('although it is no image list', TObject(host.Images) is TCustomImageList);
  finally
    host.Free;
  end;
end;

procedure TWrongClassReferenceTest.TestA3xFormLoadsWithTheReferencesDropped;
var
  f: TWarnForm;
  btn: TTyGlyphButton;
  tool: TTyToolButton;
  bar: TTyToolBar;
  bs: TTyRibbonBackstage;
begin
  f := TWarnForm.CreateNew(nil);
  try
    ReadText(C3xForm, f);
    btn := f.FindComponent('Btn') as TTyGlyphButton;
    tool := f.FindComponent('Tool') as TTyToolButton;
    bar := f.FindComponent('Bar') as TTyToolBar;
    bs := f.FindComponent('Bs') as TTyRibbonBackstage;
    AssertTrue('the glyph button''s Images stays empty', btn.Images = nil);
    AssertEquals('its ImageName is kept for the list the user adds', 'save', btn.ImageName);
    AssertTrue('the tool button''s too', tool.Images = nil);
    AssertTrue('the bar''s Images', bar.Images = nil);
    AssertTrue('HotImages', bar.HotImages = nil);
    AssertTrue('DisabledImages', bar.DisabledImages = nil);
    AssertTrue('the backstage''s Images', bs.Images = nil);
    AssertEquals('at run time nobody is told', 0, f.Warnings);
    { Nothing dangling: the collection goes first, then everything paints and goes. }
    f.FindComponent('Pics').Free;
    btn.Invalidate;
    bar.Invalidate;
  finally
    f.Free;
  end;
end;

procedure TWrongClassReferenceTest.TestAtDesignTimeTheFormIsToldOnce;
var
  f: TWarnForm;
begin
  f := TWarnForm.CreateNew(nil);
  try
    f.Design;
    ReadText(C3xForm, f);
    AssertEquals('nothing is shown while the form is read', 0, f.Warnings);
    TyFlushImageListWarnings;
    AssertEquals('then ONE message for the form', 1, f.Warnings);
    AssertTrue('naming the button''s reference: ' + f.LastText,
      Pos('Btn.Images = Pics (TTyImageCollection)', f.LastText) > 0);
    AssertTrue('and the bar''s alternates', Pos('Bar.HotImages = Pics', f.LastText) > 0);
    AssertTrue('and the backstage''s', Pos('Bs.Images = Pics', f.LastText) > 0);
    AssertTrue('and saying what to do', Pos('TTyVirtualImageList', f.LastText) > 0);
    TyFlushImageListWarnings;
    AssertEquals('and only once', 1, f.Warnings);
  finally
    f.Free;
  end;
end;

procedure TWrongClassReferenceTest.TestARealListStillLoads;
var
  f: TWarnForm;
  btn: TTyGlyphButton;
begin
  f := TWarnForm.CreateNew(nil);
  try
    f.Design;
    ReadText('object Root: TWarnForm'#10 +
      '  object Btn: TTyGlyphButton'#10'    Images = List'#10'    ImageName = ''save'''#10'  end'#10 +
      '  object List: TTyVirtualImageList'#10'    Names.Strings = ('#10'      ''save'''#10'    )'#10'  end'#10 +
      'end'#10, f);
    btn := f.FindComponent('Btn') as TTyGlyphButton;
    AssertTrue('a list is taken', btn.Images = f.FindComponent('List'));
    AssertEquals('and resolves the name', 0, btn.ImageIndex);
    TyFlushImageListWarnings;
    AssertEquals('with nothing to say', 0, f.Warnings);
  finally
    f.Free;
  end;
end;

{ ---- TGlyphButtonImageListTest --------------------------------------------------- }

procedure TGlyphButtonImageListTest.TestTheNameSurvivesReorderingTheList;
var
  list: TTyVirtualImageList;
  b: TTyGlyphButton;
begin
  list := SquareList(nil, ['a', 'b'], GREEN);
  b := TTyGlyphButton.Create(nil);
  try
    b.Images := list;
    b.ImageName := 'b';
    AssertEquals('the name is resolved by the list', 1, b.ImageIndex);
    list.Names.Text := 'b'#10'a';
    AssertEquals('re-ordered, the button still shows b', 'b', b.ImageName);
    AssertEquals('which is now at 0', 0, b.ImageIndex);
    b.ImageIndex := 1;
    AssertEquals('an index write stores the NAME it points at', 'a', b.ImageName);
    AssertFalse('so the index does not stream', IsStoredProp(b, 'ImageIndex'));
  finally
    b.Free;
    list.Collection.Free;
    list.Free;
  end;
end;

procedure TGlyphButtonImageListTest.TestAListWithoutNamesDrawsByIndex;
var
  il: TImageList;
  b: TCountingButton;
  src: TTyGlyphSource;
begin
  il := PlainList(nil, 3);
  b := TCountingButton.Create(nil);
  try
    b.ImageIndex := 2;                 // before the list: remembered
    b.Images := il;
    AssertEquals('a list without names keeps no name', '', b.ImageName);
    AssertEquals('the index is the icon', 2, b.ImageIndex);
    AssertTrue('and it is an icon', b.CanShowGlyph);
    src := b.Source([]);
    AssertEquals('drawn from that index', 2, src.ImageIndex);
    AssertTrue('so the index streams', IsStoredProp(b, 'ImageIndex'));
    b.ImageIndex := 3;
    AssertFalse('an index past the end is no icon', b.CanShowGlyph);
  finally
    b.Free;
    il.Free;
  end;
end;

procedure TGlyphButtonImageListTest.TestANameTheListLacksLeavesTheFont;
var
  list: TTyVirtualImageList;
  b: TCountingButton;
  src: TTyGlyphSource;
begin
  list := SquareList(nil, ['a'], GREEN);
  b := TCountingButton.Create(nil);
  try
    b.Images := list;
    b.ImageName := 'zzz';
    AssertFalse('a name the list does not have is no icon', b.CanShowGlyph);
    b.IconFont := TyLucideFont;
    b.GlyphName := TyIconHouse;
    AssertTrue('the font glyph is', b.CanShowGlyph);
    src := b.Source([]);
    AssertEquals('and no image is drawn over it', -1, src.ImageIndex);
    b.ImageName := 'a';
    AssertEquals('a name the list has wins over the font', 0, b.Source([]).ImageIndex);
  finally
    b.Free;
    list.Collection.Free;
    list.Free;
  end;
end;

{ Count the pixels of AImg close to AColor. }
function CountNear(AImg: TBGRABitmap; R, G, B: Byte): Integer;
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  Result := 0;
  for y := 0 to AImg.Height - 1 do
    for x := 0 to AImg.Width - 1 do
    begin
      p := AImg.GetPixel(x, y);
      if (Abs(p.red - R) < 30) and (Abs(p.green - G) < 30) and (Abs(p.blue - B) < 30) then
        Inc(Result);
    end;
end;

function RenderButton(B: TCountingButton): TBGRABitmap;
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

function IconButton(ACtl: TTyStyleController; AList: TCustomImageList): TCountingButton;
begin
  Result := TCountingButton.Create(nil);
  Result.Controller := ACtl;
  Result.Font.PixelsPerInch := 96;
  Result.ShowCaption := False;
  Result.GlyphSize := 16;
  Result.SetBounds(0, 0, 40, 28);
  Result.Images := AList;
  Result.ImageName := 'sq';
end;

const
  CBlackTheme = 'TyButton { background: #000000; color: #FF0000; border-width: 0px; ' +
    'padding: 4px; font-size: 12px; } TyButton:disabled { color: #FF0000; opacity: 1; }';

{ The library's one rule: an image of a collection keeps its own colours; the button no longer
  flat-tints it to its text colour (it did until 4.0). Red with the 3.x tint. }
procedure TGlyphButtonImageListTest.TestTheImageKeepsItsOwnColours;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TCountingButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  list := SquareList(nil, ['sq'], GREEN);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CBlackTheme);
    b := IconButton(ctl, list);
    b.GlyphColor := TyRGB(0, 0, 255);
    img := RenderButton(b);
    AssertTrue('the square is drawn in its own green', CountNear(img, 0, 200, 0) >= 200);
    AssertEquals('not in the text colour', 0, CountNear(img, 255, 0, 0));
    AssertEquals('nor in GlyphColor', 0, CountNear(img, 0, 0, 255));
  finally
    img.Free;
    b.Free;
    list.Collection.Free;
    list.Free;
    ctl.Free;
  end;
end;

{ Disabled, the image is faded as a list control fades a disabled row (TyGhostedAlpha): on
  black the green comes out dark (about 110 of 200). Full green with no fade. }
procedure TGlyphButtonImageListTest.TestADisabledButtonFadesTheImage;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TCountingButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  list := SquareList(nil, ['sq'], GREEN);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CBlackTheme);
    b := IconButton(ctl, list);
    b.Enabled := False;
    img := RenderButton(b);
    AssertEquals('no full-strength green is left', 0, CountNear(img, 0, 200, 0));
    { Faded to TyGhostedAlpha over black: well under the full 200, well over nothing (the exact
      value depends on how the layer blends, so a band is asserted). }
    AssertTrue(Format('the faded square is there (centre g=%d)', [img.GetPixel(20, 14).green]),
      CountNear(img, 0, 110, 0) >= 200);
  finally
    img.Free;
    b.Free;
    list.Collection.Free;
    list.Free;
    ctl.Free;
  end;
end;

procedure TGlyphButtonImageListTest.TestAChangedListRepaintsTheButton;
var
  list: TTyVirtualImageList;
  b: TCountingButton;
  n: Integer;
begin
  list := SquareList(nil, ['a', 'b'], GREEN);
  b := TCountingButton.Create(nil);
  try
    b.Images := list;
    b.ImageName := 'c';
    AssertFalse('no c yet', b.CanShowGlyph);
    n := b.Invalidates;
    list.Names.Add('c');
    AssertTrue('the list''s change reached the button', b.Invalidates > n);
    AssertTrue('which now has its icon', b.CanShowGlyph);
  finally
    b.Free;
    list.Collection.Free;
    list.Free;
  end;
end;

procedure TGlyphButtonImageListTest.TestAFreedListIsLetGo;
var
  list: TTyVirtualImageList;
  coll: TTyCustomImageCollection;
  b: TCountingButton;
begin
  list := SquareList(nil, ['a'], GREEN);
  coll := list.Collection;
  b := TCountingButton.Create(nil);
  try
    b.Images := list;
    b.ImageName := 'a';
    list.Free;
    AssertTrue('the button let go of the freed list', b.Images = nil);
    AssertFalse('and shows no image', b.CanShowGlyph);
  finally
    b.Free;    // must not touch the freed list through its change link
    coll.Free;
  end;
end;

{ LCL's TToolButton: an action assigned hands over its ImageIndex, and a later change of the
  action follows while the button still shows the action's image. }
procedure TGlyphButtonImageListTest.TestAnActionsImageIndexReachesTheButton;
var
  list: TTyVirtualImageList;
  b: TTySpeedButton;
  act: TAction;
begin
  list := SquareList(nil, ['a', 'b', 'c'], GREEN);
  act := TAction.Create(nil);
  b := TTySpeedButton.Create(nil);
  try
    b.Images := list;
    act.ImageIndex := 1;
    b.Action := act;
    AssertEquals('the action''s image', 'b', b.ImageName);
    act.ImageIndex := 0;
    AssertEquals('follows the action', 'a', b.ImageName);
    b.ImageName := 'c';
    act.ImageIndex := 1;
    AssertEquals('a button showing an image of its own keeps it', 'c', b.ImageName);
  finally
    b.Free;
    act.Free;
    list.Collection.Free;
    list.Free;
  end;
end;

{ An index request a list has not served yet is superseded by a later name: the list arriving
  must not turn the older index into a name over it. }
procedure TGlyphButtonImageListTest.TestAnIndexWrittenThenANameTheNameWins;
var
  list: TTyVirtualImageList;
  b: TTyGlyphButton;
begin
  list := SquareList(nil, ['a', 'b'], GREEN);
  b := TTyGlyphButton.Create(nil);
  try
    b.ImageIndex := 0;       // no list: pending
    b.ImageName := 'b';      // the later write
    b.Images := list;
    AssertEquals('the name written last is the icon', 'b', b.ImageName);
  finally
    b.Free;
    list.Collection.Free;
    list.Free;
  end;
end;

{ ---- TToolBarImageListTest -------------------------------------------------- }

procedure TToolBarImageListTest.TestHotByNameWhenBothListsHaveNames;
var
  f: TForm;
  bar: TTyToolBar;
  t: TToolAccess;
  src: TTyGlyphSource;
begin
  f := TForm.CreateNew(nil);
  try
    bar := TTyToolBar.Create(f);
    bar.Parent := f;
    bar.Images := SquareList(f, ['a', 'b'], GREEN);
    bar.HotImages := SquareList(f, ['b', 'a'], GREEN);   // another order
    t := TToolAccess.Create(f);
    t.Parent := bar;
    t.ImageName := 'b';
    src := t.Source([tysHover]);
    AssertTrue('hover draws the hot list', src.Images = bar.HotImages);
    AssertEquals('at the NAME''s place there, not the index''s', 0, src.ImageIndex);
  finally
    f.Free;
  end;
end;

procedure TToolBarImageListTest.TestHotByIndexOnAListWithoutNames;
var
  f: TForm;
  bar: TTyToolBar;
  t: TToolAccess;
  src: TTyGlyphSource;
begin
  f := TForm.CreateNew(nil);
  try
    bar := TTyToolBar.Create(f);
    bar.Parent := f;
    bar.Images := PlainList(f, 3);
    bar.HotImages := PlainList(f, 2);
    t := TToolAccess.Create(f);
    t.Parent := bar;
    t.ImageIndex := 1;
    src := t.Source([tysHover]);
    AssertTrue('hover draws the hot list', src.Images = bar.HotImages);
    AssertEquals('at the same index, LCL''s way', 1, src.ImageIndex);
    t.ImageIndex := 2;
    src := t.Source([tysHover]);
    AssertTrue('a hot list too short for it is declined, not blank', src.Images = bar.Images);
  finally
    f.Free;
  end;
end;

procedure TToolBarImageListTest.TestANamedToolOnANamedListLackingItGetsNoAlternate;
var
  f: TForm;
  bar: TTyToolBar;
  t: TToolAccess;
  src: TTyGlyphSource;
begin
  f := TForm.CreateNew(nil);
  try
    bar := TTyToolBar.Create(f);
    bar.Parent := f;
    bar.Images := SquareList(f, ['a', 'b'], GREEN);
    bar.HotImages := SquareList(f, ['x', 'y'], GREEN);   // has an index 1, but no 'b'
    t := TToolAccess.Create(f);
    t.Parent := bar;
    t.ImageName := 'b';
    src := t.Source([tysHover]);
    AssertTrue('some other icon at the same index is not an alternate', src.Images = bar.Images);
    AssertEquals('the normal image', 1, src.ImageIndex);
  finally
    f.Free;
  end;
end;

procedure TToolBarImageListTest.TestDisabledArtIsNotFadedAgain;
var
  f: TForm;
  bar: TTyToolBar;
  t: TToolAccess;
begin
  f := TForm.CreateNew(nil);
  try
    bar := TTyToolBar.Create(f);
    bar.Parent := f;
    bar.Images := SquareList(f, ['a'], GREEN);
    bar.DisabledImages := SquareList(f, ['a'], GREEN);
    bar.HotImages := SquareList(f, ['a'], GREEN);
    t := TToolAccess.Create(f);
    t.Parent := bar;
    t.ImageName := 'a';
    AssertTrue('the disabled art is the disabled look', t.Source([tysDisabled]).StateArt);
    AssertFalse('hot art is not', t.Source([tysHover]).StateArt);
    AssertFalse('nor is the normal image', t.Source([]).StateArt);
  finally
    f.Free;
  end;
end;

{ ---- TBackstageImageListTest ------------------------------------------------ }

{ Until 4.0 an assigned Images took every row: a name it lacked drew nothing, and the icon font
  was never asked. A row whose name the list lacks is drawn from the font now -- the same pixels
  as with no list at all -- and a name the list has is drawn from the list. }
function RenderBackstage(const AGlyph: string; AList: TCustomImageList;
  AFont: TTyCustomIconFont): TBGRABitmap;
const
  W = 300; H = 200;
var
  bs: TBackstageAccess;
  bmp: TBitmap;
begin
  bs := TBackstageAccess.Create(nil);
  bmp := TBitmap.Create;
  try
    bs.Commands.Text := 'Command';
    bs.CommandGlyphs.Text := AGlyph;
    bs.Images := AList;
    bs.IconFont := AFont;
    bs.SetBounds(0, 0, W, H);
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(W, H);
    bs.Render(bmp.Canvas, W, H);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
    bs.Free;
  end;
end;

function SamePixels(A, B: TBGRABitmap): Boolean;
var
  x, y: Integer;
begin
  Result := False;
  for y := 0 to A.Height - 1 do
    for x := 0 to A.Width - 1 do
      if A.GetPixel(x, y) <> B.GetPixel(x, y) then Exit;
  Result := True;
end;

procedure TBackstageImageListTest.TestANameTheListLacksComesFromTheFont;
var
  list: TTyVirtualImageList;
  withList, fontOnly, nothing: TBGRABitmap;
begin
  list := SquareList(nil, ['open'], GREEN);
  withList := nil; fontOnly := nil; nothing := nil;
  try
    withList := RenderBackstage(TyIconHouse, list, TyLucideFont);
    fontOnly := RenderBackstage(TyIconHouse, nil, TyLucideFont);
    nothing := RenderBackstage(TyIconHouse, nil, nil);
    AssertFalse('anti-vacuity: the font draws the glyph', SamePixels(fontOnly, nothing));
    AssertTrue('a name the list lacks is the font''s glyph, list or no list',
      SamePixels(withList, fontOnly));
    FreeAndNil(withList);
    withList := RenderBackstage('open', list, TyLucideFont);
    AssertTrue('a name the list has is drawn from the list',
      CountNear(withList, 0, 200, 0) >= 200);
  finally
    withList.Free;
    fontOnly.Free;
    nothing.Free;
    list.Collection.Free;
    list.Free;
  end;
end;

initialization
  RegisterClasses([TRawHost, TWarnForm, TTyImageCollection, TTyVirtualImageList,
    TTyGlyphButton, TTyToolButton, TTyToolBar, TTyRibbonBackstage]);
  RegisterTest(TWrongClassReferenceTest);
  RegisterTest(TGlyphButtonImageListTest);
  RegisterTest(TToolBarImageListTest);
  RegisterTest(TBackstageImageListTest);
end.
