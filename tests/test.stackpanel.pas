unit test.stackpanel;
{$mode objfpc}{$H+}
{ #471: TTyStackPanel. The pure TyStackLayout first, then the panel, then the form file. }
interface
uses
  Classes, SysUtils, Types, Controls, Forms, ExtCtrls, fpcunit, testregistry,
  tyControls.LayoutPanel, tyControls.StackPanel, tyControls.StyleModel;
type
  TTyStackLayoutTest = class(TTestCase)
  private
    function Item(AW, AH: Integer; AH2: TTyStackPanelHorizontalPositioning;
      AV: TTyStackPanelVerticalPositioning): TTyStackItem;
  published
    procedure TestVerticalStackGoesDown;
    procedure TestHorizontalPositioningAcrossAVerticalStack;
    procedure TestHorizontalStackGoesRight;
    procedure TestVerticalPositioningAcrossAHorizontalStack;
    procedure TestExtentLeavesFillOut;
    procedure TestEmpty;
  end;

  TTyStackPanelTest = class(TTestCase)
  private
    FForm: TForm;
    function MakePanel: TTyStackPanel;
    function Child(AP: TWinControl; AW, AH: Integer): TPanel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTypeKeyHangsUnderThePanel;
    procedure TestDefaultsAreVcls;
    procedure TestChildrenStackDown;
    procedure TestThePanelPositioningIsTheDefault;
    procedure TestAChildOverridesThePanel;
    procedure TestASelfSizingChildIsNotFilled;
    procedure TestAutoSizeOnTheRightOnTop;
    procedure TestAutoSizeCentredOnTheLeft;
    procedure TestADroppedChildLosesItsAnchors;
    procedure TestHorizontalOrientation;
    procedure TestTheOtherAxisSettingIsIgnored;
    procedure TestADroppedAlignedChildKeepsItsIntent;
    procedure TestSpacingIsATokenInStyleOverride;
    procedure TestControlIndexChangesTheOrder;
    procedure TestPreferredSize;
    procedure TestAResizedChildMovesTheOthers;
    procedure TestAFreedChildLeavesTheList;
  end;

  TTyStackPanelStreamTest = class(TTestCase)
  published
    procedure TestSettingsSurviveTheFormFile;
  end;

implementation

type
  THostForm = class(TForm)
  published
    Stack: TTyStackPanel;
  end;

  TStackAccess = class(TTyStackPanel)
  public
    function TypeKey: string;
  end;

function TStackAccess.TypeKey: string;
begin
  Result := GetStyleTypeKey;
end;

{ ---- TTyStackLayoutTest ---- }

function TTyStackLayoutTest.Item(AW, AH: Integer; AH2: TTyStackPanelHorizontalPositioning;
  AV: TTyStackPanelVerticalPositioning): TTyStackItem;
begin
  Result.Width := AW;
  Result.Height := AH;
  Result.HorizontalPositioning := AH2;
  Result.VerticalPositioning := AV;
end;

procedure TTyStackLayoutTest.TestVerticalStackGoesDown;
var r: TTyStackRects; ext: TSize;
begin
  r := TyStackLayout(TTyStackItems.Create(Item(50, 20, sphpLeft, spvpTop),
    Item(40, 30, sphpLeft, spvpTop)), Rect(10, 20, 210, 220), spoVertical, 4, ext);
  AssertEquals('first at the top', 20, r[0].Top);
  AssertEquals('second after a gap', 20 + 20 + 4, r[1].Top);
  AssertEquals('own height', 30, r[1].Bottom - r[1].Top);
end;

procedure TTyStackLayoutTest.TestHorizontalPositioningAcrossAVerticalStack;
var r: TTyStackRects; ext: TSize;
begin
  r := TyStackLayout(TTyStackItems.Create(Item(50, 10, sphpLeft, spvpTop),
    Item(50, 10, sphpCenter, spvpTop), Item(50, 10, sphpRight, spvpTop),
    Item(50, 10, sphpFill, spvpTop)), Rect(10, 20, 210, 220), spoVertical, 0, ext);
  AssertEquals('left', 10, r[0].Left);
  AssertEquals('centre', 10 + (200 - 50) div 2, r[1].Left);
  AssertEquals('right', 210 - 50, r[2].Left);
  AssertEquals('fill: from the left', 10, r[3].Left);
  AssertEquals('fill: the whole width', 200, r[3].Right - r[3].Left);
end;

procedure TTyStackLayoutTest.TestHorizontalStackGoesRight;
var r: TTyStackRects; ext: TSize;
begin
  r := TyStackLayout(TTyStackItems.Create(Item(50, 20, sphpLeft, spvpTop),
    Item(40, 30, sphpLeft, spvpTop)), Rect(10, 20, 210, 220), spoHorizontal, 6, ext);
  AssertEquals('first at the left', 10, r[0].Left);
  AssertEquals('second after a gap', 10 + 50 + 6, r[1].Left);
end;

procedure TTyStackLayoutTest.TestVerticalPositioningAcrossAHorizontalStack;
var r: TTyStackRects; ext: TSize;
begin
  r := TyStackLayout(TTyStackItems.Create(Item(10, 50, sphpLeft, spvpTop),
    Item(10, 50, sphpLeft, spvpCenter), Item(10, 50, sphpLeft, spvpBottom),
    Item(10, 50, sphpLeft, spvpFill)), Rect(10, 20, 210, 220), spoHorizontal, 0, ext);
  AssertEquals('top', 20, r[0].Top);
  AssertEquals('centre', 20 + (200 - 50) div 2, r[1].Top);
  AssertEquals('bottom', 220 - 50, r[2].Top);
  AssertEquals('fill: the whole height', 200, r[3].Bottom - r[3].Top);
end;

procedure TTyStackLayoutTest.TestExtentLeavesFillOut;
var ext: TSize;
begin
  TyStackLayout(TTyStackItems.Create(Item(50, 20, sphpLeft, spvpTop),
    Item(120, 30, sphpFill, spvpTop), Item(70, 10, sphpRight, spvpTop)),
    Rect(0, 0, 300, 300), spoVertical, 5, ext);
  AssertEquals('the widest that does not fill', 70, ext.cx);
  AssertEquals('the heights and the gaps', 20 + 30 + 10 + 10, ext.cy);
end;

procedure TTyStackLayoutTest.TestEmpty;
var ext: TSize;
begin
  AssertEquals('nothing', 0, Length(TyStackLayout(nil, Rect(0, 0, 10, 10), spoVertical, 2, ext)));
  AssertEquals('no extent', 0, ext.cy);
end;

{ ---- TTyStackPanelTest ---- }

procedure TTyStackPanelTest.SetUp;
begin
  FForm := TForm.CreateNew(nil);
end;

procedure TTyStackPanelTest.TearDown;
begin
  FForm.Free;
end;

function TTyStackPanelTest.MakePanel: TTyStackPanel;
begin
  Result := TTyStackPanel.Create(FForm);
  Result.Parent := FForm;
  Result.Font.PixelsPerInch := 96;
  Result.StyleOverride := 'padding: 0px;';
  Result.SetBounds(0, 0, 200, 200);
end;

function TTyStackPanelTest.Child(AP: TWinControl; AW, AH: Integer): TPanel;
begin
  Result := TPanel.Create(FForm);
  Result.SetBounds(0, 0, AW, AH);
  Result.Parent := AP;
end;

procedure TTyStackPanelTest.TestTypeKeyHangsUnderThePanel;
var p: TStackAccess;
begin
  p := TStackAccess.Create(FForm);
  AssertEquals('its own key', 'TyStackPanel', p.TypeKey);
  AssertEquals('drawn as a panel where a theme does not name it', 'TyPanel',
    TyTypeKeyParent('TyStackPanel'));
end;

procedure TTyStackPanelTest.TestDefaultsAreVcls;
var p: TTyStackPanel;
begin
  p := TTyStackPanel.Create(FForm);
  AssertTrue('vertical', p.Orientation = spoVertical);
  AssertTrue('left', p.HorizontalPositioning = sphpLeft);
  AssertTrue('centre', p.VerticalPositioning = spvpCenter);
  AssertEquals('spacing from the theme', -1, p.Spacing);
  AssertEquals('VCL''s width', 185, p.Width);
  AssertEquals('VCL''s height', 200, p.Height);
end;

procedure TTyStackPanelTest.TestChildrenStackDown;
var p: TTyStackPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 40, 30);
  AssertEquals('a at the top', 0, a.Top);
  AssertEquals('b under a and the theme''s gap (2)', 22, b.Top);
  AssertEquals('both on the left', 0, b.Left);
  AssertEquals('own width', 40, b.Width);
