unit test.grid.alwaysshow;
{$mode objfpc}{$H+}

{ #462: goAlwaysShowEditor on the string grid and dgAlwaysShowEditor on the DB grid -- the cell
  editor stays open on the cursor's cell while the grid has the focus.

  TGridAlwaysShowTest runs headless. Without a shown form nothing holds the focus, so it covers
  what does not ask for one: an open edit that follows the cursor (it held the focus and
  closing it handed it away), Esc / Enter / Tab in the editor, the cells that get no editor,
  the ellipsis button left free, the option's bit. TGridAlwaysShowFocusTest shows the form
  (off screen) and drives the real focus: the editor opens when the focus comes to the grid,
  never takes it from outside, and follows a real click. TDBGridAlwaysShowTest: the DB grid
  maps the option, leaves a visited record browsing until the first change, and keeps the
  editor on the record a move ends on. }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, StdCtrls, LCLType, LCLIntf, LMessages, DB, DBGrids,
  fpcunit, testregistry,
  tyControls.Types, tyControls.Columns, tyControls.Edit, tyControls.Grid, tyControls.DB.Grid,
  dbfixtures;

type
  TAlwaysGrid = class(TTyStringGrid)
  public
    function EditorText: string;
    procedure TypeInEditor(const S: string);
    function KeyTo(AChild: TWinControl; AKey: Word): Boolean;
    function EditorBox: TRect;
    procedure PressInEditor(AKey: Word; AShift: TShiftState);
    function EllipsisBox(ACol, ARow: Integer): TRect;
    function CellBox(ACol, ARow: Integer): TRect;
  end;

  TGridAlwaysShowTest = class(TTestCase)
  private
    FForm: TForm;
    FGrid: TAlwaysGrid;
    procedure Build(ACols, ARows: Integer);
    procedure NoEditOnColumn2(Sender: TObject; ACol, ARow: Integer; var ACanEdit: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheOptionIsOffAndAppendedLast;
    procedure TestTheEditorFollowsTheCursor;
    procedure TestWithoutTheOptionTheEditorStaysClosed;
    procedure TestNoEditorWhereTheCellCannotBeEdited;
    procedure TestNoEditorOnACheckBoxCell;
    procedure TestReadOnlyTurnsItOff;
    procedure TestEscDropsTheTypingAndStaysOpen;
    procedure TestEnterWritesAndGoesOnEditing;
    procedure TestTabGoesOnEditingInTheNextCell;
    procedure TestTheEllipsisButtonStaysFree;
    procedure TestArrowsAtTheEndsOfTheTextMoveTheCell;
  end;

  TGridAlwaysShowFocusTest = class(TTestCase)
  private
    FForm: TForm;
    FPark: TTyEdit;
    FGrid: TAlwaysGrid;
    procedure ClickCell(ACol, ARow: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheFocusComingInOpensTheEditor;
    procedure TestNoEditorWhileTheFocusIsOutside;
    procedure TestAClickOpensTheEditorOnTheClickedCell;
    procedure TestAnArrowOffAReadOnlyCellOpensTheNext;
    procedure TestTheFocusLeavingWritesAndCloses;
  end;

  TAlwaysDBGrid = class(TTyDBGrid)
  public
    function EditorText: string;
    procedure SetEditorText(const S: string);
    function ChildArrow(AKey: Word): Boolean;
    procedure PressKeyInEditor(AKey: Word);
    procedure OpenAlwaysShown;
    procedure MoveTheBar(APosition: Integer);
  end;

  TDBGridAlwaysShowTest = class(TTestCase)
  private
    FForm: TForm;
    FRows: TDbRowsFixture;
    FGrid: TAlwaysDBGrid;
    function DS: TDataSet;
    function NameCol: Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheOptionReachesTheStringGrid;
    procedure TestRowSelectDropsIt;
    procedure TestAVisitedRecordStaysBrowsing;
    procedure TestTheFirstChangeEditsTheRecord;
    procedure TestTheEditorFollowsTheRecord;
    procedure TestNoEditorWhenTheSourceDoesNotAutoEdit;
    procedure TestTheBarTakesTheEditorAlong;
    procedure TestAMoveFromCodeKeepsTheEditor;
    procedure TestAPostFromCodeBringsTheEditorBack;
  end;

implementation

uses
  test.db.edits;

{ ---- TAlwaysGrid ---- }

function TAlwaysGrid.EditorText: string;
begin
  Result := '';
  if EditorControl is TTyEdit then Result := TTyEdit(EditorControl).Text;
end;

procedure TAlwaysGrid.TypeInEditor(const S: string);
begin
  if EditorControl is TTyEdit then TTyEdit(EditorControl).Text := S;
end;

function TAlwaysGrid.KeyTo(AChild: TWinControl; AKey: Word): Boolean;
begin
  Result := AChild.Perform(CN_KEYDOWN, AKey, 0) <> 0;
  if not Result then Result := AChild.Perform(LM_KEYDOWN, AKey, 0) <> 0;
end;

function TAlwaysGrid.EditorBox: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if EditorControl <> nil then Result := EditorControl.BoundsRect;
end;

procedure TAlwaysGrid.PressInEditor(AKey: Word; AShift: TShiftState);
var
  k: Word;
  ed: TWinControl;
begin
  k := AKey;
  ed := InplaceEditor;
  if (ed <> nil) and Assigned(TTyEdit(ed).OnKeyDown) then TTyEdit(ed).OnKeyDown(ed, k, AShift);
end;

function TAlwaysGrid.EllipsisBox(ACol, ARow: Integer): TRect;
begin
  Result := EllipsisRect(ACol, ARow);
end;

function TAlwaysGrid.CellBox(ACol, ARow: Integer): TRect;
begin
  Result := CellVisibleRect(ACol, ARow);
end;

{ ---- TGridAlwaysShowTest ---- }

procedure TGridAlwaysShowTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 500);
end;

procedure TGridAlwaysShowTest.TearDown;
begin
  FreeAndNil(FForm);
  FGrid := nil;
end;

procedure TGridAlwaysShowTest.Build(ACols, ARows: Integer);
var
  i, r: Integer;
  c: TTyColumn;
begin
  FGrid := TAlwaysGrid.Create(FForm);
  FGrid.Parent := FForm;
  FGrid.Font.PixelsPerInch := 96;
  FGrid.SetBounds(0, 0, 420, 240);
  for i := 0 to ACols - 1 do
  begin
    c := FGrid.Header.Columns.Add as TTyColumn;
    c.Width := 90;
    c.Text := 'C' + IntToStr(i);
  end;
  FGrid.RowCount := ARows;
  for r := 0 to ARows - 1 do
    for i := 0 to ACols - 1 do
      FGrid.Cells[i, r] := Format('%d.%d', [i, r]);
end;

procedure TGridAlwaysShowTest.NoEditOnColumn2(Sender: TObject; ACol, ARow: Integer;
  var ACanEdit: Boolean);
begin
  if ACol = 2 then ACanEdit := False;
end;

{ Off by default -- a form written before it behaves as before -- and appended at the end of
  the set, where an option has to go (test.grid.options pins every ordinal). }
procedure TGridAlwaysShowTest.TestTheOptionIsOffAndAppendedLast;
begin
  Build(2, 3);
  AssertFalse('off on a new grid', goAlwaysShowEditor in FGrid.Options);
  AssertFalse('not in the defaults', goAlwaysShowEditor in TyDefaultGridOptions);
  AssertFalse('so nothing keeps an editor open', FGrid.EditorAlwaysShown);
  AssertEquals('the last member', Ord(High(TTyGridOption)), Ord(goAlwaysShowEditor));
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('on: it keeps one open', FGrid.EditorAlwaysShown);
  AssertTrue('and reads back', goAlwaysShowEditor in FGrid.Options);
end;

{ The edit open on a cell goes with the cursor: Row moves it, and the editor opens on the new
  cell with that cell's text. Mutation: MoveCursor without ShowAlwaysShownEditor. }
procedure TGridAlwaysShowTest.TestTheEditorFollowsTheCursor;
begin
  Build(3, 6);
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  FGrid.Row := 3;
  AssertTrue('still editing after the move', FGrid.Editing);
  AssertEquals('on the new row', 3, FGrid.Row);
  AssertEquals('the editor shows the new cell', '1.3', FGrid.EditorText);
  FGrid.Col := 0;
  AssertTrue('and after a move sideways', FGrid.Editing);
  AssertEquals('the editor shows that cell', '0.3', FGrid.EditorText);
  AssertTrue('the editor sits on its cell',
    EqualRect(FGrid.EditorBox, FGrid.CellBox(0, 3)));
end;

{ The option off, a move closes the edit as it always did. }
procedure TGridAlwaysShowTest.TestWithoutTheOptionTheEditorStaysClosed;
begin
  Build(3, 6);
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  FGrid.Row := 3;
  AssertFalse('the move closed it', FGrid.Editing);
end;

{ A cell the host refuses (OnCanEditCell) and a read-only column get no editor; the edit that
  followed the cursor there ends. Mutation: ShowAlwaysShownEditor without the CanEditCell
  path (BeginEdit asks it) is covered by the refusal itself. }
procedure TGridAlwaysShowTest.TestNoEditorWhereTheCellCannotBeEdited;
begin
  Build(4, 6);
  (FGrid.Header.Columns.Items[3] as TTyGridColumn).ReadOnly := True;
  FGrid.OnCanEditCell := @NoEditOnColumn2;
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  FGrid.Col := 2;
  AssertFalse('a cell OnCanEditCell refuses: no editor', FGrid.Editing);
  AssertTrue('setup again', FGrid.BeginEdit(1, 1));
  FGrid.Col := 3;
  AssertFalse('a read-only column: no editor', FGrid.Editing);
end;

{ A check box toggles on a click; opening its "editor" would toggle it on every visit.
  Mutation: drop gekCheckBox from the kinds ShowAlwaysShownEditor leaves alone. }
procedure TGridAlwaysShowTest.TestNoEditorOnACheckBoxCell;
begin
  Build(3, 6);
  (FGrid.Header.Columns.Items[2] as TTyGridColumn).EditorKind := gekCheckBox;
  FGrid.Cells[2, 1] := '';
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  FGrid.Col := 2;
  AssertFalse('the check box cell: no editor', FGrid.Editing);
  AssertFalse('and it was not toggled by the visit', FGrid.CellChecked(2, 1));
end;

{ ReadOnly (= Options without goEditing) keeps nothing open. Mutation: EditorAlwaysShown
  without "not FReadOnly". }
procedure TGridAlwaysShowTest.TestReadOnlyTurnsItOff;
begin
  Build(3, 6);
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  FGrid.ReadOnly := True;
  AssertFalse('a read-only grid keeps no editor open', FGrid.EditorAlwaysShown);
  FGrid.ReadOnly := False;
  AssertTrue('editable again', FGrid.EditorAlwaysShown);
end;

{ Esc drops what was typed; the editor that stays shows the cell's value again. Mutation: the
  Esc branch of EditorKeyDown without ShowAlwaysShownEditor. }
procedure TGridAlwaysShowTest.TestEscDropsTheTypingAndStaysOpen;
var
  ed: TWinControl;
begin
  Build(3, 6);
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  ed := FGrid.InplaceEditor;
  FGrid.TypeInEditor('typed');
  FGrid.KeyTo(ed, VK_ESCAPE);
  AssertEquals('the cell kept its value', '1.1', FGrid.Cells[1, 1]);
  AssertTrue('the editor is open again', FGrid.Editing);
  AssertEquals('showing the cell', '1.1', FGrid.EditorText);
  AssertEquals('on the same cell', 1, FGrid.Row);
end;

{ Enter writes the cell and the edit goes on a row down; on the last row it stays there.
  Mutation: the Enter branch without its ShowAlwaysShownEditor (the last row). }
procedure TGridAlwaysShowTest.TestEnterWritesAndGoesOnEditing;
var
  ed: TWinControl;
begin
  Build(3, 3);
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  ed := FGrid.InplaceEditor;
  FGrid.TypeInEditor('new');
  FGrid.KeyTo(ed, VK_RETURN);
  AssertEquals('written', 'new', FGrid.Cells[1, 1]);
  AssertEquals('a row down', 2, FGrid.Row);
  AssertTrue('editing there', FGrid.Editing);
  AssertEquals('showing that cell', '1.2', FGrid.EditorText);
  ed := FGrid.InplaceEditor;
  FGrid.TypeInEditor('last');
  FGrid.KeyTo(ed, VK_RETURN);
  AssertEquals('the last row written', 'last', FGrid.Cells[1, 2]);
  AssertEquals('no row below: the cursor stays', 2, FGrid.Row);
  AssertTrue('and the editor is open on it again', FGrid.Editing);
end;

{ Tab writes and the edit goes on in the next cell. Mutation: ChildKey's Tab without its
  ShowAlwaysShownEditor (the grid has no focus here to open one by). }
procedure TGridAlwaysShowTest.TestTabGoesOnEditingInTheNextCell;
var
  ed: TWinControl;
begin
  Build(3, 3);
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(0, 0));
  ed := FGrid.InplaceEditor;
  FGrid.TypeInEditor('a');
  AssertTrue('Tab is the grid''s', FGrid.KeyTo(ed, VK_TAB));
  AssertEquals('written', 'a', FGrid.Cells[0, 0]);
  AssertEquals('the next column', 1, FGrid.Col);
  AssertTrue('editing there', FGrid.Editing);
  AssertEquals('showing that cell', '1.0', FGrid.EditorText);
end;

{ The editor that stays open leaves a gekEllipsis cell its '…' button: covered, the button of
  the cell the user is on could never be clicked. Mutation: WidenEditorRect without the
  ellipsis carve-out. }
procedure TGridAlwaysShowTest.TestTheEllipsisButtonStaysFree;
var
  btn, box: TRect;
begin
  Build(3, 3);
  (FGrid.Header.Columns.Items[1] as TTyGridColumn).EditorKind := gekEllipsis;
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  btn := FGrid.EllipsisBox(1, 1);
  box := FGrid.EditorBox;
  AssertFalse('setup: the cell has a button', IsRectEmpty(btn));
  AssertTrue('the editor ends before the button', box.Right <= btn.Left);
  AssertEquals('and starts where the cell does', FGrid.CellBox(1, 1).Left, box.Left);
end;

{ The grid's moves come through the editor it keeps open, as VCL's in-place editor sends them
  on: Left at the start of the text and Right at its end move the cell, inside the text they
  move the caret; PgDn pages. Mutation: ForwardsToTheGrid answering False. }
procedure TGridAlwaysShowTest.TestArrowsAtTheEndsOfTheTextMoveTheCell;
var
  ed: TTyEdit;
begin
  Build(3, 30);
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: editing', FGrid.BeginEdit(1, 1));
  ed := FGrid.InplaceEditor as TTyEdit;
  ed.SelLength := 0;
  ed.SelStart := 1;
  FGrid.PressInEditor(VK_LEFT, []);
  AssertEquals('inside the text Left stays the editor''s', 1, FGrid.Col);
  ed.SelLength := 0;
  ed.SelStart := 0;
  FGrid.PressInEditor(VK_LEFT, []);
  AssertEquals('at its start Left moves the cell', 0, FGrid.Col);
  AssertTrue('editing there', FGrid.Editing);
  ed := FGrid.InplaceEditor as TTyEdit;
  ed.SelLength := 0;
  ed.SelStart := Length(ed.Text);
  FGrid.PressInEditor(VK_RIGHT, []);
  AssertEquals('at its end Right moves the cell', 1, FGrid.Col);
  AssertTrue('editing there too', FGrid.Editing);
  FGrid.PressInEditor(VK_NEXT, []);
  AssertTrue('PgDn pages', FGrid.Row > 1);
  AssertTrue('editing on the row it reached', FGrid.Editing);
  AssertEquals('that row''s cell', Format('1.%d', [FGrid.Row]), FGrid.EditorText);
end;

{ ---- TGridAlwaysShowFocusTest: the real focus, on a shown form ---- }

procedure TGridAlwaysShowFocusTest.SetUp;
var
  i, r: Integer;
  c: TTyColumn;
begin
  Forms.Application.Initialize;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 640, 480);
  FForm.Visible := True;
  FForm.HandleNeeded;
  FPark := TTyEdit.Create(FForm);
  FPark.Parent := FForm;
  FPark.SetBounds(8, 8, 160, 26);
  FPark.HandleNeeded;
  FGrid := TAlwaysGrid.Create(FForm);
  FGrid.Parent := FForm;
  FGrid.Font.PixelsPerInch := 96;
  FGrid.SetBounds(8, 60, 420, 260);
  for i := 0 to 2 do
  begin
    c := FGrid.Header.Columns.Add as TTyColumn;
    c.Width := 100;
    c.Text := 'C' + IntToStr(i);
  end;
  FGrid.RowCount := 5;
  for r := 0 to 4 do
    for i := 0 to 2 do
      FGrid.Cells[i, r] := Format('%d.%d', [i, r]);
  FGrid.HandleNeeded;
  FPark.SetFocus;
  Forms.Application.ProcessMessages;
