unit test.searchbox;
{$mode objfpc}{$H+}

{ #435: TTySearchBox, VCL's TSearchBox -- an edit button whose button searches, as Enter does,
  plus a search while typing (SearchDelay), a clear button and a translated placeholder. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms, LCLType, LMessages,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Edit, tyControls.EditButton,
  tyControls.SearchBox, tyControls.StrConsts, tyControls.Button;

type
  TSearchBoxTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FBox: TTySearchBox;
    FSearches, FChanges: Integer;
    FSearchedFor: string;
    procedure CountSearch(Sender: TObject);
    procedure CountChange(Sender: TObject);
    procedure VetoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Build;
    function InkIn(const R: TRect): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultsAreTheConstructorValues;
    procedure TestThePlaceholderIsTranslatedUntilSet;
    procedure TestEnterSearchesWithTheTextIndicator;
    procedure TestEnterGoesToTheDefaultButtonWithoutASearchHandler;
    procedure TestTheButtonSearches;
    procedure TestTheClearButtonComesWithText;
    procedure TestTheClearButtonClearsAsTheUser;
    procedure TestSearchWhileTypingWaitsForThePause;
    procedure TestTheIndicatorIsDrawn;
  end;

implementation

type
  TBoxX = class(TTySearchBox)
  public
    procedure DoKeyDown(AKey: Word; AShift: TShiftState = []);
    function DoKeyKept(AKey: Word): Word;
    procedure DoPress(X, Y: Integer);
    procedure DoRelease(X, Y: Integer);
    procedure TypeChar(const C: TUTF8Char);
    procedure FireTimer;
    function Pending: Boolean;
    function RightRes(APPI: Integer): Integer;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function TypeKey: string;
  end;

  THolder = class(TComponent)
  public
    procedure GetChildren(Proc: TGetChildProc; Root: TComponent); override;
  end;

const
  cCss =
    'TyEdit { background: #FFFFFF; color: #000000; border-color: #808080; ' +
      'border-width: 1px; border-radius: 0px; padding: 4px 6px; }' +
    'TyButton { background: #00FF00; color: #000000; }' +
    'TyButton:hover { background: #FF0000; color: #000000; }' +
    'TyButton:active { background: #0000FF; color: #FFFFFF; }' +
    'TyButton:disabled { background: #FFFF00; color: #808080; }';

procedure THolder.GetChildren(Proc: TGetChildProc; Root: TComponent);
var
  i: Integer;
begin
  for i := 0 to ComponentCount - 1 do Proc(Components[i]);
end;

procedure TBoxX.DoKeyDown(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
end;

function TBoxX.DoKeyKept(AKey: Word): Word;
begin
  Result := AKey;
  KeyDown(Result, []);
end;

procedure TBoxX.DoPress(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TBoxX.DoRelease(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TBoxX.TypeChar(const C: TUTF8Char);
var
  k: TUTF8Char;
begin
  k := C;
  UTF8KeyPress(k);
end;

procedure TBoxX.FireTimer;
begin
  SearchTimerFired(nil);
end;

function TBoxX.Pending: Boolean;
begin
  Result := SearchPending;
end;

function TBoxX.RightRes(APPI: Integer): Integer;
begin
  Result := RightReserve(APPI);
end;

procedure TBoxX.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

function TBoxX.TypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

{ TSearchBoxTest }

procedure TSearchBoxTest.SetUp;
begin
  FSearches := 0;
  FChanges := 0;
  FSearchedFor := '';
end;

procedure TSearchBoxTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
  FBox := nil;
end;

procedure TSearchBoxTest.CountSearch(Sender: TObject);
begin
  Inc(FSearches);
  FSearchedFor := FBox.Text;
end;

procedure TSearchBoxTest.CountChange(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TSearchBoxTest.VetoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  Key := 0;
end;

procedure TSearchBoxTest.Build;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cCss);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 400, 160);
  FBox := TBoxX.Create(FForm);
  FBox.Controller := FCtl;
  FBox.Font.PixelsPerInch := 96;
  FBox.Parent := FForm;
  FBox.SetBounds(10, 10, 200, 28);
  FBox.OnInvokeSearch := @CountSearch;
end;

{ Dark pixels -- the ink of a glyph -- inside R of the box rendered at rest. }
function TSearchBoxTest.InkIn(const R: TRect): Integer;
var
  bmp: TBitmap;
  px: TBGRABitmap;
  x, y: Integer;
  c: TBGRAPixel;
begin
  Result := 0;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(FBox.Width, FBox.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, FBox.Width, FBox.Height);
    FBox.DoubleBuffered := True;
    TBoxX(FBox).RenderTo(bmp.Canvas, Rect(0, 0, FBox.Width, FBox.Height), 96);
    px := TBGRABitmap.Create(bmp);
    try
      for y := R.Top + 2 to R.Bottom - 3 do
        for x := R.Left + 1 to R.Right - 2 do
        begin
          c := px.GetPixel(x, y);
          if (c.red < 100) and (c.green < 100) and (c.blue < 100) then Inc(Result);
        end;
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TSearchBoxTest.TestDefaultsAreTheConstructorValues;

  procedure CheckOrd(const AName: string; AValue: Int64);
  var
    pi: PPropInfo;
  begin
    pi := GetPropInfo(FBox, AName);
    AssertNotNull(AName + ' is published', pi);
    AssertEquals(AName + ': the constructor sets the declared default', pi^.Default,
      GetOrdProp(FBox, pi));
    AssertEquals(AName + ': the expected default', AValue, GetOrdProp(FBox, pi));
  end;

begin
  Build;
  CheckOrd('SearchIndicator', Ord(sbiText));
  CheckOrd('SearchDelay', 0);
  CheckOrd('ShowClearButton', Ord(True));
  CheckOrd('Flat', Ord(True));
  CheckOrd('Layout', Ord(taLeftJustify));
  AssertNotNull('OnInvokeSearch is published', GetPropInfo(FBox, 'OnInvokeSearch'));
  AssertNull('the clear button is the search box''s own: SecondButton is not published',
    GetPropInfo(FBox, 'SecondButton'));
  AssertEquals('it looks like an edit', 'TyEdit', TBoxX(FBox).TypeKey);
  AssertTrue('the search button at the right', FBox.ButtonRect(96).Right = FBox.Width);
end;

procedure TSearchBoxTest.TestThePlaceholderIsTranslatedUntilSet;
var
  src, dst: THolder;
  b: TTySearchBox;
  ms: TMemoryStream;
  txt: TStringStream;

  function RoundTrip(const AHint: string): TTySearchBox;
  begin
    src.DestroyComponents;
    dst.DestroyComponents;
    b := TTySearchBox.Create(src);
    b.Name := 'S';
    b.TextHint := AHint;
    ms.Clear;
    ms.WriteComponent(src);
    ms.Position := 0;
    txt.Size := 0;
    ObjectBinaryToText(ms, txt);
    ms.Position := 0;
    ms.ReadComponent(dst);
    Result := dst.FindComponent('S') as TTySearchBox;
  end;

begin
  src := THolder.Create(nil);
  dst := THolder.Create(nil);
  ms := TMemoryStream.Create;
  txt := TStringStream.Create('');
  try
    src.Name := 'H';
    dst.Name := 'H';
    AssertEquals('a fresh one shows "Search" in the running language', rsTySearchBoxHint,
      RoundTrip(rsTySearchBoxHint).TextHint);
    AssertEquals('and writes no TextHint (the language may differ when it is read): ' +
      txt.DataString, 0, Pos('TextHint', txt.DataString));
    AssertEquals('a hint of the program''s is written and read', 'Find a customer',
      RoundTrip('Find a customer').TextHint);
    AssertEquals('one cleared stays cleared', '', RoundTrip('').TextHint);
  finally
    txt.Free;
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

procedure TSearchBoxTest.TestEnterSearchesWithTheTextIndicator;
var
  m: TLMKey;
begin
  Build;
  FBox.Text := 'abc';
  AssertEquals('Enter is taken', 0, TBoxX(FBox).DoKeyKept(VK_RETURN));
  AssertEquals('and searches', 1, FSearches);
  AssertEquals('for the text', 'abc', FSearchedFor);
  TBoxX(FBox).DoKeyDown(VK_RETURN, [ssShift]);
  AssertEquals('Shift+Enter does not', 1, FSearches);
  m := Default(TLMKey);
  m.Msg := CM_WANTSPECIALKEY;
  m.CharCode := VK_RETURN;
  FBox.Dispatch(m);
  AssertEquals('the box wants Enter: the form''s default button does not take it', 1, m.Result);
  FBox.SearchIndicator := sbiAudio;
  AssertEquals('the audio indicator: Enter is left alone', VK_RETURN, TBoxX(FBox).DoKeyKept(VK_RETURN));
  AssertEquals('and does not search', 1, FSearches);
  m.Result := 0;
  FBox.Dispatch(m);
  AssertEquals('nor wanted', 0, m.Result);
  FBox.SearchIndicator := sbiText;
  FBox.OnKeyDown := @VetoKey;
  TBoxX(FBox).DoKeyDown(VK_RETURN);
  AssertEquals('an OnKeyDown that zeroes the key keeps it from searching', 1, FSearches);
end;

procedure TSearchBoxTest.TestEnterGoesToTheDefaultButtonWithoutASearchHandler;
var
  button: TTyButton;
  m: TLMKey;
begin
  Build;
  button := TTyButton.Create(FForm);
  button.Parent := FForm;
  button.Top := 70;
  button.Default := True;
  button.OnClick := @CountChange;
  FBox.OnInvokeSearch := nil;
  FForm.Show;
  FBox.SetFocus;
  m := Default(TLMKey);
  m.Msg := CM_WANTSPECIALKEY;
  m.CharCode := VK_RETURN;
  FBox.Dispatch(m);
  AssertEquals('a box with no search handler does not claim Enter', 0, m.Result);
  AssertEquals('its key handler also leaves Enter alone', VK_RETURN, TBoxX(FBox).DoKeyKept(VK_RETURN));
  FBox.Perform(LM_KEYDOWN, VK_RETURN, 0);
  FBox.Perform(LM_KEYUP, VK_RETURN, 0);
  AssertEquals('the form activates the default button', 1, FChanges);
end;

procedure TSearchBoxTest.TestTheButtonSearches;
var
  p: TPoint;
begin
  Build;
  FBox.Text := 'x';
  p := CenterPoint(FBox.ButtonRect(96));
  TBoxX(FBox).DoPress(p.X, p.Y);
  TBoxX(FBox).DoRelease(p.X, p.Y);
  AssertEquals('a click on the button searches', 1, FSearches);
  FBox.SearchIndicator := sbiAudio;
  TBoxX(FBox).DoPress(p.X, p.Y);
  TBoxX(FBox).DoRelease(p.X, p.Y);
  AssertEquals('with either indicator', 2, FSearches);
  FBox.ReadOnly := True;
  FBox.ClickButton;
  AssertEquals('read-only: the button is off', 2, FSearches);
end;

procedure TSearchBoxTest.TestTheClearButtonComesWithText;
var
  r, m: TRect;
  res: Integer;
begin
  Build;
  res := TBoxX(FBox).RightRes(96);
  AssertTrue('empty: no clear button', IsRectEmpty(FBox.SecondButtonRect(96)));
  FBox.Text := 'abc';
  r := FBox.SecondButtonRect(96);
  m := FBox.ButtonRect(96);
  AssertFalse('text: the clear button', IsRectEmpty(r));
  AssertEquals('beside the search button, between it and the text', m.Left, r.Right);
  AssertEquals('the text gives it room', res + (r.Right - r.Left), TBoxX(FBox).RightRes(96));
  FBox.ShowClearButton := False;
  AssertTrue('ShowClearButton False: none', IsRectEmpty(FBox.SecondButtonRect(96)));
  AssertEquals('and its room goes', res, TBoxX(FBox).RightRes(96));
  FBox.ShowClearButton := True;
  FBox.Text := '';
  AssertTrue('emptied: gone again', IsRectEmpty(FBox.SecondButtonRect(96)));
  AssertEquals('its room too', res, TBoxX(FBox).RightRes(96));
end;

procedure TSearchBoxTest.TestTheClearButtonClearsAsTheUser;
var
  p: TPoint;
begin
  Build;
  FBox.Text := 'abc';
  FBox.OnChange := @CountChange;
  AssertFalse('setup: a write from code is no user''s edit', FBox.Modified);
  p := CenterPoint(FBox.SecondButtonRect(96));
  TBoxX(FBox).DoPress(p.X, p.Y);
  TBoxX(FBox).DoRelease(p.X, p.Y);
  AssertEquals('the clear button empties the field', '', FBox.Text);
  AssertEquals('OnChange once', 1, FChanges);
  AssertTrue('as the user''s edit: Modified', FBox.Modified);
  AssertEquals('and searches, for nothing', 1, FSearches);
  AssertEquals('', FSearchedFor);
  FBox.Undo;
  AssertEquals('one undo step brings the text back', 'abc', FBox.Text);
end;

procedure TSearchBoxTest.TestSearchWhileTypingWaitsForThePause;
begin
  Build;
  TBoxX(FBox).TypeChar('a');
  AssertFalse('SearchDelay 0: typing does not search', TBoxX(FBox).Pending);
  FBox.SearchDelay := 300;
  TBoxX(FBox).TypeChar('b');
  AssertTrue('a key with SearchDelay: a search is due', TBoxX(FBox).Pending);
  AssertEquals('not yet made', 0, FSearches);
  TBoxX(FBox).FireTimer;
  AssertEquals('the pause is over: it searches', 1, FSearches);
  AssertEquals('for what was typed', 'ab', FSearchedFor);
  AssertFalse('and owes none', TBoxX(FBox).Pending);
  FBox.Text := 'from code';
  AssertFalse('a write from code does not search', TBoxX(FBox).Pending);
  TBoxX(FBox).TypeChar('c');
  TBoxX(FBox).DoKeyDown(VK_RETURN);
  AssertEquals('Enter searches at once', 2, FSearches);
  AssertFalse('and the due one is dropped', TBoxX(FBox).Pending);
  TBoxX(FBox).FireTimer;
  AssertEquals('the timer then finds nothing to do', 2, FSearches);
  TBoxX(FBox).TypeChar('d');
  FBox.SearchDelay := 0;
  AssertFalse('SearchDelay back to 0 drops a due one', TBoxX(FBox).Pending);
end;

procedure TSearchBoxTest.TestTheIndicatorIsDrawn;
var
  r: TRect;
  text, audio: Integer;
begin
  Build;
  r := FBox.ButtonRect(96);
  text := InkIn(r);
  AssertTrue(Format('the magnifier is drawn (%d ink pixels)', [text]), text > 5);
  FBox.SearchIndicator := sbiAudio;
  audio := InkIn(r);
  AssertTrue(Format('the microphone too (%d)', [audio]), audio > 5);
  AssertTrue(Format('and it is another picture (%d / %d)', [text, audio]), text <> audio);
  FBox.Text := 'abc';
  r := FBox.SecondButtonRect(96);
  AssertTrue('the clear button draws its cross', InkIn(r) > 3);
end;

initialization
  RegisterClass(TTySearchBox);
  RegisterTest(TSearchBoxTest);

end.
