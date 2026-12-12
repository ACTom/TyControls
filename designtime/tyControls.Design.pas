unit tyControls.Design;
{$mode objfpc}{$H+}
{ The package's registration TRUNK: the component palette, the IDE-level wiring (theme
  pack, designer base classes, the OI-refresh bridge) and the calls into the three
  sibling units that own the actual editors:

    tyControls.Design.PropEditors — every property editor + RegisterPropertyEditors
    tyControls.Design.CompEditors — every component editor + RegisterComponentEditors
    tyControls.Design.NewItems    — File > New templates + RegisterNewItems
    tyControls.Design.Css.Editor  — the SynEdit-backed tycss editor (used by PropEditors)

  The drift-guard tests (test.version / test.designeditors / test.designregistry /
  test.paletteicons) scan the whole designtime/ directory, so a registration is found
  whichever unit it lives in — but the PALETTE groups must stay in THIS file:
  scripts/gen-icons.ps1 and test.paletteicons parse the RegisterComponents groups here. }
interface
uses
  Classes, SysUtils, Forms, Controls, Dialogs, Menus, StdCtrls, ExtCtrls, Graphics, LCLIntf, LCLType,
  ActnList,
  PropEdits, PropEditUtils, ComponentEditors, ProjectIntf, FormEditingIntf, LazIDEIntf,
  LResources, tyControls.Types, tyControls.Component,
  tyControls.Base, tyControls.Controller, tyControls.StyleModel,
  tyControls.Button, tyControls.TyLabel, tyControls.Edit, tyControls.LabeledEdit, tyControls.NumericEdit,
  tyControls.CurrencyEdit, tyControls.MaskEdit, tyControls.URLEdit, tyControls.EditButton, tyControls.FileNameEdit, tyControls.DirectoryEdit,
  tyControls.ComboEdit, tyControls.SearchBox, tyControls.HotKey,
  tyControls.TrackEdit, tyControls.ColorBox, tyControls.ColorListBox, tyControls.FontComboBox,
  tyControls.FontListBox, tyControls.FontSizeComboBox, tyControls.CheckListBox,
  tyControls.ColorComboBox, tyControls.MRUComboBox, tyControls.ComboBoxEx,
  tyControls.OfficeListBox, tyControls.OfficeComboBox,
  tyControls.ColorGrid, tyControls.ColorPalette, tyControls.LColorPicker, tyControls.HSColorPicker,
  tyControls.AdvancedListBox, tyControls.AdvancedComboBox, tyControls.CheckComboBox,
  tyControls.ValueListEditor, tyControls.PropertyGrid, tyControls.Calculator, tyControls.CalcEdit,
  tyControls.CalcCurrencyEdit,
  tyControls.CheckBox, tyControls.Panel, tyControls.ComboBox,
  tyControls.ScrollBar, tyControls.Form, tyControls.Frame,
  tyControls.ListBox, tyControls.ControlList, tyControls.ProgressBar, tyControls.Gauge,
  tyControls.CircularProgress, tyControls.ActivityIndicator, tyControls.ActivityBar,
  tyControls.Meter, tyControls.LevelMeter, tyControls.Dial, tyControls.AnalogClock,
  tyControls.Sparkline, tyControls.Rating, tyControls.GearDial,
  tyControls.GearActivityIndicator, tyControls.UpDown,
  tyControls.LinkLabel, tyControls.ShadowLabel, tyControls.GlowLabel,
  tyControls.Hint, tyControls.BalloonHint,
  tyControls.IconFont, tyControls.Icons.Lucide, tyControls.CharImage,
  tyControls.GlyphImageList,
  tyControls.Image, tyControls.ImageCollection,
  tyControls.GlyphButtons, tyControls.DropButtons, tyControls.ColorButton,
  tyControls.ButtonGroup, tyControls.Ribbon, tyControls.RibbonAppMenu,
  tyControls.RibbonQuickAccess, tyControls.RibbonGallery, tyControls.RibbonBackstage,
  tyControls.ToggleSwitch,
  tyControls.TrackBar, tyControls.MultiTrackBar, tyControls.GroupBox, tyControls.PageControl,
  tyControls.TabSheet,
  tyControls.SpinEdit, tyControls.FloatSpinEdit,
  tyControls.Memo, tyControls.RichEdit, tyControls.RichEdit.Ruler, tyControls.RichEdit.Actions,
  tyControls.Terminal,
  tyControls.Menu,
  tyControls.NativeStyler,
  tyControls.Splitter, tyControls.StatusBar, tyControls.ToolBar, tyControls.ColorToolButton,
  tyControls.Calendar, tyControls.DateTimePicker, tyControls.TabSet,
  tyControls.TreeView, tyControls.Dialogs, tyControls.Dialogs.SelectPath,
  tyControls.Dialogs.IconBrowser,
  tyControls.Dialogs.Color, tyControls.Dialogs.Font,
  tyControls.Dialogs.Find, tyControls.Dialogs.Progress, tyControls.Dialogs.About,
  tyControls.Dialogs.FileDialog, tyControls.Dialogs.TextFile, tyControls.Dialogs.TaskDialog,
  tyControls.PreviewBox, tyControls.ImageView,
  tyControls.Chart, tyControls.HtmlLabel,
  tyControls.Bevel, tyControls.Divider, tyControls.PaintPanel, tyControls.SizeBox,
  tyControls.RadioGroup, tyControls.CheckGroup, tyControls.ToolGroupPanel,
  tyControls.ScrollBox, tyControls.ScrollPanel, tyControls.ExPanel, tyControls.Accordion, tyControls.PageScroller,
  tyControls.GridPanel, tyControls.GridCell, tyControls.RelativePanel,
  tyControls.FlowPanel, tyControls.StackPanel,
  tyControls.ToolBarEx, tyControls.ControlBar, tyControls.CoolBar,
  tyControls.HeaderControl, tyControls.ListGroupPanel, tyControls.SplitView, tyControls.NavigationView,
  tyControls.Shape, tyControls.StarShape, tyControls.Arrow,
  tyControls.Card, tyControls.Tag, tyControls.Badge, tyControls.Grid,
  tyControls.Alert, tyControls.Notification, tyControls.Empty, tyControls.Segmented,
  tyControls.Pagination, tyControls.Steps, tyControls.Breadcrumb,
  tyControls.Transfer, tyControls.TreeSelect, tyControls.Cascader, tyControls.Popover,
  tyControls.ListView, tyControls.ShellListView, tyControls.ShellTreeView,
  tyControls.ShellChangeNotifier,
  tyControls.FilterComboBox, tyControls.ShellComboBox,
  { The data-aware controls (the tycontrols_db package). }
  tyControls.DB.Edits, tyControls.DB.Choices, tyControls.DB.Lists, tyControls.DB.Image,
  tyControls.DB.DateTime, tyControls.DB.Navigator, tyControls.DB.Grid,
  tyControls.DB.RichEdit, tyControls.DB.CtrlGrid,
  { The print dialogs (the tycontrols_print package). }
  tyControls.Print.Dialogs,
  { The manager's registration needs its own unit (spec §16 step 7). }
  tyControls.ToolWindows, tyControls.ToolWindows.Manager,
  { The vocabulary source of the theme dropdowns, published into the IDE process here. }
  tyControls.BuiltinThemes, tyControls.ThemeRegistry,
  { The three sibling units this trunk registers. }
  tyControls.Design.PropEditors, tyControls.Design.CompEditors, tyControls.Design.NewItems;

procedure Register;

implementation

uses
  IDEMsgIntf, IDEExternToolIntf,
  tyControls.ImageDraw;   // TyImageListWarningProc

var
  { The handler installed before this one (tyControls.Form's, for a TTyForm). }
  GPrevImageListHook: TTyImageListWarningProc = nil;

{ An Images reference of the wrong class, refused while a form other than a TTyForm -- a plain
  TForm, a data module, a frame -- was read in the designer: told in the IDE's Messages window,
  which does not block, a line per reference. A TTyForm says it in its own words (the handler
  before this one). Outside the IDE (no Messages window) nothing is shown. }
procedure DesignImageListWarning(ARoot: TComponent; const AText: string);
var
  lines: TStringList;
  i: Integer;
begin
  if (ARoot is TTyForm) or not (csDesigning in ARoot.ComponentState) then
  begin
    if Assigned(GPrevImageListHook) then GPrevImageListHook(ARoot, AText);
    Exit;
  end;
  if IDEMessagesWindow = nil then Exit;
  lines := TStringList.Create;
  try
    lines.Text := AText;
    for i := 0 to lines.Count - 1 do
      if Trim(lines[i]) <> '' then
        IDEMessagesWindow.AddCustomMessage(mluWarning, ARoot.Name + ': ' + Trim(lines[i]));
  finally
    lines.Free;
  end;
end;

procedure RefreshInspectorValues;
begin
  if GlobalDesignHook <> nil then
    GlobalDesignHook.RefreshPropertyValues;
end;

procedure Register;
begin
  { Publish the compiled-in theme pack into THIS PROCESS (the IDE). An application does this
    itself at startup; the IDE never did, which made a design-time ThemeName inert — the
    controller resolved the name against an empty registry, loaded nothing, and the designer
    went on drawing the base layer. Two things depend on it now: picking a theme in the Object
    Inspector actually re-skins the form under the designer, and the Mode dropdown can list the
    '@mode' blocks of the theme that is loaded (an unloaded model declares none). Design-time
    only —nothing here runs in a built application, whose own TyRegisterBuiltinThemes call is
    still what makes ThemeName resolve at run time. }
  TyRegisterBuiltinThemes;
  { The runtime side of the IDE bridge (tyControls.Types): a control whose design-time
    gesture changed a published value (a designer tab click switching ActivePageIndex)
    calls through this to make the Object Inspector re-read what it shows -- the
    RefreshPropertyValues hook is the only signal the OI re-reads on. }
  TyDesignerRefreshValuesProc := @RefreshInspectorValues;
  { Images references of the wrong class in a form that is not a TTyForm go to the Messages
    window (DesignImageListWarning); a TTyForm's go on to tyControls.Form's handler. }
  if TyImageListWarningProc <> @DesignImageListWarning then
  begin
    GPrevImageListHook := TyImageListWarningProc;
    TyImageListWarningProc := @DesignImageListWarning;
  end;
  // Register the component-palette icons (24x24 PNG per class, generated by
  // tools/genicons -> scripts/gen-icons.ps1). The IDE looks each up by class name;
  // this MUST run before RegisterComponents so the palette finds them.
  {$I tycontrols_icons.lrs}
  // Make TTyForm a recognized designer base class. Without this the form designer
  // cannot resolve `class(TTyForm)` as an ancestor and silently falls back to TForm
  // (sourcefilemanager FindBaseComponentClass -> StandardDesignerBaseClasses[TForm]),
  // so the Object Inspector shows none of TTyForm's published chrome properties
  // (TitleBar / TitleHeight / BorderIcons / Resizable). RegisterComponents only
  // covers droppable controls, not base form classes —this is the form-level analog.
  if FormEditingHook <> nil then
  begin
    FormEditingHook.RegisterDesignerBaseClass(TTyForm);
    // TTyDialog is a distinct designer base class (close-only modal dialog): register it so
    // `class(TTyDialog)` resolves as an ancestor and the OI shows its chrome, same as TTyForm.
    FormEditingHook.RegisterDesignerBaseClass(TTyDialog);
    // TTyFrame, the frame counterpart: `class(TTyFrame)` opens as a frame with Controller,
    // StyleClass and StyleOverride in the OI, not as a plain TFrame without them.
    FormEditingHook.RegisterDesignerBaseClass(TTyFrame);
  end;
  // The palette is split into functional groups so no single tab is overcrowded. NOTE: both
  // scripts/gen-icons.ps1 and tests/test.paletteicons.pas parse EVERY
  // RegisterComponents('TyControls...', [...]) group here and require each registered class to
  // have a generated icon —a new control must land in one of these groups (and get a glyph in
  // genicons.lpr + the $classes entry), never a standalone unlisted class. The TEST is the guard
  // that fires without anyone running the script: TTyDrawGrid/TTyStringGrid once reached this
  // list with no icon and nothing noticed, because the test kept its own copy of the class list.
  // === Palette groups, organised by control TYPE (same class set as before) ===
  // Core (non-visual).
  RegisterComponents('TyControls',
    [TTyStyleController, TTyNativeStyler]);
  // Buttons.
  RegisterComponents('TyControls Buttons',
    [TTyButton, TTyGlyphButton, TTyGlyphContainerButton, TTySpeedButton,
     TTyDropDownButton, TTyMenuButton, TTyColorButton, TTyButtonGroup]);
  // Labels.
  RegisterComponents('TyControls Labels',
    [TTyLabel, TTyHtmlLabel, TTyLinkLabel, TTyShadowLabel, TTyGlowLabel,
     TTyTag, TTyBadge]);
  // Text edits: single/multi-line, formatted, calculator, spin.
  RegisterComponents('TyControls Edits',
    [TTyEdit, TTyLabeledEdit, TTyNumericEdit, TTyCurrencyEdit, TTyMaskEdit, TTyURLEdit, TTyEditButton, TTyFileNameEdit, TTyDirectoryEdit,
     TTyComboEdit, TTySearchBox, TTyHotKey,
     TTyTrackEdit, TTyCalcEdit, TTyCalcCurrencyEdit, TTyCalculator,
     TTyMemo, TTyRichEdit, TTyRichEditRuler, TTyTerminalView, TTySpinEdit, TTyFloatSpinEdit,
     TTyUpDown]);
  // Checks / radios / switches + their groups.
  RegisterComponents('TyControls Choices',
    [TTyCheckBox, TTyRadioButton, TTyToggleSwitch, TTyRadioGroup, TTyCheckGroup, TTySegmented]);
  // Combo boxes & list boxes.
  RegisterComponents('TyControls Lists',
    [TTyComboBox, TTyMRUComboBox, TTyComboBoxEx, TTyOfficeComboBox, TTyAdvancedComboBox,
     TTyCheckComboBox,
     TTyControlList, TTyControlListButton,
     TTyListBox, TTyCheckListBox, TTyOfficeListBox, TTyAdvancedListBox, TTyValueListEditor,
     TTyPropertyGrid, TTyTransfer, TTyTreeSelect, TTyCascader]);
  // Rich pickers: colour / font / filter / shell selectors.
  RegisterComponents('TyControls Pickers',
    [TTyColorBox, TTyColorComboBox, TTyColorListBox, TTyColorGrid, TTyColorPalette, TTyLColorPicker,
     TTyHSColorPicker, TTyFontComboBox, TTyFontListBox, TTyFontSizeComboBox,
     TTyFilterComboBox, TTyShellComboBox]);
  // Instruments & indicators.
  RegisterComponents('TyControls Gauges',
    [TTyGauge, TTyMeter, TTyLevelMeter, TTyDial, TTyGearDial, TTyAnalogClock,
     TTyCircularProgress, TTyActivityIndicator, TTyActivityBar, TTyGearActivityIndicator,
     TTySparkline, TTyRating]);
  // Bars: sliders / progress / scroll / status / tool bars + header.
  RegisterComponents('TyControls Bars',
    [TTyTrackBar, TTyRangeTrackBar, TTyMultiTrackBar, TTyGradientTrackBar, TTyProgressBar,
     TTyScrollBar, TTyStatusBar, TTyToolBar, TTyToolButton, TTyColorToolButton, TTyToolSeparator,
     TTyToolBarEx, TTyControlBar,
     TTyCoolBar, TTyAlert, TTyPagination, TTySteps, TTyBreadcrumb, TTyHeaderControl]);
  // Containers & layout.
  RegisterComponents('TyControls Containers',
    [TTyPanel, TTyGroupBox, TTyBevel, TTyDivider, TTySplitter, TTyPaintPanel, TTySizeBox,
     TTyScrollBox, TTyScrollPanel, TTyExPanel, TTyExPanelActions, TTyAccordion, TTyPageScroller, TTyGridPanel,
     TTyRelativePanel, TTyFlowPanel, TTyStackPanel,
     TTyToolGroupPanel, TTyListGroupPanel, TTySplitView, TTyNavigationView,
     TTyPageControl, TTyTabSheet, TTyTabSet, TTyTitleBar,
     TTyCard, TTyEmpty, TTyToolWindowBar, TTyToolWindowManager]);
  // Cells are created/owned by the grid, not dragged from the palette —register the
  // class (for streaming + OI selection) without a palette button.
  RegisterNoIcon([TTyGridCell]);
  { Tool windows and their actions areas are made by the bar's / window's component editor
    ("New Tool Window", "Add Actions Area"), never dragged from the palette. Registered so they
    stream, select and survive undo-of-delete (undo pastes by class name), with no palette button. }
  RegisterNoIcon([TTyToolWindow, TTyToolWindowActions]);
  // Data views + shell/file views + date/time.
  RegisterComponents('TyControls Data Views',
    [TTyTreeView, TTyListView, TTyShellListView, TTyShellTreeView, TTyShellChangeNotifier,
     TTyPreviewBox, TTyImageView,
     TTyCalendar, TTyDateTimePicker,
     TTyDrawGrid, TTyStringGrid]);
  // Data-aware controls (tycontrols_db).
  RegisterComponents('TyControls Data Controls',
    [TTyDBNavigator, TTyDBText, TTyDBEdit, TTyDBMaskEdit, TTyDBNumericEdit, TTyDBCurrencyEdit,
     TTyDBSpinEdit, TTyDBFloatSpinEdit, TTyDBMemo, TTyDBCheckBox, TTyDBToggleSwitch,
     TTyDBRadioGroup, TTyDBSegmented, TTyDBRating, TTyDBComboBox, TTyDBLookupComboBox,
     TTyDBListBox, TTyDBLookupListBox, TTyDBImage, TTyDBDateTimePicker, TTyDBCalendar,
     TTyDBGrid, TTyDBRichEdit, TTyDBCtrlGrid]);
  // Menus.
  RegisterComponents('TyControls Menus',
    [TTyMenuBar, TTyPopupMenu, TTyImagesMenu, TTyMenuEx]);
  { #451: the menu item with Break and AutoHotkeys. Made by the menu designer's items changed
    with Change Class, or read from a form, never dragged from the palette: registered so that a
    form holding one opens, pastes and undoes, with no palette button (as LCL's TMenuItem). }
  RegisterNoIcon([TTyMenuItem]);
  { Off the TTyComponent tree, as TTyPopupMenu (whose line is in PropEditors): its Version needs
    an editor of its own, or the '...' opens nothing (test.version). }
  RegisterPropertyEditor(TypeInfo(string), TTyMenuItem, 'Version', TTyVersionEditor);
  // Office-style ribbon parts.
  RegisterComponents('TyControls Ribbon',
    [TTyRibbon, TTyRibbonPage, TTyRibbonGroup, TTyRibbonAppMenu,
     TTyRibbonQuickAccess, TTyRibbonGallery, TTyRibbonBackstage]);
  // Icon-font, images, hints. TTyGlyphImageList is deprecated (4.0, #310) and stays registered
  // until 5.0 so the forms that hold one keep opening in the IDE; its warning is silenced here
  // and only here.
  {$push}{$warn 5066 off}
  RegisterComponents('TyControls Images',
    [TTyIconFont, TTyLucideIconFont, TTyLucideImageList, TTyCharImage, TTyGlyphImageList,
     TTyImage, TTyImageCollection, TTyVirtualImageList, TTyHint, TTyBalloonHint,
     TTyPopover]);
  {$pop}
  // Decorative vector shapes + charts.
  RegisterComponents('TyControls Shapes & Charts',
    [TTyShape, TTyStarShape, TTyArrow, TTyChart]);
  // Dialogs: message / input family / pickers / find-replace / progress / about / file.
  RegisterComponents('TyControls Dialogs',
    [TTyMessage, TTyInputDialog, TTyPasswordDialog, TTyTextDialog,
     TTySelectValueDialog, TTySelectPathDialog,
     TTyColorDialog, TTyFontDialog,
     TTyFindDialog, TTyReplaceDialog, TTyProgressDialog, TTyAboutDialog,
     TTyOpenDialog, TTySaveDialog, TTyOpenPictureDialog, TTySavePictureDialog,
     TTyOpenPreviewDialog, TTySavePreviewDialog, TTyNotification,
     TTyIconBrowserDialog,
     TTyOpenTextFileDialog, TTySaveTextFileDialog, TTyTaskDialog,
     { tycontrols_print }
     TTyPrintDialog, TTyPrinterSetupDialog, TTyPageSetupDialog]);
  { The content host MUST be a registered component class, or deleting it is unrecoverable. The
    designer records a delete by SERIALIZING the component to LFM text (TDesigner.AddUndoAction ->
    CopySelectionToStream) and undoes it by PASTING that text back —so undo runs through the same
    registry paste does. RegisterNoIcon, not RegisterComponents: registered (so undo works) but with
    no palette icon, since the surface only ever comes from the form template.
    Pasting a stray surface is NOT blocked: the designer's paste reaches its parent without routing
    through the SetParent a guard could hook, so the guards we tried only ever caught the form itself
    while every other container let one through —half a fence, so they were removed. Harmless in
    practice: the surface is not on the palette, so a stray one only appears if you deliberately copy
    it, and a form ignores any surface that is not its own.
    Deprecated since 4.0 (#302) and gone in 5.0; registered until then so that 3.x forms keep
    undo-of-delete. Registering names the final class, hence the warning switched off here. }
  {$PUSH}{$WARN SYMBOL_DEPRECATED OFF}
  RegisterNoIcon([TTyFormSurface]);
  {$POP}
  { The rich edit's ready-made actions: the action list editor's "New Standard Action" lists them
    under their own category (no palette button - an action is no palette component). }
  RegisterActions('TyControls Rich Edit',
    [TTyRichEditBold, TTyRichEditItalic, TTyRichEditUnderline, TTyRichEditStrikeOut,
     TTyRichEditSuperscript, TTyRichEditSubscript,
     TTyRichEditAlignLeft, TTyRichEditAlignCenter, TTyRichEditAlignRight,
     TTyRichEditAlignJustify, TTyRichEditBullets, TTyRichEditNumbering,
     TTyRichEditIndentIncrease, TTyRichEditIndentDecrease,
     TTyRichEditInsertPicture, TTyRichEditInsertTable,
     TTyRichEditFind, TTyRichEditReplace, TTyRichEditUndo, TTyRichEditRedo,
     TTyRichEditZoomIn, TTyRichEditZoomOut, TTyRichEditZoomReset,
     TTyRichEditCut, TTyRichEditCopy, TTyRichEditPaste, TTyRichEditSelectAll, TTyRichEditDelete,
     TTyRichEditTextColor, TTyRichEditHighlightColor, TTyRichEditFontName, TTyRichEditFontSize,
     TTyRichEditFontGrow, TTyRichEditFontShrink, TTyRichEditClearFormat, TTyRichEditLineSpacing,
     TTyRichEditInsertRowAbove, TTyRichEditInsertRowBelow, TTyRichEditInsertColumnLeft,
     TTyRichEditInsertColumnRight, TTyRichEditDeleteRow, TTyRichEditDeleteColumn,
     TTyRichEditDeleteTable, TTyRichEditInsertLink, TTyRichEditRemoveLink,
     TTyRichEditParagraphSpacing, TTyRichEditCellShading, TTyRichEditCellBorders,
     TTyRichEditCellPadding, TTyRichEditCellVAlign, TTyRichEditTableAlign,
     TTyRichEditTableProperties, TTyRichEditAutoFitColumn, TTyRichEditDistributeColumns,
     TTyRichEditDistributeRows, TTyRichEditFitTableToWindow,
     TTyRichEditSelectCell, TTyRichEditSelectRow, TTyRichEditSelectColumn, TTyRichEditSelectTable,
     TTyRichEditClearCells, TTyRichEditMergeCells, TTyRichEditSplitCell], nil);
  { The three sibling units own everything else. }
  RegisterPropertyEditors;
  RegisterComponentEditors;
  RegisterNewItems;
end;

end.
