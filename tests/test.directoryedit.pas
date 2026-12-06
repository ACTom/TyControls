unit test.directoryedit;
{$mode objfpc}{$H+}

{ #336 TTyDirectoryEdit -- LCL's TDirectoryEdit on TTyCustomEditButton -- and the ShowHidden the
  folder picker gained for it.

  No dialog is ever shown: the edit's ExecuteDialog seam is overridden to stand in for the user,
  and the picker's form is only built (BuildForm), never run. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Forms, Dialogs, LazFileUtils,
  fpcunit, testregistry, EditBtn,
  tyControls.Edit, tyControls.EditButton, tyControls.Dialogs.SelectPath, tyControls.TreeView,
  tyControls.DirectoryEdit;

type
  TDirectoryEditTest = class(TTestCase)
  private
    FForm: TForm;
    FDir: string;
    FAcceptAs: string;
    FAccepted: string;
    procedure Accept(Sender: TObject; var Value: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultsAreLclsAndTheConstructors;
    procedure TestTheDialogStartsAtDirectoryOrRootDir;
    procedure TestTheChoiceIsWrittenBack;
    procedure TestOnAcceptDirectoryChangesOrVetoes;
    procedure TestShowHiddenReachesThePicker;
    procedure TestTheDefaultIconGetsTheFieldsInset;
  end;

  { The folder picker's ShowHidden. }
  TSelectPathShowHiddenTest = class(TTestCase)
  private
    FRoot: string;
    FFolderChanges: Integer;
    procedure CountFolder(Sender: TObject);
    procedure MakeTree;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestThePickerListsHiddenFoldersOnlyWithShowHidden;
  end;

implementation

type
  TDEX = class(TTyDirectoryEdit)
  public
    Ran: Integer;
    OK: Boolean;
    Answer: string;
    SeenDirectory, SeenCaption, SeenRoot: string;
    SeenOptions: TOpenOptions;
    SeenShowHidden: Boolean;
    function ExecuteDialog(ADialog: TTySelectPathDialog): Boolean; override;
    function Pad: Integer;
    function MakeDialog: TTySelectPathDialog;
  end;

function TDEX.ExecuteDialog(ADialog: TTySelectPathDialog): Boolean;
begin
  Inc(Ran);
  SeenDirectory := ADialog.Directory;
  SeenCaption := ADialog.Caption;
  SeenRoot := ADialog.Root;
  SeenOptions := ADialog.Options;
  SeenShowHidden := ADialog.ShowHidden;
  Result := OK;
  if OK then ADialog.Directory := Answer;
end;

function TDEX.Pad: Integer;
begin
  Result := CurrentStyle.Padding.Left + CurrentStyle.Padding.Right;
end;

function TDEX.MakeDialog: TTySelectPathDialog;
begin
  Result := CreateDialog;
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

{ TDirectoryEditTest }

procedure TDirectoryEditTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 400, 200);
  FDir := ExcludeTrailingPathDelimiter(GetTempDir);
  FAcceptAs := #0;
  FAccepted := '';
end;

procedure TDirectoryEditTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TDirectoryEditTest.Accept(Sender: TObject; var Value: string);
begin
  FAccepted := Value;
  if FAcceptAs <> #0 then Value := FAcceptAs;
end;

function NewDEX(AOwner: TForm): TDEX;
begin
  Result := TDEX.Create(AOwner);
  Result.Parent := AOwner;
  Result.SetBounds(10, 10, 200, 28);
end;

procedure TDirectoryEditTest.TestDefaultsAreLclsAndTheConstructors;
var
  e: TDEX;
begin
  e := NewDEX(FForm);
  AssertTrue('DialogOptions = DefaultOpenDialogOptions', e.DialogOptions = DefaultOpenDialogOptions);
  AssertFalse('ShowHidden', e.ShowHidden);
  CheckDeclaredDefault(e, 'DialogOptions');
  CheckDeclaredDefault(e, 'ShowHidden');
  e.Directory := FDir;
  AssertEquals('Directory is the text', FDir, e.Text);
  e.Text := 'typed';
  AssertEquals('and the text is Directory', 'typed', e.Directory);
end;

procedure TDirectoryEditTest.TestTheDialogStartsAtDirectoryOrRootDir;
var
  e: TDEX;
begin
  e := NewDEX(FForm);
  e.RootDir := 'R:' + PathDelim + 'root';
  e.DialogTitle := 'Where?';
  e.DialogOptions := [ofPathMustExist];
  e.Directory := FDir;
  e.RunDialog;
  AssertEquals('an existing Directory: the picker starts there', FDir, e.SeenDirectory);
  AssertEquals('DialogTitle', 'Where?', e.SeenCaption);
  AssertTrue('DialogOptions', e.SeenOptions = [ofPathMustExist]);
  AssertEquals('RootDir does not shut the picker in (LCL: it is only where to start)', '',
    e.SeenRoot);
  e.Directory := FDir + PathDelim + 'no-such-folder-334';
  e.RunDialog;
  AssertEquals('a Directory that does not exist: RootDir', 'R:' + PathDelim + 'root', e.SeenDirectory);
end;

procedure TDirectoryEditTest.TestTheChoiceIsWrittenBack;
var
  e: TDEX;
begin
  e := NewDEX(FForm);
  e.Directory := 'old';
  e.OK := False;
  e.Answer := FDir;
  e.RunDialog;
  AssertEquals('cancelled: kept', 'old', e.Directory);
  e.OK := True;
  e.RunDialog;
  AssertEquals('chosen: written', FDir, e.Directory);
end;

procedure TDirectoryEditTest.TestOnAcceptDirectoryChangesOrVetoes;
var
  e: TDEX;
begin
  e := NewDEX(FForm);
  e.OnAcceptDirectory := @Accept;
  e.OK := True;
  e.Answer := FDir;
  FAcceptAs := FDir + PathDelim + 'sub';
  e.RunDialog;
  AssertEquals('the handler saw the choice', FDir, FAccepted);
  AssertEquals('its change is written', FDir + PathDelim + 'sub', e.Directory);
  FAcceptAs := '';
  e.Answer := 'elsewhere';
  e.RunDialog;
  AssertEquals('vetoed: kept', FDir + PathDelim + 'sub', e.Directory);
end;

{ The default folder icon is content: the button is as wide as it with the field's padding on
  both sides -- not the 18 px a chevron gets, where it sat on the frame. }
procedure TDirectoryEditTest.TestTheDefaultIconGetsTheFieldsInset;
var
  e: TDEX;
  w: Integer;
begin
  e := NewDEX(FForm);
  e.Font.PixelsPerInch := 96;
  w := 16 + e.Pad;
  if w < 18 then w := 18;
  AssertEquals('auto width at 96 PPI', w, e.ButtonRect(96).Right - e.ButtonRect(96).Left);
  e.ButtonCaption := 'X';
  AssertTrue('a caption of its own measures the caption instead',
    e.ButtonRect(96).Right - e.ButtonRect(96).Left <> w);
end;

procedure TDirectoryEditTest.TestShowHiddenReachesThePicker;
var
  e: TDEX;
begin
  e := NewDEX(FForm);
  e.RunDialog;
  AssertFalse('ShowHidden off: the picker hides them', e.SeenShowHidden);
  e.ShowHidden := True;
  e.RunDialog;
  AssertTrue('ShowHidden on: it lists them', e.SeenShowHidden);
  e.ShowHidden := False;
  e.DialogOptions := e.DialogOptions + [ofForceShowHidden];
  e.RunDialog;
  AssertTrue('ofForceShowHidden lists them too', e.SeenShowHidden);
end;

{ TSelectPathShowHiddenTest }

procedure TSelectPathShowHiddenTest.SetUp;
begin
  FRoot := IncludeTrailingPathDelimiter(GetTempDir) + 'ty336_hidden';
  FFolderChanges := 0;
  MakeTree;
end;

procedure TSelectPathShowHiddenTest.MakeTree;
begin
  ForceDirectories(FRoot + PathDelim + 'shown');
  ForceDirectories(FRoot + PathDelim + '.hidden');
  {$IFDEF MSWINDOWS}
  FileSetAttr(FRoot + PathDelim + '.hidden', faDirectory or faHidden);
  {$ENDIF}
end;

procedure TSelectPathShowHiddenTest.TearDown;
begin
  {$IFDEF MSWINDOWS}
  FileSetAttr(FRoot + PathDelim + '.hidden', faDirectory);
  {$ENDIF}
  RemoveDir(FRoot + PathDelim + '.hidden');
  RemoveDir(FRoot + PathDelim + 'shown');
  RemoveDir(FRoot);
end;

procedure TSelectPathShowHiddenTest.CountFolder(Sender: TObject);
begin
  Inc(FFolderChanges);
end;

procedure TSelectPathShowHiddenTest.TestThePickerListsHiddenFoldersOnlyWithShowHidden;
var
  dlg: TTySelectPathDialog;

  function Children(AShowHidden: Boolean): Integer;
  var
    dlg: TTySelectPathDialog;
    f: TTySelectPathForm;
    root, child: PTyTreeNode;
  begin
    dlg := TTySelectPathDialog.Create(nil);
    try
      dlg.Root := FRoot;
      dlg.ShowHidden := AShowHidden;
      f := dlg.BuildForm;
      try
        root := f.Tree.GetFirst;
        f.Tree.Expanded[root] := True;
        Result := 0;
        child := f.Tree.GetFirstChild(root);
        while child <> nil do
        begin
          Inc(Result);
          child := f.Tree.GetNextSibling(child);
        end;
      finally
        f.Free;
      end;
    finally
      dlg.Free;
    end;
  end;

begin
  AssertEquals('precondition: both folders on disk', 2, Length(TySubdirectories(FRoot)));
  AssertEquals('the helper leaves the hidden one out when asked', 1,
    Length(TySubdirectories(FRoot, False)));
  AssertEquals('ShowHidden (the default): both listed', 2, Children(True));
  AssertEquals('ShowHidden off: the hidden one is not', 1, Children(False));
  dlg := TTySelectPathDialog.Create(nil);
  try
    AssertTrue('the dialog''s default keeps what the picker always did', dlg.ShowHidden);
  finally
    dlg.Free;
  end;
end;

initialization
  RegisterClasses([TTyDirectoryEdit]);
  RegisterTest(TDirectoryEditTest);
  RegisterTest(TSelectPathShowHiddenTest);
end.
