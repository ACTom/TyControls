unit test.listgrouppanel;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller,
  tyControls.Base, tyControls.ListGroupPanel,
  BGRABitmap, BGRABitmapTypes;
type
  { Pure layout/hit-test functions — the headless-tested core (no window handle). }
  TTyListGroupMathTest = class(TTestCase)
  private
    function Shapes(const AExpanded: array of Boolean;
      const AItemCounts: array of Integer): TTyListGroupShapes;
  published
    procedure TestAllCollapsedHeadersOnly;
    procedure TestSomeExpandedContributeItems;
    procedure TestItemRectsOnlyForExpandedGroups;
    procedure TestEmptyGroupHeaderOnly;
    procedure TestContentHeightStacks;
    procedure TestHitHeaderVsItem;
    procedure TestHitMissBelowContent;
    procedure TestFullWidthRects;
  end;

  { The control: model mutation, toggle, selection, events, scroll, hit routing. }
  TTyListGroupPanelTest = class(TTestCase)
  private
    FForm: TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTypeKeyIsPanel;
    procedure TestAddGroupsAndItems;
    procedure TestToggleFiresGroupToggleOnce;
    procedure TestSelectItemFiresItemClick;
    procedure TestSelectItemOutOfRangeClears;
    procedure TestHeaderClickToggles;
    procedure TestItemClickSelects;
    procedure TestDoubleClickFiresOnItemDblClick;
    procedure TestEveryClickOnAnItemIsAnItemClick;   // #167
    procedure TestTheSelectionFollowsItsItem;        // #167
    procedure TestEditOfHoveredRowRequestsOneRepaint;
    procedure TestNestedUpdatesDeferViewRefresh;
    procedure TestClearAndRefillInBatch;
    procedure TestSelectAfterReorderInBatch;
    procedure TestSeparatorTakesSpaceWithoutTakingClicks;
    procedure TestKeyboardSkipsSeparators;
    procedure TestHiddenRowsKeepIndicesButTakeNoSpace;
    procedure TestDisabledRowsIgnoreClicksAndActions;
    procedure TestKeyboardSkipsUnavailableRows;
    procedure TestLosingAvailabilityClearsSelectionDuringBatch;
    procedure TestDisabledStylesFollowEachVisibleRow;
    procedure TestSeparatorAlignsWithItemContent;
    procedure TestSeparatorStyleOverridesColorAndWidthIndependently;
    procedure TestSeparatorUsesThemedRuleInIconRail;
    procedure TestRailCharTakesTheFirstGlyph;
    procedure TestCollapsedGroupHasNoItemHits;
    procedure TestWheelScrollsWhenOverflow;
    procedure TestWheelNoScrollWhenFits;
    procedure TestCollapseClampsScrollOffset;
    procedure TestClearResets;
    procedure TestRenderDoesNotCrash;
    procedure TestHeaderUsesItsOwnKeyNotTheTreeHeader;
    procedure TestSelectedItemIsAnInsetRoundedPill;
    procedure TestItemIndentTokenPushesChildContentRight;
    procedure TestHitTestMatchesPaintUnderSkinHeight;
    procedure TestPanelCollapseTogglesWidthAndRestores;
    procedure TestCollapseTriggerClickToggles;
    procedure TestTriggerBandShrinksTheScrollViewport;
  end;

implementation

type
  TPanelAccess = class(TTyListGroupPanel)
  public
    InvalidationCount: Integer;
    function StyleTypeKey: string;
    procedure DoMouseDown(X, Y: Integer);
    procedure DoMouseMove(X, Y: Integer);
    procedure DoDblClick(X, Y: Integer);
    procedure CallWheel(WheelDelta: Integer);
    procedure PressKey(AKey: Word);
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Invalidate; override;
  end;

  TToggleProbe = class
  public
    Count: Integer;
    LastGroup: Integer;
    procedure Handle(Sender: TObject; AGroupIndex: Integer);
  end;

  TNotifyProbe = class
  public
    Count: Integer;
    procedure Handle(Sender: TObject);
  end;

  TItemProbe = class
  public
    Count: Integer;
    LastGroup, LastItem: Integer;
    procedure Handle(Sender: TObject; AGroupIndex, AItemIndex: Integer);
  end;

function TPanelAccess.StyleTypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

