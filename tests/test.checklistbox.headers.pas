unit test.checklistbox.headers;
{$mode objfpc}{$H+}
{ #411: the check list's header rows -- Header[], HeaderColor, HeaderBackgroundColor (LCL's and
  VCL's names). A header is a group caption over the items below it: drawn as a band in the
  header look, no check box, never checked and never selected. Its look is two tokens
  (--checklist-header-color / --checklist-header-background, read by TyCheckListHeader), and the
  two properties are views of them in StyleOverride. }
interface
uses
  Classes, SysUtils, Types, Graphics, Forms, Controls, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, StdCtrls,
  tyControls.Types, tyControls.StyleModel, tyControls.Painter, tyControls.Base,
  tyControls.BuiltinThemes, tyControls.ListBox, tyControls.CheckListBox;

type
  THdrList = class(TTyCheckListBox)
  public
    Clicks: Integer;
    Invalidations: Integer;
    procedure Invalidate; override;
    procedure Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure Click(X, Y: Integer);
    procedure Hover(X, Y: Integer);
    function CellRect(AIndex: Integer): TRect;
    procedure CountClick(Sender: TObject);
  end;

  TCheckListHeaderTest = class(TTestCase)
  private
    FForm: TForm;
    { Rows: 'Fruit' (header), 'Apple', 'Pear', 'Greens' (header), 'Kale'. }
    function MakeList: THdrList;
    function Snap(AList: THdrList): TBGRABitmap;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestHeaderDefaultsOffAndIsSafeOutOfRange;
    procedure TestAHeaderIsNotCheckable;
    procedure TestBecomingAHeaderDropsTheCheckAndTheSelection;
    procedure TestTheKeysAndTheSelectionStepOverHeaders;
    procedure TestAClickOnAHeaderNeitherSelectsNorToggles;
    procedure TestAHeaderIsABandWithoutACheckBox;
    procedure TestAHeaderTakesNoHover;
    procedure TestSettingAHeaderRepaints;
    procedure TestCheckAllOverHeadersRepaintsOnlyForChanges;
    procedure TestHeaderColorsAreViewsOfTheTokens;
    procedure TestEverySkinDressesTheHeader;
  end;

implementation

const
  W = 180;
  H = 130;

