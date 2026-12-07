unit test.popupsurface;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Forms, fpcunit, testregistry,
  tyControls.PopupSurface,
  test.adoptwatch,     // #380: the watched content and the form that counts its layout passes
  test.danglingrefs;   // #381: BeginPoison / EndPoison

type
  TPopupSurfaceTest = class(TTestCase)
  published
    procedure PlacesBelowWhenItFits;
    procedure FlipsAboveWhenOffBottom;
    procedure ClampsXIntoScreen;
  end;

  { #380 on the popup surface, the window the minimised ribbon flies its page out in: the
    content it borrowed goes home hidden and shows only where it belongs, and each window
    lays itself out once. Headless: the surface is never put on screen. }
  TPopupSurfaceAdoptTest = class(TTestCase)
  published
    procedure TestReleaseNeverShowsHiddenContentOnItsForm;
    procedure TestReleaseShowsContentOnlyWhereItBelongs;
    procedure TestAdoptLaysThePopupOutOnce;
    procedure TestCloseAfterTheParentIsFreedLeavesItUnparented;
    procedure TestFreeingTheBorrowedControlLetsGoOfIt;
  end;

implementation

type
  { A popup surface that counts its own layout passes, the way TLayoutCountForm does. }
  TCountSurface = class(TTyPopupSurface)
  protected
    procedure DoAllAutoSize; override;
  public
    Passes: Integer;
    procedure AdjustSize; override;
  end;

procedure TCountSurface.DoAllAutoSize;
begin
  Inc(Passes);
  inherited DoAllAutoSize;
end;

procedure TCountSurface.AdjustSize;
begin
  if AutoSizingLockCount = 0 then Inc(Passes);
  inherited AdjustSize;
end;

const
  CSurfaceW = 300;
  CSurfaceH = 160;

{ Where the content sits on its own form before the popup borrows it. }
function HomeRect: TRect;
begin
  Result := Rect(20, 30, 220, 130);
end;

procedure TPopupSurfaceTest.PlacesBelowWhenItFits;
var R: TRect;
begin
  // anchor bottom = 40; 200x100 popup fits within an 800-tall screen -> sits at y=40.
  R := TyPopupPlaceBelow(Rect(100, 20, 150, 40), 200, 100, Rect(0, 0, 1000, 800));
  AssertEquals('left', 100, R.Left);
  AssertEquals('top just below anchor', 40, R.Top);
  AssertEquals('right', 300, R.Right);
  AssertEquals('bottom', 140, R.Bottom);
end;

procedure TPopupSurfaceTest.FlipsAboveWhenOffBottom;
var R: TRect;
begin
  // anchor near the bottom; below would overflow -> flip above (top = anchorTop - height).
  R := TyPopupPlaceBelow(Rect(100, 700, 150, 720), 200, 100, Rect(0, 0, 1000, 768));
  AssertEquals('flipped top', 600, R.Top);
  AssertEquals('flipped bottom == anchor top', 700, R.Bottom);
end;

procedure TPopupSurfaceTest.ClampsXIntoScreen;
var R: TRect;
begin
  // would run off the right edge -> clamp so right == screen right.
  R := TyPopupPlaceBelow(Rect(900, 20, 950, 40), 200, 100, Rect(0, 0, 1000, 800));
  AssertEquals('clamped right', 1000, R.Right);
  AssertEquals('clamped left', 800, R.Left);
  // would run off the left edge -> clamp to 0.
  R := TyPopupPlaceBelow(Rect(-50, 20, 0, 40), 200, 100, Rect(0, 0, 1000, 800));
  AssertEquals('clamped to left 0', 0, R.Left);
end;

procedure TPopupSurfaceAdoptTest.TestReleaseNeverShowsHiddenContentOnItsForm;
var
  S: TTyPopupSurface;
  F: TLayoutCountForm;
  W: TWatchedContent;
begin
  // A content left hidden on its form must not show there while it is handed back, not even
  // for a moment. It used to go back still showing from the popup, and the form re-laid itself
  // out after every step (align, parent, bounds, visibility): on screen, the window jumping.
  F := NewWatchedHome(W, HomeRect, False, alNone);
  S := TTyPopupSurface.CreateNew(nil);
  try
    S.SetBounds(0, 0, CSurfaceW, CSurfaceH);
    S.AdoptContent(W);
    AssertTrue('shown in the popup', (W.Parent = S) and W.Visible);
    W.Watching := True;
    F.Passes := 0;
    S.ReleaseContent;
    AssertEquals('never shown on its form while it was handed back', 0, W.ShownOnHome);
    AssertEquals('the form lays itself out once, with the content home', 1, F.Passes);
    AssertSame('home', TWinControl(F), W.Parent);
    AssertTrue('where it was', EqualRect(HomeRect, W.BoundsRect));
    AssertFalse('and hidden, as it was', W.Visible);
  finally
    S.Free;
    F.Free;
  end;
