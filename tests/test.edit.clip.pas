unit test.edit.clip;
{$mode objfpc}{$H+}

{ #338: a scrolled line of an edit is drawn from left of its text area -- the scroll moves the
  text's rectangle left -- and the glyph cut by the left edge used to show over the left padding
  and the border, and with a button on the left, left of the button. The text is clipped to the
  text area: the paddings and the reserves of both sides, inside the frame.

  Rendered through RenderTo with DoubleBuffered set both ways (it must not matter). Field white,
  text black, border mid grey: a pixel darker than the border is ink. }

interface

uses
  Classes, SysUtils, Types, Controls, Graphics, Forms, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes,
  tyControls.Types, tyControls.Controller, tyControls.Edit, tyControls.EditButton;

type
  TEditTextClipTest = class(TTestCase)
  private
    FCtl: TTyStyleController;
    FForm: TForm;
    function Render(AEdit: TTyCustomEdit; ADoubleBuffered: Boolean): TBGRABitmap;
    function InkColumns(ABmp: TBGRABitmap; AFromX, AToX, ATop, ABottom: Integer): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestAScrolledLineLeavesThePaddingAndBorderAlone;
    procedure TestAScrolledLineLeavesALeftButtonAlone;
    procedure TestAScrolledLineStopsShortOfARightButton;
    procedure TestTheWindowsOwnPaintIsClippedToo;
  end;

implementation

type
  TClipEdit = class(TTyEdit)
  public
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function TextStart: Integer;
  end;

  TClipEB = class(TTyEditButton)
  public
    procedure RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
    function TextStart: Integer;
  end;

const
  cCss =
    'TyEdit { background: #FFFFFF; color: #000000; border-color: #808080; ' +
      'border-width: 1px; border-radius: 0px; padding: 4px 6px; }' +
    'TyButton { background: #FFFFFF; color: #000000; }';

procedure TClipEdit.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

function TClipEdit.TextStart: Integer;
begin
  Result := TextStartX(Font.PixelsPerInch);
end;

procedure TClipEB.RenderTo(ACanvas: TCanvas; const ARect: TRect; APPI: Integer);
begin
  inherited RenderTo(ACanvas, ARect, APPI);
end;

function TClipEB.TextStart: Integer;
begin
  Result := TextStartX(Font.PixelsPerInch);
end;

procedure TEditTextClipTest.SetUp;
begin
  FCtl := TTyStyleController.Create(nil);
  FCtl.LoadThemeCss(cCss);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(-4000, -4000, 400, 200);
end;

procedure TEditTextClipTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FCtl);
end;

function TEditTextClipTest.Render(AEdit: TTyCustomEdit; ADoubleBuffered: Boolean): TBGRABitmap;
var
  bmp: TBitmap;
  r: TRect;
begin
  AEdit.DoubleBuffered := ADoubleBuffered;
  r := Rect(0, 0, AEdit.Width, AEdit.Height);
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(r.Right, r.Bottom);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(r);
    if AEdit is TClipEB then TClipEB(AEdit).RenderTo(bmp.Canvas, r, 96)
    else TClipEdit(AEdit).RenderTo(bmp.Canvas, r, 96);
    Result := TBGRABitmap.Create(bmp);
  finally
    bmp.Free;
  end;
end;

{ How many columns of [AFromX, AToX) hold a pixel darker than the border grey. }
function TEditTextClipTest.InkColumns(ABmp: TBGRABitmap; AFromX, AToX, ATop, ABottom: Integer): Integer;
var
  x, y: Integer;
  c: TBGRAPixel;
  hit: Boolean;
begin
  Result := 0;
  for x := AFromX to AToX - 1 do
  begin
    hit := False;
    for y := ATop to ABottom - 1 do
    begin
      c := ABmp.GetPixel(x, y);
      if (c.red < 100) and (c.green < 100) and (c.blue < 100) then hit := True;
    end;
    if hit then Inc(Result);
  end;
end;

{ Several lengths: wherever the scroll stops, some glyph straddles the edge in one of them. }
procedure TEditTextClipTest.TestAScrolledLineLeavesThePaddingAndBorderAlone;
var
  e: TClipEdit;
  n, ink, worst: Integer;
  db: Boolean;
  bmp: TBGRABitmap;
begin
  worst := 0;
  for db := False to True do
    for n := 40 to 47 do
    begin
      e := TClipEdit.Create(FForm);
      try
        e.Controller := FCtl;
        e.Font.PixelsPerInch := 96;
        e.Parent := FForm;
        e.SetBounds(10, 10, 160, 28);
        e.Text := StringOfChar('m', n) + 'W';
        e.SelStart := n + 1;
        AssertTrue('precondition: scrolled', e.ScrollX > 0);
        bmp := Render(e, db);
        try
          ink := InkColumns(bmp, 0, e.TextStart, 0, bmp.Height);
          if ink > worst then worst := ink;
        finally
          bmp.Free;
        end;
      finally
        e.Free;
      end;
    end;
  AssertEquals('no ink in the left padding or on the border of a scrolled line', 0, worst);
