unit test.print.dialogs;

{$mode objfpc}{$H+}

{ The printing package's dialogs (#444), against a printer the test builds
  (test.print.fakeprinter), and once against whatever printer this machine has.

  What is asked: that each dialog shows what the printer has -- its printers, papers, trays,
  orientation, unprintable border -- that the options show, grey or hide what LCL's do, that OK
  writes the choice to the printer and to the component in LCL's units, and that Cancel leaves
  the printer as it was, including when the user looked at another printer's papers on the way.
  The forms are built with BuildForm and never shown; OK is WriteTo, Cancel is freeing the form. }

interface

uses
  Classes, SysUtils, Types, Math, Graphics, Controls, Forms, Dialogs, LCLType, fpcunit, testregistry,
  Printers, PrintersDlgs,
  tyControls.Types, tyControls.Controller, tyControls.Painter, tyControls.FloatSpinEdit,
  tyControls.Dialogs, tyControls.StrConsts,
  tyControls.Print.Dialogs, tyControls.Print.StrConsts,
  test.print.fakeprinter
  {$IFDEF LCLWin32}, WinUtilPrn{$ENDIF};

type
  TPrintHelpersTest = class(TTestCase)
  private
    FFake: TFakePrinter;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestPrinterCountOfNoPrinterIsZero;
    procedure TestReadSetupReadsTheSelectedPrinter;
    procedure TestApplySetupSelectsThePrinterAndWritesItsSettings;
    procedure TestApplySetupLeavesWhatThePrinterDoesNotList;
    procedure TestApplySetupWithoutAPrinterDoesNothing;
    procedure TestPaperSizeInInchesTurnsWithTheOrientation;
    procedure TestMinimumMarginsAreWhatThePrinterCannotPrintOn;
    procedure TestTurningMarginsAndBack;
    procedure TestReverseLandscapeIsLandscape;
    procedure TestAFakePrinterHasNoDriverSheet;
    procedure TestLocaleNamesThatMeasureInInches;
    procedure TestSelectingKeepsThePrintersSettings;
  end;

  TPrintDialogFormTest = class(TTestCase)
  private
    FFake: TFakePrinter;
    FDlg: TTyPrintDialog;
    FForm: TTyPrintForm;
    FHelpSender: TObject;
    FHelpCount: Integer;
    procedure Build;
    procedure DialogHelp(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultsAreLcls;
    procedure TestListsThePrintersAndShowsTheSelectedOne;
    procedure TestStatusAndTypeFollowThePrinter;
    procedure TestTheOkButtonSaysPrint;
    procedure TestTitleReplacesTheCaption;
    procedure TestRangesFollowTheOptions;
    procedure TestSeedsThePageRange;
    procedure TestARangeTheOptionsDoNotOfferFallsBackToAll;
    procedure TestAFromPageBelowTheFirstStartsAtTheFirst;
    procedure TestTypingAPageNumberChoosesPages;
    procedure TestWriteToReturnsTheChoice;
    procedure TestReversedPagesComeBackInOrder;
    procedure TestCollateNeedsMoreThanOneCopy;
    procedure TestPrintToFileOnlyUnderItsOption;
    procedure TestPrintToFileWritesThePrintersFileName;
    procedure TestWithoutTheOptionTheApplicationsFileNameStays;
    procedure TestPrintToFileNeedsAName;
    procedure TestAnotherPrinterIsPutBackOnCancel;
    procedure TestAnotherPrinterStaysOnOK;
    procedure TestCancelKeepsEveryPrintersSettings;
    procedure TestCollateReachesThePrinter;
    procedure TestPrintToFileHiddenWhereThePrinterIgnoresFileName;
    procedure TestHelpUnderPoHelp;
    procedure TestNoPrinterWarnsOnlyUnderPoWarning;
  end;

  TPrinterSetupFormTest = class(TTestCase)
  private
    FFake: TFakePrinter;
    FForm: TTyPrinterSetupForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestListsThePapersAndTraysOfThePrinter;
    procedure TestAnotherPrinterKeepsThePaperItHas;
    procedure TestAnotherPrinterWithoutThePaperShowsItsOwn;
    procedure TestNothingReachesThePrinterBeforeOK;
    procedure TestWriteToWritesPaperTrayAndOrientation;
    procedure TestTheDriverSheetButtonOnlyWithADriverSheet;
    procedure TestALockedPrinterCannotBeChanged;
    procedure TestSeedSetupShowsTheSeed;
    procedure TestAReverseOrientationStaysWhileItsSideIsKept;
    procedure TestNoPrinterExecuteAnswersFalse;
    procedure TestAPrinterVisitedTwiceKeepsItsSettings;
    procedure TestAPrinterThatCannotBeOpenedIsReportedAndLeftAlone;
    procedure TestCancelUndoesWhatThePrintersSheetChanged;
  end;

  TPageSetupFormTest = class(TTestCase)
  private
    FFake: TFakePrinter;
    FDlg: TTyPageSetupDialog;
    FForm: TTyPageSetupForm;
    FDrawCount: Integer;
    FDrawPage, FDrawMargin: TRect;
    FDrawDefault: Boolean;
    procedure Build;
    procedure DrawPage(Sender: TObject; ACanvas: TCanvas; const APageRect, AMarginRect: TRect);
    function InkInside(const ARect: TRect): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDefaultsAreLcls;
    procedure TestUnits;
    procedure TestMarginsCountOnlyUnderPsoMargins;
    procedure TestMarginsComeBackInHundredthsOfAMillimetre;
    procedure TestInchesComeBackInThousandths;
    procedure TestDefaultUnitsAreResolvedAfterOK;
    procedure TestPageSizeComesBackTurned;
    procedure TestTheSizeUnderThePreview;
    procedure TestTheApplicationsMinimumMargins;
    procedure TestThePrintersMinimumMargins;
    procedure TestNoMinimumWithoutEitherOption;
    procedure TestTurningThePageTurnsTheMargins;
    procedure TestAMarginIsAtMostAlmostHalfThePage;
    procedure TestTheMarginBoxesShowTheirNumbersWhole;
    procedure TestTheDisableOptions;
    procedure TestHelpUnderPsoShowHelp;
    procedure TestThePreviewIsInProportion;
    procedure TestThePreviewDrawsTextBetweenTheMargins;
    procedure TestOnDrawPageReplacesTheContent;
    procedure TestPaperAndOrientationReachThePrinterOnOK;
    procedure TestGetDefaults;
    procedure TestNoPrinter;
    procedure TestAPaperWithoutASizeKeepsTheMargins;
    procedure TestAPaperWithoutASizeKeepsTheLastSize;
  end;

  { Against the machine's own printer: skipped where it has none. }
  TPrintRealPrinterTest = class(TTestCase)
  published
    procedure TestTheFormsReadTheSystemsPrinter;
    procedure TestTheDriverSheetIsOfferedWhereThereIsOne;
    procedure TestCancelKeepsTheSystemPrintersSettings;
    procedure TestCollateReachesTheSystemPrinter;
  end;

implementation

type
  TCountingPrintDialog = class(TTyPrintDialog)
  public
    Warnings: Integer;
  protected
    procedure ShowNoPrinterWarning; override;
  end;

  TFloatAcc = class(TTyFloatSpinEdit);

  { A setup form that counts what it would have shown in a message box. }
  TCountingSetupForm = class(TTyPrinterSetupForm)
  public
    Errors: Integer;
    LastError: string;
  protected
    procedure ShowPrinterError(const AText: string); override;
  end;

  TCountingPageSetupDialog = class(TTyPageSetupDialog)
  public
    Warnings: Integer;
  protected
    procedure ShowNoPrinterWarning; override;
  end;

procedure TCountingSetupForm.ShowPrinterError(const AText: string);
begin
  Inc(Errors);
  LastError := AText;
end;

function AnswerInches: Boolean;
begin
  Result := True;
end;

function AnswerMillimetres: Boolean;
begin
  Result := False;
end;

procedure TCountingPrintDialog.ShowNoPrinterWarning;
begin
  Inc(Warnings);
end;

procedure TCountingPageSetupDialog.ShowNoPrinterWarning;
begin
  Inc(Warnings);
end;

function Near(A, B, ATolerance: Double): Boolean;
begin
  Result := Abs(A - B) <= ATolerance;
end;

{ ============================================================ TPrintHelpersTest }

procedure TPrintHelpersTest.SetUp;
begin
  FFake := NewStandardFakePrinter;
end;

procedure TPrintHelpersTest.TearDown;
begin
  FreeAndNil(FFake);
end;

procedure TPrintHelpersTest.TestPrinterCountOfNoPrinterIsZero;
var
  empty: TFakePrinter;
begin
  AssertEquals('no printer implementation', 0, TyPrinterCount(nil));
  AssertEquals('the fake has four', 4, TyPrinterCount(FFake));
  empty := NewEmptyFakePrinter;
  try
    AssertEquals('an implementation with nothing installed', 0, TyPrinterCount(empty));
    AssertEquals('reading it gives no printer', -1, TyReadPrintSetup(empty).PrinterIndex);
  finally
    empty.Free;
  end;
end;

procedure TPrintHelpersTest.TestReadSetupReadsTheSelectedPrinter;
var
  s: TTyPrintSetup;
begin
  s := TyReadPrintSetup(FFake);
  AssertEquals('printer', 0, s.PrinterIndex);
  AssertEquals('paper', 'A4', s.PaperName);
  AssertEquals('tray', 'Tray 1', s.BinName);
  AssertTrue('portrait', s.Orientation = poPortrait);
  FFake.PrinterIndex := 1;
  s := TyReadPrintSetup(FFake);
  AssertEquals('the second printer', 1, s.PrinterIndex);
  AssertEquals('its paper', 'Letter', s.PaperName);
  AssertEquals('it has no tray', '', s.BinName);
  AssertTrue('it is landscape', s.Orientation = poLandscape);
end;

procedure TPrintHelpersTest.TestApplySetupSelectsThePrinterAndWritesItsSettings;
var
  s: TTyPrintSetup;
begin
  s.PrinterIndex := 2;
  s.PaperName := 'A4';
  s.BinName := 'Auto';
  s.Orientation := poLandscape;
  TyApplyPrintSetup(FFake, s);
  AssertEquals('the printer is selected', 2, FFake.PrinterIndex);
  AssertEquals('its paper', 'A4', FFake.Device(2).Paper);
  AssertTrue('its orientation', FFake.Device(2).Orientation = poLandscape);
  AssertEquals('the first printer was left alone', 'A4', FFake.Device(0).Paper);
  AssertTrue('the first printer was left alone (orientation)', FFake.Device(0).Orientation = poPortrait);
end;

procedure TPrintHelpersTest.TestApplySetupLeavesWhatThePrinterDoesNotList;
var
  s: TTyPrintSetup;
begin
  s.PrinterIndex := 1;
  s.PaperName := 'A4';          // Beta has Letter and Legal
  s.BinName := 'Tray 1';        // and no tray
  s.Orientation := poPortrait;
  TyApplyPrintSetup(FFake, s);
  AssertEquals('selected', 1, FFake.PrinterIndex);
  AssertEquals('a paper it does not list stays', 'Letter', FFake.Device(1).Paper);
  AssertEquals('a tray it does not list stays', '', FFake.Device(1).Bin);
  AssertTrue('the orientation is written', FFake.Device(1).Orientation = poPortrait);
end;

procedure TPrintHelpersTest.TestApplySetupWithoutAPrinterDoesNothing;
var
  s: TTyPrintSetup;
begin
  s.PrinterIndex := -1;
  s.PaperName := 'Letter';
  s.BinName := 'Tray 2';
  s.Orientation := poLandscape;
  TyApplyPrintSetup(FFake, s);
  AssertEquals('paper', 'A4', FFake.Device(0).Paper);
  AssertEquals('tray', 'Tray 1', FFake.Device(0).Bin);
  AssertTrue('orientation', FFake.Device(0).Orientation = poPortrait);
end;

procedure TPrintHelpersTest.TestPaperSizeInInchesTurnsWithTheOrientation;
var
  w, h: Double;
begin
  AssertTrue('A4 has a size', TyPaperSizeInches(FFake, 'A4', poPortrait, w, h));
  AssertTrue('A4 portrait width', Near(w, 4961 / 600, 1e-6));
  AssertTrue('A4 portrait height', Near(h, 7016 / 600, 1e-6));
  AssertTrue(TyPaperSizeInches(FFake, 'A4', poLandscape, w, h));
  AssertTrue('A4 landscape width', Near(w, 7016 / 600, 1e-6));
  AssertTrue('A4 landscape height', Near(h, 4961 / 600, 1e-6));
  { Beta is landscape and answers for its current paper turned: asked for portrait, portrait. }
  FFake.PrinterIndex := 1;
  AssertTrue(TyPaperSizeInches(FFake, 'Letter', poPortrait, w, h));
  AssertTrue('a turned answer is put upright', Near(w, 8.5, 1e-6) and Near(h, 11, 1e-6));
  AssertFalse('a paper the printer does not have', TyPaperSizeInches(FFake, 'A4', poPortrait, w, h));
end;

procedure TPrintHelpersTest.TestMinimumMarginsAreWhatThePrinterCannotPrintOn;
var
  m, t: TTyPageMargins;
begin
  AssertTrue(TyPrinterMinMarginsInches(FFake, poPortrait, m));
  AssertTrue('left', Near(m[tpsLeft], 100 / 600, 1e-9));
  AssertTrue('top', Near(m[tpsTop], 120 / 600, 1e-9));
  AssertTrue('right', Near(m[tpsRight], 100 / 600, 1e-9));
  AssertTrue('bottom', Near(m[tpsBottom], 140 / 600, 1e-9));
  AssertTrue(TyPrinterMinMarginsInches(FFake, poLandscape, t));
  m := TyTurnMargins(m, True);
  AssertTrue('asked for landscape, the border turns: left', Near(t[tpsLeft], m[tpsLeft], 1e-9));
  AssertTrue('top', Near(t[tpsTop], m[tpsTop], 1e-9));
  AssertTrue('bottom', Near(t[tpsBottom], m[tpsBottom], 1e-9));
end;

procedure TPrintHelpersTest.TestTurningMarginsAndBack;
var
  m, t: TTyPageMargins;
begin
  m[tpsLeft] := 1; m[tpsTop] := 2; m[tpsRight] := 3; m[tpsBottom] := 4;
  t := TyTurnMargins(m, True);
  AssertEquals('to landscape: the left is the old top', 2, t[tpsLeft], 0);
  AssertEquals('the top is the old right', 3, t[tpsTop], 0);
  AssertEquals('the right is the old bottom', 4, t[tpsRight], 0);
  AssertEquals('the bottom is the old left', 1, t[tpsBottom], 0);
  t := TyTurnMargins(t, False);
  AssertEquals('and back: left', 1, t[tpsLeft], 0);
  AssertEquals('top', 2, t[tpsTop], 0);
  AssertEquals('right', 3, t[tpsRight], 0);
  AssertEquals('bottom', 4, t[tpsBottom], 0);
end;

procedure TPrintHelpersTest.TestReverseLandscapeIsLandscape;
begin
  AssertTrue(TyIsLandscape(poLandscape));
  AssertTrue(TyIsLandscape(poReverseLandscape));
  AssertFalse(TyIsLandscape(poPortrait));
  AssertFalse(TyIsLandscape(poReversePortrait));
end;

{ The territory of a Unix locale name: what TyLocaleUsesInches reads from LC_ALL, LC_MEASUREMENT
  or LANG off Windows. }
procedure TPrintHelpersTest.TestLocaleNamesThatMeasureInInches;
begin
  AssertTrue('en_US.UTF-8', TyLocaleNameUsesInches('en_US.UTF-8'));
  AssertTrue('es_US', TyLocaleNameUsesInches('es_US'));
  AssertTrue('Liberia', TyLocaleNameUsesInches('en_LR.UTF-8'));
  AssertTrue('Myanmar', TyLocaleNameUsesInches('my_MM'));
  AssertTrue('a lower-case territory', TyLocaleNameUsesInches('en_us.utf8'));
  AssertFalse('en_GB.UTF-8', TyLocaleNameUsesInches('en_GB.UTF-8'));
  AssertFalse('de_DE@euro', TyLocaleNameUsesInches('de_DE@euro'));
  AssertFalse('zh_CN.UTF-8', TyLocaleNameUsesInches('zh_CN.UTF-8'));
  AssertFalse('a territory that only starts like US', TyLocaleNameUsesInches('en_USA'));
  AssertFalse('C', TyLocaleNameUsesInches('C'));
  AssertFalse('POSIX', TyLocaleNameUsesInches('POSIX'));
  AssertFalse('nothing', TyLocaleNameUsesInches(''));
end;

{ LCL's printers load a printer's defaults whenever it is selected (the fake does too): what an
  application had set on it survives only when somebody keeps it. }
procedure TPrintHelpersTest.TestSelectingKeepsThePrintersSettings;
begin
  FFake.Device(2).Copies := 4;
  FFake.Device(2).Paper := 'A4';
  FFake.Device(2).Collate := True;
  TySelectPrinterKeepingSettings(FFake, 2);
  AssertEquals('selected', 2, FFake.PrinterIndex);
  AssertEquals('its copies', 4, FFake.Device(2).Copies);
  AssertEquals('its paper', 'A4', FFake.Device(2).Paper);
  AssertTrue('its collation', FFake.Device(2).Collate);
  FFake.PrinterIndex := 0;
  FFake.PrinterIndex := 2;
  AssertEquals('precondition: a plain selection loads the defaults', 1, FFake.Device(2).Copies);
end;

procedure TPrintHelpersTest.TestAFakePrinterHasNoDriverSheet;
begin
  AssertFalse('the sheet is the Windows printer''s', TyPrinterHasNativeProperties(FFake));
  AssertFalse('and showing it says so', TyShowNativePrinterProperties(FFake));
  AssertFalse('nor without a printer', TyPrinterHasNativeProperties(nil));
end;

{ ============================================================ TPrintDialogFormTest }

procedure TPrintDialogFormTest.SetUp;
begin
  FFake := NewStandardFakePrinter;
  UseFakePrinter(FFake);
  FDlg := TTyPrintDialog.Create(nil);
  FForm := nil;
  FHelpSender := nil;
  FHelpCount := 0;
end;

procedure TPrintDialogFormTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FDlg);
  PutBackPrinter;
  FreeAndNil(FFake);
end;

procedure TPrintDialogFormTest.Build;
begin
  FreeAndNil(FForm);
  FForm := FDlg.BuildForm;
end;

procedure TPrintDialogFormTest.DialogHelp(Sender: TObject);
begin
  FHelpSender := Sender;
  Inc(FHelpCount);
end;

procedure TPrintDialogFormTest.TestDefaultsAreLcls;
begin
  AssertEquals('Copies', 1, FDlg.Copies);
  AssertTrue('PrintRange', FDlg.PrintRange = prAllPages);
  AssertTrue('Options', FDlg.Options = []);
  AssertEquals('FromPage', 0, FDlg.FromPage);
  AssertEquals('ToPage', 0, FDlg.ToPage);
  AssertFalse('Collate', FDlg.Collate);
  AssertFalse('PrintToFile', FDlg.PrintToFile);
end;

procedure TPrintDialogFormTest.TestListsThePrintersAndShowsTheSelectedOne;
begin
  FFake.PrinterIndex := 2;
  Build;
  AssertEquals('every printer', 4, FForm.PrinterCombo.Items.Count);
  AssertEquals('by name', 'Beta Inkjet', FForm.PrinterCombo.Items[1]);
  AssertEquals('the selected one', 2, FForm.PrinterCombo.ItemIndex);
  AssertTrue('its state', Pos(rsPrnStateReady, FForm.StatusText) = 1);
  AssertTrue('and that it takes no jobs', Pos(rsPrnStateRejecting, FForm.StatusText) > 0);
  AssertEquals('its kind', rsPrnTypeLocal, FForm.TypeText);
end;

procedure TPrintDialogFormTest.TestStatusAndTypeFollowThePrinter;
begin
  Build;
  AssertEquals('Alpha', rsPrnStateReady, FForm.StatusText);
  FForm.SelectPrinter(1);
  AssertEquals('Beta is stopped', rsPrnStateStopped, FForm.StatusText);
  AssertEquals('Beta is on the network', rsPrnTypeNetwork, FForm.TypeText);
end;

procedure TPrintDialogFormTest.TestTheOkButtonSaysPrint;
begin
  Build;
  AssertEquals('the default button', rsPrnPrintButton, FForm.Buttons[0].Caption);
  AssertTrue('it is the default', FForm.Buttons[0].Default);
end;

procedure TPrintDialogFormTest.TestTitleReplacesTheCaption;
begin
  Build;
  AssertEquals('no title: the dialog''s own', rsPrnPrintTitle, FForm.Caption);
  FDlg.Title := 'Print the report';
  Build;
  AssertEquals('a title', 'Print the report', FForm.Caption);
end;

procedure TPrintDialogFormTest.TestRangesFollowTheOptions;
begin
  Build;
  AssertTrue('all pages, always', FForm.RangeRadio(prAllPages).Enabled);
  AssertFalse('no page numbers without poPageNums', FForm.RangeRadio(prPageNums).Enabled);
  AssertFalse('nor the current page', FForm.RangeRadio(prCurrentPage).Enabled);
  AssertFalse('no selection without poSelection', FForm.RangeRadio(prSelection).Enabled);
  AssertFalse('the page boxes are grey', FForm.FromEdit.Enabled or FForm.ToEdit.Enabled);
  FDlg.Options := [poPageNums];
  Build;
  AssertTrue('pages', FForm.RangeRadio(prPageNums).Enabled);
  AssertTrue('the current page goes with them, as LCL''s', FForm.RangeRadio(prCurrentPage).Enabled);
  AssertFalse('still no selection', FForm.RangeRadio(prSelection).Enabled);
  AssertTrue('the page boxes', FForm.FromEdit.Enabled and FForm.ToEdit.Enabled);
  FDlg.Options := [poSelection];
  Build;
  AssertTrue('the selection', FForm.RangeRadio(prSelection).Enabled);
  AssertFalse('and no pages', FForm.RangeRadio(prPageNums).Enabled);
end;

procedure TPrintDialogFormTest.TestSeedsThePageRange;
begin
  FDlg.Options := [poPageNums];
  FDlg.PrintRange := prPageNums;
  FDlg.MinPage := 1;
  FDlg.MaxPage := 10;
  FDlg.FromPage := 3;
  FDlg.ToPage := 7;
  Build;
  AssertTrue('the range', FForm.SelectedRange = prPageNums);
  AssertEquals('from', 3, FForm.FromEdit.Value);
  AssertEquals('to', 7, FForm.ToEdit.Value);
  AssertEquals('the last page there is', 10, FForm.ToEdit.MaxValue);
  AssertEquals('the first', 1, FForm.FromEdit.MinValue);
  FDlg.PrintRange := prCurrentPage;
  Build;
  AssertTrue('the current page', FForm.SelectedRange = prCurrentPage);
end;

procedure TPrintDialogFormTest.TestARangeTheOptionsDoNotOfferFallsBackToAll;
begin
  FDlg.PrintRange := prSelection;
  Build;
  AssertTrue(FForm.SelectedRange = prAllPages);
end;

procedure TPrintDialogFormTest.TestAFromPageBelowTheFirstStartsAtTheFirst;
begin
  FDlg.Options := [poPageNums];
  FDlg.MinPage := 2;
  FDlg.MaxPage := 9;
  Build;
  AssertEquals('from', 2, FForm.FromEdit.Value);
  AssertEquals('to', 2, FForm.ToEdit.Value);
end;

procedure TPrintDialogFormTest.TestTypingAPageNumberChoosesPages;
begin
  FDlg.Options := [poPageNums];
  Build;
  AssertTrue('precondition: all pages', FForm.SelectedRange = prAllPages);
  FForm.FromEdit.Value := 4;
  AssertTrue(FForm.SelectedRange = prPageNums);
end;

procedure TPrintDialogFormTest.TestWriteToReturnsTheChoice;
begin
  FDlg.Options := [poPageNums];
  Build;
  FForm.CopiesEdit.Value := 3;
  FForm.CollateCheck.Checked := True;
  FForm.FromEdit.Value := 2;
  FForm.ToEdit.Value := 5;
  FForm.SelectRange(prPageNums);
  FForm.WriteTo(FDlg);
  AssertEquals('copies', 3, FDlg.Copies);
  AssertTrue('collate', FDlg.Collate);
  AssertTrue('the range', FDlg.PrintRange = prPageNums);
  AssertEquals('from', 2, FDlg.FromPage);
  AssertEquals('to', 5, FDlg.ToPage);
  AssertEquals('the printer prints that many', 3, FFake.Device(0).Copies);
end;

procedure TPrintDialogFormTest.TestReversedPagesComeBackInOrder;
begin
  FDlg.Options := [poPageNums];
  Build;
  FForm.FromEdit.Value := 5;
  FForm.ToEdit.Value := 2;
  FForm.WriteTo(FDlg);
  AssertEquals('from', 2, FDlg.FromPage);
  AssertEquals('to', 5, FDlg.ToPage);
end;

procedure TPrintDialogFormTest.TestCollateNeedsMoreThanOneCopy;
begin
  FDlg.Collate := True;
  Build;
  AssertFalse('one copy: nothing to collate', FForm.CollateCheck.Enabled);
  FForm.CopiesEdit.Value := 2;
  AssertTrue('two', FForm.CollateCheck.Enabled);
  FForm.CopiesEdit.Value := 1;
  AssertFalse('back to one: grey again', FForm.CollateCheck.Enabled);
  FForm.WriteTo(FDlg);
  AssertFalse('one copy is never collated', FDlg.Collate);
end;

procedure TPrintDialogFormTest.TestPrintToFileOnlyUnderItsOption;
begin
  Build;
  AssertFalse('no box', FForm.PrintToFileCheck.Visible);
  AssertFalse('no file name', FForm.FileNameEdit.Visible);
  FDlg.Options := [poPrintToFile];
  Build;
  AssertTrue('the box', FForm.PrintToFileCheck.Visible);
  AssertTrue('it can be ticked', FForm.PrintToFileCheck.Enabled);
  AssertTrue('the file name', FForm.FileNameEdit.Visible);
  AssertFalse('which waits for the tick', FForm.FileNameEdit.Enabled);
  FForm.PrintToFileCheck.Checked := True;
  AssertTrue('ticked', FForm.FileNameEdit.Enabled);
  FDlg.Options := [poPrintToFile, poDisablePrintToFile];
  Build;
  AssertTrue('shown', FForm.PrintToFileCheck.Visible);
  AssertFalse('but grey', FForm.PrintToFileCheck.Enabled);
end;

procedure TPrintDialogFormTest.TestPrintToFileWritesThePrintersFileName;
begin
  FDlg.Options := [poPrintToFile];
  Build;
  FForm.PrintToFileCheck.Checked := True;
  FForm.FileNameEdit.FileName := 'C:\out\report.prn';
  FForm.WriteTo(FDlg);
  AssertTrue('the dialog says so', FDlg.PrintToFile);
  AssertEquals('and where', 'C:\out\report.prn', FDlg.FileName);
  AssertEquals('the printer writes there', 'C:\out\report.prn', FFake.FileName);
  Build;
  AssertTrue('the next time it starts ticked', FForm.PrintToFileCheck.Checked);
  AssertEquals('with the name', 'C:\out\report.prn', FForm.FileNameEdit.FileName);
  FForm.PrintToFileCheck.Checked := False;
  FForm.WriteTo(FDlg);
  AssertFalse('not ticked', FDlg.PrintToFile);
  AssertEquals('the printer prints again', '', FFake.FileName);
end;

procedure TPrintDialogFormTest.TestWithoutTheOptionTheApplicationsFileNameStays;
begin
  FFake.FileName := 'app.prn';
  FDlg.PrintToFile := True;
  Build;
  FForm.WriteTo(FDlg);
  AssertEquals('the dialog did not show the box: the file name is the application''s', 'app.prn',
    FFake.FileName);
  AssertFalse('and it does not print to a file it never offered', FDlg.PrintToFile);
end;

procedure TPrintDialogFormTest.TestPrintToFileNeedsAName;
begin
  FDlg.Options := [poPrintToFile];
  Build;
  FForm.ModalResult := mrOK;
  AssertTrue('not ticked: OK', FForm.CloseQuery);
  FForm.PrintToFileCheck.Checked := True;
  FForm.ModalResult := mrOK;
  AssertFalse('ticked without a name: stays', FForm.CloseQuery);
  FForm.ModalResult := mrCancel;
  AssertTrue('Cancel always closes', FForm.CloseQuery);
  FForm.FileNameEdit.FileName := 'out.prn';
  FForm.ModalResult := mrOK;
  AssertTrue('with a name', FForm.CloseQuery);
end;

procedure TPrintDialogFormTest.TestAnotherPrinterIsPutBackOnCancel;
begin
  FFake.Device(0).Copies := 3;
  FFake.Device(0).Paper := 'Letter';
  FFake.Device(0).Bin := 'Tray 2';
  FFake.Device(0).Orientation := poLandscape;
  Build;
  FForm.SelectPrinter(1);
  AssertEquals('the printer is selected to show its papers', 1, FFake.PrinterIndex);
  FreeAndNil(FForm);
  AssertEquals('Cancel puts the first back', 0, FFake.PrinterIndex);
  AssertEquals('as it was', 'Letter', FFake.Device(0).Paper);
  AssertEquals('as it was (tray)', 'Tray 2', FFake.Device(0).Bin);
  AssertTrue('as it was (orientation)', FFake.Device(0).Orientation = poLandscape);
  AssertEquals('as it was (copies)', 3, FFake.Device(0).Copies);
end;

procedure TPrintDialogFormTest.TestAnotherPrinterStaysOnOK;
begin
  Build;
  FForm.SelectPrinter(2);
  FForm.WriteTo(FDlg);
  FreeAndNil(FForm);
  AssertEquals(2, FFake.PrinterIndex);
end;

{ Every printer the dialog visited is as it was after Cancel: selecting one loaded its defaults,
  and its settings were kept over that. }
procedure TPrintDialogFormTest.TestCancelKeepsEveryPrintersSettings;
begin
  FFake.Device(0).Copies := 3;
  FFake.Device(0).Collate := True;
  FFake.Device(1).Copies := 2;
  FFake.Device(1).Paper := 'Legal';
  Build;
  FForm.SelectPrinter(1);
  AssertEquals('the second printer is shown as it was set', 'Legal', FForm.Setup.PaperName);
  FForm.SelectPrinter(2);
  FreeAndNil(FForm);
  AssertEquals('the first printer', 0, FFake.PrinterIndex);
  AssertEquals('its copies', 3, FFake.Device(0).Copies);
  AssertTrue('its collation', FFake.Device(0).Collate);
  AssertEquals('the second printer''s copies', 2, FFake.Device(1).Copies);
  AssertEquals('its paper', 'Legal', FFake.Device(1).Paper);
end;

procedure TPrintDialogFormTest.TestCollateReachesThePrinter;
begin
  Build;
  FForm.CopiesEdit.Value := 2;
  FForm.CollateCheck.Checked := True;
  FForm.WriteTo(FDlg);
  AssertTrue('collated', FFake.Device(0).Collate);
  Build;
  FForm.CopiesEdit.Value := 2;
  FForm.CollateCheck.Checked := False;
  FForm.WriteTo(FDlg);
  AssertFalse('and not', FFake.Device(0).Collate);
end;

{ Qt's and Cocoa's printers never read Printer.FileName: the box would print on paper. }
procedure TPrintDialogFormTest.TestPrintToFileHiddenWhereThePrinterIgnoresFileName;
begin
  FakePrintsToFile := False;
  try
    FFake.FileName := 'app.prn';
    FDlg.Options := [poPrintToFile];
    FDlg.PrintToFile := True;
    FDlg.FileName := 'out.prn';
    Build;
    AssertFalse('no box', FForm.PrintToFileCheck.Visible);
    AssertFalse('no file name', FForm.FileNameEdit.Visible);
    FForm.ModalResult := mrOK;
    AssertTrue('nothing to fill in', FForm.CloseQuery);
    FForm.WriteTo(FDlg);
    AssertFalse('it does not print to a file', FDlg.PrintToFile);
    AssertEquals('the printer''s file name is left alone', 'app.prn', FFake.FileName);
  finally
    FakePrintsToFile := True;
  end;
end;

procedure TPrintDialogFormTest.TestHelpUnderPoHelp;
begin
  FDlg.OnHelpClicked := @DialogHelp;
  Build;
  AssertTrue('no Help', (FForm.HelpButton = nil) or not FForm.HelpButton.Visible);
  FDlg.Options := [poHelp];
  Build;
  AssertNotNull('Help', FForm.HelpButton);
  AssertTrue('shown', FForm.HelpButton.Visible);
  FForm.HelpButton.Click;
  AssertEquals('fired', 1, FHelpCount);
  AssertTrue('by the dialog', FHelpSender = FDlg);
end;

procedure TPrintDialogFormTest.TestNoPrinterWarnsOnlyUnderPoWarning;
var
  empty: TFakePrinter;
  d: TCountingPrintDialog;
begin
  empty := NewEmptyFakePrinter;
  d := TCountingPrintDialog.Create(nil);
  try
    UseFakePrinter(empty);
    AssertFalse('nothing to print on', d.Execute);
    AssertEquals('quietly', 0, d.Warnings);
    d.Options := [poWarning];
    AssertFalse(d.Execute);
    AssertEquals('poWarning says so', 1, d.Warnings);
  finally
    UseFakePrinter(FFake);
    d.Free;
    empty.Free;
  end;
end;

{ ============================================================ TPrinterSetupFormTest }

procedure TPrinterSetupFormTest.SetUp;
begin
  FFake := NewStandardFakePrinter;
  UseFakePrinter(FFake);
  FForm := nil;
end;

procedure TPrinterSetupFormTest.TearDown;
begin
  FreeAndNil(FForm);
  PutBackPrinter;
  FreeAndNil(FFake);
end;

procedure TPrinterSetupFormTest.TestListsThePapersAndTraysOfThePrinter;
var
  d: TTyPrinterSetupDialog;
begin
  d := TTyPrinterSetupDialog.Create(nil);
  try
    FForm := d.BuildForm;
  finally
    d.Free;
  end;
  AssertEquals('the title', rsPrnPrinterSetupTitle, FForm.Caption);
  AssertEquals('papers', 3, FForm.PaperCombo.Items.Count);
  AssertEquals('the one it is on', 'A4', FForm.PaperCombo.Items[FForm.PaperCombo.ItemIndex]);
  AssertEquals('trays', 3, FForm.BinCombo.Items.Count);
  AssertEquals('the tray', 'Tray 1', FForm.BinCombo.Items[FForm.BinCombo.ItemIndex]);
  AssertTrue('portrait', FForm.PortraitRadio.Checked and not FForm.LandscapeRadio.Checked);
end;

procedure TPrinterSetupFormTest.TestAnotherPrinterKeepsThePaperItHas;
begin
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  FForm.SelectPrinter(2);
  AssertEquals('Gamma''s papers', 3, FForm.PaperCombo.Items.Count);
  AssertEquals('A4 stays: Gamma has it', 'A4', FForm.PaperCombo.Items[FForm.PaperCombo.ItemIndex]);
  AssertEquals('the setup too', 'A4', FForm.Setup.PaperName);
  AssertEquals('Gamma''s tray', 'Auto', FForm.BinCombo.Items[FForm.BinCombo.ItemIndex]);
end;

procedure TPrinterSetupFormTest.TestAnotherPrinterWithoutThePaperShowsItsOwn;
begin
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  FForm.SelectPrinter(1);
  AssertEquals('Beta has no A4: its own', 'Letter', FForm.PaperCombo.Items[FForm.PaperCombo.ItemIndex]);
  AssertEquals('no trays', 0, FForm.BinCombo.Items.Count);
  AssertFalse('so the box is grey', FForm.BinCombo.Enabled);
  AssertTrue('the orientation is the user''s, not Beta''s', FForm.PortraitRadio.Checked);
end;

procedure TPrinterSetupFormTest.TestNothingReachesThePrinterBeforeOK;
begin
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  FForm.SelectPaper('Letter');
  FForm.SelectBin('Manual feed');
  FForm.SelectOrientation(poLandscape);
  AssertEquals('paper', 'A4', FFake.Device(0).Paper);
  AssertEquals('tray', 'Tray 1', FFake.Device(0).Bin);
  AssertTrue('orientation', FFake.Device(0).Orientation = poPortrait);
  FreeAndNil(FForm);
  AssertEquals('nor after Cancel', 'A4', FFake.Device(0).Paper);
end;

procedure TPrinterSetupFormTest.TestWriteToWritesPaperTrayAndOrientation;
begin
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  FForm.SelectPaper('Letter');
  FForm.SelectBin('Manual feed');
  FForm.SelectOrientation(poLandscape);
  AssertTrue('the radio follows', FForm.LandscapeRadio.Checked);
  FForm.WriteTo(nil);
  AssertEquals('paper', 'Letter', FFake.Device(0).Paper);
  AssertEquals('tray', 'Manual feed', FFake.Device(0).Bin);
  AssertTrue('orientation', FFake.Device(0).Orientation = poLandscape);
end;

procedure TPrinterSetupFormTest.TestTheDriverSheetButtonOnlyWithADriverSheet;
begin
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  AssertNotNull(FForm.PropertiesButton);
  AssertFalse('a printer without one', FForm.PropertiesButton.Visible);
end;

procedure TPrinterSetupFormTest.TestALockedPrinterCannotBeChanged;
begin
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  AssertTrue('precondition', FForm.PrinterCombo.Enabled);
  FForm.LockPrinter;
  AssertFalse(FForm.PrinterCombo.Enabled);
  AssertEquals('it still shows the printer', 0, FForm.PrinterCombo.ItemIndex);
end;

procedure TPrinterSetupFormTest.TestSeedSetupShowsTheSeed;
var
  s: TTyPrintSetup;
begin
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  s := FForm.Setup;
  s.PaperName := 'A5';
  s.BinName := 'Tray 2';
  s.Orientation := poLandscape;
  FForm.SeedSetup(s);
  AssertEquals('paper', 'A5', FForm.PaperCombo.Items[FForm.PaperCombo.ItemIndex]);
  AssertEquals('tray', 'Tray 2', FForm.BinCombo.Items[FForm.BinCombo.ItemIndex]);
  AssertTrue('orientation', FForm.LandscapeRadio.Checked);
  AssertEquals('and nothing written', 'A4', FFake.Device(0).Paper);
end;

procedure TPrinterSetupFormTest.TestAReverseOrientationStaysWhileItsSideIsKept;
begin
  FFake.Device(0).Orientation := poReverseLandscape;
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  AssertTrue('shown as landscape', FForm.LandscapeRadio.Checked);
  FForm.SelectOrientation(poLandscape);
  FForm.WriteTo(nil);
  AssertTrue('still the reverse one', FFake.Device(0).Orientation = poReverseLandscape);
end;

procedure TPrinterSetupFormTest.TestAPrinterVisitedTwiceKeepsItsSettings;
begin
  FFake.Device(0).Copies := 3;
  FFake.Device(0).Collate := True;
  FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
  FForm.SelectPrinter(2);
  FForm.SelectPrinter(0);
  FForm.WriteTo(nil);
  AssertEquals('copies', 3, FFake.Device(0).Copies);
  AssertTrue('collation', FFake.Device(0).Collate);
end;

{ OpenPrinter fails for Delta: the dialog says so and stays on the printer it was on, which is
  open again and as it was. }
procedure TPrinterSetupFormTest.TestAPrinterThatCannotBeOpenedIsReportedAndLeftAlone;
var
  f: TCountingSetupForm;
begin
  FFake.Device(0).Copies := 3;
  f := TCountingSetupForm.CreateFor(nil, FFake) as TCountingSetupForm;
  FForm := f;
  f.SelectPrinter(3);
  AssertEquals('said once', 1, f.Errors);
  AssertTrue('naming the printer', Pos('Delta Offline', f.LastError) > 0);
  AssertEquals('the box is back on the first printer', 0, f.PrinterCombo.ItemIndex);
  AssertEquals('so is the setup', 0, f.Setup.PrinterIndex);
  AssertEquals('so is the printer', 0, FFake.PrinterIndex);
  AssertEquals('which is open again', 0, FFake.OpenDevice);
  AssertEquals('and as it was', 3, FFake.Device(0).Copies);
  { The way the user does it: picked in the box. }
  f.PrinterCombo.ItemIndex := 3;
  AssertEquals('picked in the box: said again', 2, f.Errors);
  AssertEquals('and the box goes back to the printer that is used', 0, f.PrinterCombo.ItemIndex);
end;

{ The printer's own sheet changes the printer as it closes. Cancel gives every printer the form
  touched the settings it had when the form first touched it -- also one it left and came back
  to, also one whose sheet was opened after it was selected. }
procedure TPrinterSetupFormTest.TestCancelUndoesWhatThePrintersSheetChanged;
begin
  FakeHasSheet := True;
  try
    FFake.Device(0).Copies := 3;
    FFake.Device(1).Copies := 2;
    FForm := TTyPrinterSetupForm.CreateFor(nil, FFake);
    AssertTrue('the sheet''s button', FForm.PropertiesButton.Visible);
    FForm.PropertiesButton.Click;
    AssertEquals('the sheet changed the printer', 7, FFake.Device(0).Copies);
    AssertTrue('and the form shows what it changed', FForm.LandscapeRadio.Checked);
    FForm.SelectPrinter(1);
    FForm.PropertiesButton.Click;
    AssertEquals('the second printer''s sheet', 7, FFake.Device(1).Copies);
    FForm.SelectPrinter(0);
    AssertEquals('back on the first printer, as the sheet left it', 7, FFake.Device(0).Copies);
    FreeAndNil(FForm);
    AssertEquals('the first printer', 0, FFake.PrinterIndex);
    AssertEquals('its copies', 3, FFake.Device(0).Copies);
    AssertTrue('its orientation', FFake.Device(0).Orientation = poPortrait);
    AssertEquals('the second printer''s copies', 2, FFake.Device(1).Copies);
  finally
    FakeHasSheet := False;
  end;
end;

procedure TPrinterSetupFormTest.TestNoPrinterExecuteAnswersFalse;
var
  empty: TFakePrinter;
  d: TTyPrinterSetupDialog;
begin
  empty := NewEmptyFakePrinter;
  d := TTyPrinterSetupDialog.Create(nil);
  try
    UseFakePrinter(empty);
    AssertFalse(d.Execute);
  finally
    UseFakePrinter(FFake);
    d.Free;
    empty.Free;
  end;
end;

{ ============================================================ TPageSetupFormTest }

procedure TPageSetupFormTest.SetUp;
begin
  FFake := NewStandardFakePrinter;
  UseFakePrinter(FFake);
  FDlg := TTyPageSetupDialog.Create(nil);
  FDlg.Units := pmMillimeters;
  FForm := nil;
  FDrawCount := 0;
  FDrawDefault := False;
end;

procedure TPageSetupFormTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FDlg);
  PutBackPrinter;
  FreeAndNil(FFake);
