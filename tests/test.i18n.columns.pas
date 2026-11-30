unit test.i18n.columns;
{$mode objfpc}{$H+}

{ #290: a column caption written in a form file under Header.Columns is translated like the
  form's other captions.

  LCLTranslator finds the component a property belongs to by walking GetOwner upwards from the
  object that holds it (GetIdentifierPath). A column answers with its collection, the collection
  with the header; the header, a TPersistent, must answer with the control, or the walk ends in
  nil and the caption is skipped.

  The first three tests run LCL's own TPOTranslator over a live form -- the path SetDefaultLang
  takes for open forms -- with a catalogue built in memory; the global translator is put back
  afterwards. The last walks GetOwner by hand from a column to the control. }

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, fpcunit, testregistry,
  LResources, Translations, LCLTranslator,
  tyControls.Columns, tyControls.Grid, tyControls.ListView, tyControls.TreeView;

type
  TI18nColumnsTest = class(TTestCase)
  published
    procedure TestGridColumnCaptionTranslated;
    procedure TestListViewColumnCaptionTranslated;
    procedure TestTreeViewColumnCaptionTranslated;
    procedure TestColumnOwnerWalkReachesControl;
  end;

implementation

type
  { Reaches the protected GetOwner of TPersistent. }
  TPersistentWalk = class(TPersistent);

const
  PO =
    'msgid ""' + LineEnding +
    'msgstr "Content-Type: text/plain; charset=UTF-8\n"' + LineEnding + LineEnding +
    '#: test.column' + LineEnding + 'msgid "Customer name"' + LineEnding +
    'msgstr "CUSTOMER NAME"' + LineEnding + LineEnding +
    '#: test.label' + LineEnding + 'msgid "Plain caption"' + LineEnding +
    'msgstr "PLAIN CAPTION"' + LineEnding;

{ Runs the translator over AForm; the label proves the mechanism ran at all. }
procedure TranslateForm(AForm: TForm; ALabel: TLabel);
var
  ss: TStringStream;
  tr: TPOTranslator;
  old: TAbstractTranslator;
begin
  ss := TStringStream.Create(PO);
  tr := TPOTranslator.Create(TPOFile.Create(ss, True));   // owns the TPOFile
  old := LRSTranslator;
  LRSTranslator := tr;
  try
    ALabel.Caption := 'Plain caption';
    tr.UpdateTranslation(AForm);
  finally
    LRSTranslator := old;
    tr.Free;
    ss.Free;
  end;
  TAssert.AssertEquals('an ordinary caption on the form is translated', 'PLAIN CAPTION', ALabel.Caption);
end;

// red when TTyCustomHeader.GetOwner does not return the owning control, or the grid never sets it
procedure TI18nColumnsTest.TestGridColumnCaptionTranslated;
var
  form: TForm;
  lbl: TLabel;
  grid: TTyStringGrid;
  col: TCollectionItem;
begin
  form := TForm.CreateNew(nil);
  try
    lbl := TLabel.Create(form);
    lbl.Name := 'Label1';
    lbl.Parent := form;
    grid := TTyStringGrid.Create(form);
    grid.Name := 'Grid1';
    grid.Parent := form;
    col := grid.Header.Columns.Add;
    TTyColumn(col).Text := 'Customer name';
    TranslateForm(form, lbl);
    AssertEquals('the grid column caption', 'CUSTOMER NAME', TTyColumn(col).Text);
  finally
    form.Free;
  end;
end;

// red when TTyCustomHeader.GetOwner does not return the owning control, or the list view never sets it
procedure TI18nColumnsTest.TestListViewColumnCaptionTranslated;
var
  form: TForm;
  lbl: TLabel;
  lv: TTyListView;
  col: TCollectionItem;
begin
  form := TForm.CreateNew(nil);
  try
    lbl := TLabel.Create(form);
    lbl.Name := 'Label1';
    lbl.Parent := form;
    lv := TTyListView.Create(form);
    lv.Name := 'List1';
    lv.Parent := form;
    col := lv.Header.Columns.Add;
    TTyColumn(col).Text := 'Customer name';
    TranslateForm(form, lbl);
    AssertEquals('the list view column caption', 'CUSTOMER NAME', TTyColumn(col).Text);
  finally
    form.Free;
  end;
end;

// red when TTyCustomHeader.GetOwner does not return the owning control, or the tree view never sets it
procedure TI18nColumnsTest.TestTreeViewColumnCaptionTranslated;
var
  form: TForm;
  lbl: TLabel;
  tv: TTyTreeView;
  col: TCollectionItem;
begin
  form := TForm.CreateNew(nil);
  try
    lbl := TLabel.Create(form);
    lbl.Name := 'Label1';
    lbl.Parent := form;
    tv := TTyTreeView.Create(form);
    tv.Name := 'Tree1';
    tv.Parent := form;
    col := tv.Header.Columns.Add;
    TTyColumn(col).Text := 'Customer name';
    TranslateForm(form, lbl);
    AssertEquals('the tree view column caption', 'CUSTOMER NAME', TTyColumn(col).Text);
  finally
    form.Free;
  end;
end;

function RootComponent(AStart: TPersistent): TComponent;
var
  p: TPersistent;
begin
  p := AStart;
  while (p <> nil) and not (p is TComponent) do
    p := TPersistentWalk(p).GetOwner;
  Result := TComponent(p);
end;

// red when any of the three controls leaves its header without an owner
procedure TI18nColumnsTest.TestColumnOwnerWalkReachesControl;
var
  form: TForm;
  grid: TTyStringGrid;
  lv: TTyListView;
  tv: TTyTreeView;
begin
  form := TForm.CreateNew(nil);
  try
    grid := TTyStringGrid.Create(form);
    lv := TTyListView.Create(form);
    tv := TTyTreeView.Create(form);
    AssertSame('grid column reaches its grid', grid, RootComponent(grid.Header.Columns.Add));
    AssertSame('list view column reaches its list view', lv, RootComponent(lv.Header.Columns.Add));
    AssertSame('tree view column reaches its tree view', tv, RootComponent(tv.Header.Columns.Add));
  finally
    form.Free;
  end;
end;

initialization
  RegisterTest(TI18nColumnsTest);
end.