procedure THdrList.Render(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin RenderTo(ACanvas, ARect, APPI); end;

procedure THdrList.Click(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
  MouseUp(mbLeft, [ssLeft], X, Y);
end;

procedure THdrList.Hover(X, Y: Integer);
begin
  MouseMove([], X, Y);
end;

procedure THdrList.Invalidate;
begin
  Inc(Invalidations);
  inherited Invalidate;
end;

function THdrList.CellRect(AIndex: Integer): TRect;
begin Result := ItemContentRect(AIndex); end;

procedure THdrList.CountClick(Sender: TObject);
begin Inc(Clicks); end;

procedure TCheckListHeaderTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TCheckListHeaderTest.TearDown;
begin
  FreeAndNil(FForm);
end;

function TCheckListHeaderTest.MakeList: THdrList;
begin
  Result := THdrList.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.ItemHeight := 24;
  Result.SetBounds(0, 0, W, H);
  Result.Items.Add('Fruit');
  Result.Items.Add('Apple');
  Result.Items.Add('Pear');
  Result.Items.Add('Greens');
  Result.Items.Add('Kale');
  Result.Header[0] := True;
  Result.Header[3] := True;
  Result.OnClickCheck := @Result.CountClick;
end;

function TCheckListHeaderTest.Snap(AList: THdrList): TBGRABitmap;
var Bmp: TBitmap;
begin
  Bmp := TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(W, H);
    Bmp.Canvas.Brush.Color := clWhite;
    Bmp.Canvas.FillRect(0, 0, W, H);
    AList.Render(Bmp.Canvas, Rect(0, 0, W, H), 96);
    Result := TBGRABitmap.Create(Bmp);
  finally Bmp.Free; end;
end;

function SameInk(const A, B: TBGRAPixel; ATol: Integer): Boolean;
begin
  Result := (Abs(A.red - B.red) <= ATol) and (Abs(A.green - B.green) <= ATol)
    and (Abs(A.blue - B.blue) <= ATol);
end;

procedure TCheckListHeaderTest.TestHeaderDefaultsOffAndIsSafeOutOfRange;
var c: THdrList;
begin
  c := THdrList.Create(FForm);
  c.Items.Add('a');
  AssertFalse('a row is not a header until it is made one', c.Header[0]);
  AssertFalse('out of range reads False', c.Header[7]);
  c.Header[7] := True;   // a safe no-op
  AssertEquals('no phantom row', 1, c.Items.Count);
  c.Header[0] := True;
  AssertTrue('set', c.Header[0]);
  c.Header[0] := False;
  AssertFalse('and cleared', c.Header[0]);
end;

procedure TCheckListHeaderTest.TestAHeaderIsNotCheckable;
var c: THdrList;
begin
  c := MakeList;
  c.Toggle(0);
  AssertTrue('Toggle does not move a header', c.State[0] = cbUnchecked);
  c.State[0] := cbChecked;
  AssertTrue('nor does State[]', c.State[0] = cbUnchecked);
  c.Checked[3] := True;
  AssertFalse('nor Checked[]', c.Checked[3]);
  c.CheckAll(cbChecked);
  AssertEquals('CheckAll ticks the three items and no header', 3, c.CheckedCount);
  AssertTrue('the items are ticked', c.Checked[1] and c.Checked[2] and c.Checked[4]);
  c.Header[3] := False;
  AssertFalse('a write refused while it was a header does not turn up once it is not',
    c.Checked[3]);
end;

procedure TCheckListHeaderTest.TestAHeaderTakesNoHover;
var
  c: THdrList;
  Img: TBGRABitmap;
  hdr: TRect;
  rest, hovered: TBGRAPixel;
begin
  { The pointer over a caption is not over something it can pick: the band stays as it is. }
  c := MakeList;
  hdr := c.CellRect(3);
  Img := Snap(c);
  try rest := Img.GetPixel(hdr.Right - 3, hdr.Top + 3); finally Img.Free; end;
  c.Hover(hdr.Left + 30, (hdr.Top + hdr.Bottom) div 2);
  Img := Snap(c);
  try hovered := Img.GetPixel(hdr.Right - 3, hdr.Top + 3); finally Img.Free; end;
  AssertTrue(Format('the band does not light up (R%d G%d B%d -> R%d G%d B%d)',
    [rest.red, rest.green, rest.blue, hovered.red, hovered.green, hovered.blue]),
    SameInk(rest, hovered, 2));
  hdr := c.CellRect(4);
  Img := Snap(c);
  try rest := Img.GetPixel(hdr.Right - 3, hdr.Top + 3); finally Img.Free; end;
  c.Hover(hdr.Left + 30, (hdr.Top + hdr.Bottom) div 2);
  Img := Snap(c);
  try hovered := Img.GetPixel(hdr.Right - 3, hdr.Top + 3); finally Img.Free; end;
  AssertFalse('an item under the pointer does (the probe can see a hover)',
    SameInk(rest, hovered, 2));
end;

procedure TCheckListHeaderTest.TestSettingAHeaderRepaints;
var c: THdrList;
begin
  { The flag lives beside the row, not in Items, so Items' own change notice does not repaint
    for it: SetHeader has to, both ways. }
  c := MakeList;
  c.Invalidations := 0;
  c.Header[2] := True;
  AssertTrue('making a row a header repaints', c.Invalidations > 0);
  c.Invalidations := 0;
  c.Header[2] := False;
  AssertTrue('so does making it an item again', c.Invalidations > 0);
  c.Invalidations := 0;
  c.Header[2] := False;
  AssertEquals('setting what it already is does not', 0, c.Invalidations);
end;

procedure TCheckListHeaderTest.TestCheckAllOverHeadersRepaintsOnlyForChanges;
var c: THdrList;
begin
  { CheckAll starts an update only for a row it changes; a caption is not one, so a list
    whose items are all ticked is left alone. }
  c := MakeList;
  c.Checked[1] := True; c.Checked[2] := True; c.Checked[4] := True;
  c.Invalidations := 0;
  c.CheckAll(cbChecked);
  AssertEquals('nothing to change, nothing repainted', 0, c.Invalidations);
end;

procedure TCheckListHeaderTest.TestBecomingAHeaderDropsTheCheckAndTheSelection;
var c: THdrList;
begin
  c := MakeList;
  c.Checked[2] := True;
  c.ItemIndex := 2;
  c.Header[2] := True;
  AssertFalse('a row that becomes a caption drops its check', c.Checked[2]);
  AssertEquals('and the selection', -1, c.ItemIndex);
  c.Header[2] := False;
  AssertFalse('the check does not come back with the item', c.Checked[2]);
end;

procedure TCheckListHeaderTest.TestTheKeysAndTheSelectionStepOverHeaders;
var c: THdrList;
begin
  c := MakeList;
  c.ItemIndex := 0;
  AssertEquals('ItemIndex on a header lands on the item after it', 1, c.ItemIndex);
  c.SimulateKeyDown(VK_DOWN);
  AssertEquals('Down', 2, c.ItemIndex);
  c.SimulateKeyDown(VK_DOWN);
  AssertEquals('Down over a header', 4, c.ItemIndex);
  c.SimulateKeyDown(VK_UP);
  AssertEquals('Up over a header', 2, c.ItemIndex);
  c.SimulateKeyDown(VK_HOME);
  AssertEquals('Home is the first item, not the first row', 1, c.ItemIndex);
  c.MultiSelect := True;
  c.SelectAll;
  AssertEquals('SelectAll selects the items only', 3, c.SelCount);
  AssertFalse('a header is never selected', c.Selected[3]);
end;

procedure TCheckListHeaderTest.TestAClickOnAHeaderNeitherSelectsNorToggles;
var
  c: THdrList;
  cell, slot: TRect;
begin
  c := MakeList;
  c.ItemIndex := 2;
  cell := c.CellRect(3);
  slot := TyCheckBoxSlotRect(cell, 4, False);
  c.Click((slot.Left + slot.Right) div 2, (slot.Top + slot.Bottom) div 2);
  AssertEquals('a click where a check box would be does not select the header', 2, c.ItemIndex);
  AssertFalse('nor tick it', c.Checked[3]);
  AssertEquals('nor report a check click', 0, c.Clicks);
  cell := c.CellRect(4);
  slot := TyCheckBoxSlotRect(cell, 4, False);
  c.Click((slot.Left + slot.Right) div 2, (slot.Top + slot.Bottom) div 2);
  AssertTrue('the item under it still toggles', c.Checked[4]);
  AssertEquals('and reports it', 1, c.Clicks);
end;

procedure TCheckListHeaderTest.TestAHeaderIsABandWithoutACheckBox;
var
  c: THdrList;
  Img: TBGRABitmap;
  hdr, item, hSlot, iSlot: TRect;
  band, ground, p: TBGRAPixel;
  x, boxInk: Integer;
begin
  c := MakeList;
  Img := Snap(c);
  try
    hdr := c.CellRect(0);
    item := c.CellRect(1);
    band := Img.GetPixel(hdr.Right - 3, hdr.Top + 2);
    ground := Img.GetPixel(item.Right - 3, item.Top + 2);
    AssertFalse(Format('the header is a band, not the list''s ground (R%d G%d B%d)',
      [band.red, band.green, band.blue]), SameInk(band, ground, 3));
    hSlot := TyCheckBoxSlotRect(hdr, 4, False);
    iSlot := TyCheckBoxSlotRect(item, 4, False);
    { The item's unchecked box has a border: some pixel on the slot's edge differs from the
      ground. On the header the same pixels are the band. }
    boxInk := 0;
    for x := iSlot.Left to iSlot.Right - 1 do
      if not SameInk(Img.GetPixel(x, iSlot.Top), ground, 20) then Inc(boxInk);
    AssertTrue(Format('the item has its check box (%d px)', [boxInk]), boxInk > 3);
    for x := hSlot.Left to hSlot.Left + 3 do
    begin
      p := Img.GetPixel(x, hSlot.Top);
      AssertTrue(Format('no check box on the header (x %d: R%d G%d B%d)',
        [x, p.red, p.green, p.blue]), SameInk(p, band, 3));
    end;
  finally Img.Free; end;
end;

procedure TCheckListHeaderTest.TestHeaderColorsAreViewsOfTheTokens;
var
  c: THdrList;
  Img: TBGRABitmap;
  hdr: TRect;
  x, y, red: Integer;
  p: TBGRAPixel;
begin
  c := MakeList;
  AssertEquals('HeaderColor is the theme''s until set', clDefault, c.HeaderColor);
  AssertEquals('HeaderBackgroundColor too', clDefault, c.HeaderBackgroundColor);
  c.HeaderColor := clRed;
  c.HeaderBackgroundColor := clYellow;
  AssertTrue('the colour is the control''s token',
    Pos(TyCheckListHeaderColorToken, c.StyleOverride) > 0);
  AssertTrue('the band too', Pos(TyCheckListHeaderBackgroundToken, c.StyleOverride) > 0);
  AssertEquals('HeaderColor reads it back', clRed, c.HeaderColor);
  AssertEquals('HeaderBackgroundColor reads it back', clYellow, c.HeaderBackgroundColor);
  Img := Snap(c);
  try
    hdr := c.CellRect(0);
    p := Img.GetPixel(hdr.Right - 3, hdr.Top + 2);
    AssertTrue(Format('the band is yellow (R%d G%d B%d)', [p.red, p.green, p.blue]),
      (p.red > 230) and (p.green > 230) and (p.blue < 40));
    red := 0;
    for y := hdr.Top + 2 to hdr.Bottom - 3 do
      for x := hdr.Left + 2 to hdr.Left + 50 do
      begin
        p := Img.GetPixel(x, y);
        if (p.red > 150) and (p.green < 120) and (p.blue < 80) then Inc(red);
      end;
    AssertTrue(Format('the caption is red (%d px)', [red]), red > 10);
  finally Img.Free; end;
  c.HeaderColor := clDefault;
  AssertEquals('clDefault gives it back to the theme', 0,
    Pos(TyCheckListHeaderColorToken, c.StyleOverride));
end;

procedure TCheckListHeaderTest.TestEverySkinDressesTheHeader;
var
  n: TStringArray;
  i, md, a, d: Integer;
  m: TTyStyleModel;
  s: TTyStyleSet;
  g, shown: TTyColor;
  where: string;

  function Mix(AOver, AUnder: Integer): Integer;
  begin
    Result := (AOver * a + AUnder * (255 - a)) div 255;
  end;

begin
  { The rule lives in the base layer, which every skin is laid over, with that skin's own ink:
    under every skin and in both modes the caption has ink, the band has a colour, and the two
    are not the same colour. }
  n := TyBuiltinThemeNames;
  for i := 0 to High(n) do
  begin
    m := TTyStyleModel.Create;
    try
      m.LoadFromCss(TyBuiltinThemeCss(n[i]));
      for md := 0 to 1 do
      begin
        if md = 0 then m.SetMode('light') else m.SetMode('dark');
        where := n[i] + BoolToStr(md = 0, ' light', ' dark');
        s := m.ResolveStyle('TyCheckListHeader', '', [tysNormal]);
        AssertTrue(where + ': the caption has ink', (tpTextColor in s.Present)
          and (TyAlphaOf(s.TextColor) > 0));
        AssertTrue(where + ': the band is there', (tpBackground in s.Present)
          and (TyAlphaOf(s.Background.Color) > 0));
        { The band is a wash: what shows is it over the list's own ground. }
        g := m.ResolveStyle('TyListBox', '', [tysNormal]).Background.Color;
        a := TyAlphaOf(s.Background.Color);
        shown := TyRGBA(Mix(TyRedOf(s.Background.Color), TyRedOf(g)),
          Mix(TyGreenOf(s.Background.Color), TyGreenOf(g)),
          Mix(TyBlueOf(s.Background.Color), TyBlueOf(g)), 255);
        d := Abs(TyRedOf(s.TextColor) - TyRedOf(shown)) + Abs(TyGreenOf(s.TextColor) - TyGreenOf(shown))
          + Abs(TyBlueOf(s.TextColor) - TyBlueOf(shown));
        AssertTrue(Format('%s: the caption reads on its band (difference %d)', [where, d]), d > 150);
      end;
    finally m.Free; end;
  end;
end;

initialization
  RegisterTest(TCheckListHeaderTest);
end.
