unit test.dialogs.about;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Graphics, Controls, Forms, LCLType, fpcunit, testregistry,
  BGRABitmap, BGRABitmapTypes, test.devicescale.support, test.dpi.support,
  tyControls.Base, tyControls.Button, tyControls.ColorMath, tyControls.Controller,
  tyControls.Dialogs.About,
  tyControls.Image, tyControls.Memo, tyControls.Panel, tyControls.ScrollBox,
  tyControls.ScrollContent, tyControls.StrConsts, tyControls.TyLabel, tyControls.Types;
type
  { The About dialog's contract. RowCount keeps its 3.0.4 meaning: the description's lines,
    the copyright, the license name and the homepage, each only when given.

    #332: one centred page -- the icon, the name, the developer, a version pill, the
    description, a group of link rows, a group of rows for the long texts and a footer. Every
    field shows in its place when it is given and leaves no trace when it is not; the window is
    as tall as its content, and only a page too tall for the screen scrolls, the button bar
    outside it.

    #337, as option A of #332 drew it: the window is --surface under its own title bar, a
    --border hairline runs over the button bar, Back is a link in the accent, and opening a
    page leaves the focus on Close (the text would show its caret), the keys still scrolling
    the text. }
  TAboutDialogTest = class(TTestCase)
  published
    procedure TestAllFieldsPresent;
    procedure TestHidesEmptyFields;
    procedure TestMultilineDescription;
    procedure TestDescriptionWrapsIntoMoreSpace;
    procedure TestEveryFieldShowsInItsPlace;
    procedure TestEmptyAndBlankFieldsLeaveNoTrace;
    procedure TestVersionPrefixIsNotRepeated;
    procedure TestLicenseWithoutTextGoesToTheFooter;
    procedure TestLinkRowsOpenTheirAddresses;
    procedure TestHomepageHasKeyboardAction;
    procedure TestApplicationIconWhenNoneIsGiven;
    procedure TestCentredOnOneAxis;
    procedure TestCompactIsShorter;
    procedure TestEverythingFitsAtModernDensity;
    procedure TestLongDescriptionScrollsOnlyTheBody;
    procedure TestLongNameWraps;
    procedure TestThePageIsOneBackground;
    procedure TestARuleRunsOverTheButtonBar;
    procedure TestAppIconIsCopied;
    procedure TestExplicitControllerThemesTheContent;
    procedure TestStandaloneDialogUsesTheGlobalController;
    procedure TestThemeChangeUpdatesTheWindowBackground;
    procedure TestChangingControllerRebindsTheWindowAndContent;
    procedure TestARowOpensItsPage;
    procedure TestBackReturnsAndRefocusesTheRow;
    procedure TestEscapeStillCloses;
    procedure TestPageTextIsReadOnlyAndCopyable;
    procedure TestThemeChangeKeepsThePage;
    procedure TestRightToLeftBackIsAtTheStart;
    procedure TestSetInfoReturnsToTheMainPage;
    procedure TestTheLicensePageNamesTheLicense;
    procedure TestPageHeaderIsOneLine;
    procedure TestPageTextHasNoFrame;
    procedure TestBackReadsAsALink;
    procedure TestTheKeysScrollAPageFromClose;
    procedure TestTheWindowIsAsTallAsThePage;
    procedure TestAtHighPPI;
    procedure TestALongVersionEndsInAnEllipsis;
    procedure TestAnAddressWithoutASchemeOpens;
    procedure TestTheRowsAreButtonsToAScreenReader;
  end;
implementation

type
  TAboutFormAccess = class(TTyAboutForm) end;
  TAboutSurfaceAccess = class(TTyCustomControl) end;
  TAboutRowAccess = class(TTyAboutRow) end;
  TAboutMemoAccess = class(TTyMemo) end;

const
  Dot = ' '#$C2#$B7' ';

var
  Opened: TStringList;

function RecordURL(const AURL: string): Boolean;
begin
  Opened.Add(AURL);
  Result := True;
end;

{ Every field, with the values the design was drawn with. }
function FullInfo: TTyAboutInfo;
begin
  Result := Default(TTyAboutInfo);
  Result.AppName := 'TyControls';
  Result.Developer := 'ACTom';
  Result.Version := '3.0.5';
  Result.Build := '2026.12.05';
  Result.Description := 'Cross-platform, skinnable controls for Lazarus.';
  Result.Copyright := '(c) 2025-2026 ACTom';
  Result.License := 'Modified LGPL';
  Result.Homepage := 'https://github.com/ACTom/TyControls';
  Result.SupportURL := 'https://github.com/ACTom/TyControls/discussions';
  Result.IssueURL := 'https://github.com/ACTom/TyControls/issues';
  Result.ReleaseNotes := '3.0.5: the About dialog shows release notes, credits and the license.';
  Result.Credits := 'ACTom and the TyControls contributors';
  Result.LicenseText := 'This library is free software; see COPYING.modifiedLGPL.txt.';
end;

function FindLabel(d: TTyAboutForm; const ACaption: string): TTyLabel;
var i: Integer;
begin
  Result := nil;
  for i := 0 to d.ComponentCount - 1 do
    if (d.Components[i] is TTyLabel) and (TTyLabel(d.Components[i]).Caption = ACaption) then
      Exit(TTyLabel(d.Components[i]));
end;

function VisibleLabels(d: TTyAboutForm): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to d.ComponentCount - 1 do
    if (d.Components[i] is TTyLabel) and TTyLabel(d.Components[i]).Visible then Inc(Result);
end;

function FindRow(d: TTyAboutForm; const ACaption: string): TTyAboutRow;
var i: Integer;
begin
  Result := nil;
  for i := 0 to d.ComponentCount - 1 do
    if (d.Components[i] is TTyAboutRow) and (TTyAboutRow(d.Components[i]).Caption = ACaption) then
      Exit(TTyAboutRow(d.Components[i]));
end;

function FindPage(d: TTyAboutForm): TTyScrollBox;
var i: Integer;
begin
  Result := nil;
  for i := 0 to d.ComponentCount - 1 do
    if d.Components[i] is TTyScrollBox then Exit(TTyScrollBox(d.Components[i]));
end;

function FindImage(d: TTyAboutForm): TTyImage;
var i: Integer;
begin
  Result := nil;
  for i := 0 to d.ComponentCount - 1 do
    if d.Components[i] is TTyImage then Exit(TTyImage(d.Components[i]));
end;

{ The groups: the panels that hold rows. }
function FindGroups(d: TTyAboutForm): TList;
var i: Integer;
begin
  Result := TList.Create;
  for i := 0 to d.ComponentCount - 1 do
    if (d.Components[i] is TTyAboutRow) and (TControl(d.Components[i]).Parent is TTyPanel) and
      (Result.IndexOf(TControl(d.Components[i]).Parent) < 0) then
      Result.Add(TControl(d.Components[i]).Parent);
end;

