unit test.headercontrol.vcl;
{$mode objfpc}{$H+}

{ #427 / #428: what TTyHeaderControl gained for VCL's THeaderControl --
    THeaderCaptureTest     what else ends a press or a drag (a structural change, a lost
                           capture), and the keyboard's section across a move;
    THeaderSectionsTest    the sections as a published collection (LCL's THeaderSections):
                           streaming, OriginalIndex, the per-facet accessors, Assign;
    THeaderLayoutTest      the pure section layout and drop-index functions;
    THeaderImageTest       Images / ImagesWidth and the sections' ImageIndex / ImageName / ImageLayout;
    THeaderOwnerDrawTest   OnDrawSection (hsOwnerDraw), DefaultDrawSection, OnCustomDrawSection;
    THeaderCheckBoxTest    CheckBoxes, the sections' CheckBox / Checked, OnSectionCheck, Space;
    THeaderDragTest        DragReorder, OnSectionDrag, OnSectionEndDrag, MoveSection.

  Every strip here is 300 x 26 at 96 PPI with three 100-px sections A | B | C, so section i
  covers x in [100*i, 100*i + 100). The paint tests render through RenderTo onto a black
  sentinel bitmap under a test theme whose colours are chosen to be told apart: captions are
  red, the section fill dark grey, the hover fill blue, a checked box green, the accent
  magenta, the strip border yellow. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Graphics, Forms, Controls, LCLType, LMessages, ImgList,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Controller, tyControls.Base, tyControls.ImageCollection, tyControls.HeaderControl;

type
  THdr = class;

  { A strip on a form under the test theme. }
  THeaderFixture = class(TTestCase)
  protected
    FForm: TForm;
    FCtl: TTyStyleController;
    FHdr: THdr;
    procedure SetUp; override;
    procedure TearDown; override;
    { RenderTo onto a black 300 x 26 bitmap; the caller frees it. }
    function Render: TBGRABitmap;
  end;

  THeaderLayoutTest = class(TTestCase)
  published
    procedure NoIconNoBoxIsTheSlotTheStripAlwaysHad;
    procedure TheBoxLeadsAndPushesTheCaption;
    procedure TheIconAndCaptionMoveAsOneGroup;
    procedure TheIconCanFollowTheCaption;
    procedure ACaptionThatDoesNotFitGivesWay;
    procedure AnIconWithNoRoomIsLeftOut;
    procedure MirroringReflectsEveryPiece;
    procedure TheDropIndexIsTheSectionUnderThePointer;
  end;

  THeaderImageTest = class(THeaderFixture)
  private
    FBaked: TImageList;
    FColl: TTyImageCollection;
    FList: TTyVirtualImageList;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ANewSectionHasNoIcon;
    procedure ImageIndexDrawsTheIcon;
    procedure ImagesWidthSizesTheIcon;
    procedure ImageLayoutPutsTheIconAfterTheCaption;
    procedure ARightAlignedCaptionTakesItsIconAlong;
    procedure ACaptionWithoutAnIconKeepsItsAlignment;
    procedure TheNameIsKeptAndTheIndexIsAView;
    procedure ATintedIconTakesTheCaptionInk;
    procedure AFreedListIsDropped;
  end;

  THeaderOwnerDrawTest = class(THeaderFixture)
  published
    procedure OwnerDrawReplacesTheSection;
    procedure OwnerDrawWithoutAHandlerPaintsTheDefault;
    procedure DefaultDrawSectionPaintsTheDefault;
    procedure TheStateSaysHotPressedCheckedDisabled;
    procedure CustomDrawRunsBetweenBackgroundAndContent;
    procedure CustomDrawCanSkipTheContent;
    procedure CustomDrawLeavesOwnerDrawnSectionsAlone;
    procedure DividersStayOverWhatHandlersDraw;
  end;

  THeaderCheckBoxTest = class(THeaderFixture)
  published
    procedure ABoxNeedsCheckBoxesAndCheckBox;
    procedure AClickOnTheBoxChecksAndIsNotASortClick;
    procedure APressOnTheBoxLetGoElsewhereDoesNothing;
    procedure SpaceTogglesTheBox;
    procedure CheckedReportsEveryChangeOnce;
    procedure ACheckedBoxPaintsTheActiveToken;
    procedure AMirroredBoxIsOnTheRightAndAnswersThere;
    procedure APressOnTheBoxNeverDrags;
  end;

  THeaderDragTest = class(THeaderFixture)
  published
    procedure ADragMovesTheSectionToTheDrop;
    procedure WithoutDragReorderItIsAClick;
    procedure ARefusedDragKeepsTheOrder;
    procedure AShortMoveIsStillAClick;
    procedure EscapeCancelsTheDrag;
    procedure TheDragShowsWhereTheSectionLands;
    procedure MoveSectionCarriesTheSectionState;
    procedure AMirroredDragDropsUnderThePointer;
    procedure ARightButtonEndsTheDragWithoutAClick;
  end;

  { 4.0: the sections are a published collection (LCL's THeaderSections). }
  THeaderSectionsTest = class(THeaderFixture)
  published
    procedure TheSectionsStreamAndReadBack;
    procedure DefaultsAreNotWritten;
    procedure ReadingAFormReportsNoCheck;
    procedure AnIndexReadBeforeTheListBecomesItsName;
    procedure OriginalIndexFollowsInsertsAndDeletesNotMoves;
    procedure TheAccessorsReadAndWriteTheItems;
    procedure AssignCopiesEverySectionProperty;
    procedure AssigningSectionsCopiesTheCollection;
    procedure AnItemIsNamedByItsText;
    procedure ASectionAddedMidDragEndsTheDrag;
    procedure ADragReordersTheCollection;
  end;

  { The review of the batch: what ends a press or a drag besides its own release, and the
    keyboard's section across a move. The capture tests give the strip a window handle, so the
    capture is a real one and LM_CANCELMODE / LM_LBUTTONUP go the way LCL sends them. }
  THeaderCaptureTest = class(THeaderFixture)
  private
    FResizeProbeEnds, FResizeProbeResizes, FResizeProbeWidth: Integer;
    procedure TrackSeen(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer;
      AState: TTyHeaderTrackState);
    procedure ResizeSeen(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer);
  published
    procedure AStructuralChangeMidDragIsNoClick;
    procedure AfterADropTheNextClickCounts;
    procedure ACaptionBatchMidDragKeepsTheDrag;
    procedure ALostCaptureEndsTheDrag;
    procedure ALostCaptureEndsTheResize;
    procedure ARealReleaseStillDrops;
    procedure AMoveTakesTheKeyboardSectionAlong;
  end;

  { The protected seams, opened for the tests. }
  THdr = class(TTyHeaderControl)
  public
    procedure Down(X, Y: Integer);
    procedure Hover(X, Y: Integer);
    procedure Move(X, Y: Integer);
    procedure Up(X, Y: Integer);
    procedure UpRight(X, Y: Integer);
    procedure Key(AKey: Word);
    procedure Draw(ACanvas: TCanvas; const ARect: TRect);
  end;

  { Records what the events said. }
  TProbe = class
  public
    Clicks, LastClick, Checks, LastCheck, Drags, DragFrom, DragTo, EndDrags: Integer;
    Draws, CustomDraws: Integer;
    DrawIndexes: string;
    LastRect: TRect;
    LastState: TOwnerDrawState;
    StateOf1: TOwnerDrawState;
    Allow, KeepDefault, CallDefault, Fill: Boolean;
    FillColor: TColor;
    constructor Create;
    procedure Click(AHeader: TTyCustomHeaderControl; AIndex: Integer);
    procedure Check(AHeader: TTyCustomHeaderControl; AIndex: Integer);
    procedure Drag(AHeader: TTyCustomHeaderControl; AFromIndex, AToIndex: Integer;
      var AAllowDrag: Boolean);
    procedure EndDrag(Sender: TObject);
    procedure DrawSection(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    procedure CustomDraw(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState; var DefaultDraw: Boolean);
  end;

implementation

const
  TestCss =
    'TyHeaderControl, TyTreeHeader { background: #101010; border-width: 0px; ' +
      'border-color: #FFFF00; color: #FF0000; } ' +
    'TyTreeHeaderSection { background: #202020; color: #FF0000; } ' +
    'TyTreeHeaderSection:hover { background: #3B82F6; } ' +
    'TyCheckBox { background: #FFFFFF; border-width: 1px; border-color: #808080; color: #000000; } ' +
    'TyCheckBox:active { background: #00C000; border-width: 1px; border-color: #00C000; color: #FFFFFF; } ' +
    ':root { --accent: #FF00FF; }';

var
  WidgetSetReady: Boolean = False;

procedure NeedWidgetSet;
begin
  if WidgetSetReady then Exit;
  Forms.Application.Initialize;
  WidgetSetReady := True;
end;

{ ---- pixel helpers ---- }

function IsRed(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 150) and (P.green < 90) and (P.blue < 90);
end;

function IsBlue(const P: TBGRAPixel): Boolean;
begin
  Result := (P.blue > 150) and (P.red < 90) and (P.green < 90);
end;

function IsGreen(const P: TBGRAPixel): Boolean;
begin
  Result := (P.green > 140) and (P.red < 90) and (P.blue < 90);
end;

function IsMagenta(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 200) and (P.blue > 200) and (P.green < 90);
end;

function IsYellow(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 200) and (P.green > 200) and (P.blue < 90);
end;

{ The section fill, #202020. }
function IsDarkGrey(const P: TBGRAPixel): Boolean;
begin
  Result := (Abs(P.red - 32) < 10) and (Abs(P.green - 32) < 10) and (Abs(P.blue - 32) < 10);
end;

type
  TPxTest = function(const P: TBGRAPixel): Boolean;

function CountPx(B: TBGRABitmap; const R: TRect; ATest: TPxTest): Integer;
var
  x, y: Integer;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
      if (x >= 0) and (y >= 0) and (x < B.Width) and (y < B.Height) and ATest(B.GetPixel(x, y)) then
        Inc(Result);
end;

{ The leftmost column in R holding a pixel ATest accepts; -1 when none. }
function MinX(B: TBGRABitmap; const R: TRect; ATest: TPxTest): Integer;
var
  x, y: Integer;
begin
  for x := R.Left to R.Right - 1 do
    for y := R.Top to R.Bottom - 1 do
      if ATest(B.GetPixel(x, y)) then Exit(x);
  Result := -1;
end;

function Cell(AIndex: Integer): TRect;
begin
  Result := Rect(100 * AIndex, 0, 100 * AIndex + 100, 26);
end;

function Metrics(APadL, APadR, AGutter, ABox, ABoxGap, AImg, AImgGap: Integer): TTyHeaderPartMetrics;
begin
  Result.PadL := APadL;
  Result.PadR := APadR;
  Result.Gutter := AGutter;
  Result.CheckBox := ABox;
  Result.CheckGap := ABoxGap;
  Result.Image := AImg;
  Result.ImageGap := AImgGap;
end;

procedure AssertRect(const AMsg: string; const AExpected, AActual: TRect);
begin
  TAssert.AssertEquals(AMsg + ' left', AExpected.Left, AActual.Left);
  TAssert.AssertEquals(AMsg + ' top', AExpected.Top, AActual.Top);
  TAssert.AssertEquals(AMsg + ' right', AExpected.Right, AActual.Right);
  TAssert.AssertEquals(AMsg + ' bottom', AExpected.Bottom, AActual.Bottom);
end;

{ ---- THdr ---- }

procedure THdr.Down(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure THdr.Hover(X, Y: Integer);
begin
  MouseMove([], X, Y);
end;

procedure THdr.Move(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure THdr.Up(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure THdr.UpRight(X, Y: Integer);
begin
  MouseUp(mbRight, [ssLeft], X, Y);
end;

procedure THdr.Key(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
end;

procedure THdr.Draw(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

{ ---- TProbe ---- }

constructor TProbe.Create;
begin
  inherited Create;
  LastClick := -1;
  LastCheck := -1;
  DragFrom := -1;
  DragTo := -1;
  Allow := True;
  KeepDefault := True;
  FillColor := clLime;
end;

procedure TProbe.Click(AHeader: TTyCustomHeaderControl; AIndex: Integer);
begin
  Inc(Clicks);
  LastClick := AIndex;
end;

procedure TProbe.Check(AHeader: TTyCustomHeaderControl; AIndex: Integer);
begin
  Inc(Checks);
  LastCheck := AIndex;
end;

procedure TProbe.Drag(AHeader: TTyCustomHeaderControl; AFromIndex, AToIndex: Integer;
  var AAllowDrag: Boolean);
begin
  Inc(Drags);
  DragFrom := AFromIndex;
  DragTo := AToIndex;
  AAllowDrag := Allow;
end;

procedure TProbe.EndDrag(Sender: TObject);
begin
  Inc(EndDrags);
end;

procedure TProbe.DrawSection(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
  AState: TOwnerDrawState);
begin
  Inc(Draws);
  DrawIndexes := DrawIndexes + IntToStr(Index);
  LastRect := ARect;
  LastState := AState;
  if Index = 1 then StateOf1 := AState;
  if Fill then
  begin
    ACanvas.Brush.Color := FillColor;
    ACanvas.FillRect(ARect);
  end;
  if CallDefault then
    (Sender as TTyCustomHeaderControl).DefaultDrawSection(ACanvas, Index, ARect, AState);
end;

procedure TProbe.CustomDraw(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
  AState: TOwnerDrawState; var DefaultDraw: Boolean);
begin
  Inc(CustomDraws);
  if Fill then
  begin
    ACanvas.Brush.Color := FillColor;
    ACanvas.FillRect(ARect);
  end;
  DefaultDraw := KeepDefault;
end;

{ ---- THeaderFixture ---- }

procedure THeaderFixture.SetUp;
begin
  NeedWidgetSet;
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(TestCss);
  FForm := TForm.CreateNew(nil);
  FHdr := THdr.Create(FForm);
  FHdr.Parent := FForm;
  FHdr.Controller := FCtl;
  FHdr.Font.PixelsPerInch := 96;
  FHdr.SetBounds(0, 0, 300, 26);
  FHdr.AddSection('WW', 100);
  FHdr.AddSection('WW', 100);
  FHdr.AddSection('WW', 100);
end;

procedure THeaderFixture.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

function THeaderFixture.Render: TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(300, 26);
    bmp.Canvas.Brush.Color := clBlack;
    bmp.Canvas.FillRect(0, 0, 300, 26);
    FHdr.Draw(bmp.Canvas, Rect(0, 0, 300, 26));
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

{ ==== THeaderLayoutTest ==== }

procedure THeaderLayoutTest.NoIconNoBoxIsTheSlotTheStripAlwaysHad;
var
  p: TTyHeaderSectionParts;
begin
  { The caption slot RenderTo used before #427: pads in, the sort gutter off the reading end,
    reflected inside the cell when mirrored. }
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 18, 0, 0, 0, 0), 30,
    taLeftJustify, False, False);
  AssertRect('ltr caption', Rect(106, 0, 176, 26), p.Text);
  AssertTrue('no box', IsRectEmpty(p.CheckBox));
  AssertTrue('no icon', IsRectEmpty(p.Image));
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 18, 0, 0, 0, 0), 30,
    taLeftJustify, False, True);
  AssertRect('rtl caption: the gutter is on the left now', Rect(124, 0, 194, 26), p.Text);
end;

procedure THeaderLayoutTest.TheBoxLeadsAndPushesTheCaption;
var
  p: TTyHeaderSectionParts;
begin
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 16, 6, 0, 0), 30,
    taLeftJustify, False, False);
  AssertRect('box at the reading start, centred', Rect(106, 5, 122, 21), p.CheckBox);
  AssertRect('caption after the box and its gap', Rect(128, 0, 194, 26), p.Text);
  p := TyHeaderSectionLayout(Rect(100, 0, 40, 10), Metrics(0, 0, 0, 16, 2, 0, 0), 0,
    taLeftJustify, False, False);
  AssertEquals('a box never taller than the cell', 10, p.CheckBox.Bottom - p.CheckBox.Top);
end;

procedure THeaderLayoutTest.TheIconAndCaptionMoveAsOneGroup;
var
  p: TTyHeaderSectionParts;
begin
  { slot [106, 194) = 88 wide; group = 16 + 4 + 40 = 60 }
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 0, 0, 16, 4), 40,
    taLeftJustify, False, False);
  AssertTrue('fits', p.TextPlaced);
  AssertRect('left: icon at the slot start', Rect(106, 5, 122, 21), p.Image);
  AssertEquals('left: caption after the icon', 126, p.Text.Left);
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 0, 0, 16, 4), 40,
    taRightJustify, False, False);
  AssertEquals('right: the group ends at the slot end', 134, p.Image.Left);
  AssertEquals('right: caption', 154, p.Text.Left);
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 0, 0, 16, 4), 40,
    taCenter, False, False);
  AssertEquals('centre: the group is centred', 120, p.Image.Left);