procedure TPanelAccess.DoMouseDown(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
end;

procedure TPanelAccess.DoMouseMove(X, Y: Integer);
begin
  MouseMove([], X, Y);
end;

procedure TPanelAccess.DoDblClick(X, Y: Integer);
begin
  { The second press of a double-click, as the LCL delivers it: ssDouble in Shift. }
  MouseDown(mbLeft, [ssLeft, ssDouble], X, Y);
end;

procedure TPanelAccess.CallWheel(WheelDelta: Integer);
begin
  DoMouseWheel([], WheelDelta, Point(0, 0));
end;

procedure TPanelAccess.PressKey(AKey: Word);
begin
  KeyDown(AKey, []);
end;

procedure TPanelAccess.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

procedure TPanelAccess.Invalidate;
begin
  Inc(InvalidationCount);
  inherited Invalidate;
end;

procedure TNotifyProbe.Handle(Sender: TObject);
begin
  Inc(Count);
end;

procedure TToggleProbe.Handle(Sender: TObject; AGroupIndex: Integer);
begin
  Inc(Count);
  LastGroup := AGroupIndex;
end;

procedure TItemProbe.Handle(Sender: TObject; AGroupIndex, AItemIndex: Integer);
begin
  Inc(Count);
  LastGroup := AGroupIndex;
  LastItem := AItemIndex;
end;

{ TTyListGroupMathTest }

function TTyListGroupMathTest.Shapes(const AExpanded: array of Boolean;
  const AItemCounts: array of Integer): TTyListGroupShapes;
var
  i: Integer;
begin
  SetLength(Result, Length(AExpanded));
  for i := 0 to High(AExpanded) do
  begin
    Result[i].Expanded := AExpanded[i];
    Result[i].ItemCount := AItemCounts[i];
  end;
end;

procedure TTyListGroupMathTest.TestAllCollapsedHeadersOnly;
var
  parts: TTyListGroupParts;
begin
  // 3 groups, all collapsed -> exactly 3 header parts, stacked at header height 26.
  parts := TyListGroupLayout(Shapes([False, False, False], [2, 3, 0]), 26, 24, 200);
  AssertEquals('all-collapsed -> one part per group', 3, Length(parts));
  AssertTrue('part 0 is a header', parts[0].Kind = lgpHeader);
  AssertTrue('part 1 is a header', parts[1].Kind = lgpHeader);
  AssertTrue('part 2 is a header', parts[2].Kind = lgpHeader);
  AssertEquals('header 0 top', 0, parts[0].Rect.Top);
  AssertEquals('header 0 bottom', 26, parts[0].Rect.Bottom);
  AssertEquals('header 1 top follows header 0', 26, parts[1].Rect.Top);
  AssertEquals('header 2 top', 52, parts[2].Rect.Top);
end;

procedure TTyListGroupPanelTest.TestTypeKeyIsPanel;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  AssertEquals('owns TyListGroupPanel', 'TyListGroupPanel', P.StyleTypeKey);
end;

procedure TTyListGroupMathTest.TestSomeExpandedContributeItems;
var
  parts: TTyListGroupParts;
begin
  // Group 0 collapsed (2 items hidden), group 1 expanded (3 items shown), group 2 collapsed.
  // Parts: H0, H1, I(1,0), I(1,1), I(1,2), H2 = 6.
  parts := TyListGroupLayout(Shapes([False, True, False], [2, 3, 4]), 26, 24, 200);
  AssertEquals('only expanded group contributes item rects', 6, Length(parts));
  AssertTrue('part 0 header (g0)', (parts[0].Kind = lgpHeader) and (parts[0].GroupIndex = 0));
  AssertTrue('part 1 header (g1)', (parts[1].Kind = lgpHeader) and (parts[1].GroupIndex = 1));
  AssertTrue('part 2 item g1/i0', (parts[2].Kind = lgpItem)
    and (parts[2].GroupIndex = 1) and (parts[2].ItemIndex = 0));
  AssertTrue('part 4 item g1/i2', (parts[4].Kind = lgpItem) and (parts[4].ItemIndex = 2));
  AssertTrue('part 5 header (g2)', (parts[5].Kind = lgpHeader) and (parts[5].GroupIndex = 2));
  // Geometry: H1 at y=26..52; first item at 52..76; last item 100..124; H2 at 124..150.
  AssertEquals('first item top', 52, parts[2].Rect.Top);
  AssertEquals('first item bottom', 76, parts[2].Rect.Bottom);
  AssertEquals('g2 header top after 3 items', 124, parts[5].Rect.Top);
end;

procedure TTyListGroupMathTest.TestItemRectsOnlyForExpandedGroups;
var
  parts: TTyListGroupParts;
  i, itemCount: Integer;
begin
  // Two expanded, two collapsed; only expanded groups' items should appear.
  parts := TyListGroupLayout(Shapes([True, False, True, False], [1, 5, 2, 3]), 26, 24, 200);
  itemCount := 0;
  for i := 0 to High(parts) do
    if parts[i].Kind = lgpItem then
    begin
      Inc(itemCount);
      AssertTrue('item belongs to an expanded group',
        (parts[i].GroupIndex = 0) or (parts[i].GroupIndex = 2));
    end;
  // 1 (g0) + 2 (g2) = 3 items; + 4 headers = 7 parts.
  AssertEquals('only expanded groups contribute items', 3, itemCount);
  AssertEquals('total parts', 7, Length(parts));
end;

procedure TTyListGroupMathTest.TestEmptyGroupHeaderOnly;
var
  parts: TTyListGroupParts;
begin
  // An EXPANDED but EMPTY group contributes only its header (no item rects).
  parts := TyListGroupLayout(Shapes([True], [0]), 26, 24, 200);
  AssertEquals('empty expanded group -> header only', 1, Length(parts));
  AssertTrue('the single part is the header', parts[0].Kind = lgpHeader);
end;

procedure TTyListGroupMathTest.TestContentHeightStacks;
var
  parts: TTyListGroupParts;
begin
  // 2 headers (26 each) + 3 items (24 each) from the expanded group 0.
  parts := TyListGroupLayout(Shapes([True, False], [3, 9]), 26, 24, 200);
  // H0 26 + 3*24 72 + H1 26 = 124.
  AssertEquals('content height = bottom of last part', 124, TyListGroupContentHeight(parts));
  AssertEquals('no groups -> content height 0', 0,
    TyListGroupContentHeight(TyListGroupLayout(Shapes([], []), 26, 24, 200)));
end;

procedure TTyListGroupMathTest.TestHitHeaderVsItem;
var
  parts: TTyListGroupParts;
  h: TTyListGroupHit;
begin
  // g0 expanded with 2 items: H0 0..26, I0 26..50, I1 50..74, then H1 74..100.
  parts := TyListGroupLayout(Shapes([True, False], [2, 4]), 26, 24, 200);
  // Hit inside the header band.
  h := TyListGroupHitTest(parts, Point(40, 10));
  AssertTrue('header hit', h.Hit);
  AssertTrue('header kind', h.Kind = lgpHeader);
  AssertEquals('header group 0', 0, h.GroupIndex);
  AssertEquals('header itemindex -1', -1, h.ItemIndex);
  // Hit inside the first item row (y in 26..50).
  h := TyListGroupHitTest(parts, Point(40, 30));
  AssertTrue('item hit', h.Hit);
  AssertTrue('item kind', h.Kind = lgpItem);
  AssertEquals('item group 0', 0, h.GroupIndex);
  AssertEquals('item index 0', 0, h.ItemIndex);
  // Hit inside the second item row (y in 50..74).
  h := TyListGroupHitTest(parts, Point(40, 60));
  AssertTrue('second item hit', h.Hit);
  AssertEquals('item index 1', 1, h.ItemIndex);
  // Hit the second group's header (y in 74..100).
  h := TyListGroupHitTest(parts, Point(40, 80));
  AssertTrue('g1 header hit', h.Hit and (h.Kind = lgpHeader));
  AssertEquals('g1 header group 1', 1, h.GroupIndex);
end;

procedure TTyListGroupMathTest.TestHitMissBelowContent;
var
  parts: TTyListGroupParts;
  h: TTyListGroupHit;
begin
  parts := TyListGroupLayout(Shapes([False, False], [2, 2]), 26, 24, 200);
  // Content ends at y=52; a point below it misses everything.
  h := TyListGroupHitTest(parts, Point(40, 200));
  AssertFalse('miss below content', h.Hit);
  AssertEquals('miss group -1', -1, h.GroupIndex);
  AssertEquals('miss item -1', -1, h.ItemIndex);
end;

procedure TTyListGroupMathTest.TestFullWidthRects;
var
  parts: TTyListGroupParts;
begin
  parts := TyListGroupLayout(Shapes([True], [1]), 26, 24, 180);
  AssertEquals('header spans full width left', 0, parts[0].Rect.Left);
  AssertEquals('header spans full width right', 180, parts[0].Rect.Right);
  AssertEquals('item spans full width right', 180, parts[1].Rect.Right);
end;

{ TTyListGroupPanelTest }

procedure TTyListGroupPanelTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TTyListGroupPanelTest.TearDown;
begin
  FForm.Free;
end;

procedure TTyListGroupPanelTest.TestAddGroupsAndItems;
var
  P: TTyListGroupPanel;
  g0, g1: Integer;
begin
  P := TTyListGroupPanel.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  g0 := P.AddGroup('Contacts');
  g1 := P.AddGroup('Tasks');
  AssertEquals('first group index 0', 0, g0);
  AssertEquals('second group index 1', 1, g1);
  AssertEquals('group count 2', 2, P.GroupCount);
  AssertEquals('add item returns 0', 0, P.AddItem(g0, 'Alice'));
  AssertEquals('add item returns 1', 1, P.AddItem(g0, 'Bob', 7));
  AssertEquals('g0 item count', 2, P.ItemCount(g0));
  AssertEquals('g1 item count 0', 0, P.ItemCount(g1));
  AssertEquals('item caption', 'Bob', P.ItemCaption(g0, 1));
  AssertEquals('item image index', 7, P.ItemImageIndex(g0, 1));
  AssertEquals('group caption', 'Tasks', P.GroupCaption[g1]);
  // Out-of-range item add is rejected.
  AssertEquals('add to bad group -1', -1, P.AddItem(99, 'x'));
end;

procedure TTyListGroupPanelTest.TestToggleFiresGroupToggleOnce;
var
  P: TTyListGroupPanel;
  Probe: TToggleProbe;
begin
  P := TTyListGroupPanel.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.AddGroup('G0');
  P.AddGroup('G1');
  Probe := TToggleProbe.Create;
  try
    P.OnGroupToggle := @Probe.Handle;
    AssertFalse('starts collapsed', P.Expanded[0]);
    P.ToggleGroup(0);
    AssertTrue('now expanded', P.Expanded[0]);
    AssertEquals('toggle fired once', 1, Probe.Count);
    AssertEquals('toggle group index', 0, Probe.LastGroup);
    // Setting the same value again should NOT fire.
    P.Expanded[0] := True;
    AssertEquals('no fire when unchanged', 1, Probe.Count);
    P.ToggleGroup(0);
    AssertFalse('collapsed again', P.Expanded[0]);
    AssertEquals('toggle fired twice', 2, Probe.Count);
  finally
    Probe.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestSelectItemFiresItemClick;
var
  P: TTyListGroupPanel;
  Probe: TItemProbe;
begin
  P := TTyListGroupPanel.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.AddGroup('G0');
  P.AddItem(0, 'a'); P.AddItem(0, 'b');
  Probe := TItemProbe.Create;
  try
    P.OnItemClick := @Probe.Handle;
    P.SelectItem(0, 1);
    AssertEquals('selected group', 0, P.SelectedGroup);
    AssertEquals('selected item', 1, P.SelectedItem);
    AssertEquals('itemclick fired once', 1, Probe.Count);
    AssertEquals('itemclick group', 0, Probe.LastGroup);
    AssertEquals('itemclick item', 1, Probe.LastItem);
    // Re-selecting the same item does not fire.
    P.SelectItem(0, 1);
    AssertEquals('no re-fire on same selection', 1, Probe.Count);
    P.SelectItem(0, 0);
    AssertEquals('fires on a new selection', 2, Probe.Count);
  finally
    Probe.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestSelectItemOutOfRangeClears;
var
  P: TTyListGroupPanel;
begin
  P := TTyListGroupPanel.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.AddGroup('G0');
  P.AddItem(0, 'a');
  P.SelectItem(0, 0);
  AssertEquals('selected 0', 0, P.SelectedItem);
  P.SelectItem(0, 99);   // bad item -> clears
  AssertEquals('bad item clears group', -1, P.SelectedGroup);
  AssertEquals('bad item clears item', -1, P.SelectedItem);
end;

procedure TTyListGroupPanelTest.TestHeaderClickToggles;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 300);
  P.AddGroup('G0');
  P.AddItem(0, 'x');
  AssertFalse('collapsed initially', P.Expanded[0]);
  // Header band is y in [0..26); click at y=10 toggles it.
  P.DoMouseDown(40, 10);
  AssertTrue('header click expanded the group', P.Expanded[0]);
  P.DoMouseDown(40, 10);
  AssertFalse('second header click collapsed it', P.Expanded[0]);