end;

procedure TTyStackPanelTest.TestThePanelPositioningIsTheDefault;
var p: TTyStackPanel; a: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  p.HorizontalPositioning := sphpCenter;
  AssertEquals('centred', (200 - 50) div 2, a.Left);
  p.HorizontalPositioning := sphpRight;
  AssertEquals('right', 150, a.Left);
  p.HorizontalPositioning := sphpFill;
  AssertEquals('filled', 200, a.Width);
end;

procedure TTyStackPanelTest.TestAChildOverridesThePanel;
var p: TTyStackPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  p.ControlHorizontalPositioning[b] := sphpRight;
  AssertTrue('read back', p.ControlHorizontalPositioning[b] = sphpRight);
  AssertEquals('b on the right', 150, b.Left);
  AssertEquals('a keeps the panel''s', 0, a.Left);
  p.HorizontalPositioning := sphpCenter;
  AssertEquals('a follows the panel', 75, a.Left);
  AssertEquals('b keeps its own', 150, b.Left);
end;

{ A child that sizes itself is not filled: LCL's autosizing and the layout would size it in turn
  for ever (a shown form hung). }
procedure TTyStackPanelTest.TestASelfSizingChildIsNotFilled;
var p: TTyStackPanel; a: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  a.AutoSize := True;
  p.HorizontalPositioning := sphpFill;
  AssertEquals('its own width', 50, a.Width);
  AssertEquals('at the left', 0, a.Left);
