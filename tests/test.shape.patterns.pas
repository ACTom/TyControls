unit test.shape.patterns;
{$mode objfpc}{$H+}
{ #453. TTyShape's dashed outline and hatched fill (VCL's Pen.Style / Brush.Style): the pure
  dash and hatch maths, the two properties as views of their tokens, and the paint. }
interface
uses
  Classes, SysUtils, Types, Math, fpcunit, testregistry, Graphics, BGRABitmap,
  BGRABitmapTypes, tyControls.Types, tyControls.Controller, tyControls.Shape;

type
  TShapePatternTest = class(TTestCase)
  published
    procedure TestNamedDashesInLineWidths;
    procedure TestLengthsAreLogicalPxOverTheWidth;
    procedure TestUnreadableLengthsAreSolid;
    procedure TestWordsMapBothWays;
    procedure TestHorizontalHatchAnchoredAtOrigin;
    procedure TestVerticalAndCrossHatch;
    procedure TestDiagonalDirections;
    procedure TestNoHatchForSolidClearOrNoSpacing;
    procedure TestPenStyleIsAViewOfTheToken;
    procedure TestBrushStyleIsAViewOfTheToken;
    procedure TestHandWrittenValueSurvivesTheProperty;
    procedure TestInForceFollowsTheTheme;
    procedure TestDashedOutlineHasGaps;
    procedure TestSolidOutlineHasNoGaps;
    procedure TestHatchLeavesGroundBetweenLines;
    procedure TestClearBrushFillsNothing;
    procedure TestHatchDoesNotChangeTheHitArea;
  end;

implementation

type
  TShapeAccess = class(TTyShape)
  public
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
  end;

procedure TShapeAccess.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

procedure AssertPattern(const AMsg: string; const AExpect: array of Single;
  const AGot: TBGRAPenStyle);
var
  i: Integer;
begin
  TAssert.AssertEquals(AMsg + ' length', Length(AExpect), Length(AGot));
  for i := 0 to High(AExpect) do
    TAssert.AssertEquals(AMsg + ' [' + IntToStr(i) + ']', AExpect[i], AGot[i], 1e-4);
end;

procedure TShapePatternTest.TestNamedDashesInLineWidths;
begin
  AssertPattern('dashed', [3, 3], TyShapeDashPattern('dashed', 1, 96));
  AssertPattern('dotted', [1, 1], TyShapeDashPattern('dotted', 1, 96));
  AssertPattern('dash-dot', [3, 2, 1, 2], TyShapeDashPattern('dash-dot', 1, 96));
  AssertPattern('dash-dot-dot', [3, 2, 1, 2, 1, 2], TyShapeDashPattern('dash-dot-dot', 1, 96));
  // in WIDTHS: a 4 px border and 200 % change nothing in the pattern
  AssertPattern('dashed at 4 px, 192 ppi', [3, 3], TyShapeDashPattern('dashed', 4, 192));
  AssertPattern('case and blanks', [3, 3], TyShapeDashPattern('  DASHED ', 1, 96));
  AssertEquals('solid', 0, Length(TyShapeDashPattern('solid', 1, 96)));
  AssertEquals('empty', 0, Length(TyShapeDashPattern('', 1, 96)));
end;

procedure TShapePatternTest.TestLengthsAreLogicalPxOverTheWidth;
begin
  // 6px 3px on a 2 px line at 96 ppi = 3 and 1.5 widths
  AssertPattern('6px 3px / 2', [3, 1.5], TyShapeDashPattern('6px 3px', 2, 96));
  // at 192 ppi the px double and so does the device width: the same widths, not twice
  AssertPattern('6px 3px / 4 at 192', [3, 1.5], TyShapeDashPattern('6px 3px', 4, 192));
  // at 192 ppi with a 2 px device line: the px double alone
  AssertPattern('6px 3px / 2 at 192', [6, 3], TyShapeDashPattern('6px 3px', 2, 192));
  // an odd list repeats (SVG); bare numbers and commas are fine
  AssertPattern('odd list', [4, 4], TyShapeDashPattern('4', 1, 96));
  AssertPattern('three', [5, 2, 1, 5, 2, 1], TyShapeDashPattern('5, 2 1', 1, 96));
  AssertPattern('decimal', [1.5, 1.5], TyShapeDashPattern('1.5px 1.5px', 1, 96));
