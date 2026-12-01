unit test.richedit.tableresize;

{ Column widths and row heights (TTyRichSetColumnEdge, TTyRichSetRowWidths and the control's
  edge drags): a column's edge dragged - the cells either side trade width, with Shift the
  rest follows, the last edge changes the table's width -, only the selected rows when cells
  are selected, a cell never narrower than its padding and a character, a double click's fit,
  a row's bottom at least where it is dropped, Esc and a release that moved nothing, Word's
  rows that share an edge within 15 twips, one undo step and the file's bytes back, the
  ruler's column markers, and a drag that lays nothing out. A control with the test device;
  no window. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Graphics, Controls, Forms, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Controller, tyControls.RichEdit.Text, tyControls.RichEdit.Model,
  tyControls.RichEdit.Commands, tyControls.RichEdit.TableProps, tyControls.RichEdit.RtfRead,
  tyControls.RichEdit.Layout, tyControls.RichEdit, tyControls.RichEdit.Ruler,
  tyControls.RichEdit.Builder, tyControls.Cursors,
  tyControls.StrConsts, test.richedit.layoutdevice;

type
  TIntArray = array of Integer;

  TResizeRich = class(TTyRichEdit)
  protected
    function CreateDevice: TTyRichTextDevice; override;
  public
    Refusals: TStringList;
    destructor Destroy; override;
    procedure Refused(Sender: TObject; const AReason: string);
    procedure Press(X, Y: Integer; AShift: TShiftState = []);
    procedure MoveTo(X, Y: Integer; AShift: TShiftState = [ssLeft]);
    procedure Release(X, Y: Integer; AShift: TShiftState = []);
    procedure Key(AKey: Word; AShift: TShiftState = []);
    function CursorAtPoint(X, Y: Integer): TCursor;
    procedure PaintInto(B: TBGRABitmap);
  end;

  TResizeRuler = class(TTyRichEditRuler)
  public
    procedure Press(X, Y: Integer; AShift: TShiftState = []);
    procedure MoveTo(X, Y: Integer; AShift: TShiftState = []);
    procedure Release(X, Y: Integer; AShift: TShiftState = []);
    function EdgeMid(AIndex: Integer): TPoint;
    function EdgeShown(AIndex: Integer): Boolean;
    function EditOffsetNow: Integer;
  end;

  TTyRichTableResizeTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FRich: TResizeRich;
    procedure MakeTable(ARows, ACols: Integer);
    procedure LoadRtf(const S: RawByteString);
    function SaveRtf: RawByteString;
    function CellStart(ARow, ACol: Integer): TTyRichPos;
    function CellEnd(ARow, ACol: Integer): TTyRichPos;
    function RowAt(ARow: Integer): TTyRichRow;
    function EdgesOf(ARow: Integer): TTyRichEdges;
    function RowY(ARow: Integer): Integer;
    // the client x of every column edge band along client y AY, left to right
    function Bands(AY: Integer): TIntArray;
    function RowBottomY(ARow: Integer): Integer;
    procedure Sel(AAnchor, ACaret: TTyRichPos);
    procedure Drag(AX, AY, ADX, ADY: Integer; AShift: TShiftState = []);
    function FitSampleColumn(const AItems: array of string; APPI, AZoom: Integer): string;
    procedure TitleRowFit(AMerged: Boolean);
    function FitLongestLine(const AItems: array of string; APPI, AZoom: Integer;
      AState: Integer; out AEdge0: Integer): string;
    procedure CheckRowBand(const AWhat: string; const ARtf: RawByteString;
      APPI, AZoom, AScroll, ACol, ALine: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDragMovesOneEdgeAndKeepsTheTableWidth;
    procedure TestShiftDragShiftsTheRest;
    procedure TestTheLastEdgeChangesTheTable;
    procedure TestTheLeftEdgeMovesTheTablesStart;
    procedure TestOnlySelectedRowsWhenCellsAreSelected;
    procedure TestAnEdgeOutsideTheSelectedRowsIsItsOwn;
    procedure TestAWidthOfAFilesRowIsSaved;
    procedure TestAShiftDragPassesTheNextCellsLeast;
    procedure TestARowsBottomAnswersOnlyNearTheTable;
    procedure TestMinimumWidth;
    procedure TestDoubleClickFitsTheColumn;
    procedure TestTheSamplesFirstColumnFitsOnOneLine;
    procedure TestAFittedColumnTakesItsCellsLongestLine;
    procedure TestTheFitMeasuresTheRowsItChanges;
    procedure TestTheFitIsTheSameWhateverTheAlignment;
    procedure TestAWideTitleRowDoesNotWidenAColumn;
    procedure TestAnEmptyIndentedParagraphAsksForNothing;
    procedure TestRowEdgeSetsAtLeast;
    procedure TestTheRowBandIsItsLineAndJustBelowIt;
    procedure TestEscAndNoMoveChangeNothing;
    procedure TestIrregularRowsMoveBySharedEdges;
    procedure TestOneUndoStepAndBytesBack;
    procedure TestTheRulerShowsAndDragsColumnEdges;
    procedure TestAMoveDrawsOnlyTheGuide;
    procedure TestTheUserDoors;
    procedure TestANestedRowAndAPartOfALongFileAreRefused;
    procedure TestEdgesWithin15TwipsAreOne;
    procedure TestTheViewStaysWhereItWas;
    procedure TestAPageAsTallAsItsContentFollows;
    procedure TestADisplayPageAndAViewerOfferNothing;
    procedure TestADragOfAMergedCellsEdgeKeepsTheRowsTogether;
    procedure TestDistributeColumnsKeepsAMergedTableTogether;
    procedure TestATableIsNoWiderThanWordsWidest;
    procedure TestTheEdgeDoorIsLimitedByEveryRow;
  end;

implementation

const
  BS = '\';

function FixtureBytes(const AName: string): RawByteString;
var
  f: TFileStream;
begin
  Result := '';
  f := TFileStream.Create(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'tests' + PathDelim +
    'fixtures' + PathDelim + 'rtf' + PathDelim + AName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, f.Size);
    if f.Size > 0 then f.ReadBuffer(Result[1], f.Size);
  finally
    f.Free;
  end;
end;

{ ---- the control ---- }

var
  // True: the control a test makes measures with the real device, as a window's does
  GRealDevice: Boolean = False;

function TResizeRich.CreateDevice: TTyRichTextDevice;
begin
  if GRealDevice then Result := TTyRichBgraDevice.Create
  else Result := TTyRichTestDevice.Create;
end;

destructor TResizeRich.Destroy;
begin
  Refusals.Free;
  inherited Destroy;
end;

procedure TResizeRich.Refused(Sender: TObject; const AReason: string);
begin
  Refusals.Add(AReason);
end;

procedure TResizeRich.Press(X, Y: Integer; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift + [ssLeft], X, Y);
end;

procedure TResizeRich.MoveTo(X, Y: Integer; AShift: TShiftState);
begin
  MouseMove(AShift, X, Y);
end;

procedure TResizeRich.Release(X, Y: Integer; AShift: TShiftState);
begin
  MouseUp(mbLeft, AShift, X, Y);
end;

procedure TResizeRich.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

function TResizeRich.CursorAtPoint(X, Y: Integer): TCursor;
begin
  Result := CursorAt(X, Y);
end;

procedure TResizeRich.PaintInto(B: TBGRABitmap);
begin
  RenderTo(B.Canvas, Rect(0, 0, Width, Height), Font.PixelsPerInch);
end;

procedure TResizeRuler.Press(X, Y: Integer; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift + [ssLeft], X, Y);
end;

procedure TResizeRuler.MoveTo(X, Y: Integer; AShift: TShiftState);
begin
  MouseMove(AShift + [ssLeft], X, Y);
end;

procedure TResizeRuler.Release(X, Y: Integer; AShift: TShiftState);
begin
  MouseUp(mbLeft, AShift, X, Y);
end;

function TResizeRuler.EdgeMid(AIndex: Integer): TPoint;
var
  r: TRect;
begin
  if not MarkerRect(rmkColumnEdge, AIndex, r) then raise Exception.Create('the edge is not shown');
  Result := Point(MarkerX(rmkColumnEdge, AIndex), (r.Top + r.Bottom) div 2);
end;

function TResizeRuler.EdgeShown(AIndex: Integer): Boolean;
var
  r: TRect;
begin
  Result := MarkerRect(rmkColumnEdge, AIndex, r);
end;

function TResizeRuler.EditOffsetNow: Integer;
begin
  Result := EditOffset;
end;

{ ---- the fixture ---- }

procedure TTyRichTableResizeTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FRich := TResizeRich.Create(nil);
  FRich.Refusals := TStringList.Create;
  FRich.Controller := FCtl;
  FRich.Font.PixelsPerInch := 96;
  FRich.SetBounds(0, 0, 700, 400);
  FRich.OnEditRefused := @FRich.Refused;
end;

procedure TTyRichTableResizeTest.TearDown;
begin
  FreeAndNil(FRich);
  FreeAndNil(FCtl);
end;

// 'before', an ARows x ACols table of 'rNcM' (1440 twips a cell), 'after'
procedure TTyRichTableResizeTest.MakeTable(ARows, ACols: Integer);
var
  d: TTyRichDocument;
  r, c, f, l: Integer;
begin
  FRich.Lines.Text := 'before' + LineEnding + 'after';
  d := FRich.Document;
  AssertTrue('a table', d.Execute(TTyRichInsertTable.Create(d.Text.ParaStart(1), ARows, ACols,
    1440 * ACols)));
  for r := ARows - 1 downto 0 do
    for c := ACols - 1 downto 0 do
    begin
      d.TableCellParas(1, r, c, f, l);
      d.Execute(TTyRichInsertText.Create(d.Text.ParaStart(f), Format('r%dc%d', [r, c])));
    end;
  d.ClearUndo;
  FRich.UpdateView;
end;

procedure TTyRichTableResizeTest.LoadRtf(const S: RawByteString);
var
  st: TStringStream;
begin
  st := TStringStream.Create(S);
  try
    FRich.LoadFromStream(st);
  finally
    st.Free;
  end;
  FRich.FinishLoading;
  FRich.UpdateView;
end;

function TTyRichTableResizeTest.SaveRtf: RawByteString;
var
  st: TStringStream;
begin
  st := TStringStream.Create('');
  try
    FRich.SaveToStream(st, rfRtf);
    Result := st.DataString;
  finally
    st.Free;
  end;
end;

function TTyRichTableResizeTest.CellStart(ARow, ACol: Integer): TTyRichPos;
var
  f, l: Integer;
begin
  AssertTrue('the cell', FRich.Document.TableCellParas(1, ARow, ACol, f, l));
  Result := FRich.Document.Text.ParaStart(f);
end;

function TTyRichTableResizeTest.CellEnd(ARow, ACol: Integer): TTyRichPos;
var
  f, l: Integer;
begin
  AssertTrue('the cell', FRich.Document.TableCellParas(1, ARow, ACol, f, l));
  Result := FRich.Document.Text.ParaStart(l) + FRich.Document.Text.ParaLength(l) + 1;
end;

function TTyRichTableResizeTest.RowAt(ARow: Integer): TTyRichRow;
begin
  Result := FRich.Document.CellAt(FRich.Document.Text.ParaOfPos(CellStart(ARow, 0))).Row;
end;

function TTyRichTableResizeTest.EdgesOf(ARow: Integer): TTyRichEdges;
begin
  Result := RowAt(ARow).CellEdges;
end;

function TTyRichTableResizeTest.RowY(ARow: Integer): Integer;
var
  r: TRect;
begin
  r := FRich.PositionRect(CellStart(ARow, 0), False);
  Result := (r.Top + r.Bottom) div 2;
end;

function TTyRichTableResizeTest.Bands(AY: Integer): TIntArray;
var
  x, start: Integer;
begin
  Result := nil;
  start := -1;
  for x := 0 to FRich.Width do
    if (x < FRich.Width) and (FRich.CursorAtPoint(x, AY) = crSizeWE) then
    begin
      if start < 0 then start := x;
    end
    else if start >= 0 then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := (start + x - 1) div 2;
      start := -1;
    end;
end;

function TTyRichTableResizeTest.RowBottomY(ARow: Integer): Integer;
var
  y, x, start: Integer;
begin
  x := Bands(RowY(ARow))[0] + 20;
  start := -1;
  for y := RowY(ARow) to FRich.Height - 1 do
    if FRich.CursorAtPoint(x, y) = crSizeNS then
    begin
      if start < 0 then start := y;
    end
    else if start >= 0 then
      Exit((start + y - 1) div 2);
  Result := -1;
end;

procedure TTyRichTableResizeTest.Sel(AAnchor, ACaret: TTyRichPos);
begin
  FRich.SelStart := AAnchor;
  FRich.SelLength := ACaret - AAnchor;
end;

procedure TTyRichTableResizeTest.Drag(AX, AY, ADX, ADY: Integer; AShift: TShiftState);
begin
  FRich.Press(AX, AY, AShift);
  FRich.MoveTo(AX + ADX div 2, AY + ADY div 2, AShift + [ssLeft]);
  FRich.MoveTo(AX + ADX, AY + ADY, AShift + [ssLeft]);
  FRich.Release(AX + ADX, AY + ADY, AShift);
end;

{ ---- column edges ---- }

procedure TTyRichTableResizeTest.TestDragMovesOneEdgeAndKeepsTheTableWidth;
var
  b: TIntArray;
  e0, e: TTyRichEdges;
  r: Integer;
begin
  MakeTable(3, 3);
  b := Bands(RowY(1));
  AssertEquals('four edges', 4, Length(b));
  AssertEquals('a column''s edge: east-west', crSizeWE, FRich.CursorAtPoint(b[1], RowY(1)));
  e0 := EdgesOf(1);
  Drag(b[1], RowY(1), 30, 0);
  AssertEquals('one step', 1, FRich.Document.UndoDepth);
  for r := 0 to 2 do
  begin
    e := EdgesOf(r);
    AssertTrue(Format('row %d: the edge moved (%d)', [r, e[0]]), Abs(e[0] - (e0[0] + 450)) <= 15);
    AssertEquals(Format('row %d: the next edge stays', [r]), e0[1], e[1]);
    AssertEquals(Format('row %d: the table''s width stays', [r]), e0[2], e[2]);
  end;
  // the edge where it went: under the pointer
  b := Bands(RowY(1));
  AssertTrue(Format('drawn there (%d)', [b[1]]), Abs(b[1] - (30 + Bands(RowY(0))[1] - 30)) <= 1);
end;

procedure TTyRichTableResizeTest.TestShiftDragShiftsTheRest;
var
  b: TIntArray;
  e0, e: TTyRichEdges;
  r: Integer;
begin
  MakeTable(3, 3);
  b := Bands(RowY(0));
  e0 := EdgesOf(0);
  Drag(b[1], RowY(0), 30, 0, [ssShift]);
  for r := 0 to 2 do
  begin
    e := EdgesOf(r);
    AssertTrue(Format('row %d: its edge', [r]), Abs(e[0] - (e0[0] + 450)) <= 15);
    AssertEquals(Format('row %d: the next cell keeps its width', [r]), e0[1] - e0[0], e[1] - e[0]);
    AssertEquals(Format('row %d: the table wider', [r]), e0[2] + (e[0] - e0[0]), e[2]);
  end;
  // narrower with Shift: the rest follows to the left
  b := Bands(RowY(0));
  e0 := EdgesOf(0);
  Drag(b[1], RowY(0), -20, 0, [ssShift]);
  e := EdgesOf(2);
  AssertTrue('narrower', Abs(e[0] - (e0[0] - 300)) <= 15);
  AssertEquals('the last cell keeps its width', e0[2] - e0[1], e[2] - e[1]);
end;

procedure TTyRichTableResizeTest.TestTheLastEdgeChangesTheTable;
var
  b: TIntArray;
  e0, e: TTyRichEdges;
begin
  MakeTable(2, 3);
  b := Bands(RowY(0));
  e0 := EdgesOf(0);
  Drag(b[3], RowY(0), 40, 0);
  e := EdgesOf(1);
  AssertEquals('the first edge stays', e0[0], e[0]);
  AssertEquals('the second edge stays', e0[1], e[1]);
  AssertTrue(Format('the table''s right edge (%d)', [e[2]]), Abs(e[2] - (e0[2] + 600)) <= 15);
  // narrower: no further than the last cell's least width
  b := Bands(RowY(0));
  Drag(b[3], RowY(0), -300, 0);
  e := EdgesOf(0);
  AssertTrue('the last cell kept a width', e[2] - e[1] >= 216);
end;

procedure TTyRichTableResizeTest.TestTheLeftEdgeMovesTheTablesStart;
var
  b: TIntArray;
  e0, e: TTyRichEdges;
  l0: Integer;
begin
  MakeTable(2, 2);
  b := Bands(RowY(0));
  e0 := EdgesOf(0);
  l0 := RowAt(0).Format.Row.LeftTwips;
  Drag(b[0], RowY(0), 20, 0);
  e := EdgesOf(1);
  AssertTrue('the start moved', Abs(RowAt(1).Format.Row.LeftTwips - (l0 + 300)) <= 15);
  AssertEquals('the first cell''s right edge stays', e0[0], e[0]);
  AssertEquals('the table''s right edge stays', e0[1], e[1]);
  // with Shift: the whole table moves
  b := Bands(RowY(0));
  e0 := EdgesOf(0);
  l0 := RowAt(0).Format.Row.LeftTwips;
  Drag(b[0], RowY(0), 20, 0, [ssShift]);
  e := EdgesOf(0);
  AssertTrue('the start moved again', Abs(RowAt(0).Format.Row.LeftTwips - (l0 + 300)) <= 15);
  AssertEquals('the cells moved with it', e0[1] - e0[0], e[1] - e[0]);
  AssertEquals('the cells moved with it: by as much', RowAt(0).Format.Row.LeftTwips - l0, e[0] - e0[0]);
end;

procedure TTyRichTableResizeTest.TestOnlySelectedRowsWhenCellsAreSelected;
var
  b: TIntArray;
  e0, e: TTyRichEdges;
begin
  MakeTable(4, 3);
  e0 := EdgesOf(0);
  // rows 1 and 2, the first two cells of each
  Sel(CellStart(1, 0), CellEnd(2, 1));
  AssertTrue('cells', FRich.SelectedCells.InTable);
  b := Bands(RowY(1));
  Drag(b[1], RowY(1), 30, 0);
  AssertTrue('row 1 moved', Abs(EdgesOf(1)[0] - (e0[0] + 450)) <= 15);
  AssertTrue('row 2 moved', Abs(EdgesOf(2)[0] - (e0[0] + 450)) <= 15);
  e := EdgesOf(0);
  AssertEquals('row 0 stays', e0[0], e[0]);
  e := EdgesOf(3);
  AssertEquals('row 3 stays', e0[0], e[0]);
end;

{ Cells of rows 0 and 1 selected: an edge dragged in row 3 - outside them - moves for every row
  that shares it, as with nothing selected; row 3's bottom dragged sets row 3's height alone. }
procedure TTyRichTableResizeTest.TestAnEdgeOutsideTheSelectedRowsIsItsOwn;
var
  b: TIntArray;
  e0: TTyRichEdges;
  r, y: Integer;
begin
  MakeTable(4, 3);
  e0 := EdgesOf(0);
  Sel(CellStart(0, 0), CellEnd(1, 1));
  AssertTrue('cells', FRich.SelectedCells.InTable);
  b := Bands(RowY(3));
  Drag(b[1], RowY(3), 30, 0);
  for r := 0 to 3 do
    AssertTrue(Format('row %d moved', [r]), Abs(EdgesOf(r)[0] - (e0[0] + 450)) <= 15);
  FRich.Undo;
  Sel(CellStart(0, 0), CellEnd(1, 1));
  y := RowBottomY(3);
  AssertTrue('row 3''s bottom', y > 0);
  Drag(Bands(RowY(3))[0] + 20, y, 0, 30);
  AssertTrue('row 3 has a height', RowAt(3).Format.Row.HeightTwips > 0);
  AssertEquals('row 0 has none', 0, RowAt(0).Format.Row.HeightTwips);
  AssertEquals('row 1 has none', 0, RowAt(1).Format.Row.HeightTwips);
end;

{ With Shift the rest of the row follows: the edge goes past where the next cell's least width
  would stop it without Shift. }
procedure TTyRichTableResizeTest.TestAShiftDragPassesTheNextCellsLeast;
var
  b: TIntArray;
  e0, e: TTyRichEdges;
begin
  MakeTable(2, 3);
  e0 := EdgesOf(0);
  b := Bands(RowY(0));
  // 100 px: 1500 twips, more than the next cell (1440) has
  Drag(b[1], RowY(0), 100, 0, [ssShift]);
  e := EdgesOf(0);
  AssertTrue(Format('past the next cell''s old edge (%d)', [e[0]]), e[0] > e0[1]);
  AssertTrue('where it was dropped', Abs(e[0] - (e0[0] + 1500)) <= 15);
  AssertEquals('the next cell kept its width', e0[1] - e0[0], e[1] - e[0]);
end;

{ A row's bottom answers within the edge band beside the table, not further right. }
procedure TTyRichTableResizeTest.TestARowsBottomAnswersOnlyNearTheTable;
var
  b: TIntArray;
  y, right: Integer;
begin
  MakeTable(2, 3);
  // the table's last row: below it no row's column edges answer first
  y := RowBottomY(1);
  AssertTrue('row 1''s bottom', y > 0);
  b := Bands(RowY(1));
  right := b[High(b)];
  AssertEquals('just right of the table', crSizeNS, FRich.CursorAtPoint(right + 1, y));
  AssertTrue('well right of it: not', FRich.CursorAtPoint(right + 40, y) <> crSizeNS);
end;

{ Every width door on a row a file wrote - Word's and WordPad's: the drag, SetColumnWidth, the
  ruler's door, AutoFitColumn, DistributeColumns, FitTableToWindow - reaches the saved file:
  loaded again in a fresh document every row has the model's edges, the row's \cellx say
  them and Word's preferred widths (\clwWidth with \clftsWidth3) agree; a row the door did not
  touch keeps its bytes. }
procedure TTyRichTableResizeTest.TestAWidthOfAFilesRowIsSaved;
const
  Files: array[0..1] of string = ('word-table-styled.rtf', 'wp-zh-table.rtf');
  Doors: array[0..6] of string = ('SetColumnWidth', 'the ruler', 'AutoFitColumn',
    'DistributeColumns', 'FitTableToWindow', 'a drag', 'SetColumnWidth on one selected row');
var
  fx, dk, first, r, c, rows, k, cut: Integer;
  bytes, before, saved, what, def: RawByteString;
  d: TTyRichDocument;
  st: TStringStream;
  model: array of TTyRichEdges;
  e: TTyRichEdges;
  ce: TTyRichColumnEdges;
  info: TTyRichTableInfo;
  changed: Boolean;
  b: TIntArray;

  function FirstTable(ADoc: TTyRichDocument): Integer;
  begin
    Result := 0;
    while (Result < ADoc.Text.ParaCount) and (ADoc.CellAt(Result) = nil) do Inc(Result);
  end;

  function Cell0(ARow, ACol: Integer): TTyRichPos;
  var
    f, l: Integer;
  begin
    AssertTrue('the cell', FRich.Document.TableCellParas(first, ARow, ACol, f, l));
    Result := FRich.Document.Text.ParaStart(f);
  end;

  function EdgesIn(ADoc: TTyRichDocument; AFirst, ARow: Integer): TTyRichEdges;
  var
    f, l: Integer;
  begin
    AssertTrue('a row', ADoc.TableCellParas(AFirst, ARow, 0, f, l));
    ADoc.BeginRead;
    try
      Result := ADoc.CellAt(f).Row.CellEdges;
    finally
      ADoc.EndRead;
    end;
  end;

begin
  for fx := 0 to High(Files) do
    for dk := 0 to High(Doors) do
    begin
      what := Files[fx] + ', ' + Doors[dk];
      bytes := FixtureBytes(Files[fx]);
      LoadRtf(bytes);
      first := FirstTable(FRich.Document);
      AssertTrue(what + ': a table', FRich.Document.TableInfoAt(first, info));
      rows := info.RowCount;
      before := SaveRtf;
      FRich.SelStart := Cell0(1, 1) + 1;
      e := EdgesIn(FRich.Document, first, 1);
      case dk of
        0: FRich.SetColumnWidth(e[1] - e[0] + 600);
        1:
          begin
            AssertTrue(what + ': edges', FRich.CaretRowEdges(ce));
            FRich.MoveCaretRowEdge(ce[2].Index, ce[2].Offset - 300, False);
          end;
        2: FRich.AutoFitColumn;
        3: FRich.DistributeColumns;
        4: FRich.FitTableToWindow;
        5:
          begin
            FRich.UpdateView;
            b := Bands(RowY(1));
            Drag(b[2], RowY(1), -20, 0);
          end;
      else
        begin
          Sel(Cell0(1, 0), Cell0(1, 1) + 1);
          FRich.SetColumnWidth(e[0] - RowAt(1).Format.Row.LeftTwips + 500);
        end;
      end;
      changed := FRich.Document.UndoDepth > 0;
      if not changed then Continue;
      model := nil;
      SetLength(model, rows);
      for r := 0 to rows - 1 do model[r] := EdgesIn(FRich.Document, first, r);
      saved := SaveRtf;
      // loaded again, in a fresh document
      d := TTyRichDocument.Create;
      st := TStringStream.Create(saved);
      try
        TyRichLoadRtfFull(d, st);
        for r := 0 to rows - 1 do
        begin
          e := EdgesIn(d, FirstTable(d), r);
          AssertEquals(Format('%s: row %d, its cells', [what, r]), Length(model[r]), Length(e));
          for c := 0 to High(e) do
            AssertEquals(Format('%s: row %d, edge %d', [what, r, c]), model[r][c], e[c]);
        end;
      finally
        st.Free;
        d.Free;
      end;
      // the row's words: its \cellx, and Word's preferred widths where the file has them
      // (row 1's: the first definition after row 0's \row)
      k := Pos('\row', saved);
      cut := Pos('\trowd', Copy(saved, k, MaxInt)) + k - 1;
      def := Copy(saved, cut, Pos('\pard', Copy(saved, cut, MaxInt)));
      for c := 0 to High(model[1]) do
        AssertTrue(Format('%s: \cellx%d in row 1''s definition', [what, model[1][c]]),
          Pos('\cellx' + IntToStr(model[1][c]), def) > 0);
      if Pos('\clftsWidth3', def) > 0 then
        AssertTrue(what + ': Word''s preferred width of the second cell',
          Pos('\clwWidth' + IntToStr(model[1][1] - model[1][0]), def) > 0);
      // a door on one selected row: the other rows keep their bytes
      if dk = 6 then
        AssertTrue(what + ': row 0 as the file had it',
          Copy(saved, 1, Pos('\row', saved)) = Copy(before, 1, Pos('\row', before)));
    end;
end;

procedure TTyRichTableResizeTest.TestMinimumWidth;
var
  b: TIntArray;
  y, g1, g2, w: Integer;
  e: TTyRichEdges;
  lft: Integer;
begin
  MakeTable(2, 3);
  y := RowY(0);
  b := Bands(y);
  FRich.Press(b[1], y);
  FRich.MoveTo(b[1] - 200, y);
  g1 := FRich.GuideLine;
  FRich.MoveTo(b[1] - 400, y);
  g2 := FRich.GuideLine;
  AssertTrue('a guide', g1 >= 0);
  AssertEquals('the guide stops at the limit', g1, g2);
  AssertTrue('the guide right of the cell''s left edge', g1 > b[0]);
  FRich.Release(b[1] - 400, y);
  e := EdgesOf(0);
  lft := RowAt(0).Format.Row.LeftTwips;
  w := e[0] - lft;
  // its padding (108 twips a side, Word's default) and a character: half the default size
  AssertTrue(Format('the narrowest (%d twips)', [w]), (w >= 216 + 20) and (w <= 216 + 300));
  AssertTrue(Format('the narrowest is the padding and a character (%d twips)', [w]),
    Abs(w - (216 + Round(FRich.SelAttributes.Size * 2) * 5)) <= 15);
  AssertEquals('drawn where the guide stopped', g1, Bands(y)[1]);
  // the next cell too: the edge goes no further right than its least width
  b := Bands(y);
  Drag(b[1], y, 600, 0);
  e := EdgesOf(1);
  AssertTrue('the cell right of it kept its least', e[1] - e[0] >= 216 + 20);
end;

procedure TTyRichTableResizeTest.TestDoubleClickFitsTheColumn;
const
  Word = 'Pneumonoultramicroscopic';
var
  b: TIntArray;
  e0, e: TTyRichEdges;
  y: Integer;
  a, z: TRect;
begin
  MakeTable(3, 3);
  FRich.Document.Execute(TTyRichInsertText.Create(CellStart(1, 0), Word + ' '));
  FRich.Document.ClearUndo;
  FRich.UpdateView;
  a := FRich.PositionRect(CellStart(1, 0), False);
  z := FRich.PositionRect(CellStart(1, 0) + Length(Word) - 1, False);
  AssertTrue('the word is broken in the narrow cell', z.Top > a.Top);
  e0 := EdgesOf(0);
  y := RowY(0);
  b := Bands(y);
  FRich.Press(b[1], y, [ssDouble]);
  FRich.Release(b[1], y);
  AssertEquals('one step', 1, FRich.Document.UndoDepth);
  e := EdgesOf(2);
  AssertTrue('wider', e[0] > e0[0]);
  AssertEquals('every row', e[0], EdgesOf(0)[0]);
  AssertEquals('the next column keeps its width', e0[1] - e0[0], e[1] - e[0]);
  FRich.UpdateView;
  a := FRich.PositionRect(CellStart(1, 0), False);
  z := FRich.PositionRect(CellStart(1, 0) + Length(Word) - 1, False);
  AssertEquals('the word on one line', a.Top, z.Top);
  // AutoFitColumn: the same, from the caret (nothing more to do: no step)
  FRich.SelStart := CellStart(1, 0);
  FRich.AutoFitColumn;
  AssertEquals('fitted already', e[0], EdgesOf(0)[0]);
end;

{ The example's price table (examples/classic/richedit/utablesample.pas, AddPriceTable) built with the
  same builder calls, in a document of its own, then the double click on the edge right of
  the first column: every cell of that column is one line afterwards. AItems: the first
  column's five texts (header, three items, total). }
function TTyRichTableResizeTest.FitSampleColumn(const AItems: array of string; APPI,
  AZoom: Integer): string;
const
  Outline = 30;
  Shade = TColor($00F7EBDD);
var
  B: TTyRichBuilder;
  r, c, k, t, f, l, i: Integer;
  b2: TIntArray;
  y: Integer;
  a, z: TRect;
  cells: array[0..4, 0..3] of string;
  lines: string;
  w0: Integer;

  procedure Edge(ARow, ACol: Integer);
  var
    sides: TTyRowCellSides;
  begin
    sides := [];
    if ARow = 0 then Include(sides, rcsTop);
    if ARow = 4 then Include(sides, rcsBottom);
    if ACol = 0 then Include(sides, rcsLeft);
    if ACol = 3 then Include(sides, rcsRight);
    if sides <> [] then B.CellBorders(sides, rbsSingle, Outline);
  end;

begin
  { The real device: what a window measures with (the test device's advances are whole pixels
    of a fixed share of the height, so it agrees with itself whatever the fit leaves out). }
  FreeAndNil(FRich);
  GRealDevice := True;
  try
    FRich := TResizeRich.Create(nil);
  finally
    GRealDevice := False;
  end;
  FRich.Refusals := TStringList.Create;
  FRich.Controller := FCtl;
  FRich.OnEditRefused := @FRich.Refused;
  FRich.Font.PixelsPerInch := APPI;
  FRich.Zoom := AZoom;
  FRich.SetBounds(0, 0, 900, 500);
  for r := 0 to 4 do cells[r, 0] := AItems[r];
  cells[0, 1] := 'Count'; cells[0, 2] := 'Price'; cells[0, 3] := 'Amount';
  cells[1, 1] := '12';    cells[1, 2] := '1.50';  cells[1, 3] := '18.00';
  cells[2, 1] := '5';     cells[2, 2] := '2.00';  cells[2, 3] := '10.00';
  cells[3, 1] := '3';     cells[3, 2] := '8.50';  cells[3, 3] := '25.50';
  cells[4, 1] := '';      cells[4, 2] := '';      cells[4, 3] := '53.50';
  B := FRich.NewBuilder;
  try
    B.Font('', 16).Bold.Text('A price list').Reset;
    B.Paragraph.SpaceAfter(6).Text('The table below is centred.');
    B.Table([2400, 1300, 1500, 1800]).TableAlign(rraCenter);
    for r := 0 to 4 do
    begin
      if r = 4 then B.Row(480, True)
      else if r > 0 then B.Row;
      for c := 0 to 3 do
      begin
        B.Cell;
        Edge(r, c);
        if r = 0 then B.Shading(Shade).Bold;
        if r = 4 then B.CellVAlign(rcvCenter).Bold;
        if c > 0 then B.Align(paraRight);
        B.Text(cells[r, c]).Reset;
      end;
    end;
    B.EndTable;
    B.Paragraph.SpaceBefore(6).Text('after');
    FRich.SetContent(B);
  finally
    B.Free;
  end;
  FRich.UpdateView;
  // the table's first paragraph
  t := -1;
  for k := 0 to FRich.Document.Text.ParaCount - 1 do
    if FRich.Document.CellAt(k) <> nil then
    begin
      t := k;
      Break;
    end;
  AssertTrue('a table', t >= 0);
  // (the column starts 2400 twips wide and the fit narrows it: a fit a pixel too narrow is
  // what leaves the longest word wrapped)
  FRich.SelStart := FRich.Document.Text.ParaStart(t);
  y := (FRich.PositionRect(FRich.SelStart, False).Top + FRich.PositionRect(FRich.SelStart, False).Bottom) div 2;
  b2 := Bands(y);
  AssertTrue('the edges', Length(b2) >= 2);
  w0 := FRich.Document.CellAt(t).Row.CellEdges[0];
  FRich.Press(b2[1], y, [ssDouble]);
  FRich.Release(b2[1], y);
  FRich.UpdateView;
  AssertTrue(Format('the fit narrowed the column (%d to %d)', [w0,
    FRich.Document.CellAt(t).Row.CellEdges[0]]), FRich.Document.CellAt(t).Row.CellEdges[0] < w0);
  lines := '';
  for r := 0 to 4 do
  begin
    AssertTrue('the cell', FRich.Document.TableCellParas(t, r, 0, f, l));
    for i := f to l do
    begin
      a := FRich.PositionRect(FRich.Document.Text.ParaStart(i), False);
      z := FRich.PositionRect(FRich.Document.Text.ParaStart(i) +
        FRich.Document.Text.ParaLength(i) - 1, False);
      if a.Top <> z.Top then lines := lines + Format(' [%s]', [AItems[r]]);
    end;
  end;
  Result := lines;
end;

procedure TTyRichTableResizeTest.TestTheSamplesFirstColumnFitsOnOneLine;
const
  Ppis: array[0..6] of Integer = (96, 110, 120, 144, 168, 192, 96);
  Zooms: array[0..6] of Integer = (100, 110, 125, 150, 175, 200, 80);
var
  i, j: Integer;
  bad, r: string;
begin
  bad := '';
  for i := 0 to High(Ppis) do
    for j := 0 to High(Zooms) do
    begin
      r := FitSampleColumn(['Item', 'Pencil', 'Eraser', 'Notebook', 'Total'], Ppis[i], Zooms[j]);
      if r <> '' then bad := bad + Format(' %d/%d:%s', [Ppis[i], Zooms[j], r]);
      r := FitSampleColumn([#$E5#$93#$81#$E5#$90#$8D, #$E9#$93#$85#$E7#$AC#$94,
        #$E6#$A9#$A1#$E7#$9A#$AE, #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC,
        #$E5#$90#$88#$E8#$AE#$A1], Ppis[i], Zooms[j]);
      if r <> '' then bad := bad + Format(' CJK %d/%d:%s', [Ppis[i], Zooms[j], r]);
    end;
  AssertEquals('wrapping after the fit', '', bad);
end;

{ A table of AItems.Length rows and two columns, the first 2400 twips wide, the cells of the first
  column AItems (a '|' starts a paragraph in the cell; a line break is #11), the second 'x'; the
  real device, at APPI and AZoom. The first column's edge double clicked in the state AState
  (0: the caret in the first cell; 1: the first cell selected; 2: the first two cells selected).
  Answers '' or what wrapped: every cell paragraph must stand on as many lines as it has line
  breaks plus one - except a cell of AItems that begins with '!' (its text is too long for the
  text's width: it may wrap, and the others must not). AEdge0 is the first row's first edge
  after the fit. }
function TTyRichTableResizeTest.FitLongestLine(const AItems: array of string; APPI, AZoom: Integer;
  AState: Integer; out AEdge0: Integer): string;
var
  B: TTyRichBuilder;
  r, k, t, f, l, i, j, n, expect, tops: Integer;
  parts: TStringList;
  s: string;
  b2: TIntArray;
  y: Integer;
  a: TRect;
  seen: array of Integer;
  found, indented: Boolean;
  al: TTyParaAlign;
begin
  FreeAndNil(FRich);
  GRealDevice := True;
  try
    FRich := TResizeRich.Create(nil);
  finally
    GRealDevice := False;
  end;
  FRich.Refusals := TStringList.Create;
  FRich.Controller := FCtl;
  FRich.OnEditRefused := @FRich.Refused;
  FRich.Font.PixelsPerInch := APPI;
  FRich.WrapMode := rwmWindow;
  FRich.Zoom := AZoom;
  FRich.SetBounds(0, 0, 1400, 500);
  parts := TStringList.Create;
  B := FRich.NewBuilder;
  try
    B.Text('before');
    B.Table([2400, 1500]);
    for r := 0 to High(AItems) do
    begin
      if r > 0 then B.Row;
      B.Cell;
      s := AItems[r];
      indented := False;
      al := paraLeft;
      while (s <> '') and (s[1] in ['!', '>', '^', '}', '=']) do
      begin
        case s[1] of
          '>': indented := True;
          '^': al := paraCenter;
          '}': al := paraRight;
          '=': al := paraJustify;
        end;
        Delete(s, 1, 1);
      end;
      parts.Delimiter := '|';
      parts.StrictDelimiter := True;
      parts.DelimitedText := s;
      if parts.Count = 0 then parts.Add('');
      for k := 0 to parts.Count - 1 do
      begin
        if k > 0 then B.Paragraph;
        if indented then B.Indent(18, 0, 9);
        if al <> paraLeft then B.Align(al);
        B.Text(parts[k]);
      end;
      B.Cell.Text('x');
    end;
    B.EndTable;
    B.Paragraph.Text('after');
    FRich.SetContent(B);
  finally
    B.Free;
    parts.Free;
  end;
  FRich.UpdateView;
  t := -1;
  for k := 0 to FRich.Document.Text.ParaCount - 1 do
    if FRich.Document.CellAt(k) <> nil then
    begin
      t := k;
      Break;
    end;
  AssertTrue('a table', t >= 0);
  FRich.Document.TableCellParas(t, 0, 0, f, l);
  case AState of
    0: FRich.SelStart := FRich.Document.Text.ParaStart(f);
    1:
      begin
        FRich.SelStart := FRich.Document.Text.ParaStart(f);
        FRich.SelLength := FRich.Document.Text.ParaStart(l) + FRich.Document.Text.ParaLength(l) + 1 -
          FRich.SelStart;
      end;
    2:
      begin
        FRich.SelStart := FRich.Document.Text.ParaStart(f);
        FRich.Document.TableCellParas(t, 1, 0, f, l);
        FRich.SelLength := FRich.Document.Text.ParaStart(l) + FRich.Document.Text.ParaLength(l) + 1 -
          FRich.SelStart;
      end;
  end;
  FRich.UpdateView;
  FRich.Document.TableCellParas(t, 0, 0, f, l);
  a := FRich.PositionRect(FRich.Document.Text.ParaStart(f), False);
  y := (a.Top + a.Bottom) div 2;
  b2 := Bands(y);
  AssertTrue('the edges', Length(b2) >= 2);
  FRich.Press(b2[1], y);
  FRich.Release(b2[1], y);
  FRich.Press(b2[1], y, [ssDouble]);
  FRich.Release(b2[1], y);
  FRich.UpdateView;
  FRich.Document.TableCellParas(t, 0, 0, f, l);
  AEdge0 := FRich.Document.CellAt(f).Row.CellEdges[0];
  Result := '';
  for r := 0 to High(AItems) do
  begin
    if (AItems[r] <> '') and (AItems[r][1] = '!') then Continue;
    if (AState > 0) and (r >= AState) then Continue;
    AssertTrue('the cell', FRich.Document.TableCellParas(t, r, 0, f, l));
    for i := f to l do
    begin
      n := FRich.Document.Text.ParaLength(i);
      expect := 1;
      for j := 0 to n - 1 do
        if FRich.Document.Text.GetText(FRich.Document.Text.ParaStart(i) + j, 1) = #11 then Inc(expect);
      seen := nil;
      for j := 0 to n - 1 do
      begin
        a := FRich.PositionRect(FRich.Document.Text.ParaStart(i) + j, False);
        found := False;
        for tops := 0 to High(seen) do
          if seen[tops] = a.Top then found := True;
        if not found then
        begin
          SetLength(seen, Length(seen) + 1);
          seen[High(seen)] := a.Top;
        end;
      end;
      if (n > 0) and (Length(seen) > expect) then
        Result := Result + Format(' [row %d para %d: %d lines for %d]', [r, i - f, Length(seen), expect]);
    end;
  end;
end;

procedure TTyRichTableResizeTest.TestAFittedColumnTakesItsCellsLongestLine;
const
  Ppis: array[0..3] of Integer = (96, 120, 144, 168);
  Zooms: array[0..2] of Integer = (100, 125, 175);
var
  i, j, e0: Integer;
  bad, r: string;
  cjk, en: array of string;
begin
  // several words per cell, two paragraphs in a cell (the longer one decides), a line break
  // inside a paragraph ends a line (the longer line decides)
  SetLength(en, 9);
  en[0] := 'Item';
  en[1] := 'The quick brown fox';
  en[2] := 'ab|jumps over the lazy dog';
  en[3] := 'one two' + #11 + 'three four five six';
  en[4] := 'Notebook';
  en[5] := 'Total';
  en[6] := '>indented text of a cell';
  en[7] := 'tab' + #9 + 'separated words';
  en[8] := '>' + 'two' + '|' + 'paragraphs in an indent';
  SetLength(cjk, 7);
  cjk[0] := #$E5#$93#$81#$E5#$90#$8D;
  cjk[1] := #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC#$E5#$92#$8C#$E9#$93#$85#$E7#$AC#$94;
  cjk[2] := #$E6#$A9#$A1#$E7#$9A#$AE + '|' + #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC#$E5#$92#$8C#$E6#$A9#$A1#$E7#$9A#$AE#$E5#$85#$A8#$E9#$83#$A8;
  cjk[3] := #$E5#$90#$88#$E8#$AE#$A1 + #11 + #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC#$E5#$92#$8C;
  cjk[4] := #$E6#$A9#$A1#$E7#$9A#$AE + ' ' + #$E7#$AC#$94 + ' ' + #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC;
  cjk[5] := #$E5#$90#$88#$E8#$AE#$A1;
  cjk[6] := '>' + #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC#$E5#$92#$8C#$E9#$93#$85#$E7#$AC#$94;
  bad := '';
  for i := 0 to High(Ppis) do
    for j := 0 to High(Zooms) do
    begin
      r := FitLongestLine(en, Ppis[i], Zooms[j], 0, e0);
      if r <> '' then bad := bad + Format(' EN %d/%d:%s', [Ppis[i], Zooms[j], r]);
      r := FitLongestLine(cjk, Ppis[i], Zooms[j], 0, e0);
      if r <> '' then bad := bad + Format(' CJK %d/%d:%s', [Ppis[i], Zooms[j], r]);
    end;
  AssertEquals('a cell wraps after the fit', '', bad);
  // a column of short words is narrower than its start
  FitLongestLine(['Item', 'Total'], 96, 100, 0, e0);
  AssertTrue(Format('narrowed (%d)', [e0]), e0 < 1200);
  // a text too long for the text's width wraps; the others stay on a line
  r := FitLongestLine(['Item', '!' + StringOfChar('w', 12) + ' ' + StringOfChar('v', 12) + ' ' +
    StringOfChar('u', 12) + ' ' + StringOfChar('t', 12) + ' ' + StringOfChar('s', 12) + ' ' +
    StringOfChar('r', 12) + ' ' + StringOfChar('q', 12) + ' ' + StringOfChar('p', 12) + ' ' +
    StringOfChar('o', 12) + ' ' + StringOfChar('n', 12) + ' ' + StringOfChar('m', 12) + ' ' +
    StringOfChar('l', 12), 'Total'], 96, 100, 0, e0);
  AssertEquals('the short cells stay on a line', '', r);
end;

{ The fit does not depend on the alignment: a column of centred, right-aligned or justified
  cells (one word, several words, Chinese and English, with and without an indent) is as wide
  as the same column left-aligned, and no cell of it wraps. }
procedure TTyRichTableResizeTest.TestTheFitIsTheSameWhateverTheAlignment;
const
  Marks: array[0..2] of string = ('^', '}', '=');
  Texts: array[0..8] of string = ('Item', 'The quick brown fox', 'ab|jumps over the lazy dog',
    'one two' + #11 + 'three four five six', 'indented words of a cell',
    #$E5#$93#$81#$E5#$90#$8D, #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC#$E5#$92#$8C#$E9#$93#$85#$E7#$AC#$94,
    #$E6#$A9#$A1 + ' ' + #$E7#$9A#$AE + ' ' + #$E7#$AC#$94#$E8#$AE#$B0#$E6#$9C#$AC, 'Total');
  Ppis: array[0..1] of Integer = (96, 144);
  Zooms: array[0..1] of Integer = (100, 175);
var
  m, i, p, z, k, eLeft, e: Integer;
  items, plain: array of string;
  r, bad: string;
begin
  bad := '';
  for p := 0 to High(Ppis) do
    for z := 0 to High(Zooms) do
      for i := 0 to 1 do
      begin
        // i = 1: every cell with an indent
        SetLength(plain, Length(Texts));
        for k := 0 to High(Texts) do
          if i = 1 then plain[k] := '>' + Texts[k] else plain[k] := Texts[k];
        r := FitLongestLine(plain, Ppis[p], Zooms[z], 0, eLeft);
        if r <> '' then bad := bad + Format(' left %d/%d/%d:%s', [Ppis[p], Zooms[z], i, r]);
        for m := 0 to High(Marks) do
        begin
          SetLength(items, Length(Texts));
          for k := 0 to High(Texts) do
            if i = 1 then items[k] := '>' + Marks[m] + Texts[k] else items[k] := Marks[m] + Texts[k];
          r := FitLongestLine(items, Ppis[p], Zooms[z], 0, e);
          if r <> '' then bad := bad + Format(' %s %d/%d/%d:%s', [Marks[m], Ppis[p], Zooms[z], i, r]);
          if e <> eLeft then bad := bad + Format(' %s %d/%d/%d: edge %d, left-aligned %d',
            [Marks[m], Ppis[p], Zooms[z], i, e, eLeft]);
        end;
      end;
  AssertEquals('the fit by alignment', '', bad);
end;

{ A fit measures the cells whose width it changes. Row 0 is a title in a cell of its own over
  the whole table (one wide cell 0 .. 6000 twips, or - AMerged - two cells merged across, as
  \clmgf / \clmrg store it), rows 1 and 2 have two cells (0 .. 2000 .. 4000). The edge at 2000 of
  row 1 is double clicked: the first column of rows 1 and 2 is as wide as its own longest cell,
  not as the title is long. }
procedure TTyRichTableResizeTest.TitleRowFit(AMerged: Boolean);
var
  rtf: string;
  t, f, l, r, i, y, e0, e1, e2: Integer;
  b2: TIntArray;
  a, z: TRect;
begin
  rtf := '{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}}\pard before\par ';
  if AMerged then
    rtf := rtf + '\trowd\trgaph108\clmgf\cellx2000\clmrg\cellx4000\cellx6000' +
      '\pard\intbl Quarterly sales of the northern region, 2026\cell \cell \cell \row '
  else
    rtf := rtf + '\trowd\trgaph108\cellx6000\pard\intbl Quarterly sales of the northern ' +
      'region, 2026\cell \row ';
  rtf := rtf + '\trowd\trgaph108\cellx2000\cellx4000\pard\intbl Item\cell Count\cell \row ' +
    '\trowd\trgaph108\cellx2000\cellx4000\pard\intbl Pencil\cell 12\cell \row \pard after\par}';
  FreeAndNil(FRich);
  GRealDevice := True;
  try
    FRich := TResizeRich.Create(nil);
  finally
    GRealDevice := False;
  end;
  FRich.Refusals := TStringList.Create;
  FRich.Controller := FCtl;
  FRich.OnEditRefused := @FRich.Refused;
  FRich.Font.PixelsPerInch := 96;
  FRich.WrapMode := rwmWindow;
  FRich.SetBounds(0, 0, 1400, 500);
  LoadRtf(rtf);
  t := -1;
  for i := 0 to FRich.Document.Text.ParaCount - 1 do
    if FRich.Document.CellAt(i) <> nil then
    begin
      t := i;
      Break;
    end;
  AssertTrue('a table', t >= 0);
  AssertTrue('row 1', FRich.Document.TableCellParas(t, 1, 0, f, l));
  a := FRich.PositionRect(FRich.Document.Text.ParaStart(f), False);
  y := (a.Top + a.Bottom) div 2;
  b2 := Bands(y);
  AssertTrue('the edges', Length(b2) >= 2);
  FRich.SelStart := 0;
  FRich.Press(b2[1], y);
  FRich.Release(b2[1], y);
  FRich.Press(b2[1], y, [ssDouble]);
  FRich.Release(b2[1], y);
  FRich.UpdateView;
  FRich.Document.TableCellParas(t, 1, 0, f, l);
  e1 := FRich.Document.CellAt(f).Row.CellEdges[0];
  FRich.Document.TableCellParas(t, 2, 0, f, l);
  e2 := FRich.Document.CellAt(f).Row.CellEdges[0];
  AssertTrue(Format('row 1: as wide as "Pencil" asks, not as the title (%d)', [e1]),
    (e1 > 500) and (e1 < 1300));
  AssertEquals('row 2 as row 1', e1, e2);
  for r := 1 to 2 do
  begin
    FRich.Document.TableCellParas(t, r, 0, f, l);
    a := FRich.PositionRect(FRich.Document.Text.ParaStart(f), False);
    z := FRich.PositionRect(FRich.Document.Text.ParaStart(f) + FRich.Document.Text.ParaLength(f) - 1, False);
    AssertEquals(Format('row %d on a line', [r]), a.Top, z.Top);
  end;
  if not AMerged then
  begin
    FRich.Document.TableCellParas(t, 0, 0, f, l);
    e0 := FRich.Document.CellAt(f).Row.CellEdges[0];
    AssertEquals('the title row keeps its wide cell', 6000, e0);
  end;
end;

procedure TTyRichTableResizeTest.TestAWideTitleRowDoesNotWidenAColumn;
begin
  TitleRowFit(False);
  TitleRowFit(True);
end;

{ An empty paragraph asks for nothing, with an indent or without. }
procedure TTyRichTableResizeTest.TestAnEmptyIndentedParagraphAsksForNothing;
var
  e0, e1: Integer;
begin
  FitLongestLine(['a', 'b'], 96, 100, 0, e0);
  FitLongestLine(['a', 'b', '>'], 96, 100, 0, e1);
  AssertEquals('the empty cell with an indent', e0, e1);
end;

{ The rows the fit measures are the rows that get the width: with the first two cells selected,
  the third row's long text neither widens the column nor is measured. }
procedure TTyRichTableResizeTest.TestTheFitMeasuresTheRowsItChanges;
var
  r: string;
  e0, e1: Integer;
begin
  r := FitLongestLine(['Item', 'Pencil', 'A much longer cell on a single line'], 96, 100, 2, e0);
  AssertEquals('the selected rows stand on a line', '', r);
  FitLongestLine(['Item', 'Pencil', 'A much longer cell on a single line'], 96, 100, 0, e1);
  AssertTrue(Format('every row measured: wider (%d, %d)', [e0, e1]), e1 > e0);
end;

{ ---- rows ---- }

procedure TTyRichTableResizeTest.TestRowEdgeSetsAtLeast;
var
  y0, y1, x: Integer;
  b: TIntArray;
begin
  MakeTable(3, 2);
  y0 := RowBottomY(1);
  AssertTrue('a row''s bottom', y0 > 0);
  b := Bands(RowY(1));
  x := b[0] + 30;
  AssertEquals('north-south', crSizeNS, FRich.CursorAtPoint(x, y0));
  Drag(x, y0, 0, 40);
  AssertEquals('one step', 1, FRich.Document.UndoDepth);
  AssertTrue(Format('at least (%d)', [RowAt(1).Format.Row.HeightTwips]),
    RowAt(1).Format.Row.HeightTwips > 0);
  AssertEquals('the others not', 0, RowAt(0).Format.Row.HeightTwips);
  FRich.UpdateView;
  y1 := RowBottomY(1);
  AssertTrue(Format('40 pixels taller (%d to %d)', [y0, y1]), Abs(y1 - (y0 + 40)) <= 1);
  // dragged above its content: as high as its content - and so is what is kept
  Drag(x, y1, 0, -200);
  FRich.UpdateView;
  AssertTrue(Format('its content''s height (%d, %d)', [y0, RowBottomY(1)]),
    Abs(RowBottomY(1) - y0) <= 1);
  AssertTrue(Format('kept: no lower than its content (%d twips for %d pixels)',
    [RowAt(1).Format.Row.HeightTwips, y0 - (RowBottomY(0))]),
    RowAt(1).Format.Row.HeightTwips >= (y0 - RowBottomY(0)) * 15 - 30);
  // with rows selected: all of them
  Sel(CellStart(0, 0), CellEnd(2, 1));
  y0 := RowBottomY(2);
  Drag(x, y0, 0, 20);
  AssertTrue('row 0 too', RowAt(0).Format.Row.HeightTwips > 0);
  AssertEquals('one height for all', RowAt(0).Format.Row.HeightTwips, RowAt(2).Format.Row.HeightTwips);
end;

{ #292, as Word (measured at 96 PPI): the band that sizes a row is the line under it, as thick
  as it is drawn, and 3 pixels at 96 PPI below it - nothing above the line, where the row's last
  line of text is (a press on a letter's descender placed the caret there no more, it sized the
  row). A table of one-line cells, at 96 and 168 PPI, with a thin line between the rows (drawn by
  the lower row, below its top) and a thick one (the upper row's bottom, wider, drawn inside the
  upper row): every pixel row of the text line above the line is text - the text cursor, a press
  places the caret; every pixel of the line and of the band below it sizes the row - the cursor,
  a press begins the drag; the first pixel past the band is text again. A drag begun at the
  band's last pixel moves the line by as much as the pointer moved. }
procedure TTyRichTableResizeTest.TestTheRowBandIsItsLineAndJustBelowIt;

  { Three rows of two one-line cells. ATop: every cell's top line (twips, 0 none); AB0, AB1:
    the bottom lines of cell 0 and cell 1 (the line under row 1 is the test's). AAfter twips
    of space between the paragraph before the table and the table, and after the table. }
  function Table(ATop, AB0, AB1, AAfter: Integer): string;

    function RowRtf(ATopTw, ABot0, ABot1: Integer; const A, B: string): string;
    var
      c, bt: Integer;
    begin
      Result := '\trowd\trgaph108';
      for c := 0 to 1 do
      begin
        if c = 0 then bt := ABot0 else bt := ABot1;
        if ATopTw > 0 then Result := Result + Format('\clbrdrt\brdrs\brdrw%d', [ATopTw]);
        if bt > 0 then Result := Result + Format('\clbrdrb\brdrs\brdrw%d', [bt]);
        if ATopTw > 0 then Result := Result + '\clbrdrl\brdrs\brdrw10\clbrdrr\brdrs\brdrw10';
        Result := Result + Format('\cellx%d', [2400 * (c + 1)]);
      end;
      Result := Result + '\pard\intbl ' + A + '\cell ' + B + '\cell\row ';
    end;

  begin
    Result := Format('{\rtf1\ansi{\fonttbl{\f0 Arial;}}\pard\sa%d before\par ', [AAfter]) +
      RowRtf(ATop, ATop, ATop, 'ab', 'cd') + RowRtf(ATop, AB0, AB1, 'gy', 'jp') +
      RowRtf(ATop, ATop, ATop, 'qg', 'yj') + Format('\pard\sb%d after\par}', [AAfter]);
  end;

begin
  // the line's thickness, the screen's PPI (the line under row 1: row 0's top is the columns' zone)
  CheckRowBand('96 ppi, a thin line', Table(10, 10, 10, 0), 96, 100, 0, 0, 1);
  CheckRowBand('168 ppi, a thin line', Table(10, 10, 10, 0), 168, 100, 0, 0, 1);
  CheckRowBand('96 ppi, a thick line', Table(10, 30, 30, 0), 96, 100, 0, 0, 2);
  CheckRowBand('168 ppi, a thick line', Table(10, 30, 30, 0), 168, 100, 0, 0, 2);
  // no lines: the band is the 3 pixels below the row's bottom
  CheckRowBand('96 ppi, no lines', Table(0, 0, 0, 0), 96, 100, 0, 0, 0);
  CheckRowBand('168 ppi, no lines', Table(0, 0, 0, 0), 168, 100, 0, 0, 0);
  // the editor's zoom: the line drawn thicker, the band below the same 3 screen pixels
  CheckRowBand('96 ppi, zoom 175, a thin line', Table(10, 10, 10, 0), 96, 175, 0, 0, 1);
  CheckRowBand('96 ppi, zoom 175, a thick line', Table(10, 30, 30, 0), 96, 175, 0, 0, 2);
  // the view scrolled: the rows are not where they stand unscrolled
  CheckRowBand('96 ppi, scrolled', Table(10, 10, 10, 9000), 96, 100, 1, 0, 1);
  CheckRowBand('168 ppi, scrolled, thick', Table(10, 30, 30, 9000), 168, 100, 1, 0, 2);
  // one row, two lines: thin under its first cell, thick under its second - each x its own
  CheckRowBand('96 ppi, thin under cell 0', Table(10, 10, 30, 0), 96, 100, 0, 0, 1);
  CheckRowBand('96 ppi, thick under cell 1', Table(10, 10, 30, 0), 96, 100, 0, 1, 2);
  CheckRowBand('168 ppi, thin under cell 0', Table(10, 10, 30, 0), 168, 100, 0, 0, 1);
  CheckRowBand('168 ppi, thick under cell 1', Table(10, 10, 30, 0), 168, 100, 0, 1, 2);
end;

{ The checks of TestTheRowBandIsItsLineAndJustBelowIt for the line under row 1, at a point of
  cell ACol right of its text: ARtf loaded at APPI, AZoom, the view scrolled (AScroll <> 0) so
  that row 1, below the view unscrolled, stands in its upper third; ALine
  what the line is: 0 none, 1 one pixel, 2 two pixels or more. }
procedure TTyRichTableResizeTest.CheckRowBand(const AWhat: string; const ARtf: RawByteString;
  APPI, AZoom, AScroll, ACol, ALine: Integer);
var
  x, y, lo, hi, below, lo2, hi2, d, hi0, ppi: Integer;
  tr: TRect;
  msg: string;

  // the line under row ARow at x, as painted: its first and past-last pixel rows
  procedure FindLine(ARow: Integer; out ALo, AHi: Integer);
  var
    bmp: TBGRABitmap;
    ground: TBGRAPixel;
    yy, from: Integer;

    function Differs(P: TBGRAPixel): Boolean;
    begin
      Result := (Abs(P.red - ground.red) + Abs(P.green - ground.green) + Abs(P.blue - ground.blue)) > 24;
    end;

  begin
    if ALine = 0 then
    begin
      // no line: the row's bottom, where the next row's text starts (no padding above it)
      ALo := FRich.PositionRect(CellStart(ARow + 1, ACol), False).Top;
      AHi := ALo;
      Exit;
    end;
    from := FRich.PositionRect(CellStart(ARow, ACol), False).Top + 1;
    bmp := TBGRABitmap.Create(FRich.Width, FRich.Height, BGRA(255, 0, 255));
    try
      FRich.PaintInto(bmp);
      ground := bmp.GetPixel(x, from);
      ALo := -1;
      AHi := -1;
      for yy := from to bmp.Height - 1 do
        if Differs(bmp.GetPixel(x, yy)) then
        begin
          if ALo < 0 then ALo := yy;
        end
        else if ALo >= 0 then
        begin
          AHi := yy;
          Break;
        end;
    finally
      bmp.Free;
    end;
    AssertTrue(msg + ': the line is painted', (ALo > from) and (AHi > ALo));
  end;

begin
  ppi := APPI;
  msg := AWhat;
  FRich.Zoom := 100;
  FRich.Font.PixelsPerInch := ppi;
  FRich.SetBounds(0, 0, 700 * ppi div 96, 400 * ppi div 96);
  LoadRtf(ARtf);
  FRich.Zoom := AZoom;
  FRich.UpdateView;
  if AScroll > 0 then
  begin
    // row 1 from below the view's bottom up to its upper third
    y := FRich.PositionRect(CellStart(1, ACol), False).Top;
    AssertTrue(Format('%s: below the view unscrolled (%d)', [msg, y]), y > FRich.Height);
    FRich.ScrollY := y - FRich.Height div 3;
    FRich.UpdateView;
    AssertTrue(msg + ': scrolled', FRich.ScrollY > 0);
  end;
  // row 1's text line, and a point of its cell right of the text (no column's edge near)
  tr := FRich.PositionRect(CellStart(1, ACol), False);
  AssertTrue(Format('%s: row 1 in view (%d)', [msg, tr.Top]), (tr.Top > 0) and (tr.Bottom < FRich.Height - 40));
  x := tr.Left + MulDiv(60 * ppi div 96, AZoom, 100);
  FindLine(1, lo, hi);
  msg := Format('%s (drawn %d..%d, text %d..%d, x %d)', [msg, lo, hi - 1, tr.Top, tr.Bottom - 1, x]);
  case ALine of
    0: AssertEquals(msg + ': no line', 0, hi - lo);
    1: AssertEquals(msg + ': thin', 1, hi - lo);
  else
    AssertTrue(msg + ': thick', hi - lo >= 2);
  end;
  below := Max(1, MulDiv(3, ppi, 96));
  { the text line above the line: text, to the cursor and the press - from where the band of
    the line above it ends (its top pixels lie under that band: a cell has no padding above
    its text, and the ink of a letter starts lower) }
  FindLine(0, y, hi0);
  AssertTrue(msg + ': the line above', hi0 <= tr.Top + 1);
  for y := Max(tr.Top, hi0 + below) to lo - 1 do
    begin
      AssertEquals(Format('%s: %d, above the line: the text cursor', [msg, y]), Ord(crIBeam),
        Ord(FRich.CursorAtPoint(x, y)));
      FRich.Press(x, y);
      AssertFalse(Format('%s: %d, above the line: no drag', [msg, y]), FRich.EdgeDragging);
      FRich.Release(x, y);
      AssertEquals(Format('%s: %d: a caret', [msg, y]), 0, FRich.SelLength);
      AssertTrue(Format('%s: %d: in the cell above', [msg, y]),
        (FRich.SelStart >= CellStart(1, ACol)) and (FRich.SelStart < CellEnd(1, ACol)));
  end;
  // the line and the band below it: the row's
  for y := lo to hi + below - 1 do
  begin
    AssertEquals(Format('%s: %d: the row''s cursor', [msg, y]), Ord(crSizeNS),
      Ord(FRich.CursorAtPoint(x, y)));
    FRich.Press(x, y);
    AssertTrue(Format('%s: %d: a press begins the drag', [msg, y]), FRich.EdgeDragging);
    FRich.Release(x, y);
  end;
  AssertEquals(msg + ': nothing changed', 0, FRich.Document.UndoDepth);
  AssertEquals(Format('%s: %d, past the band: text again', [msg, hi + below]), Ord(crIBeam),
    Ord(FRich.CursorAtPoint(x, hi + below)));
  // a drag from the band's last pixel: the line follows the pointer's movement
  d := 20 * ppi div 96;
  Drag(x, hi + below - 1, 0, d);
  AssertEquals(msg + ': one step', 1, FRich.Document.UndoDepth);
  FRich.UpdateView;
  FindLine(1, lo2, hi2);
  AssertTrue(Format('%s: the line moved by %d (%d to %d)', [msg, d, lo, lo2]),
    Abs(lo2 - (lo + d)) <= 1);
end;

procedure TTyRichTableResizeTest.TestEscAndNoMoveChangeNothing;
var
  b: TIntArray;
  y: Integer;
  before: RawByteString;
begin
  MakeTable(2, 2);
  before := SaveRtf;
  y := RowY(0);
  b := Bands(y);
  FRich.Press(b[1], y);
  FRich.MoveTo(b[1] + 40, y);
  AssertTrue('dragging', FRich.EdgeDragging);
  AssertTrue('the guide shows', FRich.GuideLine >= 0);
  FRich.Key(VK_ESCAPE);
  AssertFalse('Esc ends it', FRich.EdgeDragging);
  AssertEquals('the guide goes', -1, FRich.GuideLine);
  FRich.Release(b[1] + 40, y);
  AssertEquals('nothing on the history', 0, FRich.Document.UndoDepth);
  // a release where it was pressed
  FRich.Press(b[1], y);
  FRich.MoveTo(b[1] + 10, y);
  FRich.MoveTo(b[1], y);
  FRich.Release(b[1], y);
  AssertEquals('no move: nothing', 0, FRich.Document.UndoDepth);
  AssertTrue('the document as it was', before = SaveRtf);
  // a row's bottom: the same
  y := RowBottomY(0);
  FRich.Press(b[0] + 30, y);
  FRich.MoveTo(b[0] + 30, y + 30);
  FRich.Key(VK_ESCAPE);
  FRich.Release(b[0] + 30, y + 30);
  AssertEquals('a row: nothing', 0, FRich.Document.UndoDepth);
  AssertEquals('no row guide', False, FRich.EdgeDragging);
end;

{ Word's table of merged cells (word-table-styled.rtf, its second table): rows of 3 and 4
  cells; 2081 is an edge of three of its rows, 4157 of all four. }
procedure TTyRichTableResizeTest.TestIrregularRowsMoveBySharedEdges;
var
  d: TTyRichDocument;
  k, i, y, first4: Integer;
  paras: array of Integer;
  before, e: TTyRichEdges;
  b: TIntArray;
  t: TTyRichTable;
  edges0: array of TTyRichEdges;
  r: TRect;

  function Has(const AE: TTyRichEdges; AV: Integer): Boolean;
  var
    j: Integer;
  begin
    Result := False;
    for j := 0 to High(AE) do
      if Abs(AE[j] - AV) <= 15 then Result := True;
  end;

  function RowEdges(AIndex: Integer): TTyRichEdges;
  begin
    Result := d.CellAt(paras[AIndex]).Row.CellEdges;
  end;

begin
  FRich.SetBounds(0, 0, 900, 900);
  LoadRtf(FixtureBytes('word-table-styled.rtf'));
  d := FRich.Document;
  // the second table's rows (their first paragraphs, in order), and its first 4-cell row
  t := nil;
  paras := nil;
  first4 := -1;
  for k := 0 to d.Text.ParaCount - 1 do
    if d.CellAt(k) <> nil then
    begin
      if t = nil then t := d.CellAt(k).Table;
      if d.CellAt(k).Table = t then Continue;
      if (Length(paras) = 0) or (d.CellAt(paras[High(paras)]).Row <> d.CellAt(k).Row) then
      begin
        SetLength(paras, Length(paras) + 1);
        paras[High(paras)] := k;
        if (first4 < 0) and (d.CellAt(k).Row.CellCount = 4) then first4 := High(paras);
      end;
    end;
  AssertTrue('the merged table', (Length(paras) >= 4) and (first4 >= 0));
  SetLength(edges0, Length(paras));
  for i := 0 to High(paras) do edges0[i] := RowEdges(i);
  AssertFalse('its first row has no edge at 2081', Has(edges0[0], 2081));
  AssertTrue('the 4-cell row has', Has(edges0[first4], 2081));
  // the edge at 2081, in the first 4-cell row
  r := FRich.PositionRect(d.Text.ParaStart(paras[first4]), False);
  y := (r.Top + r.Bottom) div 2;
  b := Bands(y);
  AssertTrue('its edges', Length(b) >= 4);
  Drag(b[1], y, 20, 0);
  AssertEquals('one step', 1, d.UndoDepth);
  for i := 0 to High(paras) do
  begin
    e := RowEdges(i);
    if Has(edges0[i], 2081) then
      AssertTrue(Format('row %d: 2081 moved (%d)', [i, e[0]]), Abs(e[0] - (edges0[i][0] + 300)) <= 15)
    else
      AssertTrue(Format('row %d: no edge there, untouched', [i]), (e[0] = edges0[i][0]) and
        (Length(e) = Length(edges0[i])) and (e[High(e)] = edges0[i][High(e)]));
    // the next edge of every row stays where it was
    if Has(edges0[i], 4157) then AssertTrue(Format('row %d: 4157 stays', [i]), Has(e, 4157));
  end;
  // 4157: every row has it
  FRich.UpdateView;
  r := FRich.PositionRect(d.Text.ParaStart(paras[first4]), False);
  y := (r.Top + r.Bottom) div 2;
  b := Bands(y);
  Drag(b[2], y, -10, 0);
  for i := 0 to High(paras) do
  begin
    e := RowEdges(i);
    AssertFalse(Format('row %d: 4157 moved', [i]), Has(e, 4157));
    AssertTrue(Format('row %d: to about 4007', [i]), Has(e, 4007));
  end;
  // the first table (another table) untouched
  k := 0;
  while d.CellAt(k) = nil do Inc(k);
  before := d.CellAt(k).Row.CellEdges;
  AssertTrue('the other table', (Length(before) = 3) and (before[0] = 1645));
end;

procedure TTyRichTableResizeTest.TestOneUndoStepAndBytesBack;
var
  file0, after: RawByteString;
  b: TIntArray;
  y: Integer;
  d: TTyRichDocument;
begin
  FRich.SetBounds(0, 0, 900, 900);
  LoadRtf(FixtureBytes('word-table-styled.rtf'));
  d := FRich.Document;
  file0 := SaveRtf;
  AssertTrue('the file as read', file0 = FixtureBytes('word-table-styled.rtf'));
  FRich.SelStart := d.Text.ParaStart(d.Text.ParaOfPos(0));
  y := RowY(0);
  b := Bands(y);
  Drag(b[1], y, 15, 0);
  Drag(b[0] + 40, RowBottomY(0), 0, 20);
  AssertEquals('two steps', 2, d.UndoDepth);
  after := SaveRtf;
  AssertFalse('changed', after = file0);
  FRich.Undo;
  FRich.Undo;
  AssertTrue('the file''s bytes back', SaveRtf = file0);
  FRich.Redo;
  FRich.Redo;
  AssertTrue('the change again', SaveRtf = after);
end;

procedure TTyRichTableResizeTest.TestTheRulerShowsAndDragsColumnEdges;
var
  form: TForm;
  ruler: TResizeRuler;
  b: TIntArray;
  p: TPoint;
  e0, e: TTyRichEdges;
  i, y, off: Integer;
begin
  form := TForm.CreateNew(nil);
  ruler := TResizeRuler.Create(nil);
  try
    FRich.Parent := form;
    FRich.SetBounds(20, 40, 700, 400);
    ruler.Controller := FCtl;
    ruler.Font.PixelsPerInch := 96;
    ruler.AutoSize := False;
    ruler.Parent := form;
    ruler.SetBounds(0, 0, 740, 40);
    ruler.MeasureUnit := ruCentimeters;
    MakeTable(3, 3);
    FRich.SelStart := CellStart(1, 1);
    ruler.RichEdit := FRich;
    ruler.CheckView;
    AssertEquals('the edges of the caret''s row', 4, Length(ruler.Edges));
    off := ruler.EditOffsetNow;
    y := RowY(1);
    b := Bands(y);
    { each marker over its edge, to the pixel - the table's left edge at the margin has only
      the right half of its band (the row's zone takes the left half): its middle is a pixel
      or two right of the line }
    for i := 0 to 3 do
      if i = 0 then
        AssertTrue(Format('edge %d at %d, the text''s at %d', [i, ruler.EdgeMid(i).X - off, b[i]]),
          (b[i] - (ruler.EdgeMid(i).X - off) >= -1) and (b[i] - (ruler.EdgeMid(i).X - off) <= 3))
      else
        AssertTrue(Format('edge %d at %d, the text''s at %d', [i, ruler.EdgeMid(i).X - off, b[i]]),
          Abs(ruler.EdgeMid(i).X - off - b[i]) <= 1);
    // a drag of the second edge: the rows' first cells wider, one step
    e0 := EdgesOf(0);
    p := ruler.EdgeMid(1);
    ruler.Press(p.X, p.Y);
    ruler.MoveTo(p.X + 20, p.Y);
    AssertTrue('the guide through the text', FRich.GuideLine >= 0);
    ruler.MoveTo(p.X + 40, p.Y);
    ruler.Release(p.X + 40, p.Y);
    AssertEquals('one step', 1, FRich.Document.UndoDepth);
    AssertEquals('no guide after', -1, FRich.GuideLine);
    e := EdgesOf(0);
    // (40 pixels, 600 twips, snapped to the nearest quarter centimetre)
    AssertTrue(Format('moved (%d to %d)', [e0[0], e[0]]), Abs(e[0] - e0[0] - 600) <= 80);
    AssertEquals('every row', e[0], EdgesOf(2)[0]);
    AssertEquals('the table''s width', e0[2], e[2]);
    // the markers follow
    ruler.CheckView;
    FRich.UpdateView;
    b := Bands(y);
    AssertTrue('the marker where the edge is now', Abs(ruler.EdgeMid(1).X - off - b[1]) <= 1);
    // Esc: nothing
    p := ruler.EdgeMid(2);
    ruler.Press(p.X, p.Y);
    ruler.MoveTo(p.X + 30, p.Y);
    ruler.CancelMarkerDrag;
    ruler.Release(p.X + 30, p.Y);
    AssertEquals('Esc: no step', 1, FRich.Document.UndoDepth);
    // outside a table: no edges
    FRich.SelStart := 1;
    ruler.CheckView;
    AssertEquals('none outside a table', 0, Length(ruler.Edges));
  finally
    ruler.Free;
    FRich.Parent := nil;
    form.Free;
  end;
end;

procedure TTyRichTableResizeTest.TestAMoveDrawsOnlyTheGuide;
var
  b: TIntArray;
  y, i, misses, g, steps: Integer;
  before: RawByteString;
begin
  MakeTable(5, 3);
  y := RowY(2);
  b := Bands(y);
  before := SaveRtf;
  FRich.Press(b[1], y);
  misses := FRich.Layouter.CacheMisses;
  steps := FRich.Document.UndoDepth;
  g := FRich.GuideLine;
  for i := 1 to 30 do
  begin
    FRich.MoveTo(b[1] + i, y);
    AssertEquals(Format('move %d: the guide follows', [i]), g + i, FRich.GuideLine);
  end;
  AssertEquals('nothing laid out while it moves', misses, FRich.Layouter.CacheMisses);
  AssertTrue('nothing changed while it moves', before = SaveRtf);
  AssertEquals('no step', steps, FRich.Document.UndoDepth);
  FRich.Release(b[1] + 30, y);
  AssertEquals('one step at the release', steps + 1, FRich.Document.UndoDepth);
  // a row's bottom: the same
  y := RowBottomY(1);
  FRich.Press(b[0] + 30, y);
  misses := FRich.Layouter.CacheMisses;
  // (the guide on the line, wherever in the band the press was: it moves as the pointer does)
  g := FRich.GuideRow;
  // (the band: the one-pixel line and 3 pixels at 96 PPI below it)
  AssertTrue(Format('the guide on the line, at or above the press (%d, %d)', [g, y]),
    (g <= y) and (y - g < 1 + Max(1, MulDiv(3, FRich.Font.PixelsPerInch, 96))));
  for i := 1 to 20 do
  begin
    FRich.MoveTo(b[0] + 30, y + i);
    AssertEquals(Format('row move %d: the guide follows', [i]), g + i, FRich.GuideRow);
  end;
  AssertEquals('a row: nothing laid out while it moves', misses, FRich.Layouter.CacheMisses);
  FRich.Release(b[0] + 30, y + 20);
  AssertEquals('one step more', steps + 2, FRich.Document.UndoDepth);
end;

procedure TTyRichTableResizeTest.TestTheUserDoors;
var
  e0, e: TTyRichEdges;
  r: Integer;
  w: Integer;
begin
  MakeTable(3, 3);
  FRich.SelStart := CellStart(1, 1);
  AssertTrue('columns may change', FRich.CanResizeColumns);
  AssertTrue('rows may change', FRich.CanResizeRows);
  e0 := EdgesOf(0);
  // the caret's column 2000 twips wide, the rest shifting
  AssertTrue('a width', FRich.SetColumnWidth(2000));
  for r := 0 to 2 do
  begin
    e := EdgesOf(r);
    AssertEquals(Format('row %d: its width', [r]), 2000, e[1] - e[0]);
    AssertEquals(Format('row %d: the last keeps its', [r]), e0[2] - e0[1], e[2] - e[1]);
  end;
  AssertEquals('one step', 1, FRich.Document.UndoDepth);
  // each row's cells alike
  AssertTrue('distributed', FRich.DistributeColumns);
  e := EdgesOf(1);
  w := e[2] - RowAt(1).Format.Row.LeftTwips;
  AssertTrue('alike', (Abs((e[0] - RowAt(1).Format.Row.LeftTwips) - w div 3) <= 1) and
    (Abs((e[1] - e[0]) - w div 3) <= 1));
  // the text's width
  AssertTrue('fitted', FRich.FitTableToWindow);
  e := EdgesOf(0);
  AssertTrue(Format('as wide as the text (%d)', [e[2] - RowAt(0).Format.Row.LeftTwips]),
    e[2] - RowAt(0).Format.Row.LeftTwips > 4320);
  // heights
  AssertTrue('a height', FRich.SetRowHeight(600, False));
  AssertEquals('at least', 600, RowAt(1).Format.Row.HeightTwips);
  AssertEquals('only the caret''s row', 0, RowAt(0).Format.Row.HeightTwips);
  AssertTrue('exactly', FRich.SetRowHeight(400, True));
  AssertEquals('exactly', -400, RowAt(1).Format.Row.HeightTwips);
  AssertTrue('rows alike', FRich.DistributeRows);
  AssertEquals('alike', RowAt(0).Format.Row.HeightTwips, RowAt(2).Format.Row.HeightTwips);
  AssertTrue('a height to them', RowAt(0).Format.Row.HeightTwips > 0);
  // read-only: nothing, told nothing
  FRich.ReadOnly := True;
  AssertFalse('read-only: not offered', FRich.CanResizeColumns);
  FRich.Refusals.Clear;
  AssertFalse('read-only: nothing', FRich.SetColumnWidth(3000));
  AssertEquals('read-only: told nothing', 0, FRich.Refusals.Count);
  // read-only: no edge to drag
  AssertEquals('read-only: no edge to drag', 0, Length(Bands(RowY(0))));
  FRich.ReadOnly := False;
  // outside a table: refused, told once
  FRich.SelStart := 1;
  FRich.Refusals.Clear;
  AssertFalse('outside', FRich.SetColumnWidth(3000));
  AssertEquals('told once', 1, FRich.Refusals.Count);
  AssertFalse('not offered outside', FRich.CanResizeColumns);
end;

procedure TTyRichTableResizeTest.TestANestedRowAndAPartOfALongFileAreRefused;
const
  Nested = '{\rtf1 \trowd\cellx1000\cellx2000\pard\intbl a\cell \pard\intbl\itap2 x' +
    '\nestcell{\*\nesttableprops\trowd\cellx500\nestrow}{\nonesttables\par}\pard\intbl\cell' +
    '\row\pard b\par}';
var
  s: string;
  i, k, y: Integer;
  st: TStringStream;
  e: TTyRichColumnEdges;
  r: TRect;
begin
  LoadRtf(Nested);
  FRich.SelStart := 0;
  AssertFalse('a nested row: not offered', FRich.CanResizeColumns);
  FRich.Refusals.Clear;
  AssertFalse('a nested row: refused', FRich.SetColumnWidth(3000));
  AssertEquals('told once', 1, FRich.Refusals.Count);
  AssertEquals('why', rsRichEditRefusedResizeNested, FRich.Refusals[0]);
  r := FRich.PositionRect(0, False);
  y := (r.Top + r.Bottom) div 2;
  AssertEquals('no edge to drag in it', 0, Length(Bands(y)));
  // a table of more than a megabyte: the reader gives it in parts
  s := '{\rtf1\ansi{\fonttbl{\f0 Arial;}}' + LineEnding;
  for i := 0 to 14999 do
    s := s + Format('\trowd\cellx3000\cellx6000\pard\intbl row %d of the long table, cell one\cell row %d cell two\cell\row', [i, i]) + LineEnding;
  s := s + '\pard after\par}';
  st := TStringStream.Create(s);
  try
    FRich.LoadFromStream(st);
  finally
    st.Free;
  end;
  FRich.FinishLoading;
  k := 2 * 7000;
  AssertTrue('a part', FRich.Document.TableAt(k).Cut);
  FRich.SelStart := FRich.Document.Text.ParaStart(k);
  FRich.UpdateView;
  FRich.Refusals.Clear;
  AssertFalse('a whole column of a part: refused', FRich.DistributeColumns);
  AssertEquals('told once', 1, FRich.Refusals.Count);
  AssertEquals('why', rsRichEditRefusedResizeNotWhole, FRich.Refusals[0]);
  // its own row's height: that row only, it may
  AssertTrue('a row of it', FRich.SetRowHeight(500, False));
  AssertTrue('the edges shown', FRich.CaretRowEdges(e));
end;

{ Rows whose edges differ by at most 15 twips share one; 16 apart they do not. }
procedure TTyRichTableResizeTest.TestEdgesWithin15TwipsAreOne;
const
  Rtf = '{\rtf1\ansi{\fonttbl{\f0 Arial;}}' +
    '\trowd\cellx1440\cellx2880\pard\intbl a\cell b\cell\row' +
    '\trowd\cellx1455\cellx2880\pard\intbl c\cell d\cell\row' +
    '\trowd\cellx1425\cellx2880\pard\intbl e\cell f\cell\row' +
    '\trowd\cellx1456\cellx2880\pard\intbl g\cell h\cell\row\pard after\par}';
var
  d: TTyRichDocument;
  y: Integer;
  b: TIntArray;
  r: TRect;

  function E0(APara: Integer): Integer;
  begin
    Result := d.CellAt(APara).Row.CellEdges[0];
  end;

begin
  LoadRtf(Rtf);
  d := FRich.Document;
  r := FRich.PositionRect(0, False);
  y := (r.Top + r.Bottom) div 2;
  b := Bands(y);
  Drag(b[1], y, 20, 0);
  AssertEquals('the row dragged', 1440 + 300, E0(0));
  AssertEquals('15 twips off: the same edge', 1455 + 300, E0(2));
  AssertEquals('15 twips off the other way', 1425 + 300, E0(4));
  AssertEquals('16 twips off: another edge, untouched', 1456, E0(6));
end;

{ A column's edge in every row of a long table, the view in its middle: it stays there - the
  rows the person looks at are still on screen, not the table's start. }
procedure TTyRichTableResizeTest.TestTheViewStaysWhereItWas;
var
  d: TTyRichDocument;
  k, y, top0: Integer;
  b: TIntArray;
  e: TTyRichColumnEdges;
begin
  FRich.Lines.Text := 'before' + LineEnding + 'after';
  d := FRich.Document;
  AssertTrue('a long table', d.Execute(TTyRichInsertTable.Create(d.Text.ParaStart(1), 400, 3)));
  k := 1 + 3 * 200;
  FRich.SelStart := d.Text.ParaStart(k);
  FRich.UpdateView;
  top0 := FRich.ScrollY;
  AssertTrue('scrolled down', top0 > 1000);
  y := (FRich.PositionRect(d.Text.ParaStart(k), False).Top + FRich.PositionRect(d.Text.ParaStart(k),
    False).Bottom) div 2;
  b := Bands(y);
  Drag(b[1], y, 25, 0);
  FRich.UpdateView;
  AssertTrue(Format('the view stays (%d, was %d)', [FRich.ScrollY, top0]), Abs(FRich.ScrollY - top0) <= 40);
  AssertTrue('the caret''s row still shown', FRich.CaretRowEdges(e));
end;

{ AutoHeight: a row made taller by its bottom's drag, and cells made narrower (their text
  wraps), make the control as tall as its content again. }
procedure TTyRichTableResizeTest.TestAPageAsTallAsItsContentFollows;
var
  h0, y: Integer;
  b: TIntArray;
begin
  MakeTable(3, 3);
  FRich.AutoHeight := True;
  FRich.UpdateView;
  h0 := FRich.Height;
  AssertEquals('as tall as its content', FRich.ContentHeight, h0);
  b := Bands(RowY(1));
  y := RowBottomY(1);
  Drag(b[0] + 30, y, 0, 40);
  FRich.UpdateView;
  AssertTrue(Format('taller by the row (%d to %d)', [h0, FRich.Height]), Abs(FRich.Height - (h0 + 40)) <= 1);
  AssertEquals('as tall as its content again', FRich.ContentHeight, FRich.Height);
  // a column made narrow: its text wraps, the rows grow, so does the page
  h0 := FRich.Height;
  y := RowY(0);
  b := Bands(y);
  Drag(b[1], y, -60, 0);
  FRich.UpdateView;
  AssertTrue(Format('taller again (%d to %d)', [h0, FRich.Height]), FRich.Height > h0);
  AssertEquals('as tall as its content, still', FRich.ContentHeight, FRich.Height);
end;

{ A display page (AllowSelection False) shows no handle, no zone and no resize cursor; a
  viewer (ReadOnly) shows no handle and no resize cursor, and a press on an edge drags
  nothing. }
procedure TTyRichTableResizeTest.TestADisplayPageAndAViewerOfferNothing;
var
  y, x, yy: Integer;
  b: TIntArray;
  r: TRect;
  c: TCursor;
  seen: Boolean;
begin
  MakeTable(2, 2);
  y := RowY(0);
  b := Bands(y);
  AssertEquals('edges, editing', 3, Length(b));
  r := FRich.PositionRect(CellStart(0, 0), False);
  FRich.AllowSelection := False;
  AssertEquals('a display page: no resize cursor', 0, Length(Bands(y)));
  FRich.MoveTo(r.Left + 10, y, []);
  seen := False;
  for yy := r.Top - 20 to r.Bottom do
    for x := 0 to r.Left + 20 do
    begin
      c := FRich.CursorAtPoint(x, yy);
      if (c = crSizeAll) or (c = crSizeNS) or (c = crSizeWE) or (c = crTySelectRow) or
         (c = crTySelectColumn) or (c = crTySelectCell) or (c = crUpArrow) then
        seen := True;
    end;
  AssertFalse('a display page: no handle, no zone', seen);
  FRich.AllowSelection := True;
  FRich.ReadOnly := True;
  AssertEquals('a viewer: no resize cursor', 0, Length(Bands(y)));
  FRich.MoveTo(r.Left + 10, y, []);
  seen := False;
  for yy := r.Top - 20 to r.Bottom do
    for x := 0 to r.Left + 20 do
      if FRich.CursorAtPoint(x, yy) = crSizeAll then seen := True;
  AssertFalse('a viewer: no handle', seen);
  FRich.Press(b[1], y);
  FRich.MoveTo(b[1] + 30, y);
  AssertFalse('a viewer: no drag', FRich.EdgeDragging);
  FRich.Release(b[1] + 30, y);
  AssertEquals('a viewer: nothing changed', 0, FRich.Document.UndoDepth);
end;

{ A drag of the edge a cell merged across ends at: the edge moves by one amount in every row
  that has it - the table's right edge stays straight (Shift) or where it was, and no row's
  cell beside it falls below its narrowest while another row's could go further. }
procedure TTyRichTableResizeTest.TestADragOfAMergedCellsEdgeKeepsTheRowsTogether;
var
  b: TIntArray;
  e: TTyRichEdges;
  r, right, edge, k: Integer;
begin
  for k := 0 to 1 do
  begin
    MakeTable(3, 4);
    Sel(CellStart(1, 1), CellEnd(1, 2));
    AssertTrue('r1c1 and r1c2 merged', FRich.MergeCells);
    FRich.Document.ClearUndo;
    FRich.UpdateView;
    b := Bands(RowY(1));
    AssertEquals('row 1: four edges', 4, Length(b));
    // the merged cell's right edge, far to the left (Shift: the rest follows)
    if k = 0 then Drag(b[2], RowY(1), -150, 0, [ssShift]) else Drag(b[2], RowY(1), -150, 0);
    AssertEquals('one step', 1, FRich.Document.UndoDepth);
    right := EdgesOf(0)[3];
    edge := EdgesOf(0)[2];
    for r := 0 to 2 do
    begin
      e := EdgesOf(r);
      AssertEquals(Format('%d: row %d''s right edge is the table''s', [k, r]), right, e[High(e)]);
    end;
    AssertTrue(Format('%d: the merged cell''s edge moved with the others', [k]),
      Abs(EdgesOf(1)[1] - edge) <= 15);
    // rows 0 and 2: the cell before the edge no narrower than a cell may be (its padding)
    AssertTrue(Format('%d: r0c2 keeps a cell''s width (%d)', [k, EdgesOf(0)[2] - EdgesOf(0)[1]]),
      EdgesOf(0)[2] - EdgesOf(0)[1] >= 216);
  end;
end;

{ DistributeColumns on a table with a cell merged across and columns of different widths:
  every row's right edge stays the table's, no cell at its narrowest. }
procedure TTyRichTableResizeTest.TestDistributeColumnsKeepsAMergedTableTogether;
var
  e: TTyRichEdges;
  r, right: Integer;
begin
  MakeTable(3, 4);
  FRich.SelStart := CellStart(0, 0);
  AssertTrue('column 0 wider', FRich.SetColumnWidth(3000));
  Sel(CellStart(1, 1), CellEnd(1, 2));
  AssertTrue('r1c1 and r1c2 merged', FRich.MergeCells);
  FRich.SelStart := CellStart(0, 0);
  AssertTrue('distributed', FRich.DistributeColumns);
  right := EdgesOf(0)[3];
  for r := 0 to 2 do
  begin
    e := EdgesOf(r);
    AssertEquals(Format('row %d''s right edge is the table''s', [r]), right, e[High(e)]);
  end;
  e := EdgesOf(0);
  AssertTrue('equal columns', Abs((e[1] - e[0]) - (e[3] - e[2])) <= 2);
  AssertTrue('the merged cell over two of them', Abs((EdgesOf(1)[1] - EdgesOf(1)[0]) - 2 * (e[1] - e[0])) <= 4);
end;

{ A table is no wider than Word's 22 inches (CRichMaxTableTwips) by any door, and an edge
  moved with the rest following leaves no cell narrower than the plain move does: a shifted
  move far right stops at the widest table, one far left at the cell's narrowest; a column's
  width past it stops there; a column put in past it is refused, told in its own words. }
procedure TTyRichTableResizeTest.TestATableIsNoWiderThanWordsWidest;
var
  e: TTyRichEdges;
  r: Integer;
  lft: Integer;
begin
  MakeTable(3, 3);
  lft := RowAt(0).Format.Row.LeftTwips;
  FRich.SelStart := CellStart(1, 1);
  FRich.UpdateView;
  // far right, the rest following
  AssertTrue('moved', FRich.MoveCaretRowEdge(1, 10000000, True));
  for r := 0 to 2 do
  begin
    e := EdgesOf(r);
    AssertTrue(Format('row %d: no wider than the widest (%d)', [r, e[High(e)] - lft]),
      e[High(e)] - lft <= CRichMaxTableTwips);
  end;
  FRich.Undo;
  // far left, the rest following: the cell at its narrowest, as a plain move leaves it
  FRich.SelStart := CellStart(1, 1);
  FRich.UpdateView;
  AssertTrue('moved left', FRich.MoveCaretRowEdge(1, -10000000, True));
  e := EdgesOf(1);
  AssertTrue(Format('the cell keeps a cell''s width (%d)', [e[1] - e[0]]), e[1] - e[0] >= 216);
  FRich.Undo;
  // a column's width past the widest: the table stops there
  FRich.SelStart := CellStart(0, 0);
  AssertTrue('a width', FRich.SetColumnWidth(40000));
  e := EdgesOf(0);
  AssertTrue(Format('SetColumnWidth: no wider than the widest (%d)', [e[High(e)] - lft]),
    e[High(e)] - lft <= CRichMaxTableTwips);
  // a column put in beside the widest column: refused, told
  FRich.Refusals.Clear;
  FRich.SelStart := CellStart(0, 0);
  AssertFalse('no column past the widest', FRich.InsertColumn(True));
  AssertEquals('told once', 1, FRich.Refusals.Count);
  AssertEquals('in its words', Format(rsRichEditRefusedTableWidth, [CRichMaxTableTwips div 1440]),
    FRich.Refusals[0]);
end;

{ The code door of an edge (MoveCaretRowEdge) is limited as the drag is, by every row that
  has the edge: moved far left with the rest following, the edge stops where the other row's
  cell before it is at its narrowest. }
procedure TTyRichTableResizeTest.TestTheEdgeDoorIsLimitedByEveryRow;
var
  e0, e1: TTyRichEdges;
begin
  LoadRtf('{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}}\pard top\par' +
    '\trowd\trleft0\cellx3000\cellx6000\pard\intbl a\cell b\cell\row' +
    '\trowd\trleft0\cellx2700\cellx3000\cellx6000\pard\intbl c\cell d\cell e\cell\row' +
    '\pard after\par}');
  FRich.SelStart := FRich.Document.Text.ParaStart(1);
  FRich.UpdateView;
  AssertTrue('moved', FRich.MoveCaretRowEdge(0, -1000000, True));
  e0 := EdgesOf(0);
  e1 := EdgesOf(1);
  // (its narrowest: no padding in this file, a character's width - 120 twips)
  AssertTrue(Format('the other row''s cell keeps a cell''s width (%d)', [e1[1] - e1[0]]),
    e1[1] - e1[0] >= 120);
  AssertEquals('the edge moved alike in both rows', e0[0], e1[1]);
end;

initialization
  RegisterTest(TTyRichTableResizeTest);
end.
