unit tyControls.Dialogs.About;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Graphics, Controls, Forms, Types,
  tyControls.Controller, tyControls.Dialogs, tyControls.Button, tyControls.Image,
  tyControls.Memo, tyControls.Panel, tyControls.ScrollBox, tyControls.ScrollContent,
  tyControls.TabSet, tyControls.TyLabel;

type
  { All fields are optional. A supplied graphic is copied when the form is built. }
  TTyAboutInfo = record
    AppName, Version, Build, Developer, Description, Copyright, License: string;
    Homepage, SupportURL, IssueURL, ReleaseNotes, Credits, LicenseText: string;
    AppIcon: TGraphic;
  end;

  TTyAboutForm = class(TTyDialog)
  private
    FAppName: string;
    FOverview: TTyScrollBox;
    FViewport: TTyScrollContent;
    FBody, FIdentity: TTyPanel;
    FIcon: TTyImage;
    FNameLabel, FVersionLabel, FDeveloperLabel: TTyLabel;
    FDescriptionLabel, FCopyrightLabel, FLicenseLabel: TTyLabel;
    FLinks: array[0..2] of TTyButton;
    FDetailsButton: TTyButton;
    FDetailsTabs: TTyTabSet;
    FDetailsText: TTyMemo;
    FSections: array of string;
    FLayoutController: TTyCustomStyleController;
    FWatchingTheme: Boolean;
    FShowingDetails, FLayoutBusy, FFitPending: Boolean;
    function NewLabel(AParent: TWinControl; const AStyle: string): TTyLabel;
    function NewLink(const ACaption: string): TTyButton;
    procedure OpenLink(Sender: TObject);
    procedure FocusLink(Sender: TObject);
    procedure AddSection(const AHeading, AText: string);
    procedure SelectSection(Sender: TObject);
    procedure ToggleDetails(Sender: TObject);
    procedure ShowSectionView(AShowDetails: Boolean);
    procedure WatchTheme;
    procedure ThemeChanged(Sender: TObject);
    procedure UpdateOverviewStyle;
    function LayoutMetric(const AName: string; AFallback: Integer): Integer;
    function OverviewGutter: Integer;
    function PositionOverview(AWidth: Integer): Integer;
    procedure PositionContent;
    procedure FitContent;
    procedure RefitAfterScaling(Data: PtrInt);
  protected
    procedure DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy;
      const AXProportion, AYProportion: Double); override;
    procedure DoShow; override;
    procedure ControllerChanged; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure LayoutContent; override;
    procedure TextChanged; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor CreateNew(AOwner: TComponent; Num: Integer = 0); override;
    destructor Destroy; override;
    procedure SetInfo(const AAppName, AVersion, ADescription, ACopyright,
      ALicense, AHomepage: string); overload;
    procedure SetInfo(const AInfo: TTyAboutInfo); overload;
    { Count the original description lines, copyright, license summary and homepage. }
    function RowCount: Integer;
  end;

{ Construct and configure. The caller shows and frees the form. An empty title uses
  the translated default caption. }
function TyBuildAboutDialog(const ATitle, AAppName, AVersion, ADescription,
  ACopyright, ALicense, AHomepage: string): TTyAboutForm; overload;
function TyBuildAboutDialog(const ATitle: string; const AInfo: TTyAboutInfo): TTyAboutForm; overload;
procedure TyShowAbout(const ATitle, AAppName, AVersion, ADescription,
  ACopyright, ALicense, AHomepage: string); overload;
procedure TyShowAbout(const ATitle: string; const AInfo: TTyAboutInfo); overload;

