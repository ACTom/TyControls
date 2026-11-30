unit test.toolbar.dropdownpopover;
{$mode objfpc}{$H+}
{ #296. A popover as a tool button's drop-down (TTyToolButton.DropdownPopover).

  The load-bearing rule is the toggle: a press on the button while its popover is up closes it
  and does NOT open it again. The popover closes itself on a click outside it, and the button
  is outside it, so the order the real events come in decides everything. On a desktop the
  popup window loses the activation FIRST -- before the press is delivered to the control
  under the pointer (TTyCustomPopover.PointerPressedOn says so) -- then come MouseDown,
  MouseUp and Click. The tests drive exactly that order, headlessly: the window's own
  OnDeactivate, then the button's MouseDown / MouseUp / Click. Where the pointer is and whether
  the window has the activation are answered by the test popover (TPopHeadless), and showing
  it places it without a window on screen (BeginShowing), so nothing pops up on the desktop. }
interface
uses
  Classes, SysUtils, Types, TypInfo, fpcunit, testregistry, Forms, Controls, Graphics, LCLType,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Base, tyControls.Button, tyControls.Menu,
  tyControls.Popover, tyControls.GlyphButtons, tyControls.ToolBar, tyControls.Controller,
  test.danglingrefs;   // BeginPoison / EndPoison: a freed button must not be called

type
  { The popover with its desktop questions answered by the test. }
  TPopHeadless = class(TTyPopover)
  protected
    function PointerPressedOn(AControl: TControl): Boolean; override;
    function WindowActive: Boolean; override;
    procedure ActivateWindow; override;
    function CanDriveAnimation: Boolean; override;
    { Everything a real ShowFor does except putting the window on the desktop. }
    procedure ShowPopupWindow; override;
  public
    PressOn: TControl;   // the control the pointer is pressed on (nil: somewhere else)
    Active: Boolean;     // the popup window has the activation
    { Show it for AControl the way ShowFor does, minus the window on screen. }
    procedure ShowHeadless(AControl: TControl);
    { What LCL does when the popup window loses the activation. }
    procedure Deactivate;
    { The click that was let through is over (what a running application does by itself). }
    procedure Settle;
    function PressWaiting: Boolean;
    function Win: TForm;
  end;

  { The tool button with its popover shown headlessly, and its protected input reachable. }
  TDropTool = class(TTyToolButton)
  protected
    procedure ShowDropdownPopover; override;
  public
    Shown: Integer;      // how often the button asked for its popover to be shown
    procedure Press(AX, AY: Integer);
    { Mouse up at (AX, AY); a release on the button is followed by its Click, as LCL does. }
    procedure Release(AX, AY: Integer);
    procedure Key(AKey: Word; AShift: TShiftState);
    procedure KeyDownForTest(var AKey: Word; AShift: TShiftState);
    function States: TTyStateSet;
    procedure PaintTo(ACanvas: TCanvas);
  end;

  { The free-notification links between a tool button and the popover it drops, when the popover
    ALSO refers to the button (its Target) or two buttons share one popover. Every free runs under
    poisoned frees and is followed by a use of the survivor, so a dangling reference faults.
    Nothing has an owner: an owner tells every component it owns of each one that goes, which
    would hide a cut link. }
  TToolButtonPopoverLinkTest = class(TTestCase)
  published
    procedure TestTargetThenDropdownClearedThenButtonFreed;
    procedure TestTargetThenDropdownReassignedThenButtonFreed;
    procedure TestDropdownThenTargetClearedThenPopoverFreed;
    procedure TestDropdownThenTargetThenBothClearedThenEachFreed;
    procedure TestPopoverFreedFirstWithBothReferences;
    procedure TestButtonFreedFirstWithBothReferences;
    procedure TestTwoButtonsShareOnePopover;
  end;

  TToolButtonDropdownPopoverTest = class(TTestCase)
  private
    FForm: TForm;
    FBtn: TDropTool;
    FPop: TPopHeadless;
    FClicks: Integer;
    FArrowClicks: Integer;
    FKeyDowns: Integer;
    procedure CountKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure CountClick(Sender: TObject);
    procedure CountArrowClick(Sender: TObject);
    { A whole press and release in the arrow zone / the main area, preceded -- when the popover
      is up and the pointer is on the button -- by the deactivation that comes first. }
    procedure ClickAt(AX: Integer);
    function ArrowX: Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestPublishedAndNotOwned;
    procedure TestArrowShowsThePopoverForTheButton;
    procedure TestButtonDropShowsItOnTheWholeFace;
    procedure TestMenuComesFirstThenPopoverThenTheEvent;
    procedure TestPlainButtonIgnoresIt;
    procedure TestPressWhileUpClosesAndDoesNotReopen;
    procedure TestTheNextPressOpensItAgain;
    procedure TestPressOnTheMainAreaClosesItAndClicks;
    procedure TestPressElsewhereStillDismisses;
    procedure TestReleaseOffTheButtonDismissesWhenTheClickIsOver;
    procedure TestPressDecidedAtMouseDown;
    procedure TestKeyboardToggles;
    procedure TestAltDownDoesWhatTheArrowDoes;
    procedure TestRealShowForPathWithAHandle;
    procedure TestShownForIsWhomItIsUpFor;
    procedure TestSharedPopoverMovesToTheButtonPressed;
    procedure TestSharedPopoverMovesByKeyboard;
    procedure TestPressedLookWhileUp;
    procedure TestArrowZoneDrawnPressedWhileUp;
    procedure TestFreeingThePopoverClearsTheProperty;
    procedure TestFreeingTheButtonUnregisters;
    procedure TestFreeingTheButtonUnregistersEvenAfterTargetCleared;
    procedure TestObserverHookLeavesOnShowAndOnHideToTheHost;
    procedure TestStreamsByNameInAForm;
    procedure TestPrimaryClickIsTheOneOrdinaryClick;
  end;

  { A tool button that counts its ordinary clicks (PrimaryClick) and may swallow them. }
  TPrimaryTool = class(TDropTool)
  protected
    procedure PrimaryClick; override;
  public
    Primary: Integer;
    Swallow: Boolean;
  end;

