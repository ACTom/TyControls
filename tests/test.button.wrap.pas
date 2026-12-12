unit test.button.wrap;
{$mode objfpc}{$H+}

{ #420: WordWrap on the buttons, and the command-link style (Style = bsCommandLink,
  CommandLinkHint). }

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Graphics, Forms,
  fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.ImageCollection,
  tyControls.Button, tyControls.GlyphButtons;

type
  TButtonWordWrapTest = class(TTestCase)
  published
    procedure TestTheNewPropertiesDefaultToTheOldButton;
    procedure TestWordWrapAsksForTheLinesHeightAndNoWidth;
    procedure TestWordWrapDropsTheWidthFloor;
    procedure TestWordWrapPaintsSeveralLines;
    procedure TestAWrappingGlyphButtonKeepsItsGlyphALineTall;
    procedure TestAWrappingGlyphButtonWrapsBesideItsGlyph;
    { Review round. }
    procedure TestAutoSizeRefitsTheHeightWhenTheWidthChanges;
    procedure TestAWrappedButtonScalesWithThePPI;
  end;

  TButtonCommandLinkTest = class(TTestCase)
  published
    procedure TestTheCommandLinkDrawsArrowCaptionAndNote;
    procedure TestTheCaptionIsLargerThanTheNote;
    procedure TestTheNoteAddsToTheHeight;
    procedure TestADisabledNoteTakesTheDisabledInk;
    procedure TestRightToLeftPutsTheArrowOnTheRight;
    procedure TestAGlyphButtonShowsItsImageForTheArrow;
    procedure TestTheStyleStreams;
  end;

implementation

const
  CTheme = 'TyButton { background: #000000; color: #FF0000; border-width: 0px; ' +
    'padding: 4px; font-size: 12px; } TyButton:disabled { color: #0000FF; opacity: 1; }';
  CLong = 'one two three four five six seven eight nine ten';

type
  TWrapButton = class(TTyButton)
  public
    procedure Render(ACanvas: TCanvas; W, H: Integer);
    procedure Preferred(out W, H: Integer);
  end;

  TWrapGlyphButton = class(TTyGlyphButton)
  public
    procedure Render(ACanvas: TCanvas; W, H: Integer);
    procedure Preferred(out W, H: Integer);
  end;

procedure TWrapButton.Render(ACanvas: TCanvas; W, H: Integer);
begin
  RenderTo(ACanvas, Rect(0, 0, W, H), 96);
end;

procedure TWrapButton.Preferred(out W, H: Integer);
begin
  W := 0;
  H := 0;
  CalculatePreferredSize(W, H, True);
end;

procedure TWrapGlyphButton.Render(ACanvas: TCanvas; W, H: Integer);
begin
  RenderTo(ACanvas, Rect(0, 0, W, H), 96);
end;

procedure TWrapGlyphButton.Preferred(out W, H: Integer);
begin
  W := 0;
  H := 0;
  CalculatePreferredSize(W, H, True);
end;

function RenderButton(B: TTyCustomButton; W, H: Integer): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(W, H);
    bmp.Canvas.Brush.Color := clBlack;
    bmp.Canvas.FillRect(0, 0, W, H);
    if B is TWrapButton then
      TWrapButton(B).Render(bmp.Canvas, W, H)
    else
      TWrapGlyphButton(B).Render(bmp.Canvas, W, H);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

{ Ink of a colour: a pixel whose channel AChannel (0 red, 1 green, 2 blue) is strong and the
  other two weak. }
function IsInk(const P: TBGRAPixel; AChannel: Integer): Boolean;
begin
  case AChannel of
    0: Result := (P.red > 110) and (P.green < 90) and (P.blue < 90);
    1: Result := (P.green > 110) and (P.red < 90) and (P.blue < 90);
  else
    Result := (P.blue > 110) and (P.red < 90) and (P.green < 90);
  end;
end;

function InkIn(AImg: TBGRABitmap; AChannel: Integer; const R: TRect): Integer;
var
  x, y: Integer;
