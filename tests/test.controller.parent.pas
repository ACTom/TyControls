unit test.controller.parent;
{$mode objfpc}{$H+}

{ #487. The visual parent supplies a theme, but only an explicit Controller
  belongs in the object inspector and in a form file. }
interface
uses
  Classes, SysUtils, Controls, Forms, ExtCtrls, LResources, fpcunit, testregistry,
  tyControls.Controller, tyControls.Base, tyControls.Panel, tyControls.TyLabel,
  tyControls.Frame, tyControls.Form, tyControls.Popup;

type
  TParentControllerTest = class(TTestCase)
  private
    FForm: TTyForm;
    FA, FB: TTyStyleController;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestVisualParentNotOwner;
    procedure TestReparentingMovesTheWholeSubtree;
    procedure TestExplicitChoiceAndReset;
    procedure TestFreedControllerRejoinsTheParent;
    procedure TestFrameAndFormScope;
    procedure TestFormChromeAndSurfaceReset;
    procedure TestEqualVersionStyleOverrides;
    procedure TestPlainContainerMovesBetweenThemes;
    procedure TestParentCanGoBeforeItsChild;
    procedure TestInheritedControllerIsNotStreamed;
    procedure TestEmbeddedFormFollowsItsHost;
    procedure TestDetachedPopupContent;
  end;

implementation

type
  TScopePanel = class(TTyPanel)
  public
    Changes: Integer;
    procedure Invalidate; override;
  end;
  TScopeLabel = class(TTyLabel)
  public
    Changes: Integer;
    procedure Invalidate; override;
  end;
  TScopeFrame = class(TTyFrame);

procedure TScopePanel.Invalidate;
begin
  Inc(Changes);
  inherited Invalidate;
end;

procedure TScopeLabel.Invalidate;
begin
  Inc(Changes);
  inherited Invalidate;
end;

procedure TParentControllerTest.SetUp;
begin
  FForm := TTyForm.CreateNew(nil);
  FA := TTyStyleController.Create(FForm);
  FB := TTyStyleController.Create(FForm);
  FA.LoadThemeCss(':root { --edge: 3px; } TyForm { background: #203040; }');
  FB.LoadThemeCss(':root { --edge: 6px; } TyForm { background: #506070; }');
end;

procedure TParentControllerTest.TearDown;
begin
  FForm.Free;
end;

procedure TParentControllerTest.TestVisualParentNotOwner;
var
  scope, child: TScopePanel;
  bridge: TPanel;
  lbl: TScopeLabel;
begin
  scope := TScopePanel.Create(FForm);
  scope.Parent := FForm;
  scope.Controller := FA;
  bridge := TPanel.Create(FForm);
  bridge.Parent := scope;
  child := TScopePanel.Create(FForm);
  child.Parent := bridge;
  lbl := TScopeLabel.Create(FForm);
  lbl.Parent := child;
  AssertSame('windowed, across an LCL panel', FA, child.ActiveController);
  AssertSame('graphic', FA, lbl.ActiveController);
  AssertNull('windowed property stays unset', child.Controller);
  AssertNull('graphic property stays unset', lbl.Controller);
  child.Changes := 0;
  lbl.Changes := 0;
  FA.Changed;
  AssertTrue('windowed listener', child.Changes > 0);
  AssertTrue('graphic listener', lbl.Changes > 0);
  child.Changes := 0;
  lbl.Changes := 0;
  TyDefaultController.Changed;
  AssertEquals('not on the global listener list', 0, child.Changes);
  AssertEquals('nor is the label', 0, lbl.Changes);
end;

procedure TParentControllerTest.TestReparentingMovesTheWholeSubtree;
var
  a, b, box: TScopePanel;
  lbl: TScopeLabel;
begin
  a := TScopePanel.Create(FForm);
  b := TScopePanel.Create(FForm);
  box := TScopePanel.Create(FForm);
  lbl := TScopeLabel.Create(FForm);
  a.Parent := FForm;
  b.Parent := FForm;
  a.Controller := FA;
  b.Controller := FB;
  lbl.Parent := box;
  box.Parent := a;
  AssertSame(FA, lbl.ActiveController);
  box.Parent := b;
  AssertSame(FB, box.ActiveController);
  AssertSame(FB, lbl.ActiveController);
  lbl.Changes := 0;
  FA.Changed;
  AssertEquals('old source released', 0, lbl.Changes);
  FB.Changed;
  AssertTrue('new source subscribed', lbl.Changes > 0);
  box.Parent := nil;
  AssertSame('detached', TyDefaultController, lbl.ActiveController);
  box.Free;
  FB.Changed;