implementation

const
  BtnW = 60;
  BtnH = 24;
  CTheme =
    ':root { --drop-arrow-width: 18px; }'
    + ' TyButton { background: #FFFFFF; color: #202020; border-width: 0; border-radius: 0;'
    + ' padding: 3px 4px; font-size: 12px; }'
    + ' TyButton:active { background: #3060C0; color: #FFFFFF; }';

{ ---- TPopHeadless ---- }

function TPopHeadless.PointerPressedOn(AControl: TControl): Boolean;
begin
  Result := (AControl <> nil) and (AControl = PressOn);
end;

function TPopHeadless.WindowActive: Boolean;
begin
  Result := Active;
end;

procedure TPopHeadless.ActivateWindow;
begin
  // No window on screen to bring forward.
end;

function TPopHeadless.CanDriveAnimation: Boolean;
begin
  Result := False;   // no fade-out: a hide is over at once
end;

procedure TPopHeadless.ShowPopupWindow;
begin
  Active := True;   // what showing it would do: it takes the activation
end;

procedure TPopHeadless.ShowHeadless(AControl: TControl);
begin
  if AControl = nil then
    BeginShowing(Rect(100, 100, 140, 124), Rect(0, 0, 1920, 1040), 96)
  else
    BeginShowing(Rect(100, 100, 100 + AControl.Width, 100 + AControl.Height),
      Rect(0, 0, 1920, 1040), 96);
  Active := True;   // a shown popover has the activation
end;

procedure TPopHeadless.Deactivate;
begin
  Active := False;
  PopupWindow.OnDeactivate(PopupWindow);
end;

procedure TPopHeadless.Settle;
begin
  SettleTargetPress;
end;

function TPopHeadless.Win: TForm;
begin
  Result := PopupWindow;
end;

function TPopHeadless.PressWaiting: Boolean;
begin
  Result := TargetPressPending;
end;

{ ---- TDropTool ---- }

procedure TDropTool.ShowDropdownPopover;
begin
  Inc(Shown);
  // The real ShowFor; only the window's going on the desktop is left out (TPopHeadless).
  DropdownPopover.ShowFor(Self);
end;

procedure TDropTool.Press(AX, AY: Integer);
begin
  MouseDown(mbLeft, [], AX, AY);
end;

procedure TDropTool.Release(AX, AY: Integer);
begin
  MouseUp(mbLeft, [], AX, AY);
  if (AX >= 0) and (AY >= 0) and (AX < Width) and (AY < Height) then
    Click;
end;

procedure TDropTool.Key(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
  k := AKey;
  KeyUp(k, AShift);
end;

procedure TDropTool.KeyDownForTest(var AKey: Word; AShift: TShiftState);
begin
  KeyDown(AKey, AShift);
end;

function TDropTool.States: TTyStateSet;
begin
  Result := CurrentStates;
end;

procedure TDropTool.PaintTo(ACanvas: TCanvas);
begin
  RenderTo(ACanvas, Rect(0, 0, Width, Height), 96);
end;

{ ---- fixture ---- }

procedure TToolButtonDropdownPopoverTest.SetUp;
begin
  FClicks := 0;
  FArrowClicks := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 300, 200);
  FBtn := TDropTool.Create(FForm);
  FBtn.Parent := FForm;
  FBtn.Style := tbsDropDown;
  FBtn.Caption := 'A';
  FBtn.SetBounds(10, 10, BtnW, BtnH);
  FBtn.OnClick := @CountClick;
  FBtn.OnArrowClick := @CountArrowClick;
  FPop := TPopHeadless.Create(FForm);
  FPop.Content := nil;
  FPop.AnimationsEnabled := False;
  FBtn.DropdownPopover := FPop;
end;

{ Turns red when the button's own ShowDropdownPopover (the drop-down tests override it) does
  not show the popover for the button once it has a window, or shows one before it has. The
  popover is TPopHeadless only in that its window is not put on the desktop (ShowPopupWindow);
  the form is never shown. }
procedure TToolButtonDropdownPopoverTest.TestRealShowForPathWithAHandle;
var
  b: TTyToolButton;
  ppos: TPoint;
begin
  b := TTyToolButton.Create(FForm);
  b.Parent := FForm;
  b.Style := tbsButtonDrop;
  b.SetBounds(120, 40, BtnW, BtnH);
  b.DropdownPopover := FPop;
  AssertTrue('no window yet: the decision is made', b.CheckDropdown);
  AssertFalse('and nothing is shown', FPop.Showing);
  b.HandleNeeded;
  AssertTrue('with a window it drops', b.CheckDropdown);
  AssertTrue('the popover is up', FPop.Showing);
  AssertTrue('for the button', FPop.ShownFor = b);
  ppos := b.ClientToScreen(Point(0, b.Height));
  AssertTrue(Format('placed under the button (%d,%d) / window at (%d,%d)',
    [ppos.X, ppos.Y, FPop.Win.Left, FPop.Win.Top]),
    (FPop.Win.Top >= ppos.Y) and (Abs(FPop.Win.Left + FPop.Win.Width div 2 - (ppos.X + BtnW div 2)) <= 2));
  FPop.Hide;
