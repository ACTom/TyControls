unit tyControls.Dialogs.TaskDialog;
{$mode objfpc}{$H+}

{ #440 -- TTyTaskDialog, the themed task dialog: VCL's TTaskDialog and LCL's (3.0 has one), on
  the library's dialog infrastructure (TTyDialog: the themed title bar, the button strip, the
  fit rules).

  WHAT IT SHOWS, top to bottom: the main icon and Title (the main instruction, bold in the
  accent colour), Text, ExpandedText while expanded (unless tfExpandFooterArea), the progress
  bar (tfShowProgressBar, or a moving one with tfShowMarqueeProgressBar), RadioButtons, the
  Buttons as command links (tfUseCommandLinks), the button that shows and hides the details,
  the VerificationText check box, then a rule and the footer icon and FooterText, with
  ExpandedText under it when tfExpandFooterArea. The strip at the bottom has the custom
  Buttons (unless they are command links) and CommonButtons, the primary rightmost as in
  every dialog of the library.

  TYPES. The flags, the common buttons, the icons and the click event are LCL's own
  (TTaskDialogFlags, TTaskDialogCommonButtons, TTaskDialogIcon, TTaskDlgClickEvent in unit
  Dialogs), so code written for LCL's or VCL's TTaskDialog compiles against this one with the
  class name changed. Which flags do something here is in docs/controls/taskdialog.md: some
  are about Windows' own dialog (tfUseHiconMain, tfForceNonNative ...) and have nothing to
  act on. The collections are this unit's: LCL's items reach for an LCL TCustomTaskDialog.

  THE FORM. Execute builds a TTyTaskDialogForm (BuildForm, also a test seam), shows it
  modally and frees it. While it is open the component's state is live: setting Title, Text,
  FooterText, ExpandedText, ProgressBar.Position or an item's Enabled updates the window, and
  ModalResult, Button, RadioButton, Expanded, URL and tfVerificationFlagChecked are what the
  user has done so far. }

interface

uses
  Classes, SysUtils, Types, Math, Controls, Forms, Graphics, Dialogs, ExtCtrls, LCLType, ImgList,
  ComCtrls,
  tyControls.Types, tyControls.Base, tyControls.Controller, tyControls.Painter,
  tyControls.Component, tyControls.Dialogs, tyControls.Button, tyControls.GlyphButtons,
  tyControls.TyLabel, tyControls.HtmlLabel, tyControls.CheckBox, tyControls.ProgressBar,
  tyControls.Divider, tyControls.ImageDraw, tyControls.StrConsts;

