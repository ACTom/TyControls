unit test.richedit.cellformat;

{ Formats on selected cells: a selection of cells (a rectangle dragged with the mouse, a cell,
  a row, a column, the table) is formatted cell by cell - every character of every selected
  cell, the last one too, and nothing outside them - through the doors the tool bar's actions
  use (ApplyCharacterFormat, ApplyParagraphFormat), as one undo step and one change; and what
  the actions read of the selection (SelAttributes, Paragraph) is read off the same cells. A
  selection of text inside one cell keeps the text's rules. A control with the test device; no
  window. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, Controls, Math, fpcunit, testregistry, tyControls.Controller,
  tyControls.RichEdit.Text, tyControls.RichEdit.Model, tyControls.RichEdit.Commands,
  tyControls.RichEdit.Attrs, tyControls.RichEdit.TableSel, tyControls.RichEdit.Layout,
  tyControls.RichEdit, tyControls.RichEdit.Builder, tyControls.RichEdit.Actions,
  test.richedit.layoutdevice;

type
  TCellFmtRich = class(TTyRichEdit)
  protected
    function CreateDevice: TTyRichTextDevice; override;
  public
    Changes: Integer;
    procedure Changed(Sender: TObject);
    procedure Press(X, Y: Integer);
    procedure MoveTo(X, Y: Integer);
    procedure Release(X, Y: Integer);
  end;

  TTyRichCellFormatTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FRich: TCellFmtRich;
    FBefore: array of TTyCharFormatId;
    FBeforePara: array of TTyParaFormatId;
    procedure MakePriceTable;
    procedure MakeMergedTable;
    procedure MakeBigTable(ARows: Integer);
    function CellFirst(ARow, ACol: Integer): Integer;
    function CellLast(ARow, ACol: Integer): Integer;
    function CellStart(ARow, ACol: Integer): TTyRichPos;
    // after the cell's last character (before its end mark)
    function CellTextEnd(ARow, ACol: Integer): TTyRichPos;
    function ParaOfText(const S: string): Integer;
    function FormatAt(APos: TTyRichPos): TTyCharFormat;
    function FormatIdAt(APos: TTyRichPos): TTyCharFormatId;
    procedure Snapshot;
    // the mouse's drag from inside cell R0,C0 (after its first character) to the left half of
    // cell R1,C1's last character
    procedure Drag(R0, C0, R1, C1: Integer);
    function Run(AClass: TTyRichEditActionClass; AColor: TColor = clNone): Boolean;
    function InCells(APara: Integer; const ACells: array of TPoint): Boolean;
    { Every character of the cells ACells (X the column, Y the row) has bold, italic,
      underline and the yellow highlight; every other character is as Snapshot found it. }
    procedure CheckFormattedExactly(const AMsg: string; const ACells: array of TPoint);
    procedure CheckUnchanged(const AMsg: string);
    procedure ApplyFour(const AMsg: string);
    function CentredPara(APara: Integer): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheUsersFirstRectangle;
    procedure TestTheUsersSecondRectangle;
    procedure TestARectangleOverAMergedCell;
    procedure TestOneSelectedCell;
    procedure TestARowAndAColumn;
    procedure TestTheWholeTable;
    procedure TestAnEmptyCellTakesTheFormat;
    procedure TestAlignmentOnTheRectangle;
    procedure TestTheReadingsAreTheCells;
    procedure TestIndentStepsFromTheFirstCell;
    procedure TestTextInsideOneCellIsText;
    procedure TestReadOnlyRefuses;
    procedure TestTwoHundredRowsAreOneChange;
  end;

implementation

{ ---- the control ---- }

function TCellFmtRich.CreateDevice: TTyRichTextDevice;
begin
  Result := TTyRichTestDevice.Create;
end;

procedure TCellFmtRich.Changed(Sender: TObject);
begin
  Inc(Changes);
end;

procedure TCellFmtRich.Press(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TCellFmtRich.MoveTo(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure TCellFmtRich.Release(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

{ ---- the fixture ---- }

procedure TTyRichCellFormatTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FRich := TCellFmtRich.Create(nil);
  FRich.Controller := FCtl;
  FRich.Font.PixelsPerInch := 96;
  FRich.SetBounds(0, 0, 700, 500);
  FRich.OnChange := @FRich.Changed;
end;

procedure TTyRichCellFormatTest.TearDown;
begin
  FreeAndNil(FRich);
  FreeAndNil(FCtl);
end;

{ The example's price table (Samples > A Table): a paragraph, 5 rows of 4 cells - the header
  and the total row bold, the numbers right-aligned, the total's two middle cells empty -, a
  paragraph. }
procedure TTyRichCellFormatTest.MakePriceTable;
const
  Cells: array[0..4, 0..3] of string = (
    ('品名', '数量', '单价', '金额'),
    ('铅笔', '12', '1.50', '18.00'),
    ('橡皮', '5', '2.00', '10.00'),
    ('笔记本', '3', '8.50', '25.50'),
    ('合计', '', '', '53.50'));
var
  b: TTyRichBuilder;
  r, c: Integer;
begin
  b := FRich.NewBuilder;
  try
    b.Text('before');
    b.Table([2400, 1300, 1500, 1800]);
    for r := 0 to 4 do
    begin
      if r > 0 then b.Row;
      for c := 0 to 3 do
      begin
        b.Cell;
        if (r = 0) or (r = 4) then b.Bold;
        if c > 0 then b.Align(paraRight);
        b.Text(Cells[r, c]).Reset;
      end;
    end;
    b.EndTable;
    b.Paragraph.Text('after');
    FRich.SetContent(b);
  finally
    b.Free;
  end;
  FRich.Document.ClearUndo;
  FRich.UpdateView;
end;

// the documentation's merged table: a cell over three columns, one over two rows
procedure TTyRichCellFormatTest.MakeMergedTable;
var
  b: TTyRichBuilder;
begin
  b := FRich.NewBuilder;
  try
    b.Text('before');
    b.Table([1700, 2000, 2000, 2000]);
    b.Cell.Text('Time').Cell(3).Text('Days');
    b.Row.Cell(1, 2).Text('Morning');
    b.Cell.Text('Reading').Cell.Text('Writing').Cell.Text('Drawing');
    b.Row.Cell.Text('Music').Cell.Text('Sport').Cell.Text('Science');
    b.Row.Cell.Text('Afternoon').Cell(3).Text('Free');
    b.EndTable;
    b.Paragraph.Text('after');
    FRich.SetContent(b);
  finally
    b.Free;
  end;
  FRich.Document.ClearUndo;
  FRich.UpdateView;
end;

procedure TTyRichCellFormatTest.MakeBigTable(ARows: Integer);
var
  b: TTyRichBuilder;
  r, c: Integer;
begin
  b := FRich.NewBuilder;
  try
    b.Text('before');
    b.Table([1500, 1500, 1500, 1500]);
    for r := 0 to ARows - 1 do
    begin
      if r > 0 then b.Row;
      for c := 0 to 3 do b.Cell.Text(Format('r%dc%d', [r, c]));
    end;
    b.EndTable;
    b.Paragraph.Text('after');
    FRich.SetContent(b);
  finally
    b.Free;
  end;
  FRich.Document.ClearUndo;
  FRich.UpdateView;
end;

function TTyRichCellFormatTest.CellFirst(ARow, ACol: Integer): Integer;
var
  l: Integer;
begin
  AssertTrue('the cell', FRich.Document.TableCellParas(1, ARow, ACol, Result, l));
end;

function TTyRichCellFormatTest.CellLast(ARow, ACol: Integer): Integer;
var
  f: Integer;
begin
  AssertTrue('the cell', FRich.Document.TableCellParas(1, ARow, ACol, f, Result));
end;

function TTyRichCellFormatTest.CellStart(ARow, ACol: Integer): TTyRichPos;
begin
  Result := FRich.Document.Text.ParaStart(CellFirst(ARow, ACol));
end;

function TTyRichCellFormatTest.CellTextEnd(ARow, ACol: Integer): TTyRichPos;
var
  l: Integer;
begin
  l := CellLast(ARow, ACol);
  Result := FRich.Document.Text.ParaStart(l) + FRich.Document.Text.ParaLength(l);
end;

function TTyRichCellFormatTest.ParaOfText(const S: string): Integer;
var
  t: TTyRichText;
begin
  t := FRich.Document.Text;
  for Result := 0 to t.ParaCount - 1 do
    if t.GetText(t.ParaStart(Result), t.ParaLength(Result)) = S then Exit;
  Fail('no paragraph ' + S);
  Result := -1;
end;

function TTyRichCellFormatTest.FormatIdAt(APos: TTyRichPos): TTyCharFormatId;
var
  d: TTyRichDocument;
  k, i: Integer;
  off: TTyRichPos;
  runs: TTyRunArray;
begin
  d := FRich.Document;
  k := d.Text.ParaOfPos(APos);
  off := APos - d.Text.ParaStart(k);
  runs := d.RunsOf(k);
  i := High(runs);
  while (i > 0) and (runs[i].Start > off) do Dec(i);
  Result := runs[i].Format;
end;

function TTyRichCellFormatTest.FormatAt(APos: TTyRichPos): TTyCharFormat;
begin
  Result := FRich.Document.Formats.CharFormat(FormatIdAt(APos));
end;

procedure TTyRichCellFormatTest.Snapshot;
var
  t: TTyRichText;
  p: TTyRichPos;
  k: Integer;
begin
  t := FRich.Document.Text;
  SetLength(FBefore, t.Length + 1);
  for p := 0 to t.Length do FBefore[p] := FormatIdAt(p);
  SetLength(FBeforePara, t.ParaCount);
  for k := 0 to t.ParaCount - 1 do FBeforePara[k] := FRich.Document.ParaFormatOf(k);
end;

procedure TTyRichCellFormatTest.Drag(R0, C0, R1, C1: Integer);
var
  a, b: TRect;
  q: TTyRichPos;
begin
  FRich.UpdateView;
  a := FRich.PositionRect(CellStart(R0, C0) + 1, False);
  q := CellTextEnd(R1, C1) - 1;
  b := FRich.PositionRect(q, False);
  FRich.Press(a.Left, (a.Top + a.Bottom) div 2);
  FRich.MoveTo(b.Left + 1, (b.Top + b.Bottom) div 2);
  FRich.Release(b.Left + 1, (b.Top + b.Bottom) div 2);
  // what the mouse leaves: the anchor where it was pressed, the caret before the last
  // character of the cell it was let go over - the rectangle between the two cells
  AssertEquals('the drag''s anchor', CellStart(R0, C0) + 1, FRich.SelStart);
  AssertEquals('the drag''s caret', q, FRich.CaretIndex);
  AssertTrue('cells', FRich.SelectedCells.InTable);
  AssertEquals('row 0', Math.Min(R0, R1), FRich.SelectedCells.Row0);
  AssertEquals('row 1', Math.Max(R0, R1), FRich.SelectedCells.Row1);
end;

function TTyRichCellFormatTest.Run(AClass: TTyRichEditActionClass; AColor: TColor): Boolean;
var
  a: TTyRichEditAction;
begin
  a := AClass.Create(nil);
  try
    a.RichEdit := FRich;
    if a is TTyRichEditHighlightColor then TTyRichEditHighlightColor(a).Color := AColor;
    a.Update;
    Result := a.Execute;
  finally
    a.Free;
  end;
end;

function TTyRichCellFormatTest.InCells(APara: Integer; const ACells: array of TPoint): Boolean;
var
  i: Integer;
begin
  for i := 0 to High(ACells) do
    if (APara >= CellFirst(ACells[i].Y, ACells[i].X)) and
       (APara <= CellLast(ACells[i].Y, ACells[i].X)) then
      Exit(True);
  Result := False;
end;

procedure TTyRichCellFormatTest.CheckFormattedExactly(const AMsg: string;
  const ACells: array of TPoint);
var
  t: TTyRichText;
  k: Integer;
  p, ps: TTyRichPos;
  f: TTyCharFormat;
  missed, changed: string;
begin
  // every wrong character named, the selected ones left out and the others changed apart
  t := FRich.Document.Text;
  missed := '';
  changed := '';
  for k := 0 to t.ParaCount - 1 do
  begin
    ps := t.ParaStart(k);
    for p := ps to ps + t.ParaLength(k) - 1 do
      if InCells(k, ACells) then
      begin
        f := FormatAt(p);
        if not ((fsBold in f.Style) and (fsItalic in f.Style) and (fsUnderline in f.Style) and
           (f.HighlightColor = clYellow)) then
          missed := missed + Format(' %s[%d]', [t.GetText(ps, t.ParaLength(k)), p - ps]);
      end
      else if FBefore[p] <> FormatIdAt(p) then
        changed := changed + Format(' %s[%d]', [t.GetText(ps, t.ParaLength(k)), p - ps]);
  end;
  AssertTrue(Format('%s: selected characters not formatted:%s; characters outside the ' +
    'selected cells changed:%s', [AMsg, missed, changed]), (missed = '') and (changed = ''));
end;

procedure TTyRichCellFormatTest.CheckUnchanged(const AMsg: string);
var
  t: TTyRichText;
  p: TTyRichPos;
  k: Integer;
begin
  t := FRich.Document.Text;
  AssertEquals(AMsg + ': length', Length(FBefore) - 1, t.Length);
  for p := 0 to t.Length do
    AssertEquals(Format('%s: character %d', [AMsg, p]), FBefore[p], FormatIdAt(p));
  for k := 0 to t.ParaCount - 1 do
    AssertEquals(Format('%s: paragraph %d', [AMsg, k]), FBeforePara[k],
      FRich.Document.ParaFormatOf(k));
end;

// bold, italic, underline and a yellow highlight, as the user did: four steps, four changes
procedure TTyRichCellFormatTest.ApplyFour(const AMsg: string);
var
  depth: Integer;
begin
  depth := FRich.Document.UndoDepth;
  FRich.Changes := 0;
  AssertTrue(AMsg + ': bold ran', Run(TTyRichEditBold));
  AssertEquals(AMsg + ': bold is one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals(AMsg + ': bold is one change', 1, FRich.Changes);
  AssertTrue(AMsg + ': italic ran', Run(TTyRichEditItalic));
  AssertTrue(AMsg + ': underline ran', Run(TTyRichEditUnderline));
  AssertTrue(AMsg + ': highlight ran', Run(TTyRichEditHighlightColor, clYellow));
  AssertEquals(AMsg + ': four steps', depth + 4, FRich.Document.UndoDepth);
  AssertEquals(AMsg + ': four changes', 4, FRich.Changes);
end;

function TTyRichCellFormatTest.CentredPara(APara: Integer): Boolean;
var
  d: TTyRichDocument;
begin
  d := FRich.Document;
  Result := d.Formats.ParaFormat(d.ParaFormatOf(APara)).Align = paraCenter;
end;

{ ---- the user's two ---- }

{ B2:D4 dragged with the mouse (the rows of 铅笔 .. 笔记本, the columns 数量 .. 金额): those
  nine cells - not A3, A4 that lie between them in reading order -, and D4's last character
  too, where the caret was let go before it. }
procedure TTyRichCellFormatTest.TestTheUsersFirstRectangle;
var
  i: Integer;
begin
  MakePriceTable;
  Snapshot;
  Drag(1, 1, 3, 3);
  ApplyFour('B2:D4');
  CheckFormattedExactly('B2:D4', [Point(1, 1), Point(2, 1), Point(3, 1), Point(1, 2),
    Point(2, 2), Point(3, 2), Point(1, 3), Point(2, 3), Point(3, 3)]);
  // the selection is as it was
  AssertTrue('still the cells', FRich.SelectedCells.InTable);
  // each undo takes one format back; four take all of it
  for i := 1 to 4 do FRich.Undo;
  CheckUnchanged('undone');
end;

// B3:C4: not D3, not A4; C4's last character too
procedure TTyRichCellFormatTest.TestTheUsersSecondRectangle;
begin
  MakePriceTable;
  Snapshot;
  Drag(2, 1, 3, 2);
  ApplyFour('B3:C4');
  CheckFormattedExactly('B3:C4', [Point(1, 2), Point(2, 2), Point(1, 3), Point(2, 3)]);
end;

{ ---- what a selection of cells is ---- }

{ Rectangles that touch merged cells grow over them: from 'Sport' to 'Free' (merged across
  three columns) - 'Music', 'Sport', 'Science', 'Free', not 'Afternoon' nor the rows above;
  from 'Morning' (merged down over two rows) to 'Music' - 'Morning' once, 'Reading', 'Music',
  not 'Writing', 'Sport' nor 'Days'. Each one step; every character of each cell. }
procedure TTyRichCellFormatTest.TestARectangleOverAMergedCell;
var
  t: TTyRichText;

  procedure Check(const AMsg, AFrom, ATo: string; const AInside, AOutside: array of string);
  var
    i, k, depth: Integer;
    p: TTyRichPos;
  begin
    FRich.SelStart := t.ParaStart(ParaOfText(AFrom)) + 2;
    FRich.SelLength := t.ParaStart(ParaOfText(ATo)) + 2 - FRich.SelStart;
    AssertTrue(AMsg + ': cells', FRich.SelectedCells.InTable);
    depth := FRich.Document.UndoDepth;
    AssertTrue(AMsg + ': bold ran', Run(TTyRichEditBold));
    AssertEquals(AMsg + ': one step', depth + 1, FRich.Document.UndoDepth);
    for i := 0 to High(AInside) do
    begin
      k := ParaOfText(AInside[i]);
      for p := t.ParaStart(k) to t.ParaStart(k) + t.ParaLength(k) - 1 do
        AssertTrue(Format('%s: %s, character %d bold', [AMsg, AInside[i], p - t.ParaStart(k)]),
          fsBold in FormatAt(p).Style);
    end;
    for i := 0 to High(AOutside) do
    begin
      k := ParaOfText(AOutside[i]);
      for p := t.ParaStart(k) to t.ParaStart(k) + t.ParaLength(k) - 1 do
        AssertEquals(Format('%s: %s as it was', [AMsg, AOutside[i]]), FBefore[p], FormatIdAt(p));
    end;
    FRich.Undo;
    CheckUnchanged(AMsg + ': undone');
  end;

begin
  MakeMergedTable;
  Snapshot;
  t := FRich.Document.Text;
  Check('across', 'Sport', 'Free', ['Music', 'Sport', 'Science', 'Free'],
    ['Afternoon', 'Morning', 'Reading', 'Writing', 'Drawing', 'Time', 'Days', 'before', 'after']);
  Check('down', 'Morning', 'Music', ['Morning', 'Reading', 'Music'],
    ['Writing', 'Drawing', 'Sport', 'Science', 'Time', 'Days', 'Afternoon', 'Free', 'before',
     'after']);
end;

// one cell, selected whole (the caret then stands at the next cell's start): that cell only
procedure TTyRichCellFormatTest.TestOneSelectedCell;
begin
  MakePriceTable;
  Snapshot;
  FRich.CaretIndex := CellStart(2, 2) + 1;
  AssertTrue('the cell', FRich.SelectCell);
  ApplyFour('C3');
  CheckFormattedExactly('C3', [Point(2, 2)]);
end;

procedure TTyRichCellFormatTest.TestARowAndAColumn;
begin
  MakePriceTable;
  Snapshot;
  FRich.CaretIndex := CellStart(2, 1);
  AssertTrue('the row', FRich.SelectRow);
  ApplyFour('row 3');
  CheckFormattedExactly('row 3', [Point(0, 2), Point(1, 2), Point(2, 2), Point(3, 2)]);
  FRich.Undo;
  FRich.Undo;
  FRich.Undo;
  FRich.Undo;
  CheckUnchanged('the row undone');
  FRich.CaretIndex := CellStart(2, 2);
  AssertTrue('the column', FRich.SelectColumn);
  ApplyFour('column C');
  CheckFormattedExactly('column C', [Point(2, 0), Point(2, 1), Point(2, 2), Point(2, 3),
    Point(2, 4)]);
end;

procedure TTyRichCellFormatTest.TestTheWholeTable;
var
  all: array of TPoint;
  r, c: Integer;
begin
  MakePriceTable;
  Snapshot;
  FRich.CaretIndex := CellStart(2, 2);
  AssertTrue('the table', FRich.SelectTable);
  ApplyFour('the table');
  all := nil;
  for r := 0 to 4 do
    for c := 0 to 3 do
    begin
      SetLength(all, Length(all) + 1);
      all[High(all)] := Point(c, r);
    end;
  CheckFormattedExactly('the table', all);
end;

{ The total row's two empty cells: their one paragraph's run takes the format (what is typed
  there next is bold), as the cells' text does. }
procedure TTyRichCellFormatTest.TestAnEmptyCellTakesTheFormat;
begin
  MakePriceTable;
  Snapshot;
  // B4 to C5 (C5's end mark the last selected character)
  FRich.SelStart := CellStart(3, 1) + 1;
  FRich.SelLength := CellStart(4, 3) - FRich.SelStart;
  AssertEquals('to column C', 2, FRich.SelectedCells.Col1);
  AssertTrue('italic ran', Run(TTyRichEditItalic));
  AssertTrue('the empty cell B5', fsItalic in FormatAt(CellStart(4, 1)).Style);
  AssertTrue('the empty cell C5', fsItalic in FormatAt(CellStart(4, 2)).Style);
  AssertEquals('A5 as it was', FBefore[CellStart(4, 0)], FormatIdAt(CellStart(4, 0)));
end;

{ A paragraph format on B2:D4 (the tool bar's Center): the paragraphs of those cells, not
  A3, A4 nor the paragraphs outside the table; one step, one change, undone at once. }
procedure TTyRichCellFormatTest.TestAlignmentOnTheRectangle;
var
  k, depth: Integer;
  sel: array of TPoint;
begin
  MakePriceTable;
  Snapshot;
  Drag(1, 1, 3, 3);
  sel := [Point(1, 1), Point(2, 1), Point(3, 1), Point(1, 2), Point(2, 2), Point(3, 2),
    Point(1, 3), Point(2, 3), Point(3, 3)];
  depth := FRich.Document.UndoDepth;
  FRich.Changes := 0;
  AssertTrue('center ran', Run(TTyRichEditAlignCenter));
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('one change', 1, FRich.Changes);
  for k := 0 to FRich.Document.Text.ParaCount - 1 do
    if InCells(k, sel) then
      AssertTrue(Format('paragraph %d centred', [k]), CentredPara(k))
    else
      AssertEquals(Format('paragraph %d as it was', [k]), FBeforePara[k],
        FRich.Document.ParaFormatOf(k));
  // the state the tool bar reads: centred over the whole selection
  AssertTrue('read: centred', FRich.Paragraph.ParaAlign = paraCenter);
  AssertTrue('read: the same alignment', cpaAlignment in FRich.Paragraph.ConsistentAttributes);
  FRich.Undo;
  CheckUnchanged('undone');
end;

{ What the tool bar reads (SelAttributes, Paragraph, their ConsistentAttributes) is the
  selected cells': the selected cells bold and A3, A4 (between them in reading order) not -
  the selection reads bold, the same throughout; the reverse reads not bold, the same
  throughout. The first cell in reading order is what the first character is, also when the
  drag went from the right to the left. }
procedure TTyRichCellFormatTest.TestTheReadingsAreTheCells;
var
  d: TTyRichDocument;
  f: TTyCharFormat;
  p: TTyParaFormat;

  procedure SetBold(ARow, ACol: Integer; AOn: Boolean);
  begin
    f := TyDefaultCharFormat;
    if AOn then f.Style := [fsBold];
    d.Execute(TTyRichSetCharFormat.Create(TyRichRange(CellStart(ARow, ACol),
      CellTextEnd(ARow, ACol) - CellStart(ARow, ACol)), [cffBold], f, []));
  end;

  procedure SetAlign(ARow, ACol: Integer; AAlign: TTyParaAlign);
  begin
    p := TyDefaultParaFormat;
    p.Align := AAlign;
    d.Execute(TTyRichSetParaFormat.Create(CellFirst(ARow, ACol), CellLast(ARow, ACol),
      [pffAlign], p));
  end;

var
  r, c: Integer;
begin
  MakePriceTable;
  d := FRich.Document;
  // the selected cells bold, the cells between them not
  for r := 1 to 3 do
    for c := 1 to 3 do
      SetBold(r, c, True);
  SetBold(2, 0, False);
  SetBold(3, 0, False);
  FRich.UpdateView;
  Drag(1, 1, 3, 3);
  AssertTrue('bold', FRich.SelAttributes.Bold);
  AssertTrue('bold throughout', caBold in FRich.SelAttributes.ConsistentAttributes);
  // the reverse
  for r := 1 to 3 do
    for c := 1 to 3 do
      SetBold(r, c, False);
  SetBold(2, 0, True);
  SetBold(3, 0, True);
  FRich.UpdateView;
  Drag(1, 1, 3, 3);
  AssertFalse('not bold', FRich.SelAttributes.Bold);
  AssertTrue('not bold throughout', caBold in FRich.SelAttributes.ConsistentAttributes);
  // paragraphs: the cells right-aligned, A3 / A4 left
  for r := 1 to 3 do
    for c := 1 to 3 do
      SetAlign(r, c, paraRight);
  FRich.UpdateView;
  Drag(1, 1, 3, 3);
  AssertTrue('right', FRich.Paragraph.ParaAlign = paraRight);
  AssertTrue('right throughout', cpaAlignment in FRich.Paragraph.ConsistentAttributes);
  // the first cell in reading order: B2, also from D2 dragged to B4
  SetBold(1, 1, True);
  SetAlign(1, 1, paraCenter);
  FRich.UpdateView;
  FRich.SelStart := CellStart(1, 3) + 1;
  FRich.SelLength := CellStart(3, 1) + 1 - FRich.SelStart;
  AssertTrue('cells', FRich.SelectedCells.InTable);
  AssertTrue('B2 is the first: bold', FRich.SelAttributes.Bold);
  AssertFalse('B2 alone is', caBold in FRich.SelAttributes.ConsistentAttributes);
  AssertTrue('B2 is the first: centred', FRich.Paragraph.ParaAlign = paraCenter);
  AssertEquals('the first paragraph read', CellFirst(1, 1), FRich.SelectedCellsFirstParagraph);
end;

{ The indent buttons step from the first selected cell's indent: a row selected whole leaves the
  caret in the next row's first cell, whose indent is not the selection's. Every cell of the
  row is indented one step from where A3 is, A4 keeps its own. }
procedure TTyRichCellFormatTest.TestIndentStepsFromTheFirstCell;
var
  d: TTyRichDocument;
  p: TTyParaFormat;
  c: Integer;
begin
  MakePriceTable;
  d := FRich.Document;
  p := TyDefaultParaFormat;
  p.LeftIndent := 2 * CTyRichIndentStep;
  d.Execute(TTyRichSetParaFormat.Create(CellFirst(3, 0), CellLast(3, 0), [pffLeftIndent], p));
  FRich.UpdateView;
  FRich.CaretIndex := CellStart(2, 0);
  AssertTrue('the row', FRich.SelectRow);
  AssertTrue('indent ran', Run(TTyRichEditIndentIncrease));
  for c := 0 to 3 do
    AssertEquals(Format('cell %d of the row: one step', [c]), CTyRichIndentStep,
      d.Formats.ParaFormat(d.ParaFormatOf(CellFirst(2, c))).LeftIndent);
  AssertEquals('A4 as it was', 2 * CTyRichIndentStep,
    d.Formats.ParaFormat(d.ParaFormatOf(CellFirst(3, 0))).LeftIndent);
end;

{ Text selected inside one cell is a text selection: those characters, not the cell's others. }
procedure TTyRichCellFormatTest.TestTextInsideOneCellIsText;
var
  s: TTyRichPos;
  p: TTyRichPos;
begin
  MakePriceTable;
  Snapshot;
  s := CellStart(3, 3);
  FRich.SelStart := s + 1;
  FRich.SelLength := 2;
  AssertFalse('no cells', FRich.SelectedCells.InTable);
  AssertEquals('no first cell', -1, FRich.SelectedCellsFirstParagraph);
  AssertTrue('bold ran', Run(TTyRichEditBold));
  for p := s to CellTextEnd(3, 3) - 1 do
    if (p = s + 1) or (p = s + 2) then
      AssertTrue(Format('character %d bold', [p - s]), fsBold in FormatAt(p).Style)
    else
      AssertEquals(Format('character %d as it was', [p - s]), FBefore[p], FormatIdAt(p));
end;

procedure TTyRichCellFormatTest.TestReadOnlyRefuses;
var
  f: TTyCharFormat;
  pf: TTyParaFormat;
begin
  MakePriceTable;
  Snapshot;
  Drag(1, 1, 3, 3);
  FRich.ReadOnly := True;
  f := TyDefaultCharFormat;
  f.Style := [fsBold];
  AssertFalse('characters: nothing', FRich.ApplyCharacterFormat([cffBold], f));
  pf := TyDefaultParaFormat;
  pf.Align := paraCenter;
  AssertFalse('paragraphs: nothing', FRich.ApplyParagraphFormat([pffAlign], pf));
  CheckUnchanged('read-only');
end;

{ 200 rows x 4 cells selected: bold is one step and one change, every cell bold, the text
  around not. }
procedure TTyRichCellFormatTest.TestTwoHundredRowsAreOneChange;
var
  depth: Integer;
  t: TTyRichText;
  f: TTyCharFormat;
  t0: QWord;
begin
  MakeBigTable(200);
  t := FRich.Document.Text;
  FRich.SelStart := CellStart(0, 0) + 1;
  FRich.SelLength := CellTextEnd(199, 3) - 1 - FRich.SelStart;
  AssertTrue('cells', FRich.SelectedCells.InTable);
  depth := FRich.Document.UndoDepth;
  FRich.Changes := 0;
  f := TyDefaultCharFormat;
  f.Style := [fsBold];
  t0 := GetTickCount64;
  AssertTrue('bold', FRich.ApplyCharacterFormat([cffBold], f));
  FRich.UpdateView;
  t0 := GetTickCount64 - t0;
  if GetEnvironmentVariable('TY_CELLFMT_TIME') <> '' then
    WriteLn(StdErr, Format('bold over 200 x 4 cells: %d ms', [t0]));
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('one change', 1, FRich.Changes);
  AssertTrue('the first cell', fsBold in FormatAt(CellStart(0, 0)).Style);
  AssertTrue('the last cell''s last character', fsBold in FormatAt(CellTextEnd(199, 3) - 1).Style);
  AssertFalse('before', fsBold in FormatAt(0).Style);
  AssertFalse('after', fsBold in FormatAt(t.Length - 1).Style);
end;

initialization
  RegisterTest(TTyRichCellFormatTest);
end.
