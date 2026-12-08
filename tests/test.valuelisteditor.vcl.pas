unit test.valuelisteditor.vcl;
{$mode objfpc}{$H+}

{ #464: what a VCL TValueListEditor does that this one lacked.

  * Strings: the root rows as 'Key=Value' lines, read and written at run time, the text
    coming back byte for byte -- a line without '=' too, here and through the form file;
  * per row: EditMask (typed through the mask, an unfilled one not written, an untouched one
    not rewritten as its skeleton) and MaxLength;
  * OnGetPickList: a pick-list row's items asked as its list drops;
  * TextEditable: a pick-list row typed as text with its list one drop away, a dialog row
    typed beside its '…';
  * ItemProps: all of it set at design time, by key, streamed, applied to the rows with
    that key when they are read, added, renamed, and when an item changes. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Forms, LCLType,
  fpcunit, testregistry,
  tyControls.ListBox, tyControls.Edit, tyControls.MaskEdit, tyControls.ValueListEditor;

type
  TVclVle = class(TTyValueListEditor)
  public
    procedure ClickValue(AFlat: Integer);
    procedure Press(AKey: Word; AShift: TShiftState = []);
    procedure KeyInEditor(AEditor: TTyCustomEdit; AKey: Word; AShift: TShiftState = []);
    function Dropped: TTyListBox;
    procedure ClickDropButton;
  end;

  TValueListVclTest = class(TTestCase)
  private
    FForm: TForm;
    FVle: TVclVle;
    FAsked: Integer;
    procedure PickList(Sender: TObject; ARow: TTyValueRow; AValues: TStrings);
    function StreamText(AVle: TTyValueListEditor): string;
    procedure ReadText(AVle: TTyValueListEditor; const AText: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestStringsReadTheRows;
    procedure TestStringsWriteTheRows;
    procedure TestStringsComeBackByteForByte;
    procedure TestStringsInsertDeleteAndObjects;
    procedure TestTheFormFileKeepsALineWithoutEquals;
    procedure TestMaxLengthReachesTheEditor;
    procedure TestAMaskedRowIsTypedThroughItsMask;
    procedure TestEnterOnAnUnfilledMaskStays;
    procedure TestGetPickListGivesTheItems;
    procedure TestATypedPickListRowTakesText;
    procedure TestATypedPickListRowStillPicks;
    procedure TestADialogRowCanBeTyped;
    procedure TestItemPropsApplyByKey;
    procedure TestItemPropsAreStreamed;
    procedure TestNoItemPropsWrittenWhenEmpty;
  end;

implementation

{ ---- TVclVle ---- }

procedure TVclVle.ClickValue(AFlat: Integer);
var r: TRect; x, y: Integer;
begin
  r := ItemRect(AFlat);
  x := ClientWidth - 60;          // the value column, clear of a trailing button
  y := (r.Top + r.Bottom) div 2;
  MouseDown(mbLeft, [], x, y);
  MouseUp(mbLeft, [], x, y);
end;

procedure TVclVle.Press(AKey: Word; AShift: TShiftState);
var k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
end;

{ The editor's OnKeyDown, the wire a key pressed in it takes. }
procedure TVclVle.KeyInEditor(AEditor: TTyCustomEdit; AKey: Word; AShift: TShiftState);
var k: Word;
begin
  k := AKey;
  if Assigned(TTyEdit(AEditor).OnKeyDown) then TTyEdit(AEditor).OnKeyDown(AEditor, k, AShift);
end;

function TVclVle.Dropped: TTyListBox;
begin
  Result := DropList;
end;

{ What a click on the editor's drop chevron runs. }
procedure TVclVle.ClickDropButton;
begin
  if Assigned(InlineEditor.OnDropDown) then InlineEditor.OnDropDown(InlineEditor);
end;

{ ---- TValueListVclTest ---- }

var
  WidgetSetReady: Boolean = False;

procedure TValueListVclTest.SetUp;
begin
  if not WidgetSetReady then
  begin
    Forms.Application.Initialize;
    WidgetSetReady := True;
  end;
  FAsked := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(40, 40, 420, 320);
  FVle := TVclVle.Create(FForm);
  FVle.Parent := FForm;
  FVle.SetBounds(0, 0, 360, 260);
  FVle.Font.PixelsPerInch := 96;
  FVle.KeyColumnWidth := 120;
  { Shown: the lists drop in a window of their own. }
  FForm.Show;
  FVle.HandleNeeded;
end;

procedure TValueListVclTest.TearDown;
begin
  FreeAndNil(FForm);
  FVle := nil;
end;

procedure TValueListVclTest.PickList(Sender: TObject; ARow: TTyValueRow; AValues: TStrings);
begin
  Inc(FAsked);
  AValues.Add('Dyn-' + ARow.Key);
end;

function TValueListVclTest.StreamText(AVle: TTyValueListEditor): string;
var
  ms: TMemoryStream;
  txt: TStringStream;
begin
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    ms.WriteComponent(AVle);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    Result := txt.DataString;
  finally
    txt.Free;
    ms.Free;
  end;
end;

procedure TValueListVclTest.ReadText(AVle: TTyValueListEditor; const AText: string);
var
  ms: TMemoryStream;
  txt: TStringStream;
begin
  ms := TMemoryStream.Create;
  txt := TStringStream.Create(AText);
  try
    ObjectTextToBinary(txt, ms);
    ms.Position := 0;
    ms.ReadComponent(AVle);
  finally
    txt.Free;
    ms.Free;
  end;
end;

procedure TValueListVclTest.TestStringsReadTheRows;
begin
  FVle.AddRow('Name', 'Bob');
  FVle.AddRow('Age', '');
  AssertEquals('one line per root row', 2, FVle.Strings.Count);
  AssertEquals('Key=Value', 'Name=Bob', FVle.Strings[0]);
  AssertEquals('an empty value keeps its =', 'Age=', FVle.Strings[1]);
  AssertEquals('TStrings.Values reads through it', 'Bob', FVle.Strings.Values['Name']);
end;

{ Writing the text replaces the rows; the display follows. Mutation: TTyValueListStrings.Insert
  without TySetRowFromLine. }
procedure TValueListVclTest.TestStringsWriteTheRows;
begin
  FVle.AddRow('Old', '1');
  FVle.Strings.Text := 'x=1' + LineEnding + 'y=two';
  AssertEquals('two rows', 2, FVle.RowCount);
  AssertEquals('their keys', 'y', FVle.Keys[1]);
  AssertEquals('their values', 'two', FVle.Values['y']);
  AssertEquals('on display', 2, FVle.DisplayRowCount);
  FVle.Strings[0] := 'z=9';
  AssertEquals('a line written: the key', 'z', FVle.Keys[0]);
  AssertEquals('and the value', '9', FVle.ValueFromIndex[0]);
  FVle.Strings.Values['y'] := 'three';
  AssertEquals('TStrings.Values writes through it', 'three', FVle.Values['y']);
end;

{ The text read back is the text written, byte for byte: a line without '=', an empty value,
  an empty key, '=' inside a value, an empty line, non-ASCII. Mutation: TyValueRowLine without
  FNoSeparator. }
procedure TValueListVclTest.TestStringsComeBackByteForByte;
const
  CR = #13#10;
var
  src: string;
begin
  src := 'k=v' + CR + 'novalue' + CR + 'empty=' + CR + '=x' + CR + 'a=b=c' + CR + '' + CR
    + 'ключ=значение' + CR;
  FVle.Strings.LineBreak := CR;
  FVle.Strings.Text := src;
  AssertEquals('seven rows', 7, FVle.RowCount);
  AssertEquals('the same text', src, FVle.Strings.Text);
  FVle.Values['novalue'] := 'now';
  AssertEquals('given a value, the line has its =', 'novalue=now', FVle.Strings[1]);
end;

procedure TValueListVclTest.TestStringsInsertDeleteAndObjects;
var
  o: TObject;
begin
  FVle.Strings.Add('a=1');
  FVle.Strings.Add('c=3');
  FVle.Strings.Insert(1, 'b=2');
  AssertEquals('inserted in place', 'b', FVle.Keys[1]);
  FVle.Strings.Delete(0);
  AssertEquals('deleted', 2, FVle.RowCount);
  AssertEquals('the rest moved up', 'b', FVle.Keys[0]);
  o := TObject.Create;
  try
    FVle.Strings.Objects[1] := o;
    AssertTrue('Objects[i] is the row''s Data', FVle.Row(1).Data = Pointer(o));
    AssertSame('and reads back', o, FVle.Strings.Objects[1]);
  finally
    o.Free;
  end;
  FVle.Strings.Clear;
  AssertEquals('cleared', 0, FVle.RowCount);
end;

{ A form file's line without '=' comes back without one. Mutation: RowLines writing
  Key + '=' + Value. }
procedure TValueListVclTest.TestTheFormFileKeepsALineWithoutEquals;
var
  b: TTyValueListEditor;
  s: string;
begin
  FVle.Strings.Text := 'flag' + LineEnding + 'k=v';
  s := StreamText(FVle);
  AssertTrue('written without an =: ' + s, Pos('''flag''', s) > 0);
  AssertTrue('the other one with it', Pos('''k=v''', s) > 0);
  b := TTyValueListEditor.Create(nil);
  try
    ReadText(b, 'object Vle: TTyValueListEditor' + LineEnding +
      '  Items.Strings = (' + LineEnding + '    ''flag''' + LineEnding +
      '    ''k=v''' + LineEnding + '  )' + LineEnding + 'end' + LineEnding);
    AssertEquals('read back the same', 'flag', b.Strings[0]);
    AssertEquals('and the other', 'k=v', b.Strings[1]);
  finally
    b.Free;
  end;
end;

{ Mutation: BeginInlineEdit without FEditor.MaxLength := r.MaxLength. }
procedure TValueListVclTest.TestMaxLengthReachesTheEditor;
var
  r: TTyValueRow;
begin
  r := FVle.AddRow('Code', 'ab');
  r.MaxLength := 3;
  FVle.AddRow('Free', '');
  FVle.ClickValue(0);
  AssertEquals('editing', 0, FVle.EditingRow);
  AssertEquals('the editor takes at most 3', 3, FVle.InlineEditor.MaxLength);
  FVle.ClickValue(1);
  AssertEquals('another row: no limit', 0, FVle.InlineEditor.MaxLength);
end;

{ A row with an EditMask is typed in the mask editor; a value that leaves a required slot
  empty is not written; one left as the editor showed it is not rewritten as the mask's
  skeleton; a filled one is written. Mutations: EndEdit without the IsComplete test; without
  the FEditOpenText test. }
procedure TValueListVclTest.TestAMaskedRowIsTypedThroughItsMask;
var
  r: TTyValueRow;
begin
  r := FVle.AddRow('Pin', '');
  r.EditMask := '000';
  FVle.ClickValue(0);
  AssertTrue('the mask editor is up', FVle.MaskEditor.Visible);
  AssertFalse('the plain one is not', FVle.InlineEditor.Visible);
  AssertEquals('with the row''s mask', '000', FVle.MaskEditor.Mask);
  FVle.EndEdit(True);
  AssertEquals('untouched: the value stays empty, not ___', '', r.Value);
  FVle.ClickValue(0);
  FVle.MaskEditor.Text := '12';
  FVle.EndEdit(True);
  AssertEquals('unfilled: not written', '', r.Value);
  FVle.ClickValue(0);
  FVle.MaskEditor.Text := '123';
  FVle.EndEdit(True);
  AssertEquals('filled: written', '123', r.Value);
  { Optional slots only: the empty skeleton is complete, and still is not the value. }
  r := FVle.AddRow('Ext', '');
  r.EditMask := '999';
  FVle.ClickValue(1);
  AssertTrue('setup: the mask editor is up', FVle.MaskEditor.Visible);
  AssertTrue('setup: its skeleton counts as complete', FVle.MaskEditor.IsComplete);
  FVle.EndEdit(True);
  AssertEquals('untouched: still empty', '', r.Value);
end;

{ Enter on an unfilled mask keeps the editor open. Mutation: EditorKeyDown without it. }
procedure TValueListVclTest.TestEnterOnAnUnfilledMaskStays;
var
  r: TTyValueRow;
begin
  r := FVle.AddRow('Pin', '');
  r.EditMask := '000';
  FVle.ClickValue(0);
  FVle.MaskEditor.Text := '1';
  FVle.KeyInEditor(FVle.MaskEditor, VK_RETURN);
  AssertEquals('still editing', 0, FVle.EditingRow);
  FVle.MaskEditor.Text := '123';
  FVle.KeyInEditor(FVle.MaskEditor, VK_RETURN);
  AssertEquals('filled: Enter closed it', -1, FVle.EditingRow);
  AssertEquals('and wrote it', '123', r.Value);
end;

{ The list asks OnGetPickList each time it drops, after the row's own items. Mutation:
  GetRowPickList without the event. }
procedure TValueListVclTest.TestGetPickListGivesTheItems;
var
  r: TTyValueRow;
begin
  r := FVle.AddRow('Size', 'M');
  r.EditorKind := vekEnum;
  r.EnumValues := 'S' + LineEnding + 'M';
  FVle.OnGetPickList := @PickList;
  FVle.ClickValue(0);
  AssertNotNull('the list dropped', FVle.Dropped);
  AssertEquals('asked once', 1, FAsked);
  AssertEquals('the row''s items and the event''s', 3, FVle.Dropped.Items.Count);
  AssertEquals('the event''s last', 'Dyn-Size', FVle.Dropped.Items[2]);
  FVle.Dropped.SelectItem(2);
  AssertEquals('picked from it', 'Dyn-Size', r.Value);
end;

{ A pick-list row with TextEditable opens as text: what is typed is written. Mutation:
  BeginEdit ignoring TextEditable for vekEnum. }
procedure TValueListVclTest.TestATypedPickListRowTakesText;
var
  r: TTyValueRow;
begin
  r := FVle.AddRow('Fruit', 'apple');
  r.EditorKind := vekEnum;
  r.EnumValues := 'apple' + LineEnding + 'pear';
  r.TextEditable := True;
  FVle.ClickValue(0);
  AssertNull('no list dropped by the click', FVle.Dropped);
  AssertTrue('the text editor is up', FVle.InlineEditor.Visible);
  AssertFalse('and takes typing', FVle.InlineEditor.ReadOnly);
  AssertTrue('with a drop button', FVle.InlineEditor.ShowDropButton);
  FVle.InlineEditor.Text := 'kiwi';
  FVle.KeyInEditor(FVle.InlineEditor, VK_RETURN);
  AssertEquals('typed text written', 'kiwi', r.Value);
end;

{ The list of a typed pick-list row drops from its button, or Alt+Down: a pick writes the
  item; closed without one, the typing goes on. Mutations: DropTypedList doing nothing;
  DropClosed without its back-to-text branch. }
procedure TValueListVclTest.TestATypedPickListRowStillPicks;
var
  r: TTyValueRow;
begin
  r := FVle.AddRow('Fruit', 'apple');
  r.EditorKind := vekEnum;
  r.EnumValues := 'apple' + LineEnding + 'pear';
  r.TextEditable := True;
  FVle.ClickValue(0);
  FVle.ClickDropButton;
  AssertNotNull('the button dropped the list', FVle.Dropped);
  FVle.Dropped.SelectItem(1);
  AssertEquals('the pick written', 'pear', r.Value);
  AssertEquals('and the edit over', -1, FVle.EditingRow);

  FVle.ClickValue(0);
  FVle.InlineEditor.Text := 'fig';
  FVle.KeyInEditor(FVle.InlineEditor, VK_DOWN, [ssAlt]);
  AssertNotNull('Alt+Down dropped it', FVle.Dropped);
  FVle.EndEdit(True);
  AssertEquals('ended with the list open: the typed text is what is written', 'fig', r.Value);
end;

{ A dialog row with TextEditable takes typing beside its '…'. Mutation: BeginEdit keeping a
  dialog row read-only. }
procedure TValueListVclTest.TestADialogRowCanBeTyped;
var
  r, ro: TTyValueRow;
begin
  r := FVle.AddRow('Path', 'C:\a');
  r.EditorKind := vekDialog;
  r.TextEditable := True;
  ro := FVle.AddRow('Fixed', 'x');
  ro.EditorKind := vekDialog;
  FVle.ClickValue(0);
  AssertFalse('typed', FVle.InlineEditor.ReadOnly);
  AssertTrue('beside its button', FVle.InlineEditor.ShowEllipsis);
  FVle.InlineEditor.Text := 'D:\b';
  FVle.KeyInEditor(FVle.InlineEditor, VK_RETURN);
  AssertEquals('written', 'D:\b', r.Value);
  FVle.ClickValue(1);
  AssertTrue('without TextEditable: read-only as before', FVle.InlineEditor.ReadOnly);
end;

{ ItemProps by key: applied to the rows added with that key (ignoring case), to a row renamed
  to it, and again when the item changes. Mutations: AddRow / SetKey without ApplyItemProps;
  ItemPropsChanged doing nothing. }
procedure TValueListVclTest.TestItemPropsApplyByKey;
var
  ip: TTyValueItemProp;
  r, other: TTyValueRow;
begin
  ip := FVle.ItemProps.Add;
  ip.KeyName := 'Color';
  ip.EditorKind := vekEnum;
  ip.PickList.Text := 'Red' + LineEnding + 'Green';
  ip.TextEditable := True;
  r := FVle.AddRow('color', 'Red');
  AssertTrue('the kind', r.EditorKind = vekEnum);
  AssertEquals('the items', 'Red' + LineEnding + 'Green' + LineEnding, r.EnumValues);
  AssertTrue('typed too', r.TextEditable);
  other := FVle.AddRow('Size', '');
  AssertTrue('another key is left alone', other.EditorKind = vekText);
  ip.MaxLength := 5;
  AssertEquals('an item changed: its rows follow', 5, r.MaxLength);
  FVle.Keys[1] := 'COLOR';
  AssertTrue('renamed to the key: it applies', other.EditorKind = vekEnum);
end;

{ Streamed with the form and applied to the rows read from it. Mutation: Loaded without
  ApplyItemProps. }
procedure TValueListVclTest.TestItemPropsAreStreamed;
var
  a, b: TTyValueListEditor;
  ip: TTyValueItemProp;
  s: string;
begin
  a := TTyValueListEditor.Create(nil);
  b := TTyValueListEditor.Create(nil);
  try
    a.AddRow('Phone', '');
    ip := a.ItemProps.Add;
    ip.KeyName := 'Phone';
    ip.EditMask := '000-0000';
    ip.MaxLength := 8;
    s := StreamText(a);
    AssertTrue('written: ' + s, Pos('ItemProps', s) > 0);
    AssertTrue('the mask', Pos('000-0000', s) > 0);
    { Read back from a form file's text: the root written above also carries the editor's own
      inline editors, which a form never writes (their owner is the list, not the form). }
    ReadText(b, 'object Vle: TTyValueListEditor' + LineEnding +
      '  Items.Strings = (' + LineEnding + '    ''Phone=''' + LineEnding + '  )' + LineEnding +
      '  ItemProps = <' + LineEnding + '    item' + LineEnding +
      '      KeyName = ''Phone''' + LineEnding + '      EditMask = ''000-0000''' + LineEnding +
      '      MaxLength = 8' + LineEnding + '    end>' + LineEnding + 'end' + LineEnding);
    AssertEquals('read back', 1, b.ItemProps.Count);
    AssertEquals('the row read with it', 'Phone', b.Keys[0]);
    AssertEquals('has the mask', '000-0000', b.Row(0).EditMask);
    AssertEquals('and the length', 8, b.Row(0).MaxLength);
  finally
    b.Free;
    a.Free;
  end;
end;

{ An editor without item props writes no ItemProps line: a form saved again is the form it
  was. Mutation: ItemProps stored always. }
procedure TValueListVclTest.TestNoItemPropsWrittenWhenEmpty;
begin
  FVle.Name := 'V';
  FVle.AddRow('a', '1');
  AssertFalse('nothing written', Pos('ItemProps', StreamText(FVle)) > 0);
end;

initialization
  RegisterTest(TValueListVclTest);
end.
