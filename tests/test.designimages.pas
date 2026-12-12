unit test.designimages;
{$mode objfpc}{$H+}

{ #311: the IDE-free half of the Object Inspector's ImageName and ImageIndex editors
  (designtime/tyControls.Design.ImageEditKit.pas). The editors themselves need IDEIntf, which
  tests/ cannot link (see test.designeditors); everything they decide is in the kit, and this
  unit checks it:

    - which image list serves a persistent: the control's own, a tool bar's lent one, the
      owner's of a collection item, a tool-window bar's manager's -- and none where the
      reference is not an image list (a 3.x form whose button still names an image collection);
    - the names a list offers (ours only, in index order, each once);
    - the drop-down entry: the picture in the row's text colour, then the text.

  The glyph buttons' Images becomes a TCustomImageList in 4.0 (#309's line). TFakeListButton
  publishes that shape on the real button base, so the "after" is tested today; the "before"
  (an image collection on the real button and tool bar) must give no list and no exception. }

interface

uses
  Classes, SysUtils, fpcunit, testregistry;

type
  TDesignImageKitTest = class(TTestCase)
  private
    FForm: TObject;
    FList, FOther: TObject;   // two TTyVirtualImageList, names a/b/c and x/y
    function NewList(const ANames: string): TObject;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { which list serves a persistent }
    procedure AButtonUsesItsOwnList;
    procedure AButtonWithoutAListUsesTheBarsList;
    procedure AButtonsOwnListWinsOverTheBars;
    procedure AnImageOnABarDoesNotTakeTheBarsList;
    procedure AReferenceThatIsNotAnImageListIsNoList;
    procedure TheBeforeShapeGivesNoListAndNoError;
    procedure AnItemUsesItsOwnersList;
    procedure AListItemTakesLargeImagesFirstThenSmall;
    procedure AListViewUsesTheListOfEachImageSlot;
    procedure AColumnUsesItsHeadersList;
    procedure APageUsesItsPagersList;
    procedure AToolWindowUsesTheManagersListThroughItsBar;
    procedure AGroupsItemUsesThePanelsList;
    procedure NothingGivesNoList;
    { the names }
    procedure TheNamesAreOursInIndexOrderOnceEach;
    procedure APlainImageListOffersNoNames;
    procedure TheIndexCaptionCarriesTheName;
    { the entry }
    procedure TheEntryDrawsThePictureInTheTextColour;
    procedure AnIndexTheListLacksLeavesTheSquareEmpty;
  end;

implementation

uses
  Types, Graphics, Controls, Forms, ImgList, TypInfo,
  tyControls.ImageCollection, tyControls.ImageDraw, tyControls.Icons.Lucide,
  tyControls.GlyphButtons, tyControls.ToolBar, tyControls.Image, tyControls.ComboBoxEx,
  tyControls.TreeView, tyControls.ListView, tyControls.ListView.Layout, tyControls.Columns, tyControls.TabSheet,
  tyControls.PageControl, tyControls.ToolWindows, tyControls.ToolWindows.Manager,
  tyControls.ListGroupPanel,
  tyControls.Design.ImageEditKit;

type
  { The 4.0 glyph button: its own Images is an image list. }
  TFakeListButton = class(TTyGlyphButtonBase)
  private
    FList: TCustomImageList;
    FName: string;
    FIndex: Integer;
  published
    property Images: TCustomImageList read FList write FList;
    property ImageName: string read FName write FName;
    property ImageIndex: Integer read FIndex write FIndex;
  end;

  { The 4.0 tool bar, as far as its buttons are concerned. }
  TFakeListBar = class(TCustomControl)
  private
    FList: TCustomImageList;
  published
    property Images: TCustomImageList read FList write FList;
  end;

  { What a 3.x form leaves behind: the reference is fixed up with whatever the form names. }
  TFakeWrongHost = class(TComponent)
  private
    FImages: TComponent;
  published
    property Images: TComponent read FImages write FImages;
  end;

var
  WidgetSetReady: Boolean = False;