function FormRect(AControl: TControl; d: TTyAboutForm): TRect;
var p: TPoint;
begin
  p := AControl.ClientToParent(Point(0, 0), d);
  Result := Rect(p.X, p.Y, p.X + AControl.Width, p.Y + AControl.Height);
end;

{ Where the button bar starts. Not the bar's Top: the align pass that puts it at the bottom
  does not run on a form without a window. }
function ButtonBarTop(d: TTyAboutForm): Integer;
begin
  Result := d.ContentRect.Bottom;
end;

{ The six rows, in the order they stand. }
function RowCaption(AIndex: Integer): string;
begin
  case AIndex of
    0: Result := rsDlgAboutWebsite;
    1: Result := rsDlgAboutSupport;
    2: Result := rsDlgAboutReportIssue;
    3: Result := rsDlgAboutReleaseNotes;
    4: Result := rsDlgAboutCredits;
  else
    Result := rsDlgAboutLicense;
  end;
end;

procedure TAboutDialogTest.TestAllFieldsPresent;
var d: TTyAboutForm;
begin
  d := TyBuildAboutDialog('About', 'MyApp', 'Version 1.0',
    'A great app', '(c) 2026 Me', 'MIT', 'https://example.com');
  try
    // description(1) + copyright(1) + license(1) + homepage(1)
    AssertEquals('all four optional rows present', 4, d.RowCount);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestHidesEmptyFields;
var d: TTyAboutForm;
begin
  d := TyBuildAboutDialog('About', 'MyApp', 'Version 1.0', '', '', '', '');
  try
    AssertEquals('no body rows when every optional field is empty', 0, d.RowCount);
  finally d.Free; end;
  d := TyBuildAboutDialog('', 'MyApp', '', '', '', '', 'https://x.y');
  try
    AssertEquals('only the homepage row', 1, d.RowCount);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestMultilineDescription;
