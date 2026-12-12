unit test.listbox.review;
{$mode objfpc}{$H+}
{ The independent review of #409-#411: nine findings, each pinned here by the probe that found
  it (reused as it was written) and, where one probe could not tell the whole story, by a
  second test beside it. }
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, LCLIntf, StdCtrls,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Base, tyControls.ScrollBar,
  tyControls.ListBox, tyControls.CheckListBox, tyControls.ValueListEditor,
  tyControls.FontListBox, tyControls.OfficeListBox;

type
  TRvList = class(TTyListBox)
  protected
    function CurrentStates: TTyStateSet; override;
  public
    Focus: Boolean;
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Sync;
  end;

  TRvCheck = class(TTyCheckListBox)
  public
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure MoveTo(X, Y: Integer);
  end;

  TListBoxReviewTest = class(TTestCase)
  private
    FForm: TForm;
    FCalls: Integer;
    FIdx: array of Integer;
    FRects: array of TRect;
    FStates: array of TOwnerDrawState;
    FInk, FGround: TColor;
    procedure MeasureBigFirst(Sender: TObject; Index: Integer; var AHeight: Integer);
    procedure FillHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure DefaultHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure RecHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure InkHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
      ARect: TRect; AState: TOwnerDrawState);
    procedure VData(Sender: TObject; Index: Integer; var Data: string);
    function VFind(Sender: TObject; const FindString: string): Integer;
    function Snap(AList: TControl; W, H, PPI: Integer): TBGRABitmap;
    function FindBar(AList: TWinControl; AKind: TTyScrollBarKind): TTyScrollBar;
    function MakeChecks: TRvCheck;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the reviewer's nine probes }
    procedure TestVarHeightBarStaysWhileScrolled;
    procedure TestMultiSelectCaretSurvivesOwnerDraw;
    procedure TestCheckListSmallIntegerObjectIsNotAHeader;
    procedure TestVirtualIndexOfDoesNotWalkOnData;
    procedure TestItemIndexOnHeaderLandsAfterIt;
    procedure TestHeaderUnderPointerIsNotHot;
    procedure TestColumnsAt150HandlerRectsAreItemRects;
    procedure TestRtlColumnsBarIsMirrored;
    procedure TestDisabledOwnerDrawIsDimmedLikeTheDefault;
    { and beside them }
    procedure TestDisabledCanvasComesWithTheDimmedColours;
    procedure TestDisabledDefaultGroundIsDimmed;
    procedure TestHeadersTravelWithTheirRows;
    procedure TestHeadersDoNotSurviveClearOrAssign;
    procedure TestAHeaderReadsUncheckedWhateverObjectsSays;
    procedure TestBecomingAHeaderLeavesTheApplicationsObject;
    procedure TestVirtualIndexOfAsksOnDataFindOnly;
    procedure TestScrollWidthBarIsMirroredToo;
    procedure TestItemIndexOnALastHeaderLandsBeforeIt;
    procedure TestTheKeysStillTravelOverAHeader;
    procedure TestRebuildingListsRefuseVirtualMode;
  end;

implementation

function TRvList.CurrentStates: TTyStateSet;
begin
  Result := inherited CurrentStates;
  if Focus then Result := Result - [tysNormal] + [tysFocused];
end;

procedure TRvList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

procedure TRvList.Sync;
begin UpdateScrollBar; end;

procedure TRvCheck.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

procedure TRvCheck.MoveTo(X, Y: Integer);
begin MouseMove([], X, Y); end;

procedure TListBoxReviewTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FCalls := 0;
  SetLength(FIdx, 0); SetLength(FRects, 0); SetLength(FStates, 0);
end;

procedure TListBoxReviewTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TListBoxReviewTest.MeasureBigFirst(Sender: TObject; Index: Integer; var AHeight: Integer);
begin
  if Index = 0 then AHeight := 200 else AHeight := 20;
end;

procedure TListBoxReviewTest.FillHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  { The VCL idiom: fill the row with the prepared brush, then write the text. }
  ACanvas.FillRect(ARect);
  ACanvas.TextOut(ARect.Left + 4, ARect.Top + 2, TTyCustomListBox(Sender).Items[Index]);
end;

procedure TListBoxReviewTest.DefaultHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  TTyCustomListBox(Sender).DefaultDrawItem(ACanvas, Index, ARect, AState);
end;