end;

procedure THeaderLayoutTest.TheIconCanFollowTheCaption;
var
  p: TTyHeaderSectionParts;
begin
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 0, 0, 16, 4), 40,
    taLeftJustify, True, False);
  AssertRect('icon right behind the caption', Rect(150, 5, 166, 21), p.Image);
  AssertEquals('caption at the slot start', 106, p.Text.Left);
  AssertEquals('caption stops before the icon', 146, p.Text.Right);
end;

procedure THeaderLayoutTest.ACaptionThatDoesNotFitGivesWay;
var
  p: TTyHeaderSectionParts;
begin
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 0, 0, 16, 4), 200,
    taRightJustify, False, False);
  AssertFalse('does not fit', p.TextPlaced);
  AssertEquals('icon keeps the slot start', 106, p.Image.Left);
  AssertRect('the caption takes the rest', Rect(126, 0, 194, 26), p.Text);
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 0, 0, 16, 4), 200,
    taLeftJustify, True, False);
  AssertEquals('an icon after it keeps the slot end', 178, p.Image.Left);
  AssertRect('the caption gives way in front of it', Rect(106, 0, 174, 26), p.Text);
end;

procedure THeaderLayoutTest.AnIconWithNoRoomIsLeftOut;
var
  p: TTyHeaderSectionParts;
