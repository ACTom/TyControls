unit test.labelededit;
{$mode objfpc}{$H+}
interface

uses
  Classes, SysUtils, Controls, ExtCtrls, Forms, Graphics, LMessages, fpcunit, testregistry,
  tyControls.Controller, tyControls.Edit, tyControls.LabeledEdit;

type
  TLabeledEditTest = class(TTestCase)
  private
    FHost: TForm;
    FEdit: TTyLabeledEdit;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure DefaultsAndEditEngine;
    procedure LabelTracksAllFourSidesAndTheEditBounds;
    procedure LabelTracksParentVisibilityAndEnabled;
    procedure LabelUsesTheEditsController;
    procedure SideLabelRefitsWhenItsThemeChanges;
    procedure SideLabelRefitsOnControllerAndLocalStyleChanges;
    procedure FreedControllerRestoresGlobalThemeUpdates;
    procedure ClickAndMnemonicFocusTheEdit;
    procedure DesignerRenamePreservesACustomCaption;
    procedure FormStreamsOneEditWithANestedLabel;
    procedure FormKeepsTheAssignedLabelWidth;
    procedure SpacingFollowsTheCurrentDpi;
  end;

implementation

type
  TEditAccess = class(TTyLabeledEdit);
  TLabelAccess = class(TTyBoundLabel);
  TFormAccess = class(TForm);

procedure TLabeledEditTest.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(-4000, -4000, 600, 400);
  FEdit := TTyLabeledEdit.Create(FHost);
  FEdit.Name := 'Field';
  FEdit.Parent := FHost;
  FEdit.SetBounds(180, 100, 180, 30);
end;

procedure TLabeledEditTest.TearDown;
begin
  FHost.Free;
end;

procedure TLabeledEditTest.DefaultsAndEditEngine;
begin
  AssertTrue(FEdit.LabelPosition = lpAbove);
  AssertEquals(3, FEdit.LabelSpacing);
  AssertTrue(FEdit.EditLabel.Owner = FEdit);
  AssertTrue(csSubComponent in FEdit.EditLabel.ComponentStyle);
  AssertTrue(csNoDesignSelectable in FEdit.EditLabel.ControlStyle);
  AssertTrue(FEdit.EditLabel.FocusControl = FEdit);
  AssertEquals('naming in code leaves the caption empty', '', FEdit.EditLabel.Caption);
  FEdit.EditLabel.Caption := 'Name';
  FEdit.Text := 'Alice';
  FEdit.SelectAll;
  FEdit.SelText := 'Bob';
  AssertEquals('Bob', FEdit.Text);
  FEdit.Undo;
  AssertEquals('Alice', FEdit.Text);
  AssertEquals('Name', FEdit.EditLabel.Caption);
end;

procedure TLabeledEditTest.LabelTracksAllFourSidesAndTheEditBounds;
var
  L: TTyBoundLabel;
  W: Integer;
begin
  L := FEdit.EditLabel;
  L.Caption := 'User';
  FHost.Show;   // LCL delays anchor layout until the parent is visible
  FEdit.LabelSpacing := 9;
  AssertEquals(FEdit.Left, L.Left);
  AssertEquals(FEdit.Top - 9, L.Top + L.Height);
  FEdit.LabelPosition := lpBelow;
  FEdit.SetBounds(200, 80, 220, 32);
  AssertEquals(FEdit.Top + FEdit.Height + 9, L.Top);
  AssertEquals(FEdit.Left, L.Left);
  AssertEquals(FEdit.Width, L.Width);
  FEdit.LabelPosition := lpLeft;
  W := L.Width;
  L.Caption := 'Longer user name';
  AssertTrue('side label fits its new caption', L.Width > W);
  AssertEquals(FEdit.Left - 9, L.Left + L.Width);
  AssertEquals(FEdit.Top, L.Top);
  FEdit.LabelPosition := lpRight;
  FEdit.Width := 160;
  AssertEquals(FEdit.Left + FEdit.Width + 9, L.Left);
  AssertEquals(FEdit.Height, L.Height);
  FEdit.LabelPosition := lpAbove;
  AssertEquals(FEdit.Top - 9, L.Top + L.Height);
  AssertEquals(FEdit.Width, L.Width);
end;

procedure TLabeledEditTest.LabelTracksParentVisibilityAndEnabled;
var
  Other: TForm;
