unit test.colortoolbutton;
{$mode objfpc}{$H+}
{ #298. TTyColorToolButton: a tool button with a colour bar under its glyph and its own colour
  card (a TTyColorPalette in a popover).

  Headless throughout: the card is a popover whose desktop questions the test answers
  (TCardHeadless) and which is placed without a window on screen (BeginShowing); presses are
  driven in the order a desktop delivers them -- the popup loses the activation first, then
  the button gets MouseDown, MouseUp and Click. Nothing pops up on the desktop. }
interface
uses
  Classes, SysUtils, Types, TypInfo, fpcunit, testregistry, Forms, Controls, Graphics,
  ActnList, LCLType,
  tyControls.Types, tyControls.Base, tyControls.Popover, tyControls.GlyphButtons,
  tyControls.ToolBar, tyControls.Panel, tyControls.ColorPalette, tyControls.ColorToolButton;

type
  { The card with its desktop questions answered by the test. It takes every step of the
    button's real ShowFor(Self) except putting its window on the desktop (ShowPopupWindow). }
  TCardHeadless = class(TTyPopover)
  protected
    function PointerPressedOn(AControl: TControl): Boolean; override;
    function WindowActive: Boolean; override;
    procedure ActivateWindow; override;
    function CanDriveAnimation: Boolean; override;
    procedure ShowPopupWindow; override;
  public
    PressOn: TControl;
    Active: Boolean;
    Shown: Integer;   // how often its window would have been put on the desktop
    constructor Create(AOwner: TComponent); override;
    procedure Deactivate;
    { Where the card's window was placed, in screen px. }
    function FrameRect: TRect;
  end;

  { The colour tool button with a headless card and its protected parts reachable. }
  TColorTool = class(TTyColorToolButton)
  protected
    function CreateCard: TTyCustomPopover; override;
  public
    function Shown: Integer;
    procedure Press(AX, AY: Integer);
    procedure Release(AX, AY: Integer);
    function Bar: TColor;
    function TheCard: TCardHeadless;
  end;

  { An action with a published Color, as the rich edit's colour actions have. }
  TColorAction = class(TAction)
  private
    FColor: TColor;
  published
    property Color: TColor read FColor write FColor default clYellow;
  end;

  TColorToolButtonTest = class(TTestCase)
  private
    FForm: TForm;
    FBtn: TColorTool;
    FLog: TStringList;
    FApplied: TColor;
    FActionAtApply: TColor;
    FExecColor: TColor;
    FMoreSawDropped: Boolean;
    procedure LogApply(Sender: TObject; AColor: TColor);
    procedure LogChange(Sender: TObject);
    procedure LogClick(Sender: TObject);
    procedure LogExecute(Sender: TObject);
    procedure MoreColors(Sender: TObject; var AColor: TColor; var AHandled, AAccepted: Boolean);
    { A whole press and release at AX, preceded -- when the card is up -- by the deactivation
      of its window, as on a desktop. }
    procedure ClickAt(AX: Integer);
    function ArrowX: Integer;
    function FormText(AForm: TComponent): string;
    function LoadForm(const AText: string): TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestPublishedSurface;
    procedure TestClickAppliesThenClicks;
    procedure TestArrowDropsTheCardUnderTheButton;
    procedure TestPickSetsClosesAppliesInThatOrder;
    procedure TestPickOfTheSameColourAppliesWithoutOnChange;
    procedure TestActionColorIsWrittenBeforeExecute;
    procedure TestActionColorIsLeftAloneUntilApplied;
    procedure TestActionWithoutColorIsJustExecuted;
    procedure TestSentinelsTravelUnchanged;
    procedure TestBarAndPaletteMirrorSelectedColorBothWays;
    procedure TestStylesOtherThanTheTwoDropStylesAreCoerced;
    procedure TestButtonDropAnyClickDropsAndAPickApplies;
    procedure TestPressWhileDroppedClosesAndDoesNotReopen;
    procedure TestMoreColorsClosesTheCardBeforeTheDialog;
    procedure TestOnAToolBarAndOnAPanel;
    procedure TestRightToLeftCardLinesUpWithTheRightEdge;
    procedure TestDefaultButtonStoresNothingOfThePalette;
    procedure TestChangedPaletteRoundTripsUnderTheButton;
    procedure TestPaletteBoundsInAFormFileStillLoad;
    procedure TestNoWindowOfTheCardOutlivesTheButton;
    procedure TestCardIsMeasuredAtTheScreenPPI;
    procedure TestThePalettesFrameIsTheCardsOnlyFrame;
  end;

implementation

const
  BtnW = 44;
  BtnH = 28;
  { Where the test form (never shown, but with a window) sits on the screen: far enough from
    the work area's left edge for a card wider than the button to open to either side. }
  FormX = 600;
  FormY = 100;

{ ---- TCardHeadless ---- }

function TCardHeadless.PointerPressedOn(AControl: TControl): Boolean;
begin
  Result := (AControl <> nil) and (AControl = PressOn);
end;

function TCardHeadless.WindowActive: Boolean;
begin
  Result := Active;
end;

procedure TCardHeadless.ActivateWindow;
begin
end;

function TCardHeadless.CanDriveAnimation: Boolean;
begin
  Result := False;
end;

constructor TCardHeadless.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  AnimationsEnabled := False;
end;

procedure TCardHeadless.ShowPopupWindow;
begin
  Inc(Shown);
  Active := True;   // a shown popover has the activation
end;

procedure TCardHeadless.Deactivate;
begin
  Active := False;
  PopupWindow.OnDeactivate(PopupWindow);
end;

function TCardHeadless.FrameRect: TRect;
begin
  Result := PopupWindow.BoundsRect;
end;

{ ---- TColorTool ---- }

function TColorTool.CreateCard: TTyCustomPopover;
begin
  Result := TCardHeadless.Create(Self);
end;

function TColorTool.Shown: Integer;
begin
  Result := TheCard.Shown;
end;

procedure TColorTool.Press(AX, AY: Integer);
begin
  MouseDown(mbLeft, [], AX, AY);
end;

procedure TColorTool.Release(AX, AY: Integer);
begin
  MouseUp(mbLeft, [], AX, AY);
  if (AX >= 0) and (AY >= 0) and (AX < Width) and (AY < Height) then
    Click;
end;

function TColorTool.Bar: TColor;
begin
  Result := ColorBarColor;
end;

function TColorTool.TheCard: TCardHeadless;
begin
  Result := DropdownPopover as TCardHeadless;
end;

{ ---- fixture ---- }

procedure TColorToolButtonTest.SetUp;
begin
  FLog := TStringList.Create;
  FApplied := clBlack;
  FActionAtApply := clBlack;
  FExecColor := clBlack;
  FForm := TForm.CreateNew(nil);
  FForm.BorderStyle := bsNone;
  FForm.SetBounds(FormX, FormY, 400, 300);
  FBtn := TColorTool.Create(FForm);
  FBtn.Parent := FForm;
  FBtn.Caption := 'A';
  FBtn.SetBounds(10, 10, BtnW, BtnH);
  FBtn.HandleNeeded;   // the button drops its card through ShowFor once it has a window
  FBtn.OnApplyColor := @LogApply;
  FBtn.OnChange := @LogChange;
  FBtn.OnClick := @LogClick;
end;

procedure TColorToolButtonTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FLog);
end;

procedure TColorToolButtonTest.LogApply(Sender: TObject; AColor: TColor);
var
  s: string;
begin
  FApplied := AColor;
  if (Sender is TControl) and (TControl(Sender).Action is TColorAction) then
    FActionAtApply := TColorAction(TControl(Sender).Action).Color;
  s := 'apply';
  if (Sender is TTyCustomColorToolButton) and TTyCustomColorToolButton(Sender).DroppedDown then
    s := s + '(card up)';
  FLog.Add(s);
end;

procedure TColorToolButtonTest.LogChange(Sender: TObject);
begin
  FLog.Add('change');
end;

procedure TColorToolButtonTest.LogClick(Sender: TObject);
begin
  FLog.Add('click');
end;

procedure TColorToolButtonTest.LogExecute(Sender: TObject);
begin
  FExecColor := (Sender as TColorAction).Color;
  FLog.Add('execute');
end;

procedure TColorToolButtonTest.MoreColors(Sender: TObject; var AColor: TColor;
  var AHandled, AAccepted: Boolean);
begin
  FMoreSawDropped := FBtn.DroppedDown;
  AColor := clPurple;
  AHandled := True;
  AAccepted := True;
end;

function TColorToolButtonTest.ArrowX: Integer;
begin
  Result := FBtn.Width - 3;
end;

procedure TColorToolButtonTest.ClickAt(AX: Integer);
begin
  if FBtn.DroppedDown then
  begin
    FBtn.TheCard.PressOn := FBtn;
    FBtn.TheCard.Deactivate;
  end;
  FBtn.Press(AX, BtnH div 2);
  FBtn.Release(AX, BtnH div 2);
  FBtn.TheCard.PressOn := nil;
end;

function TColorToolButtonTest.FormText(AForm: TComponent): string;
var
  bin: TMemoryStream;
  txt: TStringStream;
begin
  bin := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    bin.WriteComponent(AForm);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    Result := txt.DataString;
  finally
    txt.Free;
    bin.Free;
  end;
end;

function TColorToolButtonTest.LoadForm(const AText: string): TForm;
var
  bin: TMemoryStream;
  txt: TStringStream;
begin
  RegisterClasses([TTyColorToolButton]);
  bin := TMemoryStream.Create;
  txt := TStringStream.Create(AText);
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    Result := TForm.CreateNew(nil);
    try
      bin.ReadComponent(Result);
    except
      Result.Free;
      raise;
    end;
  finally
    txt.Free;
    bin.Free;
  end;
end;

{ ---- tests ---- }

{ Turns red when the class publishes the drop-down parts it runs itself (ColorBarColor,
  DropdownMenu, DropdownPopover), or loses SelectedColor / Palette / OnApplyColor / OnChange,
  or its defaults stop being a split button with a colour bar. }
procedure TColorToolButtonTest.TestPublishedSurface;
var
  b: TTyColorToolButton;
begin
  b := TTyColorToolButton.Create(nil);
  try
    AssertTrue('SelectedColor', IsPublishedProp(b, 'SelectedColor'));
    AssertTrue('Palette', IsPublishedProp(b, 'Palette'));
    AssertTrue('OnApplyColor', IsPublishedProp(b, 'OnApplyColor'));
    AssertTrue('OnChange', IsPublishedProp(b, 'OnChange'));
    AssertTrue('Action', IsPublishedProp(b, 'Action'));
    AssertFalse('ColorBarColor is SelectedColor''s', IsPublishedProp(b, 'ColorBarColor'));
    AssertFalse('no DropdownMenu', IsPublishedProp(b, 'DropdownMenu'));
    AssertFalse('no DropdownPopover', IsPublishedProp(b, 'DropdownPopover'));
    AssertTrue('a split button', b.Style = tbsDropDown);
    AssertTrue('with a bar', b.ShowColorBar);
    AssertEquals('automatic', clDefault, b.SelectedColor);
    AssertNotNull('it has its palette', b.Palette);
    AssertTrue('a sub-component', csSubComponent in b.Palette.ComponentStyle);
    AssertTrue('owned by the button', b.Palette.Owner = b);
    AssertTrue('it has no parent while the card is closed', b.Palette.Parent = nil);
    AssertFalse('closed', b.DroppedDown);
  finally
    b.Free;
  end;
end;

{ Turns red when a click on the button does not apply SelectedColor before OnClick runs, or
  hands OnApplyColor another colour. }
procedure TColorToolButtonTest.TestClickAppliesThenClicks;
begin
  FBtn.SelectedColor := clBlue;
  FLog.Clear;
  ClickAt(5);
  AssertEquals('apply, then the ordinary click', 'apply,click', FLog.CommaText);
  AssertEquals('with the button''s colour', clBlue, FApplied);
  AssertFalse('the card stays closed', FBtn.DroppedDown);
end;

{ Turns red when the arrow does not drop the card, or drops it with an arrow, or not lined up
  with the button's left edge under it, or applies or clicks as well. }
procedure TColorToolButtonTest.TestArrowDropsTheCardUnderTheButton;
var
  r: TRect;
  tl: TPoint;
begin
  tl := FBtn.ClientToScreen(Point(0, 0));
  ClickAt(ArrowX);
  AssertTrue('dropped', FBtn.DroppedDown);
  AssertTrue('through ShowFor: the card is up for the button', FBtn.TheCard.ShownFor = FBtn);
  AssertEquals('once', 1, FBtn.Shown);
  AssertEquals('nothing applied or clicked', '', FLog.CommaText);
  AssertTrue('the card is the palette', FBtn.TheCard.Content = FBtn.Palette);
  AssertTrue('and holds it now', FBtn.Palette.Parent <> nil);
  AssertFalse('no arrow', FBtn.TheCard.ShowArrow);
  AssertTrue('under, from the left edge', FBtn.TheCard.Placement = ppBottomLeft);
  r := FBtn.TheCard.FrameRect;
  AssertEquals('its left edge is the button''s', tl.X, r.Left);
  AssertTrue('below the button', r.Top >= tl.Y + BtnH);
  FBtn.CloseUp;
  AssertFalse('CloseUp closes it', FBtn.DroppedDown);
  AssertTrue('the palette goes back to no parent', FBtn.Palette.Parent = nil);
  FBtn.DropDown;
  AssertTrue('DropDown drops it', FBtn.DroppedDown);
end;

{ THE order. Turns red when a pick in the card does not first make the colour SelectedColor
  (OnChange), then close the card, then apply (action colour, OnApplyColor, OnClick). }
procedure TColorToolButtonTest.TestPickSetsClosesAppliesInThatOrder;
begin
  ClickAt(ArrowX);
  FLog.Clear;
  FBtn.Palette.PickColor(clRed);
  AssertEquals('change, then apply with the card closed, then click',
    'change,apply,click', FLog.CommaText);
  AssertEquals('the picked colour', clRed, FApplied);
  AssertEquals('is the button''s', clRed, FBtn.SelectedColor);
  AssertFalse('closed', FBtn.DroppedDown);
end;

{ Turns red when picking the colour already selected does not apply it, or fires OnChange. }
procedure TColorToolButtonTest.TestPickOfTheSameColourAppliesWithoutOnChange;
begin
  FBtn.SelectedColor := clRed;
  ClickAt(ArrowX);
  FLog.Clear;
  FBtn.Palette.PickColor(clRed);
  AssertEquals('applied, no change', 'apply,click', FLog.CommaText);
end;

{ Turns red when the button does not write SelectedColor into its action's published Color
  before the action runs. }
procedure TColorToolButtonTest.TestActionColorIsWrittenBeforeExecute;
var
  act: TColorAction;
begin
  act := TColorAction.Create(FForm);
  act.OnExecute := @LogExecute;
  FBtn.OnClick := nil;
  FBtn.Action := act;
  FBtn.SelectedColor := clGreen;
  FLog.Clear;
  ClickAt(5);
  AssertEquals('apply, then the action', 'apply,execute', FLog.CommaText);
  AssertEquals('the action had the colour by OnApplyColor already', clGreen, FActionAtApply);
  AssertEquals('the action ran with the button''s colour', clGreen, FExecColor);
  ClickAt(ArrowX);
  FBtn.Palette.PickColor(clNavy);
  AssertEquals('a pick reaches the action too', clNavy, FExecColor);
  AssertEquals('and stays there', clNavy, act.Color);
end;

{ Turns red when binding the action, or loading, or changing SelectedColor, overwrites the
  action's colour: only applying writes it. }
procedure TColorToolButtonTest.TestActionColorIsLeftAloneUntilApplied;
var
  act: TColorAction;
begin
  act := TColorAction.Create(FForm);
  act.Color := clYellow;
  FBtn.Action := act;
  AssertEquals('binding leaves it', clYellow, act.Color);
  FBtn.SelectedColor := clMaroon;
  AssertEquals('a new SelectedColor leaves it', clYellow, act.Color);
  FBtn.ApplyColor;
  AssertEquals('applying writes it', clMaroon, act.Color);
end;

{ Turns red when an action without a Color property is not simply executed (or the RTTI write
  raises). }
procedure TColorToolButtonTest.TestActionWithoutColorIsJustExecuted;
var
  act: TAction;
begin
  act := TAction.Create(FForm);
  act.OnExecute := @LogClick;
  FBtn.OnClick := nil;
  FBtn.Action := act;
  FLog.Clear;
  ClickAt(5);
  AssertEquals('applied and executed', 'apply,click', FLog.CommaText);
end;

{ Turns red when clDefault or clNone is turned into a colour on its way to the bar, the
  palette's mark, OnApplyColor or the action. }
procedure TColorToolButtonTest.TestSentinelsTravelUnchanged;
var
  act: TColorAction;
  e: Integer;
begin
  act := TColorAction.Create(FForm);
  act.OnExecute := @LogExecute;   // an action with no handler disables itself when it runs
  FBtn.OnClick := nil;
  FBtn.Action := act;
  FBtn.Palette.Sections := FBtn.Palette.Sections + [cpsNoColor];

  FBtn.SelectedColor := clNone;
  AssertEquals('bar: clNone', clNone, FBtn.Bar);
  AssertEquals('palette: clNone', clNone, FBtn.Palette.SelectedColor);
  e := FBtn.Palette.SelectedEntry;
  AssertTrue('the No Color row is marked', (e >= 0) and (FBtn.Palette.EntryKind(e) = cpsNoColor));
  FBtn.ApplyColor;
  AssertEquals('OnApplyColor: clNone', clNone, FApplied);
  AssertEquals('action: clNone', clNone, act.Color);

  ClickAt(ArrowX);
  FBtn.Palette.PickColor(clDefault);
  AssertEquals('picked Automatic: clDefault', clDefault, FBtn.SelectedColor);
  AssertEquals('bar: clDefault', clDefault, FBtn.Bar);
  e := FBtn.Palette.SelectedEntry;
  AssertTrue('the Automatic row is marked', (e >= 0) and (FBtn.Palette.EntryKind(e) = cpsAutomatic));
  AssertEquals('OnApplyColor: clDefault', clDefault, FApplied);
  AssertEquals('action: clDefault', clDefault, act.Color);
end;

{ Turns red when the bar or the palette's mark does not follow SelectedColor, or SelectedColor
  does not follow the palette's SelectedColor set from code, or OnChange fires other than once
  per change. }
procedure TColorToolButtonTest.TestBarAndPaletteMirrorSelectedColorBothWays;
begin
  FBtn.SelectedColor := clRed;
  AssertEquals('bar', clRed, FBtn.Bar);
  AssertEquals('palette', clRed, FBtn.Palette.SelectedColor);
  AssertEquals('one OnChange', 'change', FLog.CommaText);
  FBtn.SelectedColor := clRed;
  AssertEquals('none for the same colour', 'change', FLog.CommaText);
  FBtn.Palette.SelectedColor := clBlue;
  AssertEquals('the palette leads too', clBlue, FBtn.SelectedColor);
  AssertEquals('bar follows', clBlue, FBtn.Bar);
  AssertEquals('one more OnChange', 'change,change', FLog.CommaText);
  AssertEquals('nothing applied by a mere change', clBlack, FApplied);
end;

{ Turns red when a style other than tbsDropDown / tbsButtonDrop is taken as it is. }
procedure TColorToolButtonTest.TestStylesOtherThanTheTwoDropStylesAreCoerced;
begin
  FBtn.Style := tbsButtonDrop;
  AssertTrue('tbsButtonDrop stays', FBtn.Style = tbsButtonDrop);
  FBtn.Style := tbsCheck;
  AssertTrue('tbsCheck becomes tbsDropDown', FBtn.Style = tbsDropDown);
  FBtn.Style := tbsButtonDrop;
  FBtn.Style := tbsButton;
  AssertTrue('tbsButton becomes tbsDropDown', FBtn.Style = tbsDropDown);
  FBtn.Style := tbsSeparator;
  AssertTrue('tbsSeparator becomes tbsDropDown', FBtn.Style = tbsDropDown);
  AssertEquals('and keeps its width', BtnW, FBtn.Width);
end;

{ Turns red when a click on a tbsButtonDrop applies (or runs OnClick) instead of only dropping,
  or a pick in its card does not apply. }
procedure TColorToolButtonTest.TestButtonDropAnyClickDropsAndAPickApplies;
begin
  FBtn.Style := tbsButtonDrop;
  ClickAt(5);
  AssertTrue('any click drops', FBtn.DroppedDown);
  AssertEquals('and does nothing else', '', FLog.CommaText);
  FBtn.Palette.PickColor(clTeal);
  AssertEquals('a pick applies', 'change,apply,click', FLog.CommaText);
  FLog.Clear;
  ClickAt(5);
  ClickAt(5);
  AssertFalse('a second click closes it', FBtn.DroppedDown);
  AssertEquals('applying nothing', '', FLog.CommaText);
end;

{ Turns red when the press that closes the card opens it again (the #296 rule, through this
  button's own card). }
procedure TColorToolButtonTest.TestPressWhileDroppedClosesAndDoesNotReopen;
begin
  ClickAt(ArrowX);
  ClickAt(ArrowX);
  AssertFalse('closed', FBtn.DroppedDown);
  AssertEquals('shown once', 1, FBtn.Shown);
  ClickAt(ArrowX);
  AssertTrue('the next press opens it', FBtn.DroppedDown);
  ClickAt(5);
  AssertFalse('a press on the main area closes it', FBtn.DroppedDown);
  AssertEquals('and applies', 'apply,click', FLog.CommaText);
end;

type
  TPaletteCrack = class(TTyCustomColorPalette);

{ Turns red when More Colors leaves the card up behind the dialog it opens, or the colour it
  returns is not picked and applied. }
procedure TColorToolButtonTest.TestMoreColorsClosesTheCardBeforeTheDialog;
var
  i, more: Integer;
begin
  FBtn.Palette.OnMoreColors := @MoreColors;
  ClickAt(ArrowX);
  more := -1;
  for i := 0 to FBtn.Palette.EntryCount - 1 do
    if FBtn.Palette.EntryKind(i) = cpsMoreColors then more := i;
  AssertTrue('the card has a More Colors row', more >= 0);
  FMoreSawDropped := True;
  TPaletteCrack(FBtn.Palette).ActivateEntry(more);
  AssertFalse('the card was closed when the dialog came', FMoreSawDropped);
  AssertEquals('the colour is the button''s', clPurple, FBtn.SelectedColor);
  AssertEquals('and applied', 'change,apply,click', FLog.CommaText);
  AssertEquals('it is a recent colour', clPurple, FBtn.Palette.RecentColor(0));
end;

{ Turns red when the button works only with one kind of parent. }
procedure TColorToolButtonTest.TestOnAToolBarAndOnAPanel;
var
  bar: TTyToolBar;
  pnl: TTyPanel;
begin
  bar := TTyToolBar.Create(FForm);
  bar.Parent := FForm;
  bar.SetBounds(0, 100, 300, 36);
  FBtn.Parent := bar;
  FBtn.SetBounds(4, 4, BtnW, BtnH);
  FBtn.HandleNeeded;   // a new parent: the button's window is made again
  ClickAt(ArrowX);
  AssertTrue('drops on a tool bar', FBtn.DroppedDown);
  FBtn.Palette.PickColor(clLime);
  AssertEquals('and applies there', 'change,apply,click', FLog.CommaText);
  FLog.Clear;
  pnl := TTyPanel.Create(FForm);
  pnl.Parent := FForm;
  pnl.SetBounds(0, 150, 300, 60);
  FBtn.Parent := pnl;
  FBtn.SetBounds(4, 4, BtnW, BtnH);
  FBtn.HandleNeeded;
  ClickAt(ArrowX);
  AssertTrue('drops on a panel', FBtn.DroppedDown);
  FBtn.Palette.PickColor(clFuchsia);
  AssertEquals('and applies there', 'change,apply,click', FLog.CommaText);
end;

{ Turns red when a right-to-left button drops its card from the left edge: the popover does not
  mirror its placement, so the button asks for ppBottomRight -- the card's right edge on the
  button's right edge. }
procedure TColorToolButtonTest.TestRightToLeftCardLinesUpWithTheRightEdge;
var
  r: TRect;
  tl: TPoint;
begin
  FBtn.BiDiMode := bdRightToLeft;
  tl := FBtn.ClientToScreen(Point(0, 0));
  ClickAt(3);   // right to left, the arrow part is the button's left end (#299)
  AssertTrue('dropped', FBtn.DroppedDown);
  AssertTrue('placed from the right edge', FBtn.TheCard.Placement = ppBottomRight);
  r := FBtn.TheCard.FrameRect;
  AssertEquals('its right edge is the button''s', tl.X + BtnW, r.Right);
  AssertTrue('so it reaches out to the left of the button', r.Left < tl.X);
  FBtn.CloseUp;
  FBtn.BiDiMode := bdLeftToRight;
  FBtn.DropDown;
  AssertTrue('left to right again', FBtn.TheCard.Placement = ppBottomLeft);
end;

{ Turns red when a button nobody changed writes anything of its palette (or its own defaults)
  into the form file: the palette's Left / Top / size / TabOrder / Name, its SelectedColor, or
  Style / ShowColorBar / SelectedColor of the button. }
procedure TColorToolButtonTest.TestDefaultButtonStoresNothingOfThePalette;
var
  src: TForm;
  b: TTyColorToolButton;
  s: string;
begin
  src := TForm.CreateNew(nil);
  try
    src.Name := 'SrcForm';
    b := TTyColorToolButton.Create(src);
    b.Name := 'BtnColor';
    b.Parent := src;
    s := FormText(src);
    AssertTrue('the button is there', Pos('object BtnColor: TTyColorToolButton', s) > 0);
    AssertEquals('nothing of the palette: ' + s, 0, Pos('Palette', s));
    AssertEquals('no Style', 0, Pos('Style =', s));
    AssertEquals('no ShowColorBar', 0, Pos('ShowColorBar', s));
    AssertEquals('no SelectedColor', 0, Pos('SelectedColor', s));
  finally
    src.Free;
  end;
end;

{ Turns red when the palette's settings are not stored under the button and read back into its
  palette, or the palette's own position, size, tab order or mark leak into the file. }
procedure TColorToolButtonTest.TestChangedPaletteRoundTripsUnderTheButton;
var
  src, dst: TForm;
  b: TTyColorToolButton;
  s: string;
begin
  src := TForm.CreateNew(nil);
  dst := nil;
  try
    src.Name := 'SrcForm';
    b := TTyColorToolButton.Create(src);
    b.Name := 'BtnColor';
    b.Parent := src;
    b.SelectedColor := clBlue;
    b.Palette.Sections := [cpsNoColor, cpsStandard, cpsMoreColors];
    b.Palette.StandardColors.AssignColors([clRed, clLime, clBlue]);
    b.Palette.Columns := 6;
    b.Palette.NoColorCaption := 'No Highlight';
    s := FormText(src);
    AssertTrue('Sections under the button: ' + s, Pos('Palette.Sections = [cpsNoColor, cpsStandard, cpsMoreColors]', s) > 0);
    AssertTrue('Columns', Pos('Palette.Columns = 6', s) > 0);
    AssertTrue('the caption', Pos('Palette.NoColorCaption = ''No Highlight''', s) > 0);
    AssertTrue('the colour set', Pos('Palette.StandardColors = <', s) > 0);
    AssertTrue('the button''s colour', Pos('SelectedColor = clBlue', s) > 0);
    AssertEquals('not the palette''s mark', 0, Pos('Palette.SelectedColor', s));
    AssertEquals('not its Left', 0, Pos('Palette.Left', s));
    AssertEquals('not its Top', 0, Pos('Palette.Top', s));
    AssertEquals('not its Width', 0, Pos('Palette.Width', s));
    AssertEquals('not its Height', 0, Pos('Palette.Height', s));
    AssertEquals('not its TabOrder', 0, Pos('Palette.TabOrder', s));
    AssertEquals('not its Name', 0, Pos('Palette.Name', s));
    dst := LoadForm(s);
    b := dst.FindComponent('BtnColor') as TTyColorToolButton;
    AssertNotNull('the button came back', b);
    AssertTrue('Sections', b.Palette.Sections = [cpsNoColor, cpsStandard, cpsMoreColors]);
    AssertEquals('Columns', 6, b.Palette.Columns);
    AssertEquals('caption', 'No Highlight', b.Palette.NoColorCaption);
    AssertEquals('three standard colours', 3, b.Palette.StandardColors.Count);
    AssertEquals('the second', clLime, b.Palette.StandardColors[1].Color);
    AssertEquals('SelectedColor', clBlue, b.SelectedColor);
    AssertEquals('mirrored into the palette after loading', clBlue, b.Palette.SelectedColor);
    AssertTrue('still a sub-component of its own button', b.Palette.Owner = b);
  finally
    dst.Free;
    src.Free;
  end;
end;

{ Turns red when a form file that does carry the palette's position, size, alignment or tab
  order (another writer's, or one edited by hand) no longer loads. }
procedure TColorToolButtonTest.TestPaletteBoundsInAFormFileStillLoad;
const
  CText =
    'object SrcForm: TForm' + LineEnding +
    '  object BtnColor: TTyColorToolButton' + LineEnding +
    '    Left = 8' + LineEnding +
    '    Top = 8' + LineEnding +
    '    Width = 44' + LineEnding +
    '    Height = 28' + LineEnding +
    '    Palette.Left = 12' + LineEnding +
    '    Palette.Top = 5' + LineEnding +
    '    Palette.Width = 300' + LineEnding +
    '    Palette.Height = 20' + LineEnding +
    '    Palette.TabOrder = 3' + LineEnding +
    '    Palette.Align = alClient' + LineEnding +
    '    Palette.VariantRows = 2' + LineEnding +
    '  end' + LineEnding +
    'end' + LineEnding;
var
  dst: TForm;
  b: TTyColorToolButton;
begin
  dst := LoadForm(CText);
  try
    b := dst.FindComponent('BtnColor') as TTyColorToolButton;
    AssertNotNull('loaded', b);
    AssertEquals('the rest of the palette came through', 2, b.Palette.VariantRows);
    AssertTrue('and it still has no parent', b.Palette.Parent = nil);
  finally
    dst.Free;
  end;
end;

{ Turns red when the card's window, or the card, outlives the button. }
procedure TColorToolButtonTest.TestNoWindowOfTheCardOutlivesTheButton;
var
  before: Integer;
  b: TColorTool;
begin
  before := Screen.CustomFormCount;
  b := TColorTool.Create(nil);
  try
    b.Parent := FForm;
    b.SetBounds(10, 60, BtnW, BtnH);
    b.HandleNeeded;
    b.DropDown;
    AssertTrue('dropped', b.DroppedDown);
    AssertTrue('the card has a window now', Screen.CustomFormCount > before);
  finally
    b.Free;
  end;
  AssertEquals('no window left behind', before, Screen.CustomFormCount);
end;

{ Turns red when the card window is sized from the palette at some other PPI than the one it
  paints at in that window: the popover places its window at the screen's PPI and the palette,
  once in it, sizes itself at the window's, so a palette measured at the form file's 96 was cut
  off at 150 %. }
procedure TColorToolButtonTest.TestCardIsMeasuredAtTheScreenPPI;
var
  oldX, oldY, w96, h96: Integer;
  r: TRect;
  b: TColorTool;
  ref: TTyColorPalette;
  s: string;
begin
  ref := TTyColorPalette.Create(nil);
  try
    ref.Font.PixelsPerInch := 96;
    w96 := 0;
    h96 := 0;
    ref.GetPreferredSize(w96, h96, True);
  finally
    ref.Free;
  end;
  oldX := ScreenInfo.PixelsPerInchX;
  oldY := ScreenInfo.PixelsPerInchY;
  b := nil;
  try
    ScreenInfo.PixelsPerInchX := 144;
    ScreenInfo.PixelsPerInchY := 144;
    Screen.UpdateScreen;
    b := TColorTool.Create(FForm);
    b.Parent := FForm;
    b.SetBounds(10, 60, BtnW, BtnH);
    { What a form designed at 96 leaves the palette with: it is no control of the form, so
      the form's scaling never reaches it. }
    b.Palette.Font.PixelsPerInch := 96;
    b.HandleNeeded;
    b.DropDown;
    AssertEquals('the palette at the screen''s PPI', 144, b.Palette.Font.PixelsPerInch);
    AssertTrue(Format('wider at 144 (%d, %d at 96)', [b.Palette.Width, w96]),
      b.Palette.Width > w96 * 14 div 10);
    AssertTrue(Format('taller at 144 (%d, %d at 96)', [b.Palette.Height, h96]),
      b.Palette.Height > h96 * 14 div 10);
    r := b.TheCard.FrameRect;
    AssertTrue(Format('the card window holds it (%d >= %d)', [r.Right - r.Left, b.Palette.Width]),
      r.Right - r.Left >= b.Palette.Width);
    AssertTrue('and its height', r.Bottom - r.Top >= b.Palette.Height);
    b.CloseUp;
    s := FormText(FForm);
    AssertEquals('the PPI it was given is not stored: ' + s, 0, Pos('Palette', s));
  finally
    b.Free;
    ScreenInfo.PixelsPerInchX := oldX;
    ScreenInfo.PixelsPerInchY := oldY;
    Screen.UpdateScreen;
  end;
end;

{ Turns red when the popover keeps its own padding and border round the palette: the card then
  shows two frames, one inside the other. The palette's frame is the card's. }
procedure TColorToolButtonTest.TestThePalettesFrameIsTheCardsOnlyFrame;
var
  r: TRect;
begin
  FBtn.DropDown;
  r := FBtn.TheCard.FrameRect;
  AssertEquals('the card window is the palette''s width', FBtn.Palette.Width, r.Right - r.Left);
  AssertEquals('and its height', FBtn.Palette.Height, r.Bottom - r.Top);
  AssertEquals('the palette fills it from the corner', 0, FBtn.Palette.Left);
  AssertEquals('both ways', 0, FBtn.Palette.Top);
end;

initialization
  RegisterTest(TColorToolButtonTest);
end.