end;

procedure TGridAlwaysShowFocusTest.TearDown;
begin
  FreeAndNil(FForm);
  FPark := nil;
  FGrid := nil;
end;

procedure TGridAlwaysShowFocusTest.ClickCell(ACol, ARow: Integer);
var
  r: TRect;
  lp: PtrInt;
begin
  r := FGrid.CellBox(ACol, ARow);
  lp := PtrInt((((r.Top + r.Bottom) div 2) shl 16) or (((r.Left + r.Right) div 2) and $FFFF));
  SendMessage(FGrid.Handle, LM_LBUTTONDOWN, MK_LBUTTON, lp);
  SendMessage(FGrid.Handle, LM_LBUTTONUP, 0, lp);
  Forms.Application.ProcessMessages;
end;

{ The focus coming to the grid opens the editor on the cursor's cell, and the editor takes it.
  Mutation: DoEnter without ShowAlwaysShownEditor. }
procedure TGridAlwaysShowFocusTest.TestTheFocusComingInOpensTheEditor;
begin
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  AssertTrue('setup: the park holds the focus', GetFocus = FPark.Handle);
  FGrid.Row := 2;
  FGrid.SetFocus;
  Forms.Application.ProcessMessages;
  AssertTrue('editing', FGrid.Editing);
  AssertEquals('on the cursor''s cell', '0.2', FGrid.EditorText);
  AssertTrue('the editor holds the focus', GetFocus = FGrid.InplaceEditor.Handle);