end;

procedure TTyListGroupPanelTest.TestItemClickSelects;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 300);
  P.AddGroup('G0');
  P.AddItem(0, 'x'); P.AddItem(0, 'y');
  P.Expanded[0] := True;
  // Layout: header 0..26, item0 26..50, item1 50..74. Click item1 at y=60.
  P.DoMouseDown(40, 60);
  AssertEquals('clicked item group', 0, P.SelectedGroup);
  AssertEquals('clicked item index 1', 1, P.SelectedItem);
end;

procedure TTyListGroupPanelTest.TestDoubleClickFiresOnItemDblClick;
var
  P: TPanelAccess;
  probe: TItemProbe;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 300);
  P.AddGroup('G0');
  P.AddItem(0, 'x'); P.AddItem(0, 'y');
  P.Expanded[0] := True;
  probe := TItemProbe.Create;
  try
    P.OnItemDblClick := @probe.Handle;
    // Layout: header 0..26, item0 26..50, item1 50..74.
    P.DoMouseDown(40, 60);                  // the pair's first press: select only
    AssertEquals('the first press is a plain click', 0, probe.Count);
    P.DoDblClick(40, 60);                   // the second press arrives with ssDouble
    AssertEquals('one double-click fired', 1, probe.Count);
    AssertEquals('at its group', 0, probe.LastGroup);
    AssertEquals('at its item', 1, probe.LastItem);
    // A header double-press stays a toggle affair -- never an item event.
    P.DoDblClick(40, 10);
    AssertEquals('headers do not fire it', 1, probe.Count);
  finally
    P.OnItemDblClick := nil;
    probe.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestRailCharTakesTheFirstGlyph;
begin
  { The collapsed rail's fallback cell for icon-less rows: the caption's first
    GLYPH -- walking UTF-8 wrong here clips a CJK caption to a mojibake byte. }
  AssertEquals('ASCII', 'N', TyListGroupRailChar('Nav'));
  AssertEquals('CJK takes the whole first ideograph', '设', TyListGroupRailChar('设置中心'));
  AssertEquals('2-byte scripts too', 'ä', TyListGroupRailChar('äpfel'));
  AssertEquals('empty stays empty', '', TyListGroupRailChar(''));
end;

procedure TTyListGroupPanelTest.TestCollapsedGroupHasNoItemHits;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 300);
  P.AddGroup('G0');
  P.AddItem(0, 'x');
  P.AddGroup('G1');
  // G0 collapsed: only headers exist. H0 0..26, H1 26..52. y=40 hits H1, not an item.
  P.DoMouseDown(40, 40);
  AssertTrue('clicking below a collapsed group hit its neighbour header (toggled G1)',
    P.Expanded[1]);
  AssertEquals('no item got selected', -1, P.SelectedItem);
end;

procedure TTyListGroupPanelTest.TestWheelScrollsWhenOverflow;
var
  P: TPanelAccess;
  i: Integer;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 100);   // small viewport
  P.AddGroup('G0');
  for i := 0 to 19 do P.AddItem(0, 'item ' + IntToStr(i));
  P.Expanded[0] := True;         // content = 26 + 20*24 = 506 >> 100 -> overflow
  AssertEquals('starts unscrolled', 0, P.ScrollOffset);
  P.CallWheel(-120);             // wheel down -> offset increases
  AssertTrue('wheel down scrolls', P.ScrollOffset > 0);
  P.CallWheel(120);              // wheel back up
  AssertEquals('wheel up returns to top', 0, P.ScrollOffset);
end;

procedure TTyListGroupPanelTest.TestWheelNoScrollWhenFits;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 300);   // tall viewport
  P.AddGroup('G0');
  P.AddItem(0, 'x'); P.AddItem(0, 'y');
  P.Expanded[0] := True;         // content 26 + 2*24 = 74 < 300 -> fits
  P.CallWheel(-120);
  AssertEquals('no scroll when content fits', 0, P.ScrollOffset);
end;

procedure TTyListGroupPanelTest.TestCollapseClampsScrollOffset;
var
  P: TPanelAccess;
  i: Integer;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 100);
  P.AddGroup('G0');
  for i := 0 to 19 do P.AddItem(0, 'item ' + IntToStr(i));
  P.Expanded[0] := True;
  P.CallWheel(-120);
  P.CallWheel(-120);
  P.CallWheel(-120);
  AssertTrue('scrolled down before collapse', P.ScrollOffset > 0);
  // Collapsing removes all the items -> content now fits -> offset must clamp back to 0.
  P.Expanded[0] := False;
  AssertEquals('collapse re-clamps the scroll offset to 0', 0, P.ScrollOffset);
end;

procedure TTyListGroupPanelTest.TestClearResets;
var
  P: TTyListGroupPanel;
