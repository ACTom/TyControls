unit test.filenameedit;
{$mode objfpc}{$H+}

{ #335 TTyFileNameEdit -- LCL's TFileNameEdit on TTyCustomEditButton -- and the OnFolderChange the
  file dialogs gained for it.

  No dialog is ever shown: the edit's ExecuteDialog seam is overridden to stand in for the user
  (it records what the dialog was set up with and answers), and a dialog's form is only built
  (BuildForm), never run. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Forms, Dialogs, LazFileUtils,
  fpcunit, testregistry,
  tyControls.Edit, tyControls.EditButton, tyControls.Dialogs.FileDialog, tyControls.FileNameEdit;

type
  TFileNameEditTest = class(TTestCase)
  private
    FForm: TForm;
    FAcceptAs: string;
    FAccepted: string;
    FFolderChanges: Integer;
    FSeen: TStringList;
    procedure Accept(Sender: TObject; var Value: string);
    procedure CountFolder(Sender: TObject);
    procedure RecordFileName(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultsAreLclsAndTheConstructors;
    procedure TestAConvertedFormLoadsItsDialogKind;
    procedure TestFileNameIsTheTextAndHideDirectoriesShowsTheName;
    procedure TestTheDialogGetsTheProperties;
    procedure TestEachKindGetsItsDialog;
    procedure TestTheChoiceIsWrittenBack;
    procedure TestAMultipleSelectionFillsDialogFiles;
    procedure TestOnAcceptFileNameChangesOrVetoes;
    procedure TestCancelChangesNothing;
    procedure TestTheButtonRunsTheDialog;
    procedure TestOnFolderChangeComesFromTheDialog;
    procedure TestTheDefaultIconGetsTheFieldsInset;
    procedure TestOnChangeSeesTheFileNameAlready;
  end;

  { The file dialogs' OnFolderChange (LCL's TOpenDialog has it). }
  TFileDialogFolderChangeTest = class(TTestCase)
  private
    FRoot: string;
    FFolderChanges: Integer;
    procedure CountFolder(Sender: TObject);
    procedure MakeTree;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheFileDialogReportsItsFolders;
  end;

implementation

type
  { Stands in for the user: records the dialog it was handed, answers with FAnswer. }
  TFNX = class(TTyFileNameEdit)
  public
    Ran: Integer;
    OK: Boolean;
    Answer: string;
    AnswerFiles: string;
    AnswerFilter: Integer;
    SeenClass: TClass;
    SeenFileName, SeenInitialDir, SeenFilter, SeenTitle, SeenExt: string;
    SeenFilterIndex: Integer;
    SeenOptions: TOpenOptions;
    SeenFolderHook: Boolean;
    function ExecuteDialog(ADialog: TTyCustomFileDialog): Boolean; override;
    function Pad: Integer;
    function MakeDialog(AKind: TTyDialogKind): TTyCustomFileDialog;
  end;

function TFNX.ExecuteDialog(ADialog: TTyCustomFileDialog): Boolean;
begin
  Inc(Ran);
  SeenClass := ADialog.ClassType;
  SeenFileName := ADialog.FileName;
  SeenInitialDir := ADialog.InitialDir;
  SeenFilter := ADialog.Filter;
  SeenFilterIndex := ADialog.FilterIndex;
  SeenTitle := ADialog.Title;
  SeenExt := ADialog.DefaultExt;
  SeenOptions := ADialog.Options;
  SeenFolderHook := Assigned(ADialog.OnFolderChange);
  { What the user did in the dialog, OK or not: a cancelled dialog still holds it. }
  ADialog.FileName := Answer;
  ADialog.Files.Text := AnswerFiles;
  ADialog.FilterIndex := AnswerFilter;
  Result := OK;
end;

function TFNX.Pad: Integer;
begin
  Result := CurrentStyle.Padding.Left + CurrentStyle.Padding.Right;
end;

function TFNX.MakeDialog(AKind: TTyDialogKind): TTyCustomFileDialog;
begin
  Result := CreateDialog(AKind);
end;

procedure CheckDeclaredDefault(AObj: TObject; const AName: string);
var
  pi: PPropInfo;
begin
  pi := GetPropInfo(AObj, AName);
  if pi = nil then raise EAssertionFailedError.Create(AName + ' is not published');
  if pi^.Default <> Longint($80000000) then
    if pi^.Default <> GetOrdProp(AObj, pi) then
      raise EAssertionFailedError.CreateFmt('%s: declared default %d, constructor %d',
        [AName, pi^.Default, GetOrdProp(AObj, pi)]);
end;

{ TFileNameEditTest }

procedure TFileNameEditTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 400, 200);
  FAcceptAs := #0;
  FAccepted := '';
  FFolderChanges := 0;