end;

procedure TParentControllerTest.TestExplicitChoiceAndReset;
var
  outer, inner: TScopePanel;
  lbl: TScopeLabel;
begin
  outer := TScopePanel.Create(FForm);
  inner := TScopePanel.Create(FForm);
  lbl := TScopeLabel.Create(FForm);
  outer.Parent := FForm;
  inner.Parent := outer;
  lbl.Parent := inner;
  outer.Controller := FA;
  AssertSame('set after parenting', FA, lbl.ActiveController);
  inner.Controller := FA;
  outer.Controller := FB;
  AssertSame('explicit even if it matched before', FA, lbl.ActiveController);
  inner.Controller := nil;
  AssertSame(FB, lbl.ActiveController);
  lbl.Controller := TyDefaultController;
  outer.Controller := FA;
  AssertSame('explicit global', TyDefaultController, lbl.ActiveController);
  lbl.Controller := nil;
  AssertSame(FA, lbl.ActiveController);
end;

procedure TParentControllerTest.TestFreedControllerRejoinsTheParent;
var
  a, b: TScopePanel;
  lbl: TScopeLabel;
begin
  a := TScopePanel.Create(FForm);
  b := TScopePanel.Create(FForm);
  lbl := TScopeLabel.Create(FForm);
  a.Parent := FForm;
  b.Parent := a;
  lbl.Parent := b;
  b.Controller := FB;
  lbl.Controller := FB;
  a.Controller := FA;
  FreeAndNil(FB);
  AssertNull('both local references are dropped', lbl.Controller);
  AssertNull(b.Controller);
  AssertSame(FA, b.ActiveController);
  AssertSame(FA, lbl.ActiveController);
  lbl.Changes := 0;
  FA.Changed;
  AssertTrue('inherited after freeing the explicit one', lbl.Changes > 0);
  FreeAndNil(FA);
  AssertSame(TyDefaultController, lbl.ActiveController);
  lbl.Changes := 0;
  TyDefaultController.Changed;
  AssertTrue('returned to the global listener list', lbl.Changes > 0);
end;

procedure TParentControllerTest.TestFrameAndFormScope;
var
  frame: TTyFrame;
  lbl: TScopeLabel;
begin
  frame := TTyFrame.Create(FForm);
  frame.Parent := FForm;
  lbl := TScopeLabel.Create(FForm);
  lbl.Parent := frame;
  FForm.Controller := FA;
  AssertSame(FA, TScopeFrame(frame).ActiveController);
  AssertSame(FA, lbl.ActiveController);
  frame.Controller := FB;
  AssertSame(FB, lbl.ActiveController);
  FForm.Controller := nil;
  AssertSame('frame wins', FB, lbl.ActiveController);
  frame.Controller := nil;
  AssertSame(TyDefaultController, lbl.ActiveController);
end;

procedure TParentControllerTest.TestFormChromeAndSurfaceReset;
var
  lbl: TScopeLabel;
  bar: TTyTitleBar;
begin
  bar := TTyTitleBar.Create(FForm);
  bar.Parent := FForm;
  FForm.TitleBar := bar;
  lbl := TScopeLabel.Create(FForm);
  lbl.Parent := bar;
  FForm.ApplyChromeTheme(FA);
  AssertSame(FA, lbl.ActiveController);
  FForm.Controller := nil;
  AssertSame('drops the propagated chrome theme', TyDefaultController, lbl.ActiveController);
  FForm.ApplyChromeTheme(FB);
  FreeAndNil(FB);
  AssertNull('direct ApplyChromeTheme also observes lifetime', FForm.Controller);
  AssertSame(TyDefaultController, lbl.ActiveController);
end;

procedure TParentControllerTest.TestEqualVersionStyleOverrides;
var
  panel: TScopePanel;
  lbl: TScopeLabel;
begin
  panel := TScopePanel.Create(FForm);
  panel.Parent := FForm;
  lbl := TScopeLabel.Create(FForm);
  lbl.Parent := panel;
  panel.StyleOverride := 'border-width: var(--edge);';
  lbl.StyleOverride := panel.StyleOverride;
  AssertEquals('setup', FA.Model.ThemeVersion, FB.Model.ThemeVersion);
  FForm.Controller := FA;
  AssertEquals(3, panel.CurrentStyle.BorderWidth);
  AssertEquals(3, lbl.CurrentStyle.BorderWidth);
  FForm.Controller := FB;
  AssertEquals(6, panel.CurrentStyle.BorderWidth);
  AssertEquals(6, lbl.CurrentStyle.BorderWidth);