end;

{ Turns red when the popover does not say whom it is up for: ShowFor's control while Showing,
  nil when down or put up by ShowAt alone. }
procedure TToolButtonDropdownPopoverTest.TestShownForIsWhomItIsUpFor;
var
  other: TDropTool;
begin
  other := TDropTool.Create(FForm);
  other.Parent := FForm;
  other.SetBounds(100, 10, BtnW, BtnH);
  AssertTrue('down: nobody', FPop.ShownFor = nil);
  FPop.ShowFor(FBtn);
  AssertTrue('up for the button', FPop.ShownFor = FBtn);
  FPop.ShowFor(other);
  AssertTrue('moved to the other', FPop.ShownFor = other);
  FPop.Hide;
  AssertTrue('down: nobody again', FPop.ShownFor = nil);
  FPop.ShowAt(Rect(0, 0, 10, 10));
  AssertTrue('put up at a rect: nobody', FPop.ShownFor = nil);
  FPop.Hide;
  FPop.ShowFor(other);
  FreeAndNil(other);
  AssertTrue('a control freed while it is up for it is let go', FPop.ShownFor = nil);
end;

{ Turns red when a press on the second of two buttons sharing a popover, while it is up for the
  first, only closes it (the second needed another press) -- or when the first keeps its
  pressed look after the popover moved. }
procedure TToolButtonDropdownPopoverTest.TestSharedPopoverMovesToTheButtonPressed;
var
  b: TDropTool;

  procedure PressOn(T: TDropTool);
  begin
    if FPop.Showing then
    begin
      FPop.PressOn := T;
      FPop.Deactivate;
    end;
    T.Press(T.Width - 3, BtnH div 2);
    T.Release(T.Width - 3, BtnH div 2);
    FPop.PressOn := nil;
  end;

begin
  FBtn.Style := tbsButtonDrop;
  b := TDropTool.Create(FForm);
  b.Parent := FForm;
  b.Style := tbsButtonDrop;
  b.SetBounds(100, 10, BtnW, BtnH);
  b.DropdownPopover := FPop;

  PressOn(FBtn);
  AssertTrue('A: up for A', FPop.Showing and (FPop.ShownFor = FBtn));
  AssertTrue('A looks pressed', tysActive in FBtn.States);
  AssertFalse('B does not', tysActive in b.States);

  PressOn(b);
  AssertTrue('B: up for B at the first press', FPop.Showing and (FPop.ShownFor = b));
  AssertEquals('B showed it', 1, b.Shown);
  AssertFalse('A''s pressed look went with it', tysActive in FBtn.States);
  AssertTrue('B looks pressed', tysActive in b.States);

  PressOn(FBtn);
  AssertTrue('A again: up for A', FPop.Showing and (FPop.ShownFor = FBtn));
  AssertEquals('A showed it twice', 2, FBtn.Shown);

  PressOn(FBtn);
  AssertFalse('A once more: closed', FPop.Showing);
  AssertEquals('and not reopened', 2, FBtn.Shown);
end;

{ The same by keyboard: Alt+Down on the other button moves the popover to it. }
procedure TToolButtonDropdownPopoverTest.TestSharedPopoverMovesByKeyboard;
var
  b: TDropTool;
begin
  b := TDropTool.Create(FForm);
  b.Parent := FForm;
  b.Style := tbsDropDown;
  b.SetBounds(100, 10, BtnW, BtnH);
  b.DropdownPopover := FPop;
  FBtn.Key(VK_DOWN, [ssAlt]);
  AssertTrue('up for A', FPop.ShownFor = FBtn);
  b.Key(VK_DOWN, [ssAlt]);
  AssertTrue('Alt+Down on B: up for B', FPop.Showing and (FPop.ShownFor = b));
  FBtn.Key(VK_DOWN, [ssAlt]);
  AssertTrue('Alt+Down on A: up for A', FPop.Showing and (FPop.ShownFor = FBtn));
  FBtn.Key(VK_DOWN, [ssAlt]);
  AssertFalse('Alt+Down on A again: closed', FPop.Showing);
end;

procedure TToolButtonDropdownPopoverTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TToolButtonDropdownPopoverTest.CountClick(Sender: TObject);
begin
  Inc(FClicks);
end;

procedure TToolButtonDropdownPopoverTest.CountArrowClick(Sender: TObject);
begin
  Inc(FArrowClicks);
end;

function TToolButtonDropdownPopoverTest.ArrowX: Integer;
begin
  Result := FBtn.Width - 3;
end;

procedure TToolButtonDropdownPopoverTest.ClickAt(AX: Integer);
begin
  // The real order: the activation leaves the popup first, then the press reaches the button.
  if (FPop <> nil) and FPop.Showing then
  begin
    FPop.PressOn := FBtn;
    FPop.Deactivate;
  end;
  FBtn.Press(AX, BtnH div 2);
  FBtn.Release(AX, BtnH div 2);
  if FPop <> nil then FPop.PressOn := nil;
