unit test.titlebar.secondary;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, TypInfo, Types, Controls, Forms, ExtCtrls, Graphics, Menus,
  fpcunit, testregistry, tyControls.Types, tyControls.PlatformWS, tyControls.Form,
  tyControls.WindowEffects;

type
  TSplitForm = class(TTyForm)
  public
    property Engine: TTyChromeEngine read FEngine;
    procedure Design(AValue: Boolean);
  end;

  TSplitBar = class(TTyTitleBar)
  protected
    procedure PopupWindowMenu(AMenu: TPopupMenu; const AScreenPt: TPoint); override;
  public
    Opened: TPopupMenu;
    AtPoint: TPoint;
    procedure Press(const P: TPoint; Twice: Boolean);
    procedure ReleasePress;
    procedure RightClick(const P: TPoint);
    procedure Relayout;
    procedure MoveOver(const P: TPoint);
  end;

  TSecondaryTitleBarTest = class(TTestCase)
  private
    F: TSplitForm;
    L, R: TPanel;
    A, B: TSplitBar;
    Asked, OtherAsked: Integer;
    procedure RefuseClose(Sender: TObject; var CanClose: Boolean);
    procedure RefuseOtherClose(Sender: TObject; var CanClose: Boolean);
    procedure MakeIcon;
    procedure Mac;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ChangingPrimaryTransfersButtonsAndKeepsSwitches;
    procedure StateIsDerivedAndDecorationCanOptOut;
    procedure WithNoPrimaryOrParentTheBarIsIndependent;
    procedure TemporaryRemovalPreservesTheAssociation;
    procedure MovingPrimaryToAnotherFormReleasesTheOldOne;
    procedure MovingTheContainingPanelTransfersOnlyOnce;
    procedure AnOrdinaryFormCannotKeepAnotherWindowsActions;
    procedure AMovedBarsCloseButtonClosesTheFormItIsOnNow;
    procedure AShownBarIsLetGoAsItsPanelMoves;
    procedure DeletingPrimaryReleasesSecondaries;
    procedure SecondaryUsesWindowMenuAtItsOwnCoordinates;
    procedure ACustomMenuAndHostControlsKeepTheirInput;
    procedure SecondaryUsesTheSameDragAndDoubleClick;
    procedure DisabledMaximizeAndCaptionActionApplyToBoth;
    procedure IconUsesThePrimaryClosePolicy;
    procedure EmptyIconCannotClose;
    procedure MacIconActsLikeCaptionEvenWithoutTrafficLights;
    procedure ADesignSurfaceOnlyPreviewsTheBars;
    procedure OnlyTheWindowsActualTopEdgeResizes;
    procedure PrimaryHeightChangeReachesAuxiliary;
    procedure MacButtonsStayAtWindowLeftWhenSidebarFolds;
    procedure MacShortSidebarReservesOnlyTheOverlap;
  end;

implementation

procedure TSplitForm.Design(AValue: Boolean);
begin
  SetDesigning(AValue);
end;

procedure TSplitBar.PopupWindowMenu(AMenu: TPopupMenu; const AScreenPt: TPoint);
begin
  Opened := AMenu;
  AtPoint := AScreenPt;
end;

procedure TSplitBar.Press(const P: TPoint; Twice: Boolean);
begin
  if Twice then
  begin
    MouseDown(mbLeft, [ssDouble], P.X, P.Y);
    DblClick;
  end
  else
    MouseDown(mbLeft, [], P.X, P.Y);
end;

procedure TSplitBar.ReleasePress;
begin
  MouseUp(mbLeft, [], 0, 0);
end;

procedure TSplitBar.RightClick(const P: TPoint);
var
  handled: Boolean;
begin
  handled := False;
  DoContextPopup(P, handled);
end;

procedure TSplitBar.Relayout;
begin
  LayoutButtons;
end;

procedure TSplitBar.MoveOver(const P: TPoint);
begin
  MouseMove([], P.X, P.Y);
end;