end;

{ Turned on, or the cursor moved, while the focus is elsewhere: nothing opens, and the focus
  stays where it is. Mutation: ShowAlwaysShownEditor without its focus test. }
procedure TGridAlwaysShowFocusTest.TestNoEditorWhileTheFocusIsOutside;
begin
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  FGrid.Row := 3;
  Forms.Application.ProcessMessages;
  AssertFalse('no editor while the focus is outside', FGrid.Editing);
  AssertTrue('the focus stayed outside', GetFocus = FPark.Handle);
end;

{ A real click on a cell from outside: the editor opens on the cell clicked (not on the one
  the cursor left) and holds the focus. Mutation: MouseUp without ShowAlwaysShownEditor. }
procedure TGridAlwaysShowFocusTest.TestAClickOpensTheEditorOnTheClickedCell;
begin
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  ClickCell(1, 3);
  AssertEquals('the cursor went to the cell', 3, FGrid.Row);
  AssertEquals('its column', 1, FGrid.Col);
  AssertTrue('editing', FGrid.Editing);
  AssertEquals('the cell clicked', '1.3', FGrid.EditorText);
  AssertTrue('the editor holds the focus', GetFocus = FGrid.InplaceEditor.Handle);
  ClickCell(2, 1);
  AssertTrue('a second click: still editing', FGrid.Editing);
  AssertEquals('on that cell', '2.1', FGrid.EditorText);
