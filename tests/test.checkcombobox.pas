unit test.checkcombobox;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, StdCtrls, fpcunit, testregistry,
  tyControls.ComboBox, tyControls.CheckComboBox;
type
  TCheckComboBoxTest = class(TTestCase)
  private
    FChanges, FPopupUpdates: Integer;
    procedure CountCheck(Sender: TObject; AIndex: Integer);
    procedure CountPopupUpdate(Sender: TObject);
    procedure CloseAndRaise(Sender: TObject; AIndex: Integer);
    function MakeABC: TTyCheckComboBox;
  published
    procedure TestCheckedRoundTrip;
    procedure TestCheckedTextJoinsCheckedItems;
    procedure TestEmptyTextWhenNoneChecked;
    procedure TestSeparatorApplied;
    procedure TestOutOfRangeSafe;
    procedure TestCheckStateSurvivesSort;
    procedure TestStyleLockedToDropDownList;
    procedure TestItemsUpdateDefersPaintButNotItemChange;
    procedure TestCheckAllBatchesOnlyChangedRows;
    procedure TestItemsUpdateKeepsPopupFlagsAndHighlight;
    procedure TestCheckAllReleasesBatchesWhenAHandlerClosesAndRaises;
  end;
implementation
uses Forms, tyControls.CheckListBox;

type
  TCountedCheckCombo = class(TTyCheckComboBox)
  public
    Invalidations: Integer;
    procedure Invalidate; override;
  end;

procedure TCountedCheckCombo.Invalidate;
begin
  Inc(Invalidations);
  inherited Invalidate;
end;

procedure TCheckComboBoxTest.CountCheck(Sender: TObject; AIndex: Integer);
var c: TTyCheckComboBox;
begin
  c := TTyCheckComboBox(Sender);
  AssertEquals('one event per row in order', FChanges, AIndex);
  AssertTrue('the event sees the new tick', c.Checked[AIndex]);
  AssertFalse('the next row has not changed', c.Checked[AIndex + 1]);
  if c.DroppedDown then
    AssertTrue('the popup already agrees', TTyCheckListBox(c.PopupList).Checked[AIndex]);
  Inc(FChanges);
end;

procedure TCheckComboBoxTest.CountPopupUpdate(Sender: TObject);
begin
  Inc(FPopupUpdates);
end;

procedure TCheckComboBoxTest.CloseAndRaise(Sender: TObject; AIndex: Integer);
begin
  TTyCheckComboBox(Sender).CloseUp;
  raise EAbort.Create('stop checking');
end;

procedure TCheckComboBoxTest.TestItemsUpdateDefersPaintButNotItemChange;
var c: TCountedCheckCombo; i: Integer;
begin
  c := TCountedCheckCombo.Create(nil);
  try
    for i := 0 to 499 do c.Items.Add(IntToStr(i));
    FChanges := 0;
    c.OnItemChange := @CountCheck;
    c.Invalidations := 0;
    c.Items.BeginUpdate;
    try
      c.Items.BeginUpdate;
      for i := 0 to 499 do c.Checked[i] := True;
      c.Items.EndUpdate;
      AssertEquals('all events delivered inside the batch', 500, FChanges);
      AssertEquals('no repaint at the inner EndUpdate', 0, c.Invalidations);
      c.ItemEnabled[0] := False;
    finally c.Items.EndUpdate; end;
    AssertEquals('one repaint for the whole batch', 1, c.Invalidations);
    AssertEquals('all checked', 500, c.CheckedCount);
  finally c.Free; end;
end;

procedure TCheckComboBoxTest.TestCheckAllBatchesOnlyChangedRows;
var c: TCountedCheckCombo;
begin
  c := TCountedCheckCombo.Create(nil);
  try
    c.Invalidations := 0;
    c.Items.BeginUpdate;
    c.AddItem('a', cbUnchecked); c.AddItem('b', cbUnchecked); c.AddItem('c', cbGrayed);
    c.Items.EndUpdate;
    AssertEquals('adding rows with initial states shares a repaint', 1, c.Invalidations);
    FChanges := 0;
    c.OnItemChange := @CountCheck;
    c.Invalidations := 0;
    c.CheckAll(cbChecked, False);
    AssertEquals('the two ticks share a repaint', 1, c.Invalidations);
    c.CheckAll(cbChecked, False);
    AssertEquals('nothing changed', 1, c.Invalidations);
    AssertEquals('only the two changed rows notified', 2, FChanges);
    c.Items.BeginUpdate;
    c.CheckAll(cbChecked);
    AssertEquals('the grayed row notified immediately', 3, FChanges);
    AssertEquals('CheckAll respects the outer batch', 1, c.Invalidations);
    c.Items.EndUpdate;
    AssertEquals('outer batch repaints', 2, c.Invalidations);
  finally c.Free; end;
end;

function OpenChecks(AForm: TForm): TCountedCheckCombo;
begin
  AForm.SetBounds(-4000, -4000, 300, 200);
  AForm.Visible := True;
  Result := TCountedCheckCombo.Create(AForm);
  Result.Parent := AForm;
  Result.Items.Add('a'); Result.Items.Add('b'); Result.Items.Add('c');
  Result.DropDown;
end;

