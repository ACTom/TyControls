unit test.dialogs.taskdialog;
{ #440: TTyTaskDialog. Headless: the form is built with BuildForm and driven through its
  controls and seams (ClickButton, TimerTick), never shown -- Execute is BuildForm, ShowModal
  and freeing it. The fit of the dialog at both densities, at 175 % and in Chinese is asked by
  tests/test.dialogfit with every other dialog. }
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Types, Controls, Forms, Dialogs, LCLType, ImgList, ComCtrls, Graphics,
  fpcunit, testregistry,
  tyControls.Dialogs, tyControls.Dialogs.TaskDialog, tyControls.Button, tyControls.TyLabel,
  tyControls.HtmlLabel, tyControls.CheckBox, tyControls.ProgressBar, tyControls.Painter,
  tyControls.ImageCollection, tyControls.ImageDraw, tyControls.ShellIcons, tyControls.StrConsts,
  tyControls.Icons.Lucide, BGRABitmap, BGRABitmapTypes, test.dpi.support;
type
  TTaskDialogTest = class(TTestCase)
  private
    FDlg: TTyTaskDialog;
    FForm: TTyTaskDialogForm;
    FLog: TStringList;
    FVeto: Boolean;
    procedure Build;
    function StripButton(const ACaption: string): TTyButton;
    function StreamOf(AComp: TComponent): string;
    procedure ButtonClicked(Sender: TObject; AModalResult: TModalResult; var ACanClose: Boolean);
    procedure RadioClicked(Sender: TObject);
    procedure VerificationClicked(Sender: TObject);
    procedure Expanded(Sender: TObject);
    procedure LinkClicked(Sender: TObject);
    procedure Timer(Sender: TObject; TickCount: Cardinal; var Reset: Boolean);
    procedure Constructed(Sender: TObject);
    procedure Created(Sender: TObject);
    procedure Destroyed(Sender: TObject);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestTheDefaultsAreLcls;
    procedure TestTheWindowCaptionIsCaptionElseTheApplications;
    procedure TestTheContentIsStackedInItsOrder;
    procedure TestCommonButtonsSitInTheStripInTheMessageBoxOrder;
    procedure TestDefaultButtonIsTheCommonOneNamed;
    procedure TestCustomButtonsComeBeforeTheCommonOnes;
    procedure TestACustomDefaultWinsOverTheCommonOne;
    procedure TestNoButtonAtAllGivesAnOk;
    procedure TestCommandLinksAreInTheContent;
    procedure TestAClickSetsModalResultAndButtonThenCloses;
    procedure TestOnButtonClickedCanKeepTheDialogOpen;
    procedure TestEscAndTheCloseButtonCancelOnlyWhenAllowed;
    procedure TestTheDefaultRadioButtonIsChecked;
    procedure TestClickingARadioButtonReportsIt;
    procedure TestTheVerificationBoxIsAFlag;
    procedure TestTheDetailsButtonShowsAndHidesExpandedText;
    procedure TestExpandedTextGoesUnderTheFooterWithExpandFooterArea;
    procedure TestTheProgressBarFollowsPosition;
    procedure TestAMarqueeBarForAMarqueeFlag;
    procedure TestTheTimerReportsAndResets;
    procedure TestLinksWhenHyperlinksAreEnabled;
    procedure TestTextsSetWhileOpenAreShown;
    procedure TestAnItemDisabledWhileOpenIsDisabled;
    procedure TestIconsAndTheFooter;
    procedure TestPositionMinimizeAndRightToLeft;
    procedure TestTheComponentForgetsItsForm;
    procedure TestAFormFileHoldsTheItems;
    procedure TestLongCaptionsWidenTheDialog;
    procedure TestCreatedAndDestroyedComeInAPair;
    procedure TestCustomIconsReplaceTheStockOnes;
    procedure TestACustomIconByNameSurvivesAReorder;
    procedure TestTheCustomIconFlagsComeFromTheFormFile;
    procedure TestACustomGlyphTakesTheInkAPictureKeepsItsColours;
    procedure TestTheProgressBarAssignsStateAndSpeed;
  end;

implementation

