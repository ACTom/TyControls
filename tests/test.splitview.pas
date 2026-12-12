unit test.splitview;
{$mode objfpc}{$H+}

{ TTySplitView (#474): the pure rules, the open / close state machine and its events, the docked
  and overlay layouts (the overlay slot), the animation driven step by step, Esc, the width a
  designer gives an open pane, and a form file round trip. The alignment is run by hand
  (AlignControls on the form): a form that is never shown never aligns by itself. }

interface

uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, LMessages, LCLIntf, fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.Panel, tyControls.Edit,
  tyControls.SplitView, tyControls.TreeView;

type
  TTySplitViewRulesTest = class(TTestCase)
  published
    procedure TestClosedWidthOfCollapseIsZero;
    procedure TestClosedWidthOfCompactIsTheCompactWidth;
    procedure TestOverlayBoundsGrowFromTheSlotsOuterEdge;
    procedure TestTravelTimeIsProportionalToTheDistance;
  end;

  TTySplitViewTest = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FLog: TStringList;
    FVetoOpen, FVetoClose: Boolean;
    procedure Opening(Sender: TObject; var AllowChange: Boolean);
    procedure Opened(Sender: TObject);
    procedure Closing(Sender: TObject; var AllowChange: Boolean);
    procedure Closed(Sender: TObject);
    procedure AlignForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
    function NewPane: TTySplitView;
  published
    procedure TestTypeKey;
    procedure TestDefaults;
    procedure TestCloseCollapsesToNothing;
    procedure TestCloseCompactKeepsTheStrip;
    procedure TestOpenGivesTheOpenedWidthBack;
    procedure TestOpenedIsWhatOpensAndCloses;
    procedure TestClosingCanBeRefused;
    procedure TestOpeningCanBeRefused;
    procedure TestRightPlacementAlignsRight;
    procedure TestDockedPanePushesTheContent;
    procedure TestOverlayPaneFloatsOverItsSlot;
    procedure TestOverlayRightPlacementGrowsLeftOfTheSlot;
    procedure TestBackToDockedDropsTheSlot;
    procedure TestTheShadowBandIsTheChildrensToo;
    procedure TestTheShadowFallsOnTheContentsGround;
    procedure TestAnimationStepsAndFiresAtTheEnd;
    procedure TestTurningRoundMidway;
    procedure TestWidthOfAnOpenPaneIsTheOpenedWidth;
    procedure TestEscClosesAnOverlayPaneFromInside;
    procedure TestEscFirstCancelsTheTreeEditor;
    procedure TestChangingTheOverlayShadowResizesOnlyTheShadowBand;
    procedure TestEscElsewhereOrDockedIsLeftAlone;
    procedure TestEscRefusedKeepsTheKey;
    procedure TestTheFormFileKeepsTheStateAndNotTheSlot;
    procedure TestAnimationDurationFollowsTheTheme;
    procedure TestTheWidthsFollowTheFormToAnotherPPI;
    procedure TestAnOverlayPaneFollowsTheFormToAnotherPPI;
  end;

implementation

uses
  LResources;

type
  TPaneAccess = class(TTySplitView)
  public
    Animate: Boolean;
    function StyleTypeKey: string;
    function Band: Integer;
    procedure Render(ABmp: TBitmap);
  protected
    function CanAnimate: Boolean; override;
  end;

  TFormAccess = class(TForm);

function TPaneAccess.StyleTypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

function TPaneAccess.Band: Integer;
begin
  Result := ShadowBandPx;
end;

procedure TPaneAccess.Render(ABmp: TBitmap);
begin
  RenderTo(ABmp.Canvas, Rect(0, 0, Width, Height), 96);
end;

function TPaneAccess.CanAnimate: Boolean;
begin
  Result := Animate and UseAnimation and (AnimationDurationMs > 0);
end;

{ --- rules ------------------------------------------------------------------------------ }

procedure TTySplitViewRulesTest.TestClosedWidthOfCollapseIsZero;
begin
  AssertEquals(0, TySplitViewClosedWidth(svcCollapse, 50));
end;

procedure TTySplitViewRulesTest.TestClosedWidthOfCompactIsTheCompactWidth;
begin
  AssertEquals(50, TySplitViewClosedWidth(svcCompact, 50));
  AssertEquals('a compact width of nothing closes away', 0, TySplitViewClosedWidth(svcCompact, 0));
end;

procedure TTySplitViewRulesTest.TestOverlayBoundsGrowFromTheSlotsOuterEdge;
var
  R: TRect;
begin
  R := TySplitViewOverlayBounds(Rect(10, 20, 60, 220), svpLeft, 200, 12);
  AssertEquals('left: from the slot''s left edge', 10, R.Left);
  AssertEquals('pane and band', 222, R.Right);
  AssertEquals('as tall as the slot', 20, R.Top);
  AssertEquals(220, R.Bottom);
  R := TySplitViewOverlayBounds(Rect(400, 0, 450, 100), svpRight, 200, 12);
  AssertEquals('right: to the slot''s right edge', 450, R.Right);
  AssertEquals(238, R.Left);
end;

procedure TTySplitViewRulesTest.TestTravelTimeIsProportionalToTheDistance;
begin
  AssertEquals('the whole way', 200, TySplitViewTravelMs(50, 200, 50, 200, 200));
  AssertEquals('half the way back', 100, TySplitViewTravelMs(125, 50, 50, 200, 200));
  AssertEquals('nowhere to go', 0, TySplitViewTravelMs(80, 80, 50, 200, 200));
  AssertEquals('a step goes somewhere', 1, TySplitViewTravelMs(50, 51, 50, 1000, 200));
end;

{ --- control --------------------------------------------------------------------------- }

procedure TTySplitViewTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.Font.PixelsPerInch := 96;
  FForm.SetBounds(0, 0, 600, 300);
  FCtl := TTyStyleController.Create(nil);
  FLog := TStringList.Create;
  FVetoOpen := False;
  FVetoClose := False;
end;

procedure TTySplitViewTest.TearDown;
begin
  FForm.Free;
  FCtl.Free;
  FLog.Free;
end;

function TTySplitViewTest.NewPane: TTySplitView;
begin
  Result := TPaneAccess.Create(FForm);
  Result.Controller := FCtl;
  Result.Parent := FForm;
  Result.OnOpening := @Opening;
  Result.OnOpened := @Opened;
  Result.OnClosing := @Closing;
  Result.OnClosed := @Closed;
end;

procedure TTySplitViewTest.Opening(Sender: TObject; var AllowChange: Boolean);
begin
  FLog.Add('opening');
  if FVetoOpen then AllowChange := False;
end;

procedure TTySplitViewTest.Opened(Sender: TObject);
begin
  FLog.Add('opened');
end;

procedure TTySplitViewTest.Closing(Sender: TObject; var AllowChange: Boolean);
begin
  FLog.Add('closing');
  if FVetoClose then AllowChange := False;
end;

procedure TTySplitViewTest.Closed(Sender: TObject);
begin
  FLog.Add('closed');
end;

procedure TTySplitViewTest.AlignForm;
var
  r: TRect;
begin
  r := FForm.ClientRect;
  TFormAccess(FForm).AlignControls(nil, r);
end;

procedure TTySplitViewTest.TestTypeKey;
begin
  AssertEquals('TySplitView', TPaneAccess(NewPane).StyleTypeKey);
end;

procedure TTySplitViewTest.TestDefaults;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  AssertTrue('opened', sv.Opened);
  AssertTrue('docked', sv.DisplayMode = svmDocked);
  AssertTrue('collapse', sv.CloseStyle = svcCollapse);
  AssertTrue('left', sv.Placement = svpLeft);
  AssertEquals(200, sv.OpenedWidth);
  AssertEquals(50, sv.CompactWidth);
  AssertTrue(sv.UseAnimation);
  AssertEquals(-1, sv.AnimationDuration);
  AssertTrue('aligned to its edge', sv.Align = alLeft);
  AssertEquals('as wide as it is open', 200, sv.Width);
  AssertTrue('a container', csAcceptsControls in sv.ControlStyle);
  AssertTrue('no slot while docked', sv.OverlaySlot = nil);
end;

procedure TTySplitViewTest.TestCloseCollapsesToNothing;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.Close;
  AssertTrue('closed', sv.State = svsClosed);
  AssertFalse(sv.Opened);
  AssertEquals('collapsed away', 0, sv.Width);
  AssertEquals('closing, then closed', 'closing,closed', FLog.CommaText);
end;

procedure TTySplitViewTest.TestCloseCompactKeepsTheStrip;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.CloseStyle := svcCompact;
  sv.CompactWidth := 48;
  sv.Close;
  AssertEquals('the strip stays', 48, sv.Width);
  AssertEquals(48, sv.PaneWidth);
end;

procedure TTySplitViewTest.TestOpenGivesTheOpenedWidthBack;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.OpenedWidth := 240;
  sv.Close;
  FLog.Clear;
  sv.Open;
  AssertTrue(sv.State = svsOpened);
  AssertEquals(240, sv.Width);
  AssertEquals('opening, then opened', 'opening,opened', FLog.CommaText);
  sv.Open;
  AssertEquals('opening an open pane says nothing', 'opening,opened', FLog.CommaText);
end;

procedure TTySplitViewTest.TestOpenedIsWhatOpensAndCloses;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.Opened := False;
  AssertTrue(sv.State = svsClosed);
  sv.Opened := True;
  AssertTrue(sv.State = svsOpened);
  sv.Toggle;
  AssertTrue('toggle closes an open pane', sv.State = svsClosed);
  sv.Toggle;
  AssertTrue('and opens a closed one', sv.State = svsOpened);
end;

procedure TTySplitViewTest.TestClosingCanBeRefused;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  FVetoClose := True;
  sv.Close;
  AssertTrue('still open', sv.State = svsOpened);
  AssertEquals(200, sv.Width);
  AssertEquals('asked, not closed', 'closing', FLog.CommaText);
end;

procedure TTySplitViewTest.TestOpeningCanBeRefused;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.Close;
  FLog.Clear;
  FVetoOpen := True;
  sv.Open;
  AssertTrue('still closed', sv.State = svsClosed);
  AssertEquals(0, sv.Width);
  AssertEquals('opening', FLog.CommaText);
end;

procedure TTySplitViewTest.TestRightPlacementAlignsRight;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.Placement := svpRight;
  AssertTrue(sv.Align = alRight);
  AlignForm;
  AssertEquals('on the right edge', 600, sv.Left + sv.Width);
end;

procedure TTySplitViewTest.TestDockedPanePushesTheContent;
var
  sv: TTySplitView;
  content: TTyPanel;
begin
  content := TTyPanel.Create(FForm);
  content.Parent := FForm;
  content.Align := alClient;
  sv := NewPane;
  sv.CloseStyle := svcCompact;
  AlignForm;
  AssertEquals('the content starts after the open pane', 200, content.Left);
  sv.Close;
  AlignForm;
  AssertEquals('and after the strip when it is closed', 50, content.Left);
end;

procedure TTySplitViewTest.TestOverlayPaneFloatsOverItsSlot;
var
  sv: TTySplitView;
  content: TTyPanel;
  band: Integer;
begin
  content := TTyPanel.Create(FForm);
  content.Parent := FForm;
  content.Align := alClient;
  sv := NewPane;
  sv.CloseStyle := svcCompact;
  sv.DisplayMode := svmOverlay;
  AlignForm;
  AssertTrue('not aligned: it floats', sv.Align = alNone);
  AssertNotNull('a slot holds its place', sv.OverlaySlot);
  AssertTrue('the slot is docked where the pane would be', sv.OverlaySlot.Align = alLeft);
  AssertEquals('as wide as the closed pane', 50, sv.OverlaySlot.Width);
  AssertEquals('the content only gives up the closed width', 50, content.Left);
  band := TPaneAccess(sv).Band;
  AssertTrue('the base theme gives an open overlay pane a shadow band', band > 0);
  AssertEquals('the pane lies over the slot', sv.OverlaySlot.Left, sv.Left);
  AssertEquals('open, with its band over the content', 200 + band, sv.Width);
  AssertEquals('as tall as the slot', sv.OverlaySlot.Height, sv.Height);
  sv.Close;
  AssertEquals('closed, it is the slot''s width and casts nothing', 50, sv.Width);
  AssertEquals(0, TPaneAccess(sv).Band);
  AssertEquals('the content does not move', 50, content.Left);
end;

procedure TTySplitViewTest.TestOverlayRightPlacementGrowsLeftOfTheSlot;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.CloseStyle := svcCompact;
  sv.Placement := svpRight;
  sv.DisplayMode := svmOverlay;
  AlignForm;
  AssertTrue(sv.OverlaySlot.Align = alRight);
  AssertEquals('the slot is on the right edge', 600, sv.OverlaySlot.Left + sv.OverlaySlot.Width);
  AssertEquals('the pane ends on the slot''s right edge', 600, sv.Left + sv.Width);
end;

procedure TTySplitViewTest.TestBackToDockedDropsTheSlot;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.DisplayMode := svmOverlay;
  AssertNotNull(sv.OverlaySlot);
  sv.DisplayMode := svmDocked;
  AssertNull('docked again: no slot', sv.OverlaySlot);
  AssertTrue(sv.Align = alLeft);
  AssertEquals('and no band', 200, sv.Width);
end;

procedure TTySplitViewTest.TestTheShadowBandIsTheChildrensToo;
var
  sv: TTySplitView;
  child: TTyPanel;
  r: TRect;
  band: Integer;
begin
  sv := NewPane;
  sv.DisplayMode := svmOverlay;
  child := TTyPanel.Create(FForm);
  child.Parent := sv;
  child.Align := alClient;
  band := TPaneAccess(sv).Band;
  r := sv.ClientRect;
  TPaneAccess(sv).AlignControls(nil, r);
  AssertTrue(band > 0);
  AssertTrue(Format('the child stays off the band and the edge line (right %d, pane %d)',
    [child.Left + child.Width, sv.Width]), child.Left + child.Width <= sv.Width - band);
  AssertTrue('and reaches the edge line', child.Left + child.Width >= sv.Width - band - 2);
end;

procedure TTySplitViewTest.TestTheShadowFallsOnTheContentsGround;
var
  sv: TPaneAccess;
  content: TTyPanel;
  bmp: TBitmap;
  c: TColor;
begin
  FForm.Color := clRed;
  content := TTyPanel.Create(FForm);
  content.Controller := FCtl;
  content.Parent := FForm;
  content.Align := alClient;
  sv := TPaneAccess(NewPane);
  sv.DisplayMode := svmOverlay;
  AlignForm;
  AssertTrue(sv.Band > 0);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(sv.Width, sv.Height);
    sv.Render(bmp);
    { The band's outer column, where the shadow has all but faded: the content panel's ground
      (white in the base theme), not the red form behind it. }
    c := ColorToRGB(bmp.Canvas.Pixels[sv.Width - 1, sv.Height div 2]);
    AssertTrue(Format('the content''s ground under the band, not the form''s (%.6x)', [c]),
      (Green(c) > 200) and (Blue(c) > 200));
  finally
    bmp.Free;
  end;
end;

procedure TTySplitViewTest.TestAnimationStepsAndFiresAtTheEnd;
var
  sv: TPaneAccess;
  mid: Integer;
begin
  sv := TPaneAccess(NewPane);
  sv.CloseStyle := svcCompact;
  sv.Animate := True;
  sv.Close;
  AssertTrue('on the way', sv.State = svsClosing);
  AssertEquals('asked, not done', 'closing', FLog.CommaText);
  AssertEquals('it has not moved yet', 200, sv.Width);
  AssertTrue(sv.AdvanceAnimation(50));
  mid := sv.Width;
  AssertTrue(Format('part way (%d)', [mid]), (mid < 200) and (mid > 50));
  sv.AdvanceAnimation(10000);
  AssertTrue('there', sv.State = svsClosed);
  AssertEquals(50, sv.Width);
  AssertEquals('closed once, at the end', 'closing,closed', FLog.CommaText);
  AssertFalse('nothing left to step', sv.AdvanceAnimation(16));
end;

procedure TTySplitViewTest.TestTurningRoundMidway;
var
  sv: TPaneAccess;
  w: Integer;
begin
  sv := TPaneAccess(NewPane);
  sv.CloseStyle := svcCompact;
  sv.Animate := True;
  sv.Close;
  sv.AdvanceAnimation(60);
  w := sv.Width;
  sv.Open;
  AssertTrue('turned round', sv.State = svsOpening);
  AssertEquals('from where it was', w, sv.Width);
  sv.AdvanceAnimation(16);
  AssertTrue(Format('one step on, still on the way (%d, from %d)', [sv.Width, w]),
    (sv.Width > w) and (sv.Width < 200));
  sv.AdvanceAnimation(10000);
  AssertTrue(sv.State = svsOpened);
  AssertEquals(200, sv.Width);
  AssertEquals('closing,opening,opened', FLog.CommaText);
end;

procedure TTySplitViewTest.TestWidthOfAnOpenPaneIsTheOpenedWidth;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  sv.Width := 260;
  AssertEquals('the designer''s handles move OpenedWidth', 260, sv.OpenedWidth);
  sv.Close;
  sv.Open;
  AssertEquals('and it opens to it', 260, sv.Width);
  sv.Close;
  sv.Width := 30;
  AssertEquals('a closed pane''s width is not the open one', 260, sv.OpenedWidth);
end;

procedure TTySplitViewTest.TestEscClosesAnOverlayPaneFromInside;
var
  sv: TTySplitView;
  ed: TTyEdit;
  key: Word;
begin
  sv := NewPane;
  sv.DisplayMode := svmOverlay;
  ed := TTyEdit.Create(FForm);
  ed.Parent := sv;
  key := VK_ESCAPE;
  Application.NotifyKeyDownHandler(ed, key, []);
  AssertTrue('Esc from inside closes it', sv.State = svsClosed);
  AssertEquals('and the key is taken', 0, key);
end;

procedure TTySplitViewTest.TestEscFirstCancelsTheTreeEditor;
var
  pane: TTySplitView;
  tree: TTyTreeView;
  focused: HWND;
begin
  pane := NewPane;
  pane.DisplayMode := svmOverlay;
  tree := TTyTreeView.Create(FForm);
  tree.Parent := pane;
  tree.Align := alClient;
  tree.Options := tree.Options + [toEditable];
  tree.Items.Add(nil, 'Editable node');
  FForm.Show;
  Application.ProcessMessages;
  tree.SetFocus;
  AssertTrue('the tree editor opened', tree.EditNode(tree.GetFirst, 0));
  Application.ProcessMessages;
  focused := GetFocus;
  AssertTrue('the in-place editor has a window handle', (focused <> 0) and (focused <> tree.Handle));
  SendMessage(focused, LM_KEYDOWN, VK_ESCAPE, 0);
  Application.ProcessMessages;
  AssertFalse('the first Escape cancels editing', tree.IsEditing);
  AssertTrue('the overlay remains open for the tree', pane.Opened);
  SendMessage(tree.Handle, LM_KEYDOWN, VK_ESCAPE, 0);
  AssertFalse('the second Escape closes the overlay', pane.Opened);
end;

procedure TTySplitViewTest.TestChangingTheOverlayShadowResizesOnlyTheShadowBand;
var
  pane: TPaneAccess;
begin
  pane := TPaneAccess(NewPane);
  pane.DisplayMode := svmOverlay;
  AlignForm;
  pane.StyleOverride := 'shadow: 0 0 40 #000000ff;';
  AssertEquals('the style uses the requested shadow band', 40, pane.Band);
  AssertEquals('the overlay window includes room for the shadow', pane.OpenedWidthPx + 40, pane.Width);
  pane.StyleOverride := 'shadow: 0 0 0 transparent;';
  AssertEquals('removing the shadow leaves only the pane extent', pane.OpenedWidthPx, pane.Width);
  AssertEquals('the logical pane width did not change', 200, pane.OpenedWidth);
end;

procedure TTySplitViewTest.TestEscElsewhereOrDockedIsLeftAlone;
var
  sv: TTySplitView;
  inside, outside: TTyEdit;
  key: Word;
begin
  sv := NewPane;
  sv.DisplayMode := svmOverlay;
  inside := TTyEdit.Create(FForm);
  inside.Parent := sv;
  outside := TTyEdit.Create(FForm);
  outside.Parent := FForm;
  key := VK_ESCAPE;
  Application.NotifyKeyDownHandler(outside, key, []);
  AssertTrue('Esc elsewhere is somebody else''s', sv.State = svsOpened);
  AssertEquals(VK_ESCAPE, key);
  key := VK_ESCAPE;
  Application.NotifyKeyDownHandler(inside, key, [ssShift]);
  AssertTrue('Shift+Esc is not Esc', sv.State = svsOpened);
  sv.DisplayMode := svmDocked;
  key := VK_ESCAPE;
  Application.NotifyKeyDownHandler(inside, key, []);
  AssertTrue('a docked pane stays open', sv.State = svsOpened);
  AssertEquals(VK_ESCAPE, key);
end;

procedure TTySplitViewTest.TestEscRefusedKeepsTheKey;
var
  sv: TTySplitView;
  ed: TTyEdit;
  key: Word;
begin
  sv := NewPane;
  sv.DisplayMode := svmOverlay;
  ed := TTyEdit.Create(FForm);
  ed.Parent := sv;
  FVetoClose := True;
  key := VK_ESCAPE;
  Application.NotifyKeyDownHandler(ed, key, []);
  AssertTrue(sv.State = svsOpened);
  AssertEquals('refused: the key stays the control''s', VK_ESCAPE, key);
end;

procedure TTySplitViewTest.TestTheFormFileKeepsTheStateAndNotTheSlot;
var
  sv, back: TTySplitView;
  f2: TForm;
  ms, txt: TMemoryStream;
  lfm: string;
begin
  if GetClass('TTySplitView') = nil then RegisterClass(TTySplitView);
  sv := TTySplitView.Create(FForm);
  sv.Name := 'Pane';
  sv.Parent := FForm;
  sv.CloseStyle := svcCompact;
  sv.CompactWidth := 44;
  sv.OpenedWidth := 180;
  sv.DisplayMode := svmOverlay;
  sv.Close;
  f2 := nil;
  ms := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    ms.WriteComponent(FForm);
    ms.Position := 0;
    ObjectBinaryToText(ms, txt);
    SetString(lfm, PChar(txt.Memory), txt.Size);
    AssertTrue('Opened = False', Pos('Opened = False', lfm) > 0);
    AssertTrue('DisplayMode', Pos('DisplayMode = svmOverlay', lfm) > 0);
    AssertEquals('the slot is the pane''s own, never the form''s', 0, Pos('TTySplitViewSlot', lfm));
    ms.Position := 0;
    f2 := TForm.CreateNew(nil);
    f2.Font.PixelsPerInch := 96;
    ms.ReadComponent(f2);
    back := f2.FindComponent('Pane') as TTySplitView;
    AssertTrue('read back closed', back.State = svsClosed);
    AssertEquals(180, back.OpenedWidth);
    AssertEquals('at its strip', 44, back.Width);
    AssertNotNull('with its slot', back.OverlaySlot);
    back.Open;
    AssertTrue(back.State = svsOpened);
  finally
    f2.Free;
    txt.Free;
    ms.Free;
  end;
end;

procedure TTySplitViewTest.TestAnimationDurationFollowsTheTheme;
var
  sv: TTySplitView;
begin
  sv := NewPane;
  AssertEquals('the base theme''s', 200, sv.AnimationDurationMs);
  sv.StyleOverride := '--splitview-animation-duration: 120;';
  AssertEquals('a per-control token', 120, sv.AnimationDurationMs);
  sv.AnimationDuration := 0;
  AssertEquals('the property wins', 0, sv.AnimationDurationMs);
end;

procedure TTySplitViewTest.TestTheWidthsFollowTheFormToAnotherPPI;
var
  sv: TTySplitView;
begin
  { A form whose font has a size, as a designed one has: LCL then gives the ParentFont pane
    its new PPI only after the pane's own pass, from the form's font. }
  FForm.Font.Size := 9;
  sv := NewPane;
  sv.CloseStyle := svcCompact;
  FForm.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 192, FForm.Width, FForm.Width * 2);
  AssertEquals('open at 192 PPI: the logical 200 is 400', 400, sv.Width);
  AssertEquals('OpenedWidth stays logical', 200, sv.OpenedWidth);
  sv.Close;
  AssertEquals('and the strip 100', 100, sv.Width);
end;

procedure TTySplitViewTest.TestAnOverlayPaneFollowsTheFormToAnotherPPI;
var
  sv: TPaneAccess;
  band96: Integer;
begin
  FForm.Font.Size := 9;   // see TestTheWidthsFollowTheFormToAnotherPPI
  sv := TPaneAccess(NewPane);
  sv.CloseStyle := svcCompact;
  sv.DisplayMode := svmOverlay;
  band96 := sv.Band;
  AssertTrue(band96 > 0);
  FForm.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 192, FForm.Width, FForm.Width * 2);
  AssertEquals('the pane and its shadow band, both at 192 PPI, before anything realigns',
    400 + 2 * band96, sv.Width);
  AlignForm;
  AssertEquals('the slot at 192 PPI', 100, sv.OverlaySlot.Width);
  AssertEquals('and still after', 400 + 2 * band96, sv.Width);
end;

initialization
  RegisterTest(TTySplitViewRulesTest);
  RegisterTest(TTySplitViewTest);
end.