begin
  P := TTyListGroupPanel.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.AddGroup('G0');
  P.AddItem(0, 'x');
  P.SelectItem(0, 0);
  P.Clear;
  AssertEquals('cleared group count', 0, P.GroupCount);
  AssertEquals('cleared selection group', -1, P.SelectedGroup);
  AssertEquals('cleared selection item', -1, P.SelectedItem);
  AssertEquals('cleared scroll', 0, P.ScrollOffset);
end;

procedure TTyListGroupPanelTest.TestRenderDoesNotCrash;
var
  P: TPanelAccess;
  Bmp: TBitmap;
begin
  // Smoke test: a themed render with an expanded group + a selection must not raise.
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 160);
  P.AddGroup('Contacts');
  P.AddItem(0, 'Alice'); P.AddItem(0, 'Bob');
  P.AddGroup('Tasks');
  P.Expanded[0] := True;
  P.SelectItem(0, 1);
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(200, 160);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 200, 160), 96);
    AssertTrue('render produced a bitmap', (Bmp.Width = 200) and (Bmp.Height = 160));
  finally
    Bmp.Free;
  end;
end;

{ The group header must resolve TyListGroupHeader, NOT the shared TyTreeHeaderSection — that
  sharing is what made the sider un-restyleable (the key is also TreeView/ListView's column
  header). Prove it by giving ONLY TyListGroupHeader a distinctive fill and checking the header
  band takes it while TyTreeHeaderSection is left at something else. }
procedure TTyListGroupPanelTest.TestHeaderUsesItsOwnKeyNotTheTreeHeader;
var
  Ctl: TTyStyleController;
  P: TPanelAccess;
  Bmp: TBitmap;
  RR: TBGRABitmap;
  found: Boolean;
  x, y: Integer;
  px: TBGRAPixel;
begin
  Ctl := TTyStyleController.Create(nil);
  Bmp := TBitmap.Create;
  try
    // TyTreeHeaderSection is RED here; the sider's own key is GREEN. A green header band proves
    // the control reads its own key, not the tree's. (Open the group so the header is selected.)
    Ctl.LoadThemeCss(
      'TyPanel { background: #FFFFFF; }'
      + 'TyTreeHeaderSection { background: #FF0000; }'
      + 'TyListGroupHeader { background: #10B981; color: #FFFFFF; }'
      + 'TyListGroupHeader:selected { background: #10B981; color: #FFFFFF; }');
    P := TPanelAccess.Create(FForm);
    P.Parent := FForm; P.Controller := Ctl; P.Font.PixelsPerInch := 96;
    P.SetBounds(0, 0, 200, 200);
    P.AddGroup('Group');
    Bmp.PixelFormat := pf32bit; Bmp.SetSize(200, 200);
    Bmp.Canvas.Brush.Color := clWhite; Bmp.Canvas.FillRect(0, 0, 200, 200);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 200, 200), 96);
    RR := TBGRABitmap.Create(Bmp);
    try
      found := False;
      for y := 2 to 24 do
        for x := 4 to 196 do
        begin
          px := RR.GetPixel(x, y);
          if (px.green > 120) and (px.green > px.red + 30) and (px.green > px.blue + 30) then
            found := True;
        end;
      AssertTrue('the header band takes TyListGroupHeader (green), not TyTreeHeaderSection (red)',
        found);
      AssertFalse('and there is no red -> the tree key is NOT what it drew',
        RR.GetPixel(100, 12).red > 200);
    finally RR.Free; end;
  finally Bmp.Free; Ctl.Free; end;
end;

{ A selected item is a SOFT INSET pill, not a full-bleed bar. Prove the fill does NOT reach the
  row's left/right edges: the pill is inset by --listgroup-item-inset. }
procedure TTyListGroupPanelTest.TestSelectedItemIsAnInsetRoundedPill;
var
  Ctl: TTyStyleController;
  P: TPanelAccess;
  Bmp: TBitmap;
  RR: TBGRABitmap;
  itemMidY, x: Integer;
  edgeFilled, midFilled: Boolean;
  px: TBGRAPixel;
begin
  Ctl := TTyStyleController.Create(nil);
  Bmp := TBitmap.Create;
  try
    Ctl.LoadThemeCss(
      ':root { --listgroup-item-inset: 8px; --listgroup-header-height: 26; --listgroup-item-height: 24; }'
      + 'TyPanel { background: #FFFFFF; }'
      + 'TyListGroupItem { color: #111111; }'
      + 'TyListGroupItem:active { background: #10B981; color: #FFFFFF; }');
    P := TPanelAccess.Create(FForm);
    P.Parent := FForm; P.Controller := Ctl; P.Font.PixelsPerInch := 96;
    P.SetBounds(0, 0, 200, 200);
    P.AddGroup('G'); P.AddItem(0, 'Item'); P.Expanded[0] := True;
    P.SelectItem(0, 0);
    Bmp.PixelFormat := pf32bit; Bmp.SetSize(200, 200);
    Bmp.Canvas.Brush.Color := clWhite; Bmp.Canvas.FillRect(0, 0, 200, 200);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, 200, 200), 96);
    RR := TBGRABitmap.Create(Bmp);
    try
      // The item row is the second band (header 26 + a bit). Scan its middle row.
      itemMidY := 26 + 12;
      // A pixel deep in the row (x=100) should be green (the pill); a pixel at the very left
      // edge (x=1, inside the frame border but left of the 8px inset) should NOT be.
      midFilled := False; edgeFilled := False;
      px := RR.GetPixel(100, itemMidY);
      midFilled := (px.green > 120) and (px.green > px.red + 30);
      px := RR.GetPixel(2, itemMidY);
      edgeFilled := (px.green > 120) and (px.green > px.red + 30);
      AssertTrue('the selected pill is filled in the middle', midFilled);
      AssertFalse('...but inset from the row edge (a pill, not a full-bleed bar)', edgeFilled);
    finally RR.Free; end;
  finally Bmp.Free; Ctl.Free; end;
end;

{ The child hierarchy indent is theme-driven (--listgroup-item-indent). Guard that a bigger
  indent actually pushes the item's caption ink further right — the user reported children
  were not indented enough, and this is the token that fixes it. Compares two indents with the
  SAME text/font, so it isolates the indent from absolute glyph metrics. }
function LeftmostInkX(RR: TBGRABitmap; y0, y1: Integer): Integer;
var x, y: Integer; px: TBGRAPixel;
begin
  Result := RR.Width;   // none
  for y := y0 to y1 do
    for x := 0 to RR.Width - 1 do
    begin
      px := RR.GetPixel(x, y);
      // dark ink on the white panel (caption is #111111 here)
      if (px.red < 100) and (px.green < 100) and (px.blue < 100) then
      begin
        if x < Result then Result := x;
        Break;
      end;
    end;
end;

procedure TTyListGroupPanelTest.TestItemIndentTokenPushesChildContentRight;

  function ItemInkLeft(AIndent: Integer): Integer;
  var Ctl: TTyStyleController; P: TPanelAccess; Bmp: TBitmap; RR: TBGRABitmap;
  begin
    Ctl := TTyStyleController.Create(nil);
    Bmp := TBitmap.Create;
    try
      Ctl.LoadThemeCss(Format(
        ':root { --listgroup-item-indent: %d; --listgroup-header-height: 26; --listgroup-item-height: 24; }'
        + 'TyPanel { background: #FFFFFF; }'
        + 'TyListGroupItem { color: #111111; font-size: 12px; }', [AIndent]));
      P := TPanelAccess.Create(FForm);
      P.Parent := FForm; P.Controller := Ctl; P.Font.PixelsPerInch := 96;
      P.SetBounds(0, 0, 200, 200);
      P.AddGroup('G'); P.AddItem(0, 'Item'); P.Expanded[0] := True;
      Bmp.PixelFormat := pf32bit; Bmp.SetSize(200, 200);
      Bmp.Canvas.Brush.Color := clWhite; Bmp.Canvas.FillRect(0, 0, 200, 200);
      P.RenderTo(Bmp.Canvas, Rect(0, 0, 200, 200), 96);
      RR := TBGRABitmap.Create(Bmp);
      try
        Result := LeftmostInkX(RR, 28, 48);   // the item band (below the 26px header)
      finally RR.Free; end;
    finally Bmp.Free; Ctl.Free; end;
  end;

