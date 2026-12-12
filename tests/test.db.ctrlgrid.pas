unit test.db.ctrlgrid;
{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, Forms, LCLType, DB,
  fpcunit, testregistry, dbfixtures, tyControls.DB.CtrlGrid, tyControls.DB.Edits,
  tyControls.ScrollBar, tyControls.Controller, tyControls.BuiltinThemes,
  tyControls.ColorMath, tyControls.Css.Values, tyControls.Panel, tyControls.Painter;

type
  TDBCtrlGridTest = class(TTestCase)
  private
    FForm: TForm;
    FFixture: TDbRowsFixture;
    FGrid: TTyDBCtrlGrid;
    FSeen: TStringList;
    procedure PaintPanel(Sender: TObject; ACanvas: TCanvas; AIndex: Integer;
      const ARect: TRect; ASelected: Boolean);
    procedure Press(AKey: Word);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestClassRegisteredForFormFiles;
    procedure TestInactivePanelsReadTheirOwnRecords;
    procedure TestOnlyTheLiveEditorChangesTheCurrentRecord;
    procedure TestClickKeyboardAndWheelNavigate;
    procedure TestInsertAndDeleteRespectPermissions;
    procedure TestTemplateChildrenRoundTrip;
    procedure TestDesignerProvidesTheTemplateWhenUnbound;
    procedure TestScrollBarTracksRecords;
    procedure TestSelectedColorPaintsTheLivePanel;
    procedure TestDarkSelectionUsesDarkSurface;
    procedure TestInactivePanelAndChildDrawAtDeviceScale;
  end;

implementation

type
  TGridAccess = class(TTyDBCtrlGrid);
  TWindowAccess = class(TTyCustomDBEdit);
  TCustomControlAccess = class(TCustomControl);

  TRecordPaintProbe = class(TTyDBEdit)
  protected
    procedure Paint; override;
  end;

var
  PaintedText: TStringList;

procedure TRecordPaintProbe.Paint;
begin
  if PaintedText <> nil then PaintedText.Add(Text + '@' + IntToStr(Font.PixelsPerInch));
  inherited Paint;
end;

procedure TDBCtrlGridTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FFixture := NewRowsFixture(nil);
  FGrid := TTyDBCtrlGrid.Create(FForm);
  FGrid.Name := 'Grid';
  FGrid.Parent := FForm;
  FGrid.DataSource := FFixture.Src;
  FSeen := TStringList.Create;
end;

procedure TDBCtrlGridTest.TearDown;
begin
  FSeen.Free;
  FForm.Free;
  FFixture.Free;
end;

procedure TDBCtrlGridTest.PaintPanel(Sender: TObject; ACanvas: TCanvas;
  AIndex: Integer; const ARect: TRect; ASelected: Boolean);
begin
  FSeen.Add(IntToStr(FFixture.DS.FieldByName('ID').AsInteger));
end;

procedure TDBCtrlGridTest.Press(AKey: Word);
begin
  TGridAccess(FGrid).KeyDown(AKey, []);
end;

procedure TDBCtrlGridTest.TestClassRegisteredForFormFiles;
begin
  AssertTrue('form files can resolve TTyDBCtrlGrid',
    GetClass('TTyDBCtrlGrid') <> nil);
end;

procedure TDBCtrlGridTest.TestInactivePanelsReadTheirOwnRecords;
var
  Editor, Notes: TRecordPaintProbe;
  Bmp: TBitmap;
begin
  Editor := TRecordPaintProbe.Create(FForm);
  Editor.Parent := FGrid.Panel;
  Editor.SetBounds(8, 8, 145, 32);
  Editor.DataField := 'Name';
  Notes := TRecordPaintProbe.Create(FForm);
  Notes.Parent := FGrid.Panel;
  Notes.SetBounds(8, 42, 145, 28);
  Notes.DataField := 'ID';
  Notes.Font.PixelsPerInch := 144;
  AssertEquals('the live editor binds to the grid source', 'Row 01', Editor.Text);
  FGrid.OnPaintPanel := @PaintPanel;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(FGrid.Width, FGrid.Height);
    PaintedText := FSeen;
    TGridAccess(FGrid).PaintWindow(Bmp.Canvas.Handle);
    AssertTrue('second editor rendering', FSeen.IndexOf('Row 02@96') >= 0);
    AssertTrue('third editor rendering', FSeen.IndexOf('Row 03@96') >= 0);
    AssertTrue('second unnamed control renders its own field at its own DPI',
      FSeen.IndexOf('2@144') >= 0);
    AssertTrue('second unnamed control also renders the third row at its own DPI',
      FSeen.IndexOf('3@144') >= 0);
    AssertTrue('OnPaintPanel reads records from the same buffer index',
      (FSeen.IndexOf('2') >= 0) and (FSeen.IndexOf('3') >= 0));
    AssertEquals('current record unchanged', 1, FFixture.DS.FieldByName('ID').AsInteger);
    AssertEquals('live editor unchanged', 'Row 01', Editor.Text);
  finally
    PaintedText := nil;
    Bmp.Free;
  end;
end;

procedure TDBCtrlGridTest.TestOnlyTheLiveEditorChangesTheCurrentRecord;
var
  Editor: TTyDBEdit;
  Bmp: TBitmap;
begin
  Editor := TTyDBEdit.Create(FForm);
  Editor.Parent := FGrid.Panel;
  Editor.DataField := 'Name';
  FFixture.DS.Edit;
  Editor.Text := 'Pending';
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(FGrid.Width, FGrid.Height);
    TGridAccess(FGrid).PaintWindow(Bmp.Canvas.Handle);
    AssertEquals('rendering the other records preserves an unposted edit', 'Pending', Editor.Text);
    AssertTrue(FFixture.DS.State = dsEdit);
  finally
    Bmp.Free;
  end;
  TWindowAccess(Editor).EditingDone;
  FFixture.DS.Post;
  AssertEquals('Pending', FFixture.DS.FieldByName('Name').AsString);
  FFixture.DS.Next;
  AssertEquals('Row 02', Editor.Text);
end;

procedure TDBCtrlGridTest.TestClickKeyboardAndWheelNavigate;
var
  R: TRect;
begin
  FForm.Show;
  Application.ProcessMessages;
  FGrid.ColCount := 2;
  FGrid.RowCount := 2;
  R := FGrid.PanelRect(1);
  AssertEquals('vertical fills across columns first', FGrid.PanelWidth, R.Left);
  AssertEquals(0, R.Top);
  TGridAccess(FGrid).MouseDown(mbLeft, [], R.Left + 2, R.Top + 2);
  AssertEquals(2, FFixture.DS.FieldByName('ID').AsInteger);
  AssertEquals(R.Left, FGrid.Panel.Left);
  Press(VK_DOWN);
  AssertEquals(4, FFixture.DS.FieldByName('ID').AsInteger);
  AssertTrue(TGridAccess(FGrid).DoMouseWheel([], 120, Point(0, 0)));
  AssertEquals(3, FFixture.DS.FieldByName('ID').AsInteger);
  FGrid.Orientation := cgoHorizontal;
  R := FGrid.PanelRect(1);
  AssertEquals('horizontal fills down rows first', 0, R.Left);
  AssertEquals(FGrid.PanelHeight, R.Top);
  Press(VK_RIGHT);
  AssertEquals(5, FFixture.DS.FieldByName('ID').AsInteger);
end;

procedure TDBCtrlGridTest.TestInsertAndDeleteRespectPermissions;
begin
  FGrid.AllowInsert := False;
  Press(VK_INSERT);
  AssertTrue(FFixture.DS.State = dsBrowse);
  FGrid.AllowInsert := True;
  Press(VK_INSERT);
  AssertTrue(FFixture.DS.State = dsInsert);
  Press(VK_ESCAPE);
  AssertTrue(FFixture.DS.State = dsBrowse);
  FGrid.AllowDelete := False;
  Press(VK_DELETE);
  AssertEquals(CFixRowCount, FFixture.DS.RecordCount);
  FGrid.AllowDelete := True;
  Press(VK_DELETE);
  AssertEquals(CFixRowCount - 1, FFixture.DS.RecordCount);
end;

procedure TDBCtrlGridTest.TestTemplateChildrenRoundTrip;
var
  Editor, Loaded: TTyDBEdit;
  ReaderForm: TForm;
  LoadedGrid: TTyDBCtrlGrid;
  Stream: TMemoryStream;
begin
  FGrid.DataSource := nil;
  FGrid.RowCount := 2;
  FGrid.PanelHeight := 88;
  FGrid.SelectedColor := clFuchsia;
  Editor := TTyDBEdit.Create(FForm);
  Editor.Name := 'Editor';
  Editor.Parent := FGrid.Panel;
  Editor.DataField := 'Name';
  ReaderForm := TForm.CreateNew(nil);
  Stream := TMemoryStream.Create;
  RegisterClass(TTyDBEdit);
  try
    Stream.WriteComponent(FForm);
    Stream.Position := 0;
    Stream.ReadComponent(ReaderForm);
    LoadedGrid := ReaderForm.FindComponent('Grid') as TTyDBCtrlGrid;
    Loaded := ReaderForm.FindComponent('Editor') as TTyDBEdit;
    AssertNotNull(LoadedGrid);
    AssertNotNull(Loaded);
    AssertSame('loaded inside the internal panel', LoadedGrid.Panel, Loaded.Parent);
    AssertEquals('Name', Loaded.DataField);
    AssertEquals(2, LoadedGrid.RowCount);
    AssertEquals(88, LoadedGrid.PanelHeight);
    AssertEquals(LongInt(clFuchsia), LongInt(LoadedGrid.SelectedColor));
  finally
    Stream.Free;
    ReaderForm.Free;
  end;
end;

procedure TDBCtrlGridTest.TestDesignerProvidesTheTemplateWhenUnbound;
begin
  FGrid.DataSource := nil;
  FGrid.Parent := nil;
  TGridAccess(FGrid).SetDesigning(True);
  try
    FGrid.Parent := FForm;
    AssertTrue('the design-time panel is visible', FGrid.Panel.Visible);
    AssertTrue('the panel accepts controls', csAcceptsControls in FGrid.Panel.ControlStyle);
    AssertFalse('the surrounding grid does not accept controls',
      csAcceptsControls in FGrid.ControlStyle);
    AssertEquals(0, FGrid.Panel.Left);
    AssertEquals(0, FGrid.Panel.Top);
  finally
    FGrid.Parent := nil;
    TGridAccess(FGrid).SetDesigning(False);
    FGrid.Parent := FForm;
  end;
  AssertFalse('no live controls when dataset is closed', FGrid.Panel.Visible);
end;

procedure TDBCtrlGridTest.TestScrollBarTracksRecords;
var
  Bar: TTyScrollBar;
  I: Integer;
begin
  Bar := nil;
  for I := 0 to FGrid.ControlCount - 1 do
    if FGrid.Controls[I] is TTyScrollBar then Bar := TTyScrollBar(FGrid.Controls[I]);
  AssertNotNull(Bar);
  FFixture.DS.MoveBy(12);
  AssertEquals(12, Bar.Position);
  AssertEquals(CFixRowCount - 1, Bar.Max);
  Bar.Position := 3;
  AssertEquals(4, FFixture.DS.FieldByName('ID').AsInteger);
  FFixture.DS.Close;
  AssertFalse(Bar.Enabled);
  AssertEquals(0, FGrid.PanelCount);
end;

procedure TDBCtrlGridTest.TestSelectedColorPaintsTheLivePanel;
var
  Bmp: TBitmap;
begin
  FGrid.SelectedColor := clFuchsia;
  FGrid.PanelBorder := cgbNone;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(FGrid.Panel.Width, FGrid.Panel.Height);
    TCustomControlAccess(FGrid.Panel).PaintWindow(Bmp.Canvas.Handle);
    AssertEquals(LongInt(ColorToRGB(clFuchsia)),
      LongInt(ColorToRGB(Bmp.Canvas.Pixels[20, 20])));
  finally
    Bmp.Free;
  end;
end;

procedure TDBCtrlGridTest.TestDarkSelectionUsesDarkSurface;
var
  Theme: TTyStyleController;
  Editor: TTyDBEdit;
  Bmp: TBitmap;
  Index: Integer;
begin
  TyRegisterBuiltinThemes;
  Theme := TTyStyleController.Create(FForm);
  Theme.ThemeName := 'default';
  Theme.Mode := 'dark';
  FGrid.Controller := Theme;
  Bmp := TBitmap.Create;
  try
    Bmp.SetSize(FGrid.Panel.Width, FGrid.Panel.Height);
    TCustomControlAccess(FGrid.Panel).PaintWindow(Bmp.Canvas.Handle);
    AssertTrue('the selected panel stays dark over a light host',
      TyLuminance(TyColorFromLCL(Bmp.Canvas.Pixels[20, 20])) < 0.35);
    Editor := TTyDBEdit.Create(FForm);
    Editor.Parent := FGrid.Panel;
    Editor.Controller := Theme;
    Editor.SetBounds(8, 8, 145, 32);
    Editor.DataField := 'Name';
    Bmp.SetSize(Editor.Width, Editor.Height);
    TCustomControlAccess(Editor).PaintWindow(Bmp.Canvas.Handle);
    AssertTrue('editor corners use the grid panel backdrop',
      TyLuminance(TyColorFromLCL(Bmp.Canvas.Pixels[0, 0])) < 0.35);
    for Index := 0 to FGrid.ControlCount - 1 do
      if FGrid.Controls[Index] is TTyScrollBar then
        AssertSame('the embedded scrollbar follows the grid controller',
          Theme, TTyScrollBar(FGrid.Controls[Index]).Controller);
  finally
    Bmp.Free;
  end;
end;

procedure TDBCtrlGridTest.TestInactivePanelAndChildDrawAtDeviceScale;
var
  Theme: TTyStyleController;
  Child: TTyPanel;
  Raster: TBitmap;
  PanelBounds: TRect;
begin
  Theme := TTyStyleController.Create(FForm);
  Theme.LoadThemeCSS('TyDBCtrlGridPanel { background: #102030; }');
  FGrid.Controller := Theme;
  PanelBounds := FGrid.PanelRect(2);
  Child := TTyPanel.Create(FForm);
  Child.Parent := FGrid.Panel;
  Child.SetBounds(17, 22, 50, 28);
  Child.StyleOverride := 'background: #ABCDEF; border-width: 0; border-radius: 0;';

  Raster := TBitmap.Create;
  try
    Raster.SetSize(FGrid.Width * 2, FGrid.Height * 2);
    Raster.Canvas.Brush.Color := clWhite;
    Raster.Canvas.FillRect(0, 0, Raster.Width, Raster.Height);
    { Only the host knows the raster scale. The detached child has no window. }
    TyRegisterRasterCanvas(TCustomControlAccess(FGrid).Canvas, 2);
    try
      TCustomControlAccess(FGrid).PaintWindow(Raster.Canvas.Handle);
    finally
      TyUnregisterRasterCanvas(TCustomControlAccess(FGrid).Canvas);
    end;
    AssertEquals('background of the third record spans the scaled cell', $302010,
      ColorToRGB(Raster.Canvas.Pixels[2 * (PanelBounds.Left + 10), 2 * (PanelBounds.Top + 12)]));
    AssertEquals('the detached child uses the scaled offset and clip', $EFCDAB,
      ColorToRGB(Raster.Canvas.Pixels[2 * (PanelBounds.Left + 42), 2 * (PanelBounds.Top + 35)]));
  finally
    Raster.Free;
  end;
end;

initialization
  RegisterTest(TDBCtrlGridTest);
end.
