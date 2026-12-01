program mail;

{$mode objfpc}{$H+}{$codepage utf8}
{$R *.res}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLTranslator, LCLType,
  tyControls.Controller, tyControls.ThemeRegistry, mail_window;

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
  Language := SetDefaultLang('', CatalogDirectory, 'mail');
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
    TyRegisterThemeCss('mail', Style);
    TyDefaultController.ThemeName := 'mail';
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
  // Keep the modern layout with a desktop email text scale.
  TyDefaultController.StyleOverride := ':root { --font-size-base: 10px; --scrollbar-size: 10px; }';
  Application.CreateForm(TMailWindow, MailWindow);
  Application.Title := MailWindow.Caption;
  Application.Run;
end.
