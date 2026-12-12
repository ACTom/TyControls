unit test.listgrouppanel.vcl;
{$mode objfpc}{$H+}
{ #482: what TTyListGroupPanel learned from VCL's TCategoryButtons -- hints, tiles, dragging
  items and groups, renaming in place, owner draw and the scroll bar. }
interface
uses
  Classes, SysUtils, fpcunit, testregistry, Types, Forms, Controls, Graphics, LCLType,
  LMessages, ImgList,
  tyControls.Base, tyControls.Types, tyControls.Controller, tyControls.ButtonGroup,
  tyControls.ListGroupPanel, tyControls.ScrollBar, tyControls.StrConsts,
  tyControls.Dialogs.ListGroupsEditor;
type
  TVclPanel = class(TTyListGroupPanel)
  public
    procedure Down(X, Y: Integer);
    procedure MoveTo(X, Y: Integer);
    procedure Up(X, Y: Integer);
    procedure Key(AKey: Word);
    procedure Render(ACanvas: TCanvas; const ARect: TRect);
    function Bar: TTyScrollBar;
    function EditorKey(AKey: Word): Word;
  end;

  TListGroupVclTest = class(TTestCase)
  private
    FForm: TCustomForm;
    FCtl: TTyStyleController;
    FLog: string;
    FIconR, FTextR: TRect;
    function NewPanel: TVclPanel;
    procedure OnReorderItem(Sender: TObject; AItem: TTyListGroupItem;
      AOldGroup, AOldIndex, ANewGroup, ANewIndex: Integer);
    procedure OnReorderGroup(Sender: TObject; AOldIndex, ANewIndex: Integer);
    procedure OnToggle(Sender: TObject; AGroupIndex: Integer);
    procedure OnEditingVeto(Sender: TObject; AGroupIndex, AItemIndex: Integer; var AAllow: Boolean);
    procedure OnEditedUpper(Sender: TObject; AGroupIndex, AItemIndex: Integer; var AText: string);
    procedure DrawLime(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure DrawDefault(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure BeforeRed(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure IconLog(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure TextLog(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem; ARect: TRect;
      AState: TTyButtonDrawState);
    procedure AfterLog(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem; ARect: TRect;
      AState: TTyButtonDrawState);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTilesFlowInRows;
    procedure TestSeparatorClosesARowOfTiles;
    procedure TestTileKeysMoveInTheGrid;
    procedure TestRowAndHeaderHints;
    procedure TestDragAnItemWithinItsGroup;
    procedure TestDragAnItemIntoAnotherGroup;
    procedure TestDragAGroup;
    procedure TestHeaderTogglesOnReleaseWhileReorderIsOn;
    procedure TestNoDropIntoADisabledGroup;
    procedure TestEscapeCancelsADrag;
    procedure TestRenameIsOptIn;
    procedure TestRenameAnItem;
    procedure TestRenameVetoAndCancel;
    procedure TestRenameAGroup;
    procedure TestRenameEndsWhenItsRowGoes;
    procedure TestOnDrawItemReplacesItemsOnly;
    procedure TestBeforeDrawIsUnderTheCaption;
    procedure TestIconAndTextEventsGetTheirSlots;
    procedure TestDrawDefaultItemPaintsTheDefault;
    procedure TestScrollBarIsOptIn;
  end;

  { The structure editor (Dialogs.ListGroupsEditor) and the rows it now names. }
  TListGroupEditorVclTest = class(TTestCase)
  private
    FPanel: TTyListGroupPanel;
    FForm: TTyListGroupsEditorForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestAddSeparatorPlacesASeparatorRow;
    procedure TestTheTreeNamesHiddenAndDisabledRows;
  end;

implementation

const
  cCss = 'TyListGroupPanel { background: #FFFFFF; border-width: 0px; border-radius: 0px; } ' +
    'TyListGroupHeader { color: #000000; padding: 0px 10px; background: #EEEEEE; } ' +
    'TyListGroupItem { color: #000000; padding: 0px 8px; border-radius: 0px; font-size: 12px; } ' +
    'TyListGroupItem:active { background: #0000FF; color: #FFFFFF; } ' +
    ':root { --listgroup-header-height: 26; --listgroup-item-height: 24; ' +
    '--listgroup-item-indent: 20px; --listgroup-item-inset: 0px; --listgroup-icon-size: 16px; ' +
    '--listgroup-icon-gap: 6px; --accent: #FF00FF; }';

{ TVclPanel }

procedure TVclPanel.Down(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TVclPanel.MoveTo(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure TVclPanel.Up(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TVclPanel.Key(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
end;

procedure TVclPanel.Render(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

function TVclPanel.Bar: TTyScrollBar;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to ControlCount - 1 do
    if Controls[i] is TTyScrollBar then Exit(TTyScrollBar(Controls[i]));
end;

function TVclPanel.EditorKey(AKey: Word): Word;
begin
  Result := AKey;
  if InlineEditor <> nil then InlineEditor.OnKeyDown(InlineEditor, Result, []);
end;

{ TListGroupVclTest }

procedure TListGroupVclTest.SetUp;
begin
  FForm := TCustomForm.CreateNew(nil);
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cCss);
  FLog := '';
end;

procedure TListGroupVclTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
end;

{ Two open groups: G0 = a, b, c (rows at 26, 50, 74), G1 = d, e (its header at 98, rows at
  124, 148). 200 x 200. }
function TListGroupVclTest.NewPanel: TVclPanel;
var
  g: Integer;
begin
  Result := TVclPanel.Create(FForm);
  Result.Controller := FCtl;
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 200, 200);
  Result.BeginUpdate;
  try
    g := Result.AddGroup('G0');
    Result.AddItem(g, 'a');
    Result.AddItem(g, 'b');
    Result.AddItem(g, 'c');
    Result.Expanded[g] := True;
    g := Result.AddGroup('G1');
    Result.AddItem(g, 'd');
    Result.AddItem(g, 'e');
    Result.Expanded[g] := True;
  finally
    Result.EndUpdate;
  end;
  Result.OnReorderItem := @OnReorderItem;
  Result.OnReorderGroup := @OnReorderGroup;
end;

procedure TListGroupVclTest.OnReorderItem(Sender: TObject; AItem: TTyListGroupItem;
  AOldGroup, AOldIndex, ANewGroup, ANewIndex: Integer);
begin
  FLog := FLog + Format('%s:%d.%d>%d.%d;', [AItem.Caption, AOldGroup, AOldIndex, ANewGroup, ANewIndex]);
end;

procedure TListGroupVclTest.OnReorderGroup(Sender: TObject; AOldIndex, ANewIndex: Integer);
begin
  FLog := FLog + Format('g%d>%d;', [AOldIndex, ANewIndex]);
end;

procedure TListGroupVclTest.OnToggle(Sender: TObject; AGroupIndex: Integer);
begin
  FLog := FLog + 't' + IntToStr(AGroupIndex) + ';';
end;

procedure TListGroupVclTest.OnEditingVeto(Sender: TObject; AGroupIndex, AItemIndex: Integer;
  var AAllow: Boolean);
begin
  FLog := FLog + Format('editing %d.%d;', [AGroupIndex, AItemIndex]);
  AAllow := AItemIndex <> 2;
end;

procedure TListGroupVclTest.OnEditedUpper(Sender: TObject; AGroupIndex, AItemIndex: Integer;
  var AText: string);
begin
  FLog := FLog + Format('edited %d.%d %s;', [AGroupIndex, AItemIndex, AText]);
  AText := UpperCase(AText);
end;

procedure TListGroupVclTest.DrawLime(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FLog := FLog + AItem.Caption + ';';
  ACanvas.Brush.Color := clLime;
  ACanvas.FillRect(ARect);
end;

procedure TListGroupVclTest.DrawDefault(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  (Sender as TTyCustomListGroupPanel).DrawDefaultItem(ACanvas, AItem, ARect, AState);
end;

procedure TListGroupVclTest.BeforeRed(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FLog := FLog + 'B' + AItem.Caption + ';';
  ACanvas.Brush.Color := clRed;
  ACanvas.FillRect(ARect);
end;

procedure TListGroupVclTest.IconLog(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FLog := FLog + 'I' + AItem.Caption + ';';
  if AItem.Caption = 'a' then FIconR := ARect;
end;

procedure TListGroupVclTest.TextLog(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FLog := FLog + 'T' + AItem.Caption + ';';
  if AItem.Caption = 'a' then FTextR := ARect;
end;

procedure TListGroupVclTest.AfterLog(Sender: TObject; ACanvas: TCanvas; AItem: TTyListGroupItem;
  ARect: TRect; AState: TTyButtonDrawState);
begin
  FLog := FLog + 'A' + AItem.Caption + ';';
end;

{ ---- tiles ---- }

procedure TListGroupVclTest.TestTilesFlowInRows;
var
  P: TVclPanel;
  g, it: Integer;
begin
  P := NewPanel;
  P.AddItem(0, 'x');
  P.AddItem(0, 'y');
  P.ItemWidth := 60;
  // (200 - the 20 px indent) div 60 = three tiles a row, from the indent
  AssertTrue('the first tile', P.RowRect(0, 0) = Rect(20, 26, 80, 50));
  AssertTrue('the third ends the row', P.RowRect(0, 2) = Rect(140, 26, 200, 50));
  AssertTrue('the fourth starts the next', P.RowRect(0, 3) = Rect(20, 50, 80, 74));
  AssertTrue('the next group starts under the last row of tiles', P.RowRect(1, -1) = Rect(0, 74, 200, 100));
  AssertTrue('a hit on a tile', P.RowAt(100, 60, g, it) and (g = 0) and (it = 4));
  P.Collapsed := True;
  AssertTrue('the rail lays out rows', P.RowRect(0, 1).Top = 50);
end;

procedure TListGroupVclTest.TestSeparatorClosesARowOfTiles;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.Groups[0].Items[1].Kind := lgikSeparator;
  P.ItemWidth := 60;
  AssertTrue('a, alone in its row', P.RowRect(0, 0) = Rect(20, 26, 80, 50));
  AssertTrue('the separator takes a full row after it', P.RowRect(0, 1).Top = 50);
  AssertTrue('c starts the row after the separator', P.RowRect(0, 2).Left = 20);
  AssertTrue('below it', P.RowRect(0, 2).Top > 50);
end;

procedure TListGroupVclTest.TestTileKeysMoveInTheGrid;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.AddItem(0, 'x');
  P.AddItem(0, 'y');
  P.ItemWidth := 60;
  P.SelectItem(0, 0);
  P.Key(VK_RIGHT);
  AssertEquals('right: the next tile', 1, P.SelectedItem);
  P.Key(VK_DOWN);
  AssertEquals('down: the tile under it', 4, P.SelectedItem);
  P.Key(VK_UP);
  AssertEquals('up: back', 1, P.SelectedItem);
  P.Key(VK_LEFT);
  AssertEquals('left: the one before', 0, P.SelectedItem);
  P.Key(VK_LEFT);
  P.Key(VK_SPACE);
  AssertFalse('left from the first goes to the header (Space closes it)', P.Expanded[0]);
end;

{ ---- hints ---- }

procedure TListGroupVclTest.TestRowAndHeaderHints;
var
  P: TVclPanel;
  info: THintInfo;

  function HintAt(X, Y: Integer): string;
  begin
    info := Default(THintInfo);
    info.HintControl := P;
    info.HintStr := P.Hint;
    info.CursorPos := Point(X, Y);
    P.Perform(CM_HINTSHOW, 0, LPARAM(@info));
    Result := info.HintStr;
  end;

begin
  P := NewPanel;
  P.Hint := 'panel';
  P.Groups[0].Items[1].Hint := 'about b';
  P.Groups[1].Hint := 'second';
  AssertEquals('an item''s own', 'about b', HintAt(100, 60));
  AssertTrue('for its row', info.CursorRect = Rect(0, 50, 200, 74));
  AssertEquals('a header''s own', 'second', HintAt(100, 110));
  AssertEquals('none: the panel''s', 'panel', HintAt(100, 30));
  P.ShowCaptions := False;
  AssertEquals('captions hidden: the caption', 'a', HintAt(100, 30));
end;

{ ---- dragging ---- }

procedure TListGroupVclTest.TestDragAnItemWithinItsGroup;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.AllowReorder := True;
  P.Down(100, 38);            // a (and selects it, as a press does)
  P.MoveTo(100, 60);
  P.MoveTo(100, 92);          // the lower half of c
  P.Up(100, 92);
  AssertEquals('b', P.ItemCaption(0, 0));
  AssertEquals('c', P.ItemCaption(0, 1));
  AssertEquals('a', P.ItemCaption(0, 2));
  AssertEquals('told', 'a:0.0>0.2;', FLog);
  AssertEquals('the selection went with it', 2, P.SelectedItem);
  // b, c, a: b to the lower half of c lands between c and a
  P.Down(100, 38);
  P.MoveTo(100, 50);
  P.MoveTo(100, 68);
  P.Up(100, 68);
  AssertEquals('c', P.ItemCaption(0, 0));
  AssertEquals('b', P.ItemCaption(0, 1));
  AssertEquals('a', P.ItemCaption(0, 2));
end;

procedure TListGroupVclTest.TestDragAnItemIntoAnotherGroup;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.AllowReorder := True;
  P.Down(100, 38);            // a
  P.MoveTo(100, 60);
  P.MoveTo(100, 104);         // G1's header: the top of the open group
  P.Up(100, 104);
  AssertEquals('G0 keeps two', 2, P.ItemCount(0));
  AssertEquals('a', P.ItemCaption(1, 0));
  AssertEquals('d', P.ItemCaption(1, 1));
  AssertEquals('told', 'a:0.0>1.0;', FLog);
  AssertEquals('the selection moved groups with it', 1, P.SelectedGroup);
  AssertEquals(0, P.SelectedItem);
end;

procedure TListGroupVclTest.TestDragAGroup;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.AllowReorder := True;
  P.OnGroupToggle := @OnToggle;
  P.Down(100, 13);            // G0's header
  P.MoveTo(100, 40);
  P.MoveTo(100, 118);         // the lower half of G1's header: after it
  P.Up(100, 118);
  AssertEquals('G1', P.GroupCaption[0]);
  AssertEquals('G0', P.GroupCaption[1]);
  AssertEquals('told, and no toggle', 'g0>1;', FLog);
  AssertTrue('still open', P.Expanded[1]);
end;

procedure TListGroupVclTest.TestHeaderTogglesOnReleaseWhileReorderIsOn;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.OnGroupToggle := @OnToggle;
  P.Down(100, 13);
  AssertEquals('without AllowReorder, on the press', 't0;', FLog);
  P.Up(100, 13);
  P.AllowReorder := True;
  P.Down(100, 13);
  AssertEquals('with it, not yet', 't0;', FLog);
  P.Up(100, 13);
  AssertEquals('on the release', 't0;t0;', FLog);
end;

procedure TListGroupVclTest.TestNoDropIntoADisabledGroup;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.AllowReorder := True;
  P.Groups[1].Enabled := False;
  P.Down(100, 38);
  P.MoveTo(100, 60);
  P.MoveTo(100, 104);
  P.Up(100, 104);
  AssertEquals('nothing moved', 3, P.ItemCount(0));
  AssertEquals('nothing told', '', FLog);
end;

procedure TListGroupVclTest.TestEscapeCancelsADrag;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.AllowReorder := True;
  P.Down(100, 38);
  P.MoveTo(100, 60);
  P.MoveTo(100, 92);
  P.Key(VK_ESCAPE);
  P.Up(100, 92);
  AssertEquals('a', P.ItemCaption(0, 0));
  AssertEquals('nothing told', '', FLog);
end;

{ ---- renaming ---- }

procedure TListGroupVclTest.TestRenameIsOptIn;
var
  P: TVclPanel;
begin
  P := NewPanel;
  AssertTrue('ReadOnly by default', P.ReadOnly);
  P.SelectItem(0, 1);
  P.Key(VK_F2);
  AssertFalse('F2 does nothing', P.IsEditing);
  P.BeginEdit(0, 1);
  AssertFalse('nor BeginEdit', P.IsEditing);
  AssertTrue('and no editor was made', P.InlineEditor = nil);
end;

procedure TListGroupVclTest.TestRenameAnItem;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.ReadOnly := False;
  P.OnEdited := @OnEditedUpper;
  P.SelectItem(0, 1);
  P.Key(VK_F2);
  AssertTrue('F2 renames the keyboard''s row', P.IsEditing);
  AssertEquals('the editor holds the caption', 'b', P.InlineEditor.Text);
  AssertTrue('over the caption', P.InlineEditor.Left >= 20);
  P.InlineEditor.Text := 'bee';
  AssertEquals('Enter is taken', 0, P.EditorKey(VK_RETURN));
  AssertFalse('and commits', P.IsEditing);
  AssertEquals('OnEdited heard it and rewrote it', 'edited 0.1 bee;', FLog);
  AssertEquals('BEE', P.ItemCaption(0, 1));
end;

procedure TListGroupVclTest.TestRenameVetoAndCancel;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.ReadOnly := False;
  P.OnEditing := @OnEditingVeto;
  P.BeginEdit(0, 2);
  AssertFalse('vetoed', P.IsEditing);
  P.BeginEdit(0, 0);
  AssertTrue('allowed', P.IsEditing);
  P.InlineEditor.Text := 'zzz';
  P.EditorKey(VK_ESCAPE);
  AssertFalse('Escape ends it', P.IsEditing);
  AssertEquals('without writing', 'a', P.ItemCaption(0, 0));
end;

procedure TListGroupVclTest.TestRenameAGroup;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.ReadOnly := False;
  P.BeginEdit(1, -1);
  AssertTrue('a header renames', P.IsEditing);
  AssertEquals('G1', P.InlineEditor.Text);
  P.InlineEditor.Text := 'Second';
  P.EndEdit(True);
  AssertEquals('Second', P.GroupCaption[1]);
  P.BeginEdit(1, -1);
  P.InlineEditor.Text := '';
  P.EndEdit(True);
  AssertEquals('an empty text abandons', 'Second', P.GroupCaption[1]);
end;

procedure TListGroupVclTest.TestRenameEndsWhenItsRowGoes;
var
  P: TVclPanel;
begin
  P := NewPanel;
  P.ReadOnly := False;
  P.BeginEdit(0, 1);
  P.InlineEditor.Text := 'gone';
  P.Groups[0].Items.Delete(1);
  AssertFalse('the rename ended', P.IsEditing);
  AssertEquals('and wrote nothing', 'c', P.ItemCaption(0, 1));
end;

{ ---- owner draw ---- }

procedure TListGroupVclTest.TestOnDrawItemReplacesItemsOnly;
var
  P: TVclPanel;
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    P := NewPanel;
    P.SelectItem(0, 0);
    P.OnDrawItem := @DrawLime;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(200, 200);
    P.Render(Bmp.Canvas, Rect(0, 0, 200, 200));
    AssertEquals('every item, in order', 'a;b;c;d;e;', FLog);
    AssertEquals('the handler''s paint, not the selected pill', clLime, Bmp.Canvas.Pixels[100, 30]);
    AssertEquals('the headers stay the panel''s', $EEEEEE, Bmp.Canvas.Pixels[100, 100]);
  finally
    Bmp.Free;
  end;
end;

procedure TListGroupVclTest.TestBeforeDrawIsUnderTheCaption;
var
  P: TVclPanel;
  Bmp: TBitmap;
  x, y, red, other: Integer;
begin
  Bmp := TBitmap.Create;
  try
    P := NewPanel;
    P.GroupCaption[0] := 'G0';
    P.Groups[0].Items[0].Caption := 'WWWWW';
    P.OnBeforeDrawItem := @BeforeRed;
    P.OnAfterDrawItem := @AfterLog;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(200, 200);
    P.Render(Bmp.Canvas, Rect(0, 0, 200, 200));
    AssertEquals('every before, then every after',
      'BWWWWW;Bb;Bc;Bd;Be;AWWWWW;Ab;Ac;Ad;Ae;', FLog);
    red := 0;
    other := 0;
    for y := 26 to 49 do
      for x := 0 to 199 do
        if Bmp.Canvas.Pixels[x, y] = clRed then Inc(red) else Inc(other);
    AssertTrue('the handler''s fill shows', red > 2000);
    AssertTrue('and the caption is painted over it', other > 10);
  finally
    Bmp.Free;
  end;
end;

procedure TListGroupVclTest.TestIconAndTextEventsGetTheirSlots;
var
  P: TVclPanel;
  Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    P := NewPanel;
    P.OnDrawItemIcon := @IconLog;
    P.OnDrawItemText := @TextLog;
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(200, 200);
    P.Render(Bmp.Canvas, Rect(0, 0, 200, 200));
    AssertEquals('icons, then captions', 'Ia;Ib;Ic;Id;Ie;Ta;Tb;Tc;Td;Te;', FLog);
    // indent 20 + padding 8: the slot is 16 square, centred in the 24 px row
    AssertTrue('a slot, though there are no images', FIconR = Rect(28, 30, 44, 46));
    AssertEquals('the caption after the slot and its gap', 50, FTextR.Left);
    AssertEquals('to the content''s end', 192, FTextR.Right);
    FLog := '';
    P.ShowCaptions := False;
    P.Render(Bmp.Canvas, Rect(0, 0, 200, 200));
    AssertEquals('no captions: no caption to paint', 'Ia;Ib;Ic;Id;Ie;', FLog);
  finally
    Bmp.Free;
  end;
end;

procedure TListGroupVclTest.TestDrawDefaultItemPaintsTheDefault;
var
  P: TVclPanel;
  A, B: TBitmap;
  x, y, diff: Integer;
begin
  A := TBitmap.Create;
  B := TBitmap.Create;
  try
    P := NewPanel;
    P.SelectItem(0, 1);
    A.PixelFormat := pf32bit;
    A.SetSize(200, 200);
    P.Render(A.Canvas, Rect(0, 0, 200, 200));
    P.OnDrawItem := @DrawDefault;
    B.PixelFormat := pf32bit;
    B.SetSize(200, 200);
    P.Render(B.Canvas, Rect(0, 0, 200, 200));
    diff := 0;
    for y := 0 to 199 do
      for x := 0 to 199 do
        if A.Canvas.Pixels[x, y] <> B.Canvas.Pixels[x, y] then Inc(diff);
    AssertEquals('the handler painted what the panel paints', 0, diff);
  finally
    A.Free;
    B.Free;
  end;
end;

{ ---- the scroll bar ---- }

procedure TListGroupVclTest.TestScrollBarIsOptIn;
var
  P: TVclPanel;
  i: Integer;
begin
  P := NewPanel;
  for i := 0 to 9 do P.AddItem(1, 'more' + IntToStr(i));
  AssertTrue('the rows overflow', P.RowRect(1, 11).Bottom > 200);
  AssertTrue('no bar by default', (P.Bar = nil) or not P.Bar.Visible);
  P.ShowScrollBar := True;
  AssertTrue('a bar', (P.Bar <> nil) and P.Bar.Visible);
  AssertEquals('the rows give it their right edge', 200 - P.Bar.Width, P.RowRect(0, 0).Right);
  P.Bar.Position := 24;
  AssertEquals('the bar scrolls the rows', 24, P.ScrollOffset);
  AssertEquals('a row up', 2, P.RowRect(0, 0).Top);
  P.ShowScrollBar := False;
  AssertFalse('gone again', P.Bar.Visible);
  AssertEquals('full width again', 200, P.RowRect(0, 0).Right);
end;

{ TListGroupEditorVclTest }

procedure TListGroupEditorVclTest.SetUp;
var
  g: TTyListGroup;
begin
  FPanel := TTyListGroupPanel.Create(nil);
  g := FPanel.Groups.Add;
  g.Caption := 'Alpha';
  g.Items.Add.Caption := 'a1';
  g.Items.Add.Caption := 'a2';
  g := FPanel.Groups.Add;
  g.Caption := 'Beta';
  g.Items.Add.Caption := 'b1';
  FForm := TyBuildListGroupsEditor(FPanel);
end;

procedure TListGroupEditorVclTest.TearDown;
begin
  FForm.Free;
  FPanel.Free;
end;

procedure TListGroupEditorVclTest.TestAddSeparatorPlacesASeparatorRow;
begin
  FForm.SelectObject(FPanel.Groups[0].Items[0]);
  FForm.AddSeparator;
  AssertEquals('a row more', 3, FPanel.Groups[0].Items.Count);
  AssertTrue('right below the selected row, a separator',
    FPanel.Groups[0].Items[1].Kind = lgikSeparator);
  AssertTrue('and selected', FForm.SelectedObject = FPanel.Groups[0].Items[1]);
  AssertEquals('named as one in the tree', '1 - ' + rsDlgLgeSeparator, FForm.NodeCaption(2));
end;

procedure TListGroupEditorVclTest.TestTheTreeNamesHiddenAndDisabledRows;
begin
  FPanel.Groups[0].Items[1].Visible := False;
  FPanel.Groups[1].Enabled := False;
  FForm.RefreshFromModel;
  AssertEquals('a hidden item', '1 - a2 ' + rsDlgLgeHidden, FForm.NodeCaption(2));
  AssertEquals('a disabled group', '1 - Beta ' + rsDlgLgeDisabled, FForm.NodeCaption(3));
  AssertEquals('the rest as before', '0 - a1', FForm.NodeCaption(1));
end;

initialization
  RegisterTest(TListGroupVclTest);
  RegisterTest(TListGroupEditorVclTest);
end.
