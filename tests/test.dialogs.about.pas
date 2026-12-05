unit test.dialogs.about;
{$mode objfpc}{$H+}
interface
uses Classes, SysUtils, Graphics, LCLType, Forms, fpcunit, testregistry,
  test.dpi.support,
  tyControls.Base, tyControls.Button, tyControls.Controller, tyControls.Dialogs,
  tyControls.Dialogs.About,
  tyControls.Image, tyControls.Memo, tyControls.Panel, tyControls.ScrollBox,
  tyControls.ScrollContent, tyControls.StrConsts, tyControls.TabSet, tyControls.TyLabel,
  tyControls.Types;
type
  { The About dialog's contract: every optional field (description / copyright / license /
    homepage) becomes a body row ONLY when non-empty, so the dialog shrinks to what it has. }
  TAboutDialogTest = class(TTestCase)
  published
    procedure TestAllFieldsPresent;
    procedure TestHidesEmptyFields;
    procedure TestMultilineDescription;
    procedure TestDescriptionWrapsIntoMoreSpace;
    procedure TestLongDescriptionKeepsDialogOnScreen;
    procedure TestHomepageHasKeyboardAction;
    procedure TestTheLinksAreNeverUnderTheirComfortableHeight;
    procedure TestTheLinksAreAsTallAsTheDialogsButtonsAtModernDensity;
    procedure TestDetailsUseAvailableSections;
    procedure TestCompactSurfacesFollowTheForm;
    procedure TestAppIconIsCopied;
    procedure TestExplicitControllerThemesTheContent;
    procedure TestStandaloneDialogUsesTheGlobalController;
    procedure TestThemeChangeUpdatesTheWindowBackground;
    procedure TestChangingControllerRebindsTheWindowAndContent;
  end;
implementation

type
  TAboutFormAccess = class(TTyAboutForm) end;
  TAboutSurfaceAccess = class(TTyCustomControl) end;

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

procedure TAboutDialogTest.TestLongDescriptionKeepsDialogOnScreen;
var d: TTyAboutForm;
    i: Integer;
    longDescription: string;
    overview: TTyScrollBox;
    key: Word;
begin
  longDescription := '';
  for i := 1 to 100 do longDescription := longDescription + 'More about this application' + LineEnding;
  d := TyBuildAboutDialog('', 'MyApp', '', longDescription, '', '', '');
  try
    AssertTrue('overview fits a normal desktop at its current DPI', d.ClientHeight < d.Px(640));
    overview := nil;
    for i := 0 to d.ComponentCount - 1 do
      if d.Components[i] is TTyScrollBox then overview := TTyScrollBox(d.Components[i]);
    AssertNotNull('long overview has a scrolling viewport', overview);
    key := VK_END;
    TAboutFormAccess(d).KeyDown(key, []);
    AssertTrue('End scrolls to more of the overview', overview.ScrollY > 0);
    AssertEquals('the overview consumes the End key', 0, Integer(key));
    d.SetInfo('MyApp', '', '', '', '', '');
    AssertEquals('changing to compact resets the scroll position', 0, overview.ScrollY);
    AssertTrue('hidden rows no longer expand the overview', overview.ContentHeight <= overview.ClientHeight);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestHomepageHasKeyboardAction;
var d: TTyAboutForm;
    i: Integer;
    button: TTyButton;
begin
  d := TyBuildAboutDialog('', 'MyApp', '', '', '', '', 'https://example.com');
  try
    button := nil;
    for i := 0 to d.ComponentCount - 1 do
      if (d.Components[i] is TTyButton) and
        (TTyButton(d.Components[i]).Hint = 'https://example.com') then
        button := TTyButton(d.Components[i]);
    AssertNotNull('homepage is available as an action with its destination', button);
    AssertTrue('tab can reach the homepage', button.TabStop);
    AssertTrue('button activates a link', Assigned(button.OnClick));
  finally d.Free; end;
end;

