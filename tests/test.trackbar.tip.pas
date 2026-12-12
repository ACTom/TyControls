unit test.trackbar.tip;
{$mode objfpc}{$H+}
{ #425: the value tip that follows a dragged thumb (PositionToolTip) on TTyTrackBar and the
  multi-thumb bars. Where the tip goes is a pure function (TyTrackTipRect); when it is shown,
  with what text and beside which thumb is watched through the ShowPositionTip /
  HidePositionTip seam, so no window appears on the screen. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Graphics, LCLType, fpcunit, testregistry,
  tyControls.TrackBar, tyControls.MultiTrackBar;
type
  TTrackTipGeometryTest = class(TTestCase)
  published
    procedure TestEachSideOfTheThumb;
    procedure TestNoneIsEmpty;
    procedure TestTheTipStaysOnTheWorkArea;
    procedure TestTheText;
  end;

  TTrackTipTest = class(TTestCase)
  private
    FForm: TForm;
    procedure FormatLevel(Sender: TObject; AValue: Integer; var AText: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestOffByDefault;
    procedure TestADragShowsFollowsAndHides;
    procedure TestNoneShowsNothing;
    procedure TestKeysShowNothing;
    procedure TestTheFormatAndTheEvent;
    procedure TestALostCaptureTakesTheTipAway;
    procedure TestMultiBarTipFollowsTheDraggedThumb;
    procedure TestMultiBarDraggedOffShowsNoTip;
    procedure TestRangeBarSpanDragShowsNoTip;
    { Review of #425: the capture taken away mid-drag (Alt+Tab, a modal dialog from an event)
      takes the tip away at once, as on TTyTrackBar. }
    procedure TestMultiBarLostCaptureTakesTheTipAway;
    { Review of #425: the second press of a double-click on a gradient stop opens the colour
      dialog -- the tip is neither shown by that press nor left up over the dialog. }
    procedure TestGradientDoubleClickLeavesNoTipOverTheDialog;
  end;

implementation

type
  { Records the tip requests instead of showing a window. }
  TTipBar = class(TTyTrackBar)
  public
    Shown: TStringList;
    LastThumb: TRect;
    Hides: Integer;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ShowPositionTip(const AText: string; const AThumb: TRect); override;
    procedure HidePositionTip; override;
    procedure Press(X, Y: Integer);
    procedure Move(X, Y: Integer);
    procedure Release(X, Y: Integer);
    procedure LoseCapture;
    procedure PressKey(AKey: Word);
  end;

  TTipMulti = class(TTyMultiTrackBar)
  public
    Shown: TStringList;
    Hides: Integer;
    procedure LoseCapture;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ShowPositionTip(const AText: string; const AThumb: TRect); override;
    procedure HidePositionTip; override;
    procedure Press(X, Y: Integer);
    procedure Move(X, Y: Integer);
    procedure Release(X, Y: Integer);
  end;

  { Records whether the tip is up, and whether it was up when the stop's colour was edited. }
  TTipGradient = class(TTyGradientTrackBar)
  public
    Shows: Integer;
    TipUp: Boolean;
    TipUpAtEdit: Boolean;
    Edits: Integer;
    procedure ShowPositionTip(const AText: string; const AThumb: TRect); override;
    procedure HidePositionTip; override;
    procedure Press(X, Y: Integer; AShift: TShiftState);
    procedure Release(X, Y: Integer);
    procedure EditColor(Sender: TObject; AIndex: Integer; var AColor: TColor;
      var AHandled: Boolean);
  end;

  TTipRange = class(TTyRangeTrackBar)
  public
    Shown: TStringList;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ShowPositionTip(const AText: string; const AThumb: TRect); override;
    procedure Press(X, Y: Integer);
    procedure Move(X, Y: Integer);
  end;

constructor TTipBar.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Shown := TStringList.Create;
end;

destructor TTipBar.Destroy;
begin
  Shown.Free;
  inherited Destroy;
end;

procedure TTipBar.ShowPositionTip(const AText: string; const AThumb: TRect);
begin
  Shown.Add(AText);
  LastThumb := AThumb;
end;

procedure TTipBar.HidePositionTip;
begin
  Inc(Hides);
end;

procedure TTipBar.Press(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TTipBar.Move(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure TTipBar.Release(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TTipBar.LoseCapture;
begin
  CaptureChanged;
end;

procedure TTipBar.PressKey(AKey: Word);
begin
  KeyDown(AKey, []);
end;

constructor TTipMulti.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Shown := TStringList.Create;
end;

destructor TTipMulti.Destroy;
begin
  Shown.Free;
  inherited Destroy;
end;

procedure TTipMulti.ShowPositionTip(const AText: string; const AThumb: TRect);
begin
  Shown.Add(AText);
end;

procedure TTipMulti.HidePositionTip;
begin
  Inc(Hides);
end;

procedure TTipMulti.LoseCapture;
begin
  CaptureChanged;
end;

procedure TTipGradient.ShowPositionTip(const AText: string; const AThumb: TRect);
begin
  Inc(Shows);
  TipUp := True;
end;

procedure TTipGradient.HidePositionTip;
begin
  TipUp := False;
end;

procedure TTipGradient.Press(X, Y: Integer; AShift: TShiftState);
begin
  MouseDown(mbLeft, AShift, X, Y);
end;

procedure TTipGradient.Release(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

procedure TTipGradient.EditColor(Sender: TObject; AIndex: Integer; var AColor: TColor;
  var AHandled: Boolean);
begin
  Inc(Edits);
  TipUpAtEdit := TipUp;
  AHandled := True;   // no dialog in a test
end;

procedure TTipMulti.Press(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TTipMulti.Move(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

procedure TTipMulti.Release(X, Y: Integer);
begin
  MouseUp(mbLeft, [], X, Y);
end;

constructor TTipRange.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Shown := TStringList.Create;
end;

destructor TTipRange.Destroy;
begin
  Shown.Free;
  inherited Destroy;
end;

procedure TTipRange.ShowPositionTip(const AText: string; const AThumb: TRect);
begin
  Shown.Add(AText);
end;

procedure TTipRange.Press(X, Y: Integer);
begin
  MouseDown(mbLeft, [ssLeft], X, Y);
end;

procedure TTipRange.Move(X, Y: Integer);
begin
  MouseMove([ssLeft], X, Y);
end;

{ ---- TTrackTipGeometryTest ---- }

procedure CheckRect(const AMsg: string; const AExpected, AActual: TRect);
begin
  if not EqualRect(AExpected, AActual) then
    raise EAssertionFailedError.CreateFmt('%s: expected (%d,%d,%d,%d), got (%d,%d,%d,%d)',
      [AMsg, AExpected.Left, AExpected.Top, AExpected.Right, AExpected.Bottom,
       AActual.Left, AActual.Top, AActual.Right, AActual.Bottom]);
end;

procedure TTrackTipGeometryTest.TestEachSideOfTheThumb;
var
  thumb, none: TRect;
begin
  thumb := Rect(100, 50, 112, 74);   // centre (106, 62)
  none := Rect(0, 0, 0, 0);
  CheckRect('top: above, centred across', Rect(86, 26, 126, 46),
    TyTrackTipRect(thumb, none, 40, 20, 4, tptTop));
  CheckRect('bottom: below', Rect(86, 78, 126, 98),
    TyTrackTipRect(thumb, none, 40, 20, 4, tptBottom));
  CheckRect('left: beside, centred down', Rect(56, 52, 96, 72),
    TyTrackTipRect(thumb, none, 40, 20, 4, tptLeft));
  CheckRect('right', Rect(116, 52, 156, 72),
    TyTrackTipRect(thumb, none, 40, 20, 4, tptRight));
end;

procedure TTrackTipGeometryTest.TestNoneIsEmpty;
begin
  AssertTrue(IsRectEmpty(TyTrackTipRect(Rect(0, 0, 10, 10), Rect(0, 0, 0, 0), 40, 20, 4, tptNone)));
end;

procedure TTrackTipGeometryTest.TestTheTipStaysOnTheWorkArea;
var
  work: TRect;
begin
  work := Rect(0, 0, 200, 150);
  CheckRect('past the right edge: moved in', Rect(160, 52, 200, 72),
    TyTrackTipRect(Rect(180, 50, 192, 74), work, 40, 20, 4, tptRight));
  CheckRect('past the top: moved down', Rect(86, 0, 126, 20),
    TyTrackTipRect(Rect(100, 10, 112, 34), work, 40, 20, 4, tptTop));
  CheckRect('past the left: moved right', Rect(0, 52, 40, 72),
    TyTrackTipRect(Rect(2, 50, 14, 74), work, 40, 20, 4, tptLeft));
  CheckRect('past the bottom: moved up', Rect(86, 130, 126, 150),
    TyTrackTipRect(Rect(100, 110, 112, 134), work, 40, 20, 4, tptBottom));
end;

procedure TTrackTipGeometryTest.TestTheText;
begin
  AssertEquals('no pattern: the number', '50', TyTrackTipText('', 50));
  AssertEquals('a pattern', '50 %', TyTrackTipText('%d %%', 50));
  AssertEquals('words around it', 'Level 7', TyTrackTipText('Level %d', 7));
  AssertEquals('a pattern not of one integer: the number', '50', TyTrackTipText('%s', 50));
  AssertEquals('two integers asked for: the number', '50', TyTrackTipText('%d-%d', 50));
end;

{ ---- TTrackTipTest ---- }

procedure TTrackTipTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 200);
end;

procedure TTrackTipTest.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TTrackTipTest.FormatLevel(Sender: TObject; AValue: Integer; var AText: string);
begin
  if AValue < 50 then AText := 'Low (' + AText + ')' else AText := 'High (' + AText + ')';
end;

function NewBar(AForm: TForm): TTipBar;
begin
  Result := TTipBar.Create(AForm);
  Result.Parent := AForm;
  Result.Font.PixelsPerInch := 96;
  Result.AnimationsEnabled := False;
  Result.SetBounds(0, 0, 200, 30);
end;

procedure TTrackTipTest.TestOffByDefault;
var
  b: TTyTrackBar;
  m: TTyMultiTrackBar;
begin
  b := TTyTrackBar.Create(FForm);
  m := TTyMultiTrackBar.Create(FForm);
  AssertTrue('track bar', b.PositionToolTip = tptNone);
  AssertEquals('no pattern', '', b.PositionToolTipFormat);
  AssertTrue('multi-thumb bar', m.PositionToolTip = tptNone);
end;

procedure TTrackTipTest.TestADragShowsFollowsAndHides;
var
  b: TTipBar;
  first: TRect;
begin
  b := NewBar(FForm);
  b.PositionToolTip := tptTop;
  b.Press(100, 15);
  AssertEquals('the press shows it', 1, b.Shown.Count);
  AssertEquals('with the value', IntToStr(b.Position), b.Shown[0]);
  AssertTrue('beside the thumb', EqualRect(b.ThumbRect, b.LastThumb));
  first := b.LastThumb;
  b.Move(150, 15);
  AssertEquals('a step moves it', 2, b.Shown.Count);
  AssertEquals('with the new value', IntToStr(b.Position), b.Shown[1]);
  AssertTrue('to the thumb''s new place', b.LastThumb.Left > first.Left);
  b.Hides := 0;
  b.Release(150, 15);
  AssertTrue('the release takes it away', b.Hides > 0);
  AssertEquals('and shows nothing more', 2, b.Shown.Count);
  b.Move(180, 15);
  AssertEquals('moving after the release shows nothing', 2, b.Shown.Count);
end;

procedure TTrackTipTest.TestNoneShowsNothing;
var
  b: TTipBar;
begin
  b := NewBar(FForm);
  b.Press(100, 15);
  b.Move(150, 15);
  AssertEquals('tptNone: no tip', 0, b.Shown.Count);
end;

procedure TTrackTipTest.TestKeysShowNothing;
var
  b: TTipBar;
begin
  b := NewBar(FForm);
  b.PositionToolTip := tptBottom;
  b.PressKey(VK_RIGHT);
  b.PressKey(VK_END);
  AssertEquals('the keys move it', 100, b.Position);
  AssertEquals('without a tip, as on Windows', 0, b.Shown.Count);
end;

procedure TTrackTipTest.TestTheFormatAndTheEvent;
var
  b: TTipBar;
begin
  b := NewBar(FForm);
  b.PositionToolTip := tptTop;
  b.PositionToolTipFormat := '%d %%';
  AssertEquals('the pattern', '30 %', b.PositionToolTipText(30));
  b.OnFormatPositionToolTip := @FormatLevel;
  AssertEquals('the event after it, with its text', 'Low (30 %)', b.PositionToolTipText(30));
  AssertEquals('High (70 %)', b.PositionToolTipText(70));
  b.Press(190, 15);
  AssertEquals('the shown tip says the same', b.PositionToolTipText(b.Position), b.Shown[0]);
end;

procedure TTrackTipTest.TestALostCaptureTakesTheTipAway;
var
  b: TTipBar;
begin
  b := NewBar(FForm);
  b.PositionToolTip := tptTop;
  b.Press(100, 15);
  b.Hides := 0;
  b.LoseCapture;
  AssertTrue('the drag is over, the tip goes', b.Hides > 0);
end;

function Centre(const R: TRect): TPoint;
begin
  Result := Point((R.Left + R.Right) div 2, (R.Top + R.Bottom) div 2);
end;

procedure TTrackTipTest.TestMultiBarTipFollowsTheDraggedThumb;
var
  m: TTipMulti;
  p: TPoint;
begin
  m := TTipMulti.Create(FForm);
  m.Parent := FForm;
  m.Font.PixelsPerInch := 96;
  m.SetBounds(0, 0, 200, 30);
  m.Thumbs.Clear;   // a new bar has three
  m.Thumbs.Add.Value := 20;
  m.Thumbs.Add.Value := 80;
  m.PositionToolTip := tptBottom;
  m.PositionToolTipFormat := 'v=%d';
  p := Centre(m.ThumbRect(1));
  m.Press(p.X, p.Y);
  AssertEquals('the press shows the pressed thumb''s value', 'v=80', m.Shown[m.Shown.Count - 1]);
  m.Move(p.X - 40, p.Y);
  AssertEquals('a step shows the new value', 'v=' + IntToStr(m.ThumbValues[1]), m.Shown[m.Shown.Count - 1]);
  AssertTrue('it moved', m.ThumbValues[1] < 80);
  m.Hides := 0;
  m.Release(p.X - 40, p.Y);
  AssertTrue('the release takes it away', m.Hides > 0);
end;

procedure TTrackTipTest.TestMultiBarDraggedOffShowsNoTip;
var
  m: TTipMulti;
  p: TPoint;
  n: Integer;
begin
  m := TTipMulti.Create(FForm);
  m.Parent := FForm;
  m.Font.PixelsPerInch := 96;
  m.SetBounds(0, 0, 200, 30);
  m.AllowUserThumbs := True;
  m.Thumbs.Clear;   // a new bar has three
  m.Thumbs.Add.Value := 20;
  m.Thumbs.Add.Value := 80;
  m.PositionToolTip := tptTop;
  p := Centre(m.ThumbRect(1));
  m.Press(p.X, p.Y);
  n := m.Shown.Count;
  m.Hides := 0;
  m.Move(p.X, p.Y + 200);   // far off the track: drawn removing
  AssertEquals('no new tip while it would be removed', n, m.Shown.Count);
  AssertTrue('the tip goes', m.Hides > 0);
end;

procedure TTrackTipTest.TestRangeBarSpanDragShowsNoTip;
var
  r: TTipRange;
  a, b: TRect;
  x, y: Integer;
begin
  r := TTipRange.Create(FForm);
  r.Parent := FForm;
  r.Font.PixelsPerInch := 96;
  r.SetBounds(0, 0, 200, 30);
  r.DraggableRanges := True;
  r.Ranges[0].Low := 30;   // a new bar has one range
  r.Ranges[0].High := 70;
  r.PositionToolTip := tptTop;
  a := r.ThumbRect(0);
  b := r.ThumbRect(1);
  x := (a.Right + b.Left) div 2;   // on the span, between the two thumbs
  y := (a.Top + a.Bottom) div 2;
  r.Press(x, y);
  r.Move(x + 20, y);
  AssertTrue('the span moved', r.Ranges[0].Low > 30);
  AssertEquals('a span is two values: no tip', 0, r.Shown.Count);
end;

procedure TTrackTipTest.TestMultiBarLostCaptureTakesTheTipAway;
var
  m: TTipMulti;
  p: TPoint;
begin
  m := TTipMulti.Create(FForm);
  m.Parent := FForm;
  m.Font.PixelsPerInch := 96;
  m.SetBounds(0, 0, 200, 30);
  m.PositionToolTip := tptTop;
  p := Centre(m.ThumbRect(1));
  m.Press(p.X, p.Y);
  AssertTrue('the press shows it', m.Shown.Count > 0);
  m.Hides := 0;
  m.LoseCapture;
  AssertTrue('the capture gone, the tip goes at once', m.Hides > 0);
end;

procedure TTrackTipTest.TestGradientDoubleClickLeavesNoTipOverTheDialog;
var
  g: TTipGradient;
  p: TPoint;
  n: Integer;
begin
  g := TTipGradient.Create(FForm);
  g.Parent := FForm;
  g.Font.PixelsPerInch := 96;
  g.SetBounds(0, 0, 200, 30);
  g.Thumbs.Clear;
  g.Thumbs.Add.Value := 30;
  g.Thumbs.Add.Value := 70;
  g.PositionToolTip := tptTop;
  g.OnEditStopColor := @g.EditColor;
  p := Centre(g.ThumbRect(1));
  g.Press(p.X, p.Y, [ssLeft]);
  AssertTrue('the first press shows the tip', g.TipUp);
  g.Release(p.X, p.Y);
  AssertFalse('the release takes it away', g.TipUp);
  n := g.Shows;
  g.Press(p.X, p.Y, [ssLeft, ssDouble]);
  AssertEquals('the double-click edits the stop', 1, g.Edits);
  AssertFalse('with no tip over the dialog', g.TipUpAtEdit);
  AssertEquals('the second press shows none', n, g.Shows);
  AssertFalse('nor leaves one up', g.TipUp);
end;

initialization
  RegisterTest(TTrackTipGeometryTest);
  RegisterTest(TTrackTipTest);
end.