begin
  p := TyHeaderSectionLayout(Rect(100, 0, 120, 26), Metrics(6, 6, 0, 0, 0, 16, 4), 10,
    taLeftJustify, False, False);
  AssertTrue('no icon in an 8 px slot', IsRectEmpty(p.Image));
  AssertRect('the caption keeps the slot', Rect(106, 0, 114, 26), p.Text);
end;

procedure THeaderLayoutTest.MirroringReflectsEveryPiece;
var
  p: TTyHeaderSectionParts;
begin
  p := TyHeaderSectionLayout(Rect(100, 0, 200, 26), Metrics(6, 6, 0, 16, 6, 16, 4), 20,
    taLeftJustify, False, True);
  AssertRect('box on the right', Rect(178, 5, 194, 21), p.CheckBox);
  AssertRect('icon left of the box', Rect(156, 5, 172, 21), p.Image);
  AssertEquals('caption ends before the icon', 152, p.Text.Right);
end;

procedure THeaderLayoutTest.TheDropIndexIsTheSectionUnderThePointer;
var
  client: TRect;
begin
  client := Rect(0, 0, 300, 26);
  AssertEquals('under the pointer', 1, TyHeaderDropIndexAtX([60, 70, 40], client, 100));
  AssertEquals('left of the strip: the first', 0, TyHeaderDropIndexAtX([60, 70, 40], client, -5));
  AssertEquals('right of the strip: the last', 2, TyHeaderDropIndexAtX([60, 70, 40], client, 400));
  AssertEquals('mirrored, left of the strip: the last', 2,
    TyHeaderDropIndexAtX([60, 70, 40], client, -5, True));
  AssertEquals('mirrored, right of the strip: the first', 0,
    TyHeaderDropIndexAtX([60, 70, 40], client, 400, True));
  AssertEquals('a hidden first section is skipped', 1,
    TyHeaderDropIndexAtX([0, 70, 40], client, -5));
  AssertEquals('nothing shown', -1, TyHeaderDropIndexAtX([0, 0], client, -5));
end;

{ ==== THeaderImageTest ==== }

procedure THeaderImageTest.SetUp;

  procedure AddImg(const AName: string; AColor: TBGRAPixel);
  var
    bmp: TBGRABitmap;
  begin
    bmp := TBGRABitmap.Create(24, 24, AColor);
    try
      FColl.AddBitmap(AName, bmp);
    finally
      bmp.Free;
    end;
  end;

var
  bmp: TBitmap;
begin
  inherited SetUp;
  FBaked := TImageList.Create(nil);
  FBaked.Width := 16;
  FBaked.Height := 16;
  bmp := TBitmap.Create;
  try
    bmp.SetSize(16, 16);
    bmp.Canvas.Brush.Color := clBlue;
    bmp.Canvas.FillRect(0, 0, 16, 16);
    FBaked.Add(bmp, nil);
  finally
    bmp.Free;
  end;
  FColl := TTyImageCollection.Create(nil);
  AddImg('home', BGRA(255, 0, 0, 255));
  AddImg('settings', BGRA(0, 200, 0, 255));
  AddImg('search', BGRA(0, 0, 255, 255));
  FList := TTyVirtualImageList.Create(nil);
  FList.Collection := FColl;
  FList.Names.Text := 'home' + LineEnding + 'settings' + LineEnding + 'search';
end;

procedure THeaderImageTest.TearDown;
begin
  inherited TearDown;   // the strip goes first: it is linked to the lists
  FList.Free;
  FColl.Free;
  FBaked.Free;
end;

procedure THeaderImageTest.ANewSectionHasNoIcon;
var
  s: TTyHeaderSection;
begin
  s := FHdr.Sections.Add;
  AssertEquals('a new section has no icon', -1, s.ImageIndex);
  AssertTrue('and is painted by the control', s.Style = hsText);
  AssertTrue('and its icon leads', s.ImageLayout = taLeftJustify);
  AssertEquals('nor has one added by AddSection', -1, FHdr.Sections[0].ImageIndex);
  s.ImageIndex := 3;
  AssertEquals('it holds an index', 3, s.ImageIndex);
  s.ImageIndex := -7;
  AssertEquals('one "none" value', -1, s.ImageIndex);
end;

procedure THeaderImageTest.ImageIndexDrawsTheIcon;
var
  b: TBGRABitmap;
begin
  FHdr.Images := FBaked;
  FHdr.SectionImageIndex[0] := 0;
  b := Render;
  try
    AssertTrue('the icon is drawn in section 0', CountPx(b, Cell(0), @IsBlue) > 150);
    AssertEquals('and nowhere else', 0, CountPx(b, Cell(1), @IsBlue));
    AssertTrue('at the reading start, before the caption',
      MinX(b, Cell(0), @IsBlue) < MinX(b, Cell(0), @IsRed));
  finally
    b.Free;
  end;
  FHdr.SectionImageIndex[0] := -1;
  b := Render;
  try
    AssertEquals('-1 draws none', 0, CountPx(b, Cell(0), @IsBlue));
  finally
    b.Free;
  end;
end;

procedure THeaderImageTest.ImagesWidthSizesTheIcon;
var
  b: TBGRABitmap;
  bigX, smallX: Integer;
begin
  { A list of ours renders at the size asked; a stock LCL list centres its own resolution. }
  FHdr.Images := FList;
  FHdr.SectionImageName[0] := 'search';
  b := Render;
  try
    bigX := MinX(b, Cell(0), @IsRed);
  finally
    b.Free;
  end;
  FHdr.ImagesWidth := 10;
  b := Render;
  try
    smallX := MinX(b, Cell(0), @IsRed);
    AssertTrue('a 10 px icon is no more than 10 x 10', CountPx(b, Cell(0), @IsBlue) <= 100);
  finally
    b.Free;
  end;
  AssertEquals('the caption moves in by the 6 px the icon gave up', bigX - 6, smallX);
end;

procedure THeaderImageTest.ImageLayoutPutsTheIconAfterTheCaption;
var
  b: TBGRABitmap;
begin
  FHdr.Images := FBaked;
  FHdr.Sections[0].ImageIndex := 0;
  FHdr.Sections[0].ImageLayout := taRightJustify;
  b := Render;
  try
    AssertTrue('drawn', CountPx(b, Cell(0), @IsBlue) > 150);
    AssertTrue('after the caption', MinX(b, Cell(0), @IsBlue) > MinX(b, Cell(0), @IsRed));
  finally
    b.Free;
  end;
end;

procedure THeaderImageTest.ARightAlignedCaptionTakesItsIconAlong;
var
  b: TBGRABitmap;
