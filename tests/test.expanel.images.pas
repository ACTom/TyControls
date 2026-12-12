unit test.expanel.images;
{$mode objfpc}{$H+}

{ #480: a collapsible panel's header icon and the chevron's end.

  Images + ImageName + ImageIndex put an icon between the chevron and the caption (the 4.0
  image model: the name is the state). A panel in a TTyAccordion with no list of its own draws
  from the accordion's Images. ChevronAlignment = taRightJustify moves the chevron to the
  trailing end, past the action area; right to left mirrors it with the rest. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Panel,
  tyControls.ImageCollection, tyControls.ImageDraw, tyControls.ExPanel, tyControls.Accordion;

type
  TExPanelImagesTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FPanel: TTyExPanel;
    function SquareList(const ANames: array of string; AColor: TBGRAPixel): TTyVirtualImageList;
    function Render(APanel: TTyExPanel): TBGRABitmap;
    function CountColour(ABmp: TBGRABitmap; const R: TRect; AColor: TBGRAPixel): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AFreshPanelHasNoIconAndAChevronAtTheStart;
    procedure TheLayoutWithoutAnIconIsTheOldOne;
    procedure AnIconTakesRoomBeforeTheCaption;
    procedure TheIconIsDrawnInItsBox;
    procedure TheNameIsTheStateAndTheIndexAView;
    procedure AnIndexPastTheListDrawsNothing;
    procedure ASectionDrawsFromTheAccordionsList;
    procedure ItsOwnListWinsOverTheAccordions;
    procedure TheAccordionLetsGoOfAFreedList;
    procedure TheChevronCanGoToTheTrailingEnd;
    procedure ATrailingChevronStaysPastTheActions;
    procedure RightToLeftMirrorsTheIconAndTheChevron;
    procedure TheIconFollowsItsToken;
    procedure AFormKeepsTheNameAndTheAlignment;
  end;

implementation

type
  TPanelX = class(TTyExPanel);

procedure TExPanelImagesTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 600, 400);
  FPanel := TTyExPanel.Create(FForm);
  FPanel.Parent := FForm;
  FPanel.Controller := FCtl;
  FPanel.Font.PixelsPerInch := 96;
  FPanel.SetBounds(0, 0, 300, 140);
  FPanel.Caption := 'Section';
end;

procedure TExPanelImagesTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

function TExPanelImagesTest.SquareList(const ANames: array of string;
  AColor: TBGRAPixel): TTyVirtualImageList;
var
  coll: TTyImageCollection;
  m: TBGRABitmap;
  i: Integer;
begin
  coll := TTyImageCollection.Create(FForm);
  m := TBGRABitmap.Create(32, 32, AColor);
  try
    for i := 0 to High(ANames) do coll.AddBitmap(ANames[i], m);
  finally
    m.Free;
  end;
  Result := TTyVirtualImageList.Create(FForm);
  Result.Collection := coll;
  for i := 0 to High(ANames) do Result.Names.Add(ANames[i]);
end;

