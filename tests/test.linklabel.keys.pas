unit test.linklabel.keys;
{$mode objfpc}{$H+}
{ #426: links reachable by keyboard -- TTyLinkLabel (one link: the caption) and TTyHtmlLabel
  (the <a> links of its markup). The focus itself needs a window that has it, so the probes
  answer LinkHasFocus / KeyShiftState / TabHeld themselves; the keys go straight to KeyDown /
  KeyUp, and Tab's CM_WANTSPECIALKEY through Dispatch, as the form sends it. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, StdCtrls, LCLType, LMessages, fpcunit,
  testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.LinkLabel, tyControls.HtmlLabel;
type
  TLinkLabelKeysTest = class(TTestCase)
  private
    FForm: TForm;
    FClicks: Integer;
    procedure Clicked(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestWindowedAndOutOfTheTabOrderByDefault;
    procedure TestEnterOpensTheLink;
    procedure TestSpaceOpensItOnTheKeyUp;
    procedure TestADisabledLinkIgnoresTheKeys;
    procedure TestTheTextRectIsTheUnderlinedStretch;
    procedure TestTheRingIsRoundTheTextNotTheControl;
    { Review of #426: TabStop off, the arrow keys (LCL walks CanFocus, not TabStop) must not
      land on it either; on, they and Tab do. }
    procedure TestTabStopOffIsNeverFocused;
  end;

  THtmlLabelKeysTest = class(TTestCase)
  private
    FForm: TForm;
    FOpened: TStringList;
    procedure Opened(Sender: TObject; const AHref: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheLinksAreCounted;
    procedure TestTabStepsThroughTheLinksThenLeaves;
    procedure TestTheArrowsStepAndStay;
    procedure TestEnterAndSpaceOpenTheFocusedLink;
    procedure TestComingInByTabStartsAtTheNearEnd;
    procedure TestAPressGivesTheLinkTheKeyboard;
    procedure TestTheRingIsRoundTheFocusedLink;
    procedure TestTabStopOffIsNeverFocused;
    { Review of #426: focused with no link under the keyboard -- no links at all, or the focus
      came by a click on plain text -- the ring is round the whole label, inside it. }
    procedure TestNoLinksShowsTheRingRoundTheLabel;
    procedure TestNoFocusedLinkShowsTheRingRoundTheLabel;
  end;

implementation

type
  TFormNav = class(TForm);

{ What the arrow keys move to from AFrom (TApplication.DoArrowKey: SelectNext with
  CheckTabStop off, CheckParent on), and what Tab moves to. }
function ArrowNext(AForm: TForm; AFrom: TWinControl): TWinControl;
begin
  Result := TFormNav(AForm).FindNextControl(AFrom, True, False, True);
end;

function Who(C, b1, b2, L: TControl): string;
begin
  if C = nil then Result := 'nil'
  else if C = b1 then Result := 'b1'
  else if C = b2 then Result := 'b2'
  else if C = L then Result := 'link'
  else Result := C.ClassName;
end;

function TabNext(AForm: TForm; AFrom: TWinControl): TWinControl;
begin
  Result := TFormNav(AForm).FindNextControl(AFrom, True, True, False);
end;

const
  Markup = 'Read the <a href="terms">terms</a> and the <a href="privacy">privacy <b>notice</b></a>,'
    + ' or <a href="help">ask</a>.';

type
  TLinkProbe = class(TTyLinkLabel)
  public
    FakeFocus: Boolean;
    function LinkHasFocus: Boolean; override;
    procedure Press(AKey: Word; out AAfter: Word);
    procedure Release(AKey: Word; out AAfter: Word);
    procedure DoRender(ACanvas: TCanvas; const ARect: TRect);
  end;

  THtmlProbe = class(TTyHtmlLabel)
  public
    FakeFocus: Boolean;
    FakeShift: TShiftState;
    FakeTab: Boolean;
    function LinkHasFocus: Boolean; override;
    function KeyShiftState: TShiftState; override;
    function TabHeld: Boolean; override;
    function Press(AKey: Word; AShift: TShiftState = []): Word;
    function Release(AKey: Word): Word;
    function WantsTab: Boolean;
    procedure Enter;
    procedure PressMouse(X, Y: Integer);
    procedure DoRender(ACanvas: TCanvas; const ARect: TRect);
  end;

function TLinkProbe.LinkHasFocus: Boolean;
begin
  Result := FakeFocus;
end;

procedure TLinkProbe.Press(AKey: Word; out AAfter: Word);
begin
  AAfter := AKey;
  KeyDown(AAfter, []);
end;

procedure TLinkProbe.Release(AKey: Word; out AAfter: Word);
begin
  AAfter := AKey;
  KeyUp(AAfter, []);
end;

procedure TLinkProbe.DoRender(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

function THtmlProbe.LinkHasFocus: Boolean;
begin
  Result := FakeFocus;
end;

function THtmlProbe.KeyShiftState: TShiftState;
begin
  Result := FakeShift;
end;

function THtmlProbe.TabHeld: Boolean;
begin
  Result := FakeTab;
end;

function THtmlProbe.Press(AKey: Word; AShift: TShiftState): Word;
begin
  Result := AKey;
  KeyDown(Result, AShift);
end;

function THtmlProbe.Release(AKey: Word): Word;
begin
  Result := AKey;
  KeyUp(Result, []);
end;

function THtmlProbe.WantsTab: Boolean;
var
  m: TLMKey;
begin
  FillChar(m, SizeOf(m), 0);
  m.Msg := CM_WANTSPECIALKEY;
  m.CharCode := VK_TAB;
  Dispatch(m);
  Result := m.Result <> 0;
end;

procedure THtmlProbe.Enter;
begin
  DoEnter;
end;

procedure THtmlProbe.PressMouse(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure THtmlProbe.DoRender(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

function Shot(AControl: TControl; AW, AH: Integer): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AW, AH);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, AW, AH);
    if AControl is TLinkProbe then
      TLinkProbe(AControl).DoRender(bmp.Canvas, Rect(0, 0, AW, AH))
    else
      THtmlProbe(AControl).DoRender(bmp.Canvas, Rect(0, 0, AW, AH));
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

{ The box round every pixel that differs between A and B; empty when none does. }
function DiffBox(A, B: TBGRABitmap): TRect;
var
  x, y: Integer;
begin
  Result := Rect(MaxInt, MaxInt, -1, -1);
  for y := 0 to A.Height - 1 do
    for x := 0 to A.Width - 1 do
      if A.GetPixel(x, y) <> B.GetPixel(x, y) then
      begin
        if x < Result.Left then Result.Left := x;
        if y < Result.Top then Result.Top := y;
        if x >= Result.Right then Result.Right := x + 1;
        if y >= Result.Bottom then Result.Bottom := y + 1;
      end;
  if Result.Right < 0 then Result := Rect(0, 0, 0, 0);
end;

function Inside(const AInner, AOuter: TRect): Boolean;
begin
  Result := (AInner.Left >= AOuter.Left) and (AInner.Top >= AOuter.Top) and
    (AInner.Right <= AOuter.Right) and (AInner.Bottom <= AOuter.Bottom);
end;

function RectStr(const R: TRect): string;
begin
  Result := Format('(%d,%d,%d,%d)', [R.Left, R.Top, R.Right, R.Bottom]);
end;

{ ---- TLinkLabelKeysTest ---- }

procedure TLinkLabelKeysTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 200);
  FClicks := 0;
end;

procedure TLinkLabelKeysTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TLinkLabelKeysTest.Clicked(Sender: TObject);
begin
  Inc(FClicks);
end;

function NewLink(AForm: TForm; AOnClick: TNotifyEvent): TLinkProbe;
begin
  Result := TLinkProbe.Create(AForm);
  Result.Parent := AForm;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(10, 10, 200, 24);
  Result.Caption := 'Open the website';
  Result.AutoOpen := False;   // never a browser from a test
  Result.OnClick := AOnClick;
end;

procedure TLinkLabelKeysTest.TestWindowedAndOutOfTheTabOrderByDefault;
var
  L: TTyLinkLabel;
begin
  L := TTyLinkLabel.Create(FForm);
  AssertTrue('a windowed control, so it can have the keyboard', L is TWinControl);
  AssertFalse('out of the Tab order until the author puts it there', L.TabStop);
end;

procedure TLinkLabelKeysTest.TestEnterOpensTheLink;
var
  L: TLinkProbe;
  k: Word;
begin
  L := NewLink(FForm, @Clicked);
  L.Press(VK_RETURN, k);
  AssertEquals('Enter is what a click is', 1, FClicks);
  AssertEquals('and it is taken', 0, k);
  L.Press(VK_A, k);
  AssertEquals('another key is not', 1, FClicks);
  AssertEquals(VK_A, k);
end;

procedure TLinkLabelKeysTest.TestSpaceOpensItOnTheKeyUp;
var
  L: TLinkProbe;
  k: Word;
begin
  L := NewLink(FForm, @Clicked);
  L.Press(VK_SPACE, k);
  AssertEquals('not on the key-down', 0, FClicks);
  AssertEquals('which is taken', 0, k);
  L.Release(VK_SPACE, k);
  AssertEquals('on the key-up', 1, FClicks);
  L.Release(VK_SPACE, k);
  AssertEquals('once', 1, FClicks);
end;

procedure TLinkLabelKeysTest.TestADisabledLinkIgnoresTheKeys;
var
  L: TLinkProbe;
  k: Word;
begin
  L := NewLink(FForm, @Clicked);
  L.Enabled := False;
  L.Press(VK_RETURN, k);
  L.Press(VK_SPACE, k);
  L.Release(VK_SPACE, k);
  AssertEquals(0, FClicks);
end;

procedure TLinkLabelKeysTest.TestTheTextRectIsTheUnderlinedStretch;
var
  L: TLinkProbe;
  r: TRect;
begin
  L := NewLink(FForm, nil);
  r := L.LinkTextRect(96);
  AssertEquals('left-aligned: from the left edge', 0, r.Left);
  AssertTrue('as wide as the text, not the control', (r.Right > 20) and (r.Right < 180));
  AssertTrue('a line tall, centred', (r.Top > 0) and (r.Bottom < 24));
  L.Alignment := taRightJustify;
  AssertEquals('right-aligned: to the right edge', 200, L.LinkTextRect(96).Right);
  AssertEquals('as wide as before', r.Right - r.Left, L.LinkTextRect(96).Right - L.LinkTextRect(96).Left);
end;

procedure TLinkLabelKeysTest.TestTheRingIsRoundTheTextNotTheControl;
var
  L: TLinkProbe;
  a, b: TBGRABitmap;
  box, text: TRect;
begin
  L := NewLink(FForm, nil);
  a := Shot(L, 200, 24);
  L.FakeFocus := True;
  b := Shot(L, 200, 24);
  try
    box := DiffBox(a, b);
    text := L.LinkTextRect(96);
    AssertFalse('the focus shows', IsRectEmpty(box));
    InflateRect(text, 3, 3);
    AssertTrue('round the text ' + RectStr(text) + ', got ' + RectStr(box), Inside(box, text));
  finally
    a.Free;
    b.Free;
  end;
end;

procedure TLinkLabelKeysTest.TestTabStopOffIsNeverFocused;
var
  b1, b2: TEdit;
  L: TTyLinkLabel;
begin
  b1 := TEdit.Create(FForm);
  b1.Parent := FForm;
  L := TTyLinkLabel.Create(FForm);
  L.Parent := FForm;
  L.Caption := 'Link';
  L.AutoOpen := False;
  b2 := TEdit.Create(FForm);
  b2.Parent := FForm;
  L.TabOrder := 1;   // between the two, whatever LCL made of a TabStop-off control
  FForm.Show;   // FindNextControl walks visible controls only
  AssertFalse('TabStop off: it cannot take the focus', L.CanFocus);
  AssertTrue('an arrow from the control before it skips it: ' + Who(ArrowNext(FForm, b1), b1, b2, L), ArrowNext(FForm, b1) = b2);
  L.TabStop := True;
  AssertTrue('TabStop on: it can', L.CanFocus);
  AssertTrue('the arrows reach it: ' + Who(ArrowNext(FForm, b1), b1, b2, L), ArrowNext(FForm, b1) = L);
  AssertTrue('and Tab does', TabNext(FForm, b1) = L);
end;

{ ---- THtmlLabelKeysTest ---- }

procedure THtmlLabelKeysTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 200);
  FOpened := TStringList.Create;
end;

procedure THtmlLabelKeysTest.TearDown;
begin
  FreeAndNil(FForm);
  FOpened.Free;
end;

procedure THtmlLabelKeysTest.Opened(Sender: TObject; const AHref: string);
begin
  FOpened.Add(AHref);
end;

function NewHtml(AForm: TForm; AOnLink: TTyHtmlLinkEvent): THtmlProbe;
begin
  Result := THtmlProbe.Create(AForm);
  Result.Parent := AForm;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 480, 60);
  Result.Html := Markup;
  Result.OnLinkClick := AOnLink;
end;

procedure THtmlLabelKeysTest.TestTheLinksAreCounted;
var
  h: THtmlProbe;
begin
  h := NewHtml(FForm, nil);
  AssertEquals('three links -- the bold word inside the second is part of it', 3, h.LinkCount);
  AssertEquals('terms', h.LinkHref(0));
  AssertEquals('privacy', h.LinkHref(1));
  AssertEquals('help', h.LinkHref(2));
  AssertEquals('none has the keyboard yet', -1, h.FocusedLink);
  h.Html := '<a href="z">first<br>second</a> and <a href="z">again</a>';
  AssertEquals('a line break does not split a link; the same href later is another link', 2,
    h.LinkCount);
  h.FocusedLink := 5;
  AssertEquals('out of range is none', -1, h.FocusedLink);
end;

procedure THtmlLabelKeysTest.TestTabStepsThroughTheLinksThenLeaves;
var
  h: THtmlProbe;
begin
  h := NewHtml(FForm, nil);
  h.FocusedLink := 0;
  AssertTrue('Tab is the label''s while a link follows', h.WantsTab);
  AssertEquals('taken', 0, h.Press(VK_TAB));
  AssertEquals('the second link', 1, h.FocusedLink);
  h.Press(VK_TAB);
  AssertEquals('the third', 2, h.FocusedLink);
  AssertFalse('after the last, Tab is the form''s', h.WantsTab);
  h.FakeShift := [ssShift];
  AssertTrue('Shift+Tab goes back while a link precedes', h.WantsTab);
  h.Press(VK_TAB, [ssShift]);
  AssertEquals('back to the second', 1, h.FocusedLink);
  h.FocusedLink := 0;
  AssertFalse('before the first, Shift+Tab is the form''s', h.WantsTab);
end;

procedure THtmlLabelKeysTest.TestTheArrowsStepAndStay;
var
  h: THtmlProbe;
begin
  h := NewHtml(FForm, nil);
  h.FocusedLink := 0;
  AssertEquals('Right is taken', 0, h.Press(VK_RIGHT));
  AssertEquals(1, h.FocusedLink);
  h.Press(VK_DOWN);
  AssertEquals(2, h.FocusedLink);
  AssertEquals('at the end it stays, and the key is still the label''s', 0, h.Press(VK_RIGHT));
  AssertEquals(2, h.FocusedLink);
  h.Press(VK_LEFT);
  h.Press(VK_UP);
  AssertEquals('back to the first', 0, h.FocusedLink);
end;

procedure THtmlLabelKeysTest.TestEnterAndSpaceOpenTheFocusedLink;
var
  h: THtmlProbe;
begin
  h := NewHtml(FForm, @Opened);
  h.FocusedLink := 1;
  AssertEquals('Enter taken', 0, h.Press(VK_RETURN));
  AssertEquals('it opens the link, as a click', 'privacy', FOpened.CommaText);
  h.FocusedLink := 2;
  h.Press(VK_SPACE);
  AssertEquals('Space not on the key-down', 1, FOpened.Count);
  h.Release(VK_SPACE);
  AssertEquals('on the key-up', 'privacy,help', FOpened.CommaText);
  h.FocusedLink := -1;
  AssertEquals('no link focused: Enter goes on', VK_RETURN, h.Press(VK_RETURN));
end;

procedure THtmlLabelKeysTest.TestComingInByTabStartsAtTheNearEnd;
var
  h: THtmlProbe;
begin
  h := NewHtml(FForm, nil);
  h.FocusedLink := 1;
  h.FakeTab := True;
  h.Enter;
  AssertEquals('Tab: the first link', 0, h.FocusedLink);
  h.FakeShift := [ssShift];
  h.Enter;
  AssertEquals('Shift+Tab: the last', 2, h.FocusedLink);
  h.FakeTab := False;
  h.FakeShift := [];
  h.FocusedLink := 1;
  h.Enter;
  AssertEquals('from code: the link it had', 1, h.FocusedLink);
  h.FocusedLink := -1;
  h.Enter;
  AssertEquals('or the first', 0, h.FocusedLink);
  h.FocusedLink := -1;
  h.FakeShift := [ssLeft];
  h.FakeTab := True;
  h.Enter;
  AssertEquals('by a click: the press decides', -1, h.FocusedLink);
end;

function FindLinkPoint(h: THtmlProbe; AIndex: Integer): TPoint;
var
  x, y: Integer;
begin
  for y := 0 to h.Height - 1 do
    for x := 0 to h.Width - 1 do
      if h.LinkIndexAt(x, y) = AIndex then Exit(Point(x, y));
  Result := Point(-1, -1);
end;

procedure THtmlLabelKeysTest.TestAPressGivesTheLinkTheKeyboard;
var
  h: THtmlProbe;
  p: TPoint;
begin
  h := NewHtml(FForm, nil);
  p := FindLinkPoint(h, 2);
  AssertTrue('the third link is on the label', p.X >= 0);
  h.PressMouse(p.X, p.Y);
  AssertEquals('the press puts the keyboard on it', 2, h.FocusedLink);
  h.PressMouse(1, 1);   // on plain text
  AssertEquals('a press off every link leaves it', 2, h.FocusedLink);
end;

{ The box round link AIndex's fragments, from the hit test. }
function LinkBounds(h: THtmlProbe; AIndex: Integer): TRect;
var
  x, y: Integer;
begin
  Result := Rect(MaxInt, MaxInt, -1, -1);
  for y := 0 to h.Height - 1 do
    for x := 0 to h.Width - 1 do
      if h.LinkIndexAt(x, y) = AIndex then
      begin
        if x < Result.Left then Result.Left := x;
        if y < Result.Top then Result.Top := y;
        if x >= Result.Right then Result.Right := x + 1;
        if y >= Result.Bottom then Result.Bottom := y + 1;
      end;
end;

procedure THtmlLabelKeysTest.TestTheRingIsRoundTheFocusedLink;
var
  h: THtmlProbe;
  a, b: TBGRABitmap;
  box, l1: TRect;
begin
  h := NewHtml(FForm, nil);
  h.Html := 'Line one<br>' + Markup;   // the links on the second line: room above them
  h.FocusedLink := 1;
  a := Shot(h, 480, 60);
  h.FakeFocus := True;
  b := Shot(h, 480, 60);
  try
    box := DiffBox(a, b);
    l1 := LinkBounds(h, 1);
    AssertFalse('the focus shows', IsRectEmpty(box));
    InflateRect(l1, 3, 3);
    AssertTrue('round the second link ' + RectStr(l1) + ', got ' + RectStr(box), Inside(box, l1));
  finally
    a.Free;
    b.Free;
  end;
end;

procedure THtmlLabelKeysTest.TestTabStopOffIsNeverFocused;
var
  b1, b2: TEdit;
  h: TTyHtmlLabel;
begin
  b1 := TEdit.Create(FForm);
  b1.Parent := FForm;
  h := TTyHtmlLabel.Create(FForm);
  h.Parent := FForm;
  h.Html := Markup;
  b2 := TEdit.Create(FForm);
  b2.Parent := FForm;
  h.TabOrder := 1;
  FForm.Show;   // FindNextControl walks visible controls only
  AssertFalse('TabStop off: it cannot take the focus', h.CanFocus);
  AssertTrue('an arrow from the control before it skips it', ArrowNext(FForm, b1) = b2);
  h.TabStop := True;
  AssertTrue('TabStop on: the arrows reach it', ArrowNext(FForm, b1) = h);
end;

function FocusDiff(h: THtmlProbe): TRect;
var
  a, b: TBGRABitmap;
begin
  h.FakeFocus := False;
  a := Shot(h, 480, 60);
  h.FakeFocus := True;
  b := Shot(h, 480, 60);
  try
    Result := DiffBox(a, b);
  finally
    a.Free;
    b.Free;
  end;
end;

procedure THtmlLabelKeysTest.TestNoLinksShowsTheRingRoundTheLabel;
var
  h: THtmlProbe;
  box: TRect;
begin
  h := NewHtml(FForm, nil);
  h.Html := 'Plain text with <b>no</b> links at all';
  box := FocusDiff(h);
  AssertFalse('the focus shows', IsRectEmpty(box));
  AssertTrue('round the whole label, inside it: ' + RectStr(box),
    EqualRect(box, Rect(0, 0, 480, 60)));
end;

procedure THtmlLabelKeysTest.TestNoFocusedLinkShowsTheRingRoundTheLabel;
var
  h: THtmlProbe;
  box: TRect;
begin
  h := NewHtml(FForm, nil);
  h.FocusedLink := -1;   // focused by a click on plain text
  box := FocusDiff(h);
  AssertFalse('the focus shows', IsRectEmpty(box));
  AssertTrue('round the whole label: ' + RectStr(box), EqualRect(box, Rect(0, 0, 480, 60)));
  h.FocusedLink := 1;
  box := FocusDiff(h);
  AssertFalse('a focused link: round the link, not the label', EqualRect(box, Rect(0, 0, 480, 60)));
end;

initialization
  RegisterTest(TLinkLabelKeysTest);
  RegisterTest(THtmlLabelKeysTest);
end.
