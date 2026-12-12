unit test.db.lookupcols;
{$mode objfpc}{$H+}

{ #465: a lookup control whose ListField names several fields shows them side by side, as VCL's
  lookup controls do, and the lookup combo box's drop-down lines up as DropDownAlign says.

  * the rows keep every list field's text, also sorted, also with an EmptyValue row, also for a
    lookup field (fkLookup), and when the list table changes under them;
  * the rows are drawn as columns -- each field's DisplayWidth wide, a --grid-line-color line
    between two, numbers to the right, right-to-left from the right -- in the list box and in
    the combo box's drop-down;
  * DropDownAlign: where the drop-down goes (TyLookupDropDownLeft), its default and its form
    file, and a real drop-down that opens where it says.

  Its own two tables: Cities (ID, Name, Country, Pop) and People (ID, CityID). }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Forms, Graphics, DB, BufDataset, Variants,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Popup, tyControls.ListBox,
  tyControls.ComboBox,
  tyControls.DB.Lists;

type
  TProbeLookupList = class(TTyDBLookupListBox)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

  TProbeLookupCombo = class(TTyDBLookupComboBox)
  public
    function NewPopupList: TTyCustomListBox;
    function PopupHeight: Integer;
  end;

  TDBLookupColumnsTest = class(TTestCase)
  private
    FForm: TForm;
    FCities, FPeople: TBufDataset;
    FCitySrc, FPeopleSrc: TDataSource;
    FTheme: TTyStyleController;
    function NewList(const AListField: string): TProbeLookupList;
    function NewCombo(const AListField: string): TProbeLookupCombo;
    function RenderList(AList: TProbeLookupList; AW, AH: Integer): TBGRABitmap;
    function RenderPopup(ACombo: TProbeLookupCombo; AW, AH: Integer): TBGRABitmap;
    procedure UseTheme(AControl: TControl);
    { The x of the first column of ABmp whose pixels in row band AY0..AY1 are all the line's
      red; -1 for none. }
    function LineX(ABmp: TBGRABitmap; AY0, AY1: Integer): Integer;
    { How many ink (dark) pixels ABmp has in the columns AX0..AX1 of the band AY0..AY1. }
    function InkIn(ABmp: TBGRABitmap; AX0, AX1, AY0, AY1: Integer): Integer;
    function FirstInkX(ABmp: TBGRABitmap; AX0, AX1, AY0, AY1: Integer): Integer;
    function LastInkX(ABmp: TBGRABitmap; AX0, AX1, AY0, AY1: Integer): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestOneListFieldIsOneColumn;
    procedure TestTwoListFieldsAreTwoColumns;
    procedure TestListFieldIndexPicksTheRowsText;
    procedure TestSortedRowsKeepTheirColumns;
    procedure TestEmptyValueRowHasOnlyItsText;
    procedure TestLookupFieldColumnsStartWithItsResult;
    procedure TestTheRowsFollowTheTable;
    procedure TestTheComboBoxKeepsTheColumnsToo;
    procedure TestColumnsAreDrawnSideBySide;
    procedure TestDisplayWidthSetsTheColumnWidth;
    procedure TestANumberColumnIsRightAligned;
    procedure TestRightToLeftRunsTheColumnsFromTheRight;
    procedure TestOneColumnDrawsNoLine;
    procedure TestTheDropDownRowsDrawTheColumns;
    procedure TestDropDownLeftLinesUpTheEdges;
    procedure TestDropDownLeftStaysOnTheWorkArea;
    procedure TestDropDownAlignDefaultsAndStreams;
    procedure TestTheDropDownOpensWhereItSays;
    procedure TestColumnHeadersDoNotBecomeListItems;
    procedure TestPopupHeightIncludesColumnHeaders;
    procedure TestPopupHeaderDoesNotSelectARow;
  end;

implementation

uses
  test.db.edits;

const
  CCities: array[1..3] of string = ('Paris', 'Tokyo', 'Lima');
  CCountries: array[1..3] of string = ('France', 'Japan', 'Peru');
  CPops: array[1..3] of Integer = (2100000, 13900000, 9700000);
  { White rows, black ink, a red line between the columns, no padding anywhere. }
  CTheme =
    ':root { --grid-line-color: #FF0000; } '
    + 'TyListBox { background: #FFFFFF; border-width: 0px; padding: 0px; } '
    + 'TyListItem { background: #FFFFFF; color: #000000; padding: 0px; } '
    + 'TyListItem:hover { background: #FFFFFF; color: #000000; } '
    + 'TyListItem:active { background: #FFFFFF; color: #000000; } ';

