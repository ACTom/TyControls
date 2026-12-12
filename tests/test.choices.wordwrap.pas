unit test.choices.wordwrap;
{$mode objfpc}{$H+}
{ #422: WordWrap on TTyCheckBox, TTyRadioButton, TTyRadioGroup and TTyCheckGroup. What is drawn
  is read from the painter's text log (one DrawText per line); where the box sits, from the
  pixels; the sizes, from CalculatePreferredSize / PreferredHeightAt and the children's bounds. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, StdCtrls, ExtCtrls, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Painter, tyControls.CheckBox, tyControls.RadioGroup, tyControls.CheckGroup;
type
  TChoiceWordWrapTest = class(TTestCase)
  private
    FLog: TStringList;
    FForm: TForm;
    function LoggedLines: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestOffByDefault;
    procedure TestOffDrawsOneLine;
    procedure TestOnDrawsTheCaptionOnSeveralLines;
    procedure TestCJKWrapsBetweenCharacters;
    procedure TestTheBoxSitsBesideTheFirstLine;
    procedure TestAutoSizeTakesTheHeightAndLeavesTheWidth;
    procedure TestTheFloorDoesNotHoldTheCaptionWidth;
    procedure TestTheRadioButtonWrapsToo;
  end;

  TChoiceGroupWordWrapTest = class(TTestCase)
  private
    FForm: TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestRadioGroupGivesAWrappedItemATallerRow;
    procedure TestRadioGroupWithShortItemsIsLaidOutAsWithout;
    procedure TestCheckGroupGivesAWrappedItemATallerRow;
    procedure TestCheckGroupWithShortItemsIsLaidOutAsWithout;
    procedure TestNewItemsWrapToo;
  end;

implementation

type
  TBoxAccess = class(TTyCheckBox)
  public
    procedure DoRender(ACanvas: TCanvas; const ARect: TRect);
    procedure Preferred(out W, H: Integer);
  end;
  TRadioAccess = class(TTyRadioButton)
  public
    procedure DoRender(ACanvas: TCanvas; const ARect: TRect);
  end;

const
  LongCaption = 'Remember this choice the next time the program starts';

procedure TBoxAccess.DoRender(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

procedure TBoxAccess.Preferred(out W, H: Integer);
begin
  W := -1;
  H := -1;
  CalculatePreferredSize(W, H, True);
end;

procedure TRadioAccess.DoRender(ACanvas: TCanvas; const ARect: TRect);
begin
  RenderTo(ACanvas, ARect, 96);
end;

function LogText(const AEntry: string): string;
var
  p: Integer;
begin
  Result := AEntry;
  p := Pos(#9, Result);
  if p > 0 then Result := Copy(Result, 1, p - 1);
end;

{ ---- TChoiceWordWrapTest ---- }

procedure TChoiceWordWrapTest.SetUp;
begin
  FLog := TStringList.Create;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
end;

procedure TChoiceWordWrapTest.TearDown;
begin
  TyPainterTextLogForTest(nil);
  FreeAndNil(FForm);
  FLog.Free;
end;

function TChoiceWordWrapTest.LoggedLines: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to FLog.Count - 1 do
  begin
    if i > 0 then Result := Result + '|';
    Result := Result + LogText(FLog[i]);
  end;
end;

procedure RenderLogged(ALog: TStringList; AControl: TControl; AW, AH: Integer);
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AW, AH);
    ALog.Clear;
    TyPainterTextLogForTest(ALog);
    try
      if AControl is TBoxAccess then
        TBoxAccess(AControl).DoRender(bmp.Canvas, Rect(0, 0, AW, AH))
      else
        TRadioAccess(AControl).DoRender(bmp.Canvas, Rect(0, 0, AW, AH));
    finally
      TyPainterTextLogForTest(nil);
    end;
  finally
    bmp.Free;
  end;
end;

procedure TChoiceWordWrapTest.TestOffByDefault;
var
  cb: TTyCheckBox;
  rb: TTyRadioButton;
  rg: TTyRadioGroup;
  cg: TTyCheckGroup;
begin
  cb := TTyCheckBox.Create(FForm);
  rb := TTyRadioButton.Create(FForm);
  rg := TTyRadioGroup.Create(FForm);
  cg := TTyCheckGroup.Create(FForm);
  AssertFalse('check box', cb.WordWrap);
  AssertFalse('radio button', rb.WordWrap);
  AssertFalse('radio group', rg.WordWrap);
  AssertFalse('check group', cg.WordWrap);
end;

procedure TChoiceWordWrapTest.TestOffDrawsOneLine;
var
  cb: TBoxAccess;
begin
  cb := TBoxAccess.Create(FForm);
  cb.Parent := FForm;
  cb.Caption := LongCaption;
  cb.SetBounds(0, 0, 120, 80);
  RenderLogged(FLog, cb, 120, 80);
  AssertEquals('one DrawText, the whole caption (cut to the width by the painter)',
    LongCaption, LoggedLines);
end;

procedure TChoiceWordWrapTest.TestOnDrawsTheCaptionOnSeveralLines;
var
  cb: TBoxAccess;
begin
  cb := TBoxAccess.Create(FForm);
  cb.Parent := FForm;
  cb.Caption := LongCaption;
  cb.WordWrap := True;
  cb.SetBounds(0, 0, 140, 120);
  RenderLogged(FLog, cb, 140, 120);
  AssertTrue('several lines: ' + LoggedLines, FLog.Count >= 3);
  AssertEquals('the lines are the caption, broken at its spaces', LongCaption,
    StringReplace(LoggedLines, '|', ' ', [rfReplaceAll]));
end;

procedure TChoiceWordWrapTest.TestCJKWrapsBetweenCharacters;
const
  Cjk = '下次启动程序时记住这个选择并且不再询问';
var
  cb: TBoxAccess;
begin
  cb := TBoxAccess.Create(FForm);
  cb.Parent := FForm;
  cb.Caption := Cjk;
  cb.WordWrap := True;
  cb.SetBounds(0, 0, 110, 160);
  RenderLogged(FLog, cb, 110, 160);
  AssertTrue('CJK text has no spaces and still wraps: ' + LoggedLines, FLog.Count >= 2);
  AssertEquals('nothing lost or doubled between the lines', Cjk,
    StringReplace(LoggedLines, '|', '', [rfReplaceAll]));
end;

{ The rows of ABmp, between AX0 and AX1, that hold a pixel APred accepts: the first and last. }
type
  TPixelPred = function(const C: TBGRAPixel): Boolean;

function IsAccent(const C: TBGRAPixel): Boolean;
begin
  Result := (C.blue > C.red + 60) and (C.alpha > 0);
end;

function IsInk(const C: TBGRAPixel): Boolean;
begin
  Result := (C.red < 120) and (C.green < 120) and (C.blue < 120) and (C.alpha > 0);
end;

function RowSpan(ABmp: TBGRABitmap; AX0, AX1, AY0, AY1: Integer; APred: TPixelPred;
  out AFirst, ALast: Integer): Boolean;
var
  x, y: Integer;
begin
  AFirst := -1;
  ALast := -1;
  for y := AY0 to AY1 - 1 do
    for x := AX0 to AX1 - 1 do
      if APred(ABmp.GetPixel(x, y)) then
      begin
        if AFirst < 0 then AFirst := y;
        ALast := y;
        Break;
      end;
  Result := AFirst >= 0;
end;

procedure TChoiceWordWrapTest.TestTheBoxSitsBesideTheFirstLine;
const
  W = 150;
  H = 120;
var
  cb: TBoxAccess;
  bmp: TBitmap;
  shot: TBGRABitmap;
  b0, b1, t0, t1, y, boxMid, lineMid: Integer;
  inkRow: Boolean;
begin
  cb := TBoxAccess.Create(FForm);
  cb.Parent := FForm;
  cb.Caption := LongCaption;
  cb.Checked := True;      // the accent fill finds the box
  cb.WordWrap := True;
  cb.SetBounds(0, 0, W, H);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(W, H);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, W, H);
    cb.DoRender(bmp.Canvas, Rect(0, 0, W, H));
    shot := TBGRABitmap.Create(bmp);
    try
      AssertTrue('the box is drawn', RowSpan(shot, 0, 24, 0, H, @IsAccent, b0, b1));
      boxMid := (b0 + b1) div 2;
      { The caption's first line: the first band of ink rows right of the box. }
      t0 := -1;
      t1 := -1;
      for y := 0 to H - 1 do
      begin
        inkRow := RowSpan(shot, 30, W, y, y + 1, @IsInk, b0, b1);
        if inkRow and (t0 < 0) then t0 := y;
        if (t0 >= 0) and inkRow then t1 := y;
        if (t0 >= 0) and not inkRow then Break;
      end;
      AssertTrue('the caption is drawn', t0 >= 0);
      lineMid := (t0 + t1) div 2;
      AssertTrue(Format('the box is in the upper part, not centred on the control (box mid %d, control mid %d)',
        [boxMid, H div 2]), boxMid < H div 2 - 8);
      AssertTrue(Format('beside the first line (box mid %d, first line mid %d)', [boxMid, lineMid]),
        Abs(boxMid - lineMid) <= 4);
    finally
      shot.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure TChoiceWordWrapTest.TestAutoSizeTakesTheHeightAndLeavesTheWidth;
var
  cb: TBoxAccess;
  w, hNarrow, hWide, hOne: Integer;
begin
  cb := TBoxAccess.Create(FForm);
  cb.Parent := FForm;
  cb.Font.PixelsPerInch := 96;
  cb.Caption := LongCaption;
  cb.Preferred(w, hOne);
  AssertTrue('without WordWrap: a width, no height', (w > 0) and (hOne = 0));
  cb.WordWrap := True;
  cb.SetBounds(0, 0, 100, 22);
  cb.Preferred(w, hNarrow);
  AssertEquals('wrapping: no opinion on the width', 0, w);
  cb.SetBounds(0, 0, 400, 22);
  cb.Preferred(w, hWide);
  AssertTrue(Format('narrower takes more lines (%d at 100 px, %d at 400 px)', [hNarrow, hWide]),
    hNarrow > hWide);
  AssertEquals('PreferredHeightAt says the same', hNarrow, cb.PreferredHeightAt(100));
  AssertTrue('at least one line and the box', hWide >= cb.Constraints.MinHeight);
end;

procedure TChoiceWordWrapTest.TestTheFloorDoesNotHoldTheCaptionWidth;
var
  cb: TBoxAccess;
  full: Integer;
begin
  cb := TBoxAccess.Create(FForm);
  cb.Parent := FForm;
  cb.Font.PixelsPerInch := 96;
  cb.Caption := LongCaption;
  full := cb.Constraints.MinWidth;
  AssertTrue('without WordWrap the floor is the whole caption', full > 150);
  cb.WordWrap := True;
  AssertTrue(Format('wrapping, only the box and its gap (%d)', [cb.Constraints.MinWidth]),
    (cb.Constraints.MinWidth > 0) and (cb.Constraints.MinWidth < 40));
  cb.SetBounds(0, 0, 90, 60);
  AssertEquals('so a narrow width stays', 90, cb.Width);
  cb.WordWrap := False;
  AssertEquals('off again, the floor is the caption''s', full, cb.Constraints.MinWidth);
end;

procedure TChoiceWordWrapTest.TestTheRadioButtonWrapsToo;
var
  rb: TRadioAccess;
begin
  rb := TRadioAccess.Create(FForm);
  rb.Parent := FForm;
  rb.Caption := LongCaption;
  rb.WordWrap := True;
  rb.SetBounds(0, 0, 140, 120);
  RenderLogged(FLog, rb, 140, 120);
  AssertTrue('several lines: ' + LoggedLines, FLog.Count >= 3);
  AssertEquals(LongCaption, StringReplace(LoggedLines, '|', ' ', [rfReplaceAll]));
  AssertTrue('taller at a narrow width', rb.PreferredHeightAt(100) > rb.PreferredHeightAt(400));
  rb.WordWrap := False;
  RenderLogged(FLog, rb, 140, 120);
  AssertEquals('off: one line', 1, FLog.Count);
end;

{ ---- TChoiceGroupWordWrapTest ---- }

procedure TChoiceGroupWordWrapTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 500);
end;

procedure TChoiceGroupWordWrapTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TChoiceGroupWordWrapTest.TestRadioGroupGivesAWrappedItemATallerRow;
var
  g: TTyRadioGroup;
  i: Integer;
begin
  g := TTyRadioGroup.Create(FForm);
  g.Parent := FForm;
  g.Font.PixelsPerInch := 96;
  g.SetBounds(0, 0, 160, 300);
  g.Items.Add('Short');
  g.Items.Add(LongCaption);
  g.Items.Add('Short again');
  AssertEquals('off: rows alike', g.Buttons[0].Height, g.Buttons[1].Height);
  g.WordWrap := True;
  for i := 0 to 2 do
    AssertTrue('each item wraps', g.Buttons[i].WordWrap);
  AssertTrue(Format('the long item''s row is taller (%d > %d)',
    [g.Buttons[1].Height, g.Buttons[0].Height]), g.Buttons[1].Height > g.Buttons[0].Height);
  AssertEquals('as tall as the item needs in its column',
    g.Buttons[1].PreferredHeightAt(g.Buttons[1].Width), g.Buttons[1].Height);
  AssertTrue('the rows do not overlap',
    (g.Buttons[1].Top >= g.Buttons[0].Top + g.Buttons[0].Height) and
    (g.Buttons[2].Top >= g.Buttons[1].Top + g.Buttons[1].Height));
  g.WordWrap := False;
  AssertFalse('off again, the items do not wrap', g.Buttons[1].WordWrap);
  AssertEquals('and the rows are alike', g.Buttons[0].Height, g.Buttons[1].Height);
end;

procedure TChoiceGroupWordWrapTest.TestRadioGroupWithShortItemsIsLaidOutAsWithout;
var
  g: TTyRadioGroup;
  before: array[0..3] of TRect;
  i: Integer;
begin
  g := TTyRadioGroup.Create(FForm);
  g.Parent := FForm;
  g.Font.PixelsPerInch := 96;
  g.SetBounds(0, 0, 300, 200);
  g.Columns := 2;
  g.Items.CommaText := 'One,Two,Three,Four';
  for i := 0 to 3 do before[i] := g.Buttons[i].BoundsRect;
  g.WordWrap := True;
  for i := 0 to 3 do
    AssertTrue(Format('item %d keeps its place and size', [i]),
      EqualRect(before[i], g.Buttons[i].BoundsRect));
end;

procedure TChoiceGroupWordWrapTest.TestCheckGroupGivesAWrappedItemATallerRow;
var
  g: TTyCheckGroup;
begin
  g := TTyCheckGroup.Create(FForm);
  g.Parent := FForm;
  g.Font.PixelsPerInch := 96;
  g.SetBounds(0, 0, 160, 300);
  g.Items.Add('Short');
  g.Items.Add(LongCaption);
  g.Items.Add('Short again');
  g.WordWrap := True;
  AssertTrue('each item wraps', g.Buttons[1].WordWrap);
  AssertTrue('the long item''s row is taller', g.Buttons[1].Height > g.Buttons[0].Height);
  AssertEquals('as tall as the item needs',
    g.Buttons[1].PreferredHeightAt(g.Buttons[1].Width), g.Buttons[1].Height);
  AssertEquals('the rows stack from the top, the next one right below',
    g.Buttons[1].Top + g.Buttons[1].Height, g.Buttons[2].Top);
end;

procedure TChoiceGroupWordWrapTest.TestCheckGroupWithShortItemsIsLaidOutAsWithout;
var
  g: TTyCheckGroup;
  before: array[0..3] of TRect;
  i: Integer;
begin
  g := TTyCheckGroup.Create(FForm);
  g.Parent := FForm;
  g.Font.PixelsPerInch := 96;
  g.SetBounds(0, 0, 300, 200);
  g.Columns := 2;
  g.ColumnLayout := clVerticalThenHorizontal;
  g.Items.CommaText := 'One,Two,Three,Four';
  for i := 0 to 3 do before[i] := g.Buttons[i].BoundsRect;
  g.WordWrap := True;
  for i := 0 to 3 do
    AssertTrue(Format('item %d keeps its place and size', [i]),
      EqualRect(before[i], g.Buttons[i].BoundsRect));
end;

procedure TChoiceGroupWordWrapTest.TestNewItemsWrapToo;
var
  rg: TTyRadioGroup;
  cg: TTyCheckGroup;
begin
  rg := TTyRadioGroup.Create(FForm);
  rg.Parent := FForm;
  rg.WordWrap := True;
  rg.Items.Add('Added after');
  AssertTrue('a radio made after WordWrap was set wraps', rg.Buttons[0].WordWrap);
  cg := TTyCheckGroup.Create(FForm);
  cg.Parent := FForm;
  cg.WordWrap := True;
  cg.Items.Add('Added after');
  AssertTrue('a box made after WordWrap was set wraps', cg.Buttons[0].WordWrap);
end;

initialization
  RegisterTest(TChoiceWordWrapTest);
  RegisterTest(TChoiceGroupWordWrapTest);
end.