end;

{ ---- tests ---- }

{ Turns red when DropdownPopover is not published, or the button owns / frees the popover. }
procedure TToolButtonDropdownPopoverTest.TestPublishedAndNotOwned;
var
  b: TTyToolButton;
  p: TTyPopover;
begin
  AssertTrue('published', IsPublishedProp(FBtn, 'DropdownPopover'));
  AssertTrue('it is the popover it was given', FBtn.DropdownPopover = FPop);
  p := TTyPopover.Create(nil);
  b := TTyToolButton.Create(nil);
  try
    b.DropdownPopover := p;
    FreeAndNil(b);
    AssertEquals('the popover outlives the button that dropped it', 'TTyPopover', p.ClassName);
  finally
    b.Free;
    p.Free;
  end;
end;

{ Turns red when an arrow click does not show the popover, or shows it and fires OnArrowClick /
  OnClick as well. }
procedure TToolButtonDropdownPopoverTest.TestArrowShowsThePopoverForTheButton;
begin
  ClickAt(ArrowX);
  AssertEquals('the arrow showed it once', 1, FBtn.Shown);
  AssertTrue('it is up', FPop.Showing);
  AssertEquals('instead of OnArrowClick', 0, FArrowClicks);
  AssertEquals('and the main click did not run', 0, FClicks);
  AssertTrue('a drop-down is CheckDropdown''s decision', FBtn.CheckDropdown);
end;

{ Turns red when tbsButtonDrop does not show the popover from anywhere on its face. }
procedure TToolButtonDropdownPopoverTest.TestButtonDropShowsItOnTheWholeFace;
begin
  FBtn.Style := tbsButtonDrop;
  ClickAt(5);
  AssertEquals('a press at the left edge shows it', 1, FBtn.Shown);
  AssertTrue('it is up', FPop.Showing);
end;

{ Turns red when the precedence is not DropdownMenu > DropdownPopover > OnArrowClick. }
procedure TToolButtonDropdownPopoverTest.TestMenuComesFirstThenPopoverThenTheEvent;
var
  m: TTyPopupMenu;
begin
  m := TTyPopupMenu.Create(FForm);
  FBtn.DropdownMenu := m;
  ClickAt(ArrowX);
  AssertTrue('the menu drops', FBtn.RequestedPopup);
  AssertEquals('and the popover does not', 0, FBtn.Shown);
  AssertEquals('nor the event', 0, FArrowClicks);

  FBtn.DropdownMenu := nil;
  ClickAt(ArrowX);
  AssertEquals('without a menu the popover', 1, FBtn.Shown);
  AssertEquals('still not the event', 0, FArrowClicks);
  FPop.Hide;

  FBtn.DropdownPopover := nil;
  ClickAt(ArrowX);
  AssertEquals('without either, OnArrowClick', 1, FArrowClicks);
  AssertFalse('and CheckDropdown says nothing drops', FBtn.CheckDropdown);
end;

{ Turns red when a tbsButton drops its DropdownPopover on a click. }
procedure TToolButtonDropdownPopoverTest.TestPlainButtonIgnoresIt;
begin
  FBtn.Style := tbsButton;
  ClickAt(ArrowX);
  ClickAt(5);
  AssertEquals('a plain button shows no popover', 0, FBtn.Shown);
  AssertEquals('it just clicks', 2, FClicks);
end;

{ THE rule. Turns red when the press that closes the popover opens it again: when the popover
  is let to dismiss itself on the deactivation that comes before the press (no observer anchor),
  or when the button decides from the state at Click instead of at mouse-down. }
procedure TToolButtonDropdownPopoverTest.TestPressWhileUpClosesAndDoesNotReopen;
begin
  ClickAt(ArrowX);
  AssertTrue('up', FPop.Showing);
  // Second press on the arrow: deactivation, down, up, click.
  FPop.PressOn := FBtn;
  FPop.Deactivate;
  AssertTrue('the deactivation that comes first leaves it up for the button', FPop.Showing);
  AssertTrue('waiting for the press to be over', FPop.PressWaiting);
  FBtn.Press(ArrowX, BtnH div 2);
  FBtn.Release(ArrowX, BtnH div 2);
  FPop.PressOn := nil;
  AssertFalse('the click closed it', FPop.Showing);
  AssertEquals('and did not show it again', 1, FBtn.Shown);
  AssertTrue('closed by the button, not as a click away', FPop.HideReason = phrCode);
  AssertFalse('nothing waits any more', FPop.PressWaiting);
  FPop.Settle;   // the settle the button-up queued finds nothing to do
  AssertFalse('and stays closed', FPop.Showing);
  AssertEquals('no OnArrowClick either', 0, FArrowClicks);
end;

{ Turns red when the closing click leaves something behind that keeps the next one from
  opening it. }
procedure TToolButtonDropdownPopoverTest.TestTheNextPressOpensItAgain;
begin
  ClickAt(ArrowX);
  ClickAt(ArrowX);
  AssertFalse('closed', FPop.Showing);
  ClickAt(ArrowX);
  AssertTrue('the next press opens it', FPop.Showing);
  AssertEquals('a second time', 2, FBtn.Shown);
  ClickAt(ArrowX);
  AssertFalse('and the one after closes it', FPop.Showing);
end;

{ Turns red when a press on the main area of a split button, with its popover up, leaves the
  popover up or swallows the main click. }
