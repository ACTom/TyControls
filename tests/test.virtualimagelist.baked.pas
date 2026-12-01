unit test.virtualimagelist.baked;
{$mode objfpc}{$H+}

{ TTyVirtualImageList after it became a TCustomImageList.

  The reparent adds a whole second identity to a class twenty-one properties point at, and
  every way it can go wrong is SILENT -- FPC issues no diagnostic for a method that hides a
  non-virtual inherited one, and none of the failures below would fail a compile or show up in
  an existing test. These are the guards for the three invariants the design rests on, each of
  which was a measured defect on a first patched build:

  ONE COUNT. `function Count` returning Names.Count HID the inherited property: the same object
  answered 2 through a TTyVirtualImageList reference and 0 through a TCustomImageList one. The
  function is gone and these pin that the two agree.

  COUNT IS A READ. TCustomImageList.Count routes through GetResolution(FWidth), and
  GetResolution CREATES a resolution for a width that is not registered -- so on a list whose
  base width was not registered, one bounds check rescales every image (measured:
  ResolutionCount 2 -> 3). ApplySize registers the base width first; this pins that.

  ONE SIZE. DefaultSize and Width were independent fields, so the same object drew at 20px
  through one reference type and 16px through the other -- silently, in the size a user sees.

  And the streaming guard, which is the one that would damage a user's files rather than their
  pixels: TCustomImageList wants to write a pixel blob into every .lfm. Dropping it OUTRIGHT
  (rather than emptying it) is what keeps an existing form byte-identical, and re-registering
  Left/Top by hand is what stops the component's designer position being lost with it. }

interface

uses
  Classes, SysUtils, Types, Graphics, GraphType, ImgList, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.ImageCollection;

type
  TVirtualImageListBakedTest = class(TTestCase)
  private
    FColl: TTyImageCollection;
    FList: TTyVirtualImageList;
    FAnnounced: Integer;
    FAnnouncedWhileLoading: Boolean;
    FLinkFired: Integer;
    FCountWhenLinkFired: Integer;
    procedure AddImage(const AName: string; AColor: TBGRAPixel);
    procedure AddMaster(const AName: string; ASize: Integer; AColor: TBGRAPixel);
    { The centre pixel of a baked slot as $AARRGGBB, read from the list's own storage. This is
      what a stock LCL consumer gets; RenderIndex would ask the source and prove nothing. }
    function SlotArgb(AWidth, AIndex: Integer): Int64;
    procedure ListAnnounced(Sender: TObject);
    procedure CollectionAnnounced(Sender: TObject);
    procedure LinkFired(Sender: TObject);
    procedure LinkAddsAName(Sender: TObject);
    procedure LinkRefills(Sender: TObject);
    function AddItem(const AName: string; AColor: TBGRAPixel): TTyImageItem;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TheBakedCountAgreesWithTheNameCount;
    procedure BothReferenceTypesReportTheSameCount;
    procedure AskingForTheCountDoesNotGrowTheList;
    procedure DefaultSizeAndWidthAreOneState;
    procedure AnUnresolvableNameKeepsItsSlot;
    procedure SingleResolutionRegistersOnlyTheBase;
    procedure ChangingNamesRebakes;
    { #202: a name added at the end renders that name and nothing else. }
    procedure AddingNamesAtTheEndRebuildsNothing;
    procedure AnImageAddedBesideEachNameRebuildsNothing;
    procedure AddedNamesGetTheirOwnPictures;
    procedure AnAddedNameIsBakedAtEveryWidth;
    procedure ABracketedBatchAnnouncesOnce;
    procedure ALinkedConsumerSeesTheAddedImage;
    procedure InsertingAndDeletingKeepSlotsInStep;
    procedure AssigningTheSameNamesDoesNothing;
    procedure ANameAddedFromInsideARebuildGetsOneSlot;
    { ...and the slots it keeps must still be right: every route that changes what a name draws,
      seen AT ONCE -- the list observes its collection, so nothing else is done to the list
      before the slot is read (#309; these used to add a name first to provoke the rebuild).
      Each test has only the affected name in the list, so no other route can rebuild it by luck. }
    procedure ReplacingAnImageRefreshesItsSlot;
    procedure NewPixelsOnAnItemRefreshItsSlot;
    procedure RenamingAnImageBlanksTheOldName;
    procedure RenamingAnImageFillsTheNewName;
    procedure DeletingAnImageBlanksItsSlot;
    procedure AddingAResolutionRefreshesItsSlot;
    procedure ReorderingTiedMastersRefreshesItsSlot;
    procedure AChangeFromBeforeTheBakeKeepsTheSlot;
    procedure AssigningOverAnItemBlanksItsOldName;
    procedure AssigningOverAnItemFillsItsNewName;
    procedure ClearingTheCollectionBlanksEverySlot;
    procedure ALateImageFillsItsBlankSlot;
    procedure LosingTheCollectionBlanksTheSlots;
    procedure ClearingTheBakedSideIsRepaired;
    procedure ResizingTheBakedSideIsRepaired;
    procedure ItStillRendersOnDemandAtAnySize;
    procedure NoPixelBlobReachesTheLfm;
    procedure TheDesignerPositionSurvivesStreaming;
    procedure ItReportsTheLibraryVersion;
    { #309: the list follows its collection. }
    procedure AnEditedCollectionTellsTheConsumersOnce;
    procedure AnImageUnderAnotherNameCostsNothing;
    procedure ACollectionBatchIsHeardOnce;
    procedure ALoadedCollectionIsHeardOnce;
    procedure AFreedListLeavesTheCollection;
    { #309: AutoFill. }
    procedure AutoFillShowsTheWholeCollectionInOrder;
    procedure AutoFillFollowsAnAddedImageWithoutARebuild;
    procedure AutoFillFollowsARenameAndADelete;
    procedure AutoFillPutsBackAWriteToNames;
    procedure AutoFillRefusesNamesInTheDesigner;
    procedure TurningAutoFillOffKeepsTheNames;
    procedure AutoFillFollowsANewCollection;
    procedure AFreshListStreamsNeitherNewProperty;
    procedure AutoFillStreamsInsteadOfTheNames;
    { #309: TintImages. }
    procedure TintImagesRoundTrips;
    procedure WithoutTintImagesAnImageKeepsItsColours;
    procedure TintImagesDrawsAnImageInTheHostInk;
    procedure TintImagesKeepsTheMaskAndATranslucentInkFadesIt;
    procedure TintImagesAnswersTakesHostInk;
    procedure TintImagesBakesInTheGlyphColorRule;
    procedure ATintedImageFollowsTheCollection;
    { The review round of #309. }
    procedure ReplacingAnImageKeepsItsPlace;
    procedure AListTakenOffItsOwnerLeavesTheCollection;
    procedure AListTakenOffItsOwnerLeavesTheIconFont;
    procedure AFreedCollectionEmptiesAnAutoFillList;
    procedure AFormTakenApartRebuildsNothing;
    procedure AHandlerThatRefillsDoesNotRecurse;
    procedure AutoFillTakesAnUnchangedNamesWriteInTheDesigner;
  end;

implementation

uses
  Forms, tyControls.IconFont,
  test.danglingrefs;   // BeginPoison / EndPoison

type
  { A list as the form designer holds it. SetDesigning is protected on TComponent. }
  TDesignedList = class(TTyVirtualImageList)
  public
    procedure EnterDesigner;
  end;

procedure TDesignedList.EnterDesigner;
begin
  SetDesigning(True);
end;

{ AComponent as .lfm text. }
function StreamText(AComponent: TComponent): string;
var
  ms, asText: TMemoryStream;
  txt: TStringList;
begin
  ms := TMemoryStream.Create;
  asText := TMemoryStream.Create;
  txt := TStringList.Create;
  try
    ms.WriteComponent(AComponent);
    ms.Position := 0;
    ObjectBinaryToText(ms, asText);
    asText.Position := 0;
    txt.LoadFromStream(asText);
    Result := txt.Text;
  finally
    txt.Free;
    asText.Free;
    ms.Free;
  end;
end;

{ ASource written and read back into ATarget (an existing instance: no class lookup). }
procedure StreamInto(ASource, ATarget: TComponent);
var
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    ms.WriteComponent(ASource);
    ms.Position := 0;
    ms.ReadComponent(ATarget);
  finally
    ms.Free;
  end;
end;

{ The pixel at the centre of a bitmap, $AARRGGBB. }
function CentreArgb(ABmp: TBGRABitmap): Int64;
var
  px: TBGRAPixel;
begin
  px := ABmp.GetPixel(ABmp.Width div 2, ABmp.Height div 2);
  Result := (Int64(px.alpha) shl 24) or (Int64(px.red) shl 16) or (Int64(px.green) shl 8)
    or Int64(px.blue);
end;

var
  WidgetSetReady: Boolean = False;

procedure NeedWidgetSet;
begin
  if WidgetSetReady then Exit;
  Forms.Application.Initialize;
  WidgetSetReady := True;
end;

procedure TVirtualImageListBakedTest.AddImage(const AName: string; AColor: TBGRAPixel);
var bmp: TBGRABitmap;
begin
  bmp := TBGRABitmap.Create(32, 32, AColor);
  try
    FColl.AddBitmap(AName, bmp);
  finally
    bmp.Free;
  end;
end;

procedure TVirtualImageListBakedTest.AddMaster(const AName: string; ASize: Integer;
  AColor: TBGRAPixel);
var bmp: TBGRABitmap;
begin
  bmp := TBGRABitmap.Create(ASize, ASize, AColor);
  try
    FColl.AddMasterBitmap(AName, bmp);
  finally
    bmp.Free;
  end;
end;

function TVirtualImageListBakedTest.SlotArgb(AWidth, AIndex: Integer): Int64;
var
  raw: TRawImage;
  p: PByte;
begin
  FList.Resolution[AWidth].GetRawImage(AIndex, raw);
  p := raw.Data + ((AWidth div 2) * AWidth + (AWidth div 2)) * 4;
  Result := (Int64(p[3]) shl 24) or (Int64(p[2]) shl 16) or (Int64(p[1]) shl 8) or Int64(p[0]);
end;

procedure TVirtualImageListBakedTest.ListAnnounced(Sender: TObject);
begin
  Inc(FAnnounced);
end;

procedure TVirtualImageListBakedTest.CollectionAnnounced(Sender: TObject);
begin
  Inc(FAnnounced);
  if csLoading in TComponent(Sender).ComponentState then FAnnouncedWhileLoading := True;
end;

procedure TVirtualImageListBakedTest.LinkFired(Sender: TObject);
begin
  Inc(FLinkFired);
  FCountWhenLinkFired := FList.Count;
end;

procedure TVirtualImageListBakedTest.LinkRefills(Sender: TObject);
begin
  Inc(FLinkFired);
  if FLinkFired > 10 then Exit;   // the brake a recursing Refill would otherwise not have
  FList.Refill;
end;

procedure TVirtualImageListBakedTest.LinkAddsAName(Sender: TObject);
begin
  Inc(FLinkFired);
  if FLinkFired = 1 then FList.Names.Add('red');
end;

function TVirtualImageListBakedTest.AddItem(const AName: string; AColor: TBGRAPixel): TTyImageItem;
var bmp: TBGRABitmap;
begin
  { Straight into Images, which is the only way to get two masters of one size under one name. }
  Result := FColl.Images.Add;
  Result.ImageName := AName;
  bmp := TBGRABitmap.Create(32, 32, AColor);
  try
    Result.SetBitmap(bmp);
  finally
    bmp.Free;
  end;
end;

procedure TVirtualImageListBakedTest.SetUp;
begin
  NeedWidgetSet;
  FAnnounced := 0;
  FAnnouncedWhileLoading := False;
  FLinkFired := 0;
  FCountWhenLinkFired := -1;
  FColl := TTyImageCollection.Create(nil);
  FList := TTyVirtualImageList.Create(nil);
  AddImage('red', BGRA(255, 0, 0, 255));
  AddImage('green', BGRA(0, 255, 0, 255));
  AddImage('blue', BGRA(0, 0, 255, 255));
  FList.Collection := FColl;
end;

procedure TVirtualImageListBakedTest.TearDown;
begin
  FList.Free;
  FColl.Free;
end;

procedure TVirtualImageListBakedTest.TheBakedCountAgreesWithTheNameCount;
begin
  FList.Names.Text := 'red' + LineEnding + 'green' + LineEnding + 'blue';
  AssertEquals('one baked image per name', FList.Names.Count, FList.Count);
end;

procedure TVirtualImageListBakedTest.BothReferenceTypesReportTheSameCount;
var
  asLcl: TCustomImageList;
begin
  { THE regression this class exists to prevent. With `function Count` still declared, this
    assertion read 3 against 0 -- and nothing in the compiler or the test suite said a word. }
  FList.Names.Text := 'red' + LineEnding + 'green' + LineEnding + 'blue';
  asLcl := FList;
  AssertEquals('the same object, the same count, whichever way it is held',
    FList.Count, asLcl.Count);
end;

procedure TVirtualImageListBakedTest.AskingForTheCountDoesNotGrowTheList;
var
  before, i: Integer;
begin
  { A bounds check must not mutate the thing it is checking. TCustomImageList.Count routes
    through GetResolution(FWidth), and GetResolution CREATES what it cannot find -- so on a
    list whose base width is unregistered, every `AIndex < Images.Count` in the library grows
    it. Twenty-six call sites do exactly that.

    WHAT THIS DOES AND DOES NOT GUARD, said plainly because two earlier versions of it were
    fake. I could not construct a failing case: removing the base width from ApplySize's
    RegisterResolutions call does NOT make this fail, because the fill itself asks for that
    width and normalises the list before any test can look. So this is not a guard against
    getting ApplySize's argument order wrong -- it is a guard against a future change that
    makes Count lazily create on the STEADY state, which is the shape that would grow without
    bound. That is worth pinning and this pins it; the registration order is documented in the
    class comment instead, where an unverifiable claim belongs. }
  FList.Names.Text := 'red' + LineEnding + 'green';
  AssertEquals('the count is right', 2, FList.Count);
  before := FList.ResolutionCount;
  AssertTrue('some resolutions exist', before > 0);
  for i := 1 to 5 do
    AssertEquals('the count stays right', 2, FList.Count);
  AssertEquals('and repeated bounds checks registered nothing new',
    before, FList.ResolutionCount);
end;

procedure TVirtualImageListBakedTest.DefaultSizeAndWidthAreOneState;
begin
  FList.Names.Text := 'red';
  FList.DefaultSize := 24;
  AssertEquals('DefaultSize is what was asked for', 24, FList.DefaultSize);
  AssertEquals('and Width is the same number', 24, FList.Width);
  AssertEquals('square', 24, FList.Height);
  { The failure this replaces: DefaultSize = 20 while Width = 16 on the same object, so it drew
    at two different sizes depending on how the caller had declared its variable. }
  AssertEquals('no divergence', FList.DefaultSize, FList.Width);
end;

procedure TVirtualImageListBakedTest.AnUnresolvableNameKeepsItsSlot;
var
  bmp: TBitmap;
begin
  { Several controls here carry hand-written index constants, so a fill that skipped a bad name
    would renumber everything after it -- silently, and only for the user whose icon is
    missing. }
  FList.Names.Text := 'red' + LineEnding + 'nope' + LineEnding + 'blue';
  AssertEquals('the bad name kept its slot', 3, FList.Count);
  bmp := TBitmap.Create;
  try
    FList.GetBitmap(2, bmp);
    AssertEquals('and slot 2 is still a real image', FList.Width, bmp.Width);
  finally
    bmp.Free;
  end;
end;

procedure TVirtualImageListBakedTest.SingleResolutionRegistersOnlyTheBase;
begin
  FList.MultiResolution := False;
  FList.Names.Text := 'red' + LineEnding + 'green';
  AssertEquals('one registered width', 1, FList.ResolutionCount);
  AssertEquals('still every name', 2, FList.Count);
end;

procedure TVirtualImageListBakedTest.ChangingNamesRebakes;
var before: Integer;
begin
  FList.Names.Text := 'red' + LineEnding + 'green';
  before := FList.FillCount;
  FList.Names[0] := 'blue';
  AssertTrue('changing a name rebuilds the list', FList.FillCount > before);
  AssertEquals('and the baked side followed', 2, FList.Count);
  AssertEquals('slot 0 draws the new name', $FF0000FF, SlotArgb(16, 0));
  AssertEquals('slot 1 is untouched', $FF00FF00, SlotArgb(16, 1));
end;

procedure TVirtualImageListBakedTest.AddingNamesAtTheEndRebuildsNothing;
var before: Integer;
begin
  { THE defect in #202. Each of these used to clear the list and render every name again at four
    widths, so a loop of N adds cost 2N^2 renders: 56 s for 100 Lucide icons. }
  before := FList.FillCount;
  FList.Names.Add('red');
  FList.Names.Add('green');
  FList.Names.Add('blue');
  AssertEquals('no add rebuilt the list', before, FList.FillCount);
  AssertEquals('the baked side still followed', 3, FList.Count);
end;

procedure TVirtualImageListBakedTest.AnImageAddedBesideEachNameRebuildsNothing;
var before: Integer;
begin
  { The natural raster loop: every pass changes the collection, so "the collection changed, start
    again" would leave this one quadratic. A NEW name cannot change what an old slot draws. }
  before := FList.FillCount;
  AddImage('one', BGRA(128, 0, 0, 255));
  FList.Names.Add('one');
  AddImage('two', BGRA(0, 128, 0, 255));
  FList.Names.Add('two');
  AddImage('three', BGRA(0, 0, 128, 255));
  FList.Names.Add('three');
  AssertEquals('no pass rebuilt the list', before, FList.FillCount);
  AssertEquals('every slot arrived', 3, FList.Count);
  AssertEquals('slot 0', $FF800000, SlotArgb(16, 0));
  AssertEquals('slot 2', $FF000080, SlotArgb(16, 2));
end;

procedure TVirtualImageListBakedTest.AddedNamesGetTheirOwnPictures;
begin
  FList.Names.Add('red');
  FList.Names.Add('green');
  FList.Names.Add('blue');
  AssertEquals('slot 0', $FFFF0000, SlotArgb(16, 0));
  AssertEquals('slot 1', $FF00FF00, SlotArgb(16, 1));
  AssertEquals('slot 2', $FF0000FF, SlotArgb(16, 2));
end;

procedure TVirtualImageListBakedTest.AnAddedNameIsBakedAtEveryWidth;
begin
  { A flat colour scales to itself, so these masters differ on purpose: a slot only shows the
    right colour at a width if that width was really rendered and not scaled from the base.
    The pick is the smallest master at least the width asked for. }
  AddMaster('multi', 16, BGRA(255, 0, 0, 255));
  AddMaster('multi', 32, BGRA(0, 255, 0, 255));
  AddMaster('multi', 48, BGRA(0, 0, 255, 255));
  FList.Names.Add('red');
  FList.Names.Add('multi');
  AssertEquals('16 uses the 16 master', $FFFF0000, SlotArgb(16, 1));
  AssertEquals('24 uses the 32 master', $FF00FF00, SlotArgb(24, 1));
  AssertEquals('32 uses the 32 master', $FF00FF00, SlotArgb(32, 1));
  AssertEquals('48 uses the 48 master', $FF0000FF, SlotArgb(48, 1));
end;

procedure TVirtualImageListBakedTest.ABracketedBatchAnnouncesOnce;
var before: Integer;
begin
  { What the docs tell people to write for a batch. }
  FList.AddHandlerOnChange(@ListAnnounced);
  before := FList.FillCount;
  FList.Names.BeginUpdate;
  try
    FList.Names.Add('red');
    FList.Names.Add('green');
    FList.Names.Add('blue');
    AssertEquals('nothing is baked inside the bracket', 0, FList.Count);
  finally
    FList.Names.EndUpdate;
  end;
  AssertEquals('one announcement for the whole batch', 1, FAnnounced);
  AssertEquals('no rebuild', before, FList.FillCount);
  AssertEquals('every slot arrived', 3, FList.Count);
end;

procedure TVirtualImageListBakedTest.ALinkedConsumerSeesTheAddedImage;
var link: TChangeLink;
begin
  { LCL controls and TTyTreeView learn about a change through a TChangeLink and nothing else. The
    rebuild told them while the list was empty; an add has to tell them with the image in place. }
  link := TChangeLink.Create;
  try
    link.OnChange := @LinkFired;
    FList.RegisterChanges(link);
    FList.Names.Add('red');
    AssertEquals('the consumer was told once', 1, FLinkFired);
    AssertEquals('and the new image was already there', 1, FCountWhenLinkFired);
    FList.UnRegisterChanges(link);
  finally
    link.Free;
  end;
end;

procedure TVirtualImageListBakedTest.InsertingAndDeletingKeepSlotsInStep;
begin
  FList.Names.Text := 'red' + LineEnding + 'green';
  FList.Names.Insert(0, 'blue');
  AssertEquals('three after the insert', 3, FList.Count);
  AssertEquals('slot 0 is the inserted name', $FF0000FF, SlotArgb(16, 0));
  AssertEquals('slot 1 moved along', $FFFF0000, SlotArgb(16, 1));
  AssertEquals('slot 2 moved along', $FF00FF00, SlotArgb(16, 2));
  FList.Names.Delete(1);
  AssertEquals('two after the delete', 2, FList.Count);
  AssertEquals('slot 0 stayed', $FF0000FF, SlotArgb(16, 0));
  AssertEquals('slot 1 closed up', $FF00FF00, SlotArgb(16, 1));
end;

procedure TVirtualImageListBakedTest.AssigningTheSameNamesDoesNothing;
var
  link: TChangeLink;
  before: Integer;
begin
  FList.Names.Text := 'red' + LineEnding + 'green';
  before := FList.FillCount;
  link := TChangeLink.Create;
  try
    link.OnChange := @LinkFired;
    FList.RegisterChanges(link);
    FList.Names.Text := 'red' + LineEnding + 'green';
    AssertEquals('nothing was rebuilt', before, FList.FillCount);
    AssertEquals('and consumers have nothing to redraw', 0, FLinkFired);
    FList.UnRegisterChanges(link);
  finally
    link.Free;
  end;
end;

procedure TVirtualImageListBakedTest.ANameAddedFromInsideARebuildGetsOneSlot;
var link: TChangeLink;
begin
  { A consumer told about a rebuild may add a name from its handler. It used to be told from
    inside the rebuild's Clear, with the fill still running; it is told at the end now (#309),
    but either way the name must end up with exactly one slot: baked once by the fill and again
    on its own, every later index would be off by one. }
  link := TChangeLink.Create;
  try
    link.OnChange := @LinkAddsAName;
    FList.RegisterChanges(link);
    FList.Refill;
    FList.UnRegisterChanges(link);
  finally
    link.Free;
  end;
  AssertEquals('the one name', 1, FList.Names.Count);
  AssertEquals('has one slot', 1, FList.Count);
end;

procedure TVirtualImageListBakedTest.ReplacingAnImageRefreshesItsSlot;
begin
  FList.Names.Text := 'red' + LineEnding + 'green';
  AddImage('red', BGRA(128, 0, 128, 255));
  AssertEquals('the replaced image, with nothing else done to the list', $FF800080, SlotArgb(16, 0));
  AssertEquals('the other slot', $FF00FF00, SlotArgb(16, 1));
end;

procedure TVirtualImageListBakedTest.NewPixelsOnAnItemRefreshItsSlot;
var bmp: TBGRABitmap;
begin
  FList.Names.Add('red');
  bmp := TBGRABitmap.Create(32, 32, BGRA(128, 0, 128, 255));
  try
    FColl.Images[0].SetBitmap(bmp);
  finally
    bmp.Free;
  end;
  AssertEquals('the item''s new pixels', $FF800080, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.RenamingAnImageBlanksTheOldName;
begin
  FList.Names.Add('red');
  FColl.Images[0].ImageName := 'renamed';
  AssertEquals('the old name has nothing to draw', 0, SlotArgb(16, 0) shr 24);
end;

procedure TVirtualImageListBakedTest.RenamingAnImageFillsTheNewName;
begin
  FList.Names.Add('renamed');
  AssertEquals('nothing is called that yet', 0, SlotArgb(16, 0) shr 24);
  FColl.Images[0].ImageName := 'renamed';
  AssertEquals('the new name took the picture', $FFFF0000, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.DeletingAnImageBlanksItsSlot;
begin
  FList.Names.Add('red');
  FColl.Images.Delete(0);
  AssertEquals('the deleted image is gone', 0, SlotArgb(16, 0) shr 24);
  AssertEquals('and the slot is still there', 1, FList.Count);
end;

procedure TVirtualImageListBakedTest.AddingAResolutionRefreshesItsSlot;
begin
  FList.Names.Add('red');
  AssertEquals('48 stretches the one master', $FFFF0000, SlotArgb(48, 0));
  AddMaster('red', 64, BGRA(0, 0, 255, 255));
  AssertEquals('48 now scales down from the new master', $FF0000FF, SlotArgb(48, 0));
  AssertEquals('16 still picks the closer one', $FFFF0000, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.ReorderingTiedMastersRefreshesItsSlot;
var
  first, second: TTyImageItem;
begin
  { Two masters of one size under one name: the pick keeps the first in authoring order, so moving
    one changes what the name draws. }
  first := AddItem('tie', BGRA(128, 0, 0, 255));
  second := AddItem('tie', BGRA(0, 128, 0, 255));
  FList.Names.Add('tie');
  AssertEquals('the first master wins', $FF800000, SlotArgb(16, 0));
  second.Index := first.Index;
  AssertEquals('the other one is first now', $FF008000, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.AChangeFromBeforeTheBakeKeepsTheSlot;
var
  first, second: TTyImageItem;
  before: Integer;
begin
  { Moving a master is the one change that records its name's stamp last, so the stamp can equal
    the one the bake recorded. The slot already shows that change and must not be rebuilt for it. }
  first := AddItem('tie', BGRA(128, 0, 0, 255));
  second := AddItem('tie', BGRA(0, 128, 0, 255));
  second.Index := first.Index;
  FList.Names.Add('tie');
  before := FList.FillCount;
  AddImage('new', BGRA(0, 0, 128, 255));
  FList.Names.Add('new');
  AssertEquals('the kept slot was already right', before, FList.FillCount);
end;

procedure TVirtualImageListBakedTest.AssigningOverAnItemBlanksItsOldName;
var src: TTyImageItem;
begin
  src := AddItem('other', BGRA(128, 0, 128, 255));
  FList.Names.Add('red');
  FColl.Images[0].Assign(src);
  AssertEquals('red lost its only master', 0, SlotArgb(16, 0) shr 24);
end;

procedure TVirtualImageListBakedTest.AssigningOverAnItemFillsItsNewName;
var src: TTyImageItem;
begin
  { Item 0 was 'red'. It becomes a 'green' that comes before the original, so it wins the tie. }
  src := AddItem('green', BGRA(128, 0, 128, 255));
  FList.Names.Add('green');
  AssertEquals('the original green wins for now', $FF00FF00, SlotArgb(16, 0));
  FColl.Images[0].Assign(src);
  AssertEquals('the earlier master wins now', $FF800080, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.ClearingTheCollectionBlanksEverySlot;
begin
  FList.Names.Text := 'red' + LineEnding + 'green';
  FColl.Clear;
  AssertEquals('red is gone at once', 0, SlotArgb(16, 0) shr 24);
  AssertEquals('green is gone at once', 0, SlotArgb(16, 1) shr 24);
  AddImage('blue', BGRA(0, 0, 255, 255));
  FList.Names.Add('blue');
  AssertEquals('red is gone', 0, SlotArgb(16, 0) shr 24);
  AssertEquals('green is gone', 0, SlotArgb(16, 1) shr 24);
  AssertEquals('the new one is there', $FF0000FF, SlotArgb(16, 2));
end;

procedure TVirtualImageListBakedTest.ALateImageFillsItsBlankSlot;
begin
  FList.Names.Add('late');
  AssertEquals('nothing to draw yet', 0, SlotArgb(16, 0) shr 24);
  AddImage('late', BGRA(128, 0, 128, 255));
  AssertEquals('the image arrived', $FF800080, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.LosingTheCollectionBlanksTheSlots;
begin
  FList.Names.Add('red');
  FreeAndNil(FColl);
  FList.Names.Add('green');
  AssertEquals('the source is gone', 0, SlotArgb(16, 0) shr 24);
  AssertEquals('both slots are there', 2, FList.Count);
end;

procedure TVirtualImageListBakedTest.ClearingTheBakedSideIsRepaired;
begin
  { Clear is public on TCustomImageList, and a kept slot it has emptied cannot be appended to. }
  FList.Names.Text := 'red' + LineEnding + 'green';
  FList.Clear;
  FList.Names.Add('blue');
  AssertEquals('every name has its slot back', 3, FList.Count);
  AssertEquals('slot 0', $FFFF0000, SlotArgb(16, 0));
  AssertEquals('slot 2', $FF0000FF, SlotArgb(16, 2));
end;

procedure TVirtualImageListBakedTest.ResizingTheBakedSideIsRepaired;
begin
  { Width and Height are public and writing either empties the list. On an empty list the slot
    count cannot show it, so the size has to be checked on its own. }
  FList.Height := 32;
  FList.Names.Add('red');
  AssertEquals('height is back', 16, FList.Height);
  FList.Names.Clear;
  FList.Width := 32;
  FList.Names.Add('red');
  AssertEquals('width is back', 16, FList.Width);
  AssertEquals('and the slot is the right size', $FFFF0000, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.ItStillRendersOnDemandAtAnySize;
var
  bmp: TBGRABitmap;
begin
  { The half that must NOT have been lost. Descending from TCustomImageList adds a baked
    identity; it does not take away the ability to rasterise at the exact size a paint asked
    for, which is the reason this library's own controls look right at any DPI and row height. }
  FList.Names.Text := 'red';
  bmp := FList.RenderIndex(0, 37);
  try
    AssertEquals('rendered at exactly the size asked for, not a registered one', 37, bmp.Width);
    AssertEquals(37, bmp.Height);
  finally
    bmp.Free;
  end;
end;

procedure TVirtualImageListBakedTest.NoPixelBlobReachesTheLfm;
var
  ms, asText: TMemoryStream;
  txt: TStringList;
  s: string;
begin
  { TCustomImageList.DefineProperties writes binary Bitmap/BitmapAdv whenever Count > 0. Left
    in place it would put a stale raster dump -- baked on whatever machine last saved the form,
    at that machine's DPI -- into every .lfm holding one of these. Emptying it via WriteData is
    NOT enough either: that still leaves `Bitmap = { }` behind and rewrites every existing
    form the first time the IDE saves it. }
  FList.Name := 'Icons';
  FList.Names.Text := 'red' + LineEnding + 'green';
  AssertTrue('there is something baked to write', FList.Count > 0);
  { Binary out, then ObjectBinaryToText -- the same route test.imagecollection.streaming
    uses, and it avoids the reader's class-name lookup entirely. }
  { Binary out, then ObjectBinaryToText -- the same route test.imagecollection.streaming
    uses, and it avoids the reader's class-name lookup entirely. }
  ms := TMemoryStream.Create;
  asText := TMemoryStream.Create;
  txt := TStringList.Create;
  try
    ms.WriteComponent(FList);
    ms.Position := 0;
    ObjectBinaryToText(ms, asText);
    asText.Position := 0;
    txt.LoadFromStream(asText);
    s := txt.Text;
    AssertTrue('no pixel blob: ' + s, Pos('Bitmap', s) = 0);
    AssertTrue('and none of the multi-resolution one either: ' + s, Pos('BitmapAdv', s) = 0);
  finally
    txt.Free;
    asText.Free;
    ms.Free;
  end;
end;

procedure TVirtualImageListBakedTest.TheDesignerPositionSurvivesStreaming;
var
  ms: TMemoryStream;
  back: TTyVirtualImageList;
  di: LongInt;
begin
  { The cost of suppressing the blob through DefineProperties is that TComponent's Left/Top --
    where the designer keeps a non-visual component's icon position -- go with it unless they
    are re-registered by hand. Without this the icon snaps back to 0,0 on every reopen. }
  FList.Name := 'Icons';
  di := 0;
  LongRec(di).Lo := 123;
  LongRec(di).Hi := 45;
  FList.DesignInfo := di;
  ms := TMemoryStream.Create;
  back := TTyVirtualImageList.Create(nil);
  try
    ms.WriteComponent(FList);
    ms.Position := 0;
    ms.ReadComponent(back);     { into an EXISTING instance -- no class lookup }
    AssertEquals('designer Left survived', 123, LongRec(back.DesignInfo).Lo);
    AssertEquals('designer Top survived', 45, LongRec(back.DesignInfo).Hi);
  finally
    back.Free;
    ms.Free;
  end;
end;

procedure TVirtualImageListBakedTest.ItReportsTheLibraryVersion;
begin
  { TCustomImageList publishes nothing at all, so this property had to be re-declared when the
    ancestry changed -- and its design-time editor separately re-registered. }
  AssertEquals(TyVersion, FList.Version);
end;

{ ---- #309: the list follows its collection ---------------------------------------------- }

procedure TVirtualImageListBakedTest.AnEditedCollectionTellsTheConsumersOnce;
var link: TChangeLink;
begin
  { What a control showing the list sees. Before #309 the slot stayed red until something
    happened to the LIST, and nothing told the control; at design time that was "until the form
    is reopened". Once: AddBitmap is a remove, an add, a rename and new pixels, and a consumer
    told four times repaints four times. }
  FList.Names.Text := 'red' + LineEnding + 'green';
  link := TChangeLink.Create;
  try
    link.OnChange := @LinkFired;
    FList.RegisterChanges(link);
    AddImage('red', BGRA(128, 0, 128, 255));
    FList.UnRegisterChanges(link);
  finally
    link.Free;
  end;
  AssertEquals('the consumer was told once', 1, FLinkFired);
  AssertEquals('with the new picture already in the slot', 2, FCountWhenLinkFired);
  AssertEquals('the slot', $FF800080, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.AnImageUnderAnotherNameCostsNothing;
var
  link: TChangeLink;
  before: Integer;
begin
  { The natural loop of filling a collection must not rebuild a list per image it does not even
    show. }
  FList.Names.Text := 'red';
  before := FList.FillCount;
  link := TChangeLink.Create;
  try
    link.OnChange := @LinkFired;
    FList.RegisterChanges(link);
    AddImage('other', BGRA(1, 2, 3, 255));
    FList.UnRegisterChanges(link);
  finally
    link.Free;
  end;
  AssertEquals('no rebuild', before, FList.FillCount);
  AssertEquals('nobody told', 0, FLinkFired);
end;

procedure TVirtualImageListBakedTest.ACollectionBatchIsHeardOnce;
begin
  FColl.AddHandlerOnChange(@ListAnnounced);
  FColl.BeginUpdate;
  try
    AddImage('one', BGRA(1, 0, 0, 255));
    AddImage('two', BGRA(2, 0, 0, 255));
    FColl.Images[0].ImageName := 'renamed';
    AssertEquals('nothing heard inside the bracket', 0, FAnnounced);
  finally
    FColl.EndUpdate;
  end;
  AssertEquals('one announcement for the batch', 1, FAnnounced);
  FColl.RemoveHandlerOnChange(@ListAnnounced);
end;

procedure TVirtualImageListBakedTest.ALoadedCollectionIsHeardOnce;
var
  back: TTyImageCollection;
begin
  { Every item the reader delivers is a change; a list told per item while a form loads would
    rebuild per item. }
  back := TTyImageCollection.Create(nil);
  try
    back.AddHandlerOnChange(@CollectionAnnounced);
    StreamInto(FColl, back);
    AssertEquals('the images came through', 3, back.Count);
    AssertEquals('heard once', 1, FAnnounced);
    { After the load, from Loaded: an observer told mid-read would see a collection whose other
      properties (and a descendant's) may not have arrived yet. }
    AssertFalse('and not while the reader was still at it', FAnnouncedWhileLoading);
  finally
    back.Free;
  end;
end;

procedure TVirtualImageListBakedTest.AFreedListLeavesTheCollection;
var
  other: TTyVirtualImageList;
begin
  { A list freed before its collection (a form closed, a list deleted in the designer) must not
    stay on the collection's change list: the next edit would call into freed memory. }
  other := TTyVirtualImageList.Create(nil);
  other.Collection := FColl;
  other.Names.Text := 'red';
  other.Free;
  FList.Names.Text := 'red';
  AddImage('red', BGRA(128, 0, 128, 255));
  AssertEquals('the edit still reaches the list that lives', $FF800080, SlotArgb(16, 0));
end;

{ ---- #309: AutoFill ------------------------------------------------------------------- }

procedure TVirtualImageListBakedTest.AutoFillShowsTheWholeCollectionInOrder;
begin
  FList.AutoFill := True;
  AssertEquals('every image', 'red' + LineEnding + 'green' + LineEnding + 'blue' + LineEnding,
    FList.Names.Text);
  AssertEquals('baked', 3, FList.Count);
  AssertEquals('slot 0', $FFFF0000, SlotArgb(16, 0));
  AssertEquals('slot 2', $FF0000FF, SlotArgb(16, 2));
end;

procedure TVirtualImageListBakedTest.AutoFillFollowsAnAddedImageWithoutARebuild;
var before: Integer;
begin
  FList.AutoFill := True;
  before := FList.FillCount;
  AddImage('purple', BGRA(128, 0, 128, 255));
  AssertEquals('the new image is the last name', 'purple', FList.NameOf(3));
  AssertEquals('and has its slot', $FF800080, SlotArgb(16, 3));
  AssertEquals('appended, not rebuilt', before, FList.FillCount);
end;

procedure TVirtualImageListBakedTest.AutoFillFollowsARenameAndADelete;
begin
  FList.AutoFill := True;
  FColl.Images[0].ImageName := 'crimson';
  AssertEquals('renamed in place', 'crimson', FList.NameOf(0));
  AssertEquals('the slot still shows it', $FFFF0000, SlotArgb(16, 0));
  FColl.Images.Delete(1);
  AssertEquals('two left', 2, FList.Names.Count);
  AssertEquals('the rest moved up', 'blue', FList.NameOf(1));
  AssertEquals('and so did its slot', $FF0000FF, SlotArgb(16, 1));
end;

procedure TVirtualImageListBakedTest.AutoFillPutsBackAWriteToNames;
var
  other: TStringList;
begin
  { Names belongs to the collection while AutoFill is on; a write in code is not an error, it
    just does not stick. }
  FList.AutoFill := True;
  FList.Names.Add('stray');
  AssertEquals('the add did not stick', 3, FList.Names.Count);
  AssertEquals('no stray name', -1, FList.IndexOf('stray'));
  other := TStringList.Create;
  try
    other.Text := 'x';
    FList.Names := other;
  finally
    other.Free;
  end;
  AssertEquals('an assignment in code is ignored', 'red', FList.NameOf(0));
  AssertEquals('and the slots are the collection''s', 3, FList.Count);
end;

procedure TVirtualImageListBakedTest.AutoFillRefusesNamesInTheDesigner;
var
  dl: TDesignedList;
  other: TStringList;
  raised: Boolean;
begin
  dl := TDesignedList.Create(nil);
  other := TStringList.Create;
  try
    dl.EnterDesigner;
    dl.Collection := FColl;
    dl.AutoFill := True;
    other.Text := 'x';
    raised := False;
    try
      dl.Names := other;   // what the Object Inspector's Names editor does
    except
      on E: EInvalidOperation do
      begin
        raised := True;
        AssertTrue('the message says what to do: ' + E.Message, Pos('AutoFill', E.Message) > 0);
      end;
    end;
    AssertTrue('refused out loud in the designer', raised);
    AssertEquals('and the names stayed', 'red', dl.NameOf(0));
  finally
    other.Free;
    dl.Free;
  end;
end;

procedure TVirtualImageListBakedTest.TurningAutoFillOffKeepsTheNames;
begin
  FList.AutoFill := True;
  FList.AutoFill := False;
  AssertEquals('the filled names stay', 3, FList.Names.Count);
  AddImage('later', BGRA(1, 2, 3, 255));
  AssertEquals('and no longer follow', 3, FList.Names.Count);
  FList.Name := 'Icons';
  AssertTrue('they are the list''s own now, so they are written',
    Pos('Names.Strings', StreamText(FList)) > 0);
end;

procedure TVirtualImageListBakedTest.AutoFillFollowsANewCollection;
var
  coll2: TTyImageCollection;
  bmp: TBGRABitmap;
begin
  FList.AutoFill := True;
  coll2 := TTyImageCollection.Create(nil);
  try
    bmp := TBGRABitmap.Create(32, 32, BGRA(10, 20, 30, 255));
    try
      coll2.AddBitmap('only', bmp);
    finally
      bmp.Free;
    end;
    FList.Collection := coll2;
    AssertEquals('the new collection''s names', 'only' + LineEnding, FList.Names.Text);
    AssertEquals('baked', $FF0A141E, SlotArgb(16, 0));
    FList.Collection := nil;
    AssertEquals('no collection, no names', 0, FList.Names.Count);
  finally
    coll2.Free;
  end;
end;

procedure TVirtualImageListBakedTest.AFreshListStreamsNeitherNewProperty;
var
  fresh: TTyVirtualImageList;
  s: string;
begin
  fresh := TTyVirtualImageList.Create(nil);
  try
    fresh.Name := 'Icons';
    s := StreamText(fresh);
    AssertTrue('no AutoFill line: ' + s, Pos('AutoFill', s) = 0);
    AssertTrue('no TintImages line: ' + s, Pos('TintImages', s) = 0);
  finally
    fresh.Free;
  end;
end;

procedure TVirtualImageListBakedTest.AutoFillStreamsInsteadOfTheNames;
var
  src, back: TTyVirtualImageList;
  s: string;
begin
  FList.Name := 'Icons';
  FList.AutoFill := True;
  s := StreamText(FList);
  AssertTrue('AutoFill is written: ' + s, Pos('AutoFill = True', s) > 0);
  AssertTrue('the names are not -- the collection is their record: ' + s, Pos('Names', s) = 0);

  { Read back over a list that already knows the collection: the reference fix-up of a real form
    is not what is under test. }
  src := TTyVirtualImageList.Create(nil);
  back := TTyVirtualImageList.Create(nil);
  try
    src.Name := 'Icons';
    src.AutoFill := True;
    back.Collection := FColl;
    StreamInto(src, back);
    AssertTrue('AutoFill came back', back.AutoFill);
    AssertEquals('and filled the names at Loaded', 3, back.Names.Count);
    AssertEquals('once', 1, back.FillCount);
  finally
    back.Free;
    src.Free;
  end;
end;

{ ---- #309: TintImages ------------------------------------------------------------------ }

procedure TVirtualImageListBakedTest.TintImagesRoundTrips;
var
  back: TTyVirtualImageList;
begin
  FList.Name := 'Icons';
  FList.TintImages := True;
  AssertTrue('written', Pos('TintImages = True', StreamText(FList)) > 0);
  back := TTyVirtualImageList.Create(nil);
  try
    StreamInto(FList, back);
    AssertTrue('read back', back.TintImages);
  finally
    back.Free;
  end;
end;

procedure TVirtualImageListBakedTest.WithoutTintImagesAnImageKeepsItsColours;
begin
  FList.Names.Text := 'red';
  AssertEquals('its own colour, whatever the host''s ink', $FFFF0000,
    CentreArgb(FList.CachedIndex(0, 16, TTyColor($FF00FF00))));
  AssertFalse('so it does not take the ink', FList.TakesHostInk(0));
end;

procedure TVirtualImageListBakedTest.TintImagesDrawsAnImageInTheHostInk;
var
  bmp: TBGRABitmap;
begin
  FList.Names.Text := 'red';
  FList.TintImages := True;
  AssertEquals('drawn in the ink', $FF00FF00,
    CentreArgb(FList.CachedIndex(0, 16, TTyColor($FF00FF00))));
  AssertEquals('a second ink, a second picture', $FF0000FF,
    CentreArgb(FList.CachedIndex(0, 16, TTyColor($FF0000FF))));
  bmp := FList.RenderIndex(0, 24, TTyColor($FF102030));
  try
    AssertEquals('RenderIndex too', $FF102030, CentreArgb(bmp));
  finally
    bmp.Free;
  end;
  AssertEquals('the collection''s own render is untouched', $FFFF0000,
    CentreArgb(FColl.GetCachedBitmap('red', 16)));
end;

procedure TVirtualImageListBakedTest.TintImagesKeepsTheMaskAndATranslucentInkFadesIt;
begin
  AddImage('half', BGRA(255, 0, 0, 128));
  FList.Names.Text := 'half';
  FList.TintImages := True;
  AssertEquals('the mask''s alpha, the ink''s colour', $8000FF00,
    CentreArgb(FList.CachedIndex(0, 16, TTyColor($FF00FF00))));
  { A ghosted row passes its ink at reduced alpha (TyGhostInk); the mask fades with it, as a
    font glyph drawn in that ink does. 128 * 96 / 255 = 48. }
  AssertEquals('a translucent ink fades it', $3000FF00,
    CentreArgb(FList.CachedIndex(0, 16, TTyColor($6000FF00))));
end;

procedure TVirtualImageListBakedTest.TintImagesAnswersTakesHostInk;
begin
  FList.Names.Text := 'red' + LineEnding + 'nope';
  FList.TintImages := True;
  AssertTrue('a collection image takes the ink', FList.TakesHostInk(0));
  AssertFalse('a name that draws nothing does not', FList.TakesHostInk(1));
  FList.GlyphColor := TTyColor($FF123456);
  AssertFalse('a named GlyphColor wins over the host', FList.TakesHostInk(0));
  AssertEquals('and is what it is drawn in', $FF123456,
    CentreArgb(FList.CachedIndex(0, 16, TTyColor($FF00FF00))));
end;

procedure TVirtualImageListBakedTest.TintImagesBakesInTheGlyphColorRule;
begin
  FList.Names.Text := 'red';
  FList.TintImages := True;
  AssertEquals('no host on the baked side: opaque black, never invisible', $FF000000,
    SlotArgb(16, 0));
  FList.GlyphColor := TTyColor($FF0000FF);
  AssertEquals('a GlyphColor is baked in', $FF0000FF, SlotArgb(16, 0));
  FList.TintImages := False;
  AssertEquals('off again: its own colours', $FFFF0000, SlotArgb(16, 0));
end;

procedure TVirtualImageListBakedTest.ATintedImageFollowsTheCollection;
begin
  { The tinted copy is this list's cache, not the collection's: it has to notice the collection
    moving under it. Only the alpha of a mask survives the tint, so that is what changes here. }
  FList.Names.Text := 'red';
  FList.TintImages := True;
  AssertEquals('opaque', $FF00FF00, CentreArgb(FList.CachedIndex(0, 16, TTyColor($FF00FF00))));
  AddImage('red', BGRA(255, 0, 0, 64));
  AssertEquals('the new mask', $4000FF00,
    CentreArgb(FList.CachedIndex(0, 16, TTyColor($FF00FF00))));
end;

{ ---- the review round of #309 ------------------------------------------------------------ }

{ A replaced image keeps its place in the collection's order: an AutoFill list's indices do not
  move, so a control that keeps only an index keeps its picture. (It used to go to the end.) }
procedure TVirtualImageListBakedTest.ReplacingAnImageKeepsItsPlace;
begin
  FList.AutoFill := True;
  AddImage('red', BGRA(128, 0, 128, 255));             // AddBitmap over an existing name
  AssertEquals('AddBitmap: the order stands', 'red' + LineEnding + 'green' + LineEnding +
    'blue' + LineEnding, FList.Names.Text);
  AssertEquals('index 0 is the new picture', $FF800080, SlotArgb(16, 0));
  AssertEquals('index 1 is still green', $FF00FF00, SlotArgb(16, 1));
  AddMaster('green', 32, BGRA(0, 128, 128, 255));      // its only master, same size: replaced
  AssertEquals('AddMasterBitmap: the order stands', 'red' + LineEnding + 'green' + LineEnding +
    'blue' + LineEnding, FList.Names.Text);
  AssertEquals('index 1 is the new picture', $FF008080, SlotArgb(16, 1));
  AddImage('yellow', BGRA(255, 255, 0, 255));
  AssertEquals('a new name still goes at the end', 'yellow', FList.NameOf(3));
end;

{ RemoveComponent tells the owner's components the collection is gone while it lives on. The list
  must leave its change list then, not only drop the field: left on it, the list hears a
  collection it no longer shows. }
procedure TVirtualImageListBakedTest.AListTakenOffItsOwnerLeavesTheCollection;
var
  f: TForm;
  coll: TTyImageCollection;
  lst: TTyVirtualImageList;
  bmp: TBGRABitmap;
  fills: Integer;
begin
  f := TForm.CreateNew(nil);
  coll := nil;
  bmp := TBGRABitmap.Create(32, 32, BGRA(255, 0, 0, 255));
  try
    coll := TTyImageCollection.Create(f);
    coll.AddBitmap('red', bmp);
    lst := TTyVirtualImageList.Create(f);
    lst.Collection := coll;
    lst.Names.Text := 'red';
    f.RemoveComponent(coll);
    AssertTrue('the list let go of the collection', lst.Collection = nil);
    fills := lst.FillCount;
    coll.AddBitmap('red', bmp);
    AssertEquals('and no longer hears it', fills, lst.FillCount);
    { Freed, it is not called into either (poisoned: a call would fault, not find the old block). }
    BeginPoison;
    try
      lst.Free;
      coll.AddBitmap('red', bmp);
    finally
      EndPoison;
    end;
  finally
    bmp.Free;
    coll.Free;
    f.Free;
  end;
end;

procedure TVirtualImageListBakedTest.AListTakenOffItsOwnerLeavesTheIconFont;
var
  f: TForm;
  font: TTyIconFont;
  lst: TTyVirtualImageList;
  fills: Integer;
begin
  f := TForm.CreateNew(nil);
  font := nil;
  try
    font := TTyIconFont.Create(f);
    font.FontFamily := 'Arial';
    font.MapGlyph('w', Ord('W'));
    lst := TTyVirtualImageList.Create(f);
    lst.IconFont := font;
    lst.Names.Text := 'w';
    f.RemoveComponent(font);
    AssertTrue('the list let go of the font', lst.IconFont = nil);
    fills := lst.FillCount;
    font.MapGlyph('w', Ord('M'));
    AssertEquals('and no longer hears it', fills, lst.FillCount);
  finally
    font.Free;
    f.Free;
  end;
end;

{ The collection of an AutoFill list freed while the list lives: no names AND no slots, so Count
  and Names.Count agree, and the consumers are told once. }
procedure TVirtualImageListBakedTest.AFreedCollectionEmptiesAnAutoFillList;
var
  link: TChangeLink;
begin
  FList.AutoFill := True;
  AssertEquals('three slots to start with', 3, FList.Count);
  link := TChangeLink.Create;
  try
    link.OnChange := @LinkFired;
    FList.RegisterChanges(link);
    FreeAndNil(FColl);
    AssertEquals('no names', 0, FList.Names.Count);
    AssertEquals('and no slots: Count agrees with Names', FList.Names.Count, FList.Count);
    AssertEquals('the consumers were told once', 1, FLinkFired);
    FList.UnRegisterChanges(link);
  finally
    link.Free;
  end;
end;

{ ...but not while the form that owns both is taken apart: nothing is rebuilt for nobody. }
procedure TVirtualImageListBakedTest.AFormTakenApartRebuildsNothing;
var
  f: TForm;
  coll: TTyImageCollection;
  lst: TTyVirtualImageList;
  link: TChangeLink;
  bmp: TBGRABitmap;
begin
  f := TForm.CreateNew(nil);
  link := TChangeLink.Create;
  bmp := TBGRABitmap.Create(32, 32, BGRA(255, 0, 0, 255));
  try
    link.OnChange := @LinkFired;
    { The list first, so the form frees the collection first (it frees its last component
      first) and the list is still there to hear of it. }
    lst := TTyVirtualImageList.Create(f);
    coll := TTyImageCollection.Create(f);
    coll.AddBitmap('red', bmp);
    lst.Collection := coll;
    lst.AutoFill := True;
    AssertEquals('filled', 1, lst.Count);
    lst.RegisterChanges(link);
    FLinkFired := 0;
    FreeAndNil(f);
    AssertEquals('nobody was told', 0, FLinkFired);
  finally
    bmp.Free;
    f.Free;
    link.Free;
  end;
end;

{ A consumer that refills the list from its change handler: the handler runs from the fill's own
  EndUpdate, and a refill from there used to end in another EndUpdate, the same handler, and so
  on without end. }
procedure TVirtualImageListBakedTest.AHandlerThatRefillsDoesNotRecurse;
var
  link: TChangeLink;
begin
  FList.Names.Text := 'red' + LineEnding + 'green';
  link := TChangeLink.Create;
  try
    link.OnChange := @LinkRefills;
    FList.RegisterChanges(link);
    FLinkFired := 0;
    FList.Refill;
    AssertEquals('the handler ran once', 1, FLinkFired);
    AssertEquals('and the slots stand', 2, FList.Count);
    FList.UnRegisterChanges(link);
  finally
    link.Free;
  end;
end;

{ OK in the Object Inspector's Names editor with nothing edited writes the same names back: that
  is no attempt to change them, and must not raise. }
procedure TVirtualImageListBakedTest.AutoFillTakesAnUnchangedNamesWriteInTheDesigner;
var
  dl: TDesignedList;
  same: TStringList;
begin
  dl := TDesignedList.Create(nil);
  same := TStringList.Create;
  try
    dl.EnterDesigner;
    dl.Collection := FColl;
    dl.AutoFill := True;
    same.Assign(dl.Names);
    dl.Names := same;   // raised before
    AssertEquals('the names are as they were', 'red', dl.NameOf(0));
    AssertEquals('all of them', 3, dl.Names.Count);
  finally
    same.Free;
    dl.Free;
  end;
end;

initialization
  RegisterTest(TVirtualImageListBakedTest);

end.