procedure TSecondaryTitleBarTest.SetUp;
begin
  TyResetTestPlatform;
  TyTestPlatform.Active := True;
  TyTestPlatform.Traits := [];
  TyTestPlatform.DoubleClick := tdcMaximize;
  F := TSplitForm.CreateNew(nil);
  F.SetBounds(50, 50, 800, 500);
  L := TPanel.Create(F);
  L.BevelOuter := bvNone;
  L.Parent := F;
  L.SetBounds(0, 0, 240, 480);
  R := TPanel.Create(F);
  R.BevelOuter := bvNone;
  R.Parent := F;
  R.SetBounds(245, 0, 555, 480);
  A := TSplitBar.Create(F);  // the first insertion is initially the primary
  A.Parent := L;
  B := TSplitBar.Create(F);
  B.Parent := R;
  F.TitleBar := B;
  F.OnCloseQuery := @RefuseClose;
  Asked := 0;
  OtherAsked := 0;
end;

procedure TSecondaryTitleBarTest.TearDown;
begin
  F.Free;
  TyResetTestPlatform;
end;

procedure TSecondaryTitleBarTest.RefuseClose(Sender: TObject; var CanClose: Boolean);
begin
  Inc(Asked);
  CanClose := False;
end;

procedure TSecondaryTitleBarTest.RefuseOtherClose(Sender: TObject; var CanClose: Boolean);
begin
  Inc(OtherAsked);
  CanClose := False;
end;

type
  TCaptionButtonAccess = class(TTyCaptionButton);

{ What a click on a caption button runs (TControl.Click, which the button overrides). }
procedure ClickButton(AButton: TTyCaptionButton);
begin
  TCaptionButtonAccess(AButton).Click;
end;

procedure TSecondaryTitleBarTest.MakeIcon;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.SetSize(16, 16);
    bmp.Canvas.Brush.Color := clBlue;
    bmp.Canvas.FillRect(Rect(0, 0, 16, 16));
    A.Icon.Assign(bmp);
  finally
    bmp.Free;
  end;
  A.ShowIcon := True;
end;

procedure TSecondaryTitleBarTest.Mac;
begin
  TyTestPlatform.Traits := [ftrModalMove, ftrNativeResize, ftrNativeZoom, ftrSystemButtons];
  TyTestPlatform.ButtonGroup.Size.cx := 54;
  TyTestPlatform.ButtonGroup.Size.cy := 16;
  TyTestPlatform.ButtonGroup.Inset := 7;
  B.MacTrafficLights := False;
  B.MacTrafficLights := True;
end;

procedure TSecondaryTitleBarTest.ChangingPrimaryTransfersButtonsAndKeepsSwitches;
begin
  AssertFalse('no secondary cluster', A.CloseButton.Visible or A.MaxButton.Visible or A.MinButton.Visible);
  AssertEquals('no reserved cluster', 0, A.CaptionLayout.Band.Width);
  AssertTrue(B.CloseButton.Visible);
  A.ShowMinimize := False;
  F.TitleBar := A;
  AssertTrue(A.CloseButton.Visible);
  AssertFalse(A.MinButton.Visible);
  AssertFalse(B.CloseButton.Visible);
  F.TitleBar := B;
  AssertTrue(B.MinButton.Visible);
  AssertFalse(A.ShowMinimize);
end;

procedure TSecondaryTitleBarTest.StateIsDerivedAndDecorationCanOptOut;
var
  p: PPropInfo;
begin
  p := GetPropInfo(A, 'Secondary');
  AssertTrue('published', p <> nil);
  AssertTrue('read only', p^.SetProc = nil);
  AssertFalse('never streamed', IsStoredProp(A, p));
  AssertTrue(GetOrdProp(A, p) <> 0);
  AssertEquals(0, GetOrdProp(B, p));
  SetOrdProp(A, 'AutoSecondary', 0);
  AssertEquals(0, GetOrdProp(A, p));
  AssertTrue(A.CloseButton.Visible);
  A.Press(Point(12, 16), False);
  AssertFalse(F.Engine.Dragging);
  SetOrdProp(A, 'AutoSecondary', 1);
  AssertTrue(GetOrdProp(A, p) <> 0);
  AssertFalse(A.CloseButton.Visible);
end;