function LinkInfo: TTyAboutInfo;
begin
  Result := Default(TTyAboutInfo);
  Result.AppName := 'MyApp';
  Result.Homepage := 'https://example.com';
  Result.SupportURL := 'https://example.com/support';
  Result.IssueURL := 'https://example.com/issues';
end;

{ The Website, Support and Report-an-issue buttons. }
function LinkCount(ADialog: TTyAboutForm; var ALinks: array of TTyButton): Integer;
var i: Integer;
begin
  Result := 0;
  for i := 0 to ADialog.ComponentCount - 1 do
    if (ADialog.Components[i] is TTyButton) and
      (TTyButton(ADialog.Components[i]).StyleClass = 'about-link') and
      TTyButton(ADialog.Components[i]).Visible and (Result <= High(ALinks)) then
    begin
      ALinks[Result] := TTyButton(ADialog.Components[i]);
      Inc(Result);
    end;
end;

{ #319. The links were given the 30 px of an edit box whatever their padding said, so a theme
  with roomier buttons squeezed them (the dialog fit sweep caught it at modern density and at
  175 %). They are placed at the height they are comfortable at, as the dialog's own buttons
  are. }
procedure TAboutDialogTest.TestTheLinksAreNeverUnderTheirComfortableHeight;
var
  controller: TTyStyleController;
  d: TTyAboutForm;
  links: array[0..2] of TTyButton;
  i, n: Integer;
begin
  controller := TTyStyleController.Create(nil);
  try
    controller.LoadThemeCss('TyButton.about-link { padding: 14px 10px; }');
    d := TyBuildAboutDialog('', LinkInfo);
    try
      d.Controller := controller;
      TAboutFormAccess(d).DoShow;
      n := LinkCount(d, links);
      AssertEquals('precondition: three links', 3, n);
      for i := 0 to n - 1 do
      begin
        AssertTrue(Format('precondition: "%s" is comfortable at more than an edit box (%d > %d)',
          [links[i].Caption, links[i].ComfortableHeight, d.Px(TyDlgEditH)]),
          links[i].ComfortableHeight > d.Px(TyDlgEditH));
        AssertTrue(Format('"%s" is %d high, its comfortable height is %d',
          [links[i].Caption, links[i].Height, links[i].ComfortableHeight]),
          links[i].Height >= links[i].ComfortableHeight);
      end;
    finally d.Free; end;
  finally controller.Free; end;
end;

{ #319, the density half. At modern density a dialog's buttons are --control-height tall when
  that is more than they need; the links stood at the classic 30 px beside a 38 px Close button
  in the default theme. The token is raised here so that it, not the buttons' padding, is what
  decides whatever font the runner measures with. Asked at 96 and at 168 PPI, where the token
  has to be scaled as well. }
procedure TAboutDialogTest.TestTheLinksAreAsTallAsTheDialogsButtonsAtModernDensity;
const
  CPPIs: array[0..1] of Integer = (96, 168);
var
  controller: TTyStyleController;
  d: TTyAboutForm;
  links: array[0..2] of TTyButton;
  i, n, p, savePPI: Integer;
  saveScaled: Boolean;
begin
  savePPI := TyTestScreenPPI;
  saveScaled := Application.Scaled;
  controller := TTyStyleController.Create(nil);
  try
    controller.Density := tdModern;
    controller.StyleOverride := ':root { --control-height: 48px; }';
    Application.Scaled := False;
    for p := 0 to High(CPPIs) do
    begin
      TyTestSimulateScreen(CPPIs[p]);
      d := TyBuildAboutDialog('', LinkInfo);
      try
        d.Controller := controller;
        TAboutFormAccess(d).DoShow;
        n := LinkCount(d, links);
        AssertEquals('precondition: three links', 3, n);
        for i := 0 to n - 1 do
        begin
          AssertTrue(Format('precondition at %d PPI: the Close button (%d) is taller than "%s" needs (%d)',
            [CPPIs[p], d.Buttons[0].Height, links[i].Caption, links[i].ComfortableHeight]),
            d.Buttons[0].Height > links[i].ComfortableHeight);
          AssertEquals(Format('at %d PPI "%s" is as tall as the Close button',
            [CPPIs[p], links[i].Caption]), d.Buttons[0].Height, links[i].Height);
        end;
      finally d.Free; end;
    end;
  finally
    controller.Free;
    TyTestSimulateScreen(savePPI);
    Application.Scaled := saveScaled;
  end;
