unit test.db.grid.autosize;
{$mode objfpc}{$H+}

{ #463: fitting column widths to their content.

  TDBGridAutoSizeTest: dgAutoSizeColumns fits every visible column to its title and the
  records in the window when the dataset opens (LCL's UpdateAutoSizeColumns), once per
  opening -- a column the user sizes afterwards keeps its width -- and the fitted width is the
  column's default: not written to a form file, kept through the layouts a post or a refresh
  brings. AutoFitColumn / AutoSizeColumns / the double click on a divider measure the records
  too (they measured the string grid's store, which this grid does not use: the title only).
  TStringGridAutoSizeColumnsTest: the string grid's AutoSizeColumns fits every visible
  column, as AutoFitColumn fits one. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Forms, DB, DBGrids,
  fpcunit, testregistry,
  tyControls.Columns, tyControls.Grid, tyControls.DB.Grid, dbfixtures;

type
  TFitDBGrid = class(TTyDBGrid)
  public
    function FitOf(ACol: Integer): Integer;
    function TitleFitOf(ACol: Integer): Integer;
  end;

  TDBGridAutoSizeTest = class(TTestCase)
  private
    FForm: TForm;
    FRows: TDbRowsFixture;
    FGrid: TFitDBGrid;
    function ColOf(const AFieldName: string): Integer;
    function WidthOf(const AFieldName: string): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestOffTheFieldsGiveTheWidths;
    procedure TestTheOptionFitsTheRecordsInTheWindow;
    procedure TestACheckBoxColumnFitsItsTitle;
    procedure TestTheFitIsNotWrittenToTheFormFile;
    procedure TestTheFitOutlivesAPost;
    procedure TestOncePerOpening;
    procedure TestTurnedOffTheFieldWidthsComeBack;
    procedure TestAutoFitColumnMeasuresTheRecords;
    procedure TestAutoSizeColumnsFitsThemAll;
  end;

  TStringGridAutoSizeColumnsTest = class(TTestCase)
  private
    FForm: TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestEveryVisibleColumnIsFitted;
  end;

implementation

uses
  test.db.edits;

{ ---- TFitDBGrid ---- }

function TFitDBGrid.FitOf(ACol: Integer): Integer;
begin
  Result := ContentFitWidth(ACol);
end;

{ What the column would be fitted to with nothing but its title: the measure the string
  grid's store gave this grid before. }
function TFitDBGrid.TitleFitOf(ACol: Integer): Integer;
var
  g: TTyStringGrid;
begin
  g := TTyStringGrid.Create(nil);
  try
    g.Parent := Parent;
    g.Font.PixelsPerInch := Font.PixelsPerInch;
    (g.Header.Columns.Add as TTyColumn).Text := TTyColumn(Header.Columns.Items[ACol]).Text;
    g.RowCount := 1;
    g.AutoFitColumn(0);
    Result := TTyColumn(g.Header.Columns.Items[0]).Width;
  finally
    g.Free;
  end;
end;

{ ---- TDBGridAutoSizeTest ---- }

procedure TDBGridAutoSizeTest.SetUp;
begin
  NeedDBWidgetSet;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 900, 500);
  FRows := NewRowsFixture(nil);
  FGrid := TFitDBGrid.Create(FForm);
  FGrid.Font.PixelsPerInch := 96;
  FGrid.Parent := FForm;
  FGrid.SetBounds(0, 0, 860, 260);
end;

procedure TDBGridAutoSizeTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FRows);
  FGrid := nil;
end;

function TDBGridAutoSizeTest.ColOf(const AFieldName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to FGrid.Columns.Count - 1 do
    if SameText(FGrid.Columns[i].FieldName, AFieldName) then Exit(i);
  Fail('no column for ' + AFieldName);
  Result := -1;
end;

function TDBGridAutoSizeTest.WidthOf(const AFieldName: string): Integer;
begin
  Result := FGrid.Columns[ColOf(AFieldName)].Width;
end;

{ Without the option a column is as wide as its field's DisplayWidth asks, as before. }
procedure TDBGridAutoSizeTest.TestOffTheFieldsGiveTheWidths;
begin
  FGrid.DataSource := FRows.Src;
  AssertEquals('the field''s width',
    FGrid.DefaultFieldWidth(FRows.DS.FieldByName('Name'), 'Name'), WidthOf('Name'));
end;

{ The dataset opening under the option: each column as wide as its widest record in the
  window or its title. The names ('Row 01') are wider than their title ('Name'). Mutation:
  LayoutChanged without FitColumnsToContent. }
procedure TDBGridAutoSizeTest.TestTheOptionFitsTheRecordsInTheWindow;
var
  c: Integer;
begin
  FGrid.Options := FGrid.Options + [dgAutoSizeColumns];
  FGrid.DataSource := FRows.Src;
  c := ColOf('Name');
  AssertEquals('Name is fitted to its records', FGrid.FitOf(c), WidthOf('Name'));
  AssertTrue('which are wider than its title', WidthOf('Name') > FGrid.TitleFitOf(c));
  AssertTrue('and narrower than DisplayWidth asked for',
    WidthOf('Name') < FGrid.DefaultFieldWidth(FRows.DS.FieldByName('Name'), 'Name'));
  AssertEquals('ID too', FGrid.FitOf(ColOf('ID')), WidthOf('ID'));
end;

{ A check box column has nothing to measure but its title. Mutation: CollectColumnTexts
  without the check box test (its cells' text is '1' or ''). }
procedure TDBGridAutoSizeTest.TestACheckBoxColumnFitsItsTitle;
var
  c: Integer;
  col: TTyDBGridColumn;
begin
  FGrid.Options := FGrid.Options + [dgAutoSizeColumns];
  FGrid.DataSource := FRows.Src;
  c := ColOf('Flag');
  AssertEquals('the title''s width', FGrid.TitleFitOf(c), WidthOf('Flag'));
  { A text field shown as a check box (its words 'Row 01' / ''): the box is drawn, not the
    words, so the words do not widen it. }
  FGrid.Options := FGrid.Options - [dgAutoSizeColumns];
  FGrid.DataSource := nil;
  col := FGrid.Columns.Add;
  col.FieldName := 'Name';
  col.Text := 'N';
  col.EditorKind := gekCheckBox;
  col.ValueChecked := FixRowName(1);
  FGrid.DataSource := FRows.Src;
  FGrid.AutoFitColumn(0);
  AssertEquals('a check box of words: the title''s width', FGrid.TitleFitOf(0), col.Width);
end;

{ The fitted width is the column's default: a design column does not write it to the form
  file. Mutation: FitTo without FDefWidth := the width. }
procedure TDBGridAutoSizeTest.TestTheFitIsNotWrittenToTheFormFile;
var
  col: TTyDBGridColumn;
begin
  col := FGrid.Columns.Add;
  col.FieldName := 'Name';
  FGrid.Options := FGrid.Options + [dgAutoSizeColumns];
  FGrid.DataSource := FRows.Src;
  AssertEquals('fitted', FGrid.FitOf(0), col.Width);
  AssertFalse('not stored', IsStoredProp(col, 'Width'));
  { Turned on with the dataset open: the fit is the last thing the layout does. }
  FGrid.Options := FGrid.Options - [dgAutoSizeColumns];
  AssertFalse('setup: back to the field''s width, not stored', IsStoredProp(col, 'Width'));
  FGrid.Options := FGrid.Options + [dgAutoSizeColumns];
  AssertEquals('fitted again', FGrid.FitOf(0), col.Width);
  AssertFalse('and not stored either', IsStoredProp(col, 'Width'));
end;

{ A post re-lays the columns (DataSetChanged); the fitted width stays. Mutation:
  ApplyFieldDefaults without the FFitWidth default. }
procedure TDBGridAutoSizeTest.TestTheFitOutlivesAPost;
var
  w: Integer;
begin
  FGrid.Options := FGrid.Options + [dgAutoSizeColumns];
  FGrid.DataSource := FRows.Src;
  w := WidthOf('Name');
  FRows.DS.Edit;
  FRows.DS.FieldByName('Amount').AsFloat := 7;
  FRows.DS.Post;
  AssertEquals('kept through the post', w, WidthOf('Name'));
end;

{ Once per opening, as LCL's gsAutoSized: a width the user gives a column afterwards stays
  through the layouts; closing and opening the dataset fits again. Mutation:
  LinkActiveChanged without FAutoSized := False. }
procedure TDBGridAutoSizeTest.TestOncePerOpening;
var
  fit: Integer;
begin
  FGrid.Options := FGrid.Options + [dgAutoSizeColumns];
  FGrid.DataSource := FRows.Src;
  fit := WidthOf('Amount');
  TTyColumn(FGrid.Header.Columns.Items[ColOf('Amount')]).Width := fit + 50;
  FRows.DS.Edit;
  FRows.DS.FieldByName('Name').AsString := 'R';
  FRows.DS.Post;
  AssertEquals('the user''s width stays', fit + 50, WidthOf('Amount'));
  FRows.DS.Close;
  FRows.DS.Open;
  AssertEquals('opened again: fitted again', FGrid.FitOf(ColOf('Amount')), WidthOf('Amount'));
end;

{ Turned off, the columns go back to the widths their fields ask for. Mutation: SetDBOptions
  without ForgetColumnFits. }
procedure TDBGridAutoSizeTest.TestTurnedOffTheFieldWidthsComeBack;
begin
  FGrid.Options := FGrid.Options + [dgAutoSizeColumns];
  FGrid.DataSource := FRows.Src;
  FGrid.Options := FGrid.Options - [dgAutoSizeColumns];
  AssertEquals('the field''s width again',
    FGrid.DefaultFieldWidth(FRows.DS.FieldByName('Name'), 'Name'), WidthOf('Name'));
end;

{ AutoFitColumn (what a double click on a divider runs, dgDblClickAutoSize) measures the
  records: it measured the store this grid does not use, which left the title alone.
  Mutation: the DB grid without its CollectColumnTexts. }
procedure TDBGridAutoSizeTest.TestAutoFitColumnMeasuresTheRecords;
var
  c: Integer;
begin
  FGrid.DataSource := FRows.Src;
  c := ColOf('Name');
  FGrid.AutoFitColumn(c);
  AssertTrue('wider than its title: the records were measured',
    WidthOf('Name') > FGrid.TitleFitOf(c));
  AssertEquals('as wide as they need', FGrid.FitOf(c), WidthOf('Name'));
end;

{ AutoSizeColumns fits every visible column. }
procedure TDBGridAutoSizeTest.TestAutoSizeColumnsFitsThemAll;
var
  i: Integer;
begin
  FGrid.DataSource := FRows.Src;
  FGrid.AutoSizeColumns;
  for i := 0 to FGrid.Columns.Count - 1 do
    AssertEquals('column ' + FGrid.Columns[i].FieldName, FGrid.FitOf(i), FGrid.Columns[i].Width);
end;

{ ---- TStringGridAutoSizeColumnsTest ---- }

procedure TStringGridAutoSizeColumnsTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 500);
end;

procedure TStringGridAutoSizeColumnsTest.TearDown;
begin
  FreeAndNil(FForm);
end;

{ Every visible column fitted as AutoFitColumn fits it; a hidden one left as it is.
  Mutation: AutoSizeColumns without the Visible test. }
procedure TStringGridAutoSizeColumnsTest.TestEveryVisibleColumnIsFitted;
var
  g, ref: TTyStringGrid;
  i: Integer;
begin
  g := TTyStringGrid.Create(FForm);
  g.Parent := FForm;
  g.Font.PixelsPerInch := 96;
  ref := TTyStringGrid.Create(FForm);
  ref.Parent := FForm;
  ref.Font.PixelsPerInch := 96;
  for i := 0 to 2 do
  begin
    (g.Header.Columns.Add as TTyColumn).Text := 'C';
    (ref.Header.Columns.Add as TTyColumn).Text := 'C';
    TTyColumn(g.Header.Columns.Items[i]).Width := 200;
    TTyColumn(ref.Header.Columns.Items[i]).Width := 200;
  end;
  g.RowCount := 2;
  ref.RowCount := 2;
  g.Cells[0, 1] := 'a longer text';
  g.Cells[1, 0] := 'x';
  g.Cells[2, 0] := 'a hidden column';
  ref.Cells[0, 1] := 'a longer text';
  ref.Cells[1, 0] := 'x';
  TTyColumn(g.Header.Columns.Items[2]).Visible := False;
  g.AutoSizeColumns;
  ref.AutoFitColumn(0);
  ref.AutoFitColumn(1);
  AssertEquals('column 0', TTyColumn(ref.Header.Columns.Items[0]).Width,
    TTyColumn(g.Header.Columns.Items[0]).Width);
  AssertEquals('column 1', TTyColumn(ref.Header.Columns.Items[1]).Width,
    TTyColumn(g.Header.Columns.Items[1]).Width);
  AssertTrue('fitted narrower than they were', TTyColumn(g.Header.Columns.Items[1]).Width < 200);
  AssertEquals('the hidden column is left alone', 200,
    TTyColumn(g.Header.Columns.Items[2]).Width);
end;

initialization
  RegisterTest(TDBGridAutoSizeTest);
  RegisterTest(TStringGridAutoSizeColumnsTest);
end.
