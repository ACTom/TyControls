unit test.dialogs.filebrowse;
{ #442. What the file dialogs tell a program while the user browses, what it can change in
  them, and the folder picker choosing several folders.

  Already there before #442 and not tested here: OnFolderChange (#335, test.filedialog.places).
  Added by #442 and tested here:
    - OnSelectionChange, with FileName / Files saying what is selected while the dialog is
      open, once per change, and a Cancel putting back what they held;
    - OnTypeChange, with FilterIndex already the new type, never for a type set in code;
    - OnIncludeItem, leaving single files and folders out of the list;
    - OkButtonLabel and FileNameLabel;
    - ExtraControl: the program's own control lent to the dialog and given back as it was;
    - TTySelectPathDialog with ofAllowMultiSelect: several folders in Files.

  Headless: the forms are built and driven through their list, box and tree, never shown. }
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Controls, Forms, Dialogs, ExtCtrls, LazFileUtils, fpcunit, testregistry,
  tyControls.Dialogs, tyControls.Dialogs.FileDialog, tyControls.Dialogs.SelectPath,
  tyControls.ShellListView, tyControls.FilterComboBox, tyControls.TreeView,
  tyControls.Button, tyControls.TyLabel, tyControls.CheckBox, tyControls.Controller,
  tyControls.StrConsts;
type
  TFileDialogBrowseTest = class(TTestCase)
  private
    FDir: string;
    FLog: TStringList;          // one line per event, in the order they came
    FDlg: TTyOpenDialog;
    FForm: TTyFileDialogForm;
    FRefuse: string;            // the name OnIncludeItem leaves out
    FSubIsFolder: Boolean;
    procedure Touch(const AName: string);
    function IndexOfName(const AName: string): Integer;
    procedure SelectionChange(Sender: TObject);
    procedure FolderChange(Sender: TObject);
    procedure TypeChange(Sender: TObject);
    procedure IncludeItem(Sender: TObject; const AFileName: string; AIsFolder: Boolean;
      var AInclude: Boolean);
    procedure Build;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestNothingSelectedIsNotNews;
    procedure TestSelectingAFileReportsItWhileTheDialogIsOpen;
    procedure TestOneSelectAllIsOneEvent;
    procedure TestClearingTheSelectionIsAChangeToo;
    procedure TestAnotherFolderReportsTheFolderThenItsSelection;
    procedure TestACancelPutsBackWhatTheFormWrote;
    procedure TestAnOkKeepsWhatTheUserChose;
    procedure TestPickingATypeSetsFilterIndexFirst;
    procedure TestATypeSetInCodeIsNotATypeChange;
    procedure TestIncludeItemLeavesOutWhatItRefuses;
  end;

  TFileDialogCustomizeTest = class(TTestCase)
  private
    FHost: TForm;
    FPanel: TPanel;
    FCheck: TTyCheckBox;
    function LabelCaptioned(AForm: TTyFileDialogForm; const ACaption: string): TTyLabel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheOkButtonTakesTheProgramsCaption;
    procedure TestTheFileNameLabelTakesTheProgramsCaption;
    procedure TestTheExtraControlIsShownBelowTheFileName;
    procedure TestTheExtraControlGoesBackAsItWas;
    procedure TestAnExtraControlFreedInTheDialogIsNotGivenBack;
    procedure TestTheComponentForgetsAFreedExtraControl;
  end;

  TSelectPathMultiTest = class(TTestCase)
  private
    FDir: string;
    function Child(AForm: TTySelectPathForm; const AName: string): PTyTreeNode;
    function Build(AOptions: TOpenOptions): TTySelectPathForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestSeveralSelectedFoldersAreFiles;
    procedure TestOneFolderIsFilesToo;
    procedure TestWithoutTheOptionTheTreeSelectsOne;
    procedure TestTheComponentTakesFiles;
  end;

implementation