end;

{ Shown forms with an AutoSize stack: LCL's autosizing used to move the children to the top-left,
  the layout moved them back, and LCL raised "ChangeBounds loop detected". }
procedure TTyStackPanelTest.TestAutoSizeOnTheRightOnTop;
var p: TTyStackPanel; a, b: TPanel;
begin
  FForm.SetBounds(0, 0, 800, 400);
  FForm.Show;
  p := MakePanel;
  p.HorizontalPositioning := sphpRight;
  a := Child(p, 50, 25);
  b := Child(p, 70, 35);
  p.Align := alTop;
  p.AutoSize := True;
  Application.ProcessMessages;
  AssertEquals('as wide as the form', FForm.ClientWidth, p.Width);
  AssertEquals('as tall as the stack', 25 + 2 + 35, p.Height);
  AssertEquals('a on the right', p.Width - 50, a.Left);
  AssertEquals('b on the right', p.Width - 70, b.Left);
end;

procedure TTyStackPanelTest.TestAutoSizeCentredOnTheLeft;
var p: TTyStackPanel; a, b: TPanel;
begin
  FForm.SetBounds(0, 0, 800, 400);
  FForm.Show;
  p := MakePanel;
  p.Orientation := spoHorizontal;
  a := Child(p, 50, 25);
  b := Child(p, 70, 35);
  p.Align := alLeft;
  p.AutoSize := True;
  Application.ProcessMessages;
  AssertEquals('as tall as the form', FForm.ClientHeight, p.Height);
  AssertEquals('as wide as the stack', 50 + 2 + 70, p.Width);
  AssertEquals('a centred down', (p.Height - 25) div 2, a.Top);
  AssertEquals('b centred down', (p.Height - 35) div 2, b.Top);
end;

procedure TTyStackPanelTest.TestADroppedChildLosesItsAnchors;
var p: TTyStackPanel; a: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  AssertTrue('the panel places it: no anchors', a.Anchors = []);
end;

procedure TTyStackPanelTest.TestHorizontalOrientation;
var p: TTyStackPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 40, 30);
  p.Orientation := spoHorizontal;
  AssertEquals('a at the left', 0, a.Left);
  AssertEquals('b after a and the gap', 52, b.Left);
  AssertEquals('centred down (the default)', (200 - 30) div 2, b.Top);
  p.VerticalPositioning := spvpFill;
  AssertEquals('filled down', 200, a.Height);
end;

procedure TTyStackPanelTest.TestTheOtherAxisSettingIsIgnored;
var p: TTyStackPanel; a: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  p.ControlVerticalPositioning[a] := spvpBottom;   // counts in a horizontal stack only
  AssertEquals('still at the top of a vertical stack', 0, a.Top);
end;

procedure TTyStackPanelTest.TestADroppedAlignedChildKeepsItsIntent;
var p: TTyStackPanel; a: TPanel;
begin
  p := MakePanel;
  a := TPanel.Create(FForm);
  a.SetBounds(0, 0, 50, 20);
  a.Align := alTop;
  a.Parent := p;
  AssertTrue('Align gone', a.Align = alNone);
  AssertTrue('alTop meant: fill the width', p.ControlHorizontalPositioning[a] = sphpFill);
  AssertEquals('so it does', 200, a.Width);