end;

procedure TPageSetupFormTest.Build;
begin
  FreeAndNil(FForm);
  FForm := FDlg.BuildForm;
end;

procedure TPageSetupFormTest.DrawPage(Sender: TObject; ACanvas: TCanvas; const APageRect,
  AMarginRect: TRect);
begin
  Inc(FDrawCount);
  FDrawPage := APageRect;
  FDrawMargin := AMarginRect;
  if FDrawDefault then FDlg.DrawDefaultPage(ACanvas, APageRect, AMarginRect);
end;

{ How many pixels of ARect, on the preview rendered as it would be on screen, are not paper. }
function TPageSetupFormTest.InkInside(const ARect: TRect): Integer;
var
  bmp: TBitmap;
  x, y: Integer;
  c: TColor;
begin
  Result := 0;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf24bit;
    bmp.SetSize(FForm.Preview.Width, FForm.Preview.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    FForm.Preview.RenderTo(bmp.Canvas);
    for y := ARect.Top to ARect.Bottom - 1 do
      for x := ARect.Left to ARect.Right - 1 do
      begin
        c := ColorToRGB(bmp.Canvas.Pixels[x, y]);
        if Red(c) < 225 then Inc(Result);
      end;
  finally
    bmp.Free;
  end;
end;

procedure TPageSetupFormTest.TestDefaultsAreLcls;
var
  d: TTyPageSetupDialog;
begin
  d := TTyPageSetupDialog.Create(nil);
  try
    AssertTrue('Options', d.Options = [psoDefaultMinMargins]);
    AssertTrue('Units', d.Units = pmDefault);
    AssertEquals('MarginLeft', 0, d.MarginLeft);
    AssertEquals('MinMarginLeft', 400, d.MinMarginLeft);
    AssertEquals('MinMarginBottom', 400, d.MinMarginBottom);
    AssertEquals('PageWidth', 0, d.PageWidth);
  finally
    d.Free;
  end;
end;

procedure TPageSetupFormTest.TestUnits;
begin
  Build;
  AssertTrue('millimetres', FForm.DisplayUnits = pmMillimeters);
  FDlg.Units := pmInches;
  Build;
  AssertTrue('inches', FForm.DisplayUnits = pmInches);
  FDlg.Units := pmDefault;
  try
    TyLocaleUsesInchesHook := @AnswerInches;
    Build;
    AssertTrue('a locale in inches', FForm.DisplayUnits = pmInches);
    TyLocaleUsesInchesHook := @AnswerMillimetres;
    Build;
    AssertTrue('a metric locale', FForm.DisplayUnits = pmMillimeters);
  finally
    TyLocaleUsesInchesHook := nil;
  end;
end;

procedure TPageSetupFormTest.TestMarginsCountOnlyUnderPsoMargins;
begin
  FDlg.MarginLeft := 2000;
  FDlg.Options := [];
  Build;
  AssertEquals('without psoMargins: an inch', 25.4, FForm.MarginValue(tpsLeft), 1e-6);
  FDlg.Options := [psoMargins];
  Build;
  AssertEquals('with it: 20 mm', 20, FForm.MarginValue(tpsLeft), 1e-6);
end;

procedure TPageSetupFormTest.TestMarginsComeBackInHundredthsOfAMillimetre;
begin
  FDlg.Options := [psoMargins];
  Build;
  FForm.SetMarginValue(tpsLeft, 15);
  FForm.SetMarginValue(tpsTop, 20);
  FForm.SetMarginValue(tpsRight, 25);
  FForm.SetMarginValue(tpsBottom, 30);
  FForm.WriteTo(FDlg);
  AssertEquals('left', 1500, FDlg.MarginLeft);
  AssertEquals('top', 2000, FDlg.MarginTop);
  AssertEquals('right', 2500, FDlg.MarginRight);
  AssertEquals('bottom', 3000, FDlg.MarginBottom);
  AssertTrue('in millimetres', FDlg.Units = pmMillimeters);
end;

procedure TPageSetupFormTest.TestInchesComeBackInThousandths;
begin
  FDlg.Units := pmInches;
  FDlg.Options := [psoMargins];
  FDlg.MarginTop := 750;
  Build;
  AssertEquals('seeded in thousandths', 0.75, FForm.MarginValue(tpsTop), 1e-6);
  FForm.SetMarginValue(tpsLeft, 0.5);
  FForm.WriteTo(FDlg);
  AssertEquals('left', 500, FDlg.MarginLeft);
  AssertEquals('top', 750, FDlg.MarginTop);
  AssertTrue('in inches', FDlg.Units = pmInches);
end;

procedure TPageSetupFormTest.TestDefaultUnitsAreResolvedAfterOK;
begin
  try
    TyLocaleUsesInchesHook := @AnswerInches;
    FDlg.Units := pmDefault;
    Build;
    FForm.WriteTo(FDlg);
    AssertTrue('inches', FDlg.Units = pmInches);
    AssertEquals('an inch in thousandths', 1000, FDlg.MarginLeft);
    TyLocaleUsesInchesHook := @AnswerMillimetres;
    FDlg.Units := pmDefault;
    Build;
    FForm.WriteTo(FDlg);
    AssertTrue('millimetres', FDlg.Units = pmMillimeters);
    AssertEquals('an inch in hundredths of a millimetre', 2540, FDlg.MarginLeft);
  finally
    TyLocaleUsesInchesHook := nil;
  end;
end;

procedure TPageSetupFormTest.TestPageSizeComesBackTurned;
begin
  Build;
  FForm.WriteTo(FDlg);
  AssertEquals('A4 width', Round(4961 / 600 * 2540), FDlg.PageWidth);
  AssertEquals('A4 height', Round(7016 / 600 * 2540), FDlg.PageHeight);
  Build;
  FForm.SelectOrientation(poLandscape);
  FForm.WriteTo(FDlg);
  AssertEquals('landscape width', Round(7016 / 600 * 2540), FDlg.PageWidth);
  AssertEquals('landscape height', Round(4961 / 600 * 2540), FDlg.PageHeight);
end;

procedure TPageSetupFormTest.TestTheSizeUnderThePreview;
begin
  Build;
  AssertEquals(Format(rsPrnPageSizeFmt, ['210', '297', rsPrnUnitMm]), FForm.SizeText);
  FForm.SelectPaper('Letter');
  AssertEquals('another paper', Format(rsPrnPageSizeFmt, ['215.9', '279.4', rsPrnUnitMm]),
    FForm.SizeText);
end;

procedure TPageSetupFormTest.TestTheApplicationsMinimumMargins;
begin
  FDlg.Options := [psoMargins, psoMinMargins];
  FDlg.MinMarginLeft := 1000;
  FDlg.MarginLeft := 500;
  FDlg.MarginTop := 3000;
  Build;
  AssertEquals('the least left margin', 10, FForm.MinMargin(tpsLeft), 1e-6);
  AssertEquals('the box''s least', 10, FForm.MarginEdit(tpsLeft).MinValue, 1e-6);
  AssertEquals('a margin under it is raised to it', 10, FForm.MarginValue(tpsLeft), 1e-6);
  AssertEquals('one above it stays', 30, FForm.MarginValue(tpsTop), 1e-6);
end;

procedure TPageSetupFormTest.TestThePrintersMinimumMargins;
begin
  FDlg.Options := [psoMargins, psoDefaultMinMargins];
  Build;
  AssertEquals('left', 100 / 600 * 25.4, FForm.MinMargin(tpsLeft), 1e-6);
  AssertEquals('bottom', 140 / 600 * 25.4, FForm.MinMargin(tpsBottom), 1e-6);
  AssertEquals('a margin of 0 is raised to it', 100 / 600 * 25.4, FForm.MarginValue(tpsLeft), 1e-6);
end;

procedure TPageSetupFormTest.TestNoMinimumWithoutEitherOption;
begin
  FDlg.Options := [psoMargins];
  Build;
  AssertEquals(0, FForm.MinMargin(tpsLeft), 0);
  AssertEquals('a margin of 0 stays', 0, FForm.MarginValue(tpsLeft), 0);
end;

procedure TPageSetupFormTest.TestTurningThePageTurnsTheMargins;
begin
  FDlg.Options := [psoMargins];
  FDlg.MarginLeft := 1000;
  FDlg.MarginTop := 2000;
  FDlg.MarginRight := 3000;
  FDlg.MarginBottom := 4000;
  Build;
  FForm.SelectOrientation(poLandscape);
  AssertEquals('left', 20, FForm.MarginValue(tpsLeft), 1e-6);
  AssertEquals('top', 30, FForm.MarginValue(tpsTop), 1e-6);
  AssertEquals('right', 40, FForm.MarginValue(tpsRight), 1e-6);
  AssertEquals('bottom', 10, FForm.MarginValue(tpsBottom), 1e-6);
end;

procedure TPageSetupFormTest.TestAMarginIsAtMostAlmostHalfThePage;
begin
  Build;
  AssertEquals('45 % of the width', FForm.PageWidth * 0.45, FForm.MarginEdit(tpsLeft).MaxValue, 1e-6);
  AssertEquals('45 % of the height', FForm.PageHeight * 0.45, FForm.MarginEdit(tpsTop).MaxValue, 1e-6);
end;

{ The boxes were drawn 72 px wide for the classic font; at modern density "25.0" scrolled under
  the left edge and read ":5.0". Each box is as wide as the widest margin needs, asked of the
  box itself: its padding, the text in its font, the inset that holds its spin buttons. }
procedure TPageSetupFormTest.TestTheMarginBoxesShowTheirNumbersWhole;
var
  saveDensity: TTyDensity;
  side: TTyPageSide;
  u: Integer;

  function Need(AEdit: TTyFloatSpinEdit; const AText: string): Integer;
  var
    e: TFloatAcc;
    st: TTyStyleSet;
  begin
    e := TFloatAcc(AEdit);
    st := e.CurrentStyle;
    Result := MulDiv(st.Padding.Left, e.Font.PixelsPerInch, 96)
      + TyMeasureRenderedTextWidth(AText, st.FontName, e.ResolveFontSize(st), st.FontWeight,
        e.Font.PixelsPerInch)
      + e.TextRightInset(e.Font.PixelsPerInch);
  end;

begin
  saveDensity := TyDefaultController.Density;
  try
    TyDefaultController.Density := tdModern;
    for u := 0 to 1 do
    begin
      if u = 0 then FDlg.Units := pmMillimeters else FDlg.Units := pmInches;
      Build;
      for side := Low(TTyPageSide) to High(TTyPageSide) do
        if u = 0 then
          AssertTrue('millimetres: "888.8" fits', FForm.MarginEdit(side).Width
            >= Need(FForm.MarginEdit(side), '888' + DefaultFormatSettings.DecimalSeparator + '8'))
        else
          AssertTrue('inches: "88.88" fits', FForm.MarginEdit(side).Width
            >= Need(FForm.MarginEdit(side), '88' + DefaultFormatSettings.DecimalSeparator + '88'));
    end;
  finally
    TyDefaultController.Density := saveDensity;
  end;
end;

procedure TPageSetupFormTest.TestTheDisableOptions;
begin
  Build;
  AssertTrue('margins', FForm.MarginEdit(tpsLeft).Enabled);
  AssertTrue('orientation', FForm.PortraitRadio.Enabled and FForm.LandscapeRadio.Enabled);
  AssertTrue('paper', FForm.PaperCombo.Enabled);
  AssertTrue('printer', FForm.PrinterButton.Enabled);
  AssertTrue('page painting', FForm.Preview.DrawsContent);
  FDlg.Options := [psoDisableMargins, psoDisableOrientation, psoDisablePaper, psoDisablePrinter,
    psoDisablePagePainting];
  Build;
  AssertFalse('margins', FForm.MarginEdit(tpsBottom).Enabled);
  AssertFalse('orientation', FForm.PortraitRadio.Enabled or FForm.LandscapeRadio.Enabled);
  AssertFalse('paper', FForm.PaperCombo.Enabled or FForm.BinCombo.Enabled);
  AssertFalse('printer', FForm.PrinterButton.Enabled);
  AssertFalse('page painting', FForm.Preview.DrawsContent);
end;

procedure TPageSetupFormTest.TestHelpUnderPsoShowHelp;
begin
  Build;
  AssertTrue('no Help', (FForm.HelpButton = nil) or not FForm.HelpButton.Visible);
  FDlg.Options := [psoShowHelp];
  Build;
  AssertNotNull(FForm.HelpButton);
  AssertTrue(FForm.HelpButton.Visible);
end;

procedure TPageSetupFormTest.TestThePreviewIsInProportion;
var
  pr, mr: TRect;
  scale: Double;
begin
  FDlg.Options := [psoMargins];
  FDlg.MarginLeft := 5000;
  Build;
  pr := FForm.Preview.PageRect;
  AssertEquals('A4''s proportion', 4961 / 7016, (pr.Right - pr.Left) / (pr.Bottom - pr.Top), 0.02);
  mr := FForm.Preview.MarginRect;
  scale := (pr.Right - pr.Left) / FForm.PageWidth;
  AssertEquals('50 mm in', 50 * scale, mr.Left - pr.Left, 1.0);
  FForm.SelectOrientation(poLandscape);
  pr := FForm.Preview.PageRect;
  AssertTrue('turned', pr.Right - pr.Left > pr.Bottom - pr.Top);
end;

procedure TPageSetupFormTest.TestThePreviewDrawsTextBetweenTheMargins;
var
  mr: TRect;
begin
  FDlg.Options := [psoMargins];
  FDlg.MarginLeft := 3000;
  FDlg.MarginTop := 3000;
  FDlg.MarginRight := 3000;
  FDlg.MarginBottom := 3000;
  Build;
  mr := FForm.Preview.MarginRect;
  InflateRect(mr, -2, -2);
  AssertTrue('lines of text', InkInside(mr) > 0);
  FDlg.Options := [psoMargins, psoDisablePagePainting];
  Build;
  mr := FForm.Preview.MarginRect;
  InflateRect(mr, -2, -2);
  AssertEquals('psoDisablePagePainting: an empty sheet', 0, InkInside(mr));
end;

procedure TPageSetupFormTest.TestOnDrawPageReplacesTheContent;
var
  mr: TRect;
begin
  FDlg.Options := [psoMargins];
  FDlg.MarginLeft := 3000;
  FDlg.MarginTop := 3000;
  FDlg.MarginRight := 3000;
  FDlg.MarginBottom := 3000;
  FDlg.OnDrawPage := @DrawPage;
  Build;
  mr := FForm.Preview.MarginRect;
  InflateRect(mr, -2, -2);
  AssertEquals('the handler drew nothing, and nothing else did', 0, InkInside(mr));
  AssertEquals('it was asked once', 1, FDrawCount);
  AssertTrue('with the sheet', EqualRect(FDrawPage, FForm.Preview.PageRect));
  AssertTrue('and the margins', EqualRect(FDrawMargin, FForm.Preview.MarginRect));
  FDrawDefault := True;
  AssertTrue('DrawDefaultPage draws what the preview would', InkInside(mr) > 0);
end;

procedure TPageSetupFormTest.TestPaperAndOrientationReachThePrinterOnOK;
begin
  Build;
  FForm.SelectPaper('Letter');
  FForm.SelectOrientation(poLandscape);
  AssertEquals('not yet', 'A4', FFake.Device(0).Paper);
  FForm.WriteTo(FDlg);
  AssertEquals('paper', 'Letter', FFake.Device(0).Paper);
  AssertTrue('orientation', FFake.Device(0).Orientation = poLandscape);
end;

procedure TPageSetupFormTest.TestGetDefaults;
begin
  AssertTrue(FDlg.GetDefaults);
  AssertEquals('the page', Round(4961 / 600 * 2540), FDlg.PageWidth);
  AssertEquals('an inch', 2540, FDlg.MarginLeft);
  AssertEquals('the printer is as it was', 'A4', FFake.Device(0).Paper);
end;

{ Gamma's Roll has no size the driver will tell. The margins the application gave stay: they
  were clamped to 1 mm by a page that seemed to be 0 wide. }
procedure TPageSetupFormTest.TestAPaperWithoutASizeKeepsTheMargins;
begin
  FFake.PrinterIndex := 2;
  FFake.Device(2).Paper := 'Roll';
  FDlg.Options := [psoMargins];
  FDlg.MarginLeft := 2000;
  FDlg.MarginTop := 1500;
  Build;
  AssertEquals('left', 20, FForm.MarginValue(tpsLeft), 1e-6);
  FForm.WriteTo(FDlg);
  AssertEquals('left after OK', 2000, FDlg.MarginLeft);
  AssertEquals('top after OK', 1500, FDlg.MarginTop);
end;

{ As LCL's page setup: a paper the driver gives no size keeps the last size there was. }
procedure TPageSetupFormTest.TestAPaperWithoutASizeKeepsTheLastSize;
var
  w, h: Double;
begin
  FFake.PrinterIndex := 2;
  FDlg.Options := [psoMargins];
  FDlg.MarginLeft := 2000;
  Build;
  w := FForm.PageWidth;
  h := FForm.PageHeight;
  AssertEquals('precondition: A5', 3496 / 600 * 25.4, w, 1e-6);
  FForm.SelectPaper('Roll');
  AssertEquals('width', w, FForm.PageWidth, 1e-6);
  AssertEquals('height', h, FForm.PageHeight, 1e-6);
  AssertEquals('the margin stays', 20, FForm.MarginValue(tpsLeft), 1e-6);
  FForm.SelectOrientation(poLandscape);
  AssertEquals('turned', h, FForm.PageWidth, 1e-6);
end;

procedure TPageSetupFormTest.TestNoPrinter;
var
  empty: TFakePrinter;
  d: TCountingPageSetupDialog;
begin
  empty := NewEmptyFakePrinter;
  d := TCountingPageSetupDialog.Create(nil);
  try
    UseFakePrinter(empty);
    AssertFalse('no defaults', d.GetDefaults);
    AssertFalse(d.Execute);
    AssertEquals('quietly', 0, d.Warnings);
    d.Options := d.Options + [psoWarning];
    AssertFalse(d.Execute);
    AssertEquals('psoWarning says so', 1, d.Warnings);
  finally
    UseFakePrinter(FFake);
    d.Free;
    empty.Free;
  end;
end;

{ ============================================================ TPrintRealPrinterTest }

procedure TPrintRealPrinterTest.TestTheFormsReadTheSystemsPrinter;
var
  p: TPrinter;
  pf: TTyPrintForm;
  sf: TTyPrinterSetupForm;
  d: TTyPrintDialog;
  i: Integer;
  paper: string;
  orientation: TPrinterOrientation;
  index: Integer;
begin
  p := Printers.Printer;
  if TyPrinterCount(p) = 0 then
  begin
    Ignore('this machine has no printer installed');
    Exit;
  end;
  index := p.PrinterIndex;
  paper := p.PaperSize.PaperName;
  orientation := p.Orientation;
  d := TTyPrintDialog.Create(nil);
  try
    pf := d.BuildForm;
    try
      AssertEquals('every printer', p.Printers.Count, pf.PrinterCombo.Items.Count);
      for i := 0 to p.Printers.Count - 1 do
        AssertEquals('printer ' + IntToStr(i), p.Printers[i], pf.PrinterCombo.Items[i]);
      AssertEquals('the selected one', index, pf.PrinterCombo.ItemIndex);
    finally
      pf.Free;
    end;
  finally
    d.Free;
  end;
  sf := TTyPrinterSetupForm.CreateFor(nil, p);
  try
    if sf.PaperCombo.Items.IndexOf(paper) >= 0 then
      AssertEquals('its paper', paper, sf.PaperCombo.Items[sf.PaperCombo.ItemIndex]);
    AssertEquals('its orientation', TyIsLandscape(orientation), sf.LandscapeRadio.Checked);
    sf.WriteTo(nil);
  finally
    sf.Free;
  end;
  AssertEquals('OK without a change changed nothing: printer', index, p.PrinterIndex);
  AssertEquals('paper', paper, p.PaperSize.PaperName);
  AssertTrue('orientation', orientation = p.Orientation);
end;

procedure TPrintRealPrinterTest.TestTheDriverSheetIsOfferedWhereThereIsOne;
var
  sf: TTyPrinterSetupForm;
begin
  {$IFDEF LCLWin32}
  if TyPrinterCount(Printers.Printer) = 0 then
  begin
    Ignore('this machine has no printer installed');
    Exit;
  end;
  sf := TTyPrinterSetupForm.CreateFor(nil, Printers.Printer);
  try
    AssertTrue('Windows has the driver''s own sheet', sf.PropertiesButton.Visible);
  finally
    sf.Free;
  end;
  {$ELSE}
  sf := nil;
  if sf = nil then Ignore('only the win32 widgetset has a driver sheet');
  {$ENDIF}
end;

{ The machine's own printers: copies and orientation set on the selected one survive the dialog
  looking at another printer and Cancel -- TWinPrinter loads a printer's driver defaults every
  time it is selected. Every setting touched here is put back. }
procedure TPrintRealPrinterTest.TestCancelKeepsTheSystemPrintersSettings;
var
  p: TPrinter;
  f: TCountingSetupForm;
  original, saveCopies, j: Integer;
  saveOrientation: TPrinterOrientation;
  moved: Boolean;
begin
  p := Printers.Printer;
  if TyPrinterCount(p) < 2 then
  begin
    Ignore('this machine has fewer than two printers');
    Exit;
  end;
  original := p.PrinterIndex;
  saveCopies := p.Copies;
  saveOrientation := p.Orientation;
  try
    p.Copies := 3;
    p.Orientation := poLandscape;
    f := TCountingSetupForm.CreateFor(nil, p) as TCountingSetupForm;
    try
      moved := False;
      for j := 0 to p.Printers.Count - 1 do
        if j <> original then
        begin
          f.SelectPrinter(j);
          if f.Setup.PrinterIndex = j then
          begin
            moved := True;
            Break;
          end;
        end;
    finally
      f.Free;
    end;
    if not moved then
    begin
      Ignore('no second printer of this machine could be opened');
      Exit;
    end;
    AssertEquals('the printer', original, p.PrinterIndex);
    AssertEquals('its copies', 3, p.Copies);
    AssertTrue('its orientation', p.Orientation = poLandscape);
  finally
    if p.PrinterIndex <> original then p.PrinterIndex := original;
    p.Copies := saveCopies;
    p.Orientation := saveOrientation;
  end;
end;

{ Windows: collation goes into the selected printer's DEVMODE, as LCL's own print dialog puts it
  there. Put back afterwards. }
procedure TPrintRealPrinterTest.TestCollateReachesTheSystemPrinter;
{$IFDEF LCLWin32}
var
  p: TPrinter;
  d: TTyPrintDialog;
  f: TTyPrintForm;
  dev: TPrinterDevice;
  saveCollate, saveCopies: Integer;
  saveFields: DWord;
{$ENDIF}
begin
  {$IFDEF LCLWin32}
  p := Printers.Printer;
  if TyPrinterCount(p) = 0 then
  begin
    Ignore('this machine has no printer installed');
    Exit;
  end;
  dev := TPrinterDevice(p.Printers.Objects[p.PrinterIndex]);
  if (dev = nil) or (dev.DevModeW = nil) then
  begin
    Ignore('the selected printer has no DEVMODE');
    Exit;
  end;
  saveCollate := dev.DevModeW^.dmCollate;
  saveFields := dev.DevModeW^.dmFields;
  saveCopies := p.Copies;
  d := TTyPrintDialog.Create(nil);
  try
    f := d.BuildForm;
    try
      f.CopiesEdit.Value := 2;
      f.CollateCheck.Checked := True;
      f.WriteTo(d);
    finally
      f.Free;
    end;
    dev := TPrinterDevice(p.Printers.Objects[p.PrinterIndex]);
    AssertEquals('collated', 1, dev.DevModeW^.dmCollate);
    AssertTrue('and said so', (dev.DevModeW^.dmFields and $8000) <> 0);
  finally
    d.Free;
    dev := TPrinterDevice(p.Printers.Objects[p.PrinterIndex]);
    dev.DevModeW^.dmCollate := saveCollate;
    dev.DevModeW^.dmFields := saveFields;
    p.Copies := saveCopies;
  end;
  {$ELSE}
  Ignore('only the win32 widgetset keeps a DEVMODE');
  {$ENDIF}
end;

initialization
  RegisterTest(TPrintHelpersTest);
  RegisterTest(TPrintDialogFormTest);
  RegisterTest(TPrinterSetupFormTest);
  RegisterTest(TPageSetupFormTest);
  RegisterTest(TPrintRealPrinterTest);
end.