end;

{ On a read-only cell the grid holds the focus itself; an arrow off it opens the editor on
  the cell it reaches. Mutation: MoveCursor without ShowAlwaysShownEditor. }
procedure TGridAlwaysShowFocusTest.TestAnArrowOffAReadOnlyCellOpensTheNext;
var
  k: Word;
begin
  (FGrid.Header.Columns.Items[0] as TTyGridColumn).ReadOnly := True;
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  FGrid.Col := 0;
  FGrid.Row := 1;
  FGrid.SetFocus;
  Forms.Application.ProcessMessages;
  AssertFalse('setup: no editor on the read-only cell', FGrid.Editing);
  AssertTrue('setup: the grid holds the focus', GetFocus = FGrid.Handle);
  k := VK_RIGHT;
  SendMessage(FGrid.Handle, LM_KEYDOWN, k, 0);
  SendMessage(FGrid.Handle, LM_KEYUP, k, 0);
  Forms.Application.ProcessMessages;
  AssertEquals('the cursor went right', 1, FGrid.Col);
  AssertTrue('editing the cell it reached', FGrid.Editing);
  AssertEquals('that cell', '1.1', FGrid.EditorText);
end;

{ The focus leaving the grid writes the edit and closes it, as without the option. }
procedure TGridAlwaysShowFocusTest.TestTheFocusLeavingWritesAndCloses;
begin
  FGrid.Options := FGrid.Options + [goAlwaysShowEditor];
  FGrid.SetFocus;
  Forms.Application.ProcessMessages;
  AssertTrue('setup: editing', FGrid.Editing);
  FGrid.TypeInEditor('kept');
  FPark.SetFocus;
  Forms.Application.ProcessMessages;
  AssertFalse('closed', FGrid.Editing);
  AssertEquals('written', 'kept', FGrid.Cells[0, 0]);
  AssertTrue('the focus is where it went', GetFocus = FPark.Handle);
