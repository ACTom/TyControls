unit tyControls.Print.StrConsts;

{$mode objfpc}{$H+}

interface

{ The resourcestrings of the tycontrols_print package. English is the msgid; translations live in
  languages/tycontrols.print.strconsts.<lang>.po, which an application loads beside the main
  package's catalogue:

    TranslateUnitResourceStringsEx('', LangDir, 'tycontrols_print', 'tyControls.Print.StrConsts');

  The OK, Cancel and Help buttons are the main package's (rsMsgBtnOK and its neighbours). }
resourcestring
  // --- Window titles (a dialog's Title replaces them) ---
  rsPrnPrintTitle        = 'Print';
  rsPrnPrinterSetupTitle = 'Printer Setup';
  rsPrnPageSetupTitle    = 'Page Setup';
  // --- Section headings ---
  rsPrnPrinterSection     = 'Printer';
  rsPrnPageRangeSection   = 'Page range';
  rsPrnCopiesSection      = 'Copies';
  rsPrnPaperSection       = 'Paper';
  rsPrnOrientationSection = 'Orientation';
  rsPrnMarginsMmSection   = 'Margins (millimeters)';
  rsPrnMarginsInSection   = 'Margins (inches)';
  rsPrnPreviewSection     = 'Preview';
  // --- Printer rows ---
  rsPrnName      = 'Name:';
  rsPrnStatus    = 'Status:';
  rsPrnType      = 'Type:';
  rsPrnNoPrinter = 'No printer is installed.';
  { A printer the system lists but that cannot be opened: its name, then the system's reason. }
  rsPrnCannotUse = 'The printer "%s" cannot be used. %s';
  rsPrnStateReady    = 'Ready';
  rsPrnStatePrinting = 'Printing';
  rsPrnStateStopped  = 'Stopped';
  rsPrnStateUnknown  = 'Unknown';
  rsPrnStateRejecting = 'Not accepting jobs';
  rsPrnTypeLocal   = 'Local printer';
  rsPrnTypeNetwork = 'Network printer';
  rsPrnProperties  = 'Properties...';
  // --- Print to file ---
  rsPrnPrintToFile = 'Print to file';
  rsPrnFileName    = 'File name:';
  rsPrnFileTitle   = 'Print to File';
  // --- Page range ---
  rsPrnRangeAll       = 'All';
  rsPrnRangeCurrent   = 'Current page';
  rsPrnRangeSelection = 'Selection';
  rsPrnRangePages     = 'Pages';
  rsPrnRangeFrom      = 'from:';
  rsPrnRangeTo        = 'to:';
  // --- Copies ---
  rsPrnNumCopies = 'Number of copies:';
  rsPrnCollate   = 'Collate';
  // --- Paper and orientation ---
  rsPrnPaperSize   = 'Size:';
  rsPrnPaperSource = 'Source:';
  rsPrnPortrait    = 'Portrait';
  rsPrnLandscape   = 'Landscape';
  // --- Margins ---
  rsPrnMarginLeft   = 'Left:';
  rsPrnMarginRight  = 'Right:';
  rsPrnMarginTop    = 'Top:';
  rsPrnMarginBottom = 'Bottom:';
  { The size under the page preview: width, height and the unit, e.g. "210 x 297 mm". }
  rsPrnPageSizeFmt = '%s x %s %s';
  rsPrnUnitMm      = 'mm';
  rsPrnUnitIn      = 'in';
  // --- Buttons ---
  rsPrnPrintButton   = 'Print';
  rsPrnPrinterButton = 'Printer...';

implementation

end.
