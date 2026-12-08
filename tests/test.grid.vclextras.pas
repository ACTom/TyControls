unit test.grid.vclextras;
{$mode objfpc}{$H+}

{ The trial migration's grid items.

  #488: ColCount on the grids (LCL's name: every column, frozen ones too; no title or
  indicator column, see grid.md); SelectedField / SelectedIndex / SelectedColumn on the DB grid
  (LCL's TCustomDBGrid, over Col: the indicator is not a column); per column, and per column
  title, a text colour and a font style -- published views of the cell and header style (VCL's
  TColumn.Font, Title.Font).

  #489: a DB grid's ellipsis column (gekEllipsis) shows its button in the current cell only,
  as LCL's and VCL's DBGrid do, and a cell that shows one keeps its text clear of it.

  #490: with dgRowSelect the whole row takes the selection colour -- the cursor cell does not
  stand out; ShowFocusCell is published on TTyDBGrid. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Forms, Graphics, DB, DBGrids,
  BGRABitmap, BGRABitmapTypes,
  fpcunit, testregistry,
  tyControls.Types, tyControls.Painter, tyControls.Columns, tyControls.Grid,
  tyControls.DB.Grid, dbfixtures;

type
  TExtraGrid = class(TTyStringGrid)
  public
    function Look(ACol, ARow: Integer): TTyGridCellAppearance;
    procedure PaintInto(ABmp: TBitmap);
  end;

  TExtraDBGrid = class(TTyDBGrid)
  end;

  TGridVclExtrasTest = class(TTestCase)
  private
    FForm: TForm;
    FHdrInk: TTyColor;
    FHdrWeight: Integer;
    FHdrCol: Integer;
    function NewGrid(ACols, ARows: Integer): TExtraGrid;
    procedure SeeHeader(Sender: TObject; ACol: Integer; var ABackground: TTyFill;
      var ATextColor: TTyColor; var AFontName: string; var AFontSize: Integer;
      var AFontWeight: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestColCountIsTheColumns;
    procedure TestColCountGrowsAndShrinks;
    procedure TestAColumnsTextColourAndStyle;
    procedure TestAColumnTitlesTextColourAndStyle;
    procedure TestTheColumnLookIsNotStoredByDefault;
  end;

  TDBGridVclExtrasTest = class(TTestCase)
  private
    FForm: TForm;
    FRows: TDbRowsFixture;
    FGrid: TExtraDBGrid;
    function ColOf(const AFieldName: string): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestSelectedIndexIsCol;
    procedure TestSelectedFieldMovesToItsColumn;
    procedure TestSelectedColumn;
  end;

implementation

uses
  test.db.edits;

{ ---- TExtraGrid ---- }

function TExtraGrid.Look(ACol, ARow: Integer): TTyGridCellAppearance;
begin
  Result := CellAppearance(ACol, ARow, DataToDisplay(ARow), CurrentStyle);
end;

procedure TExtraGrid.PaintInto(ABmp: TBitmap);
begin
  ABmp.SetSize(Width, Height);
  RenderTo(ABmp.Canvas, Rect(0, 0, Width, Height), 96);
end;

{ ---- TGridVclExtrasTest ---- }

procedure TGridVclExtrasTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 500);
end;

procedure TGridVclExtrasTest.TearDown;
begin
  FreeAndNil(FForm);
end;

function TGridVclExtrasTest.NewGrid(ACols, ARows: Integer): TExtraGrid;
var
  i: Integer;
begin
  Result := TExtraGrid.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 500, 240);
  for i := 0 to ACols - 1 do
  begin
    (Result.Header.Columns.Add as TTyColumn).Text := 'C' + IntToStr(i);
    TTyColumn(Result.Header.Columns.Items[i]).Width := 90;
  end;
  Result.RowCount := ARows;
end;

procedure TGridVclExtrasTest.SeeHeader(Sender: TObject; ACol: Integer;
  var ABackground: TTyFill; var ATextColor: TTyColor; var AFontName: string;
  var AFontSize: Integer; var AFontWeight: Integer);
