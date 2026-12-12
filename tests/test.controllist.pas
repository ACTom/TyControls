unit test.controllist;
{$mode objfpc}{$H+}

{ TTyControlList (#483): the virtual list whose rows are painted from one designed item.
  Geometry of the three layouts, scrolling, the selection (single, Ctrl, Shift, all), the
  keyboard, the row events and states, the row cache, the template's controls painted per row
  (shown, hidden, enabled per item), the button that reports its row, the token views, the
  form file in the designer's shape and at run time, and the designer's item area. }

interface

uses
  Classes, SysUtils, Types, Math, Graphics, Controls, ExtCtrls, StdCtrls, LCLType, LCLIntf,
  LMessages, Forms, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.TyLabel,
  tyControls.Button, tyControls.ScrollBar, tyControls.ControlList;

type
  TCLProbe = class(TTyControlList)
  public
    procedure Down(X, Y: Integer; AShift: TShiftState = []);
    procedure Up(X, Y: Integer; AShift: TShiftState = []);
    procedure ClickAt(X, Y: Integer; AShift: TShiftState = []);
    procedure Move(X, Y: Integer);
    procedure Leave;
    procedure Key(AKey: Word; AShift: TShiftState = []);
    procedure Wheel(ADelta: Integer);
    function Hint(X, Y: Integer; out ARect: TRect): string;
    function ItemCentre(AIndex: Integer): TPoint;
    function Allowed(AClass: TClass): Boolean;
    function DesignArea: TRect;
    procedure Focus;
  end;

  TControlListTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FLog: TStringList;
    FDrawn: TStringList;
    FClickIndex: Integer;
    FClicks: Integer;
    FShape: TShape;
    function NewList(AW: Integer = 300; AH: Integer = 200): TCLProbe;
    function Shot(AList: TTyCustomControlList): TBitmap;
    procedure NoteBefore(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    procedure NoteChange(Sender: TObject);
    procedure NoteItemClick(Sender: TObject);
    procedure NoteDblClick(Sender: TObject);
    procedure NoteButtonClick(Sender: TObject);
    procedure OddItemsOff(Sender: TObject; AIndex: Integer; var AEnabled: Boolean);
    procedure HideOnOdd(Sender: TObject; AIndex: Integer; AControl: TControl; var AVisible: Boolean);
    procedure DisableOnOdd(Sender: TObject; AIndex: Integer; AControl: TControl; var AEnabled: Boolean);
    procedure CaptionPerRow(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    procedure ItemHint(Sender: TObject; AIndex: Integer; var AHint: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaults;
    procedure TestSingleColumnGeometry;
    procedure TestMarginsSeparateTheItems;
    procedure TestItemAtPosIsTheInverseOfItemRect;
    procedure TestMultiTopToBottomFillsRows;
    procedure TestMultiLeftToRightFillsColumnsAndScrollsSideways;
    procedure TestNoItemWidthMeansOneColumn;
    procedure TestScrollRangeOfAHundredThousandItems;
    procedure TestItemIndexScrollsIntoViewAndFiresOnChange;
    procedure TestItemCountClampsItemIndexAndClearsSelection;
    procedure TestKeyboardInOneColumn;
    procedure TestKeyboardInAGrid;
    procedure TestKeyboardSkipsDisabledItems;
    procedure TestClickSelectsAndReportsTheItem;
    procedure TestMultiSelectCtrlAndShift;
    procedure TestShiftArrowExtendsFromTheAnchor;
    procedure TestSelectAllAndClearOnAHundredThousand;
    procedure TestWheelScrollsOneItemOrPixels;
    procedure TestHotItemFollowsThePointer;
    procedure TestItemStates;
    procedure TestBeforeDrawItemOnlyForVisibleItems;
    procedure TestRowCacheScrollRendersOnlyNewRows;
    procedure TestRowCacheHoverRendersTwoRows;
    procedure TestInvalidateAndUpdateItemDropTheirRows;
    procedure TestTemplateControlPaintedInEveryRow;
    procedure TestOnShowControlHidesPerItem;
    procedure TestOnEnableControlIsPerItemAndRestored;
    procedure TestSelectedItemIsFilledAndLabelTakesItsInk;
    procedure TestSelectionColorsAreTokenViews;
    procedure TestItemColorIsATokenView;
    procedure TestDisabledItemIsFaded;
    procedure TestButtonClickReportsItsRow;
    procedure TestReleaseElsewhereClicksNothing;
    procedure TestPressCancelledWhenRowChanges;
    procedure TestReleaseRechecksRowEnabled;
    procedure TestLeaveRestoresListCursor;
    procedure TestADisabledItemTakesNoClick;
    procedure TestDoubleClickOnAnItem;
    procedure TestButtonLooksHotOnlyInTheHotRow;
    procedure TestHintPerItemAndControl;
    procedure TestTemplateFollowsTheItemWidth;
    procedure TestAutoSizedLabelFollowsItsCaption;
    procedure TestOnlyGraphicControlsAreAccepted;
    procedure TestDesignerItemAreaAndInternalBars;
    procedure TestFormFileRoundTripPutsControlsInTheItem;
    procedure TestAddControlToItem;
  end;

implementation

type
  THostForm = class(TForm)
  published
    CL: TTyControlList;
  end;

  TComponentAccess = class(TComponent);

{ TCLProbe }

procedure TCLProbe.Down(X, Y: Integer; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift, X, Y);
end;

procedure TCLProbe.Up(X, Y: Integer; AShift: TShiftState);
begin
  MouseUp(mbLeft, AShift, X, Y);
end;

procedure TCLProbe.ClickAt(X, Y: Integer; AShift: TShiftState);
begin
  Down(X, Y, AShift);
  Up(X, Y, AShift);
end;

procedure TCLProbe.Move(X, Y: Integer);
begin
  MouseMove([], X, Y);
end;

procedure TCLProbe.Leave;
begin
  MouseLeave;
end;

procedure TCLProbe.Key(AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

procedure TCLProbe.Wheel(ADelta: Integer);
begin
  DoMouseWheel([], ADelta, Point(10, 10));
end;

function TCLProbe.Hint(X, Y: Integer; out ARect: TRect): string;
var
  info: THintInfo;
begin
  info := Default(THintInfo);
  info.HintControl := Self;
  info.CursorPos := Point(X, Y);
  info.HintStr := '';
  Perform(CM_HINTSHOW, 0, LParam(@info));
  ARect := info.CursorRect;
  Result := info.HintStr;
end;

function TCLProbe.ItemCentre(AIndex: Integer): TPoint;
var
  r: TRect;
begin
  r := ItemRect(AIndex);
  Result := Point((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
end;

function TCLProbe.Allowed(AClass: TClass): Boolean;
begin
  Result := ChildClassAllowed(AClass);
end;

function TCLProbe.DesignArea: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  AdjustClientRect(Result);
end;

procedure TCLProbe.Focus;
begin
  DoEnter;
end;

{ TControlListTest }

procedure TControlListTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 600, 500);
  FCtl := TTyStyleController.Create(nil);
  FCtl.ThemeName := 'default';
  FCtl.Mode := 'light';
  FLog := TStringList.Create;
  FDrawn := TStringList.Create;
  FClickIndex := -2;
  FClicks := 0;
end;

procedure TControlListTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
  FreeAndNil(FLog);
  FreeAndNil(FDrawn);
end;

function TControlListTest.NewList(AW, AH: Integer): TCLProbe;
begin
  Result := TCLProbe.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, AW, AH);
end;

function TControlListTest.Shot(AList: TTyCustomControlList): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(AList.Width, AList.Height);
  Result.Canvas.Brush.Color := clFuchsia;
  Result.Canvas.FillRect(0, 0, AList.Width, AList.Height);
  AList.RenderTo(Result.Canvas);
end;

procedure TControlListTest.NoteBefore(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  FDrawn.Add(Format('%d:%d,%d,%d,%d', [Index, ARect.Left, ARect.Top, ARect.Right, ARect.Bottom]));
end;

procedure TControlListTest.NoteChange(Sender: TObject);
begin
  FLog.Add('change ' + IntToStr(TTyCustomControlList(Sender).ItemIndex));
end;

procedure TControlListTest.NoteItemClick(Sender: TObject);
begin
  FLog.Add('item ' + IntToStr(TTyCustomControlList(Sender).ItemIndex));
end;

procedure TControlListTest.NoteDblClick(Sender: TObject);
begin
  FLog.Add('dbl ' + IntToStr(TTyCustomControlList(Sender).ItemIndex));
end;

procedure TControlListTest.NoteButtonClick(Sender: TObject);
begin
  Inc(FClicks);
  FClickIndex := TTyCustomControlListButton(Sender).ControlList.ItemIndex;
end;

procedure TControlListTest.OddItemsOff(Sender: TObject; AIndex: Integer; var AEnabled: Boolean);
begin
  AEnabled := not Odd(AIndex);
end;

procedure TControlListTest.HideOnOdd(Sender: TObject; AIndex: Integer; AControl: TControl;
  var AVisible: Boolean);
begin
  if Odd(AIndex) then AVisible := False;
end;

procedure TControlListTest.DisableOnOdd(Sender: TObject; AIndex: Integer; AControl: TControl;
  var AEnabled: Boolean);
begin
  if Odd(AIndex) then AEnabled := False;
  FLog.Add(Format('%d:%s', [AIndex, BoolToStr(AControl.Enabled, 'on', 'off')]));
end;

procedure TControlListTest.CaptionPerRow(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
var
  c: TControl;
  i: Integer;
begin
  for i := 0 to TTyCustomControlList(Sender).ItemControls.ControlCount - 1 do
  begin
    c := TTyCustomControlList(Sender).ItemControls.Controls[i];
    if c is TTyLabel then
      TTyLabel(c).Caption := StringOfChar('W', 4 + Index * 6);
  end;
end;

procedure TControlListTest.ItemHint(Sender: TObject; AIndex: Integer; var AHint: string);
begin
  AHint := Format('item %d (%s)', [AIndex, AHint]);
end;

function RedAt(ABmp: TBitmap; X, Y: Integer): Boolean;
var
  c: TColor;
begin
  c := ColorToRGB(ABmp.Canvas.Pixels[X, Y]);
  Result := (Red(c) > 200) and (Green(c) < 60) and (Blue(c) < 60);
end;

function SameRGB(A, B: TColor; ATol: Integer = 6): Boolean;
begin
  A := ColorToRGB(A);
  B := ColorToRGB(B);
  Result := (Abs(Red(A) - Red(B)) <= ATol) and (Abs(Green(A) - Green(B)) <= ATol) and
    (Abs(Blue(A) - Blue(B)) <= ATol);
end;

{ Red when a declared default stops being the constructor's value. }
procedure TControlListTest.TestDefaults;
var
  L: TCLProbe;
begin
  L := NewList;
  AssertEquals('ItemHeight', 70, L.ItemHeight);
  AssertEquals('ItemWidth', 0, L.ItemWidth);
  AssertEquals('ItemCount', 0, L.ItemCount);
  AssertEquals('ItemIndex', -1, L.ItemIndex);
  AssertTrue('ColumnLayout', L.ColumnLayout = cltSingle);
  AssertFalse('MultiSelect', L.MultiSelect);
  AssertTrue('MarkDisabledItem', L.MarkDisabledItem);
  AssertTrue('TabStop', L.TabStop);
  AssertTrue('labels take the item ink', L.ItemSelectionOptions.UseFontColorForLabels);
  AssertTrue('HotColor', L.ItemSelectionOptions.HotColor = clDefault);
  AssertEquals('SelectedColorAlpha', 255, L.ItemSelectionOptions.SelectedColorAlpha);
  AssertTrue('ItemColor', L.ItemColor = clDefault);
  AssertEquals('no hot item', -1, L.HotItemIndex);
  AssertTrue('the row cache is on', L.RowCache);
end;

{ Red when a row is placed by (index + 1) or the content origin ignores the padding. }
procedure TControlListTest.TestSingleColumnGeometry;
var
  L: TCLProbe;
  r0, r1, r9: TRect;
begin
  L := NewList(300, 200);
  L.ItemHeight := 40;
  L.ItemCount := 10;
  r0 := L.ItemRect(0);
  r1 := L.ItemRect(1);
  r9 := L.ItemRect(9);
  AssertEquals('one item tall', 40, r0.Bottom - r0.Top);
  AssertEquals('the next item right below', r0.Bottom, r1.Top);
  AssertEquals('the tenth', r0.Top + 9 * 40, r9.Top);
  AssertTrue('inside the padding', r0.Top >= 0);
  AssertTrue('as wide as the list (less padding and the bar)',
    (r0.Right - r0.Left > 250) and (r0.Right <= 300));
  AssertEquals('out of range is empty', 0, L.ItemRect(10).Right - L.ItemRect(10).Left);
end;

{ Red when a margin is not part of the cell (items touch) or is counted twice. }
procedure TControlListTest.TestMarginsSeparateTheItems;
var
  L: TCLProbe;
  r0, r1: TRect;
  plain: Integer;
begin
  L := NewList(300, 400);
  L.ItemHeight := 40;
  L.ItemCount := 10;
  plain := L.ItemRect(0).Right - L.ItemRect(0).Left;
  L.ItemMargins.Left := 6;
  L.ItemMargins.Top := 3;
  L.ItemMargins.Right := 4;
  L.ItemMargins.Bottom := 5;
  r0 := L.ItemRect(0);
  r1 := L.ItemRect(1);
  AssertEquals('item height without its margins', 40, r0.Bottom - r0.Top);
  AssertEquals('the gap is bottom + top', 5 + 3, r1.Top - r0.Bottom);
  AssertEquals('the full width less left and right', plain - 10, r0.Right - r0.Left);
end;

{ Red when the hit test drifts from the painted rectangle, or a margin answers an item. }
procedure TControlListTest.TestItemAtPosIsTheInverseOfItemRect;
var
  L: TCLProbe;
  i: Integer;
  p: TPoint;
  r: TRect;
begin
  L := NewList(400, 300);
  L.ItemWidth := 90;
  L.ItemHeight := 50;
  L.ColumnLayout := cltMultiTopToBottom;
  L.ItemMargins.Bottom := 6;
  L.ItemCount := 40;
  for i := 0 to 11 do
  begin
    p := L.ItemCentre(i);
    AssertEquals('centre of ' + IntToStr(i), i, L.ItemAtPos(p.X, p.Y));
  end;
  r := L.ItemRect(0);
  AssertEquals('the bottom margin is no item', -1, L.ItemAtPos(r.Left + 5, r.Bottom + 2));
  AssertEquals('outside the list', -1, L.ItemAtPos(-5, 5));
end;

{ Red when cltMultiTopToBottom does not fill a row before the next (or counts columns wrongly). }
procedure TControlListTest.TestMultiTopToBottomFillsRows;
var
  L: TCLProbe;
  r0, r1, rc: TRect;
  cols: Integer;
begin
  L := NewList(400, 300);
  L.ItemWidth := 90;
  L.ItemHeight := 50;
  L.ColumnLayout := cltMultiTopToBottom;
  L.ItemCount := 100;
  r0 := L.ItemRect(0);
  r1 := L.ItemRect(1);
  AssertEquals('item 1 beside item 0', r0.Top, r1.Top);
  AssertEquals('one item width on', r0.Left + 90, r1.Left);
  cols := 1;
  while L.ItemRect(cols).Top = r0.Top do Inc(cols);
  AssertTrue('several columns in 400 px of 90', (cols >= 3) and (cols <= 4));
  rc := L.ItemRect(cols);
  AssertEquals('the next row starts at the left', r0.Left, rc.Left);
  AssertEquals('one row down', r0.Top + 50, rc.Top);
end;

{ Red when cltMultiLeftToRight fills rows instead of columns, or scrolls vertically. }
procedure TControlListTest.TestMultiLeftToRightFillsColumnsAndScrollsSideways;
var
  L: TCLProbe;
  r0, r1: TRect;
  rows: Integer;
begin
  L := NewList(400, 220);
  L.ItemWidth := 90;
  L.ItemHeight := 50;
  L.ColumnLayout := cltMultiLeftToRight;
  L.ItemCount := 100;
  r0 := L.ItemRect(0);
  r1 := L.ItemRect(1);
  AssertEquals('item 1 below item 0', r0.Left, r1.Left);
  AssertEquals('one item down', r0.Top + 50, r1.Top);
  rows := 1;
  while L.ItemRect(rows).Left = r0.Left do Inc(rows);
  AssertTrue('several rows in 220 px of 50', (rows >= 3) and (rows <= 4));
  AssertEquals('the next column', r0.Left + 90, L.ItemRect(rows).Left);
  L.ScrollPos := 90;
  AssertEquals('scrolled one column sideways', r0.Left, L.ItemRect(rows).Left);
  AssertEquals('...not down', r0.Top, L.ItemRect(rows).Top);
end;

{ Red when a column layout is honoured with no ItemWidth (VCL: it is then one column). }
procedure TControlListTest.TestNoItemWidthMeansOneColumn;
var
  L: TCLProbe;
begin
  L := NewList(400, 300);
  L.ItemHeight := 50;
  L.ColumnLayout := cltMultiTopToBottom;
  L.ItemCount := 10;
  AssertEquals('item 1 is under item 0', L.ItemRect(0).Bottom, L.ItemRect(1).Top);
end;

{ Red when the scroll range ignores the count, the clamp, or overflows for a big list. }
procedure TControlListTest.TestScrollRangeOfAHundredThousandItems;
var
  L: TCLProbe;
  r: TRect;
begin
  L := NewList(300, 210);
  L.ItemHeight := 70;
  L.ItemCount := 100000;
  L.ScrollPos := High(Integer);
  AssertTrue('scrolled to the end', L.ScrollPos > 6900000);
  r := L.ItemRect(99999);
  AssertTrue('the last item is at the bottom of the view', (r.Bottom > 150) and (r.Bottom <= 210));
  L.ScrollPos := -50;
  AssertEquals('not before the start', 0, L.ScrollPos);
end;

{ Red when ItemIndex does not scroll its item into view, or OnChange fires on no change. }
procedure TControlListTest.TestItemIndexScrollsIntoViewAndFiresOnChange;
var
  L: TCLProbe;
  r: TRect;
begin
  L := NewList(300, 200);
  L.ItemHeight := 40;
  L.ItemCount := 1000;
  L.OnChange := @NoteChange;
  L.ItemIndex := 500;
  r := L.ItemRect(500);
  AssertTrue('in view', (r.Top >= 0) and (r.Bottom <= 200));
  AssertEquals('one change', 'change 500', Trim(FLog.Text));
  L.ItemIndex := 500;
  AssertEquals('the same index is no change', 1, FLog.Count);
  L.ItemIndex := 5000;
  AssertEquals('clamped to the last', 999, L.ItemIndex);
end;

{ Red when a smaller count leaves ItemIndex past the end or keeps stale selection bits. }
procedure TControlListTest.TestItemCountClampsItemIndexAndClearsSelection;
var
  L: TCLProbe;
begin
  L := NewList;
  L.MultiSelect := True;
  L.ItemCount := 50;
  L.SelectAll;
  L.ItemIndex := 40;
  L.ItemCount := 20;
  AssertEquals('clamped', 19, L.ItemIndex);
  AssertEquals('the selection is cleared; the clamped current item is selected', 1,
    L.SelectedCount);
  AssertTrue('19', L.Selected[19]);
  L.ItemCount := 0;
  AssertEquals('none', -1, L.ItemIndex);
end;

{ Red when an arrow, Home/End or a page key moves by the wrong amount. }
procedure TControlListTest.TestKeyboardInOneColumn;
var
  L: TCLProbe;
begin
  L := NewList(300, 200);   // 200 high, 40 per item: four whole items a page
  L.ItemHeight := 40;
  L.ItemCount := 100;
  L.Key(VK_DOWN);
  AssertEquals('the first key lands on the first item', 0, L.ItemIndex);
  L.Key(VK_DOWN);
  AssertEquals('down', 1, L.ItemIndex);
  L.Key(VK_UP);
  AssertEquals('up', 0, L.ItemIndex);
  L.Key(VK_NEXT);
  AssertTrue('a page down', (L.ItemIndex >= 3) and (L.ItemIndex <= 5));
  L.Key(VK_END);
  AssertEquals('end', 99, L.ItemIndex);
  L.Key(VK_PRIOR);
  AssertTrue('a page up', (L.ItemIndex >= 94) and (L.ItemIndex <= 96));
  L.Key(VK_HOME);
  AssertEquals('home', 0, L.ItemIndex);
  L.Key(VK_RIGHT);
  AssertEquals('right does nothing in one column', 0, L.ItemIndex);
end;

{ Red when up/down in a grid move by one item instead of one row (or left/right by a row). }
procedure TControlListTest.TestKeyboardInAGrid;
var
  L: TCLProbe;
  cols: Integer;
begin
  L := NewList(400, 300);
  L.ItemWidth := 90;
  L.ItemHeight := 50;
  L.ColumnLayout := cltMultiTopToBottom;
  L.ItemCount := 100;
  cols := 1;
  while L.ItemRect(cols).Top = L.ItemRect(0).Top do Inc(cols);
  L.ItemIndex := 0;
  L.Key(VK_RIGHT);
  AssertEquals('right', 1, L.ItemIndex);
  L.Key(VK_DOWN);
  AssertEquals('down a row', 1 + cols, L.ItemIndex);
  L.Key(VK_LEFT);
  AssertEquals('left', cols, L.ItemIndex);
  L.Key(VK_UP);
  AssertEquals('up a row', 0, L.ItemIndex);
end;

{ Red when the keyboard lands on an item OnEnableItem turned off. }
procedure TControlListTest.TestKeyboardSkipsDisabledItems;
var
  L: TCLProbe;
begin
  L := NewList;
  L.ItemHeight := 30;
  L.ItemCount := 10;
  L.OnEnableItem := @OddItemsOff;
  L.ItemIndex := 0;
  L.Key(VK_DOWN);
  AssertEquals('item 1 is off: on to 2', 2, L.ItemIndex);
  L.Key(VK_UP);
  AssertEquals('back over 1 to 0', 0, L.ItemIndex);
  L.Key(VK_END);
  AssertEquals('9 is off: the last one on', 8, L.ItemIndex);
end;

{ Red when a click does not select, does not report, or reports before ItemIndex moved. }
procedure TControlListTest.TestClickSelectsAndReportsTheItem;
var
  L: TCLProbe;
  p: TPoint;
begin
  L := NewList;
  L.ItemHeight := 40;
  L.ItemCount := 10;
  L.OnChange := @NoteChange;
  L.OnItemClick := @NoteItemClick;
  p := L.ItemCentre(2);
  L.ClickAt(p.X, p.Y);
  AssertEquals('selected', 2, L.ItemIndex);
  AssertEquals('change then item click', 'change 2|item 2',
    StringReplace(Trim(FLog.Text), LineEnding, '|', [rfReplaceAll]));
  FLog.Clear;
  L.ClickAt(p.X, p.Y);
  AssertEquals('a click on the current item: an item click, no change', 'item 2', Trim(FLog.Text));
  AssertTrue('selected', L.Selected[2]);
  AssertFalse('only it', L.Selected[1]);
end;

{ Red when Ctrl does not toggle or Shift does not take the range from the anchor. }
procedure TControlListTest.TestMultiSelectCtrlAndShift;
var
  L: TCLProbe;
  p: TPoint;
  i: Integer;
begin
  L := NewList(300, 400);
  L.ItemHeight := 30;
  L.ItemCount := 20;
  L.MultiSelect := True;
  p := L.ItemCentre(2);
  L.ClickAt(p.X, p.Y);
  p := L.ItemCentre(5);
  L.ClickAt(p.X, p.Y, [ssCtrl]);
  AssertEquals('two', 2, L.SelectedCount);
  AssertTrue('2', L.Selected[2]);
  AssertTrue('5', L.Selected[5]);
  AssertEquals('the current one', 5, L.ItemIndex);
  L.ClickAt(p.X, p.Y, [ssCtrl]);
  AssertFalse('Ctrl again takes it out', L.Selected[5]);
  AssertEquals('it stays current', 5, L.ItemIndex);
  p := L.ItemCentre(8);
  L.ClickAt(p.X, p.Y, [ssShift]);
  { The anchor is the last Ctrl click, 5: Shift selects 5..8 alone. }
  for i := 0 to 19 do
    AssertEquals('range ' + IntToStr(i), (i >= 5) and (i <= 8), L.Selected[i]);
  p := L.ItemCentre(1);
  L.ClickAt(p.X, p.Y);
  AssertEquals('a plain click leaves one', 1, L.SelectedCount);
end;

{ Red when Shift+arrow does not grow the range from where it started. }
procedure TControlListTest.TestShiftArrowExtendsFromTheAnchor;
var
  L: TCLProbe;
begin
  L := NewList(300, 400);
  L.ItemHeight := 30;
  L.ItemCount := 20;
  L.MultiSelect := True;
  L.ItemIndex := 3;
  L.Key(VK_DOWN, [ssShift]);
  L.Key(VK_DOWN, [ssShift]);
  AssertEquals('3..5', 3, L.SelectedCount);
  AssertTrue('3', L.Selected[3]);
  AssertTrue('5', L.Selected[5]);
  L.Key(VK_UP, [ssShift]);
  AssertEquals('back to 3..4', 2, L.SelectedCount);
  L.Key(VK_DOWN);
  AssertEquals('a plain arrow: one', 1, L.SelectedCount);
  AssertTrue('5', L.Selected[5]);
end;

{ Red when SelectAll counts bits past the last item, or Ctrl+A is ignored. }
procedure TControlListTest.TestSelectAllAndClearOnAHundredThousand;
var
  L: TCLProbe;
begin
  L := NewList;
  L.ItemCount := 100001;
  L.MultiSelect := True;
  L.Key(VK_A, [ssCtrl]);
  AssertEquals('all', 100001, L.SelectedCount);
  AssertTrue('the last', L.Selected[100000]);
  L.ClearSelection;
  AssertEquals('none', 0, L.SelectedCount);
  AssertEquals('no current item', -1, L.ItemIndex);
  L.MultiSelect := False;
  L.SelectAll;
  AssertEquals('single select: nothing', 0, L.SelectedCount);
end;

{ Red when a wheel notch does not scroll exactly one item (or pixels when smooth). }
procedure TControlListTest.TestWheelScrollsOneItemOrPixels;
var
  L: TCLProbe;
begin
  L := NewList(300, 200);
  L.ItemHeight := 40;
  L.ItemCount := 100;
  L.Wheel(-120);
  AssertEquals('one item', 40, L.ScrollPos);
  L.Wheel(120);
  AssertEquals('back', 0, L.ScrollPos);
  L.SmoothMouseWheelScrolling := True;
  L.Wheel(-120);
  AssertTrue('pixels, not an item', (L.ScrollPos > 0) and (L.ScrollPos <> 40));
end;

{ Red when the hot item does not follow the pointer or is not cleared on leave. }
procedure TControlListTest.TestHotItemFollowsThePointer;
var
  L: TCLProbe;
  p: TPoint;
begin
  L := NewList;
  L.ItemHeight := 40;
  L.ItemCount := 10;
  p := L.ItemCentre(3);
  L.Move(p.X, p.Y);
  AssertEquals('hot', 3, L.HotItemIndex);
  L.Wheel(-120);
  AssertEquals('scrolled under a still pointer', 4, L.HotItemIndex);
  L.Leave;
  AssertEquals('gone', -1, L.HotItemIndex);
end;

{ Red when a state is missing from what the row is drawn with. }
procedure TControlListTest.TestItemStates;
var
  L: TCLProbe;
  p: TPoint;
begin
  L := NewList;
  L.ItemHeight := 40;
  L.ItemCount := 10;
  L.OnEnableItem := @OddItemsOff;
  L.ItemIndex := 2;
  AssertTrue('selected', odSelected in L.GetItemState(2));
  AssertFalse('not focused', odFocused in L.GetItemState(2));
  AssertTrue('off', L.GetItemState(3) = [odDisabled]);
  p := L.ItemCentre(4);
  L.Move(p.X, p.Y);
  AssertTrue('hot', odHotLight in L.GetItemState(4));
  AssertTrue('nothing', L.GetItemState(6) = []);
end;

{ Red when OnBeforeDrawItem runs for items out of view, or ARect is not the item's own. }
procedure TControlListTest.TestBeforeDrawItemOnlyForVisibleItems;
var
  L: TCLProbe;
  bmp: TBitmap;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 1000;
  L.OnBeforeDrawItem := @NoteBefore;
  L.ScrollPos := 50 * 100;
  bmp := Shot(L);
  bmp.Free;
  AssertTrue('a screenful, not a thousand', (FDrawn.Count >= 4) and (FDrawn.Count <= 6));
  AssertTrue('starting at 100: ' + FDrawn[0], Pos('100:', FDrawn[0]) = 1);
  AssertEquals('in the item''s own coordinates', '100:0,0,' +
    IntToStr(L.ItemRect(100).Right - L.ItemRect(100).Left) + ',50', FDrawn[0]);
end;

{ Red when the cache is not used (every row repainted) or is keyed so a scroll misses. }
procedure TControlListTest.TestRowCacheScrollRendersOnlyNewRows;
var
  L: TCLProbe;
  n0, n1, n2: Int64;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 100000;
  Shot(L).Free;
  n0 := L.RenderedItemCount;
  AssertTrue('the first paint renders a screenful', (n0 >= 4) and (n0 <= 6));
  Shot(L).Free;
  AssertEquals('nothing changed: nothing rendered', n0, L.RenderedItemCount);
  L.ScrollPos := 50;
  Shot(L).Free;
  n1 := L.RenderedItemCount;
  AssertEquals('one item in: one rendered', n0 + 1, n1);
  L.ScrollPos := 75;
  Shot(L).Free;
  n2 := L.RenderedItemCount;
  AssertTrue('half an item: at most one', n2 - n1 <= 1);
  L.RowCache := False;
  Shot(L).Free;
  AssertTrue('without the cache every row again', L.RenderedItemCount - n2 >= 4);
end;

{ Red when a hover repaints every row (or none: the hot look would stay stale). }
procedure TControlListTest.TestRowCacheHoverRendersTwoRows;
var
  L: TCLProbe;
  n0: Int64;
  p: TPoint;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 100;
  p := L.ItemCentre(1);
  L.Move(p.X, p.Y);
  Shot(L).Free;
  n0 := L.RenderedItemCount;
  p := L.ItemCentre(2);
  L.Move(p.X, p.Y);
  Shot(L).Free;
  AssertEquals('the item it left and the one it entered', n0 + 2, L.RenderedItemCount);
end;

{ Red when Invalidate keeps stale rows or UpdateItem drops more (or less) than its own. }
procedure TControlListTest.TestInvalidateAndUpdateItemDropTheirRows;
var
  L: TCLProbe;
  n0: Int64;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 100;
  Shot(L).Free;
  n0 := L.RenderedItemCount;
  L.UpdateItem(1);
  Shot(L).Free;
  AssertEquals('one row again', n0 + 1, L.RenderedItemCount);
  n0 := L.RenderedItemCount;
  L.Invalidate;
  Shot(L).Free;
  AssertTrue('every row again', L.RenderedItemCount - n0 >= 4);
end;

{ Red when the template's controls are not painted into each row (or at the template's place
  instead of the row's). }
procedure TControlListTest.TestTemplateControlPaintedInEveryRow;
var
  L: TCLProbe;
  bmp: TBitmap;
  r0, r2: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  FShape := TShape.Create(FForm);
  FShape.Brush.Color := clRed;
  FShape.Pen.Color := clRed;
  FShape.SetBounds(10, 10, 20, 20);
  L.AddControlToItem(FShape);
  AssertTrue('in the template', FShape.Parent = L.ItemControls);
  AssertFalse('not on the list', FShape.Parent = L);
  bmp := Shot(L);
  try
    r0 := L.ItemRect(0);
    r2 := L.ItemRect(2);
    AssertTrue('row 0', RedAt(bmp, r0.Left + 20, r0.Top + 20));
    AssertTrue('row 2', RedAt(bmp, r2.Left + 20, r2.Top + 20));
    AssertFalse('not between', RedAt(bmp, r0.Left + 20, r0.Top + 40));
    AssertFalse('not right of it', RedAt(bmp, r0.Left + 40, r0.Top + 20));
  finally
    bmp.Free;
  end;
end;

{ Red when OnShowControl is ignored when painting or when hit-testing. }
procedure TControlListTest.TestOnShowControlHidesPerItem;
var
  L: TCLProbe;
  bmp: TBitmap;
  r0, r1: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  FShape := TShape.Create(FForm);
  FShape.Brush.Color := clRed;
  FShape.Pen.Color := clRed;
  FShape.SetBounds(10, 10, 20, 20);
  L.AddControlToItem(FShape);
  L.OnShowControl := @HideOnOdd;
  bmp := Shot(L);
  try
    r0 := L.ItemRect(0);
    r1 := L.ItemRect(1);
    AssertTrue('shown in 0', RedAt(bmp, r0.Left + 20, r0.Top + 20));
    AssertFalse('hidden in 1', RedAt(bmp, r1.Left + 20, r1.Top + 20));
  finally
    bmp.Free;
  end;
  AssertTrue('the template keeps its own Visible', FShape.Visible);
  AssertTrue('hit in 0', L.ItemControlAtPos(0, r0.Left + 20, r0.Top + 20) = FShape);
  AssertNull('nothing to hit in 1', L.ItemControlAtPos(1, r1.Left + 20, r1.Top + 20));
end;

{ Red when the control is not disabled while an item asks it, or stays disabled after. }
procedure TControlListTest.TestOnEnableControlIsPerItemAndRestored;
var
  L: TCLProbe;
  lbl: TTyLabel;
begin
  L := NewList(300, 150);
  L.ItemHeight := 50;
  L.ItemCount := 3;
  lbl := TTyLabel.Create(FForm);
  lbl.Caption := 'x';
  lbl.SetBounds(5, 5, 40, 20);
  L.AddControlToItem(lbl);
  L.OnEnableControl := @DisableOnOdd;
  Shot(L).Free;
  AssertTrue('asked for every item painted', FLog.Count >= 3);
  AssertTrue('enabled again after the paint', lbl.Enabled);
  AssertNull('a disabled control takes no click in that item',
    L.ItemControlAtPos(1, L.ItemRect(1).Left + 10, L.ItemRect(1).Top + 10));
  AssertTrue('but in the next', L.ItemControlAtPos(2, L.ItemRect(2).Left + 10,
    L.ItemRect(2).Top + 10) = lbl);
end;

{ Red when the selected item is not filled with the theme's selection, or a label keeps its
  resting ink on it. }
procedure TControlListTest.TestSelectedItemIsFilledAndLabelTakesItsInk;
var
  L: TCLProbe;
  bmp: TBitmap;
  r0, r1: TRect;
  sel, rest: TColor;
  lbl: TTyLabel;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 5;
  lbl := TTyLabel.Create(FForm);
  lbl.Controller := FCtl;
  lbl.Caption := 'abc';
  lbl.SetBounds(60, 10, 80, 30);
  L.AddControlToItem(lbl);
  L.ItemIndex := 1;
  AssertTrue('the label was not set by anyone', lbl.Font.Color = clDefault);
  bmp := Shot(L);
  try
    r0 := L.ItemRect(0);
    r1 := L.ItemRect(1);
    rest := bmp.Canvas.Pixels[r0.Left + 30, r0.Top + 40];
    sel := bmp.Canvas.Pixels[r1.Left + 30, r1.Top + 40];
    AssertFalse('the selected item has its own fill', SameRGB(rest, sel, 30));
    { The default theme's selection is the accent, a blue. }
    AssertTrue('the accent', Blue(ColorToRGB(sel)) > Red(ColorToRGB(sel)) + 60);
  finally
    bmp.Free;
  end;
  AssertTrue('the label''s own colour is back', lbl.Font.Color = clDefault);
end;

{ Red when a SelectionOptions colour is not written to / read from its token, or not drawn. }
procedure TControlListTest.TestSelectionColorsAreTokenViews;
var
  L: TCLProbe;
  bmp: TBitmap;
  r: TRect;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 5;
  L.ItemSelectionOptions.SelectedColor := clRed;
  AssertTrue('in the override', Pos('--controllist-selected-color: #FF0000', L.StyleOverride) > 0);
  AssertTrue('read back', L.ItemSelectionOptions.SelectedColor = clRed);
  L.ItemIndex := 2;
  bmp := Shot(L);
  try
    r := L.ItemRect(2);
    AssertTrue('drawn red', RedAt(bmp, r.Left + 5, r.Top + 25));
  finally
    bmp.Free;
  end;
  L.ItemSelectionOptions.SelectedColorAlpha := 128;
  AssertEquals('alpha read back', 128, L.ItemSelectionOptions.SelectedColorAlpha);
  bmp := Shot(L);
  try
    r := L.ItemRect(2);
    AssertFalse('faded: no longer full red', RedAt(bmp, r.Left + 5, r.Top + 25) and
      (Green(ColorToRGB(bmp.Canvas.Pixels[r.Left + 5, r.Top + 25])) < 20));
  finally
    bmp.Free;
  end;
  L.ItemSelectionOptions.SelectedColor := clDefault;
  L.ItemSelectionOptions.SelectedColorAlpha := 255;
  AssertEquals('taken out again', '', Trim(L.StyleOverride));
  L.ItemSelectionOptions.HotFontColor := clLime;
  AssertTrue('ink token', Pos('--controllist-hot-ink: #00FF00', L.StyleOverride) > 0);
end;

{ Red when ItemColor is not the at-rest fill. }
procedure TControlListTest.TestItemColorIsATokenView;
var
  L: TCLProbe;
  bmp: TBitmap;
  r: TRect;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 5;
  L.ItemColor := clRed;
  AssertTrue('in the override', Pos('--controllist-item-color: #FF0000', L.StyleOverride) > 0);
  bmp := Shot(L);
  try
    r := L.ItemRect(3);
    AssertTrue('an item at rest is red', RedAt(bmp, r.Left + 5, r.Top + 25));
  finally
    bmp.Free;
  end;
  L.ItemColor := clDefault;
  AssertEquals('out', '', Trim(L.StyleOverride));
end;

{ Red when MarkDisabledItem has no effect (a turned-off item looks like the others). }
procedure TControlListTest.TestDisabledItemIsFaded;
var
  L: TCLProbe;
  bmp: TBitmap;
  r0, r1: TRect;
  on0, off1: TColor;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 5;
  FShape := TShape.Create(FForm);
  FShape.Brush.Color := clRed;
  FShape.Pen.Color := clRed;
  FShape.SetBounds(10, 10, 20, 20);
  L.AddControlToItem(FShape);
  L.OnEnableItem := @OddItemsOff;
  bmp := Shot(L);
  try
    r0 := L.ItemRect(0);
    r1 := L.ItemRect(1);
    on0 := bmp.Canvas.Pixels[r0.Left + 20, r0.Top + 20];
    off1 := bmp.Canvas.Pixels[r1.Left + 20, r1.Top + 20];
    AssertTrue('on: red', RedAt(bmp, r0.Left + 20, r0.Top + 20));
    AssertFalse('off: faded', SameRGB(on0, off1, 20));
  finally
    bmp.Free;
  end;
  L.MarkDisabledItem := False;
  bmp := Shot(L);
  try
    AssertTrue('not marked: red', RedAt(bmp, r1.Left + 20, r1.Top + 20));
  finally
    bmp.Free;
  end;
end;

{ Red when the button's OnClick does not run, runs twice, or runs before ItemIndex is its row. }
procedure TControlListTest.TestButtonClickReportsItsRow;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  b := TTyControlListButton.Create(FForm);
  b.Caption := 'Go';
  b.SetBounds(200, 10, 60, 30);
  b.OnClick := @NoteButtonClick;
  L.AddControlToItem(b);
  AssertTrue('the button knows its list', b.ControlList = L);
  r := L.ItemRect(3);
  L.OnItemClick := @NoteItemClick;
  L.ClickAt(r.Left + 230, r.Top + 25);
  AssertEquals('one click', 1, FClicks);
  AssertEquals('in row 3', 3, FClickIndex);
  AssertEquals('the row was selected first', 'item 3', Trim(FLog.Text));
  r := L.ItemRect(5);
  L.ClickAt(r.Left + 230, r.Top + 25);
  AssertEquals('and row 5', 5, FClickIndex);
  L.ClickAt(r.Left + 20, r.Top + 25);
  AssertEquals('beside the button: no button click', 2, FClicks);
end;

{ Red when a release away from the pressed control (or on another row) still clicks it. }
procedure TControlListTest.TestReleaseElsewhereClicksNothing;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r3, r4: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  b := TTyControlListButton.Create(FForm);
  b.SetBounds(200, 10, 60, 30);
  b.OnClick := @NoteButtonClick;
  L.AddControlToItem(b);
  r3 := L.ItemRect(3);
  r4 := L.ItemRect(4);
  L.Down(r3.Left + 230, r3.Top + 25);
  L.Up(r4.Left + 230, r4.Top + 25);
  AssertEquals('the same button of another row is not the pressed one', 0, FClicks);
  L.Down(r3.Left + 230, r3.Top + 25);
  L.Up(r3.Left + 100, r3.Top + 25);
  AssertEquals('released beside it', 0, FClicks);
end;

procedure TControlListTest.TestLeaveRestoresListCursor;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r: TRect;
begin
  L := NewList;
  L.ItemCount := 3;
  L.Cursor := crCross;
  b := TTyControlListButton.Create(FForm);
  b.Cursor := crHandPoint;
  b.SetBounds(200, 10, 60, 30);
  L.AddControlToItem(b);
  r := L.ItemRect(0);
  L.Move(r.Left + 230, r.Top + 25);
  AssertEquals('button cursor', crHandPoint, L.Cursor);
  L.Leave;
  AssertEquals('the list gets its own cursor back', crCross, L.Cursor);
end;

procedure TControlListTest.TestPressCancelledWhenRowChanges;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 4;
  b := TTyControlListButton.Create(FForm);
  b.SetBounds(200, 10, 60, 30);
  b.OnClick := @NoteButtonClick;
  L.AddControlToItem(b);
  r := L.ItemRect(1);
  L.Down(r.Left + 230, r.Top + 25);
  L.ItemIndex := 2;
  L.Up(r.Left + 230, r.Top + 25);
  AssertEquals('no command on the wrong record', 0, FClicks);
  AssertEquals('the application selected row 2', 2, L.ItemIndex);
end;

procedure TControlListTest.TestReleaseRechecksRowEnabled;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 4;
  b := TTyControlListButton.Create(FForm);
  b.SetBounds(200, 10, 60, 30);
  b.OnClick := @NoteButtonClick;
  L.AddControlToItem(b);
  r := L.ItemRect(1);
  L.Down(r.Left + 230, r.Top + 25);
  L.OnEnableItem := @OddItemsOff;
  L.Up(r.Left + 230, r.Top + 25);
  AssertEquals('the record was disabled during the press', 0, FClicks);
end;

{ Red when a turned-off item can be selected or its controls clicked. }
procedure TControlListTest.TestADisabledItemTakesNoClick;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  L.OnEnableItem := @OddItemsOff;
  b := TTyControlListButton.Create(FForm);
  b.SetBounds(200, 10, 60, 30);
  b.OnClick := @NoteButtonClick;
  L.AddControlToItem(b);
  r := L.ItemRect(1);
  L.ClickAt(r.Left + 230, r.Top + 25);
  AssertEquals('no click', 0, FClicks);
  AssertEquals('not selected', -1, L.ItemIndex);
end;

{ Red when a double click is not reported, or is reported over a button. }
procedure TControlListTest.TestDoubleClickOnAnItem;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r: TRect;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  b := TTyControlListButton.Create(FForm);
  b.SetBounds(200, 10, 60, 30);
  L.AddControlToItem(b);
  L.OnItemDblClick := @NoteDblClick;
  r := L.ItemRect(2);
  L.ClickAt(r.Left + 20, r.Top + 25);
  L.ClickAt(r.Left + 20, r.Top + 25, [ssDouble]);
  AssertEquals('one', 'dbl 2', Trim(FLog.Text));
  L.ClickAt(r.Left + 230, r.Top + 25, [ssDouble]);
  AssertEquals('not over the button', 1, FLog.Count);
end;

{ Red when the button is drawn hot in every row, or in none. }
procedure TControlListTest.TestButtonLooksHotOnlyInTheHotRow;
var
  L: TCLProbe;
  b: TTyControlListButton;
  bmp: TBitmap;
  r1, r2, r3: TRect;
  c1, c2, c3: TColor;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  b := TTyControlListButton.Create(FForm);
  b.Controller := FCtl;
  b.SetBounds(200, 10, 60, 30);
  L.AddControlToItem(b);
  r1 := L.ItemRect(1);
  r2 := L.ItemRect(2);
  r3 := L.ItemRect(3);
  L.Move(r2.Left + 230, r2.Top + 25);
  AssertEquals('hot row', 2, L.HotItemIndex);
  bmp := Shot(L);
  try
    { Sample the button face clear of its caption and border. }
    c1 := bmp.Canvas.Pixels[r1.Left + 205, r1.Top + 33];
    c2 := bmp.Canvas.Pixels[r2.Left + 205, r2.Top + 33];
    c3 := bmp.Canvas.Pixels[r3.Left + 205, r3.Top + 33];
    AssertTrue('the other rows alike', SameRGB(c1, c3, 2));
    AssertFalse('the hot row''s button is lit', SameRGB(c1, c2, 2));
  finally
    bmp.Free;
  end;
end;

{ Red when the hint does not name the item, or keeps one rectangle for every item. }
procedure TControlListTest.TestHintPerItemAndControl;
var
  L: TCLProbe;
  b: TTyControlListButton;
  r, hr: TRect;
  s: string;
begin
  L := NewList(300, 300);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  b := TTyControlListButton.Create(FForm);
  b.SetBounds(200, 10, 60, 30);
  b.Hint := 'open';
  L.AddControlToItem(b);
  L.OnGetItemHint := @ItemHint;
  r := L.ItemRect(4);
  s := L.Hint(r.Left + 20, r.Top + 25, hr);
  AssertEquals('the item', 'item 4 ()', s);
  AssertTrue('asked again off this item', EqualRect(hr, r));
  s := L.Hint(r.Left + 230, r.Top + 25, hr);
  AssertEquals('the button''s hint in that item', 'item 4 (open)', s);
  AssertEquals('the button''s rectangle', r.Left + 200, hr.Left);
end;

{ Red when the template is not sized to the item (an anchored control does not follow). }
procedure TControlListTest.TestTemplateFollowsTheItemWidth;
var
  L: TCLProbe;
  s: TShape;
  w1, w2: Integer;
begin
  L := NewList(300, 200);
  L.ItemHeight := 50;
  L.ItemCount := 10;
  s := TShape.Create(FForm);
  s.Align := alRight;
  s.Width := 30;
  L.AddControlToItem(s);
  Shot(L).Free;
  w1 := L.ItemControls.Width;
  AssertEquals('the template is one item wide', L.ItemRect(0).Right - L.ItemRect(0).Left, w1);
  AssertEquals('an alRight control at its right', w1, s.Left + s.Width);
  L.Width := 400;
  Shot(L).Free;
  w2 := L.ItemControls.Width;
  AssertEquals('wider by the list''s growth', w1 + 100, w2);
  AssertEquals('and the control followed', w2, s.Left + s.Width);
end;

{ Red when an auto-sized TTyLabel in the template keeps its first width (layout never runs). }
procedure TControlListTest.TestAutoSizedLabelFollowsItsCaption;
var
  L: TCLProbe;
  lbl: TTyLabel;
  w0: Integer;
begin
  L := NewList(400, 200);
  L.ItemHeight := 50;
  L.ItemCount := 3;
  lbl := TTyLabel.Create(FForm);
  lbl.AutoSize := True;
  lbl.Caption := 'W';
  L.AddControlToItem(lbl);
  w0 := lbl.Width;
  L.OnBeforeDrawItem := @CaptionPerRow;
  Shot(L).Free;   // the last row painted has the longest caption
  AssertTrue('the label grew with its caption', lbl.Width > w0 + 20);
end;

{ Red when a windowed control may be dropped on the list (or the template), or a graphic one
  may not. }
procedure TControlListTest.TestOnlyGraphicControlsAreAccepted;
var
  L: TCLProbe;
begin
  L := NewList;
  AssertTrue('a TTyLabel', L.Allowed(TTyLabel));
  AssertTrue('a TShape', L.Allowed(TShape));
  AssertTrue('the button made for it', L.Allowed(TTyControlListButton));
  AssertFalse('a windowed TTyButton', L.Allowed(TTyButton));
  AssertFalse('a TPanel', L.Allowed(TPanel));
  AssertFalse('the template refuses one too',
    TTyControlListTemplate(L.ItemControls).CheckChildClassAllowed(TPanel, False));
  AssertTrue('and takes a graphic one',
    TTyControlListTemplate(L.ItemControls).CheckChildClassAllowed(TTyLabel, False));
end;

{ Red when the designer's item area is not ItemWidth x ItemHeight at the top left, or the
  internal bars could be designed or written. }
procedure TControlListTest.TestDesignerItemAreaAndInternalBars;
var
  F: THostForm;
  L: TCLProbe;
  r: TRect;
  i: Integer;
begin
  L := NewList(300, 200);
  L.ItemHeight := 30;
  L.ItemCount := 100;
  for i := 0 to L.ControlCount - 1 do
    if L.Controls[i] is TTyScrollBar then
    begin
      AssertTrue('an internal bar is never designed',
        csNoDesignVisible in L.Controls[i].ControlStyle);
      AssertTrue('nor written (owned by the list)', L.Controls[i].Owner = L);
    end;
  F := THostForm.CreateNew(nil);
  try
    TComponentAccess(F).SetDesigning(True, True);
    L := TCLProbe.Create(F);
    L.Parent := F;
    L.SetBounds(0, 0, 300, 200);
    L.ItemHeight := 40;
    AssertTrue('designing', csDesigning in L.ComponentState);
    r := L.DesignArea;
    AssertEquals('item area left', 0, r.Left);
    AssertEquals('item area top', 0, r.Top);
    AssertEquals('as tall as an item', 40, r.Bottom);
    AssertEquals('as wide as the list', L.ClientWidth, r.Right);
    L.ItemWidth := 120;
    AssertEquals('as wide as an item', 120, L.DesignArea.Right);
    AssertTrue('in the designer the controls are the list''s own', L.ItemControls = L);
  finally
    F.Free;
  end;
end;

{ Red when a form read at run time leaves the item's controls on the list (GetChildParent), or
  a form written in the designer does not carry them as the list's children. }
procedure TControlListTest.TestFormFileRoundTripPutsControlsInTheItem;
var
  Src, Dst: THostForm;
  MS: TMemoryStream;
  lbl: TTyLabel;
  btn: TTyControlListButton;
  L2: TTyControlList;
  c: TComponent;
  i: Integer;
begin
  Src := THostForm.CreateNew(nil);
  Dst := THostForm.CreateNew(nil);
  MS := TMemoryStream.Create;
  try
    Src.Name := 'HostForm1';
    TComponentAccess(Src).SetDesigning(True, True);
    Src.CL := TTyControlList.Create(Src);
    Src.CL.Name := 'CL';
    Src.CL.Parent := Src;
    Src.CL.ItemHeight := 44;
    Src.CL.ItemCount := 12345;
    lbl := TTyLabel.Create(Src);
    lbl.Name := 'Lbl';
    lbl.Caption := 'hello';
    lbl.SetBounds(7, 9, 50, 20);
    lbl.Parent := Src.CL;
    btn := TTyControlListButton.Create(Src);
    btn.Name := 'Btn';
    btn.SetBounds(100, 5, 60, 30);
    btn.Parent := Src.CL;
    AssertTrue('designed on the list', lbl.Parent = Src.CL);
    MS.WriteComponent(Src);
    MS.Position := 0;
    MS.ReadComponent(Dst);
    c := Dst.FindComponent('CL');
    AssertNotNull('the list', c);
    L2 := c as TTyControlList;
    AssertEquals('ItemHeight', 44, L2.ItemHeight);
    AssertEquals('ItemCount', 12345, L2.ItemCount);
    c := Dst.FindComponent('Lbl');
    AssertNotNull('the label', c);
    AssertTrue('in the item, not on the list', TControl(c).Parent = L2.ItemControls);
    AssertFalse('not on the list', TControl(c).Parent = L2);
    AssertEquals('where it was designed', 7, TControl(c).Left);
    AssertEquals('caption', 'hello', TTyLabel(c).Caption);
    c := Dst.FindComponent('Btn');
    AssertTrue('the button in the item too', TControl(c).Parent = L2.ItemControls);
    AssertTrue('and knows its list', TTyControlListButton(c).ControlList = L2);
    for i := 0 to L2.ControlCount - 1 do
      AssertTrue('the list itself holds only its scroll bar',
        L2.Controls[i] is TTyScrollBar);
  finally
    MS.Free;
    Dst.Free;
    Src.Free;
  end;
end;

{ Red when AddControlToItem takes a windowed control or ignores a graphic one. }
procedure TControlListTest.TestAddControlToItem;
var
  L: TCLProbe;
  lbl: TTyLabel;
  btn: TTyButton;
begin
  L := NewList;
  lbl := TTyLabel.Create(FForm);
  L.AddControlToItem(lbl);
  AssertTrue('in', lbl.Parent = L.ItemControls);
  btn := TTyButton.Create(FForm);
  L.AddControlToItem(btn);
  AssertNull('a windowed control is left alone', btn.Parent);
  btn.Free;
end;

initialization
  RegisterClasses([TTyControlList, TTyControlListButton, TTyLabel]);
  RegisterTest(TControlListTest);
end.
