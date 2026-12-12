unit test.treeview.vcl;
{ TTyTreeView in the VCL-replacement batch (#415, #416): what a VCL application's tree does
  that this one did not.

    TTreeStateImageTest        #415  StateImages + StateIndex, the slot, the click
    (more suites below, one per #416 item)

  Most trees here are item-mode trees on an inline theme (white ground, black text, a blue
  selection), 20 px rows at 96 PPI, no root lines, so that where something is drawn can be
  read off pixels and the hit test. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Math, Graphics, Controls, Forms, LCLType, LMessages, ImgList, ComCtrls,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Columns, tyControls.TreeView,
  tyControls.ImageCollection, tyControls.IconFont,
  test.designregistry;   { the design source's property-editor registrations }

type
  { Opens what the tests drive: the mouse, the keys and the paint. }
  TTvVclAccess = class(TTyTreeView)
  public
    procedure XMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure XMouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure XDblClick;
    procedure XKeyDown(AKey: Word; Shift: TShiftState);
    function  XRender: TBGRABitmap;
  end;

  { The tree, its theme and the pixel / hit-test readers every suite here uses. }
  TTreeVclTestBase = class(TTestCase)
  protected
    FCtl: TTyStyleController;
    FTree: TTvVclAccess;
    FRed, FStates: TImageList;   { Images: red at 0; StateImages: blue at 0, green at 1 }
    procedure SetUp; override;
    procedure TearDown; override;
    function  MakeList(const AColours: array of TColor): TImageList;
    { the y through the middle of Node's row }
    function  MidY(ANode: PTyTreeNode): Integer;
    { the first / last x on Node's row the hit test calls APart; -1 when none does }
    function  FirstX(APart: TTyTreeHitPart; ANode: PTyTreeNode): Integer;
    function  LastX(APart: TTyTreeHitPart; ANode: PTyTreeNode): Integer;
    { how many pixels of AR are within 40 of the colour }
    function  CountColour(ABmp: TBGRABitmap; const AR: TRect; R, G, B: Byte): Integer;
    { the node of item I }
    function  N(I: Integer): PTyTreeNode;
    { the node of the item captioned AText }
    function  ItemNode(const AText: string): PTyTreeNode;
  end;

  TTreeStateImageTest = class(TTreeVclTestBase)
  private
    FClicked: PTyTreeNode;
    FClicks: Integer;
    FAskState: Integer;
    procedure StateClicked(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure StateFromEvent(Sender: TTyCustomTreeView; Node: PTyTreeNode;
      Kind: TTyVTImageKind; Column: Integer; var Ghosted: Boolean; var ImageIndex: Integer);
    procedure VirtualText(Sender: TTyCustomTreeView; Node: PTyTreeNode; var Text: string);
  published
    procedure TestTheWalkPutsItBetweenTheCheckBoxAndTheImage;
    procedure TestMirroredTheWalkReflectsIt;
    procedure TestANodeWithoutOneHasNoSlot;
    procedure TestItIsDrawnInItsSlotLeftOfTheImage;
    procedure TestTheHitTestFindsItWhereItIsDrawn;
    procedure TestAClickFiresOnStateIconClickAndKeepsTheSelection;
    procedure TestUnhandledAClickSelectsTheNode;
    procedure TestADoubleClickThereDoesNotExpand;
    procedure TestTheVirtualModeKeepsItOnTheNodeAndTheEventDecides;
    procedure TestTheItemKeepsItByName;
    procedure TestAGlyphTakesTheRowsInk;
    procedure TestTheScrollWidthCountsIt;
    procedure TestAnItemKnowsItsTree;
    procedure TestStateIndexAndStateNameHavePicturePickers;
  end;

  TTreeBeforeCellPaintTest = class(TTreeVclTestBase)
  private
    FCalls: Integer;
    FProbeCol: Integer;          { the column the handlers act on; -2 = every one }
    FKeepCol: Integer;           { the column whose handler sets DefaultDraw := False }
    FSeenRect: TRect;
    FSeenNode: PTyTreeNode;
    FSeenState: array of TOwnerDrawState;
    procedure Backdrop(Sender: TTyCustomTreeView; ACanvas: TCanvas; Node: PTyTreeNode;
      Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
    procedure Nothing(Sender: TTyCustomTreeView; ACanvas: TCanvas; Node: PTyTreeNode;
      Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
    procedure Square(Sender: TTyCustomTreeView; ACanvas: TCanvas; Node: PTyTreeNode;
      Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
    procedure DefaultThenDot(Sender: TTyCustomTreeView; ACanvas: TCanvas; Node: PTyTreeNode;
      Column: Integer; const ACellRect: TRect);
    procedure BlackFill(Sender: TTyCustomTreeView; ACanvas: TCanvas; Node: PTyTreeNode;
      Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
    procedure DefaultInside(Sender: TTyCustomTreeView; ACanvas: TCanvas; Node: PTyTreeNode;
      Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
    procedure SmallMark(Sender: TTyCustomTreeView; ACanvas: TCanvas; Node: PTyTreeNode;
      Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
    procedure ColumnText(Sender: TTyCustomTreeView; Node: PTyTreeNode; Column: Integer;
      TextType: TTyVSTTextType; var CellText: string);
    procedure MakeColumns;
  published
    procedure TestTheBackdropIsUnderTheText;
    procedure TestAFullRowSelectionIsOverTheBackdrop;
    procedure TestTheCaptionHighlightIsOverTheBackdrop;
    procedure TestDefaultDrawFalseLeavesTheCellToTheHandler;
    procedure TestTheCanvasIsAddressedByTheCellRect;
    procedure TestAStateSaysHowTheRowIsDrawn;
    procedure TestAHandlerThatPaintsNothingChangesNothing;
    procedure TestDefaultDrawCellPaintsTheCaptionForAnOwnerDrawHandler;
    procedure TestABlackBackdropReachesTheScreen;
    procedure TestBlackTextDrawnInTheHandlerKeepsItsCore;
    procedure TestATranslucentGroundStaysTranslucentAroundAMark;
  end;

  TTreeNodeHintTest = class(TTreeVclTestBase)
  private
    FAsked: Integer;
    FSeed: string;
    procedure HintPerCell(Sender: TTyCustomTreeView; Node: PTyTreeNode; Column: Integer;
      var HintText: string);
    procedure ColumnText(Sender: TTyCustomTreeView; Node: PTyTreeNode; Column: Integer;
      TextType: TTyVSTTextType; var CellText: string);
    procedure AskHint(X, Y: Integer; out AText: string; out ARect: TRect);
  published
    procedure TestAnItemsHintIsItsNodesHint;
    procedure TestOnGetHintAnswersPerNodeAndColumn;
    procedure TestTheEventIsSeededWithTheItemsHint;
    procedure TestWithoutNodeHintsTheHintIsAsBefore;
    procedure TestOffTheNodesTheTreesOwnHint;
    procedure TestTheItemsHintIsCopiedWithIt;
    procedure TestRowsWithoutAHintShareOneRect;
    procedure TestTheHeaderBandIsOneRect;
  end;

  TTreeSaveLoadTest = class(TTreeVclTestBase)
  private
    FVirtualKids: Boolean;
    procedure VirtualText(Sender: TTyCustomTreeView; Node: PTyTreeNode; var Text: string);
    procedure VirtualInit(Sender: TTyCustomTreeView; ParentNode, Node: PTyTreeNode;
      var InitStates: TTyNodeInitStates);
    procedure VirtualKids(Sender: TTyCustomTreeView; Node: PTyTreeNode; var ChildCount: Cardinal);
    function  Saved: RawByteString;
    procedure Load(const ABytes: RawByteString);
    procedure CheckRoundTrip(const AName: string; const ABytes: RawByteString);
  published
    procedure TestSaveWritesOneTabPerLevel;
    procedure TestLoadBuildsTheTree;
    procedure TestLoadThenSaveIsTheSameFile;
    procedure TestUTF16IsReadAsTextAndWrittenBack;
    procedure TestLeadingSpacesAreCaption;
    procedure TestABadIndentRaisesAndLeavesTheTree;
    procedure TestAnEmptyFileEmptiesTheTree;
    procedure TestTheVirtualModeSavesItsNodes;
    procedure TestATreeWithTextEventsDoesNotLoad;
    procedure TestTheFileVersionsAgree;
  end;

  TTreeSortTypeTest = class(TTreeVclTestBase)
  private
    FCompares: Integer;
    procedure DataText(Sender: TTyCustomTreeView; Node: PTyTreeNode; var Text: string);
    procedure FreeData(Sender: TTyCustomTreeView; Node: PTyTreeNode);
    procedure ByData(Sender: TTyCustomTreeView; Node1, Node2: PTyTreeNode; Column: Integer;
      var CompareResult: Integer);
    procedure CountingByText(Sender: TTyCustomTreeView; Node1, Node2: PTyTreeNode;
      Column: Integer; var CompareResult: Integer);
    procedure ByLengthInColumn1(Sender: TTyCustomTreeView; Node1, Node2: PTyTreeNode;
      Column: Integer; var CompareResult: Integer);
    { the captions of AParent's children (nil: the top level), in order, comma-joined }
    function  Order(AParent: PTyTreeNode): string;
    function  ItemOrder: string;
    function  AddVirtual(AParent: PTyTreeNode; const AText: string): PTyTreeNode;
    procedure MakeItems;
  published
    procedure TestSettingItSortsEveryLevel;
    procedure TestAnItemAddedLaterTakesItsPlace;
    procedure TestARenamedItemMoves;
    procedure TestStNoneKeepsTheOrderGiven;
    procedure TestStDataSortsByTheHandlerAndOnData;
    procedure TestTheVirtualModeSortsBeforeItIsLookedAt;
    procedure TestTheHeadersOrderStands;
    procedure TestADroppedNodeGoesToItsPlace;
    procedure TestOnlyAChangedSortKeySortsAgain;
  end;

  TTreeMultiSelectStyleTest = class(TTreeVclTestBase)
  private
    FChanges: Integer;
    procedure SelChanged(Sender: TObject);
    procedure MakeTree(AExpand: Boolean);
    function  Item(const AText: string): PTyTreeNode;
    procedure Click(const AText: string; AShift: TShiftState);
    function  Selection: string;
  published
    procedure TestTheDefaultIsCtrlShiftAndOnScreen;
    procedure TestWithoutControlSelectCtrlIsAPlainClick;
    procedure TestWithoutShiftSelectShiftIsAPlainClick;
    procedure TestVisibleOnlyDecidesWhetherARangeGoesIntoBranches;
    procedure TestSiblingOnlyKeepsARangeToTheTargetsSiblings;
    procedure TestSiblingOnlyCtrlClickLetsTheOthersGo;
    procedure TestTurningSiblingOnlyOnTrimsTheSelection;
    procedure TestARangeIntoBranchesLeavesHiddenNodesOut;
  end;

implementation

const
  THEME_CSS =
    'TyTreeView { background: #FFFFFF; border-width: 0px; padding: 0px; } ' +
    'TyTreeNode { background: none; color: #000000; } ' +
    'TyTreeNode:selected { background: #3B82F6; color: #FFFFFF; }';
  ICON = 16;

{ ── access ────────────────────────────────────────────────────────────────── }

procedure TTvVclAccess.XMouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  MouseDown(Button, Shift, X, Y);
end;

procedure TTvVclAccess.XMouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  MouseUp(Button, Shift, X, Y);
end;

procedure TTvVclAccess.XDblClick;
begin
  DblClick;
end;

procedure TTvVclAccess.XKeyDown(AKey: Word; Shift: TShiftState);
begin
  KeyDown(AKey, Shift);
end;

function TTvVclAccess.XRender: TBGRABitmap;
var
  b: TBitmap;
begin
  b := TBitmap.Create;
  try
    b.PixelFormat := pf32bit;
    b.SetSize(Width, Height);
    b.Canvas.Brush.Color := clWhite;
    b.Canvas.FillRect(0, 0, Width, Height);
    RenderTo(b.Canvas, Rect(0, 0, Width, Height), 96);
    Result := TBGRABitmap.Create(Width, Height);
    Result.Assign(b);
  finally
    b.Free;
  end;
end;

{ ── base ──────────────────────────────────────────────────────────────────── }

function TTreeVclTestBase.MakeList(const AColours: array of TColor): TImageList;
var
  b: TBitmap;
  i: Integer;
begin
  Result := TImageList.Create(nil);
  Result.Width := ICON;
  Result.Height := ICON;
  for i := 0 to High(AColours) do
  begin
    b := TBitmap.Create;
    try
      b.PixelFormat := pf24bit;
      b.SetSize(ICON, ICON);
      b.Canvas.Brush.Color := AColours[i];
      b.Canvas.FillRect(0, 0, ICON, ICON);
      Result.Add(b, nil);
    finally
      b.Free;
    end;
  end;
end;

procedure TTreeVclTestBase.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(THEME_CSS);
  FRed := MakeList([RGBToColor(255, 0, 0)]);
  FStates := MakeList([RGBToColor(0, 0, 255), RGBToColor(0, 160, 0)]);
  FTree := TTvVclAccess.Create(nil);
  FTree.Controller := FCtl;
  FTree.Font.PixelsPerInch := 96;
  FTree.DefaultNodeHeight := 20;
  FTree.SetBounds(0, 0, 300, 200);
  FTree.ShowRoot := False;
  FTree.ShowTreeLines := False;
  FTree.StyleOverride := '--treeview-margin: 0px';
end;

procedure TTreeVclTestBase.TearDown;
begin
  FreeAndNil(FTree);
  FreeAndNil(FStates);
  FreeAndNil(FRed);
  FreeAndNil(FCtl);
end;

function TTreeVclTestBase.N(I: Integer): PTyTreeNode;
begin
  Result := FTree.Items[I].Node;
end;

function TTreeVclTestBase.ItemNode(const AText: string): PTyTreeNode;
var
  i: Integer;
begin
  for i := 0 to FTree.Items.Count - 1 do
    if FTree.Items[i].Text = AText then Exit(FTree.Items[i].Node);
  Result := nil;
end;

function TTreeVclTestBase.MidY(ANode: PTyTreeNode): Integer;
var
  r: TRect;
begin
  AssertTrue('precondition: the node is on screen', FTree.GetCellRect(ANode, -1, r));
  Result := (r.Top + r.Bottom) div 2;
end;

function TTreeVclTestBase.FirstX(APart: TTyTreeHitPart; ANode: PTyTreeNode): Integer;
var
  x, y: Integer;
  part: TTyTreeHitPart;
begin
  y := MidY(ANode);
  for x := 0 to FTree.Width - 1 do
    if (FTree.GetNodeAtPoint(x, y, part) = ANode) and (part = APart) then Exit(x);
  Result := -1;
end;

function TTreeVclTestBase.LastX(APart: TTyTreeHitPart; ANode: PTyTreeNode): Integer;
var
  x, y: Integer;
  part: TTyTreeHitPart;
begin
  y := MidY(ANode);
  for x := FTree.Width - 1 downto 0 do
    if (FTree.GetNodeAtPoint(x, y, part) = ANode) and (part = APart) then Exit(x);
  Result := -1;
end;

function TTreeVclTestBase.CountColour(ABmp: TBGRABitmap; const AR: TRect; R, G, B: Byte): Integer;
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  Result := 0;
  for y := Max(0, AR.Top) to Min(ABmp.Height, AR.Bottom) - 1 do
    for x := Max(0, AR.Left) to Min(ABmp.Width, AR.Right) - 1 do
    begin
      p := ABmp.GetPixel(x, y);
      if (Abs(p.red - R) < 40) and (Abs(p.green - G) < 40) and (Abs(p.blue - B) < 40) then
        Inc(Result);
    end;
end;

{ ── #415 state images ─────────────────────────────────────────────────────── }

procedure TTreeStateImageTest.StateClicked(Sender: TTyCustomTreeView; Node: PTyTreeNode);
begin
  Inc(FClicks);
  FClicked := Node;
end;

procedure TTreeStateImageTest.StateFromEvent(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Kind: TTyVTImageKind; Column: Integer; var Ghosted: Boolean; var ImageIndex: Integer);
begin
  if Kind <> ikState then Exit;
  Inc(FAskState);
  { node 1 answers from the event; the others keep what StateIndex[] seeded }
  if Node^.Index = 1 then ImageIndex := 1;
end;

procedure TTreeStateImageTest.VirtualText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  var Text: string);
begin
  Text := 'Node' + IntToStr(Node^.Index);
end;

{ Breaks when the state slot is not walked (the image and the caption stay where they were),
  when it is not between the check box and the image, or when the icon gap after it is lost
  -- the state icon would then touch the node's own. }
procedure TTreeStateImageTest.TestTheWalkPutsItBetweenTheCheckBoxAndTheImage;
var
  s: TTyTreeCaptionSlots;
begin
  s := TyTreeCaptionSlots(10, 210, 96, 16, 0, 0, 2, 16, False, True, True, True, False);
  AssertEquals('the check box first', 10, s.CheckX);
  AssertEquals('then the state image', 26, s.StateX);
  AssertEquals('its width and the gap to the image', 18, s.StateW);
  AssertEquals('then the image', 44, s.ImageX);
  AssertEquals('then the caption', 60, s.CaptionX);
  { with no image after it, the gap is the caption's }
  s := TyTreeCaptionSlots(10, 210, 96, 16, 0, 0, 6, 16, False, False, False, True, False);
  AssertEquals('alone: at the indent', 10, s.StateX);
  AssertEquals('its own width only', 16, s.StateW);
  AssertEquals('the caption after the caption gap', 10 + 16 + 4, s.CaptionX);
  { scaled }
  s := TyTreeCaptionSlots(0, 400, 192, 16, 0, 0, 2, 16, False, False, True, True, False);
  AssertEquals('at 192 PPI', 36, s.StateW);
  { none: as the overload without it }
  s := TyTreeCaptionSlots(10, 210, 96, 16, 0, 0, 2, 0, False, True, True, True, False);
  AssertEquals('no state image, no slot', 0, s.StateW);
  AssertEquals('the image right after the check box', 26, s.ImageX);
end;

{ Breaks when a mirrored walk leaves the state slot unreflected (it would sit on the caption
  side of the image). }
procedure TTreeStateImageTest.TestMirroredTheWalkReflectsIt;
var
  s: TTyTreeCaptionSlots;
begin
  s := TyTreeCaptionSlots(10, 210, 96, 16, 0, 0, 2, 16, False, True, True, True, True);
  AssertEquals('the check box against the right edge', 210 - 16, s.CheckX);
  AssertEquals('the state slot to its left', 210 - 16 - 18, s.StateX);
  AssertEquals('the image to the state slot''s left', 210 - 16 - 18 - 16, s.ImageX);
end;

{ Breaks when a node with no state index (or an index past the list) gets a slot -- its
  caption would move right of every other row's. }
procedure TTreeStateImageTest.TestANodeWithoutOneHasNoSlot;
var
  plain, withList: Integer;
begin
  FTree.Images := FRed;
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.Items.AddChild(nil, 'Beta').StateIndex := 7;   { past the list }
  plain := FirstX(hpLabel, N(0));
  FTree.StateImages := FStates;
  withList := FirstX(hpLabel, N(0));
  AssertEquals('no state index: the caption has not moved', plain, withList);
  AssertEquals('no state slot', -1, FirstX(hpStateIcon, N(0)));
  AssertEquals('an index the list has not: no slot either', -1, FirstX(hpStateIcon, N(1)));
  AssertEquals('and the caption where the first row''s is', withList, FirstX(hpLabel, N(1)));
end;

{ Breaks when the state image is not drawn, drawn from the wrong list, or not left of the
  node's own image. }
procedure TTreeStateImageTest.TestItIsDrawnInItsSlotLeftOfTheImage;
var
  bmp: TBGRABitmap;
  y, sx, ix: Integer;
begin
  FTree.Images := FRed;
  FTree.StateImages := FStates;
  FTree.Options := FTree.Options + [toCheckSupport];
  with FTree.Items.AddChild(nil, 'Alpha') do
  begin
    ImageIndex := 0;
    StateIndex := 1;    { green }
    CheckType := ctCheckBox;
  end;
  FTree.Items.AddChild(nil, 'Beta').StateIndex := 0;   { blue, no image index, no check box }
  sx := FirstX(hpStateIcon, N(0));
  ix := FirstX(hpImage, N(0));
  AssertTrue('precondition: both slots', (sx >= 0) and (ix > sx));
  AssertTrue('the check box left of the state image', FirstX(hpCheckBox, N(0)) < sx);
  y := MidY(N(0));
  bmp := FTree.XRender;
  try
    AssertTrue('the green state image in its slot',
      CountColour(bmp, Rect(sx, y - 6, sx + ICON, y + 6), 0, 160, 0) > 100);
    AssertEquals('none of it in the image slot', 0,
      CountColour(bmp, Rect(ix, y - 6, ix + ICON, y + 6), 0, 160, 0));
    AssertTrue('the red image in its own slot',
      CountColour(bmp, Rect(ix, y - 6, ix + ICON, y + 6), 255, 0, 0) > 100);
    sx := FirstX(hpStateIcon, N(1));
    y := MidY(N(1));
    AssertTrue('the second row: the blue one',
      CountColour(bmp, Rect(sx, y - 6, sx + ICON, y + 6), 0, 0, 255) > 100);
  finally
    bmp.Free;
  end;
end;

{ Breaks when the hit test does not answer hpStateIcon over the state image, or answers it
  wider than the image and its gap; and when GetHitTestInfoAt does not say htOnStateIcon. }
procedure TTreeStateImageTest.TestTheHitTestFindsItWhereItIsDrawn;
var
  sx, lx, y: Integer;
  ht: THitTests;
begin
  FTree.Images := FRed;
  FTree.StateImages := FStates;
  with FTree.Items.AddChild(nil, 'Alpha') do
  begin
    ImageIndex := 0;
    StateIndex := 0;
  end;
  sx := FirstX(hpStateIcon, N(0));
  lx := LastX(hpStateIcon, N(0));
  AssertEquals('from the indent', 0, sx);
  AssertEquals('the icon and the gap to the image', ICON + 2 - 1, lx);
  AssertEquals('the image right after it', lx + 1, FirstX(hpImage, N(0)));
  y := MidY(N(0));
  ht := FTree.GetHitTestInfoAt(sx + 4, y);
  AssertTrue('htOnStateIcon', htOnStateIcon in ht);
  AssertTrue('on the item', htOnItem in ht);
  AssertFalse('not on the icon', htOnIcon in ht);
end;

{ Breaks when a click on the state image does not reach OnStateIconClick, reaches it for
  another node, or moves the selection as a click on the caption does. }
procedure TTreeStateImageTest.TestAClickFiresOnStateIconClickAndKeepsTheSelection;
var
  sx: Integer;
begin
  FTree.StateImages := FStates;
  FTree.Items.AddChild(nil, 'Alpha').StateIndex := 0;
  FTree.Items.AddChild(nil, 'Beta').StateIndex := 0;
  FTree.OnStateIconClick := @StateClicked;
  FTree.FocusedNode := N(0);
  sx := FirstX(hpStateIcon, N(1));
  FTree.XMouseDown(mbLeft, [], sx + 2, MidY(N(1)));
  FTree.XMouseUp(mbLeft, [], sx + 2, MidY(N(1)));
  AssertEquals('one click', 1, FClicks);
  AssertTrue('for the node clicked', FClicked = N(1));
  AssertTrue('the selection stays', FTree.Selected = N(0));
  { the caption still selects }
  FTree.XMouseDown(mbLeft, [], FirstX(hpLabel, N(1)) + 4, MidY(N(1)));
  AssertTrue('a click on the caption selects', FTree.Selected = N(1));
  AssertEquals('and is not the state image''s', 1, FClicks);
end;

{ Breaks when, with no handler, a click on the state image does nothing -- it is a click on
  the node then. }
procedure TTreeStateImageTest.TestUnhandledAClickSelectsTheNode;
begin
  FTree.StateImages := FStates;
  FTree.Items.AddChild(nil, 'Alpha').StateIndex := 0;
  FTree.Items.AddChild(nil, 'Beta').StateIndex := 0;
  FTree.FocusedNode := N(0);
  FTree.XMouseDown(mbLeft, [], FirstX(hpStateIcon, N(1)) + 2, MidY(N(1)));
  AssertTrue('the node clicked is selected', FTree.Selected = N(1));
end;

{ Breaks when a double click on a handled state image also expands the node. }
procedure TTreeStateImageTest.TestADoubleClickThereDoesNotExpand;
var
  sx: Integer;
begin
  FTree.StateImages := FStates;
  FTree.Items.AddChild(nil, 'Alpha').StateIndex := 0;
  FTree.Items.AddChild(FTree.Items[0], 'Child');
  FTree.OnStateIconClick := @StateClicked;
  sx := FirstX(hpStateIcon, N(0));
  AssertTrue('precondition: the slot', sx >= 0);
  FTree.XMouseDown(mbLeft, [], sx + 2, MidY(N(0)));
  FTree.XDblClick;
  AssertFalse('not expanded', FTree.Expanded[N(0)]);
  { off the state image the double click expands as always }
  FTree.XMouseDown(mbLeft, [], FirstX(hpLabel, N(0)) + 4, MidY(N(0)));
  FTree.XDblClick;
  AssertTrue('on the caption: expanded', FTree.Expanded[N(0)]);
end;

{ Breaks when the virtual mode's StateIndex[] is not kept on the node, or OnGetImageIndex is
  not asked for ikState (node 1 shows only what the event answers). }
procedure TTreeStateImageTest.TestTheVirtualModeKeepsItOnTheNodeAndTheEventDecides;
var
  n0, n1, n2: PTyTreeNode;
  bmp: TBGRABitmap;
  sx: Integer;
begin
  FTree.OnGetText := @VirtualText;
  FTree.StateImages := FStates;
  FTree.RootNodeCount := 3;
  n0 := FTree.RootNode^.FirstChild;
  n1 := n0^.NextSibling;
  n2 := n1^.NextSibling;
  AssertEquals('a new node has none', -1, FTree.StateIndex[n0]);
  FTree.StateIndex[n0] := 0;
  AssertEquals('kept on the node', 0, FTree.StateIndex[n0]);
  AssertTrue('n0: a slot from StateIndex[]', FirstX(hpStateIcon, n0) >= 0);
  AssertEquals('n1: no slot without the event', -1, FirstX(hpStateIcon, n1));
  FTree.OnGetImageIndex := @StateFromEvent;
  FAskState := 0;
  sx := FirstX(hpStateIcon, n1);
  AssertTrue('n1: a slot from the event', sx >= 0);
  AssertTrue('the event was asked for ikState', FAskState > 0);
  AssertTrue('n0 keeps its own', FirstX(hpStateIcon, n0) >= 0);
  AssertEquals('n2: none', -1, FirstX(hpStateIcon, n2));
  bmp := FTree.XRender;
  try
    AssertTrue('n1 drawn with the green one the event chose',
      CountColour(bmp, Rect(sx, MidY(n1) - 6, sx + ICON, MidY(n1) + 6), 0, 160, 0) > 100);
  finally
    bmp.Free;
  end;
end;

{ Breaks when an item's StateIndex does not become its durable StateName against a list of
  ours, or the name does not follow a reorder of the list. }
procedure TTreeStateImageTest.TestTheItemKeepsItByName;
var
  coll: TTyImageCollection;
  lst: TTyVirtualImageList;
  bmp: TBGRABitmap;
  it: TTyTreeNodeItem;
begin
  coll := TTyImageCollection.Create(nil);
  lst := TTyVirtualImageList.Create(nil);
  try
    bmp := TBGRABitmap.Create(16, 16, BGRA(0, 0, 255));
    try coll.AddBitmap('blue', bmp); finally bmp.Free; end;
    bmp := TBGRABitmap.Create(16, 16, BGRA(0, 160, 0));
    try coll.AddBitmap('green', bmp); finally bmp.Free; end;
    lst.Collection := coll;
    lst.Names.Text := 'blue' + LineEnding + 'green';
    FTree.StateImages := lst;
    it := FTree.Items.AddChild(nil, 'Alpha');
    it.StateIndex := 1;
    AssertEquals('the index became the name', 'green', it.StateName);
    lst.Names.Text := 'green' + LineEnding + 'blue';
    AssertEquals('the name follows the reorder', 0, it.StateIndex);
    AssertEquals('and the tree reads it', 0, FTree.StateIndex[it.Node]);
    FTree.StateIndex[it.Node] := 1;
    AssertEquals('writing through the tree writes the item', 'blue', it.StateName);
  finally
    FTree.StateImages := nil;
    lst.Free;
    coll.Free;
  end;
end;

{ Breaks when an icon-font glyph state image is drawn in its own black instead of the row's
  ink, here the selection's white on a full-row selection. }
procedure TTreeStateImageTest.TestAGlyphTakesTheRowsInk;
var
  coll: TTyImageCollection;
  fnt: TTyIconFont;
  lst: TTyVirtualImageList;
  bmp: TBGRABitmap;
  sx, y: Integer;
begin
  coll := TTyImageCollection.Create(nil);
  fnt := TTyIconFont.Create(nil);
  lst := TTyVirtualImageList.Create(nil);
  try
    fnt.FontFamily := 'Arial';
    fnt.MapGlyph('block', $2588);
    lst.Collection := coll;
    lst.IconFont := fnt;
    lst.Names.Text := 'block';
    FCtl.LoadThemeCss(THEME_CSS + ' TyTreeNode { color: #1EAA5A; }');
    FTree.StateImages := lst;
    FTree.Items.AddChild(nil, 'Alpha').StateIndex := 0;
    sx := FirstX(hpStateIcon, N(0));
    y := MidY(N(0));
    bmp := FTree.XRender;
    try
      AssertTrue('the glyph in the row''s ink',
        CountColour(bmp, Rect(sx, y - 8, sx + ICON, y + 8), $1E, $AA, $5A) > 20);
    finally
      bmp.Free;
    end;
    FTree.Options := FTree.Options + [toFullRowSelect];
    FTree.HideSelection := False;
    FTree.FocusedNode := N(0);
    bmp := FTree.XRender;
    try
      AssertTrue('selected: the selection''s ink',
        CountColour(bmp, Rect(sx, y - 8, sx + ICON, y + 8), 255, 255, 255) > 20);
    finally
      bmp.Free;
    end;
  finally
    FTree.StateImages := nil;
    lst.Free;
    fnt.Free;
    coll.Free;
  end;
end;

{ Breaks when the measured row width (the horizontal scroll range) leaves the state slot out. }
procedure TTreeStateImageTest.TestTheScrollWidthCountsIt;
var
  r0: Integer;
begin
  FTree.Items.AddChild(nil, 'A rather long caption to measure');
  FTree.StateImages := FStates;
  FTree.XRender.Free;
  r0 := FTree.RangeX;
  AssertTrue('precondition: measured', r0 > 0);
  FTree.Items[0].StateIndex := 0;
  FTree.XRender.Free;
  AssertEquals('wider by the state image and the caption gap', r0 + ICON + 0, FTree.RangeX);
end;

{ Breaks when an item cannot name its tree (LCL's TTreeNode.TreeView) -- the Object
  Inspector's StateIndex / StateName pickers read the state images through it. }
procedure TTreeStateImageTest.TestAnItemKnowsItsTree;
var
  c: TTyTreeNodes;
begin
  FTree.Items.AddChild(nil, 'Alpha');
  AssertTrue('its tree', FTree.Items[0].TreeView = TTyCustomTreeView(FTree));
  c := TTyTreeNodes.Create(nil);
  try
    AssertTrue('an item of no tree: nil', c.AddChild(nil, 'x').TreeView = nil);
  finally
    c.Free;
  end;
end;

{ Breaks when the item's StateIndex / StateName have no picture picker in the Object
  Inspector, or the one ImageIndex / ImageName have (which shows Images, not StateImages).
  The editors need IDEIntf, which tests/ cannot link: what the design source registers is read,
  as test.designeditors does. }
procedure TTreeStateImageTest.TestStateIndexAndStateNameHavePicturePickers;
var
  regs: TStringList;
  i: Integer;
  ty, base, prop, ed, idxEd, nameEd: string;

  function Sq(const S: string): string;
  var k: Integer;
  begin
    Result := '';
    for k := 1 to Length(S) do
      if S[k] > ' ' then Result := Result + S[k];
  end;

begin
  idxEd := '';
  nameEd := '';
  regs := TStringList.Create;
  try
    CollectPropertyEditorRegistrations(regs);
    for i := 0 to regs.Count - 1 do
      if SplitEditorRegistration(regs[i], ty, base, prop, ed) and (Sq(base) = 'TTyTreeNodeItem') then
      begin
        if SameText(Sq(prop), '''StateIndex''') or SameText(Sq(prop), 'StateIndex') then idxEd := Sq(ed);
        if SameText(Sq(prop), '''StateName''') or SameText(Sq(prop), 'StateName') then nameEd := Sq(ed);
      end;
  finally
    regs.Free;
  end;
  AssertEquals('StateIndex: the state image index picker', 'TTyTreeStateIndexPropertyEditor', idxEd);
  AssertEquals('StateName: the state image name picker', 'TTyTreeStateNamePropertyEditor', nameEd);
end;

{ ── #416 OnBeforeCellPaint ────────────────────────────────────────────────── }

const
  YELLOW_R = 255; YELLOW_G = 220; YELLOW_B = 0;

procedure TTreeBeforeCellPaintTest.Backdrop(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState;
  var DefaultDraw: Boolean);
begin
  Inc(FCalls);
  if (FProbeCol <> -2) and (Column <> FProbeCol) then Exit;
  ACanvas.Brush.Style := bsSolid;
  if Column = FKeepCol then
  begin
    ACanvas.Brush.Color := RGBToColor(255, 0, 255);   { magenta: the handler's own cell }
    DefaultDraw := False;
  end
  else
    ACanvas.Brush.Color := RGBToColor(YELLOW_R, YELLOW_G, YELLOW_B);
  ACanvas.FillRect(ACellRect);
end;

procedure TTreeBeforeCellPaintTest.Nothing(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState;
  var DefaultDraw: Boolean);
begin
  Inc(FCalls);
  SetLength(FSeenState, Node^.Index + 1);
  FSeenState[Node^.Index] := AState;
end;

procedure TTreeBeforeCellPaintTest.Square(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState;
  var DefaultDraw: Boolean);
begin
  if (Node <> FSeenNode) or (Column <> FProbeCol) then Exit;
  FSeenRect := ACellRect;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := RGBToColor(0, 200, 0);
  { at the cell's far end, clear of its caption, which is drawn over a backdrop }
  ACanvas.FillRect(Rect(ACellRect.Right - 10, ACellRect.Top + 4, ACellRect.Right - 4,
    ACellRect.Top + 10));
end;

procedure TTreeBeforeCellPaintTest.DefaultThenDot(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect);
begin
  Inc(FCalls);
  Sender.DefaultDrawCell(ACanvas, Node, Column, ACellRect);
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := RGBToColor(0, 0, 220);
  ACanvas.FillRect(Rect(ACellRect.Right - 8, ACellRect.Top + 2, ACellRect.Right - 2,
    ACellRect.Top + 8));
end;

procedure TTreeBeforeCellPaintTest.ColumnText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Column: Integer; TextType: TTyVSTTextType; var CellText: string);
begin
  case Column of
    0: CellText := 'Name' + IntToStr(Node^.Index);
    1: CellText := 'WWWWWW';
  else
    CellText := 'C2';
  end;
end;

{ three columns, 120 | 100 | 80, no header band, a virtual tree of three rows }
procedure TTreeBeforeCellPaintTest.MakeColumns;
var
  c: TTyColumn;
begin
  FTree.OnGetTextWithType := @ColumnText;
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 120;
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 100;
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 80;
  FTree.Header.MainColumn := 0;
  FTree.Header.Options := [];
  FTree.RootNodeCount := 3;
end;

{ Breaks when what the handler paints does not reach the layer (no backdrop on screen), or
  reaches it over the caption instead of under it (the text would be gone). }
procedure TTreeBeforeCellPaintTest.TestTheBackdropIsUnderTheText;
var
  bmp: TBGRABitmap;
  r: TRect;
begin
  FProbeCol := -2;
  FKeepCol := -99;
  FTree.Items.AddChild(nil, 'Alpha Beta');
  FTree.Items.AddChild(nil, 'Gamma');
  FTree.OnBeforeCellPaint := @Backdrop;
  AssertTrue(FTree.GetCellRect(N(0), -1, r));
  bmp := FTree.XRender;
  try
    AssertTrue('the handler was asked', FCalls >= 2);
    AssertTrue('the backdrop is on screen',
      CountColour(bmp, r, YELLOW_R, YELLOW_G, YELLOW_B) > (r.Right - r.Left) * 5);
    AssertTrue('the caption is drawn over it', CountColour(bmp, r, 0, 0, 0) > 20);
  finally
    bmp.Free;
  end;
end;

{ Breaks when the selection's ground of a full-row selection is not painted over the
  backdrop (the selected row would show the backdrop instead of being selected). }
procedure TTreeBeforeCellPaintTest.TestAFullRowSelectionIsOverTheBackdrop;
var
  bmp: TBGRABitmap;
  r0, r1: TRect;
begin
  FProbeCol := -2;
  FKeepCol := -99;
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.Items.AddChild(nil, 'Beta');
  FTree.Options := FTree.Options + [toFullRowSelect];
  FTree.HideSelection := False;
  FTree.FocusedNode := N(1);
  FTree.OnBeforeCellPaint := @Backdrop;
  AssertTrue(FTree.GetCellRect(N(0), -1, r0));
  AssertTrue(FTree.GetCellRect(N(1), -1, r1));
  bmp := FTree.XRender;
  try
    AssertTrue('the plain row shows the backdrop',
      CountColour(bmp, r0, YELLOW_R, YELLOW_G, YELLOW_B) > 100);
    AssertEquals('the selected row does not', 0,
      CountColour(bmp, r1, YELLOW_R, YELLOW_G, YELLOW_B));
    AssertTrue('it shows the selection', CountColour(bmp, r1, $3B, $82, $F6) > 100);
  finally
    bmp.Free;
  end;
end;

{ Breaks when, without a full-row selection, the caption's highlight is not over the
  backdrop -- or when the rest of a selected row loses the backdrop. }
procedure TTreeBeforeCellPaintTest.TestTheCaptionHighlightIsOverTheBackdrop;
var
  bmp: TBGRABitmap;
  r, cap: TRect;
begin
  FProbeCol := -2;
  FKeepCol := -99;
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.HideSelection := False;
  FTree.FocusedNode := N(0);
  FTree.OnBeforeCellPaint := @Backdrop;
  AssertTrue(FTree.GetCellRect(N(0), -1, r));
  AssertTrue(FTree.DisplayRect(N(0), True, cap));
  bmp := FTree.XRender;
  try
    AssertTrue('the caption is highlighted',
      CountColour(bmp, Rect(cap.Left, r.Top, cap.Left + 20, r.Bottom), $3B, $82, $F6) > 40);
    AssertTrue('the row beyond it keeps the backdrop',
      CountColour(bmp, Rect(r.Right - 60, r.Top, r.Right, r.Bottom), YELLOW_R, YELLOW_G, YELLOW_B) > 100);
  finally
    bmp.Free;
  end;
end;

{ Breaks when DefaultDraw := False does not leave the cell to the handler: the selection, or
  the cell's text, drawn over what it painted. The other cells are the tree's as usual. }
procedure TTreeBeforeCellPaintTest.TestDefaultDrawFalseLeavesTheCellToTheHandler;
var
  bmp: TBGRABitmap;
  c0, c1: TRect;
begin
  MakeColumns;
  FProbeCol := -2;
  FKeepCol := 1;
  FTree.Options := FTree.Options + [toFullRowSelect];
  FTree.HideSelection := False;
  FTree.FocusedNode := FTree.RootNode^.FirstChild;
  FTree.OnBeforeCellPaint := @Backdrop;
  AssertTrue(FTree.GetCellRect(FTree.RootNode^.FirstChild, 0, c0));
  AssertTrue(FTree.GetCellRect(FTree.RootNode^.FirstChild, 1, c1));
  bmp := FTree.XRender;
  try
    AssertEquals('the kept cell: all of it the handler''s magenta',
      (c1.Right - c1.Left) * (c1.Bottom - c1.Top), CountColour(bmp, c1, 255, 0, 255));
    AssertTrue('the main cell: selected', CountColour(bmp, c0, $3B, $82, $F6) > 100);
    AssertTrue('with its caption', CountColour(bmp, c0, 255, 255, 255) > 10);
  finally
    bmp.Free;
  end;
end;

{ Breaks when the canvas the handler gets is not addressed in GetCellRect's coordinates (the
  handler's square would land in the wrong place), or the rect it gets is not GetCellRect's. }
procedure TTreeBeforeCellPaintTest.TestTheCanvasIsAddressedByTheCellRect;
var
  bmp: TBGRABitmap;
  r: TRect;
  n2: PTyTreeNode;
begin
  MakeColumns;
  n2 := FTree.RootNode^.FirstChild^.NextSibling^.NextSibling;
  FSeenNode := n2;
  FProbeCol := 1;
  FTree.OnBeforeCellPaint := @Square;
  AssertTrue(FTree.GetCellRect(n2, 1, r));
  bmp := FTree.XRender;
  try
    AssertTrue('the rect handed over is GetCellRect''s', EqualRect(r, FSeenRect));
    AssertEquals('the square where the handler put it', 36,
      CountColour(bmp, Rect(r.Right - 10, r.Top + 4, r.Right - 4, r.Top + 10), 0, 200, 0));
    AssertEquals('and nowhere else', 36, CountColour(bmp, Rect(0, 0, bmp.Width, bmp.Height), 0, 200, 0));
  finally
    bmp.Free;
  end;
end;

{ Breaks when AState does not say the row is selected, or says it of a row that is not. }
procedure TTreeBeforeCellPaintTest.TestAStateSaysHowTheRowIsDrawn;
begin
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.Items.AddChild(nil, 'Beta');
  FTree.HideSelection := False;
  FTree.FocusedNode := N(1);
  FTree.OnBeforeCellPaint := @Nothing;
  FTree.XRender.Free;
  AssertEquals('both rows asked', 2, Length(FSeenState));
  AssertFalse('row 0 is not selected', odSelected in FSeenState[0]);
  AssertTrue('row 1 is', odSelected in FSeenState[1]);
  FTree.HideSelection := True;   { unfocused: the selection is not shown }
  FTree.XRender.Free;
  AssertFalse('a hidden selection is not drawn selected', odSelected in FSeenState[1]);
end;

{ Breaks when the cell's pixels are copied back whether the handler changed them or not: a
  translucent ground (here none at all, the canvas shows through) would come back opaque. }
procedure TTreeBeforeCellPaintTest.TestAHandlerThatPaintsNothingChangesNothing;
var
  a, b: TBGRABitmap;
  x, y, diff: Integer;
begin
  FCtl.LoadThemeCss('TyTreeView { background: none; border-width: 0px; padding: 0px; } ' +
    'TyTreeNode { background: none; color: #000000; }');
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.Items.AddChild(nil, 'Beta');
  a := FTree.XRender;
  FTree.OnBeforeCellPaint := @Nothing;
  b := FTree.XRender;
  try
    AssertTrue('the handler ran', FCalls > 0);
    diff := 0;
    for y := 0 to a.Height - 1 do
      for x := 0 to a.Width - 1 do
        if a.GetPixel(x, y) <> b.GetPixel(x, y) then Inc(diff);
    AssertEquals('the same picture', 0, diff);
  finally
    a.Free;
    b.Free;
  end;
end;

{ Breaks when DefaultDrawCell does not paint the cell's caption for a handler that replaces
  the cell (OnDrawNode) and wants the default under its own mark. }
procedure TTreeBeforeCellPaintTest.TestDefaultDrawCellPaintsTheCaptionForAnOwnerDrawHandler;
var
  bmp: TBGRABitmap;
  r: TRect;
begin
  FTree.Items.AddChild(nil, 'Alpha Beta');
  FTree.Options := FTree.Options + [toOwnerDraw];
  FTree.OnDrawNode := @DefaultThenDot;
  AssertTrue(FTree.GetCellRect(N(0), -1, r));
  bmp := FTree.XRender;
  try
    AssertTrue('the handler ran', FCalls > 0);
    AssertTrue('the default caption', CountColour(bmp, r, 0, 0, 0) > 20);
    AssertTrue('and the handler''s own mark', CountColour(bmp, r, 0, 0, 220) > 20);
  finally
    bmp.Free;
  end;
end;

procedure TTreeBeforeCellPaintTest.BlackFill(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState;
  var DefaultDraw: Boolean);
begin
  Inc(FCalls);
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := clBlack;
  ACanvas.FillRect(ACellRect);
  DefaultDraw := False;
end;

procedure TTreeBeforeCellPaintTest.DefaultInside(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState;
  var DefaultDraw: Boolean);
begin
  Inc(FCalls);
  Sender.DefaultDrawCell(ACanvas, Node, Column, ACellRect);
  DefaultDraw := False;
end;

procedure TTreeBeforeCellPaintTest.SmallMark(Sender: TTyCustomTreeView; ACanvas: TCanvas;
  Node: PTyTreeNode; Column: Integer; const ACellRect: TRect; AState: TOwnerDrawState;
  var DefaultDraw: Boolean);
begin
  Inc(FCalls);
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := RGBToColor(0, 0, 200);
  ACanvas.FillRect(Rect(ACellRect.Right - 10, ACellRect.Top + 4, ACellRect.Right - 4,
    ACellRect.Top + 10));
end;

{ Breaks when pixels the handler paints in the colour the cell had before it -- as the
  comparison saw it -- are taken for "not painted". The cell was read back as black once, and
  a black backdrop then never reached the screen. }
procedure TTreeBeforeCellPaintTest.TestABlackBackdropReachesTheScreen;
var
  bmp: TBGRABitmap;
  r: TRect;
begin
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.OnBeforeCellPaint := @BlackFill;
  AssertTrue(FTree.GetCellRect(N(0), -1, r));
  bmp := FTree.XRender;
  try
    AssertTrue('the handler ran', FCalls > 0);
    AssertEquals('every pixel of the cell black', (r.Right - r.Left) * (r.Bottom - r.Top),
      CountColour(bmp, r, 0, 0, 0));
  finally
    bmp.Free;
  end;
end;

{ Breaks when black text the handler draws (here the default caption, through DefaultDrawCell)
  keeps only its anti-aliased edge: its black core is "unchanged" to a wrong snapshot. }
procedure TTreeBeforeCellPaintTest.TestBlackTextDrawnInTheHandlerKeepsItsCore;
var
  plain, hooked: TBGRABitmap;
  r: TRect;
  core0, core1: Integer;

  function Core(B: TBGRABitmap): Integer;
  var
    x, y: Integer;
    p: TBGRAPixel;
  begin
    Result := 0;
    for y := r.Top to r.Bottom - 1 do
      for x := r.Left to r.Right - 1 do
      begin
        p := B.GetPixel(x, y);
        if (p.red < 24) and (p.green < 24) and (p.blue < 24) then Inc(Result);
      end;
  end;

begin
  FTree.Items.AddChild(nil, 'Alpha Beta Gamma');
  AssertTrue(FTree.GetCellRect(N(0), -1, r));
  plain := FTree.XRender;
  FTree.OnBeforeCellPaint := @DefaultInside;
  hooked := FTree.XRender;
  try
    core0 := Core(plain);
    core1 := Core(hooked);
    AssertTrue('precondition: the caption has a black core', core0 > 20);
    AssertTrue(Format('the handler''s caption keeps it (%d of %d)', [core1, core0]),
      core1 * 10 >= core0 * 8);
  finally
    plain.Free;
    hooked.Free;
  end;
end;

{ Breaks when the pixels around what the handler painted come back from the bitmap opaque:
  a translucent ground (the canvas under it shows through) would turn solid around a mark. }
procedure TTreeBeforeCellPaintTest.TestATranslucentGroundStaysTranslucentAroundAMark;
var
  a, b: TBGRABitmap;
  r: TRect;
  x, y, diff: Integer;
begin
  FCtl.LoadThemeCss('TyTreeView { background: alpha(#FF0000, 0.3); border-width: 0px; ' +
    'padding: 0px; } TyTreeNode { background: none; color: #000000; }');
  FTree.Items.AddChild(nil, '');
  AssertTrue(FTree.GetCellRect(N(0), -1, r));
  FTree.OnBeforeCellPaint := @Nothing;
  a := FTree.XRender;
  FTree.OnBeforeCellPaint := @SmallMark;
  b := FTree.XRender;
  try
    AssertTrue('precondition: the ground is translucent (white shows through the red)',
      (a.GetPixel(r.Left + 5, r.Top + 5).green > 120));
    diff := 0;
    for y := r.Top to r.Bottom - 1 do
      for x := r.Left to r.Right - 1 do
        if not ((x >= r.Right - 10) and (x < r.Right - 4) and (y >= r.Top + 4) and
                (y < r.Top + 10)) then
          if a.GetPixel(x, y) <> b.GetPixel(x, y) then Inc(diff);
    AssertEquals('nothing changed outside the mark', 0, diff);
    AssertEquals('the mark itself is there', 36,
      CountColour(b, Rect(r.Right - 10, r.Top + 4, r.Right - 4, r.Top + 10), 0, 0, 200));
  finally
    a.Free;
    b.Free;
  end;
end;

{ ── #416 per-node hints ───────────────────────────────────────────────────── }

procedure TTreeNodeHintTest.HintPerCell(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Column: Integer; var HintText: string);
begin
  Inc(FAsked);
  FSeed := HintText;
  if Sender.IsItemMode then
    HintText := HintText + '+'
  else
    HintText := Format('n%d c%d', [Node^.Index, Column]);
end;

procedure TTreeNodeHintTest.ColumnText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  Column: Integer; TextType: TTyVSTTextType; var CellText: string);
begin
  CellText := 'x';
end;

{ CM_HINTSHOW as LCL sends it: the tree's own hint and its client rect going in }
procedure TTreeNodeHintTest.AskHint(X, Y: Integer; out AText: string; out ARect: TRect);
var
  info: THintInfo;
  msg: TLMessage;
begin
  info := Default(THintInfo);
  info.HintControl := FTree;
  info.CursorPos := Point(X, Y);
  info.HintStr := FTree.Hint;
  info.CursorRect := FTree.ClientRect;
  msg := Default(TLMessage);
  msg.Msg := CM_HINTSHOW;
  msg.LParam := PtrInt(@info);
  FTree.Dispatch(msg);
  AText := info.HintStr;
  ARect := info.CursorRect;
end;

{ Breaks when an item's Hint is not what the hint shows over its node, when a node without
  one does not fall back to the tree's Hint, or when the rect LCL asks again at is not the
  node's row (moving to the next node would keep the first one's hint). }
procedure TTreeNodeHintTest.TestAnItemsHintIsItsNodesHint;
var
  t: string;
  r, row: TRect;
begin
  FTree.Hint := 'the tree';
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.Items.AddChild(nil, 'Beta').Hint := 'about Beta';
  AssertTrue(FTree.DisplayRect(N(1), False, row));
  AskHint(10, MidY(N(1)), t, r);
  AssertEquals('the item''s hint', 'about Beta', t);
  AssertTrue('asked again off its row', EqualRect(row, r));
  AskHint(10, MidY(N(0)), t, r);
  AssertEquals('none of its own: the tree''s', 'the tree', t);
  AssertTrue(FTree.DisplayRect(N(0), False, row));
  AssertTrue('its row too', EqualRect(row, r));
end;

{ Breaks when OnGetHint is not asked, is not told the column, or its rect is the row's in a
  tree whose handler answers per cell. }
procedure TTreeNodeHintTest.TestOnGetHintAnswersPerNodeAndColumn;
var
  c: TTyColumn;
  t: string;
  r, cell: TRect;
  n1: PTyTreeNode;
begin
  FTree.OnGetTextWithType := @ColumnText;
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 120;
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 100;
  FTree.Header.MainColumn := 0;
  FTree.Header.Options := [];
  FTree.RootNodeCount := 2;
  FTree.OnGetHint := @HintPerCell;
  n1 := FTree.RootNode^.FirstChild^.NextSibling;
  AskHint(150, MidY(n1), t, r);
  AssertEquals('node 1, column 1', 'n1 c1', t);
  AssertTrue(FTree.GetCellRect(n1, 1, cell));
  AssertTrue('asked again off the cell', EqualRect(cell, r));
  AskHint(20, MidY(n1), t, r);
  AssertEquals('node 1, column 0', 'n1 c0', t);
end;

{ Breaks when the handler does not get the item's own hint to start from. }
procedure TTreeNodeHintTest.TestTheEventIsSeededWithTheItemsHint;
var
  t: string;
  r: TRect;
begin
  FTree.Items.AddChild(nil, 'Alpha').Hint := 'own';
  FTree.OnGetHint := @HintPerCell;
  AskHint(10, MidY(N(0)), t, r);
  AssertEquals('seeded', 'own', FSeed);
  AssertEquals('and its answer shown', 'own+', t);
end;

{ Breaks when a tree with no node hints at all answers the message differently than it
  always did: its own hint would pop up again at every row. }
procedure TTreeNodeHintTest.TestWithoutNodeHintsTheHintIsAsBefore;
var
  t: string;
  r: TRect;
begin
  FTree.Hint := 'the tree';
  FTree.Items.AddChild(nil, 'Alpha');
  FTree.Items.AddChild(nil, 'Beta');
  AskHint(10, MidY(N(1)), t, r);
  AssertEquals('the tree''s hint', 'the tree', t);
  AssertTrue('over the whole tree', EqualRect(FTree.ClientRect, r));
end;

{ Breaks when, below the last node, the hint is not the tree's, or when its rect is not the
  whole empty strip under the rows: a rect at the pointer had LCL ask again at every move and
  the tree's hint walked with the pointer. }
procedure TTreeNodeHintTest.TestOffTheNodesTheTreesOwnHint;
var
  t: string;
  r, cr: TRect;
begin
  FTree.Hint := 'the tree';
  FTree.Items.AddChild(nil, 'Alpha').Hint := 'about Alpha';
  cr := FTree.ContentRect;
  AskHint(10, 150, t, r);
  AssertEquals('the tree''s own', 'the tree', t);
  AssertTrue(Format('the strip under the rows (%d,%d,%d,%d)', [r.Left, r.Top, r.Right, r.Bottom]),
    EqualRect(Rect(cr.Left, 20, cr.Right, cr.Bottom), r));
  AskHint(200, 60, t, r);
  AssertTrue('the same strip anywhere in it', EqualRect(Rect(cr.Left, 20, cr.Right, cr.Bottom), r));
end;

{ Breaks when the rows that have no hint of their own each name their own rect: the tree's
  hint then popped up again on every row. A run of them is one rect, and the last run takes in
  the strip below the rows. }
procedure TTreeNodeHintTest.TestRowsWithoutAHintShareOneRect;
var
  t: string;
  r, cr: TRect;
begin
  FTree.Hint := 'the tree';
  FTree.Items.AddChild(nil, 'A').Hint := 'about A';    { row 0:  0..20 }
  FTree.Items.AddChild(nil, 'B');                        { row 1: 20..40 }
  FTree.Items.AddChild(nil, 'C');                        { row 2: 40..60 }
  FTree.Items.AddChild(nil, 'D').Hint := 'about D';    { row 3: 60..80 }
  FTree.Items.AddChild(nil, 'E');                        { row 4: 80..100 }
  cr := FTree.ContentRect;
  AskHint(10, MidY(N(1)), t, r);
  AssertEquals('B: the tree''s', 'the tree', t);
  AssertTrue(Format('B and C share a rect (%d,%d,%d,%d)', [r.Left, r.Top, r.Right, r.Bottom]),
    EqualRect(Rect(cr.Left, 20, cr.Right, 60), r));
  AskHint(10, MidY(N(2)), t, r);
  AssertTrue('the same from C', EqualRect(Rect(cr.Left, 20, cr.Right, 60), r));
  AskHint(10, MidY(N(4)), t, r);
  AssertTrue('the last run takes in the strip below',
    EqualRect(Rect(cr.Left, 80, cr.Right, cr.Bottom), r));
  AskHint(10, 150, t, r);
  AssertTrue('and from the strip, the same rect', EqualRect(Rect(cr.Left, 80, cr.Right, cr.Bottom), r));
  AskHint(10, MidY(N(3)), t, r);
  AssertEquals('D: its own', 'about D', t);
  AssertTrue('its row', EqualRect(Rect(cr.Left, 60, cr.Right, 80), r));
end;

{ Breaks when the header band, which has no node, names a rect at the pointer: the tree's hint
  walked along the header. }
procedure TTreeNodeHintTest.TestTheHeaderBandIsOneRect;
var
  c: TTyColumn;
  t: string;
  r, cr: TRect;
begin
  FTree.Hint := 'the tree';
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 150;
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 100;
  FTree.Header.MainColumn := 0;
  FTree.Header.Options := [hoVisible];
  FTree.Items.AddChild(nil, 'A').Hint := 'about A';
  cr := FTree.ContentRect;
  AssertTrue('precondition: a header band', cr.Top > 0);
  AskHint(30, cr.Top div 2, t, r);
  AssertEquals('the tree''s', 'the tree', t);
  AssertTrue(Format('the band (%d,%d,%d,%d)', [r.Left, r.Top, r.Right, r.Bottom]),
    EqualRect(Rect(cr.Left, 0, cr.Right, cr.Top), r));
end;

{ Breaks when the item's Hint is lost in an Assign (the node editor's copy, a form copy). }
procedure TTreeNodeHintTest.TestTheItemsHintIsCopiedWithIt;
var
  other: TTyTreeView;
begin
  FTree.Items.AddChild(nil, 'Alpha').Hint := 'about Alpha';
  other := TTyTreeView.Create(nil);
  try
    other.Items.Assign(FTree.Items);
    AssertEquals('copied', 'about Alpha', other.Items[0].Hint);
  finally
    other.Free;
  end;
end;

{ ── #416 SaveToFile / LoadFromFile ────────────────────────────────────────── }

procedure TTreeSaveLoadTest.VirtualText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  var Text: string);
begin
  Text := Format('L%d-%d', [Sender.GetNodeLevel(Node), Node^.Index]);
end;

procedure TTreeSaveLoadTest.VirtualInit(Sender: TTyCustomTreeView; ParentNode,
  Node: PTyTreeNode; var InitStates: TTyNodeInitStates);
begin
  if FVirtualKids and (Sender.GetNodeLevel(Node) = 0) then Include(InitStates, ivsHasChildren);
end;

procedure TTreeSaveLoadTest.VirtualKids(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  var ChildCount: Cardinal);
begin
  ChildCount := 2;
end;

function TTreeSaveLoadTest.Saved: RawByteString;
var
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    FTree.SaveToStream(ms);
    SetLength(Result, ms.Size);
    if ms.Size > 0 then Move(ms.Memory^, Result[1], ms.Size);
  finally
    ms.Free;
  end;
end;

procedure TTreeSaveLoadTest.Load(const ABytes: RawByteString);
var
  ms: TMemoryStream;
begin
  ms := TMemoryStream.Create;
  try
    if ABytes <> '' then ms.WriteBuffer(ABytes[1], Length(ABytes));
    ms.Position := 0;
    FTree.LoadFromStream(ms);
  finally
    ms.Free;
  end;
end;

procedure TTreeSaveLoadTest.CheckRoundTrip(const AName: string; const ABytes: RawByteString);
var
  back: RawByteString;
begin
  Load(ABytes);
  back := Saved;
  AssertEquals(AName + ': as many bytes', Length(ABytes), Length(back));
  AssertTrue(AName + ': the same bytes', CompareMem(@ABytes[1], @back[1], Length(ABytes)));
end;

{ Breaks when a level is not written as that many tabs before the caption, or a line does
  not end in the line break (LineEnding for a tree that never loaded a file). }
procedure TTreeSaveLoadTest.TestSaveWritesOneTabPerLevel;
var
  a: TTyTreeNodeItem;
begin
  a := FTree.Items.AddChild(nil, 'A');
  FTree.Items.AddChild(FTree.Items.AddChild(a, 'A1'), 'A1a');
  FTree.Items.AddChild(nil, 'B');
  AssertEquals('A' + LineEnding + #9'A1' + LineEnding + #9#9'A1a' + LineEnding + 'B' + LineEnding,
    string(Saved));
end;

{ Breaks when a loaded file's indentation does not become the tree's shape, or its captions
  keep the tabs. }
procedure TTreeSaveLoadTest.TestLoadBuildsTheTree;
var
  root: PTyTreeNode;
begin
  Load('Root'#13#10#9'Child'#13#10#9#9'Grand'#13#10#9'Second'#13#10'Other'#13#10);
  AssertEquals('five nodes', 5, FTree.Items.Count);
  AssertTrue('in the item mode', FTree.IsItemMode);
  AssertEquals('Grand', FTree.Items[2].Text);
  AssertEquals('its level', 2, FTree.Items[2].Level);
  root := FTree.RootNode^.FirstChild;
  AssertEquals('two top-level nodes', 2, Integer(FTree.RootNodeCount));
  AssertEquals('Root has two children', 2, Integer(root^.ChildCount));
  AssertEquals('the first of them', 'Child', FTree.NodeText[root^.FirstChild]);
  AssertEquals('which has Grand', 'Grand', FTree.NodeText[root^.FirstChild^.FirstChild]);
  AssertEquals('Other', FTree.NodeText[root^.NextSibling]);
end;

{ Breaks when a load and a save change the file: its line break (CR LF, LF, CR), whether its
  last line ends in one, a UTF-8 mark, an empty line, a caption with a break of another kind,
  or an empty file with only a mark in it. }
procedure TTreeSaveLoadTest.TestLoadThenSaveIsTheSameFile;
begin
  CheckRoundTrip('CR LF', 'A'#13#10#9'B'#13#10'C'#13#10);
  CheckRoundTrip('LF, no break at the end', 'A'#10#9'B'#10#9#9'C');
  CheckRoundTrip('CR', 'A'#13#9'B'#13);
  CheckRoundTrip('UTF-8 mark', #$EF#$BB#$BF'Wurzel'#13#10#9'Kind '#$C3#$A4#13#10);
  CheckRoundTrip('empty lines', 'A'#13#10#13#10#9#13#10'B'#13#10#13#10);
  CheckRoundTrip('another break inside a line', 'A'#10'B'#13#10'C'#10);
  CheckRoundTrip('only a mark', #$EF#$BB#$BF);
  CheckRoundTrip('one line, no break', 'Only');
end;

{ Breaks when a UTF-16 file (VCL's TEncoding.Unicode) is not read as its text, or is not
  written back in its own encoding and byte order. }
procedure TTreeSaveLoadTest.TestUTF16IsReadAsTextAndWrittenBack;
const
  { 'A' CR LF TAB 'ä' CR LF, little-endian }
  LE: RawByteString = #$FF#$FE'A'#0#13#0#10#0#9#0#$E4#0#13#0#10#0;
  BE: RawByteString = #$FE#$FF#0'A'#0#13#0#10#0#9#0#$E4#0#13#0#10;
begin
  Load(LE);
  AssertEquals('two nodes', 2, FTree.Items.Count);
  AssertEquals('the second, as UTF-8', #$C3#$A4, FTree.Items[1].Text);
  AssertEquals('one level down', 1, FTree.Items[1].Level);
  CheckRoundTrip('UTF-16 LE', LE);
  CheckRoundTrip('UTF-16 BE', BE);
end;

{ Breaks when leading spaces are taken as indentation (VCL counts them; no file a tree writes
  has them, and a caption that begins with spaces would not come back). }
procedure TTreeSaveLoadTest.TestLeadingSpacesAreCaption;
begin
  Load('A'#10'  B'#10);
  AssertEquals('two top-level nodes', 0, FTree.Items[1].Level);
  AssertEquals('the spaces kept', '  B', FTree.Items[1].Text);
  CheckRoundTrip('spaces', 'A'#10'  B'#10);
end;

{ Breaks when a line indented two levels deeper than the one before it, or a first line
  indented at all, is loaded as something -- or when the tree is touched before the file is
  found wrong. }
procedure TTreeSaveLoadTest.TestABadIndentRaisesAndLeavesTheTree;
var
  raised: Boolean;
begin
  FTree.Items.AddChild(nil, 'Kept');
  raised := False;
  try
    Load('A'#10#9#9'B'#10);
  except
    on E: ETreeViewError do
    begin
      raised := True;
      AssertTrue('the message names the line', Pos('2', E.Message) > 0);
    end;
  end;
  AssertTrue('two levels at once raises', raised);
  AssertEquals('the tree is as it was', 1, FTree.Items.Count);
  AssertEquals('Kept', FTree.Items[0].Text);
  raised := False;
  try
    Load(#9'A'#10);
  except
    on E: ETreeViewError do raised := True;
  end;
  AssertTrue('an indented first line raises', raised);
end;

{ Breaks when an empty file leaves nodes behind -- a virtual tree's too. }
procedure TTreeSaveLoadTest.TestAnEmptyFileEmptiesTheTree;
begin
  FTree.Items.AddChild(nil, 'A');
  Load('');
  AssertEquals('no items', 0, FTree.Items.Count);
  AssertEquals('no nodes', 0, Integer(FTree.RootNodeCount));
  FTree.RootNodeCount := 3;   { back in the virtual mode, no text events }
  Load('');
  AssertEquals('a virtual tree''s nodes too', 0, Integer(FTree.RootNodeCount));
end;

{ Breaks when a virtual tree is not saved from its nodes, with the captions OnGetText gives
  and the levels the nodes have; and when a node is saved before it is initialised. }
procedure TTreeSaveLoadTest.TestTheVirtualModeSavesItsNodes;
var
  n0: PTyTreeNode;
begin
  FVirtualKids := True;
  FTree.OnGetText := @VirtualText;
  FTree.OnInitNode := @VirtualInit;
  FTree.OnInitChildren := @VirtualKids;
  FTree.RootNodeCount := 2;
  n0 := FTree.RootNode^.FirstChild;
  FTree.InitNode(n0);
  FTree.Expanded[n0] := True;
  AssertEquals('L0-0' + LineEnding + #9'L1-0' + LineEnding + #9'L1-1' + LineEnding +
    'L0-1' + LineEnding, string(Saved));
end;

{ Breaks when a tree whose captions come from OnGetText loads a file anyway (the file's
  captions and the event's would both claim the nodes) or loses its nodes trying. }
procedure TTreeSaveLoadTest.TestATreeWithTextEventsDoesNotLoad;
var
  raised: Boolean;
begin
  FTree.OnGetText := @VirtualText;
  FTree.RootNodeCount := 2;
  raised := False;
  try
    Load('A'#10);
  except
    on E: ETyTreeItemMode do raised := True;
  end;
  AssertTrue('refused', raised);
  AssertEquals('the nodes stay', 2, Integer(FTree.RootNodeCount));
  AssertFalse('still virtual', FTree.IsItemMode);
end;

{ Breaks when SaveToFile / LoadFromFile do not go through the stream versions. }
procedure TTreeSaveLoadTest.TestTheFileVersionsAgree;
var
  fn: string;
  other: TTyTreeView;
begin
  FTree.Items.AddChild(FTree.Items.AddChild(nil, 'A'), 'B');
  fn := GetTempFileName(GetTempDir, 'tytree');
  other := TTyTreeView.Create(nil);
  try
    FTree.SaveToFile(fn);
    other.LoadFromFile(fn);
    AssertEquals('both nodes', 2, other.Items.Count);
    AssertEquals('B', other.Items[1].Text);
    AssertEquals(1, other.Items[1].Level);
  finally
    other.Free;
    DeleteFile(fn);
  end;
end;

{ ── #416 SortType ──────────────────────────────────────────────────────────── }

type
  PTvVclText = ^string;

procedure TTreeSortTypeTest.DataText(Sender: TTyCustomTreeView; Node: PTyTreeNode;
  var Text: string);
begin
  Text := PTvVclText(Sender.GetNodeData(Node))^;
end;

procedure TTreeSortTypeTest.FreeData(Sender: TTyCustomTreeView; Node: PTyTreeNode);
begin
  Finalize(PTvVclText(Sender.GetNodeData(Node))^);
end;

procedure TTreeSortTypeTest.ByData(Sender: TTyCustomTreeView; Node1, Node2: PTyTreeNode;
  Column: Integer; var CompareResult: Integer);
begin
  CompareResult := PtrInt(Sender.NodeItem[Node1].Data) - PtrInt(Sender.NodeItem[Node2].Data);
end;

{ column 1 orders by the caption's length, anything else alphabetically }
procedure TTreeSortTypeTest.ByLengthInColumn1(Sender: TTyCustomTreeView; Node1,
  Node2: PTyTreeNode; Column: Integer; var CompareResult: Integer);
begin
  if Column = 1 then
    CompareResult := Length(Sender.NodeText[Node1]) - Length(Sender.NodeText[Node2])
  else
    CompareResult := CompareText(Sender.NodeText[Node1], Sender.NodeText[Node2]);
end;

function TTreeSortTypeTest.Order(AParent: PTyTreeNode): string;
var
  c: PTyTreeNode;
begin
  Result := '';
  if AParent = nil then AParent := FTree.RootNode;
  c := AParent^.FirstChild;
  while c <> nil do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + FTree.NodeText[c];
    c := c^.NextSibling;
  end;
end;

function TTreeSortTypeTest.ItemOrder: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FTree.Items.Count - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + FTree.Items[i].Text;
  end;
end;

function TTreeSortTypeTest.AddVirtual(AParent: PTyTreeNode; const AText: string): PTyTreeNode;
begin
  Result := FTree.AddChild(AParent);
  PTvVclText(FTree.GetNodeData(Result))^ := AText;   { the data comes after AddChild }
end;

procedure TTreeSortTypeTest.MakeItems;
var
  c: TTyTreeNodeItem;
begin
  FTree.Items.AddChild(nil, 'Beta');
  FTree.Items.AddChild(nil, 'Alpha');
  c := FTree.Items.AddChild(nil, 'Gamma');
  FTree.Items.AddChild(c, 'zulu');
  FTree.Items.AddChild(c, 'yankee');
end;

{ Breaks when setting SortType leaves the tree as it was, or sorts only the levels on screen
  (Gamma's children are collapsed). }
procedure TTreeSortTypeTest.TestSettingItSortsEveryLevel;
begin
  MakeItems;
  FTree.SortType := stText;
  AssertEquals('the top level', 'Alpha,Beta,Gamma', Order(nil));
  AssertEquals('a collapsed level too', 'yankee,zulu', Order(FTree.Items[2].Node));
  AssertEquals('the items follow', 'Alpha,Beta,Gamma,yankee,zulu', ItemOrder);
end;

{ Breaks when an item added later is not in its place as Items.Add* returns -- the nodes and
  the items both. }
procedure TTreeSortTypeTest.TestAnItemAddedLaterTakesItsPlace;
begin
  MakeItems;
  FTree.SortType := stText;
  FTree.Items.AddChild(nil, 'Delta');
  AssertEquals('the nodes', 'Alpha,Beta,Delta,Gamma', Order(nil));
  AssertEquals('the items', 'Alpha,Beta,Delta,Gamma,yankee,zulu', ItemOrder);
  FTree.Items.AddChild(FTree.Items[3], 'xray');
  AssertEquals('a child too', 'xray,yankee,zulu', Order(FTree.Items[3].Node));
  FTree.Items.Add(FTree.Items[0], 'Aardvark');
  AssertEquals('Add (a sibling)', 'Aardvark,Alpha,Beta,Delta,Gamma', Order(nil));
end;

{ Breaks when an item whose Text changes keeps its old place (LCL's TTreeNode.SetText). }
procedure TTreeSortTypeTest.TestARenamedItemMoves;
begin
  MakeItems;
  FTree.SortType := stText;
  FTree.Items[0].Text := 'Omega';   { was Alpha }
  AssertEquals('Beta,Gamma,Omega', Order(nil));
end;

{ Breaks when stNone sorts anything: a tree without SortType keeps the order it was given. }
procedure TTreeSortTypeTest.TestStNoneKeepsTheOrderGiven;
begin
  MakeItems;
  FTree.Items.AddChild(nil, 'Aardvark');
  AssertEquals('as added', 'Beta,Alpha,Gamma,Aardvark', Order(nil));
  FTree.SortType := stText;
  FTree.SortType := stNone;
  FTree.Items.AddChild(nil, 'Abacus');
  AssertEquals('stNone again: appended', 'Aardvark,Alpha,Beta,Gamma,Abacus', Order(nil));
end;

{ Breaks when stData sorts without OnCompareNodes (LCL does not), or does not re-sort a node
  whose Data changes. }
procedure TTreeSortTypeTest.TestStDataSortsByTheHandlerAndOnData;
begin
  FTree.Items.AddChild(nil, 'one').Data := Pointer(30);
  FTree.Items.AddChild(nil, 'two').Data := Pointer(10);
  FTree.SortType := stData;
  AssertEquals('no handler: no order', 'one,two', Order(nil));
  FTree.OnCompareNodes := @ByData;
  FTree.SortType := stNone;
  FTree.SortType := stData;
  AssertEquals('by Data', 'two,one', Order(nil));
  FTree.Items.AddChild(nil, 'three').Data := Pointer(20);
  AssertEquals('a new one by its Data', 'two,three,one', Order(nil));
  FTree.Items[0].Data := Pointer(99);   { two }
  AssertEquals('a changed Data moves it', 'three,one,two', Order(nil));
end;

{ Breaks when a virtual tree's nodes, whose captions come from data filled in after AddChild,
  are not in order once the tree is looked at -- hit-tested, painted, or at EndUpdate. }
procedure TTreeSortTypeTest.TestTheVirtualModeSortsBeforeItIsLookedAt;
var
  first: PTyTreeNode;
  top: Integer;
begin
  FTree.NodeDataSize := SizeOf(string);
  FTree.OnGetText := @DataText;
  FTree.OnFreeNode := @FreeData;
  FTree.SortType := stText;
  AddVirtual(nil, 'Kilo');
  AddVirtual(nil, 'Echo');
  first := FTree.GetNodeAtOffset(0, top);
  AssertEquals('a hit test sees the order', 'Echo', FTree.NodeText[first]);
  AddVirtual(nil, 'Bravo');
  FTree.XRender.Free;
  AssertEquals('so does a paint', 'Bravo,Echo,Kilo', Order(nil));
  FTree.BeginUpdate;
  AddVirtual(nil, 'Alpha');
  AddVirtual(nil, 'Foxtrot');
  FTree.EndUpdate;
  AssertEquals('and EndUpdate', 'Alpha,Bravo,Echo,Foxtrot,Kilo', Order(nil));
  AddVirtual(nil, 'Charlie');
  FTree.FlushPendingSorts;
  AssertEquals('and FlushPendingSorts', 'Alpha,Bravo,Charlie,Echo,Foxtrot,Kilo', Order(nil));
end;

{ Breaks when a node added to a tree the header has sorted goes where SortType's own order
  would put it instead of where the header's does. }
procedure TTreeSortTypeTest.TestTheHeadersOrderStands;
var
  c: TTyColumn;
begin
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 150;
  c := FTree.Header.Columns.Add as TTyColumn;
  c.Width := 100;
  FTree.Header.MainColumn := 0;
  FTree.Header.Options := [hoVisible, hoHeaderClickAutoSort];
  FTree.OnCompareNodes := @ByLengthInColumn1;
  FTree.Items.AddChild(nil, 'zz');
  FTree.Items.AddChild(nil, 'a');
  FTree.Items.AddChild(nil, 'yyy');
  FTree.SortType := stText;
  AssertEquals('SortType''s order (the handler, column -1)', 'a,yyy,zz', Order(nil));
  FTree.Header.SortColumn := 1;     { the header sorts by column 1: by length }
  AssertEquals('the header''s order', 'a,zz,yyy', Order(nil));
  FTree.Items.AddChild(nil, 'bbbb');
  AssertEquals('a new node in the header''s order', 'a,zz,yyy,bbbb', Order(nil));
end;

procedure TTreeSortTypeTest.CountingByText(Sender: TTyCustomTreeView; Node1, Node2: PTyTreeNode;
  Column: Integer; var CompareResult: Integer);
begin
  Inc(FCompares);
  CompareResult := CompareText(Sender.NodeText[Node1], Sender.NodeText[Node2]);
  if CompareResult = 0 then
    CompareResult := PtrInt(Sender.NodeItem[Node1].Data) - PtrInt(Sender.NodeItem[Node2].Data);
end;

{ Breaks when SortType sorts a level again for a change of an item that is not its sort key
  (an icon, a state image, a check mark, a hint): LCL and VCL sort again for the Text under
  stText / stBoth and the Data under stData / stBoth, and nothing else -- a loop over a
  thousand items' StateIndex took seconds. Counts the compares, so it does not depend on the
  machine's speed. }
procedure TTreeSortTypeTest.TestOnlyAChangedSortKeySortsAgain;
var
  i: Integer;
  it: TTyTreeNodeItem;
begin
  FTree.Images := FRed;
  FTree.StateImages := FStates;
  FTree.Options := FTree.Options + [toCheckSupport];
  FTree.Items.BeginUpdate;
  try
    for i := 0 to 39 do
      FTree.Items.AddChild(nil, Format('item %.2d', [(i * 17) mod 40]));
  finally
    FTree.Items.EndUpdate;
  end;
  FTree.OnCompareNodes := @CountingByText;
  FTree.SortType := stText;
  FCompares := 0;
  for i := 0 to FTree.Items.Count - 1 do
  begin
    it := FTree.Items[i];
    it.StateIndex := 1;
    it.ImageIndex := 0;
    it.SelectedIndex := 0;
    it.CheckType := ctCheckBox;
    it.CheckState := csChecked;
    it.Expanded := True;
    it.Hint := 'h';
  end;
  AssertEquals('no sort for a change that is not the key', 0, FCompares);
  FTree.Items[0].Text := 'zzz';
  AssertTrue('a new Text sorts again', FCompares > 0);
  AssertEquals('and the item went to its place', 'zzz', FTree.Items[FTree.Items.Count - 1].Text);
  FCompares := 0;
  FTree.Items[FTree.Items.Count - 1].StateIndex := 0;
  AssertEquals('the new Text is heard once, not again at its next change', 0, FCompares);
  FTree.Items[0].Data := Pointer(5);
  AssertEquals('under stText a new Data is not the key', 0, FCompares);
  FTree.SortType := stData;
  FCompares := 0;
  FTree.Items[1].Text := 'aaa';
  AssertEquals('under stData a new Text is not the key', 0, FCompares);
  FTree.Items[1].Data := Pointer(7);
  AssertTrue('but a new Data is', FCompares > 0);
end;

{ Breaks when a node dropped (MoveNode) among siblings SortType keeps in order stays where it
  was dropped. }
procedure TTreeSortTypeTest.TestADroppedNodeGoesToItsPlace;
begin
  MakeItems;
  FTree.SortType := stText;
  AssertTrue('the move', FTree.MoveNode(FTree.Items[0].Node, FTree.Items[2].Node, dmBelow));
  FTree.FlushPendingSorts;
  AssertEquals('back in its place', 'Alpha,Beta,Gamma', Order(nil));
  AssertTrue('a drop into another level',
    FTree.MoveNode(ItemNode('Beta'), ItemNode('Gamma'), dmOn));
  FTree.FlushPendingSorts;
  AssertEquals('sorted among its new siblings', 'Beta,yankee,zulu', Order(ItemNode('Gamma')));
end;

{ ── #416 MultiSelectStyle ──────────────────────────────────────────────────── }

procedure TTreeMultiSelectStyleTest.SelChanged(Sender: TObject);
begin
  Inc(FChanges);
end;

{ A (A1, A2), B, C -- a multi-select item tree; AExpand opens A }
procedure TTreeMultiSelectStyleTest.MakeTree(AExpand: Boolean);
var
  a: TTyTreeNodeItem;
begin
  a := FTree.Items.AddChild(nil, 'A');
  FTree.Items.AddChild(a, 'A1');
  FTree.Items.AddChild(a, 'A2');
  FTree.Items.AddChild(nil, 'B');
  FTree.Items.AddChild(nil, 'C');
  FTree.Options := FTree.Options + [toMultiSelect];
  if AExpand then FTree.Expanded[a.Node] := True;
  FTree.OnSelectionChanged := @SelChanged;
end;

function TTreeMultiSelectStyleTest.Item(const AText: string): PTyTreeNode;
var
  i: Integer;
begin
  for i := 0 to FTree.Items.Count - 1 do
    if FTree.Items[i].Text = AText then Exit(FTree.Items[i].Node);
  Result := nil;
end;

procedure TTreeMultiSelectStyleTest.Click(const AText: string; AShift: TShiftState);
var
  nd: PTyTreeNode;
  x, y: Integer;
begin
  nd := Item(AText);
  x := FirstX(hpLabel, nd) + 3;
  y := MidY(nd);
  FTree.XMouseDown(mbLeft, AShift, x, y);
  FTree.XMouseUp(mbLeft, AShift, x, y);
end;

{ the selected captions, in tree order, comma-joined -- the hidden ones too }
function TTreeMultiSelectStyleTest.Selection: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FTree.Items.Count - 1 do
    if FTree.NodeSelected[FTree.Items[i].Node] then
    begin
      if Result <> '' then Result := Result + ',';
      Result := Result + FTree.Items[i].Text;
    end;
end;

{ Breaks when the default changes what a multi-select tree has always done: Ctrl toggles,
  Shift ranges over what is on screen. }
procedure TTreeMultiSelectStyleTest.TestTheDefaultIsCtrlShiftAndOnScreen;
begin
  MakeTree(False);
  AssertTrue('the default', FTree.MultiSelectStyle = TyTreeDefaultMultiSelectStyle);
  Click('A', []);
  Click('C', [ssShift]);
  AssertEquals('a range on screen', 'A,B,C', Selection);
  Click('B', [ssCtrl]);
  AssertEquals('Ctrl takes one out', 'A,C', Selection);
end;

{ Breaks when a Ctrl+click (or Ctrl+Space) adds to the selection without msControlSelect. }
procedure TTreeMultiSelectStyleTest.TestWithoutControlSelectCtrlIsAPlainClick;
begin
  MakeTree(False);
  FTree.MultiSelectStyle := [msShiftSelect, msVisibleOnly];
  Click('B', []);
  Click('C', [ssCtrl]);
  AssertEquals('only the node clicked', 'C', Selection);
  FTree.XKeyDown(VK_SPACE, [ssCtrl]);   { the focus is on C }
  AssertEquals('Ctrl+Space does not take it out either', 'C', Selection);
end;

{ Breaks when Shift (or Ctrl+Shift, or Shift with a key) selects a range without
  msShiftSelect. }
procedure TTreeMultiSelectStyleTest.TestWithoutShiftSelectShiftIsAPlainClick;
begin
  MakeTree(False);
  FTree.MultiSelectStyle := [msControlSelect, msVisibleOnly];
  Click('A', []);
  Click('C', [ssShift]);
  AssertEquals('Shift+click: only the node clicked', 'C', Selection);
  Click('A', [ssShift, ssCtrl]);
  AssertEquals('Ctrl+Shift+click: only the node clicked', 'A', Selection);
  FTree.XKeyDown(VK_DOWN, [ssShift]);
  AssertEquals('Shift+Down: a plain move', 'B', Selection);
  FTree.XKeyDown(VK_END, [ssShift]);
  AssertEquals('Shift+End: a plain move too', 'C', Selection);
end;

{ Breaks when a Shift range leaves out a collapsed branch's nodes without msVisibleOnly, or
  takes them in with it. }
procedure TTreeMultiSelectStyleTest.TestVisibleOnlyDecidesWhetherARangeGoesIntoBranches;
begin
  MakeTree(False);
  Click('A', []);
  Click('C', [ssShift]);
  AssertEquals('msVisibleOnly: on screen', 'A,B,C', Selection);
  FTree.MultiSelectStyle := [msControlSelect, msShiftSelect];
  Click('A', []);
  Click('C', [ssShift]);
  AssertEquals('without: the collapsed branch too', 'A,A1,A2,B,C', Selection);
  FTree.XKeyDown(VK_UP, [ssShift]);
  AssertEquals('a range from the keys too', 'A,A1,A2,B', Selection);
end;

{ Breaks when msSiblingOnly lets a range keep nodes that are not the target's siblings. }
procedure TTreeMultiSelectStyleTest.TestSiblingOnlyKeepsARangeToTheTargetsSiblings;
begin
  MakeTree(True);
  FTree.MultiSelectStyle := TyTreeDefaultMultiSelectStyle + [msSiblingOnly];
  Click('A', []);
  Click('C', [ssShift]);
  AssertEquals('A1 and A2 let go', 'A,B,C', Selection);
end;

{ Breaks when msSiblingOnly lets a Ctrl+click add a node of another level alongside the
  selection instead of the selection giving way to it. }
procedure TTreeMultiSelectStyleTest.TestSiblingOnlyCtrlClickLetsTheOthersGo;
begin
  MakeTree(True);
  FTree.MultiSelectStyle := TyTreeDefaultMultiSelectStyle + [msSiblingOnly];
  Click('A1', []);
  Click('A2', [ssCtrl]);
  AssertEquals('siblings: both', 'A1,A2', Selection);
  Click('B', [ssCtrl]);
  AssertEquals('another level: it alone', 'B', Selection);
  Click('C', [ssCtrl]);
  AssertEquals('and its siblings', 'B,C', Selection);
  Click('A1', []);
  Click('C', [ssCtrl, ssShift]);
  AssertEquals('an added range: the target''s siblings', 'B,C', Selection);
  FTree.SelectAll;
  AssertEquals('SelectAll: the focused node''s siblings', 'A,B,C', Selection);
end;

{ Breaks when turning msSiblingOnly on leaves a selection across levels as it was, or
  changes it without OnSelectionChanged. }
procedure TTreeMultiSelectStyleTest.TestTurningSiblingOnlyOnTrimsTheSelection;
begin
  MakeTree(True);
  Click('A1', []);
  Click('B', [ssCtrl]);
  AssertEquals('precondition', 'A1,B', Selection);
  FChanges := 0;
  FTree.MultiSelectStyle := FTree.MultiSelectStyle + [msSiblingOnly];
  AssertEquals('the focused node''s level stays', 'B', Selection);
  AssertEquals('and the change is told', 1, FChanges);
  AssertEquals('the count follows', 1, FTree.SelectionCount);
end;

{ Breaks when a range without msVisibleOnly selects the children of a node hidden with
  NodeVisible[] (a filtered-out branch is not in the tree for the user). }
procedure TTreeMultiSelectStyleTest.TestARangeIntoBranchesLeavesHiddenNodesOut;
var
  y: TTyTreeNodeItem;
begin
  FTree.Items.AddChild(nil, 'X');
  y := FTree.Items.AddChild(nil, 'Y');
  FTree.Items.AddChild(y, 'Y1');
  FTree.Items.AddChild(y, 'Y2');
  FTree.Items.AddChild(nil, 'Z');
  FTree.Options := FTree.Options + [toMultiSelect];
  FTree.MultiSelectStyle := [msControlSelect, msShiftSelect];
  FTree.NodeVisible[ItemNode('Y')] := False;
  Click('X', []);
  Click('Z', [ssShift]);
  AssertEquals('the hidden branch is not taken in', 'X,Z', Selection);
end;

initialization
  RegisterTest(TTreeStateImageTest);
  RegisterTest(TTreeBeforeCellPaintTest);
  RegisterTest(TTreeNodeHintTest);
  RegisterTest(TTreeSaveLoadTest);
  RegisterTest(TTreeSortTypeTest);
  RegisterTest(TTreeMultiSelectStyleTest);
end.
