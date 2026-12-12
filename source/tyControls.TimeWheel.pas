unit tyControls.TimeWheel;
{$mode objfpc}{$H+}
{ #460: what a time field drops down -- the VCL TTimePicker's picker. A column per field the
  time format shows (hours, minutes, seconds, AM/PM), each a short list with the chosen value
  in the band across the middle, and an OK and a Cancel button under them.

  A column scrolls with the wheel, takes a click on any of its rows (that value comes into the
  band), and the keyboard: Up / Down one value, Page Up / Page Down three, Home / End the first
  and the last, Left / Right the column. Enter is OK, Escape Cancel. The
  hour, minute and second columns go round; AM/PM has two rows and stops.

  It is the content of a drop-down, owned and seeded by TTyDateTimePicker; it is not on the
  palette. It paints as the calendar drop-down does -- the TyCalendar frame, TyCalendarCell rows
  (:selected for the band, :hover under the pointer) -- and its two buttons are TyButton parts,
  so every skin's time picker looks like that skin's date picker. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, LCLType,
  BGRABitmap,
  tyControls.Types, tyControls.Painter, tyControls.Base, tyControls.Controller;

type
  TTyTimeWheelColumn = (twcHour, twcMinute, twcSecond, twcAMPM);
  TTyTimeWheelColumns = array of TTyTimeWheelColumn;

  { Where everything is, device px. Cols[i] is column i's whole strip over the rows; the band is
    row Rows div 2. }
  TTyTimeWheelLayout = record
    Cols: array of TRect;
    Rows: Integer;
    RowH: Integer;
    Body: TRect;
    Ok: TRect;
    Cancel: TRect;
  end;

  TTyTimeWheelButton = (twbNone, twbOk, twbCancel);

const
  { The rows a column shows -- VCL's DefaultPickerDropDownCount. Odd, so the band is in the
    middle. }
  TyTimeWheelRows = 7;

{ #460: AMinute moved ADelta steps of AIncrement minutes, inside 0..59 and round: up goes to
  the next multiple of the step, down to the one before, so an off-grid minute lands on the
  grid with its first step. An increment of 1 (or less) steps minute by minute. }
function TyStepMinute(AMinute, AIncrement, ADelta: Integer): Integer;

type
  TTyTimeWheel = class(TTyCustomControl)
  private
    FColumns: TTyTimeWheelColumns;
    FHour, FMinute, FSecond, FMilli: Integer;
    FMinuteIncrement: Integer;
    FLeadingZeros: Boolean;
    FAMText, FPMText: string;
    FFocusCol: Integer;
    FHotCol, FHotRow: Integer;
    FHotButton, FPressedButton: TTyTimeWheelButton;
    FOnAccept: TNotifyEvent;
    FOnCancel: TNotifyEvent;
    function  GetTime: TDateTime;
    procedure SetTime(AValue: TDateTime);
    procedure SetMinuteIncrement(AValue: Integer);
    function  TwelveHour: Boolean;
    function  RowHeight(APPI: Integer): Integer;
    function  FooterHeight(APPI: Integer): Integer;
    function  ColumnTextWidth(ACol: TTyTimeWheelColumn; APPI: Integer): Integer;
    procedure SetHot(ACol, ARow: Integer; AButton: TTyTimeWheelButton);
    procedure Press(AButton: TTyTimeWheelButton);
  protected
    function GetStyleTypeKey: string; override;
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseLeave; override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint): Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
  public
    constructor Create(AOwner: TComponent); override;
    { The columns, in the order the format shows them. An empty list shows hours and minutes. }
    procedure SetColumns(const AColumns: array of TTyTimeWheelColumn);
    property Columns: TTyTimeWheelColumns read FColumns;
    { How many values column ACol has, which one is in the band, and the text of value AIndex. }
    function  ValueCount(ACol: Integer): Integer;
    function  ValueIndex(ACol: Integer): Integer;
    function  ValueText(ACol, AIndex: Integer): string;
    { True for the columns that go round. }
    function  Loops(ACol: Integer): Boolean;
    { Move column ACol's value ADelta places (round, or to its end for AM/PM). }
    procedure StepColumn(ACol, ADelta: Integer);
    { Put value AIndex of column ACol in the band. }
    procedure SetValueIndex(ACol, AIndex: Integer);
    { The box the wheel wants at APPI, device px. }
    function  PreferredSize(APPI: Integer): TSize;
    { The layout of AClient at APPI -- what the paint draws and the mouse hits. }
    function  LayoutFor(const AClient: TRect; APPI: Integer): TTyTimeWheelLayout;
    { The row (0 = top) and column under client point APoint; False off the columns. }
    function  CellAt(APoint: TPoint; out ACol, ARow: Integer): Boolean;
    function  ButtonAt(APoint: TPoint): TTyTimeWheelButton;
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    { Fire OnAccept / OnCancel -- what OK and Cancel (and Enter and Escape) do. }
    procedure Accept;
    procedure Cancel;
    { The time of day in the band (the date part is 0). Writing it puts each column on its
      value -- the minute on the step's grid, rounded down. Fields the wheel has no column for
      keep what was written. }
    property Time: TDateTime read GetTime write SetTime;
    property MinuteIncrement: Integer read FMinuteIncrement write SetMinuteIncrement;
    property LeadingZeros: Boolean read FLeadingZeros write FLeadingZeros;
    property AMText: string read FAMText write FAMText;
    property PMText: string read FPMText write FPMText;
    { The column the keyboard works on. }
    property FocusColumn: Integer read FFocusCol;
    property OnAccept: TNotifyEvent read FOnAccept write FOnAccept;
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
  end;

implementation

function TyStepMinute(AMinute, AIncrement, ADelta: Integer): Integer;
var
  last, i: Integer;
begin
  Result := AMinute;
  if Result < 0 then Result := 0;
  if Result > 59 then Result := 59;
  if AIncrement <= 1 then
    Exit(((Result + ADelta) mod 60 + 60) mod 60);
  last := (59 div AIncrement) * AIncrement;
  for i := 1 to Abs(ADelta) do
    if ADelta > 0 then
    begin
      Result := (Result div AIncrement + 1) * AIncrement;
      if Result > last then Result := 0;
    end
    else
    begin
      if Result mod AIncrement <> 0 then
        Result := (Result div AIncrement) * AIncrement
      else
        Result := Result - AIncrement;
      if Result < 0 then Result := last;
    end;
end;

{ TTyTimeWheel }

constructor TTyTimeWheel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  TabStop := True;
  FMinuteIncrement := 1;
  FLeadingZeros := True;
  FAMText := 'AM';
  FPMText := 'PM';
  FHotCol := -1;
  FHotRow := -1;
  FHotButton := twbNone;
  FPressedButton := twbNone;
  SetColumns([twcHour, twcMinute]);
end;

function TTyTimeWheel.GetStyleTypeKey: string;
begin
  Result := 'TyCalendar';   // the drop-down frame the date picker's calendar has
end;

procedure TTyTimeWheel.SetColumns(const AColumns: array of TTyTimeWheelColumn);
var
  i: Integer;
begin
  SetLength(FColumns, Length(AColumns));
  for i := 0 to High(AColumns) do FColumns[i] := AColumns[i];
  if Length(FColumns) = 0 then
  begin
    SetLength(FColumns, 2);
    FColumns[0] := twcHour;
    FColumns[1] := twcMinute;
  end;
  if FFocusCol > High(FColumns) then FFocusCol := 0;
  Invalidate;
end;

function TTyTimeWheel.TwelveHour: Boolean;
var
  i: Integer;
begin
  for i := 0 to High(FColumns) do
    if FColumns[i] = twcAMPM then Exit(True);
  Result := False;
end;

procedure TTyTimeWheel.SetMinuteIncrement(AValue: Integer);
begin
  if AValue < 1 then AValue := 1;
  if AValue > 30 then AValue := 30;
  FMinuteIncrement := AValue;
  FMinute := (FMinute div FMinuteIncrement) * FMinuteIncrement;
  Invalidate;
end;

function TTyTimeWheel.GetTime: TDateTime;
begin
  Result := EncodeTime(FHour, FMinute, FSecond, FMilli);
end;

procedure TTyTimeWheel.SetTime(AValue: TDateTime);
var
  h, m, s, ms: Word;
begin
  DecodeTime(AValue, h, m, s, ms);
  FHour := h;
  FMinute := (m div FMinuteIncrement) * FMinuteIncrement;
  FSecond := s;
  FMilli := ms;
  Invalidate;
end;

function TTyTimeWheel.ValueCount(ACol: Integer): Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol > High(FColumns)) then Exit;
  case FColumns[ACol] of
    twcHour:   if TwelveHour then Result := 12 else Result := 24;
    twcMinute: Result := 59 div FMinuteIncrement + 1;
    twcSecond: Result := 60;
    twcAMPM:   Result := 2;
  end;
