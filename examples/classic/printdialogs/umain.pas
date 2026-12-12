unit umain;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Printers, OSPrinters,
  tyControls.Controller, tyControls.Form, tyControls.BuiltinThemes,
  tyControls.ComboBox, tyControls.ToggleSwitch, tyControls.TyLabel,
  tyControls.Button, tyControls.GroupBox, tyControls.Print.Dialogs;

type
  TMainForm = class(TTyForm)
    FormBar: TTyTitleBar;
    DarkSwitch: TTyToggleSwitch;
    ThemeBox: TTyComboBox;
    Intro: TTyLabel;
    PrintGroup: TTyGroupBox;
    PrintHint: TTyLabel;
    PrintButton: TTyButton;
    PrinterGroup: TTyGroupBox;
    PrinterHint: TTyLabel;
    PrinterButton: TTyButton;
    PageGroup: TTyGroupBox;
    PageHint: TTyLabel;
    PageButton: TTyButton;
    StatusLabel: TTyLabel;
    PrintDialog: TTyPrintDialog;
    PrinterSetup: TTyPrinterSetupDialog;
    PageSetup: TTyPageSetupDialog;
    procedure FormCreate(Sender: TObject);
    procedure ThemeBoxChange(Sender: TObject);
    procedure DarkSwitchChange(Sender: TObject);
    procedure PrintClick(Sender: TObject);
    procedure PrinterSetupClick(Sender: TObject);
    procedure PageSetupClick(Sender: TObject);
  private
    procedure PreviewWithoutPrinter(AForm: TCustomForm);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

resourcestring
  rsNoPrinter = 'No printer is installed. The dialog was opened as a preview.';
  rsCopies = 'Settings accepted for %d copies.';
  rsPrinterAccepted = 'Printer settings accepted.';
  rsMargins = 'Accepted margins (left, top, right, bottom): %d, %d, %d, %d.';
  rsCancelled = 'The dialog was cancelled.';

procedure TMainForm.FormCreate(Sender: TObject);
var
  theme: string;
begin
  TyRegisterBuiltinThemes;
  for theme in TyBuiltinThemeNames do ThemeBox.Items.Add(theme);
  ThemeBox.ItemIndex := ThemeBox.Items.IndexOf('default');
  ThemeBoxChange(ThemeBox);
  DarkSwitchChange(DarkSwitch);
end;

procedure TMainForm.ThemeBoxChange(Sender: TObject);
begin
  if ThemeBox.ItemIndex < 0 then Exit;
  TyDefaultController.ThemeName := ThemeBox.Items[ThemeBox.ItemIndex];
  ApplyChromeTheme(TyDefaultController);
end;

procedure TMainForm.DarkSwitchChange(Sender: TObject);
begin
  if DarkSwitch.Checked then TyDefaultController.Mode := 'dark'
  else TyDefaultController.Mode := 'light';
  ApplyChromeTheme(TyDefaultController);
end;

procedure TMainForm.PreviewWithoutPrinter(AForm: TCustomForm);
begin
  try
    AForm.ShowModal;
  finally
    AForm.Free;
  end;
  StatusLabel.Caption := rsNoPrinter;
end;

procedure TMainForm.PrintClick(Sender: TObject);
begin
  if TyPrinterCount(Printers.Printer) = 0 then
    PreviewWithoutPrinter(PrintDialog.BuildForm)
  else if PrintDialog.Execute then
    StatusLabel.Caption := Format(rsCopies, [PrintDialog.Copies])
  else
    StatusLabel.Caption := rsCancelled;
end;

procedure TMainForm.PrinterSetupClick(Sender: TObject);
begin
  if TyPrinterCount(Printers.Printer) = 0 then
    PreviewWithoutPrinter(PrinterSetup.BuildForm)
  else if PrinterSetup.Execute then
    StatusLabel.Caption := rsPrinterAccepted
  else
    StatusLabel.Caption := rsCancelled;
end;

procedure TMainForm.PageSetupClick(Sender: TObject);
begin
  if TyPrinterCount(Printers.Printer) = 0 then
    PreviewWithoutPrinter(PageSetup.BuildForm)
  else if PageSetup.Execute then
    StatusLabel.Caption := Format(rsMargins, [PageSetup.MarginLeft, PageSetup.MarginTop,
      PageSetup.MarginRight, PageSetup.MarginBottom])
  else
    StatusLabel.Caption := rsCancelled;
end;

end.