end;

{ ---- TAlwaysDBGrid ---- }

function TAlwaysDBGrid.EditorText: string;
begin
  Result := InlineEditor.Text;
end;

procedure TAlwaysDBGrid.SetEditorText(const S: string);
begin
  InlineEditor.Text := S;
end;

function TAlwaysDBGrid.ChildArrow(AKey: Word): Boolean;
var
  msg: TLMKey;
begin
  FillChar(msg{%H-}, SizeOf(msg), 0);
  msg.Msg := LM_KEYDOWN;
  msg.CharCode := AKey;
  Result := ChildKey(msg);
end;

{ The editor's own OnKeyDown, the wire a key pressed in it really takes. }
procedure TAlwaysDBGrid.PressKeyInEditor(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  if Assigned(InlineEditor.OnKeyDown) then InlineEditor.OnKeyDown(InlineEditor, k, []);
end;

procedure TAlwaysDBGrid.MoveTheBar(APosition: Integer);
begin
  DoVScroll(APosition);
end;

{ What the focus coming to the grid does; headless nothing holds a focus to come in by. }
procedure TAlwaysDBGrid.OpenAlwaysShown;
begin
  ShowAlwaysShownEditor(True);
end;

{ ---- TDBGridAlwaysShowTest ---- }

procedure TDBGridAlwaysShowTest.SetUp;
begin
  NeedDBWidgetSet;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 500);
  FRows := NewRowsFixture(nil);
  FGrid := TAlwaysDBGrid.Create(FForm);
  FGrid.Font.PixelsPerInch := 96;
  FGrid.Parent := FForm;
  FGrid.SetBounds(0, 0, 520, 260);
  FGrid.DataSource := FRows.Src;
end;

procedure TDBGridAlwaysShowTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FRows);
  FGrid := nil;