end;

procedure TFileNameEditTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TFileNameEditTest.Accept(Sender: TObject; var Value: string);
begin
  FAccepted := Value;
  if FAcceptAs <> #0 then Value := FAcceptAs;
end;

procedure TFileNameEditTest.CountFolder(Sender: TObject);
begin
  Inc(FFolderChanges);
end;

procedure TFileNameEditTest.RecordFileName(Sender: TObject);
begin
  FSeen.Add(TTyFileNameEdit(Sender).FileName + '|' + TTyFileNameEdit(Sender).Text);
end;

function NewFNX(AOwner: TForm): TFNX;
begin
  Result := TFNX.Create(AOwner);
  Result.Parent := AOwner;
  Result.SetBounds(10, 10, 200, 28);
end;

procedure TFileNameEditTest.TestDefaultsAreLclsAndTheConstructors;
var
  e: TFNX;
begin
  e := NewFNX(FForm);
  AssertTrue('DialogKind dkOpen', e.DialogKind = dkOpen);
  AssertTrue('DialogOptions = DefaultOpenDialogOptions', e.DialogOptions = DefaultOpenDialogOptions);
  AssertEquals('FilterIndex', 0, e.FilterIndex);
  AssertFalse('HideDirectories', e.HideDirectories);
  AssertEquals('FileName', '', e.FileName);
  AssertEquals('no files', 0, e.DialogFiles.Count);
  CheckDeclaredDefault(e, 'DialogKind');
  CheckDeclaredDefault(e, 'DialogOptions');
  CheckDeclaredDefault(e, 'FilterIndex');
  CheckDeclaredDefault(e, 'HideDirectories');
  AssertTrue('an edit button', TObject(e) is TTyCustomEditButton);
  AssertTrue('Button is public', e.Button <> nil);
end;

{ Our own TTyDialogKind, with LCL's identifiers -- not EditBtn's type, whose unit drags LCL's
  calendar, calculator and time pop-ups into every program -- so a form converted from
  TFileNameEdit still loads: DialogKind streams by name. }
