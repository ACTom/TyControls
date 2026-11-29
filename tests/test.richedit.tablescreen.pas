unit test.richedit.tablescreen;

{ What a table shows on the screen: after every selection change and every edit, what the
  window has is what a full repaint draws. The window is played as a widgetset plays it: the
  control asks for parts of it (InvalidateArea, Invalidate), a paint draws the clip's box and
  only the asked parts reach the screen - the rest keeps its old pixels. The walks press, move
  and release the mouse and press keys as a user does (MouseDown / MouseMove / MouseUp,
  KeyDown), over a table of the test device's; no window. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Graphics, Controls, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, tyControls.Controller, tyControls.RichEdit.Text,
  tyControls.RichEdit.Model, tyControls.RichEdit.Commands, tyControls.RichEdit.TableSel,
  tyControls.RichEdit.Layout, tyControls.RichEdit, tyControls.RichEdit.Actions, Forms, ActnList,
  LCLIntf, LMessages, tyControls.GlyphButtons, test.richedit.layoutdevice;

type
  TScreenRich = class(TTyRichEdit)
  protected
    function CreateDevice: TTyRichTextDevice; override;
    procedure InvalidateArea(const ARect: TRect); override;
    procedure WriteClipboard(const ARtf: RawByteString; const AText: string); override;
    function ClipboardFlavours: TTyRichClipFlavours; override;
    function ReadClipboardRtf: RawByteString; override;
    function ReadClipboardText: string; override;
  public
    ClipRtf: RawByteString;
    ClipText: string;
    { The parts of the window asked for since the last paint; all of it. }
    Pending: array of TRect;
    PendingAll: Boolean;
    procedure Invalidate; override;
    { A paint cycle: the asked parts drawn and put on AScreen, nothing else of it touched. }
    procedure ShowFrame(AScreen: TBGRABitmap);
    { What a full repaint draws. }
    procedure FullFrame(ABitmap: TBGRABitmap);
    procedure Press(X, Y: Integer; AShift: TShiftState = []);
    procedure MoveTo(X, Y: Integer);
    procedure Release(X, Y: Integer);
    procedure Key(AKey: Word; AShift: TShiftState = []);
    function Pressed: Boolean;
  end;

  TTyRichTableScreenTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FRich: TScreenRich;
    FScreen: TBGRABitmap;
    FSteps: Integer;
    procedure MakeTable(ARows, ACols: Integer);
    function CellStart(ARow, ACol: Integer): TTyRichPos;
    function CellText(ARow, ACol: Integer): string;
    function TextPoint(ARow, ACol, AChar: Integer): TPoint;
    function ZonePoint(ARow, ACol: Integer): TPoint;
    function RowCount: Integer;
    procedure CheckRange(const AMsg: string; R0, C0, R1, C1: Integer);
    { The screen after a paint cycle against a full repaint: the same pixels. }
    procedure CheckScreen(const AWhat: string);
    procedure Walk(const AWhat: string; const A, B: TPoint; ASteps: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDraggingOverCellsShowsWhatAFullRepaintDraws;
    procedure TestAPressBesideTheSelectedCellsSelectsAnew;
    procedure TestCutAndPasteOfCellsByTheKeys;
    procedure TestADragKeepsGoingWhenAnActionTurnsAButtonOff;
    procedure TestCellsSelectedInsideAnEditBlock;
  end;

implementation

{ ---- the control ---- }

function TScreenRich.CreateDevice: TTyRichTextDevice;
begin
  Result := TTyRichTestDevice.Create;
end;

procedure TScreenRich.InvalidateArea(const ARect: TRect);
begin
  SetLength(Pending, Length(Pending) + 1);
  Pending[High(Pending)] := ARect;
  inherited InvalidateArea(ARect);
end;

procedure TScreenRich.Invalidate;
begin
  PendingAll := True;
  inherited Invalidate;
end;

procedure TScreenRich.WriteClipboard(const ARtf: RawByteString; const AText: string);
begin
  ClipRtf := ARtf;
  ClipText := AText;
end;

function TScreenRich.ClipboardFlavours: TTyRichClipFlavours;
begin
  Result := [];
  if ClipRtf <> '' then Include(Result, rcfRtf);
  if ClipText <> '' then Include(Result, rcfText);
end;

function TScreenRich.ReadClipboardRtf: RawByteString;
begin
  Result := ClipRtf;
end;

function TScreenRich.ReadClipboardText: string;
begin
  Result := ClipText;
end;

procedure TScreenRich.ShowFrame(AScreen: TBGRABitmap);
var
  rects: array of TRect;
  clip, r: TRect;
  frame: TBGRABitmap;
  i, x, y, n: Integer;
begin
  // (a paint may ask for more: the widgetset paints again)
  for n := 1 to 4 do
  begin
    if PendingAll then rects := [Rect(0, 0, Width, Height)]
    else rects := Copy(Pending, 0, Length(Pending));
    Pending := nil;
    PendingAll := False;
    if Length(rects) = 0 then Exit;
    clip := Rect(0, 0, 0, 0);
    for i := 0 to High(rects) do
      if IntersectRect(r, rects[i], Rect(0, 0, Width, Height)) then
        if IsRectEmpty(clip) then clip := r else UnionRect(clip, clip, r);
    if IsRectEmpty(clip) then Continue;
    // what the paint does not draw shows as magenta: never on a screen that is right
    frame := TBGRABitmap.Create(Width, Height, BGRA(255, 0, 255, 255));
    try
      // the window's paint: its clip is the asked region's box
      PaintArea(frame.Canvas, Rect(0, 0, Width, Height), clip, Font.PixelsPerInch, True);
      // the region alone reaches the screen
      for i := 0 to High(rects) do
        if IntersectRect(r, rects[i], Rect(0, 0, Width, Height)) then
          for y := r.Top to r.Bottom - 1 do
            for x := r.Left to r.Right - 1 do
              AScreen.SetPixel(x, y, frame.GetPixel(x, y));
    finally
      frame.Free;
    end;
  end;
end;

procedure TScreenRich.FullFrame(ABitmap: TBGRABitmap);
begin
  InvalidateSurface;
  Pending := nil;
  PendingAll := False;
  PaintArea(ABitmap.Canvas, Rect(0, 0, Width, Height), Rect(0, 0, Width, Height),
    Font.PixelsPerInch, True);
  Pending := nil;
  PendingAll := False;
end;

procedure TScreenRich.Press(X, Y: Integer; AShift: TShiftState);
begin
  MouseMove(AShift, X, Y);
  MouseDown(mbLeft, AShift + [ssLeft], X, Y);
end;

procedure TScreenRich.MoveTo(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure TScreenRich.Release(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TScreenRich.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

function TScreenRich.Pressed: Boolean;
begin
  Result := DragPending;
end;

{ ---- the fixture ---- }

procedure TTyRichTableScreenTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FRich := TScreenRich.Create(nil);
  FRich.Controller := FCtl;
  FRich.Font.PixelsPerInch := 96;
  FRich.SetBounds(0, 0, 600, 400);
  FScreen := TBGRABitmap.Create(600, 400, BGRA(0, 255, 0, 255));
  FSteps := 0;
end;

procedure TTyRichTableScreenTest.TearDown;
begin
  FreeAndNil(FScreen);
  FreeAndNil(FRich);
  FreeAndNil(FCtl);
end;

// a paragraph, a table of ARows x ACols cells "r<row>c<col>", a paragraph; the screen shown
procedure TTyRichTableScreenTest.MakeTable(ARows, ACols: Integer);
var
  d: TTyRichDocument;
  r, c, f, l: Integer;
begin
  FRich.Lines.Text := 'before' + LineEnding + 'after';
  d := FRich.Document;
  AssertTrue('a table', d.Execute(TTyRichInsertTable.Create(d.Text.ParaStart(1), ARows, ACols,
    1200 * ACols)));
  for r := ARows - 1 downto 0 do
    for c := ACols - 1 downto 0 do
    begin
      d.TableCellParas(1, r, c, f, l);
      d.Execute(TTyRichInsertText.Create(d.Text.ParaStart(f), Format('r%dc%d', [r, c])));
    end;
  d.ClearUndo;
  FRich.UpdateView;
  FRich.PendingAll := True;
  CheckScreen('the table shown');
end;

function TTyRichTableScreenTest.CellStart(ARow, ACol: Integer): TTyRichPos;
var
  f, l: Integer;
begin
  AssertTrue('the cell', FRich.Document.TableCellParas(1, ARow, ACol, f, l));
  Result := FRich.Document.Text.ParaStart(f);
end;

function TTyRichTableScreenTest.CellText(ARow, ACol: Integer): string;
var
  f, l: Integer;
  t: TTyRichText;
begin
  AssertTrue('the cell', FRich.Document.TableCellParas(1, ARow, ACol, f, l));
  t := FRich.Document.Text;
  Result := t.GetText(t.ParaStart(f), t.ParaStart(l) + t.ParaLength(l) - t.ParaStart(f));
end;

// inside character AChar of the cell's text, on its line
function TTyRichTableScreenTest.TextPoint(ARow, ACol, AChar: Integer): TPoint;
var
  r: TRect;
begin
  r := FRich.PositionRect(CellStart(ARow, ACol) + AChar, False);
  Result := Point(r.Left + 2, (r.Top + r.Bottom) div 2);
end;

// just inside the cell's left edge, past the edge's band: the cell's zone
function TTyRichTableScreenTest.ZonePoint(ARow, ACol: Integer): TPoint;
var
  r: TRect;
begin
  r := FRich.PositionRect(CellStart(ARow, ACol), False);
  // (the text starts 7 px into the cell)
  Result := Point(r.Left - 7 + 4, (r.Top + r.Bottom) div 2);
end;

function TTyRichTableScreenTest.RowCount: Integer;
var
  info: TTyRichTableInfo;
begin
  AssertTrue('a table', FRich.Document.TableInfoAt(1, info));
  Result := info.RowCount;
end;

procedure TTyRichTableScreenTest.CheckRange(const AMsg: string; R0, C0, R1, C1: Integer);
var
  g: TTyRichCellRange;
begin
  g := FRich.SelectedCells;
  AssertTrue(AMsg + ': cells', g.InTable);
  AssertEquals(AMsg + ': row 0', R0, g.Row0);
  AssertEquals(AMsg + ': col 0', C0, g.Col0);
  AssertEquals(AMsg + ': row 1', R1, g.Row1);
  AssertEquals(AMsg + ': col 1', C1, g.Col1);
end;

procedure TTyRichTableScreenTest.CheckScreen(const AWhat: string);
var
  full: TBGRABitmap;
  x, y, n, x0, y0, x1, y1: Integer;
  a, b: TBGRAPixel;
begin
  Inc(FSteps);
  FRich.ShowFrame(FScreen);
  full := TBGRABitmap.Create(FRich.Width, FRich.Height, BGRA(0, 0, 255, 255));
  try
    FRich.FullFrame(full);
    n := 0;
    x0 := MaxInt; y0 := MaxInt; x1 := -1; y1 := -1;
    for y := 0 to full.Height - 1 do
      for x := 0 to full.Width - 1 do
      begin
        a := FScreen.GetPixel(x, y);
        b := full.GetPixel(x, y);
        if (a.red <> b.red) or (a.green <> b.green) or (a.blue <> b.blue) then
        begin
          Inc(n);
          x0 := Math.Min(x0, x); y0 := Math.Min(y0, y);
          x1 := Math.Max(x1, x); y1 := Math.Max(y1, y);
        end;
      end;
    if n > 0 then
      Fail(Format('step %d, %s: %d pixels on the screen are not what a full repaint draws ' +
        '(in %d,%d .. %d,%d)', [FSteps, AWhat, n, x0, y0, x1, y1]));
  finally
    full.Free;
  end;
end;

// the pointer from A to B (held), in ASteps moves, the screen checked after each
procedure TTyRichTableScreenTest.Walk(const AWhat: string; const A, B: TPoint; ASteps: Integer);
var
  i: Integer;
begin
  for i := 1 to ASteps do
  begin
    FRich.MoveTo(A.X + (B.X - A.X) * i div ASteps, A.Y + (B.Y - A.Y) * i div ASteps);
    CheckScreen(Format('%s, move %d of %d', [AWhat, i, ASteps]));
  end;
end;

{ ---- the walks ---- }

{ A drag from a cell's zone (A1) down and right to C4 makes the rectangle A1:C4: every cell of
  it is on the screen as selected at every move - the rows above the pointer's too, which no
  character between the ends changes (#257: a staircase A1:A4, B2:B4, C3:C4 stayed). On below
  the table and back, a drag over text into other cells, Shift+arrows: the same. }
procedure TTyRichTableScreenTest.TestDraggingOverCellsShowsWhatAFullRepaintDraws;
var
  a, b, c: TPoint;
begin
  MakeTable(5, 4);
  // the zone's drag
  a := ZonePoint(0, 0);
  FRich.Press(a.X, a.Y);
  CheckRange('a press in A1''s zone', 0, 0, 0, 0);
  CheckScreen('A1 pressed');
  b := TextPoint(3, 2, 2);
  Walk('down and right to C4', a, b, 12);
  CheckRange('dragged to C4', 0, 0, 3, 2);
  // below the table and back up
  c := Point(b.X, FRich.PositionRect(FRich.Document.Text.Length, False).Bottom + 8);
  Walk('below the table', b, c, 3);
  Walk('back into B3', c, TextPoint(2, 1, 1), 4);
  CheckRange('back at B3', 0, 0, 2, 1);
  FRich.Release(TextPoint(2, 1, 1).X, TextPoint(2, 1, 1).Y);
  CheckScreen('released');
  // a drag over a cell's text, on into other cells and back
  a := TextPoint(1, 3, 0);
  FRich.Press(a.X, a.Y);
  CheckScreen('a press in D2''s text');
  Walk('over D2''s text', a, TextPoint(1, 3, 3), 3);
  Walk('into A3', TextPoint(1, 3, 3), TextPoint(2, 0, 2), 6);
  Walk('up into C1', TextPoint(2, 0, 2), TextPoint(0, 2, 1), 5);
  Walk('back into D2', TextPoint(0, 2, 1), TextPoint(1, 3, 2), 4);
  FRich.Release(TextPoint(1, 3, 2).X, TextPoint(1, 3, 2).Y);
  CheckScreen('released in D2');
  // the keys: a rectangle grown and shrunk from B2
  FRich.SelStart := CellStart(1, 1);
  FRich.SelLength := 0;
  CheckScreen('the caret in B2');
  FRich.Key(VK_DOWN, [ssShift]);
  CheckScreen('Shift+Down');
  FRich.Key(VK_DOWN, [ssShift]);
  CheckScreen('Shift+Down again');
  FRich.Key(VK_RIGHT, [ssShift]);
  FRich.Key(VK_RIGHT, [ssShift]);
  FRich.Key(VK_RIGHT, [ssShift]);
  FRich.Key(VK_RIGHT, [ssShift]);
  FRich.Key(VK_RIGHT, [ssShift]);
  CheckScreen('Shift+Right into the next column');
  FRich.Key(VK_UP, [ssShift]);
  CheckScreen('Shift+Up');
  FRich.Key(VK_UP, [ssShift]);
  FRich.Key(VK_UP, [ssShift]);
  CheckScreen('Shift+Up above the first row');
  FRich.Key(VK_LEFT);
  CheckScreen('the selection let go');
end;

{ With A1:C4 selected, a press in D2 - between the selection's ends, but not a selected cell
  - is a new selection, as anywhere outside it: a drag over D2's text selects that text and
  on into D3 the cells D2:D3 (#256: the press waited to drag A1:C4 away, nothing followed).
  A press on a selected cell still waits for a drag of them. }
procedure TTyRichTableScreenTest.TestAPressBesideTheSelectedCellsSelectsAnew;
var
  a, b: TPoint;
begin
  MakeTable(5, 4);
  a := ZonePoint(0, 0);
  b := TextPoint(3, 2, 2);
  FRich.Press(a.X, a.Y);
  FRich.MoveTo(b.X, b.Y);
  FRich.Release(b.X, b.Y);
  CheckRange('A1:C4', 0, 0, 3, 2);
  CheckScreen('A1:C4 selected');
  a := TextPoint(1, 3, 0);
  FRich.Press(a.X, a.Y);
  AssertFalse('a press in D2 waits for no drag', FRich.Pressed);
  Walk('over D2''s text', a, TextPoint(1, 3, 3), 3);
  AssertEquals('D2''s text selected: from', CellStart(1, 3), FRich.SelStart);
  AssertEquals('D2''s text selected: three characters', 3, FRich.SelLength);
  AssertFalse('a selection of text', FRich.SelectedCells.InTable);
  Walk('into D3', TextPoint(1, 3, 3), TextPoint(2, 3, 2), 3);
  CheckRange('D2:D3', 1, 3, 2, 3);
  FRich.Release(TextPoint(2, 3, 2).X, TextPoint(2, 3, 2).Y);
  CheckScreen('released');
  // a press on a selected cell: a drag of the cells may begin
  a := ZonePoint(0, 0);
  FRich.Press(a.X, a.Y);
  FRich.MoveTo(b.X, b.Y);
  FRich.Release(b.X, b.Y);
  a := TextPoint(1, 1, 1);
  FRich.Press(a.X, a.Y);
  AssertTrue('a press in B2 waits for a drag', FRich.Pressed);
  FRich.Release(a.X, a.Y);
  AssertEquals('let go: the caret there', 0, FRich.SelLength);
  CheckScreen('the click on B2');
end;

{ Ctrl+X over cells is Cut: the cells copied as a small table and emptied, one undo step; and
  Ctrl+V into a cell fills cell by cell, a row added where the rows run out, one undo step
  (#261: the key cut the stretch between the ends, which is refused across cells - nothing
  changed and nothing was copied). Shift+Delete cuts as Ctrl+X. On the screen at every step. }
procedure TTyRichTableScreenTest.TestCutAndPasteOfCellsByTheKeys;
begin
  MakeTable(3, 3);
  FRich.SelStart := CellStart(0, 1);
  FRich.SelLength := CellStart(1, 2) + 1 - CellStart(0, 1);
  CheckRange('B1:C2', 0, 1, 1, 2);
  CheckScreen('B1:C2 selected');
  FRich.Key(VK_X, [ssCtrl]);
  AssertEquals('copied as tabbed text', 'r0c1' + #9 + 'r0c2' + LineEnding + 'r1c1' + #9 + 'r1c2',
    FRich.ClipText);
  AssertEquals('B1 emptied', '', CellText(0, 1));
  AssertEquals('C1 emptied', '', CellText(0, 2));
  AssertEquals('B2 emptied', '', CellText(1, 1));
  AssertEquals('C2 emptied', '', CellText(1, 2));
  AssertEquals('A1 as it was', 'r0c0', CellText(0, 0));
  AssertEquals('the rows stay', 3, RowCount);
  AssertEquals('one undo step', 1, FRich.Document.UndoDepth);
  CheckScreen('after Ctrl+X');
  FRich.SelStart := CellStart(2, 1);
  FRich.SelLength := 0;
  CheckScreen('the caret in B3');
  FRich.Key(VK_V, [ssCtrl]);
  AssertEquals('B3', 'r0c1', CellText(2, 1));
  AssertEquals('C3', 'r0c2', CellText(2, 2));
  AssertEquals('B4 (a row added)', 'r1c1', CellText(3, 1));
  AssertEquals('C4', 'r1c2', CellText(3, 2));
  AssertEquals('A3 as it was', 'r2c0', CellText(2, 0));
  AssertEquals('four rows', 4, RowCount);
  AssertEquals('one more undo step', 2, FRich.Document.UndoDepth);
  CheckScreen('after Ctrl+V');
  FRich.Key(VK_Z, [ssCtrl]);
  AssertEquals('the paste undone: three rows', 3, RowCount);
  AssertEquals('the paste undone: B3', 'r2c1', CellText(2, 1));
  CheckScreen('the paste undone');
  FRich.Key(VK_Z, [ssCtrl]);
  AssertEquals('the cut undone', 'r1c2', CellText(1, 2));
  CheckScreen('the cut undone');
  // Shift+Delete: the same cut
  FRich.SelStart := CellStart(1, 0);
  FRich.SelLength := CellStart(1, 1) + 1 - CellStart(1, 0);
  CheckScreen('A2:B2 selected');
  FRich.Key(VK_DELETE, [ssShift]);
  AssertEquals('Shift+Delete copied', 'r1c0' + #9 + 'r1c1', FRich.ClipText);
  AssertEquals('A2 emptied', '', CellText(1, 0));
  AssertEquals('B2 emptied', '', CellText(1, 1));
  CheckScreen('after Shift+Delete');
end;

{ A press in a cell puts the caret in a table: at the next idle Insert Table's action turns its
  tool button off, and Windows tells the button, as it is disabled, to cancel its modes. That is
  the button's business: the rich edit keeps the mouse, and the drag goes on selecting
  (#256: the capture went with the button's cancel, the drag stopped at the press or after
  the first character - only where the document can be edited, as read-only never offers
  Insert Table). Real windows: the press, the moves and the release are window messages -
  Win32 only (elsewhere disabling a window sends no such message). }
procedure TTyRichTableScreenTest.TestADragKeepsGoingWhenAnActionTurnsAButtonOff;
var
  form: TForm;
  al: TActionList;
  act: TTyRichEditInsertTable;
  btn: TTySpeedButton;
  p: TPoint;

  function LParamOf(const Q: TPoint): LPARAM;
  begin
    Result := LPARAM((Q.Y shl 16) or (Q.X and $FFFF));
  end;

begin
  {$IFNDEF LCLWin32}
  Ignore('Win32 only: Windows sends WM_CANCELMODE to a window it disables, and the capture is a window''s');
  {$ENDIF}
  form := TForm.CreateNew(nil);
  try
    form.SetBounds(0, 0, 640, 480);
    FRich.Parent := form;
    al := TActionList.Create(form);
    act := TTyRichEditInsertTable.Create(form);
    act.ActionList := al;
    act.RichEdit := FRich;
    btn := TTySpeedButton.Create(form);
    btn.Parent := form;
    btn.SetBounds(610, 0, 24, 24);
    btn.Action := act;
    form.HandleNeeded;
    FRich.HandleNeeded;
    btn.HandleNeeded;
    MakeTable(3, 3);
    FRich.SelStart := 0;
    act.Update;
    AssertTrue('the caret before the table: Insert Table offered', btn.Enabled);
    p := TextPoint(1, 1, 0);
    SendMessage(FRich.Handle, LM_LBUTTONDOWN, MK_LBUTTON, LParamOf(p));
    AssertTrue('the press took the mouse', GetCapture = FRich.Handle);
    AssertEquals('the caret in B2', CellStart(1, 1), FRich.SelStart);
    // what the application's idle does: the actions updated
    act.Update;
    AssertFalse('in the table: Insert Table not offered', btn.Enabled);
    AssertTrue('the rich edit keeps the mouse', GetCapture = FRich.Handle);
    p := TextPoint(1, 1, 3);
    SendMessage(FRich.Handle, LM_MOUSEMOVE, MK_LBUTTON, LParamOf(p));
    AssertEquals('the drag selects on: from B2''s start', CellStart(1, 1), FRich.SelStart);
    AssertEquals('the drag selects on: three characters', 3, FRich.SelLength);
    p := TextPoint(2, 2, 1);
    SendMessage(FRich.Handle, LM_MOUSEMOVE, MK_LBUTTON, LParamOf(p));
    CheckRange('on into C3', 1, 1, 2, 2);
    SendMessage(FRich.Handle, LM_LBUTTONUP, 0, LParamOf(p));
    AssertFalse('released: the mouse let go', GetCapture = FRich.Handle);
  finally
    FRich.Parent := nil;
    form.Free;
  end;
end;

{ The selection set over cells while the document holds its changes back (BeginEdit ..
  EndEdit, the document's BeginUpdate .. EndUpdate) with no edit: after the end the cells are
  selected - the rectangle answered and painted, Delete clears them - also when the cells were
  asked for inside, where the view is behind and has no answer (that answer is not kept). }
procedure TTyRichTableScreenTest.TestCellsSelectedInsideAnEditBlock;
var
  asked: TTyRichCellRange;
begin
  MakeTable(4, 3);
  FRich.BeginEdit;
  FRich.SelStart := CellStart(0, 0);
  FRich.SelLength := CellStart(2, 2) + 1 - CellStart(0, 0);
  FRich.EndEdit;
  CheckRange('A1:C3 after EndEdit', 0, 0, 2, 2);
  CheckScreen('A1:C3 set in an edit block');
  FRich.SelStart := 0;
  CheckScreen('let go');
  // asked inside the update: no answer while the view is behind
  FRich.Document.BeginUpdate;
  FRich.SelStart := CellStart(1, 0);
  FRich.SelLength := CellStart(3, 1) + 1 - CellStart(1, 0);
  asked := FRich.SelectedCells;
  AssertTrue('inside the update', FRich.Document.Updating);
  AssertFalse('inside the update: no cells answered', asked.InTable);
  FRich.Document.EndUpdate;
  CheckRange('A2:B4 after EndUpdate', 1, 0, 3, 1);
  CheckScreen('A2:B4 set and asked in an update');
  FRich.Key(VK_DELETE);
  AssertEquals('Delete cleared A2', '', CellText(1, 0));
  AssertEquals('Delete cleared B4', '', CellText(3, 1));
  AssertEquals('Delete left A1', 'r0c0', CellText(0, 0));
  AssertEquals('Delete left C2', 'r1c2', CellText(1, 2));
  CheckScreen('after Delete');
end;

initialization
  RegisterTest(TTyRichTableScreenTest);

end.
