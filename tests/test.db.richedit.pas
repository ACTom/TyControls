unit test.db.richedit;
{$mode objfpc}{$H+}

{ #468: TTyDBRichEdit, VCL's TDBRichEdit on TTyRichEdit, in the shape of TTyDBMemo.

  The shared C1-C8 run of test.db.edits against the fixture's Note field (a memo holding plain
  text), and what only a rich document in a field has: RTF in and out, PlainText, a wide memo,
  a binary blob, AutoDisplay's stand-in, the keys that ask first, and a change no key gate sees
  being taken back a turn of the message loop later. A document is compared by its text and,
  for what is written, by the RTF signature and the text read back -- never by RTF bytes. }

interface

uses
  Classes, SysUtils, Controls, Forms, LCLType, DB, BufDataset, fpcunit, testregistry,
  dbfixtures, test.db.edits, tyControls.RichEdit, tyControls.DB.RichEdit;

type
  TDBRichEditTest = class(TDBControlTestBase)
  protected
    function NewControl: TControl; override;
    function FieldName: string; override;
    function Shown: string; override;
    function ExpectedShown(ARow: Integer): string; override;
    function OtherFieldName: string; override;
    function OtherShown: string; override;
    procedure UserEdit; override;
    { A change no key gate sees: the selection replaced from code (as a menu's Paste does). A
      refused one is taken back once the loop turns, so the loop turns here. }
    procedure UserEditUnguarded; override;
    procedure Commit; override;
    procedure AssertFieldHoldsEdit; override;
    function Rich: TTyDBRichEdit;
    procedure PutNote(const AText: string);
    { The text a rich edit shows for RTF (or text) ARtf. }
    function TextOf(const ARtf: string): string;
  published
    procedure TestRtfInTheFieldIsShownFormatted;
    procedure TestAnEditIsWrittenAsRtf;
    procedure TestPlainTextWritesText;
    procedure TestPlainTextStaysTheApplications;
    procedure TestABinaryBlobHoldsTheRtf;
    procedure TestAWideMemoKeepsItsCharacters;
    procedure TestAStringFieldIsPlainText;
    procedure TestAutoDisplayOffShowsTheLabelUntilEnter;
    procedure TestDoubleClickLoadsTheStandIn;
    procedure TestNothingIsTypedIntoTheStandIn;
    procedure TestEditKeysAreDroppedWhenNotEditable;
    procedure TestARefusedChangeIsTakenBackAfterTheLoop;
    procedure TestACodeChangeOnAnEditableFieldIsAnEdit;
    procedure TestEmptyDocumentWritesNull;
    procedure TestTypeKeyFallsBackToTheRichEdit;
  end;

implementation

uses
  TypInfo, tyControls.Base;

type
  TRichInput = class(TWinControl);

const
  CRtfBold = '{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}}\f0\fs20 Plain \b Bold\b0  end\par}';

function TDBRichEditTest.NewControl: TControl;
begin
  Result := TTyDBRichEdit.Create(FForm);
end;

function TDBRichEditTest.Rich: TTyDBRichEdit;
begin
  Result := TTyDBRichEdit(FCtl);
end;

function TDBRichEditTest.FieldName: string;
begin
  Result := 'Note';
end;

function TDBRichEditTest.Shown: string;
begin
  Rich.FinishLoading;
  Result := Rich.Text;
end;

function TDBRichEditTest.ExpectedShown(ARow: Integer): string;
begin
  if ARow <= 2 then Result := CFixNotes[ARow] else Result := '';
end;

function TDBRichEditTest.OtherFieldName: string;
begin
  Result := 'Name';
end;

function TDBRichEditTest.OtherShown: string;
begin
  Result := CFixNames[1];
end;

procedure TDBRichEditTest.UserEdit;
begin
  EnterControl;
  Rich.FinishLoading;
  Key(VK_A, [ssModifier]);
  TypeText('Zed');
end;

procedure TDBRichEditTest.UserEditUnguarded;
begin
  Rich.FinishLoading;
  Rich.SelectAll;
  Rich.SelText := 'Pasted';
  Application.ProcessMessages;   // the turn of the loop a refused change is taken back in
end;

procedure TDBRichEditTest.Commit;
begin
  Rich.EditingDone;
end;

function TDBRichEditTest.TextOf(const ARtf: string): string;
var
  r: TTyRichEdit;
  ss: TStringStream;
begin
  r := TTyRichEdit.Create(nil);
  ss := TStringStream.Create(ARtf);
  try
    r.LoadFromStream(ss, rfAuto);
    r.FinishLoading;
    Result := r.Text;
  finally
    ss.Free;
    r.Free;
  end;
end;

procedure TDBRichEditTest.AssertFieldHoldsEdit;
begin
  AssertEquals('RTF in the field', '{\rtf', Copy(BoundField.AsString, 1, 5));
  AssertEquals('and the RTF says Zed', 'Zed', TextOf(BoundField.AsString));
end;

procedure TDBRichEditTest.PutNote(const AText: string);
begin
  FFix.DS.Edit;
  FFix.DS.FieldByName('Note').AsString := AText;
  FFix.DS.Post;
end;

{ ------------------------------------------------------------------ the field --------- }

procedure TDBRichEditTest.TestRtfInTheFieldIsShownFormatted;
begin
  PutNote(CRtfBold);
  Bind('Note');
  AssertEquals('the RTF''s text', 'Plain Bold end', Shown);
  AssertFalse('a rich document', Rich.PlainText);
  AssertBrowsing('reading RTF');
end;

procedure TDBRichEditTest.TestAnEditIsWrittenAsRtf;
begin
  PutNote(CRtfBold);
  Bind('Note');
  EnterControl;
  Rich.FinishLoading;
  Rich.SelStart := 0;
  Rich.SelLength := 0;
  TypeText('A');
  AssertTrue('an edit', FFix.DS.State = dsEdit);
  Commit;
  AssertEquals('RTF written', '{\rtf', Copy(BoundField.AsString, 1, 5));
  AssertEquals('with the typed letter', 'APlain Bold end', TextOf(BoundField.AsString));
end;

procedure TDBRichEditTest.TestPlainTextWritesText;
begin
  Rich.PlainText := True;
  Bind('Note');
  UserEdit;
  Commit;
  AssertEquals('plain text, as it was typed', 'Zed', BoundField.AsString);
end;

procedure TDBRichEditTest.TestPlainTextStaysTheApplications;
begin
  Bind('Note');   // row 1: plain text in the field
  AssertFalse('a text field read does not make the document plain', Rich.PlainText);
  PutNote(CRtfBold);
  Rich.PlainText := True;
  GoRow(2);
  GoRow(1);
  AssertTrue('nor does an RTF field make it rich', Rich.PlainText);
  AssertEquals('read as text, the RTF shows as it is', CRtfBold, Shown);
end;

procedure TDBRichEditTest.TestABinaryBlobHoldsTheRtf;
var
  ms: TStringStream;
begin
  ms := TStringStream.Create(CRtfBold);
  try
    FFix.DS.Edit;
    TBlobField(FFix.DS.FieldByName('Pic')).LoadFromStream(ms);
    FFix.DS.Post;
  finally
    ms.Free;
  end;
  Bind('Pic');
  AssertEquals('the blob''s RTF', 'Plain Bold end', Shown);
  UserEdit;
  Commit;
  AssertEquals('written back as RTF bytes', '{\rtf',
    Copy(FFix.DS.FieldByName('Pic').AsString, 1, 5));
  AssertEquals('Zed', TextOf(FFix.DS.FieldByName('Pic').AsString));
end;

procedure TDBRichEditTest.TestAWideMemoKeepsItsCharacters;
const
  CChinese = #$E4#$BD#$A0#$E5#$A5#$BD;   // 你好, UTF-8
var
  ds: TBufDataset;
  src: TDataSource;
begin
  ds := TBufDataset.Create(nil);
  src := TDataSource.Create(nil);
  try
    ds.FieldDefs.Add('W', ftWideMemo);
    ds.CreateDataset;
    ds.Append;
    ds.FieldByName('W').AsString := CChinese;
    ds.Post;
    src.DataSet := ds;
    Rich.DataField := 'W';
    Rich.DataSource := src;
    AssertEquals('its characters', CChinese, Shown);
    EnterControl;
    Rich.FinishLoading;
    Rich.SelStart := 2;
    Rich.SelLength := 0;
    TypeText('!');
    Commit;
    ds.Post;
    AssertEquals('RTF in the wide memo', '{\rtf', Copy(ds.FieldByName('W').AsString, 1, 5));
    AssertEquals('and the characters in it', CChinese + '!', TextOf(ds.FieldByName('W').AsString));
  finally
    Rich.DataSource := nil;
    src.Free;
    ds.Free;
  end;
end;

procedure TDBRichEditTest.TestAStringFieldIsPlainText;
begin
  Bind('Name');
  AssertEquals(CFixNames[1], Shown);
  EnterControl;
  Key(VK_A, [ssModifier]);
  TypeText('Eve');
  Commit;
  AssertEquals('the text, no RTF', 'Eve', FFix.DS.FieldByName('Name').AsString);
end;

{ ------------------------------------------------------------------ AutoDisplay ------- }

procedure TDBRichEditTest.TestAutoDisplayOffShowsTheLabelUntilEnter;
begin
  Rich.AutoDisplay := False;
  Bind('Note');
  AssertEquals('the stand-in', '(Note)', Shown);
  AssertFalse('not loaded', Rich.MemoLoaded);
  GoRow(2);
  AssertEquals('another row, the stand-in again', '(Note)', Shown);
  EnterControl;
  Key(VK_RETURN);
  AssertTrue('Enter loads it', Rich.MemoLoaded);
  AssertEquals(CFixNotes[2], Shown);
  AssertBrowsing('loading on Enter');
  TypeText('!');
  AssertTrue('loaded, it can be edited', FFix.DS.State = dsEdit);
end;

procedure TDBRichEditTest.TestDoubleClickLoadsTheStandIn;
begin
  Rich.AutoDisplay := False;
  Bind('Note');
  TRichInput(FCtl).DblClick;
  AssertEquals(CFixNotes[1], Shown);
end;

procedure TDBRichEditTest.TestNothingIsTypedIntoTheStandIn;
begin
  Rich.AutoDisplay := False;
  Bind('Note');
  EnterControl;
  TypeText('x');
  Key(VK_BACK);
  AssertEquals('the stand-in is untouched', '(Note)', Shown);
  UserEditUnguarded;
  AssertEquals('a change from elsewhere is taken back', '(Note)', Shown);
  AssertBrowsing('typing into the stand-in');
  Rich.EditingDone;
  AssertEquals('and nothing is written', CFixNotes[1], BoundField.AsString);
end;

{ ------------------------------------------------------------------ refusals ---------- }

procedure TDBRichEditTest.TestEditKeysAreDroppedWhenNotEditable;
const
  CKeys: array[0..3] of Word = (VK_RETURN, VK_BACK, VK_DELETE, VK_TAB);
var
  i: Integer;
begin
  FFix.Src.AutoEdit := False;
  Rich.WantTabs := True;
  Bind('Note');
  EnterControl;
  Rich.FinishLoading;
  Rich.SelStart := 5;
  Rich.SelLength := 0;
  for i := 0 to High(CKeys) do
  begin
    Key(CKeys[i]);
    AssertEquals('no change', CFixNotes[1], Shown);
  end;
  Key(VK_X, [ssModifier]);
  Key(VK_Z, [ssModifier]);
  AssertEquals('no cut, no undo', CFixNotes[1], Shown);
  AssertEquals('the caret where it was', 5, Rich.SelStart);
  AssertBrowsing('editing keys without AutoEdit');
end;

procedure TDBRichEditTest.TestARefusedChangeIsTakenBackAfterTheLoop;
begin
  FFix.Src.AutoEdit := False;
  Bind('Note');
  Rich.FinishLoading;
  Rich.SelectAll;
  Rich.SelText := 'Nope';
  AssertEquals('for now', 'Nope', Rich.Text);
  Application.ProcessMessages;
  AssertEquals('the field again', CFixNotes[1], Shown);
  AssertBrowsing('a refused change');
end;

procedure TDBRichEditTest.TestACodeChangeOnAnEditableFieldIsAnEdit;
begin
  Bind('Note');
  Rich.FinishLoading;
  Rich.SelectAll;
  Rich.SelText := 'Zed';
  AssertTrue('an edit', FFix.DS.State = dsEdit);
  Commit;
  AssertFieldHoldsEdit;
end;

procedure TDBRichEditTest.TestEmptyDocumentWritesNull;
begin
  Bind('Note');
  EnterControl;
  Rich.FinishLoading;
  Key(VK_A, [ssModifier]);
  Key(VK_DELETE);
  AssertEquals('empty', '', Shown);
  Commit;
  AssertTrue('the field is not left with an empty document''s RTF',
    (BoundField.AsString = '') or (TextOf(BoundField.AsString) = ''));
end;

procedure TDBRichEditTest.TestTypeKeyFallsBackToTheRichEdit;
var
  s: ITyStyleable;
begin
  AssertTrue('styleable', Supports(FCtl, ITyStyleable, s));
  AssertEquals('its own key', 'TyDBRichEdit', s.GetStyleTypeKey);
  s := nil;
end;

initialization
  RegisterTest(TDBRichEditTest);
end.