procedure TListBoxReviewTest.RecHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  Inc(FCalls);
  SetLength(FIdx, FCalls); FIdx[FCalls - 1] := Index;
  SetLength(FRects, FCalls); FRects[FCalls - 1] := ARect;
  SetLength(FStates, FCalls); FStates[FCalls - 1] := AState;
end;

procedure TListBoxReviewTest.InkHandler(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  if Index = 0 then
  begin
    FInk := ColorToRGB(ACanvas.Font.Color);
    FGround := ColorToRGB(ACanvas.Brush.Color);
  end;
end;

procedure TListBoxReviewTest.VData(Sender: TObject; Index: Integer; var Data: string);
begin
  Inc(FCalls);
  Data := 'row' + IntToStr(Index);
end;

function TListBoxReviewTest.VFind(Sender: TObject; const FindString: string): Integer;
begin
  Result := 99999;
end;

function TListBoxReviewTest.Snap(AList: TControl; W, H, PPI: Integer): TBGRABitmap;
var
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(W, H);
    Bmp.Canvas.Brush.Style := bsSolid;
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, W, H);
    if AList is TRvList then TRvList(AList).Render(Bmp.Canvas, Rect(0, 0, W, H), PPI)
    else TRvCheck(AList).Render(Bmp.Canvas, Rect(0, 0, W, H), PPI);
    Result := TBGRABitmap.Create(Bmp);
  finally
    Bmp.Free;
  end;
end;

function TListBoxReviewTest.FindBar(AList: TWinControl; AKind: TTyScrollBarKind): TTyScrollBar;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to AList.ControlCount - 1 do
    if (AList.Controls[i] is TTyScrollBar) and (TTyScrollBar(AList.Controls[i]).Kind = AKind) then
      Exit(TTyScrollBar(AList.Controls[i]));
end;

function TListBoxReviewTest.MakeChecks: TRvCheck;
begin
  Result := TRvCheck.Create(FForm);
  Result.Parent := FForm;
  Result.Items.Add('A'); Result.Items.Add('H1'); Result.Items.Add('B'); Result.Items.Add('C');
  Result.Header[1] := True;
end;