var small, big: Integer;
begin
  small := ItemInkLeft(4);
  big := ItemInkLeft(40);
  AssertTrue('both drew the caption', (small < 200) and (big < 200));
  AssertTrue(Format('a bigger indent pushes the child caption right (indent 4 -> x%d, 40 -> x%d)',
    [small, big]), big > small + 20);
end;

{ Hit-testing MUST use the same band heights as the paint. Under a skin that retunes
  --listgroup-item-height, the paint lays 40px rows while hit-testing used to keep the 24px
  property default, so a click landed on a DIFFERENT row than the one drawn — and the error grew
  one row per row downward (user: "鼠标越往下偏差越大"). Click the CENTRE of the row as PAINTED
  and assert that exact item responds. }
procedure TTyListGroupPanelTest.TestHitTestMatchesPaintUnderSkinHeight;
var
  Ctl: TTyStyleController;
  P: TPanelAccess;
begin
  Ctl := TTyStyleController.Create(nil);
  try
    // A skin whose rows are much taller than the control's 26/24 property defaults.
    Ctl.LoadThemeCss(':root { --listgroup-header-height: 36; --listgroup-item-height: 40; }'
      + 'TyPanel { background: #FFFFFF; border-width: 0px; }');
    P := TPanelAccess.Create(FForm);
    P.Parent := FForm; P.Controller := Ctl; P.Font.PixelsPerInch := 96;
    P.SetBounds(0, 0, 200, 400);
    P.AddGroup('G');
    P.AddItem(0, 'a'); P.AddItem(0, 'b'); P.AddItem(0, 'c'); P.AddItem(0, 'd');
    P.Expanded[0] := True;
    // PAINT: header 0..36; item i at 36 + i*40 .. +40. item[2] centre = 36 + 2*40 + 20 = 136.
    P.DoMouseDown(40, 136);
    AssertEquals('the clicked row IS item 2 (not a lower row from a 24px mis-map)',
      2, P.SelectedItem);
    // ...and the deepest item, where the old accumulation was worst.
    P.DoMouseDown(40, 36 + 3*40 + 20);   // item[3] centre = 176
    AssertEquals('the deepest row still lands right', 3, P.SelectedItem);
  finally
    P.Free; Ctl.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestPanelCollapseTogglesWidthAndRestores;
// The sider-level collapse (QQ-group request): Collapsed narrows the whole panel to the
// icon rail (the --listgroup-collapsed-width token, 48 logical px by default) and expands
// back to the width it had; OnCollapsedChange fires once per real change.
var
  P: TTyListGroupPanel;
  NP: TNotifyProbe;
begin
  NP := TNotifyProbe.Create;
  try
    P := TTyListGroupPanel.Create(FForm);
    P.Parent := FForm;
    P.Font.PixelsPerInch := 96;
    P.SetBounds(0, 0, 220, 300);
    P.OnCollapsedChange := @NP.Handle;

    P.Collapsed := True;
    AssertEquals('collapsed to the rail width', 48, P.Width);
    AssertEquals('change fired once', 1, NP.Count);

    P.Collapsed := True;
    AssertEquals('a no-op assignment does not fire', 1, NP.Count);

    P.Collapsed := False;
    AssertEquals('the expanded width is restored', 220, P.Width);
    AssertEquals('the expand fired too', 2, NP.Count);
  finally
    NP.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestCollapseTriggerClickToggles;
// The bottom trigger band: a click inside it flips Collapsed both ways; a click above it
// keeps behaving as a row click.
var
  A: TPanelAccess;
begin
  A := TPanelAccess.Create(FForm);
  A.Parent := FForm;
  A.Font.PixelsPerInch := 96;
  A.SetBounds(0, 0, 220, 200);
  A.ShowCollapseTrigger := True;
  A.AddGroup('G');
  A.AddItem(0, 'One');

  A.DoMouseDown(110, 200 - 8);           // inside the 28px trigger band
  AssertTrue('the trigger collapses', A.Collapsed);
  A.DoMouseDown(A.Width div 2, 200 - 8); // the band spans the rail too
  AssertFalse('the trigger expands back', A.Collapsed);
end;

procedure TTyListGroupPanelTest.TestTriggerBandShrinksTheScrollViewport;
// The viewport rule (the scroll-geometry lesson): rows never paint under the trigger
// band, so the scroll range must grow by exactly the band's height when it is shown --
// otherwise the last row hides behind the band and can never scroll fully into view.
var
  A, B: TPanelAccess;
  g, i, n: Integer;
begin
  A := TPanelAccess.Create(FForm);
  B := TPanelAccess.Create(FForm);
  A.Parent := FForm;  B.Parent := FForm;
  A.Font.PixelsPerInch := 96;  B.Font.PixelsPerInch := 96;
  A.SetBounds(0, 0, 200, 100);
  B.SetBounds(220, 0, 200, 100);
  B.ShowCollapseTrigger := True;
  for g := 0 to 4 do
  begin
    A.AddGroup('G' + IntToStr(g));  B.AddGroup('G' + IntToStr(g));
    for i := 0 to 3 do
    begin
      A.AddItem(g, 'Item');  B.AddItem(g, 'Item');
    end;
  end;
  for n := 1 to 60 do
  begin
    A.CallWheel(-120);  B.CallWheel(-120);   // clamp both to their max offsets
  end;
  AssertTrue('fixture: the content overflows', A.ScrollOffset > 0);
  AssertEquals('the trigger band comes off the scroll viewport',
    28, B.ScrollOffset - A.ScrollOffset);
end;

procedure TTyListGroupPanelTest.TestEveryClickOnAnItemIsAnItemClick;
var
  P: TPanelAccess;
  probe: TItemProbe;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 300);
  P.AddGroup('G0');
  P.AddItem(0, 'x'); P.AddItem(0, 'y');
  P.Expanded[0] := True;
  probe := TItemProbe.Create;
  try
    P.OnItemClick := @probe.Handle;
    // Layout: header 0..26, item0 26..50, item1 50..74.
    P.DoMouseDown(40, 60);
    AssertEquals('setup: a click', 1, probe.Count);
    P.DoMouseDown(40, 60);
    AssertEquals('a click on the selected item is one too', 2, probe.Count);
    P.DoDblClick(40, 60);
    AssertEquals('the second press of a double-click is not', 2, probe.Count);
  finally
    P.OnItemClick := nil;
    probe.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestTheSelectionFollowsItsItem;
var
  P: TTyListGroupPanel;
  g: TTyListGroup;
