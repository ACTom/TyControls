unit test.toggleswitch.state;
{$mode objfpc}{$H+}
{ #424: TTyToggleSwitch's StateCaptions, ShowStateCaption, Alignment and ReadOnly. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter, tyControls.Controller, tyControls.StrConsts,
  tyControls.ToggleSwitch;
type
  TToggleSwitchStateTest = class(TTestCase)
  private
    FLog: TStringList;
    FForm: TForm;
    FClicks, FChanges: Integer;
    procedure Clicked(Sender: TObject);
    procedure Changed(Sender: TObject);
    function Logged: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaults;
    procedure TestTheTextsAreStoredOnlyWhenChanged;
    procedure TestShowStateCaptionDrawsTheStateText;
    procedure TestTheStateTextComesBeforeTheCaption;
    procedure TestAutoSizeMakesRoomForTheWiderText;
    procedure TestTheCaptionDoesNotMoveWhenTheSwitchFlips;
    procedure TestAlignmentLeftPutsTheSwitchAtTheRightEdge;
    procedure TestTheStateTextHasItsOwnThemeKey;
    procedure TestTheStateTextFallsBackToTheSwitchInk;
    procedure TestReadOnlyIgnoresTheUser;
    procedure TestReadOnlyStillTakesCode;
    procedure TestReadOnlyLooksNormal;
  end;

implementation

type
  TSwitchAccess = class(TTyToggleSwitch)
  public
    procedure DoRender(ACanvas: TCanvas; const ARect: TRect);
    procedure Preferred(out W: Integer);
    procedure PressKey(var Key: Word);
    procedure ReleaseKey(var Key: Word);
    function SlotW: Integer;
  end;

procedure TSwitchAccess.DoRender(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

procedure TSwitchAccess.Preferred(out W: Integer);
var
  h: Integer;
begin
  W := 0;
  h := 0;
  CalculatePreferredSize(W, h, True);
end;

function TSwitchAccess.SlotW: Integer;
var
  h: Integer;
begin
  MeasureStateCaption(96, Result, h);
end;

procedure TSwitchAccess.PressKey(var Key: Word);
begin
  KeyDown(Key, []);
end;

procedure TSwitchAccess.ReleaseKey(var Key: Word);
begin
  KeyUp(Key, []);
end;

procedure TToggleSwitchStateTest.SetUp;
begin
  FLog := TStringList.Create;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 200);
  FClicks := 0;
  FChanges := 0;
end;

procedure TToggleSwitchStateTest.TearDown;
begin
  TyPainterTextLogForTest(nil);
  FreeAndNil(FForm);
  FLog.Free;
end;

procedure TToggleSwitchStateTest.Clicked(Sender: TObject);
begin
  Inc(FClicks);
end;

procedure TToggleSwitchStateTest.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

function TToggleSwitchStateTest.Logged: string;
var
  i, p: Integer;
  t: string;
begin
  Result := '';
  for i := 0 to FLog.Count - 1 do
  begin
    t := FLog[i];
    p := Pos(#9, t);
    if p > 0 then t := Copy(t, 1, p - 1);
    if i > 0 then Result := Result + '|';
    Result := Result + t;
  end;
end;

function NewSwitch(AOwner: TForm): TSwitchAccess;
begin
  Result := TSwitchAccess.Create(AOwner);
  Result.Parent := AOwner;
  Result.Font.PixelsPerInch := 96;
  Result.AnimationsEnabled := False;
  Result.SetBounds(0, 0, 200, 24);
end;

function Shot(ASwitch: TSwitchAccess; AW, AH: Integer; ALog: TStringList = nil): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AW, AH);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, AW, AH);
    if ALog <> nil then
    begin
      ALog.Clear;
      TyPainterTextLogForTest(ALog);
    end;
    try
      ASwitch.DoRender(bmp.Canvas, Rect(0, 0, AW, AH));
    finally
      TyPainterTextLogForTest(nil);
    end;
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

