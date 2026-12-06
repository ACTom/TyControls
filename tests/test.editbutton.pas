unit test.editbutton;
{$mode objfpc}{$H+}

{ #334: TTyEditButton -- an edit with a button inside its frame, LCL's TEditButton -- and the
  leading hook it added to TTyCustomEdit (Layout = taRightJustify puts the button at the left).

  Pixel cases use a theme in colours no other part of the control is drawn in: the field white,
  TyButton green at rest, red hovered, blue pressed, yellow disabled. They render through RenderTo
  and set DoubleBuffered explicitly, both ways, so a session that double-buffers and one that does
  not draw the same. }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms, LCLType, LCLIntf, LMessages, ImgList,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Base, tyControls.Edit,
  tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.EditButton, tyControls.ComboEdit, tyControls.Painter, tyControls.GlyphButtons,
  tyControls.FileNameEdit, tyControls.DirectoryEdit;

type
  TEditButtonTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    FEd: TTyEditButton;
    FClicks: Integer;
    FDrops: Integer;
    FOnClicks, FOnDblClicks, FDone: Integer;
    FCancelOnDrop: TControl;
    procedure CountClick(Sender: TObject);
    procedure CountDrop(Sender: TObject);
    procedure CountOnClick(Sender: TObject);
    procedure CountOnDblClick(Sender: TObject);
    procedure CountDone(Sender: TObject);
    procedure DropThenCancel(Sender: TObject);
    function CaretInTextArea: Boolean;
    procedure Build(const ACss: string = '');
    function BtnCenter: TPoint;
    function TextPoint: TPoint;
    function PixelAt(const APt: TPoint; ADoubleBuffered: Boolean): TBGRAPixel;
    procedure CheckTextArea(APPI: Integer; ALayout: TLeftRight);
    procedure CheckIconInset(APPI: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultsAreTheConstructorValues;
    procedure TestTextAreaExcludesTheButtonRight96;
    procedure TestTextAreaExcludesTheButtonRight168;
    procedure TestTextAreaExcludesTheButtonLeft96;
    procedure TestTextAreaExcludesTheButtonLeft168;
    procedure TestTheTextScrollsShortOfTheButtonOnEitherSide;
    procedure TestAPlainEditReservesNothingOnTheLeft;
    procedure TestAClickFiresOnButtonClickOnce;
    procedure TestPressInsideReleaseOutsideDoesNothing;
    procedure TestAButtonThatIsOffDoesNothing;
    procedure TestTheButtonObjectIsLclsButton;
    procedure TestDirectInputOffLocksTheTextButNotTheButton;
    procedure TestFocusOnButtonClick;
    procedure TestButtonOnlyWhenFocused;
    procedure TestButtonWidthFollowsTheThemeAndThePPI;
    procedure TestImagesResolveLikeAGlyphButton;
    procedure TestAnImageButtonGivesItsIconTheFieldsInset96;
    procedure TestAnImageButtonGivesItsIconTheFieldsInset168;
    procedure TestACaptionButtonIsAsWideAsItsCaption;
    procedure TestAWrongClassImagesReferenceIsRefused;
    procedure TestTheCursorOverTheButton;
    procedure TestTheButtonHintIsShownOverTheButtonOnly;
    procedure TestHoverPressedFlatAndDisabledLookDifferent;
    procedure TestTheLeftButtonFillsTheLeftOfTheField;
    procedure TestFlatDropsTheDivider;
    procedure TestA3DWellKeepsItsFrame;
    procedure TestA3DSkinButtonIsRaisedAndSinksWhenPressed;
    procedure TestAnOpacityThemeFadesTheDisabledButton;
    procedure TestRightToLeftKeepsTheButtonWhereLayoutPutsIt;
    procedure TestTheComboEditChevronFiresOnDropDownThroughTheBase;
    procedure TestALostCaptureLetsGoOfTheButton;
    procedure TestAModalDropDownDoesNotLeaveTheChevronPressed;
    procedure TestTheButtonFiresNoOnClickOrOnDblClick;
    procedure TestAWidthChangeKeepsTheCaretInView;
    procedure TestAPressThatBroughtTheFocusIsATextPress;
    procedure TestCrossingBetweenTextAndButtonCancelsTheHint;
    procedure TestDirectInputOffFiresNoEditingDone;
    procedure TestTheComboEditsFlatDefaultIsItsConstructors;
    procedure TestTheTextScrollsShortOfARightButton;
    procedure TestAHostThatOwnsItsImageListFreesCleanly;
    procedure TestUnlinkLetsGoOfTheList;
    procedure TestAFormConvertedFromLclLoads;
  end;

implementation

type
  TEdX = class(TTyEditButton)
  public
    FClip: string;
    function ReadClipboardText: string; override;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    procedure DoMove(X, Y: Integer; AShift: TShiftState = []);
    procedure DoPress(X, Y: Integer);
    procedure DoRelease(X, Y: Integer);
    procedure DoLeave;
    procedure DoKey(const AChar: TUTF8Char);
    function TextStart(APPI: Integer): Integer;
    function RightRes(APPI: Integer): Integer;
    function LeftRes(APPI: Integer): Integer;
    function Shown: Boolean;
    function PadLeft: Integer;
    function PadRight: Integer;
    function AlignOff(APPI: Integer): Integer;
    function TypeKey: string;
    function CaptionWidth(const AText: string; APPI: Integer): Integer;
  public
    FCutTo: string;
    FLeftDown: Boolean;
    FHintZones: Integer;
    procedure WriteClipboardText(const S: string); override;
    function LeftButtonIsDown: Boolean; override;
    procedure HintZoneChanged; override;
    procedure DoKeyDown(AKey: Word; AShift: TShiftState);
    procedure DoIme(const S: string);
    procedure DoInjectAt(const S: string);
    procedure DoEnterNow;
    procedure DoExitNow;
    function States: TTyStateSet;
  end;

  TComboFlatPub = class(TTyComboEdit)
  published
    property Flat;
  end;

  TComboX = class(TTyComboEdit)
  public
    procedure DoPress(X, Y: Integer);
    procedure DoRelease(X, Y: Integer);
    function BtnRect: TRect;
  end;

  TPlainX = class(TTyEdit)
  public
    function TextStart(APPI: Integer): Integer;
    function LeftRes(APPI: Integer): Integer;
    function LeadZone(APPI: Integer): TRect;
  end;

  TPicsForm = class(TForm);

  TEdAccess = class(TTyCustomEdit);

const
  cCss =
    'TyEdit { background: #FFFFFF; color: #000000; border-color: #808080; ' +
      'border-width: 1px; border-radius: 0px; padding: 4px 6px; }' +
    'TyButton { background: #00FF00; color: #000000; }' +
    'TyButton:hover { background: #FF0000; color: #000000; }' +
    'TyButton:active { background: #0000FF; color: #FFFFFF; }' +
    'TyButton:disabled { background: #FFFF00; color: #808080; }';

function TEdX.ReadClipboardText: string;
begin
  Result := FClip;
end;

procedure TEdX.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

procedure TEdX.DoMove(X, Y: Integer; AShift: TShiftState);
begin
  MouseMove(AShift, X, Y);
end;

procedure TEdX.DoPress(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TEdX.DoRelease(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TEdX.DoLeave;
begin
  MouseLeave;
end;

procedure TEdX.DoKey(const AChar: TUTF8Char);
var
  k: TUTF8Char;
begin
  k := AChar;
  UTF8KeyPress(k);
end;

function TEdX.TextStart(APPI: Integer): Integer;
begin
  Result := TextStartX(APPI);
end;

function TEdX.RightRes(APPI: Integer): Integer;
begin
  Result := RightReserve(APPI);
end;

function TEdX.LeftRes(APPI: Integer): Integer;
begin
  Result := LeftReserve(APPI);
end;

function TEdX.Shown: Boolean;
begin
  Result := ButtonShown;
end;

function TEdX.PadLeft: Integer;
begin
  Result := CurrentStyle.Padding.Left;
end;

function TEdX.PadRight: Integer;
begin
  Result := CurrentStyle.Padding.Right;
end;

function TEdX.AlignOff(APPI: Integer): Integer;
begin
  Result := AlignOffset(APPI);
end;

function TEdX.TypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

procedure TEdX.WriteClipboardText(const S: string);
begin
  FCutTo := S;
end;

function TEdX.LeftButtonIsDown: Boolean;
begin
  Result := FLeftDown;
end;

procedure TEdX.HintZoneChanged;
begin
  Inc(FHintZones);
end;

procedure TEdX.DoKeyDown(AKey: Word; AShift: TShiftState);
var
  k: Word;
begin
  k := AKey;
  KeyDown(k, AShift);
end;

procedure TEdX.DoIme(const S: string);
begin
  HandleImeCommit(S);
end;

procedure TEdX.DoInjectAt(const S: string);
begin
  InjectStringAt(S);
end;

procedure TEdX.DoEnterNow;
begin
  DoEnter;
end;

procedure TEdX.DoExitNow;
begin
  DoExit;
end;

function TEdX.States: TTyStateSet;
begin
  Result := ButtonStates;
end;

function TEdX.CaptionWidth(const AText: string; APPI: Integer): Integer;
begin
  Result := TyMeasureRenderedTextWidth(AText, CurrentStyle.FontName,
    ResolveFontSize(CurrentStyle), CurrentStyle.FontWeight, APPI);
end;

procedure TComboX.DoPress(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TComboX.DoRelease(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

function TComboX.BtnRect: TRect;
begin
  Result := ButtonRect(Font.PixelsPerInch);
end;

function TPlainX.TextStart(APPI: Integer): Integer;
begin
  Result := TextStartX(APPI);
end;

function TPlainX.LeftRes(APPI: Integer): Integer;
begin
  Result := LeftReserve(APPI);
end;

function TPlainX.LeadZone(APPI: Integer): TRect;
begin
  Result := LeadingZone(APPI);
end;

{ Freed blocks are filled with $7F and kept (test.danglingrefs' quarantine): a stale reference
  then meets garbage every time instead of whatever the heap put there next. }
const
  CQuarantineMax = 16384;
var
  GOldMM: TMemoryManager;
  GQuarantine: array[0..CQuarantineMax - 1] of Pointer;
  GQuarantined: Integer;

function PoisonFreemem(p: Pointer): PtrUInt;
begin
  if p = nil then Exit(0);
  if GQuarantined >= CQuarantineMax then Exit(GOldMM.Freemem(p));
  Result := GOldMM.MemSize(p);
  FillChar(p^, Result, $7F);
  GQuarantine[GQuarantined] := p;
  Inc(GQuarantined);
end;

function PoisonFreememSize(p: Pointer; ASize: PtrUInt): PtrUInt;
begin
  Result := PoisonFreemem(p);
end;

procedure BeginPoison;
var
  mm: TMemoryManager;
begin
  GetMemoryManager(GOldMM);
  mm := GOldMM;
  mm.Freemem := @PoisonFreemem;
  mm.FreememSize := @PoisonFreememSize;
  GQuarantined := 0;
  SetMemoryManager(mm);
end;

procedure EndPoison;
var
  i: Integer;
begin
  SetMemoryManager(GOldMM);
  for i := 0 to GQuarantined - 1 do
    GOldMM.Freemem(GQuarantine[i]);
  GQuarantined := 0;
end;

function IsColor(const C: TBGRAPixel; R, G, B: Byte): Boolean;
begin
  Result := (Abs(C.red - R) < 40) and (Abs(C.green - G) < 40) and (Abs(C.blue - B) < 40);
end;

function PxStr(const C: TBGRAPixel): string;
begin
  Result := Format('(%d,%d,%d)', [C.red, C.green, C.blue]);
end;

procedure ReadText(const AText: string; ARoot: TComponent);
var
  txt: TStringStream;
  bin: TMemoryStream;
begin
  txt := TStringStream.Create(AText);
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(ARoot);
  finally
    bin.Free;
    txt.Free;
  end;
end;

{ A list over a collection of solid AColor squares, one per name, in that order. }
function SquareList(AOwner: TComponent; const ANames: array of string;
  AColor: TBGRAPixel): TTyVirtualImageList;
var
  coll: TTyImageCollection;
  m: TBGRABitmap;
  i: Integer;
begin
  coll := TTyImageCollection.Create(AOwner);
  m := TBGRABitmap.Create(32, 32, AColor);
  try
    for i := 0 to High(ANames) do coll.AddBitmap(ANames[i], m);
  finally
    m.Free;
  end;
  Result := TTyVirtualImageList.Create(AOwner);
  Result.Collection := coll;
  for i := 0 to High(ANames) do Result.Names.Add(ANames[i]);
end;

{ TEditButtonTest }

procedure TEditButtonTest.CountClick(Sender: TObject);
begin
  Inc(FClicks);
end;

procedure TEditButtonTest.CountDrop(Sender: TObject);
begin
  Inc(FDrops);
end;

procedure TEditButtonTest.CountOnClick(Sender: TObject);
begin
  Inc(FOnClicks);
end;

procedure TEditButtonTest.CountOnDblClick(Sender: TObject);
begin
  Inc(FOnDblClicks);
end;

procedure TEditButtonTest.CountDone(Sender: TObject);
begin
  Inc(FDone);
end;

{ What ShowModal does to the control holding the capture before its window runs. }
procedure TEditButtonTest.DropThenCancel(Sender: TObject);
begin
  Inc(FDrops);
  FCancelOnDrop.Perform(LM_CANCELMODE, 0, 0);
end;

{ The live caret is drawn inside the text area: right of the left padding and reserve, left of
  the right padding and reserve. }
function TEditButtonTest.CaretInTextArea: Boolean;
var
  x: Integer;
begin
  x := FEd.CaretDrawX(96) - FEd.ScrollX;
  Result := (x >= TEdX(FEd).TextStart(96))
    and (x <= FEd.Width - TEdX(FEd).PadRight - TEdX(FEd).RightRes(96));
end;

procedure TEditButtonTest.SetUp;
begin
  FClicks := 0;
  FDrops := 0;
  FOnClicks := 0;
  FOnDblClicks := 0;
  FDone := 0;
end;

procedure TEditButtonTest.Build(const ACss: string);
begin
  FCtl := TTyStyleController.Create(nil);
  if ACss <> '' then FCtl.LoadThemeCss(ACss) else FCtl.LoadThemeCss(cCss);
  FForm := TForm.CreateNew(nil);
  FForm.Color := clWhite;
  FForm.SetBounds(-4000, -4000, 400, 160);
  FEd := TEdX.Create(FForm);
  FEd.Controller := FCtl;
  FEd.Font.PixelsPerInch := 96;
  FEd.Parent := FForm;
  FEd.SetBounds(10, 10, 160, 28);
  FEd.OnButtonClick := @CountClick;
end;

procedure TEditButtonTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
  FEd := nil;
end;

function TEditButtonTest.BtnCenter: TPoint;
begin
  Result := CenterPoint(FEd.ButtonRect(FEd.Font.PixelsPerInch));
end;

function TEditButtonTest.TextPoint: TPoint;
begin
  Result := Point(FEd.Width div 2, FEd.Height div 2);
end;

function TEditButtonTest.PixelAt(const APt: TPoint; ADoubleBuffered: Boolean): TBGRAPixel;
var
  bmp: TBitmap;
  px: TBGRABitmap;
  r: TRect;
begin
  FEd.DoubleBuffered := ADoubleBuffered;
  r := Rect(0, 0, FEd.Width, FEd.Height);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(r.Right, r.Bottom);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(r);
    TEdX(FEd).RenderTo(bmp.Canvas, r, FEd.Font.PixelsPerInch);
    px := TBGRABitmap.Create(bmp);
    try
      Result := px.GetPixel(APt.X, APt.Y);
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TEditButtonTest.TestDefaultsAreTheConstructorValues;

  procedure CheckOrd(const AName: string; AValue: Int64);
  var
    pi: PPropInfo;
  begin
    pi := GetPropInfo(FEd, AName);
    AssertNotNull(AName + ' is published', pi);
    AssertEquals(AName + ': the constructor sets the declared default', pi^.Default,
      GetOrdProp(FEd, pi));
    AssertEquals(AName + ': the expected default', AValue, GetOrdProp(FEd, pi));
  end;

begin
  Build;
  CheckOrd('ButtonWidth', 0);
  CheckOrd('ButtonCursor', crDefault);
  CheckOrd('ButtonOnlyWhenFocused', Ord(False));
  CheckOrd('DirectInput', Ord(True));
  CheckOrd('FocusOnButtonClick', Ord(False));
  CheckOrd('Flat', Ord(False));
  CheckOrd('Layout', Ord(taLeftJustify));
  CheckOrd('Spacing', 0);
  CheckOrd('ImageIndex', -1);
  AssertEquals('ButtonCaption', '', FEd.ButtonCaption);
  AssertTrue('Button.Enabled', FEd.Button.Enabled);
  AssertTrue('Button.Visible', FEd.Button.Visible);
  AssertNull('Button.Enabled / .Visible are not published (LCL: not stored)',
    GetPropInfo(FEd, 'ButtonEnabled'));
  AssertNull('nor is Button', GetPropInfo(FEd, 'Button'));
  AssertEquals('ButtonHint', '', FEd.ButtonHint);
  AssertEquals('ImageName', '', FEd.ImageName);
  AssertTrue('Images', FEd.Images = nil);
  AssertNotNull('OnButtonClick is published', GetPropInfo(FEd, 'OnButtonClick'));
  AssertEquals('the TyEdit typeKey: it looks like an edit', 'TyEdit', TEdX(FEd).TypeKey);
end;

procedure TEditButtonTest.CheckTextArea(APPI: Integer; ALayout: TLeftRight);
var
  bw, pl, pr, w, start, len, xEnd, limit: Integer;
  tag: string;
begin
  Build;
  tag := Format('%d PPI, Layout %d: ', [APPI, Ord(ALayout)]);
  FEd.Font.PixelsPerInch := APPI;
  FEd.SetBounds(10, 10, MulDiv(160, APPI, 96), MulDiv(28, APPI, 96));
  FEd.Layout := ALayout;
  bw := MulDiv(18, APPI, 96);   // TyFieldButtonWidth: the theme sets no --field-button-width
  pl := MulDiv(TEdX(FEd).PadLeft, APPI, 96);
  pr := MulDiv(TEdX(FEd).PadRight, APPI, 96);
  AssertEquals(tag + 'the button''s width', bw, FEd.ButtonRect(APPI).Right - FEd.ButtonRect(APPI).Left);
  if ALayout = taRightJustify then
  begin
    AssertEquals(tag + 'the button is at the left edge', 0, FEd.ButtonRect(APPI).Left);
    start := pl + bw;
    AssertEquals(tag + 'nothing reserved at the right', 0, TEdX(FEd).RightRes(APPI));
  end
  else
  begin
    AssertEquals(tag + 'the button is at the right edge', FEd.Width, FEd.ButtonRect(APPI).Right);
    start := pl;
    AssertEquals(tag + 'nothing reserved at the left', 0, TEdX(FEd).LeftRes(APPI));
  end;
  FEd.Text := 'abc';
  AssertEquals(tag + 'the text starts past the padding and, on the left, the button',
    start, TEdX(FEd).TextStart(APPI));
  AssertEquals(tag + 'the caret before the first character there', start, FEd.CaretPixelXAt(0, APPI));
  { Hit test: a click a pixel inside the text start puts the caret before the first character;
    one at the far end of the text, after the last. }
  AssertEquals(tag + 'hit at the text''s left end', 0, FEd.CaretIndexAtX(start + 1));
  len := 3;
  xEnd := FEd.CaretPixelXAt(len, APPI);
  AssertEquals(tag + 'hit at the text''s right end', len, FEd.CaretIndexAtX(xEnd + 1));
  AssertEquals(tag + 'and a pixel before its first character still before it',
    0, FEd.CaretIndexAtX(start - 1));
  { The right end of the view: a long text with the caret at its end is scrolled so the caret
    stands left of the right padding and, on the right, of the button. }
  FEd.Text := StringOfChar('m', 60);
  FEd.SelStart := 60;
  w := FEd.Width;
  if ALayout = taRightJustify then limit := w - pr else limit := w - pr - bw;
  AssertTrue(tag + Format('the caret at the end stays short of the button (%d > %d)',
    [FEd.CaretDrawX(APPI) - FEd.ScrollX, limit]),
    FEd.CaretDrawX(APPI) - FEd.ScrollX <= limit);
  AssertTrue(tag + 'and the text did scroll', FEd.ScrollX > 0);
end;

procedure TEditButtonTest.TestTextAreaExcludesTheButtonRight96;
begin
  CheckTextArea(96, taLeftJustify);
end;

procedure TEditButtonTest.TestTextAreaExcludesTheButtonRight168;
begin
  CheckTextArea(168, taLeftJustify);
end;

procedure TEditButtonTest.TestTextAreaExcludesTheButtonLeft96;
begin
  CheckTextArea(96, taRightJustify);
end;

procedure TEditButtonTest.TestTextAreaExcludesTheButtonLeft168;
begin
  CheckTextArea(168, taRightJustify);
end;

{ Scrolled back to the start, the first character comes back to the text start -- right of the
  button when it is on the left: the scroll clamp and the caret scroll both start there. }
procedure TEditButtonTest.TestTheTextScrollsShortOfTheButtonOnEitherSide;
var
  start, tw: Integer;
begin
  Build;
  FEd.Layout := taRightJustify;
  FEd.Text := StringOfChar('m', 60);
  FEd.SelStart := 60;
  AssertTrue('precondition: scrolled', FEd.ScrollX > 0);
  FEd.SelStart := 0;
  start := TEdX(FEd).TextStart(96);
  AssertEquals('back at the start the text is unscrolled', 0, FEd.ScrollX);
  AssertTrue('and the caret is right of the button',
    FEd.CaretDrawX(96) - FEd.ScrollX >= FEd.ButtonRect(96).Right);
  AssertEquals('at the text start', start, FEd.CaretDrawX(96) - FEd.ScrollX);
  { Centre alignment measures the view between the button and the right padding. }
  FEd.Text := 'ab';
  FEd.Alignment := taCenter;
  tw := FEd.CaretPixelXAt(2, 96) - FEd.CaretPixelXAt(0, 96);
  AssertEquals('centred in the view that excludes the button',
    ((FEd.Width - TEdX(FEd).PadRight - start) - tw) div 2, TEdX(FEd).AlignOff(96));
end;

{ The leading hook's default reserves nothing: a plain edit's text still starts at its left
  padding, and it has no leading zone. (The pixels are compared with main's build by the
  A/B probe; see the report.) }
procedure TEditButtonTest.TestAPlainEditReservesNothingOnTheLeft;
var
  e: TPlainX;
begin
  e := TPlainX.Create(nil);
  try
    e.Font.PixelsPerInch := 96;
    e.SetBounds(0, 0, 160, 28);
    e.Text := 'abc';
    AssertEquals('no leading reserve', 0, e.LeftRes(96));
    AssertTrue('no leading zone', IsRectEmpty(e.LeadZone(96)));
    AssertEquals('the text starts at the left padding',
      MulDiv(e.CurrentStyle.Padding.Left, 96, 96), e.TextStart(96));
    AssertEquals('at 168 PPI too', MulDiv(e.CurrentStyle.Padding.Left, 168, 96), e.TextStart(168));
    AssertEquals('the caret before the first character there', e.TextStart(96), e.CaretPixelXAt(0, 96));
  finally
    e.Free;
  end;
end;

procedure TEditButtonTest.TestAClickFiresOnButtonClickOnce;
begin
  Build;
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  AssertEquals('the press alone does not click', 0, FClicks);
  TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
  AssertEquals('press and release on the button: one click', 1, FClicks);
  TEdX(FEd).DoPress(TextPoint.X, TextPoint.Y);
  TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
  AssertEquals('a press on the text released on the button is no click', 1, FClicks);
  FEd.ClickButton;
  AssertEquals('ClickButton clicks', 2, FClicks);
end;

procedure TEditButtonTest.TestPressInsideReleaseOutsideDoesNothing;
begin
  Build;
  FEd.Text := 'hello';
  FEd.SelStart := 2;
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  TEdX(FEd).DoMove(TextPoint.X, TextPoint.Y, [ssLeft]);
  TEdX(FEd).DoRelease(TextPoint.X, TextPoint.Y);
  AssertEquals('dragged off and released: nothing', 0, FClicks);
  AssertEquals('and the press placed no caret', 2, FEd.CaretPos);
  AssertEquals('nor selected anything (no AutoSelect on the button''s release)', 0, FEd.SelLength);
  { Off and back on again: the release is on the button, so it is a click, as on a button. }
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  TEdX(FEd).DoMove(TextPoint.X, TextPoint.Y, [ssLeft]);
  TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y, [ssLeft]);
  TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
  AssertEquals('back on the button and released there: a click', 1, FClicks);
end;

procedure TEditButtonTest.TestAButtonThatIsOffDoesNothing;

  procedure TryBoth(const AWhy: string);
  begin
    TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
    TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
    FEd.ClickButton;
    AssertEquals(AWhy + ': neither a click nor ClickButton fires', 0, FClicks);
  end;

begin
  Build;
  FEd.Text := 'hello';
  FEd.ReadOnly := True;
  TryBoth('ReadOnly');
  AssertEquals('ReadOnly: the press on the button placed no caret either', 5, FEd.CaretPos);
  FEd.ReadOnly := False;
  FEd.Button.Enabled := False;
  TryBoth('Button.Enabled = False');
  FEd.Button.Enabled := True;
  FEd.Enabled := False;
  TryBoth('the control disabled');
  FEd.Enabled := True;
  FEd.Button.Visible := False;
  FEd.ClickButton;
  AssertEquals('Button.Visible = False: no button to click', 0, FClicks);
  FEd.Button.Visible := True;
  FEd.ClickButton;
  AssertEquals('control: all back on, it clicks', 1, FClicks);
end;

{ LCL code reaches the button through Button: Enabled and Visible live there only, the rest is
  the edit's own state through a second door. }
procedure TEditButtonTest.TestTheButtonObjectIsLclsButton;
var
  bw, start: Integer;
begin
  Build;
  FEd.Text := 'abc';
  bw := FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left;
  start := TEdX(FEd).TextStart(96);
  FEd.Button.Enabled := False;
  FEd.Button.Click;
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
  AssertEquals('Button.Enabled := False turns the button off', 0, FClicks);
  FEd.Button.Enabled := True;
  FEd.Button.Click;
  AssertEquals('Button.Click clicks it', 1, FClicks);
  AssertEquals('precondition: a button is reserved', bw, TEdX(FEd).RightRes(96));
  FEd.Button.Visible := False;
  AssertEquals('Button.Visible := False: no reserve, the text gets the room', 0,
    TEdX(FEd).RightRes(96));
  AssertTrue('and no button to hit', IsRectEmpty(FEd.ButtonRect(96)));
  FEd.Layout := taRightJustify;
  AssertEquals('on the left too: the text starts at the padding', start, TEdX(FEd).TextStart(96));
  FEd.Button.Visible := True;
  AssertEquals('back: the text starts past the button', start + bw, TEdX(FEd).TextStart(96));
  FEd.Button.Caption := 'Browse';
  AssertEquals('Button.Caption is ButtonCaption', 'Browse', FEd.ButtonCaption);
  FEd.ButtonCaption := 'Pick';
  AssertEquals('and the other way', 'Pick', FEd.Button.Caption);
  FEd.Button.Hint := 'h';
  AssertEquals('Button.Hint is ButtonHint', 'h', FEd.ButtonHint);
  FEd.Button.Width := 40;
  AssertEquals('Button.Width is ButtonWidth', 40, FEd.ButtonWidth);
  FEd.Button.Cursor := crHandPoint;
  AssertTrue('Button.Cursor is ButtonCursor', FEd.ButtonCursor = crHandPoint);
  FEd.Button.Flat := True;
  AssertTrue('Button.Flat is Flat', FEd.Flat);
  FEd.ImageIndex := 3;
  AssertEquals('Button.ImageIndex is ImageIndex', 3, FEd.Button.ImageIndex);
  AssertTrue('the button is owned by the edit', FEd.Button.GetNamePath <> '');
end;

procedure TEditButtonTest.TestDirectInputOffLocksTheTextButNotTheButton;
begin
  Build;
  FEd.DirectInput := False;
  FEd.Text := 'abc';
  AssertEquals('code still writes Text', 'abc', FEd.Text);
  FEd.SelStart := 3;
  TEdX(FEd).DoKey('x');
  AssertEquals('typing does nothing', 'abc', FEd.Text);
  FEd.InjectBackspace;
  AssertEquals('Backspace does nothing', 'abc', FEd.Text);
  TEdX(FEd).FClip := 'pasted';
  FEd.PasteFromClipboard;
  AssertEquals('paste does nothing', 'abc', FEd.Text);
  FEd.SelStart := 0;
  FEd.InjectDelete;
  AssertEquals('Delete does nothing', 'abc', FEd.Text);
  FEd.SelectAll;
  FEd.CutToClipboard;
  AssertEquals('cut leaves the text', 'abc', FEd.Text);
  AssertEquals('and only copies it', 'abc', TEdX(FEd).FCutTo);
  FEd.SelStart := 3;
  TEdX(FEd).DoKeyDown(VK_BACK, [ssCtrl]);
  AssertEquals('Ctrl+Backspace (word) does nothing', 'abc', FEd.Text);
  FEd.SelStart := 0;
  TEdX(FEd).DoKeyDown(VK_DELETE, [ssCtrl]);
  AssertEquals('Ctrl+Delete (word) does nothing', 'abc', FEd.Text);
  TEdX(FEd).DoIme('xyz');
  AssertEquals('an input-method commit does nothing', 'abc', FEd.Text);
  TEdX(FEd).DoInjectAt('xyz');
  AssertEquals('nor an insert from the input path', 'abc', FEd.Text);
  AssertTrue('the input method is told the text is locked', FEd.ImeIsReadOnly);
  FEd.DirectInput := True;
  FEd.SelStart := 3;
  TEdX(FEd).DoKey('q');
  FEd.DirectInput := False;
  AssertEquals('precondition: an undo step', 'abcq', FEd.Text);
  TEdX(FEd).DoKeyDown(VK_Z, [ssCtrl]);
  AssertEquals('Ctrl+Z does nothing', 'abcq', FEd.Text);
  FEd.DirectInput := True;
  TEdX(FEd).DoKeyDown(VK_Z, [ssCtrl]);
  FEd.DirectInput := False;
  AssertEquals('precondition: undone with input on', 'abc', FEd.Text);
  TEdX(FEd).DoKeyDown(VK_Y, [ssCtrl]);
  AssertEquals('Ctrl+Y does nothing', 'abc', FEd.Text);
  FEd.SelectAll;
  FEd.SelText := 'code';
  AssertEquals('SelText from code goes in', 'code', FEd.Text);
  AssertTrue('the menu sees the text locked', FEd.TeIsReadOnly);
  FEd.ClickButton;
  AssertEquals('the button still fires', 1, FClicks);
  FEd.DirectInput := True;
  FEd.SelStart := 4;
  TEdX(FEd).DoKey('x');
  AssertEquals('control: with DirectInput typing goes in', 'codex', FEd.Text);
end;

procedure TEditButtonTest.TestFocusOnButtonClick;
var
  other: TTyEdit;
begin
  Build;
  other := TTyEdit.Create(FForm);
  other.Parent := FForm;
  other.SetBounds(10, 60, 100, 28);
  FForm.Show;
  other.SetFocus;
  Forms.Application.ProcessMessages;
  AssertTrue('precondition: the focus is elsewhere', FForm.ActiveControl = other);
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
  Forms.Application.ProcessMessages;
  AssertEquals('precondition: clicked', 1, FClicks);
  AssertTrue('FocusOnButtonClick False: the focus stays where it was', FForm.ActiveControl = other);
  FEd.FocusOnButtonClick := True;
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
  Forms.Application.ProcessMessages;
  AssertTrue('FocusOnButtonClick True: the edit takes it', FForm.ActiveControl = FEd);
end;

procedure TEditButtonTest.TestButtonOnlyWhenFocused;
var
  other: TTyEdit;
  bw: Integer;
begin
  Build;
  other := TTyEdit.Create(FForm);
  other.Parent := FForm;
  other.SetBounds(10, 60, 100, 28);
  FForm.Show;
  other.SetFocus;
  Forms.Application.ProcessMessages;
  bw := FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left;
  AssertEquals('precondition: a button is reserved', bw, TEdX(FEd).RightRes(96));
  FEd.ButtonOnlyWhenFocused := True;
  AssertFalse('not focused: no button', TEdX(FEd).Shown);
  AssertEquals('so no reserve -- the text gets the room', 0, TEdX(FEd).RightRes(96));
  AssertTrue('and no button to hit', IsRectEmpty(FEd.ButtonRect(96)));
  FEd.Text := StringOfChar('m', 60);
  FEd.SelStart := 60;
  FEd.SetFocus;
  Forms.Application.ProcessMessages;
  AssertTrue('precondition: focused', FEd.Focused);
  AssertEquals('focused: the button''s reserve', bw, TEdX(FEd).RightRes(96));
  AssertTrue('and the caret at the end of the scrolled text is in view, not under the button',
    CaretInTextArea);
  other.SetFocus;
  Forms.Application.ProcessMessages;
  AssertEquals('and gone again when the focus leaves', 0, TEdX(FEd).RightRes(96));
  { A focus visit the widgetset has not reported yet: Focused still answers False inside DoEnter
    on some widgetsets, and the button that comes with the visit must not cover the caret. As
    a click brings it: no AutoSelect, whose SelectAll would scroll the caret into view itself. }
  FEd.AutoSelect := False;
  TEdX(FEd).DoEnterNow;
  AssertFalse('precondition: not Focused', FEd.Focused);
  AssertEquals('the button came with the visit', bw, TEdX(FEd).RightRes(96));
  AssertTrue('and the caret at the end is kept in view, not under it', CaretInTextArea);
  TEdX(FEd).DoExitNow;
  AssertTrue('the text keeps no scroll past its end once the room is back',
    FEd.ScrollX <= FEd.CaretPixelXAt(60, 96) - (FEd.Width - TEdX(FEd).PadRight) + 2);
end;

procedure TEditButtonTest.TestButtonWidthFollowsTheThemeAndThePPI;
begin
  Build(cCss + ':root { --field-button-width: 30px; }');
  AssertEquals('ButtonWidth 0: the theme''s --field-button-width', 30,
    FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left);
  FCtl.LoadThemeCss(cCss + ':root { --field-button-width: 22px; }');
  AssertEquals('read live: the theme changed', 22,
    FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left);
  AssertEquals('scaled at 168 PPI', MulDiv(22, 168, 96), TEdX(FEd).RightRes(168));
  FEd.ButtonWidth := 25;
  AssertEquals('an explicit width, logical px', 25, TEdX(FEd).RightRes(96));
  AssertEquals('scaled by the PPI', MulDiv(25, 168, 96), TEdX(FEd).RightRes(168));
  FEd.Spacing := 4;
  AssertEquals('Spacing adds to the reserve, scaled',
    MulDiv(25, 168, 96) + MulDiv(4, 168, 96), TEdX(FEd).RightRes(168));
  AssertEquals('but not to the button', 25, FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left);
end;

procedure TEditButtonTest.TestImagesResolveLikeAGlyphButton;
var
  list: TTyVirtualImageList;
begin
  Build;
  list := SquareList(FForm, ['open', 'save'], BGRA(255, 0, 255));
  { An index written before there is a list stays pending and becomes the name. }
  FEd.ImageIndex := 1;
  AssertEquals('no list yet: the index is kept', 1, FEd.ImageIndex);
  AssertEquals('and no name', '', FEd.ImageName);
  FEd.Images := list;
  AssertEquals('the list arrives: the index becomes its name', 'save', FEd.ImageName);
  { The name is the state: a reorder keeps the icon, the index follows. }
  list.Names.Exchange(0, 1);
  AssertEquals('reordered: the name stays', 'save', FEd.ImageName);
  AssertEquals('and the index follows it', 0, FEd.ImageIndex);
  AssertFalse('the index is not streamed beside a name', IsStoredProp(FEd, 'ImageIndex'));
  { A written name wins over an earlier index. }
  FEd.ImageIndex := 1;
  FEd.ImageName := 'nope';
  AssertEquals('a name the list lacks: no image', -1, FEd.ImageIndex);
  FEd.ImageName := 'open';
  AssertEquals('ImageName -> ImageIndex', 1, FEd.ImageIndex);
  { The list going drops it. }
  list.Free;
  AssertTrue('a freed list is dropped', FEd.Images = nil);
end;

{ The theme's button width is cut for a chevron; an icon gets the inset the field gives its
  text -- the horizontal padding, 6 px here -- on both sides. }
procedure TEditButtonTest.CheckIconInset(APPI: Integer);
var
  bmp: TBitmap;
  px: TBGRABitmap;
  r: TRect;
  x, y, first, last, pad, h: Integer;
  c: TBGRAPixel;
  tag: string;
begin
  Build;
  tag := Format('%d PPI: ', [APPI]);
  FEd.Images := SquareList(FForm, ['open'], BGRA(255, 0, 255));
  FEd.ImageName := 'open';
  FEd.Font.PixelsPerInch := APPI;
  h := MulDiv(28, APPI, 96);
  FEd.SetBounds(10, 10, MulDiv(160, APPI, 96), h);
  pad := MulDiv(6, APPI, 96);
  r := FEd.ButtonRect(APPI);
  AssertEquals(tag + 'auto width: the icon and the padding on both sides',
    MulDiv(16, APPI, 96) + 2 * pad, r.Right - r.Left);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(FEd.Width, h);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, FEd.Width, h);
    FEd.DoubleBuffered := True;
    TEdX(FEd).RenderTo(bmp.Canvas, Rect(0, 0, FEd.Width, h), APPI);
    px := TBGRABitmap.Create(bmp);
    try
      first := MaxInt;
      last := -1;
      for x := r.Left to r.Right - 1 do
        for y := 0 to h - 1 do
        begin
          c := px.GetPixel(x, y);
          if (c.red > 200) and (c.green < 80) and (c.blue > 200) then
          begin
            if x < first then first := x;
            if x > last then last := x;
          end;
        end;
      AssertTrue(tag + 'precondition: the icon is drawn', last >= 0);
      AssertTrue(tag + Format('the icon keeps the inset on the text side (%d < %d)',
        [first - r.Left, pad - 1]), first - r.Left >= pad - 1);
      AssertTrue(tag + Format('and on the frame side (%d < %d)', [r.Right - 1 - last, pad - 1]),
        r.Right - 1 - last >= pad - 1);
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TEditButtonTest.TestAnImageButtonGivesItsIconTheFieldsInset96;
begin
  CheckIconInset(96);
end;

procedure TEditButtonTest.TestAnImageButtonGivesItsIconTheFieldsInset168;
begin
  CheckIconInset(168);
end;

procedure TEditButtonTest.TestACaptionButtonIsAsWideAsItsCaption;
var
  w: Integer;
begin
  Build;
  FEd.ButtonCaption := 'Browse';
  w := TEdX(FEd).CaptionWidth('Browse', 96);
  AssertEquals('auto width: the caption and the padding on both sides', w + 12,
    FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left);
  FEd.ButtonCaption := '';
  AssertEquals('the ellipsis keeps the theme''s width', 18,
    FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left);
  FEd.ButtonCaption := 'Browse';
  FEd.ButtonWidth := 30;
  AssertEquals('an explicit ButtonWidth wins', 30, FEd.ButtonRect(96).Right - FEd.ButtonRect(96).Left);
end;

procedure TEditButtonTest.TestAWrongClassImagesReferenceIsRefused;
var
  f: TPicsForm;
  ed: TTyEditButton;
begin
  f := TPicsForm.CreateNew(nil);
  try
    ReadText('object Root: TPicsForm'#10 +
      '  object Ed: TTyEditButton'#10 +
      '    Images = Pics'#10 +
      '    ImageName = ''save'''#10 +
      '  end'#10 +
      '  object Pics: TTyImageCollection'#10 +
      '  end'#10 +
      'end'#10, f);
    ed := f.FindComponent('Ed') as TTyEditButton;
    AssertTrue('a 3.x form naming an image collection: Images stays empty', ed.Images = nil);
    AssertEquals('its ImageName is kept for the list the user adds', 'save', ed.ImageName);
  finally
    f.Free;
  end;
end;

procedure TEditButtonTest.TestTheCursorOverTheButton;
begin
  Build;
  AssertTrue('precondition: the I-beam', FEd.Cursor = crIBeam);
  TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
  AssertTrue('ButtonCursor crDefault: the arrow over the button', FEd.Cursor = crArrow);
  TEdX(FEd).DoMove(TextPoint.X, TextPoint.Y);
  AssertTrue('the I-beam back over the text', FEd.Cursor = crIBeam);
  FEd.ButtonCursor := crHandPoint;
  TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
  AssertTrue('ButtonCursor over the button', FEd.Cursor = crHandPoint);
  TEdX(FEd).DoLeave;
  AssertTrue('leaving puts the I-beam back', FEd.Cursor = crIBeam);
  FEd.ReadOnly := True;
  TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
  AssertTrue('ReadOnly: still not the I-beam, the button is no text', FEd.Cursor = crHandPoint);
end;

procedure TEditButtonTest.TestTheButtonHintIsShownOverTheButtonOnly;
var
  info: THintInfo;
  msg: TLMessage;

  function HintAt(const APt: TPoint): string;
  begin
    info := Default(THintInfo);
    info.HintControl := FEd;
    info.CursorPos := APt;
    info.HintStr := FEd.Hint;
    msg := Default(TLMessage);
    msg.Msg := CM_HINTSHOW;
    msg.LParam := LPARAM(@info);
    FEd.Dispatch(msg);
    Result := info.HintStr;
  end;

begin
  Build;
  FEd.Hint := 'the field';
  FEd.ButtonHint := 'pick a file';
  AssertEquals('over the button: ButtonHint', 'pick a file', HintAt(BtnCenter));
  FEd.ButtonHint := 'Pick|Pick a file to open';
  AssertEquals('Short|Long: the short part, as LCL''s GetShortHint', 'Pick', HintAt(BtnCenter));
  FEd.ButtonHint := 'pick a file';
  AssertEquals('over the text: the control''s own hint', 'the field', HintAt(TextPoint));
  FEd.ButtonHint := '';
  AssertEquals('no ButtonHint: the control''s hint over the button too', 'the field',
    HintAt(BtnCenter));
end;

procedure TEditButtonTest.TestHoverPressedFlatAndDisabledLookDifferent;
var
  db: Boolean;
  r: TRect;
  pt: TPoint;
  c: TBGRAPixel;
  tag: string;
begin
  Build;
  FEd.ButtonCaption := ' ';   // a blank caption: nothing drawn over the probe pixel
  r := FEd.ButtonRect(96);
  pt := Point(r.Left + 3, r.Top + 4);   // inside the frame, clear of the content
  for db := False to True do
  begin
    tag := Format('DoubleBuffered=%s: ', [BoolToStr(db, True)]);
    FEd.Flat := False;
    TEdX(FEd).DoLeave;
    c := PixelAt(pt, db);
    AssertTrue(tag + 'at rest, not flat: TyButton''s face (green) ' + PxStr(c), IsColor(c, 0, 255, 0));
    TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
    c := PixelAt(pt, db);
    AssertTrue(tag + 'hovered: :hover (red) ' + PxStr(c), IsColor(c, 255, 0, 0));
    TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
    c := PixelAt(pt, db);
    AssertTrue(tag + 'pressed: :active (blue) ' + PxStr(c), IsColor(c, 0, 0, 255));
    TEdX(FEd).DoMove(TextPoint.X, TextPoint.Y, [ssLeft]);
    c := PixelAt(pt, db);
    AssertTrue(tag + 'dragged off: up again (green) ' + PxStr(c), IsColor(c, 0, 255, 0));
    TEdX(FEd).DoRelease(TextPoint.X, TextPoint.Y);
    FEd.Flat := True;
    c := PixelAt(pt, db);
    AssertTrue(tag + 'flat at rest: the field''s ground (white) ' + PxStr(c), IsColor(c, 255, 255, 255));
    TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
    c := PixelAt(pt, db);
    AssertTrue(tag + 'flat hovered: red ' + PxStr(c), IsColor(c, 255, 0, 0));
    TEdX(FEd).DoLeave;
    FEd.Flat := False;
    FEd.ReadOnly := True;
    TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
    c := PixelAt(pt, db);
    AssertTrue(tag + 'read-only: :disabled (yellow), and hovering does not light it ' + PxStr(c),
      IsColor(c, 255, 255, 0));
    FEd.ReadOnly := False;
    FEd.Button.Enabled := False;
    c := PixelAt(pt, db);
    AssertTrue(tag + 'Button.Enabled False: :disabled (yellow) ' + PxStr(c), IsColor(c, 255, 255, 0));
    FEd.Button.Enabled := True;
    TEdX(FEd).DoLeave;
    { The fill stays inside the border: the border's pixel at the button's outer edge is the
      border's grey, not the fill. }
    c := PixelAt(Point(r.Right - 1, (r.Top + r.Bottom) div 2), db);
    AssertTrue(tag + 'the border is not painted over ' + PxStr(c), IsColor(c, 128, 128, 128));
  end;
end;

procedure TEditButtonTest.TestTheLeftButtonFillsTheLeftOfTheField;
var
  c: TBGRAPixel;
begin
  Build;
  FEd.ButtonCaption := ' ';
  FEd.Layout := taRightJustify;
  c := PixelAt(Point(3, 4), True);
  AssertTrue('Layout taRightJustify: the button''s face at the left ' + PxStr(c), IsColor(c, 0, 255, 0));
  c := PixelAt(Point(FEd.Width - 4, 4), True);
  AssertTrue('and the field''s ground at the right ' + PxStr(c), IsColor(c, 255, 255, 255));
  c := PixelAt(Point(0, FEd.Height div 2), False);
  AssertTrue('the left border is not painted over ' + PxStr(c), IsColor(c, 128, 128, 128));
end;

{ Not flat, the button is parted from the text by a hairline in the field's border colour --
  in a theme whose button face is the field's own colour it is what makes the button visible.
  Flat, there is none. }
procedure TEditButtonTest.TestFlatDropsTheDivider;
var
  r: TRect;
  c: TBGRAPixel;
  db: Boolean;
begin
  Build;
  FEd.ButtonCaption := ' ';
  r := FEd.ButtonRect(96);
  for db := False to True do
  begin
    c := PixelAt(Point(r.Left, (r.Top + r.Bottom) div 2), db);
    AssertTrue('not flat: the border grey at the button''s inner edge ' + PxStr(c),
      IsColor(c, 128, 128, 128));
    FEd.Flat := True;
    TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
    c := PixelAt(Point(r.Left, (r.Top + r.Bottom) div 2), db);
    AssertTrue('flat, even hovered: no line, the hover fill ' + PxStr(c), IsColor(c, 255, 0, 0));
    TEdX(FEd).DoLeave;
    FEd.Flat := False;
  end;
  FEd.Layout := taRightJustify;
  r := FEd.ButtonRect(96);
  c := PixelAt(Point(r.Right - 1, (r.Top + r.Bottom) div 2), True);
  AssertTrue('on the left, the line is at its right edge ' + PxStr(c), IsColor(c, 128, 128, 128));
end;

{ Classic's field is a render-style well: a 2 px sunken bevel the style never states as a
  border. The button stays inside it. (The spin buttons' hover fill used the same measure.) }
procedure TEditButtonTest.TestA3DWellKeepsItsFrame;
var
  c: TBGRAPixel;
  y: Integer;
begin
  Build('TyEdit { render-style: inset3d; background: #FFFFFF; color: #000000; padding: 4px 6px; }' +
    'TyButton { background: #00FF00; color: #000000; }');
  FEd.ButtonCaption := ' ';
  y := FEd.Height div 2;
  c := PixelAt(Point(FEd.Width - 1, y), True);
  AssertFalse('the outer bevel pixel is not the button''s face ' + PxStr(c), IsColor(c, 0, 255, 0));
  c := PixelAt(Point(FEd.Width - 2, y), True);
  AssertFalse('nor the inner one ' + PxStr(c), IsColor(c, 0, 255, 0));
  c := PixelAt(Point(FEd.Width - 3, y), True);
  AssertTrue('inside the well, the face ' + PxStr(c), IsColor(c, 0, 255, 0));
end;

{ Classic draws TyButton as a raised bevel (bevel3d) that sinks when pressed (inset3d); the
  edit button, not flat, is that skin's button: raised at rest -- light left edge, dark right --
  and sunk while pressed. Flat stays a fill. }
procedure TEditButtonTest.TestA3DSkinButtonIsRaisedAndSinksWhenPressed;
var
  r: TRect;
  y, lx, rx: Integer;
  restL, restR, downL, flatL: TBGRAPixel;
  db: Boolean;
begin
  Build('TyEdit { render-style: inset3d; background: #FFFFFF; color: #000000; padding: 4px 6px; }' +
    'TyButton { render-style: bevel3d; background: #C0C0C0; color: #000000; }' +
    'TyButton:hover { render-style: bevel3d; background: #D0D0D0; color: #000000; }' +
    'TyButton:active { render-style: inset3d; background: #C0C0C0; color: #000000; }');
  FEd.ButtonCaption := ' ';
  r := FEd.ButtonRect(96);
  y := FEd.Height div 2;
  lx := r.Left;              // the button's text-side edge (the field's well starts further out)
  rx := FEd.Width - 3;       // its frame-side edge, just inside the 2 px well
  for db := False to True do
  begin
    TEdX(FEd).DoLeave;
    restL := PixelAt(Point(lx, y), db);
    restR := PixelAt(Point(rx, y), db);
    AssertTrue('at rest the left edge is the bevel''s light ' + PxStr(restL), restL.red > $D8);
    AssertTrue('and the right edge its shadow ' + PxStr(restR), restR.red < $A8);
    TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
    downL := PixelAt(Point(lx, y), db);
    AssertTrue('pressed, the left edge is in shadow: sunk ' + PxStr(downL), downL.red < $A8);
    TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
    FEd.Flat := True;
    TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
    flatL := PixelAt(Point(lx, y), db);
    AssertTrue('flat, hovered: a fill, no bevel ' + PxStr(flatL), Abs(flatL.red - $D0) < 12);
    TEdX(FEd).DoLeave;
    FEd.Flat := False;
  end;
end;

{ The built-in light and dark themes draw a disabled button by fading it (opacity) and say
  nothing else; the button inside the field fades the same. }
procedure TEditButtonTest.TestAnOpacityThemeFadesTheDisabledButton;
var
  c: TBGRAPixel;
  r: TRect;
begin
  Build('TyEdit { background: #FFFFFF; color: #000000; border-color: #808080; ' +
      'border-width: 1px; border-radius: 0px; padding: 4px 6px; }' +
    'TyButton { background: #00FF00; color: #000000; }' +
    'TyButton:disabled { opacity: 0.5; }');
  FEd.ButtonCaption := ' ';
  FEd.ReadOnly := True;
  r := FEd.ButtonRect(96);
  c := PixelAt(Point(r.Left + 3, r.Top + 4), True);
  { Half strength over white: green, the other two channels between the face's 0 and the
    field's 255 (the painter blends in linear light, so not exactly half). }
  AssertTrue('read-only: the face faded toward the field ' + PxStr(c),
    (c.green > 230) and (c.red > 60) and (c.red < 230) and (c.blue > 60) and (c.blue < 230));
end;

{ Review: a button whose click runs a modal dialog loses the mouse capture (ShowModal sends
  LM_CANCELMODE), so the release never comes. The press must not stay held -- drawn pressed,
  and swallowing the next text click's release, which left a drag-select running. }
procedure TEditButtonTest.TestALostCaptureLetsGoOfTheButton;
var
  caretWas: Integer;
begin
  Build;
  FEd.Text := 'some text here';
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  AssertTrue('precondition: pressed', TEdX(FEd).States = [tysActive]);
  FEd.Perform(LM_CANCELMODE, 0, 0);
  AssertTrue('the capture went: not pressed any more', TEdX(FEd).States <> [tysActive]);
  TEdX(FEd).DoRelease(BtnCenter.X, BtnCenter.Y);
  AssertEquals('a release after it is no click', 0, FClicks);
  TEdX(FEd).DoPress(30, FEd.Height div 2);
  TEdX(FEd).DoRelease(30, FEd.Height div 2);
  caretWas := FEd.CaretPos;
  TEdX(FEd).DoMove(90, FEd.Height div 2);
  AssertEquals('the next text click ended: a plain move does not drag the caret', caretWas,
    FEd.CaretPos);
  { the same with the press still held when the next press comes (no cancel-mode at all) }
  TEdX(FEd).DoPress(BtnCenter.X, BtnCenter.Y);
  TEdX(FEd).DoPress(30, FEd.Height div 2);
  TEdX(FEd).DoRelease(30, FEd.Height div 2);
  caretWas := FEd.CaretPos;
  TEdX(FEd).DoMove(90, FEd.Height div 2);
  AssertEquals('a press starts afresh: the stale press is dropped', caretWas, FEd.CaretPos);
end;

procedure TEditButtonTest.TestAModalDropDownDoesNotLeaveTheChevronPressed;
var
  combo: TComboX;
  pt: TPoint;
  caretWas: Integer;
  c: TBGRAPixel;
  bmp: TBitmap;
  px: TBGRABitmap;
begin
  Build;
  combo := TComboX.Create(FForm);
  combo.Controller := FCtl;
  combo.Parent := FForm;
  combo.Font.PixelsPerInch := 96;
  combo.SetBounds(10, 60, 160, 28);
  combo.Text := 'some text here';
  FCancelOnDrop := combo;
  combo.OnDropDown := @DropThenCancel;
  pt := CenterPoint(combo.BtnRect);
  combo.DoPress(pt.X, pt.Y);
  AssertEquals('precondition: dropped on the press', 1, FDrops);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(combo.Width, combo.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, combo.Width, combo.Height);
    combo.DoubleBuffered := True;
    TEdAccess(combo).RenderTo(bmp.Canvas, Rect(0, 0, combo.Width, combo.Height), 96);
    px := TBGRABitmap.Create(bmp);
    try
      c := px.GetPixel(combo.BtnRect.Left + 3, 4);
    finally
      px.Free;
    end;
  finally
    bmp.Free;
  end;
  AssertFalse('the popup took the capture: the chevron is not drawn pressed ' + PxStr(c),
    IsColor(c, 0, 0, 255));
  combo.DoPress(30, combo.Height div 2);
  combo.DoRelease(30, combo.Height div 2);
  caretWas := combo.CaretPos;
  TEdAccess(combo).MouseMove([], 90, combo.Height div 2);
  AssertEquals('the next text click ended normally', caretWas, combo.CaretPos);
end;

{ Review: TControl's own click handling (WMLButtonUp -> Click, WMLButtonDblClk -> DblClick)
  fired the edit's OnClick / OnDblClick for a click on the button. In LCL the button is its own
  control, and the edit's events do not run. }
procedure TEditButtonTest.TestTheButtonFiresNoOnClickOrOnDblClick;
var
  b, t: LPARAM;
begin
  Build;
  FEd.OnClick := @CountOnClick;
  FEd.OnDblClick := @CountOnDblClick;
  b := MakeLParam(BtnCenter.X, BtnCenter.Y);
  t := MakeLParam(30, FEd.Height div 2);
  FEd.Perform(LM_LBUTTONDOWN, MK_LBUTTON, b);
  FEd.Perform(LM_LBUTTONUP, 0, b);
  AssertEquals('precondition: the button clicked', 1, FClicks);
  AssertEquals('the edit''s OnClick did not run', 0, FOnClicks);
  FEd.Perform(LM_LBUTTONDBLCLK, MK_LBUTTON, b);
  FEd.Perform(LM_LBUTTONUP, 0, b);
  AssertEquals('nor OnDblClick for a double click on the button', 0, FOnDblClicks);
  FEd.Perform(LM_LBUTTONDOWN, MK_LBUTTON, t);
  FEd.Perform(LM_LBUTTONUP, 0, t);
  AssertEquals('control: a click on the text is the edit''s', 1, FOnClicks);
  FEd.Perform(LM_LBUTTONDBLCLK, MK_LBUTTON, t);
  FEd.Perform(LM_LBUTTONUP, 0, t);
  AssertEquals('and so is a double click there', 1, FOnDblClicks);
end;

{ Review: a caption or an image changes the auto width, and so the text area; the scroll of a
  focused field has to follow, or the caret ends up under the button. }
procedure TEditButtonTest.TestAWidthChangeKeepsTheCaretInView;
var
  other: TTyEdit;
begin
  Build;
  other := TTyEdit.Create(FForm);
  other.Parent := FForm;
  other.SetBounds(10, 60, 100, 28);
  FForm.Show;
  FEd.Text := StringOfChar('m', 60);
  FEd.SetFocus;
  Forms.Application.ProcessMessages;
  FEd.SelStart := 60;
  AssertTrue('precondition: in view', CaretInTextArea);
  FEd.ButtonCaption := 'A wide caption here';
  AssertTrue('a caption made the button wider: the caret is still in view', CaretInTextArea);
  FEd.ButtonCaption := '';
  FEd.Images := SquareList(FForm, ['open'], BGRA(255, 0, 255));
  FEd.ImageName := 'open';
  AssertTrue('so does an image', CaretInTextArea);
end;

{ Review: LCL-GTK2 focuses the control before the press reaches it, so with
  ButtonOnlyWhenFocused the button appeared under a press that was meant for the text of an
  unfocused field, and opened the dialog. A press that brought the button in is a text press. }
procedure TEditButtonTest.TestAPressThatBroughtTheFocusIsATextPress;
var
  pt: TPoint;
begin
  Build;
  FEd.Text := 'some text here';
  FEd.SelStart := 0;
  FEd.ButtonOnlyWhenFocused := True;
  TEdX(FEd).FLeftDown := True;     // the GTK2 order: the focus comes with the button held
  TEdX(FEd).DoEnterNow;
  TEdX(FEd).FLeftDown := False;
  pt := BtnCenter;                 // the button is there now
  TEdX(FEd).DoPress(pt.X, pt.Y);
  TEdX(FEd).DoRelease(pt.X, pt.Y);
  AssertEquals('the press that brought the button in did not click it', 0, FClicks);
  AssertTrue('it placed the caret instead', FEd.CaretPos > 0);
  TEdX(FEd).DoPress(pt.X, pt.Y);
  TEdX(FEd).DoRelease(pt.X, pt.Y);
  AssertEquals('the next press is the button''s', 1, FClicks);
  { a button that was there all along is the button's even on that first press }
  TEdX(FEd).DoExitNow;
  FEd.ButtonOnlyWhenFocused := False;
  TEdX(FEd).FLeftDown := True;
  TEdX(FEd).DoEnterNow;
  TEdX(FEd).FLeftDown := False;
  TEdX(FEd).DoPress(pt.X, pt.Y);
  TEdX(FEd).DoRelease(pt.X, pt.Y);
  AssertEquals('an always-shown button clicks on the press that focused the field', 2, FClicks);
end;

{ Review: LCL 3.0 does not ask for a hint again while the pointer stays on the same control, so
  crossing between the text and the button must cancel the hint showing, or the other one never
  comes. Only when the two differ. }
procedure TEditButtonTest.TestCrossingBetweenTextAndButtonCancelsTheHint;
begin
  Build;
  FEd.Hint := 'the field';
  FEd.ButtonHint := 'Pick|Pick a file';
  TEdX(FEd).DoMove(TextPoint.X, TextPoint.Y);
  TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
  AssertEquals('onto the button: the shown hint is cancelled', 1, TEdX(FEd).FHintZones);
  TEdX(FEd).DoMove(BtnCenter.X + 1, BtnCenter.Y);
  AssertEquals('moving about on it: not again', 1, TEdX(FEd).FHintZones);
  TEdX(FEd).DoMove(TextPoint.X, TextPoint.Y);
  AssertEquals('back onto the text: cancelled again', 2, TEdX(FEd).FHintZones);
  FEd.ButtonHint := 'the field';
  TEdX(FEd).DoMove(BtnCenter.X, BtnCenter.Y);
  TEdX(FEd).DoMove(TextPoint.X, TextPoint.Y);
  AssertEquals('the same hint on both: nothing to cancel', 2, TEdX(FEd).FHintZones);
end;

{ Review: with DirectInput False LCL's inner edit is read-only, and a read-only edit fires no
  OnEditingDone. }
procedure TEditButtonTest.TestDirectInputOffFiresNoEditingDone;
begin
  Build;
  FEd.OnEditingDone := @CountDone;
  FEd.EditingDone;
  AssertEquals('precondition: it fires with input on', 1, FDone);
  FEd.DirectInput := False;
  FEd.EditingDone;
  AssertEquals('DirectInput False: not', 1, FDone);
end;

{ Review: TTyCustomComboEdit's constructor turns Flat on while Flat is declared default False, so
  a descendant that publishes it would not write a combo edit's Flat = False. }
procedure TEditButtonTest.TestTheComboEditsFlatDefaultIsItsConstructors;
var
  c: TComboFlatPub;
  pi: PPropInfo;
begin
  c := TComboFlatPub.Create(nil);
  try
    pi := GetPropInfo(c, 'Flat');
    AssertNotNull('published here', pi);
    AssertEquals('the constructor''s value', Ord(True), GetOrdProp(c, pi));
    AssertEquals('is the declared default', pi^.Default, GetOrdProp(c, pi));
  finally
    c.Free;
  end;
end;

{ The right-hand twin of TestTheTextScrollsShortOfTheButtonOnEitherSide. }
procedure TEditButtonTest.TestTheTextScrollsShortOfARightButton;
var
  tw: Integer;
begin
  Build;
  FEd.Text := StringOfChar('m', 60);
  FEd.SelStart := 60;
  AssertTrue('precondition: scrolled', FEd.ScrollX > 0);
  AssertTrue('the caret at the end stays left of the button', CaretInTextArea);
  FEd.SelStart := 0;
  AssertEquals('back at the start the text is unscrolled', 0, FEd.ScrollX);
  AssertEquals('at the text start', TEdX(FEd).TextStart(96), FEd.CaretDrawX(96));
  FEd.Text := 'ab';
  FEd.Alignment := taCenter;
  tw := FEd.CaretPixelXAt(2, 96) - FEd.CaretPixelXAt(0, 96);
  AssertEquals('centred in the view left of the button',
    ((FEd.Width - TEdX(FEd).PadRight - TEdX(FEd).RightRes(96) - TEdX(FEd).TextStart(96)) - tw) div 2,
    TEdX(FEd).AlignOff(96));
end;

{ Review: the host's destructor unlinked its image reference, freed its own components (an image
  list it owns among them) and then freed the reference -- which unlinked again, from the freed
  list. The glyph buttons share the reference, so both are run. }
procedure TEditButtonTest.TestAHostThatOwnsItsImageListFreesCleanly;
var
  eb: TTyEditButton;
  gb: TTyGlyphButton;
begin
  BeginPoison;
  try
    eb := TTyEditButton.Create(nil);
    eb.Images := TTyVirtualImageList.Create(eb);
    eb.Free;
    gb := TTyGlyphButton.Create(nil);
    gb.Images := TTyVirtualImageList.Create(gb);
    gb.Free;
  finally
    EndPoison;
  end;
  AssertTrue('freed without touching the freed list', True);
end;

{ The contract the destructor relies on, asked directly: the second unlink runs after the host
  has freed its own components, and only a reference already let go of cannot reach the freed
  list. (Above, that late read of LCL's non-virtual UnRegisterChanges is a silent read of freed
  memory, which no poison turns into a crash -- hence this.) }
procedure TEditButtonTest.TestUnlinkLetsGoOfTheList;
var
  host: TComponent;
  list: TTyVirtualImageList;
  ref: TTyImageRef;
begin
  host := TComponent.Create(nil);
  list := TTyVirtualImageList.Create(nil);
  ref := TTyImageRef.Create(host, nil);
  try
    ref.Images := list;
    AssertTrue('precondition: linked', ref.Images = list);
    ref.Unlink;
    AssertTrue('unlinked: the list is let go of', ref.Images = nil);
  finally
    ref.Free;
    list.Free;
    host.Free;
  end;
end;

{ Review: a form converted from LCL did not load. This is what LCL 3.0 / 4.4 write for a fresh
  TEditButton, TFileNameEdit and TDirectoryEdit -- NumGlyphs has no default, so it is in every
  form -- and for one with a glyph and an image width, read with only the class names changed.
  What LCL streams that this library has no use for is read past. }
procedure TEditButtonTest.TestAFormConvertedFromLclLoads;
const
  cLcl =
    'object Form1: TPicsForm'#10 +
    '  Left = 0'#10 + '  Height = 240'#10 + '  Top = 0'#10 + '  Width = 320'#10 +
    '  Caption = ''Form1'''#10 +
    '  object EditButton1: TTyEditButton'#10 +
    '    Left = 0'#10 + '    Height = 23'#10 + '    Top = 0'#10 + '    Width = 103'#10 +
    '    ButtonWidth = 23'#10 + '    MaxLength = 0'#10 + '    NumGlyphs = 1'#10 +
    '    PasswordChar = #0'#10 + '    TabOrder = 0'#10 + '    Text = ''EditButton1'''#10 +
    '  end'#10 +
    '  object FileNameEdit1: TTyFileNameEdit'#10 +
    '    Left = 0'#10 + '    Height = 23'#10 + '    Top = 0'#10 + '    Width = 103'#10 +
    '    FileName = ''FileNameEdit1'''#10 + '    FilterIndex = 0'#10 +
    '    HideDirectories = False'#10 + '    ButtonWidth = 23'#10 + '    NumGlyphs = 1'#10 +
    '    MaxLength = 0'#10 + '    TabOrder = 1'#10 + '    Text = ''FileNameEdit1'''#10 +
    '  end'#10 +
    '  object DirectoryEdit1: TTyDirectoryEdit'#10 +
    '    Left = 0'#10 + '    Height = 23'#10 + '    Top = 0'#10 + '    Width = 103'#10 +
    '    Directory = ''DirectoryEdit1'''#10 + '    ShowHidden = False'#10 +
    '    ButtonWidth = 23'#10 + '    NumGlyphs = 1'#10 + '    MaxLength = 0'#10 +
    '    TabOrder = 2'#10 + '    Text = ''DirectoryEdit1'''#10 +
    '  end'#10 +
    '  object EditButton2: TTyEditButton'#10 +
    '    Left = 0'#10 + '    Height = 23'#10 + '    Top = 0'#10 + '    Width = 103'#10 +
    '    ButtonWidth = 23'#10 +
    '    Glyph.Data = {'#10 +
    '      F6000000424DF600000000000000360000002800000008000000080000000100'#10 +
    '      180000000000C0000000640000006400000000000000000000000000FF0000FF'#10 +
    '      0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000'#10 +
    '      FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF00'#10 +
    '      00FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF'#10 +
    '      0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000'#10 +
    '      FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF00'#10 +
    '      00FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF0000FF'#10 +
    '    }'#10 +
    '    ImageWidth = 16'#10 + '    MaxLength = 0'#10 + '    NumGlyphs = 1'#10 +
    '    PasswordChar = #0'#10 + '    TabOrder = 3'#10 + '    Text = ''EditButton2'''#10 +
    '  end'#10 +
    'end'#10;
var
  f: TPicsForm;
  eb: TTyEditButton;
  fe: TTyFileNameEdit;
  de: TTyDirectoryEdit;
begin
  f := TPicsForm.CreateNew(nil);
  try
    ReadText(cLcl, f);
    eb := f.FindComponent('EditButton1') as TTyEditButton;
    AssertEquals('TEditButton: ButtonWidth read', 23, eb.ButtonWidth);
    AssertEquals('and Text', 'EditButton1', eb.Text);
    AssertEquals('PasswordChar #0 is no masking', '', eb.PasswordChar);
    fe := f.FindComponent('FileNameEdit1') as TTyFileNameEdit;
    AssertEquals('TFileNameEdit: FileName read', 'FileNameEdit1', fe.FileName);
    de := f.FindComponent('DirectoryEdit1') as TTyDirectoryEdit;
    AssertEquals('TDirectoryEdit: Directory read', 'DirectoryEdit1', de.Directory);
    eb := f.FindComponent('EditButton2') as TTyEditButton;
    AssertEquals('a glyph and an image width read past, the rest kept', 'EditButton2', eb.Text);
  finally
    f.Free;
  end;
end;

{ What TTyComboEdit and TTySpinEdit do with their trailing widget right to left: nothing -- the
  edit family is not mirrored, so the widget stays where it is. The edit button does the same;
  Layout alone says where its button goes. }
procedure TEditButtonTest.TestRightToLeftKeepsTheButtonWhereLayoutPutsIt;
var
  ltr: TRect;
  combo: TComboX;
begin
  Build;
  combo := TComboX.Create(FForm);
  combo.Parent := FForm;
  combo.SetBounds(10, 60, 160, 28);
  ltr := FEd.ButtonRect(96);
  FForm.BiDiMode := bdRightToLeft;
  FEd.BiDiMode := bdRightToLeft;
  combo.BiDiMode := bdRightToLeft;
  AssertTrue('right to left, the edit button''s button stays at the right',
    EqualRect(ltr, FEd.ButtonRect(96)));
  AssertEquals('as the combo edit''s chevron does', combo.Width, combo.BtnRect.Right);
  FEd.Layout := taRightJustify;
  AssertEquals('Layout still moves it', 0, FEd.ButtonRect(96).Left);
end;

procedure TEditButtonTest.TestTheComboEditChevronFiresOnDropDownThroughTheBase;
var
  combo: TComboX;
  pt: TPoint;
begin
  Build;
  combo := TComboX.Create(FForm);
  combo.Parent := FForm;
  combo.Font.PixelsPerInch := 96;
  combo.SetBounds(10, 60, 160, 28);
  combo.OnDropDown := @CountDrop;
  AssertTrue('a combo edit is an edit button', TObject(combo) is TTyCustomEditButton);
  AssertEquals('its button is the drop zone''s width',
    MulDiv(TyDropZoneWidth(combo.Controller), 96, 96), combo.BtnRect.Right - combo.BtnRect.Left);
  pt := CenterPoint(combo.BtnRect);
  combo.DoPress(pt.X, pt.Y);
  AssertEquals('it drops on the press, as before', 1, FDrops);
  combo.DoRelease(pt.X, pt.Y);
  AssertEquals('and the release does not drop it again', 1, FDrops);
  combo.ClickButton;
  AssertEquals('ClickButton drops it', 2, FDrops);
  combo.ReadOnly := True;
  combo.DoPress(pt.X, pt.Y);
  AssertEquals('read-only, it does not (#159)', 2, FDrops);
end;

initialization
  RegisterClasses([TPicsForm, TTyEditButton, TTyImageCollection, TTyFileNameEdit, TTyDirectoryEdit]);
  RegisterTest(TEditButtonTest);
end.