procedure TSecondaryTitleBarTest.WithNoPrimaryOrParentTheBarIsIndependent;
begin
  A.Parent := nil;
  AssertTrue(A.CloseButton.Visible);
  A.Parent := L;
  AssertFalse(A.CloseButton.Visible);
  F.TitleBar := nil;
  AssertTrue(A.CloseButton.Visible);
  AssertTrue(B.CloseButton.Visible);
  A.Press(Point(14, 16), True);
  AssertFalse(F.Engine.Maximized);
end;

procedure TSecondaryTitleBarTest.TemporaryRemovalPreservesTheAssociation;
var
  i: Integer;
begin
  F.Design(True);
  try
    for i := 1 to 6 do
    begin
      B.Parent := nil;
      AssertTrue(F.TitleBar = B);
      B.Parent := R;
      AssertTrue(B.Visible and B.CloseButton.Visible);
      AssertTrue(A.Secondary and not A.CloseButton.Visible);
    end;
  finally
    F.Design(False);
  end;
end;

procedure TSecondaryTitleBarTest.MovingPrimaryToAnotherFormReleasesTheOldOne;
var
  other: TSplitForm;
begin
  other := TSplitForm.CreateNew(nil);
  try
    B.Parent := nil;
    B.Parent := other;
    AssertTrue('previous association released', F.TitleBar = nil);
    AssertFalse(A.Secondary);
    other.TitleBar := B;
    F.TitleBar := nil;
    AssertTrue(Assigned(B.MaxButton.OnClick));
    B.Press(Point(60, 16), True);
    AssertTrue(other.Engine.Maximized);
    AssertFalse(F.Engine.Maximized);
  finally
    other.Free;
  end;
end;

procedure TSecondaryTitleBarTest.MovingTheContainingPanelTransfersOnlyOnce;
var
  other: TSplitForm;
begin
  other := TSplitForm.CreateNew(nil);
  try
    R.Parent := other;
    other.TitleBar := B;
    AssertTrue(F.TitleBar = nil);
    AssertTrue(other.TitleBar = B);
    F.TitleBar := A;
    AssertTrue(Assigned(B.CloseButton.OnClick));
    AssertFalse(B.Secondary);
  finally
    other.Free;
  end;
end;

procedure TSecondaryTitleBarTest.AnOrdinaryFormCannotKeepAnotherWindowsActions;
var
  plain: TForm;
  rejected: Boolean;
begin
  plain := TForm.CreateNew(nil);
  try
    B.Parent := plain;
    AssertTrue(F.TitleBar = nil);
    AssertFalse(Assigned(B.CloseButton.OnClick));
    rejected := False;
    try
      F.TitleBar := B;   // ownership alone cannot override a live parent
    except
      on EInvalidOperation do rejected := True;
    end;
    AssertTrue(rejected);
  finally
    plain.Free;
  end;
end;

procedure TSecondaryTitleBarTest.AMovedBarsCloseButtonClosesTheFormItIsOnNow;
var
  other: TSplitForm;
begin
  // #328. Red if the panel holding F's title bar moves to another form and the bar's close
  // button still closes F: F let go of the bar only at the bar's next layout, and an ancestor's
  // move reaches no method of the bar's. Nothing here has a window, so no layout runs.
  other := TSplitForm.CreateNew(nil);
  try
    other.OnCloseQuery := @RefuseOtherClose;
    R.Parent := other;
    ClickButton(B.CloseButton);
    AssertEquals('the form the bar came from is not asked to close', 0, Asked);
    AssertEquals('the form it is on now is', 1, OtherAsked);
    AssertTrue('F let go of it', F.TitleBar = nil);
    AssertTrue('and the form it is on now took it', other.TitleBar = B);
    ClickButton(B.MaxButton);
    AssertFalse('the max button: not F''s window', F.Engine.Maximized);
    AssertTrue('but the one it is on now', other.Engine.Maximized);
  finally
    other.Free;
  end;
end;

procedure TSecondaryTitleBarTest.AShownBarIsLetGoAsItsPanelMoves;
var
  other: TSplitForm;
