program music;

{$mode objfpc}{$H+}{$codepage utf8}
{$R *.res}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces, Forms, Classes, SysUtils, LCLTranslator, LCLType,
  tyControls.Controller, tyControls.ThemeRegistry, music_library, music_window;

procedure InitializeLanguage;
var
  Directory, Catalog, Language: string;
begin
  Directory := MusicDirectory;
  Catalog := Directory + 'languages' + PathDelim;
  Language := SetDefaultLang('', Catalog, 'music');
  if Language = '' then Exit;
  if TranslateUnitResourceStringsEx(Language, Catalog,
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
    TyRegisterThemeCss('music', Style);
    TyDefaultController.ThemeName := 'music';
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
  Application.CreateForm(TMusicForm, MusicForm);
  Application.Title := MusicForm.Caption;
  Application.Run;
end.