begin
  FHdr.Images := FBaked;
  FHdr.Sections[0].ImageIndex := 0;
  FHdr.Sections[0].Alignment := taRightJustify;
  b := Render;
  try
    AssertTrue('the caption is drawn', CountPx(b, Cell(0), @IsRed) > 0);
    AssertTrue('its icon right in front of it', MinX(b, Cell(0), @IsBlue) < MinX(b, Cell(0), @IsRed));
    AssertTrue('the pair sits at the right end, by the caption''s measured width',
      MinX(b, Cell(0), @IsBlue) > 40);
  finally
    b.Free;
  end;
end;

procedure THeaderImageTest.ACaptionWithoutAnIconKeepsItsAlignment;
var
  b: TBGRABitmap;
begin
  FHdr.Sections[0].Alignment := taRightJustify;
  b := Render;
  try
    AssertTrue('right-aligned in its slot, as always', MinX(b, Cell(0), @IsRed) > 60);
  finally
    b.Free;
  end;
end;

procedure THeaderImageTest.TheNameIsKeptAndTheIndexIsAView;
var
  b: TBGRABitmap;
begin
  FHdr.Images := FList;
  FHdr.SectionImageName[0] := 'search';
  AssertEquals('the name resolves to its index', 2, FHdr.SectionImageIndex[0]);
  b := Render;
  try
    AssertTrue('the named icon is drawn', CountPx(b, Cell(0), @IsBlue) > 150);
  finally
    b.Free;
  end;
  FHdr.SectionImageIndex[0] := 1;
  AssertEquals('an index is kept as the name at it', 'settings', FHdr.SectionImageName[0]);
  FList.Names.Text := 'settings' + LineEnding + 'home' + LineEnding + 'search';
  AssertEquals('the name follows a reorder of the list', 0, FHdr.SectionImageIndex[0]);
  FHdr.SectionImageName[0] := 'nothing';
  AssertEquals('a name the list lacks is no icon', -1, FHdr.SectionImageIndex[0]);
end;

procedure THeaderImageTest.ATintedIconTakesTheCaptionInk;
var
  b: TBGRABitmap;
  r: TRect;
begin
  FList.TintImages := True;
  FHdr.Images := FList;
  FHdr.SectionImageName[0] := 'settings';
  b := Render;
  try
    r := Rect(6, 5, 22, 21);   // the icon slot of section 0
    AssertEquals('not its own green', 0, CountPx(b, r, @IsGreen));
    AssertTrue('the caption''s red', CountPx(b, r, @IsRed) > 100);
  finally
    b.Free;
  end;
end;

procedure THeaderImageTest.AFreedListIsDropped;
var
  b: TBGRABitmap;
begin
  FHdr.Images := FBaked;
  FHdr.SectionImageIndex[0] := 0;
  FreeAndNil(FBaked);
  AssertNull('the strip forgets a freed list', FHdr.Images);
  b := Render;
  b.Free;
end;

{ ==== THeaderOwnerDrawTest ==== }

procedure THeaderOwnerDrawTest.OwnerDrawReplacesTheSection;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    FHdr.OnDrawSection := @probe.DrawSection;
    FHdr.SectionStyle[1] := hsOwnerDraw;
    b := Render;
    try
      AssertEquals('only the owner-drawn section is handed over', '1', probe.DrawIndexes);
      AssertRect('its cell', Cell(1), probe.LastRect);
      AssertEquals('none of the default is painted there', 0, CountPx(b, Cell(1), @IsRed));
      AssertTrue('the others are', CountPx(b, Cell(0), @IsRed) > 0);
    finally
      b.Free;
    end;
  finally
    probe.Free;
  end;
end;

procedure THeaderOwnerDrawTest.OwnerDrawWithoutAHandlerPaintsTheDefault;
var
  b: TBGRABitmap;
begin
  FHdr.SectionStyle[1] := hsOwnerDraw;
  b := Render;
  try
    AssertTrue('a section nobody paints is painted the default way', CountPx(b, Cell(1), @IsRed) > 0);
  finally
    b.Free;
  end;
end;

procedure THeaderOwnerDrawTest.DefaultDrawSectionPaintsTheDefault;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    probe.CallDefault := True;
    FHdr.OnDrawSection := @probe.DrawSection;
    FHdr.SectionStyle[1] := hsOwnerDraw;
    b := Render;
    try
      AssertTrue('the default caption', CountPx(b, Cell(1), @IsRed) > 0);
      AssertTrue('on the default background', CountPx(b, Rect(195, 2, 198, 24),
        @IsDarkGrey) > 0);
    finally
      b.Free;
    end;
  finally
    probe.Free;
  end;
end;

procedure THeaderOwnerDrawTest.TheStateSaysHotPressedCheckedDisabled;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    FHdr.OnDrawSection := @probe.DrawSection;
    FHdr.SectionStyle[1] := hsOwnerDraw;
    FHdr.Hover(150, 12);
    b := Render;
    b.Free;
    AssertTrue('under the pointer: odHotLight', odHotLight in probe.StateOf1);
    AssertFalse('not pressed yet', odSelected in probe.StateOf1);
    FHdr.Down(150, 12);
    b := Render;
    b.Free;
    AssertTrue('pressed: odSelected', odSelected in probe.StateOf1);
    FHdr.Up(150, 12);
    FHdr.CheckBoxes := True;
    FHdr.SectionCheckBox[1] := True;
    FHdr.SectionChecked[1] := True;
    b := Render;
    b.Free;
    AssertTrue('a checked box: odChecked', odChecked in probe.StateOf1);
    AssertFalse('released: no odSelected', odSelected in probe.StateOf1);
    FHdr.Enabled := False;
    b := Render;
    b.Free;
    AssertTrue('a disabled strip: odDisabled', odDisabled in probe.StateOf1);
  finally
    probe.Free;
  end;
end;

procedure THeaderOwnerDrawTest.CustomDrawRunsBetweenBackgroundAndContent;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    probe.Fill := True;   // lime over the whole cell
    FHdr.OnCustomDrawSection := @probe.CustomDraw;
    b := Render;
    try
      AssertEquals('every section', 3, probe.CustomDraws);
      AssertTrue('the handler''s fill stays under the content', CountPx(b, Rect(80, 2, 95, 24),
        @IsGreen) > 0);
      AssertTrue('the default caption goes on top', CountPx(b, Cell(0), @IsRed) > 0);
    finally
      b.Free;
    end;
  finally
    probe.Free;
  end;
end;

procedure THeaderOwnerDrawTest.CustomDrawCanSkipTheContent;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    probe.KeepDefault := False;
    FHdr.OnCustomDrawSection := @probe.CustomDraw;
    b := Render;
    try
      AssertEquals('DefaultDraw False: no caption', 0, CountPx(b, Rect(0, 0, 300, 26), @IsRed));
      AssertTrue('the background is still there', CountPx(b, Rect(80, 2, 95, 24),
        @IsDarkGrey) > 0);
    finally
      b.Free;
    end;
  finally
    probe.Free;
  end;
end;

procedure THeaderOwnerDrawTest.CustomDrawLeavesOwnerDrawnSectionsAlone;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    FHdr.OnDrawSection := @probe.DrawSection;
    FHdr.OnCustomDrawSection := @probe.CustomDraw;
    FHdr.SectionStyle[1] := hsOwnerDraw;
    b := Render;
    b.Free;
    AssertEquals('owner-drawn: OnDrawSection only', 1, probe.Draws);
    AssertEquals('the other two: OnCustomDrawSection', 2, probe.CustomDraws);
  finally
    probe.Free;
  end;
end;

procedure THeaderOwnerDrawTest.DividersStayOverWhatHandlersDraw;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    probe.Fill := True;
    FHdr.OnDrawSection := @probe.DrawSection;
    FHdr.SectionStyle[0] := hsOwnerDraw;
    b := Render;
    try
      AssertTrue('the handler filled its cell', IsGreen(b.GetPixel(50, 12)));
      AssertTrue('the divider is drawn over it', IsYellow(b.GetPixel(99, 12)));
    finally
      b.Free;
    end;
  finally
    probe.Free;
  end;
end;

{ ==== THeaderCheckBoxTest ==== }

procedure THeaderCheckBoxTest.ABoxNeedsCheckBoxesAndCheckBox;
var
  r: TRect;