begin
  // #328. Red if a bar on shown forms, let go by F as its windows are made again under the new
  // form (the LCL destroys a moved control's windows and makes them again in the new place, and
  // the bar lays itself out then), is left without a form to act on: the new form, which has no
  // bar of its own, takes it.
  other := TSplitForm.CreateNew(nil);
  try
    other.SetBounds(100, 100, 600, 400);
    F.Show;
    other.Show;
    Application.ProcessMessages;
    AssertTrue('setup: the bar has a window', B.HandleAllocated);
    R.Parent := other;
    AssertTrue('the bar''s window is made again under the new form', B.HandleAllocated);
    AssertTrue('F let go of it at once', F.TitleBar = nil);
    AssertTrue('the form it is on now took it', other.TitleBar = B);
  finally
    other.Free;
    F.Hide;
    Application.ProcessMessages;
  end;
end;

procedure TSecondaryTitleBarTest.DeletingPrimaryReleasesSecondaries;
begin
  FreeAndNil(B);
  AssertTrue(F.TitleBar = nil);
  AssertTrue(A.CloseButton.Visible);
  A.Press(Point(40, 16), False);
  AssertFalse(F.Engine.Dragging);
end;

procedure TSecondaryTitleBarTest.SecondaryUsesWindowMenuAtItsOwnCoordinates;
var
  p: TPoint;
begin
  p := Point(29, 15);
  AssertTrue(A.DefaultWindowMenu = B.DefaultWindowMenu);
  A.RightClick(p);
  AssertTrue(A.Opened = B.DefaultWindowMenu);
  AssertTrue(A.AtPoint = A.ClientToScreen(p));
  B.ShowMaximize := False;
  AssertFalse(A.DefaultWindowMenu.Items[TyWindowMenuMaximizeIndex].Enabled);
  A.DefaultWindowMenu.Items[TyWindowMenuCloseIndex].Click;
  AssertEquals(1, Asked);
end;

procedure TSecondaryTitleBarTest.ACustomMenuAndHostControlsKeepTheirInput;
var
  child: TPanel;
begin
  child := TPanel.Create(F);
  child.Parent := A;
  child.SetBounds(30, 7, 50, 19);
  A.RightClick(Point(40, 12));
  AssertTrue(A.Opened = nil);
  B.PopupMenu := TPopupMenu.Create(F);
  AssertTrue(A.WindowMenu = B.PopupMenu);
  A.PopupMenu := TPopupMenu.Create(F);
  AssertTrue(A.WindowMenu = A.PopupMenu);
end;

procedure TSecondaryTitleBarTest.SecondaryUsesTheSameDragAndDoubleClick;
begin
  A.Press(Point(65, 15), False);
  AssertTrue(F.Engine.Dragging);
  A.ReleasePress;
  AssertFalse(F.Engine.Dragging);
  A.Press(Point(65, 15), True);
  AssertTrue(F.Engine.Maximized);
  AssertTrue(A.DefaultWindowMenu.Items[TyWindowMenuRestoreIndex].Enabled);
  A.Press(Point(65, 15), True);
  AssertFalse(F.Engine.Maximized);
end;

procedure TSecondaryTitleBarTest.DisabledMaximizeAndCaptionActionApplyToBoth;
begin
  B.ShowMaximize := False;
  A.Press(Point(23, 15), True);
  AssertFalse(F.Engine.Maximized);
  B.ShowMaximize := True;
  F.CaptionAction := tcaNone;
  A.Press(Point(23, 15), True);
  AssertFalse(F.Engine.Maximized);
  F.CaptionAction := tcaRollUp;
  A.Press(Point(23, 15), True);
  AssertTrue(F.RolledUp);
end;

procedure TSecondaryTitleBarTest.IconUsesThePrimaryClosePolicy;
var
  p: TPoint;
begin
  MakeIcon;
  p := A.CaptionLayout.Icon.CenterPoint;
  A.Press(p, False);
  AssertTrue(A.Opened = B.DefaultWindowMenu);
  AssertFalse(F.Engine.Dragging);
  A.Press(p, True);
  AssertEquals(1, Asked);
  B.ShowClose := False;
  A.Press(p, True);
  AssertEquals(1, Asked);
  AssertFalse(F.Engine.Maximized);
end;

procedure TSecondaryTitleBarTest.EmptyIconCannotClose;
var
  saved: TIcon;
