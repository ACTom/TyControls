unit test.tylabel.ellipsis;
{$mode objfpc}{$H+}
{ #423: TTyLabel's EllipsisPosition and ShowAccelChar. The fitting itself (TyFitEllipsis) is
  pure and is checked with a measure that gives every codepoint 10 px, so the expected strings
  can be worked out by hand; the label's use of it is checked through the painter's text log
  (what DrawText was handed) and through pixels. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, StdCtrls, LMessages, fpcunit, testregistry,
  LazUTF8, BGRABitmap, BGRABitmapTypes,
  tyControls.Painter, tyControls.TyLabel, tyControls.Accel, tyControls.DB.Edits;
type
  TLabelEllipsisFitTest = class(TTestCase)
  private
    function TenPx(const AText: string): Integer;
  published
    procedure TestTextThatFitsComesBackUnchanged;
    procedure TestForcedEndsInTheMarkEvenWhenItFits;
    procedure TestEndCutsAtACharacter;
    procedure TestWordCutsAtASpace;
    procedure TestWordCutsBetweenCJKCharacters;
    procedure TestWordFallsBackToACharacterCut;
    procedure TestPathKeepsTheLastSegment;
    procedure TestPathTooNarrowKeepsTheEndOfTheName;
    procedure TestNoPathLosesTheMiddle;
    procedure TestForcedPathCutsTheEnd;
    procedure TestALoneCodepointIsNotReplaced;
    procedure TestNoneLeavesTheTextAlone;
  end;

  TLabelEllipsisRenderTest = class(TTestCase)
  private
    FLog: TStringList;
    function Render(L: TTyLabel; AW, AH: Integer): TBGRABitmap;
    function NewLabel(const ACaption: string): TTyLabel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultIsNone;
    procedure TestEndEllipsisChangesOnlyTextThatDoesNotFit;
    procedure TestWordEllipsisDrawsTheFittedText;
    procedure TestPathEllipsisDrawsTheFittedText;
    procedure TestAWrappedBlockEndsTheLastShownLineWithTheMark;
    procedure TestAuthoredLinesAreFittedEachOnItsOwn;
  end;

  TLabelShowAccelCharTest = class(TTestCase)
  private
    FLog: TStringList;
    FForm: TForm;
    function AltKey(AChar: Char): Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultIsOn;
    procedure TestOffDrawsTheAmpersand;
    procedure TestOffMeasuresTheAmpersand;
    procedure TestTurningItOffRefitsAutoSize;
    procedure TestOffAnswersNoAltKey;
    { A data label shows its field's text as it is: off by default (VCL's TDBText), and so
      not written to a form unless turned on. }
    procedure TestTheDataTextShowsTheAmpersandByDefault;
    procedure TestTheDataTextStoresOnlyTurningItOn;
  end;

implementation

type
  TLabelAccess = class(TTyLabel)
  public
    procedure DoRender(ACanvas: TCanvas; const ARect: TRect);
    procedure Preferred(out W, H: Integer);
  end;
  TFormKeys = class(TForm);
  TDBTextAccess = class(TTyDBText)
  public
    procedure DoRender(ACanvas: TCanvas; const ARect: TRect);
  end;

  { A focus target that needs no window: CanFocus says yes and SetFocus is recorded. }
  TFocusRecorder = class(TEdit)
  public
    Got: Boolean;
    function CanFocus: Boolean; override;
    procedure SetFocus; override;
  end;