end;

function TDBGridAlwaysShowTest.DS: TDataSet;
begin
  Result := FRows.DS;
end;

function TDBGridAlwaysShowTest.NameCol: Integer;
var
  i: Integer;
begin
  for i := 0 to FGrid.Columns.Count - 1 do
    if SameText(FGrid.Columns[i].FieldName, 'Name') then Exit(i);
  Result := -1;
end;

{ dgAlwaysShowEditor is the string grid's goAlwaysShowEditor. Mutation: ApplyOptions without
  the Put. }
procedure TDBGridAlwaysShowTest.TestTheOptionReachesTheStringGrid;
begin
  AssertFalse('off by default', dgAlwaysShowEditor in FGrid.Options);
  AssertFalse('nothing kept open', FGrid.EditorAlwaysShown);
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  AssertTrue('on: the grid keeps an editor open', FGrid.EditorAlwaysShown);
  FGrid.Options := FGrid.Options - [dgAlwaysShowEditor];
  AssertFalse('off again', FGrid.EditorAlwaysShown);
end;

{ LCL: a row-select grid neither edits nor keeps an editor open. }
procedure TDBGridAlwaysShowTest.TestRowSelectDropsIt;
begin
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor, dgRowSelect];
  AssertFalse('dropped from Options', dgAlwaysShowEditor in FGrid.Options);
  AssertFalse('nothing kept open', FGrid.EditorAlwaysShown);
