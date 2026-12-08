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
  Classes, SysUtils, Types, Math, TypInfo, Controls, Forms, Graphics, LCLType, Menus, StdCtrls,
  BGRABitmap, BGRABitmapTypes, ComCtrls,
  fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Painter,
  tyControls.TabStrip, tyControls.PageControl, tyControls.TabSheet, tyControls.TabSet;
type
  { TTyTabSet with its paint, mouse and keys reachable. }
  TVclTabSet = class(TTyTabSet)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Press(const APt: TPoint; AShift: TShiftState = []; ABtn: TMouseButton = mbLeft);
    procedure Release(const APt: TPoint; AShift: TShiftState = []; ABtn: TMouseButton = mbLeft);
    procedure MoveTo(const APt: TPoint; AShift: TShiftState = []);
    procedure Leave;
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure DoubleClick;
    procedure ClickEvent;
    function  Band: Integer;
  end;

  TVclPager = class(TTyPageControl)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function  Band: Integer;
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

{ TVclPager }

procedure TVclPager.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

function TVclPager.Band: Integer;
begin
  Result := BandThicknessPx;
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

initialization
  RegisterTest(TTabWidthTest);
  RegisterTest(TTabOwnerDrawTest);
end.