procedure TCheckComboBoxTest.TestItemsUpdateKeepsPopupFlagsAndHighlight;
var form: TForm; c: TCountedCheckCombo; lst: TTyCheckListBox;
begin
  form := TForm.CreateNew(nil);
  try
    c := OpenChecks(form);
    AssertTrue('popup open', c.DroppedDown);
    lst := TTyCheckListBox(c.PopupList);
    lst.ItemIndex := 1;
    FPopupUpdates := 0;
    TStringList(lst.Items).OnChanging := @CountPopupUpdate;
    FChanges := 0;
    c.OnItemChange := @CountCheck;
    c.Items.BeginUpdate;
    c.Checked[0] := True;
    c.CheckAll(cbChecked);
    c.Items.EndUpdate;
    c.OnItemChange := nil;
    AssertEquals('popup holds flags, not combo state objects', 1, PtrInt(lst.Items.Objects[0]));
    AssertEquals('highlight stayed on b', 1, lst.ItemIndex);
    AssertEquals('one popup update', 1, FPopupUpdates);
    lst.Toggle(1);
    c.PullChecksForTest(lst);
    AssertEquals('the next toggle affects b alone', 'a, c', c.CheckedText);
    c.Items.Insert(0, 'new');
    AssertEquals('the new row is also on display', 'new', lst.Items[0]);
    AssertTrue('flags follow shifted rows', lst.Checked[1] and lst.Checked[3]);
  finally form.Free; end;
end;

procedure TCheckComboBoxTest.TestCheckAllReleasesBatchesWhenAHandlerClosesAndRaises;
var form: TForm; c: TCountedCheckCombo;
begin
  form := TForm.CreateNew(nil);
  try
    c := OpenChecks(form);
    c.OnItemChange := @CloseAndRaise;
    try
      c.CheckAll(cbChecked);
      Fail('OnItemChange exception must propagate');
    except on EAbort do ; end;
    AssertFalse('the callback closed the popup', c.DroppedDown);
    AssertEquals('only the first row changed', 'a', c.CheckedText);
    c.OnItemChange := nil;
    c.DropDown;
    FPopupUpdates := 0;
    TStringList(c.PopupList.Items).OnChanging := @CountPopupUpdate;
    c.Invalidations := 0;
    c.Checked[0] := False;
    AssertEquals('the combo batch ended', 1, c.Invalidations);
    AssertEquals('the popup batch ended', 1, FPopupUpdates);
  finally form.Free; end;
end;

function TCheckComboBoxTest.MakeABC: TTyCheckComboBox;
begin
  Result := TTyCheckComboBox.Create(nil);
  Result.Items.Add('Apple');
  Result.Items.Add('Banana');
  Result.Items.Add('Cherry');
end;

procedure TCheckComboBoxTest.TestCheckedRoundTrip;
var c: TTyCheckComboBox;
begin
  c := MakeABC;
  try
    c.Checked[0] := True;
    c.Checked[2] := True;
    AssertTrue('0 checked', c.Checked[0]);
    AssertFalse('1 unchecked', c.Checked[1]);
    AssertTrue('2 checked', c.Checked[2]);
    AssertEquals('count', 2, c.CheckedCount);
    c.Checked[0] := False;
    AssertFalse('0 now unchecked', c.Checked[0]);
    AssertEquals('count after uncheck', 1, c.CheckedCount);
  finally c.Free; end;
end;

procedure TCheckComboBoxTest.TestCheckedTextJoinsCheckedItems;
var c: TTyCheckComboBox;
begin
  c := MakeABC;
  try
    c.Checked[0] := True;
    c.Checked[2] := True;   // Apple + Cherry, in item order
    AssertEquals('joined summary', 'Apple, Cherry', c.CheckedText);
  finally c.Free; end;
end;

procedure TCheckComboBoxTest.TestEmptyTextWhenNoneChecked;
var c: TTyCheckComboBox;
begin
  c := MakeABC;
  try
    AssertEquals('empty default', '', c.CheckedText);
    c.EmptyText := '(未选)';
    AssertEquals('empty text shown', '(未选)', c.CheckedText);
    c.Checked[1] := True;
    AssertEquals('summary once checked', 'Banana', c.CheckedText);
  finally c.Free; end;
end;

procedure TCheckComboBoxTest.TestSeparatorApplied;
var c: TTyCheckComboBox;
begin
  c := MakeABC;
  try
    c.Separator := ' | ';
    c.Checked[0] := True;
    c.Checked[1] := True;
    AssertEquals('custom separator', 'Apple | Banana', c.CheckedText);
  finally c.Free; end;
end;

procedure TCheckComboBoxTest.TestOutOfRangeSafe;
var c: TTyCheckComboBox;
begin
  c := MakeABC;
  try
    c.Checked[-1] := True;   // no crash, ignored
    c.Checked[99] := True;   // no crash, ignored
    AssertFalse('negative reads false', c.Checked[-1]);
    AssertFalse('past-end reads false', c.Checked[99]);
    AssertEquals('nothing checked', 0, c.CheckedCount);
  finally c.Free; end;
end;

procedure TCheckComboBoxTest.TestCheckStateSurvivesSort;
var c: TTyCheckComboBox;
begin
  // Check state lives in Items.Objects[] so it follows the string through a sort.
  c := TTyCheckComboBox.Create(nil);
  try
    c.Items.Add('Zebra');
    c.Items.Add('Apple');
    c.Checked[0] := True;   // Zebra checked
    c.Sorted := True;       // Apple now first, Zebra last
    AssertTrue('Zebra still checked after sort', c.Checked[c.Items.IndexOf('Zebra')]);
    AssertFalse('Apple still unchecked', c.Checked[c.Items.IndexOf('Apple')]);
  finally c.Free; end;
end;

procedure TCheckComboBoxTest.TestStyleLockedToDropDownList;
var c: TTyCheckComboBox;
begin
  c := MakeABC;
  try
    AssertTrue('default pick-only', c.Style = csDropDownList);
    c.Style := csDropDown;   // must be refused
    AssertTrue('stays csDropDownList', c.Style = csDropDownList);
  finally c.Free; end;
end;

initialization
  RegisterTest(TCheckComboBoxTest);
end.