begin
  if ACol <> FHdrCol then Exit;
  FHdrInk := ATextColor;
  FHdrWeight := AFontWeight;
end;

{ ColCount is the number of columns, frozen ones too -- LCL's ColCount without the fixed
  title column, which here is the indicator and no column at all. }
procedure TGridVclExtrasTest.TestColCountIsTheColumns;
var
  g: TExtraGrid;
begin
  g := NewGrid(3, 4);
  AssertEquals('three columns', 3, g.ColCount);
  g.FixedCols := 1;
  AssertEquals('a frozen column is still one', 3, g.ColCount);
  g.ShowIndicator := True;
  AssertEquals('the indicator is none', 3, g.ColCount);
end;

{ Written, it adds columns at the end (DefaultColWidth wide) or drops the last ones with their
  cells -- grown again, they are empty. Mutation: the string grid's SetColCount deleting the
  header columns only (the cells stay and come back). }
procedure TGridVclExtrasTest.TestColCountGrowsAndShrinks;
var
  g: TExtraGrid;
begin
  g := NewGrid(2, 3);
  g.DefaultColWidth := 70;
  g.ColCount := 4;
  AssertEquals('grown', 4, g.Header.Columns.Count);
  AssertEquals('a new column is DefaultColWidth wide', 70, g.ColWidths[3]);
  g.Cells[3, 1] := 'gone';
  g.Cells[0, 1] := 'kept';
  g.ColCount := 3;
  AssertEquals('shrunk', 3, g.Header.Columns.Count);
  AssertEquals('the first columns kept their cells', 'kept', g.Cells[0, 1]);
  g.ColCount := 4;
  AssertEquals('the dropped column''s cells went with it', '', g.Cells[3, 1]);
  g.ColCount := 0;
  AssertEquals('none', 0, g.Header.Columns.Count);
end;

{ A column's TextColor and FontStyle reach its cells (after the theme, before a cell's own
  colour). Mutation: CellAppearance without the column ink / style. }
procedure TGridVclExtrasTest.TestAColumnsTextColourAndStyle;
var
  g: TExtraGrid;
  col: TTyGridColumn;
  plain: TTyGridCellAppearance;
begin
  g := NewGrid(2, 3);
  plain := g.Look(1, 2);
  col := g.Header.Columns.Items[1] as TTyGridColumn;
  col.TextColor := TTyColor($FF2040C0);
  col.FontStyle := [fsBold];
  AssertEquals('the column''s ink', Int64($FF2040C0), Int64(g.Look(1, 2).TextColor));
  AssertEquals('bold', 700, g.Look(1, 2).FontWeight and $FFFF);
  AssertEquals('another column keeps the theme''s ink', Int64(plain.TextColor),
    Int64(g.Look(0, 2).TextColor));
  g.CellTextColors[1, 2] := TTyColor($FF00A000);
  AssertEquals('a cell''s own colour still wins', Int64($FF00A000), Int64(g.Look(1, 2).TextColor));
end;

{ The title's own: TitleTextColor and TitleFontStyle reach the header section, before
  OnGetHeaderStyle (which still has the last word). Mutation: RenderHeaderSections without
  them. }
procedure TGridVclExtrasTest.TestAColumnTitlesTextColourAndStyle;
var
  g: TExtraGrid;
  col: TTyGridColumn;
  cv: TBitmap;
begin
  g := NewGrid(2, 3);
  col := g.Header.Columns.Items[1] as TTyGridColumn;
  col.TitleTextColor := TTyColor($FFC02020);
  col.TitleFontStyle := [fsBold];
  FHdrCol := 1;
  FHdrInk := 0;
  FHdrWeight := 0;
  g.OnGetHeaderStyle := @SeeHeader;
  cv := TBitmap.Create;
  try
    g.PaintInto(cv);
  finally
    cv.Free;
  end;
  AssertEquals('the title''s ink', Int64($FFC02020), Int64(FHdrInk));
  AssertEquals('bold', 700, FHdrWeight and $FFFF);