end;

procedure TShapePatternTest.TestUnreadableLengthsAreSolid;
begin
  AssertEquals('all zero', 0, Length(TyShapeDashPattern('0 0', 1, 96)));
  AssertEquals('negative', 0, Length(TyShapeDashPattern('4 -1', 1, 96)));
  AssertEquals('garbage', 0, Length(TyShapeDashPattern('wavy', 1, 96)));
  AssertEquals('one bad of two', 0, Length(TyShapeDashPattern('4 x', 1, 96)));
  AssertEquals('no width', 0, Length(TyShapeDashPattern('4 2', 0, 96)));
end;

procedure TShapePatternTest.TestWordsMapBothWays;
var
  p: TTyShapePenStyle;
  b: TTyShapeBrushStyle;
begin
  for p := Succ(spsTheme) to High(TTyShapePenStyle) do
    AssertTrue('pen ' + TyShapePenStyleWords[p],
      TyShapePenStyleOf(TyShapePenStyleWords[p]) = p);
  for b := Succ(sbsTheme) to High(TTyShapeBrushStyle) do
    AssertTrue('brush ' + TyShapeBrushStyleWords[b],
      TyShapeBrushStyleOf(TyShapeBrushStyleWords[b]) = b);
  AssertTrue('unknown pen', TyShapePenStyleOf('6px 2px') = spsTheme);
  AssertTrue('unknown brush', TyShapeBrushStyleOf('plaid') = sbsTheme);
  AssertTrue('brush case', TyShapeBrushStyleOf(' DiagCross ') = sbsDiagCross);
end;

procedure TShapePatternTest.TestHorizontalHatchAnchoredAtOrigin;
var
  s: TTyShapeSegmentArray;
begin
  s := TyShapeHatchSegments(sbsHorizontal, Rect(0, 0, 20, 20), 8, 1);
  AssertEquals('three rows', 3, Length(s));
  AssertEquals('row 0 on a pixel centre', 0.5, s[0].A.y, 1e-6);
  AssertEquals('row 1', 8.5, s[1].A.y, 1e-6);
  AssertEquals('row 2', 16.5, s[2].A.y, 1e-6);
  AssertEquals('horizontal', s[1].A.y, s[1].B.y, 1e-6);
  AssertEquals('from the left edge', 0, s[1].A.x, 1e-6);
  AssertEquals('to the right edge', 20, s[1].B.x, 1e-6);
  // a rect that starts at 5 keeps the grid of the origin: rows 8.5 and 16.5 only
  s := TyShapeHatchSegments(sbsHorizontal, Rect(5, 5, 20, 20), 8, 1);
  AssertEquals('anchored rows', 2, Length(s));
  AssertEquals('anchored first', 8.5, s[0].A.y, 1e-6);
  // an even width sits on the pixel edge
  s := TyShapeHatchSegments(sbsHorizontal, Rect(0, 0, 20, 20), 8, 2);
  AssertEquals('even width on an edge', 8, s[1].A.y, 1e-6);
end;

procedure TShapePatternTest.TestVerticalAndCrossHatch;
var
  s: TTyShapeSegmentArray;
  i, nh, nv: Integer;
begin
  s := TyShapeHatchSegments(sbsVertical, Rect(0, 0, 20, 12), 8, 1);
  AssertEquals('three columns', 3, Length(s));
  AssertEquals('column 1', 8.5, s[1].A.x, 1e-6);
  AssertEquals('vertical', s[1].A.x, s[1].B.x, 1e-6);
  AssertEquals('top', 0, s[1].A.y, 1e-6);
  AssertEquals('bottom', 12, s[1].B.y, 1e-6);
  s := TyShapeHatchSegments(sbsCross, Rect(0, 0, 20, 12), 8, 1);
  nh := 0; nv := 0;
  for i := 0 to High(s) do
    if SameValue(s[i].A.y, s[i].B.y) then Inc(nh)
    else if SameValue(s[i].A.x, s[i].B.x) then Inc(nv);
  AssertEquals('cross: rows', 2, nh);
  AssertEquals('cross: columns', 3, nv);
end;

procedure TShapePatternTest.TestDiagonalDirections;
var
  s: TTyShapeSegmentArray;
  i, cover: Integer;
  c: Single;