begin
  Other := TForm.CreateNew(nil);
  try
    FEdit.Visible := False;
    FEdit.Enabled := False;
    FEdit.Parent := nil;
    AssertTrue(FEdit.EditLabel.Parent = nil);
    FEdit.Parent := Other;
    AssertTrue(FEdit.EditLabel.Parent = Other);
    AssertFalse(FEdit.EditLabel.Visible);
    AssertFalse(FEdit.EditLabel.Enabled);
    FEdit.Show;
    FEdit.Enabled := True;
    FEdit.BiDiMode := bdRightToLeft;
    AssertTrue(FEdit.EditLabel.Visible);
    AssertTrue(FEdit.EditLabel.Enabled);
    AssertTrue(FEdit.EditLabel.BiDiMode = bdRightToLeft);
    FEdit.Free;
    AssertEquals('no orphan label', 0, Other.ControlCount);
  finally
    Other.Free;
  end;
end;

procedure TLabeledEditTest.LabelUsesTheEditsController;
var
  A, B: TTyStyleController;
begin
  A := TTyStyleController.Create(FHost);
  B := TTyStyleController.Create(FHost);
  FEdit.Controller := A;
  AssertTrue(FEdit.EditLabel.Controller = A);
  FEdit.Controller := B;
  A.Free;
  AssertTrue(FEdit.EditLabel.Controller = B);
  B.Free;
  AssertTrue(FEdit.Controller = nil);
  AssertTrue(FEdit.EditLabel.Controller = nil);
end;

procedure TLabeledEditTest.ClickAndMnemonicFocusTheEdit;
var
  Other: TTyEdit;
  Msg: TLMKey;
begin
  Other := TTyEdit.Create(FHost);
  Other.Parent := FHost;
  FEdit.EditLabel.Caption := '&Name';
  FHost.Show;
  Other.SetFocus;
  TLabelAccess(FEdit.EditLabel).Click;
  AssertTrue(FHost.ActiveControl = FEdit);
  Other.SetFocus;
  Msg := Default(TLMKey);
  Msg.Msg := LM_SYSCHAR;
  Msg.CharCode := Ord('N');
  Msg.KeyData := $20000000;   // Alt held
  AssertTrue(TFormAccess(FHost).DialogChar(Msg));
  AssertTrue(FHost.ActiveControl = FEdit);
end;

procedure TLabeledEditTest.SideLabelRefitsWhenItsThemeChanges;
var
  C: TTyStyleController;
  W: Integer;
begin
  C := TTyStyleController.Create(FHost);
  C.LoadThemeCss('TyLabel { font-size: 10px; }');
  FEdit.Controller := C;
  FEdit.LabelPosition := lpLeft;
  FEdit.EditLabel.Caption := 'Account';
  FHost.Show;
  W := FEdit.EditLabel.Width;
  C.LoadThemeCss('TyLabel { font-size: 20px; }');
  AssertTrue('larger theme font has room', FEdit.EditLabel.Width > W);
  AssertEquals(FEdit.Left - 3, FEdit.EditLabel.Left + FEdit.EditLabel.Width);
end;

procedure TLabeledEditTest.DesignerRenamePreservesACustomCaption;
begin
  TEditAccess(FEdit).SetDesigning(True);
  FEdit.Name := 'FirstName';
  AssertEquals('FirstName', FEdit.EditLabel.Caption);
  FEdit.Name := 'LastName';
  AssertEquals('LastName', FEdit.EditLabel.Caption);
  FEdit.EditLabel.Caption := 'Surname';
  FEdit.Name := 'FamilyName';
  AssertEquals('Surname', FEdit.EditLabel.Caption);
  AssertEquals('', FEdit.Text);
end;

procedure TLabeledEditTest.SideLabelRefitsOnControllerAndLocalStyleChanges;
var
  A, B: TTyStyleController;
  W: Integer;
begin
  A := TTyStyleController.Create(FHost);
  B := TTyStyleController.Create(FHost);
  A.LoadThemeCss('TyLabel { padding: 0px; }');
  B.LoadThemeCss('TyLabel { padding: 0px 10px; } TyLabel.wide { padding: 0px 20px; }');
  FEdit.Controller := A;
  FEdit.LabelPosition := lpLeft;
  FEdit.EditLabel.Caption := 'User';
  FHost.Show;
  W := FEdit.EditLabel.Width;
  FEdit.Controller := B;
  AssertEquals('a different controller with the same theme version', W + 20, FEdit.EditLabel.Width);
  FEdit.EditLabel.StyleClass := 'wide';
  AssertEquals('class padding', W + 40, FEdit.EditLabel.Width);
  FEdit.EditLabel.StyleOverride := 'padding: 0px 15px;';
  AssertEquals('instance padding', W + 30, FEdit.EditLabel.Width);
end;

procedure TLabeledEditTest.FreedControllerRestoresGlobalThemeUpdates;
var
  C: TTyStyleController;
  Saved: string;
  W: Integer;