procedure TToggleSwitchStateTest.TestDefaults;
var
  sw: TTyToggleSwitch;
begin
  sw := TTyToggleSwitch.Create(FForm);
  AssertFalse('no state text by default (an existing switch does not grow one)', sw.ShowStateCaption);
  AssertTrue('texts after the switch', sw.Alignment = taRightJustify);
  AssertFalse('not read-only', sw.ReadOnly);
  AssertEquals('On from the resourcestring', rsTyToggleSwitchOn, sw.StateCaptions.CaptionOn);
  AssertEquals('Off from the resourcestring', rsTyToggleSwitchOff, sw.StateCaptions.CaptionOff);
end;

function StreamText(AComponent: TComponent): string;
var
  bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(AComponent);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure TToggleSwitchStateTest.TestTheTextsAreStoredOnlyWhenChanged;
var
  sw: TTyToggleSwitch;
  s: string;
begin
  sw := TTyToggleSwitch.Create(nil);
  try
    s := StreamText(sw);
    AssertTrue('the defaults are not written: ' + s, Pos('Caption', s) = 0);
    sw.StateCaptions.CaptionOn := 'Yes';
    s := StreamText(sw);
    AssertTrue('a changed text is', Pos('StateCaptions.CaptionOn = ''Yes''', s) > 0);
    AssertTrue('the other one still is not', Pos('CaptionOff', s) = 0);
    sw.StateCaptions.CaptionOff := 'No';
    AssertTrue('and once changed, it is too', Pos('StateCaptions.CaptionOff = ''No''', StreamText(sw)) > 0);
  finally
    sw.Free;
  end;
end;

procedure TToggleSwitchStateTest.TestShowStateCaptionDrawsTheStateText;
var
  sw: TSwitchAccess;
begin
  sw := NewSwitch(FForm);
  Shot(sw, 200, 24, FLog).Free;
  AssertEquals('off: nothing drawn but the switch', '', Logged);
  sw.ShowStateCaption := True;
  Shot(sw, 200, 24, FLog).Free;
  AssertEquals('off', rsTyToggleSwitchOff, Logged);
  sw.Checked := True;
  Shot(sw, 200, 24, FLog).Free;
  AssertEquals('on', rsTyToggleSwitchOn, Logged);
  sw.StateCaptions.CaptionOn := 'Connected';
  Shot(sw, 200, 24, FLog).Free;
  AssertEquals('the switch''s own text', 'Connected', Logged);
end;

procedure TToggleSwitchStateTest.TestTheStateTextComesBeforeTheCaption;
var
  sw: TSwitchAccess;
begin
  sw := NewSwitch(FForm);
  sw.Caption := 'Wi-Fi';
  sw.ShowStateCaption := True;
  Shot(sw, 200, 24, FLog).Free;
  AssertEquals('state text next to the switch, then the caption', rsTyToggleSwitchOff + '|Wi-Fi', Logged);
  sw.ShowStateCaption := False;
  Shot(sw, 200, 24, FLog).Free;
  AssertEquals('without it, the caption as always', 'Wi-Fi', Logged);
end;

procedure TToggleSwitchStateTest.TestAutoSizeMakesRoomForTheWiderText;
var
  sw: TSwitchAccess;
  bare, withState, withLonger, checkedW: Integer;
begin
  sw := NewSwitch(FForm);
  sw.Caption := 'Wi-Fi';
  sw.Preferred(bare);
  sw.ShowStateCaption := True;
  sw.Preferred(withState);
  AssertTrue(Format('the state text takes room (%d > %d)', [withState, bare]), withState > bare);
  sw.Checked := True;
  sw.Preferred(checkedW);
  AssertEquals('the same room on and off (the wider of the two)', withState, checkedW);
  sw.StateCaptions.CaptionOff := 'Disconnected';
  sw.Preferred(withLonger);
  AssertTrue('a longer text, more room -- even while the other is shown', withLonger > withState);
  AssertTrue('the floor follows', sw.Constraints.MinWidth >= withLonger);
  sw.Caption := '';
  AssertTrue('a state text alone has a floor too (a bare switch has none)',
    sw.Constraints.MinWidth > 44);
  sw.ShowStateCaption := False;
  AssertEquals('bare again: no floor', 0, sw.Constraints.MinWidth);
