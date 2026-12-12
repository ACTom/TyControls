unit tyControls.Print.Dialogs;

{$mode objfpc}{$H+}

{ The printing package's three dialogs, drawn by the library like every other dialog it has:
  TTyPrintDialog, TTyPrinterSetupDialog and TTyPageSetupDialog. They take the places of LCL's
  TPrintDialog, TPrinterSetupDialog and TPageSetupDialog (Printer4Lazarus, printersdlgs.pp), with
  LCL's property names, defaults and option sets, and they work on the same object LCL's do: the
  Printer of the Printers unit. Each one reads the printer's current settings when it opens and
  writes the user's choice back when OK closes it; Cancel leaves the printer as it was.

  How the printer is shown. LCL's TPrinter answers its questions (papers, trays, the printable
  area) for the printer that is selected, so a dialog that lists the papers of another printer
  has to select it. The forms below do that when the user picks another printer, remember where
  they started (TTyPrintSetup) and put the printer back when they close without OK -- the
  selection, and the paper, tray and orientation of the printer they started on.

  Everything the user sees is a library control; the one exception is the printer driver's own
  properties sheet, which the Properties... button opens where the platform has one (Windows,
  win32 widgetset). }

interface

uses
  { First, so that Types' Rect and Point win over Windows' record types of the same names. }
  {$IFDEF MSWINDOWS}
  Windows,
  {$ENDIF}
  Classes, SysUtils, Types, Math, Graphics, Controls, Forms, Dialogs,
  Printers, OSPrinters, PrintersDlgs,
  tyControls.Types, tyControls.Base, tyControls.Component, tyControls.Painter,
  tyControls.Dialogs, tyControls.TyLabel, tyControls.Button, tyControls.CheckBox,
  tyControls.ComboBox, tyControls.SpinEdit, tyControls.FloatSpinEdit,
  tyControls.FileNameEdit, tyControls.Divider;

type
  { What the dialogs read from a printer and write back to it: which printer, and the paper,
    tray and orientation it prints with. PrinterIndex -1: there is no printer. }
  TTyPrintSetup = record
    PrinterIndex: Integer;
    PaperName: string;
    BinName: string;
    Orientation: TPrinterOrientation;
  end;

  { The four margins of a page, in the order LCL's and VCL's dialogs list them. }
  TTyPageSide = (tpsLeft, tpsTop, tpsRight, tpsBottom);
  TTyPageMargins = array[TTyPageSide] of Double;

{ How many printers APrinter knows; 0 for nil (no printer implementation linked). }
function TyPrinterCount(APrinter: TPrinter): Integer;
{ APrinter's setup now. Reading a paper or a tray the driver cannot name leaves that field empty. }
function TyReadPrintSetup(APrinter: TPrinter): TTyPrintSetup;
{ Selects ASetup's printer and gives it ASetup's paper, tray and orientation. A paper or tray
  the printer does not list is left alone, as is everything when there is no printer. }
procedure TyApplyPrintSetup(APrinter: TPrinter; const ASetup: TTyPrintSetup);
{ Whether the platform has the printer driver's own properties sheet for APrinter (Windows,
  win32 widgetset), and showing it. The sheet changes the printer when it closes. Both ask
  TyPrinterDriver. }
function TyPrinterHasNativeProperties(APrinter: TPrinter): Boolean;
function TyShowNativePrinterProperties(APrinter: TPrinter): Boolean;
{ Whether the user's locale measures in inches: Windows' LOCALE_IMEASURE, elsewhere the
  territory of LC_ALL / LC_MEASUREMENT / LANG (the United States, Liberia and Myanmar). What
  Units = pmDefault stands for. }
function TyLocaleUsesInches: Boolean;
{ The size of paper APaperName on APrinter in inches, turned to AOrientation. False when the
  printer cannot say. }
function TyPaperSizeInches(APrinter: TPrinter; const APaperName: string;
  AOrientation: TPrinterOrientation; out AWidth, AHeight: Double): Boolean;
{ The part of the printer's current paper it cannot print on, in inches, each side turned to
  AOrientation. False when the printer cannot say. }
