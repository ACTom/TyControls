program recipes;

{$mode objfpc}{$H+}{$codepage utf8}
{$R *.res}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLTranslator, LCLType,
  tyControls.Controller, tyControls.ThemeRegistry, recipes_window;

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
  Language := SetDefaultLang('', CatalogDirectory, 'recipes');
  if Language = '' then Exit;
  if TranslateUnitResourceStringsEx(Language, CatalogDirectory, 'tycontrols',
    'tyControls.StrConsts') = '' then
    TranslateUnitResourceStringsEx('',
      ExpandFileName(AppDirectory + '../../../languages') + PathDelim,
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
    TyRegisterThemeCss('recipes', Style);
    TyDefaultController.ThemeName := 'recipes';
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
  Application.CreateForm(TRecipesForm, RecipesForm);
  Application.Title := RecipesForm.Caption;
  Application.Run;
end.