end;

{ Unset, nothing is written to the form file; set, it is. Mutation: a default clause that
  does not match the constructor's value. }
procedure TGridVclExtrasTest.TestTheColumnLookIsNotStoredByDefault;
var
  g: TTyStringGrid;
  col: TTyGridColumn;
  s: string;

  function FormText: string;
  var
    ms: TMemoryStream;
    txt: TStringStream;
  begin
    ms := TMemoryStream.Create;
    txt := TStringStream.Create('');
    try
      ms.WriteComponent(g);
      ms.Position := 0;
      ObjectBinaryToText(ms, txt);
      Result := txt.DataString;
    finally
      txt.Free;
      ms.Free;
    end;
  end;

begin
  g := TTyStringGrid.Create(nil);
  try
    g.Name := 'G';
    (g.Header.Columns.Add as TTyColumn).Text := 'C';
    col := g.Header.Columns.Items[0] as TTyGridColumn;
    s := FormText;
    AssertTrue('the column is written', Pos('''C''', s) > 0);
    AssertFalse('no TextColor', Pos('TextColor', s) > 0);
    AssertFalse('no FontStyle', Pos('FontStyle', s) > 0);
    col.TextColor := TTyColor($FF102030);
    col.TitleFontStyle := [fsItalic];
    s := FormText;
    AssertTrue('set: TextColor written', Pos('TextColor', s) > 0);
    AssertTrue('set: TitleFontStyle written', Pos('TitleFontStyle', s) > 0);
  finally
    g.Free;
  end;
end;

{ ---- TDBGridVclExtrasTest ---- }

procedure TDBGridVclExtrasTest.SetUp;
begin
  NeedDBWidgetSet;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 700, 500);
  FRows := NewRowsFixture(nil);
  FGrid := TExtraDBGrid.Create(FForm);
  FGrid.Font.PixelsPerInch := 96;
  FGrid.Parent := FForm;
  FGrid.SetBounds(0, 0, 620, 260);
  FGrid.DataSource := FRows.Src;
end;

procedure TDBGridVclExtrasTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FRows);
  FGrid := nil;
end;

function TDBGridVclExtrasTest.ColOf(const AFieldName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to FGrid.Columns.Count - 1 do
    if SameText(FGrid.Columns[i].FieldName, AFieldName) then Exit(i);
  Fail('no column for ' + AFieldName);
  Result := -1;
end;

{ SelectedIndex is Col: the indicator is no column here, so there is nothing to subtract
  (LCL's SelectedIndex is Col less the indicator column). }
procedure TDBGridVclExtrasTest.TestSelectedIndexIsCol;
begin
  FGrid.Col := 2;
  AssertEquals('read', 2, FGrid.SelectedIndex);
  FGrid.SelectedIndex := 1;
  AssertEquals('written: Col moved', 1, FGrid.Col);
  FGrid.SelectedIndex := 99;
  AssertEquals('out of range: Col stays', 1, FGrid.Col);
end;

{ SelectedField: the current column's field; written, the cursor goes to the field's column.
  Mutation: SetSelectedField without the move. }
procedure TDBGridVclExtrasTest.TestSelectedFieldMovesToItsColumn;
begin
  FGrid.Col := ColOf('Name');
  AssertSame('read', FRows.DS.FieldByName('Name'), FGrid.SelectedField);
  FGrid.SelectedField := FRows.DS.FieldByName('Amount');
  AssertEquals('written: on Amount''s column', ColOf('Amount'), FGrid.Col);
  FGrid.SelectedField := nil;
  AssertEquals('nil: the cursor stays', ColOf('Amount'), FGrid.Col);
end;

procedure TDBGridVclExtrasTest.TestSelectedColumn;
begin
  FGrid.Col := ColOf('Amount');
  AssertSame('the current column', FGrid.Columns[ColOf('Amount')], FGrid.SelectedColumn);
end;

initialization
  RegisterTest(TGridVclExtrasTest);
  RegisterTest(TDBGridVclExtrasTest);
end.