end;

procedure TPopupSurfaceAdoptTest.TestReleaseShowsContentOnlyWhereItBelongs;
var
  S: TTyPopupSurface;
  F: TLayoutCountForm;
  W: TWatchedContent;
begin
  // A content its form shows too comes back showing, but only once it is back where it
  // belongs -- never at the place it held in the popup.
  F := NewWatchedHome(W, HomeRect, True, alNone);
  S := TTyPopupSurface.CreateNew(nil);
  try
    S.SetBounds(0, 0, CSurfaceW, CSurfaceH);
    S.AdoptContent(W);
    // On screen the popup's alignment makes it fill the popup; headless nothing is laid out,
    // so put it where alClient would.
    W.BoundsRect := Rect(0, 0, CSurfaceW, CSurfaceH);
    W.Watching := True;
    F.Passes := 0;
    S.ReleaseContent;
    AssertEquals('never shown on its form anywhere but its own place', 0, W.ShownMisplaced);
    AssertEquals('the form lays itself out once, with the content home', 1, F.Passes);
    AssertSame('home', TWinControl(F), W.Parent);
    AssertTrue('where it was', EqualRect(HomeRect, W.BoundsRect));
    AssertTrue('and showing, as it was', W.Visible);
  finally
    S.Free;
    F.Free;
  end;
end;

procedure TPopupSurfaceAdoptTest.TestAdoptLaysThePopupOutOnce;
var
  S: TCountSurface;
  F: TLayoutCountForm;
  W: TWatchedContent;
begin
  // The way in: the content arrives and is made to fill the popup. That is one change to the
  // popup, so one layout pass; with a pass in between, a popup already up (the ribbon flying
  // its page out again) would show it for a moment at the place it held on its form. The form
  // it leaves sees one change, its leaving, and lays out once.
  F := NewWatchedHome(W, HomeRect, True, alTop);
  S := TCountSurface.CreateNew(nil);
  try
    S.SetBounds(0, 0, CSurfaceW, CSurfaceH);
    S.Passes := 0;
    F.Passes := 0;
    S.AdoptContent(W);
    AssertTrue('in the popup', W.Parent = S);
    AssertEquals('the popup lays itself out once', 1, S.Passes);
    AssertEquals('and the form it came from once', 1, F.Passes);
    S.ReleaseContent;
    AssertSame('back home on release', TWinControl(F), W.Parent);
    AssertTrue('aligned as it was', W.Align = alTop);
  finally
    S.Free;
    F.Free;
  end;
end;

procedure TPopupSurfaceAdoptTest.TestCloseAfterTheParentIsFreedLeavesItUnparented;
var
  S: TTyPopupSurface;
  F: TForm;
  host, W: TWinControl;
begin
  // #381. The borrowed control's own parent is freed while the popup has the control.
  // Closing used to hand it back to the freed parent. It is let go of instead, and the control
  // is left unparented -- what LCL leaves of a freed control's children (it never frees them;
  // their owner does) -- with its own bounds and visibility given back.
  F := TForm.CreateNew(nil);
  S := TTyPopupSurface.CreateNew(nil);
  try
    host := TWinControl.Create(nil);   // owned by nobody, so the test can free it
    host.Parent := F;
    W := TWinControl.Create(F);        // owned by the form: it outlives its parent
    W.Parent := host;
    W.BoundsRect := HomeRect;
    S.AdoptContent(W);
    BeginPoison;   // a hand-back to the freed parent faults every time
    try
      host.Free;
      S.ClosePopup;
    finally
      EndPoison;
    end;
    AssertNull('left unparented', W.Parent);
    AssertTrue('at its own bounds', EqualRect(HomeRect, W.BoundsRect));
    AssertTrue('and showing, as it was', W.Visible);
  finally
    S.Free;
    F.Free;
  end;
end;

procedure TPopupSurfaceAdoptTest.TestFreeingTheBorrowedControlLetsGoOfIt;
var
  S: TTyPopupSurface;
  F: TForm;
  W: TWinControl;
begin
  // #381's other half here: the surface watched neither end. The borrowed control itself is
  // freed while the popup has it (a ribbon page deleted while it is flown out); closing the
  // popup used to hand the freed control back.
  F := TForm.CreateNew(nil);
  S := TTyPopupSurface.CreateNew(nil);
  try
    W := TWinControl.Create(F);
    W.Parent := F;
    S.AdoptContent(W);
    BeginPoison;
    try
      W.Free;
      S.ClosePopup;
    finally
      EndPoison;
    end;
    AssertEquals('nothing left in the popup', 0, S.ControlCount);
  finally
    S.Free;
    F.Free;
  end;
end;

initialization
  RegisterTest(TPopupSurfaceTest);
  RegisterTest(TPopupSurfaceAdoptTest);
end.