{ ---- the reviewer's probes -------------------------------------------------------------- }

procedure TListBoxReviewTest.TestVarHeightBarStaysWhileScrolled;
var
  l: TRvList;
  b: TTyScrollBar;
  vis0, vis1: Boolean;
begin
  { Three rows, the first taller than the box (200), the others 20; ItemHeight 40. Scrolled
    down by one, row 0 is out of view above: the vertical bar must stay. }
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.ItemHeight := 40;
  l.SetBounds(0, 0, 160, 100);
  l.Items.Add('Banner'); l.Items.Add('B'); l.Items.Add('C');
  l.Style := lbOwnerDrawVariable;
  l.OnMeasureItem := @MeasureBigFirst;
  l.TopIndex := 0; l.Sync;
  b := FindBar(l, sbVertical);
  vis0 := (b <> nil) and b.Visible;
  l.TopIndex := 1; l.Sync;
  b := FindBar(l, sbVertical);
  vis1 := (b <> nil) and b.Visible;
  AssertTrue(Format('bar at top=0 visible=%s', [BoolToStr(vis0, True)]), vis0);
  AssertTrue(Format('TopIndex=%d (row 0 scrolled out above) but vertical bar visible=%s',
    [l.TopIndex, BoolToStr(vis1, True)]), vis1 or (l.TopIndex = 0));
end;

procedure TListBoxReviewTest.TestMultiSelectCaretSurvivesOwnerDraw;
var
  l: TRvList;
  std, od: TBGRABitmap;
  r: TRect;
  x, y, diffStd, diffOd: Integer;
  pTopStd, pTopOd: TBGRAPixel;
begin
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.ItemHeight := 24;
  l.SetBounds(0, 0, 160, 100);
  l.Items.Add('Alpha'); l.Items.Add('Beta'); l.Items.Add('Gamma');
  l.MultiSelect := True;
  l.Focus := True;
  l.ItemIndex := 1;       // caret + selection on row 1
  l.Selected[1] := False; // caret row not selected: outline on the plain ground
  r := l.ItemRect(1);
  std := Snap(l, 160, 100, 96);
  l.Style := lbOwnerDrawFixed;
  l.OnDrawItem := @FillHandler;
  od := Snap(l, 160, 100, 96);
  try
    y := r.Top;
    diffStd := 0; diffOd := 0;
    for x := 70 to 140 do
    begin
      if std.GetPixel(x, y) <> std.GetPixel(x, y + 2) then Inc(diffStd);
      if od.GetPixel(x, y) <> od.GetPixel(x, y + 2) then Inc(diffOd);
    end;
    pTopStd := std.GetPixel(80, y); pTopOd := od.GetPixel(80, y);
    AssertTrue(Format('standard render outlines the caret row top edge: %d px differ', [diffStd]),
      diffStd > 50);
    AssertTrue(Format('owner-drawn (FillRect handler) caret top edge: %d px differ from the row ' +
      '(std pixel %d,%d,%d / od pixel %d,%d,%d) -- the focus outline is gone',
      [diffOd, pTopStd.red, pTopStd.green, pTopStd.blue, pTopOd.red, pTopOd.green, pTopOd.blue]),
      diffOd > 50);
  finally
    std.Free; od.Free;
  end;
end;

procedure TListBoxReviewTest.TestCheckListSmallIntegerObjectIsNotAHeader;
var
  cl: TRvCheck;
begin
  { An application that keeps a small integer id in Objects[] (TObject(PtrInt(9))). }
  cl := TRvCheck.Create(FForm);
  cl.Parent := FForm;
  cl.Items.AddObject('Nine', TObject(PtrInt(9)));
  cl.Items.AddObject('Twelve', TObject(PtrInt(12)));
  cl.Items.AddObject('Five', TObject(PtrInt(5)));
  AssertFalse(Format('row with id 9: Header=%s State=%d Enabled=%s',
    [BoolToStr(cl.Header[0], True), Ord(cl.State[0]), BoolToStr(cl.ItemEnabled[0], True)]),
    cl.Header[0]);
  AssertFalse(Format('row with id 12: Header=%s Enabled=%s',
    [BoolToStr(cl.Header[1], True), BoolToStr(cl.ItemEnabled[1], True)]), cl.Header[1]);
end;

procedure TListBoxReviewTest.TestVirtualIndexOfDoesNotWalkOnData;
var
  l: TRvList;
  idx: Integer;
begin
  { VCL's TListBoxStrings.IndexOf in a virtual style asks OnDataFind (DoFindData). }
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.OnData := @VData;
  l.OnDataFind := @VFind;
  l.Style := lbVirtual;
  l.Count := 100000;
  FCalls := 0;
  idx := l.Items.IndexOf('row99999');
  AssertTrue(Format('Items.IndexOf on 100000 virtual rows -> %d after %d OnData calls',
    [idx, FCalls]), FCalls < 10);
end;

procedure TListBoxReviewTest.TestItemIndexOnHeaderLandsAfterIt;
var
  cl: TRvCheck;
begin
  { docs/controls/checklistbox.md: "ItemIndex 指向它时落到它后面的第一个条目". }
  cl := MakeChecks;
  cl.ItemIndex := 3;   // C
  cl.ItemIndex := 1;   // the header
  AssertEquals('ItemIndex := header (from below) lands on the first item after it (B=2)',
    2, cl.ItemIndex);
end;

procedure TListBoxReviewTest.TestHeaderUnderPointerIsNotHot;
var
  cl: TRvCheck;
  r: TRect;
  k: Integer;
  img: TBGRABitmap;
begin
  cl := TRvCheck.Create(FForm);
  cl.Parent := FForm;
  cl.Font.PixelsPerInch := 96;
  cl.ItemHeight := 24;
  cl.SetBounds(0, 0, 160, 100);
  cl.Items.Add('Group'); cl.Items.Add('B'); cl.Items.Add('C');
  cl.Header[0] := True;
  cl.Style := lbOwnerDrawFixed;
  cl.OnDrawItem := @RecHandler;
  r := cl.ItemRect(0);
  cl.MoveTo(80, (r.Top + r.Bottom) div 2);
  img := Snap(cl, 160, 100, 96);
  img.Free;
  AssertTrue('the rows were drawn', FCalls > 0);
  for k := 0 to FCalls - 1 do
    if FIdx[k] = 0 then
      AssertFalse('the header row under the pointer is told odHotLight', odHotLight in FStates[k]);
  { ...while an item under it is }
  r := cl.ItemRect(1);
  cl.MoveTo(80, (r.Top + r.Bottom) div 2);
  FCalls := 0;
  img := Snap(cl, 160, 100, 96);
  img.Free;
  for k := 0 to FCalls - 1 do
    if FIdx[k] = 1 then
      AssertTrue('an item under the pointer is told odHotLight', odHotLight in FStates[k]);
end;

procedure TListBoxReviewTest.TestColumnsAt150HandlerRectsAreItemRects;
var
  l: TRvList;
  img: TBGRABitmap;
  k, hit: Integer;
  ir, hr: TRect;
begin
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 144;
  l.ItemHeight := 24;
  l.SetBounds(0, 0, 300, 160);
  for k := 0 to 29 do l.Items.Add('Item ' + IntToStr(k));
  l.Columns := 3;
  l.Style := lbOwnerDrawFixed;
  l.OnDrawItem := @RecHandler;
  l.ItemIndex := 25;   // scroll a few columns in
  img := Snap(l, 300, 160, 144);
  img.Free;
  AssertTrue('some rows drawn', FCalls > 0);
  for k := 0 to FCalls - 1 do
  begin
    ir := l.ItemRect(FIdx[k]);
    hr := FRects[k];
    AssertTrue(Format('row %d: handler rect (%d,%d,%d,%d) vs ItemRect (%d,%d,%d,%d)',
      [FIdx[k], hr.Left, hr.Top, hr.Right, hr.Bottom, ir.Left, ir.Top, ir.Right, ir.Bottom]),
      EqualRect(ir, hr));
    hit := l.GetIndexAtXY((hr.Left + hr.Right) div 2, (hr.Top + hr.Bottom) div 2);
    AssertEquals(Format('hit test at the centre of row %d', [FIdx[k]]), FIdx[k], hit);
  end;
end;

procedure TListBoxReviewTest.TestRtlColumnsBarIsMirrored;
var
  l: TRvList;
  b: TTyScrollBar;
  k: Integer;
begin
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.ItemHeight := 24;
  l.SetBounds(0, 0, 200, 100);
  l.BiDiMode := bdRightToLeft;
  for k := 0 to 39 do l.Items.Add('Item ' + IntToStr(k));
  l.Columns := 2;
  l.Sync;
  b := FindBar(l, sbHorizontal);
  AssertTrue('a bottom bar exists', (b <> nil) and b.Visible);
  AssertTrue(Format('RTL columns: first column on the right; bottom bar MirrorHorizontal=%s, ' +
    'Position=%d of Max=%d', [BoolToStr(b.MirrorHorizontal, True), b.Position, b.Max]),
    b.MirrorHorizontal);
  l.BiDiMode := bdLeftToRight;
  l.Sync;
  AssertFalse('left to right it is not', FindBar(l, sbHorizontal).MirrorHorizontal);
end;

procedure TListBoxReviewTest.TestDisabledOwnerDrawIsDimmedLikeTheDefault;
var
  l: TRvList;
  std, od, fill: TBGRABitmap;
  r: TRect;
  darkStd, darkOd, darkFill: Integer;
  function Dark(B: TBGRABitmap): Integer;
  var xx, yy: Integer; p: TBGRAPixel;
  begin
    Result := 0;
    for yy := r.Top to r.Bottom - 1 do
      for xx := r.Left to r.Right - 1 do
      begin
        p := B.GetPixel(xx, yy);
        if p.red + p.green + p.blue < 200 then Inc(Result);
      end;
  end;
begin
  { TyListBox:disabled has opacity: 0.5 -- the painter dims its layer at EndPaint. A handler
    that only calls DefaultDrawItem should look like the box without one. }
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.ItemHeight := 24;
  l.SetBounds(0, 0, 160, 100);
  l.Items.Add('MMMMMMMM'); l.Items.Add('Beta'); l.Items.Add('Gamma');
  l.Enabled := False;
  r := l.ItemRect(0);
  std := Snap(l, 160, 100, 96);
  l.Style := lbOwnerDrawFixed;
  l.OnDrawItem := @DefaultHandler;
  od := Snap(l, 160, 100, 96);
  l.OnDrawItem := @FillHandler;
  fill := Snap(l, 160, 100, 96);
  try
    darkStd := Dark(std); darkOd := Dark(od); darkFill := Dark(fill);
    AssertTrue(Format('disabled row 0 near-black pixels: no handler %d, DefaultDrawItem handler %d, ' +
      'FillRect+TextOut handler %d', [darkStd, darkOd, darkFill]),
      (darkOd <= darkStd + 5) and (darkFill <= darkStd + 5));
  finally
    std.Free; od.Free; fill.Free;
  end;
end;

{ ---- beside them ------------------------------------------------------------------------ }

procedure TListBoxReviewTest.TestDisabledCanvasComesWithTheDimmedColours;
var
  l: TRvList;
  img: TBGRABitmap;
  en: TColor;
begin
  { The canvas a disabled list hands over carries the colours the box shows: its ink and
    ground dimmed as the box's own rows are -- not the enabled ones. }
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.ItemHeight := 24;
  l.SetBounds(0, 0, 160, 100);
  l.Items.Add('Alpha');
  l.Style := lbOwnerDrawFixed;
  l.OnDrawItem := @InkHandler;
  img := Snap(l, 160, 100, 96); img.Free;
  en := FInk;
  l.Enabled := False;
  img := Snap(l, 160, 100, 96); img.Free;
  AssertTrue(Format('the disabled ink (%.6x) is not the enabled one (%.6x)', [FInk, en]),
    FInk <> en);
  AssertTrue(Format('it is paler: %d > %d', [Red(FInk) + Green(FInk) + Blue(FInk),
    Red(en) + Green(en) + Blue(en)]),
    Red(FInk) + Green(FInk) + Blue(FInk) > Red(en) + Green(en) + Blue(en) + 60);
end;

procedure TListBoxReviewTest.TestDisabledDefaultGroundIsDimmed;
var
  l: TRvList;
  Bmp: TBitmap;
  en, dis: TColor;
begin
  { DefaultDrawItem asked for the selected row's ground on a disabled list paints it dimmed,
    as the box's own selected row is -- not the enabled highlight. }
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.Items.Add('Alpha');
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(100, 24);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, 100, 24);
    l.DefaultDrawItem(Bmp.Canvas, 0, Rect(0, 0, 100, 24), [odSelected]);
    en := ColorToRGB(Bmp.Canvas.Pixels[96, 2]);
    l.Enabled := False;
    Bmp.Canvas.FillRect(0, 0, 100, 24);
    l.DefaultDrawItem(Bmp.Canvas, 0, Rect(0, 0, 100, 24), [odSelected]);
    dis := ColorToRGB(Bmp.Canvas.Pixels[96, 2]);
  finally Bmp.Free; end;
  AssertTrue(Format('the disabled ground (%.6x) is paler than the enabled one (%.6x)', [dis, en]),
    Red(dis) + Green(dis) + Blue(dis) > Red(en) + Green(en) + Blue(en) + 60);
end;

procedure TListBoxReviewTest.TestHeadersTravelWithTheirRows;
var
  cl: TRvCheck;
begin
  { The header flag is the control's own, beside each row: it has to go where the row goes,
    whatever moves the rows. Rows: A, H1 (header), B, C. }
  cl := MakeChecks;
  cl.Items.Insert(0, 'Top');
  AssertTrue('an insert above moves it down with its row', cl.Header[2] and not cl.Header[1]);
  cl.Items.Delete(0);
  AssertTrue('a delete above moves it back', cl.Header[1] and not cl.Header[2]);
  cl.Items.Exchange(1, 3);
  AssertTrue('Exchange takes it along', cl.Header[3] and not cl.Header[1]);
  AssertEquals('...on its own row', 'H1', cl.Items[3]);
  cl.Items.Move(3, 0);
  AssertTrue('Move takes it along', cl.Header[0] and not cl.Header[3]);
  AssertEquals('...on its own row', 'H1', cl.Items[0]);
  cl.Items[0] := 'ZZ';
  cl.Sorted := True;
  AssertEquals('sorting moves the row to the end', 'ZZ', cl.Items[3]);
  AssertTrue('and the header with it', cl.Header[3]);
  AssertFalse('no other row became one', cl.Header[0] or cl.Header[1] or cl.Header[2]);
  cl.Items.Add('AA');
  AssertTrue('a sorted insert in front of it keeps it on its row', cl.Header[4]);
end;

procedure TListBoxReviewTest.TestHeadersDoNotSurviveClearOrAssign;
var
  cl: TRvCheck;
  sl: TStringList;
begin
  cl := MakeChecks;
  sl := TStringList.Create;
  try
    sl.Add('x'); sl.Add('y'); sl.Add('z');
    cl.Items := sl;
    AssertFalse('rows assigned in are items', cl.Header[0] or cl.Header[1] or cl.Header[2]);
    cl.Header[1] := True;
    cl.Items.Clear;
    cl.Items.Add('p'); cl.Items.Add('q');
    AssertFalse('rows added after Clear are items', cl.Header[0] or cl.Header[1]);
  finally sl.Free; end;
end;

procedure TListBoxReviewTest.TestAHeaderReadsUncheckedWhateverObjectsSays;
var
  cl: TRvCheck;
begin
  { The check state still lives in Objects[]: a value written there by hand cannot make a
    caption checked. }
  cl := MakeChecks;
  cl.Items.Objects[1] := TObject(PtrInt(1));
  AssertTrue('a header reads cbUnchecked', cl.State[1] = cbUnchecked);
  AssertFalse('and not Checked', cl.Checked[1]);
  AssertEquals('nor is it counted', 0, cl.CheckedCount);
end;

procedure TListBoxReviewTest.TestBecomingAHeaderLeavesTheApplicationsObject;
var
  cl: TRvCheck;
  o: TObject;
begin
  cl := TRvCheck.Create(FForm);
  o := TObject.Create;
  try
    cl.Items.AddObject('Group', o);
    cl.Items.AddObject('Item', TObject(PtrInt(9)));
    cl.Header[0] := True;
    AssertTrue('the application''s object is still in its row', cl.Items.Objects[0] = o);
    AssertTrue('and so is its id', PtrInt(cl.Items.Objects[1]) = 9);
    cl.Header[0] := False;
    AssertTrue('and stays there', cl.Items.Objects[0] = o);
  finally o.Free; end;
end;

procedure TListBoxReviewTest.TestVirtualIndexOfAsksOnDataFindOnly;
var
  l: TRvList;
begin
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.OnData := @VData;
  l.Style := lbVirtual;
  l.Count := 100000;
  FCalls := 0;
  AssertEquals('without OnDataFind, IndexOf finds nothing, as VCL''s DoFindData', -1,
    l.Items.IndexOf('row5'));
  AssertEquals('and asks for no row', 0, FCalls);
  l.OnDataFind := @VFind;
  AssertEquals('with it, its answer', 99999, l.Items.IndexOf('anything'));
  l.Count := 50;
  AssertEquals('an answer past the end is no row', -1, l.Items.IndexOf('anything'));
  AssertEquals('still no row asked for', 0, FCalls);
end;

procedure TListBoxReviewTest.TestScrollWidthBarIsMirroredToo;
var
  l: TRvList;
  b: TTyScrollBar;
begin
  l := TRvList.Create(FForm);
  l.Parent := FForm;
  l.Font.PixelsPerInch := 96;
  l.SetBounds(0, 0, 160, 100);
  l.Items.Add('a');
  l.BiDiMode := bdRightToLeft;
  l.ScrollWidth := 500;
  l.Sync;
  b := FindBar(l, sbHorizontal);
  AssertTrue('the ScrollWidth bar is there', (b <> nil) and b.Visible);
  AssertTrue('mirrored: the reading start is at the right', b.MirrorHorizontal);
end;

procedure TListBoxReviewTest.TestItemIndexOnALastHeaderLandsBeforeIt;
var
  cl: TRvCheck;
begin
  cl := TRvCheck.Create(FForm);
  cl.Items.Add('A'); cl.Items.Add('B'); cl.Items.Add('H');
  cl.Header[2] := True;
  cl.ItemIndex := 2;
  AssertEquals('nothing after the header: the item before it', 1, cl.ItemIndex);
end;

procedure TListBoxReviewTest.TestTheKeysStillTravelOverAHeader;
var
  cl: TRvCheck;
begin
  { ItemIndex from code lands after a header; the keys go the way they are travelling. }
  cl := MakeChecks;
  cl.ItemIndex := 2;
  cl.SimulateKeyDown(VK_UP);
  AssertEquals('Up from the item under a header goes over it', 0, cl.ItemIndex);
end;

procedure TListBoxReviewTest.TestRebuildingListsRefuseVirtualMode;
var
  v: TTyValueListEditor;
  f: TTyFontListBox;
begin
  { Both rebuild Items themselves: a virtual Style would make that rebuild raise. }
  v := TTyValueListEditor.Create(FForm);
  v.Style := lbVirtual;
  AssertTrue('the value list editor stays lbStandard', v.Style = lbStandard);
  f := TTyFontListBox.Create(FForm);
  f.Style := lbVirtualOwnerDraw;
  AssertTrue('the font list box takes lbOwnerDrawFixed', f.Style = lbOwnerDrawFixed);
end;

initialization
  RegisterTest(TListBoxReviewTest);
end.
