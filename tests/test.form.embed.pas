unit test.form.embed;

{$mode objfpc}{$H+}

{ #314: a TTyForm placed on another control -- Form.Parent := TabSheet; Align := alClient; Show,
  the way applications ported from Delphi compose themselves out of forms -- is a themed
  container, not a window. No frame, no resize edges, no maximize / minimize / roll-up, no window
  effects; its background and colours follow the theme like any Ty container's; a title bar on it
  is a plain header that never acts on the window it sits in. Taken off its parent it is a
  window again, as if it had been created top-level.

  HOW. TFormEmbedRulesTest holds the pure rules (every widgetset). TFormEmbedTest runs the form,
  the engine and the title bar without windows, through the TyTestPlatform seam where the
  platform is asked. TFormEmbedWin32Test uses real windows, shown off screen as the other form
  suites do: window rects, styles, WM_NCHITTEST, WM_PAINT, and whether a size / move loop starts
  (a thread-local hook counts WM_ENTERSIZEMOVE; a watchdog ends a loop that should not have
  started, so a regression fails instead of hanging). Every test says which change it is red
  for. }

interface

uses
  Classes, SysUtils, Controls, Forms, Graphics, ExtCtrls, Menus,
  fpcunit, testregistry,
  tyControls.Types, tyControls.Controller, tyControls.PlatformWS, tyControls.Form;

