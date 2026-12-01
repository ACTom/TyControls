program files;

{$mode objfpc}{$H+}{$codepage utf8}
{$R *.res}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLTranslator, LCLType,
  tyControls.Controller, tyControls.ThemeRegistry, files_window;

procedure InitializeLanguage;
var
  Directory, CatalogDirectory: string;
begin
  Directory := FilesExampleDirectory;
  CatalogDirectory := Directory + 'languages' + PathDelim;
  SetDefaultLang('', CatalogDirectory, 'files');
  if TranslateUnitResourceStringsEx('', CatalogDirectory,
    'tycontrols', 'tyControls.StrConsts') = '' then
    TranslateUnitResourceStringsEx('',
      ExpandFileName(Directory + '../../../languages') + PathDelim,
      'tycontrols.strconsts.po', 'tyControls.StrConsts');
end;

procedure LoadTheme;
var
  Resource: TResourceStream;
  Style: string;
begin
  Resource := TResourceStream.Create(HInstance, 'TYCSS', RT_RCDATA);
  try
    SetString(Style, PChar(Resource.Memory), Resource.Size);
    TyRegisterThemeCss('files', Style);
    TyDefaultController.ThemeName := 'files';
  finally
    Resource.Free;
  end;
end;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  {$PUSH}{$WARN 5044 OFF}
  Application.MainFormOnTaskBar := True;
  {$POP}
  Application.Initialize;
  InitializeLanguage;
  TyDefaultController.Density := tdModern;
  TyDefaultController.Mode := 'light';
  LoadTheme;
  Application.CreateForm(TFilesForm, FilesForm);
  Application.Title := FilesForm.Caption;
  Application.Run;
end.