begin
  { '\' = GDI's HS_FDIAGONAL: x grows with y, x - y constant and a multiple of the spacing }
  s := TyShapeHatchSegments(sbsFDiagonal, Rect(0, 0, 16, 16), 8, 1);
  AssertTrue('forward: some', Length(s) > 0);
  for i := 0 to High(s) do
  begin
    AssertTrue('forward goes down-right', (s[i].B.x > s[i].A.x) and (s[i].B.y > s[i].A.y));
    c := s[i].A.x - s[i].A.y;
    AssertEquals('forward: one line', c, s[i].B.x - s[i].B.y, 1e-6);
    AssertEquals('forward: on the grid', 0, Frac(Abs(c) / 8), 1e-6);
  end;
  { every pixel centre on the main diagonal is on a stroke: the strokes cover the rect }
  cover := 0;
  for i := 0 to High(s) do
    if SameValue(s[i].A.x - s[i].A.y, 0) then Inc(cover);
  AssertEquals('forward: the line through the origin', 1, cover);
  for i := 0 to High(s) do
    if SameValue(s[i].A.x - s[i].A.y, -16) or SameValue(s[i].A.x - s[i].A.y, 16) then
      Inc(cover);
  AssertEquals('forward: and the corners', 3, cover);

  { '/' = HS_BDIAGONAL: x falls as y grows, x + y constant }
  s := TyShapeHatchSegments(sbsBDiagonal, Rect(0, 0, 16, 16), 8, 1);
  AssertTrue('backward: some', Length(s) > 0);
  for i := 0 to High(s) do
  begin
    AssertTrue('backward goes down-left', (s[i].B.x < s[i].A.x) and (s[i].B.y > s[i].A.y));
    AssertEquals('backward: one line', s[i].A.x + s[i].A.y, s[i].B.x + s[i].B.y, 1e-6);
  end;
  s := TyShapeHatchSegments(sbsDiagCross, Rect(0, 0, 16, 16), 8, 1);
  AssertEquals('diag cross = both',
    Length(TyShapeHatchSegments(sbsFDiagonal, Rect(0, 0, 16, 16), 8, 1))
    + Length(TyShapeHatchSegments(sbsBDiagonal, Rect(0, 0, 16, 16), 8, 1)), Length(s));
end;

procedure TShapePatternTest.TestNoHatchForSolidClearOrNoSpacing;
begin
  AssertEquals('solid', 0, Length(TyShapeHatchSegments(sbsSolid, Rect(0, 0, 20, 20), 8, 1)));
  AssertEquals('clear', 0, Length(TyShapeHatchSegments(sbsClear, Rect(0, 0, 20, 20), 8, 1)));
  AssertEquals('theme', 0, Length(TyShapeHatchSegments(sbsTheme, Rect(0, 0, 20, 20), 8, 1)));
  AssertEquals('spacing 0', 0, Length(TyShapeHatchSegments(sbsCross, Rect(0, 0, 20, 20), 0, 1)));
  AssertEquals('empty rect', 0, Length(TyShapeHatchSegments(sbsCross, Rect(0, 0, 0, 20), 8, 1)));
end;

procedure TShapePatternTest.TestPenStyleIsAViewOfTheToken;
var
  sh: TTyShape;
begin
  sh := TTyShape.Create(nil);
  try
    AssertTrue('default theme', sh.PenStyle = spsTheme);
    sh.PenStyle := spsDashDot;
    AssertEquals('written into StyleOverride', '--shape-pen-style: dash-dot;',
      Trim(sh.StyleOverride));
    AssertTrue('read back', sh.PenStyle = spsDashDot);
    AssertTrue('in force', sh.PenStyleInForce = spsDashDot);
    sh.PenStyle := spsTheme;
    AssertEquals('theme takes the declaration out', '', Trim(sh.StyleOverride));
    sh.StyleOverride := 'background: red; --shape-pen-style: dotted;';
    AssertTrue('read from a hand-written override', sh.PenStyle = spsDot);
  finally
    sh.Free;
  end;
end;

procedure TShapePatternTest.TestBrushStyleIsAViewOfTheToken;
var
  sh: TTyShape;
