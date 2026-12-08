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
  tyControls.ImageCollection, tyControls.IconFont;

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

{ Breaks when, below the last node, the hint is not the tree's, or is not asked again when
  the pointer moves (onto a node with a hint of its own). }
procedure TTreeNodeHintTest.TestOffTheNodesTheTreesOwnHint;
var
  t: string;
  r: TRect;
begin
  FTree.Hint := 'the tree';
  FTree.Items.AddChild(nil, 'Alpha').Hint := 'about Alpha';
  AskHint(10, 150, t, r);
  AssertEquals('the tree''s own', 'the tree', t);
  AssertTrue('asked again as the pointer moves', EqualRect(Rect(10, 150, 11, 151), r));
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

initialization
  RegisterTest(TTreeStateImageTest);
  RegisterTest(TTreeBeforeCellPaintTest);
  RegisterTest(TTreeNodeHintTest);
end.