procedure TLabelAccess.DoRender(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

procedure TDBTextAccess.DoRender(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

procedure TLabelAccess.Preferred(out W, H: Integer);
begin
  W := 0;
  H := 0;
  CalculatePreferredSize(W, H, True);
end;

function TFocusRecorder.CanFocus: Boolean;
begin
  Result := True;
end;

procedure TFocusRecorder.SetFocus;
begin
  Got := True;
end;

{ ---- TLabelEllipsisFitTest ---- }

function TLabelEllipsisFitTest.TenPx(const AText: string): Integer;
begin
  Result := 10 * UTF8Length(AText);
end;

procedure TLabelEllipsisFitTest.TestTextThatFitsComesBackUnchanged;
begin
  AssertEquals('end', 'abc', TyFitEllipsis('abc', 30, tepEndEllipsis, False, @TenPx));
  AssertEquals('word', 'abc', TyFitEllipsis('abc', 30, tepWordEllipsis, False, @TenPx));
  AssertEquals('path', 'abc', TyFitEllipsis('abc', 30, tepPathEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestForcedEndsInTheMarkEvenWhenItFits;
begin
  AssertEquals('room for the mark', 'abc...', TyFitEllipsis('abc', 100, tepEndEllipsis, True, @TenPx));
  AssertEquals('no room: the text gives way', 'a...', TyFitEllipsis('abc', 45, tepEndEllipsis, True, @TenPx));
  AssertEquals('word: trailing space dropped', 'one...',
    TyFitEllipsis('one ', 100, tepWordEllipsis, True, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestEndCutsAtACharacter;
begin
  { 65 px: six codepoints -- three of text and the mark. }
  AssertEquals('abc...', TyFitEllipsis('abcdefghij', 65, tepEndEllipsis, False, @TenPx));
  { 125 px: 'one two t' (9) + '...' = 120. }
  AssertEquals('one two t...', TyFitEllipsis('one two three', 125, tepEndEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestWordCutsAtASpace;
begin
  AssertEquals('one two...', TyFitEllipsis('one two three', 125, tepWordEllipsis, False, @TenPx));
  AssertEquals('one...', TyFitEllipsis('one two three', 95, tepWordEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestWordCutsBetweenCJKCharacters;
begin
  { 'hello 世' (7) + '...' = 100: the break between two CJK characters is a word boundary --
    with spaces only, the cut would fall back to 'hello...'. }
  AssertEquals('hello 世...', TyFitEllipsis('hello 世界和平啊', 100, tepWordEllipsis, False, @TenPx));
  { All CJK, no spaces at all: still cut between characters, never inside one. }
  AssertEquals('这是...', TyFitEllipsis('这是一个很长的标题', 55, tepWordEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestWordFallsBackToACharacterCut;
begin
  AssertEquals('incomp...', TyFitEllipsis('incomprehensible words', 90, tepWordEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestPathKeepsTheLastSegment;
begin
  { head 'C:\Program Files\App' (20), tail '\file.txt' (9): 200 px leaves 8 of the head. }
  AssertEquals('C:\Progr...\file.txt',
    TyFitEllipsis('C:\Program Files\App\file.txt', 200, tepPathEllipsis, False, @TenPx));
  AssertEquals('forward slashes too', '/usr/lo.../bin',
    TyFitEllipsis('/usr/local/sbin/bin', 140, tepPathEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestPathTooNarrowKeepsTheEndOfTheName;
begin
  AssertEquals('...ile.txt',
    TyFitEllipsis('C:\Program Files\App\file.txt', 100, tepPathEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestNoPathLosesTheMiddle;
begin
  { 80 px: five codepoints and the mark, the head getting the odd one. }
  AssertEquals('abc...ij', TyFitEllipsis('abcdefghij', 80, tepPathEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestForcedPathCutsTheEnd;
begin
  AssertEquals('a\b...', TyFitEllipsis('a\b', 100, tepPathEllipsis, True, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestALoneCodepointIsNotReplaced;
begin
  AssertEquals('W', TyFitEllipsis('W', 5, tepEndEllipsis, False, @TenPx));
  AssertEquals('W', TyFitEllipsis('W', 5, tepPathEllipsis, False, @TenPx));
end;

procedure TLabelEllipsisFitTest.TestNoneLeavesTheTextAlone;
begin
  AssertEquals('abcdefghij', TyFitEllipsis('abcdefghij', 30, tepNone, True, @TenPx));
end;

{ ---- TLabelEllipsisRenderTest ---- }

procedure TLabelEllipsisRenderTest.SetUp;
begin
  FLog := TStringList.Create;
end;

procedure TLabelEllipsisRenderTest.TearDown;
begin
  TyPainterTextLogForTest(nil);
  FLog.Free;
end;

function TLabelEllipsisRenderTest.NewLabel(const ACaption: string): TTyLabel;
begin
  Result := TLabelAccess.Create(nil);
  Result.Font.PixelsPerInch := 96;
  Result.Caption := ACaption;
end;

function TLabelEllipsisRenderTest.Render(L: TTyLabel; AW, AH: Integer): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AW, AH);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, AW, AH);
    FLog.Clear;
    TyPainterTextLogForTest(FLog);
    try
      TLabelAccess(L).DoRender(bmp.Canvas, Rect(0, 0, AW, AH));
    finally
      TyPainterTextLogForTest(nil);
    end;
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function DrawnText(ALog: TStrings; AIndex: Integer): string;
var
  p: Integer;
begin
  Result := ALog[AIndex];
  p := Pos(#9, Result);
  if p > 0 then Result := Copy(Result, 1, p - 1);
end;

function SameBitmaps(A, B: TBGRABitmap): Boolean;
var
  x, y: Integer;
begin
  Result := (A.Width = B.Width) and (A.Height = B.Height);
  if not Result then Exit;
  for y := 0 to A.Height - 1 do
    for x := 0 to A.Width - 1 do
      if A.GetPixel(x, y) <> B.GetPixel(x, y) then Exit(False);
end;

procedure TLabelEllipsisRenderTest.TestDefaultIsNone;
var
  L: TTyLabel;
begin
  L := TTyLabel.Create(nil);
  try
    AssertTrue('tepNone by default', L.EllipsisPosition = tepNone);
  finally
    L.Free;
  end;
end;

procedure TLabelEllipsisRenderTest.TestEndEllipsisChangesOnlyTextThatDoesNotFit;
var
  L: TTyLabel;
  a, b: TBGRABitmap;
begin
  L := NewLabel('This caption is far too long to fit');
  try
    a := Render(L, 120, 22);
    L.EllipsisPosition := tepEndEllipsis;
    b := Render(L, 120, 22);
    try
      AssertFalse('a caption that does not fit is drawn differently (cut, with the mark)',
        SameBitmaps(a, b));
    finally
      a.Free;
      b.Free;
    end;
    L.Caption := 'Short';
    L.EllipsisPosition := tepNone;
    a := Render(L, 120, 22);
    L.EllipsisPosition := tepEndEllipsis;
    b := Render(L, 120, 22);
    try
      AssertTrue('a caption that fits is drawn exactly as without the option', SameBitmaps(a, b));
    finally
      a.Free;
      b.Free;
    end;
  finally
    L.Free;
  end;
end;

procedure TLabelEllipsisRenderTest.TestWordEllipsisDrawsTheFittedText;
var
  L: TTyLabel;
  s: string;
begin
  L := NewLabel('alpha beta gamma delta epsilon');
  try
    L.EllipsisPosition := tepWordEllipsis;
    Render(L, 110, 22).Free;
    AssertEquals('one DrawText', 1, FLog.Count);
    s := DrawnText(FLog, 0);
    AssertTrue('ends in the mark: ' + s, Copy(s, Length(s) - 2, 3) = '...');
    AssertTrue('a word prefix of the caption: ' + s,
      Pos(Copy(s, 1, Length(s) - 3) + ' ', 'alpha beta gamma delta epsilon') = 1);
  finally
    L.Free;
  end;
end;

procedure TLabelEllipsisRenderTest.TestPathEllipsisDrawsTheFittedText;
var
  L: TTyLabel;
  s: string;
begin
  L := NewLabel('C:\Program Files\Some Application\data\settings.ini');
  try
    L.EllipsisPosition := tepPathEllipsis;
    Render(L, 170, 22).Free;
    s := DrawnText(FLog, 0);
    AssertTrue('the file name stays: ' + s, Pos('...\settings.ini', s) > 0);
    AssertTrue('and the start: ' + s, Pos('C:\', s) = 1);
  finally
    L.Free;
  end;
end;

procedure TLabelEllipsisRenderTest.TestAWrappedBlockEndsTheLastShownLineWithTheMark;
var
  L: TTyLabel;
  s: string;
  i: Integer;
begin
  L := NewLabel('one two three four five six seven eight nine ten eleven twelve');
  try
    L.WordWrap := True;
    L.EllipsisPosition := tepEndEllipsis;
    { Room for two lines of a ~16 px line box, not three. }
    Render(L, 70, 36).Free;
    AssertTrue('more than one line drawn', FLog.Count >= 2);
    AssertTrue('fewer lines than the whole text needs', FLog.Count < 6);
    s := DrawnText(FLog, FLog.Count - 1);
    AssertTrue('the last line shown ends in the mark: ' + s, Copy(s, Length(s) - 2, 3) = '...');
    for i := 0 to FLog.Count - 2 do
      AssertTrue('the lines above it are whole: ' + DrawnText(FLog, i),
        Pos('...', DrawnText(FLog, i)) = 0);
  finally
    L.Free;
  end;
end;

procedure TLabelEllipsisRenderTest.TestAuthoredLinesAreFittedEachOnItsOwn;
var
  L: TTyLabel;
begin
  L := NewLabel('short' + LineEnding + 'a second line that is much too long');
  try
    L.EllipsisPosition := tepEndEllipsis;
    Render(L, 90, 60).Free;
    AssertEquals('two lines', 2, FLog.Count);
    AssertEquals('the first fits and is whole', 'short', DrawnText(FLog, 0));
    AssertTrue('the second is cut: ' + DrawnText(FLog, 1),
      Copy(DrawnText(FLog, 1), Length(DrawnText(FLog, 1)) - 2, 3) = '...');
  finally
    L.Free;
  end;
end;

{ ---- TLabelShowAccelCharTest ---- }

procedure TLabelShowAccelCharTest.SetUp;
begin
  { The runner has initialised the widgetset (tests/tytests.lpr), so a form can be made. }
  FLog := TStringList.Create;
  FForm := nil;
end;

procedure TLabelShowAccelCharTest.TearDown;
begin
  TyPainterTextLogForTest(nil);
  FreeAndNil(FForm);
  FLog.Free;
end;

function TLabelShowAccelCharTest.AltKey(AChar: Char): Boolean;
var
  m: TLMKey;
begin
  FillChar(m, SizeOf(m), 0);
  m.Msg := LM_SYSCHAR;
  m.CharCode := Ord(UpCase(AChar));
  m.KeyData := $20000000;   // Alt held
  Result := TFormKeys(FForm).DialogChar(m);
end;

procedure TLabelShowAccelCharTest.TestDefaultIsOn;
var
  L: TLabelAccess;
  bmp: TBitmap;
begin
  L := TLabelAccess.Create(nil);
  bmp := TBitmap.Create;
  try
    AssertTrue('on by default', L.ShowAccelChar);
    L.Caption := 'AT&T';
    bmp.SetSize(100, 20);
    TyPainterTextLogForTest(FLog);
    L.DoRender(bmp.Canvas, Rect(0, 0, 100, 20));
    TyPainterTextLogForTest(nil);
    AssertEquals('the marker is not drawn', 'ATT', DrawnText(FLog, 0));
  finally
    bmp.Free;
    L.Free;
  end;
end;

procedure TLabelShowAccelCharTest.TestOffDrawsTheAmpersand;
var
  L: TLabelAccess;
  bmp: TBitmap;
begin
  L := TLabelAccess.Create(nil);
  bmp := TBitmap.Create;
  try
    L.Caption := 'AT&T';
    L.ShowAccelChar := False;
    bmp.SetSize(100, 20);
    TyPainterTextLogForTest(FLog);
    L.DoRender(bmp.Canvas, Rect(0, 0, 100, 20));
    TyPainterTextLogForTest(nil);
    AssertEquals('every character is drawn', 'AT&T', DrawnText(FLog, 0));
    { The wrapping path reads the same setting. }
    L.WordWrap := True;
    FLog.Clear;
    TyPainterTextLogForTest(FLog);
    L.DoRender(bmp.Canvas, Rect(0, 0, 100, 20));
    TyPainterTextLogForTest(nil);
    AssertEquals('wrapped too', 'AT&T', DrawnText(FLog, 0));
  finally
    bmp.Free;
    L.Free;
  end;
end;

procedure TLabelShowAccelCharTest.TestOffMeasuresTheAmpersand;
var
  L: TLabelAccess;
  wOn, wOff, h: Integer;
begin
  L := TLabelAccess.Create(nil);
  try
    L.Font.PixelsPerInch := 96;
    L.Caption := 'Save && Close & Exit';
    L.Preferred(wOn, h);
    L.ShowAccelChar := False;
    L.Preferred(wOff, h);
    AssertTrue(Format('the drawn ampersands are measured (%d > %d)', [wOff, wOn]), wOff > wOn);
  finally
    L.Free;
  end;
end;

procedure TLabelShowAccelCharTest.TestTurningItOffRefitsAutoSize;
var
  L: TTyLabel;
  w0, h0, w1, h1: Integer;
begin
  L := TTyLabel.Create(nil);
  try
    L.Font.PixelsPerInch := 96;
    L.AutoSize := True;
    L.Caption := 'A && B && C && D & E';
    w0 := 0; h0 := 0;
    L.GetPreferredSize(w0, h0);   // primes the cached size AutoSize uses
    L.ShowAccelChar := False;
    w1 := 0; h1 := 0;
    L.GetPreferredSize(w1, h1);
    AssertTrue(Format('the cached size is measured again (%d > %d)', [w1, w0]), w1 > w0);
  finally
    L.Free;
  end;
end;

procedure TLabelShowAccelCharTest.TestOffAnswersNoAltKey;
var
  e: TFocusRecorder;
  L: TTyLabel;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 300, 200);
  e := TFocusRecorder.Create(FForm);
  e.Parent := FForm;
  L := TTyLabel.Create(FForm);
  L.Parent := FForm;
  L.Caption := 'AT&T';
  L.FocusControl := e;
  L.ShowAccelChar := False;
  AssertFalse('no accelerator: Alt+T is not the label''s', AltKey('T'));
  AssertFalse('and the control is not focused', e.Got);
  L.ShowAccelChar := True;
  AssertTrue('with it on, Alt+T is', AltKey('T'));
  AssertTrue('and focuses the control', e.Got);
end;

procedure TLabelShowAccelCharTest.TestTheDataTextShowsTheAmpersandByDefault;
var
  L: TDBTextAccess;
  bmp: TBitmap;
begin
  L := TDBTextAccess.Create(nil);
  bmp := TBitmap.Create;
  try
    AssertFalse('off by default for a data label', L.ShowAccelChar);
    L.Caption := 'AT&T';   // what DataChange puts there from the field
    bmp.SetSize(100, 20);
    TyPainterTextLogForTest(FLog);
    L.DoRender(bmp.Canvas, Rect(0, 0, 100, 20));
    TyPainterTextLogForTest(nil);
    AssertEquals('the field''s text, ampersand and all', 'AT&T', DrawnText(FLog, 0));
  finally
    bmp.Free;
    L.Free;
  end;
end;

function StreamOf(AComponent: TComponent): string;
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

procedure TLabelShowAccelCharTest.TestTheDataTextStoresOnlyTurningItOn;
var
  L: TTyDBText;
  lbl: TTyLabel;
begin
  L := TTyDBText.Create(nil);
  lbl := TTyLabel.Create(nil);
  try
    AssertEquals('off is the default: not written', 0, Pos('ShowAccelChar', StreamOf(L)));
    L.ShowAccelChar := True;
    AssertTrue('on is written', Pos('ShowAccelChar = True', StreamOf(L)) > 0);
    AssertEquals('a plain label keeps its own default (on, not written)', 0,
      Pos('ShowAccelChar', StreamOf(lbl)));
  finally
    lbl.Free;
    L.Free;
  end;
end;

initialization
  RegisterTest(TLabelEllipsisFitTest);
  RegisterTest(TLabelEllipsisRenderTest);
  RegisterTest(TLabelShowAccelCharTest);
end.