end;

{ The editor the option opens leaves the record browsing: a record is not put in edit for
  being visited. Mutation: CanEditCell without its OpeningAlwaysShownEditor branch. }
procedure TDBGridAlwaysShowTest.TestAVisitedRecordStaysBrowsing;
begin
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  FGrid.Col := NameCol;
  FGrid.OpenAlwaysShown;
  AssertTrue('editing', FGrid.EditorMode);
  AssertEquals('the field''s text', FixRowName(1), FGrid.EditorText);
  AssertTrue('the record still browses', DS.State = dsBrowse);
end;

{ The first change puts the record in edit, and leaving it posts what was typed. Mutation:
  EditedTextChanged without its Edit. }
procedure TDBGridAlwaysShowTest.TestTheFirstChangeEditsTheRecord;
begin
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  FGrid.Col := NameCol;
  FGrid.OpenAlwaysShown;
  FGrid.SetEditorText('Zed');
  AssertTrue('the change put the record in edit', DS.State = dsEdit);
  FGrid.ChildArrow(VK_DOWN);
  AssertTrue('the move posted it', DS.State = dsBrowse);
  AssertEquals('on the next record', 2, DS.FieldByName('ID').AsInteger);
  DS.First;
  AssertEquals('what was typed was saved', 'Zed', DS.FieldByName('Name').AsString);
end;

{ The editor follows the record a move ends on -- the editor's own Down, Row from code, PgDn
  sent on from the editor -- and leaves each record browsing. Mutations: TTyCustomDBGrid.
  MoveCursor without its ShowAlwaysShownEditor (Row); DataOp without its own (PgDn). }