end;

procedure TEditTextClipTest.TestAScrolledLineLeavesALeftButtonAlone;
var
  e: TClipEB;
  n, ink, worst: Integer;
  db: Boolean;
  bmp: TBGRABitmap;
begin
  worst := 0;
  for db := False to True do
    for n := 40 to 47 do
    begin
      e := TClipEB.Create(FForm);
      try
        e.Controller := FCtl;
        e.Font.PixelsPerInch := 96;
        e.Parent := FForm;
        e.SetBounds(10, 10, 160, 28);
        e.Layout := taRightJustify;   // the button at the left
        e.Flat := True;               // nothing filled: ink under the button would show
        e.ButtonCaption := ' ';       // and no content of its own to mistake for ink
        e.Text := StringOfChar('m', n) + 'W';
        e.SelStart := n + 1;
        AssertTrue('precondition: scrolled', e.ScrollX > 0);
        bmp := Render(e, db);
        try
          ink := InkColumns(bmp, 0, e.TextStart, 0, bmp.Height);
          if ink > worst then worst := ink;
        finally
          bmp.Free;
        end;
      finally
        e.Free;
      end;
    end;
  AssertEquals('no ink in the button, the padding or on the border', 0, worst);
end;

{ Scrolled to the middle the line overflows on both sides: the right end stops before the
  right padding and the button as well. }
procedure TEditTextClipTest.TestAScrolledLineStopsShortOfARightButton;
var
  e: TClipEB;
  n, ink, worst, textRight: Integer;
  db: Boolean;
  bmp: TBGRABitmap;
begin
  worst := 0;
  for db := False to True do
    for n := 40 to 47 do
    begin
      e := TClipEB.Create(FForm);
      try
        e.Controller := FCtl;
        e.Font.PixelsPerInch := 96;
        e.Parent := FForm;
        e.SetBounds(10, 10, 160, 28);
        e.Flat := True;
        e.ButtonCaption := ' ';
        e.Text := StringOfChar('m', n) + 'W';
        e.SelStart := n + 1;
        e.SelStart := n div 2;   // back into the middle: scrolled, and overflowing on the right
        AssertTrue('precondition: scrolled', e.ScrollX > 0);
        textRight := e.Width - e.ButtonRect(96).Width - 6;
        bmp := Render(e, db);
        try
          ink := InkColumns(bmp, textRight, e.Width, 0, bmp.Height);
          if ink > worst then worst := ink;
        finally
          bmp.Free;
        end;
      finally
        e.Free;
      end;
    end;
  AssertEquals('no ink in the right padding, the button or on the border', 0, worst);
end;

{ The tests above paint through RenderTo, which never reads DoubleBuffered. This one goes through
  the window's own paint (PaintTo sends the control its paint message, Paint renders into the
  canvas it is given), on a shown form, with DoubleBuffered off and on. }
procedure TEditTextClipTest.TestTheWindowsOwnPaintIsClippedToo;
var
  e: TClipEdit;
  n, ink, worst: Integer;
  db: Boolean;
  bmp: TBitmap;
  px: TBGRABitmap;
begin
  worst := 0;
  FForm.Show;
  for db := False to True do
    for n := 40 to 47 do
    begin
      e := TClipEdit.Create(FForm);
      try
        e.Controller := FCtl;
        e.Parent := FForm;
        e.Font.PixelsPerInch := 96;
        e.SetBounds(10, 10, 160, 28);
        e.DoubleBuffered := db;
        e.Text := StringOfChar('m', n) + 'W';
        e.SelStart := n + 1;
        Application.ProcessMessages;
        AssertTrue('precondition: a window to paint', e.HandleAllocated);
        AssertTrue('precondition: scrolled', e.ScrollX > 0);
        bmp := TBitmap.Create;
        try
          bmp.PixelFormat := pf32bit;
          bmp.SetSize(e.Width, e.Height);
          bmp.Canvas.Brush.Color := clWhite;
          bmp.Canvas.FillRect(0, 0, e.Width, e.Height);
          e.PaintTo(bmp.Canvas, 0, 0);
          px := TBGRABitmap.Create(bmp);
          try
            ink := InkColumns(px, 0, e.TextStart, 0, px.Height);
            if ink > worst then worst := ink;
          finally
            px.Free;
          end;
        finally
          bmp.Free;
        end;
      finally
        e.Free;
      end;
    end;
  AssertEquals('through the window''s paint: no ink left of the text area', 0, worst);
end;

initialization
  RegisterTest(TEditTextClipTest);
end.
