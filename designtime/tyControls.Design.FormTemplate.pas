unit tyControls.Design.FormTemplate;
{$mode objfpc}{$H+}
{ The text of the File > New "TyControls Form" and "TyControls Main Form" templates: the
  published fields of the generated class and its .lfm. Kept apart from
  tyControls.Design.NewItems, which needs the IDE's units, so that the tests can stream what
  the template writes (tests/test.formsurface.migrate.pas). }
interface

{ The published fields of the generated form class, one per line, indented for the class. }
function TyFormTemplateFields(AWithController: Boolean): string;
{ The .lfm of the generated form; the form class is T<AResourceName>. }
function TyFormTemplateLfm(const AResourceName: string; AWithController: Boolean): string;

implementation

function TyFormTemplateFields(AWithController: Boolean): string;
const
  LE = LineEnding;
begin
  Result := '    TyTitleBar1: TTyTitleBar;' + LE;
  if AWithController then
    Result := Result + '    TyStyleController1: TTyStyleController;' + LE;
end;

function TyFormTemplateLfm(const AResourceName: string; AWithController: Boolean): string;
const
  LE = LineEnding;
var
  s: string;
begin
  s :=
     'object ' + AResourceName + ': T' + AResourceName + LE
    + '  Left = 300' + LE
    + '  Height = 320' + LE
    + '  Top = 200' + LE
    + '  Width = 480' + LE
    + '  Caption = ''' + AResourceName + '''' + LE;
  if AWithController then
    s := s + '  Controller = TyStyleController1' + LE;
  { The title bar is the form's own child, aligned to the top; the controls the user drops go on
    the form beside it. No Surface: TTyFormSurface is deprecated (#302). }
  s := s
    + '  TitleBar = TyTitleBar1' + LE
    + '  object TyTitleBar1: TTyTitleBar' + LE
    + '    Left = 0' + LE
    + '    Height = 32' + LE
    + '    Top = 0' + LE
    + '    Width = 480' + LE
    + '    Align = alTop' + LE;
  { No Caption for the bar: without one it shows the form's (ParentCaption, #485), here and
    when the form's Caption is set later. A Caption of its own would switch that off. }
  if AWithController then
    s := s + '    Controller = TyStyleController1' + LE;
  s := s
    + '  end' + LE;
  // The style controller is non-visual and sits on the form like any component.
  if AWithController then
    s := s
      + '  object TyStyleController1: TTyStyleController' + LE
      + '    Left = 64' + LE
      + '    Top = 48' + LE
      + '  end' + LE;
  Result := s + 'end' + LE;
end;

end.