begin
  P := TTyListGroupPanel.Create(FForm);
  P.Parent := FForm;
  P.AddGroup('G0');
  P.AddItem(0, 'x');
  P.AddGroup('G1');
  P.AddItem(1, 'z');
  P.SelectItem(1, 0);
  g := TTyListGroup(P.Groups.Insert(0));
  g.Caption := 'New';
  AssertEquals('a group put in above moves the selection with its item', 2, P.SelectedGroup);
  AssertEquals('item', 0, P.SelectedItem);
  TTyListGroupItem(P.Groups[2].Items.Insert(0)).Caption := 'w';
  AssertEquals('so does an item put in above it', 1, P.SelectedItem);
  AssertEquals('it is still z', 'z', P.ItemCaption(P.SelectedGroup, P.SelectedItem));
  P.Groups[2].Items[1].Free;
  AssertEquals('gone, nothing is selected', -1, P.SelectedGroup);
end;

procedure TTyListGroupPanelTest.TestEditOfHoveredRowRequestsOneRepaint;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.HeaderHeight := 26;
  P.ItemHeight := 24;
  P.Groups.Add.Items.Add.Caption := 'Before';
  P.DoMouseMove(20, 38);
  P.InvalidationCount := 0;

  P.Groups[0].Items[0].Caption := 'After';

  AssertEquals('the model edit and hover reset share one repaint', 1, P.InvalidationCount);
end;

procedure TTyListGroupPanelTest.TestNestedUpdatesDeferViewRefresh;
var
  P: TPanelAccess;
  toggle: TToggleProbe;
  item: TItemProbe;
  i, oldOffset: Integer;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.SetBounds(0, 0, 200, 100);
  P.AddGroup('G');
  for i := 0 to 9 do P.AddItem(0, IntToStr(i));
  P.Expanded[0] := True;
  P.CallWheel(-120);
  oldOffset := P.ScrollOffset;
  AssertTrue('the viewport starts scrolled', oldOffset > 0);
  P.InvalidationCount := 0;
  toggle := TToggleProbe.Create;
  item := TItemProbe.Create;
  try
    P.OnGroupToggle := @toggle.Handle;
    P.OnItemClick := @item.Handle;
    P.BeginUpdate;
    try
      P.BeginUpdate;
      try
        P.Expanded[0] := False;
        AssertEquals('append index is available inside a batch', 10, P.AddItem(0, 'last'));
        P.Groups[0].Items[0].Caption := 'edited';
        P.SelectItem(0, 10);
      finally
        P.EndUpdate;
      end;
      AssertEquals('expansion callback stays synchronous', 1, toggle.Count);
      AssertEquals('selection callback stays synchronous', 1, item.Count);
      AssertEquals('the inner EndUpdate does not clamp', oldOffset, P.ScrollOffset);
      AssertEquals('the inner EndUpdate does not repaint', 0, P.InvalidationCount);
    finally
      P.EndUpdate;
    end;
    AssertEquals('content was clamped to the final viewport', 0, P.ScrollOffset);
    AssertEquals('the outer EndUpdate requested one repaint', 1, P.InvalidationCount);
    AssertEquals('the final model is visible', 'edited', P.ItemCaption(0, 0));
  finally
    P.OnGroupToggle := nil;
    P.OnItemClick := nil;
    item.Free;
    toggle.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestClearAndRefillInBatch;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Groups.Add.Items.Add.Caption := 'before';
  P.SelectItem(0, 0);
  P.InvalidationCount := 0;
  P.BeginUpdate;
  try
    P.Clear;
    AssertEquals('the first group append starts again at index zero', 0, P.AddGroup('G'));
    P.Groups[0].Items.Add.Caption := 'after';
    AssertEquals('a new item at the old index inherits no selection', -1, P.SelectedItem);
    AssertEquals('Clear and refill wait for EndUpdate', 0, P.InvalidationCount);
  finally
    P.EndUpdate;
  end;
  AssertEquals('one repaint for clearing and refilling', 1, P.InvalidationCount);
end;

procedure TTyListGroupPanelTest.TestSelectAfterReorderInBatch;
var
  P: TPanelAccess;
  item: TItemProbe;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Groups.Add.Items.Add.Caption := 'A';
  P.Groups[0].Items.Add.Caption := 'B';
  P.SelectItem(0, 0);
  item := TItemProbe.Create;
  try
    P.OnItemClick := @item.Handle;
    P.BeginUpdate;
    try
      P.Groups[0].Items[1].Index := 0;
      P.SelectItem(0, 0);
      AssertEquals('a different item at the old index fires OnItemClick', 1, item.Count);
      AssertEquals('the callback receives the current index', 0, item.LastItem);
      P.Groups[0].Items[0].Index := 1;
      P.SelectItem(0, 1);
      AssertEquals('the same item at a new index is still selected', 1, item.Count);
    finally
      P.EndUpdate;
    end;
    AssertEquals('selection follows B through the reorder', 'B',
      P.ItemCaption(P.SelectedGroup, P.SelectedItem));
  finally
    P.OnItemClick := nil;
    item.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestSeparatorTakesSpaceWithoutTakingClicks;
var
  P: TPanelAccess;
  Ctl: TTyStyleController;
  click, dblClick: TItemProbe;
begin
  P := TPanelAccess.Create(FForm);
  Ctl := TTyStyleController.Create(nil);
  click := TItemProbe.Create;
  dblClick := TItemProbe.Create;
  try
    Ctl.LoadThemeCss(':root { --listgroup-separator-height: 8; }'
      + 'TyListGroupPanel { border-width: 0px; }');
    P.Parent := FForm;
    P.Controller := Ctl;
    P.Font.PixelsPerInch := 96;
    P.SetBounds(0, 0, 200, 60);
    P.HeaderHeight := 20;
    P.ItemHeight := 20;
    P.Groups.Add.Items.Add.Caption := 'one';
    P.Groups[0].Items.Add.Kind := lgikSeparator;
    P.Groups[0].Items.Add.Caption := 'two';
    P.SelectItem(0, 0);
    P.OnItemClick := @click.Handle;
    P.OnItemDblClick := @dblClick.Handle;

    P.DoMouseDown(20, 44);
    P.DoDblClick(20, 44);
    P.SelectItem(0, 1);
    AssertEquals('the separator cannot replace the current selection', 0, P.SelectedItem);
    AssertEquals('no separator click event', 0, click.Count);
    AssertEquals('no separator double-click event', 0, dblClick.Count);

    P.CallWheel(-120);
    AssertEquals('the separator adds eight pixels to the scrollable height', 8, P.ScrollOffset);
    P.DoMouseDown(20, 51);
    AssertEquals('a row after a separator keeps its model index', 2, P.SelectedItem);
    AssertEquals('the normal row still fires', 1, click.Count);
    AssertEquals('the event uses the same model index', 2, click.LastItem);
  finally
    P.Free;
    dblClick.Free;
    click.Free;
    Ctl.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestKeyboardSkipsSeparators;
var
  P: TPanelAccess;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Groups.Add.Items.Add.Kind := lgikSeparator;
  P.Groups[0].Items.Add.Caption := 'first';
  P.Groups[0].Items.Add.Kind := lgikSeparator;
  P.Groups[0].Items.Add.Caption := 'last';
  P.Groups[0].Items.Add.Kind := lgikSeparator;

  P.PressKey(VK_HOME);
  P.PressKey(VK_RIGHT);
  AssertEquals('Right skips a leading separator', 1, P.SelectedItem);
  P.PressKey(VK_DOWN);
  AssertEquals('Down skips a middle separator', 3, P.SelectedItem);
  P.PressKey(VK_UP);
  AssertEquals('Up skips a middle separator', 1, P.SelectedItem);
  P.PressKey(VK_END);
  AssertEquals('End skips a trailing separator', 3, P.SelectedItem);
  P.PressKey(VK_LEFT);
  P.PressKey(VK_RIGHT);
  AssertEquals('Left reaches the group header across separators', 1, P.SelectedItem);