end;

function TTyTimeWheel.ValueIndex(ACol: Integer): Integer;
begin
  Result := 0;
  if (ACol < 0) or (ACol > High(FColumns)) then Exit;
  case FColumns[ACol] of
    twcHour:   if TwelveHour then Result := FHour mod 12 else Result := FHour;
    twcMinute: Result := FMinute div FMinuteIncrement;
    twcSecond: Result := FSecond;
    twcAMPM:   Result := FHour div 12;
  end;
end;

function TTyTimeWheel.ValueText(ACol, AIndex: Integer): string;
var
  v: Integer;

  function Num(AValue: Integer; APad: Boolean): string;
  begin
    Result := IntToStr(AValue);
    if APad and (Length(Result) < 2) then Result := '0' + Result;
  end;

begin
  Result := '';
  if (ACol < 0) or (ACol > High(FColumns)) then Exit;
  if (AIndex < 0) or (AIndex >= ValueCount(ACol)) then Exit;
  case FColumns[ACol] of
    twcHour:
      begin
        v := AIndex;
        if TwelveHour and (v = 0) then v := 12;
        Result := Num(v, FLeadingZeros);
      end;
    twcMinute: Result := Num(AIndex * FMinuteIncrement, True);
    twcSecond: Result := Num(AIndex, True);
    twcAMPM:   if AIndex = 0 then Result := FAMText else Result := FPMText;
  end;