type
  { NOT a TTyComponent (unlike every other non-visual component in the library): its
    published `Version` is the HOST APPLICATION's version — the string this dialog puts
    on screen — while the shared base publishes the library's own. Inheriting would let
    the design-time editor registered for (string, TTyComponent, 'Version') attach to
    this app-version field and pop the TyControls About box from it, which is exactly
    backwards. The name belongs to the app here, so this class stays on TComponent. }
  TTyCustomAboutDialog = class(TComponent)
  private
    FTitle: TCaption;
    FInfo: TTyAboutInfo;
    FAppIcon: TPicture;
    FOnShow: TNotifyEvent;
    FOnClose: TCloseEvent;
    FOnCanClose: TCloseQueryEvent;
    function HasAppIcon: Boolean;
    procedure SetAppIcon(AValue: TPicture);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Execute;
    property Title: TCaption read FTitle write FTitle;
    property AppName: string read FInfo.AppName write FInfo.AppName;
    property Version: string read FInfo.Version write FInfo.Version;
    property Description: TCaption read FInfo.Description write FInfo.Description;
    property Copyright: string read FInfo.Copyright write FInfo.Copyright;
    property License: string read FInfo.License write FInfo.License;
    property Homepage: string read FInfo.Homepage write FInfo.Homepage;
    property OnShow: TNotifyEvent read FOnShow write FOnShow;
    property OnClose: TCloseEvent read FOnClose write FOnClose;
    property OnCanClose: TCloseQueryEvent read FOnCanClose write FOnCanClose;
    property AppIcon: TPicture read FAppIcon write SetAppIcon stored HasAppIcon;
    property Build: string read FInfo.Build write FInfo.Build;
    property Developer: string read FInfo.Developer write FInfo.Developer;
    property SupportURL: string read FInfo.SupportURL write FInfo.SupportURL;
    property IssueURL: string read FInfo.IssueURL write FInfo.IssueURL;
    property ReleaseNotes: TCaption read FInfo.ReleaseNotes write FInfo.ReleaseNotes;
    property Credits: TCaption read FInfo.Credits write FInfo.Credits;
    property LicenseText: TCaption read FInfo.LicenseText write FInfo.LicenseText;
  end;

  { TTyAboutDialog publishes TTyCustomAboutDialog's properties; everything lives in TTyCustomAboutDialog. }
  TTyAboutDialog = class(TTyCustomAboutDialog)
  published
    property Title;
    property AppName;
    property Version;
    property Description;
    property Copyright;
    property License;
    property Homepage;
    property OnShow;
    property OnClose;
    property OnCanClose;
    property AppIcon;
    property Build;
    property Developer;
    property SupportURL;
    property IssueURL;
    property ReleaseNotes;
    property Credits;
    property LicenseText;
  end;

implementation

uses
  Math, LCLIntf, LCLType, StdCtrls,
  tyControls.ColorMath, tyControls.StrConsts, tyControls.Types;

const
  AboutWebsite = 0;
  AboutSupport = 1;
  AboutIssues = 2;
  OverviewStyle = 'background: var(--surface); border-width: 0; padding: 0;';
  IdentityStyle = 'background: var(--surface-chrome); border-width: 0; padding: 0;';
  AppNameStyle = 'font-size: var(--about-title-size); font-weight: var(--font-weight-bold);';
  VersionStyle = 'font-weight: var(--font-weight-bold);';
  MetadataStyle = 'font-size: var(--font-size-sm);';

function LegacyInfo(const AAppName, AVersion, ADescription, ACopyright,
  ALicense, AHomepage: string): TTyAboutInfo;
begin
  Result := Default(TTyAboutInfo);
  Result.AppName := AAppName;
  Result.Version := AVersion;
  Result.Description := ADescription;
  Result.Copyright := ACopyright;
  Result.License := ALicense;
  Result.Homepage := AHomepage;
end;

procedure SetLabelText(ALabel: TTyLabel; const AText: string);
begin
  { Label captions parse accelerator markers. Application metadata is literal text. }
  ALabel.Caption := StringReplace(Trim(AText), '&', '&&', [rfReplaceAll]);
  ALabel.Visible := ALabel.Caption <> '';
end;

function LabelHeight(ALabel: TTyLabel; AWidth: Integer): Integer;
var idealW: Integer;
begin
  Result := 0;
  if not ALabel.Visible then Exit;
  ALabel.Width := AWidth;
  idealW := 0;
  ALabel.InvalidatePreferredSize;
  ALabel.GetPreferredSize(idealW, Result, True);
end;

procedure SetLinkURL(AButton: TTyButton; const AURL: string);
begin
  AButton.Hint := Trim(AURL);
  AButton.Visible := AButton.Hint <> '';
end;

{ TTyAboutForm }

constructor TTyAboutForm.CreateNew(AOwner: TComponent; Num: Integer);
var closeButton: TTyButton;
begin
  inherited CreateNew(AOwner, Num);
  Caption := rsDlgAboutTitle;

  FOverview := TTyScrollBox.Create(Self);
  FOverview.Parent := Self;
  FViewport := TTyScrollContent.Create(Self);
  FViewport.Parent := FOverview;
  { One child establishes the scroll range even when some of its labels are hidden. }
  FBody := TTyPanel.Create(Self);
  FBody.Parent := FViewport;

  FIdentity := TTyPanel.Create(Self);
  FIdentity.Parent := FBody;

  FIcon := TTyImage.Create(Self);
  FIcon.Parent := FIdentity;
  FIcon.Stretch := True;
  FIcon.Proportional := True;
  FIcon.Center := True;
  FIcon.Transparent := True;
  FIcon.Visible := False;

  FNameLabel := NewLabel(FIdentity, AppNameStyle);
  FVersionLabel := NewLabel(FIdentity, VersionStyle);
  FDeveloperLabel := NewLabel(FIdentity, MetadataStyle);
  FDescriptionLabel := NewLabel(FBody, '');
  FCopyrightLabel := NewLabel(FBody, MetadataStyle);
  FLicenseLabel := NewLabel(FBody, MetadataStyle);

  FLinks[AboutWebsite] := NewLink(rsDlgAboutWebsite);
  FLinks[AboutSupport] := NewLink(rsDlgAboutSupport);
  FLinks[AboutIssues] := NewLink(rsDlgAboutReportIssue);

  FDetailsTabs := TTyTabSet.Create(Self);
  FDetailsTabs.Visible := False;
  FDetailsTabs.Parent := Self;
  FDetailsTabs.MultiLine := True;
  FDetailsTabs.OnChange := @SelectSection;

  FDetailsText := TTyMemo.Create(Self);
  FDetailsText.Visible := False;
  FDetailsText.Parent := Self;
  FDetailsText.ReadOnly := True;
  FDetailsText.WantReturns := False;
  FDetailsText.WordWrap := True;
  FDetailsText.ScrollBars := ssAutoVertical;

  closeButton := AddButton(rsMsgBtnClose, mrCancel, True, True);
  closeButton.StyleClass := 'primary';
  FDetailsButton := AddButton(rsDlgAboutDetails, mrNone);
  FDetailsButton.StyleClass := 'ghost';
  FDetailsButton.OnClick := @ToggleDetails;
  FDetailsButton.Visible := False;
  ActiveControl := closeButton;

  TextChanged;
end;

destructor TTyAboutForm.Destroy;
begin
  FWatchingTheme := False;
  FLayoutBusy := True;
  if FFitPending then Application.RemoveAsyncCalls(Self);
  if FLayoutController <> nil then FLayoutController.RemoveChangeListener(@ThemeChanged);
  inherited Destroy;
end;

function TTyAboutForm.NewLabel(AParent: TWinControl; const AStyle: string): TTyLabel;
begin
  Result := TTyLabel.Create(Self);
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.StyleOverride := AStyle;
  Result.Visible := False;
  Result.Parent := AParent;
end;

function TTyAboutForm.NewLink(const ACaption: string): TTyButton;
begin
  Result := TTyButton.Create(Self);
  Result.Visible := False;
  Result.Parent := FBody;
  Result.StyleClass := 'about-link';
  Result.Caption := ACaption;
  Result.Cursor := crHandPoint;
  Result.ShowHint := True;
  Result.OnEnter := @FocusLink;
  Result.OnClick := @OpenLink;
end;

procedure TTyAboutForm.OpenLink(Sender: TObject);
begin
  OpenURL(TTyButton(Sender).Hint);
end;

procedure TTyAboutForm.FocusLink(Sender: TObject);
begin
  FOverview.ScrollInView(TTyButton(Sender));
end;

procedure TTyAboutForm.AddSection(const AHeading, AText: string);
var index: Integer;
begin
  if Trim(AText) = '' then Exit;
  index := Length(FSections);
  SetLength(FSections, index + 1);
  FSections[index] := AText;
  { The tab strip moves the associated object along with the caption when reordered. }
  FDetailsTabs.Tabs.AddObject(AHeading, TObject(PtrInt(index + 1)));
end;

procedure TTyAboutForm.SelectSection(Sender: TObject);
var index, section: Integer;
begin
  index := FDetailsTabs.TabIndex;
  section := -1;
  if (index >= 0) and (index < FDetailsTabs.Tabs.Count) then
    section := PtrInt(FDetailsTabs.Tabs.Objects[index]) - 1;
  if (section >= 0) and (section < Length(FSections)) then
    FDetailsText.Text := FSections[section]
  else
    FDetailsText.Text := '';
end;

procedure TTyAboutForm.ToggleDetails(Sender: TObject);
begin
  ShowSectionView(not FShowingDetails);
  FitContent;
  if FShowingDetails and Showing and FDetailsTabs.CanFocus then
    FDetailsTabs.SetFocus;
end;

procedure TTyAboutForm.ShowSectionView(AShowDetails: Boolean);
begin
  FShowingDetails := AShowDetails;
  FOverview.Visible := not AShowDetails;
  FDetailsTabs.Visible := AShowDetails;
  FDetailsText.Visible := AShowDetails;
  if AShowDetails then
    FDetailsButton.Caption := rsDlgAboutOverview
  else
    FDetailsButton.Caption := rsDlgAboutDetails;
end;

procedure TTyAboutForm.WatchTheme;
var c: TTyCustomStyleController;
begin
  FWatchingTheme := True;
  c := Controller;
  if c = nil then c := TyDefaultController;
  if c = FLayoutController then Exit;
  if FLayoutController <> nil then
  begin
    FLayoutController.RemoveChangeListener(@ThemeChanged);
    FLayoutController.RemoveFreeNotification(Self);
  end;
  FLayoutController := c;
  c.FreeNotification(Self);
  c.AddChangeListener(@ThemeChanged);
end;

procedure TTyAboutForm.ControllerChanged;
begin
  inherited ControllerChanged;
  if not FWatchingTheme then Exit;
  if Controller = nil then
  begin
    Controller := TyDefaultController;
    Exit;
  end;
  WatchTheme;
  ApplyControllerToChildren(Self, Controller);
  FitContent;
end;

procedure TTyAboutForm.Notification(AComponent: TComponent; Operation: TOperation);
begin
  if (Operation = opRemove) and (AComponent = FLayoutController) then
    FLayoutController := nil;
  inherited Notification(AComponent, Operation);
end;

procedure TTyAboutForm.ThemeChanged(Sender: TObject);
begin
  if Controller = FLayoutController then ApplyChromeTheme(FLayoutController);
  FitContent;
end;

procedure TTyAboutForm.UpdateOverviewStyle;
var
  windowFill: TTyFill;
  overviewCSS, identityCSS, flatCSS: string;
begin
  overviewCSS := OverviewStyle;
  identityCSS := IdentityStyle;
  flatCSS := '';
  windowFill := CurrentStyle.Background;
  if (Length(FSections) = 0) and (windowFill.Kind = tfkSolid) and
    (TyAlphaOf(windowFill.Color) = 255) then
  begin
    { The controls clip and scroll independently but form one surface in the compact view. }
    flatCSS := 'background: ' + TyColorToHex(windowFill.Color, False) +
      '; border-width: 0; border-radius: 0; padding: 0;';
    overviewCSS := flatCSS;
    identityCSS := flatCSS;
  end;
  FOverview.StyleOverride := overviewCSS;
  FViewport.StyleOverride := flatCSS;
  FBody.StyleOverride := overviewCSS;
  FIdentity.StyleOverride := identityCSS;
  ButtonBar.StyleOverride := flatCSS;
end;

function TTyAboutForm.LayoutMetric(const AName: string; AFallback: Integer): Integer;
begin
  if Controller <> nil then Result := Px(Controller.Metric(AName, AFallback))
  else Result := Px(TyDefaultController.Metric(AName, AFallback));
end;

function TTyAboutForm.OverviewGutter: Integer;
begin
  { Reserve the gutter before measuring labels. Laying them out twice with different
    widths in Resize makes LCL retry alignment until it reports a ChangeBounds loop. }
  Result := Max(1, LayoutMetric('--scrollbar-size', TyScrollbarSize));
end;

function TTyAboutForm.PositionOverview(AWidth: Integer): Integer;
var
  gap, tightGap, inset, iconSize, nameLeft, nameWidth, cardHeight: Integer;
  nameH, versionH, developerH, textH, textY: Integer;
  bodyWidth, x, y, rowHeight, linkWidth, linkHeight, labelH: Integer;
  link: TTyButton;

  procedure PlaceBodyLabel(ALabel: TTyLabel; AGap: Integer);
  begin
    if not ALabel.Visible then Exit;
    labelH := LabelHeight(ALabel, bodyWidth);
    Inc(y, AGap);
    ALabel.SetBounds(gap, y, bodyWidth, labelH);
    Inc(y, ALabel.Height);
  end;

begin
  gap := LayoutMetric('--pad-card', 12);
  tightGap := LayoutMetric('--pad-control', 4);
  inset := LayoutMetric('--pad-container', 8) + tightGap;
  iconSize := 0;
  nameLeft := inset;
  if FIcon.Visible then
  begin
    iconSize := Min(LayoutMetric('--about-icon-size', 56), Max(1, AWidth div 4));
    Inc(nameLeft, iconSize + gap);
  end;
  nameWidth := Max(1, AWidth - nameLeft - inset);
  nameH := LabelHeight(FNameLabel, nameWidth);
  versionH := LabelHeight(FVersionLabel, nameWidth);
  developerH := LabelHeight(FDeveloperLabel, nameWidth);
  textH := nameH;
  if versionH > 0 then Inc(textH, tightGap + versionH);
  if developerH > 0 then Inc(textH, tightGap + developerH);
  cardHeight := Max(textH, iconSize) + 2 * inset;
  FIdentity.SetBounds(0, inset, AWidth, cardHeight);
  if FIcon.Visible then
    FIcon.SetBounds(inset, (cardHeight - iconSize) div 2, iconSize, iconSize);
  textY := (cardHeight - textH) div 2;
  FNameLabel.SetBounds(nameLeft, textY, nameWidth, nameH);
  Inc(textY, nameH);
  if versionH > 0 then
  begin
    Inc(textY, tightGap);
    FVersionLabel.SetBounds(nameLeft, textY, nameWidth, versionH);
    Inc(textY, versionH);
  end;
  if developerH > 0 then FDeveloperLabel.SetBounds(nameLeft, textY + tightGap, nameWidth, developerH);

  y := FIdentity.Top + FIdentity.Height;
  bodyWidth := Max(1, AWidth - 2 * gap);
  PlaceBodyLabel(FDescriptionLabel, gap);
  PlaceBodyLabel(FCopyrightLabel, tightGap);
  PlaceBodyLabel(FLicenseLabel, tightGap);

  { The links are sized as the dialog's own buttons are (TTyDialog.ButtonHeight): the
    density's control height, or what the tallest of them is comfortable at when that is
    more. A literal height left them squeezed under a roomier theme, at modern density and
    at 175 % (#319). }
  linkHeight := Px(TyDensityHeight(Controller, TyDlgEditH));
  for link in FLinks do
    if link.Visible then linkHeight := Max(linkHeight, link.ComfortableHeight);
  x := gap;
  rowHeight := 0;
  for link in FLinks do
  begin
    if not link.Visible then Continue;
    if rowHeight = 0 then Inc(y, gap);
    linkWidth := Min(bodyWidth, WidthToShow(link, 0));
    if (x > gap) and (x + linkWidth > AWidth - gap) then
    begin
      Inc(y, rowHeight + tightGap);
      x := gap;
      rowHeight := 0;
    end;
    link.SetBounds(x, y, linkWidth, linkHeight);
    Inc(x, link.Width + tightGap);
    rowHeight := Max(rowHeight, link.Height);
  end;
  Result := y + rowHeight;
end;

procedure TTyAboutForm.PositionContent;
var r: TRect;
    pad, contentW, y, tabWidth, tabHeight, gutter, bodyW, bodyH, bodyLeft: Integer;
begin
  r := ContentRect;
  pad := Px(TyDlgPad);
  contentW := Max(1, r.Right - r.Left - 2 * pad);
  if FShowingDetails then
  begin
    FDetailsTabs.Width := contentW;
    FDetailsTabs.InvalidatePreferredSize;
    tabHeight := 0;
    tabWidth := 0;
    FDetailsTabs.GetPreferredSize(tabWidth, tabHeight, True);
    y := TyStackRow(FDetailsTabs, r.Left + pad, r.Top + pad, contentW,
      Max(tabHeight, Px(FDetailsTabs.TabHeight)), LayoutMetric('--pad-control', 4));
    FDetailsText.SetBounds(r.Left + pad, y, contentW, Max(1, r.Bottom - y));
    Exit;
  end;

  FOverview.SetBounds(r.Left + pad, r.Top, contentW, Max(1, r.Bottom - r.Top));
  gutter := OverviewGutter;
  bodyW := Max(1, contentW - gutter);
  bodyH := PositionOverview(bodyW);
  if bodyH > FOverview.ClientHeight then bodyLeft := 0
  else bodyLeft := gutter div 2;
  FBody.SetBounds(bodyLeft, -FOverview.ScrollY, bodyW, bodyH);
  FOverview.UpdateScrollRange;
end;

procedure TTyAboutForm.FitContent;
var
  r, workArea: TRect;
  targetMonitor: TMonitor;
  desiredW, desiredH, maxHeight: Integer;
begin
  if FLayoutBusy or (FDetailsButton = nil) then Exit;
  FLayoutBusy := True;
  try
    UpdateOverviewStyle;
    if HandleAllocated and Visible then targetMonitor := Monitor
    else if Application.MainForm <> nil then targetMonitor := Application.MainForm.Monitor
    else targetMonitor := Screen.PrimaryMonitor;
    if targetMonitor <> nil then workArea := targetMonitor.WorkareaRect
    else workArea := Screen.WorkAreaRect;

    desiredW := LayoutMetric('--about-width', 408);
    if workArea.Right > workArea.Left then
      desiredW := Min(desiredW, Max(Px(120), workArea.Right - workArea.Left - Px(4 * TyDlgPad)));
    if FShowingDetails then desiredH := LayoutMetric('--about-details-height', 288)
    else desiredH := Min(PositionOverview(Max(1, desiredW - OverviewGutter)),
      LayoutMetric('--about-overview-height', 416));
    r := ContentRect;
    if workArea.Bottom > workArea.Top then
    begin
      maxHeight := workArea.Bottom - workArea.Top - (ClientHeight - (r.Bottom - r.Top)) -
        Px(2 * TyDlgPad);
      desiredH := Min(desiredH, Max(Px(48), maxHeight));
    end;
    AutoSizeToContent(desiredW, desiredH);
    PositionContent;
    { Switching to details can increase the size after the window was positioned. }
    if Visible and (workArea.Bottom > workArea.Top) then
      Top := EnsureRange(Top, workArea.Top, Max(workArea.Top, workArea.Bottom - Height));
  finally
    FLayoutBusy := False;
  end;
end;

procedure TTyAboutForm.LayoutContent;
begin
  inherited LayoutContent;
  if FLayoutBusy or (FDetailsButton = nil) then Exit;
  FLayoutBusy := True;
  try
    PositionContent;
  finally
    FLayoutBusy := False;
  end;
end;

procedure TTyAboutForm.DoAutoAdjustLayout(const AMode: TLayoutAdjustmentPolicy;
  const AXProportion, AYProportion: Double);
var wasBusy: Boolean;
begin
  wasBusy := FLayoutBusy;
  FLayoutBusy := True;
  try
    inherited DoAutoAdjustLayout(AMode, AXProportion, AYProportion);
  finally
    FLayoutBusy := wasBusy;
  end;
  { The widgetset may still be positioning the window on its new monitor. }
  if (AMode = lapAutoAdjustForDPI) and Showing and not FFitPending then
  begin
    FFitPending := True;
    Application.QueueAsyncCall(@RefitAfterScaling, 0);
  end;
end;

procedure TTyAboutForm.RefitAfterScaling(Data: PtrInt);
begin
  FFitPending := False;
  if Showing then FitContent;
end;

procedure TTyAboutForm.DoShow;
begin
  ApplyOwnerController;
  { A stand-alone modal can still follow the global theme. Assign it to the form
    so the widgetset background and window chrome use it as well as the controls. }
  if Controller = nil then Controller := TyDefaultController;
  WatchTheme;
  FitContent;
  inherited DoShow;
end;

procedure TTyAboutForm.KeyDown(var Key: Word; Shift: TShiftState);
var y: Integer;
begin
  if not FShowingDetails and (Shift = []) and (Key in [VK_PRIOR, VK_NEXT, VK_HOME, VK_END]) and
    (FOverview.ContentHeight > FOverview.ClientHeight) then
  begin
    y := FOverview.ScrollY;
    case Key of
      VK_PRIOR: Dec(y, FOverview.ClientHeight);
      VK_NEXT: Inc(y, FOverview.ClientHeight);
      VK_HOME: y := 0;
      VK_END: y := FOverview.ContentHeight;
    end;
    FOverview.ScrollTo(0, y);
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TTyAboutForm.TextChanged;
begin
  inherited TextChanged;
  if (FNameLabel <> nil) and (FAppName = '') and not FLayoutBusy then
  begin
    SetLabelText(FNameLabel, Caption);
    FitContent;
  end;
end;

procedure TTyAboutForm.SetInfo(const AAppName, AVersion, ADescription, ACopyright,
  ALicense, AHomepage: string);
begin
  SetInfo(LegacyInfo(AAppName, AVersion, ADescription, ACopyright, ALicense, AHomepage));
end;

procedure TTyAboutForm.SetInfo(const AInfo: TTyAboutInfo);
var versionText: string;
begin
  FAppName := Trim(AInfo.AppName);
  if FAppName <> '' then SetLabelText(FNameLabel, FAppName)
  else SetLabelText(FNameLabel, Caption);
  versionText := Trim(AInfo.Version);
  if Trim(AInfo.Build) <> '' then
  begin
    if versionText = '' then versionText := Format(rsDlgAboutBuild, [Trim(AInfo.Build)])
    else versionText := versionText + '  /  ' + Format(rsDlgAboutBuild, [Trim(AInfo.Build)]);
  end;
  SetLabelText(FVersionLabel, versionText);
  SetLabelText(FDeveloperLabel, AInfo.Developer);
  SetLabelText(FDescriptionLabel, AInfo.Description);
  SetLabelText(FCopyrightLabel, AInfo.Copyright);
  SetLabelText(FLicenseLabel, AInfo.License);
  SetLinkURL(FLinks[AboutWebsite], AInfo.Homepage);
  SetLinkURL(FLinks[AboutSupport], AInfo.SupportURL);
  SetLinkURL(FLinks[AboutIssues], AInfo.IssueURL);
  FIcon.Picture.Assign(AInfo.AppIcon);
  FIcon.Visible := (FIcon.Picture.Graphic <> nil) and not FIcon.Picture.Graphic.Empty;

  SetLength(FSections, 0);
  FDetailsTabs.Tabs.BeginUpdate;
  try
    FDetailsTabs.Tabs.Clear;
    AddSection(rsDlgAboutReleaseNotes, AInfo.ReleaseNotes);
    AddSection(rsDlgAboutCredits, AInfo.Credits);
    AddSection(rsDlgAboutLicense, AInfo.LicenseText);
  finally
    FDetailsTabs.Tabs.EndUpdate;
  end;
  if FDetailsTabs.Tabs.Count > 0 then FDetailsTabs.TabIndex := 0;
  SelectSection(Self);
  FDetailsButton.Visible := Length(FSections) > 0;
  ShowSectionView(False);
  FOverview.ScrollTo(0, 0);
  FitContent;
end;

function TTyAboutForm.RowCount: Integer;
var lines: TStringList;
    line: string;
begin
  Result := Ord(FCopyrightLabel.Visible) + Ord(FLicenseLabel.Visible) +
    Ord(FLinks[AboutWebsite].Visible);
  if not FDescriptionLabel.Visible then Exit;
  lines := TStringList.Create;
  try
    lines.Text := FDescriptionLabel.Caption;
    for line in lines do
      if Trim(line) <> '' then Inc(Result);
  finally
    lines.Free;
  end;
end;

{ Free functions }

function TyBuildAboutDialog(const ATitle, AAppName, AVersion, ADescription,
  ACopyright, ALicense, AHomepage: string): TTyAboutForm;
begin
  Result := TyBuildAboutDialog(ATitle,
    LegacyInfo(AAppName, AVersion, ADescription, ACopyright, ALicense, AHomepage));
end;

function TyBuildAboutDialog(const ATitle: string; const AInfo: TTyAboutInfo): TTyAboutForm;
begin
  Result := TTyAboutForm.CreateNew(Application);
  try
    if ATitle <> '' then Result.Caption := ATitle;
    Result.SetInfo(AInfo);
  except
    Result.Free;
    raise;
  end;
end;

procedure TyShowAbout(const ATitle, AAppName, AVersion, ADescription,
  ACopyright, ALicense, AHomepage: string);
begin
  TyShowAbout(ATitle,
    LegacyInfo(AAppName, AVersion, ADescription, ACopyright, ALicense, AHomepage));
end;

procedure TyShowAbout(const ATitle: string; const AInfo: TTyAboutInfo);
var d: TTyAboutForm;
begin
  d := TyBuildAboutDialog(ATitle, AInfo);
  try
    d.ShowModal;
  finally
    d.Free;
  end;
end;

{ TTyCustomAboutDialog }

constructor TTyCustomAboutDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FAppIcon := TPicture.Create;
end;

destructor TTyCustomAboutDialog.Destroy;
begin
  FAppIcon.Free;
  inherited Destroy;
end;

function TTyCustomAboutDialog.HasAppIcon: Boolean;
begin
  Result := (FAppIcon.Graphic <> nil) and not FAppIcon.Graphic.Empty;
end;

procedure TTyCustomAboutDialog.SetAppIcon(AValue: TPicture);
begin
  FAppIcon.Assign(AValue);
end;

procedure TTyCustomAboutDialog.Execute;
var d: TTyAboutForm;
    info: TTyAboutInfo;
begin
  info := FInfo;
  info.AppIcon := FAppIcon.Graphic;
  d := TyBuildAboutDialog(FTitle, info);
  try
    TyForwardDialogEvents(Self, d, FOnShow, FOnClose, FOnCanClose);
    d.ShowModal;
  finally
    d.Free;
  end;
end;

end.