begin
  saved := TIcon.Create;
  saved.Assign(Application.Icon);
  try
    Application.Icon.Clear;
    F.Icon.Clear;
    B.ShowIcon := True;
    AssertTrue('empty slot', B.EffectiveIcon = nil);
    B.Press(B.CaptionLayout.Icon.CenterPoint, True);
    AssertEquals(0, Asked);
    AssertTrue(F.Engine.Maximized);
  finally
    Application.Icon.Assign(saved);
    saved.Free;
  end;
end;

procedure TSecondaryTitleBarTest.MacIconActsLikeCaptionEvenWithoutTrafficLights;
begin
  Mac;
  B.MacTrafficLights := False;
  MakeIcon;
  A.Press(A.CaptionLayout.Icon.CenterPoint, False);
  AssertTrue(A.Opened = nil);
  AssertTrue(F.Engine.Dragging);
  A.ReleasePress;
  A.Press(A.CaptionLayout.Icon.CenterPoint, True);
  AssertEquals('zoom requested', 1, TyTestPlatform.ZoomRequests);
  AssertEquals(0, Asked);
end;

procedure TSecondaryTitleBarTest.ADesignSurfaceOnlyPreviewsTheBars;
begin
  F.Design(True);
  try
    F.TitleBar := A;
    F.TitleBar := B;
    AssertFalse(A.CloseButton.Visible);
    A.Press(Point(20, 15), True);
    AssertFalse(F.Engine.Maximized);
    AssertFalse(F.Engine.Dragging);
  finally
    F.Design(False);
  end;
end;

procedure TSecondaryTitleBarTest.OnlyTheWindowsActualTopEdgeResizes;
begin
  {$IFDEF LCLWin32}
  L.Top := 60;
  A.MoveOver(Point(40, 2));
  AssertTrue('a nested header is not a window edge', A.Cursor <> crSizeNS);
  L.Top := 0;
  A.MoveOver(Point(40, 2));
  AssertEquals(crSizeNS, A.Cursor);
  {$ENDIF}
end;

procedure TSecondaryTitleBarTest.PrimaryHeightChangeReachesAuxiliary;
begin
  B.Height := 49;
  AssertEquals(B.Height, A.Height);
end;

procedure TSecondaryTitleBarTest.MacButtonsStayAtWindowLeftWhenSidebarFolds;
begin
  Mac;
  MakeIcon;
  B.Relayout;
  AssertEquals(7, TyTestPlatform.LastPlacement.Left);
  AssertEquals(54, A.CaptionLayout.SystemButtons.Width);
  AssertTrue(A.CaptionLayout.Icon.Left >= 61);
  AssertEquals(0, B.CaptionLayout.SystemButtons.Width);
  L.Hide;
  R.SetBounds(0, 0, 800, R.Height);
  B.Relayout;
  AssertEquals(7, TyTestPlatform.LastPlacement.Left);
  AssertEquals(54, B.CaptionLayout.SystemButtons.Width);
  AssertTrue(B.CaptionLayout.Content.Left >= 61);
  R.SetBounds(245, 0, 555, R.Height);
  L.Show;
  A.Relayout;
  AssertEquals(0, B.CaptionLayout.SystemButtons.Width);
  AssertEquals(7, TyTestPlatform.LastPlacement.Left);
end;

procedure TSecondaryTitleBarTest.MacShortSidebarReservesOnlyTheOverlap;
begin
  Mac;
  L.Width := 32;
  A.Width := 32;   // a handle-free LCL panel has not aligned its children yet
  R.Left := 35;
  B.Relayout;
  AssertEquals(7, TyTestPlatform.LastPlacement.Left);
  AssertEquals('no room on the left (bar width ' + IntToStr(A.Width) + ')', 0, A.CaptionLayout.Content.Width);
  AssertTrue('right pane avoids the remainder', R.Left + B.CaptionLayout.Content.Left >= 61);
  B.MacTrafficLights := False;
  AssertEquals(0, A.CaptionLayout.SystemButtons.Width);
  AssertTrue(B.CloseButton.Visible);
  AssertFalse(A.CloseButton.Visible);
end;

initialization
  RegisterTest(TSecondaryTitleBarTest);

end.
