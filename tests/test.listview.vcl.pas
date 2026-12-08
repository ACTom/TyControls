unit test.listview.vcl;
{ What a VCL TListView application needs from TTyListView (#412, #413, #414):
    - owner draw and custom draw (OwnerDraw + OnDrawItem, OnCustomDraw*, the Advanced
      stages, DefaultDrawItem);
    - state images and overlays, and GetHitTestInfoAt;
    - the smaller gaps: Indent, item hints, HideSelection, tile lines, group images and
      footers, FindCaption / FindData, Scroll / TopItem / VisibleRowCount, a right click on
      a column header.
  Painted offscreen through RenderTo onto a 32-bit TBitmap; the form is never shown. Each
  test names, in its comment, the mutation that turns it red. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Math, LCLType, LMessages, Controls, Graphics, Forms, ImgList,
  ComCtrls,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  tyControls.Painter, tyControls.Edit,
  tyControls.Columns, tyControls.ListView.Layout, tyControls.ListView;

type
  TLvVcl = class(TTyListView)
  public
    procedure XRender(ABmp: TBitmap);
    procedure XRenderAt(ABmp: TBitmap; APPI: Integer);
    procedure XLayout;
    procedure XDown(AButton: TMouseButton; X, Y: Integer);
    procedure XUp(AButton: TMouseButton; X, Y: Integer);
    function XHitPart(X, Y: Integer): TTyListHitPart;
    function XMetrics: TTyListMetrics;
    { client y of report row ARow (no scroll) }
    function XRowTop(ARow: Integer): Integer;
    function XCell(AIndex: Integer): TRect;
  end;

  TLvVclBase = class(TTestCase)
  protected
    FForm: TForm;
    procedure SetUp; override;
    procedure TearDown; override;
    function NewList(AView: TTyListViewStyle; ACount: Integer; ACols: Integer = 1): TLvVcl;
    function NewBmp(ALv: TControl): TBitmap;
    function Solid(AColors: array of TColor; AEdge: Integer = 16): TImageList;
  end;

  { #412 }
  TListViewOwnerDrawTest = class(TLvVclBase)
  private
    FCalls: Integer;
    FRects: array of TRect;
    FStates: array of TOwnerDrawState;
    FSubCols: string;
    FLog: string;
    procedure HRedOnItem1(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    procedure HLimeBrush0(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    procedure HBlueOwn0(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    procedure HRedSub2(Sender: TObject; ACanvas: TCanvas; AIndex, ASubItem: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    procedure HDrawBlue(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure HDrawDefault(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure HAdvItem(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
      ARect: TRect; AState: TOwnerDrawState; AStage: TCustomDrawStage;
      var ADefaultDraw: Boolean);
    procedure HControlSkip(Sender: TObject; ACanvas: TCanvas; ARect: TRect;
      var ADefaultDraw: Boolean);
    procedure HAdvControl(Sender: TObject; ACanvas: TCanvas; ARect: TRect;
      AStage: TCustomDrawStage; var ADefaultDraw: Boolean);
    procedure HLogItem(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    procedure HBlueSub2(Sender: TObject; ACanvas: TCanvas; AIndex, ASubItem: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    procedure HNoOpItem(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    procedure HNoOpSub(Sender: TObject; ACanvas: TCanvas; AIndex, ASubItem: Integer;
      ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
    function NoOpList(AView: TTyListViewStyle; APPI: Integer; ARtl: Boolean;
      AGroups: Boolean): TLvVcl;
  published
    procedure TestFontColourFromCustomDrawItemInksThatItem;
    procedure TestBrushColourFromCustomDrawItemFillsThatItem;
    procedure TestDefaultDrawFalseLeavesTheItemToTheHandler;
    procedure TestCustomDrawWorksInEveryViewStyle;
    procedure TestCustomDrawSubItemColoursOneColumn;
    procedure TestASubItemPaintedByItsHandlerKeepsItsPaint;
    procedure TestOwnerDrawHandsReportRowsToOnDrawItem;
    procedure TestOwnerDrawLeavesTheOtherViewsAlone;
    procedure TestDefaultDrawItemPaintsTheDefaultRow;
    procedure TestAdvancedPostPaintDrawsOnTopOfTheItem;
    procedure TestControlCustomDrawFalseSkipsEveryItem;
    procedure TestControlPostPaintComesAfterTheItems;
    procedure TestTheCanvasIsGivenBackAsItWas;
    procedure TestANoOpHandlerPaintsWhatNoHandlerPaints;
  end;

  { #413 }
  TListViewStateImageTest = class(TLvVclBase)
  private
    procedure HState0(Sender: TObject; AIndex: Integer; var AValue: Integer);
  published
    procedure TestStateImageIsDrawnBeforeTheIcon;
    procedure TestOverlayIsDrawnOverTheIcon;
    procedure TestOwnerDataAnswersStateAndOverlay;
    procedure TestStateImageInTheFlowViews;
    procedure TestHitTestInfoNamesTheParts;
    procedure TestHitTestInfoOutsideAndNowhere;
    procedure TestHitPartFindsTheStateIcon;
    procedure TestRemovedStateImagesAreForgotten;
  end;

  { #414 }
  TListViewVclGapTest = class(TLvVclBase)
  private
    FTipFor: Integer;
    FRColumn: Integer;
    FRPoint: TPoint;
    procedure HTip(Sender: TObject; AIndex: Integer; var AInfoTip: string);
    procedure HIndent(Sender: TObject; AIndex: Integer; var AValue: Integer);
    procedure HColR(Sender: TObject; AColumn: Integer; APoint: TPoint);
  published
    procedure TestIndentMovesTheItemColumnAlong;
    procedure TestOwnerDataAnswersTheIndent;
    procedure TestEachItemHasItsOwnHint;
    procedure TestHideSelectionHidesItWhileUnfocused;
    procedure TestHideSelectionShowsItWhileFocusedOrRenaming;
    procedure TestTileSubLineCountAddsLines;
    procedure TestGroupFooterFollowsTheItems;
    procedure TestGroupTitleImageIsDrawnInTheBand;
    procedure TestGroupTitleImageGoesWithItsCaptionMirrored;
    procedure TestFindCaption;
    procedure TestFindData;
    procedure TestScrollTopItemAndVisibleRowCount;
    procedure TestRightClickOnAColumnHeader;
    procedure TestAListWithoutItemHintsLeavesTheHintToLCL;
    procedure TestOffTheItemsTheHintRectIsTheFreeArea;
  end;

  { #414, the pure layout: group footers and tile lines. }
  TListLayoutVclTest = class(TTestCase)
  private
    function Metrics(AView: TTyListViewStyle): TTyListMetrics;
  published
    procedure TestFooterAddsItsHeightAfterTheBody;
    procedure TestFooterRectIsTheEndOfTheGroup;
    procedure TestTileLinesSetTheTileHeight;
  end;

implementation

{ ---- helpers ---------------------------------------------------------------- }

procedure TLvVcl.XRender(ABmp: TBitmap);
begin
  RenderTo(ABmp.Canvas, Rect(0, 0, ABmp.Width, ABmp.Height), 96);
end;

procedure TLvVcl.XRenderAt(ABmp: TBitmap; APPI: Integer);
begin
  RenderTo(ABmp.Canvas, Rect(0, 0, ABmp.Width, ABmp.Height), APPI);
end;

procedure TLvVcl.XLayout;
begin
  UpdateScrollBars;
end;

procedure TLvVcl.XDown(AButton: TMouseButton; X, Y: Integer);
begin
  MouseDown(AButton, [], X, Y);
end;

procedure TLvVcl.XUp(AButton: TMouseButton; X, Y: Integer);
begin
  MouseUp(AButton, [], X, Y);
end;

function TLvVcl.XHitPart(X, Y: Integer): TTyListHitPart;
begin
  Result := GetHitPart(X, Y);
end;

function TLvVcl.XMetrics: TTyListMetrics;
begin
  Result := CurrentMetrics;
end;

function TLvVcl.XCell(AIndex: Integer): TRect;
begin
  Result := ItemCellRect(AIndex);
end;

function TLvVcl.XRowTop(ARow: Integer): Integer;
var m: TTyListMetrics;
begin
  m := CurrentMetrics;
  Result := m.HeaderH + ARow * m.RowH;
end;

{ RenderTo at APPI onto the whole of ABmp. }
procedure RenderToBmp(ALv: TLvVcl; ABmp: TBitmap; APPI: Integer);
begin
  ALv.XRenderAt(ABmp, APPI);
end;

procedure TLvVclBase.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TLvVclBase.TearDown;
begin
  FreeAndNil(FForm);
end;

function TLvVclBase.NewList(AView: TTyListViewStyle; ACount: Integer; ACols: Integer): TLvVcl;
var
  i, c: Integer;
  col: TTyColumn;
  it: TTyListItem;
begin
  Result := TLvVcl.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 320, 240);
  Result.ViewStyle := AView;
  for c := 0 to ACols - 1 do
  begin
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'C' + IntToStr(c);
    col.Width := 90;
  end;
  for i := 0 to ACount - 1 do
  begin
    it := Result.Items.Add;
    it.Caption := 'Mmmm ' + IntToStr(i);
    for c := 1 to ACols - 1 do it.SubItems.Add('Wwww ' + IntToStr(c));
  end;
  Result.XLayout;
end;

function TLvVclBase.NewBmp(ALv: TControl): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(ALv.Width, ALv.Height);
end;

function TLvVclBase.Solid(AColors: array of TColor; AEdge: Integer): TImageList;
var
  bmp: TBitmap;
  i: Integer;
begin
  Result := TImageList.Create(FForm);
  Result.Width := AEdge;
  Result.Height := AEdge;
  for i := 0 to High(AColors) do
  begin
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf24bit;
      bmp.SetSize(AEdge, AEdge);
      bmp.Canvas.Brush.Color := AColors[i];
      bmp.Canvas.FillRect(0, 0, AEdge, AEdge);
      Result.Add(bmp, nil);
    finally
      bmp.Free;
    end;
  end;
end;

type
  TPxTest = function(const P: TBGRAPixel): Boolean;

function IsRed(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 170) and (P.green < 90) and (P.blue < 90);
end;

function IsLime(const P: TBGRAPixel): Boolean;
begin
  Result := (P.green > 220) and (P.red < 40) and (P.blue < 40);
end;

function IsBlue(const P: TBGRAPixel): Boolean;
begin
  Result := (P.blue > 200) and (P.red < 40) and (P.green < 40);
end;

function IsFuchsia(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 220) and (P.blue > 220) and (P.green < 40);
end;

{ Caption ink: dark and nearly grey -- the theme's text, not a handler's saturated fill. }
function IsDark(const P: TBGRAPixel): Boolean;
begin
  Result := ((P.red * 30 + P.green * 59 + P.blue * 11) div 100 < 110)
    and (Max(P.red, Max(P.green, P.blue)) - Min(P.red, Min(P.green, P.blue)) < 60);
end;

function Count(ABmp: TBitmap; const R: TRect; ATest: TPxTest): Integer;
var
  b: TBGRABitmap;
  x, y: Integer;
begin
  Result := 0;
  b := TBGRABitmap.Create(ABmp);
  try
    for y := Max(0, R.Top) to Min(b.Height, R.Bottom) - 1 do
      for x := Max(0, R.Left) to Min(b.Width, R.Right) - 1 do
        if ATest(b.GetPixel(x, y)) then Inc(Result);
  finally
    b.Free;
  end;
end;

{ Leftmost / rightmost column with a matching pixel inside R, -1 when none. }
function MinX(ABmp: TBitmap; const R: TRect; ATest: TPxTest): Integer;
var
  b: TBGRABitmap;
  x, y: Integer;
begin
  Result := -1;
  b := TBGRABitmap.Create(ABmp);
  try
    for x := Max(0, R.Left) to Min(b.Width, R.Right) - 1 do
      for y := Max(0, R.Top) to Min(b.Height, R.Bottom) - 1 do
        if ATest(b.GetPixel(x, y)) then Exit(x);
  finally
    b.Free;
  end;
end;

function MaxX(ABmp: TBitmap; const R: TRect; ATest: TPxTest): Integer;
var
  b: TBGRABitmap;
  x, y: Integer;
begin
  Result := -1;
  b := TBGRABitmap.Create(ABmp);
  try
    for x := Min(b.Width, R.Right) - 1 downto Max(0, R.Left) do
      for y := Max(0, R.Top) to Min(b.Height, R.Bottom) - 1 do
        if ATest(b.GetPixel(x, y)) then Exit(x);
  finally
    b.Free;
  end;
end;

function MaxY(ABmp: TBitmap; const R: TRect; ATest: TPxTest): Integer;
var
  b: TBGRABitmap;
  x, y: Integer;
begin
  Result := -1;
  b := TBGRABitmap.Create(ABmp);
  try
    for y := Min(b.Height, R.Bottom) - 1 downto Max(0, R.Top) do
      for x := Max(0, R.Left) to Min(b.Width, R.Right) - 1 do
        if ATest(b.GetPixel(x, y)) then Exit(y);
  finally
    b.Free;
  end;
end;

function RowRect(ALv: TLvVcl; ARow: Integer): TRect;
var m: TTyListMetrics;
begin
  m := ALv.XMetrics;
  Result := Rect(0, ALv.XRowTop(ARow), m.ViewportW, ALv.XRowTop(ARow) + m.RowH);
end;

{ ---- #412 owner draw / custom draw ------------------------------------------ }

procedure TListViewOwnerDrawTest.HRedOnItem1(Sender: TObject; ACanvas: TCanvas;
  AIndex: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  Inc(FCalls);
  if AIndex >= Length(FRects) then SetLength(FRects, AIndex + 1);
  FRects[AIndex] := ARect;
  if AIndex = 1 then ACanvas.Font.Color := clRed;
end;

procedure TListViewOwnerDrawTest.HLimeBrush0(Sender: TObject; ACanvas: TCanvas;
  AIndex: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  if AIndex = 0 then ACanvas.Brush.Color := clLime;
end;

procedure TListViewOwnerDrawTest.HBlueOwn0(Sender: TObject; ACanvas: TCanvas;
  AIndex: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  if AIndex <> 0 then Exit;
  ACanvas.Brush.Color := clBlue;
  ACanvas.FillRect(ARect);
  ADefaultDraw := False;
end;

procedure TListViewOwnerDrawTest.HRedSub2(Sender: TObject; ACanvas: TCanvas;
  AIndex, ASubItem: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  FSubCols := FSubCols + IntToStr(ASubItem);
  if ASubItem = 2 then ACanvas.Font.Color := clRed;
end;

procedure TListViewOwnerDrawTest.HDrawBlue(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  Inc(FCalls);
  if Index >= Length(FRects) then
  begin
    SetLength(FRects, Index + 1);
    SetLength(FStates, Index + 1);
  end;
  FRects[Index] := ARect;
  FStates[Index] := AState;
  ACanvas.Brush.Color := clBlue;
  ACanvas.FillRect(Rect(ARect.Left + 2, ARect.Top + 2, ARect.Left + 12, ARect.Bottom - 2));
end;

procedure TListViewOwnerDrawTest.HDrawDefault(Sender: TObject; ACanvas: TCanvas;
  Index: Integer; ARect: TRect; AState: TOwnerDrawState);
begin
  TTyCustomListView(Sender).DefaultDrawItem(ACanvas, Index, ARect, AState);
end;

procedure TListViewOwnerDrawTest.HAdvItem(Sender: TObject; ACanvas: TCanvas;
  AIndex: Integer; ARect: TRect; AState: TOwnerDrawState; AStage: TCustomDrawStage;
  var ADefaultDraw: Boolean);
begin
  if AStage = cdPrePaint then FLog := FLog + 'pre' + IntToStr(AIndex) + ' '
  else
  begin
    FLog := FLog + 'post' + IntToStr(AIndex) + ' ';
    { on top of the default text: a block over the caption's start }
    ACanvas.Brush.Color := clFuchsia;
    ACanvas.FillRect(Rect(ARect.Left + 2, ARect.Top + 2, ARect.Left + 40, ARect.Bottom - 2));
  end;
end;

procedure TListViewOwnerDrawTest.HControlSkip(Sender: TObject; ACanvas: TCanvas;
  ARect: TRect; var ADefaultDraw: Boolean);
begin
  ADefaultDraw := False;
end;

procedure TListViewOwnerDrawTest.HAdvControl(Sender: TObject; ACanvas: TCanvas;
  ARect: TRect; AStage: TCustomDrawStage; var ADefaultDraw: Boolean);
begin
  if AStage = cdPrePaint then FLog := FLog + 'CTLpre '
  else FLog := FLog + 'CTLpost ';
end;

procedure TListViewOwnerDrawTest.HBlueSub2(Sender: TObject; ACanvas: TCanvas;
  AIndex, ASubItem: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  if ASubItem <> 2 then Exit;
  ACanvas.Brush.Color := clBlue;
  ACanvas.FillRect(ARect);
  ADefaultDraw := False;
end;

procedure TListViewOwnerDrawTest.HLogItem(Sender: TObject; ACanvas: TCanvas;
  AIndex: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  FLog := FLog + 'item' + IntToStr(AIndex) + ' ';
end;

{ Mutation: ReadTweak never sets InkSet (the font colour read back is dropped) -> no red
  anywhere. And the handler's colour is the ONE item's: row 0 stays dark. }
procedure TListViewOwnerDrawTest.TestFontColourFromCustomDrawItemInksThatItem;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsReport, 3);
  lv.OnCustomDrawItem := @HRedOnItem1;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertEquals('the handler is asked for every item', 3, FCalls);
    AssertEquals('ARect is the item''s cell (top)', RowRect(lv, 1).Top, FRects[1].Top);
    AssertEquals('ARect is the item''s cell (bottom)', RowRect(lv, 1).Bottom, FRects[1].Bottom);
    AssertTrue(Format('item 1 is inked red (%d px)', [Count(bmp, RowRect(lv, 1), @IsRed)]),
      Count(bmp, RowRect(lv, 1), @IsRed) > 10);
    AssertEquals('item 0 keeps its ink', 0, Count(bmp, RowRect(lv, 0), @IsRed));
    AssertTrue('item 0 is still painted', Count(bmp, RowRect(lv, 0), @IsDark) > 10);
  finally
    bmp.Free;
  end;
end;

{ Mutation: RenderPostItem skips the BgSet fill -> no lime. }
procedure TListViewOwnerDrawTest.TestBrushColourFromCustomDrawItemFillsThatItem;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
begin
  lv := NewList(lvsReport, 3);
  lv.OnCustomDrawItem := @HLimeBrush0;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    r := RowRect(lv, 0);
    r.Right := 90;   { the row's cell: its one column }
    AssertTrue(Format('item 0 sits on lime (%d px)', [Count(bmp, r, @IsLime)]),
      Count(bmp, r, @IsLime) > (r.Right - r.Left) * (r.Bottom - r.Top) div 2);
    AssertTrue('and its text is still drawn over it', Count(bmp, r, @IsDark) > 10);
    AssertEquals('item 1 does not', 0, Count(bmp, RowRect(lv, 1), @IsLime));
  finally
    bmp.Free;
  end;
end;

{ Mutation: RenderPostItem ignores Tweak.Skip -> the default caption is drawn over the
  handler's blue. }
procedure TListViewOwnerDrawTest.TestDefaultDrawFalseLeavesTheItemToTheHandler;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
begin
  lv := NewList(lvsReport, 2);
  lv.OnCustomDrawItem := @HBlueOwn0;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    r := RowRect(lv, 0);
    InflateRect(r, -3, -1);
    AssertTrue('the handler painted the item', Count(bmp, r, @IsBlue) > 100);
    AssertEquals('and the control painted nothing over it', 0, Count(bmp, r, @IsDark));
    AssertTrue('item 1 is the control''s', Count(bmp, RowRect(lv, 1), @IsDark) > 10);
  finally
    bmp.Free;
  end;
end;

{ Mutation: ApplyTweak drops the ink -> the flow cells (which paint from the style, not
  from the column tweaks) stay dark. }
procedure TListViewOwnerDrawTest.TestCustomDrawWorksInEveryViewStyle;
const
  Views: array[0..3] of TTyListViewStyle = (lvsIcon, lvsSmallIcon, lvsList, lvsTile);
var
  lv: TLvVcl;
  bmp: TBitmap;
  v: Integer;
begin
  for v := 0 to High(Views) do
  begin
    FCalls := 0;
    lv := NewList(Views[v], 3, 2);
    lv.OnCustomDrawItem := @HRedOnItem1;
    bmp := NewBmp(lv);
    try
      lv.XRender(bmp);
      AssertEquals(Format('view %d: every item is asked', [v]), 3, FCalls);
      AssertTrue(Format('view %d: item 1 is inked red (%d px)', [v, Count(bmp, FRects[1], @IsRed)]),
        Count(bmp, FRects[1], @IsRed) > 5);
      AssertEquals(Format('view %d: item 0 is not', [v]), 0, Count(bmp, FRects[0], @IsRed));
    finally
      bmp.Free;
      lv.Free;
    end;
  end;
end;

{ Mutations: the sub-item loop starts at column 0 (the item's column is asked as a sub
  item); ReadTweak into Cols[c] dropped -> no red in column 2. }
procedure TListViewOwnerDrawTest.TestCustomDrawSubItemColoursOneColumn;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
begin
  lv := NewList(lvsReport, 1, 3);
  lv.OnCustomDrawSubItem := @HRedSub2;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertEquals('asked for the sub-item columns only, as VCL', '12', FSubCols);
    r := RowRect(lv, 0);
    AssertTrue('column 2 is red', Count(bmp, Rect(180, r.Top, 270, r.Bottom), @IsRed) > 5);
    AssertEquals('column 1 is not', 0, Count(bmp, Rect(90, r.Top, 180, r.Bottom), @IsRed));
    AssertEquals('column 0 is not', 0, Count(bmp, Rect(0, r.Top, 90, r.Bottom), @IsRed));
    AssertTrue('column 1 is painted', Count(bmp, Rect(90, r.Top, 180, r.Bottom), @IsDark) > 5);
  finally
    bmp.Free;
  end;
end;

{ Mutation: RenderPostItem fills the item's ground in one piece even when a column was
  skipped (anySkip forced False) -> the lime (and the selection) cover the handler's blue. }
procedure TListViewOwnerDrawTest.TestASubItemPaintedByItsHandlerKeepsItsPaint;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
  row: Integer;
begin
  lv := NewList(lvsReport, 2, 3);
  lv.OnCustomDrawItem := @HLimeBrush0;      { item 0 on lime }
  lv.OnCustomDrawSubItem := @HBlueSub2;     { column 2 painted by the handler }
  lv.ItemIndex := 1;                        { item 1 selected }
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    for row := 0 to 1 do
    begin
      r := RowRect(lv, row);
      AssertTrue(Format('row %d: column 2 keeps the handler''s blue', [row]),
        Count(bmp, Rect(182, r.Top + 1, 268, r.Bottom - 1), @IsBlue) > 300);
    end;
    r := RowRect(lv, 0);
    AssertTrue('row 0: column 1 still on the item''s lime',
      Count(bmp, Rect(92, r.Top + 1, 178, r.Bottom - 1), @IsLime) > 300);
  finally
    bmp.Free;
  end;
end;

{ Mutation: RenderPostItem paints the default content of an owner-drawn row -> dark text
  pixels in the row; DrawItem not called -> no blue, FCalls 0. }
procedure TListViewOwnerDrawTest.TestOwnerDrawHandsReportRowsToOnDrawItem;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsReport, 3);
  lv.OwnerDraw := True;
  lv.OnDrawItem := @HDrawBlue;
  lv.ItemIndex := 1;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertEquals('one call per visible row', 3, FCalls);
    AssertEquals('ARect is the row (top)', RowRect(lv, 2).Top, FRects[2].Top);
    AssertEquals('ARect is the row (bottom)', RowRect(lv, 2).Bottom, FRects[2].Bottom);
    AssertTrue('the background is painted and said so', odBackgroundPainted in FStates[0]);
    AssertTrue('the selected row says so', odSelected in FStates[1]);
    AssertFalse('the others do not', odSelected in FStates[0]);
    AssertTrue('the handler drew', Count(bmp, RowRect(lv, 0), @IsBlue) > 20);
    AssertEquals('and the control drew no caption', 0, Count(bmp, RowRect(lv, 0), @IsDark));
  finally
    bmp.Free;
  end;
end;

{ Mutation: OwnerDrawsRows without the report check -> OnDrawItem runs in the icon view. }
procedure TListViewOwnerDrawTest.TestOwnerDrawLeavesTheOtherViewsAlone;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsIcon, 3);
  lv.OwnerDraw := True;
  lv.OnDrawItem := @HDrawBlue;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertEquals('owner draw is the report view''s, as in VCL', 0, FCalls);
    AssertTrue('the icon view paints its captions', Count(bmp, Rect(0, 0, 320, 240), @IsDark) > 20);
  finally
    bmp.Free;
  end;
end;

{ Mutation: DefaultDrawItem paints nothing (Exit at its top) -> no caption pixels. }
procedure TListViewOwnerDrawTest.TestDefaultDrawItemPaintsTheDefaultRow;
var
  lv, plain: TLvVcl;
  a, b: TBitmap;
  da, db: Integer;
begin
  plain := NewList(lvsReport, 2);
  lv := NewList(lvsReport, 2);
  lv.OwnerDraw := True;
  lv.OnDrawItem := @HDrawDefault;
  a := NewBmp(lv);
  b := NewBmp(lv);
  try
    plain.XRender(a);
    lv.XRender(b);
    da := Count(a, RowRect(plain, 1), @IsDark);
    db := Count(b, RowRect(lv, 1), @IsDark);
    AssertTrue('setup: the plain row has a caption', da > 10);
    AssertTrue(Format('the default row is painted (%d vs %d dark px)', [db, da]),
      (db * 10 >= da * 7) and (db * 10 <= da * 13));
    AssertEquals('it is the same caption, in the same place',
      MinX(a, RowRect(plain, 1), @IsDark), MinX(b, RowRect(lv, 1), @IsDark));
  finally
    a.Free;
    b.Free;
  end;
end;

{ Mutations: the post stage never called -> no fuchsia, no 'post'; called before the
  layer -> the caption is drawn over the block (dark pixels inside it). }
procedure TListViewOwnerDrawTest.TestAdvancedPostPaintDrawsOnTopOfTheItem;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
begin
  lv := NewList(lvsReport, 2);
  lv.OnAdvancedCustomDrawItem := @HAdvItem;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertEquals('pre for every item, then post for every item',
      'pre0 pre1 post0 post1 ', FLog);
    r := RowRect(lv, 0);
    r := Rect(r.Left + 3, r.Top + 3, r.Left + 39, r.Bottom - 3);
    AssertTrue('the block is there', Count(bmp, r, @IsFuchsia) > 50);
    AssertEquals('on top of the caption', 0, Count(bmp, r, @IsDark));
  finally
    bmp.Free;
  end;
end;

{ Mutation: DispatchCustomDraw ignores the control pre-paint's DefaultDraw -> the items are
  painted and their handlers run. }
procedure TListViewOwnerDrawTest.TestControlCustomDrawFalseSkipsEveryItem;
var
  lv: TLvVcl;
  bmp: TBitmap;
  m: TTyListMetrics;
begin
  lv := NewList(lvsReport, 3);
  lv.OnCustomDraw := @HControlSkip;
  lv.OnCustomDrawItem := @HLogItem;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    m := lv.XMetrics;
    AssertEquals('no item is asked', '', FLog);
    AssertEquals('no item is painted', 0,
      Count(bmp, Rect(2, m.HeaderH + 1, m.ViewportW - 2, m.ViewportH - 2), @IsDark));
  finally
    bmp.Free;
  end;
end;

{ Mutation: the control's post stage run first, or not at all. }
procedure TListViewOwnerDrawTest.TestControlPostPaintComesAfterTheItems;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsReport, 2);
  lv.OnAdvancedCustomDraw := @HAdvControl;
  lv.OnCustomDrawItem := @HLogItem;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertEquals('control pre, the items, control post', 'CTLpre item0 item1 CTLpost ', FLog);
  finally
    bmp.Free;
  end;
end;

{ Mutation: the font restore at the end of DispatchCustomDraw dropped -> the canvas keeps
  the last handler's red. }
procedure TListViewOwnerDrawTest.TestTheCanvasIsGivenBackAsItWas;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsReport, 2);
  lv.OnCustomDrawItem := @HRedOnItem1;
  bmp := NewBmp(lv);
  try
    bmp.Canvas.Font.Color := clGreen;
    bmp.Canvas.Brush.Color := clYellow;
    lv.XRender(bmp);
    AssertEquals('font', ColorToRGB(clGreen), ColorToRGB(bmp.Canvas.Font.Color));
    AssertEquals('brush', ColorToRGB(clYellow), ColorToRGB(bmp.Canvas.Brush.Color));
  finally
    bmp.Free;
  end;
end;

procedure TListViewOwnerDrawTest.HNoOpItem(Sender: TObject; ACanvas: TCanvas;
  AIndex: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  Inc(FCalls);
end;

procedure TListViewOwnerDrawTest.HNoOpSub(Sender: TObject; ACanvas: TCanvas;
  AIndex, ASubItem: Integer; ARect: TRect; AState: TOwnerDrawState; var ADefaultDraw: Boolean);
begin
  Inc(FCalls);
end;

function TListViewOwnerDrawTest.NoOpList(AView: TTyListViewStyle; APPI: Integer;
  ARtl: Boolean; AGroups: Boolean): TLvVcl;
var
  i, c: Integer;
  col: TTyColumn;
  it: TTyListItem;
begin
  Result := TLvVcl.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := APPI;
  Result.SetBounds(0, 0, MulDiv(360, APPI, 96), MulDiv(220, APPI, 96));
  Result.ViewStyle := AView;
  if ARtl then Result.BiDiMode := bdRightToLeft;
  for c := 0 to 2 do
  begin
    col := Result.Header.Columns.Add as TTyColumn;
    col.Text := 'Col' + IntToStr(c);
    col.Width := 110;
  end;
  Result.SmallImages := Solid([clRed, clGreen]);
  Result.LargeImages := Solid([clRed, clGreen], 32);
  Result.Checkboxes := True;
  Result.GridLines := True;
  if AGroups then
  begin
    Result.Groups.Add.Caption := 'First group';
    Result.Groups.Add.Caption := 'Second group';
  end;
  for i := 0 to 7 do
  begin
    it := Result.Items.Add;
    it.Caption := 'Item number ' + IntToStr(i);
    it.ImageIndex := i mod 2;
    it.SubItems.Add('Sub A ' + IntToStr(i));
    it.SubItems.Add('Sub B ' + IntToStr(i));
    if AGroups then it.GroupIndex := i mod 2;
  end;
  if AGroups then Result.GroupView := True;
  Result.ItemIndex := 1;
  Result.XLayout;
end;

{ Review finding 1 (#412). A handler that changes nothing -- OnCustomDrawItem leaving the
  canvas as it came, OnCustomDrawSubItem the same, OwnerDraw with OnDrawItem calling
  DefaultDrawItem -- paints exactly the picture no handler paints: every view, both reading
  directions, 100% and 150%, with ClearType off and on, the rounded frame included.
  Mutations: the second layer and the handlers clipped to the frame less its chrome band
  (the strip along the frame changes); the collect pass drawing the frame's border before
  the items (the items cover it); the layer started empty instead of from the canvas (the
  ClearType text of the unselected items changes). }
procedure TListViewOwnerDrawTest.TestANoOpHandlerPaintsWhatNoHandlerPaints;
const
  Views: array[0..4] of TTyListViewStyle = (lvsReport, lvsIcon, lvsSmallIcon, lvsList, lvsTile);

  function Diff(A, B: TBitmap): Integer;
  var
    ba, bb: TBGRABitmap;
    x, y: Integer;
    p, q: TBGRAPixel;
  begin
    Result := 0;
    ba := TBGRABitmap.Create(A);
    bb := TBGRABitmap.Create(B);
    try
      for y := 0 to ba.Height - 1 do
        for x := 0 to ba.Width - 1 do
        begin
          p := ba.GetPixel(x, y);
          q := bb.GetPixel(x, y);
          if (p.red <> q.red) or (p.green <> q.green) or (p.blue <> q.blue) then Inc(Result);
        end;
    finally
      ba.Free;
      bb.Free;
    end;
  end;

  procedure Pair(AView: TTyListViewStyle; APPI, AKind: Integer; ARtl, AGroups: Boolean;
    const ATag: string);
  var
    plain, lv: TLvVcl;
    a, b: TBitmap;
    d: Integer;
  begin
    plain := NoOpList(AView, APPI, ARtl, AGroups);
    lv := NoOpList(AView, APPI, ARtl, AGroups);
    case AKind of
      0: lv.OnCustomDrawItem := @HNoOpItem;
      1: lv.OnCustomDrawSubItem := @HNoOpSub;
      2: begin lv.OwnerDraw := True; lv.OnDrawItem := @HDrawDefault; end;
    end;
    a := NewBmp(plain);
    b := NewBmp(lv);
    try
      a.Canvas.Brush.Color := clWhite; a.Canvas.FillRect(0, 0, a.Width, a.Height);
      b.Canvas.Brush.Color := clWhite; b.Canvas.FillRect(0, 0, b.Width, b.Height);
      FCalls := 0;
      RenderToBmp(plain, a, APPI);
      RenderToBmp(lv, b, APPI);
      if AKind < 2 then
        AssertTrue(ATag + ': the handler took part', FCalls > 0);
      d := Diff(a, b);
      AssertEquals(ATag + ': pixels that differ from no handler', 0, d);
    finally
      a.Free;
      b.Free;
      plain.Free;
      lv.Free;
    end;
  end;

var
  v, ppi, ct: Integer;
  rtl: Boolean;
  tag: string;
begin
  try
    for ct := 0 to 1 do
    begin
      TyDesktopClearTypeForceForTest(ct);
      for ppi := 0 to 1 do
        for v := 0 to High(Views) do
          for rtl := False to True do
          begin
            tag := Format('view %d, %d dpi, rtl %s, cleartype %d',
              [Ord(Views[v]), 96 + 48 * ppi, BoolToStr(rtl, True), ct]);
            Pair(Views[v], 96 + 48 * ppi, 0, rtl, False, tag + ', item');
            if Views[v] = lvsReport then
            begin
              Pair(Views[v], 96 + 48 * ppi, 1, rtl, False, tag + ', sub item');
              Pair(Views[v], 96 + 48 * ppi, 2, rtl, False, tag + ', owner draw');
              Pair(Views[v], 96 + 48 * ppi, 0, rtl, True, tag + ', groups');
            end;
            if Views[v] = lvsIcon then
              Pair(Views[v], 96 + 48 * ppi, 0, rtl, True, tag + ', groups');
          end;
    end;
  finally
    TyDesktopClearTypeForceForTest(-1);
  end;
end;

{ ---- #413 state images ------------------------------------------------------- }

procedure TListViewStateImageTest.HState0(Sender: TObject; AIndex: Integer; var AValue: Integer);
begin
  AValue := 0;
end;

{ Mutation: RenderItemImages leaves the state image out -> no blue. The slot sits before
  the icon: every blue pixel left of every red one. }
procedure TListViewStateImageTest.TestStateImageIsDrawnBeforeTheIcon;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
begin
  lv := NewList(lvsReport, 2);
  lv.SmallImages := Solid([clRed]);
  lv.StateImages := Solid([clBlue]);
  lv.Items[0].ImageIndex := 0;
  lv.Items[0].StateIndex := 0;
  lv.Items[1].ImageIndex := 0;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    r := RowRect(lv, 0);
    AssertTrue('the state image is drawn', Count(bmp, r, @IsBlue) > 100);
    AssertTrue('before the icon', MaxX(bmp, r, @IsBlue) < MinX(bmp, r, @IsRed));
    AssertEquals('an item without a state shows none', 0, Count(bmp, RowRect(lv, 1), @IsBlue));
    AssertEquals('but keeps the slot: the icons line up',
      MinX(bmp, r, @IsRed), MinX(bmp, RowRect(lv, 1), @IsRed));
  finally
    bmp.Free;
  end;
end;

{ Mutations: the overlay is not drawn (red stays) or is drawn UNDER the icon (red covers it). }
procedure TListViewStateImageTest.TestOverlayIsDrawnOverTheIcon;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
begin
  lv := NewList(lvsReport, 1);
  lv.SmallImages := Solid([clRed, clLime]);
  lv.Items[0].ImageIndex := 0;
  lv.Items[0].OverlayIndex := 1;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    r := RowRect(lv, 0);
    AssertTrue('the overlay is drawn', Count(bmp, r, @IsLime) > 100);
    AssertEquals('over the icon', 0, Count(bmp, r, @IsRed));
  finally
    bmp.Free;
  end;
end;

{ Mutation: GetItemStateIndex's OwnerData branch returns -1 without asking. }
procedure TListViewStateImageTest.TestOwnerDataAnswersStateAndOverlay;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsReport, 0);
  lv.OwnerData := True;
  lv.ItemCount := 2;
  lv.StateImages := Solid([clBlue]);
  lv.OnGetItemStateIndex := @HState0;
  lv.XLayout;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertTrue('the store''s state image is drawn', Count(bmp, RowRect(lv, 1), @IsBlue) > 100);
  finally
    bmp.Free;
  end;
end;

{ Mutation: FlowStateShift returns 0 -> the state image is drawn under the icon (no blue
  left of red in the small-icon views). }
procedure TListViewStateImageTest.TestStateImageInTheFlowViews;
const
  Views: array[0..3] of TTyListViewStyle = (lvsIcon, lvsSmallIcon, lvsList, lvsTile);
var
  lv: TLvVcl;
  bmp: TBitmap;
  v: Integer;
  all: TRect;
begin
  all := Rect(0, 0, 320, 240);
  for v := 0 to High(Views) do
  begin
    lv := NewList(Views[v], 1);
    lv.SmallImages := Solid([clRed]);
    lv.LargeImages := Solid([clRed], 48);
    lv.StateImages := Solid([clBlue]);
    lv.Items[0].ImageIndex := 0;
    lv.Items[0].StateIndex := 0;
    bmp := NewBmp(lv);
    try
      lv.XRender(bmp);
      AssertTrue(Format('view %d: drawn', [v]), Count(bmp, all, @IsBlue) > 100);
      AssertTrue(Format('view %d: before the icon', [v]), MaxX(bmp, all, @IsBlue) < MinX(bmp, all, @IsRed));
      if Views[v] = lvsIcon then
        AssertEquals('icon view: level with the icon''s foot', MaxY(bmp, all, @IsRed),
          MaxY(bmp, all, @IsBlue));
    finally
      bmp.Free;
      lv.Free;
    end;
  end;
end;

{ Mutations: GetHitTestInfoAt without the state rect (the state image answers htOnLabel or
  htOnIcon); the check box not counted as the state icon. }
procedure TListViewStateImageTest.TestHitTestInfoNamesTheParts;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
  xs, xi, y: Integer;
begin
  lv := NewList(lvsReport, 1);
  lv.SmallImages := Solid([clRed]);
  lv.StateImages := Solid([clBlue]);
  lv.Items[0].ImageIndex := 0;
  lv.Items[0].StateIndex := 0;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    r := RowRect(lv, 0);
    y := (r.Top + r.Bottom) div 2;
    xs := (MinX(bmp, r, @IsBlue) + MaxX(bmp, r, @IsBlue)) div 2;
    xi := (MinX(bmp, r, @IsRed) + MaxX(bmp, r, @IsRed)) div 2;
    AssertTrue('on the state image', lv.GetHitTestInfoAt(xs, y) = [htOnItem, htOnStateIcon]);
    AssertTrue('on the icon', lv.GetHitTestInfoAt(xi, y) = [htOnItem, htOnIcon]);
    AssertTrue('on the caption', lv.GetHitTestInfoAt(MaxX(bmp, r, @IsRed) + 12, y) = [htOnItem, htOnLabel]);
    lv.Checkboxes := True;
    lv.StateImages := nil;
    lv.XRender(bmp);
    AssertTrue('the check box is VCL''s state image', htOnStateIcon in lv.GetHitTestInfoAt(8, y));
  finally
    bmp.Free;
  end;
end;

{ Mutation: the outside tests dropped (a point above the control answers htNowhere). }
procedure TListViewStateImageTest.TestHitTestInfoOutsideAndNowhere;
var
  lv: TLvVcl;
begin
  lv := NewList(lvsReport, 1);
  AssertTrue('above', lv.GetHitTestInfoAt(10, -5) = [htAbove]);
  AssertTrue('below', lv.GetHitTestInfoAt(10, lv.Height + 5) = [htBelow]);
  AssertTrue('left', lv.GetHitTestInfoAt(-5, 50) = [htToLeft]);
  AssertTrue('right', lv.GetHitTestInfoAt(lv.Width + 5, 50) = [htToRight]);
  AssertTrue('the empty area', lv.GetHitTestInfoAt(10, lv.Height - 10) = [htNowhere]);
end;

{ Mutation: GetHitPart without the lhpStateIcon branch. }
procedure TListViewStateImageTest.TestHitPartFindsTheStateIcon;
var
  lv: TLvVcl;
  bmp: TBitmap;
  r: TRect;
  xs: Integer;
begin
  lv := NewList(lvsReport, 1);
  lv.StateImages := Solid([clBlue]);
  lv.Items[0].StateIndex := 0;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    r := RowRect(lv, 0);
    xs := (MinX(bmp, r, @IsBlue) + MaxX(bmp, r, @IsBlue)) div 2;
    AssertTrue('the state image', lv.XHitPart(xs, (r.Top + r.Bottom) div 2) = lhpStateIcon);
    AssertTrue('the caption', lv.XHitPart(60, (r.Top + r.Bottom) div 2) = lhpLabel);
  finally
    bmp.Free;
  end;
end;

{ Mutation: Notification does not forget StateImages / GroupHeaderImages -> a dangling list. }
procedure TListViewStateImageTest.TestRemovedStateImagesAreForgotten;
var
  lv: TLvVcl;
  a, b: TImageList;
begin
  lv := NewList(lvsReport, 1);
  a := Solid([clBlue]);
  b := Solid([clRed]);
  lv.StateImages := a;
  lv.GroupHeaderImages := b;
  a.Free;
  b.Free;
  AssertNull('StateImages', lv.StateImages);
  AssertNull('GroupHeaderImages', lv.GroupHeaderImages);
end;

{ ---- #414 the smaller gaps ---------------------------------------------------- }

procedure TListViewVclGapTest.HTip(Sender: TObject; AIndex: Integer; var AInfoTip: string);
begin
  FTipFor := AIndex;
  if AIndex = 2 then AInfoTip := 'from the event';
end;

procedure TListViewVclGapTest.HIndent(Sender: TObject; AIndex: Integer; var AValue: Integer);
begin
  if AIndex = 1 then AValue := 2;
end;

procedure TListViewVclGapTest.HColR(Sender: TObject; AColumn: Integer; APoint: TPoint);
begin
  FRColumn := AColumn;
  FRPoint := APoint;
end;

{ Mutation: IndentPx returns 0 -> the icons line up. }
procedure TListViewVclGapTest.TestIndentMovesTheItemColumnAlong;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsReport, 2);
  lv.SmallImages := Solid([clRed]);
  lv.Items[0].ImageIndex := 0;
  lv.Items[1].ImageIndex := 0;
  lv.Items[1].Indent := 2;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertEquals('two small-icon widths in', MinX(bmp, RowRect(lv, 0), @IsRed) + 32,
      MinX(bmp, RowRect(lv, 1), @IsRed));
  finally
    bmp.Free;
  end;
end;

{ Mutation: GetItemIndent's OwnerData branch does not ask. }
procedure TListViewVclGapTest.TestOwnerDataAnswersTheIndent;
var
  lv: TLvVcl;
  bmp: TBitmap;
begin
  lv := NewList(lvsReport, 0);
  lv.OwnerData := True;
  lv.ItemCount := 2;
  lv.OnGetItemIndent := @HIndent;
  lv.XLayout;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    { no captions in OwnerData without OnGetItemText: the hit test tells where the label is }
    AssertTrue('row 0 starts its label at the margin',
      htOnLabel in lv.GetHitTestInfoAt(10, (RowRect(lv, 0).Top + RowRect(lv, 0).Bottom) div 2));
    AssertFalse('row 1 is indented past it',
      htOnLabel in lv.GetHitTestInfoAt(10, (RowRect(lv, 1).Top + RowRect(lv, 1).Bottom) div 2));
  finally
    bmp.Free;
  end;
end;

{ Mutations: CMHintShow leaves HintStr alone (the item's hint never shows); CursorRect left
  as the whole control (the next item would not be asked again). }
procedure TListViewVclGapTest.TestEachItemHasItsOwnHint;
var
  lv: TLvVcl;
  info: THintInfo;
  r: TRect;
begin
  lv := NewList(lvsReport, 3);
  lv.Hint := 'the list';
  lv.Items[0].Hint := 'first';
  lv.Items[2].Hint := 'third';
  lv.OnInfoTip := @HTip;
  r := RowRect(lv, 0);
  FillChar(info, SizeOf(info), 0);
  info.HintStr := lv.Hint;
  info.CursorPos := Point(20, (r.Top + r.Bottom) div 2);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('the item''s own hint', 'first', info.HintStr);
  AssertEquals('asked again outside its row (top)', r.Top, info.CursorRect.Top);
  AssertEquals('asked again outside its row (bottom)', r.Bottom, info.CursorRect.Bottom);
  r := RowRect(lv, 1);
  info.HintStr := lv.Hint;
  info.CursorPos := Point(20, (r.Top + r.Bottom) div 2);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('an item without one leaves the list''s', 'the list', info.HintStr);
  AssertEquals('OnInfoTip is told which item', 1, FTipFor);
  r := RowRect(lv, 2);
  info.HintStr := lv.Hint;
  info.CursorPos := Point(20, (r.Top + r.Bottom) div 2);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('OnInfoTip has the last word', 'from the event', info.HintStr);
end;

{ Mutation: StatesFor ignores FHideSelection -> the unfocused selection still shows. }
procedure TListViewVclGapTest.TestHideSelectionHidesItWhileUnfocused;
var
  lv: TLvVcl;
  a, b: TBitmap;
  shown, hidden: Integer;
  r: TRect;

  function Accent(ABmp: TBitmap): Integer;
  var bb: TBGRABitmap; x, y: Integer; p, bg: TBGRAPixel;
  begin
    Result := 0;
    bb := TBGRABitmap.Create(ABmp);
    try
      bg := bb.GetPixel(r.Right - 3, r.Bottom + 8);   { the list's own ground, below the rows }
      for y := r.Top + 1 to r.Bottom - 2 do
        for x := r.Left + 4 to r.Right - 4 do
        begin
          p := bb.GetPixel(x, y);
          if (Abs(p.red - bg.red) + Abs(p.green - bg.green) + Abs(p.blue - bg.blue)) > 60 then Inc(Result);
        end;
    finally
      bb.Free;
    end;
  end;

begin
  lv := NewList(lvsReport, 1);
  lv.Items[0].Caption := '';
  lv.ItemIndex := 0;
  r := RowRect(lv, 0);
  a := NewBmp(lv);
  b := NewBmp(lv);
  try
    lv.XRender(a);
    lv.HideSelection := True;
    lv.XRender(b);
    shown := Accent(a);
    hidden := Accent(b);
    AssertTrue(Format('setup: the selection shows (%d px)', [shown]), shown > 500);
    AssertEquals('unfocused, it is hidden', 0, hidden);
    AssertEquals('the item is still selected', 0, lv.ItemIndex);
  finally
    a.Free;
    b.Free;
  end;
end;

{ Review finding 3 (#414). The other two halves of HideSelection: while the list has the
  focus the selection shows, and while its own rename editor has it the selection shows too;
  only when the focus is elsewhere is it hidden. On a form that is really shown (off-screen),
  since the focus is the whole point (the runner has the widgetset up). Mutations: StatesFor's `not Focused` dropped (the
  focused list hides its selection); the rename editor's exemption dropped (a rename hides
  the row it renames). }
procedure TListViewVclGapTest.TestHideSelectionShowsItWhileFocusedOrRenaming;
var
  form: TForm;
  lv: TLvVcl;
  park: TTyEdit;
  bmp: TBitmap;
  r: TRect;
  col: TTyColumn;

  function Lit: Integer;
  var bb: TBGRABitmap; x, y: Integer; p, bg: TBGRAPixel;
  begin
    Result := 0;
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    lv.XRender(bmp);
    bb := TBGRABitmap.Create(bmp);
    try
      bg := bb.GetPixel(r.Right - 3, r.Bottom + 8);
      for y := r.Top + 1 to r.Bottom - 2 do
        for x := r.Left + 4 to r.Right - 4 do
        begin
          p := bb.GetPixel(x, y);
          if (Abs(p.red - bg.red) + Abs(p.green - bg.green) + Abs(p.blue - bg.blue)) > 60 then Inc(Result);
        end;
    finally
      bb.Free;
    end;
  end;

begin
  form := TForm.CreateNew(nil);
  bmp := nil;
  try
    form.SetBounds(-4000, -4000, 400, 300);
    form.Visible := True;
    form.HandleNeeded;
    park := TTyEdit.Create(form);
    park.Parent := form;
    park.SetBounds(330, 8, 60, 24);
    lv := TLvVcl.Create(form);
    lv.Parent := form;
    lv.Font.PixelsPerInch := 96;
    lv.SetBounds(0, 0, 320, 240);
    col := lv.Header.Columns.Add as TTyColumn;
    col.Width := 200;
    lv.Items.Add.Caption := '';
    lv.Items.Add.Caption := '';
    lv.HideSelection := True;
    lv.ReadOnly := False;
    lv.ItemIndex := 0;
    lv.XLayout;
    r := RowRect(lv, 0);
    r.Right := 200;
    bmp := NewBmp(lv);
    lv.SetFocus;
    Forms.Application.ProcessMessages;
    AssertTrue('setup: the list has the focus', lv.Focused);
    AssertTrue(Format('focused, the selection shows (%d px)', [Lit]), Lit > 500);
    lv.BeginEdit(0);
    Forms.Application.ProcessMessages;
    AssertTrue('setup: the rename editor has the focus', lv.Editing and not lv.Focused);
    AssertTrue('renaming, the selection shows', Lit > 500);
    lv.EndEdit(False);
    park.SetFocus;
    Forms.Application.ProcessMessages;
    AssertFalse('setup: the focus is elsewhere', lv.Focused);
    AssertEquals('then it is hidden', 0, Lit);
  finally
    bmp.Free;
    form.Free;
  end;
end;

{ Review finding 4 (#414). Mirrored, the group's image goes with its caption to the band's
  right end, at the caption's reading start: the caption ends left of the image. Mutation:
  the image always drawn at the band's left, beside the chevron. }
procedure TListViewVclGapTest.TestGroupTitleImageGoesWithItsCaptionMirrored;
var
  lv: TLvVcl;
  bmp: TBitmap;
  it: TTyListItem;
  band: TRect;
begin
  lv := NewList(lvsReport, 0);
  lv.BiDiMode := bdRightToLeft;
  lv.GroupHeaderImages := Solid([clRed]);
  lv.Groups.Add.Caption := 'Mmmm';
  lv.Groups[0].TitleImage := 0;
  it := lv.Items.Add; it.Caption := 'a'; it.GroupIndex := 0;
  lv.GroupView := True;
  lv.XLayout;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    band := Rect(0, lv.XMetrics.HeaderH, lv.XMetrics.ViewportW, lv.XCell(0).Top);
    AssertTrue('setup: the image is drawn', Count(bmp, band, @IsRed) > 100);
    AssertTrue('in the right half, where the mirrored caption is',
      MinX(bmp, band, @IsRed) > lv.XMetrics.ViewportW div 2);
    AssertTrue('the caption ends before it, on its left',
      MaxX(bmp, Rect(lv.XMetrics.ViewportW div 2, band.Top, MinX(bmp, band, @IsRed), band.Bottom), @IsDark)
        > lv.XMetrics.ViewportW div 2);
    AssertEquals('nothing of the caption to its right', -1,
      MaxX(bmp, Rect(MaxX(bmp, band, @IsRed) + 1, band.Top, band.Right - 2, band.Bottom), @IsDark));
  finally
    bmp.Free;
  end;
end;

{ Review finding 2 (#414). A list whose items have no hints of their own and no OnInfoTip
  is any control to LCL's hint handling: CursorRect and HintStr come back as they went in,
  over an item and off the items, so the list's own hint stays where it was shown while the
  pointer moves. Mutation: HasItemHints always True (the 1-px / cell rect returns, and the
  hint walks with the pointer). }
procedure TListViewVclGapTest.TestAListWithoutItemHintsLeavesTheHintToLCL;
var
  lv: TLvVcl;
  info: THintInfo;
  r: TRect;
begin
  lv := NewList(lvsReport, 3);
  lv.Hint := 'the list';
  r := RowRect(lv, 1);
  FillChar(info, SizeOf(info), 0);
  info.HintStr := 'the list';
  info.CursorRect := Rect(-1, -2, 1000, 2000);
  info.CursorPos := Point(20, (r.Top + r.Bottom) div 2);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('over an item: the list''s hint', 'the list', info.HintStr);
  AssertTrue('over an item: the rect LCL gave', EqualRect(Rect(-1, -2, 1000, 2000), info.CursorRect));
  info.CursorPos := Point(20, lv.Height - 20);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertTrue('off the items: the rect LCL gave', EqualRect(Rect(-1, -2, 1000, 2000), info.CursorRect));
end;

{ Review finding 2 (#414). With item hints, off the items the hint is asked for again only
  on reaching an item: CursorRect is the item-free rect around the pointer -- not a pixel
  that every move leaves, not the whole control that the items lie in. Over an item without
  a hint of its own the list's hint shows, for that item's cell. Mutations: the free rect a
  1-px rect at the pointer; the free rect not cut by the items (the whole control). }
procedure TListViewVclGapTest.TestOffTheItemsTheHintRectIsTheFreeArea;
var
  lv: TLvVcl;
  info: THintInfo;
  r, last, x: TRect;
  i: Integer;
begin
  lv := NewList(lvsReport, 3);
  lv.Hint := 'the list';
  lv.Items[0].Hint := 'first';
  last := RowRect(lv, 2);
  FillChar(info, SizeOf(info), 0);
  info.HintStr := 'the list';
  info.CursorPos := Point(30, last.Bottom + 30);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  r := info.CursorRect;
  AssertTrue('the pointer is inside it', PtInRect(r, info.CursorPos));
  AssertEquals('it starts where the rows end', last.Bottom, r.Top);
  AssertTrue('it is the free strip, not a pixel', (r.Right - r.Left > 100) and (r.Bottom - r.Top > 30));
  for i := 0 to 2 do
    AssertFalse(Format('no item %d in it', [i]), IntersectRect(x, r, lv.XCell(i)));
  { beside the rows, right of the report's one column }
  info.CursorPos := Point(150, (last.Top + last.Bottom) div 2);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  r := info.CursorRect;
  AssertEquals('beside the rows: from the column''s edge', 90, r.Left);
  AssertTrue('the pointer is inside it', PtInRect(r, info.CursorPos));
  { over an item without a hint }
  r := RowRect(lv, 1);
  info.HintStr := 'the list';
  info.CursorPos := Point(20, (r.Top + r.Bottom) div 2);
  lv.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('an item without its own: the list''s hint', 'the list', info.HintStr);
  AssertTrue('for its cell', EqualRect(lv.XCell(1), info.CursorRect));
end;

{ Mutations: FillMetrics ignores TileSubLineCount (the cell keeps its height); the tile
  loop draws one sub line only (column 2 never shows). }
procedure TListViewVclGapTest.TestTileSubLineCountAddsLines;
var
  lv: TLvVcl;
  bmp: TBitmap;
  h1, h3: Integer;
  m: TTyListMetrics;
begin
  lv := NewList(lvsTile, 1, 4);
  m := lv.XMetrics;
  h1 := m.CellH;
  AssertEquals('setup: one sub line, as always', Max(m.IconPx, 2 * m.LabelH) + 2 * m.Pad, h1);
  lv.TileSubLineCount := 3;
  m := lv.XMetrics;
  h3 := m.CellH;
  AssertEquals('three sub lines', Max(m.IconPx, 4 * m.LabelH) + 2 * m.Pad, h3);
  AssertTrue('the tile grows', h3 > h1);
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertTrue('the third sub line is painted',
      Count(bmp, Rect(0, h3 - m.Pad - m.LabelH, m.CellW, h3 - m.Pad), @IsDark) > 5);
    lv.TileSubLineCount := 0;
    AssertEquals('none: the caption alone', Max(m.IconPx, m.LabelH) + 2 * m.Pad, lv.XMetrics.CellH);
  finally
    bmp.Free;
  end;
end;

{ Mutations: BuildGroupedOrder never sets HasFooter (no room, no text); RenderGrouped does
  not paint the footer. }
procedure TListViewVclGapTest.TestGroupFooterFollowsTheItems;
var
  lv: TLvVcl;
  bmp: TBitmap;
  it: TTyListItem;
  g: TTyListGroup;
  y0, y1: Integer;
begin
  lv := NewList(lvsReport, 0);
  g := lv.Groups.Add;
  g.Caption := 'G';
  lv.Groups.Add.Caption := 'H';
  it := lv.Items.Add; it.Caption := 'a'; it.GroupIndex := 0;
  it := lv.Items.Add; it.Caption := 'b'; it.GroupIndex := 1;
  lv.GroupView := True;
  lv.XLayout;
  y0 := lv.XCell(1).Top;
  g.Footer := 'Mmmm footer';
  lv.XLayout;
  y1 := lv.XCell(1).Top;
  AssertTrue(Format('the next group moves down by the footer (%d -> %d)', [y0, y1]), y1 > y0 + 10);
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertTrue('the footer text is painted between the groups',
      Count(bmp, Rect(0, lv.XCell(0).Bottom, 320, y1 - lv.XMetrics.RowH), @IsDark) > 10);
    g.Collapsed := True;
    lv.XLayout;
    AssertTrue('a collapsed group shows no footer', lv.XCell(1).Top < y0);
  finally
    bmp.Free;
  end;
end;

{ Mutation: RenderGroupHeader does not draw the TitleImage. }
procedure TListViewVclGapTest.TestGroupTitleImageIsDrawnInTheBand;
var
  lv: TLvVcl;
  bmp: TBitmap;
  it: TTyListItem;
begin
  lv := NewList(lvsReport, 0);
  lv.GroupHeaderImages := Solid([clRed]);
  lv.Groups.Add.Caption := 'G';
  lv.Groups[0].TitleImage := 0;
  it := lv.Items.Add; it.Caption := 'a'; it.GroupIndex := 0;
  lv.GroupView := True;
  lv.XLayout;
  bmp := NewBmp(lv);
  try
    lv.XRender(bmp);
    AssertTrue('the band shows the image',
      Count(bmp, Rect(0, lv.XMetrics.HeaderH, 320, lv.XCell(0).Top), @IsRed) > 100);
    lv.Groups[0].TitleImage := -1;
    lv.XRender(bmp);
    AssertEquals('-1 shows none', 0, Count(bmp, Rect(0, 0, 320, 240), @IsRed));
  finally
    bmp.Free;
  end;
end;

{ Mutations: Partial ignored; Inclusive ignored; Wrap ignored; case-sensitive compare. }
procedure TListViewVclGapTest.TestFindCaption;
var
  lv: TLvVcl;
begin
  lv := NewList(lvsReport, 0);
  lv.Items.Add.Caption := 'Apple';
  lv.Items.Add.Caption := 'Banana';
  lv.Items.Add.Caption := 'apricot';
  lv.Items.Add.Caption := 'Cherry';
  AssertEquals('exact, any case', 1, lv.FindCaption(0, 'banana', False, True, False));
  AssertEquals('exact does not take a prefix', -1, lv.FindCaption(0, 'Ban', False, True, False));
  AssertEquals('partial takes a prefix', 1, lv.FindCaption(0, 'ban', True, True, False));
  AssertEquals('inclusive starts at the start index', 0, lv.FindCaption(0, 'ap', True, True, False));
  AssertEquals('not inclusive starts after it', 2, lv.FindCaption(0, 'ap', True, False, False));
  AssertEquals('no wrap stops at the end', -1, lv.FindCaption(3, 'apple', False, False, False));
  AssertEquals('wrap goes on from the top', 0, lv.FindCaption(3, 'apple', False, False, True));
  AssertEquals('wrapping does not come back to the start item', -1,
    lv.FindCaption(1, 'banana', False, False, True));
  AssertEquals('nothing', -1, lv.FindCaption(-1, 'kiwi', True, True, True));
end;

{ Mutation: FindData compares the wrong field (never finds). }
procedure TListViewVclGapTest.TestFindData;
var
  lv: TLvVcl;
  a, b: Integer;
begin
  lv := NewList(lvsReport, 3);
  lv.Items[1].Data := @a;
  lv.Items[2].Data := @b;
  AssertEquals('found', 2, lv.FindData(0, @b, True, False));
  AssertEquals('wrapped', 1, lv.FindData(2, @a, False, True));
  AssertEquals('not there', -1, lv.FindData(0, @lv, True, True));
end;

{ Mutations: Scroll does not clamp (ViewOrigin past the content); TopItem answers display
  position 0; VisibleRowCount counts a partly shown row. }
procedure TListViewVclGapTest.TestScrollTopItemAndVisibleRowCount;
var
  lv: TLvVcl;
  m: TTyListMetrics;
  maxY: Integer;
begin
  lv := NewList(lvsReport, 100);
  m := lv.XMetrics;
  AssertEquals('whole rows that fit', (m.ViewportH - m.HeaderH) div m.RowH, lv.VisibleRowCount);
  AssertEquals('top item at rest', 0, lv.TopItem);
  lv.Scroll(0, 5 * m.RowH + 3);
  AssertEquals('scrolled by the pixels asked', 5 * m.RowH + 3, lv.ViewOrigin.Y);
  AssertEquals('the item now at the top', 5, lv.TopItem);
  lv.Scroll(0, 100000);
  m := lv.XMetrics;
  maxY := 100 * m.RowH - (m.ViewportH - m.HeaderH);
  AssertEquals('clamped to the content', maxY, lv.ViewOrigin.Y);
  lv.Scroll(0, -100000);
  AssertEquals('and back to the start', 0, lv.ViewOrigin.Y);
  lv.SortColumn := 0;
  lv.SortDirection := sdDescending;
  AssertEquals('TopItem is an item index, in display order', 99, lv.TopItem);
end;

{ Mutations: OnColumnRightClick fired on the press (before the release) or for a release on
  another section; the right press selects / reaches the items. }
procedure TListViewVclGapTest.TestRightClickOnAColumnHeader;
var
  lv: TLvVcl;
  y: Integer;
begin
  lv := NewList(lvsReport, 2, 3);
  lv.OnColumnRightClick := @HColR;
  FRColumn := -1;
  y := lv.XMetrics.HeaderH div 2;
  lv.XDown(mbRight, 120, y);
  AssertEquals('not on the press', -1, FRColumn);
  lv.XUp(mbRight, 125, y);
  AssertEquals('on the release over the same section', 1, FRColumn);
  AssertEquals('with the point', 125, FRPoint.X);
  AssertEquals('the selection is not touched', -1, lv.ItemIndex);
  FRColumn := -1;
  lv.XDown(mbRight, 120, y);
  lv.XUp(mbRight, 200, y);
  AssertEquals('a release on another section is no click', -1, FRColumn);
  lv.XDown(mbRight, 120, (RowRect(lv, 0).Top + RowRect(lv, 0).Bottom) div 2);
  lv.XUp(mbRight, 120, y);
  AssertEquals('a press on a row is no header click', -1, FRColumn);
end;

{ ---- #414 layout ------------------------------------------------------------- }

function TListLayoutVclTest.Metrics(AView: TTyListViewStyle): TTyListMetrics;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.ViewStyle := AView;
  Result.ViewportW := 300;
  Result.ViewportH := 200;
  Result.RowH := 20;
  Result.IconPx := 48;
  Result.LabelH := 16;
  Result.LabelW := 150;
  Result.Pad := 3;
  Result.HGap := 10;
  Result.VGap := 8;
  Result.ReportWidth := 300;
  Result.CellW := TyListCellSize(Result).cx;
  Result.CellH := TyListCellSize(Result).cy;
end;

{ Mutations: the footer added to a collapsed group too; AFooterH ignored. }
procedure TListLayoutVclTest.TestFooterAddsItsHeightAfterTheBody;
var
  g: TTyListGroupInfoArray;
  map: TTyListGroupMap;
  m: TTyListMetrics;
begin
  m := Metrics(lvsReport);
  g := nil;
  SetLength(g, 3);
  g[0].Count := 2; g[0].HasHeader := True; g[0].HasFooter := True;
  g[1].Count := 1; g[1].HasHeader := True; g[1].HasFooter := True; g[1].Collapsed := True;
  g[2].Count := 1; g[2].HasHeader := True;
  map := TyListBuildGroupMap(g, m, 22, 18);
  AssertEquals('group 0: header + two rows + footer', 22 + 40 + 18, map.Tops[1]);
  AssertEquals('group 1 collapsed: its header only', 22 + 40 + 18 + 22, map.Tops[2]);
  AssertEquals('group 2: no footer', 22 + 40 + 18 + 22 + 22 + 20, map.Tops[3]);
  map := TyListBuildGroupMap(g, m, 22);
  AssertEquals('no footer height given: none', 22 + 40, map.Tops[1]);
  { the items do not move inside their own group }
  map := TyListBuildGroupMap(g, m, 22, 18);
  AssertEquals('item 1 of group 0', 22 + 20, TyListGroupItemRect(map, 0, 1, m, 22, 0, 0).Top);
end;

{ Mutations: the footer rect taken from Tops[g] (the band's top) instead of its end; drawn
  for a collapsed group. }
procedure TListLayoutVclTest.TestFooterRectIsTheEndOfTheGroup;
var
  g: TTyListGroupInfoArray;
  map: TTyListGroupMap;
  m: TTyListMetrics;
  r: TRect;
begin
  m := Metrics(lvsReport);
  m.HeaderH := 24;
  g := nil;
  SetLength(g, 2);
  g[0].Count := 2; g[0].HasHeader := True; g[0].HasFooter := True;
  g[1].Count := 1; g[1].HasHeader := True; g[1].HasFooter := True; g[1].Collapsed := True;
  map := TyListBuildGroupMap(g, m, 22, 18);
  r := TyListGroupFooterRect(map, 0, m, 18, 5);
  AssertEquals('top: after the rows', 24 + 22 + 40 - 5, r.Top);
  AssertEquals('bottom: the group''s end', 24 + 22 + 40 + 18 - 5, r.Bottom);
  AssertEquals('full width', 300, r.Right - r.Left);
  r := TyListGroupFooterRect(map, 1, m, 18, 5);
  AssertTrue('a collapsed group has none', (r.Right = r.Left) and (r.Bottom = r.Top));
end;

{ Mutation: TyListCellSize ignores TileLines. }
procedure TListLayoutVclTest.TestTileLinesSetTheTileHeight;
var
  m: TTyListMetrics;
begin
  m := Metrics(lvsTile);
  AssertEquals('0: the two lines a tile always had', Max(48, 2 * 16) + 6, TyListCellSize(m).cy);
  m.TileLines := 4;
  AssertEquals('four lines', 4 * 16 + 6, TyListCellSize(m).cy);
  m.TileLines := 1;
  AssertEquals('one line: the icon decides', 48 + 6, TyListCellSize(m).cy);
end;

initialization
  RegisterTest(TListLayoutVclTest);
  RegisterTest(TListViewOwnerDrawTest);
  RegisterTest(TListViewStateImageTest);
  RegisterTest(TListViewVclGapTest);
end.
