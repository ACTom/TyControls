unit test.buttongroup.vcl;
{$mode objfpc}{$H+}
{ #481: what TTyButtonGroup learned from VCL's TButtonGroup -- the Buttons collection and its
  Items view, images, hints, actions, command buttons, rows and columns, scrolling, dragging,
  the keyboard in rows, and owner draw. The default segmented bar is test.buttongroup's. }
interface
uses
  Classes, SysUtils, TypInfo, fpcunit, testregistry, Types, Forms, Controls, Graphics,
  LCLType, LMessages, ImgList, ActnList,
  tyControls.Base, tyControls.ButtonGroup, tyControls.Types, tyControls.Controller;
type
  TVclGroup = class(TTyButtonGroup)
  public
    procedure Down(X, Y: Integer);
    procedure MoveTo(X, Y: Integer; ALeft: Boolean = True);
    procedure Up(X, Y: Integer);
    procedure Key(AKey: Word);
    procedure Render(ACanvas: TCanvas; const ARect: TRect);
    procedure Preferred(out AW, AH: Integer);
    function MaxScroll: Integer;
    function Wheel(ADelta: Integer): Boolean;
    function BarVisible: Boolean;
  end;

  TButtonGroupVclTest = class(TTestCase)
  private
    FForm: TCustomForm;
    FCtl: TTyStyleController;
    FClicked: string;
    FReorder: string;
    FHot: string;
    FCalls: string;
    FExecuted: Integer;
    function NewGroup(AW, AH: Integer; const ACaptions: array of string): TVclGroup;
    procedure OnClicked(Sender: TObject; Index: Integer);
    procedure OnReorder(Sender: TObject; OldIndex, NewIndex: Integer);
    procedure OnHot(Sender: TObject; Index: Integer);
    procedure OnExec(Sender: TObject);
    procedure DrawLime(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure DrawDefault(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure BeforeRed(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure AfterLog(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TTyButtonDrawState);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestLayoutWrapsRows;
    procedure TestLayoutRowsShareTheHeight;
    procedure TestLayoutFullSizeIsOneColumn;
    procedure TestLayoutDefaultIsTheSegmentRow;
    procedure TestItemsIsTheCaptionsOfButtons;
    procedure TestItemsMoveCarriesTheButton;
    procedure TestCaptionsOnlyStillWriteItems;
    procedure TestOldFormFileLoads;
    procedure TestClickIsDownAndUpOnOneButton;
    procedure TestSpaceClicksTheCurrentChoice;
    procedure TestCommandButtonsKeepNoSelection;
    procedure TestDisabledButtonIsPassedOver;
    procedure TestActionRunsInsteadOfTheEvent;
    procedure TestDragReordersAndSelectionFollows;
    procedure TestNoDragWithoutTheOption;
    procedure TestEscapeCancelsADrag;
    procedure TestRowsHitTestByBothAxes;
    procedure TestUpAndDownStepARow;
    procedure TestHintIsTheButtons;
    procedure TestHotButtonEvent;
    procedure TestOverflowingRowsScroll;
    procedure TestImageWidensTheCell;
    procedure TestImageIsDrawn;
    procedure TestOnDrawButtonReplaces;
    procedure TestBeforeDrawIsUnderTheCaption;
    procedure TestDrawDefaultButtonPaintsTheDefault;
  end;

implementation

const
  cCss = 'TyButtonGroup { background: #FFFFFF; color: #000000; border-width: 0px; ' +
    'border-radius: 0px; padding: 0px 0px; font-size: 12px; } ' +
    'TyButtonGroup:selected { background: #0000FF; color: #FFFFFF; border-width: 0px; } ' +
    ':root { --buttongroup-gap: 0px; --accent: #FF00FF; }';

{ TVclGroup }

procedure TVclGroup.Down(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TVclGroup.MoveTo(X, Y: Integer; ALeft: Boolean);
begin
  if ALeft then MouseMove([ssLeft], X, Y) else MouseMove([], X, Y);
end;

procedure TVclGroup.Up(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TVclGroup.Key(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
end;

procedure TVclGroup.Render(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

procedure TVclGroup.Preferred(out AW, AH: Integer);
begin
  AW := 0;
  AH := 0;
  CalculatePreferredSize(AW, AH, True);
end;

function TVclGroup.MaxScroll: Integer;
begin
  Result := MaxScrollOffset;
end;

function TVclGroup.Wheel(ADelta: Integer): Boolean;
begin
  Result := DoMouseWheel([], ADelta, Point(1, 1));
end;

function TVclGroup.BarVisible: Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to ControlCount - 1 do
    if Controls[i].Visible then Exit(True);
end;

{ TButtonGroupVclTest }

procedure TButtonGroupVclTest.SetUp;
begin
  FForm := TCustomForm.CreateNew(nil);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cCss);
  FClicked := '';
  FReorder := '';
  FHot := '';
  FCalls := '';
  FExecuted := 0;
end;

procedure TButtonGroupVclTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

function TButtonGroupVclTest.NewGroup(AW, AH: Integer; const ACaptions: array of string): TVclGroup;
var
  i: Integer;
begin
  Result := TVclGroup.Create(FForm);
  Result.Controller := FCtl;
  Result.Parent := FForm;
  Result.SetBounds(0, 0, AW, AH);
  for i := 0 to High(ACaptions) do Result.Items.Add(ACaptions[i]);
  Result.OnButtonClicked := @OnClicked;
  Result.OnReorderButton := @OnReorder;
end;

procedure TButtonGroupVclTest.OnClicked(Sender: TObject; Index: Integer);
begin
  FClicked := FClicked + IntToStr(Index) + ';';
end;

procedure TButtonGroupVclTest.OnReorder(Sender: TObject; OldIndex, NewIndex: Integer);
begin
  FReorder := FReorder + Format('%d>%d;', [OldIndex, NewIndex]);
end;

procedure TButtonGroupVclTest.OnHot(Sender: TObject; Index: Integer);
begin
  FHot := FHot + IntToStr(Index) + ';';
end;

procedure TButtonGroupVclTest.OnExec(Sender: TObject);
begin
  Inc(FExecuted);
end;

procedure TButtonGroupVclTest.DrawLime(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FCalls := FCalls + 'D' + IntToStr(Index) + ';';
  ACanvas.Brush.Color := clLime;
  ACanvas.FillRect(ARect);
end;

procedure TButtonGroupVclTest.DrawDefault(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  (Sender as TTyCustomButtonGroup).DrawDefaultButton(ACanvas, Index, ARect, AState);
end;

procedure TButtonGroupVclTest.BeforeRed(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FCalls := FCalls + 'B' + IntToStr(Index) + ';';
  ACanvas.Brush.Color := clRed;
  ACanvas.FillRect(ARect);
end;

procedure TButtonGroupVclTest.AfterLog(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FCalls := FCalls + 'A' + IntToStr(Index) + ';';
end;

{ ---- layout ---- }

procedure TButtonGroupVclTest.TestLayoutWrapsRows;
var
  L: TTyRectArray;
begin
  // 100 px with 30 px buttons: three to a row, the fourth starts the second row.
  L := TyButtonGroupLayout(5, 100, 60, 30, 20, False);
  AssertEquals('five cells', 5, Length(L));
  AssertTrue('the third ends the first row', L[2] = Rect(60, 0, 90, 20));
  AssertTrue('the fourth starts the second row', L[3] = Rect(0, 20, 30, 40));
  AssertTrue('the fifth beside it', L[4] = Rect(30, 20, 60, 40));
  // narrower than a button: still one per row
  L := TyButtonGroupLayout(2, 10, 60, 30, 20, False);
  AssertTrue('one per row at the least', L[1] = Rect(0, 20, 30, 40));
end;

procedure TButtonGroupVclTest.TestLayoutRowsShareTheHeight;
var
  L: TTyRectArray;
begin
  // No ButtonHeight: two rows share 61 px, the last taking the remainder.
  L := TyButtonGroupLayout(4, 90, 61, 30, 0, False);
  AssertTrue('the first row', L[0] = Rect(0, 0, 30, 30));
  AssertTrue('the second row ends at the bottom', L[3] = Rect(0, 30, 30, 61));
end;

procedure TButtonGroupVclTest.TestLayoutFullSizeIsOneColumn;
var
  L: TTyRectArray;
begin
  L := TyButtonGroupLayout(3, 50, 91, 0, 0, True);
  AssertTrue('full width, a third of the height', L[0] = Rect(0, 0, 50, 30));
  AssertTrue('the last takes the remainder', L[2] = Rect(0, 60, 50, 91));
  L := TyButtonGroupLayout(3, 50, 40, 70, 24, True);
  AssertTrue('a set height runs past the control, ButtonWidth ignored', L[2] = Rect(0, 48, 50, 72));
end;

procedure TButtonGroupVclTest.TestLayoutDefaultIsTheSegmentRow;
var
  L: TTyRectArray;
  i: Integer;
begin
  L := TyButtonGroupLayout(4, 301, 30, 0, 0, False);
  for i := 0 to 3 do
    AssertTrue('cell ' + IntToStr(i), L[i] = TySegmentRect(i, 301, 30, 4));
end;

{ ---- the model ---- }

procedure TButtonGroupVclTest.TestItemsIsTheCaptionsOfButtons;
var
  G: TVclGroup;
  o: TObject;
begin
  G := NewGroup(240, 30, ['Day', 'Week']);
  AssertEquals('a line is a button', 2, G.Buttons.Count);
  AssertEquals('Day', G.Buttons[0].Caption);
  G.Buttons[1].Caption := 'Fortnight';
  AssertEquals('Items reads the buttons', 'Fortnight', G.Items[1]);
  o := TObject.Create;
  try
    G.Items.Objects[0] := o;
    AssertTrue('Objects[] is the button''s Data', G.Buttons[0].Data = Pointer(o));
    AssertTrue('and reads it back', G.Items.Objects[0] = o);
  finally
    o.Free;
  end;
  G.Items.Text := 'a'#10'b'#10'c';
  AssertEquals('replacing the text replaces the buttons', 3, G.Buttons.Count);
  AssertEquals('c', G.Buttons[2].Caption);
end;

procedure TButtonGroupVclTest.TestItemsMoveCarriesTheButton;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.Buttons[0].Hint := 'first';
  G.ItemIndex := 0;
  G.Items.Move(0, 2);
  AssertEquals('the caption moved', 'a', G.Items[2]);
  AssertEquals('and the rest of the button with it', 'first', G.Buttons[2].Hint);
  AssertEquals('the selection too', 2, G.ItemIndex);
  G.Items.Exchange(0, 2);
  AssertEquals('Exchange moves buttons', 'first', G.Buttons[0].Hint);
  AssertEquals('selection follows', 0, G.ItemIndex);
  // Two buttons with one caption: the selection stays on ITS button when the other goes.
  G.Items.Text := 'x'#10'x'#10'y';
  G.ItemIndex := 1;
  G.Items.Delete(0);
  AssertEquals('the selected x is now the first', 0, G.ItemIndex);
end;

function StreamText(AComp: TComponent): string;
var
  bin: TMemoryStream;
  txt: TStringStream;
begin
  bin := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    bin.WriteComponent(AComp);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    Result := txt.DataString;
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure ReadText(const AText: string; AComp: TComponent);
var
  bin: TMemoryStream;
  txt: TStringStream;
begin
  bin := TMemoryStream.Create;
  txt := TStringStream.Create(AText);
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(AComp);
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure TButtonGroupVclTest.TestCaptionsOnlyStillWriteItems;
var
  G, back: TVclGroup;
  s: string;
begin
  G := NewGroup(240, 30, ['Day', 'Week']);
  s := StreamText(G);
  AssertTrue('captions only: Items.Strings, as before', Pos('Items.Strings', s) > 0);
  AssertTrue('and no Buttons', Pos('Buttons', s) = 0);
  G.Buttons[1].Hint := 'seven days';
  s := StreamText(G);
  AssertTrue('a hint: the Buttons are written', Pos('Buttons = <', s) > 0);
  AssertTrue('and the captions not twice', Pos('Items.Strings', s) = 0);
  G.Buttons[1].Hint := '';
  G.Buttons[0].Enabled := False;
  AssertTrue('a disabled button too', Pos('Buttons = <', StreamText(G)) > 0);
  G.Buttons[0].Enabled := True;
  G.Buttons[1].Hint := 'seven days';
  G.Buttons[1].ImageIndex := 3;
  s := StreamText(G);
  back := NewGroup(240, 30, []);
  ReadText(s, back);
  AssertEquals('read back', 2, back.Buttons.Count);
  AssertEquals('Week', back.Buttons[1].Caption);
  AssertEquals('seven days', back.Buttons[1].Hint);
  AssertEquals('an index with no list to name it streams as the index', 3,
    back.Buttons[1].ImageIndex);
end;

procedure TButtonGroupVclTest.TestOldFormFileLoads;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, []);
  ReadText('object G: TVclGroup' + LineEnding +
    '  Items.Strings = (' + LineEnding + '    ''Day''' + LineEnding + '    ''Week''' + LineEnding +
    '    ''Month''' + LineEnding + '  )' + LineEnding +
    '  ItemIndex = 2' + LineEnding + 'end' + LineEnding, G);
  AssertEquals('three buttons from Items.Strings', 3, G.Buttons.Count);
  AssertEquals('Month', G.Buttons[2].Caption);
  AssertEquals('ItemIndex', 2, G.ItemIndex);
  AssertTrue('the defaults stay', G.ButtonOptions = [gboGroupStyle, gboShowCaptions]);
end;

{ ---- clicks ---- }

procedure TButtonGroupVclTest.TestClickIsDownAndUpOnOneButton;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.Down(40, 15);
  AssertEquals('the press selects, as it always did', 0, G.ItemIndex);
  AssertEquals('but a click is not finished', '', FClicked);
  G.Up(40, 15);
  AssertEquals('down and up on one button: clicked', '0;', FClicked);
  G.Down(40, 15);
  G.Up(120, 15);
  AssertEquals('released on another: no click', '0;', FClicked);
end;

procedure TButtonGroupVclTest.TestSpaceClicksTheCurrentChoice;
var
  G: TVclGroup;
  A: TAction;
begin
  G := NewGroup(240, 30, ['a', 'b']);
  G.Key(VK_SPACE);
  AssertEquals('no choice yet', '', FClicked);
  G.ItemIndex := 1;
  G.Key(VK_SPACE);
  AssertEquals('clicks the selected button once', '1;', FClicked);
  AssertEquals('selection stays put', 1, G.ItemIndex);
  G.OnButtonClicked := nil;
  A := TAction.Create(FForm);
  A.OnExecute := @OnExec;
  G.Buttons[1].Action := A;
  G.Key(VK_SPACE);
  AssertEquals('an action works even without the event', 1, FExecuted);
end;

procedure TButtonGroupVclTest.TestCommandButtonsKeepNoSelection;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.ItemIndex := 1;
  G.ButtonOptions := [gboShowCaptions];
  AssertEquals('leaving group style drops the selection', -1, G.ItemIndex);
  G.ItemIndex := 2;
  AssertEquals('command buttons hold none', -1, G.ItemIndex);
  G.Down(120, 15);
  G.Up(120, 15);
  AssertEquals('a click is still a click', '1;', FClicked);
  AssertFalse('and selects nothing', G.IsSelected(1));
  G.Key(VK_RETURN);
  AssertEquals('Enter clicks the keyboard''s button', '1;1;', FClicked);
end;

procedure TButtonGroupVclTest.TestDisabledButtonIsPassedOver;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.Buttons[1].Enabled := False;
  G.Down(120, 15);
  G.Up(120, 15);
  AssertEquals('not selected', -1, G.ItemIndex);
  AssertEquals('not clicked', '', FClicked);
  G.ItemIndex := 0;
  G.Key(VK_RIGHT);
  AssertEquals('the keyboard steps over it', 2, G.ItemIndex);
end;

procedure TButtonGroupVclTest.TestActionRunsInsteadOfTheEvent;
var
  G: TVclGroup;
  A: TAction;
begin
  A := TAction.Create(FForm);
  A.Caption := 'Run';
  A.Hint := 'Runs it';
  A.OnExecute := @OnExec;
  G := NewGroup(240, 30, ['a', 'b']);
  G.Buttons[0].Action := A;
  AssertEquals('the caption comes from the action', 'Run', G.Buttons[0].Caption);
  AssertEquals('the hint too', 'Runs it', G.Buttons[0].Hint);
  G.Down(40, 15);
  G.Up(40, 15);
  AssertEquals('the action ran', 1, FExecuted);
  AssertEquals('instead of OnButtonClicked', '', FClicked);
  A.Enabled := False;
  AssertFalse('Enabled follows the action', G.Buttons[0].Enabled);
  A.Free;
  AssertTrue('a freed action lets go', G.Buttons[0].Action = nil);
  AssertTrue('and drops its link', G.Buttons[0].ActionLink = nil);
end;

{ ---- dragging ---- }

procedure TButtonGroupVclTest.TestDragReordersAndSelectionFollows;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.ButtonOptions := G.ButtonOptions + [gboAllowReorder];
  G.Down(40, 15);             // picks 'a' up (and selects it, as a press does)
  G.MoveTo(100, 15);
  G.MoveTo(220, 15);          // the right half of 'c': after it
  AssertEquals('it is being dragged', 0, G.DragIndex);
  G.Up(220, 15);
  AssertEquals('b', G.Items[0]);
  AssertEquals('c', G.Items[1]);
  AssertEquals('a', G.Items[2]);
  AssertEquals('told once', '0>2;', FReorder);
  AssertEquals('the selection went with it', 2, G.ItemIndex);
  AssertEquals('a drag is no click', '', FClicked);
  // and back to the front: the left half of the first
  G.Down(200, 15);
  G.MoveTo(10, 15);
  G.Up(10, 15);
  AssertEquals('a', G.Items[0]);
  AssertEquals('0>2;2>0;', FReorder);
end;

procedure TButtonGroupVclTest.TestNoDragWithoutTheOption;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.Down(40, 15);
  G.MoveTo(220, 15);
  G.Up(220, 15);
  AssertEquals('order kept', 'a', G.Items[0]);
  AssertEquals('nothing told', '', FReorder);
end;

procedure TButtonGroupVclTest.TestEscapeCancelsADrag;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.ButtonOptions := G.ButtonOptions + [gboAllowReorder];
  G.Down(40, 15);
  G.MoveTo(220, 15);
  G.Key(VK_ESCAPE);
  AssertEquals('no drag after Escape', -1, G.DragIndex);
  G.Up(220, 15);
  AssertEquals('order kept', 'a', G.Items[0]);
  AssertEquals('nothing told', '', FReorder);
end;

{ ---- rows ---- }

procedure TButtonGroupVclTest.TestRowsHitTestByBothAxes;
var
  G: TVclGroup;
  r: TRect;
begin
  G := NewGroup(150, 60, ['0', '1', '2', '3', '4', '5']);
  G.ButtonWidth := 50;
  G.Down(75, 45);
  AssertEquals('the middle of the second row', 4, G.ItemIndex);
  r := G.GetButtonRect(4);
  AssertTrue('its rectangle', r = Rect(50, 30, 100, 60));
  AssertEquals('IndexOfButtonAt agrees', 3, G.IndexOfButtonAt(10, 59));
end;

procedure TButtonGroupVclTest.TestUpAndDownStepARow;
var
  G: TVclGroup;
begin
  G := NewGroup(150, 60, ['0', '1', '2', '3', '4', '5']);
  G.ButtonWidth := 50;
  G.ItemIndex := 1;
  G.Key(VK_DOWN);
  AssertEquals('down a row', 4, G.ItemIndex);
  G.Key(VK_DOWN);
  AssertEquals('no row below: stays', 4, G.ItemIndex);
  G.Key(VK_UP);
  AssertEquals('up a row', 1, G.ItemIndex);
  G.Key(VK_RIGHT);
  AssertEquals('right is the next button', 2, G.ItemIndex);
end;

procedure TButtonGroupVclTest.TestHintIsTheButtons;
var
  G: TVclGroup;
  info: THintInfo;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.Hint := 'the group';
  G.Buttons[1].Hint := 'bee';
  info := Default(THintInfo);
  info.HintControl := G;
  info.HintStr := G.Hint;
  info.CursorPos := Point(120, 15);
  G.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('the button''s own hint', 'bee', info.HintStr);
  AssertTrue('for the button''s rectangle', info.CursorRect = Rect(80, 0, 160, 30));
  info.HintStr := G.Hint;
  info.CursorPos := Point(20, 15);
  G.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('a button with no hint leaves the group''s', 'the group', info.HintStr);
  G.ButtonOptions := G.ButtonOptions - [gboShowCaptions];
  info.HintStr := G.Hint;
  G.Perform(CM_HINTSHOW, 0, LPARAM(@info));
  AssertEquals('without captions the caption is the hint', 'a', info.HintStr);
end;

procedure TButtonGroupVclTest.TestHotButtonEvent;
var
  G: TVclGroup;
begin
  G := NewGroup(240, 30, ['a', 'b', 'c']);
  G.OnHotButton := @OnHot;
  G.MoveTo(120, 15, False);
  G.MoveTo(125, 15, False);
  G.MoveTo(200, 15, False);
  AssertEquals('told on each change', '1;2;', FHot);
end;

procedure TButtonGroupVclTest.TestOverflowingRowsScroll;
var
  G: TVclGroup;
begin
  G := NewGroup(120, 100, ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9']);
  G.ButtonOptions := G.ButtonOptions + [gboFullSize];
  AssertFalse('rows sharing the height never overflow', G.BarVisible);
  G.ButtonHeight := 24;
  AssertEquals('ten rows of 24 in 100', 140, G.MaxScroll);
  AssertTrue('a scroll bar shows', G.BarVisible);
  AssertTrue('the wheel scrolls', G.Wheel(-120));
  AssertEquals('a row', 24, G.ScrollOffset);
  G.ItemIndex := 9;
  AssertEquals('selecting the last brings it into view', 140, G.ScrollOffset);
  AssertEquals('hit test follows the scroll', 9, G.IndexOfButtonAt(10, 90));
end;

{ ---- images ---- }

function SolidList(AColor: TColor): TImageList;
var
  b: TBitmap;
begin
  Result := TImageList.Create(nil);
  Result.Width := 16;
  Result.Height := 16;
  b := TBitmap.Create;
  try
    b.SetSize(16, 16);
    b.Canvas.Brush.Color := AColor;
    b.Canvas.FillRect(Rect(0, 0, 16, 16));
    Result.Add(b, nil);
  finally
    b.Free;
  end;
end;

procedure TButtonGroupVclTest.TestImageWidensTheCell;
var
  G: TVclGroup;
  IL: TImageList;
  w0, w1, h: Integer;
begin
  IL := SolidList(clRed);
  try
    G := NewGroup(240, 30, ['a', 'b']);
    G.Images := IL;
    G.Preferred(w0, h);
    G.Buttons[0].ImageIndex := 0;
    G.Preferred(w1, h);
    // every cell is as wide as the widest: two cells, each 16 + 6 wider
    AssertEquals('the icon and its gap, in every cell', w0 + 2 * (16 + 6), w1);
    G.Images := nil;
  finally
    IL.Free;
  end;
end;

procedure TButtonGroupVclTest.TestImageIsDrawn;
var
  G: TVclGroup;
  IL: TImageList;
  Bmp: TBitmap;
begin
  IL := SolidList(clRed);
  Bmp := TBitmap.Create;
  try
    G := NewGroup(160, 30, ['a', 'b']);
    G.Images := IL;
    G.ButtonOptions := [gboGroupStyle];   // images only
    G.Buttons[1].ImageIndex := 0;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(160, 30);
    G.Render(Bmp.Canvas, Rect(0, 0, 160, 30));
    AssertEquals('the icon in the middle of the second button', clRed, Bmp.Canvas.Pixels[120, 15]);
    AssertEquals('none on the first', clWhite, Bmp.Canvas.Pixels[40, 15]);
    G.Images := nil;
  finally
    Bmp.Free;
    IL.Free;
  end;
end;

{ ---- owner draw ---- }

procedure TButtonGroupVclTest.TestOnDrawButtonReplaces;
var
  G: TVclGroup;
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    G := NewGroup(240, 30, ['a', 'b', 'c']);
    G.ItemIndex := 1;
    G.OnDrawButton := @DrawLime;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(240, 30);
    G.Render(Bmp.Canvas, Rect(0, 0, 240, 30));
    AssertEquals('every button, once', 'D0;D1;D2;', FCalls);
    AssertEquals('the handler''s paint, not the selected fill', clLime, Bmp.Canvas.Pixels[120, 2]);
    AssertEquals('on every button', clLime, Bmp.Canvas.Pixels[230, 28]);
  finally
    Bmp.Free;
  end;
end;

procedure TButtonGroupVclTest.TestBeforeDrawIsUnderTheCaption;
var
  G: TVclGroup;
  Bmp: TBitmap;
  x, y, red, other: Integer;
begin
  Bmp := TBitmap.Create;
  try
    G := NewGroup(240, 30, ['WWW', 'b', 'c']);
    G.OnBeforeDrawButton := @BeforeRed;
    G.OnAfterDrawButton := @AfterLog;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(240, 30);
    G.Render(Bmp.Canvas, Rect(0, 0, 240, 30));
    AssertEquals('every before, then every after', 'B0;B1;B2;A0;A1;A2;', FCalls);
    red := 0;
    other := 0;
    for y := 0 to 29 do
      for x := 0 to 79 do
        if Bmp.Canvas.Pixels[x, y] = clRed then Inc(red) else Inc(other);
    AssertTrue('the handler''s fill shows', red > 1000);
    AssertTrue('and the caption is painted over it', other > 10);
  finally
    Bmp.Free;
  end;
end;

procedure TButtonGroupVclTest.TestDrawDefaultButtonPaintsTheDefault;
var
  G: TVclGroup;
  A, B: TBitmap;
  x, y, diff: Integer;
begin
  A := TBitmap.Create;
  B := TBitmap.Create;
  try
    G := NewGroup(240, 30, ['one', 'two', 'three']);
    G.ItemIndex := 1;
    A.PixelFormat := pf32bit;
    A.SetSize(240, 30);
    G.Render(A.Canvas, Rect(0, 0, 240, 30));
    G.OnDrawButton := @DrawDefault;
    B.PixelFormat := pf32bit;
    B.SetSize(240, 30);
    B.Canvas.Brush.Color := clLime;
    B.Canvas.FillRect(Rect(0, 0, 240, 30));
    G.Render(B.Canvas, Rect(0, 0, 240, 30));
    diff := 0;
    for y := 0 to 29 do
      for x := 0 to 239 do
        if A.Canvas.Pixels[x, y] <> B.Canvas.Pixels[x, y] then Inc(diff);
    AssertEquals('the handler painted what the bar paints', 0, diff);
  finally
    A.Free;
    B.Free;
  end;
end;

initialization
  RegisterTest(TButtonGroupVclTest);
end.
