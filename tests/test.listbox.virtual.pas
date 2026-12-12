unit test.listbox.virtual;
{$mode objfpc}{$H+}
{ #410: the list box's virtual mode -- Style lbVirtual / lbVirtualOwnerDraw, a Count, the text
  from OnData when the box needs it, type-to-find through OnDataFind.

  "Cheap" is pinned by COUNTING: a million rows, and the number of OnData calls each operation
  makes -- painting asks for the rows on screen, the keys, the selection and the scroll range
  ask for none. A time bound alone would pass on a fast machine with the strings built. }
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  StdCtrls, tyControls.ListBox, tyControls.CheckListBox, tyControls.DB.Lists;

type
  TVirtList = class(TTyListBox)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Press(AKey: TUTF8Char);
  end;

  TListBoxVirtualTest = class(TTestCase)
  private
    FForm: TForm;
    FDataCalls: Integer;
    FObjectCalls: Integer;
    FFindCalls: Integer;
    FFindSeen: string;
    FFindAnswer: Integer;
    FDrawCalls: Integer;
    FDrawIndex: array of Integer;
    procedure Data(Sender: TObject; Index: Integer; var AData: string);
    procedure DataObject(Sender: TObject; Index: Integer; var ADataObject: TObject);
    function DataFind(Sender: TObject; const FindString: string): Integer;
    procedure Draw(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    function MakeList(ACount: Integer): TVirtList;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestVirtualStyleEmptiesItemsAndTurnsSortedOff;
    procedure TestCountIsWritableOnlyInVirtualMode;
    procedure TestItemsReadThroughOnDataAndOnDataObject;
    procedure TestItemsCannotBeChangedInVirtualMode;
    procedure TestPaintAsksOnlyForTheRowsOnScreen;
    procedure TestAMillionRowsNavigateWithoutStrings;
    procedure TestAMillionRowsMultiSelectWithoutStrings;
    procedure TestTypeAheadAsksOnDataFind;
    procedure TestTypeAheadWithoutOnDataFindAsksForNoRows;
    procedure TestShrinkingCountDropsTheSelectionOnLostRows;
    procedure TestAssigningItemsLeavesVirtualMode;
    procedure TestVirtualOwnerDrawHandsRowsToOnDrawItem;
    procedure TestVirtualItemsAreNotStreamed;
    procedure TestDeleteSelectedLeavesTheApplicationsRows;
    procedure TestCheckListAndDBListHaveNoVirtualMode;
  end;

implementation

const
  W = 160;
  H = 100;

procedure TVirtList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

procedure TVirtList.Press(AKey: TUTF8Char);
begin UTF8KeyPress(AKey); end;

procedure TListBoxVirtualTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FDataCalls := 0; FObjectCalls := 0; FFindCalls := 0; FDrawCalls := 0;
  FFindSeen := ''; FFindAnswer := -1;
  SetLength(FDrawIndex, 0);
end;

procedure TListBoxVirtualTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TListBoxVirtualTest.Data(Sender: TObject; Index: Integer; var AData: string);
begin
  Inc(FDataCalls);
  AData := 'row ' + IntToStr(Index);
end;

procedure TListBoxVirtualTest.DataObject(Sender: TObject; Index: Integer;
  var ADataObject: TObject);
begin
  Inc(FObjectCalls);
  ADataObject := TObject(PtrInt(Index + 1000));
end;

function TListBoxVirtualTest.DataFind(Sender: TObject; const FindString: string): Integer;
begin
  Inc(FFindCalls);
  FFindSeen := FindString;
  Result := FFindAnswer;
end;

procedure TListBoxVirtualTest.Draw(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  Inc(FDrawCalls);
  SetLength(FDrawIndex, FDrawCalls);
  FDrawIndex[FDrawCalls - 1] := Index;
end;

function TListBoxVirtualTest.MakeList(ACount: Integer): TVirtList;
begin
  Result := TVirtList.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.ItemHeight := 24;
  Result.SetBounds(0, 0, W, H);
  Result.OnData := @Data;
  Result.Style := lbVirtual;
  Result.Count := ACount;
end;

procedure TListBoxVirtualTest.TestVirtualStyleEmptiesItemsAndTurnsSortedOff;
var l: TVirtList;
begin
  { VCL's SetStyle: into virtual mode the stored rows go, and Sorted with them -- the rows are
    the application's from here on, in its order. }
  l := TVirtList.Create(FForm);
  l.Items.Add('b'); l.Items.Add('a');
  l.Sorted := True;
  l.ItemIndex := 0;
  l.Style := lbVirtual;
  AssertEquals('no rows until Count says so', 0, l.Count);
  AssertEquals('Items reads the virtual count', 0, l.Items.Count);
  AssertFalse('Sorted is off', l.Sorted);
  AssertEquals('the selection went with the rows', -1, l.ItemIndex);
  l.Sorted := True;
  AssertFalse('and cannot be turned back on in virtual mode', l.Sorted);
  l.Count := 3;
  AssertEquals('Count', 3, l.Items.Count);
end;

procedure TListBoxVirtualTest.TestCountIsWritableOnlyInVirtualMode;
var
  l: TVirtList;
  raised: Boolean;
begin
  l := TVirtList.Create(FForm);
  l.Items.Add('x');
  AssertEquals('Count reads Items outside virtual mode', 1, l.Count);
  raised := False;
  try
    l.Count := 5;
  except
    on EListError do raised := True;
  end;
  AssertTrue('writing it there raises EListError, as VCL''s', raised);
  AssertEquals('and changes nothing', 1, l.Items.Count);
  l.Style := lbVirtual;
  l.Count := 5;
  AssertEquals('in virtual mode it is the row count', 5, l.Count);
  l.Count := -3;
  AssertEquals('a negative count is no rows', 0, l.Count);
end;

procedure TListBoxVirtualTest.TestItemsReadThroughOnDataAndOnDataObject;
var l: TVirtList;
begin
  l := MakeList(10);
  l.OnDataObject := @DataObject;
  AssertEquals('Items[i] is OnData''s answer', 'row 7', l.Items[7]);
  AssertEquals('asked once for it', 1, FDataCalls);
  AssertEquals('Objects[i] is OnDataObject''s', PtrInt(1003), PtrInt(l.Items.Objects[3]));
  l.ItemIndex := 4;
  AssertEquals('the selection text reads the row', 'row 4', l.GetSelectedText);
  l.OnData := nil;
  AssertEquals('no handler: an empty row', '', l.Items[2]);
end;

procedure TListBoxVirtualTest.TestItemsCannotBeChangedInVirtualMode;
var
  l: TVirtList;
  raised: Boolean;
begin
  l := MakeList(4);
  raised := False;
  try l.Items.Add('more'); except on EListError do raised := True; end;
  AssertTrue('Add is refused: the rows are OnData''s', raised);
  raised := False;
  try l.Items.Delete(0); except on EListError do raised := True; end;
  AssertTrue('Delete is refused', raised);
  raised := False;
  try l.Items[1] := 'x'; except on EListError do raised := True; end;
  AssertTrue('a write is refused', raised);
  AssertEquals('Count is unchanged', 4, l.Count);
  l.Items.Clear;
  AssertEquals('Clear is Count := 0', 0, l.Count);
  AssertTrue('and the list is still virtual', l.Style = lbVirtual);
end;

procedure TListBoxVirtualTest.TestPaintAsksOnlyForTheRowsOnScreen;
var
  l: TVirtList;
  Bmp: TBitmap;
begin
  l := MakeList(1000000);
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(W, H);
    l.TopIndex := 500000;
    FDataCalls := 0;
    l.Render(Bmp.Canvas, Rect(0, 0, W, H), 96);
  finally Bmp.Free; end;
  AssertTrue(Format('a paint asked for the rows it showed, %d calls', [FDataCalls]),
    (FDataCalls > 0) and (FDataCalls <= l.VisibleRows + 1));
end;

procedure TListBoxVirtualTest.TestAMillionRowsNavigateWithoutStrings;
var
  l: TVirtList;
  t0: QWord;
begin
  t0 := GetTickCount64;
  l := MakeList(1000000);
  FDataCalls := 0;
  l.ItemIndex := 999999;
  AssertEquals('ItemIndex on the last row', 999999, l.ItemIndex);
  AssertEquals('scrolled to show it', 1000000 - l.VisibleRows, l.TopIndex);
  l.SimulateKeyDown(VK_HOME);
  AssertEquals('Home', 0, l.ItemIndex);
  l.SimulateKeyDown(VK_NEXT);
  AssertEquals('PageDown', l.VisibleRows, l.ItemIndex);
  l.SimulateKeyDown(VK_END);
  AssertEquals('End', 999999, l.ItemIndex);
  l.SimulateKeyDown(VK_UP);
  AssertEquals('Up', 999998, l.ItemIndex);
  l.TopIndex := 123456;
  AssertEquals('TopIndex', 123456, l.TopIndex);
  AssertEquals('none of it asked for a row''s text', 0, FDataCalls);
  AssertTrue(Format('and it took %d ms', [GetTickCount64 - t0]), GetTickCount64 - t0 < 3000);
end;

procedure TListBoxVirtualTest.TestAMillionRowsMultiSelectWithoutStrings;
var l: TVirtList;
begin
  l := MakeList(1000000);
  l.MultiSelect := True;
  FDataCalls := 0;
  l.SelectAll;
  AssertEquals('SelectAll selects every row', 1000000, l.SelCount);
  l.ClearSelection;
  l.SelectRange(10, 19, True);
  AssertEquals('a range', 10, l.SelCount);
  AssertTrue('Selected[]', l.Selected[15] and not l.Selected[20]);
  l.ItemIndex := 700000;
  AssertTrue('ItemIndex selects its row', l.Selected[700000]);
  AssertEquals('none of it asked for a row''s text', 0, FDataCalls);
end;

procedure TListBoxVirtualTest.TestTypeAheadAsksOnDataFind;
var l: TVirtList;
begin
  l := MakeList(1000000);
  l.OnDataFind := @DataFind;
  FFindAnswer := 543210;
  FDataCalls := 0;
  l.Press('q');
  AssertEquals('OnDataFind was asked', 1, FFindCalls);
  AssertEquals('with the typed prefix', 'q', FFindSeen);
  AssertEquals('its answer is the selection', 543210, l.ItemIndex);
  l.Press('u');
  AssertEquals('a growing prefix is asked as a whole', 'qu', FFindSeen);
  FFindAnswer := 2000000;
  l.Press('x');
  AssertEquals('an answer past the end selects nothing new', 543210, l.ItemIndex);
  AssertEquals('and no row''s text was built', 0, FDataCalls);
end;

procedure TListBoxVirtualTest.TestTypeAheadWithoutOnDataFindAsksForNoRows;
var l: TVirtList;
begin
  l := MakeList(1000);
  FDataCalls := 0;
  l.Press('r');
  AssertEquals('no OnDataFind: no type-to-find', -1, l.ItemIndex);
  AssertEquals('and no row was asked for its text', 0, FDataCalls);
end;

procedure TListBoxVirtualTest.TestShrinkingCountDropsTheSelectionOnLostRows;
var l: TVirtList;
begin
  l := MakeList(100);
  l.ItemIndex := 80;
  l.Count := 50;
  AssertEquals('the selected row is gone, and the selection with it', -1, l.ItemIndex);
  AssertTrue('TopIndex is back in range', l.TopIndex <= 50 - l.VisibleRows);
  l.MultiSelect := True;
  l.Selected[10] := True;
  l.Selected[40] := True;
  l.Count := 20;
  AssertEquals('only the surviving row stays selected', 1, l.SelCount);
  l.Count := 60;
  AssertFalse('a row that comes back is not selected', l.Selected[40]);
end;

procedure TListBoxVirtualTest.TestAssigningItemsLeavesVirtualMode;
var
  l: TVirtList;
  sl: TStringList;
begin
  l := MakeList(10);
  l.Style := lbVirtualOwnerDraw;
  sl := TStringList.Create;
  try
    sl.Add('one'); sl.Add('two');
    l.Items := sl;
  finally sl.Free; end;
  AssertTrue('Items hands the rows back: lbOwnerDrawFixed', l.Style = lbOwnerDrawFixed);
  AssertEquals('Count is Items''', 2, l.Count);
  AssertEquals('the rows are the assigned ones', 'two', l.Items[1]);
end;

procedure TListBoxVirtualTest.TestVirtualOwnerDrawHandsRowsToOnDrawItem;
var
  l: TVirtList;
  Bmp: TBitmap;
begin
  l := MakeList(1000);
  l.Style := lbVirtualOwnerDraw;
  l.Count := 1000;
  l.OnDrawItem := @Draw;
  l.TopIndex := 300;
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(W, H);
    l.Render(Bmp.Canvas, Rect(0, 0, W, H), 96);
  finally Bmp.Free; end;
  AssertEquals('every visible row went to the handler', l.VisibleRows, FDrawCalls);
  AssertEquals('starting at TopIndex', 300, FDrawIndex[0]);
  l.Style := lbVirtual;
  FDrawCalls := 0;
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(W, H);
    l.Render(Bmp.Canvas, Rect(0, 0, W, H), 96);
  finally Bmp.Free; end;
  AssertEquals('lbVirtual draws its own rows', 0, FDrawCalls);
end;

procedure TListBoxVirtualTest.TestVirtualItemsAreNotStreamed;
var
  l: TVirtList;
  ms: TMemoryStream;
  s: string;
begin
  l := MakeList(50);
  FDataCalls := 0;
  ms := TMemoryStream.Create;
  try
    ms.WriteComponent(l);
    SetLength(s, ms.Size);
    if ms.Size > 0 then Move(ms.Memory^, s[1], ms.Size);
  finally ms.Free; end;
  AssertEquals('writing the form asked for no row', 0, FDataCalls);
  AssertEquals('and wrote no Items', 0, Pos('Items.Strings', s));
end;

procedure TListBoxVirtualTest.TestDeleteSelectedLeavesTheApplicationsRows;
var l: TVirtList;
begin
  l := MakeList(10);
  l.ItemIndex := 3;
  AssertEquals('nothing is deleted', 0, l.DeleteSelected);
  AssertEquals('the rows are still there', 10, l.Count);
  AssertEquals('and so is the selection', 3, l.ItemIndex);
end;

procedure TListBoxVirtualTest.TestCheckListAndDBListHaveNoVirtualMode;
var
  c: TTyCheckListBox;
  d: TTyDBListBox;
begin
  { A check list keeps each row's check in Items, a DB list box finds the field's text in
    Items: neither has a list to be virtual over. The virtual styles act as their twins. }
  c := TTyCheckListBox.Create(FForm);
  c.Items.Add('kept');
  c.Checked[0] := True;
  c.Style := lbVirtual;
  AssertTrue('lbVirtual is lbStandard on a check list', c.Style = lbStandard);
  AssertEquals('and its rows and checks stay', 1, c.CheckedCount);
  c.Style := lbVirtualOwnerDraw;
  AssertTrue('lbVirtualOwnerDraw is lbOwnerDrawFixed', c.Style = lbOwnerDrawFixed);
  d := TTyDBListBox.Create(FForm);
  d.Style := lbVirtual;
  AssertTrue('lbVirtual is lbStandard on a DB list box', d.Style = lbStandard);
end;

initialization
  RegisterTest(TListBoxVirtualTest);
end.