procedure TToolButtonDropdownPopoverTest.TestPressOnTheMainAreaClosesItAndClicks;
begin
  ClickAt(ArrowX);
  ClickAt(5);
  AssertFalse('a press on the main area closes it', FPop.Showing);
  AssertEquals('and runs the main click', 1, FClicks);
  AssertEquals('without showing it again', 1, FBtn.Shown);
end;

{ Turns red when the button's claim on presses reaches beyond itself: a press anywhere else
  still dismisses the popover at once. }
procedure TToolButtonDropdownPopoverTest.TestPressElsewhereStillDismisses;
begin
  ClickAt(ArrowX);
  FPop.PressOn := nil;   // somewhere else
  FPop.Deactivate;
  AssertFalse('dismissed', FPop.Showing);
  AssertTrue('as a click away', FPop.HideReason = phrClickOutside);
end;

{ Turns red when a press on the button that ends off it (no Click) leaves the popover up. }
procedure TToolButtonDropdownPopoverTest.TestReleaseOffTheButtonDismissesWhenTheClickIsOver;
begin
  ClickAt(ArrowX);
  FPop.PressOn := FBtn;
  FPop.Deactivate;
  FBtn.Press(ArrowX, BtnH div 2);
  FBtn.Release(ArrowX, BtnH * 3);   // dragged off: no Click
  FPop.Settle;
  AssertFalse('dismissed once the click is over', FPop.Showing);
  AssertTrue('as a click away', FPop.HideReason = phrClickOutside);
  ClickAt(ArrowX);
  AssertTrue('and the next press opens it', FPop.Showing);
end;

{ Turns red when the toggle is decided at Click rather than at mouse-down: a popover that went
  down between the press and the click (here: its host hid it) must not be reopened by a press
  that began while it was up. }
procedure TToolButtonDropdownPopoverTest.TestPressDecidedAtMouseDown;
begin
  ClickAt(ArrowX);
  FPop.PressOn := FBtn;
  FPop.Deactivate;
  FBtn.Press(ArrowX, BtnH div 2);
  FPop.Hide;                          // gone before the release
  FBtn.Release(ArrowX, BtnH div 2);
  AssertFalse('a press that began on an open popover does not reopen it', FPop.Showing);
  AssertEquals('shown once only', 1, FBtn.Shown);
end;

{ Turns red when Alt+Down does not toggle the drop-down from the keyboard, or Space / Enter on
  a tbsButtonDrop does not, or Space on a split button stops being its main click. }
procedure TToolButtonDropdownPopoverTest.TestKeyboardToggles;
begin
  FBtn.Key(VK_DOWN, [ssAlt]);
  AssertTrue('Alt+Down opens it', FPop.Showing);
  FBtn.Key(VK_DOWN, [ssAlt]);
  AssertFalse('Alt+Down again closes it', FPop.Showing);
  FBtn.Key(VK_SPACE, []);
  AssertFalse('Space on a split button is its main click', FPop.Showing);
  AssertEquals('which ran', 1, FClicks);

  FBtn.Style := tbsButtonDrop;
  FBtn.Key(VK_SPACE, []);
  AssertTrue('Space on a tbsButtonDrop opens it', FPop.Showing);
  FBtn.Key(VK_RETURN, []);
  AssertFalse('Enter closes it', FPop.Showing);
  AssertEquals('shown twice by Alt+Down and Space', 2, FBtn.Shown);
end;

procedure TToolButtonDropdownPopoverTest.CountKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  Inc(FKeyDowns);
end;

