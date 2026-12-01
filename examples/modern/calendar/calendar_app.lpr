program CalendarApp;

{$mode objfpc}{$H+}{$codepage utf8}
{$R *.res}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLTranslator, LCLType, Translations,
  tyControls.Controller, tyControls.ThemeRegistry, tyControls.StrConsts, calendar_window;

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
  AppDirectory, CatalogDirectory, Language, LibraryCatalog: string;
begin
  TyDateTimeNameSource := dnTranslation;
  AppDirectory := ExampleDirectory;
  CatalogDirectory := AppDirectory + 'languages' + PathDelim;
  Language := SetDefaultLang('', CatalogDirectory, 'calendar');
  if Language = '' then Exit;
  if SameText(Language, 'zh') then Language := 'zh_CN';
  if TranslateUnitResourceStringsEx(Language, CatalogDirectory,
    'tycontrols', 'tyControls.StrConsts') = '' then
  begin
    LibraryCatalog := ExpandFileName(AppDirectory + '../../../languages') + PathDelim +
      'tycontrols.strconsts.' + Language + '.po';
    if FileExists(LibraryCatalog) then
      TranslateUnitResourceStrings('tyControls.StrConsts', LibraryCatalog);
  end;
end;

procedure LoadTheme;
var
  Resource: TResourceStream;
  Style: string;
begin
  Resource := TResourceStream.Create(HInstance, 'TYCSS', RT_RCDATA);
  try
    SetString(Style, PChar(Resource.Memory), Resource.Size);
    TyRegisterThemeCss('calendar', Style);
    TyDefaultController.ThemeName := 'calendar';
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
  Application.CreateForm(TCalendarForm, CalendarForm);
  Application.Title := CalendarForm.Caption;
  Application.Run;
end.