var
  GWorkArea: TRect;

function WorkAreaForTest(const AAnchorScreen: TRect): TRect;
begin
  Result := GWorkArea;
end;

procedure TProbeLookupList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  RenderTo(ACanvas, ARect, APPI);
end;

function TProbeLookupCombo.NewPopupList: TTyCustomListBox;
begin
  Result := CreatePopupList;
end;

function TProbeLookupCombo.PopupHeight: Integer;
begin
  Result := ComputePopupHeight(96);
end;

{ ============================================================ TDBLookupColumnsTest ===== }

procedure TDBLookupColumnsTest.SetUp;
var
  i: Integer;
begin
  NeedDBWidgetSet;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
  FCities := TBufDataset.Create(nil);
  FCities.FieldDefs.Add('ID', ftInteger);
  FCities.FieldDefs.Add('Name', ftString, 20);
  FCities.FieldDefs.Add('Country', ftString, 20);
  FCities.FieldDefs.Add('Pop', ftInteger);
  FCities.CreateDataset;
  for i := 1 to 3 do
    FCities.AppendRecord([i, CCities[i], CCountries[i], CPops[i]]);
  FCities.First;
  FCitySrc := TDataSource.Create(nil);
  FCitySrc.DataSet := FCities;
  FPeople := TBufDataset.Create(nil);
  FPeople.FieldDefs.Add('ID', ftInteger);
  FPeople.FieldDefs.Add('CityID', ftInteger);
  FPeople.CreateDataset;
  FPeople.AppendRecord([1, 2]);
  FPeople.First;
  FPeopleSrc := TDataSource.Create(nil);
  FPeopleSrc.DataSet := FPeople;
end;

procedure TDBLookupColumnsTest.TearDown;
begin
  TyPopupWorkArea := @TyMonitorWorkArea;
  FreeAndNil(FForm);
  FreeAndNil(FPeopleSrc);
  FreeAndNil(FPeople);
  FreeAndNil(FCitySrc);
  FreeAndNil(FCities);
  FreeAndNil(FTheme);
end;

function TDBLookupColumnsTest.NewList(const AListField: string): TProbeLookupList;
begin
  Result := TProbeLookupList.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(8, 8, 300, 120);
  Result.ListSource := FCitySrc;
  Result.KeyField := 'ID';
  Result.ListField := AListField;
end;

function TDBLookupColumnsTest.NewCombo(const AListField: string): TProbeLookupCombo;
begin
  Result := TProbeLookupCombo.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(8, 140, 150, 26);
  Result.ListSource := FCitySrc;
  Result.KeyField := 'ID';
  Result.ListField := AListField;
end;

procedure TDBLookupColumnsTest.UseTheme(AControl: TControl);
begin
  if FTheme = nil then
  begin
    FTheme := TTyStyleController.Create(nil);
    FTheme.LoadThemeCss(CTheme);
  end;
  if AControl is TTyCustomListBox then
  begin
    TTyCustomListBox(AControl).Controller := FTheme;
    TTyCustomListBox(AControl).Font.PixelsPerInch := 96;
  end;
end;

function TDBLookupColumnsTest.RenderList(AList: TProbeLookupList; AW, AH: Integer): TBGRABitmap;
var
  bmp: TBitmap;
