unit chat_settings;

{$mode objfpc}{$H+}{$codepage utf8}

interface

uses
  tyControls.Button, tyControls.ComboBox, tyControls.Form, tyControls.Panel,
  tyControls.ToggleSwitch, tyControls.TyLabel,
  tyControls.Controller;

type
  TChatSettingsForm = class(TTyForm)
    PreviewTheme: TTyStyleController;
    SettingsTitleBar: TTyTitleBar;
    SettingsBody, Divider: TTyPanel;
    AppearanceLabel, SendOnEnterLabel, ShortcutHelp: TTyLabel;
    AppearanceCombo: TTyComboBox;
    SendOnEnter: TTyToggleSwitch;
    DoneButton: TTyButton;
    procedure FormCreate(Sender: TObject);
  public
    procedure AfterConstruction; override;
  end;

var
  ChatSettingsDialog: TChatSettingsForm;

implementation

uses
  modern_design_theme;

{$R *.lfm}

resourcestring
  rsLight = 'Light';
  rsDark = 'Dark';
  rsSystem = 'Follow system';

procedure TChatSettingsForm.FormCreate(Sender: TObject);
begin
  { The Lazarus form translator does not translate raw TStrings entries. }
  AppearanceCombo.Items.BeginUpdate;
  try
    AppearanceCombo.Items.Clear;
    AppearanceCombo.Items.Add(rsLight);
    AppearanceCombo.Items.Add(rsDark);
    AppearanceCombo.Items.Add(rsSystem);
  finally
    AppearanceCombo.Items.EndUpdate;
  end;
end;

procedure TChatSettingsForm.AfterConstruction;
begin
  UseRuntimeTheme(Self, PreviewTheme);
  inherited AfterConstruction;
end;

end.
