unit test.combobox.autocomplete;
{$mode objfpc}{$H+}

{ #438: typing in an editable combo box.

  AutoFilter (default True, as before) drops the list down filtered to what was typed; off, typing
  opens nothing. AutoComplete / AutoCompleteText are LCL's inline completion: a typed character
  completes the text with the first item that starts with it and selects the completed part.

  The keys go through the real field (the embedded TTyEdit's KeyDown / UTF8KeyPress / KeyUp), the
  order a widgetset delivers them in, so what is pinned is what a user's keystroke does -- not a
  seam that writes the text. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Forms, Controls, StdCtrls, LCLType, fpcunit, testregistry,
  tyControls.Edit, tyControls.ListBox, tyControls.ComboBox, tyControls.MRUComboBox,
  tyControls.FontComboBox, tyControls.FontSizeComboBox, tyControls.OfficeComboBox,
  tyControls.AdvancedComboBox, tyControls.DB.Lists,
  tyControls.ColorBox, tyControls.CheckComboBox, tyControls.FilterComboBox;

type
  { The form, the counters and the keystrokes both suites type with. }
  TComboTypingCase = class(TTestCase)
  protected
    FForm: TForm;
    FChanges, FSelects: Integer;
    procedure CountChange(Sender: TObject);
    procedure CountSelect(Sender: TObject);
    procedure RejectX(Sender: TObject; var Key: Char);
    function NewCombo(AClass: TComponentClass = nil): TTyCustomComboBox;
    procedure FocusField(C: TTyCustomComboBox);
    function EditorOf(C: TTyCustomComboBox): TTyEdit;
    procedure TypeChar(C: TTyCustomComboBox; const AChar: TUTF8Char);
    procedure Press(C: TTyCustomComboBox; AKey: Word; AShift: TShiftState = []);
    procedure AssertField(const AMsg: string; C: TTyCustomComboBox; const AText: string;
      ASelStart, ASelLength: Integer);
    procedure SetUp; override;
    procedure TearDown; override;
  end;

  TComboAutoCompleteTest = class(TComboTypingCase)
  published
    procedure TestTheCompleteIndexIsLCLsSearch;
    procedure TestTheDefaultsAreAsBefore;
    procedure TestATypedCharacterCompletesAndSelectsTheRest;
    procedure TestBackspaceAndDeleteDoNotFightTheCompletion;
    procedure TestACharacterTheFieldTurnedDownCompletesNothingLater;
    procedure TestOnlyAtTheEndOfTheLineUnlessAskedOtherwise;
    procedure TestRetainPrefixCaseKeepsWhatWasTyped;
    procedure TestCaseSensitiveAndDescendingSearch;
    procedure TestOneCtrlZTakesTheCompletionBack;
    procedure TestMaxLengthCutsTheCompletionShortOfTheItem;
    procedure TestAChangeNoCharacterMadeIsNotCompleted;
    procedure TestNothingIsCompletedWhileAnInputMethodComposes;
    procedure TestAComposedTextIsNotCompletedMidComposition;
    procedure TestAnInputMethodCommitCompletes;
    procedure TestTheFilteredListIsFilteredByWhatWasTyped;
    procedure TestAutoFilterOffOpensNothing;
    procedure TestASimpleComboCompletesToo;
    procedure TestTheMRUComboDoesNotPromoteAPassingRow;
    procedure TestAutoCompleteIsAViewOfTheSet;
  end;

  { #491: AutoDropDown -- the list drops down as soon as the user starts typing. }
  TComboAutoDropDownTest = class(TComboTypingCase)
  private
    FGets: Integer;
    procedure CountGet(Sender: TObject);
  published
    procedure TestOffByDefault;
    procedure TestATypedCharacterOpensTheWholeListWithoutTheFilter;
    procedure TestWithAutoCompleteTheCompletedRowIsLit;
    procedure TestWithTheFilterTheListIsTheFilteredOne;
    procedure TestTheArrowsOpenTheListAndMoveNothing;
    procedure TestAPickOnlyComboOpensOnATypingKey;
    procedure TestShortcutsOpenNothing;
    procedure TestACommitOpensTheList;
    procedure TestATypedOpeningAsksForItemsFirst;
    procedure TestThePickOnlyFamilyPublishesIt;
    procedure TestEditableDescendantsPublishTypingOptions;
  end;

implementation

type
  TEditCrack = class(TTyEdit);
  TComboCrack = class(TTyCustomComboBox);

  { An input method with a composition open, as EditorComposing would find on Win32. }
  TComposingCombo = class(TTyComboBox)
  public
    Composing: Boolean;
  protected
    function EditorComposing: Boolean; override;
  end;

function TComposingCombo.EditorComposing: Boolean;
begin
  Result := Composing;
end;

var
  WidgetSetReady: Boolean = False;

procedure TComboTypingCase.SetUp;
begin
  if not WidgetSetReady then
  begin
    Forms.Application.Initialize;
    WidgetSetReady := True;
  end;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 300, 200);
  FForm.Visible := True;
  FChanges := 0;
  FSelects := 0;
end;

procedure TComboTypingCase.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TComboTypingCase.CountChange(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TComboTypingCase.CountSelect(Sender: TObject);
begin
  Inc(FSelects);
end;

procedure TComboTypingCase.RejectX(Sender: TObject; var Key: Char);
begin
  if Key = 'x' then Key := #0;
end;

function TComboTypingCase.NewCombo(AClass: TComponentClass): TTyCustomComboBox;
begin
  if AClass = nil then AClass := TTyComboBox;
  Result := TTyCustomComboBox(AClass.Create(FForm));
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 160, 26);
  TComboCrack(Result).Style := csDropDown;
  Result.Items.Add('Banana');
  Result.Items.Add('Apple');
  Result.Items.Add('Apricot');
  TComboCrack(Result).AutoFilter := False;
  TComboCrack(Result).AutoComplete := True;
  TComboCrack(Result).OnChange := @CountChange;
  TComboCrack(Result).OnSelect := @CountSelect;
  FocusField(Result);
end;

{ Typing happens in a focused field. The filtered list puts the focus back into the field when it
  opens, and a field that did not have it yet takes it as a keyboard focus -- AutoSelect selects
  its text, which is not what a keystroke does. }
procedure TComboTypingCase.FocusField(C: TTyCustomComboBox);
begin
  if EditorOf(C).CanFocus then EditorOf(C).SetFocus;
end;

function TComboTypingCase.EditorOf(C: TTyCustomComboBox): TTyEdit;
var i: Integer;
begin
  Result := nil;
  for i := 0 to C.ControlCount - 1 do
    if C.Controls[i] is TTyEdit then Exit(TTyEdit(C.Controls[i]));
end;

{ A character as a widgetset delivers it: the key going down, the character, the key coming up. }
procedure TComboTypingCase.TypeChar(C: TTyCustomComboBox; const AChar: TUTF8Char);
var
  ed: TTyEdit;
  k: Word;
  u: TUTF8Char;
begin
  ed := EditorOf(C);
  k := VK_A;   // the key does not matter to the field: the character does
  TEditCrack(ed).KeyDown(k, []);
  u := AChar;
  TEditCrack(ed).UTF8KeyPress(u);
  k := VK_A;
  TEditCrack(ed).KeyUp(k, []);
end;

procedure TComboTypingCase.Press(C: TTyCustomComboBox; AKey: Word; AShift: TShiftState);
var
  ed: TTyEdit;
  k: Word;
begin
  ed := EditorOf(C);
  k := AKey;
  TEditCrack(ed).KeyDown(k, AShift);
  k := AKey;
  TEditCrack(ed).KeyUp(k, AShift);
end;

procedure TComboTypingCase.AssertField(const AMsg: string; C: TTyCustomComboBox;
  const AText: string; ASelStart, ASelLength: Integer);
begin
  AssertEquals(AMsg + ': the field', AText, EditorOf(C).Text);
  AssertEquals(AMsg + ': Text', AText, C.Text);
  AssertEquals(AMsg + ': SelStart', ASelStart, C.SelStart);
  AssertEquals(AMsg + ': SelLength', ASelLength, C.SelLength);
end;

{ Red when the search ignores a flag, or counts the prefix in bytes (a CJK prefix is three bytes a
  character, so the first character would be compared with three). }
procedure TComboAutoCompleteTest.TestTheCompleteIndexIsLCLsSearch;
var sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Add('Apple');
    sl.Add('apricot');
    sl.Add('北京大学');
    sl.Add('北海');
    AssertEquals('from the top, without case', 0, TyComboCompleteIndex(sl, 'a', False, True));
    AssertEquals('from the bottom', 1, TyComboCompleteIndex(sl, 'a', False, False));
    AssertEquals('with case', 1, TyComboCompleteIndex(sl, 'a', True, True));
    AssertEquals('with case, nothing', -1, TyComboCompleteIndex(sl, 'AP', True, True));
    AssertEquals('one CJK character', 2, TyComboCompleteIndex(sl, '北', False, True));
    AssertEquals('two', 3, TyComboCompleteIndex(sl, '北海', False, True));
    AssertEquals('an empty prefix takes nothing', -1, TyComboCompleteIndex(sl, '', False, True));
    AssertEquals('no list', -1, TyComboCompleteIndex(nil, 'a', False, True));
  finally
    sl.Free;
  end;
end;

{ Red when a new combo completes, or stops filtering, or does not stream LCL's default set. }
procedure TComboAutoCompleteTest.TestTheDefaultsAreAsBefore;
var c: TTyComboBox;
begin
  c := TTyComboBox.Create(FForm);
  c.Parent := FForm;
  AssertFalse('AutoComplete off', c.AutoComplete);
  AssertTrue('LCL''s default set', c.AutoCompleteText = DefaultComboBoxAutoCompleteText);
  AssertTrue('AutoFilter on', c.AutoFilter);
  c.Style := csDropDown;
  c.Items.Add('Apple');
  FocusField(c);
  TypeChar(c, 'a');
  AssertField('nothing completed', c, 'a', 1, 0);
  AssertTrue('the filtered list opened, as before', c.DroppedDown);
  c.CloseUp;
end;

{ Red when a typed character is not completed, the completed part is not the selection, or the
  completion does not take the item (ItemIndex, OnSelect). }
procedure TComboAutoCompleteTest.TestATypedCharacterCompletesAndSelectsTheRest;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  TypeChar(c, 'a');
  AssertField('a', c, 'Apple', 1, 4);
  AssertEquals('the item', 1, c.ItemIndex);
  AssertEquals('one OnChange for the keystroke', 1, FChanges);
  AssertEquals('OnSelect: the row changed', 1, FSelects);
  TypeChar(c, 'p');
  AssertField('ap', c, 'Apple', 2, 3);
  AssertEquals('the same row: no OnSelect', 1, FSelects);
  TypeChar(c, 'r');
  AssertField('apr', c, 'Apricot', 3, 4);
  AssertEquals('Apricot', 2, c.ItemIndex);
  AssertEquals('another row: OnSelect', 2, FSelects);
  TypeChar(c, 'x');
  AssertField('no item starts with aprx', c, 'Aprx', 4, 0);
  AssertEquals('no item', -1, c.ItemIndex);
end;

{ Red when Backspace or Delete is completed again: the part they took away comes straight back. }
procedure TComboAutoCompleteTest.TestBackspaceAndDeleteDoNotFightTheCompletion;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  TypeChar(c, 'a');
  AssertField('setup', c, 'Apple', 1, 4);
  Press(c, VK_BACK);
  AssertField('Backspace takes the completed part', c, 'A', 1, 0);
  AssertEquals('and the item', -1, c.ItemIndex);
  Press(c, VK_BACK);
  AssertField('and then a character', c, '', 0, 0);
  TypeChar(c, 'a');
  TypeChar(c, 'p');
  AssertField('typed again', c, 'Apple', 2, 3);
  Press(c, VK_DELETE);
  AssertField('Delete takes the completed part', c, 'Ap', 2, 0);
  TypeChar(c, 'p');
  AssertField('the next character completes again', c, 'Apple', 3, 2);
end;

{ Red when a character the field turned down leaves the completion armed: the next change --
  Backspace's, or one by code -- is completed. }
procedure TComboAutoCompleteTest.TestACharacterTheFieldTurnedDownCompletesNothingLater;
var
  c: TTyCustomComboBox;
  ed: TTyEdit;
  k: Word;
  u: TUTF8Char;
begin
  c := NewCombo;
  TComboCrack(c).OnKeyPress := @RejectX;
  ed := EditorOf(c);
  TypeChar(c, 'a');
  AssertField('setup', c, 'Apple', 1, 4);
  { The rejected character, then Backspace -- no key coming up between. }
  u := 'x';
  TEditCrack(ed).UTF8KeyPress(u);
  AssertField('x was turned down', c, 'Apple', 1, 4);
  k := VK_BACK;
  TEditCrack(ed).KeyDown(k, []);
  AssertField('Backspace is not completed', c, 'A', 1, 0);
  k := VK_BACK;
  TEditCrack(ed).KeyUp(k, []);
  { The rejected character, its key coming up, then a change by code. }
  k := VK_X;
  TEditCrack(ed).KeyDown(k, []);
  u := 'x';
  TEditCrack(ed).UTF8KeyPress(u);
  k := VK_X;
  TEditCrack(ed).KeyUp(k, []);
  c.SelText := 'p';
  AssertField('a change by code is not completed', c, 'Ap', 2, 0);
end;

{ Red when cbactEndOfLineComplete is not honoured, or is honoured when it is off. }
procedure TComboAutoCompleteTest.TestOnlyAtTheEndOfTheLineUnlessAskedOtherwise;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  { 'A' then 'pricot': completed, it would be Apple -- the first item starting with A. }
  c.Text := 'pricot';
  c.SelStart := 0;
  TypeChar(c, 'A');
  AssertField('the caret is not at the end: nothing completed', c, 'Apricot', 1, 0);
  AssertEquals('it is the item all the same', 2, c.ItemIndex);
  TComboCrack(c).AutoCompleteText := [cbactEnabled, cbactSearchAscending];
  c.Text := 'xyz';
  c.SelStart := 0;
  TypeChar(c, 'b');
  AssertField('anywhere: the item replaces the text, as LCL''s does', c, 'Banana', 1, 5);
  AssertEquals('Banana', 0, c.ItemIndex);
end;

{ Red when cbactRetainPrefixCase does not keep the typed part's case. }
procedure TComboAutoCompleteTest.TestRetainPrefixCaseKeepsWhatWasTyped;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  TypeChar(c, 'A');
  TypeChar(c, 'P');
  AssertField('without it: the item''s case', c, 'Apple', 2, 3);
  c.Text := '';
  TComboCrack(c).AutoCompleteText := [cbactEnabled, cbactEndOfLineComplete,
    cbactRetainPrefixCase, cbactSearchAscending];
  TypeChar(c, 'A');
  TypeChar(c, 'P');
  AssertField('with it: the typed part as typed', c, 'APple', 2, 3);
  AssertEquals('still the item', 1, c.ItemIndex);
end;

{ Red when cbactSearchCaseSensitive or cbactSearchAscending is not honoured. }
procedure TComboAutoCompleteTest.TestCaseSensitiveAndDescendingSearch;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  c.Items.Add('apex');
  TComboCrack(c).AutoCompleteText := [cbactEnabled, cbactEndOfLineComplete,
    cbactSearchCaseSensitive, cbactSearchAscending];
  TypeChar(c, 'a');
  AssertField('with case: the lower-case item', c, 'apex', 1, 3);
  c.Text := '';
  TComboCrack(c).AutoCompleteText := [cbactEnabled, cbactEndOfLineComplete];
  TypeChar(c, 'a');
  AssertField('from the bottom', c, 'apex', 1, 3);
  c.Text := '';
  TypeChar(c, 'A');
  TypeChar(c, 'p');
  TypeChar(c, 'p');
  AssertField('from the bottom, the first that starts so', c, 'Apple', 3, 2);
end;

{ Red when the completion is written through Text: that is where the field's undo starts again,
  and Ctrl+Z then has nothing to go back to. }
procedure TComboAutoCompleteTest.TestOneCtrlZTakesTheCompletionBack;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  TypeChar(c, 'a');
  AssertField('setup', c, 'Apple', 1, 4);
  Press(c, VK_Z, [ssCtrl]);
  AssertEquals('one undo: what was typed', 'a', c.Text);
  AssertTrue('the field still holds a change of the user''s', EditorOf(c).Modified);
end;

{ Red when ItemIndex is taken from the item and not from what the field holds. }
procedure TComboAutoCompleteTest.TestMaxLengthCutsTheCompletionShortOfTheItem;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  TComboCrack(c).MaxLength := 3;
  TypeChar(c, 'b');
  AssertField('held to MaxLength', c, 'Ban', 1, 2);
  AssertEquals('Ban is no item', -1, c.ItemIndex);
end;

{ Red when a change that no typed character made is completed -- here SelText, the route a paste
  takes through the field (the clipboard itself is the desktop's, and not a test's to write). }
procedure TComboAutoCompleteTest.TestAChangeNoCharacterMadeIsNotCompleted;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  c.SelText := 'Ap';
  AssertField('written by code', c, 'Ap', 2, 0);
  c.Text := '';
  EditorOf(c).SelText := 'Ban';
  AssertField('inserted into the field', c, 'Ban', 3, 0);
end;

{ Red when a typed character is completed while an input method has a composition open (a Korean
  IME delivers one syllable while it composes the next). }
procedure TComboAutoCompleteTest.TestNothingIsCompletedWhileAnInputMethodComposes;
var c: TComposingCombo;
begin
  c := TComposingCombo(NewCombo(TComposingCombo));
  c.Composing := True;
  TypeChar(c, 'a');
  AssertField('composing: nothing completed', c, 'a', 1, 0);
  c.Composing := False;
  TypeChar(c, 'p');
  AssertField('done composing: completed', c, 'Apple', 2, 3);
end;

{ The macOS route: the composition is the field's text while it lasts, and nothing completes it
  as it changes; once committed, it is typed text and is completed. Red when a composition is
  completed mid-way, or the commit is not. }
procedure TComboAutoCompleteTest.TestAComposedTextIsNotCompletedMidComposition;
var
  c: TTyCustomComboBox;
  ed: TTyEdit;
begin
  c := NewCombo;
  c.Items.Add('北京大学');
  ed := EditorOf(c);
  ed.ImeSessionBegin;
  ed.ImeReplace(0, 0, 'b');
  AssertEquals('composing: the field holds the composition', 'b', ed.Text);
  AssertEquals('composing: not selected', 0, ed.SelLength);
  ed.ImeReplace(0, 1, '北');
  AssertEquals('composing: still', '北', ed.Text);
  ed.ImeSessionEnd;
  AssertField('committed: completed, as a typed character is', c, '北京大学', 1, 3);
end;

{ The GTK2 route (also Qt's and GTK3's for composed text): the field's own input context takes
  every key, plain letters too, and the text arrives as a commit -- no OnUTF8KeyPress. Red when a
  commit is not completed, or when the commit leaves the completion armed for a change no
  character made (one the field turned down, then a write by code). }
procedure TComboAutoCompleteTest.TestAnInputMethodCommitCompletes;
var
  c: TTyCustomComboBox;
  ed: TTyEdit;
begin
  c := NewCombo;
  ed := EditorOf(c);
  TEditCrack(ed).HandleImeCommit('a');
  AssertField('committed a', c, 'Apple', 1, 4);
  AssertEquals('the item', 1, c.ItemIndex);
  TEditCrack(ed).HandleImeCommit('p');
  AssertField('committed p over the completed part', c, 'Apple', 2, 3);
  Press(c, VK_BACK);
  AssertField('Backspace is not completed', c, 'Ap', 2, 0);
  TComboCrack(c).ReadOnly := True;
  TEditCrack(ed).HandleImeCommit('x');   // turned down: no change
  TComboCrack(c).ReadOnly := False;
  c.SelText := 'r';
  AssertField('a write by code after it is not completed', c, 'Apr', 3, 0);
end;

{ Red when the list typing opens is filtered by the completed text (one row: the one the field
  already shows), or does not light the row the completion took. }
procedure TComboAutoCompleteTest.TestTheFilteredListIsFilteredByWhatWasTyped;
var
  c: TTyCustomComboBox;
  lst: TTyCustomListBox;
begin
  c := NewCombo;
  TComboCrack(c).AutoFilter := True;
  TypeChar(c, 'a');
  AssertField('completed', c, 'Apple', 1, 4);
  AssertTrue('the list opened', c.DroppedDown);
  lst := TComboCrack(c).PopupList;
  AssertEquals('every item starting with a', 2, lst.Items.Count);
  AssertEquals('lit: the completed row', 0, lst.ItemIndex);
  AssertEquals('Apple', 'Apple', lst.Items[lst.ItemIndex]);
  TypeChar(c, 'p');
  TypeChar(c, 'r');
  AssertEquals('apr: one', 1, lst.Items.Count);
  AssertEquals('lit: Apricot', 'Apricot', lst.Items[lst.ItemIndex]);
  c.CloseUp;
end;

{ Red when AutoFilter off still opens the filtered list, or turning it off leaves one open. }
procedure TComboAutoCompleteTest.TestAutoFilterOffOpensNothing;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  TComboCrack(c).AutoComplete := False;
  TypeChar(c, 'a');
  AssertField('typed', c, 'a', 1, 0);
  AssertFalse('nothing opened', c.DroppedDown);
  TComboCrack(c).AutoFilter := True;
  TypeChar(c, 'p');
  AssertTrue('setup: on, the filtered list opens', c.DroppedDown);
  TComboCrack(c).AutoFilter := False;
  AssertFalse('turned off: it closes', c.DroppedDown);
  c.DroppedDown := True;
  AssertTrue('setup: the whole list, from the arrow', c.DroppedDown);
  TComboCrack(c).AutoFilter := True;
  TComboCrack(c).AutoFilter := False;
  AssertTrue('a list the arrow opened is not typing''s', c.DroppedDown);
  c.CloseUp;
end;

{ Red when the simple combo (an edit box with the list under it) is left out. }
procedure TComboAutoCompleteTest.TestASimpleComboCompletesToo;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  c.Height := 120;
  TComboCrack(c).Style := csSimple;
  TypeChar(c, 'b');
  AssertField('completed', c, 'Banana', 1, 5);
  AssertEquals('the docked list shows the row', 0, TComboCrack(c).PopupList.ItemIndex);
  AssertEquals('OnSelect', 1, FSelects);
end;

{ Red when a row the typing passes through is promoted in the MRU history: the promotion writes
  the field again and the completed part's selection is lost. }
procedure TComboAutoCompleteTest.TestTheMRUComboDoesNotPromoteAPassingRow;
var c: TTyMRUComboBox;
begin
  c := TTyMRUComboBox(NewCombo(TTyMRUComboBox));
  TypeChar(c, 'a');
  AssertField('completed', c, 'Apple', 1, 4);
  AssertEquals('OnSelect heard it', 1, FSelects);
  AssertEquals('Apple stays where it was', 'Apple', c.Items[1]);
  AssertEquals('Banana stays on top', 'Banana', c.Items[0]);
end;

{ Red when AutoComplete is a value of its own (the two could disagree in a form file), or when it
  is written to the form file beside the set. }
procedure TComboAutoCompleteTest.TestAutoCompleteIsAViewOfTheSet;
var
  c: TTyComboBox;
  ms: TMemoryStream;
  txt: TStringStream;
begin
  c := TTyComboBox.Create(FForm);
  c.AutoComplete := True;
  AssertTrue('cbactEnabled', cbactEnabled in c.AutoCompleteText);
  c.AutoCompleteText := [cbactEndOfLineComplete];
  AssertFalse('the set says off', c.AutoComplete);
  c.AutoComplete := True;
  AssertTrue('the other flags are kept', c.AutoCompleteText = [cbactEnabled, cbactEndOfLineComplete]);
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    ms.WriteComponent(c);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    AssertTrue('the set is written', Pos('AutoCompleteText', txt.DataString) > 0);
    AssertEquals('AutoComplete is not', 0, Pos('AutoComplete =', txt.DataString));
  finally
    txt.Free;
    ms.Free;
  end;
end;

{ TComboAutoDropDownTest }

{ A lazy combo's OnGetItems: fills an empty list. }
procedure TComboAutoDropDownTest.CountGet(Sender: TObject);
begin
  Inc(FGets);
  with TTyCustomComboBox(Sender) do
    if Items.Count = 0 then Items.CommaText := 'Banana,Apple,Apricot';
end;

{ Red when a new combo drops its list on typing, or Down stops stepping through the items. }
procedure TComboAutoDropDownTest.TestOffByDefault;
var c: TTyCustomComboBox;
begin
  c := NewCombo;
  AssertFalse('LCL''s default', TComboCrack(c).AutoDropDown);
  TypeChar(c, 'a');
  AssertFalse('typing opens nothing (the filter is off)', c.DroppedDown);
  Press(c, VK_DOWN);
  AssertFalse('nor does Down', c.DroppedDown);
  AssertEquals('Down steps to the next item, as before', 2, c.ItemIndex);
end;

{ Red when a typed character does not open the whole list, the light does not follow the text
  (Backspace too), or the light is a pick. }
procedure TComboAutoDropDownTest.TestATypedCharacterOpensTheWholeListWithoutTheFilter;
var
  c: TTyCustomComboBox;
  lst: TTyCustomListBox;
begin
  c := NewCombo;
  TComboCrack(c).AutoComplete := False;
  TComboCrack(c).AutoDropDown := True;
  TypeChar(c, 'a');
  AssertTrue('open', c.DroppedDown);
  lst := TComboCrack(c).PopupList;
  AssertEquals('the whole list', 3, lst.Items.Count);
  AssertEquals('lit: the first item that starts so', 1, lst.ItemIndex);
  AssertEquals('lit, not picked', -1, c.ItemIndex);
  AssertEquals('no OnSelect', 0, FSelects);
  AssertField('the field keeps what was typed', c, 'a', 1, 0);
  TypeChar(c, 'p');
  TypeChar(c, 'r');
  AssertEquals('apr: Apricot', 2, lst.ItemIndex);
  Press(c, VK_BACK);
  AssertTrue('Backspace leaves it open', c.DroppedDown);
  AssertEquals('ap: Apple again', 1, lst.ItemIndex);
  Press(c, VK_RETURN);
  AssertEquals('Enter picks the lit row', 'Apple', c.Text);
  AssertEquals('the item', 1, c.ItemIndex);
  AssertEquals('OnSelect', 1, FSelects);
  Application.ProcessMessages;   // the pick's deferred close
  AssertFalse('and closes', c.DroppedDown);
end;

{ Red when the light is not on the row the completion took. }
procedure TComboAutoDropDownTest.TestWithAutoCompleteTheCompletedRowIsLit;
var
  c: TTyCustomComboBox;
  lst: TTyCustomListBox;
begin
  c := NewCombo;
  TComboCrack(c).AutoDropDown := True;
  TComboCrack(c).AutoCompleteText := [cbactEnabled, cbactEndOfLineComplete];   // from the bottom
  TypeChar(c, 'a');
  AssertField('completed from the bottom', c, 'Apricot', 1, 6);
  lst := TComboCrack(c).PopupList;
  AssertTrue('open', c.DroppedDown);
  AssertEquals('the whole list', 3, lst.Items.Count);
  AssertEquals('lit: the completed row', 2, lst.ItemIndex);
end;

{ Red when AutoDropDown replaces the filtered list with the whole one, or keeps open a list the
  filter has emptied. }
procedure TComboAutoDropDownTest.TestWithTheFilterTheListIsTheFilteredOne;
var
  c: TTyCustomComboBox;
  lst: TTyCustomListBox;
begin
  c := NewCombo;
  TComboCrack(c).AutoFilter := True;
  TComboCrack(c).AutoDropDown := True;
  TypeChar(c, 'a');
  lst := TComboCrack(c).PopupList;
  AssertTrue('open', c.DroppedDown);
  AssertEquals('the filtered list', 2, lst.Items.Count);
  AssertEquals('lit: the completed row', 'Apple', lst.Items[lst.ItemIndex]);
  Press(c, VK_END);
  TypeChar(c, 'z');
  AssertFalse('nothing starts with applez: the filter closes it', c.DroppedDown);
end;

{ Red when Up / Down in the field step through the items instead of opening the list, move the
  light as they open it, take the focus from the field, or skip OnGetItems. }
procedure TComboAutoDropDownTest.TestTheArrowsOpenTheListAndMoveNothing;
var
  c: TTyCustomComboBox;
  ed: TTyEdit;
  k: Word;
  lst: TTyCustomListBox;
begin
  c := NewCombo;
  TComboCrack(c).AutoDropDown := True;
  TComboCrack(c).OnGetItems := @CountGet;
  c.ItemIndex := 1;
  FChanges := 0;
  ed := EditorOf(c);
  k := VK_DOWN;
  TEditCrack(ed).KeyDown(k, []);
  AssertEquals('Down is taken', 0, k);
  AssertTrue('open', c.DroppedDown);
  AssertEquals('OnGetItems first, as on any open', 1, FGets);
  lst := TComboCrack(c).PopupList;
  AssertEquals('the whole list', 3, lst.Items.Count);
  AssertEquals('lit: the selected row, not the next', 1, lst.ItemIndex);
  AssertEquals('nothing picked', 1, c.ItemIndex);
  AssertEquals('no OnChange', 0, FChanges);
  Press(c, VK_DOWN);
  AssertEquals('open, Down moves the light', 2, lst.ItemIndex);
  AssertEquals('still nothing picked', 1, c.ItemIndex);
  TypeChar(c, 'x');
  AssertEquals('the field still takes the typing', 'Applex', c.Text);
  Press(c, VK_ESCAPE);
  AssertFalse('Esc closes', c.DroppedDown);
  k := VK_NEXT;
  TEditCrack(ed).KeyDown(k, []);
  AssertTrue('Page Down opens it too', c.DroppedDown);
  c.CloseUp;
end;

{ Red when a typing key does not open a pick-only combo's list, the letter picks its row instead
  of lighting it, or the opening Down also steps. }
procedure TComboAutoDropDownTest.TestAPickOnlyComboOpensOnATypingKey;
var
  c: TTyComboBox;
  k: Word;
  u: TUTF8Char;
  lst: TTyCustomListBox;
begin
  c := TTyComboBox.Create(FForm);
  c.Parent := FForm;
  c.SetBounds(0, 0, 160, 26);
  c.Items.CommaText := 'Banana,Apple,Apricot';
  c.AutoDropDown := True;
  c.ItemIndex := 1;
  c.OnChange := @CountChange;
  k := VK_B;
  TComboCrack(c).KeyDown(k, []);
  AssertTrue('B opens the list', c.DroppedDown);
  AssertEquals('a letter goes on to the type-ahead', VK_B, k);
  u := 'b';
  TComboCrack(c).UTF8KeyPress(u);
  lst := c.PopupList;
  AssertEquals('lit: Banana', 0, lst.ItemIndex);
  AssertEquals('not picked', 1, c.ItemIndex);
  AssertEquals('no OnChange', 0, FChanges);
  c.CloseUp;
  k := VK_DOWN;
  TComboCrack(c).KeyDown(k, []);
  AssertTrue('Down opens it', c.DroppedDown);
  AssertEquals('and is taken', 0, k);
  AssertEquals('lit: the selected row', 1, lst.ItemIndex);
  AssertEquals('nothing stepped', 1, c.ItemIndex);
  c.CloseUp;
  k := VK_HOME;
  TComboCrack(c).KeyDown(k, []);
  AssertFalse('Home is no typing key', c.DroppedDown);
  AssertEquals('it selects the first item, as before', 0, c.ItemIndex);
end;

{ Red when a shortcut opens the list: Ctrl+C or Ctrl+Down types nothing. }
procedure TComboAutoDropDownTest.TestShortcutsOpenNothing;
var
  c: TTyComboBox;
  e: TTyCustomComboBox;
  k: Word;
begin
  c := TTyComboBox.Create(FForm);
  c.Parent := FForm;
  c.SetBounds(0, 0, 160, 26);
  c.Items.CommaText := 'Banana,Apple,Apricot';
  c.AutoDropDown := True;
  k := VK_C;
  TComboCrack(c).KeyDown(k, [ssCtrl]);
  AssertFalse('pick-only: Ctrl+C', c.DroppedDown);
  e := NewCombo;
  TComboCrack(e).AutoDropDown := True;
  Press(e, VK_DOWN, [ssCtrl]);
  AssertFalse('editable: Ctrl+Down', e.DroppedDown);
end;

{ Red when an input method's commit -- GTK2's route for every character -- does not open the
  list the way a typed character does. }
procedure TComboAutoDropDownTest.TestACommitOpensTheList;
var
  c: TTyCustomComboBox;
  lst: TTyCustomListBox;
begin
  c := NewCombo;
  TComboCrack(c).AutoComplete := False;
  TComboCrack(c).AutoDropDown := True;
  TEditCrack(EditorOf(c)).HandleImeCommit('b');
  AssertTrue('open', c.DroppedDown);
  lst := TComboCrack(c).PopupList;
  AssertEquals('the whole list', 3, lst.Items.Count);
  AssertEquals('lit: Banana', 0, lst.ItemIndex);
  c.CloseUp;
end;

{ Red when the list a typed character opens skips OnGetItems -- a lazy combo, whose items come
  only from it, would then open nothing -- or asks after the completion has looked (the first
  character would complete against no items), or asks again while the list is open. }
procedure TComboAutoDropDownTest.TestATypedOpeningAsksForItemsFirst;
var
  c: TTyCustomComboBox;
  lst: TTyCustomListBox;
begin
  c := NewCombo;
  c.Items.Clear;
  TComboCrack(c).AutoDropDown := True;
  TComboCrack(c).OnGetItems := @CountGet;
  TypeChar(c, 'a');
  AssertEquals('asked once', 1, FGets);
  AssertTrue('open', c.DroppedDown);
  lst := TComboCrack(c).PopupList;
  AssertEquals('with the items it was given', 3, lst.Items.Count);
  AssertField('completed against them', c, 'Apple', 1, 4);
  TypeChar(c, 'p');
  AssertEquals('open: not asked again', 1, FGets);
  c.CloseUp;
end;

{ Red when a pick-only combo of the family LCL publishes AutoDropDown on does not publish it (a
  form file that sets it no longer loads after the class swap), or it does nothing there. }
procedure TComboAutoDropDownTest.TestThePickOnlyFamilyPublishesIt;
var
  Kinds: array[0..2] of TComponentClass;
  i: Integer;
  c: TTyCustomComboBox;
  k: Word;
begin
  Kinds[0] := TTyColorBox;
  Kinds[1] := TTyCheckComboBox;
  Kinds[2] := TTyFilterComboBox;
  for i := 0 to High(Kinds) do
  begin
    AssertTrue(Kinds[i].ClassName + ' publishes AutoDropDown',
      GetPropInfo(Kinds[i], 'AutoDropDown') <> nil);
    c := TTyCustomComboBox(Kinds[i].Create(FForm));
    c.Parent := FForm;
    c.SetBounds(0, 40, 160, 26);
    if c.Items.Count = 0 then c.Items.Add('Banana');
    AssertEquals(Kinds[i].ClassName + ': off by default', 0, GetOrdProp(c, 'AutoDropDown'));
    SetOrdProp(c, 'AutoDropDown', 1);
    k := VK_B;
    TComboCrack(c).KeyDown(k, []);
    AssertTrue(Kinds[i].ClassName + ': a typing key opens the list', c.DroppedDown);
    c.CloseUp;
  end;
end;

procedure TComboAutoDropDownTest.TestEditableDescendantsPublishTypingOptions;
const
  Kinds: array[0..4] of TComponentClass = (TTyAdvancedComboBox, TTyOfficeComboBox,
    TTyFontComboBox, TTyFontSizeComboBox, TTyDBComboBox);
  Props: array[0..3] of string = ('AutoFilter', 'AutoComplete', 'AutoCompleteText', 'AutoDropDown');
var
  i, j: Integer;
  info, base: PPropInfo;
begin
  for i := Low(Kinds) to High(Kinds) do
    for j := Low(Props) to High(Props) do
    begin
      info := GetPropInfo(Kinds[i], Props[j]);
      base := GetPropInfo(TTyComboBox, Props[j]);
      AssertNotNull(Kinds[i].ClassName + '.' + Props[j], info);
      AssertTrue('same type as the base combo', info^.PropType = base^.PropType);
      AssertEquals('unchanged default', base^.Default, info^.Default);
    end;
end;

initialization
  RegisterTest(TComboAutoCompleteTest);
  RegisterTest(TComboAutoDropDownTest);
end.