end;

procedure TParentControllerTest.TestPlainContainerMovesBetweenThemes;
var
  a, b: TScopePanel;
  bridge: TPanel;
  lbl: TScopeLabel;
begin
  a := TScopePanel.Create(FForm);
  b := TScopePanel.Create(FForm);
  a.Parent := FForm;
  b.Parent := FForm;
  a.Controller := FA;
  b.Controller := FB;
  bridge := TPanel.Create(FForm);
  bridge.Parent := a;
  lbl := TScopeLabel.Create(FForm);
  lbl.Parent := bridge;
  bridge.Parent := b;
  AssertSame('the LCL panel moved without setting the label parent', FB, lbl.ActiveController);
  bridge.Parent := nil;
  AssertSame('the bridge is detached', TyDefaultController, lbl.ActiveController);
end;

procedure TParentControllerTest.TestParentCanGoBeforeItsChild;
var
  panel: TScopePanel;
  lbl: TScopeLabel;
begin
  panel := TScopePanel.Create(FForm);
  panel.Parent := FForm;
  panel.Controller := FA;
  lbl := TScopeLabel.Create(FForm);
  lbl.Parent := panel;
  panel.Free;
  AssertNull(lbl.Parent);
  AssertSame(TyDefaultController, lbl.ActiveController);
  lbl.Changes := 0;
  FA.Changed;
  AssertEquals('orphan is no longer listening', 0, lbl.Changes);
end;

procedure TParentControllerTest.TestInheritedControllerIsNotStreamed;
var
  panel: TTyPanel;
  text: TStringStream;
begin
  FA.Name := 'LocalTheme';
  FForm.Controller := FA;
  panel := TTyPanel.Create(FForm);
  panel.Name := 'Box';
  panel.Parent := FForm;
  text := TStringStream.Create('');
  try
    WriteComponentAsTextToStream(text, panel);
    AssertEquals('inherited binding is transient', 0, Pos('Controller =', text.DataString));
    panel.Controller := FA;
    text.Size := 0;
    text.Position := 0;
    WriteComponentAsTextToStream(text, panel);
    AssertTrue('an explicit match is still stored',
      Pos('Controller = LocalTheme', text.DataString) > 0);
  finally
    text.Free;
  end;
end;

procedure TParentControllerTest.TestEmbeddedFormFollowsItsHost;
var
  embedded: TTyForm;
  panel: TScopePanel;
begin
  embedded := TTyForm.CreateNew(nil);
  try
    embedded.Parent := FForm;
    panel := TScopePanel.Create(embedded);
    panel.Parent := embedded;
    FForm.Controller := FA;
    AssertSame(FA, panel.ActiveController);
    AssertEquals('embedded background', FForm.Color, embedded.Color);
    embedded.Controller := FB;
    AssertSame(FB, panel.ActiveController);
    AssertTrue('own background', FForm.Color <> embedded.Color);
    embedded.Controller := nil;
    AssertEquals('back to host', FForm.Color, embedded.Color);
    FreeAndNil(FA);
    AssertSame('host lost its controller', TyDefaultController, panel.ActiveController);
  finally
    embedded.Free;
  end;
end;

procedure TParentControllerTest.TestDetachedPopupContent;
var
  popup: TTyDropdownPopup;
  lbl: TScopeLabel;
begin
  popup := TTyDropdownPopup.Create;
  lbl := TScopeLabel.Create(FForm);
  try
    popup.Controller := FA;
    popup.SetContent(lbl);
    AssertSame('on the helper form', FA, lbl.ActiveController);
    popup.Controller := FB;
    AssertSame('a reused popup', FB, lbl.ActiveController);
    FreeAndNil(FB);
    AssertNull('the popup must not use a freed controller on resize', popup.Controller);
    AssertSame(TyDefaultController, lbl.ActiveController);
    popup.Controller := FA;
  finally
    popup.Free;
  end;
  AssertNull('the owner keeps its content', lbl.Parent);
  AssertSame(TyDefaultController, lbl.ActiveController);
end;

initialization
  RegisterTest(TParentControllerTest);
end.