end;

procedure TTyListGroupPanelTest.TestHiddenRowsKeepIndicesButTakeNoSpace;
var
  P: TPanelAccess;
  G: TTyListGroup;
  click: TItemProbe;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.HeaderHeight := 20;
  P.ItemHeight := 20;
  P.SetBounds(0, 0, 180, 50);
  P.Groups.Add.Items.Add.Caption := 'A';
  G := P.Groups.Add;
  G.Items.Add.Caption := 'B';
  G.Items.Add.Kind := lgikSeparator;
  G.Items.Add.Caption := 'C';
  P.CallWheel(-120);
  AssertTrue('start scrolled', P.ScrollOffset > 0);
  P.Groups[0].Visible := False;
  G.Items[0].Visible := False;
  G.Items[1].Visible := False;
  AssertEquals('only the second header and C remain', 0, P.ScrollOffset);
  AssertEquals(2, P.GroupCount);
  AssertEquals(3, P.ItemCount(1));
  click := TItemProbe.Create;
  try
    P.OnItemClick := @click.Handle;
    P.DoMouseDown(10, 31);
    AssertEquals('event uses original group index', 1, click.LastGroup);
    AssertEquals('event uses original item index', 2, click.LastItem);
    P.SelectItem(0, 0);
    P.SelectItem(1, 0);
    AssertEquals('hidden rows cannot replace C', 1, click.Count);
    AssertEquals(2, P.SelectedItem);
    G.Visible := False;
    P.DoMouseDown(10, 31);
    P.PressKey(VK_HOME);
    AssertEquals('all hidden', -1, P.SelectedGroup);
    G.Visible := True;
    AssertTrue('expansion survives hiding', G.Expanded);
    AssertFalse('item stays hidden', G.Items[0].Visible);
  finally
    click.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestDisabledRowsIgnoreClicksAndActions;
var
  P: TPanelAccess;
  clicks: TItemProbe;
  toggles: TToggleProbe;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Font.PixelsPerInch := 96;
  P.HeaderHeight := 20;
  P.ItemHeight := 20;
  P.Groups.Add.Items.Add.Enabled := False;
  P.Groups[0].Items.Add.Caption := 'Active';
  P.Groups.Add.Items.Add.Caption := 'Inherited';
  P.Groups[1].Enabled := False;
  P.SelectItem(0, 1);
  clicks := TItemProbe.Create;
  toggles := TToggleProbe.Create;
  try
    P.OnItemClick := @clicks.Handle;
    P.OnItemDblClick := @clicks.Handle;
    P.OnGroupToggle := @toggles.Handle;
    P.DoMouseDown(10, 30);
    P.DoDblClick(10, 30);
    P.DoMouseDown(10, 70);
    P.DoDblClick(10, 90);
    P.ToggleGroup(1);
    P.SelectItem(1, 0);
    P.SelectItem(0, 0);
    AssertEquals(0, toggles.Count);
    AssertEquals(0, clicks.Count);
    AssertEquals(1, P.SelectedItem);
    AssertTrue(P.Groups[1].Items[0].Enabled);
    P.Groups[1].Enabled := True;
    P.DoMouseDown(10, 90);
    AssertEquals('disabled rows kept their height', 1, clicks.Count);
    AssertEquals(1, clicks.LastGroup);
  finally
    toggles.Free;
    clicks.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestKeyboardSkipsUnavailableRows;
var
  P: TPanelAccess;
  G: TTyListGroup;
begin
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Groups.Add.Enabled := False;
  G := P.Groups.Add;
  G.Items.Add.Enabled := False;
  G.Items.Add.Visible := False;
  G.Items.Add.Caption := 'first';
  G.Items.Add.Enabled := False;
  G.Items.Add.Caption := 'last';
  P.Groups.Add.Items.Add.Caption := 'disabled group';
  P.Groups[2].Enabled := False;
  P.PressKey(VK_HOME);
  P.PressKey(VK_RIGHT);
  AssertEquals(1, P.SelectedGroup);
  AssertEquals(2, P.SelectedItem);
  P.PressKey(VK_DOWN);
  AssertEquals(4, P.SelectedItem);
  P.PressKey(VK_UP);
  AssertEquals(2, P.SelectedItem);
  P.PressKey(VK_END);
  AssertEquals(1, P.SelectedGroup);
  AssertEquals(4, P.SelectedItem);
  G.Enabled := False;
  P.PressKey(VK_HOME);
  P.PressKey(VK_UP);
  P.PressKey(VK_END);
  P.PressKey(VK_DOWN);
  P.PressKey(VK_SPACE);
  AssertTrue('no interactive header to toggle', G.Expanded);
  AssertEquals(-1, P.SelectedGroup);
end;

procedure TTyListGroupPanelTest.TestLosingAvailabilityClearsSelectionDuringBatch;
var
  P: TPanelAccess;
  G: TTyListGroup;
  item: TTyListGroupItem;
  clicks: TItemProbe;
begin
  P := TPanelAccess.Create(FForm);
  G := P.Groups.Add;
  item := G.Items.Add;
  G.Items.Add.Caption := 'other';
  P.SelectItem(0, 0);
  clicks := TItemProbe.Create;
  try
    P.OnItemClick := @clicks.Handle;
    P.InvalidationCount := 0;
    P.BeginUpdate;
    try
      item.Index := 1;
      G.Items[0].Enabled := False;
      AssertEquals('an unrelated change keeps the selected ID', 1, P.SelectedItem);
      item.Visible := False;
      item.Visible := True;
      AssertEquals('showing a row does not reselect it', -1, P.SelectedItem);
      P.SelectItem(0, 1);
      G.Enabled := False;
      G.Enabled := True;
      AssertEquals(-1, P.SelectedGroup);
      P.SelectItem(0, 1);
      item.Assign(G.Items[0]);
      AssertEquals(-1, P.SelectedItem);
      AssertEquals('only explicit selections fired', 2, clicks.Count);
      AssertEquals(0, P.InvalidationCount);
    finally
      P.EndUpdate;
    end;
    AssertEquals(1, P.InvalidationCount);
  finally
    clicks.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestDisabledStylesFollowEachVisibleRow;
var
  P: TPanelAccess;
  Ctl: TTyStyleController;
  G: TTyListGroup;
  Bmp: TBitmap;

  procedure CheckRows;
  var
    x: Integer;
  begin
    x := P.Width div 2;
    Bmp.SetSize(P.Width, 120);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, P.Width, 120), 96);
    AssertEquals('no rule above first visible group', clBlue, ColorToRGB(Bmp.Canvas.Pixels[x, 0]));
    AssertEquals('inherited disabled item', clRed, ColorToRGB(Bmp.Canvas.Pixels[x, 30]));
    AssertEquals('inherited disabled separator', clBlue, ColorToRGB(Bmp.Canvas.Pixels[x, 44]));
    AssertEquals('enabled separator', clRed, ColorToRGB(Bmp.Canvas.Pixels[x, 72]));
    AssertEquals('individually disabled item', clRed, ColorToRGB(Bmp.Canvas.Pixels[x, 86]));
  end;