begin
  sh := TTyShape.Create(nil);
  try
    AssertTrue('default theme', sh.BrushStyle = sbsTheme);
    sh.BrushStyle := sbsBDiagonal;
    AssertEquals('written', '--shape-brush-style: bdiagonal;', Trim(sh.StyleOverride));
    AssertTrue('read back', sh.BrushStyle = sbsBDiagonal);
    AssertTrue('in force', sh.BrushStyleInForce = sbsBDiagonal);
    sh.BrushStyle := sbsClear;
    AssertEquals('rewritten in place', '--shape-brush-style: none;', Trim(sh.StyleOverride));
    sh.BrushStyle := sbsTheme;
    AssertEquals('taken out', '', Trim(sh.StyleOverride));
  finally
    sh.Free;
  end;
end;

procedure TShapePatternTest.TestHandWrittenValueSurvivesTheProperty;
var
  sh: TTyShape;
  before: string;
begin
  sh := TTyShape.Create(nil);
  try
    before := 'border-color: red; --shape-pen-style: 6px 2px;';
    sh.StyleOverride := before;
    AssertTrue('a list of lengths reads as theme', sh.PenStyle = spsTheme);
    sh.PenStyle := spsTheme;   // what the Object Inspector does on a copy / Assign
    AssertEquals('not rewritten', before, sh.StyleOverride);
    AssertTrue('drawn solid-or-as-written, never theme', sh.PenStyleInForce = spsSolid);
  finally
    sh.Free;
  end;
end;

procedure TShapePatternTest.TestInForceFollowsTheTheme;
var
  sh: TTyShape;
  ctl: TTyStyleController;
begin
  sh := TTyShape.Create(nil);
  ctl := TTyStyleController.Create(nil);
  try
    AssertTrue('base theme pen', sh.PenStyleInForce = spsSolid);
    AssertTrue('base theme brush', sh.BrushStyleInForce = sbsSolid);
    ctl.LoadThemeCss(':root { --shape-pen-style: dotted; --shape-brush-style: cross; }');
    sh.Controller := ctl;
    AssertTrue('theme pen', sh.PenStyleInForce = spsDot);
    AssertTrue('theme brush', sh.BrushStyleInForce = sbsCross);
    AssertTrue('the property still says nothing of its own', sh.PenStyle = spsTheme);
  finally
    sh.Free;
    ctl.Free;
  end;
end;

const
  RW = 64;
  RH = 48;

{ Render ASh (a controller with a red fill, blue 2 px border) on a black ground. }
function RenderShape(ASh: TShapeAccess): TBGRABitmap;
var
  bmp: TBitmap;