end;

procedure TAboutDialogTest.TestDetailsUseAvailableSections;
var d: TTyAboutForm;
    info: TTyAboutInfo;
    i: Integer;
    tabs: TTyTabSet;
    memo: TTyMemo;
begin
  info := Default(TTyAboutInfo);
  info.AppName := 'MyApp';
  info.ReleaseNotes := 'Initial release';
  info.Credits := '  ';
  info.LicenseText := 'Full license goes here.';
  d := TyBuildAboutDialog('', info);
  try
    tabs := nil;
    memo := nil;
    for i := 0 to d.ComponentCount - 1 do
      if d.Components[i] is TTyTabSet then tabs := TTyTabSet(d.Components[i])
      else if d.Components[i] is TTyMemo then memo := TTyMemo(d.Components[i]);
    AssertNotNull('detail tabs', tabs);
    AssertNotNull('detail text', memo);
    AssertTrue('details action is available', d.Buttons[1].Visible);
    AssertFalse('shows the overview by default', tabs.Visible);

    d.Buttons[1].Click;
    AssertTrue('details action shows the pane', tabs.Visible and memo.Visible);
    AssertEquals('ignores empty credits', 2, tabs.Tabs.Count);
    AssertEquals(rsDlgAboutReleaseNotes, tabs.Tabs[0]);
    AssertEquals(info.ReleaseNotes, memo.Text);
    tabs.TabIndex := 1;
    AssertEquals(rsDlgAboutLicense, tabs.Tabs[1]);
    AssertEquals(info.LicenseText, memo.Text);
    AssertTrue('the license is readable and copyable', memo.ReadOnly and memo.WordWrap);
    AssertFalse('Enter in the reader remains available to the default button', memo.WantReturns);
    tabs.Tabs.Move(1, 0);
    tabs.TabIndex := 1;
    AssertEquals('reordering keeps the content attached to its tab', info.ReleaseNotes, memo.Text);

    d.Buttons[1].Click;
    AssertFalse('overview action hides detail controls', tabs.Visible or memo.Visible);
    d.SetInfo(Default(TTyAboutInfo));
    AssertFalse('no details action for a compact dialog', d.Buttons[1].Visible);
  finally d.Free; end;
end;

procedure TAboutDialogTest.TestCompactSurfacesFollowTheForm;
var
  controller: TTyStyleController;
  d: TTyAboutForm;
  info: TTyAboutInfo;
  i: Integer;
  windowStyle, surfaceStyle: TTyStyleSet;
  viewport: TTyScrollContent;

  procedure CheckSurface(AControl: TTyCustomControl);
  begin
    surfaceStyle := TAboutSurfaceAccess(AControl).CurrentStyle;
    AssertTrue(AControl.ClassName + ' uses the form background',
      (surfaceStyle.Background.Kind = tfkSolid) and
      (surfaceStyle.Background.Color = windowStyle.Background.Color));
    AssertEquals(AControl.ClassName + ' has no separate frame', 0, surfaceStyle.BorderWidth);
  end;

