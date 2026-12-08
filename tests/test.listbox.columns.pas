unit test.listbox.columns;
{$mode objfpc}{$H+}
{ #411: Columns (VCL TListBox.Columns, a Win32 multi-column list) and TabWidth.

  Columns is a second geometry, so the tests hold its pieces to each other: ItemRect, the hit
  test (which needs X now), the paint, the keys, the wheel and the bottom bar all have to
  agree on the one layout -- rows top to bottom, then on into the next column. The numbers
  are read off the list (rows per column from ItemRect), not hard-coded to a theme.

  TabWidth is measured in the pixels: where the text after a tab starts, against where the
  stop is (quarters of the font's average character, as Win32's LB_SETTABSTOPS counts). }
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, StdCtrls,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller,
  tyControls.ScrollBar, tyControls.ListBox, tyControls.CheckListBox;

type
  TColList = class(TTyListBox)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function Wheel(ADelta: Integer): Boolean;
    function HBar: TTyScrollBar;
    function VBar: TTyScrollBar;
  end;

  { Marks each row's leading and trailing edge green, so the paint can be asked where the
    cells are. }
  TColMarkList = class(TTyListBox)
  protected
    procedure PaintItemContent(P: TTyPainter; const ARowRect: TRect; AIndex: Integer;
      const AStyle: TTyStyleSet); override;
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

  TColCheckList = class(TTyCheckListBox)
  public
    function CellRect(AIndex: Integer): TRect;
    procedure Click(X, Y: Integer);
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

  TIntArray = array of Integer;

  TListBoxColumnsTest = class(TTestCase)
  private
    FForm: TForm;
    procedure Measure40(Sender: TObject; Index: Integer; var AHeight: Integer);
    function MakeList(ACount, AColumns: Integer): TColList;
    function RowsPerColumn(AList: TTyCustomListBox): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestColumnsDefaultToOneAndRefuseNegatives;
    procedure TestRowsFlowDownThenAcross;
    procedure TestHitTestReadsXAndY;
    procedure TestTheBottomBarCountsColumns;
    procedure TestTopIndexIsAColumnsFirstRow;
    procedure TestArrowKeysStepAColumn;
    procedure TestSelectingAnOffScreenRowScrollsItsColumnIn;
    procedure TestWheelScrollsAColumn;
    procedure TestPaintedCellsAreTheItemRects;
    procedure TestRightToLeftColumnsStartOnTheRight;
    procedure TestEachCheckListCellHasItsOwnCheckBox;
    procedure TestColumnsKeepOneRowHeight;
    procedure TestColumnsDoNotUseScrollWidth;
  end;

  TListBoxTabWidthTest = class(TTestCase)
  private
    FForm: TForm;
    { Where each run of text starts on row 0's mid-line, from AFromX on: a run is ink after a
      gap of at least 6 px, so the letters of one word are one run. }
    function Segments(AList: TTyCustomListBox; AFromX: Integer): TIntArray;
    { The device-px width of AText in the row's font, and a TabWidth stop in px. }
    function TextPx(AList: TTyCustomListBox; const AText: string): Integer;
    function StopPx(AList: TTyCustomListBox; ATabWidth: Integer): Double;
    function MakeList(const AText: string; ATabWidth: Integer): TColList;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTabWidthDefaultsToZeroAndRefusesNegatives;
    procedure TestTextAfterATabStartsAtTheStop;
    procedure TestALongSegmentGoesOnToTheNextStop;
    procedure TestWithoutTabWidthTheTextIsNotSplit;
    procedure TestTheCheckListTextHasTabStopsToo;
  end;

implementation

const
  W = 160;
  H = 100;

{ TColList }

procedure TColList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

function TColList.Wheel(ADelta: Integer): Boolean;
begin Result := DoMouseWheel([], ADelta, Point(0, 0)); end;

function TColList.HBar: TTyScrollBar;
var i: Integer;
begin
  Result := nil;
  for i := 0 to ComponentCount - 1 do
    if (Components[i] is TTyScrollBar) and (TTyScrollBar(Components[i]).Kind = sbHorizontal) then
      Exit(TTyScrollBar(Components[i]));
end;

function TColList.VBar: TTyScrollBar;
var i: Integer;
begin
  Result := nil;
  for i := 0 to ComponentCount - 1 do
    if (Components[i] is TTyScrollBar) and (TTyScrollBar(Components[i]).Kind = sbVertical) then
      Exit(TTyScrollBar(Components[i]));
end;

{ TColMarkList }

procedure TColMarkList.PaintItemContent(P: TTyPainter; const ARowRect: TRect;
  AIndex: Integer; const AStyle: TTyStyleSet);
var f: TTyFill;
begin
  f := Default(TTyFill);
  f.Kind := tfkSolid;
  f.Color := TTyColor($FF00C800);
  P.FillBackground(Rect(ARowRect.Left, ARowRect.Top + 2, ARowRect.Left + 3, ARowRect.Bottom - 2), f, 0);
  P.FillBackground(Rect(ARowRect.Right - 3, ARowRect.Top + 2, ARowRect.Right, ARowRect.Bottom - 2), f, 0);
end;

procedure TColMarkList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

{ TColCheckList }

function TColCheckList.CellRect(AIndex: Integer): TRect;
begin Result := ItemContentRect(AIndex); end;

procedure TColCheckList.Click(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
  MouseUp(mbLeft, [ssLeft], X, Y);
end;

procedure TColCheckList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

function IsGreen(const P: TBGRAPixel): Boolean;
begin
  Result := (P.green > 140) and (P.green > P.red + 40) and (P.green > P.blue + 40);
end;

{ ===================== columns ======================================================== }

procedure TListBoxColumnsTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TListBoxColumnsTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TListBoxColumnsTest.Measure40(Sender: TObject; Index: Integer; var AHeight: Integer);
begin
  AHeight := 40;
end;

function TListBoxColumnsTest.MakeList(ACount, AColumns: Integer): TColList;
var i: Integer;
begin
  Result := TColList.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.ItemHeight := 24;
  Result.SetBounds(0, 0, W, H);
  for i := 0 to ACount - 1 do Result.Items.Add('Item ' + IntToStr(i));
  Result.Columns := AColumns;
end;

function TListBoxColumnsTest.RowsPerColumn(AList: TTyCustomListBox): Integer;
var l0: Integer;
begin
  { Read off the layout: the rows that share item 0's column. }
  l0 := AList.ItemRect(0).Left;
  Result := 1;
  while (Result < AList.Count) and (AList.ItemRect(Result).Left = l0) do Inc(Result);
end;

procedure TListBoxColumnsTest.TestColumnsDefaultToOneAndRefuseNegatives;
var l: TColList; r0, r1: TRect;
begin
  l := MakeList(5, 0);
  AssertEquals('Columns defaults to VCL''s 0', 0, l.Columns);
  r0 := l.ItemRect(0); r1 := l.ItemRect(1);
  AssertEquals('one column: the rows share their left edge', r0.Left, r1.Left);
  AssertEquals('and stack', r0.Bottom, r1.Top);
  AssertEquals('a row is the client''s width', l.ClientWidth, r0.Right - r0.Left);
  l.Columns := -2;
  AssertEquals('a negative count is one column', 0, l.Columns);
end;

procedure TListBoxColumnsTest.TestRowsFlowDownThenAcross;
var
  l: TColList;
  rpc, colW: Integer;
  r0, r1, rN: TRect;
begin
  l := MakeList(12, 2);
  rpc := RowsPerColumn(l);
  AssertTrue(Format('more than one row per column (%d)', [rpc]), rpc >= 2);
  AssertTrue('and fewer than all the rows', rpc < 12);
  r0 := l.ItemRect(0); r1 := l.ItemRect(1); rN := l.ItemRect(rpc);
  colW := r0.Right - r0.Left;
  AssertEquals('down the column first', r0.Bottom, r1.Top);
  AssertEquals('row rpc tops the next column', r0.Top, rN.Top);
  AssertEquals('one column width to the right', r0.Right, rN.Left);
  AssertEquals('the columns are equally wide', colW, rN.Right - rN.Left);
  AssertTrue(Format('two columns share the width (%d each)', [colW]),
    (2 * colW <= W) and (2 * colW > W - 16));
  AssertEquals('a cell is one row tall', 24, r0.Bottom - r0.Top);
end;

procedure TListBoxColumnsTest.TestHitTestReadsXAndY;
var
  l: TColList;
  rpc, i: Integer;
  r, last: TRect;
begin
  l := MakeList(12, 2);
  rpc := RowsPerColumn(l);
  for i := 0 to 2 * rpc - 1 do
  begin
    r := l.ItemRect(i);
    AssertEquals(Format('the centre of cell %d', [i]), i,
      l.GetIndexAtXY((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2));
    AssertEquals(Format('its last pixel', [i]), i, l.GetIndexAtXY(r.Right - 1, r.Bottom - 1));
  end;
  last := l.ItemRect(rpc - 1);
  AssertEquals('under the last whole row is no row', -1,
    l.GetIndexAtXY(last.Left + 4, last.Bottom));
  AssertEquals('ItemAtPos(Existing) agrees', -1,
    l.ItemAtPos(Point(last.Left + 4, last.Bottom), True));
  AssertEquals('ItemAtPos(not Existing) in the box answers Count', 12,
    l.ItemAtPos(Point(last.Left + 4, last.Bottom), False));
end;

procedure TListBoxColumnsTest.TestTheBottomBarCountsColumns;
var
  l: TColList;
  rpc, total: Integer;
begin
  l := MakeList(12, 2);
  rpc := RowsPerColumn(l);
  total := (12 + rpc - 1) div rpc;
  AssertTrue('the rows need more columns than show', total > 2);
  AssertNotNull('so the bottom bar is there', l.HBar);
  AssertTrue('and visible', l.HBar.Visible);
  AssertEquals('it counts columns: as far as the last two', total - 2, l.HBar.Max);
  AssertEquals('a page is the columns that show', 2, l.HBar.PageSize);
  AssertTrue('no side bar in columns', (l.VBar = nil) or not l.VBar.Visible);
  l.HBar.Position := 1;
  AssertEquals('dragging the bar a column moves TopIndex a column', rpc, l.TopIndex);
end;

procedure TListBoxColumnsTest.TestTopIndexIsAColumnsFirstRow;
var
  l: TColList;
  rpc, total: Integer;
begin
  l := MakeList(12, 2);
  rpc := RowsPerColumn(l);
  total := (12 + rpc - 1) div rpc;
  l.TopIndex := rpc + 1;
  AssertEquals('a row inside a column snaps to the column''s first', rpc, l.TopIndex);
  l.TopIndex := 1000;
  AssertEquals('and no further than the last columns', (total - 2) * rpc, l.TopIndex);
end;

procedure TListBoxColumnsTest.TestArrowKeysStepAColumn;
var
  l: TColList;
  rpc: Integer;
begin
  l := MakeList(12, 2);
  rpc := RowsPerColumn(l);
  l.ItemIndex := 1;
  l.SimulateKeyDown(VK_RIGHT);
  AssertEquals('Right: the same row of the next column', 1 + rpc, l.ItemIndex);
  l.SimulateKeyDown(VK_LEFT);
  AssertEquals('Left: back', 1, l.ItemIndex);
  l.SimulateKeyDown(VK_LEFT);
  AssertEquals('Left in the first column stays', 1, l.ItemIndex);
  l.SimulateKeyDown(VK_DOWN);
  AssertEquals('Down is the next row', 2, l.ItemIndex);
  l.ItemIndex := 11 - rpc + 1;
  l.SimulateKeyDown(VK_RIGHT);
  AssertEquals('Right past the last row stops at it', 11, l.ItemIndex);
end;

procedure TListBoxColumnsTest.TestSelectingAnOffScreenRowScrollsItsColumnIn;
var
  l: TColList;
  rpc: Integer;
  r: TRect;
begin
  l := MakeList(12, 2);
  rpc := RowsPerColumn(l);
  l.ItemIndex := 11;
  r := l.ItemRect(11);
  AssertTrue(Format('the last row''s column came into view (%d..%d)', [r.Left, r.Right]),
    (r.Left >= 0) and (r.Right <= W));
  AssertEquals('TopIndex is a column''s first row', 0, l.TopIndex mod rpc);
  l.ItemIndex := 0;
  AssertEquals('and back to the first column', 0, l.TopIndex);
end;

procedure TListBoxColumnsTest.TestWheelScrollsAColumn;
var
  l: TColList;
  rpc: Integer;
begin
  { A box with four rows to a column: the wheel's three rows a notch outside columns must not
    be able to stand in for a column by coincidence. }
  l := MakeList(16, 2);
  l.Height := 130;
  rpc := RowsPerColumn(l);
  AssertTrue(Format('a column is not three rows (%d)', [rpc]), rpc <> 3);
  AssertTrue('the wheel is taken', l.Wheel(-120));
  AssertEquals('a notch down is a column on', rpc, l.TopIndex);
  l.Wheel(120);
  AssertEquals('a notch up is a column back', 0, l.TopIndex);
end;

procedure TListBoxColumnsTest.TestPaintedCellsAreTheItemRects;
var
  l: TColMarkList;
  Bmp: TBitmap;
  Img: TBGRABitmap;
  rpc, i, y: Integer;
  r: TRect;
begin
  l := TColMarkList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.ItemHeight := 24;
  l.SetBounds(0, 0, W, H);
  for i := 0 to 11 do l.Items.Add('x');
  l.Columns := 2;
  rpc := RowsPerColumn(l);
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(W, H);
    l.Render(Bmp.Canvas, Rect(0, 0, W, H), 96);
    Img := TBGRABitmap.Create(Bmp);
    try
      for i := 0 to 2 * rpc - 1 do
      begin
        r := l.ItemRect(i);
        y := (r.Top + r.Bottom) div 2;
        AssertTrue(Format('cell %d''s leading edge is painted where ItemRect says', [i]),
          IsGreen(Img.GetPixel(r.Left + 1, y)));
        AssertTrue(Format('...and its trailing edge', [i]),
          IsGreen(Img.GetPixel(r.Right - 2, y)));
      end;
    finally Img.Free; end;
    { Mirrored, with a ScrollWidth the columns do not use: the cells still start at the right
      edge, where ItemRect puts them -- not at a far edge pushed out to the scroll width. }
    l.BiDiMode := bdRightToLeft;
    l.ScrollWidth := 1000;
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, W, H);
    l.Render(Bmp.Canvas, Rect(0, 0, W, H), 96);
    Img := TBGRABitmap.Create(Bmp);
    try
      for i := 0 to 2 * rpc - 1 do
      begin
        r := l.ItemRect(i);
        y := (r.Top + r.Bottom) div 2;
        AssertTrue(Format('mirrored cell %d''s edges are where ItemRect says', [i]),
          IsGreen(Img.GetPixel(r.Left + 1, y)) and IsGreen(Img.GetPixel(r.Right - 2, y)));
      end;
    finally Img.Free; end;
  finally Bmp.Free; end;
end;

procedure TListBoxColumnsTest.TestRightToLeftColumnsStartOnTheRight;
var
  l: TColList;
  rpc: Integer;
  r0, rN: TRect;
begin
  l := MakeList(12, 2);
  l.BiDiMode := bdRightToLeft;
  rpc := RowsPerColumn(l);
  r0 := l.ItemRect(0); rN := l.ItemRect(rpc);
  AssertTrue('the first column is the right-hand one', r0.Left > rN.Left);
  AssertEquals('the next one is to its left', rN.Right, r0.Left);
  AssertEquals('the hit test agrees', rpc,
    l.GetIndexAtXY((rN.Left + rN.Right) div 2, (rN.Top + rN.Bottom) div 2));
  l.ItemIndex := 0;
  l.SimulateKeyDown(VK_LEFT);
  AssertEquals('mirrored, Left is the next column', rpc, l.ItemIndex);
end;

procedure TListBoxColumnsTest.TestEachCheckListCellHasItsOwnCheckBox;
var
  c: TColCheckList;
  rpc, i: Integer;
  cell, slot: TRect;
begin
  c := TColCheckList.Create(FForm);
  c.Parent := FForm;
  c.Font.PixelsPerInch := 96;
  c.ItemHeight := 24;
  c.SetBounds(0, 0, W, H);
  for i := 0 to 11 do c.Items.Add('Item ' + IntToStr(i));
  c.Columns := 2;
  rpc := RowsPerColumn(c);
  cell := c.CellRect(rpc);
  slot := TyCheckBoxSlotRect(cell, 4, False);
  c.Click((slot.Left + slot.Right) div 2, (slot.Top + slot.Bottom) div 2);
  AssertTrue('a click on the second column''s box ticks that row', c.Checked[rpc]);
  AssertFalse('and not the first column''s row beside it', c.Checked[0]);
  c.Click(cell.Right - 6, (cell.Top + cell.Bottom) div 2);
  AssertTrue('a click on its text does not toggle it', c.Checked[rpc]);
  AssertEquals('but selects it', rpc, c.ItemIndex);
end;

procedure TListBoxColumnsTest.TestColumnsKeepOneRowHeight;
var
  l: TColList;
  r: TRect;
begin
  l := MakeList(12, 2);
  l.Style := lbOwnerDrawVariable;
  l.OnMeasureItem := @Measure40;
  r := l.ItemRect(1);
  AssertEquals('in columns every row is ItemHeight, as Win32''s', 24, r.Bottom - r.Top);
  l.Columns := 0;
  r := l.ItemRect(1);
  AssertEquals('out of them OnMeasureItem is back', 40, r.Bottom - r.Top);
end;

procedure TListBoxColumnsTest.TestColumnsDoNotUseScrollWidth;
var l: TColList;
begin
  l := MakeList(3, 2);
  l.ScrollWidth := 1000;
  AssertTrue('three rows fit one column: no bottom bar, whatever ScrollWidth says',
    (l.HBar = nil) or not l.HBar.Visible);
  AssertEquals('and the rows are cells, not 1000 px wide', l.ItemRect(0).Right, l.ItemRect(1).Right);
  AssertTrue('half the box', l.ItemRect(0).Right - l.ItemRect(0).Left < W div 2 + 1);
end;

{ ===================== TabWidth ======================================================= }

procedure TListBoxTabWidthTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TListBoxTabWidthTest.TearDown;
begin
  FreeAndNil(FForm);
end;

function TListBoxTabWidthTest.MakeList(const AText: string; ATabWidth: Integer): TColList;
begin
  Result := TColList.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.ItemHeight := 24;
  Result.SetBounds(0, 0, 400, 60);
  Result.Items.Add(AText);
  Result.TabWidth := ATabWidth;
end;

function TListBoxTabWidthTest.Segments(AList: TTyCustomListBox; AFromX: Integer): TIntArray;
var
  Bmp: TBitmap;
  Img: TBGRABitmap;
  x, y, gap: Integer;
  P: TBGRAPixel;
  r: TRect;
begin
  Result := nil;
  r := AList.ItemRect(0);
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(AList.Width, AList.Height);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, AList.Width, AList.Height);
    if AList is TColCheckList then
      TColCheckList(AList).Render(Bmp.Canvas, Rect(0, 0, AList.Width, AList.Height), 96)
    else
      TColList(AList).Render(Bmp.Canvas, Rect(0, 0, AList.Width, AList.Height), 96);
    Img := TBGRABitmap.Create(Bmp);
    try
      { An H's crossbar sits on the mid-line, so a word of H's is ink with 1-2 px gaps. }
      y := (r.Top + r.Bottom) div 2;
      gap := 99;
      for x := AFromX to AList.Width - 8 do
      begin
        P := Img.GetPixel(x, y);
        if (P.red < 120) and (P.green < 120) and (P.blue < 120) then
        begin
          if gap >= 6 then
          begin
            SetLength(Result, Length(Result) + 1);
            Result[High(Result)] := x;
          end;
          gap := 0;
        end
        else
          Inc(gap);
      end;
    finally Img.Free; end;
  finally Bmp.Free; end;
end;

function TListBoxTabWidthTest.TextPx(AList: TTyCustomListBox; const AText: string): Integer;
var
  P: TTyPainter;
  Bmp: TBitmap;
  s: TTyStyleSet;
  ctl: TTyCustomStyleController;
begin
  if AList is TColCheckList then ctl := TColCheckList(AList).ActiveController
  else ctl := TColList(AList).ActiveController;
  s := ctl.Model.ResolveStyle('TyListItem', '', [tysNormal]);
  Bmp := TBitmap.Create;
  P := TTyPainter.Create;
  try
    Bmp.SetSize(10, 10);
    P.BeginPaint(Bmp.Canvas, Rect(0, 0, 10, 10), 96);
    Result := P.MeasureText(AText, s.FontName,
      TyResolveFontSize(s, True, 0, ctl), s.FontWeight).cx;
    P.EndPaint;
  finally
    P.Free; Bmp.Free;
  end;
end;

function TListBoxTabWidthTest.StopPx(AList: TTyCustomListBox; ATabWidth: Integer): Double;
begin
  { The stop the way Win32 counts it: quarters of the font's average character, the average
    being the alphabet's width over 52 -- measured in the row's own font. }
  Result := TextPx(AList, 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz') / 52 *
    ATabWidth / 4;
end;

procedure TListBoxTabWidthTest.TestTabWidthDefaultsToZeroAndRefusesNegatives;
var l: TColList;
begin
  l := MakeList('a', 0);
  AssertEquals('TabWidth defaults to VCL''s 0', 0, l.TabWidth);
  l.TabWidth := -5;
  AssertEquals('a negative width is no stops', 0, l.TabWidth);
end;

procedure TListBoxTabWidthTest.TestTextAfterATabStartsAtTheStop;
var
  l: TColList;
  seg: TIntArray;
  stop: Double;
begin
  l := MakeList('H'#9'H', 64);
  stop := StopPx(l, 64);
  AssertTrue(Format('a 16-character stop (%.1f px)', [stop]), stop > 40);
  seg := Segments(l, 0);
  AssertEquals('two runs of text', 2, Length(seg));
  AssertTrue(Format('the text after the tab starts at the stop: %d vs %.1f',
    [seg[1] - seg[0], stop]), Abs((seg[1] - seg[0]) - stop) <= 3);
  l.TabWidth := 128;
  seg := Segments(l, 0);
  AssertEquals('still two runs', 2, Length(seg));
  AssertTrue(Format('twice the width, twice as far: %d vs %.1f', [seg[1] - seg[0], 2 * stop]),
    Abs((seg[1] - seg[0]) - 2 * stop) <= 3);
end;

procedure TListBoxTabWidthTest.TestALongSegmentGoesOnToTheNextStop;
var
  l: TColList;
  seg: TIntArray;
  stop, want: Double;
  w: Integer;
begin
  { A segment wider than a stop sends the text after the tab to the first stop PAST it, as
    TabbedTextOut does -- not to the stop it has already run over. }
  l := MakeList('HHHHHHHH'#9'H', 8);
  stop := StopPx(l, 8);
  w := TextPx(l, 'HHHHHHHH');
  AssertTrue(Format('the first segment spans several stops (%d px, stop %.1f)', [w, stop]),
    w > 3 * stop);
  want := (Trunc(w / stop) + 1) * stop;
  seg := Segments(l, 0);
  AssertEquals('two runs of text', 2, Length(seg));
  AssertTrue(Format('the second starts at the first stop past the first: %d vs %.1f',
    [seg[1] - seg[0], want]), Abs((seg[1] - seg[0]) - want) <= 3);
end;

procedure TListBoxTabWidthTest.TestWithoutTabWidthTheTextIsNotSplit;
var
  l: TColList;
  seg: TIntArray;
begin
  { TabWidth 0: the string goes to the painter whole, as before -- nothing is pushed out to a
    stop, so the second H is no further off than a tab glyph's width. }
  l := MakeList('H'#9'H', 0);
  seg := Segments(l, 0);
  AssertTrue('the text is drawn', Length(seg) >= 1);
  if Length(seg) > 1 then
    AssertTrue(Format('the second H follows the first (%d px on)', [seg[1] - seg[0]]),
      seg[1] - seg[0] < 30);
end;

procedure TListBoxTabWidthTest.TestTheCheckListTextHasTabStopsToo;
var
  c: TColCheckList;
  seg: TIntArray;
  stop: Double;
  cell: TRect;
begin
  c := TColCheckList.Create(FForm);
  c.Parent := FForm;
  c.Font.PixelsPerInch := 96;
  c.ItemHeight := 24;
  c.SetBounds(0, 0, 400, 60);
  c.Items.Add('H'#9'H');
  c.TabWidth := 64;
  stop := StopPx(c, 64);
  { Past the check box, which has ink of its own. }
  cell := c.CellRect(0);
  seg := Segments(c, cell.Left + (cell.Bottom - cell.Top) + 2);
  AssertEquals('two runs of text', 2, Length(seg));
  AssertTrue(Format('a stop apart: %d vs %.1f', [seg[1] - seg[0], stop]),
    Abs((seg[1] - seg[0]) - stop) <= 3);
end;

initialization
  RegisterTest(TListBoxColumnsTest);
  RegisterTest(TListBoxTabWidthTest);
end.
