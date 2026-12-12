unit test.db.grid.events;
{$mode objfpc}{$H+}

{ The data-aware grid, part four (issue #34 phase 2, plan Task 5): the indicator, the
  multiselect, the title click and LCL's events -- and three things the earlier parts left.

  * the indicator: rendered on a sentinel ground, the current record's mark follows the
    dataset -- a triangle browsing (more ink on the side it points away from), an I-beam
    editing (as much ink either side), the same bar in the insert colour inserting -- and a
    selected row carries a dot; right-to-left, the band moves to the right and the triangle
    turns round;
  * dgMultiselect: a plain click selects the record alone, Ctrl+click toggles it, Shift+Down /
    Shift+Up extend and shrink the run one record at a time, dgPersistentMultiSelect keeps the
    selection; SelectedRows deletes, refreshes, answers IndexOf; a selected row is drawn as a
    selected cell; closing the dataset empties the list;
  * a title click is OnTitleClick and never a sort; a divider drag is not a title click but
    OnColumnSized; a column drag is OnColumnMoved;
  * every D9 event at its moment, the dataset on the event's record while it runs;
  * Tab past the window's last field goes on to the next record (appending at the end),
    Shift+Tab back; a check box the dataset will not edit fires no OnCheckBoxChange; one wheel
    notch fires OnMouseWheel once, with and without a dataset (the base grid's fix will make
    a second fire visible here).

  The records are read off the dataset, never through the grid. }

interface

uses
  Classes, SysUtils, Types, Math, Controls, Forms, Graphics, StdCtrls, LCLType, DB, BufDataset,
  Grids, DBGrids, fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  dbfixtures, tyControls.Types, tyControls.Painter, tyControls.Grid, tyControls.DB.Grid,
  test.db.grid.nav;

type
  { A table whose BookmarkValid can be told one record is gone (TBufDataset's never says
    so). }
  TStaleDataSet = class(TBufDataset)
  public
    Stale: TBookmark;
    function BookmarkValid(ABookmark: TBookmark): Boolean; override;
  end;

  TDBGridEventProbe = class(TDBGridProbe)
  private
    FNumberRow, FPaintedNumber: Integer;
  public
    { #286: a grid derived from this one may narrow the clip before a cell's host is asked
      (NarrowOn), as TNarrowGrid does in the draw grid's tests; Calls counts the cells
      asked, ClipChanged the calls that came back with another clip than they were
      given, also by an exception. }
    NarrowOn: Boolean;
    NarrowCol, NarrowRow: Integer;
    Narrow: TRect;
    Calls, ClipChanged: Integer;
    function Snapshot: TBGRABitmap;
    function PaintedNumber(ARow: Integer): Integer;
    procedure IndicatorSlot(out ALeft, ARight: Integer);
    function IndicatorInk: TBGRAPixel;
    function InsertInk: TBGRAPixel;
    function SelectedBackground: TBGRAPixel;
    procedure ClickCellWith(ACol, ARow: Integer; AShift: TShiftState);
    function TitlePoint(ACol: Integer): TPoint;
    function DividerPoint(ACol: Integer): TPoint;
    procedure Press(const APt: TPoint);
    procedure DragTo(const APt: TPoint);
    procedure Release(const APt: TPoint);
    procedure Hover(ACol, ARow: Integer);
    { The grid's own Paint, on its canvas (Snapshot renders without it). }
    procedure PaintNow;
  protected
    function RowNumberAt(APos: Integer): Integer; override;
    function DoDrawCell(P: TTyPainter; ACol, ARow: Integer): Boolean; override;
  end;

  { What a row's indicator cell holds, against a row that shows nothing. }
  TInk = record
    Count, Left, Right, Accent: Integer;
  end;

  TDBGridEventsTest = class(TTestCase)
  private
    FForm: TForm;
    FRows: TDbRowsFixture;
    FGrid: TDBGridEventProbe;
    FLog: TStringList;
    FCount: Integer;
    FEditor: TEdit;
    FTargetCol, FTargetRow: Integer;   { the cell PaintTargetCell is about }
    FSeen: TRect;
    FSeenCalls: Integer;
    FOverdraw: Integer;
    FFill, FRaise: Boolean;
    function DS: TDataSet;
    function ID: Integer;
    function ColOf(const AFieldName: string): Integer;
    function SelectedIDs: string;
    { The log, comma separated, as written. }
    function Logged: string;
    function RowInk(B: TBGRABitmap; ARow, AEmptyRow: Integer): TInk;
    procedure Multiselect;
    { event handlers }
    procedure LogCellClick(Column: TTyDBGridColumn);
    procedure LogTitleClick(Column: TTyDBGridColumn);
    procedure LogColEnter(Sender: TObject);
    procedure LogColExit(Sender: TObject);
    procedure LogColumnMoved(Sender: TObject; FromIndex, ToIndex: Integer);
    procedure LogColumnSized(Sender: TObject);
    procedure LogDrawCell(Sender: TObject; const Rect: TRect; DataCol: Integer;
      Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter;
      var AHandled: Boolean);
    procedure TakeNameCell(Sender: TObject; const Rect: TRect; DataCol: Integer;
      Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter;
      var AHandled: Boolean);
    { #286: notes the rectangle the target cell is handed, fills it (and FOverdraw pixels
      round it) in HostInk, and raises when FRaise. }
    procedure PaintTargetCell(Sender: TObject; const Rect: TRect; DataCol: Integer;
      Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter;
      var AHandled: Boolean);
    procedure ScrollTo(ADX: Integer);
    { The rectangle the target cell is handed, found with the host above; the grid scrolled
      ADX pixels to the left. }
    function RectHandedAt(ADX: Integer): TRect;
    { Pixels of HostInk inside and outside AVisible. }
    procedure CountInk(B: TBGRABitmap; const AVisible: TRect; out AIn, AOut: Integer);
    procedure LogDrawTitle(Sender: TObject; const Rect: TRect; DataCol: Integer;
      Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter);
    procedure PaintRowThreeRed(Sender: TObject; DataCol: Integer; Column: TTyDBGridColumn;
      AState: TGridDrawState; var AStyle: TTyGridCellAppearance);
    procedure HintTheName(Sender: TObject; Column: TTyDBGridColumn; var AText: string);
    procedure PickTheEdit(Sender: TObject; Column: TTyDBGridColumn; var Editor: TWinControl);
    procedure GrayEveryBox(Sender: TObject; Column: TTyDBGridColumn;
      var AState: TCheckBoxState);
    procedure CountNotify(Sender: TObject);
    procedure CountCheck(Sender: TObject; ACol, ARow: Integer; AChecked: Boolean);
    procedure CountWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint; var Handled: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the indicator }
    procedure TestIndicatorFollowsTheDataSetState;
    procedure TestIndicatorMirrorsRightToLeft;
    procedure TestRowNumbersFollowTheRecordWindow;
    procedure TestRowNumbersAfterPrefetch;
    procedure TestRowNumbersReadPositionOncePerFrame;
    procedure TestUnavailableRecordNumbersStayBlank;
    procedure TestRowNumbersShareTheBandWithStatusMarks;
    { #329 }
    procedure TestRowNumbersOffRestoreTheIndicatorWidth;
    procedure TestRowNumberWidthFollowsTheRecordsFetchedNotThePaint;
    procedure TestRowNumberWidthFollowsTheFont;
    { multiselect }
    procedure TestPlainClickSelectsTheRecordAlone;
    procedure TestCtrlClickToggles;
    procedure TestShiftArrowsExtendAndShrinkTheRun;
    procedure TestPersistentMultiSelectKeepsTheSelection;
    procedure TestSelectedRowsDeleteAndIndexOf;
    procedure TestSelectedRowsRefreshDropsStaleBookmarks;
    procedure TestSelectedRowsAreDrawnSelectedWithADot;
    procedure TestClosingEmptiesTheSelection;
    procedure TestClosingDuringOwnerDestructionReleasesSelection;
    { titles and headers }
    procedure TestTitleClickFiresAndDoesNotSort;
    procedure TestDividerDragIsSizedNotATitleClick;
    procedure TestColumnDragFiresColumnMoved;
    { D9 }
    procedure TestCellClickOnTheClickedRecord;
    procedure TestColExitThenColEnter;
    procedure TestDrawColumnCellSeesEachRowsRecord;
    procedure TestDrawColumnCellCanTakeTheText;
    procedure TestDrawColumnCellIsHandedTheWholeOfACellPartlyOutOfView;
    procedure TestDrawColumnCellInkStaysInTheVisiblePartOfTheCell;
    procedure TestDrawColumnCellDoesNotWidenAClipAlreadySet;
    procedure TestDrawColumnCellPutsTheClipBackAlsoWhenTheHostRaises;
    procedure TestDrawColumnCellOfACellInViewIsHandedItsVisibleRect;
    procedure TestDrawColumnTitleForEachTitle;
    procedure TestPrepareCanvasStylesTheCell;
    procedure TestGetCellHintOnTheHoveredRecord;
    procedure TestSelectEditorPutsTheControlOnTheCell;
    procedure TestEditButtonClick;
    procedure TestUserCheckboxState;
    { the three left over from parts two and three }
    procedure TestTabWrapsToTheNextRecord;
    procedure TestTabOnTheLastRecordAppends;
    procedure TestShiftTabWrapsBack;
    procedure TestTabWrapsOffTheFieldsAtTheEndsOnScreen;
    procedure TestRefusedEditFiresNoCheckBoxChange;
    procedure TestOneNotchFiresTheEventOnce;
  end;

implementation

uses
  fpjson, fpjsondataset, tyControls.StyleModel, test.db.edits;

type
  TGridAcc = class(TTyCustomGrid);

  TCountingJSON = class(TJSONDataSet)
  public
    Reads: Integer;
    UnknownPosition: Boolean;
    function GetRecNo: Integer; override;
  end;

  { #329: a dataset that reads its records in packets counts only those it has read, so its
    RecordCount grows as the cursor moves on. Fetched (0: all) is how many it has read. }
  TFetchingJSON = class(TJSONDataSet)
  public
    Fetched: Integer;
    function GetRecordCount: Integer; override;
  end;

const
  CInk = 90;   // the colour distance from the empty row's pixel that counts as ink

function HostInk: TBGRAPixel;
begin
  Result := BGRA(200, 20, 20, 255);
end;

function Dist(const A, B: TBGRAPixel): Integer;
begin
  Result := Abs(A.red - B.red) + Abs(A.green - B.green) + Abs(A.blue - B.blue);
end;

{ How closely the way APixel departs from AGround points the way AInk does (the cosine of the
  two colour differences): a mark anti-aliased, or in a translucent ink, onto the ground lies
  on the line from the ground to its ink, whatever its coverage. }
function Toward(const APixel, AGround, AInk: TBGRAPixel): Double;
var
  pr, pg, pb, ir, ig, ib, n: Double;
begin
  pr := APixel.red - AGround.red;
  pg := APixel.green - AGround.green;
  pb := APixel.blue - AGround.blue;
  ir := AInk.red - AGround.red;
  ig := AInk.green - AGround.green;
  ib := AInk.blue - AGround.blue;
  n := Sqrt(pr * pr + pg * pg + pb * pb) * Sqrt(ir * ir + ig * ig + ib * ib);
  if n = 0 then Exit(0);
  Result := (pr * ir + pg * ig + pb * ib) / n;
end;

{ ==================================================================== TStaleDataSet ===== }

function TStaleDataSet.BookmarkValid(ABookmark: TBookmark): Boolean;
begin
  Result := inherited BookmarkValid(ABookmark);
  if Result and (Stale <> nil) and (CompareBookmarks(ABookmark, Stale) = 0) then
    Result := False;
end;

{ ================================================================ TDBGridEventProbe ===== }

function TDBGridEventProbe.Snapshot: TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(Width, Height);
    bmp.Canvas.Brush.Color := clFuchsia;   // the sentinel: no theme paints it
    bmp.Canvas.FillRect(0, 0, Width, Height);
    RenderTo(bmp.Canvas, Rect(0, 0, Width, Height), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function TDBGridEventProbe.RowNumberAt(APos: Integer): Integer;
begin
  Result := inherited RowNumberAt(APos);
  if APos = FNumberRow then FPaintedNumber := Result;
end;

{ Observe the actual numbers requested by the painter. Zero means no number drawn. }
function TDBGridEventProbe.PaintedNumber(ARow: Integer): Integer;
begin
  FNumberRow := ARow;
  FPaintedNumber := 0;
  Snapshot.Free;
  Result := FPaintedNumber;
end;

function TDBGridEventProbe.DoDrawCell(P: TTyPainter; ACol, ARow: Integer): Boolean;
var
  old, given: TRect;
begin
  Inc(Calls);
  old := P.Bitmap.ClipRect;
  given := old;
  try
    if NarrowOn and (ACol = NarrowCol) and (ARow = NarrowRow) then
    begin
      if not IntersectRect(given, old, P.Dev(Narrow)) then Exit(False);
      P.Bitmap.ClipRect := given;
    end;
    Result := inherited DoDrawCell(P, ACol, ARow);
  finally
    if not EqualRect(P.Bitmap.ClipRect, given) then Inc(ClipChanged);
    P.Bitmap.ClipRect := old;
  end;
end;

procedure TDBGridEventProbe.IndicatorSlot(out ALeft, ARight: Integer);
begin
  if not IndicatorBandX(ALeft, ARight) then
  begin
    ALeft := 0;
    ARight := 0;
  end;
end;

function TDBGridEventProbe.IndicatorInk: TBGRAPixel;
var
  s: TTyStyleSet;
begin
  s := ActiveController.Model.ResolveStyle('TyGridIndicator', StyleClass, []);
  Result := TyColorToBGRA(s.TextColor);
end;

function TDBGridEventProbe.InsertInk: TBGRAPixel;
var
  s: TTyStyleSet;
begin
  s := ActiveController.Model.ResolveStyle('TyGridCell', StyleClass, [tysSelected]);
  Result := TyColorToBGRA(s.Background.Color);
end;

function TDBGridEventProbe.SelectedBackground: TBGRAPixel;
begin
  Result := InsertInk;
end;

procedure TDBGridEventProbe.ClickCellWith(ACol, ARow: Integer; AShift: TShiftState);
var
  r: TRect;
begin
  r := CellRect(ACol, ARow);
  ClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2, AShift);
end;

function TDBGridEventProbe.TitlePoint(ACol: Integer): TPoint;
var
  r: TRect;
begin
  r := CellRect(ACol, 0);
  Result := Point((r.Left + r.Right) div 2, HeaderHeightPx div 2);
end;

function TDBGridEventProbe.DividerPoint(ACol: Integer): TPoint;
begin
  Result := Point(ColumnResizeEdgeX(ACol), HeaderHeightPx div 2);
end;

procedure TDBGridEventProbe.Press(const APt: TPoint);
begin
  MouseDown(mbLeft, [], APt.X, APt.Y);
end;

procedure TDBGridEventProbe.DragTo(const APt: TPoint);
begin
  MouseMove([ssLeft], APt.X, APt.Y);
end;

procedure TDBGridEventProbe.Release(const APt: TPoint);
begin
  MouseUp(mbLeft, [], APt.X, APt.Y);
end;

procedure TDBGridEventProbe.Hover(ACol, ARow: Integer);
var
  r: TRect;
begin
  r := CellRect(ACol, ARow);
  MouseMove([], (r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
end;

procedure TDBGridEventProbe.PaintNow;
begin
  Paint;
end;

{ ================================================================ TDBGridEventsTest ===== }

procedure TDBGridEventsTest.SetUp;
begin
  NeedDBWidgetSet;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 640, 500);
  FRows := NewRowsFixture(nil);
  FLog := TStringList.Create;
  FGrid := TDBGridEventProbe.Create(FForm);
  FGrid.Font.PixelsPerInch := 96;
  FGrid.Parent := FForm;
  FGrid.SetBounds(0, 0, 600, 260);
  FGrid.DataSource := FRows.Src;
end;

procedure TDBGridEventsTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FRows);
  FreeAndNil(FLog);
  FGrid := nil;
  FEditor := nil;
end;

function TDBGridEventsTest.DS: TDataSet;
begin
  Result := FGrid.DataLink.DataSet;
end;

function TDBGridEventsTest.ID: Integer;
begin
  Result := DS.FieldByName('ID').AsInteger;
end;

function TDBGridEventsTest.ColOf(const AFieldName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to FGrid.Columns.Count - 1 do
    if SameText(FGrid.Columns[i].FieldName, AFieldName) then Exit(i);
  Fail('no column for ' + AFieldName);
  Result := -1;
end;

function TDBGridEventsTest.Logged: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FLog.Count - 1 do
  begin
    if i > 0 then Result := Result + ',';
    Result := Result + FLog[i];
  end;
end;

{ The IDs SelectedRows marks, ascending, comma separated; the table is put back. }
function TDBGridEventsTest.SelectedIDs: string;
var
  bm: TBookmark;
  ids: TStringList;
  i: Integer;
begin
  ids := TStringList.Create;
  bm := FRows.DS.GetBookmark;
  try
    for i := 0 to FGrid.SelectedRows.Count - 1 do
    begin
      FRows.DS.GotoBookmark(FGrid.SelectedRows[i]);
      ids.Add(Format('%.3d', [ID]));
    end;
    FRows.DS.GotoBookmark(bm);
    ids.Sort;
    for i := 0 to ids.Count - 1 do ids[i] := IntToStr(StrToInt(ids[i]));
    Result := ids.CommaText;
  finally
    FRows.DS.FreeBookmark(bm);
    ids.Free;
  end;
end;

{ Row ARow's indicator cell against row AEmptyRow's (which shows no mark): the pixels that
  differ, split into the two halves of the band, and those that lean towards the insert
  colour more than towards the indicator ink. }
function TDBGridEventsTest.RowInk(B: TBGRABitmap; ARow, AEmptyRow: Integer): TInk;
var
  i0, i1, x, y, h: Integer;
  r, e: TRect;
  p, q, ink, acc: TBGRAPixel;
  centre2: Integer;
begin
  Result := Default(TInk);
  FGrid.IndicatorSlot(i0, i1);
  AssertTrue('an indicator band', i1 > i0);
  r := FGrid.CellRect(0, ARow);
  e := FGrid.CellRect(0, AEmptyRow);
  h := Min(r.Bottom - r.Top, e.Bottom - e.Top);
  ink := FGrid.IndicatorInk;
  acc := FGrid.InsertInk;
  centre2 := i0 + i1 - 1;   // twice the band's centre
  for y := 0 to h - 1 do
    for x := i0 to i1 - 1 do
    begin
      p := B.GetPixel(x, r.Top + y);
      q := B.GetPixel(x, e.Top + y);
      if Dist(p, q) <= CInk then Continue;
      Inc(Result.Count);
      if 2 * x < centre2 then Inc(Result.Left)
      else if 2 * x > centre2 then Inc(Result.Right);
      if Toward(p, q, acc) > Toward(p, q, ink) then Inc(Result.Accent);
    end;
end;

procedure TDBGridEventsTest.Multiselect;
begin
  FGrid.Options := FGrid.Options + [dgMultiselect];
end;

{ ------------------------------------------------------------------- handlers ------ }

procedure TDBGridEventsTest.LogCellClick(Column: TTyDBGridColumn);
begin
  FLog.Add(Format('click %s on %d', [Column.FieldName, ID]));
end;

procedure TDBGridEventsTest.LogTitleClick(Column: TTyDBGridColumn);
begin
  FLog.Add('title ' + Column.FieldName);
end;

procedure TDBGridEventsTest.LogColEnter(Sender: TObject);
begin
  FLog.Add('enter ' + IntToStr(FGrid.Col));
end;

procedure TDBGridEventsTest.LogColExit(Sender: TObject);
begin
  FLog.Add('exit ' + IntToStr(FGrid.Col));
end;

procedure TDBGridEventsTest.LogColumnMoved(Sender: TObject; FromIndex, ToIndex: Integer);
begin
  FLog.Add(Format('moved %d %d', [FromIndex, ToIndex]));
end;

procedure TDBGridEventsTest.LogColumnSized(Sender: TObject);
begin
  FLog.Add('sized');
end;

procedure TDBGridEventsTest.LogDrawCell(Sender: TObject; const Rect: TRect;
  DataCol: Integer; Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter;
  var AHandled: Boolean);
var
  focus: string;
begin
  AssertNotNull('a painter', APainter);
  AssertSame('the column of DataCol', FGrid.Columns[DataCol], Column);
  if gdFocused in State then focus := ' focused' else focus := '';
  if Column.FieldName = 'Name' then
    FLog.Add(Format('%d=%s', [Rect.Top, Column.Field.AsString]))
  else if focus <> '' then
    FLog.Add(Format('%s%s', [Column.FieldName, focus]));
end;

procedure TDBGridEventsTest.TakeNameCell(Sender: TObject; const Rect: TRect;
  DataCol: Integer; Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter;
  var AHandled: Boolean);
begin
  AHandled := Column.FieldName = 'Name';
end;

procedure TDBGridEventsTest.PaintTargetCell(Sender: TObject; const Rect: TRect;
  DataCol: Integer; Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter;
  var AHandled: Boolean);
var
  r: TRect;
begin
  if (DataCol <> FTargetCol)
    or (Column.Field.DataSet.FieldByName('ID').AsInteger - 1 <> FTargetRow) then Exit;
  FSeen := Rect;
  Inc(FSeenCalls);
  if FFill then
  begin
    r := Rect;
    InflateRect(r, FOverdraw, FOverdraw);
    APainter.Bitmap.FillRect(APainter.Dev(r), HostInk, dmSet);
  end;
  if FRaise then raise Exception.Create('the host failed');
end;

procedure TDBGridEventsTest.ScrollTo(ADX: Integer);
begin
  { Narrow enough that the columns do not fit, so that there is something to scroll. }
  FGrid.SetBounds(0, 0, 240, 260);
  TGridAcc(FGrid).ScrollX := ADX;
  AssertEquals('precondition: the grid scrolled', ADX, TGridAcc(FGrid).ScrollX);
end;

function TDBGridEventsTest.RectHandedAt(ADX: Integer): TRect;
var
  b: TBGRABitmap;
begin
  ScrollTo(ADX);
  FGrid.OnDrawColumnCell := @PaintTargetCell;
  FFill := False;
  FSeenCalls := 0;
  b := FGrid.Snapshot;
  b.Free;
  AssertTrue('precondition: the host was asked about the target cell', FSeenCalls > 0);
  Result := FSeen;
end;

procedure TDBGridEventsTest.CountInk(B: TBGRABitmap; const AVisible: TRect;
  out AIn, AOut: Integer);
var
  x, y: Integer;
  p: TBGRAPixel;
begin
  AIn := 0;
  AOut := 0;
  for y := 0 to B.Height - 1 do
    for x := 0 to B.Width - 1 do
    begin
      p := B.GetPixel(x, y);
      if (p.red = 200) and (p.green = 20) and (p.blue = 20) then
        if PtInRect(AVisible, Point(x, y)) then Inc(AIn) else Inc(AOut);
    end;
end;

procedure TDBGridEventsTest.LogDrawTitle(Sender: TObject; const Rect: TRect;
  DataCol: Integer; Column: TTyDBGridColumn; State: TGridDrawState; APainter: TTyPainter);
begin
  AssertTrue('a title is fixed', gdFixed in State);
  AssertNotNull('a painter', APainter);
  FLog.Add(Format('%s %d %d', [Column.FieldName, Rect.Left, Rect.Top]));
end;

procedure TDBGridEventsTest.PaintRowThreeRed(Sender: TObject; DataCol: Integer;
  Column: TTyDBGridColumn; AState: TGridDrawState; var AStyle: TTyGridCellAppearance);
begin
  if (Column.FieldName = 'Name') and (Column.Field.DataSet.FieldByName('ID').AsInteger = 3) then
  begin
    AStyle.Background := Default(TTyFill);
    AStyle.Background.Kind := tfkSolid;
    AStyle.Background.Color := TyRGB(255, 0, 0);
  end;
end;

procedure TDBGridEventsTest.HintTheName(Sender: TObject; Column: TTyDBGridColumn;
  var AText: string);
begin
  Inc(FCount);
  AText := Column.FieldName + ': ' + Column.Field.AsString;
end;

procedure TDBGridEventsTest.PickTheEdit(Sender: TObject; Column: TTyDBGridColumn;
  var Editor: TWinControl);
begin
  FLog.Add('select ' + Column.FieldName);
  AssertNull('the grid''s own editor comes as nil', Editor);
  if Column.FieldName = 'Name' then Editor := FEditor;
end;

procedure TDBGridEventsTest.GrayEveryBox(Sender: TObject; Column: TTyDBGridColumn;
  var AState: TCheckBoxState);
begin
  FLog.Add(Format('%s %d', [Column.FieldName, Ord(AState)]));
  AState := cbGrayed;
end;

procedure TDBGridEventsTest.CountNotify(Sender: TObject);
begin
  Inc(FCount);
end;

procedure TDBGridEventsTest.CountCheck(Sender: TObject; ACol, ARow: Integer;
  AChecked: Boolean);
begin
  Inc(FCount);
end;

procedure TDBGridEventsTest.CountWheel(Sender: TObject; Shift: TShiftState;
  WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
begin
  Inc(FCount);
end;

{ ------------------------------------------------------------- the indicator ------ }

{ M: the mark not following dsEdit / dsInsert. }
procedure TDBGridEventsTest.TestIndicatorFollowsTheDataSetState;
var
  b: TBGRABitmap;
  k, none: TInk;
begin
  DS.MoveBy(2);                        // the current row is 2; row 5 shows nothing
  b := FGrid.Snapshot;
  try
    none := RowInk(b, 4, 5);
    AssertEquals('no mark on a row that is not current', 0, none.Count);
    k := RowInk(b, 2, 5);
  finally
    b.Free;
  end;
  AssertTrue('browsing: a mark', k.Count > 0);
  AssertTrue(Format('browsing: a triangle, its base on the left (%d / %d)', [k.Left, k.Right]),
    k.Left > (k.Right * 3) div 2);
  AssertEquals('browsing: in the indicator ink', 0, k.Accent);

  DS.Edit;
  b := FGrid.Snapshot;
  try
    k := RowInk(b, 2, 5);
  finally
    b.Free;
  end;
  AssertTrue('editing: a mark', k.Count > 0);
  AssertTrue(Format('editing: a bar, as much ink on either side (%d / %d)', [k.Left, k.Right]),
    Abs(k.Left - k.Right) <= (k.Left + k.Right) div 5);
  AssertEquals('editing: in the indicator ink', 0, k.Accent);
  DS.Cancel;

  DS.Insert;
  b := FGrid.Snapshot;
  try
    k := RowInk(b, FGrid.Row, 5);
  finally
    b.Free;
  end;
  AssertTrue('inserting: a mark', k.Count > 0);
  AssertTrue(Format('inserting: a bar (%d / %d)', [k.Left, k.Right]),
    Abs(k.Left - k.Right) <= (k.Left + k.Right) div 5);
  AssertTrue(Format('inserting: in the insert colour (%d of %d)', [k.Accent, k.Count]),
    k.Accent * 2 > k.Count);
  DS.Cancel;
end;

{ M: no mirror. }
procedure TDBGridEventsTest.TestIndicatorMirrorsRightToLeft;
var
  b: TBGRABitmap;
  k: TInk;
  i0, i1: Integer;
begin
  DS.MoveBy(2);
  FForm.BiDiMode := bdRightToLeft;
  AssertTrue('the grid reads right to left', FGrid.IsRightToLeft);
  FGrid.IndicatorSlot(i0, i1);
  AssertTrue('the band on the right', i0 > FGrid.Width div 2);
  b := FGrid.Snapshot;
  try
    k := RowInk(b, 2, 5);
  finally
    b.Free;
  end;
  AssertTrue('a mark', k.Count > 0);
  AssertTrue(Format('the triangle turned round, its base on the right (%d / %d)',
    [k.Left, k.Right]), k.Right > (k.Left * 3) div 2);
end;

procedure TDBGridEventsTest.TestRowNumbersFollowTheRecordWindow;
var
  n, active: Integer;
begin
  AssertFalse('off by default', FGrid.ShowRowNumbers);
  AssertEquals('no number', 0, FGrid.PaintedNumber(0));
  FGrid.ShowRowNumbers := True;
  AssertEquals('first record', 1, FGrid.PaintedNumber(0));
  DS.MoveBy(29);
  n := DS.RecNo;
  active := FGrid.DataLink.ActiveRecord;
  AssertTrue('past the first window', n > FGrid.RowCount);
  AssertEquals('current record', n, FGrid.PaintedNumber(active));
  AssertEquals('top of this window', n - active, FGrid.PaintedNumber(0));
  AssertEquals('no cursor movement', n, DS.RecNo);
  AssertEquals('same active buffer', active, FGrid.DataLink.ActiveRecord);
  DS.Last;
  AssertEquals('last record', CFixRowCount, FGrid.PaintedNumber(FGrid.Row));
  FRows.DS.IndexFieldNames := 'Flag';
  DS.First;
  AssertTrue('the order changed', ID <> 1);
  AssertEquals('position in the new order', 1, FGrid.PaintedNumber(FGrid.Row));
end;

{ This dataset reports its internal cursor in GetRecNo. Growing the record
  window can leave that cursor at the end of a prefetch. }
function TCountingJSON.GetRecNo: Integer;
begin
  Inc(Reads);
  if UnknownPosition then Result := -1
  else Result := inherited GetRecNo;
end;

function NewCountingJSON(AOwner: TComponent): TCountingJSON;
var
  i: Integer;
begin
  Result := TCountingJSON.Create(AOwner);
  Result.FieldDefs.Add('ID', ftInteger);
  Result.Rows := TJSONArray.Create;
  for i := 1 to 100 do
    Result.Rows.Add(TJSONObject.Create(['ID', i]));
  Result.Open;
end;

procedure TDBGridEventsTest.TestRowNumbersAfterPrefetch;
var
  table: TCountingJSON;
begin
  table := NewCountingJSON(FRows);
  FRows.Src.DataSet := table;
  FGrid.ShowRowNumbers := True;
  FGrid.Height := 550;
  AssertTrue('larger record window', FGrid.DataLink.BufferCount > 10);
  AssertEquals('first row is still current', 1, ID);
  AssertEquals('number the active buffer after prefetch', 1, FGrid.PaintedNumber(0));
  table.UnknownPosition := True;
  AssertEquals('unknown RecNo', 0, FGrid.PaintedNumber(0));
end;

procedure TDBGridEventsTest.TestRowNumbersReadPositionOncePerFrame;
var
  table: TCountingJSON;
  bands: Integer;
begin
  table := NewCountingJSON(FRows);
  FRows.Src.DataSet := table;
  FGrid.ShowRowNumbers := True;
  FGrid.Snapshot.Free;
  bands := TGridAcc(FGrid).CellPaintBands;
  FGrid.InvalidateRow(1);
  FGrid.InvalidateRow(5);
  table.Reads := 0;
  FGrid.Snapshot.Free;
  AssertEquals('two separate repaints', bands + 2, TGridAcc(FGrid).CellPaintBands);
  AssertTrue('at most one RecNo for both bands', table.Reads <= 1);
end;

procedure TDBGridEventsTest.TestUnavailableRecordNumbersStayBlank;
var
  other: TNonSeqDataSet;
begin
  FGrid.ShowRowNumbers := True;
  DS.Edit;
  AssertEquals('editing an existing record', 1, FGrid.PaintedNumber(FGrid.Row));
  DS.Cancel;
  DS.Append;
  AssertEquals('no position before post', 0, FGrid.PaintedNumber(FGrid.Row));
  DS.Cancel;
  FRows.DS.Filtered := True;
  AssertEquals('filtered positions can have gaps', 0, FGrid.PaintedNumber(0));
  FRows.DS.Filtered := False;
  other := TNonSeqDataSet.Create(nil);
  try
    FillRowsTable(other);
    FRows.Src.DataSet := other;
    AssertEquals('unsequenced dataset', 0, FGrid.PaintedNumber(0));
  finally
    FRows.Src.DataSet := FRows.DS;
    other.Free;
  end;
  DS.First;
  AssertEquals('numbers return on rebind', 1, FGrid.PaintedNumber(0));
  FGrid.Options := FGrid.Options - [dgIndicator];
  AssertEquals('no indicator', 0, FGrid.PaintedNumber(0));
end;

procedure TDBGridEventsTest.TestRowNumbersShareTheBandWithStatusMarks;
var
  b: TBGRABitmap;
  mode: TBiDiMode;
  i0, i1, x, y, markLeft, markRight, marks, numbers: Integer;
  r, e: TRect;
begin
  FGrid.AutoFillColumns := True;
  FGrid.ShowRowNumbers := True;
  for mode in [bdLeftToRight, bdRightToLeft] do
  begin
    FForm.BiDiMode := mode;
    FGrid.IndicatorSlot(i0, i1);
    AssertTrue('extra room for digits', i1 - i0 > TyDBGridIndicatorWidth);
    AssertEquals('auto-fill leaves room for numbers',
      FGrid.ClientWidth - FGrid.VScrollBar.Width - (i1 - i0), FGrid.Columns.TotalWidth);
    if mode = bdLeftToRight then markLeft := i0
    else markLeft := i1 - TyDBGridIndicatorWidth;
    markRight := markLeft + TyDBGridIndicatorWidth;
    b := FGrid.Snapshot;
    try
      { Compare the current record with the next. Both the status mark and the
        number should differ, each in its own part of the indicator band. }
      r := FGrid.CellRect(0, 0);
      e := FGrid.CellRect(0, 1);
      marks := 0;
      numbers := 0;
      for y := 0 to r.Bottom - r.Top - 1 do
        for x := i0 to i1 - 1 do
          if Dist(b.GetPixel(x, r.Top + y), b.GetPixel(x, e.Top + y)) > CInk then
            if (x >= markLeft) and (x < markRight) then Inc(marks) else Inc(numbers);
      AssertTrue('mark on the outer edge', marks > 0);
      AssertTrue('number beside the mark', numbers > 0);
    finally
      b.Free;
    end;
  end;
  FGrid.ShowRowNumbers := False;
  FGrid.IndicatorSlot(i0, i1);
  AssertEquals('original band restored', TyDBGridIndicatorWidth, i1 - i0);
  AssertFalse('no spurious horizontal bar', FGrid.HScrollBar.Visible);
end;

function TFetchingJSON.GetRecordCount: Integer;
begin
  Result := inherited GetRecordCount;
  if (Fetched > 0) and (Fetched < Result) then Result := Fetched;
end;

function NewFetchingJSON(AOwner: TComponent): TFetchingJSON;
var
  i: Integer;
begin
  Result := TFetchingJSON.Create(AOwner);
  Result.FieldDefs.Add('ID', ftInteger);
  Result.Rows := TJSONArray.Create;
  for i := 1 to 120 do
    Result.Rows.Add(TJSONObject.Create(['ID', i]));
  Result.Fetched := 9;
  Result.Open;
end;

{ #329: turning the numbers off set the indicator to 12, whatever width the grid had, and so
  did a dataset that has no numbers to show. M: either branch sets TyDBGridIndicatorWidth. }
procedure TDBGridEventsTest.TestRowNumbersOffRestoreTheIndicatorWidth;
begin
  FGrid.IndicatorWidth := 20;
  FGrid.ShowRowNumbers := True;
  AssertTrue('the numbers widen it', FGrid.IndicatorWidth > 20);
  FRows.DS.Filtered := True;
  AssertEquals('filtered, no numbers: the width it had', 20, FGrid.IndicatorWidth);
  FRows.DS.Filtered := False;
  AssertTrue('numbers again', FGrid.IndicatorWidth > 20);
  FGrid.ShowRowNumbers := False;
  AssertEquals('off: the width it had', 20, FGrid.IndicatorWidth);
end;

{ #329: the width followed the digits only because every paint measured them again. Such a
  dataset tells the grid it has read more records only by scrolling: the scroll measures, a
  paint does not. M: UpdateBufferCount does not measure (the scroll); Paint measures. }
procedure TDBGridEventsTest.TestRowNumberWidthFollowsTheRecordsFetchedNotThePaint;
var
  table: TFetchingJSON;
  oneDigit: Integer;
begin
  table := NewFetchingJSON(FRows);
  FRows.Src.DataSet := table;
  FGrid.ShowRowNumbers := True;
  FGrid.HandleNeeded;   { the window the paint draws on, made before the records arrive }
  oneDigit := FGrid.IndicatorWidth;
  table.Fetched := 120;
  FGrid.PaintNow;
  AssertEquals('a paint measures nothing', oneDigit, FGrid.IndicatorWidth);
  table.Next;
  AssertTrue('three digits after the scroll that read them', FGrid.IndicatorWidth > oneDigit);
end;

{ #329: a larger font is measured when it is set, not at the next paint.
  M: StyleLayoutChanged does not measure. }
procedure TDBGridEventsTest.TestRowNumberWidthFollowsTheFont;
var
  w: Integer;
begin
  FGrid.ShowRowNumbers := True;
  w := FGrid.IndicatorWidth;
  FGrid.Font.Size := 24;
  AssertTrue('larger digits, a wider band', FGrid.IndicatorWidth > w);
end;

{ ---------------------------------------------------------------- multiselect ------ }

procedure TDBGridEventsTest.TestPlainClickSelectsTheRecordAlone;
begin
  Multiselect;
  AssertEquals('nothing selected yet', 0, FGrid.SelectedRows.Count);
  FGrid.ClickCellWith(ColOf('Name'), 2, []);
  AssertEquals('the clicked record', '3', SelectedIDs);
  AssertTrue('it is the current one', FGrid.SelectedRows.CurrentRowSelected);
  FGrid.ClickCellWith(ColOf('Name'), 4, []);
  AssertEquals('a plain click: that one alone', '5', SelectedIDs);
  FGrid.Options := FGrid.Options - [dgMultiselect];
  AssertEquals('dgMultiselect off: nothing', 0, FGrid.SelectedRows.Count);
  FGrid.ClickCellWith(ColOf('Name'), 2, []);
  AssertEquals('nor by a click', 0, FGrid.SelectedRows.Count);
end;

{ M: Ctrl+click not toggling. }
procedure TDBGridEventsTest.TestCtrlClickToggles;
begin
  Multiselect;
  FGrid.ClickCellWith(ColOf('Name'), 1, []);
  FGrid.ClickCellWith(ColOf('Name'), 3, [ssCtrl]);
  AssertEquals('Ctrl+click adds', '2,4', SelectedIDs);
  AssertEquals('and moves there', 4, ID);
  FGrid.ClickCellWith(ColOf('Name'), 5, [ssCtrl]);
  AssertEquals('another', '2,4,6', SelectedIDs);
  FGrid.ClickCellWith(ColOf('Name'), 3, [ssCtrl]);
  AssertEquals('Ctrl+click on a selected one drops it', '2,6', SelectedIDs);
  AssertFalse('it is not selected', FGrid.SelectedRows.CurrentRowSelected);
  FGrid.PressKey(VK_MULTIPLY, [ssCtrl]);
  AssertEquals('Ctrl+* toggles it back', '2,4,6', SelectedIDs);
end;

{ M: Shift extension skipping a row; shrinking not dropping the row left. }
procedure TDBGridEventsTest.TestShiftArrowsExtendAndShrinkTheRun;
begin
  Multiselect;
  FGrid.ClickCellWith(ColOf('Name'), 2, []);
  FGrid.PressKey(VK_DOWN, [ssShift]);
  AssertEquals('Shift+Down: the next record too', '3,4', SelectedIDs);
  FGrid.PressKey(VK_DOWN, [ssShift]);
  AssertEquals('and the next', '3,4,5', SelectedIDs);
  AssertEquals('on the last of them', 5, ID);
  FGrid.PressKey(VK_UP, [ssShift]);
  AssertEquals('Shift+Up shrinks the run', '3,4', SelectedIDs);
  FGrid.PressKey(VK_UP, [ssShift]);
  FGrid.PressKey(VK_UP, [ssShift]);
  AssertEquals('past its start it grows upwards', '2,3', SelectedIDs);
  FGrid.PressKey(VK_DOWN);
  AssertEquals('a plain arrow: the record moved to alone', '3', SelectedIDs);
  FGrid.PressKey(VK_NEXT);
  AssertEquals('a page too', IntToStr(ID), SelectedIDs);
end;

procedure TDBGridEventsTest.TestPersistentMultiSelectKeepsTheSelection;
begin
  FGrid.Options := FGrid.Options + [dgMultiselect, dgPersistentMultiSelect];
  FGrid.ClickCellWith(ColOf('Name'), 1, [ssCtrl]);
  FGrid.ClickCellWith(ColOf('Name'), 3, [ssCtrl]);
  AssertEquals('Ctrl+clicks select', '2,4', SelectedIDs);
  FGrid.ClickCellWith(ColOf('Name'), 5, []);
  AssertEquals('a plain click keeps them', '2,4', SelectedIDs);
  FGrid.PressKey(VK_DOWN, [ssShift]);
  FGrid.PressKey(VK_DOWN);
  AssertEquals('the arrows keep them and add nothing', '2,4', SelectedIDs);
end;

procedure TDBGridEventsTest.TestSelectedRowsDeleteAndIndexOf;
var
  bm: TBookmark;
begin
  Multiselect;
  FGrid.ClickCellWith(ColOf('Name'), 1, []);
  FGrid.ClickCellWith(ColOf('Name'), 3, [ssCtrl]);
  FGrid.ClickCellWith(ColOf('Name'), 5, [ssCtrl]);
  bm := DS.GetBookmark;                  // record 6, selected last
  try
    AssertTrue('IndexOf finds it', FGrid.SelectedRows.IndexOf(bm) >= 0);
    DS.First;
    DS.FreeBookmark(bm);
    bm := DS.GetBookmark;                // record 1, not selected
    AssertEquals('IndexOf: not there', -1, FGrid.SelectedRows.IndexOf(bm));
  finally
    DS.FreeBookmark(bm);
  end;
  FGrid.SelectedRows.Delete;
  AssertEquals('three records deleted', CFixRowCount - 3, FRows.DS.RecordCount);
  AssertEquals('the list emptied', 0, FGrid.SelectedRows.Count);
  AssertFalse('2 gone', FRows.DS.Locate('ID', 2, []));
  AssertFalse('4 gone', FRows.DS.Locate('ID', 4, []));
  AssertFalse('6 gone', FRows.DS.Locate('ID', 6, []));
  AssertTrue('3 stays', FRows.DS.Locate('ID', 3, []));
end;

procedure TDBGridEventsTest.TestSelectedRowsRefreshDropsStaleBookmarks;
var
  stale: TStaleDataSet;
  src: TDataSource;
begin
  stale := TStaleDataSet.Create(nil);
  src := TDataSource.Create(nil);
  try
    FillRowsTable(stale);
    src.DataSet := stale;
    FGrid.DataSource := src;
    Multiselect;
    FGrid.ClickCellWith(ColOf('Name'), 1, []);
    FGrid.ClickCellWith(ColOf('Name'), 3, [ssCtrl]);
    AssertEquals('two selected', 2, FGrid.SelectedRows.Count);
    AssertFalse('nothing stale: nothing dropped', FGrid.SelectedRows.Refresh);
    stale.Stale := stale.GetBookmark;    // record 4 is "gone"
    AssertTrue('Refresh drops it', FGrid.SelectedRows.Refresh);
    AssertEquals('one left', 1, FGrid.SelectedRows.Count);
    stale.First;
    stale.Next;
    AssertTrue('the other one', FGrid.SelectedRows.CurrentRowSelected);
  finally
    FGrid.DataSource := nil;
    src.Free;
    stale.Free;
  end;
end;

procedure TDBGridEventsTest.TestSelectedRowsAreDrawnSelectedWithADot;
var
  b: TBGRABitmap;
  k: TInk;
  r: TRect;
  sel: TBGRAPixel;
begin
  Multiselect;
  FGrid.ClickCellWith(ColOf('Name'), 1, []);
  FGrid.ClickCellWith(ColOf('Name'), 3, [ssCtrl]);
  FGrid.ClickCellWith(ColOf('Name'), 5, []);        // only 6 now
  FGrid.ClickCellWith(ColOf('Name'), 1, [ssCtrl]);  // 2 and 6, on 2
  AssertEquals('two selected', '2,6', SelectedIDs);
  b := FGrid.Snapshot;
  try
    k := RowInk(b, 5, 3);
    AssertTrue('a selected row that is not current: a mark', k.Count > 0);
    AssertTrue(Format('a dot, round (%d / %d)', [k.Left, k.Right]),
      Abs(k.Left - k.Right) <= (k.Left + k.Right) div 4 + 1);
    AssertEquals('an unselected row: none', 0, RowInk(b, 4, 3).Count);
    sel := FGrid.SelectedBackground;
    r := FGrid.CellRect(ColOf('Name'), 5);
    AssertTrue('the selected row''s cell has the selected background',
      Dist(b.GetPixel(r.Right - 4, r.Top + 3), sel) < 40);
    r := FGrid.CellRect(ColOf('Name'), 4);
    AssertTrue('an unselected row''s has not',
      Dist(b.GetPixel(r.Right - 4, r.Top + 3), sel) >= 40);
  finally
    b.Free;
  end;
end;

procedure TDBGridEventsTest.TestClosingEmptiesTheSelection;
begin
  Multiselect;
  FGrid.ClickCellWith(ColOf('Name'), 1, []);
  FGrid.ClickCellWith(ColOf('Name'), 2, [ssCtrl]);
  AssertEquals('two', 2, FGrid.SelectedRows.Count);
  FRows.DS.Close;
  AssertEquals('closed: none', 0, FGrid.SelectedRows.Count);
end;

{ The DBGrid example creates its dataset after the grid. The form marks both as
  destroying before the dataset closes. Check at close, before the dataset is freed. }
procedure TDBGridEventsTest.TestClosingDuringOwnerDestructionReleasesSelection;
begin
  Multiselect;
  FGrid.ClickCellWith(ColOf('Name'), 1, []);
  FGrid.ClickCellWith(ColOf('Name'), 2, [ssCtrl]);
  AssertEquals('two selected', 2, FGrid.SelectedRows.Count);
  FForm.Destroying;
  FRows.DS.Close;
  AssertEquals('release the bookmarks before the dataset is freed', 0, FGrid.SelectedRows.Count);
end;

{ ---------------------------------------------------------- titles and headers ----- }

{ M: OnTitleClick not fired; the string grid's client sort back on a title click. }
procedure TDBGridEventsTest.TestTitleClickFiresAndDoesNotSort;
var
  sortCol: Integer;
  pt: TPoint;
begin
  FGrid.OnTitleClick := @LogTitleClick;
  sortCol := FGrid.SortColumn;
  pt := FGrid.TitlePoint(ColOf('Name'));
  FGrid.Press(pt);
  AssertEquals('not on the press', 0, FLog.Count);
  FGrid.Release(pt);
  AssertEquals('the click', 'title Name', Logged);
  AssertEquals('no sort in the grid', sortCol, FGrid.SortColumn);
  AssertEquals('the records where they were', FixRowName(1),
    FGrid.Cell(ColOf('Name'), 0));
  FLog.Clear;
  FGrid.Press(FGrid.TitlePoint(ColOf('Name')));
  FGrid.Release(FGrid.TitlePoint(ColOf('Amount')));
  AssertEquals('released on another title: no click', 0, FLog.Count);
end;

procedure TDBGridEventsTest.TestDividerDragIsSizedNotATitleClick;
var
  pt: TPoint;
  w: Integer;
begin
  FGrid.OnTitleClick := @LogTitleClick;
  FGrid.OnColumnSized := @LogColumnSized;
  w := FGrid.Columns[ColOf('Name')].Width;
  pt := FGrid.DividerPoint(ColOf('Name'));
  FGrid.Press(pt);
  FGrid.DragTo(Point(pt.X + 20, pt.Y));
  AssertEquals('nothing while dragging', 0, FLog.Count);
  FGrid.Release(Point(pt.X + 20, pt.Y));
  AssertEquals('wider', w + 20, FGrid.Columns[ColOf('Name')].Width);
  AssertEquals('sized once, no title click', 'sized', Logged);
end;

procedure TDBGridEventsTest.TestColumnDragFiresColumnMoved;
var
  a, b: TPoint;
begin
  FGrid.OnColumnMoved := @LogColumnMoved;
  FGrid.OnTitleClick := @LogTitleClick;
  a := FGrid.TitlePoint(1);
  b := FGrid.TitlePoint(3);
  FGrid.Press(a);
  FGrid.DragTo(b);
  FGrid.Release(b);
  AssertEquals('moved from position 1 to 3, no title click', 'moved 1 3',
    Logged);
end;

{ ------------------------------------------------------------------------ D9 ------ }

procedure TDBGridEventsTest.TestCellClickOnTheClickedRecord;
begin
  FGrid.OnCellClick := @LogCellClick;
  FGrid.ClickCellWith(ColOf('Name'), 3, []);
  AssertEquals('once, the record moved there first', 'click Name on 4',
    Logged);
  FGrid.ClickCellWith(ColOf('Amount'), 3, []);
  AssertEquals('again on the same record', 2, FLog.Count);
  AssertEquals('click Amount on 4', FLog[1]);
end;

procedure TDBGridEventsTest.TestColExitThenColEnter;
begin
  FGrid.OnColEnter := @LogColEnter;
  FGrid.OnColExit := @LogColExit;
  FGrid.Col := 0;
  FLog.Clear;
  FGrid.PressKey(VK_RIGHT);
  AssertEquals('exit on the old column, then enter on the new', 'exit 0,enter 1',
    Logged);
  FLog.Clear;
  FGrid.PressKey(VK_DOWN);
  AssertEquals('another record, the same column: neither', 0, FLog.Count);
  FGrid.ClickCellWith(3, 4, []);
  AssertEquals('a click on another column of another record', 'exit 1,enter 3',
    Logged);
end;

procedure TDBGridEventsTest.TestDrawColumnCellSeesEachRowsRecord;
var
  b: TBGRABitmap;
  r, nameCol: Integer;
begin
  FGrid.OnDrawColumnCell := @LogDrawCell;
  nameCol := ColOf('Name');
  b := FGrid.Snapshot;
  b.Free;
  for r := 0 to FGrid.RowCount - 1 do
    AssertTrue('row ' + IntToStr(r) + ' drawn with its own record',
      FLog.IndexOf(Format('%d=%s', [FGrid.CellRect(nameCol, r).Top, FixRowName(r + 1)])) >= 0);
  AssertTrue('the current cell is focused', FLog.IndexOf('ID focused') >= 0);
  AssertEquals('the dataset is where it was', 1, ID);
end;

procedure TDBGridEventsTest.TestDrawColumnCellCanTakeTheText;

  function DarkIn(B: TBGRABitmap; const R: TRect): Integer;
  var
    x, y: Integer;
    p: TBGRAPixel;
  begin
    Result := 0;
    for y := R.Top + 2 to R.Bottom - 3 do
      for x := R.Left + 2 to R.Right - 3 do
      begin
        p := B.GetPixel(x, y);
        if p.red + p.green + p.blue < 300 then Inc(Result);
      end;
  end;

var
  b: TBGRABitmap;
  r: TRect;
  before, after: Integer;
begin
  r := FGrid.CellRect(ColOf('Name'), 2);
  b := FGrid.Snapshot;
  try
    before := DarkIn(b, r);
  finally
    b.Free;
  end;
  AssertTrue('the name is drawn', before > 0);
  FGrid.OnDrawColumnCell := @TakeNameCell;
  b := FGrid.Snapshot;
  try
    after := DarkIn(b, r);
  finally
    b.Free;
  end;
  AssertEquals('handled: no text of the grid''s', 0, after);
end;

procedure TDBGridEventsTest.TestDrawColumnCellIsHandedTheWholeOfACellPartlyOutOfView;
var
  whole, seen, vis, cell: TRect;
begin
  { Red while DoDrawCell hands the host CellVisibleRect instead of CellRect (#286). }
  FTargetCol := 0;
  FTargetRow := 2;
  whole := RectHandedAt(0);
  seen := RectHandedAt(30);
  cell := FGrid.CellRect(0, 2);
  vis := FGrid.CellVisibleRect(0, 2);
  AssertTrue('precondition: the cell is partly under the indicator band',
    (vis.Right - vis.Left) < (cell.Right - cell.Left));
  AssertEquals('the width the cell has wholly in view', whole.Right - whole.Left,
    seen.Right - seen.Left);
  AssertEquals('left', cell.Left, seen.Left);
  AssertEquals('right', cell.Right, seen.Right);
  AssertEquals('top', cell.Top, seen.Top);
  AssertEquals('bottom', cell.Bottom, seen.Bottom);
end;

procedure TDBGridEventsTest.TestDrawColumnCellInkStaysInTheVisiblePartOfTheCell;
var
  b: TBGRABitmap;
  vis: TRect;
  nIn, nOut: Integer;
begin
  { Red while DoDrawCell does not set the clip to the visible part of the cell (#286): the
    host fills the whole Rect and three pixels round it. }
  FTargetCol := 0;
  FTargetRow := 2;
  ScrollTo(30);
  FGrid.OnDrawColumnCell := @PaintTargetCell;
  FFill := True;
  FOverdraw := 3;
  b := FGrid.Snapshot;
  try
    vis := FGrid.CellVisibleRect(0, 2);
    AssertTrue('precondition: the cell is partly out of view',
      (vis.Right - vis.Left) < (FGrid.CellRect(0, 2).Right - FGrid.CellRect(0, 2).Left));
    CountInk(b, vis, nIn, nOut);
  finally
    b.Free;
  end;
  AssertTrue('the host drew in the part in view', nIn > 0);
  AssertEquals('pixels of the host''s ink outside the part of the cell in view', 0, nOut);
end;

procedure TDBGridEventsTest.TestDrawColumnCellDoesNotWidenAClipAlreadySet;
var
  b: TBGRABitmap;
  vis, half: TRect;
  nIn, nOut: Integer;
begin
  { Red while DoDrawCell sets the clip to the visible part instead of narrowing the one it
    finds (#286). }
  FTargetCol := 1;
  FTargetRow := 2;
  vis := FGrid.CellVisibleRect(1, 2);
  half := Rect(vis.Left, vis.Top, (vis.Left + vis.Right) div 2, vis.Bottom);
  FGrid.NarrowOn := True;
  FGrid.NarrowCol := 1;
  FGrid.NarrowRow := 2;
  FGrid.Narrow := half;
  FGrid.OnDrawColumnCell := @PaintTargetCell;
  FFill := True;
  FOverdraw := 0;
  b := FGrid.Snapshot;
  try
    CountInk(b, half, nIn, nOut);
  finally
    b.Free;
  end;
  AssertTrue('the host drew in the half that is being painted', nIn > 0);
  AssertEquals('pixels of the host''s ink outside that half', 0, nOut);
end;

procedure TDBGridEventsTest.TestDrawColumnCellPutsTheClipBackAlsoWhenTheHostRaises;
var
  b: TBGRABitmap;
begin
  { Red while DoDrawCell leaves its narrowed clip on the painter, or restores it only when
    the host returns (#286). }
  FTargetCol := 1;
  FTargetRow := 2;
  FGrid.OnDrawColumnCell := @PaintTargetCell;
  FFill := True;
  b := FGrid.Snapshot;
  b.Free;
  AssertTrue('precondition: cells were asked', FGrid.Calls > 0);
  AssertEquals('calls that came back with another clip', 0, FGrid.ClipChanged);
  FRaise := True;
  FGrid.Calls := 0;
  try
    b := FGrid.Snapshot;
    b.Free;
  except
    on E: Exception do ;
  end;
  AssertTrue('precondition: the host was asked, and raised', FSeenCalls > 0);
  AssertEquals('after a raise: calls that came back with another clip', 0,
    FGrid.ClipChanged);
end;

procedure TDBGridEventsTest.TestDrawColumnCellOfACellInViewIsHandedItsVisibleRect;
var
  seen: TRect;
begin
  { A guard: red if a cell wholly in view is handed anything but the rectangle it was
    handed before (#286), such as the clip's device rectangle. }
  FTargetCol := ColOf('Name');
  FTargetRow := 2;
  seen := RectHandedAt(0);
  AssertTrue('precondition: the cell is wholly in view',
    EqualRect(FGrid.CellRect(FTargetCol, 2), FGrid.CellVisibleRect(FTargetCol, 2)));
  AssertTrue('the visible rect', EqualRect(seen, FGrid.CellVisibleRect(FTargetCol, 2)));
end;

procedure TDBGridEventsTest.TestDrawColumnTitleForEachTitle;
var
  b: TBGRABitmap;
  i: Integer;
begin
  FGrid.OnDrawColumnTitle := @LogDrawTitle;
  b := FGrid.Snapshot;
  b.Free;
  for i := 0 to FGrid.Columns.Count - 1 do
    if FGrid.Columns[i].Visible and (FGrid.CellRect(i, 0).Left < FGrid.Width) then
      AssertTrue('the title of ' + FGrid.Columns[i].FieldName,
        FLog.IndexOf(Format('%s %d 0', [FGrid.Columns[i].FieldName,
          FGrid.CellRect(i, 0).Left])) >= 0);
end;

procedure TDBGridEventsTest.TestPrepareCanvasStylesTheCell;
var
  b: TBGRABitmap;
  r: TRect;
begin
  FGrid.OnPrepareCanvas := @PaintRowThreeRed;
  b := FGrid.Snapshot;
  try
    r := FGrid.CellRect(ColOf('Name'), 2);
    AssertTrue('record 3''s cell red',
      Dist(b.GetPixel(r.Right - 4, r.Top + 3), BGRA(255, 0, 0)) < 30);
    r := FGrid.CellRect(ColOf('Name'), 1);
    AssertTrue('record 2''s not',
      Dist(b.GetPixel(r.Right - 4, r.Top + 3), BGRA(255, 0, 0)) >= 30);
    r := FGrid.CellRect(ColOf('Amount'), 2);
    AssertTrue('nor another column',
      Dist(b.GetPixel(r.Left + 4, r.Top + 3), BGRA(255, 0, 0)) >= 30);
  finally
    b.Free;
  end;
end;

procedure TDBGridEventsTest.TestGetCellHintOnTheHoveredRecord;
begin
  FGrid.Options := FGrid.Options + [dgCellHints];   // LCL's switch for cell hints
  FGrid.Hint := 'mine';
  FGrid.Hover(ColOf('Name'), 2);
  AssertEquals('no handler: the grid''s hint is left alone', 'mine', FGrid.Hint);
  FGrid.OnGetCellHint := @HintTheName;
  FGrid.Hover(ColOf('Amount'), 4);
  FGrid.Hover(ColOf('Name'), 3);
  AssertEquals('the hovered record''s value', 'Name: ' + FixRowName(4), FGrid.Hint);
  AssertTrue('asked', FCount > 0);
  AssertEquals('the dataset stays put', 1, ID);
end;

procedure TDBGridEventsTest.TestSelectEditorPutsTheControlOnTheCell;
begin
  FEditor := TEdit.Create(FForm);
  FEditor.Parent := FForm;
  FEditor.Visible := False;
  FGrid.OnSelectEditor := @PickTheEdit;
  FGrid.Col := ColOf('Amount');
  FGrid.PressKey(VK_F2);
  AssertEquals('asked for Amount', 'select Amount', Logged);
  AssertFalse('not given: the grid''s own editor', FEditor.Visible);
  FGrid.EndEdit(False);
  FGrid.Col := ColOf('Name');
  FGrid.PressKey(VK_F2);
  AssertTrue('the control is the editor', FEditor.Visible);
  AssertSame('on the grid', TWinControl(FGrid), FEditor.Parent);
  AssertEquals('with the field''s text', FixRowName(1), FEditor.Text);
  FEditor.Text := 'Picked';
  FGrid.EndEdit(True);
  AssertEquals('read back into the field', 'Picked', DS.FieldByName('Name').AsString);
  AssertFalse('hidden again', FEditor.Visible);
end;

procedure TDBGridEventsTest.TestEditButtonClick;
var
  r: TRect;
  c: Integer;
begin
  c := ColOf('Name');
  FGrid.Columns[c].EditorKind := gekEllipsis;
  FGrid.OnEditButtonClick := @CountNotify;
  { #489: the button is the current cell's, as in LCL's and VCL's DB grids. }
  AssertTrue('not on a row the cursor is not on', IsRectEmpty(FGrid.EllipsisRect(c, 2)));
  FGrid.ClickCellWith(c, 2, []);
  AssertEquals('setup: the click went to the record', 3, ID);
  AssertEquals('and pressed no button', 0, FCount);
  r := FGrid.EllipsisRect(c, 2);
  AssertFalse('an ellipsis button', IsRectEmpty(r));
  FGrid.ClickAt((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
  AssertEquals('pressed once', 1, FCount);
  AssertEquals('on its record', 3, ID);
  FGrid.ClickCellWith(ColOf('Amount'), 2, []);
  AssertEquals('another cell: not', 1, FCount);
end;

procedure TDBGridEventsTest.TestUserCheckboxState;
var
  c: Integer;
begin
  c := ColOf('Flag');
  AssertTrue('record 1 flagged', FGrid.CellCheckState(c, 0) = cbChecked);
  FGrid.OnUserCheckboxState := @GrayEveryBox;
  AssertTrue('the handler''s state', FGrid.CellCheckState(c, 0) = cbGrayed);
  AssertTrue('every row', FGrid.CellCheckState(c, 1) = cbGrayed);
  AssertTrue('given the field''s state: checked', FLog.IndexOf('Flag 1') >= 0);
  AssertTrue('and unchecked', FLog.IndexOf('Flag 0') >= 0);
end;

{ ----------------------------------------------------------------- left over ------ }

{ M: Tab not wrapping. }
procedure TDBGridEventsTest.TestTabWrapsToTheNextRecord;
var
  n: Integer;
begin
  n := FGrid.RowCount;
  DS.MoveBy(n - 1);
  AssertEquals('on the window''s last row', n - 1, FGrid.Row);
  FGrid.Col := FGrid.LastVisibleCol;
  AssertEquals('Tab consumed', 0, FGrid.PressKey(VK_TAB));
  AssertEquals('the next record', n + 1, ID);
  AssertEquals('its first field', FGrid.FirstVisibleCol, FGrid.Col);
  AssertEquals('the window scrolled', n - 1, FGrid.Row);
  FGrid.Col := 1;
  FGrid.PressKey(VK_TAB);
  AssertEquals('inside the row: the next field', 2, FGrid.Col);
  AssertEquals('the same record', n + 1, ID);
end;

procedure TDBGridEventsTest.TestTabOnTheLastRecordAppends;
begin
  DS.Last;
  FGrid.Col := FGrid.LastVisibleCol;
  FGrid.PressKey(VK_TAB);
  AssertTrue('a new record', DS.State = dsInsert);
  AssertEquals('its first field', FGrid.FirstVisibleCol, FGrid.Col);
  DS.Cancel;
  FGrid.Options := FGrid.Options + [dgDisableInsert];
  DS.Last;
  FGrid.Col := FGrid.LastVisibleCol;
  FGrid.PressKey(VK_TAB);
  AssertTrue('dgDisableInsert: none', DS.State = dsBrowse);
  AssertEquals('still the last record', CFixRowCount, ID);
end;

procedure TDBGridEventsTest.TestShiftTabWrapsBack;
var
  first: Integer;
begin
  DS.Last;
  DS.MoveBy(-(FGrid.RowCount - 1));
  AssertEquals('on the window''s first row', 0, FGrid.Row);
  first := ID;
  AssertTrue('records above the window', first > 1);
  FGrid.Col := FGrid.FirstVisibleCol;
  AssertEquals('Shift+Tab consumed', 0, FGrid.PressKey(VK_TAB, [ssShift]));
  AssertEquals('the record before', first - 1, ID);
  AssertEquals('its last field', FGrid.LastVisibleCol, FGrid.Col);
  DS.First;
  FGrid.Col := FGrid.FirstVisibleCol;
  FGrid.PressKey(VK_TAB, [ssShift]);
  AssertEquals('on the first record it goes nowhere', 1, ID);
end;

{ #111: the last field is the last one on screen, not the one with the highest index. }
procedure TDBGridEventsTest.TestTabWrapsOffTheFieldsAtTheEndsOnScreen;
var
  n, last, first: Integer;
begin
  n := FGrid.RowCount;
  DS.MoveBy(n - 1);
  last := FGrid.LastVisibleCol;
  FGrid.Columns[last].Position := 0;        { the last field dragged to the front }
  AssertTrue('premise: another field ends the row on screen', FGrid.LastVisibleCol <> last);
  FGrid.Col := last;
  FGrid.PressKey(VK_TAB);
  AssertEquals('first on screen: Tab stays in the record', n, ID);
  FGrid.Col := FGrid.LastVisibleCol;
  FGrid.PressKey(VK_TAB);
  AssertEquals('off the last field on screen: the next record', n + 1, ID);

  DS.Last;
  DS.MoveBy(-(FGrid.RowCount - 1));
  first := ID;
  FGrid.Col := 0;                           { second on screen now }
  FGrid.PressKey(VK_TAB, [ssShift]);
  AssertEquals('Shift+Tab stays in the record', first, ID);
end;

{ M: OnCheckBoxChange after a refused Edit. }
procedure TDBGridEventsTest.TestRefusedEditFiresNoCheckBoxChange;
var
  c: Integer;
begin
  c := ColOf('Flag');
  FGrid.OnCheckBoxChange := @CountCheck;
  FRows.Src.AutoEdit := False;
  FGrid.Col := c;
  FGrid.PressKey(VK_SPACE);
  FGrid.ClickCheckBox(c, 0);
  AssertEquals('refused: no change reported', 0, FCount);
  AssertTrue('nothing changed', DS.FieldByName('Flag').AsBoolean);
  AssertTrue('still browsing', DS.State = dsBrowse);
  FRows.Src.AutoEdit := True;
  FGrid.PressKey(VK_SPACE);
  AssertEquals('allowed: reported', 1, FCount);
  AssertFalse('and changed', DS.FieldByName('Flag').AsBoolean);
end;

{ The base grid's DoMouseWheel fires none of the wheel events today; the DB grid fires them
  itself (FireWheelEvents). When the base fix lands, a second fire shows here. }
procedure TDBGridEventsTest.TestOneNotchFiresTheEventOnce;
begin
  FGrid.OnMouseWheel := @CountWheel;
  WheelTick(FGrid, -120);
  AssertEquals('with a dataset: once', 1, FCount);
  AssertEquals('and the record moved', 2, ID);
  FGrid.DataSource := nil;
  FCount := 0;
  WheelTick(FGrid, -120);
  AssertEquals('without one: once', 1, FCount);
end;

initialization
  RegisterTest(TDBGridEventsTest);
end.