end;

procedure TTyStackPanelTest.TestSpacingIsATokenInStyleOverride;
var p: TTyStackPanel; b: TPanel;
begin
  p := MakePanel;
  Child(p, 50, 20);
  b := Child(p, 50, 20);
  p.Spacing := 9;
  AssertTrue('written as the token', Pos('--stackpanel-spacing: 9px', p.StyleOverride) > 0);
  AssertEquals('the gap', 29, b.Top);
  p.Spacing := 0;
  AssertEquals('none', 20, b.Top);
  p.Spacing := -1;
  AssertEquals('the theme''s again', 22, b.Top);
end;

procedure TTyStackPanelTest.TestControlIndexChangesTheOrder;
var p: TTyStackPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  p.SetControlIndex(b, 0);
  AssertEquals('b on top', 0, b.Top);
  AssertEquals('a under it', 22, a.Top);
end;

procedure TTyStackPanelTest.TestPreferredSize;
var p: TTyStackPanel; w, h: Integer;
begin
  p := MakePanel;
  Child(p, 50, 20);
  Child(p, 70, 30);
  w := 0;
  h := 0;
  p.GetPreferredSize(w, h, True, True);
  AssertEquals('the widest child', 70, w);
  AssertEquals('the heights and the gap', 52, h);
  p.Orientation := spoHorizontal;
  p.GetPreferredSize(w, h, True, True);
  AssertEquals('side by side', 122, w);
  AssertEquals('the tallest', 30, h);
end;

procedure TTyStackPanelTest.TestAResizedChildMovesTheOthers;
var p: TTyStackPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  a.Height := 40;
  AssertEquals('b moves at once', 42, b.Top);
end;

procedure TTyStackPanelTest.TestAFreedChildLeavesTheList;
var p: TTyStackPanel; a, b: TPanel;
begin
  p := MakePanel;
  a := Child(p, 50, 20);
  b := Child(p, 50, 20);
  a.Free;
  AssertEquals('one entry', 1, p.ControlCollection.Count);
  AssertEquals('b moves up', 0, b.Top);
end;

{ ---- TTyStackPanelStreamTest ---- }

procedure TTyStackPanelStreamTest.TestSettingsSurviveTheFormFile;
var
  src, dst: THostForm;
  ms: TMemoryStream;
  a, b: TPanel;
begin
  src := THostForm.CreateNew(nil);
  dst := THostForm.CreateNew(nil);
  ms := TMemoryStream.Create;
  try
    src.Name := 'HostForm1';
    src.Stack := TTyStackPanel.Create(src);
    src.Stack.Name := 'Stack';
    src.Stack.Parent := src;
    src.Stack.StyleOverride := 'padding: 0px;';
    src.Stack.SetBounds(0, 0, 200, 200);
    a := TPanel.Create(src); a.Name := 'A'; a.SetBounds(0, 0, 50, 20); a.Parent := src.Stack;
    b := TPanel.Create(src); b.Name := 'B'; b.SetBounds(0, 0, 50, 20); b.Parent := src.Stack;
    src.Stack.Orientation := spoHorizontal;
    src.Stack.VerticalPositioning := spvpBottom;
    src.Stack.ControlVerticalPositioning[a] := spvpTop;
    src.Stack.SetControlIndex(b, 0);
    ms.WriteComponent(src);
    ms.Position := 0;
    ms.ReadComponent(dst);
    a := dst.FindComponent('A') as TPanel;
    b := dst.FindComponent('B') as TPanel;
    AssertTrue('Orientation', dst.Stack.Orientation = spoHorizontal);
    AssertTrue('VerticalPositioning', dst.Stack.VerticalPositioning = spvpBottom);
    AssertTrue('the child''s own', dst.Stack.ControlVerticalPositioning[a] = spvpTop);
    AssertEquals('order kept: B first', 0, dst.Stack.GetControlIndex(b));
    AssertEquals('laid out: A after B', 52, a.Left);
    AssertEquals('A at the top', 0, a.Top);
    AssertEquals('B at the bottom', 180, b.Top);
  finally
    ms.Free;
    dst.Free;
    src.Free;
  end;
end;

initialization
  RegisterClass(TTyStackPanel);
  RegisterClass(TPanel);
  RegisterTest(TTyStackLayoutTest);
  RegisterTest(TTyStackPanelTest);
  RegisterTest(TTyStackPanelStreamTest);
end.