begin
  Ctl := TTyStyleController.Create(FForm);
  Ctl.LoadThemeCss(':root { --listgroup-separator-height: 8; }'
    + 'TyListGroupPanel { background: #FFFFFF; border-width: 0px; }'
    + 'TyListGroupHeader:disabled { background: #0000FF; }'
    + 'TyListGroupItem:disabled { background: #FF0000; }'
    + 'TyListGroupSeparator { border-color: #FF0000; }'
    + 'TyListGroupSeparator:disabled { border-color: #0000FF; }');
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Controller := Ctl;
  P.Font.PixelsPerInch := 96;
  P.HeaderHeight := 20;
  P.ItemHeight := 20;
  P.Groups.Add.Visible := False;
  G := P.Groups.Add;
  G.Enabled := False;
  G.Items.Add;
  G.Items.Add.Kind := lgikSeparator;
  G := P.Groups.Add;
  G.Items.Add.Kind := lgikSeparator;
  G.Items.Add.Enabled := False;
  Bmp := TBitmap.Create;
  try
    P.DoMouseMove(20, 30);
    CheckRows;
    P.Collapsed := True;
    CheckRows;
  finally
    Bmp.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestSeparatorAlignsWithItemContent;
var
  P: TPanelAccess;
  Ctl: TTyStyleController;
  Bmp: TBitmap;

  procedure CheckRule(APPI, Y, L, R: Integer);
  begin
    P.RenderTo(Bmp.Canvas, Rect(0, 0, Bmp.Width, Bmp.Height), APPI);
    AssertEquals('clear before the item content', clWhite, ColorToRGB(Bmp.Canvas.Pixels[L-1, Y]));
    AssertEquals('starts at the icon or text slot', clRed, ColorToRGB(Bmp.Canvas.Pixels[L, Y]));
    AssertEquals('ends at the content edge', clRed, ColorToRGB(Bmp.Canvas.Pixels[R-1, Y]));
    AssertEquals('clear in the trailing padding', clWhite, ColorToRGB(Bmp.Canvas.Pixels[R, Y]));
  end;
begin
  Ctl := TTyStyleController.Create(FForm);
  Ctl.LoadThemeCss(':root { --listgroup-header-height: 20; --listgroup-item-height: 24;'
    + ' --listgroup-separator-height: 8; --listgroup-item-inset: 4; --listgroup-item-indent: 18; }'
    + 'TyListGroupPanel { background: #FFFFFF; border-width: 0px; }'
    + 'TyListGroupItem.nav { padding: 0px 10px 0px 8px; }'
    + 'TyToolSeparator { border-color: #FF0000; }');
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Controller := Ctl;
  P.StyleClass := 'nav';
  P.Groups.Add.Items.Add.Caption := 'One';
  P.Groups[0].Items.Add.Kind := lgikSeparator;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(200, 100);
    // Leading inset + padding + child indent. The trailing edge has no indent.
    CheckRule(96, 48, 30, 186);
    CheckRule(144, 72, 45, 179);
    P.StyleOverride := '--listgroup-item-indent: 8px; --listgroup-item-inset: 2px;';
    CheckRule(96, 48, 18, 188);
    CheckRule(144, 72, 27, 182);
    P.StyleOverride := '';
    CheckRule(96, 48, 30, 186);
  finally
    Bmp.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestSeparatorStyleOverridesColorAndWidthIndependently;
var
  P: TPanelAccess;
  Ctl: TTyStyleController;
  Bmp: TBitmap;

  procedure CheckRule(const Css: string; Ink: TColor; FirstY, LastY: Integer);
  var
    Y: Integer;
    Expected: TColor;
  begin
    Ctl.LoadThemeCss(':root { --listgroup-separator-height: 8; }'
      + 'TyListGroupPanel { background: #FFFFFF; border-width: 0px; }'
      + 'TyToolSeparator.nav { border: 7px solid #FF0000; }' + Css);
    P.RenderTo(Bmp.Canvas, Rect(0, 0, Bmp.Width, Bmp.Height), 144);
    // At 144 PPI the 8px separator occupies rows 30..41 below the 20px header.
    for Y := 30 to 42 do
    begin
      if (Y >= FirstY) and (Y <= LastY) then Expected := Ink else Expected := clWhite;
      AssertEquals(Format('%s, row %d', [Css, Y]), Expected,
        ColorToRGB(Bmp.Canvas.Pixels[Bmp.Width div 2, Y]));
    end;
  end;

begin
  Ctl := TTyStyleController.Create(FForm);
  P := TPanelAccess.Create(FForm);
  P.Parent := FForm;
  P.Controller := Ctl;
  P.StyleClass := 'nav';
  P.HeaderHeight := 20;
  P.Groups.Add.Items.Add.Kind := lgikSeparator;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(200, 80);
    CheckRule('', clRed, 36, 36);
    CheckRule('TyListGroupSeparator { border-color: #0000FF; }', clBlue, 36, 36);
    CheckRule('TyListGroupSeparator { border-width: 2px; }', clRed, 35, 37);
    CheckRule('TyListGroupSeparator.nav { border: 20px solid #0000FF; }', clBlue, 30, 41);
    CheckRule('TyListGroupSeparator { border-width: 0; }', clWhite, 30, 41);
    CheckRule('TyListGroupSeparator { border-color: transparent; }', clWhite, 30, 41);
    CheckRule('TyListGroupSeparator { border-style: none; }', clWhite, 30, 41);
    P.Enabled := False;
    CheckRule('TyListGroupSeparator.nav:disabled { border: 2px solid #0000FF; }',
      clBlue, 35, 37);
  finally
    Bmp.Free;
  end;
end;

procedure TTyListGroupPanelTest.TestSeparatorUsesThemedRuleInIconRail;
var
  P: TPanelAccess;
  Ctl: TTyStyleController;
  bmp: TBitmap;
  ink: TColor;
begin
  P := TPanelAccess.Create(FForm);
  Ctl := TTyStyleController.Create(nil);
  bmp := TBitmap.Create;
  try
    Ctl.LoadThemeCss(':root { --listgroup-separator-height: 8; --listgroup-icon-size: 20; }'
      + 'TyListGroupPanel { background: #FFFFFF; border-width: 0px; }'
      + 'TyToolSeparator { background: #0000FF; border-color: #D00000; }');
    P.Parent := FForm;
    P.Controller := Ctl;
    P.Font.PixelsPerInch := 96;
    P.HeaderHeight := 20;
    P.Groups.Add.Items.Add.Kind := lgikSeparator;
    P.Collapsed := True;
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(72, 96);
    P.RenderTo(bmp.Canvas, Rect(0, 0, 72, 96), 144);
    // Read the rendered canvas directly. On GTK the bitmap copy can be stale.
    ink := RGBToColor($D0, 0, 0);
    AssertEquals('centered in the band', ink, ColorToRGB(bmp.Canvas.Pixels[36, 36]));
    AssertEquals('clear above the rule', clWhite, ColorToRGB(bmp.Canvas.Pixels[36, 34]));
    // A 20px icon at 144 PPI occupies columns 21..50 of this 72px rail.
    AssertEquals('before slot', clWhite, ColorToRGB(bmp.Canvas.Pixels[20, 36]));
    AssertEquals('slot start', ink, ColorToRGB(bmp.Canvas.Pixels[21, 36]));
    AssertEquals('slot end', ink, ColorToRGB(bmp.Canvas.Pixels[50, 36]));
    AssertEquals('after slot', clWhite, ColorToRGB(bmp.Canvas.Pixels[51, 36]));
  finally
    bmp.Free;
    P.Free;
    Ctl.Free;
  end;
end;

initialization
  RegisterTest(TTyListGroupMathTest);
  RegisterTest(TTyListGroupPanelTest);
end.
