unit test.richedit.api;

{ TTyRichEdit's format API: the Delphi-style façade (SelAttributes, DefAttributes,
  Paragraph, PlainText) and the RichMemo-style one (SetTextAttributes .. SaveRichText), both
  thin layers over the engine's commands; the pending typing format; Modified with its saved
  point; the user's actions against the document API; the events.

  Headless, on the edit suite's probe (TEditProbe: the test device, the clipboard double, the
  counters). No window, no clipboard, no input method, no message loop. Every bound is a
  count, never a time. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, TypInfo, fpcunit, testregistry, Controls, Graphics, LCLType,
  Forms, BGRABitmap, BGRABitmapTypes, BGRAWritePNG,
  tyControls.Controller, tyControls.BuiltinThemes, tyControls.Painter, tyControls.StrConsts,
  tyControls.RichEdit.Text, tyControls.RichEdit.Model, tyControls.RichEdit.Commands,
  tyControls.RichEdit.Layout, tyControls.RichEdit.RtfRead, tyControls.RichEdit.Attrs,
  tyControls.RichEdit,
  test.richedit.control, test.richedit.edit;

type
  TTyRichEditApiTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FRich: TEditProbe;
    FChanges, FSelChanges, FModChanges: Integer;
    FPaintScale: Integer;
    FTemp: string;
    // what a save's progress handler did (TestTheTwoKindsWhileSaving)
    FSaveCalls, FSaveRaised, FSaveTold: Integer;
    FSaveWhat: Integer;
    procedure Changed(Sender: TObject);
    procedure SelChanged(Sender: TObject);
    procedure ModChanged(Sender: TObject);
    procedure ActWhileSaving(Sender: TObject; ADone, ATotal: Int64; var ACancel: Boolean);
    function NewProbe: TEditProbe;
    procedure ResetEvents;
    procedure SetText(const S: string);
    procedure LoadBytes(const B: TBytes; AFinish: Boolean = True);
    procedure Sel(AStart, ALen: TTyRichPos);
    procedure Chars(const S: RawByteString);
    function Fmt(APos: TTyRichPos): TTyCharFormat;
    function PFmt(AIndex: Integer): TTyParaFormat;
    function Dump(AParas: Integer = MaxInt; AHistory: Boolean = False): string;
    function SavedRtf: TBytes;
    function TempDir: string;
    procedure PaintAll;
    procedure CheckSurface(const AWhat: string);
    procedure MixedRuns;
    procedure RepaintCase(AScale: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    // both façades
    procedure TestBothFacadesGoThroughCommands;
    procedure TestSelAttributesReflectsMixedSelection;
    // one per rule
    procedure TestEachCharAttributeAloneLeavesTheOthers;
    procedure TestTheRichMemoCharMethods;
    procedure TestHeightAndSizeUnits;
    procedure TestParagraphInDelphisUnits;
    procedure TestTheRichMemoParagraphMethods;
    procedure TestAParagraphWriteWithNothingSelected;
    procedure TestDefAttributesIsTheControlsFont;
    procedure TestPlainTextBothWaysWithLoadAndSave;
    procedure TestPlainTextAndThePaste;
    procedure TestThePendingFormat;
    procedure TestEachWayThePendingFormatEnds;
    procedure TestThePendingFormatWithACompositionAndAPaste;
    procedure TestAFormatWriteIsOneStepThatPutsTheSelectionBack;
    procedure TestALazyParagraphFormattedAndUndoneSavesTheFile;
    procedure TestOneChangeAndNoSelectionChange;
    procedure TestRefusalsOfTheDocument;
    procedure TestRowsCellsAndTheHiddenTail;
    procedure TestTheSavedPointThroughTheControl;
    procedure TestTheUserActionsRespectReadOnly;
    procedure TestTheTwoKindsWhileSaving;
    procedure TestClearSelectionDeletes;
    procedure TestTheRepaintAfterAHeightChange;
    procedure TestTheEventsArePublished;
    procedure TestTheWaitCursorOverTheThreshold;
    procedure TestAWriteLeavesTheViewWhereItIs;
    // the idioms of ported code, the user's actions and the edit blocks
    procedure TestPlainTextIsOneState;
    procedure TestTheSaveRuleWithoutAFormat;
    procedure TestALinesLoadInsideAnUpdate;
    procedure TestDelphisDefaultIdiomsWriteNoneOfTheirOwn;
    procedure TestTheDefaultIdiomsThroughRichMemo;
    procedure TestAnAssignToTheBaseLeavesWhatItCannotHold;
    procedure TestTheDelphiSurfaceAsTheVcl;
    procedure TestDelphisTabIdiom;
    procedure TestNumberingAsDelphiAndWordPad;
    procedure TestIndentWritesKeepEachParagraphsOwn;
    procedure TestRichMemosMetricOnItsScale;
    procedure TestTheReadIsTheFirstCharacterTheWriteFormats;
    procedure TestAStyleInBothSetsGoes;
    procedure TestTheSmallerRichMemoMethods;
    procedure TestConsistentAttributesIsBoundedAndRemembered;
    procedure TestAWriteOfWhatIsThereIsNoStep;
    procedure TestOnModifiedChangeAfterTheEdit;
    procedure TestBeginEditMakesOneStep;
    procedure TestCanUndoAnswersForTheUser;
    procedure TestADescendantsApiDoor;
    procedure TestThePendingFormatWithAPastedPicture;
    // an asked PlainText, the edit blocks, what is written back and the limits
    procedure TestAnAskedPlainTextHoldsForEveryLoad;
    procedure TestAStoredPlainTextHoldsForEveryLoad;
    procedure TestABlockDoesNotChangeWhatAWriteDoes;
    procedure TestABlockLeftByAnException;
    procedure TestTheShownSizeWrittenBackIsExact;
    procedure TestListAndSpacingWritesKeepEachParagraphsOwn;
    procedure TestATabPastTheLimitIsIgnored;
    procedure TestANewContentInsideABlockIsRefused;
    procedure TestALinesFileLoadReadsAtTheUpdatesEnd;
    procedure TestTheConsistencyBudgetCountsRuns;
    procedure TestTextClearAndCaretPosAsDelphis;
    // the selection in the other brackets; an explicit text load
    procedure TestAnUpdateDoesNotChangeWhatAWriteDoes;
    procedure TestADocumentChangeWithAWriteBehindTheSelection;
    procedure TestAnExplicitTextLoadKeepsTheAsking;
  end;

  // the control's protected test seams (the consistency budget, the API's door)
  TConsAccess = class(TTyCustomRichEdit)
  end;

  // OnModifiedChange's witness (TestOnModifiedChangeAfterTheEdit)
  TModWitness = class
  public
    Rich: TTyCustomRichEdit;
    Changes: ^Integer;
    SeenChanges, SeenCaret, Calls: Integer;
    Load: Boolean;
    procedure ModChanged(Sender: TObject);
  end;

  // a toolbar that writes back what it read (TestAWriteOfWhatIsThereIsNoStep)
  TToolbarEcho = class
  public
    Rich: TTyCustomRichEdit;
    procedure SelChanged(Sender: TObject);
  end;

implementation

const
  BS = #92;

function RawBytes(const S: RawByteString): TBytes;
begin
  Result := nil;
  SetLength(Result, Length(S));
  if S <> '' then Move(S[1], Result[0], Length(S));
end;

function StrOf(const B: TBytes): RawByteString;
begin
  Result := '';
  SetLength(Result, Length(B));
  if Length(B) > 0 then Move(B[0], Result[1], Length(B));
end;

function FileBytes(const APath: string): TBytes;
var
  f: TFileStream;
begin
  Result := nil;
  f := TFileStream.Create(APath, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, f.Size);
    if f.Size > 0 then f.ReadBuffer(Result[0], f.Size);
  finally
    f.Free;
  end;
end;

function FixtureFile(const AName: string): TBytes;
begin
  Result := FileBytes(ExtractFilePath(ParamStr(0)) + '..' + PathDelim + 'tests' + PathDelim +
    'fixtures' + PathDelim + 'rtf' + PathDelim + AName);
end;

{ An RTF file of AParas plain paragraphs (read lazily: each parsed when it is first read). }
function PlainRtf(AParas: Integer): TBytes;
var
  s: RawByteString;
  i: Integer;
begin
  s := '{' + BS + 'rtf1' + BS + 'ansi' + BS + 'deff0{' + BS + 'fonttbl{' + BS + 'f0 Arial;}}' +
    #13#10;
  for i := 0 to AParas - 1 do
    s := s + BS + 'pard' + BS + 'f0 Paragraph ' + IntToStr(i) + ' of the file.' + BS + 'par' +
      #13#10;
  s := s + '}';
  Result := RawBytes(s);
end;

function SameBytes(const A, B: TBytes): Boolean;
begin
  Result := (Length(A) = Length(B)) and ((Length(A) = 0) or CompareMem(@A[0], @B[0], Length(A)));
end;

{ ---- the suite ---- }

procedure TTyRichEditApiTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FPaintScale := 1;
  FTemp := '';
  FRich := NewProbe;
  ResetEvents;
end;

procedure TTyRichEditApiTest.TearDown;
var
  sr: TSearchRec;
begin
  TyForceDeviceScaleForTest(0, False);
  FreeAndNil(FRich);
  FreeAndNil(FCtl);
  if (FTemp <> '') and DirectoryExists(FTemp) then
  begin
    if FindFirst(FTemp + '*', faAnyFile, sr) = 0 then
    try
      repeat
        if (sr.Attr and faDirectory) = 0 then DeleteFile(FTemp + sr.Name);
      until FindNext(sr) <> 0;
    finally
      FindClose(sr);
    end;
    RemoveDir(FTemp);
  end;
end;

function TTyRichEditApiTest.NewProbe: TEditProbe;
begin
  Result := TEditProbe.Create(nil);
  Result.Controller := FCtl;
  Result.Font.PixelsPerInch := 96;
  Result.SetBounds(0, 0, 400, 300);
  Result.OnChange := @Changed;
  Result.OnSelectionChange := @SelChanged;
  Result.OnModifiedChange := @ModChanged;
  Result.ResetCounts;
end;

procedure TTyRichEditApiTest.Changed(Sender: TObject);
begin
  Inc(FChanges);
end;

procedure TTyRichEditApiTest.SelChanged(Sender: TObject);
begin
  Inc(FSelChanges);
end;

procedure TTyRichEditApiTest.ModChanged(Sender: TObject);
begin
  Inc(FModChanges);
end;

procedure TTyRichEditApiTest.ResetEvents;
begin
  FChanges := 0;
  FSelChanges := 0;
  FModChanges := 0;
  if FRich <> nil then
  begin
    FRich.Refused := 0;
    FRich.LastReason := '';
  end;
end;

procedure TTyRichEditApiTest.SetText(const S: string);
begin
  FRich.Lines.Text := S;
  FRich.UpdateView;
  ResetEvents;
end;

procedure TTyRichEditApiTest.LoadBytes(const B: TBytes; AFinish: Boolean);
var
  st: TBytesStream;
begin
  st := TBytesStream.Create(B);
  try
    FRich.LoadFromStream(st);
  finally
    st.Free;
  end;
  if AFinish then FRich.FinishLoading;
  FRich.UpdateView;
  ResetEvents;
end;

procedure TTyRichEditApiTest.Sel(AStart, ALen: TTyRichPos);
begin
  FRich.SelStart := AStart;
  FRich.SelLength := ALen;
end;

procedure TTyRichEditApiTest.Chars(const S: RawByteString);
var
  i: Integer;
begin
  for i := 1 to Length(S) do FRich.Key8(S[i]);
end;

function TTyRichEditApiTest.Fmt(APos: TTyRichPos): TTyCharFormat;
var
  d: TTyRichDocument;
  p, i, k: Integer;
  runs: TTyRunArray;
  o: TTyRichPos;
begin
  d := FRich.Document;
  p := d.Text.ParaOfPos(APos);
  o := APos - d.Text.ParaStart(p);
  runs := d.RunsOf(p);
  k := 0;
  for i := 0 to High(runs) do
    if runs[i].Start <= o then k := i;
  Result := d.Formats.CharFormat(runs[k].Format);
end;

function TTyRichEditApiTest.PFmt(AIndex: Integer): TTyParaFormat;
begin
  Result := FRich.Document.Formats.ParaFormat(FRich.Document.ParaFormatOf(AIndex));
end;

{ The document as its paragraphs' text, format ids and runs: equal formats have equal ids. }
function TTyRichEditApiTest.Dump(AParas: Integer; AHistory: Boolean): string;
var
  d: TTyRichDocument;
  k, i: Integer;
  runs: TTyRunArray;
begin
  d := FRich.Document;
  Result := IntToStr(d.Text.Length);
  if AHistory then Result := Result + '/' + IntToStr(d.UndoDepth) + '/' + IntToStr(d.RedoDepth);
  for k := 0 to Math.Min(AParas, d.Text.ParaCount) - 1 do
  begin
    Result := Result + '[' + FRich.Lines[k] + '|' + IntToStr(d.ParaFormatOf(k));
    runs := d.RunsOf(k);
    for i := 0 to High(runs) do
      Result := Result + ' ' + IntToStr(runs[i].Start) + ':' + IntToStr(runs[i].Format);
    Result := Result + ']';
  end;
end;

function TTyRichEditApiTest.SavedRtf: TBytes;
var
  st: TMemoryStream;
begin
  st := TMemoryStream.Create;
  try
    FRich.SaveToStream(st, rfRtf);
    Result := nil;
    SetLength(Result, st.Size);
    if st.Size > 0 then Move(st.Memory^, Result[0], st.Size);
  finally
    st.Free;
  end;
end;

function TTyRichEditApiTest.TempDir: string;
begin
  if FTemp = '' then
  begin
    FTemp := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'tyrichedit11a-' +
      IntToStr(GetProcessID) + '-' + IntToHex(Random($7FFFFFFF), 8) + PathDelim;
    ForceDirectories(FTemp);
  end;
  Result := FTemp;
end;

procedure TTyRichEditApiTest.PaintAll;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(FRich.Width * FPaintScale, FRich.Height * FPaintScale);
    FRich.PaintPart(bmp.Canvas, Rect(0, 0, FRich.Width, FRich.Height), True);
  finally
    bmp.Free;
  end;
end;

{ The kept surface after a paint equals the surface a full redraw makes. }
procedure TTyRichEditApiTest.CheckSurface(const AWhat: string);
var
  kept: TBGRABitmap;
  x, y, diff: Integer;
  a, b: PBGRAPixel;
begin
  PaintAll;
  AssertTrue(AWhat + ': a surface', FRich.Surf <> nil);
  kept := FRich.Surf.Duplicate as TBGRABitmap;
  try
    FRich.RedrawAll;
    PaintAll;
    diff := 0;
    for y := 0 to FRich.Height * FRich.Scale - 1 do
    begin
      a := kept.ScanLine[y];
      b := FRich.Surf.ScanLine[y];
      for x := 0 to FRich.Width * FRich.Scale - 1 do
      begin
        if (a^.red <> b^.red) or (a^.green <> b^.green) or (a^.blue <> b^.blue) or
          (a^.alpha <> b^.alpha) then Inc(diff);
        Inc(a);
        Inc(b);
      end;
    end;
    AssertEquals(AWhat + ': pixels that differ from a full redraw', 0, diff);
  finally
    kept.Free;
  end;
end;

{ 'abcdef': italic over 'abc', red over 'def', 14 pt over 'cd' - three attributes that vary. }
procedure TTyRichEditApiTest.MixedRuns;
var
  f: TTyCharFormat;
  d: TTyRichDocument;
begin
  SetText('abcdef');
  d := FRich.Document;
  f := TyDefaultCharFormat;
  f.Style := [fsItalic];
  d.Execute(TTyRichSetCharFormat.Create(TyRichRange(0, 3), [cffItalic], f));
  f.Color := clRed;
  d.Execute(TTyRichSetCharFormat.Create(TyRichRange(3, 3), [cffColor], f));
  f.SizeHalfPt := 28;
  d.Execute(TTyRichSetCharFormat.Create(TyRichRange(2, 2), [cffSize], f));
  d.ClearUndo;
  ResetEvents;
end;

{ ---- both façades ---- }

{ The same format set through either façade gives equal documents; each is one command
  (TTyRichSetCharFormat / TTyRichSetParaFormat) of the history, and undone gives the document
  as it was. }
procedure TTyRichEditApiTest.TestBothFacadesGoThroughCommands;
var
  before, viaDelphi, viaMemo: string;
  p: TTyFontParams;
  depth: Integer;
begin
  SetText('abcdef'#10'second line');
  before := Dump;
  depth := FRich.Document.UndoDepth;
  // bold over 'bcd'
  Sel(1, 3);
  FRich.SelAttributes.Style := [fsBold];
  viaDelphi := Dump;
  AssertTrue('Delphi''s: a change', viaDelphi <> before);
  AssertEquals('Delphi''s: one step', depth + 1, FRich.Document.UndoDepth);
  AssertTrue('Delphi''s: a character format command',
    FRich.Document.UndoStep is TTyRichSetCharFormat);
  FRich.Undo;
  AssertEquals('Delphi''s undone', before, Dump);
  FRich.SetRangeParams(1, 3, [tmm_Styles], '', 0, clDefault, [fsBold], []);
  viaMemo := Dump;
  AssertEquals('the same document either way', viaDelphi, viaMemo);
  AssertTrue('RichMemo''s: a character format command',
    FRich.Document.UndoStep is TTyRichSetCharFormat);
  FRich.Undo;
  AssertEquals('RichMemo''s undone', before, Dump);
  // a whole font, both ways
  Sel(0, 4);
  FRich.SelAttributes.Name := 'Courier New';
  FRich.SelAttributes.Size := 15;
  viaDelphi := Dump;
  FRich.Undo;
  FRich.Undo;
  AssertEquals('two writes, two steps', before, Dump);
  FRich.SetRangeParams(0, 4, [tmm_Name, tmm_Size], 'Courier New', 15, clDefault, [], []);
  AssertEquals('the font either way', viaDelphi, Dump);
  FRich.Undo;
  FRich.SetRangeColor(0, 4, clBlue);
  viaMemo := Dump;
  FRich.Undo;
  AssertEquals('SetRangeColor undone', before, Dump);
  Sel(0, 4);
  FRich.SelAttributes.Color := clBlue;
  AssertEquals('the colour either way', viaMemo, Dump);
  FRich.Undo;
  // SetTextAttributes: the same fields as an Assign of a whole font through SelAttributes
  p := Default(TTyFontParams);
  p.Name := 'Arial';
  p.Size := 13;
  p.Color := clGreen;
  p.Style := [fsItalic];
  FRich.SetTextAttributes(0, 4, p);
  viaMemo := Dump;
  FRich.Undo;
  AssertEquals('SetTextAttributes undone', before, Dump);
  Sel(0, 4);
  FRich.SelAttributes.Name := 'Arial';
  FRich.SelAttributes.Size := 13;
  FRich.SelAttributes.Color := clGreen;
  FRich.SelAttributes.Style := [fsItalic];
  FRich.SelAttributes.BackColor := clNone;
  FRich.SelAttributes.Subscript := sstNone;
  AssertEquals('a whole font either way', viaMemo, Dump);
  FRich.Undo;
  FRich.Undo;
  FRich.Undo;
  FRich.Undo;
  FRich.Undo;
  FRich.Undo;
  // the paragraph, both ways
  Sel(2, 9);
  FRich.Paragraph.ParaAlign := paraCenter;
  viaDelphi := Dump;
  AssertTrue('a paragraph format command', FRich.Document.UndoStep is TTyRichSetParaFormat);
  FRich.Undo;
  AssertEquals('the paragraphs undone', before, Dump);
  FRich.SetParaAlignment(2, 9, paCenter);
  AssertEquals('the paragraphs either way', viaDelphi, Dump);
  AssertTrue('RichMemo''s: a paragraph format command',
    FRich.Document.UndoStep is TTyRichSetParaFormat);
  FRich.Undo;
  AssertEquals('RichMemo''s paragraphs undone', before, Dump);
end;

{ A selection that mixes bold and regular reports bold as not consistent (Delphi's caBold
  absent from ConsistentAttributes) - and so for every attribute; the value read is the
  selection's first character's. }
procedure TTyRichEditApiTest.TestSelAttributesReflectsMixedSelection;
type
  TCase = record
    Field: TTyCharFormatField;
    Attr: TTyRichConsistentAttribute;
  end;
const
  Cases: array[0..9] of TCase = (
    (Field: cffBold; Attr: caBold), (Field: cffItalic; Attr: caItalic),
    (Field: cffUnderline; Attr: caUnderline), (Field: cffStrike; Attr: caStrikeOut),
    (Field: cffFontName; Attr: caFace), (Field: cffSize; Attr: caSize),
    (Field: cffColor; Attr: caColor), (Field: cffCharset; Attr: caCharset),
    (Field: cffHighlight; Attr: caBackColor), (Field: cffVertAlign; Attr: caSubscript));
  All = [Low(TTyRichConsistentAttribute)..High(TTyRichConsistentAttribute)];
var
  i: Integer;
  f: TTyCharFormat;
  ca: TTyRichConsistentAttributes;
begin
  // bold and regular
  SetText('abcdef');
  f := TyDefaultCharFormat;
  f.Style := [fsBold];
  FRich.Document.Execute(TTyRichSetCharFormat.Create(TyRichRange(0, 3), [cffBold], f));
  Sel(1, 4);
  ca := FRich.SelAttributes.ConsistentAttributes;
  AssertFalse('mixed: bold not consistent', caBold in ca);
  AssertTrue('mixed: the rest consistent', ca = All - [caBold]);
  AssertTrue('the first character''s: bold', fsBold in FRich.SelAttributes.Style);
  Sel(3, 3);
  AssertTrue('all regular: consistent', caBold in FRich.SelAttributes.ConsistentAttributes);
  AssertFalse('all regular: not bold', fsBold in FRich.SelAttributes.Style);
  Sel(0, 3);
  AssertTrue('all bold: consistent', caBold in FRich.SelAttributes.ConsistentAttributes);
  AssertTrue('all bold: bold', fsBold in FRich.SelAttributes.Style);
  Sel(2, 0);
  AssertTrue('nothing selected: everything consistent',
    FRich.SelAttributes.ConsistentAttributes = All);
  // every attribute, one at a time
  for i := 0 to High(Cases) do
  begin
    SetText('abcdef');
    f := TyDefaultCharFormat;
    f.Style := [fsBold, fsItalic, fsUnderline];
    f.Strike := True;
    f.FontName := 'Courier New';
    f.SizeHalfPt := 30;
    f.Color := clRed;
    f.Charset := 134;
    f.HighlightColor := clYellow;
    f.VertAlign := vaSuper;
    FRich.Document.Execute(TTyRichSetCharFormat.Create(TyRichRange(2, 2), [Cases[i].Field], f));
    Sel(0, 6);
    ca := FRich.SelAttributes.ConsistentAttributes;
    AssertTrue(Format('field %d: that one differs, nothing else', [i]),
      ca = All - [Cases[i].Attr]);
    Sel(2, 2);
    AssertTrue(Format('field %d: consistent inside the run', [i]),
      FRich.SelAttributes.ConsistentAttributes = All);
    // the run alone at the end of the selection, and at its start
    Sel(3, 3);
    AssertFalse(Format('field %d: a run at the start differs from the rest', [i]),
      Cases[i].Attr in FRich.SelAttributes.ConsistentAttributes);
  end;
  // over paragraphs: an empty paragraph counts with its one run
  SetText('ab'#10#10'cd');
  f := TyDefaultCharFormat;
  f.Style := [fsBold];
  FRich.Document.Execute(TTyRichSetCharFormat.Create(TyRichRange(0, 6), [cffBold], f));
  Sel(0, 6);
  AssertTrue('all bold over three paragraphs', caBold in FRich.SelAttributes.ConsistentAttributes);
  FRich.Document.Execute(TTyRichSetCharFormat.Create(TyRichRange(4, 2), [cffBold],
    TyDefaultCharFormat));
  AssertFalse('the last paragraph regular', caBold in FRich.SelAttributes.ConsistentAttributes);
  // a paragraph between the selection's ends differs (the walk between them)
  SetText('ab'#10'cd'#10'ef'#10'gh');
  f := TyDefaultCharFormat;
  f.Style := [fsItalic];
  FRich.Document.Execute(TTyRichSetCharFormat.Create(TyRichRange(4, 1), [cffItalic], f));
  Sel(1, 9);
  ca := FRich.SelAttributes.ConsistentAttributes;
  AssertTrue('a middle paragraph''s italic', ca = All - [caItalic]);
end;

{ ---- the character façades ---- }

{ Each attribute written over a selection of mixed runs changes that attribute only: the
  italic, the colour and the size each run had stay. }
procedure TTyRichEditApiTest.TestEachCharAttributeAloneLeavesTheOthers;

  procedure CheckOthers(const AWhat: string; ANot: TTyCharFormatMask);
  begin
    if not (cffItalic in ANot) then
    begin
      AssertTrue(AWhat + ': a keeps italic', fsItalic in Fmt(0).Style);
      AssertFalse(AWhat + ': e stays upright', fsItalic in Fmt(4).Style);
    end;
    if not (cffColor in ANot) then
    begin
      AssertEquals(AWhat + ': a keeps its colour', clDefault, Fmt(0).Color);
      AssertEquals(AWhat + ': e keeps red', clRed, Fmt(4).Color);
    end;
    if not (cffSize in ANot) then
    begin
      AssertEquals(AWhat + ': a keeps its size', 0, Fmt(0).SizeHalfPt);
      AssertEquals(AWhat + ': c keeps 14 pt', 28, Fmt(2).SizeHalfPt);
    end;
  end;

var
  i: Integer;
  fnt: TFont;
begin
  MixedRuns;
  Sel(0, 6);
  FRich.SelAttributes.Name := 'Courier New';
  for i := 0 to 5 do AssertEquals('the name everywhere', 'Courier New', Fmt(i).FontName);
  AssertEquals('read back', 'Courier New', FRich.SelAttributes.Name);
  CheckOthers('Name', []);
  MixedRuns;
  Sel(0, 6);
  // (not the base's size: text without one of its own would keep none)
  FRich.SelAttributes.Size := 11;
  for i := 0 to 5 do AssertEquals('the size everywhere', 22, Fmt(i).SizeHalfPt);
  AssertEquals('read back', 11, FRich.SelAttributes.Size);
  CheckOthers('Size', [cffSize]);
  MixedRuns;
  Sel(0, 6);
  FRich.SelAttributes.Style := [fsBold, fsStrikeOut];
  for i := 0 to 5 do
  begin
    AssertTrue('bold everywhere', fsBold in Fmt(i).Style);
    AssertTrue('struck out everywhere', Fmt(i).Strike);
    AssertFalse('Style is all four: italic goes', fsItalic in Fmt(i).Style);
  end;
  AssertTrue('read back', FRich.SelAttributes.Style = [fsBold, fsStrikeOut]);
  CheckOthers('Style', [cffItalic]);
  MixedRuns;
  Sel(0, 6);
  FRich.SelAttributes.Color := clGreen;
  for i := 0 to 5 do AssertEquals('green everywhere', clGreen, Fmt(i).Color);
  AssertEquals('read back', clGreen, FRich.SelAttributes.Color);
  CheckOthers('Color', [cffColor]);
  MixedRuns;
  Sel(0, 6);
  FRich.SelAttributes.Charset := 134;
  for i := 0 to 5 do AssertEquals('the charset everywhere', 134, Fmt(i).Charset);
  AssertEquals('read back', 134, FRich.SelAttributes.Charset);
  CheckOthers('Charset', []);
  MixedRuns;
  Sel(0, 6);
  FRich.SelAttributes.BackColor := clYellow;
  for i := 0 to 5 do AssertEquals('highlighted everywhere', clYellow, Fmt(i).HighlightColor);
  AssertEquals('read back', clYellow, FRich.SelAttributes.BackColor);
  CheckOthers('BackColor', []);
  MixedRuns;
  Sel(0, 6);
  FRich.SelAttributes.Subscript := sstSubscript;
  for i := 0 to 5 do AssertTrue('subscript everywhere', Fmt(i).VertAlign = vaSub);
  AssertTrue('read back', FRich.SelAttributes.Subscript = sstSubscript);
  CheckOthers('VertAlign', []);
  // Assign from a TFont: name, size, styles, colour, charset at once - one step
  MixedRuns;
  Sel(0, 6);
  FRich.SelAttributes.Assign(FRich.DefAttributes);
  AssertEquals('Assign from DefAttributes: one step', 1, FRich.Document.UndoDepth);
  MixedRuns;
  Sel(0, 6);
  fnt := TFont.Create;
  try
    fnt.Name := 'Arial';
    fnt.Size := 11;
    fnt.Style := [fsUnderline];
    fnt.Color := clMaroon;
    FRich.SelAttributes.Assign(fnt);
  finally
    fnt.Free;
  end;
  AssertEquals('Assign(TFont): one step', 1, FRich.Document.UndoDepth);
  AssertEquals('its name', 'Arial', Fmt(4).FontName);
  AssertEquals('its size', 22, Fmt(0).SizeHalfPt);
  AssertTrue('its style (italic gone)', Fmt(0).Style = [fsUnderline]);
  AssertEquals('its colour', clMaroon, Fmt(5).Color);
  // AssignTo a TFont
  fnt := TFont.Create;
  try
    fnt.Assign(FRich.SelAttributes);
    AssertEquals('AssignTo: the name', 'Arial', fnt.Name);
    AssertEquals('AssignTo: the size', 11, fnt.Size);
    AssertTrue('AssignTo: the style', fnt.Style = [fsUnderline]);
    AssertEquals('AssignTo: the colour', clMaroon, fnt.Color);
  finally
    fnt.Free;
  end;
end;

{ RichMemo's character methods: SetTextAttributes writes all its fields, GetTextAttributes
  reads one character's, SetRangeParams only what its mask names, the styles added and taken
  off one by one, SetRangeColor the colour. }
procedure TTyRichEditApiTest.TestTheRichMemoCharMethods;
var
  p, q: TTyFontParams;
  fnt: TFont;
begin
  MixedRuns;
  p := Default(TTyFontParams);
  p.Name := 'Courier New';
  p.Size := 16;
  p.Color := clNavy;
  p.Style := [fsBold, fsUnderline];
  p.HasBkClr := True;
  p.BkColor := clAqua;
  p.VScriptPos := vpSuperScript;
  FRich.SetTextAttributes(1, 2, p);
  q := Default(TTyFontParams);
  AssertTrue('read', FRich.GetTextAttributes(1, q));
  AssertEquals('name', 'Courier New', q.Name);
  AssertEquals('size', 16, q.Size);
  AssertEquals('colour', clNavy, q.Color);
  AssertTrue('styles', q.Style = [fsBold, fsUnderline]);
  AssertTrue('a highlight', q.HasBkClr);
  AssertEquals('its colour', clAqua, q.BkColor);
  AssertTrue('superscript', q.VScriptPos = vpSuperScript);
  AssertTrue('the character before: not touched', FRich.GetTextAttributes(0, q));
  AssertTrue('italic still', fsItalic in q.Style);
  AssertFalse('no highlight', q.HasBkClr);
  AssertTrue('a name of its own resolved: the base''s', q.Name <> '');
  AssertTrue('a size resolved', q.Size > 0);
  AssertFalse('outside the text', FRich.GetTextAttributes(100, q));
  AssertFalse('before it', FRich.GetTextAttributes(-1, q));
  // at a paragraph's end: its last run's
  AssertTrue('at the end', FRich.GetTextAttributes(6, q));
  AssertEquals('the last run''s colour', clRed, q.Color);
  // SetRangeParams: the mask's fields only
  MixedRuns;
  FRich.SetRangeParams(0, 6, [tmm_Styles], 'Ignored', 99, clLime, [fsBold], [fsItalic]);
  AssertTrue('bold added', fsBold in Fmt(0).Style);
  AssertFalse('italic taken off', fsItalic in Fmt(0).Style);
  AssertEquals('the name not touched', '', Fmt(0).FontName);
  AssertEquals('the colour not touched', clRed, Fmt(4).Color);
  AssertEquals('the size not touched', 28, Fmt(2).SizeHalfPt);
  MixedRuns;
  FRich.SetRangeParams(0, 6, [tmm_Styles], '', 0, clDefault, [fsUnderline], []);
  AssertTrue('underline added', fsUnderline in Fmt(0).Style);
  AssertTrue('italic kept (not named)', fsItalic in Fmt(0).Style);
  MixedRuns;
  FRich.SetRangeParams(0, 6, [tmm_Name, tmm_Size], 'Arial', 20, clLime, [fsBold], []);
  AssertEquals('the name', 'Arial', Fmt(5).FontName);
  AssertEquals('the size', 40, Fmt(5).SizeHalfPt);
  AssertFalse('no styles asked: none changed', fsBold in Fmt(0).Style);
  AssertEquals('no colour asked', clRed, Fmt(5).Color);
  MixedRuns;
  q := Default(TTyFontParams);
  q.HasBkClr := True;
  q.BkColor := clYellow;
  FRich.SetRangeParams(0, 6, [tmm_BackColor, tmm_Color], q, [], []);
  AssertEquals('highlight', clYellow, Fmt(0).HighlightColor);
  AssertEquals('the colour of the record', q.Color, Fmt(4).Color);
  MixedRuns;
  FRich.SetRangeColor(1, 4, clPurple);
  AssertEquals('coloured', clPurple, Fmt(4).Color);
  AssertEquals('outside: as it was', clRed, Fmt(5).Color);
  AssertTrue('italic kept', fsItalic in Fmt(1).Style);
  // a range past the text is clamped
  MixedRuns;
  FRich.SetRangeColor(4, 100, clTeal);
  AssertEquals('clamped: the last', clTeal, Fmt(5).Color);
  // a TFont
  MixedRuns;
  fnt := TFont.Create;
  try
    fnt.Name := 'Arial';
    fnt.Size := 11;
    fnt.Style := [fsUnderline];
    fnt.Color := clMaroon;
    FRich.SetTextAttributes(0, 6, fnt);
  finally
    fnt.Free;
  end;
  AssertEquals('the font''s name', 'Arial', Fmt(0).FontName);
  AssertEquals('the font''s size', 22, Fmt(3).SizeHalfPt);
  AssertTrue('the font''s style', Fmt(0).Style = [fsUnderline]);
  AssertEquals('the font''s colour', clMaroon, Fmt(5).Color);
  AssertEquals('one step', 1, FRich.Document.UndoDepth);
end;

{ Size in points of the engine's half points; Height in pixels at the control's PPI. }
procedure TTyRichEditApiTest.TestHeightAndSizeUnits;
var
  f: TTyCharFormat;
begin
  SetText('abc');
  Sel(0, 3);
  FRich.SelAttributes.Size := 12;
  AssertEquals('12 pt: 24 half points', 24, Fmt(0).SizeHalfPt);
  AssertEquals('Height at 96 PPI', 16, FRich.SelAttributes.Height);
  FRich.SelAttributes.Height := 32;
  AssertEquals('32 px: 24 pt', 48, Fmt(1).SizeHalfPt);
  AssertEquals('read in points', 24, FRich.SelAttributes.Size);
  FRich.Font.PixelsPerInch := 192;
  AssertEquals('Height at 192 PPI', 64, FRich.SelAttributes.Height);
  // 10.5 pt reads 10, as Delphi's
  f := TyDefaultCharFormat;
  f.SizeHalfPt := 21;
  FRich.Document.Execute(TTyRichSetCharFormat.Create(TyRichRange(0, 3), [cffSize], f));
  AssertEquals('10.5 pt reads 10', 10, FRich.SelAttributes.Size);
  FRich.Document.Execute(TTyRichSetCharFormat.Create(TyRichRange(0, 3), [cffSize],
    TyRichCharFormatOf(Default(TTyFontParams))));
  AssertTrue('a size of none: the base''s', FRich.SelAttributes.Size > 0);
end;

{ Paragraph in Delphi's units and meanings: FirstIndent where the first line starts, LeftIndent
  the other lines from it, points; the engine keeps twips (\li, \fi). }
procedure TTyRichEditApiTest.TestParagraphInDelphisUnits;
var
  f: TTyParaFormat;
begin
  SetText('one'#10'two'#10'three');
  Sel(1, 5);
  FRich.Paragraph.FirstIndent := 36;
  f := PFmt(0);
  AssertEquals('first line at 36 pt: li', 720, f.LeftIndent);
  AssertEquals('fi none', 0, f.FirstIndent);
  AssertEquals('the second paragraph too', 720, PFmt(1).LeftIndent);
  AssertEquals('the third not touched', 0, PFmt(2).LeftIndent);
  FRich.Paragraph.LeftIndent := -18;
  f := PFmt(0);
  AssertEquals('a hanging indent: the first line stays', 720, f.LeftIndent + f.FirstIndent);
  AssertEquals('the others 18 pt left of it', 360, f.LeftIndent);
  AssertEquals('FirstIndent read', 36, FRich.Paragraph.FirstIndent);
  AssertEquals('LeftIndent read', -18, FRich.Paragraph.LeftIndent);
  FRich.Paragraph.FirstIndent := 72;
  f := PFmt(1);
  AssertEquals('moved whole: the first line', 1440, f.LeftIndent + f.FirstIndent);
  AssertEquals('the others keep their offset', -18, FRich.Paragraph.LeftIndent);
  FRich.Paragraph.RightIndent := 9;
  AssertEquals('right', 180, PFmt(0).RightIndent);
  AssertEquals('right read', 9, FRich.Paragraph.RightIndent);
  FRich.Paragraph.SpaceBefore := 6;
  FRich.Paragraph.SpaceAfter := 12;
  AssertEquals('before', 120, PFmt(1).SpaceBefore);
  AssertEquals('after', 240, PFmt(1).SpaceAfter);
  AssertEquals('before read', 6, FRich.Paragraph.SpaceBefore);
  AssertEquals('after read', 12, FRich.Paragraph.SpaceAfter);
  FRich.Paragraph.LineSpacingRule := ls15;
  AssertTrue('one and a half', PFmt(0).LineSpacing = ls15);
  AssertEquals('no height for a multiple', 0, FRich.Paragraph.LineSpacing);
  FRich.Paragraph.LineSpacing := 20;
  AssertTrue('a height: at least', PFmt(0).LineSpacing = lsAtLeast);
  AssertEquals('its twips', 400, PFmt(0).LineSpacingValue);
  AssertEquals('read', 20, FRich.Paragraph.LineSpacing);
  FRich.Paragraph.LineSpacingRule := lsExact;
  AssertEquals('exactly: the height kept', 400, PFmt(1).LineSpacingValue);
  FRich.Paragraph.ParaAlign := paraRight;
  AssertTrue('right-aligned', PFmt(1).Align = paraRight);
  AssertTrue('read', FRich.Paragraph.ParaAlign = paraRight);
  FRich.Paragraph.Numbering := lkUpperRoman;
  AssertTrue('a list', PFmt(0).List.Kind = lkUpperRoman);
  AssertEquals('no start given: it goes on (a first item is 1)', 0,
    FRich.Paragraph.NumberingStart);
  FRich.Paragraph.NumberingStart := 4;
  // (the selection's first item begins a new list there, the others go on)
  AssertEquals('from 4', 4, PFmt(0).List.StartAt);
  AssertEquals('the next goes on', 0, PFmt(1).List.StartAt);
  AssertTrue('the kind kept', FRich.Paragraph.Numbering = lkUpperRoman);
  // tabs
  AssertEquals('no tabs', 0, FRich.Paragraph.TabCount);
  FRich.Paragraph.Tab[1] := 72;
  AssertEquals('two stops (the first at 0)', 2, Length(PFmt(0).Tabs));
  AssertEquals('the second at 1 inch', 1440, PFmt(0).Tabs[1].Position);
  FRich.Paragraph.Tab[0] := 36;
  AssertEquals('read', 36, FRich.Paragraph.Tab[0]);
  AssertEquals('count', 2, FRich.Paragraph.TabCount);
  FRich.Paragraph.TabCount := 1;
  AssertEquals('cut to one', 1, Length(PFmt(1).Tabs));
  AssertEquals('the first kept', 720, PFmt(1).Tabs[0].Position);
  // Delphi's idiom: a larger count appends stops at 0, set next; a read past the count is 0
  FRich.Paragraph.TabCount := 3;
  AssertEquals('three now', 3, FRich.Paragraph.TabCount);
  AssertEquals('the new ones at 0', 0, PFmt(1).Tabs[2].Position);
  AssertEquals('a read past the count', 0, FRich.Paragraph.Tab[7]);
  // rounding of twips to points: half a point away from zero
  FRich.Document.Execute(TTyRichSetParaFormat.Create(0, 0, [pffRightIndent],
    TyRichParaFormatOfMetric(Default(TTyParaMetric))));
  AssertEquals('twips to points', 1, TyRichTwipsToPt(10));
  AssertEquals('twips to points, negative', -1, TyRichTwipsToPt(-10));
  AssertEquals('twips to points, below half', 0, TyRichTwipsToPt(9));
end;

{ RichMemo's paragraph methods, in points as Doubles (exact to the twip). }
procedure TTyRichEditApiTest.TestTheRichMemoParagraphMethods;
var
  m: TTyParaMetric;
  n: TTyParaNumbering;
  tl: TTyTabStopList;
  al: TTyParaAlignment;
  f: TTyParaFormat;
begin
  SetText('one'#10'two'#10'three');
  m := Default(TTyParaMetric);
  m.FirstLine := 36;
  m.HeadIndent := 18;
  m.TailIndent := 9.5;
  m.SpaceBefore := 1.5;
  m.SpaceAfter := 3;
  m.LineSpacing := DoubleLineSpacing;
  FRich.SetParaMetric(0, 5, m);
  f := PFmt(1);
  AssertEquals('head: li', 360, f.LeftIndent);
  AssertEquals('first line: li + fi', 720, f.LeftIndent + f.FirstIndent);
  AssertEquals('tail', 190, f.RightIndent);
  AssertEquals('before', 30, f.SpaceBefore);
  AssertEquals('after', 60, f.SpaceAfter);
  AssertTrue('double', f.LineSpacing = lsDouble);
  AssertEquals('the third untouched', 0, PFmt(2).LeftIndent);
  m := Default(TTyParaMetric);
  AssertTrue('read', FRich.GetParaMetric(4, m));
  AssertEquals('first line read', 36.0, m.FirstLine, 0.0001);
  AssertEquals('head read', 18.0, m.HeadIndent, 0.0001);
  AssertEquals('tail read', 9.5, m.TailIndent, 0.0001);
  AssertEquals('before read', 1.5, m.SpaceBefore, 0.0001);
  AssertEquals('spacing read on RichMemo''s scale', 2.4, m.LineSpacing, 0.0001);
  AssertFalse('outside', FRich.GetParaMetric(1000, m));
  m.LineSpacing := 1.4;
  FRich.SetParaMetric(0, 0, m);
  AssertTrue('1.4: the nearest of the rules (1.15 is 1.38)', PFmt(0).LineSpacing = ls115);
  // alignment
  FRich.SetParaAlignment(4, 0, paJustify);
  AssertTrue('justified', PFmt(1).Align = paraJustify);
  AssertTrue('the first not', PFmt(0).Align = paraLeft);
  al := paLeft;
  AssertTrue('read', FRich.GetParaAlignment(5, al));
  AssertTrue('its value', al = paJustify);
  AssertTrue('the function', FRich.GetParaAlignment(5) = paJustify);
  // numbering
  n := Default(TTyParaNumbering);
  n.Style := pnLowLetter;
  n.NumberStart := 3;
  n.ForceNewNum := True;
  FRich.SetParaNumbering(0, 100, n);
  AssertTrue('lettered', PFmt(2).List.Kind = lkLowerAlpha);
  AssertEquals('ForceNewNum: the first item from 3', 3, PFmt(0).List.StartAt);
  AssertEquals('the others go on', 0, PFmt(2).List.StartAt);
  n := Default(TTyParaNumbering);
  AssertTrue('read', FRich.GetParaNumbering(0, n));
  AssertTrue('its style', n.Style = pnLowLetter);
  AssertEquals('its start', 3, n.NumberStart);
  n.Style := pnCustomChar;
  FRich.SetParaNumbering(0, 0, n);
  AssertTrue('a custom character: a bullet', PFmt(0).List.Kind = lkBullet);
  // tabs
  tl := Default(TTyTabStopList);
  tl.Count := 2;
  SetLength(tl.Tabs, 2);
  tl.Tabs[0].Offset := 36;
  tl.Tabs[0].Align := tabCenter;
  tl.Tabs[1].Offset := 72.5;
  tl.Tabs[1].Align := tabDecimal;
  FRich.SetParaTabs(0, 0, tl);
  AssertEquals('two stops', 2, Length(PFmt(0).Tabs));
  AssertEquals('the second', 1450, PFmt(0).Tabs[1].Position);
  AssertTrue('its alignment', PFmt(0).Tabs[1].Align = ttaDecimal);
  AssertEquals('the next paragraph none', 0, Length(PFmt(1).Tabs));
  tl := Default(TTyTabStopList);
  AssertTrue('read', FRich.GetParaTabs(1, tl));
  AssertEquals('count', 2, tl.Count);
  AssertEquals('offset', 72.5, tl.Tabs[1].Offset, 0.0001);
  AssertTrue('alignment', tl.Tabs[0].Align = tabCenter);
end;

{ A paragraph write with nothing selected changes the caret's paragraph at once: a command,
  one step, one OnChange. }
procedure TTyRichEditApiTest.TestAParagraphWriteWithNothingSelected;
var
  depth: Integer;
begin
  SetText('one'#10'two'#10'three');
  FRich.SelStart := 5;
  depth := FRich.Document.UndoDepth;
  FRich.Paragraph.ParaAlign := paraCenter;
  AssertTrue('the caret''s paragraph', PFmt(1).Align = paraCenter);
  AssertTrue('only it', (PFmt(0).Align = paraLeft) and (PFmt(2).Align = paraLeft));
  AssertEquals('a step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('one OnChange', 1, FChanges);
  // a selection that ends at a paragraph's very start does not touch that paragraph
  Sel(0, 4);
  FRich.Paragraph.ParaAlign := paraRight;
  AssertTrue('the first', PFmt(0).Align = paraRight);
  AssertTrue('not the second', PFmt(1).Align = paraCenter);
end;

{ DefAttributes is the control's Font over the theme: one truth. Writing it sets the Font
  (no command, no undo step, not Modified) and the text without a format of its own shows
  in it; reading it gives the base as resolved. }
procedure TTyRichEditApiTest.TestDefAttributesIsTheControlsFont;
var
  depth: Integer;
  f: TTyCharFormat;
begin
  SetText('plain text');
  FRich.Modified := False;
  depth := FRich.Document.UndoDepth;
  AssertTrue('a name before anything is set (the theme''s)', FRich.DefAttributes.Name <> '');
  FRich.DefAttributes.Name := 'Courier New';
  AssertEquals('the Font', 'Courier New', FRich.Font.Name);
  AssertEquals('read back', 'Courier New', FRich.DefAttributes.Name);
  FRich.UpdateView;
  AssertEquals('the layout''s base', 'Courier New', FRich.Layouter.BaseFontName);
  Sel(0, 3);
  AssertEquals('plain text reads it', 'Courier New', FRich.SelAttributes.Name);
  FRich.DefAttributes.Size := 14;
  AssertEquals('the Font''s size', 14, FRich.Font.Size);
  AssertEquals('read back', 14, FRich.DefAttributes.Size);
  FRich.UpdateView;
  AssertEquals('the layout''s size', 28, FRich.Layouter.BaseFontSizeHalfPt);
  AssertEquals('plain text''s size', 14, FRich.SelAttributes.Size);
  FRich.DefAttributes.Style := [fsBold];
  AssertTrue('the Font''s style', fsBold in FRich.Font.Style);
  AssertTrue('read back', fsBold in FRich.DefAttributes.Style);
  FRich.DefAttributes.Color := clRed;
  AssertEquals('the Font''s colour', clRed, FRich.Font.Color);
  AssertEquals('read back', clRed, FRich.DefAttributes.Color);
  AssertEquals('the paint''s text colour', 255, FRich.Style.TextColor.red);
  AssertEquals('no undo step', depth, FRich.Document.UndoDepth);
  AssertFalse('not a change of the content', FRich.Modified);
  AssertTrue('none, as Delphi''s DefAttributes', FRich.DefAttributes.ConsistentAttributes = []);
  try
    FRich.DefAttributes.BackColor := clYellow;
    Fail('the base has no highlight');
  except
    on ETyRichEdit do ;
  end;
  try
    FRich.DefAttributes.Subscript := sstSuperscript;
    Fail('the base has no vertical position');
  except
    on ETyRichEdit do ;
  end;
  // an Assign of SelAttributes (clNone, vaNone) is fine
  f := FRich.Document.Formats.CharFormat(FRich.Document.DefaultCharFormatId);
  AssertEquals('the document''s default has no name of its own', '', f.FontName);
  FRich.DefAttributes.Assign(FRich.SelAttributes);
  AssertEquals('assigned', 'Courier New', FRich.Font.Name);
end;

{ PlainText both ways: only a load and the property set it; Lines.Text, SelText leave
  it; True - the saves without a format write text, the loads read text when it was set by
  code; False - by the file; setting it strips nothing. }
procedure TTyRichEditApiTest.TestPlainTextBothWaysWithLoadAndSave;
var
  st: TMemoryStream;
  s: RawByteString;
  path: string;
  b: TBytes;
begin
  AssertFalse('a new control is rich', FRich.PlainText);
  SetText('one'#10'two');
  AssertFalse('Lines.Text: still rich', FRich.PlainText);
  FRich.SelStart := 0;
  FRich.SelText := 'x';
  AssertFalse('SelText: still rich', FRich.PlainText);
  Sel(0, 2);
  FRich.SelAttributes.Style := [fsBold];
  // a rich document saves RTF
  s := StrOf(SavedRtf);
  st := TMemoryStream.Create;
  try
    FRich.SaveToStream(st);
    SetLength(s, st.Size);
    Move(st.Memory^, s[1], st.Size);
  finally
    st.Free;
  end;
  AssertEquals('rich: RTF', '{' + BS + 'rtf1', Copy(s, 1, 6));
  // made plain: nothing stripped, the save is text
  FRich.PlainText := True;
  AssertTrue('the bold stays', fsBold in Fmt(0).Style);
  st := TMemoryStream.Create;
  try
    FRich.SaveToStream(st);
    SetLength(s, st.Size);
    Move(st.Memory^, s[1], st.Size);
  finally
    st.Free;
  end;
  AssertEquals('plain: the characters only (the line break the text has)', 'xone'#10'two', s);
  FRich.Lines.Text := 'new';
  AssertTrue('Lines.Text: still plain', FRich.PlainText);
  // a load decides: RTF read as text while it was set by code
  LoadBytes(PlainRtf(2));
  AssertTrue('set by code: an RTF file read as text', FRich.PlainText);
  AssertEquals('its signature is text', '{' + BS + 'rtf1' + BS + 'ansi' + BS + 'deff0{' + BS +
    'fonttbl{' + BS + 'f0 Arial;}}', FRich.Lines[0]);
  FRich.PlainText := False;
  LoadBytes(PlainRtf(2));
  AssertFalse('an RTF file: rich', FRich.PlainText);
  AssertEquals('read as RTF', 'Paragraph 0 of the file.', FRich.Lines[0]);
  LoadBytes(RawBytes('a text file'));
  AssertTrue('a text file: plain', FRich.PlainText);
  LoadBytes(PlainRtf(2));
  AssertFalse('the next RTF file goes by the file', FRich.PlainText);
  // Lines' load and save are the control's
  st := TMemoryStream.Create;
  try
    FRich.Lines.SaveToStream(st);
    SetLength(s, st.Size);
    Move(st.Memory^, s[1], st.Size);
  finally
    st.Free;
  end;
  AssertEquals('Lines.SaveToStream of a rich document: RTF', '{' + BS + 'rtf1', Copy(s, 1, 6));
  path := TempDir + 'lines.rtf';
  FRich.Lines.SaveToFile(path);
  SetText('');
  FRich.Lines.LoadFromFile(path);
  AssertFalse('Lines.LoadFromFile of an RTF file: rich', FRich.PlainText);
  AssertEquals('read as RTF', 'Paragraph 1 of the file.', FRich.Lines[1]);
  // SaveToFile without a format: plain text whatever the extension
  FRich.PlainText := True;
  path := TempDir + 'plain.rtf';
  FRich.SaveToFile(path);
  b := FileBytes(path);
  AssertEquals('plain: text in a .rtf', 'Paragraph 0 of the file.', Copy(StrOf(b), 1, 24));
  AssertFalse('a plain save keeps the content: not Modified', FRich.Modified);
  FRich.PlainText := False;
  path := TempDir + 'rich.txt';
  FRich.SaveToFile(path, rfRtf);
  AssertEquals('an explicit format wins', '{' + BS + 'rtf1', Copy(StrOf(FileBytes(path)), 1, 6));
end;

{ A plain-text document pastes text only and makes a paragraph of Shift+Enter; a rich
  one filled through Lines pastes RTF (setting Lines leaves PlainText as it is). }
procedure TTyRichEditApiTest.TestPlainTextAndThePaste;
const
  Bold = '{' + BS + 'rtf1' + BS + 'ansi{' + BS + 'b bold}}';
begin
  SetText('ab');
  FRich.SelStart := 1;
  FRich.ClipReset;
  FRich.ClipRtf := Bold;
  FRich.ClipText := 'bold';
  FRich.PasteFromClipboard;
  AssertTrue('rich through Lines: the RTF went in bold', fsBold in Fmt(1).Style);
  SetText('ab');
  FRich.PlainText := True;
  FRich.SelStart := 1;
  FRich.PasteFromClipboard;
  AssertEquals('plain: the text', 'aboldb', FRich.Lines[0]);
  AssertFalse('plain: not bold', fsBold in Fmt(1).Style);
end;

{ ---- the pending format ---- }

{ With nothing selected a write sets the format the next typed text gets: no text changes, no
  command, no undo step, no OnChange; SelAttributes shows it; typing uses it and the typed
  text carries it on. }
procedure TTyRichEditApiTest.TestThePendingFormat;
var
  depth: Integer;
  p: TTyFontParams;
begin
  SetText('ab');
  FRich.SelStart := 1;
  depth := FRich.Document.UndoDepth;
  ResetEvents;
  FRich.SelAttributes.Style := [fsBold];
  FRich.SelAttributes.Color := clRed;
  AssertEquals('no text changed', 'ab', FRich.Lines[0]);
  AssertEquals('no undo step', depth, FRich.Document.UndoDepth);
  AssertEquals('no OnChange', 0, FChanges);
  AssertEquals('no selection change', 0, FSelChanges);
  AssertFalse('not Modified', FRich.Modified);
  AssertTrue('shown: bold', fsBold in FRich.SelAttributes.Style);
  AssertEquals('shown: red (both writes)', clRed, FRich.SelAttributes.Color);
  AssertFalse('the text before it is not', fsBold in Fmt(0).Style);
  Chars('x');
  AssertEquals('typed', 'axb', FRich.Lines[0]);
  AssertTrue('typed bold', fsBold in Fmt(1).Style);
  AssertEquals('typed red', clRed, Fmt(1).Color);
  AssertFalse('b not', fsBold in Fmt(2).Style);
  Chars('y');
  AssertTrue('the next typed carries it', fsBold in Fmt(2).Style);
  AssertEquals('one typing step', depth + 1, FRich.Document.UndoDepth);
  // RichMemo's: length 0 at the caret; elsewhere nothing
  FRich.SelStart := 0;
  p := Default(TTyFontParams);
  p.Name := 'Courier New';
  p.Size := 20;
  FRich.SetTextAttributes(0, 0, p);
  AssertEquals('pending through RichMemo''s', 'Courier New', FRich.SelAttributes.Name);
  Chars('q');
  AssertEquals('typed in it', 'Courier New', Fmt(0).FontName);
  AssertEquals('its size', 40, Fmt(0).SizeHalfPt);
  FRich.SelStart := 2;
  FRich.SetTextAttributes(4, 0, p);
  AssertTrue('length 0 away from the caret: nothing',
    FRich.SelAttributes.Name <> 'Courier New');
  FRich.SetRangeColor(2, 0, clGreen);
  AssertEquals('SetRangeColor at the caret: pending', clGreen, FRich.SelAttributes.Color);
end;

{ Each way a pending format ends: the selection set again (even to the same place), a key's
  move, an edit other than typing, a change from code, an undo, a new content. }
procedure TTyRichEditApiTest.TestEachWayThePendingFormatEnds;

  procedure Pend;
  begin
    FRich.SelAttributes.Style := [fsBold];
    AssertTrue('pending', fsBold in FRich.SelAttributes.Style);
  end;

begin
  SetText('abcd');
  FRich.SelStart := 2;
  Pend;
  FRich.SelStart := 2;
  AssertFalse('the same place set again: gone', fsBold in FRich.SelAttributes.Style);
  Chars('x');
  AssertFalse('typed regular', fsBold in Fmt(2).Style);
  FRich.SelStart := 2;
  Pend;
  FRich.Press(VK_RIGHT, []);
  FRich.Press(VK_LEFT, []);
  AssertFalse('a key''s move', fsBold in FRich.SelAttributes.Style);
  Pend;
  FRich.Press(VK_BACK, []);
  AssertFalse('Backspace', fsBold in FRich.SelAttributes.Style);
  Pend;
  FRich.Document.Execute(TTyRichInsertText.Create(4, 'z'));
  AssertFalse('a change from code', fsBold in FRich.SelAttributes.Style);
  FRich.SelStart := 1;
  Pend;
  FRich.Undo;
  AssertFalse('an undo', fsBold in FRich.SelAttributes.Style);
  // (at the caret a new content puts the caret at: 0)
  FRich.SelStart := 0;
  Pend;
  FRich.Lines.Text := 'new';
  AssertFalse('a new content', fsBold in FRich.SelAttributes.Style);
  // a paragraph write keeps it
  FRich.SelStart := 1;
  Pend;
  FRich.Paragraph.ParaAlign := paraCenter;
  AssertTrue('a paragraph write keeps it', fsBold in FRich.SelAttributes.Style);
  Chars('k');
  AssertTrue('typed bold after it', fsBold in Fmt(1).Style);
  // a selection, then a write: no pending, a command
  Sel(0, 1);
  FRich.SelAttributes.Style := [fsItalic];
  FRich.SelStart := 1;
  AssertFalse('the caret after an italic character: no pending',
    fsBold in FRich.SelAttributes.Style);
end;

{ The pending format with a composition (shown and committed in it) and with a paste of plain
  text. }
procedure TTyRichEditApiTest.TestThePendingFormatWithACompositionAndAPaste;
begin
  SetText('ab');
  FRich.SelStart := 1;
  FRich.SelAttributes.Style := [fsBold];
  FRich.UpdateComposition('zh');
  AssertTrue('composing', FRich.Composing);
  FRich.CommitComposition('zh');
  AssertEquals('committed', 'azhb', FRich.Lines[0]);
  AssertTrue('in the pending format', fsBold in Fmt(1).Style);
  AssertTrue('both characters', fsBold in Fmt(2).Style);
  // a write while composing ends the composition first, then applies
  SetText('ab');
  FRich.SelStart := 1;
  FRich.UpdateComposition('q');
  FRich.SelAttributes.Style := [fsItalic];
  AssertFalse('the composition ended', FRich.Composing);
  AssertEquals('committed first', 'aqb', FRich.Lines[0]);
  Chars('r');
  AssertTrue('the pending format after the commit', fsItalic in Fmt(2).Style);
  AssertFalse('the commit not', fsItalic in Fmt(1).Style);
  // a paste of plain text
  SetText('ab');
  FRich.SelStart := 1;
  FRich.SelAttributes.Color := clRed;
  FRich.ClipReset;
  FRich.ClipRtf := '';
  FRich.ClipText := 'zz';
  FRich.PasteFromClipboard;
  AssertEquals('pasted', 'azzb', FRich.Lines[0]);
  AssertEquals('in the pending format', clRed, Fmt(2).Color);
  AssertFalse('b not', Fmt(3).Color = clRed);
  FRich.SelStart := 4;
  AssertFalse('used once: gone', FRich.SelAttributes.Color = clRed);
end;

{ ---- commands, the history, the events ---- }

{ A format write is one step; its undo puts the selection back as it was before the step,
  its redo where the write left it. }
procedure TTyRichEditApiTest.TestAFormatWriteIsOneStepThatPutsTheSelectionBack;
begin
  SetText('abcdef');
  FRich.SelStart := 5;
  FRich.SelStart := 4;
  FRich.SelLength := -3;
  FRich.SelAttributes.Style := [fsBold];
  AssertEquals('the selection stays: start', Int64(1), FRich.SelStart);
  AssertEquals('the selection stays: length', Int64(3), FRich.SelLength);
  AssertEquals('the caret stays where it was', Int64(1), FRich.CaretIndex);
  FRich.SelStart := 0;
  FRich.Undo;
  AssertFalse('undone', fsBold in Fmt(2).Style);
  AssertEquals('the selection back: start', Int64(1), FRich.SelStart);
  AssertEquals('the selection back: length', Int64(3), FRich.SelLength);
  AssertEquals('its caret', Int64(1), FRich.CaretIndex);
  FRich.SelStart := 6;
  FRich.Redo;
  AssertTrue('redone', fsBold in Fmt(2).Style);
  AssertEquals('the caret where the write left it', Int64(1), FRich.CaretIndex);
  // a merged run of typing does not take the format write in
  FRich.SelStart := 6;
  Chars('x');
  Sel(0, 1);
  FRich.SelAttributes.Size := 20;
  FRich.SelStart := 7;
  Chars('y');
  FRich.Undo;
  AssertEquals('the typing after it undone alone', 'abcdefx', FRich.Lines[0]);
  AssertEquals('the format still there', 40, Fmt(0).SizeHalfPt);
end;

{ An edit undone saves the file as it was, for format commands too: a paragraph of a lazily
  read RTF formatted (through either façade)
  and undone is saved as the file's bytes. }
procedure TTyRichEditApiTest.TestALazyParagraphFormattedAndUndoneSavesTheFile;

  procedure Check(const AName: string; const AOrig: TBytes);
  var
    t: TTyRichText;
    p: Integer;
    ps: TTyRichPos;
    pr: TTyFontParams;
  begin
    LoadBytes(AOrig);
    t := FRich.Document.Text;
    p := 0;
    while (p < t.ParaCount - 1) and ((t.ParaLength(p) < 3) or
      (FRich.Document.CellAt(p) <> nil)) do Inc(p);
    ps := t.ParaStart(p);
    Sel(ps + 1, 2);
    FRich.SelAttributes.Style := [fsBold];
    FRich.Undo;
    AssertTrue(AName + ': SelAttributes, undone: the file', SameBytes(AOrig, SavedRtf));
    FRich.SetRangeColor(ps, 2, clRed);
    FRich.Undo;
    AssertTrue(AName + ': SetRangeColor, undone: the file', SameBytes(AOrig, SavedRtf));
    Sel(ps, 0);
    FRich.Paragraph.ParaAlign := paraCenter;
    FRich.Undo;
    AssertTrue(AName + ': a paragraph, undone: the file', SameBytes(AOrig, SavedRtf));
    pr := Default(TTyFontParams);
    pr.Name := 'Arial';
    pr.Size := 30;
    FRich.SetTextAttributes(0, t.Length, pr);
    FRich.Undo;
    AssertTrue(AName + ': everything, undone: the file', SameBytes(AOrig, SavedRtf));
  end;

begin
  Check('plain', PlainRtf(40));
  Check('re-zh-mixed.rtf', FixtureFile('re-zh-mixed.rtf'));
  Check('re-zh-table.rtf', FixtureFile('re-zh-table.rtf'));
end;

{ One OnChange per write, OnSelectionChange only when the selection changed; ReadOnly does not
  stop a write and the write raises nothing. }
procedure TTyRichEditApiTest.TestOneChangeAndNoSelectionChange;
begin
  SetText('abcdef'#10'gh');
  Sel(1, 3);
  ResetEvents;
  FRich.SelAttributes.Style := [fsBold];
  AssertEquals('one OnChange', 1, FChanges);
  AssertEquals('no OnSelectionChange', 0, FSelChanges);
  FRich.Paragraph.ParaAlign := paraCenter;
  AssertEquals('one more', 2, FChanges);
  FRich.SetRangeColor(0, 8, clRed);
  AssertEquals('RichMemo''s: one more', 3, FChanges);
  AssertEquals('still no OnSelectionChange', 0, FSelChanges);
  FRich.ReadOnly := True;
  FRich.SelAttributes.Size := 20;
  AssertEquals('ReadOnly: written', 40, Fmt(2).SizeHalfPt);
  AssertEquals('ReadOnly: one OnChange', 4, FChanges);
  FRich.SetParaAlignment(0, 0, paRight);
  AssertTrue('ReadOnly: RichMemo''s written', PFmt(0).Align = paraRight);
  // a composition open: it goes in first, which moves the selection
  FRich.ReadOnly := False;
  FRich.SelStart := 1;
  FRich.UpdateComposition('zz');
  ResetEvents;
  FRich.Paragraph.ParaAlign := paraLeft;
  AssertEquals('the composition went in', 'azzbcdef', FRich.Lines[0]);
  AssertTrue('the selection moved: reported', FSelChanges >= 1);
end;

{ Requirement 6: the document that takes no edit (loading, incomplete) refuses a write - from
  code it raises ETyRichEdit with the reason; nothing changes. A pending format is no edit. }
procedure TTyRichEditApiTest.TestRefusalsOfTheDocument;
var
  raised: string;

  procedure Try_(const AWhat: string; AWay: Integer);
  begin
    raised := '';
    try
      case AWay of
        0: FRich.SelAttributes.Style := [fsBold];
        1: FRich.Paragraph.ParaAlign := paraCenter;
        2: FRich.SetRangeColor(0, 3, clRed);
        3: FRich.SetParaAlignment(0, 3, paRight);
      end;
    except
      on E: ETyRichEdit do raised := E.Message;
    end;
    AssertTrue(AWhat + ': raised', raised <> '');
  end;

var
  w, depth: Integer;
begin
  FRich.Slices(2048, 2048);
  LoadBytes(PlainRtf(3000), False);
  AssertTrue('loading', FRich.Loading);
  Sel(0, 5);
  depth := FRich.Document.UndoDepth;
  for w := 0 to 3 do
  begin
    Try_(Format('loading %d', [w]), w);
    AssertEquals(Format('loading %d: why', [w]), rsRichEditRefusedLoading, raised);
  end;
  AssertEquals('nothing kept', depth, FRich.Document.UndoDepth);
  AssertFalse('nothing changed', fsBold in Fmt(1).Style);
  FRich.SelStart := 1;
  FRich.SelAttributes.Style := [fsBold];
  AssertTrue('a pending format is no edit', fsBold in FRich.SelAttributes.Style);
  FRich.CancelLoad;
  AssertTrue('incomplete', FRich.Incomplete);
  Sel(0, 5);
  for w := 0 to 3 do
  begin
    Try_(Format('incomplete %d', [w]), w);
    AssertEquals(Format('incomplete %d: why', [w]), rsRichEditRefusedIncomplete, raised);
  end;
end;

{ Requirement 6: a row that holds a nested table is passed over (the rest formatted); a range
  across cells formats every cell's text; a cut paragraph's hidden tail is formatted, and the
  selection that reaches into it stays. }
procedure TTyRichEditApiTest.TestRowsCellsAndTheHiddenTail;
var
  d: TTyRichDocument;
  k, nested, plain: Integer;
  c: TTyRichCell;
  len: TTyRichPos;
begin
  LoadBytes(FixtureFile('word-table-merged.rtf'));
  d := FRich.Document;
  FRich.SelectAll;
  FRich.SelAttributes.Color := clRed;
  nested := 0;
  plain := 0;
  for k := 0 to d.Text.ParaCount - 1 do
  begin
    if d.Text.ParaLength(k) = 0 then Continue;
    c := d.CellAt(k);
    if (c <> nil) and c.Row.HoldsNestedTable then
    begin
      Inc(nested);
      AssertTrue(Format('paragraph %d of a nested row: passed over', [k]),
        Fmt(d.Text.ParaStart(k)).Color <> clRed);
    end
    else
    begin
      Inc(plain);
      AssertEquals(Format('paragraph %d: formatted', [k]), clRed, Fmt(d.Text.ParaStart(k)).Color);
    end;
  end;
  AssertTrue('the fixture has nested rows', nested > 0);
  AssertTrue('and other text', plain > 0);
  // across cells
  LoadBytes(FixtureFile('re-zh-table.rtf'));
  d := FRich.Document;
  FRich.SelectAll;
  FRich.SelAttributes.Style := [fsBold];
  for k := 0 to d.Text.ParaCount - 1 do
    if d.Text.ParaLength(k) > 0 then
      AssertTrue(Format('cell or not, paragraph %d bold', [k]),
        fsBold in Fmt(d.Text.ParaStart(k)).Style);
  // a cut paragraph's hidden tail
  SetText(StringOfChar('a', CRichMaxParaLayoutChars + 50));
  FRich.SelectAll;
  len := FRich.SelLength;
  FRich.SelAttributes.Style := [fsItalic];
  AssertTrue('the tail formatted', fsItalic in Fmt(CRichMaxParaLayoutChars + 40).Style);
  AssertEquals('the selection kept whole', len, FRich.SelLength);
  FRich.Undo;
  AssertEquals('undone: the selection whole', len, FRich.SelLength);
end;

{ Modified through the control: a write makes it True, an undo back to the saved point
  False, a redo True; a save as RTF sets the point; SaveToStream does not; OnModifiedChange at
  each turn and OnChange never for Modified alone. }
procedure TTyRichEditApiTest.TestTheSavedPointThroughTheControl;
var
  path: string;
begin
  SetText('abc');
  FRich.Modified := False;
  ResetEvents;
  Sel(0, 2);
  FRich.SelAttributes.Style := [fsBold];
  AssertTrue('a write', FRich.Modified);
  AssertEquals('turned once', 1, FModChanges);
  FRich.Undo;
  AssertFalse('undone to the saved point', FRich.Modified);
  AssertEquals('turned back', 2, FModChanges);
  FRich.Redo;
  AssertTrue('redone', FRich.Modified);
  FChanges := 0;
  FRich.Modified := False;
  AssertEquals('Modified alone raises no OnChange', 0, FChanges);
  AssertEquals('it turned', 4, FModChanges);
  FRich.Undo;
  AssertTrue('undone past the new saved point', FRich.Modified);
  FRich.Redo;
  path := TempDir + 'saved.rtf';
  FRich.Undo;
  FRich.SaveToFile(path);
  AssertFalse('saved', FRich.Modified);
  FRich.Redo;
  AssertTrue('redone past the save', FRich.Modified);
  FRich.Undo;
  AssertFalse('back to the save', FRich.Modified);
  FRich.Redo;
  SavedRtf;
  AssertTrue('a stream is no save', FRich.Modified);
  FRich.ClearUndo;
  FRich.Undo;
  AssertTrue('cleared away from it: for good', FRich.Modified);
end;

{ the user's actions do nothing on a read-only (or disabled) control and raise nothing;
  CopyToClipboard and SelectAll work; the document API edits a read-only control. }
procedure TTyRichEditApiTest.TestTheUserActionsRespectReadOnly;
var
  d: TTyRichDocument;
begin
  SetText('abcdef');
  d := FRich.Document;
  Sel(0, 1);
  FRich.SelText := 'X';
  FRich.ReadOnly := True;
  FRich.ClipReset;
  FRich.ClipRtf := '';
  FRich.ClipText := 'pasted';
  FRich.ClipWrites := 0;
  Sel(1, 2);
  ResetEvents;
  FRich.CutToClipboard;
  AssertEquals('Cut: nothing', 'Xbcdef', FRich.Lines[0]);
  AssertEquals('Cut: nothing copied', 0, FRich.ClipWrites);
  FRich.PasteFromClipboard;
  AssertEquals('Paste: nothing', 'Xbcdef', FRich.Lines[0]);
  FRich.ClearSelection;
  AssertEquals('ClearSelection: nothing', 'Xbcdef', FRich.Lines[0]);
  FRich.Undo;
  AssertEquals('Undo: nothing', 'Xbcdef', FRich.Lines[0]);
  AssertEquals('Undo: the step kept', 1, d.UndoDepth);
  AssertEquals('nothing told', 0, FRich.Refused);
  AssertEquals('no OnChange', 0, FChanges);
  FRich.CopyToClipboard;
  AssertEquals('Copy works', 1, FRich.ClipWrites);
  FRich.SelectAll;
  AssertEquals('Select All works', Int64(6), FRich.SelLength);
  // the document API edits regardless
  FRich.SelStart := 0;
  FRich.SelText := 'Q';
  AssertEquals('SelText', 'QXbcdef', FRich.Lines[0]);
  FRich.Lines.Add('more');
  AssertEquals('Lines', 2, FRich.Lines.Count);
  d.Undo;
  FRich.ReadOnly := False;
  FRich.Undo;
  AssertEquals('editable: Undo', 'Xbcdef', FRich.Lines[0]);
  FRich.Redo;
  AssertEquals('editable: Redo', 'QXbcdef', FRich.Lines[0]);
  FRich.ReadOnly := True;
  FRich.Undo;
  FRich.Redo;
  AssertEquals('ReadOnly: no Redo', 'QXbcdef', FRich.Lines[0]);
  // disabled
  FRich.ReadOnly := False;
  FRich.Enabled := False;
  Sel(0, 2);
  FRich.ClearSelection;
  FRich.CutToClipboard;
  FRich.Undo;
  AssertEquals('disabled: nothing', 'QXbcdef', FRich.Lines[0]);
  FRich.Enabled := True;
end;

procedure TTyRichEditApiTest.ActWhileSaving(Sender: TObject; ADone, ATotal: Int64;
  var ACancel: Boolean);
var
  told: Integer;
begin
  Inc(FSaveCalls);
  if FSaveCalls > 1 then Exit;
  told := FRich.Refused;
  try
    case FSaveWhat of
      0: FRich.Undo;
      1: FRich.Redo;
      2: FRich.CutToClipboard;
      3: FRich.PasteFromClipboard;
      4: FRich.ClearSelection;
      5: FRich.SelAttributes.Style := [fsBold];
      6: FRich.SetRangeColor(0, 2, clRed);
      7: FRich.SelText := 'x';
    end;
  except
    on ETyRichEdit do Inc(FSaveRaised);
  end;
  FSaveTold := FRich.Refused - told;
end;

{ While the document is being saved: a user's action is told (EditRefused, the saving reason)
  and raises nothing; a write of the document API raises ETyRichEdit. Nothing changes. }
procedure TTyRichEditApiTest.TestTheTwoKindsWhileSaving;
var
  w, k: Integer;
  before: string;
  st: TMemoryStream;
  sl: TStringList;
begin
  for w := 0 to 7 do
  begin
    // long enough for the text save to report its progress
    sl := TStringList.Create;
    try
      sl.Add('abc');
      sl.Add('def');
      sl.Add('ghi');
      for k := 0 to 39999 do sl.Add('A line of text that the save writes out: ' + IntToStr(k));
      FRich.Lines := sl;
    finally
      sl.Free;
    end;
    FRich.UpdateView;
    ResetEvents;
    FRich.SelStart := 9;
    Chars('k');
    FRich.Undo;
    FRich.Redo;
    if w = 1 then FRich.Undo;
    FRich.ClipReset;
    FRich.ClipRtf := '';
    FRich.ClipText := 'p';
    Sel(0, 2);
    before := Dump(4, True);
    FSaveCalls := 0;
    FSaveRaised := 0;
    FSaveTold := 0;
    FSaveWhat := w;
    FRich.OnSaveProgress := @ActWhileSaving;
    st := TMemoryStream.Create;
    try
      FRich.SaveToStream(st, rfText);
    finally
      st.Free;
      FRich.OnSaveProgress := nil;
    end;
    AssertTrue(Format('way %d: the handler ran', [w]), FSaveCalls > 0);
    if w <= 4 then
    begin
      AssertEquals(Format('way %d (a user''s action): nothing raised', [w]), 0, FSaveRaised);
      AssertEquals(Format('way %d: told once', [w]), 1, FSaveTold);
      AssertEquals(Format('way %d: why', [w]), rsRichEditRefusedSaving, FRich.LastReason);
    end
    else
      AssertEquals(Format('way %d (the document API): raised', [w]), 1, FSaveRaised);
    AssertEquals(Format('way %d: nothing changed', [w]), before, Dump(4, True));
  end;
end;

{ ClearSelection deletes the selection (Delphi's and LCL's meaning), one step; CollapseSelection
  keeps the text. }
procedure TTyRichEditApiTest.TestClearSelectionDeletes;
var
  depth: Integer;
begin
  SetText('abcdef');
  Sel(1, 2);
  depth := FRich.Document.UndoDepth;
  FRich.ClearSelection;
  AssertEquals('deleted', 'adef', FRich.Lines[0]);
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('the caret at the join', Int64(1), FRich.CaretIndex);
  FRich.ClearSelection;
  AssertEquals('nothing selected: nothing', 'adef', FRich.Lines[0]);
  Sel(1, 2);
  FRich.CollapseSelection;
  AssertEquals('collapsed: the text stays', 'adef', FRich.Lines[0]);
  AssertFalse('nothing selected', FRich.HasSelection);
end;

procedure TTyRichEditApiTest.RepaintCase(AScale: Integer);
var
  sl: TStringList;
  i: Integer;
  t: TTyRichText;
  what: string;
begin
  what := Format('scale %d', [AScale]);
  FreeAndNil(FRich);
  if AScale > 1 then TyForceDeviceScaleForTest(AScale, True, False)
  else TyForceDeviceScaleForTest(0, False);
  FPaintScale := AScale;
  FRich := NewProbe;
  sl := TStringList.Create;
  try
    for i := 0 to 59 do sl.Add('Line ' + IntToStr(i) + StringOfChar('x', (i * 5) mod 13));
    FRich.Lines := sl;
  finally
    sl.Free;
  end;
  FRich.UpdateView;
  t := FRich.Document.Text;
  PaintAll;
  // taller
  Sel(t.ParaStart(3), 4);
  FRich.SelAttributes.Size := 30;
  CheckSurface(what + ': a line made taller');
  // shorter again, over two paragraphs
  Sel(t.ParaStart(3), t.ParaStart(5) - t.ParaStart(3));
  FRich.SelAttributes.Size := 6;
  CheckSurface(what + ': lines made shorter');
  FRich.Paragraph.SpaceBefore := 24;
  CheckSurface(what + ': space before');
  FRich.Undo;
  CheckSurface(what + ': undone');
  // a write that changes no height
  Sel(t.ParaStart(8), 3);
  FRich.SelAttributes.Color := clRed;
  CheckSurface(what + ': a colour');
end;

{ The view after a format write that changes heights repaints what changed and moves the
  kept surface below it as an edit does (the one routine that moves the kept surface): pixel
  equal to a full redraw, at
  device scale 1 and 2. }
procedure TTyRichEditApiTest.TestTheRepaintAfterAHeightChange;
begin
  RepaintCase(1);
  RepaintCase(2);
end;

{ The events' final shape: published on TTyRichEdit with their final names and types
  (OnFindProgress is the find's), PlainText published. }
procedure TTyRichEditApiTest.TestTheEventsArePublished;

  procedure Has(const AName, AType: string);
  var
    pi: PPropInfo;
  begin
    pi := GetPropInfo(TTyRichEdit, AName);
    AssertTrue(AName + ': published', pi <> nil);
    AssertEquals(AName + ': its type', AType, pi^.PropType^.Name);
  end;

begin
  Has('OnChange', 'TNotifyEvent');
  Has('OnSelectionChange', 'TNotifyEvent');
  Has('OnModifiedChange', 'TNotifyEvent');
  Has('OnLoadProgress', 'TTyRichProgressEvent');
  Has('OnSaveProgress', 'TTyRichProgressEvent');
  Has('OnEditRefused', 'TTyRichEditRefusedEvent');
  Has('PlainText', 'Boolean');
end;

{ A write over more characters than CopyWaitChars shows the wait cursor meanwhile; a small one
  does not. }
procedure TTyRichEditApiTest.TestTheWaitCursorOverTheThreshold;
begin
  SetText('abcdefghij');
  FRich.SetCopyWait(5);
  FRich.ClipReset;
  Sel(0, 4);
  FRich.SelAttributes.Style := [fsBold];
  AssertEquals('small: no wait', 0, FRich.Waits);
  Sel(0, 8);
  FRich.SelAttributes.Style := [fsItalic];
  AssertEquals('large: the wait cursor', 1, FRich.Waits);
  AssertEquals('and its end', 1, FRich.WaitEnds);
  FRich.SetParaAlignment(0, 10, paCenter);
  AssertEquals('RichMemo''s too', 2, FRich.Waits);
end;

{ A format write does not scroll: the view stays where the application's user left it (a
  toolbar's Bold with the caret scrolled out of view). }
procedure TTyRichEditApiTest.TestAWriteLeavesTheViewWhereItIs;
var
  sl: TStringList;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    for i := 0 to 199 do sl.Add('Line ' + IntToStr(i));
    FRich.Lines := sl;
  finally
    sl.Free;
  end;
  FRich.UpdateView;
  Sel(FRich.Document.Text.ParaStart(150), 3);
  FRich.ScrollToTop;
  FRich.UpdateView;
  AssertEquals('at the top', 0, FRich.TopParagraph);
  FRich.SelAttributes.Style := [fsBold];
  FRich.UpdateView;
  AssertEquals('a character write: the view stays', 0, FRich.TopParagraph);
  FRich.Paragraph.ParaAlign := paraCenter;
  FRich.UpdateView;
  AssertEquals('a paragraph write: the view stays', 0, FRich.TopParagraph);
  AssertTrue('written', fsBold in Fmt(FRich.Document.Text.ParaStart(150)).Style);
end;

procedure WriteFileBytes(const APath: string; const B: TBytes);
var
  f: TFileStream;
begin
  f := TFileStream.Create(APath, fmCreate);
  try
    if Length(B) > 0 then f.WriteBuffer(B[0], Length(B));
  finally
    f.Free;
  end;
end;

function StreamText(AStream: TMemoryStream): RawByteString;
begin
  Result := '';
  SetLength(Result, AStream.Size);
  if AStream.Size > 0 then Move(AStream.Memory^, Result[1], AStream.Size);
end;

{ PlainText is one state with one rule, in three sequences: (i) an asked True that a load
  ended does not force a later load to text; (ii) a text file opened, formatted and saved as
  .rtf is RTF, with its formats; (iii) PlainText := False makes a text-loaded document rich,
  and it saves as RTF. }
procedure TTyRichEditApiTest.TestPlainTextIsOneState;
var
  st: TMemoryStream;
  path: string;
  s: RawByteString;
  b: TBytes;
begin
  // (ii) a text file opened, formatted, saved as notes.rtf: RTF, with the bold
  LoadBytes(RawBytes('a text file'));
  AssertTrue('a text file: plain', FRich.PlainText);
  Sel(0, 1);
  FRich.SelAttributes.Style := [fsBold];
  path := TempDir + 'notes.rtf';
  FRich.SaveToFile(path);
  s := StrOf(FileBytes(path));
  AssertEquals('(ii) RTF under .rtf', '{' + BS + 'rtf1', Copy(s, 1, 6));
  AssertTrue('(ii) the bold went into the file', Pos(BS + 'b ', s) > 0);
  AssertFalse('(ii) an RTF save keeps the document', FRich.Modified);
  AssertTrue('(ii) its source format now', FRich.SourceFormat = rfRtf);
  // (iii) PlainText := False makes a text-loaded document rich, and it saves as RTF
  LoadBytes(RawBytes('a text file'));
  FRich.PlainText := False;
  Sel(0, 1);
  FRich.SelAttributes.Style := [fsBold];
  st := TMemoryStream.Create;
  try
    FRich.SaveToStream(st);
    AssertEquals('(iii) SaveToStream: RTF', '{' + BS + 'rtf1', Copy(StreamText(st), 1, 6));
    st.Clear;
    FRich.Lines.SaveToStream(st);
    AssertEquals('(iii) Lines.SaveToStream: RTF', '{' + BS + 'rtf1', Copy(StreamText(st), 1, 6));
  finally
    st.Free;
  end;
  path := TempDir + 'notes.txt';
  FRich.SaveToFile(path);
  AssertEquals('(iii) .txt: the characters', 'a text file', StrOf(FileBytes(path)));
  AssertTrue('(iii) a rich document saved as text is an export: still Modified', FRich.Modified);
  path := TempDir + 'notes';
  FRich.SaveToFile(path);
  AssertEquals('(iii) no extension: the state says RTF', '{' + BS + 'rtf1',
    Copy(StrOf(FileBytes(path)), 1, 6));
  // (i) an asked True that a load ended does not force a later load to text
  FRich.PlainText := True;
  st := TMemoryStream.Create;
  try
    b := PlainRtf(2);
    st.WriteBuffer(b[0], Length(b));
    st.Position := 0;
    AssertTrue('LoadRichText', FRich.LoadRichText(st));
  finally
    st.Free;
  end;
  AssertFalse('(i) LoadRichText: rich', FRich.PlainText);
  LoadBytes(RawBytes('a text file'));
  AssertTrue('(i) a text file: plain', FRich.PlainText);
  LoadBytes(PlainRtf(2));
  AssertFalse('(i) the RTF file: rich', FRich.PlainText);
  AssertEquals('(i) read as RTF, not as its source', 'Paragraph 0 of the file.', FRich.Lines[0]);
end;

{ The rule for a save without a format: asked text / made by a load / rich, each saved under
  .rtf, under .txt, under a name without an extension and to a stream. }
procedure TTyRichEditApiTest.TestTheSaveRuleWithoutAFormat;
const
  Rtf = '{' + BS + 'rtf1';
var
  kind, target: Integer;
  path, what: string;
  s: RawByteString;
  st: TMemoryStream;
  wantText, wantKept: Boolean;
begin
  for kind := 0 to 2 do
    for target := 0 to 3 do
    begin
      // (an asked True of the round before would read the next file as text)
      FRich.PlainText := False;
      case kind of
        0: begin
             // asked: PlainText := True by code over a formatted rich document
             LoadBytes(PlainRtf(2));
             Sel(0, 3);
             FRich.SelAttributes.Style := [fsBold];
             FRich.PlainText := True;
             what := 'asked';
           end;
        1: begin
             // made by the load of a text file, then formatted
             LoadBytes(RawBytes('Paragraph 0 of the file.'));
             Sel(0, 3);
             FRich.SelAttributes.Style := [fsBold];
             what := 'load-made';
           end;
      else
        begin
          LoadBytes(PlainRtf(2));
          Sel(0, 3);
          FRich.SelAttributes.Style := [fsBold];
          what := 'rich';
        end;
      end;
      AssertTrue(what + ': Modified before the save', FRich.Modified);
      case target of
        0: path := TempDir + 'save' + IntToStr(kind) + '.rtf';
        1: path := TempDir + 'save' + IntToStr(kind) + '.txt';
        2: path := TempDir + 'save' + IntToStr(kind);
      else
        path := '';
      end;
      what := what + ' to ' + IntToStr(target);
      if path <> '' then
      begin
        FRich.SaveToFile(path);
        s := StrOf(FileBytes(path));
      end
      else
      begin
        st := TMemoryStream.Create;
        try
          FRich.SaveToStream(st);
          s := StreamText(st);
        finally
          st.Free;
        end;
      end;
      case kind of
        0: wantText := True;
        1: wantText := target <> 0;
      else
        wantText := target = 1;
      end;
      if wantText then
        AssertEquals(what + ': text', 'Paragraph 0 of the file.', Copy(s, 1, 24))
      else
        AssertEquals(what + ': RTF', Rtf, Copy(s, 1, 6));
      if path <> '' then
      begin
        // RTF keeps any document, text a plain one; a rich document as text is an export
        wantKept := not wantText or (kind <> 2);
        AssertEquals(what + ': Modified after the save', not wantKept, FRich.Modified);
      end
      else
        AssertTrue(what + ': a stream leaves Modified', FRich.Modified);
    end;
end;

{ Lines.LoadFromFile / LoadFromStream inside Lines.BeginUpdate .. EndUpdate is the
  control's load, put off to the update's end - an RTF file is read as RTF. }
procedure TTyRichEditApiTest.TestALinesLoadInsideAnUpdate;
var
  path: string;
  st: TBytesStream;
  raised: Boolean;
begin
  path := TempDir + 'inupdate.rtf';
  WriteFileBytes(path, PlainRtf(3));
  SetText('before');
  FRich.Lines.BeginUpdate;
  try
    FRich.Lines.LoadFromFile(path);
    AssertEquals('not yet: the content stays inside the update', 'before', FRich.Lines[0]);
  finally
    FRich.Lines.EndUpdate;
  end;
  FRich.FinishLoading;
  AssertEquals('read as RTF', 'Paragraph 0 of the file.', FRich.Lines[0]);
  AssertEquals('all of it', 3, FRich.Lines.Count);
  AssertFalse('the file decided: rich', FRich.PlainText);
  AssertEquals('its file', ExpandFileName(path), FRich.SourceFile);
  // a stream the same way; a text file is plain
  SetText('before');
  st := TBytesStream.Create(RawBytes('plain one'));
  try
    FRich.Lines.BeginUpdate;
    try
      FRich.Lines.LoadFromStream(st);
    finally
      FRich.Lines.EndUpdate;
    end;
  finally
    st.Free;
  end;
  AssertEquals('a text stream', 'plain one', FRich.Lines[0]);
  AssertTrue('a text file: plain', FRich.PlainText);
  // a replacement after it wins; a line edit after it is refused, not lost
  FRich.Lines.BeginUpdate;
  try
    FRich.Lines.LoadFromFile(path);
    FRich.Lines.Text := 'replaced';
  finally
    FRich.Lines.EndUpdate;
  end;
  AssertEquals('the later replacement', 'replaced', FRich.Lines[0]);
  raised := False;
  FRich.Lines.BeginUpdate;
  try
    FRich.Lines.LoadFromFile(path);
    try
      FRich.Lines.Add('more');
    except
      on ETyRichEdit do raised := True;
    end;
  finally
    FRich.Lines.EndUpdate;
  end;
  FRich.FinishLoading;
  AssertTrue('a line added after the load: refused', raised);
  AssertEquals('the load', 'Paragraph 0 of the file.', FRich.Lines[0]);
end;

{ Delphi's "default" idioms write the engine's "none of its own" - nothing of the base or
  the theme is frozen into the content or the file. }
procedure TTyRichEditApiTest.TestDelphisDefaultIdiomsWriteNoneOfTheirOwn;
var
  plainId: TTyCharFormatId;
  f: TTyCharFormat;
  s: RawByteString;
  fnt: TFont;
  lightText, darkText: TBGRAPixel;
  names: TStringArray;
  i: Integer;
begin
  SetText('abc def ghi');
  plainId := FRich.Document.RunsOf(0)[0].Format;
  // formatted: a font, a size, bold, a colour, a highlight, superscript
  Sel(0, 3);
  FRich.SelAttributes.Name := 'Courier New';
  FRich.SelAttributes.Size := 14;
  FRich.SelAttributes.Style := [fsBold, fsItalic];
  FRich.SelAttributes.Color := clRed;
  FRich.SelAttributes.BackColor := clYellow;
  FRich.SelAttributes.Subscript := sstSuperscript;
  // Delphi's reset: SelAttributes := DefAttributes
  FRich.SelAttributes.Assign(FRich.DefAttributes);
  f := Fmt(0);
  AssertEquals('no name of its own', '', f.FontName);
  AssertEquals('no size of its own', 0, f.SizeHalfPt);
  AssertTrue('no style', (f.Style = []) and not f.Strike);
  AssertEquals('the automatic colour', clDefault, f.Color);
  AssertEquals('no highlight', clNone, f.HighlightColor);
  AssertTrue('no vertical position', f.VertAlign = vaNone);
  AssertEquals('the very format of text never formatted', plainId,
    FRich.Document.RunsOf(0)[0].Format);
  s := StrOf(SavedRtf);
  AssertEquals('the file has no colour table entry', 0, Pos(BS + 'red', s));
  AssertEquals('...and no colour reference', 0, Pos(BS + 'cf1', s));
  AssertEquals('...nor the theme''s font', 0, Pos(FRich.DefAttributes.Name + ';', s));
  // read: the effective name and size, the automatic colour as clDefault on both sides
  AssertEquals('Name reads what it is shown in', FRich.DefAttributes.Name,
    FRich.SelAttributes.Name);
  AssertEquals('Size too', FRich.DefAttributes.Size, FRich.SelAttributes.Size);
  AssertEquals('automatic: SelAttributes.Color', clDefault, FRich.SelAttributes.Color);
  AssertEquals('...equals DefAttributes.Color', FRich.DefAttributes.Color,
    FRich.SelAttributes.Color);
  AssertEquals('BackColor reads clNone', clNone, FRich.SelAttributes.BackColor);
  // the theme changes and the text follows: it has nothing of its own
  FRich.ColorMode := rcmTheme;   // (the theme's text colour: the theme look's, #385)
  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  // the first built-in theme whose text colour differs between its modes
  for i := 0 to High(names) do
  begin
    FCtl.ThemeName := names[i];
    FCtl.Mode := 'light';
    FRich.UpdateView;
    lightText := FRich.Style.TextColor;
    FCtl.Mode := 'dark';
    FRich.UpdateView;
    darkText := FRich.Style.TextColor;
    if (lightText.red <> darkText.red) or (lightText.green <> darkText.green) then Break;
  end;
  AssertFalse('the theme''s text colour changed with the mode',
    (lightText.red = darkText.red) and (lightText.green = darkText.green) and
    (lightText.blue = darkText.blue));
  AssertEquals('dark: still automatic', clDefault, Fmt(0).Color);
  AssertEquals('dark: still the plain format', plainId, FRich.Document.RunsOf(0)[0].Format);
  AssertEquals('dark: still equal', FRich.DefAttributes.Color, FRich.SelAttributes.Color);
  FCtl.Mode := 'light';
  // Color := clWindowText and BackColor := clWindow are Delphi's "automatic" and "none"
  Sel(4, 3);
  FRich.SelAttributes.Color := clBlue;
  FRich.SelAttributes.BackColor := clYellow;
  FRich.SelAttributes.Color := clWindowText;
  FRich.SelAttributes.BackColor := clWindow;
  AssertEquals('clWindowText: automatic', clDefault, Fmt(4).Color);
  AssertEquals('clWindow: none', clNone, Fmt(4).HighlightColor);
  FRich.SelAttributes.BackColor := clYellow;
  FRich.SelAttributes.BackColor := clDefault;
  AssertEquals('clDefault: none', clNone, Fmt(4).HighlightColor);
  FRich.SelAttributes.Color := clBlue;
  FRich.SelAttributes.Color := clDefault;
  AssertEquals('clDefault: automatic', clDefault, Fmt(4).Color);
  AssertTrue('the plain format again',
    FRich.Document.Formats.CharFormat(plainId).Equals(Fmt(4)));
  // a TFont nobody named: LCL's 'default' is no name
  fnt := TFont.Create;
  try
    AssertTrue('LCL''s default name', fnt.Name = 'default');
    fnt.Size := 12;
    Sel(8, 3);
    FRich.SelAttributes.Assign(fnt);
    AssertEquals('Assign(TFont): no name of its own', '', Fmt(8).FontName);
    AssertEquals('...its size', 24, Fmt(8).SizeHalfPt);
    AssertEquals('...the automatic colour', clDefault, Fmt(8).Color);
    FRich.SelAttributes.Name := 'default';
    AssertEquals('Name := ''default'': none', '', Fmt(8).FontName);
  finally
    fnt.Free;
  end;
  s := StrOf(SavedRtf);
  AssertEquals('no font called default in the file', 0, Pos(' default;', s));
  AssertEquals('no colour table entry', 0, Pos(BS + 'red', s));
  // DefAttributes with a colour of its own reads it
  FRich.DefAttributes.Color := clGreen;
  AssertEquals('the base''s own colour', clGreen, FRich.DefAttributes.Color);
  AssertEquals('automatic text still reads clDefault', clDefault, FRich.SelAttributes.Color);
  FRich.DefAttributes.Color := clWindowText;
  AssertEquals('the base automatic again', clDefault, FRich.DefAttributes.Color);
  AssertEquals('...the control''s font', clDefault, FRich.Font.Color);
  // a negative Height (a TFont's character height) is its absolute value
  Sel(0, 3);
  FRich.SelAttributes.Height := -16;
  AssertEquals('Height -16 at 96: 12 pt', 24, Fmt(0).SizeHalfPt);
end;

{ The default values mean "none of its own" through the RichMemo façade too: a TFont, the
  colours of TFontParams, SetRangeColor. }
procedure TTyRichEditApiTest.TestTheDefaultIdiomsThroughRichMemo;
var
  fnt: TFont;
  p: TTyFontParams;
begin
  SetText('abc def ghi');
  fnt := TFont.Create;
  try
    fnt.Size := 11;
    fnt.Color := clWindowText;
    FRich.SetTextAttributes(0, 3, fnt);
    AssertEquals('a TFont nobody named: no name', '', Fmt(0).FontName);
    AssertEquals('clWindowText: automatic', clDefault, Fmt(0).Color);
    FRich.SetTextAttributes(0, 3, TFont(nil));
    AssertEquals('nil: nothing', 22, Fmt(0).SizeHalfPt);
  finally
    fnt.Free;
  end;
  FRich.SetRangeColor(4, 3, clRed);
  FRich.SetRangeColor(4, 3, clWindowText);
  AssertEquals('SetRangeColor(clWindowText): automatic', clDefault, Fmt(4).Color);
  p := Default(TTyFontParams);
  p.Name := 'default';
  p.Size := 10;
  p.Color := clWindowText;
  p.HasBkClr := True;
  p.BkColor := clWindow;
  FRich.SetTextAttributes(8, 3, p);
  AssertEquals('TFontParams: no name', '', Fmt(8).FontName);
  AssertEquals('TFontParams: automatic', clDefault, Fmt(8).Color);
  AssertEquals('TFontParams: clWindow is no highlight', clNone, Fmt(8).HighlightColor);
  FRich.SetRangeParams(8, 3, [tmm_Name, tmm_Color], 'default', 0, clWindowText, [], []);
  AssertEquals('SetRangeParams: no name', '', Fmt(8).FontName);
  AssertEquals('SetRangeParams: automatic', clDefault, Fmt(8).Color);
end;

{ an assignment to DefAttributes leaves out what the base cannot hold; only the direct
  writes of BackColor and Subscript raise. }
procedure TTyRichEditApiTest.TestAnAssignToTheBaseLeavesWhatItCannotHold;
var
  raised: Boolean;
begin
  SetText('abc');
  Sel(0, 3);
  FRich.SelAttributes.BackColor := clYellow;
  FRich.SelAttributes.Subscript := sstSuperscript;
  FRich.SelAttributes.Size := 15;
  FRich.DefAttributes.Assign(FRich.SelAttributes);
  AssertEquals('the size went into the base', 15, FRich.DefAttributes.Size);
  AssertEquals('no highlight there', clNone, FRich.DefAttributes.BackColor);
  AssertTrue('no vertical position there', FRich.DefAttributes.Subscript = sstNone);
  raised := False;
  try
    FRich.DefAttributes.BackColor := clYellow;
  except
    on ETyRichEdit do raised := True;
  end;
  AssertTrue('a direct write of BackColor raises', raised);
  raised := False;
  try
    FRich.DefAttributes.Subscript := sstSubscript;
  except
    on ETyRichEdit do raised := True;
  end;
  AssertTrue('a direct write of Subscript raises', raised);
end;

{ Delphi's names and meanings - TAlignment, the four one-style Booleans, Subscript,
  Paragraph.ConsistentAttributes. }
procedure TTyRichEditApiTest.TestTheDelphiSurfaceAsTheVcl;
var
  f: TTyCharFormat;
begin
  SetText('abcdef'#10'two'#10'three');
  Sel(0, 1);
  FRich.Paragraph.Alignment := taCenter;
  AssertTrue('taCenter', PFmt(0).Align = paraCenter);
  FRich.Paragraph.Alignment := taRightJustify;
  AssertTrue('taRightJustify', PFmt(0).Align = paraRight);
  AssertTrue('reads taRightJustify', FRich.Paragraph.Alignment = taRightJustify);
  FRich.Paragraph.ParaAlign := paraJustify;
  AssertTrue('justified reads taLeftJustify', FRich.Paragraph.Alignment = taLeftJustify);
  AssertTrue('...and paraJustify through ParaAlign', FRich.Paragraph.ParaAlign = paraJustify);
  FRich.Paragraph.Alignment := taLeftJustify;
  AssertTrue('taLeftJustify', PFmt(0).Align = paraLeft);
  // Bold := True changes bold only; the others as each character has them
  Sel(0, 3);
  FRich.SelAttributes.Italic := True;
  Sel(2, 4);
  FRich.SelAttributes.Underline := True;
  Sel(0, 6);
  FRich.SelAttributes.Bold := True;
  AssertTrue('bold everywhere', (fsBold in Fmt(0).Style) and (fsBold in Fmt(5).Style));
  AssertTrue('italic kept where it was', (fsItalic in Fmt(0).Style) and not (fsItalic in Fmt(4).Style));
  AssertTrue('underline kept where it was', not (fsUnderline in Fmt(0).Style) and (fsUnderline in Fmt(4).Style));
  AssertTrue('reads Bold', FRich.SelAttributes.Bold);
  AssertFalse('caItalic: mixed', caItalic in FRich.SelAttributes.ConsistentAttributes);
  AssertTrue('caBold: the same', caBold in FRich.SelAttributes.ConsistentAttributes);
  FRich.SelAttributes.Italic := False;
  AssertFalse('italic off', fsItalic in Fmt(0).Style);
  AssertTrue('bold stays', fsBold in Fmt(0).Style);
  FRich.SelAttributes.Strikeout := True;
  f := Fmt(1);
  AssertTrue('strike-through', f.Strike);
  AssertTrue('reads Strikeout', FRich.SelAttributes.Strikeout);
  FRich.SelAttributes.Underline := False;
  AssertFalse('underline off', fsUnderline in Fmt(4).Style);
  // Subscript, Delphi's TSubscriptType
  Sel(0, 2);
  FRich.SelAttributes.Subscript := sstSubscript;
  AssertTrue('subscript', Fmt(0).VertAlign = vaSub);
  Sel(0, 4);
  AssertFalse('caSubscript: mixed', caSubscript in FRich.SelAttributes.ConsistentAttributes);
  FRich.SelAttributes.Subscript := sstSuperscript;
  AssertTrue('superscript', FRich.SelAttributes.Subscript = sstSuperscript);
  AssertTrue('caSubscript: the same', caSubscript in FRich.SelAttributes.ConsistentAttributes);
  // Paragraph.ConsistentAttributes
  SetText('one'#10'two'#10'three');
  Sel(0, 9);
  AssertTrue('all the same', FRich.Paragraph.ConsistentAttributes =
    [cpaAlignment, cpaNumbering, cpaFirstIndent, cpaLeftIndent, cpaRightIndent, cpaTabStops]);
  Sel(4, 0);
  FRich.Paragraph.Alignment := taCenter;
  FRich.Paragraph.RightIndent := 10;
  Sel(0, 9);
  AssertTrue('alignment and right indent differ', FRich.Paragraph.ConsistentAttributes =
    [cpaNumbering, cpaFirstIndent, cpaLeftIndent, cpaTabStops]);
  Sel(0, 0);
  FRich.Paragraph.LeftIndent := 5;
  FRich.Paragraph.Tab[0] := 36;
  Sel(0, 9);
  AssertTrue('the offset and the stops too', FRich.Paragraph.ConsistentAttributes =
    [cpaNumbering, cpaFirstIndent]);
  Sel(0, 2);
  AssertTrue('one paragraph: all', FRich.Paragraph.ConsistentAttributes =
    [cpaAlignment, cpaNumbering, cpaFirstIndent, cpaLeftIndent, cpaRightIndent, cpaTabStops]);
end;

{ TabCount := N then Tab[0..N-1] - the one tab idiom that works in Delphi; a read past the
  count gives 0; the file gets the stops in order of position, none at 0. }
procedure TTyRichEditApiTest.TestDelphisTabIdiom;
var
  s: RawByteString;
begin
  SetText('one'#10'two');
  Sel(0, 0);
  AssertEquals('no stops', 0, FRich.Paragraph.TabCount);
  FRich.Paragraph.TabCount := 2;
  AssertEquals('two now', 2, FRich.Paragraph.TabCount);
  AssertEquals('at 0 until set', 0, FRich.Paragraph.Tab[1]);
  FRich.Paragraph.Tab[0] := 72;
  FRich.Paragraph.Tab[1] := 144;
  AssertEquals('first', 1440, PFmt(0).Tabs[0].Position);
  AssertEquals('second', 2880, PFmt(0).Tabs[1].Position);
  AssertEquals('a read past the count', 0, FRich.Paragraph.Tab[31]);
  FRich.Paragraph.TabCount := 1;
  AssertEquals('one left', 1, Length(PFmt(0).Tabs));
  FRich.Paragraph.TabCount := 100;
  AssertEquals('at most Delphi''s 32', CTyMaxTabStops, FRich.Paragraph.TabCount);
  FRich.Paragraph.TabCount := -1;
  AssertEquals('none', 0, FRich.Paragraph.TabCount);
  // out of order and one left at 0: kept as written, the file in order without the 0
  FRich.Paragraph.TabCount := 3;
  FRich.Paragraph.Tab[1] := 72;
  FRich.Paragraph.Tab[0] := 144;
  AssertEquals('kept as written', 2880, PFmt(0).Tabs[0].Position);
  s := StrOf(SavedRtf);
  AssertTrue('the file: in order', Pos(BS + 'tx1440' + BS + 'tx2880', s) > 0);
  AssertEquals('...and no stop at 0', 0, Pos(BS + 'tx0', s));
end;

{ nsBullet / nsNone compile and mean Delphi's; on gives a paragraph without an
  indent WordPad's hanging indent, off takes it back: the plain format again. }
procedure TTyRichEditApiTest.TestNumberingAsDelphiAndWordPad;
var
  plain: TTyParaFormatId;
begin
  SetText('one'#10'two'#10'three');
  plain := FRich.Document.ParaFormatOf(0);
  Sel(0, 5);
  FRich.Paragraph.Numbering := nsBullet;
  AssertTrue('bullets', PFmt(0).List.Kind = lkBullet);
  AssertEquals('the hanging indent: others', CTyListLeftIndent, PFmt(1).LeftIndent);
  AssertEquals('the hanging indent: first', CTyListFirstIndent, PFmt(1).FirstIndent);
  AssertTrue('reads nsBullet', FRich.Paragraph.Numbering = nsBullet);
  FRich.Paragraph.Numbering := lkDecimal;
  AssertTrue('a numbered kind through the same property', PFmt(0).List.Kind = lkDecimal);
  AssertEquals('the indent stays', CTyListLeftIndent, PFmt(0).LeftIndent);
  FRich.Paragraph.Numbering := nsNone;
  AssertEquals('plain again: the very format', plain, FRich.Document.ParaFormatOf(0));
  AssertEquals('...the second too', plain, FRich.Document.ParaFormatOf(1));
  // a paragraph with an indent of its own keeps it when it becomes a list item
  Sel(10, 0);
  FRich.Paragraph.FirstIndent := 18;
  FRich.Paragraph.Numbering := nsBullet;
  AssertEquals('its own indent', 360, PFmt(2).LeftIndent + PFmt(2).FirstIndent);
  // RichMemo's SetParaNumbering follows the same rule
  FRich.SetParaNumbering(0, 0, Default(TTyParaNumbering));
  AssertEquals('RichMemo off on a plain paragraph: nothing', plain, FRich.Document.ParaFormatOf(0));
end;

{ an indent write over paragraphs that differ moves the one meaning written in each and
  keeps the other. }
procedure TTyRichEditApiTest.TestIndentWritesKeepEachParagraphsOwn;
var
  f: TTyParaFormat;
  m: TTyParaMetric;
begin
  SetText('zero'#10'one');
  // paragraph 1: its first line at 36 pt, its other lines at 36 pt
  f := TyDefaultParaFormat;
  f.LeftIndent := 720;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(1, 1, [pffLeftIndent], f));
  Sel(0, 6);
  FRich.Paragraph.LeftIndent := 18;
  AssertEquals('0: its first line stays at 0', 0, PFmt(0).LeftIndent + PFmt(0).FirstIndent);
  AssertEquals('0: its other lines 18 pt from it', 360, PFmt(0).LeftIndent);
  AssertEquals('1: its first line stays at 36 pt', 720, PFmt(1).LeftIndent + PFmt(1).FirstIndent);
  AssertEquals('1: its other lines 18 pt from it', 1080, PFmt(1).LeftIndent);
  FRich.Paragraph.FirstIndent := 36;
  AssertEquals('0: the first line at 36', 720, PFmt(0).LeftIndent + PFmt(0).FirstIndent);
  AssertEquals('0: its offset kept', -360, PFmt(0).FirstIndent);
  AssertEquals('1: the first line at 36', 720, PFmt(1).LeftIndent + PFmt(1).FirstIndent);
  AssertEquals('1: its offset kept', -360, PFmt(1).FirstIndent);
  AssertEquals('one undo step each', 3, FRich.Document.UndoDepth);
  // RichMemo's SetRangeParaParams: only what the mask names, per paragraph
  m := Default(TTyParaMetric);
  m.FirstLine := 5;
  FRich.SetRangeParaParams(0, 6, [pmm_FirstLine], m);
  AssertEquals('FirstLine: the first lines', 100, PFmt(1).LeftIndent + PFmt(1).FirstIndent);
  AssertEquals('FirstLine: the other lines stay', 1080, PFmt(1).LeftIndent);
  AssertEquals('...in each paragraph', 1080, PFmt(0).LeftIndent);
  m.HeadIndent := 2;
  FRich.SetRangeParaParams(0, 6, [pmm_HeadIndent], m);
  AssertEquals('HeadIndent: the other lines', 40, PFmt(1).LeftIndent);
  AssertEquals('HeadIndent: the first line stays', 100, PFmt(1).LeftIndent + PFmt(1).FirstIndent);
  m.TailIndent := 3;
  FRich.SetRangeParaParams(0, 6, [pmm_TailIndent], m);
  AssertEquals('TailIndent alone', 60, PFmt(0).RightIndent);
  AssertEquals('the rest as it was', 40, PFmt(1).LeftIndent);
end;

{ RichMemo's scale (single 1.2), its constants, 0 leaves the spacing alone, and the read
  of an exact spacing written back leaves it as it was. }
procedure TTyRichEditApiTest.TestRichMemosMetricOnItsScale;
var
  m: TTyParaMetric;
  f: TTyParaFormat;
begin
  SetText('one'#10'two');
  InitParaMetric(m);
  AssertEquals('InitParaMetric: single', 1.2, m.LineSpacing, 0.0001);
  AssertEquals('SingleLineSpacing', DefLineSpacing, SingleLineSpacing, 0.0001);
  m.LineSpacing := OneHalfLineSpacing;
  FRich.SetParaMetric(0, 0, m);
  AssertTrue('1.8: one and a half', PFmt(0).LineSpacing = ls15);
  m.LineSpacing := DoubleLineSpacing;
  FRich.SetParaMetric(0, 0, m);
  AssertTrue('2.4: double', PFmt(0).LineSpacing = lsDouble);
  m.LineSpacing := SingleLineSpacing;
  FRich.SetParaMetric(0, 0, m);
  AssertTrue('1.2: single', PFmt(0).LineSpacing = lsSingle);
  // exactly 20 pt: read 0, written back - it stays
  f := TyDefaultParaFormat;
  f.LineSpacing := lsExact;
  f.LineSpacingValue := 400;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(0, 0, [pffLineSpacing], f));
  AssertTrue('read', FRich.GetParaMetric(0, m));
  AssertEquals('an exact spacing reads 0', 0, m.LineSpacing, 0.0001);
  m.SpaceAfter := 6;
  FRich.SetParaMetric(0, 0, m);
  AssertTrue('the idiom: still exactly', PFmt(0).LineSpacing = lsExact);
  AssertEquals('...20 pt', 400, PFmt(0).LineSpacingValue);
  AssertEquals('...the field changed', 120, PFmt(0).SpaceAfter);
  m.LineSpacing := -1;
  FRich.SetRangeParaParams(0, 0, [pmm_LineSpacing], m);
  AssertTrue('less than 0: left alone', PFmt(0).LineSpacing = lsExact);
end;

{ a selection from a paragraph's end over the next paragraph reads the first character a
  write formats - and agrees with ConsistentAttributes. }
procedure TTyRichEditApiTest.TestTheReadIsTheFirstCharacterTheWriteFormats;
begin
  SetText('ab'#10'cd');
  Sel(0, 2);
  FRich.SelAttributes.Bold := True;
  Sel(2, 3);
  AssertFalse('reads cd''s: not bold', FRich.SelAttributes.Bold);
  AssertTrue('and all of it is the same', caBold in FRich.SelAttributes.ConsistentAttributes);
  FRich.SelAttributes.Italic := True;
  AssertFalse('the write formatted nothing of ab', fsItalic in Fmt(1).Style);
  AssertTrue('...but cd', fsItalic in Fmt(3).Style);
  Sel(2, 1);
  AssertTrue('the separator alone: the character before (nothing is formatted)',
    FRich.SelAttributes.Bold);
end;

{ RichMemo's statement is Style + Add - Remove: a style in both sets ends up off. }
procedure TTyRichEditApiTest.TestAStyleInBothSetsGoes;
begin
  SetText('abc');
  FRich.SetRangeParams(0, 3, [tmm_Styles], '', 0, clDefault, [fsBold, fsItalic], []);
  FRich.SetRangeParams(0, 3, [tmm_Styles], '', 0, clDefault, [fsBold], [fsBold]);
  AssertFalse('in both: off', fsBold in Fmt(1).Style);
  AssertTrue('the other kept', fsItalic in Fmt(1).Style);
end;

{ the RichMemo methods provided now. }
procedure TTyRichEditApiTest.TestTheSmallerRichMemoMethods;
var
  rs, rl, ps, pl: TTyRichPos;
  r: TTyParaRange;
  depth: Integer;
  tl: TTyTabStopList;
  fp: TTyFontParams;
  n: TTyParaNumbering;
begin
  SetText('abcdef'#10'gh');
  FRich.SetRangeColor(2, 2, clRed);
  AssertTrue('style range', FRich.GetStyleRange(3, rs, rl));
  AssertEquals('its start', 2, rs);
  AssertEquals('its length', 2, rl);
  AssertTrue('before it', FRich.GetStyleRange(0, rs, rl));
  AssertEquals('from 0', 0, rs);
  AssertEquals('two', 2, rl);
  AssertFalse('outside', FRich.GetStyleRange(100, rs, rl));
  AssertTrue('para range', FRich.GetParaRange(3, r));
  AssertEquals('start', 0, r.start);
  AssertEquals('without the break', 6, r.lengthNoBr);
  AssertEquals('with it', 7, r.length);
  AssertTrue('the last', FRich.GetParaRange(8, ps, pl));
  AssertEquals('the last: start', 7, ps);
  AssertEquals('the last: no break', 2, pl);
  AssertEquals('GetText', 'cde', FRich.GetText(2, 3));
  AssertTrue('GetUText', FRich.GetUText(5, 3) = UnicodeString('f' + sLineBreak + 'g'));
  // InDelText: one undo step, the format of the first character replaced
  Sel(8, 0);
  depth := FRich.Document.UndoDepth;
  AssertEquals('inserted', 3, FRich.InDelText('XYZ', 2, 2));
  AssertEquals('replaced', 'abXYZef', FRich.Lines[0]);
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('in the replaced text''s format', clRed, Fmt(3).Color);
  AssertEquals('the caret followed the text', 9, FRich.SelStart);
  FRich.Undo;
  AssertEquals('undone', 'abcdef', FRich.Lines[0]);
  AssertEquals('UTF-8 in, characters out', 2, FRich.InDelText(#$E4#$B8#$AD#$E6#$96#$87, 0, 0));
  FRich.ReadOnly := True;
  AssertEquals('the document API: not ReadOnly''s', 0, FRich.InDelText('', 0, 2));
  AssertEquals('deleted regardless', 'abcdef', FRich.Lines[0]);
  FRich.ReadOnly := False;
  FRich.ZoomFactor := 1.5;
  AssertEquals('ZoomFactor', 150, FRich.Zoom);
  AssertEquals('read', 1.5, FRich.ZoomFactor, 0.0001);
  FRich.ZoomFactor := 1;
  Sel(0, 0);
  FRich.SetSelLengthFor(#$E4#$B8#$AD'a');
  AssertEquals('SetSelLengthFor: characters', 2, FRich.SelLength);
  // the records
  InitFontParams(fp);
  AssertEquals('InitFontParams', 0, fp.Size);
  InitParaNumbering(n);
  AssertTrue('InitParaNumbering', n.Style = pnNone);
  InitTabStopList(tl);
  AssertEquals('InitTabStopList', 0, tl.Count);
  tl.Count := 1;
  SetLength(tl.Tabs, 1);
  tl.Tabs[0].Offset := 36;
  tl.Tabs[0].Align := tabWordBar;
  FRich.SetParaTabs(0, 0, tl);
  AssertTrue('a bar tab is a left stop', PFmt(0).Tabs[0].Align = ttaLeft);
end;

{ ConsistentAttributes is remembered for (selection, content) and bounded by its budget -
  counts of what a read parses on a lazily read file, never a time. }
procedure TTyRichEditApiTest.TestConsistentAttributesIsBoundedAndRemembered;
var
  acc: TConsAccess;
  load: TTyRtfLoad;
  p0, p1, maxInterval: Int64;
  walks, i: Integer;
  a: TTyRichConsistentAttributes;
  pa: TTyRichConsistentParaAttributes;
begin
  acc := TConsAccess(FRich);
  LoadBytes(PlainRtf(20000));
  load := TyRichRtfLoadOf(FRich.Document);
  AssertTrue('read lazily', load <> nil);
  maxInterval := 0;
  for i := 0 to load.IntervalCount - 2 do
    maxInterval := Math.Max(maxInterval, load.IntervalStart(i + 1) - load.IntervalStart(i));
  AssertTrue('more than one interval', load.IntervalCount > 4);
  acc.ConsistencyBudgetBytes := 2 * maxInterval;
  // Select All and a read: at most the budget parsed (a parse begun is finished)
  FRich.SelectAll;
  p0 := load.ParsedBytes;
  walks := acc.ConsistencyWalks;
  a := FRich.SelAttributes.ConsistentAttributes;
  p1 := load.ParsedBytes;
  AssertTrue('parsed within the budget and one interval',
    p1 - p0 <= acc.ConsistencyBudgetBytes + 2 * maxInterval);
  AssertTrue('the file is all plain, but the walk was cut: reported mixed (a lower bound)',
    a = []);
  AssertEquals('one walk', walks + 1, acc.ConsistencyWalks);
  // a second read parses nothing and walks nothing
  a := FRich.SelAttributes.ConsistentAttributes;
  AssertEquals('second read: nothing parsed', p1, load.ParsedBytes);
  AssertEquals('second read: no walk', walks + 1, acc.ConsistencyWalks);
  // the paragraphs' answer: the same bound
  p0 := load.ParsedBytes;
  AssertTrue('Paragraph: cut too', FRich.Paragraph.ConsistentAttributes = []);
  AssertTrue('Paragraph: within the budget',
    load.ParsedBytes - p0 <= acc.ConsistencyBudgetBytes + 2 * maxInterval);
  p0 := load.ParsedBytes;
  pa := FRich.Paragraph.ConsistentAttributes;
  AssertTrue('Paragraph, second read: the same', pa = []);
  AssertEquals('Paragraph, second read: nothing parsed', p0, load.ParsedBytes);
  // a small selection answers exactly
  Sel(FRich.Document.Text.ParaStart(10000), 200);
  AssertTrue('a small selection: exact', FRich.SelAttributes.ConsistentAttributes =
    [Low(TTyRichConsistentAttribute)..High(TTyRichConsistentAttribute)]);
  // the paragraph budget, on a document whose values are all there
  SetText('');
  FRich.Lines.BeginUpdate;
  try
    for i := 0 to 99 do FRich.Lines.Add('line ' + IntToStr(i));
  finally
    FRich.Lines.EndUpdate;
  end;
  acc.ConsistencyBudgetWork := 10;
  FRich.SelectAll;
  AssertTrue('past the paragraphs'' budget: a lower bound', FRich.SelAttributes.ConsistentAttributes = []);
  AssertTrue('Paragraph too', FRich.Paragraph.ConsistentAttributes = []);
  Sel(0, 30);
  AssertTrue('within it: exact', caBold in FRich.SelAttributes.ConsistentAttributes);
  // a change of the content asks again
  acc.ConsistencyBudgetWork := CRichConsistWork;
  FRich.SelectAll;
  walks := acc.ConsistencyWalks;
  AssertTrue('all the same', caBold in FRich.SelAttributes.ConsistentAttributes);
  Sel(0, 2);
  FRich.SelAttributes.Bold := True;
  FRich.SelectAll;
  AssertFalse('after a write: mixed', caBold in FRich.SelAttributes.ConsistentAttributes);
  AssertEquals('two walks', walks + 2, acc.ConsistencyWalks);
end;

procedure TModWitness.ModChanged(Sender: TObject);
var
  st: TBytesStream;
begin
  Inc(Calls);
  SeenChanges := Changes^;
  SeenCaret := Rich.CaretIndex;
  if Load then
  begin
    Load := False;
    st := TBytesStream.Create(RawBytes('loaded'));
    try
      Rich.LoadFromStream(st);
    finally
      st.Free;
    end;
  end;
end;

procedure TToolbarEcho.SelChanged(Sender: TObject);
begin
  // a spin edit and a check box set from what they show (mixed: the box is greyed, no write)
  Rich.SelAttributes.Size := Rich.SelAttributes.Size;
  Rich.SelAttributes.Name := Rich.SelAttributes.Name;
  if caBold in Rich.SelAttributes.ConsistentAttributes then
    Rich.SelAttributes.Bold := Rich.SelAttributes.Bold;
end;

{ a write of the value the text already has is no undo step, no OnChange, not
  Modified; a range wholly inside a nested-table row is none
  either. }
procedure TTyRichEditApiTest.TestAWriteOfWhatIsThereIsNoStep;
var
  depth, i: Integer;
  echo: TToolbarEcho;
begin
  SetText('abc def'#10'ghi');
  Sel(0, 3);
  FRich.SelAttributes.Bold := True;
  FRich.Modified := False;
  depth := FRich.Document.UndoDepth;
  ResetEvents;
  // bold over bold
  FRich.SelAttributes.Bold := True;
  FRich.SelAttributes.Style := [fsBold];
  FRich.Paragraph.Alignment := taLeftJustify;
  AssertEquals('no step', depth, FRich.Document.UndoDepth);
  AssertEquals('no OnChange', 0, FChanges);
  AssertFalse('not Modified', FRich.Modified);
  AssertEquals('no OnModifiedChange', 0, FModChanges);
  // a toolbar that writes back in OnSelectionChange; three selection changes
  echo := TToolbarEcho.Create;
  try
    echo.Rich := FRich;
    FRich.OnSelectionChange := @echo.SelChanged;
    for i := 0 to 2 do Sel(i * 2, 3);
  finally
    FRich.OnSelectionChange := @SelChanged;
    echo.Free;
  end;
  AssertEquals('B11: no step', depth, FRich.Document.UndoDepth);
  AssertFalse('B11: not Modified', FRich.Modified);
  // the redo steps stay
  FRich.Undo;
  AssertTrue('a redo step', FRich.Document.RedoDepth = 1);
  Sel(0, 3);
  FRich.SelAttributes.Bold := False;
  AssertEquals('the redo step is still there', 1, FRich.Document.RedoDepth);
  // a range wholly inside a row that holds a nested table: nothing changes, no step
  LoadBytes(FixtureFile('word-table-merged.rtf'));
  for i := 0 to FRich.Document.Text.ParaCount - 1 do
    if (FRich.Document.CellAt(i) <> nil) and FRich.Document.CellAt(i).Row.HoldsNestedTable and
      (FRich.Document.Text.ParaLength(i) > 0) then
    begin
      Sel(FRich.Document.Text.ParaStart(i), 1);
      depth := FRich.Document.UndoDepth;
      ResetEvents;
      FRich.SelAttributes.Color := clRed;
      AssertEquals('inside a nested row: no step', depth, FRich.Document.UndoDepth);
      AssertEquals('...no OnChange', 0, FChanges);
      AssertFalse('...not Modified', FRich.Modified);
      Exit;
    end;
  Fail('the fixture has a nested row');
end;

{ OnModifiedChange comes after the edit's own reports - the caret placed, OnChange made;
  a handler that loads a document is not taken for the edit. }
procedure TTyRichEditApiTest.TestOnModifiedChangeAfterTheEdit;
var
  w: TModWitness;
begin
  SetText('abc');
  w := TModWitness.Create;
  try
    w.Rich := FRich;
    w.Changes := @FChanges;
    FRich.OnModifiedChange := @w.ModChanged;
    FRich.SelStart := 3;
    ResetEvents;
    Chars('x');
    AssertEquals('told once', 1, w.Calls);
    AssertEquals('after the caret was placed', 4, w.SeenCaret);
    AssertEquals('after OnChange', 1, w.SeenChanges);
    // a format write and an undo: the same order
    FRich.Modified := False;
    w.Calls := 0;
    Sel(0, 2);
    ResetEvents;
    FRich.SelAttributes.Bold := True;
    AssertEquals('a write: told after its OnChange', 1, w.SeenChanges);
    // a handler that loads a document
    FRich.Modified := False;
    w.Load := True;
    Sel(1, 0);
    Chars('y');
    AssertEquals('the load the handler made stands', 'loaded', FRich.Lines[0]);
    AssertEquals('one line', 1, FRich.Lines.Count);
  finally
    FRich.OnModifiedChange := @ModChanged;
    w.Free;
  end;
end;

{ BeginEdit .. EndEdit make several writes one undo step, whose undo puts back the
  selection there was at BeginEdit; one OnChange. }
procedure TTyRichEditApiTest.TestBeginEditMakesOneStep;
var
  depth: Integer;
begin
  SetText('one two'#10'three');
  FRich.SelStart := 5;
  depth := FRich.Document.UndoDepth;
  ResetEvents;
  FRich.BeginEdit;
  try
    FRich.Paragraph.Alignment := taCenter;
    FRich.Paragraph.SpaceAfter := 6;
    Sel(0, 3);
    FRich.SelAttributes.Bold := True;
    FRich.BeginEdit;
    FRich.SelAttributes.Size := 15;
    FRich.EndEdit;
    AssertEquals('nothing reported inside', 0, FChanges);
  finally
    FRich.EndEdit;
  end;
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('one OnChange', 1, FChanges);
  AssertTrue('written', fsBold in Fmt(1).Style);
  AssertTrue('...all of it', PFmt(0).Align = paraCenter);
  AssertEquals('the selection stays', 0, FRich.SelStart);
  AssertEquals('...as it was set', 3, FRich.SelLength);
  FRich.Undo;
  AssertTrue('undone at once', PFmt(0).Align = paraLeft);
  AssertFalse('...the bold too', fsBold in Fmt(1).Style);
  AssertEquals('the caret back where BeginEdit found it', 5, FRich.SelStart);
  AssertEquals('...nothing selected', 0, FRich.SelLength);
  // nothing written: no step
  FRich.BeginEdit;
  FRich.EndEdit;
  AssertEquals('an empty block: no step', depth, FRich.Document.UndoDepth);
  try
    FRich.EndEdit;
    Fail('EndEdit without BeginEdit');
  except
    on ETyRichEdit do ;
  end;
end;

{ CanUndo / CanRedo answer for the user, as CanPaste. }
procedure TTyRichEditApiTest.TestCanUndoAnswersForTheUser;
begin
  SetText('abc');
  FRich.SelStart := 3;
  Chars('x');
  AssertTrue('a step', FRich.CanUndo);
  FRich.ReadOnly := True;
  AssertFalse('ReadOnly: the user cannot undo', FRich.CanUndo);
  AssertTrue('...the document can', FRich.Document.CanUndo);
  FRich.ReadOnly := False;
  FRich.Undo;
  AssertTrue('a redo', FRich.CanRedo);
  FRich.ReadOnly := True;
  AssertFalse('ReadOnly: no redo for the user', FRich.CanRedo);
  FRich.ReadOnly := False;
end;

{ a descendant's door of the API kind - not refused by ReadOnly, the selection kept. }
procedure TTyRichEditApiTest.TestADescendantsApiDoor;
var
  f: TTyCharFormat;
  depth: Integer;
begin
  SetText('abcdef');
  Sel(1, 2);
  FRich.ReadOnly := True;
  depth := FRich.Document.UndoDepth;
  ResetEvents;
  f := TyDefaultCharFormat;
  f.Color := clRed;
  TConsAccess(FRich).RunApiCommand(TTyRichSetCharFormat.Create(TyRichRange(3, 2), [cffColor], f), 2);
  FRich.ReadOnly := False;
  AssertEquals('written regardless of ReadOnly', clRed, Fmt(3).Color);
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('one OnChange', 1, FChanges);
  AssertEquals('the selection kept', 1, FRich.SelStart);
  AssertEquals('...its length', 2, FRich.SelLength);
end;

{ a picture pasted with a pending format takes it, once. }
procedure TTyRichEditApiTest.TestThePendingFormatWithAPastedPicture;
var
  pic: TBGRABitmap;
  st: TBytesStream;
  w: TBGRAWriterPNG;
begin
  SetText('ab');
  FRich.SelStart := 1;
  FRich.SelAttributes.Bold := True;
  FRich.SelAttributes.Color := clRed;
  pic := TBGRABitmap.Create(20, 10, BGRA(10, 120, 200, 255));
  st := TBytesStream.Create;
  w := TBGRAWriterPNG.Create;
  try
    pic.SaveToStream(st, w);
    FRich.ClipReset;
    FRich.ClipPicture := Copy(st.Bytes, 0, st.Size);
    FRich.ClipPictureKind := rikPng;
  finally
    w.Free;
    st.Free;
    pic.Free;
  end;
  FRich.PasteFromClipboard;
  FRich.ClipPicture := nil;
  AssertEquals('a picture went in', 3, FRich.Document.Text.Length);
  AssertTrue('the picture in the pending format: bold', fsBold in Fmt(1).Style);
  AssertEquals('...red', clRed, Fmt(1).Color);
  AssertFalse('the text before it is not', fsBold in Fmt(0).Style);
end;

{ PlainText := True asked by code holds for every load after it, not for the first only
  - a load the asked True read as text decided nothing from its file. It ends with
  PlainText := False or with a load whose format came from elsewhere (an explicit format). }
procedure TTyRichEditApiTest.TestAnAskedPlainTextHoldsForEveryLoad;
var
  path, saved: string;
  i: Integer;
  st: TBytesStream;
begin
  path := TempDir + 'asked.rtf';
  WriteFileBytes(path, PlainRtf(2));
  FRich.PlainText := True;
  for i := 1 to 3 do
  begin
    FRich.LoadFromFile(path);
    FRich.FinishLoading;
    AssertTrue('load ' + IntToStr(i) + ': still plain', FRich.PlainText);
    AssertEquals('load ' + IntToStr(i) + ': read as text', '{' + BS + 'rtf1', Copy(FRich.Lines[0], 1, 6));
  end;
  // the other two loads without a format, after those
  FRich.Lines.LoadFromFile(path);
  FRich.FinishLoading;
  AssertEquals('Lines.LoadFromFile: text', '{' + BS + 'rtf1', Copy(FRich.Lines[0], 1, 6));
  st := TBytesStream.Create(PlainRtf(2));
  try
    FRich.LoadFromStream(st);
  finally
    st.Free;
  end;
  FRich.FinishLoading;
  AssertEquals('LoadFromStream: text', '{' + BS + 'rtf1', Copy(FRich.Lines[0], 1, 6));
  AssertTrue('after five loads: plain', FRich.PlainText);
  // a save without a format still writes text, whatever the extension
  saved := TempDir + 'x.rtf';
  FRich.SaveToFile(saved);
  // (the text is the file's source: saved as text it is the file again, as RTF it is not)
  AssertTrue('SaveToFile(x.rtf): text, the file byte for byte',
    SameBytes(PlainRtf(2), FileBytes(saved)));
  // an explicit format ends the asking: the next load goes by its file
  st := TBytesStream.Create(PlainRtf(2));
  try
    FRich.LoadFromStream(st, rfRtf);
  finally
    st.Free;
  end;
  FRich.FinishLoading;
  AssertFalse('an explicit rfRtf: rich', FRich.PlainText);
  FRich.LoadFromFile(path);
  FRich.FinishLoading;
  AssertEquals('then by its file: RTF', 'Paragraph 0 of the file.', FRich.Lines[0]);
  // PlainText := False ends it too
  FRich.PlainText := True;
  FRich.LoadFromFile(path);
  FRich.FinishLoading;
  AssertEquals('asked again: text', '{' + BS + 'rtf1', Copy(FRich.Lines[0], 1, 6));
  FRich.PlainText := False;
  FRich.LoadFromFile(path);
  FRich.FinishLoading;
  AssertEquals('PlainText := False: by its file again', 'Paragraph 0 of the file.', FRich.Lines[0]);
  AssertFalse('rich', FRich.PlainText);
end;

{ An asked PlainText through the form file: a control whose PlainText was stored True loads
  two files in a
  row as text. }
procedure TTyRichEditApiTest.TestAStoredPlainTextHoldsForEveryLoad;
var
  ws: TMemoryStream;
  r2: TEditProbe;
  path: string;
begin
  path := TempDir + 'stored.rtf';
  WriteFileBytes(path, PlainRtf(2));
  FRich.PlainText := True;
  ws := TMemoryStream.Create;
  r2 := NewProbe;
  try
    ws.WriteComponent(FRich);
    ws.Position := 0;
    ws.ReadComponent(r2);
    AssertTrue('read back: plain', r2.PlainText);
    r2.LoadFromFile(path);
    r2.FinishLoading;
    AssertEquals('the first file: text', '{' + BS + 'rtf1', Copy(r2.Lines[0], 1, 6));
    r2.LoadFromFile(path);
    r2.FinishLoading;
    AssertEquals('the second file: text', '{' + BS + 'rtf1', Copy(r2.Lines[0], 1, 6));
    AssertTrue('still plain', r2.PlainText);
  finally
    r2.Free;
    ws.Free;
  end;
end;

{ a block groups writes into one undo step; it does not change what each write does.
  The same lines of code, run outside a block, inside one and inside nested ones, give the
  same document and the same selection; the block reports once and puts the selection back
  (before: the outermost BeginEdit's; after: the outermost EndEdit's). }
procedure TTyRichEditApiTest.TestABlockDoesNotChangeWhatAWriteDoes;
const
  Cases = 6;

  procedure Writes(ACase, AMode: Integer);
  begin
    case ACase of
      0: begin
           // two writes in a row: the second goes behind the first
           FRich.SelStart := 1;
           FRich.SelText := 'Hello';
           if AMode = 2 then FRich.BeginEdit;
           FRich.SelText := ' World';
           if AMode = 2 then FRich.EndEdit;
         end;
      1: begin
           // the second sequence: the caret behind the text, so the bold is the typing format
           Sel(0, 3);
           FRich.SelText := 'A longer text';
           FRich.SelAttributes.Bold := True;
           FRich.SelText := '!';
         end;
      2: begin
           // a line inserted before the selection moves it; what replaces it goes there
           Sel(5, 2);
           FRich.Lines.Insert(0, 'new line');
           FRich.SelText := 'X';
         end;
      3: begin
           // a line rewritten under the selection and at its end
           Sel(5, 2);
           FRich.Lines[1] := 'DEFGH';
           FRich.SelAttributes.Italic := True;
           Sel(7, 0);
           FRich.Lines[1] := 'de';
           FRich.SelText := 'Q';
         end;
      4: begin
           // a format write keeps the selection; edits and lines after it
           Sel(0, 2);
           FRich.SelAttributes.Bold := True;
           FRich.SelText := 'Z';
           FRich.Lines.Add('end');
           if AMode = 2 then FRich.BeginEdit;
           FRich.SelText := 'Y';
           FRich.Lines.Delete(0);
           if AMode = 2 then FRich.EndEdit;
           FRich.SelText := 'W';
         end;
      5: begin
           // the RichMemo replacement before the selection, then typing over it
           Sel(5, 1);
           FRich.InDelText('12345', 0, 2);
           FRich.SelText := 'R';
         end;
    end;
  end;

  function RunCase(ACase, AMode: Integer): string;
  begin
    SetText('abc'#10'def'#10'ghi');
    FRich.SelStart := 2;
    if AMode > 0 then FRich.BeginEdit;
    try
      Writes(ACase, AMode);
    finally
      if AMode > 0 then FRich.EndEdit;
    end;
    Result := Dump + ' sel ' + IntToStr(FRich.SelStart) + '/' + IntToStr(FRich.SelLength);
  end;

var
  k, depth: Integer;
  outside, inside, nested, after: string;
  s0, l0: TTyRichPos;
begin
  for k := 0 to Cases - 1 do
  begin
    outside := RunCase(k, 0);
    inside := RunCase(k, 1);
    AssertEquals('case ' + IntToStr(k) + ': inside a block as outside', outside, inside);
    nested := RunCase(k, 2);
    AssertEquals('case ' + IntToStr(k) + ': nested blocks as outside', outside, nested);
  end;
  // the first sequence in words
  SetText('abc');
  FRich.BeginEdit;
  try
    FRich.SelStart := 1;
    FRich.SelText := 'Hello';
    FRich.SelText := ' World';
  finally
    FRich.EndEdit;
  end;
  AssertEquals('aHello Worldbc', FRich.Lines[0]);
  AssertEquals('the caret behind the text', 12, FRich.SelStart);
  // one step, reported once; its undo and redo put back the selections of the block's ends
  SetText('abc'#10'def'#10'ghi');
  FRich.SelStart := 2;
  depth := FRich.Document.UndoDepth;
  ResetEvents;
  FRich.BeginEdit;
  try
    Writes(4, 1);
    AssertEquals('nothing reported inside: OnChange', 0, FChanges);
    AssertEquals('...OnSelectionChange', 0, FSelChanges);
  finally
    FRich.EndEdit;
  end;
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('one OnChange', 1, FChanges);
  AssertEquals('one OnSelectionChange', 1, FSelChanges);
  after := Dump;
  s0 := FRich.SelStart;
  l0 := FRich.SelLength;
  FRich.Undo;
  AssertEquals('undone whole', 'abc', FRich.Lines[0]);
  AssertEquals('the selection at BeginEdit', 2, FRich.SelStart);
  AssertEquals('...nothing selected', 0, FRich.SelLength);
  FRich.Redo;
  AssertEquals('redone', after, Dump);
  AssertEquals('the selection at EndEdit', s0, FRich.SelStart);
  AssertEquals('...its length', l0, FRich.SelLength);
  // a block that only selects: no step, its one OnSelectionChange at EndEdit
  ResetEvents;
  depth := FRich.Document.UndoDepth;
  FRich.BeginEdit;
  try
    Sel(1, 1);
    AssertEquals('a selection inside: not reported yet', 0, FSelChanges);
  finally
    FRich.EndEdit;
  end;
  AssertEquals('...reported at EndEdit', 1, FSelChanges);
  AssertEquals('...no step', depth, FRich.Document.UndoDepth);
end;

{ Delphi code brackets its writes with Lines.BeginUpdate against flicker. Inside it, inside
  the document's own update and inside both with BeginEdit nested, the control's own writes
  move the selection as they do outside: the same lines of code give the same document,
  formats and selection; the update reports at its end. }
procedure TTyRichEditApiTest.TestAnUpdateDoesNotChangeWhatAWriteDoes;
const
  Cases = 6;
  // 1 Lines.BeginUpdate, 2 Document.BeginUpdate, 3 Lines.BeginUpdate with BeginEdit inside,
  // 4 BeginEdit with Document.BeginUpdate inside
  Modes = 4;

  procedure Writes(ACase: Integer);
  begin
    case ACase of
      0: begin
           FRich.SelStart := 1;
           FRich.SelText := 'Hello';
           FRich.SelText := ' World';
         end;
      1: begin
           Sel(0, 3);
           FRich.SelText := 'A longer text';
           FRich.SelAttributes.Bold := True;
           FRich.SelText := '!';
         end;
      2: begin
           Sel(5, 2);
           FRich.Lines.Insert(0, 'new line');
           FRich.SelText := 'X';
         end;
      3: begin
           Sel(5, 2);
           FRich.Lines[1] := 'DEFGH';
           FRich.SelAttributes.Italic := True;
           Sel(7, 0);
           FRich.Lines[1] := 'de';
           FRich.SelText := 'Q';
         end;
      4: begin
           Sel(0, 2);
           FRich.SelAttributes.Bold := True;
           FRich.SelText := 'Z';
           FRich.Lines.Add('end');
           FRich.SelText := 'Y';
           FRich.Lines.Delete(0);
           FRich.SelText := 'W';
         end;
      5: begin
           Sel(5, 1);
           FRich.InDelText('12345', 0, 2);
           FRich.SelText := 'R';
         end;
    end;
  end;

  function RunCase(ACase, AMode: Integer): string;
  begin
    SetText('abc'#10'def'#10'ghi');
    FRich.SelStart := 2;
    case AMode of
      1: FRich.Lines.BeginUpdate;
      2: FRich.Document.BeginUpdate;
      3: begin
           FRich.Lines.BeginUpdate;
           FRich.BeginEdit;
         end;
      4: begin
           FRich.BeginEdit;
           FRich.Document.BeginUpdate;
         end;
    end;
    try
      Writes(ACase);
    finally
      case AMode of
        1: FRich.Lines.EndUpdate;
        2: FRich.Document.EndUpdate;
        3: begin
             FRich.EndEdit;
             FRich.Lines.EndUpdate;
           end;
        4: begin
             FRich.Document.EndUpdate;
             FRich.EndEdit;
           end;
      end;
    end;
    Result := Dump + ' sel ' + IntToStr(FRich.SelStart) + '/' + IntToStr(FRich.SelLength);
  end;

var
  k, m: Integer;
  outside: string;
begin
  for k := 0 to Cases - 1 do
  begin
    outside := RunCase(k, 0);
    for m := 1 to Modes do
      AssertEquals('case ' + IntToStr(k) + ', bracket ' + IntToStr(m) + ': as outside',
        outside, RunCase(k, m));
  end;
  // the two sequences in words
  SetText('abc');
  FRich.Lines.BeginUpdate;
  try
    FRich.SelStart := 1;
    FRich.SelText := 'Hello';
    FRich.SelText := ' World';
  finally
    FRich.Lines.EndUpdate;
  end;
  AssertEquals('Lines.BeginUpdate: the two writes in order', 'aHello Worldbc', FRich.Lines[0]);
  AssertEquals('...the caret behind the text', 12, FRich.SelStart);
  SetText('abcdef');
  FRich.Document.BeginUpdate;
  try
    Sel(0, 3);
    FRich.SelText := 'A longer text';
    FRich.SelAttributes.Bold := True;
  finally
    FRich.Document.EndUpdate;
  end;
  AssertEquals('Document.BeginUpdate: the text', 'A longer textdef', FRich.Lines[0]);
  AssertEquals('...the caret behind it', 13, FRich.SelStart);
  AssertEquals('...nothing selected', 0, FRich.SelLength);
  AssertFalse('...and no character made bold', fsBold in Fmt(0).Style);
  AssertFalse('...not the stale third either', fsBold in Fmt(2).Style);
  // reported once, at the update's end
  SetText('abc');
  ResetEvents;
  FRich.Lines.BeginUpdate;
  try
    FRich.SelStart := 1;
    FRich.SelText := 'Hello';
    FRich.SelText := ' World';
    AssertEquals('nothing reported inside: OnChange', 0, FChanges);
  finally
    FRich.Lines.EndUpdate;
  end;
  AssertEquals('one OnChange at the end', 1, FChanges);
  { What each bracket holds back. BeginEdit holds both reports to its end; Lines.BeginUpdate
    and the document's own update hold back OnChange and the repaint, and a selection set
    inside them is reported at once - as Delphi reports a selection change inside its
    anti-flicker bracket. }
  for m := 1 to 3 do
  begin
    SetText('abc');
    ResetEvents;
    case m of
      1: FRich.Lines.BeginUpdate;
      2: FRich.Document.BeginUpdate;
      3: FRich.BeginEdit;
    end;
    try
      FRich.SelStart := 1;
      if m = 3 then
        AssertEquals('BeginEdit: a selection set inside is held back', 0, FSelChanges)
      else
        AssertEquals('bracket ' + IntToStr(m) + ': a selection set inside is reported at once',
          1, FSelChanges);
      FRich.SelLength := 1;
      FRich.CaretPos := Point(2, 0);
      FRich.CaretIndex := 3;
      FRich.SelText := 'Hello';
      AssertEquals('bracket ' + IntToStr(m) + ': OnChange held back', 0, FChanges);
      if m = 3 then
        AssertEquals('BeginEdit: still nothing reported', 0, FSelChanges)
      else
        AssertEquals('bracket ' + IntToStr(m) + ': each setter reported, the write not',
          4, FSelChanges);
    finally
      case m of
        1: FRich.Lines.EndUpdate;
        2: FRich.Document.EndUpdate;
        3: FRich.EndEdit;
      end;
    end;
    AssertEquals('bracket ' + IntToStr(m) + ': one OnChange at the end', 1, FChanges);
    if m = 3 then
      AssertEquals('BeginEdit: one OnSelectionChange at the end', 1, FSelChanges)
    else
      AssertEquals('bracket ' + IntToStr(m) + ': one more OnSelectionChange at the end',
        5, FSelChanges);
  end;
end;

{ A control's write behind the selection, then a change made straight through the document
  before it, in one update: the update's merged change (from the document's change to past
  the write) does not carry the caret to its start - the caret stays where it was, as a
  selection set inside the update does. }
procedure TTyRichEditApiTest.TestADocumentChangeWithAWriteBehindTheSelection;
var
  m: Integer;
begin
  for m := 1 to 3 do
  begin
    SetText('abcdefgh');
    FRich.SelStart := 5;
    case m of
      1: FRich.Lines.BeginUpdate;
      2: FRich.Document.BeginUpdate;
      3: FRich.BeginEdit;
    end;
    try
      FRich.Lines.Add('x');
      FRich.Document.Execute(TTyRichInsertText.Create(0, 'XX'));
    finally
      case m of
        1: FRich.Lines.EndUpdate;
        2: FRich.Document.EndUpdate;
        3: FRich.EndEdit;
      end;
    end;
    AssertEquals('bracket ' + IntToStr(m) + ': the text', 'XXabcdefgh', FRich.Lines[0]);
    AssertEquals('...the line added', 'x', FRich.Lines[1]);
    AssertEquals('bracket ' + IntToStr(m) + ': the caret not sent to the change''s start', 5,
      FRich.SelStart);
    AssertEquals('...nothing selected', 0, FRich.SelLength);
  end;
end;

{ An explicit text load agrees with an asked PlainText: the asking stays, and the next load
  without a format still reads its file as text. }
procedure TTyRichEditApiTest.TestAnExplicitTextLoadKeepsTheAsking;
var
  path: string;
  st: TBytesStream;
begin
  path := TempDir + 'explicit.rtf';
  WriteFileBytes(path, PlainRtf(2));
  FRich.PlainText := True;
  st := TBytesStream.Create(PlainRtf(2));
  try
    FRich.LoadFromStream(st, rfText);
  finally
    st.Free;
  end;
  FRich.FinishLoading;
  AssertTrue('an explicit rfText: plain', FRich.PlainText);
  FRich.LoadFromFile(path);
  FRich.FinishLoading;
  AssertEquals('the RTF file after it: read as text', '{' + BS + 'rtf1',
    Copy(FRich.Lines[0], 1, 6));
  AssertTrue('still plain', FRich.PlainText);
  // a text load without the asking asks nothing: the next load goes by its file
  FRich.PlainText := False;
  st := TBytesStream.Create(PlainRtf(2));
  try
    FRich.LoadFromStream(st, rfText);
  finally
    st.Free;
  end;
  FRich.FinishLoading;
  AssertTrue('a text load: plain', FRich.PlainText);
  FRich.LoadFromFile(path);
  FRich.FinishLoading;
  AssertEquals('not asked: the RTF file by its content', 'Paragraph 0 of the file.',
    FRich.Lines[0]);
  AssertFalse('rich', FRich.PlainText);
end;

{ a block an exception leaves through try .. finally EndEdit is one step with what was
  done before it, and the selection is where those writes left it. }
procedure TTyRichEditApiTest.TestABlockLeftByAnException;
var
  depth: Integer;
  raised: Boolean;
begin
  SetText('abc');
  FRich.SelStart := 3;
  depth := FRich.Document.UndoDepth;
  raised := False;
  try
    FRich.BeginEdit;
    try
      FRich.SelText := 'de';
      FRich.SelText := 'f';
      raise EAbort.Create('stop');
    finally
      FRich.EndEdit;
    end;
  except
    on EAbort do raised := True;
  end;
  AssertTrue('raised', raised);
  AssertEquals('what was done', 'abcdef', FRich.Lines[0]);
  AssertEquals('the caret behind it', 6, FRich.SelStart);
  AssertEquals('one step', depth + 1, FRich.Document.UndoDepth);
  FRich.Undo;
  AssertEquals('undone at once', 'abc', FRich.Lines[0]);
  AssertEquals('the caret at BeginEdit', 3, FRich.SelStart);
end;

{ Size / Name written back as read leave text without a size / name of its own without
  one, run by run - over a selection however large (400,001 lines, past the
  consistency budget): no step, not Modified, and a later DefAttributes.Size still reaches
  every line. Text whose own size differs takes the value. }
procedure TTyRichEditApiTest.TestTheShownSizeWrittenBackIsExact;
var
  sl: TStringList;
  i, depth, base: Integer;
  n: TTyRichPos;
begin
  sl := TStringList.Create;
  try
    for i := 0 to 400000 do sl.Add('line ' + IntToStr(i));
    SetText(sl.Text);
  finally
    sl.Free;
  end;
  FRich.Modified := False;
  depth := FRich.Document.UndoDepth;
  base := FRich.DefAttributes.Size;
  n := FRich.Document.Text.Length;
  Sel(0, n);
  AssertTrue('past the budget: the walk is cut', FRich.SelAttributes.ConsistentAttributes = []);
  FRich.SelAttributes.Size := FRich.SelAttributes.Size;
  FRich.SelAttributes.Name := FRich.SelAttributes.Name;
  AssertEquals('no step', depth, FRich.Document.UndoDepth);
  AssertFalse('not Modified', FRich.Modified);
  AssertEquals('...no OnChange', 0, FChanges);
  AssertEquals('the last line: no size of its own', 0, Fmt(n - 1).SizeHalfPt);
  FRich.DefAttributes.Size := base + 4;
  Sel(n - 1, 1);
  AssertEquals('DefAttributes reaches the last line', base + 4, FRich.SelAttributes.Size);
  Sel(0, 1);
  AssertEquals('...and the first', base + 4, FRich.SelAttributes.Size);
  // text with a size of its own that differs takes the value; the rest keeps none
  SetText('abc'#10'def');
  base := FRich.DefAttributes.Size;
  Sel(1, 1);
  FRich.SelAttributes.Size := base + 6;
  depth := FRich.Document.UndoDepth;
  Sel(0, 7);
  FRich.SelAttributes.Size := base;
  AssertEquals('b changed: one step', depth + 1, FRich.Document.UndoDepth);
  AssertEquals('b: the base size of its own now', base * 2, Fmt(1).SizeHalfPt);
  AssertEquals('a: none still', 0, Fmt(0).SizeHalfPt);
  AssertEquals('d: none still', 0, Fmt(4).SizeHalfPt);
  // nothing is selected: the typing format keeps none too
  FRich.SelStart := 6;
  FRich.SelAttributes.Size := base;
  Chars('x');
  AssertEquals('typed: no size of its own', 0, Fmt(6).SizeHalfPt);
end;

{ NumberingStart, the start Numbering writes, LineSpacingRule and LineSpacing change
  the one thing written and leave the others as each paragraph has them. }
procedure TTyRichEditApiTest.TestListAndSpacingWritesKeepEachParagraphsOwn;
var
  f: TTyParaFormat;
begin
  SetText('one'#10'two');
  // a bullet item and a plain paragraph
  f := TyDefaultParaFormat;
  f.List.Kind := lkBullet;
  f.List.StartAt := 1;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(0, 0, [pffList], f));
  Sel(0, 5);
  FRich.Paragraph.NumberingStart := 5;
  AssertTrue('the item stays a bullet', PFmt(0).List.Kind = lkBullet);
  AssertEquals('...starting at 5', 5, PFmt(0).List.StartAt);
  AssertTrue('the plain paragraph stays plain', PFmt(1).List.Kind = lkNone);
  // items that start at 1 and at 7: the kind changes, each start stays
  f.List.Kind := lkDecimal;
  f.List.StartAt := 1;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(0, 0, [pffList], f));
  f.List.StartAt := 7;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(1, 1, [pffList], f));
  FRich.Paragraph.Numbering := lkUpperRoman;
  AssertTrue('0: upper roman', PFmt(0).List.Kind = lkUpperRoman);
  AssertEquals('0: from 1', 1, PFmt(0).List.StartAt);
  AssertTrue('1: upper roman', PFmt(1).List.Kind = lkUpperRoman);
  AssertEquals('1: from 7 still', 7, PFmt(1).List.StartAt);
  FRich.Paragraph.Numbering := nsNone;
  AssertTrue('off: plain', PFmt(1).List.Kind = lkNone);
  AssertEquals('off: the record at its default', TyDefaultParaFormat.List.StartAt, PFmt(1).List.StartAt);
  // "exactly 20 pt" and "double": a height keeps each rule
  f := TyDefaultParaFormat;
  f.LineSpacing := lsExact;
  f.LineSpacingValue := 400;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(0, 0, [pffLineSpacing], f));
  f.LineSpacing := lsDouble;
  f.LineSpacingValue := 0;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(1, 1, [pffLineSpacing], f));
  FRich.Paragraph.LineSpacing := 30;
  AssertTrue('0: exactly still', PFmt(0).LineSpacing = lsExact);
  AssertEquals('0: 30 pt', 600, PFmt(0).LineSpacingValue);
  AssertTrue('1: a multiple becomes at least', PFmt(1).LineSpacing = lsAtLeast);
  AssertEquals('1: 30 pt', 600, PFmt(1).LineSpacingValue);
  // a rule keeps each paragraph's height; a multiple has none
  f.LineSpacing := lsAtLeast;
  f.LineSpacingValue := 300;
  FRich.Document.Execute(TTyRichSetParaFormat.Create(1, 1, [pffLineSpacing], f));
  FRich.Paragraph.LineSpacingRule := lsExact;
  AssertEquals('0: its own 30 pt', 600, PFmt(0).LineSpacingValue);
  AssertEquals('1: its own 15 pt', 300, PFmt(1).LineSpacingValue);
  AssertTrue('1: exactly', PFmt(1).LineSpacing = lsExact);
  FRich.Paragraph.LineSpacingRule := lsDouble;
  AssertTrue('double', PFmt(1).LineSpacing = lsDouble);
  AssertEquals('...no height', 0, PFmt(1).LineSpacingValue);
end;

{ Tab[i] := at or past CTyMaxTabStops (Delphi's MAX_TAB_STOPS, 32) is ignored, as the
  VCL raises nothing for it; below the limit it writes as before. }
procedure TTyRichEditApiTest.TestATabPastTheLimitIsIgnored;
var
  depth: Integer;
begin
  SetText('abc');
  FRich.Paragraph.Tab[31] := 10;
  AssertEquals('the last of 32', 32, FRich.Paragraph.TabCount);
  AssertEquals('...set', 10, FRich.Paragraph.Tab[31]);
  depth := FRich.Document.UndoDepth;
  FRich.Paragraph.Tab[32] := 20;
  FRich.Paragraph.Tab[40] := 20;
  AssertEquals('past it: no stop added', 32, FRich.Paragraph.TabCount);
  AssertEquals('...no step', depth, FRich.Document.UndoDepth);
end;

{ a new content inside BeginEdit .. EndEdit is refused with the control's exception and
  a message that says why, before anything changes (a missing file is not even opened); the
  block goes on and ends as it would. }
procedure TTyRichEditApiTest.TestANewContentInsideABlockIsRefused;
var
  kind, refused: Integer;
  st: TBytesStream;
  msg: string;
begin
  SetText('before');
  refused := 0;
  FRich.BeginEdit;
  try
    FRich.SelStart := 6;
    FRich.SelText := '!';
    for kind := 0 to 5 do
      try
        case kind of
          0: begin
               st := TBytesStream.Create(PlainRtf(2));
               try
                 FRich.LoadFromStream(st);
               finally
                 st.Free;
               end;
             end;
          1: FRich.LoadFromFile(TempDir + 'no such file.rtf');
          2: FRich.Lines.Text := 'other';
          3: FRich.Lines.Clear;
          4: FRich.Text := 'other';
          5: FRich.Clear;
        end;
        Fail('a new content inside a block: refused (' + IntToStr(kind) + ')');
      except
        on E: ETyRichEdit do
        begin
          Inc(refused);
          msg := E.Message;
        end;
      end;
  finally
    FRich.EndEdit;
  end;
  AssertEquals('all six refused by the control', 6, refused);
  AssertEquals('...saying why', rsRichEditReplaceInEdit, msg);
  AssertEquals('the content as the block left it', 'before!', FRich.Lines[0]);
  FRich.Undo;
  AssertEquals('the block one step', 'before', FRich.Lines[0]);
end;

{ Lines.LoadFromFile inside Lines.BeginUpdate .. EndUpdate reads nothing before
  EndUpdate: the file as it is then is loaded (changed meanwhile: the new bytes; gone
  meanwhile: the load raises there, as LoadFromFile would). A stream is read at once. }
procedure TTyRichEditApiTest.TestALinesFileLoadReadsAtTheUpdatesEnd;
var
  path: string;
  raised: Boolean;
begin
  path := TempDir + 'later.rtf';
  WriteFileBytes(path, PlainRtf(3));
  SetText('before');
  FRich.Lines.BeginUpdate;
  try
    FRich.Lines.LoadFromFile(path);
    // what the file holds when the update ends is what is loaded
    WriteFileBytes(path, RawBytes('changed meanwhile'));
  finally
    FRich.Lines.EndUpdate;
  end;
  FRich.FinishLoading;
  AssertEquals('read at the end, not before', 'changed meanwhile', FRich.Lines[0]);
  AssertEquals('its file', ExpandFileName(path), FRich.SourceFile);
  // gone by then: the load raises at EndUpdate, the content stays
  SetText('before');
  raised := False;
  try
    FRich.Lines.BeginUpdate;
    try
      FRich.Lines.LoadFromFile(path);
      DeleteFile(path);
    finally
      FRich.Lines.EndUpdate;
    end;
  except
    on EStreamError do raised := True;
  end;
  AssertTrue('a file gone by the end raises there', raised);
  AssertEquals('...the content stays', 'before', FRich.Lines[0]);
end;

{ the consistency walk's budget is in units of work - runs looked at, a paragraph at
  least one: 40 resident paragraphs of 20 runs each are 800 units, past a budget of 100 (a
  lower bound), though only 40 paragraphs; the walk does no more than the budget. The
  paragraphs' walk counts a paragraph a unit. }
procedure TTyRichEditApiTest.TestTheConsistencyBudgetCountsRuns;
var
  s: RawByteString;
  i, j: Integer;
  acc: TConsAccess;
  a: TTyRichConsistentAttributes;
begin
  s := '{' + BS + 'rtf1' + BS + 'ansi' + BS + 'deff0{' + BS + 'fonttbl{' + BS + 'f0 Arial;}}';
  for i := 1 to 40 do
  begin
    s := s + BS + 'pard' + BS + 'f0 ';
    for j := 1 to 10 do s := s + BS + 'b ab' + BS + 'b0 cd';
    s := s + BS + 'par' + #13#10;
  end;
  s := s + '}';
  LoadBytes(RawBytes(s));
  // every paragraph resident (a whole-document write), as a paste or a log viewer leaves it
  FRich.SelectAll;
  FRich.SelAttributes.Color := clRed;
  acc := TConsAccess(FRich);
  acc.ConsistencyBudgetWork := 100;
  Sel(0, FRich.Document.Text.Length);
  a := FRich.SelAttributes.ConsistentAttributes;
  AssertTrue('800 runs past a budget of 100: a lower bound', a = []);
  AssertTrue(Format('the walk within the budget (%d units)', [acc.ConsistencyWork]),
    acc.ConsistencyWork <= 101);
  AssertTrue('the paragraphs: 40 units, within it - exact',
    cpaAlignment in FRich.Paragraph.ConsistentAttributes);
  acc.ConsistencyBudgetWork := 1000;
  // (another selection: the remembered answer is not asked)
  Sel(0, FRich.Document.Text.ParaStart(39) + 2);
  a := FRich.SelAttributes.ConsistentAttributes;
  AssertTrue('within a budget of 1000: exact (the italic the same)', caItalic in a);
  AssertFalse('...the bold not', caBold in a);
  AssertTrue(Format('...781 runs walked (%d)', [acc.ConsistencyWork]),
    (acc.ConsistencyWork >= 780) and (acc.ConsistencyWork <= 782));
  acc.ConsistencyBudgetWork := CRichConsistWork;
end;

{ G-L: the members a porter calls that the control can mean as the originals do - Text (the
  whole text, read and written), Caption the same, Clear (Modified False), CaretPos as
  Delphi's TPoint of column and paragraph (the selection's end), and TNumberingStyle's
  classic cast. }
procedure TTyRichEditApiTest.TestTextClearAndCaretPosAsDelphis;
var
  down: Boolean;
  p: TPoint;
begin
  FRich.Text := 'one' + LineEnding + 'two';
  AssertEquals('two paragraphs', 2, FRich.Lines.Count);
  AssertEquals('read back, nothing after the last', 'one' + LineEnding + 'two', FRich.Text);
  AssertEquals('Caption is Text', FRich.Text, TControl(FRich).Caption);
  FRich.Text := 'one' + LineEnding;
  AssertEquals('a break at the end: an empty last paragraph', 2, FRich.Lines.Count);
  AssertEquals('...read back as written', 'one' + LineEnding, FRich.Text);
  FRich.Text := '';
  AssertEquals('empty', '', FRich.Text);
  TControl(FRich).Caption := 'by caption';
  AssertEquals('Caption writes the text', 'by caption', FRich.Lines[0]);
  AssertFalse('a rich control stays rich', FRich.PlainText);
  // Clear: empty, not Modified
  Chars('x');
  AssertTrue('typed: Modified', FRich.Modified);
  FRich.Clear;
  AssertEquals('Clear: no text', 0, FRich.Document.Text.Length);
  AssertFalse('Clear: not Modified', FRich.Modified);
  // CaretPos: the column and the paragraph of the selection's end
  SetText('abc' + LineEnding + 'defgh');
  FRich.SelStart := 6;
  p := FRich.CaretPos;
  AssertEquals('column', 2, p.X);
  AssertEquals('paragraph', 1, p.Y);
  Sel(1, 5);
  AssertEquals('a selection: its end''s paragraph', 1, FRich.CaretPos.Y);
  AssertEquals('...and column', 2, FRich.CaretPos.X);
  // a reversed selection: still its end (Delphi's cpMax); the caret's own place is CaretIndex
  FRich.SelStart := 6;
  FRich.SelLength := -5;
  AssertEquals('reversed: the caret at the start', 1, FRich.CaretIndex);
  AssertEquals('...CaretPos the end''s paragraph', 1, FRich.CaretPos.Y);
  FRich.CaretPos := Point(1, 0);
  AssertEquals('written: the caret there', 1, FRich.SelStart);
  AssertEquals('...nothing selected', 0, FRich.SelLength);
  FRich.CaretPos := Point(99, 7);
  AssertEquals('clamped: the last paragraph''s end', FRich.Document.Text.Length, FRich.SelStart);
  // Delphi's cast of a button's state
  down := True;
  FRich.Paragraph.Numbering := TNumberingStyle(down);
  AssertTrue('TNumberingStyle(True) = nsBullet', FRich.Paragraph.Numbering = nsBullet);
  down := False;
  FRich.Paragraph.Numbering := TNumberingStyle(down);
  AssertTrue('TNumberingStyle(False) = nsNone', FRich.Paragraph.Numbering = nsNone);
end;

initialization
  RegisterTest(TTyRichEditApiTest);

end.