begin
  UseTheme(AList);
  AList.ItemHeight := 20;
  AList.SetBounds(AList.Left, AList.Top, AW, AH);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AW, AH);
    bmp.Canvas.Brush.Color := clFuchsia;
    bmp.Canvas.FillRect(0, 0, AW, AH);
    AList.Render(bmp.Canvas, Rect(0, 0, AW, AH), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function TDBLookupColumnsTest.RenderPopup(ACombo: TProbeLookupCombo; AW, AH: Integer): TBGRABitmap;
var
  bmp: TBitmap;
  list: TTyCustomListBox;
begin
  list := ACombo.NewPopupList;
  try
    UseTheme(list);
    list.ItemHeight := 20;
    list.SetBounds(0, 0, AW, AH);
    list.Items.Assign(ACombo.Items);
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf32bit;
      bmp.SetSize(AW, AH);
      bmp.Canvas.Brush.Color := clFuchsia;
      bmp.Canvas.FillRect(0, 0, AW, AH);
      (list as TTyComboPopupList).RenderWithOwnerDraw(bmp.Canvas, Rect(0, 0, AW, AH), 96);
      Result := TBGRABitmap.Create(bmp);
    finally
      bmp.Free;
    end;
  finally
    list.Free;
  end;
end;

function IsRed(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 200) and (P.green < 60) and (P.blue < 60);
end;

function IsInk(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red < 140) and (P.green < 140) and (P.blue < 140);
end;

function TDBLookupColumnsTest.LineX(ABmp: TBGRABitmap; AY0, AY1: Integer): Integer;
var
  x, y: Integer;
  all: Boolean;
begin
  Result := -1;
  for x := 0 to ABmp.Width - 1 do
  begin
    all := True;
    for y := AY0 to AY1 do
      if not IsRed(ABmp.GetPixel(x, y)) then
      begin
        all := False;
        Break;
      end;
    if all then Exit(x);
  end;
end;

function TDBLookupColumnsTest.InkIn(ABmp: TBGRABitmap; AX0, AX1, AY0, AY1: Integer): Integer;
var
  x, y: Integer;
begin
  Result := 0;
  for y := AY0 to AY1 do
    for x := AX0 to AX1 do
      if IsInk(ABmp.GetPixel(x, y)) then Inc(Result);
end;

function TDBLookupColumnsTest.FirstInkX(ABmp: TBGRABitmap; AX0, AX1, AY0, AY1: Integer): Integer;
var
  x: Integer;
begin
  for x := AX0 to AX1 do
    if InkIn(ABmp, x, x, AY0, AY1) > 0 then Exit(x);
  Result := -1;
end;

function TDBLookupColumnsTest.LastInkX(ABmp: TBGRABitmap; AX0, AX1, AY0, AY1: Integer): Integer;
var
  x: Integer;
begin
  for x := AX1 downto AX0 do
    if InkIn(ABmp, x, x, AY0, AY1) > 0 then Exit(x);
  Result := -1;
end;

{ ------------------------------------------------------------------ the rows ---------- }

procedure TDBLookupColumnsTest.TestOneListFieldIsOneColumn;
var
  l: TProbeLookupList;
begin
  l := NewList('Name');
  AssertEquals('one column', 1, l.ListColumnCount);
  AssertEquals('the rows', 3, l.Items.Count);
  AssertEquals('Paris', l.Items[0]);
  AssertEquals('Paris', l.ListColumnText[0, 0]);
end;

procedure TDBLookupColumnsTest.TestTwoListFieldsAreTwoColumns;
var
  l: TProbeLookupList;
  i: Integer;
begin
  l := NewList('Name;Country');
  AssertEquals('two columns', 2, l.ListColumnCount);
  AssertEquals('Name', l.ListColumns[0].FieldName);
  AssertEquals('Country', l.ListColumns[1].FieldName);
  AssertEquals('its width in characters', 20, l.ListColumns[0].DisplayWidth);
  for i := 1 to 3 do
  begin
    AssertEquals('the row''s text: the first field', CCities[i], l.Items[i - 1]);
    AssertEquals('column 0', CCities[i], l.ListColumnText[i - 1, 0]);
    AssertEquals('column 1', CCountries[i], l.ListColumnText[i - 1, 1]);
  end;
  AssertEquals('past the end', '', l.ListColumnText[3, 0]);
  AssertEquals('past the columns', '', l.ListColumnText[0, 2]);
end;

procedure TDBLookupColumnsTest.TestListFieldIndexPicksTheRowsText;
var
  l: TProbeLookupList;
begin
  l := NewList('Name;Country');
  l.ListFieldIndex := 1;
  AssertEquals('the row is the second field''s', 'France', l.Items[0]);
  AssertEquals('the columns stay in ListField''s order', 'Paris', l.ListColumnText[0, 0]);
  AssertEquals('France', l.ListColumnText[0, 1]);
end;

procedure TDBLookupColumnsTest.TestSortedRowsKeepTheirColumns;
var
  l: TProbeLookupList;
begin
  l := NewList('Name;Country');
  l.Sorted := True;
  l.DataSource := FPeopleSrc;
  l.DataField := 'CityID';
  AssertEquals('sorted', 'Lima', l.Items[0]);
  AssertEquals('Lima''s country with it', 'Peru', l.ListColumnText[0, 1]);
  AssertEquals('Paris', l.Items[1]);
  AssertEquals('France', l.ListColumnText[1, 1]);
  AssertEquals('Tokyo', l.Items[2]);
  AssertEquals('Japan', l.ListColumnText[2, 1]);
  AssertEquals('the keys follow the rows too: the bound row', 2, l.ItemIndex);
  AssertEquals('its key', 2, Integer(l.KeyValue));
end;

procedure TDBLookupColumnsTest.TestEmptyValueRowHasOnlyItsText;
var
  l: TProbeLookupList;
begin
  l := NewList('Name;Country');
  l.EmptyValue := '0';
  l.DisplayEmpty := '(none)';
  AssertEquals('four rows', 4, l.Items.Count);
  AssertEquals('(none)', l.Items[0]);
  AssertEquals('the empty row''s text', '(none)', l.ListColumnText[0, 0]);
  AssertEquals('and nothing of a city', '', l.ListColumnText[0, 1]);
  AssertEquals('then the first city', 'France', l.ListColumnText[1, 1]);
end;

procedure TDBLookupColumnsTest.TestLookupFieldColumnsStartWithItsResult;
var
  ds: TBufDataset;
  src: TDataSource;
  f: TField;
  l: TProbeLookupList;
begin
  ds := TBufDataset.Create(nil);
  src := TDataSource.Create(nil);
  try
    f := TIntegerField.Create(ds);
    f.FieldName := 'CityID';
    f.DataSet := ds;
    f := TStringField.Create(ds);
    f.FieldName := 'City';
    f.Size := 20;
    f.FieldKind := fkLookup;
    f.KeyFields := 'CityID';
    f.LookupDataSet := FCities;
    f.LookupKeyFields := 'ID';
    f.LookupResultField := 'Name';
    f.DataSet := ds;
    ds.CreateDataset;
    ds.AppendRecord([2]);
    ds.First;
    src.DataSet := ds;
    l := TProbeLookupList.Create(FForm);
    l.Parent := FForm;
    l.ListField := 'Country';
    l.DataField := 'City';
    l.DataSource := src;
    AssertEquals('the result field, then ListField''s', 2, l.ListColumnCount);
    AssertEquals('Name', l.ListColumns[0].FieldName);
    AssertEquals('Country', l.ListColumns[1].FieldName);
    AssertEquals('Japan', l.ListColumnText[1, 1]);
    AssertEquals('the bound row', 1, l.ItemIndex);
    l.DataSource := nil;
  finally
    src.Free;
    ds.Free;
  end;
end;

procedure TDBLookupColumnsTest.TestTheRowsFollowTheTable;
var
  l: TProbeLookupList;
begin
  l := NewList('Name;Country');
  l.DataSource := FPeopleSrc;
  l.DataField := 'CityID';
  FCities.AppendRecord([4, 'Oslo', 'Norway', 700000]);
  AssertEquals('a fourth row', 4, l.Items.Count);
  AssertEquals('Oslo', l.Items[3]);
  AssertEquals('with its country', 'Norway', l.ListColumnText[3, 1]);
end;

procedure TDBLookupColumnsTest.TestTheComboBoxKeepsTheColumnsToo;
var
  c: TProbeLookupCombo;
begin
  c := NewCombo('Name;Country;Pop');
  c.DataSource := FPeopleSrc;
  c.DataField := 'CityID';
  AssertEquals('three columns', 3, c.ListColumnCount);
  AssertEquals('the field shows the row''s text', 'Tokyo', c.Text);
  AssertEquals('Japan', c.ListColumnText[1, 1]);
  AssertEquals(IntToStr(CPops[2]), c.ListColumnText[1, 2]);
  AssertTrue('a number is right-aligned', c.ListColumns[2].Alignment = taRightJustify);
end;

{ ------------------------------------------------------------------ the look ---------- }

procedure TDBLookupColumnsTest.TestColumnsAreDrawnSideBySide;
var
  l: TProbeLookupList;
  bmp: TBGRABitmap;
  x: Integer;
begin
  l := NewList('Name;Country');
  FCities.FieldByName('Name').DisplayWidth := 8;
  l.ListField := 'Name;Country';   // the width is read as the rows are built
  bmp := RenderList(l, 300, 60);
  try
    x := LineX(bmp, 0, 59);
    AssertTrue('a line between the columns', x > 0);
    AssertTrue('the first column has its text', InkIn(bmp, 0, x - 1, 0, 19) > 0);
    AssertTrue('the second column has its text', InkIn(bmp, x + 1, 299, 0, 19) > 0);
    AssertTrue('and it is the country, not the city again',
      LastInkX(bmp, x + 1, 299, 0, 19) > x + 20);
  finally
    bmp.Free;
  end;
end;

procedure TDBLookupColumnsTest.TestDisplayWidthSetsTheColumnWidth;
var
  l: TProbeLookupList;
  bmp: TBGRABitmap;
  x1, x2: Integer;
begin
  l := NewList('Name;Country');
  FCities.FieldByName('Name').DisplayWidth := 6;
  l.ListField := 'Name;Country';
  bmp := RenderList(l, 300, 60);
  try
    x1 := LineX(bmp, 0, 59);
  finally
    bmp.Free;
  end;
  FCities.FieldByName('Name').DisplayWidth := 12;
  l.ListField := 'Name;Country';
  bmp := RenderList(l, 300, 60);
  try
    x2 := LineX(bmp, 0, 59);
  finally
    bmp.Free;
  end;
  AssertTrue('both drawn', (x1 > 0) and (x2 > 0));
  AssertTrue('twice the characters, further out', x2 > x1);
  AssertEquals('six characters more is six times the same step', 0, (x2 - x1) mod 6);
  AssertTrue('and the step is a character''s width', (x2 - x1) div 6 >= 4);
end;

procedure TDBLookupColumnsTest.TestANumberColumnIsRightAligned;
var
  l: TProbeLookupList;
  bmp: TBGRABitmap;
  x: Integer;
begin
  l := NewList('Pop;Name');
  FCities.FieldByName('Pop').DisplayWidth := 20;
  l.ListField := 'Pop;Name';
  bmp := RenderList(l, 300, 60);
  try
    x := LineX(bmp, 0, 59);
    AssertTrue('drawn', x > 0);
    AssertTrue('the number ends near the column''s end', LastInkX(bmp, 0, x - 1, 0, 19) > x - 8);
    AssertTrue('and does not start at its beginning', FirstInkX(bmp, 0, x - 1, 0, 19) > 20);
  finally
    bmp.Free;
  end;
end;

procedure TDBLookupColumnsTest.TestRightToLeftRunsTheColumnsFromTheRight;
var
  l: TProbeLookupList;
  bmp: TBGRABitmap;
  xl, xr: Integer;
begin
  l := NewList('Name;Country');
  FCities.FieldByName('Name').DisplayWidth := 8;
  l.ListField := 'Name;Country';
  bmp := RenderList(l, 300, 60);
  try
    xl := LineX(bmp, 0, 59);
  finally
    bmp.Free;
  end;
  l.BiDiMode := bdRightToLeft;
  bmp := RenderList(l, 300, 60);
  try
    xr := LineX(bmp, 0, 59);
  finally
    bmp.Free;
  end;
  AssertTrue('drawn both ways', (xl > 0) and (xr > 0));
  AssertEquals('the line mirrored', 300 - 1 - xl, xr);
end;

procedure TDBLookupColumnsTest.TestOneColumnDrawsNoLine;
var
  l: TProbeLookupList;
  bmp: TBGRABitmap;
begin
  l := NewList('Name');
  bmp := RenderList(l, 300, 60);
  try
    AssertEquals('no line', -1, LineX(bmp, 0, 59));
    AssertTrue('the text', InkIn(bmp, 0, 299, 0, 19) > 0);
  finally
    bmp.Free;
  end;
end;

procedure TDBLookupColumnsTest.TestTheDropDownRowsDrawTheColumns;
var
  c: TProbeLookupCombo;
  bmp: TBGRABitmap;
  x: Integer;
begin
  c := NewCombo('Name;Country');
  FCities.FieldByName('Name').DisplayWidth := 8;
  c.ListField := 'Name;Country';
  bmp := RenderPopup(c, 300, 60);
  try
    x := LineX(bmp, 0, 59);
    AssertTrue('a line between the columns', x > 0);
    AssertTrue('the country in the second', InkIn(bmp, x + 1, 299, 0, 19) > 0);
  finally
    bmp.Free;
  end;
end;

{ ------------------------------------------------------------------ DropDownAlign ----- }

procedure TDBLookupColumnsTest.TestDropDownLeftLinesUpTheEdges;
var
  a, wa: TRect;
begin
  a := Rect(100, 50, 250, 76);   // a field 150 wide
  wa := Rect(0, 0, 2000, 1000);
  AssertEquals('daLeft: the left edges', 100, TyLookupDropDownLeft(a, 300, daLeft, False, wa));
  wa := Rect(-1000, 0, 2000, 1000);
  AssertEquals('daRight: the right edges', -50, TyLookupDropDownLeft(a, 300, daRight, False, wa));
  AssertEquals('daCenter: the middles', 25, TyLookupDropDownLeft(a, 300, daCenter, False, wa));
  AssertEquals('right-to-left, daLeft is the right edges', -50,
    TyLookupDropDownLeft(a, 300, daLeft, True, wa));
  AssertEquals('right-to-left, daRight the left ones', 100,
    TyLookupDropDownLeft(a, 300, daRight, True, wa));
  AssertEquals('daCenter has no side', 25, TyLookupDropDownLeft(a, 300, daCenter, True, wa));
end;

procedure TDBLookupColumnsTest.TestDropDownLeftStaysOnTheWorkArea;
var
  a: TRect;
begin
  a := Rect(100, 50, 250, 76);
  AssertEquals('pushed back off the left edge', 0,
    TyLookupDropDownLeft(a, 300, daRight, False, Rect(0, 0, 2000, 1000)));
  AssertEquals('pushed back off the right edge', 350 - 300,
    TyLookupDropDownLeft(a, 300, daLeft, False, Rect(0, 0, 350, 1000)));
end;

procedure TDBLookupColumnsTest.TestDropDownAlignDefaultsAndStreams;
var
  dm, dm2: TDataModule;
  c, c2: TTyDBLookupComboBox;
  ms, txt: TMemoryStream;
  s: string;
begin
  dm := TDataModule.CreateNew(nil);
  dm2 := TDataModule.CreateNew(nil);
  ms := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    dm.Name := 'Root';
    c := TTyDBLookupComboBox.Create(dm);
    c.Name := 'Lookup';
    AssertTrue('daLeft, as VCL''s', c.DropDownAlign = daLeft);
    ms.WriteComponent(c);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    SetString(s, PChar(txt.Memory), txt.Size);
    AssertEquals('the default is not written', 0, Pos('DropDownAlign', s));
    ms.Clear;
    c.DropDownAlign := daCenter;
    ms.WriteComponent(dm);
    ms.Position := 0;
    ms.ReadComponent(dm2);
    c2 := dm2.FindComponent('Lookup') as TTyDBLookupComboBox;
    AssertTrue('read back', c2.DropDownAlign = daCenter);
  finally
    txt.Free;
    ms.Free;
    dm2.Free;
    dm.Free;
  end;
end;

procedure TDBLookupColumnsTest.TestTheDropDownOpensWhereItSays;
var
  c: TProbeLookupCombo;
  f: TCustomForm;
  tl: TPoint;

  procedure Open(AAlign: TTyDropDownAlign);
  begin
    c.DropDownAlign := AAlign;
    c.DropDown;
    AssertTrue('setup: open', c.DroppedDown);
    AssertTrue('setup: the drop-down''s form', c.PopupList.Parent is TCustomForm);
    f := TCustomForm(c.PopupList.Parent);
    tl := c.ClientToScreen(Point(0, 0));
  end;

begin
  FForm.SetBounds(-4000, -4000, 500, 400);
  FForm.Visible := True;
  GWorkArea := Rect(-100000, -100000, 100000, 100000);
  TyPopupWorkArea := @WorkAreaForTest;
  c := NewCombo('Name');
  c.ItemWidth := 300;   // wider than the field (150)
  Open(daRight);
  try
    AssertEquals('daRight: the right edges together', tl.X + c.Width, f.Left + f.Width);
  finally
    c.CloseUp;
  end;
  Open(daCenter);
  try
    AssertEquals('daCenter: the middles together', tl.X + c.Width div 2, f.Left + f.Width div 2);
  finally
    c.CloseUp;
  end;
  Open(daLeft);
  try
    AssertEquals('daLeft: the left edges together', tl.X, f.Left);
  finally
    c.CloseUp;
  end;
end;

procedure TDBLookupColumnsTest.TestColumnHeadersDoNotBecomeListItems;
var
  List: TProbeLookupList;
  Bmp: TBGRABitmap;
  Before, Divider: Integer;
begin
  FCities.FieldByName('Name').DisplayLabel := 'City';
  FCities.FieldByName('Name').DisplayWidth := 10;
  List := NewList('Name;Country');
  UseTheme(List);
  List.ItemHeight := 20;
  Before := List.ItemRect(0).Top;
  AssertTrue('Object Inspector can enable headers', IsPublishedProp(List, 'ShowColumnHeaders'));
  AssertEquals('old forms leave column headers off', 0, GetOrdProp(List, 'ShowColumnHeaders'));
  SetOrdProp(List, 'ShowColumnHeaders', 1);
  AssertEquals('first item is still a data row', 'Paris', List.Items[0]);
  AssertEquals(3, List.Items.Count);
  AssertEquals(Before + List.ItemHeight, List.ItemRect(0).Top);
  AssertEquals(-1, List.GetIndexAtXY(8, Before + 2));
  AssertEquals(0, List.GetIndexAtXY(8, Before + List.ItemHeight + 2));
  AssertEquals('City', List.ListColumns[0].Title);
  Bmp := RenderList(List, List.Width, List.Height);
  try
    Divider := LineX(Bmp, Before + List.ItemHeight + 3, Before + List.ItemHeight + 8);
    AssertTrue('the data columns are divided', Divider > 0);
    AssertEquals('header divider aligns with the data rows', Divider,
      LineX(Bmp, Before + 3, Before + 8));
    AssertTrue('both drawn column titles have ink',
      (InkIn(Bmp, 0, Divider - 1, Before + 4, Before + List.ItemHeight - 2) > 0) and
      (InkIn(Bmp, Divider + 1, 299, Before + 4, Before + List.ItemHeight - 2) > 0));
  finally
    Bmp.Free;
  end;
end;

procedure TDBLookupColumnsTest.TestPopupHeightIncludesColumnHeaders;
var
  Combo: TProbeLookupCombo;
  Before, Height: Integer;
  List: TTyCustomListBox;
begin
  Combo := NewCombo('Name;Country');
  UseTheme(Combo);
  Before := Combo.PopupHeight;
  List := Combo.NewPopupList;
  try
    Height := List.ItemHeight;
  finally
    List.Free;
  end;
  AssertTrue('Object Inspector can enable popup headers',
    IsPublishedProp(Combo, 'ShowColumnHeaders'));
  SetOrdProp(Combo, 'ShowColumnHeaders', 1);
  AssertEquals('the popup remains tall enough for the same three data rows',
    Before + Height, Combo.PopupHeight);
  AssertEquals(3, Combo.Items.Count);
end;

procedure TDBLookupColumnsTest.TestPopupHeaderDoesNotSelectARow;
var
  Combo: TProbeLookupCombo;
  List: TTyCustomListBox;
begin
  Combo := NewCombo('Name;Country');
  UseTheme(Combo);
  Combo.ShowColumnHeaders := True;
  FForm.Show;
  Application.ProcessMessages;
  Combo.DropDown;
  try
    List := Combo.PopupList;
    AssertTrue('the real popup opened', Combo.DroppedDown);
    AssertNotNull(List);
    AssertTrue('the header reserves space', List.ItemRect(0).Top >= List.ItemHeight);
    AssertEquals(-1, List.GetIndexAtXY(12, List.ItemRect(0).Top - 3));
    AssertEquals(0, List.GetIndexAtXY(12, List.ItemRect(0).Top + 3));
    AssertEquals('Tokyo', List.Items[1]);
  finally
    Combo.CloseUp;
  end;
end;

initialization
  RegisterClass(TTyDBLookupComboBox);
  RegisterTest(TDBLookupColumnsTest);
end.
