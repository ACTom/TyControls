unit test.headerautosize;
{ #126: TTyTreeView's Header.AutoSizeIndex column fills the rest of the width after any header
  change, not only after a resize; and EmptyListMessage repaints. }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, fpcunit, testregistry,
  tyControls.Columns, tyControls.TreeView, tyControls.ListView.Layout, tyControls.ListView;

type
  TTreePaintProbe = class(TTyTreeView)
  public
    Invalidations: Integer;
    procedure Invalidate; override;
  end;

  TListBarProbe = class(TTyListView)
  public
    function HBarVisible: Boolean;
  end;

  THeaderAutoSizeTest = class(TTestCase)
  published
    procedure TestTreeAutoSizeFollowsAColumnResize;
    procedure TestTreeEmptyListMessageRepaints;
    procedure TestTreeAutoSizeFitsAtAnyScale;
    procedure TestListAutoSizeFitsAtAnyScale;
  end;

implementation

function TListBarProbe.HBarVisible: Boolean;
begin
  Result := HScrollBar.Visible;
end;

procedure TTreePaintProbe.Invalidate;
begin
  Inc(Invalidations);
  inherited Invalidate;
end;

procedure THeaderAutoSizeTest.TestTreeAutoSizeFollowsAColumnResize;
var
  t: TTyTreeView;
  c0, c1, c2: TTyColumn;
begin
  t := TTyTreeView.Create(nil);
  try
    t.Font.PixelsPerInch := 96;
    t.SetBounds(0, 0, 300, 200);
    c0 := t.Header.Columns.Add as TTyColumn;
    c0.Width := 100;
    c1 := t.Header.Columns.Add as TTyColumn;
    c1.Width := 50;
    c2 := t.Header.Columns.Add as TTyColumn;
    c2.Width := 80;
    t.Header.AutoSizeIndex := 1;
    t.Header.Options := [hoVisible, hoColumnResize, hoAutoResize];
    AssertEquals('the auto column takes the rest', t.ContentRect.Width - 180, c1.Width);
    c0.Width := 150;
    AssertEquals('and gives up what a neighbour took', t.ContentRect.Width - 230, c1.Width);
  finally
    t.Free;
  end;
end;

procedure THeaderAutoSizeTest.TestTreeEmptyListMessageRepaints;
var
  t: TTreePaintProbe;
begin
  t := TTreePaintProbe.Create(nil);
  try
    t.Invalidations := 0;
    t.EmptyListMessage := 'Nothing here';
    AssertTrue('an empty tree shows it at once', t.Invalidations > 0);
  finally
    t.Free;
  end;
end;

const
  FitPpis: array[0..4] of Integer = (96, 120, 144, 168, 192);

{ #372: the auto column fills the rest without running a pixel past it at any scale. Sized
  as MulDiv(width, 96, PPI) it could round up, and the columns then scaled back one pixel
  wider than the content area -- a horizontal scroll bar for nothing. Wide enough that the
  other two columns (180 logical px) fit at 192 PPI too. }
procedure THeaderAutoSizeTest.TestTreeAutoSizeFitsAtAnyScale;
var
  t: TTyTreeView;
  c: TTyColumn;
  k, w: Integer;
  at: string;
begin
  for k := 0 to High(FitPpis) do
    for w := 500 to 511 do
    begin
      at := Format('at %d PPI, %d px wide', [FitPpis[k], w]);
      t := TTyTreeView.Create(nil);
      try
        t.Font.PixelsPerInch := FitPpis[k];
        t.SetBounds(0, 0, w, 200);
        c := t.Header.Columns.Add as TTyColumn;
        c.Width := 100;
        c := t.Header.Columns.Add as TTyColumn;
        c.Width := 50;
        c := t.Header.Columns.Add as TTyColumn;
        c.Width := 80;
        t.Header.AutoSizeIndex := 1;
        t.Header.Options := [hoVisible, hoColumnResize, hoAutoResize];
        AssertTrue(Format('the columns fit %s (%d of %d)', [at, t.RangeX, t.ContentRect.Width]),
          t.RangeX <= t.ContentRect.Width);
        AssertTrue(Format('and still fill it %s (%d of %d)', [at, t.RangeX, t.ContentRect.Width]),
          t.RangeX >= t.ContentRect.Width - 1);
      finally
        t.Free;
      end;
    end;
end;

procedure THeaderAutoSizeTest.TestListAutoSizeFitsAtAnyScale;
var
  l: TListBarProbe;
  c: TTyColumn;
  k, w: Integer;
  at: string;
begin
  for k := 0 to High(FitPpis) do
    for w := 500 to 511 do
    begin
      at := Format('at %d PPI, %d px wide', [FitPpis[k], w]);
      l := TListBarProbe.Create(nil);
      try
        l.Font.PixelsPerInch := FitPpis[k];
        l.SetBounds(0, 0, w, 200);
        l.ViewStyle := lvsReport;
        c := l.Header.Columns.Add as TTyColumn;
        c.Width := 100;
        c := l.Header.Columns.Add as TTyColumn;
        c.Width := 50;
        c := l.Header.Columns.Add as TTyColumn;
        c.Width := 80;
        l.Items.Add.Caption := 'a';
        l.Header.AutoSizeIndex := 1;
        l.Header.Options := l.Header.Options + [hoAutoResize];
        AssertFalse('no horizontal bar ' + at, l.HBarVisible);
      finally
        l.Free;
      end;
    end;
end;

initialization
  RegisterTest(THeaderAutoSizeTest);
end.