end;

function TTyTimeWheel.Loops(ACol: Integer): Boolean;
begin
  Result := (ACol >= 0) and (ACol <= High(FColumns)) and (FColumns[ACol] <> twcAMPM);
end;

procedure TTyTimeWheel.SetValueIndex(ACol, AIndex: Integer);
var
  n: Integer;
begin
  n := ValueCount(ACol);
  if n <= 0 then Exit;
  if Loops(ACol) then
    AIndex := (AIndex mod n + n) mod n
  else
  begin
    if AIndex < 0 then AIndex := 0;
    if AIndex >= n then AIndex := n - 1;
  end;
  case FColumns[ACol] of
    twcHour:
      if TwelveHour then
        FHour := (FHour div 12) * 12 + AIndex   // the hour turns round; AM/PM stays
      else
        FHour := AIndex;
    twcMinute: FMinute := AIndex * FMinuteIncrement;
    twcSecond: FSecond := AIndex;
    twcAMPM:   FHour := FHour mod 12 + 12 * AIndex;
  end;
  Invalidate;
end;

procedure TTyTimeWheel.StepColumn(ACol, ADelta: Integer);
begin
  SetValueIndex(ACol, ValueIndex(ACol) + ADelta);
end;

function TTyTimeWheel.RowHeight(APPI: Integer): Integer;
begin
  { the calendar's day row: the same rows in both drop-downs }
  Result := MulDiv(TyDensityMetric(ActiveController, 28, '--row-height'), APPI, 96);
  if Result < 1 then Result := 1;
end;

function TTyTimeWheel.FooterHeight(APPI: Integer): Integer;
begin
  Result := MulDiv(TyDensityHeight(ActiveController, 28), APPI, 96) + MulDiv(8, APPI, 96);
end;

function TTyTimeWheel.ColumnTextWidth(ACol: TTyTimeWheelColumn; APPI: Integer): Integer;
var
  S: TTyStyleSet;
  bmp: TBGRABitmap;
  i, w, n: Integer;
  idx: Integer;
begin
  Result := 0;
  S := PartStyle('TyCalendarCell', '', [tysSelected]);
  if S.FontSize <= 0 then S.FontSize := ResolveFontSize(CurrentStyle);
  idx := -1;
  for i := 0 to High(FColumns) do
    if FColumns[i] = ACol then idx := i;
  if idx < 0 then Exit;
  n := ValueCount(idx);
  bmp := TBGRABitmap.Create(1, 1);
  try
    TyConfigureTextFont(bmp, S.FontName, ResolveFontSize(S), CurrentStyle.FontWeight, APPI);
    for i := 0 to n - 1 do
    begin
      w := bmp.TextSize(ValueText(idx, i)).cx;
      if w > Result then Result := w;
    end;
  finally
    bmp.Free;
  end;
end;

function TTyTimeWheel.PreferredSize(APPI: Integer): TSize;
var
  i, rowH, colW: Integer;
  S: TTyStyleSet;
begin
  S := CurrentStyle;
  rowH := RowHeight(APPI);
  Result.cx := 0;
  for i := 0 to High(FColumns) do
  begin
    { the widest value with half a row of air on each side, and never narrower than two rows:
      the column is a target for a finger as much as for a pointer }
    colW := ColumnTextWidth(FColumns[i], APPI) + rowH;
    if colW < 2 * rowH then colW := 2 * rowH;
    Inc(Result.cx, colW);
  end;
  Inc(Result.cx, MulDiv(S.BorderWidth, APPI, 96) * 2);
  Result.cy := TyTimeWheelRows * rowH + FooterHeight(APPI) + MulDiv(S.BorderWidth, APPI, 96) * 2;
end;

function TTyTimeWheel.LayoutFor(const AClient: TRect; APPI: Integer): TTyTimeWheelLayout;
var
  S: TTyStyleSet;
  bw, i, n, x, total, extra, gap, mid, pad: Integer;
  w: array of Integer;
  footer: TRect;
begin
  S := CurrentStyle;
  bw := MulDiv(S.BorderWidth, APPI, 96);
  Result.RowH := RowHeight(APPI);
  Result.Rows := TyTimeWheelRows;
  Result.Body := Rect(AClient.Left + bw, AClient.Top + bw, AClient.Right - bw,
    AClient.Top + bw + Result.Rows * Result.RowH);
  n := Length(FColumns);
  SetLength(Result.Cols, n);
  SetLength(w, n);
  total := 0;
  for i := 0 to n - 1 do
  begin
    w[i] := ColumnTextWidth(FColumns[i], APPI) + Result.RowH;
    if w[i] < 2 * Result.RowH then w[i] := 2 * Result.RowH;
    Inc(total, w[i]);
  end;
  { a wheel wider than its columns (it is at least as wide as the field) shares the rest out }
  if n > 0 then
  begin
    extra := (Result.Body.Right - Result.Body.Left) - total;
    x := Result.Body.Left;
    for i := 0 to n - 1 do
    begin
      if extra > 0 then Inc(w[i], extra div n + Ord(i < extra mod n));
      Result.Cols[i] := Rect(x, Result.Body.Top, x + w[i], Result.Body.Bottom);
      Inc(x, w[i]);
    end;
    if IsRightToLeft then   // the columns read from the right
      for i := 0 to n - 1 do
        Result.Cols[i] := Rect(Result.Body.Left + Result.Body.Right - Result.Cols[i].Right,
          Result.Cols[i].Top, Result.Body.Left + Result.Body.Right - Result.Cols[i].Left,
          Result.Cols[i].Bottom);
  end;
  footer := Rect(Result.Body.Left, Result.Body.Bottom, Result.Body.Right, AClient.Bottom - bw);
  pad := MulDiv(4, APPI, 96);
  gap := pad;
  mid := (footer.Left + footer.Right) div 2;
  Result.Ok := Rect(footer.Left + pad, footer.Top + pad, mid - gap div 2, footer.Bottom - pad);
  Result.Cancel := Rect(mid + (gap + 1) div 2, footer.Top + pad, footer.Right - pad,
    footer.Bottom - pad);
  if IsRightToLeft then
  begin
    footer := Result.Ok;
    Result.Ok := Rect(Result.Cancel.Left, Result.Ok.Top, Result.Cancel.Right, Result.Ok.Bottom);
    Result.Cancel := Rect(footer.Left, Result.Cancel.Top, footer.Right, Result.Cancel.Bottom);
  end;
end;

function TTyTimeWheel.CellAt(APoint: TPoint; out ACol, ARow: Integer): Boolean;
var
  L: TTyTimeWheelLayout;
  i: Integer;
begin
  ACol := -1;
  ARow := -1;
  L := LayoutFor(ClientRect, Font.PixelsPerInch);
  for i := 0 to High(L.Cols) do
    if PtInRect(L.Cols[i], APoint) then
    begin
      ACol := i;
      ARow := (APoint.Y - L.Cols[i].Top) div L.RowH;
      if ARow >= L.Rows then ARow := L.Rows - 1;
      Exit(True);
    end;
  Result := False;
end;

function TTyTimeWheel.ButtonAt(APoint: TPoint): TTyTimeWheelButton;
var
  L: TTyTimeWheelLayout;
begin
  L := LayoutFor(ClientRect, Font.PixelsPerInch);
  if PtInRect(L.Ok, APoint) then Result := twbOk
  else if PtInRect(L.Cancel, APoint) then Result := twbCancel
  else Result := twbNone;
end;

procedure TTyTimeWheel.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
var
  P: TTyPainter;
  S, CellS, BtnS: TTyStyleSet;
  L: TTyTimeWheelLayout;
  i, r, mid, k, n, idx: Integer;
  cell, band: TRect;
  txt: string;
  states: TTyStateSet;
  line: TTyFill;

  procedure DrawButton(const ABtnRect: TRect; AButton: TTyTimeWheelButton; AGlyph: TTyGlyphKind);
  var
    st: TTyStateSet;
  begin
    if FPressedButton = AButton then st := [tysActive]
    else if FHotButton = AButton then st := [tysHover]
    else st := [tysNormal];
    BtnS := PartStyle('TyButton', '', st);
    TyFillSubElement(P, ABtnRect, BtnS, TyUniformCorners(BtnS.BorderRadius));
    TyDrawGlyph(P, ActiveController, TySquareGlyphBox(ABtnRect), AGlyph, BtnS.TextColor, 2, 6);
  end;

begin
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, ARect, APPI);
    S := CurrentStyle;
    L := LayoutFor(Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top), APPI);
    DrawFrame(P, Rect(0, 0, ARect.Right - ARect.Left, ARect.Bottom - ARect.Top), S);
    mid := L.Rows div 2;

    { the band across every column: the values the OK button takes }
    band := Rect(L.Body.Left, L.Body.Top + mid * L.RowH, L.Body.Right,
      L.Body.Top + (mid + 1) * L.RowH);
    CellS := PartStyle('TyCalendarCell', '', [tysSelected]);
    if tpBackground in CellS.Present then
      P.FillBackground(band, CellS.Background, 0);

    for i := 0 to High(L.Cols) do
    begin
      n := ValueCount(i);
      for r := 0 to L.Rows - 1 do
      begin
        k := r - mid;
        idx := ValueIndex(i) + k;
        if Loops(i) then
          idx := (idx mod n + n) mod n
        else if (idx < 0) or (idx >= n) then
          Continue;
        cell := Rect(L.Cols[i].Left, L.Body.Top + r * L.RowH, L.Cols[i].Right,
          L.Body.Top + (r + 1) * L.RowH);
        if r = mid then
          states := [tysSelected]
        else if (i = FHotCol) and (r = FHotRow) then
          states := [tysHover]
        else
          states := [tysNormal];
        CellS := PartStyle('TyCalendarCell', '', states);
        if CellS.FontSize <= 0 then CellS.FontSize := ResolveFontSize(S);
        if not (tpTextColor in CellS.Present) then CellS.TextColor := S.TextColor;
        if (r <> mid) and (tpBackground in CellS.Present) then
          P.FillBackground(cell, CellS.Background, 0);
        txt := ValueText(i, idx);
        P.DrawText(cell, txt, CellS.FontName, ResolveFontSize(CellS), S.FontWeight,
          CellS.TextColor, taCenter, tlCenter, False);
        { the keyboard's column, outlined in the band while the wheel has the focus }
        if (r = mid) and (i = FFocusCol) and Focused then
          P.StrokeBorder(cell, 0, 1, CellS.TextColor);
      end;
    end;

    { a hairline over the buttons, in the frame's colour }
    if tpBorderColor in S.Present then
    begin
      line := Default(TTyFill);
      line.Kind := tfkSolid;
      line.Color := S.BorderColor;
      r := P.Scale(1);
      if r < 1 then r := 1;
      P.FillBackground(Rect(L.Body.Left, L.Body.Bottom, L.Body.Right, L.Body.Bottom + r), line, 0);
    end;

    DrawButton(L.Ok, twbOk, tgCheck);
    DrawButton(L.Cancel, twbCancel, tgClose);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyTimeWheel.Paint;
begin
  RenderTo(Canvas, ClientRect, Font.PixelsPerInch);
end;

procedure TTyTimeWheel.SetHot(ACol, ARow: Integer; AButton: TTyTimeWheelButton);
begin
  if (FHotCol = ACol) and (FHotRow = ARow) and (FHotButton = AButton) then Exit;
  FHotCol := ACol;
  FHotRow := ARow;
  FHotButton := AButton;
  Invalidate;
end;

procedure TTyTimeWheel.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  c, r: Integer;
begin
  inherited MouseDown(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  if CanFocus then
  try
    SetFocus;
  except
  end;
  if CellAt(Point(X, Y), c, r) then
  begin
    FFocusCol := c;
    { the row clicked comes into the band }
    StepColumn(c, r - TyTimeWheelRows div 2);
    Exit;
  end;
  FPressedButton := ButtonAt(Point(X, Y));
  if FPressedButton <> twbNone then Invalidate;
end;

procedure TTyTimeWheel.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  b: TTyTimeWheelButton;
begin
  inherited MouseUp(Button, Shift, X, Y);
  if Button <> mbLeft then Exit;
  b := FPressedButton;
  FPressedButton := twbNone;
  if b = twbNone then Exit;
  Invalidate;
  { a button acts when it is released over itself, as a button does }
  if ButtonAt(Point(X, Y)) = b then Press(b);
end;

procedure TTyTimeWheel.MouseMove(Shift: TShiftState; X, Y: Integer);
var
  c, r: Integer;
begin
  inherited MouseMove(Shift, X, Y);
  if CellAt(Point(X, Y), c, r) then
    SetHot(c, r, twbNone)
  else
    SetHot(-1, -1, ButtonAt(Point(X, Y)));
end;

procedure TTyTimeWheel.MouseLeave;
begin
  inherited MouseLeave;
  SetHot(-1, -1, twbNone);
end;

function TTyTimeWheel.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint): Boolean;
var
  c, r: Integer;
begin
  if inherited DoMouseWheel(Shift, WheelDelta, MousePos) then Exit(True);
  { the column under the pointer turns; off the columns, the keyboard's column }
  if not CellAt(MousePos, c, r) then c := FFocusCol;
  { a list: turning the wheel down brings the later values up }
  if WheelDelta < 0 then StepColumn(c, 1) else StepColumn(c, -1);
  Result := True;
end;

procedure TTyTimeWheel.KeyDown(var Key: Word; Shift: TShiftState);
var
  n: Integer;
  fwd: Boolean;
begin
  inherited KeyDown(Key, Shift);
  n := Length(FColumns);
  case Key of
    VK_UP:    StepColumn(FFocusCol, -1);
    VK_DOWN:  StepColumn(FFocusCol, 1);
    VK_PRIOR: StepColumn(FFocusCol, -(TyTimeWheelRows div 2));
    VK_NEXT:  StepColumn(FFocusCol, TyTimeWheelRows div 2);
    VK_HOME:  SetValueIndex(FFocusCol, 0);
    VK_END:   SetValueIndex(FFocusCol, ValueCount(FFocusCol) - 1);
    VK_LEFT, VK_RIGHT:
      begin
        fwd := (Key = VK_RIGHT) <> IsRightToLeft;   // the columns read from the right
        if n > 0 then
        begin
          if fwd then FFocusCol := (FFocusCol + 1) mod n
          else FFocusCol := (FFocusCol - 1 + n) mod n;
        end;
        Invalidate;
      end;
    VK_RETURN: Accept;
    VK_ESCAPE: Cancel;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TTyTimeWheel.DoEnter;
begin
  inherited DoEnter;
  Invalidate;
end;

procedure TTyTimeWheel.DoExit;
begin
  inherited DoExit;
  Invalidate;
end;

procedure TTyTimeWheel.Press(AButton: TTyTimeWheelButton);
begin
  case AButton of
    twbOk:     Accept;
    twbCancel: Cancel;
  end;
end;

procedure TTyTimeWheel.Accept;
begin
  if Assigned(FOnAccept) then FOnAccept(Self);
end;

procedure TTyTimeWheel.Cancel;
begin
  if Assigned(FOnCancel) then FOnCancel(Self);
end;

end.
