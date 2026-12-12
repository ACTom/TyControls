unit tyControls.Design.ImageEditKit;
{ What the Object Inspector's ImageName and ImageIndex editors know, without the IDE: which
  image list serves a persistent, the names that list offers, and how one entry of the
  drop-down is drawn (the picture, then the text). No IDE units, so tests/ links this unit and
  checks it directly; tyControls.Design.PropEditors wraps it in the two property editors.

  WHICH LIST SERVES A PERSISTENT. Every control that shows an icon keeps `Images` +
  `ImageIndex` + `ImageName`, the name resolved through the list. Where that list lives
  differs, and it is found the way each control finds it for itself:

    - a collection item (a combo-box row, a list-view item, a tree node, a header column, a
      tool-window command, a list-group panel's group or item) uses the list of the
      component that owns the collection -- through a group, for a group's items;
    - a control uses its own published list; a control with no list of its own (a tab sheet,
      a tool window) uses its parent's; a glyph button whose own list is empty uses its
      parent's too, because a tool bar lends its list to the buttons on it;
    - "its list" is the published `Images`, else `LargeImages`, else `SmallImages` (the list
      view resolves an item's name against LargeImages first, ListView.pas OwnerImages); a
      tool-window bar answers with EffectiveImages, which falls back to its manager's list.

  The list is read through published RTTI by property name and accepted only when the object
  found IS a TCustomImageList. Anything else -- nil, a missing property, or a reference of
  another class (a 3.x form whose button still names an image collection) -- is "no list",
  never a cast. Names come only from our own list (TTyCustomVirtualImageList); a plain LCL
  list is served by index and has none. }
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Math, Graphics, Controls, ImgList, TypInfo, LCLType,
  tyControls.Types, tyControls.ImageCollection, tyControls.ImageDraw,
  tyControls.GlyphButtons, tyControls.ToolWindows;

{ A list item can draw its state, overlay and group title from different lists.
  With no property name, keep the ordinary ImageName / ImageIndex lookup. }
function TyDesignImageListFor(APersistent: TPersistent;
  const APropertyName: string = ''): TCustomImageList;

{ The names AList offers, in index order, each once (the first index of a repeated name is
  the one IndexOf answers) and without blanks. Nothing for nil or a list that is not ours.
  Appends to ANames. }
procedure TyDesignImageNames(AList: TCustomImageList; ANames: TStrings);

{ The text of one ImageIndex drop-down entry: the index as the inspector stores it, followed by
  the name it stands for when the list has one ('3  save'). }
function TyDesignIndexCaption(AList: TCustomImageList; const AValue: string): string;

{ The height of a drop-down row that carries a picture: room for a 16 px icon at the canvas's
  PPI, or the text, whichever is taller, plus a little air. }
function TyDesignImageRowHeight(ACanvas: TCanvas): Integer;

{ One entry: item AIndex of AList in a square at the left of ARect (one pixel in, centred
  vertically, its side the row height less two), then AText after it. Our list renders the
  icon at exactly that size in the canvas's font colour (an icon-font glyph takes it as ink,
  so it follows the selection colour); a plain LCL list is drawn as it is, shrunk to fit when
  its images are taller than the row. An index the list does not have leaves the square
  empty; a nil list draws the text alone, from the left. Draws no background: the inspector
  has already painted it. }
procedure TyDesignDrawImageEntry(ACanvas: TCanvas; const ARect: TRect;
  AList: TCustomImageList; AIndex: Integer; const AText: string);

implementation

uses
  tyControls.ListView, tyControls.ListView.Layout;

type
  TListViewAccess = class(TTyCustomListView);
  TPersistentAccess = class(TPersistent);   // GetOwner, protected

{ The object a published class-typed property holds, or nil -- also for a property that does
  not exist or is not class-typed (GetObjectProp on such a property raises). }
function PublishedObject(AInstance: TObject; const AName: string): TObject;
var
  pi: PPropInfo;
begin
  Result := nil;
  if AInstance = nil then Exit;
  pi := GetPropInfo(AInstance, AName);
  if (pi = nil) or (pi^.PropType^.Kind <> tkClass) then Exit;
  Result := GetObjectProp(AInstance, pi);
end;

function HasPublished(AInstance: TObject; const AName: string): Boolean;
begin
  Result := (AInstance <> nil) and (GetPropInfo(AInstance, AName) <> nil);
end;

{ The list AHost shows its items' icons from. }
function ListOfHost(AHost: TObject): TCustomImageList;
const
  CListProps: array[0..2] of string = ('Images', 'LargeImages', 'SmallImages');
var
  i: Integer;
  obj: TObject;
begin
  Result := nil;
  if AHost = nil then Exit;
  { The bar draws a window's icon from EffectiveImages -- its own list, else the manager's
    shared one -- and resolves the window's name against that same list. Its published Images
    alone would miss the manager's list, which is the one a bar set up from the manager uses. }
  if AHost is TTyCustomToolWindowBar then
    Exit(TTyCustomToolWindowBar(AHost).EffectiveImages);
  for i := Low(CListProps) to High(CListProps) do
  begin
    obj := PublishedObject(AHost, CListProps[i]);
    { `is` on the object, never a cast: the stream fix-up assigns whatever component an old
      form names, so the reference may be of another class altogether. }
    if obj is TCustomImageList then
      Exit(TCustomImageList(obj));
  end;
end;

function TyDesignImageListFor(APersistent: TPersistent;
  const APropertyName: string): TCustomImageList;
var
  host: TPersistent;
  hops: Integer;
begin
  Result := nil;
  if APersistent = nil then Exit;
  try
    if APersistent is TCollectionItem then
    begin
      { Up through the collections to the first owner that is not itself an item: a list-group
        panel's item sits in a group, which sits in the panel. hops brakes a malformed cycle. }
      host := APersistent;
      hops := 0;
      while (host is TCollectionItem) and (hops < 16) do
      begin
        if TCollectionItem(host).Collection = nil then Exit;
        host := TCollectionItem(host).Collection.Owner;
        Inc(hops);
      end;
      if host is TTyCustomListView then
      begin
        if SameText(APropertyName, 'StateIndex') then
          Exit(TListViewAccess(host).StateImages);
        if SameText(APropertyName, 'TitleImage') then
          Exit(TListViewAccess(host).GroupHeaderImages);
        if SameText(APropertyName, 'OverlayIndex') then
        begin
          if TListViewAccess(host).ViewStyle in [lvsIcon, lvsTile] then
            Exit(TListViewAccess(host).LargeImages);
          Exit(TListViewAccess(host).SmallImages);
        end;
      end;
      if not (host is TCollectionItem) then
        Result := ListOfHost(host);
      Exit;
    end;
    Result := ListOfHost(APersistent);
    if Result <> nil then Exit;
    if not (APersistent is TComponent) then
    begin
      { #434: a nested object of a component (an edit button's SecondButton) shows its icon
        from the list of the component it belongs to (GetOwner), up to the first component. }
      host := TPersistentAccess(APersistent).GetOwner;
      hops := 0;
      while (host <> nil) and not (host is TComponent) and (hops < 16) do
      begin
        host := TPersistentAccess(host).GetOwner;
        Inc(hops);
      end;
      if host is TComponent then Result := ListOfHost(host);
      Exit;
    end;
    if not (APersistent is TControl) then Exit;
    { A control without a list of its own takes its parent's (a tab sheet, a tool window). A
      glyph button HAS one, but a tool bar lends its list to the buttons on it, so an empty
      one means "the bar's". Any other control's empty list means no list: an image on a tool
      bar does not show the bar's icons. }
    if HasPublished(APersistent, 'Images') and not (APersistent is TTyGlyphButtonBase) then
      Exit;
    Result := ListOfHost(TControl(APersistent).Parent);
  except
    { An editor must never bring the IDE down: a getter that raises is "no list". }
    Result := nil;
  end;
end;

procedure TyDesignImageNames(AList: TCustomImageList; ANames: TStrings);
var
  seen: TStringList;
  i: Integer;
  nm: string;
begin
  if (ANames = nil) or not (AList is TTyCustomVirtualImageList) then Exit;
  seen := TStringList.Create;
  try
    { Names are case-sensitive (TTyVirtualImageList.IndexOf), so 'Save' and 'save' are two. }
    seen.CaseSensitive := True;
    seen.Sorted := True;
    for i := 0 to TyImageCount(AList) - 1 do
    begin
      nm := TyImageNameOfIndex(AList, i);
      if (nm = '') or (seen.IndexOf(nm) >= 0) then Continue;
      seen.Add(nm);
      ANames.Add(nm);
    end;
  finally
    seen.Free;
  end;
end;

function TyDesignIndexCaption(AList: TCustomImageList; const AValue: string): string;
var
  idx: Integer;
  nm: string;
begin
  Result := AValue;
  if not TryStrToInt(Trim(AValue), idx) then Exit;
  nm := TyImageNameOfIndex(AList, idx);
  if nm <> '' then
    Result := AValue + '  ' + nm;
end;

function CanvasPPI(ACanvas: TCanvas): Integer;
begin
  Result := 96;
  if (ACanvas <> nil) and (ACanvas.Font.PixelsPerInch > 0) then
    Result := ACanvas.Font.PixelsPerInch;
end;

function TyDesignImageRowHeight(ACanvas: TCanvas): Integer;
begin
  Result := Max(ACanvas.TextHeight('Wg'), MulDiv(16, CanvasPPI(ACanvas), 96)) + 4;
end;

procedure TyDesignDrawImageEntry(ACanvas: TCanvas; const ARect: TRect;
  AList: TCustomImageList; AIndex: Integer; const AText: string);
var
  side, x, y, w, h: Integer;
  ink: TColor;
  style: TTextStyle;
begin
  if ACanvas = nil then Exit;
  x := ARect.Left;
  if AList <> nil then
  begin
    side := ARect.Bottom - ARect.Top - 2;
    if side >= 1 then
    begin
      y := ARect.Top + (ARect.Bottom - ARect.Top - side) div 2;
      if (AIndex >= 0) and (AIndex < TyImageCount(AList)) then
      begin
        if AList is TTyCustomVirtualImageList then
        begin
          ink := ColorToRGB(ACanvas.Font.Color);
          TyDrawImage(ACanvas, AList, AIndex, ARect.Left + 1, y, side, CanvasPPI(ACanvas), False,
            TyRGBA(Red(ink), Green(ink), Blue(ink), 255));
        end
        else if AList.Height > side then
        begin
          { A baked list has the sizes it has: shrink one that does not fit the row, keeping
            its proportions, as LCL's own ImageIndex editor does. }
          h := side;
          w := Max(1, MulDiv(side, AList.Width, Max(1, AList.Height)));
          AList.StretchDraw(ACanvas, AIndex, Bounds(ARect.Left + 1, y, w, h), True);
          side := w;
        end
        else
          TyDrawImage(ACanvas, AList, AIndex, ARect.Left + 1, y, side, CanvasPPI(ACanvas), False);
      end;
      x := ARect.Left + 1 + side + 2;
    end;
  end;
  FillChar(style{%H-}, SizeOf(style), 0);
  style.Alignment := taLeftJustify;
  style.Layout := tlCenter;
  style.Clipping := True;
  style.SingleLine := True;
  ACanvas.Brush.Style := bsClear;
  ACanvas.TextRect(Rect(x, ARect.Top, ARect.Right, ARect.Bottom), x + 2, ARect.Top, AText, style);
end;

end.