begin
  FHdr.SectionCheckBox[1] := True;
  AssertTrue('CheckBoxes off: no box', IsRectEmpty(FHdr.SectionCheckBoxRect(1)));
  FHdr.CheckBoxes := True;
  r := FHdr.SectionCheckBoxRect(1);
  AssertRect('the box: --checkbox-size at the cell''s reading start', Rect(106, 5, 122, 21), r);
  AssertTrue('a section without CheckBox has none', IsRectEmpty(FHdr.SectionCheckBoxRect(0)));
end;

procedure THeaderCheckBoxTest.AClickOnTheBoxChecksAndIsNotASortClick;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionCheck := @probe.Check;
    FHdr.CheckBoxes := True;
    FHdr.SectionCheckBox[1] := True;
    FHdr.Down(114, 13);
    FHdr.Up(114, 13);
    AssertTrue('checked', FHdr.SectionChecked[1]);
    AssertEquals('OnSectionCheck once', 1, probe.Checks);
    AssertEquals('for section 1', 1, probe.LastCheck);
    AssertEquals('not a click', 0, probe.Clicks);
    AssertTrue('and no sort', FHdr.Sort[1] = hsdNone);
    FHdr.Down(114, 13);
    FHdr.Up(114, 13);
    AssertFalse('a second click unchecks', FHdr.SectionChecked[1]);
    AssertEquals('OnSectionCheck again', 2, probe.Checks);
    FHdr.Down(160, 13);
    FHdr.Up(160, 13);
    AssertEquals('the body is still a sort click', 1, probe.Clicks);
    AssertFalse('which leaves the box alone', FHdr.SectionChecked[1]);
  finally
    probe.Free;
  end;
end;

procedure THeaderCheckBoxTest.APressOnTheBoxLetGoElsewhereDoesNothing;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionCheck := @probe.Check;
    FHdr.CheckBoxes := True;
    FHdr.SectionCheckBox[1] := True;
    FHdr.Down(114, 13);
    FHdr.Up(170, 13);
    AssertEquals('no check', 0, probe.Checks);
    AssertEquals('no click', 0, probe.Clicks);
    FHdr.Down(170, 13);
    FHdr.Up(114, 13);
    AssertEquals('a body press let go on the box: no check', 0, probe.Checks);
    AssertEquals('and no click', 0, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderCheckBoxTest.SpaceTogglesTheBox;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionCheck := @probe.Check;
    FHdr.CheckBoxes := True;
    FHdr.SectionCheckBox[0] := True;
    FHdr.Key(VK_SPACE);   // the keyboard starts on the first section
    AssertTrue('Space checks the box', FHdr.SectionChecked[0]);
    AssertEquals('reported', 1, probe.Checks);
    AssertEquals('not a click', 0, probe.Clicks);
    AssertTrue('no sort', FHdr.Sort[0] = hsdNone);
    FHdr.Key(VK_RIGHT);
    FHdr.Key(VK_SPACE);
    AssertEquals('a section without a box: Space clicks', 1, probe.Clicks);
    AssertEquals('section 1', 1, probe.LastClick);
  finally
    probe.Free;
  end;
end;

procedure THeaderCheckBoxTest.CheckedReportsEveryChangeOnce;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionCheck := @probe.Check;
    FHdr.SectionChecked[2] := True;
    AssertEquals('a change in code is reported', 1, probe.Checks);
    FHdr.SectionChecked[2] := True;
    AssertEquals('no change, no report', 1, probe.Checks);
    FHdr.Sections[2] := FHdr.Sections[1];   // Assign: section 1 is unchecked
    AssertEquals('an Assign that changes it is reported too', 2, probe.Checks);
    AssertEquals('for its section', 2, probe.LastCheck);
    FHdr.Sections[2] := FHdr.Sections[1];
    AssertEquals('the same again: no report', 2, probe.Checks);
    FHdr.Sections[0].Checked := True;
    AssertEquals('the item''s own property reports', 3, probe.Checks);
    AssertEquals('for section 0', 0, probe.LastCheck);
  finally
    probe.Free;
  end;
end;

procedure THeaderCheckBoxTest.ACheckedBoxPaintsTheActiveToken;
var
  b: TBGRABitmap;
  r: TRect;
begin
  FHdr.CheckBoxes := True;
  FHdr.SectionCheckBox[1] := True;
  r := FHdr.SectionCheckBoxRect(1);
  b := Render;
  try
    AssertEquals('unchecked: not the :active fill', 0, CountPx(b, r, @IsGreen));
  finally
    b.Free;
  end;
  FHdr.SectionChecked[1] := True;
  b := Render;
  try
    AssertTrue('checked: the :active fill', CountPx(b, r, @IsGreen) > 60);
  finally
    b.Free;
  end;
end;

procedure THeaderCheckBoxTest.AMirroredBoxIsOnTheRightAndAnswersThere;
var
  r: TRect;
  b: TBGRABitmap;
begin
  FHdr.BiDiMode := bdRightToLeft;
  FHdr.CheckBoxes := True;
  FHdr.SectionCheckBox[0] := True;
  FHdr.SectionChecked[0] := True;
  { mirrored, section 0 is the RIGHT cell [200, 300) }
  r := FHdr.SectionCheckBoxRect(0);
  AssertRect('at the cell''s right', Rect(278, 5, 294, 21), r);
  b := Render;
  try
    AssertTrue('drawn there', CountPx(b, r, @IsGreen) > 60);
  finally
    b.Free;
  end;
  FHdr.Down(286, 13);
  FHdr.Up(286, 13);
  AssertFalse('and a click there toggles it', FHdr.SectionChecked[0]);
  FHdr.Down(215, 13);
  FHdr.Up(215, 13);
  AssertFalse('the cell''s left end is body, not box', FHdr.SectionChecked[0]);
  AssertTrue('a sort click', FHdr.Sort[0] = hsdAscending);
end;

procedure THeaderCheckBoxTest.APressOnTheBoxNeverDrags;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[1] := 'B';
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.DragReorder := True;
    FHdr.CheckBoxes := True;
    FHdr.SectionCheckBox[1] := True;
    FHdr.Down(114, 13);
    FHdr.Move(250, 13);
    FHdr.Up(250, 13);
    AssertEquals('no drag from a box', 0, probe.Drags);
    AssertEquals('nothing moved', 'B', FHdr.SectionText[1]);
  finally
    probe.Free;
  end;
end;

{ ==== THeaderDragTest ==== }

procedure THeaderDragTest.ADragMovesTheSectionToTheDrop;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[0] := 'A';
    FHdr.SectionText[1] := 'B';
    FHdr.SectionText[2] := 'C';
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.OnSectionEndDrag := @probe.EndDrag;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(60, 12);
    FHdr.Move(250, 12);
    FHdr.Up(250, 12);
    AssertEquals('asked once', 1, probe.Drags);
    AssertEquals('from 0', 0, probe.DragFrom);
    AssertEquals('to the section dropped on', 2, probe.DragTo);
    AssertEquals('A moved to the end', 'BCA',
      FHdr.SectionText[0] + FHdr.SectionText[1] + FHdr.SectionText[2]);
    AssertEquals('OnSectionEndDrag after the move', 1, probe.EndDrags);
    AssertEquals('a drag is not a click', 0, probe.Clicks);
    AssertTrue('and sorts nothing', FHdr.Sort[2] = hsdNone);
  finally
    probe.Free;
  end;
end;

procedure THeaderDragTest.WithoutDragReorderItIsAClick;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[0] := 'A';
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.Down(50, 12);
    FHdr.Move(60, 12);
    FHdr.Move(250, 12);
    FHdr.Up(250, 12);
    AssertEquals('no drag', 0, probe.Drags);
    AssertEquals('nothing moved', 'A', FHdr.SectionText[0]);
    AssertEquals('the release clicks, as it always did', 1, probe.Clicks);
    AssertEquals('the section let go on', 2, probe.LastClick);
  finally
    probe.Free;
  end;
end;

procedure THeaderDragTest.ARefusedDragKeepsTheOrder;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    probe.Allow := False;
    FHdr.SectionText[0] := 'A';
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.OnSectionEndDrag := @probe.EndDrag;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);
    FHdr.Up(250, 12);
    AssertEquals('asked', 1, probe.Drags);
    AssertEquals('refused: nothing moved', 'A', FHdr.SectionText[0]);
    AssertEquals('and no end-drag', 0, probe.EndDrags);
  finally
    probe.Free;
  end;
end;