begin
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(RW, RH);
    bmp.Canvas.Brush.Color := clBlack;
    bmp.Canvas.FillRect(0, 0, RW, RH);
    ASh.SetBounds(0, 0, RW, RH);
    ASh.Font.PixelsPerInch := 96;
    ASh.RenderTo(bmp.Canvas, Rect(0, 0, RW, RH), 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

function IsBlue(const P: TBGRAPixel): Boolean;
begin
  Result := (P.blue > 150) and (P.red < 100);
end;

function IsRed(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red > 150) and (P.blue < 100);
end;

function IsGround(const P: TBGRAPixel): Boolean;
begin
  Result := (P.red < 40) and (P.green < 40) and (P.blue < 40);
end;

function NewController: TTyStyleController;
begin
  Result := TTyStyleController.Create(nil);
  Result.LoadThemeCss('TyShape { background: #FF0000; border-color: #0000FF; '
    + 'border-width: 2px; border-style: solid; }');
end;

{ How many runs of border ink the top stroke row breaks into, between x 4 and RW - 4. }
function TopRowRuns(AImg: TBGRABitmap): Integer;
var
  x: Integer;
  was, inked: Boolean;
begin
  Result := 0;
  was := False;
  for x := 4 to RW - 5 do
  begin
    inked := IsBlue(AImg.GetPixel(x, 1));
    if inked and not was then Inc(Result);
    was := inked;
  end;
end;

procedure TShapePatternTest.TestDashedOutlineHasGaps;
var
  sh: TShapeAccess;
  ctl: TTyStyleController;
  img: TBGRABitmap;
begin
  sh := TShapeAccess.Create(nil);
  ctl := NewController;
  img := nil;
  try
    sh.Controller := ctl;
    sh.PenStyle := spsDash;
    img := RenderShape(sh);
    // 2 px border, dashed = 6 px dash 6 px gap: 56 px of top edge break into several runs
    AssertTrue('dashed top edge breaks up: ' + IntToStr(TopRowRuns(img)), TopRowRuns(img) >= 3);
    AssertTrue('a gap shows the fill, not the border', IsRed(img.GetPixel(RW div 2, RH div 2)));
  finally
    img.Free;
    sh.Free;
    ctl.Free;
  end;
end;

procedure TShapePatternTest.TestSolidOutlineHasNoGaps;
var
  sh: TShapeAccess;
  ctl: TTyStyleController;
  img: TBGRABitmap;
begin
  sh := TShapeAccess.Create(nil);
  ctl := NewController;
  img := nil;
  try
    sh.Controller := ctl;
    img := RenderShape(sh);
    AssertEquals('solid top edge is one run', 1, TopRowRuns(img));
  finally
    img.Free;
    sh.Free;
    ctl.Free;
  end;
end;

procedure TShapePatternTest.TestHatchLeavesGroundBetweenLines;
var
  sh: TShapeAccess;
  ctl: TTyStyleController;
  img: TBGRABitmap;
begin
  sh := TShapeAccess.Create(nil);
  ctl := NewController;
  img := nil;
  try
    sh.Controller := ctl;
    sh.BrushStyle := sbsHorizontal;
    img := RenderShape(sh);
    // rows 8, 16, 24 (y = k*8 + 0.5, 1 px) carry the fill; the rows between show the ground
    AssertTrue('hatch row 16 is fill', IsRed(img.GetPixel(RW div 2, 16)));
    AssertTrue('hatch row 24 is fill', IsRed(img.GetPixel(RW div 2, 24)));
    AssertTrue('row 20 is the ground', IsGround(img.GetPixel(RW div 2, 20)));
    AssertTrue('row 12 is the ground', IsGround(img.GetPixel(RW div 2, 12)));
    AssertTrue('the border is still drawn', IsBlue(img.GetPixel(RW div 2, 1)));
    // vertical: the columns instead
    sh.BrushStyle := sbsVertical;
    img.Free; img := nil;
    img := RenderShape(sh);
    AssertTrue('column 16 is fill', IsRed(img.GetPixel(16, RH div 2)));
    AssertTrue('column 20 is the ground', IsGround(img.GetPixel(20, RH div 2)));
  finally
    img.Free;
    sh.Free;
    ctl.Free;
  end;
end;

procedure TShapePatternTest.TestClearBrushFillsNothing;
var
  sh: TShapeAccess;
  ctl: TTyStyleController;
  img: TBGRABitmap;
begin
  sh := TShapeAccess.Create(nil);
  ctl := NewController;
  img := nil;
  try
    sh.Controller := ctl;
    img := RenderShape(sh);
    AssertTrue('solid: the middle is fill', IsRed(img.GetPixel(RW div 2, RH div 2)));
    img.Free; img := nil;
    sh.BrushStyle := sbsClear;
    img := RenderShape(sh);
    AssertTrue('clear: the middle is the ground', IsGround(img.GetPixel(RW div 2, RH div 2)));
    AssertTrue('clear: the border stays', IsBlue(img.GetPixel(RW div 2, 1)));
  finally
    img.Free;
    sh.Free;
    ctl.Free;
  end;
end;

procedure TShapePatternTest.TestHatchDoesNotChangeTheHitArea;
var
  sh: TTyShape;
  ctl: TTyStyleController;
begin
  sh := TTyShape.Create(nil);
  ctl := NewController;
  try
    sh.Controller := ctl;
    sh.SetBounds(0, 0, RW, RH);
    sh.Shape := tskEllipse;
    sh.BrushStyle := sbsCross;
    sh.PenStyle := spsDot;
    AssertTrue('between hatch lines is still the shape', sh.PtInShape(Point(RW div 2 + 3, RH div 2 + 3)));
    AssertFalse('the corner is still not', sh.PtInShape(Point(1, 1)));
  finally
    sh.Free;
    ctl.Free;
  end;
end;

initialization
  RegisterTest(TShapePatternTest);
end.