procedure TDBGridAlwaysShowTest.TestTheEditorFollowsTheRecord;
var
  page: Integer;
begin
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  FGrid.Col := NameCol;
  FGrid.OpenAlwaysShown;
  FGrid.ChildArrow(VK_DOWN);
  AssertTrue('the editor''s Down: editing on', FGrid.EditorMode);
  AssertEquals('the second record', FixRowName(2), FGrid.EditorText);
  AssertTrue('browsing', DS.State = dsBrowse);
  FGrid.Row := 0;
  AssertTrue('Row from code: editing on', FGrid.EditorMode);
  AssertEquals('the first record', FixRowName(1), FGrid.EditorText);
  page := FGrid.RowCount;
  FGrid.PressKeyInEditor(VK_NEXT);
  AssertTrue('PgDn from the editor: editing on', FGrid.EditorMode);
  AssertEquals('a window further', 1 + page, DS.FieldByName('ID').AsInteger);
  AssertEquals('that record', FixRowName(1 + page), FGrid.EditorText);
  AssertTrue('browsing', DS.State = dsBrowse);
end;

{ A data source that does not AutoEdit would refuse the record's Edit: no editor is kept
  open (as a refused Edit opens none). Mutation: the AutoEdit test in CanEditCell. }
procedure TDBGridAlwaysShowTest.TestNoEditorWhenTheSourceDoesNotAutoEdit;
begin
  FRows.Src.AutoEdit := False;
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  FGrid.Col := NameCol;
  FGrid.OpenAlwaysShown;
  AssertFalse('no editor', FGrid.EditorMode);
  AssertTrue('browsing', DS.State = dsBrowse);
end;

{ The record bar moves the record, and the editor goes with it. Mutation: DataOp without its
  ShowAlwaysShownEditor. }
procedure TDBGridAlwaysShowTest.TestTheBarTakesTheEditorAlong;
begin
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  FGrid.Col := NameCol;
  FGrid.OpenAlwaysShown;
  FGrid.MoveTheBar(19);
  AssertEquals('the bar moved the record', 20, DS.FieldByName('ID').AsInteger);
  AssertTrue('editing on', FGrid.EditorMode);
  AssertEquals('that record', FixRowName(20), FGrid.EditorText);
end;

{ The dataset moved by code (or a control on the same source) while the editor is open: it
  follows the record, as LCL's OnDataSetScrolled reopens it. Mutation: LinkDataSetScrolled
  without its ShowAlwaysShownEditor. }
procedure TDBGridAlwaysShowTest.TestAMoveFromCodeKeepsTheEditor;
begin
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  FGrid.Col := NameCol;
  FGrid.OpenAlwaysShown;
  DS.Next;
  AssertTrue('editing on', FGrid.EditorMode);
  AssertEquals('the record moved to', FixRowName(2), FGrid.EditorText);
  AssertTrue('browsing', DS.State = dsBrowse);
end;

{ A Post from code (a shortcut, a menu) while typing: the text is written, the record posted,
  and the editor is back on the record. Mutation: LinkUpdateData without setting
  FEditorClosedForData. }
procedure TDBGridAlwaysShowTest.TestAPostFromCodeBringsTheEditorBack;
begin
  FGrid.Options := FGrid.Options + [dgAlwaysShowEditor];
  FGrid.Col := NameCol;
  FGrid.OpenAlwaysShown;
  FGrid.SetEditorText('Zed');
  DS.Post;
  AssertTrue('posted', DS.State = dsBrowse);
  AssertEquals('what was typed', 'Zed', DS.FieldByName('Name').AsString);
  AssertTrue('editing again', FGrid.EditorMode);
  AssertEquals('showing the record', 'Zed', FGrid.EditorText);
end;

initialization
  RegisterTest(TGridAlwaysShowTest);
  RegisterTest(TGridAlwaysShowFocusTest);
  RegisterTest(TDBGridAlwaysShowTest);
end.
