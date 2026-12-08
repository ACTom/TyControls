unit test.toolbutton.states;
{$mode objfpc}{$H+}

{ #449. The tool button's VCL states: a linked action's Checked is Down (TToolButtonActionLink),
  and Marked / Indeterminate are drawn.

  The action link follows LCL's and VCL's rule, not the speed button's: every style but the two
  space holders, grouped radios included. Marked is a fill from '--toolbar-marked-background'
  under the content; Indeterminate draws the content at '--toolbar-indeterminate-opacity' over
  the button's own background and never draws the button down. The paint tests render the
  button off a bar in a pixel theme (white face, black text, no border), as
  test.toolbar.arrowwidth does. }

interface

uses
  Classes, SysUtils, Types, Math, TypInfo, Controls, Forms, Graphics, ActnList,
  fpcunit, testregistry, BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Button, tyControls.ImageCollection,
  tyControls.GlyphButtons, tyControls.ToolBar,
  test.toolbar.dropdownpopover;   // TPopHeadless / TDropTool: a popover up for a button, headless

type
  { A linked action's Checked drives Down. }
  TToolBtnAction449Test = class(TTestCase)
  private
    FForm: TForm;
    FBar: TTyToolBar;
    FList: TActionList;
    FAct: TAction;
    FRuns: Integer;
    procedure Run(Sender: TObject);
    function MakeTool(AStyle: TTyToolButtonStyle): TTyToolButton;
    function MakeAction: TAction;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheActionsCheckedIsDown;
    procedure TestAssigningACheckedActionPressesIt;
    procedure TestAPlainButtonFollowsItToo;
    procedure TestASpaceHolderDoesNot;
    procedure TestAClickOnAPlainButtonTogglesAnAutoCheckAction;
    procedure TestAClickOnACheckButtonTogglesBoth;
    procedure TestAGroupOfRadiosFollowsAGroupOfActions;
  end;

  { Marked and Indeterminate: published, what they do to Down and the states, and the paint. }
  TToolBtnStates449Test = class(TTestCase)
  private
    FForm: TForm;
    FCtl: TTyStyleController;
    FIcons: TTyVirtualImageList;
    function MakeTool(const ACaption: string): TTyToolButton;
    function Shot(AButton: TTyToolButton): TBGRABitmap;
    { The darkest red channel of the button's pixels: 0 for full black ink, 255 for none. }
    function Darkest(AButton: TTyToolButton): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestBothArePublishedAndOffByDefault;
    procedure TestTheThemesMarkedFillIsItsSelection;
    procedure TestTheThemesIndeterminateOpacityIsItsDisabledOpacity;
    procedure TestIndeterminateReleasesDown;
    procedure TestIndeterminateIsNeverDrawnDown;
    procedure TestAClickLeavesItIndeterminate;
    procedure TestMarkedFillsTheButton;
    procedure TestADisabledButtonIsNotMarked;
    procedure TestIndeterminateFadesTheCaption;
    procedure TestOneButtonsStyleOverrideSetsTheOpacity;
    procedure TestIndeterminateFadesAnImageToo;
    procedure TestIndeterminateLeavesTheBackgroundAndTheMarkedFill;
    procedure TestIndeterminateLeavesThePressedArrowZone;
  end;

implementation

type
  TToolCrack = class(TTyToolButton);
  TButtonCrack = class(TTyCustomButton);

{ ---- action link ---- }

procedure TToolBtnAction449Test.Run(Sender: TObject);
begin
  Inc(FRuns);
end;

procedure TToolBtnAction449Test.SetUp;
begin
  FRuns := 0;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 200);
  FBar := TTyToolBar.Create(FForm);
  FBar.Parent := FForm;
  FList := TActionList.Create(FForm);
  FAct := MakeAction;
end;

procedure TToolBtnAction449Test.TearDown;
begin
  FreeAndNil(FForm);
end;

function TToolBtnAction449Test.MakeAction: TAction;
begin
  Result := TAction.Create(FForm);
  Result.ActionList := FList;
  Result.Caption := 'Act';
  Result.OnExecute := @Run;
end;

function TToolBtnAction449Test.MakeTool(AStyle: TTyToolButtonStyle): TTyToolButton;
begin
  Result := TTyToolButton.Create(FForm);
  Result.Parent := FBar;
  Result.Style := AStyle;
end;

{ Red when the tool button is not an ITyActionCheckable, or its link is not the check link. }
procedure TToolBtnAction449Test.TestTheActionsCheckedIsDown;
var
  b: TTyToolButton;
begin
  b := MakeTool(tbsCheck);
  b.Action := FAct;
  AssertFalse('setup: up', b.Down);
  FAct.Checked := True;
  AssertTrue('the action''s Checked presses it', b.Down);
  FAct.Checked := False;
  AssertFalse('and releases it', b.Down);
  AssertEquals('pushing its state does not run the action', 0, FRuns);
end;

{ Red when ActionChange does not hand the action's Checked over. }
procedure TToolBtnAction449Test.TestAssigningACheckedActionPressesIt;
var
  b: TTyToolButton;
begin
  b := MakeTool(tbsCheck);
  FAct.Checked := True;
  b.Action := FAct;
  AssertTrue('assigned checked, it is down', b.Down);
  AssertEquals('and the action did not run', 0, FRuns);
end;

{ Red when only a tbsCheck follows (LCL's and VCL's link follow every style). }
procedure TToolBtnAction449Test.TestAPlainButtonFollowsItToo;
var
  b, d: TTyToolButton;
begin
  b := MakeTool(tbsButton);
  b.Action := FAct;
  FAct.Checked := True;
  AssertTrue('a tbsButton shows its action checked', b.Down);
  d := MakeTool(tbsDropDown);
  d.Action := MakeAction;
  TAction(d.Action).Checked := True;
  AssertTrue('so does a tbsDropDown', d.Down);
end;

{ Red when a separator or a divider takes the action's Checked. }
procedure TToolBtnAction449Test.TestASpaceHolderDoesNot;
var
  s, v: TTyToolButton;
begin
  s := MakeTool(tbsSeparator);
  s.Action := FAct;
  v := MakeTool(tbsDivider);
  v.Action := FAct;
  FAct.Checked := True;
  AssertFalse('a separator is not a button', s.Down);
  AssertFalse('nor a divider', v.Down);
end;

{ Red when a plain tool button does not follow: only the link can press it. }
procedure TToolBtnAction449Test.TestAClickOnAPlainButtonTogglesAnAutoCheckAction;
var
  b: TTyToolButton;
begin
  b := MakeTool(tbsButton);
  FAct.AutoCheck := True;
  b.Action := FAct;
  b.Click;
  AssertEquals('the click ran the action', 1, FRuns);
  AssertTrue('which checked itself', FAct.Checked);
  AssertTrue('and pressed the button', b.Down);
  b.Click;
  AssertFalse('a second click unchecks it', FAct.Checked);
  AssertFalse('and releases the button', b.Down);
end;

{ The check button flips Down itself, then the AutoCheck action catches up: they agree. }
procedure TToolBtnAction449Test.TestAClickOnACheckButtonTogglesBoth;
var
  b: TTyToolButton;
begin
  b := MakeTool(tbsCheck);
  FAct.AutoCheck := True;
  b.Action := FAct;
  b.Click;
  AssertTrue('down', b.Down);
  AssertTrue('checked', FAct.Checked);
  FAct.Checked := False;
  AssertFalse('the link still holds after the click', b.Down);
  b.Click;
  AssertTrue('down again', b.Down);
  AssertTrue('checked again', FAct.Checked);
  AssertEquals('two runs', 2, FRuns);
end;

{ Red under the speed button's rule (a radio whose group may not be all up is not linked): the
  alignment group -- three grouped radios, three actions in one GroupIndex -- would not follow
  an action checked from code. }
procedure TToolBtnAction449Test.TestAGroupOfRadiosFollowsAGroupOfActions;
var
  b: array[0..2] of TTyToolButton;
  a: array[0..2] of TAction;
  i: Integer;
begin
  for i := 0 to 2 do
  begin
    b[i] := MakeTool(tbsCheck);
    b[i].Grouped := True;
    if i = 0 then a[i] := FAct else a[i] := MakeAction;
    a[i].GroupIndex := 1;
    b[i].Action := a[i];
  end;
  a[0].Checked := True;
  AssertTrue('setup: the first is down', b[0].Down);
  a[2].Checked := True;
  AssertTrue('the third action checked presses the third button', b[2].Down);
  AssertFalse('and its group releases the first', b[0].Down);
  AssertFalse('the first action is unchecked by its own group', a[0].Checked);
  a[1].Checked := True;
  AssertTrue('the middle one', b[1].Down);
  AssertFalse('the third is up', b[2].Down);
end;

{ ---- Marked / Indeterminate ---- }

const
  CStatesTheme =
    ':root { --toolbar-marked-background: #FF0000; --toolbar-indeterminate-opacity: 0.5; }'
    + ' TyButton { background: #FFFFFF; color: #000000; border-color: #FFFFFF;'
    + ' border-width: 0; border-radius: 0; padding: 3px 4px; font-size: 12px; opacity: 1; }';

procedure TToolBtnStates449Test.SetUp;
var
  m: TBGRABitmap;
  pics: TTyImageCollection;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 200);
  FCtl := TTyStyleController.Create(FForm);
  FCtl.LoadThemeCss(CStatesTheme);
  pics := TTyImageCollection.Create(FForm);
  m := TBGRABitmap.Create(64, 64, BGRA(0, 200, 0, 255));
  try
    pics.AddBitmap('sq', m);
  finally
    m.Free;
  end;
  FIcons := TTyVirtualImageList.Create(FForm);
  FIcons.Collection := pics;
  FIcons.Names.Text := 'sq';
end;

procedure TToolBtnStates449Test.TearDown;
begin
  FreeAndNil(FForm);
end;

function TToolBtnStates449Test.MakeTool(const ACaption: string): TTyToolButton;
begin
  Result := TTyToolButton.Create(FForm);
  Result.Parent := FForm;
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.Caption := ACaption;
  Result.ShowCaption := ACaption <> '';
  Result.SetBounds(4, 40, 60, 24);
end;

function TToolBtnStates449Test.Shot(AButton: TTyToolButton): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AButton.Width, AButton.Height);
    bmp.Canvas.Brush.Color := clFuchsia;
    bmp.Canvas.FillRect(0, 0, AButton.Width, AButton.Height);
    TButtonCrack(AButton).RenderTo(bmp.Canvas, Rect(0, 0, AButton.Width, AButton.Height), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function TToolBtnStates449Test.Darkest(AButton: TTyToolButton): Integer;
var
  img: TBGRABitmap;
  x, y: Integer;
begin
  Result := 255;
  img := Shot(AButton);
  try
    for y := 0 to img.Height - 1 do
      for x := 0 to img.Width - 1 do
        Result := Min(Result, img.GetPixel(x, y).red);
  finally
    img.Free;
  end;
end;

{ Red when either is not published, or its declared default is not the constructor's False. }
procedure TToolBtnStates449Test.TestBothArePublishedAndOffByDefault;
var
  b: TTyToolButton;
begin
  b := MakeTool('');
  AssertTrue('Marked is published', IsPublishedProp(b, 'Marked'));
  AssertTrue('Indeterminate is published', IsPublishedProp(b, 'Indeterminate'));
  AssertFalse('Marked is off', b.Marked);
  AssertFalse('Indeterminate is off', b.Indeterminate);
  AssertEquals('Marked default False', 0, GetPropInfo(b, 'Marked')^.Default);
  AssertEquals('Indeterminate default False', 0, GetPropInfo(b, 'Indeterminate')^.Default);
end;

{ Red when the base theme's '--toolbar-marked-background' is not its selection colour. }
procedure TToolBtnStates449Test.TestTheThemesMarkedFillIsItsSelection;
var
  c: TTyStyleController;
begin
  c := TTyStyleController.Create(FForm);
  AssertTrue('the token is defined',
    c.Model.ResolveColorToken('--toolbar-marked-background', 1) <> 1);
  AssertEquals('as the selection colour',
    c.Model.ResolveColorToken('--selection', 2),
    c.Model.ResolveColorToken('--toolbar-marked-background', 1));
end;

{ Red when the base theme's '--toolbar-indeterminate-opacity' does not lead to
  '--disabled-opacity' (a theme that dims its disabled controls dims this too). }
procedure TToolBtnStates449Test.TestTheThemesIndeterminateOpacityIsItsDisabledOpacity;
var
  c: TTyStyleController;
  b: TTyToolButton;
begin
  c := TTyStyleController.Create(FForm);
  c.LoadThemeCss(':root { --disabled-opacity: 0.25; }');
  b := MakeTool('MMMMM');
  b.Controller := c;
  AssertEquals('it reads the theme''s disabled opacity', '0.25',
    b.StyleToken('--toolbar-indeterminate-opacity', 'none'));
end;

{ Red when Indeterminate does not bring the button up first, as VCL's does. }
procedure TToolBtnStates449Test.TestIndeterminateReleasesDown;
var
  b: TTyToolButton;
begin
  b := MakeTool('B');
  b.Style := tbsCheck;
  b.Down := True;
  b.Indeterminate := True;
  AssertFalse('set indeterminate, it came up', b.Down);
  b.Indeterminate := False;
  AssertFalse('and clearing it does not press it again', b.Down);
end;

{ Red when an indeterminate button that is down is still given :selected. }
procedure TToolBtnStates449Test.TestIndeterminateIsNeverDrawnDown;
var
  b: TTyToolButton;
begin
  b := MakeTool('B');
  b.Style := tbsCheck;
  b.Indeterminate := True;
  b.Down := True;   // the application pressed it afterwards
  AssertTrue('setup: Down keeps what was written', b.Down);
  AssertFalse('not drawn down', tysSelected in TToolCrack(b).CurrentStates);
  AssertTrue('but at rest', tysNormal in TToolCrack(b).CurrentStates);
  b.Indeterminate := False;
  AssertTrue('cleared, the down look is back', tysSelected in TToolCrack(b).CurrentStates);
end;

{ The application owns Indeterminate, as in VCL: a click toggles Down and leaves it. Red when a
  click clears it. }
procedure TToolBtnStates449Test.TestAClickLeavesItIndeterminate;
var
  b: TTyToolButton;
begin
  b := MakeTool('B');
  b.Style := tbsCheck;
  b.Indeterminate := True;
  b.Click;
  AssertTrue('the click pressed it', b.Down);
  AssertTrue('and it is still indeterminate', b.Indeterminate);
end;

{ Red when Marked paints nothing, or reads another token. }
procedure TToolBtnStates449Test.TestMarkedFillsTheButton;
var
  b: TTyToolButton;
  img: TBGRABitmap;
  p: TBGRAPixel;
begin
  b := MakeTool('');
  img := Shot(b);
  try
    p := img.GetPixel(b.Width div 2, b.Height div 2);
    AssertTrue('unmarked: the white face', (p.red = 255) and (p.green = 255) and (p.blue = 255));
  finally
    img.Free;
  end;
  b.Marked := True;
  img := Shot(b);
  try
    p := img.GetPixel(b.Width div 2, b.Height div 2);
    AssertTrue(Format('marked: the token''s red, got %d,%d,%d', [p.red, p.green, p.blue]),
      (p.red = 255) and (p.green = 0) and (p.blue = 0));
    p := img.GetPixel(1, 1);
    AssertTrue('to the edge of the face', (p.red = 255) and (p.green = 0) and (p.blue = 0));
  finally
    img.Free;
  end;
end;

{ Red when a disabled button is still marked. }
procedure TToolBtnStates449Test.TestADisabledButtonIsNotMarked;
var
  b: TTyToolButton;
  img: TBGRABitmap;
  p: TBGRAPixel;
begin
  b := MakeTool('');
  b.Marked := True;
  b.Enabled := False;
  img := Shot(b);
  try
    p := img.GetPixel(b.Width div 2, b.Height div 2);
    AssertFalse('no red on a disabled button', (p.red > 200) and (p.green < 80));
  finally
    img.Free;
  end;
end;

{ Red when Indeterminate does not fade the caption, or does not read the token's 0.5. }
procedure TToolBtnStates449Test.TestIndeterminateFadesTheCaption;
var
  b: TTyToolButton;
  normal, faded: Integer;
begin
  b := MakeTool('MMMMM');
  normal := Darkest(b);
  b.Indeterminate := True;
  faded := Darkest(b);
  AssertTrue(Format('setup: black ink, darkest %d', [normal]), normal < 40);
  AssertTrue(Format('half the ink: darkest %d', [faded]), (faded >= 110) and (faded <= 150));
end;

{ Red when the token is not read through the button (its own StyleOverride). }
procedure TToolBtnStates449Test.TestOneButtonsStyleOverrideSetsTheOpacity;
var
  b: TTyToolButton;
  faded: Integer;
begin
  b := MakeTool('MMMMM');
  b.Indeterminate := True;
  b.StyleOverride := '--toolbar-indeterminate-opacity: 20%;';
  faded := Darkest(b);
  AssertTrue(Format('a fifth of the ink: darkest %d', [faded]), (faded >= 190) and (faded <= 215));
end;

{ Red when only the ink fades: an image keeps its own colours, so the fade has to be the
  layer's. }
procedure TToolBtnStates449Test.TestIndeterminateFadesAnImageToo;
var
  b: TTyToolButton;
  img: TBGRABitmap;
  r: TRect;
  p: TBGRAPixel;
begin
  b := MakeTool('');
  b.Images := FIcons;
  b.ImageName := 'sq';
  b.GlyphColor := TyRGB(0, 200, 0);
  b.GlyphSize := 16;
  b.Indeterminate := True;
  r := b.GlyphDrawRect;
  AssertTrue('setup: an icon', r.Right > r.Left);
  img := Shot(b);
  try
    p := img.GetPixel((r.Left + r.Right) div 2, (r.Top + r.Bottom) div 2);
    AssertTrue(Format('half way to the white face: %d,%d,%d', [p.red, p.green, p.blue]),
      (Abs(p.red - 128) <= 12) and (Abs(p.green - 228) <= 12) and (Abs(p.blue - 128) <= 12));
  finally
    img.Free;
  end;
end;

{ Red when the fade reaches what lies under the content: the face and the marked fill. }
procedure TToolBtnStates449Test.TestIndeterminateLeavesTheBackgroundAndTheMarkedFill;
var
  b: TTyToolButton;
  img: TBGRABitmap;
  p: TBGRAPixel;
begin
  b := MakeTool('MMMMM');
  b.Indeterminate := True;
  img := Shot(b);
  try
    p := img.GetPixel(1, 1);
    AssertTrue('the face stays white', (p.red = 255) and (p.green = 255) and (p.blue = 255));
  finally
    img.Free;
  end;
  b.Marked := True;
  img := Shot(b);
  try
    p := img.GetPixel(1, 1);
    AssertTrue(Format('the marked fill stays its full red: %d,%d,%d', [p.red, p.green, p.blue]),
      (p.red = 255) and (p.green = 0) and (p.blue = 0));
  finally
    img.Free;
  end;
end;

{ Review of #449: the pressed arrow zone of a tbsDropDown whose popover is up is background, and
  it was filled inside the faded pass. Red when it is faded: its :active blue then comes out half
  way to the white face. The popover is put up the real way (ShowFor, by the button's own drop
  decision), headless: TPopHeadless shows no window. }
procedure TToolBtnStates449Test.TestIndeterminateLeavesThePressedArrowZone;
var
  b: TDropTool;
  pop: TPopHeadless;
  img: TBGRABitmap;
  bmp: TBitmap;
  p: TBGRAPixel;
begin
  FCtl.LoadThemeCss(CStatesTheme + ' TyButton:active { background: #3060C0; }');
  b := TDropTool.Create(FForm);
  b.Parent := FForm;
  b.Controller := FCtl;
  b.Font.PixelsPerInch := 96;
  b.Style := tbsDropDown;
  b.Caption := 'A';
  b.SetBounds(4, 40, 60, 24);
  pop := TPopHeadless.Create(FForm);
  pop.Content := nil;
  pop.AnimationsEnabled := False;
  b.DropdownPopover := pop;
  b.DropDownForTest;
  AssertTrue('setup: the popover is up for the button', pop.Showing and (pop.ShownFor = b));
  b.Indeterminate := True;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(b.Width, b.Height);
    b.PaintTo(bmp.Canvas);
    img := TBGRABitmap.Create(bmp);
    try
      p := img.GetPixel(b.Width - 2, 2);
      AssertTrue(Format('the arrow zone keeps its full :active blue (%d,%d,%d)',
        [p.red, p.green, p.blue]), (p.red = $30) and (p.green = $60) and (p.blue = $C0));
    finally
      img.Free;
    end;
  finally
    bmp.Free;
  end;
  pop.Hide;
end;

initialization
  RegisterTest(TToolBtnAction449Test);
  RegisterTest(TToolBtnStates449Test);
end.
