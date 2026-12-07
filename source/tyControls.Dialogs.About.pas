unit tyControls.Dialogs.About;
{$mode objfpc}{$H+}
interface
uses
  Classes, SysUtils, Graphics, Controls, Forms, Types,
  tyControls.Types, tyControls.Painter, tyControls.Base,
  tyControls.Controller, tyControls.Dialogs, tyControls.Button, tyControls.Image,
  tyControls.Memo, tyControls.Panel, tyControls.ScrollBox, tyControls.ScrollContent,
  tyControls.TyLabel;

type
  { #332: the icons of the About dialog's rows -- five Lucide icons. aiNone draws nothing. }
  TTyAboutIcon = (aiNone, aiGlobe, aiHelp, aiBug, aiExternal, aiChevron);

  { #332: one row of the About dialog -- a leading icon, the label, a muted value at the end
    (shortened in the middle when it does not fit) and a trailing mark. It takes the focus by
    Tab; Enter and Space click it as they click a button, and so does a click inside it. Right
    to left mirrors the whole row. }
  TTyAboutRow = class(TTyCustomControl)
  private
    FValue, FURL, FShownValue: string;
    FIcon, FTrailing: TTyAboutIcon;
    FKeyPress: Word;
    FDividerAbove: Boolean;
    procedure SetValue(const AValue: string);
    procedure SetIcon(AValue: TTyAboutIcon);
    procedure SetTrailing(AValue: TTyAboutIcon);
    procedure SetURL(const AValue: string);
    procedure SetDividerAbove(AValue: Boolean);
  protected
    function GetStyleTypeKey: string; override;
    { A line of the font, or the icon if taller, with --pad-container above and below -- at
      most half a line, so that a roomy density does not make a list of tall bars. }
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
    procedure Paint; override;
    procedure TextChanged; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyUp(var Key: Word; Shift: TShiftState); override;
    procedure DoExit; override;
    { The value as the last paint drew it: shortened in the middle when it did not fit. }
    property ShownValue: string read FShownValue;
  public
    constructor Create(AOwner: TComponent); override;
    property Caption;
    { Drawn muted at the end of the row -- an address, a licence's name. Empty draws nothing. }
    property Value: string read FValue write SetValue;
    { At the reading start; aiNone leaves no room for one. }
    property Icon: TTyAboutIcon read FIcon write SetIcon default aiNone;
    { At the reading end: aiExternal for a link, aiChevron for a page further on. }
    property Trailing: TTyAboutIcon read FTrailing write SetTrailing default aiNone;
    { The whole address, shown as the row's hint. }
    property URL: string read FURL write SetURL;
    { A hairline in --border across the top: a row under another in a group. }
    property DividerAbove: Boolean read FDividerAbove write SetDividerAbove default False;
    property OnClick;
  end;

  { All fields are optional. A supplied graphic is copied when the form is built. }
  TTyAboutInfo = record
    AppName, Version, Build, Developer, Description, Copyright, License: string;
    Homepage, SupportURL, IssueURL, ReleaseNotes, Credits, LicenseText: string;
    AppIcon: TGraphic;
  end;

  { #332: how a link row opens its address -- LCLIntf.OpenURL unless a test puts its own in. }
  TTyAboutOpenURLFunc = function(const AURL: string): Boolean;

  { #332: one centred page on the window's own background -- the icon, the name, the
    developer, a version pill, the description, a group of link rows, a group of rows for the
    long texts and a footer. A field that is not given leaves no trace; the window is as tall as
    the page, and only a page too tall for the screen scrolls, inside the button bar.

    #337, as option A drew it: the window is --surface under its own title bar (the library's
    other dialogs stay on the window's grey), a --border hairline runs over the button bar, and
    Back is a link in the accent. }
  TTyAboutForm = class(TTyDialog)
  private
    FInfo: TTyAboutInfo;             // as last given, without the icon; RowCount reads it
    FPage: TTyScrollBox;
    FViewport: TTyScrollContent;
    FBody: TTyPanel;
    FIcon: TTyImage;
    FNameLabel, FDeveloperLabel, FVersionLabel, FDescriptionLabel, FFooterLabel: TTyLabel;
    FLinkGroup, FTextGroup: TTyPanel;
    FRows: array[0..5] of TTyAboutRow;
    { The page a long-text row opens, in place of the main page: a way back and the page's
      name over a hairline, the text under it. }
    FShowing: Integer;               // -1 the main page; 0, 1, 2 release notes, credits, license
    FPageRow: TTyAboutRow;           // the row that opened it, to have the focus back
    FBackButton: TTyButton;
    FPageTitle: TTyLabel;
    FPageRule: TTyPanel;
    FPageText: TTyMemo;
    FBarRule: TTyPanel;              // #337: the hairline over the button bar
    FLayoutController: TTyCustomStyleController;
    FWatchingTheme, FLayoutBusy, FFitPending: Boolean;
    function NewLabel(const AStyle: string): TTyLabel;
    function NewGroup: TTyPanel;
    function NewRow(AGroup: TTyPanel; const ACaption: string;
      AIcon, ATrailing: TTyAboutIcon): TTyAboutRow;
    procedure OpenLink(Sender: TObject);
    procedure OpenPage(Sender: TObject);
    procedure BackClicked(Sender: TObject);
    procedure ShowPage(AIndex: Integer);
    procedure PositionSubPage;
    procedure RowEntered(Sender: TObject);
    procedure WatchTheme;
    procedure ThemeChanged(Sender: TObject);
    procedure UpdatePageStyle;
    function LayoutMetric(const AName: string; AFallback: Integer): Integer;
    function PageGutter: Integer;
    function PlaceGroup(AGroup: TTyPanel; AFirst, ALast, AWidth, ATop: Integer): Integer;
    function PositionPage(AWidth: Integer): Integer;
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
    { #332: -1 on the main page; 0, 1 or 2 on the page of the release notes, the credits or
      the license. }
    function ShowingPage: Integer;
  end;

{ Construct and configure. The caller shows and frees the form. An empty title uses
  the translated default caption. }
function TyBuildAboutDialog(const ATitle, AAppName, AVersion, ADescription,
  ACopyright, ALicense, AHomepage: string): TTyAboutForm; overload;
function TyBuildAboutDialog(const ATitle: string; const AInfo: TTyAboutInfo): TTyAboutForm; overload;
procedure TyShowAbout(const ATitle, AAppName, AVersion, ADescription,
  ACopyright, ALicense, AHomepage: string); overload;
procedure TyShowAbout(const ATitle: string; const AInfo: TTyAboutInfo); overload;

var
  { #332: what a link row opens its address with. }
  TyAboutOpenURL: TTyAboutOpenURLFunc;

{ #378: the address a link row hands TyAboutOpenURL. A link given without a scheme --
  "www.example.com" -- opens as https://, and an e-mail address (an @ and no /) as mailto:; a
  link with a scheme -- https:, mailto:, file:, tel: ... -- goes as it was given. A host and its
  port ("example.com:8080", "localhost:8080") is not a scheme. }
function TyAboutLinkTarget(const ALink: string): string;

{ #332: draws AIcon in AColor, filled, in the square centred in ARect -- in the painter's
  coordinates, the control's pixels, like every other painter call. A painter armed right to
  left turns the chevron to point left. }
procedure TyDrawAboutIcon(APainter: TTyPainter; AIcon: TTyAboutIcon; const ARect: TRect;
  AColor: TTyColor);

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
  Math, StrUtils, LCLIntf, LCLType, LazUTF8, StdCtrls, BGRABitmapTypes, BGRACanvas2D,
  tyControls.ColorMath, tyControls.Css.Values, tyControls.StrConsts;

type
  { The text of a page scrolls by its protected view (KeyDown, #337). }
  TTyAboutTextAccess = class(TTyMemo);

const
  RowWebsite = 0;
  RowSupport = 1;
  RowIssues = 2;
  RowReleaseNotes = 3;
  RowCredits = 4;
  RowLicense = 5;
  { The page where the window's background is not one solid colour (an image skin). }
  PageStyle = 'background: var(--surface); border-width: 0; border-radius: 0; padding: 0;';
  GroupStyle = 'background: var(--surface); border: 1px solid var(--border); ' +
    'border-radius: var(--radius); padding: 0;';
  AppNameStyle = 'font-size: var(--about-title-size); font-weight: var(--font-weight-bold);';
  DeveloperStyle = 'color: var(--muted);';
  FooterStyle = 'font-size: var(--font-size-sm); color: var(--muted);';
  RuleStyle = 'background: var(--border); border-width: 0; border-radius: 0; padding: 0;';
  MidDot = ' '#$C2#$B7' ';
  Ellipsis = #$E2#$80#$A6;
  BackMark = #$E2#$80#$B9;          // a single left-pointing angle quotation mark
  BackMarkRTL = #$E2#$80#$BA;       // ... and the right-pointing one, the way back right to left
  { A page of a long text is never shorter than this, for a few lines of it (96-PPI px). }
  PageMinHeight = 240;

function TyDefaultAboutOpenURL(const AURL: string): Boolean;
begin
  Result := OpenURL(AURL);
end;

function TyAboutLinkTarget(const ALink: string): string;
var
  colon: Integer;
  scheme: string;
begin
  Result := Trim(ALink);
  if Result = '' then Exit;
  { A scheme: a letter, then letters, digits, "+", "-" or ".", up to a colon (RFC 3986). }
  colon := 0;
  if Result[1] in ['A'..'Z', 'a'..'z'] then
  begin
    colon := 2;
    while (colon <= Length(Result)) and
      (Result[colon] in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.']) do
      Inc(colon);
    if (colon > Length(Result)) or (Result[colon] <> ':') then colon := 0;
  end;
  { ...but a host with a port after its colon is not one: example.com:8080, localhost:8080. }
  if (colon > 0) and (colon < Length(Result)) and (Result[colon + 1] in ['0'..'9']) then
  begin
    scheme := Copy(Result, 1, colon - 1);
    if (Pos('.', scheme) > 0) or SameText(scheme, 'localhost') then colon := 0;
  end;
  if colon > 0 then Exit;
  if Copy(Result, 1, 2) = '//' then
    Result := 'https:' + Result
  else if (Pos('@', Result) > 0) and (Pos('/', Result) = 0) then
    Result := 'mailto:' + Result
  else
    Result := 'https://' + Result;
end;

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

{ An address as a row shows it: without http:// or https://. }
function WithoutScheme(const AURL: string): string;
begin
  Result := AURL;
  if AnsiStartsText('https://', Result) then Delete(Result, 1, 8)
  else if AnsiStartsText('http://', Result) then Delete(Result, 1, 7);
end;

procedure SetLinkRow(ARow: TTyAboutRow; const AURL: string);
begin
  ARow.URL := Trim(AURL);
  ARow.Value := WithoutScheme(ARow.URL);
  ARow.Visible := ARow.URL <> '';
end;

{ "Version 3.0.5 - Build 2026.12.05" (a middle dot between), "Build 42", "Version 3.0.5" or nothing. A version that
  already begins with the word -- the translated one or the English -- is not given it twice. }
function VersionText(const AVersion, ABuild: string): string;
var
  v, b, prefix: string;
  p: Integer;
begin
  v := Trim(AVersion);
  b := Trim(ABuild);
  if v <> '' then
  begin
    p := Pos('%s', rsDlgAboutVersion);
    prefix := '';
    if p > 0 then prefix := Trim(Copy(rsDlgAboutVersion, 1, p - 1));
    if not (((prefix <> '') and AnsiStartsText(prefix, v)) or AnsiStartsText('Version', v)) then
      v := Format(rsDlgAboutVersion, [v]);
  end;
  if b <> '' then b := Format(rsDlgAboutBuild, [b]);
  if (v <> '') and (b <> '') then Result := v + MidDot + b
  else Result := v + b;
end;

{ #332: the five icons the rows draw, copied from the bundled Lucide font
  (assets/lucide/lucide.ttf, lucide-static@1.30.0; ISC licence, external-link and chevron-right
  MIT as Feather-derived -- see assets/lucide/LICENSE and THIRD-PARTY-NOTICES.md)
  as outlines, so that this unit does not use the bundled Lucide unit and an application
  with an About box does not carry the whole font. SVG path syntax on Lucide's 24 x 24 grid,
  y down; the glyphs' contours, filled with the non-zero rule. }
const
  TyAboutIconPath: array[aiGlobe..aiChevron] of string = (
    { globe }
    'M11.47 1.02Q8.3 1.19 5.76 2.89Q4.03 4.04 2.84 5.74Q1.66 7.43 1.18 9.44Q0.89 10.67 0.89 1' +
      '2.01Q0.89 13.07 1.06 14.02Q1.22 14.96 1.61 15.95Q2.42 18.08 4.08 19.75Q5.74 21.42 7.87 2' +
      '2.26Q8.88 22.64 9.83 22.82Q10.78 23 11.88 23Q13.18 23 14.34 22.74Q15.5 22.48 16.66 21.92' +
      'Q18.82 20.87 20.36 19.01Q21.91 17.15 22.51 14.83Q23.11 12.52 22.72 10.16Q22.32 7.81 20.9' +
      '8 5.84Q19.58 3.8 17.46 2.54Q15.34 1.28 12.89 1.07Q12.05 1 11.47 1.02ZM9.5 3.4Q7.63 6.18 ' +
      '7.1 9.44Q7.03 9.73 6.98 10.2Q6.94 10.67 6.94 10.79L6.94 10.84Q6.94 10.96 6.88 10.98Q6.82' +
      ' 11 6.5 11.03L2.93 11.03L2.95 10.86Q3.1 9.76 3.54 8.65Q3.98 7.55 4.66 6.66Q6.38 4.33 9.1' +
      '9 3.42L9.53 3.32Q9.55 3.32 9.5 3.4ZM15.07 3.61Q16.85 4.26 18.24 5.65Q19.63 7.04 20.3 8.8' +
      '2Q20.69 9.85 20.81 10.86L20.83 11.03L17.26 11.03Q16.94 11 16.88 10.98Q16.82 10.96 16.82 ' +
      '10.84L16.82 10.79Q16.82 10.67 16.78 10.2Q16.73 9.73 16.66 9.42Q16.13 6.18 14.28 3.4L14.2' +
      '1 3.32L14.47 3.4Q14.71 3.47 15.07 3.61ZM12.12 3.85Q13.22 5.27 13.92 7.03Q14.62 8.8 14.78' +
      ' 10.5L14.83 11.03L8.9 11.03L8.98 10.52Q9.12 8.96 9.7 7.38Q10.27 5.8 11.21 4.45Q11.4 4.16' +
      ' 11.63 3.85Q11.86 3.54 11.88 3.55Q11.9 3.56 12.12 3.85ZM6.91 13.04Q6.94 13.09 6.94 13.22' +
      'Q6.94 13.36 6.98 13.82Q7.03 14.29 7.1 14.58Q7.63 17.84 9.48 20.63L9.55 20.7L9.29 20.63Q6' +
      '.43 19.76 4.66 17.36Q3.98 16.48 3.54 15.37Q3.1 14.27 2.95 13.16L2.93 13L6.58 13.02Q6.89 ' +
      '13.02 6.91 13.04ZM14.83 13.09Q14.81 13.19 14.78 13.5Q14.66 14.8 14.22 16.16Q13.78 17.53 ' +
      '13.1 18.71Q12.84 19.16 12.38 19.81Q11.93 20.46 11.88 20.46Q11.83 20.46 11.38 19.81Q10.92' +
      ' 19.16 10.66 18.71Q9.98 17.53 9.54 16.16Q9.1 14.8 8.98 13.5L8.9 13L14.83 13L14.83 13.09Z' +
      'M20.81 13.16Q20.52 15.44 19.12 17.35Q17.71 19.26 15.6 20.22Q15.19 20.39 14.7 20.56Q14.21' +
      ' 20.72 14.23 20.68L14.35 20.51Q15.07 19.4 15.66 18.01Q16.25 16.62 16.54 15.23Q16.66 14.7' +
      '5 16.74 14.11Q16.82 13.48 16.82 13.24L16.82 13.19Q16.82 13.07 16.88 13.04Q16.94 13.02 17' +
      '.26 13L20.83 13L20.81 13.16Z',
    { circle-help }
    'M11.35 1.04Q9.36 1.12 7.54 1.91Q5.71 2.7 4.27 4.08Q2.83 5.46 1.97 7.26Q1.13 8.99 0.94 10' +
      '.96Q0.89 11.29 0.89 12.01Q0.89 12.73 0.94 13.07Q1.13 15.04 1.97 16.76Q3.1 19.16 5.22 20.' +
      '77Q7.34 22.38 9.94 22.84Q10.85 23 11.88 23Q13.18 23 14.34 22.74Q15.5 22.48 16.66 21.92Q1' +
      '8.82 20.87 20.36 19.01Q21.91 17.15 22.51 14.82Q23.02 12.9 22.82 10.96Q22.63 9.01 21.79 7' +
      '.24Q20.78 5.17 19.02 3.66Q17.26 2.15 15.05 1.48Q13.32 0.95 11.35 1.04ZM13.01 3.08Q14.86 ' +
      '3.32 16.43 4.25Q18 5.17 19.1 6.66Q20.52 8.56 20.83 11.03Q20.86 11.32 20.86 12.01Q20.86 1' +
      '2.71 20.83 13Q20.59 14.99 19.6 16.64Q18.6 18.3 16.97 19.43Q16.15 20 15.17 20.39Q14.18 20' +
      '.77 13.13 20.92Q12.7 20.99 11.88 20.99Q11.06 20.99 10.63 20.92Q8.78 20.65 7.27 19.74Q5.7' +
      '6 18.83 4.66 17.36Q3.24 15.47 2.93 13Q2.9 12.71 2.9 12.01Q2.9 11.32 2.93 11.03Q3.17 9.11' +
      ' 4.08 7.51Q4.99 5.92 6.53 4.79Q7.46 4.09 8.6 3.64Q9.74 3.18 10.87 3.08L11.3 3.04Q11.47 3' +
      '.01 12.12 3.04Q12.77 3.06 13.01 3.08ZM11.21 6.06Q10.1 6.23 9.24 6.95Q8.38 7.67 8.04 8.7Q' +
      '7.92 9.04 8.05 9.37Q8.18 9.71 8.5 9.88Q8.69 10 8.93 10Q9.07 10 9.14 9.98Q9.22 9.97 9.34 ' +
      '9.92Q9.58 9.83 9.68 9.71Q9.79 9.59 9.96 9.25Q10.08 8.96 10.15 8.87Q10.22 8.77 10.39 8.6Q' +
      '10.99 8.03 11.81 8.03Q12.62 8.03 13.18 8.58Q13.54 8.92 13.7 9.4Q13.78 9.64 13.78 9.95Q13' +
      '.78 10.19 13.76 10.26Q13.75 10.33 13.66 10.5Q13.46 10.88 12.94 11.29Q12.41 11.7 11.66 11' +
      '.99Q11.35 12.13 11.22 12.22Q11.09 12.3 10.99 12.42Q10.8 12.68 10.8 13Q10.8 13.31 10.97 1' +
      '3.57Q11.14 13.81 11.42 13.93Q11.71 14.05 11.98 13.99Q12.24 13.93 12.82 13.67Q13.39 13.4 ' +
      '13.78 13.14Q14.98 12.35 15.46 11.36Q15.98 10.31 15.67 9.04Q15.34 7.69 14.24 6.85Q13.15 6' +
      '.01 11.76 6.01Q11.45 6.01 11.21 6.06ZM11.71 16.04Q11.4 16.09 11.16 16.33Q10.8 16.69 10.9' +
      ' 17.2Q10.99 17.7 11.45 17.92Q11.62 17.99 11.88 17.99Q12.31 17.99 12.6 17.7Q12.82 17.48 1' +
      '2.86 17.17Q12.96 16.67 12.6 16.31Q12.24 15.95 11.71 16.04Z',
    { bug }
    'M7.73 1.02Q7.22 1.09 7 1.56Q6.77 2.03 7.01 2.48Q7.06 2.6 7.75 3.3L8.42 4L8.33 4.19Q8.11 ' +
      '4.6 7.99 5.1Q7.92 5.39 7.9 5.92L7.87 6.44L7.7 6.52Q7.01 6.83 6.31 7.52L5.98 7.88L5.74 7.' +
      '79Q5.28 7.6 4.86 7.2Q4.44 6.8 4.2 6.32Q3.96 5.84 3.89 5.2Q3.86 4.79 3.8 4.64Q3.74 4.5 3.' +
      '61 4.34Q3.48 4.19 3.34 4.12Q3.14 4.02 2.88 4.02Q2.62 4.02 2.42 4.12Q2.28 4.19 2.15 4.34Q' +
      '2.02 4.5 1.94 4.64Q1.85 4.96 1.92 5.6Q1.99 6.25 2.21 6.78Q2.93 8.6 4.66 9.49L5.06 9.68L5' +
      '.04 9.78Q4.9 10.26 4.9 11.29L4.9 12.01L1.63 12.04L1.46 12.11Q1.32 12.18 1.19 12.3Q1.06 1' +
      '2.42 0.98 12.54Q0.77 13 0.98 13.45Q1.2 13.91 1.7 13.98Q1.87 14.03 3.38 14.03L4.87 14.03L' +
      '4.9 14.41Q4.92 15.13 5.14 15.85L5.23 16.21Q5.26 16.28 5.14 16.33Q4.9 16.4 4.52 16.61Q4.1' +
      '5 16.81 3.96 16.96Q3.7 17.15 3.35 17.48Q3 17.82 2.81 18.11Q2.38 18.73 2.12 19.51Q1.87 20' +
      '.29 1.9 20.99Q1.9 21.25 1.96 21.41Q2.02 21.56 2.18 21.72Q2.35 21.88 2.5 21.94Q2.64 22 2.' +
      '88 22Q3.12 22 3.26 21.94Q3.41 21.88 3.58 21.72Q3.74 21.56 3.8 21.4Q3.86 21.23 3.9 20.82Q' +
      '3.94 20.41 3.98 20.2Q4.13 19.72 4.43 19.28Q4.73 18.85 5.14 18.56Q5.3 18.44 5.59 18.31Q5.' +
      '88 18.18 6.05 18.13Q6.14 18.11 6.18 18.11Q6.22 18.11 6.26 18.18Q6.46 18.47 6.83 18.85Q7.' +
      '2 19.24 7.51 19.5Q8.28 20.1 9.25 20.5Q10.22 20.89 11.21 20.99Q12.96 21.16 14.64 20.44Q16' +
      '.32 19.72 17.4 18.32Q17.57 18.11 17.62 18.11Q17.66 18.11 17.87 18.18Q18.07 18.25 18.24 1' +
      '8.35Q18.77 18.61 19.15 19.06Q19.54 19.5 19.73 20.05Q19.8 20.32 19.9 21.04Q19.92 21.28 19' +
      '.98 21.42Q20.04 21.56 20.2 21.72Q20.35 21.88 20.5 21.94Q20.64 22 20.88 22Q21.12 22 21.26' +
      ' 21.94Q21.41 21.88 21.58 21.72Q21.74 21.56 21.8 21.41Q21.86 21.25 21.86 20.99Q21.89 20.2' +
      '9 21.64 19.51Q21.38 18.73 20.95 18.11Q20.76 17.82 20.41 17.48Q20.06 17.15 19.8 16.96Q19.' +
      '61 16.81 19.24 16.61Q18.86 16.4 18.62 16.33Q18.5 16.28 18.53 16.21L18.62 15.85Q18.84 15.' +
      '13 18.86 14.41L18.89 14.03L20.38 14.03Q21.89 14.03 22.06 13.98Q22.46 13.91 22.69 13.57Q2' +
      '2.92 13.24 22.85 12.83Q22.82 12.66 22.76 12.54Q22.7 12.42 22.57 12.3Q22.44 12.18 22.3 12' +
      '.11L22.13 12.04L18.86 12.01L18.86 11.29Q18.86 10.26 18.72 9.78L18.7 9.68L19.1 9.49Q19.82' +
      ' 9.11 20.4 8.53Q21.14 7.79 21.53 6.85Q21.77 6.25 21.85 5.6Q21.94 4.96 21.82 4.64Q21.74 4' +
      '.5 21.61 4.34Q21.48 4.19 21.34 4.12Q21.14 4.02 20.88 4.02Q20.62 4.02 20.42 4.12Q20.28 4.' +
      '19 20.15 4.34Q20.02 4.5 19.96 4.64Q19.9 4.79 19.87 5.2Q19.8 5.84 19.56 6.32Q19.32 6.8 18' +
      '.9 7.2Q18.48 7.6 18.02 7.79L17.78 7.88L17.45 7.52Q16.75 6.83 16.06 6.52L15.89 6.44L15.86' +
      ' 5.92Q15.84 5.39 15.77 5.1Q15.65 4.6 15.43 4.19L15.34 4L16.01 3.3Q16.7 2.6 16.75 2.48Q16' +
      '.94 2.12 16.82 1.72Q16.7 1.31 16.34 1.14Q16.13 1.02 15.85 1.02Q15.58 1.02 15.38 1.14Q15.' +
      '26 1.21 14.57 1.88L13.9 2.56L13.68 2.44Q13.25 2.22 12.67 2.1Q12.41 2.03 11.88 2.03Q11.35' +
      ' 2.03 11.11 2.1Q10.51 2.22 10.08 2.44L9.86 2.56L9.19 1.88Q8.5 1.21 8.36 1.14Q8.23 1.07 7' +
      '.94 1.02Q7.87 1.02 7.73 1.02ZM12.38 4.07Q12.77 4.16 13.12 4.44Q13.46 4.72 13.66 5.1Q13.8' +
      '2 5.41 13.85 5.8L13.87 6.01L9.89 6.01L9.91 5.8Q9.94 5.41 10.1 5.12Q10.42 4.52 11.02 4.21' +
      'Q11.62 3.9 12.38 4.07ZM14.66 8.12Q15.98 8.51 16.58 9.71Q16.8 10.16 16.85 10.68Q16.9 11.2' +
      ' 16.87 12.85Q16.87 14.15 16.85 14.5Q16.82 14.84 16.7 15.28Q16.39 16.57 15.41 17.54Q14.42' +
      ' 18.52 13.18 18.83L12.91 18.9Q12.89 18.9 12.89 18.32L12.86 11.32Q12.86 10.76 12.8 10.63Q' +
      '12.74 10.5 12.61 10.34Q12.48 10.19 12.34 10.12Q12.14 10.02 11.88 10.02Q11.62 10.02 11.42' +
      ' 10.12Q11.28 10.19 11.15 10.34Q11.02 10.5 10.96 10.63Q10.9 10.76 10.9 11.32L10.87 18.32Q' +
      '10.87 18.9 10.85 18.9L10.58 18.83Q9.34 18.52 8.35 17.54Q7.37 16.57 7.06 15.28Q6.94 14.84' +
      ' 6.91 14.5Q6.89 14.15 6.89 12.85Q6.86 11.17 6.91 10.67Q6.96 10.16 7.18 9.71Q7.44 9.18 7.' +
      '88 8.78Q8.33 8.39 8.86 8.2L8.9 8.2Q9.24 8.08 9.6 8.05Q9.96 8.03 11.78 8.03L14.38 8.03L14' +
      '.66 8.12Z',
    { external-link }
    'M14.62 2.05Q14.42 2.1 14.24 2.26Q14.06 2.41 13.98 2.57Q13.9 2.72 13.9 3.01Q13.9 3.3 13.9' +
      '7 3.43Q14.04 3.56 14.18 3.71Q14.33 3.85 14.45 3.92L14.59 4L18.46 4L13.75 8.72Q10.56 11.9' +
      '2 9.79 12.71Q9.02 13.5 8.98 13.6Q8.78 14 8.95 14.39Q9.12 14.77 9.5 14.94Q9.89 15.11 10.3' +
      ' 14.92Q10.39 14.87 11.18 14.1Q11.98 13.33 15.17 10.14L19.9 5.44L19.9 9.3L19.97 9.44Q20.0' +
      '4 9.56 20.18 9.71Q20.33 9.85 20.46 9.92Q20.59 10 20.88 10Q21.17 10 21.3 9.92Q21.43 9.85 ' +
      '21.58 9.71Q21.72 9.56 21.79 9.44L21.86 9.3L21.86 2.7L21.79 2.56Q21.72 2.44 21.59 2.3Q21.' +
      '46 2.17 21.34 2.1L21.19 2.03L17.93 2.03Q14.69 2.03 14.62 2.05ZM4.34 5.08Q3.48 5.22 2.84 ' +
      '5.82Q2.21 6.42 1.97 7.31Q1.92 7.45 1.92 8.32L1.9 13.52L1.92 18.71Q1.92 19.57 1.97 19.72Q' +
      '2.21 20.56 2.77 21.12Q3.34 21.68 4.18 21.92Q4.32 21.97 5.18 21.97L10.37 22L15.58 21.97Q1' +
      '6.44 21.97 16.58 21.92Q18.26 21.47 18.79 19.76Q18.84 19.62 18.84 19.16L18.86 12.83L18.82' +
      ' 12.66Q18.67 12.3 18.31 12.11Q18.19 12.06 18.12 12.05Q18.05 12.04 17.88 12.04Q17.62 12.0' +
      '4 17.47 12.1Q17.33 12.16 17.18 12.3Q17.04 12.44 16.97 12.59L16.9 12.76L16.87 19.24L16.8 ' +
      '19.4Q16.56 19.88 16.06 19.98Q15.89 20.03 10.38 20.03Q4.87 20.03 4.7 19.98Q4.2 19.88 3.96' +
      ' 19.4L3.89 19.24L3.89 7.79L3.96 7.62Q4.13 7.26 4.49 7.09L4.66 7.02L11.14 7L11.3 6.92Q11.' +
      '45 6.85 11.59 6.71Q11.74 6.56 11.81 6.41Q11.88 6.25 11.87 6Q11.86 5.75 11.78 5.59Q11.71 ' +
      '5.44 11.56 5.29Q11.4 5.15 11.26 5.09Q11.11 5.03 10.66 5.03L7.8 5.03Q4.54 5.03 4.34 5.08Z',
    { chevron-right }
    'M8.62 5.05Q8.18 5.2 7.97 5.58Q7.9 5.72 7.9 6.01Q7.9 6.3 7.97 6.44Q8.04 6.59 10.75 9.3L13' +
      '.46 12.01L10.75 14.72Q8.04 17.44 7.97 17.58Q7.9 17.72 7.9 17.99Q7.9 18.25 7.96 18.4Q8.02' +
      ' 18.54 8.18 18.71Q8.35 18.88 8.5 18.94Q8.64 19 8.9 19Q9.17 19 9.32 18.91Q9.48 18.83 12.5' +
      '9 15.72Q15.7 12.61 15.78 12.46Q15.86 12.3 15.86 12.01Q15.86 11.72 15.79 11.58Q15.72 11.4' +
      '4 12.6 8.32L10.13 5.87Q9.55 5.29 9.34 5.15Q9.17 5.03 9 5.03L8.93 5.03Q8.69 5.03 8.62 5.0' +
      '5Z'
  );

procedure TyDrawAboutIcon(APainter: TTyPainter; AIcon: TTyAboutIcon; const ARect: TRect;
  AColor: TTyColor);
var
  side: Integer;
  ctx: TBGRACanvas2D;
begin
  if (AIcon = aiNone) or (APainter = nil) then Exit;
  side := Min(ARect.Right - ARect.Left, ARect.Bottom - ARect.Top);
  if side <= 0 then Exit;
  { Canvas2D takes layout pixels: the painter has already scaled it to the device. }
  ctx := APainter.Bitmap.Canvas2D;
  ctx.save;
  try
    ctx.translate((ARect.Left + ARect.Right - side) / 2, (ARect.Top + ARect.Bottom - side) / 2);
    { The chevron points the way a page further on lies: the way the text reads. }
    if (AIcon = aiChevron) and APainter.RightToLeft then
    begin
      ctx.translate(side, 0);
      ctx.scale(-1, 1);
    end;
    ctx.scale(side / 24, side / 24);
    ctx.fillMode := fmWinding;
    ctx.fillStyle(TyColorToBGRA(AColor));
    ctx.beginPath;
    ctx.addPath(TyAboutIconPath[AIcon]);
    ctx.fill;
  finally
    ctx.restore;
  end;
end;

{ AText in at most AWidth: whole when it fits, else its start and its end with an ellipsis
  between -- an address keeps its host and its last part. Empty when not even the ellipsis
  fits. Counted in characters, never cutting one in two. }
function TyMiddleEllipsis(APainter: TTyPainter; const AText, AFontName: string;
  AFontSize, AWeight, AWidth: Integer): string;
const
  Dots = #$E2#$80#$A6;
var
  n, lo, hi, k: Integer;
  s: string;

  function Keep(ACount: Integer): string;
  var
    head: Integer;
  begin
    head := (ACount + 1) div 2;
    Result := UTF8Copy(AText, 1, head) + Dots + UTF8Copy(AText, n - (ACount - head) + 1, ACount - head);
  end;

  function Fits(const S: string): Boolean;
  var
    w: Integer;
  begin
    w := APainter.MeasureText(S, AFontName, AFontSize, AWeight).cx;
    Result := w <= AWidth;
  end;

begin
  Result := '';
  if (AText = '') or (AWidth <= 0) then Exit;
  if Fits(AText) then
    Exit(AText);
  n := UTF8Length(AText);
  lo := 0;
  hi := n - 1;
  while lo <= hi do
  begin
    k := (lo + hi) div 2;
    s := Keep(k);
    if Fits(s) then
    begin
      Result := s;
      lo := k + 1;
    end
    else
      hi := k - 1;
  end;
end;

{ TTyAboutRow }

constructor TTyAboutRow.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { #379: to assistive technology a row is a button -- it opens a link or a page; Lazarus 3.0
    has no role for a link. Its caption names it (TextChanged), and what it shows at its end
    -- an address, a license's name -- describes it (SetValue). }
  AccessibleRole := larButton;
  TabStop := True;
  StyleOverride := 'background: transparent; border-width: 0; padding: 0;';
end;

function TTyAboutRow.GetStyleTypeKey: string;
begin
  Result := 'TyPanel';
end;

procedure TTyAboutRow.SetValue(const AValue: string);
begin
  if FValue = AValue then Exit;
  FValue := AValue;
  AccessibleDescription := AValue;
  Invalidate;
end;

procedure TTyAboutRow.SetIcon(AValue: TTyAboutIcon);
begin
  if FIcon = AValue then Exit;
  FIcon := AValue;
  Invalidate;
end;

procedure TTyAboutRow.SetTrailing(AValue: TTyAboutIcon);
begin
  if FTrailing = AValue then Exit;
  FTrailing := AValue;
  Invalidate;
end;

procedure TTyAboutRow.SetURL(const AValue: string);
begin
  FURL := AValue;
  Hint := AValue;
  ShowHint := AValue <> '';
end;

procedure TTyAboutRow.SetDividerAbove(AValue: Boolean);
begin
  if FDividerAbove = AValue then Exit;
  FDividerAbove := AValue;
  Invalidate;
end;

procedure TTyAboutRow.CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
  WithThemeSpace: Boolean);
var
  S: TTyStyleSet;
  meas: TBitmap;
  ppi, lineH: Integer;
begin
  inherited CalculatePreferredSize(PreferredWidth, PreferredHeight, WithThemeSpace);
  S := CurrentStyle;
  ppi := Font.PixelsPerInch;
  meas := TBitmap.Create;
  try
    meas.SetSize(1, 1);
    TyConfigureMeasureFont(meas.Canvas, S.FontName, ResolveFontSize(S), S.FontWeight, ppi);
    lineH := TyNaturalLineHeight(meas.Canvas);
  finally
    meas.Free;
  end;
  PreferredHeight := Max(lineH, Max(MulDiv(16, ppi, 96), lineH * 6 div 7)) +
    2 * Min(MulDiv(StyleMetric('--pad-container', 8), ppi, 96), lineH div 2);
end;

procedure TTyAboutRow.TextChanged;
begin
  inherited TextChanged;
  AccessibleName := Caption;
  Invalidate;
end;

procedure TTyAboutRow.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not IsEnabled then Exit;
  inherited KeyDown(Key, Shift);
  { As a button: held down it only waits, the key-up clicks. Enter is taken here, so the row
    it clicks is the focused one, not the dialog's default button. }
  if (Key = VK_SPACE) or (Key = VK_RETURN) then
  begin
    FKeyPress := Key;
    Key := 0;
  end;
end;

procedure TTyAboutRow.KeyUp(var Key: Word; Shift: TShiftState);
begin
  inherited KeyUp(Key, Shift);
  if (Key <> 0) and (Key = FKeyPress) then
  begin
    FKeyPress := 0;
    Key := 0;
    Click;
  end;
end;

procedure TTyAboutRow.DoExit;
begin
  FKeyPress := 0;
  inherited DoExit;
end;

procedure TTyAboutRow.Paint;
var
  P: TTyPainter;
  S, FrameS: TTyStyleSet;
  full, lead, trail, lab, ring: TRect;
  fill: TTyFill;
  pad, gap, x, right, cy, side, fs, valueFs, lineH, inset: Integer;
  ink, muted: TTyColor;
  rtl: Boolean;

  { Laid out left to right; right to left, the same rectangle seen in a mirror. }
  function Place(const R: TRect): TRect;
  begin
    if rtl then
      Result := TyMirrorRectX(R, full.Right)
    else
      Result := R;
  end;

begin
  rtl := IsRightToLeft;
  P := TTyPainter.Create;
  try
    P.BeginPaint(Canvas, ClientRect, Font.PixelsPerInch, rtl);
    S := CurrentStyle;
    full := Rect(0, 0, ClientWidth, ClientHeight);
    FrameS := S;
    FrameS.Background := Default(TTyFill);
    FrameS.BorderWidth := 0;
    Exclude(FrameS.Present, tpOutline);
    DrawFrame(P, full, FrameS);
    if FPressed or FHover then
    begin
      fill := Default(TTyFill);
      fill.Kind := tfkSolid;
      if FPressed then
        fill.Color := StyleColor('--surface-active', TyRGBA(0, 0, 0, 26))
      else
        fill.Color := StyleColor('--surface-hover', TyRGBA(0, 0, 0, 10));
      P.FillBackground(full, fill, StyleMetric('--radius-sm', 3));
    end;
    if FDividerAbove then
      P.DrawRule(full.Left, full.Top, full.Right, full.Top,
        TyColorToBGRA(StyleColor('--border', TyRGBA(0, 0, 0, 40))));
    ink := StyleColor('--on-surface', S.TextColor);
    muted := StyleColor('--muted', ink);
    pad := P.Scale(StyleMetric('--pad-card', 12));
    gap := P.Scale(2 * StyleMetric('--pad-control', 4));
    cy := full.Bottom div 2;
    x := full.Left + pad;
    right := full.Right - pad;
    fs := ResolveFontSize(S);
    { The icons go with the text: 16 and 14 px beside the classic font, larger beside a
      larger one. The value is in the small font. }
    lineH := P.MeasureText('Ag', S.FontName, fs, S.FontWeight).cy;
    valueFs := Min(fs, StyleMetric('--font-size-sm', fs));
    if FIcon <> aiNone then
    begin
      side := Max(P.Scale(16), lineH * 6 div 7);
      lead := Rect(x, cy - side div 2, x + side, cy - side div 2 + side);
      TyDrawAboutIcon(P, FIcon, Place(lead), muted);
      x := lead.Right + gap;
    end;
    if FTrailing <> aiNone then
    begin
      side := Max(P.Scale(14), lineH * 3 div 4);
      trail := Rect(right - side, cy - side div 2, right, cy - side div 2 + side);
      TyDrawAboutIcon(P, FTrailing, Place(trail), muted);
      right := trail.Left - gap;
    end;
    if (Caption <> '') and (right > x) then
    begin
      lab := Rect(x, full.Top, Min(right,
        x + P.MeasureText(Caption, S.FontName, fs, S.FontWeight).cx), full.Bottom);
      P.DrawText(Place(lab), Caption, S.FontName, fs, S.FontWeight, ink, taLeftJustify,
        tlCenter, True);
      x := lab.Right + gap;
    end;
    FShownValue := TyMiddleEllipsis(P, FValue, S.FontName, valueFs, S.FontWeight, right - x);
    if FShownValue <> '' then
      P.DrawText(Place(Rect(x, full.Top, right, full.Bottom)), FShownValue, S.FontName, valueFs,
        S.FontWeight, muted, taRightJustify, tlCenter, False);
    if Focused then
    begin
      inset := P.Scale(2);
      ring := Rect(full.Left + inset, full.Top + inset, full.Right - inset, full.Bottom - inset);
      P.StrokeBorder(ring, StyleMetric('--radius-sm', 3), 1, StyleColor('--focus-ring', ink));
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

{ TTyAboutForm }

constructor TTyAboutForm.CreateNew(AOwner: TComponent; Num: Integer);
var closeButton: TTyButton;
begin
  inherited CreateNew(AOwner, Num);
  Caption := rsDlgAboutTitle;
  { #337: the content on --surface, as in option A; the title bar keeps its own colour. }
  StyleOverride := 'background: var(--surface);';

  FPage := TTyScrollBox.Create(Self);
  FPage.Parent := Self;
  FViewport := TTyScrollContent.Create(Self);
  FViewport.Parent := FPage;
  { One child establishes the scroll range even when some of its parts are hidden. }
  FBody := TTyPanel.Create(Self);
  FBody.Parent := FViewport;

  FIcon := TTyImage.Create(Self);
  FIcon.Parent := FBody;
  FIcon.Stretch := True;
  FIcon.Proportional := True;
  FIcon.Center := True;
  FIcon.Transparent := True;
  FIcon.Visible := False;

  FNameLabel := NewLabel(AppNameStyle);
  FDeveloperLabel := NewLabel(DeveloperStyle);
  FVersionLabel := NewLabel('');
  FVersionLabel.WordWrap := False;
  FVersionLabel.Transparent := False;
  FDescriptionLabel := NewLabel('');

  FLinkGroup := NewGroup;
  FRows[RowWebsite] := NewRow(FLinkGroup, rsDlgAboutWebsite, aiGlobe, aiExternal);
  FRows[RowSupport] := NewRow(FLinkGroup, rsDlgAboutSupport, aiHelp, aiExternal);
  FRows[RowIssues] := NewRow(FLinkGroup, rsDlgAboutReportIssue, aiBug, aiExternal);
  FRows[RowWebsite].OnClick := @OpenLink;
  FRows[RowSupport].OnClick := @OpenLink;
  FRows[RowIssues].OnClick := @OpenLink;

  FTextGroup := NewGroup;
  FRows[RowReleaseNotes] := NewRow(FTextGroup, rsDlgAboutReleaseNotes, aiNone, aiChevron);
  FRows[RowCredits] := NewRow(FTextGroup, rsDlgAboutCredits, aiNone, aiChevron);
  FRows[RowLicense] := NewRow(FTextGroup, rsDlgAboutLicense, aiNone, aiChevron);

  FFooterLabel := NewLabel(FooterStyle);

  FShowing := -1;
  FRows[RowReleaseNotes].OnClick := @OpenPage;
  FRows[RowCredits].OnClick := @OpenPage;
  FRows[RowLicense].OnClick := @OpenPage;
  FBackButton := TTyButton.Create(Self);
  FBackButton.Visible := False;
  FBackButton.StyleClass := 'ghost';
  { #337: a link, told apart from the page's title beside it. }
  FBackButton.StyleOverride := 'color: var(--accent);';
  FBackButton.Caption := BackMark + ' ' + rsDlgAboutBack;
  FBackButton.OnClick := @BackClicked;
  FBackButton.Parent := Self;
  FPageTitle := TTyLabel.Create(Self);
  FPageTitle.AutoSize := False;
  FPageTitle.Layout := tlCenter;
  FPageTitle.StyleOverride := 'font-weight: var(--font-weight-bold);';
  FPageTitle.Visible := False;
  FPageTitle.Parent := Self;
  FPageRule := TTyPanel.Create(Self);
  FPageRule.StyleOverride := RuleStyle;
  FPageRule.Visible := False;
  FPageRule.Parent := Self;
  FPageText := TTyMemo.Create(Self);
  FPageText.Visible := False;
  FPageText.ReadOnly := True;
  FPageText.WantReturns := False;
  FPageText.WordWrap := True;
  FPageText.ScrollBars := ssAutoVertical;
  FPageText.Parent := Self;
  { The hairline lies on the button bar's top edge, a child of the bar, so it is never laid
    over the page or the text. }
  FBarRule := TTyPanel.Create(Self);
  FBarRule.StyleOverride := RuleStyle;
  FBarRule.Parent := ButtonBar;

  closeButton := AddButton(rsMsgBtnClose, mrCancel, True, True);
  closeButton.StyleClass := 'primary';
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

function TTyAboutForm.NewLabel(const AStyle: string): TTyLabel;
begin
  Result := TTyLabel.Create(Self);
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.Alignment := taCenter;
  Result.StyleOverride := AStyle;
  Result.Visible := False;
  Result.Parent := FBody;
end;

function TTyAboutForm.NewGroup: TTyPanel;
begin
  Result := TTyPanel.Create(Self);
  Result.StyleOverride := GroupStyle;
  Result.Visible := False;
  Result.Parent := FBody;
end;

function TTyAboutForm.NewRow(AGroup: TTyPanel; const ACaption: string;
  AIcon, ATrailing: TTyAboutIcon): TTyAboutRow;
begin
  Result := TTyAboutRow.Create(Self);
  Result.Caption := ACaption;
  Result.Icon := AIcon;
  Result.Trailing := ATrailing;
  Result.Cursor := crHandPoint;
  Result.Visible := False;
  Result.OnEnter := @RowEntered;
  Result.Parent := AGroup;
end;

procedure TTyAboutForm.OpenLink(Sender: TObject);
begin
  if Assigned(TyAboutOpenURL) then TyAboutOpenURL(TyAboutLinkTarget(TTyAboutRow(Sender).URL));
end;

procedure TTyAboutForm.RowEntered(Sender: TObject);
begin
  FPage.ScrollInView(TControl(Sender));
end;

procedure TTyAboutForm.OpenPage(Sender: TObject);
var i: Integer;
begin
  for i := RowReleaseNotes to RowLicense do
    if Sender = FRows[i] then
    begin
      FPageRow := FRows[i];
      ShowPage(i - RowReleaseNotes);
    end;
end;

procedure TTyAboutForm.BackClicked(Sender: TObject);
begin
  ShowPage(-1);
end;

{ The page of a long text in place of the main page, in the same window, or (-1) the main page
  again. The focus stays on Close, as when the dialog opens (#337: in the text, a read-only box
  draws its caret on the first letter) and KeyDown scrolls the text from there; back on the main
  page, the row that opened the page has it. }
procedure TTyAboutForm.ShowPage(AIndex: Integer);
var title, body: string;
    onPage: Boolean;
begin
  FShowing := AIndex;
  onPage := AIndex >= 0;
  if onPage then
  begin
    case AIndex of
      0: begin title := rsDlgAboutReleaseNotes; body := FInfo.ReleaseNotes; end;
      1: begin title := rsDlgAboutCredits; body := FInfo.Credits; end;
    else
      title := rsDlgAboutLicense;
      if Trim(FInfo.License) <> '' then title := title + MidDot + Trim(FInfo.License);
      body := FInfo.LicenseText;
    end;
    SetLabelText(FPageTitle, title);
    FPageText.Text := body;
  end;
  FPage.Visible := not onPage;
  FBackButton.Visible := onPage;
  FPageTitle.Visible := onPage;
  FPageRule.Visible := onPage;
  FPageText.Visible := onPage;
  FitContent;
  if onPage then
  begin
    if (ButtonCount > 0) and (not IsVisible or Buttons[0].CanFocus) then
      ActiveControl := Buttons[0];
  end
  else if FPageRow <> nil then
  begin
    if FPageRow.Visible and (not IsVisible or FPageRow.CanFocus) then ActiveControl := FPageRow;
    FPageRow := nil;
  end;
end;

{ The way back at the reading start of a header row, the page's name after it, a hairline under
  them across the window, and the text under that. }
procedure TTyAboutForm.PositionSubPage;
var r, back, title: TRect;
    pad, gap, vpad, w, h, titleH, headH, y: Integer;
begin
  r := ContentRect;
  pad := Px(TyDlgPad);
  gap := LayoutMetric('--pad-control', 4);
  vpad := LayoutMetric('--pad-container', 8);
  { The mark points the way back: left, or right where the text reads right to left. }
  if IsRightToLeft then
    FBackButton.Caption := BackMarkRTL + ' ' + rsDlgAboutBack
  else
    FBackButton.Caption := BackMark + ' ' + rsDlgAboutBack;
  w := 0;
  h := 0;
  FBackButton.InvalidatePreferredSize;
  FBackButton.GetPreferredSize(w, h, True);
  w := WidthToShow(FBackButton, 0);
  { The height the button takes, its size floor included, not only the one it asks for. }
  FBackButton.SetBounds(FBackButton.Left, FBackButton.Top, w, h);
  h := FBackButton.Height;
  titleH := LabelHeight(FPageTitle, Max(1, r.Right - r.Left - 2 * pad - w - gap));
  headH := Max(h, titleH);
  y := r.Top + vpad;
  { Each centred on the header's middle. }
  back := Rect(r.Left + pad, y + (headH - h) div 2, r.Left + pad + w, y + (headH - h) div 2 + h);
  title := Rect(back.Right + gap, y + (headH - titleH) div 2, Max(back.Right + gap, r.Right - pad),
    y + (headH - titleH) div 2 + titleH);
  if IsRightToLeft then
  begin
    back := TyMirrorRectX(back, r.Left + r.Right);
    title := TyMirrorRectX(title, r.Left + r.Right);
  end;
  FBackButton.BoundsRect := back;
  FPageTitle.BoundsRect := title;
  y := y + headH + vpad;
  FPageRule.SetBounds(r.Left, y, Max(1, r.Right - r.Left), Max(1, Px(1)));
  y := y + FPageRule.Height + vpad;
  FPageText.SetBounds(r.Left + pad, y, Max(1, r.Right - r.Left - 2 * pad), Max(1, r.Bottom - vpad - y));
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

{ One background: the page and the button bar are the window's colour -- --surface since #337 --
  so only the groups and the pill stand out from it. Where the window has no one colour (a
  translucent --surface), the page takes --surface. The pill is the accent, faint, over that
  ground, worked out here because a token cannot be mixed in a StyleOverride. }
procedure TTyAboutForm.UpdatePageStyle;
var
  windowFill: TTyFill;
  css: string;
  ground, accent: TTyColor;
begin
  windowFill := CurrentStyle.Background;
  if (windowFill.Kind = tfkSolid) and (TyAlphaOf(windowFill.Color) = 255) then
  begin
    css := 'background: ' + TyColorToHex(windowFill.Color, False) +
      '; border-width: 0; border-radius: 0; padding: 0;';
    ground := windowFill.Color;
    ButtonBar.StyleOverride := css;
  end
  else
  begin
    css := PageStyle;
    ground := FBody.StyleColor('--surface', TyRGBA(255, 255, 255, 255));
    ButtonBar.StyleOverride := '';
  end;
  FPage.StyleOverride := css;
  FViewport.StyleOverride := css;
  FBody.StyleOverride := css;
  { A page's text is part of the window, not a box in it -- not even when it has the focus. }
  FPageText.StyleOverride := css + ' outline: 0px transparent;';
  accent := FBody.StyleColor('--accent', TyRGBA(59, 130, 246, 255));
  FVersionLabel.StyleOverride := 'background: ' +
    TyColorToHex(TyMix(ground, accent, 12), False) + '; color: ' + TyColorToHex(accent, False) +
    '; border-width: 0; border-radius: 999px; padding: 2px 10px; font-size: var(--font-size-sm);';
end;

function TTyAboutForm.LayoutMetric(const AName: string; AFallback: Integer): Integer;
begin
  if Controller <> nil then Result := Px(Controller.Metric(AName, AFallback))
  else Result := Px(TyDefaultController.Metric(AName, AFallback));
end;

function TTyAboutForm.PageGutter: Integer;
begin
  Result := Max(1, LayoutMetric('--scrollbar-size', TyScrollbarSize));
end;

{ The visible rows of AGroup one under the other inside its border, a hairline between two;
  the group around them, at ATop. Returns where the group ends. }
function TTyAboutForm.PlaceGroup(AGroup: TTyPanel; AFirst, ALast, AWidth, ATop: Integer): Integer;
var
  i, y, edge, w, h: Integer;
  first: Boolean;
begin
  edge := Px(1);
  y := edge;
  first := True;
  for i := AFirst to ALast do
  begin
    if not FRows[i].Visible then Continue;
    FRows[i].DividerAbove := not first;
    first := False;
    w := 0;
    h := 0;
    FRows[i].InvalidatePreferredSize;
    FRows[i].GetPreferredSize(w, h, True);
    FRows[i].SetBounds(edge, y, Max(1, AWidth - 2 * edge), h);
    Inc(y, h);
  end;
  AGroup.SetBounds(0, ATop, AWidth, y + edge);
  Result := ATop + y + edge;
end;

{ The page, AWidth wide, from the top down on one axis; returns its height. }
function TTyAboutForm.PositionPage(AWidth: Integer): Integer;
var
  gap, y, size, w, h: Integer;
  started: Boolean;

  procedure Space(AGap: Integer);
  begin
    if started then Inc(y, AGap);
    started := True;
  end;

  procedure PlaceLabel(ALabel: TTyLabel; AGap: Integer);
  begin
    if not ALabel.Visible then Exit;
    Space(AGap);
    h := LabelHeight(ALabel, AWidth);
    ALabel.SetBounds(0, y, AWidth, h);
    Inc(y, h);
  end;

  { The pill's width with AText in it, and its height in h. }
  function PillWidth(const AText: string): Integer;
  begin
    SetLabelText(FVersionLabel, AText);
    Result := 0;
    h := 0;
    FVersionLabel.InvalidatePreferredSize;
    FVersionLabel.GetPreferredSize(Result, h, True);
  end;

  { #377: the pill is as wide as its text up to the page's width, and no wider. A version too
    long for that shows the longest start of it that fits with an ellipsis after it, and the
    whole of it is the pill's hint. Measured by the pill itself, as it is drawn; from the version
    each time, so a wider page or a smaller font shows more of it again. }
  procedure FitPill;
  var
    full, shown: string;
    lo, hi, mid, best: Integer;
  begin
    full := VersionText(FInfo.Version, FInfo.Build);
    shown := full;
    w := PillWidth(full);
    if w > AWidth then
    begin
      best := 0;
      lo := 0;
      hi := UTF8Length(full) - 1;
      while lo <= hi do
      begin
        mid := (lo + hi) div 2;
        if PillWidth(TrimRight(UTF8Copy(full, 1, mid)) + Ellipsis) <= AWidth then
        begin
          best := mid;
          lo := mid + 1;
        end
        else
          hi := mid - 1;
      end;
      shown := TrimRight(UTF8Copy(full, 1, best)) + Ellipsis;
      w := PillWidth(shown);
    end;
    if shown <> full then
      FVersionLabel.Hint := full
    else
      FVersionLabel.Hint := '';
    FVersionLabel.ShowHint := shown <> full;
    w := Min(w, AWidth);
  end;

begin
  gap := LayoutMetric('--pad-card', 12);
  y := gap + LayoutMetric('--pad-container', 8);
  started := False;
  if FIcon.Visible then
  begin
    Space(gap);
    size := Min(LayoutMetric('--about-icon-size', 64), AWidth);
    FIcon.SetBounds((AWidth - size) div 2, y, size, size);
    Inc(y, size);
  end;
  PlaceLabel(FNameLabel, gap);
  PlaceLabel(FDeveloperLabel, 0);
  if FVersionLabel.Visible then
  begin
    Space(gap);
    FitPill;
    FVersionLabel.SetBounds((AWidth - w) div 2, y, w, h);
    Inc(y, h);
  end;
  PlaceLabel(FDescriptionLabel, gap);
  if FLinkGroup.Visible then
  begin
    Space(gap);
    y := PlaceGroup(FLinkGroup, RowWebsite, RowIssues, AWidth, y);
  end;
  if FTextGroup.Visible then
  begin
    Space(gap);
    y := PlaceGroup(FTextGroup, RowReleaseNotes, RowLicense, AWidth, y);
  end;
  PlaceLabel(FFooterLabel, gap);
  { The button bar has its own padding above the button. }
  Result := y + LayoutMetric('--pad-container', 8);
end;

{ The page fills the content area; the body is inset by the dialog's padding on both sides.
  Only a page taller than the area scrolls, and then the body gives the bar its width. }
procedure TTyAboutForm.PositionContent;
var r: TRect;
    pad, w, h, bodyW, bodyH: Integer;
begin
  { #337: the hairline over the button bar, across the window, on every page. }
  if FBarRule <> nil then
    FBarRule.SetBounds(0, 0, Max(1, ClientWidth), Max(1, Px(1)));
  if FShowing >= 0 then
  begin
    PositionSubPage;
    Exit;
  end;
  r := ContentRect;
  pad := Px(TyDlgPad);
  w := Max(1, r.Right - r.Left);
  h := Max(1, r.Bottom - r.Top);
  FPage.SetBounds(r.Left, r.Top, w, h);
  bodyW := Max(1, w - 2 * pad);
  bodyH := PositionPage(bodyW);
  if bodyH > h then
  begin
    bodyW := Max(1, w - 2 * pad - PageGutter);
    bodyH := PositionPage(bodyW);
  end;
  FBody.SetBounds(pad, -FPage.ScrollY, bodyW, bodyH);
  FPage.UpdateScrollRange;
end;

procedure TTyAboutForm.FitContent;
var
  r, workArea: TRect;
  targetMonitor: TMonitor;
  desiredW, desiredH, maxHeight: Integer;
begin
  if FLayoutBusy or (FBody = nil) then Exit;
  FLayoutBusy := True;
  try
    UpdatePageStyle;
    if HandleAllocated and Visible then targetMonitor := Monitor
    else if Application.MainForm <> nil then targetMonitor := Application.MainForm.Monitor
    else targetMonitor := Screen.PrimaryMonitor;
    if targetMonitor <> nil then workArea := targetMonitor.WorkareaRect
    else workArea := Screen.WorkAreaRect;

    desiredW := LayoutMetric('--about-width', 420);
    if workArea.Right > workArea.Left then
      desiredW := Min(desiredW, Max(Px(120), workArea.Right - workArea.Left - Px(4 * TyDlgPad)));
    { The page is desiredW wide: AutoSizeToContent gives the content area the dialog's padding
      on both sides, and PositionContent insets the page by the same. A page of a long text
      keeps the main page's height: the window does not jump. }
    desiredH := PositionPage(Max(1, desiredW));
    if FShowing >= 0 then desiredH := Max(desiredH, Px(PageMinHeight));
    r := ContentRect;
    if workArea.Bottom > workArea.Top then
    begin
      maxHeight := workArea.Bottom - workArea.Top - (ClientHeight - (r.Bottom - r.Top)) -
        Px(2 * TyDlgPad);
      desiredH := Min(desiredH, Max(Px(48), maxHeight));
    end;
    AutoSizeToContent(desiredW, desiredH);
    { AutoSizeToContent leaves room under the content; the page brings its own. }
    r := ContentRect;
    if r.Bottom - r.Top <> desiredH then
      ClientHeight := ClientHeight + desiredH - (r.Bottom - r.Top);
    PositionContent;
    { A taller page after the window was placed. }
    if Visible and (workArea.Bottom > workArea.Top) then
      Top := EnsureRange(Top, workArea.Top, Max(workArea.Top, workArea.Bottom - Height));
  finally
    FLayoutBusy := False;
  end;
end;

procedure TTyAboutForm.LayoutContent;
begin
  inherited LayoutContent;
  if FLayoutBusy or (FBody = nil) then Exit;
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
    memo: TTyAboutTextAccess;
begin
  { On a page, Backspace and Alt+Left go back, as in a browser; right to left, Alt+Right too,
    the way the Back mark points there. Esc still closes. }
  if FShowing >= 0 then
  begin
    if ((Key = VK_BACK) and (Shift = [])) or
      ((Shift = [ssAlt]) and ((Key = VK_LEFT) or ((Key = VK_RIGHT) and IsRightToLeft))) then
    begin
      ShowPage(-1);
      Key := 0;
    end
    { #337: the focus stays on Close, so the keys that scroll the text scroll it from anywhere
      but the text itself, where they move its caret. }
    else if (Shift = []) and (ActiveControl <> FPageText) and
      (Key in [VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT, VK_HOME, VK_END]) then
    begin
      memo := TTyAboutTextAccess(FPageText);
      case Key of
        VK_UP: memo.SetTopLine(memo.TopLine - 1);
        VK_DOWN: memo.SetTopLine(memo.TopLine + 1);
        VK_PRIOR: memo.SetTopLine(memo.TopLine - Max(1, memo.VisibleRows - 1));
        VK_NEXT: memo.SetTopLine(memo.TopLine + Max(1, memo.VisibleRows - 1));
        VK_HOME: memo.SetTopLine(0);
        VK_END: memo.SetTopLine(memo.MaxTopLine);
      end;
      Key := 0;
    end;
  end
  else if (Shift = []) and (Key in [VK_PRIOR, VK_NEXT, VK_HOME, VK_END]) and
    (FPage.ContentHeight > FPage.ClientHeight) then
  begin
    y := FPage.ScrollY;
    case Key of
      VK_PRIOR: Dec(y, FPage.ClientHeight);
      VK_NEXT: Inc(y, FPage.ClientHeight);
      VK_HOME: y := 0;
      VK_END: y := FPage.ContentHeight;
    end;
    FPage.ScrollTo(0, y);
    Key := 0;
  end;
  inherited KeyDown(Key, Shift);
end;

procedure TTyAboutForm.TextChanged;
begin
  inherited TextChanged;
  if (FNameLabel <> nil) and (Trim(FInfo.AppName) = '') and not FLayoutBusy then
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
var
  licenseName, footer: string;
  hasLicenseText: Boolean;
begin
  FPageRow := nil;
  if FShowing >= 0 then ShowPage(-1);
  FInfo := AInfo;
  FInfo.AppIcon := nil;
  if Trim(AInfo.AppName) <> '' then SetLabelText(FNameLabel, AInfo.AppName)
  else SetLabelText(FNameLabel, Caption);
  SetLabelText(FDeveloperLabel, AInfo.Developer);
  SetLabelText(FVersionLabel, VersionText(AInfo.Version, AInfo.Build));
  SetLabelText(FDescriptionLabel, AInfo.Description);

  SetLinkRow(FRows[RowWebsite], AInfo.Homepage);
  SetLinkRow(FRows[RowSupport], AInfo.SupportURL);
  SetLinkRow(FRows[RowIssues], AInfo.IssueURL);
  FRows[RowReleaseNotes].Visible := Trim(AInfo.ReleaseNotes) <> '';
  FRows[RowCredits].Visible := Trim(AInfo.Credits) <> '';
  { The license's name: at the end of its row when there is a text to read, else in the
    footer after the copyright. }
  licenseName := Trim(AInfo.License);
  hasLicenseText := Trim(AInfo.LicenseText) <> '';
  FRows[RowLicense].Visible := hasLicenseText;
  if hasLicenseText then FRows[RowLicense].Value := licenseName
  else FRows[RowLicense].Value := '';
  footer := Trim(AInfo.Copyright);
  if (licenseName <> '') and not hasLicenseText then
  begin
    if footer <> '' then footer := footer + MidDot;
    footer := footer + licenseName;
  end;
  SetLabelText(FFooterLabel, footer);
  FLinkGroup.Visible := FRows[RowWebsite].Visible or FRows[RowSupport].Visible or
    FRows[RowIssues].Visible;
  FTextGroup.Visible := FRows[RowReleaseNotes].Visible or FRows[RowCredits].Visible or
    FRows[RowLicense].Visible;

  if (AInfo.AppIcon <> nil) and not AInfo.AppIcon.Empty then
    FIcon.Picture.Assign(AInfo.AppIcon)
  else if not Application.Icon.Empty then
    FIcon.Picture.Assign(Application.Icon)
  else
    FIcon.Picture.Clear;
  FIcon.Visible := (FIcon.Picture.Graphic <> nil) and not FIcon.Picture.Graphic.Empty;

  FPage.ScrollTo(0, 0);
  FitContent;
end;

function TTyAboutForm.ShowingPage: Integer;
begin
  Result := FShowing;
end;

function TTyAboutForm.RowCount: Integer;
var lines: TStringList;
    line: string;
begin
  Result := Ord(Trim(FInfo.Copyright) <> '') + Ord(Trim(FInfo.License) <> '') +
    Ord(Trim(FInfo.Homepage) <> '');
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

initialization
  TyAboutOpenURL := @TyDefaultAboutOpenURL;
end.