begin
  Saved := TyDefaultController.StyleOverride;
  try
    TyDefaultController.StyleOverride := 'TyLabel { padding: 0px; }';
    FEdit.LabelPosition := lpLeft;
    FEdit.EditLabel.Caption := 'User';
    FHost.Show;
    W := FEdit.EditLabel.Width;
    C := TTyStyleController.Create(FHost);
    FEdit.Controller := C;
    C.Free;
    TyDefaultController.StyleOverride := 'TyLabel { padding: 0px 15px; }';
    AssertEquals('the label listens to the global controller again', W + 30, FEdit.EditLabel.Width);
  finally
    TyDefaultController.StyleOverride := Saved;
  end;
end;

procedure TLabeledEditTest.FormStreamsOneEditWithANestedLabel;
var
  Bin: TMemoryStream;
  Lfm: TStringStream;
  Dest: TForm;
  E: TTyLabeledEdit;
begin
  Bin := TMemoryStream.Create;
  Lfm := TStringStream.Create('');
  Dest := TForm.CreateNew(nil);
  try
    FEdit.Text := 'Ada';
    FEdit.EditLabel.Caption := '&Name';
    FEdit.EditLabel.Font.Style := [fsBold];
    FEdit.EditLabel.StyleClass := 'muted';
    FEdit.LabelPosition := lpLeft;
    FEdit.LabelSpacing := 12;
    Bin.WriteComponent(FHost);
    Bin.Position := 0;
    ObjectBinaryToText(Bin, Lfm);
    AssertTrue(Pos('EditLabel.Caption = ', Lfm.DataString) > 0);
    AssertEquals(0, Pos('object SubLabel', Lfm.DataString));
    AssertEquals(0, Pos('EditLabel.AnchorSide', Lfm.DataString));
    AssertEquals(0, Pos('EditLabel.FocusControl', Lfm.DataString));
    Bin.Position := 0;
    Bin.ReadComponent(Dest);
    E := Dest.FindComponent('Field') as TTyLabeledEdit;
    AssertEquals(2, Dest.ControlCount);
    AssertEquals('Ada', E.Text);
    AssertEquals('&Name', E.EditLabel.Caption);
    AssertTrue(fsBold in E.EditLabel.Font.Style);
    AssertEquals('muted', E.EditLabel.StyleClass);
    AssertTrue(E.EditLabel.FocusControl = E);
    AssertTrue(E.LabelPosition = lpLeft);
    AssertEquals(12, E.LabelSpacing);
    Dest.Show;
    AssertEquals(E.Left - 12, E.EditLabel.Left + E.EditLabel.Width);
  finally
    Dest.Free;
    Lfm.Free;
    Bin.Free;
  end;
end;

procedure TLabeledEditTest.SpacingFollowsTheCurrentDpi;
begin
  FEdit.EditLabel.Caption := 'Name';
  FEdit.LabelSpacing := 5;
  FHost.Show;
  FHost.AutoAdjustLayout(lapAutoAdjustForDPI, 96, 144, 0, 0);
  FHost.AutoAdjustLayout(lapAutoAdjustForDPI, 144, 192, 0, 0);
  AssertEquals(10, FEdit.Top - FEdit.EditLabel.Top - FEdit.EditLabel.Height);
  FEdit.LabelPosition := lpRight;
  AssertEquals(10, FEdit.EditLabel.Left - FEdit.Left - FEdit.Width);
  FHost.AutoAdjustLayout(lapAutoAdjustForDPI, 192, 96, 0, 0);
  AssertEquals(5, FEdit.EditLabel.Left - FEdit.Left - FEdit.Width);
  AssertEquals(5, FEdit.LabelSpacing);
end;

procedure TLabeledEditTest.FormKeepsTheAssignedLabelWidth;
var
  Wrap: Boolean;
  Bin: TMemoryStream;
  E: TTyLabeledEdit;
begin
  FEdit.LabelPosition := lpLeft;
  for Wrap := False to True do
  begin
    FEdit.EditLabel.AutoSize := Wrap;
    FEdit.EditLabel.WordWrap := Wrap;
    FEdit.EditLabel.Caption := 'Account name';
    FEdit.EditLabel.Width := 72;
    Bin := TMemoryStream.Create;
    try
      Bin.WriteComponent(FEdit);
      Bin.Position := 0;
      E := Bin.ReadComponent(nil) as TTyLabeledEdit;
      try
        AssertEquals(72, E.EditLabel.Width);
        AssertEquals(Wrap, E.EditLabel.AutoSize);
        AssertEquals(Wrap, E.EditLabel.WordWrap);
      finally
        E.Free;
      end;
    finally
      Bin.Free;
    end;
  end;
end;

initialization
  RegisterClass(TTyLabeledEdit);
  RegisterTest(TLabeledEditTest);
end.