function TyPrinterMinMarginsInches(APrinter: TPrinter; AOrientation: TPrinterOrientation;
  out AMargins: TTyPageMargins): Boolean;
{ AMargins as they lie after the page is turned from portrait to landscape (AToLandscape) or
  back: LCL's TframePageSetup.RotateMargins. }
function TyTurnMargins(const AMargins: TTyPageMargins; AToLandscape: Boolean): TTyPageMargins;
function TyIsLandscape(AOrientation: TPrinterOrientation): Boolean;
{ The pure half of TyLocaleUsesInches off Windows: whether a locale name such as en_US.UTF-8 or
  de_DE@euro names a territory that measures in inches. }
function TyLocaleNameUsesInches(const ALocale: string): Boolean;

var
  { What TyLocaleUsesInches answers when assigned, instead of asking the system: for a test, or
    an application that knows its users better than their locale does. }
  TyLocaleUsesInchesHook: function: Boolean = nil;

type
  { What the dialogs need from a printer that LCL's TPrinter has no property for.

    - Its driver settings -- copies, duplex, quality, whatever the driver's own sheet changed --
      kept when the dialog selects another printer and put back by Cancel. LCL's printers load a
      printer's defaults every time it is selected (TWinPrinter.UpdateDevMode, TCUPSPrinter's
      options), so a dialog that only selected printers would lose them.
    - Collating the copies.
    - Whether the printer writes into Printer.FileName.

    TyPrinterDriver answers. The default knows the Windows printer of the win32 widgetset; for
    the others it keeps nothing and collates nothing, and it says which widgetsets print to a
    file. Another TPrinter implementation is taught with a descendant installed by
    TySetPrinterDriver. }
  TTyPrinterDriver = class
  public
    { Printer AIndex's settings as bytes; False when they cannot be read. }
    function SaveSettings(APrinter: TPrinter; AIndex: Integer; out ASettings: TBytes): Boolean; virtual;
    { Gives printer AIndex the settings SaveSettings read. }
    procedure RestoreSettings(APrinter: TPrinter; AIndex: Integer; const ASettings: TBytes); virtual;
    { Tells the selected printer to collate its copies or not; False when it cannot be told. }
    function SetCollate(APrinter: TPrinter; ACollate: Boolean): Boolean; virtual;
    { Whether the printer writes what is printed into Printer.FileName when it is set: the
      Windows and CUPS printers do, Qt's and Cocoa's do not. }
    function PrintsToFile(APrinter: TPrinter): Boolean; virtual;
    { Whether the selected printer has a properties sheet of its own (Windows: the driver's),
      and showing it; the sheet changes the printer when it closes. }
    function HasPropertiesSheet(APrinter: TPrinter): Boolean; virtual;
    function ShowPropertiesSheet(APrinter: TPrinter): Boolean; virtual;
  end;

{ The driver the dialogs ask. }
function TyPrinterDriver: TTyPrinterDriver;
{ Installs ADriver and answers the one it replaces, which the caller now owns. The unit frees
  the installed one at the end. }
function TySetPrinterDriver(ADriver: TTyPrinterDriver): TTyPrinterDriver;
{ Selects printer AIndex with the settings it had: TyPrinterDriver reads them before LCL's
  printer reloads the printer's defaults, and puts them back after. }
procedure TySelectPrinterKeepingSettings(APrinter: TPrinter; AIndex: Integer);

type
  TTyCustomPrintDialog = class;
  TTyCustomPrinterSetupDialog = class;
  TTyCustomPageSetupDialog = class;

  { The page setup dialog's preview: the sheet in proportion, its margins and lines of text
    between them. The colours are the theme's: --paper, --paper-ink, --border and --accent. }
  TTyPagePreview = class(TTyGraphicControl)
  private
    FPageW, FPageH: Double;
    FMargins: TTyPageMargins;
    FDrawContent: Boolean;
    FDialog: TTyCustomPageSetupDialog;
  protected
    function GetStyleTypeKey: string; override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    { The page APageW x APageH (any unit) with AMargins in the same unit. }
    procedure SetPage(APageW, APageH: Double; const AMargins: TTyPageMargins);
    { Where the sheet and the margins land in the control, in client pixels. }
    function PageRect: TRect;
    function MarginRect: TRect;
    { The whole preview on ACanvas, the control's (0, 0) at its (0, 0): what Paint draws. }
    procedure RenderTo(ACanvas: TCanvas);
    { Paints the margins and the lines of text into AMarginRect of APageRect on ACanvas. }
    procedure DrawContent(ACanvas: TCanvas; const APageRect, AMarginRect: TRect);
    property DrawsContent: Boolean read FDrawContent write FDrawContent;
    property Dialog: TTyCustomPageSetupDialog read FDialog write FDialog;
  end;

  { What the three forms share: the printer they work on, the setup they will write to it, and
    the rows two or three of them show -- the printer, the paper and the orientation. }
  { The settings a printer had when a form first touched it, to give back on Cancel. }
  TTyKeptSettings = record
    Index: Integer;
    Settings: TBytes;
  end;

  TTyPrinterForm = class(TTyDialog)
  private
    FTarget: TPrinter;
    FOriginal: TTyPrintSetup;
    FKept: array of TTyKeptSettings;
    FTouched: Boolean;
    FApplied: Boolean;
    FSeeding: Integer;
    FPrinterLocked: Boolean;
    FPaperLocked: Boolean;
    FPrinterHead: TTyDivider;
    FNameLabel, FStatusLabel, FStatusValue, FTypeLabel, FTypeValue: TTyLabel;
    FPrinterCombo: TTyComboBox;
    FPropertiesBtn: TTyButton;
    FPaperHead: TTyDivider;
    FSizeLabel, FSourceLabel: TTyLabel;
    FPaperCombo, FBinCombo: TTyComboBox;
    FOrientationHead: TTyDivider;
    FPortrait, FLandscape: TTyRadioButton;
    procedure PrinterComboChange(Sender: TObject);
    procedure PaperComboChange(Sender: TObject);
    procedure BinComboChange(Sender: TObject);
    procedure OrientationClick(Sender: TObject);
    procedure PropertiesClick(Sender: TObject);
    { Reads printer AIndex's settings the first time the form is about to change them. }
    procedure KeepSettings(AIndex: Integer);
    { The printer could not be selected: LCL's printer has closed the one that was open, so it
      is opened again, with its settings. }
    procedure ReopenPrinter(AIndex: Integer);
  protected
    FSetup: TTyPrintSetup;
    { Another form worked on the same printer and the user said OK there: what it kept is this
      form's to put back on Cancel too. }
    procedure AdoptKept(AForm: TTyPrinterForm);
    function Seeding: Boolean;
    procedure BeginSeed;
    procedure EndSeed;
    function MkLabel(const ACaption: string): TTyLabel;
    function MkHead(const ACaption: string): TTyDivider;
    function MkCombo: TTyComboBox;
    function MkCheck(const ACaption: string): TTyCheckBox;
    function MkRadio(const ACaption: string; AGroup: Integer): TTyRadioButton;
    function MkSpin(AMin, AMax: Integer): TTySpinEdit;
    function MkButton(const ACaption: string): TTyButton;
    { The width a column of labels needs: the widest of what they show, ADesigned at least. }
    function LabelColumn(const ALabels: array of TTyLabel; ADesigned: Integer): Integer;
    { A combo box as wide as its longest item needs, ADesigned at least, ACap at most. }
    function ComboWidth(ACombo: TTyComboBox; ADesigned, ACap: Integer): Integer;
    { One row: ALabel at AX, ALabelW wide, and AControl after it, AControlW wide, both centred
      on the taller of the two. ALabel nil: AControl alone at AX. Answers the next row's top. }
    function PlaceRow(ALabel: TControl; AControl: TControl; AX, AY, ALabelW,
      AControlW: Integer): Integer;
    function PlaceHead(AHead: TTyDivider; AX, AY, AW: Integer): Integer;
    { A button's width for its caption and its comfortable height. }
    procedure SizeButton(AButton: TTyButton; ADesigned: Integer);
    { Sizes the window to the controls laid out under ContentRect. }
    procedure FitToContent;
    function ContentLeft: Integer;
    function ContentTop: Integer;
    procedure BuildPrinterPart(AWithProperties: Boolean);
    procedure BuildPaperPart;
    procedure BuildOrientationPart;
    { The printer part's rows, the labels ALabelW wide; answers the next row's top. }
    function LayoutPrinterPart(AX, AY, AWidth, ALabelW: Integer): Integer;
    { The OK button's caption. }
    function OkCaption: string; virtual;
    { Buttons after OK and Cancel (the bar puts them left of those). }
    procedure BuildExtraButtons; virtual;
    procedure FillPrinters;
    procedure ShowPrinterInfo;
    procedure FillPapers;
    procedure ShowOrientation;
    { The form's own controls, built once. }
    procedure BuildContent; virtual; abstract;
    { Where everything goes; again whenever what is shown changes. }
    procedure Layout; virtual; abstract;
    { The printer or the setup changed under the form: show what depends on it. }
    procedure SetupChanged; virtual;
    { The Properties... button. Default: the driver's sheet, then the setup is read back. }
    procedure ShowProperties; virtual;
    { A printer the user picked cannot be used: says so (a themed message box). }
    procedure ShowPrinterError(const AText: string); virtual;
  public
    constructor CreateFor(AOwner: TComponent; APrinter: TPrinter); virtual;
    destructor Destroy; override;
    { The user picks the printer at AIndex: the printer is selected so the form can list its
      papers and trays; the paper stays if the new printer has it. }
    procedure SelectPrinter(AIndex: Integer);
    procedure SelectPaper(const AName: string);
    procedure SelectBin(const AName: string);
    procedure SelectOrientation(AOrientation: TPrinterOrientation); virtual;
    { Writes the form's setup to the printer. }
    procedure ApplySetup;
    { Puts the printer back as the form found it (Cancel). Done by the destructor unless the
      setup was applied or kept. }
    procedure RestorePrinter;
    { The printer stays as the form left it and is not put back: for a form whose setup another
      form takes over. }
    procedure KeepPrinter;
    { Seeds the paper, tray and orientation (the printer is the one that is selected). }
    procedure SeedSetup(const ASetup: TTyPrintSetup);
    { The printer row shows the printer but does not let it change. }
    procedure LockPrinter;
    property TargetPrinter: TPrinter read FTarget;
    property Setup: TTyPrintSetup read FSetup;
    property Touched: Boolean read FTouched;
    function PrinterCombo: TTyComboBox;
    function PropertiesButton: TTyButton;
    function StatusText: string;
    function TypeText: string;
    function PaperCombo: TTyComboBox;
    function BinCombo: TTyComboBox;
    function PortraitRadio: TTyRadioButton;
    function LandscapeRadio: TTyRadioButton;
  end;

  { The print dialog's form. }
  TTyPrintForm = class(TTyPrinterForm)
  private
    FOptions: TPrintDialogOptions;
    FToFileCheck: TTyCheckBox;
    FFileLabel: TTyLabel;
    FFileEdit: TTyFileNameEdit;
    FRangeHead, FCopiesHead: TTyDivider;
    FRangeAll, FRangeCurrent, FRangeSelection, FRangePages: TTyRadioButton;
    FFromLabel, FToLabel: TTyLabel;
    FFromEdit, FToEdit: TTySpinEdit;
    FCopiesLabel: TTyLabel;
    FCopiesEdit: TTySpinEdit;
    FCollateCheck: TTyCheckBox;
    FHelpBtn: TTyButton;
    FOnHelp: TNotifyEvent;
    procedure CopiesChange(Sender: TObject);
    procedure PageEditChange(Sender: TObject);
    procedure ToFileChange(Sender: TObject);
    procedure HelpClick(Sender: TObject);
    procedure ShowEnabledStates;
    { poPrintToFile, on a printer that writes into Printer.FileName. }
    function OffersPrintToFile: Boolean;
  protected
    procedure BuildContent; override;
    procedure Layout; override;
    function OkCaption: string; override;
    { Without a driver sheet, the printer setup form for the chosen printer. }
    procedure ShowProperties; override;
  public
    { LCL's TCustomPrintDialog values: AFrom..ATo is the page range, AMin..AMax the pages there
      are (AMax 0: no upper limit). }
    procedure Configure(AOptions: TPrintDialogOptions; ARange: TPrintRange;
      AFrom, ATo, AMin, AMax, ACopies: Integer; ACollate, AToFile: Boolean;
      const AFileName: string);
    { Print to file, ticked, needs a file name: OK stays on the form without one. }
    function CloseQuery: Boolean; override;
    procedure WriteTo(ADialog: TTyCustomPrintDialog);
    function SelectedRange: TPrintRange;
    procedure SelectRange(ARange: TPrintRange);
    function RangeRadio(ARange: TPrintRange): TTyRadioButton;
    function FromEdit: TTySpinEdit;
    function ToEdit: TTySpinEdit;
    function CopiesEdit: TTySpinEdit;
    function CollateCheck: TTyCheckBox;
    function PrintToFileCheck: TTyCheckBox;
    function FileNameEdit: TTyFileNameEdit;
    function HelpButton: TTyButton;
    property OnHelp: TNotifyEvent read FOnHelp write FOnHelp;
  end;

  { The printer setup dialog's form. }
  TTyPrinterSetupForm = class(TTyPrinterForm)
  protected
    procedure BuildContent; override;
    procedure Layout; override;
  public
    procedure WriteTo(ADialog: TTyCustomPrinterSetupDialog);
  end;

  { The page setup dialog's form. Margins are shown in millimetres or inches (DisplayUnits) and
    kept in that unit. }
  TTyPageSetupForm = class(TTyPrinterForm)
  private
    FOptions: TPageSetupDialogOptions;
    FUnits: TPageMeasureUnits;
    FMarginsHead, FPreviewHead: TTyDivider;
    FMarginLabels: array[TTyPageSide] of TTyLabel;
    FMarginEdits: array[TTyPageSide] of TTyFloatSpinEdit;
    FMinMargins: TTyPageMargins;
    FUserMinMargins: TTyPageMargins;
    FHasUserMin: Boolean;
    FUserMinLandscape: Boolean;   // the orientation FUserMinMargins were given for
    FPreview: TTyPagePreview;
    FSizeValue: TTyLabel;
    FHelpBtn, FPrinterBtn: TTyButton;
    FOnHelp: TNotifyEvent;
    { The last paper size the printer would tell, portrait, in inches; 0 before there was one. }
    FKnownW, FKnownH: Double;
    { The chosen paper's size in inches turned to the chosen orientation: the last one known when
      the printer cannot say (LCL's TframePageSetup.UpdatePageSize). False when none ever was. }
    function PaperInches(out AWidth, AHeight: Double): Boolean;
    procedure MarginChange(Sender: TObject);
    procedure HelpClick(Sender: TObject);
    procedure PrinterClick(Sender: TObject);
    function UnitScale: Double;
    procedure ApplyMarginLimits;
  protected
    procedure BuildContent; override;
    procedure BuildExtraButtons; override;
    procedure Layout; override;
    procedure SetupChanged; override;
  public
    { Turning the page turns the margins with it, as LCL's page setup does. }
    procedure SelectOrientation(AOrientation: TPrinterOrientation); override;
    { LCL's TPageSetupDialog values. The margins count only under psoMargins, the minimum
      margins only under psoMinMargins; both are in hundredths of a millimetre or thousandths of
      an inch, as AUnits says (pmDefault: the locale's). }
    procedure Configure(AOptions: TPageSetupDialogOptions; AUnits: TPageMeasureUnits;
      AMarginLeft, AMarginTop, AMarginRight, AMarginBottom,
      AMinLeft, AMinTop, AMinRight, AMinBottom: Integer);
    procedure WriteTo(ADialog: TTyCustomPageSetupDialog);
    { The Printer... button: the printer setup form, whose choice the form takes over. }
    procedure ChoosePrinter;
    function DisplayUnits: TPageMeasureUnits;
    function MarginValue(ASide: TTyPageSide): Double;
    procedure SetMarginValue(ASide: TTyPageSide; AValue: Double);
    function MarginEdit(ASide: TTyPageSide): TTyFloatSpinEdit;
    function MinMargin(ASide: TTyPageSide): Double;
    { How wide a margin box has to be to show any margin whole -- three digits and a decimal in
      millimetres, two and two in inches -- whichever digit its font draws widest. }
    function MarginFieldWidth: Integer;
    { The page in display units, turned to the chosen orientation. }
    function PageWidth: Double;
    function PageHeight: Double;
    function Preview: TTyPagePreview;
    function SizeText: string;
    function HelpButton: TTyButton;
    function PrinterButton: TTyButton;
    property OnHelp: TNotifyEvent read FOnHelp write FOnHelp;
  end;

  { TTyCustomPrintDialog: LCL's TPrintDialog. Execute shows the form and, on Print, selects the
    chosen printer, gives it the number of copies and -- under poPrintToFile -- the file to
    print into (Printer.FileName, '' when the box is not ticked). }
  TTyCustomPrintDialog = class(TTyComponent)
  private
    FTitle: TCaption;
    FCollate: Boolean;
    FCopies: Integer;
    FFromPage, FToPage, FMinPage, FMaxPage: Integer;
    FOptions: TPrintDialogOptions;
    FPrintRange: TPrintRange;
    FPrintToFile: Boolean;
    FFileName: string;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
    FOnHelpClicked: TNotifyEvent;
    procedure FormHelp(Sender: TObject);
  protected
    { There is no printer: Execute answers False without showing anything, after a warning
      under poWarning (VCL's PD_NOWARNING the other way round). }
    procedure DoNoPrinter; virtual;
    procedure ShowNoPrinterWarning; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    { The form Execute would show, seeded and wired, not shown. The caller frees it. }
    function BuildForm: TTyPrintForm;
    function Execute: Boolean; virtual;
    { The Help button (poHelp) was clicked. Fires OnHelpClicked. }
    procedure HelpClicked; virtual;
    property Title: TCaption read FTitle write FTitle;
    property Collate: Boolean read FCollate write FCollate default False;
    property Copies: Integer read FCopies write FCopies default 1;
    property FromPage: Integer read FFromPage write FFromPage default 0;
    property MinPage: Integer read FMinPage write FMinPage default 0;
    property MaxPage: Integer read FMaxPage write FMaxPage default 0;
    { poPrintToFile shows the Print to file box, poDisablePrintToFile greys it; poPageNums allows
      a page range and the current page, poSelection the selection; poHelp shows Help;
      poWarning warns when there is no printer. poBeforeBeginDoc has no effect here. }
    property Options: TPrintDialogOptions read FOptions write FOptions default [];
    property PrintToFile: Boolean read FPrintToFile write FPrintToFile default False;
    property PrintRange: TPrintRange read FPrintRange write FPrintRange default prAllPages;
    property ToPage: Integer read FToPage write FToPage default 0;
    { The file Print to file writes into; the dialog asks for it when the box is ticked. }
    property FileName: string read FFileName write FFileName;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
    property OnHelpClicked: TNotifyEvent read FOnHelpClicked write FOnHelpClicked;
  end;

  TTyPrintDialog = class(TTyCustomPrintDialog)
  published
    property Version;
    property Title;
    property Collate;
    property Copies;
    property FromPage;
    property MinPage;
    property MaxPage;
    property Options;
    property PrintToFile;
    property PrintRange;
    property ToPage;
    property FileName;
    property OnShow;
    property OnClose;
    property OnCanClose;
    property OnHelpClicked;
  end;

  { TTyCustomPrinterSetupDialog: LCL's TPrinterSetupDialog -- the printer, its paper and tray,
    the orientation. OK writes them to the printer. }
  TTyCustomPrinterSetupDialog = class(TTyComponent)
  private
    FTitle: TCaption;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
  public
    function BuildForm: TTyPrinterSetupForm;
    { False without showing anything when there is no printer, as LCL's. }
    function Execute: Boolean; virtual;
    property Title: TCaption read FTitle write FTitle;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
  end;

  TTyPrinterSetupDialog = class(TTyCustomPrinterSetupDialog)
  published
    property Version;
    property Title;
    property OnShow;
    property OnClose;
    property OnCanClose;
  end;

  { Draws the inside of the preview's sheet: the margins at AMarginRect, the text between them. }
  TTyPageSetupDrawPageEvent = procedure(Sender: TObject; ACanvas: TCanvas;
    const APageRect, AMarginRect: TRect) of object;

  { TTyCustomPageSetupDialog: LCL's (and VCL's) TPageSetupDialog -- paper, tray, orientation,
    margins and a preview. The margins and the page size are in hundredths of a millimetre or
    thousandths of an inch, as Units says; with pmDefault, the locale decides, and Units says
    which it was after OK. }
  TTyCustomPageSetupDialog = class(TTyComponent)
  private
    FTitle: TCaption;
    FMarginLeft, FMarginTop, FMarginRight, FMarginBottom: Integer;
    FMinMarginLeft, FMinMarginTop, FMinMarginRight, FMinMarginBottom: Integer;
    FOptions: TPageSetupDialogOptions;
    FPageWidth, FPageHeight: Integer;
    FUnits: TPageMeasureUnits;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
    FOnHelpClicked: TNotifyEvent;
    FOnDrawPage: TTyPageSetupDrawPageEvent;
    procedure FormHelp(Sender: TObject);
  protected
    procedure DoNoPrinter; virtual;
    procedure ShowNoPrinterWarning; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    function BuildForm: TTyPageSetupForm;
    function Execute: Boolean; virtual;
    { VCL's GetDefaults: the page size and the margins the dialog would start with, without
      showing it. False when there is no printer. }
    function GetDefaults: Boolean;
    procedure HelpClicked; virtual;
    { The preview's own drawing of the inside of the sheet, for an OnDrawPage handler that draws
      on top of it. }
    procedure DrawDefaultPage(ACanvas: TCanvas; const APageRect, AMarginRect: TRect);
    property Title: TCaption read FTitle write FTitle;
    property MarginLeft: Integer read FMarginLeft write FMarginLeft default cDefaultPageSetupMargin;
    property MarginTop: Integer read FMarginTop write FMarginTop default cDefaultPageSetupMargin;
    property MarginRight: Integer read FMarginRight write FMarginRight default cDefaultPageSetupMargin;
    property MarginBottom: Integer read FMarginBottom write FMarginBottom default cDefaultPageSetupMargin;
    property MinMarginLeft: Integer read FMinMarginLeft write FMinMarginLeft default cDefaultPageSetupMinMargin;
    property MinMarginTop: Integer read FMinMarginTop write FMinMarginTop default cDefaultPageSetupMinMargin;
    property MinMarginRight: Integer read FMinMarginRight write FMinMarginRight default cDefaultPageSetupMinMargin;
    property MinMarginBottom: Integer read FMinMarginBottom write FMinMarginBottom default cDefaultPageSetupMinMargin;
    { psoMargins: the four margins are where the dialog starts (else an inch). psoMinMargins:
      the MinMargin values are the smallest margins; psoDefaultMinMargins: what the printer
      cannot print on is. psoDisableMargins, psoDisableOrientation, psoDisablePaper and
      psoDisablePrinter grey those rows; psoDisablePagePainting leaves the sheet empty but for
      OnDrawPage; psoShowHelp shows Help; psoWarning warns when there is no printer.
      psoNoNetworkButton has no effect here. }
    property Options: TPageSetupDialogOptions read FOptions write FOptions
      default cDefaultPageSetupDialogOptions;
    property PageWidth: Integer read FPageWidth write FPageWidth default 0;
    property PageHeight: Integer read FPageHeight write FPageHeight default 0;
    property Units: TPageMeasureUnits read FUnits write FUnits default pmDefault;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
    property OnHelpClicked: TNotifyEvent read FOnHelpClicked write FOnHelpClicked;
    { Replaces the preview's margins and text (the sheet itself stays); DrawDefaultPage draws
      them for a handler that adds to them. }
    property OnDrawPage: TTyPageSetupDrawPageEvent read FOnDrawPage write FOnDrawPage;
  end;

  TTyPageSetupDialog = class(TTyCustomPageSetupDialog)
  published
    property Version;
    property Title;
    property MarginLeft;
    property MarginTop;
    property MarginRight;
    property MarginBottom;
    property MinMarginLeft;
    property MinMarginTop;
    property MinMarginRight;
    property MinMarginBottom;
    property Options;
    property PageWidth;
    property PageHeight;
    property Units;
    property OnShow;
    property OnClose;
    property OnCanClose;
    property OnHelpClicked;
    property OnDrawPage;
  end;

implementation

{ The Windows printer of the win32 widgetset (Printer4Lazarus' winprinters.inc): the one whose
  driver settings, collation and properties sheet the default TTyPrinterDriver can reach. }
{$IF DEFINED(MSWINDOWS) and not (DEFINED(LCLQt) or DEFINED(LCLQt5) or DEFINED(LCLQt6))}
  {$DEFINE TyWinPrinter}
{$ENDIF}

uses
  {$IFDEF TyWinPrinter}
  WinUtilPrn,
  {$ENDIF}
  tyControls.StrConsts, tyControls.Print.StrConsts;

const
  { Layout, in 96-PPI design pixels (TTyDialog.Px). }
  cGap        = 8;     // label to control, row to row
  cSectionGap = 14;    // above a section heading
  cColGap     = 28;    // between two columns
  cIndent     = 4;     // rows under a heading start this far in
  cHeadH      = 22;
  cLabelH     = 20;
  cLabelW     = 64;    // a label column, at the least
  cPrinterW   = 240;   // the printer box, at the least
  cPrinterCap = 420;   // and at the most, however long a printer's name
  cPaperW     = 170;
  cPaperCap   = 300;
  cButtonW    = 88;
  cCopiesW    = 64;
  cPageW      = 56;
  cMarginW    = 72;
  cPreviewW   = 150;
  cPreviewH   = 180;
  cFileW      = 240;
  { The margins without psoMargins: an inch, as Windows' page setup. }
  cDefaultMarginIn = 1.0;

type
  TComboAccess = class(TTyComboBox);
  TFloatAccess = class(TTyFloatSpinEdit);

{ ---------------------------------------------------------------------------- helpers }

function TyPrinterCount(APrinter: TPrinter): Integer;
begin
  Result := 0;
  if APrinter = nil then Exit;
  try
    Result := APrinter.Printers.Count;
  except
    Result := 0;
  end;
end;

function TyIsLandscape(AOrientation: TPrinterOrientation): Boolean;
begin
  Result := AOrientation in [poLandscape, poReverseLandscape];
end;

function TyReadPrintSetup(APrinter: TPrinter): TTyPrintSetup;
begin
  Result.PrinterIndex := -1;
  Result.PaperName := '';
  Result.BinName := '';
  Result.Orientation := poPortrait;
  if TyPrinterCount(APrinter) = 0 then Exit;
  Result.PrinterIndex := APrinter.PrinterIndex;
  try Result.PaperName := APrinter.PaperSize.PaperName; except Result.PaperName := ''; end;
  try Result.BinName := APrinter.BinName; except Result.BinName := ''; end;
  try Result.Orientation := APrinter.Orientation; except Result.Orientation := poPortrait; end;
end;

procedure TyApplyPrintSetup(APrinter: TPrinter; const ASetup: TTyPrintSetup);
begin
  if (ASetup.PrinterIndex < 0) or (ASetup.PrinterIndex >= TyPrinterCount(APrinter)) then Exit;
  TySelectPrinterKeepingSettings(APrinter, ASetup.PrinterIndex);
  if APrinter.Orientation <> ASetup.Orientation then
    APrinter.Orientation := ASetup.Orientation;
  try
    if (ASetup.PaperName <> '')
       and (APrinter.PaperSize.SupportedPapers.IndexOf(ASetup.PaperName) >= 0)
       and (APrinter.PaperSize.PaperName <> ASetup.PaperName) then
      APrinter.PaperSize.PaperName := ASetup.PaperName;
  except
    on EPrinter do ;   // a driver that lists a paper it then refuses: the paper stays
  end;
  try
    if (ASetup.BinName <> '') and (APrinter.SupportedBins.IndexOf(ASetup.BinName) >= 0)
       and (APrinter.BinName <> ASetup.BinName) then
      APrinter.BinName := ASetup.BinName;
  except
    on EPrinter do ;
  end;
end;

function TyPrinterHasNativeProperties(APrinter: TPrinter): Boolean;
begin
  Result := TyPrinterDriver.HasPropertiesSheet(APrinter);
end;

function TyShowNativePrinterProperties(APrinter: TPrinter): Boolean;
begin
  Result := TyPrinterDriver.ShowPropertiesSheet(APrinter);
end;

function TySystemUsesInches: Boolean;
{$IF DEFINED(MSWINDOWS)}
var
  buf: array[0..3] of WideChar;
begin
  buf[0] := #0;
  Result := (GetLocaleInfoW(LOCALE_USER_DEFAULT, LOCALE_IMEASURE, @buf[0], Length(buf)) > 0)
    and (buf[0] = '1');
end;
{$ELSE}
var
  v: string;
begin
  v := GetEnvironmentVariable('LC_ALL');
  if v = '' then v := GetEnvironmentVariable('LC_MEASUREMENT');
  if v = '' then v := GetEnvironmentVariable('LANG');
  Result := TyLocaleNameUsesInches(v);
end;
{$ENDIF}

function TyLocaleUsesInches: Boolean;
begin
  if Assigned(TyLocaleUsesInchesHook) then Result := TyLocaleUsesInchesHook()
  else Result := TySystemUsesInches;
end;

function TyPaperSizeInches(APrinter: TPrinter; const APaperName: string;
  AOrientation: TPrinterOrientation; out AWidth, AHeight: Double): Boolean;
var
  r: TPaperRect;
  w, h, t: Double;
begin
  AWidth := 0;
  AHeight := 0;
  Result := False;
  if (TyPrinterCount(APrinter) = 0) or (APaperName = '') then Exit;
  if (APrinter.XDPI <= 0) or (APrinter.YDPI <= 0) then Exit;
  try
    r := APrinter.PaperSize.PaperRectOf[APaperName];
  except
    Exit;
  end;
  w := (r.PhysicalRect.Right - r.PhysicalRect.Left) / APrinter.XDPI;
  h := (r.PhysicalRect.Bottom - r.PhysicalRect.Top) / APrinter.YDPI;
  if (w <= 0) or (h <= 0) then Exit;
  { The driver answers for the orientation it is in (Windows, the selected paper) or for
    portrait (any other): a sheet is portrait when it is taller than wide. }
  if w > h then
  begin
    t := w; w := h; h := t;
  end;
  if TyIsLandscape(AOrientation) then
  begin
    AWidth := h;
    AHeight := w;
  end
  else
  begin
    AWidth := w;
    AHeight := h;
  end;
  Result := True;
end;

function TyTurnMargins(const AMargins: TTyPageMargins; AToLandscape: Boolean): TTyPageMargins;
begin
  if AToLandscape then
  begin
    Result[tpsLeft] := AMargins[tpsTop];
    Result[tpsTop] := AMargins[tpsRight];
    Result[tpsRight] := AMargins[tpsBottom];
    Result[tpsBottom] := AMargins[tpsLeft];
  end
  else
  begin
    Result[tpsLeft] := AMargins[tpsBottom];
    Result[tpsTop] := AMargins[tpsLeft];
    Result[tpsRight] := AMargins[tpsTop];
    Result[tpsBottom] := AMargins[tpsRight];
  end;
end;

function TyPrinterMinMarginsInches(APrinter: TPrinter; AOrientation: TPrinterOrientation;
  out AMargins: TTyPageMargins): Boolean;
var
  r: TPaperRect;
  s: TTyPageSide;
  current: TPrinterOrientation;
begin
  for s := Low(TTyPageSide) to High(TTyPageSide) do AMargins[s] := 0;
  Result := False;
  if TyPrinterCount(APrinter) = 0 then Exit;
  if (APrinter.XDPI <= 0) or (APrinter.YDPI <= 0) then Exit;
  try
    r := APrinter.PaperSize.PaperRect;
    current := APrinter.Orientation;
  except
    Exit;
  end;
  if (r.PhysicalRect.Right <= r.PhysicalRect.Left) or (r.WorkRect.Right <= r.WorkRect.Left) then Exit;
  AMargins[tpsLeft] := Max(0, r.WorkRect.Left - r.PhysicalRect.Left) / APrinter.XDPI;
  AMargins[tpsTop] := Max(0, r.WorkRect.Top - r.PhysicalRect.Top) / APrinter.YDPI;
  AMargins[tpsRight] := Max(0, r.PhysicalRect.Right - r.WorkRect.Right) / APrinter.XDPI;
  AMargins[tpsBottom] := Max(0, r.PhysicalRect.Bottom - r.WorkRect.Bottom) / APrinter.YDPI;
  if TyIsLandscape(current) <> TyIsLandscape(AOrientation) then
    AMargins := TyTurnMargins(AMargins, TyIsLandscape(AOrientation));
  Result := True;
end;

function TyLocaleNameUsesInches(const ALocale: string): Boolean;
var
  p, e: Integer;
  t: string;
begin
  { language_TERRITORY.codeset@modifier: the territory is the letters after the underscore. }
  Result := False;
  p := Pos('_', ALocale);
  if p = 0 then Exit;
  e := p + 1;
  while (e <= Length(ALocale)) and (ALocale[e] in ['A'..'Z', 'a'..'z']) do Inc(e);
  t := UpperCase(Copy(ALocale, p + 1, e - p - 1));
  Result := (t = 'US') or (t = 'LR') or (t = 'MM');
end;

var
  GDriver: TTyPrinterDriver = nil;

{$IFDEF TyWinPrinter}
{ The DEVMODE LCL keeps for printer AIndex: TWinPrinter's settings live in it, and its
  DoSetPrinter fills it with the driver's defaults (UpdateDevMode). nil before the printer was
  ever selected. }
function WinDevice(APrinter: TPrinter; AIndex: Integer): TPrinterDevice;
begin
  Result := nil;
  if (APrinter is TWinPrinter) and (AIndex >= 0) and (AIndex < TyPrinterCount(APrinter)) then
    Result := TPrinterDevice(APrinter.Printers.Objects[AIndex]);
end;

{ The selected printer's device context was made from the DEVMODE that was there; setting the
  copies to what they are makes TWinPrinter drop it (ClearDC), and the next use makes one from
  the DEVMODE as it is now. }
procedure WinDropContext(APrinter: TPrinter);
begin
  APrinter.Copies := APrinter.Copies;
end;
{$ENDIF}

function TTyPrinterDriver.SaveSettings(APrinter: TPrinter; AIndex: Integer;
  out ASettings: TBytes): Boolean;
{$IFDEF TyWinPrinter}
var
  d: TPrinterDevice;
{$ENDIF}
begin
  ASettings := nil;
  Result := False;
  {$IFDEF TyWinPrinter}
  d := WinDevice(APrinter, AIndex);
  if (d = nil) or (d.DevModeW = nil) or (d.DevModeSize <= 0) then Exit;
  SetLength(ASettings, d.DevModeSize);
  Move(d.DevModeW^, ASettings[0], d.DevModeSize);
  Result := True;
  {$ENDIF}
end;

procedure TTyPrinterDriver.RestoreSettings(APrinter: TPrinter; AIndex: Integer;
  const ASettings: TBytes);
{$IFDEF TyWinPrinter}
var
  d: TPrinterDevice;
{$ENDIF}
begin
  {$IFDEF TyWinPrinter}
  d := WinDevice(APrinter, AIndex);
  if (d = nil) or (Length(ASettings) = 0) then Exit;
  if d.DevModeSize <> Length(ASettings) then
  begin
    ReallocMem(d.DevModeW, Length(ASettings));
    d.DevModeSize := Length(ASettings);
  end;
  Move(ASettings[0], d.DevModeW^, Length(ASettings));
  if AIndex = APrinter.PrinterIndex then WinDropContext(APrinter);
  {$ENDIF}
end;

function TTyPrinterDriver.SetCollate(APrinter: TPrinter; ACollate: Boolean): Boolean;
{$IFDEF TyWinPrinter}
var
  d: TPrinterDevice;
{$ENDIF}
begin
  Result := False;
  {$IFDEF TyWinPrinter}
  if TyPrinterCount(APrinter) = 0 then Exit;
  d := WinDevice(APrinter, APrinter.PrinterIndex);
  if (d = nil) or (d.DevModeW = nil) then Exit;
  { What LCL's own print dialog copies back from PrintDlgW's DEVMODE. }
  d.DevModeW^.dmFields := d.DevModeW^.dmFields or DM_COLLATE;
  if ACollate then d.DevModeW^.dmCollate := DMCOLLATE_TRUE
  else d.DevModeW^.dmCollate := DMCOLLATE_FALSE;
  WinDropContext(APrinter);
  Result := True;
  {$ENDIF}
end;

function TTyPrinterDriver.PrintsToFile(APrinter: TPrinter): Boolean;
begin
  { TWinPrinter hands Printer.FileName to StartDoc and TCUPSPrinter copies its output there;
    the Qt and Cocoa printers never read it. }
  {$IF DEFINED(LCLQt) or DEFINED(LCLQt5) or DEFINED(LCLQt6) or DEFINED(LCLCocoa) or DEFINED(LCLCarbon)}
  Result := False;
  {$ELSE}
  Result := True;
  {$ENDIF}
end;

function TTyPrinterDriver.HasPropertiesSheet(APrinter: TPrinter): Boolean;
begin
  {$IFDEF TyWinPrinter}
  Result := (APrinter is TWinPrinter) and (TyPrinterCount(APrinter) > 0);
  {$ELSE}
  Result := False;
  {$ENDIF}
end;

function TTyPrinterDriver.ShowPropertiesSheet(APrinter: TPrinter): Boolean;
begin
  Result := HasPropertiesSheet(APrinter);
  {$IFDEF TyWinPrinter}
  if Result then TWinPrinter(APrinter).AdvancedProperties;
  {$ENDIF}
end;

function TyPrinterDriver: TTyPrinterDriver;
begin
  if GDriver = nil then GDriver := TTyPrinterDriver.Create;
  Result := GDriver;
end;

function TySetPrinterDriver(ADriver: TTyPrinterDriver): TTyPrinterDriver;
begin
  Result := GDriver;
  GDriver := ADriver;
end;

procedure TySelectPrinterKeepingSettings(APrinter: TPrinter; AIndex: Integer);
var
  kept: TBytes;
  has: Boolean;
begin
  if (AIndex < 0) or (AIndex >= TyPrinterCount(APrinter)) or (APrinter.PrinterIndex = AIndex) then Exit;
  has := TyPrinterDriver.SaveSettings(APrinter, AIndex, kept);
  APrinter.PrinterIndex := AIndex;
  if has then TyPrinterDriver.RestoreSettings(APrinter, AIndex, kept);
end;

function FormatLength(AValue: Double; AUnits: TPageMeasureUnits): string;
begin
  if AUnits = pmInches then Result := FormatFloat('0.##', AValue)
  else Result := FormatFloat('0.#', AValue);
end;

{ ---------------------------------------------------------------------------- TTyPagePreview }

constructor TTyPagePreview.Create(AOwner: TComponent);
var
  s: TTyPageSide;
begin
  inherited Create(AOwner);
  FDrawContent := True;
  FPageW := 8.27;
  FPageH := 11.69;
  for s := Low(TTyPageSide) to High(TTyPageSide) do FMargins[s] := 1;
  SetInitialBounds(0, 0, cPreviewW, cPreviewH);
end;

function TTyPagePreview.GetStyleTypeKey: string;
begin
  { Borrowed: the preview is a picture on the dialog's surface, like a label. }
  Result := 'TyLabel';
end;

procedure TTyPagePreview.SetPage(APageW, APageH: Double; const AMargins: TTyPageMargins);
begin
  FPageW := APageW;
  FPageH := APageH;
  FMargins := AMargins;
  Invalidate;
end;

function TTyPagePreview.PageRect: TRect;
var
  pad, availW, availH, w, h: Integer;
begin
  pad := MulDiv(8, Font.PixelsPerInch, 96);
  availW := Max(1, ClientWidth - 2 * pad);
  availH := Max(1, ClientHeight - 2 * pad);
  if (FPageW <= 0) or (FPageH <= 0) then
  begin
    w := availW;
    h := availH;
  end
  else if FPageW / FPageH > availW / availH then
  begin
    w := availW;
    h := Max(1, Round(availW * FPageH / FPageW));
  end
  else
  begin
    h := availH;
    w := Max(1, Round(availH * FPageW / FPageH));
  end;
  Result.Left := (ClientWidth - w) div 2;
  Result.Top := (ClientHeight - h) div 2;
  Result.Right := Result.Left + w;
  Result.Bottom := Result.Top + h;
end;

function TTyPagePreview.MarginRect: TRect;
var
  pr: TRect;
  sx, sy: Double;
begin
  pr := PageRect;
  Result := pr;
  if (FPageW <= 0) or (FPageH <= 0) then Exit;
  sx := (pr.Right - pr.Left) / FPageW;
  sy := (pr.Bottom - pr.Top) / FPageH;
  Result.Left := pr.Left + Round(FMargins[tpsLeft] * sx);
  Result.Top := pr.Top + Round(FMargins[tpsTop] * sy);
  Result.Right := pr.Right - Round(FMargins[tpsRight] * sx);
  Result.Bottom := pr.Bottom - Round(FMargins[tpsBottom] * sy);
  if Result.Right < Result.Left then Result.Right := Result.Left;
  if Result.Bottom < Result.Top then Result.Bottom := Result.Top;
end;

procedure TTyPagePreview.DrawContent(ACanvas: TCanvas; const APageRect, AMarginRect: TRect);
var
  P: TTyPainter;
  ink, guide: TTyColor;
  f: TTyFill;
  y, pitch, thick, lineEnd, n: Integer;

  procedure Line(AX1, AY, AX2: Integer; AColor: TTyColor);
  begin
    f.Color := AColor;
    P.FillBackground(Rect(AX1, AY, AX2, AY + thick), f, 0);
  end;

begin
  if (AMarginRect.Right <= AMarginRect.Left) or (AMarginRect.Bottom <= AMarginRect.Top) then Exit;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, Rect(0, 0, Width, Height), Font.PixelsPerInch);
    f := Default(TTyFill);
    f.Kind := tfkSolid;
    ink := StyleColor('--paper-ink', TyRGB(0, 0, 0));
    ink := TyRGBA(TyRedOf(ink), TyGreenOf(ink), TyBlueOf(ink), 56);
    guide := StyleColor('--accent', TyRGB(59, 130, 246));
    guide := TyRGBA(TyRedOf(guide), TyGreenOf(guide), TyBlueOf(guide), 200);
    { Lines of text: a few pixels apart whatever the sheet's size, every fifth one short, the
      end of a paragraph; a pixel in from the margins, which are drawn over them. }
    thick := Max(1, P.Scale(2));
    pitch := Max(thick + 3, P.Scale(6));
    y := AMarginRect.Top + pitch div 2;
    n := 0;
    while y + thick < AMarginRect.Bottom - 1 do
    begin
      Inc(n);
      lineEnd := AMarginRect.Right - 2;
      if n mod 5 = 0 then lineEnd := AMarginRect.Left + (AMarginRect.Right - AMarginRect.Left) * 3 div 5;
      Line(AMarginRect.Left + 2, y, lineEnd, ink);
      Inc(y, pitch);
    end;
    { The margins: whole-pixel lines round the printed area, so they stay sharp at 100 %. }
    thick := Max(1, P.Scale(1));
    Line(AMarginRect.Left, AMarginRect.Top, AMarginRect.Right, guide);
    Line(AMarginRect.Left, AMarginRect.Bottom - thick, AMarginRect.Right, guide);
    f.Color := guide;
    P.FillBackground(Rect(AMarginRect.Left, AMarginRect.Top + thick, AMarginRect.Left + thick,
      AMarginRect.Bottom - thick), f, 0);
    P.FillBackground(Rect(AMarginRect.Right - thick, AMarginRect.Top + thick, AMarginRect.Right,
      AMarginRect.Bottom - thick), f, 0);
    P.EndPaint;
  finally
    P.Free;
  end;
end;

procedure TTyPagePreview.Paint;
begin
  RenderTo(Canvas);
end;

procedure TTyPagePreview.RenderTo(ACanvas: TCanvas);
var
  P: TTyPainter;
  f: TTyFill;
  pr, mr: TRect;
  paper, border, shade: TTyColor;
begin
  pr := PageRect;
  mr := MarginRect;
  P := TTyPainter.Create;
  try
    P.BeginPaint(ACanvas, Rect(0, 0, Width, Height), Font.PixelsPerInch);
    paper := StyleColor('--paper', TyRGB(255, 255, 255));
    border := StyleColor('--border', TyRGB(209, 213, 219));
    shade := StyleColor('--paper-ink', TyRGB(0, 0, 0));
    shade := TyRGBA(TyRedOf(shade), TyGreenOf(shade), TyBlueOf(shade), 46);
    P.DropShadow(pr, 0, shade, 4, Point(2, 2));
    f := Default(TTyFill);
    f.Kind := tfkSolid;
    f.Color := paper;
    P.FillBackground(pr, f, 0);
    P.StrokeBorder(pr, 0, 1, border);
    P.EndPaint;
  finally
    P.Free;
  end;
  if FDrawContent and not ((FDialog <> nil) and Assigned(FDialog.OnDrawPage)) then
    DrawContent(ACanvas, pr, mr);
  if (FDialog <> nil) and Assigned(FDialog.OnDrawPage) then
    FDialog.OnDrawPage(FDialog, ACanvas, pr, mr);
end;

{ ---------------------------------------------------------------------------- TTyPrinterForm }

constructor TTyPrinterForm.CreateFor(AOwner: TComponent; APrinter: TPrinter);
begin
  inherited CreateNew(AOwner, 0);
  if APrinter = nil then APrinter := Printers.Printer;
  FTarget := APrinter;
  FOriginal := TyReadPrintSetup(FTarget);
  FSetup := FOriginal;
  if FOriginal.PrinterIndex >= 0 then KeepSettings(FOriginal.PrinterIndex);
  BeginSeed;
  try
    BuildContent;
    AddButton(OkCaption, mrOK, True, False);
    AddButton(rsMsgBtnCancel, mrCancel, False, True);
    BuildExtraButtons;
    FillPrinters;
    SetupChanged;
  finally
    EndSeed;
  end;
  Layout;
end;

destructor TTyPrinterForm.Destroy;
begin
  if not FApplied then RestorePrinter;
  inherited Destroy;
end;

function TTyPrinterForm.OkCaption: string;
begin
  Result := rsMsgBtnOK;
end;

procedure TTyPrinterForm.BuildExtraButtons;
begin
end;

function TTyPrinterForm.Seeding: Boolean;
begin
  Result := FSeeding > 0;
end;

procedure TTyPrinterForm.BeginSeed;
begin
  Inc(FSeeding);
end;

procedure TTyPrinterForm.EndSeed;
begin
  Dec(FSeeding);
end;

function TTyPrinterForm.MkLabel(const ACaption: string): TTyLabel;
begin
  Result := TTyLabel.Create(Self);
  Result.Parent := Self;
  Result.Caption := ACaption;
  Result.SetBounds(0, 0, Px(cLabelW), Px(cLabelH));
end;

function TTyPrinterForm.MkHead(const ACaption: string): TTyDivider;
begin
  Result := TTyDivider.Create(Self);
  Result.Parent := Self;
  Result.Caption := ACaption;
  Result.SetBounds(0, 0, Px(cPrinterW), Px(cHeadH));
end;

function TTyPrinterForm.MkCombo: TTyComboBox;
begin
  Result := TTyComboBox.Create(Self);
  Result.Parent := Self;
  Result.Style := csDropDownList;
  Result.SetBounds(0, 0, Px(cPaperW), Px(TyDlgEditH));
end;

function TTyPrinterForm.MkCheck(const ACaption: string): TTyCheckBox;
begin
  Result := TTyCheckBox.Create(Self);
  Result.Parent := Self;
  Result.Caption := ACaption;
  Result.SetBounds(0, 0, Px(120), Px(22));
end;

function TTyPrinterForm.MkRadio(const ACaption: string; AGroup: Integer): TTyRadioButton;
begin
  Result := TTyRadioButton.Create(Self);
  Result.Parent := Self;
  Result.GroupIndex := AGroup;
  Result.Caption := ACaption;
  Result.SetBounds(0, 0, Px(120), Px(22));
end;

function TTyPrinterForm.MkSpin(AMin, AMax: Integer): TTySpinEdit;
begin
  Result := TTySpinEdit.Create(Self);
  Result.Parent := Self;
  Result.MinValue := AMin;
  Result.MaxValue := AMax;
  Result.SetBounds(0, 0, Px(cPageW), Px(TyDlgEditH));
end;

function TTyPrinterForm.MkButton(const ACaption: string): TTyButton;
begin
  Result := TTyButton.Create(Self);
  Result.Parent := Self;
  Result.Caption := ACaption;
  SizeButton(Result, cButtonW);
end;

procedure TTyPrinterForm.SizeButton(AButton: TTyButton; ADesigned: Integer);
begin
  AButton.SetBounds(AButton.Left, AButton.Top, WidthToShow(AButton, ADesigned),
    Max(Px(TyDlgEditH), AButton.ComfortableHeight));
end;

function TTyPrinterForm.LabelColumn(const ALabels: array of TTyLabel; ADesigned: Integer): Integer;
var
  i: Integer;
begin
  Result := Px(ADesigned);
  for i := Low(ALabels) to High(ALabels) do
    if (ALabels[i] <> nil) and ALabels[i].Visible then
      Result := Max(Result, WidthToShow(ALabels[i], ADesigned));
end;

function TTyPrinterForm.ComboWidth(ACombo: TTyComboBox; ADesigned, ACap: Integer): Integer;
var
  i: Integer;
begin
  Result := Px(ADesigned);
  for i := 0 to ACombo.Items.Count - 1 do
    Result := Max(Result, TComboAccess(ACombo).FieldWidthFor(ACombo.Items[i]));
  Result := Min(Result, Max(Px(ADesigned), Px(ACap)));
end;

function TTyPrinterForm.PlaceRow(ALabel: TControl; AControl: TControl; AX, AY, ALabelW,
  AControlW: Integer): Integer;
var
  rowH, cx, ch, lh: Integer;
begin
  cx := AX;
  lh := 0;
  if ALabel <> nil then
  begin
    ALabel.SetBounds(AX, AY, ALabelW, Px(cLabelH));
    lh := ALabel.Height;
    cx := AX + ALabelW + Px(cGap);
  end;
  ch := Px(TyDlgEditH);
  if AControl is TTyButton then ch := Max(ch, TTyButton(AControl).ComfortableHeight)
  else if AControl is TTyLabel then ch := Px(cLabelH)
  else if (AControl is TTyCheckBox) or (AControl is TTyRadioButton) then ch := Px(22);
  AControl.SetBounds(cx, AY, AControlW, ch);
  rowH := Max(AControl.Height, lh);
  AControl.Top := AY + (rowH - AControl.Height) div 2;
  if ALabel <> nil then ALabel.Top := AY + (rowH - lh) div 2;
  Result := AY + rowH + Px(cGap);
end;

function TTyPrinterForm.PlaceHead(AHead: TTyDivider; AX, AY, AW: Integer): Integer;
begin
  AHead.SetBounds(AX, AY, AW, Px(cHeadH));
  Result := AHead.Top + AHead.Height + Px(cGap) div 2;
end;

function TTyPrinterForm.ContentLeft: Integer;
begin
  Result := ContentRect.Left + Px(TyDlgPad);
end;

function TTyPrinterForm.ContentTop: Integer;
begin
  Result := ContentRect.Top + Px(TyDlgPad);
end;

procedure TTyPrinterForm.FitToContent;
var
  i, right, bottom: Integer;
  c: TControl;
begin
  right := ContentLeft;
  bottom := ContentTop;
  for i := 0 to ControlCount - 1 do
  begin
    c := Controls[i];
    if (not c.Visible) or (c.Align <> alNone) then Continue;
    right := Max(right, c.Left + c.Width);
    bottom := Max(bottom, c.Top + c.Height);
  end;
  AutoSizeToContent(right - ContentLeft, bottom - ContentTop + Px(TyDlgPad));
end;

procedure TTyPrinterForm.BuildPrinterPart(AWithProperties: Boolean);
begin
  FPrinterHead := MkHead(rsPrnPrinterSection);
  FNameLabel := MkLabel(rsPrnName);
  FPrinterCombo := MkCombo;
  FPrinterCombo.OnChange := @PrinterComboChange;
  FStatusLabel := MkLabel(rsPrnStatus);
  FStatusValue := MkLabel('');
  FTypeLabel := MkLabel(rsPrnType);
  FTypeValue := MkLabel('');
  if AWithProperties then
  begin
    FPropertiesBtn := MkButton(rsPrnProperties);
    FPropertiesBtn.OnClick := @PropertiesClick;
  end;
end;

procedure TTyPrinterForm.BuildPaperPart;
begin
  FPaperHead := MkHead(rsPrnPaperSection);
  FSizeLabel := MkLabel(rsPrnPaperSize);
  FPaperCombo := MkCombo;
  FPaperCombo.OnChange := @PaperComboChange;
  FSourceLabel := MkLabel(rsPrnPaperSource);
  FBinCombo := MkCombo;
  FBinCombo.OnChange := @BinComboChange;
end;

procedure TTyPrinterForm.BuildOrientationPart;
begin
  FOrientationHead := MkHead(rsPrnOrientationSection);
  FPortrait := MkRadio(rsPrnPortrait, 2);
  FPortrait.OnClick := @OrientationClick;
  FLandscape := MkRadio(rsPrnLandscape, 2);
  FLandscape.OnClick := @OrientationClick;
end;

function TTyPrinterForm.LayoutPrinterPart(AX, AY, AWidth, ALabelW: Integer): Integer;
var
  lw, cw, y, x: Integer;
begin
  y := PlaceHead(FPrinterHead, AX, AY, AWidth);
  x := AX + Px(cIndent);
  lw := ALabelW;
  cw := ComboWidth(FPrinterCombo, cPrinterW, cPrinterCap);
  y := PlaceRow(FNameLabel, FPrinterCombo, x, y, lw, cw);
  if (FPropertiesBtn <> nil) and FPropertiesBtn.Visible then
  begin
    SizeButton(FPropertiesBtn, cButtonW);
    FPropertiesBtn.Left := FPrinterCombo.Left + FPrinterCombo.Width + Px(cGap);
    FPropertiesBtn.Top := FPrinterCombo.Top + (FPrinterCombo.Height - FPropertiesBtn.Height) div 2;
    if FPropertiesBtn.Top + FPropertiesBtn.Height + Px(cGap) > y then
      y := FPropertiesBtn.Top + FPropertiesBtn.Height + Px(cGap);
  end;
  y := PlaceRow(FStatusLabel, FStatusValue, x, y, lw, WidthToShow(FStatusValue, cPrinterW));
  y := PlaceRow(FTypeLabel, FTypeValue, x, y, lw, WidthToShow(FTypeValue, cPrinterW));
  Result := y;
end;

procedure TTyPrinterForm.FillPrinters;
var
  i: Integer;
begin
  if FPrinterCombo = nil then Exit;
  BeginSeed;
  try
    FPrinterCombo.Items.Clear;
    for i := 0 to TyPrinterCount(FTarget) - 1 do
      FPrinterCombo.Items.Add(FTarget.Printers[i]);
    FPrinterCombo.ItemIndex := FSetup.PrinterIndex;
    FPrinterCombo.Enabled := (FPrinterCombo.Items.Count > 0) and not FPrinterLocked;
  finally
    EndSeed;
  end;
end;

procedure TTyPrinterForm.ShowPrinterInfo;
var
  s: string;
begin
  if FStatusValue = nil then Exit;
  if TyPrinterCount(FTarget) = 0 then
  begin
    FStatusValue.Caption := rsPrnNoPrinter;
    FTypeValue.Caption := '';
  end
  else
  begin
    case FTarget.PrinterState of
      psReady: s := rsPrnStateReady;
      psPrinting: s := rsPrnStatePrinting;
      psStopped: s := rsPrnStateStopped;
    else
      s := rsPrnStateUnknown;
    end;
    if not FTarget.CanPrint then s := s + ', ' + rsPrnStateRejecting;
    FStatusValue.Caption := s;
    if FTarget.PrinterType = ptNetWork then FTypeValue.Caption := rsPrnTypeNetwork
    else FTypeValue.Caption := rsPrnTypeLocal;
  end;
  if FPropertiesBtn <> nil then
    FPropertiesBtn.Enabled := TyPrinterCount(FTarget) > 0;
end;

procedure TTyPrinterForm.FillPapers;
var
  papers, bins: TStrings;
begin
  if FPaperCombo = nil then Exit;
  BeginSeed;
  try
    FPaperCombo.Items.Clear;
    FBinCombo.Items.Clear;
    if TyPrinterCount(FTarget) > 0 then
    begin
      try
        papers := FTarget.PaperSize.SupportedPapers;
        FPaperCombo.Items.Assign(papers);
      except
        FPaperCombo.Items.Clear;
      end;
      try
        bins := FTarget.SupportedBins;
        FBinCombo.Items.Assign(bins);
      except
        FBinCombo.Items.Clear;
      end;
    end;
    FPaperCombo.ItemIndex := FPaperCombo.Items.IndexOf(FSetup.PaperName);
    FBinCombo.ItemIndex := FBinCombo.Items.IndexOf(FSetup.BinName);
    FPaperCombo.Enabled := (FPaperCombo.Items.Count > 0) and not FPaperLocked;
    FBinCombo.Enabled := (FBinCombo.Items.Count > 0) and not FPaperLocked;
  finally
    EndSeed;
  end;
end;

procedure TTyPrinterForm.ShowOrientation;
begin
  if FPortrait = nil then Exit;
  BeginSeed;
  try
    FLandscape.Checked := TyIsLandscape(FSetup.Orientation);
    FPortrait.Checked := not FLandscape.Checked;
  finally
    EndSeed;
  end;
end;

procedure TTyPrinterForm.SetupChanged;
begin
  ShowPrinterInfo;
  FillPapers;
  ShowOrientation;
end;

procedure TTyPrinterForm.KeepSettings(AIndex: Integer);
var
  i: Integer;
  st: TBytes;
begin
  for i := 0 to High(FKept) do
    if FKept[i].Index = AIndex then Exit;
  if not TyPrinterDriver.SaveSettings(FTarget, AIndex, st) then Exit;
  SetLength(FKept, Length(FKept) + 1);
  FKept[High(FKept)].Index := AIndex;
  FKept[High(FKept)].Settings := st;
end;

procedure TTyPrinterForm.AdoptKept(AForm: TTyPrinterForm);
var
  i, j: Integer;
  found: Boolean;
begin
  for i := 0 to High(AForm.FKept) do
  begin
    found := False;
    for j := 0 to High(FKept) do
      if FKept[j].Index = AForm.FKept[i].Index then found := True;
    if not found then
    begin
      SetLength(FKept, Length(FKept) + 1);
      FKept[High(FKept)] := AForm.FKept[i];
    end;
  end;
  FTouched := FTouched or AForm.FTouched;
end;

procedure TTyPrinterForm.ReopenPrinter(AIndex: Integer);
var
  st: TBytes;
  has: Boolean;
begin
  { TPrinter.Refresh lists the printers again and opens the selected one -- the index the
    failed selection never moved from. }
  has := TyPrinterDriver.SaveSettings(FTarget, AIndex, st);
  try
    FTarget.Refresh;
    if FTarget.PrinterIndex <> AIndex then FTarget.PrinterIndex := AIndex;
  except
    on EPrinter do ;
  end;
  if has then TyPrinterDriver.RestoreSettings(FTarget, AIndex, st);
end;

procedure TTyPrinterForm.SelectPrinter(AIndex: Integer);
var
  keepPaper, pickedName: string;
  keepOrientation: TPrinterOrientation;
  was: Integer;
begin
  if (AIndex < 0) or (AIndex >= TyPrinterCount(FTarget)) or (AIndex = FSetup.PrinterIndex) then Exit;
  keepPaper := FSetup.PaperName;
  keepOrientation := FSetup.Orientation;
  was := FSetup.PrinterIndex;
  pickedName := FTarget.Printers[AIndex];
  KeepSettings(AIndex);
  try
    TySelectPrinterKeepingSettings(FTarget, AIndex);
  except
    on E: EPrinter do
    begin
      { A printer the system lists but cannot open (offline, a share that is gone): said, and
        the form stays on the printer it was on. }
      if was >= 0 then ReopenPrinter(was);
      if (FPrinterCombo <> nil) and (FPrinterCombo.ItemIndex <> was) then
      begin
        BeginSeed;
        try
          FPrinterCombo.ItemIndex := was;
        finally
          EndSeed;
        end;
      end;
      ShowPrinterError(Format(rsPrnCannotUse, [pickedName, E.Message]));
      Exit;
    end;
  end;
  FTouched := True;
  FSetup := TyReadPrintSetup(FTarget);
  { The paper the user had stays when the new printer has it; the tray is the new printer's
    own, trays are no two printers' the same. The orientation is the user's. }
  try
    if FTarget.PaperSize.SupportedPapers.IndexOf(keepPaper) >= 0 then
      FSetup.PaperName := keepPaper;
  except
  end;
  FSetup.Orientation := keepOrientation;
  if (FPrinterCombo <> nil) and (FPrinterCombo.ItemIndex <> AIndex) then
  begin
    BeginSeed;
    try
      FPrinterCombo.ItemIndex := AIndex;
    finally
      EndSeed;
    end;
  end;
  SetupChanged;
  Layout;
end;

procedure TTyPrinterForm.SelectPaper(const AName: string);
begin
  FSetup.PaperName := AName;
  if (FPaperCombo <> nil) and (FPaperCombo.ItemIndex <> FPaperCombo.Items.IndexOf(AName)) then
  begin
    BeginSeed;
    try
      FPaperCombo.ItemIndex := FPaperCombo.Items.IndexOf(AName);
    finally
      EndSeed;
    end;
  end;
  SetupChanged;
end;

procedure TTyPrinterForm.SelectBin(const AName: string);
begin
  FSetup.BinName := AName;
  if (FBinCombo <> nil) and (FBinCombo.ItemIndex <> FBinCombo.Items.IndexOf(AName)) then
  begin
    BeginSeed;
    try
      FBinCombo.ItemIndex := FBinCombo.Items.IndexOf(AName);
    finally
      EndSeed;
    end;
  end;
end;

procedure TTyPrinterForm.SelectOrientation(AOrientation: TPrinterOrientation);
begin
  { A reverse orientation the printer had stays while the user keeps its side. }
  if TyIsLandscape(AOrientation) = TyIsLandscape(FSetup.Orientation) then Exit;
  FSetup.Orientation := AOrientation;
  SetupChanged;
end;

procedure TTyPrinterForm.PrinterComboChange(Sender: TObject);
begin
  if Seeding then Exit;
  SelectPrinter(FPrinterCombo.ItemIndex);
end;

procedure TTyPrinterForm.PaperComboChange(Sender: TObject);
begin
  if Seeding or (FPaperCombo.ItemIndex < 0) then Exit;
  SelectPaper(FPaperCombo.Items[FPaperCombo.ItemIndex]);
end;

procedure TTyPrinterForm.BinComboChange(Sender: TObject);
begin
  if Seeding or (FBinCombo.ItemIndex < 0) then Exit;
  SelectBin(FBinCombo.Items[FBinCombo.ItemIndex]);
end;

procedure TTyPrinterForm.OrientationClick(Sender: TObject);
begin
  if Seeding then Exit;
  if Sender = FLandscape then SelectOrientation(poLandscape)
  else SelectOrientation(poPortrait);
end;

procedure TTyPrinterForm.PropertiesClick(Sender: TObject);
begin
  ShowProperties;
end;

procedure TTyPrinterForm.ShowProperties;
begin
  if not TyPrinterHasNativeProperties(FTarget) then Exit;
  { The sheet starts from what the form shows and changes the printer itself. }
  TyApplyPrintSetup(FTarget, FSetup);
  FTouched := True;
  TyShowNativePrinterProperties(FTarget);
  FSetup := TyReadPrintSetup(FTarget);
  SetupChanged;
end;

procedure TTyPrinterForm.ShowPrinterError(const AText: string);
begin
  TyMessageDlg(AText, mtError, [mbOK]);
end;

procedure TTyPrinterForm.ApplySetup;
begin
  TyApplyPrintSetup(FTarget, FSetup);
  FApplied := True;
end;

procedure TTyPrinterForm.RestorePrinter;
var
  i: Integer;
begin
  FApplied := True;
  if not FTouched then Exit;
  { Back to the printer the form found, then every printer it touched gets the settings it had:
    selecting a printer loaded its defaults, the driver's sheet changed the printer itself. }
  try
    if FOriginal.PrinterIndex >= 0 then
      TySelectPrinterKeepingSettings(FTarget, FOriginal.PrinterIndex);
  except
    on EPrinter do ;
  end;
  for i := 0 to High(FKept) do
    TyPrinterDriver.RestoreSettings(FTarget, FKept[i].Index, FKept[i].Settings);
  { And where the driver keeps nothing, the part of the settings the form knows. }
  TyApplyPrintSetup(FTarget, FOriginal);
  FTouched := False;
end;

procedure TTyPrinterForm.KeepPrinter;
begin
  FApplied := True;
end;

procedure TTyPrinterForm.SeedSetup(const ASetup: TTyPrintSetup);
begin
  FSetup.PaperName := ASetup.PaperName;
  FSetup.BinName := ASetup.BinName;
  FSetup.Orientation := ASetup.Orientation;
  BeginSeed;
  try
    SetupChanged;
  finally
    EndSeed;
  end;
end;

procedure TTyPrinterForm.LockPrinter;
begin
  FPrinterLocked := True;
  if FPrinterCombo <> nil then FPrinterCombo.Enabled := False;
end;

function TTyPrinterForm.PrinterCombo: TTyComboBox;     begin Result := FPrinterCombo; end;
function TTyPrinterForm.PropertiesButton: TTyButton;   begin Result := FPropertiesBtn; end;
function TTyPrinterForm.PaperCombo: TTyComboBox;       begin Result := FPaperCombo; end;
function TTyPrinterForm.BinCombo: TTyComboBox;         begin Result := FBinCombo; end;
function TTyPrinterForm.PortraitRadio: TTyRadioButton; begin Result := FPortrait; end;
function TTyPrinterForm.LandscapeRadio: TTyRadioButton; begin Result := FLandscape; end;

function TTyPrinterForm.StatusText: string;
begin
  if FStatusValue <> nil then Result := FStatusValue.Caption else Result := '';
end;

function TTyPrinterForm.TypeText: string;
begin
  if FTypeValue <> nil then Result := FTypeValue.Caption else Result := '';
end;

{ ---------------------------------------------------------------------------- TTyPrintForm }

procedure TTyPrintForm.BuildContent;
begin
  Caption := rsPrnPrintTitle;
  BuildPrinterPart(True);
  FToFileCheck := MkCheck(rsPrnPrintToFile);
  FToFileCheck.OnChange := @ToFileChange;
  FFileLabel := MkLabel(rsPrnFileName);
  FFileEdit := TTyFileNameEdit.Create(Self);
  FFileEdit.Parent := Self;
  FFileEdit.DialogKind := dkSave;
  FFileEdit.DialogTitle := rsPrnFileTitle;
  FFileEdit.SetBounds(0, 0, Px(cFileW), Px(TyDlgEditH));

  FRangeHead := MkHead(rsPrnPageRangeSection);
  FRangeAll := MkRadio(rsPrnRangeAll, 1);
  FRangeCurrent := MkRadio(rsPrnRangeCurrent, 1);
  FRangeSelection := MkRadio(rsPrnRangeSelection, 1);
  FRangePages := MkRadio(rsPrnRangePages, 1);
  FFromLabel := MkLabel(rsPrnRangeFrom);
  FFromEdit := MkSpin(1, 9999);
  FFromEdit.OnChange := @PageEditChange;
  FToLabel := MkLabel(rsPrnRangeTo);
  FToEdit := MkSpin(1, 9999);
  FToEdit.OnChange := @PageEditChange;

  FCopiesHead := MkHead(rsPrnCopiesSection);
  FCopiesLabel := MkLabel(rsPrnNumCopies);
  FCopiesEdit := MkSpin(1, 9999);
  FCopiesEdit.Value := 1;
  FCopiesEdit.OnChange := @CopiesChange;
  FCollateCheck := MkCheck(rsPrnCollate);

  FRangeAll.Checked := True;
  ShowEnabledStates;
end;

function TTyPrintForm.OkCaption: string;
begin
  Result := rsPrnPrintButton;
end;

procedure TTyPrintForm.Layout;
var
  x0, y, x, lw, leftW, rightX, rightY, w, spinW, rowY: Integer;
  radios: array[0..3] of TTyRadioButton;
  i: Integer;
begin
  if FRangeAll = nil then Exit;
  x0 := ContentLeft;
  lw := LabelColumn([FNameLabel, FStatusLabel, FTypeLabel, FFileLabel], cLabelW);
  y := LayoutPrinterPart(x0, ContentTop, Px(cPrinterW), lw);
  x := x0 + Px(cIndent);
  if FToFileCheck.Visible then
  begin
    y := PlaceRow(nil, FToFileCheck, x + lw + Px(cGap), y, 0, WidthToShow(FToFileCheck, 120));
    y := PlaceRow(FFileLabel, FFileEdit, x, y, lw, Max(Px(cFileW), FPrinterCombo.Width));
  end;

  { Two columns: the page range on the left, the copies on the right. }
  Inc(y, Px(cSectionGap) - Px(cGap));
  rowY := y;
  y := PlaceHead(FRangeHead, x0, y, Px(cPrinterW));
  radios[0] := FRangeAll;
  radios[1] := FRangeCurrent;
  radios[2] := FRangeSelection;
  radios[3] := FRangePages;
  leftW := 0;
  for i := 0 to High(radios) do
  begin
    if i = 3 then Break;
    y := PlaceRow(nil, radios[i], x, y, 0, WidthToShow(radios[i], 100));
    leftW := Max(leftW, radios[i].Left + radios[i].Width - x0);
  end;
  { Pages [from: n] [to: n] on one row. }
  spinW := WidthForDigits(FFromEdit, 4, cPageW);
  FRangePages.SetBounds(x, y, WidthToShow(FRangePages, 60), Px(22));
  w := FRangePages.Left + FRangePages.Width + Px(cGap);
  FFromLabel.SetBounds(w, y, WidthToShow(FFromLabel, 24), Px(cLabelH));
  w := FFromLabel.Left + FFromLabel.Width + Px(cGap) div 2;
  FFromEdit.SetBounds(w, y, spinW, Px(TyDlgEditH));
  w := FFromEdit.Left + FFromEdit.Width + Px(cGap);
  FToLabel.SetBounds(w, y, WidthToShow(FToLabel, 16), Px(cLabelH));
  w := FToLabel.Left + FToLabel.Width + Px(cGap) div 2;
  FToEdit.SetBounds(w, y, spinW, Px(TyDlgEditH));
  i := Max(Max(FFromEdit.Height, FRangePages.Height), FFromLabel.Height);
  FRangePages.Top := y + (i - FRangePages.Height) div 2;
  FFromLabel.Top := y + (i - FFromLabel.Height) div 2;
  FFromEdit.Top := y + (i - FFromEdit.Height) div 2;
  FToLabel.Top := y + (i - FToLabel.Height) div 2;
  FToEdit.Top := y + (i - FToEdit.Height) div 2;
  leftW := Max(leftW, FToEdit.Left + FToEdit.Width - x0);
  leftW := Max(leftW, Px(180));
  FRangeHead.Width := leftW;

  rightX := x0 + leftW + Px(cColGap);
  rightY := PlaceHead(FCopiesHead, rightX, rowY, Px(160));
  lw := WidthToShow(FCopiesLabel, 100);
  rightY := PlaceRow(FCopiesLabel, FCopiesEdit, rightX + Px(cIndent), rightY, lw,
    WidthForDigits(FCopiesEdit, 4, cCopiesW));
  PlaceRow(nil, FCollateCheck, rightX + Px(cIndent), rightY, 0, WidthToShow(FCollateCheck, 100));
  w := Max(FCopiesEdit.Left + FCopiesEdit.Width, FCollateCheck.Left + FCollateCheck.Width) - rightX;
  FCopiesHead.Width := Max(Px(140), w);

  { The printer heading spans what is under it. }
  w := Max(FCopiesHead.Left + FCopiesHead.Width, FPrinterCombo.Left + FPrinterCombo.Width) - x0;
  if (FPropertiesBtn <> nil) and FPropertiesBtn.Visible then
    w := Max(w, FPropertiesBtn.Left + FPropertiesBtn.Width - x0);
  if FFileEdit.Visible then w := Max(w, FFileEdit.Left + FFileEdit.Width - x0);
  FPrinterHead.Width := w;
  { The copies column ends with the printer rows. }
  FCopiesHead.Width := Max(FCopiesHead.Width, x0 + w - rightX);
  FitToContent;
end;

function TTyPrintForm.OffersPrintToFile: Boolean;
begin
  Result := (poPrintToFile in FOptions) and TyPrinterDriver.PrintsToFile(TargetPrinter);
end;

procedure TTyPrintForm.ShowEnabledStates;
var
  pages: Boolean;
begin
  pages := poPageNums in FOptions;
  FRangePages.Enabled := pages;
  FRangeCurrent.Enabled := pages;   // LCL's own dialog: the current page goes with page numbers
  FRangeSelection.Enabled := poSelection in FOptions;
  FFromLabel.Enabled := pages;
  FToLabel.Enabled := pages;
  FFromEdit.Enabled := pages;
  FToEdit.Enabled := pages;
  FToFileCheck.Visible := OffersPrintToFile;
  FToFileCheck.Enabled := not (poDisablePrintToFile in FOptions);
  FFileLabel.Visible := FToFileCheck.Visible;
  FFileEdit.Visible := FToFileCheck.Visible;
  FFileEdit.Enabled := FToFileCheck.Checked and FToFileCheck.Enabled;
  FFileLabel.Enabled := FFileEdit.Enabled;
  FCollateCheck.Enabled := FCopiesEdit.Value > 1;
  if FHelpBtn <> nil then FHelpBtn.Visible := poHelp in FOptions;
end;

procedure TTyPrintForm.Configure(AOptions: TPrintDialogOptions; ARange: TPrintRange;
  AFrom, ATo, AMin, AMax, ACopies: Integer; ACollate, AToFile: Boolean;
  const AFileName: string);
var
  lo, hi: Integer;
begin
  FOptions := AOptions;
  BeginSeed;
  try
    { The pages there are: MinPage..MaxPage, from page 1 when MinPage is not set; no upper limit
      when MaxPage is not set. }
    lo := Max(1, AMin);
    if AMax >= lo then hi := AMax else hi := 9999;
    FFromEdit.MinValue := lo;
    FFromEdit.MaxValue := hi;
    FToEdit.MinValue := lo;
    FToEdit.MaxValue := hi;
    if AFrom < lo then AFrom := lo;
    if ATo < AFrom then ATo := AFrom;
    FFromEdit.Value := Min(AFrom, hi);
    FToEdit.Value := Min(ATo, hi);
    FCopiesEdit.Value := Max(1, ACopies);
    FCollateCheck.Checked := ACollate;
    FToFileCheck.Checked := AToFile and (poPrintToFile in AOptions);   // shown or not: ShowEnabledStates
    FFileEdit.FileName := AFileName;
    if (FHelpBtn = nil) and (poHelp in AOptions) then
    begin
      FHelpBtn := AddButton(rsMsgBtnHelp, mrNone);
      FHelpBtn.OnClick := @HelpClick;
    end;
    ShowEnabledStates;
    SelectRange(ARange);
  finally
    EndSeed;
  end;
  Layout;
end;

procedure TTyPrintForm.SelectRange(ARange: TPrintRange);
var
  r: TTyRadioButton;
begin
  r := RangeRadio(ARange);
  { A range the options do not offer falls back to all pages. }
  if (r = nil) or not r.Enabled then r := FRangeAll;
  r.Checked := True;
end;

function TTyPrintForm.SelectedRange: TPrintRange;
begin
  if FRangePages.Checked then Result := prPageNums
  else if FRangeSelection.Checked then Result := prSelection
  else if FRangeCurrent.Checked then Result := prCurrentPage
  else Result := prAllPages;
end;

function TTyPrintForm.RangeRadio(ARange: TPrintRange): TTyRadioButton;
begin
  case ARange of
    prAllPages: Result := FRangeAll;
    prSelection: Result := FRangeSelection;
    prPageNums: Result := FRangePages;
    prCurrentPage: Result := FRangeCurrent;
  else
    Result := nil;
  end;
end;

procedure TTyPrintForm.CopiesChange(Sender: TObject);
begin
  FCollateCheck.Enabled := FCopiesEdit.Value > 1;
end;

procedure TTyPrintForm.PageEditChange(Sender: TObject);
begin
  { Typing a page number chooses the page range, as on Windows' print dialog. }
  if Seeding then Exit;
  if FRangePages.Enabled then FRangePages.Checked := True;
end;

procedure TTyPrintForm.ToFileChange(Sender: TObject);
begin
  FFileEdit.Enabled := FToFileCheck.Checked and FToFileCheck.Enabled;
  FFileLabel.Enabled := FFileEdit.Enabled;
end;

procedure TTyPrintForm.HelpClick(Sender: TObject);
begin
  if Assigned(FOnHelp) then FOnHelp(Self);
end;

procedure TTyPrintForm.ShowProperties;
var
  f: TTyPrinterSetupForm;
begin
  if TyPrinterHasNativeProperties(TargetPrinter) then
  begin
    inherited ShowProperties;
    Exit;
  end;
  if TyPrinterCount(TargetPrinter) = 0 then Exit;
  f := TTyPrinterSetupForm.CreateFor(Self, TargetPrinter);
  try
    f.LockPrinter;
    f.SeedSetup(FSetup);
    if f.ShowModal = mrOK then
    begin
      FSetup := f.Setup;
      AdoptKept(f);
      f.KeepPrinter;
    end;
  finally
    f.Free;
  end;
end;

function TTyPrintForm.CloseQuery: Boolean;
begin
  Result := inherited CloseQuery;
  if not Result or (ModalResult <> mrOK) then Exit;
  if FToFileCheck.Visible and FToFileCheck.Checked and (Trim(FFileEdit.FileName) = '') then
  begin
    Result := False;
    { A shown form moves the focus to the box; a hidden one only notes it. }
    if Visible and FFileEdit.CanFocus then FFileEdit.SetFocus
    else if not Visible then ActiveControl := FFileEdit;
  end;
end;

procedure TTyPrintForm.WriteTo(ADialog: TTyCustomPrintDialog);
var
  a, b: Integer;
begin
  ApplySetup;
  ADialog.FPrintRange := SelectedRange;
  a := FFromEdit.Value;
  b := FToEdit.Value;
  if b < a then
  begin
    ADialog.FFromPage := b;
    ADialog.FToPage := a;
  end
  else
  begin
    ADialog.FFromPage := a;
    ADialog.FToPage := b;
  end;
  ADialog.FCopies := FCopiesEdit.Value;
  ADialog.FCollate := FCollateCheck.Checked and (FCopiesEdit.Value > 1);
  if OffersPrintToFile then
  begin
    ADialog.FPrintToFile := FToFileCheck.Checked;
    ADialog.FFileName := FFileEdit.FileName;
  end
  else
    ADialog.FPrintToFile := False;
  if TyPrinterCount(TargetPrinter) > 0 then
  begin
    TargetPrinter.Copies := ADialog.FCopies;
    { LCL's TPrinter has no collation: the driver is told where it can be (TTyPrinterDriver). }
    TyPrinterDriver.SetCollate(TargetPrinter, ADialog.FCollate);
    { The dialog owns the printer's output file only where it shows the box. }
    if OffersPrintToFile then
      if ADialog.FPrintToFile then TargetPrinter.FileName := ADialog.FFileName
      else TargetPrinter.FileName := '';
  end;
end;

function TTyPrintForm.FromEdit: TTySpinEdit;        begin Result := FFromEdit; end;
function TTyPrintForm.ToEdit: TTySpinEdit;          begin Result := FToEdit; end;
function TTyPrintForm.CopiesEdit: TTySpinEdit;      begin Result := FCopiesEdit; end;
function TTyPrintForm.CollateCheck: TTyCheckBox;    begin Result := FCollateCheck; end;
function TTyPrintForm.PrintToFileCheck: TTyCheckBox; begin Result := FToFileCheck; end;
function TTyPrintForm.FileNameEdit: TTyFileNameEdit; begin Result := FFileEdit; end;
function TTyPrintForm.HelpButton: TTyButton;        begin Result := FHelpBtn; end;

{ ---------------------------------------------------------------------------- TTyPrinterSetupForm }

procedure TTyPrinterSetupForm.BuildContent;
begin
  Caption := rsPrnPrinterSetupTitle;
  BuildPrinterPart(True);
  BuildPaperPart;
  BuildOrientationPart;
end;

procedure TTyPrinterSetupForm.Layout;
var
  x0, x, y, rowY, lw, leftW, rightX, ry, w: Integer;
begin
  if FPortrait = nil then Exit;
  if FPropertiesBtn <> nil then
    FPropertiesBtn.Visible := TyPrinterHasNativeProperties(TargetPrinter);
  x0 := ContentLeft;
  y := LayoutPrinterPart(x0, ContentTop, Px(cPrinterW),
    LabelColumn([FNameLabel, FStatusLabel, FTypeLabel], cLabelW));
  Inc(y, Px(cSectionGap) - Px(cGap));
  rowY := y;
  x := x0 + Px(cIndent);
  y := PlaceHead(FPaperHead, x0, y, Px(cPaperW));
  lw := LabelColumn([FSizeLabel, FSourceLabel], 48);
  w := Max(ComboWidth(FPaperCombo, cPaperW, cPaperCap), ComboWidth(FBinCombo, cPaperW, cPaperCap));
  y := PlaceRow(FSizeLabel, FPaperCombo, x, y, lw, w);
  PlaceRow(FSourceLabel, FBinCombo, x, y, lw, w);
  leftW := FPaperCombo.Left + FPaperCombo.Width - x0;
  FPaperHead.Width := leftW;

  rightX := x0 + leftW + Px(cColGap);
  ry := PlaceHead(FOrientationHead, rightX, rowY, Px(120));
  ry := PlaceRow(nil, FPortrait, rightX + Px(cIndent), ry, 0, WidthToShow(FPortrait, 100));
  PlaceRow(nil, FLandscape, rightX + Px(cIndent), ry, 0, WidthToShow(FLandscape, 100));
  w := Max(FPortrait.Left + FPortrait.Width, FLandscape.Left + FLandscape.Width) - rightX;
  FOrientationHead.Width := Max(Px(120), w);

  w := Max(FOrientationHead.Left + FOrientationHead.Width, FPrinterCombo.Left + FPrinterCombo.Width) - x0;
  if (FPropertiesBtn <> nil) and FPropertiesBtn.Visible then
    w := Max(w, FPropertiesBtn.Left + FPropertiesBtn.Width - x0);
  FPrinterHead.Width := w;
  FOrientationHead.Width := Max(FOrientationHead.Width, x0 + w - rightX);
  FitToContent;
end;

procedure TTyPrinterSetupForm.WriteTo(ADialog: TTyCustomPrinterSetupDialog);
begin
  ApplySetup;
end;

{ ---------------------------------------------------------------------------- TTyPageSetupForm }

procedure TTyPageSetupForm.BuildContent;
var
  s: TTyPageSide;
  caps: array[TTyPageSide] of string;
begin
  Caption := rsPrnPageSetupTitle;
  FUnits := pmMillimeters;
  if TyLocaleUsesInches then FUnits := pmInches;
  BuildPaperPart;
  BuildOrientationPart;
  FMarginsHead := MkHead(rsPrnMarginsMmSection);
  caps[tpsLeft] := rsPrnMarginLeft;
  caps[tpsTop] := rsPrnMarginTop;
  caps[tpsRight] := rsPrnMarginRight;
  caps[tpsBottom] := rsPrnMarginBottom;
  for s := Low(TTyPageSide) to High(TTyPageSide) do
  begin
    FMarginLabels[s] := MkLabel(caps[s]);
    FMarginEdits[s] := TTyFloatSpinEdit.Create(Self);
    FMarginEdits[s].Parent := Self;
    FMarginEdits[s].SetBounds(0, 0, Px(cMarginW), Px(TyDlgEditH));
    FMarginEdits[s].OnChange := @MarginChange;
  end;
  FPreviewHead := MkHead(rsPrnPreviewSection);
  FPreview := TTyPagePreview.Create(Self);
  FPreview.Parent := Self;
  FPreview.SetBounds(0, 0, Px(cPreviewW), Px(cPreviewH));
  FSizeValue := MkLabel('');
  FSizeValue.Alignment := taCenter;
  { The units and the margins every form starts with, until Configure says otherwise. }
  for s := Low(TTyPageSide) to High(TTyPageSide) do
  begin
    FUserMinMargins[s] := 0;
    FMarginEdits[s].Value := cDefaultMarginIn * UnitScale;
  end;
end;

procedure TTyPageSetupForm.BuildExtraButtons;
begin
  FPrinterBtn := AddButton(rsPrnPrinterButton, mrNone);
  FPrinterBtn.OnClick := @PrinterClick;
end;

procedure TTyPageSetupForm.SelectOrientation(AOrientation: TPrinterOrientation);
var
  m: TTyPageMargins;
  s: TTyPageSide;
begin
  if TyIsLandscape(AOrientation) <> TyIsLandscape(FSetup.Orientation) then
  begin
    for s := Low(TTyPageSide) to High(TTyPageSide) do m[s] := FMarginEdits[s].Value;
    m := TyTurnMargins(m, TyIsLandscape(AOrientation));
    BeginSeed;
    try
      { Out of the way of the limits first: the new ones are set once the page has turned. }
      for s := Low(TTyPageSide) to High(TTyPageSide) do
      begin
        FMarginEdits[s].MinValue := 0;
        FMarginEdits[s].MaxValue := 1000;
      end;
      for s := Low(TTyPageSide) to High(TTyPageSide) do FMarginEdits[s].Value := m[s];
    finally
      EndSeed;
    end;
  end;
  inherited SelectOrientation(AOrientation);
end;

function TTyPageSetupForm.UnitScale: Double;
begin
  { Display units per inch. }
  if FUnits = pmInches then Result := 1 else Result := 25.4;
end;

procedure TTyPageSetupForm.Configure(AOptions: TPageSetupDialogOptions; AUnits: TPageMeasureUnits;
  AMarginLeft, AMarginTop, AMarginRight, AMarginBottom,
  AMinLeft, AMinTop, AMinRight, AMinBottom: Integer);
var
  s: TTyPageSide;
  given, mins: array[TTyPageSide] of Integer;
  perUnit: Double;
begin
  FOptions := AOptions;
  case AUnits of
    pmMillimeters: FUnits := pmMillimeters;
    pmInches: FUnits := pmInches;
  else
    if TyLocaleUsesInches then FUnits := pmInches else FUnits := pmMillimeters;
  end;
  { Hundredths of a millimetre, thousandths of an inch: Windows' PageSetupDlg, which LCL's and
    VCL's dialogs pass the numbers to unchanged. }
  if FUnits = pmInches then perUnit := 1000 else perUnit := 100;
  given[tpsLeft] := AMarginLeft;
  given[tpsTop] := AMarginTop;
  given[tpsRight] := AMarginRight;
  given[tpsBottom] := AMarginBottom;
  mins[tpsLeft] := AMinLeft;
  mins[tpsTop] := AMinTop;
  mins[tpsRight] := AMinRight;
  mins[tpsBottom] := AMinBottom;
  FHasUserMin := psoMinMargins in AOptions;
  FUserMinLandscape := TyIsLandscape(FSetup.Orientation);
  BeginSeed;
  try
    if FUnits = pmInches then FMarginsHead.Caption := rsPrnMarginsInSection
    else FMarginsHead.Caption := rsPrnMarginsMmSection;
    for s := Low(TTyPageSide) to High(TTyPageSide) do
    begin
      if FUnits = pmInches then
      begin
        FMarginEdits[s].Decimals := 2;
        FMarginEdits[s].Increment := 0.1;
      end
      else
      begin
        FMarginEdits[s].Decimals := 1;
        FMarginEdits[s].Increment := 1;
      end;
      FUserMinMargins[s] := Max(0, mins[s]) / perUnit;
      FMarginEdits[s].MinValue := 0;
      FMarginEdits[s].MaxValue := 1000;
      if psoMargins in AOptions then FMarginEdits[s].Value := Max(0, given[s]) / perUnit
      else FMarginEdits[s].Value := cDefaultMarginIn * UnitScale;
      FMarginEdits[s].Enabled := not (psoDisableMargins in AOptions);
      FMarginLabels[s].Enabled := FMarginEdits[s].Enabled;
    end;
    { FillPapers greys the two boxes again whenever the printer changes. }
    FPaperLocked := psoDisablePaper in AOptions;
    FSizeLabel.Enabled := not (psoDisablePaper in AOptions);
    FSourceLabel.Enabled := FSizeLabel.Enabled;
    FPortrait.Enabled := not (psoDisableOrientation in AOptions);
    FLandscape.Enabled := FPortrait.Enabled;
    FPrinterBtn.Enabled := not (psoDisablePrinter in AOptions) and (TyPrinterCount(TargetPrinter) > 0);
    FPreview.DrawsContent := not (psoDisablePagePainting in AOptions);
    if (FHelpBtn = nil) and (psoShowHelp in AOptions) then
    begin
      FHelpBtn := AddButton(rsMsgBtnHelp, mrNone);
      FHelpBtn.OnClick := @HelpClick;
    end;
    SetupChanged;
  finally
    EndSeed;
  end;
  Layout;
end;

procedure TTyPageSetupForm.ApplyMarginLimits;
var
  s: TTyPageSide;
  printerMin: TTyPageMargins;
  limit: Double;
begin
  for s := Low(TTyPageSide) to High(TTyPageSide) do FMinMargins[s] := 0;
  if FHasUserMin then
  begin
    FMinMargins := FUserMinMargins;
    if TyIsLandscape(FSetup.Orientation) <> FUserMinLandscape then
      FMinMargins := TyTurnMargins(FMinMargins, TyIsLandscape(FSetup.Orientation));
  end
  else if psoDefaultMinMargins in FOptions then
    if TyPrinterMinMarginsInches(TargetPrinter, FSetup.Orientation, printerMin) then
      for s := Low(TTyPageSide) to High(TTyPageSide) do
        FMinMargins[s] := printerMin[s] * UnitScale;
  BeginSeed;
  try
    for s := Low(TTyPageSide) to High(TTyPageSide) do
    begin
      { At most 45 % of the page across that side, as LCL's page setup frame; no limit while the
        printer has told no size at all. }
      if s in [tpsLeft, tpsRight] then limit := PageWidth * 0.45
      else limit := PageHeight * 0.45;
      if limit <= 0 then limit := 1000
      else if limit <= FMinMargins[s] then limit := FMinMargins[s] + 1;
      FMarginEdits[s].MaxValue := limit;
      FMarginEdits[s].MinValue := FMinMargins[s];
      if FMarginEdits[s].Value < FMinMargins[s] then FMarginEdits[s].Value := FMinMargins[s];
      if FMarginEdits[s].Value > limit then FMarginEdits[s].Value := limit;
    end;
  finally
    EndSeed;
  end;
end;

procedure TTyPageSetupForm.SetupChanged;
var
  w, h: Double;
  m: TTyPageMargins;
  s: TTyPageSide;
  u: string;
begin
  inherited SetupChanged;
  if FPreview = nil then Exit;
  ApplyMarginLimits;
  for s := Low(TTyPageSide) to High(TTyPageSide) do m[s] := FMarginEdits[s].Value;
  w := PageWidth;
  h := PageHeight;
  FPreview.SetPage(w, h, m);
  if (w > 0) and (h > 0) then
  begin
    if FUnits = pmInches then u := rsPrnUnitIn else u := rsPrnUnitMm;
    FSizeValue.Caption := Format(rsPrnPageSizeFmt, [FormatLength(w, FUnits), FormatLength(h, FUnits), u]);
  end
  else
    FSizeValue.Caption := '';
end;

procedure TTyPageSetupForm.Layout;
var
  x0, x, y, lw, lw2, w, mw, rightX, ry, colW: Integer;
begin
  if FPreview = nil then Exit;
  x0 := ContentLeft;
  x := x0 + Px(cIndent);
  y := PlaceHead(FPaperHead, x0, ContentTop, Px(cPaperW));
  lw := LabelColumn([FSizeLabel, FSourceLabel, FMarginLabels[tpsLeft], FMarginLabels[tpsTop]], 48);
  w := Max(ComboWidth(FPaperCombo, cPaperW, cPaperCap), ComboWidth(FBinCombo, cPaperW, cPaperCap));
  y := PlaceRow(FSizeLabel, FPaperCombo, x, y, lw, w);
  y := PlaceRow(FSourceLabel, FBinCombo, x, y, lw, w);
  colW := FPaperCombo.Left + FPaperCombo.Width - x0;

  Inc(y, Px(cSectionGap) - Px(cGap));
  y := PlaceHead(FOrientationHead, x0, y, colW);
  FPortrait.SetBounds(x, y, WidthToShow(FPortrait, 90), Px(22));
  FLandscape.SetBounds(FPortrait.Left + FPortrait.Width + Px(cColGap) div 2, y,
    WidthToShow(FLandscape, 90), Px(22));
  colW := Max(colW, FLandscape.Left + FLandscape.Width - x0);
  y := Max(FPortrait.Top + FPortrait.Height, FLandscape.Top + FLandscape.Height) + Px(cGap);

  Inc(y, Px(cSectionGap) - Px(cGap));
  y := PlaceHead(FMarginsHead, x0, y, colW);
  lw2 := LabelColumn([FMarginLabels[tpsRight], FMarginLabels[tpsBottom]], 48);
  mw := Max(Px(cMarginW), MarginFieldWidth);
  PlaceRow(FMarginLabels[tpsLeft], FMarginEdits[tpsLeft], x, y, lw, mw);
  y := PlaceRow(FMarginLabels[tpsRight], FMarginEdits[tpsRight],
    FMarginEdits[tpsLeft].Left + FMarginEdits[tpsLeft].Width + Px(cColGap) div 2, y, lw2, mw);
  PlaceRow(FMarginLabels[tpsTop], FMarginEdits[tpsTop], x, y, lw, mw);
  PlaceRow(FMarginLabels[tpsBottom], FMarginEdits[tpsBottom], FMarginLabels[tpsRight].Left, y, lw2, mw);
  colW := Max(colW, FMarginEdits[tpsRight].Left + FMarginEdits[tpsRight].Width - x0);
  FPaperHead.Width := colW;
  FOrientationHead.Width := colW;
  FMarginsHead.Width := colW;

  rightX := x0 + colW + Px(cColGap);
  ry := PlaceHead(FPreviewHead, rightX, ContentTop, Px(cPreviewW));
  FPreview.SetBounds(rightX, ry, Px(cPreviewW), Px(cPreviewH));
  ry := FPreview.Top + FPreview.Height + Px(cGap) div 2;
  FSizeValue.SetBounds(rightX, ry, Max(Px(cPreviewW), WidthToShow(FSizeValue, cPreviewW)), Px(cLabelH));
  FPreviewHead.Width := FSizeValue.Width;
  FitToContent;
end;

procedure TTyPageSetupForm.MarginChange(Sender: TObject);
var
  m: TTyPageMargins;
  s: TTyPageSide;
begin
  if Seeding or (FPreview = nil) then Exit;
  for s := Low(TTyPageSide) to High(TTyPageSide) do m[s] := FMarginEdits[s].Value;
  FPreview.SetPage(PageWidth, PageHeight, m);
end;

procedure TTyPageSetupForm.HelpClick(Sender: TObject);
begin
  if Assigned(FOnHelp) then FOnHelp(Self);
end;

procedure TTyPageSetupForm.PrinterClick(Sender: TObject);
begin
  ChoosePrinter;
end;

procedure TTyPageSetupForm.ChoosePrinter;
var
  f: TTyPrinterSetupForm;
  turned: Boolean;
  m: TTyPageMargins;
  s: TTyPageSide;
begin
  if TyPrinterCount(TargetPrinter) = 0 then Exit;
  f := TTyPrinterSetupForm.CreateFor(Self, TargetPrinter);
  try
    f.SeedSetup(FSetup);
    if f.ShowModal = mrOK then
    begin
      turned := TyIsLandscape(f.Setup.Orientation) <> TyIsLandscape(FSetup.Orientation);
      for s := Low(TTyPageSide) to High(TTyPageSide) do m[s] := FMarginEdits[s].Value;
      FSetup := f.Setup;
      AdoptKept(f);
      f.KeepPrinter;
      if turned then
      begin
        m := TyTurnMargins(m, TyIsLandscape(FSetup.Orientation));
        BeginSeed;
        try
          for s := Low(TTyPageSide) to High(TTyPageSide) do FMarginEdits[s].Value := m[s];
        finally
          EndSeed;
        end;
      end;
      SetupChanged;
      Layout;
    end;
  finally
    f.Free;
  end;
end;

procedure TTyPageSetupForm.WriteTo(ADialog: TTyCustomPageSetupDialog);
var
  perUnit: Double;
begin
  ApplySetup;
  if FUnits = pmInches then perUnit := 1000 else perUnit := 100;
  ADialog.FMarginLeft := Round(FMarginEdits[tpsLeft].Value * perUnit);
  ADialog.FMarginTop := Round(FMarginEdits[tpsTop].Value * perUnit);
  ADialog.FMarginRight := Round(FMarginEdits[tpsRight].Value * perUnit);
  ADialog.FMarginBottom := Round(FMarginEdits[tpsBottom].Value * perUnit);
  ADialog.FPageWidth := Round(PageWidth * perUnit);
  ADialog.FPageHeight := Round(PageHeight * perUnit);
  { As LCL's on Windows: Units says what the numbers are in. }
  ADialog.FUnits := FUnits;
end;

function TTyPageSetupForm.DisplayUnits: TPageMeasureUnits;
begin
  Result := FUnits;
end;

function TTyPageSetupForm.MarginValue(ASide: TTyPageSide): Double;
begin
  Result := FMarginEdits[ASide].Value;
end;

procedure TTyPageSetupForm.SetMarginValue(ASide: TTyPageSide; AValue: Double);
begin
  FMarginEdits[ASide].Value := AValue;
end;

function TTyPageSetupForm.MarginEdit(ASide: TTyPageSide): TTyFloatSpinEdit;
begin
  Result := FMarginEdits[ASide];
end;

function TTyPageSetupForm.MinMargin(ASide: TTyPageSide): Double;
begin
  Result := FMinMargins[ASide];
end;

function TTyPageSetupForm.MarginFieldWidth: Integer;
var
  e: TFloatAccess;
  S: TTyStyleSet;
  ppi, w: Integer;
  d: Char;
  t: string;
begin
  e := TFloatAccess(FMarginEdits[tpsLeft]);
  ppi := e.Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := e.CurrentStyle;
  Result := 0;
  for d := '0' to '9' do
  begin
    if FUnits = pmInches then t := StringOfChar(d, 2) + DefaultFormatSettings.DecimalSeparator + StringOfChar(d, 2)
    else t := StringOfChar(d, 3) + DefaultFormatSettings.DecimalSeparator + d;
    { The edit's view turned round, as TTySpinEdit.FieldWidthFor: the left padding, the text and
      the right inset, which holds the spin buttons. }
    w := MulDiv(S.Padding.Left, ppi, 96)
      + TyMeasureRenderedTextWidth(t, S.FontName, e.ResolveFontSize(S), S.FontWeight, ppi)
      + e.TextRightInset(ppi) + 1;
    if w > Result then Result := w;
  end;
end;

function TTyPageSetupForm.PaperInches(out AWidth, AHeight: Double): Boolean;
var
  w, h: Double;
begin
  if TyPaperSizeInches(TargetPrinter, FSetup.PaperName, poPortrait, w, h) then
  begin
    FKnownW := w;
    FKnownH := h;
  end;
  Result := (FKnownW > 0) and (FKnownH > 0);
  if TyIsLandscape(FSetup.Orientation) then
  begin
    AWidth := FKnownH;
    AHeight := FKnownW;
  end
  else
  begin
    AWidth := FKnownW;
    AHeight := FKnownH;
  end;
end;

function TTyPageSetupForm.PageWidth: Double;
var
  w, h: Double;
begin
  if PaperInches(w, h) then Result := w * UnitScale else Result := 0;
end;

function TTyPageSetupForm.PageHeight: Double;
var
  w, h: Double;
begin
  if PaperInches(w, h) then Result := h * UnitScale else Result := 0;
end;

function TTyPageSetupForm.Preview: TTyPagePreview;  begin Result := FPreview; end;
function TTyPageSetupForm.HelpButton: TTyButton;    begin Result := FHelpBtn; end;
function TTyPageSetupForm.PrinterButton: TTyButton; begin Result := FPrinterBtn; end;

function TTyPageSetupForm.SizeText: string;
begin
  Result := FSizeValue.Caption;
end;

{ ---------------------------------------------------------------------------- TTyCustomPrintDialog }

constructor TTyCustomPrintDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCopies := 1;
  FPrintRange := prAllPages;
end;

function TTyCustomPrintDialog.BuildForm: TTyPrintForm;
begin
  Result := TTyPrintForm.CreateFor(Application, Printers.Printer);
  if FTitle <> '' then Result.Caption := FTitle;
  Result.Configure(FOptions, FPrintRange, FFromPage, FToPage, FMinPage, FMaxPage, FCopies,
    FCollate, FPrintToFile, FFileName);
  Result.OnHelp := @FormHelp;
  TyForwardDialogEvents(Self, Result, FOnShow, FOnClose, FOnCanClose);
end;

function TTyCustomPrintDialog.Execute: Boolean;
var
  f: TTyPrintForm;
begin
  Result := False;
  if TyPrinterCount(Printers.Printer) = 0 then
  begin
    DoNoPrinter;
    Exit;
  end;
  f := BuildForm;
  try
    Result := f.ShowModal = mrOK;
    if Result then f.WriteTo(Self);
  finally
    f.Free;
  end;
end;

procedure TTyCustomPrintDialog.DoNoPrinter;
begin
  if poWarning in FOptions then ShowNoPrinterWarning;
end;

procedure TTyCustomPrintDialog.ShowNoPrinterWarning;
begin
  TyMessageDlg(rsPrnNoPrinter, mtWarning, [mbOK]);
end;

procedure TTyCustomPrintDialog.FormHelp(Sender: TObject);
begin
  HelpClicked;
end;

procedure TTyCustomPrintDialog.HelpClicked;
begin
  if Assigned(FOnHelpClicked) then FOnHelpClicked(Self);
end;

{ ---------------------------------------------------------------------------- TTyCustomPrinterSetupDialog }

function TTyCustomPrinterSetupDialog.BuildForm: TTyPrinterSetupForm;
begin
  Result := TTyPrinterSetupForm.CreateFor(Application, Printers.Printer);
  if FTitle <> '' then Result.Caption := FTitle;
  TyForwardDialogEvents(Self, Result, FOnShow, FOnClose, FOnCanClose);
end;

function TTyCustomPrinterSetupDialog.Execute: Boolean;
var
  f: TTyPrinterSetupForm;
begin
  Result := False;
  if TyPrinterCount(Printers.Printer) = 0 then Exit;
  f := BuildForm;
  try
    Result := f.ShowModal = mrOK;
    if Result then f.WriteTo(Self);
  finally
    f.Free;
  end;
end;

{ ---------------------------------------------------------------------------- TTyCustomPageSetupDialog }

constructor TTyCustomPageSetupDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FMarginLeft := cDefaultPageSetupMargin;
  FMarginTop := cDefaultPageSetupMargin;
  FMarginRight := cDefaultPageSetupMargin;
  FMarginBottom := cDefaultPageSetupMargin;
  FMinMarginLeft := cDefaultPageSetupMinMargin;
  FMinMarginTop := cDefaultPageSetupMinMargin;
  FMinMarginRight := cDefaultPageSetupMinMargin;
  FMinMarginBottom := cDefaultPageSetupMinMargin;
  FOptions := cDefaultPageSetupDialogOptions;
  FUnits := pmDefault;
end;

function TTyCustomPageSetupDialog.BuildForm: TTyPageSetupForm;
begin
  Result := TTyPageSetupForm.CreateFor(Application, Printers.Printer);
  if FTitle <> '' then Result.Caption := FTitle;
  Result.Preview.Dialog := Self;
  Result.Configure(FOptions, FUnits, FMarginLeft, FMarginTop, FMarginRight, FMarginBottom,
    FMinMarginLeft, FMinMarginTop, FMinMarginRight, FMinMarginBottom);
  Result.OnHelp := @FormHelp;
  TyForwardDialogEvents(Self, Result, FOnShow, FOnClose, FOnCanClose);
end;

function TTyCustomPageSetupDialog.Execute: Boolean;
var
  f: TTyPageSetupForm;
begin
  Result := False;
  if TyPrinterCount(Printers.Printer) = 0 then
  begin
    DoNoPrinter;
    Exit;
  end;
  f := BuildForm;
  try
    Result := f.ShowModal = mrOK;
    if Result then f.WriteTo(Self);
  finally
    f.Free;
  end;
end;

function TTyCustomPageSetupDialog.GetDefaults: Boolean;
var
  f: TTyPageSetupForm;
begin
  Result := TyPrinterCount(Printers.Printer) > 0;
  if not Result then Exit;
  f := BuildForm;
  try
    f.WriteTo(Self);
  finally
    f.Free;
  end;
end;

procedure TTyCustomPageSetupDialog.DoNoPrinter;
begin
  if psoWarning in FOptions then ShowNoPrinterWarning;
end;

procedure TTyCustomPageSetupDialog.ShowNoPrinterWarning;
begin
  TyMessageDlg(rsPrnNoPrinter, mtWarning, [mbOK]);
end;

procedure TTyCustomPageSetupDialog.FormHelp(Sender: TObject);
begin
  HelpClicked;
end;

procedure TTyCustomPageSetupDialog.HelpClicked;
begin
  if Assigned(FOnHelpClicked) then FOnHelpClicked(Self);
end;

procedure TTyCustomPageSetupDialog.DrawDefaultPage(ACanvas: TCanvas; const APageRect,
  AMarginRect: TRect);
var
  p: TTyPagePreview;
begin
  { Drawn by a preview that is not on screen: the theme is the application's. }
  p := TTyPagePreview.Create(nil);
  try
    p.SetBounds(0, 0, APageRect.Right, APageRect.Bottom);
    p.DrawContent(ACanvas, APageRect, AMarginRect);
  finally
    p.Free;
  end;
end;

finalization
  FreeAndNil(GDriver);
end.