procedure THeaderDragTest.AShortMoveIsStillAClick;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(54, 12);   // 4 px: not past the threshold
    FHdr.Up(54, 12);
    AssertEquals('no drag', 0, probe.Drags);
    AssertEquals('a click', 1, probe.Clicks);
    AssertEquals('on section 0', 0, probe.LastClick);
  finally
    probe.Free;
  end;
end;

procedure THeaderDragTest.EscapeCancelsTheDrag;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[0] := 'A';
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);
    FHdr.Key(VK_ESCAPE);
    FHdr.UpRight(250, 12);   // another button let go first leaves the left release cancelled
    FHdr.Up(250, 12);
    AssertEquals('not asked', 0, probe.Drags);
    AssertEquals('nothing moved', 'A', FHdr.SectionText[0]);
    AssertEquals('and the release is no click', 0, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderDragTest.TheDragShowsWhereTheSectionLands;
var
  b: TBGRABitmap;
  plain, ghost: TBGRAPixel;
begin
  b := Render;
  try
    plain := b.GetPixel(50, 3);
  finally
    b.Free;
  end;
  FHdr.DragReorder := True;
  FHdr.Down(50, 12);
  FHdr.Move(250, 12);   // over section 2: section 0 lands AFTER it
  b := Render;
  try
    AssertTrue('a mark at the trailing edge of the target', IsMagenta(b.GetPixel(298, 12)));
    AssertFalse('not at its leading edge', IsMagenta(b.GetPixel(200, 12)));
    ghost := b.GetPixel(50, 3);
    AssertTrue('the dragged section is tinted', (ghost.red > plain.red + 40)
      and (ghost.blue > plain.blue + 40));
  finally
    b.Free;
  end;
  FHdr.Move(150, 12);
  FHdr.Up(150, 12);
  FHdr.Down(250, 12);   // now drag section 2 back over section 0
  FHdr.Move(50, 12);
  b := Render;
  try
    AssertTrue('moving toward the start: the target''s leading edge', IsMagenta(b.GetPixel(0, 12)));
  finally
    b.Free;
  end;
end;

procedure THeaderDragTest.MoveSectionCarriesTheSectionState;
var
  s: TTyHeaderSection;
begin
  FHdr.SectionText[0] := 'A';
  FHdr.SectionText[1] := 'B';
  FHdr.SectionText[2] := 'C';
  FHdr.Sort[0] := hsdDescending;
  FHdr.SectionChecked[0] := True;
  FHdr.SectionWidth[0] := 80;
  FHdr.MoveSection(0, 2);
  s := FHdr.Sections[2];
  AssertEquals('text', 'A', s.Text);
  AssertTrue('sort', s.SortDirection = hsdDescending);
  AssertTrue('check', s.Checked);
  AssertEquals('width', 80, s.Width);
  AssertEquals('the others shift down', 'BCA',
    FHdr.SectionText[0] + FHdr.SectionText[1] + FHdr.SectionText[2]);
  FHdr.MoveSection(2, 0);
  AssertEquals('and back: the others shift up', 'ABC',
    FHdr.SectionText[0] + FHdr.SectionText[1] + FHdr.SectionText[2]);
end;

procedure THeaderDragTest.ARightButtonEndsTheDragWithoutAClick;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[0] := 'A';
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);
    FHdr.UpRight(250, 12);   // the other button let go mid-drag
    FHdr.Up(250, 12);        // then the left one
    AssertEquals('nothing dropped', 0, probe.Drags);
    AssertEquals('nothing moved', 'A', FHdr.SectionText[0]);
    AssertEquals('and the left release is no click', 0, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderDragTest.AMirroredDragDropsUnderThePointer;
begin
  FHdr.BiDiMode := bdRightToLeft;
  FHdr.SectionText[0] := 'A';
  FHdr.SectionText[1] := 'B';
  FHdr.SectionText[2] := 'C';
  FHdr.DragReorder := True;
  { mirrored: section 0 is [200, 300), section 2 is [0, 100) }
  FHdr.Down(250, 12);
  FHdr.Move(50, 12);
  FHdr.Up(50, 12);
  AssertEquals('A went to the section under the pointer', 'BCA',
    FHdr.SectionText[0] + FHdr.SectionText[1] + FHdr.SectionText[2]);
end;

{ ==== THeaderSectionsTest ==== }

{ FHdr written to a binary stream and read into a fresh strip on the same form; the caller
  frees it. AProbe, when given, listens for OnSectionCheck on the fresh strip while it is read. }
function ReadBack(AForm: TForm; ACtl: TTyStyleController; ASource: THdr;
  AProbe: TProbe = nil): THdr;
var
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    ASource.Controller := nil;   // an unnamed, unowned controller has no name to be written by
    try
      ms.WriteComponent(ASource);
    finally
      ASource.Controller := ACtl;
    end;
    ms.Position := 0;
    Result := THdr.Create(AForm);
    Result.Parent := AForm;
    Result.Controller := ACtl;
    if AProbe <> nil then Result.OnSectionCheck := @AProbe.Check;
    ms.ReadComponent(Result);
  finally
    ms.Free;
  end;
end;

{ ASource as .lfm text. }
function AsText(ASource: THdr): string;
var
  bin, txt: TMemoryStream;
  ctl: TTyCustomStyleController;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  ctl := ASource.Controller;
  try
    ASource.Controller := nil;
    bin.WriteComponent(ASource);
    ASource.Controller := ctl;
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure THeaderSectionsTest.TheSectionsStreamAndReadBack;
var
  h2: THdr;
  s: TTyHeaderSection;
begin
  s := FHdr.Sections[1];
  s.Text := 'Size';
  s.MinWidth := 12;
  s.MaxWidth := 140;
  s.Width := 12;              // below the strip floor of 16: only its own MinWidth allows it
  s.Alignment := taRightJustify;
  s.SortDirection := hsdDescending;
  s.ImageName := 'search';
  s.ImageLayout := taRightJustify;
  s.CheckBox := True;
  s.Checked := True;
  s.Style := hsOwnerDraw;
  FHdr.Sections[2].Visible := False;
  FHdr.Sections[2].ImageIndex := 4;
  h2 := ReadBack(FForm, FCtl, FHdr);
  AssertEquals('every section comes back', 3, h2.Sections.Count);
  s := h2.Sections[1];
  AssertEquals('Text', 'Size', s.Text);
  AssertEquals('MinWidth', 12, s.MinWidth);
  AssertEquals('MaxWidth', 140, s.MaxWidth);
  AssertEquals('Width, read after the limits it was saved with', 12, s.Width);
  AssertTrue('Alignment', s.Alignment = taRightJustify);
  AssertTrue('SortDirection', s.SortDirection = hsdDescending);
  AssertEquals('ImageName', 'search', s.ImageName);
  AssertTrue('ImageLayout', s.ImageLayout = taRightJustify);
  AssertTrue('CheckBox', s.CheckBox);
  AssertTrue('Checked', s.Checked);
  AssertTrue('Style', s.Style = hsOwnerDraw);
  AssertFalse('Visible', h2.Sections[2].Visible);
  AssertEquals('an index without a name streams', 4, h2.Sections[2].ImageIndex);
  AssertEquals('the untouched section', 'WW', h2.Sections[0].Text);
  AssertEquals('its width', 100, h2.Sections[0].Width);
  { The reader adds items with TCollection.Add, so the constructor is what numbers them. }
  AssertEquals('read back, OriginalIndex = Index (0)', 0, h2.Sections[0].OriginalIndex);
  AssertEquals('read back, OriginalIndex = Index (2)', 2, h2.Sections[2].OriginalIndex);
  AssertEquals('Sections.Add numbers the new one too', 3, h2.Sections.Add.OriginalIndex);
end;

procedure THeaderSectionsTest.DefaultsAreNotWritten;
var
  t: string;
  p: Integer;
begin
  FHdr.Sections[0].ImageIndex := 0;      // no list, no name: the index is the key
  FHdr.Sections[1].ImageName := 'home';  // a name: the index is a view of it
  t := AsText(FHdr);
  p := Pos('Sections = <', t);
  AssertTrue('the collection is written', p > 0);
  t := Copy(t, p, MaxInt);
  t := Copy(t, 1, Pos('end>', t));       // the Sections block alone
  AssertTrue('a caption is written', Pos('Text = ''WW''', t) > 0);
  AssertEquals('Visible at its default is not', 0, Pos('Visible', t));
  AssertEquals('Width at its default is not', 0, Pos('Width', t));
  AssertEquals('nor Checked, CheckBox, Style, Alignment, SortDirection, ImageLayout', 0,
    Pos('Checked', t) + Pos('CheckBox', t) + Pos('Style', t) + Pos('Alignment', t)
    + Pos('SortDirection', t) + Pos('ImageLayout', t));
  AssertTrue('an index with no name is', Pos('ImageIndex = 0', t) > 0);
  AssertTrue('a name is', Pos('ImageName = ''home''', t) > 0);
  AssertEquals('the index a name stands for is not: one ImageIndex line in all', 1,
    Length(StringReplace(t, 'ImageIndex', 'ImageIndeX_', [rfReplaceAll])) - Length(t));
end;

procedure THeaderSectionsTest.ReadingAFormReportsNoCheck;
var
  h2: THdr;
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.Sections[0].Checked := True;
    h2 := ReadBack(FForm, FCtl, FHdr, probe);
    AssertTrue('read checked', h2.Sections[0].Checked);
    AssertEquals('a value a form file holds is not a change', 0, probe.Checks);
    h2.Sections[0].Checked := False;
    AssertEquals('one made after it is', 1, probe.Checks);
  finally
    probe.Free;
  end;
end;

procedure THeaderSectionsTest.AnIndexReadBeforeTheListBecomesItsName;
var
  coll: TTyImageCollection;
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
begin
  coll := TTyImageCollection.Create(nil);
  list := TTyVirtualImageList.Create(nil);
  try
    bmp := TBGRABitmap.Create(16, 16, BGRA(0, 0, 255));
    try
      coll.AddBitmap('a', bmp);
      coll.AddBitmap('b', bmp);
    finally
      bmp.Free;
    end;
    list.Collection := coll;
    list.Names.Text := 'a' + LineEnding + 'b';
    FHdr.Sections[0].ImageIndex := 1;   // as a form file does: before its Images is fixed up
    AssertEquals('no list yet: no name', '', FHdr.Sections[0].ImageName);
    AssertTrue('an index alone is what gets written', IsStoredProp(FHdr.Sections[0], 'ImageIndex'));
    FHdr.Images := list;
    AssertEquals('the list arrives: the name at that index is kept', 'b', FHdr.Sections[0].ImageName);
    AssertEquals('and the index is its view', 1, FHdr.Sections[0].ImageIndex);
    AssertFalse('a named icon writes its name, not the index a reorder would make stale',
      IsStoredProp(FHdr.Sections[0], 'ImageIndex'));
    FHdr.Images := nil;
  finally
    list.Free;
    coll.Free;
  end;
end;

procedure THeaderSectionsTest.OriginalIndexFollowsInsertsAndDeletesNotMoves;

  function Orig: string;
  var
    i: Integer;
  begin
    Result := '';
    for i := 0 to FHdr.Sections.Count - 1 do
      Result := Result + FHdr.Sections[i].Text + IntToStr(FHdr.Sections[i].OriginalIndex);
  end;

begin
  FHdr.SectionText[0] := 'A';
  FHdr.SectionText[1] := 'B';
  FHdr.SectionText[2] := 'C';
  AssertEquals('added in order', 'A0B1C2', Orig);
  FHdr.MoveSection(0, 2);
  AssertEquals('a move keeps them', 'B1C2A0', Orig);
  AssertEquals('found by it', 'A', FHdr.SectionFromOriginalIndex[0].Text);
  AssertNull('none past the end', FHdr.SectionFromOriginalIndex[7]);
  FHdr.InsertSection(1, 'X');
  AssertEquals('an insert takes its place and moves the later ones up', 'B2X1C3A0', Orig);
  FHdr.DeleteSection(1);
  AssertEquals('a delete closes the gap', 'B1C2A0', Orig);
  FHdr.DeleteSection(2);   // A, whose original place was 0
  AssertEquals('by original place, not by where it sat', 'B0C1', Orig);
end;

procedure THeaderSectionsTest.TheAccessorsReadAndWriteTheItems;
begin
  FHdr.SectionText[1] := 'Q';
  AssertEquals('SectionText writes the item', 'Q', FHdr.Sections[1].Text);
  FHdr.Sections[1].Width := 50;
  AssertEquals('SectionWidth reads it', 50, FHdr.SectionWidth[1]);
  FHdr.SectionWidth[1] := 3;
  AssertEquals('through the item''s clamp', TyHeaderMinSectionWidth, FHdr.Sections[1].Width);
  FHdr.SectionMinWidth[1] := 8;
  FHdr.SectionWidth[1] := 8;
  AssertEquals('its own MinWidth', 8, FHdr.Sections[1].Width);
  FHdr.Sort[2] := hsdAscending;
  AssertTrue('Sort', FHdr.Sections[2].SortDirection = hsdAscending);
  FHdr.SectionVisible[2] := False;
  AssertFalse('SectionVisible', FHdr.Sections[2].Visible);
  FHdr.SectionStyle[0] := hsOwnerDraw;
  AssertTrue('SectionStyle', FHdr.Sections[0].Style = hsOwnerDraw);
  AssertEquals('out of range reads the default text', '', FHdr.SectionText[9]);
  AssertTrue('and the default Visible', FHdr.SectionVisible[9]);
  AssertEquals('and no icon', -1, FHdr.SectionImageIndex[-1]);
  FHdr.SectionText[9] := 'nothing';    // and writes nothing, without raising
  AssertEquals('still three', 3, FHdr.SectionCount);
end;

procedure THeaderSectionsTest.AssignCopiesEverySectionProperty;
var
  a, b: TTyHeaderSection;
begin
  a := FHdr.Sections[0];
  b := FHdr.Sections[1];
  a.Text := 'Src';
  a.MinWidth := 10;
  a.MaxWidth := 200;
  a.Width := 11;
  a.Alignment := taCenter;
  a.SortDirection := hsdAscending;
  a.Visible := False;
  a.ImageName := 'home';
  a.ImageLayout := taRightJustify;
  a.CheckBox := True;
  a.Checked := True;
  a.Style := hsOwnerDraw;
  b.Assign(a);
  AssertEquals('Text', 'Src', b.Text);
  AssertEquals('MinWidth', 10, b.MinWidth);
  AssertEquals('MaxWidth', 200, b.MaxWidth);
  AssertEquals('Width, under its copied limits', 11, b.Width);
  AssertTrue('Alignment', b.Alignment = taCenter);
  AssertTrue('SortDirection', b.SortDirection = hsdAscending);
  AssertFalse('Visible', b.Visible);
  AssertEquals('ImageName', 'home', b.ImageName);
  AssertTrue('ImageLayout', b.ImageLayout = taRightJustify);
  AssertTrue('CheckBox', b.CheckBox);
  AssertTrue('Checked', b.Checked);
  AssertTrue('Style', b.Style = hsOwnerDraw);
  AssertEquals('its own place stays', 1, b.Index);
end;

procedure THeaderSectionsTest.AssigningSectionsCopiesTheCollection;
var
  h2: THdr;
begin
  FHdr.SectionText[2] := 'Last';
  h2 := THdr.Create(FForm);
  h2.Parent := FForm;
  h2.Sections := FHdr.Sections;
  AssertEquals('the sections are copied', 3, h2.SectionCount);
  AssertEquals('with their properties', 'Last', h2.SectionText[2]);
  AssertTrue('into the strip''s own collection', h2.Sections <> FHdr.Sections);
  AssertTrue('which still belongs to it', h2.Sections.HeaderControl = h2);
end;

procedure THeaderSectionsTest.AnItemIsNamedByItsText;
begin
  FHdr.SectionText[0] := 'Name';
  AssertEquals('the collection editor shows the caption', 'Name', FHdr.Sections[0].DisplayName);
  FHdr.SectionText[0] := '';
  AssertTrue('and the class name without one', FHdr.Sections[0].DisplayName <> '');
end;

procedure THeaderSectionsTest.ASectionAddedMidDragEndsTheDrag;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.OnSectionClick := @probe.Click;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);
    FHdr.InsertSection(0, 'X');   // the dragged section is not at index 0 any more
    FHdr.Up(250, 12);
    AssertEquals('the drag ended with the change: nothing is asked', 0, probe.Drags);
    AssertEquals('and the new section was not moved', 'X', FHdr.SectionText[0]);
    AssertEquals('and the release that ends it is no click', 0, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderSectionsTest.ADragReordersTheCollection;
begin
  FHdr.SectionText[0] := 'A';
  FHdr.DragReorder := True;
  FHdr.Down(50, 12);
  FHdr.Move(250, 12);
  FHdr.Up(250, 12);
  AssertEquals('the item itself moved', 'A', FHdr.Sections[2].Text);
  AssertEquals('it remembers where it started', 0, FHdr.Sections[2].OriginalIndex);
  AssertEquals('and its index is where it is now', 2, FHdr.Sections[2].Index);
end;

{ ==== THeaderCaptureTest ==== }

procedure THeaderCaptureTest.TrackSeen(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer;
  AState: TTyHeaderTrackState);
begin
  if AState = tsTrackEnd then Inc(FResizeProbeEnds);
end;

procedure THeaderCaptureTest.ResizeSeen(AHeader: TTyCustomHeaderControl; AIndex, AWidth: Integer);
begin
  Inc(FResizeProbeResizes);
  FResizeProbeWidth := AWidth;
end;

procedure THeaderCaptureTest.AStructuralChangeMidDragIsNoClick;
var
  probe: TProbe;
  kind: Integer;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.DragReorder := True;
    { Each kind of change of structure, made while section 0 is dragged over section 1:
      an insert, an append, a delete, a move. }
    for kind := 0 to 3 do
    begin
      FHdr.ClearSections;
      FHdr.AddSection('A', 100);
      FHdr.AddSection('B', 100);
      FHdr.AddSection('C', 100);
      probe.Drags := 0;
      probe.Clicks := 0;
      FHdr.Down(50, 12);
      FHdr.Move(150, 12);
      case kind of
        0: FHdr.InsertSection(0, 'X');   // a timer adds a column mid-drag
        1: FHdr.Sections.Add.Text := 'X';
        2: FHdr.DeleteSection(2);
        3: FHdr.MoveSection(1, 2);
      end;
      FHdr.Up(150, 12);
      AssertEquals(Format('change %d: the drag is called off, nothing asked', [kind]), 0, probe.Drags);
      AssertEquals(Format('change %d: and its release is no click', [kind]), 0, probe.Clicks);
      AssertTrue(Format('change %d: so nothing is sorted', [kind]),
        (FHdr.Sort[0] = hsdNone) and (FHdr.Sort[1] = hsdNone));
    end;
    FHdr.Down(50, 12);
    FHdr.Up(50, 12);
    AssertEquals('the next press clicks as ever', 1, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderCaptureTest.AfterADropTheNextClickCounts;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FForm.HandleNeeded;
    FHdr.HandleNeeded;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);   // the drag takes the capture
    FHdr.Up(250, 12);     // and the drop lets go of it itself
    AssertEquals('dropped', 1, probe.Drags);
    FHdr.Down(150, 12);
    FHdr.Up(150, 12);
    AssertEquals('letting go of its own capture did not call off the next click', 1, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderCaptureTest.ACaptionBatchMidDragKeepsTheDrag;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[0] := 'A';
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);
    FHdr.Sections.BeginUpdate;     // a caption refreshed in a batch: nothing moved
    FHdr.Sections[1].Text := 'B (3)';
    FHdr.Sections.EndUpdate;
    FHdr.Sections[2] := FHdr.Sections[2];
    FHdr.Up(250, 12);
    AssertEquals('the drag is still on and drops', 1, probe.Drags);
    AssertEquals('A moved', 'A', FHdr.SectionText[2]);
    AssertEquals('no click', 0, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderCaptureTest.ALostCaptureEndsTheDrag;
var
  probe: TProbe;
  b: TBGRABitmap;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[0] := 'A';
    FHdr.OnSectionClick := @probe.Click;
    FHdr.OnSectionDrag := @probe.Drag;
    FForm.HandleNeeded;
    FHdr.HandleNeeded;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);
    FHdr.Perform(LM_CANCELMODE, 0, 0);   // a modal dialog or another app takes the mouse
    b := Render;
    try
      AssertFalse('no drop mark left on screen', IsMagenta(b.GetPixel(298, 12)));
    finally
      b.Free;
    end;
    FHdr.Up(250, 12);
    AssertEquals('nothing dropped', 0, probe.Drags);
    AssertEquals('nothing moved', 'A', FHdr.SectionText[0]);
    AssertEquals('and the release that may still come is no click', 0, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderCaptureTest.ALostCaptureEndsTheResize;
var
  trackEnds, resizes, lastW: Integer;
  probe: TProbe;
begin
  FForm.HandleNeeded;
  FHdr.HandleNeeded;
  FHdr.Down(100, 12);     // the 0|1 boundary
  FHdr.Move(120, 12);
  AssertEquals('dragged wider', 120, FHdr.SectionWidth[0]);
  FResizeProbeEnds := 0;
  FResizeProbeResizes := 0;
  FHdr.OnSectionTrack := @TrackSeen;
  FHdr.OnSectionResize := @ResizeSeen;
  FHdr.Perform(LM_CANCELMODE, 0, 0);
  trackEnds := FResizeProbeEnds;
  resizes := FResizeProbeResizes;
  lastW := FResizeProbeWidth;
  AssertEquals('the drag is closed (tsTrackEnd)', 1, trackEnds);
  AssertEquals('and the settled width reported once', 1, resizes);
  AssertEquals('at the width it had', 120, lastW);
  FHdr.Hover(160, 12);   // back over the strip, no button held
  AssertEquals('a hover does not resize any more', 120, FHdr.SectionWidth[0]);
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.Down(170, 12);
    FHdr.Up(170, 12);
    AssertEquals('the next click is a click, not the end of the old resize', 1, probe.Clicks);
    AssertEquals('on the section under it', 1, probe.LastClick);
  finally
    probe.Free;
  end;
end;

procedure THeaderCaptureTest.ARealReleaseStillDrops;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.SectionText[0] := 'A';
    FHdr.OnSectionDrag := @probe.Drag;
    FHdr.OnSectionClick := @probe.Click;
    FForm.HandleNeeded;
    FHdr.HandleNeeded;
    FHdr.DragReorder := True;
    FHdr.Down(50, 12);
    FHdr.Move(250, 12);
    { The way LCL delivers a release: it lets go of the capture first, then calls MouseUp. }
    FHdr.Perform(LM_LBUTTONUP, 0, PtrInt(Word(250) or (Word(12) shl 16)));
    AssertEquals('the release is not taken for a lost capture: it drops', 1, probe.Drags);
    AssertEquals('A moved', 'A', FHdr.SectionText[2]);
    AssertEquals('no click', 0, probe.Clicks);
  finally
    probe.Free;
  end;
end;

procedure THeaderCaptureTest.AMoveTakesTheKeyboardSectionAlong;
var
  probe: TProbe;
begin
  probe := TProbe.Create;
  try
    FHdr.OnSectionClick := @probe.Click;
    FHdr.SectionText[0] := 'A';
    FHdr.SectionText[1] := 'B';
    FHdr.SectionText[2] := 'C';
    FHdr.Key(VK_HOME);            // the keyboard is on A (0)
    FHdr.MoveSection(0, 2);       // B C A: the keyboard's section is now 2
    FHdr.Key(VK_SPACE);
    AssertEquals('Space clicks the moved section', 2, probe.LastClick);
    FHdr.Key(VK_LEFT);            // on C (1)
    FHdr.MoveSection(0, 2);       // C A B: C slides down to 0
    FHdr.Key(VK_SPACE);
    AssertEquals('a section shifted toward the start keeps the keyboard', 0, probe.LastClick);
    FHdr.MoveSection(2, 0);       // B C A: C shifts up to 1
    FHdr.Key(VK_SPACE);
    AssertEquals('and one shifted toward the end', 1, probe.LastClick);
    AssertEquals('it is C all along', 'C', FHdr.SectionText[probe.LastClick]);
  finally
    probe.Free;
  end;
end;

initialization
  RegisterTest(THeaderCaptureTest);
  RegisterTest(THeaderSectionsTest);
  RegisterTest(THeaderLayoutTest);
  RegisterTest(THeaderImageTest);
  RegisterTest(THeaderOwnerDrawTest);
  RegisterTest(THeaderCheckBoxTest);
  RegisterTest(THeaderDragTest);
end.