type
  { The task dialog's timer event (VCL's and LCL 4's TTaskDlgTimerEvent; LCL 3.0 has none):
    ATickCount is the milliseconds since the dialog was shown or since a handler last set
    AReset True. Raised about every 200 ms with tfCallbackTimer. }
  TTyTaskDialogTimerEvent = procedure(Sender: TObject; TickCount: Cardinal; var Reset: Boolean) of object;

  TTyCustomTaskDialog = class;
  TTyTaskDialogButtons = class;

  { One item of Buttons or RadioButtons. }
  TTyTaskDialogBaseButtonItem = class(TCollectionItem)
  private
    FCaption: TTranslateString;
    FEnabled: Boolean;
    FModalResult: TModalResult;
    FControl: TControl;   { what shows it while the dialog is open; nil otherwise }
    function GetDefault: Boolean;
    procedure SetDefault(AValue: Boolean);
    procedure SetEnabled(AValue: Boolean);
    procedure SetCaption(const AValue: TTranslateString);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
    { The task dialog the collection belongs to; nil for a collection of no task dialog. }
    function Client: TTyCustomTaskDialog;
    { What a click on it gives: Execute's ModalResult for a button. Each item starts with its
      ID + 100, clear of mrNone .. mrClose, as in VCL. }
    property ModalResult: TModalResult read FModalResult write FModalResult;
  published
    property Caption: TTranslateString read FCaption write SetCaption;
    { The default of its collection: the button Enter presses and the dialog opens on; the
      radio button checked when it opens. One at most -- setting it moves it here. }
    property Default: Boolean read GetDefault write SetDefault default False;
    { A disabled one is shown and cannot be clicked; settable while the dialog is open. }
    property Enabled: Boolean read FEnabled write SetEnabled default True;
  end;

  { A custom button. With tfUseCommandLinks it is a command link: Caption on top and
    CommandLinkHint, smaller, under it. }
  TTyTaskDialogButtonItem = class(TTyTaskDialogBaseButtonItem)
  private
    FCommandLinkHint: TTranslateString;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(Source: TPersistent); override;
  published
    property CommandLinkHint: TTranslateString read FCommandLinkHint write FCommandLinkHint;
    property ModalResult;
  end;

  { A radio button of RadioButtons; ModalResult identifies it (RadioButton.ModalResult). }
  TTyTaskDialogRadioButtonItem = class(TTyTaskDialogBaseButtonItem)
  public
    constructor Create(ACollection: TCollection); override;
  end;

  TTyTaskDialogButtonsEnumerator = class
  private
    FIndex: Integer;
    FCollection: TTyTaskDialogButtons;
  public
    constructor Create(ACollection: TTyTaskDialogButtons);
    function GetCurrent: TTyTaskDialogBaseButtonItem;
    function MoveNext: Boolean;
    property Current: TTyTaskDialogBaseButtonItem read GetCurrent;
  end;

  { Buttons and RadioButtons: design-time editable collections. }
  TTyTaskDialogButtons = class(TOwnedCollection)
  private
    FDefaultButton: TTyTaskDialogBaseButtonItem;
    function GetItem(AIndex: Integer): TTyTaskDialogBaseButtonItem;
    procedure SetItem(AIndex: Integer; AValue: TTyTaskDialogBaseButtonItem);
    procedure SetDefaultButton(AValue: TTyTaskDialogBaseButtonItem);
  protected
    procedure Notify(Item: TCollectionItem; Action: TCollectionNotification); override;
  public
    function Add: TTyTaskDialogBaseButtonItem;
    { The item whose ModalResult is AModalResult, or nil. }
    function FindButton(AModalResult: TModalResult): TTyTaskDialogBaseButtonItem;
    function GetEnumerator: TTyTaskDialogButtonsEnumerator;
    property DefaultButton: TTyTaskDialogBaseButtonItem read FDefaultButton write SetDefaultButton;
    property Items[AIndex: Integer]: TTyTaskDialogBaseButtonItem read GetItem write SetItem; default;
  end;

  { The progress bar's range and position (tfShowProgressBar). Position may be set while the
    dialog is open -- from OnTimer, typically -- and the bar follows. }
  TTyTaskDialogProgressBar = class(TPersistent)
  private
    FClient: TTyCustomTaskDialog;
    FMin, FMax, FPosition: Integer;
    FState: TTyProgressBarState;
    FMarqueeSpeed: Cardinal;
    procedure SetMin(AValue: Integer);
    procedure SetMax(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure SetState(AValue: TTyProgressBarState);
    procedure SetMarqueeSpeed(AValue: Cardinal);
    procedure Changed;
  public
    constructor Create(AClient: TTyCustomTaskDialog);
    procedure Assign(Source: TPersistent); override;
    procedure SetRange(AMin, AMax: Integer);
  published
    property Min: Integer read FMin write SetMin default 0;
    property Max: Integer read FMax write SetMax default 100;
    property Position: Integer read FPosition write SetPosition default 0;
    { #492: the bar's colour, as VCL's: pbsError, pbsPaused (TTyProgressBar.State). }
    property State: TTyProgressBarState read FState write SetState default pbsNormal;
    { #492: the marquee's speed (tfShowMarqueeProgressBar), VCL's: the milliseconds between
      two steps -- the bar's MarqueeInterval; 0 keeps the bar's own (10). }
    property MarqueeSpeed: Cardinal read FMarqueeSpeed write SetMarqueeSpeed default 0;
  end;

  { A custom button shown as a command link (tfUseCommandLinks): an arrow (unless
    tfUseCommandLinksNoIcon), the caption, and the note under it in the hint colour, left
    aligned and as tall as the note needs at the width it is given. }
  TTyTaskDialogCommandLink = class(TTyButton)
  private
    FNote: string;
    FShowArrow: Boolean;
    procedure SetNote(const AValue: string);
    procedure SetShowArrow(AValue: Boolean);
    function ArrowZone(APPI: Integer): Integer;
    function NoteGap(APPI: Integer): Integer;
  protected
    procedure DrawContent(APainter: TTyPainter; const AContentRect: TRect;
      const AStyle: TTyStyleSet); override;
    procedure CalculatePreferredSize(var PreferredWidth, PreferredHeight: Integer;
      WithThemeSpace: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    { The height it needs at AWidth: its padding, the caption and the note wrapped to what is
      left of AWidth. Device px. }
    function HeightFor(AWidth: Integer): Integer;
    property Note: string read FNote write SetNote;
    property ShowArrow: Boolean read FShowArrow write SetShowArrow;
  end;

  { The main and the footer icon: a disc in the status colour of its kind (--danger,
    --warning, --info, --success for the shield) with its mark in the matching ink. }
  TTyTaskDialogIconView = class(TTyGraphicControl)
  private
    FIcon: TTaskDialogIcon;
    FImages: TCustomImageList;
    FImageIndex: Integer;
    procedure SetIcon(AValue: TTaskDialogIcon);
  protected
    function GetStyleTypeKey: string; override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Icon: TTaskDialogIcon read FIcon write SetIcon;
    { #440: a picture of the dialog's Images in place of Icon (CustomMainIconName / ...Index):
      an icon-font glyph in the theme's ink, a picture in its own colours. nil / -1: Icon. }
    procedure SetImage(AImages: TCustomImageList; AIndex: Integer);
    property Images: TCustomImageList read FImages;
    property ImageIndex: Integer read FImageIndex;
  end;

  { The form Execute shows. Public for tests and for a program that wants to look; built by
    TTyCustomTaskDialog.BuildForm, laid out by Arrange. }
  TTyTaskDialogForm = class(TTyDialog)
  private
    FDialog: TTyCustomTaskDialog;
    FBuilding: Boolean;
    FClosingByButton: Boolean;
    FCreatedReported: Boolean;   { OnDialogCreated fired: OnDialogDestroyed is owed }
    FContentW: Integer;   { the width of the content, from the left edge (AutoSizeToContent) }
    FTextX: Integer;      { where the text column starts }
    FColW: Integer;       { the text column's width }
    FExpandW: Integer;    { the details button's width: its longer caption's }
    FMainIcon: TTyTaskDialogIconView;
    FTitleLabel: TTyLabel;
    FTextCtl: TControl;
    FExpandedCtl: TControl;
    FProgress: TTyProgressBar;
    FRadios: array of TTyRadioButton;
    FLinks: array of TTyTaskDialogCommandLink;
    FExpandButton: TTyGlyphButton;
    FVerify: TTyCheckBox;
    FFooterRule: TTyDivider;
    FFooterIcon: TTyTaskDialogIconView;
    FFooterCtl: TControl;
    FTimer: TTimer;
    FTickStart: QWord;
    procedure Build;
    { The widths: the text column's and the content's, from what the controls need now. }
    procedure Measure;
    function MakeText(const AText: string; ALinks: Boolean): TControl;
    procedure SetText(AControl: TControl; const AText: string);
    { The height AControl needs at AWidth, and in ANatural the width its text takes when
      wrapped at AWidth (its widest line). }
    function MeasureText(AControl: TControl; AWidth: Integer; out ANatural: Integer): Integer;
    procedure ButtonClick(Sender: TObject);
    procedure RadioChange(Sender: TObject);
    procedure VerifyChange(Sender: TObject);
    procedure ExpandClick(Sender: TObject);
    procedure LinkClick(Sender: TObject; const AHref: string);
    procedure TimerFire(Sender: TObject);
    function CanCancel: Boolean;
    function ExpandCaption: string;
    procedure SyncProgress;
    { #440: the custom icons of the component (Images, CustomMainIcon*, CustomFooterIcon*)
      onto the icon views, or their MainIcon / FooterIcon when there is none. }
    procedure SyncIcons;
  protected
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure DoShow; override;
  public
    destructor Destroy; override;
    function CloseQuery: Boolean; override;
    { Places everything for the dialog's state (expanded or not, the texts as they are now) and
      sizes the window to it; the width stays what Build chose. }
    procedure Arrange;
    { What a click on the button with AModalResult does: ModalResult and Button set, then
      OnButtonClicked, then the window closes unless the handler said no. AItem is the custom
      button clicked, nil for a common one. }
    procedure ClickButton(AModalResult: TModalResult; AItem: TTyTaskDialogButtonItem);
    { What the timer does, once: OnTimer with ATickCount; True when the handler reset it. }
    function TimerTick(ATickCount: Cardinal): Boolean;
    { The texts again, from the component (a property was set while the dialog is open). }
    procedure UpdateTexts;
    { test seams }
    property TitleLabel: TTyLabel read FTitleLabel;
    property TextControl: TControl read FTextCtl;
    property ExpandedControl: TControl read FExpandedCtl;
    property FooterControl: TControl read FFooterCtl;
    property ProgressBar: TTyProgressBar read FProgress;
    property ExpandButton: TTyGlyphButton read FExpandButton;
    property VerificationBox: TTyCheckBox read FVerify;
    property MainIconView: TTyTaskDialogIconView read FMainIcon;
    property FooterIconView: TTyTaskDialogIconView read FFooterIcon;
    property Timer: TTimer read FTimer;
    function RadioCount: Integer;
    function Radio(AIndex: Integer): TTyRadioButton;
    function CommandLinkCount: Integer;
    function CommandLink(AIndex: Integer): TTyTaskDialogCommandLink;
  end;

  TTyCustomTaskDialog = class(TTyComponent)
  private
    FButton: TTyTaskDialogButtonItem;
    FButtons: TTyTaskDialogButtons;
    FCaption: TTranslateString;
    FCollapseButtonCaption: TTranslateString;
    FCommonButtons: TTaskDialogCommonButtons;
    FDefaultButton: TTaskDialogCommonButton;
    FExpandButtonCaption: TTranslateString;
    FExpanded: Boolean;
    FExpandedText: TTranslateString;
    FFlags: TTaskDialogFlags;
    FFooterIcon: TTaskDialogIcon;
    FFooterText: TTranslateString;
    FForm: TTyTaskDialogForm;
    FMainIcon: TTaskDialogIcon;
    FModalResult: TModalResult;
    FProgressBar: TTyTaskDialogProgressBar;
    FRadioButton: TTyTaskDialogRadioButtonItem;
    FRadioButtons: TTyTaskDialogButtons;
    FText: TTranslateString;
    FTitle: TTranslateString;
    FURL: string;
    FVerificationText: TTranslateString;
    FOnButtonClicked: TTaskDlgClickEvent;
    FOnDialogConstructed: TNotifyEvent;
    FOnDialogCreated: TNotifyEvent;
    FOnDialogDestroyed: TNotifyEvent;
    FOnExpanded: TNotifyEvent;
    FOnHyperlinkClicked: TNotifyEvent;
    FOnRadioButtonClicked: TNotifyEvent;
    FOnTimer: TTyTaskDialogTimerEvent;
    FOnVerificationClicked: TNotifyEvent;
    FMainIconRef: TTyImageRef;     { #440: CustomMainIconName / ...Index of Images }
    FFooterIconRef: TTyImageRef;   { #440: CustomFooterIconName / ...Index of Images }
    FIconSyncHeld: Integer;        { > 0: IconRefChanged waits (HoldIconSync) }
    FIconSyncPending: Boolean;
    procedure SetButtons(AValue: TTyTaskDialogButtons);
    function GetImages: TCustomImageList;
    procedure SetImages(AValue: TCustomImageList);
    function GetCustomMainIconName: string;
    procedure SetCustomMainIconName(const AValue: string);
    function GetCustomMainIconIndex: Integer;
    procedure SetCustomMainIconIndex(AValue: Integer);
    function CustomMainIconIndexIsStored: Boolean;
    function GetCustomFooterIconName: string;
    procedure SetCustomFooterIconName(const AValue: string);
    function GetCustomFooterIconIndex: Integer;
    procedure SetCustomFooterIconIndex(AValue: Integer);
    function CustomFooterIconIndexIsStored: Boolean;
    { A custom icon set or cleared: tfUseHiconMain / tfUseHiconFooter follow it, as VCL's
      CustomMainIcon / CustomFooterIcon set them (not while the form is read: its Flags say). }
    procedure CustomIconSet(AFlag: TTaskDialogFlag; ARef: TTyImageRef);
    procedure IconRefChanged(Sender: TObject);
    { An open dialog looks at the icons again only after ReleaseIconSync, once: for a change
      that goes through both refs. }
    procedure HoldIconSync;
    procedure ReleaseIconSync;
    procedure SetRadioButtons(AValue: TTyTaskDialogButtons);
    procedure SetProgressBar(AValue: TTyTaskDialogProgressBar);
    procedure SetTitle(const AValue: TTranslateString);
    procedure SetText(const AValue: TTranslateString);
    procedure SetExpandedText(const AValue: TTranslateString);
    procedure SetFooterText(const AValue: TTranslateString);
    function GetHandle: THandle;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Loaded; override;
    procedure DoOnButtonClicked(AModalResult: TModalResult; var ACanClose: Boolean); virtual;
    procedure DoOnRadioButtonClicked; virtual;
    procedure DoOnVerificationClicked; virtual;
    procedure DoOnExpanded; virtual;
    procedure DoOnHyperlinkClicked(const AURL: string); virtual;
    procedure DoOnTimer(ATickCount: Cardinal; var AReset: Boolean); virtual;
    procedure DoOnDialogConstructed; virtual;
    procedure DoOnDialogCreated; virtual;
    procedure DoOnDialogDestroyed; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { The form Execute shows, built and not shown; OnDialogConstructed has fired. The caller
      frees it (Execute does). }
    function BuildForm: TTyTaskDialogForm;
    { Shows the dialog and waits. True once it has been shown and closed -- by a button, or
      by Esc and the title bar's close button where those are allowed (mrCancel); which one
      is ModalResult. As LCL's and VCL's, it is not False for a Cancel. }
    function Execute: Boolean;
    { The custom button the dialog was closed with, nil for a common one. }
    property Button: TTyTaskDialogButtonItem read FButton write FButton;
    { The dialog's window while it is open, else 0. }
    property Handle: THandle read GetHandle;
    property Expanded: Boolean read FExpanded;
    { The dialog's form while it is open, else nil. }
    property Form: TTyTaskDialogForm read FForm;
    property ModalResult: TModalResult read FModalResult write FModalResult;
    { The radio button checked, nil for none. }
    property RadioButton: TTyTaskDialogRadioButtonItem read FRadioButton;
    { #440. The item of Images the main / footer icon shows, or -1: shown when tfUseHiconMain /
      tfUseHiconFooter is in Flags and the name or index finds one. }
    function CustomMainIconShown: Integer;
    function CustomFooterIconShown: Integer;
    { The href of the link last clicked (tfEnableHyperlinks). }
    property URL: string read FURL;

    property Buttons: TTyTaskDialogButtons read FButtons write SetButtons;
    property Caption: TTranslateString read FCaption write FCaption;
    property CollapseButtonCaption: TTranslateString read FCollapseButtonCaption write FCollapseButtonCaption;
    property CommonButtons: TTaskDialogCommonButtons read FCommonButtons write FCommonButtons
      default [tcbOk, tcbCancel];
    property DefaultButton: TTaskDialogCommonButton read FDefaultButton write FDefaultButton
      default tcbOk;
    property ExpandButtonCaption: TTranslateString read FExpandButtonCaption write FExpandButtonCaption;
    property ExpandedText: TTranslateString read FExpandedText write SetExpandedText;
    property Flags: TTaskDialogFlags read FFlags write FFlags default [tfAllowDialogCancellation];
    property FooterIcon: TTaskDialogIcon read FFooterIcon write FFooterIcon default tdiNone;
    property FooterText: TTranslateString read FFooterText write SetFooterText;
    property MainIcon: TTaskDialogIcon read FMainIcon write FMainIcon default tdiInformation;
    property ProgressBar: TTyTaskDialogProgressBar read FProgressBar write SetProgressBar;
    property RadioButtons: TTyTaskDialogButtons read FRadioButtons write SetRadioButtons;
    property Text: TTranslateString read FText write SetText;
    property Title: TTranslateString read FTitle write SetTitle;
    property VerificationText: TTranslateString read FVerificationText write FVerificationText;
    { #440. The 4.0 image system for VCL's CustomMainIcon / CustomFooterIcon: a picture of Images
      in place of MainIcon / FooterIcon, by name (kept in the form file; survives a reorder of
      the list) or by index. Setting one includes tfUseHiconMain / tfUseHiconFooter in Flags and
      clearing it takes the flag out, as VCL; without the flag the icon is MainIcon / FooterIcon.
      An icon-font glyph is drawn in the theme's ink, a picture in its own colours. }
    property Images: TCustomImageList read GetImages write SetImages;
    property CustomMainIconName: string read GetCustomMainIconName write SetCustomMainIconName;
    property CustomMainIconIndex: Integer read GetCustomMainIconIndex write SetCustomMainIconIndex
      stored CustomMainIconIndexIsStored default -1;
    property CustomFooterIconName: string read GetCustomFooterIconName write SetCustomFooterIconName;
    property CustomFooterIconIndex: Integer read GetCustomFooterIconIndex write SetCustomFooterIconIndex
      stored CustomFooterIconIndexIsStored default -1;
    property OnButtonClicked: TTaskDlgClickEvent read FOnButtonClicked write FOnButtonClicked;
    property OnDialogConstructed: TNotifyEvent read FOnDialogConstructed write FOnDialogConstructed;
    property OnDialogCreated: TNotifyEvent read FOnDialogCreated write FOnDialogCreated;
    property OnDialogDestroyed: TNotifyEvent read FOnDialogDestroyed write FOnDialogDestroyed;
    property OnExpanded: TNotifyEvent read FOnExpanded write FOnExpanded;
    property OnHyperlinkClicked: TNotifyEvent read FOnHyperlinkClicked write FOnHyperlinkClicked;
    property OnRadioButtonClicked: TNotifyEvent read FOnRadioButtonClicked write FOnRadioButtonClicked;
    property OnTimer: TTyTaskDialogTimerEvent read FOnTimer write FOnTimer;
    property OnVerificationClicked: TNotifyEvent read FOnVerificationClicked write FOnVerificationClicked;
  end;

  { TTyTaskDialog publishes TTyCustomTaskDialog's properties; everything lives in TTyCustomTaskDialog. }
  TTyTaskDialog = class(TTyCustomTaskDialog)
  published
    property Version;
    property Buttons;
    property Caption;
    property CollapseButtonCaption;
    property CommonButtons;
    property DefaultButton;
    property ExpandButtonCaption;
    property ExpandedText;
    property Flags;
    property FooterIcon;
    property FooterText;
    property MainIcon;
    property ProgressBar;
    property RadioButtons;
    property Text;
    property Title;
    property VerificationText;
    property Images;
    property CustomMainIconName;
    property CustomMainIconIndex;
    property CustomFooterIconName;
    property CustomFooterIconIndex;
    property OnButtonClicked;
    property OnDialogConstructed;
    property OnDialogCreated;
    property OnDialogDestroyed;
    property OnExpanded;
    property OnHyperlinkClicked;
    property OnRadioButtonClicked;
    property OnTimer;
    property OnVerificationClicked;
  end;

{ The ModalResult of a common button: mrOK, mrYes, mrNo, mrCancel, mrRetry, mrClose. }
function TyTaskDialogCommonResult(AButton: TTaskDialogCommonButton): TModalResult;

implementation

const
  { Layout, in 96-PPI design numbers (TTyDialog.Px). }
  cIconSize     = 32;    // the main icon
  cIconGap      = 12;    // icon -> text column
  cFooterIcon   = 16;
  cColMinW      = 300;   // the text column: a short text keeps a comfortable dialog
  cColMaxW      = 520;   // ...a long one widens to here before it grows tall
  cGapTitle     = 8;     // title -> text
  cGapBlock     = 12;    // between the blocks of the content
  cGapRow       = 4;     // between radio buttons, between command links
  cBarH         = 16;    // the progress bar
  cTimerMs      = 200;   // OnTimer's period, as the Windows dialog's
  { The title's look: the theme's title size and bold weight in the accent colour. Tokens only,
    so a skin restyles it by retuning them. }
  cTitleStyle   = 'color: var(--accent); font-size: var(--font-size-title); ' +
                  'font-weight: var(--font-weight-bold);';

  CommonToMsg: array[TTaskDialogCommonButton] of TMsgDlgBtn =
    (mbOK, mbYes, mbNo, mbCancel, mbRetry, mbClose);

function TyTaskDialogCommonResult(AButton: TTaskDialogCommonButton): TModalResult;
begin
  Result := TyMsgButtonResult(CommonToMsg[AButton]);
end;

{ ---------------------------------------------------------------------------
  Items and collections
  --------------------------------------------------------------------------- }

constructor TTyTaskDialogBaseButtonItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FEnabled := True;
  FModalResult := ID + 100;   { clear of mrNone .. mrClose, as VCL's }
end;

procedure TTyTaskDialogBaseButtonItem.Assign(Source: TPersistent);
begin
  if Source is TTyTaskDialogBaseButtonItem then
  begin
    FCaption := TTyTaskDialogBaseButtonItem(Source).FCaption;
    FEnabled := TTyTaskDialogBaseButtonItem(Source).FEnabled;
    FModalResult := TTyTaskDialogBaseButtonItem(Source).FModalResult;
  end
  else
    inherited Assign(Source);
end;

function TTyTaskDialogBaseButtonItem.Client: TTyCustomTaskDialog;
begin
  if (Collection is TOwnedCollection)
     and (TOwnedCollection(Collection).Owner is TTyCustomTaskDialog) then
    Result := TTyCustomTaskDialog(TOwnedCollection(Collection).Owner)
  else
    Result := nil;
end;

function TTyTaskDialogBaseButtonItem.GetDisplayName: string;
begin
  Result := FCaption;
  if Result = '' then Result := inherited GetDisplayName;
end;

function TTyTaskDialogBaseButtonItem.GetDefault: Boolean;
begin
  Result := (Collection is TTyTaskDialogButtons)
    and (TTyTaskDialogButtons(Collection).DefaultButton = Self);
end;

procedure TTyTaskDialogBaseButtonItem.SetDefault(AValue: Boolean);
begin
  if not (Collection is TTyTaskDialogButtons) then Exit;
  if AValue then
    TTyTaskDialogButtons(Collection).DefaultButton := Self
  else if TTyTaskDialogButtons(Collection).DefaultButton = Self then
    TTyTaskDialogButtons(Collection).DefaultButton := nil;
end;

procedure TTyTaskDialogBaseButtonItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then Exit;
  FEnabled := AValue;
  if FControl <> nil then FControl.Enabled := AValue;   { the dialog is open }
end;

procedure TTyTaskDialogBaseButtonItem.SetCaption(const AValue: TTranslateString);
begin
  FCaption := AValue;
  { The dialog is open: the control that shows it follows. }
  if FControl is TTyButton then TTyButton(FControl).Caption := AValue
  else if FControl is TTyRadioButton then TTyRadioButton(FControl).Caption := AValue;
end;

constructor TTyTaskDialogButtonItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  Caption := Format(rsTdButtonCaption, [ID + 1]);
end;

procedure TTyTaskDialogButtonItem.Assign(Source: TPersistent);
begin
  inherited Assign(Source);
  if Source is TTyTaskDialogButtonItem then
    FCommandLinkHint := TTyTaskDialogButtonItem(Source).FCommandLinkHint;
end;

constructor TTyTaskDialogRadioButtonItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  Caption := Format(rsTdRadioButtonCaption, [ID + 1]);
end;

constructor TTyTaskDialogButtonsEnumerator.Create(ACollection: TTyTaskDialogButtons);
begin
  inherited Create;
  FCollection := ACollection;
  FIndex := -1;
end;

function TTyTaskDialogButtonsEnumerator.GetCurrent: TTyTaskDialogBaseButtonItem;
begin
  Result := FCollection[FIndex];
end;

function TTyTaskDialogButtonsEnumerator.MoveNext: Boolean;
begin
  Inc(FIndex);
  Result := FIndex < FCollection.Count;
end;

function TTyTaskDialogButtons.GetItem(AIndex: Integer): TTyTaskDialogBaseButtonItem;
begin
  Result := TTyTaskDialogBaseButtonItem(inherited GetItem(AIndex));
end;

procedure TTyTaskDialogButtons.SetItem(AIndex: Integer; AValue: TTyTaskDialogBaseButtonItem);
begin
  inherited SetItem(AIndex, AValue);
end;

procedure TTyTaskDialogButtons.SetDefaultButton(AValue: TTyTaskDialogBaseButtonItem);
begin
  if (AValue <> nil) and (AValue.Collection <> Self) then Exit;
  FDefaultButton := AValue;
end;

procedure TTyTaskDialogButtons.Notify(Item: TCollectionItem; Action: TCollectionNotification);
begin
  inherited Notify(Item, Action);
  { An item going away takes the default with it. }
  if (Action in [cnExtracting, cnDeleting]) and (Item = FDefaultButton) then
    FDefaultButton := nil;
end;

function TTyTaskDialogButtons.Add: TTyTaskDialogBaseButtonItem;
begin
  Result := TTyTaskDialogBaseButtonItem(inherited Add);
end;

function TTyTaskDialogButtons.FindButton(AModalResult: TModalResult): TTyTaskDialogBaseButtonItem;
var
  i: Integer;
begin
  for i := 0 to Count - 1 do
    if Items[i].ModalResult = AModalResult then Exit(Items[i]);
  Result := nil;
end;

function TTyTaskDialogButtons.GetEnumerator: TTyTaskDialogButtonsEnumerator;
begin
  Result := TTyTaskDialogButtonsEnumerator.Create(Self);
end;

{ ---------------------------------------------------------------------------
  Progress bar
  --------------------------------------------------------------------------- }

constructor TTyTaskDialogProgressBar.Create(AClient: TTyCustomTaskDialog);
begin
  inherited Create;
  FClient := AClient;
  FMax := 100;
end;

procedure TTyTaskDialogProgressBar.Assign(Source: TPersistent);
begin
  if Source is TTyTaskDialogProgressBar then
  begin
    FMin := TTyTaskDialogProgressBar(Source).FMin;
    FMax := TTyTaskDialogProgressBar(Source).FMax;
    FPosition := TTyTaskDialogProgressBar(Source).FPosition;
    FState := TTyTaskDialogProgressBar(Source).FState;
    FMarqueeSpeed := TTyTaskDialogProgressBar(Source).FMarqueeSpeed;
    Changed;
  end
  else
    inherited Assign(Source);
end;

procedure TTyTaskDialogProgressBar.Changed;
begin
  if (FClient <> nil) and (FClient.FForm <> nil) then FClient.FForm.SyncProgress;
end;

procedure TTyTaskDialogProgressBar.SetMin(AValue: Integer);
begin
  if FMin = AValue then Exit;
  FMin := AValue;
  Changed;
end;

procedure TTyTaskDialogProgressBar.SetMax(AValue: Integer);
begin
  if FMax = AValue then Exit;
  FMax := AValue;
  Changed;
end;

procedure TTyTaskDialogProgressBar.SetPosition(AValue: Integer);
begin
  if FPosition = AValue then Exit;
  FPosition := AValue;
  Changed;
end;

procedure TTyTaskDialogProgressBar.SetState(AValue: TTyProgressBarState);
begin
  if FState = AValue then Exit;
  FState := AValue;
  Changed;
end;

procedure TTyTaskDialogProgressBar.SetMarqueeSpeed(AValue: Cardinal);
begin
  if FMarqueeSpeed = AValue then Exit;
  FMarqueeSpeed := AValue;
  Changed;
end;

procedure TTyTaskDialogProgressBar.SetRange(AMin, AMax: Integer);
begin
  FMin := AMin;
  FMax := AMax;
  Changed;
end;

{ ---------------------------------------------------------------------------
  The command link
  --------------------------------------------------------------------------- }

constructor TTyTaskDialogCommandLink.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FShowArrow := True;
  StyleClass := 'ghost';   { flat until the pointer is over it, as a command link is }
end;

procedure TTyTaskDialogCommandLink.SetNote(const AValue: string);
begin
  if FNote = AValue then Exit;
  FNote := AValue;
  Invalidate;
end;

procedure TTyTaskDialogCommandLink.SetShowArrow(AValue: Boolean);
begin
  if FShowArrow = AValue then Exit;
  FShowArrow := AValue;
  Invalidate;
end;

function TTyTaskDialogCommandLink.ArrowZone(APPI: Integer): Integer;
begin
  { The arrow's own size (the theme's --glyph-arrow-size) and as much again beside it. }
  if FShowArrow then
    Result := 2 * MulDiv(ActiveController.Metric('--glyph-arrow-size', TyNavArrowSize), APPI, 96)
  else
    Result := 0;
end;

function TTyTaskDialogCommandLink.NoteGap(APPI: Integer): Integer;
begin
  Result := MulDiv(2, APPI, 96);
end;

function TTyTaskDialogCommandLink.HeightFor(AWidth: Integer): Integer;
var
  S: TTyStyleSet;
  ppi, capW, capH, noteW, noteH, w: Integer;
  pad: TRect;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  S := CurrentStyle;
  pad := TyButtonPaddingPx(S, ppi);
  MeasureCaption(ppi, capW, capH);
  Result := pad.Top + capH + pad.Bottom;
  if FNote <> '' then
  begin
    w := AWidth - pad.Left - pad.Right - ArrowZone(ppi);
    if w < 1 then w := 1;
    TyMeasureTextBlock(FNote, S.FontName, ResolveFontSize(S), S.FontWeight, ppi, w,
      TyLineHeight(ActiveController), noteW, noteH);
    Inc(Result, NoteGap(ppi) + noteH);
  end;
  if ComfortableHeight > Result then Result := ComfortableHeight;
end;

procedure TTyTaskDialogCommandLink.CalculatePreferredSize(var PreferredWidth,
  PreferredHeight: Integer; WithThemeSpace: Boolean);
var
  ppi: Integer;
begin
  inherited CalculatePreferredSize(PreferredWidth, PreferredHeight, WithThemeSpace);
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  { The caption and the arrow beside it; the note wraps to whatever width it is given. }
  Inc(PreferredWidth, ArrowZone(ppi));
end;

procedure TTyTaskDialogCommandLink.DrawContent(APainter: TTyPainter; const AContentRect: TRect;
  const AStyle: TTyStyleSet);
var
  ppi, capW, capH, lh: Integer;
  r, arrowR, noteR: TRect;
  disp, noteTxt: string;
  mpos: Integer;
  hintS: TTyStyleSet;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  r := AContentRect;
  MeasureCaption(ppi, capW, capH);
  if FShowArrow then
  begin
    arrowR := Rect(r.Left, r.Top, r.Left + ArrowZone(ppi), r.Top + capH);
    TyDrawNavArrow(APainter, ActiveController, arrowR, tgArrowRight, AStyle.TextColor);
    r.Left := arrowR.Right;
  end;
  ResolveCaptionText(disp, mpos);
  APainter.DrawText(Rect(r.Left, r.Top, r.Right, r.Top + capH), disp, AStyle.FontName,
    ResolveFontSize(AStyle), AStyle.FontWeight, AStyle.TextColor, taLeftJustify, tlCenter,
    True, mpos);
  if FNote <> '' then
  begin
    hintS := ActiveController.Model.ResolveStyle('TyTextHint', '', []);
    lh := TyLineHeight(ActiveController);
    noteTxt := TyWrapTextToWidth(FNote, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
      ppi, r.Right - r.Left);
    noteR := Rect(r.Left, r.Top + capH + NoteGap(ppi), r.Right, AContentRect.Bottom);
    APainter.DrawText(noteR, noteTxt, AStyle.FontName, ResolveFontSize(AStyle), AStyle.FontWeight,
      hintS.TextColor, taLeftJustify, tlTop, False, 0, False, True, lh);
  end;
end;

{ ---------------------------------------------------------------------------
  The icon
  --------------------------------------------------------------------------- }

constructor TTyTaskDialogIconView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FIcon := tdiNone;
  FImageIndex := -1;
end;

procedure TTyTaskDialogIconView.SetImage(AImages: TCustomImageList; AIndex: Integer);
begin
  if AIndex < 0 then AImages := nil;
  FImages := AImages;
  if AImages = nil then FImageIndex := -1 else FImageIndex := AIndex;
  if FImages <> nil then StyleOverride := ''   { the theme's own ink for a glyph }
  else SetIcon(FIcon);                          { the status colours of Icon again }
  Invalidate;
end;

function TTyTaskDialogIconView.GetStyleTypeKey: string;
begin
  Result := 'TyLabel';   { a picture beside text; its colours come from StyleOverride }
end;

procedure TTyTaskDialogIconView.SetIcon(AValue: TTaskDialogIcon);
begin
  FIcon := AValue;
  if FImages <> nil then Exit;   { a custom image shows; Icon waits }
  case AValue of
    tdiWarning:  StyleOverride := 'background: var(--warning); color: var(--on-warning);';
    tdiError:    StyleOverride := 'background: var(--danger); color: var(--on-danger);';
    tdiShield:   StyleOverride := 'background: var(--success); color: var(--on-success);';
    tdiInformation, tdiQuestion:
                 StyleOverride := 'background: var(--info); color: var(--on-info);';
  else
    StyleOverride := '';
  end;
  Invalidate;
end;

procedure TTyTaskDialogIconView.Paint;
var
  P: TTyPainter;
  S: TTyStyleSet;
  r: TRect;
  d, cx, cy: Integer;
  sym: string;
  fill: TTyColor;
  ink: TTyColor;
begin
  if (FImages <> nil) and (FImageIndex >= 0) then
  begin
    { #440: the custom picture, centred; a glyph of an icon font in the label ink. }
    S := CurrentStyle;
    d := Math.Min(Width, Height);
    P := TTyPainter.Create;
    try
      P.BeginPaint(Canvas, ClientRect, Font.PixelsPerInch);
      TyBlitImageScaled(P, FImages, FImageIndex, (Width - d) div 2, (Height - d) div 2, d,
        not Enabled, S.TextColor);
      P.EndPaint;
    finally
      P.Free;
    end;
    Exit;
  end;
  if FIcon = tdiNone then Exit;
  S := CurrentStyle;
  fill := S.Background.Color;
  ink := S.TextColor;
  d := Math.Min(Width, Height);
  cx := (Width - d) div 2;
  cy := (Height - d) div 2;
  r := Rect(cx, cy, cx + d, cy + d);
  P := TTyPainter.Create;
  try
    P.BeginPaint(Canvas, ClientRect, Font.PixelsPerInch);
    if FIcon = tdiShield then
    begin
      { A shield, filled, and a tick on it. }
      P.BeginPath;
      P.SvgPathIn('M12 1 L22 5 V11 C22 17 17.5 21.5 12 23 C6.5 21.5 2 17 2 11 V5 Z', r);
      P.FillPath(fill);
      P.BeginPath;
      P.SvgPathIn('M7 12 L10.5 15.5 L17 8.5', Rect(r.Left + d div 6, r.Top + d div 6,
        r.Right - d div 6, r.Bottom - d div 6));
      P.StrokePath(ink, 2.5);
    end
    else
    begin
      P.BeginPath;
      P.CirclePath(r.Left + d / 2, r.Top + d / 2, d / 2);
      P.FillPath(fill);
      case FIcon of
        tdiWarning:  sym := '!';
        tdiError:    sym := #$C3#$97;   { the multiplication sign, as the message box's }
        tdiQuestion: sym := '?';
      else
        sym := 'i';
      end;
      { The mark is half the disc: logical size from the device diameter. }
      P.DrawText(r, sym, S.FontName, MulDiv(d, 96, Math.Max(Font.PixelsPerInch, 1)) div 2, 700,
        ink, taCenter, tlCenter, False);
    end;
    P.EndPaint;
  finally
    P.Free;
  end;
end;

{ ---------------------------------------------------------------------------
  The form
  --------------------------------------------------------------------------- }

destructor TTyTaskDialogForm.Destroy;
var
  it: TCollectionItem;
begin
  FreeAndNil(FTimer);
  { The window goes: OnDialogDestroyed, for a dialog that reported OnDialogCreated -- the two
    come in a pair, whoever showed and frees the form (Execute, or a program with BuildForm). }
  if FCreatedReported and (FDialog <> nil) and not (csDestroying in FDialog.ComponentState) then
    FDialog.DoOnDialogDestroyed;
  if FDialog <> nil then
  begin
    { The items forget the controls that showed them; the component forgets the form. }
    for it in FDialog.FButtons do TTyTaskDialogBaseButtonItem(it).FControl := nil;
    for it in FDialog.FRadioButtons do TTyTaskDialogBaseButtonItem(it).FControl := nil;
    if FDialog.FForm = Self then FDialog.FForm := nil;
  end;
  inherited Destroy;
end;

function TTyTaskDialogForm.RadioCount: Integer;
begin
  Result := Length(FRadios);
end;

function TTyTaskDialogForm.Radio(AIndex: Integer): TTyRadioButton;
begin
  Result := FRadios[AIndex];
end;

function TTyTaskDialogForm.CommandLinkCount: Integer;
begin
  Result := Length(FLinks);
end;

function TTyTaskDialogForm.CommandLink(AIndex: Integer): TTyTaskDialogCommandLink;
begin
  Result := FLinks[AIndex];
end;

function TTyTaskDialogForm.CanCancel: Boolean;
begin
  { As the Windows dialog: Esc and the close button work with tfAllowDialogCancellation, or
    when there is a Cancel button anyway. }
  Result := (tfAllowDialogCancellation in FDialog.FFlags) or (tcbCancel in FDialog.FCommonButtons);
end;

function TTyTaskDialogForm.ExpandCaption: string;
begin
  if FDialog.FExpanded then
  begin
    if FDialog.FCollapseButtonCaption <> '' then Result := FDialog.FCollapseButtonCaption
    else if FDialog.FExpandButtonCaption <> '' then Result := FDialog.FExpandButtonCaption
    else Result := rsTdHideDetails;
  end
  else if FDialog.FExpandButtonCaption <> '' then
    Result := FDialog.FExpandButtonCaption
  else
    Result := rsTdShowDetails;
end;

function TTyTaskDialogForm.MakeText(const AText: string; ALinks: Boolean): TControl;
var
  h: TTyHtmlLabel;
  l: TTyLabel;
begin
  if ALinks then
  begin
    h := TTyHtmlLabel.Create(Self);
    h.Parent := Self;
    h.WordWrap := True;
    h.Html := AText;
    h.OnLinkClick := @LinkClick;
    Result := h;
  end
  else
  begin
    l := TTyLabel.Create(Self);
    l.Parent := Self;
    l.WordWrap := True;
    l.Caption := AText;
    Result := l;
  end;
end;

procedure TTyTaskDialogForm.SetText(AControl: TControl; const AText: string);
begin
  if AControl is TTyHtmlLabel then TTyHtmlLabel(AControl).Html := AText
  else if AControl is TTyLabel then TTyLabel(AControl).Caption := AText;
end;

function TTyTaskDialogForm.MeasureText(AControl: TControl; AWidth: Integer;
  out ANatural: Integer): Integer;
var
  ppi, w, h: Integer;
begin
  ppi := Font.PixelsPerInch;
  if ppi <= 0 then ppi := 96;
  if AControl is TTyLabel then
  begin
    TTyLabel(AControl).MeasureCaption(ppi, AWidth, w, h);
    ANatural := w;
    Result := h;
  end
  else
  begin
    { The html label wraps at the width it has: give it AWidth and ask. }
    AControl.Width := AWidth;
    w := 0;
    h := 0;
    AControl.InvalidatePreferredSize;
    AControl.GetPreferredSize(w, h, True);
    ANatural := w;
    Result := h;
  end;
  if Result < 1 then Result := 1;
end;

procedure TTyTaskDialogForm.Build;
var
  d: TTyCustomTaskDialog;
  links, cmdLinks: Boolean;
  i, mainIconW: Integer;
  it: TTyTaskDialogBaseButtonItem;
  rb: TTyRadioButton;
  cl: TTyTaskDialogCommandLink;
  btn, defBtn: TTyButton;
  common: TMsgDlgButtons;
  cb: TTaskDialogCommonButton;
  ordered: TMsgDlgBtnArray;
  defRadio: TTyRadioButton;
begin
  d := FDialog;
  FBuilding := True;
  try
    links := tfEnableHyperlinks in d.FFlags;
    cmdLinks := (tfUseCommandLinks in d.FFlags) or (tfUseCommandLinksNoIcon in d.FFlags);
    if d.FCaption <> '' then Caption := d.FCaption else Caption := Application.Title;
    if tfCanBeMinimized in d.FFlags then BorderIcons := [biSystemMenu, biMinimize];
    if tfPositionRelativeToWindow in d.FFlags then Position := poOwnerFormCenter
    else Position := poScreenCenter;
    if tfRtlLayout in d.FFlags then BiDiMode := bdRightToLeft;

    { The main icon, and the text column right of it. }
    if (d.FMainIcon <> tdiNone) or (d.CustomMainIconShown >= 0) then
    begin
      FMainIcon := TTyTaskDialogIconView.Create(Self);
      FMainIcon.Parent := Self;
      FMainIcon.Icon := d.FMainIcon;
      if d.CustomMainIconShown >= 0 then FMainIcon.SetImage(d.Images, d.CustomMainIconShown);
      mainIconW := Px(cIconSize) + Px(cIconGap);
    end
    else
      mainIconW := 0;
    FTextX := ContentRect.Left + Px(TyDlgPad) + mainIconW;

    if d.FTitle <> '' then
    begin
      FTitleLabel := TTyLabel.Create(Self);
      FTitleLabel.Parent := Self;
      FTitleLabel.WordWrap := True;
      FTitleLabel.StyleOverride := cTitleStyle;
      FTitleLabel.Caption := d.FTitle;
    end;
    if d.FText <> '' then FTextCtl := MakeText(d.FText, links);
    if d.FExpandedText <> '' then
    begin
      FExpandedCtl := MakeText(d.FExpandedText, links);
      FExpandButton := TTyGlyphButton.Create(Self);
      FExpandButton.Parent := Self;
      FExpandButton.StyleClass := 'ghost';
      FExpandButton.GlyphKind := tgChevronDown;   { up while expanded (Arrange) }
      FExpandButton.OnClick := @ExpandClick;
    end;
    if (tfShowMarqueeProgressBar in d.FFlags) or (tfShowProgressBar in d.FFlags) then
    begin
      FProgress := TTyProgressBar.Create(Self);
      FProgress.Parent := Self;
      { #492: the marquee is the bar's own style now; it wins over a plain bar. }
      if tfShowMarqueeProgressBar in d.FFlags then FProgress.Style := pbstMarquee;
      SyncProgress;
    end;

    { The radio buttons: the default one checked, else the first, unless
      tfNoDefaultRadioButton. }
    defRadio := nil;
    SetLength(FRadios, d.FRadioButtons.Count);
    for i := 0 to d.FRadioButtons.Count - 1 do
    begin
      it := d.FRadioButtons[i];
      rb := TTyRadioButton.Create(Self);
      rb.Parent := Self;
      rb.Caption := it.Caption;
      rb.Enabled := it.Enabled;
      rb.Tag := i;
      rb.OnChange := @RadioChange;
      it.FControl := rb;
      FRadios[i] := rb;
      if it.Default then defRadio := rb;
    end;
    if (defRadio = nil) and (Length(FRadios) > 0) and not (tfNoDefaultRadioButton in d.FFlags) then
      defRadio := FRadios[0];
    if defRadio <> nil then
    begin
      defRadio.Checked := True;
      d.FRadioButton := TTyTaskDialogRadioButtonItem(d.FRadioButtons[defRadio.Tag]);
    end
    else
      d.FRadioButton := nil;

    if d.FVerificationText <> '' then
    begin
      FVerify := TTyCheckBox.Create(Self);
      FVerify.Parent := Self;
      FVerify.Caption := d.FVerificationText;
      FVerify.Checked := tfVerificationFlagChecked in d.FFlags;
      FVerify.OnChange := @VerifyChange;
    end;

    if d.FFooterText <> '' then
    begin
      FFooterRule := TTyDivider.Create(Self);
      FFooterRule.Parent := Self;
      if (d.FFooterIcon <> tdiNone) or (d.CustomFooterIconShown >= 0) then
      begin
        FFooterIcon := TTyTaskDialogIconView.Create(Self);
        FFooterIcon.Parent := Self;
        FFooterIcon.Icon := d.FFooterIcon;
        if d.CustomFooterIconShown >= 0 then
          FFooterIcon.SetImage(d.Images, d.CustomFooterIconShown);
      end;
      FFooterCtl := MakeText(d.FFooterText, links);
    end;

    { The buttons. Custom ones are command links in the content, or the strip's primary ones
      (rightmost, in their order); the common ones follow in the message box's order. }
    defBtn := nil;
    SetLength(FLinks, 0);
    for i := 0 to d.FButtons.Count - 1 do
    begin
      it := d.FButtons[i];
      if cmdLinks then
      begin
        cl := TTyTaskDialogCommandLink.Create(Self);
        cl.Parent := Self;
        cl.Caption := it.Caption;
        cl.Note := TTyTaskDialogButtonItem(it).CommandLinkHint;
        cl.ShowArrow := not (tfUseCommandLinksNoIcon in d.FFlags);
        SetLength(FLinks, Length(FLinks) + 1);
        FLinks[High(FLinks)] := cl;
        btn := cl;
      end
      else
        btn := AddButton(it.Caption, mrNone);
      btn.Tag := it.ModalResult;
      btn.Enabled := it.Enabled;
      btn.OnClick := @ButtonClick;
      it.FControl := btn;
      if it.Default then defBtn := btn;
    end;
    common := [];
    for cb := Low(TTaskDialogCommonButton) to High(TTaskDialogCommonButton) do
      if cb in d.FCommonButtons then Include(common, CommonToMsg[cb]);
    { No button at all would leave nothing to close it with: an OK, as the Windows dialog. }
    if (common = []) and (d.FButtons.Count = 0) then common := [mbOK];
    if common <> [] then
    begin
      ordered := TyMsgOrderedButtons(common);
      for i := 0 to High(ordered) do
      begin
        btn := AddButton(TyMsgButtonCaption(ordered[i]), mrNone);
        btn.Tag := TyMsgButtonResult(ordered[i]);
        btn.OnClick := @ButtonClick;
        if (defBtn = nil) and (CommonToMsg[d.FDefaultButton] = ordered[i]) then defBtn := btn;
      end;
    end;
    if ButtonCount = 0 then
    begin
      { Command links only: no strip. }
      ButtonBar.Visible := False;
      ButtonBar.Height := 0;
    end;
    if defBtn = nil then
    begin
      if Length(FLinks) > 0 then defBtn := FLinks[0]
      else if ButtonCount > 0 then defBtn := Buttons[0];
    end;
    if defBtn <> nil then
    begin
      defBtn.Default := True;
      ActiveControl := defBtn;
    end;
    if CanCancel then
      BorderIcons := BorderIcons + [biSystemMenu]
    else
      BorderIcons := BorderIcons - [biSystemMenu];   { no close button where it could not close }

    d.FExpanded := tfExpandedByDefault in d.FFlags;
    if FExpandButton <> nil then FExpandButton.Caption := ExpandCaption;
    if tfCallbackTimer in d.FFlags then
    begin
      FTimer := TTimer.Create(nil);
      FTimer.Enabled := False;
      FTimer.Interval := cTimerMs;
      FTimer.OnTimer := @TimerFire;
    end;
  finally
    FBuilding := False;
  end;
  Measure;
  Arrange;
end;

procedure TTyTaskDialogForm.Measure;
var
  i, nat, need, pw, ph, btnW, lead: Integer;
  keep: Boolean;
begin
  { The column: the texts at their natural width, between the floor and the ceiling; then
    as wide as a command link's caption, a radio button, the strip and the check box need.
    Asked again when the dialog is shown: its theme may be another by then. }
  FColW := Px(cColMinW);
  for i := 0 to 2 do
  begin
    nat := 0;
    case i of
      0: if FTitleLabel <> nil then MeasureText(FTitleLabel, Px(cColMaxW), nat);
      1: if FTextCtl <> nil then MeasureText(FTextCtl, Px(cColMaxW), nat);
    else
      if FFooterCtl <> nil then MeasureText(FFooterCtl, Px(cColMaxW), nat);
    end;
    if nat > FColW then FColW := nat;
  end;
  if FColW > Px(cColMaxW) then FColW := Px(cColMaxW);
  for i := 0 to High(FLinks) do
  begin
    pw := 0; ph := 0;
    FLinks[i].GetPreferredSize(pw, ph, True);
    if pw > FColW then FColW := pw;
  end;
  for i := 0 to High(FRadios) do
  begin
    pw := 0; ph := 0;
    FRadios[i].GetPreferredSize(pw, ph, True);
    if pw > FColW then FColW := pw;
  end;
  { The strip's buttons with its margin and gaps (TTyDialog.AutoSizeToContent): the window is
    at least that wide, and the column fills it. }
  LayoutButtonBar;
  btnW := Px(12);
  for i := 0 to ButtonCount - 1 do
    if Buttons[i].Visible then Inc(btnW, Buttons[i].Width + Px(8));
  need := btnW - FTextX + Px(TyDlgPad);
  if need > FColW then FColW := need;
  { The details button and the check box start at the left margin, the icon column's width
    before the text column. The details button is as wide as the longer of its captions. }
  lead := FTextX - ContentRect.Left - Px(TyDlgPad);
  if FExpandButton <> nil then
  begin
    keep := FDialog.FExpanded;
    FDialog.FExpanded := False;
    FExpandButton.Caption := ExpandCaption;
    need := WidthToShow(FExpandButton, 0);
    FDialog.FExpanded := True;
    FExpandButton.Caption := ExpandCaption;
    need := Max(need, WidthToShow(FExpandButton, 0));
    FDialog.FExpanded := keep;
    FExpandButton.Caption := ExpandCaption;
    FExpandW := need;
    if need - lead > FColW then FColW := need - lead;
  end;
  if FVerify <> nil then
  begin
    need := WidthToShow(FVerify, 0) - lead;
    if need > FColW then FColW := need;
  end;
  FContentW := FTextX + FColW - Px(TyDlgPad);
end;

procedure TTyTaskDialogForm.SyncProgress;
var
  pb: TTyTaskDialogProgressBar;
begin
  if FProgress = nil then Exit;
  pb := FDialog.FProgressBar;
  FProgress.Min := pb.FMin;
  FProgress.Max := pb.FMax;
  FProgress.Position := EnsureRange(pb.FPosition, Math.Min(pb.FMin, pb.FMax), Math.Max(pb.FMin, pb.FMax));
  FProgress.State := pb.FState;                                    { #492 }
  if pb.FMarqueeSpeed > 0 then
    FProgress.MarqueeInterval := Integer(Math.Min(pb.FMarqueeSpeed, Cardinal(MaxInt)))
  else
    FProgress.MarqueeInterval := 10;                               { the bar's default }
end;

procedure TTyTaskDialogForm.SyncIcons;
var
  n: Integer;
begin
  if FMainIcon <> nil then
  begin
    n := FDialog.CustomMainIconShown;
    if n >= 0 then FMainIcon.SetImage(FDialog.Images, n) else FMainIcon.SetImage(nil, -1);
  end;
  if FFooterIcon <> nil then
  begin
    n := FDialog.CustomFooterIconShown;
    if n >= 0 then FFooterIcon.SetImage(FDialog.Images, n) else FFooterIcon.SetImage(nil, -1);
  end;
end;

procedure TTyTaskDialogForm.Arrange;
var
  y, x0, h, nat, i, rowW, iconY: Integer;
  expandedHere, expandedFooter: Boolean;
  c: TControl;
  pw, ph: Integer;

  procedure Block(AControl: TControl; AX, AW, AGapAfter: Integer);
  begin
    h := MeasureText(AControl, AW, nat);
    AControl.SetBounds(AX, y, AW, h);
    y := AControl.Top + AControl.Height + AGapAfter;
  end;

begin
  if FDialog = nil then Exit;
  x0 := ContentRect.Left + Px(TyDlgPad);
  y := ContentRect.Top + Px(TyDlgPad);
  iconY := y;
  expandedHere := FDialog.FExpanded and not (tfExpandFooterArea in FDialog.FFlags);
  expandedFooter := FDialog.FExpanded and (tfExpandFooterArea in FDialog.FFlags);

  if FTitleLabel <> nil then
  begin
    if FTextCtl <> nil then Block(FTitleLabel, FTextX, FColW, Px(cGapTitle))
    else Block(FTitleLabel, FTextX, FColW, Px(cGapBlock));
  end;
  if FTextCtl <> nil then Block(FTextCtl, FTextX, FColW, Px(cGapBlock));
  if FExpandedCtl <> nil then
  begin
    FExpandedCtl.Visible := expandedHere or expandedFooter;
    if expandedHere then Block(FExpandedCtl, FTextX, FColW, Px(cGapBlock));
  end;
  { Under the icon at least. }
  if (FMainIcon <> nil) then
  begin
    FMainIcon.SetBounds(x0, iconY, Px(cIconSize), Px(cIconSize));
    if y < iconY + Px(cIconSize) + Px(cGapBlock) then y := iconY + Px(cIconSize) + Px(cGapBlock);
  end;
  c := nil;
  if FProgress <> nil then c := FProgress;
  if c <> nil then
  begin
    c.SetBounds(FTextX, y, FColW, Px(cBarH));
    y := c.Top + c.Height + Px(cGapBlock);
  end;
  for i := 0 to High(FRadios) do
  begin
    pw := 0; ph := 0;
    FRadios[i].GetPreferredSize(pw, ph, True);
    y := TyStackRow(FRadios[i], FTextX, y, FColW, Math.Max(ph, Px(22)), Px(cGapRow));
  end;
  if Length(FRadios) > 0 then Inc(y, Px(cGapBlock) - Px(cGapRow));
  for i := 0 to High(FLinks) do
    y := TyStackRow(FLinks[i], FTextX, y, FColW, FLinks[i].HeightFor(FColW), Px(cGapRow));
  if Length(FLinks) > 0 then Inc(y, Px(cGapBlock) - Px(cGapRow));
  { The details button and the check box, from the left margin, each on its own row. }
  rowW := FTextX + FColW - x0;
  if FExpandButton <> nil then
  begin
    FExpandButton.Caption := ExpandCaption;
    if FDialog.FExpanded then FExpandButton.GlyphKind := tgChevronUp
    else FExpandButton.GlyphKind := tgChevronDown;
    TyRunItem(FExpandButton, x0, y, FExpandW, Px(TyDensityHeight(Controller, TyDlgEditH)), 0);
    y := FExpandButton.Top + FExpandButton.Height + Px(cGapRow);
  end;
  if FVerify <> nil then
  begin
    pw := 0; ph := 0;
    FVerify.GetPreferredSize(pw, ph, True);
    y := TyStackRow(FVerify, x0, y, Math.Min(rowW, Math.Max(pw, Px(40))), Math.Max(ph, Px(22)),
      Px(cGapRow));
  end;
  if (FExpandButton <> nil) or (FVerify <> nil) then Inc(y, Px(cGapBlock) - Px(cGapRow));
  { The footer: a rule across, the small icon, the text (and the details under it). }
  if FFooterCtl <> nil then
  begin
    { The rule is drawn across the middle of its box: the box is the gap above the footer. }
    FFooterRule.SetBounds(x0, y - Px(cGapBlock) div 2, rowW, Px(cGapBlock));
    y := FFooterRule.Top + FFooterRule.Height;
    if FFooterIcon <> nil then
    begin
      FFooterIcon.SetBounds(x0, y, Px(cFooterIcon), Px(cFooterIcon));
      Block(FFooterCtl, x0 + Px(cFooterIcon) + Px(cGapTitle), rowW - Px(cFooterIcon) - Px(cGapTitle), 0);
      if y < FFooterIcon.Top + FFooterIcon.Height then y := FFooterIcon.Top + FFooterIcon.Height;
    end
    else
      Block(FFooterCtl, x0, rowW, 0);
    if expandedFooter and (FExpandedCtl <> nil) then
    begin
      Inc(y, Px(cGapTitle));
      Block(FExpandedCtl, x0, rowW, 0);
    end;
  end
  else if expandedFooter and (FExpandedCtl <> nil) then
    Block(FExpandedCtl, x0, rowW, 0)
  else
    Dec(y, Px(cGapBlock));   { no trailing gap: the bottom margin follows }
  { The window to it: AutoSizeToContent adds the margins and the strip. }
  AutoSizeToContent(FContentW, y - ContentRect.Top - Px(TyDlgPad) + Px(16));
  { Right to left: the content mirrored across the window (the painter flips the text). }
  if tfRtlLayout in FDialog.FFlags then
    for i := 0 to ControlCount - 1 do
    begin
      c := Controls[i];
      if (c.Align = alNone) and c.Visible then
        c.Left := ClientWidth - c.Left - c.Width;
    end;
end;

procedure TTyTaskDialogForm.UpdateTexts;
begin
  if FTitleLabel <> nil then FTitleLabel.Caption := FDialog.FTitle;
  if FTextCtl <> nil then SetText(FTextCtl, FDialog.FText);
  if FExpandedCtl <> nil then SetText(FExpandedCtl, FDialog.FExpandedText);
  if FFooterCtl <> nil then SetText(FFooterCtl, FDialog.FFooterText);
  Arrange;
end;

procedure TTyTaskDialogForm.ClickButton(AModalResult: TModalResult; AItem: TTyTaskDialogButtonItem);
var
  canClose: Boolean;
begin
  FDialog.FModalResult := AModalResult;
  FDialog.FButton := AItem;
  canClose := True;
  FDialog.DoOnButtonClicked(AModalResult, canClose);
  if canClose then
  begin
    FClosingByButton := True;
    ModalResult := AModalResult;
  end;
end;

procedure TTyTaskDialogForm.ButtonClick(Sender: TObject);
var
  it: TTyTaskDialogBaseButtonItem;
  i: Integer;
begin
  it := nil;
  for i := 0 to FDialog.FButtons.Count - 1 do
    if FDialog.FButtons[i].FControl = Sender then it := FDialog.FButtons[i];
  ClickButton(TModalResult(TControl(Sender).Tag), TTyTaskDialogButtonItem(it));
end;

procedure TTyTaskDialogForm.RadioChange(Sender: TObject);
var
  rb: TTyRadioButton;
begin
  if FBuilding then Exit;
  rb := TTyRadioButton(Sender);
  if not rb.Checked then Exit;   { the one left; the one checked reports }
  FDialog.FRadioButton := TTyTaskDialogRadioButtonItem(FDialog.FRadioButtons[rb.Tag]);
  FDialog.DoOnRadioButtonClicked;
end;

procedure TTyTaskDialogForm.VerifyChange(Sender: TObject);
begin
  if FBuilding then Exit;
  if FVerify.Checked then Include(FDialog.FFlags, tfVerificationFlagChecked)
  else Exclude(FDialog.FFlags, tfVerificationFlagChecked);
  FDialog.DoOnVerificationClicked;
end;

procedure TTyTaskDialogForm.ExpandClick(Sender: TObject);
begin
  FDialog.FExpanded := not FDialog.FExpanded;
  Arrange;
  FDialog.DoOnExpanded;
end;

procedure TTyTaskDialogForm.LinkClick(Sender: TObject; const AHref: string);
begin
  FDialog.FURL := AHref;
  FDialog.DoOnHyperlinkClicked(AHref);
end;

function TTyTaskDialogForm.TimerTick(ATickCount: Cardinal): Boolean;
begin
  Result := False;
  FDialog.DoOnTimer(ATickCount, Result);
end;

procedure TTyTaskDialogForm.TimerFire(Sender: TObject);
begin
  if TimerTick(Cardinal(GetTickCount64 - FTickStart)) then
    FTickStart := GetTickCount64;
end;

procedure TTyTaskDialogForm.DoShow;
begin
  inherited DoShow;   { the application's theme first (TTyDialog) }
  { Themed now: the strip and the fields may have grown; measure and lay out again before it
    paints. }
  Measure;
  Arrange;
  if not FCreatedReported then
  begin
    FCreatedReported := True;
    FDialog.DoOnDialogCreated;
  end;
  if FTimer <> nil then
  begin
    FTickStart := GetTickCount64;
    FTimer.Enabled := True;
  end;
end;

procedure TTyTaskDialogForm.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    if CanCancel then ClickButton(mrCancel, nil);
    Exit;
  end;
  inherited KeyDown(Key, Shift);
end;

function TTyTaskDialogForm.CloseQuery: Boolean;
var
  canClose: Boolean;
begin
  if not FClosingByButton then
  begin
    { The title bar's close button or Alt+F4: a Cancel, where one is allowed, and asked
      about as a click on Cancel is. }
    if not CanCancel then Exit(False);
    FDialog.FModalResult := mrCancel;
    FDialog.FButton := nil;
    canClose := True;
    FDialog.DoOnButtonClicked(mrCancel, canClose);
    if not canClose then Exit(False);
  end;
  Result := inherited CloseQuery;
  if not Result then FClosingByButton := False;   { the next try is asked about again }
end;

{ ---------------------------------------------------------------------------
  The component
  --------------------------------------------------------------------------- }

constructor TTyCustomTaskDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FButtons := TTyTaskDialogButtons.Create(Self, TTyTaskDialogButtonItem);
  FRadioButtons := TTyTaskDialogButtons.Create(Self, TTyTaskDialogRadioButtonItem);
  FProgressBar := TTyTaskDialogProgressBar.Create(Self);
  FCommonButtons := [tcbOk, tcbCancel];
  FDefaultButton := tcbOk;
  FFlags := [tfAllowDialogCancellation];
  FFooterIcon := tdiNone;
  FMainIcon := tdiInformation;
  FMainIconRef := TTyImageRef.Create(Self, @IconRefChanged);
  FFooterIconRef := TTyImageRef.Create(Self, @IconRefChanged);
end;

destructor TTyCustomTaskDialog.Destroy;
begin
  FreeAndNil(FForm);
  FMainIconRef.Unlink;
  FFooterIconRef.Unlink;
  FreeAndNil(FMainIconRef);
  FreeAndNil(FFooterIconRef);
  FProgressBar.Free;
  FRadioButtons.Free;
  FButtons.Free;
  inherited Destroy;
end;

procedure TTyCustomTaskDialog.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  { Both refs let go of a list that is going before an open dialog looks again: the list is
    half destroyed by now (LCL 4 has freed its resolutions, so not even its Count may be
    asked), and the ref not yet told still holds it. }
  HoldIconSync;
  try
    if FMainIconRef <> nil then FMainIconRef.Notification(AComponent, Operation);
    if FFooterIconRef <> nil then FFooterIconRef.Notification(AComponent, Operation);
  finally
    ReleaseIconSync;
  end;
end;

procedure TTyCustomTaskDialog.HoldIconSync;
begin
  Inc(FIconSyncHeld);
end;

procedure TTyCustomTaskDialog.ReleaseIconSync;
begin
  Dec(FIconSyncHeld);
  if (FIconSyncHeld = 0) and FIconSyncPending then
  begin
    FIconSyncPending := False;
    IconRefChanged(Self);
  end;
end;

procedure TTyCustomTaskDialog.Loaded;
begin
  inherited Loaded;
  TyImageListGuardLoaded(Self);
end;

function TTyCustomTaskDialog.GetImages: TCustomImageList;
begin
  Result := FMainIconRef.Images;
end;

procedure TTyCustomTaskDialog.SetImages(AValue: TCustomImageList);
begin
  HoldIconSync;   { an open dialog looks once both have the new list }
  try
    FMainIconRef.Images := AValue;
    FFooterIconRef.Images := FMainIconRef.Images;   { what the first took: a wrong class is refused }
  finally
    ReleaseIconSync;
  end;
end;

procedure TTyCustomTaskDialog.CustomIconSet(AFlag: TTaskDialogFlag; ARef: TTyImageRef);
begin
  if csLoading in ComponentState then Exit;
  if (ARef.ImageName <> '') or (ARef.ImageIndex >= 0) then Include(FFlags, AFlag)
  else Exclude(FFlags, AFlag);
end;

function TTyCustomTaskDialog.GetCustomMainIconName: string;
begin
  Result := FMainIconRef.ImageName;
end;

procedure TTyCustomTaskDialog.SetCustomMainIconName(const AValue: string);
begin
  FMainIconRef.ImageName := AValue;
  CustomIconSet(tfUseHiconMain, FMainIconRef);
end;

function TTyCustomTaskDialog.GetCustomMainIconIndex: Integer;
begin
  Result := FMainIconRef.ImageIndex;
end;

procedure TTyCustomTaskDialog.SetCustomMainIconIndex(AValue: Integer);
begin
  FMainIconRef.ImageIndex := AValue;
  CustomIconSet(tfUseHiconMain, FMainIconRef);
end;

function TTyCustomTaskDialog.CustomMainIconIndexIsStored: Boolean;
begin
  Result := FMainIconRef.IndexIsStored;
end;

function TTyCustomTaskDialog.GetCustomFooterIconName: string;
begin
  Result := FFooterIconRef.ImageName;
end;

procedure TTyCustomTaskDialog.SetCustomFooterIconName(const AValue: string);
begin
  FFooterIconRef.ImageName := AValue;
  CustomIconSet(tfUseHiconFooter, FFooterIconRef);
end;

function TTyCustomTaskDialog.GetCustomFooterIconIndex: Integer;
begin
  Result := FFooterIconRef.ImageIndex;
end;

procedure TTyCustomTaskDialog.SetCustomFooterIconIndex(AValue: Integer);
begin
  FFooterIconRef.ImageIndex := AValue;
  CustomIconSet(tfUseHiconFooter, FFooterIconRef);
end;

function TTyCustomTaskDialog.CustomFooterIconIndexIsStored: Boolean;
begin
  Result := FFooterIconRef.IndexIsStored;
end;

function TTyCustomTaskDialog.CustomMainIconShown: Integer;
begin
  if tfUseHiconMain in FFlags then Result := FMainIconRef.DrawnIndex else Result := -1;
end;

function TTyCustomTaskDialog.CustomFooterIconShown: Integer;
begin
  if tfUseHiconFooter in FFlags then Result := FFooterIconRef.DrawnIndex else Result := -1;
end;

procedure TTyCustomTaskDialog.IconRefChanged(Sender: TObject);
begin
  if FIconSyncHeld > 0 then
  begin
    FIconSyncPending := True;   { ReleaseIconSync comes back }
    Exit;
  end;
  { The list changed, or the name / index: an open dialog shows it. }
  if (FForm <> nil) and not (csDestroying in ComponentState) then FForm.SyncIcons;
end;

procedure TTyCustomTaskDialog.SetButtons(AValue: TTyTaskDialogButtons);
begin
  FButtons.Assign(AValue);
end;

procedure TTyCustomTaskDialog.SetRadioButtons(AValue: TTyTaskDialogButtons);
begin
  FRadioButtons.Assign(AValue);
end;

procedure TTyCustomTaskDialog.SetProgressBar(AValue: TTyTaskDialogProgressBar);
begin
  FProgressBar.Assign(AValue);
end;

procedure TTyCustomTaskDialog.SetTitle(const AValue: TTranslateString);
begin
  FTitle := AValue;
  if FForm <> nil then FForm.UpdateTexts;
end;

procedure TTyCustomTaskDialog.SetText(const AValue: TTranslateString);
begin
  FText := AValue;
  if FForm <> nil then FForm.UpdateTexts;
end;

procedure TTyCustomTaskDialog.SetExpandedText(const AValue: TTranslateString);
begin
  FExpandedText := AValue;
  if FForm <> nil then FForm.UpdateTexts;
end;

procedure TTyCustomTaskDialog.SetFooterText(const AValue: TTranslateString);
begin
  FFooterText := AValue;
  if FForm <> nil then FForm.UpdateTexts;
end;

function TTyCustomTaskDialog.GetHandle: THandle;
begin
  if (FForm <> nil) and FForm.HandleAllocated then Result := FForm.Handle else Result := 0;
end;

procedure TTyCustomTaskDialog.DoOnButtonClicked(AModalResult: TModalResult; var ACanClose: Boolean);
begin
  if Assigned(FOnButtonClicked) then FOnButtonClicked(Self, AModalResult, ACanClose);
end;

procedure TTyCustomTaskDialog.DoOnRadioButtonClicked;
begin
  if Assigned(FOnRadioButtonClicked) then FOnRadioButtonClicked(Self);
end;

procedure TTyCustomTaskDialog.DoOnVerificationClicked;
begin
  if Assigned(FOnVerificationClicked) then FOnVerificationClicked(Self);
end;

procedure TTyCustomTaskDialog.DoOnExpanded;
begin
  if Assigned(FOnExpanded) then FOnExpanded(Self);
end;

procedure TTyCustomTaskDialog.DoOnHyperlinkClicked(const AURL: string);
begin
  if Assigned(FOnHyperlinkClicked) then FOnHyperlinkClicked(Self);
end;

procedure TTyCustomTaskDialog.DoOnTimer(ATickCount: Cardinal; var AReset: Boolean);
begin
  if Assigned(FOnTimer) then FOnTimer(Self, ATickCount, AReset);
end;

procedure TTyCustomTaskDialog.DoOnDialogConstructed;
begin
  if Assigned(FOnDialogConstructed) then FOnDialogConstructed(Self);
end;

procedure TTyCustomTaskDialog.DoOnDialogCreated;
begin
  if Assigned(FOnDialogCreated) then FOnDialogCreated(Self);
end;

procedure TTyCustomTaskDialog.DoOnDialogDestroyed;
begin
  if Assigned(FOnDialogDestroyed) then FOnDialogDestroyed(Self);
end;

function TTyCustomTaskDialog.BuildForm: TTyTaskDialogForm;
var
  host: TComponent;
begin
  FreeAndNil(FForm);
  FModalResult := mrNone;
  FButton := nil;
  FURL := '';
  { The form this component is on owns the dialog: tfPositionRelativeToWindow centres it on
    that form, and the dialog takes that form's theme (TTyDialog.ApplyOwnerController). }
  if Owner is TCustomForm then host := Owner else host := Application;
  Result := TTyTaskDialogForm.CreateNew(host);
  Result.FDialog := Self;
  FForm := Result;
  Result.Build;
  DoOnDialogConstructed;
end;

function TTyCustomTaskDialog.Execute: Boolean;
var
  f: TTyTaskDialogForm;
begin
  f := BuildForm;
  try
    f.ShowModal;
    Result := True;
  finally
    f.Free;   { OnDialogDestroyed; clears FForm }
  end;
end;

end.
