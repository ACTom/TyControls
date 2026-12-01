program admin;

{$mode objfpc}{$H+}{$codepage utf8}
{$R *.res}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLTranslator, LCLType,
  tyControls.Controller, tyControls.ThemeRegistry, admin_main;

const
  { The modern layer still supplies the base geometry. Link its shared fonts
    and navigation metrics to the values in the example's stylesheet. }
  AdminDensityStyle = ':root {' +
    ' --font-size-base: var(--admin-body-size);' +
    ' --font-size-sm: var(--admin-meta-size);' +
    ' --font-size-title: var(--admin-section-size);' +
    ' --listgroup-header-height: var(--admin-nav-group-height);' +
    ' --listgroup-item-height: var(--admin-nav-item-height);' +
    ' --listgroup-icon-size: var(--admin-nav-icon-size);' +
    ' --listgroup-item-indent: var(--admin-nav-indent);' +
    ' }';

function ExampleDirectory: string;
var
  Directory: string;
  Level: Integer;
begin
  Result := ExtractFilePath(ExpandFileName(ParamStr(0)));
  Directory := Result;
  for Level := 1 to 8 do
  begin
    if DirectoryExists(Directory + 'languages') then Exit(Directory);
    Directory := ExtractFilePath(ExcludeTrailingPathDelimiter(Directory));
    if Directory = '' then Break;
  end;
end;

procedure InitializeLanguage;
var
  AppDirectory, CatalogDirectory, Language: string;
begin
  AppDirectory := ExampleDirectory;
  CatalogDirectory := AppDirectory + 'languages' + PathDelim;
  Language := SetDefaultLang('', CatalogDirectory, 'admin');
  if Language = '' then Exit;
  if TranslateUnitResourceStringsEx(Language, CatalogDirectory,
    'tycontrols', 'tyControls.StrConsts') = '' then
    TranslateUnitResourceStringsEx(Language,
      ExpandFileName(AppDirectory + '../../../languages') + PathDelim,
      'tycontrols.strconsts', 'tyControls.StrConsts');
end;

procedure LoadTheme;
var
  Resource: TResourceStream;
  Style: string;
begin
  Resource := TResourceStream.Create(HInstance, 'TYCSS', RT_RCDATA);
  try
    SetString(Style, PChar(Resource.Memory), Resource.Size);
    TyRegisterThemeCss('admin', Style);
    TyDefaultController.ThemeName := 'admin';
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
  TyDefaultController.StyleOverride := AdminDensityStyle;
  Application.CreateForm(TAdminMainForm, AdminMainForm);
  Application.Title := AdminMainForm.Caption;
  Application.Run;
end.