type
  { FilterBox is protected: the tests pick a type the way the box's own pick does. }
  TFormAccess = class(TTyFileDialogForm);

function SamePath(const A, B: string): Boolean;
begin
  Result := CompareFilenames(ExcludeTrailingPathDelimiter(A), ExcludeTrailingPathDelimiter(B)) = 0;
end;

procedure RemoveTree(const ADir: string);
var
  sr: TSearchRec;
begin
  if FindFirst(ADir + PathDelim + '*', faAnyFile, sr) = 0 then
  try
    repeat
      if (sr.Name = '.') or (sr.Name = '..') then Continue;
      if (sr.Attr and faDirectory) <> 0 then
        RemoveTree(ADir + PathDelim + sr.Name)
      else
        DeleteFile(ADir + PathDelim + sr.Name);
    until FindNext(sr) <> 0;
  finally
    FindClose(sr);
  end;
  RemoveDir(ADir);
end;

{ TFileDialogBrowseTest }

procedure TFileDialogBrowseTest.SetUp;
begin
  FDir := IncludeTrailingPathDelimiter(GetTempDir)
        + Format('tyfdbrowse_%d_%d', [PtrUInt(Self), Random(MaxInt)]);
  ForceDirectories(FDir + PathDelim + 'sub');
  Touch('a.txt');
  Touch('b.txt');
  Touch('c.md');
  Touch('sub' + PathDelim + 'inner.txt');
  FLog := TStringList.Create;
  FDlg := TTyOpenDialog.Create(nil);
  FDlg.InitialDir := FDir;
  FDlg.Filter := 'Text (*.txt)|*.txt|All (*.*)|*.*';
  FDlg.FilterIndex := 2;
  FForm := nil;
  FRefuse := '';
  FSubIsFolder := False;
end;

procedure TFileDialogBrowseTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FDlg);
  FreeAndNil(FLog);
  RemoveTree(FDir);
end;

procedure TFileDialogBrowseTest.Touch(const AName: string);
begin
  with TStringList.Create do
    try Add('x'); SaveToFile(FDir + PathDelim + AName); finally Free; end;
end;

