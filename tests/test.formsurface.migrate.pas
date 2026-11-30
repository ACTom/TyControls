unit test.formsurface.migrate;
{$mode objfpc}{$H+}
{ Moving off TTyFormSurface (#302): the class is deprecated and stays loadable through 4.x,
  the IDE's form template writes none, and the library itself names the final class only
  where it must (registration), with the deprecation warning switched off there.

  This unit names the final class on purpose (a form written for 3.x declares it), so the
  warning is off below. (Set after the last uses clause: compiling a used unit there resets it.) }
interface
uses
  Classes, SysUtils, StrUtils, Controls, Forms, Graphics, Menus, fpcunit, testregistry, FileUtil,
  tyControls.Button, tyControls.TyLabel, tyControls.Edit, tyControls.Panel,
  tyControls.Controller, tyControls.Form, tyControls.FormSurface,
  tyControls.Design.FormTemplate;
type
  TFormSurfaceMigrateTest = class(TTestCase)
  published
    procedure TestTheFormTemplateDeclaresNoSurface;
    procedure TestTheFormTemplateStreamsWithItsBarOnTheForm;
    procedure TestA3xFormStillLoadsAndShowsItsControls;
    procedure TestTheLibraryNamesTheFinalClassOnlyWithTheWarningOff;
    procedure TestNoFormOfTheLibraryHoldsASurface;
  end;

  { TyDissolveFormSurface: "Move controls out of the Surface". The layout is run by hand
    (AlignControls down the tree): a form that is never shown is never laid out by the LCL. }
  TDissolveSurfaceTest = class(TTestCase)
  private
    FDeleted: Integer;
    procedure CountAndFree(ASurface: TTyCustomFormSurface);
    procedure SurfaceClicked(Sender: TObject);
  published
    procedure TestEveryControlKeepsItsPlace;
    procedure TestEveryControlKeepsItsPlaceWhenTheFormIsResized;
    procedure TestTheTabOrderIsTheSame;
    procedure TestTheZOrderIsTheSame;
    procedure TestTheControlsAndTheBarBelongToTheFormAndTheSurfaceIsGone;
    procedure TestAFormWithoutASurfaceIsLeftAlone;
    procedure TestASurfaceThatDoesNotFillTheFormIsRefused;
    procedure TestAnAlignedControlBesideTheSurfaceIsRefused;
    procedure TestASurfaceWithAnEventHandlerIsRefused;
    procedure TestAtDesignTimeTheMoveRaisesNoWarning;
    procedure TestASurfaceAwayFromTheClientOriginIsRefused;
    procedure TestEveryEntryOfTheListIsRefused;
    procedure TestAMoveThatRaisesPutsEverythingBack;
  end;

implementation

uses
  tyControls.StrConsts,
  test.designregistry;   // RepoRoot

{$WARN SYMBOL_DEPRECATED OFF}

type
  { The class the IDE's template generates (T<ResourceName>), with the fields it declares. }
  TTemplateForm = class(TTyForm)
  published
    TyTitleBar1: TTyTitleBar;
    TyStyleController1: TTyStyleController;
  end;

  { The 3.x-shaped fixture tests/fixtures/formsurface/form3x.lfm. That file is never run
    through scripts/remove-form-surface.py: it is what a form written for 3.x looks like. }
  TForm3x = class(TTyForm)
  published
    Surface: TTyFormSurface;
    Bar: TTyTitleBar;
    Side: TTyPanel;
    SideButton: TTyButton;
    Caption1: TTyLabel;
    Name1: TTyEdit;
    Ok: TTyButton;
  protected
    { the form's design-time warnings, counted instead of shown }
    procedure ShowDesignWarning(const AText: string); override;
  public
    Warnings: Integer;
    procedure Design;
  end;

procedure TForm3x.ShowDesignWarning(const AText: string);
begin
  Inc(Warnings);
end;

{ The form and everything it owns as the designer holds them (csDesigning). }
procedure TForm3x.Design;
begin
  SetDesigning(True, True);
end;

procedure ReadFormText(const AText: string; AForm: TComponent);
var
  txt: TStringStream;
  bin: TMemoryStream;
begin
  txt := TStringStream.Create(AText);
  bin := TMemoryStream.Create;
  try
    ObjectTextToBinary(txt, bin);
    bin.Position := 0;
    bin.ReadComponent(AForm);
  finally
    bin.Free;
    txt.Free;
  end;
end;

{ AControl and every parent up to (not including) its form are visible: what IsVisible says
  once the form is shown (the test never shows it). }
function ShownOnForm(AControl: TControl): Boolean;
begin
  Result := True;
  while (AControl <> nil) and not (AControl is TCustomForm) do
  begin
    if not AControl.Visible then Exit(False);
    AControl := AControl.Parent;
  end;
  Result := AControl <> nil;
end;

function FileText(const APath: string): string;
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(APath);
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

{ Red while the template still writes a Surface (designtime/tyControls.Design.FormTemplate.pas). }
procedure TFormSurfaceMigrateTest.TestTheFormTemplateDeclaresNoSurface;
var
  withCtl: Boolean;
begin
  for withCtl := False to True do
  begin
    AssertEquals('no Surface field (controller ' + BoolToStr(withCtl, True) + ')', 0,
      Pos('Surface', TyFormTemplateFields(withCtl)));
    AssertEquals('no Surface object in the form file (controller ' + BoolToStr(withCtl, True) + ')',
      0, Pos('Surface', TyFormTemplateLfm('Form1', withCtl)));
    AssertTrue('the bar is still declared', Pos('TyTitleBar1: TTyTitleBar;',
      TyFormTemplateFields(withCtl)) > 0);
  end;
end;

{ Red while the template nests the title bar in a Surface: the bar's parent is then the Surface. }
procedure TFormSurfaceMigrateTest.TestTheFormTemplateStreamsWithItsBarOnTheForm;
var
  withCtl: Boolean;
  f: TTemplateForm;
  i: Integer;
begin
  for withCtl := False to True do
  begin
    f := TTemplateForm.CreateNew(nil);
    try
      ReadFormText(TyFormTemplateLfm('TemplateForm', withCtl), f);
      AssertNotNull('the bar streamed', f.TyTitleBar1);
      AssertTrue('the bar is the form''s own child', f.TyTitleBar1.Parent = f);
      AssertTrue('and the form''s title bar', f.TitleBar = f.TyTitleBar1);
      AssertEquals('aligned to the top', Ord(alTop), Ord(f.TyTitleBar1.Align));
      AssertEquals('its caption is the form''s name', 'TemplateForm', f.TyTitleBar1.Caption);
      for i := 0 to f.ComponentCount - 1 do
        AssertFalse('no Surface among the components: ' + f.Components[i].Name,
          f.Components[i] is TTyCustomFormSurface);
      if withCtl then
      begin
        AssertNotNull('the main form''s controller streamed', f.TyStyleController1);
        AssertTrue('the form is themed by it', f.Controller = f.TyStyleController1);
        AssertTrue('and so is the bar', f.TyTitleBar1.Controller = f.TyStyleController1);
      end;
    finally
      f.Free;
    end;
  end;
end;

{ Red if a form written for 3.x stops loading: the class unregistered, renamed or removed. }
procedure TFormSurfaceMigrateTest.TestA3xFormStillLoadsAndShowsItsControls;
var
  f: TForm3x;
  c: TControl;
begin
  f := TForm3x.CreateNew(nil);
  try
    ReadFormText(FileText(RepoRoot + 'tests' + PathDelim + 'fixtures' + PathDelim
      + 'formsurface' + PathDelim + 'form3x.lfm'), f);
    AssertNotNull('the Surface streamed', f.Surface);
    AssertTrue('it is the form''s child', f.Surface.Parent = f);
    AssertEquals('filling the form', Ord(alClient), Ord(f.Surface.Align));
    AssertTrue('the title bar is the form''s', f.TitleBar = f.Bar);
    for c in [TControl(f.Bar), f.Side, f.Caption1, f.Name1, f.Ok] do
    begin
      AssertTrue(c.Name + ' sits on the Surface', c.Parent = f.Surface);
      AssertTrue(c.Name + ' is shown', ShownOnForm(c));
    end;
    AssertTrue('a nested control keeps its own parent', f.SideButton.Parent = f.Side);
    AssertTrue('and is shown', ShownOnForm(f.SideButton));
    AssertEquals('the label kept its text', 'A windowless label', f.Caption1.Caption);
    AssertEquals('anchors survive', Ord(akRight), Ord(akRight) * Ord(akRight in f.Ok.Anchors));
  finally
    f.Free;
  end;
end;

{ Every place in source/, designtime/ and tools/ that names TTyFormSurface sits
  where SYMBOL_DEPRECATED is switched off; elsewhere the library goes through
  TTyCustomFormSurface. Red when a reference to the final class is added without it (the
  package would then build with the deprecation warning of our own making). }
procedure TFormSurfaceMigrateTest.TestTheLibraryNamesTheFinalClassOnlyWithTheWarningOff;
var
  files: TStringList;
  dirs: array of string;
  d, bad, seen: string;
  i, hits: Integer;

  procedure ScanFile(const APath: string);
  var
    s, tok, dir: string;
    p, n, j: Integer;
    off: Boolean;
    stack: array of Boolean;
  begin
    s := FileText(APath);
    n := Length(s);
    p := 1;
    off := False;
    stack := nil;
    while p <= n do
    begin
      if (s[p] = '{') and (p < n) and (s[p + 1] = '$') then
      begin
        j := PosEx('}', s, p);
        if j = 0 then j := n;
        dir := UpperCase(Copy(s, p + 2, j - p - 2));
        if Pos('PUSH', dir) = 1 then
        begin
          SetLength(stack, Length(stack) + 1);
          stack[High(stack)] := off;
        end
        else if (Pos('POP', dir) = 1) and (Length(stack) > 0) then
        begin
          off := stack[High(stack)];
          SetLength(stack, Length(stack) - 1);
        end;
        if Pos('SYMBOL_DEPRECATED', dir) > 0 then
          off := Pos('OFF', dir) > 0;
        // a {$PUSH}{$WARN ...} pair on one line is two directives; continue after this one
        p := j + 1;
      end
      else if s[p] = '{' then
      begin
        j := PosEx('}', s, p);
        if j = 0 then j := n;
        p := j + 1;
      end
      else if (s[p] = '(') and (p < n) and (s[p + 1] = '*') then
      begin
        j := PosEx('*)', s, p + 2);
        if j = 0 then j := n;
        p := j + 2;
      end
      else if (s[p] = '/') and (p < n) and (s[p + 1] = '/') then
      begin
        while (p <= n) and not (s[p] in [#10, #13]) do Inc(p);
      end
      else if s[p] = '''' then
      begin
        Inc(p);
        while (p <= n) and (s[p] <> '''') do Inc(p);
        Inc(p);
      end
      else if s[p] in ['A'..'Z', 'a'..'z', '_'] then
      begin
        j := p;
        while (j <= n) and (s[j] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(j);
        tok := Copy(s, p, j - p);
        if SameText(tok, 'TTyFormSurface') then
        begin
          Inc(hits);
          { the declaration of the class itself is no use of it }
          if not ((Pos('= class(', Copy(s, j, 12)) > 0) or (Pos('=class(', Copy(s, j, 12)) > 0))
             and not off then
            bad := bad + LineEnding + '  ' + ExtractRelativePath(RepoRoot, APath) + ' at '
              + IntToStr(p);
        end;
        p := j;
      end
      else
        Inc(p);
    end;
  end;

begin
  dirs := ['source', 'designtime', 'tools'];
  bad := '';
  hits := 0;
  seen := '';
  for d in dirs do
  begin
    files := FindAllFiles(RepoRoot + d, '*.pas;*.pp;*.inc;*.lpr', True);
    try
      for i := 0 to files.Count - 1 do
        ScanFile(files[i]);
      seen := seen + ' ' + d + ':' + IntToStr(files.Count);
    finally
      files.Free;
    end;
  end;
  AssertTrue('anti-vacuity: the scan found the registrations (' + seen + ')', hits >= 3);
  AssertEquals('TTyFormSurface named with the deprecation warning on:' + bad, '', bad);
end;

{ Red while a form of the examples or the tools still keeps its controls in a Surface (they were
  converted with scripts/remove-form-surface.py). Build output (lib/) is not looked at. }
procedure TFormSurfaceMigrateTest.TestNoFormOfTheLibraryHoldsASurface;
var
  files: TStringList;
  d, bad: string;
  i, n: Integer;
begin
  bad := '';
  n := 0;
  for d in ['examples', 'tools'] do
  begin
    files := FindAllFiles(RepoRoot + d, '*.lfm', True);
    try
      for i := 0 to files.Count - 1 do
      begin
        if Pos(PathDelim + 'lib' + PathDelim, files[i]) > 0 then Continue;
        Inc(n);
        if Pos('TTyFormSurface', FileText(files[i])) > 0 then
          bad := bad + LineEnding + '  ' + ExtractRelativePath(RepoRoot, files[i]);
      end;
    finally
      files.Free;
    end;
  end;
  AssertTrue('anti-vacuity: the form files were found', n >= 60);
  AssertEquals('form files with a Surface:' + bad, '', bad);
end;

{ TDissolveSurfaceTest }

type
  TWinControlAccess = class(TWinControl);
  { the Surface's protected properties (the final class publishes few) }
  TSurfaceCrack = class(TTyCustomFormSurface);
  TComponentCrack = class(TComponent);

  { A label that cannot be put on a form: moving it out of the Surface raises. }
  TRaisingLabel = class(TTyLabel)
  protected
    procedure SetParent(NewParent: TWinControl); override;
  end;

procedure TRaisingLabel.SetParent(NewParent: TWinControl);
begin
  if NewParent is TCustomForm then
    raise EInvalidOperation.Create('this label stays where it is');
  inherited SetParent(NewParent);
end;

{ The fixture, plus what it lacks for these tests: an alClient panel and a button on the
  Surface. With AAnchored the button is anchored to the Surface's left edge (a reference to the
  Surface, which the move refuses). }
function NewFixture(AAnchored: Boolean = False): TForm3x;
var
  notes: TTyPanel;
  pinned: TTyButton;
begin
  Result := TForm3x.CreateNew(nil);
  ReadFormText(FileText(RepoRoot + 'tests' + PathDelim + 'fixtures' + PathDelim
    + 'formsurface' + PathDelim + 'form3x.lfm'), Result);
  notes := TTyPanel.Create(Result);
  notes.Name := 'Notes';
  notes.Parent := Result.Surface;
  notes.Align := alClient;
  pinned := TTyButton.Create(Result);
  pinned.Name := 'Pinned';
  pinned.Parent := Result.Surface;
  pinned.SetBounds(24, 230, 90, 26);
  if AAnchored then
  begin
    pinned.BorderSpacing.Left := 24;
    pinned.AnchorSide[akLeft].Control := Result.Surface;
    pinned.AnchorSide[akLeft].Side := asrLeft;
  end;
end;

procedure Layout(AControl: TWinControl);
var
  r: TRect;
  i: Integer;
begin
  r := AControl.ClientRect;
  TWinControlAccess(AControl).AlignControls(nil, r);
  for i := 0 to AControl.ControlCount - 1 do
    if AControl.Controls[i] is TWinControl then
      Layout(TWinControl(AControl.Controls[i]));
end;

{ Every control under AForm but the Surface, with its rectangle in the form's client
  coordinates, one line each, sorted by name. }
function Geometry(AForm: TCustomForm): string;
var
  sl: TStringList;

  procedure Walk(AParent: TWinControl; AX, AY: Integer);
  var
    i: Integer;
    c: TControl;
  begin
    for i := 0 to AParent.ControlCount - 1 do
    begin
      c := AParent.Controls[i];
      if not (c is TTyCustomFormSurface) then
        sl.Add(Format('%s %d,%d %dx%d', [c.Name, AX + c.Left, AY + c.Top, c.Width, c.Height]));
      if c is TWinControl then
        Walk(TWinControl(c), AX + c.Left, AY + c.Top);
    end;
  end;

begin
  sl := TStringList.Create;
  try
    Walk(AForm, 0, 0);
    sl.Sort;
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

{ The names of AForm's descendants in the order Tab visits them, the Surface left out. }
function TabSequence(AForm: TCustomForm): string;
var
  l: TFPList;
  i: Integer;
begin
  Result := '';
  l := TFPList.Create;
  try
    AForm.GetTabOrderList(l);
    for i := 0 to l.Count - 1 do
      if not (TObject(l[i]) is TTyCustomFormSurface) then
        Result := Result + TControl(l[i]).Name + ' ';   // the bar's own buttons have no name
  finally
    l.Free;
  end;
end;

{ The form's controls back to front, the Surface's in its place. }
function ZSequence(AForm: TCustomForm): string;

  function Walk(AParent: TWinControl): string;
  var
    i: Integer;
    c: TControl;
  begin
    Result := '';
    for i := 0 to AParent.ControlCount - 1 do
    begin
      c := AParent.Controls[i];
      if c is TTyCustomFormSurface then
        Result := Result + Walk(TWinControl(c))
      else
        Result := Result + c.Name + ' ';
    end;
  end;

begin
  Result := Walk(AForm);
end;

procedure TDissolveSurfaceTest.CountAndFree(ASurface: TTyCustomFormSurface);
begin
  Inc(FDeleted);
  AssertEquals('the Surface is empty when it is deleted', 0, ASurface.ControlCount);
  ASurface.Free;
end;

procedure TDissolveSurfaceTest.SurfaceClicked(Sender: TObject);
begin
end;

{ Red if a moved control lands anywhere else than it was on the Surface (bounds, Align,
  anchors to the Surface, BorderSpacing) -- the layout is run on both forms. }
procedure TDissolveSurfaceTest.TestEveryControlKeepsItsPlace;
var
  a, b: TForm3x;
  problem: string;
begin
  a := NewFixture;
  b := NewFixture;
  try
    Layout(a);
    Layout(b);
    AssertEquals('the two fixtures start alike', Geometry(a), Geometry(b));
    AssertTrue('dissolved', TyDissolveFormSurface(b, nil, problem));
    AssertEquals('no problem', '', problem);
    Layout(b);
    AssertEquals('every control where it was', Geometry(a), Geometry(b));
    AssertTrue('anti-vacuity: the panel fills what the bar and the side leave',
      Pos('Notes 0,32 400x328', Geometry(b)) > 0);
  finally
    a.Free;
    b.Free;
  end;
end;

{ Red if the anchors (right / bottom, to the Surface's edge) or the alignment differ once the
  form changes size: the moved controls must follow the form as they followed the Surface. }
procedure TDissolveSurfaceTest.TestEveryControlKeepsItsPlaceWhenTheFormIsResized;
var
  a, b: TForm3x;
  problem: string;
begin
  a := NewFixture;
  b := NewFixture;
  try
    Layout(a);
    Layout(b);
    AssertTrue('dissolved', TyDissolveFormSurface(b, nil, problem));
    Layout(b);
    a.SetBounds(a.Left, a.Top, 700, 480);
    b.SetBounds(b.Left, b.Top, 700, 480);
    a.Surface.SetBounds(0, 0, a.ClientWidth, a.ClientHeight);
    Layout(a);
    Layout(b);
    AssertEquals('every control where it was, larger', Geometry(a), Geometry(b));
    AssertTrue('anti-vacuity: the OK button followed the bottom-right corner',
      Pos('Ok 476,436 92x32', Geometry(b)) > 0);
  finally
    a.Free;
    b.Free;
  end;
end;

{ Red if Tab visits the moved controls in another order (joining the form appends each one to
  its tab list, in z-order). }
procedure TDissolveSurfaceTest.TestTheTabOrderIsTheSame;
var
  a, b: TForm3x;
  problem: string;
begin
  a := NewFixture;
  b := NewFixture;
  try
    AssertTrue('dissolved', TyDissolveFormSurface(b, nil, problem));
    AssertEquals('Tab visits the same controls in the same order', TabSequence(a), TabSequence(b));
    AssertEquals('anti-vacuity: the fixture''s order is not its creation order',
      'Bar    Ok Name1 Side SideButton Notes Pinned ', TabSequence(b));
  finally
    a.Free;
    b.Free;
  end;
end;

{ Red if the moved controls are stacked in another order. }
procedure TDissolveSurfaceTest.TestTheZOrderIsTheSame;
var
  a, b: TForm3x;
  problem: string;
begin
  a := NewFixture;
  b := NewFixture;
  try
    AssertTrue('dissolved', TyDissolveFormSurface(b, nil, problem));
    AssertEquals('back to front as before', ZSequence(a), ZSequence(b));
    AssertEquals('anti-vacuity', 'Bar Side Caption1 Name1 Ok Notes Pinned ', ZSequence(b));
  finally
    a.Free;
    b.Free;
  end;
end;

{ Red if a control stays on the Surface, the Surface survives, the delete callback is skipped,
  or the form loses its title bar. }
procedure TDissolveSurfaceTest.TestTheControlsAndTheBarBelongToTheFormAndTheSurfaceIsGone;
var
  f: TForm3x;
  problem: string;
  i: Integer;
begin
  f := NewFixture;
  try
    FDeleted := 0;
    AssertTrue('dissolved', TyDissolveFormSurface(f, @CountAndFree, problem));
    AssertEquals('deleted once, through the callback', 1, FDeleted);
    AssertNull('the form''s field let go of it', f.Surface);
    AssertNull('no Surface left', TyFindFormSurface(f));
    for i := 0 to f.ComponentCount - 1 do
      AssertFalse('no Surface among the components', f.Components[i] is TTyCustomFormSurface);
    AssertTrue('the bar is the form''s child', f.Bar.Parent = f);
    AssertTrue('and still its title bar', f.TitleBar = f.Bar);
    AssertTrue('the label is the form''s child', f.Caption1.Parent = f);
    AssertTrue('a nested control keeps its parent', f.SideButton.Parent = f.Side);
  finally
    f.Free;
  end;
end;

{ Red if a form without a Surface is touched or the call reports a problem. }
procedure TDissolveSurfaceTest.TestAFormWithoutASurfaceIsLeftAlone;
var
  f: TTyForm;
  b: TTyButton;
  problem: string;
begin
  f := TTyForm.CreateNew(nil);
  try
    b := TTyButton.Create(f);
    b.Parent := f;
    b.SetBounds(10, 20, 80, 24);
    FDeleted := 0;
    AssertTrue('nothing to do is no failure', TyDissolveFormSurface(f, @CountAndFree, problem));
    AssertEquals('no problem', '', problem);
    AssertEquals('nothing deleted', 0, FDeleted);
    AssertTrue('the button is where it was', (b.Parent = f) and (b.Left = 10) and (b.Top = 20));
    AssertEquals('one control', 1, f.ControlCount);
  finally
    f.Free;
  end;
end;

{ Red if a Surface that does not fill the form is taken away (its controls would move). }
procedure TDissolveSurfaceTest.TestASurfaceThatDoesNotFillTheFormIsRefused;
var
  f: TForm3x;
  problem: string;
begin
  f := NewFixture;
  try
    f.Surface.Align := alNone;
    AssertFalse('refused', TyDissolveFormSurface(f, nil, problem));
    AssertEquals('and says why', rsTySurfaceMoveNotFilling, problem);
    AssertTrue('the Surface stays', TyFindFormSurface(f) = f.Surface);
    AssertTrue('with its controls', f.Ok.Parent = f.Surface);
    f.Surface.Align := alClient;
    f.Surface.BorderSpacing.Left := 4;
    AssertFalse('a border spacing is refused too', TyDissolveFormSurface(f, nil, problem));
  finally
    f.Free;
  end;
end;

{ Red if a control beside the Surface -- aligned and hidden (shown later it shrinks what the
  Surface filled) or plain -- does not stop the move. }
procedure TDissolveSurfaceTest.TestAnAlignedControlBesideTheSurfaceIsRefused;
var
  f: TForm3x;
  problem: string;
  extra: TControl;
  k: Integer;
begin
  for k := 0 to 1 do
  begin
    f := NewFixture;
    try
      if k = 0 then
      begin
        extra := TTyButton.Create(f);
        extra.Align := alBottom;
        extra.Visible := False;
      end
      else
        extra := TTyLabel.Create(f);
      extra.Name := 'Extra';
      extra.Parent := f;
      AssertFalse('refused, case ' + IntToStr(k), TyDissolveFormSurface(f, nil, problem));
      AssertEquals('naming the control', Format(rsTySurfaceMoveSibling, ['Extra']), problem);
      AssertTrue('nothing moved', f.Bar.Parent = f.Surface);
    finally
      f.Free;
    end;
  end;
end;

{ Red if a Surface's own event handler is silently dropped. }
procedure TDissolveSurfaceTest.TestASurfaceWithAnEventHandlerIsRefused;
var
  f: TForm3x;
  problem: string;
begin
  f := NewFixture;
  try
    f.Surface.OnClick := @SurfaceClicked;
    AssertFalse('refused', TyDissolveFormSurface(f, nil, problem));
    AssertEquals('naming the event', Format(rsTySurfaceMoveOwnSetting, ['OnClick']), problem);
    f.Surface.OnClick := nil;
    f.Surface.Font.Size := 20;
    AssertFalse('a font of its own is refused too', TyDissolveFormSurface(f, nil, problem));
    AssertEquals('naming the font', Format(rsTySurfaceMoveOwnSetting, ['Font']), problem);
  finally
    f.Free;
  end;
end;

{ Red while the move, in the designer, warns about each windowless control it puts on the form
  ("a graphic control beside the Surface") or about the Surface it deletes ("and with it every
  control it held"): neither is what happened. The form's warnings are counted, not shown. }
procedure TDissolveSurfaceTest.TestAtDesignTimeTheMoveRaisesNoWarning;
var
  f: TForm3x;
  lbl: TTyLabel;
  problem: string;
begin
  f := NewFixture;
  try
    f.Design;
    AssertTrue('the form is in the designer', csDesigning in f.ComponentState);
    AssertTrue('and so is its label', csDesigning in f.Caption1.ComponentState);
    { anti-vacuity: a label the user puts beside the Surface is warned about }
    lbl := TTyLabel.Create(f);
    lbl.Parent := f;
    AssertEquals('anti-vacuity: the warning is counted', 1, f.Warnings);
    lbl.Free;
    f.Warnings := 0;
    AssertTrue('dissolved', TyDissolveFormSurface(f, nil, problem));
    Application.ProcessMessages;   // a queued "Surface deleted" warning would run here
    AssertEquals('no warning while the controls move out', 0, f.Warnings);
    AssertFalse('the guard is down again', f.MovingSurfaceControls);
    AssertTrue('the label moved', f.Caption1.Parent = f);
  finally
    f.Free;
  end;
end;

{ Red while only Align = alClient is checked: a form's BorderWidth puts the alClient Surface at
  (10,10) and its controls would jump by 10 px; a form's ChildSizing or scroll range does the
  same through the form's own layout. (On GTK/Qt the form's resize gutter does it too, and the
  move is refused there; these tests run the Windows layout.) }
procedure TDissolveSurfaceTest.TestASurfaceAwayFromTheClientOriginIsRefused;
var
  f: TForm3x;
  problem: string;
  k: Integer;
begin
  for k := 0 to 4 do
  begin
    f := NewFixture;
    try
      case k of
        0: f.BorderWidth := 10;
        1: f.ChildSizing.LeftRightSpacing := 8;
        2: f.VertScrollBar.Range := 2000;
      end;
      if k <= 2 then Layout(f);
      { 3, 4: an alClient Surface whose rectangle is not (yet) the client's -- the check reads
        the rectangle, not Align }
      if k = 3 then f.Surface.SetBounds(0, 0, f.ClientWidth, f.ClientHeight - 20);
      if k = 4 then f.Surface.SetBounds(0, 6, f.ClientWidth, f.ClientHeight);
      if k = 0 then
        AssertEquals('anti-vacuity: the Surface sits at the border', 10, f.Surface.Left);
      AssertFalse('refused, case ' + IntToStr(k), TyDissolveFormSurface(f, nil, problem));
      AssertEquals('and says why, case ' + IntToStr(k), rsTySurfaceMoveNotFilling, problem);
      AssertTrue('nothing moved, case ' + IntToStr(k), f.Ok.Parent = f.Surface);
    finally
      f.Free;
    end;
  end;
end;

{ The refusal list of TyFormSurfaceDissolveProblem, one case per entry it names (entries 3 and
  5 also have their own tests above). Red when an entry is dropped from the routine: the move
  would then go ahead and lose, or change, what the case set. The same list is in
  scripts/remove-form-surface.py, whose self-test has a case per entry. }
procedure TDissolveSurfaceTest.TestEveryEntryOfTheListIsRefused;
const
  CCases = 19;
var
  f: TForm3x;
  s: TSurfaceCrack;
  problem, want: string;
  k: Integer;
  other: TTyFormSurface;
begin
  for k := 0 to CCases - 1 do
  begin
    f := NewFixture(k = 18);
    try
      s := TSurfaceCrack(TTyCustomFormSurface(f.Surface));
      want := '';
      case k of
        0: begin TComponentCrack(TComponent(s)).SetAncestor(True); want := rsTySurfaceMoveInherited; end;
        1: begin
             other := TTyFormSurface.Create(f);
             other.Parent := f;
             want := rsTySurfaceMoveSeveral;
           end;
        2: begin s.Align := alNone; want := rsTySurfaceMoveNotFilling; end;
        3: begin s.Visible := False; want := rsTySurfaceMoveHidden; end;
        4: begin s.Enabled := False; want := rsTySurfaceMoveHidden; end;
        5: begin s.Color := clRed; want := Format(rsTySurfaceMoveOwnSetting, ['Color']); end;
        { ParentColor = False alone is no case: the theme itself gives a container a colour at
          run time (KeepColorThemed), and that one is not the user's }
        6: begin s.Constraints.MinWidth := 100; want := rsTySurfaceMoveNotFilling; end;
        7: begin s.ParentFont := False; want := Format(rsTySurfaceMoveOwnSetting, ['Font']); end;
        8: begin s.ParentShowHint := False; want := Format(rsTySurfaceMoveOwnSetting, ['ShowHint']); end;
        9: begin s.ParentBiDiMode := False; want := Format(rsTySurfaceMoveOwnSetting, ['BiDiMode']); end;
        10: begin s.Hint := 'x'; want := Format(rsTySurfaceMoveOwnSetting, ['Hint']); end;
        11: begin s.TabStop := True; want := Format(rsTySurfaceMoveOwnSetting, ['TabStop']); end;
        12: begin s.PopupMenu := TPopupMenu.Create(f); want := Format(rsTySurfaceMoveOwnSetting, ['PopupMenu']); end;
        13: begin s.StyleClass := 'x'; want := Format(rsTySurfaceMoveOwnSetting, ['StyleClass']); end;
        14: begin s.StyleOverride := 'padding: 2px;'; want := Format(rsTySurfaceMoveOwnSetting, ['StyleOverride']); end;
        15: begin s.Cursor := crHandPoint; want := Format(rsTySurfaceMoveOwnSetting, ['Cursor']); end;
        16: begin s.ChildSizing.LeftRightSpacing := 4; want := Format(rsTySurfaceMoveOwnSetting, ['ChildSizing']); end;
        17: begin f.ActiveControl := s; want := Format(rsTySurfaceMoveReferenced, [f.Name + '.ActiveControl']); end;
        18: want := Format(rsTySurfaceMoveReferenced, ['Pinned.AnchorSideLeft']);
      end;
      AssertFalse('refused, case ' + IntToStr(k), TyDissolveFormSurface(f, nil, problem));
      AssertEquals('the reason, case ' + IntToStr(k), want, problem);
      AssertTrue('nothing moved, case ' + IntToStr(k), f.Ok.Parent = s);
    finally
      f.Free;
    end;
  end;
  { anti-vacuity: the plain fixture passes every entry }
  f := NewFixture;
  try
    AssertEquals('the plain fixture is not refused', '', TyFormSurfaceDissolveProblem(f));
  finally
    f.Free;
  end;
end;

{ Red when a move that fails part-way leaves controls on the form, at other bounds, in another
  z-order or tab order, or the Surface gone, or swallows the error. The fourth control of the
  Surface refuses to join the form. }
procedure TDissolveSurfaceTest.TestAMoveThatRaisesPutsEverythingBack;
var
  f: TForm3x;
  r: TRaisingLabel;
  problem, geo, tabs, zs: string;
  raised: Boolean;
  i: Integer;
begin
  f := NewFixture;
  try
    r := TRaisingLabel.Create(f);
    r.Name := 'Stuck';
    r.Parent := f.Surface;
    r.SetBounds(30, 300, 80, 20);
    f.Surface.SetControlIndex(r, 3);
    Layout(f);
    geo := Geometry(f);
    tabs := TabSequence(f);
    zs := ZSequence(f);
    raised := False;
    try
      TyDissolveFormSurface(f, nil, problem);
    except
      on E: EInvalidOperation do raised := True;
    end;
    AssertTrue('the error goes on', raised);
    AssertTrue('the Surface is still there', TyFindFormSurface(f) = f.Surface);
    for i := 0 to f.ControlCount - 1 do
      AssertTrue('only the Surface is on the form: ' + f.Controls[i].Name, f.Controls[i] = f.Surface);
    AssertEquals('every control back in its place', geo, Geometry(f));
    AssertEquals('the same z-order', zs, ZSequence(f));
    AssertEquals('the same tab order', tabs, TabSequence(f));
    AssertFalse('the guard is down', f.MovingSurfaceControls);
    AssertTrue('anti-vacuity: the stuck label sits in the middle', Pos('Caption1 Stuck Name1', zs) > 0);
  finally
    f.Free;
  end;
end;

initialization
  RegisterTest(TDissolveSurfaceTest);
  RegisterTest(TFormSurfaceMigrateTest);
end.
