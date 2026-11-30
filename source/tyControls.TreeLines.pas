unit tyControls.TreeLines;
{ Tree lines and the boxed +/- expander, drawn the same way by every control that shows a
  tree (TTyTreeView, the grid's tree column, #280).

  What a control knows and these do not: where its rows are, which node is whose ancestor,
  and how its geometry mirrors. It works those out and hands over plain coordinates in
  device pixels; these turn them into strokes. A dashed line takes its phase from the
  pen's origin through x + y, not from where a segment starts: segments in consecutive rows
  run on as one line, a stub meets its vertical on the same pattern (a dotted line is one
  checkerboard), and the pattern scrolls with the content.

  Values (the tree view's --treeview-lines*, the grid's --grid-tree-*):
    lines:  guides | classic | none
    style:  solid | dotted (1px 1px) | dashed (3px 3px) | one or two lengths
    expander: chevron | plus-minus }
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Types, Math, BGRABitmapTypes,
  tyControls.Types, tyControls.Painter;

type
  { #101. guides: a vertical under every ancestor's expander and nothing at the node's own
    level; classic: an ancestor's vertical only while it has a sibling below, and the
    node's own elbow; none. }
  TTyTreeLinesKind = (tlkGuides, tlkClassic, tlkNone);

  { How the lines of one paint look, read once: colour, dash and gap in device pixels
    (0 = solid) and the origin the dash pattern takes its phase from. }
  TTyTreeLinePen = record
    Painter: TTyPainter;
    Color: TBGRAPixel;
    DashOn, DashOff: Integer;
    OriginX, OriginY: Integer;
  end;

{ #101. A lines token as a kind; anything not recognised is ADefault. }
function TyTreeLinesKind(const AText: string;
  ADefault: TTyTreeLinesKind = tlkGuides): TTyTreeLinesKind;
{ #101. A lines-style token as a dash and a gap in logical px, both 0 for a solid line:
  solid, dotted (1px 1px), dashed (3px 3px), or one or two lengths as in SVG's
  stroke-dasharray -- one length is a gap as long as the dash. Anything else, or a dash or
  gap under 1 px, is solid. }
procedure TyTreeLineDash(const AText: string; out AOn, AOff: Integer);
{ A pen for one paint: the dash scaled to the painter's dpi (at least 1 px each). }
function TyTreeLinePen(APainter: TTyPainter; const AColor: TBGRAPixel;
  const AStyleToken: string; AOriginX, AOriginY: Integer): TTyTreeLinePen;

{ One tree line, the far end exclusive as TTyPainter.DrawRule takes it, solid or dashed. }
procedure TyTreeRule(const APen: TTyTreeLinePen; AX1, AY1, AX2, AY2: Integer);
{ An ancestor's vertical through one row, at AX: always for guides, while the ancestor has
  a sibling below for classic, never for none. }
procedure TyTreeAncestorLine(const APen: TTyTreeLinePen; AKind: TTyTreeLinesKind;
  AX, ARowTop, ARowH: Integer; AAncestorHasNextSibling: Boolean);
{ classic: the node's own elbow -- from the row's top down to its middle at AMidX, then a
  stub to AStubEnd (either side), and on down to the row's bottom when a sibling follows.
  ABoxHalf > 0: a boxed +/- of that half sits on the junction and the lines stop at its
  edges. AFromAbove = False: nothing comes down to the junction from the row's top (a first
  root has nothing above it). }
procedure TyTreeOwnElbow(const APen: TTyTreeLinePen; AMidX, ARowTop, ARowH,
  AStubEnd: Integer; AHasNextSibling: Boolean; ABoxHalf: Integer;
  AFromAbove: Boolean = True);

{ #101. Half the boxed +/-: its side is 2 * half + 1, odd so that its sign has a centre --
  9 px at 96 dpi, smaller only when a row is too low for it. }
function TyTreeBoxHalf(APainter: TTyPainter; ARowH: Integer): Integer;
{ #101. The boxed +/- centred on (ACX, ACY): outlined in ALine, the sign in AInk, a minus
  when AExpanded, a plus when not. Inside is left as it is (the row's own ground). }
procedure TyTreeExpanderBox(APainter: TTyPainter; ACX, ACY, AHalf: Integer;
  const ALine: TBGRAPixel; AInk: TTyColor; AExpanded: Boolean);

implementation

uses
  tyControls.Css.Values;

function TyTreeLinesKind(const AText: string; ADefault: TTyTreeLinesKind): TTyTreeLinesKind;
begin
  if SameText(AText, 'classic') then
    Result := tlkClassic
  else if SameText(AText, 'none') then
    Result := tlkNone
  else if SameText(AText, 'guides') then
    Result := tlkGuides
  else
    Result := ADefault;
end;

procedure TyTreeLineDash(const AText: string; out AOn, AOff: Integer);
begin
  TyParseLineDash(AText, AOn, AOff);
end;

function TyTreeLinePen(APainter: TTyPainter; const AColor: TBGRAPixel;
  const AStyleToken: string; AOriginX, AOriginY: Integer): TTyTreeLinePen;
begin
  Result.Painter := APainter;
  Result.Color := AColor;
  TyTreeLineDash(AStyleToken, Result.DashOn, Result.DashOff);
  if Result.DashOn > 0 then
  begin
    Result.DashOn := Math.Max(1, APainter.Scale(Result.DashOn));
    Result.DashOff := Math.Max(1, APainter.Scale(Result.DashOff));
  end;
  Result.OriginX := AOriginX;
  Result.OriginY := AOriginY;
end;

procedure TyTreeRule(const APen: TTyTreeLinePen; AX1, AY1, AX2, AY2: Integer);
var
  lo, hi, c, ph, e, period: Integer;
  vert: Boolean;
  P: TTyPainter;
begin
  P := APen.Painter;
  if APen.DashOn <= 0 then
  begin
    P.DrawRule(AX1, AY1, AX2, AY2, APen.Color);
    Exit;
  end;
  vert := AX1 = AX2;
  { the pixels DrawRule would fill, as [lo, hi) along the line }
  if vert then
  begin
    if AY2 > AY1 then begin lo := AY1; hi := AY2; end
    else begin lo := AY2 + 1; hi := AY1 + 1; end;
  end
  else
  begin
    if AX2 > AX1 then begin lo := AX1; hi := AX2; end
    else begin lo := AX2 + 1; hi := AX1 + 1; end;
  end;
  period := APen.DashOn + APen.DashOff;
  c := lo;
  while c < hi do
  begin
    if vert then
      ph := (AX1 - APen.OriginX) + (c - APen.OriginY)
    else
      ph := (c - APen.OriginX) + (AY1 - APen.OriginY);
    ph := ph mod period;
    if ph < 0 then Inc(ph, period);
    if ph < APen.DashOn then
    begin
      e := Math.Min(hi, c + APen.DashOn - ph);
      if vert then
        P.DrawRule(AX1, c, AX1, e, APen.Color)
      else
        P.DrawRule(c, AY1, e, AY1, APen.Color);
      c := e;
    end
    else
      c := c + period - ph;
  end;
end;

procedure TyTreeAncestorLine(const APen: TTyTreeLinePen; AKind: TTyTreeLinesKind;
  AX, ARowTop, ARowH: Integer; AAncestorHasNextSibling: Boolean);
begin
  if AKind = tlkNone then Exit;
  if (AKind = tlkGuides) or AAncestorHasNextSibling then
    TyTreeRule(APen, AX, ARowTop, AX, ARowTop + ARowH);
end;

procedure TyTreeOwnElbow(const APen: TTyTreeLinePen; AMidX, ARowTop, ARowH,
  AStubEnd: Integer; AHasNextSibling: Boolean; ABoxHalf: Integer; AFromAbove: Boolean);
var
  midY: Integer;
begin
  midY := ARowTop + ARowH div 2;
  if ABoxHalf > 0 then
  begin
    if AFromAbove then
      TyTreeRule(APen, AMidX, ARowTop, AMidX, midY - ABoxHalf);
    if AStubEnd > AMidX + ABoxHalf + 1 then
      TyTreeRule(APen, AMidX + ABoxHalf + 1, midY, AStubEnd, midY)
    else if AStubEnd < AMidX - ABoxHalf - 1 then
      TyTreeRule(APen, AMidX - ABoxHalf - 1, midY, AStubEnd, midY);   // mirrored: runs left
    if AHasNextSibling then
      TyTreeRule(APen, AMidX, midY + ABoxHalf + 1, AMidX, ARowTop + ARowH);
  end
  else
  begin
    if AFromAbove then
      TyTreeRule(APen, AMidX, ARowTop, AMidX, midY);
    TyTreeRule(APen, AMidX, midY, AStubEnd, midY);
    if AHasNextSibling then
      TyTreeRule(APen, AMidX, midY, AMidX, ARowTop + ARowH);
  end;
end;

function TyTreeBoxHalf(APainter: TTyPainter; ARowH: Integer): Integer;
begin
  Result := APainter.Scale(9) div 2;
  if Result * 2 + 1 > ARowH - 2 then Result := Math.Max(2, (ARowH - 3) div 2);
end;

procedure TyTreeExpanderBox(APainter: TTyPainter; ACX, ACY, AHalf: Integer;
  const ALine: TBGRAPixel; AInk: TTyColor; AExpanded: Boolean);
var
  inner: Integer;
  box: TRect;
  ink: TBGRAPixel;
begin
  box := Rect(ACX - AHalf, ACY - AHalf, ACX + AHalf + 1, ACY + AHalf + 1);
  APainter.DrawRule(box.Left, box.Top, box.Right, box.Top, ALine);
  APainter.DrawRule(box.Left, box.Bottom - 1, box.Right, box.Bottom - 1, ALine);
  APainter.DrawRule(box.Left, box.Top, box.Left, box.Bottom, ALine);
  APainter.DrawRule(box.Right - 1, box.Top, box.Right - 1, box.Bottom, ALine);
  inner := Math.Max(2, APainter.Scale(2));
  ink := TyColorToBGRA(AInk);
  APainter.DrawRule(box.Left + inner, ACY, box.Right - inner, ACY, ink);
  if not AExpanded then
    APainter.DrawRule(ACX, box.Top + inner, ACX, box.Bottom - inner, ink);
end;

end.
