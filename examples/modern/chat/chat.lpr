program chat;

{$mode objfpc}{$H+}{$codepage utf8}
{$R *.res}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLTranslator, LCLType,
  tyControls.Controller, tyControls.ThemeRegistry, chat_main;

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
  Language := SetDefaultLang('', CatalogDirectory, 'chat');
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
    TyRegisterThemeCss('chat', Style);
    TyDefaultController.ThemeName := 'chat';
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
  TyDefaultController.Mode := 'dark';
  LoadTheme;
  Application.CreateForm(TChatForm, ChatForm);
  Application.Title := ChatForm.Caption;
  Application.Run;
end.
