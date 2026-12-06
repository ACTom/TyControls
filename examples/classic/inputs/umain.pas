unit umain;

{ Phase-4 rich-input & picker demo. Grows as each control lands; showcases the rich edits
  (numeric / currency / mask / URL / combo-edit / track), the colour & font pickers (the colour
  card, and two colour tool buttons that drop it -- set up entirely in the .lfm), the
  grouped and rich list/combo boxes, the value-list editor and the calculator edits. The
  window, every control and the live theme switcher are designed in umain.lfm (a TTyForm +
  TTyTitleBar); the code here is theme setup, runtime item/value population and event handlers. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, Graphics, BGRABitmap,
  tyControls.Controller, tyControls.Form, tyControls.BuiltinThemes,
  tyControls.IconFont, tyControls.ImageCollection, tyControls.ColorMath,
  tyControls.NumericEdit, tyControls.CurrencyEdit, tyControls.MaskEdit,
  tyControls.URLEdit, tyControls.ComboEdit, tyControls.TrackEdit,
  tyControls.ColorBox, tyControls.ColorListBox, tyControls.FontComboBox,
  tyControls.FontListBox, tyControls.FontSizeComboBox, tyControls.CheckListBox,
  tyControls.ColorComboBox, tyControls.MRUComboBox, tyControls.ComboBoxEx,
  tyControls.OfficeListBox, tyControls.OfficeComboBox, tyControls.ColorGrid,
  tyControls.LColorPicker, tyControls.HSColorPicker, tyControls.CheckComboBox,
  tyControls.AdvancedListBox, tyControls.AdvancedComboBox, tyControls.ValueListEditor,
  tyControls.CalcEdit, tyControls.CalcCurrencyEdit, tyControls.TyLabel,
  tyControls.ComboBox, tyControls.CheckBox, tyControls.Shape, tyControls.Popup,
  tyControls.ToggleSwitch, tyControls.Dialogs.SelectPath, tyControls.Dialogs.About, tyControls.Types,
  tyControls.Icons.Lucide, tyControls.ToolBar, tyControls.ColorPalette, tyControls.ColorToolButton,
  tyControls.EditButton, tyControls.Dialogs.Color, tyControls.FileNameEdit,
  tyControls.DirectoryEdit;

type
  TMainForm = class(TTyForm)
    Bar: TTyTitleBar;
    DarkSwitch: TTyToggleSwitch;
    ThemeCombo: TTyComboBox;
    L1: TTyLabel;
    L2: TTyLabel;
    L3: TTyLabel;
    L4: TTyLabel;
    L5: TTyLabel;
    L6: TTyLabel;
    L7: TTyLabel;
    L8: TTyLabel;
    L9: TTyLabel;
    L10: TTyLabel;
    L11: TTyLabel;
    L12: TTyLabel;
    L13: TTyLabel;
    L14: TTyLabel;
    L15: TTyLabel;
    L16: TTyLabel;
    L17: TTyLabel;
    L18: TTyLabel;
    L19: TTyLabel;
    L20: TTyLabel;
    L21: TTyLabel;
    L22: TTyLabel;
    L23: TTyLabel;
    L24: TTyLabel;
    L25: TTyLabel;
    L26: TTyLabel;
    L27: TTyLabel;
    L28: TTyLabel;
    L29: TTyLabel;
    LHint: TTyLabel;
    FQty: TTyNumericEdit;
    FPrice: TTyNumericEdit;
    FRanged: TTyNumericEdit;
    FMoney: TTyCurrencyEdit;
    FDate: TTyMaskEdit;
    FUrl: TTyURLEdit;
    FCombo: TTyComboEdit;
    FTrack: TTyTrackEdit;
    FColor: TTyColorBox;
    FFont: TTyFontComboBox;
    FSize: TTyFontSizeComboBox;
    FColorList: TTyColorListBox;
    FFontList: TTyFontListBox;
    FCheckList: TTyCheckListBox;
    FColorCombo: TTyColorComboBox;
    FCheckCombo: TTyCheckComboBox;
    FMRU: TTyMRUComboBox;
    FComboEx: TTyComboBoxEx;
    FOfficeCombo: TTyOfficeComboBox;
    FOfficeList: TTyOfficeListBox;
    FColorGrid: TTyColorGrid;
    FLColor: TTyLColorPicker;
    FHS: TTyHSColorPicker;
    FAdvList: TTyAdvancedListBox;
    FAdvCombo: TTyAdvancedComboBox;
    FVLE: TTyValueListEditor;
    FCalcEdit: TTyCalcEdit;
    FCalcCurr: TTyCalcCurrencyEdit;
    L32: TTyLabel;
    FPick: TTyEditButton;
    L33: TTyLabel;
    FFileName: TTyFileNameEdit;
    L34: TTyLabel;
    FDirectory: TTyDirectoryEdit;
    FEcho: TTyLabel;
    PickPreview: TTyShape;        // swatch that echoes the last colour pick
    LblPick: TTyLabel;
    LblFontPreview: TTyLabel;     // drawn with the picked family + size
    LblFontEcho: TTyLabel;
    LblChecks: TTyLabel;
    ChkSheetLock: TTyCheckBox;    // drives FVLE.ReadOnly (whole-sheet lock)
    L30: TTyLabel;
    FPalette: TTyColorPalette;    // the colour card on its own
    L31: TTyLabel;
    ToolsColor: TTyToolBar;
    BtnFontColor: TTyColorToolButton;   // the card in a tool button: Automatic, as a text colour
    BtnFill: TTyColorToolButton;        // No Color instead of Automatic, as a fill
    LblColorEcho: TTyLabel;
    LucideFont: TTyLucideIconFont;
    procedure FormCreate(Sender: TObject);
    procedure ThemeComboChange(Sender: TObject);
    procedure DarkSwitchChange(Sender: TObject);
    procedure RangedChange(Sender: TObject);
    procedure ComboDrop(Sender: TObject);
    procedure PickButtonClick(Sender: TObject);
    procedure FileNameChange(Sender: TObject);
    procedure DirectoryChange(Sender: TObject);
    procedure LumChange(Sender: TObject);
    procedure VleChange(Sender: TObject; ARow: TTyValueRow);
    procedure VleEditDialog(Sender: TObject; ARow: TTyValueRow);
    procedure ShowPick(Sender: TObject);
    procedure FontPickChange(Sender: TObject);
    procedure ChecksChanged(Sender: TObject);
    procedure SheetLockChange(Sender: TObject);
    procedure PaletteColorPicked(Sender: TObject; AColor: TColor);
    procedure ColorApplied(Sender: TObject; AColor: TColor);
  private
    { The popup FCombo (TTyComboEdit) drops. The control itself only FIRES OnDropDown —
      the HOST owns the window and writes the picked value back into the field. }
    FDropPopup: TTyDropdownPopup;
    FDropGrid: TTyColorGrid;      // its content; owned by the form, only parented by the popup
    procedure DropGridPick(Sender: TObject);
  public
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

resourcestring
  { Runtime-built list items, value-sheet keys and status texts. CSS snippets,
    enum literals (taCenter, False), colour/font names, paths and licence data
    are machine-read values and stay literals. }
  rsChkBold      = 'Bold';
  rsChkItalic    = 'Italic';
  rsChkUnderline = 'Underline';
  rsChkStrikeout = 'Strikeout';
  rsChkStrikethrough = 'Strikethrough';
  rsChkWordWrap  = 'Word wrap';
  rsChkLineNums  = 'Line numbers';
  rsMru1 = 'First search';
  rsMru2 = 'Second search';
  rsMru3 = 'Most recent (on top)';
  rsSave  = 'Save';
  rsOpen  = 'Open';
  rsPrint = 'Print';
  rsHdrFruit      = 'Fruit';
  rsItemApple     = 'Apple';
  rsItemMango     = 'Mango';
  rsHdrVegetables = 'Vegetables';
  rsItemCarrot    = 'Carrot';
  rsHdrInbox    = 'Inbox';
  rsItemMinutes = 'Meeting minutes';
  rsItemWeekly  = 'Weekly report';
  rsHdrSent     = 'Sent';
  rsItemQuote   = 'Quote for the customer';
  rsItemReceipt = 'Receipt confirmation';
  rsAdvSaveDraft    = 'Save draft';
  rsAdvSaveSub      = 'Not synced · 2 minutes ago';
  rsAdvOpenProject  = 'Open project';
  rsAdvPrintReport  = 'Print report';
  rsAdvPrintSub     = 'Default printer';
  rsAdvNoIcon       = 'Item with no icon';
  rsAdvNoIconSub    = 'Subtitle may be left blank';
  rsAdvWriteDisk    = 'Write to disk';
  rsAdvChooseFile   = 'Choose file';
  rsAdvSendPrinter  = 'Send to printer';
  rsVleWidth    = 'Width';
  rsVleOpacity  = 'Opacity';
  rsVleTitle    = 'Title';
  rsVleTitleVal = 'Rich Inputs example';
  rsVleAlign    = 'Align';
  rsVleFgColour = 'Foreground colour';
  rsVleFont     = 'Font';
  rsVleDataPath = 'Data path';
  rsVleLicence  = 'Licence key';
  rsVleHidden   = '(hidden)';
  rsVleAbout    = 'About';
  rsVleTheme    = 'Theme';
  rsVleThemeRO  = 'Theme (read-only)';
  rsVleName     = 'Name';
  rsVleSize     = 'Size';
  rsVleColor    = 'Color';
  rsVleStyle    = 'Style';
  rsVleRegular  = 'Regular';
  rsVleBold      = 'Bold';
  rsVleItalic    = 'Italic';
  rsVleUnderline = 'Underline';
  rsVleStrikeOut = 'StrikeOut';
  rsClampedFmt = 'Clamped value = %.2f  (clamped to 0..100 on blur)';
  rsChangedFmt = 'Changed "%s" = %s';
  rsAboutTitle = 'TyControls Rich Inputs example';
  rsAboutDesc  = 'ValueListEditor host-side custom row-handling demo';
  rsChoosePath = 'Choose data path';
  rsPickedNone = 'Picked: (none)';
  rsPickedFmt  = 'Picked: %s = %s';
  rsCardPickedFmt = 'Picked in the card: %s';
  rsAppliedFmt    = 'Applied by %s: %s';

procedure TMainForm.FormCreate(Sender: TObject);
var
  names: TStringArray;
  i: Integer;
  Icf: TTyIconFont;
  Coll: TTyImageCollection;
  Imgs: TTyVirtualImageList;
  VR, VS: TTyValueRow;

  { Rasterise one system-symbol glyph into the collection + register it in the image list.
    (No .ttf shipped, so this uses a Unicode symbol via the system font — same placeholder
    convention as the buttons example; on a real machine point IconFont at an icon .ttf.) }
  procedure AddGlyph(const AName: string; ACodepoint: Cardinal; AColor: TColor);
  var B: TBGRABitmap;
  begin
    Icf.MapGlyph(AName, ACodepoint);
    B := Icf.RenderGlyph(AName, 32, TyColorFromLCL(AColor, 255));
    try
      Coll.AddBitmap(AName, B);   // takes a copy — free ours
    finally
      B.Free;
    end;
    Imgs.Names.Add(AName);
  end;

begin
  // Built-in themes are compiled in, so the switcher works without locating a themes/ folder.
  TyRegisterBuiltinThemes;
  names := TyBuiltinThemeNames;
  for i := 0 to High(names) do
    ThemeCombo.Items.Add(names[i]);
  ThemeCombo.ItemIndex := ThemeCombo.Items.IndexOf('default');
  TyDefaultController.ThemeName := 'default';
  ApplyChromeTheme(TyDefaultController);   // theme the window chrome + background

  // ---- Runtime setup that can't be a .lfm property ----

  // Value is a public (not published) property on the numeric edits → set it here.
  FQty.Value := 1250;
  FPrice.Value := 1234567.5;
  FRanged.Value := 42;
  FRanged.OnChange := @RangedChange;   // wire AFTER Value so the initial set doesn't fire it
  FMoney.Value := 1234.5;
  FTrack.Value := 128;
  FSize.FontSize := 14;   // FontSize is a public (not published) property → set it here.

  // Check list (CheckListBox: click the box / Space to toggle; checked state stored in Objects)
  FCheckList.Items.Add(rsChkBold);
  FCheckList.Items.Add(rsChkItalic);
  FCheckList.Items.Add(rsChkUnderline);
  FCheckList.Items.Add(rsChkStrikeout);
  FCheckList.Items.Add(rsChkWordWrap);
  FCheckList.Items.Add(rsChkLineNums);
  FCheckList.Checked[0] := True;
  FCheckList.Checked[2] := True;

  // Check dropdown (CheckComboBox: multi-select, popup stays open, field shows a summary of the checks)
  FCheckCombo.Items.Add(rsChkBold);
  FCheckCombo.Items.Add(rsChkItalic);
  FCheckCombo.Items.Add(rsChkUnderline);
  FCheckCombo.Items.Add(rsChkStrikethrough);
  FCheckCombo.Checked[0] := True;
  FCheckCombo.Checked[2] := True;

  // Most-recently-used combo (MRUComboBox: editable; selecting/typing auto-dedupes and moves to top)
  FMRU.AddToHistory(rsMru1);
  FMRU.AddToHistory(rsMru2);
  FMRU.AddToHistory(rsMru3);

  // Combo with icons (ComboBoxEx: every item carries an icon). Icon source = 3 symbols rendered from the icon font → image collection → virtual image list.
  Icf := TTyIconFont.Create(Self);
  Icf.FontFamily := 'Segoe UI Symbol';   // system symbol font (without it RenderGlyph returns a transparent bitmap = no icon)
  Coll := TTyImageCollection.Create(Self);
  Imgs := TTyVirtualImageList.Create(Self);
  Imgs.Collection := Coll;
  AddGlyph('save',  $2B07, clNavy);    // ⬇ save
  AddGlyph('open',  $25B6, clGreen);   // ▶ open
  AddGlyph('print', $2699, clMaroon);  // ⚙ print

  FComboEx.Images := Imgs;
  FComboEx.AddItem(rsSave, 0);
  FComboEx.AddItem(rsOpen, 1);
  FComboEx.AddItem(rsPrint, 2);
  FComboEx.ItemIndex := 0;

  // Grouped combo (OfficeComboBox: dropdown split into sections by group, header rows not selectable)
  FOfficeCombo.AddHeader(rsHdrFruit);
  FOfficeCombo.AddItem(rsItemApple);
  FOfficeCombo.AddItem(rsItemMango);
  FOfficeCombo.AddHeader(rsHdrVegetables);
  FOfficeCombo.AddItem(rsItemCarrot);
  FOfficeCombo.ItemIndex := 1;

  // Grouped list (OfficeListBox: header rows bold and not selectable)
  FOfficeList.AddHeader(rsHdrInbox);
  FOfficeList.AddItem(rsItemMinutes);
  FOfficeList.AddItem(rsItemWeekly);
  FOfficeList.AddHeader(rsHdrSent);
  FOfficeList.AddItem(rsItemQuote);
  FOfficeList.AddItem(rsItemReceipt);

  // Luminance bar drives the HS square's brightness (classic HSL linkage); wire after all controls exist.
  FLColor.OnChange := @LumChange;

  // Rich-row list (AdvancedListBox: each row has icon + bold title + dimmed subtitle; reuses the Imgs above)
  FAdvList.Images := Imgs;
  FAdvList.AddItem(rsAdvSaveDraft, rsAdvSaveSub, 0);
  FAdvList.AddItem(rsAdvOpenProject, 'D:\work\ty-controls', 1);
  FAdvList.AddItem(rsAdvPrintReport, rsAdvPrintSub, 2);
  FAdvList.AddItem(rsAdvNoIcon, rsAdvNoIconSub, -1);

  // Rich-row combo (AdvancedComboBox: two-line rich items in the dropdown, field shows icon + title)
  FAdvCombo.Images := Imgs;
  FAdvCombo.AddItem(rsSave, rsAdvWriteDisk, 0);
  FAdvCombo.AddItem(rsOpen, rsAdvChooseFile, 1);
  FAdvCombo.AddItem(rsPrint, rsAdvSendPrinter, 2);
  FAdvCombo.ItemIndex := 0;

  // Name/value editor (ValueListEditor: property sheet, inline editing in the value column)
  FVLE.Images := Imgs;                             // row images come from the same virtual image list
  VR := FVLE.AddRow(rsVleWidth, '1280');
  VR.EditorKind := vekInteger;
  VR.Bold := True;                                 // per-row value styling: bold + colour
  VR.TextColor := clNavy;
  FVLE.AddRow(rsVleOpacity, '0.85').EditorKind := vekFloat;   // float: digits, one '.', a leading '-'
  FVLE.AddRow(rsVleTitle, rsVleTitleVal);         // plain text
  VR := FVLE.AddRow(rsVleAlign, 'taCenter');           // enum → dropdown
  VR.EditorKind := vekEnum;
  VR.EnumValues := 'taLeftJustify'#10'taCenter'#10'taRightJustify';
  FVLE.AddRow(rsVleFgColour, 'clNavy').EditorKind := vekColor;    // color → swatch dropdown (last "More…" row opens the dialog)
  FVLE.AddRow(rsVleFont, 'Segoe UI, 9').EditorKind := vekFont;  // leaf font → text + "…" opens the font dialog
  VR := FVLE.AddRow(rsVleDataPath, 'D:\data');         // text + "…" → the library's own path dialog (OnEditRow)
  VR.EditorKind := vekDialog;
  VR.ImageIndex := 1;                              // a row image (index into FVLE.Images)
  FVLE.AddRow(rsVleLicence, 'ABCD-1234-EFGH').DisplayValue := rsVleHidden;   // DisplayValue masks the real Value
  VR := FVLE.AddRow(rsVleAbout, 'TyControls ' + TyVersion);   // user-side custom: "…" opens a read-only About dialog, no write-back
  VR.EditorKind := vekDialog;
  VR := FVLE.AddRow(rsVleTheme, 'light.tycss');        // read-only + display-name override (i18n)
  VR.DisplayKey := rsVleThemeRO;
  VR.ReadOnly := True;
  VR := FVLE.AddRow(rsVleFont, 'Segoe UI, 9');        // expandable multi-level + vekFont: "…" opens the font dialog and writes back the child properties
  VR.EditorKind := vekFont;
  VR.AddChild(rsVleName, 'Segoe UI');
  VR.AddChild(rsVleSize, '9').EditorKind := vekInteger;
  VR.AddChild(rsVleColor, 'clWindowText').EditorKind := vekColor;
  VS := VR.AddChild(rsVleStyle, rsVleRegular);           // second-level child (unlimited nesting: Font→Style→Bold)
  VS.AddChild(rsVleBold, 'False').EditorKind := vekBoolean;
  VS.AddChild(rsVleItalic, 'False').EditorKind := vekBoolean;
  VS.AddChild(rsVleUnderline, 'False').EditorKind := vekBoolean;
  VS.AddChild(rsVleStrikeOut, 'False').EditorKind := vekBoolean;
  FVLE.UpdateRows;                                 // refresh after adding child rows
  FVLE.OnValueChanged := @VleChange;
  FVLE.OnEditRow := @VleEditDialog;

  // Calculator dropdown (CalcEdit / CalcCurrencyEdit): Value is public, set here.
  FCalcEdit.Value := 1000;
  FCalcCurr.Value := 1234.5;   // SymbolBefore=False in the .lfm -> "1,234.50 €"

  // Seed the three echo panels so the reader sees the shape of each report before clicking.
  ShowPick(FColorGrid);
  FontPickChange(FFont);
  ChecksChanged(FCheckList);
end;

destructor TMainForm.Destroy;
begin
  { The popup only PARENTS its content (LCL never frees a control it does not own), so
    freeing the popup is enough — FDropGrid is owned by this form. }
  FreeAndNil(FDropPopup);
  inherited Destroy;
end;

procedure TMainForm.ThemeComboChange(Sender: TObject);
begin
  if ThemeCombo.ItemIndex < 0 then Exit;
  TyDefaultController.ThemeName := ThemeCombo.Items[ThemeCombo.ItemIndex];
  ApplyChromeTheme(TyDefaultController);   // re-theme the shell on every skin change
end;

procedure TMainForm.DarkSwitchChange(Sender: TObject);
begin
  // Flip the light/dark @mode axis (independent of which theme ThemeCombo picked).
  if DarkSwitch.Checked then
    TyDefaultController.Mode := 'dark'
  else
    TyDefaultController.Mode := 'light';
  ApplyChromeTheme(TyDefaultController);
end;

procedure TMainForm.RangedChange(Sender: TObject);
begin
  FEcho.Caption := Format(rsClampedFmt, [FRanged.Value]);
end;

procedure TMainForm.ComboDrop(Sender: TObject);
var
  w, h: Integer;
begin
  { TTyComboEdit supplies the field and the chevron and NOTHING else — the host decides what
    drops out of it. Here: a colour grid in a TTyDropdownPopup anchored to the edit. Swap the
    content for a calculator / date picker / tree and the pattern is unchanged. }
  if (FDropPopup <> nil) and FDropPopup.IsOpen then
  begin
    FDropPopup.Close;
    Exit;
  end;
  { Clicking the chevron to CLOSE deactivates the popup first, so this runs with IsOpen
    already False — suppress the immediate re-open (same guard the library's own uses). }
  if (FDropPopup <> nil) and (GetTickCount64 - FDropPopup.CloseUpTick <= 200) then Exit;
  if FDropPopup = nil then
  begin
    FDropPopup := TTyDropdownPopup.Create;
    FDropPopup.Controller := TyDefaultController;   // theme the popup window like everything else
    FDropGrid := TTyColorGrid.Create(Self);         // ships with the 16-colour VGA palette
    FDropGrid.Columns := 8;
    FDropGrid.OnChange := @DropGridPick;
    FDropPopup.SetContent(FDropGrid);
  end;
  w := (180 * FCombo.Font.PixelsPerInch) div 96;
  h := (96 * FCombo.Font.PixelsPerInch) div 96;
  FDropPopup.Popup(FCombo, w, h);
end;

procedure TMainForm.PickButtonClick(Sender: TObject);
var
  dlg: TTyColorDialog;
  c: TColor;
begin
  { TTyEditButton only fires OnButtonClick: the host opens whatever dialog it likes and writes
    the answer back into the text, as here the library's own colour dialog. }
  dlg := TTyColorDialog.Create(nil);
  try
    if not dlg.Execute then Exit;
    c := TyColorToLCL(dlg.Color);
    FPick.Text := Format('#%.2X%.2X%.2X', [Red(c), Green(c), Blue(c)]);
    FEcho.Caption := FPick.Text;
  finally
    dlg.Free;
  end;
end;

procedure TMainForm.FileNameChange(Sender: TObject);
begin
  // TTyFileNameEdit opens the themed file dialog itself; the host only reads FileName.
  FEcho.Caption := FFileName.FileName;
end;

procedure TMainForm.DirectoryChange(Sender: TObject);
begin
  FEcho.Caption := FDirectory.Directory;
end;

procedure TMainForm.DropGridPick(Sender: TObject);
begin
  // The host writes the popup's result back into the edit, then closes it.
  FCombo.Text := ColorToString(FDropGrid.Selected);
  FDropPopup.Close;
end;

procedure TMainForm.LumChange(Sender: TObject);
begin
  // The luminance bar drives the HS square's brightness: the two controls together form a classic HSL color picker.
  FHS.Value := FLColor.Position;
  ShowPick(FLColor);   // ...and it is a picker in its own right, so it reports too
end;

procedure TMainForm.VleChange(Sender: TObject; ARow: TTyValueRow);
begin
  FEcho.Caption := Format(rsChangedFmt, [ARow.Key, ARow.Value]);
end;

procedure TMainForm.VleEditDialog(Sender: TObject; ARow: TTyValueRow);
var dir: string;
begin
  // vekDialog = fully user-side custom: clicking "…" fires this event; each row decides what to pop up and whether to write the value back.
  if SameText(ARow.Key, rsVleAbout) then
    // Informational only (read-only content): pop the library's own read-only About dialog; leave ARow.Value unchanged.
    TyShowAbout(rsVleAbout, rsAboutTitle, 'v' + TyVersion,
      rsAboutDesc, '© 2026 ACTom', 'MIT License',
      'https://github.com/ACTom/TyControls')
  else
  begin
    // Pop the [library's own] path dialog (not the native one), then write the result back into ARow.Value (which updates the display).
    dir := ARow.Value;
    if TySelectDirectory(rsChoosePath, '', dir) then
    begin
      ARow.Value := dir;
      FEcho.Caption := Format(rsChangedFmt, [ARow.Key, ARow.Value]);
    end;
  end;
end;

procedure TMainForm.ShowPick(Sender: TObject);
var
  c: TColor;
  src: string;
begin
  { Every picker in the library reports the SAME way: it fires OnChange, and the host then
    reads the control's own output property — Selected (TColor) on the swatch pickers,
    SelectedColor (TTyColor, alpha included) on the HSV ones. }
  c := clNone;
  src := '';
  if Sender = FColor then
  begin c := FColor.Selected;                      src := 'ColorBox'; end
  else if Sender = FColorList then
  begin c := FColorList.Selected;                  src := 'ColorListBox'; end
  else if Sender = FColorCombo then
  begin c := FColorCombo.Selected;                 src := 'ColorComboBox'; end
  else if Sender = FColorGrid then
  begin c := FColorGrid.Selected;                  src := 'ColorGrid'; end
  else if Sender = FHS then
  begin c := TyColorToLCL(FHS.SelectedColor);      src := 'HSColorPicker'; end
  else if Sender = FLColor then
  begin c := TyColorToLCL(FLColor.SelectedColor);  src := 'LColorPicker'; end;

  if c = clNone then
  begin
    PickPreview.StyleOverride := '';
    LblPick.Caption := rsPickedNone;
    Exit;
  end;
  { TTyShape has no Color property on purpose — its fill is a theme token. To tint ONE
    instance, push a per-instance CSS declaration block through StyleOverride. }
  PickPreview.StyleOverride := 'background: ' + TyColorToHex(TyColorFromLCL(c), False) + ';';
  LblPick.Caption := Format(rsPickedFmt, [src, ColorToString(c)]);
end;

procedure TMainForm.FontPickChange(Sender: TObject);
var
  fname: string;
  sz: Integer;
begin
  { SelectedFont (combo AND list box) + FontSize are the output half of the WYSIWYG pickers.
    TTyLabel takes its face and size from the THEME rather than from Font.*, so the picked
    values reach the preview through the per-instance StyleOverride. }
  if Sender = FFontList then
    fname := FFontList.SelectedFont
  else
    fname := FFont.SelectedFont;
  sz := FSize.FontSize;                       // FontSize parses the editable field, so a typed size counts too
  if sz < 6 then sz := 6;
  if sz > 28 then sz := 28;                   // capped: the preview label is only 56px tall
  if fname = '' then
    LblFontPreview.StyleOverride := Format('font-size: %dpx;', [sz])
  else
    LblFontPreview.StyleOverride := Format('font-family: %s; font-size: %dpx;', [fname, sz]);
  LblFontEcho.Caption := Format('SelectedFont = %s · FontSize = %d', [fname, FSize.FontSize]);
end;

procedure TMainForm.ChecksChanged(Sender: TObject);
begin
  { Neither check control commits through ItemIndex: TTyCheckListBox reports via OnClickCheck
    and TTyCheckComboBox via OnChange, and the host then reads CheckedCount / Checked[].
    (The dropdown's own field already spells out CheckedText, so the counts suffice here.) }
  LblChecks.Caption := Format('CheckListBox: %d · CheckComboBox: %d',
    [FCheckList.CheckedCount, FCheckCombo.CheckedCount]);
end;

procedure TMainForm.SheetLockChange(Sender: TObject);
begin
  { Grid-level lock: no value cell can be edited at all. (A single row locks itself with its
    own ReadOnly — the 'Theme' row above does exactly that.) }
  FVLE.ReadOnly := ChkSheetLock.Checked;
end;

procedure TMainForm.PaletteColorPicked(Sender: TObject; AColor: TColor);
begin
  { The card reports a pick as a colour: clDefault for Automatic, clNone for No Color, else the
    swatch's colour (ColorToString names all three). }
  LblColorEcho.Caption := Format(rsCardPickedFmt, [ColorToString(AColor)]);
end;

procedure TMainForm.ColorApplied(Sender: TObject; AColor: TColor);
begin
  { A colour tool button applies on a click, and on a pick in its own card; the colour is the
    button's SelectedColor, which is also what its bar shows. }
  LblColorEcho.Caption := Format(rsAppliedFmt, [TComponent(Sender).Name, ColorToString(AColor)]);
end;

end.