var d: TTyAboutForm;
begin
  d := TyBuildAboutDialog('About', 'MyApp', '', 'line one'#10'line two', '', '', '');
  try
    AssertEquals('a 2-line description becomes 2 rows', 2, d.RowCount);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestDescriptionWrapsIntoMoreSpace;
var d: TTyAboutForm;
    shortHeight, i: Integer;
    longDescription: string;
begin
  d := TyBuildAboutDialog('', 'MyApp', '', 'A short intro.', '', '', '');
  try
    shortHeight := d.ClientHeight;
    longDescription := '';
    for i := 1 to 20 do longDescription := longDescription + 'A sentence with several words. ';
    d.SetInfo('MyApp', '', longDescription, '', '', '');
    AssertTrue('unbroken paragraph wraps and makes room for extra lines',
      d.ClientHeight > shortHeight);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestEveryFieldShowsInItsPlace;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    lab: TTyLabel;
    row: TTyAboutRow;
    i: Integer;
begin
  info := FullInfo;
  d := TyBuildAboutDialog('', info);
  try
    lab := FindLabel(d, info.AppName);
    AssertTrue('the name', (lab <> nil) and lab.Visible);
    lab := FindLabel(d, info.Developer);
    AssertTrue('the developer', (lab <> nil) and lab.Visible);
    lab := FindLabel(d, Format(rsDlgAboutVersion, ['3.0.5']) + Dot + Format(rsDlgAboutBuild, ['2026.12.05']));
    AssertTrue('the version and the build, in one pill', (lab <> nil) and lab.Visible);
    lab := FindLabel(d, info.Description);
    AssertTrue('the description', (lab <> nil) and lab.Visible);
    lab := FindLabel(d, info.Copyright);
    AssertTrue('the copyright, as the footer', (lab <> nil) and lab.Visible);
    for i := 0 to 5 do
    begin
      row := FindRow(d, RowCaption(i));
      AssertTrue('row ' + RowCaption(i), (row <> nil) and row.Visible);
    end;
    AssertEquals('the website row shows the address without its scheme',
      'github.com/ACTom/TyControls', FindRow(d, rsDlgAboutWebsite).Value);
    AssertEquals('the support row', 'github.com/ACTom/TyControls/discussions',
      FindRow(d, rsDlgAboutSupport).Value);
    AssertEquals('the issue row', 'github.com/ACTom/TyControls/issues',
      FindRow(d, rsDlgAboutReportIssue).Value);
    AssertEquals('the website row''s hint is the whole address', info.Homepage,
      FindRow(d, rsDlgAboutWebsite).URL);
    AssertEquals('the license row shows the license''s name', 'Modified LGPL',
      FindRow(d, rsDlgAboutLicense).Value);
    AssertEquals('a link row ends with the external mark', Ord(aiExternal),
      Ord(FindRow(d, rsDlgAboutWebsite).Trailing));
    AssertEquals('a long-text row ends with the chevron', Ord(aiChevron),
      Ord(FindRow(d, rsDlgAboutCredits).Trailing));
    AssertEquals('the website row starts with the globe', Ord(aiGlobe),
      Ord(FindRow(d, rsDlgAboutWebsite).Icon));
    AssertEquals('the support row with the question mark', Ord(aiHelp),
      Ord(FindRow(d, rsDlgAboutSupport).Icon));
    AssertEquals('the issue row with the bug', Ord(aiBug),
      Ord(FindRow(d, rsDlgAboutReportIssue).Icon));
    AssertEquals('only Close in the button bar', 1, d.ButtonCount);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestEmptyAndBlankFieldsLeaveNoTrace;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    groups: TList;
    i: Integer;
begin
  info := Default(TTyAboutInfo);
  info.AppName := 'MyApp';
  info.Version := '1.0';
  info.Developer := '  ';
  info.Description := #10;
  info.Copyright := '  ';
  info.Homepage := '  ';
  info.SupportURL := #10;
  info.ReleaseNotes := '  ';
  info.Credits := #10;
  info.LicenseText := ' ';
  d := TyBuildAboutDialog('', info);
  try
    for i := 0 to 5 do
      AssertFalse('no row ' + RowCaption(i), FindRow(d, RowCaption(i)).Visible);
    groups := FindGroups(d);
    try
      AssertEquals('two groups exist', 2, groups.Count);
      for i := 0 to groups.Count - 1 do
        AssertFalse('an empty group is not shown', TControl(groups[i]).Visible);
    finally groups.Free; end;
    AssertEquals('only the name and the version', 2, VisibleLabels(d));
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestVersionPrefixIsNotRepeated;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    lab: TTyLabel;
begin
  info := Default(TTyAboutInfo);
  info.AppName := 'MyApp';
  info.Version := 'Version 3.0.5';
  d := TyBuildAboutDialog('', info);
  try
    lab := FindLabel(d, 'Version 3.0.5');
    AssertTrue('a version that says so already is shown as it is', (lab <> nil) and lab.Visible);
    info.Version := 'version 3.0.5';
    d.SetInfo(info);
    lab := FindLabel(d, 'version 3.0.5');
    AssertTrue('in any case', (lab <> nil) and lab.Visible);
    info.Version := '';
    info.Build := '42';
    d.SetInfo(info);
    lab := FindLabel(d, Format(rsDlgAboutBuild, ['42']));
    AssertTrue('the build alone', (lab <> nil) and lab.Visible);
    info.Build := '';
    d.SetInfo(info);
    AssertEquals('neither: no pill', 1, VisibleLabels(d));
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestLicenseWithoutTextGoesToTheFooter;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    lab: TTyLabel;
begin
  info := Default(TTyAboutInfo);
  info.AppName := 'MyApp';
  info.License := 'MIT';
  info.Copyright := '(c) Me';
  d := TyBuildAboutDialog('', info);
  try
    AssertFalse('no license row without the text', FindRow(d, rsDlgAboutLicense).Visible);
    lab := FindLabel(d, '(c) Me' + Dot + 'MIT');
    AssertTrue('the license''s name joins the copyright', (lab <> nil) and lab.Visible);
    info.Copyright := '';
    d.SetInfo(info);
    lab := FindLabel(d, 'MIT');
    AssertTrue('or stands alone', (lab <> nil) and lab.Visible);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestLinkRowsOpenTheirAddresses;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    saved: TTyAboutOpenURLFunc;
begin
  info := FullInfo;
  d := TyBuildAboutDialog('', info);
  saved := TyAboutOpenURL;
  Opened := TStringList.Create;
  try
    AssertTrue('out of the box a link opens with the system''s browser', Assigned(saved));
    TyAboutOpenURL := @RecordURL;
    TAboutRowAccess(FindRow(d, rsDlgAboutWebsite)).Click;
    TAboutRowAccess(FindRow(d, rsDlgAboutSupport)).Click;
    TAboutRowAccess(FindRow(d, rsDlgAboutReportIssue)).Click;
    AssertEquals('three addresses opened', 3, Opened.Count);
    AssertEquals('the website, whole', info.Homepage, Opened[0]);
    AssertEquals('the support page', info.SupportURL, Opened[1]);
    AssertEquals('the issue tracker', info.IssueURL, Opened[2]);
  finally
    TyAboutOpenURL := saved;
    FreeAndNil(Opened);
    d.Free;
  end;
end;

procedure TAboutDialogTest.TestHomepageHasKeyboardAction;
var d: TTyAboutForm;
    row: TTyAboutRow;
begin
  d := TyBuildAboutDialog('', 'MyApp', '', '', '', '', 'https://example.com');
  try
    row := FindRow(d, rsDlgAboutWebsite);
    AssertNotNull('the homepage is a row', row);
    AssertEquals('with its destination', 'https://example.com', row.URL);
    AssertTrue('tab can reach the homepage', row.TabStop);
    AssertTrue('the row activates the link', Assigned(row.OnClick));
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestApplicationIconWhenNoneIsGiven;
var d: TTyAboutForm;
    saved: TIcon;
    bmp: TBitmap;
begin
  saved := TIcon.Create;
  try
    saved.Assign(Application.Icon);
    try
      if Application.Icon.Empty then
      begin
        bmp := TBitmap.Create;
        try
          bmp.SetSize(16, 16);
          bmp.Canvas.Brush.Color := clRed;
          bmp.Canvas.FillRect(0, 0, 16, 16);
          Application.Icon.Assign(bmp);
        finally bmp.Free; end;
      end;
      AssertFalse('the application has an icon to fall back to', Application.Icon.Empty);
      d := TyBuildAboutDialog('', 'MyApp', '1.0', '', '', '', '');
      try
        AssertTrue('no icon given: the application''s', FindImage(d).Visible);
      finally d.Free; end;
      Application.Icon.Clear;
      d := TyBuildAboutDialog('', 'MyApp', '1.0', '', '', '', '');
      try
        AssertFalse('neither: no icon and no room for one', FindImage(d).Visible);
      finally d.Free; end;
    finally
      Application.Icon.Assign(saved);
    end;
  finally saved.Free; end;
end;

procedure TAboutDialogTest.TestCentredOnOneAxis;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    icon, name, pill: TRect;
    bmp: TBitmap;
begin
  info := FullInfo;
  bmp := TBitmap.Create;
  try
    bmp.SetSize(32, 32);
    bmp.Canvas.Brush.Color := clGreen;
    bmp.Canvas.FillRect(0, 0, 32, 32);
    info.AppIcon := bmp;
    d := TyBuildAboutDialog('', info);
  finally bmp.Free; end;
  try
    AssertTrue('the icon is shown', FindImage(d).Visible);
    icon := FormRect(FindImage(d), d);
    name := FormRect(FindLabel(d, info.AppName), d);
    pill := FormRect(FindLabel(d, Format(rsDlgAboutVersion, ['3.0.5']) + Dot +
      Format(rsDlgAboutBuild, ['2026.12.05'])), d);
    { Twice the centres, in whole pixels. }
    AssertTrue(Format('the icon and the name share the axis: %d, %d',
      [icon.Left + icon.Right, name.Left + name.Right]),
      Abs((icon.Left + icon.Right) - (name.Left + name.Right)) <= 2);
    AssertTrue(Format('the pill too: %d, %d', [pill.Left + pill.Right, name.Left + name.Right]),
      Abs((pill.Left + pill.Right) - (name.Left + name.Right)) <= 2);
    AssertTrue('the pill is narrower than the page', pill.Right - pill.Left < name.Right - name.Left);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestCompactIsShorter;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    full: Integer;
begin
  info := FullInfo;
  d := TyBuildAboutDialog('', info);
  try
    full := d.ClientHeight;
    info := Default(TTyAboutInfo);
    info.AppName := 'MyApp';
    info.Version := '1.0';
    d.SetInfo(info);
    AssertTrue(Format('the name and the version alone: %d, everything: %d', [d.ClientHeight, full]),
      d.ClientHeight < full);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestEverythingFitsAtModernDensity;
var d: TTyAboutForm;
    old: TTyDensity;
    i: Integer;
    r: TRect;
    work: TRect;
begin
  old := TyDefaultController.Density;
  TyDefaultController.Density := tdModern;
  try
    d := TyBuildAboutDialog('', FullInfo);
    try
      for i := 0 to 5 do
      begin
        r := FormRect(FindRow(d, RowCaption(i)), d);
        AssertTrue(Format('row %s ends (%d) above the button bar (%d)',
          [RowCaption(i), r.Bottom, ButtonBarTop(d)]), r.Bottom <= ButtonBarTop(d));
      end;
      work := Screen.PrimaryMonitor.WorkareaRect;
      AssertTrue('the window fits the screen', d.Height <= work.Bottom - work.Top);
      AssertEquals('nothing scrolls', 0, FindPage(d).ScrollY);
      AssertTrue('the page needs no scrolling',
        FindPage(d).ContentHeight <= FindPage(d).ClientHeight);
    finally d.Free; end;
  finally
    TyDefaultController.Density := old;
  end;
end;

procedure TAboutDialogTest.TestLongDescriptionScrollsOnlyTheBody;
var d: TTyAboutForm;
    i: Integer;
    longDescription: string;
    page: TTyScrollBox;
    key: Word;
    work: TRect;
begin
  longDescription := '';
  for i := 1 to 100 do longDescription := longDescription + 'More about this application' + LineEnding;
  d := TyBuildAboutDialog('', 'MyApp', '', longDescription, '', '', '');
  try
    work := Screen.PrimaryMonitor.WorkareaRect;
    AssertTrue('the window stays within the screen', d.Height <= work.Bottom - work.Top);
    page := FindPage(d);
    AssertNotNull('the page scrolls', page);
    AssertTrue('a page taller than the window scrolls', page.ContentHeight > page.ClientHeight);
    AssertTrue('the button bar is outside the scrolling page',
      ButtonBarTop(d) >= page.Top + page.Height);
    key := VK_END;
    TAboutFormAccess(d).KeyDown(key, []);
    AssertTrue('End scrolls to more of the page', page.ScrollY > 0);
    AssertEquals('the page consumes the End key', 0, Integer(key));
    d.SetInfo('MyApp', '', '', '', '', '');
    AssertEquals('a short page starts at the top again', 0, page.ScrollY);
    AssertTrue('and does not scroll', page.ContentHeight <= page.ClientHeight);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestLongNameWraps;
var d: TTyAboutForm;
    i, oneLine: Integer;
    longName: string;
    lab: TTyLabel;
begin
  d := TyBuildAboutDialog('', 'MyApp', '', '', '', '', '');
  try
    oneLine := FindLabel(d, 'MyApp').Height;
    longName := '';
    for i := 1 to 9 do longName := longName + 'Abcdefgh ';
    longName := Trim(longName) + 'ij';
    d.SetInfo(longName, '', '', '', '', '');
    lab := FindLabel(d, longName);
    AssertNotNull('the long name', lab);
    AssertTrue(Format('wraps onto more lines: %d, one line %d', [lab.Height, oneLine]),
      lab.Height > oneLine);
    AssertTrue('and stays within the page', lab.Width <= lab.Parent.ClientWidth);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestThePageIsOneBackground;
var
  controller: TTyCustomStyleController;
  d: TTyAboutForm;
  i: Integer;
  windowColor: TTyColor;
  groups: TList;
  checked: Integer;

  function Ground(AControl: TControl): TTyStyleSet;
  begin
    Result := TAboutSurfaceAccess(TTyCustomControl(AControl)).CurrentStyle;
  end;

begin
  controller := TTyCustomStyleController.Create(nil);
  try
    controller.LoadThemeCss('TyForm { background: #E8E9EC; } :root { --surface: #FFFFFF; }');
    d := TyBuildAboutDialog('', FullInfo);
    try
      d.Controller := controller;
      TAboutFormAccess(d).DoShow;
      windowColor := d.CurrentStyle.Background.Color;
      { #337: option A puts the content on --surface, not on the window's grey. }
      AssertTrue(Format('the window is --surface, not TyForm''s grey: %s',
        [TyColorToHex(windowColor, True)]), windowColor = TyRGBA($FF, $FF, $FF, $FF));
      checked := 0;
      for i := 0 to d.ComponentCount - 1 do
        if (d.Components[i] is TTyScrollBox) or (d.Components[i] is TTyScrollContent) or
          ((d.Components[i] is TTyPanel) and (TControl(d.Components[i]).Parent is TTyScrollContent)) then
        begin
          AssertTrue(d.Components[i].ClassName + ' is the window''s colour',
            (Ground(TControl(d.Components[i])).Background.Kind = tfkSolid) and
            (Ground(TControl(d.Components[i])).Background.Color = windowColor));
          AssertEquals(d.Components[i].ClassName + ' has no frame of its own', 0,
            Ground(TControl(d.Components[i])).BorderWidth);
          Inc(checked);
        end;
      AssertEquals('the scroll box, its viewport and the page', 3, checked);
      groups := FindGroups(d);
      try
        for i := 0 to groups.Count - 1 do
          { On the same ground as the page, a group is told apart by its border. }
          AssertTrue('a group has its border', Ground(TControl(groups[i])).BorderWidth > 0);
      finally groups.Free; end;
      controller.LoadThemeCss('TyForm { background: #24272C; } :root { --surface: #303030; }');
      AssertTrue('a new theme: the window follows --surface',
        d.CurrentStyle.Background.Color = TyRGBA($30, $30, $30, $FF));
      AssertTrue('and the page the window',
        Ground(FindPage(d)).Background.Color = d.CurrentStyle.Background.Color);
    finally d.Free; end;
  finally controller.Free; end;
end;

procedure TAboutDialogTest.TestAppIconIsCopied;
var icon: TBitmap;
    info: TTyAboutInfo;
    d: TTyAboutForm;
    image: TTyImage;
    nameLabel: TTyLabel;
    nameTopWithIcon: Integer;
    saved: TIcon;
begin
  info := Default(TTyAboutInfo);
  info.AppName := 'MyApp';
  info.Version := '1.0';
  icon := TBitmap.Create;
  try
    icon.SetSize(24, 24);
    icon.Canvas.Brush.Color := clBlue;
    icon.Canvas.FillRect(0, 0, 24, 24);
    info.AppIcon := icon;
    d := TyBuildAboutDialog('', info);
  finally icon.Free; end;
  saved := TIcon.Create;
  try
    saved.Assign(Application.Icon);
    try
      image := FindImage(d);
      nameLabel := FindLabel(d, info.AppName);
      AssertNotNull('image control', image);
      AssertNotNull('app name', nameLabel);
      AssertTrue('supplied icon is visible', image.Visible);
      AssertEquals('icon remains valid after the caller frees its graphic', 24, image.Picture.Width);
      nameTopWithIcon := nameLabel.Top;
      AssertTrue('the name is under the icon', nameTopWithIcon >= image.Top + image.Height);
      Application.Icon.Clear;
      info.AppIcon := nil;
      d.SetInfo(info);
      AssertFalse('no icon at all has no slot', image.Visible);
      AssertTrue('the name moves up into the space', nameLabel.Top < nameTopWithIcon);
    finally
      Application.Icon.Assign(saved);
      d.Free;
    end;
  finally saved.Free; end;
end;

procedure TAboutDialogTest.TestExplicitControllerThemesTheContent;
var controller: TTyCustomStyleController;
    d: TTyAboutForm;
    i, count: Integer;
begin
  controller := TTyCustomStyleController.Create(nil);
  try
    d := TyBuildAboutDialog('', 'MyApp', '1.0', 'Description', '', '', '');
    try
      d.Controller := controller;
      d.ApplyControllerNow;
      count := 0;
      for i := 0 to d.ComponentCount - 1 do
        if (d.Components[i] is TTyLabel) and TTyLabel(d.Components[i]).Visible then
        begin
          AssertTrue('visible labels use the dialog controller',
            TTyLabel(d.Components[i]).Controller = controller);
          Inc(count);
        end;
      AssertEquals('name, version and description', 3, count);
    finally d.Free; end;
  finally controller.Free; end;
end;

procedure TAboutDialogTest.TestStandaloneDialogUsesTheGlobalController;
var d: TTyAboutForm;
begin
  d := TyBuildAboutDialog('', 'MyApp', '1.0', '', '', '', '');
  try
    TAboutFormAccess(d).DoShow;
    AssertSame('a standalone dialog uses the global controller for its window',
      TyDefaultController, d.Controller);
  finally
    d.Free;
  end;
end;

procedure TAboutDialogTest.TestThemeChangeUpdatesTheWindowBackground;
var
  controller: TTyCustomStyleController;
  d: TTyAboutForm;
begin
  controller := TTyCustomStyleController.Create(nil);
  try
    { #337: the window is --surface. }
    controller.LoadThemeCss(':root { --surface: #FFFFFF; }');
    d := TyBuildAboutDialog('', 'MyApp', '1.0', '', '', '', '');
    try
      d.Controller := controller;
      TAboutFormAccess(d).DoShow;
      AssertEquals('light window background', clWhite, ColorToRGB(d.Color));
      controller.LoadThemeCss(':root { --surface: #101010; }');
      AssertEquals('dark window background after the theme changes',
        RGBToColor($10, $10, $10), ColorToRGB(d.Color));
    finally
      d.Free;
    end;
  finally
    controller.Free;
  end;
end;

procedure TAboutDialogTest.TestChangingControllerRebindsTheWindowAndContent;
var
  original, replacement: TTyCustomStyleController;
  d: TTyAboutForm;
  i: Integer;
begin
  original := TTyCustomStyleController.Create(nil);
  replacement := TTyCustomStyleController.Create(nil);
  try
    d := TyBuildAboutDialog('', FullInfo);
    try
      d.Controller := original;
      TAboutFormAccess(d).DoShow;
      d.Controller := replacement;
      { #337: the window is --surface. }
      replacement.LoadThemeCss(':root { --surface: #101010; }');
      AssertEquals('the replacement controller updates the window',
        RGBToColor($10, $10, $10), ColorToRGB(d.Color));

      d.ApplyChromeTheme(original);
      original.LoadThemeCss(':root { --surface: #FFFFFF; }');
      AssertEquals('applying chrome directly also changes the watched controller',
        clWhite, ColorToRGB(d.Color));

      d.Controller := replacement;
      FreeAndNil(original);
      for i := 0 to d.ComponentCount - 1 do
        if d.Components[i] is TTyLabel then
          AssertSame('labels follow the new controller', replacement,
            TTyLabel(d.Components[i]).Controller)
        else if d.Components[i] is TTyAboutRow then
          AssertSame('rows follow the new controller', replacement,
            TTyAboutRow(d.Components[i]).Controller);
      d.Controller := nil;
      AssertSame('clearing the controller returns to the global theme',
        TyDefaultController, d.Controller);
    finally
      d.Free;
    end;
  finally
    replacement.Free;
    original.Free;
  end;
end;

{ ---- the pages of the long texts ---------------------------------------------------------- }

function FindMemo(d: TTyAboutForm): TTyMemo;
var i: Integer;
begin
  Result := nil;
  for i := 0 to d.ComponentCount - 1 do
    if d.Components[i] is TTyMemo then Exit(TTyMemo(d.Components[i]));
end;

function FindBack(d: TTyAboutForm): TTyButton;
var i: Integer;
    c: string;
begin
  Result := nil;
  for i := 0 to d.ComponentCount - 1 do
    if d.Components[i] is TTyButton then
    begin
      c := TTyButton(d.Components[i]).Caption;
      if (Length(c) >= Length(rsDlgAboutBack)) and
        (Copy(c, Length(c) - Length(rsDlgAboutBack) + 1, MaxInt) = rsDlgAboutBack) then
        Exit(TTyButton(d.Components[i]));
    end;
end;

{ Visible, and every parent up to the dialog visible: what the user would see. IsVisible asks
  the dialog too, which a test never shows. }
function Shown(AControl: TControl; d: TTyAboutForm): Boolean;
begin
  Result := True;
  while (AControl <> nil) and (AControl <> d) do
  begin
    if not AControl.Visible then Exit(False);
    AControl := AControl.Parent;
  end;
end;

procedure OpenCredits(d: TTyAboutForm);
begin
  TAboutRowAccess(FindRow(d, rsDlgAboutCredits)).Click;
end;

procedure TAboutDialogTest.TestARowOpensItsPage;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    w, h, i: Integer;
    groups: TList;
begin
  info := FullInfo;
  d := TyBuildAboutDialog('', info);
  try
    AssertEquals('the main page first', -1, d.ShowingPage);
    AssertFalse('no way back on the main page', FindBack(d).Visible);
    w := d.ClientWidth;
    h := d.ClientHeight;
    OpenCredits(d);
    AssertEquals('the credits', 1, d.ShowingPage);
    AssertEquals('their text', info.Credits, FindMemo(d).Text);
    AssertTrue('the text shows', Shown(FindMemo(d), d));
    AssertTrue('the way back shows', Shown(FindBack(d), d));
    groups := FindGroups(d);
    try
      for i := 0 to groups.Count - 1 do
        AssertFalse('the main page''s groups are gone', Shown(TControl(groups[i]), d));
    finally groups.Free; end;
    AssertEquals('the window keeps its width', w, d.ClientWidth);
    AssertEquals('and its height', h, d.ClientHeight);
    { #337: not the text, which would draw its caret on the first letter; Close, as when the
      dialog opens. }
    AssertTrue('the focus is on Close', d.ActiveControl = d.Buttons[0]);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestBackReturnsAndRefocusesTheRow;
var d: TTyAboutForm;
    key: Word;
begin
  d := TyBuildAboutDialog('', FullInfo);
  try
    OpenCredits(d);
    FindBack(d).Click;
    AssertEquals('Back: the main page', -1, d.ShowingPage);
    AssertTrue('the groups again', Shown(FindRow(d, rsDlgAboutCredits), d));
    AssertFalse('the text is gone', Shown(FindMemo(d), d));
    AssertTrue('the focus is back on the row that opened the page',
      d.ActiveControl = FindRow(d, rsDlgAboutCredits));

    OpenCredits(d);
    key := VK_BACK;
    TAboutFormAccess(d).KeyDown(key, []);
    AssertEquals('Backspace goes back', -1, d.ShowingPage);
    AssertEquals('and is taken', 0, Integer(key));

    OpenCredits(d);
    key := VK_LEFT;
    TAboutFormAccess(d).KeyDown(key, [ssAlt]);
    AssertEquals('Alt+Left goes back', -1, d.ShowingPage);
    AssertEquals('and is taken', 0, Integer(key));

    key := VK_BACK;
    TAboutFormAccess(d).KeyDown(key, []);
    AssertEquals('on the main page Backspace is left alone', VK_BACK, Integer(key));
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestEscapeStillCloses;
var d: TTyAboutForm;
    key: Word;
begin
  d := TyBuildAboutDialog('', FullInfo);
  try
    OpenCredits(d);
    key := VK_ESCAPE;
    TAboutFormAccess(d).KeyDown(key, []);
    AssertEquals('Esc on a page closes the dialog, as anywhere', Ord(mrCancel), Ord(d.ModalResult));
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestPageTextIsReadOnlyAndCopyable;
var d: TTyAboutForm;
    memo: TTyMemo;
begin
  d := TyBuildAboutDialog('', FullInfo);
  try
    memo := FindMemo(d);
    AssertNotNull('the page''s text', memo);
    AssertTrue('read only', memo.ReadOnly);
    AssertTrue('wrapped', memo.WordWrap);
    AssertFalse('Enter is left to the dialog', memo.WantReturns);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestThemeChangeKeepsThePage;
var d: TTyAboutForm;
    controller: TTyCustomStyleController;
    onPage: Integer;
begin
  controller := TTyCustomStyleController.Create(nil);
  try
    d := TyBuildAboutDialog('', FullInfo);
    try
      TAboutFormAccess(d).DoShow;    { from here on the dialog follows its theme }
      OpenCredits(d);
      controller.Density := tdModern;
      d.Controller := controller;
      AssertEquals('still on the credits', 1, d.ShowingPage);
      AssertTrue('their text still shows', Shown(FindMemo(d), d));
      onPage := d.ClientHeight;
      FindBack(d).Click;
      AssertEquals('the page is as tall as the main page under the new theme', d.ClientHeight, onPage);
    finally d.Free; end;
  finally controller.Free; end;
end;

procedure TAboutDialogTest.TestRightToLeftBackIsAtTheStart;
var d: TTyAboutForm;
    back, title: TRect;
    key: Word;
begin
  d := TyBuildAboutDialog('', FullInfo);
  try
    d.BiDiMode := bdRightToLeft;
    OpenCredits(d);
    back := FormRect(FindBack(d), d);
    title := FormRect(FindLabel(d, rsDlgAboutCredits), d);
    AssertTrue(Format('right to left, Back is on the right of the title: %d, %d',
      [back.Left, title.Left]), back.Left > title.Left);
    AssertEquals('right to left, its mark points right, the way back there',
      #$E2#$80#$BA, Copy(FindBack(d).Caption, 1, 3));
    key := VK_RIGHT;
    TAboutFormAccess(d).KeyDown(key, [ssAlt]);
    AssertEquals('right to left, Alt+Right goes back too', -1, d.ShowingPage);
    d.BiDiMode := bdLeftToRight;
    OpenCredits(d);
    back := FormRect(FindBack(d), d);
    title := FormRect(FindLabel(d, rsDlgAboutCredits), d);
    AssertTrue('left to right, on its left', back.Left < title.Left);
    AssertEquals('left to right, its mark points left', #$E2#$80#$B9, Copy(FindBack(d).Caption, 1, 3));
    key := VK_RIGHT;
    TAboutFormAccess(d).KeyDown(key, [ssAlt]);
    AssertEquals('left to right, Alt+Right is not back', 1, d.ShowingPage);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestSetInfoReturnsToTheMainPage;
var d: TTyAboutForm;
begin
  d := TyBuildAboutDialog('', FullInfo);
  try
    OpenCredits(d);
    d.SetInfo(FullInfo);
    AssertEquals('new information: the main page', -1, d.ShowingPage);
    AssertTrue('its rows', Shown(FindRow(d, rsDlgAboutCredits), d));
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestTheLicensePageNamesTheLicense;
var d: TTyAboutForm;
    info: TTyAboutInfo;
begin
  info := FullInfo;
  d := TyBuildAboutDialog('', info);
  try
    TAboutRowAccess(FindRow(d, rsDlgAboutLicense)).Click;
    AssertEquals('the license', 2, d.ShowingPage);
    AssertEquals('its text', info.LicenseText, FindMemo(d).Text);
    AssertNotNull('the title names the license', FindLabel(d, rsDlgAboutLicense + Dot + info.License));
    FindBack(d).Click;
    TAboutRowAccess(FindRow(d, rsDlgAboutReleaseNotes)).Click;
    AssertEquals('the release notes', 0, d.ShowingPage);
    AssertEquals('their text', info.ReleaseNotes, FindMemo(d).Text);
    AssertNotNull('the title', FindLabel(d, rsDlgAboutReleaseNotes));
  finally d.Free; end;
end;

{ The way back and the page's name stand on one line: their middles at one height. }
procedure TAboutDialogTest.TestPageHeaderIsOneLine;
var d: TTyAboutForm;
    back, title: TRect;
begin
  d := TyBuildAboutDialog('', FullInfo);
  try
    OpenCredits(d);
    back := FormRect(FindBack(d), d);
    title := FormRect(FindLabel(d, rsDlgAboutCredits), d);
    AssertTrue(Format('twice the middles: Back %d, the title %d',
      [back.Top + back.Bottom, title.Top + title.Bottom]),
      Abs((back.Top + back.Bottom) - (title.Top + title.Bottom)) <= 2);
  finally d.Free; end;
end;

{ A page's text is part of the window: no border, and no focus ring when it has the focus. }
{ #337: a --border hairline across the window on the button bar's top edge, on the main page and
  on a page of a long text. }
procedure TAboutDialogTest.TestARuleRunsOverTheButtonBar;
var
  controller: TTyCustomStyleController;
  d: TTyAboutForm;

  function Rules: Integer;
  var i: Integer;
      p: TTyPanel;
  begin
    Result := 0;
    for i := 0 to d.ComponentCount - 1 do
      if d.Components[i] is TTyPanel then
      begin
        p := TTyPanel(d.Components[i]);
        if (p.Parent = TAboutFormAccess(d).ButtonBar) and Shown(p, d) and (p.Top = 0) and
          (p.Left = 0) and
          (p.Width = d.ClientWidth) and (p.Height = d.Px(1)) then
        begin
          AssertTrue('the rule is --border',
            TAboutSurfaceAccess(TTyCustomControl(p)).CurrentStyle.Background.Color =
            TyRGBA($D1, $D5, $DB, $FF));
          Inc(Result);
        end;
      end;
  end;

begin
  controller := TTyCustomStyleController.Create(nil);
  try
    controller.LoadThemeCss(':root { --surface: #FFFFFF; --border: #D1D5DB; }');
    d := TyBuildAboutDialog('', FullInfo);
    try
      d.Controller := controller;
      TAboutFormAccess(d).DoShow;
      AssertEquals('one rule over the button bar on the main page', 1, Rules);
      OpenCredits(d);
      AssertEquals('and on a page', 1, Rules);
    finally d.Free; end;
  finally controller.Free; end;
end;

procedure TAboutDialogTest.TestPageTextHasNoFrame;
var d: TTyAboutForm;
    s: TTyStyleSet;
begin
  d := TyBuildAboutDialog('', FullInfo);
  try
    OpenCredits(d);
    s := TAboutSurfaceAccess(TTyCustomControl(FindMemo(d))).StyleInState([tysFocused]);
    AssertEquals('no border', 0, s.BorderWidth);
    AssertTrue('no focus ring', not (tpOutline in s.Present) or (s.OutlineWidth = 0));
    AssertTrue('the window''s colour', s.Background.Color = d.CurrentStyle.Background.Color);
  finally d.Free; end;
end;

{ #337: Back is a link in the accent, set apart from the page's title in the text colour. }
procedure TAboutDialogTest.TestBackReadsAsALink;
var
  controller: TTyCustomStyleController;
  d: TTyAboutForm;
  back: TTyButton;
begin
  controller := TTyCustomStyleController.Create(nil);
  try
    controller.LoadThemeCss(':root { --accent: #2F6FDC; --on-surface: #1F2937; } ' +
      'TyButton { color: var(--on-surface); } TyButton.ghost { color: var(--on-surface); }');
    d := TyBuildAboutDialog('', FullInfo);
    try
      d.Controller := controller;
      TAboutFormAccess(d).DoShow;
      OpenCredits(d);
      back := FindBack(d);
      AssertTrue(Format('Back is in the accent: %s',
        [TyColorToHex(TAboutSurfaceAccess(TTyCustomControl(back)).CurrentStyle.TextColor, True)]),
        TAboutSurfaceAccess(TTyCustomControl(back)).CurrentStyle.TextColor =
        TyRGBA($2F, $6F, $DC, $FF));
      AssertEquals('still a flat button', 'ghost', back.StyleClass);
    finally d.Free; end;
  finally controller.Free; end;
end;

{ #337: with the focus left on Close, the keys that scroll the text still scroll it; in the text
  itself they are the text's own. }
procedure TAboutDialogTest.TestTheKeysScrollAPageFromClose;
var
  d: TTyAboutForm;
  info: TTyAboutInfo;
  memo: TAboutMemoAccess;
  i, top: Integer;
  key: Word;

  procedure Press(AKey: Word);
  begin
    key := AKey;
    TAboutFormAccess(d).KeyDown(key, []);
  end;

begin
  info := FullInfo;
  info.Credits := '';
  for i := 1 to 200 do info.Credits := info.Credits + 'Credit line ' + IntToStr(i) + LineEnding;
  d := TyBuildAboutDialog('', info);
  try
    OpenCredits(d);
    memo := TAboutMemoAccess(FindMemo(d));
    AssertTrue('a text taller than its box', memo.MaxTopLine > 0);
    AssertEquals('at its start', 0, memo.TopLine);
    Press(VK_DOWN);
    AssertEquals('Down: a line further', 1, memo.TopLine);
    AssertEquals('the key is used', 0, key);
    Press(VK_UP);
    AssertEquals('Up: back again', 0, memo.TopLine);
    Press(VK_NEXT);
    AssertTrue(Format('Page Down: a page further, %d', [memo.TopLine]), memo.TopLine > 1);
    top := memo.TopLine;
    Press(VK_PRIOR);
    AssertTrue('Page Up: back', memo.TopLine < top);
    Press(VK_END);
    AssertEquals('End: the last page', memo.MaxTopLine, memo.TopLine);
    Press(VK_HOME);
    AssertEquals('Home: the first', 0, memo.TopLine);
    AssertTrue('the focus never moved', d.ActiveControl = d.Buttons[0]);
    { In the text the keys move the caret, as in any text box: the dialog leaves them alone. }
    d.ActiveControl := memo;
    Press(VK_DOWN);
    AssertEquals('in the text, the key is the text''s', VK_DOWN, key);
    AssertEquals('and the dialog scrolled nothing', 0, memo.TopLine);
    { On the main page the keys are not the text's at all. }
    FindBack(d).Click;
    d.ActiveControl := d.Buttons[0];
    Press(VK_DOWN);
    AssertEquals('on the main page Down is not taken', VK_DOWN, key);
  finally d.Free; end;
end;

{ The page is measured at the width it is laid out at, and the window is made exactly as tall:
  no strip of nothing under the footer, and the page as wide as --about-width. }
procedure TAboutDialogTest.TestTheWindowIsAsTallAsThePage;
var d: TTyAboutForm;
    page: TTyScrollBox;
    info: TTyAboutInfo;
begin
  info := FullInfo;
  d := TyBuildAboutDialog('', info);
  try
    page := FindPage(d);
    AssertTrue(Format('the page (%d) fills the window''s content (%d)',
      [page.ContentHeight, page.ClientHeight]), Abs(page.ClientHeight - page.ContentHeight) <= 1);
    AssertEquals('the page is --about-width wide', d.Px(TyDefaultController.Metric('--about-width', 0)),
      FindLabel(d, info.Description).Width);
    info.Description := '';
    d.SetInfo(info);
    AssertTrue(Format('without the description too: %d, %d', [page.ContentHeight, page.ClientHeight]),
      Abs(page.ClientHeight - page.ContentHeight) <= 1);
  finally d.Free; end;
end;

{ On a 144- and a 192-PPI screen the page is laid out in that screen's pixels: as wide as
  --about-width there, the window exactly as tall as the page, and a row's icon as much larger as
  the text beside it, inside its box. }
procedure TAboutDialogTest.TestAtHighPPI;
var
  saveScreen: Integer;
  saveScaled: Boolean;
  ppi: Integer;

  procedure Check(APPI: Integer);
  var d: TTyAboutForm;
      info: TTyAboutInfo;
      page: TTyScrollBox;
      b: TBGRABitmap;
      x, y, lo, hi: Integer;
      p: TBGRAPixel;
  begin
    TyTestSimulateScreen(APPI);
    info := FullInfo;
    d := TyBuildAboutDialog('', info);
    try
      AssertEquals('precondition: the dialog is at the screen''s PPI', APPI, d.Font.PixelsPerInch);
      page := FindPage(d);
      AssertTrue(Format('%d PPI: the page (%d) fills the content (%d)',
        [APPI, page.ContentHeight, page.ClientHeight]), Abs(page.ClientHeight - page.ContentHeight) <= 1);
      AssertEquals(Format('%d PPI: the page is --about-width wide', [APPI]),
        d.Px(TyDefaultController.Metric('--about-width', 0)), FindLabel(d, info.Description).Width);
      b := TyPaintOwnSurface(FindRow(d, rsDlgAboutWebsite), 1);
      try
        lo := MaxInt;
        hi := -1;
        for y := 0 to b.Height - 1 do
          for x := 0 to d.Px(34) - 1 do
          begin
            p := b.GetPixel(x, y);
            if (255 - p.red) + (255 - p.green) + (255 - p.blue) > 60 then
            begin
              if x < lo then lo := x;
              if x + 1 > hi then hi := x + 1;
            end;
          end;
        AssertTrue(Format('%d PPI: the globe is %d px wide, for a 16-px box scaled (%d)',
          [APPI, hi - lo, d.Px(16)]), (hi - lo >= d.Px(14)) and (hi - lo <= d.Px(16)));
      finally b.Free; end;
    finally d.Free; end;
  end;

begin
  saveScreen := TyTestScreenPPI;
  saveScaled := Application.Scaled;
  Application.Scaled := False;
  try
    for ppi in [144, 192] do Check(ppi);
  finally
    Application.Scaled := saveScaled;
    TyTestSimulateScreen(saveScreen);
  end;
end;

{ #377: the version pill grows with its text up to the page's width and no further; a version too
  long for that ends in an ellipsis inside the pill, and the pill's hint has the whole of it. A
  version that fits is shown whole, with no hint. }
procedure TAboutDialogTest.TestALongVersionEndsInAnEllipsis;
const
  Ellipsis = #$E2#$80#$A6;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    pill: TTyLabel;
    i, w, h: Integer;
    full, shown, start: string;
begin
  info := FullInfo;
  info.Build := '';
  info.Version := '3.0.5';
  for i := 1 to 30 do info.Version := info.Version + '-nightly';
  full := Format(rsDlgAboutVersion, [info.Version]);
  start := Format(rsDlgAboutVersion, ['3.0.5']);
  d := TyBuildAboutDialog('', info);
  try
    pill := nil;
    for i := 0 to d.ComponentCount - 1 do
      if (d.Components[i] is TTyLabel) and
        (Copy(TTyLabel(d.Components[i]).Caption, 1, Length(start)) = start) then
        pill := TTyLabel(d.Components[i]);
    AssertNotNull('the pill', pill);
    shown := pill.Caption;
    AssertEquals('it ends in an ellipsis: ' + shown, Ellipsis,
      Copy(shown, Length(shown) - Length(Ellipsis) + 1, Length(Ellipsis)));
    AssertEquals('after the start of the version', Copy(full, 1, Length(shown) - Length(Ellipsis)),
      Copy(shown, 1, Length(shown) - Length(Ellipsis)));
    AssertTrue(Format('the pill is no wider than the page (%d, %d)', [pill.Width, pill.Parent.ClientWidth]),
      pill.Width <= pill.Parent.ClientWidth);
    w := 0;
    h := 0;
    pill.InvalidatePreferredSize;
    pill.GetPreferredSize(w, h, True);
    AssertTrue(Format('and what it shows fits in it (%d, %d)', [w, pill.Width]), w <= pill.Width);
    AssertEquals('the hint has the whole version', full, pill.Hint);
    AssertTrue('and shows', pill.ShowHint);
    info.Version := '3.0.5';
    d.SetInfo(info);
    AssertEquals('a version that fits is whole', start, pill.Caption);
    AssertFalse('with no hint', pill.ShowHint);
  finally d.Free; end;
end;

{ #378: a link given without a scheme opens as https://, an e-mail address (an @ and no /) as
  mailto:; a link that has a scheme opens as it was given. A host and its port are not a scheme. }
procedure TAboutDialogTest.TestAnAddressWithoutASchemeOpens;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    saved: TTyAboutOpenURLFunc;
begin
  AssertEquals('https://www.example.com', TyAboutLinkTarget('www.example.com'));
  AssertEquals('https://example.com/support', TyAboutLinkTarget('example.com/support'));
  AssertEquals('mailto:help@example.com', TyAboutLinkTarget('help@example.com'));
  AssertEquals('an @ in a path is not an e-mail address', 'https://example.com/@team',
    TyAboutLinkTarget('example.com/@team'));
  AssertEquals('https://example.com:8080/x', TyAboutLinkTarget('example.com:8080/x'));
  AssertEquals('https://localhost:8080', TyAboutLinkTarget('localhost:8080'));
  AssertEquals('https://example.com', TyAboutLinkTarget('//example.com'));
  AssertEquals('https://example.com', TyAboutLinkTarget('https://example.com'));
  AssertEquals('http://example.com', TyAboutLinkTarget('http://example.com'));
  AssertEquals('HTTPS://EXAMPLE.COM', TyAboutLinkTarget('HTTPS://EXAMPLE.COM'));
  AssertEquals('ftp://files.example.com', TyAboutLinkTarget('ftp://files.example.com'));
  AssertEquals('file:///C:/Docs/Help.html', TyAboutLinkTarget('file:///C:/Docs/Help.html'));
  AssertEquals('mailto:help@example.com', TyAboutLinkTarget('mailto:help@example.com'));
  AssertEquals('tel:+15551234', TyAboutLinkTarget('tel:+15551234'));
  AssertEquals('', TyAboutLinkTarget(''));

  info := FullInfo;
  info.Homepage := 'www.example.com';
  info.SupportURL := 'help@example.com';
  info.IssueURL := 'https://example.com/issues';
  d := TyBuildAboutDialog('', info);
  saved := TyAboutOpenURL;
  Opened := TStringList.Create;
  try
    TyAboutOpenURL := @RecordURL;
    TAboutRowAccess(FindRow(d, rsDlgAboutWebsite)).Click;
    TAboutRowAccess(FindRow(d, rsDlgAboutSupport)).Click;
    TAboutRowAccess(FindRow(d, rsDlgAboutReportIssue)).Click;
    AssertEquals('three addresses opened', 3, Opened.Count);
    AssertEquals('the website, on the web', 'https://www.example.com', Opened[0]);
    AssertEquals('support, by e-mail', 'mailto:help@example.com', Opened[1]);
    AssertEquals('the issue tracker as it was given', info.IssueURL, Opened[2]);
    AssertEquals('the row still shows the address as it was given', 'www.example.com',
      FindRow(d, rsDlgAboutWebsite).URL);
  finally
    TyAboutOpenURL := saved;
    FreeAndNil(Opened);
    d.Free;
  end;
end;

{ #379: to assistive technology each row that opens a link or a page is a button (Lazarus 3.0 has
  no link role), named by its caption; what the row shows at its end -- the address, the license's
  name -- is its description. }
procedure TAboutDialogTest.TestTheRowsAreButtonsToAScreenReader;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    row: TTyAboutRow;
    i: Integer;
begin
  info := FullInfo;
  d := TyBuildAboutDialog('', info);
  try
    for i := 0 to 5 do
    begin
      row := FindRow(d, RowCaption(i));
      AssertNotNull(RowCaption(i), row);
      AssertEquals(RowCaption(i) + ' is a button', Ord(larButton), Ord(row.AccessibleRole));
      AssertEquals(RowCaption(i) + ' is named by its caption', RowCaption(i), row.AccessibleName);
    end;
    AssertEquals('the website row says where it goes', 'github.com/ACTom/TyControls',
      FindRow(d, rsDlgAboutWebsite).AccessibleDescription);
    AssertEquals('the license row names the license', info.License,
      FindRow(d, rsDlgAboutLicense).AccessibleDescription);
    AssertEquals('a row with nothing at its end has no description', '',
      FindRow(d, rsDlgAboutCredits).AccessibleDescription);
    info.Homepage := 'https://example.org/home';
    d.SetInfo(info);
    AssertEquals('and follows a new address', 'example.org/home',
      FindRow(d, rsDlgAboutWebsite).AccessibleDescription);
  finally d.Free; end;
end;

initialization
  RegisterTest(TAboutDialogTest);
end.
