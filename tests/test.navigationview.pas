unit test.navigationview;
{$mode objfpc}{$H+}

{ TTyNavigationView (#475): the pure layout, selection (click, code, keyboard, veto), modes and
  their widths, the menu button, following a split view's pane, scrolling, drag reorder, hints,
  the item's Control, the 4.0 image keys, owner draw, the selection styles as painted, and a
  form file round trip. }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, LMessages, LCLIntf, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Panel, tyControls.ImageCollection,
  tyControls.Icons.Lucide, tyControls.SplitView, tyControls.NavigationView;

type
  TTyNavigationViewRulesTest = class(TTestCase)
  published
    procedure TestItemsStackBelowTheMenuButton;
    procedure TestEverythingFitsWithoutScrollButtons;
    procedure TestOverflowMakesRoomForTheScrollButtons;
    procedure TestPosAtIsTheInverseOfItemRect;
    procedure TestScrollToMovesAsLittleAsItCan;
  end;

  TTyNavigationViewTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FLog: TStringList;
    FVeto: Boolean;
    procedure Changed(Sender: TObject);
    procedure Changing(Sender: TObject; ANewIndex: Integer; var AllowChange: Boolean);
    procedure MenuClicked(Sender: TObject);
    procedure Reordered(Sender: TObject; AFromIndex, AToIndex: Integer);
    procedure DrawItem(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    procedure DrawItemDefault(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState);
    procedure DrawContent(Sender: TObject; ACanvas: TCanvas; Index: Integer; ARect: TRect;
      AState: TOwnerDrawState; var DefaultDraw: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
    function NewView(ACount: Integer): TTyNavigationView;
  published
    procedure TestTypeKey;
    procedure TestDefaults;
    procedure TestAClickSelects;
    procedure TestDisabledAndHiddenItemsCannotBeSelected;
    procedure TestChangingCanRefuse;
    procedure TestAHiddenItemTakesNoPlace;
    procedure TestTheSelectionStaysWithItsItem;
    procedure TestKeyboardWalksAndEnterSelects;
    procedure TestModesTakeTheirWidth;
    procedure TestAFillingViewKeepsItsWidth;
    procedure TestMenuButtonCollapsesAndExpands;
    procedure TestFollowsTheSplitViewPane;
    procedure TestPaneMenuButtonOpensAndClosesThePane;
    procedure TestNotFollowingLeavesTheModeAlone;
    procedure TestPaneClosingKeepsNormalUntilClosed;
    procedure TestWheelAndScrollButtonsScroll;
    procedure TestKeyboardScrollsTheItemIntoView;
    procedure TestDragReorders;
    procedure TestLosingCaptureCompletesTheDrag;
    procedure TestMouseReleaseReportsTheDragOnlyOnce;
    procedure TestDragNeedsItemsDraggable;
    procedure TestHintIsTheItemsAndTheCaptionInCompact;
    procedure TestTheSelectedItemsControlIsShown;
    procedure TestDeletingTheSelectedItemHidesItsPage;
    procedure TestChangingTheSelectedItemsPageAppliesImmediately;
    procedure TestAFreedControlLeavesTheItem;
    procedure TestImageIndexBecomesAName;
    procedure TestOwnerDrawGetsEveryVisibleItem;
    procedure TestDefaultDrawItemPaintsTheItem;
    procedure TestDefaultDrawMatchesTheTranslucentSelection;
    procedure TestContentDrawLandsInTheLayer;
    procedure TestSelectionStylesPaintTheIndicator;
    procedure TestRightToLeftPutsTheIndicatorOnTheRight;
    procedure TestTheFormFileKeepsItemsAndSelection;
  end;

implementation

type
  TViewAccess = class(TTyNavigationView)
  public
    function StyleTypeKey: string;
    procedure ClickAt(X, Y: Integer);
    procedure PressKey(AKey: Word);
    procedure Render(ABmp: TBitmap);
    function Wheel(ADelta: Integer): Boolean;
    function HintAt(X, Y: Integer; out AHint: string): TRect;
  end;

function TViewAccess.StyleTypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

procedure TViewAccess.ClickAt(X, Y: Integer);
begin
  MouseDown(mbLeft, [], X, Y);
  MouseUp(mbLeft, [], X, Y);
end;

procedure TViewAccess.PressKey(AKey: Word);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, []);
end;

procedure TViewAccess.Render(ABmp: TBitmap);
begin
  RenderTo(ABmp.Canvas, Rect(0, 0, Width, Height), 96);
end;

function TViewAccess.Wheel(ADelta: Integer): Boolean;
begin
  Result := DoMouseWheel([], ADelta, Point(10, 10));
end;

function TViewAccess.HintAt(X, Y: Integer; out AHint: string): TRect;
var
  info: THintInfo;
  msg: TLMessage;
begin
  info := Default(THintInfo);
  info.CursorPos := Point(X, Y);
  info.HintStr := 'view hint';
  msg := Default(TLMessage);
  msg.Msg := CM_HINTSHOW;
  msg.LParam := LPARAM(@info);
  Dispatch(msg);
  AHint := info.HintStr;
  Result := info.CursorRect;
end;

{ The log's lines joined with commas (CommaText would quote the ones with a space). }
function Joined(AList: TStrings): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to AList.Count - 1 do
  begin
    if i > 0 then Result := Result + ',';
    Result := Result + AList[i];
  end;
end;

function Mid(const R: TRect): TPoint;
begin
  Result := Point((R.Left + R.Right) div 2, (R.Top + R.Bottom) div 2);
end;

{ --- rules ------------------------------------------------------------------------------ }

procedure TTyNavigationViewRulesTest.TestItemsStackBelowTheMenuButton;
var
  L: TTyNavigationViewLayout;
  R: TRect;
begin
  L := TyNavigationViewLayout(Rect(4, 4, 196, 496), True, 40, 36, 36, 2, 16, 3, 0);
  AssertEquals('menu button at the top-left', 4, L.MenuButton.Left);
  AssertEquals(44, L.MenuButton.Right);
  AssertEquals(40, L.MenuButton.Bottom);
  R := TyNavigationViewItemRect(L, 0);
  AssertEquals('items start a spacing below the menu', 42, R.Top);
  AssertEquals(78, R.Bottom);
  AssertEquals('full width', 4, R.Left);
  AssertEquals(196, R.Right);
  AssertEquals('a pitch of height + spacing', 80, TyNavigationViewItemRect(L, 1).Top);
end;

procedure TTyNavigationViewRulesTest.TestEverythingFitsWithoutScrollButtons;
var
  L: TTyNavigationViewLayout;
begin
  L := TyNavigationViewLayout(Rect(0, 0, 100, 200), False, 0, 0, 36, 2, 16, 5, 3);
  AssertFalse(L.Overflow);
  AssertEquals('no scroll button', 0, L.ScrollUp.Bottom - L.ScrollUp.Top);
  AssertEquals('nothing to scroll', 0, L.TopIndex);
  AssertEquals(0, TyNavigationViewItemRect(L, 0).Top);
end;

procedure TTyNavigationViewRulesTest.TestOverflowMakesRoomForTheScrollButtons;
var
  L: TTyNavigationViewLayout;
begin
  L := TyNavigationViewLayout(Rect(0, 0, 100, 200), False, 0, 0, 36, 2, 16, 10, 99);
  AssertTrue(L.Overflow);
  AssertEquals(0, L.ScrollUp.Top);
  AssertEquals(16, L.ScrollUp.Bottom);
  AssertEquals(184, L.ScrollDown.Top);
  AssertEquals('items between them', 16, L.ItemsArea.Top);
  AssertEquals(184, L.ItemsArea.Bottom);
  AssertEquals('four whole items fit in 168', 4, TyNavigationViewFit(L));
  AssertEquals('the last four show at the end', 6, L.MaxTopIndex);
  AssertEquals('clamped', 6, L.TopIndex);
  AssertEquals('the first one shown sits at the band''s top', 16, TyNavigationViewItemRect(L, 6).Top);
end;

procedure TTyNavigationViewRulesTest.TestPosAtIsTheInverseOfItemRect;
var
  L: TTyNavigationViewLayout;
  i: Integer;
  R: TRect;
begin
  L := TyNavigationViewLayout(Rect(0, 0, 100, 200), False, 0, 0, 36, 4, 16, 10, 2);
  for i := L.TopIndex to L.TopIndex + 3 do
  begin
    R := TyNavigationViewItemRect(L, i);
    AssertEquals(Format('item %d', [i]), i, TyNavigationViewPosAt(L, 50, (R.Top + R.Bottom) div 2));
    AssertEquals('its last row', i, TyNavigationViewPosAt(L, 50, R.Bottom - 1));
    AssertEquals('the gap below it is no item', -1, TyNavigationViewPosAt(L, 50, R.Bottom + 1));
  end;
  AssertEquals('off the band', -1, TyNavigationViewPosAt(L, 50, 5));
  AssertEquals('off the side', -1, TyNavigationViewPosAt(L, 100, 30));
end;

procedure TTyNavigationViewRulesTest.TestScrollToMovesAsLittleAsItCan;
var
  L: TTyNavigationViewLayout;
begin
  L := TyNavigationViewLayout(Rect(0, 0, 100, 200), False, 0, 0, 36, 2, 16, 10, 2);
  AssertEquals('already in view', 2, TyNavigationViewScrollTo(L, 4));
  AssertEquals('above: to the top', 1, TyNavigationViewScrollTo(L, 1));
  AssertEquals('below: just enough', 4, TyNavigationViewScrollTo(L, 7));
end;

{ --- control --------------------------------------------------------------------------- }

procedure TTyNavigationViewTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.Font.PixelsPerInch := 96;
  FForm.SetBounds(0, 0, 600, 400);
  FCtl := TTyStyleController.Create(nil);
  FLog := TStringList.Create;
  FVeto := False;
end;

procedure TTyNavigationViewTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
  FLog.Free;
end;

function TTyNavigationViewTest.NewView(ACount: Integer): TTyNavigationView;
var
  i: Integer;
begin
  Result := TViewAccess.Create(FForm);
  Result.Controller := FCtl;
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 200, 360);
  for i := 0 to ACount - 1 do
    Result.Items.Add.Caption := 'Item ' + IntToStr(i);
  Result.OnChange := @Changed;
  Result.OnChanging := @Changing;
  Result.OnMenuButtonClick := @MenuClicked;
  Result.OnReorder := @Reordered;
end;

procedure TTyNavigationViewTest.Changed(Sender: TObject);
begin
  FLog.Add('change ' + IntToStr((Sender as TTyNavigationView).ItemIndex));
end;

procedure TTyNavigationViewTest.Changing(Sender: TObject; ANewIndex: Integer;
  var AllowChange: Boolean);
begin
  FLog.Add('changing ' + IntToStr(ANewIndex));
  if FVeto then AllowChange := False;
end;

procedure TTyNavigationViewTest.MenuClicked(Sender: TObject);
begin
  FLog.Add('menu');
end;

procedure TTyNavigationViewTest.Reordered(Sender: TObject; AFromIndex, AToIndex: Integer);
begin
  FLog.Add(Format('reorder %d %d', [AFromIndex, AToIndex]));
end;

procedure TTyNavigationViewTest.DrawItem(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  FLog.Add(Format('draw %d %s', [Index, BoolToStr(odSelected in AState, 'sel', '-')]));
end;

procedure TTyNavigationViewTest.DrawItemDefault(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState);
begin
  (Sender as TTyNavigationView).DefaultDrawItem(ACanvas, Index, ARect, AState);
end;

procedure TTyNavigationViewTest.DrawContent(Sender: TObject; ACanvas: TCanvas; Index: Integer;
  ARect: TRect; AState: TOwnerDrawState; var DefaultDraw: Boolean);
begin
  ACanvas.Brush.Color := RGBToColor(0, 200, 0);
  ACanvas.FillRect(Rect(ARect.Right - 6, ARect.Top, ARect.Right, ARect.Bottom));
  FLog.Add('content ' + IntToStr(Index));
end;

procedure TTyNavigationViewTest.TestTypeKey;
begin
  AssertEquals('TyNavigationView', TViewAccess(NewView(0)).StyleTypeKey);
end;

procedure TTyNavigationViewTest.TestDefaults;
var
  v: TTyNavigationView;
begin
  v := TTyNavigationView.Create(FForm);
  AssertEquals(-1, v.ItemIndex);
  AssertTrue(v.Mode = nvmNormal);
  AssertTrue(v.CollapsedMode = nvmCompact);
  AssertEquals(200, v.ExpandedWidth);
  AssertEquals(48, v.CompactWidth);
  AssertEquals(72, v.NarrowWidth);
  AssertEquals(0, v.ItemHeight);
  AssertEquals(-1, v.ItemSpacing);
  AssertFalse(v.ShowMenuButton);
  AssertTrue(v.SelectionStyle = nvssDefault);
  AssertFalse(v.ItemsDraggable);
  AssertTrue(v.FollowPane);
  AssertTrue(v.MouseWheelScroll);
  AssertTrue(v.TabStop);
  AssertEquals(200, v.Width);
end;

procedure TTyNavigationViewTest.TestAClickSelects;
var
  v: TViewAccess;
  p: TPoint;
begin
  v := TViewAccess(NewView(4));
  p := Mid(v.ItemRect(2));
  v.ClickAt(p.X, p.Y);
  AssertEquals(2, v.ItemIndex);
  AssertEquals('changing 2,change 2', Joined(FLog));
  v.ClickAt(p.X, p.Y);
  AssertEquals('the same item again is no change', 'changing 2,change 2', Joined(FLog));
  AssertEquals('ItemFromPoint', 'Item 2', v.ItemFromPoint(p).Caption);
end;

procedure TTyNavigationViewTest.TestDisabledAndHiddenItemsCannotBeSelected;
var
  v: TViewAccess;
  p: TPoint;
begin
  v := TViewAccess(NewView(4));
  v.ItemIndex := 0;
  v.Items[1].Enabled := False;
  v.Items[3].Visible := False;
  p := Mid(v.ItemRect(1));
  v.ClickAt(p.X, p.Y);
  AssertEquals('a click on a disabled item', 0, v.ItemIndex);
  v.ItemIndex := 1;
  AssertEquals('code, a disabled item', 0, v.ItemIndex);
  v.ItemIndex := 3;
  AssertEquals('code, a hidden item', 0, v.ItemIndex);
  v.ItemIndex := 9;
  AssertEquals('code, no such item', 0, v.ItemIndex);
  v.ItemIndex := -1;
  AssertEquals('-1 clears', -1, v.ItemIndex);
end;

procedure TTyNavigationViewTest.TestChangingCanRefuse;
var
  v: TTyNavigationView;
begin
  v := NewView(3);
  v.ItemIndex := 1;
  FLog.Clear;
  FVeto := True;
  v.ItemIndex := 2;
  AssertEquals('refused', 1, v.ItemIndex);
  AssertEquals('asked with the new index, no change', 'changing 2', Joined(FLog));
end;

procedure TTyNavigationViewTest.TestAHiddenItemTakesNoPlace;
var
  v: TTyNavigationView;
  top1, top2: Integer;
begin
  v := NewView(3);
  top1 := v.ItemRect(1).Top;
  top2 := v.ItemRect(2).Top;
  v.Items[1].Visible := False;
  AssertEquals('a hidden item has no rect', 0, v.ItemRect(1).Bottom - v.ItemRect(1).Top);
  AssertEquals('the next one moves up into its place', top1, v.ItemRect(2).Top);
  AssertTrue(v.ItemRect(2).Top < top2);
end;

procedure TTyNavigationViewTest.TestTheSelectionStaysWithItsItem;
var
  v: TTyNavigationView;
begin
  v := NewView(4);
  v.ItemIndex := 0;
  v.Items[0].Index := 2;
  AssertEquals('the item moved, and its selection with it', 2, v.ItemIndex);
  AssertEquals('Item 0', v.ActiveItem.Caption);
  v.Items.Delete(2);
  AssertEquals('deleted: nothing selected', -1, v.ItemIndex);
end;

procedure TTyNavigationViewTest.TestKeyboardWalksAndEnterSelects;
var
  v: TViewAccess;
begin
  v := TViewAccess(NewView(5));
  v.Items[2].Enabled := False;
  v.ItemIndex := 1;
  v.PressKey(VK_DOWN);
  AssertEquals('past the disabled item', 3, v.FocusIndex);
  AssertEquals('the selection waits for Enter', 1, v.ItemIndex);
  v.PressKey(VK_RETURN);
  AssertEquals(3, v.ItemIndex);
  v.PressKey(VK_HOME);
  AssertEquals(0, v.FocusIndex);
  v.PressKey(VK_UP);
  AssertEquals('stops at the top', 0, v.FocusIndex);
  v.PressKey(VK_END);
  AssertEquals(4, v.FocusIndex);
  v.PressKey(VK_SPACE);
  AssertEquals(4, v.ItemIndex);
end;

procedure TTyNavigationViewTest.TestModesTakeTheirWidth;
var
  v: TTyNavigationView;
begin
  v := NewView(3);
  v.Mode := nvmCompact;
  AssertEquals(48, v.Width);
  v.Mode := nvmNarrow;
  AssertEquals(72, v.Width);
  v.NarrowWidth := 80;
  AssertEquals('the width of the mode in force', 80, v.Width);
  v.ExpandedWidth := 220;
  AssertEquals('another mode''s width waits', 80, v.Width);
  v.Mode := nvmNormal;
  AssertEquals(220, v.Width);
end;

procedure TTyNavigationViewTest.TestAFillingViewKeepsItsWidth;
var
  v: TTyNavigationView;
begin
  v := NewView(3);
  v.Align := alClient;
  v.Width := 150;
  v.Mode := nvmCompact;
  AssertEquals(150, v.Width);
end;

procedure TTyNavigationViewTest.TestMenuButtonCollapsesAndExpands;
var
  v: TViewAccess;
  p: TPoint;
begin
  v := TViewAccess(NewView(3));
  v.ShowMenuButton := True;
  p := Mid(v.Layout.MenuButton);
  v.ClickAt(p.X, p.Y);
  AssertTrue('collapsed', v.Mode = nvmCompact);
  AssertEquals('menu', Joined(FLog));
  p := Mid(v.Layout.MenuButton);
  v.ClickAt(p.X, p.Y);
  AssertTrue('expanded', v.Mode = nvmNormal);
  v.CollapsedMode := nvmNarrow;
  v.ClickAt(p.X, p.Y);
  AssertTrue('to the narrow rail', v.Mode = nvmNarrow);
  v.CollapsedMode := nvmNormal;
  AssertTrue('normal is no collapsed mode', v.CollapsedMode = nvmCompact);
end;

procedure TTyNavigationViewTest.TestFollowsTheSplitViewPane;
var
  sv: TTySplitView;
  v: TTyNavigationView;
begin
  sv := TTySplitView.Create(FForm);
  sv.Controller := FCtl;
  sv.Parent := FForm;
  sv.CloseStyle := svcCompact;
  v := NewView(3);
  v.Parent := sv;
  v.Align := alClient;
  AssertTrue('open pane: normal', v.Mode = nvmNormal);
  sv.Close;
  AssertTrue('closed to its strip: compact', v.Mode = nvmCompact);
  sv.Open;
  AssertTrue('open again: normal', v.Mode = nvmNormal);
  v.CollapsedMode := nvmNarrow;
  sv.Close;
  AssertTrue('the collapsed mode it was given', v.Mode = nvmNarrow);
  sv.Open;
  sv.CloseStyle := svcCollapse;
  sv.Close;
  AssertTrue('closed away: nothing shows, the mode stays', v.Mode = nvmNormal);
end;

procedure TTyNavigationViewTest.TestPaneMenuButtonOpensAndClosesThePane;
var
  sv: TTySplitView;
  v: TViewAccess;
  p: TPoint;
begin
  sv := TTySplitView.Create(FForm);
  sv.Controller := FCtl;
  sv.Parent := FForm;
  sv.CloseStyle := svcCompact;
  v := TViewAccess(NewView(3));
  v.Parent := sv;
  v.SetBounds(0, 0, 200, 300);
  v.ShowMenuButton := True;
  p := Mid(v.Layout.MenuButton);
  v.ClickAt(p.X, p.Y);
  AssertTrue('the pane closed', sv.State = svsClosed);
  AssertTrue('and the view followed', v.Mode = nvmCompact);
  p := Mid(v.Layout.MenuButton);
  v.ClickAt(p.X, p.Y);
  AssertTrue('the pane opened', sv.State = svsOpened);
end;

procedure TTyNavigationViewTest.TestNotFollowingLeavesTheModeAlone;
var
  sv: TTySplitView;
  v: TTyNavigationView;
  p: TPoint;
begin
  sv := TTySplitView.Create(FForm);
  sv.Controller := FCtl;
  sv.Parent := FForm;
  sv.CloseStyle := svcCompact;
  v := NewView(3);
  v.FollowPane := False;
  v.Parent := sv;
  sv.Close;
  AssertTrue(v.Mode = nvmNormal);
  sv.Open;
  v.ShowMenuButton := True;
  p := Mid(v.Layout.MenuButton);
  TViewAccess(v).ClickAt(p.X, p.Y);
  AssertTrue('the menu button collapses the view itself', v.Mode = nvmCompact);
  AssertTrue('and leaves the pane alone', sv.State = svsOpened);
end;

type
  TAnimPane = class(TTySplitView)
  protected
    function CanAnimate: Boolean; override;
  end;

function TAnimPane.CanAnimate: Boolean;
begin
  Result := True;
end;

procedure TTyNavigationViewTest.TestPaneClosingKeepsNormalUntilClosed;
var
  sv: TAnimPane;
  v: TTyNavigationView;
begin
  sv := TAnimPane.Create(FForm);
  sv.Controller := FCtl;
  sv.Parent := FForm;
  sv.CloseStyle := svcCompact;
  v := NewView(3);
  v.Parent := sv;
  v.Align := alClient;
  sv.Close;
  sv.AdvanceAnimation(40);
  AssertTrue('closing: the captions are cut off as it narrows', v.Mode = nvmNormal);
  sv.AdvanceAnimation(10000);
  AssertTrue('closed: compact', v.Mode = nvmCompact);
  sv.Open;
  AssertTrue('opening: normal at once', v.Mode = nvmNormal);
end;

procedure TTyNavigationViewTest.TestWheelAndScrollButtonsScroll;
var
  v: TViewAccess;
  L: TTyNavigationViewLayout;
  p: TPoint;
begin
  v := TViewAccess(NewView(20));
  v.Height := 200;
  L := v.Layout;
  AssertTrue('twenty do not fit', L.Overflow);
  AssertTrue(v.Wheel(-120));
  AssertEquals('down one', 1, v.TopIndex);
  AssertTrue(v.Wheel(120));
  AssertEquals('up one', 0, v.TopIndex);
  AssertFalse('nothing above the top', v.Wheel(120));
  p := Mid(v.Layout.ScrollDown);
  v.ClickAt(p.X, p.Y);
  AssertEquals('the down button', 1, v.TopIndex);
  v.MouseWheelScroll := False;
  AssertFalse(v.Wheel(-120));
  AssertEquals('MouseWheelScroll off', 1, v.TopIndex);
  v.Height := 2000;
  AssertEquals('room for everything: back to the top', 0, v.Layout.TopIndex);
end;

procedure TTyNavigationViewTest.TestKeyboardScrollsTheItemIntoView;
var
  v: TViewAccess;
  L: TTyNavigationViewLayout;
begin
  v := TViewAccess(NewView(20));
  v.Height := 200;
  v.PressKey(VK_END);
  L := v.Layout;
  AssertEquals(19, v.FocusIndex);
  AssertEquals('the last item is in view', L.MaxTopIndex, v.TopIndex);
  v.PressKey(VK_HOME);
  AssertEquals(0, v.TopIndex);
end;

procedure TTyNavigationViewTest.TestDragReorders;
var
  v: TViewAccess;
  a, b: TPoint;
begin
  v := TViewAccess(NewView(4));
  v.ItemsDraggable := True;
  a := Mid(v.ItemRect(0));
  b := Mid(v.ItemRect(2));
  v.MouseDown(mbLeft, [], a.X, a.Y);
  v.MouseMove([ssLeft], b.X, b.Y);
  v.MouseUp(mbLeft, [], b.X, b.Y);
  AssertEquals('moved', 'Item 0', v.Items[2].Caption);
  AssertEquals('Item 1', v.Items[0].Caption);
  AssertEquals('selected on the press, it stays with the item', 2, v.ItemIndex);
  AssertEquals('changing 0,change 0,reorder 0 2', Joined(FLog));
end;

procedure TTyNavigationViewTest.TestLosingCaptureCompletesTheDrag;
var
  v: TViewAccess;
  first, last: TPoint;
begin
  v := TViewAccess(NewView(4));
  v.ItemsDraggable := True;
  first := Mid(v.ItemRect(0));
  last := Mid(v.ItemRect(2));
  v.MouseDown(mbLeft, [], first.X, first.Y);
  v.MouseMove([ssLeft], last.X, last.Y);
  AssertEquals('the order changed before the release', 'Item 0', v.Items[2].Caption);
  v.CaptureChanged;
  AssertEquals('the interrupted drag was reported', 'changing 0,change 0,reorder 0 2', Joined(FLog));
  v.MouseMove([ssLeft], first.X, first.Y);
  v.MouseUp(mbLeft, [], first.X, first.Y);
  AssertEquals('a later move with a pressed button belongs to another gesture', 'Item 0',
    v.Items[2].Caption);
  AssertEquals('the drag was reported once', 'changing 0,change 0,reorder 0 2', Joined(FLog));
end;

procedure TTyNavigationViewTest.TestMouseReleaseReportsTheDragOnlyOnce;
var
  v: TTyNavigationView;
  first, last: TPoint;
begin
  v := NewView(4);
  v.ItemsDraggable := True;
  FForm.Show;
  Application.ProcessMessages;
  first := Mid(v.ItemRect(0));
  last := Mid(v.ItemRect(2));
  v.Perform(LM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(first.X, first.Y));
  v.Perform(LM_MOUSEMOVE, MK_LBUTTON, MakeLParam(last.X, last.Y));
  v.Perform(LM_LBUTTONUP, 0, MakeLParam(last.X, last.Y));
  AssertEquals('the message path reports the drag once', 'changing 0,change 0,reorder 0 2',
    Joined(FLog));
end;

procedure TTyNavigationViewTest.TestDragNeedsItemsDraggable;
var
  v: TViewAccess;
  a, b: TPoint;
begin
  v := TViewAccess(NewView(4));
  a := Mid(v.ItemRect(0));
  b := Mid(v.ItemRect(2));
  v.MouseDown(mbLeft, [], a.X, a.Y);
  v.MouseMove([ssLeft], b.X, b.Y);
  v.MouseUp(mbLeft, [], b.X, b.Y);
  AssertEquals('Item 0', v.Items[0].Caption);
  AssertEquals(-1, FLog.IndexOf('reorder 0 2'));
end;

procedure TTyNavigationViewTest.TestHintIsTheItemsAndTheCaptionInCompact;
var
  v: TViewAccess;
  p: TPoint;
  hint: string;
  r: TRect;
begin
  v := TViewAccess(NewView(3));
  v.Items[0].Hint := 'Go home';
  p := Mid(v.ItemRect(0));
  r := v.HintAt(p.X, p.Y, hint);
  AssertEquals('Go home', hint);
  AssertEquals('it is asked again off the item', v.ItemRect(0).Top, r.Top);
  AssertEquals(v.ItemRect(0).Bottom, r.Bottom);
  p := Mid(v.ItemRect(1));
  v.HintAt(p.X, p.Y, hint);
  AssertEquals('no hint of its own: the view''s', 'view hint', hint);
  v.Mode := nvmCompact;
  p := Mid(v.ItemRect(1));
  v.HintAt(p.X, p.Y, hint);
  AssertEquals('compact: the caption it no longer shows', 'Item 1', hint);
end;

procedure TTyNavigationViewTest.TestTheSelectedItemsControlIsShown;
var
  v: TTyNavigationView;
  a, b: TTyPanel;
begin
  a := TTyPanel.Create(FForm);
  a.Parent := FForm;
  b := TTyPanel.Create(FForm);
  b.Parent := FForm;
  v := NewView(3);
  v.Items[0].Control := a;
  v.Items[1].Control := b;
  v.ItemIndex := 0;
  AssertTrue(a.Visible);
  AssertFalse(b.Visible);
  v.ItemIndex := 1;
  AssertFalse(a.Visible);
  AssertTrue(b.Visible);
  v.ItemIndex := 2;
  AssertFalse('an item without a control hides the others', b.Visible);
end;

procedure TTyNavigationViewTest.TestDeletingTheSelectedItemHidesItsPage;
var
  v: TTyNavigationView;
  page: TTyPanel;
begin
  page := TTyPanel.Create(FForm);
  page.Parent := FForm;
  v := NewView(2);
  v.Items[0].Control := page;
  v.ItemIndex := 0;
  AssertTrue('the selected page is visible', page.Visible);
  FLog.Clear;
  v.Items.Delete(0);
  AssertEquals('no selected item survives deletion', -1, v.ItemIndex);
  AssertFalse('the deleted item no longer shows its page', page.Visible);
  AssertEquals('one selection change', 'change -1', Joined(FLog));
end;

procedure TTyNavigationViewTest.TestChangingTheSelectedItemsPageAppliesImmediately;
var
  v: TTyNavigationView;
  oldPage, newPage: TTyPanel;
begin
  oldPage := TTyPanel.Create(FForm);
  oldPage.Parent := FForm;
  newPage := TTyPanel.Create(FForm);
  newPage.Parent := FForm;
  newPage.Hide;
  v := NewView(2);
  v.Items[0].Control := oldPage;
  v.ItemIndex := 0;
  v.Items[0].Control := newPage;
  AssertFalse('the old page is hidden', oldPage.Visible);
  AssertTrue('the new page is visible', newPage.Visible);
  AssertEquals('the selection stayed on the item', 'changing 0,change 0', Joined(FLog));
end;

procedure TTyNavigationViewTest.TestAFreedControlLeavesTheItem;
var
  v: TTyNavigationView;
  a: TTyPanel;
begin
  a := TTyPanel.Create(FForm);
  a.Parent := FForm;
  v := NewView(2);
  v.Items[0].Control := a;
  v.Items[1].Control := a;
  a.Free;
  AssertNull(v.Items[0].Control);
  AssertNull('every item that held it', v.Items[1].Control);
end;

procedure TTyNavigationViewTest.TestImageIndexBecomesAName;
var
  v: TTyNavigationView;
  list: TTyLucideImageList;
begin
  list := TTyLucideImageList.Create(FForm);
  list.Names.Add('house');
  list.Names.Add('mail');
  v := NewView(2);
  v.Items[0].ImageIndex := 1;
  AssertEquals('no list yet: the index waits', 1, v.Items[0].ImageIndex);
  AssertEquals('', v.Items[0].ImageName);
  v.Images := list;
  AssertEquals('the list arrives: a name', 'mail', v.Items[0].ImageName);
  v.Items[1].ImageName := 'house';
  AssertEquals('the name read as an index', 0, v.Items[1].ImageIndex);
  list.Names.Insert(0, 'calendar');
  AssertEquals('the name outlives a reorder', 2, v.Items[0].ImageIndex);
end;

procedure TTyNavigationViewTest.TestOwnerDrawGetsEveryVisibleItem;
var
  v: TViewAccess;
  bmp: TBitmap;
begin
  v := TViewAccess(NewView(4));
  v.Items[2].Visible := False;
  v.ItemIndex := 1;
  v.OnDrawItem := @DrawItem;
  FLog.Clear;
  bmp := TBitmap.Create;
  try
    bmp.SetSize(v.Width, v.Height);
    v.Render(bmp);
  finally
    bmp.Free;
  end;
  AssertEquals('draw 0 -,draw 1 sel,draw 3 -', Joined(FLog));
end;

{ The selected item's background, sampled where no caption is: right of the text, at mid height. }
function SampleAt(ABmp: TBitmap; X, Y: Integer): TColor;
begin
  Result := ColorToRGB(ABmp.Canvas.Pixels[X, Y]);
end;

procedure TTyNavigationViewTest.TestDefaultDrawItemPaintsTheItem;
var
  v: TViewAccess;
  plain, drawn: TBitmap;
  r: TRect;
  x: Integer;
begin
  v := TViewAccess(NewView(3));
  { The fill style: an opaque background, so the item painted in its own layer by the handler
    comes out the very colour of the one the view paints in its layer. }
  v.SelectionStyle := nvssFill;
  v.ItemIndex := 1;
  r := v.ItemRect(1);
  x := r.Right - 10;
  plain := TBitmap.Create;
  drawn := TBitmap.Create;
  try
    plain.SetSize(v.Width, v.Height);
    v.Render(plain);
    v.OnDrawItem := @DrawItemDefault;
    drawn.SetSize(v.Width, v.Height);
    v.Render(drawn);
    AssertEquals('the default item, drawn by the handler, has the selected background',
      SampleAt(plain, x, (r.Top + r.Bottom) div 2), SampleAt(drawn, x, (r.Top + r.Bottom) div 2));
    v.OnDrawItem := @DrawItem;
    v.Render(drawn);
    AssertTrue('a handler that draws nothing leaves the item unpainted',
      SampleAt(plain, x, (r.Top + r.Bottom) div 2) <> SampleAt(drawn, x, (r.Top + r.Bottom) div 2));
  finally
    plain.Free;
    drawn.Free;
  end;
end;

procedure TTyNavigationViewTest.TestDefaultDrawMatchesTheTranslucentSelection;
var
  v: TViewAccess;
  plain, drawn: TBitmap;
  r: TRect;
  x, y: Integer;
begin
  FCtl.Mode := 'dark';
  v := TViewAccess(NewView(2));
  v.SelectionStyle := nvssPill;
  v.ItemIndex := 1;
  r := v.ItemRect(1);
  x := r.Right - 10;
  y := (r.Top + r.Bottom) div 2;
  plain := TBitmap.Create;
  drawn := TBitmap.Create;
  try
    plain.PixelFormat := pf24bit;
    drawn.PixelFormat := pf24bit;
    plain.SetSize(v.Width, v.Height);
    drawn.SetSize(v.Width, v.Height);
    v.Render(plain);
    v.OnDrawItem := @DrawItemDefault;
    v.Render(drawn);
    AssertEquals('default draw and the in-layer painter blend the same translucent fill',
      SampleAt(plain, x, y), SampleAt(drawn, x, y));
  finally
    plain.Free;
    drawn.Free;
  end;
end;

procedure TTyNavigationViewTest.TestContentDrawLandsInTheLayer;
var
  v: TViewAccess;
  bmp: TBitmap;
  r: TRect;
  c: TColor;
begin
  v := TViewAccess(NewView(2));
  v.OnDrawItemContent := @DrawContent;
  bmp := TBitmap.Create;
  try
    bmp.SetSize(v.Width, v.Height);
    v.Render(bmp);
    r := v.ItemRect(0);
    { The content rect is the item less its padding (12 at the right in the base theme). }
    c := SampleAt(bmp, r.Right - 12 - 3, (r.Top + r.Bottom) div 2);
    AssertEquals('the handler''s green made it into the picture', RGBToColor(0, 200, 0), c);
    AssertEquals('content 0,content 1', Joined(FLog));
  finally
    bmp.Free;
  end;
end;

function InkColumns(ABmp: TBitmap; const R: TRect; AInk: TColor; AFromX, AToX: Integer): Integer;
var
  x, y: Integer;
begin
  Result := 0;
  for x := AFromX to AToX do
    for y := R.Top to R.Bottom - 1 do
      if SampleAt(ABmp, x, y) = AInk then
      begin
        Inc(Result);
        Break;
      end;
end;

procedure TTyNavigationViewTest.TestSelectionStylesPaintTheIndicator;
var
  v: TViewAccess;
  bmp: TBitmap;
  r: TRect;
  accent: TColor;
begin
  v := TViewAccess(NewView(3));
  v.ItemIndex := 1;
  r := v.ItemRect(1);
  accent := TyColorToLCL(FCtl.Model.ResolveStyle('TyNavigationViewIndicator', 'pill', []).Background.Color);
  bmp := TBitmap.Create;
  try
    bmp.SetSize(v.Width, v.Height);
    v.SelectionStyle := nvssPill;
    v.Render(bmp);
    AssertTrue('pill: an accent bar at the item''s start',
      InkColumns(bmp, r, accent, r.Left, r.Left + 5) >= 2);
    AssertFalse('a short one', SampleAt(bmp, r.Left + 1, r.Top + 1) = accent);
    v.SelectionStyle := nvssBar;
    v.Render(bmp);
    AssertTrue('bar: full height', SampleAt(bmp, r.Left + 1, r.Top + 1) = accent);
    v.SelectionStyle := nvssFill;
    v.Render(bmp);
    AssertTrue('fill: the whole item in the accent', SampleAt(bmp, r.Right - 10,
      (r.Top + r.Bottom) div 2) = accent);
    v.ItemIndex := 0;
    v.SelectionStyle := nvssBar;
    v.Render(bmp);
    AssertEquals('no selection there, no bar', 0, InkColumns(bmp, r, accent, r.Left, r.Left + 5));
  finally
    bmp.Free;
  end;
end;

procedure TTyNavigationViewTest.TestRightToLeftPutsTheIndicatorOnTheRight;
var
  v: TViewAccess;
  bmp: TBitmap;
  r: TRect;
  accent: TColor;
begin
  v := TViewAccess(NewView(3));
  v.ItemIndex := 1;
  v.SelectionStyle := nvssBar;
  v.BiDiMode := bdRightToLeft;
  r := v.ItemRect(1);
  accent := TyColorToLCL(FCtl.Model.ResolveStyle('TyNavigationViewIndicator', 'bar', []).Background.Color);
  bmp := TBitmap.Create;
  try
    bmp.SetSize(v.Width, v.Height);
    v.Render(bmp);
    AssertTrue('at the reading start: the right', SampleAt(bmp, r.Right - 2, r.Top + 1) = accent);
    AssertFalse('not the left', SampleAt(bmp, r.Left + 1, r.Top + 1) = accent);
  finally
    bmp.Free;
  end;
end;

procedure TTyNavigationViewTest.TestTheFormFileKeepsItemsAndSelection;
var
  v, back: TTyNavigationView;
  page: TTyPanel;
  f2: TForm;
  ms, txt: TMemoryStream;
  lfm: string;
begin
  if GetClass('TTyNavigationView') = nil then RegisterClass(TTyNavigationView);
  if GetClass('TTyPanel') = nil then RegisterClass(TTyPanel);
  page := TTyPanel.Create(FForm);
  page.Name := 'Page';
  page.Parent := FForm;
  v := TTyNavigationView.Create(FForm);
  v.Name := 'Nav';
  v.Parent := FForm;
  with v.Items.Add do
  begin
    Caption := 'Home';
    Hint := 'Go home';
    Tag := 7;
    Control := page;
  end;
  with v.Items.Add do
  begin
    Caption := 'Mail';
    Enabled := False;
  end;
  v.ItemIndex := 0;
  v.Mode := nvmCompact;
  f2 := nil;
  ms := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    ms.WriteComponent(FForm);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    SetString(lfm, PChar(txt.Memory), txt.Size);
    AssertTrue('the items', Pos('Items = <', lfm) > 0);
    AssertTrue('the link', Pos('Control = Page', lfm) > 0);
    AssertEquals('defaults stay out', 0, Pos('Visible = True', lfm) + Pos('ImageIndex = -1', lfm));
    ms.Position := 0;
    f2 := TForm.CreateNew(nil);
    ms.ReadComponent(f2);
    back := f2.FindComponent('Nav') as TTyNavigationView;
    AssertEquals(2, back.Items.Count);
    AssertEquals('Go home', back.Items[0].Hint);
    AssertEquals(7, back.Items[0].Tag);
    AssertSame('the link came back', f2.FindComponent('Page'), back.Items[0].Control);
    AssertFalse(back.Items[1].Enabled);
    AssertEquals('the selection came back', 0, back.ItemIndex);
    AssertTrue(back.Mode = nvmCompact);
  finally
    f2.Free;
    txt.Free;
    ms.Free;
  end;
end;

initialization
  RegisterTest(TTyNavigationViewRulesTest);
  RegisterTest(TTyNavigationViewTest);
end.
