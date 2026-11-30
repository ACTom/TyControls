unit test.formsurface.migrate;
{$mode objfpc}{$H+}
{ Moving off TTyFormSurface (#302): the class is deprecated and stays loadable through 4.x,
  the IDE's form template writes none, and the library itself names the final class only
  where it must (registration), with the deprecation warning switched off there.

  This unit names the final class on purpose (a form written for 3.x declares it), so the
  warning is off below. (Set after the last uses clause: compiling a used unit there resets it.) }
interface
uses
  Classes, SysUtils, StrUtils, Controls, Forms, fpcunit, testregistry, FileUtil,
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
  end;

implementation

uses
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

{ Every place in source/, designtime/ and tools/painter-regress that names TTyFormSurface sits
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
  dirs := ['source', 'designtime', 'tools' + PathDelim + 'painter-regress'];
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

initialization
  RegisterTest(TFormSurfaceMigrateTest);
end.
