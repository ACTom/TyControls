unit test.tabstrip.vcl;
{ The tab strip's VCL-replacement batch (TTabView, TTabControl): tab widths and wrapped
  captions (#430), owner-drawn tabs (#429), the new-tab and all-tabs buttons (#431), a tab
  set's multi-selection (#432), and the empty part of a strip in a title bar handing the
  press to the bar (#433).

  The strips here are the two published ones, TTyTabSet and TTyPageControl, with their
  protected doors opened by a thin subclass: what a form gets is what is tested. }
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, TypInfo, Controls, Forms, Graphics, LCLType, LMessages, Menus, StdCtrls,
  BGRABitmap, BGRABitmapTypes, ComCtrls,
  fpcunit, testregistry,
  ExtCtrls,
  tyControls.Types, tyControls.Controller, tyControls.Painter, tyControls.Panel, tyControls.Menu,
  tyControls.ImageCollection, tyControls.StrConsts,
  tyControls.TabStrip, tyControls.PageControl, tyControls.TabSheet, tyControls.TabSet,
  tyControls.Form;
type
  { TTyTabSet with its paint, mouse and keys reachable, and its tabs menu recorded instead of
    popped up. }
  TVclTabSet = class(TTyTabSet)
  protected
    procedure PopupTabsMenu(AMenu: TPopupMenu; const AScreenPt: TPoint); override;
  public
    MenuShown: Integer;
    MenuPt: TPoint;
    MenuItems: string;           // 'Caption*|Caption|' -- '*' marks the checked one
    LastMenu: TPopupMenu;
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Press(const APt: TPoint; AShift: TShiftState = []; ABtn: TMouseButton = mbLeft);
    procedure Release(const APt: TPoint; AShift: TShiftState = []; ABtn: TMouseButton = mbLeft);
    procedure MoveTo(const APt: TPoint; AShift: TShiftState = []);
    procedure Leave;
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure DoubleClick;
    procedure ClickEvent;
    function  Band: Integer;
    procedure Reorder(AFrom, ATo: Integer);
  end;

  TVclPager = class(TTyPageControl)
  protected
    procedure PopupTabsMenu(AMenu: TPopupMenu; const AScreenPt: TPoint); override;
  public
    MenuShown: Integer;
    MenuItems: string;
    LastMenu: TPopupMenu;
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function  Band: Integer;
    procedure Press(const APt: TPoint; AShift: TShiftState = []);
    procedure Release(const APt: TPoint; AShift: TShiftState = []);
  end;

  { A TTyForm whose chrome engine a test can read. }
  TVclBarForm = class(TTyForm)
  public
    function Dragging: Boolean;
    function Maximized: Boolean;
  end;

  { Counts what the mouse events of a control were told. }
  TMouseLog = class
  public
    Downs, Moves, Ups, Clicks, DblClicks: Integer;
    LastX, LastY: Integer;
    CaptureOnDoubleClick: TControl;
    procedure Down(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure Move(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure Up(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure Clicked(Sender: TObject);
    procedure DblClicked(Sender: TObject);
  end;

  { OnInitTab / OnSelectionChange recorder. }
  TTabEventLog = class
  public
    Inits: Integer;
    InitIndex: Integer;
    NewCaption: string;
    SelChanges, UserChanges: Integer;
    procedure InitTab(Sender: TObject; AIndex: Integer);
    procedure SelChange(Sender: TObject; User: Boolean);
  end;

  { Answers OnGetTabState with a width for one caption. }
  TWidthProbe = class
  public
    Caption: string;
    Width: Integer;
    procedure Handle(Sender: TObject; AIndex: Integer; var AState: TTyTabState);
  end;

  { Records the owner-draw calls and paints what Mode says. }
  TDrawMode = (dmNothing, dmFillBig, dmDefault, dmFillContent);
  TDrawProbe = class
  public
    Mode: TDrawMode;
    KeepDefault: Boolean;          // OnDrawTabContent's DefaultDraw
    Calls, ContentCalls: Integer;
    Indexes: string;               // '0,1,2,'
    Rects: array of TRect;
    States: array of TTyTabDrawState;
    procedure DrawTab(Sender: TObject; ACanvas: TCanvas; AIndex: Integer; ARect: TRect;
      AState: TTyTabDrawState);
    procedure DrawContent(Sender: TObject; ACanvas: TCanvas; AIndex: Integer; ARect: TRect;
      AState: TTyTabDrawState; var DefaultDraw: Boolean);
  end;

  { #430 }
  TTabWidthTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FSet: TVclTabSet;
    FProbe: TWidthProbe;
    procedure Build(const ACss: string = '');
    function  W(AIndex: Integer): Integer;
    function  H(AIndex: Integer): Integer;
    function  Shot: TBGRABitmap;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TabWidthMakesEveryTabThatWide;
    procedure TabWidthZeroOrMinusOneIsTheCaptionsOwnWidth;
    procedure TheWidthPropertiesAreViewsOfTheirTokens;
    procedure AThemeTokenSizesTheTabsAndThePropertySaysTheThemes;
    procedure TabMaxWidthCapsOnlyACaptionThatIsLonger;
    procedure TabMinWidthFloorsAShortCaptionAndZeroDropsTheFloor;
    procedure AFloorAboveTheCapWins;
    procedure ATabsOwnWidthBeatsTabWidthAndIsNeitherFlooredNorCapped;
    procedure APageTabWidthSizesItsTabAndStreams;
    procedure ASqueezedCaptionKeepsItsPadding;
    procedure WrapBreaksASqueezedCaptionAndGrowsTheBand;
    procedure WrapLeavesACaptionThatFitsOnOneLine;
    procedure WrapOnASideBandGrowsOnlyThatTab;
    procedure WrapMovesThePagesDown;
    procedure WrapWithNoBandMakesNoBand;
    procedure AnAuthorsLineBreakWrapsOnlyWithTabWordWrap;
    procedure AnAutoSizeStripAsksForTheWrappedBand;
  end;

  { #429 }
  TTabOwnerDrawTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FSet: TVclTabSet;
    FProbe: TDrawProbe;
    procedure Build(AClosable: Boolean = False);
    function  Shot: TBGRABitmap;
    function  CountColor(bmp: TBGRABitmap; const R: TRect; AColor: TBGRAPixel;
      ATol: Integer = 6): Integer;
    function  DarkIn(bmp: TBGRABitmap; const R: TRect): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure OnDrawTabIsAskedForEveryTabWithItsRectAndState;
    procedure OnDrawTabIsNotAskedForAHiddenTab;
    procedure OnDrawTabReplacesTheWholeTab;
    procedure TheHandlerIsClippedToItsTab;
    procedure DefaultDrawTabPaintsTheTabTheStripPaints;
    procedure OnDrawTabContentKeepsTheBackgroundAndTheSlot;
    procedure OnDrawTabContentGetsTheContentRect;
    procedure DefaultDrawTrueDrawsTheCaptionOverTheHandler;
    procedure OnDrawTabWinsOverOnDrawTabContent;
    procedure TheStatesFollowThePointerTheButtonAndTheStrip;
  end;

  { #431 }
  TTabButtonsTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FSet: TVclTabSet;
    FLog: TTabEventLog;
    procedure Build(ACount: Integer = 3);
    function  Shot: TBGRABitmap;
    function  InkIn(bmp: TBGRABitmap; const R: TRect): Integer;
    procedure ClickAt(const APt: TPoint);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TheButtonsSitAtTheTrailingEnd;
    procedure TheButtonsMirrorAndGoDownASideBand;
    procedure TheTabsFoldOrScrollBeforeTheButtons;
    procedure TheButtonsAreNotTabs;
    procedure TheAddButtonAddsATabThroughOnInitTab;
    procedure AReleaseOffTheAddButtonAddsNothing;
    procedure NewTabOnAPageControlAddsAPage;
    procedure TheMenuButtonListsTheVisibleTabsAndPicksOne;
    procedure AClickThatClosesTheMenuDoesNotReopenIt;
    procedure TheKeysReachTheButtons;
    procedure TheButtonsAreDrawnAndLightUnderThePointer;
    procedure NoBandNoButtons;
  end;

  { #432 }
  TTabMultiSelectTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FSet: TVclTabSet;
    FLog: TTabEventLog;
    procedure Build(const ACss: string = '');
    procedure ClickTab(AIndex: Integer; AShift: TShiftState = []);
    function  Sel: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure CtrlClickAddsAndRemovesAndKeepsTheCurrentTab;
    procedure APlainClickLeavesTheClickedTabAlone;
    procedure CtrlClickOnTheCurrentTabKeepsIt;
    procedure WithoutMultiSelectCtrlClickIsAPlainClick;
    procedure TheSelectionFollowsItsTabs;
    procedure TheSelectionFromCode;
    procedure OnSelectionChangeSaysWhoAndNotForTheCurrentTabAlone;
    procedure TurningMultiSelectOffClearsTheSelection;
    procedure ASelectedTabIsDrawnWithTheSelectionLook;
  end;

  { An object that counts its own end. }
  TCountedObject = class
  public
    Counter: PInteger;
    destructor Destroy; override;
  end;

  { The tab set's tabs as a design-time collection, with Tabs a view of it; the strip-end
    buttons' tooltips. }
  TTabItemsTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FSet: TVclTabSet;
    FFreed: Integer;
    FChanges: Integer;
    procedure Build;
    procedure Changed(Sender: TObject);
    function  Caps: string;
    function  Counted: TCountedObject;
    function  AskHint(const APt: TPoint; out ARect: TRect): string;
    function  Streamed(ASet: TTyTabSet): string;
  protected
    procedure TearDown; override;
  published
    procedure TheItemsAreTheTabsAndTabsIsTheirView;
    procedure AnAssignKeepsTheItemsWhoseCaptionsStay;
    procedure TheSelectionFollowsItsItem;
    procedure TheItemsCarryWhatTheStripDrawsPerTab;
    procedure HidingTheCurrentItemMovesTheSelection;
    procedure OnGetTabStateStillHasTheLastWord;
    procedure OwnsObjectsFreesATabsObjectWhenItGoes;
    procedure SortReordersTheItems;
    procedure ReplacingTabsFreesOwnedObjectsThatLeave;
    procedure AStreamAndCommaTextReleaseOwnedObjects;
    procedure AStringsUpdateExposesLiveItems;
    procedure BatchedEditsCoalesceSelectionChanges;
    procedure SortedFindUsesTheLiveItems;
    procedure CollectionExchangeCarriesTheSelection;
    procedure SelectAllAndSelCountSkipHiddenTabs;
    procedure AFormStoresTheItemsAndNotTheStrings;
    procedure AFormWrittenWithTabsStringsStillLoads;
    procedure InheritedCaptionTabsCanResetPerTabSettings;
    procedure ALinkedControlIsForgottenWhenItGoes;
    procedure TheStripEndButtonsHaveTooltips;
  end;

  { #433 }
  TTabTitleBarHandOffTest = class(TTestCase)
  private
    FForm: TVclBarForm;
    FBar: TTyTitleBar;
    FSet: TVclTabSet;
    FBarLog, FSetLog: TMouseLog;
    procedure Build(AInPanel: Boolean = False);
    function  Empty: TPoint;
    function  OnBar(const P: TPoint): TPoint;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure AnEmptyPressIsTheTitleBarsAndDragsTheWindow;
    procedure TheMovesAndTheReleaseFollowThePress;
    procedure ADoubleClickOnTheEmptyPartMaximizes;
    {$IFDEF LCLWin32}
    procedure TheResizeCursorFollowsTheEmptyTopEdge;
    procedure HandOffThroughLCLMouseMessages;
    {$ENDIF}
    procedure APressOnATabStaysWithTheStrip;
    procedure TheButtonsAndTheBandBelowTheTabs;
    procedure ThroughAPanelToo;
    procedure OffATitleBarNothingChanges;
    procedure TheSwitchTurnsItOff;
    procedure TheDefaults;
  end;

implementation

const
  { Square, borderless tabs on a white strip, in one ground colour no other part has. }
  VclCss =
    'TyTabControl  { background: #FFFFFF; border-width: 0px; border-radius: 0px; }' +
    'TyPageControl { background: #FFFFFF; border-width: 0px; border-radius: 0px; }' +
    'TyTabSet      { background: #FFFFFF; border-width: 0px; border-radius: 0px; }' +
    'TyTabSheet    { background: #FFFFFF; border-width: 0px; border-radius: 0px; }' +
    'TyTab         { background: #C8C8FF; color: #101010; font-size: 12px; ' +
                    'border-width: 0px; border-radius: 0px; }' +
    'TyTabClose    { background: #FFFFFF; border-radius: 0px; }';
  TabGround: TBGRAPixel = (blue: $FF; green: $C8; red: $C8; alpha: $FF);
  Lime: TBGRAPixel = (blue: 0; green: $FF; red: 0; alpha: $FF);
  { The built-in metrics at 96 PPI. }
  Pad = 12;
  CloseSize = 14;
  CloseGap = 6;
  CloseMargin = 6;

function RW(const R: TRect): Integer; begin Result := R.Right - R.Left; end;
function RH(const R: TRect): Integer; begin Result := R.Bottom - R.Top; end;

{ TVclTabSet }

procedure TVclTabSet.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

procedure TVclTabSet.Press(const APt: TPoint; AShift: TShiftState; ABtn: TMouseButton);
begin
  MouseDown(ABtn, AShift, APt.X, APt.Y);
end;

procedure TVclTabSet.Release(const APt: TPoint; AShift: TShiftState; ABtn: TMouseButton);
begin
  MouseUp(ABtn, AShift, APt.X, APt.Y);
end;

procedure TVclTabSet.MoveTo(const APt: TPoint; AShift: TShiftState);
begin
  MouseMove(AShift, APt.X, APt.Y);
end;

procedure TVclTabSet.Leave;
begin
  MouseLeave;
end;

procedure TVclTabSet.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

procedure TVclTabSet.DoubleClick;
begin
  DblClick;
end;

procedure TVclTabSet.ClickEvent;
begin
  Click;
end;

function TVclTabSet.Band: Integer;
begin
  Result := BandThicknessPx;
end;

procedure TVclTabSet.Reorder(AFrom, ATo: Integer);
begin
  DoReorderTabs(AFrom, ATo);   // what a drag does, step by step
end;

{ TVclPager }

procedure TVclPager.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

function TVclPager.Band: Integer;
begin
  Result := BandThicknessPx;
end;

function MenuText(AMenu: TPopupMenu): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to AMenu.Items.Count - 1 do
  begin
    Result := Result + AMenu.Items[i].Caption;
    if AMenu.Items[i].Checked then Result := Result + '*';
    Result := Result + '|';
  end;
end;

procedure TVclTabSet.PopupTabsMenu(AMenu: TPopupMenu; const AScreenPt: TPoint);
begin
  Inc(MenuShown);
  MenuPt := AScreenPt;
  LastMenu := AMenu;
  MenuItems := MenuText(AMenu);
end;

procedure TVclPager.PopupTabsMenu(AMenu: TPopupMenu; const AScreenPt: TPoint);
begin
  Inc(MenuShown);
  LastMenu := AMenu;
  MenuItems := MenuText(AMenu);
end;

procedure TVclPager.Press(const APt: TPoint; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift, APt.X, APt.Y);
end;

procedure TVclPager.Release(const APt: TPoint; AShift: TShiftState);
begin
  MouseUp(mbLeft, AShift, APt.X, APt.Y);
end;

function TVclBarForm.Dragging: Boolean;
begin
  Result := FEngine.Dragging;
end;

function TVclBarForm.Maximized: Boolean;
begin
  Result := FEngine.Maximized;
end;

procedure TMouseLog.Down(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  Inc(Downs);
  LastX := X;
  LastY := Y;
end;

procedure TMouseLog.Move(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  Inc(Moves);
  LastX := X;
  LastY := Y;
end;

procedure TMouseLog.Up(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  Inc(Ups);
  LastX := X;
  LastY := Y;
end;

procedure TMouseLog.Clicked(Sender: TObject);
begin
  Inc(Clicks);
end;

procedure TMouseLog.DblClicked(Sender: TObject);
begin
  Inc(DblClicks);
  CaptureOnDoubleClick := GetCaptureControl;
end;

procedure TTabEventLog.InitTab(Sender: TObject; AIndex: Integer);
begin
  Inc(Inits);
  InitIndex := AIndex;
  if NewCaption <> '' then
  begin
    if Sender is TTyTabSet then
      TTyTabSet(Sender).Tabs[AIndex] := NewCaption
    else if Sender is TTyPageControl then
      TTyPageControl(Sender).Pages[AIndex].Caption := NewCaption;
  end;
end;

procedure TTabEventLog.SelChange(Sender: TObject; User: Boolean);
begin
  Inc(SelChanges);
  if User then Inc(UserChanges);
end;

{ TWidthProbe }

procedure TWidthProbe.Handle(Sender: TObject; AIndex: Integer; var AState: TTyTabState);
begin
  if (Sender as TTyCustomTabStrip).TabCaption(AIndex) = Caption then
    AState.Width := Width;
end;

{ TDrawProbe }

procedure TDrawProbe.DrawTab(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
  ARect: TRect; AState: TTyTabDrawState);
var
  R: TRect;
begin
  Inc(Calls);
  Indexes := Indexes + IntToStr(AIndex) + ',';
  SetLength(Rects, Length(Rects) + 1);
  Rects[High(Rects)] := ARect;
  SetLength(States, Length(States) + 1);
  States[High(States)] := AState;
  case Mode of
    dmFillBig:
      begin
        R := ARect;
        InflateRect(R, 40, 40);
        ACanvas.Brush.Style := bsSolid;
        ACanvas.Brush.Color := clLime;
        ACanvas.FillRect(R);
      end;
    dmDefault:
      (Sender as TTyCustomTabStrip).DefaultDrawTab(ACanvas, AIndex, ARect, AState);
  end;
end;

procedure TDrawProbe.DrawContent(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
  ARect: TRect; AState: TTyTabDrawState; var DefaultDraw: Boolean);
var
  R: TRect;
begin
  Inc(ContentCalls);
  Indexes := Indexes + IntToStr(AIndex) + ',';
  SetLength(Rects, Length(Rects) + 1);
  Rects[High(Rects)] := ARect;
  DefaultDraw := KeepDefault;
  if Mode in [dmFillContent, dmFillBig] then
  begin
    R := ARect;
    if Mode = dmFillBig then InflateRect(R, 40, 40);
    ACanvas.Brush.Style := bsSolid;
    ACanvas.Brush.Color := clLime;
    ACanvas.FillRect(R);
  end;
end;

{ TTabWidthTest }

procedure TTabWidthTest.SetUp;
begin
  FProbe := TWidthProbe.Create;
end;

procedure TTabWidthTest.TearDown;
begin
  FreeAndNil(FForm);
  FSet := nil;
  FCtl := nil;
  FreeAndNil(FProbe);
end;

procedure TTabWidthTest.Build(const ACss: string);
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 900, 400);
  FCtl := TTyStyleController.Create(FForm);
  FCtl.LoadThemeCss(VclCss + ACss);
  FSet := TVclTabSet.Create(FForm);
  FSet.Parent := FForm;
  FSet.Controller := FCtl;
  FSet.Font.PixelsPerInch := 96;
  FSet.TabHeight := 28;
  FSet.SetBounds(0, 0, 860, 160);
  FSet.Tabs.Add('A');
  FSet.Tabs.Add('A much longer caption');
  FSet.Tabs.Add('B');
  FSet.TabIndex := 0;
end;

function TTabWidthTest.W(AIndex: Integer): Integer;
begin
  Result := RW(FSet.TabRect(AIndex));
end;

function TTabWidthTest.H(AIndex: Integer): Integer;
begin
  Result := RH(FSet.TabRect(AIndex));
end;

function TTabWidthTest.Shot: TBGRABitmap;
var
  host: TBitmap;
begin
  host := TBitmap.Create;
  try
    host.PixelFormat := pf32bit;
    host.SetSize(FSet.Width, FSet.Height);
    host.Canvas.Brush.Color := clWhite;
    host.Canvas.FillRect(0, 0, FSet.Width, FSet.Height);
    FSet.Render(host.Canvas, Rect(0, 0, FSet.Width, FSet.Height), 96);
    Result := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
end;

procedure TTabWidthTest.TabWidthMakesEveryTabThatWide;
var
  i: Integer;
begin
  Build;
  FSet.TabWidth := 100;
  for i := 0 to 2 do
    CheckEquals(100, W(i), 'tab ' + IntToStr(i) + ' is TabWidth wide');
  { a slot is part of the width, not added to it }
  FSet.TabsClosable := True;
  for i := 0 to 2 do
    CheckEquals(100, W(i), 'closable tab ' + IntToStr(i) + ' is TabWidth wide');
  { and the tabs are laid end to end at that width }
  CheckEquals(FSet.TabRect(0).Right, FSet.TabRect(1).Left, 'no gap between tabs');
end;

procedure TTabWidthTest.TabWidthZeroOrMinusOneIsTheCaptionsOwnWidth;
var
  n0, n1: Integer;
begin
  Build;
  n0 := W(0);
  n1 := W(1);
  Check(n1 > n0 + 40, 'the long caption is much wider');
  FSet.TabWidth := 100;
  FSet.TabWidth := 0;
  CheckEquals(n0, W(0), '0: as wide as the caption needs');
  CheckEquals(n1, W(1), '0: as wide as the caption needs (long)');
  FSet.TabWidth := -1;
  CheckEquals(n0, W(0), '-1: the theme''s, which is the caption''s own width');
  CheckEquals(n1, W(1), '-1: the theme''s (long)');
end;

procedure TTabWidthTest.TheWidthPropertiesAreViewsOfTheirTokens;
begin
  Build;
  CheckEquals(-1, FSet.TabWidth, 'nothing declared: the theme''s');
  CheckEquals(-1, FSet.TabMinWidth, 'nothing declared: the theme''s (min)');
  CheckEquals(-1, FSet.TabMaxWidth, 'nothing declared: the theme''s (max)');
  FSet.TabWidth := 100;
  Check(Pos('--tab-width: 100px', FSet.StyleOverride) > 0,
    'TabWidth writes its token: ' + FSet.StyleOverride);
  FSet.TabMinWidth := 0;
  Check(Pos('--tab-min-width: 0px', FSet.StyleOverride) > 0,
    'TabMinWidth writes its token: ' + FSet.StyleOverride);
  FSet.TabMaxWidth := 150;
  Check(Pos('--tab-max-width: 150px', FSet.StyleOverride) > 0,
    'TabMaxWidth writes its token: ' + FSet.StyleOverride);
  FSet.TabWidth := -1;
  CheckEquals(0, Pos('--tab-width', FSet.StyleOverride),
    '-1 takes the declaration out: ' + FSet.StyleOverride);
  CheckEquals(150, FSet.TabMaxWidth, 'the others stay');
  { the other way round: the override is the state, the property reads it }
  FSet.StyleOverride := '--tab-max-width: 80px; --tab-width: 70px';
  CheckEquals(80, FSet.TabMaxWidth, 'read off the override (max)');
  CheckEquals(70, FSet.TabWidth, 'read off the override (width)');
  CheckEquals(-1, FSet.TabMinWidth, 'not declared any more');
  CheckEquals(70, W(1), 'and the override is what lays the tabs out');
  { nothing of them is streamed but StyleOverride }
  CheckFalse(IsStoredProp(FSet, 'TabWidth'), 'TabWidth is not streamed');
  CheckFalse(IsStoredProp(FSet, 'TabMinWidth'), 'TabMinWidth is not streamed');
  CheckFalse(IsStoredProp(FSet, 'TabMaxWidth'), 'TabMaxWidth is not streamed');
end;

procedure TTabWidthTest.AThemeTokenSizesTheTabsAndThePropertySaysTheThemes;
begin
  Build(':root { --tab-width: 90px; }');
  CheckEquals(90, W(0), 'the theme''s --tab-width sizes every tab');
  CheckEquals(90, W(1), 'the theme''s --tab-width sizes every tab (long)');
  CheckEquals(-1, FSet.TabWidth, 'the property shows the strip''s own override, not the theme');
  FSet.TabWidth := 0;
  Check(W(1) > 90, 'the strip''s 0 beats the theme: the caption''s own width again');
end;

procedure TTabWidthTest.TabMaxWidthCapsOnlyACaptionThatIsLonger;
var
  n0, n2: Integer;
begin
  Build;
  n0 := W(0);
  n2 := W(2);
  Check(W(1) > 120, 'the long caption is longer than the cap');
  Check(n0 < 120, 'the short one is not');
  FSet.TabMaxWidth := 120;
  CheckEquals(120, W(1), 'the long caption is capped');
  CheckEquals(n0, W(0), 'a short caption keeps its width');
  CheckEquals(n2, W(2), 'a short caption keeps its width (2)');
end;

procedure TTabWidthTest.TabMinWidthFloorsAShortCaptionAndZeroDropsTheFloor;
var
  n1: Integer;
begin
  Build;
  n1 := W(1);
  CheckEquals(48, W(0), 'the built-in floor: --tab-min-width 48px');
  FSet.TabMinWidth := 110;
  CheckEquals(110, W(0), 'the strip''s floor');
  CheckEquals(n1, W(1), 'a caption wider than the floor keeps its width');
  FSet.TabMinWidth := 0;
  Check(W(0) < 48, 'no floor: the short caption is as narrow as it is (' + IntToStr(W(0)) + ')');
end;

procedure TTabWidthTest.AFloorAboveTheCapWins;
begin
  Build;
  FSet.TabMinWidth := 100;
  FSet.TabMaxWidth := 60;
  CheckEquals(100, W(0), 'min-width over max-width, as in CSS');
  CheckEquals(100, W(1), 'min-width over max-width, as in CSS (long)');
end;

procedure TTabWidthTest.ATabsOwnWidthBeatsTabWidthAndIsNeitherFlooredNorCapped;
begin
  Build;
  FProbe.Caption := 'B';
  FProbe.Width := 30;
  FSet.OnGetTabState := @FProbe.Handle;
  FSet.TabWidth := 100;
  FSet.TabMinWidth := 80;
  CheckEquals(30, W(2), 'the tab''s own width, below the floor');
  CheckEquals(100, W(0), 'the others take TabWidth');
  FSet.TabWidth := 0;
  FSet.TabMaxWidth := 100;
  FProbe.Width := 200;
  FSet.InvalidateTabStates;
  CheckEquals(200, W(2), 'the tab''s own width, above the cap');
  CheckEquals(100, W(1), 'the long caption is capped');
end;

procedure TTabWidthTest.APageTabWidthSizesItsTabAndStreams;
var
  pager: TVclPager;
  p0, p1: TTyTabSheet;
  n0: Integer;
  info: PPropInfo;
begin
  Build;
  pager := TVclPager.Create(FForm);
  pager.Parent := FForm;
  pager.Controller := FCtl;
  pager.Font.PixelsPerInch := 96;
  pager.TabHeight := 28;
  pager.SetBounds(0, 170, 600, 200);
  p0 := pager.AddPage('One');
  p1 := pager.AddPage('Two');
  n0 := RW(pager.TabRect(0));
  p1.TabWidth := 140;
  CheckEquals(140, RW(pager.TabRect(1)), 'the page''s own width');
  CheckEquals(n0, RW(pager.TabRect(0)), 'the other page keeps its width');
  pager.TabWidth := 90;
  CheckEquals(140, RW(pager.TabRect(1)), 'a page''s width beats the pager''s TabWidth');
  CheckEquals(90, RW(pager.TabRect(0)), 'the pager''s TabWidth for the rest');
  p1.TabWidth := -5;
  CheckEquals(0, p1.TabWidth, 'below zero is "the pager''s rule"');
  CheckEquals(90, RW(pager.TabRect(1)), 'and the pager''s rule it is');
  info := GetPropInfo(p0, 'TabWidth');
  Check(info <> nil, 'TTyTabSheet publishes TabWidth');
  CheckEquals(0, info^.Default, 'its default is 0');
  p0.TabWidth := 77;
  Check(IsStoredProp(p0, 'TabWidth'), 'a page''s width is its data: it streams');
end;

procedure TTabWidthTest.ASqueezedCaptionKeepsItsPadding;
var
  bmp: TBGRABitmap;
  r: TRect;
  x, y, inkL, inkR: Integer;
  p: TBGRAPixel;
begin
  Build;
  FSet.TabMaxWidth := 100;
  r := FSet.TabRect(1);
  CheckEquals(100, RW(r), 'capped');
  bmp := Shot;
  try
    inkL := MaxInt;
    inkR := -1;
    for y := r.Top to r.Bottom - 1 do
      for x := r.Left to r.Right - 1 do
      begin
        p := bmp.GetPixel(x, y);
        if (Integer(p.red) + p.green + p.blue) < 3 * 120 then
        begin
          if x < inkL then inkL := x;
          if x > inkR then inkR := x;
        end;
      end;
    Check(inkR >= 0, 'the capped caption is drawn');
    Check(inkL >= r.Left + Pad - 1,
      Format('the ink keeps the leading padding: ink from %d, tab from %d', [inkL, r.Left]));
    Check(inkR <= r.Right - Pad,
      Format('the ink keeps the trailing padding: ink to %d, tab to %d', [inkR, r.Right]));
  finally
    bmp.Free;
  end;
end;

procedure TTabWidthTest.WrapBreaksASqueezedCaptionAndGrowsTheBand;
var
  bmp: TBGRABitmap;
  r: TRect;
  x, y, inkT, inkB: Integer;
  p: TBGRAPixel;
begin
  Build;
  FSet.TabMaxWidth := 100;
  CheckEquals(28, FSet.Band, 'capped, not wrapped: one row as before');
  FSet.TabWordWrap := True;
  Check(FSet.Band > 28, 'wrapped: the band grows (' + IntToStr(FSet.Band) + ')');
  CheckEquals(FSet.Band, H(1), 'the wrapped tab is the band''s height');
  CheckEquals(FSet.Band, H(0), 'and every tab of the row with it');
  CheckEquals(100, W(1), 'the width stays the cap');
  r := FSet.TabRect(1);
  bmp := Shot;
  try
    inkT := MaxInt;
    inkB := -1;
    for y := r.Top to r.Bottom - 1 do
      for x := r.Left to r.Right - 1 do
      begin
        p := bmp.GetPixel(x, y);
        if (Integer(p.red) + p.green + p.blue) < 3 * 120 then
        begin
          if y < inkT then inkT := y;
          if y > inkB then inkB := y;
        end;
      end;
    Check(inkB - inkT > 20, Format('the caption is drawn on more than one line: ink %d..%d',
      [inkT, inkB]));
  finally
    bmp.Free;
  end;
  FSet.TabWordWrap := False;
  CheckEquals(28, FSet.Band, 'off again: one row');
end;

procedure TTabWidthTest.WrapLeavesACaptionThatFitsOnOneLine;
begin
  Build;
  FSet.TabWordWrap := True;
  CheckEquals(28, FSet.Band, 'every caption fits: the band is one row');
  FSet.TabWidth := 300;
  CheckEquals(28, FSet.Band, 'a wide fixed width: still one row');
end;

procedure TTabWidthTest.WrapOnASideBandGrowsOnlyThatTab;
begin
  Build;
  FSet.TabPosition := tpLeft;
  FSet.TabWidth := 100;
  FSet.TabWordWrap := True;
  CheckEquals(100, FSet.Band, 'a side band is TabWidth thick');
  Check(H(1) > 28, 'the wrapped tab grows down the band (' + IntToStr(H(1)) + ')');
  CheckEquals(28, H(0), 'a tab that fits keeps one row');
  CheckEquals(FSet.TabRect(1).Bottom, FSet.TabRect(2).Top, 'the next tab follows it');
end;

procedure TTabWidthTest.WrapMovesThePagesDown;
var
  pager: TVclPager;
  p0: TTyTabSheet;
begin
  Build;
  pager := TVclPager.Create(FForm);
  pager.Parent := FForm;
  pager.Controller := FCtl;
  pager.Font.PixelsPerInch := 96;
  pager.TabHeight := 28;
  pager.SetBounds(0, 170, 600, 200);
  p0 := pager.AddPage('One');
  pager.AddPage('A much longer caption');
  CheckEquals(28, pager.DisplayRect.Top, 'the body starts under one row');
  pager.TabWordWrap := True;
  pager.TabMaxWidth := 100;
  Check(pager.Band > 28, 'the band grew');
  { The pages are aligned to the client rect AdjustClientRect gives, which is DisplayRect's
    (one InsetForBand); headless, LCL holds the alignment itself back until there is a handle. }
  CheckEquals(pager.Band, pager.DisplayRect.Top, 'the body starts under the band');
  CheckEquals(0, pager.IndexOfPageAt(5, pager.Band), 'the page is under the band');
  CheckEquals(-1, pager.IndexOfPageAt(5, pager.Band - 1), 'the band is not the page');
  Check(p0 <> nil);
end;

procedure TTabWidthTest.WrapWithNoBandMakesNoBand;
begin
  Build;
  FSet.TabHeight := 0;
  FSet.TabMaxWidth := 100;
  FSet.TabWordWrap := True;
  CheckEquals(0, FSet.Band, 'TabHeight = 0 is no band, wrapped or not');
end;

procedure TTabWidthTest.AnAuthorsLineBreakWrapsOnlyWithTabWordWrap;
var
  pager: TVclPager;
begin
  Build;
  pager := TVclPager.Create(FForm);
  pager.Parent := FForm;
  pager.Controller := FCtl;
  pager.Font.PixelsPerInch := 96;
  pager.TabHeight := 28;
  pager.SetBounds(0, 170, 600, 200);
  pager.AddPage('One' + LineEnding + 'Two');
  CheckEquals(28, pager.Band, 'without TabWordWrap the caption stays on one line');
  pager.TabWordWrap := True;
  Check(pager.Band > 28, 'with it, the author''s break makes two lines');
end;

procedure TTabWidthTest.AnAutoSizeStripAsksForTheWrappedBand;
var
  pw, h0, h1: Integer;
begin
  Build;
  FSet.TabWordWrap := True;
  FSet.AutoSize := True;
  pw := 0; h0 := 0;
  FSet.GetPreferredSize(pw, h0, True);     // asked once: LCL keeps the answer
  { a width token in StyleOverride is what wraps the caption now: the strip must say its
    preferred size changed, or the kept answer is the one-row band }
  FSet.TabMaxWidth := 100;
  pw := 0; h1 := 0;
  FSet.GetPreferredSize(pw, h1, True);
  Check(h1 > h0, Format('AutoSize asks for the wrapped band: %d, was %d', [h1, h0]));
  CheckEquals(FSet.Band, h1, 'all of it');
  { not AutoSize itself, but asked by a parent that sizes to it: the answer it keeps must go
    stale with the token too -- AdjustSize no longer does it for it }
  FSet.AutoSize := False;
  FSet.TabMaxWidth := -1;
  pw := 0; h0 := 0;
  FSet.GetPreferredSize(pw, h0, True);
  FSet.TabMaxWidth := 100;
  pw := 0; h1 := 0;
  FSet.GetPreferredSize(pw, h1, True);
  Check(h1 > h0, Format('a parent asking is told the wrapped band: %d, was %d', [h1, h0]));
end;

{ TTabOwnerDrawTest }

procedure TTabOwnerDrawTest.SetUp;
begin
  FProbe := TDrawProbe.Create;
end;

procedure TTabOwnerDrawTest.TearDown;
begin
  FreeAndNil(FForm);
  FSet := nil;
  FCtl := nil;
  FreeAndNil(FProbe);
end;

procedure TTabOwnerDrawTest.Build(AClosable: Boolean);
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 300);
  FCtl := TTyStyleController.Create(FForm);
  FCtl.LoadThemeCss(VclCss);
  FSet := TVclTabSet.Create(FForm);
  FSet.Parent := FForm;
  FSet.Controller := FCtl;
  FSet.Font.PixelsPerInch := 96;
  FSet.TabHeight := 28;
  FSet.SetBounds(0, 0, 600, 60);
  FSet.TabsClosable := AClosable;
  FSet.Tabs.Add('Alpha');
  FSet.Tabs.Add('Beta');
  FSet.Tabs.Add('Gamma');
  FSet.TabIndex := 0;
end;

function TTabOwnerDrawTest.Shot: TBGRABitmap;
var
  host: TBitmap;
begin
  host := TBitmap.Create;
  try
    host.PixelFormat := pf32bit;
    host.SetSize(FSet.Width, FSet.Height);
    host.Canvas.Brush.Color := clWhite;
    host.Canvas.FillRect(0, 0, FSet.Width, FSet.Height);
    FSet.Render(host.Canvas, Rect(0, 0, FSet.Width, FSet.Height), 96);
    Result := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
end;

function TTabOwnerDrawTest.CountColor(bmp: TBGRABitmap; const R: TRect; AColor: TBGRAPixel;
  ATol: Integer): Integer;
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  Result := 0;
  for y := Max(0, R.Top) to Min(bmp.Height, R.Bottom) - 1 do
    for x := Max(0, R.Left) to Min(bmp.Width, R.Right) - 1 do
    begin
      p := bmp.GetPixel(x, y);
      if (Abs(Integer(p.red) - AColor.red) <= ATol) and (Abs(Integer(p.green) - AColor.green) <= ATol)
         and (Abs(Integer(p.blue) - AColor.blue) <= ATol) then
        Inc(Result);
    end;
end;

function TTabOwnerDrawTest.DarkIn(bmp: TBGRABitmap; const R: TRect): Integer;
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  Result := 0;
  for y := Max(0, R.Top) to Min(bmp.Height, R.Bottom) - 1 do
    for x := Max(0, R.Left) to Min(bmp.Width, R.Right) - 1 do
    begin
      p := bmp.GetPixel(x, y);
      if (Integer(p.red) + p.green + p.blue) < 3 * 100 then Inc(Result);
    end;
end;

procedure TTabOwnerDrawTest.OnDrawTabIsAskedForEveryTabWithItsRectAndState;
var
  bmp: TBGRABitmap;
  i: Integer;
begin
  Build;
  FSet.OnDrawTab := @FProbe.DrawTab;
  bmp := Shot;
  bmp.Free;
  CheckEquals(3, FProbe.Calls, 'one call per tab');
  CheckEquals('0,1,2,', FProbe.Indexes, 'in index order');
  for i := 0 to 2 do
    CheckTrue(EqualRect(FSet.TabRect(i), FProbe.Rects[i]), 'tab ' + IntToStr(i) + '''s own rect');
  CheckTrue(FProbe.States[0] = [tdsActive, tdsSelected], 'the current tab');
  CheckTrue(FProbe.States[1] = [], 'a tab at rest');
end;

procedure TTabOwnerDrawTest.OnDrawTabIsNotAskedForAHiddenTab;
var
  pager: TVclPager;
  p1: TTyTabSheet;
  host: TBitmap;
begin
  Build;
  pager := TVclPager.Create(FForm);
  pager.Parent := FForm;
  pager.Controller := FCtl;
  pager.Font.PixelsPerInch := 96;
  pager.SetBounds(0, 80, 500, 150);
  pager.AddPage('One');
  p1 := pager.AddPage('Two');
  pager.AddPage('Three');
  p1.TabVisible := False;
  pager.OnDrawTab := @FProbe.DrawTab;
  host := TBitmap.Create;
  try
    host.SetSize(pager.Width, pager.Height);
    pager.Render(host.Canvas, Rect(0, 0, pager.Width, pager.Height), 96);
  finally
    host.Free;
  end;
  CheckEquals('0,2,', FProbe.Indexes, 'the hidden page''s tab is not drawn, nor asked for');
end;

procedure TTabOwnerDrawTest.OnDrawTabReplacesTheWholeTab;
var
  bmp: TBGRABitmap;
  r: TRect;
begin
  Build(True);
  r := FSet.TabRect(1);
  bmp := Shot;
  try
    Check(CountColor(bmp, r, TabGround) > RW(r) * RH(r) div 2, 'the strip paints the tab');
    Check(DarkIn(bmp, r) > 0, 'and its caption and slot');
  finally
    bmp.Free;
  end;
  FProbe.Mode := dmNothing;
  FSet.OnDrawTab := @FProbe.DrawTab;
  bmp := Shot;
  try
    CheckEquals(0, CountColor(bmp, r, TabGround), 'a handler that draws nothing: no tab ground');
    CheckEquals(0, DarkIn(bmp, r), 'no caption, no close glyph');
  finally
    bmp.Free;
  end;
end;

procedure TTabOwnerDrawTest.TheHandlerIsClippedToItsTab;
var
  bmp: TBGRABitmap;
  r: TRect;
begin
  Build;
  FProbe.Mode := dmFillBig;
  FSet.OnDrawTab := @FProbe.DrawTab;
  bmp := Shot;
  try
    r := FSet.TabRect(2);
    CheckEquals(RW(r) * RH(r), CountColor(bmp, r, Lime), 'the tab is filled');
    { below the band nothing of the 40 px the handler reached past its tab }
    CheckEquals(0, CountColor(bmp, Rect(0, r.Bottom, FSet.Width, FSet.Height), Lime),
      'nothing below the band');
    CheckEquals(0, CountColor(bmp, Rect(r.Right, 0, FSet.Width, FSet.Height), Lime),
      'nothing past the last tab');
  finally
    bmp.Free;
  end;
end;

procedure TTabOwnerDrawTest.DefaultDrawTabPaintsTheTabTheStripPaints;
var
  a, b: TBGRABitmap;
  x, y, diff: Integer;
  pa, pb: TBGRAPixel;
  r: TRect;
begin
  Build(True);
  FSet.MoveTo(Point(FSet.TabRect(1).Left + 4, 10));   // tab 1 hot
  a := Shot;
  FProbe.Mode := dmDefault;
  FSet.OnDrawTab := @FProbe.DrawTab;
  b := Shot;
  try
    CheckEquals(3, FProbe.Calls, 'the handler ran');
    CheckTrue(tdsHot in FProbe.States[1], 'tab 1 is hot');
    diff := 0;
    r := Rect(0, 0, FSet.Width, FSet.Band);
    for y := r.Top to r.Bottom - 1 do
      for x := r.Left to r.Right - 1 do
      begin
        pa := a.GetPixel(x, y);
        pb := b.GetPixel(x, y);
        if (Abs(Integer(pa.red) - pb.red) > 24) or (Abs(Integer(pa.green) - pb.green) > 24)
           or (Abs(Integer(pa.blue) - pb.blue) > 24) then
          Inc(diff);
      end;
    CheckEquals(0, diff, 'DefaultDrawTab paints the band as the strip did');
    Check(DarkIn(b, FSet.TabSlotRect(1)) > 0, 'the close glyph is in its slot');
  finally
    a.Free;
    b.Free;
  end;
end;

procedure TTabOwnerDrawTest.OnDrawTabContentKeepsTheBackgroundAndTheSlot;
var
  bmp: TBGRABitmap;
  r, c: TRect;
begin
  Build(True);
  FProbe.Mode := dmNothing;
  FProbe.KeepDefault := False;
  FSet.OnDrawTabContent := @FProbe.DrawContent;
  bmp := Shot;
  try
    r := FSet.TabRect(1);
    c := FSet.TabContentRect(1);
    CheckEquals(3, FProbe.ContentCalls, 'asked for every tab');
    Check(CountColor(bmp, r, TabGround) > RW(r) * RH(r) div 2, 'the strip paints the ground');
    CheckEquals(0, DarkIn(bmp, c), 'DefaultDraw False: no caption');
    Check(DarkIn(bmp, FSet.TabSlotRect(1)) > 0, 'the close glyph is the strip''s');
  finally
    bmp.Free;
  end;
end;

procedure TTabOwnerDrawTest.OnDrawTabContentGetsTheContentRect;
var
  bmp: TBGRABitmap;
  r, c, s: TRect;
begin
  Build(True);
  FSet.OnDrawTabContent := @FProbe.DrawContent;
  bmp := Shot;
  bmp.Free;
  r := FSet.TabRect(1);
  s := FSet.TabSlotRect(1);
  c := FSet.TabContentRect(1);
  CheckTrue(EqualRect(c, FProbe.Rects[1]), 'the handler gets TabContentRect');
  CheckEquals(r.Left + Pad, c.Left, 'the leading padding is out');
  CheckEquals(s.Left - CloseGap, c.Right, 'it stops a gap before the slot');
  CheckEquals(r.Top, c.Top, 'the tab''s height');
  CheckEquals(r.Bottom, c.Bottom, 'the tab''s height (bottom)');
  FSet.TabsClosable := False;
  c := FSet.TabContentRect(1);
  r := FSet.TabRect(1);
  CheckEquals(r.Right - Pad, c.Right, 'no slot: the trailing padding is out');
  CheckTrue(IsRectEmpty(FSet.TabContentRect(7)), 'out of range: empty');
end;

procedure TTabOwnerDrawTest.DefaultDrawTrueDrawsTheCaptionOverTheHandler;
var
  bmp: TBGRABitmap;
  c: TRect;
begin
  Build;
  FProbe.Mode := dmFillContent;
  FProbe.KeepDefault := True;
  FSet.OnDrawTabContent := @FProbe.DrawContent;
  bmp := Shot;
  try
    c := FSet.TabContentRect(1);
    Check(CountColor(bmp, c, Lime) > 0, 'the handler drew');
    Check(DarkIn(bmp, c) > 0, 'and the caption is drawn over it');
  finally
    bmp.Free;
  end;
  FProbe.KeepDefault := False;
  bmp := Shot;
  try
    CheckEquals(RW(c) * RH(c), CountColor(bmp, c, Lime), 'DefaultDraw False: only the handler');
  finally
    bmp.Free;
  end;
end;

procedure TTabOwnerDrawTest.OnDrawTabWinsOverOnDrawTabContent;
var
  bmp: TBGRABitmap;
begin
  Build;
  FSet.OnDrawTab := @FProbe.DrawTab;
  FSet.OnDrawTabContent := @FProbe.DrawContent;
  bmp := Shot;
  bmp.Free;
  CheckEquals(3, FProbe.Calls, 'OnDrawTab has the tabs');
  CheckEquals(0, FProbe.ContentCalls, 'OnDrawTabContent is not asked');
end;

procedure TTabOwnerDrawTest.TheStatesFollowThePointerTheButtonAndTheStrip;
var
  p: TPoint;
begin
  Build;
  p := Point(FSet.TabRect(2).Left + 4, 10);
  FSet.MoveTo(p);
  CheckTrue(FSet.TabDrawState(2) = [tdsHot], 'under the pointer');
  FSet.Press(p);
  CheckTrue(FSet.TabDrawState(2) = [tdsActive, tdsSelected, tdsHot, tdsPressed],
    'pressed: and current, since the press selects');
  FSet.Release(p);
  CheckFalse(tdsPressed in FSet.TabDrawState(2), 'released');
  FSet.Leave;
  CheckTrue(FSet.TabDrawState(2) = [tdsActive, tdsSelected], 'the pointer left');
  FSet.Enabled := False;
  CheckTrue(tdsDisabled in FSet.TabDrawState(0), 'a disabled strip');
  CheckTrue(FSet.TabDrawState(9) = [], 'out of range');
end;

function Mid(const R: TRect): TPoint;
begin
  Result := Point((R.Left + R.Right) div 2, (R.Top + R.Bottom) div 2);
end;

{ TTabButtonsTest }

procedure TTabButtonsTest.SetUp;
begin
  FLog := TTabEventLog.Create;
end;

procedure TTabButtonsTest.TearDown;
begin
  FreeAndNil(FForm);
  FSet := nil;
  FCtl := nil;
  FreeAndNil(FLog);
end;

procedure TTabButtonsTest.Build(ACount: Integer);
var
  i: Integer;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 300);
  FCtl := TTyStyleController.Create(FForm);
  FCtl.LoadThemeCss(VclCss);
  FSet := TVclTabSet.Create(FForm);
  FSet.Parent := FForm;
  FSet.Controller := FCtl;
  FSet.Font.PixelsPerInch := 96;
  FSet.TabHeight := 28;
  FSet.SetBounds(0, 0, 500, 60);
  for i := 1 to ACount do FSet.Tabs.Add('Tab ' + IntToStr(i));
  if ACount > 0 then FSet.TabIndex := 0;
  FSet.OnInitTab := @FLog.InitTab;
end;

function TTabButtonsTest.Shot: TBGRABitmap;
var
  host: TBitmap;
begin
  host := TBitmap.Create;
  try
    host.PixelFormat := pf32bit;
    host.SetSize(FSet.Width, FSet.Height);
    host.Canvas.Brush.Color := clWhite;
    host.Canvas.FillRect(0, 0, FSet.Width, FSet.Height);
    FSet.Render(host.Canvas, Rect(0, 0, FSet.Width, FSet.Height), 96);
    Result := TBGRABitmap.Create(host);
  finally
    host.Free;
  end;
end;

function TTabButtonsTest.InkIn(bmp: TBGRABitmap; const R: TRect): Integer;
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  Result := 0;
  for y := Max(0, R.Top) to Min(bmp.Height, R.Bottom) - 1 do
    for x := Max(0, R.Left) to Min(bmp.Width, R.Right) - 1 do
    begin
      p := bmp.GetPixel(x, y);
      if (Integer(p.red) + p.green + p.blue) < 3 * 140 then Inc(Result);
    end;
end;

procedure TTabButtonsTest.ClickAt(const APt: TPoint);
begin
  FSet.Press(APt);
  FSet.Release(APt);
end;

procedure TTabButtonsTest.TheButtonsSitAtTheTrailingEnd;
begin
  Build;
  CheckTrue(IsRectEmpty(FSet.TabButtonRect(tbkAdd)), 'off: no new-tab button');
  CheckTrue(IsRectEmpty(FSet.TabButtonRect(tbkMenu)), 'off: no all-tabs button');
  FSet.ShowAddTabButton := True;
  CheckTrue(EqualRect(Rect(500 - 28, 0, 500, 28), FSet.TabButtonRect(tbkAdd)),
    'one button: the band''s last --tab-button-width');
  FSet.ShowTabsMenuButton := True;
  CheckTrue(EqualRect(Rect(500 - 28, 0, 500, 28), FSet.TabButtonRect(tbkMenu)),
    'the all-tabs button at the very end');
  CheckTrue(EqualRect(Rect(500 - 56, 0, 500 - 28, 28), FSet.TabButtonRect(tbkAdd)),
    'the new-tab button nearer the tabs');
  FSet.StyleOverride := '--tab-button-width: 40px';
  CheckTrue(EqualRect(Rect(500 - 40, 0, 500, 28), FSet.TabButtonRect(tbkMenu)),
    'the token sizes them');
  CheckTrue(EqualRect(Rect(500 - 80, 0, 500 - 40, 28), FSet.TabButtonRect(tbkAdd)),
    'the token sizes them (add)');
end;

procedure TTabButtonsTest.TheButtonsMirrorAndGoDownASideBand;
var
  t: Integer;
begin
  Build;
  FSet.ShowAddTabButton := True;
  FSet.ShowTabsMenuButton := True;
  FSet.BiDiMode := bdRightToLeft;
  CheckTrue(EqualRect(Rect(0, 0, 28, 28), FSet.TabButtonRect(tbkMenu)),
    'mirrored: the all-tabs button at the left end');
  CheckTrue(EqualRect(Rect(28, 0, 56, 28), FSet.TabButtonRect(tbkAdd)),
    'mirrored: the new-tab button nearer the tabs');
  FSet.BiDiMode := bdLeftToRight;
  FSet.TabPosition := tpLeft;
  t := FSet.Band;
  CheckTrue(EqualRect(Rect(0, 60 - 28, t, 60), FSet.TabButtonRect(tbkMenu)),
    'a side band: at the bottom, across the band');
  CheckTrue(EqualRect(Rect(0, 60 - 56, t, 60 - 28), FSet.TabButtonRect(tbkAdd)),
    'a side band: the new-tab button above it');
end;

procedure TTabButtonsTest.TheTabsFoldOrScrollBeforeTheButtons;
var
  m0, m1, i: Integer;
begin
  Build(14);
  m0 := FSet.TyMaxHeaderScroll;
  Check(m0 > 0, 'fourteen tabs overflow');
  FSet.ShowAddTabButton := True;
  FSet.ShowTabsMenuButton := True;
  m1 := FSet.TyMaxHeaderScroll;
  CheckEquals(m0 + 56, m1, 'the run is 56 px shorter: there is 56 px more to scroll');
  CheckEquals(500 - 56, FSet.TyTabScrollRightRect.Right, 'the forward arrow stops at the buttons');
  FSet.ScrollTabIntoView(13);
  Check(FSet.TabRect(13).Right <= 500 - 56 - 16,
    'the last tab scrolls in to before the forward arrow, not under a button');
  FSet.MultiLine := True;
  for i := 0 to FSet.Tabs.Count - 1 do
    Check(FSet.TabRect(i).Right <= 500 - 56,
      Format('folded: tab %d stops at the buttons (%d)', [i, FSet.TabRect(i).Right]));
end;

procedure TTabButtonsTest.TheButtonsAreNotTabs;
var
  p: TPoint;
  i: Integer;
begin
  Build;
  FSet.ShowAddTabButton := True;
  p := Mid(FSet.TabButtonRect(tbkAdd));
  CheckEquals(-1, FSet.IndexOfTabAt(p.X, p.Y), 'no tab under a button');
  CheckTrue(FSet.TabButtonAt(p.X, p.Y) = tbkAdd, 'the new-tab button is');
  FSet.MoveTo(p);
  for i := 0 to 2 do
    CheckFalse(tdsHot in FSet.TabDrawState(i), 'no tab is hot over the button');
  CheckTrue(FSet.TabButtonAt(5, 14) = tbkNone, 'not on a tab');
  { scrolled: the run reaches past the buttons, and the button still is no tab }
  FSet.Tabs.Clear;
  for i := 1 to 14 do FSet.Tabs.Add('Tab ' + IntToStr(i));
  FSet.SetHeaderScroll(30);
  p := Mid(FSet.TabButtonRect(tbkAdd));
  CheckEquals(-1, FSet.IndexOfTabAt(p.X, p.Y), 'scrolled: no tab under the button');
end;

procedure TTabButtonsTest.TheAddButtonAddsATabThroughOnInitTab;
begin
  Build;
  FSet.ShowAddTabButton := True;
  FLog.NewCaption := 'Fresh';
  FSet.Press(Mid(FSet.TabButtonRect(tbkAdd)));
  CheckEquals(3, FSet.Tabs.Count, 'nothing on the press');
  FSet.Release(Mid(FSet.TabButtonRect(tbkAdd)));
  CheckEquals(4, FSet.Tabs.Count, 'a tab on the release');
  CheckEquals(1, FLog.Inits, 'OnInitTab once');
  CheckEquals(3, FLog.InitIndex, 'for the new tab');
  CheckEquals('Fresh', FSet.Tabs[3], 'the handler named it');
  CheckEquals(3, FSet.TabIndex, 'and it is the current tab');
end;

procedure TTabButtonsTest.AReleaseOffTheAddButtonAddsNothing;
begin
  Build;
  FSet.ShowAddTabButton := True;
  FSet.Press(Mid(FSet.TabButtonRect(tbkAdd)));
  FSet.Release(Point(10, 14));
  CheckEquals(3, FSet.Tabs.Count, 'let go elsewhere: no tab');
  CheckEquals(0, FLog.Inits, 'and no OnInitTab');
  CheckEquals(0, FSet.TabIndex, 'and the release did not select either');
end;

procedure TTabButtonsTest.NewTabOnAPageControlAddsAPage;
var
  pager: TVclPager;
begin
  Build;
  pager := TVclPager.Create(FForm);
  pager.Parent := FForm;
  pager.Controller := FCtl;
  pager.SetBounds(0, 80, 500, 150);
  pager.AddPage('One');
  pager.AddPage('Two');
  pager.OnInitTab := @FLog.InitTab;
  FLog.NewCaption := 'Third';
  CheckEquals(2, pager.NewTab, 'the new page''s index');
  CheckEquals(3, pager.PageCount, 'a page more');
  CheckEquals(2, pager.ActivePageIndex, 'it is shown');
  CheckEquals('Third', pager.Pages[2].Caption, 'OnInitTab named it');
  CheckEquals(1, FLog.Inits, 'once');
  FLog.NewCaption := '';
  CheckEquals(3, FSet.NewTab, 'the tab set: NewTab with no button shown');
  CheckEquals('', FSet.Tabs[3], 'an empty caption the handler left alone');
end;

procedure TTabButtonsTest.TheMenuButtonListsTheVisibleTabsAndPicksOne;
var
  pager: TVclPager;
begin
  Build;
  pager := TVclPager.Create(FForm);
  pager.Parent := FForm;
  pager.Controller := FCtl;
  pager.Font.PixelsPerInch := 96;
  pager.TabHeight := 28;
  pager.SetBounds(0, 80, 500, 150);
  pager.AddPage('One');
  pager.AddPage('Two').TabVisible := False;
  pager.AddPage('Three');
  pager.ActivePageIndex := 2;
  pager.ShowTabsMenuButton := True;
  pager.Press(Mid(pager.TabButtonRect(tbkMenu)));
  CheckEquals(1, pager.MenuShown, 'the press opens the menu');
  CheckEquals('One|Three*|', pager.MenuItems, 'the visible tabs, the current one checked');
  pager.LastMenu.Items[0].Click;
  CheckEquals(0, pager.ActivePageIndex, 'picking one shows it');
  CheckTrue(pager.TabsMenu is TTyPopupMenu, 'the library''s themed popup menu');
end;

procedure TTabButtonsTest.AClickThatClosesTheMenuDoesNotReopenIt;
var
  p: TPoint;
begin
  Build;
  FSet.ShowTabsMenuButton := True;
  p := Point(FSet.Width - 10, 14);
  FSet.Press(p);
  CheckEquals(1, FSet.MenuShown, 'the button opens the menu');
  FSet.Release(p);
  ActivePopupMenu := FSet.LastMenu;
  try
    FSet.Press(p);
    CheckEquals(1, FSet.MenuShown, 'an open menu is not shown twice');
    FSet.Release(p);
    FSet.LastMenu.Close;
    FSet.Press(p);
    CheckEquals(1, FSet.MenuShown, 'the dismissing press does not reopen the menu');
    FSet.Release(p);
  finally
    ActivePopupMenu := nil;
  end;
end;

procedure TTabButtonsTest.TheKeysReachTheButtons;
begin
  Build(0);
  FSet.ShowAddTabButton := True;
  FSet.Key(VK_T, [ssCtrl]);
  CheckEquals(1, FSet.Tabs.Count, 'Ctrl+T adds a tab, even to an empty strip');
  CheckEquals(0, FSet.TabIndex, 'and makes it current');
  FSet.ShowAddTabButton := False;
  FSet.Key(VK_T, [ssCtrl]);
  CheckEquals(1, FSet.Tabs.Count, 'no button, no key');
  FSet.Tabs.Add('Two');
  FSet.ShowTabsMenuButton := True;
  FSet.Key(VK_DOWN, [ssAlt]);
  CheckEquals(1, FSet.MenuShown, 'Alt+Down opens the tabs menu');
  FSet.Key(VK_F4, []);
  CheckEquals(2, FSet.MenuShown, 'F4 too');
  FSet.Key(VK_DOWN, []);
  CheckEquals(2, FSet.MenuShown, 'Down alone does not');
  FSet.ShowTabsMenuButton := False;
  FSet.Key(VK_F4, []);
  CheckEquals(2, FSet.MenuShown, 'no button, no key');
end;

procedure TTabButtonsTest.TheButtonsAreDrawnAndLightUnderThePointer;
var
  rest, hot: TBGRABitmap;
  ra, rm: TRect;
  x, y, diff: Integer;
  pa, pb: TBGRAPixel;
begin
  Build;
  FSet.ShowAddTabButton := True;
  FSet.ShowTabsMenuButton := True;
  ra := FSet.TabButtonRect(tbkAdd);
  rm := FSet.TabButtonRect(tbkMenu);
  rest := Shot;
  try
    Check(InkIn(rest, ra) > 0, 'the plus is drawn');
    Check(InkIn(rest, rm) > 0, 'the chevron is drawn');
    FSet.MoveTo(Mid(ra));
    hot := Shot;
    try
      diff := 0;
      for y := ra.Top to ra.Bottom - 1 do
        for x := ra.Left to ra.Right - 1 do
        begin
          pa := rest.GetPixel(x, y);
          pb := hot.GetPixel(x, y);
          if Abs(Integer(pa.red) - pb.red) + Abs(Integer(pa.green) - pb.green) > 12 then
            Inc(diff);
        end;
      Check(diff > 100, 'under the pointer its chip lights up (' + IntToStr(diff) + ' px)');
    finally
      hot.Free;
    end;
  finally
    rest.Free;
  end;
  FSet.ShowAddTabButton := False;
  FSet.ShowTabsMenuButton := False;
  rest := Shot;
  try
    CheckEquals(0, InkIn(rest, ra), 'off: nothing there');
    CheckEquals(0, InkIn(rest, rm), 'off: nothing there (menu)');
  finally
    rest.Free;
  end;
end;

procedure TTabButtonsTest.NoBandNoButtons;
begin
  Build;
  FSet.ShowAddTabButton := True;
  FSet.ShowTabsMenuButton := True;
  FSet.TabHeight := 0;
  CheckTrue(IsRectEmpty(FSet.TabButtonRect(tbkAdd)), 'TabHeight = 0: no band, no button');
  CheckTrue(FSet.TabButtonAt(490, 5) = tbkNone, 'and nothing to hit');
end;

{ TTabMultiSelectTest }

procedure TTabMultiSelectTest.SetUp;
begin
  FLog := TTabEventLog.Create;
end;

procedure TTabMultiSelectTest.TearDown;
begin
  FreeAndNil(FForm);
  FSet := nil;
  FCtl := nil;
  FreeAndNil(FLog);
end;

procedure TTabMultiSelectTest.Build(const ACss: string);
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 300);
  FCtl := TTyStyleController.Create(FForm);
  FCtl.LoadThemeCss(VclCss + ACss);
  FSet := TVclTabSet.Create(FForm);
  FSet.Parent := FForm;
  FSet.Controller := FCtl;
  FSet.Font.PixelsPerInch := 96;
  FSet.TabHeight := 28;
  FSet.SetBounds(0, 0, 600, 40);
  FSet.Tabs.Add('A');
  FSet.Tabs.Add('B');
  FSet.Tabs.Add('C');
  FSet.Tabs.Add('D');
  FSet.Tabs.Add('E');
  FSet.TabIndex := 0;
  FSet.MultiSelect := True;
  FSet.OnSelectionChange := @FLog.SelChange;
end;

procedure TTabMultiSelectTest.ClickTab(AIndex: Integer; AShift: TShiftState);
var
  p: TPoint;
begin
  p := Point(FSet.TabRect(AIndex).Left + 4, 14);
  FSet.Press(p, AShift);
  FSet.Release(p, AShift);
end;

function TTabMultiSelectTest.Sel: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FSet.Tabs.Count - 1 do
    if FSet.Selected[i] then Result := Result + '1' else Result := Result + '0';
end;

procedure TTabMultiSelectTest.CtrlClickAddsAndRemovesAndKeepsTheCurrentTab;
begin
  Build;
  CheckEquals('10000', Sel, 'the current tab is selected');
  ClickTab(2, [ssCtrl]);
  CheckEquals('10100', Sel, 'Ctrl+click adds');
  CheckEquals(0, FSet.TabIndex, 'and leaves the current tab');
  ClickTab(3, [ssCtrl]);
  CheckEquals('10110', Sel, 'another');
  CheckEquals(3, FSet.SelCount, 'three selected');
  ClickTab(2, [ssCtrl]);
  CheckEquals('10010', Sel, 'Ctrl+click again takes it out');
  CheckTrue(FSet.TabDrawState(3) = [tdsSelected], 'a selected tab''s state');
end;

procedure TTabMultiSelectTest.APlainClickLeavesTheClickedTabAlone;
begin
  Build;
  ClickTab(2, [ssCtrl]);
  ClickTab(3, [ssCtrl]);
  ClickTab(4);
  CheckEquals('00001', Sel, 'a plain click: that tab alone');
  CheckEquals(4, FSet.TabIndex, 'and current');
end;

procedure TTabMultiSelectTest.CtrlClickOnTheCurrentTabKeepsIt;
begin
  Build;
  ClickTab(0, [ssCtrl]);
  CheckEquals('10000', Sel, 'the current tab stays selected');
  FSet.Selected[0] := False;
  CheckEquals('10000', Sel, 'from code too');
end;

procedure TTabMultiSelectTest.WithoutMultiSelectCtrlClickIsAPlainClick;
begin
  Build;
  FSet.MultiSelect := False;
  ClickTab(2, [ssCtrl]);
  CheckEquals(2, FSet.TabIndex, 'Ctrl+click selects the tab');
  CheckEquals('00100', Sel, 'one tab at a time');
end;

procedure TTabMultiSelectTest.TheSelectionFollowsItsTabs;
begin
  Build;
  ClickTab(2, [ssCtrl]);
  ClickTab(3, [ssCtrl]);
  CheckEquals('10110', Sel, 'setup');
  FSet.Tabs.Insert(0, 'Z');
  CheckEquals('010110', Sel, 'an insert before them: they move with their tabs');
  FSet.Tabs.Delete(0);
  CheckEquals('10110', Sel, 'and back');
  FSet.Tabs[2] := 'C2';
  CheckEquals('10110', Sel, 'a renamed tab stays selected');
  FSet.RemoveTabForTest(2);
  CheckEquals('1010', Sel, 'a closed tab leaves the selection');
  FSet.Tabs.Move(2, 0);
  CheckEquals('1100', Sel, 'a moved tab takes its selection along (D first now)');
  CheckEquals('D', FSet.Tabs[0], 'setup: D moved');
  { a drag reseats the tab the way DoReorderTabs does: D (selected) from 0 to 3 }
  FSet.TabIndex := 1;                 // A current, D selected besides it
  CheckEquals('1100', Sel, 'setup: A current, D selected');
  FSet.Reorder(0, 3);
  CheckEquals('1001', Sel, 'a dragged selected tab stays selected where it went');
  CheckEquals('D', FSet.Tabs[3], 'setup: D at the end');
end;

procedure TTabMultiSelectTest.TheSelectionFromCode;
begin
  Build;
  FSet.Selected[3] := True;
  CheckEquals('10010', Sel, 'Selected[] adds');
  FSet.SelectAll;
  CheckEquals('11111', Sel, 'SelectAll');
  CheckEquals(5, FSet.SelCount, 'all five');
  FSet.ClearSelection;
  CheckEquals('10000', Sel, 'ClearSelection: the current tab alone');
  FSet.MultiSelect := False;
  FSet.Selected[2] := True;
  CheckEquals(2, FSet.TabIndex, 'without MultiSelect, selecting is making current');
  FSet.SelectAll;
  CheckEquals('00100', Sel, 'and SelectAll does nothing');
end;

procedure TTabMultiSelectTest.OnSelectionChangeSaysWhoAndNotForTheCurrentTabAlone;
begin
  Build;
  ClickTab(2, [ssCtrl]);
  CheckEquals(1, FLog.SelChanges, 'a Ctrl+click');
  CheckEquals(1, FLog.UserChanges, 'by the user');
  FSet.Selected[3] := True;
  CheckEquals(2, FLog.SelChanges, 'from code');
  CheckEquals(1, FLog.UserChanges, 'not by the user');
  FSet.Selected[3] := True;
  CheckEquals(2, FLog.SelChanges, 'no change, no event');
  FSet.TabIndex := 4;
  CheckEquals(2, FLog.SelChanges, 'the current tab moving is OnChange''s, not this');
  ClickTab(1);
  CheckEquals(3, FLog.SelChanges, 'a plain click that drops the others');
  CheckEquals(2, FLog.UserChanges, 'by the user');
  ClickTab(1);
  CheckEquals(3, FLog.SelChanges, 'a plain click with nothing to drop');
end;

procedure TTabMultiSelectTest.TurningMultiSelectOffClearsTheSelection;
begin
  Build;
  ClickTab(2, [ssCtrl]);
  FLog.SelChanges := 0;
  FSet.MultiSelect := False;
  CheckEquals('10000', Sel, 'off: the current tab alone');
  CheckEquals(1, FLog.SelChanges, 'and said so');
  FSet.MultiSelect := True;
  CheckEquals('10000', Sel, 'on again: nothing comes back');
end;

procedure TTabMultiSelectTest.ASelectedTabIsDrawnWithTheSelectionLook;
var
  host: TBitmap;
  bmp: TBGRABitmap;
  r: TRect;
  green: Integer;

  function GreenIn(const ARect: TRect): Integer;
  var
    x, y: Integer;
    p: TBGRAPixel;
  begin
    Result := 0;
    for y := ARect.Top to ARect.Bottom - 1 do
      for x := ARect.Left to ARect.Right - 1 do
      begin
        p := bmp.GetPixel(x, y);
        if (p.green > 200) and (p.red < 60) and (p.blue < 60) then Inc(Result);
      end;
  end;

begin
  Build('TyTabSelection { background: #00FF00; }');
  ClickTab(2, [ssCtrl]);
  host := TBitmap.Create;
  try
    host.PixelFormat := pf32bit;
    host.SetSize(FSet.Width, FSet.Height);
    FSet.Render(host.Canvas, Rect(0, 0, FSet.Width, FSet.Height), 96);
    bmp := TBGRABitmap.Create(host);
    try
      r := FSet.TabRect(2);
      green := GreenIn(r);
      Check(green > RW(r) * RH(r) div 2, 'the selected tab wears TyTabSelection');
      CheckEquals(0, GreenIn(FSet.TabRect(1)), 'a tab outside the selection does not');
      CheckEquals(0, GreenIn(FSet.TabRect(0)), 'nor does the current tab');
    finally
      bmp.Free;
    end;
  finally
    host.Free;
  end;
end;

{ TCountedObject }

destructor TCountedObject.Destroy;
begin
  if Counter <> nil then Inc(Counter^);
  inherited Destroy;
end;

{ TTabItemsTest }

procedure TTabItemsTest.TearDown;
begin
  FreeAndNil(FForm);
  FSet := nil;
  FCtl := nil;
end;

procedure TTabItemsTest.Build;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 300);
  FCtl := TTyStyleController.Create(FForm);
  FCtl.LoadThemeCss(VclCss);
  FSet := TVclTabSet.Create(FForm);
  FSet.Parent := FForm;
  FSet.Controller := FCtl;
  FSet.Font.PixelsPerInch := 96;
  FSet.TabHeight := 28;
  FSet.SetBounds(0, 0, 600, 40);
  FSet.TabItems.Add.Caption := 'A';
  FSet.TabItems.Add.Caption := 'B';
  FSet.TabItems.Add.Caption := 'C';
  FSet.TabIndex := 0;
  FSet.OnChange := @Changed;
  FChanges := 0;
  FFreed := 0;
end;

procedure TTabItemsTest.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

function TTabItemsTest.Caps: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FSet.TabCount - 1 do Result := Result + FSet.TabCaption(i) + ',';
end;

function TTabItemsTest.Counted: TCountedObject;
begin
  Result := TCountedObject.Create;
  Result.Counter := @FFreed;
end;

function TTabItemsTest.AskHint(const APt: TPoint; out ARect: TRect): string;
var
  info: THintInfo;
begin
  info := Default(THintInfo);
  info.HintControl := FSet;
  info.CursorPos := APt;
  info.CursorRect := Rect(0, 0, FSet.Width, FSet.Height);
  info.HintStr := FSet.Hint;
  CheckEquals(0, FSet.Perform(CM_HINTSHOW, 0, LPARAM(PtrUInt(@info))),
    'the control agrees to show a hint');
  ARect := info.CursorRect;
  Result := info.HintStr;
end;

function TTabItemsTest.Streamed(ASet: TTyTabSet): string;
var
  bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(ASet);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    bin.Free;
    txt.Free;
  end;
end;

procedure TTabItemsTest.TheItemsAreTheTabsAndTabsIsTheirView;
var
  o: TCountedObject;
begin
  Build;
  CheckEquals('A,B,C,', Caps, 'the items are the tabs');
  CheckEquals(3, FSet.Tabs.Count, 'Tabs counts them');
  CheckEquals('B', FSet.Tabs[1], 'Tabs reads their captions');
  FSet.Tabs.Add('D');
  CheckEquals(4, FSet.TabItems.Count, 'a string added is an item added');
  CheckEquals('D', FSet.TabItems[3].Caption, 'with that caption');
  FSet.Tabs[1] := 'B2';
  CheckEquals('B2', FSet.TabItems[1].Caption, 'a string written renames its item');
  FSet.Tabs.Insert(0, 'Z');
  CheckEquals('Z,A,B2,C,D,', Caps, 'an insert is an item inserted where it says');
  FSet.Tabs.Delete(0);
  CheckEquals('A,B2,C,D,', Caps, 'a delete deletes the item');
  o := Counted;
  try
    FSet.Tabs.Objects[2] := o;
    Check(FSet.TabItems[2].Data = Pointer(o), 'Objects[] is the item''s Data');
    Check(FSet.Tabs.Objects[2] = o, 'and reads back');
    CheckEquals(2, FSet.Tabs.IndexOf('C'), 'IndexOf reads the captions');
  finally
    FSet.TabItems[2].Data := nil;
    o.Free;
  end;
  FSet.TabItems[0].Caption := 'A1';
  CheckEquals('A1', FSet.Tabs[0], 'an item renamed reads in Tabs');
end;

procedure TTabItemsTest.AnAssignKeepsTheItemsWhoseCaptionsStay;
var
  sl: TStringList;
  idB: Integer;
begin
  Build;
  FSet.TabItems[1].Width := 150;
  FSet.TabItems[1].Hint := 'bee';
  idB := FSet.TabItems[1].ID;
  sl := TStringList.Create;
  try
    sl.Add('X');
    sl.Add('B');
    sl.Add('A');
    FSet.Tabs.Assign(sl);            // what the Object Inspector's string editor does
  finally
    sl.Free;
  end;
  CheckEquals('X,B,A,', Caps, 'the new list');
  CheckEquals(idB, FSet.TabItems[1].ID, 'B is the same item');
  CheckEquals(150, FSet.TabItems[1].Width, 'with its width');
  CheckEquals('bee', FSet.TabItems[1].Hint, 'and its hint');
  CheckEquals(0, FSet.TabItems[0].Width, 'X is a new item');
  CheckEquals(2, FSet.TabIndex, 'the selection stayed on A, which moved');
  FSet.Tabs.Text := 'X' + LineEnding + 'B';
  CheckEquals('X,B,', Caps, 'Text: A dropped');
  CheckEquals(idB, FSet.TabItems[1].ID, 'B still the same item');
end;

procedure TTabItemsTest.TheSelectionFollowsItsItem;
var
  b: TTyTabItem;
begin
  Build;
  FSet.TabIndex := 1;
  b := FSet.TabItems[1];
  FChanges := 0;
  { TabIndex moving with its tab is reported, as it always was with Tabs (#173) }
  FSet.TabItems.Insert(0).Caption := 'Z';
  CheckEquals(2, FSet.TabIndex, 'an item inserted before it: the selection stays on B');
  CheckEquals(1, FChanges, 'TabIndex moved: OnChange');
  b.Index := 3;
  CheckEquals(3, FSet.TabIndex, 'B moved: the selection with it');
  FSet.TabItems.Delete(0);
  CheckEquals(2, FSet.TabIndex, 'an item before it deleted');
  CheckTrue(FSet.TabItems[FSet.TabIndex] = b, 'still B');
  FChanges := 0;
  FSet.TabItems[0].Caption := 'A1';
  CheckEquals(0, FChanges, 'renaming another tab changes no selection');
  b.Free;
  CheckEquals(1, FSet.TabIndex, 'B, the last tab, gone: the last tab now');
  CheckEquals(1, FChanges, 'and that is a change of the selection');
end;

procedure TTabItemsTest.TheItemsCarryWhatTheStripDrawsPerTab;
var
  coll: TTyImageCollection;
  list: TTyVirtualImageList;
  bmp: TBGRABitmap;
begin
  Build;
  FSet.TabItems[0].Hint := 'first';
  CheckEquals('first', FSet.TabState(0).Hint, 'Hint');
  FSet.TabItems[1].Width := 140;
  CheckEquals(140, RW(FSet.TabRect(1)), 'Width');
  FSet.TabItems[2].Modified := True;
  CheckTrue(FSet.TabSlotMark(2) = tsmModified, 'Modified: the dot');
  FSet.TabItems[2].Modified := False;
  FSet.TabItems[2].Pinned := True;
  CheckTrue(FSet.TabSlotMark(2) = tsmPin, 'Pinned: the pin');
  FSet.TabItems[2].Pinned := False;
  FSet.TabItems[0].Preview := True;
  CheckTrue(FSet.TabState(0).Preview, 'Preview');
  FSet.TabsClosable := True;
  Check(not IsRectEmpty(FSet.TabSlotRect(1)), 'TabsClosable: a close button');
  FSet.TabItems[1].Closable := False;
  CheckTrue(IsRectEmpty(FSet.TabSlotRect(1)), 'Closable False: none on that tab');
  Check(not IsRectEmpty(FSet.TabSlotRect(0)), 'the others keep theirs');
  { the icon: by name, against the set's Images -- the library's image rule }
  coll := TTyImageCollection.Create(FForm);
  bmp := TBGRABitmap.Create(16, 16, BGRA(0, 0, 0, 255));
  try
    coll.AddBitmap('dot', bmp);
    coll.AddBitmap('box', bmp);
  finally
    bmp.Free;
  end;
  list := TTyVirtualImageList.Create(FForm);
  list.Collection := coll;
  list.Names.Add('dot');
  list.Names.Add('box');
  FSet.Images := list;
  FSet.TabItems[1].ImageName := 'box';
  CheckEquals(1, FSet.TabImageIndex(1), 'ImageName resolves against Images');
  FSet.TabItems[2].ImageIndex := 0;
  CheckEquals('dot', FSet.TabItems[2].ImageName, 'ImageIndex becomes the durable name');
  CheckEquals(0, FSet.TabImageIndex(2), 'and draws that icon');
  CheckEquals(-1, FSet.TabImageIndex(0), 'no icon by default');
end;

procedure TTabItemsTest.HidingTheCurrentItemMovesTheSelection;
begin
  Build;
  FSet.TabIndex := 1;
  FSet.TabItems[1].Visible := False;
  CheckEquals(0, RW(FSet.TabRect(1)), 'a hidden item takes no room');
  CheckEquals(2, FSet.TabIndex, 'hiding the current tab moves the selection to the next');
  FSet.TabItems[2].Visible := False;
  CheckEquals(0, FSet.TabIndex, 'and back to the previous when there is no next');
end;

procedure TTabItemsTest.OnGetTabStateStillHasTheLastWord;
var
  probe: TWidthProbe;
begin
  Build;
  FSet.TabItems[1].Width := 150;
  probe := TWidthProbe.Create;
  try
    probe.Caption := 'B';
    probe.Width := 90;
    FSet.OnGetTabState := @probe.Handle;
    CheckEquals(90, RW(FSet.TabRect(1)), 'the event over the item');
    FSet.OnGetTabState := nil;
    CheckEquals(150, RW(FSet.TabRect(1)), 'the item without it');
  finally
    probe.Free;
  end;
end;

procedure TTabItemsTest.OwnsObjectsFreesATabsObjectWhenItGoes;
var
  keep, other: TCountedObject;
  sl: TStringList;
begin
  Build;
  TStringList(FSet.Tabs).OwnsObjects := True;   // the cast code written for TStrings Tabs makes
  FSet.Tabs.Objects[0] := Counted;
  FSet.Tabs.Objects[1] := Counted;
  FSet.Tabs.AddObject('D', Counted);
  FSet.RemoveTabForTest(1);                     // the close button's road
  CheckEquals(1, FFreed, 'a closed tab''s object is freed');
  FSet.Tabs.Delete(0);
  CheckEquals(2, FFreed, 'a deleted one''s too');
  FreeAndNil(FForm);                            // the set goes with its form
  FSet := nil;
  CheckEquals(3, FFreed, 'and the rest with the set');
  { an edit that hands a tab's object to another tab does not free it with the tab it left }
  Build;
  TStringList(FSet.Tabs).OwnsObjects := True;
  keep := Counted;
  other := Counted;
  FSet.Tabs.Objects[0] := keep;
  FSet.Tabs.Objects[1] := other;
  sl := TStringList.Create;
  try
    sl.AddObject('B', keep);         // A's object, now B's; A goes
    FSet.Tabs.Assign(sl);
  finally
    sl.Free;
  end;
  CheckEquals('B,', Caps, 'one tab left');
  Check(FSet.Tabs.Objects[0] <> other, 'the displaced data is no longer attached');
  Check(FSet.Tabs.Objects[0] = keep, 'B has it');
  CheckEquals(1, FFreed, 'the displaced object was freed by Assign');
end;

procedure TTabItemsTest.SortReordersTheItems;
var
  b: TTyTabItem;
begin
  Build;
  FSet.Tabs.Text := 'Pear' + LineEnding + 'Apple' + LineEnding + 'Fig';
  FSet.TabIndex := 0;
  b := FSet.TabItems[0];
  TStringList(FSet.Tabs).Sort;
  CheckEquals('Apple,Fig,Pear,', Caps, 'sorted');
  CheckEquals(2, FSet.TabIndex, 'the selection stays on its tab');
  CheckTrue(FSet.TabItems[2] = b, 'the items moved, they were not made again');
end;

procedure TTabItemsTest.ReplacingTabsFreesOwnedObjectsThatLeave;
var
  previous: TTyTabItem;
  sl: TStringList;
begin
  Build;
  previous := FSet.TabItems[1];
  previous.Width := 123;
  TStringList(FSet.Tabs).OwnsObjects := True;
  FSet.Tabs.Objects[0] := Counted;
  FSet.Tabs.Objects[1] := Counted;
  FSet.Tabs.Objects[2] := Counted;
  FSet.Tabs.Text := FSet.Tabs.Text;
  CheckEquals(3, FFreed, 'Text frees the old owned objects, even on matching captions');
  CheckTrue(FSet.TabItems[1] = previous, 'Text keeps the matching item');
  CheckEquals(123, FSet.TabItems[1].Width, 'Text keeps per-tab settings');
  FSet.Tabs.Objects[0] := Counted;
  sl := TStringList.Create;
  try
    sl.Add('A');
    sl.Add('B');
    FSet.Tabs.Assign(sl);
    CheckEquals(4, FFreed, 'Assign frees the remaining displaced object');
  finally
    sl.Free;
  end;
end;

procedure TTabItemsTest.AStreamAndCommaTextReleaseOwnedObjects;
var
  data: TStringStream;
begin
  Build;
  TStringList(FSet.Tabs).OwnsObjects := True;
  FSet.Tabs.Objects[0] := Counted;
  FSet.Tabs.CommaText := 'A,B,C';
  CheckEquals(1, FFreed, 'CommaText frees an owned object on a retained caption');
  FSet.Tabs.Objects[0] := Counted;
  data := TStringStream.Create('A' + LineEnding + 'B' + LineEnding + 'C');
  try
    FSet.Tabs.LoadFromStream(data);
    CheckEquals(2, FFreed, 'LoadFromStream frees an owned object on a retained caption');
  finally
    data.Free;
  end;
end;

procedure TTabItemsTest.AStringsUpdateExposesLiveItems;
begin
  Build;
  TStringList(FSet.Tabs).OwnsObjects := True;
  FSet.Tabs.Objects[0] := Counted;
  FSet.Tabs.BeginUpdate;
  try
    FSet.Tabs.Clear;
    FSet.Tabs.Add('A');
    FSet.Tabs.BeginUpdate;
    try
      FSet.TabItems.Add.Caption := 'New';
      FSet.Tabs.Add('X');
      CheckEquals(3, FSet.TabCountForTest, 'the strip sees every edit immediately');
      CheckEquals('X', FSet.TabItems[2].Caption, 'the collection sees a string added in the batch');
      FSet.TabIndex := 2;
      CheckEquals(2, FSet.TabIndex, 'the new tab can be selected inside the batch');
    finally
      FSet.Tabs.EndUpdate;
    end;
    CheckEquals(1, FFreed, 'Clear frees its owned object inside the batch');
  finally
    FSet.Tabs.EndUpdate;
  end;
  CheckEquals('A,New,X,', Caps, 'edits from both APIs stay in order');
  CheckEquals(2, FSet.TabIndex, 'the explicit selection survives the batch');
end;

procedure TTabItemsTest.BatchedEditsCoalesceSelectionChanges;
begin
  Build;
  FSet.TabIndex := 1;
  FChanges := 0;
  FSet.Tabs.BeginUpdate;
  try
    FSet.Tabs.Insert(0, 'X');
    FSet.Tabs.Insert(0, 'Y');
    CheckEquals(3, FSet.TabIndex, 'the selection follows its item throughout the batch');
    CheckEquals(0, FChanges, 'insertion does not emit the selection change yet');
  finally
    FSet.Tabs.EndUpdate;
  end;
  CheckEquals(1, FChanges, 'one change at the end of the batch');
  CheckEquals('B', FSet.Tabs[FSet.TabIndex], 'the original tab is still selected');
end;

procedure TTabItemsTest.SortedFindUsesTheLiveItems;
var
  strings: TStringList;
  idx: Integer;
begin
  Build;
  strings := TStringList(FSet.Tabs);
  strings.Text := 'Pear' + LineEnding + 'Apple' + LineEnding + 'Fig';
  strings.Sorted := True;
  CheckEquals('Apple,Fig,Pear,', Caps, 'Sorted sorts the captions');
  CheckEquals(1, strings.IndexOf('Fig'), 'IndexOf reads the live collection');
  CheckTrue(strings.Find('Fig', idx), 'Find reads the same collection');
  CheckEquals(1, idx, 'Find returns the matching index');
  strings.Add('Cherry');
  CheckEquals('Apple,Cherry,Fig,Pear,', Caps, 'adding through a sorted view keeps the order');
  FSet.TabItems.Add.Caption := 'Berry';
  CheckEquals(4, strings.IndexOf('Berry'), 'Find still works after direct collection edits');
end;

procedure TTabItemsTest.CollectionExchangeCarriesTheSelection;
var
  item: TTyTabItem;
begin
  Build;
  FSet.TabIndex := 0;
  item := FSet.TabItems[0];
  FSet.OnChange := @Changed;
  FSet.TabItems.Exchange(0, 2);
  CheckEquals('C,B,A,', Caps, 'the items exchanged');
  CheckEquals(2, FSet.TabIndex, 'the index follows its item');
  CheckTrue(FSet.TabItems[FSet.TabIndex] = item, 'the selected item stays selected');
  CheckEquals(1, FChanges, 'the selection change is reported once');
end;

procedure TTabItemsTest.SelectAllAndSelCountSkipHiddenTabs;
begin
  Build;
  FSet.MultiSelect := True;
  FSet.TabIndex := 0;
  FSet.TabItems[2].Visible := False;
  FSet.SelectAll;
  CheckEquals(2, FSet.SelCount, 'SelectAll counts only visible tabs');
  CheckFalse(FSet.Selected[2], 'the hidden tab was not selected');
  FSet.TabItems[2].Visible := True;
  CheckFalse(FSet.Selected[2], 'showing the tab does not extend the old selection');
  FSet.TabItems[1].Visible := False;
  CheckEquals(1, FSet.SelCount, 'a subsequently hidden tab does not count');
end;

procedure TTabItemsTest.AFormStoresTheItemsAndNotTheStrings;
var
  txt: string;
  back: TTyTabSet;
  bin: TMemoryStream;
begin
  Build;
  FSet.TabItems[1].Width := 150;
  FSet.TabItems[1].Hint := 'bee';
  FSet.TabItems[2].Visible := False;
  FSet.TabItems[2].Tag := 7;
  txt := Streamed(FSet);
  Check(Pos('TabItems = <', txt) > 0, 'the collection is stored: ' + txt);
  Check(Pos('Width = 150', txt) > 0, 'with what was set on an item');
  CheckEquals(0, Pos('Tabs.Strings', txt), 'and not the strings as well');
  back := TTyTabSet.Create(nil);
  bin := TMemoryStream.Create;
  try
    bin.WriteComponent(FSet);
    bin.Position := 0;
    bin.ReadComponent(back);
    CheckEquals(3, back.TabItems.Count, 'read back: three items');
    CheckEquals('B', back.TabItems[1].Caption, 'their captions');
    CheckEquals(150, back.TabItems[1].Width, 'their widths');
    CheckEquals('bee', back.TabItems[1].Hint, 'their hints');
    CheckFalse(back.TabItems[2].Visible, 'their visibility');
    CheckEquals(7, back.TabItems[2].Tag, 'their tags');
    CheckEquals('A', back.Tabs[0], 'and Tabs reads them');
  finally
    bin.Free;
    back.Free;
  end;
  FSet.TabItems.Clear;
  CheckEquals(0, Pos('TabItems', Streamed(FSet)), 'no tabs: nothing stored');
end;

procedure TTabItemsTest.AFormWrittenWithTabsStringsStillLoads;
const
  Old = 'object TabSet1: TTyTabSet' + LineEnding +
        '  Tabs.Strings = (' + LineEnding +
        '    ''One''' + LineEnding +
        '    ''Two''' + LineEnding +
        '    ''Three''' + LineEnding +
        '  )' + LineEnding +
        '  TabIndex = 1' + LineEnding +
        'end' + LineEnding;
var
  txt, bin: TMemoryStream;
  s: TTyTabSet;
  Old2: string;
begin
  txt := TMemoryStream.Create;
  bin := TMemoryStream.Create;
  s := TTyTabSet.Create(nil);
  try
    txt.Write(Old[1], Length(Old));
    txt.Position := 0;
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(s);
    CheckEquals(3, s.TabItems.Count, 'the strings became items');
    CheckEquals('Two', s.TabItems[1].Caption, 'in order');
    CheckEquals(1, s.TabIndex, 'and the selection loaded with them');
    bin.Clear;
    bin.WriteComponent(s);
    bin.Position := 0;
    txt.Clear;
    ObjectBinaryToText(bin, txt);
    SetString(Old2, PChar(txt.Memory), txt.Size);
    Check(Pos('Tabs.Strings', Old2) > 0, 'caption-only tabs still use the legacy stream');
    CheckEquals(0, Pos('TabItems', Old2), 'only the legacy stream');
    Check(Pos('TabIndex = 1', Old2) > 0, 'the selected tab still streams');
  finally
    s.Free;
    bin.Free;
    txt.Free;
  end;
end;

procedure TTabItemsTest.InheritedCaptionTabsCanResetPerTabSettings;
var
  parentTabs, childTabs, loadedTabs: TTyTabSet;
  parentStream, childStream: TMemoryStream;
begin
  parentTabs := TTyTabSet.Create(nil);
  childTabs := TTyTabSet.Create(nil);
  loadedTabs := TTyTabSet.Create(nil);
  parentStream := TMemoryStream.Create;
  childStream := TMemoryStream.Create;
  try
    parentTabs.Name := 'TabSet1';
    parentTabs.Tabs.Add('First');
    parentTabs.TabItems[0].Width := 130;
    parentTabs.TabIndex := 0;
    parentStream.WriteComponent(parentTabs);
    parentStream.Position := 0;
    parentStream.ReadComponent(childTabs);
    childTabs.TabItems[0].Width := 0;
    childStream.WriteDescendent(childTabs, parentTabs);

    parentStream.Position := 0;
    parentStream.ReadComponent(loadedTabs);
    childStream.Position := 0;
    childStream.ReadComponent(loadedTabs);
    CheckEquals('First', loadedTabs.Tabs[0], 'the inherited caption stays');
    CheckEquals(0, loadedTabs.TabItems[0].Width, 'the descendant resets the width');
    CheckEquals(0, loadedTabs.TabIndex, 'the inherited selection stays');
  finally
    childStream.Free;
    parentStream.Free;
    loadedTabs.Free;
    childTabs.Free;
    parentTabs.Free;
  end;
end;

procedure TTabItemsTest.ALinkedControlIsForgottenWhenItGoes;
var
  pnl: TPanel;
begin
  Build;
  pnl := TPanel.Create(nil);   // owned by nobody: only the free notification can tell
  FSet.TabItems[0].Control := pnl;
  Check(FSet.TabItems[0].Control = pnl, 'linked');
  pnl.Free;
  Check(FSet.TabItems[0].Control = nil, 'the control went: the item forgot it');
end;

procedure TTabItemsTest.TheStripEndButtonsHaveTooltips;
var
  r, br: TRect;
  p: TPoint;
begin
  Build;
  FSet.Hint := 'strip';
  FSet.ShowAddTabButton := True;
  FSet.ShowTabsMenuButton := True;
  br := FSet.TabButtonRect(tbkAdd);
  CheckEquals(rsTyTabNewTabHint, AskHint(Mid(br), r), 'the new-tab button says so');
  CheckTrue(EqualRect(br, r), 'and asks again on leaving it');
  br := FSet.TabButtonRect(tbkMenu);
  CheckEquals(rsTyTabAllTabsHint, AskHint(Mid(br), r), 'the all-tabs button says so');
  CheckTrue(EqualRect(br, r), 'and asks again on leaving it (menu)');
  p := Point(FSet.TabRect(2).Right + 20, 14);
  CheckEquals('strip', AskHint(p, r), 'off the tabs and the buttons: the strip''s own hint');
  CheckFalse(PtInRect(r, Mid(FSet.TabButtonRect(tbkAdd))),
    'and the pointer reaching a button asks again');
end;

{ TTabTitleBarHandOffTest }

procedure TTabTitleBarHandOffTest.SetUp;
begin
  FBarLog := TMouseLog.Create;
  FSetLog := TMouseLog.Create;
end;

procedure TTabTitleBarHandOffTest.TearDown;
begin
  FreeAndNil(FForm);
  FBar := nil;
  FSet := nil;
  FreeAndNil(FBarLog);
  FreeAndNil(FSetLog);
end;

procedure TTabTitleBarHandOffTest.Build(AInPanel: Boolean);
var
  panel: TTyPanel;
begin
  FForm := TVclBarForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 800, 400);
  FBar := TTyTitleBar.Create(FForm);   // owned by the form: it becomes its title bar
  FBar.Parent := FForm;
  FBar.SetBounds(0, 0, 800, 36);
  FSet := TVclTabSet.Create(FForm);
  if AInPanel then
  begin
    panel := TTyPanel.Create(FForm);
    panel.Parent := FBar;
    panel.SetBounds(50, 0, 500, 36);
    FSet.Parent := panel;
    FSet.SetBounds(20, 3, 400, 30);
  end
  else
  begin
    FSet.Parent := FBar;
    FSet.SetBounds(100, 3, 400, 30);
  end;
  FSet.Font.PixelsPerInch := 96;
  FSet.TabHeight := 28;
  FSet.Tabs.Add('One');
  FSet.Tabs.Add('Two');
  FSet.TabIndex := 0;
  FBar.OnMouseDown := @FBarLog.Down;
  FBar.OnMouseMove := @FBarLog.Move;
  FBar.OnMouseUp := @FBarLog.Up;
  FBar.OnDblClick := @FBarLog.DblClicked;
  FSet.OnMouseDown := @FSetLog.Down;
  FSet.OnMouseMove := @FSetLog.Move;
  FSet.OnMouseUp := @FSetLog.Up;
  FSet.OnClick := @FSetLog.Clicked;
  FSet.OnDblClick := @FSetLog.DblClicked;
end;

function TTabTitleBarHandOffTest.Empty: TPoint;
begin
  Result := Point(FSet.TabRect(1).Right + 30, 14);
end;

function TTabTitleBarHandOffTest.OnBar(const P: TPoint): TPoint;
var
  c: TControl;
begin
  Result := P;
  c := FSet;
  while (c <> nil) and (c <> FBar) do
  begin
    Inc(Result.X, c.Left);
    Inc(Result.Y, c.Top);
    c := c.Parent;
  end;
end;

procedure TTabTitleBarHandOffTest.AnEmptyPressIsTheTitleBarsAndDragsTheWindow;
var
  p: TPoint;
begin
  Build;
  p := Empty;
  CheckFalse(FForm.Dragging, 'setup: no drag');
  FSet.Press(p);
  CheckEquals(1, FBarLog.Downs, 'the title bar heard the press');
  CheckEquals(OnBar(p).X, FBarLog.LastX, 'at the point it was, in the bar''s coordinates');
  CheckEquals(OnBar(p).Y, FBarLog.LastY, 'at the point it was, in the bar''s coordinates (y)');
  CheckEquals(0, FSetLog.Downs, 'the strip did not');
  CheckTrue(FForm.Dragging, 'the window drags from the empty part');
  FSet.ClickEvent;
  CheckEquals(0, FSetLog.Clicks, 'and no OnClick of the strip''s');
  FSet.Release(p);
  CheckEquals(1, FBarLog.Ups, 'the release is the bar''s');
  CheckEquals(0, FSetLog.Ups, 'not the strip''s');
  CheckFalse(FForm.Dragging, 'released: no more drag');
  CheckEquals(0, FSet.TabIndex, 'and no tab changed');
end;

procedure TTabTitleBarHandOffTest.TheMovesAndTheReleaseFollowThePress;
var
  p: TPoint;
begin
  Build;
  p := Empty;
  FSet.Press(p);
  FSet.MoveTo(Point(p.X + 10, p.Y), [ssLeft]);
  CheckEquals(1, FBarLog.Moves, 'a move with the button held is the bar''s');
  CheckEquals(OnBar(p).X + 10, FBarLog.LastX, 'where it moved to');
  CheckEquals(0, FSetLog.Moves, 'not the strip''s');
  FSet.Release(p);
  FSet.MoveTo(p);
  CheckEquals(1, FBarLog.Moves, 'after the release the moves are the strip''s again');
  CheckEquals(1, FSetLog.Moves, 'the strip''s');
  { a release the system move loop swallowed: the next move without the button ends it }
  FSet.Press(p);
  FSet.MoveTo(Point(p.X + 3, p.Y));
  CheckEquals(1, FBarLog.Moves, 'no button held: the bar''s gesture is over');
  CheckEquals(2, FSetLog.Moves, 'and the strip hears its moves');
end;

procedure TTabTitleBarHandOffTest.ADoubleClickOnTheEmptyPartMaximizes;
var
  p: TPoint;
begin
  Build;
  p := Empty;
  CheckFalse(FForm.Maximized, 'setup: not maximized');
  FSet.Press(p);
  FSet.Release(p);
  FSet.Press(p, [ssDouble]);
  FSet.DoubleClick;
  FSet.Release(p);
  CheckTrue(FForm.Maximized, 'a double click on the empty part maximizes the window');
  CheckEquals(1, FBarLog.DblClicks, 'the bar''s OnDblClick');
  CheckEquals(0, FSetLog.DblClicks, 'not the strip''s');
end;

{$IFDEF LCLWin32}
procedure TTabTitleBarHandOffTest.TheResizeCursorFollowsTheEmptyTopEdge;
var
  p: TPoint;
begin
  Build;
  FForm.BorderStyle := bsSizeable;
  FSet.Cursor := crCross;
  p := Empty;
  FSet.MoveTo(Point(p.X, 0));
  CheckEquals(Ord(crSizeNS), Ord(FSet.Cursor), 'the top resize zone supplies the cursor');
  FSet.MoveTo(p);
  CheckEquals(Ord(crCross), Ord(FSet.Cursor), 'off the resize zone the original cursor returns');
  FSet.MoveTo(Point(p.X, 0));
  FSet.Leave;
  CheckEquals(Ord(crCross), Ord(FSet.Cursor), 'leaving the strip releases the cursor');
end;

procedure TTabTitleBarHandOffTest.HandOffThroughLCLMouseMessages;
var
  p: TPoint;
  coords: LPARAM;
begin
  Build;
  FSet.HandleNeeded;
  p := Empty;
  coords := LPARAM(p.X or (p.Y shl 16));
  FSet.Perform(LM_LBUTTONDOWN, MK_LBUTTON, coords);
  CheckEquals(1, FBarLog.Downs, 'LCL delivers the press through to the bar');
  FSet.Perform(LM_LBUTTONUP, 0, coords);
  CheckEquals(1, FBarLog.Ups, 'LCL delivers the release through to the bar');
  CheckEquals(0, FSetLog.Clicks, 'LCL Click before MouseUp is suppressed');
  FSet.Perform(LM_LBUTTONDBLCLK, MK_LBUTTON, coords);
  CheckEquals(1, FBarLog.DblClicks, 'LCL delivers the double click through to the bar');
  CheckTrue(FBarLog.CaptureOnDoubleClick <> FSet, 'capture released before the bar maximizes');
  CheckEquals(0, FSetLog.DblClicks, 'the strip does not receive the double click');
end;
{$ENDIF}

procedure TTabTitleBarHandOffTest.APressOnATabStaysWithTheStrip;
var
  p: TPoint;
begin
  Build;
  p := Point(FSet.TabRect(1).Left + 4, 14);
  FSet.Press(p);
  CheckEquals(1, FSet.TabIndex, 'the tab is selected');
  CheckEquals(1, FSetLog.Downs, 'the strip heard it');
  CheckEquals(0, FBarLog.Downs, 'the bar did not');
  CheckFalse(FForm.Dragging, 'no window drag');
  FSet.Release(p);
  CheckEquals(0, FBarLog.Ups, 'nor the release');
end;

procedure TTabTitleBarHandOffTest.TheButtonsAndTheBandBelowTheTabs;
var
  p: TPoint;
begin
  Build;
  FSet.ShowAddTabButton := True;
  p := Mid(FSet.TabButtonRect(tbkAdd));
  FSet.Press(p);
  FSet.Release(p);
  CheckEquals(0, FBarLog.Downs, 'a strip-end button is the strip''s');
  CheckEquals(3, FSet.Tabs.Count, 'and it works');
  { below the band: the strip has nothing there }
  FSet.Height := 34;
  p := Point(10, 31);
  FSet.Press(p);
  CheckEquals(1, FBarLog.Downs, 'under the band is the strip''s empty part too');
  FSet.Release(p);
end;

procedure TTabTitleBarHandOffTest.ThroughAPanelToo;
var
  p: TPoint;
begin
  Build(True);
  p := Empty;
  FSet.Press(p);
  CheckEquals(1, FBarLog.Downs, 'a strip in a panel in the bar');
  CheckEquals(50 + 20 + p.X, FBarLog.LastX, 'the point through both');
  CheckEquals(3 + p.Y, FBarLog.LastY, 'the point through both (y)');
  FSet.Release(p);
end;

procedure TTabTitleBarHandOffTest.OffATitleBarNothingChanges;
var
  p: TPoint;
begin
  Build;
  FSet.Parent := FForm;
  p := Empty;
  FSet.Press(p);
  CheckEquals(1, FSetLog.Downs, 'off a title bar the strip has the press');
  CheckEquals(0, FBarLog.Downs, 'the bar has nothing to do with it');
  CheckFalse(FForm.Dragging, 'no drag');
  FSet.Release(p);
end;

procedure TTabTitleBarHandOffTest.TheSwitchTurnsItOff;
var
  p: TPoint;
begin
  Build;
  FSet.BackgroundHitTestTransparent := False;
  p := Empty;
  FSet.Press(p);
  CheckEquals(1, FSetLog.Downs, 'off: the strip has the press');
  CheckEquals(0, FBarLog.Downs, 'off: the bar does not');
  FSet.Release(p);
end;

procedure TTabTitleBarHandOffTest.TheDefaults;
var
  pager: TTyPageControl;
  info: PPropInfo;
begin
  Build;
  CheckTrue(FSet.BackgroundHitTestTransparent, 'a tab set hands its empty part on');
  info := GetPropInfo(FSet, 'BackgroundHitTestTransparent');
  Check(info <> nil, 'published on TTyTabSet');
  CheckEquals(Ord(True), info^.Default, 'with True as its default');
  pager := TTyPageControl.Create(FForm);
  Check(GetPropInfo(pager, 'BackgroundHitTestTransparent') = nil, 'not on a page control');
end;

initialization
  RegisterTest(TTabWidthTest);
  RegisterTest(TTabOwnerDrawTest);
  RegisterTest(TTabButtonsTest);
  RegisterTest(TTabMultiSelectTest);
  RegisterTest(TTabItemsTest);
  RegisterTest(TTabTitleBarHandOffTest);
end.