begin
  controller := TTyStyleController.Create(nil);
  try
    controller.LoadThemeCss('TyForm { background: #E8E9EC; }');
    info := Default(TTyAboutInfo);
    info.AppName := 'MyApp';
    d := TyBuildAboutDialog('', info);
    try
      d.Controller := controller;
      TAboutFormAccess(d).DoShow;
      windowStyle := d.CurrentStyle;
      viewport := nil;
      for i := 0 to d.ComponentCount - 1 do
      begin
        if d.Components[i] is TTyScrollContent then
          viewport := TTyScrollContent(d.Components[i]);
        if (d.Components[i] is TTyPanel) or (d.Components[i] is TTyScrollContent) then
          CheckSurface(TTyCustomControl(d.Components[i]));
      end;
      AssertNotNull('overview viewport', viewport);
      CheckSurface(TTyCustomControl(d.Buttons[0].Parent));

      info.ReleaseNotes := 'Initial release';
      d.SetInfo(info);
      surfaceStyle := TAboutSurfaceAccess(TTyCustomControl(viewport)).CurrentStyle;
      AssertTrue('overview restores its themed surface when there are details',
        surfaceStyle.Background.Color <> windowStyle.Background.Color);

      info.ReleaseNotes := '';
      d.SetInfo(info);
      controller.LoadThemeCss('TyForm { background: #24272C; }');
      windowStyle := d.CurrentStyle;
      CheckSurface(viewport);
      CheckSurface(TTyCustomControl(d.Buttons[0].Parent));
    finally d.Free; end;
  finally controller.Free; end;
end;

procedure TAboutDialogTest.TestAppIconIsCopied;
var icon: TBitmap;
    info: TTyAboutInfo;
    d: TTyAboutForm;
    image: TTyImage;
    nameLabel, versionLabel: TTyLabel;
    i, nameWithIconLeft: Integer;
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
  try
    image := nil;
    nameLabel := nil;
    versionLabel := nil;
    for i := 0 to d.ComponentCount - 1 do
      if d.Components[i] is TTyImage then image := TTyImage(d.Components[i])
      else if d.Components[i] is TTyLabel then
      begin
        if TTyLabel(d.Components[i]).Caption = info.AppName then
          nameLabel := TTyLabel(d.Components[i]);
        if TTyLabel(d.Components[i]).Caption = info.Version then
          versionLabel := TTyLabel(d.Components[i]);
      end;
    AssertNotNull('image control', image);
    AssertNotNull('app name', nameLabel);
    AssertNotNull('version', versionLabel);
    AssertTrue('supplied icon is visible', image.Visible);
    AssertEquals('icon remains valid after the caller frees its graphic', 24, image.Picture.Width);
    nameWithIconLeft := nameLabel.Left;
    AssertEquals('name and version share the text column', nameWithIconLeft, versionLabel.Left);
    info.AppIcon := nil;
    d.SetInfo(info);
    AssertFalse('an empty icon has no slot', image.Visible);
    AssertTrue('app name moves into the space vacated by the icon', nameLabel.Left < nameWithIconLeft);
    AssertEquals('version also moves to the new text column', nameLabel.Left, versionLabel.Left);
  finally d.Free; end;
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
    controller.LoadThemeCss('TyForm { background: #FFFFFF; }');
    d := TyBuildAboutDialog('', 'MyApp', '1.0', '', '', '', '');
    try
      d.Controller := controller;
      TAboutFormAccess(d).DoShow;
      AssertEquals('light window background', clWhite, ColorToRGB(d.Color));
      controller.LoadThemeCss('TyForm { background: #101010; }');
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
    d := TyBuildAboutDialog('', 'MyApp', '1.0', '', '', '', '');
    try
      d.Controller := original;
      TAboutFormAccess(d).DoShow;
      d.Controller := replacement;
      replacement.LoadThemeCss('TyForm { background: #101010; }');
      AssertEquals('the replacement controller updates the window',
        RGBToColor($10, $10, $10), ColorToRGB(d.Color));

      d.ApplyChromeTheme(original);
      original.LoadThemeCss('TyForm { background: #FFFFFF; }');
      AssertEquals('applying chrome directly also changes the watched controller',
        clWhite, ColorToRGB(d.Color));

      d.Controller := replacement;
      FreeAndNil(original);
      for i := 0 to d.ComponentCount - 1 do
        if d.Components[i] is TTyLabel then
          AssertSame('labels follow the new controller', replacement,
            TTyLabel(d.Components[i]).Controller);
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

initialization
  RegisterTest(TAboutDialogTest);
end.