type
  TFormEmbedRulesTest = class(TTestCase)
  published
    procedure TestTheEdgeZoneTable;
    procedure TestTheOfferedButtonsTable;
    procedure TestWhoIsEmbedded;
  end;

  TFormEmbedTest = class(TTestCase)
  private
    FHost: TForm;
    FPage: TPanel;
    FForms: TList;
    FCloseQueries, FCloses: Integer;
    FCloseAction: TCloseAction;
    function NewEmbedded(ABar: Boolean): TObject;
    procedure CountCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure CountClose(Sender: TObject; var CloseAction: TCloseAction);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestNothingMaximizesMinimizesOrRollsItUp;
    procedure TestTheTitleBarIsAPlainHeader;
    procedure TestTheCloseButtonClosesTheEmbeddedForm;
    procedure TestAStreamedMaximizeIsDroppedAtTheEmbeddedShow;
    procedure TestADesignedFormWithAParentIsNotEmbedded;
    procedure TestDockingKeepsTheDesignedTitleBar;
    procedure TestTheBackgroundIsThemedWithoutAController;
    procedure TestAThemeChangeReachesTheEmbeddedForm;
    procedure TestAnOwnControllerOrStyleOverrideWins;
    procedure TestTheLclColorFollowsEverySourceOfTheBackground;
    procedure TestTakenOffItGetsItsColorsBack;
    procedure TestClearingTheControllerListensToTheDefaultAgain;
    procedure TestTheControllerCanGoFirst;
    procedure TestAHiddenEmbeddedFormReadsWsNormalAtOnce;
    procedure TestAnEmbeddedBarClaimsNoSystemButtons;
    {$IFNDEF DARWIN}
    procedure TestAltSpaceIsTheHostsNotTheEmbeddedForms;
    {$ENDIF}
  end;

  {$IFDEF LCLWin32}
  TFormEmbedWin32Test = class(TTestCase)
  private
    FHost: TForm;
    FPage: TPanel;
    FForms: TList;
    FPaints: Integer;
    procedure Pump;
    function NewEmbedded(ABar: Boolean; ADescendant: Boolean = False): TObject;
    procedure CountPaint(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheWindowIsThePagesClient;
    procedure TestNoFrameStylesAndNoSubclass;
    procedure TestASubclassUnderAnotherOneGoesInert;
    procedure TestItsEdgesAreAPlainChildsAndTheHostZonePassesThrough;
    procedure TestWindowStatesNeverReachTheWindow;
    procedure TestTheBarNeverStartsASizeOrMoveLoop;
    procedure TestTheEmbeddedBarKeepsTheHostsPpi;
    procedure TestOnPaintFiresOncePerPaint;
    procedure TestDesignerPaintKeepsTheTitleBarPixels;
    procedure TestParentNilGivesTheWindowBackAndBack;
    procedure TestAHiddenFormTakenOutGetsItsChromeAtItsShow;
    procedure TestADescendantFormBehavesTheSame;
    procedure TestParentWindowOnALiveWindowMakesItAChild;
    procedure TestCreateParentedIsAChildFromTheStart;
    procedure TestNoWindowFrameIsAppliedToAnEmbeddedWindow;
    procedure TestAMaximizedWindowEmbeddedComesBackAtItsOwnBounds;
    procedure TestARoundTripKeepsItsSize;
    procedure TestOnPaintDrawsOverWhatADialogDrawsAfterInherited;
  end;
  {$ENDIF}

implementation

uses
  LCLType, LMessages,
  {$IFDEF LCLWin32}Windows, tyControls.WindowEffects, tyControls.Win32WS,{$ENDIF}
  Types,   // after Windows: Types.Rect / Point / Size
  tyControls.Panel, tyControls.Dialogs;

type
  { The form under test, with the protected parts a test needs. }
  TEmbedForm = class(TTyForm)
  public
    Invalidates: Integer;
    procedure Invalidate; override;
    function Engine: TTyChromeEngine;
    function MakeTitleBar: TTyTitleBar;
    procedure InjectDoShow;
    procedure ForceDesigning(AValue: Boolean = True);
    procedure MarkDesignInstance;
    { TCustomForm's own setter: what streaming leaves in the field, past TTyForm's. }
    procedure RawWindowState(AValue: TWindowState);
    procedure PaintOn(ACanvas: TCanvas);
    procedure PaintWindowTo(ADC: HDC);
    function TryShortcut(AKey: Word; AKeyData: PtrInt): Boolean;
  end;

  { A title bar that records the window menu it would open instead of opening it. }
  TRecBar = class(TTyTitleBar)
  protected
    procedure PopupWindowMenu(AMenu: TPopupMenu; const AScreenPt: TPoint); override;
  public
    Pops: Integer;
  end;

  { A dialog that, like TTyDialog's own descendants, draws after its inherited Paint. }
  TDrawingDialog = class(TTyDialog)
  protected
    procedure Paint; override;
  public
    procedure PaintWindowTo(ADC: HDC);
  end;

  { A descendant, built through the streaming constructor as a designed form is. }
  TEmbedDescendant = class(TEmbedForm)
  public
    Extra: TTyPanel;
    constructor Create(AOwner: TComponent); override;
  end;

  TCapAcc = class(TTyCaptionButton);

procedure TEmbedForm.Invalidate;
begin
  Inc(Invalidates);
  inherited Invalidate;
end;

function TEmbedForm.Engine: TTyChromeEngine;
begin
  Result := FEngine;
end;

function TEmbedForm.MakeTitleBar: TTyTitleBar;
begin
  Result := TTyTitleBar.Create(Self);   // owned: auto-associates (Notification)
  Result.Parent := Self;
  Result.Align := alTop;
end;

procedure TEmbedForm.InjectDoShow;
begin
  DoShow;
end;

procedure TEmbedForm.ForceDesigning(AValue: Boolean);
begin
  SetDesigning(AValue, False);
end;

procedure TEmbedForm.MarkDesignInstance;
begin
  SetDesignInstance(True);
end;

procedure TEmbedForm.RawWindowState(AValue: TWindowState);
begin
  TCustomForm(Self).WindowState := AValue;
end;

procedure TEmbedForm.PaintOn(ACanvas: TCanvas);
begin
  PaintBackgroundCached(ACanvas, ClientWidth, ClientHeight);
end;

procedure TEmbedForm.PaintWindowTo(ADC: HDC);
begin
  PaintWindow(ADC);
end;

function TEmbedForm.TryShortcut(AKey: Word; AKeyData: PtrInt): Boolean;
var m: TLMKey;
begin
  m := Default(TLMKey);
  m.Msg := LM_SYSKEYDOWN;
  m.CharCode := AKey;
  m.KeyData := AKeyData;
  Result := IsShortcut(m);
end;

procedure TRecBar.PopupWindowMenu(AMenu: TPopupMenu; const AScreenPt: TPoint);
begin
  Inc(Pops);
end;

procedure TDrawingDialog.Paint;
begin
  inherited Paint;
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := clRed;
  Canvas.FillRect(0, 0, 20, 20);
end;

procedure TDrawingDialog.PaintWindowTo(ADC: HDC);
begin
  PaintWindow(ADC);
end;

constructor TEmbedDescendant.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);   // no .lfm resource: RequireDerivedFormResource is off in the runner
  Extra := TTyPanel.Create(Self);
  Extra.Align := alBottom;
  Extra.Height := 40;
  Extra.Parent := Self;
end;

function SameRect(const A, B: TRect): Boolean;
begin
  Result := (A.Left = B.Left) and (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom);
end;

function RectStr(const R: TRect): string;
begin
  Result := Format('%d,%d %dx%d', [R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top]);
end;

{ A bitmap the form's background is painted on, its centre pixel as an LCL colour. }
function PaintedCentre(AForm: TEmbedForm): TColor;
var
  bmp: Graphics.TBitmap;
begin
  bmp := Graphics.TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(AForm.ClientWidth, AForm.ClientHeight);
    bmp.Canvas.Brush.Color := clFuchsia;   // sentinel: what nothing painted
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    AForm.PaintOn(bmp.Canvas);
    Result := bmp.Canvas.Pixels[bmp.Width div 2, bmp.Height div 2];
  finally
    bmp.Free;
  end;
end;

function ThemeFormColor(ACtrl: TTyCustomStyleController): TColor;
var st: TTyStyleSet;
begin
  st := ACtrl.Model.ResolveStyle('TyForm', '', []);
  Result := TyColorToLCL(st.Background.Color);
end;

{ ===== TFormEmbedRulesTest ================================================== }

procedure TFormEmbedRulesTest.TestTheEdgeZoneTable;
type
  TRow = record Res, Maxd, Rolled, Full, Emb: Boolean; Want: Integer; end;
const
  Rows: array[0..7] of TRow = (
    (Res: True;  Maxd: False; Rolled: False; Full: False; Emb: False; Want: 6),
    (Res: True;  Maxd: False; Rolled: False; Full: False; Emb: True;  Want: 0),
    (Res: False; Maxd: False; Rolled: False; Full: False; Emb: False; Want: 0),
    (Res: False; Maxd: False; Rolled: False; Full: False; Emb: True;  Want: 0),
    (Res: True;  Maxd: True;  Rolled: False; Full: False; Emb: False; Want: 0),
    (Res: True;  Maxd: False; Rolled: True;  Full: False; Emb: False; Want: 0),
    (Res: True;  Maxd: False; Rolled: False; Full: True;  Emb: False; Want: 0),
    (Res: True;  Maxd: True;  Rolled: True;  Full: True;  Emb: True;  Want: 0));
var
  i: Integer;
  eff: TTyEdgeZoneEffect;
  m: TTyEdgeZoneMode;
begin
  // Red if TyFormEdgeZone ignores AEmbedded: an embedded GTK / Qt form asks for a zone, the
  // widgetset refuses it (no window: ezmNone) and the gutter goes on -- the 6 px inset band.
  for i := 0 to High(Rows) do
    with Rows[i] do
      AssertEquals('row ' + IntToStr(i), Want, TyFormEdgeZone(6, Res, Maxd, Rolled, Full, Emb));
  // What the widgetset's answer then means for an embedded form, whatever it answers.
  for m := Low(TTyEdgeZoneMode) to High(TTyEdgeZoneMode) do
  begin
    eff := TyEdgeZoneEffect(TyFormEdgeZone(6, True, False, False, False, True), m);
    AssertFalse('embedded: no gutter, mode ' + IntToStr(Ord(m)), eff.Gutter);
    AssertEquals('embedded: no client inset, mode ' + IntToStr(Ord(m)), 0, eff.ClientInset);
  end;
  // ... while a top-level window the widgetset refuses keeps the gutter (#304, unchanged).
  eff := TyEdgeZoneEffect(TyFormEdgeZone(6, True, False, False, False, False), ezmNone);
  AssertTrue('top-level, refused: the gutter', eff.Gutter);
end;

procedure TFormEmbedRulesTest.TestTheOfferedButtonsTable;
begin
  // Red if TyOfferedCaptionButtons ignores AEmbedded (the bar keeps min / max on a panel).
  AssertTrue('window: all three',
    TyOfferedCaptionButtons([biSystemMenu, biMinimize, biMaximize], True, False)
      = [cbfClose, cbfMinimize, cbfMaximize]);
  AssertTrue('window, fixed: no maximize',
    TyOfferedCaptionButtons([biSystemMenu, biMinimize, biMaximize], False, False)
      = [cbfClose, cbfMinimize]);
  AssertTrue('embedded: close only',
    TyOfferedCaptionButtons([biSystemMenu, biMinimize, biMaximize], True, True) = [cbfClose]);
  AssertTrue('embedded without biSystemMenu: none',
    TyOfferedCaptionButtons([biMinimize, biMaximize], True, True) = []);
end;

procedure TFormEmbedRulesTest.TestWhoIsEmbedded;
var
  host, f: TEmbedForm;
  p: TPanel;
begin
  // Red if the predicate drops either half: a parented form, or the designer's exemption.
  host := TEmbedForm.CreateNew(nil);
  f := TEmbedForm.CreateNew(nil);
  try
    p := TPanel.Create(host);
    p.Parent := host;
    AssertFalse('nil', TyFormIsEmbedded(nil));
    AssertFalse('top-level', TyFormIsEmbedded(f));
    f.Parent := p;
    AssertTrue('on a control', TyFormIsEmbedded(f));
    AssertTrue('the method says the same', f.IsEmbedded);
    f.Parent := nil;
    AssertFalse('taken off it', f.IsEmbedded);
    // Red if the ParentWindow half goes: CreateParented, a form put into a foreign window.
    f.ParentWindow := HWND(1);   // only the field: the form has no window to re-parent
    AssertTrue('into another window (ParentWindow)', TyFormIsEmbedded(f));
    f.ParentWindow := 0;
    AssertFalse('out of it', TyFormIsEmbedded(f));
    f.ForceDesigning;
    f.Parent := p;
    AssertFalse('a designed form never is', f.IsEmbedded);
    f.Parent := nil;
  finally
    f.Free;
    host.Free;
  end;
end;

{ ===== TFormEmbedTest ======================================================= }

procedure TFormEmbedTest.SetUp;
begin
  TyResetTestPlatform;
  FForms := TList.Create;
  FHost := TEmbedForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 640, 480);
  FPage := TPanel.Create(FHost);
  FPage.BevelOuter := bvNone;
  FPage.Align := alClient;
  FPage.Parent := FHost;
end;

procedure TFormEmbedTest.TearDown;
var i: Integer;
begin
  for i := FForms.Count - 1 downto 0 do
    TObject(FForms[i]).Free;
  FForms.Free;
  FreeAndNil(FHost);
  TyResetTestPlatform;
end;

function TFormEmbedTest.NewEmbedded(ABar: Boolean): TObject;
var f: TEmbedForm;
begin
  f := TEmbedForm.CreateNew(nil);
  FForms.Add(f);
  f.SetBounds(0, 0, 400, 300);
  if ABar then f.MakeTitleBar;
  f.Parent := FPage;
  f.Align := alClient;
  Result := f;
end;

procedure TFormEmbedTest.CountCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  Inc(FCloseQueries);
end;

procedure TFormEmbedTest.CountClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  Inc(FCloses);
  FCloseAction := CloseAction;
end;

procedure TFormEmbedTest.TestNothingMaximizesMinimizesOrRollsItUp;
var
  f: TEmbedForm;
  b0: TRect;
begin
  // Red if any one gate goes: MaximizeToWorkArea (screen coordinates written into a child's
  // bounds), CanMaximize, the WindowState setter, ToggleRollUp, MinimizeWindow, the double-click.
  f := TEmbedForm(NewEmbedded(True));
  b0 := f.BoundsRect;
  TyTestPlatform.Active := True;
  TyTestPlatform.Traits := [];
  AssertFalse('it cannot maximize', f.CanMaximize);
  f.Engine.MaximizeToWorkArea;
  AssertFalse('the work-area maximize: not maximized', f.Engine.Maximized);
  AssertTrue('... bounds untouched, ' + RectStr(f.BoundsRect), SameRect(b0, f.BoundsRect));
  f.Engine.ToggleMaximize;
  AssertFalse('the toggle: not maximized', f.Engine.Maximized);
  f.WindowState := wsMaximized;
  AssertEquals('WindowState := wsMaximized is ignored', Ord(wsNormal), Ord(f.WindowState));
  f.WindowState := wsMinimized;
  AssertEquals('WindowState := wsMinimized is ignored', Ord(wsNormal), Ord(f.WindowState));
  f.ToggleRollUp;
  AssertFalse('not rolled up', f.RolledUp);
  TCapAcc(f.TitleBar.MinButton).Click;   // what a click on the (hidden) button would do
  AssertEquals('the platform was not asked to minimize', 0, TyTestPlatform.Minimizes);
  AssertEquals('... nor the window state', Ord(wsNormal), Ord(f.WindowState));
  f.Engine.TitleBarDblClick;
  AssertFalse('double-click (maximize): nothing', f.Engine.Maximized);
  f.CaptionAction := tcaRollUp;
  f.Engine.TitleBarDblClick;
  AssertFalse('double-click (roll-up): nothing', f.RolledUp);
  AssertTrue('bounds untouched throughout, ' + RectStr(f.BoundsRect), SameRect(b0, f.BoundsRect));
end;

procedure TFormEmbedTest.TestTheTitleBarIsAPlainHeader;
var
  f: TEmbedForm;
  bar: TTyCustomTitleBar;
  p: TPoint;
  m: TMenuItem;
begin
  // Red if the bar keeps min / max (SyncCaptionButtons not told), if a drag is armed or handed
  // to the platform (TitleBarDragBegin), or if the edges answer (FormResizable).
  f := TEmbedForm(NewEmbedded(True));
  bar := f.TitleBar;
  AssertFalse('no minimize button', bar.MinButton.Visible);
  AssertFalse('no maximize button', bar.MaxButton.Visible);
  AssertTrue('the close button stays', bar.CloseButton.Visible);
  AssertTrue('the switches are still the user''s', bar.ShowMinimize and bar.ShowMaximize);
  TyTestPlatform.Active := True;
  TyTestPlatform.SystemMoveStarts := True;
  p := Point(100, 16);
  TyTestPlatform.Traits := [];                // GTK2 / Qt6: the system move starts on the press
  f.Engine.TitleBarDragBegin(p);
  AssertFalse('no drag armed', f.Engine.Dragging);
  AssertEquals('no system move (it would move the HOST)', 0, TyTestPlatform.SystemMoves);
  TyTestPlatform.Traits := [ftrModalMove];    // Win32 / macOS: past the threshold
  f.Engine.TitleBarDragBegin(p);
  f.Engine.TitleBarDragUpdate(Point(p.X + 40, p.Y + 30));
  AssertEquals('none past the threshold either', 0, TyTestPlatform.SystemMoves);
  TyTestPlatform.Traits := [];
  AssertTrue('no edge under the pointer at its left edge',
    f.Engine.EdgeMouse(emHover, Point(1, 100), Point(1, 100), Size(f.Width, f.Height)) = []);
  f.Engine.FormMouseDown(mbLeft, [], 1, 100);
  AssertFalse('a press at its edge resizes nothing', f.Engine.Resizing);
  m := bar.DefaultWindowMenu.Items;
  AssertFalse('menu: no Restore', m.Items[TyWindowMenuRestoreIndex].Visible);
  AssertFalse('menu: no Minimize', m.Items[TyWindowMenuMinimizeIndex].Visible);
  AssertFalse('menu: no Maximize', m.Items[TyWindowMenuMaximizeIndex].Visible);
  AssertTrue('menu: Close', m.Items[TyWindowMenuCloseIndex].Visible);
end;

procedure TFormEmbedTest.TestTheCloseButtonClosesTheEmbeddedForm;
var f: TEmbedForm;
begin
  // The decision: the close button stays and is the form's Close, with the LCL's meaning --
  // OnCloseQuery, OnClose with caHide, the form hidden in its page.
  f := TEmbedForm(NewEmbedded(True));
  f.OnCloseQuery := @CountCloseQuery;
  f.OnClose := @CountClose;
  FCloseAction := caNone;
  TCapAcc(f.TitleBar.CloseButton).Click;
  AssertEquals('OnCloseQuery', 1, FCloseQueries);
  AssertEquals('OnClose', 1, FCloses);
  AssertEquals('the default action hides it', Ord(caHide), Ord(FCloseAction));
  AssertFalse('hidden', f.Visible);
  AssertTrue('still on its page', f.Parent = FPage);
end;

procedure TFormEmbedTest.TestAStreamedMaximizeIsDroppedAtTheEmbeddedShow;
var f: TEmbedForm;
begin
  // Red if AdoptInitialWindowState loses its embedded branch: on macOS (ftrNativeZoom) the
  // streamed wsMaximized is left for the widgetset, which zooms -- the HOST's window.
  f := TEmbedForm(NewEmbedded(True));
  TyTestPlatform.Active := True;
  TyTestPlatform.Traits := [ftrModalMove, ftrNativeResize, ftrNativeZoom, ftrSystemButtons];
  f.RawWindowState(wsMaximized);   // what the .lfm leaves in the field
  f.InjectDoShow;
  AssertEquals('shown as placed', Ord(wsNormal), Ord(f.WindowState));
  AssertFalse('no engine maximize', f.Engine.Maximized);
  AssertEquals('no zoom asked for', 0, TyTestPlatform.ZoomRequests);
  AssertEquals('no frame applied to the window it sits in', 0, TyTestPlatform.FrameApplies);
end;

procedure TFormEmbedTest.TestADesignedFormWithAParentIsNotEmbedded;
var
  f: TEmbedForm;
  bar: TTyTitleBar;
begin
  // Red if the designer's form is taken for an embedded one (TyFormIsEmbedded without its
  // csDesigning test): the docked designer parents the form it edits.
  f := TEmbedForm.CreateNew(nil);
  FForms.Add(f);
  f.ForceDesigning;
  bar := f.MakeTitleBar;
  f.Parent := FPage;
  AssertFalse('not embedded', f.IsEmbedded);
  AssertTrue('the bar is offered every button, as before', bar.OfferedButtons = [cbfClose, cbfMinimize, cbfMaximize]);
  AssertTrue('Resizable as streamed', f.Resizable);
  f.Parent := nil;
end;

procedure TFormEmbedTest.TestDockingKeepsTheDesignedTitleBar;
const
  DesignedHeight = 55;
var
  f: TEmbedForm;
  bar: TTyTitleBar;
begin
  f := TEmbedForm.CreateNew(nil);
  FForms.Add(f);
  f.ForceDesigning;
  f.MarkDesignInstance;
  bar := f.MakeTitleBar;
  bar.Height := DesignedHeight;

  // Lazarus keeps csDesignInstance but clears the root's csDesigning while setting Parent.
  f.ForceDesigning(False);
  f.Parent := FPage;
  f.ForceDesigning;

  AssertEquals('docking preserves the designed title bar height', DesignedHeight, bar.Height);
  AssertTrue('the designer keeps every caption button',
    bar.OfferedButtons = [cbfClose, cbfMinimize, cbfMaximize]);
end;

procedure TFormEmbedTest.TestTheBackgroundIsThemedWithoutAController;
var
  f, top: TEmbedForm;
  bmp: Graphics.TBitmap;
begin
  // Red if the background stays the LCL Color without a Controller (ThemeController falls back
  // to nil for an embedded form): plain 240 grey under dark-skin text.
  f := TEmbedForm(NewEmbedded(False));
  AssertTrue('precondition: no Controller of its own', f.Controller = nil);
  AssertEquals('painted from the default controller''s TyForm background',
    ThemeFormColor(TyDefaultController), PaintedCentre(f));
  AssertEquals('its LCL Color too (windowed children erase to it)',
    ThemeFormColor(TyDefaultController), f.Color);
  // Painted, not merely filled with that Color: a gradient has no LCL Color to stand for it.
  TyDefaultController.LoadThemeCss('TyForm { background: linear-gradient(90deg, #FF0000, #0000FF); }');
  try
    bmp := Graphics.TBitmap.Create;
    try
      bmp.PixelFormat := pf24bit;
      bmp.SetSize(f.ClientWidth, f.ClientHeight);
      bmp.Canvas.Brush.Color := clFuchsia;
      bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
      f.PaintOn(bmp.Canvas);
      AssertTrue('gradient: painted', bmp.Canvas.Pixels[1, 1] <> clFuchsia);
      AssertTrue('gradient: one corner differs from the other',
        bmp.Canvas.Pixels[1, 1] <> bmp.Canvas.Pixels[bmp.Width - 2, bmp.Height - 2]);
    finally
      bmp.Free;
    end;
  finally
    TyDefaultController.LoadThemeCss('');
  end;
  // A top-level form without one keeps its old rule: its LCL Color.
  top := TEmbedForm.CreateNew(nil);
  FForms.Add(top);
  top.SetBounds(0, 0, 200, 100);
  top.Color := clRed;
  AssertEquals('top-level without a Controller: its Color, as before', clRed, PaintedCentre(top));
end;

procedure TFormEmbedTest.TestAThemeChangeReachesTheEmbeddedForm;
var
  f: TEmbedForm;
  n: Integer;
begin
  // Red if the embedded form is not registered with its controller (UpdateThemeListener): a
  // theme change made on the controller repaints every Ty control on it but not the form.
  f := TEmbedForm(NewEmbedded(True));
  // An Invalidate that is not a theme change re-themes nothing: a bar height set in code stays
  // (red if every Invalidate re-derived it, as KeepEmbeddedThemed first did).
  f.TitleBar.Height := 40;
  f.Invalidate;
  AssertEquals('a plain Invalidate keeps the bar''s height', 40, f.TitleBar.Height);
  n := f.Invalidates;
  TyDefaultController.LoadThemeCss('TyForm { background: #123456; } TyTitleBar { background: #345612; }');
  try
    AssertTrue('the change invalidates the form', f.Invalidates > n);
    AssertEquals('its LCL Color follows', RGBToColor($12, $34, $56), f.Color);
    AssertEquals('its title bar''s too', RGBToColor($34, $56, $12), f.TitleBar.Color);
    AssertEquals('and the background it paints', RGBToColor($12, $34, $56), PaintedCentre(f));
  finally
    TyDefaultController.LoadThemeCss('');   // the default controller is shared: put it back
  end;
  AssertEquals('back with the theme', ThemeFormColor(TyDefaultController), f.Color);
  f.Parent := nil;
  n := f.Invalidates;
  TyDefaultController.LoadThemeCss('TyForm { background: #654321; }');
  try
    AssertEquals('top-level again: no longer listening', n, f.Invalidates);
  finally
    TyDefaultController.LoadThemeCss('');
  end;
end;

procedure TFormEmbedTest.TestAnOwnControllerOrStyleOverrideWins;
var
  f: TEmbedForm;
  ctl: TTyStyleController;
  n: Integer;
begin
  // Red if the default controller is used over the form's own Controller or StyleOverride.
  f := TEmbedForm(NewEmbedded(False));
  f.StyleOverride := 'background: #FF8000;';
  AssertEquals('StyleOverride over the default theme', RGBToColor($FF, $80, $00), PaintedCentre(f));
  f.StyleOverride := '';
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss('TyForm { background: #2060A0; }');
    f.Controller := ctl;
    AssertEquals('its own Controller', RGBToColor($20, $60, $A0), PaintedCentre(f));
    n := f.Invalidates;
    ctl.LoadThemeCss('TyForm { background: #A06020; }');
    AssertTrue('a change on its own Controller reaches it', f.Invalidates > n);
    AssertEquals('... and is painted', RGBToColor($A0, $60, $20), PaintedCentre(f));
    n := f.Invalidates;
    TyDefaultController.LoadThemeCss('');   // a change on the default one is not its business
    AssertEquals('the default controller no longer invalidates it', n, f.Invalidates);
    f.Controller := nil;
  finally
    ctl.Free;
  end;
  AssertEquals('Controller cleared: the default theme again', ThemeFormColor(TyDefaultController),
    PaintedCentre(f));
end;

procedure TFormEmbedTest.TestTheLclColorFollowsEverySourceOfTheBackground;
var
  f: TEmbedForm;
  ctl: TTyStyleController;
begin
  // Red if the LCL Color -- what windowed children erase to -- is keyed on the default theme
  // alone (KeepEmbeddedThemed): a StyleOverride or the form's own Controller painted the
  // background while Color stayed the default theme's (review, item 1).
  f := TEmbedForm(NewEmbedded(True));
  f.StyleOverride := 'background: #FF8000;';
  AssertEquals('StyleOverride: painted', RGBToColor($FF, $80, $00), PaintedCentre(f));
  AssertEquals('StyleOverride: the LCL Color', RGBToColor($FF, $80, $00), f.Color);
  f.StyleOverride := '';
  AssertEquals('override cleared: the theme''s again', ThemeFormColor(TyDefaultController), f.Color);
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss('TyForm { background: #2060A0; } TyTitleBar { background: #204060; }');
    f.Controller := ctl;
    AssertEquals('own Controller: the LCL Color', RGBToColor($20, $60, $A0), f.Color);
    ctl.LoadThemeCss('TyForm { background: #A06020; } TyTitleBar { background: #604020; }');
    AssertEquals('a theme change on it: painted', RGBToColor($A0, $60, $20), PaintedCentre(f));
    AssertEquals('... and the LCL Color', RGBToColor($A0, $60, $20), f.Color);
    AssertEquals('... and the title bar''s', RGBToColor($60, $40, $20), f.TitleBar.Color);
    f.StyleOverride := 'background: #10E010;';
    AssertEquals('own Controller and a StyleOverride: the LCL Color', RGBToColor($10, $E0, $10), f.Color);
    f.StyleOverride := '';
    f.Controller := nil;
  finally
    ctl.Free;
  end;
end;

procedure TFormEmbedTest.TestTakenOffItGetsItsColorsBack;
var
  f: TEmbedForm;
  ctl: TTyStyleController;
begin
  // Red if a form taken off its page keeps the colours embedding gave it: "as if created
  // top-level" -- a Controller-less form paints its own LCL Color (review, item 6).
  f := TEmbedForm.CreateNew(nil);
  FForms.Add(f);
  f.SetBounds(0, 0, 300, 200);
  f.MakeTitleBar;
  f.Color := clRed;
  f.TitleBar.Color := clLime;
  f.Parent := FPage;
  AssertEquals('setup: embedded, themed', ThemeFormColor(TyDefaultController), f.Color);
  f.Parent := nil;
  AssertEquals('taken off: its Color again', clRed, f.Color);
  AssertEquals('... painted', clRed, PaintedCentre(f));
  AssertEquals('... and its title bar''s', clLime, f.TitleBar.Color);
  // A Color set while it was embedded is the application's, and stays.
  f.Parent := FPage;
  f.Color := clYellow;
  f.Parent := nil;
  AssertEquals('a Color set meanwhile stays', clYellow, f.Color);
  // With a Controller: the colours ApplyChromeTheme gives a window, from that Controller's
  // theme as it is now.
  ctl := TTyStyleController.Create(nil);
  try
    ctl.LoadThemeCss('TyForm { background: #2060A0; }');
    f.Controller := ctl;
    f.Parent := FPage;
    ctl.LoadThemeCss('TyForm { background: #A06020; }');
    f.Parent := nil;
    AssertEquals('with a Controller: its current theme', RGBToColor($A0, $60, $20), f.Color);
    f.Controller := nil;
  finally
    ctl.Free;
  end;
end;

procedure TFormEmbedTest.TestClearingTheControllerListensToTheDefaultAgain;
var
  f: TEmbedForm;
  ctl: TTyStyleController;
  n: Integer;
begin
  // Red if SetController's nil branch does not move the registration back to the default
  // controller: the form stays registered with the one it let go of (review, item 3B). Checked
  // by the Invalidate a theme change sends, not by what is painted (which resolves live).
  f := TEmbedForm(NewEmbedded(False));
  ctl := TTyStyleController.Create(nil);
  try
    f.Controller := ctl;
    f.Controller := nil;
    n := f.Invalidates;
    TyDefaultController.LoadThemeCss('TyForm { background: #102030; }');
    try
      AssertTrue('a default-theme change reaches it again', f.Invalidates > n);
    finally
      TyDefaultController.LoadThemeCss('');
    end;
    n := f.Invalidates;
    ctl.LoadThemeCss('TyForm { background: #304050; }');
    AssertEquals('the controller it let go of no longer does', n, f.Invalidates);
  finally
    ctl.Free;
  end;
  // The default controller set as its Controller and cleared again: still listened to (and the
  // notification that would clear the reference, should it go first, kept -- item 9).
  f.Controller := TyDefaultController;
  f.Controller := nil;
  n := f.Invalidates;
  TyDefaultController.LoadThemeCss('TyForm { background: #405060; }');
  try
    AssertTrue('default set and cleared: still reaches it', f.Invalidates > n);
  finally
    TyDefaultController.LoadThemeCss('');
  end;
end;

procedure TFormEmbedTest.TestTheControllerCanGoFirst;
var
  f, g: TEmbedForm;
  ctl: TTyStyleController;
  n: Integer;
begin
  // Free orders (review, item 9): the form's own Controller freed while the form listens to it
  // -- the form goes back to the default controller, holding nothing of the freed one; the form
  // freed first -- the controller is left with no reference to it.
  f := TEmbedForm(NewEmbedded(False));
  ctl := TTyStyleController.Create(nil);
  f.Controller := ctl;
  ctl.Free;                        // the controller first
  AssertTrue('Controller cleared', f.Controller = nil);
  n := f.Invalidates;
  TyDefaultController.LoadThemeCss('TyForm { background: #102030; }');
  try
    AssertTrue('listening to the default one now', f.Invalidates > n);
  finally
    TyDefaultController.LoadThemeCss('');
  end;
  g := TEmbedForm(NewEmbedded(False));
  ctl := TTyStyleController.Create(nil);
  try
    g.Controller := ctl;
    FForms.Remove(g);
    g.Free;                        // the form first
    ctl.LoadThemeCss('TyForm { background: #203040; }');   // would reach a freed form
    AssertTrue('no reference to the freed form left', True);
  finally
    ctl.Free;
  end;
end;

procedure TFormEmbedTest.TestAHiddenEmbeddedFormReadsWsNormalAtOnce;
var f: TEmbedForm;
begin
  // Red if GetWindowStateTy answers the field: a hidden embedded form given wsMaximized through a
  // TCustomForm reference has no window to report it back, and read wsMaximized until its next
  // show (review, item 8).
  f := TEmbedForm(NewEmbedded(False));
  AssertFalse('setup: hidden', f.Visible);
  TCustomForm(f).WindowState := wsMaximized;
  AssertEquals('read back at once', Ord(wsNormal), Ord(f.WindowState));
  TCustomForm(f).WindowState := wsMinimized;
  AssertEquals('minimized: the same', Ord(wsNormal), Ord(f.WindowState));
end;

procedure TFormEmbedTest.TestAnEmbeddedBarClaimsNoSystemButtons;
var
  f: TEmbedForm;
  grp: TTySystemButtonGroup;
begin
  // Red if UsesSystemButtons ignores embedding: on macOS the embedded bar would hide its own
  // close button and lay out a slot for the window's traffic lights -- the HOST's (review, 3A).
  TyTestPlatform.Active := True;
  TyTestPlatform.Traits := [ftrModalMove, ftrNativeResize, ftrNativeZoom, ftrSystemButtons];
  grp := Default(TTySystemButtonGroup);
  grp.Size.cx := 52;
  grp.Size.cy := 14;
  grp.Inset := 8;
  TyTestPlatform.ButtonGroup := grp;
  f := TEmbedForm.CreateNew(nil);
  FForms.Add(f);
  f.SetBounds(0, 0, 400, 300);
  f.MakeTitleBar;
  AssertFalse('setup: top-level, the window''s buttons stand in', f.TitleBar.CloseButton.Visible);
  AssertTrue('setup: ... and have their slot', not IsRectEmpty(f.TitleBar.CaptionLayout.SystemButtons));
  f.Parent := FPage;
  AssertTrue('embedded: its own close button', f.TitleBar.CloseButton.Visible);
  AssertTrue('embedded: no slot for the system''s buttons', IsRectEmpty(f.TitleBar.CaptionLayout.SystemButtons));
  f.Parent := nil;
end;

{$IFNDEF DARWIN}
procedure TFormEmbedTest.TestAltSpaceIsTheHostsNotTheEmbeddedForms;
const
  AltDown = $20000000;   // the KeyData bit KeyDataToShiftState reads as ssAlt
var
  f: TEmbedForm;
  bar: TRecBar;
begin
  // Red if the embedded form's IsShortcut opens its own window menu on Alt+Space: the key is
  // the window's, and the window is the host (review, 3H).
  f := TEmbedForm.CreateNew(nil);
  FForms.Add(f);
  f.SetBounds(0, 0, 400, 300);
  bar := TRecBar.Create(f);
  bar.Parent := f;
  AssertTrue('setup: top-level, Alt+Space opens its window menu', f.TryShortcut(VK_SPACE, AltDown));
  AssertEquals('setup: once', 1, bar.Pops);
  f.Parent := FPage;
  AssertFalse('embedded: not its key', f.TryShortcut(VK_SPACE, AltDown));
  AssertEquals('embedded: no window menu', 1, bar.Pops);
  f.Parent := nil;
end;
{$ENDIF}

{$IFDEF LCLWin32}
{ ===== TFormEmbedWin32Test ================================================== }

var
  GSizeMoveLoops: Integer = 0;
  GHook: HHOOK = 0;

function CountLoops(nCode: LongInt; wP: WPARAM; lP: LPARAM): LRESULT; stdcall;
begin
  if (nCode = HC_ACTION) and (PCWPSTRUCT(lP)^.message = WM_ENTERSIZEMOVE) then
    Inc(GSizeMoveLoops);
  Result := CallNextHookEx(GHook, nCode, wP, lP);
end;

type
  { Ends a size / move loop that should not have started, so that a regression fails the test
    instead of hanging it: after AfterMs, posts what ends the loop to each window. }
  TLoopBreaker = class(TThread)
  public
    Wnds: array[0..1] of HWND;
    Done: Boolean;
    procedure Execute; override;
  end;

procedure TLoopBreaker.Execute;
var t, i: Integer;
begin
  t := 0;
  while (t < 600) and not Done do begin Sleep(10); Inc(t, 10); end;
  if Done then Exit;
  for i := 0 to High(Wnds) do
    if Wnds[i] <> 0 then
    begin
      PostMessage(Wnds[i], WM_KEYDOWN, VK_ESCAPE, 1);
      PostMessage(Wnds[i], WM_LBUTTONUP, 0, 0);
      PostMessage(Wnds[i], WM_CANCELMODE, 0, 0);
    end;
end;

function WinRect(AWnd: HWND): TRect;
var r: Windows.RECT;
begin
  GetWindowRect(AWnd, @r);
  Result := Rect(r.Left, r.Top, r.Right, r.Bottom);
end;

function HasStyle(AWnd: HWND; AStyle: PtrInt): Boolean;
begin
  Result := (GetWindowLongPtr(AWnd, GWL_STYLE) and AStyle) = AStyle;
end;

function AnyFrameStyle(AWnd: HWND): Boolean;
begin
  Result := (GetWindowLongPtr(AWnd, GWL_STYLE)
    and (WS_THICKFRAME or WS_CAPTION or WS_SYSMENU or WS_MINIMIZEBOX or WS_MAXIMIZEBOX)) <> 0;
end;

{ WM_NCHITTEST sent to AWnd for the point (AX, AY) of AOf's WINDOW. }
function HitAt(AWnd, AOf: HWND; AX, AY: Integer): LRESULT;
var r: TRect;
begin
  r := WinRect(AOf);
  Result := SendMessage(AWnd, WM_NCHITTEST, 0,
    LPARAM(DWORD(Word(SmallInt(r.Left + AX))) or (DWORD(Word(SmallInt(r.Top + AY))) shl 16)));
end;

procedure TFormEmbedWin32Test.Pump;
var i: Integer;
begin
  for i := 1 to 3 do Application.ProcessMessages;
end;

procedure TFormEmbedWin32Test.SetUp;
begin
  TyResetTestPlatform;
  TyTestOsFrame.Active := True;              // Windows 10's model (full client, zone inside),
  TyTestOsFrame.Kind := ofkThinFrame;        // whatever this machine is: the host adopts its
  TyTestOsFrame.Composition := True;         // children, the embedded form among them
  FForms := TList.Create;
  FHost := TEmbedForm.CreateNew(nil);
  FHost.SetBounds(-4000, -4000, 640, 480);
  FPage := TPanel.Create(FHost);
  FPage.BevelOuter := bvNone;
  FPage.BorderSpacing.Around := 40;          // the page's edges are not the host's zone
  FPage.Align := alClient;
  FPage.Parent := FHost;
  FHost.Visible := True;
  Pump;
end;

procedure TFormEmbedWin32Test.TearDown;
var i: Integer;
begin
  for i := FForms.Count - 1 downto 0 do
    TObject(FForms[i]).Free;
  FForms.Free;
  FreeAndNil(FHost);
  Pump;
  TyTestOsFrame.Active := False;
  TyResetTestPlatform;
end;

function TFormEmbedWin32Test.NewEmbedded(ABar: Boolean; ADescendant: Boolean): TObject;
var f: TEmbedForm;
begin
  if ADescendant then
    f := TEmbedDescendant.Create(nil)
  else
    f := TEmbedForm.CreateNew(nil);
  FForms.Add(f);
  if ABar then f.MakeTitleBar;
  f.Parent := FPage;                         // the recommended order: Parent, then Show
  f.Align := alClient;
  f.Show;
  Pump;
  Result := f;
end;

procedure TFormEmbedWin32Test.CountPaint(Sender: TObject);
begin
  Inc(FPaints);
  // and draw, where a descendant of the form draws too (TDrawingDialog: red there)
  TCustomForm(Sender).Canvas.Brush.Style := bsSolid;
  TCustomForm(Sender).Canvas.Brush.Color := clBlue;
  TCustomForm(Sender).Canvas.FillRect(0, 0, 20, 20);
end;

procedure TFormEmbedWin32Test.TestTheWindowIsThePagesClient;

  procedure Check(const AOs: string);
  var
    f: TEmbedForm;
    r: TRect;
  begin
    f := TEmbedForm(NewEmbedded(False));
    r := WinRect(f.Handle);
    AssertEquals(AOs + ': window width = page client', FPage.ClientWidth, r.Right - r.Left);
    AssertEquals(AOs + ': window height = page client', FPage.ClientHeight, r.Bottom - r.Top);
    AssertEquals(AOs + ': = its bounds (width)', f.Width, r.Right - r.Left);
    AssertEquals(AOs + ': = its bounds (height)', f.Height, r.Bottom - r.Top);
    FHost.SetBounds(-4000, -4000, FHost.Width + 60, FHost.Height + 40);
    Pump;
    r := WinRect(f.Handle);
    AssertEquals(AOs + ': after the host grew: width', FPage.ClientWidth, r.Right - r.Left);
    AssertEquals(AOs + ': after the host grew: height', FPage.ClientHeight, r.Bottom - r.Top);
    FForms.Remove(f);
    f.Free;
  end;

begin
  // Red if the embedded form gets a sizing frame (ApplyResizeStrategy without its embedded
  // branch). Where the frame model insets the client (Windows 11's top-only), the LCL adds that
  // frame to the bounds and the window comes out larger than its page (14 px at 96 dpi: the
  // probe on 830a9e41); where the client is the whole window (10) it only hides behind #313.
  Check('Windows 10');
  TyTestOsFrame.Kind := ofkHiddenBorder;
  Check('Windows 11');
end;

procedure TFormEmbedWin32Test.TestNoFrameStylesAndNoSubclass;
var
  f: TEmbedForm;
  r: TRect;
  applies: Cardinal;
begin
  // Red if TyWin32ApplyEmbedded leaves the NC subclass, a frame style, or the frame-wide
  // window behind -- here after the top-level chrome was forced onto the child first -- or if
  // window effects are applied to the child (DWM calls that fail on a child window).
  applies := TyWindowEffectApplies;
  f := TEmbedForm(NewEmbedded(True));
  AssertTrue('a child window', HasStyle(f.Handle, WS_CHILD));
  AssertFalse('no frame, caption or box styles', AnyFrameStyle(f.Handle));
  AssertFalse('no NC subclass', TyWin32NcHooked(f.Handle));
  AssertTrue('the host adopts it like any child', TyWin32EdgeHooked(f.Handle));
  AssertEquals('no window effects applied to it', applies, TyWindowEffectApplies);
  // The top-level chrome forced onto it (what it carried before #314) ...
  TyNcApplyResize(f, True, f.Engine.BorderZonePx, f.TitleBar.Height, False, True,
    nfmFullClient, True, True);
  AssertTrue('setup: the subclass is on', TyWin32NcHooked(f.Handle));
  AssertTrue('setup: and the frame', HasStyle(f.Handle, WS_THICKFRAME));
  // ... comes off at the next application of its chrome.
  f.Resizable := False;
  f.Resizable := True;
  Pump;
  AssertFalse('the subclass came off', TyWin32NcHooked(f.Handle));
  AssertFalse('and every frame style', AnyFrameStyle(f.Handle));
  r := WinRect(f.Handle);
  AssertEquals('the window is its bounds again', FPage.ClientWidth, r.Right - r.Left);
  AssertTrue('still adopted by the host', TyWin32EdgeHooked(f.Handle));
end;

procedure TFormEmbedWin32Test.TestASubclassUnderAnotherOneGoesInert;
var
  f: TEmbedForm;
  w, h: Integer;
begin
  // Red if an NC subclass that cannot come off (another subclass went on top of it) keeps
  // answering: the embedded form's own edges would still say HTLEFT / HTBOTTOMRIGHT.
  f := TEmbedForm(NewEmbedded(False));
  // The host lets go of its children (Windows 11's model) ...
  TyTestOsFrame.Kind := ofkHiddenBorder;
  FHost.Perform(CM_TYNCENVIRONMENTCHANGED, 0, 0);
  Pump;
  AssertFalse('setup: released', TyWin32EdgeHooked(f.Handle));
  // ... the form's own subclass goes on ...
  TyNcApplyResize(f, True, f.Engine.BorderZonePx, 0, False, True, nfmFullClient, True, True);
  // ... and the host adopts again, its hook on top of that subclass.
  TyTestOsFrame.Kind := ofkThinFrame;
  FHost.Perform(CM_TYNCENVIRONMENTCHANGED, 0, 0);
  Pump;
  AssertTrue('setup: adopted over it', TyWin32EdgeHooked(f.Handle));
  f.Resizable := False;    // the chrome applied again: embedded
  f.Resizable := True;
  Pump;
  AssertFalse('the subclass counts as off', TyWin32NcHooked(f.Handle));
  w := WinRect(f.Handle).Right - WinRect(f.Handle).Left;
  h := WinRect(f.Handle).Bottom - WinRect(f.Handle).Top;
  AssertEquals('its left edge: a plain child''s', HTCLIENT, HitAt(f.Handle, f.Handle, 1, h div 2));
  AssertEquals('its bottom-right: a plain child''s', HTCLIENT, HitAt(f.Handle, f.Handle, w - 2, h - 2));
end;

procedure TFormEmbedWin32Test.TestItsEdgesAreAPlainChildsAndTheHostZonePassesThrough;
var
  f, g: TEmbedForm;
  ref: TTyPanel;
  w, h, hw, hh: Integer;
begin
  // Red if the embedded window answers edge codes of its own (the NC subclass left on it), or
  // if the host's zone stops passing through it (the host does not adopt it).
  f := TEmbedForm(NewEmbedded(False));
  w := WinRect(f.Handle).Right - WinRect(f.Handle).Left;
  h := WinRect(f.Handle).Bottom - WinRect(f.Handle).Top;
  ref := TTyPanel.Create(FHost);   // a plain Ty container, for what a child answers
  ref.SetBounds(200, 4, 40, 30);
  ref.Parent := FHost;
  Pump;
  AssertEquals('what a plain Ty container answers inside itself', HTCLIENT,
    HitAt(ref.Handle, ref.Handle, 2, 15));
  AssertEquals('left edge', HTCLIENT, HitAt(f.Handle, f.Handle, 1, h div 2));
  AssertEquals('right edge', HTCLIENT, HitAt(f.Handle, f.Handle, w - 2, h div 2));
  AssertEquals('top edge', HTCLIENT, HitAt(f.Handle, f.Handle, w div 2, 1));
  AssertEquals('bottom edge', HTCLIENT, HitAt(f.Handle, f.Handle, w div 2, h - 2));
  AssertEquals('bottom-right corner', HTCLIENT, HitAt(f.Handle, f.Handle, w - 3, h - 3));
  // Another one flush with the host's right edge: the host's zone passes through it.
  g := TEmbedForm.CreateNew(nil);
  FForms.Insert(0, g);
  g.Parent := FHost;
  g.Align := alRight;
  g.Width := 120;
  g.Show;
  Pump;
  hw := WinRect(FHost.Handle).Right - WinRect(FHost.Handle).Left;
  hh := WinRect(FHost.Handle).Bottom - WinRect(FHost.Handle).Top;
  AssertEquals('the host''s right edge, over the embedded form: through', HTTRANSPARENT,
    HitAt(g.Handle, FHost.Handle, hw - 1, hh div 2));
  AssertEquals('which the host answers', HTRIGHT, HitAt(FHost.Handle, FHost.Handle, hw - 1, hh div 2));
  AssertEquals('the embedded form''s own left edge, mid-host: its own', HTCLIENT,
    HitAt(g.Handle, FHost.Handle, hw - 120 + 1, hh div 2));
end;

procedure TFormEmbedWin32Test.TestWindowStatesNeverReachTheWindow;
var
  f: TEmbedForm;
  r0: TRect;
begin
  // Red if WindowState reaches the widgetset (ShowWindow on the child): Windows maximizes it
  // over its parent's client, or makes it an iconic MDI-style child.
  f := TEmbedForm(NewEmbedded(True));
  r0 := WinRect(f.Handle);
  f.WindowState := wsMaximized;
  Pump;
  AssertFalse('not zoomed', IsZoomed(f.Handle));
  AssertTrue('the window did not move or grow', SameRect(r0, WinRect(f.Handle)));
  f.WindowState := wsMinimized;
  Pump;
  AssertFalse('not iconic', IsIconic(f.Handle));
  AssertEquals('WindowState', Ord(wsNormal), Ord(f.WindowState));
  TCapAcc(f.TitleBar.MaxButton).Click;
  Pump;
  AssertTrue('the max button''s click: nothing', SameRect(r0, WinRect(f.Handle)));
  // Through a TCustomForm reference -- TForm-typed code, LCL's own -- the property is
  // TCustomForm's and the LCL shows the window as asked; Resizing puts it back.
  TCustomForm(f).WindowState := wsMaximized;
  Pump;
  AssertFalse('TCustomForm.WindowState := wsMaximized: not zoomed', IsZoomed(f.Handle));
  AssertEquals('... and wsNormal again', Ord(wsNormal), Ord(f.WindowState));
  TCustomForm(f).WindowState := wsMinimized;
  Pump;
  AssertFalse('TCustomForm.WindowState := wsMinimized: not iconic', IsIconic(f.Handle));
  AssertEquals('... and wsNormal again', Ord(wsNormal), Ord(f.WindowState));
  AssertTrue('the window where it was', SameRect(r0, WinRect(f.Handle)));
end;

procedure TFormEmbedWin32Test.TestTheBarNeverStartsASizeOrMoveLoop;
var
  f: TEmbedForm;
  bar: TTyCustomTitleBar;
  brk: TLoopBreaker;
  host0, f0: TRect;
  p: TPoint;
begin
  // Red if the bar's top strip resizes the HOST (TyNcBeginTopResize(GetParentForm) with
  // FormResizable True for an embedded form), or if a drag starts the system's move loop on it.
  f := TEmbedForm(NewEmbedded(True));
  bar := f.TitleBar;
  host0 := FHost.BoundsRect;
  f0 := f.BoundsRect;
  GSizeMoveLoops := 0;
  GHook := SetWindowsHookEx(WH_CALLWNDPROC, @CountLoops, 0, GetCurrentThreadId);
  brk := TLoopBreaker.Create(True);
  try
    brk.Wnds[0] := FHost.Handle;
    brk.Wnds[1] := f.Handle;
    brk.Start;
    SendMessage(bar.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(100, 1));   // the top strip
    SendMessage(bar.Handle, WM_LBUTTONUP, 0, MAKELPARAM(100, 1));
    p := bar.ClientToScreen(Point(100, 16));
    f.Engine.TitleBarDragBegin(p);
    f.Engine.TitleBarDragUpdate(Point(p.X + 40, p.Y + 30));
    f.Engine.TitleBarMouseUp(mbLeft, [], 0, 0);
    brk.Done := True;
    brk.WaitFor;
  finally
    brk.Free;
    UnhookWindowsHookEx(GHook);
    GHook := 0;
  end;
  Pump;
  AssertEquals('no size or move loop started', 0, GSizeMoveLoops);
  AssertTrue('the host is where it was', SameRect(host0, FHost.BoundsRect));
  AssertTrue('the embedded form too', SameRect(f0, f.BoundsRect));
end;

procedure TFormEmbedWin32Test.TestTheEmbeddedBarKeepsTheHostsPpi;
var
  f: TEmbedForm;
  ctl: TTyStyleController;
  want: Integer;
begin
  // Red if HandleChangeBounds runs for an embedded form: scaled with its host to 144 PPI while
  // the monitor says 96 (as on a monitor change, before the monitor answers), the size change
  // the scaling itself causes set its bar back to the 96-PPI height (the probe: 32 px under a
  // 48 px host bar). Real windows: without a handle the LCL defers OnChangeBounds. With a
  // Controller of its own: without one the default theme's re-derivation (KeepEmbeddedThemed,
  // at the Invalidate HandleChangeBounds ends with) happens to put the height back.
  ctl := TTyStyleController.Create(nil);
  try
    f := TEmbedForm(NewEmbedded(True));
    f.Controller := ctl;
    want := TyTitleBarDeviceHeight(f, f.TitleBar, 144);
    FHost.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 144, FHost.Width, MulDiv(FHost.Width, 144, 96));
    Pump;
    AssertEquals('precondition: the page was scaled', MulDiv(40, 144, 96), FPage.BorderSpacing.Around);
    AssertEquals('the bar has the host''s PPI', want, f.TitleBar.Height);
    FHost.SetBounds(-4000, -4000, FHost.Width + 30, FHost.Height + 20);   // any later size change
    Pump;
    AssertEquals('and keeps it', want, f.TitleBar.Height);
    FHost.AutoAdjustLayout(lapAutoAdjustForDPI, 144, 96, FHost.Width, MulDiv(FHost.Width, 96, 144));
    Pump;
    AssertEquals('back at 96', TyTitleBarDeviceHeight(f, f.TitleBar, 96), f.TitleBar.Height);
    f.Controller := nil;
  finally
    ctl.Free;
  end;
end;

procedure TFormEmbedWin32Test.TestOnPaintFiresOncePerPaint;
var
  f, d: TEmbedForm;
  bmp: Graphics.TBitmap;
begin
  // Red if Paint does not call inherited (OnPaint never fired on a TTyForm), or calls it twice.
  f := TEmbedForm(NewEmbedded(False));
  f.OnPaint := @CountPaint;
  FPaints := 0;
  InvalidateRect(f.Handle, nil, False);
  UpdateWindow(f.Handle);
  AssertEquals('embedded: once per paint', 1, FPaints);
  FHost.OnPaint := @CountPaint;
  // #316: buffered or not, the same: the session decides the LCL's default (a remote one does
  // not double-buffer), and the form's own buffer once ended a paint that showed nothing of
  // the form -- its children cover it here -- without handing it to the form.
  FHost.DoubleBuffered := False;
  Application.ProcessMessages;   // what the switch itself invalidated
  FPaints := 0;
  InvalidateRect(FHost.Handle, nil, False);
  UpdateWindow(FHost.Handle);
  AssertEquals('top-level, unbuffered: once per paint', 1, FPaints);
  FHost.DoubleBuffered := True;
  Application.ProcessMessages;   // what the switch itself invalidated
  FPaints := 0;
  InvalidateRect(FHost.Handle, nil, False);
  UpdateWindow(FHost.Handle);
  AssertEquals('top-level, double-buffered: once per paint', 1, FPaints);
  FHost.OnPaint := nil;
  // At design time nothing is painted over the children the designer drew, OnPaint included.
  d := TEmbedForm.CreateNew(nil);
  FForms.Add(d);
  d.ForceDesigning;
  d.SetBounds(0, 0, 100, 80);
  d.OnPaint := @CountPaint;
  FPaints := 0;
  bmp := Graphics.TBitmap.Create;
  try
    bmp.SetSize(100, 80);
    d.PaintWindowTo(bmp.Canvas.Handle);
    AssertEquals('design time: not fired', 0, FPaints);
    d.MarkDesignInstance;
    d.ForceDesigning(False);
    d.PaintWindowTo(bmp.Canvas.Handle);
    AssertEquals('designer layout: not fired', 0, FPaints);
  finally
    bmp.Free;
  end;
end;

procedure TFormEmbedWin32Test.TestDesignerPaintKeepsTheTitleBarPixels;
const
  TitleBarColor = TColor($7733CC);
var
  d: TEmbedForm;
  bar: TRecBar;
  bmp: Graphics.TBitmap;
begin
  d := TEmbedForm.CreateNew(nil);
  FForms.Add(d);
  d.ForceDesigning;
  d.MarkDesignInstance;
  d.SetBounds(0, 0, 200, 100);
  d.Color := clBlue;
  bar := TRecBar.Create(d);
  bar.Parent := d;
  bar.StyleOverride := 'background: #cc3377;';

  bmp := Graphics.TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(200, 100);
    bar.RenderTo(bmp.Canvas, Rect(0, 0, 200, 32), 96);
    AssertEquals('the title bar was drawn on the shared DC', TitleBarColor,
      bmp.Canvas.Pixels[8, 8]);

    // The title bar is already drawn on the designer's shared DC when the form paints.
    d.ForceDesigning(False);
    d.PaintWindowTo(bmp.Canvas.Handle);
    AssertEquals('the form leaves the title bar on the designer DC', TitleBarColor,
      bmp.Canvas.Pixels[8, 8]);
  finally
    bmp.Free;
  end;
end;

procedure TFormEmbedWin32Test.TestParentNilGivesTheWindowBackAndBack;
var
  f: TEmbedForm;
  applies: Cardinal;
  r: TRect;
begin
  // Red if a form taken off its page stays a bare window (SyncEmbedding does not give the chrome
  // back to the new top-level handle), or if one put back keeps it.
  f := TEmbedForm(NewEmbedded(True));
  f.Align := alNone;
  f.SetBounds(-4000, -3000, 420, 300);   // off screen once it is top-level
  applies := TyWindowEffectApplies;
  f.Parent := nil;
  Pump;
  AssertFalse('top-level', f.IsEmbedded);
  AssertFalse('not a child window', HasStyle(f.Handle, WS_CHILD));
  AssertTrue('resizable frame', HasStyle(f.Handle, WS_THICKFRAME));
  AssertTrue('caption (shadow, snap)', HasStyle(f.Handle, WS_CAPTION));
  AssertTrue('the NC subclass', TyWin32NcHooked(f.Handle));
  AssertTrue('window effects requested', TyWindowEffectApplies > applies);
  r := WinRect(f.Handle);
  AssertEquals('full client on Windows 10: client = window', r.Right - r.Left, f.ClientWidth);
  AssertTrue('the maximize button is back', f.TitleBar.MaxButton.Visible);
  AssertTrue('and minimize', f.TitleBar.MinButton.Visible);
  AssertTrue('it can maximize', f.CanMaximize);
  // And on a page again.
  f.Parent := FPage;
  f.Align := alClient;
  Pump;
  AssertTrue('embedded again', f.IsEmbedded);
  AssertTrue('a child window', HasStyle(f.Handle, WS_CHILD));
  AssertFalse('no frame styles', AnyFrameStyle(f.Handle));
  AssertFalse('no NC subclass', TyWin32NcHooked(f.Handle));
  r := WinRect(f.Handle);
  AssertEquals('the page''s client', FPage.ClientWidth, r.Right - r.Left);
  AssertFalse('no maximize button', f.TitleBar.MaxButton.Visible);
end;

procedure TFormEmbedWin32Test.TestAHiddenFormTakenOutGetsItsChromeAtItsShow;
var f: TEmbedForm;
begin
  // The other order: hidden, taken off, shown later -- the chrome comes with the first show.
  f := TEmbedForm(NewEmbedded(True));
  f.Hide;
  f.Align := alNone;
  f.SetBounds(-4000, -3000, 420, 300);
  f.Parent := nil;
  AssertFalse('top-level', f.IsEmbedded);
  f.Show;
  Pump;
  AssertTrue('resizable frame', HasStyle(f.Handle, WS_THICKFRAME));
  AssertTrue('the NC subclass', TyWin32NcHooked(f.Handle));
  AssertTrue('the maximize button', f.TitleBar.MaxButton.Visible);
end;

procedure TFormEmbedWin32Test.TestADescendantFormBehavesTheSame;
var
  f: TEmbedForm;
  r: TRect;
begin
  // A form class derived from another, built by the streaming constructor (as a designed,
  // inherited form is): the same container.
  f := TEmbedForm(NewEmbedded(True, True));
  AssertTrue('a descendant', f is TEmbedDescendant);
  AssertFalse('no frame styles', AnyFrameStyle(f.Handle));
  AssertFalse('no NC subclass', TyWin32NcHooked(f.Handle));
  r := WinRect(f.Handle);
  AssertEquals('the page''s client', FPage.ClientWidth, r.Right - r.Left);
  AssertFalse('no maximize button', f.TitleBar.MaxButton.Visible);
  AssertEquals('its own child laid out at the bottom', f.ClientHeight - 40,
    TEmbedDescendant(f).Extra.Top);
end;

procedure TFormEmbedWin32Test.TestParentWindowOnALiveWindowMakesItAChild;
var
  f: TEmbedForm;
  n: Integer;
begin
  // Red if ParentWindow set on a window that already exists leaves it half embedded: the LCL
  // only re-parents the window -- still a captioned, framed, subclassed top-level one under the
  // page -- and tells the form nothing (review, item 2).
  f := TEmbedForm.CreateNew(nil);
  FForms.Insert(0, f);
  f.MakeTitleBar;
  f.SetBounds(-4000, -3000, 300, 200);
  f.Show;
  Pump;
  AssertTrue('setup: a top-level window with its chrome', TyWin32NcHooked(f.Handle));
  f.ParentWindow := FPage.Handle;
  Pump;
  AssertTrue('embedded', f.IsEmbedded);
  AssertTrue('a child window', HasStyle(f.Handle, WS_CHILD));
  AssertFalse('no frame, caption or box styles', AnyFrameStyle(f.Handle));
  AssertFalse('no NC subclass', TyWin32NcHooked(f.Handle));
  AssertFalse('no maximize button', f.TitleBar.MaxButton.Visible);
  AssertFalse('no minimize button', f.TitleBar.MinButton.Visible);
  n := f.Invalidates;
  TyDefaultController.LoadThemeCss('TyForm { background: #102030; }');
  try
    AssertTrue('listening to the theme', f.Invalidates > n);
  finally
    TyDefaultController.LoadThemeCss('');
  end;
  f.Hide;
  f.ParentWindow := 0;
end;

procedure TFormEmbedWin32Test.TestCreateParentedIsAChildFromTheStart;
var f: TEmbedForm;
begin
  // The clean order for a foreign parent window: ParentWindow before the window exists.
  f := TEmbedForm.CreateParented(FPage.Handle) as TEmbedForm;
  FForms.Insert(0, f);
  f.MakeTitleBar;
  f.SetBounds(0, 0, 300, 200);
  f.Show;
  Pump;
  AssertTrue('embedded', f.IsEmbedded);
  AssertTrue('a child window', HasStyle(f.Handle, WS_CHILD));
  AssertFalse('no frame, caption or box styles', AnyFrameStyle(f.Handle));
  AssertFalse('no NC subclass', TyWin32NcHooked(f.Handle));
  AssertFalse('no maximize button', f.TitleBar.MaxButton.Visible);
  f.Hide;
end;

procedure TFormEmbedWin32Test.TestNoWindowFrameIsAppliedToAnEmbeddedWindow;
var f: TEmbedForm;
begin
  // Red if ApplyWindowFrame applies the platform frame for an embedded form (on macOS its
  // view's window is the HOST's): with a window, through its show and the bar's switches
  // (review, 3E).
  f := TEmbedForm(NewEmbedded(True));
  TyTestPlatform.Active := True;
  TyTestPlatform.Traits := [ftrModalMove, ftrNativeResize];   // Win32's
  TyTestPlatform.LastFrameForm := nil;
  f.Hide;
  f.Show;
  f.TitleBar.ShowClose := False;
  f.TitleBar.ShowClose := True;
  f.Constraints.MinWidth := 50;
  Pump;
  AssertTrue('no frame applied for the embedded form', TyTestPlatform.LastFrameForm <> f);
  TyResetTestPlatform;
end;

procedure TFormEmbedWin32Test.TestAMaximizedWindowEmbeddedComesBackAtItsOwnBounds;
var f: TEmbedForm;
begin
  // Red if a window maximized by the engine is embedded as it is: its bounds on the page fall
  // back to the work area's (Align := alNone), and it comes out work-area-sized (review, item 7).
  f := TEmbedForm.CreateNew(nil);
  FForms.Insert(0, f);
  f.MakeTitleBar;
  f.SetBounds(-4000, -3000, 420, 300);
  f.Show;
  Pump;
  f.Engine.ToggleMaximize;
  Pump;
  AssertTrue('setup: maximized by the engine', f.Engine.Maximized);
  f.Parent := FPage;
  f.Align := alClient;
  Pump;
  f.Align := alNone;
  f.Parent := nil;
  Pump;
  AssertEquals('left: before the maximize', -4000, f.Left);
  AssertEquals('top: before the maximize', -3000, f.Top);
  AssertEquals('width: before the maximize', 420, f.Width);
  AssertEquals('height: before the maximize', 300, f.Height);
  AssertEquals('the window too (width)', 420, WinRect(f.Handle).Right - WinRect(f.Handle).Left);
  AssertEquals('the window too (height)', 300, WinRect(f.Handle).Bottom - WinRect(f.Handle).Top);
  AssertFalse('not maximized', f.Engine.Maximized);
end;

{ Makes the LCL read AForm's size back from its window: the WM_SIZE a resize sends. }
procedure ReadSizeBack(AForm: TCustomForm);
var c: Windows.RECT;
begin
  GetClientRect(AForm.Handle, @c);
  SendMessage(AForm.Handle, WM_SIZE, SIZE_RESTORED,
    LPARAM(DWORD(Word(c.Right - c.Left)) or (DWORD(Word(c.Bottom - c.Top)) shl 16)));
  Application.ProcessMessages;
end;

procedure TFormEmbedWin32Test.TestARoundTripKeepsItsSize;
var
  f: TEmbedForm;
  i: Integer;
  r: TRect;
begin
  // A shown top-level TTyForm, 420 x 300 and no Align, put on a page and taken off again, three
  // times: the same size each time, the LCL's and the window's. Red before #313's size fix (the
  // review measured 404 x 261, then 388 x 222: 16 x 39 a round -- the LCL took the frame of
  // WS_CAPTION | WS_THICKFRAME off a window whose client is the whole window), and red when that
  // fix's reading rule (TyWin32FormInset in GetWindowSize) is taken away. After each show the
  // LCL is made to read the size back (a WM_SIZE, as any resize, move or DPI change sends): a
  // size only written and never read back would pass without that rule.
  f := TEmbedForm.CreateNew(nil);
  FForms.Insert(0, f);
  f.MakeTitleBar;
  f.SetBounds(-4000, -3000, 420, 300);
  f.Show;
  Pump;
  for i := 1 to 3 do
  begin
    f.Parent := FPage;
    f.Show;
    Pump;
    ReadSizeBack(f);
    r := WinRect(f.Handle);
    AssertEquals(Format('round %d, embedded: width', [i]), 420, f.Width);
    AssertEquals(Format('round %d, embedded: height', [i]), 300, f.Height);
    AssertEquals(Format('round %d, embedded: the window''s width', [i]), 420, r.Right - r.Left);
    AssertEquals(Format('round %d, embedded: the window''s height', [i]), 300, r.Bottom - r.Top);
    f.Parent := nil;
    f.Show;
    Pump;
    ReadSizeBack(f);
    r := WinRect(f.Handle);
    AssertEquals(Format('round %d, a window again: width', [i]), 420, f.Width);
    AssertEquals(Format('round %d, a window again: height', [i]), 300, f.Height);
    AssertEquals(Format('round %d, a window again: the window''s width', [i]), 420, r.Right - r.Left);
    AssertEquals(Format('round %d, a window again: the window''s height', [i]), 300, r.Bottom - r.Top);
  end;
end;

procedure TFormEmbedWin32Test.TestOnPaintDrawsOverWhatADialogDrawsAfterInherited;
var
  d: TDrawingDialog;
  bmp: Graphics.TBitmap;
begin
  // Red if OnPaint fires inside TTyForm.Paint: a descendant that draws after its inherited Paint
  // (TTyDialog's message icon, the About, colour and font forms) drew over the handler (review,
  // item 11).
  d := TDrawingDialog.CreateNew(nil);
  FForms.Add(d);
  d.SetBounds(0, 0, 200, 150);
  d.OnPaint := @CountPaint;
  FPaints := 0;
  bmp := Graphics.TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(200, 150);
    d.PaintWindowTo(bmp.Canvas.Handle);
    AssertEquals('fired once', 1, FPaints);
    AssertEquals('the handler''s drawing is on top', clBlue, bmp.Canvas.Pixels[5, 5]);
  finally
    bmp.Free;
  end;
end;
{$ENDIF}

initialization
  RegisterTest(TFormEmbedRulesTest);
  RegisterTest(TFormEmbedTest);
  {$IFDEF LCLWin32}
  RegisterTest(TFormEmbedWin32Test);
  {$ENDIF}
end.
