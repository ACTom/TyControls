unit test.dialogs.textfile;
{ #443: TTyOpenTextFileDialog and TTySaveTextFileDialog, the file dialogs with an encoding
  drop-down (VCL's TOpenTextFileDialog / TSaveTextFileDialog). Headless: the forms are built
  through BuildForm and driven through their boxes, never shown. }
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Controls, Forms, Dialogs, ExtCtrls, fpcunit, testregistry,
  tyControls.Dialogs, tyControls.Dialogs.FileDialog, tyControls.Dialogs.TextFile,
  tyControls.ComboBox, tyControls.StrConsts;
type
  TTextFileDialogTest = class(TTestCase)
  private
    FDir: string;
    function StreamOf(AComp: TComponent): string;
    function PlainHeight: Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheDefaultListIsTheLibrarys;
    procedure TestOnlyAListOfYourOwnIsWrittenToTheFormFile;
    procedure TestTheFormShowsTheListUnderTheFileType;
    procedure TestTheRowGrowsTheWindow;
    procedure TestHidingTheListGivesTheRowBack;
    procedure TestAnEmptyListHidesTheRow;
    procedure TestOkTakesTheEncodingTheUserChose;
    procedure TestWithoutOkTheEncodingStays;
    procedure TestTheSaveDialogSaves;
    procedure TestAnExtraControlGetsTheRestOfTheRow;
  end;

implementation

type
  TFormAccess = class(TTyFileDialogForm);

procedure TTextFileDialogTest.SetUp;
begin
  FDir := IncludeTrailingPathDelimiter(GetTempDir)
        + Format('tytextfd_%d_%d', [PtrUInt(Self), Random(MaxInt)]);
  ForceDirectories(FDir);
  with TStringList.Create do
    try Add('x'); SaveToFile(FDir + PathDelim + 'a.txt'); finally Free; end;
end;

procedure TTextFileDialogTest.TearDown;
begin
  DeleteFile(FDir + PathDelim + 'a.txt');
  RemoveDir(FDir);
end;

function TTextFileDialogTest.StreamOf(AComp: TComponent): string;
var
  bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(AComp);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    txt.Free;
    bin.Free;
  end;
end;

{ The height of the same dialog without the row. }
function TTextFileDialogTest.PlainHeight: Integer;
var
  o: TTyOpenDialog;
  f: TTyFileDialogForm;
begin
  o := TTyOpenDialog.Create(nil);
  try
    f := o.BuildForm;
    try Result := f.ClientHeight; finally f.Free; end;
  finally o.Free; end;
end;

procedure TTextFileDialogTest.TestTheDefaultListIsTheLibrarys;
var
  d: TTyOpenTextFileDialog;
begin
  d := TTyOpenTextFileDialog.Create(nil);
  try
    AssertEquals('five encodings', 5, d.Encodings.Count);
    AssertEquals('UTF-8 first', rsFdEncUtf8, d.Encodings[0]);
    AssertEquals('then with a BOM', rsFdEncUtf8Bom, d.Encodings[1]);
    AssertEquals('UTF-16 LE', rsFdEncUtf16LE, d.Encodings[2]);
    AssertEquals('UTF-16 BE', rsFdEncUtf16BE, d.Encodings[3]);
    AssertEquals('ANSI', rsFdEncAnsi, d.Encodings[4]);
    AssertEquals('one LConvEncoding name an item', d.Encodings.Count, Length(TyTextFileEncodingIds));
    AssertEquals('UTF-8 is chosen', 0, d.EncodingIndex);
    AssertTrue('and the list is shown', d.ShowEncodingList);
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestOnlyAListOfYourOwnIsWrittenToTheFormFile;
var
  d: TTyOpenTextFileDialog;
  s: string;
begin
  d := TTyOpenTextFileDialog.Create(nil);
  try
    s := StreamOf(d);
    AssertTrue('the default list is not written: ' + s, Pos('Encodings', s) = 0);
    d.Encodings.Add('Shift-JIS');
    s := StreamOf(d);
    AssertTrue('one of your own is: ' + s, Pos('Shift-JIS', s) > 0);
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestTheFormShowsTheListUnderTheFileType;
var
  d: TTyOpenTextFileDialog;
  f: TTyTextFileDialogForm;
  cr: TRect;
  pw, ph: Integer;
begin
  d := TTyOpenTextFileDialog.Create(nil);
  try
    d.EncodingIndex := 2;
    f := d.BuildForm as TTyTextFileDialogForm;
    try
      AssertEquals('the list', d.Encodings.Text, f.EncodingBox.Items.Text);
      AssertEquals('the encoding chosen', 2, f.EncodingBox.ItemIndex);
      AssertTrue('shown', f.EncodingBox.Visible and f.EncodingLabel.Visible);
      AssertEquals('its label', rsFdEncodingLbl, f.EncodingLabel.Caption);
      AssertTrue('below the file name row',
        f.EncodingBox.Top >= f.NameEdit.Top + f.NameEdit.Height);
      AssertEquals('it ends where the file type box ends',
        TFormAccess(f).FilterBox.Left + TFormAccess(f).FilterBox.Width,
        f.EncodingBox.Left + f.EncodingBox.Width);
      AssertTrue('and is at least as wide', f.EncodingBox.Width >= TFormAccess(f).FilterBox.Width);
      AssertEquals('the label ends a gap before the box', f.EncodingBox.Left - f.Px(8),
        f.EncodingLabel.Left + f.EncodingLabel.Width);
      pw := 0; ph := 0;
      f.EncodingLabel.GetPreferredSize(pw, ph, True);
      AssertEquals('as wide as its caption needs, 64 px at least', Max(f.Px(64), pw),
        f.EncodingLabel.Width);
      cr := f.ContentRect;
      AssertTrue('inside the content', f.EncodingBox.Top + f.EncodingBox.Height <= cr.Bottom);
    finally f.Free; end;
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestTheRowGrowsTheWindow;
var
  d: TTyOpenTextFileDialog;
  f: TTyTextFileDialogForm;
  plain: Integer;
begin
  plain := PlainHeight;
  d := TTyOpenTextFileDialog.Create(nil);
  try
    f := d.BuildForm as TTyTextFileDialogForm;
    try
      AssertEquals('the window is a row and a gap taller than the plain dialog',
        plain + f.EncodingBox.Height + f.Px(8), f.ClientHeight);
    finally f.Free; end;
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestHidingTheListGivesTheRowBack;
var
  d: TTyOpenTextFileDialog;
  f: TTyTextFileDialogForm;
begin
  d := TTyOpenTextFileDialog.Create(nil);
  try
    d.ShowEncodingList := False;
    f := d.BuildForm as TTyTextFileDialogForm;
    try
      AssertFalse('the box is hidden', f.EncodingBox.Visible);
      AssertFalse('and its label', f.EncodingLabel.Visible);
      AssertEquals('the window is the plain dialog''s', PlainHeight, f.ClientHeight);
    finally f.Free; end;
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestAnEmptyListHidesTheRow;
var
  d: TTyOpenTextFileDialog;
  f: TTyTextFileDialogForm;
begin
  d := TTyOpenTextFileDialog.Create(nil);
  try
    d.Encodings.Clear;
    f := d.BuildForm as TTyTextFileDialogForm;
    try
      AssertFalse('nothing to choose from: no row', f.EncodingBox.Visible);
      AssertEquals('nothing chosen', -1, f.EncodingIndex);
      AssertEquals('the window is the plain dialog''s', PlainHeight, f.ClientHeight);
    finally f.Free; end;
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestOkTakesTheEncodingTheUserChose;
var
  d: TTyOpenTextFileDialog;
  f: TTyTextFileDialogForm;
begin
  d := TTyOpenTextFileDialog.Create(nil);
  try
    d.InitialDir := FDir;
    f := d.BuildForm as TTyTextFileDialogForm;
    try
      f.EncodingBox.ItemIndex := 3;
      f.NameEdit.Text := 'a.txt';
      f.ModalResult := mrOK;
      AssertTrue('OK goes through', f.CloseQuery);
      AssertEquals('the component has the encoding by the time OK is accepted', 3, d.EncodingIndex);
    finally f.Free; end;
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestWithoutOkTheEncodingStays;
var
  d: TTyOpenTextFileDialog;
  f: TTyTextFileDialogForm;
begin
  d := TTyOpenTextFileDialog.Create(nil);
  try
    d.EncodingIndex := 1;
    f := d.BuildForm as TTyTextFileDialogForm;
    try
      f.EncodingBox.ItemIndex := 4;
    finally f.Free; end;
    d.ApplyResult(False, '', nil);
    AssertEquals('a Cancel leaves it', 1, d.EncodingIndex);
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestTheSaveDialogSaves;
var
  d: TTySaveTextFileDialog;
  f: TTyFileDialogForm;
begin
  d := TTySaveTextFileDialog.Create(nil);
  try
    f := d.BuildForm;
    try
      AssertTrue('save mode', f.SaveMode);
      AssertEquals('a Save button', rsFdBtnSave, f.OkButton.Caption);
      AssertTrue('with the encoding row', (f as TTyTextFileDialogForm).EncodingBox.Visible);
    finally f.Free; end;
  finally d.Free; end;
end;

procedure TTextFileDialogTest.TestAnExtraControlGetsTheRestOfTheRow;
var
  host: TForm;
  p: TPanel;
  d: TTyOpenTextFileDialog;
  f: TTyTextFileDialogForm;
begin
  host := TForm.CreateNew(nil);
  d := TTyOpenTextFileDialog.Create(nil);
  try
    p := TPanel.Create(host);
    p.Parent := host;
    p.Height := 40;
    d.ExtraControl := p;
    f := d.BuildForm as TTyTextFileDialogForm;
    try
      AssertSame('the panel is in the dialog', f, p.Parent);
      AssertEquals('in the same row', p.Top, f.EncodingBox.Top);
      AssertEquals('it ends a gap before the encoding label', f.EncodingLabel.Left - f.Px(8),
        p.Left + p.Width);
      AssertEquals('the row is as tall as the taller of the two', 40, p.Height);
    finally f.Free; end;
  finally d.Free; host.Free; end;
end;

initialization
  RegisterTest(TTextFileDialogTest);
end.