begin
  Result := 0;
  for y := R.Top to R.Bottom - 1 do
    for x := R.Left to R.Right - 1 do
      if (x >= 0) and (y >= 0) and (x < AImg.Width) and (y < AImg.Height)
         and IsInk(AImg.GetPixel(x, y), AChannel) then
        Inc(Result);
end;

{ The bands of rows that hold ink of AChannel: runs of inked rows separated by blank ones. }
function InkBands(AImg: TBGRABitmap; AChannel: Integer): Integer;
var
  x, y: Integer;
  inked, was: Boolean;
begin
  Result := 0;
  was := False;
  for y := 0 to AImg.Height - 1 do
  begin
    inked := False;
    for x := 0 to AImg.Width - 1 do
      if IsInk(AImg.GetPixel(x, y), AChannel) then
      begin
        inked := True;
        Break;
      end;
    if inked and not was then Inc(Result);
    was := inked;
  end;
end;

{ The rows ink of AChannel spans: first and last. }
procedure InkRows(AImg: TBGRABitmap; AChannel: Integer; out AFirst, ALast: Integer);
var
  x, y: Integer;
begin
  AFirst := -1;
  ALast := -1;
  for y := 0 to AImg.Height - 1 do
    for x := 0 to AImg.Width - 1 do
      if IsInk(AImg.GetPixel(x, y), AChannel) then
      begin
        if AFirst < 0 then AFirst := y;
        ALast := y;
        Break;
      end;
end;

function NewWrap(ACtl: TTyStyleController): TWrapButton;
begin
  Result := TWrapButton.Create(nil);
  Result.Controller := ACtl;
  Result.Font.PixelsPerInch := 96;
end;

{ ---- WordWrap ------------------------------------------------------------- }

procedure TButtonWordWrapTest.TestTheNewPropertiesDefaultToTheOldButton;
var
  b: TTyButton;
begin
  b := TTyButton.Create(nil);
  try
    AssertFalse('WordWrap off', b.WordWrap);
    AssertTrue('a push button', b.Style = bsPushButton);
    AssertEquals('no hint', '', b.CommandLinkHint);
    AssertTrue('published on TTyButton', IsPublishedProp(TTyButton, 'WordWrap')
      and IsPublishedProp(TTyButton, 'Style') and IsPublishedProp(TTyButton, 'CommandLinkHint'));
    AssertTrue('and on TTyGlyphButton', IsPublishedProp(TTyGlyphButton, 'WordWrap')
      and IsPublishedProp(TTyGlyphButton, 'Style')
      and IsPublishedProp(TTyGlyphButton, 'CommandLinkHint'));
  finally
    b.Free;
  end;
end;