type
  { KeyDown is protected: the tests press Esc the way the form's key preview hands it over. }
  TFormAccess = class(TTyTaskDialogForm);

procedure TTaskDialogTest.SetUp;
begin
  FDlg := TTyTaskDialog.Create(nil);
  FLog := TStringList.Create;
  FForm := nil;
  FVeto := False;
end;

procedure TTaskDialogTest.TearDown;
begin
  FreeAndNil(FForm);
  FreeAndNil(FDlg);
  FreeAndNil(FLog);
end;

procedure TTaskDialogTest.Build;
begin
  FreeAndNil(FForm);
  FForm := FDlg.BuildForm;
end;

function TTaskDialogTest.StripButton(const ACaption: string): TTyButton;
var
  i: Integer;
begin
  for i := 0 to FForm.ButtonCount - 1 do
    if FForm.Buttons[i].Caption = ACaption then Exit(FForm.Buttons[i]);
  Result := nil;
end;

function TTaskDialogTest.StreamOf(AComp: TComponent): string;
var
  bin, txt: TMemoryStream;
begin
  bin := TMemoryStream.Create;
  txt := TMemoryStream.Create;
  try
    bin.WriteComponent(AComp);
    bin.Position := 0;
    ObjectBinaryToText(bin, txt);
    SetString(Result, PChar(txt.Memory), txt.Size);
  finally
    txt.Free;
    bin.Free;
  end;
end;

procedure TTaskDialogTest.ButtonClicked(Sender: TObject; AModalResult: TModalResult;
  var ACanClose: Boolean);
begin
  AssertSame('Sender is the component', FDlg, Sender);
  FLog.Add('click ' + IntToStr(AModalResult) + ' ' + IntToStr(FDlg.ModalResult));
  if FVeto then ACanClose := False;
end;

procedure TTaskDialogTest.RadioClicked(Sender: TObject);
begin
  if FDlg.RadioButton <> nil then FLog.Add('radio ' + FDlg.RadioButton.Caption)
  else FLog.Add('radio none');
end;

procedure TTaskDialogTest.VerificationClicked(Sender: TObject);
begin
  FLog.Add('verify ' + BoolToStr(tfVerificationFlagChecked in FDlg.Flags, 'on', 'off'));
end;

procedure TTaskDialogTest.Expanded(Sender: TObject);
begin
  FLog.Add('expanded ' + BoolToStr(FDlg.Expanded, 'yes', 'no'));
end;

procedure TTaskDialogTest.LinkClicked(Sender: TObject);
begin
  FLog.Add('link ' + FDlg.URL);
end;

procedure TTaskDialogTest.Timer(Sender: TObject; TickCount: Cardinal; var Reset: Boolean);
begin
  FLog.Add('timer ' + IntToStr(TickCount));
  FDlg.ProgressBar.Position := TickCount div 10;
  Reset := TickCount >= 1000;
end;

procedure TTaskDialogTest.Constructed(Sender: TObject);
begin
  FLog.Add('constructed ' + BoolToStr(FDlg.Form <> nil, 'form', 'no form'));
end;

procedure TTaskDialogTest.Created(Sender: TObject);
begin
  FLog.Add('created');
end;

procedure TTaskDialogTest.Destroyed(Sender: TObject);
begin
  FLog.Add('destroyed ' + BoolToStr(FDlg.Form <> nil, 'form', 'no form'));
end;

procedure TTaskDialogTest.TestTheDefaultsAreLcls;
begin
  AssertTrue('CommonButtons', FDlg.CommonButtons = [tcbOk, tcbCancel]);
  AssertEquals('DefaultButton', Ord(tcbOk), Ord(FDlg.DefaultButton));
  AssertTrue('Flags', FDlg.Flags = [tfAllowDialogCancellation]);
  AssertEquals('MainIcon', Ord(tdiInformation), Ord(FDlg.MainIcon));
  AssertEquals('FooterIcon', Ord(tdiNone), Ord(FDlg.FooterIcon));
  AssertEquals('ProgressBar.Max', 100, FDlg.ProgressBar.Max);
  AssertEquals('no buttons of its own', 0, FDlg.Buttons.Count);
  AssertEquals('a new button item has an id past mrClose', 100, FDlg.Buttons.Add.ModalResult);
  AssertEquals('and a caption', Format(rsTdButtonCaption, [1]), FDlg.Buttons[0].Caption);
end;

procedure TTaskDialogTest.TestTheWindowCaptionIsCaptionElseTheApplications;
begin
  Build;
  AssertEquals('no Caption: the application''s title', Application.Title, FForm.Caption);
  FDlg.Caption := 'Backup';
  Build;
  AssertEquals('Caption', 'Backup', FForm.Caption);
end;

procedure TTaskDialogTest.TestTheContentIsStackedInItsOrder;
var
  cr: TRect;
begin
  FDlg.Title := 'Copy the files?';
  FDlg.Text := 'Three files will be copied to the backup folder.';
  FDlg.RadioButtons.Add.Caption := 'Keep both';
  FDlg.RadioButtons.Add.Caption := 'Replace';
  FDlg.VerificationText := 'Do not ask again';
  FDlg.ExpandedText := 'a.txt, b.txt, c.txt';
  FDlg.FooterText := 'The backup folder is on the network drive.';
  FDlg.Flags := FDlg.Flags + [tfShowProgressBar, tfExpandedByDefault];
  Build;
  AssertEquals('the title', 'Copy the files?', FForm.TitleLabel.Caption);
  AssertTrue('the text is a plain label', FForm.TextControl is TTyLabel);
  AssertTrue('the text under the title',
    FForm.TextControl.Top >= FForm.TitleLabel.Top + FForm.TitleLabel.Height);
  AssertTrue('the expanded text under the text',
    FForm.ExpandedControl.Top >= FForm.TextControl.Top + FForm.TextControl.Height);
  AssertTrue('the progress bar under it',
    FForm.ProgressBar.Top >= FForm.ExpandedControl.Top + FForm.ExpandedControl.Height);
  AssertTrue('the radio buttons under the bar',
    FForm.Radio(0).Top >= FForm.ProgressBar.Top + FForm.ProgressBar.Height);
  AssertTrue('in their order', FForm.Radio(1).Top >= FForm.Radio(0).Top + FForm.Radio(0).Height);
  AssertTrue('the details button under them',
    FForm.ExpandButton.Top >= FForm.Radio(1).Top + FForm.Radio(1).Height);
  AssertTrue('the check box under it',
    FForm.VerificationBox.Top >= FForm.ExpandButton.Top + FForm.ExpandButton.Height);
  AssertTrue('the footer last',
    FForm.FooterControl.Top >= FForm.VerificationBox.Top + FForm.VerificationBox.Height);
  cr := FForm.ContentRect;
  AssertTrue('all inside the content', FForm.FooterControl.Top + FForm.FooterControl.Height <= cr.Bottom);
  AssertTrue('the text column starts right of the icon',
    FForm.TextControl.Left >= FForm.MainIconView.Left + FForm.MainIconView.Width);
  AssertEquals('the title starts there too', FForm.TextControl.Left, FForm.TitleLabel.Left);
end;

procedure TTaskDialogTest.TestCommonButtonsSitInTheStripInTheMessageBoxOrder;
begin
  FDlg.CommonButtons := [tcbYes, tcbNo, tcbCancel];
  Build;
  AssertEquals('three', 3, FForm.ButtonCount);
  AssertEquals('Yes rightmost, as in the message box', rsMsgBtnYes, FForm.Buttons[0].Caption);
  AssertEquals('then No', rsMsgBtnNo, FForm.Buttons[1].Caption);
  AssertEquals('then Cancel', rsMsgBtnCancel, FForm.Buttons[2].Caption);
end;

procedure TTaskDialogTest.TestDefaultButtonIsTheCommonOneNamed;
begin
  FDlg.CommonButtons := [tcbYes, tcbNo];
  FDlg.DefaultButton := tcbNo;
  Build;
  AssertTrue('No is the default', StripButton(rsMsgBtnNo).Default);
  AssertFalse('Yes is not', StripButton(rsMsgBtnYes).Default);
  AssertSame('and the dialog opens on it', StripButton(rsMsgBtnNo), FForm.ActiveControl);
  FDlg.DefaultButton := tcbOk;   { not among the buttons }
  Build;
  AssertSame('one it lacks: the first button', FForm.Buttons[0], FForm.ActiveControl);
end;

procedure TTaskDialogTest.TestCustomButtonsComeBeforeTheCommonOnes;
begin
  FDlg.Buttons.Add.Caption := 'Save';
  FDlg.Buttons.Add.Caption := 'Don''t save';
  FDlg.CommonButtons := [tcbCancel];
  Build;
  AssertEquals('three in the strip', 3, FForm.ButtonCount);
  AssertEquals('the first custom one rightmost', 'Save', FForm.Buttons[0].Caption);
  AssertEquals('the second next', 'Don''t save', FForm.Buttons[1].Caption);
  AssertEquals('the common one after them', rsMsgBtnCancel, FForm.Buttons[2].Caption);
  AssertEquals('no command links', 0, FForm.CommandLinkCount);
end;

procedure TTaskDialogTest.TestACustomDefaultWinsOverTheCommonOne;
begin
  FDlg.Buttons.Add.Caption := 'Save';
  FDlg.Buttons.Add.Caption := 'Don''t save';
  FDlg.Buttons[1].Default := True;
  Build;
  AssertTrue('the custom default', StripButton('Don''t save').Default);
  AssertFalse('not OK', StripButton(rsMsgBtnOK).Default);
  AssertSame('the dialog opens on it', StripButton('Don''t save'), FForm.ActiveControl);
  FDlg.Buttons[0].Default := True;
  AssertFalse('one default a collection: the other gave it up', FDlg.Buttons[1].Default);
end;

procedure TTaskDialogTest.TestNoButtonAtAllGivesAnOk;
begin
  FDlg.CommonButtons := [];
  Build;
  AssertEquals('one button', 1, FForm.ButtonCount);
  AssertEquals('OK', rsMsgBtnOK, FForm.Buttons[0].Caption);
end;

procedure TTaskDialogTest.TestCommandLinksAreInTheContent;
var
  plainH: Integer;
begin
  FDlg.Flags := FDlg.Flags + [tfUseCommandLinks];
  FDlg.Buttons.Add.Caption := 'Install now';
  TTyTaskDialogButtonItem(FDlg.Buttons[0]).CommandLinkHint :=
    'Restart the program when it is done. Your open documents are kept.';
  FDlg.Buttons.Add.Caption := 'Remind me later';
  FDlg.CommonButtons := [];
  Build;
  AssertEquals('two command links', 2, FForm.CommandLinkCount);
  AssertEquals('no strip button for them', 0, FForm.ButtonCount);
  AssertEquals('the caption', 'Install now', FForm.CommandLink(0).Caption);
  AssertTrue('with its note', FForm.CommandLink(0).Note <> '');
  AssertTrue('same command link renderer as a stand-alone button',
    FForm.CommandLink(0).Style = bsCommandLink);
  AssertEquals('the note is the button hint', FForm.CommandLink(0).Note,
    FForm.CommandLink(0).CommandLinkHint);
  AssertTrue('an arrow', FForm.CommandLink(0).ShowArrow);
  AssertTrue('in the order of Buttons',
    FForm.CommandLink(1).Top >= FForm.CommandLink(0).Top + FForm.CommandLink(0).Height);
  plainH := FForm.CommandLink(1).Height;
  AssertTrue('the note makes a link taller', FForm.CommandLink(0).Height > plainH);
  AssertEquals('as tall as it needs at its width',
    FForm.CommandLink(0).HeightFor(FForm.CommandLink(0).Width), FForm.CommandLink(0).Height);
  AssertSame('the dialog opens on the first', FForm.CommandLink(0), FForm.ActiveControl);
  FDlg.Flags := FDlg.Flags - [tfUseCommandLinks] + [tfUseCommandLinksNoIcon];
  Build;
  AssertEquals('NoIcon: links too', 2, FForm.CommandLinkCount);
  AssertFalse('without the arrow', FForm.CommandLink(0).ShowArrow);
end;

procedure TTaskDialogTest.TestAClickSetsModalResultAndButtonThenCloses;
begin
  FDlg.OnButtonClicked := @ButtonClicked;
  FDlg.Buttons.Add.Caption := 'Save';
  Build;
  StripButton('Save').Click;
  AssertEquals('the event, with ModalResult already set', 'click 100 100', Trim(FLog.Text));
  AssertEquals('ModalResult', 100, FDlg.ModalResult);
  AssertSame('Button', FDlg.Buttons[0], FDlg.Button);
  AssertEquals('the window closes with it', 100, FForm.ModalResult);
  FForm.ModalResult := mrNone;
  StripButton(rsMsgBtnCancel).Click;
  AssertEquals('a common one', Ord(mrCancel), Ord(FDlg.ModalResult));
  AssertNull('is no custom Button', FDlg.Button);
end;

procedure TTaskDialogTest.TestOnButtonClickedCanKeepTheDialogOpen;
begin
  FDlg.OnButtonClicked := @ButtonClicked;
  FVeto := True;
  Build;
  StripButton(rsMsgBtnOK).Click;
  AssertEquals('asked', 1, FLog.Count);
  AssertEquals('the window stays', Ord(mrNone), Ord(FForm.ModalResult));
end;

procedure TTaskDialogTest.TestEscAndTheCloseButtonCancelOnlyWhenAllowed;
var
  key: Word;
begin
  FDlg.OnButtonClicked := @ButtonClicked;
  FDlg.CommonButtons := [tcbOk];
  Build;
  key := VK_ESCAPE;
  TFormAccess(FForm).KeyDown(key, []);
  AssertEquals('tfAllowDialogCancellation: Esc is a Cancel', Ord(mrCancel), Ord(FForm.ModalResult));
  AssertEquals('asked about like a click', 'click 2 2', Trim(FLog.Text));
  AssertTrue('there is a close button', biSystemMenu in FForm.BorderIcons);
  FDlg.Flags := [];
  FLog.Clear;
  Build;
  key := VK_ESCAPE;
  TFormAccess(FForm).KeyDown(key, []);
  AssertEquals('without it and without Cancel, Esc does nothing', Ord(mrNone), Ord(FForm.ModalResult));
  AssertEquals('nothing asked', 0, FLog.Count);
  AssertFalse('and there is no close button', biSystemMenu in FForm.BorderIcons);
  FForm.ModalResult := mrCancel;   { what the close button or Alt+F4 does }
  AssertFalse('the window refuses to close', FForm.CloseQuery);
  FDlg.CommonButtons := [tcbOk, tcbCancel];
  Build;
  FForm.ModalResult := mrCancel;
  AssertTrue('with a Cancel button it may', FForm.CloseQuery);
  AssertEquals('as a Cancel', Ord(mrCancel), Ord(FDlg.ModalResult));
end;

procedure TTaskDialogTest.TestTheDefaultRadioButtonIsChecked;
begin
  FDlg.RadioButtons.Add.Caption := 'One';
  FDlg.RadioButtons.Add.Caption := 'Two';
  FDlg.RadioButtons.Add.Caption := 'Three';
  Build;
  AssertTrue('no default: the first', FForm.Radio(0).Checked);
  AssertSame('RadioButton', FDlg.RadioButtons[0], FDlg.RadioButton);
  FDlg.RadioButtons[2].Default := True;
  Build;
  AssertTrue('the default', FForm.Radio(2).Checked);
  AssertFalse('only', FForm.Radio(0).Checked);
  AssertSame('RadioButton', FDlg.RadioButtons[2], FDlg.RadioButton);
  FDlg.RadioButtons[2].Default := False;
  FDlg.Flags := FDlg.Flags + [tfNoDefaultRadioButton];
  Build;
  AssertFalse('tfNoDefaultRadioButton: none', FForm.Radio(0).Checked or FForm.Radio(1).Checked
    or FForm.Radio(2).Checked);
  AssertNull('RadioButton nil', FDlg.RadioButton);
end;

procedure TTaskDialogTest.TestClickingARadioButtonReportsIt;
begin
  FDlg.OnRadioButtonClicked := @RadioClicked;
  FDlg.RadioButtons.Add.Caption := 'One';
  FDlg.RadioButtons.Add.Caption := 'Two';
  Build;
  AssertEquals('building reports nothing', 0, FLog.Count);
  FForm.Radio(1).Checked := True;
  AssertEquals('once, RadioButton already the new one', 'radio Two', Trim(FLog.Text));
  AssertFalse('the other is unchecked', FForm.Radio(0).Checked);
end;

procedure TTaskDialogTest.TestTheVerificationBoxIsAFlag;
begin
  FDlg.OnVerificationClicked := @VerificationClicked;
  FDlg.VerificationText := 'Do not show this again';
  FDlg.Flags := FDlg.Flags + [tfVerificationFlagChecked];
  Build;
  AssertTrue('checked from the flag', FForm.VerificationBox.Checked);
  AssertEquals('its caption', 'Do not show this again', FForm.VerificationBox.Caption);
  FForm.VerificationBox.Checked := False;
  AssertEquals('reported, the flag already off', 'verify off', Trim(FLog.Text));
  AssertFalse('off', tfVerificationFlagChecked in FDlg.Flags);
  FDlg.VerificationText := '';
  Build;
  AssertNull('no text, no box', FForm.VerificationBox);
end;

procedure TTaskDialogTest.TestTheDetailsButtonShowsAndHidesExpandedText;
var
  h, w: Integer;
begin
  FDlg.OnExpanded := @Expanded;
  FDlg.Text := 'The update failed.';
  FDlg.ExpandedText := 'Error 0x80070005: access denied while writing the file.';
  Build;
  AssertFalse('collapsed to begin with', FDlg.Expanded);
  AssertFalse('the details hidden', FForm.ExpandedControl.Visible);
  AssertEquals('the button offers them', rsTdShowDetails, FForm.ExpandButton.Caption);
  AssertEquals('its chevron points down', Ord(tgChevronDown), Ord(FForm.ExpandButton.GlyphKind));
  h := FForm.ClientHeight;
  w := FForm.ExpandButton.Width;
  FForm.ExpandButton.Click;
  AssertTrue('expanded', FDlg.Expanded);
  AssertEquals('reported', 'expanded yes', Trim(FLog.Text));
  AssertTrue('shown', FForm.ExpandedControl.Visible);
  AssertEquals('the button offers to hide them', rsTdHideDetails, FForm.ExpandButton.Caption);
  AssertEquals('its chevron points up', Ord(tgChevronUp), Ord(FForm.ExpandButton.GlyphKind));
  AssertTrue('the window grew', FForm.ClientHeight > h);
  AssertEquals('the button keeps its width', w, FForm.ExpandButton.Width);
  FForm.ExpandButton.Click;
  AssertEquals('and shrinks back', h, FForm.ClientHeight);
  FDlg.ExpandButtonCaption := 'More';
  FDlg.CollapseButtonCaption := 'Less';
  FDlg.Flags := FDlg.Flags + [tfExpandedByDefault];
  Build;
  AssertTrue('tfExpandedByDefault', FDlg.Expanded);
  AssertEquals('CollapseButtonCaption while expanded', 'Less', FForm.ExpandButton.Caption);
  FForm.ExpandButton.Click;
  AssertEquals('ExpandButtonCaption while collapsed', 'More', FForm.ExpandButton.Caption);
end;

procedure TTaskDialogTest.TestExpandedTextGoesUnderTheFooterWithExpandFooterArea;
begin
  FDlg.Text := 'Done.';
  FDlg.FooterText := 'See the log for details.';
  FDlg.ExpandedText := 'Copied 3 files, skipped 1.';
  FDlg.Flags := FDlg.Flags + [tfExpandFooterArea, tfExpandedByDefault];
  Build;
  AssertTrue('shown', FForm.ExpandedControl.Visible);
  AssertTrue('under the footer',
    FForm.ExpandedControl.Top >= FForm.FooterControl.Top + FForm.FooterControl.Height);
end;

procedure TTaskDialogTest.TestTheProgressBarFollowsPosition;
begin
  FDlg.Flags := FDlg.Flags + [tfShowProgressBar];
  FDlg.ProgressBar.Position := 25;
  Build;
  AssertNotNull('a bar', FForm.ProgressBar);
  AssertEquals('at Position', 25, FForm.ProgressBar.Position);
  FDlg.ProgressBar.Position := 60;
  AssertEquals('set while open: followed', 60, FForm.ProgressBar.Position);
  FDlg.ProgressBar.Max := 200;
  AssertEquals('the range too', 200, FForm.ProgressBar.Max);
  AssertEquals('a plain bar', Ord(pbstNormal), Ord(FForm.ProgressBar.Style));
  FDlg.ProgressBar.State := pbsError;
  AssertEquals('#492: the state too', Ord(pbsError), Ord(FForm.ProgressBar.State));
  FDlg.ProgressBar.State := pbsPaused;
  AssertEquals('paused', Ord(pbsPaused), Ord(FForm.ProgressBar.State));
  FDlg.Flags := FDlg.Flags - [tfShowProgressBar];
  Build;
  AssertNull('no flag, no bar', FForm.ProgressBar);
end;

procedure TTaskDialogTest.TestAMarqueeBarForAMarqueeFlag;
begin
  FDlg.Flags := FDlg.Flags + [tfShowProgressBar, tfShowMarqueeProgressBar];
  Build;
  AssertNotNull('a bar', FForm.ProgressBar);
  AssertEquals('#492: the marquee style wins', Ord(pbstMarquee), Ord(FForm.ProgressBar.Style));
  AssertEquals('MarqueeSpeed 0: the bar''s own interval', 10, FForm.ProgressBar.MarqueeInterval);
  FDlg.ProgressBar.MarqueeSpeed := 30;
  AssertEquals('MarqueeSpeed is the interval', 30, FForm.ProgressBar.MarqueeInterval);
  FDlg.Flags := FDlg.Flags - [tfShowProgressBar];
  Build;
  AssertEquals('the marquee flag alone', Ord(pbstMarquee), Ord(FForm.ProgressBar.Style));
  AssertEquals('built with the speed', 30, FForm.ProgressBar.MarqueeInterval);
end;

procedure TTaskDialogTest.TestTheTimerReportsAndResets;
begin
  FDlg.OnTimer := @Timer;
  FDlg.Flags := FDlg.Flags + [tfShowProgressBar];
  Build;
  AssertNull('no tfCallbackTimer, no timer', FForm.Timer);
  FDlg.Flags := FDlg.Flags + [tfCallbackTimer];
  Build;
  AssertNotNull('a timer', FForm.Timer);
  AssertEquals('every 200 ms', 200, FForm.Timer.Interval);
  AssertFalse('the handler kept counting', FForm.TimerTick(400));
  AssertEquals('reported', 'timer 400', Trim(FLog.Text));
  AssertEquals('and the bar took the handler''s position', 40, FForm.ProgressBar.Position);
  AssertTrue('the handler reset it', FForm.TimerTick(1000));
end;

procedure TTaskDialogTest.TestLinksWhenHyperlinksAreEnabled;
var
  h: TTyHtmlLabel;
begin
  FDlg.OnHyperlinkClicked := @LinkClicked;
  FDlg.Text := 'Read the <a href="https://example.invalid/help">help</a>.';
  Build;
  AssertTrue('without the flag: plain text', FForm.TextControl is TTyLabel);
  AssertEquals('the markup shown as it is', FDlg.Text, TTyLabel(FForm.TextControl).Caption);
  FDlg.Flags := FDlg.Flags + [tfEnableHyperlinks];
  FDlg.FooterText := 'Or <a href="mailto:x@example.invalid">write</a>.';
  Build;
  AssertTrue('with it: links', FForm.TextControl is TTyHtmlLabel);
  AssertTrue('the footer too', FForm.FooterControl is TTyHtmlLabel);
  h := TTyHtmlLabel(FForm.TextControl);
  h.OnLinkClick(h, 'https://example.invalid/help');
  AssertEquals('URL set before the event', 'link https://example.invalid/help', Trim(FLog.Text));
  AssertEquals('URL', 'https://example.invalid/help', FDlg.URL);
end;

procedure TTaskDialogTest.TestTextsSetWhileOpenAreShown;
var
  h: Integer;
begin
  FDlg.Title := 'Working';
  FDlg.Text := 'One moment.';
  Build;
  h := FForm.ClientHeight;
  FDlg.Title := 'Almost done';
  FDlg.Text := 'One moment.' + LineEnding + 'Two more files.' + LineEnding + 'And a last one.';
  AssertEquals('the title follows', 'Almost done', FForm.TitleLabel.Caption);
  AssertEquals('the text follows', FDlg.Text, TTyLabel(FForm.TextControl).Caption);
  AssertTrue('and the window fits it', FForm.ClientHeight > h);
end;

procedure TTaskDialogTest.TestAnItemDisabledWhileOpenIsDisabled;
begin
  FDlg.Buttons.Add.Caption := 'Retry';
  FDlg.Buttons[0].Enabled := False;
  FDlg.RadioButtons.Add.Caption := 'One';
  Build;
  AssertFalse('disabled from the start', StripButton('Retry').Enabled);
  FDlg.Buttons[0].Enabled := True;
  AssertTrue('enabled while open', StripButton('Retry').Enabled);
  FDlg.RadioButtons[0].Enabled := False;
  AssertFalse('a radio button too', FForm.Radio(0).Enabled);
  FDlg.Buttons[0].Caption := 'Try again';
  AssertNotNull('and a caption', StripButton('Try again'));
end;

procedure TTaskDialogTest.TestIconsAndTheFooter;
begin
  FDlg.Text := 'Hello.';
  FDlg.MainIcon := tdiNone;
  Build;
  AssertNull('no main icon', FForm.MainIconView);
  AssertEquals('the text starts at the margin', FForm.ContentRect.Left + FForm.Px(TyDlgPad),
    FForm.TextControl.Left);
  FDlg.MainIcon := tdiWarning;
  FDlg.FooterIcon := tdiError;
  FDlg.FooterText := 'Something went wrong.';
  Build;
  AssertEquals('the main icon', Ord(tdiWarning), Ord(FForm.MainIconView.Icon));
  AssertTrue('in the status colour of its kind', Pos('--warning', FForm.MainIconView.StyleOverride) > 0);
  AssertEquals('the footer icon', Ord(tdiError), Ord(FForm.FooterIconView.Icon));
  AssertTrue('in its own', Pos('--danger', FForm.FooterIconView.StyleOverride) > 0);
  AssertTrue('the footer text beside its icon',
    FForm.FooterControl.Left >= FForm.FooterIconView.Left + FForm.FooterIconView.Width);
end;

procedure TTaskDialogTest.TestPositionMinimizeAndRightToLeft;
begin
  FDlg.Text := 'Hello.';
  Build;
  AssertEquals('centred on the screen', Ord(poScreenCenter), Ord(FForm.Position));
  AssertFalse('no minimize', biMinimize in FForm.BorderIcons);
  AssertTrue('left to right: the icon left of the text',
    FForm.MainIconView.Left < FForm.TextControl.Left);
  FDlg.Flags := FDlg.Flags + [tfPositionRelativeToWindow, tfCanBeMinimized, tfRtlLayout];
  Build;
  AssertEquals('on the window it belongs to', Ord(poOwnerFormCenter), Ord(FForm.Position));
  AssertTrue('a minimize button', biMinimize in FForm.BorderIcons);
  AssertTrue('right to left', FForm.BiDiMode = bdRightToLeft);
  AssertTrue('the icon right of the text', FForm.MainIconView.Left > FForm.TextControl.Left);
end;

procedure TTaskDialogTest.TestTheComponentForgetsItsForm;
begin
  FDlg.OnDialogConstructed := @Constructed;
  Build;
  AssertEquals('OnDialogConstructed, the form there', 'constructed form', Trim(FLog.Text));
  AssertSame('Form', FForm, FDlg.Form);
  FreeAndNil(FForm);
  AssertNull('freed: forgotten', FDlg.Form);
  FDlg.Text := 'no form to update';   { must not touch the freed one }
  AssertEquals('Handle', 0, FDlg.Handle);
end;

procedure TTaskDialogTest.TestAFormFileHoldsTheItems;
var
  s: string;
begin
  s := StreamOf(FDlg);
  AssertTrue('the defaults are not written: ' + s, Pos('CommonButtons', s) = 0);
  FDlg.Buttons.Add.Caption := 'Save';
  TTyTaskDialogButtonItem(FDlg.Buttons[0]).CommandLinkHint := 'Keep the changes';
  FDlg.RadioButtons.Add.Caption := 'Fast';
  FDlg.ProgressBar.Max := 50;
  s := StreamOf(FDlg);
  AssertTrue('the button: ' + s, Pos('Save', s) > 0);
  AssertTrue('its hint', Pos('Keep the changes', s) > 0);
  AssertTrue('the radio button', Pos('Fast', s) > 0);
  AssertTrue('the bar''s range', Pos('ProgressBar.Max = 50', s) > 0);
end;

{ A radio button, a command link, the check box and the details button never wrap: each makes
  the dialog as wide as its caption needs, past the width a text wraps at. }
procedure TTaskDialogTest.TestLongCaptionsWidenTheDialog;
const
  Long = 'This caption is much longer than the column a text is wrapped at, so that the ' +
    'dialog has to make room for it on one line';

  procedure Fits(const AWhat: string; C: TControl);
  var
    pw, ph: Integer;
  begin
    pw := 0; ph := 0;
    C.GetPreferredSize(pw, ph, True);
    AssertTrue(Format('%s is %d wide and needs %d', [AWhat, C.Width, pw]), C.Width >= pw);
    AssertTrue(AWhat + ' inside the content', C.Left + C.Width <= FForm.ContentRect.Right);
  end;

begin
  FDlg.Text := 'Short.';
  FDlg.RadioButtons.Add.Caption := 'Radio: ' + Long;
  Build;
  AssertTrue('precondition: wider than the widest a text gets', FForm.Radio(0).Width > FForm.Px(520));
  Fits('the radio button', FForm.Radio(0));
  FDlg.RadioButtons.Clear;
  FDlg.Flags := FDlg.Flags + [tfUseCommandLinks];
  FDlg.Buttons.Add.Caption := 'Link: ' + Long;
  Build;
  Fits('the command link', FForm.CommandLink(0));
  FDlg.Buttons.Clear;
  FDlg.VerificationText := 'Check: ' + Long;
  Build;
  Fits('the check box', FForm.VerificationBox);
  FDlg.VerificationText := '';
  FDlg.ExpandedText := 'Details.';
  FDlg.ExpandButtonCaption := 'Details: ' + Long;
  Build;
  Fits('the details button', FForm.ExpandButton);
end;

{ OnDialogCreated when the window is about to show (DoShow, which ShowModal runs), and
  OnDialogDestroyed when the form that reported it goes -- whoever frees it. }
procedure TTaskDialogTest.TestCreatedAndDestroyedComeInAPair;
begin
  FDlg.OnDialogCreated := @Created;
  FDlg.OnDialogDestroyed := @Destroyed;
  FDlg.Flags := FDlg.Flags + [tfCallbackTimer];
  Build;
  FreeAndNil(FForm);
  AssertEquals('a form never shown reports neither', 0, FLog.Count);
  Build;
  AssertFalse('the timer waits for the window', FForm.Timer.Enabled);
  TFormAccess(FForm).DoShow;
  AssertEquals('created', 'created', Trim(FLog.Text));
  AssertTrue('and the timer runs', FForm.Timer.Enabled);
  TFormAccess(FForm).DoShow;
  AssertEquals('once', 1, FLog.Count);
  FreeAndNil(FForm);
  AssertEquals('destroyed, the form still there to look at',
    'created' + LineEnding + 'destroyed form', Trim(FLog.Text));
end;

{ A plain LCL image list with two pictures: no names, so a custom icon is chosen by index. }
function TwoPictureList(AOwner: TComponent): TImageList;
var
  bmp: TBitmap;
  i: Integer;
begin
  Result := TImageList.Create(AOwner);
  Result.Width := 16;
  Result.Height := 16;
  for i := 0 to 1 do
  begin
    bmp := TBitmap.Create;
    try
      bmp.SetSize(16, 16);
      bmp.Canvas.Brush.Color := clRed;
      bmp.Canvas.FillRect(0, 0, 16, 16);
      Result.Add(bmp, nil);
    finally bmp.Free; end;
  end;
end;

procedure TTaskDialogTest.TestCustomIconsReplaceTheStockOnes;
var
  il: TImageList;
begin
  il := TwoPictureList(nil);
  try
    FDlg.Text := 'Hello.';
    FDlg.FooterText := 'The footer.';
    FDlg.FooterIcon := tdiWarning;
    FDlg.Images := il;
    AssertFalse('nothing set: no flag', tfUseHiconMain in FDlg.Flags);
    FDlg.CustomMainIconIndex := 1;
    AssertTrue('setting it sets tfUseHiconMain, as VCL', tfUseHiconMain in FDlg.Flags);
    FDlg.CustomFooterIconIndex := 0;
    AssertTrue('and tfUseHiconFooter', tfUseHiconFooter in FDlg.Flags);
    Build;
    AssertSame('the main icon is the picture', il, FForm.MainIconView.Images);
    AssertEquals('item 1', 1, FForm.MainIconView.ImageIndex);
    AssertEquals('no status colours on it', '', FForm.MainIconView.StyleOverride);
    AssertSame('the footer icon too', il, FForm.FooterIconView.Images);
    AssertEquals('item 0', 0, FForm.FooterIconView.ImageIndex);
    FForm.MainIconView.Icon := tdiError;
    AssertEquals('Icon set over a picture: the picture keeps the theme ink', '',
      FForm.MainIconView.StyleOverride);
    AssertSame('and stays', il, FForm.MainIconView.Images);
    { While open: cleared, it is the stock icon again. }
    FDlg.CustomMainIconIndex := -1;
    AssertFalse('cleared: the flag goes', tfUseHiconMain in FDlg.Flags);
    AssertNull('the stock icon again', FForm.MainIconView.Images);
    AssertTrue('the Icon set meanwhile, in its status colour',
      Pos('--danger', FForm.MainIconView.StyleOverride) > 0);
    { The flag decides: off, the stock icon shows though an index is set. }
    FDlg.CustomMainIconIndex := 0;
    FDlg.Flags := FDlg.Flags - [tfUseHiconMain];
    Build;
    AssertNull('tfUseHiconMain off: MainIcon', FForm.MainIconView.Images);
    AssertSame('the footer keeps its own flag', il, FForm.FooterIconView.Images);
    FDlg.Flags := FDlg.Flags - [tfUseHiconFooter];
    Build;
    AssertNull('tfUseHiconFooter off: FooterIcon', FForm.FooterIconView.Images);
    { No stock icon, a custom one: there is an icon. }
    FDlg.MainIcon := tdiNone;
    FDlg.FooterIcon := tdiNone;
    FDlg.Flags := FDlg.Flags + [tfUseHiconMain, tfUseHiconFooter];
    Build;
    AssertNotNull('MainIcon tdiNone and a custom icon: shown', FForm.MainIconView);
    AssertEquals('item 0', 0, FForm.MainIconView.ImageIndex);
    AssertNotNull('FooterIcon tdiNone and a custom icon: shown', FForm.FooterIconView);
    { The list going away takes the pictures with it. }
    FreeAndNil(il);
    AssertNull('the list freed: the component forgot it', FDlg.Images);
    AssertNull('and the open dialog with it', FForm.MainIconView.Images);
    AssertNull('the footer too', FForm.FooterIconView.Images);
  finally il.Free; end;
end;

procedure TTaskDialogTest.TestACustomIconByNameSurvivesAReorder;
var
  coll: TTyImageCollection;
  vil: TTyVirtualImageList;
  first, second: string;
begin
  coll := TTyImageCollection.Create(nil);
  vil := TTyVirtualImageList.Create(nil);
  try
    vil.Collection := coll;
    TyAddPlaceIcons(coll, vil.Names);
    AssertTrue('precondition: two named icons', vil.Names.Count >= 2);
    first := vil.Names[0];
    second := vil.Names[1];
    FDlg.CustomFooterIconName := 'not-yet';
    AssertTrue('a name before any list sets the flag too', tfUseHiconFooter in FDlg.Flags);
    FDlg.CustomFooterIconName := '';
    AssertFalse('and cleared, clears it', tfUseHiconFooter in FDlg.Flags);
    FDlg.Images := vil;
    FDlg.CustomMainIconName := second;
    AssertTrue('a name sets the flag too', tfUseHiconMain in FDlg.Flags);
    Build;
    AssertEquals('the named one', 1, FForm.MainIconView.ImageIndex);
    vil.Names.Exchange(0, 1);
    AssertEquals('the list reordered: the name still finds it',
      TyImageIndexOfName(vil, second), FForm.MainIconView.ImageIndex);
    AssertEquals('which is now first', 0, FForm.MainIconView.ImageIndex);
  finally
    FreeAndNil(FForm);
    FDlg.Images := nil;
    vil.Free;
    coll.Free;
  end;
end;

{ A form file says what Flags are: reading CustomMainIconIndex does not put back a flag the
  file has taken out. }
procedure TTaskDialogTest.TestTheCustomIconFlagsComeFromTheFormFile;
var
  bin: TMemoryStream;
  d2: TTyTaskDialog;
  il: TImageList;
begin
  il := TwoPictureList(nil);
  bin := TMemoryStream.Create;
  d2 := TTyTaskDialog.Create(nil);
  try
    FDlg.Images := il;
    FDlg.CustomMainIconIndex := 1;
    FDlg.Flags := FDlg.Flags - [tfUseHiconMain];
    AssertTrue('written: the index', Pos('CustomMainIconIndex = 1', StreamOf(FDlg)) > 0);
    bin.WriteComponent(FDlg);
    bin.Position := 0;
    bin.ReadComponent(d2);
    AssertEquals('read: the index', 1, d2.CustomMainIconIndex);
    AssertFalse('and the flag stays out', tfUseHiconMain in d2.Flags);
  finally
    d2.Free;
    bin.Free;
    FDlg.Images := nil;
    il.Free;
  end;
end;

{ How many pixels of AView, painted on white, are within 40 of (AR, AG, AB) in every channel. }
function InkCount(AView: TControl; AR, AG, AB: Byte): Integer;
var
  bmp: TBitmap;
  shot: TBGRABitmap;
  x, y: Integer;
  px: TBGRAPixel;
begin
  Result := 0;
  bmp := TBitmap.Create;
  try
    bmp.PixelFormat := pf32bit;
    bmp.SetSize(AView.Width, AView.Height);
    bmp.Canvas.Brush.Color := clWhite;
    bmp.Canvas.FillRect(0, 0, bmp.Width, bmp.Height);
    TyTestPaintTree(AView, bmp, nil);
    shot := TBGRABitmap.Create(bmp);
    try
      for y := 0 to shot.Height - 1 do
        for x := 0 to shot.Width - 1 do
        begin
          px := shot.GetPixel(x, y);
          if (Abs(Integer(px.red) - AR) < 40) and (Abs(Integer(px.green) - AG) < 40)
             and (Abs(Integer(px.blue) - AB) < 40) then
            Inc(Result);
        end;
    finally shot.Free; end;
  finally bmp.Free; end;
end;

{ #440: a glyph of an icon font is drawn in the ink of the text, so it follows the theme; a
  picture keeps its own colours whatever the ink. }
procedure TTaskDialogTest.TestACustomGlyphTakesTheInkAPictureKeepsItsColours;
var
  glyphs: TTyVirtualImageList;
  pics: TImageList;
begin
  glyphs := TTyVirtualImageList.Create(nil);
  pics := TwoPictureList(nil);
  try
    glyphs.IconFont := TyLucideFont;
    glyphs.Names.Add(TyIconHouse);
    FDlg.Text := 'Hello.';
    FDlg.Images := glyphs;
    FDlg.CustomMainIconName := TyIconHouse;
    Build;
    AssertEquals('precondition: the glyph', 0, FForm.MainIconView.ImageIndex);
    FForm.MainIconView.StyleOverride := 'color: #00C000;';
    AssertTrue('the glyph is drawn in the ink', InkCount(FForm.MainIconView, 0, $C0, 0) > 20);
    FForm.MainIconView.StyleOverride := 'color: #0000C0;';
    AssertEquals('another ink: none of the first', 0, InkCount(FForm.MainIconView, 0, $C0, 0));
    AssertTrue('the glyph in the new ink', InkCount(FForm.MainIconView, 0, 0, $C0) > 20);
    FreeAndNil(FForm);
    FDlg.Images := pics;
    FDlg.CustomMainIconName := '';
    FDlg.CustomMainIconIndex := 0;
    Build;
    FForm.MainIconView.StyleOverride := 'color: #00C000;';
    AssertTrue('the picture: red', InkCount(FForm.MainIconView, $FF, 0, 0) > 20);
    AssertEquals('and not in the ink', 0, InkCount(FForm.MainIconView, 0, $C0, 0));
  finally
    FreeAndNil(FForm);
    FDlg.Images := nil;
    pics.Free;
    glyphs.Free;
  end;
end;

procedure TTaskDialogTest.TestTheProgressBarAssignsStateAndSpeed;
var
  d2: TTyTaskDialog;
begin
  d2 := TTyTaskDialog.Create(nil);
  try
    FDlg.ProgressBar.State := pbsPaused;
    FDlg.ProgressBar.MarqueeSpeed := 40;
    d2.ProgressBar.Assign(FDlg.ProgressBar);
    AssertEquals('State', Ord(pbsPaused), Ord(d2.ProgressBar.State));
    AssertEquals('MarqueeSpeed', 40, Integer(d2.ProgressBar.MarqueeSpeed));
  finally
    d2.Free;
  end;
end;

initialization
  RegisterTest(TTaskDialogTest);
end.