end;

function SameRegion(A, B: TBGRABitmap; AX0, AX1: Integer): Boolean;
var
  x, y: Integer;
begin
  Result := True;
  for y := 0 to A.Height - 1 do
    for x := AX0 to AX1 - 1 do
      if A.GetPixel(x, y) <> B.GetPixel(x, y) then Exit(False);
end;

procedure TToggleSwitchStateTest.TestTheCaptionDoesNotMoveWhenTheSwitchFlips;
var
  sw: TSwitchAccess;
  a, b: TBGRABitmap;
  capLeft: Integer;
begin
  sw := NewSwitch(FForm);
  sw.Caption := 'Caption';
  sw.ShowStateCaption := True;
  sw.StateCaptions.CaptionOn := 'I';
  sw.StateCaptions.CaptionOff := 'WWWWWW';
  a := Shot(sw, 260, 24);
  sw.Checked := True;
  b := Shot(sw, 260, 24);
  try
    { The caption starts past the switch (44), a gap, the slot and a gap -- the slot is the
      wider text's, on or off, so from there on nothing changed. }
    capLeft := 44 + 6 + sw.SlotW + 6;
    AssertTrue('the slot is measured', sw.SlotW > 10);
    AssertFalse('the state text changed', SameRegion(a, b, 50, capLeft - 6));
    AssertTrue('the caption did not move', SameRegion(a, b, capLeft, 260));
  finally
    a.Free;
    b.Free;
  end;
end;

function IsAccentish(const C: TBGRAPixel): Boolean;
begin
  Result := (C.blue > C.red + 60);
end;

procedure TToggleSwitchStateTest.TestAlignmentLeftPutsTheSwitchAtTheRightEdge;
var
  sw: TSwitchAccess;
  shotDefault, shotLeft: TBGRABitmap;
  y: Integer;
begin
  sw := NewSwitch(FForm);
  sw.ShowStateCaption := True;
  sw.Checked := True;      // the accent track finds the switch
  shotDefault := Shot(sw, 160, 24);
  sw.Alignment := taLeftJustify;
  shotLeft := Shot(sw, 160, 24);
  try
    y := 12;
    AssertTrue('default: the track at the left edge', IsAccentish(shotDefault.GetPixel(6, y)));
    AssertFalse('and not at the right', IsAccentish(shotDefault.GetPixel(153, y)));
    AssertTrue('left texts: the track at the right edge', IsAccentish(shotLeft.GetPixel(153 - 30, y)));
    AssertFalse('and not at the left', IsAccentish(shotLeft.GetPixel(6, y)));
    { On, the knob sits at the right end of the track: from the zone's own left edge. }
    AssertFalse('the knob is in the moved zone, at its right end',
      IsAccentish(shotLeft.GetPixel(160 - 3 - 9, y)));
  finally
    shotDefault.Free;
    shotLeft.Free;
  end;
end;

{ A pixel in columns AX0..AX1 whose channel AChan (0 red, 2 blue) stands well above the others:
  ink of that colour, anti-aliased or not. }
function HasPixel(ABmp: TBGRABitmap; AX0, AX1, AChan: Integer): Boolean;
var
  x, y: Integer;
  c: TBGRAPixel;
begin
  Result := False;
  for y := 0 to ABmp.Height - 1 do
    for x := AX0 to AX1 - 1 do
    begin
      c := ABmp.GetPixel(x, y);
      if (AChan = 0) and (c.red > 150) and (c.green < 110) and (c.blue < 110) then Exit(True);
      if (AChan = 2) and (c.blue > 150) and (c.red < 110) and (c.green < 110) then Exit(True);
    end;
end;

procedure TToggleSwitchStateTest.TestTheStateTextHasItsOwnThemeKey;
var
  ctl: TTyStyleController;
  sw: TSwitchAccess;
  shotA: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(FForm);
  ctl.Model.LoadFromCss(
    'TyToggleSwitch { color: #000000; }' + LineEnding +
    TyToggleSwitchStateKey + ' { color: #FF0000; font-weight: 700; }');
  sw := NewSwitch(FForm);
  sw.Controller := ctl;
  sw.Caption := 'Caption';
  sw.ShowStateCaption := True;
  sw.StateCaptions.CaptionOff := 'MMMM';
  shotA := Shot(sw, 220, 24);
  try
    AssertTrue('the state text is drawn in its own key''s colour', HasPixel(shotA, 48, 50 + sw.SlotW, 0));
    AssertFalse('the caption is not', HasPixel(shotA, 56 + sw.SlotW, 220, 0));
  finally
    shotA.Free;
  end;
end;

procedure TToggleSwitchStateTest.TestTheStateTextFallsBackToTheSwitchInk;
var
  ctl: TTyStyleController;
  sw: TSwitchAccess;
  shotA: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(FForm);
  ctl.Model.LoadFromCss('TyToggleSwitch { color: #0000FF; }');
  sw := NewSwitch(FForm);
  sw.Controller := ctl;
  sw.ShowStateCaption := True;
  sw.StateCaptions.CaptionOff := 'MMMM';
  shotA := Shot(sw, 160, 24);
  try
    AssertTrue('no rule for the state text: the switch''s own ink',
      HasPixel(shotA, 48, 120, 2));
  finally
    shotA.Free;
  end;
end;

procedure TToggleSwitchStateTest.TestReadOnlyIgnoresTheUser;
var
  sw: TSwitchAccess;
  key: Word;
begin
  sw := NewSwitch(FForm);
  sw.OnClick := @Clicked;
  sw.OnChange := @Changed;
  sw.ReadOnly := True;
  sw.Click;
  AssertFalse('a click does not flip it', sw.Checked);
  AssertEquals('nor report a click', 0, FClicks);
  AssertEquals('nor a change', 0, FChanges);
  key := VK_SPACE;
  sw.PressKey(key);
  AssertEquals('Space is not taken', VK_SPACE, key);
  key := VK_SPACE;
  sw.ReleaseKey(key);
  AssertFalse('Space does not flip it', sw.Checked);
  sw.ReadOnly := False;
  sw.Click;
  AssertTrue('writable again, a click flips it', sw.Checked);
  AssertEquals('and reports', 1, FClicks);
end;

procedure TToggleSwitchStateTest.TestReadOnlyStillTakesCode;
var
  sw: TSwitchAccess;
begin
  sw := NewSwitch(FForm);
  sw.OnChange := @Changed;
  sw.ReadOnly := True;
  sw.Checked := True;
  AssertTrue('code sets it', sw.Checked);
  sw.Toggle;
  AssertFalse('and toggles it', sw.Checked);
  AssertEquals('reporting each change', 2, FChanges);
end;

procedure TToggleSwitchStateTest.TestReadOnlyLooksNormal;
var
  sw: TSwitchAccess;
  a, b: TBGRABitmap;
begin
  sw := NewSwitch(FForm);
  sw.Caption := 'Caption';
  sw.ShowStateCaption := True;
  a := Shot(sw, 200, 24);
  sw.ReadOnly := True;
  b := Shot(sw, 200, 24);
  try
    AssertTrue('read-only is not drawn as disabled', SameRegion(a, b, 0, 200));
  finally
    a.Free;
    b.Free;
  end;
end;

initialization
  RegisterTest(TToggleSwitchStateTest);
end.