procedure TButtonWordWrapTest.TestWordWrapAsksForTheLinesHeightAndNoWidth;
var
  ctl: TTyStyleController;
  b: TWrapButton;
  w, hNarrow, hWide, hOne: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewWrap(ctl);
    b.Caption := CLong;
    b.SetBounds(0, 0, 90, 30);
    b.Preferred(w, hOne);
    AssertTrue('one line: a width is asked for', w > 90);
    AssertEquals('and no height', 0, hOne);
    b.WordWrap := True;
    { Set again: one line, the floor held the button at its caption's width. }
    b.SetBounds(0, 0, 90, 30);
    AssertEquals('wrapping, it can be narrow', 90, b.Width);
    b.Preferred(w, hNarrow);
    AssertEquals('wrapping: no width -- the button keeps its own', 0, w);
    b.SetBounds(0, 0, 600, 30);
    b.Preferred(w, hWide);
    AssertTrue(Format('narrow, more lines, taller (%d vs %d)', [hNarrow, hWide]),
      hNarrow > hWide + 20);
    AssertTrue('wide: one line and the padding', (hWide > 8) and (hWide < 40));
  finally
    b.Free;
    ctl.Free;
  end;
end;

procedure TButtonWordWrapTest.TestWordWrapDropsTheWidthFloor;
var
  ctl: TTyStyleController;
  b: TWrapButton;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewWrap(ctl);
    b.Caption := CLong;
    b.Invalidate;
    AssertTrue('one line: the floor is the caption''s width', b.Constraints.MinWidth > 150);
    b.WordWrap := True;
    AssertEquals('wrapping: no width floor', 0, b.Constraints.MinWidth);
    AssertTrue('the height floor stays a line', b.Constraints.MinHeight > 8);
    b.SetBounds(0, 0, 90, 80);
    AssertEquals('so it can be narrower than its caption', 90, b.Width);
  finally
    b.Free;
    ctl.Free;
  end;
end;

procedure TButtonWordWrapTest.TestWordWrapPaintsSeveralLines;
var
  ctl: TTyStyleController;
  b: TWrapButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewWrap(ctl);
    b.Caption := CLong;
    b.WordWrap := True;
    b.SetBounds(0, 0, 110, 110);
    img := RenderButton(b, 110, 110);
    AssertTrue(Format('the caption in several lines (%d)', [InkBands(img, 0)]),
      InkBands(img, 0) >= 3);
    FreeAndNil(img);
    b.WordWrap := False;
    b.SetBounds(0, 0, 500, 110);
    img := RenderButton(b, 500, 110);
    AssertEquals('without it, one line', 1, InkBands(img, 0));
  finally
    img.Free;
    b.Free;
    ctl.Free;
  end;
end;

function ListOf(AColor: TBGRAPixel): TTyVirtualImageList;
var
  coll: TTyImageCollection;
  m: TBGRABitmap;
begin
  coll := TTyImageCollection.Create(nil);
  m := TBGRABitmap.Create(32, 32, AColor);
  try
    coll.AddBitmap('sq', m);
  finally
    m.Free;
  end;
  Result := TTyVirtualImageList.Create(nil);
  Result.Collection := coll;
  Result.Names.Add('sq');
end;

procedure FreeListOf(AList: TTyVirtualImageList);
begin
  AList.Collection.Free;
  AList.Free;
end;

const
  GREENPX: TBGRAPixel = (blue: 0; green: 200; red: 0; alpha: 255);

procedure TButtonWordWrapTest.TestAWrappingGlyphButtonKeepsItsGlyphALineTall;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TWrapGlyphButton;
  r: TRect;
begin
  ctl := TTyStyleController.Create(nil);
  list := ListOf(GREENPX);
  b := TWrapGlyphButton.Create(nil);
  try
    ctl.LoadThemeCss(CTheme);
    b.Controller := ctl;
    b.Font.PixelsPerInch := 96;
    b.Images := list;
    b.ImageName := 'sq';
    b.Caption := CLong;
    b.SetBounds(0, 0, 120, 100);
    r := b.GlyphDrawRect;
    AssertTrue('without WordWrap an auto glyph is as tall as the box',
      r.Bottom - r.Top > 60);
    b.WordWrap := True;
    r := b.GlyphDrawRect;
    AssertTrue(Format('wrapping, it is one line tall (%d)', [r.Bottom - r.Top]),
      (r.Bottom - r.Top >= 10) and (r.Bottom - r.Top <= 24));
  finally
    b.Free;
    FreeListOf(list);
    ctl.Free;
  end;
end;

procedure TButtonWordWrapTest.TestAWrappingGlyphButtonWrapsBesideItsGlyph;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  g: TWrapGlyphButton;
  p: TWrapButton;
  w, hGlyph, hPlain: Integer;
  img: TBGRABitmap;
  first, last: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  list := ListOf(GREENPX);
  g := TWrapGlyphButton.Create(nil);
  p := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    g.Controller := ctl;
    g.Font.PixelsPerInch := 96;
    g.Images := list;
    g.ImageName := 'sq';
    g.GlyphSize := 40;
    g.Caption := CLong;
    g.WordWrap := True;
    g.SetBounds(0, 0, 160, 40);
    g.Preferred(w, hGlyph);
    p := NewWrap(ctl);
    p.Caption := CLong;
    p.WordWrap := True;
    p.SetBounds(0, 0, 160, 40);
    p.Preferred(w, hPlain);
    AssertTrue(Format('the caption wraps in what the glyph leaves: more lines (%d vs %d)',
      [hGlyph, hPlain]), hGlyph > hPlain);
    img := RenderButton(g, 160, hGlyph);
    AssertTrue('the glyph is drawn', InkIn(img, 1, Rect(0, 0, 50, hGlyph)) > 200);
    AssertEquals('and no caption over it', 0, InkIn(img, 0, Rect(0, 0, 44, hGlyph)));
    InkRows(img, 0, first, last);
    AssertTrue('the caption''s lines fill the height', last - first > 30);
  finally
    img.Free;
    p.Free;
    g.Free;
    FreeListOf(list);
    ctl.Free;
  end;
end;

{ On a shown form, where LCL runs AutoSize: a narrower button takes more lines and grows, a
  wider one shrinks back; aligned to the top of a form that narrows, it grows with the form.
  The height follows the width only because the button re-fits when its width changes
  (TTyCustomButton.DoSetBounds) -- LCL asks for a preferred size again on its own only when
  the preferred size is said to have changed. }
procedure TButtonWordWrapTest.TestAutoSizeRefitsTheHeightWhenTheWidthChanges;
var
  ctl: TTyStyleController;
  f: TForm;
  b: TWrapButton;
  h200, h90, h300, hWide, hNarrow: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  f := TForm.CreateNew(nil);
  try
    ctl.LoadThemeCss(CTheme);
    f.SetBounds(0, 0, 400, 300);
    b := NewWrap(ctl);
    b.Parent := f;
    b.Caption := CLong;
    b.WordWrap := True;
    b.SetBounds(10, 10, 200, 30);
    b.AutoSize := True;
    f.Show;
    Application.ProcessMessages;
    h200 := b.Height;
    b.Width := 90;
    h90 := b.Height;
    b.Width := 300;
    h300 := b.Height;
    AssertTrue(Format('narrower, taller (%d at 200, %d at 90)', [h200, h90]), h90 > h200);
    AssertTrue(Format('wider, lower again (%d at 300)', [h300]), h300 < h90);
    AssertEquals('the width is the one it was given', 300, b.Width);
    b.Align := alTop;
    f.Width := 400;
    Application.ProcessMessages;
    hWide := b.Height;
    f.Width := 120;
    Application.ProcessMessages;
    hNarrow := b.Height;
    AssertTrue(Format('aligned to the top, it grows as the form narrows (%d -> %d)',
      [hWide, hNarrow]), hNarrow > hWide);
  finally
    f.Free;
    ctl.Free;
  end;
end;

{ 150 %: the same button at 144 PPI, 1.5 times as wide, asks for 1.5 times the height. }
procedure TButtonWordWrapTest.TestAWrappedButtonScalesWithThePPI;
var
  ctl: TTyStyleController;
  b96, b144: TWrapButton;
  w, h96, h144: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  b96 := nil;
  b144 := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b96 := NewWrap(ctl);
    b96.Caption := CLong;
    b96.WordWrap := True;
    b96.SetBounds(0, 0, 120, 30);
    b96.Preferred(w, h96);
    b144 := NewWrap(ctl);
    b144.Font.PixelsPerInch := 144;
    b144.Caption := CLong;
    b144.WordWrap := True;
    b144.SetBounds(0, 0, 180, 45);
    b144.Preferred(w, h144);
    AssertTrue(Format('several lines at 96 PPI (%d)', [h96]), h96 > 40);
    AssertTrue(Format('144 PPI is 1.5 times 96 PPI (%d vs %d)', [h144, h96]),
      Abs(h144 * 2 - h96 * 3) <= 6);
  finally
    b144.Free;
    b96.Free;
    ctl.Free;
  end;
end;

{ ---- the command link ------------------------------------------------------- }

function NewLink(ACtl: TTyStyleController): TWrapButton;
begin
  Result := NewWrap(ACtl);
  Result.Style := bsCommandLink;
  Result.Caption := 'Install';
  Result.CommandLinkHint := 'Adds the program';
  { The note in its own colour, through the button's own StyleOverride: the token is read the
    way StyleMetric / StyleColor read every per-control token. }
  Result.StyleOverride := '--commandlink-note-color: #00FF00;';
end;

procedure TButtonCommandLinkTest.TestTheCommandLinkDrawsArrowCaptionAndNote;
var
  ctl: TTyStyleController;
  b: TWrapButton;
  img: TBGRABitmap;
  capFirst, capLast, noteFirst, noteLast: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewLink(ctl);
    b.SetBounds(0, 0, 260, 70);
    img := RenderButton(b, 260, 70);
    AssertTrue('the arrow at the start (red ink in the glyph column)',
      InkIn(img, 0, Rect(4, 0, 4 + 16, 70)) > 8);
    AssertTrue('the caption beside it', InkIn(img, 0, Rect(30, 0, 260, 70)) > 30);
    AssertTrue('the note in its colour', InkIn(img, 1, Rect(30, 0, 260, 70)) > 30);
    AssertEquals('nothing of the note in the glyph column', 0, InkIn(img, 1, Rect(0, 0, 24, 70)));
    InkRows(img, 0, capFirst, capLast);
    InkRows(img, 1, noteFirst, noteLast);
    AssertTrue(Format('the note under the caption (%d..%d, %d..%d)',
      [capFirst, capLast, noteFirst, noteLast]), noteFirst > capLast - 3);
    FreeAndNil(img);
    b.Style := bsPushButton;
    img := RenderButton(b, 260, 70);
    AssertEquals('a push button does not draw the note', 0, InkIn(img, 1, Rect(0, 0, 260, 70)));
  finally
    img.Free;
    b.Free;
    ctl.Free;
  end;
end;

procedure TButtonCommandLinkTest.TestTheCaptionIsLargerThanTheNote;
var
  ctl: TTyStyleController;
  b: TWrapButton;
  img: TBGRABitmap;
  capFirst, capLast, noteFirst, noteLast: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewLink(ctl);
    { Two words of the same letters, so the ink heights compare sizes. }
    b.Caption := 'Hdh';
    b.CommandLinkHint := 'Hdh';
    b.StyleOverride := '--commandlink-note-color: #00FF00; --commandlink-glyph-size: 0px;';
    b.SetBounds(0, 0, 260, 80);
    img := RenderButton(b, 260, 80);
    InkRows(img, 0, capFirst, capLast);
    InkRows(img, 1, noteFirst, noteLast);
    AssertTrue(Format('the caption is taller than the note (%d vs %d)',
      [capLast - capFirst, noteLast - noteFirst]), capLast - capFirst > noteLast - noteFirst);
  finally
    img.Free;
    b.Free;
    ctl.Free;
  end;
end;

procedure TButtonCommandLinkTest.TestTheNoteAddsToTheHeight;
var
  ctl: TTyStyleController;
  b: TWrapButton;
  w, hWith, hWithout, floorWith, floorWithout: Integer;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewLink(ctl);
    b.SetBounds(0, 0, 260, 40);
    b.Preferred(w, hWith);
    floorWith := b.Constraints.MinHeight;
    AssertEquals('a command link keeps its width', 0, w);
    b.CommandLinkHint := '';
    b.Preferred(w, hWithout);
    floorWithout := b.Constraints.MinHeight;
    AssertTrue(Format('the note is part of the height AutoSize asks for (%d vs %d)',
      [hWith, hWithout]), hWith > hWithout + 8);
    AssertTrue(Format('and of the floor (%d vs %d)', [floorWith, floorWithout]),
      floorWith > floorWithout + 8);
    b.CommandLinkHint := 'a note long enough to wrap over two or three lines in a narrow button';
    b.SetBounds(0, 0, 140, 40);
    b.Preferred(w, hWithout);
    AssertTrue('a wrapping note asks for more', hWithout > hWith + 10);
  finally
    b.Free;
    ctl.Free;
  end;
end;

procedure TButtonCommandLinkTest.TestADisabledNoteTakesTheDisabledInk;
var
  ctl: TTyStyleController;
  b: TWrapButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewLink(ctl);
    b.Enabled := False;
    b.SetBounds(0, 0, 260, 70);
    img := RenderButton(b, 260, 70);
    AssertEquals('no note colour while disabled', 0, InkIn(img, 1, Rect(0, 0, 260, 70)));
    AssertTrue('the disabled ink instead', InkIn(img, 2, Rect(30, 0, 260, 70)) > 40);
  finally
    img.Free;
    b.Free;
    ctl.Free;
  end;
end;

procedure TButtonCommandLinkTest.TestRightToLeftPutsTheArrowOnTheRight;
var
  ctl: TTyStyleController;
  b: TWrapButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  b := nil;
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b := NewLink(ctl);
    b.Caption := 'Go';
    b.CommandLinkHint := '';
    b.BiDiMode := bdRightToLeft;
    b.SetBounds(0, 0, 260, 50);
    img := RenderButton(b, 260, 50);
    AssertTrue('the arrow at the right', InkIn(img, 0, Rect(260 - 4 - 16, 0, 260 - 4, 50)) > 8);
    AssertEquals('nothing at the left', 0, InkIn(img, 0, Rect(0, 0, 120, 50)));
  finally
    img.Free;
    b.Free;
    ctl.Free;
  end;
end;

procedure TButtonCommandLinkTest.TestAGlyphButtonShowsItsImageForTheArrow;
var
  ctl: TTyStyleController;
  list: TTyVirtualImageList;
  b: TWrapGlyphButton;
  img: TBGRABitmap;
begin
  ctl := TTyStyleController.Create(nil);
  list := ListOf(GREENPX);
  b := TWrapGlyphButton.Create(nil);
  img := nil;
  try
    ctl.LoadThemeCss(CTheme);
    b.Controller := ctl;
    b.Font.PixelsPerInch := 96;
    b.Style := bsCommandLink;
    b.Caption := 'Install';
    b.Images := list;
    b.ImageName := 'sq';
    b.GlyphSize := 24;
    b.SetBounds(0, 0, 260, 60);
    img := RenderButton(b, 260, 60);
    AssertTrue('the image in the glyph column', InkIn(img, 1, Rect(0, 0, 32, 60)) > 300);
    AssertEquals('no arrow in it', 0, InkIn(img, 0, Rect(0, 0, 30, 60)));
    AssertTrue('the caption beside it', InkIn(img, 0, Rect(32, 0, 260, 60)) > 20);
  finally
    img.Free;
    b.Free;
    FreeListOf(list);
    ctl.Free;
  end;
end;

function StreamToText(AComp: TComponent): string;
var
  ms: TMemoryStream;
  ss: TStringStream;
begin
  ms := TMemoryStream.Create;
  ss := TStringStream.Create('');
  try
    ms.WriteComponent(AComp);
    ms.Position := 0;
    ObjectBinaryToText(ms, ss);
    Result := ss.DataString;
  finally
    ss.Free;
    ms.Free;
  end;
end;

procedure TButtonCommandLinkTest.TestTheStyleStreams;
var
  a, b: TTyButton;
  txt: string;
  ss: TStringStream;
  ms: TMemoryStream;
begin
  a := TTyButton.Create(nil);
  b := TTyButton.Create(nil);
  try
    txt := StreamToText(a);
    AssertEquals('nothing new written by default', 0,
      Pos('WordWrap', txt) + Pos('Style =', txt) + Pos('CommandLinkHint', txt));
    a.Style := bsCommandLink;
    a.CommandLinkHint := 'note';
    a.WordWrap := True;
    txt := StreamToText(a);
    ss := TStringStream.Create(txt);
    ms := TMemoryStream.Create;
    try
      ObjectTextToBinary(ss, ms);
      ms.Position := 0;
      ms.ReadComponent(b);
    finally
      ms.Free;
      ss.Free;
    end;
    AssertTrue('Style read back', b.Style = bsCommandLink);
    AssertEquals('CommandLinkHint read back', 'note', b.CommandLinkHint);
    AssertTrue('WordWrap read back', b.WordWrap);
  finally
    b.Free;
    a.Free;
  end;
end;

initialization
  RegisterTest(TButtonWordWrapTest);
  RegisterTest(TButtonCommandLinkTest);
end.
