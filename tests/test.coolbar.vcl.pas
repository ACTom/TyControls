unit test.coolbar.vcl;
{$mode objfpc}{$H+}

{ #478: what a cool bar still lacked against VCL's TCoolBar.

  * A band icon: TTyCoolBand.ImageName / ImageIndex from the bar's Images, drawn between the
    gripper and the caption, with room reserved for it in the band's lead.
  * FixedOrder (the LCL's TCoolBar.FixedOrder): a gripper drag never moves a band; it still
    resizes.
  * A chevron (ShowChevron, the rebar's RBBS_USECHEVRON): a band whose content does not fit
    gets one at its trailing end; for a tool bar it drops a menu of the hidden buttons, and
    choosing an item clicks the button. OnChevronClick can take the click instead.

  The form has no handle, so nothing is laid out by itself: Pack runs the bar's alignment, and
  the tool bars' buttons are placed by hand where a tool bar would put them. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Graphics, Forms, Controls, Menus, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Panel,
  tyControls.ImageCollection, tyControls.ImageDraw, tyControls.ToolBar,
  tyControls.ControlBar, tyControls.CoolBar;

type
  TCoolVclProbe = class(TTyCoolBar)
  public
    function LeadPx(ACtl: TControl): Integer;
    function GripPx: Integer;
    procedure Pack;
    procedure PaintBandsTo(ACanvas: TCanvas);
    procedure Down(X, Y: Integer);
    procedure MoveTo(X, Y: Integer);
    procedure Up(X, Y: Integer);
    procedure Chevron(ABand: TTyCoolBand);
    function ControlBarGrip(X, Y: Integer): TControl;
    function RowAt(X, Y: Integer): Integer;
    function RowOf(ACtl: TControl): Integer;
  end;

  TCoolBarVclTest = class(TTestCase)
  private
    FForm: TForm;
    FBar: TCoolVclProbe;
    FClicks: Integer;
    FClickedBy: TObject;
    FChevronBand: TTyCoolBand;
    function SquareList(const ANames: array of string; AColor: TBGRAPixel): TTyVirtualImageList;
    function Panel(AW: Integer): TControl;
    function ToolBarWith(ACount, AButtonW: Integer): TTyToolBar;
    procedure CountClick(Sender: TObject);
    procedure TakeChevron(Sender: TObject; ABand: TTyCoolBand; var AHandled: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the icon }
    procedure ABandWithoutAnIconLeadsWithItsGripper;
    procedure AnIconWidensTheLead;
    procedure AnIconAndACaptionBothFit;
    procedure AnIndexBeforeTheListBecomesItsName;
    procedure TheIconIsPaintedPastTheGripper;
    procedure AFreedListIsLetGo;
    { FixedOrder }
    procedure WithoutFixedOrderADragDownMovesTheBand;
    procedure FixedOrderRefusesTheMove;
    procedure FixedOrderStillResizes;
    procedure TheControlBarsDragIsNotACoolBars;
    { a tool bar in a band: it sizes itself, and its row grows to it }
    procedure ABandsToolBarKeepsItsHeight;
    procedure ARowBelowATallBandStartsBelowIt;
    procedure ABandsRowIsCountedOffTheLayout;
    procedure AVerticalBarLaysTheToolBarOutItself;
    procedure ThePackerGrowsARowToABandOfItsOwnHeight;
    { the chevron }
    procedure NoChevronUnlessAsked;
    procedure AnOverflowingToolBarGetsAChevron;
    procedure AToolBarThatFitsGetsNone;
    procedure TheChevronIsNoBand;
    procedure TheMenuListsTheHiddenButtons;
    procedure ChoosingAnItemClicksTheButton;
    procedure OnChevronClickCanTakeIt;
    procedure AControlThatAsksForMoreRoomOverflows;
    { the form file }
    procedure AFormKeepsTheNewProperties;
  end;

implementation

type
  { A tool bar's own layout pass, as the LCL runs it once the bar is shown. }
  TToolBarLayout = class(TTyToolBar)
  public
    procedure RunOwnLayout;
  end;

  TWidePanel = class(TTyPanel)
  protected
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
  end;

procedure TWidePanel.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
begin
  PreferredWidth := 400;
  PreferredHeight := 20;
end;

procedure TToolBarLayout.RunOwnLayout;
var
  r: TRect;
begin
  r := ClientRect;
  AlignControls(nil, r);
end;

{ TCoolVclProbe }

function TCoolVclProbe.LeadPx(ACtl: TControl): Integer;
begin
  Result := BandLeadPx(ACtl);
end;

function TCoolVclProbe.GripPx: Integer;
begin
  Result := GripperWidthPx;
end;

procedure TCoolVclProbe.Pack;
var
  r: TRect;
begin
  r := Rect(0, 0, Width, Height);
  AlignControls(nil, r);
end;

procedure TCoolVclProbe.PaintBandsTo(ACanvas: TCanvas);
var
  P: TTyPainter;
begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, Rect(0, 0, Width, Height), Font.PixelsPerInch, IsRightToLeft);
    PaintGrippers(P, CurrentStyle, 1, BandHeight, GripPx, BandSpacing);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TCoolVclProbe.Down(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
end;

procedure TCoolVclProbe.MoveTo(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure TCoolVclProbe.Up(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

function TCoolVclProbe.ControlBarGrip(X, Y: Integer): TControl;
begin
  Result := BandGripAt(X, Y);
end;

function TCoolVclProbe.RowAt(X, Y: Integer): Integer;
begin
  Result := RowOrdinalOfPoint(X, Y);
end;

function TCoolVclProbe.RowOf(ACtl: TControl): Integer;
begin
  Result := RowOrdinalOfBand(ACtl.BoundsRect);
end;

procedure TCoolVclProbe.Chevron(ABand: TTyCoolBand);
begin
  DoChevronClick(ABand);
end;

{ TCoolBarVclTest }

procedure TCoolBarVclTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 300);
  FBar := TCoolVclProbe.Create(FForm);
  FBar.Parent := FForm;
  FBar.Font.PixelsPerInch := 96;
  FBar.SetBounds(0, 0, 500, 120);
  FBar.BandHeight := 40;   // room for a tool button's own floor
  FClicks := 0;
  FChevronBand := nil;
end;

procedure TCoolBarVclTest.TearDown;
begin
  FForm.Free;
end;

function TCoolBarVclTest.SquareList(const ANames: array of string;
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

function TCoolBarVclTest.Panel(AW: Integer): TControl;
begin
  Result := TTyPanel.Create(FBar);
  Result.Parent := FBar;
  Result.SetBounds(0, 0, AW, 26);
end;

{ A tool bar AButtonW * ACount of buttons wide in content, its buttons placed in one row from
  the left as the tool bar would place them. }
function TCoolBarVclTest.ToolBarWith(ACount, AButtonW: Integer): TTyToolBar;
var
  i: Integer;
  b: TTyToolButton;
begin
  Result := TTyToolBar.Create(FBar);
  Result.Parent := FBar;
  Result.SetBounds(0, 0, 100, 26);
  for i := 0 to ACount - 1 do
  begin
    b := TTyToolButton.Create(Result);
    b.Name := 'B' + IntToStr(i + 1);
    b.Caption := '';                         // the name gave it one
    b.Hint := 'Item ' + IntToStr(i + 1);   // no caption: the menu reads the hint
    b.Parent := Result;
    b.OnClick := @CountClick;
  end;
end;

procedure TCoolBarVclTest.CountClick(Sender: TObject);
begin
  Inc(FClicks);
  FClickedBy := Sender;
end;

procedure TCoolBarVclTest.TakeChevron(Sender: TObject; ABand: TTyCoolBand; var AHandled: Boolean);
begin
  FChevronBand := ABand;
  AHandled := True;
end;

{ ---- the icon ---- }

procedure TCoolBarVclTest.ABandWithoutAnIconLeadsWithItsGripper;
var
  c: TControl;
begin
  c := Panel(100);
  FBar.Bands.FindBand(c);
  FBar.SetBandWidth(c, 100);
  FBar.Pack;
  AssertEquals('the lead is the gripper', FBar.GripPx, FBar.LeadPx(c));
  AssertEquals('no list: no icon', -1, FBar.Bands.FindBand(c).DrawnImageIndex);
end;

procedure TCoolBarVclTest.AnIconWidensTheLead;
var
  c: TControl;
  left0: Integer;
begin
  c := Panel(100);
  FBar.SetBandWidth(c, 100);
  FBar.Pack;
  left0 := c.Left;
  FBar.Images := SquareList(['open', 'save'], BGRA(0, 200, 0));
  FBar.Bands.FindBand(c).ImageName := 'save';
  FBar.Pack;
  AssertEquals('the band draws the second icon', 1, FBar.Bands.FindBand(c).DrawnImageIndex);
  AssertEquals('gripper + icon + gap', FBar.GripPx + TyCoolBarIconSizeDef + TyCoolBarIconGapDef,
    FBar.LeadPx(c));
  AssertEquals('and the child moved over by as much',
    left0 + TyCoolBarIconSizeDef + TyCoolBarIconGapDef, c.Left);
end;

procedure TCoolBarVclTest.AnIconAndACaptionBothFit;
var
  c: TControl;
  withIcon, textOnly: Integer;
begin
  c := Panel(100);
  FBar.ShowText := True;
  FBar.SetBandText(c, 'Tools');
  FBar.Pack;
  textOnly := FBar.LeadPx(c);
  FBar.Images := SquareList(['open'], BGRA(0, 200, 0));
  FBar.Bands.FindBand(c).ImageIndex := 0;
  FBar.Pack;
  withIcon := FBar.LeadPx(c);
  AssertEquals('the icon comes on top of the caption''s room',
    textOnly + TyCoolBarIconSizeDef + TyCoolBarIconGapDef, withIcon);
end;

procedure TCoolBarVclTest.AnIndexBeforeTheListBecomesItsName;
var
  c: TControl;
  bnd: TTyCoolBand;
  list: TTyVirtualImageList;
begin
  c := Panel(100);
  FBar.SetBandWidth(c, 100);
  bnd := FBar.Bands.FindBand(c);
  bnd.ImageIndex := 1;
  AssertEquals('no list: the index waits', 1, bnd.ImageIndex);
  AssertEquals('and draws nothing', -1, bnd.DrawnImageIndex);
  list := SquareList(['open', 'save'], BGRA(0, 200, 0));
  FBar.Images := list;
  AssertEquals('the list arrives: the index is a name', 'save', bnd.ImageName);
  list.Names.Exchange(0, 1);
  AssertEquals('the index follows the name', 0, bnd.ImageIndex);
  AssertFalse('only the name is stored', IsStoredProp(bnd, 'ImageIndex'));
end;

procedure TCoolBarVclTest.TheIconIsPaintedPastTheGripper;
var
  c: TControl;
  bmp: TBitmap;
  px: TBGRABitmap;
  x, y, green, stray: Integer;
  r: TRect;
  p: TBGRAPixel;
begin
  c := Panel(100);
  FBar.SetBandWidth(c, 100);
  FBar.Images := SquareList(['open'], BGRA(0, 200, 0));
  FBar.Bands.FindBand(c).ImageName := 'open';
  FBar.Pack;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(FBar.Width, FBar.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    FBar.PaintBandsTo(bmp.Canvas);
    px := TBGRABitmap.Create(bmp);
    try
      { The strip between the gripper and the child. }
      r := Rect(c.Left - TyCoolBarIconSizeDef - TyCoolBarIconGapDef, c.Top,
        c.Left - TyCoolBarIconGapDef, c.Top + c.Height);
      green := 0;
      stray := 0;
      for y := 0 to px.Height - 1 do
        for x := 0 to px.Width - 1 do
        begin
          p := px.GetPixel(x, y);
          if (p.green > 150) and (p.red < 60) and (p.blue < 60) then
            if PtInRect(r, Point(x, y)) then Inc(green) else Inc(stray);
        end;
      AssertTrue('the icon is there: ' + IntToStr(green), green >= 16 * 12);
      AssertEquals('and nowhere else', 0, stray);
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TCoolBarVclTest.AFreedListIsLetGo;
var
  c: TControl;
  list: TTyVirtualImageList;
begin
  c := Panel(100);
  FBar.SetBandWidth(c, 100);
  list := SquareList(['open'], BGRA(0, 200, 0));
  FBar.Images := list;
  FBar.Bands.FindBand(c).ImageName := 'open';
  FBar.Pack;
  list.Free;
  AssertTrue('dropped', FBar.Images = nil);
  FBar.Pack;
  AssertEquals('the lead is the gripper again', FBar.GripPx, FBar.LeadPx(c));
end;

{ ---- FixedOrder ---- }

procedure TCoolBarVclTest.WithoutFixedOrderADragDownMovesTheBand;
var
  a, b: TControl;
  g: TRect;
begin
  a := Panel(100);
  b := Panel(100);
  FBar.SetBandWidth(a, 100);
  FBar.SetBandWidth(b, 100);
  FBar.Pack;
  AssertEquals('setup: one row', a.Top, b.Top);
  g := FBar.BandRectFor(b);
  FBar.Down(g.Left + 2, g.Top + 5);
  FBar.MoveTo(g.Left + 2, g.Top + 60);
  FBar.Up(g.Left + 2, g.Top + 60);
  FBar.Pack;
  AssertTrue('the band went down a row', b.Top > a.Top);
end;

procedure TCoolBarVclTest.FixedOrderRefusesTheMove;
var
  a, b: TControl;
  g: TRect;
begin
  a := Panel(100);
  b := Panel(100);
  FBar.SetBandWidth(a, 100);
  FBar.SetBandWidth(b, 100);
  FBar.FixedOrder := True;
  FBar.Pack;
  g := FBar.BandRectFor(b);
  FBar.Down(g.Left + 2, g.Top + 5);
  FBar.MoveTo(g.Left + 2, g.Top + 60);
  FBar.Up(g.Left + 2, g.Top + 60);
  FBar.Pack;
  AssertEquals('the band stays on its row', a.Top, b.Top);
  AssertFalse('no break was set', FBar.BandBreak(b));
  { The leading band, whose sideways drag is a move: refused too. }
  g := FBar.BandRectFor(a);
  FBar.Down(g.Left + 2, g.Top + 5);
  FBar.MoveTo(g.Left + 250, g.Top + 5);
  FBar.Up(g.Left + 250, g.Top + 5);
  FBar.Pack;
  AssertTrue('the order is as it was', a.Left < b.Left);
end;

procedure TCoolBarVclTest.FixedOrderStillResizes;
var
  a, b: TControl;
  g: TRect;
begin
  a := Panel(100);
  b := Panel(100);
  FBar.SetBandWidth(a, 100);
  FBar.SetBandWidth(b, 100);
  FBar.FixedOrder := True;
  FBar.Pack;
  g := FBar.BandRectFor(b);
  FBar.Down(g.Left + 2, g.Top + 5);
  FBar.MoveTo(g.Left + 42, g.Top + 5);
  FBar.Up(g.Left + 42, g.Top + 5);
  FBar.Pack;
  AssertEquals('the seam moved: the band before it grew', 140, FBar.GetBandWidth(a));
end;

{ #477: a cool bar's grips drive its own drag; the control bar's must not start as well. }
procedure TCoolBarVclTest.TheControlBarsDragIsNotACoolBars;
var
  a: TControl;
  g: TRect;
begin
  a := Panel(100);
  FBar.SetBandWidth(a, 100);
  FBar.Pack;
  g := FBar.BandRectFor(a);
  AssertTrue('setup: a grip there', g.Right > g.Left);
  AssertTrue('no control bar grip', FBar.ControlBarGrip(g.Left + 2, g.Top + 5) = nil);
end;

{ A tool bar is Align = alTop by default, and an alTop tool bar grows its own height to its
  rows. The bar forced RowSize on it anyway -- the bar set 26, the tool bar set its rows' 37
  back, and on a shown form the LCL stopped it with "ChangeBounds loop detected" (3.0 does the
  same). A rebar row is as tall as its tallest band: the tool bar keeps the height it gave
  itself, its row grows to it, and the band beside it is stretched to the row. }
function MakeToolBar(AOwner: TComponent; AParent: TWinControl): TToolBarLayout;
var
  b: TTyToolButton;
  i: Integer;
begin
  Result := TToolBarLayout.Create(AOwner);
  Result.ShowCaptions := True;
  Result.Parent := AParent;
  for i := 0 to 2 do
  begin
    b := TTyToolButton.Create(Result);
    b.Caption := 'Cmd' + IntToStr(i);
    b.Parent := Result;
  end;
end;

procedure TCoolBarVclTest.ABandsToolBarKeepsItsHeight;
var
  tb: TToolBarLayout;
  pn: TTyPanel;
  h: Integer;
begin
  FBar.BandHeight := 26;
  tb := MakeToolBar(FBar, FBar);
  AssertTrue('setup: a tool bar starts top-aligned', tb.Align = alTop);
  FBar.SetBandWidth(tb, 200);
  pn := TTyPanel.Create(FBar);
  pn.Parent := FBar;
  FBar.SetBandWidth(pn, 60);
  tb.RunOwnLayout;
  h := tb.Height;
  AssertTrue('setup: with captions its rows are taller than a band', h > 26);
  FBar.Pack;
  AssertEquals('the bar leaves it the height it gave itself', h, tb.Height);
  AssertTrue('still top-aligned: it goes on sizing itself', tb.Align = alTop);
  tb.RunOwnLayout;
  AssertEquals('so its own layout changes nothing', h, tb.Height);
  FBar.Pack;
  AssertEquals('nor does the next pass of the bar', h, tb.Height);
  AssertEquals('the band beside it is on the same row', tb.Top, pn.Top);
  AssertEquals('and is stretched to the row it grew', h, pn.Height);
end;

procedure TCoolBarVclTest.ARowBelowATallBandStartsBelowIt;
var
  tb: TToolBarLayout;
  pn: TTyPanel;
  h, gap: Integer;
begin
  FBar.BandHeight := 26;
  FBar.BandSpacing := 3;
  tb := MakeToolBar(FBar, FBar);
  FBar.SetBandWidth(tb, 200);
  pn := TTyPanel.Create(FBar);
  pn.Parent := FBar;
  FBar.SetBandWidth(pn, 60);
  FBar.Bands.FindBand(pn).Break := True;
  tb.RunOwnLayout;
  FBar.Pack;
  h := tb.Height;
  AssertTrue('setup: taller than a band', h > 29);
  AssertEquals('the next row starts a spacing below the tall one', tb.Top + h + 3, pn.Top);
  AssertEquals('and is a band high', 26, pn.Height);
  { The rows are counted off the layout, not divided out of RowSize: low on the tall row is
    still that row, and the next row starts where it is drawn. }
  gap := pn.Left + 5;
  AssertEquals('low on the tall row', 0, FBar.RowAt(gap, tb.Top + h - 2));
  AssertEquals('in the gap below it', 0, FBar.RowAt(gap, tb.Top + h + 1));
  AssertEquals('on the next row', 1, FBar.RowAt(gap, pn.Top + 1));
  AssertEquals('below the last row, a row a band could be dragged onto', 2,
    FBar.RowAt(gap, pn.Top + 26 + 3 + 1));
end;

{ A tool bar that wraps is rows high -- more than a row step taller than RowSize -- so a row
  ordinal divided out of RowSize would put the band below it two rows on. The rejoin and the
  reorder compare these ordinals, so they are counted off the layout. }
procedure TCoolBarVclTest.ABandsRowIsCountedOffTheLayout;
var
  tb: TToolBarLayout;
  pn: TTyPanel;
begin
  FBar.BandHeight := 26;
  FBar.BandSpacing := 3;
  FBar.Height := 300;
  tb := MakeToolBar(FBar, FBar);
  FBar.SetBandWidth(tb, 70);    // one captioned button a row: it wraps
  pn := TTyPanel.Create(FBar);
  pn.Parent := FBar;
  FBar.SetBandWidth(pn, 60);
  FBar.Bands.FindBand(pn).Break := True;
  tb.RunOwnLayout;
  FBar.Pack;
  AssertTrue('setup: the tool bar is more than a row step taller than a band',
    tb.Height - 26 >= 29);
  AssertEquals('the tool bar''s row', 0, FBar.RowOf(tb));
  AssertEquals('the next row', 1, FBar.RowOf(pn));
end;

procedure TCoolBarVclTest.AVerticalBarLaysTheToolBarOutItself;
var
  tb: TToolBarLayout;
  w: Integer;
begin
  { Vertically a band runs DOWN its column: its height is the band's length, which the bar
    sets. A tool bar may not size its height there, so it is made alNone -- the LCL's TCoolBand
    does that to every band -- and the bar's layout stands. }
  FBar.Vertical := True;
  tb := MakeToolBar(FBar, FBar);
  FBar.SetBandWidth(tb, 150);
  FBar.Pack;
  AssertTrue('not aligned any more', tb.Align = alNone);
  w := tb.Height;
  tb.RunOwnLayout;
  AssertEquals('its own layout leaves the length alone', w, tb.Height);
  FBar.Pack;
  AssertEquals('and so does the bar', w, tb.Height);
end;

procedure TCoolBarVclTest.ThePackerGrowsARowToABandOfItsOwnHeight;
var
  r: TTyRectArray;
  sz: array of TSize;
begin
  SetLength(sz, 3);
  sz[0] := Size(50, 20);
  sz[1] := Size(50, 20);
  sz[2] := Size(50, 20);
  r := TyCoolBarPack(sz, [False, False, True], [], [40, 0, 0], 1000, 26, 10, 3);
  AssertEquals('it keeps its own height', 40, r[0].Bottom - r[0].Top);
  AssertEquals('its neighbour fills the row', 40, r[1].Bottom - r[1].Top);
  AssertEquals('on the same row', r[0].Top, r[1].Top);
  AssertEquals('the next row starts below the grown one', 43, r[2].Top);
  AssertEquals('and is RowSize high', 26, r[2].Bottom - r[2].Top);
  { A band of its own height SHORTER than RowSize leaves the row RowSize high. }
  r := TyCoolBarPack(sz, [False, False, True], [], [20, 0, 0], 1000, 26, 10, 3);
  AssertEquals('short: it keeps its height', 20, r[0].Bottom - r[0].Top);
  AssertEquals('short: the row stays a band high', 26, r[1].Bottom - r[1].Top);
  AssertEquals('short: the next row where it always was', 29, r[2].Top);
  { None of its own: the packing it always was. }
  r := TyCoolBarPack(sz, [False, False, True], [], [], 1000, 26, 10, 3);
  AssertEquals('none: row 0', 26, r[1].Bottom - r[1].Top);
  AssertEquals('none: row 1', 29, r[2].Top);
end;

{ ---- the chevron ---- }

procedure TCoolBarVclTest.NoChevronUnlessAsked;
var
  tb: TTyToolBar;
  bnd: TTyCoolBand;
  i: Integer;
begin
  tb := ToolBarWith(5, 30);
  FBar.Pack;
  for i := 0 to tb.ControlCount - 1 do tb.Controls[i].SetBounds(i * 30, 0, 30, 20);
  bnd := FBar.Bands.FindBand(tb);
  if bnd = nil then
  begin
    FBar.SetBandWidth(tb, 100);
    bnd := FBar.Bands.FindBand(tb);
  end;
  FBar.Pack;
  AssertTrue('it overflows', FBar.BandOverflows(bnd));
  AssertTrue('but ShowChevron is off', FBar.ChevronOf(bnd) = nil);
end;

procedure TCoolBarVclTest.AnOverflowingToolBarGetsAChevron;
var
  tb: TTyToolBar;
  bnd: TTyCoolBand;
  chev: TControl;
  i: Integer;
begin
  tb := ToolBarWith(5, 30);
  FBar.SetBandWidth(tb, 100);
  bnd := FBar.Bands.FindBand(tb);
  for i := 0 to tb.ControlCount - 1 do tb.Controls[i].SetBounds(i * 30, 0, 30, 20);
  bnd.ShowChevron := True;
  FBar.Pack;
  AssertEquals('setup: the tool bar is the band''s width', 100, tb.Width);
  chev := FBar.ChevronOf(bnd);
  AssertNotNull('a chevron', chev);
  AssertTrue('shown', chev.Visible);
  AssertEquals('at the child''s trailing end', tb.Left + tb.Width, chev.Left + chev.Width);
  AssertEquals('as wide as --coolbar-chevron-size', TyCoolBarChevronDef, chev.Width);
  AssertEquals('the band''s height', tb.Height, chev.Height);
  AssertEquals('on the band''s row', tb.Top, chev.Top);
end;

procedure TCoolBarVclTest.AToolBarThatFitsGetsNone;
var
  tb: TTyToolBar;
  bnd: TTyCoolBand;
  i: Integer;
begin
  tb := ToolBarWith(3, 30);
  FBar.SetBandWidth(tb, 100);
  bnd := FBar.Bands.FindBand(tb);
  for i := 0 to tb.ControlCount - 1 do tb.Controls[i].SetBounds(i * 30, 0, 30, 20);
  bnd.ShowChevron := True;
  FBar.Pack;
  AssertFalse('90 of 100: it fits', FBar.BandOverflows(bnd));
  AssertTrue('no chevron', FBar.ChevronOf(bnd) = nil);
  { ... until a button is added past the end. }
  with TTyToolButton.Create(tb) do
  begin
    Parent := tb;
    SetBounds(90, 0, 30, 20);
  end;
  FBar.Pack;
  AssertNotNull('then it has one', FBar.ChevronOf(bnd));
end;

procedure TCoolBarVclTest.TheChevronIsNoBand;
var
  tb: TTyToolBar;
  bnd: TTyCoolBand;
  i, n: Integer;
begin
  tb := ToolBarWith(5, 30);
  FBar.SetBandWidth(tb, 100);
  bnd := FBar.Bands.FindBand(tb);
  for i := 0 to tb.ControlCount - 1 do tb.Controls[i].SetBounds(i * 30, 0, 30, 20);
  bnd.ShowChevron := True;
  FBar.Pack;
  FBar.Pack;
  AssertNotNull(FBar.ChevronOf(bnd));
  AssertEquals('one band in the list', 1, FBar.Bands.Count);
  AssertTrue('no band made for the chevron', FBar.Bands.FindBand(FBar.ChevronOf(bnd)) = nil);
  n := 0;
  for i := 0 to FBar.ControlCount - 1 do
    if FBar.BandIndexOf(FBar.Controls[i]) >= 0 then Inc(n);
  AssertEquals('the packer laid out one band', 1, n);
end;

procedure TCoolBarVclTest.TheMenuListsTheHiddenButtons;
var
  tb: TTyToolBar;
  bnd: TTyCoolBand;
  m: TPopupMenu;
  i: Integer;
begin
  tb := ToolBarWith(5, 30);
  FBar.SetBandWidth(tb, 100);
  bnd := FBar.Bands.FindBand(tb);
  for i := 0 to tb.ControlCount - 1 do tb.Controls[i].SetBounds(i * 30, 0, 30, 20);
  TTyToolButton(tb.Controls[3]).Enabled := False;
  bnd.ShowChevron := True;
  FBar.Pack;
  AssertEquals('setup: a button keeps its 30 px', 30, tb.Controls[4].Width);
  AssertEquals('setup: and its place', 120, tb.Controls[4].Left);
  m := FBar.BuildChevronMenu(bnd);
  AssertNotNull('a menu', m);
  { 100 wide less a 14 px chevron: 0..86 in view -- the third button (60..90) is cut, and the
    fourth and fifth are past the end. }
  AssertEquals('three hidden buttons', 3, m.Items.Count);
  AssertEquals('Item 3', m.Items[0].Caption);
  AssertEquals('Item 4', m.Items[1].Caption);
  AssertEquals('Item 5', m.Items[2].Caption);
  AssertFalse('a disabled button is a disabled item', m.Items[1].Enabled);
  AssertTrue(m.Items[2].Enabled);
end;

procedure TCoolBarVclTest.ChoosingAnItemClicksTheButton;
var
  tb: TTyToolBar;
  bnd: TTyCoolBand;
  m: TPopupMenu;
  i: Integer;
begin
  tb := ToolBarWith(5, 30);
  FBar.SetBandWidth(tb, 100);
  bnd := FBar.Bands.FindBand(tb);
  for i := 0 to tb.ControlCount - 1 do tb.Controls[i].SetBounds(i * 30, 0, 30, 20);
  bnd.ShowChevron := True;
  FBar.Pack;
  m := FBar.BuildChevronMenu(bnd);
  m.Items[2].Click;
  AssertEquals('the button''s own click ran', 1, FClicks);
  AssertTrue('the fifth button''s', FClickedBy = tb.Controls[4]);
end;

procedure TCoolBarVclTest.OnChevronClickCanTakeIt;
var
  tb: TTyToolBar;
  bnd: TTyCoolBand;
  i: Integer;
begin
  tb := ToolBarWith(5, 30);
  FBar.SetBandWidth(tb, 100);
  bnd := FBar.Bands.FindBand(tb);
  for i := 0 to tb.ControlCount - 1 do tb.Controls[i].SetBounds(i * 30, 0, 30, 20);
  bnd.ShowChevron := True;
  FBar.OnChevronClick := @TakeChevron;
  FBar.Pack;
  FBar.Chevron(bnd);
  AssertTrue('the handler was told which band', FChevronBand = bnd);
end;

procedure TCoolBarVclTest.AControlThatAsksForMoreRoomOverflows;
var
  p: TWidePanel;
  bnd: TTyCoolBand;
begin
  p := TWidePanel.Create(FBar);
  p.Parent := FBar;
  p.SetBounds(0, 0, 100, 26);
  FBar.SetBandWidth(p, 100);
  bnd := FBar.Bands.FindBand(p);
  bnd.ShowChevron := True;
  FBar.Pack;
  AssertTrue('400 asked, 100 given', FBar.BandOverflows(bnd));
  AssertNotNull('a chevron', FBar.ChevronOf(bnd));
  AssertTrue('but no menu: it is no tool bar', FBar.BuildChevronMenu(bnd) = nil);
end;

{ ---- the form file ---- }

procedure TCoolBarVclTest.AFormKeepsTheNewProperties;
var
  c: TControl;
  bnd: TTyCoolBand;
  bin: TMemoryStream;
  txt: TStringStream;
  s: string;
begin
  FBar.Name := 'Bar';
  c := Panel(100);
  c.Name := 'P1';
  bnd := FBar.Bands.FindBand(c);
  if bnd = nil then
  begin
    FBar.SetBandWidth(c, 100);
    bnd := FBar.Bands.FindBand(c);
  end;
  bnd.ImageName := 'save';
  bnd.ShowChevron := True;
  FBar.FixedOrder := True;
  bin := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    bin.WriteComponent(FBar);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    s := txt.DataString;
  finally
    txt.Free;
    bin.Free;
  end;
  AssertTrue('FixedOrder: ' + s, Pos('FixedOrder = True', s) > 0);
  AssertTrue('ImageName', Pos('ImageName = ''save''', s) > 0);
  AssertTrue('ShowChevron', Pos('ShowChevron = True', s) > 0);
  AssertEquals('no ImageIndex beside the name', 0, Pos('ImageIndex', s));
end;

initialization
  RegisterTest(TCoolBarVclTest);
end.