procedure NeedWidgetSet;
begin
  if WidgetSetReady then Exit;
  Forms.Application.Initialize;
  WidgetSetReady := True;
end;

function TDesignImageKitTest.NewList(const ANames: string): TObject;
var
  l: TTyVirtualImageList;
begin
  l := TTyVirtualImageList.Create(TForm(FForm));
  l.Names.Text := ANames;
  Result := l;
end;

procedure TDesignImageKitTest.SetUp;
begin
  NeedWidgetSet;
  FForm := TForm.CreateNew(nil);
  FList := NewList('a'#10'b'#10'c');
  FOther := NewList('x'#10'y');
end;

procedure TDesignImageKitTest.TearDown;
begin
  FreeAndNil(FForm);   // owns both lists and every control below
  FList := nil;
  FOther := nil;
end;

{ ---- which list ---------------------------------------------------------------------------- }

procedure TDesignImageKitTest.AButtonUsesItsOwnList;
var
  b: TFakeListButton;
begin
  b := TFakeListButton.Create(TForm(FForm));
  b.Parent := TForm(FForm);
  b.Images := TCustomImageList(FList);
  AssertTrue('a button''s ImageName indexes its own list',
    TyDesignImageListFor(b) = TCustomImageList(FList));
end;

procedure TDesignImageKitTest.AButtonWithoutAListUsesTheBarsList;
var
  bar: TFakeListBar;
  b: TFakeListButton;
begin
  { Red when the parent step is skipped for glyph buttons: a tool bar lends its list. }
  bar := TFakeListBar.Create(TForm(FForm));
  bar.Parent := TForm(FForm);
  bar.Images := TCustomImageList(FList);
  b := TFakeListButton.Create(TForm(FForm));
  b.Parent := bar;
  AssertTrue('a button with no list of its own takes the bar''s',
    TyDesignImageListFor(b) = TCustomImageList(FList));
end;

procedure TDesignImageKitTest.AButtonsOwnListWinsOverTheBars;
var
  bar: TFakeListBar;
  b: TFakeListButton;
begin
  bar := TFakeListBar.Create(TForm(FForm));
  bar.Parent := TForm(FForm);
  bar.Images := TCustomImageList(FOther);
  b := TFakeListButton.Create(TForm(FForm));
  b.Parent := bar;
  b.Images := TCustomImageList(FList);
  AssertTrue('a button keeps its own list on a bar that has another',
    TyDesignImageListFor(b) = TCustomImageList(FList));
end;

procedure TDesignImageKitTest.AnImageOnABarDoesNotTakeTheBarsList;
var
  bar: TFakeListBar;
  img: TTyImage;
begin
  { Red when every control with an empty list falls back to its parent's: an image's name is
    resolved against its own list only, so the bar's names would be a list of wrong answers. }
  bar := TFakeListBar.Create(TForm(FForm));
  bar.Parent := TForm(FForm);
  bar.Images := TCustomImageList(FList);
  img := TTyImage.Create(TForm(FForm));
  img.Parent := bar;
  AssertTrue('an image with no list offers no names, whoever its parent is',
    TyDesignImageListFor(img) = nil);
  img.Images := TCustomImageList(FOther);
  AssertTrue('and its own list once it has one', TyDesignImageListFor(img) = TCustomImageList(FOther));
end;

procedure TDesignImageKitTest.AReferenceThatIsNotAnImageListIsNoList;
var
  host: TFakeWrongHost;
  coll: TTyImageCollection;
begin
  { Red when the found object is cast instead of tested: the result is then the collection
    posing as an image list. }
  host := TFakeWrongHost.Create(TForm(FForm));
  coll := TTyImageCollection.Create(TForm(FForm));
  host.Images := coll;
  AssertTrue('an image collection where a list belongs is no list',
    TyDesignImageListFor(host) = nil);
end;

procedure TDesignImageKitTest.TheBeforeShapeGivesNoListAndNoError;
var
  bar: TTyToolBar;
  b: TTyToolButton;
  g: TTyGlyphButton;
  coll: TTyImageCollection;
  ok: Boolean;
begin
  { Today the tool bar and the glyph buttons hold an image COLLECTION. Set through RTTI so this
    compiles in either shape; once their Images is a list, the setter refuses a collection and
    the answer is the same: no list. }
  coll := TTyImageCollection.Create(TForm(FForm));
  bar := TTyToolBar.Create(TForm(FForm));
  bar.Parent := TForm(FForm);
  b := TTyToolButton.Create(TForm(FForm));
  b.Parent := bar;
  g := TTyGlyphButton.Create(TForm(FForm));
  g.Parent := TForm(FForm);
  ok := True;
  try
    SetObjectProp(bar, 'Images', coll);
  except
    ok := False;   // the 4.0 setter may refuse loudly at run time; either way, no list
  end;
  try
    SetObjectProp(g, 'Images', coll);
  except
    ok := False;
  end;
  AssertTrue('a tool button on a bar holding a collection: no list',
    TyDesignImageListFor(b) = nil);
  AssertTrue('a glyph button holding a collection: no list', TyDesignImageListFor(g) = nil);
  if ok then;   // the setters' manner is #309's business, not this suite's
end;

procedure TDesignImageKitTest.AnItemUsesItsOwnersList;
var
  combo: TTyComboBoxEx;
  tree: TTyTreeView;
begin
  combo := TTyComboBoxEx.Create(TForm(FForm));
  combo.Parent := TForm(FForm);
  combo.Images := TCustomImageList(FList);
  AssertTrue('a combo row uses the combo''s list',
    TyDesignImageListFor(combo.ItemsEx.Add) = TCustomImageList(FList));
  tree := TTyTreeView.Create(TForm(FForm));
  tree.Parent := TForm(FForm);
  tree.Images := TCustomImageList(FOther);
  AssertTrue('a tree node uses the tree''s list',
    TyDesignImageListFor(tree.Items.Add(nil, 'n')) = TCustomImageList(FOther));
end;

procedure TDesignImageKitTest.AListItemTakesLargeImagesFirstThenSmall;
var
  lv: TTyListView;
  it: TCollectionItem;
begin
  { Red without the LargeImages / SmallImages step: a list view publishes no Images. Large
    first, the order the item resolves its own name in (ListView.pas OwnerImages). }
  lv := TTyListView.Create(TForm(FForm));
  lv.Parent := TForm(FForm);
  it := lv.Items.Add;
  lv.SmallImages := TCustomImageList(FOther);
  AssertTrue('small images when there are no large', TyDesignImageListFor(it) = TCustomImageList(FOther));
  lv.LargeImages := TCustomImageList(FList);
  AssertTrue('large images first', TyDesignImageListFor(it) = TCustomImageList(FList));
end;

procedure TDesignImageKitTest.AListViewUsesTheListOfEachImageSlot;
var
  lv: TTyListView;
  it, group: TCollectionItem;
begin
  lv := TTyListView.Create(TForm(FForm));
  lv.Parent := TForm(FForm);
  it := lv.Items.Add;
  group := lv.Groups.Add;
  lv.LargeImages := TCustomImageList(FList);
  lv.SmallImages := TCustomImageList(FOther);
  AssertNull('no state list', TyDesignImageListFor(it, 'StateIndex'));
  AssertNull('no title list', TyDesignImageListFor(group, 'TitleImage'));
  lv.StateImages := TCustomImageList(NewList('checked'));
  lv.GroupHeaderImages := TCustomImageList(NewList('folder'));
  AssertTrue('state', TyDesignImageListFor(it, 'StateIndex') = lv.StateImages);
  AssertTrue('group title', TyDesignImageListFor(group, 'TitleImage') = lv.GroupHeaderImages);
  AssertTrue('report overlay', TyDesignImageListFor(it, 'OverlayIndex') = lv.SmallImages);
  lv.ViewStyle := lvsTile;
  AssertTrue('tile overlay', TyDesignImageListFor(it, 'OverlayIndex') = lv.LargeImages);
end;

procedure TDesignImageKitTest.AColumnUsesItsHeadersList;
var
  lv: TTyListView;
  col: TCollectionItem;
begin
  lv := TTyListView.Create(TForm(FForm));
  lv.Parent := TForm(FForm);
  col := lv.Header.Columns.Add;
  lv.Header.Images := TCustomImageList(FList);
  AssertTrue('a column uses its header''s list', TyDesignImageListFor(col) = TCustomImageList(FList));
end;

procedure TDesignImageKitTest.APageUsesItsPagersList;
var
  pc: TTyPageControl;
begin
  pc := TTyPageControl.Create(TForm(FForm));
  pc.Parent := TForm(FForm);
  pc.Images := TCustomImageList(FList);
  AssertTrue('a page uses its pager''s list',
    TyDesignImageListFor(pc.AddPage('p')) = TCustomImageList(FList));
end;

procedure TDesignImageKitTest.AToolWindowUsesTheManagersListThroughItsBar;
var
  mgr: TTyToolWindowManager;
  bar: TTyToolWindowBar;
  win: TTyToolWindow;
begin
  { Red when the bar's published Images is all that is asked: the bar falls back to the
    manager's list, and the windows on it resolve their names there. }
  mgr := TTyToolWindowManager.Create(TForm(FForm));
  mgr.Images := TCustomImageList(FList);
  bar := TTyToolWindowBar.Create(TForm(FForm));
  bar.Parent := TForm(FForm);
  bar.Manager := mgr;
  win := TTyToolWindow.Create(TForm(FForm));
  win.Parent := bar;
  AssertTrue('a tool window on a bar without a list: the manager''s',
    TyDesignImageListFor(win) = TCustomImageList(FList));
  AssertTrue('a bar command: the same', TyDesignImageListFor(bar.Commands.Add) = TCustomImageList(FList));
  bar.Images := TCustomImageList(FOther);
  AssertTrue('the bar''s own list once it has one', TyDesignImageListFor(win) = TCustomImageList(FOther));
end;

procedure TDesignImageKitTest.AGroupsItemUsesThePanelsList;
var
  panel: TTyListGroupPanel;
  g: TTyListGroup;
begin
  { Red when only the first collection's owner is asked: an item's owner is its group. }
  panel := TTyListGroupPanel.Create(TForm(FForm));
  panel.Parent := TForm(FForm);
  panel.Images := TCustomImageList(FList);
  g := panel.Groups.Add;
  AssertTrue('a group uses the panel''s list', TyDesignImageListFor(g) = TCustomImageList(FList));
  AssertTrue('an item of a group too', TyDesignImageListFor(g.Items.Add) = TCustomImageList(FList));
end;

procedure TDesignImageKitTest.NothingGivesNoList;
var
  c: TCollection;
begin
  AssertTrue('nil', TyDesignImageListFor(nil) = nil);
  AssertTrue('a plain component', TyDesignImageListFor(TComponent.Create(TForm(FForm))) = nil);
  c := TCollection.Create(TCollectionItem);
  try
    AssertTrue('an item of an unowned collection', TyDesignImageListFor(c.Add) = nil);
  finally
    c.Free;
  end;
end;

{ ---- names --------------------------------------------------------------------------------- }

procedure TDesignImageKitTest.TheNamesAreOursInIndexOrderOnceEach;
var
  l: TTyVirtualImageList;
  names: TStringList;
begin
  { Red when blanks or repeats get through, when the order is sorted, or when 'Save' and 'save'
    are folded into one (the list's names are case-sensitive). }
  l := TTyVirtualImageList(NewList('zoom'#10'save'#10#10'save'#10'Save'#10'add'));
  names := TStringList.Create;
  try
    TyDesignImageNames(l, names);
    AssertEquals('zoom,save,Save,add', StringReplace(Trim(names.CommaText), '"', '', [rfReplaceAll]));
  finally
    names.Free;
  end;
end;

procedure TDesignImageKitTest.APlainImageListOffersNoNames;
var
  plain: TImageList;
  bmp: TBitmap;
  names: TStringList;
begin
  plain := TImageList.Create(TForm(FForm));
  bmp := TBitmap.Create;
  names := TStringList.Create;
  try
    bmp.SetSize(16, 16);
    plain.Add(bmp, nil);
    TyDesignImageNames(plain, names);
    TyDesignImageNames(nil, names);
    AssertEquals('an LCL list has indices, not names', 0, names.Count);
  finally
    names.Free;
    bmp.Free;
  end;
end;

procedure TDesignImageKitTest.TheIndexCaptionCarriesTheName;
begin
  AssertEquals('1  b', TyDesignIndexCaption(TCustomImageList(FList), '1'));
  AssertEquals('-1', TyDesignIndexCaption(TCustomImageList(FList), '-1'));
  AssertEquals('past the end', '7', TyDesignIndexCaption(TCustomImageList(FList), '7'));
  AssertEquals('no list', '1', TyDesignIndexCaption(nil, '1'));
end;

{ ---- the entry ----------------------------------------------------------------------------- }

{ Pixels in ARect that are not the white ground, and how many of those are clearly red. }
procedure CountInk(ABmp: TBitmap; const ARect: TRect; out AInk, ARed: Integer);
var
  x, y: Integer;
  c: TColor;
begin
  AInk := 0;
  ARed := 0;
  for y := ARect.Top to ARect.Bottom - 1 do
    for x := ARect.Left to ARect.Right - 1 do
    begin
      c := ColorToRGB(ABmp.Canvas.Pixels[x, y]);
      if c = clWhite then Continue;
      Inc(AInk);
      if (Red(c) > 120) and (Green(c) < 100) and (Blue(c) < 100) then Inc(ARed);
    end;
end;

function NewRow: TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(160, 24);
  Result.Canvas.Brush.Color := clWhite;
  Result.Canvas.FillRect(0, 0, 160, 24);
  Result.Canvas.Font.PixelsPerInch := 96;
  Result.Canvas.Font.Color := clRed;
end;

procedure TDesignImageKitTest.TheEntryDrawsThePictureInTheTextColour;
var
  l: TTyLucideImageList;
  bmp: TBitmap;
  ink, red: Integer;
begin
  { Red when the icon is not drawn, or drawn in the default black instead of the row's text
    colour (the selected row's text is white on the highlight). }
  l := TTyLucideImageList.Create(TForm(FForm));
  l.Names.Text := 'save';
  bmp := NewRow;
  try
    TyDesignDrawImageEntry(bmp.Canvas, Rect(0, 0, 160, 24), l, 0, 'save');
    CountInk(bmp, Rect(1, 2, 23, 22), ink, red);
    AssertTrue(Format('the picture is drawn in the square (%d inked pixels)', [ink]), ink > 20);
    AssertTrue(Format('in the text colour (%d of %d red)', [red, ink]), red * 2 > ink);
    CountInk(bmp, Rect(26, 0, 160, 24), ink, red);
    AssertTrue('the text follows the picture', ink > 10);
  finally
    bmp.Free;
  end;
end;

procedure TDesignImageKitTest.AnIndexTheListLacksLeavesTheSquareEmpty;
var
  l: TTyLucideImageList;
  bmp: TBitmap;
  ink, red: Integer;
begin
  l := TTyLucideImageList.Create(TForm(FForm));
  l.Names.Text := 'save';
  bmp := NewRow;
  try
    TyDesignDrawImageEntry(bmp.Canvas, Rect(0, 0, 160, 24), l, 1, '1');
    TyDesignDrawImageEntry(bmp.Canvas, Rect(0, 0, 160, 24), l, -1, '');
    CountInk(bmp, Rect(0, 0, 24, 24), ink, red);
    AssertEquals('nothing in the square', 0, ink);
  finally
    bmp.Free;
  end;
end;

initialization
  RegisterTest(TDesignImageKitTest);

end.