function TFileDialogBrowseTest.IndexOfName(const AName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to High(FForm.ShellList.Entries) do
    if FForm.ShellList.Entries[i].Name = AName then Exit(i);
  Result := -1;
end;

procedure TFileDialogBrowseTest.SelectionChange(Sender: TObject);
var
  d: TTyCustomFileDialog;
begin
  AssertSame('Sender is the component', FDlg, Sender);
  d := TTyCustomFileDialog(Sender);
  FLog.Add('sel ' + ExtractFileName(d.FileName) + ' [' + IntToStr(d.Files.Count) + ']');
end;

procedure TFileDialogBrowseTest.FolderChange(Sender: TObject);
begin
  if FForm = nil then
    FLog.Add('folder (the first, while BuildForm runs)')
  else
    FLog.Add('folder ' + ExtractFileName(ExcludeTrailingPathDelimiter(FForm.CurrentDirectory)));
end;

procedure TFileDialogBrowseTest.TypeChange(Sender: TObject);
begin
  AssertSame('Sender is the component', FDlg, Sender);
  FLog.Add('type ' + IntToStr(TTyCustomFileDialog(Sender).FilterIndex));
end;

procedure TFileDialogBrowseTest.IncludeItem(Sender: TObject; const AFileName: string;
  AIsFolder: Boolean; var AInclude: Boolean);
begin
  AssertSame('Sender is the component', FDlg, Sender);
  if ExtractFileName(AFileName) = 'sub' then FSubIsFolder := AIsFolder;
  if ExtractFileName(AFileName) = FRefuse then AInclude := False;
end;

procedure TFileDialogBrowseTest.Build;
begin
  FDlg.OnSelectionChange := @SelectionChange;
  FDlg.OnTypeChange := @TypeChange;
  FForm := FDlg.BuildForm;
end;

procedure TFileDialogBrowseTest.TestNothingSelectedIsNotNews;
begin
  FDlg.FileName := FDir + PathDelim + 'seed.txt';
  Build;
  AssertEquals('building the dialog, with nothing selected, raises nothing', '', FLog.Text);
  AssertEquals('and the seeded name stands', FDir + PathDelim + 'seed.txt', FDlg.FileName);
end;

procedure TFileDialogBrowseTest.TestSelectingAFileReportsItWhileTheDialogIsOpen;
begin
  Build;
  FForm.ShellList.ItemIndex := IndexOfName('a.txt');
  AssertEquals('one event, the component already holding the file', 'sel a.txt [1]',
    Trim(FLog.Text));
  AssertTrue('FileName is its full path: ' + FDlg.FileName,
    SamePath(FDir + PathDelim + 'a.txt', FDlg.FileName));
  AssertEquals('Files holds it', 1, FDlg.Files.Count);
  AssertTrue('the form says the same', SamePath(FDlg.FileName, FForm.FileName));
  FForm.ShellList.ItemIndex := IndexOfName('sub');
  AssertEquals('a folder is a selection too', 'sel sub [1]', FLog[1]);
end;

procedure TFileDialogBrowseTest.TestOneSelectAllIsOneEvent;
begin
  FDlg.Options := [ofAllowMultiSelect];
  Build;
  FForm.ShellList.SelectAll;
  AssertEquals('one event for four rows: ' + FLog.Text, 1, FLog.Count);
  AssertEquals('every item is in Files', 4, FDlg.Files.Count);
  AssertTrue('and the event saw them all: ' + FLog[0], Pos('[4]', FLog[0]) > 0);
end;

procedure TFileDialogBrowseTest.TestClearingTheSelectionIsAChangeToo;
begin
  FDlg.Options := [ofAllowMultiSelect];
  Build;
  FForm.ShellList.SelectAll;
  FForm.ShellList.ClearSelection;
  AssertEquals('two events: ' + FLog.Text, 2, FLog.Count);
  AssertEquals('nothing selected: FileName empty', '', FDlg.FileName);
  AssertEquals('and Files', 0, FDlg.Files.Count);
end;

procedure TFileDialogBrowseTest.TestAnotherFolderReportsTheFolderThenItsSelection;
begin
  FDlg.OnFolderChange := @FolderChange;
  Build;
  FLog.Clear;   { the first folder's report }
  FForm.ShellList.ItemIndex := IndexOfName('a.txt');
  FForm.ShellList.LoadDirectory(FDir + PathDelim + 'sub');
  AssertEquals('select, then the folder, then the selection it left behind: ' + FLog.Text,
    'sel a.txt [1]' + LineEnding + 'folder sub' + LineEnding + 'sel  [0]' + LineEnding, FLog.Text);
end;

procedure TFileDialogBrowseTest.TestACancelPutsBackWhatTheFormWrote;
begin
  FDlg.FileName := 'C:\seed\s.txt';
  FDlg.Files.Add('C:\seed\s.txt');
  Build;
  FForm.ShellList.ItemIndex := IndexOfName('a.txt');
  TFormAccess(FForm).FilterBox.ItemIndex := 0;
  AssertTrue('setup: the dialog wrote the selection', SamePath(FDir + PathDelim + 'a.txt', FDlg.FileName));
  AssertEquals('setup: and the type', 1, FDlg.FilterIndex);
  FDlg.ApplyResult(False, '', nil);
  AssertEquals('Cancel: FileName as it was', 'C:\seed\s.txt', FDlg.FileName);
  AssertEquals('Files as they were', 'C:\seed\s.txt', Trim(FDlg.Files.Text));
  AssertEquals('FilterIndex as it was', 2, FDlg.FilterIndex);
  FDlg.FileName := 'C:\later\l.txt';
  FDlg.ApplyResult(False, '', nil);
  AssertEquals('a second ApplyResult has nothing left to put back', 'C:\later\l.txt', FDlg.FileName);
end;

procedure TFileDialogBrowseTest.TestAnOkKeepsWhatTheUserChose;
begin
  FDlg.Options := [ofNoChangeDir];
  Build;
  FForm.ShellList.ItemIndex := IndexOfName('a.txt');
  TFormAccess(FForm).FilterBox.ItemIndex := 0;
  FDlg.ApplyResult(True, FDir + PathDelim + 'b.txt', nil);
  AssertEquals('OK: the result', FDir + PathDelim + 'b.txt', FDlg.FileName);
  AssertEquals('and the type the user picked', 1, FDlg.FilterIndex);
end;

procedure TFileDialogBrowseTest.TestPickingATypeSetsFilterIndexFirst;
begin
  Build;
  TFormAccess(FForm).FilterBox.ItemIndex := 0;
  AssertEquals('one event, FilterIndex already the new type', 'type 1', Trim(FLog.Text));
  AssertEquals('the form says the same', 1, FForm.FilterIndex);
end;

procedure TFileDialogBrowseTest.TestATypeSetInCodeIsNotATypeChange;
begin
  Build;
  AssertEquals('BuildForm set FilterIndex 2: no event', '', FLog.Text);
  FForm.FilterIndex := 1;
  AssertEquals('nor for the form''s FilterIndex set in code', '', FLog.Text);
  AssertEquals('which did take', 1, FForm.FilterIndex);
end;

procedure TFileDialogBrowseTest.TestIncludeItemLeavesOutWhatItRefuses;
begin
  FRefuse := 'b.txt';
  FDlg.OnIncludeItem := @IncludeItem;
  Build;
  AssertTrue('a.txt is listed', IndexOfName('a.txt') >= 0);
  AssertEquals('b.txt is not', -1, IndexOfName('b.txt'));
  AssertTrue('a folder is asked about too, as one', FSubIsFolder);
  FRefuse := 'sub';
  FForm.ShellList.UpdateView;
  AssertEquals('and can be left out', -1, IndexOfName('sub'));
  AssertTrue('b.txt is back', IndexOfName('b.txt') >= 0);
end;

{ TFileDialogCustomizeTest }

procedure TFileDialogCustomizeTest.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FPanel := TPanel.Create(FHost);
  FPanel.Parent := FHost;
  FPanel.SetBounds(5, 6, 300, 40);
  FPanel.Visible := False;
  FCheck := TTyCheckBox.Create(FHost);
  FCheck.Parent := FPanel;
  FCheck.Caption := 'Open read-only';
  FCheck.SetBounds(4, 4, 160, 24);
end;

procedure TFileDialogCustomizeTest.TearDown;
begin
  FreeAndNil(FHost);
end;

function TFileDialogCustomizeTest.LabelCaptioned(AForm: TTyFileDialogForm;
  const ACaption: string): TTyLabel;
var
  i: Integer;
begin
  for i := 0 to AForm.ControlCount - 1 do
    if (AForm.Controls[i] is TTyLabel) and (TTyLabel(AForm.Controls[i]).Caption = ACaption) then
      Exit(TTyLabel(AForm.Controls[i]));
  Result := nil;
end;

procedure TFileDialogCustomizeTest.TestTheOkButtonTakesTheProgramsCaption;
var
  o: TTyOpenDialog;
  s: TTySaveDialog;
  f: TTyFileDialogForm;
  w: Integer;
begin
  o := TTyOpenDialog.Create(nil);
  s := TTySaveDialog.Create(nil);
  try
    f := o.BuildForm;
    try
      AssertEquals('open: its own caption by default', rsFdBtnOpen, f.OkButton.Caption);
      w := f.OkButton.Width;
    finally f.Free; end;
    f := s.BuildForm;
    try AssertEquals('save: its own', rsFdBtnSave, f.OkButton.Caption); finally f.Free; end;
    o.OkButtonLabel := 'Import the selected project files';
    f := o.BuildForm;
    try
      AssertEquals('the program''s caption', 'Import the selected project files', f.OkButton.Caption);
      AssertTrue('and the button is as wide as it needs', f.OkButton.Width > w);
      AssertTrue('it is still the default button', f.OkButton.Default);
      AssertEquals('and still OK', Ord(mrOK), Ord(f.OkButton.ModalResult));
    finally f.Free; end;
    { Set on a form that is already built: the strip makes room for it. }
    o.OkButtonLabel := '';
    f := o.BuildForm;
    try
      f.OkButtonLabel := 'Import the selected project files';
      AssertTrue('the button grew', f.OkButton.Width > w);
      AssertTrue('and Cancel, left of it, moved out of its way',
        f.Buttons[1].Left + f.Buttons[1].Width <= f.OkButton.Left);
      f.OkButtonLabel := '';
      AssertEquals('empty again: the dialog''s own', rsFdBtnOpen, f.OkButton.Caption);
    finally f.Free; end;
  finally s.Free; o.Free; end;
end;

procedure TFileDialogCustomizeTest.TestTheFileNameLabelTakesTheProgramsCaption;
var
  o: TTyOpenDialog;
  f: TTyFileDialogForm;
  lbl: TTyLabel;
  pw, ph: Integer;
begin
  o := TTyOpenDialog.Create(nil);
  try
    f := o.BuildForm;
    try
      AssertNotNull('its own caption by default', LabelCaptioned(f, rsFdFileNameLbl));
    finally f.Free; end;
    o.FileNameLabel := 'Project file to import:';
    f := o.BuildForm;
    try
      lbl := LabelCaptioned(f, 'Project file to import:');
      AssertNotNull('the program''s caption', lbl);
      AssertNull('in place of the dialog''s', LabelCaptioned(f, rsFdFileNameLbl));
      pw := 0; ph := 0;
      lbl.GetPreferredSize(pw, ph, True);
      AssertTrue('the label is as wide as its caption needs', lbl.Width >= pw);
      AssertTrue('and the name box starts after it', f.NameEdit.Left >= lbl.Left + lbl.Width);
    finally f.Free; end;
  finally o.Free; end;
end;

procedure TFileDialogCustomizeTest.TestTheExtraControlIsShownBelowTheFileName;
var
  o: TTyOpenDialog;
  f: TTyFileDialogForm;
  plainH: Integer;
  cr: TRect;
begin
  o := TTyOpenDialog.Create(nil);
  try
    f := o.BuildForm;
    try plainH := f.ClientHeight; finally f.Free; end;
    o.ExtraControl := FPanel;
    f := o.BuildForm;
    try
      AssertSame('the panel is in the dialog', f, FPanel.Parent);
      AssertTrue('and shown', FPanel.Visible);
      AssertEquals('the window grew by the row and its gap', plainH + 40 + f.Px(8), f.ClientHeight);
      AssertEquals('it keeps its height', 40, FPanel.Height);
      AssertTrue('it is below the file name box',
        FPanel.Top >= f.NameEdit.Top + f.NameEdit.Height);
      AssertEquals('it starts where the file name label starts',
        LabelCaptioned(f, rsFdFileNameLbl).Left, FPanel.Left);
      cr := f.ContentRect;
      AssertTrue('it is inside the content', (FPanel.Top + FPanel.Height <= cr.Bottom)
        and (FPanel.Left + FPanel.Width <= cr.Right));
      AssertEquals('as wide as the row: the right edge is the filter box''s',
        TFormAccess(f).FilterBox.Left + TFormAccess(f).FilterBox.Width, FPanel.Left + FPanel.Width);
      AssertSame('its controls come along', FPanel, FCheck.Parent);
    finally f.Free; end;
  finally o.Free; end;
end;

procedure TFileDialogCustomizeTest.TestTheExtraControlGoesBackAsItWas;
var
  o: TTyOpenDialog;
  f: TTyFileDialogForm;
  ctl: TTyStyleController;
begin
  ctl := TTyStyleController.Create(nil);
  o := TTyOpenDialog.Create(nil);
  try
    FPanel.Align := alBottom;
    FPanel.SetBounds(5, 6, 300, 40);
    FPanel.Align := alNone;   { alNone again: the bounds are what come back }
    FPanel.Anchors := [akLeft, akBottom];
    o.ExtraControl := FPanel;
    f := o.BuildForm;
    try
      AssertEquals('in the dialog: no alignment', Ord(alNone), Ord(FPanel.Align));
      { What showing the dialog does: theme everything in it. }
      f.Controller := ctl;
      f.ApplyControllerNow;
      AssertSame('setup: the dialog themed the check box', ctl, FCheck.Controller);
    finally f.Free; end;
    AssertSame('back on its form', FHost, FPanel.Parent);
    AssertFalse('hidden again', FPanel.Visible);
    AssertEquals('where it was: left', 5, FPanel.Left);
    AssertEquals('top', 6, FPanel.Top);
    AssertEquals('width', 300, FPanel.Width);
    AssertEquals('height', 40, FPanel.Height);
    AssertTrue('its anchors', FPanel.Anchors = [akLeft, akBottom]);
    AssertNull('and the check box has the controller it had', FCheck.Controller);
    AssertSame('the component still knows it', FPanel, o.ExtraControl);
  finally o.Free; ctl.Free; end;
end;

procedure TFileDialogCustomizeTest.TestAnExtraControlFreedInTheDialogIsNotGivenBack;
var
  o: TTyOpenDialog;
  f: TTyFileDialogForm;
begin
  o := TTyOpenDialog.Create(nil);
  try
    o.ExtraControl := FPanel;
    f := o.BuildForm;
    try
      FreeAndNil(FPanel);
      AssertNull('the form forgot it', f.ExtraControl);
    finally f.Free; end;   { must not touch the freed panel }
    AssertNull('and so did the component', o.ExtraControl);
  finally o.Free; end;
end;

procedure TFileDialogCustomizeTest.TestTheComponentForgetsAFreedExtraControl;
var
  o: TTyOpenDialog;
begin
  o := TTyOpenDialog.Create(nil);
  try
    o.ExtraControl := FPanel;
    FreeAndNil(FPanel);
    AssertNull('a freed control is not lent to the next dialog', o.ExtraControl);
  finally o.Free; end;
end;

{ TSelectPathMultiTest }

procedure TSelectPathMultiTest.SetUp;
begin
  FDir := IncludeTrailingPathDelimiter(GetTempDir)
        + Format('tyspmulti_%d_%d', [PtrUInt(Self), Random(MaxInt)]);
  ForceDirectories(FDir + PathDelim + 'one');
  ForceDirectories(FDir + PathDelim + 'two');
  ForceDirectories(FDir + PathDelim + 'three');
end;

procedure TSelectPathMultiTest.TearDown;
begin
  RemoveTree(FDir);
end;

function TSelectPathMultiTest.Build(AOptions: TOpenOptions): TTySelectPathForm;
begin
  Result := TyBuildSelectPathDialog('', FDir);
  Result.Options := AOptions;
  Result.Tree.Expanded[Result.Tree.GetFirst] := True;
end;

function TSelectPathMultiTest.Child(AForm: TTySelectPathForm; const AName: string): PTyTreeNode;
var
  n: PTyTreeNode;
begin
  n := AForm.Tree.GetFirstChild(AForm.Tree.GetFirst);
  while n <> nil do
  begin
    if AForm.NodeText(n) = AName then Exit(n);
    n := AForm.Tree.GetNextSibling(n);
  end;
  Fail('no folder ' + AName);
  Result := nil;
end;

procedure TSelectPathMultiTest.TestSeveralSelectedFoldersAreFiles;
var
  f: TTySelectPathForm;
begin
  f := Build([ofAllowMultiSelect]);
  try
    AssertTrue('ofAllowMultiSelect lets the tree select several', f.Tree.MultiSelect);
    f.Tree.FocusedNode := Child(f, 'one');
    f.Tree.SelectRange(Child(f, 'one'), Child(f, 'three'));   { Shift + click }
    AssertEquals('setup: two selected', 2, f.Tree.SelectionCount);
    f.ModalResult := mrOK;
    AssertTrue('OK goes through', f.CloseQuery);
    AssertEquals('both are Files', 2, f.Files.Count);
    AssertTrue('in tree order: one', SamePath(FDir + PathDelim + 'one', f.Files[0]));
    AssertTrue('three', SamePath(FDir + PathDelim + 'three', f.Files[1]));
    AssertTrue('Directory is the focused one', SamePath(FDir + PathDelim + 'one', f.Directory));
  finally f.Free; end;
end;

procedure TSelectPathMultiTest.TestOneFolderIsFilesToo;
var
  f: TTySelectPathForm;
begin
  f := Build([ofAllowMultiSelect]);
  try
    f.Tree.FocusedNode := Child(f, 'two');
    f.ModalResult := mrOK;
    AssertTrue('OK goes through', f.CloseQuery);
    AssertEquals('one folder', 1, f.Files.Count);
    AssertTrue('the one Directory names', SamePath(f.Directory, f.Files[0]));
  finally f.Free; end;
end;

procedure TSelectPathMultiTest.TestWithoutTheOptionTheTreeSelectsOne;
var
  f: TTySelectPathForm;
begin
  f := Build([]);
  try
    AssertFalse('one at a time', f.Tree.MultiSelect);
    f.Tree.FocusedNode := Child(f, 'one');
    { The user cannot select a second folder here; code can, and OK still takes one. }
    f.Tree.SelectRange(Child(f, 'one'), Child(f, 'three'));
    AssertEquals('setup: code selected two', 2, f.Tree.SelectionCount);
    f.ModalResult := mrOK;
    AssertTrue('OK goes through', f.CloseQuery);
    AssertEquals('one folder in Files', 1, f.Files.Count);
    AssertTrue('the one Directory names', SamePath(f.Directory, f.Files[0]));
  finally f.Free; end;
end;

procedure TSelectPathMultiTest.TestTheComponentTakesFiles;
var
  d: TTySelectPathDialog;
  f: TTySelectPathForm;
begin
  d := TTySelectPathDialog.Create(nil);
  try
    d.Root := FDir;
    d.Options := [ofAllowMultiSelect, ofNoResolveLinks];
    f := d.BuildForm;
    try
      AssertTrue('the option reaches the tree', f.Tree.MultiSelect);
      f.Tree.Expanded[f.Tree.GetFirst] := True;
      f.Tree.FocusedNode := Child(f, 'one');
      f.Tree.SelectRange(Child(f, 'one'), Child(f, 'three'));
      f.ModalResult := mrOK;
      AssertTrue('OK goes through', f.CloseQuery);
      d.TakeResult(f);
    finally f.Free; end;
    AssertEquals('Files', 2, d.Files.Count);
    AssertTrue('one', SamePath(FDir + PathDelim + 'one', d.Files[0]));
    AssertTrue('three', SamePath(FDir + PathDelim + 'three', d.Files[1]));
    AssertTrue('Directory', SamePath(FDir + PathDelim + 'one', d.Directory));
  finally d.Free; end;
end;

initialization
  RegisterTest(TFileDialogBrowseTest);
  RegisterTest(TFileDialogCustomizeTest);
  RegisterTest(TSelectPathMultiTest);
end.