procedure TFileNameEditTest.TestAConvertedFormLoadsItsDialogKind;

  function Load(const AKind: string): TTyDialogKind;
  var
    f: TForm;
    txt: TStringStream;
    bin: TMemoryStream;
  begin
    f := TForm.CreateNew(nil);
    txt := TStringStream.Create('object F: TForm'#10 +
      '  object Ed: TTyFileNameEdit'#10 +
      '    DialogKind = ' + AKind + #10 +
      '    FileName = ''x.png'''#10 +
      '  end'#10 + 'end'#10);
    bin := TMemoryStream.Create;
    try
      ObjectTextToBinary(txt, bin);
      bin.Position := 0;
      bin.ReadComponent(f);
      Result := (f.FindComponent('Ed') as TTyFileNameEdit).DialogKind;
    finally
      bin.Free;
      txt.Free;
      f.Free;
    end;
  end;

begin
  AssertTrue('the property is typed with our TTyDialogKind',
    GetPropInfo(TTyFileNameEdit, 'DialogKind')^.PropType = TypeInfo(TTyDialogKind));
  AssertTrue('DialogKind = dkSave loads', Load('dkSave') = dkSave);
  AssertTrue('DialogKind = dkPictureOpen loads', Load('dkPictureOpen') = dkPictureOpen);
  AssertTrue('DialogKind = dkPictureSave loads', Load('dkPictureSave') = dkPictureSave);
  AssertEquals('LCL''s identifiers, in LCL''s order', 'dkOpen,dkSave,dkPictureOpen,dkPictureSave',
    GetEnumName(TypeInfo(TTyDialogKind), 0) + ',' + GetEnumName(TypeInfo(TTyDialogKind), 1) + ',' +
    GetEnumName(TypeInfo(TTyDialogKind), 2) + ',' + GetEnumName(TypeInfo(TTyDialogKind), 3));
end;

procedure TFileNameEditTest.TestFileNameIsTheTextAndHideDirectoriesShowsTheName;
var
  e: TFNX;
  full: string;
begin
  e := NewFNX(FForm);
  full := 'C:' + PathDelim + 'data' + PathDelim + 'a.txt';
  e.FileName := full;
  AssertEquals('FileName shows in the text', full, e.Text);
  e.HideDirectories := True;
  AssertEquals('HideDirectories: the name only', 'a.txt', e.Text);
  AssertEquals('FileName keeps the path', full, e.FileName);
  e.Text := 'b.txt';
  AssertEquals('a bare name typed stays in the folder', 'C:' + PathDelim + 'data' + PathDelim + 'b.txt',
    e.FileName);
  e.HideDirectories := False;
  AssertEquals('turned off, the whole path again', e.FileName, e.Text);
  e.Text := 'D:' + PathDelim + 'c.txt';
  AssertEquals('typed text is the file name', 'D:' + PathDelim + 'c.txt', e.FileName);
end;

procedure TFileNameEditTest.TestTheDialogGetsTheProperties;
var
  e: TFNX;
  tmp: string;
  d: TTyCustomFileDialog;
begin
  e := NewFNX(FForm);
  tmp := ExcludeTrailingPathDelimiter(GetTempDir);
  e.InitialDir := tmp;
  e.Filter := 'Text|*.txt|All|*.*';
  e.FilterIndex := 2;
  e.DialogTitle := 'Pick one';
  e.DialogOptions := [ofAllowMultiSelect, ofFileMustExist];
  e.FileName := 'nofolder' + PathDelim + 'x.txt';
  e.RunDialog;
  AssertEquals('ran once', 1, e.Ran);
  AssertEquals('InitialDir passed through', CleanAndExpandDirectory(tmp), e.SeenInitialDir);
  AssertEquals('Filter', 'Text|*.txt|All|*.*', e.SeenFilter);
  AssertEquals('FilterIndex', 2, e.SeenFilterIndex);
  AssertEquals('DialogTitle', 'Pick one', e.SeenTitle);
  AssertTrue('DialogOptions', e.SeenOptions = [ofAllowMultiSelect, ofFileMustExist]);
  AssertEquals('a folder that does not exist: only the name, so InitialDir decides', 'x.txt',
    e.SeenFileName);
  AssertTrue('OnFolderChange is hooked', e.SeenFolderHook);
  e.FileName := IncludeTrailingPathDelimiter(tmp) + 'y.txt';
  e.RunDialog;
  AssertEquals('an existing folder: the whole name', IncludeTrailingPathDelimiter(tmp) + 'y.txt',
    e.SeenFileName);
  e.InitialDir := '';
  d := e.MakeDialog(dkOpen);
  try
    AssertEquals('no InitialDir: none is forced', '', d.InitialDir);
  finally
    d.Free;
  end;
end;

procedure TFileNameEditTest.TestEachKindGetsItsDialog;
var
  e: TFNX;
begin
  e := NewFNX(FForm);
  e.DefaultExt := 'txt';
  e.DialogKind := dkOpen;
  e.RunDialog;
  AssertTrue('dkOpen: TTyOpenDialog', e.SeenClass = TTyOpenDialog);
  e.DialogKind := dkSave;
  e.RunDialog;
  AssertTrue('dkSave: TTySaveDialog', e.SeenClass = TTySaveDialog);
  AssertEquals('with DefaultExt', 'txt', e.SeenExt);
  e.DialogKind := dkPictureOpen;
  e.RunDialog;
  AssertTrue('dkPictureOpen: TTyOpenPictureDialog', e.SeenClass = TTyOpenPictureDialog);
  e.DialogKind := dkPictureSave;
  e.RunDialog;
  AssertTrue('dkPictureSave: TTySavePictureDialog', e.SeenClass = TTySavePictureDialog);
end;

procedure TFileNameEditTest.TestTheChoiceIsWrittenBack;
var
  e: TFNX;
begin
  e := NewFNX(FForm);
  e.OK := True;
  e.Answer := 'C:' + PathDelim + 'docs' + PathDelim + 'chosen.txt';
  e.AnswerFilter := 3;
  e.RunDialog;
  AssertEquals('FileName', e.Answer, e.FileName);
  AssertEquals('Text', e.Answer, e.Text);
  AssertEquals('the filter the user left it on', 3, e.FilterIndex);
  e.HideDirectories := True;
  e.Answer := 'C:' + PathDelim + 'docs' + PathDelim + 'other.txt';
  e.RunDialog;
  AssertEquals('HideDirectories: the name in the text', 'other.txt', e.Text);
  AssertEquals('the whole name in FileName', e.Answer, e.FileName);
end;

procedure TFileNameEditTest.TestAMultipleSelectionFillsDialogFiles;
var
  e: TFNX;
begin
  e := NewFNX(FForm);
  e.DialogOptions := e.DialogOptions + [ofAllowMultiSelect];
  e.OK := True;
  e.Answer := 'C:' + PathDelim + 'a.txt';
  e.AnswerFiles := 'C:' + PathDelim + 'a.txt' + LineEnding + 'C:' + PathDelim + 'b.txt';
  e.RunDialog;
  AssertEquals('two files', 2, e.DialogFiles.Count);
  AssertEquals('the second', 'C:' + PathDelim + 'b.txt', e.DialogFiles[1]);
  e.DialogKind := dkSave;
  e.AnswerFiles := '';
  e.RunDialog;
  AssertEquals('a save dialog leaves none', 0, e.DialogFiles.Count);
end;

procedure TFileNameEditTest.TestOnAcceptFileNameChangesOrVetoes;
var
  e: TFNX;
begin
  e := NewFNX(FForm);
  e.OnAcceptFileName := @Accept;
  e.OK := True;
  e.Answer := 'C:' + PathDelim + 'picked.txt';
  FAcceptAs := 'C:' + PathDelim + 'changed.txt';
  e.RunDialog;
  AssertEquals('the handler saw the choice', e.Answer, FAccepted);
  AssertEquals('and its change is written', 'C:' + PathDelim + 'changed.txt', e.FileName);
  FAcceptAs := '';
  e.Answer := 'C:' + PathDelim + 'vetoed.txt';
  e.AnswerFiles := 'C:' + PathDelim + 'vetoed.txt';
  e.RunDialog;
  AssertEquals('vetoed: the file name stays', 'C:' + PathDelim + 'changed.txt', e.FileName);
  AssertEquals('and DialogFiles too', 0, e.DialogFiles.Count);
  e.DialogKind := dkSave;
  FAcceptAs := 'C:' + PathDelim + 'saved-as.txt';
  e.RunDialog;
  AssertEquals('a save dialog asks it too', 'C:' + PathDelim + 'saved-as.txt', e.FileName);
end;

procedure TFileNameEditTest.TestCancelChangesNothing;
var
  e: TFNX;
begin
  e := NewFNX(FForm);
  e.FileName := 'keep.txt';
  e.OK := False;
  e.Answer := 'other.txt';
  e.AnswerFilter := 5;
  e.RunDialog;
  AssertEquals('cancelled: FileName kept', 'keep.txt', e.FileName);
  AssertEquals('FilterIndex kept', 0, e.FilterIndex);
end;

procedure TFileNameEditTest.TestTheButtonRunsTheDialog;
var
  e: TFNX;
  p: TPoint;
begin
  e := NewFNX(FForm);
  e.Font.PixelsPerInch := 96;
  p := CenterPoint(e.ButtonRect(96));
  TFNX(e).ClickButton;
  AssertEquals('ClickButton runs it', 1, e.Ran);
  e.ReadOnly := True;
  e.ClickButton;
  AssertEquals('read-only: it does not', 1, e.Ran);
  AssertTrue('precondition: a button to hit', p.X > 0);
end;

{ The default file icon is content: the button is as wide as it with the field's padding on
  both sides -- not the 18 px a chevron gets, where it sat on the frame. }
procedure TFileNameEditTest.TestTheDefaultIconGetsTheFieldsInset;
var
  e: TFNX;
  w: Integer;
begin
  e := NewFNX(FForm);
  e.Font.PixelsPerInch := 96;
  w := 16 + e.Pad;
  if w < 18 then w := 18;
  AssertEquals('auto width at 96 PPI', w, e.ButtonRect(96).Right - e.ButtonRect(96).Left);
  e.ButtonCaption := 'X';
  AssertTrue('a caption of its own measures the caption instead',
    e.ButtonRect(96).Right - e.ButtonRect(96).Left <> w);
end;

{ #335 review: the user's OnChange ran before the edit had taken the text as the file name, so
  it read the name of one keystroke before. LCL updates FileName first. }
procedure TFileNameEditTest.TestOnChangeSeesTheFileNameAlready;
var
  e: TFNX;
  i: Integer;
begin
  FSeen := TStringList.Create;
  try
    e := NewFNX(FForm);
    e.OnChange := @RecordFileName;
    e.InjectKey('a');
    e.InjectKey('b');
    e.Text := 'c.txt';
    e.SelectAll;
    e.InjectKey('d');
    AssertEquals('one OnChange per change', 4, FSeen.Count);
    for i := 0 to FSeen.Count - 1 do
      AssertEquals('OnChange #' + IntToStr(i) + ': FileName is the text already',
        Copy(FSeen[i], Pos('|', FSeen[i]) + 1, MaxInt), Copy(FSeen[i], 1, Pos('|', FSeen[i]) - 1));
  finally
    FreeAndNil(FSeen);
  end;
end;

procedure TFileNameEditTest.TestOnFolderChangeComesFromTheDialog;
var
  e: TFNX;
  d: TTyCustomFileDialog;
begin
  e := NewFNX(FForm);
  e.OnFolderChange := @CountFolder;
  d := e.MakeDialog(dkOpen);
  try
    AssertTrue('the dialog''s OnFolderChange is hooked', Assigned(d.OnFolderChange));
    d.OnFolderChange(d);
    AssertEquals('and reaches the edit''s', 1, FFolderChanges);
  finally
    d.Free;
  end;
end;

{ TFileDialogFolderChangeTest }

procedure TFileDialogFolderChangeTest.SetUp;
begin
  FRoot := IncludeTrailingPathDelimiter(GetTempDir) + 'ty335_folders';
  FFolderChanges := 0;
  MakeTree;
end;

procedure TFileDialogFolderChangeTest.MakeTree;
begin
  ForceDirectories(FRoot + PathDelim + 'shown');
  ForceDirectories(FRoot + PathDelim + '.hidden');
  {$IFDEF MSWINDOWS}
  FileSetAttr(FRoot + PathDelim + '.hidden', faDirectory or faHidden);
  {$ENDIF}
end;

procedure TFileDialogFolderChangeTest.TearDown;
begin
  {$IFDEF MSWINDOWS}
  FileSetAttr(FRoot + PathDelim + '.hidden', faDirectory);
  {$ENDIF}
  RemoveDir(FRoot + PathDelim + '.hidden');
  RemoveDir(FRoot + PathDelim + 'shown');
  RemoveDir(FRoot);
end;

procedure TFileDialogFolderChangeTest.CountFolder(Sender: TObject);
begin
  Inc(FFolderChanges);
end;

procedure TFileDialogFolderChangeTest.TestTheFileDialogReportsItsFolders;
var
  dlg: TTyOpenDialog;
  f: TTyFileDialogForm;
begin
  dlg := TTyOpenDialog.Create(nil);
  try
    dlg.InitialDir := FRoot;
    dlg.OnFolderChange := @CountFolder;
    f := dlg.BuildForm;
    try
      AssertEquals('the first folder shown is reported', 1, FFolderChanges);
      f.InitialDir := FRoot + PathDelim + 'shown';
      AssertEquals('moving to another is reported', 2, FFolderChanges);
      f.InitialDir := FRoot + PathDelim + 'shown';
      AssertEquals('the same one again is not', 2, FFolderChanges);
    finally
      f.Free;
    end;
  finally
    dlg.Free;
  end;
end;

initialization
  RegisterClasses([TTyFileNameEdit]);
  RegisterTest(TFileNameEditTest);
  RegisterTest(TFileDialogFolderChangeTest);
end.
