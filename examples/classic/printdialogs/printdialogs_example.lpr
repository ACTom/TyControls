program printdialogs_example;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, SysUtils, LCLTranslator, umain;

{$R *.res}

function CatalogDir(const AName: string): string;
var
  dir, candidate: string;
begin
  dir := ExtractFilePath(ExpandFileName(ParamStr(0)));
  repeat
    candidate := dir + 'languages' + PathDelim;
    if FileExists(candidate + AName + '.zh_CN.po') then Exit(candidate);
    candidate := ExtractFilePath(ExcludeTrailingPathDelimiter(dir));
    if candidate = dir then Break;
    dir := candidate;
  until dir = '';
  Result := 'languages' + PathDelim;
end;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  SetDefaultLang('', CatalogDir('printdialogs_example'));
  // Passing .po preserves the full dotted catalog basename.
  TranslateUnitResourceStringsEx('', CatalogDir('tycontrols.strconsts'), 'tycontrols.strconsts.po',
    'tyControls.StrConsts');
  TranslateUnitResourceStringsEx('', CatalogDir('tycontrols.print.strconsts'), 'tycontrols.print.strconsts.po',
    'tyControls.Print.StrConsts');
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