{ Turns red when Alt+Down is taken on a button with nothing to drop (it fired OnArrowClick and
  ate the key, which the host's OnKeyDown used to see), or when it does anything but what the
  click in the drop zone does for that style -- OnArrowClick on a tbsButtonDrop, which a click
  never fires, or no OnClick where a click fires one. Every style against a menu, a popover and
  neither. }
procedure TToolButtonDropdownPopoverTest.TestAltDownDoesWhatTheArrowDoes;
const
  STYLES: array[0..3] of TTyToolButtonStyle = (tbsButton, tbsCheck, tbsDropDown, tbsButtonDrop);
var
  si, what: Integer;
  m: TTyPopupMenu;
  k: Word;
  mClicks, mArrows, mShown: Integer;
  mMenu: Boolean;
  tag: string;
begin
  m := TTyPopupMenu.Create(FForm);
  FBtn.OnKeyDown := @CountKeyDown;
  for si := 0 to High(STYLES) do
    for what := 0 to 2 do   // 0 menu, 1 popover, 2 neither
    begin
      case what of
        0: tag := 'menu';
        1: tag := 'popover';
      else
        tag := 'neither';
      end;
      tag := Format('style %d, %s', [Ord(STYLES[si]), tag]);
      FBtn.Style := STYLES[si];
      FBtn.Down := False;
      if what = 0 then FBtn.DropdownMenu := m else FBtn.DropdownMenu := nil;
      if what = 1 then FBtn.DropdownPopover := FPop else FBtn.DropdownPopover := nil;
      // What the mouse does in the drop zone (the arrow of a split button, else the face).
      FClicks := 0; FArrowClicks := 0; FBtn.Shown := 0; FKeyDowns := 0;
      ClickAt(ArrowX);
      mClicks := FClicks; mArrows := FArrowClicks; mShown := FBtn.Shown;
      mMenu := FBtn.RequestedPopup;
      FPop.Hide;
      FBtn.Down := False;
      // And Alt+Down.
      FClicks := 0; FArrowClicks := 0; FBtn.Shown := 0; FKeyDowns := 0;
      k := VK_DOWN;
      FBtn.KeyDownForTest(k, [ssAlt]);
      if (STYLES[si] in [tbsDropDown, tbsButtonDrop]) and (what < 2) then
      begin
        AssertEquals(tag + ': handled, the key is taken', 0, k);
        AssertEquals(tag + ': and the host''s OnKeyDown does not see it', 0, FKeyDowns);
        AssertEquals(tag + ': OnClick as the click', mClicks, FClicks);
        AssertEquals(tag + ': OnArrowClick as the click', mArrows, FArrowClicks);
        AssertEquals(tag + ': the popover as the click', mShown, FBtn.Shown);
        AssertEquals(tag + ': the menu as the click', mMenu, FBtn.RequestedPopup);
        AssertTrue(tag + ': something dropped', (FBtn.Shown = 1) or FBtn.RequestedPopup);
      end
      else
      begin
        AssertEquals(tag + ': nothing to drop, the key is untouched', VK_DOWN, k);
        AssertEquals(tag + ': the host''s OnKeyDown sees it', 1, FKeyDowns);
        AssertEquals(tag + ': no OnArrowClick', 0, FArrowClicks);
        AssertEquals(tag + ': no OnClick', 0, FClicks);
        AssertEquals(tag + ': nothing shown', 0, FBtn.Shown);
      end;
      FPop.Hide;
    end;
end;

{ Turns red when a tbsButtonDrop is not drawn pressed (:active) while its popover is up, or
  stays pressed after it went down. }
procedure TToolButtonDropdownPopoverTest.TestPressedLookWhileUp;
begin
  FBtn.Style := tbsButtonDrop;
  AssertFalse('at rest not pressed', tysActive in FBtn.States);
  ClickAt(5);
  AssertTrue('pressed while up', tysActive in FBtn.States);
  FPop.Hide;
  AssertFalse('not after', tysActive in FBtn.States);
  FBtn.Enabled := False;
  FPop.ShowHeadless(FBtn);
  AssertFalse('a disabled button is only disabled', tysActive in FBtn.States);
end;

{ Turns red when a split button's arrow zone is not drawn in the :active background while its
  popover is up -- or the main area is too. }
procedure TToolButtonDropdownPopoverTest.TestArrowZoneDrawnPressedWhileUp;

  function Shot: TBGRABitmap;
  var
    bmp: TBitmap;
  begin
    bmp := TBitmap.Create;
    try
      bmp.PixelFormat := pf32bit;
      bmp.SetSize(FBtn.Width, FBtn.Height);
      FBtn.PaintTo(bmp.Canvas);
      Result := TBGRABitmap.Create(bmp);
    finally
      bmp.Free;
    end;
  end;

var
  ctl: TTyStyleController;
  img: TBGRABitmap;
  p: TBGRAPixel;
begin
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss(CTheme);
    FBtn.Controller := ctl;
    img := Shot;
    try
      p := img.GetPixel(FBtn.Width - 2, 2);
      AssertTrue('at rest the arrow zone is the button''s white', (p.red = 255) and (p.blue = 255));
    finally
      img.Free;
    end;
    ClickAt(ArrowX);
    img := Shot;
    try
      p := img.GetPixel(FBtn.Width - 2, 2);
      AssertTrue(Format('up: the arrow zone is :active (%d,%d,%d)', [p.red, p.green, p.blue]),
        (p.red = $30) and (p.green = $60) and (p.blue = $C0));
      p := img.GetPixel(2, 2);
      AssertTrue('the main area is not', (p.red = 255) and (p.green = 255) and (p.blue = 255));
      AssertFalse('nor is the button as a whole', tysActive in FBtn.States);
    finally
      img.Free;
    end;
    FPop.Hide;
    img := Shot;
    try
      p := img.GetPixel(FBtn.Width - 2, 2);
      AssertTrue('down again, white again', (p.red = 255) and (p.blue = 255));
    finally
      img.Free;
    end;
    FBtn.Controller := nil;
  finally
    ctl.Free;
  end;
end;

{ Turns red when the button keeps a reference to a freed popover (FreeNotification). }
procedure TToolButtonDropdownPopoverTest.TestFreeingThePopoverClearsTheProperty;
begin
  ClickAt(ArrowX);
  FreeAndNil(FPop);
  AssertTrue('the property is cleared', FBtn.DropdownPopover = nil);
  AssertFalse('not pressed any more', tysActive in FBtn.States);
  ClickAt(ArrowX);
  AssertEquals('an arrow click is OnArrowClick again', 1, FArrowClicks);
end;

{ Turns red when a freed button stays registered with the popover (it would be called after
  it is gone). }
procedure TToolButtonDropdownPopoverTest.TestFreeingTheButtonUnregisters;
begin
  ClickAt(ArrowX);
  FreeAndNil(FBtn);
  FPop.PressOn := nil;
  FPop.Hide;              // would call the freed button
  FPop.ShowHeadless(FForm);
  FPop.Deactivate;        // asks every observer for its anchor
  AssertFalse('the popover goes on working', FPop.Showing);
end;

{ Turns red when only the free-notification link takes the button off the popover's list: a
  host that made the button the popover's Target and then cleared it undid that link
  (RemoveFreeNotification works both ways), so the button has to unregister itself. }
procedure TToolButtonDropdownPopoverTest.TestFreeingTheButtonUnregistersEvenAfterTargetCleared;
begin
  { Owned by nothing: an owner tells every component it owns of each one that goes, which
    would take the button off the list whatever the button does. }
  FBtn.DropdownPopover := nil;
  FreeAndNil(FPop);
  FPop := TPopHeadless.Create(nil);
  try
    FBtn.DropdownPopover := FPop;
    FPop.Target := FBtn;
    FPop.Target := nil;
    ClickAt(ArrowX);
    AssertTrue('up', FPop.Showing);
    BeginPoison;   // a freed button read later reads poison, not its old fields
    try
      FreeAndNil(FBtn);
      FPop.Hide;
      FPop.ShowHeadless(FForm);
      FPop.Deactivate;
    finally
      EndPoison;
    end;
    AssertFalse('the popover goes on working', FPop.Showing);
  finally
    FreeAndNil(FPop);
  end;
end;

{ Turns red when the button takes the popover's OnShow / OnHide for itself. }
procedure TToolButtonDropdownPopoverTest.TestObserverHookLeavesOnShowAndOnHideToTheHost;
begin
  AssertFalse('OnShow is the host''s', Assigned(FPop.OnShow));
  AssertFalse('OnHide is the host''s', Assigned(FPop.OnHide));
  ClickAt(ArrowX);
  ClickAt(ArrowX);
  AssertFalse('still after a drop and a close (OnShow)', Assigned(FPop.OnShow));
  AssertFalse('still after a drop and a close (OnHide)', Assigned(FPop.OnHide));
end;

{ Turns red when DropdownPopover does not stream as a reference to the popover by name. }
procedure TToolButtonDropdownPopoverTest.TestStreamsByNameInAForm;
var
  src, dst: TForm;
  b: TTyToolButton;
  p: TTyPopover;
  ms: TMemoryStream;
begin
  RegisterClasses([TTyToolButton, TTyPopover]);
  src := TForm.CreateNew(nil);
  dst := TForm.CreateNew(nil);
  ms := TMemoryStream.Create;
  try
    src.Name := 'SrcForm';
    p := TTyPopover.Create(src);
    p.Name := 'PopColors';
    b := TTyToolButton.Create(src);
    b.Name := 'BtnColor';
    b.Parent := src;
    b.Style := tbsDropDown;
    b.DropdownPopover := p;
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    b := dst.FindComponent('BtnColor') as TTyToolButton;
    p := dst.FindComponent('PopColors') as TTyPopover;
    AssertNotNull('the button came back', b);
    AssertNotNull('the popover came back', p);
    AssertTrue('pointing at the new form''s popover', b.DropdownPopover = p);
  finally
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

{ ---- TToolButtonPopoverLinkTest ---- }

{ Turns red when SetDropdownPopover cuts the link the popover's Target still needs: the
  popover keeps a freed button as its Target. }
procedure TToolButtonPopoverLinkTest.TestTargetThenDropdownClearedThenButtonFreed;
var
  pop: TPopHeadless;
  btn: TTyToolButton;
begin
  pop := TPopHeadless.Create(nil);
  try
    btn := TTyToolButton.Create(nil);
    pop.Target := btn;
    btn.DropdownPopover := pop;
    btn.DropdownPopover := nil;
    BeginPoison;
    try
      btn.Free;
      AssertTrue('the popover heard its Target go', pop.Target = nil);
      pop.Show;   // inert without a Target; with a dangling one it would read the freed button
    finally
      EndPoison;
    end;
  finally
    pop.Free;
  end;
end;

{ Turns red when moving DropdownPopover to another popover cuts the old popover's Target link. }
procedure TToolButtonPopoverLinkTest.TestTargetThenDropdownReassignedThenButtonFreed;
var
  pop, other: TPopHeadless;
  btn: TTyToolButton;
begin
  pop := TPopHeadless.Create(nil);
  other := TPopHeadless.Create(nil);
  try
    btn := TTyToolButton.Create(nil);
    pop.Target := btn;
    btn.DropdownPopover := pop;
    btn.DropdownPopover := other;
    BeginPoison;
    try
      btn.Free;
      AssertTrue('the first popover heard its Target go', pop.Target = nil);
      other.ShowHeadless(nil);
      other.Hide;   // would call the freed button as an observer
    finally
      EndPoison;
    end;
  finally
    other.Free;
    pop.Free;
  end;
end;

{ Turns red when SetTarget cuts the link the button's DropdownPopover still needs: the button
  keeps a freed popover. }
procedure TToolButtonPopoverLinkTest.TestDropdownThenTargetClearedThenPopoverFreed;
var
  pop: TPopHeadless;
  btn: TDropTool;
begin
  btn := TDropTool.Create(nil);
  try
    btn.Style := tbsDropDown;
    btn.SetBounds(0, 0, 60, 24);
    pop := TPopHeadless.Create(nil);
    btn.DropdownPopover := pop;
    pop.Target := btn;
    pop.Target := nil;
    BeginPoison;
    try
      pop.Free;
      AssertTrue('the button heard its popover go', btn.DropdownPopover = nil);
      btn.Press(55, 10);
      btn.Release(55, 10);   // would drop a freed popover
      AssertEquals('nothing was shown', 0, btn.Shown);
    finally
      EndPoison;
    end;
  finally
    btn.Free;
  end;
end;

{ Turns red when letting go of both references leaves a link that points at a freed component
  -- or when it cuts one too early, in either order of freeing. }
procedure TToolButtonPopoverLinkTest.TestDropdownThenTargetThenBothClearedThenEachFreed;
var
  pop: TPopHeadless;
  btn: TTyToolButton;
  order: Integer;
begin
  for order := 0 to 1 do
  begin
    pop := TPopHeadless.Create(nil);
    btn := TTyToolButton.Create(nil);
    btn.DropdownPopover := pop;
    pop.Target := btn;
    if order = 0 then
    begin
      btn.DropdownPopover := nil;
      pop.Target := nil;
    end
    else
    begin
      pop.Target := nil;
      btn.DropdownPopover := nil;
    end;
    BeginPoison;
    try
      btn.Free;
      pop.ShowHeadless(nil);
      pop.Hide;
      pop.Free;
    finally
      EndPoison;
    end;
    AssertTrue(Format('order %d: nothing faulted', [order]), True);
  end;
end;

{ Turns red when a popover that is both dropped by and targeted at a button leaves the button
  pointing at it when freed first. }
procedure TToolButtonPopoverLinkTest.TestPopoverFreedFirstWithBothReferences;
var
  pop: TPopHeadless;
  btn: TTyToolButton;
begin
  btn := TTyToolButton.Create(nil);
  try
    pop := TPopHeadless.Create(nil);
    pop.Target := btn;
    btn.DropdownPopover := pop;
    BeginPoison;
    try
      pop.Free;
      AssertTrue('cleared', btn.DropdownPopover = nil);
      btn.Invalidate;
    finally
      EndPoison;
    end;
  finally
    btn.Free;
  end;
end;

{ Turns red when a button that is both the Target and an observer of a popover leaves either
  reference behind when freed first. }
procedure TToolButtonPopoverLinkTest.TestButtonFreedFirstWithBothReferences;
var
  pop: TPopHeadless;
  btn: TTyToolButton;
begin
  pop := TPopHeadless.Create(nil);
  try
    btn := TTyToolButton.Create(nil);
    btn.DropdownPopover := pop;
    pop.Target := btn;
    BeginPoison;
    try
      btn.Free;
      AssertTrue('Target cleared', pop.Target = nil);
      pop.ShowHeadless(nil);
      pop.Hide;
    finally
      EndPoison;
    end;
  finally
    pop.Free;
  end;
end;

{ Turns red when one of two buttons sharing a popover, letting go of it, cuts the link the
  other... or when the popover keeps calling a freed one. }
procedure TToolButtonPopoverLinkTest.TestTwoButtonsShareOnePopover;
var
  pop: TPopHeadless;
  a, b: TTyToolButton;
begin
  pop := TPopHeadless.Create(nil);
  a := TTyToolButton.Create(nil);
  b := TTyToolButton.Create(nil);
  try
    a.DropdownPopover := pop;
    b.DropdownPopover := pop;
    pop.Target := a;
    a.DropdownPopover := nil;     // a is still the Target
    BeginPoison;
    try
      FreeAndNil(a);
      AssertTrue('the Target link survived a letting go', pop.Target = nil);
      FreeAndNil(b);
      pop.ShowHeadless(nil);
      pop.Hide;
      AssertFalse('the popover goes on working', pop.Showing);
    finally
      EndPoison;
    end;
  finally
    a.Free;
    b.Free;
    pop.Free;
  end;
end;

{ ---- TPrimaryTool ---- }

procedure TPrimaryTool.PrimaryClick;
begin
  Inc(Primary);
  if not Swallow then inherited PrimaryClick;
end;

{ Turns red when the router does not run the ordinary click (OnClick, the action) through the
  virtual PrimaryClick -- a descendant that acts on a click before OnClick (the colour tool
  button) then has no place to do it -- or runs it for an arrow click. }
procedure TToolButtonDropdownPopoverTest.TestPrimaryClickIsTheOneOrdinaryClick;
var
  b: TPrimaryTool;
begin
  b := TPrimaryTool.Create(FForm);
  b.Parent := FForm;
  b.Style := tbsDropDown;
  b.Caption := 'B';
  b.SetBounds(10, 50, BtnW, BtnH);
  b.OnClick := @CountClick;
  b.Press(5, BtnH div 2);
  b.Release(5, BtnH div 2);
  AssertEquals('a main-area click is one PrimaryClick', 1, b.Primary);
  AssertEquals('which runs OnClick', 1, FClicks);
  b.Press(BtnW - 3, BtnH div 2);
  b.Release(BtnW - 3, BtnH div 2);
  AssertEquals('an arrow click is not', 1, b.Primary);
  b.Swallow := True;
  b.Press(5, BtnH div 2);
  b.Release(5, BtnH div 2);
  AssertEquals('an override that does not call inherited', 2, b.Primary);
  AssertEquals('keeps OnClick from running', 1, FClicks);
  b.Swallow := False;
  b.Style := tbsButtonDrop;
  b.Press(5, BtnH div 2);
  b.Release(5, BtnH div 2);
  AssertEquals('a tbsButtonDrop click drops and then clicks', 3, b.Primary);
  AssertEquals('OnClick as before', 2, FClicks);
end;

initialization
  RegisterTest(TToolButtonPopoverLinkTest);
  RegisterTest(TToolButtonDropdownPopoverTest);
end.