function TExPanelImagesTest.Render(APanel: TTyExPanel): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(APanel.Width, APanel.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, APanel.Width, APanel.Height);
    TPanelX(APanel).RenderTo(bmp.Canvas, Rect(0, 0, APanel.Width, APanel.Height), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function TExPanelImagesTest.CountColour(ABmp: TBGRABitmap; const R: TRect;
  AColor: TBGRAPixel): Integer;
var
  x, y: Integer;
  c: TBGRAPixel;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
    begin
      if (x < 0) or (y < 0) or (x >= ABmp.Width) or (y >= ABmp.Height) then Continue;
      c := ABmp.GetPixel(x, y);
      if (Abs(c.red - AColor.red) < 8) and (Abs(c.green - AColor.green) < 8)
         and (Abs(c.blue - AColor.blue) < 8) then Inc(Result);
    end;
end;

procedure TExPanelImagesTest.AFreshPanelHasNoIconAndAChevronAtTheStart;
var
  g: TTyExPanelHeaderGeom;
begin
  AssertTrue('no list', FPanel.Images = nil);
  AssertEquals('no index', -1, FPanel.ImageIndex);
  AssertEquals('no name', '', FPanel.ImageName);
  AssertTrue('the chevron leads', FPanel.ChevronAlignment = taLeftJustify);
  g := FPanel.HeaderGeom;
  AssertEquals('the icon box is empty', 0, g.Icon.Right - g.Icon.Left);
  AssertEquals('the chevron is at the start', 0, g.Chevron.Left);
  AssertEquals('the caption follows it', g.Chevron.Right, g.Caption.Left);
end;

procedure TExPanelImagesTest.TheLayoutWithoutAnIconIsTheOldOne;
var
  a, b: TTyExPanelHeaderGeom;
begin
  a := TyExPanelHeaderLayout(Rect(0, 0, 300, 26), Rect(1, 1, 299, 26), 2, 10, 40, False);
  b := TyExPanelHeaderLayoutEx(Rect(0, 0, 300, 26), Rect(1, 1, 299, 26), 2, 7, 10, 40, 0, 6,
    False, False);
  AssertTrue('chevron', EqualRect(a.Chevron, b.Chevron));
  AssertTrue('caption', EqualRect(a.Caption, b.Caption));
  AssertTrue('actions', EqualRect(a.Actions, b.Actions));
  a := TyExPanelHeaderLayout(Rect(0, 0, 300, 26), Rect(1, 1, 299, 26), 2, 10, 0, True);
  b := TyExPanelHeaderLayoutEx(Rect(0, 0, 300, 26), Rect(1, 1, 299, 26), 2, 7, 10, 0, 0, 6,
    False, True);
  AssertTrue('mirrored chevron', EqualRect(a.Chevron, b.Chevron));
  AssertTrue('mirrored caption', EqualRect(a.Caption, b.Caption));
end;

procedure TExPanelImagesTest.AnIconTakesRoomBeforeTheCaption;
var
  g: TTyExPanelHeaderGeom;
  before: Integer;
begin
  before := FPanel.HeaderGeom.Caption.Left;
  FPanel.Images := SquareList(['open'], BGRA(255, 0, 255));
  FPanel.ImageName := 'open';
  g := FPanel.HeaderGeom;
  AssertEquals('the icon starts where the caption did', before, g.Icon.Left);
  AssertEquals('as wide as --expander-icon-size', TyExPanelIconSizeDef, g.Icon.Right - g.Icon.Left);
  AssertEquals('the caption after it and the gap', g.Icon.Right + TyExPanelIconGapDef,
    g.Caption.Left);
  AssertEquals('the header is the icon''s height band', g.Chevron.Bottom - g.Chevron.Top,
    g.Icon.Bottom - g.Icon.Top);
end;

procedure TExPanelImagesTest.TheIconIsDrawnInItsBox;
var
  bmp: TBGRABitmap;
  g: TTyExPanelHeaderGeom;
  inBox, outside: Integer;
begin
  FPanel.Images := SquareList(['open'], BGRA(255, 0, 255));
  bmp := Render(FPanel);
  try
    AssertEquals('no name, no index: nothing magenta', 0,
      CountColour(bmp, Rect(0, 0, bmp.Width, bmp.Height), BGRA(255, 0, 255)));
  finally
    bmp.Free;
  end;
  FPanel.ImageName := 'open';
  g := FPanel.HeaderGeom;
  bmp := Render(FPanel);
  try
    inBox := CountColour(bmp, g.Icon, BGRA(255, 0, 255));
    outside := CountColour(bmp, Rect(0, 0, bmp.Width, bmp.Height), BGRA(255, 0, 255)) - inBox;
    AssertTrue('the icon is drawn: ' + IntToStr(inBox), inBox >= 16 * 12);
    AssertEquals('and only in its box', 0, outside);
  finally
    bmp.Free;
  end;
end;

procedure TExPanelImagesTest.TheNameIsTheStateAndTheIndexAView;
var
  list: TTyVirtualImageList;
begin
  list := SquareList(['open', 'save'], BGRA(255, 0, 255));
  FPanel.ImageIndex := 1;
  AssertEquals('no list yet: the index waits', 1, FPanel.ImageIndex);
  FPanel.Images := list;
  AssertEquals('the list arrives: the index becomes its name', 'save', FPanel.ImageName);
  list.Names.Exchange(0, 1);
  AssertEquals('reordered: the index follows the name', 0, FPanel.ImageIndex);
  AssertEquals('and it is what is drawn', 0, FPanel.HeaderImageIndex);
  AssertFalse('the index is not stored beside a name', IsStoredProp(FPanel, 'ImageIndex'));
end;

procedure TExPanelImagesTest.AnIndexPastTheListDrawsNothing;
begin
  FPanel.Images := SquareList(['open'], BGRA(255, 0, 255));
  FPanel.ImageName := 'nope';
  AssertEquals('a name the list lacks', -1, FPanel.HeaderImageIndex);
  AssertEquals('takes no room', 0, FPanel.HeaderGeom.Icon.Right - FPanel.HeaderGeom.Icon.Left);
end;

procedure TExPanelImagesTest.ASectionDrawsFromTheAccordionsList;
var
  acc: TTyAccordion;
  sec: TTyExPanel;
  list: TTyVirtualImageList;
begin
  acc := TTyAccordion.Create(FForm);
  acc.Parent := FForm;
  acc.Controller := FCtl;
  acc.SetBounds(0, 0, 200, 300);
  sec := TTyExPanel.Create(FForm);
  sec.Parent := acc;
  sec.ImageIndex := 1;
  AssertEquals('no list anywhere: nothing drawn', -1, sec.HeaderImageIndex);
  list := SquareList(['a', 'b'], BGRA(0, 255, 0));
  acc.Images := list;
  AssertTrue('the accordion''s list is the section''s', sec.EffectiveImages = list);
  AssertEquals('drawn by the index', 1, sec.HeaderImageIndex);
  AssertTrue('and it takes room', sec.HeaderGeom.Icon.Right > sec.HeaderGeom.Icon.Left);
  sec.ImageName := 'a';
  AssertEquals('a name is looked up in that list', 0, sec.HeaderImageIndex);
end;

procedure TExPanelImagesTest.ItsOwnListWinsOverTheAccordions;
var
  acc: TTyAccordion;
  sec: TTyExPanel;
  own: TTyVirtualImageList;
begin
  acc := TTyAccordion.Create(FForm);
  acc.Parent := FForm;
  acc.SetBounds(0, 0, 200, 300);
  acc.Images := SquareList(['a', 'b'], BGRA(0, 255, 0));
  sec := TTyExPanel.Create(FForm);
  sec.Parent := acc;
  own := SquareList(['x'], BGRA(255, 0, 255));
  sec.Images := own;
  AssertTrue(sec.EffectiveImages = own);
end;

procedure TExPanelImagesTest.TheAccordionLetsGoOfAFreedList;
var
  acc: TTyAccordion;
  sec: TTyExPanel;
  list: TTyVirtualImageList;
begin
  acc := TTyAccordion.Create(FForm);
  acc.Parent := FForm;
  acc.SetBounds(0, 0, 200, 300);
  sec := TTyExPanel.Create(FForm);
  sec.Parent := acc;
  sec.ImageIndex := 0;
  list := SquareList(['a'], BGRA(0, 255, 0));
  acc.Images := list;
  AssertEquals(0, sec.HeaderImageIndex);
  list.Free;
  AssertTrue('the accordion dropped it', acc.Images = nil);
  AssertEquals('and the section draws nothing', -1, sec.HeaderImageIndex);
end;

procedure TExPanelImagesTest.TheChevronCanGoToTheTrailingEnd;
var
  g: TTyExPanelHeaderGeom;
  band: Integer;
begin
  FPanel.ChevronAlignment := taRightJustify;
  g := FPanel.HeaderGeom;
  band := FPanel.HeaderHeightPx;
  AssertEquals('the chevron ends at the trailing edge', FPanel.ClientWidth - FPanel.BorderWidth,
    g.Chevron.Right);
  AssertEquals('a band-high square', band, g.Chevron.Right - g.Chevron.Left);
  AssertTrue('the caption starts at the leading side', g.Caption.Left < band);
  AssertEquals('and ends at the chevron', g.Chevron.Left, g.Caption.Right);
end;

procedure TExPanelImagesTest.ATrailingChevronStaysPastTheActions;
var
  g: TTyExPanelHeaderGeom;
begin
  g := TyExPanelHeaderLayoutEx(Rect(0, 0, 300, 26), Rect(1, 1, 299, 26), 0, 8, 8, 50, 16, 6,
    True, False);
  AssertEquals('chevron at the end', 300, g.Chevron.Right);
  AssertEquals('the actions end where it starts', g.Chevron.Left, g.Actions.Right);
  AssertEquals('50 wide', 50, g.Actions.Right - g.Actions.Left);
  AssertEquals('the icon opens the caption''s room', 8, g.Icon.Left);
  AssertEquals(24, g.Icon.Right);
  AssertEquals('the caption between the icon and the actions', 30, g.Caption.Left);
  AssertEquals(g.Actions.Left, g.Caption.Right);
end;

procedure TExPanelImagesTest.RightToLeftMirrorsTheIconAndTheChevron;
var
  l, r: TTyExPanelHeaderGeom;
begin
  l := TyExPanelHeaderLayoutEx(Rect(0, 0, 300, 26), Rect(0, 0, 300, 26), 0, 8, 8, 0, 16, 6,
    False, False);
  r := TyExPanelHeaderLayoutEx(Rect(0, 0, 300, 26), Rect(0, 0, 300, 26), 0, 8, 8, 0, 16, 6,
    False, True);
  AssertEquals('icon reflected', 300 - l.Icon.Right, r.Icon.Left);
  AssertEquals(300 - l.Icon.Left, r.Icon.Right);
  AssertEquals('chevron reflected', 300 - l.Chevron.Right, r.Chevron.Left);
  l := TyExPanelHeaderLayoutEx(Rect(0, 0, 300, 26), Rect(0, 0, 300, 26), 0, 8, 8, 0, 16, 6,
    True, False);
  r := TyExPanelHeaderLayoutEx(Rect(0, 0, 300, 26), Rect(0, 0, 300, 26), 0, 8, 8, 0, 16, 6,
    True, True);
  AssertEquals('a trailing chevron is at the left right to left', 0, r.Chevron.Left);
  AssertEquals(300 - l.Chevron.Left, r.Chevron.Right);
end;

procedure TExPanelImagesTest.TheIconFollowsItsToken;
var
  g: TTyExPanelHeaderGeom;
begin
  FPanel.Images := SquareList(['open'], BGRA(255, 0, 255));
  FPanel.ImageName := 'open';
  FPanel.StyleOverride := '--expander-icon-size: 12px; --expander-icon-gap: 3px;';
  g := FPanel.HeaderGeom;
  AssertEquals('size', 12, g.Icon.Right - g.Icon.Left);
  AssertEquals('gap', g.Icon.Right + 3, g.Caption.Left);
end;

procedure TExPanelImagesTest.AFormKeepsTheNameAndTheAlignment;
var
  bin: TMemoryStream;
  txt: TStringStream;
  s: string;
begin
  FPanel.Name := 'Sec';
  FPanel.ImageName := 'open';   // the name stands on its own, list or none
  FPanel.ChevronAlignment := taRightJustify;
  bin := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    bin.WriteComponent(FPanel);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    s := txt.DataString;
  finally
    txt.Free;
    bin.Free;
  end;
  AssertTrue('ImageName: ' + s, Pos('ImageName = ''open''', s) > 0);
  AssertTrue('ChevronAlignment', Pos('ChevronAlignment = taRightJustify', s) > 0);
  AssertEquals('no ImageIndex beside the name', 0, Pos('ImageIndex', s));
end;

initialization
  RegisterTest(TExPanelImagesTest);
end.
